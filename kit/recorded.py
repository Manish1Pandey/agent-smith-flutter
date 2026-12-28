"""Real vectors from embeddinggemma and nomic-embed-text, recorded once with Ollama and kept in recorded.npz.

RecordedEmbeddings is used like OllamaEmbeddings, but it only looks texts up. So it is quick, gives the same result every
time, and works without a model. It knows only the texts that were recorded for the lessons, and says so for any other.

To record more:  python kit/recorded.py texts.json      (a list of texts; Ollama must be running with both models)
"""
from pathlib import Path

import numpy as np
from langchain_core.embeddings import Embeddings

FILE = Path(__file__).with_name("recorded.npz")
MODELS = ("embeddinggemma", "nomic-embed-text")
_loaded: dict = {}


def _load() -> dict:
    if not _loaded:
        with np.load(FILE) as saved:
            _loaded["place"] = {str(text): i for i, text in enumerate(saved["texts"])}
            _loaded.update({model: saved[model] for model in MODELS})
    return _loaded


class RecordedEmbeddings(Embeddings):
    """A stand-in for OllamaEmbeddings: real vectors, recorded earlier, for the texts of the lessons only."""

    def __init__(self, model: str = "embeddinggemma"):
        if model not in MODELS:
            raise ValueError(f"Only these models were recorded: {', '.join(MODELS)}. You asked for {model}.")
        self.model = model

    def embed_documents(self, texts: list[str]) -> list[list[float]]:
        saved = _load()
        for text in texts:
            if text not in saved["place"]:
                raise ValueError(f"No vector was recorded for {text!r}. This stand-in knows only the exact texts of the lesson. For your own texts, use OllamaEmbeddings(model=\"embeddinggemma\").")
        return [saved[self.model][saved["place"][text]].tolist() for text in texts]

    def embed_query(self, text: str) -> list[float]:
        return self.embed_documents([text])[0]


def record(texts: list[str]) -> int:
    """Add the vectors of new texts to the file, rounded to about 3 digits (float16). Returns how many were new."""
    from langchain_ollama import OllamaEmbeddings

    known = list(_load()["place"]) if FILE.exists() else []
    new = [t for t in dict.fromkeys(texts) if t not in set(known)]
    if new:
        rows = {}
        for model in MODELS:
            fresh = np.array(OllamaEmbeddings(model=model).embed_documents(new), dtype=np.float16)
            rows[model] = np.concatenate([_load()[model], fresh]) if known else fresh
        np.savez_compressed(FILE, texts=np.array(known + new), **rows)
        _loaded.clear()
    return len(new)


if __name__ == "__main__":
    import json
    import sys

    print("new texts:", record(json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))))
