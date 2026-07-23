class_name SqliteRepository
extends RefCounted

const DATABASE_PATH: String = "res://game_data/pregnancy_recipe_database.sqlite"

var _database: SQLite = SQLite.new()
var _available: bool = false
var _last_error: String = ""
var _ingredient_terms: Array[Dictionary] = []


func _init() -> void:
	_database.path = LocalFileCache.ensure_local_copy(DATABASE_PATH)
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
	_load_ingredient_terms()


func is_available() -> bool:
	return _available


func last_error() -> String:
	return _last_error


func daily_featured_recipes(day_seed: int, requested_count: int = 8) -> Dictionary:
	if not _available:
		return _error_result()
	var count: int = clampi(requested_count, 1, 12)
	# day_seed is a date like 20260723, so it only ever increments by ~1 from
	# one day to the next. Combining it directly with r.id (as the old query
	# did) barely perturbs the sort key day-to-day, so "today's picks" ended
	# up nearly identical to yesterday's (empirically: 7/8 recipes repeated).
	# Hash day_seed through a large multiplicative constant first so
	# consecutive days land on unrelated-looking values before it's combined
	# with r.id.
	var day_hash: int = (day_seed * 2654435761) % 2147483647
	var items: Array = _query(
		"""
		SELECT r.id, source.source_code AS source,
		       r.source_recipe_id AS source_id, r.canonical_url, r.image_url,
		       r.title_sv, r.total_minutes, r.pregnancy_status,
		       r.safety_confidence, scores.protein_score, scores.iron_score,
		       scores.fiber_score, scores.constipation_score,
		       scores.overall_score
		FROM recipes r
		JOIN recipe_sources source ON source.id = r.source_id
		JOIN recipe_scores scores ON scores.recipe_id = r.id
		JOIN recipe_detail_crawls details ON details.recipe_id = r.id
		WHERE source.source_code = 'ICA'
		  AND r.pregnancy_status = 'SAFE'
		  AND r.total_minutes BETWEEN 1 AND 45
		  AND details.status = 'COMPLETED'
		  AND details.step_count > 0
		ORDER BY abs(
		  ((r.id * 1103515245) + (? * ((r.id % 97) + 1)))
		  % 2147483647
		), r.id
		LIMIT ?
		""",
		[day_hash, count],
	)
	if items.is_empty():
		return _error_result()
	return {"ok": true, "items": items, "day_seed": day_seed}


