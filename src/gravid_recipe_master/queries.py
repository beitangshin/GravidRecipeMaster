from __future__ import annotations

import sqlite3
from typing import Any, Iterable


SAFE_STATUSES = ("SAFE", "SAFE_WITH_MODIFICATION")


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

