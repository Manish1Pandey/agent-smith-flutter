"""Starts learner code in a separate process with a time limit."""
import base64
import json
import os
import re
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from app.model import FILES, MODEL

KIT = Path(__file__).resolve().parent.parent / "kit"
MAX_OUTPUT = 20_000
MAX_TEXT = 4_000
LIGHT, HEAVY = {"memory_gb": 3, "file_mb": 50}, {"memory_gb": 6, "file_mb": 700}  # HEAVY is for the example of a training lesson

PLAIN = {
    "SyntaxError": "Python could not read this line. Look for a missing bracket, quote, comma or colon, here or on the line above.",
    "IndentationError": "The spaces at the start of a line are wrong. Lines inside the same block must start with the same number of spaces.",
    "NameError": "You used a name Python has not seen yet. Check the spelling, and that you created it on an earlier line.",
    "TypeError": "A value is the wrong kind for what you asked, such as adding text to a number.",
    "ValueError": "The kind of value is right, but this particular value cannot be used.",
    "KeyError": "You asked a dictionary for a label it does not have. Check the spelling, and whether something put the label there before.",
    "IndexError": "You asked for a position the list does not have. Counting starts at 0.",
    "AttributeError": "This value has nothing by that name after the dot. Check the spelling and what kind of value it is.",
    "ZeroDivisionError": "Something was divided by zero.",
    "ModuleNotFoundError": "Python cannot find that library. Check the spelling of the import line.",
    "FileNotFoundError": "There is no file with that name in this folder.",
    "RecursionError": "A function kept calling itself and never stopped.",
    "UnboundLocalError": "A name that gets a value inside a function belongs to that function only. Pass the value in, or give it a value there first.",
    "ValidationError": "A value does not fit the class. The message names the label, and the line under it says what is wrong with the value.",
    "UndefinedTable": "The database does not have this table yet. Something that creates the tables, such as setup(), must run first.",
    "EOFError": "This page cannot ask questions with input(). Put the value in your code instead.",
}


def fits_the_message(kind: str, message: str) -> str:
    """Words for a mistake that the message itself makes clear, or an empty text."""
    if kind == "TypeError" and re.search(r"for \|: ('str' and 'NoneType'|'NoneType' and 'str')", message):
        return "The sign | does not work between a text and None. In a type hint with quotes, the | and the None must be inside the quotes too."
    if kind in ("TypeError", "AttributeError") and "NoneType" in message:
        return "A value here is None, which means that nothing is there. Look where it came from. Perhaps it was never given, or it comes from something that gives nothing back, such as a function without return, or sort() of a list."
    if kind == "TypeError" and (found := re.search(r"unhashable type: '(\w+)'", message)):
        name = {"list": "A list", "dict": "A dictionary", "set": "A set"}.get(found[1], "A value")
        return f"{name} stands where Python does not allow one, such as a label of a dictionary or a part of a set. Perhaps a single value was needed there."
    if kind == "TypeError" and (found := re.search(r'can only concatenate list \(not "(\w+)"\)', message)):
        name = {"str": "a text", "int": "a number", "float": "a number", "dict": "a dictionary", "tuple": "a tuple"}.get(found[1], "something else")
        return f"A list can only be joined with another list, but here the other value is {name}. A single value must be inside a list first."
    if kind == "ValueError" and "must have a docstring" in message:
        return "A tool has no text in three quotes under its def line. The model needs this text to know what the tool does."
    if kind == "ValueError" and "argument is empty" in message:
        return "Python should pick the smallest or largest value, but there are no values. Decide what should happen when nothing is left."
    if kind == "ValueError" and "values to unpack" in message:
        return "The number of names does not fit the number of values that should go into them."
    if kind == "ValueError" and message and not message.startswith(("invalid literal", "could not convert")):
        return "A value was refused. The message says why."
    if kind == "InvalidUpdateError" and (found := re.search(r"At key '(\w+)': Can receive only one value", message)):
        return f"{found[1]} got more than one new value in the same round, and the state can keep only one. This happens when several steps write it, or when one step runs several times. When only one of these steps should run, look for an arrow that is too much. When all should run, a reducer for {found[1]} says how to join the values."
    if kind == "OperationalError" and "database is locked" in message:
        return "Another connection to this database has begun a change and not finished it. Look for a change, such as INSERT or UPDATE, without a commit() after it."
    if kind == "JSONDecodeError" and message.startswith("Extra data"):
        return "There is more text after the first complete JSON value. This happens when something was added to the end of a file that already held JSON."
    if kind == "InvalidUpdateError" and message.startswith("Expected dict"):
        return "The state takes a dictionary with labels, but something else came. The message shows what it was. Look at what you give to the graph, and at what each step returns."
    if kind == "ProgrammingError" and "closed database" in message:
        return "The database was already closed when it was used. This can happen at the end of a with block, or with close(). Use the database before that."
    return ""


