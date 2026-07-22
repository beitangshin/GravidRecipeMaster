from __future__ import annotations

import hashlib
import json
import re
import sqlite3
import unicodedata
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterator, TextIO

from .database import connect
from .paths import DEFAULT_DATABASE
from .scoring import DEFAULT_WEIGHTS, calculate_overall_score
from .seeds import normalize_alias

RECORD_RE = re.compile(r"^\[(\d{5})/(\d+)\] ICA_ID=(\d+)\s*$")
FIELD_RE = re.compile(r"^([^:]+):\s*(.*)$")
INGREDIENT_COUNT_RE = re.compile(r"^Ingredients/配料 \((\d+)\):$")
MINUTES_RE = re.compile(r"ICA value (\d+) min")
PROTEIN_VALUE_RE = re.compile(r"Protein=([0-9]+(?:[.,][0-9]+)?) g/([^;]+) \(ICA\)")
PROTEIN_LEVEL_RE = re.compile(r"estimated level=([1-5])/5")
NUTRIENT_LEVEL_RE = re.compile(
    r"(Iron|Fiber|Calcium|Vitamin C|Omega3/DHA|Iodine|Folate)=([1-5])/5"
)
SCORE_RE = re.compile(
    r"(Protein|Iron|Fiber|Constipation|Pregnancy|MealPrep|Freezer|Budget|Ease|Taste)=([1-5])"
)
LIST_HEADING_RE = re.compile(r"^(\d{2}) (.+) \((\d+)\)$")
LIST_ITEM_RE = re.compile(r"^\[(\d+)\] .+ \| (YES(?:_WITH_MODIFICATION)?|NO) \|")
SECTION_PREFIX_RE = re.compile(r"^\[([^]]+)\]\s*")
QUANTITY_RE = re.compile(
    r"^(?P<whole>\d+)?(?:\s+)?(?P<fraction>\d+/\d+)?(?P<decimal>\d+[.,]\d+)?(?:\s+|$)"
)

STATUS_MAP = {
    "YES": "SAFE",
    "YES_WITH_MODIFICATION": "SAFE_WITH_MODIFICATION",
    "NO": "AVOID",
}

PROTEIN_MAP = {
    "Beef / nötkött": "beef",
    "Chicken & turkey / kyckling & kalkon": "chicken",
    "Dairy / mejeri": "dairy",
    "Egg / ägg": "egg",
    "Fish / fisk": "fish",
    "Lamb / lamm": "lamb",
    "Legumes / baljväxter": "legumes",
    "Not identified / ej identifierat": None,
    "Other meat / annat kött": "meat",
    "Pork / fläsk": "pork",
    "Shellfish / skaldjur": "shellfish",
    "Shrimp & crustaceans / räkor & kräftdjur": "shrimp",
    "Tofu/tempeh": "tofu_tempeh",
}

UNITS = {
    "g", "kg", "mg", "ml", "cl", "dl", "l", "msk", "tsk", "krm", "st",
    "förp", "förpackning", "förpackningar", "burk", "burkar", "paket", "påse",
    "påsar", "skiva", "skivor", "klyfta", "klyftor", "knippe", "kruka",
    "krukor", "bit", "bitar", "port", "portion", "portioner", "liter",
}


@dataclass
class IcaRecord:
    ordinal: int
    declared_total: int
    source_id: str
    title: str = ""
    url: str = ""
    ingredients: list[str] = field(default_factory=list)
    declared_ingredient_count: int | None = None
    main_protein_raw: str = "Not identified / ej identifierat"
    cooking_time_raw: str = ""
    difficulty: str | None = None
    cuisine: str | None = None
    tags: list[str] = field(default_factory=list)
    pregnancy_safe_raw: str = ""
    modification_notes: str = ""
    nutrition_raw: str = ""
    scores_raw: str = ""
    output_lists: list[str] = field(default_factory=list)


@dataclass(frozen=True)
class ImportSummary:
    batch_id: int
    input_path: str
    sha256: str
    declared_recipes: int
    parsed_recipes: int
    imported_recipes: int
    ingredients_inserted: int
    ingredient_matches: int
    fts_rows: int
    ranked_lists: int
    ranked_memberships: int
    warnings: tuple[str, ...]
    skipped_existing_batch: bool = False


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _fraction(value: str) -> float:
    numerator, denominator = value.split("/", 1)
    return int(numerator) / int(denominator)


