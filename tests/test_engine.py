import json
import os
import subprocess
import sys
import time
from datetime import date, timedelta
from pathlib import Path

import pytest

from app import lessons, runner
from app.store import Store
from tools import check


def test_endless_loop_is_stopped():
    started = time.monotonic()
    result = runner.run("print('hi', flush=True)\nwhile True: pass", timeout=2)
    assert result["error"]["type"] == "TimeLimit" and "hi" in result["output"]
    assert time.monotonic() - started < 6


def test_child_processes_are_stopped_too(tmp_path):
    mark = tmp_path / "alive"
    code = f"import subprocess\nsubprocess.Popen(['sh','-c','sleep 3; touch {mark}'])\nwhile True: pass"
    runner.run(code, timeout=1)
    time.sleep(3)
    assert not mark.exists()


@pytest.mark.parametrize("code,kind", [
    ("print('a'", "SyntaxError"), ("if True:\nprint(1)", "IndentationError"), ("print(x)", "NameError"),
    ("'a' + 1", "TypeError"), ("int('a')", "ValueError"), ("{}['a']", "KeyError"), ("[][0]", "IndexError"),
    ("(1).foo", "AttributeError"), ("1/0", "ZeroDivisionError"), ("import nope_x", "ModuleNotFoundError"),
    ("open('nope')", "FileNotFoundError"), ("def f(): f()\nf()", "RecursionError"),
])
def test_common_errors_are_explained(code, kind):
    error = runner.run(code)["error"]
    assert error["type"] == kind and error["plain"] == runner.PLAIN[kind] and error["line"]


def test_exit_does_not_count_as_a_pass():
    assert runner.run("import os\nos._exit(0)", tests="assert True")["passed"] is False
    assert runner.run("raise SystemExit", tests="assert True")["passed"] is False


def test_long_output_is_cut():
    assert len(runner.run("print('x' * 100000)")["output"]) < 21_000


def test_graph_and_steps_come_from_the_real_run():
    lesson = next(x for x in lessons.load() if x["id"] == "s3-01")
    result = runner.run(lesson["run"]["code"])
    assert {"from": "tidy", "to": "judge", "conditional": False} in result["graph"]["edges"]
    assert [s["node"] for s in result["steps"]] == ["tidy", "judge"]
    assert "True" in result["steps"][1]["returned"]


def test_scripted_model_drives_a_real_agent():
    code = '''
from langchain.agents import create_agent
from scripted import ScriptedModel, call_tool
def add(a: int, b: int) -> int:
    """Add two numbers."""
    return a + b
agent = create_agent(ScriptedModel(replies=[call_tool("add", a=2, b=3), "It is 5"]), tools=[add])
messages = agent.invoke({"messages": [("user", "2+3?")]})["messages"]
print([m.type for m in messages], messages[2].content, messages[-1].content)
'''
    result = runner.run(code)
    assert result["error"] is None, result["error"]
    assert "['human', 'ai', 'tool', 'ai'] 5 It is 5" in result["output"]


def test_validator_rejects_missing_parts_and_early_terms():
    good = lessons.load()
    assert lessons.problems({**good[0], "problem": ""}) == ["missing problem"]
    assert lessons.problems({**good[0], "picture": ["ask", "allowed? | no: stop | yes: go"]}) == ["a picture entry is one box, or a fork with two"]
    early = {**good[0], "explain": "A node is used here."}
    assert lessons.early_terms([early, *good[1:]])


@pytest.mark.parametrize("lesson", lessons.load(), ids=lambda x: x["id"])
def test_every_lesson_really_works(lesson):
    assert check.check(lesson) == []


def test_progress_survives_restart_and_a_pass_is_kept(tmp_path):
    path = tmp_path / "p.db"
    Store(path).record("a", True, "one")
    Store(path).record("a", False, "two")
    assert Store(path).progress()["a"] == {"attempts": 2, "passed": True, "code": "two", "passed_code": "one"}


