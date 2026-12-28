import json

from app import lessons
from tools import classroom

ALL = lessons.load()


def test_the_student_never_reads_the_answers():
    for lesson in ALL:
        text = classroom.notes(lesson)
        assert not any(r["a"].strip() in text for r in lesson["recall"] if len(r["a"]) > 30), lesson["id"]
        assert lesson["exercise"]["solution"].strip() not in text


def test_the_wrong_lesson_is_another_one():
    assert all(classroom.stranger(ALL, n)["id"] != x["id"] for n, x in enumerate(ALL))


def test_the_report_names_a_lesson_that_does_not_help(tmp_path):
    path = str(tmp_path / "c")
    rows = [{"lesson": l, "way": w, "right": l == "good" and w == "after"} for l in ("good", "bad") for w in classroom.WAYS]
    (tmp_path / "c.marks").write_text("\n".join(map(json.dumps, rows)))
    text = classroom.report(path)
    assert "bad: after 0 of 1" in text and "good:" not in text