def parse_quantity_unit(original: str) -> tuple[float | None, str | None, str | None]:
    text = original.strip()
    section = None
    section_match = SECTION_PREFIX_RE.match(text)
    if section_match:
        section = section_match.group(1)
        text = text[section_match.end():].strip()
    match = QUANTITY_RE.match(text)
    if not match or not any(match.groupdict().values()):
        return None, None, section
    quantity = 0.0
    if match.group("whole"):
        quantity += float(match.group("whole"))
    if match.group("fraction"):
        quantity += _fraction(match.group("fraction"))
    if match.group("decimal"):
        quantity += float(match.group("decimal").replace(",", "."))
    remainder = text[match.end():].strip()
    first = remainder.split(maxsplit=1)[0].casefold() if remainder else ""
    unit = first if first in UNITS else None
    return quantity, unit, section


def parse_record_lines(lines: list[str]) -> IcaRecord:
    marker = RECORD_RE.match(lines[0])
    if not marker:
        raise ValueError(f"Invalid ICA record marker: {lines[0]!r}")
    record = IcaRecord(
        ordinal=int(marker.group(1)),
        declared_total=int(marker.group(2)),
        source_id=marker.group(3),
    )
    in_ingredients = False
    for line in lines[1:]:
        ingredient_match = INGREDIENT_COUNT_RE.match(line)
        if ingredient_match:
            record.declared_ingredient_count = int(ingredient_match.group(1))
            in_ingredients = True
            continue
        if in_ingredients and line.startswith("  - "):
            record.ingredients.append(line[4:])
            continue
        if in_ingredients and line.startswith("Main protein/主要蛋白质:"):
            in_ingredients = False
        field_match = FIELD_RE.match(line)
        if not field_match:
            continue
        key, value = field_match.groups()
        if key == "Title/标题":
            record.title = value
        elif key == "URL":
            record.url = value
        elif key == "Main protein/主要蛋白质":
            record.main_protein_raw = value
        elif key == "Cooking time/时间":
            record.cooking_time_raw = value
        elif key == "Difficulty/难度":
            record.difficulty = None if value == "Not specified" else value
        elif key == "Cuisine/菜系":
            record.cuisine = None if value == "Not specified / ej angivet" else value
        elif key == "Tags/标签":
            record.tags = [item.strip() for item in value.split(" | ") if item.strip()]
        elif key == "PregnancySafe":
            record.pregnancy_safe_raw = value
        elif key == "Modification notes/修改说明":
            record.modification_notes = value
        elif key == "Estimated nutrients/营养估计":
            record.nutrition_raw = value
        elif key == "Scores/评分":
            record.scores_raw = value
        elif key == "Output lists/所属列表":
            record.output_lists = [] if value == "None" else [
                item.strip() for item in value.split(" || ") if item.strip()
            ]
    return record


def iter_ica_records(handle: TextIO) -> Iterator[IcaRecord]:
    current: list[str] = []
    for raw_line in handle:
        line = raw_line.rstrip("\r\n")
        if line.startswith("20 个输出列表（"):
            if current:
                yield parse_record_lines(current)
            return
        if RECORD_RE.match(line):
            if current:
                yield parse_record_lines(current)
            current = [line]
        elif current:
            current.append(line)
    if current:
        yield parse_record_lines(current)


def parse_header(path: Path) -> dict[str, Any]:
    header: dict[str, Any] = {}
    with path.open("r", encoding="utf-8-sig") as handle:
        for line in handle:
            stripped = line.strip()
            if stripped.startswith("[00001/"):
                break
            if stripped.startswith("生成时间:"):
                header["generated_at"] = stripped.split(":", 1)[1].strip()
            elif stripped.startswith("覆盖范围:"):
                count = re.search(r"(\d+) 个唯一菜谱", stripped)
                if count:
                    header["declared_recipe_count"] = int(count.group(1))
    return header


def parse_nutrition(raw: str) -> dict[str, Any]:
    result: dict[str, Any] = {"raw": raw}
    protein = PROTEIN_VALUE_RE.search(raw)
    if protein:
        result["protein_g"] = float(protein.group(1).replace(",", "."))
        result["protein_basis"] = protein.group(2).strip()
    level = PROTEIN_LEVEL_RE.search(raw)
    if level:
        result["protein_level"] = int(level.group(1))
    key_map = {
        "Iron": "iron_level", "Fiber": "fiber_level", "Calcium": "calcium_level",
        "Vitamin C": "vitamin_c_level", "Omega3/DHA": "omega3_level",
        "Iodine": "iodine_level", "Folate": "folate_level",
    }
    for name, value in NUTRIENT_LEVEL_RE.findall(raw):
        result[key_map[name]] = int(value)
    return result


