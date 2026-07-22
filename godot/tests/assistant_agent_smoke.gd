extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var repository: SqliteRepository = SqliteRepository.new()
	var search: Dictionary = repository.search_recipes("补铁牛肉", 0, 4)
	var items_value: Variant = search.get("items", [])
	var items: Array = items_value if items_value is Array else []
	if items.is_empty() or items[0] is not Dictionary:
		_fail("Assistant test could not obtain a real recipe ID")
		return
	var first_recipe: Dictionary = items[0]
	var recipe_id: int = int(first_recipe.get("id", 0))
	var detail: Dictionary = repository.recipe_details(recipe_id)
	if not bool(detail.get("ok", false)):
		_fail("Recipe detail tool failed: " + str(detail))
		return

	var test_root: String = "user://tests/assistant_agent_smoke"
	var agent: DeepSeekRecipeAgent = DeepSeekRecipeAgent.new()
	agent.configure_storage(test_root)
	agent.clear_conversation()
	agent.configure_mock_responses([
		_tool_response([
			_tool_call("call_memory", "remember_preference", {
				"key": "忌口", "value": "不吃坚果",
			}),
			_tool_call("call_search", "search_recipes", {
				"query": "30分钟内 补铁 牛肉 不含坚果", "page": 0,
			}),
			_tool_call("call_rejected_secret", "remember_preference", {
				"key": "api key", "value": "must-not-be-saved",
			}),
		]),
		_tool_response([
			_tool_call("call_detail", "get_recipe_details", {"recipe_id": recipe_id}),
		]),
		_final_response("我已根据本地数据库查询结果推荐真实菜谱。"),
	])
	root.add_child(agent)
	await process_frame

	var result: Dictionary = await agent.ask("记住我不吃坚果，再推荐一份补铁牛肉菜")
	if not bool(result.get("ok", false)) or not str(result.get("answer", "")).contains("本地数据库"):
		_fail("Mocked DeepSeek tool loop failed: " + str(result))
		return
	var counts: Dictionary = agent.debug_counts()
	if int(counts.get("completion_requests", 0)) != 3 or int(counts.get("tool_calls", 0)) != 4:
		_fail("Assistant did not execute the expected multi-round tool loop: " + str(counts))
		return
	if str(agent.long_term_memory().get("忌口", "")) != "不吃坚果":
		_fail("Long-term preference was not saved")
		return
	if agent.long_term_memory().has("api key"):
		_fail("A secret-like value was stored in long-term memory")
		return
	if agent.history().size() != 2:
		_fail("Visible conversation history was not saved")
		return

	var reloaded: DeepSeekRecipeAgent = DeepSeekRecipeAgent.new()
	reloaded.configure_storage(test_root)
	root.add_child(reloaded)
	await process_frame
	if reloaded.history().size() != 2 or str(reloaded.long_term_memory().get("忌口", "")) != "不吃坚果":
		_fail("Assistant state did not survive a reload")
		return
	if not reloaded.clear_conversation():
		_fail("Manual conversation reset failed")
		return
	var cleared: DeepSeekRecipeAgent = DeepSeekRecipeAgent.new()
	cleared.configure_storage(test_root)
	if not cleared.history().is_empty() or not cleared.long_term_memory().is_empty():
		_fail("Manual reset did not remove history and memory")
		return

	agent.queue_free()
	reloaded.queue_free()
	cleared.free()
	await process_frame
	print("DeepSeek agent smoke test passed: 3 completions, 4 tool calls, persistent history, secret rejection and manual reset.")
	quit(0)


func _tool_response(tool_calls: Array[Dictionary]) -> Dictionary:
	return {
		"choices": [{
			"finish_reason": "tool_calls",
			"message": {"role": "assistant", "content": null, "tool_calls": tool_calls},
		}],
	}


func _final_response(content: String) -> Dictionary:
	return {
		"choices": [{
			"finish_reason": "stop",
			"message": {"role": "assistant", "content": content},
		}],
	}


func _tool_call(call_id: String, function_name: String, arguments: Dictionary) -> Dictionary:
	return {
		"id": call_id,
		"type": "function",
		"function": {"name": function_name, "arguments": JSON.stringify(arguments)},
	}


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