def in_plain_words(kind: str, message: str) -> str:
    if kind == "OSError" and "File too large" in message:
        return "The program printed or saved far too much. A loop may never be reaching its end."
    if kind == "TypeError" and "missing" in message and "argument" in message:
        return "The call did not give a value that the function needs. The message names it."
    if kind == "TypeError" and "positional argument" in message and "given" in message:
        return "The call gave more values than the function takes. Compare the call with the def line. In a class, check also that self comes first."
    return fits_the_message(kind, message) or PLAIN.get(kind, "Read the last line of the message: it says what went wrong.")


def about_a_check(stopped: dict) -> str:
    """Plain words for an error during a check. Without a line, no line of the learner's code failed, so its words would mislead."""
    kind, message = stopped["type"], stopped["message"]
    if stopped["line"]:
        return in_plain_words(kind, message) if kind in PLAIN else fits_the_message(kind, message)
    if "absent" in stopped:
        return f"Your code has no {stopped['absent']} yet. Check that you wrote it, and its spelling."
    if "NoneType" in message:
        return "A None came where a value was needed. Check that your function ends with return, and that nothing it gives back is None."
    if kind == "TypeError" and "positional argument" in message:
        method = re.search(r"\w+\.\w+\(\)", message) and "<locals>" not in message
        return "Your function takes a different number of values than the task asks for." + (" In a class, check also that self comes first." if method else "")
    if kind in ("InvalidUpdateError", "ProgrammingError") or "can only concatenate list" in message:  # true wherever it happened
        return fits_the_message(kind, message)
    return ""


def cut(text: str) -> str:
    text = re.sub(r"\s*For troubleshooting, visit: \S+", "", text)  # LangChain adds a web address, and the course works without the web
    return text if len(text) <= MAX_TEXT else text[:MAX_TEXT] + "…"


def drawn(folder: Path) -> list[dict]:
    """PNG pictures that the program saved beside it, for the page: at most three, and none above 500 KB."""
    try:
        files = [p for p in sorted(folder.glob("*.png")) if p.is_file() and not p.is_symlink() and p.stat().st_size <= 500_000]
        found = [(p.name, p.read_bytes()) for p in files[:3]]
    except OSError:  # the program locked or removed them
        return []
    return [{"name": name, "data": base64.b64encode(data).decode()} for name, data in found if data.startswith(b"\x89PNG\r\n\x1a\n")]


def surroundings() -> dict[str, str]:
    return {**os.environ, "PYTHONPATH": str(KIT), "PYTHONIOENCODING": "utf-8", "LANGSMITH_TRACING": "false", "AGENTMASTER_MODELS": str(FILES),
               "HF_HUB_OFFLINE": "1", "HF_HUB_DISABLE_TELEMETRY": "1", "HF_HUB_DISABLE_PROGRESS_BARS": "1", "TOKENIZERS_PARALLELISM": "false"}


