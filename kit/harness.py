"""Runs one piece of learner code in its own process and writes a JSON result file."""
import contextlib
import ctypes
import io
import json
import os
import re
import resource
import sys
import threading
import time
import traceback
import types

CODE_NAME = "your_code.py"
steps: list[dict] = []
runs: list[dict] = []


def show(value, limit=600):
    """Short readable text. Chat messages are shown as who said what."""
    if isinstance(value, (list, tuple)) and value and all(hasattr(v, "tool_calls") or hasattr(v, "content") for v in value):
        text = "\n".join(show(v, limit) for v in value)
    elif hasattr(value, "content") and hasattr(value, "type"):
        calls = [f"{c['name']}({', '.join(f'{k}={v!r}' for k, v in c['args'].items())})" for c in getattr(value, "tool_calls", None) or []]
        said = value.content if isinstance(value.content, str) else repr(value.content)
        text = f"{value.type}: " + " ".join(x for x in [said, "asks for " + ", ".join(calls) if calls else ""] if x)
    else:
        text = repr(value)
    return text if len(text) <= limit else text[:limit] + "…"


def fields(value):
    """A state as label -> text, or None when it is not a state."""
    if isinstance(value, dict):
        return {str(k): show(v) for k, v in value.items() if not str(k).startswith("__")}
    return None


def make_recorder():
    """Record every step of every graph in the learner's run: what it received, returned, and when."""
    from contextvars import ContextVar

    from langchain_core.callbacks import BaseCallbackHandler
    from langchain_core.tracers.context import register_configure_hook
    from langgraph.errors import GraphBubbleUp
    from langgraph.pregel._loop import PregelLoop
    from langgraph.types import Command

    class Recorder(BaseCallbackHandler):
        run_inline = True
        on = True

        def __init__(self):
            self.open, self.runs, self.resumed, self.stops = {}, {}, set(), {}

        def on_chain_start(self, serialized, inputs, *, run_id, parent_run_id=None, tags=None, metadata=None, **more):
            step = next((t[11:] for t in tags or [] if t.startswith("graph:step:")), None)
            if self.on and step is None and (inputs is None or isinstance(inputs, Command)):
                self.resumed.add(run_id)
            if not self.on or step is None or len(steps) >= 300:
                return
            if parent_run_id not in self.runs:
                self.runs[parent_run_id] = len(runs)
                runs.append({"result": None, "error": None, "resumed": parent_run_id in self.resumed, "paused": None})
            entry = {"node": (metadata or {}).get("langgraph_node") or more.get("name"), "run": self.runs[parent_run_id], "step": int(step),
                     "before": show(inputs), "received": fields(inputs), "returned": None, "wrote": None, "goto": None, "error": None, "paused": False}
            self.open[run_id] = entry
            steps.append(entry)

        def on_chain_end(self, outputs, *, run_id, **more):
            if run_id in self.runs:
                run = runs[self.runs[run_id]]
                run["result"] = fields(outputs) or {}
                stop = self.stops.pop(id(outputs), None)
                if stop:
                    when, nodes, chosen, _ = stop
                    if when == "after":  # by now the loop has moved on, so look at what ran last
                        mine = [s for s in steps if s["run"] == self.runs[run_id]]
                        nodes = sorted({s["node"] for s in mine if s["step"] == mine[-1]["step"] and (chosen == "*" or s["node"] in chosen)})
                    run["paused"] = {"when": when, "nodes": nodes}
            entry = self.open.pop(run_id, None)
            if entry is None:
                return
            entry["returned"] = show(outputs)
            parts = outputs if isinstance(outputs, list) else [outputs]
            wrote, goto = {}, []
            for part in parts:
                if isinstance(part, Command):
                    goto += [str(getattr(g, "node", g)) for g in (part.goto if isinstance(part.goto, (list, tuple)) else [part.goto]) if g]
                    part = part.update
                wrote.update(fields(part) or {})
            entry["wrote"], entry["goto"] = wrote, goto

        def on_chain_error(self, error, *, run_id, **more):
            if run_id in self.runs:
                runs[self.runs[run_id]]["error"] = type(error).__name__
            entry = self.open.pop(run_id, None)
            if entry is not None:
                entry["paused"] = isinstance(error, GraphBubbleUp)
                entry["error"] = None if entry["paused"] else type(error).__name__

    recorder = Recorder()
    leave = PregelLoop._suppress_interrupt

    def note_pause(loop, *args):
        # A pause set with interrupt_before or interrupt_after raises nothing, so only the loop knows about it.
        answer = leave(loop, *args)
        if recorder.on and loop.status in ("interrupt_before", "interrupt_after") and loop.output is not None:
            recorder.stops[id(loop.output)] = (loop.status[10:], sorted({t.name for t in loop.tasks.values()}), loop.interrupt_after, loop.output)
        return answer

    PregelLoop._suppress_interrupt = note_pause
    register_configure_hook(ContextVar("agentmaster_recorder", default=recorder), True)
    return recorder


