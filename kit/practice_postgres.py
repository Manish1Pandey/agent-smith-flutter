"""A stand-in for a Postgres server, so that a lesson needs no database. It is not a database: everything is gone when the program ends.
Like the real one, it keeps data outside the pool, and it refuses the same mistakes with the same kinds of error."""
from langgraph.checkpoint.memory import InMemorySaver

SERVERS = {}      # address -> what that server keeps
POOLS = []        # every pool that was made, so that checks can look at them


class PracticePool:
    """Takes the place of psycopg_pool.ConnectionPool."""

    def __init__(self, conninfo="", *, kwargs=None, min_size=4, max_size=None, **more):
        self.conninfo, self.kwargs, self.closed = conninfo, kwargs or {}, False
        POOLS.append(self)

    def __enter__(self):
        return self

    def __exit__(self, *problem):
        self.close()

    def open(self, *args, **more):
        self.closed = False

    def close(self, *args, **more):
        self.closed = True

    def wait(self, *args, **more):
        pass


class PracticePostgresSaver(InMemorySaver):
    """Takes the place of langgraph.checkpoint.postgres.PostgresSaver."""

    def __init__(self, conn, **more):
        super().__init__(**more)
        self.conn = conn
        server = SERVERS.setdefault(conn.conninfo, {"tables": False, "kept": (self.storage, self.writes, self.blobs)})
        self.server = server
        self.storage, self.writes, self.blobs = server["kept"]

    def _look(self):
        from psycopg import errors
        from psycopg_pool import PoolClosed
        if self.conn.closed:
            raise PoolClosed("the pool 'practice' is already closed")
        if not self.server["tables"]:
            raise errors.UndefinedTable('relation "checkpoints" does not exist')

    def setup(self):
        from psycopg import errors
        from psycopg_pool import PoolClosed
        if self.conn.closed:
            raise PoolClosed("the pool 'practice' is already closed")
        if self.conn.kwargs.get("autocommit") is not True:
            raise errors.ActiveSqlTransaction("CREATE INDEX CONCURRENTLY cannot run inside a transaction block")
        self.server["tables"] = True

    def get_tuple(self, *args, **more):
        self._look()
        return super().get_tuple(*args, **more)

    def put(self, *args, **more):
        self._look()
        return super().put(*args, **more)

    def put_writes(self, *args, **more):
        self._look()
        return super().put_writes(*args, **more)