def parse_scores(raw: str) -> dict[str, int]:
    return {name: int(value) for name, value in SCORE_RE.findall(raw)}


def _level_score(value: int | None) -> float | None:
    return float(value * 20) if value is not None else None


def _meal_type(tags: list[str]) -> str | None:
    tag_set = {tag.casefold() for tag in tags}
    candidates = [
        ("breakfast", {"frukost"}),
        ("lunch", {"lunch"}),
        ("dinner", {"middag", "huvudrätt"}),
        ("soup", {"soppa"}),
        ("dessert", {"efterrätt", "dessert"}),
        ("drink", {"dryck", "drink"}),
        ("snack", {"mellanmål", "snacks", "tilltugg"}),
        ("side", {"tillbehör"}),
        ("starter", {"förrätt"}),
    ]
    for meal_type, needles in candidates:
        if tag_set & needles:
            return meal_type
    return None


def _derive_flags(record: IcaRecord) -> dict[str, int]:
    haystack = normalize_alias(" ".join(record.ingredients + record.tags))
    tags = {normalize_alias(tag) for tag in record.tags}
    contains_dairy = bool(tags & {"mejeri", "ost"}) or any(
        word in haystack for word in ("mjölk", "grädde", "yoghurt", "ost", "smör", "crème fraiche")
    )
    return {
        "contains_dairy": int(contains_dairy),
        "contains_lactose": int(contains_dairy and "laktosfri" not in tags),
        "contains_gluten": int("glutenfri" not in tags and any(word in haystack for word in ("vetemjöl", "pasta", "bröd", "nudlar"))),
        "contains_egg": int("ägg" in haystack),
        "contains_nuts": int("nötter" in tags or any(word in haystack for word in ("mandel", "valnöt", "pistage", "jordnöt"))),
        "contains_alcohol": int(any(word in haystack for word in ("vin ", "vitt vin", "rött vin", "öl ", "konjak", "rom ", "likör", "vodka", "sherry"))),
        "contains_sprouts": int("groddar" in haystack),
        "contains_raw_animal_food": int(any(word in haystack for word in ("rå lax", "rå tonfisk", "rått kött", "råa ägg"))),
        "contains_cold_smoked_fish": int("kallrökt" in haystack and any(word in haystack for word in ("lax", "fisk", "makrill"))),
        "contains_cured_fish": int("gravad" in haystack and any(word in haystack for word in ("lax", "fisk"))),
        "contains_unpasteurized_risk": int(any(word in haystack for word in ("mögelost", "kittost", "brie", "chèvre", "chevre", "gorgonzola"))),
        "contains_liver": int("lever" in haystack and "leverpastej" not in haystack),
    }


def _ingredient_alias_matcher(connection: sqlite3.Connection) -> tuple[re.Pattern[str], dict[str, int]]:
    rows = connection.execute(
        """
        SELECT ia.normalized_alias, ia.ingredient_id
        FROM ingredient_aliases ia
        WHERE ia.language = 'sv' AND length(ia.normalized_alias) >= 3
        ORDER BY length(ia.normalized_alias) DESC
        """
    ).fetchall()
    alias_to_id: dict[str, int] = {}
    for row in rows:
        alias_to_id.setdefault(row["normalized_alias"], row["ingredient_id"])
    alternatives = sorted(alias_to_id, key=lambda value: (-len(value), value))
    pattern = re.compile("|".join(re.escape(value) for value in alternatives), re.IGNORECASE)
    return pattern, alias_to_id


def _match_ingredient(
    original: str, pattern: re.Pattern[str], alias_to_id: dict[str, int]
) -> int | None:
    match = pattern.search(normalize_alias(original))
    return alias_to_id.get(normalize_alias(match.group(0))) if match else None


def _list_parts(value: str) -> tuple[str, str]:
    match = re.match(r"^(\d{2})\s+(.+)$", value)
    if not match:
        raise ValueError(f"Invalid output-list name: {value!r}")
    return match.group(1), match.group(2)