def find_graph(ns):
    if "langgraph" not in sys.modules:
        return None
    from langgraph.graph.state import CompiledStateGraph

    found = [v for v in ns.values() if isinstance(v, CompiledStateGraph)]
    if not found:
        return None
    drawing = found[-1].get_graph()
    return {
        "nodes": list(drawing.nodes),
        "edges": [{"from": e.source, "to": e.target, "conditional": bool(e.conditional)} for e in drawing.edges],
    }


def describe(exc):
    line = getattr(exc, "lineno", None) if isinstance(exc, SyntaxError) else None
    for frame in traceback.extract_tb(exc.__traceback__):
        if frame.filename == CODE_NAME:
            line = frame.lineno
    return {"type": type(exc).__name__, "message": str(exc), "line": line}


def where(exc):
    """The learner's line, for a check that put an error of the learner's code into its own words."""
    behind = exc.__cause__ or (None if exc.__suppress_context__ else exc.__context__)
    lines = [f.lineno for f in traceback.extract_tb(behind.__traceback__) if f.filename == CODE_NAME] if behind else []
    if not lines or re.search(rf"\bline {lines[-1]}\b", str(exc)):
        return ""
    name = type(behind).__name__
    end = "" if str(exc).rstrip().endswith((".", "?", "!")) else "."
    return f"{end} There was {'an' if name[0] in 'AEIOU' else 'a'} {name} in line {lines[-1]} of your code."


def score(job, ns, cases):
    """Try the learner's code on the live model, one case at a time. A case that fails never hides the others.
    When the goal is reached, the hidden cases run too. They show whether the code also works on questions its writer never saw."""
    import judge
    from langchain_ollama import ChatOllama

    hidden = False

    def case(title, ask, good, show=show, about=None):
        """ask() gives the answer. good(answer) gives True, or words that say what was wrong. show(answer) gives the text to print.
        about says what a hidden case is about, because the learner never sees its title."""
        started, answer = time.monotonic(), None
        try:
            answer = ask()
            verdict = good(answer)
            why = "" if verdict is True else verdict if isinstance(verdict, str) else "This is not the answer we needed."
        except Exception as exc:
            verdict, why = False, f"{type(exc).__name__}: {exc}"[:400]
        got = answer if isinstance(answer, str) else show(answer) if answer is not None else ""
        cases.append({"name": title, "good": verdict is True, "got": got[:600], "why": why, "seconds": round(time.monotonic() - started, 1), "hidden": hidden, "about": about})

    names = {"ns": ns, "model": ChatOllama(model=job["model"], reasoning=False, temperature=0), "case": case,
             "has": judge.has, "unsure": judge.unsure, "invented": judge.invented, "says": judge.says}
    exec(compile(job["score"], "score.py", "exec"), names)
    if job.get("hidden") and sum(c["good"] for c in cases) >= job["goal"]:
        hidden = True
        with open(os.devnull, "w") as quiet:  # printing and logging would show the questions, so nothing reaches the page from here on
            os.dup2(quiet.fileno(), 1)
            os.dup2(quiet.fileno(), 2)
        exec(compile(job["hidden"], "hidden.py", "exec"), names)


