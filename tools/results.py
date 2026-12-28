"""Reads the result files that learners chose to share and shows what they say, and what they do not say.
uv run python -m tools.results folder/*.json"""
import json
import sys
from pathlib import Path
from statistics import median

ORDER = {"before": "before", "after": "after", "later": "2 weeks later"}


def solved(check: dict) -> int:
    return sum(s["passed"] for s in check["skills"])


def summary(files: list[dict]) -> str:
    people = {f["learner"]: {c["check"]: c for c in f["checks"]} for f in sorted(files, key=lambda f: len(f["checks"]))}  # one file for each learner, the fullest
    lines = [f"Learners: {len(people)}", "", "learner   form first  " + "  ".join(f"{ORDER[k]:>13}" for k in ORDER)]
    for name, mine in people.items():
        first = mine.get("before", {}).get("form", "-")
        lines.append(f"{name}  {first:<10}" + "  ".join(f"{str(solved(mine[k])) + ' of ' + str(len(mine[k]['skills'])) if k in mine else '-':>13}" for k in ORDER))
    both = [m for m in people.values() if "before" in m and "after" in m]
    fresh = [m for m in both if m["before"]["lessons_passed_at_start"] == 0]
    if both:
        gains = [solved(m["after"]) - solved(m["before"]) for m in both]
        lines += ["", f"Before and after: {len(both)} learners. {sum(g > 0 for g in gains)} solved more, {sum(g == 0 for g in gains)} the same, {sum(g < 0 for g in gains)} fewer. Middle change: {median(gains):+g} tasks."]
        if len(fresh) < len(both):
            lines.append(f"{len(both) - len(fresh)} of them had passed lessons before the first check, so their change is smaller than the real one.")
        lines += ["", "skill         before  after"]
        for i, s in enumerate(both[0]["before"]["skills"]):
            lines.append(f"{s['skill']:<12}  {sum(m['before']['skills'][i]['passed'] for m in both):>6}  {sum(m['after']['skills'][i]['passed'] for m in both):>5}")
    kept = [m for m in people.values() if "after" in m and "later" in m]
    if kept:
        lines += ["", f"After and two weeks later: {len(kept)} learners. Together they solved {sum(solved(m['after']) for m in kept)} tasks, and later {sum(solved(m['later']) for m in kept)}."]
    forms = {m["before"]["form"] for m in both}
    lines += ["", "What this does not show:",
              "- That this course is better than another one. That needs learners of the other course who do the same checks.",
              f"- A general result. {len(both)} learners with both checks is a small group, so report counts and not percentages." if len(both) < 30 else "- Why it worked. Learners who finish a long course may differ from those who stop.",
              "- Learners who stopped. Ask how many began, and report that number too."]
    if len(forms) == 1:
        lines.append(f"- If the two forms are equally hard: everyone began with form {forms.pop()}.")
    return "\n".join(lines)


if __name__ == "__main__":
    if not sys.argv[1:]:
        raise SystemExit(__doc__)
    print(summary([json.loads(Path(p).read_text(encoding="utf-8")) for p in sys.argv[1:]]))
