"""Checks of the parts that smoke.py cannot see from outside.  Run here: uv run python -m pytest -q test_app.py -c /dev/null"""
import json
import threading
import time

import pytest
from fastapi.testclient import TestClient

from app import event, feed, make_app
from limits import MinuteLimit
from models import PracticeModel, make_model
from settings import read_settings
from smoke import as_user, ask, smoke

A, B = "a" * 24, "b" * 24


def settings(**more):
    return read_settings({"USER_TOKENS": f"asha:{A},ravi:{B}", **more})


class Model(PracticeModel):
    """Can be slow, can fail, and remembers what it received."""
    pause: float = 0
    fail: bool = False
    wait: float = 0
    seen: list = []

    def bind_tools(self, tools, **kwargs):
        return self

    def _stream(self, messages, *args, **kwargs):
        self.seen.append([m.text for m in messages if m.type != "system"])
        time.sleep(self.wait)
        if self.fail:
            raise RuntimeError("secret 10.0.0.7")
        yield from super()._stream(messages, *args, **kwargs)


def test_the_smoke_test_passes():
    with TestClient(make_app(settings())) as web:
        assert [what for what, good, _ in smoke(web, A, B) if not good] == []


def test_a_failed_answer_shows_no_secret_and_leaves_nothing_behind(caplog):
    model = Model(seen=[], fail=True)
    with TestClient(make_app(settings(), model=model)) as web:
        assert ask(web, A, "c", "first")[2][0] == "problem"
        assert "10.0.0.7" not in web.get("/chats/c", headers=as_user(A)).text + caplog.text
        model.fail = False
        assert ask(web, A, "c", "second")[2][0] == "done"
        assert model.seen[-1] == ["second"]
        assert ask(web, A, "c", "third")[2][0] == "done"
        assert [t for t in model.seen[-1] if t in ("first", "second", "third")] == ["second", "third"]


def test_one_question_at_a_time_in_a_conversation_and_a_limit_for_all():
    with TestClient(make_app(settings(AT_ONCE="2"), model=Model(seen=[], wait=0.6))) as web:
        results = []
        def go(token, chat):
            results.append(ask(web, token, chat, "hi")[2][0])
        workers = [threading.Thread(target=go, args=x) for x in ((A, "one"), (B, "one"))]
        for w in workers:
            w.start()
        time.sleep(0.2)
        assert web.get("/chats/one", headers=as_user(A)).json()["working"]
        assert ask(web, A, "one", "again")[2][0] == 409
        assert ask(web, A, "two", "more")[2][0] == 503
        assert web.delete("/chats/one", headers=as_user(A)).status_code == 409
        assert web.get("/health").status_code == 200
        for w in workers:
            w.join()
        assert results == ["done", "done"]
        assert ask(web, A, "two", "more")[2][0] == "done"


def test_the_day_limits():
    with TestClient(make_app(settings(PER_DAY="2", ALL_PER_DAY="3"), model=Model(seen=[]))) as web:
        assert [ask(web, A, "c", "x")[2][0] for _ in range(3)] == ["done", "done", 429]
        assert [ask(web, B, "c", "x")[2][0] for _ in range(2)] == ["done", 429]


def test_the_minute_moves_on():
    now = [0.0]
    limit = MinuteLimit(2, now=lambda: now[0])
    assert [limit.wait("a"), limit.wait("a"), limit.wait("b")] == [0, 0, 0]
    now[0] = 30
    assert limit.wait("a") == 31
    now[0] = 60
    assert limit.wait("a") == 0


def test_a_sign_of_life_and_safe_lines():
    import queue
    pieces = queue.Queue()
    threading.Timer(0.25, lambda: (pieces.put(("piece", {"text": "a\n\nevent: done"})), pieces.put(None))).start()
    got = list(feed(pieces, 0.1))
    assert got[:2] == [": still working\n\n"] * 2
    assert got[-1].count("\n\n") == 1 and json.loads(got[-1].split("data: ")[1]) == {"text": "a\n\nevent: done"}
    assert event("x", 1).endswith("\n\n")