def memory():
    """Bytes this process uses now. On a Mac the usual number leaves out what the system has compressed, so ask for the whole."""
    if sys.platform != "darwin":
        return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss * 1024
    numbers = (ctypes.c_uint64 * 32)()
    ctypes.CDLL(None).proc_pid_rusage(os.getpid(), 0, numbers)
    return numbers[9]  # ri_phys_footprint, after the 16 bytes of an id and seven other numbers


def stop_when_alone(limit, memory_gb):
    """The server stops this process. When the server itself is gone, or far too late, or the memory runs full, the process stops itself."""
    parent, end = os.getppid(), time.monotonic() + limit + 5
    while os.getppid() == parent and time.monotonic() < end:
        time.sleep(0.2)
        if memory() > memory_gb * 1_000_000_000:
            print(f"The program used more than {memory_gb} GB of memory. A loop may be making a list longer without end.", file=sys.__stderr__, flush=True)
            break
    os._exit(1)


def main(job_path, result_path):
    with open(job_path, encoding="utf-8") as f:
        job = json.load(f)
    resource.setrlimit(resource.RLIMIT_FSIZE, (job["file_mb"] * 1_000_000,) * 2)
    threading.Thread(target=stop_when_alone, args=(job["timeout"], job["memory_gb"]), daemon=True).start()
    result = {"error": None, "failed": None, "passed": None, "graph": None, "steps": steps, "runs": runs}
    recorder = make_recorder() if "langgraph" in job["code"] or "create_agent" in job["code"] else None
    sys.modules["__main__"] = types.ModuleType("__main__")  # type hints written as text are looked up here
    ns = sys.modules["__main__"].__dict__
    out = io.StringIO()

    class Tee(io.TextIOBase):
        """Steps that run side by side print from several threads. Their lines go out whole, never mixed."""
        parts = {}
        encoding, buffer = "utf-8", sys.__stdout__.buffer

        def fileno(self):
            return sys.__stdout__.fileno()

        def writable(self):
            return True

        def write(self, text):
            whole, thread = text, threading.get_ident()
            if threading.current_thread() is not threading.main_thread():
                whole = self.parts.pop(thread, "") + text
                if not whole.endswith("\n"):
                    self.parts[thread], whole = whole, ""
            self.send(whole)
            return len(text)

        def send(self, text):
            out.write(text)
            sys.__stdout__.write(text)

        def finish(self):
            """Lines that never got their end still belong to the output."""
            while self.parts:
                self.send(self.parts.popitem()[1])

        def flush(self):
            sys.__stdout__.flush()

    tee = Tee()
    try:
        with contextlib.redirect_stdout(tee):
            exec(compile(job["code"], CODE_NAME, "exec"), ns)
        result["graph"] = find_graph(ns)
    except (Exception, SystemExit) as exc:
        result["error"] = describe(exc)
    tee.finish()
    result["noted"] = os.fstat(2).st_size  # what comes later on stderr is from the checks
    if recorder:
        recorder.on = False  # the checks run the graph too; show only the learner's own runs
    if job.get("tests") is not None and result["error"] is None:
        try:
            exec(compile(job["tests"], "checks.py", "exec"), {"ns": ns, "output": out.getvalue(), "code": job["code"]})
            result["passed"] = True
        except AssertionError as exc:
            result["passed"], result["failed"] = False, (str(exc) or "A check did not pass.") + where(exc)
        except Exception as exc:
            result["passed"], result["stopped"] = False, describe(exc)
            if isinstance(exc, KeyError) and exc.args and isinstance(exc.args[0], str) and exc.args[0] not in ns \
                    and re.search(rf"\bns\[[\"']{re.escape(exc.args[0])}[\"']\]", job["tests"]):  # the check asked for this name, not for a label in some result
                result["stopped"]["absent"] = exc.args[0]
            line = result["stopped"]["line"]
            result["failed"] = f"Your code ran, but checking it caused {type(exc).__name__}{f' in line {line}' if line else ''}: {exc}"
    if job.get("score") is not None and result["error"] is None:
        result["cases"] = []
        try:
            score(job, ns, result["cases"])
        except Exception as exc:
            result["failed"] = f"The practice could not start: {type(exc).__name__}: {exc}"
    with open(result_path, "w", encoding="utf-8", errors="replace") as f:  # half an emoji cannot be saved
        json.dump(result, f, ensure_ascii=False)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
