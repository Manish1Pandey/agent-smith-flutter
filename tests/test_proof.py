"""The skill check must be fair: right answers pass, wrong ones fail, both forms ask the same, and no help is given."""
import json
from datetime import date

import pytest
from fastapi.testclient import TestClient

from app import lessons, model, proof, runner
from app.server import create_app
from app.store import Store

TASKS = proof.load()
BOTH = [(t["id"], f) for t in TASKS for f in "ab"]
BY_ID = {t["id"]: t for t in TASKS}


def page(tmp_path):
    store = Store(tmp_path / "p.db")
    return TestClient(create_app(store), base_url="http://127.0.0.1", headers={"X-AgentMaster": "1"}), store


@pytest.mark.parametrize("skill, form", BOTH)
def test_right_answers_pass_and_wrong_ones_fail(skill, form):
    t = BY_ID[skill][form]
    result = runner.run(t["solution"], tests=t["tests"])
    assert result["passed"], result["failed"] or result["error"]
    first = runner.run(t["starter"], tests=t["tests"])
    assert not first["passed"] and not first["error"], first["error"]
    assert len(t["wrong"]) >= 3
    for wrong in t["wrong"]:
        assert wrong.strip() != t["solution"].strip()
        result = runner.run(wrong, tests=t["tests"])
        assert not result["passed"] and result["failed"], f"this wrong answer passed or did not start:\n{wrong}\n{result['error']}"


def test_both_forms_are_the_same_size_and_need_no_other_answer():
    known = {x["id"] for x in lessons.load()}
    for t in TASKS:
        assert set(t["lessons"]) <= known
        assert abs(len(t["a"]["solution"].splitlines()) - len(t["b"]["solution"].splitlines())) <= 1
        assert not runner.run(t["a"]["solution"], tests=t["b"]["tests"])["passed"], t["id"]


def test_the_order_of_the_forms():
    for book in (4, 7):
        before, after, later = (proof.form(k, book, {"before": {}}) for k in proof.KINDS)
        assert before == later != after
    assert proof.form("before", 4, {}) != proof.form("before", 7, {})


def test_a_check_from_start_to_report(tmp_path, monkeypatch):
    monkeypatch.setattr(model, "trouble", lambda *a: None)
    c, store = page(tmp_path)
    assert c.post("/api/proof/start/after").status_code == c.post("/api/proof/start/later").status_code == 403
    assert c.post("/api/proof/answer", json={"skill": "data", "seconds": 1}).status_code == 404
    c.post("/api/lessons/s0-01/check", json={"code": "x = 1"})
    assert c.get("/api/lessons/s0-01/hints/1").status_code == 200
    assert c.post("/api/proof/start/before").json() == {"open": "before"}
    # no help while it is open
    ask = {"text": "help", "step": "build"}
    assert {c.get("/api/lessons/s0-01/hints/1").status_code, c.get("/api/lessons/s0-01/solution").status_code, c.post("/api/lessons/s0-01/tutor", json=ask).status_code} == {403}
    shown = c.get("/api/proof").json()
    assert len(shown["tasks"]) == len(TASKS) and not {"tests", "solution", "wrong"} & set(shown["tasks"][0])
    good = BY_ID["data"][proof.form("before", store.book, {})]["solution"]
    assert c.post("/api/proof/answer", json={"skill": "data", "code": good, "sure": 3, "seconds": 90}).json() == {"taken": True}   # not told if it is right
    assert c.post("/api/proof/answer", json={"skill": "data", "code": good, "seconds": 1}).status_code == 409
    c.post("/api/proof/answer", json={"skill": "tool", "skipped": True, "seconds": 3})
    assert c.get("/api/proof").json()["checks"][0]["skills"] == []
    assert c.post("/api/proof/finish").json() == {"finished": "before"}
    first = c.get("/api/proof").json()["checks"][0]
    assert [s["passed"] for s in first["skills"]] == [True] + [False] * (len(TASKS) - 1) and first["closed"]
    assert c.get("/api/lessons/s0-01/solution").status_code == 200
    given = c.get("/api/proof/report").json()
    assert set(given) == {"course", "learner", "lessons_passed_now", "checks"} and "def " not in json.dumps(given) and str(tmp_path) not in json.dumps(given)
    assert given["checks"][0]["skills"][0] == {"skill": "data", "passed": True, "answered": True, "sure": 3, "minutes": 1.5}


def test_when_each_check_opens():
    day = date(2027, 1, 20)
    done = {"before": {"finished": "2027-01-01T10:00:00", "lessons": 0}}
    assert proof.closed("after", done, set(), day) and not proof.closed("after", done, {proof.READY}, day)
    done["after"] = {"finished": "2027-01-10T10:00:00", "lessons": 60}
    assert "24 January 2027" in proof.closed("later", done, {proof.READY}, day)
    assert not proof.closed("later", done, {proof.READY}, date(2027, 1, 24))
    assert proof.closed("before", {"after": done["after"]}, set(), day)


def test_the_third_check_repeats_what_was_done_when_there_was_no_first():
    for book in (4, 7):
        assert proof.form("later", book, {"after": {}}) == proof.form("after", book, {"after": {}})