func search_recipes(query: String, requested_page: int, page_size: int) -> Dictionary:
	if not _available:
		return _error_result()
	var parsed: Dictionary = _parse_recipe_query(query)
	var conditions_value: Variant = parsed.get("conditions", [])
	var bindings_value: Variant = parsed.get("bindings", [])
	var goal_conditions_value: Variant = parsed.get("goal_conditions", [])
	var goal_bindings_value: Variant = parsed.get("goal_bindings", [])
	var text_terms_value: Variant = parsed.get("text_terms", [])
	var hard_conditions: Array = conditions_value if conditions_value is Array else []
	var hard_bindings: Array = bindings_value if bindings_value is Array else []
	var goal_conditions: Array = goal_conditions_value if goal_conditions_value is Array else []
	var goal_bindings: Array = goal_bindings_value if goal_bindings_value is Array else []
	var text_terms: Array = text_terms_value if text_terms_value is Array else []
	hard_conditions.push_front("r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')")
	var base_join: String = """
		FROM recipes r
		JOIN recipe_sources source ON source.id = r.source_id
		LEFT JOIN recipe_scores scores ON scores.recipe_id = r.id
	"""
	var active_conditions: Array = hard_conditions.duplicate()
	active_conditions.append_array(goal_conditions)
	var active_bindings: Array = hard_bindings.duplicate()
	active_bindings.append_array(goal_bindings)
	var text_filter: Dictionary = _build_text_filter(text_terms, true)
	var conditions: Array = hard_conditions.duplicate()
	conditions.append_array(goal_conditions)
	var text_condition: String = str(text_filter.get("condition", ""))
	if not text_condition.is_empty():
		conditions.append(text_condition)
	var bindings: Array = active_bindings.duplicate()
	var text_bindings_value: Variant = text_filter.get("bindings", [])
	if text_bindings_value is Array:
		bindings.append_array(text_bindings_value)
	var where_clause: String = " WHERE " + " AND ".join(conditions)
	var count_rows: Array = _query("SELECT COUNT(*) AS result_count " + base_join + where_clause, bindings)
	if count_rows.is_empty():
		return _error_result()
	var total: int = int(count_rows[0].get("result_count", 0))
	var broad_text_match: bool = false
	var relaxed_goals: bool = false
	if total == 0 and text_terms.size() > 1:
		broad_text_match = true
		text_filter = _build_text_filter(text_terms, false)
		conditions = active_conditions.duplicate()
		text_condition = str(text_filter.get("condition", ""))
		if not text_condition.is_empty():
			conditions.append(text_condition)
		bindings = active_bindings.duplicate()
		text_bindings_value = text_filter.get("bindings", [])
		if text_bindings_value is Array:
			bindings.append_array(text_bindings_value)
		where_clause = " WHERE " + " AND ".join(conditions)
		count_rows = _query("SELECT COUNT(*) AS result_count " + base_join + where_clause, bindings)
		if count_rows.is_empty():
			return _error_result()
		total = int(count_rows[0].get("result_count", 0))
	if total == 0 and not goal_conditions.is_empty():
		conditions = hard_conditions.duplicate()
		text_condition = str(text_filter.get("condition", ""))
		if not text_condition.is_empty():
			conditions.append(text_condition)
		bindings = hard_bindings.duplicate()
		text_bindings_value = text_filter.get("bindings", [])
		if text_bindings_value is Array:
			bindings.append_array(text_bindings_value)
		where_clause = " WHERE " + " AND ".join(conditions)
		count_rows = _query("SELECT COUNT(*) AS result_count " + base_join + where_clause, bindings)
		if count_rows.is_empty():
			return _error_result()
		total = int(count_rows[0].get("result_count", 0))
		relaxed_goals = total > 0
	var page_count: int = maxi(1, ceili(float(total) / float(page_size)))
	var page: int = clampi(requested_page, 0, page_count - 1)
	var result_bindings: Array = bindings.duplicate()
	var ranking: Dictionary = _build_relevance_ranking(text_terms)
	var ranking_bindings_value: Variant = ranking.get("bindings", [])
	if ranking_bindings_value is Array:
		result_bindings.append_array(ranking_bindings_value)
	result_bindings.append(page_size)
	result_bindings.append(page * page_size)
	var ranking_sql: String = str(ranking.get("expression", "0.0"))
	var intent_sort: String = str(parsed.get("sort", "scores.overall_score DESC NULLS LAST"))
	var sql: String = """
		SELECT r.id, source.source_code AS source,
		       r.source_recipe_id AS source_id, r.canonical_url,
		       r.title_sv, r.title_en, r.title_zh, r.main_protein,
		       r.total_minutes, r.pregnancy_status, r.safety_confidence,
		       scores.protein_score, scores.iron_score, scores.fiber_score,
		       scores.constipation_score, scores.low_bloating_score,
		       scores.omega3_score, scores.calcium_score, scores.ease_score,
		       scores.budget_score, scores.meal_prep_score, scores.freezer_score,
		       scores.overall_score
	""" + base_join + where_clause + """
		ORDER BY (%s) DESC, %s, scores.overall_score DESC NULLS LAST, r.total_minutes, r.id
		LIMIT ? OFFSET ?
	""" % [ranking_sql, intent_sort]
	var items: Array = _query(sql, result_bindings)
	var summary: String = str(parsed.get("summary", "孕期可用"))
	if total > 0 and broad_text_match:
		summary += " · 关键词改为部分匹配"
	if relaxed_goals:
		summary += " · 营养/便利评分阈值已放宽并按相关度排序"
	return {
		"ok": true,
		"items": items,
		"total": total,
		"page": page,
		"page_count": page_count,
		"summary": summary,
		"relaxed": broad_text_match or relaxed_goals,
		"relaxed_text": broad_text_match,
		"relaxed_goals": relaxed_goals,
	}


func search_dictionary(query: String, requested_page: int, page_size: int) -> Dictionary:
	if not _available:
		return _error_result()
	var normalized: String = query.strip_edges().to_lower()
	var where_clause: String = ""
	var bindings: Array = []
	if not normalized.is_empty():
		var pattern: String = _like_pattern(normalized)
		where_clause = """
			WHERE lower(i.chinese_simplified) LIKE ? ESCAPE '!'
			   OR lower(i.chinese_traditional) LIKE ? ESCAPE '!'
			   OR lower(i.english) LIKE ? ESCAPE '!'
			   OR lower(i.swedish) LIKE ? ESCAPE '!'
			   OR lower(i.supermarket_label_sv) LIKE ? ESCAPE '!'
			   OR EXISTS (
			       SELECT 1 FROM ingredient_aliases alias
			       WHERE alias.ingredient_id = i.id AND lower(alias.alias) LIKE ? ESCAPE '!'
			   )
		"""
		bindings = [pattern, pattern, pattern, pattern, pattern, pattern]
	var count_rows: Array = _query(
		"SELECT COUNT(*) AS result_count FROM ingredients i " + where_clause,
		bindings,
	)
	if count_rows.is_empty():
		return _error_result()
	var total: int = int(count_rows[0].get("result_count", 0))
	var page_count: int = maxi(1, ceili(float(total) / float(page_size)))
	var page: int = clampi(requested_page, 0, page_count - 1)
	var result_bindings: Array = bindings.duplicate()
	result_bindings.append(page_size)
	result_bindings.append(page * page_size)
	var items: Array = _query(
		"""
		SELECT i.id, i.ingredient_id, i.chinese_simplified, i.chinese_traditional,
		       i.english, i.swedish, i.supermarket_label_sv, i.category,
		       i.storage_type, i.pregnancy_notes
		FROM ingredients i
		""" + where_clause + " ORDER BY i.chinese_simplified, i.id LIMIT ? OFFSET ?",
		result_bindings,
	)
	return {
		"ok": true, "items": items, "total": total, "page": page,
		"page_count": page_count, "summary": "三语食材词典",
	}


