"""Ported from godot/scripts/guideline_service.gd."""
import datetime
from typing import Any

from .. import db

_ALIASES = {
    "孕妇": ["pregnancy", "pregnant", "gravid"], "孕期": ["pregnancy", "pregnant", "gravid"],
    "怀孕": ["pregnancy", "pregnant", "gravid"], "营养": ["nutrition", "näring"],
    "食品安全": ["food safety", "livsmedelssäkerhet"], "三文鱼": ["salmon", "lax"],
    "熏鱼": ["smoked fish", "rökt fisk"], "冷熏": ["cold smoked", "kallrökt"],
    "奶酪": ["cheese", "ost"], "李斯特菌": ["listeria"], "补铁": ["iron", "järn"],
    "叶酸": ["folic acid", "folate", "folsyra"], "碘": ["iodine", "jod"],
}


def _like(term: str) -> str:
    return "%" + term.replace("!", "!!").replace("%", "!%").replace("_", "!_") + "%"


def _search_terms(query: str) -> list[str]:
    normalized = query.lower()
    cleaned = normalized
    for sep in [",", ".", ";", ":", "!", "?", "，", "。", "；", "：", "！", "？", "/", "\\"]:
        cleaned = cleaned.replace(sep, " ")
    terms = [t for t in cleaned.split() if len(t) >= 2]
    for marker, expansions in _ALIASES.items():
        if marker in normalized:
            terms.extend(e for e in expansions if e not in terms)
    return terms[:24]


def is_available() -> bool:
    try:
        with db.guideline_db() as conn:
            conn.execute("SELECT 1 FROM guideline_documents LIMIT 1")
        return True
    except Exception:
        return False


def search(query: str, limit: int = 6) -> dict[str, Any]:
    clean_query = query.strip()
    if not clean_query:
        return {"ok": False, "error": "query is required", "items": []}
    terms = _search_terms(clean_query)
    if not terms:
        return {"ok": False, "error": "query has no searchable terms", "items": []}
    limit = max(1, min(limit, 10))
    try:
        with db.guideline_db() as conn:
            conditions = []
            bindings: list[Any] = []
            for term in terms:
                conditions.append(
                    "(c.content LIKE ? ESCAPE '!' COLLATE NOCASE OR c.heading LIKE ? ESCAPE '!' COLLATE NOCASE OR d.title LIKE ? ESCAPE '!' COLLATE NOCASE)"
                )
                pattern = _like(term)
                bindings.extend([pattern, pattern, pattern])
            rows = conn.execute(
                f"""
                SELECT c.id AS chunk_id, c.document_id, c.heading, c.citation_key, c.content,
                       d.title, d.organization, d.source_url, d.evidence_status, d.refresh_after
                FROM guideline_chunks c JOIN guideline_documents d ON d.id = c.document_id
                WHERE {" OR ".join(conditions)}
                ORDER BY d.priority DESC, c.id ASC LIMIT 300
                """,
                bindings,
            ).fetchall()
            today = datetime.date.today().isoformat()
            items = []
            for row in rows[:limit]:
                item = dict(row)
                content = item.pop("content") or ""
                item["excerpt"] = content[:1100]
                item["fresh"] = (item.get("refresh_after") or "")[:10] >= today
                items.append(item)
            return {"ok": True, "query": clean_query, "items": items, "count": len(items)}
    except Exception as exc:
        return {"ok": False, "error": str(exc), "items": []}


def read_chunk(chunk_id: int) -> dict[str, Any]:
    if chunk_id <= 0:
        return {"ok": False, "error": "chunk_id must be positive"}
    try:
        with db.guideline_db() as conn:
            row = conn.execute(
                """
                SELECT c.id AS chunk_id, c.heading, c.citation_key, c.content,
                       d.title, d.organization, d.source_url, d.evidence_status, d.refresh_after
                FROM guideline_chunks c JOIN guideline_documents d ON d.id = c.document_id
                WHERE c.id = ? LIMIT 1
                """,
                [chunk_id],
            ).fetchone()
            if row is None:
                return {"ok": False, "error": "Guideline chunk was not found"}
            item = dict(row)
            today = datetime.date.today().isoformat()
            item["fresh"] = (item.get("refresh_after") or "")[:10] >= today
            return {"ok": True, "item": item}
    except Exception as exc:
        return {"ok": False, "error": str(exc)}
