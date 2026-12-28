"""Videos by other people for each lesson. They are links: the course needs none of them and loads nothing from YouTube."""
import tomllib
from pathlib import Path

FILE = Path(__file__).resolve().parent.parent / "videos.toml"
NEEDS = {"id": str, "title": str, "channel": str, "seconds": int, "uploaded": str, "language": str, "start": int, "why": str, "warning": str}


def problems(lists: dict[str, list[dict]], lessons: set[str]) -> list[str]:
    bad = [f"{name} is not a lesson" for name in lists if name not in lessons]
    for name, videos in lists.items():
        if len(videos) > 3 or len({v.get("id") for v in videos}) != len(videos):
            bad.append(f"{name} has more than three videos, or one twice")
        for v in videos:
            wrong = [f"{name}: {k} is missing or of the wrong kind" for k, kind in NEEDS.items() if not isinstance(v.get(k), kind)]
            if not wrong and (len(v["id"]) != 11 or not 0 <= v["start"] < v["seconds"] or not v["why"]):
                wrong = [f"{name}: {v['id']} has a wrong id or start, or does not say why to watch it"]
            bad += wrong
    return bad


def load(file: Path = FILE) -> dict:
    return tomllib.loads(file.read_text(encoding="utf-8")) if file.exists() else {"checked": "", "lesson": {}}
