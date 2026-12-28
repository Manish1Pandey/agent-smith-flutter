"""Tries the newest library versions in a separate copy and names what breaks. Nothing in this folder changes.
uv run python -m tools.upgrade            all newest versions
uv run python -m tools.upgrade --same     the same versions as now, to see that the copy itself works"""
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LEAVE_OUT = shutil.ignore_patterns(".venv", "data", "__pycache__", ".pytest_cache", "node_modules", ".git")


def loosen(pyproject: str) -> str:
    """Only the version numbers go: "langchain[mcp]==1.7.1" becomes "langchain[mcp]"."""
    head, rest = pyproject.split("dependencies = [", 1)
    block, tail = re.split(r"\n\]", rest, maxsplit=1)
    return head + "dependencies = [" + re.sub(r'"([\w.-]+(?:\[[\w,.-]+\])?)[^"]*"', r'"\1"', block) + "\n]" + tail


def versions(lock: Path) -> dict[str, str]:
    return {p["name"]: p.get("version", "") for p in tomllib.loads(lock.read_text(encoding="utf-8"))["package"]}


def direct(pyproject: Path) -> list[str]:
    return [re.match(r"[\w.-]+", d)[0] for d in tomllib.loads(pyproject.read_text(encoding="utf-8"))["project"]["dependencies"]]


def main(args: list[str]) -> int:
    with tempfile.TemporaryDirectory(prefix="agentmaster-upgrade-") as name:
        copy = Path(name) / "course"
        shutil.copytree(ROOT, copy, ignore=LEAVE_OUT)
        if "--same" not in args:
            file = copy / "pyproject.toml"
            file.write_text(loosen(file.read_text(encoding="utf-8")), encoding="utf-8")
            print("Looking for newer versions and downloading them. This can take some minutes.", flush=True)
            if subprocess.run(["uv", "lock", "-q", "--upgrade"], cwd=copy).returncode:
                return 1
        old, new = versions(ROOT / "uv.lock"), versions(copy / "uv.lock")
        changed = [n for n in direct(ROOT / "pyproject.toml") if old.get(n) != new.get(n)]
        same = "Trying the same versions as now." if "--same" in args else "Every library is already the newest."
        print("\n".join(f"{n}: {old.get(n)} to {new.get(n)}" for n in changed) or same, flush=True)
        if subprocess.run(["uv", "sync", "-q"], cwd=copy).returncode:
            return 1
        lessons = sorted(str(p.relative_to(copy)) for p in (copy / "lessons").glob("*.toml"))
        checked = subprocess.run(["uv", "run", "-q", "python", "-m", "tools.check", *lessons], cwd=copy, capture_output=True, text=True)
        bad = "\n".join(x for x in checked.stdout.splitlines() if not x.startswith("ok"))
        print(bad or checked.stderr or f"All {len(lessons)} lessons still work.", flush=True)
        tests = subprocess.run(["uv", "run", "-q", "pytest", "-q", "-n", "4", "--tb=no", "-p", "no:cacheprovider"], cwd=copy, capture_output=True, text=True)
        print("\n".join(tests.stdout.splitlines()[-12:]))
        return int(checked.returncode or tests.returncode)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
