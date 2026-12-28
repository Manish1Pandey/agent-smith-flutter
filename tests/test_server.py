import sqlite3

import pytest
from fastapi.testclient import TestClient

from app import lessons
from app import lessons as lesson_files
from app import server
from app.server import create_app
from app.store import Store

HEAD = {"X-AgentMaster": "1"}


def client(tmp_path, items=None, **kw):
    return TestClient(create_app(Store(tmp_path / "p.db"), items), **{"base_url": "http://127.0.0.1", "headers": HEAD, **kw})


def test_other_websites_cannot_run_code(tmp_path):
    body = {"code": "print(1)"}
    assert client(tmp_path, headers={}).post("/api/lessons/s0-01/run", json=body).status_code == 403
    assert client(tmp_path, base_url="http://evil.example").post("/api/lessons/s0-01/run", json=body).status_code == 400
    asked = client(tmp_path).options("/api/lessons/s0-01/run", headers={"Origin": "http://evil.example", "Access-Control-Request-Method": "POST"})
    assert "access-control-allow-origin" not in asked.headers


def test_answer_opens_only_after_a_try_and_is_never_leaked(tmp_path):
    c = client(tmp_path)
    assert not {"solution", "tests", "hints"} & set(c.get("/api/lessons/s0-01").json()["exercise"])
    assert c.get("/api/lessons/s0-01/solution").status_code == 403
    assert c.post("/api/lessons/s0-01/check", json={"code": "total = 1"}).json()["passed"] is False
    assert "ticket * people" in c.get("/api/lessons/s0-01/solution").json()["solution"]


def test_hints_come_one_at_a_time(tmp_path):
    c = client(tmp_path)
    assert len({c.get(f"/api/lessons/s0-01/hints/{n}").json()["hint"] for n in (1, 2, 3)}) == 3
    assert c.get("/api/lessons/s0-01/hints/0").status_code == c.get("/api/lessons/s0-01/hints/4").status_code == 404


def test_next_stage_opens_only_by_passing_the_gate(tmp_path):
    base = lessons.load()[0]
    items = [{**base, "id": "gate", "gate": True}, {**base, "id": "later", "stage": 1}]
    c = client(tmp_path, items)
    assert c.get("/api/lessons/later").status_code == 403
    assert c.post("/api/lessons/later/run", json={"code": "print(1)"}).status_code == 403
    assert c.post("/api/lessons/gate/check", json={"code": base["exercise"]["solution"]}).json()["passed"]
    assert c.get("/api/lessons/later").status_code == 200


def test_missed_question_is_saved(tmp_path):
    c = client(tmp_path)
    assert c.post("/api/reviews", json={"lesson": "s0-01", "question": 0, "remembered": False}).status_code == 200
    assert c.post("/api/reviews", json={"lesson": "s0-01", "question": 9, "remembered": False}).status_code == 404
    assert c.get("/api/reviews").json() == []


def test_half_an_emoji_in_the_code_is_no_failure(tmp_path):
    answer = client(tmp_path).post("/api/lessons/s0-01/check", content='{"code": "print(\'\\ud83d\')"}', headers={"Content-Type": "application/json"})
    assert answer.status_code == 200 and answer.json()["output"] == "?\n"


def test_logging_never_shows_a_hidden_question(tmp_path, monkeypatch):
    monkeypatch.setattr("app.model.trouble", lambda *a: None)
    c, url = client(tmp_path, [real_lesson()]), "/api/lessons/s1-06"
    c.post(url + "/check", json={"code": real_lesson()["exercise"]["solution"]})
    for stream in ("sys.stdout", "sys.stderr"):
        code = f"import logging, sys\nlogging.basicConfig(stream={stream}, level=20)\ncount = []\ndef answer():\n    count.append(1)\n    logging.info('asked %d', len(count))\n    return 'yes'"
        got = c.post(url + "/real", json={"code": code}).json()
        assert got["hidden"]["cases"] == 2 and "asked 2" not in got["output"] + got["notes"], got


def test_page_loads(tmp_path):
    c = client(tmp_path)
    assert "AgentMaster" in c.get("/").text and c.get("/main.dart.js").status_code == 200


