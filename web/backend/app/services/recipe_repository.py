"""Ported from godot/scripts/sqlite_repository.gd - same SQL, same rules.

This is the "core algorithm" layer: it never leaves the backend process.
"""
import json
import math
import re
from typing import Any

from .. import db

_TERM_ALIASES = {
    "补铁": ["iron-rich", "high iron", "järnrik", "mycket järn"],
    "高铁": ["iron-rich", "high iron", "järnrik", "mycket järn"],
    "高蛋白": ["high protein", "proteinrik", "mycket protein"],
    "高纤维": ["high fiber", "high fibre", "fiberrik", "mycket fiber"],
}

_GOAL_DEFINITIONS = [
    (["补铁", "高铁", "iron-rich", "high iron", "järnrik", "mycket järn"], "iron_score", 60, "铁评分 ≥ 60"),
    (["高蛋白", "high protein", "proteinrik", "mycket protein"], "protein_score", 70, "蛋白评分 ≥ 70"),
    (["高纤维", "high fiber", "high fibre", "fiberrik", "mycket fiber"], "fiber_score", 60, "纤维评分 ≥ 60"),
    (["便秘友好", "缓解便秘", "不容易便秘", "防便秘", "通便", "constipation"], "constipation_score", 70, "便秘友好评分 ≥ 70"),
    (["低胀气", "少胀气", "不易胀气", "low bloating", "low-bloating"], "low_bloating_score", 70, "低胀气评分 ≥ 70"),
    (["补钙", "高钙", "calcium-rich", "high calcium", "kalciumrik"], "calcium_score", 60, "钙评分 ≥ 60"),
    (["omega-3", "omega3", "欧米伽3", "奥米加3"], "omega3_score", 60, "Omega-3 评分 ≥ 60"),
    (["简单", "容易", "易做", "新手", "easy", "lättlagad", "enkelt"], "ease_score", 70, "易做评分 ≥ 70"),
    (["省钱", "便宜", "预算友好", "budget", "billig", "prisvärd"], "budget_score", 70, "预算评分 ≥ 70"),
    (["备餐", "提前准备", "meal prep", "matlåda"], "meal_prep_score", 70, "备餐评分 ≥ 70"),
    (["可冷冻", "冷冻友好", "freezer friendly", "frysvänlig", "går att frysa"], "freezer_score", 70, "冷冻评分 ≥ 70"),
]

_DIET_DEFINITIONS = [
    (["无乳糖", "不含乳糖", "乳糖不耐", "lactose-free", "lactose free", "laktosfria", "laktosfri"], "contains_lactose", "无乳糖"),
    (["无奶", "不含奶", "不含乳制品", "dairy-free", "dairy free"], "contains_dairy", "不含乳制品"),
    (["无麸质", "不含麸质", "gluten-free", "gluten free"], "contains_gluten", "无麸质"),
    (["无蛋", "不含鸡蛋", "egg-free", "egg free"], "contains_egg", "不含鸡蛋"),
    (["无坚果", "不含坚果", "nut-free", "nut free"], "contains_nuts", "不含坚果"),
    (["无酒精", "不含酒精", "alcohol-free", "alcohol free"], "contains_alcohol", "不含酒精"),
]

_PROTEIN_DEFINITIONS = [
    ("beef", "牛肉", ["牛肉", "牛排", "beef", "nötkött", "nötfärs"]),
    ("chicken", "鸡肉", ["鸡肉", "鸡胸", "chicken", "kyckling"]),
    ("pork", "猪肉", ["猪肉", "pork", "fläsk"]),
    ("shrimp", "虾", ["虾仁", "虾", "shrimp", "räkor"]),
    ("fish", "鱼类", ["鱼类", "鱼肉", "fish"]),
    ("lamb", "羊肉", ["羊肉", "lamb", "lamm"]),
    ("egg", "鸡蛋", ["鸡蛋料理", "蛋料理", "egg dish", "ägg"]),
    ("tofu_tempeh", "豆腐", ["豆腐", "tofu", "tempeh"]),
    ("legumes", "豆类", ["豆类", "legumes", "baljväxter"]),
]

