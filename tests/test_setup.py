"""The setup must repair what goes wrong. Here things go wrong on purpose."""
import http.server
import re
import subprocess
import sys
import threading
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import setup  # noqa: E402


@pytest.fixture(autouse=True)
def quiet(monkeypatch, tmp_path):
    monkeypatch.setattr(setup, "OWN", tmp_path)
    monkeypatch.setattr(setup, "LOG", tmp_path / "log.txt")
    monkeypatch.setattr(setup, "online", lambda: True)
    monkeypatch.setattr(setup.time, "sleep", lambda s: None)


class Broken(setup.Step):
    """Works only after its cure was used. says is the message of each failure."""
    title = "a part"

    def __init__(self, says, cure=None, after=0):
        self.says, self.cure, self.after, self.used, self.tries = says, cure, after, [], 0
        self.repairs = {k: (k, lambda env, k=k: self.used.append(k)) for k in ("network", "certificate", "damaged", "links", "again")}
        self.general = ["again", "damaged"]

    def check(self):
        if not self.tries or (self.cure not in self.used if self.cure else self.tries <= self.after):
            raise setup.Failed(self.says)

    def do(self, env):
        self.tries += 1


@pytest.mark.parametrize("says, cure", [
    ("error: invalid peer certificate: UnknownIssuer", "certificate"),
    ("Hash mismatch for `torch==2.16.0`", "damaged"),
    ("error: failed to hardlink file: Cross-device link (os error 18)", "links"),
    ("operation timed out", "network"),
    ("ImportError: something nobody has seen before", "again"),
])
def test_the_message_of_the_failure_chooses_the_repair(says, cure):
    step = Broken(says, cure)
    step.achieve()
    assert step.used == [cure]


def test_every_repair_is_used_once_and_then_the_last_message_is_shown():
    step = Broken("strange")
    step.cure = "nothing helps"
    with pytest.raises(setup.Failed, match="strange"):
        step.achieve()
    assert step.used == ["again", "damaged"] and step.tries == 3


def test_a_line_that_breaks_often_is_tried_again_and_again():
    step = Broken("Connection reset by peer", after=7)
    step.achieve()
    assert step.tries == 8 and step.used == ["network"]


def test_too_little_free_memory_never_deletes_a_model(monkeypatch):
    asked = []
    model = setup.Model("qwen3:8b", 5.2, False)
    monkeypatch.setattr(model, "do", lambda env: asked.append("pull"))
    monkeypatch.setattr(model, "remove", lambda env: asked.append("DELETE"))
    for says, kind in (("model requires more system memory (5.5 GiB) than is available", setup.Impossible), ("llama runner process has terminated: exit status 2", setup.Failed), ("412: requires a newer version of Ollama", setup.Impossible)):
        monkeypatch.setattr(model, "check", lambda says=says: (_ for _ in ()).throw(setup.Failed(says)))
        with pytest.raises(kind):
            model.achieve()
    assert "DELETE" not in asked
    monkeypatch.setattr(model, "check", lambda: None if "DELETE" in asked else (_ for _ in ()).throw(setup.Failed("digest mismatch, file must be downloaded again")))
    model.achieve()


def test_an_error_nobody_expected_is_repaired_like_the_others():
    step = Broken("")
    step.check = lambda: None if step.used else [][1]
    step.achieve()
    assert step.used == ["again"]


def test_an_unknown_certificate_is_not_called_a_missing_connection(monkeypatch):
    monkeypatch.undo()

    def fetch(*_, **__):
        raise setup.urllib.error.URLError(setup.ssl.SSLCertVerificationError("unable to get local issuer certificate"))
    monkeypatch.setattr(setup, "fetch", fetch)
    assert setup.online()
    monkeypatch.setattr(setup, "fetch", lambda *_, **__: (_ for _ in ()).throw(setup.urllib.error.URLError("no route")))
    assert not setup.online()


def test_a_damaged_store_of_libraries_is_left_and_everything_is_installed_again(monkeypatch, tmp_path):
    monkeypatch.setattr(setup, "ROOT", tmp_path)
    (tmp_path / ".venv").mkdir()
    env = {}
    setup.fresh_cache(env)
    assert not (tmp_path / ".venv").exists() and env["UV_CACHE_DIR"].startswith(str(tmp_path))