def _upsert_ranked_list(
    connection: sqlite3.Connection,
    code: str,
    name: str,
    source_version: str,
    expected_count: int | None = None,
) -> int:
    connection.execute(
        """
        INSERT INTO ranked_lists(list_code, name, expected_count, source_version)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(list_code) DO UPDATE SET
            name = excluded.name,
            expected_count = COALESCE(excluded.expected_count, ranked_lists.expected_count),
            source_version = excluded.source_version
        """,
        (code, name, expected_count, source_version),
    )
    return int(connection.execute(
        "SELECT id FROM ranked_lists WHERE list_code = ?", (code,)
    ).fetchone()[0])


def _upsert_recipe(
    connection: sqlite3.Connection,
    source_db_id: int,
    batch_id: int,
    record: IcaRecord,
    generated_at: str | None,
    source_version: str,
    alias_pattern: re.Pattern[str],
    alias_to_id: dict[str, int],
) -> tuple[int, int, int]:
    if record.pregnancy_safe_raw not in STATUS_MAP:
        raise ValueError(f"Unknown PregnancySafe value: {record.pregnancy_safe_raw!r}")
    status = STATUS_MAP[record.pregnancy_safe_raw]
    nutrition = parse_nutrition(record.nutrition_raw)
    scores = parse_scores(record.scores_raw)
    total_minutes_match = MINUTES_RE.search(record.cooking_time_raw)
    total_minutes = int(total_minutes_match.group(1)) if total_minutes_match else None
    flags = _derive_flags(record)
    reasons = [
        f"Imported automatic ICA curation screening: {record.pregnancy_safe_raw}. Not human reviewed."
    ]
    modifications = [record.modification_notes] if record.modification_notes else []
    metadata = {
        "import": {
            "assessor": "Swedish Pregnancy Recipe Curator",
            "version": source_version,
            "ordinal": record.ordinal,
            "declared_total": record.declared_total,
            "raw_pregnancy_status": record.pregnancy_safe_raw,
            "nutrition_levels": nutrition,
            "score_scale": "1-5 imported and normalized to 20-100",
            "output_lists": record.output_lists,
            "cooking_time_raw": record.cooking_time_raw,
            "main_protein_raw": record.main_protein_raw,
        }
    }
    content_hash = hashlib.sha256(
        json.dumps(
            {
                "title": record.title, "url": record.url,
                "ingredients": record.ingredients, "status": record.pregnancy_safe_raw,
                "scores": scores,
            },
            ensure_ascii=False,
            sort_keys=True,
        ).encode("utf-8")
    ).hexdigest()
    connection.execute(
        """
        INSERT INTO recipes(
            source_id, source_recipe_id, canonical_url, title_sv, description,
            total_minutes, difficulty, cuisine, meal_type, source_tags_json,
            main_protein, contains_dairy, contains_lactose, contains_gluten,
            contains_egg, contains_nuts, contains_alcohol, contains_sprouts,
            contains_raw_animal_food, contains_cold_smoked_fish,
            contains_cured_fish, contains_unpasteurized_risk, contains_liver,
            pregnancy_status, pregnancy_reasons_json,
            required_modifications_json, official_rule_ids_json,
            safety_confidence, safety_evidence_complete, human_reviewed,
            reconstruction_status, safety_metadata_json, crawled_at,
            content_hash, import_batch_id
        ) VALUES (
            ?, ?, ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
            ?, ?, ?, '[]', 'LOW', 1, 0, 'COMPLETE', ?, ?, ?, ?
        )
        ON CONFLICT(source_id, source_recipe_id) DO UPDATE SET
            canonical_url = excluded.canonical_url,
            title_sv = excluded.title_sv,
            description = NULL,
            total_minutes = excluded.total_minutes,
            difficulty = excluded.difficulty,
            cuisine = excluded.cuisine,
            meal_type = excluded.meal_type,
            source_tags_json = excluded.source_tags_json,
            main_protein = excluded.main_protein,
            contains_dairy = excluded.contains_dairy,
            contains_lactose = excluded.contains_lactose,
            contains_gluten = excluded.contains_gluten,
            contains_egg = excluded.contains_egg,
            contains_nuts = excluded.contains_nuts,
            contains_alcohol = excluded.contains_alcohol,
            contains_sprouts = excluded.contains_sprouts,
            contains_raw_animal_food = excluded.contains_raw_animal_food,
            contains_cold_smoked_fish = excluded.contains_cold_smoked_fish,
            contains_cured_fish = excluded.contains_cured_fish,
            contains_unpasteurized_risk = excluded.contains_unpasteurized_risk,
            contains_liver = excluded.contains_liver,
            pregnancy_status = excluded.pregnancy_status,
            pregnancy_reasons_json = excluded.pregnancy_reasons_json,
            required_modifications_json = excluded.required_modifications_json,
            official_rule_ids_json = excluded.official_rule_ids_json,
            safety_confidence = excluded.safety_confidence,
            safety_evidence_complete = excluded.safety_evidence_complete,
            human_reviewed = 0,
            reconstruction_status = 'COMPLETE',
            safety_metadata_json = excluded.safety_metadata_json,
            crawled_at = excluded.crawled_at,
            content_hash = excluded.content_hash,
            import_batch_id = excluded.import_batch_id,
            updated_at = CURRENT_TIMESTAMP
        """,
        (
            source_db_id, record.source_id, record.url, record.title,
            total_minutes, record.difficulty, record.cuisine, _meal_type(record.tags),
            json.dumps(record.tags, ensure_ascii=False),
            PROTEIN_MAP.get(record.main_protein_raw),
            flags["contains_dairy"], flags["contains_lactose"],
            flags["contains_gluten"], flags["contains_egg"], flags["contains_nuts"],
            flags["contains_alcohol"], flags["contains_sprouts"],
            flags["contains_raw_animal_food"], flags["contains_cold_smoked_fish"],
            flags["contains_cured_fish"], flags["contains_unpasteurized_risk"],
            flags["contains_liver"], status,
            json.dumps(reasons, ensure_ascii=False),
            json.dumps(modifications, ensure_ascii=False),
            json.dumps(metadata, ensure_ascii=False), generated_at, content_hash, batch_id,
        ),
    )
    recipe_id = int(connection.execute(
        "SELECT id FROM recipes WHERE source_id = ? AND source_recipe_id = ?",
        (source_db_id, record.source_id),
    ).fetchone()[0])
    connection.execute("DELETE FROM recipe_ingredients WHERE recipe_id = ?", (recipe_id,))
    matched_count = 0
    for position, original in enumerate(record.ingredients, start=1):
        quantity, unit, section = parse_quantity_unit(original)
        ingredient_id = _match_ingredient(original, alias_pattern, alias_to_id)
        matched_count += int(ingredient_id is not None)
        connection.execute(
            """
            INSERT INTO recipe_ingredients(
                recipe_id, ingredient_id, position, original_text, quantity,
                unit, optional, preparation_note
            ) VALUES (?, ?, ?, ?, ?, ?, 0, ?)
            """,
            (recipe_id, ingredient_id, position, original, quantity, unit, section),
        )
    if record.declared_ingredient_count != len(record.ingredients):
        raise ValueError(
            f"ICA {record.source_id}: declared {record.declared_ingredient_count} ingredients, "
            f"parsed {len(record.ingredients)}"
        )
    connection.execute("DELETE FROM recipe_tags WHERE recipe_id = ?", (recipe_id,))
    for tag in record.tags:
        connection.execute("INSERT OR IGNORE INTO tags(name) VALUES (?)", (tag,))
        tag_id = connection.execute("SELECT id FROM tags WHERE name = ?", (tag,)).fetchone()[0]
        connection.execute(
            "INSERT OR IGNORE INTO recipe_tags(recipe_id, tag_id) VALUES (?, ?)",
            (recipe_id, tag_id),
        )
    component_scores = {
        "pregnancy_safety_score": _level_score(scores.get("Pregnancy")) or 0,
        "household_preference_score": _level_score(scores.get("Taste")) or 0,
        "protein_score": _level_score(scores.get("Protein")) or 0,
        "iron_score": _level_score(scores.get("Iron")) or 0,
        "constipation_score": _level_score(scores.get("Constipation")) or 0,
        "ease_score": _level_score(scores.get("Ease")) or 0,
        "budget_score": _level_score(scores.get("Budget")) or 0,
        "meal_prep_score": _level_score(scores.get("MealPrep")) or 0,
        "freezer_score": _level_score(scores.get("Freezer")) or 0,
    }
    overall = calculate_overall_score(status, component_scores, DEFAULT_WEIGHTS)
    connection.execute(
        """
        INSERT INTO recipe_scores(
            recipe_id, pregnancy_safety_score, protein_score, iron_score,
            fiber_score, constipation_score, low_bloating_score, omega3_score,
            calcium_score, ease_score, budget_score, meal_prep_score,
            freezer_score, household_preference_score, overall_score,
            scoring_version
        ) VALUES (?, ?, ?, ?, ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(recipe_id) DO UPDATE SET
            pregnancy_safety_score = excluded.pregnancy_safety_score,
            protein_score = excluded.protein_score, iron_score = excluded.iron_score,
            fiber_score = excluded.fiber_score,
            constipation_score = excluded.constipation_score,
            low_bloating_score = NULL, omega3_score = excluded.omega3_score,
            calcium_score = excluded.calcium_score, ease_score = excluded.ease_score,
            budget_score = excluded.budget_score,
            meal_prep_score = excluded.meal_prep_score,
            freezer_score = excluded.freezer_score,
            household_preference_score = excluded.household_preference_score,
            overall_score = excluded.overall_score,
            scoring_version = excluded.scoring_version,
            scored_at = CURRENT_TIMESTAMP
        """,
        (
            recipe_id, component_scores["pregnancy_safety_score"],
            component_scores["protein_score"], component_scores["iron_score"],
            _level_score(scores.get("Fiber")), component_scores["constipation_score"],
            _level_score(nutrition.get("omega3_level")),
            _level_score(nutrition.get("calcium_level")), component_scores["ease_score"],
            component_scores["budget_score"], component_scores["meal_prep_score"],
            component_scores["freezer_score"], component_scores["household_preference_score"],
            overall, f"ica-curator-{source_version}-scale20",
        ),
    )
    connection.execute(
        """
        INSERT INTO nutrition_estimates(
            recipe_id, protein_g, estimation_source, estimation_confidence, estimated_at
        ) VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(recipe_id) DO UPDATE SET
            protein_g = excluded.protein_g,
            estimation_source = excluded.estimation_source,
            estimation_confidence = excluded.estimation_confidence,
            estimated_at = excluded.estimated_at
        """,
        (
            recipe_id, nutrition.get("protein_g"),
            "ICA exact displayed protein; other imported nutrient values are relative levels only"
            if nutrition.get("protein_g") is not None
            else "ICA protein unavailable; relative keyword level retained in source assessment",
            "MEDIUM" if nutrition.get("protein_g") is not None else "LOW",
            generated_at,
        ),
    )
    assessment_details = {
        "nutrition": nutrition,
        "scores_1_to_5": scores,
        "output_lists": record.output_lists,
    }
    connection.execute(
        """
        INSERT INTO source_recipe_assessments(
            recipe_id, import_batch_id, assessor, assessment_version, raw_status,
            normalized_status, confidence, modification_notes, evidence_scope,
            details_json
        ) VALUES (?, ?, 'Swedish Pregnancy Recipe Curator', ?, ?, ?, 'LOW', ?, ?, ?)
        ON CONFLICT(recipe_id, import_batch_id, assessor) DO UPDATE SET
            assessment_version = excluded.assessment_version,
            raw_status = excluded.raw_status,
            normalized_status = excluded.normalized_status,
            confidence = excluded.confidence,
            modification_notes = excluded.modification_notes,
            evidence_scope = excluded.evidence_scope,
            details_json = excluded.details_json,
            created_at = CURRENT_TIMESTAMP
        """,
        (
            recipe_id, batch_id, source_version, record.pregnancy_safe_raw, status,
            record.modification_notes,
            "ICA title, URL, ingredients, time, difficulty, tags and keyword-derived screening; full instructions absent",
            json.dumps(assessment_details, ensure_ascii=False),
        ),
    )
    connection.execute("DELETE FROM recipe_ranked_lists WHERE recipe_id = ?", (recipe_id,))
    for output_list in record.output_lists:
        code, name = _list_parts(output_list)
        ranked_list_id = _upsert_ranked_list(connection, code, name, source_version)
        connection.execute(
            """
            INSERT INTO recipe_ranked_lists(recipe_id, ranked_list_id)
            VALUES (?, ?) ON CONFLICT DO NOTHING
            """,
            (recipe_id, ranked_list_id),
        )
    ingredient_text = " | ".join(record.ingredients)
    tag_text = " | ".join(record.tags)
    connection.execute("DELETE FROM recipe_search_fts WHERE recipe_id = ?", (recipe_id,))
    connection.execute(
        """
        INSERT INTO recipe_search_fts(
            recipe_id, title_zh, title_en, title_sv, description,
            ingredient_aliases, tags
        ) VALUES (?, '', '', ?, '', ?, ?)
        """,
        (recipe_id, record.title, ingredient_text, tag_text),
    )
    return recipe_id, len(record.ingredients), matched_count


