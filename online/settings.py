"""Everything that differs between this computer and a server. The rest of the code never asks where it runs."""
import os
from dataclasses import dataclass, field


@dataclass(frozen=True)
class Settings:
    users: dict[str, str] = field(repr=False)    # token -> user name. repr=False keeps secrets out of printed text
    model: str = "practice"
    model_url: str = "http://localhost:11434"
    model_key: str = field(default="", repr=False)
    database_url: str = field(default="", repr=False)
    per_minute: int = 10       # requests of one user in 60 seconds
    per_day: int = 50          # questions of one user in a day
    all_per_day: int = 200     # questions of all users together in a day
    at_once: int = 8           # answers that are being written at the same moment
    heartbeat: float = 10.0    # seconds of silence before a sign of life is sent


def read_users(text):
    """'asha:TOKEN,ravi:TOKEN' becomes {TOKEN: 'asha', TOKEN: 'ravi'}. The message never repeats a token."""
    users = {}
    for number, part in enumerate(text.split(","), 1):
        name, _, token = part.strip().partition(":")
        if not name or len(token) < 20:
            raise ValueError(f"entry {number} must be name:token, with a token of at least 20 characters")
        if token in users or name in users.values():
            raise ValueError(f"entry {number} repeats a name or a token")
        users[token] = name
    return users


def read_settings(env=os.environ):
    """Read and check all settings at once. All problems are listed together, and no value is shown."""
    problems, found = [], {}

    def read(name, turn, default=None):
        text = env.get(name, "").strip()
        if not text and default is None:
            problems.append(f"{name} is missing")
        elif text:
            try:
                found[name] = turn(text)
            except ValueError as error:
                problems.append(f"{name}: {error}" if turn is read_users else f"{name} is not a number above 0")
        return found.get(name, default)

    def above_zero(kind):
        def turn(text):
            number = kind(text)
            if not 0 < number < 1_000_000:
                raise ValueError
            return number
        return turn

    settings = Settings(
        users=read("USER_TOKENS", read_users) or {},
        model=read("MODEL", str, "practice"),
        model_url=read("MODEL_URL", str, "http://localhost:11434").rstrip("/"),
        model_key=read("OLLAMA_API_KEY", str, ""),
        database_url=read("DATABASE_URL", str, ""),
        per_minute=read("PER_MINUTE", above_zero(int), 10),
        per_day=read("PER_DAY", above_zero(int), 50),
        all_per_day=read("ALL_PER_DAY", above_zero(int), 200),
        at_once=read("AT_ONCE", above_zero(int), 8),
        heartbeat=read("HEARTBEAT", above_zero(float), 10.0),
    )
    if settings.model != "practice" and not settings.model.startswith("ollama:"):
        problems.append("MODEL must be practice, or ollama: and a model name, such as ollama:qwen3:8b")
    if "ollama.com" in settings.model_url and not settings.model_key:
        problems.append("OLLAMA_API_KEY is missing, and MODEL_URL is a cloud address")
    if settings.model_key and settings.model != "practice" and settings.model_url.startswith("http://"):
        problems.append("OLLAMA_API_KEY is set, but MODEL_URL starts with http://, so the key would travel unprotected. Use https://, or leave the key empty for a local model")
    if problems:
        raise SystemExit("The app cannot start:\n- " + "\n- ".join(problems))
    return settings