func recipe_details(recipe_id: int) -> Dictionary:
	if not _available:
		return _error_result()
	if recipe_id <= 0:
		return {"ok": false, "error": "recipe_id must be positive"}
	var rows: Array = _query(
		"""
		SELECT r.id, source.source_code AS source, r.source_recipe_id,
		       r.canonical_url, r.title_sv, r.title_en, r.title_zh,
		       r.description, r.servings, r.prep_minutes, r.cook_minutes,
		       r.total_minutes, r.difficulty, r.cuisine, r.meal_type,
		       r.main_protein, r.pregnancy_status, r.pregnancy_reasons_json,
		       r.required_modifications_json, r.safety_confidence,
		       r.human_reviewed, r.storage_notes, r.freezing_notes,
		       r.reheating_notes, scores.protein_score, scores.iron_score,
		       scores.fiber_score, scores.constipation_score,
		       scores.low_bloating_score, scores.omega3_score,
		       scores.calcium_score, scores.ease_score, scores.budget_score,
		       scores.meal_prep_score, scores.freezer_score,
		       scores.overall_score, nutrition.protein_g, nutrition.fiber_g,
		       nutrition.iron_mg, nutrition.calcium_mg, nutrition.omega3_g,
		       nutrition.estimation_confidence
		FROM recipes r
		JOIN recipe_sources source ON source.id = r.source_id
		LEFT JOIN recipe_scores scores ON scores.recipe_id = r.id
		LEFT JOIN nutrition_estimates nutrition ON nutrition.recipe_id = r.id
		WHERE r.id = ?
		  AND r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')
		LIMIT 1
		""",
		[recipe_id],
	)
	if rows.is_empty():
		return {"ok": false, "error": "Recipe not found or not available for recommendation"}
	var recipe: Dictionary = rows[0]
	recipe["pregnancy_reasons"] = _parse_json_array(recipe.get("pregnancy_reasons_json", "[]"))
	recipe["required_modifications"] = _parse_json_array(recipe.get("required_modifications_json", "[]"))
	recipe.erase("pregnancy_reasons_json")
	recipe.erase("required_modifications_json")
	var ingredients: Array = _query(
		"""
		SELECT ri.position, ri.original_text, ri.quantity, ri.unit,
		       ri.optional, ri.preparation_note, ri.substitute_note,
		       i.id AS ingredient_id, i.chinese_simplified, i.english, i.swedish,
		       i.supermarket_label_sv, i.ica_search_term, i.category,
		       i.pregnancy_notes, i.lactose_free_alternative,
		       i.substitution_options_json
		FROM recipe_ingredients ri
		LEFT JOIN ingredients i ON i.id = ri.ingredient_id
		WHERE ri.recipe_id = ?
		ORDER BY ri.position
		""",
		[recipe_id],
	)
	var steps: Array = _query(
		"SELECT position, instruction FROM recipe_steps WHERE recipe_id = ? ORDER BY position",
		[recipe_id],
	)
	return {"ok": true, "recipe": recipe, "ingredients": ingredients, "steps": steps}


func recipe_summary(recipe_id: int) -> Dictionary:
	if not _available or recipe_id <= 0:
		return {}
	var rows: Array = _query(
		"""
		SELECT r.id, r.title_sv, r.title_zh, r.canonical_url, r.servings,
		       r.total_minutes, r.pregnancy_status, r.safety_confidence,
		       r.main_protein,
		       scores.overall_score
		FROM recipes r
		LEFT JOIN recipe_scores scores ON scores.recipe_id = r.id
		WHERE r.id = ? AND r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')
		LIMIT 1
		""",
		[recipe_id],
	)
	return rows[0] if not rows.is_empty() else {}


func recipe_for_url(url: String) -> Dictionary:
	if not _available or url.strip_edges().is_empty():
		return {}
	var normalized: String = url.strip_edges().trim_suffix(".").trim_suffix("，").trim_suffix("。")
	if normalized.begins_with("http://www.ica.se/"):
		normalized = "https://" + normalized.trim_prefix("http://")
	var rows: Array = _query(
		"""
		SELECT r.id, r.title_sv, r.title_zh, r.canonical_url, r.pregnancy_status
		FROM recipes r
		WHERE rtrim(r.canonical_url, '/') = rtrim(?, '/')
		  AND r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')
		LIMIT 1
		""",
		[normalized],
	)
	return rows[0] if not rows.is_empty() else {}


