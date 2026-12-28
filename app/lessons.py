"""Loads lesson files and refuses incomplete ones."""
import re
import tomllib
from pathlib import Path

FOLDER = Path(__file__).resolve().parent.parent / "lessons"
TEXT = ["id", "title", "problem", "explain", "change"]
NEEDS = {"nothing", "scripted", "model", "training"}


def problems(lesson: dict) -> list[str]:
    bad = [f"missing {k}" for k in TEXT if not str(lesson.get(k, "")).strip()]
    if not isinstance(lesson.get("stage"), int):
        bad.append("stage must be a number")
    if lesson.get("needs") not in NEEDS:
        bad.append(f"needs must be one of {sorted(NEEDS)}")
    if (extra := lesson.get("models")) is not None and (lesson.get("needs") != "model" or not extra or not all(isinstance(m, str) for m in extra)):
        bad.append('models lists the names of the Ollama models that run.code uses, and goes with needs = "model"')
    if (extra := lesson.get("files")) is not None and (lesson.get("needs") != "training" or not extra or not all(isinstance(m, str) for m in extra)):
        bad.append("files lists the folders in models/ that run.code opens, and goes with needs = \"training\"")
    if len(lesson.get("picture", [])) < 2:
        bad.append("picture needs at least two boxes")
    if any(entry.count(" | ") > 1 for entry in lesson.get("picture", [])):
        bad.append("a picture entry is one box, or a fork with two")
    if not lesson.get("run", {}).get("code", "").strip():
        bad.append("missing run.code")
    predict = lesson.get("predict", {})
    options = predict.get("options", [])
    if len(options) < 2 or not isinstance(predict.get("answer"), int) or not 0 <= predict["answer"] < len(options):
        bad.append("predict needs options and a valid answer")
    if not predict.get("question") or not predict.get("why"):
        bad.append("predict needs a question and why")
    broken = lesson.get("break", {})
    if not broken.get("code") or not broken.get("why") or not broken.get("expect"):
        bad.append("break needs code, expect and why")
    if broken.get("expect") == "WrongResult" and not broken.get("shows"):
        bad.append("a WrongResult break needs shows: the wrong text that gets printed")
    exercise = lesson.get("exercise", {})
    bad += [f"missing exercise.{k}" for k in ("task", "starter", "solution", "tests") if not exercise.get(k, "").strip()]
    if len(exercise.get("hints", [])) != 3:
        bad.append("exercise needs exactly three hints")
    recall = lesson.get("recall", [])
    if len(recall) < 2 or any(not r.get("q") or not r.get("a") for r in recall):
        bad.append("recall needs at least two questions with answers")
    if (real := lesson.get("real")) is not None:
        bad += [f"missing real.{k}" for k in ("task", "score", "hidden", "solution", "why") if not str(real.get(k, "")).strip()]
        if (extra := real.get("models")) is not None and (not extra or not all(isinstance(m, str) for m in extra)):
            bad.append("real.models lists the names of the Ollama models that the practice uses")
        for goal, cases in (("goal", "cases"), ("hidden_goal", "hidden_cases")):
            if not isinstance(real.get(goal), int) or not isinstance(real.get(cases), int) or not 1 <= real[goal] <= real[cases]:
                bad.append(f"real needs {cases}, and a {goal} that is not above it")
    return bad


def reading_text(lesson: dict) -> str:
    parts = [lesson["problem"], lesson["explain"], lesson["change"], *lesson["picture"], lesson["predict"]["question"],
             lesson["predict"]["why"], lesson["exercise"]["task"], *lesson["exercise"]["hints"],
             *(lesson["real"][k] for k in ("task", "why") if "real" in lesson)]
    return " ".join(parts)


def early_terms(lessons: list[dict]) -> list[str]:
    """Terms used in an earlier lesson than the one that explains them."""
    first = {}
    for i, lesson in enumerate(lessons):
        for term in lesson.get("terms", []):
            first.setdefault(term, i)
    return [
        f"{lesson['id']} uses '{term}' before {lessons[i]['id']} explains it"
        for term, i in first.items() for lesson in lessons[:i]
        if re.search(rf"\b{re.escape(term)}\b", reading_text(lesson), re.IGNORECASE)
    ]


def load(folder: Path = FOLDER) -> list[dict]:
    lessons, bad = [], []
    for path in sorted(folder.glob("*.toml")):
        lesson = tomllib.loads(path.read_text(encoding="utf-8"))
        bad += [f"{path.name}: {p}" for p in problems(lesson)]
        lessons.append(lesson)
    if not bad:
        bad = early_terms(lessons)
    ids = [x.get("id") for x in lessons]
    if len(ids) != len(set(ids)):
        bad.append("two lessons share an id")
    if bad:
        raise ValueError("Lessons are not ready:\n" + "\n".join(bad))
    return lessons