def test_missed_idea_returns_after_1_3_7_21_days(tmp_path):
    store, day = Store(tmp_path / "p.db"), date(2027, 1, 1)
    store.answer("a", 0, True, day)
    assert store.due(day + timedelta(days=99)) == []
    store.answer("a", 0, False, day)
    for gap in (1, 3, 7, 21):
        assert store.due(day + timedelta(days=gap - 1)) == []
        day += timedelta(days=gap)
        assert store.due(day) == [("a", 0)]
        store.answer("a", 0, True, day)
    assert store.due(day + timedelta(days=99)) == []


def test_agent_run_is_recorded_step_by_step():
    code = """
from langchain.agents import create_agent
from langchain.tools import tool
from scripted import ScriptedModel, call_tool

@tool
def price(item: str) -> int:
    \"\"\"Price.\"\"\"
    return 900

agent = create_agent(ScriptedModel(replies=[call_tool("price", item="lamp"), "900"]), tools=[price])
agent.invoke({"messages": [("human", "Lamp?")]})
"""
    result = runner.run(code)
    assert [(s["node"], s["step"]) for s in result["steps"]] == [("model", 1), ("tools", 2), ("model", 3)]
    assert result["steps"][0]["wrote"]["messages"] == "ai: asks for price(item='lamp')"
    assert result["runs"][0]["result"]["messages"].endswith("ai: 900")


def test_pause_and_continued_run_are_told_apart():
    code = """
from typing import TypedDict
from langgraph.checkpoint.memory import InMemorySaver
from langgraph.graph import StateGraph, START, END
from langgraph.types import Command, interrupt

class S(TypedDict):
    answer: str

plan = StateGraph(S)
plan.add_node("ask", lambda state: {"answer": interrupt("ok?")})
plan.add_edge(START, "ask")
plan.add_edge("ask", END)
graph = plan.compile(checkpointer=InMemorySaver())
where = {"configurable": {"thread_id": "1"}}
graph.invoke({"answer": ""}, where)
graph.invoke(Command(resume="yes"), where)
"""
    result = runner.run(code, tests="ns['graph'].invoke({'answer': ''}, {'configurable': {'thread_id': '2'}})")
    assert [s["paused"] for s in result["steps"]] == [True, False], "the checks' own runs must not be recorded"
    assert [r["resumed"] for r in result["runs"]] == [False, True]


@pytest.mark.parametrize("where, node", [("before", "pay"), ("after", "check")])
def test_pause_set_from_outside_is_recorded(where, node):
    code = f"""
from typing import TypedDict
from langgraph.checkpoint.memory import InMemorySaver
from langgraph.graph import StateGraph, START, END

class S(TypedDict):
    n: int

plan = StateGraph(S)
plan.add_node("check", lambda state: {{"n": 1}})
plan.add_node("pay", lambda state: {{"n": 2}})
plan.add_edge(START, "check")
plan.add_conditional_edges("check", lambda state: "pay", ["pay", END])
plan.add_edge("pay", END)
graph = plan.compile(checkpointer=InMemorySaver(), interrupt_{where}=["{node}"])
place = {{"configurable": {{"thread_id": "1"}}}}
graph.invoke({{"n": 0}}, place)
graph.invoke(None, place)
"""
    result = runner.run(code)
    assert [s["node"] for s in result["steps"]] == ["check", "pay"], result["error"]
    assert [r["paused"] for r in result["runs"]] == [{"when": where, "nodes": [node]}, None]


def test_lines_printed_side_by_side_are_not_mixed():
    code = """
from concurrent.futures import ThreadPoolExecutor
with ThreadPoolExecutor(8) as pool:
    list(pool.map(lambda n: [print("line", "of", n) for _ in range(50)], range(8)))
print("end", end="")
"""
    lines = runner.run(code)["output"].split("\n")
    assert sorted(lines[:-1]) == sorted(f"line of {n}" for n in range(8) for _ in range(50)) and lines[-1] == "end"