func search_review_queue(query: String, requested_page: int, page_size: int) -> Dictionary:
	if not _available:
		return _error_result()
	var normalized: String = query.strip_edges().to_lower()
	var conditions: Array[String] = ["rq.status != 'RESOLVED'"]
	var bindings: Array = []
	if not normalized.is_empty():
		var pattern: String = _like_pattern(normalized)
		conditions.append("(lower(r.title_sv) LIKE ? ESCAPE '!' OR lower(r.title_en) LIKE ? ESCAPE '!' OR lower(r.title_zh) LIKE ? ESCAPE '!' OR lower(rq.reason) LIKE ? ESCAPE '!')")
		bindings = [pattern, pattern, pattern, pattern]
	var where_clause: String = " WHERE " + " AND ".join(conditions)
	var base_join: String = """
		FROM review_queue rq
		JOIN recipes r ON r.id = rq.recipe_id
		JOIN recipe_sources source ON source.id = r.source_id
	"""
	var count_rows: Array = _query("SELECT COUNT(*) AS result_count " + base_join + where_clause, bindings)
	if count_rows.is_empty():
		return _error_result()
	var total: int = int(count_rows[0].get("result_count", 0))
	var page_count: int = maxi(1, ceili(float(total) / float(page_size)))
	var page: int = clampi(requested_page, 0, page_count - 1)
	var result_bindings: Array = bindings.duplicate()
	result_bindings.append(page_size)
	result_bindings.append(page * page_size)
	var items: Array = _query(
		"""
		SELECT rq.id AS queue_id, rq.review_type, rq.reason, rq.priority,
		       rq.status AS queue_status, source.source_code AS source,
		       r.source_recipe_id AS source_id, r.title_sv, r.title_zh,
		       r.canonical_url, r.reconstruction_status, r.safety_confidence
		""" + base_join + where_clause +
		" ORDER BY rq.priority DESC, rq.created_at, rq.id LIMIT ? OFFSET ?",
		result_bindings,
	)
	return {
		"ok": true, "items": items, "total": total, "page": page,
		"page_count": page_count, "summary": "未解决审核队列",
	}


func workflow_counts() -> Dictionary:
	if not _available:
		return {"menu_plans": 0, "menu_items": 0, "shopping_lists": 0, "shopping_items": 0}
	var rows: Array = _query(
		"""
		SELECT
		  (SELECT COUNT(*) FROM menu_plans) AS menu_plans,
		  (SELECT COUNT(*) FROM menu_plan_items) AS menu_items,
		  (SELECT COUNT(*) FROM shopping_lists) AS shopping_lists,
		  (SELECT COUNT(*) FROM shopping_list_items) AS shopping_items
		""",
		[],
	)
	return rows[0] if not rows.is_empty() else {}


