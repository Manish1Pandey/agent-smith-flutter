"""Two limits. One per minute against haste and faults, one per day against a large bill."""
import datetime
import threading
import time
from collections import deque


class MinuteLimit:
    """Counts in the memory of this program. A restart empties it, and that is fine for one minute."""

    def __init__(self, limit, now=time.monotonic):
        self.limit, self.now = limit, now
        self.times, self.lock = {}, threading.Lock()

    def wait(self, user):
        """Count one request. Gives 0 when it may go on, or the seconds to wait."""
        with self.lock:
            now, times = self.now(), self.times.setdefault(user, deque())
            while times and now - times[0] >= 60:
                times.popleft()
            if len(times) >= self.limit:
                return int(60 - (now - times[0])) + 1
            times.append(now)
            return 0


def today():
    return datetime.datetime.now(datetime.UTC).date()


class DaysInMemory:
    """For trying things out. A restart forgets the count."""

    def __init__(self):
        self.counts, self.lock = {}, threading.Lock()

    def take(self, user, per_day, all_per_day):
        """Count one question, or give False when a limit is reached."""
        with self.lock:
            mine, everyone = (today(), "user:" + user), (today(), "everyone")
            if self.counts.get(mine, 0) >= per_day or self.counts.get(everyone, 0) >= all_per_day:
                return False
            for key in (mine, everyone):
                self.counts[key] = self.counts.get(key, 0) + 1
            return True


class DaysInPostgres:
    """The count survives a restart, and several copies of the app share it."""

    def __init__(self, pool):
        self.pool = pool
        with pool.connection() as db:
            db.execute("CREATE TABLE IF NOT EXISTS questions (day date, who text, asked integer NOT NULL, PRIMARY KEY (day, who))")

    def take(self, user, per_day, all_per_day):
        from psycopg import Rollback

        # Adding and checking happen in one statement, so two requests at the same moment cannot both take the last place.
        add = """INSERT INTO questions VALUES (%s, %s, 1) ON CONFLICT (day, who)
                 DO UPDATE SET asked = questions.asked + 1 WHERE questions.asked < %s RETURNING asked"""
        day = today()
        with self.pool.connection() as db, db.transaction() as both:
            for who, limit in (("everyone", all_per_day), ("user:" + user, per_day)):
                if db.execute(add, (day, who, limit)).fetchone() is None:
                    raise Rollback(both)    # neither count changes, and the with block ends quietly
            return True
        return False
