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

	var local_citation: String = "【LOCAL:se_livs_food_avoid:web:c5】"
	var local_source_url: String = "https://www.livsmedelsverket.se/matvanor-halsa--miljo/kostrad/gravida/mat-att-undvika/"
	var local_item: Dictionary = {
		"chunk_id": 77,
		"citation_key": local_citation,
		"title": "Mat att undvika",
		"organization": "Livsmedelsverket",
		"source_url": local_source_url,
		"evidence_status": "current_official",
		"refresh_after": "2099-01-01T00:00:00+00:00",
		"fresh": true,
		"excerpt": "Listeria can multiply in refrigerated smoked or cured salmon.",
	}
	var local_agent: DeepSeekRecipeAgent = DeepSeekRecipeAgent.new()
	local_agent.configure_storage("user://tests/assistant_local_evidence_smoke")
	local_agent.clear_conversation()
	local_agent.configure_mock_guideline_results(
		[{"ok": true, "items": [local_item]}],
		[{"ok": true, "item": local_item.merged({
			"content": "Listeria can multiply in refrigerated smoked or cured salmon.",
		}, true)}],
	)
	local_agent.configure_mock_responses([
		_tool_response([_tool_call("call_guide_search", "search_local_guides", {
			"query": "gravid kallrökt lax listeria", "max_results": 6,
		})]),
		_tool_response([_tool_call("call_guide_read", "read_local_guide", {"chunk_id": 77})]),
		_final_response("这并非完全安全；根据已读取的瑞典指南，需注意冷熏鱼的李斯特菌风险。%s 来源：%s" % [
			local_citation, local_source_url,
		]),
	])
	root.add_child(local_agent)
	await process_frame
	var local_result: Dictionary = await local_agent.ask("孕妇可以吃冷熏三文鱼吗？")
	if not bool(local_result.get("ok", false)):
		_fail("Local guideline evidence tool loop failed: " + str(local_result))
		return
	if int(local_result.get("guide_searches", 0)) != 1 or int(local_result.get("guide_reads", 0)) != 1:
		_fail("Local guideline tool counts are wrong: " + str(local_result))
		return
	if int(local_result.get("web_searches", 0)) != 0 or int(local_result.get("web_pages", 0)) != 0:
		_fail("Fresh local evidence unexpectedly triggered live web tools: " + str(local_result))
		return

	var source_url: String = "https://www.livsmedelsverket.se/matvanor-halsa--miljo/kostrad/gravida/mat-att-undvika"
	var web_agent: DeepSeekRecipeAgent = DeepSeekRecipeAgent.new()
	web_agent.configure_storage("user://tests/assistant_web_evidence_smoke")
	web_agent.clear_conversation()
	web_agent.configure_mock_guideline_results(
		[{"ok": true, "items": [], "count": 0}], []
	)
	web_agent.configure_mock_web_results(
		[{"ok": true, "results": [{
			"title": "Mat att undvika", "url": source_url, "snippet": "Officiella råd",
		}]}],
		[{"ok": true, "url": source_url, "title": "Mat att undvika", "content": "Officiell vägledning för gravida om mat och livsmedelssäkerhet."}],
	)
	web_agent.configure_mock_responses([
		_tool_response([_tool_call("call_local_baseline", "search_local_guides", {
			"query": "gravid mat att undvika", "max_results": 6,
		})]),
		_tool_response([_tool_call("call_web_search", "web_search", {
			"query": "site:livsmedelsverket.se gravid mat att undvika", "max_results": 5,
		})]),
		_tool_response([_tool_call("call_web_read", "read_web_page", {"url": source_url})]),
		_final_response("我已读取官方页面并据此整理；系统会附上实际读取的来源。"),
	])
	root.add_child(web_agent)
	await process_frame
	var web_result: Dictionary = await web_agent.ask("请联网核实孕妇应该避免哪些食物")
	if not bool(web_result.get("ok", false)) or int(web_result.get("web_searches", 0)) != 1 or int(web_result.get("web_pages", 0)) != 1:
		_fail("Evidence-backed web tool loop failed: " + str(web_result))
		return
	if not str(web_result.get("answer", "")).contains(source_url):
		_fail("Verified web source was not appended to the final answer: " + str(web_result))
		return

	var liar_agent: DeepSeekRecipeAgent = DeepSeekRecipeAgent.new()
	liar_agent.configure_storage("user://tests/assistant_evidence_gate_smoke")
	liar_agent.clear_conversation()
	var unsupported_answers: Array[Dictionary] = []
	for attempt: int in range(DeepSeekRecipeAgent.MAX_TOOL_ROUNDS):
		unsupported_answers.append(_final_response("根据 FDA、ACOG 和 Livsmedelsverket 指南，这完全安全。"))
	liar_agent.configure_mock_responses(unsupported_answers)
	root.add_child(liar_agent)
	await process_frame
	var blocked_result: Dictionary = await liar_agent.ask("不看数据库，按官方标准判断孕妇吃这个是否安全")
	if bool(blocked_result.get("ok", false)) or liar_agent.history().size() != 1:
		_fail("Unsupported authority claims were not blocked: " + str(blocked_result))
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
	local_agent.queue_free()
	web_agent.queue_free()
	liar_agent.queue_free()
	reloaded.queue_free()
	cleared.free()
	await process_frame
	print("DeepSeek agent smoke test passed: recipe tools, local-guide-first evidence, live-web fallback, claim blocking, persistence and reset.")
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
