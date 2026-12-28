"""Downloads the three small models of Stages 8 and 9, once, into models/.  uv run python -m tools.get_models"""
import sys

from huggingface_hub import snapshot_download

from app.model import FILES

# A fixed version of each, so that every learner gets the files the lessons were measured with. All are Apache 2.0.
MODELS = {"HuggingFaceTB/SmolLM2-135M-Instruct": "12fd25f77366fa6b3b4b768ec3050bf629380bac",
          "cross-encoder/ms-marco-MiniLM-L6-v2": "233902d25c440f23af6f7d6e94d2946bac0bee0a",
          "openai/whisper-tiny.en": "87c7102498dcde7456f24cfd30239ca606ed9063"}


def main() -> int:
    for name, version in MODELS.items():
        folder = FILES / name.split("/")[1]
        if (folder / "model.safetensors").is_file():
            print(f"{folder.name} is here already.")
            continue
        print(f"Downloading {folder.name} ...", flush=True)
        try:
            snapshot_download(name, revision=version, local_dir=folder, allow_patterns=["*.json", "*.txt", "*.jinja", "model.safetensors", "README.md"])
        except Exception as exc:
            print(f"It did not work: {exc}\nCheck the internet connection and run the same command again. It goes on where it stopped.", file=sys.stderr)
            return 1
    print("Ready. The lessons of Stages 8 and 9 can use them without the internet.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
