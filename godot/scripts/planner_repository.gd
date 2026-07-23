class_name PlannerRepository
extends RefCounted

const DEFAULT_PATH: String = "user://planner/gravid_recipe_planner.sqlite"
const MEAL_SLOTS: Array[String] = ["BREAKFAST", "LUNCH", "DINNER"]

var _database: SQLite = SQLite.new()
var _core: SqliteRepository
var _available: bool = false
var _last_error: String = ""
var _storage_path: String


func _init(storage_path: String = DEFAULT_PATH, core_repository: SqliteRepository = null) -> void:
	_storage_path = storage_path
	_core = core_repository if core_repository != null else SqliteRepository.new()
	var absolute_path: String = ProjectSettings.globalize_path(storage_path)
	var parent: String = absolute_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent):
		var directory_error: Error = DirAccess.make_dir_recursive_absolute(parent)
		if directory_error != OK:
			_last_error = "无法创建周食谱目录（错误 %d）" % directory_error
			return
	_database.path = absolute_path
	_database.verbosity_level = SQLite.QUIET
	_available = _database.open_db()
	if not _available:
		_last_error = _database.error_message
		return
	_available = _initialize_schema()


func is_available() -> bool:
	return _available and _core.is_available()


func last_error() -> String:
	return _last_error if not _last_error.is_empty() else _core.last_error()


func storage_path() -> String:
	return _storage_path


func current_week_start() -> String:
	var now: Dictionary = Time.get_datetime_dict_from_system()
	var weekday: int = int(now.get("weekday", 1))
	var days_since_monday: int = (weekday + 6) % 7
	var midday: Dictionary = {
		"year": int(now.get("year", 2026)), "month": int(now.get("month", 1)),
		"day": int(now.get("day", 1)), "hour": 12, "minute": 0, "second": 0,
	}
	var unix_time: int = int(Time.get_unix_time_from_datetime_dict(midday)) - days_since_monday * 86400
	return Time.get_date_string_from_unix_time(unix_time)


func date_for_offset(week_start: String, day_offset: int) -> String:
	var unix_time: int = int(Time.get_unix_time_from_datetime_string(week_start + "T12:00:00"))
	return Time.get_date_string_from_unix_time(unix_time + day_offset * 86400)


func ensure_week(week_start: String, name: String = "我的周食谱") -> Dictionary:
	if not is_available() or not _valid_date(week_start):
		return _failure("无效的周开始日期")
	var end_date: String = date_for_offset(week_start, 6)
	if not _write(
		"""
		INSERT INTO menu_plans(name, start_date, end_date, adults, updated_at)
		VALUES (?, ?, ?, 2, CURRENT_TIMESTAMP)
		ON CONFLICT(start_date) DO UPDATE SET updated_at = CURRENT_TIMESTAMP
		""",
		[name, week_start, end_date],
	):
		return _failure(_last_error)
	var rows: Array = _query(
		"SELECT id, name, start_date, end_date, adults FROM menu_plans WHERE start_date = ? LIMIT 1",
		[week_start],
	)
	return {"ok": true, "plan": rows[0]} if not rows.is_empty() else _failure("周食谱创建后无法读取")


func week_plan(week_start: String) -> Dictionary:
	var ensured: Dictionary = ensure_week(week_start)
	if not bool(ensured.get("ok", false)):
		return ensured
	var plan_value: Variant = ensured.get("plan", {})
	var plan: Dictionary = plan_value if plan_value is Dictionary else {}
	var items: Array = _query(
		"""
		SELECT id, recipe_id, meal_date, meal_slot, servings, locked
		FROM menu_plan_items
		WHERE menu_plan_id = ?
		ORDER BY meal_date,
		  CASE meal_slot WHEN 'BREAKFAST' THEN 1 WHEN 'LUNCH' THEN 2 ELSE 3 END
		""",
		[int(plan.get("id", 0))],
	)
	var hydrated: Array[Dictionary] = []
	for item_value: Variant in items:
		if item_value is not Dictionary:
			continue
		var item: Dictionary = item_value.duplicate(true)
		item["recipe"] = _core.recipe_summary(int(item.get("recipe_id", 0)))
		hydrated.append(item)
	return {"ok": true, "plan": plan, "items": hydrated}


