extends SceneTree

const WEB_RESEARCH_SERVICE: Script = preload("res://godot/scripts/web_research_service.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var service: Node = WEB_RESEARCH_SERVICE.new()
	root.add_child(service)
	await process_frame
	var search: Dictionary = await service.search(
		"site:livsmedelsverket.se gravid mat listeria", 5
	)
	var results: Array = search.get("results", []) as Array
	if not bool(search.get("ok", false)) or results.is_empty():
		_fail("Live web search failed: " + str(search))
		return
	var selected: Dictionary = {}
	for item_value: Variant in results:
		if item_value is Dictionary and str(item_value.get("url", "")).contains("livsmedelsverket.se"):
			selected = item_value
			break
	if selected.is_empty():
		_fail("Live search returned no Livsmedelsverket source: " + str(search))
		return
	var page: Dictionary = await service.read_page(str(selected.get("url", "")))
	if not bool(page.get("ok", false)) or str(page.get("content", "")).length() < 80:
		_fail("Live source read failed: " + str(page))
		return
	print("Live web research passed: %d results; read %s" % [
		results.size(), str(page.get("url", "")),
	])
	service.queue_free()
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
