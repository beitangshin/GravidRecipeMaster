from __future__ import annotations

import sqlite3
import tempfile
import unittest
from pathlib import Path

from gravid_recipe_master.database import apply_migrations, connect, verify_database
from gravid_recipe_master.seeds import seed_all


class MigrationTests(unittest.TestCase):
    def test_migrations_and_seeds_are_idempotent(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            database_path = Path(directory) / "test.sqlite"
            self.assertEqual(
                [
                    "001_initial_schema.sql",
                    "002_household_recipe_fields.sql",
                    "003_ica_curated_import.sql",
                ],
                apply_migrations(database_path),
            )
            self.assertEqual([], apply_migrations(database_path))
            first = seed_all(database_path)
            second = seed_all(database_path)
            self.assertEqual(first, second)
            self.assertGreaterEqual(first["ingredients"], 100)
            self.assertEqual(27, first["household_recipes"])
            result = verify_database(database_path)
            self.assertEqual("ok", result["integrity"])
            self.assertEqual(0, result["foreign_key_errors"])

    def test_foreign_keys_are_enabled(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            database_path = Path(directory) / "test.sqlite"
            apply_migrations(database_path)
            with connect(database_path) as connection:
                with self.assertRaises(sqlite3.IntegrityError):
                    connection.execute(
                        "INSERT INTO recipe_steps(recipe_id, position, instruction) VALUES (?, ?, ?)",
                        (999, 1, "Impossible"),
                    )


if __name__ == "__main__":
    unittest.main()
