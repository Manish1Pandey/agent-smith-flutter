"""A learner who knows no Python must meet every way of writing it with an explanation, in the first lesson that shows it or before."""
import ast
import re

from app import lessons, runner


def ways(code: str) -> set[str]:
    found = set()
    try:
        tree = ast.parse(code)
    except SyntaxError:
        return found
    for n in ast.walk(tree):
        kind = type(n).__name__
        found.add(kind)
        if kind == "Call":
            found.add(f"{getattr(n.func, 'id', None)}()")
            found.add(f".{getattr(n.func, 'attr', None)}()")
            found |= {"f(**x)"} if any(k.arg is None for k in n.keywords) else set()
            found |= {"f(*x)"} if any(isinstance(a, ast.Starred) for a in n.args) else set()
        if kind == "BoolOp" and isinstance(n.op, ast.Or) and not any(isinstance(v, (ast.Compare, ast.BoolOp, ast.UnaryOp)) for v in n.values):
            found.add("x or y")
        if kind in ("List", "Tuple") and any(isinstance(a, ast.Starred) for a in n.elts):
            found.add("[*x]")
        if kind == "Dict" and None in n.keys:
            found.add("{**x}")
        if kind == "FunctionDef":
            found |= {"default"} if n.args.defaults else set()
            found |= {"**kw"} if n.args.kwarg else set()
            found |= {"decorator"} if n.decorator_list else set()
            found |= {"def in def"} if any(isinstance(m, ast.FunctionDef) and m is not n for m in ast.walk(n)) else set()
        if kind == "Assign" and isinstance(n.targets[0], ast.Tuple):
            found.add("a, b =")
        if kind == "Return" and isinstance(n.value, ast.Tuple):
            found.add("return a, b")
        if kind == "Raise" and n.exc is None:
            found.add("raise alone")
        if kind == "FormattedValue" and n.format_spec:
            found.add("format")
        if kind == "FormattedValue" and n.conversion == 114:
            found.add("!r")
    return found


# A way of writing Python, and words that must be there to explain it.
EXPLAINED = {
    "JoinedStr": "f-string", "Slice": "last two", ".get()": "second value", "{**x}": "copy with one change", "AugAssign": "short way to write",
    "While": "while loop", "Try": "inside `try:`", "Raise": "raise one yourself", "ClassDef": "class is a plan", "f(**x)": "Two stars open",
    "AsyncFunctionDef": "async def", "f(*x)": r"gather\(\*jobs\) starts the whole list", "format": "one digit after the point", "decorator": "@staticmethod means",
    "zip()": "in pairs", ".split()": "cut the text", ".items()": "each label with its value", "Break": "break to leave", "range()": "set number of times",
    "enumerate()": "also counts", "ListComp": "loop in one line", "a, b =": "two names at once", "reversed()": "newest first", ".insert()": "at the front",
    "any()": "at least one", "sum()": "adds them up", ".values()": "without the labels", "round()": "2 digits after the point", "NotEq": "is not equal to",
    ".join()": "puts the texts together", "default": "unless the caller gives", "return a, b": "two values at once", "Continue": "go on with the next",
    "x or y": "the second one is used when the first is empty", "str()": "turns it into text", "def in def": "function written inside another", "Yield": "uses `yield`",
    "set()": "a set is like a list", "bool()": "turns it into True or False", "sorted()": "sorted", "DictComp": "builds a dictionary in one line",
    "SetComp": "builds a set in one line", "IfExp": "in one line: the first value", "Lambda": "function in one line", "With": "closed again", "raise alone": "raise alone",
    "all()": "true for every one", ".startswith()": "begins with", "[*x]": "puts the names of all", "isinstance()": "tell the kinds apart", "Assert": "stops with the message",
    "!r": "with its quotes", "**kw": "collects everything else", "min()": "the smaller of the two", "FloorDiv": "rounds up", ".pop()": "takes the last one out", ".extend()": "adds every item",
    "max()": "the largest",
}


def test_every_way_of_writing_python_is_explained_when_it_first_appears():
    seen, wrong = "", []
    left = {k: v for k, v in EXPLAINED.items() if v}
    for lesson in lessons.load():
        codes = [lesson["run"]["code"], lesson["break"]["code"], lesson["exercise"]["starter"], lesson["exercise"]["solution"]]
        seen += " ".join([lessons.reading_text(lesson), *(line.split("#", 1)[1] for c in codes for line in c.split("\n") if "#" in line)]) + "\n"
        used = set().union(*map(ways, codes))
        for way in [w for w in left if w in used]:
            words = left.pop(way)
            if not re.search(words, seen, re.IGNORECASE):
                wrong.append(f"{lesson['id']} is the first to use {way}, and nothing there says '{words}'")
    assert not wrong, "\n".join(wrong)


def test_hints_do_not_point_to_numbers_that_the_task_lacks():
    for lesson in lessons.load():
        exercise = lesson["exercise"]
        for hint in exercise["hints"]:
            for number in re.findall(r"\b(?:requirement|rule|point|part|step) (\d+)", hint, re.IGNORECASE):
                assert re.search(rf"^{number}\. ", exercise["task"], re.MULTILINE), f"{lesson['id']}: a hint names number {number}, and the task has none"


def test_a_pause_continues_only_as_the_lesson_says():
    code = next(x for x in lessons.load() if x["id"] == "s3-10")["run"]["code"]
    last = 'print(graph.invoke(Command(resume="approve"), settings)["result"])'
    assert code.count(last) == 1
    for change, result in [("", "'result': 'paid 20000'"),
                           ('settings = {"configurable": {"thread_id": "refund-8"}}', "KeyError"),
                           ("graph = plan.compile(checkpointer=InMemorySaver())", "KeyError"),      # as after a restart
                           ("graph = plan.compile()", "without checkpointer")]:
        out = runner.run(code.replace(last, f'{change}\nprint(graph.invoke(Command(resume="approve"), settings))'))
        assert result in str(out), (change, out)


def test_the_app_project_says_that_the_tools_are_missing():
    exercise = next(x for x in lessons.load() if x["id"] == "s6-09")["exercise"]
    for code in (exercise["starter"], exercise["solution"].replace("tools=[find_book, my_loans]", "tools=[]")):
        assert "get both tools" in runner.run(code, tests=exercise["tests"])["failed"]
