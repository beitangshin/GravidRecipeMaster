extends SceneTree

var _captured_plan_recipe_id: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene_resource: Resource = load("res://godot/scenes/AssistantPage.tscn")
	if scene_resource is not PackedScene:
		_fail("Assistant page could not be loaded")
		return
	var page_value: Node = scene_resource.instantiate()
	if page_value is not AssistantPage:
		_fail("Assistant page script was not attached")
		return
	var page: AssistantPage = page_value
	root.add_child(page)
	page.recipe_add_requested.connect(_capture_plan_recipe)
	page.visible = true
	await process_frame
	page.agent.configure_storage("user://tests/assistant_ui_smoke")
	page.agent.clear_conversation()
	page.agent.configure_mock_responses([
		{
			"choices": [{
				"finish_reason": "tool_calls",
				"message": {
					"role": "assistant",
					"content": null,
					"tool_calls": [{
						"id": "ui_search",
						"type": "function",
						"function": {
							"name": "search_recipes",
							"arguments": JSON.stringify({"query": "补铁牛肉", "page": 0}),
						},
					}],
				},
			}],
		},
		{
			"choices": [{
				"finish_reason": "stop",
				"message": {"role": "assistant", "content": """## 🥇 推荐：真实补铁牛肉菜谱

| 项目 | 评分 |
|---|---|
| 补铁评分 | **100分** |
| 通便评分 | ⭐ 100分 |

**来源**：https://www.ica.se/recept/gul-habanerosoppa-med-vitlokskrutonger-3/

> ⚠ 安全调整：所有肉类须彻底加热熟。"""},
			}],
		},
	])
	var input: LineEdit = page.get_node("%AssistantInput")
	var transcript: RichTextLabel = page.get_node("%Transcript")
	input.text = "推荐补铁牛肉"
	await page._send_message()
	if page.agent.history().size() != 2:
		_fail("Assistant send action did not persist both messages")
		return
	var parsed_transcript: String = transcript.get_parsed_text()
	if not parsed_transcript.contains("推荐：真实补铁牛肉菜谱") or not parsed_transcript.contains("补铁评分"):
		_fail("Assistant response was not rendered in the transcript")
		return
	if not parsed_transcript.contains("可操作推荐") or not parsed_transcript.contains("加入周食谱"):
		_fail("Assistant ICA recommendation did not expose local detail and planner actions")
		return
	var local_recipe: Dictionary = page.recipe_repository.recipe_for_url(
		"https://www.ica.se/recept/gul-habanerosoppa-med-vitlokskrutonger-3/"
	)
	page._open_meta("grm-plan://%d" % int(local_recipe.get("id", 0)))
	if _captured_plan_recipe_id <= 0:
		_fail("Assistant add-to-week action did not emit a real recipe ID")
		return
	for raw_marker: String in ["## ", "**", "|---|---|"]:
		if parsed_transcript.contains(raw_marker):
			_fail("Assistant transcript still shows raw Markdown: " + raw_marker)
			return
	await process_frame
	await process_frame
	page._confirm_new_conversation()
	if not page.agent.history().is_empty() or not page.agent.long_term_memory().is_empty():
		_fail("Assistant UI reset did not clear state")
		return
	page.queue_free()
	await process_frame
	print("Assistant UI smoke test passed: send, DB tool answer rendering, persistence and reset.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _capture_plan_recipe(recipe_id: int) -> void:
	_captured_plan_recipe_id = recipe_id
