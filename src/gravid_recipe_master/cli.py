from __future__ import annotations

import argparse
import json
from pathlib import Path

from .database import apply_migrations, verify_database
from .exports import export_all, write_quality_reports
from .paths import DEFAULT_DATABASE
from .seeds import seed_all


def _path(value: str | None) -> Path:
    return Path(value).resolve() if value else DEFAULT_DATABASE


def command_init(database_path: Path) -> dict[str, object]:
    migrations = apply_migrations(database_path)
    seeds = seed_all(database_path)
    exports = export_all(database_path)
    quality = write_quality_reports(database_path)
    verification = verify_database(database_path)
    return {
        "database": str(database_path),
        "migrations_applied": migrations,
        "seeded": seeds,
        "exported": exports,
        "quality": quality,
        "verification": verification,
    }


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Gravid Recipe Master data pipeline")
    parser.add_argument("--database", help="Override SQLite database path")
    subparsers = parser.add_subparsers(dest="command", required=True)
    subparsers.add_parser("init", help="Migrate, seed, export and verify")
    subparsers.add_parser("migrate", help="Apply pending migrations")
    subparsers.add_parser("seed", help="Load idempotent seed data")
    subparsers.add_parser("export", help="Generate JSON, CSV, Markdown and TXT exports")
    subparsers.add_parser("check", help="Verify the database and refresh quality reports")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    database_path = _path(args.database)
    if args.command == "init":
        result = command_init(database_path)
    elif args.command == "migrate":
        result = {"migrations_applied": apply_migrations(database_path)}
    elif args.command == "seed":
        result = seed_all(database_path)
    elif args.command == "export":
        result = export_all(database_path)
    else:
        result = {
            "verification": verify_database(database_path),
            "quality": write_quality_reports(database_path),
        }
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

