"""One-line repairs that need no model. Each is only a suggestion: it counts when the learner's code passes every check with it."""
import ast
import difflib
import re
import time

Step = tuple[int, int, list[str]]  # from line, to line, new lines, counted from 0
INSIDE = [(r"\.(lower|upper|strip|split|items|keys|values|copy|commit|title)\b(?!\()", r".\1()"), (r"^(\s*)(\w+) = (\2\.(?:append|extend|sort|reverse|update|add|insert|remove)\()", r"\1\3"), (r"^(\s*)if ", r"\1elif "), (r"^(\s*)elif ", r"\1if "),
          (r"(?<![\w\"'])(?=([\"'])[^\"'\n]*\{\w[^\"'\n]*\1)", "f"), (r"(?<![<>=!-])>(?![=>])", ">="), (r">=", ">"), (r"(?<![<>=!])<(?![=<])", "<="), (r"<=", "<"), (r"==", "!="), (r"!=", "=="),
          (r"\brange\(1, ([\w.]+)\)", r"range(\1)"), (r"\brange\(1, ([\w.]+)\)", r"range(1, \1 + 1)"), (r"\brange\(([\w.]+)\)", r"range(1, \1 + 1)"),
          (r"^(\s*)print\((.*)\)\s*$", r"\1return \2"), (r"^(\s*)(?!return\b|raise\b|if\b|for\b|while\b|def\b|class\b|else\b|elif\b|with\b|try\b|import\b|from\b)(?=\S)(?!.*[^=!<>]=[^=])", r"\1return "),
          (r" and ", " or "), (r" or ", " and "), (r"\bany\(", "all("), (r"\ball\(", "any("), (r"\bmin\(", "max("), (r"\bmax\(", "min("), (r"\[0\]", "[-1]"), (r"\[-1\]", "[0]"), (r"\bnot ", "")]
RARER = [(r"^(\s*[\w.\[\]\"']+) = ", r"\1 += "), (r" \+= ", " = "), (r" == (?=True|False|None)", " is "), (r"(?<=[\w\])])\[([\"']\w+[\"']|[a-z_]\w*)\]", r".get(\1)"), (r"\.get\(([^(),]+)\)", r"[\1]"),
         (r"\"a\"", '"w"'), (r"\"w\"", '"a"'), (r"\.append\(", ".extend("), (r"\.extend\(", ".append("), (r"\bbreak\b", "continue"), (r"\bcontinue\b", "break"), (r"\bTrue\b", "False"), (r"\bFalse\b", "True"),
         (r" \+ ", " - "), (r" - ", " + "), (r" \* ", " / "), (r" / ", " * "), (r" / ", " // "), (r" // ", " / "), (r"\bcopy\.copy\(", "copy.deepcopy("), (r"(\w+) in ", r"\1.lower() in "), (r" in (\w+)\b", r" in \1.lower()"),
         (r"\(([a-z_]\w*)\)", r"(**\1)"), (r"\(([a-z_]\w*)\)", r"(*\1)"), (r"\bstr\(([\w.]+\(\w*\))\)", r"\1.decode()"), (r"(?<![\w.\"'])((?:\w+\.)*[a-z_]\w*\()(?<!print\()", r"await \1"), (r"(?<![\w.\"'])((?:\w+\.)*[a-z_]\w*\(\w*\))", r"(await \1)"), (r" in (\w+):", r" in \1.items():"), (r"\.items\(\)", ""), (r"(\w+)\[(\w+)\] = \[(.+)\]$", r"\1.setdefault(\2, []).append(\3)"),
         (r"\.strip\(\)", ""), (r"\.lower\(\)", ""), (r"\breturn (\w+)$", r"return str(\1)"), (r"\breturn (\w+)$", r"return int(\1)")]
START = re.compile(r"\s*(?:def|class|async|import|from|@|else|elif|try|except|finally|with|for|while|if)\b|\s*(?:#|\"\"\"|@)")
WORD = re.compile(r"(?<![\w.\"'])[A-Za-z_]\w*(?![\w\"'])")
LABEL = re.compile(r"([\"'])(\w+)\1")
KEYWORDS = set("and as assert async await break class continue def del elif else except False finally for from global if import in is lambda None nonlocal not or pass raise return True try while with yield print self".split())


def depth(line: str) -> int:
    return len(line) - len(line.lstrip())


def replaced(line: str, rules: list[tuple[str, str]]) -> list[str]:
    return [line[:spot.start()] + spot.expand(new) + line[spot.end():] for old, new in rules for spot in re.finditer(old, line)]


def numbers(line: str) -> list[str]:
    """Every small whole number, one more and one less."""
    return [line[:m.start()] + str(int(m[0]) + by) + line[m.end():] for m in re.finditer(r"(?<![\w.\"'])\d{1,3}(?![\w.\"'])", line) for by in (1, -1) if int(m[0]) + by >= 0]


