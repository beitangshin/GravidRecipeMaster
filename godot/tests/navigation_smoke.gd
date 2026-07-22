extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene_resource: Resource = load("res://godot/scenes/Main.tscn")
	if scene_resource is not PackedScene:
		_fail("Main scene could not be loaded")
		return

	var main: Node = scene_resource.instantiate()
	root.add_child(main)
	await process_frame

	var hero: Control = main.get_node("%Hero")
	var module_page: Control = main.get_node("%ModulePage")
	var assistant_page: Control = main.get_node("Shell/MainMargin/MainContent/AssistantPage")
	var detail_page: Control = main.get_node("Shell/MainMargin/MainContent/RecipeDetail")
	var planner_page: Control = main.get_node("Shell/MainMargin/MainContent/WeeklyPlanner")
	var shopping_page: Control = main.get_node("Shell/MainMargin/MainContent/ShoppingList")
	var screen_title: Label = main.get_node("%ScreenTitle")
	var module_title: Label = main.get_node("%ModuleTitle")
	var featured_position: Label = main.get_node("%FeaturedPosition")
	var featured_timer: Timer = main.get_node("%FeaturedTimer")
	if main.featured_recipes.size() != 8 or featured_position.text != "1 / 8" or featured_timer.is_stopped():
		_fail("Daily featured carousel did not load eight autoplay recipes")
		return
	var first_featured_id: int = main.featured_recipe_id
	featured_timer.wait_time = 0.05
	featured_timer.start()
	await featured_timer.timeout
	featured_timer.stop()
	featured_timer.wait_time = 7.0
	await process_frame
	if main.featured_recipe_id == first_featured_id or featured_position.text != "2 / 8":
		_fail("Daily featured carousel did not advance automatically")
		return
	main.call("_previous_featured")
	await process_frame
	if main.featured_recipe_id != first_featured_id or featured_position.text != "1 / 8":
		_fail("Daily featured carousel did not return to the previous recipe")
		return
	var screens: Array[String] = [
		"今日概览", "食谱浏览", "AI 助手", "每周计划", "购物清单", "食材词典", "审核队列"
	]

	for screen: String in screens:
		main.call("_show_screen", screen)
		await process_frame
		var is_home: bool = screen == "今日概览"
		var is_assistant: bool = screen == "AI 助手"
		var is_planner: bool = screen == "每周计划"
		var is_shopping: bool = screen == "购物清单"
		if hero.visible != is_home:
			_fail("Hero visibility is wrong for: " + screen)
			return
		if module_page.visible != (not is_home and not is_assistant and not is_planner and not is_shopping):
			_fail("Module page visibility is wrong for: " + screen)
			return
		if assistant_page.visible != is_assistant:
			_fail("Assistant page visibility is wrong for: " + screen)
			return
		if planner_page.visible != is_planner or shopping_page.visible != is_shopping or detail_page.visible:
			_fail("Workflow page visibility is wrong for: " + screen)
			return
		if not is_home and not is_assistant and not is_planner and not is_shopping and (screen_title.text != screen or module_title.text.is_empty()):
			_fail("Module content was not configured for: " + screen)
			return
		if is_assistant and screen_title.text != "AI 菜谱助手":
			_fail("Assistant header was not configured")
			return

	main.call("_show_screen", "食谱浏览")
	var search_input: LineEdit = main.get_node("%ModuleInput")
	var result_count: Label = main.get_node("%ModuleResultCount")
	var first_title: Label = main.get_node("%Row1Title")
	var next_button: Button = main.get_node("%NextPage")
	var page_label: Label = main.get_node("%PageLabel")
	search_input.text = "补铁牛肉"
	main.call("_module_action")
	await process_frame
	var beef_expected: int = int(main.repository.search_recipes(search_input.text, 0, 4).get("total", 0))
	if result_count.text != "共 %s 条" % _format_count(beef_expected) or beef_expected <= 4 or next_button.disabled:
		_fail("Real SQLite UI search count did not match the repository")
		return
	if first_title.text == "<null>" or first_title.text.is_empty():
		_fail("SQLite result title was not rendered")
		return
	main.call("_next_page")
	await process_frame
	if not page_label.text.begins_with("第 2 /"):
		_fail("Recipe pagination did not advance to page 2")
		return

	search_input.text = "30分钟内、高纤维、无乳糖的鸡肉"
	main.call("_module_action")
	await process_frame
	var module_footer: Label = main.get_node("%ModuleFooter")
	var smart_expected: int = int(main.repository.search_recipes(search_input.text, 0, 4).get("total", 0))
	if result_count.text != "共 %s 条" % _format_count(smart_expected) or smart_expected <= 0 or not module_footer.text.contains("纤维评分"):
		_fail("Combined intelligent search was not reflected in the UI")
		return

	main.call("_show_screen", "AI 助手")
	await process_frame
	var transcript: RichTextLabel = main.get_node("Shell/MainMargin/MainContent/AssistantPage/PagePadding/Content/Transcript")
	var assistant_status: Label = main.get_node("Shell/MainMargin/MainContent/AssistantPage/PagePadding/Content/Top/Copy/AssistantStatus")
	if transcript.get_parsed_text().is_empty() or assistant_status.text.is_empty():
		_fail("AI assistant empty state or configuration status was not rendered")
		return

	print("Navigation, AI assistant and intelligent SQLite UI search passed for 7 screens.")
	quit(0)


func _format_count(value: int) -> String:
	var text: String = str(value)
	var output: String = ""
	while text.length() > 3:
		output = "," + text.right(3) + output
		text = text.left(text.length() - 3)
	return text + output


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