_STOPWORDS = [
    "我想找", "我想吃", "想吃", "帮我找", "请找", "来点", "有没有", "适合我的",
    "适合", "孕期", "孕妇", "安全", "推荐", "食谱", "菜谱", "菜单", "料理", "菜", "又",
    "以内", "内", "左右", "最好", "比较", "一些", "一个", "一道", "的", "和", "或",
    "please", "find", "show", "recipe", "recipes", "with", "for", "me", "under",
    "pregnancy-safe", "pregnancy safe", "pregnant", "suitable",
    "visa", "ica-recept", "recept", "med", "mig", "för", "och", "under", "gravidvänlig", "gravida",
]


def _contains_any(text: str, terms: list[str]) -> bool:
    return any(term in text for term in terms)


def _remove_terms(text: str, terms: list[str]) -> str:
    for term in terms:
        text = text.replace(term, " ")
    return text


def _like_pattern(term: str) -> str:
    escaped = term.replace("!", "!!").replace("%", "!%").replace("_", "!_")
    return f"%{escaped}%"


def _parse_recipe_query(conn, query: str) -> dict[str, Any]:
    working = query.strip().lower()
    conditions: list[str] = []
    bindings: list[Any] = []
    goal_conditions: list[str] = []
    goal_bindings: list[Any] = []
    text_terms: list[str] = []
    descriptions: list[str] = []
    sort_fields: list[str] = []

    for terms, column, threshold, label in _GOAL_DEFINITIONS:
        if _contains_any(working, terms):
            goal_conditions.append(f"scores.{column} >= ?")
            goal_bindings.append(threshold)
            descriptions.append(label)
            sort_fields.append(f"scores.{column} DESC")
            working = _remove_terms(working, terms)

    for terms, column, label in _DIET_DEFINITIONS:
        if _contains_any(working, terms):
            conditions.append(f"r.{column} = 0")
            descriptions.append(label)
            working = _remove_terms(working, terms)

    selected_proteins = []
    for code, label, terms in _PROTEIN_DEFINITIONS:
        if _contains_any(working, terms):
            selected_proteins.append(code)
            descriptions.append(label)
            working = _remove_terms(working, terms)
    if selected_proteins:
        placeholders = ",".join(["?"] * len(selected_proteins))
        conditions.append(f"r.main_protein IN ({placeholders})")
        bindings.extend(selected_proteins)

    minute_match = re.search(r"(\d+)\s*(分钟|minutes?|minuter|min)", working)
    if minute_match:
        minutes = int(minute_match.group(1))
        conditions.append("r.total_minutes IS NOT NULL AND r.total_minutes <= ?")
        bindings.append(minutes)
        descriptions.append(f"≤ {minutes} 分钟")
        working = working.replace(minute_match.group(0), " ")
    elif _contains_any(working, ["快手", "快速", "quick"]):
        conditions.append("r.total_minutes IS NOT NULL AND r.total_minutes <= ?")
        bindings.append(30)
        descriptions.append("≤ 30 分钟")
        working = _remove_terms(working, ["快手", "快速", "quick"])

    for separator in ["，", ",", "、", "/", "|", "+", "：", ":", "。", "."]:
        working = working.replace(separator, " ")

    ingredient_rows = conn.execute(
        """
        SELECT i.chinese_simplified AS chinese, i.english AS english,
               i.swedish AS swedish, i.ica_search_term AS ica_search_term
        FROM ingredients i WHERE i.chinese_simplified != ''
        """
    ).fetchall()
    for row in ingredient_rows:
        chinese = (row["chinese"] or "").strip()
        if chinese and chinese in working:
            working = working.replace(chinese, " ")
            # Use every known name variant (plain Swedish word, English, and
            # the more specific ICA search term) as OR alternatives rather
            # than requiring one exact qualified phrase - e.g. "土豆" maps to
            # ica_search_term "fast potatis", but real recipe text usually
            # just says "potatis"/"potatisar"; requiring the full qualified
            # phrase silently zeroed out real matches.
            words: set[str] = set()
            for field in (row["swedish"], row["english"], row["ica_search_term"]):
                for word in (field or "").strip().lower().split():
                    if word:
                        words.add(word)
            if words:
                text_terms.append(sorted(words))
            if chinese not in descriptions:
                descriptions.append(chinese)

    working = _remove_terms(working, _STOPWORDS)
    for token in working.split():
        token = token.strip()
        # Ported from _add_term in sqlite_repository.gd: single leftover
        # characters (particles like 点/的/了 not caught by _STOPWORDS)
        # must not become required exact-match text_terms - they'd almost
        # never appear in a Swedish recipe title/description/ingredient,
        # silently collapsing real matches to zero results.
        if len(token) >= 2:
            text_terms.append([token])
            if token not in descriptions:
                descriptions.append(token)

    summary = " · ".join(descriptions) if descriptions else "孕期可用"
    sort = ", ".join(sort_fields) if sort_fields else "scores.overall_score DESC"
    return {
        "conditions": conditions, "bindings": bindings,
        "goal_conditions": goal_conditions, "goal_bindings": goal_bindings,
        "text_terms": text_terms, "summary": summary, "sort": sort,
    }


