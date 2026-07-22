extends SceneTree


func _initialize() -> void:
	var storage_path: String = "user://tests/planner_workflow_smoke.sqlite"
	_delete_test_database(storage_path)
	var core: SqliteRepository = SqliteRepository.new()
	var planner: PlannerRepository = PlannerRepository.new(storage_path, core)
	if not planner.is_available():
		_fail("Planner database unavailable: " + planner.last_error())
		return
	var search: Dictionary = core.search_recipes("", 0, 2)
	var recipes_value: Variant = search.get("items", [])
	var recipes: Array = recipes_value if recipes_value is Array else []
	if recipes.size() < 2:
		_fail("Planner test needs two safe recipes")
		return
	var week_start: String = "2026-07-20"
	var first_id: int = int(recipes[0].get("id", 0))
	var second_id: int = int(recipes[1].get("id", 0))
	if not bool(planner.set_meal(week_start, week_start, "BREAKFAST", first_id).get("ok", false)):
		_fail("Could not add breakfast: " + planner.last_error())
		return
	var friday: String = planner.date_for_offset(week_start, 4)
	if not bool(planner.set_meal(week_start, friday, "DINNER", second_id, 4.0).get("ok", false)):
		_fail("Could not add dinner: " + planner.last_error())
		return
	var week: Dictionary = planner.week_plan(week_start)
	if int((week.get("items", []) as Array).size()) != 2:
		_fail("Week plan did not persist both meals")
		return
	var shopping: Dictionary = planner.generate_shopping_list(week_start)
	var shopping_items: Array = shopping.get("items", [])
	if not bool(shopping.get("ok", false)) or shopping_items.is_empty():
		_fail("Shopping list was not generated from real recipe ingredients")
		return
	var olive_oil_rows: int = 0
	for shopping_item_value: Variant in shopping_items:
		if shopping_item_value is Dictionary and str(shopping_item_value.get("display_name", "")).to_lower().contains("olivolja"):
			olive_oil_rows += 1
	if olive_oil_rows > 1:
		_fail("Convertible oil units were not merged into one shopping row")
		return
	var first_item: Dictionary = shopping_items[0]
	if not bool(planner.toggle_shopping_item(int(first_item.get("id", 0)), true).get("ok", false)):
		_fail("Shopping item could not be checked")
		return
	var refreshed: Dictionary = planner.shopping_list(week_start)
	if int((refreshed.get("items", []) as Array)[0].get("checked", 0)) != 1:
		_fail("Shopping check state was not persisted")
		return
	if not bool(planner.remove_meal(week_start, week_start, "BREAKFAST").get("ok", false)):
		_fail("Meal could not be removed")
		return
	if int((planner.week_plan(week_start).get("items", []) as Array).size()) != 1:
		_fail("Meal removal was not persisted")
		return
	print("Planner workflow smoke test passed: create/edit week, hydrate recipes, aggregate and check shopping list.")
	quit(0)


func _delete_test_database(storage_path: String) -> void:
	var absolute: String = ProjectSettings.globalize_path(storage_path)
	for suffix: String in ["", "-wal", "-shm"]:
		var target: String = absolute + suffix
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
