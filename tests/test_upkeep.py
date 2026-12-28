import re
import tomllib
from pathlib import Path

from app import model, proof
from tools import results, upgrade

ROOT = Path(__file__).resolve().parent.parent


def test_loosen_removes_only_version_numbers():
    text = (ROOT / "pyproject.toml").read_text()
    free = tomllib.loads(upgrade.loosen(text))
    now = tomllib.loads(text)
    assert [re.match(r"[\w.\[\],-]+", d)[0] for d in now["project"]["dependencies"]] == free["project"]["dependencies"]
    assert {k: v for k, v in now.items() if k != "project"} == {k: v for k, v in free.items() if k != "project"}
    assert upgrade.loosen('dependencies = [\n    "a[b,c]==1.0",\n    "d-e>=2",\n]\n') == 'dependencies = [\n    "a[b,c]",\n    "d-e",\n]\n'


def shared(learner, form, before, after=None, start=0):
    def check(kind, form, n):
        return {"check": kind, "form": form, "day": "2027-01-01", "lessons_passed_at_start": start, "skills": [{"skill": t["id"], "passed": i < n} for i, t in enumerate(proof.load())]}
    other = "b" if form == "a" else "a"
    return {"learner": learner, "checks": [check("before", form, before)] + ([check("after", other, after)] if after is not None else [])}


def test_results_are_counts_with_their_limits():
    text = results.summary([shared("aaaaaaaa", "a", 1, 8), shared("bbbbbbbb", "a", 2, 2, 5), shared("cccccccc", "b", 0), shared("aaaaaaaa", "a", 1)])
    assert "Learners: 3" in text and "2 learners. 1 solved more, 1 the same, 0 fewer" in text and "Middle change: +3.5" in text
    assert "%" not in text and "everyone began with form a" in text and "better than another" in text and "1 of them had passed lessons" in text


def test_models_that_do_not_fit_are_never_offered(monkeypatch):
    monkeypatch.setattr(model, "installed", lambda: ["qwen3:8b", "embeddinggemma:latest"])
    small, large = model.jobs(8), model.jobs(64)
    for page, memory in ((small, 8), (large, 64)):
        for m in (m for j in page["jobs"] for m in j["local"]):
            assert m["fits"] == (m["gb"] * 1.2 + 4 <= memory)
            assert m["installed"] == (m["name"] in ("qwen3:8b", "embeddinggemma"))
    assert not next(m for j in small["jobs"] for m in j["local"] if m["name"] == "qwen3:8b")["fits"]
    monkeypatch.setattr(model, "installed", lambda: None)
    assert not model.jobs(16)["running"] and "Open the Ollama app" in model.trouble()
