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
	var screen_title: Label = main.get_node("%ScreenTitle")
	var module_title: Label = main.get_node("%ModuleTitle")
	var screens: Array[String] = [
		"今日概览", "食谱浏览", "每周计划", "购物清单", "食材词典", "审核队列"
	]

	for screen: String in screens:
		main.call("_show_screen", screen)
		await process_frame
		var is_home: bool = screen == "今日概览"
		if hero.visible != is_home:
			_fail("Hero visibility is wrong for: " + screen)
			return
		if module_page.visible == is_home:
			_fail("Module page visibility is wrong for: " + screen)
			return
		if not is_home and (screen_title.text != screen or module_title.text.is_empty()):
			_fail("Module content was not configured for: " + screen)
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
	if result_count.text != "共 1,048 条" or next_button.disabled:
		_fail("Real SQLite UI search did not return the expected 1,048 results")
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
	if result_count.text != "共 155 条" or not module_footer.text.contains("纤维评分"):
		_fail("Combined intelligent search was not reflected in the UI")
		return

	print("Navigation and intelligent SQLite UI search passed for 6 screens.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