def test_page_files_are_served_from_this_mac(tmp_path):
    c = client(tmp_path)
    page = c.get("/").text
    assert "http://" not in page and "https://" not in page
    for name in ("flutter_bootstrap.js", "main.dart.js", "canvaskit/canvaskit.js", "canvaskit/canvaskit.wasm", "icon.svg", "assets/fonts/manrope.woff2", "assets/fonts/inter.woff2", "assets/fonts/jetbrains-mono.woff2"):
        answer = c.get("/" + name)
        assert answer.status_code == 200 and answer.headers["cache-control"] == "no-cache", name
    for address in ("/", "/index.html"):   # another site must not show the course inside its own page
        assert "frame-ancestors 'none'" in c.get(address).headers["content-security-policy"]
    assert c.get("/../app/server.py").status_code == c.get("/%2e%2e/data/progress.db").status_code == 404


def test_review_plan_shows_what_comes_back_and_when(tmp_path):
    c = client(tmp_path)
    assert c.get("/api/reviews/plan").json() == []
    c.post("/api/reviews", json={"lesson": "s0-01", "question": 0, "remembered": False})
    assert c.get("/api/reviews/plan").json() == [{"title": c.get("/api/lessons/s0-01").json()["title"], "step": 0, "days": 1}]
    assert client(tmp_path, headers={}).get("/api/reviews/plan").status_code == 403


CASES = """
case("first", lambda: ns["answer"](), lambda got: got == "yes")
case("breaks", lambda: 1 / 0, lambda got: True)
case("told why", lambda: "no", lambda got: "We needed yes.")
"""


HIDDEN = """
case("secret question one", lambda: ns["answer"](), lambda got: True, about="easy")
case("secret question two", lambda: ns.get("extra", "wrong secret"), lambda got: got == "extra", about="hard")
"""


def real_lesson():
    lesson = next(dict(x) for x in lesson_files.load() if x["id"] == "s1-06")
    return {**lesson, "stage": 0, "real": {"task": "t", "starter": "s", "solution": "the secret", "why": "because", "score": CASES, "cases": 3, "goal": 1,
            "hidden": HIDDEN, "hidden_cases": 2, "hidden_goal": 2}}


def test_real_practice_opens_after_build_and_keeps_the_best_score(tmp_path, monkeypatch):
    monkeypatch.setattr("app.model.trouble", lambda *a: None)
    lesson = real_lesson()
    c, url = client(tmp_path, [lesson]), "/api/lessons/s1-06/real"
    shown = c.get("/api/lessons/s1-06").json()
    state = {"goal": 1, "cases": 3, "best": None, "hidden": None, "hidden_goal": 2, "hidden_cases": 2, "done": False}
    assert shown["real"] == state
    assert "the secret" not in str(shown) and "ns[" not in str(shown["real"])
    assert c.get(url).status_code == c.post(url, json={"code": "x"}).status_code == 403
    assert c.post("/api/lessons/s1-06/check", json={"code": lesson["exercise"]["solution"]}).json()["passed"]
    assert c.get(url).json() == {"task": "t", "starter": "s", "own": lesson["exercise"]["solution"], "code": None}
    assert c.get(url + "/solution").status_code == 403
    result = c.post(url, json={"code": "def answer():\n    return 'yes'"}).json()
    assert [(x["good"], x["got"], x["why"]) for x in result["cases"]] == [(True, "yes", ""), (False, "", "ZeroDivisionError: division by zero"), (False, "no", "We needed yes.")]
    assert result["hidden"] == {"good": 1, "cases": 2, "goal": 2, "about": ["hard"]}
    assert (result["good"], result["reached"], result["why"]) == (1, False, None), "the hidden goal is not reached yet"
    assert "secret" not in str(result), "a hidden question or its answer went to the page"
    assert c.get("/api/lessons").json()["lessons"][0]["real"] == {**state, "best": 1, "hidden": 1}
    both = c.post(url, json={"code": "extra = 'extra'\ndef answer():\n    return 'yes'"}).json()
    assert (both["hidden"], both["reached"], both["why"]) == ({"good": 2, "cases": 2, "goal": 2, "about": []}, True, "because")
    worse = c.post(url, json={"code": "def answer():\n    return 'no'"}).json()
    assert (worse["good"], worse["hidden"], worse["reached"], worse["why"]) == (0, None, False, None), "below the goal, the hidden cases do not run"
    assert c.get("/api/lessons").json()["lessons"][0]["real"] == {**state, "best": 1, "hidden": 2, "done": True}
    assert c.get(url).json()["code"].endswith("'no'") and c.get(url + "/solution").json()["solution"] == "the secret"
    assert c.post(url, json={"code": "oops("}).json()["error"]["type"] == "SyntaxError"