def test_a_progress_file_from_before_the_hidden_cases_still_opens(tmp_path):
    import sqlite3
    with sqlite3.connect(tmp_path / "p.db") as db:
        db.execute("CREATE TABLE real(lesson TEXT PRIMARY KEY, best INT NOT NULL, code TEXT)")
        db.execute("INSERT INTO real VALUES('a', 5, 'x = 1')")
    store = Store(tmp_path / "p.db")
    assert store.real() == {"a": {"best": 5, "hidden": None, "code": "x = 1"}}
    store.record_real("a", 3, None, "x = 2")
    store.record_real("a", 6, 2, "x = 3")
    store.record_real("a", 4, None, "x = 4")
    assert store.real() == {"a": {"best": 6, "hidden": 2, "code": "x = 4"}}


def test_an_older_progress_file_keeps_its_passed_code(tmp_path):
    import sqlite3
    with sqlite3.connect(tmp_path / "p.db") as db:
        db.execute("CREATE TABLE progress(lesson TEXT PRIMARY KEY, attempts INT NOT NULL DEFAULT 0, passed INT NOT NULL DEFAULT 0, code TEXT)")
        db.execute("INSERT INTO progress VALUES('a', 2, 1, 'good'), ('b', 1, 0, 'bad')")
    got = Store(tmp_path / "p.db").progress()
    assert got["a"]["passed_code"] == "good" and got["b"]["passed_code"] is None


def test_a_question_moves_on_only_on_its_day(tmp_path):
    store, day = Store(tmp_path / "p.db"), date(2027, 1, 1)
    store.answer("a", 0, False, day)
    store.answer("a", 0, True, day)
    assert store.waiting() == [("a", 0, 0, "2027-01-02")]
    store.answer("a", 0, True, date(2027, 1, 2))
    store.answer("a", 0, True, date(2027, 1, 2))
    assert store.waiting() == [("a", 0, 1, "2027-01-05")]


@pytest.mark.parametrize("code,words", [
    ("n = 0\ndef f():\n    n += 1\nf()", "that function only"),
    ("def fee(total):\n    return 1\nfee()", "did not give a value"),
    ("from pydantic import BaseModel\nclass T(BaseModel):\n    n: int\nT(n='x')", "does not fit the class"),
    ("found = [2, 1].sort()\nfound[:1]", "is None"),
    ("None.search('x')", "is None"),
    ("{[1]: 2}", "A list stands where"),
    ("[1] + 'a'", "the other value is a text"),
    ("min([])", "no values"),
    ("a, b = [1]", "number of names"),
    ("raise ValueError('the box is full')", "The message says why"),
    ("from langchain.tools import tool\n@tool\ndef left(item: str) -> str:\n    return item", "three quotes"),
])
def test_plain_words_fit_the_mistake(code, words):
    assert words in runner.run(code)["error"]["plain"]


GRAPH = """from typing import TypedDict
from langgraph.graph import StateGraph, START, END
class S(TypedDict):
    found: list
p = StateGraph(S)
p.add_node("a", lambda s: %s)
p.add_node("b", lambda s: {"found": [2]})
p.add_edge(START, "a"); p.add_edge(START, "b"); p.add_edge("a", END); p.add_edge("b", END)
graph = p.compile()
"""


@pytest.mark.parametrize("gives,words", [("{'found': [1]}", "found got more than one new value in the same round"), ("'text'", "takes a dictionary with labels")])
def test_a_graph_error_is_explained_without_a_web_address(gives, words):
    result = runner.run(GRAPH % gives + "graph.invoke({})")["error"]
    failed = runner.run(GRAPH % gives, tests="ns['graph'].invoke({})")["failed"]
    assert words in result["plain"] and words in failed and "http" not in result["message"] + failed


@pytest.mark.parametrize("id,changes,words", [
    ("s3-01", [('"judge", "reply")', '"judge", "reply")\nplan.add_edge("judge", END)')], "straight to END"),
    ("s5-09", [("booked = set()", "booked = {}"), ("(room, day) not in booked", "booked.get(day) != room"), ("(room, day) in booked", "booked.get(day) == room"), ("booked.add((room, day))", "booked[day] = room")], "Every booking must stay"),
])
def test_an_answer_that_is_almost_right_does_not_pass(id, changes, words):
    exercise = next(x for x in lessons.load() if x["id"] == id)["exercise"]
    code = exercise["solution"]
    for old, new in changes:
        assert old in code
        code = code.replace(old, new)
    result = runner.run(code, tests=exercise["tests"])
    assert not result["passed"] and words in result["failed"]


