"""Ported from godot/scripts/planner_repository.gd, keyed by session_id so
multiple anonymous browser sessions share one backend without seeing each
other's data.
"""
import datetime
import math
from typing import Any

from .. import db
from . import recipe_repository

MEAL_SLOTS = ["BREAKFAST", "LUNCH", "DINNER"]

_SCHEMA = """
CREATE TABLE IF NOT EXISTS menu_plans(
  id INTEGER PRIMARY KEY, session_id TEXT NOT NULL, name TEXT NOT NULL,
  start_date TEXT NOT NULL, end_date TEXT NOT NULL, adults INTEGER NOT NULL DEFAULT 2,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE(session_id, start_date)
);
CREATE TABLE IF NOT EXISTS menu_plan_items(
  id INTEGER PRIMARY KEY,
  menu_plan_id INTEGER NOT NULL REFERENCES menu_plans(id) ON DELETE CASCADE,
  recipe_id INTEGER NOT NULL, meal_date TEXT NOT NULL,
  meal_slot TEXT NOT NULL CHECK(meal_slot IN ('BREAKFAST','LUNCH','DINNER')),
  servings REAL NOT NULL DEFAULT 2,
  UNIQUE(menu_plan_id, meal_date, meal_slot)
);
CREATE TABLE IF NOT EXISTS favorite_recipes(
  id INTEGER PRIMARY KEY, session_id TEXT NOT NULL, recipe_id INTEGER NOT NULL,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE(session_id, recipe_id)
);
CREATE TABLE IF NOT EXISTS recipe_search_history(
  id INTEGER PRIMARY KEY, session_id TEXT NOT NULL, query TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS shopping_lists(
  id INTEGER PRIMARY KEY,
  menu_plan_id INTEGER NOT NULL UNIQUE REFERENCES menu_plans(id) ON DELETE CASCADE,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS shopping_list_items(
  id INTEGER PRIMARY KEY,
  shopping_list_id INTEGER NOT NULL REFERENCES shopping_lists(id) ON DELETE CASCADE,
  item_key TEXT NOT NULL, display_name TEXT NOT NULL, department TEXT NOT NULL,
  recipe_references_json TEXT NOT NULL DEFAULT '[]', checked INTEGER NOT NULL DEFAULT 0,
  UNIQUE(shopping_list_id, item_key)
);
CREATE TABLE IF NOT EXISTS assistant_state(
  session_id TEXT PRIMARY KEY, history_json TEXT NOT NULL DEFAULT '[]',
  memory_json TEXT NOT NULL DEFAULT '{}', updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
"""


def ensure_schema() -> None:
    with db.planner_db() as conn:
        conn.executescript(_SCHEMA)


def current_week_start() -> str:
    today = datetime.date.today()
    monday = today - datetime.timedelta(days=today.weekday())
    return monday.isoformat()


def date_for_offset(week_start: str, day_offset: int) -> str:
    start = datetime.date.fromisoformat(week_start)
    return (start + datetime.timedelta(days=day_offset)).isoformat()


def ensure_week(session_id: str, week_start: str, name: str = "我的周食谱") -> dict[str, Any]:
    end_date = date_for_offset(week_start, 6)
    with db.planner_db() as conn:
        conn.execute(
            """
            INSERT INTO menu_plans(session_id, name, start_date, end_date) VALUES (?, ?, ?, ?)
            ON CONFLICT(session_id, start_date) DO UPDATE SET updated_at = CURRENT_TIMESTAMP
            """,
            [session_id, name, week_start, end_date],
        )
        row = conn.execute(
            "SELECT id, name, start_date, end_date, adults FROM menu_plans WHERE session_id = ? AND start_date = ?",
            [session_id, week_start],
        ).fetchone()
        return {"ok": True, "plan": dict(row)}


def week_plan(session_id: str, week_start: str) -> dict[str, Any]:
    ensured = ensure_week(session_id, week_start)
    plan = ensured["plan"]
    with db.planner_db() as conn:
        rows = conn.execute(
            """
            SELECT id, recipe_id, meal_date, meal_slot, servings FROM menu_plan_items
            WHERE menu_plan_id = ?
            ORDER BY meal_date, CASE meal_slot WHEN 'BREAKFAST' THEN 1 WHEN 'LUNCH' THEN 2 ELSE 3 END
            """,
            [plan["id"]],
        ).fetchall()
    items = []
    for row in rows:
        item = dict(row)
        item["recipe"] = recipe_repository.recipe_summary(item["recipe_id"])
        items.append(item)
    return {"ok": True, "plan": plan, "items": items}