def signs(lines: list[str], fault: SyntaxError) -> list[Step]:
    """A sign that is missing or too much, near the place where Python stopped reading."""
    at = min((fault.lineno or 1) - 1, len(lines) - 1)
    found = []
    for n in dict.fromkeys(x for x in (at, at - 1, at + 1, at - 2) if 0 <= x < len(lines) and lines[x].strip()):
        line = lines[n].rstrip()
        for spot in range(len(line), depth(line), -1):
            found += [(n, n + 1, [line[:spot] + sign + line[spot:]]) for sign in ("):" if spot == len(line) else ")", ")", ",", "]", "}", ":", '"', "'", "(", "[", "{", "=")]
        found += [(n, n + 1, [line[:k] + line[k + 1:]]) for k in range(len(line) - 1, depth(line), -1) if line[k] in "()[]{},:\"'="]
    return found


def suggestions(code: str, good: str, result: str, limit: int = 2500, stop=None) -> list[Step]:
    """The likely ones first: common slips before rare ones, and lines that the course's answer does not have before lines that it has."""
    lines = code.rstrip("\n").splitlines()
    try:
        ast.parse(code)
    except ValueError:
        return []
    except SyntaxError as exc:
        return unlike(lines, [(0, x) for x in signs(lines, exc) + moved_in(lines)], limit, stop)
    right = [x.strip() for x in good.strip().splitlines() if x.strip()]
    spoken = {w for w in re.findall(r"\w{3,}", result.split("\nIn plain words")[0])}
    said = {int(n) - 1 for n in re.findall(r"\bline (\d+)", result)}
    names = {}
    for word in WORD.findall(re.sub(r"\"\"\".*?\"\"\"|([\"']).*?\1|#.*", " ", code, flags=re.S)):
        if word not in KEYWORDS:
            names[word] = names.get(word, 0) + 1
    classes = set(re.findall(r"^\s*class (\w+)", code, re.M))
    loops = dict.fromkeys(x for found in re.findall(r"\bfor ([\w, ]+) in ", code) for x in re.findall(r"\w+", found))
    labels = dict.fromkeys(x[2] for x in LABEL.finditer(code))
    tries: list[tuple[float, Step]] = []

    def suspect(n: int) -> float:
        """Smaller comes earlier."""
        text = lines[n].strip()
        return (1.5 if text in right else 0) - (1 if n in said else 0) - (0.5 if spoken & set(re.findall(r"\w{3,}", text)) else 0)

    def add(rank: float, n: int, step: Step):
        tries.append((rank + suspect(n), step))
    for n, line in enumerate(lines):
        if not line.strip() or line.lstrip().startswith(("#", '"""')):
            continue
        spaces = " " * depth(line)
        for new in replaced(line, INSIDE):
            add(0, n, (n, n + 1, [new]))
        for m in LABEL.finditer(line):  # a name in quotes that should be the name itself, or another label
            if m[2] in names:
                add(0, n, (n, n + 1, [line[:m.start()] + m[2] + line[m.end():]]))
            for other in labels:
                if other != m[2]:
                    near = difflib.SequenceMatcher(None, other, m[2]).ratio() > 0.7
                    add(0.5 if near else 3, n, (n, n + 1, [line[:m.start(2)] + other + line[m.end(2):]]))
        for m in re.finditer(r"([\"'])[^\"'\n]{1,20}\1", line):  # a fixed text where the loop has a name for it
            for name in loops:
                add(1, n, (n, n + 1, [line[:m.start()] + name + line[m.end():]]))
        for new in replaced(line, RARER):
            add(1, n, (n, n + 1, [new]))
        for new in numbers(line):
            add(1.5, n, (n, n + 1, [new]))
        for m in WORD.finditer(line):
            if m[0] in names:
                for other in names:
                    if other != m[0] and other[0].isupper() == m[0][0].isupper() and (m[0] not in classes or other in classes):
                        near = difflib.SequenceMatcher(None, other, m[0]).ratio() > 0.7
                        add(0.5 if near or m[0] in classes else 1 if names[other] == 1 else 2, n, (n, n + 1, [line[:m.start()] + other + line[m.end():]]))
        for text in right:
            if text != line.strip() and difflib.SequenceMatcher(None, text, line.strip()).ratio() > 0.6:
                add(0.5, n, (n, n + 1, [spaces + text]))
        if not START.match(line):
            add(1, n, (n, n + 1, []))
            for word in ("break", "continue"):
                add(2, n, (n + 1, n + 1, [spaces + word]))
    for step in moved_in(lines):
        add(0.7, step[0], step)
    mine = {x.strip() for x in lines}
    for n, line in enumerate(lines):
        after = [depth(line) + 4 * line.rstrip().endswith((":",))] + ([depth(lines[n + 1])] if n + 1 < len(lines) and lines[n + 1].strip() else [0])
        for deep in dict.fromkeys(after):
            for text in right:
                if text not in mine and not START.match(text):
                    add(1.5, n, (n + 1, n + 1, [" " * deep + text]))
        last = n + 1 == len(lines) or not lines[n + 1].strip() or depth(lines[n + 1]) < depth(line)
        if last and line.strip() and depth(line):
            owner = next((k for k in range(n, -1, -1) if re.match(r"\s*(?:async )?def ", lines[k]) and depth(lines[k]) < depth(line)), None)
            if owner is not None:
                own = dict.fromkeys(re.findall(r"^\s+(\w+)(?:: [^=]+)? \+?= ", "\n".join(lines[owner:n + 1]), re.M))
                for name in own:
                    tries.append((0.5, (n + 1, n + 1, [" " * (depth(lines[owner]) + 4) + "return " + name])))
    for n, line in enumerate(lines):
        if not line.strip() or START.match(line):
            continue
        fresh = re.match(r"\s*[\w.]+ = (?:-?\d+|\[\]|\{\}|\"\"|None|True|False|set\(\))\s*$", line)
        for to in range(max(n - 12, 0), min(n + 13, len(lines)) + 1):
            if to in (n, n + 1):
                continue
            for deep in dict.fromkeys(depth(lines[k]) for k in (to - 1, to) if 0 <= k < len(lines) and lines[k].strip()):
                new = " " * deep + line.strip()
                tries.append((2 + suspect(n) + abs(to - n) / 50, (to, n + 1, [new] + lines[to:n]) if to < n else (n, to, lines[n + 1:to] + [new])))
                if fresh:
                    tries.append((1.5 + abs(to - n) / 50, (to, to, [new])))
    return unlike(lines, tries, limit, stop)