def test_a_mistake_found_by_a_check_names_the_line():
    failed = runner.run("def f(x):\n    return x['a']", tests="ns['f']({})")["failed"]
    assert "KeyError in line 2" in failed and "label" in failed


def test_a_check_with_its_own_words_still_names_the_line():
    tests = "try:\n    ns['f']()\nexcept %s:\n    raise AssertionError('f should give a number.')%s"
    code = "def f():\n    return {}['a']"
    assert runner.run(code, tests=tests % ("KeyError", ""))["failed"] == "f should give a number. There was a KeyError in line 2 of your code."
    assert runner.run(code, tests=tests % ("KeyError", " from None"))["failed"] == "f should give a number."


def test_a_slow_model_is_not_called_an_endless_loop():
    result = runner.run("import time\ntime.sleep(60)", timeout=21)
    assert "real model" in result["error"]["plain"]


def test_type_hints_written_as_text_find_their_names():
    code = "from __future__ import annotations\nfrom typing import Annotated, TypedDict\nimport operator\nfrom langgraph.graph import StateGraph, START, END\nclass S(TypedDict):\n    n: Annotated[list, operator.add]\n" \
           "p = StateGraph(S)\np.add_node('a', lambda s: {'n': [2]})\np.add_edge(START, 'a')\np.add_edge('a', END)\nprint(p.compile().invoke({'n': [1]}))"
    assert "[1, 2]" in runner.run(code)["output"]


def test_text_without_a_line_end_is_not_lost_in_a_thread():
    code = "import threading\nt = threading.Thread(target=lambda: print('half', end=''))\nt.start()\nt.join()"
    assert "half" in runner.run(code)["output"]


def test_code_stops_when_the_server_is_gone(tmp_path):
    """The Terminal window is closed while an endless loop runs."""
    code = f"import os\nopen({str(tmp_path / 'pid')!r}, 'w').write(str(os.getpid()))\nwhile True: pass"
    server = subprocess.Popen([sys.executable, "-c", f"from app import runner; runner.run({code!r}, timeout=60)"], cwd=Path(__file__).parent.parent)
    end = time.monotonic() + 15
    while not (tmp_path / "pid").exists() or not (tmp_path / "pid").read_text():
        assert time.monotonic() < end
        time.sleep(0.1)
    server.kill()
    server.wait()
    pid = int((tmp_path / "pid").read_text())
    while time.monotonic() < end:
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return
        time.sleep(0.2)
    os.kill(pid, 9)
    raise AssertionError("the learner's code still runs")


@pytest.mark.parametrize("code,words,never", [
    ("def reed(x):\n    return x", "no read yet", "dictionary"),
    ("def read():\n    return 1", "different number of values", "adding text"),
    ("def read(x):\n    pass", "ends with return", "adding text"),
    ("def read(x):\n    raise RuntimeError('hot')", "RuntimeError in line 2: hot", "last line"),
])
def test_a_failed_check_never_blames_what_the_learner_did_not_do(code, words, never):
    failed = runner.run(code, tests="assert ns['read'](1) + 1 == 2")["failed"]
    assert words in failed and never not in failed


@pytest.mark.parametrize("code,tests,words,never", [
    ("def pick():\n    return {}", "ns['pick']()['status']", "KeyError: 'status'", "has no status"),
    ("class Box:\n    def add(text):\n        return text", "ns['Box']().add('a')", "self comes first", "adding text"),
    ("def one():\n    return 1\ndef two():\n    return one(5)", "ns['two']()", "more values than the function takes", "adding text"),
    ("def notes():\n    return {'a': None}", "[1] + ns['notes']()['a']", "nothing it gives back is None", "gave back None."),
])
def test_plain_words_for_a_failed_check_are_true(code, tests, words, never):
    failed = runner.run(code, tests=tests)["failed"]
    assert words in failed and never not in failed


