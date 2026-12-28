"""Tries many versions of one program, each in its own process, and prints the number of the first one that passes the checks.

Opening LangChain takes longer than running a small program. So this process opens the libraries once and then only copies itself.
The file harness.py runs each version exactly as it runs the learner's own code. Whoever starts this file runs the found version once more alone."""
import importlib
import json
import os
import signal
import sys
import time
from pathlib import Path

import harness


def ask_the_system_once() -> None:
    """macOS ends a copied process that asks for the proxy settings, and every web client asks. So a first copy asks, before any library is open, and all others get its answer.
    The first process must not ask by itself: that would leave threads of the system in it, and then a copy cannot calculate with torch."""
    if sys.platform != "darwin":
        return
    import _scproxy
    names, (here, there) = ("_get_proxies", "_get_proxy_settings"), os.pipe()
    child = os.fork()
    if not child:
        try:
            os.write(there, json.dumps([getattr(_scproxy, name)() for name in names]).encode())
        finally:
            os._exit(0)
    os.close(there)
    with os.fdopen(here, "rb") as answer:
        said = answer.read()
    os.waitpid(child, 0)
    for name, known in zip(names, json.loads(said or "[{}, {}]")):
        setattr(_scproxy, name, lambda known=known: dict(known))


def main(job_path: str) -> None:
    asked_to_stop = []
    signal.signal(signal.SIGTERM, lambda *_: asked_to_stop.append(True))
    job, parent = json.loads(Path(job_path).read_text(encoding="utf-8")), os.getppid()
    ask_the_system_once()
    for name in job["libraries"]:
        try:
            importlib.import_module(name)
        except Exception:  # the version itself will show what is wrong
            pass
    os.nice(5)  # the page and the model come first
    folder, running, waiting, passed = Path(job_path).parent, {}, list(range(len(job["codes"])))[::-1], None
    alone = set()  # versions that a copied process could not run, so they get a new one
    while os.getppid() == parent and not asked_to_stop:
        while passed is None and time.time() < job["end"] and len(running) < job["workers"] and waiting:
            n = waiting.pop()
            place = folder / str(n)
            (place / "work").mkdir(parents=True, exist_ok=True)
            (place / "job.json").write_text(json.dumps({**job["each"], "code": job["codes"][n]}), encoding="utf-8")
            child = os.fork()
            if not child:
                code = 1
                try:
                    os.setsid()
                    signal.signal(signal.SIGTERM, signal.SIG_DFL)
                    nowhere = os.open(os.devnull, os.O_WRONLY)  # what a version prints must not stand beside the number that is printed below
                    os.dup2(nowhere, 1)
                    os.dup2(nowhere, 2)
                    os.chdir(place / "work")
                    if n in alone:
                        os.execv(sys.executable, [sys.executable, "-u", harness.__file__, str(place / "job.json"), str(place / "result.json")])
                    sys.path[0:0] = [""] if "" not in sys.path else []
                    harness.main(place / "job.json", place / "result.json")
                    code = 0
                finally:
                    os._exit(code)  # nothing that belongs to the first process may run here
            running[child] = n, time.monotonic() + job["each"]["timeout"]
        if not running:
            break
        child, end = os.waitpid(-1, os.WNOHANG)
        if child:
            n, _ = running.pop(child)
            stop(child)
            if os.WIFSIGNALED(end) and os.WTERMSIG(end) in (signal.SIGABRT, signal.SIGSEGV, signal.SIGBUS, signal.SIGTRAP, signal.SIGILL) and n not in alone:
                alone.add(n)
                waiting.append(n)
                continue
            try:
                if json.loads((folder / str(n) / "result.json").read_text(encoding="utf-8"))["passed"] and (passed is None or n < passed):
                    passed = n
            except (OSError, ValueError):  # it stopped too early
                pass
            if passed is not None:  # only a likelier one that still runs could be better
                for other in [c for c, (m, _) in running.items() if m > passed]:
                    stop(other)
            continue
        for late in [c for c, (_, end) in running.items() if time.monotonic() > end]:
            stop(late)
        time.sleep(0.002)
    for child in running:
        stop(child)
    for child in running:  # only when nobody writes any more, the folder can be deleted
        os.waitpid(child, 0)
    print("FOUND", passed, flush=True)


def stop(child: int) -> None:
    """The version and everything that it started. In its first moment it has no group of its own yet."""
    for end in (os.killpg, os.kill):
        try:
            end(child, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass


if __name__ == "__main__":
    main(sys.argv[1])