def moved_in(lines: list[str]) -> list[Step]:
    """One line at the wrong depth, and two neighbours in the wrong order."""
    return ([(n, n + 1, [" " * 4 + line]) for n, line in enumerate(lines) if line.strip()] + [(n, n + 1, [line[4:]]) for n, line in enumerate(lines) if line.startswith("    ")]
            + [(n, n + 2, [lines[n + 1], lines[n]]) for n in range(len(lines) - 1) if lines[n].strip() and lines[n + 1].strip()])


def loop_ends(tree: ast.AST) -> int:
    """How many loops have an else of their own. Beginners never mean that."""
    return sum(isinstance(x, (ast.For, ast.While)) and bool(x.orelse) for x in ast.walk(tree))


def unlike(lines: list[str], tries: list[tuple[float, Step]], limit: int, stop=None, seconds: float = 2) -> list[Step]:
    """Only what Python can read, and nothing twice. Reading a long program again for every try takes too long, so only the part around the change is read."""
    end, seen, found, parts = time.monotonic() + seconds, set(), [], []
    try:
        tree = ast.parse("\n".join(lines))
        begins = [min([x.lineno, *(d.lineno for d in getattr(x, "decorator_list", []))]) - 1 for x in tree.body]
        parts = [(a, b) for a, b in zip([0, *begins[1:]], [*begins[1:], len(lines)]) if a < b]
        seen, ends = {(a, ast.dump(ast.parse("\n".join(lines[a:b])))) for a, b in parts} | {(-1, ast.dump(tree))}, loop_ends(tree)
    except (SyntaxError, ValueError):
        parts, ends = [], 0
    for _, (a, b, new) in sorted(tries, key=lambda x: x[0]):
        if len(found) >= limit or time.monotonic() > end or stop and stop.is_set():
            break
        first, last = next(((x, y) for x, y in parts if x <= a and b <= y and (a < y or b == y)), (-1, len(lines)))
        if new and re.match(r"(?:elif|else|except|finally)\b", new[0]):
            first, last = -1, len(lines)  # it belongs to the part before it
        try:
            tree = ast.parse("\n".join(lines[max(first, 0):a] + new + lines[b:last]))
        except (SyntaxError, ValueError):
            continue
        if (means := (first, ast.dump(tree))) in seen:
            continue
        seen.add(means)
        if loop_ends(tree) > ends:  # an else that belongs to a loop passes a check only by luck
            continue
        follows = next((x for x in lines[b:] if x.strip()), "")
        if a == b and re.match(r"\s*(?:return|break|continue|raise)\b", new[-1]) and depth(follows) == depth(new[-1]) and not re.match(r"\s*(?:else|elif|except|finally|def|class|async|@)\b", follows):
            continue  # everything below it would never run, and that repairs nothing
        found.append((a, b, new))
    return found