def test_a_full_disk_is_said_at_once():
    step = Broken("write failed: No space left on device (os error 28)")
    step.cure = "nothing"
    with pytest.raises(setup.Impossible, match="disk is full"):
        step.achieve()
    assert step.tries == 1


def test_what_works_already_is_not_done_again():
    step = Broken("")
    step.tries = 1
    step.achieve()
    assert step.tries == 1


def test_it_waits_for_the_internet_and_goes_on(monkeypatch, capsys):
    answers = iter([False, False, False, True, True])
    monkeypatch.setattr(setup, "online", lambda: next(answers))
    Broken("dns error", after=1).achieve()
    assert "Waiting up to" in capsys.readouterr().out
    monkeypatch.setattr(setup, "online", lambda: False)
    with pytest.raises(setup.Impossible, match="no internet"):
        setup.wait_for_internet(0)


def test_a_command_that_hangs_or_is_missing_is_a_failure():
    with pytest.raises(setup.Failed, match="cannot be started"):
        setup.run("no-such-program")
    with pytest.raises(setup.Failed, match="timed out"):
        setup.run("sleep", "30", timeout=0.2)
    with pytest.raises(setup.Failed, match="the reason"):
        setup.run("sh", "-c", "echo the reason; exit 3")


@pytest.fixture
def weak_line():
    """Sends at most 300 KB at a time, and then breaks the connection."""
    data = bytes(range(256)) * 4000

    class Weak(http.server.BaseHTTPRequestHandler):
        asked = []

        def do_GET(self):
            start = int(re.sub(r"\D", "", self.headers.get("Range") or "0"))
            Weak.asked.append(start)
            if self.path == "/gone":
                return self.send_error(404)
            self.send_response(206 if start else 200)
            self.send_header("Content-Length", str(len(data) - start))
            self.end_headers()
            self.wfile.write(data[start:start + 300_000])
            self.close_connection = True

        def log_message(self, *_): ...
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Weak)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    yield f"http://127.0.0.1:{server.server_port}", data, Weak.asked
    server.shutdown()


def test_a_download_goes_on_where_it_broke(weak_line, tmp_path):
    url, data, asked = weak_line
    setup.download(url + "/file", tmp_path / "file")
    assert (tmp_path / "file").read_bytes() == data and asked == sorted(asked) and len(asked) == 4
    with pytest.raises(setup.Failed, match="404"):
        setup.download(url + "/gone", tmp_path / "other")


@pytest.mark.parametrize("mac, machine, system, libc, words", [
    (True, "x86_64", "15.1", None, "Intel"), (True, "arm64", "13.6", None, "macOS 14"),
    (False, "x86_64", "", ("", ""), "Alpine"), (False, "x86_64", "", ("glibc", "2.17"), "glibc 2.28"), (False, "armv7l", "", ("glibc", "2.36"), "armv7l"),
])
def test_a_computer_that_cannot_run_the_course_hears_it_before_any_download(monkeypatch, mac, machine, system, libc, words):
    monkeypatch.setattr(setup, "MAC", mac)
    monkeypatch.setattr(setup, "run", lambda *a, **k: "0")
    monkeypatch.setattr(setup.platform, "machine", lambda: machine)
    monkeypatch.setattr(setup.platform, "mac_ver", lambda: (system, "", ""))
    monkeypatch.setattr(setup.platform, "libc_ver", lambda: libc)
    with pytest.raises(setup.Impossible, match=words):
        setup.suits()


def test_too_little_space_is_said_with_numbers(monkeypatch, tmp_path):
    monkeypatch.setattr(setup, "free_gb", lambda place: 1.5)
    with pytest.raises(setup.Impossible, match=r"about 6 GB .* 1\.5 GB"):
        setup.room(tmp_path, 6, "This")


def test_the_starters_can_be_read_and_know_the_files_they_call():
    for name in ("setup.sh", "start.sh"):
        text = (ROOT / name).read_bytes()
        assert b"\r" not in text and subprocess.run(["sh", "-n", ROOT / name]).returncode == 0
    windows = (ROOT / "setup.ps1").read_text(encoding="utf-8")
    assert windows.isascii(), "Windows PowerShell reads a file without a mark in an old alphabet."
    assert "setup.sh" in windows and "start.sh" in windows and "setup.ps1" in (ROOT / "setup.cmd").read_text() and "-Start" in (ROOT / "start.cmd").read_text()