def set_meal(session_id: str, week_start: str, meal_date: str, meal_slot: str, recipe_id: int, servings: float = 2.0) -> dict[str, Any]:
    if meal_slot not in MEAL_SLOTS:
        return {"ok": False, "error": "无效餐次"}
    if recipe_id <= 0 or not recipe_repository.recipe_summary(recipe_id):
        return {"ok": False, "error": "菜谱不存在或不适合加入孕期周食谱"}
    ensured = ensure_week(session_id, week_start)
    plan = ensured["plan"]
    if not (week_start <= meal_date <= plan["end_date"]):
        return {"ok": False, "error": "餐次日期不在当前周"}
    with db.planner_db() as conn:
        conn.execute(
            """
            INSERT INTO menu_plan_items(menu_plan_id, recipe_id, meal_date, meal_slot, servings)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(menu_plan_id, meal_date, meal_slot) DO UPDATE SET
              recipe_id = excluded.recipe_id, servings = excluded.servings
            """,
            [plan["id"], recipe_id, meal_date, meal_slot, max(0.5, servings)],
        )
    return {"ok": True, "recipe_id": recipe_id, "meal_date": meal_date, "meal_slot": meal_slot}


def remove_meal(session_id: str, week_start: str, meal_date: str, meal_slot: str) -> dict[str, Any]:
    ensured = ensure_week(session_id, week_start)
    plan = ensured["plan"]
    with db.planner_db() as conn:
        conn.execute(
            "DELETE FROM menu_plan_items WHERE menu_plan_id = ? AND meal_date = ? AND meal_slot = ?",
            [plan["id"], meal_date, meal_slot],
        )
    return {"ok": True}


def clear_week(session_id: str, week_start: str) -> dict[str, Any]:
    ensured = ensure_week(session_id, week_start)
    plan = ensured["plan"]
    with db.planner_db() as conn:
        conn.execute("DELETE FROM menu_plan_items WHERE menu_plan_id = ?", [plan["id"]])
    return {"ok": True}


def is_favorite(session_id: str, recipe_id: int) -> bool:
    with db.planner_db() as conn:
        row = conn.execute(
            "SELECT id FROM favorite_recipes WHERE session_id = ? AND recipe_id = ?",
            [session_id, recipe_id],
        ).fetchone()
        return row is not None


def add_favorite(session_id: str, recipe_id: int) -> dict[str, Any]:
    if not recipe_repository.recipe_summary(recipe_id):
        return {"ok": False, "error": "菜谱不存在，无法收藏"}
    with db.planner_db() as conn:
        conn.execute(
            "INSERT OR IGNORE INTO favorite_recipes(session_id, recipe_id) VALUES (?, ?)",
            [session_id, recipe_id],
        )
    return {"ok": True, "recipe_id": recipe_id, "favorite": True}


def remove_favorite(session_id: str, recipe_id: int) -> dict[str, Any]:
    with db.planner_db() as conn:
        conn.execute(
            "DELETE FROM favorite_recipes WHERE session_id = ? AND recipe_id = ?",
            [session_id, recipe_id],
        )
    return {"ok": True, "recipe_id": recipe_id, "favorite": False}


def toggle_favorite(session_id: str, recipe_id: int) -> dict[str, Any]:
    return remove_favorite(session_id, recipe_id) if is_favorite(session_id, recipe_id) else add_favorite(session_id, recipe_id)


def list_favorites(session_id: str, page: int = 0, page_size: int = 20) -> dict[str, Any]:
    with db.planner_db() as conn:
        total = conn.execute(
            "SELECT COUNT(*) AS c FROM favorite_recipes WHERE session_id = ?", [session_id]
        ).fetchone()["c"]
        page_count = max(1, math.ceil(total / page_size))
        page = max(0, min(page, page_count - 1))
        rows = conn.execute(
            "SELECT recipe_id FROM favorite_recipes WHERE session_id = ? ORDER BY created_at DESC LIMIT ? OFFSET ?",
            [session_id, page_size, page * page_size],
        ).fetchall()
    items = [recipe_repository.recipe_summary(row["recipe_id"]) for row in rows]
    items = [item for item in items if item]
    return {"ok": True, "items": items, "total": total, "page": page, "page_count": page_count, "summary": "我的收藏"}


def favorite_ids_among(session_id: str, recipe_ids: list[int]) -> list[int]:
    if not recipe_ids:
        return []
    with db.planner_db() as conn:
        placeholders = ",".join(["?"] * len(recipe_ids))
        rows = conn.execute(
            f"SELECT recipe_id FROM favorite_recipes WHERE session_id = ? AND recipe_id IN ({placeholders})",
            [session_id, *recipe_ids],
        ).fetchall()
        return [row["recipe_id"] for row in rows]


def record_search(session_id: str, query: str) -> None:
    clean_query = query.strip()
    if not clean_query:
        return
    with db.planner_db() as conn:
        conn.execute(
            "DELETE FROM recipe_search_history WHERE session_id = ? AND query = ?",
            [session_id, clean_query],
        )
        conn.execute(
            "INSERT INTO recipe_search_history(session_id, query) VALUES (?, ?)",
            [session_id, clean_query],
        )
        conn.execute(
            """
            DELETE FROM recipe_search_history WHERE session_id = ? AND id NOT IN (
              SELECT id FROM recipe_search_history WHERE session_id = ? ORDER BY created_at DESC LIMIT 12
            )
            """,
            [session_id, session_id],
        )