_FTS_WORD_RE = re.compile(r"[^\w]+", re.UNICODE)


def _fts_prefix_token(word: str) -> str | None:
    cleaned = _FTS_WORD_RE.sub("", word)
    if not cleaned:
        return None
    return f'"{cleaned}"*'


def _build_fts_query(concepts: list[list[str]]) -> str:
    """Build a recipe_search_fts MATCH expression: each concept becomes an
    OR-group of prefix-matched synonym words, concepts are ANDed together.
    Using FTS5's own tokenizer + prefix matching (instead of hand-rolled
    substring LIKE checks) means word inflections (potatis/potatisar) and
    partial matches work without requiring one exact qualified phrase."""
    groups = []
    for words in concepts:
        tokens = [t for t in (_fts_prefix_token(w) for w in words) if t]
        if tokens:
            groups.append("(" + " OR ".join(tokens) + ")")
    return " AND ".join(groups)


def search_recipes(query: str, page: int, page_size: int) -> dict[str, Any]:
    with db.recipe_db() as conn:
        parsed = _parse_recipe_query(conn, query)
        hard_conditions = ["r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')"] + parsed["conditions"]
        conditions = hard_conditions + parsed["goal_conditions"]
        bindings = list(parsed["bindings"]) + list(parsed["goal_bindings"])

        base_join = """
            FROM recipes r
            JOIN recipe_sources source ON source.id = r.source_id
            LEFT JOIN recipe_scores scores ON scores.recipe_id = r.id
        """
        order_by = f"{parsed['sort']}, scores.overall_score DESC, r.total_minutes, r.id"

        fts_query = _build_fts_query(parsed["text_terms"])
        if fts_query:
            base_join += " JOIN recipe_search_fts ON recipe_search_fts.recipe_id = r.id "
            conditions.append("recipe_search_fts MATCH ?")
            bindings.append(fts_query)
            order_by = f"bm25(recipe_search_fts), {order_by}"

        where_clause = " WHERE " + " AND ".join(conditions)
        total = conn.execute(
            f"SELECT COUNT(*) AS c {base_join} {where_clause}", bindings
        ).fetchone()["c"]
        page_count = max(1, math.ceil(total / page_size))
        page = max(0, min(page, page_count - 1))
        sql = f"""
            SELECT r.id, source.source_code AS source, r.source_recipe_id, r.canonical_url,
                   r.title_sv, r.title_en, r.title_zh, r.main_protein, r.image_url,
                   r.total_minutes, r.pregnancy_status, r.safety_confidence,
                   scores.protein_score, scores.iron_score, scores.fiber_score,
                   scores.overall_score
            {base_join} {where_clause}
            ORDER BY {order_by}
            LIMIT ? OFFSET ?
        """
        rows = conn.execute(sql, bindings + [page_size, page * page_size]).fetchall()
        return {
            "ok": True, "items": db.rows_to_dicts(rows), "total": total,
            "page": page, "page_count": page_count, "summary": parsed["summary"],
        }


