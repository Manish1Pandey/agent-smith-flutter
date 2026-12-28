"""The local course server. It runs code, so it only answers its own page."""
from datetime import date, datetime
from hashlib import sha256
from pathlib import Path
from threading import Lock
from typing import Annotated, Literal

from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, BeforeValidator, Field
from starlette.middleware.trustedhost import TrustedHostMiddleware

from app import lessons as lesson_files
from app import model, proof, runner, tutor, videos
from app.store import Store

ROOT = Path(__file__).resolve().parent.parent
SAFE = {"Content-Security-Policy": "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; script-src 'self' 'wasm-unsafe-eval'; frame-src https://www.youtube-nocookie.com; frame-ancestors 'none'",
        "Referrer-Policy": "strict-origin-when-cross-origin", "X-Content-Type-Options": "nosniff", "Cache-Control": "no-cache"}
STAGES = ["Python from zero", "How language models work", "LangChain", "LangGraph", "Real-world practice", "Search, models and tools", "Put it online", "Mastery", "Build and train your own model", "What teams add"]

TRAINING = Lock()


class PageFiles(StaticFiles):
    """The page's own files. The browser asks each time, so an update shows at once."""

    def file_response(self, *args, **kwargs):
        response = super().file_response(*args, **kwargs)
        response.headers.update(SAFE)
        return response


# Half an emoji cannot be saved or sent back, so it becomes a question mark.
Text = Annotated[str, BeforeValidator(lambda x: x.encode("utf-8", "replace").decode() if isinstance(x, str) else x)]


class Code(BaseModel):
    code: Text = Field(max_length=100_000)


class Ready(Code):
    step: Literal["read", "guess", "run", "break", "build", "real", "remember"] = "build"


class Answer(BaseModel):
    lesson: str
    question: int
    remembered: bool


class Said(BaseModel):
    who: Literal["human", "ai"]
    text: Text = Field(max_length=6000)


class Question(BaseModel):
    text: Text = Field(min_length=1, max_length=1500)
    step: Literal["read", "guess", "run", "break", "build", "real", "remember"]
    code: Text = Field("", max_length=20_000)
    before: list[Said] = Field([], max_length=40)
    rest: bool = False  # the page has shown what is certain, and now wants the whole answer


class HandIn(BaseModel):
    skill: str
    code: Text = Field("", max_length=20_000)
    sure: Literal[1, 2, 3] | None = None
    skipped: bool = False
    seconds: int = Field(ge=0, le=86_400)


def own_page(x_agentmaster: str | None = Header(None)):
    # Another website cannot send this header without a permission this server never gives.
    if x_agentmaster != "1":
        raise HTTPException(403, "Only the AgentMaster page can do this.")


