from __future__ import annotations

import json
import unicodedata
from pathlib import Path
from typing import Any

from .database import connect
from .paths import DEFAULT_DATABASE, SEED_DIR
from .rules import RuleEngine


def normalize_alias(value: str) -> str:
    normalized = unicodedata.normalize("NFKC", value).casefold().strip()
    return " ".join(normalized.split())


def _load_json(name: str) -> dict[str, Any]:
    return json.loads((SEED_DIR / name).read_text(encoding="utf-8"))


def seed_recipe_sources_and_supermarkets(database_path: Path = DEFAULT_DATABASE) -> None:
    sources = [
        ("HOUSEHOLD", "Household Recipe Library", None, "HOUSEHOLD"),
        ("ICA", "ICA", "https://www.ica.se/recept/", "PUBLIC_WEB"),
        ("COOP", "Coop", "https://www.coop.se/recept/", "PUBLIC_WEB"),
        ("WILLYS", "Willys", "https://www.willys.se/", "PUBLIC_WEB"),
    ]
    supermarkets = [
        ("ICA", "ICA", "https://www.ica.se/"),
        ("COOP", "Coop", "https://www.coop.se/"),
        ("WILLYS", "Willys", "https://www.willys.se/"),
    ]
    with connect(database_path) as connection:
        connection.executemany(
            """
            INSERT INTO recipe_sources(source_code, display_name, base_url, source_type)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(source_code) DO UPDATE SET
                display_name = excluded.display_name,
                base_url = excluded.base_url,
                source_type = excluded.source_type
            """,
            sources,
        )
        connection.executemany(
            """
            INSERT INTO supermarkets(code, name, base_url)
            VALUES (?, ?, ?)
            ON CONFLICT(code) DO UPDATE SET
                name = excluded.name,
                base_url = excluded.base_url
            """,
            supermarkets,
        )


def seed_pregnancy_rules(database_path: Path = DEFAULT_DATABASE) -> int:
    rules = _load_json("pregnancy_rules.json")["rules"]
    with connect(database_path) as connection:
        for rule in rules:
            connection.execute(
                """
                INSERT INTO pregnancy_rules(
                    rule_id, version, name, condition_json, outcome, modification,
                    severity, official_source_url, official_source_summary,
                    valid_from, last_verified, source_last_reviewed,
                    verification_notes, verification_status, active
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
                ON CONFLICT(rule_id, version) DO UPDATE SET
                    name = excluded.name,
                    condition_json = excluded.condition_json,
                    outcome = excluded.outcome,
                    modification = excluded.modification,
                    severity = excluded.severity,
                    official_source_url = excluded.official_source_url,
                    official_source_summary = excluded.official_source_summary,
                    valid_from = excluded.valid_from,
                    last_verified = excluded.last_verified,
                    source_last_reviewed = excluded.source_last_reviewed,
                    verification_notes = excluded.verification_notes,
                    verification_status = excluded.verification_status,
                    active = 1
                """,
                (
                    rule["rule_id"], rule["version"], rule["name"],
                    json.dumps(rule["condition"], ensure_ascii=False, sort_keys=True),
                    rule["outcome"], rule.get("modification"), rule["severity"],
                    rule["official_source_url"], rule["official_source_summary"],
                    rule["valid_from"], rule["last_verified"],
                    rule.get("source_last_reviewed"), rule.get("verification_notes"),
                    rule.get("verification_status", "MACHINE_SEEDED"),
                ),
            )
    return len(rules)


