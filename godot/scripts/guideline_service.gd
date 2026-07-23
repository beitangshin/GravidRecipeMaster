class_name GuidelineService
extends RefCounted

const DEFAULT_DATABASE_PATH: String = "res://data/guidelines/guidelines.sqlite"
const DEFAULT_RESULT_LIMIT: int = 6
const MAX_RESULT_LIMIT: int = 10

var _database: SQLite = SQLite.new()
var _database_path: String = DEFAULT_DATABASE_PATH
var _available: bool = false
var _last_error: String = ""
var _document_count: int = 0
var _generated_at: String = ""


func _init(database_path: String = DEFAULT_DATABASE_PATH) -> void:
	_database_path = database_path
	_database.path = LocalFileCache.ensure_local_copy(database_path)
	_database.verbosity_level = SQLite.QUIET
	_available = _database.open_db()
	if not _available:
		_last_error = _database.error_message
		return
	if not _database.query("PRAGMA query_only = ON;"):
		_last_error = _database.error_message
		_available = false
		_database.close_db()
		return
	var count_rows: Array = _query("SELECT COUNT(*) AS document_count FROM guideline_documents", [])
	if count_rows.is_empty():
		_available = false
		_database.close_db()
		return
	_document_count = int(count_rows[0].get("document_count", 0))
	var metadata_rows: Array = _query(
		"SELECT value FROM library_metadata WHERE key = 'generated_at' LIMIT 1", []
	)
	if not metadata_rows.is_empty():
		_generated_at = str(metadata_rows[0].get("value", ""))


func is_available() -> bool:
	return _available


func last_error() -> String:
	return _last_error


func database_path() -> String:
	return _database_path


func document_count() -> int:
	return _document_count


func generated_at() -> String:
	return _generated_at


func search(query: String, requested_limit: int = DEFAULT_RESULT_LIMIT) -> Dictionary:
	if not _available:
		return _error_result()
	var clean_query: String = query.strip_edges()
	if clean_query.is_empty():
		return {"ok": false, "error": "query is required", "items": []}
	var terms: Array[String] = _search_terms(clean_query)
	if terms.is_empty():
		return {"ok": false, "error": "query has no searchable terms", "items": []}
	var limit: int = clampi(requested_limit, 1, MAX_RESULT_LIMIT)
	var conditions: Array[String] = []
	var bindings: Array = []
	for term: String in terms:
		conditions.append("(c.content LIKE ? ESCAPE '!' COLLATE NOCASE OR c.heading LIKE ? ESCAPE '!' COLLATE NOCASE OR d.title LIKE ? ESCAPE '!' COLLATE NOCASE OR d.topics LIKE ? ESCAPE '!' COLLATE NOCASE)")
		var pattern: String = _like_pattern(term)
		bindings.append_array([pattern, pattern, pattern, pattern])
	bindings.append(300)
	var rows: Array = _query(
		"""
		SELECT c.id AS chunk_id, c.document_id, c.chunk_index,
		       c.page_start, c.page_end, c.heading, c.citation_key, c.content,
		       d.title, d.organization, d.jurisdiction, d.language,
		       d.source_url, d.landing_url, d.published_date, d.reviewed_date,
		       d.priority, d.evidence_status, d.topics,
		       d.retrieved_at, d.refresh_after
		FROM guideline_chunks c
		JOIN guideline_documents d ON d.id = c.document_id
		WHERE %s
		ORDER BY d.priority DESC, c.id ASC
		LIMIT ?
		""" % " OR ".join(conditions),
		bindings,
	)
	var ranked: Array[Dictionary] = []
	for row_value: Variant in rows:
		if row_value is not Dictionary:
			continue
		var row: Dictionary = row_value.duplicate(true)
		var content: String = str(row.get("content", ""))
		row["excerpt"] = content.left(1100)
		row.erase("content")
		row["fresh"] = _is_fresh(str(row.get("refresh_after", "")))
		row["rank_score"] = _rank_score(clean_query, terms, row, content)
		ranked.append(row)
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var score_a: float = float(a.get("rank_score", 0.0))
		var score_b: float = float(b.get("rank_score", 0.0))
		if not is_equal_approx(score_a, score_b):
			return score_a > score_b
		return int(a.get("chunk_id", 0)) < int(b.get("chunk_id", 0))
	)
	var items: Array[Dictionary] = []
	for index: int in range(mini(limit, ranked.size())):
		items.append(ranked[index])
	return {
		"ok": true,
		"query": clean_query,
		"search_terms": terms,
		"items": items,
		"count": items.size(),
		"library_generated_at": _generated_at,
		"policy": "Current Livsmedelsverket guidance has priority for users in Sweden.",
	}


