"""Brings AgentMaster to the point where it really runs, on macOS, Linux and Linux inside Windows. Started by setup.sh.

Every step has a check that tries the real thing. When the check fails, the step is done, and checked again. When that fails too,
the message of the failure chooses the repair, and then come the general repairs, each one once. So a step ends only when it works
or when nothing is left to try, and then the last message is shown. Uses nothing but Python itself, because nothing else is there yet."""
import fcntl
import hashlib
import json
import os
import platform
import re
import shutil
import signal
import socket
import ssl
import subprocess
import sys
import tarfile
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OWN = ROOT / ".setup"
LOG = OWN / "log.txt"
PYTHON = ROOT / ".venv" / "bin" / "python"
OLLAMA = "http://127.0.0.1:11434"
MAC, WSL = sys.platform == "darwin", "microsoft" in platform.release().lower()
SITES = ["https://pypi.org/simple/uv/", "https://github.com", "https://huggingface.co"]


class Failed(Exception):
    """This try did not work. Another one may."""


class Impossible(Exception):
    """No repair on this computer can help. The text says what a person can do."""


def log(text: str) -> None:
    with LOG.open("a", encoding="utf-8") as f:
        f.write(f"{time.strftime('%Y-%m-%d %H:%M:%S')}  {text}\n")


def say(text: str = "") -> None:
    log(text)
    try:
        print(text, flush=True)
    except OSError:  # the window was closed
        pass