def _apply_trailing_ranks(
    connection: sqlite3.Connection,
    path: Path,
    source_db_id: int,
    source_version: str,
) -> tuple[int, list[str]]:
    recipe_ids = {
        row["source_recipe_id"]: row["id"]
        for row in connection.execute(
            "SELECT id, source_recipe_id FROM recipes WHERE source_id = ?", (source_db_id,)
        )
    }
    current_list_id: int | None = None
    current_code: str | None = None
    current_rank = 0
    warnings: list[str] = []
    memberships = 0
    in_lists = False
    with path.open("r", encoding="utf-8-sig") as handle:
        for raw_line in handle:
            line = raw_line.rstrip("\r\n")
            if line.startswith("20 个输出列表（"):
                in_lists = True
                continue
            if not in_lists:
                continue
            heading = LIST_HEADING_RE.match(line)
            if heading:
                current_code = heading.group(1)
                current_list_id = _upsert_ranked_list(
                    connection, current_code, heading.group(2), source_version,
                    int(heading.group(3)),
                )
                current_rank = 0
                continue
            item = LIST_ITEM_RE.match(line)
            if item and current_list_id is not None:
                current_rank += 1
                recipe_id = recipe_ids.get(item.group(1))
                if recipe_id is None:
                    warnings.append(
                        f"Ranked list {current_code}: ICA ID {item.group(1)} was not imported"
                    )
                    continue
                connection.execute(
                    """
                    INSERT INTO recipe_ranked_lists(recipe_id, ranked_list_id, rank_position)
                    VALUES (?, ?, ?)
                    ON CONFLICT(recipe_id, ranked_list_id) DO UPDATE SET
                        rank_position = excluded.rank_position
                    """,
                    (recipe_id, current_list_id, current_rank),
                )
                memberships += 1
    return memberships, warnings