func set_meal(
	week_start: String,
	meal_date: String,
	meal_slot: String,
	recipe_id: int,
	servings: float = 2.0,
) -> Dictionary:
	if not MEAL_SLOTS.has(meal_slot):
		return _failure("无效餐次")
	if recipe_id <= 0 or _core.recipe_summary(recipe_id).is_empty():
		return _failure("菜谱不存在或不适合加入孕期周食谱")
	var ensured: Dictionary = ensure_week(week_start)
	if not bool(ensured.get("ok", false)):
		return ensured
	var plan: Dictionary = ensured.get("plan", {})
	if meal_date < week_start or meal_date > str(plan.get("end_date", week_start)):
		return _failure("餐次日期不在当前周")
	var success: bool = _write(
		"""
		INSERT INTO menu_plan_items(
		  menu_plan_id, recipe_id, meal_date, meal_slot, servings, updated_at
		) VALUES (?, ?, ?, ?, ?, CURRENT_TIMESTAMP)
		ON CONFLICT(menu_plan_id, meal_date, meal_slot) DO UPDATE SET
		  recipe_id = excluded.recipe_id, servings = excluded.servings,
		  updated_at = CURRENT_TIMESTAMP
		""",
		[int(plan.get("id", 0)), recipe_id, meal_date, meal_slot, maxf(0.5, servings)],
	)
	return {"ok": success, "recipe_id": recipe_id, "meal_date": meal_date, "meal_slot": meal_slot} if success else _failure(_last_error)


func remove_meal(week_start: String, meal_date: String, meal_slot: String) -> Dictionary:
	var ensured: Dictionary = ensure_week(week_start)
	if not bool(ensured.get("ok", false)):
		return ensured
	var plan: Dictionary = ensured.get("plan", {})
	var success: bool = _write(
		"DELETE FROM menu_plan_items WHERE menu_plan_id = ? AND meal_date = ? AND meal_slot = ?",
		[int(plan.get("id", 0)), meal_date, meal_slot],
	)
	return {"ok": success} if success else _failure(_last_error)


func clear_week(week_start: String) -> Dictionary:
	var ensured: Dictionary = ensure_week(week_start)
	if not bool(ensured.get("ok", false)):
		return ensured
	var plan: Dictionary = ensured.get("plan", {})
	var success: bool = _write(
		"DELETE FROM menu_plan_items WHERE menu_plan_id = ?", [int(plan.get("id", 0))]
	)
	return {"ok": success} if success else _failure(_last_error)


func auto_fill_dinners(week_start: String) -> Dictionary:
	var week: Dictionary = week_plan(week_start)
	if not bool(week.get("ok", false)):
		return week
	var occupied: Dictionary = {}
	var items_value: Variant = week.get("items", [])
	var existing_items: Array = items_value if items_value is Array else []
	for item_value: Variant in existing_items:
		if item_value is Dictionary and str(item_value.get("meal_slot", "")) == "DINNER":
			occupied[str(item_value.get("meal_date", ""))] = true
	var empty_dates: Array[String] = []
	for day_index: int in range(7):
		var date: String = date_for_offset(week_start, day_index)
		if not occupied.has(date):
			empty_dates.append(date)
	if empty_dates.is_empty():
		return {"ok": true, "added": 0, "message": "七天晚餐都已安排"}
	var search: Dictionary = _core.search_recipes("", 0, 100)
	var candidates_value: Variant = search.get("items", [])
	var candidates: Array = candidates_value if candidates_value is Array else []
	var generated: Dictionary = WeeklyMenuGenerator.new().generate(
		candidates, {"meal_count": empty_dates.size()}
	)
	var selected_value: Variant = generated.get("recipes", [])
	var selected: Array = selected_value if selected_value is Array else []
	var added: int = 0
	for index: int in range(mini(empty_dates.size(), selected.size())):
		var recipe_value: Variant = selected[index]
		if recipe_value is not Dictionary:
			continue
		var result: Dictionary = set_meal(
			week_start, empty_dates[index], "DINNER", int(recipe_value.get("id", 0)), 2.0
		)
		added += int(bool(result.get("ok", false)))
	return {"ok": added > 0, "added": added, "requested": empty_dates.size()}


