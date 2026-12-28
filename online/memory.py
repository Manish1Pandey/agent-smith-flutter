"""Opens the place where conversations are kept: Postgres when there is an address, or this program's memory."""
from contextlib import contextmanager

from langgraph.checkpoint.memory import InMemorySaver

from limits import DaysInMemory, DaysInPostgres


@contextmanager
def open_memory(database_url):
    """Give the checkpointer and the day counter. The connections are closed at the end, even after an error."""
    if not database_url:
        yield InMemorySaver(), DaysInMemory()
        return
    from langgraph.checkpoint.postgres import PostgresSaver
    from psycopg_pool import ConnectionPool

    # A pool keeps a few open connections and lends them out. check looks whether one still works before lending it:
    # a hosted database closes connections that nobody used for a while.
    # prepare_threshold None: some hosted databases share connections in a way that does not suit prepared statements.
    with ConnectionPool(
        database_url, min_size=1, max_size=5, timeout=20, check=ConnectionPool.check_connection, open=False,
        kwargs={"autocommit": True, "prepare_threshold": None},
    ) as pool:
        pool.wait(timeout=60)
        saver = PostgresSaver(pool)
        saver.setup()    # makes the tables. It changes nothing when they are there already
        yield saver, DaysInPostgres(pool)
