extends SceneTree


func _initialize() -> void:
	var database: SQLite = SQLite.new()
	database.path = ProjectSettings.globalize_path("res://data/pregnancy_recipe_database.sqlite")
	database.verbosity_level = SQLite.QUIET
	if not database.open_db():
		push_error("SQLite open failed: " + database.error_message)
		quit(1)
		return
	if not database.query("PRAGMA query_only = ON; SELECT COUNT(*) AS recipe_count FROM recipes;"):
		push_error("SQLite query failed: " + database.error_message)
		database.close_db()
		quit(1)
		return
	var rows: Array = database.query_result
	var count: int = int(rows[0].get("recipe_count", 0)) if not rows.is_empty() else 0
	var semantic_ok: bool = database.query_with_bindings(
		"""
		SELECT COUNT(*) AS result_count
		FROM recipes r JOIN recipe_scores scores ON scores.recipe_id = r.id
		WHERE r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')
		  AND r.main_protein = ? AND scores.iron_score >= ?;
		""",
		["beef", 60],
	)
	var semantic_rows: Array = database.query_result
	var semantic_count: int = int(semantic_rows[0].get("result_count", 0)) if semantic_ok else 0
	var text_search_ok: bool = database.query_with_bindings(
		"""
		SELECT COUNT(*) AS result_count
		FROM recipes r
		WHERE r.pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION')
		  AND (
		    lower(COALESCE(r.title_sv, '') || ' ' || COALESCE(r.title_en, '') || ' ' || COALESCE(r.title_zh, '')) LIKE ?
		    OR EXISTS (
		      SELECT 1 FROM recipe_ingredients ri
		      WHERE ri.recipe_id = r.id AND lower(ri.original_text) LIKE ?
		    )
		  );
		""",
		["%lax%", "%lax%"],
	)
	var text_search_rows: Array = database.query_result
	var text_search_count: int = int(text_search_rows[0].get("result_count", 0)) if text_search_ok else 0
	database.close_db()
	if count != 23426:
		push_error("Unexpected recipe count: %d" % count)
		quit(1)
		return
	if semantic_count != 1048:
		push_error("Semantic SQLite query returned %d rows, expected 1048" % semantic_count)
		quit(1)
		return
	if text_search_count != 1242:
		push_error("Text SQLite query returned %d rows, expected 1242" % text_search_count)
		quit(1)
		return
	print("SQLite smoke test passed: %d recipes, %d semantic matches, %d text matches." % [
		count, semantic_count, text_search_count,
	])
	quit(0)
