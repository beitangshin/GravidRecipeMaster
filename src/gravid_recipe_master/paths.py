from __future__ import annotations

from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[2]
DATA_DIR = PROJECT_ROOT / "data"
EXPORT_DIR = PROJECT_ROOT / "exports"
REPORT_DIR = PROJECT_ROOT / "reports"
MIGRATION_DIR = PROJECT_ROOT / "migrations"
SEED_DIR = DATA_DIR / "seeds"
DEFAULT_DATABASE = DATA_DIR / "pregnancy_recipe_database.sqlite"


def ensure_runtime_directories() -> None:
    for directory in (DATA_DIR, EXPORT_DIR, REPORT_DIR):
        directory.mkdir(parents=True, exist_ok=True)