func is_favorite(recipe_id: int) -> bool:
	if not is_available() or recipe_id <= 0:
		return false
	var rows: Array = _query("SELECT id FROM favorite_recipes WHERE recipe_id = ? LIMIT 1", [recipe_id])
	return not rows.is_empty()


func add_favorite(recipe_id: int) -> Dictionary:
	if recipe_id <= 0 or _core.recipe_summary(recipe_id).is_empty():
		return _failure("菜谱不存在，无法收藏")
	var success: bool = _write(
		"INSERT OR IGNORE INTO favorite_recipes(recipe_id) VALUES (?)", [recipe_id]
	)
	return {"ok": success, "recipe_id": recipe_id, "favorite": true} if success else _failure(_last_error)


func remove_favorite(recipe_id: int) -> Dictionary:
	var success: bool = _write("DELETE FROM favorite_recipes WHERE recipe_id = ?", [recipe_id])
	return {"ok": success, "recipe_id": recipe_id, "favorite": false} if success else _failure(_last_error)


func toggle_favorite(recipe_id: int) -> Dictionary:
	return remove_favorite(recipe_id) if is_favorite(recipe_id) else add_favorite(recipe_id)


func list_favorites(requested_page: int = 0, page_size: int = 20) -> Dictionary:
	if not is_available():
		return {"ok": false, "items": [], "total": 0, "page": 0, "page_count": 1, "summary": last_error()}
	var count_rows: Array = _query("SELECT COUNT(*) AS result_count FROM favorite_recipes", [])
	var total: int = int(count_rows[0].get("result_count", 0)) if not count_rows.is_empty() else 0
	var page_count: int = maxi(1, ceili(float(total) / float(page_size)))
	var page: int = clampi(requested_page, 0, page_count - 1)
	var rows: Array = _query(
		"SELECT recipe_id FROM favorite_recipes ORDER BY created_at DESC LIMIT ? OFFSET ?",
		[page_size, page * page_size],
	)
	var items: Array[Dictionary] = []
	for row_value: Variant in rows:
		if row_value is not Dictionary:
			continue
		var recipe_id: int = int(row_value.get("recipe_id", 0))
		var summary: Dictionary = _core.recipe_summary(recipe_id)
		if not summary.is_empty():
			items.append(summary)
	return {
		"ok": true, "items": items, "total": total, "page": page,
		"page_count": page_count, "summary": "我的收藏",
	}


func record_search(query: String) -> void:
	var clean_query: String = query.strip_edges()
	if clean_query.is_empty() or not is_available():
		return
	_write("DELETE FROM recipe_search_history WHERE query = ?", [clean_query])
	_write("INSERT INTO recipe_search_history(query) VALUES (?)", [clean_query])
	_write(
		"""
		DELETE FROM recipe_search_history WHERE id NOT IN (
		  SELECT id FROM recipe_search_history ORDER BY created_at DESC LIMIT 12
		)
		""",
		[],
	)


func recent_searches(limit: int = 8) -> Array[String]:
	var results: Array[String] = []
	if not is_available():
		return results
	var rows: Array = _query(
		"SELECT query FROM recipe_search_history ORDER BY created_at DESC LIMIT ?",
		[limit],
	)
	for row_value: Variant in rows:
		if row_value is Dictionary:
			results.append(str(row_value.get("query", "")))
	return results


func generate_shopping_list(week_start: String) -> Dictionary:
	var week: Dictionary = week_plan(week_start)
	if not bool(week.get("ok", false)):
		return week
	var plan: Dictionary = week.get("plan", {})
	var items_value: Variant = week.get("items", [])
	var plan_items: Array = items_value if items_value is Array else []
	var aggregated: Dictionary = {}
	for plan_item_value: Variant in plan_items:
		if plan_item_value is not Dictionary:
			continue
		var plan_item: Dictionary = plan_item_value
		var details: Dictionary = _core.recipe_details(int(plan_item.get("recipe_id", 0)))
		if not bool(details.get("ok", false)):
			continue
		var recipe: Dictionary = details.get("recipe", {})
		var recipe_servings: float = _numeric(recipe.get("servings", null), 0.0)
		var requested_servings: float = _numeric(plan_item.get("servings", null), 2.0)
		var scale: float = requested_servings / recipe_servings if recipe_servings > 0.0 else 1.0
		var title: String = _recipe_title(recipe)
		var ingredients_value: Variant = details.get("ingredients", [])
		var ingredients: Array = ingredients_value if ingredients_value is Array else []
		for ingredient_value: Variant in ingredients:
			if ingredient_value is not Dictionary:
				continue
			_aggregate_ingredient(aggregated, ingredient_value, title, scale)
	var list_id: int = _replace_shopping_list(plan, aggregated)
	if list_id <= 0:
		return _failure(_last_error)
	var result: Dictionary = shopping_list(week_start)
	result["generated"] = true
	return result