func _parse_recipe_query(query: String) -> Dictionary:
	var working: String = query.strip_edges().to_lower()
	var conditions: Array[String] = []
	var bindings: Array = []
	var goal_conditions: Array[String] = []
	var goal_bindings: Array = []
	var text_terms: Array[String] = []
	var descriptions: Array[String] = []
	var sort_fields: Array[String] = []

	if _contains_any(working, ["补铁", "高铁", "iron-rich", "high iron", "järnrik", "mycket järn"]):
		goal_conditions.append("scores.iron_score >= ?")
		goal_bindings.append(60)
		descriptions.append("铁评分 ≥ 60")
		sort_fields.append("scores.iron_score DESC NULLS LAST")
		working = _remove_terms(working, ["补铁", "高铁", "iron-rich", "high iron", "järnrik", "mycket järn"])
	if _contains_any(working, ["高蛋白", "high protein", "proteinrik", "mycket protein"]):
		goal_conditions.append("scores.protein_score >= ?")
		goal_bindings.append(70)
		descriptions.append("蛋白评分 ≥ 70")
		sort_fields.append("scores.protein_score DESC NULLS LAST")
		working = _remove_terms(working, ["高蛋白", "high protein", "proteinrik", "mycket protein"])
	if _contains_any(working, ["高纤维", "high fiber", "high fibre", "fiberrik", "mycket fiber"]):
		goal_conditions.append("scores.fiber_score >= ?")
		goal_bindings.append(60)
		descriptions.append("纤维评分 ≥ 60")
		sort_fields.append("scores.fiber_score DESC NULLS LAST")
		working = _remove_terms(working, ["高纤维", "high fiber", "high fibre", "fiberrik", "mycket fiber"])
	if _contains_any(working, ["便秘友好", "缓解便秘", "不容易便秘", "防便秘", "通便", "constipation"]):
		goal_conditions.append("scores.constipation_score >= ?")
		goal_bindings.append(70)
		descriptions.append("便秘友好评分 ≥ 70")
		sort_fields.append("scores.constipation_score DESC NULLS LAST")
		working = _remove_terms(working, ["便秘友好", "缓解便秘", "不容易便秘", "防便秘", "通便", "constipation"])
	if _contains_any(working, ["低胀气", "少胀气", "不易胀气", "low bloating", "low-bloating"]):
		goal_conditions.append("scores.low_bloating_score >= ?")
		goal_bindings.append(70)
		descriptions.append("低胀气评分 ≥ 70")
		sort_fields.append("scores.low_bloating_score DESC NULLS LAST")
		working = _remove_terms(working, ["低胀气", "少胀气", "不易胀气", "low bloating", "low-bloating"])
	if _contains_any(working, ["补钙", "高钙", "calcium-rich", "high calcium", "kalciumrik"]):
		goal_conditions.append("scores.calcium_score >= ?")
		goal_bindings.append(60)
		descriptions.append("钙评分 ≥ 60")
		sort_fields.append("scores.calcium_score DESC NULLS LAST")
		working = _remove_terms(working, ["补钙", "高钙", "calcium-rich", "high calcium", "kalciumrik"])
	if _contains_any(working, ["omega-3", "omega3", "欧米伽3", "奥米加3"]):
		goal_conditions.append("scores.omega3_score >= ?")
		goal_bindings.append(60)
		descriptions.append("Omega-3 评分 ≥ 60")
		sort_fields.append("scores.omega3_score DESC NULLS LAST")
		working = _remove_terms(working, ["omega-3", "omega3", "欧米伽3", "奥米加3"])
	if _contains_any(working, ["简单", "容易", "易做", "新手", "easy", "lättlagad", "enkelt"]):
		goal_conditions.append("scores.ease_score >= ?")
		goal_bindings.append(70)
		descriptions.append("易做评分 ≥ 70")
		sort_fields.append("scores.ease_score DESC NULLS LAST")
		working = _remove_terms(working, ["简单", "容易", "易做", "新手", "easy", "lättlagad", "enkelt"])
	if _contains_any(working, ["省钱", "便宜", "预算友好", "budget", "billig", "prisvärd"]):
		goal_conditions.append("scores.budget_score >= ?")
		goal_bindings.append(70)
		descriptions.append("预算评分 ≥ 70")
		sort_fields.append("scores.budget_score DESC NULLS LAST")
		working = _remove_terms(working, ["省钱", "便宜", "预算友好", "budget", "billig", "prisvärd"])
	if _contains_any(working, ["备餐", "提前准备", "meal prep", "matlåda"]):
		goal_conditions.append("scores.meal_prep_score >= ?")
		goal_bindings.append(70)
		descriptions.append("备餐评分 ≥ 70")
		sort_fields.append("scores.meal_prep_score DESC NULLS LAST")
		working = _remove_terms(working, ["备餐", "提前准备", "meal prep", "matlåda"])
	if _contains_any(working, ["可冷冻", "冷冻友好", "freezer friendly", "frysvänlig", "går att frysa"]):
		goal_conditions.append("scores.freezer_score >= ?")
		goal_bindings.append(70)
		descriptions.append("冷冻评分 ≥ 70")
		sort_fields.append("scores.freezer_score DESC NULLS LAST")
		working = _remove_terms(working, ["可冷冻", "冷冻友好", "freezer friendly", "frysvänlig", "går att frysa"])

	if _contains_any(working, ["无需调整", "直接安全", "只看安全", "safe only"]):
		conditions.append("r.pregnancy_status = 'SAFE'")
		descriptions.append("仅初筛通过")
		working = _remove_terms(working, ["无需调整", "直接安全", "只看安全", "safe only"])
	if _contains_any(working, ["调整后可用", "可调整", "modifiable"]):
		conditions.append("r.pregnancy_status = 'SAFE_WITH_MODIFICATION'")
		descriptions.append("调整后可用")
		working = _remove_terms(working, ["调整后可用", "可调整", "modifiable"])

	if _contains_any(working, ["无乳糖", "不含乳糖", "乳糖不耐", "lactose-free", "lactose free", "laktosfria", "laktosfri"]):
		conditions.append("r.contains_lactose = 0")
		descriptions.append("无乳糖")
		working = _remove_terms(working, ["无乳糖", "不含乳糖", "乳糖不耐", "lactose-free", "lactose free", "laktosfria", "laktosfri"])
	if _contains_any(working, ["无奶", "不含奶", "不含乳制品", "dairy-free", "dairy free"]):
		conditions.append("r.contains_dairy = 0")
		descriptions.append("不含乳制品")
		working = _remove_terms(working, ["无奶", "不含奶", "不含乳制品", "dairy-free", "dairy free"])
	if _contains_any(working, ["无麸质", "不含麸质", "gluten-free", "gluten free"]):
		conditions.append("r.contains_gluten = 0")
		descriptions.append("无麸质")
		working = _remove_terms(working, ["无麸质", "不含麸质", "gluten-free", "gluten free"])
	if _contains_any(working, ["无蛋", "不含鸡蛋", "egg-free", "egg free"]):
		conditions.append("r.contains_egg = 0")
		descriptions.append("不含鸡蛋")
		working = _remove_terms(working, ["无蛋", "不含鸡蛋", "egg-free", "egg free"])
	if _contains_any(working, ["无坚果", "不含坚果", "nut-free", "nut free"]):
		conditions.append("r.contains_nuts = 0")
		descriptions.append("不含坚果")
		working = _remove_terms(working, ["无坚果", "不含坚果", "nut-free", "nut free"])
	if _contains_any(working, ["无酒精", "不含酒精", "alcohol-free", "alcohol free"]):
		conditions.append("r.contains_alcohol = 0")
		descriptions.append("不含酒精")
		working = _remove_terms(working, ["无酒精", "不含酒精", "alcohol-free", "alcohol free"])
	if _contains_any(working, ["不辣", "不要辣", "少辣", "non-spicy", "not spicy"]):
		conditions.append("""
			lower(COALESCE(r.title_sv, '') || ' ' || COALESCE(r.source_tags_json, '')) NOT LIKE '%chili%'
			AND NOT EXISTS (
			  SELECT 1 FROM recipe_ingredients spicy
			  WHERE spicy.recipe_id = r.id
			    AND (lower(spicy.original_text) LIKE '%chili%' OR lower(spicy.original_text) LIKE '%habanero%' OR lower(spicy.original_text) LIKE '%jalapeño%')
			)
		""")
		descriptions.append("不辣")
		working = _remove_terms(working, ["不辣", "不要辣", "少辣", "non-spicy", "not spicy"])
	if _contains_any(working, ["素食", "vegetarian", "vegetarisk"]):
		conditions.append("(lower(COALESCE(r.source_tags_json, '')) LIKE '%vegetar%' OR r.main_protein IN ('legumes', 'tofu_tempeh', 'egg', 'dairy', 'nuts', 'vegetable', 'dairy_or_plant'))")
		descriptions.append("素食")
		working = _remove_terms(working, ["素食", "vegetarian", "vegetarisk"])
	if _contains_any(working, ["纯素", "vegan", "vegansk"]):
		conditions.append("lower(COALESCE(r.source_tags_json, '')) LIKE '%vegansk%'")
		descriptions.append("纯素")
		working = _remove_terms(working, ["纯素", "vegan", "vegansk"])

	if _contains_any(working, ["三文鱼", "鲑鱼", "salmon"]):
		text_terms.append("lax")
		descriptions.append("三文鱼")
		working = _remove_terms(working, ["三文鱼", "鲑鱼", "salmon"])
	var selected_proteins: Array[String] = []
	var protein_definitions: Array[Dictionary] = [
		{"code": "beef", "label": "牛肉", "terms": ["牛肉", "牛排", "beef", "nötkött", "nötfärs"]},
		{"code": "chicken", "label": "鸡肉", "terms": ["鸡肉", "鸡胸", "chicken", "kyckling"]},
		{"code": "pork", "label": "猪肉", "terms": ["猪肉", "pork", "fläsk"]},
		{"code": "shrimp", "label": "虾", "terms": ["虾仁", "虾", "shrimp", "räkor"]},
		{"code": "fish", "label": "鱼类", "terms": ["鱼类", "鱼肉", "fish"]},
		{"code": "lamb", "label": "羊肉", "terms": ["羊肉", "lamb", "lamm"]},
		{"code": "egg", "label": "鸡蛋", "terms": ["鸡蛋料理", "蛋料理", "egg dish", "ägg"]},
		{"code": "tofu_tempeh", "label": "豆腐", "terms": ["豆腐", "tofu", "tempeh"]},
		{"code": "legumes", "label": "豆类", "terms": ["豆类", "legumes", "baljväxter"]},
	]
	for definition: Dictionary in protein_definitions:
		var terms_value: Variant = definition.get("terms", [])
		var terms: Array[String] = []
		if terms_value is Array:
			for term_value: Variant in terms_value:
				terms.append(str(term_value))
		if _contains_any(working, terms):
			selected_proteins.append(str(definition.get("code", "")))
			descriptions.append(str(definition.get("label", "")))
			working = _remove_terms(working, terms)
	if not selected_proteins.is_empty():
		var protein_placeholders: PackedStringArray = []
		for _protein: String in selected_proteins:
			protein_placeholders.append("?")
		conditions.append("r.main_protein IN (%s)" % ",".join(protein_placeholders))
		for protein: String in selected_proteins:
			bindings.append(protein)

	var minute_regex: RegEx = RegEx.new()
	minute_regex.compile("(\\d+)\\s*(分钟|minutes?|minuter|min)")
	var minute_match: RegExMatch = minute_regex.search(working)
	if minute_match != null:
		var minutes: int = int(minute_match.get_string(1))
		conditions.append("r.total_minutes IS NOT NULL AND r.total_minutes <= ?")
		bindings.append(minutes)
		descriptions.append("≤ %d 分钟" % minutes)
		working = working.replace(minute_match.get_string(0), " ")
	elif _contains_any(working, ["快手", "快速", "quick"]):
		conditions.append("r.total_minutes IS NOT NULL AND r.total_minutes <= ?")
		bindings.append(30)
		descriptions.append("≤ 30 分钟")
		working = _remove_terms(working, ["快手", "快速", "quick"])

	var meal_terms: Array[Dictionary] = [
		{"label": "汤", "search": "soppa", "terms": ["汤类", "汤", "soup"]},
		{"label": "沙拉", "search": "sallad", "terms": ["沙拉", "salad"]},
		{"label": "早餐", "search": "frukost", "terms": ["早餐", "breakfast"]},
		{"label": "意面", "search": "pasta", "terms": ["意面", "意大利面", "pasta"]},
		{"label": "咖喱", "search": "curry", "terms": ["咖喱", "curry"]},
		{"label": "烤箱菜", "search": "ugn", "terms": ["烤箱", "烤制", "oven"]},
	]
	for definition: Dictionary in meal_terms:
		var terms_value: Variant = definition.get("terms", [])
		var terms: Array[String] = []
		if terms_value is Array:
			for term_value: Variant in terms_value:
				terms.append(str(term_value))
		if _contains_any(working, terms):
			var search_term: String = str(definition.get("search", ""))
			if not text_terms.has(search_term):
				text_terms.append(search_term)
			descriptions.append(str(definition.get("label", "")))
			working = _remove_terms(working, terms)

	for separator: String in ["，", ",", "、", "/", "|", "+", "：", ":", "。", "."]:
		working = working.replace(separator, " ")

	for ingredient: Dictionary in _ingredient_terms:
		var chinese: String = str(ingredient.get("chinese", ""))
		var english: String = str(ingredient.get("english", "")).to_lower()
		var swedish: String = str(ingredient.get("swedish", "")).to_lower()
		var supermarket: String = str(ingredient.get("supermarket", "")).to_lower()
		var alias: String = str(ingredient.get("alias", "")).to_lower()
		var ingredient_names: Array[String] = []
		for name: String in [chinese, alias, english, swedish, supermarket]:
			if not name.is_empty() and not ingredient_names.has(name):
				ingredient_names.append(name)
		var exclusion_label: String = ""
		var exclusion_phrase: String = ""
		for ingredient_name: String in ingredient_names:
			var candidate_phrases: Array[String] = []
			if _has_latin_character(ingredient_name):
				candidate_phrases = [
					"without " + ingredient_name, "avoid " + ingredient_name,
					"no " + ingredient_name, "utan " + ingredient_name,
				]
			else:
				candidate_phrases = [
					"不要" + ingredient_name, "不含" + ingredient_name,
					"排除" + ingredient_name, "去掉" + ingredient_name,
				]
			for candidate_phrase: String in candidate_phrases:
				var is_match: bool = _contains_phrase(working, candidate_phrase) \
					if _has_latin_character(candidate_phrase) else working.contains(candidate_phrase)
				if is_match:
					exclusion_label = ingredient_name
					exclusion_phrase = candidate_phrase
					break
			if not exclusion_phrase.is_empty():
				break
		if not exclusion_phrase.is_empty() and not swedish.is_empty():
			conditions.append("""
				NOT EXISTS (
				  SELECT 1 FROM recipe_ingredients excluded_ingredient
				  WHERE excluded_ingredient.recipe_id = r.id
				    AND lower(excluded_ingredient.original_text) LIKE ? ESCAPE '!'
				)
			""")
			bindings.append(_like_pattern(swedish))
			descriptions.append("不含 " + exclusion_label)
			working = _remove_phrase(working, exclusion_phrase) \
				if _has_latin_character(exclusion_phrase) else working.replace(exclusion_phrase, " ")
			continue
		var matched_label: String = ""
		if not chinese.is_empty() and working.contains(chinese):
			matched_label = chinese
			working = working.replace(chinese, " ")
		elif not alias.is_empty() and _contains_phrase(working, alias):
			matched_label = alias
			working = _remove_phrase(working, alias)
		elif not english.is_empty() and _contains_phrase(working, english):
			matched_label = english
			working = _remove_phrase(working, english)
		elif not swedish.is_empty() and _contains_phrase(working, swedish):
			matched_label = swedish
			working = _remove_phrase(working, swedish)
		elif not supermarket.is_empty() and _contains_phrase(working, supermarket):
			matched_label = supermarket
			working = _remove_phrase(working, supermarket)
		if not matched_label.is_empty() and not swedish.is_empty():
			if not text_terms.has(swedish):
				text_terms.append(swedish)
			if not descriptions.has(matched_label):
				descriptions.append(matched_label)

	working = _remove_terms(working, [
		"我想找", "我想吃", "想吃", "帮我找", "请找", "来点", "有没有", "适合我的",
		"适合", "孕期", "孕妇", "安全", "推荐", "食谱", "菜谱", "菜单", "料理", "菜", "又",
		"以内", "内", "左右", "最好", "比较", "一些", "一个", "一道", "的", "和", "或",
		"please", "find", "show", "recipe", "recipes", "with", "for", "me", "under",
		"pregnancy-safe", "pregnancy safe", "pregnant", "suitable",
		"visa", "ica-recept", "recept", "med", "mig", "för", "och", "under", "gravidvänlig", "gravida",
	])
	for token_value: String in working.split(" ", false):
		var token: String = token_value.strip_edges()
		if not token.is_empty() and not text_terms.has(token):
			text_terms.append(token)
			descriptions.append(token)

	var summary: String = "孕期可用"
	if not descriptions.is_empty():
		summary = " · ".join(descriptions)
	var sort: String = "scores.overall_score DESC NULLS LAST"
	if not sort_fields.is_empty():
		sort = ", ".join(sort_fields)
	return {
		"conditions": conditions, "bindings": bindings,
		"goal_conditions": goal_conditions, "goal_bindings": goal_bindings,
		"text_terms": text_terms,
		"summary": summary, "sort": sort,
	}