def recipe_details(recipe_id: int) -> dict[str, Any]:
    with db.recipe_db() as conn:
        row = conn.execute(
            """
            SELECT r.id, source.source_code AS source, r.source_recipe_id, r.canonical_url,
                   r.title_sv, r.title_en, r.title_zh, r.description, r.description_zh, r.servings, r.image_url,
                   r.total_minutes, r.difficulty, r.pregnancy_status, r.safety_confidence,
                   r.required_modifications_json, r.pregnancy_reasons_json,
                   scores.overall_score, scores.protein_score, scores.iron_score, scores.fiber_score
            FROM recipes r
            JOIN recipe_sources source ON source.id = r.source_id
            LEFT JOIN recipe_scores scores ON scores.recipe_id = r.id
            WHERE r.id = ? AND r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')
            LIMIT 1
            """,
            [recipe_id],
        ).fetchone()
        if row is None:
            return {"ok": False, "error": "Recipe not found or not available for recommendation"}
        recipe = dict(row)
        recipe["required_modifications"] = json.loads(recipe.pop("required_modifications_json") or "[]")
        recipe["pregnancy_reasons"] = json.loads(recipe.pop("pregnancy_reasons_json") or "[]")
        ingredients = conn.execute(
            """
            SELECT ri.position, ri.original_text, ri.original_text_zh, ri.quantity, ri.unit, ri.preparation_note,
                   i.chinese_simplified, i.english, i.swedish, i.supermarket_label_sv, i.category
            FROM recipe_ingredients ri
            LEFT JOIN ingredients i ON i.id = ri.ingredient_id
            WHERE ri.recipe_id = ? ORDER BY ri.position
            """,
            [recipe_id],
        ).fetchall()
        steps = conn.execute(
            "SELECT position, instruction, instruction_zh FROM recipe_steps WHERE recipe_id = ? ORDER BY position",
            [recipe_id],
        ).fetchall()
        return {
            "ok": True, "recipe": recipe,
            "ingredients": db.rows_to_dicts(ingredients),
            "steps": db.rows_to_dicts(steps),
        }


def recipe_summary(recipe_id: int) -> dict[str, Any]:
    with db.recipe_db() as conn:
        row = conn.execute(
            """
            SELECT r.id, r.title_sv, r.title_zh, r.canonical_url, r.total_minutes,
                   r.pregnancy_status, r.safety_confidence, scores.overall_score
            FROM recipes r
            LEFT JOIN recipe_scores scores ON scores.recipe_id = r.id
            WHERE r.id = ? AND r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')
            LIMIT 1
            """,
            [recipe_id],
        ).fetchone()
        return dict(row) if row else {}


def daily_featured_recipes(day_seed: int, count: int = 8) -> dict[str, Any]:
    day_hash = (day_seed * 2654435761) % 2147483647
    with db.recipe_db() as conn:
        rows = conn.execute(
            """
            SELECT r.id, source.source_code AS source, r.title_sv, r.title_zh, r.image_url,
                   r.total_minutes, r.pregnancy_status, r.safety_confidence,
                   scores.overall_score, scores.protein_score, scores.iron_score, scores.fiber_score
            FROM recipes r
            JOIN recipe_sources source ON source.id = r.source_id
            JOIN recipe_scores scores ON scores.recipe_id = r.id
            JOIN recipe_detail_crawls details ON details.recipe_id = r.id
            WHERE source.source_code = 'ICA' AND r.pregnancy_status = 'SAFE'
              AND r.total_minutes BETWEEN 1 AND 45
              AND details.status = 'COMPLETED' AND details.step_count > 0
            ORDER BY abs(((r.id * 1103515245) + (? * ((r.id % 97) + 1))) % 2147483647), r.id
            LIMIT ?
            """,
            [day_hash, count],
        ).fetchall()
        return {"ok": True, "items": db.rows_to_dicts(rows)}