func shopping_list(week_start: String) -> Dictionary:
	var plans: Array = _query("SELECT id, name FROM menu_plans WHERE start_date = ? LIMIT 1", [week_start])
	if plans.is_empty():
		return {"ok": true, "list": {}, "items": []}
	var plan: Dictionary = plans[0]
	var lists: Array = _query(
		"SELECT id, name, created_at, updated_at FROM shopping_lists WHERE menu_plan_id = ? LIMIT 1",
		[int(plan.get("id", 0))],
	)
	if lists.is_empty():
		return {"ok": true, "list": {}, "items": []}
	var shopping: Dictionary = lists[0]
	var items: Array = _query(
		"""
		SELECT id, item_key, ingredient_id, display_name, original_text,
		       quantity_needed, unit, department, recipe_references_json,
		       search_term, lactose_free_required, pregnancy_note,
		       substitution, checked
		FROM shopping_list_items
		WHERE shopping_list_id = ?
		ORDER BY department, display_name, id
		""",
		[int(shopping.get("id", 0))],
	)
	for item_value: Variant in items:
		if item_value is Dictionary:
			item_value["recipe_references"] = _parse_array(item_value.get("recipe_references_json", "[]"))
	return {"ok": true, "list": shopping, "items": items}


func toggle_shopping_item(item_id: int, checked: bool) -> Dictionary:
	var success: bool = _write(
		"UPDATE shopping_list_items SET checked = ? WHERE id = ?", [int(checked), item_id]
	)
	return {"ok": success} if success else _failure(_last_error)


func _initialize_schema() -> bool:
	var schema: String = """
	PRAGMA foreign_keys = ON;
	CREATE TABLE IF NOT EXISTS menu_plans(
	  id INTEGER PRIMARY KEY, name TEXT NOT NULL, start_date TEXT NOT NULL UNIQUE,
	  end_date TEXT NOT NULL, adults INTEGER NOT NULL DEFAULT 2,
	  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
	  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE TABLE IF NOT EXISTS menu_plan_items(
	  id INTEGER PRIMARY KEY,
	  menu_plan_id INTEGER NOT NULL REFERENCES menu_plans(id) ON DELETE CASCADE,
	  recipe_id INTEGER NOT NULL, meal_date TEXT NOT NULL,
	  meal_slot TEXT NOT NULL CHECK(meal_slot IN ('BREAKFAST','LUNCH','DINNER')),
	  servings REAL NOT NULL DEFAULT 2, locked INTEGER NOT NULL DEFAULT 0,
	  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
	  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
	  UNIQUE(menu_plan_id, meal_date, meal_slot)
	);
	CREATE TABLE IF NOT EXISTS shopping_lists(
	  id INTEGER PRIMARY KEY,
	  menu_plan_id INTEGER NOT NULL UNIQUE REFERENCES menu_plans(id) ON DELETE CASCADE,
	  name TEXT NOT NULL, created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
	  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE TABLE IF NOT EXISTS shopping_list_items(
	  id INTEGER PRIMARY KEY,
	  shopping_list_id INTEGER NOT NULL REFERENCES shopping_lists(id) ON DELETE CASCADE,
	  item_key TEXT NOT NULL, ingredient_id INTEGER, display_name TEXT NOT NULL,
	  original_text TEXT, quantity_needed REAL, unit TEXT, department TEXT NOT NULL,
	  recipe_references_json TEXT NOT NULL DEFAULT '[]', search_term TEXT,
	  lactose_free_required INTEGER NOT NULL DEFAULT 0, pregnancy_note TEXT,
	  substitution TEXT, checked INTEGER NOT NULL DEFAULT 0,
	  UNIQUE(shopping_list_id, item_key)
	);
	CREATE TABLE IF NOT EXISTS favorite_recipes(
	  id INTEGER PRIMARY KEY, recipe_id INTEGER NOT NULL UNIQUE,
	  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE TABLE IF NOT EXISTS recipe_search_history(
	  id INTEGER PRIMARY KEY, query TEXT NOT NULL,
	  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	"""
	if not _database.query(schema):
		_last_error = _database.error_message
		return false
	return true


