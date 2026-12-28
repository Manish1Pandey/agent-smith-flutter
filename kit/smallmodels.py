"""The small models of the training lessons. They are ordinary folders in models/, opened without Ollama and without the internet."""
import os
from pathlib import Path

FOLDER = Path(os.environ.get("AGENTMASTER_MODELS", Path(__file__).resolve().parent.parent / "models"))
CHAT = "SmolLM2-135M-Instruct"      # 135 million numbers, Apache 2.0
RERANK = "ms-marco-MiniLM-L6-v2"    # scores a question and a text together, Apache 2.0
SPEECH = "whisper-tiny.en"           # writes down English speech, 38 million numbers, Apache 2.0


def where(name):
    """The folder of a small model, as text for from_pretrained."""
    return str(FOLDER / name)


def own(name):
    """The folder models/mine/<name>, for a model that you trained. It stays after the program ends."""
    if not name.replace("-", "").replace("_", "").isalnum():
        raise ValueError("Use only letters, digits, - and _ in the name.")
    folder = Path(os.environ.get("AGENTMASTER_MINE", FOLDER / "mine")) / name  # the tests keep theirs apart from yours
    folder.mkdir(parents=True, exist_ok=True)
    return str(folder)


def device():
    """The fastest place to train here: the graphics part of the chip when there is one."""
    import torch
    return "mps" if torch.backends.mps.is_available() else "cuda" if torch.cuda.is_available() else "cpu"
