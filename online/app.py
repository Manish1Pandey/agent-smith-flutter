"""The web app: login, limits, separate conversations, and answers that arrive piece by piece."""
import json
import logging
import queue
import re
import secrets
import threading
import time
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import Depends, FastAPI, Header, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import FileResponse, JSONResponse, StreamingResponse
from fastapi.staticfiles import StaticFiles
from langchain_core.messages import RemoveMessage
from pydantic import BaseModel, Field

from agent import build_agent
from limits import MinuteLimit
from memory import open_memory
from models import make_model
from settings import read_settings

PAGE = Path(__file__).parent / "page"
MAX_BYTES, MAX_MESSAGES = 20_000, 60
READS_PER_MINUTE, AT_ONCE_EACH = 120, 2    # for one user: opening or deleting conversations, and answers at the same moment
log = logging.getLogger("uvicorn.error")
SAFE = {
    "Content-Security-Policy": "default-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
    "X-Content-Type-Options": "nosniff", "Referrer-Policy": "no-referrer",
}


class Question(BaseModel):
    text: str = Field(min_length=1, max_length=2000)


def event(name, data):
    """One server-sent event. JSON turns a new line in the text into \\n, so it cannot break the format."""
    return f"event: {name}\ndata: {json.dumps(data)}\n\n"


def feed(pieces, heartbeat):
    """Pass on what the agent puts into the queue. After a silence, send a comment, so that the connection is not closed."""
    while True:
        try:
            piece = pieces.get(timeout=heartbeat)
        except queue.Empty:
            yield ": still working\n\n"
            continue
        if piece is None:
            return
        yield event(*piece)


def unfinished(messages):
    """The messages after the last complete answer. They are left over when a run failed or the server stopped in the middle."""
    left = []
    for message in reversed(messages):
        if message.type == "ai" and not message.tool_calls:
            break
        left.append(message)
    return [RemoveMessage(id=m.id) for m in left]


