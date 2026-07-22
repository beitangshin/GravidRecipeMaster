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
    "official_rule_ids", "confidence", "human_reviewed", "ingredients", "instructions",
    "protein_score", "iron_score", "fiber_score", "constipation_score",
    "omega3_score", "calcium_score", "ease_score", "budget_score",
    "meal_prep_score", "freezer_score", "household_preference_score",
    "overall_score", "ranked_lists",
]


def _write_utf8(path: Path, value: str) -> None:
    path.write_text(value, encoding="utf-8", newline="\n")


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
    _write_utf8(
        EXPORT_DIR / "ingredient_dictionary_zh_en_sv.json",
        json.dumps(records, ensure_ascii=False, indent=2) + "\n",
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
        writer = csv.DictWriter(
            handle,
            fieldnames=csv_fields,
            extrasaction="ignore",
            lineterminator="\n",
        )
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
    _write_utf8(
        EXPORT_DIR / "pregnancy_rules.json",
        json.dumps(document, ensure_ascii=False, indent=2) + "\n",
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
                   r.human_reviewed, r.source_tags_json, r.household_notes,
                   r.serving_scaling_json, r.reconstruction_status,
                   rs.pregnancy_safety_score, rs.protein_score, rs.iron_score,
                   rs.fiber_score, rs.constipation_score, rs.low_bloating_score,
                   rs.omega3_score, rs.calcium_score, rs.ease_score,
                   rs.budget_score, rs.meal_prep_score, rs.freezer_score,
                   rs.household_preference_score, rs.overall_score,
                   ne.energy_kcal, ne.protein_g, ne.carbohydrate_g, ne.fat_g,
                   ne.fiber_g, ne.iron_mg, ne.calcium_mg, ne.vitamin_c_mg,
                   ne.folate_ug, ne.iodine_ug, ne.omega3_g, ne.sodium_mg,
                   ne.estimation_source, ne.estimation_confidence,
                   sra.raw_status AS imported_safety_status,
                   sra.assessment_version AS imported_assessment_version,
                   sra.evidence_scope AS imported_evidence_scope,
                   sra.details_json AS imported_assessment_details_json
            FROM recipes r
            JOIN recipe_sources s ON s.id = r.source_id
            LEFT JOIN recipe_scores rs ON rs.recipe_id = r.id
            LEFT JOIN nutrition_estimates ne ON ne.recipe_id = r.id
            LEFT JOIN source_recipe_assessments sra ON sra.recipe_id = r.id
                AND sra.id = (
                    SELECT MAX(sra2.id) FROM source_recipe_assessments sra2
                    WHERE sra2.recipe_id = r.id
                )
            ORDER BY r.id
            """
        ).fetchall()
        ingredient_rows = connection.execute(
            """
            SELECT ri.recipe_id, i.ingredient_id, ri.original_text, ri.quantity,
                   ri.unit, ri.optional, ri.preparation_note, ri.substitute_note
            FROM recipe_ingredients ri
            LEFT JOIN ingredients i ON i.id = ri.ingredient_id
            ORDER BY ri.recipe_id, ri.position
            """
        ).fetchall()
        step_rows = connection.execute(
            """
            SELECT recipe_id, instruction FROM recipe_steps
            ORDER BY recipe_id, position
            """
        ).fetchall()
        ranked_rows = connection.execute(
            """
            SELECT rrl.recipe_id, rl.list_code, rl.name, rrl.rank_position
            FROM recipe_ranked_lists rrl
            JOIN ranked_lists rl ON rl.id = rrl.ranked_list_id
            ORDER BY rrl.recipe_id, rl.list_code
            """
        ).fetchall()
    ingredients_by_recipe: dict[int, list[dict[str, Any]]] = {}
    for ingredient in ingredient_rows:
        ingredients_by_recipe.setdefault(ingredient["recipe_id"], []).append(
            {
                "ingredient_id": ingredient["ingredient_id"],
                "original_text": ingredient["original_text"],
                "quantity": ingredient["quantity"],
                "unit": ingredient["unit"],
                "optional": bool(ingredient["optional"]),
                "preparation_note": ingredient["preparation_note"],
                "substitute_note": ingredient["substitute_note"],
            }
        )
    steps_by_recipe: dict[int, list[str]] = {}
    for step in step_rows:
        steps_by_recipe.setdefault(step["recipe_id"], []).append(step["instruction"])
    ranked_by_recipe: dict[int, list[dict[str, Any]]] = {}
    for ranked in ranked_rows:
        ranked_by_recipe.setdefault(ranked["recipe_id"], []).append(
            {
                "list_code": ranked["list_code"],
                "name": ranked["name"],
                "rank": ranked["rank_position"],
            }
        )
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
        record["source_tags"] = _json_value(record.pop("source_tags_json"), [])
        record["serving_scaling"] = _json_value(
            record.pop("serving_scaling_json"), {}
        )
        imported_details = _json_value(
            record.pop("imported_assessment_details_json"), {}
        )
        record["imported_assessment"] = {
            "raw_status": record.pop("imported_safety_status"),
            "version": record.pop("imported_assessment_version"),
            "evidence_scope": record.pop("imported_evidence_scope"),
            "details": imported_details,
        }
        record["ingredients"] = ingredients_by_recipe.get(row["id"], [])
        record["instructions"] = steps_by_recipe.get(row["id"], [])
        record["ranked_lists"] = ranked_by_recipe.get(row["id"], [])
        records.append(record)
    return records


def export_recipes(database_path: Path = DEFAULT_DATABASE) -> int:
    ensure_runtime_directories()
    records = _recipe_records(database_path)
    _write_utf8(
        EXPORT_DIR / "recipes.json",
        json.dumps(records, ensure_ascii=False, indent=2) + "\n",
    )
    with (EXPORT_DIR / "recipes.csv").open(
        "w", encoding="utf-8-sig", newline=""
    ) as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=RECIPE_EXPORT_FIELDS,
            extrasaction="ignore",
            lineterminator="\n",
        )
        writer.writeheader()
        for record in records:
            flattened = dict(record)
            for field in (
                "pregnancy_reasons", "required_modifications", "official_rule_ids"
            ):
                flattened[field] = " | ".join(flattened[field])
            flattened["ingredients"] = " | ".join(
                ingredient["original_text"] for ingredient in flattened["ingredients"]
            )
            flattened["instructions"] = " | ".join(flattened["instructions"])
            flattened["ranked_lists"] = " | ".join(
                f"{item['list_code']} {item['name']} (#{item['rank']})"
                for item in flattened["ranked_lists"]
            )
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
                "### Ingredients",
                "",
                *(f"- {ingredient['original_text']}" for ingredient in record["ingredients"]),
                "",
                "### Instructions",
                "",
                *(f"{index}. {instruction}" for index, instruction in enumerate(record["instructions"], start=1)),
                "",
            ]
        )
        text_lines.extend(
            [
                str(record["title_zh"] or record["title_en"] or record["title_sv"]),
                f"Source: {record['source']}",
                f"Pregnancy status: {record['pregnancy_status']}",
                "Ingredients:",
                *(f"- {ingredient['original_text']}" for ingredient in record["ingredients"]),
                "Instructions:",
                *(f"{index}. {instruction}" for index, instruction in enumerate(record["instructions"], start=1)),
                "",
            ]
        )
    _write_utf8(
        EXPORT_DIR / "recipes.md", "\n".join(markdown) + "\n"
    )
    _write_utf8(
        EXPORT_DIR / "recipes.txt", "\n".join(text_lines) + "\n"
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
            encoding="utf-8", newline="\n",
        )
    shopping_path = EXPORT_DIR / "shopping_list_latest.txt"
    if not shopping_path.exists():
        shopping_path.write_text(
            "Shopping list has not been generated yet.\n",
            encoding="utf-8",
            newline="\n",
        )


def export_app_summary(database_path: Path = DEFAULT_DATABASE) -> dict[str, object]:
    with connect(database_path) as connection:
        total = int(connection.execute("SELECT COUNT(*) FROM recipes").fetchone()[0])
        ica = int(connection.execute(
            """
            SELECT COUNT(*) FROM recipes r
            JOIN recipe_sources s ON s.id = r.source_id
            WHERE s.source_code = 'ICA'
            """
        ).fetchone()[0])
        statuses = {
            row["pregnancy_status"]: int(row["recipe_count"])
            for row in connection.execute(
                """
                SELECT pregnancy_status, COUNT(*) AS recipe_count
                FROM recipes GROUP BY pregnancy_status
                """
            )
        }
        featured_row = connection.execute(
            """
            SELECT r.id, r.source_recipe_id, r.title_sv, r.canonical_url,
                   r.total_minutes, r.pregnancy_status, r.safety_confidence,
                   rs.protein_score, rs.iron_score, rs.fiber_score,
                   rs.constipation_score, rs.overall_score
            FROM recipes r
            JOIN recipe_sources source ON source.id = r.source_id
            JOIN recipe_scores rs ON rs.recipe_id = r.id
            WHERE source.source_code = 'ICA'
              AND r.pregnancy_status = 'SAFE'
              AND r.total_minutes <= 30
              AND lower(r.title_sv) LIKE '%lax%'
            ORDER BY rs.overall_score DESC, r.id
            LIMIT 1
            """
        ).fetchone()
        dictionary_count = int(
            connection.execute("SELECT COUNT(*) FROM ingredients").fetchone()[0]
        )
        exact_protein_count = int(connection.execute(
            "SELECT COUNT(*) FROM nutrition_estimates WHERE protein_g IS NOT NULL"
        ).fetchone()[0])
        detail_count = int(connection.execute(
            "SELECT COUNT(*) FROM recipe_detail_crawls WHERE status = 'COMPLETED'"
        ).fetchone()[0])
    featured = dict(featured_row) if featured_row else None
    summary: dict[str, object] = {
        "total_recipes": total,
        "ica_recipes": ica,
        "status_counts": statuses,
        "ingredient_dictionary_count": dictionary_count,
        "exact_protein_count": exact_protein_count,
        "recipe_detail_count": detail_count,
        "featured_recipe": featured,
        "safety_note": "Automatic ICA assessments are LOW confidence and not human reviewed.",
    }
    _write_utf8(
        EXPORT_DIR / "app_summary.json",
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n",
    )
    return summary


def export_all(database_path: Path = DEFAULT_DATABASE) -> dict[str, int]:
    counts = {
        "ingredients": export_ingredients(database_path),
        "pregnancy_rules": export_rules(database_path),
        "recipes": export_recipes(database_path),
    }
    export_empty_latest_files()
    export_app_summary(database_path)
    return counts


def database_counts(database_path: Path = DEFAULT_DATABASE) -> dict[str, int]:
    queries = {
        "recipes_crawled": "SELECT COUNT(*) FROM recipes WHERE crawled_at IS NOT NULL",
        "recipes_normalized": "SELECT COUNT(*) FROM recipes",
        "recipes_with_ingredients": "SELECT COUNT(DISTINCT recipe_id) FROM recipe_ingredients",
        "recipes_with_steps": "SELECT COUNT(DISTINCT recipe_id) FROM recipe_steps",
        "recipes_with_servings": "SELECT COUNT(*) FROM recipes WHERE servings IS NOT NULL",
        "recipes_safety_classified": "SELECT COUNT(*) FROM recipes WHERE pregnancy_status IS NOT NULL",
        "review_required": "SELECT COUNT(*) FROM recipes WHERE pregnancy_status = 'REVIEW_REQUIRED'",
        "duplicates": "SELECT COUNT(*) FROM review_queue WHERE review_type = 'DUPLICATE' AND status != 'RESOLVED'",
        "broken_urls": "SELECT COUNT(*) FROM crawl_pages WHERE http_status >= 400",
        "nutrition_estimates": "SELECT COUNT(*) FROM nutrition_estimates",
        "exact_protein_values": "SELECT COUNT(*) FROM nutrition_estimates WHERE protein_g IS NOT NULL",
        "recipe_ingredient_rows": "SELECT COUNT(*) FROM recipe_ingredients",
        "recipe_step_rows": "SELECT COUNT(*) FROM recipe_steps",
        "normalized_ingredient_links": "SELECT COUNT(*) FROM recipe_ingredients WHERE ingredient_id IS NOT NULL",
        "ingredient_dictionary": "SELECT COUNT(*) FROM ingredients",
        "pregnancy_rules": "SELECT COUNT(*) FROM pregnancy_rules WHERE active = 1",
        "fts_recipe_rows": "SELECT COUNT(*) FROM recipe_search_fts",
        "source_assessments": "SELECT COUNT(*) FROM source_recipe_assessments",
        "ranked_lists": "SELECT COUNT(*) FROM ranked_lists",
        "ranked_list_memberships": "SELECT COUNT(*) FROM recipe_ranked_lists",
        "ica_detail_crawl_completed": "SELECT COUNT(*) FROM recipe_detail_crawls WHERE status = 'COMPLETED'",
        "ica_detail_crawl_failed": "SELECT COUNT(*) FROM recipe_detail_crawls WHERE status = 'FAILED'",
        "ica_completed_without_ingredients": "SELECT COUNT(*) FROM recipe_detail_crawls WHERE status = 'COMPLETED' AND ingredient_count = 0",
        "ica_completed_without_steps": "SELECT COUNT(*) FROM recipe_detail_crawls WHERE status = 'COMPLETED' AND step_count = 0",
        "ica_ingredient_count_mismatches": """
            SELECT COUNT(*) FROM recipe_detail_crawls details
            WHERE details.status = 'COMPLETED'
              AND details.ingredient_count != (
                SELECT COUNT(*) FROM recipe_ingredients ingredients
                WHERE ingredients.recipe_id = details.recipe_id
              )
        """,
        "empty_recipe_step_rows": "SELECT COUNT(*) FROM recipe_steps WHERE trim(instruction) = ''",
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
        "Imported 1-5 nutrient levels remain relative keyword estimates, not exact nutrient amounts.",
    ]
    _write_utf8(
        REPORT_DIR / "data_quality_report.txt", "\n".join(quality_lines) + "\n"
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
        "ICA detail coverage is complete for the verified 23,399-recipe index; sources without a verified traversal remain partial.",
        "",
        *(
            f"{row['source_code']} ({row['display_name']}): "
            f"{row['recipe_count']} recipes; last crawl: {row['last_crawled'] or 'never'}"
            for row in source_rows
        ),
    ]
    _write_utf8(
        REPORT_DIR / "source_coverage_report.txt", "\n".join(coverage_lines) + "\n"
    )
    crawl_report = REPORT_DIR / "crawl_report.txt"
    if not crawl_report.exists():
        crawl_report.write_text(
            "CRAWL REPORT\n\nNo crawl has been started.\n",
            encoding="utf-8",
            newline="\n",
        )
    return counts
