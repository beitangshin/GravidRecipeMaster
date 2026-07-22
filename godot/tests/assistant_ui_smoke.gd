extends SceneTree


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
				"message": {"role": "assistant", "content": "已从真实数据库找到补铁牛肉菜谱。"},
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
	if not transcript.get_parsed_text().contains("真实数据库找到补铁牛肉菜谱"):
		_fail("Assistant response was not rendered in the transcript")
		return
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
