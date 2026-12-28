"""Opens the real app from the folder online/ inside a lesson, without a server."""
import sys
from pathlib import Path

from fastapi.testclient import TestClient

ONLINE = Path(__file__).resolve().parent.parent / "online"
TOKENS = {"asha": "practice-token-of-asha", "ravi": "practice-token-of-ravi"}    # only for lessons. They open nothing real


def open_app(build=None, model=None, **settings):
    """with open_app() as web: web.get("/me", ...). Settings are written as in .env: PER_MINUTE="5"."""
    if str(ONLINE) not in sys.path:
        sys.path.insert(0, str(ONLINE))
    from agent import build_agent
    from app import make_app
    from models import PracticeModel
    from settings import read_settings
    users = ",".join(f"{name}:{token}" for name, token in TOKENS.items())
    chosen = read_settings({"USER_TOKENS": users, **settings})
    if model is None and chosen.model == "practice":
        model = PracticeModel(pause=0)  # the pause between words is for people who watch the page
    return TestClient(make_app(chosen, model=model, build=build or build_agent))