func _aggregate_ingredient(
	aggregated: Dictionary,
	ingredient: Dictionary,
	recipe_title: String,
	scale: float,
) -> void:
	var ingredient_id: int = _integer(ingredient.get("ingredient_id", null), 0)
	var original: String = str(ingredient.get("original_text", "")).strip_edges()
	var section: String = _clean_nullable(ingredient.get("preparation_note", null))
	if not section.is_empty() and original.begins_with("[" + section + "]"):
		original = original.trim_prefix("[" + section + "]").strip_edges()
	var unit: String = _clean_nullable(ingredient.get("unit", null)).to_lower()
	var quantity_value: Variant = ingredient.get("quantity", null)
	var has_quantity: bool = quantity_value != null and str(quantity_value) != "<null>"
	var quantity: float = _numeric(quantity_value, 0.0) * scale if has_quantity else 0.0
	var canonical: Dictionary = _canonical_measure(quantity, unit)
	quantity = float(canonical.get("quantity", quantity))
	unit = str(canonical.get("unit", unit))
	var base_key: String = "id:%d" % ingredient_id if ingredient_id > 0 else "text:" + original.to_lower()
	var key: String = base_key + "|unit:" + unit
	if not aggregated.has(key):
		var display_name: String = str(ingredient.get("supermarket_label_sv", "")).strip_edges()
		if display_name.is_empty() or display_name == "<null>":
			display_name = original
		aggregated[key] = {
			"item_key": key, "ingredient_id": ingredient_id,
			"display_name": display_name, "original_text": original,
			"quantity_needed": quantity if has_quantity else null,
			"unit": unit, "department": _department(str(ingredient.get("category", ""))),
			"recipe_references": [recipe_title],
			"search_term": _clean_nullable(ingredient.get("ica_search_term", "")),
			"lactose_free_required": int(not _clean_nullable(ingredient.get("lactose_free_alternative", "")).is_empty()),
			"pregnancy_note": _clean_nullable(ingredient.get("pregnancy_notes", "")),
			"substitution": _substitution_text(ingredient),
		}
		return
	var existing: Dictionary = aggregated[key]
	if existing.get("quantity_needed", null) != null and has_quantity:
		existing["quantity_needed"] = _numeric(existing.get("quantity_needed", null), 0.0) + quantity
	elif not has_quantity:
		existing["quantity_needed"] = null
	var references: Array = existing.get("recipe_references", [])
	if not references.has(recipe_title):
		references.append(recipe_title)
	existing["recipe_references"] = references
	aggregated[key] = existing


func _replace_shopping_list(plan: Dictionary, aggregated: Dictionary) -> int:
	var plan_id: int = int(plan.get("id", 0))
	if not _write(
		"""
		INSERT INTO shopping_lists(menu_plan_id, name, updated_at)
		VALUES (?, ?, CURRENT_TIMESTAMP)
		ON CONFLICT(menu_plan_id) DO UPDATE SET
		  name = excluded.name, updated_at = CURRENT_TIMESTAMP
		""",
		[plan_id, "%s 采购清单" % str(plan.get("name", "我的周食谱"))],
	):
		return 0
	var rows: Array = _query("SELECT id FROM shopping_lists WHERE menu_plan_id = ?", [plan_id])
	if rows.is_empty():
		return 0
	var list_id: int = int(rows[0].get("id", 0))
	if not _write("DELETE FROM shopping_list_items WHERE shopping_list_id = ?", [list_id]):
		return 0
	for item_value: Variant in aggregated.values():
		if item_value is not Dictionary:
			continue
		var item: Dictionary = item_value
		if not _write(
			"""
			INSERT INTO shopping_list_items(
			  shopping_list_id, item_key, ingredient_id, display_name, original_text,
			  quantity_needed, unit, department, recipe_references_json, search_term,
			  lactose_free_required, pregnancy_note, substitution, checked
			) VALUES (?, ?, NULLIF(?, 0), ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0)
			""",
			[
				list_id, item.get("item_key", ""), int(item.get("ingredient_id", 0)),
				item.get("display_name", ""), item.get("original_text", ""),
				item.get("quantity_needed", null), item.get("unit", ""),
				item.get("department", "其他"),
				JSON.stringify(item.get("recipe_references", [])),
				item.get("search_term", ""), int(item.get("lactose_free_required", 0)),
				item.get("pregnancy_note", ""), item.get("substitution", ""),
			],
		):
			return 0
	return list_id