def test_real_practice_says_what_to_do_when_the_model_is_off(tmp_path, monkeypatch):
    lesson = real_lesson()
    c = client(tmp_path, [lesson])
    c.post("/api/lessons/s1-06/check", json={"code": lesson["exercise"]["solution"]})
    monkeypatch.setattr("app.model.OLLAMA", "http://127.0.0.1:9")
    answer = c.post("/api/lessons/s1-06/real", json={"code": "x = 1"})
    assert answer.status_code == 503 and "Open the Ollama app" in answer.json()["detail"]
    assert c.get("/api/lessons").json()["lessons"][0]["real"]["best"] is None
    monkeypatch.undo()
    monkeypatch.setattr("app.model.MODEL", "missing:1b")
    monkeypatch.setattr("app.model.httpx.get", lambda *a, **k: type("R", (), {"json": lambda self: {"models": [{"name": "other"}]}})())
    assert "ollama pull missing:1b" in c.post("/api/lessons/s1-06/real", json={"code": "x = 1"}).json()["detail"]


def test_lessons_without_real_practice_say_so(tmp_path):
    c = client(tmp_path)
    assert c.get("/api/lessons/s0-01").json()["real"] is None
    assert c.get("/api/lessons/s0-01/real").status_code == 404


def test_printing_never_shows_a_hidden_question(tmp_path, monkeypatch):
    from app import model
    monkeypatch.setattr(model, "trouble", lambda *a: None)
    base = next(x for x in lesson_files.load() if x["id"] == "s1-06")
    part = "case('{0} question', lambda: ns['answer']('{0} question'), lambda a: True, about='it')"
    lesson = {**base, "stage": 0, "real": {"task": "t", "solution": "s", "why": "w", "goal": 1, "cases": 1, "hidden_goal": 1, "hidden_cases": 1,
                                           "score": part.format("known"), "hidden": part.format("secret")}}
    c = client(tmp_path, [lesson])
    c.post("/api/lessons/s1-06/check", json={"code": base["exercise"]["solution"]})
    result = c.post("/api/lessons/s1-06/real", json={"code": "import sys\ndef answer(q):\n    print(q)\n    print(q, file=sys.stderr)\n    return q"}).json()
    assert result["reached"] and "known question" in result["output"] and "secret" not in str(result)


def test_a_later_mistake_never_replaces_the_passed_code(tmp_path):
    base = next(x for x in lesson_files.load() if x["id"] == "s1-06")
    lesson, good = {**base, "stage": 0, "real": {k: v for k, v in base["real"].items() if k != "starter"}}, base["exercise"]["solution"]
    c = client(tmp_path, [lesson])
    for code in (good, "x = 1"):
        c.post("/api/lessons/s1-06/check", json={"code": code})
    mine = c.get("/api/lessons/s1-06").json()["mine"]
    assert (mine["passed"], mine["code"], mine["passed_code"]) == (True, "x = 1", good)
    real = c.get("/api/lessons/s1-06/real").json()
    assert real["own"] == real["starter"] == good


def test_each_progress_file_has_its_own_lasting_number(tmp_path):
    first, again, other = Store(tmp_path / "new" / "a.db"), Store(tmp_path / "new" / "a.db"), Store(tmp_path / "b.db")
    assert first.book == again.book > 0 and first.book != other.book