_DEPARTMENTS = {
    "VEGETABLES": "果蔬", "FRUIT": "果蔬", "MEAT": "肉类", "SEAFOOD": "鱼和海鲜",
    "DAIRY": "乳品和无乳糖", "GRAINS": "干货", "LEGUMES": "干货", "NUTS_SEEDS": "干货",
    "CONDIMENTS": "调味料", "SPICES": "调味料",
}


def generate_shopping_list(session_id: str, week_start: str) -> dict[str, Any]:
    week = week_plan(session_id, week_start)
    plan = week["plan"]
    aggregated: dict[str, dict[str, Any]] = {}
    for plan_item in week["items"]:
        details = recipe_repository.recipe_details(plan_item["recipe_id"])
        if not details.get("ok"):
            continue
        title = details["recipe"].get("title_zh") or details["recipe"].get("title_sv") or "未命名食谱"
        for ingredient in details["ingredients"]:
            display_name = ingredient.get("chinese_simplified") or ingredient.get("original_text") or "未知食材"
            department = _DEPARTMENTS.get((ingredient.get("category") or ""), "其他")
            key = f"{department}::{display_name}"
            entry = aggregated.setdefault(key, {
                "display_name": display_name, "department": department,
                "original_text": ingredient.get("original_text", ""),
                "recipe_references": [],
            })
            if title not in entry["recipe_references"]:
                entry["recipe_references"].append(title)
    with db.planner_db() as conn:
        conn.execute("INSERT OR IGNORE INTO shopping_lists(menu_plan_id) VALUES (?)", [plan["id"]])
        list_row = conn.execute(
            "SELECT id FROM shopping_lists WHERE menu_plan_id = ?", [plan["id"]]
        ).fetchone()
        list_id = list_row["id"]
        conn.execute("DELETE FROM shopping_list_items WHERE shopping_list_id = ?", [list_id])
        for index, (key, entry) in enumerate(aggregated.items()):
            conn.execute(
                """
                INSERT INTO shopping_list_items(shopping_list_id, item_key, display_name, department, recipe_references_json)
                VALUES (?, ?, ?, ?, ?)
                """,
                [list_id, key, entry["display_name"], entry["department"],
                 __import__("json").dumps(entry["recipe_references"], ensure_ascii=False)],
            )
    result = shopping_list(session_id, week_start)
    result["generated"] = True
    return result


def shopping_list(session_id: str, week_start: str) -> dict[str, Any]:
    with db.planner_db() as conn:
        plan_row = conn.execute(
            "SELECT id FROM menu_plans WHERE session_id = ? AND start_date = ?",
            [session_id, week_start],
        ).fetchone()
        if plan_row is None:
            return {"ok": True, "items": []}
        list_row = conn.execute(
            "SELECT id FROM shopping_lists WHERE menu_plan_id = ?", [plan_row["id"]]
        ).fetchone()
        if list_row is None:
            return {"ok": True, "items": []}
        rows = conn.execute(
            "SELECT id, display_name, department, recipe_references_json, checked FROM shopping_list_items WHERE shopping_list_id = ? ORDER BY department, display_name",
            [list_row["id"]],
        ).fetchall()
    import json as _json
    items = []
    for row in rows:
        item = dict(row)
        item["recipe_references"] = _json.loads(item.pop("recipe_references_json") or "[]")
        items.append(item)
    return {"ok": True, "items": items}


def toggle_shopping_item(item_id: int, checked: bool) -> dict[str, Any]:
    with db.planner_db() as conn:
        conn.execute("UPDATE shopping_list_items SET checked = ? WHERE id = ?", [int(checked), item_id])
    return {"ok": True}


def recent_searches(session_id: str, limit: int = 8) -> list[str]:
    with db.planner_db() as conn:
        rows = conn.execute(
            "SELECT query FROM recipe_search_history WHERE session_id = ? ORDER BY created_at DESC LIMIT ?",
            [session_id, limit],
        ).fetchall()
        return [row["query"] for row in rows]


def load_assistant_state(session_id: str) -> dict[str, Any]:
    import json as _json
    with db.planner_db() as conn:
        row = conn.execute(
            "SELECT history_json, memory_json FROM assistant_state WHERE session_id = ?",
            [session_id],
        ).fetchone()
    if row is None:
        return {"history": [], "memory": {}}
    return {"history": _json.loads(row["history_json"]), "memory": _json.loads(row["memory_json"])}


def save_assistant_state(session_id: str, history: list[dict], memory: dict) -> None:
    import json as _json
    with db.planner_db() as conn:
        conn.execute(
            """
            INSERT INTO assistant_state(session_id, history_json, memory_json) VALUES (?, ?, ?)
            ON CONFLICT(session_id) DO UPDATE SET
              history_json = excluded.history_json, memory_json = excluded.memory_json,
              updated_at = CURRENT_TIMESTAMP
            """,
            [session_id, _json.dumps(history, ensure_ascii=False), _json.dumps(memory, ensure_ascii=False)],
        )


def clear_assistant_state(session_id: str) -> None:
    with db.planner_db() as conn:
        conn.execute("DELETE FROM assistant_state WHERE session_id = ?", [session_id])
