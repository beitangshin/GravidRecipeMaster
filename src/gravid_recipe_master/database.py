from __future__ import annotations

import hashlib
import re
import sqlite3
from pathlib import Path

from .paths import DEFAULT_DATABASE, MIGRATION_DIR, ensure_runtime_directories

MIGRATION_PATTERN = re.compile(r"^(\d{3})_[a-z0-9_]+\.sql$")
LEGACY_MIGRATION_CHECKSUMS: dict[str, set[str]] = {
    # The first full ICA database was built from the pre-commit 003 draft.
    # Its schema matches the committed migration, but its recorded source hash differs.
    "003": {"0e35a3b5da3df730c62eaa064bae0b3b36e8b911635a66cd0ecb0803e00d98ee"},
}


class ClosingConnection(sqlite3.Connection):
    """sqlite3 context manager that also releases the file handle on Windows."""

    def __exit__(self, exc_type: object, exc_value: object, traceback: object) -> bool:
        try:
            return bool(super().__exit__(exc_type, exc_value, traceback))
        finally:
            self.close()


def connect(path: Path = DEFAULT_DATABASE) -> sqlite3.Connection:
    path.parent.mkdir(parents=True, exist_ok=True)
    connection = sqlite3.connect(path, factory=ClosingConnection)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")
    connection.execute("PRAGMA journal_mode = WAL")
    return connection


def apply_migrations(
    path: Path = DEFAULT_DATABASE, migration_dir: Path = MIGRATION_DIR
) -> list[str]:
    """Apply ordered, idempotent SQL migrations and return applied filenames."""
    ensure_runtime_directories()
    applied: list[str] = []
    with connect(path) as connection:
        connection.execute(
            """
            CREATE TABLE IF NOT EXISTS schema_migrations (
                version TEXT PRIMARY KEY,
                filename TEXT NOT NULL UNIQUE,
                checksum TEXT NOT NULL,
                applied_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            )
            """
        )
        known = {
            row["version"]: (row["filename"], row["checksum"])
            for row in connection.execute(
                "SELECT version, filename, checksum FROM schema_migrations"
            )
        }
        for migration in sorted(migration_dir.glob("*.sql")):
            match = MIGRATION_PATTERN.match(migration.name)
            if not match:
                continue
            version = match.group(1)
            sql = migration.read_text(encoding="utf-8")
            checksum = hashlib.sha256(sql.encode("utf-8")).hexdigest()
            if version in known:
                filename, recorded_checksum = known[version]
                if filename != migration.name or recorded_checksum != checksum:
                    if (
                        filename == migration.name
                        and recorded_checksum in LEGACY_MIGRATION_CHECKSUMS.get(version, set())
                    ):
                        connection.execute(
                            "UPDATE schema_migrations SET checksum = ? WHERE version = ?",
                            (checksum, version),
                        )
                        connection.commit()
                        continue
                    raise RuntimeError(
                        f"Applied migration {version} was modified: {migration.name}"
                    )
                continue
            connection.executescript(sql)
            connection.execute(
                """
                INSERT INTO schema_migrations(version, filename, checksum)
                VALUES (?, ?, ?)
                """,
                (version, migration.name, checksum),
            )
            connection.commit()
            applied.append(migration.name)
    return applied


def verify_database(path: Path = DEFAULT_DATABASE) -> dict[str, object]:
    with connect(path) as connection:
        integrity = connection.execute("PRAGMA integrity_check").fetchone()[0]
        foreign_key_errors = connection.execute("PRAGMA foreign_key_check").fetchall()
        migration_count = connection.execute(
            "SELECT COUNT(*) FROM schema_migrations"
        ).fetchone()[0]
    return {
        "integrity": integrity,
        "foreign_key_errors": len(foreign_key_errors),
        "migration_count": migration_count,
    }