func read_chunk(chunk_id: int) -> Dictionary:
	if not _available:
		return _error_result()
	if chunk_id <= 0:
		return {"ok": false, "error": "chunk_id must be positive"}
	var rows: Array = _query(
		"""
		SELECT c.id AS chunk_id, c.document_id, c.chunk_index,
		       c.page_start, c.page_end, c.heading, c.citation_key, c.content,
		       d.title, d.organization, d.jurisdiction, d.language,
		       d.source_url, d.landing_url, d.published_date, d.reviewed_date,
		       d.priority, d.evidence_status, d.retrieved_at, d.refresh_after
		FROM guideline_chunks c
		JOIN guideline_documents d ON d.id = c.document_id
		WHERE c.id = ?
		LIMIT 1
		""",
		[chunk_id],
	)
	if rows.is_empty():
		return {"ok": false, "error": "Guideline chunk was not found"}
	var item: Dictionary = rows[0].duplicate(true)
	item["fresh"] = _is_fresh(str(item.get("refresh_after", "")))
	return {"ok": true, "item": item}


func _query(sql: String, bindings: Array) -> Array:
	if not _available:
		return []
	var success: bool = _database.query(sql) if bindings.is_empty() else _database.query_with_bindings(sql, bindings)
	if not success:
		_last_error = _database.error_message
		push_error("Guideline SQLite query failed: " + _last_error)
		return []
	return _database.query_result


func _search_terms(query: String) -> Array[String]:
	var normalized: String = query.to_lower()
	var cleaned: String = normalized
	for separator: String in [",", ".", ";", ":", "!", "?", "，", "。", "；", "：", "！", "？", "/", "\\", "(", ")", "[", "]", "{", "}"]:
		cleaned = cleaned.replace(separator, " ")
	var terms: Array[String] = []
	for raw_term: String in cleaned.split(" ", false):
		_add_term(terms, raw_term.strip_edges())
	var aliases: Dictionary = {
		"孕妇": ["pregnancy", "pregnant", "gravid"],
		"孕期": ["pregnancy", "pregnant", "gravid"],
		"怀孕": ["pregnancy", "pregnant", "gravid"],
		"营养": ["nutrition", "näring"],
		"食品安全": ["food safety", "livsmedelssäkerhet"],
		"三文鱼": ["salmon", "lax"],
		"熏鱼": ["smoked fish", "rökt fisk"],
		"冷熏": ["cold smoked", "kallrökt"],
		"奶酪": ["cheese", "ost"],
		"李斯特菌": ["listeria"],
		"补铁": ["iron", "järn"],
		"叶酸": ["folic acid", "folate", "folsyra"],
		"碘": ["iodine", "jod"],
	}
	for marker: Variant in aliases:
		if not normalized.contains(str(marker)):
			continue
		var expansions_value: Variant = aliases[marker]
		if expansions_value is Array:
			for expansion: Variant in expansions_value:
				_add_term(terms, str(expansion))
	return terms.slice(0, mini(24, terms.size()))


func _add_term(terms: Array[String], term: String) -> void:
	var clean_term: String = term.strip_edges()
	if clean_term.length() < 2 or terms.has(clean_term):
		return
	terms.append(clean_term)


func _like_pattern(term: String) -> String:
	return "%" + term.replace("!", "!!").replace("%", "!%").replace("_", "!_") + "%"


func _rank_score(query: String, terms: Array[String], row: Dictionary, content: String) -> float:
	var score: float = float(int(row.get("priority", 0))) / 20.0
	var title: String = str(row.get("title", "")).to_lower()
	var heading: String = str(row.get("heading", "")).to_lower()
	var topics: String = str(row.get("topics", "")).to_lower()
	var body: String = content.to_lower()
	var normalized_query: String = query.to_lower()
	if str(row.get("organization", "")) == "Livsmedelsverket":
		score += 18.0
	if title.contains(normalized_query) or heading.contains(normalized_query):
		score += 18.0
	for term: String in terms:
		if title.contains(term):
			score += 8.0
		if heading.contains(term):
			score += 7.0
		if topics.contains(term):
			score += 4.0
		if body.contains(term):
			score += 2.0 + minf(3.0, float(body.count(term)) * 0.25)
	return score


func _is_fresh(refresh_after: String) -> bool:
	if refresh_after.length() < 10:
		return false
	return refresh_after.left(10) >= Time.get_date_string_from_system(true)


func _error_result() -> Dictionary:
	return {"ok": false, "error": _last_error, "items": []}