def seed_ingredients(database_path: Path = DEFAULT_DATABASE) -> int:
    document = _load_json("ingredients.json")
    columns = document["columns"]
    overrides = document.get("overrides", {})
    category_storage = {
        "MEAT": "REFRIGERATED_OR_FROZEN",
        "FISH_SEAFOOD": "REFRIGERATED_OR_FROZEN",
        "EGGS": "REFRIGERATED",
        "DAIRY": "REFRIGERATED",
        "DAIRY_LACTOSE_FREE": "REFRIGERATED",
        "PLANT_DAIRY": "REFRIGERATED",
        "VEGETABLES": "REFRIGERATED",
        "FRUIT": "COOL_DRY_OR_REFRIGERATED",
        "PLANT_PROTEIN": "PRODUCT_SPECIFIC",
    }
    with connect(database_path) as connection:
        for values in document["entries"]:
            item = dict(zip(columns, values, strict=True))
            extra = overrides.get(item["ingredient_id"], {})
            label = item["supermarket_label_sv"]
            connection.execute(
                """
                INSERT INTO ingredients(
                    ingredient_id, chinese_simplified, chinese_traditional,
                    english, swedish, supermarket_label_sv, ica_search_term,
                    coop_search_term, willys_search_term, category,
                    common_package_size, storage_type, allergen_flags_json,
                    pregnancy_notes, lactose_free_alternative,
                    substitution_options_json
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(ingredient_id) DO UPDATE SET
                    chinese_simplified = excluded.chinese_simplified,
                    chinese_traditional = excluded.chinese_traditional,
                    english = excluded.english,
                    swedish = excluded.swedish,
                    supermarket_label_sv = excluded.supermarket_label_sv,
                    ica_search_term = excluded.ica_search_term,
                    coop_search_term = excluded.coop_search_term,
                    willys_search_term = excluded.willys_search_term,
                    category = excluded.category,
                    common_package_size = excluded.common_package_size,
                    storage_type = excluded.storage_type,
                    allergen_flags_json = excluded.allergen_flags_json,
                    pregnancy_notes = excluded.pregnancy_notes,
                    lactose_free_alternative = excluded.lactose_free_alternative,
                    substitution_options_json = excluded.substitution_options_json,
                    updated_at = CURRENT_TIMESTAMP
                """,
                (
                    item["ingredient_id"], item["chinese_simplified"],
                    item["chinese_traditional"], item["english"], item["swedish"],
                    label, extra.get("ica_search_term", label),
                    extra.get("coop_search_term", label),
                    extra.get("willys_search_term", label), item["category"],
                    extra.get("common_package_size"),
                    extra.get("storage_type", category_storage.get(item["category"], "PANTRY")),
                    json.dumps(extra.get("allergen_flags", []), ensure_ascii=False),
                    extra.get("pregnancy_notes"), extra.get("lactose_free_alternative"),
                    json.dumps(extra.get("substitution_options", []), ensure_ascii=False),
                ),
            )
            ingredient_db_id = connection.execute(
                "SELECT id FROM ingredients WHERE ingredient_id = ?",
                (item["ingredient_id"],),
            ).fetchone()[0]
            aliases = {
                "zh-Hans": {item["chinese_simplified"]},
                "en": {item["english"]},
                "sv": {item["swedish"], label},
            }
            if item["chinese_traditional"]:
                aliases["zh-Hant"] = {item["chinese_traditional"]}
            for alias in extra.get("aliases", []):
                aliases.setdefault("sv", set()).add(alias)
            for language, language_aliases in aliases.items():
                for alias in language_aliases:
                    connection.execute(
                        """
                        INSERT INTO ingredient_aliases(
                            ingredient_id, language, alias, normalized_alias
                        ) VALUES (?, ?, ?, ?)
                        ON CONFLICT(language, normalized_alias) DO UPDATE SET
                            ingredient_id = excluded.ingredient_id,
                            alias = excluded.alias
                        """,
                        (ingredient_db_id, language, alias, normalize_alias(alias)),
                    )
    return len(document["entries"])