func _recipe_title(recipe: Dictionary) -> String:
	var chinese: String = _clean_nullable(recipe.get("title_zh", ""))
	return chinese if not chinese.is_empty() else str(recipe.get("title_sv", "未命名食谱"))


func _department(category: String) -> String:
	var departments: Dictionary = {
		"VEGETABLES": "果蔬", "FRUIT": "果蔬", "MEAT": "肉类",
		"SEAFOOD": "鱼和海鲜", "DAIRY": "乳品和无乳糖",
		"GRAINS": "干货", "LEGUMES": "干货", "NUTS_SEEDS": "干货",
		"CONDIMENTS": "调味料", "SPICES": "调味料",
	}
	return str(departments.get(category, "其他"))


func _canonical_measure(quantity: float, unit: String) -> Dictionary:
	var conversions: Dictionary = {
		"kg": {"unit": "g", "factor": 1000.0},
		"hg": {"unit": "g", "factor": 100.0},
		"g": {"unit": "g", "factor": 1.0},
		"l": {"unit": "ml", "factor": 1000.0},
		"dl": {"unit": "ml", "factor": 100.0},
		"cl": {"unit": "ml", "factor": 10.0},
		"ml": {"unit": "ml", "factor": 1.0},
		"msk": {"unit": "ml", "factor": 15.0},
		"tsk": {"unit": "ml", "factor": 5.0},
		"krm": {"unit": "ml", "factor": 1.0},
	}
	if not conversions.has(unit):
		return {"quantity": quantity, "unit": unit}
	var conversion: Dictionary = conversions[unit]
	return {
		"quantity": quantity * float(conversion.get("factor", 1.0)),
		"unit": str(conversion.get("unit", unit)),
	}


func _substitution_text(ingredient: Dictionary) -> String:
	var lactose_free: String = _clean_nullable(ingredient.get("lactose_free_alternative", ""))
	if not lactose_free.is_empty():
		return lactose_free
	var substitutions: Array = _parse_array(ingredient.get("substitution_options_json", "[]"))
	var strings: PackedStringArray = []
	for value: Variant in substitutions:
		strings.append(str(value))
	return "、".join(strings)


func _clean_nullable(value: Variant) -> String:
	if value == null:
		return ""
	var text: String = str(value)
	return "" if text == "<null>" or text == "Null" else text.strip_edges()


func _numeric(value: Variant, fallback: float) -> float:
	if value == null:
		return fallback
	var text: String = str(value)
	if text == "<null>" or text == "Null" or not text.is_valid_float():
		return fallback
	return text.to_float()


func _integer(value: Variant, fallback: int) -> int:
	if value == null:
		return fallback
	var text: String = str(value)
	if text == "<null>" or text == "Null" or not text.is_valid_int():
		return fallback
	return text.to_int()


func _parse_array(value: Variant) -> Array:
	var text: String = _clean_nullable(value)
	if text.is_empty():
		return []
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Array else []


func _valid_date(value: String) -> bool:
	return value.length() == 10 and value[4] == "-" and value[7] == "-"


func _query(sql: String, bindings: Array) -> Array:
	if not _available:
		return []
	var success: bool = _database.query(sql) if bindings.is_empty() else _database.query_with_bindings(sql, bindings)
	if not success:
		_last_error = _database.error_message
		return []
	return _database.query_result


func _write(sql: String, bindings: Array) -> bool:
	if not _available:
		return false
	var success: bool = _database.query(sql) if bindings.is_empty() else _database.query_with_bindings(sql, bindings)
	if not success:
		_last_error = _database.error_message
	return success


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
