from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from .database import apply_migrations, verify_database
from .exports import export_all, write_quality_reports
from .ica_import import import_ica_curated_txt
from .paths import DEFAULT_DATABASE
from .database import connect
from .queries import search_recipes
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
    import_parser = subparsers.add_parser(
        "import-ica", help="Import an ICA curated TXT export into SQLite"
    )
    import_parser.add_argument("input", help="Path to ICA curated TXT file")
    import_parser.add_argument(
        "--force", action="store_true", help="Rebuild a previously completed batch"
    )
    search_parser = subparsers.add_parser(
        "search", help="Search normalized recipe titles, ingredients and tags"
    )
    search_parser.add_argument("query", nargs="?", default="", help="Search text")
    search_parser.add_argument(
        "--status",
        choices=["SAFE", "SAFE_WITH_MODIFICATION", "AVOID", "REVIEW_REQUIRED"],
    )
    search_parser.add_argument("--protein", help="Normalized main protein")
    search_parser.add_argument("--max-minutes", type=int)
    search_parser.add_argument("--list-code", help="Ranked-list code, for example 01")
    search_parser.add_argument("--limit", type=int, default=20)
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
    elif args.command == "check":
        result = {
            "verification": verify_database(database_path),
            "quality": write_quality_reports(database_path),
        }
    elif args.command == "import-ica":
        apply_migrations(database_path)
        summary = import_ica_curated_txt(
            Path(args.input), database_path, force=args.force
        )
        result = summary.__dict__
    else:
        with connect(database_path) as connection:
            result = search_recipes(
                connection,
                args.query,
                status=args.status,
                main_protein=args.protein,
                max_minutes=args.max_minutes,
                list_code=args.list_code,
                limit=args.limit,
            )
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
