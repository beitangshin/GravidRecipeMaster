from __future__ import annotations

import io
import tempfile
import unittest
from pathlib import Path

from gravid_recipe_master.database import apply_migrations, connect
from gravid_recipe_master.ica_import import (
    import_ica_curated_txt,
    iter_ica_records,
    parse_nutrition,
    parse_quantity_unit,
    parse_scores,
)
from gravid_recipe_master.seeds import seed_all
from gravid_recipe_master.queries import search_recipes


SAMPLE = """ICA 瑞典孕期安全菜谱全量策展数据库（TXT）
Swedish Pregnancy Recipe Curator v1.0 — ICA full public recipe index
生成时间: 2026-07-22T08:25:22.178Z
覆盖范围: ICA 官方 recipe sitemaps 中 2 个唯一菜谱 URL；成功解析 2；失败 0。

[00001/2] ICA_ID=100
Title/标题: Testgryta med nötfärs
URL: https://www.ica.se/recept/testgryta-100/
Ingredients/配料 (3):
  - 2 1/2 dl laktosfri mjölk
  - [Sås] 500 g nötfärs
  - salt
Main protein/主要蛋白质: Beef / nötkött
Cooking time/时间: Under 30 minuter (ICA value 25 min)
Difficulty/难度: Enkel
Cuisine/菜系: Svensk
Tags/标签: Färs | Huvudrätt | Middag | Laktosfri
PregnancySafe: YES
Modification notes/修改说明: 肉类彻底加热。
Estimated nutrients/营养估计: Protein=25 g/portion (ICA); estimated level=5/5 | Iron=5/5 | Fiber=2/5 | Calcium=4/5 | Vitamin C=1/5 | Omega3/DHA=1/5 | Iodine=3/5 | Folate=2/5
Scores/评分: Protein=5 | Iron=5 | Fiber=2 | Constipation=3 | Pregnancy=5 | MealPrep=4 | Freezer=4 | Budget=4 | Ease=5 | Taste=5
Output lists/所属列表: 01 Beef list || 20 Overall recommendations

[00002/2] ICA_ID=101
Title/标题: Vindrink
URL: https://www.ica.se/recept/vindrink-101/
Ingredients/配料 (1):
  - 4 dl vitt vin
Main protein/主要蛋白质: Not identified / ej identifierat
Cooking time/时间: Under 15 minuter (ICA value 10 min)
Difficulty/难度: Enkel
Cuisine/菜系: Not specified / ej angivet
Tags/标签: Dryck
PregnancySafe: NO
Modification notes/修改说明: 酒精饮品；孕期避免酒精。
Estimated nutrients/营养估计: Protein=ICA value unavailable; estimated level=1/5 | Iron=1/5 | Fiber=1/5 | Calcium=1/5 | Vitamin C=1/5 | Omega3/DHA=1/5 | Iodine=1/5 | Folate=1/5
Scores/评分: Protein=1 | Iron=1 | Fiber=1 | Constipation=1 | Pregnancy=1 | MealPrep=1 | Freezer=1 | Budget=2 | Ease=5 | Taste=3
Output lists/所属列表: 19 Under 30 minutes

20 个输出列表（按规则综合质量排序）
01 Beef list (1)
[100] Testgryta med nötfärs | YES | P5 Fe5 Fi2 C3 | https://www.ica.se/recept/testgryta-100/
19 Under 30 minutes (1)
[101] Vindrink | NO | P1 Fe1 Fi1 C1 | https://www.ica.se/recept/vindrink-101/
20 Overall recommendations (1)
[100] Testgryta med nötfärs | YES | P5 Fe5 Fi2 C3 | https://www.ica.se/recept/testgryta-100/
"""


class ParserTests(unittest.TestCase):
    def test_stream_parser(self) -> None:
        records = list(iter_ica_records(io.StringIO(SAMPLE)))
        self.assertEqual(2, len(records))
        self.assertEqual("100", records[0].source_id)
        self.assertEqual(3, len(records[0].ingredients))
        self.assertEqual("NO", records[1].pregnancy_safe_raw)

    def test_none_output_list_becomes_empty(self) -> None:
        sample = SAMPLE.replace(
            "Output lists/所属列表: 19 Under 30 minutes",
            "Output lists/所属列表: None",
            1,
        )
        records = list(iter_ica_records(io.StringIO(sample)))
        self.assertEqual([], records[1].output_lists)

    def test_quantity_and_section(self) -> None:
        self.assertEqual((2.5, "dl", None), parse_quantity_unit("2 1/2 dl mjölk"))
        self.assertEqual((500.0, "g", "Sås"), parse_quantity_unit("[Sås] 500 g nötfärs"))
        self.assertEqual((None, None, None), parse_quantity_unit("salt"))

    def test_nutrition_and_scores(self) -> None:
        record = list(iter_ica_records(io.StringIO(SAMPLE)))[0]
        nutrition = parse_nutrition(record.nutrition_raw)
        self.assertEqual(25.0, nutrition["protein_g"])
        self.assertEqual(5, nutrition["iron_level"])
        self.assertEqual(5, parse_scores(record.scores_raw)["Taste"])


class ImportTests(unittest.TestCase):
    def test_import_is_complete_and_idempotent(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            database = root / "test.sqlite"
            source = root / "ICA_sample.txt"
            source.write_text(SAMPLE, encoding="utf-8")
            apply_migrations(database)
            seed_all(database)
            first = import_ica_curated_txt(source, database)
            second = import_ica_curated_txt(source, database)
            self.assertEqual(2, first.imported_recipes)
            self.assertTrue(second.skipped_existing_batch)
            with connect(database) as connection:
                self.assertEqual(
                    2,
                    connection.execute(
                        """
                        SELECT COUNT(*) FROM recipes r JOIN recipe_sources s ON s.id = r.source_id
                        WHERE s.source_code = 'ICA'
                        """
                    ).fetchone()[0],
                )
                statuses = dict(connection.execute(
                    """
                    SELECT source_recipe_id, pregnancy_status FROM recipes r
                    JOIN recipe_sources s ON s.id = r.source_id WHERE s.source_code = 'ICA'
                    """
                ).fetchall())
                self.assertEqual("SAFE", statuses["100"])
                self.assertEqual("AVOID", statuses["101"])
                self.assertEqual(2, connection.execute(
                    "SELECT COUNT(*) FROM recipe_search_fts"
                ).fetchone()[0])
                self.assertEqual(3, connection.execute(
                    "SELECT COUNT(*) FROM ranked_lists"
                ).fetchone()[0])
                search = search_recipes(
                    connection, "nötfärs", status="SAFE", list_code="01"
                )
                self.assertEqual("100", search[0]["source_recipe_id"])


if __name__ == "__main__":
    unittest.main()
