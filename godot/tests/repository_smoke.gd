extends SceneTree


func _initialize() -> void:
	var repository: SqliteRepository = SqliteRepository.new()
	if not repository.is_available():
		push_error("Repository unavailable: " + repository.last_error())
		quit(1)
		return
	var daily: Dictionary = repository.daily_featured_recipes(20260722, 8)
	var daily_again: Dictionary = repository.daily_featured_recipes(20260722, 8)
	var next_day: Dictionary = repository.daily_featured_recipes(20260723, 8)
	var daily_items: Array = daily.get("items", []) as Array
	var daily_again_items: Array = daily_again.get("items", []) as Array
	var next_day_items: Array = next_day.get("items", []) as Array
	if daily_items.size() != 8 or daily_again_items.size() != 8 or next_day_items.size() != 8:
		push_error("Daily featured selection did not return eight recipes")
		quit(1)
		return
	var daily_ids: Array[int] = []
	var daily_again_ids: Array[int] = []
	var next_day_ids: Array[int] = []
	var daily_seen: Dictionary = {}
	for index: int in range(8):
		var item: Dictionary = daily_items[index]
		daily_ids.append(int(item.get("id", 0)))
		daily_seen[daily_ids[index]] = true
		daily_again_ids.append(int((daily_again_items[index] as Dictionary).get("id", 0)))
		next_day_ids.append(int((next_day_items[index] as Dictionary).get("id", 0)))
		if str(item.get("pregnancy_status", "")) != "SAFE" or int(item.get("total_minutes", 0)) > 45:
			push_error("Daily featured recipe violated the safety/time boundary: " + str(item))
			quit(1)
			return
	if daily_ids != daily_again_ids or daily_ids == next_day_ids or daily_seen.size() != daily_ids.size():
		push_error("Daily featured selection was not deterministic, rotating or unique")
		quit(1)
		return

	var beef: Dictionary = repository.search_recipes("补铁牛肉", 0, 4)
	var beef_items_value: Variant = beef.get("items", [])
	var beef_items: Array = beef_items_value if beef_items_value is Array else []
	if int(beef.get("total", 0)) != 1048 or beef_items.size() != 4:
		push_error("Real beef search failed: " + str(beef))
		quit(1)
		return

	var tomato: Dictionary = repository.search_recipes("番茄牛肉", 0, 4)
	if int(tomato.get("total", 0)) < 100:
		push_error("Translated ingredient search failed: " + str(tomato))
		quit(1)
		return

	var smart_cases: Array[Dictionary] = [
		{"query": "30 分钟内 高纤维 无乳糖 鸡肉", "summary": ["纤维评分", "无乳糖", "鸡肉", "≤ 30 分钟"]},
		{"query": "补钙 三文鱼 30分钟", "summary": ["钙评分", "三文鱼", "≤ 30 分钟"]},
		{"query": "简单 省钱 不含坚果", "summary": ["易做评分", "预算评分", "不含坚果"]},
		{"query": "适合孕妇、补铁、又不容易便秘的牛肉菜", "summary": ["铁评分", "便秘友好", "牛肉"]},
		{"query": "不要洋葱的鸡肉，30分钟内", "summary": ["不含 洋葱", "鸡肉", "≤ 30 分钟"]},
		{"query": "Pregnancy-safe fish recipes under 30 minutes", "summary": ["鱼类", "≤ 30 分钟"]},
		{"query": "Visa laktosfria ICA-recept med lax", "summary": ["无乳糖", "lax"]},
	]
	for smart_case: Dictionary in smart_cases:
		var smart_query: String = str(smart_case.get("query", ""))
		var smart_result: Dictionary = repository.search_recipes(smart_query, 0, 4)
		if int(smart_result.get("total", 0)) <= 0:
			push_error("Smart search returned no results: " + str(smart_result))
			quit(1)
			return
		var smart_summary: String = str(smart_result.get("summary", ""))
		var expected_summary_value: Variant = smart_case.get("summary", [])
		if expected_summary_value is Array:
			for fragment_value: Variant in expected_summary_value:
				if not smart_summary.contains(str(fragment_value)):
					push_error("Smart search missed parsed intent '%s': %s" % [str(fragment_value), str(smart_result)])
					quit(1)
					return
		print("Smart search '%s': %d (%s)" % [
			smart_query, int(smart_result.get("total", 0)), smart_summary,
		])

	# Pair one real term with a deliberately absent token so the exact AND search
	# cannot become valid merely because the source catalogue gains a new recipe.
	var related: Dictionary = repository.search_recipes("lax codextermdoesnotexist", 0, 4)
	if int(related.get("total", 0)) <= 0 or not bool(related.get("relaxed_text", false)):
		push_error("Related-result fallback failed: " + str(related))
		quit(1)
		return

	var relaxed_goals: Dictionary = repository.search_recipes(
		"15分钟 高蛋白 高纤维 补铁 补钙 omega3 简单 省钱 牛肉", 0, 4,
	)
	if int(relaxed_goals.get("total", 0)) <= 0 or not bool(relaxed_goals.get("relaxed_goals", false)):
		push_error("Goal-threshold fallback failed: " + str(relaxed_goals))
		quit(1)
		return

	var injected: Dictionary = repository.search_recipes("%' OR 1=1 --", 0, 4)
	if int(injected.get("total", 0)) == 23426:
		push_error("Search bindings allowed SQL injection: " + str(injected))
		quit(1)
		return

	var dictionary: Dictionary = repository.search_dictionary("三文鱼", 0, 4)
	if int(dictionary.get("total", 0)) < 1:
		push_error("Dictionary search failed: " + str(dictionary))
		quit(1)
		return

	var review: Dictionary = repository.search_review_queue("", 0, 4)
	if int(review.get("total", 0)) != 27:
		push_error("Review queue search failed: " + str(review))
		quit(1)
		return

	print("Repository smoke test passed: 补铁牛肉=%d, 番茄牛肉=%d, review=%d." % [
		int(beef.get("total", 0)), int(tomato.get("total", 0)), int(review.get("total", 0)),
	])
	quit(0)
