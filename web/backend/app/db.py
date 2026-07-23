import sqlite3
from contextlib import contextmanager
from pathlib import Path

from . import config


def _connect(path: str, read_only: bool) -> sqlite3.Connection:
    if read_only:
        conn = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    else:
        Path(path).parent.mkdir(parents=True, exist_ok=True)
        conn = sqlite3.connect(path)
    conn.row_factory = sqlite3.Row
    return conn


@contextmanager
def recipe_db():
    conn = _connect(config.RECIPE_DB_PATH, read_only=True)
    try:
        yield conn
    finally:
        conn.close()


@contextmanager
def guideline_db():
    conn = _connect(config.GUIDELINE_DB_PATH, read_only=True)
    try:
        yield conn
    finally:
        conn.close()


@contextmanager
def planner_db():
    conn = _connect(config.PLANNER_DB_PATH, read_only=False)
    try:
        conn.execute("PRAGMA foreign_keys = ON")
        yield conn
        conn.commit()
    finally:
        conn.close()


def rows_to_dicts(rows) -> list[dict]:
    return [dict(row) for row in rows]