func _build_text_filter(terms: Array, require_all: bool) -> Dictionary:
	if terms.is_empty():
		return {"condition": "", "bindings": []}
	var clauses: Array[String] = []
	var bindings: Array = []
	for term_value: Variant in terms:
		var term: String = str(term_value)
		clauses.append("""
			(
			  lower(COALESCE(r.title_sv, '') || ' ' || COALESCE(r.title_en, '') || ' ' || COALESCE(r.title_zh, '')) LIKE ? ESCAPE '!'
			  OR lower(COALESCE(r.description, '')) LIKE ? ESCAPE '!'
			  OR lower(COALESCE(r.source_tags_json, '')) LIKE ? ESCAPE '!'
			  OR EXISTS (
			    SELECT 1 FROM recipe_ingredients ri
			    WHERE ri.recipe_id = r.id AND lower(ri.original_text) LIKE ? ESCAPE '!'
			  )
			)
		""")
		var pattern: String = _like_pattern(term)
		bindings.append_array([pattern, pattern, pattern, pattern])
	var joiner: String = " AND " if require_all else " OR "
	return {"condition": "(" + joiner.join(clauses) + ")", "bindings": bindings}


func _build_relevance_ranking(terms: Array) -> Dictionary:
	if terms.is_empty():
		return {"expression": "0.0", "bindings": []}
	var clauses: Array[String] = []
	var bindings: Array = []
	for term_value: Variant in terms:
		var term: String = str(term_value)
		clauses.append("""
			(CASE WHEN lower(COALESCE(r.title_sv, '') || ' ' || COALESCE(r.title_en, '') || ' ' || COALESCE(r.title_zh, '')) LIKE ? ESCAPE '!' THEN 160 ELSE 0 END)
			+ (CASE WHEN lower(COALESCE(r.source_tags_json, '')) LIKE ? ESCAPE '!' THEN 70 ELSE 0 END)
			+ (CASE WHEN lower(COALESCE(r.description, '')) LIKE ? ESCAPE '!' THEN 40 ELSE 0 END)
			+ (CASE WHEN EXISTS (
			    SELECT 1 FROM recipe_ingredients ranked_ingredient
			    WHERE ranked_ingredient.recipe_id = r.id AND lower(ranked_ingredient.original_text) LIKE ? ESCAPE '!'
			  ) THEN 90 ELSE 0 END)
		""")
		var pattern: String = _like_pattern(term)
		bindings.append_array([pattern, pattern, pattern, pattern])
	return {"expression": " + ".join(clauses), "bindings": bindings}


