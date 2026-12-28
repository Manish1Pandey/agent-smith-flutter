"""One test for every address. It asks a running app, and cares only about what comes back.

python smoke.py http://localhost:8000                                   this computer, tokens from .env
python smoke.py https://your-address --env .env.hosted                  a server, tokens from another file
python smoke.py http://localhost:8000 --again CHAT                      after a restart: is that conversation still there?

It asks the model two questions. At the end the second user is over the limit for a minute, on purpose.
"""
import argparse
import json
import secrets
import time
from pathlib import Path
from urllib.parse import urlsplit

import httpx


def as_user(token):
    return {"Authorization": f"Bearer {token}"}


def ask(web, token, chat, text):
    """Send a question and read the events. Gives the pieces, the seconds at which they came, and the last event."""
    pieces, times, last = [], [], ("nothing", {})
    with web.stream("POST", f"/chats/{chat}", json={"text": text}, headers=as_user(token)) as response:
        if response.status_code != 200:
            response.read()
            return pieces, times, (response.status_code, response.text[:200])
        name = ""
        for line in response.iter_lines():
            if line.startswith("event: "):
                name = line[7:]
            elif line.startswith("data: "):
                last = (name, json.loads(line[6:]))
                if name == "piece":
                    pieces.append(last[1]["text"])
                    times.append(time.monotonic())
    return pieces, times, last


def smoke(web, token_a, token_b, public=False):
    """Yield (what was checked, True or False, a detail)."""
    chat, word = "smoke-" + secrets.token_hex(4), "plum" + secrets.token_hex(2)

    r = web.get("/health")
    yield "the app is healthy", r.status_code == 200, r.status_code
    codes = [web.get("/me").status_code, web.get("/me", headers=as_user("wrong" * 8)).status_code, web.post(f"/chats/{chat}", json={"text": "hi"}).status_code]
    yield "without a good token nobody gets in", codes == [401] * 3, codes
    a, b = (web.get("/me", headers=as_user(t)) for t in (token_a, token_b))
    good = a.status_code == b.status_code == 200 and a.json()["user"] != b.json()["user"]
    yield "two users can log in", good, [a.status_code, b.status_code]
    if not good:
        return
    memory = a.json()["memory"]
    yield f"conversations are kept: {memory}", memory == "postgres" or not public, "a public address needs DATABASE_URL"

    pieces, times, last = ask(web, token_a, chat, f"Please remember my word: {word}.")
    yield "a question gets an answer", last[0] == "done" and bool(last[1]["answer"].strip()), last
    yield "the answer comes in pieces", len(pieces) > 1, f"{len(pieces)} pieces over {times[-1] - times[0]:.2f} seconds" if times else "no pieces"
    yield "the pieces do not arrive all at once", len(times) > 1 and times[-1] - times[0] > 0.01, "something on the way may hold them back" if len(times) > 1 and times[-1] - times[0] <= 0.01 else "ok"
    pieces, times, last = ask(web, token_a, chat, "Which word did I ask you to remember?")
    yield "the second answer knows the first question", last[0] == "done" and word in last[1]["answer"], last
    r = web.get(f"/chats/{chat}", headers=as_user(token_a))
    said = [m["who"] for m in r.json()["messages"]] if r.status_code == 200 else r.status_code
    yield "the conversation is saved", said == ["you", "assistant"] * 2, said
    r = web.get(f"/chats/{chat}", headers=as_user(token_b))
    yield "the other user cannot read it", r.status_code == 404 and word not in r.text, r.status_code

    # Empty messages are refused before the model is asked, so finding the limit costs nothing.
    codes = []
    while len(codes) < 1000 and 429 not in codes:
        codes.append(web.post(f"/chats/{chat}", json={"text": ""}, headers=as_user(token_b)).status_code)
    yield "too many requests are stopped", codes[-1] == 429, f"after {len(codes) - 1} requests"
    yield "the limit of one user does not stop the other", web.get("/me", headers=as_user(token_a)).status_code == 200, ""
    yield f"to check a restart, run this again with --again {chat}", True, ""


def again(web, token_a, chat):
    r = web.get(f"/chats/{chat}", headers=as_user(token_a))
    count = len(r.json()["messages"]) if r.status_code == 200 else 0
    yield "the conversation is still there", count == 4, f"{count} messages, code {r.status_code}"
    r = web.delete(f"/chats/{chat}", headers=as_user(token_a))
    gone = web.get(f"/chats/{chat}", headers=as_user(token_a)).status_code
    yield "it can be deleted", r.status_code == 200 and gone == 404, [r.status_code, gone]


def read_tokens(file):
    for line in Path(file).read_text(encoding="utf-8").splitlines():
        if line.startswith("USER_TOKENS="):
            tokens = [part.split(":", 1)[1].strip() for part in line[12:].split(",") if ":" in part]
            if len(tokens) >= 2:
                return tokens[:2]
    raise SystemExit(f"{file} has no USER_TOKENS with two users. Make it with: python make_env.py")


def main():
    words = argparse.ArgumentParser(description="Checks a running app at any address.")
    words.add_argument("address")
    words.add_argument("--env", default=Path(__file__).parent / ".env")
    words.add_argument("--again", metavar="CHAT")
    given = words.parse_args()
    address = urlsplit(given.address)
    here = address.hostname in ("localhost", "127.0.0.1")
    if address.scheme != "https" and not here:
        raise SystemExit("Use https:// for this address. With http:// everyone on the way could read the tokens.")
    token_a, token_b = read_tokens(given.env)
    bad = 0
    with httpx.Client(base_url=given.address.rstrip("/"), timeout=180) as web:
        try:
            for what, good, detail in again(web, token_a, given.again) if given.again else smoke(web, token_a, token_b, public=not here):
                print("ok  " if good else "FAIL", what, "" if good and not str(detail).endswith("seconds") else f"({detail})")
                bad += not good
        except httpx.HTTPError as error:
            raise SystemExit(f"FAIL the app did not answer: {type(error).__name__}")
    print("Everything passed." if not bad else f"{bad} checks failed.")
    raise SystemExit(bool(bad))


if __name__ == "__main__":
    main()
