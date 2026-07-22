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
                    "004_ica_recipe_details.sql",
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

    def test_known_legacy_ica_migration_checksum_is_reconciled(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            database_path = Path(directory) / "test.sqlite"
            apply_migrations(database_path)
            legacy = "0e35a3b5da3df730c62eaa064bae0b3b36e8b911635a66cd0ecb0803e00d98ee"
            with connect(database_path) as connection:
                connection.execute(
                    "UPDATE schema_migrations SET checksum = ? WHERE version = '003'",
                    (legacy,),
                )
                connection.commit()
            self.assertEqual([], apply_migrations(database_path))
            with connect(database_path) as connection:
                recorded = connection.execute(
                    "SELECT checksum FROM schema_migrations WHERE version = '003'"
                ).fetchone()[0]
            self.assertNotEqual(legacy, recorded)


if __name__ == "__main__":
    unittest.main()
