"""The skill check: ten tasks without help, before the course, after Stage 4, and once more two weeks later.

There are two forms, a and b, with the same skills and other tasks. Which one comes first is drawn once for each progress file,
so that over many learners neither form can make the course look better. The third check repeats the first form that the learner did."""
import tomllib
from datetime import date, datetime, timedelta
from pathlib import Path

FOLDER = Path(__file__).resolve().parent.parent / "proof"
KINDS = ["before", "after", "later"]
WAIT = 14
READY = "s4-12"  # the ten skills come from Stages 0 to 4, so the second check opens after this project


def load(folder: Path = FOLDER) -> list[dict]:
    return [tomllib.loads(p.read_text(encoding="utf-8")) for p in sorted(folder.glob("*.toml"))]


def form(kind: str, book: int, sittings: dict) -> str:
    first, second = ("a", "b") if book % 2 else ("b", "a")
    return second if kind == "after" or kind == "later" and "before" not in sittings else first


def closed(kind: str, sittings: dict, passed: set[str], today: date) -> str | None:
    """Why this check cannot start now, or None when it can."""
    if kind in sittings:
        return "You have done this check." if sittings[kind]["finished"] else None
    if any(not s["finished"] for s in sittings.values()):
        return "Finish the open check first."
    if kind == "before":
        return "The second check is done, so this one would show nothing." if "after" in sittings else None
    if kind == "after":
        return None if READY in passed else "It opens when you pass the project “Break and repair”."
    if "after" not in sittings:
        return f"It opens {WAIT} days after the second check."
    day = datetime.fromisoformat(sittings["after"]["finished"]).date() + timedelta(days=WAIT)
    return None if today >= day else f"It opens on {day:%d %B %Y}. The wait shows what stays in your memory."


def report(tasks: list[dict], sittings: dict, answers: list[dict], book: int, lessons: int) -> dict:
    """What the learner may share: results only. No name, no code, no path."""
    checks = []
    for kind in KINDS:
        if (s := sittings.get(kind)) and s["finished"]:
            mine = {a["skill"]: a for a in answers if a["kind"] == kind}
            checks.append({"check": kind, "form": form(kind, book, sittings), "day": s["finished"][:10], "lessons_passed_at_start": s["lessons"], "skills": [
                {"skill": t["id"], "passed": bool(a and a["passed"]), "answered": bool(a and not a["skipped"]), "sure": a["sure"] if a else None, "minutes": round(a["seconds"] / 60, 1) if a else None}
                for t in tasks for a in [mine.get(t["id"])]]})
    return {"course": "AgentMaster", "learner": f"{book * 2654435761 % 2**32:08x}", "lessons_passed_now": lessons, "checks": checks}
