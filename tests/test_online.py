"""Runs the checks of the app in online/ in a separate process, because its file app.py has the same name as this course's own package."""
import subprocess
import sys
from pathlib import Path

ONLINE = Path(__file__).resolve().parent.parent / "online"


def test_the_online_app():
    run = subprocess.run([sys.executable, "-B", "-m", "pytest", "-q", "-c", "/dev/null", "--rootdir", ".", "-p", "no:cacheprovider", "test_app.py"], cwd=ONLINE, capture_output=True, text=True, timeout=120)
    assert run.returncode == 0, run.stdout[-3000:] + run.stderr[-1000:]


def test_no_file_there_holds_a_secret():
    example = (ONLINE / ".env.example").read_text(encoding="utf-8")
    for name in ("USER_TOKENS", "DB_PASSWORD", "OLLAMA_API_KEY"):
        assert f"\n{name}=\n" in example
    assert ".env*" in (ONLINE / ".gitignore").read_text(encoding="utf-8")
