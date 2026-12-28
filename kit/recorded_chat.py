"""Real replies from live models, recorded once with Ollama and kept in recorded_chat.json. For the tests only.

RecordedChat is used like ChatOllama, but it only looks replies up. It knows only the exact settings and messages that were
recorded, and says so for any other. ps() does the same for ollama.ps().

To record: run the same code with RECORD_CHAT=1 in the environment. Then every call goes to Ollama, and is added to the file.
"""
import json
import os
from pathlib import Path
from types import SimpleNamespace

from langchain_core.messages import AIMessage

FILE = Path(__file__).with_name("recorded_chat.json")
LIVE = os.environ.get("RECORD_CHAT") == "1"


def _known() -> dict:
    return json.loads(FILE.read_text(encoding="utf-8")) if FILE.exists() else {"replies": {}, "memory": {}}


def _add(part: str, new: dict) -> None:
    known = _known()
    known[part].update(new)
    FILE.write_text(json.dumps(known, ensure_ascii=False, indent=1), encoding="utf-8")


class RecordedChat:
    """A stand-in for ChatOllama: real replies, recorded earlier, for the calls of the lessons only."""

    def __init__(self, **settings):
        self.settings = settings

    def invoke(self, messages) -> AIMessage:
        key = json.dumps([self.settings, messages], sort_keys=True, ensure_ascii=False)
        if LIVE:
            from langchain_ollama import ChatOllama

            reply = ChatOllama(**self.settings).invoke(messages)
            times = {k: v for k, v in reply.response_metadata.items() if k.endswith("_duration")}
            _add("replies", {key: {"content": reply.content, "usage_metadata": reply.usage_metadata, "response_metadata": times}})
        saved = _known()["replies"]
        if key not in saved:
            raise ValueError(f"No reply was recorded for this call to {self.settings.get('model')}. Record it again with RECORD_CHAT=1.")
        return AIMessage(**saved[key])


def ps() -> SimpleNamespace:
    """The size of every model that was loaded while recording, as ollama.ps() gives it."""
    if LIVE:
        import ollama

        _add("memory", {m.model: m.size for m in ollama.ps().models})
    return SimpleNamespace(models=[SimpleNamespace(model=name, size=size) for name, size in _known()["memory"].items()])
