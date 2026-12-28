import json

from app import lessons
from tools import students

ALL = lessons.load()


class Fake:
    seen: list = []

    def __init__(self, **kw):
        self.model = kw["model"]

    def invoke(self, messages):
        Fake.seen.append(messages)
        return type("R", (), {"content": "word " * 200})()


def test_in_the_exam_a_student_sees_only_the_own_notes(tmp_path, monkeypatch):
    monkeypatch.setattr(students, "ChatOllama", Fake)
    some = [x for x in ALL if x["id"] in ("s0-01", "s0-02", "s1-01")]
    students.take_course(tmp_path, some)
    book = students.rows(tmp_path / "notebooks.jsonl")
    assert len(book) == 3 * len(students.STUDENTS) and all(len(r["note"].split()) <= students.STUDENTS[r["who"]]["words"] for r in book)
    Fake.seen = []
    students.sit_exam(tmp_path, some)
    for system, (_, text) in Fake.seen:
        for x in some:
            assert x["explain"][:80] not in text and x["run"]["code"].strip() not in text
            assert not any(r["a"] in text for r in x["recall"] if len(r["a"]) > 30)
    asked = [t for _, (_, t) in Fake.seen if "MY NOTEBOOK:" in t and some[0]["recall"][0]["q"] in t]
    assert asked and all(some[1]["title"] in t and some[2]["title"] not in t for t in asked)   # the stage, and not the next one
    before = len(Fake.seen)
    students.sit_exam(tmp_path, some)
    assert len(Fake.seen) == before   # goes on where it stopped


def test_the_report_counts(tmp_path):
    marks = [{"who": "Asha", "lesson": "s0-01", "kind": "course", "n": n, "way": w, "right": w == "stage"} for n in range(2) for w in ("empty", "stage")] + [{"who": "test", "lesson": "s0-01", "kind": "course", "n": 0, "way": "known right", "right": True}]
    (tmp_path / "marks.jsonl").write_text("\n".join(map(json.dumps, marks)))
    text = students.report(tmp_path)
    assert "accepted 1/1" in text and "0/2" in text and "2/2" in text
