"""Runs everything in a lesson for real.  uv run python -m tools.check lessons/s1-01-x.toml ...

Add --model to also run everything that needs the live local model: examples, and each practice in [real],
where the starter must miss the goal and the solution must reach it, on the hidden cases too.
"""
import os
import sys
import tomllib
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory

from app import lessons, runner


def check(lesson: dict, live: bool = False) -> list[str]:
    bad = lessons.problems(lesson)
    if bad:
        return bad
    if lesson["needs"] != "model" or live:
        training = lesson["needs"] == "training"
        result = runner.run(lesson["run"]["code"], timeout=300 if training else 120 if live else 20, limits=runner.HEAVY if training else runner.LIGHT)
        if result["error"]:
            bad.append(f"run failed: {result['error']}")
        elif not result["output"].strip():
            bad.append("run printed nothing")
    broken = lesson["break"]
    result = runner.run(broken["code"])
    kind = (result["error"] or {}).get("type")
    if broken["expect"] == "WrongResult":
        if result["error"]:
            bad.append(f"break should give a wrong result, but it failed: {result['error']}")
        elif broken["shows"] not in result["output"]:
            bad.append(f"break should print {broken['shows']!r}, but printed {result['output']!r}")
    elif kind != broken["expect"]:
        bad.append(f"break should cause {broken['expect']}, but got {result['error']}")
    exercise = lesson["exercise"]
    result = runner.run(exercise["solution"], tests=exercise["tests"])
    if not result["passed"]:
        bad.append(f"solution does not pass: {result['failed'] or result['error']}")
    if runner.run(exercise["starter"], tests=exercise["tests"])["passed"]:
        bad.append("starter already passes")
    if live and "real" in lesson:
        real = lesson["real"]
        for part in ("starter", "solution"):
            if part not in real:
                continue
            result = runner.run(real[part], real=real, timeout=240)
            cases = [c for c in result.get("cases", []) if not c["hidden"]]
            secret = [c for c in result.get("cases", []) if c["hidden"]]
            good, found = sum(c["good"] for c in cases), sum(c["good"] for c in secret)
            if result["error"] or result["failed"] or len(cases) != real["cases"] or secret and len(secret) != real["hidden_cases"]:
                bad.append(f"real.{part} did not run every case: {result['error'] or result['failed'] or (len(cases), len(secret))}")
            elif (good >= real["goal"]) != (part == "solution"):
                bad.append(f"real.{part} got {good} of {real['cases']}, and the goal is {real['goal']}")
            elif part == "solution" and found < real["hidden_goal"]:
                bad.append(f"real.solution got {found} of {real['hidden_cases']} hidden cases, and the goal is {real['hidden_goal']}")
            if any(not c["about"] for c in secret):
                bad.append("a hidden case does not say what it is about")
    return bad


def main(args: list[str]) -> int:
    live = "--model" in args
    files = [Path(a) for a in args if a != "--model"]
    items = [tomllib.loads(f.read_text(encoding="utf-8")) for f in files]
    training = any(x.get("needs") == "training" for x in items)
    with TemporaryDirectory() as mine, ThreadPoolExecutor(1 if live or training else 3) as pool:
        os.environ["AGENTMASTER_MINE"] = mine  # a check never replaces a model that the learner trained
        results = list(pool.map(lambda x: check(x, live), items))
    for file, bad in zip(files, results):
        print(("FAIL " if bad else "ok   ") + file.name + "".join(f"\n     - {b}" for b in bad))
    return int(any(results))


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