func _load_ingredient_terms() -> void:
	var rows: Array = _query(
		"""
		SELECT i.chinese_simplified AS chinese,
		       i.english AS english,
		       COALESCE(NULLIF(i.ica_search_term, ''), i.swedish) AS swedish,
		       i.supermarket_label_sv AS supermarket,
		       COALESCE(alias.alias, '') AS alias
		FROM ingredients i
		LEFT JOIN ingredient_aliases alias ON alias.ingredient_id = i.id
		WHERE i.chinese_simplified != ''
		ORDER BY max(
		  length(i.chinese_simplified), length(i.english), length(i.swedish),
		  length(i.supermarket_label_sv), length(COALESCE(alias.alias, ''))
		) DESC, i.ingredient_id
		""",
		[],
	)
	for row_value: Variant in rows:
		if row_value is Dictionary:
			_ingredient_terms.append(row_value)


func _query(sql: String, bindings: Array) -> Array:
	if not _available:
		return []
	var success: bool = _database.query(sql) if bindings.is_empty() else _database.query_with_bindings(sql, bindings)
	if not success:
		_last_error = _database.error_message
		push_error("SQLite query failed: " + _last_error)
		return []
	var rows: Array = _database.query_result
	return rows


func _contains_any(text: String, terms: Array[String]) -> bool:
	for term: String in terms:
		if _contains_phrase(text, term) if _has_latin_character(term) else text.contains(term):
			return true
	return false