def run(code: str, tests: str | None = None, real: dict | None = None, timeout: float = 20, limits: dict = LIGHT) -> dict:
    """real is a lesson's practice with the live model. Its cases come back in result["cases"], the hidden ones last.
    result["notes"] is what the learner's own code wrote to stderr, such as warnings and errors inside threads."""
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="agentmaster-", ignore_cleanup_errors=True) as folder:
        job, result_file = Path(folder, "job.json"), Path(folder, "result.json")
        out_file, err_file = Path(folder, "out.txt"), Path(folder, "err.txt")
        work = Path(folder, "work")
        work.mkdir()
        job.write_text(json.dumps({"code": code, "tests": tests, "model": MODEL, "timeout": timeout, **limits, **{k: (real or {}).get(k) for k in ("score", "hidden", "goal")}}), encoding="utf-8")
        env = surroundings()
        timed_out = False
        with out_file.open("w+b") as out, err_file.open("w+b") as err:
            process = subprocess.Popen(
                [sys.executable, "-u", str(KIT / "harness.py"), str(job), str(result_file)],
                cwd=work, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=err, start_new_session=True,
            )
            try:
                process.wait(timeout)
            except subprocess.TimeoutExpired:
                timed_out = True
            finally:
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except (ProcessLookupError, PermissionError):
                    pass
                process.wait()
            out.seek(0)  # read here, because the program may have removed the files
            output = out.read(MAX_OUTPUT).decode("utf-8", "replace")
            if out.read(1):
                output += "\n… output cut because it was very long"
            err.seek(max(err.seek(0, os.SEEK_END) - 1500, 0))
            tail = err.read().decode("utf-8", "replace")
            err.seek(0)
            notes = err.read(MAX_TEXT + 1)
        pictures = drawn(work)
        try:
            result = json.loads(result_file.read_text(encoding="utf-8"))
            result["notes"] = cut(notes[:result.pop("noted")].decode("utf-8", "replace"))
        except (OSError, ValueError, TypeError, AttributeError, KeyError):  # stopped too early, or the program wrote over the file
            result = {"error": None, "failed": None, "passed": None, "graph": None, "steps": [], "runs": [], "notes": ""}
            if timed_out:
                result["error"] = {"type": "TimeLimit", "message": f"Stopped after {timeout:g} seconds.", "line": None}
            else:
                result["error"] = {"type": "Stopped", "message": tail or "The program stopped early.", "line": None}
    result["pictures"] = pictures
    if tests is not None and result["error"]:
        result["passed"] = False
    if result["error"]:
        result["error"]["message"] = cut(result["error"]["message"])
        kind = result["error"]["type"]
        if kind != "TimeLimit":
            result["error"]["plain"] = in_plain_words(kind, result["error"]["message"])
        elif limits is HEAVY:
            result["error"]["plain"] = "The training did not finish in time. Use fewer rounds or fewer examples, and close other large programs."
        elif timeout > 20:  # only code with the real model gets this long
            result["error"]["plain"] = "The real model did not finish in time. It may still be loading. Try again, and if it happens again, look for a loop that never ends."
        else:
            result["error"]["plain"] = "Your code did not finish in time. A loop may never be reaching its end."
    if result["failed"]:
        result["failed"] = cut(result["failed"])
    if stopped := result.pop("stopped", None):
        result["failed"] = (result["failed"] + "\n" + about_a_check(stopped)).strip()
    result["output"] = output
    result["seconds"] = round(time.monotonic() - started, 2)
    return result


def libraries(*codes: str) -> list[str]:
    """What these programs import, without running them."""
    found = {}
    for code in codes:
        for name in re.findall(r"^\s*(?:from|import) ([\w.]+)", code, re.M):
            found[name] = True
    return list(found)


def first_that_passes(codes: list[str], tests: str, seconds: float, each: float, stop=None, workers: int = 6) -> int | None:
    """Which of these versions of a program passes the checks, the likeliest first. Many are tried at the same time, and stop can end it."""
    if not codes or seconds <= 0:
        return None
    graphs = any("langgraph" in x or "create_agent" in x for x in codes)
    with tempfile.TemporaryDirectory(prefix="agentmaster-", ignore_cleanup_errors=True) as folder:
        job = Path(folder, "many.json")
        job.write_text(json.dumps({"codes": codes, "end": time.time() + seconds, "workers": workers, "libraries": [*libraries(codes[0], tests), *(["langgraph.pregel._loop", "langgraph.graph.state", "langchain_core.tracers.context"] if graphs else [])],
                                   "each": {"tests": tests, "model": MODEL, "timeout": each, **LIGHT}}), encoding="utf-8")
        with Path(folder, "out.txt").open("w+b") as out:
            process = subprocess.Popen([sys.executable, "-u", str(KIT / "many.py"), str(job)], cwd=folder, env=surroundings(), stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.DEVNULL, start_new_session=True)
            end = time.monotonic() + seconds + each + 5
            while process.poll() is None and time.monotonic() < end and not (stop and stop.is_set()):
                time.sleep(0.01)
            if process.poll() is None:
                process.terminate()  # it stops all versions first
                try:
                    process.wait(5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
            out.seek(0)
            said = re.findall(rb"^FOUND (\d+)$", out.read()[-2000:], re.M)
    if not said or stop and stop.is_set():
        return None
    return int(said[-1]) if run(codes[int(said[-1])], tests=tests, timeout=20)["passed"] else None
