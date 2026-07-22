from __future__ import annotations

import sqlite3
from typing import Any, Iterable


SAFE_STATUSES = ("SAFE", "SAFE_WITH_MODIFICATION")


def _fts_literal_query(value: str) -> str:
    tokens = [token for token in value.split() if token]
    return " AND ".join(f'"{token.replace(chr(34), chr(34) * 2)}"' for token in tokens)


def search_recipes(
    connection: sqlite3.Connection,
    query: str = "",
    *,
    status: str | None = None,
    main_protein: str | None = None,
    max_minutes: int | None = None,
    list_code: str | None = None,
    limit: int = 20,
) -> list[dict[str, Any]]:
    """Parameterized basic search over titles, original ingredients and tags."""
    if limit < 1 or limit > 500:
        raise ValueError("limit must be between 1 and 500")
    parameters: list[Any] = []
    joins = ["LEFT JOIN recipe_scores rs ON rs.recipe_id = r.id"]
    conditions: list[str] = []
    rank_expression = "0.0"
    normalized_query = query.strip()
    if normalized_query:
        joins.insert(
            0,
            "JOIN recipe_search_fts fts ON CAST(fts.recipe_id AS INTEGER) = r.id",
        )
        conditions.append("recipe_search_fts MATCH ?")
        parameters.append(_fts_literal_query(normalized_query))
        rank_expression = "bm25(recipe_search_fts)"
    if list_code:
        joins.extend(
            [
                "JOIN recipe_ranked_lists rrl ON rrl.recipe_id = r.id",
                "JOIN ranked_lists rl ON rl.id = rrl.ranked_list_id",
            ]
        )
        conditions.append("rl.list_code = ?")
        parameters.append(list_code.zfill(2))
    if status:
        conditions.append("r.pregnancy_status = ?")
        parameters.append(status)
    if main_protein:
        conditions.append("r.main_protein = ?")
        parameters.append(main_protein)
    if max_minutes is not None:
        conditions.append("r.total_minutes <= ?")
        parameters.append(max_minutes)
    where = " WHERE " + " AND ".join(conditions) if conditions else ""
    sql = f"""
        SELECT r.id, r.source_recipe_id, r.title_sv, r.title_en, r.title_zh,
               r.canonical_url, r.main_protein, r.total_minutes,
               r.pregnancy_status, r.required_modifications_json,
               r.safety_confidence, r.human_reviewed,
               rs.protein_score, rs.iron_score, rs.fiber_score,
               rs.constipation_score, rs.overall_score,
               {rank_expression} AS search_rank
        FROM recipes r
        {' '.join(joins)}
        {where}
        ORDER BY search_rank ASC, rs.overall_score DESC NULLS LAST, r.id
        LIMIT ?
    """
    parameters.append(limit)
    rows = connection.execute(sql, parameters).fetchall()
    results: list[dict[str, Any]] = []
    for row in rows:
        record = dict(row)
        try:
            import json
            record["required_modifications"] = json.loads(
                record.pop("required_modifications_json")
            )
        except (TypeError, json.JSONDecodeError):
            record["required_modifications"] = []
        record["human_reviewed"] = bool(record["human_reviewed"])
        results.append(record)
    return results


def safe_beef_high_iron_fiber(
    connection: sqlite3.Connection, limit: int = 20
) -> list[sqlite3.Row]:
    return connection.execute(
        """
        SELECT r.*, s.iron_score, s.constipation_score, s.overall_score
        FROM recipes r JOIN recipe_scores s ON s.recipe_id = r.id
        WHERE r.pregnancy_status IN (?, ?)
          AND r.main_protein = ?
          AND s.iron_score >= ? AND s.constipation_score >= ?
        ORDER BY s.overall_score DESC LIMIT ?
        """,
        (*SAFE_STATUSES, "beef", 60, 60, limit),
    ).fetchall()


def safe_fish_or_shrimp(
    connection: sqlite3.Connection, limit: int = 20
) -> list[sqlite3.Row]:
    return connection.execute(
        """
        SELECT r.*, s.iron_score, s.omega3_score, s.constipation_score, s.overall_score
        FROM recipes r JOIN recipe_scores s ON s.recipe_id = r.id
        WHERE r.pregnancy_status IN (?, ?)
          AND r.main_protein IN ('fish', 'shrimp', 'seafood')
          AND (s.iron_score >= ? OR s.omega3_score >= ?)
          AND s.constipation_score >= ?
        ORDER BY s.overall_score DESC LIMIT ?
        """,
        (*SAFE_STATUSES, 60, 60, 60, limit),
    ).fetchall()


def low_bloating(connection: sqlite3.Connection, limit: int = 20) -> list[sqlite3.Row]:
    return connection.execute(
        """
        SELECT r.*, s.low_bloating_score, s.overall_score
        FROM recipes r JOIN recipe_scores s ON s.recipe_id = r.id
        WHERE r.pregnancy_status IN (?, ?) AND s.low_bloating_score >= ?
        ORDER BY s.low_bloating_score DESC, s.overall_score DESC LIMIT ?
        """,
        (*SAFE_STATUSES, 70, limit),
    ).fetchall()


def lactose_free_or_adaptable(
    connection: sqlite3.Connection, limit: int = 20
) -> list[sqlite3.Row]:
    return connection.execute(
        """
        SELECT r.*, s.overall_score
        FROM recipes r LEFT JOIN recipe_scores s ON s.recipe_id = r.id
        WHERE r.pregnancy_status IN (?, ?)
          AND (r.contains_lactose = 0 OR r.required_modifications_json LIKE ?)
        ORDER BY s.overall_score DESC NULLS LAST LIMIT ?
        """,
        (*SAFE_STATUSES, "%laktosfri%", limit),
    ).fetchall()


def under_minutes(
    connection: sqlite3.Connection, minutes: int = 30, limit: int = 20
) -> list[sqlite3.Row]:
    return connection.execute(
        """
        SELECT r.*, s.overall_score
        FROM recipes r LEFT JOIN recipe_scores s ON s.recipe_id = r.id
        WHERE r.pregnancy_status IN (?, ?) AND r.total_minutes <= ?
        ORDER BY s.overall_score DESC NULLS LAST, r.total_minutes LIMIT ?
        """,
        (*SAFE_STATUSES, minutes, limit),
    ).fetchall()


def freezer_friendly(
    connection: sqlite3.Connection, limit: int = 20
) -> list[sqlite3.Row]:
    return connection.execute(
        """
        SELECT r.*, s.freezer_score, s.overall_score
        FROM recipes r JOIN recipe_scores s ON s.recipe_id = r.id
        WHERE r.pregnancy_status IN (?, ?) AND s.freezer_score >= ?
        ORDER BY s.freezer_score DESC, s.overall_score DESC LIMIT ?
        """,
        (*SAFE_STATUSES, 70, limit),
    ).fetchall()


def using_pantry(
    connection: sqlite3.Connection, pantry_ids: Iterable[int], limit: int = 20
) -> list[sqlite3.Row]:
    ids = tuple(pantry_ids)
    if not ids:
        return []
    placeholders = ",".join("?" for _ in ids)
    sql = f"""
        SELECT r.*, COUNT(DISTINCT ri.ingredient_id) AS pantry_matches
        FROM recipes r
        JOIN recipe_ingredients ri ON ri.recipe_id = r.id
        WHERE r.pregnancy_status IN (?, ?)
          AND ri.ingredient_id IN ({placeholders})
        GROUP BY r.id
        ORDER BY pantry_matches DESC, r.id
        LIMIT ?
    """
    return connection.execute(sql, (*SAFE_STATUSES, *ids, limit)).fetchall()