def test_a_file_from_before_the_new_stage_5_keeps_its_mastery_lessons(tmp_path):
    with sqlite3.connect(tmp_path / "p.db") as db:
        db.execute("CREATE TABLE progress(lesson TEXT PRIMARY KEY, attempts INT NOT NULL DEFAULT 0, passed INT NOT NULL DEFAULT 0, code TEXT, passed_code TEXT)")
        db.execute("CREATE TABLE real(lesson TEXT PRIMARY KEY, best INT NOT NULL, code TEXT, hidden INT)")
        db.execute("CREATE TABLE review(lesson TEXT, question INT, step INT NOT NULL, due TEXT, PRIMARY KEY(lesson, question))")
        db.execute("INSERT INTO progress VALUES('s4-12', 1, 1, 'x', 'x'), ('s5-01', 2, 1, 'one', 'one'), ('s5-04', 1, 1, 'four', 'four')")
        db.execute("INSERT INTO real VALUES('s5-04', 5, 'real four', NULL)")
        db.execute("INSERT INTO review VALUES('s5-03', 0, 0, '2026-01-01')")
    c = client(tmp_path)
    seen = {x["id"]: x for x in c.get("/api/lessons").json()["lessons"]}
    assert {x for x in seen if seen[x]["passed"]} == {"s4-12", "s7-01", "s7-04"} and seen["s7-04"]["real"]["best"] == 5
    assert seen["s7-01"]["open"] and seen["s7-03"]["open"] and not seen["s7-02"]["open"]
    assert c.get("/api/lessons/s7-01").json()["mine"]["code"] == "one" and c.get("/api/lessons/s5-01").json()["mine"]["code"] is None
    assert [x["lesson"] for x in c.get("/api/reviews").json()] == ["s7-03"]
    assert c.post("/api/reviews", json={"lesson": "s7-03", "question": 0, "remembered": True}).status_code == 200
    Store(tmp_path / "p.db").record("s5-01", True, "new")
    assert Store(tmp_path / "p.db").progress()["s5-01"]["code"] == "new"  # it moves only once


def test_a_practice_names_every_model_it_needs(tmp_path, monkeypatch):
    asked = []
    monkeypatch.setattr("app.model.trouble", lambda names=None: asked.append(names) or "Run: ollama pull it")
    base = next(x for x in lessons.load() if "real" in x)
    item = {**base, "stage": 0, "real": {**base["real"], "models": ["embeddinggemma"]}}
    store = Store(tmp_path / "p.db")
    store.record(item["id"], True, "x = 1")
    c = TestClient(create_app(store, [item]), base_url="http://127.0.0.1", headers=HEAD)
    assert c.post(f"/api/lessons/{item['id']}/real", json={"code": "x = 1"}).status_code == 503
    assert asked == [["qwen3:8b", "embeddinggemma"]]


def training_lesson():
    base = next(x for x in lessons.load() if x["stage"] == 0)
    return {**base, "id": "s0-90", "needs": "training", "files": ["small"]}


def test_a_training_lesson_says_how_to_get_its_model_and_gets_more_room(tmp_path, monkeypatch):
    monkeypatch.setattr("app.model.FILES", tmp_path)
    c = client(tmp_path, [training_lesson()])
    missing = c.post("/api/lessons/s0-90/run", json={"code": "x = 1"})
    assert missing.status_code == 503 and "run the setup again" in missing.json()["detail"]
    (tmp_path / "small").mkdir()
    (tmp_path / "small" / "model.safetensors").write_bytes(b"x")
    given = []
    monkeypatch.setattr("app.runner.run", lambda code, tests=None, **more: given.append(more) or {"passed": False})
    c.post("/api/lessons/s0-90/run", json={"code": "x = 1"})
    c.post("/api/lessons/s0-90/check", json={"code": "x = 1"})
    assert given[0]["limits"]["memory_gb"] == 6 and given[0]["timeout"] == 300
    assert "limits" not in given[1] and given[1]["timeout"] == 20


def test_only_one_training_runs_at_a_time(tmp_path, monkeypatch):
    monkeypatch.setattr("app.model.missing_files", lambda names: None)
    c = client(tmp_path, [training_lesson()])
    with server.TRAINING:
        assert c.post("/api/lessons/s0-90/run", json={"code": "x = 1"}).status_code == 429
    assert c.post("/api/lessons/s0-90/run", json={"code": "print(5)"}).json()["output"] == "5\n"
    assert c.post("/api/lessons/s0-90/run", json={"code": "1 / 0"}).json()["error"]["type"] == "ZeroDivisionError"
    assert not server.TRAINING.locked()
