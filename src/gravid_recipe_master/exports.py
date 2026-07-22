from __future__ import annotations

import csv
import json
from pathlib import Path
from typing import Any, Iterable

from .database import connect
from .paths import DEFAULT_DATABASE, EXPORT_DIR, REPORT_DIR, ensure_runtime_directories

RECIPE_EXPORT_FIELDS = [
    "id", "source", "source_id", "canonical_url", "title_sv", "title_en",
    "title_zh", "description", "servings", "prep_minutes", "cook_minutes",
    "total_minutes", "difficulty", "cuisine", "meal_type", "main_protein",
    "pregnancy_status", "pregnancy_reasons", "required_modifications",
    "official_rule_ids", "confidence", "human_reviewed", "overall_score",
]


def _json_value(value: Any, fallback: Any) -> Any:
    if value is None:
        return fallback
    try:
        return json.loads(value)
    except (json.JSONDecodeError, TypeError):
        return fallback


def export_ingredients(database_path: Path = DEFAULT_DATABASE) -> int:
    ensure_runtime_directories()
    with connect(database_path) as connection:
        rows = connection.execute(
            """
            SELECT * FROM ingredients ORDER BY ingredient_id
            """
        ).fetchall()
        aliases_by_id: dict[int, list[str]] = {}
        for alias in connection.execute(
            "SELECT ingredient_id, alias FROM ingredient_aliases ORDER BY alias"
        ):
            aliases_by_id.setdefault(alias["ingredient_id"], []).append(alias["alias"])
    records: list[dict[str, Any]] = []
    for row in rows:
        record = dict(row)
        record["aliases"] = aliases_by_id.get(row["id"], [])
        record["allergen_flags"] = _json_value(record.pop("allergen_flags_json"), [])
        record["substitution_options"] = _json_value(
            record.pop("substitution_options_json"), []
        )
        records.append(record)
    (EXPORT_DIR / "ingredient_dictionary_zh_en_sv.json").write_text(
        json.dumps(records, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    csv_fields = [
        "ingredient_id", "chinese_simplified", "chinese_traditional", "english",
        "swedish", "supermarket_label_sv", "ica_search_term", "coop_search_term",
        "willys_search_term", "category", "aliases", "common_package_size",
        "storage_type", "allergen_flags", "pregnancy_notes",
        "lactose_free_alternative", "substitution_options",
    ]
    with (EXPORT_DIR / "ingredient_dictionary_zh_en_sv.csv").open(
        "w", encoding="utf-8-sig", newline=""
    ) as handle:
        writer = csv.DictWriter(handle, fieldnames=csv_fields, extrasaction="ignore")
        writer.writeheader()
        for record in records:
            flattened = dict(record)
            for field in ("aliases", "allergen_flags", "substitution_options"):
                flattened[field] = " | ".join(flattened[field])
            writer.writerow(flattened)
    return len(records)


def export_rules(database_path: Path = DEFAULT_DATABASE) -> int:
    ensure_runtime_directories()
    with connect(database_path) as connection:
        rows = connection.execute(
            """
            SELECT rule_id, version, name, condition_json, outcome, modification,
                   severity, official_source_url, official_source_summary,
                   valid_from, last_verified, source_last_reviewed,
                   verification_notes, verification_status, active
            FROM pregnancy_rules
            WHERE active = 1
            ORDER BY severity DESC, rule_id
            """
        ).fetchall()
    rules = []
    for row in rows:
        rule = dict(row)
        rule["condition"] = _json_value(rule.pop("condition_json"), {})
        rule["active"] = bool(rule["active"])
        rules.append(rule)
    document = {
        "schema_version": 1,
        "ruleset_version": "2026-07-22.1",
        "authority": "Livsmedelsverket",
        "rules": rules,
    }
    (EXPORT_DIR / "pregnancy_rules.json").write_text(
        json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return len(rules)


def _recipe_records(database_path: Path) -> list[dict[str, Any]]:
    with connect(database_path) as connection:
        rows = connection.execute(
            """
            SELECT r.id, s.source_code AS source, r.source_recipe_id AS source_id,
                   r.canonical_url, r.title_sv, r.title_en, r.title_zh,
                   r.description, r.servings, r.prep_minutes, r.cook_minutes,
                   r.total_minutes, r.difficulty, r.cuisine, r.meal_type,
                   r.main_protein, r.pregnancy_status,
                   r.pregnancy_reasons_json, r.required_modifications_json,
                   r.official_rule_ids_json, r.safety_confidence,
                   r.human_reviewed, rs.overall_score
            FROM recipes r
            JOIN recipe_sources s ON s.id = r.source_id
            LEFT JOIN recipe_scores rs ON rs.recipe_id = r.id
            ORDER BY r.id
            """
        ).fetchall()
    records = []
    for row in rows:
        record = dict(row)
        record["pregnancy_reasons"] = _json_value(
            record.pop("pregnancy_reasons_json"), []
        )
        record["required_modifications"] = _json_value(
            record.pop("required_modifications_json"), []
        )
        record["official_rule_ids"] = _json_value(
            record.pop("official_rule_ids_json"), []
        )
        record["confidence"] = record.pop("safety_confidence")
        record["human_reviewed"] = bool(record["human_reviewed"])
        records.append(record)
    return records


def export_recipes(database_path: Path = DEFAULT_DATABASE) -> int:
    ensure_runtime_directories()
    records = _recipe_records(database_path)
    (EXPORT_DIR / "recipes.json").write_text(
        json.dumps(records, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    with (EXPORT_DIR / "recipes.csv").open(
        "w", encoding="utf-8-sig", newline=""
    ) as handle:
        writer = csv.DictWriter(handle, fieldnames=RECIPE_EXPORT_FIELDS)
        writer.writeheader()
        for record in records:
            flattened = dict(record)
            for field in (
                "pregnancy_reasons", "required_modifications", "official_rule_ids"
            ):
                flattened[field] = " | ".join(flattened[field])
            writer.writerow(flattened)
    markdown = ["# Recipe Export", "", f"Recipes: {len(records)}", ""]
    text_lines = [f"Recipe export ({len(records)} recipes)", ""]
    for record in records:
        markdown.extend(
            [
                f"## {record['title_zh'] or record['title_en'] or record['title_sv']}",
                "",
                f"- Source: {record['source']}",
                f"- Swedish title: {record['title_sv']}",
                f"- Pregnancy status: {record['pregnancy_status']}",
                f"- Total time: {record['total_minutes'] or 'unknown'} minutes",
                "",
            ]
        )
        text_lines.extend(
            [
                str(record["title_zh"] or record["title_en"] or record["title_sv"]),
                f"Source: {record['source']}",
                f"Pregnancy status: {record['pregnancy_status']}",
                "",
            ]
        )
    (EXPORT_DIR / "recipes.md").write_text(
        "\n".join(markdown) + "\n", encoding="utf-8"
    )
    (EXPORT_DIR / "recipes.txt").write_text(
        "\n".join(text_lines) + "\n", encoding="utf-8"
    )
    return len(records)


def export_empty_latest_files() -> None:
    menu_path = EXPORT_DIR / "weekly_menu_latest.json"
    if not menu_path.exists():
        menu_path.write_text(
            json.dumps(
                {"status": "NOT_GENERATED", "reason": "No eligible recipe set yet."},
                ensure_ascii=False,
                indent=2,
            ) + "\n",
            encoding="utf-8",
        )
    shopping_path = EXPORT_DIR / "shopping_list_latest.txt"
    if not shopping_path.exists():
        shopping_path.write_text(
            "Shopping list has not been generated yet.\n", encoding="utf-8"
        )


def export_all(database_path: Path = DEFAULT_DATABASE) -> dict[str, int]:
    counts = {
        "ingredients": export_ingredients(database_path),
        "pregnancy_rules": export_rules(database_path),
        "recipes": export_recipes(database_path),
    }
    export_empty_latest_files()
    return counts


def database_counts(database_path: Path = DEFAULT_DATABASE) -> dict[str, int]:
    queries = {
        "recipes_crawled": "SELECT COUNT(*) FROM recipes WHERE crawled_at IS NOT NULL",
        "recipes_normalized": "SELECT COUNT(*) FROM recipes",
        "recipes_with_ingredients": "SELECT COUNT(DISTINCT recipe_id) FROM recipe_ingredients",
        "recipes_safety_classified": "SELECT COUNT(*) FROM recipes WHERE pregnancy_status IS NOT NULL",
        "review_required": "SELECT COUNT(*) FROM recipes WHERE pregnancy_status = 'REVIEW_REQUIRED'",
        "duplicates": "SELECT COUNT(*) FROM review_queue WHERE review_type = 'DUPLICATE' AND status != 'RESOLVED'",
        "broken_urls": "SELECT COUNT(*) FROM crawl_pages WHERE http_status >= 400",
        "nutrition_estimates": "SELECT COUNT(*) FROM nutrition_estimates",
        "ingredient_dictionary": "SELECT COUNT(*) FROM ingredients",
        "pregnancy_rules": "SELECT COUNT(*) FROM pregnancy_rules WHERE active = 1",
    }
    with connect(database_path) as connection:
        return {
            name: int(connection.execute(query).fetchone()[0])
            for name, query in queries.items()
        }


def write_quality_reports(database_path: Path = DEFAULT_DATABASE) -> dict[str, int]:
    ensure_runtime_directories()
    counts = database_counts(database_path)
    quality_lines = [
        "DATA QUALITY REPORT",
        "Generated from the local SQLite database.",
        "",
        *(f"{key}: {value}" for key, value in counts.items()),
        "",
        "Nutrition coverage is not claimed until ingredient quantities and a cited composition source exist.",
    ]
    (REPORT_DIR / "data_quality_report.txt").write_text(
        "\n".join(quality_lines) + "\n", encoding="utf-8"
    )
    with connect(database_path) as connection:
        source_rows = connection.execute(
            """
            SELECT s.source_code, s.display_name, COUNT(r.id) AS recipe_count,
                   MAX(r.crawled_at) AS last_crawled
            FROM recipe_sources s
            LEFT JOIN recipes r ON r.source_id = s.id
            GROUP BY s.id ORDER BY s.source_code
            """
        ).fetchall()
    coverage_lines = [
        "SOURCE COVERAGE REPORT",
        "Coverage is partial unless a complete sitemap or traversal has been verified.",
        "",
        *(
            f"{row['source_code']} ({row['display_name']}): "
            f"{row['recipe_count']} recipes; last crawl: {row['last_crawled'] or 'never'}"
            for row in source_rows
        ),
    ]
    (REPORT_DIR / "source_coverage_report.txt").write_text(
        "\n".join(coverage_lines) + "\n", encoding="utf-8"
    )
    crawl_report = REPORT_DIR / "crawl_report.txt"
    if not crawl_report.exists():
        crawl_report.write_text(
            "CRAWL REPORT\n\nNo crawl has been started.\n", encoding="utf-8"
        )
    return counts

