from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from gravid_recipe_master.database import apply_migrations, connect
from gravid_recipe_master.ica_detail_crawl import (
    FetchResult,
    _create_job,
    _persist_result,
    parse_recipe_page,
)
from gravid_recipe_master.ica_import import import_ica_curated_txt
from gravid_recipe_master.seeds import seed_all
from tests.test_ica_import import SAMPLE


PAGE = """<!doctype html><html><head>
<script type="application/ld+json" id="recipeSchemaId">
{"@context":"https://schema.org/","@type":"Recipe","name":"Testgryta med nötfärs",
"url":"https://www.ica.se/recept/testgryta-100/","description":"En komplett gryta.",
"recipeYield":"4 portioner","prepTime":"PT10M","cookTime":"PT20M","totalTime":"PT30M",
"image":"https://assets.example/recipe.jpg","datePublished":"2025-01-01","dateModified":"2026-01-02",
"recipeIngredient":["500 g nötfärs","2 dl laktosfri mjölk","salt"],
"recipeInstructions":[{"@type":"HowToSection","itemListElement":[
{"@type":"HowToStep","text":"Bryn nötfärsen ordentligt."},
{"@type":"HowToStep","text":"Tillsätt mjölken och sjud i 20 minuter."}]}]}
</script></head><body></body></html>"""


class RecipePageTests(unittest.TestCase):
    def test_parses_complete_recipe_json_ld(self) -> None:
        detail = parse_recipe_page(PAGE, "https://www.ica.se/recept/testgryta-100/")
        self.assertEqual("Testgryta med nötfärs", detail.title)
        self.assertEqual(4.0, detail.servings)
        self.assertEqual(10, detail.prep_minutes)
        self.assertEqual(20, detail.cook_minutes)
        self.assertEqual(30, detail.total_minutes)
        self.assertEqual(3, len(detail.ingredients))
        self.assertEqual(2, len(detail.steps))

    def test_persists_servings_and_steps_without_losing_ingredients(self) -> None:
        detail = parse_recipe_page(PAGE, "https://www.ica.se/recept/testgryta-100/")
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            database = root / "test.sqlite"
            source = root / "ICA_sample.txt"
            source.write_text(SAMPLE, encoding="utf-8")
            apply_migrations(database)
            seed_all(database)
            import_ica_curated_txt(source, database)
            with connect(database) as connection:
                recipe_id = int(connection.execute(
                    "SELECT id FROM recipes WHERE source_recipe_id = '100'"
                ).fetchone()[0])
                before = int(connection.execute(
                    "SELECT COUNT(*) FROM recipe_ingredients WHERE recipe_id = ?", (recipe_id,)
                ).fetchone()[0])
                job_id = _create_job(connection, 1)
                _persist_result(connection, job_id, FetchResult(
                    recipe_id=recipe_id,
                    source_recipe_id="100",
                    url=detail.url,
                    ok=True,
                    http_status=200,
                    detail=detail,
                    content_hash="abc123",
                    cache_path="cache/100.json.gz",
                    attempts=1,
                    error=None,
                ))
                connection.commit()
                recipe = connection.execute(
                    "SELECT servings, prep_minutes, cook_minutes FROM recipes WHERE id = ?",
                    (recipe_id,),
                ).fetchone()
                self.assertEqual((4.0, 10, 20), tuple(recipe))
                self.assertEqual(2, connection.execute(
                    "SELECT COUNT(*) FROM recipe_steps WHERE recipe_id = ?", (recipe_id,)
                ).fetchone()[0])
                self.assertEqual(before, connection.execute(
                    "SELECT COUNT(*) FROM recipe_ingredients WHERE recipe_id = ?", (recipe_id,)
                ).fetchone()[0])
                status = connection.execute(
                    "SELECT status, step_count FROM recipe_detail_crawls WHERE recipe_id = ?",
                    (recipe_id,),
                ).fetchone()
                self.assertEqual(("COMPLETED", 2), tuple(status))

    def test_new_crawl_job_pauses_an_interrupted_job(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            database = Path(directory) / "test.sqlite"
            apply_migrations(database)
            seed_all(database)
            with connect(database) as connection:
                first_job = _create_job(connection, 10)
                second_job = _create_job(connection, 5)
                statuses = dict(connection.execute(
                    "SELECT id, status FROM crawl_jobs WHERE id IN (?, ?)",
                    (first_job, second_job),
                ).fetchall())
            self.assertEqual("PAUSED", statuses[first_job])
            self.assertEqual("RUNNING", statuses[second_job])


if __name__ == "__main__":
    unittest.main()
