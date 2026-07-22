extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var storage_path: String = "user://tests/planner_ui_smoke.sqlite"
	_delete_test_database(storage_path)
	var scene_resource: Resource = load("res://godot/scenes/Main.tscn")
	if scene_resource is not PackedScene:
		_fail("Main scene could not be loaded")
		return
	var main: Control = scene_resource.instantiate()
	root.add_child(main)
	await process_frame
	var core: SqliteRepository = main.repository
	var store: PlannerRepository = PlannerRepository.new(storage_path, core)
	main.planner_store = store
	main.planner_page.configure(store)
	main.shopping_page.configure(store)
	main.meal_slot_dialog.configure(store, core)
	main.add_to_plan_dialog.configure(store, core)

	var local_recipe: Dictionary = core.recipe_for_url(
		"https://www.ica.se/recept/gul-habanerosoppa-med-vitlokskrutonger-3/"
	)
	var recipe_id: int = int(local_recipe.get("id", 0))
	if recipe_id <= 0:
		_fail("Known local ICA recipe was not found")
		return
	main._show_recipe_detail(recipe_id)
	await process_frame
	var detail_content: RichTextLabel = main.get_node("Shell/MainMargin/MainContent/RecipeDetail/Margin/Layout/DetailContent")
	var detail_text: String = detail_content.get_parsed_text()
	if not detail_text.contains("配料") or not detail_text.contains("做法") or not detail_text.contains("Blanda"):
		_fail("Local recipe detail did not render stored ingredients and instructions")
		return

	var week_start: String = "2026-07-20"
	main.add_to_plan_dialog.open_recipe(recipe_id, week_start)
	main.add_to_plan_dialog._confirm_add()
	await process_frame
	var planned: Dictionary = store.week_plan(week_start)
	if int((planned.get("items", []) as Array).size()) != 1:
		_fail("Add-to-week dialog did not persist the recipe")
		return

	main.planner_page.show_week(week_start)
	main._show_screen("每周计划")
	await process_frame
	var planner_tree: Tree = main.get_node("Shell/MainMargin/MainContent/WeeklyPlanner/Margin/Layout/PlannerTree")
	var planner_root: TreeItem = planner_tree.get_root()
	if planner_root == null or planner_root.get_child_count() != 7:
		_fail("Weekly planner did not render seven editable days")
		return

	main._generate_and_show_shopping(week_start)
	await process_frame
	var shopping_tree: Tree = main.get_node("Shell/MainMargin/MainContent/ShoppingList/Margin/Layout/ShoppingTree")
	var shopping_root: TreeItem = shopping_tree.get_root()
	if not main.shopping_page.visible or shopping_root == null or shopping_root.get_child_count() == 0:
		_fail("One-click shopping generation did not render grouped real ingredients")
		return

	# Exercise the larger multi-recipe list that previously re-entered refresh
	# from Tree.item_edited and freed the root during rendering.
	var full_week: String = "2026-07-27"
	var fill_result: Dictionary = store.auto_fill_dinners(full_week)
	if int(fill_result.get("added", 0)) != 7:
		_fail("Could not prepare a seven-recipe shopping-list regression case")
		return
	main._generate_and_show_shopping(full_week)
	await process_frame
	for refresh_index: int in range(3):
		main.shopping_page.refresh()
	var full_result: Dictionary = store.shopping_list(full_week)
	var full_items: Array = full_result.get("items", []) as Array
	shopping_root = shopping_tree.get_root()
	if full_items.size() < 20 or shopping_root == null or shopping_root.get_child_count() == 0:
		_fail("Large shopping list did not survive repeated Tree rendering")
		return
	print("Planner UI smoke test passed: local detail, add-to-week, seven-day planner and one-click shopping list.")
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