def seed_household_recipes(database_path: Path = DEFAULT_DATABASE) -> int:
    document = _load_json("household_recipes.json")
    engine = RuleEngine.from_seed()
    evaluation = engine.evaluate({"safety_evidence_complete": False})
    scaling = json.dumps(
        {
            "2_servings": "Apply linear scaling after exact base quantities are reconstructed.",
            "4_servings": "Apply linear scaling after exact base quantities are reconstructed.",
            "6_servings": "Apply linear scaling after exact base quantities are reconstructed.",
        },
        ensure_ascii=False,
    )
    with connect(database_path) as connection:
        source_id = connection.execute(
            "SELECT id FROM recipe_sources WHERE source_code = 'HOUSEHOLD'"
        ).fetchone()[0]
        rule_db_id = connection.execute(
            """
            SELECT id FROM pregnancy_rules
            WHERE rule_id = 'DATA-COMPLETE-001' AND active = 1
            ORDER BY version DESC LIMIT 1
            """
        ).fetchone()[0]
        for recipe in document["recipes"]:
            metadata = {
                "seed_version": document["seed_version"],
                "known_features": recipe.get("known_features", {}),
            }
            connection.execute(
                """
                INSERT INTO recipes(
                    source_id, source_recipe_id, title_sv, title_en, title_zh,
                    description, cuisine, meal_type, source_tags_json,
                    main_protein, pregnancy_status, pregnancy_reasons_json,
                    required_modifications_json, official_rule_ids_json,
                    safety_confidence, safety_evidence_complete, human_reviewed,
                    reconstruction_status, safety_metadata_json, household_notes,
                    serving_scaling_json
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, 0, ?, ?, ?, ?)
                ON CONFLICT(source_id, source_recipe_id) DO UPDATE SET
                    title_sv = excluded.title_sv,
                    title_en = excluded.title_en,
                    title_zh = excluded.title_zh,
                    description = excluded.description,
                    cuisine = excluded.cuisine,
                    meal_type = excluded.meal_type,
                    source_tags_json = excluded.source_tags_json,
                    main_protein = excluded.main_protein,
                    pregnancy_status = excluded.pregnancy_status,
                    pregnancy_reasons_json = excluded.pregnancy_reasons_json,
                    required_modifications_json = excluded.required_modifications_json,
                    official_rule_ids_json = excluded.official_rule_ids_json,
                    safety_confidence = excluded.safety_confidence,
                    safety_evidence_complete = 0,
                    human_reviewed = 0,
                    reconstruction_status = excluded.reconstruction_status,
                    safety_metadata_json = excluded.safety_metadata_json,
                    household_notes = excluded.household_notes,
                    serving_scaling_json = excluded.serving_scaling_json,
                    updated_at = CURRENT_TIMESTAMP
                """,
                (
                    source_id, recipe["source_recipe_id"], recipe["title_sv"],
                    recipe["title_en"], recipe["title_zh"],
                    "Household recipe shell. Exact tested quantities and complete preparation steps are not yet available.",
                    recipe["cuisine"], recipe["meal_type"],
                    json.dumps(recipe.get("tags", []), ensure_ascii=False),
                    recipe.get("main_protein"), evaluation.status,
                    json.dumps(evaluation.reasons, ensure_ascii=False),
                    json.dumps(evaluation.modifications, ensure_ascii=False),
                    json.dumps(evaluation.official_rule_ids, ensure_ascii=False),
                    "LOW", "NEEDS_RECONSTRUCTION",
                    json.dumps(metadata, ensure_ascii=False), recipe["household_notes"],
                    scaling,
                ),
            )
            recipe_id = connection.execute(
                "SELECT id FROM recipes WHERE source_id = ? AND source_recipe_id = ?",
                (source_id, recipe["source_recipe_id"]),
            ).fetchone()[0]
            connection.execute(
                """
                INSERT INTO recipe_rule_results(
                    recipe_id, pregnancy_rule_id, matched, outcome, explanation
                ) VALUES (?, ?, 1, ?, ?)
                ON CONFLICT(recipe_id, pregnancy_rule_id) DO UPDATE SET
                    matched = 1, outcome = excluded.outcome,
                    explanation = excluded.explanation,
                    evaluated_at = CURRENT_TIMESTAMP
                """,
                (recipe_id, rule_db_id, evaluation.status, evaluation.reasons[0]),
            )
            connection.execute(
                """
                INSERT INTO review_queue(recipe_id, review_type, reason, priority)
                SELECT ?, 'RECONSTRUCTION', ?, 60
                WHERE NOT EXISTS (
                    SELECT 1 FROM review_queue
                    WHERE recipe_id = ? AND review_type = 'RECONSTRUCTION'
                      AND status != 'RESOLVED'
                )
                """,
                (recipe_id, recipe["household_notes"], recipe_id),
            )
    return len(document["recipes"])


def seed_all(database_path: Path = DEFAULT_DATABASE) -> dict[str, int]:
    seed_recipe_sources_and_supermarkets(database_path)
    return {
        "pregnancy_rules": seed_pregnancy_rules(database_path),
        "ingredients": seed_ingredients(database_path),
        "household_recipes": seed_household_recipes(database_path),
    }