def run(*command, env: dict | None = None, timeout: float = 3600, show: bool = False) -> str:
    """The output of a command. A command that fails, hangs or does not exist is a Failed with the end of what it said."""
    log("$ " + " ".join(map(str, command)) + (f"   {env}" if env else ""))
    try:
        process = subprocess.Popen([str(c) for c in command], cwd=ROOT, env={**os.environ, **(env or {})}, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
    except OSError as exc:
        raise Failed(f"{command[0]} cannot be started: {exc}") from exc
    said, end = b"", time.monotonic() + timeout
    os.set_blocking(process.stdout.fileno(), False)
    try:
        while True:
            part = process.stdout.read()
            if part:
                said += part
                with LOG.open("ab") as f:
                    f.write(part)
                if show:
                    sys.stdout.write(part.decode("utf-8", "replace"))
                    sys.stdout.flush()
            elif process.poll() is not None:
                break
            elif time.monotonic() > end:
                raise Failed(f"{Path(str(command[0])).name} did not finish within {timeout / 60:.0f} minutes: timed out")
            else:
                time.sleep(0.05)
    finally:
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
    text = said.decode("utf-8", "replace")
    if process.returncode:
        raise Failed(text.strip()[-3000:] or f"{command[0]} ended with code {process.returncode}")
    return text


def fetch(url: str, body: dict | None = None, timeout: float = 10):
    ask = urllib.request.Request(url, json.dumps(body).encode() if body is not None else None, {"Content-Type": "application/json", "User-Agent": "setup"})
    here = url.startswith("http://127.0.0.1")  # a proxy must not get what stays on this computer
    return (urllib.request.build_opener(urllib.request.ProxyHandler({})) if here else urllib.request.build_opener()).open(ask, timeout=timeout)


def online() -> bool:
    for site in SITES:
        try:
            fetch(site).close()
            return True
        except urllib.error.HTTPError:
            return True  # it answered
        except urllib.error.URLError as exc:
            if isinstance(exc.reason, ssl.SSLCertVerificationError):
                return True  # it was reached, and only its certificate is not known here
        except (OSError, ValueError):
            pass
    return False


def wait_for_internet(minutes: float = 15) -> None:
    if online():
        return
    say(f"   There is no internet connection. Waiting up to {minutes:.0f} minutes for it ...")
    end = time.monotonic() + minutes * 60
    while time.monotonic() < end:
        time.sleep(5)
        if online():
            say("   The internet is back.")
            return
    raise Impossible("There is no internet connection. Connect this computer and run the setup again. It goes on where it stopped.")


def free_gb(place: Path) -> float:
    while not place.exists():
        place = place.parent
    return shutil.disk_usage(place).free / 1e9


def room(place: Path, gb: float, what: str) -> None:
    if (free := free_gb(place)) < gb:
        raise Impossible(f"{what} needs about {gb:.0f} GB of free space, and there are {free:.1f} GB. Free some space and run the setup again.")


def last_words(error: Exception | str) -> str:
    """The line that tells most: the last one with an error in it, or else the last one."""
    lines = [x.strip() for x in str(error).splitlines() if x.strip()]
    return next((x for x in reversed(lines) if re.search(r"error|failed|not |cannot", x, re.I)), lines[-1] if lines else type(error).__name__)[:260]


# The kind of a failure, from its own words. Every step says which repair it has for a kind.
KINDS = {"memory": r"more system memory|out of memory|cannot allocate memory", "space": r"no space left|disk quota|os error 28|errno 28", "certificate": r"certificate|self.signed|unknownissuer",
         "network": r"timed? ?out|connection|dns|resolve|network|unreachable|temporarily|reset by peer|broken pipe|incomplete|eof|50[0-9]|429|error sending request|failed to (fetch|download)|locate the file",
         "damaged": r"hash|checksum|digest|corrupt|invalid (zip|header|gzip)|bad magic|safetensor|truncated|unexpected end|unable to load model", "rights": r"permission denied|operation not permitted|os error (1|13)\b|read-only",
         "links": r"hard ?link|reflink|clone|cross-device|os error 18", "old": r"newer version|unsupported.*(lock|revision)|unknown (field|argument|option)|unexpected argument|out of date"}


def kinds(error: Exception | str) -> list[str]:
    return [k for k, words in KINDS.items() if re.search(words, str(error), re.I)]


class Step:
    """check() raises Failed when the real thing does not work. do(env) makes it. repairs: kind -> (what it does in words, function(env)). general: the kinds to try when the message says nothing, in this order."""
    title, hard, repairs, general = "", False, {}, []

    def check(self): ...
    def do(self, env: dict): ...

    def achieve(self) -> None:
        say(f"\n{self.title}")
        try:
            self.check()
            say("   Ready already.")
            return
        except Impossible:
            raise
        except Exception as exc:
            log(f"check: {type(exc).__name__}: {exc}")
        env, used, tries = {}, set(), 0
        while True:
            tries += 1
            try:
                self.do(env)
                self.check()
                say("   Ready." if tries == 1 else f"   Ready, after {tries} tries.")
                return
            except Impossible:
                raise
            except Exception as exc:  # what nobody expected is a failure like the others
                last = exc if isinstance(exc, Failed) else Failed(f"{type(exc).__name__}: {exc}")
            log(f"try {tries} failed: {last}")
            found = kinds(last)
            if "space" in found:
                raise Impossible(f"The disk is full. Free some space and run the setup again. {last_words(last)}")
            if "memory" in found:
                raise Impossible("There is too little free memory just now. Close other programs and run the setup again.")
            if "network" in found and "certificate" not in found:
                wait_for_internet()
            general = [] if "network" in found and tries < 9 else self.general  # a weak line is no reason to throw away what is here
            choice = next((k for k in [*found, *general] if k in self.repairs and k not in used), None)
            if choice:
                used.add(choice)
                words, repair = self.repairs[choice]
                say(f"   That did not work: {last_words(last)}\n   Repair: {words}")
                repair(env)
            elif "network" in found and tries < 12:  # the line comes and goes: what was loaded is kept, so every try gets further
                pause = min(60, 3 * 2 ** (tries - len(used)))
                say(f"   The connection broke. Trying again in {pause} seconds ...")
                time.sleep(pause)
            else:
                raise last


def uv(*command, env=None, **how) -> str:
    return run("uv", *command, env=env, **how)


def new_uv(env: dict) -> None:
    run("sh", "-c", "curl -fsSL https://astral.sh/uv/install.sh -o .setup/uv-install.sh && sh .setup/uv-install.sh", env={"UV_UNMANAGED_INSTALL": str(OWN / "bin")}, timeout=300)


def fresh_cache(env: dict) -> None:
    """The cache that other projects use too stays as it is. The libraries go too, because what is installed would not be installed again."""
    new_libraries(env)
    shutil.rmtree(OWN / "cache", ignore_errors=True)
    env["UV_CACHE_DIR"] = str(OWN / "cache")


def own_certificates(env: dict) -> None:
    """Company networks open every connection with a certificate of their own, which only the computer itself knows."""
    if MAC:
        file = OWN / "ca.pem"
        file.write_text(run("security", "find-certificate", "-a", "-p", "/Library/Keychains/System.keychain", "/System/Library/Keychains/SystemRootCertificates.keychain"), encoding="utf-8")
    else:
        file = next((p for p in map(Path, ("/etc/ssl/certs/ca-certificates.crt", "/etc/pki/tls/certs/ca-bundle.crt", "/etc/ssl/ca-bundle.pem", "/etc/ssl/cert.pem")) if p.exists()), None)
    if file:
        os.environ["SSL_CERT_FILE"] = os.environ["REQUESTS_CA_BUNDLE"] = str(file)
    os.environ["UV_SYSTEM_CERTS"] = os.environ["UV_NATIVE_TLS"] = "1"


CERTIFICATES = ("use the certificates of this computer, as company networks need it.", own_certificates)


def new_libraries(env: dict) -> None:
    shutil.rmtree(ROOT / ".venv", ignore_errors=True)


class Libraries(Step):
    title, hard = "Python and the libraries of the course", True
    repairs = {"old": ("a newest copy of the program uv, only for this folder.", new_uv),
               "certificate": CERTIFICATES,
               "network": ("fewer downloads at the same time, and more patience.", lambda env: env.update(UV_HTTP_TIMEOUT="300", UV_CONCURRENT_DOWNLOADS="2", UV_HTTP_RETRIES="8")),
               "links": ("copy the files instead of linking them.", lambda env: env.update(UV_LINK_MODE="copy")),
               "damaged": ("download everything again, into a new place.", fresh_cache),
               "again": ("delete the libraries and install them again.", new_libraries),
               "python": ("use uv's own Python instead of the one on this computer.", lambda env: (new_libraries(env), env.update(UV_PYTHON_PREFERENCE="only-managed")))}
    general = ["again", "python", "links", "damaged", "old"]

    def check(self):
        if not PYTHON.exists():
            raise Failed("The libraries are not here yet.")
        run(PYTHON, "-B", "-c", "import fastapi, uvicorn, httpx, langchain, langgraph, langchain_ollama, langchain_chroma, numpy, torch, transformers, peft, deepagents, psycopg, pypdf, app.server", timeout=300)
        # three lessons as a learner meets them: plain Python, a graph, and a network that learns
        run(PYTHON, "-B", "-m", "tools.check", *(next((ROOT / "lessons").glob(name + "*")) for name in ("s0-01", "s2-01", "s8-01")), timeout=600)

    def do(self, env):
        have = sum(1 for _ in (ROOT / ".venv").glob("lib/python*/site-packages/*.dist-info"))
        if have < 50:
            room(ROOT, 4, "This step")
            say("   Downloading. On a slow line this can take a long time ...")
        uv("sync", "--frozen", env=env, show=sys.stdout.isatty())


class SmallModels(Step):
    title = "Three small models for the lessons about training (510 MB)"

    def delete_damaged(env):
        for file in SmallModels.damaged():
            file.unlink(missing_ok=True)
            shutil.rmtree(file.parent / ".cache", ignore_errors=True)

    repairs = {"damaged": ("delete the damaged files and download them again.", delete_damaged),
               "certificate": CERTIFICATES,
               "network": ("the simpler way of downloading, with more patience.", lambda env: env.update(HF_HUB_DISABLE_XET="1", HF_HUB_DOWNLOAD_TIMEOUT="60"))}
    general = ["damaged", "network"]

    @staticmethod
    def damaged() -> list[Path]:
        return [Path(x) for x in json.loads(run(PYTHON, "-B", "-c", """
import json
from safetensors import safe_open
from app.model import FILES
from tools.get_models import MODELS
bad = []
for name in MODELS:
    file = FILES / name.split("/")[1] / "model.safetensors"
    try:
        with safe_open(file, "pt") as f:
            [f.get_slice(k)[:1] if f.get_slice(k).get_shape() else f.get_tensor(k) for k in f.keys()]
    except Exception:
        bad.append(str(file))
print(json.dumps(bad))""", timeout=300).splitlines()[-1])]

    def check(self):
        if bad := self.damaged():
            raise Failed("Missing or damaged: " + ", ".join(p.parent.name for p in bad))

    def do(self, env):
        room(ROOT, 1.5, "This step")
        if any(p.exists() for p in self.damaged()):
            SmallModels.delete_damaged(env)
        run(PYTHON, "-B", "-m", "tools.get_models", env=env, timeout=7200)


def is_course(port: int) -> bool:
    """Whether the course of this folder answers here. Another copy of it is another program."""
    try:
        with fetch(f"http://127.0.0.1:{port}/", timeout=5) as page:
            return page.headers.get("X-Folder") == hashlib.sha256(str(ROOT).encode()).hexdigest()[:16]
    except (OSError, ValueError):
        return False


def taken_in_windows() -> set[int]:
    """Linux inside Windows does not see which addresses Windows itself uses, and the browser runs in Windows."""
    if not WSL:
        return set()
    try:
        return set(map(int, run("powershell.exe", "-NoProfile", "-Command", "[Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port", timeout=30).split()))
    except (Failed, ValueError):
        return set()


def is_free(port: int) -> bool:
    with socket.socket() as s:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        try:
            s.bind(("127.0.0.1", port))
            return True
        except OSError:
            return False


class Course(Step):
    title, hard = "The course itself", True
    process, port = None, None
    general = ["again"]
    repairs = {"again": ("start it once more, at another address.", lambda env: env.update(other="1"))}

    def check(self):
        for port in [self.port] if self.port else range(8765, 8775):
            if is_course(port):
                Course.port = port
                lessons = json.load(fetch_page(port, "/api/lessons"))
                if not lessons:
                    raise Failed("The page opens, but it has no lessons.")
                return
        raise Failed("The course does not run yet.")

    def do(self, env):
        self.stop()
        first, windows = 8766 if env.get("other") else 8765, taken_in_windows()
        Course.port = next((p for p in range(first, first + 40) if p not in windows and is_free(p)), None)
        if not self.port:
            raise Failed("No free address was found on this computer.")
        if self.port != 8765:
            say(f"   Another program uses the usual address, so the course takes http://127.0.0.1:{self.port}")
        with LOG.open("ab") as out:
            Course.process = subprocess.Popen([str(PYTHON), "-B", "-m", "uvicorn", "app.server:create_app", "--factory", "--host", "127.0.0.1", "--port", str(self.port)], cwd=ROOT, stdin=subprocess.DEVNULL, stdout=out, stderr=out, start_new_session=True)
        end = time.monotonic() + 90
        while time.monotonic() < end and not is_course(self.port):
            if self.process.poll() is not None:
                raise Failed("The course ended at once: " + last_words("\n".join(LOG.read_text(encoding="utf-8", errors="replace").splitlines()[-6:])))
            time.sleep(0.3)

    @classmethod
    def stop(cls):
        if cls.process and cls.process.poll() is None:
            cls.process.terminate()
            try:
                cls.process.wait(10)
            except subprocess.TimeoutExpired:
                cls.process.kill()
                cls.process.wait()


def fetch_page(port: int, path: str):
    return urllib.request.build_opener(urllib.request.ProxyHandler({})).open(urllib.request.Request(f"http://127.0.0.1:{port}{path}", headers={"X-AgentMaster": "1"}), timeout=20)


def ollama_program() -> str | None:
    places = [OWN / "ollama/bin/ollama", shutil.which("ollama"), "/usr/local/bin/ollama", "/opt/homebrew/bin/ollama", "/usr/bin/ollama",
              *(p / "Ollama.app/Contents/Resources/ollama" for p in (Path("/Applications"), Path.home() / "Applications"))]
    return next((str(p) for p in places if p and os.access(p, os.X_OK)), None)


def download(url: str, file: Path) -> None:
    """Goes on where an earlier try stopped."""
    part = file.with_name(file.name + ".part")
    for _ in range(40):
        have = part.stat().st_size if part.exists() else 0
        ask = urllib.request.Request(url, headers={"User-Agent": "setup", **({"Range": f"bytes={have}-"} if have else {})})
        try:
            with urllib.request.urlopen(ask, timeout=60) as answer:
                if have and answer.status != 206:
                    have = 0
                full = have + int(answer.headers.get("Content-Length") or 0)
                with part.open("ab" if have else "wb") as f:
                    shown = time.monotonic()
                    while block := answer.read(1 << 20):
                        f.write(block)
                        if time.monotonic() - shown > 10:
                            shown = time.monotonic()
                            say(f"   {f.tell() / 1e6:.0f} of {full / 1e6:.0f} MB")
            if part.stat().st_size >= full:
                part.replace(file)
                return
        except urllib.error.HTTPError as exc:
            if exc.code == 416:  # the part is longer than the file: another version was published meanwhile
                part.unlink(missing_ok=True)
            elif exc.code < 500:
                raise Failed(f"{url} answered {exc.code}") from exc
        except OSError as exc:
            log(f"download: {exc}")
            if {"space", "certificate"} & set(kinds(exc)):
                raise Failed(str(exc)) from exc
            wait_for_internet()
        time.sleep(2)
    raise Failed(f"{url} could not be downloaded: the connection breaks again and again")


class Ollama(Step):
    title = "Ollama, the program that runs the tutor's model"
    general = ["start", "damaged"]

    def own_copy(env):
        shutil.rmtree(OWN / "ollama", ignore_errors=True)
        for old in OWN.glob("ollama-*"):
            old.unlink()
        env["install"] = env["own"] = "1"

    repairs = {"start": ("start it in the plain way.", lambda env: env.update(plain="1")), "damaged": ("download a new copy, only for this folder.", own_copy), "certificate": CERTIFICATES}

    def check(self):
        try:
            json.load(fetch(OLLAMA + "/api/version", timeout=5))["version"]
        except (OSError, ValueError, KeyError) as exc:
            raise Failed("Ollama does not answer.") from exc

    def install(self, own=False):
        room(OWN, 1 if MAC else 6, "This step")
        say("   Downloading Ollama ...")
        if MAC:
            file = OWN / "ollama-mac.zip"
            download("https://ollama.com/download/Ollama-darwin.zip", file)
            home = Path("/Applications") if os.access("/Applications", os.W_OK) else Path.home() / "Applications"
            home.mkdir(exist_ok=True)
            if own or (home / "Ollama.app").exists():  # one that is here and does not start is kept, not overwritten
                home = OWN
                shutil.rmtree(OWN / "Ollama.app", ignore_errors=True)
            run("ditto", "-x", "-k", file, home, timeout=600)
            if home == OWN:
                (OWN / "ollama/bin").mkdir(parents=True, exist_ok=True)
                (OWN / "ollama/bin/ollama").unlink(missing_ok=True)
                (OWN / "ollama/bin/ollama").symlink_to(OWN / "Ollama.app/Contents/Resources/ollama")
        else:
            machine = {"x86_64": "amd64", "aarch64": "arm64", "arm64": "arm64"}[platform.machine()]
            file = OWN / f"ollama-{machine}.tar.zst"
            download(f"https://ollama.com/download/ollama-linux-{machine}.tar.zst", file)
            place = OWN / "ollama"
            shutil.rmtree(place, ignore_errors=True)
            try:
                with tarfile.open(file, "r|zst") as pack:
                    pack.extractall(place, filter="tar")
            except Exception as exc:
                file.unlink(missing_ok=True)
                raise Failed(f"The download is corrupt or could not be unpacked: {exc}") from exc
        file.unlink(missing_ok=True)

    def do(self, env):
        if env.pop("install", None) or not ollama_program():
            self.install(own="own" in env)
        program = ollama_program()
        if not program:
            raise Failed("Ollama was unpacked, but its program is not there: corrupt download.")
        app = next((p for p in (Path("/Applications/Ollama.app"), Path.home() / "Applications/Ollama.app") if MAC and p.exists()), None)
        server = None
        if app and not env.get("plain") and not (OWN / "ollama/bin/ollama").exists():
            run("open", "-g", app, timeout=60)
        else:
            with (OWN / "ollama.txt").open("ab") as out:
                server = subprocess.Popen([program, "serve"], env={**os.environ, "OLLAMA_HOST": "127.0.0.1:11434"}, stdin=subprocess.DEVNULL, stdout=out, stderr=out, start_new_session=True)
        end = time.monotonic() + 40
        while time.monotonic() < end:
            try:
                return self.check()
            except Failed:
                time.sleep(0.5)
        if server and server.poll() is None:
            server.kill()
            server.wait()
        raise Failed("Ollama was started, but it does not answer.")


class Model(Step):
    def __init__(self, name: str, gb: float, embeds: bool):
        self.name, self.gb, self.embeds = name, gb, embeds
        self.title = f"The model {name} ({gb} GB)"

    def remove(self, env):
        """Only when Ollama itself says that the file is damaged. A model that is slow, or has too little memory, is healthy."""
        try:
            urllib.request.build_opener(urllib.request.ProxyHandler({})).open(urllib.request.Request(OLLAMA + "/api/delete", json.dumps({"model": self.name}).encode(), {"Content-Type": "application/json"}, method="DELETE"), timeout=60).close()
        except OSError as exc:
            log(f"delete: {exc}")

    def update(self, env):
        raise Impossible("Your Ollama is too old for this model. On a Mac, click its picture in the menu bar and choose the restart that updates it, or install the newest one from https://ollama.com/download. On Linux run: curl -fsSL https://ollama.com/install.sh | sh  Then run the setup again.")

    @property
    def repairs(self):
        return {"damaged": ("delete this model and download it again.", self.remove), "old": ("a newer Ollama is needed.", self.update), "network": ("start Ollama again if it stopped, and go on.", lambda env: Ollama().achieve())}

    def check(self):
        body = {"model": self.name, "input": "hello"} if self.embeds else {"model": self.name, "messages": [{"role": "user", "content": "Say yes."}], "stream": False, "options": {"num_predict": 3}}
        try:
            have = [m["name"] for m in json.load(fetch(OLLAMA + "/api/tags"))["models"]]
            if (self.name if ":" in self.name else self.name + ":latest") not in have:
                raise Failed(f"{self.name} is not here yet.")
            got = json.load(fetch(OLLAMA + ("/api/embed" if self.embeds else "/api/chat"), body, timeout=600))
        except urllib.error.HTTPError as exc:
            raise Failed(f"{self.name} does not answer: {exc.read().decode('utf-8', 'replace')[:500]}") from exc
        except TimeoutError as exc:
            raise Impossible(f"{self.name} is here, but it is too slow on this computer: it gave no answer in ten minutes.") from exc
        except (OSError, ValueError) as exc:
            raise Failed(f"Ollama gave no answer: {exc}") from exc
        if not got.get("embeddings" if self.embeds else "message"):
            raise Failed(f"{self.name} gave an empty answer.")

    def do(self, env):
        room(Path(os.environ.get("OLLAMA_MODELS") or Path.home() / ".ollama"), self.gb + 1, self.title)
        shown = 0
        try:
            for line in fetch(OLLAMA + "/api/pull", {"model": self.name}, timeout=600):
                news = json.loads(line)
                if "error" in news:
                    raise Failed(news["error"])
                if news.get("total") and time.monotonic() - shown > 15:
                    shown = time.monotonic()
                    if news["total"] > 1e8:
                        say(f"   {news.get('completed', 0) / 1e9:.1f} of {news['total'] / 1e9:.1f} GB")
        except urllib.error.HTTPError as exc:
            raise Failed(exc.read().decode("utf-8", "replace")[:500]) from exc
        except (OSError, ValueError) as exc:
            raise Failed(f"The connection to Ollama broke: {exc}") from exc


def suits() -> None:
    """What no repair can change is said first, before anything is downloaded."""
    machine = platform.machine()
    if MAC:
        if machine != "arm64" and run("sysctl", "-in", "hw.optional.arm64").strip() != "1":
            raise Impossible("This Mac has an Intel processor. The library torch, which the course needs, is no longer made for these Macs. Please use a Mac with an M processor, or a computer with Linux or Windows.")
        if int(platform.mac_ver()[0].split(".")[0]) < 14:
            raise Impossible(f"This Mac has macOS {platform.mac_ver()[0]}. The course needs macOS 14 or newer: open System Settings, General, Software Update.")
        return
    if machine not in ("x86_64", "aarch64", "arm64"):
        raise Impossible(f"This computer has a processor of the kind {machine}. The libraries of the course exist only for x86_64 and arm64.")
    kind, version = platform.libc_ver()
    if kind != "glibc" or tuple(map(int, version.split(".")[:2])) < (2, 28):
        raise Impossible("The libraries of the course do not exist for this kind of Linux. It needs glibc 2.28 or newer: Ubuntu 20.04, Debian 10, Fedora 29 or anything newer. Alpine does not work.")


def wanted() -> tuple[list[Model], str]:
    """The models that the tutor and the lessons use: those that this computer can hold, and words about the others."""
    plan = json.loads(run(PYTHON, "-B", "-c", """
import json, tomllib
from app import lessons, model
size = {m["name"]: m["gb"] for j in tomllib.loads(model.JOBS.read_text(encoding="utf-8"))["job"] for m in j["local"]}
meaning = {m["name"] for j in tomllib.loads(model.JOBS.read_text(encoding="utf-8"))["job"] if j["name"] == "Search by meaning" for m in j["local"]}
names = dict.fromkeys([model.MODEL, *sorted((m for l in lessons.load() for m in l.get("models", [])), key=size.get)])
need = next(gb for gb in range(1, 999) if model.fits(size[model.MODEL], gb))
print(json.dumps([[n, size[n], n in meaning, model.fits(size[n], model.memory_gb())] for n in names] + [[model.memory_gb(), need]]))""").splitlines()[-1])
    memory, need = plan.pop()
    out = [n for n, _, _, fits in plan if not fits]
    words = f"This computer has {memory:.0f} GB of memory. That is too little for: {', '.join(out)}." if out else ""
    if plan[0][0] in out:  # the first one is the tutor's
        words += f"\nSo the TUTOR does not work here: it needs a computer with at least {need} GB. All lessons and checks that need no large model work."
    return [Model(n, gb, e) for n, gb, e, fits in plan if fits], words


def show_page(port: int) -> None:
    url = f"http://127.0.0.1:{port}"
    for command in ([["open", url]] if MAC else [["explorer.exe", url]] if WSL else [["xdg-open", url]] if os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY") else []):
        if shutil.which(command[0]):
            subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def stay() -> None:
    """The window shows that the course runs, and closing it ends the course."""
    if Course.process and Course.process.poll() is None:
        say(f"\nAgentMaster runs at http://127.0.0.1:{Course.port}  Keep this window open. Ctrl+C stops it. Next time use {'start.command' if MAC else 'start.cmd' if WSL else 'start.sh'}.")
        Course.process.wait()
    else:
        say(f"\nAgentMaster runs already, in another window: http://127.0.0.1:{Course.port}")


def start(page: bool = True) -> int:
    """Every later start: only what is needed to begin."""
    try:
        Course().achieve()
        if page:
            show_page(Course.port)
        else:  # the Mac app shows it, and waits for this line
            print(f"PAGE http://127.0.0.1:{Course.port}", flush=True)
        if ollama_program():
            try:
                Ollama().check()
            except Failed:
                try:
                    Ollama().do({})
                except Exception as exc:
                    say(f"The tutor's model does not answer: {last_words(exc)} The lessons work. Run the setup again to repair it.")
        else:
            say("The tutor needs Ollama, which is not on this computer yet. The lessons work. Run the setup again to get it.")
        stay()
        return 0
    except (Failed, Impossible) as exc:
        say(f"The course does not start: {last_words(exc)}\nRun the setup again. It repairs this.")
        return 1
    except KeyboardInterrupt:
        return 0
    finally:
        Course.stop()


def bye(number: int, _) -> None:
    """Ctrl+C, a closed window, or the computer shuts down. finally then ends what was started, and a second signal must not disturb that."""
    for each in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(each, signal.SIG_IGN)
    raise KeyboardInterrupt if number == signal.SIGINT else SystemExit(128 + number)


def main(args: list[str]) -> int:
    os.environ["PATH"] = f"{OWN / 'ollama/bin'}:{OWN / 'bin'}:{os.environ['PATH']}"
    for name in ("PYTHONPATH", "PYTHONHOME", "VIRTUAL_ENV", "CONDA_PREFIX", "UV_PYTHON", "UV_MANAGED_PYTHON"):
        os.environ.pop(name, None)
    OWN.mkdir(exist_ok=True)
    if "--start" in args:
        return start("--no-page" not in args)
    only = (OWN / "lock").open("w")
    try:
        fcntl.flock(only, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        print("The setup of this folder runs already in another window.")
        return 1
    if LOG.exists() and LOG.stat().st_size > 5e6:
        LOG.unlink()
    say("AgentMaster setup. It downloads what is missing, repairs what goes wrong, and tests every part. You can stop it with Ctrl+C and run it again later.")
    failed, left_out = [], ""

    def go(step: Step) -> bool:
        try:
            step.achieve()
            return True
        except Exception as exc:
            log(repr(exc))
            say(f"   NOT READY: {exc if isinstance(exc, Impossible) else last_words(exc)}")
            failed.append(step.title)
            return False
    try:
        try:
            suits()
        except Impossible as exc:
            say(f"\nThis computer cannot run the course.\n{exc}")
            return 2
        if go(Libraries()) and go(Course()):
            say(f"\nThe course runs: http://127.0.0.1:{Course.port}  You can begin. The rest gets ready meanwhile.")
            if "--no-start" not in args:
                show_page(Course.port)
            go(SmallModels())
            models = []
            try:
                models, left_out = wanted()
            except Exception as exc:
                say(f"   The list of models could not be read: {last_words(exc)}")
                failed.append("The list of models")
            if models and go(Ollama()):
                for model in models:
                    go(model)
            if not is_course(Course.port):  # it may have stopped during the long downloads
                go(Course())
        runs = bool(Course.port and is_course(Course.port))
        say("\n" + "=" * 60)
        if not failed:
            say("Everything that this computer can run is ready." if left_out else "Everything is ready.")
        elif runs:
            say("The course works, but these parts are not ready:\n" + "\n".join("   - " + x for x in failed) + "\nRun the setup again to go on with them.")
        else:
            say(f"The setup did not reach its goal. This part failed: {failed[0]}\nRun it again, and if it fails again, look at the end of {LOG}")
        if left_out:
            say(left_out)
        if runs and "--no-start" not in args:
            stay()
        return 1 if failed else 0
    except KeyboardInterrupt:
        print("\nStopped. Run it again to go on where it stopped.")
        return 130
    finally:
        Course.stop()


if __name__ == "__main__":
    for each in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(each, bye)
    raise SystemExit(main(sys.argv[1:]))
