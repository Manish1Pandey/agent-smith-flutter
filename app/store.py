"""Progress and review dates, kept in one SQLite file."""
import secrets
import sqlite3
from contextlib import closing
from datetime import date, timedelta
from pathlib import Path

GAPS = [1, 3, 7, 21]


class Store:
    def __init__(self, path: Path | str):
        self.path = str(path)
        Path(path).parent.mkdir(parents=True, exist_ok=True)
        with closing(self._open()) as db, db:
            db.execute("BEGIN IMMEDIATE")  # an older file is changed completely or not at all
            tables = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            db.execute("CREATE TABLE IF NOT EXISTS progress(lesson TEXT PRIMARY KEY, attempts INT NOT NULL DEFAULT 0, passed INT NOT NULL DEFAULT 0, code TEXT, passed_code TEXT)")
            if "passed_code" not in [c[1] for c in db.execute("PRAGMA table_info(progress)")]:  # an older file
                db.execute("ALTER TABLE progress ADD COLUMN passed_code TEXT")
                db.execute("UPDATE progress SET passed_code=code WHERE passed")
            db.execute("CREATE TABLE IF NOT EXISTS real(lesson TEXT PRIMARY KEY, best INT NOT NULL, code TEXT, hidden INT)")
            if "hidden" not in [c[1] for c in db.execute("PRAGMA table_info(real)")]:
                db.execute("ALTER TABLE real ADD COLUMN hidden INT")  # a file from before the hidden cases
            db.execute("CREATE TABLE IF NOT EXISTS review(lesson TEXT, question INT, step INT NOT NULL, due TEXT, PRIMARY KEY(lesson, question))")
            if "progress" in tables and "sitting" not in tables:  # from the time when Mastery was Stage 5, with the names that other lessons have now
                for table in ("progress", "real", "review"):
                    db.execute(f"UPDATE {table} SET lesson='s7-' || substr(lesson, 4) WHERE lesson BETWEEN 's5-01' AND 's5-06'")
                db.execute("INSERT OR IGNORE INTO progress(lesson) SELECT lesson FROM review WHERE lesson LIKE 's7-%'")  # begun, so it stays open
            db.execute("CREATE TABLE IF NOT EXISTS sitting(kind TEXT PRIMARY KEY, started TEXT NOT NULL, finished TEXT, lessons INT NOT NULL)")
            db.execute("CREATE TABLE IF NOT EXISTS sat(kind TEXT, skill TEXT, passed INT NOT NULL, skipped INT NOT NULL, sure INT, seconds INT NOT NULL, code TEXT, PRIMARY KEY(kind, skill))")
            self.book = db.execute("PRAGMA user_version").fetchone()[0]
            if not self.book:  # a new file: its number tells the page that unsaved code from an older one is not wanted
                self.book = secrets.randbelow(2**31 - 1) + 1
                db.execute(f"PRAGMA user_version={self.book}")

    def _open(self):
        return sqlite3.connect(self.path)

    def record(self, lesson: str, passed: bool, code: str):
        """The newest code is kept, and apart from it the newest code that passed."""
        with closing(self._open()) as db, db:
            db.execute(
                "INSERT INTO progress(lesson, attempts, passed, code, passed_code) VALUES(?,1,?,?,?) ON CONFLICT(lesson) DO UPDATE SET "
                "attempts=attempts+1, passed=MAX(passed, excluded.passed), code=excluded.code, passed_code=IFNULL(excluded.passed_code, passed_code)",
                (lesson, int(passed), code, code if passed else None),
            )

    def progress(self) -> dict[str, dict]:
        with closing(self._open()) as db:
            rows = db.execute("SELECT lesson, attempts, passed, code, passed_code FROM progress").fetchall()
        return {r[0]: {"attempts": r[1], "passed": bool(r[2]), "code": r[3], "passed_code": r[4]} for r in rows}

    def record_real(self, lesson: str, good: int, hidden: int | None, code: str):
        """hidden is None when the hidden cases did not run."""
        with closing(self._open()) as db, db:
            db.execute("INSERT INTO real(lesson, best, hidden, code) VALUES(?,?,?,?) ON CONFLICT(lesson) DO UPDATE SET best=MAX(best, excluded.best), "
                       "hidden=NULLIF(MAX(IFNULL(hidden, -1), IFNULL(excluded.hidden, -1)), -1), code=excluded.code", (lesson, good, hidden, code))

    def real(self) -> dict[str, dict]:
        """The best score with the live model, for each lesson where it was tried."""
        with closing(self._open()) as db:
            return {r[0]: {"best": r[1], "hidden": r[2], "code": r[3]} for r in db.execute("SELECT lesson, best, hidden, code FROM real")}

    def answer(self, lesson: str, question: int, remembered: bool, today: date | None = None):
        """A missed idea starts the 1, 3, 7, 21 day cycle; each success moves it on."""
        today = today or date.today()
        with closing(self._open()) as db, db:
            row = db.execute("SELECT step, due FROM review WHERE lesson=? AND question=?", (lesson, question)).fetchone()
            if remembered and (row is None or row[1] > today.isoformat()):
                return  # nothing to repeat, or not yet its day
            step = 0 if not remembered else row[0] + 1
            if step >= len(GAPS):
                db.execute("DELETE FROM review WHERE lesson=? AND question=?", (lesson, question))
                return
            due = (today + timedelta(days=GAPS[step])).isoformat()
            db.execute("INSERT OR REPLACE INTO review VALUES(?,?,?,?)", (lesson, question, step, due))

    def waiting(self) -> list[tuple[str, int, int, str]]:
        """Every saved question with its place in the 1, 3, 7, 21 day cycle, soonest first."""
        with closing(self._open()) as db:
            return db.execute("SELECT lesson, question, step, due FROM review ORDER BY due, lesson, question").fetchall()

    def due(self, today: date | None = None) -> list[tuple[str, int]]:
        with closing(self._open()) as db:
            return db.execute("SELECT lesson, question FROM review WHERE due<=? ORDER BY due", ((today or date.today()).isoformat(),)).fetchall()

    def sittings(self) -> dict[str, dict]:
        """The skill checks that were started, by kind."""
        with closing(self._open()) as db:
            return {r[0]: {"started": r[1], "finished": r[2], "lessons": r[3]} for r in db.execute("SELECT kind, started, finished, lessons FROM sitting")}

    def sit(self, kind: str, now: str, lessons: int):
        with closing(self._open()) as db, db:
            db.execute("INSERT OR IGNORE INTO sitting(kind, started, lessons) VALUES(?,?,?)", (kind, now, lessons))

    def rise(self, kind: str, now: str):
        with closing(self._open()) as db, db:
            db.execute("UPDATE sitting SET finished=? WHERE kind=? AND finished IS NULL", (now, kind))

    def hand_in(self, kind: str, skill: str, passed: bool, skipped: bool, sure: int | None, seconds: int, code: str) -> bool:
        """The first answer counts. False when there was one already."""
        with closing(self._open()) as db, db:
            return db.execute("INSERT OR IGNORE INTO sat VALUES(?,?,?,?,?,?,?)", (kind, skill, int(passed), int(skipped), sure, seconds, code)).rowcount == 1

    def handed_in(self) -> list[dict]:
        with closing(self._open()) as db:
            return [dict(zip(("kind", "skill", "passed", "skipped", "sure", "seconds"), r)) for r in db.execute("SELECT kind, skill, passed, skipped, sure, seconds FROM sat")]