func _remove_terms(text: String, terms: Array[String]) -> String:
	var result: String = text
	for term: String in terms:
		if _has_latin_character(term):
			if _contains_phrase(result, term):
				result = _remove_phrase(result, term)
		else:
			result = result.replace(term, " ")
	return result


func _contains_phrase(text: String, phrase: String) -> bool:
	var search_from: int = 0
	while search_from < text.length():
		var match_at: int = text.find(phrase, search_from)
		if match_at < 0:
			return false
		var after_at: int = match_at + phrase.length()
		var has_boundary_before: bool = match_at == 0 or not _is_latin_word_character(text.substr(match_at - 1, 1))
		var has_boundary_after: bool = after_at >= text.length() or not _is_latin_word_character(text.substr(after_at, 1))
		if has_boundary_before and has_boundary_after:
			return true
		search_from = match_at + 1
	return false


func _remove_phrase(text: String, phrase: String) -> String:
	return text.replace(phrase, " ")


func _is_latin_word_character(character: String) -> bool:
	if character.is_empty():
		return false
	return character.to_lower() != character.to_upper() or character.is_valid_int()


func _has_latin_character(text: String) -> bool:
	for index: int in range(text.length()):
		var character: String = text.substr(index, 1)
		if character.to_lower() != character.to_upper():
			return true
	return false


func _like_pattern(term: String) -> String:
	var escaped: String = term.replace("!", "!!").replace("%", "!%").replace("_", "!_")
	return "%" + escaped + "%"


func _parse_json_array(value: Variant) -> Array:
	var parsed: Variant = JSON.parse_string(str(value))
	return parsed if parsed is Array else []


func _error_result() -> Dictionary:
	return {
		"ok": false, "items": [], "total": 0, "page": 0,
		"page_count": 1, "summary": _last_error,
	}