def import_ica_curated_txt(
    input_path: Path,
    database_path: Path = DEFAULT_DATABASE,
    *,
    force: bool = False,
    checkpoint_every: int = 250,
) -> ImportSummary:
    input_path = input_path.resolve()
    if not input_path.is_file():
        raise FileNotFoundError(input_path)
    header = parse_header(input_path)
    digest = sha256_file(input_path)
    source_version = "v1.0"
    declared = int(header.get("declared_recipe_count", 0))
    warnings: list[str] = []
    ingredients_inserted = 0
    ingredient_matches = 0
    parsed = 0
    with connect(database_path) as connection:
        connection.execute("PRAGMA synchronous = NORMAL")
        source_row = connection.execute(
            "SELECT id FROM recipe_sources WHERE source_code = 'ICA'"
        ).fetchone()
        if source_row is None:
            raise RuntimeError("ICA recipe source is missing; run the seed command first")
        source_db_id = int(source_row[0])
        existing = connection.execute(
            """
            SELECT * FROM import_batches WHERE source_id = ? AND content_sha256 = ?
            """,
            (source_db_id, digest),
        ).fetchone()
        if existing and existing["status"] == "COMPLETED" and not force:
            return ImportSummary(
                batch_id=int(existing["id"]), input_path=str(input_path), sha256=digest,
                declared_recipes=int(existing["declared_recipe_count"] or 0),
                parsed_recipes=int(existing["parsed_recipe_count"]),
                imported_recipes=int(existing["imported_recipe_count"]),
                ingredients_inserted=connection.execute(
                    """
                    SELECT COUNT(*) FROM recipe_ingredients ri JOIN recipes r ON r.id = ri.recipe_id
                    WHERE r.import_batch_id = ?
                    """,
                    (existing["id"],),
                ).fetchone()[0],
                ingredient_matches=connection.execute(
                    """
                    SELECT COUNT(*) FROM recipe_ingredients ri JOIN recipes r ON r.id = ri.recipe_id
                    WHERE r.import_batch_id = ? AND ri.ingredient_id IS NOT NULL
                    """,
                    (existing["id"],),
                ).fetchone()[0],
                fts_rows=connection.execute(
                    "SELECT COUNT(*) FROM recipe_search_fts WHERE recipe_id IN (SELECT id FROM recipes WHERE import_batch_id = ?)",
                    (existing["id"],),
                ).fetchone()[0],
                ranked_lists=connection.execute("SELECT COUNT(*) FROM ranked_lists").fetchone()[0],
                ranked_memberships=connection.execute(
                    """
                    SELECT COUNT(*) FROM recipe_ranked_lists rrl
                    JOIN recipes r ON r.id = rrl.recipe_id WHERE r.import_batch_id = ?
                    """,
                    (existing["id"],),
                ).fetchone()[0],
                warnings=tuple(json.loads(existing["warnings_json"])),
                skipped_existing_batch=True,
            )
        if existing:
            batch_id = int(existing["id"])
            connection.execute(
                """
                UPDATE import_batches SET status = 'RUNNING', parsed_recipe_count = 0,
                    imported_recipe_count = 0, checkpoint_json = '{}', warnings_json = '[]',
                    started_at = CURRENT_TIMESTAMP, finished_at = NULL
                WHERE id = ?
                """,
                (batch_id,),
            )
        else:
            cursor = connection.execute(
                """
                INSERT INTO import_batches(
                    source_id, input_path, content_sha256, input_size_bytes,
                    source_generated_at, declared_recipe_count, status
                ) VALUES (?, ?, ?, ?, ?, ?, 'RUNNING')
                """,
                (
                    source_db_id, str(input_path), digest, input_path.stat().st_size,
                    header.get("generated_at"), declared or None,
                ),
            )
            batch_id = int(cursor.lastrowid)
        connection.commit()
        alias_pattern, alias_to_id = _ingredient_alias_matcher(connection)
        try:
            with input_path.open("r", encoding="utf-8-sig") as handle:
                for record in iter_ica_records(handle):
                    parsed += 1
                    _, ingredient_count, matched_count = _upsert_recipe(
                        connection, source_db_id, batch_id, record,
                        header.get("generated_at"), source_version,
                        alias_pattern, alias_to_id,
                    )
                    ingredients_inserted += ingredient_count
                    ingredient_matches += matched_count
                    if parsed % checkpoint_every == 0:
                        connection.execute(
                            """
                            UPDATE import_batches SET parsed_recipe_count = ?,
                                imported_recipe_count = ?, checkpoint_json = ?
                            WHERE id = ?
                            """,
                            (
                                parsed, parsed,
                                json.dumps({"last_ordinal": record.ordinal, "last_ica_id": record.source_id}),
                                batch_id,
                            ),
                        )
                        connection.commit()
            if declared and parsed != declared:
                warnings.append(f"Header declared {declared} recipes but parser found {parsed}")
            ranked_memberships, rank_warnings = _apply_trailing_ranks(
                connection, input_path, source_db_id, source_version
            )
            warnings.extend(rank_warnings[:100])
            ranked_lists = int(connection.execute("SELECT COUNT(*) FROM ranked_lists").fetchone()[0])
            connection.execute(
                """
                UPDATE import_batches SET parsed_recipe_count = ?, imported_recipe_count = ?,
                    status = 'COMPLETED', checkpoint_json = ?, warnings_json = ?,
                    finished_at = CURRENT_TIMESTAMP
                WHERE id = ?
                """,
                (
                    parsed, parsed,
                    json.dumps({"last_ordinal": parsed, "complete": True}),
                    json.dumps(warnings, ensure_ascii=False), batch_id,
                ),
            )
            connection.commit()
        except Exception as error:
            connection.rollback()
            committed_count = int(connection.execute(
                "SELECT COUNT(*) FROM recipes WHERE import_batch_id = ?", (batch_id,)
            ).fetchone()[0])
            connection.execute(
                """
                UPDATE import_batches SET status = 'FAILED', parsed_recipe_count = ?,
                    imported_recipe_count = ?, warnings_json = ?, finished_at = CURRENT_TIMESTAMP
                WHERE id = ?
                """,
                (
                    parsed, committed_count,
                    json.dumps([str(error)], ensure_ascii=False), batch_id,
                ),
            )
            connection.commit()
            raise
        fts_rows = int(connection.execute(
            "SELECT COUNT(*) FROM recipe_search_fts WHERE recipe_id IN (SELECT id FROM recipes WHERE import_batch_id = ?)",
            (batch_id,),
        ).fetchone()[0])
    return ImportSummary(
        batch_id=batch_id, input_path=str(input_path), sha256=digest,
        declared_recipes=declared, parsed_recipes=parsed, imported_recipes=parsed,
        ingredients_inserted=ingredients_inserted, ingredient_matches=ingredient_matches,
        fts_rows=fts_rows, ranked_lists=ranked_lists,
        ranked_memberships=ranked_memberships, warnings=tuple(warnings),
    )