def create_app(store: Store | None = None, lessons: list[dict] | None = None) -> FastAPI:
    store = store or Store(ROOT / "data" / "progress.db")
    lessons = lessons if lessons is not None else lesson_files.load()
    by_id = {x["id"]: x for x in lessons}
    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    app.add_middleware(TrustedHostMiddleware, allowed_hosts=["127.0.0.1", "localhost"])
    guard = [Depends(own_page)]

    shown = videos.load()

    def is_open(lesson, progress):
        if lesson.get("gate") or lesson["stage"] == 0 or lesson["id"] in progress:  # what was begun stays open when the stages change
            return True
        gates = [x["id"] for x in lessons if x.get("gate") and x["stage"] == lesson["stage"] - 1]
        return all(progress.get(g, {}).get("passed") for g in gates)

    def find(lesson_id):
        lesson = by_id.get(lesson_id)
        if lesson is None:
            raise HTTPException(404, "No such lesson.")
        if not is_open(lesson, store.progress()):
            raise HTTPException(403, "Pass the previous stage's project first.")
        return lesson

    def find_real(lesson_id):
        lesson = find(lesson_id)
        if "real" not in lesson:
            raise HTTPException(404, "This lesson has no practice with the real model.")
        if not store.progress().get(lesson_id, {}).get("passed"):
            raise HTTPException(403, "Pass Build first. Then the real model gets your code.")
        return lesson["real"]

    def real_state(lesson, tried):
        """None for a lesson without real practice."""
        if "real" not in lesson:
            return None
        real, mine = lesson["real"], tried.get(lesson["id"], {})
        hidden = mine.get("hidden")
        return {"goal": real["goal"], "cases": real["cases"], "best": mine.get("best"), "hidden": hidden, "hidden_goal": real["hidden_goal"],
                "hidden_cases": real["hidden_cases"], "done": hidden is not None and hidden >= real["hidden_goal"]}

    @app.get("/")
    def page():
        return FileResponse(ROOT / "web" / "index.html", headers={**SAFE, "X-Folder": sha256(str(ROOT).encode()).hexdigest()[:16]})  # the setup knows by it that this folder's course runs

    @app.get("/api/lessons", dependencies=guard)
    def listing():
        progress, tried = store.progress(), store.real()
        return {"stages": STAGES, "book": store.book, "lessons": [
            {"id": x["id"], "stage": x["stage"], "title": x["title"], "gate": bool(x.get("gate")),
             "open": is_open(x, progress), "passed": progress.get(x["id"], {}).get("passed", False), "real": real_state(x, tried)} for x in lessons]}

    @app.get("/api/lessons/{lesson_id}", dependencies=guard)
    def one(lesson_id: str):
        lesson = find(lesson_id)
        mine = store.progress().get(lesson_id, {"attempts": 0, "passed": False, "code": None, "passed_code": None})
        hidden = {"solution", "tests", "hints"}
        return {**lesson, "exercise": {k: v for k, v in lesson["exercise"].items() if k not in hidden}, "mine": mine, "real": real_state(lesson, store.real()),
                "videos": shown["lesson"].get(lesson_id), "videos_checked": shown["checked"]}

    @app.get("/api/lessons/{lesson_id}/hints/{number}", dependencies=guard)
    def hint(lesson_id: str, number: int):
        no_help_now()
        hints = find(lesson_id)["exercise"]["hints"]
        if not 1 <= number <= len(hints):
            raise HTTPException(404, "No such hint.")
        return {"hint": hints[number - 1]}

    @app.get("/api/lessons/{lesson_id}/solution", dependencies=guard)
    def solution(lesson_id: str):
        no_help_now()
        lesson = find(lesson_id)
        if not store.progress().get(lesson_id, {}).get("attempts"):
            raise HTTPException(403, "Try the exercise once first. A wrong try still helps you learn.")
        return {"solution": lesson["exercise"]["solution"]}

    @app.post("/api/lessons/{lesson_id}/run", dependencies=guard)
    def run(lesson_id: str, body: Code):
        lesson = find(lesson_id)
        if lesson.get("models") and (problem := model.trouble(lesson["models"])):
            raise HTTPException(503, problem)
        if problem := model.missing_files(lesson.get("files", [])):
            raise HTTPException(503, problem)
        tutor.pause()
        if lesson["needs"] == "training":
            if not TRAINING.acquire(blocking=False):  # two trainings at once could fill the memory
                raise HTTPException(429, "Another training is still running. Wait until it ends, and try again.")
            try:
                return runner.run(body.code, timeout=300, limits=runner.HEAVY)
            finally:
                TRAINING.release()
        return runner.run(body.code, timeout=120 if lesson["needs"] == "model" else 20)

    @app.post("/api/lessons/{lesson_id}/check", dependencies=guard)
    def check(lesson_id: str, body: Code):
        lesson = find(lesson_id)
        tutor.pause()
        result = runner.run(body.code, tests=lesson["exercise"]["tests"], timeout=120 if lesson["needs"] == "model" else 20)
        store.record(lesson_id, bool(result["passed"]), body.code)
        if not result["passed"] and not tutor.BUSY.locked() and tutor.is_try(lesson, body.code) and not store.progress()[lesson_id]["passed"]:
            tutor.prepare(lesson, body.code, awake=True)
        return result

    @app.get("/api/lessons/{lesson_id}/real", dependencies=guard)
    def real(lesson_id: str):
        practice, own = find_real(lesson_id), store.progress()[lesson_id]["passed_code"]
        return {"task": practice["task"], "starter": practice.get("starter") or own, "own": own, "code": store.real().get(lesson_id, {}).get("code")}

    @app.post("/api/lessons/{lesson_id}/real", dependencies=guard)
    def try_real(lesson_id: str, body: Code):
        practice = find_real(lesson_id)
        if problem := model.trouble([model.MODEL, *practice.get("models", [])]):
            raise HTTPException(503, problem)
        tutor.pause()
        result = runner.run(body.code, real=practice, timeout=240)
        cases = [{k: v for k, v in c.items() if k not in ("hidden", "about")} for c in result.get("cases", []) if not c["hidden"]]
        secret = [c for c in result.get("cases", []) if c["hidden"]]
        good, hidden = sum(c["good"] for c in cases), None
        if secret:  # the page never gets these questions or answers, only what the missed ones were about
            hidden = {"good": sum(c["good"] for c in secret), "cases": len(secret), "goal": practice["hidden_goal"], "about": [c["about"] for c in secret if not c["good"]]}
        store.record_real(lesson_id, good, hidden and hidden["good"], body.code)
        reached = hidden is not None and hidden["good"] >= hidden["goal"]
        if "cases" in result:
            result["cases"] = cases
        return {**result, "good": good, "goal": practice["goal"], "hidden": hidden, "reached": reached, "why": practice["why"] if reached else None}

    @app.get("/api/lessons/{lesson_id}/real/solution", dependencies=guard)
    def real_solution(lesson_id: str):
        no_help_now()
        practice = find_real(lesson_id)
        if lesson_id not in store.real():
            raise HTTPException(403, "Try it with the real model once first.")
        return {"solution": practice["solution"], "why": practice["why"]}

    @app.post("/api/lessons/{lesson_id}/tutor/ready", dependencies=guard)
    def get_ready(lesson_id: str, body: Ready):
        """The learner opened the tutor or began to type: study the code now, so that the answer comes sooner. Without code to study, only the model is loaded."""
        no_help_now()
        lesson = find(lesson_id)
        if tutor.BUSY.locked() or model.trouble():
            return {"begun": False}
        begin = body.step == "build" and tutor.is_try(lesson, body.code) and not store.progress().get(lesson_id, {}).get("passed")
        if begin:
            tutor.prepare(lesson, body.code)
        elif not model.awake():
            tutor.read(tutor.RULES)
        return {"begun": bool(begin)}

    @app.post("/api/lessons/{lesson_id}/tutor", dependencies=guard)
    def ask_tutor(lesson_id: str, body: Question):
        no_help_now()
        lesson = find(lesson_id)
        if problem := model.trouble():
            raise HTTPException(503, problem)
        if not tutor.BUSY.acquire(blocking=False):
            raise HTTPException(429, "The tutor is still answering another question. Try again in a few seconds.")
        try:
            mine = store.progress().get(lesson_id, {})
            return tutor.ask(lesson, body.step, body.code, body.text, [(m.who, m.text) for m in body.before], mine.get("attempts", 0), mine.get("passed", False), part="rest" if body.rest else "first")
        except Exception as exc:
            raise HTTPException(503, "The tutor could not answer. Ollama may still be loading the model. Try again in a minute.") from exc
        finally:
            tutor.BUSY.release()

    @app.get("/api/models", dependencies=guard)
    def models():
        return model.jobs()

    tasks = proof.load()

    def open_check() -> str | None:
        return next((kind for kind, s in store.sittings().items() if not s["finished"]), None)

    def no_help_now():
        if open_check():
            raise HTTPException(403, "A skill check is open, so there is no help from the course until you finish it.")

    @app.get("/api/proof", dependencies=guard)
    def proof_page():
        sittings, answers = store.sittings(), store.handed_in()
        passed = {k for k, v in store.progress().items() if v["passed"]}
        now = open_check()
        done = {a["skill"] for a in answers if a["kind"] == now}
        return {
            "checks": [{"kind": kind, "closed": proof.closed(kind, sittings, passed, date.today()), "open": kind == now, "finished": (sittings.get(kind) or {}).get("finished"),
                        "late": kind == "before" and (sittings[kind]["lessons"] if kind in sittings else len(passed)),
                        # what was right is told only at the end, because the tasks come back later
                        "skills": [{"name": t["name"], "passed": any(a["kind"] == kind and a["skill"] == t["id"] and a["passed"] for a in answers), "lessons": t["lessons"]} for t in tasks]
                        if kind in sittings and sittings[kind]["finished"] else []} for kind in proof.KINDS],
            "tasks": [{"id": t["id"], "name": t["name"], "done": t["id"] in done, **{k: t[proof.form(now, store.book, sittings)][k] for k in ("task", "starter")}} for t in tasks] if now else []}

    @app.post("/api/proof/start/{kind}", dependencies=guard)
    def start_check(kind: Literal["before", "after", "later"]):
        tutor.pause()
        passed = {k for k, v in store.progress().items() if v["passed"]}
        if why := proof.closed(kind, store.sittings(), passed, date.today()):
            raise HTTPException(403, why)
        store.sit(kind, datetime.now().isoformat(timespec="seconds"), len(passed))
        return {"open": kind}

    @app.post("/api/proof/run", dependencies=guard)
    def run_in_check(body: Code):
        tutor.pause()
        return runner.run(body.code)

    @app.post("/api/proof/answer", dependencies=guard)
    def hand_in(body: HandIn):
        tutor.pause()
        kind, task = open_check(), next((t for t in tasks if t["id"] == body.skill), None)
        if not kind or not task:
            raise HTTPException(404, "No skill check is open, or this task does not exist.")
        good = not body.skipped and runner.run(body.code, tests=task[proof.form(kind, store.book, store.sittings())]["tests"])["passed"]
        if not store.hand_in(kind, body.skill, good, body.skipped, body.sure, body.seconds, body.code):
            raise HTTPException(409, "You handed in this task already. The first answer counts.")
        return {"taken": True}

    @app.post("/api/proof/finish", dependencies=guard)
    def finish_check():
        if not (kind := open_check()):
            raise HTTPException(404, "No skill check is open.")
        store.rise(kind, datetime.now().isoformat(timespec="seconds"))
        return {"finished": kind}

    @app.get("/api/proof/report", dependencies=guard)
    def proof_report():
        return proof.report(tasks, store.sittings(), store.handed_in(), store.book, sum(v["passed"] for v in store.progress().values()))

    @app.get("/api/reviews", dependencies=guard)
    def reviews():
        return [{"lesson": i, "question": n, "title": by_id[i]["title"], **by_id[i]["recall"][n]}
                for i, n in store.due() if i in by_id and n < len(by_id[i]["recall"])]

    @app.get("/api/reviews/plan", dependencies=guard)
    def plan():
        today = date.today()
        return [{"title": by_id[i]["title"], "step": step, "days": (date.fromisoformat(due) - today).days}
                for i, n, step, due in store.waiting() if i in by_id and n < len(by_id[i]["recall"])]

    @app.post("/api/reviews", dependencies=guard)
    def answer(body: Answer):
        lesson = find(body.lesson)
        if not 0 <= body.question < len(lesson["recall"]):
            raise HTTPException(404, "No such question.")
        store.answer(body.lesson, body.question, body.remembered)
        return {"ok": True}

    app.mount("/", PageFiles(directory=ROOT / "web"))
    return app