def make_app(settings, model=None, build=build_agent):
    """Build the app. Tests give their own model or their own build function."""
    parts, busy, lock = {}, set(), threading.Lock()
    minute, reads = MinuteLimit(settings.per_minute), MinuteLimit(READS_PER_MINUTE)

    @asynccontextmanager
    async def life(app):
        with open_memory(settings.database_url) as (saver, days):
            parts.update(saver=saver, days=days, agent=build(model or make_model(settings), saver))
            if not settings.database_url:
                log.warning("DATABASE_URL is empty: conversations are lost when the app stops.")
            yield

    app = FastAPI(lifespan=life, docs_url=None, redoc_url=None, openapi_url=None)

    @app.exception_handler(RequestValidationError)
    async def not_valid(request, error):
        """The usual reply repeats what was sent. This one does not: half of an emoji cannot even be sent back."""
        return JSONResponse({"detail": "A message needs 1 to 2000 letters of plain text."}, 422)

    @app.middleware("http")
    async def guard(request: Request, go_on):
        size = request.headers.get("content-length", "")
        if request.method == "POST" and not (size.isdigit() and int(size) <= MAX_BYTES):
            return JSONResponse({"detail": "The message is too large."}, 413)
        try:
            response = await go_on(request)
        except Exception as error:
            log.error("%s failed: %s", request.url.path, type(error).__name__)    # only the kind of error: its words can hold private text
            response = JSONResponse({"detail": "Something went wrong here. Please try again later."}, 503)
        response.headers.update(SAFE)
        return response

    def who(authorization: str = Header("")):
        """The user for the token, or 401. compare_digest takes equally long for every wrong token, so time gives no hint."""
        kind, _, sent = authorization.partition(" ")
        found = None
        for token, user in settings.users.items():
            if secrets.compare_digest(token.encode(), sent.strip().encode()):
                found = user
        if kind.lower() != "bearer" or found is None:
            raise HTTPException(401, "Please log in.")
        return found

    def slow_down(limit, user):
        seconds = limit.wait(user)
        if seconds:
            raise HTTPException(429, f"Too many requests. Please wait {seconds} seconds.", {"Retry-After": str(seconds)})
        return user

    def may_ask(user: str = Depends(who)):
        return slow_down(minute, user)

    def may_read(user: str = Depends(who)):
        return slow_down(reads, user)

    def place(user, chat):
        """The settings for this user's conversation. The user is always part of the thread_id."""
        if not re.fullmatch(r"[A-Za-z0-9_-]{1,50}", chat):
            raise HTTPException(422, "A conversation name has 1 to 50 letters, digits, - or _.")
        return {"configurable": {"thread_id": json.dumps([user, chat])}}

    def answer(pieces, where, user, text, old):
        """Runs in its own thread, so the answer is finished and saved even when the reader has gone away."""
        started, state, key = time.monotonic(), None, where["configurable"]["thread_id"]
        try:
            question = {"messages": [*unfinished(old), ("human", text)]}
            for kind, part in parts["agent"].stream(question, where, context={"user": user}, stream_mode=["messages", "values"]):
                if kind == "values":
                    state = part
                elif part[1].get("langgraph_node") == "model" and part[0].text:
                    pieces.put(("piece", {"text": part[0].text}))
            result, final = "done", ("done", {"answer": state["messages"][-1].text})
        except Exception as error:
            result, final = type(error).__name__ + f" {getattr(error, 'status_code', '')}", ("problem", {"text": "The assistant is not available. Please try again later."})
        with lock:
            busy.discard(key)
        known = {m.id for m in old}
        tokens = sum((m.usage_metadata or {}).get("total_tokens", 0) for m in (state or {}).get("messages", []) if m.type == "ai" and m.id not in known)
        log.info("question user=%s result=%s seconds=%.1f tokens=%s", user, result.strip(), time.monotonic() - started, tokens)
        pieces.put(final)
        pieces.put(None)

    @app.get("/health")
    def health():
        """Only says that the app runs. Hosting services ask every few seconds, so this must stay free: no model, no database."""
        return {"ok": True}

    @app.get("/me")
    def me(user: str = Depends(who)):
        return {"user": user, "model": settings.model, "memory": "postgres" if settings.database_url else "until the app stops"}

    @app.get("/chats/{chat}")
    def read(chat: str, user: str = Depends(may_read)):
        where = place(user, chat)
        with lock:
            working = where["configurable"]["thread_id"] in busy
        messages = parts["agent"].get_state(where).values.get("messages")
        if not messages and not working:
            raise HTTPException(404, "There is no such conversation.")
        said = [{"who": "you" if m.type == "human" else "assistant", "text": m.text} for m in messages or [] if m.type in ("human", "ai") and m.text]
        return {"messages": said, "working": working}

    @app.delete("/chats/{chat}")
    def delete(chat: str, user: str = Depends(may_read)):
        where = place(user, chat)
        key = where["configurable"]["thread_id"]
        with lock:
            if key in busy:
                raise HTTPException(409, "An answer is still being written in this conversation.")
            busy.add(key)    # no question may start while the conversation is being deleted
        try:
            parts["saver"].delete_thread(key)
        finally:
            with lock:
                busy.discard(key)
        return {"deleted": True}

    @app.post("/chats/{chat}")
    def ask(chat: str, question: Question, user: str = Depends(may_ask)):
        where = place(user, chat)
        key = where["configurable"]["thread_id"]
        with lock:
            if key in busy:
                raise HTTPException(409, "An answer is still being written in this conversation.")
            if sum(json.loads(k)[0] == user for k in busy) >= AT_ONCE_EACH:
                raise HTTPException(429, "Your other questions are still being answered. Please wait for one of them.", {"Retry-After": "10"})
            if len(busy) >= settings.at_once:
                raise HTTPException(503, "Many people are asking right now. Please try again soon.", {"Retry-After": "10"})
            busy.add(key)
        try:
            old = parts["agent"].get_state(where).values.get("messages", [])
            if len(old) >= MAX_MESSAGES:
                raise HTTPException(409, "This conversation is full. Please start a new one.")
            if not parts["days"].take(user, settings.per_day, settings.all_per_day):
                raise HTTPException(429, "The limit for today is reached. Please come back tomorrow.", {"Retry-After": "3600"})
            pieces = queue.Queue()
            threading.Thread(target=answer, args=(pieces, where, user, question.text, old), daemon=True).start()
        except BaseException:
            with lock:
                busy.discard(key)
            raise
        return StreamingResponse(feed(pieces, settings.heartbeat), media_type="text/event-stream", headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"})

    @app.get("/")
    def page():
        return FileResponse(PAGE / "index.html")

    app.mount("/page", StaticFiles(directory=PAGE))
    return app


def create():
    """Used by: uvicorn app:create --factory"""
    return make_app(read_settings())
