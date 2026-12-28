"""The live models on this computer, and plain words for when one cannot answer."""
import os
import tomllib
from pathlib import Path

import httpx

MODEL = "qwen3:8b"
OLLAMA = "http://127.0.0.1:11434"
FILES = Path(__file__).resolve().parent.parent / "models"  # small models that a lesson trains or opens itself, without Ollama
JOBS = Path(__file__).resolve().parent.parent / "models.toml"
SYSTEM_GB = 4  # what the system and a browser need for themselves


def full(name: str) -> str:
    return name if ":" in name else name + ":latest"


def installed() -> list[str] | None:
    """The names of the downloaded models, or None when Ollama does not answer."""
    try:
        return [m["name"] for m in httpx.get(OLLAMA + "/api/tags", timeout=3).json()["models"]]
    except (httpx.HTTPError, ValueError, KeyError):
        return None


def trouble(names: list[str] | None = None) -> str | None:
    """What the learner must do before these models can answer, or None when they are ready."""
    have = installed()
    if have is None:
        return "The real model is not running. Open the Ollama app, wait a few seconds, and try again. If Ollama is not on this computer, stop AgentMaster and run the setup again: it brings Ollama too."
    for name in names or [MODEL]:
        if full(name) not in have:
            return f"Ollama is running, but the model {name} is missing. Stop AgentMaster and run the setup again, or open Terminal and run: ollama pull {name}"
    return None


def awake() -> bool:
    """Whether the tutor's model is in the memory already, so that using it costs no more."""
    try:
        return full(MODEL) in [m["name"] for m in httpx.get(OLLAMA + "/api/ps", timeout=3).json()["models"]]
    except (httpx.HTTPError, ValueError, KeyError):
        return False


def missing_files(names: list[str]) -> str | None:
    """What the learner must do before a training lesson can open its small models, or None when they are here."""
    if all((FILES / name / "model.safetensors").is_file() for name in names):
        return None
    return "This lesson opens a small model that is not on this computer yet. Stop AgentMaster and run the setup again: it downloads what is missing."


def memory_gb() -> float:
    return os.sysconf("SC_PHYS_PAGES") * os.sysconf("SC_PAGE_SIZE") / 2**30


def fits(gb: float, memory: float) -> bool:
    """A model needs its own size and about a fifth more for the talk."""
    return gb * 1.2 + SYSTEM_GB <= memory


def jobs(memory: float | None = None) -> dict:
    """The page Models: each job with its models, what is here already and what fits."""
    memory, have = memory or memory_gb(), installed()
    listing = tomllib.loads(JOBS.read_text(encoding="utf-8"))
    for job in listing["job"]:
        for m in job["local"]:
            m["installed"], m["fits"] = have is not None and full(m["name"]) in have, fits(m["gb"], memory)
    return {"memory": round(memory), "running": have is not None, "jobs": listing["job"], "cloud": listing["cloud"]}