def test_a_saved_picture_reaches_the_page_and_nothing_else_does():
    code = """from pictures import draw
import os
open("label.png", "wb").write(draw("HI"))
open("fake.png", "w").write("no picture")
open("notes.txt", "w").write("x")
os.symlink("/etc/hosts", "link.png")"""
    found = runner.run(code)["pictures"]
    assert [p["name"] for p in found] == ["label.png"] and found[0]["data"].startswith("iVBOR")
    assert runner.run("print(1)")["pictures"] == []


@pytest.mark.parametrize("code, words", [
    ("import threading\ndef f():\n    raise ValueError('lost')\nt = threading.Thread(target=f)\nt.start()\nt.join()", "ValueError: lost"),
    ("import logging\nlogging.warning('careful')", "careful"),
])
def test_messages_beside_the_output_are_shown(code, words):
    result = runner.run(code)
    assert result["error"] is None and words in result["notes"]
    assert "secret" not in runner.run(code, tests="import sys\nprint('secret', file=sys.stderr)")["notes"]


def test_the_output_behaves_like_a_terminal():
    result = runner.run("import sys\nsys.stdout.writelines(['a', 'b'])\nprint(sys.stdout.isatty(), sys.stdout.encoding, sys.stdout.fileno())\nsys.stdout.buffer.write(b'raw')")
    assert result["output"] == "abFalse utf-8 1\nraw", result["error"]


@pytest.mark.parametrize("code", [
    "import shutil\nshutil.rmtree('..')",
    "import os\nopen('../result.json', 'w').write('[]')\nos._exit(0)",
    "import os\nopen('a.png', 'wb').write(b'x')\nos.chmod('a.png', 0)",
    "raise ValueError(chr(0xd83d))",
])
def test_odd_programs_still_get_an_answer(code):
    result = runner.run(code)
    json.dumps(result, ensure_ascii=False).encode()
    assert result["pictures"] == []


def test_output_errors_and_memory_have_a_limit():
    loud = runner.run("while True: print('x' * 1_000_000)")
    assert "far too much" in loud["error"]["plain"] and loud["error"]["line"] == 1
    assert len(runner.run("raise ValueError('x' * 1_000_000)")["error"]["message"]) < 5000
    assert len(runner.run("x = 1", tests="assert False, 'x' * 1_000_000")["failed"]) < 5000
    full = runner.run("items = [1]\nfor x in items: items.append(x + 1)")
    assert "3 GB of memory" in full["error"]["message"]


def test_a_training_example_may_use_more_memory_and_larger_files():
    big = "open(\"x\", \"wb\").write(bytes(60_000_000))\nprint(\"saved\")"
    assert runner.run(big)["error"]["type"] == "OSError"
    assert runner.run(big, limits=runner.HEAVY)["output"] == "saved\n"
    late = runner.run("while True: pass", timeout=1, limits=runner.HEAVY)
    assert "training did not finish" in late["error"]["plain"]
    assert runner.run("import os\nprint(os.environ[\"HF_HUB_OFFLINE\"], os.path.isdir(os.environ[\"AGENTMASTER_MODELS\"]))")["output"] == "1 True\n"


@pytest.mark.parametrize("change", [{"files": ["x"]}, {"needs": "training", "files": []}, {"needs": "training", "files": [1]}])
def test_files_belong_to_training_lessons(change):
    base = next(x for x in lessons.load() if x["needs"] == "nothing")
    assert any("files lists" in p for p in lessons.problems({**base, **change}))
    assert lessons.problems({**base, "needs": "training", "files": ["x"]}) == lessons.problems({**base, "needs": "training"}) == []


@pytest.mark.parametrize("old, new", [("state: Full", "state: Parcel"), ('"heavy": ', '"havy": ')])
def test_a_label_that_a_step_does_not_get_is_explained_with_both_causes(old, new):
    lesson = next(x for x in lessons.load() if x["id"] == "s3-02")
    code = lesson["exercise"]["solution"]
    assert old in code
    head, tail = code.rsplit(old, 1)
    failed = runner.run(head + new + tail, tests=lesson["exercise"]["tests"])["failed"]
    assert "did not get it" in failed and "the one after state:" in failed and "of your code" in failed