def search_dictionary(query: str, page: int, page_size: int) -> dict[str, Any]:
    with db.recipe_db() as conn:
        normalized = query.strip().lower()
        where_clause = ""
        bindings: list[Any] = []
        if normalized:
            pattern = _like_pattern(normalized)
            where_clause = """
                WHERE lower(i.chinese_simplified) LIKE ? ESCAPE '!'
                   OR lower(i.english) LIKE ? ESCAPE '!'
                   OR lower(i.swedish) LIKE ? ESCAPE '!'
                   OR lower(i.supermarket_label_sv) LIKE ? ESCAPE '!'
            """
            bindings = [pattern, pattern, pattern, pattern]
        total = conn.execute(
            f"SELECT COUNT(*) AS c FROM ingredients i {where_clause}", bindings
        ).fetchone()["c"]
        page_count = max(1, math.ceil(total / page_size))
        page = max(0, min(page, page_count - 1))
        rows = conn.execute(
            f"""
            SELECT i.id, i.chinese_simplified, i.english, i.swedish, i.supermarket_label_sv, i.category
            FROM ingredients i {where_clause}
            ORDER BY i.chinese_simplified LIMIT ? OFFSET ?
            """,
            bindings + [page_size, page * page_size],
        ).fetchall()
        return {
            "ok": True, "items": db.rows_to_dicts(rows), "total": total,
            "page": page, "page_count": page_count, "summary": "三语食材词典",
        }


def search_review_queue(query: str, page: int, page_size: int) -> dict[str, Any]:
    with db.recipe_db() as conn:
        normalized = query.strip().lower()
        conditions = ["rq.status != 'RESOLVED'"]
        bindings: list[Any] = []
        if normalized:
            pattern = _like_pattern(normalized)
            conditions.append("(lower(r.title_sv) LIKE ? ESCAPE '!' OR lower(r.title_zh) LIKE ? ESCAPE '!' OR lower(rq.reason) LIKE ? ESCAPE '!')")
            bindings = [pattern, pattern, pattern]
        where_clause = " WHERE " + " AND ".join(conditions)
        base_join = """
            FROM review_queue rq
            JOIN recipes r ON r.id = rq.recipe_id
        """
        total = conn.execute(f"SELECT COUNT(*) AS c {base_join} {where_clause}", bindings).fetchone()["c"]
        page_count = max(1, math.ceil(total / page_size))
        page = max(0, min(page, page_count - 1))
        rows = conn.execute(
            f"""
            SELECT rq.id AS queue_id, rq.review_type, rq.reason, rq.priority, rq.status AS queue_status,
                   r.title_sv, r.title_zh, r.canonical_url
            {base_join} {where_clause}
            ORDER BY rq.priority DESC, rq.id LIMIT ? OFFSET ?
            """,
            bindings + [page_size, page * page_size],
        ).fetchall()
        return {
            "ok": True, "items": db.rows_to_dicts(rows), "total": total,
            "page": page, "page_count": page_count, "summary": "未解决审核队列",
        }


def recipe_for_url(url: str) -> dict[str, Any]:
    normalized = url.strip().rstrip(".，。")
    with db.recipe_db() as conn:
        row = conn.execute(
            """
            SELECT r.id, r.title_sv, r.title_zh, r.canonical_url, r.pregnancy_status
            FROM recipes r
            WHERE rtrim(r.canonical_url, '/') = rtrim(?, '/')
              AND r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')
            LIMIT 1
            """,
            [normalized],
        ).fetchone()
        return dict(row) if row else {}