def test_large_messages_are_refused_early():
    with TestClient(make_app(settings(), model=Model(seen=[]))) as web:
        assert web.post("/chats/c", content=b"x" * 30_000).status_code == 413
        assert web.post("/chats/c", content=iter([b"x"] * 10)).status_code == 413
        assert web.post("/chats/c", json={"text": "x" * 2001}, headers=as_user(A)).status_code == 422


def test_the_model_comes_from_the_settings():
    local = make_model(settings(MODEL="ollama:qwen3:8b"))
    cloud = make_model(settings(MODEL="ollama:gemma4:31b", MODEL_URL="https://ollama.com", OLLAMA_API_KEY="k-123"))
    assert (local.model, local.base_url, cloud.model, cloud.base_url) == ("qwen3:8b", "http://localhost:11434", "gemma4:31b", "https://ollama.com")
    assert cloud._client._client.headers["authorization"] == "Bearer k-123"
    assert "authorization" not in local._client._client.headers


@pytest.mark.parametrize("bad", [
    {}, {"USER_TOKENS": "asha:tooshort"}, {"USER_TOKENS": f"asha:{A},ravi:{A}"}, {"USER_TOKENS": f"asha:{A}", "PER_DAY": "SECRETMANY"},
    {"USER_TOKENS": f"asha:{A}", "MODEL": "ollama:x", "MODEL_URL": "https://ollama.com"},
    {"USER_TOKENS": f"asha:{A}", "MODEL": "ollama:x", "MODEL_URL": "http://far.example", "OLLAMA_API_KEY": "SECRETKEY"},
])
def test_wrong_settings_stop_the_start_without_showing_a_value(bad):
    with pytest.raises(SystemExit) as stopped:
        read_settings(bad)
    assert not any(x in str(stopped.value) for x in ("SECRET", "tooshort", A))


def test_one_user_cannot_take_all_places():
    with TestClient(make_app(settings(), model=Model(seen=[], wait=0.6))) as web:
        results = []
        workers = [threading.Thread(target=lambda c=c: results.append(ask(web, A, c, "hi")[2][0])) for c in ("one", "two")]
        for w in workers:
            w.start()
        time.sleep(0.2)
        assert ask(web, A, "three", "hi")[2][0] == 429
        assert ask(web, B, "one", "hi")[2][0] == "done"
        for w in workers:
            w.join()
        assert results == ["done", "done"]


def test_no_question_starts_while_a_conversation_is_deleted(monkeypatch):
    from langgraph.checkpoint.memory import InMemorySaver
    old = InMemorySaver.delete_thread
    monkeypatch.setattr(InMemorySaver, "delete_thread", lambda self, key: (time.sleep(0.5), old(self, key))[1])
    with TestClient(make_app(settings(), model=Model(seen=[]))) as web:
        assert ask(web, A, "c", "hi")[2][0] == "done"
        worker = threading.Thread(target=lambda: web.delete("/chats/c", headers=as_user(A)))
        worker.start()
        time.sleep(0.2)
        assert ask(web, A, "c", "again")[2][0] == 409
        worker.join()
        assert web.get("/chats/c", headers=as_user(A)).status_code == 404
        assert ask(web, A, "c", "new")[2][0] == "done"


def test_a_broken_sign_is_refused_and_reading_has_a_limit():
    with TestClient(make_app(settings(), model=Model(seen=[]))) as web:
        broken = web.post("/chats/c", content=json.dumps({"text": "a \ud83d b"}), headers={**as_user(A), "Content-Type": "application/json"})
        assert broken.status_code == 422
        assert {web.get("/chats/none", headers=as_user(A)).status_code for _ in range(120)} == {404}
        assert web.get("/chats/none", headers=as_user(A)).status_code == 429
        assert web.get("/chats/none", headers=as_user(B)).status_code == 404
