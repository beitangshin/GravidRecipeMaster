class_name DeepSeekRecipeAgent
extends Node

const DEFAULT_BASE_URL: String = "https://api.deepseek.com"
const DEFAULT_MODEL: String = "deepseek-chat"
const MAX_TOOL_ROUNDS: int = 14
const MAX_CONTEXT_MESSAGES: int = 60
const SEARCH_PAGE_SIZE: int = 6
const WEB_RESEARCH_SERVICE: Script = preload("res://godot/scripts/web_research_service.gd")
const GUIDELINE_SERVICE: Script = preload("res://godot/scripts/guideline_service.gd")

var _repository: SqliteRepository = SqliteRepository.new()
var _planner: PlannerRepository = PlannerRepository.new()
var _known_recipe_ids: Dictionary = {}
var _store: AssistantMemoryStore
var _storage_root: String = AssistantMemoryStore.DEFAULT_ROOT
var _history: Array[Dictionary] = []
var _memory: Dictionary = {}
var _http: HTTPRequest
var _web: Node
var _guides = GUIDELINE_SERVICE.new()
var _busy: bool = false
var _api_key: String = ""
var _base_url: String = DEFAULT_BASE_URL
var _model: String = DEFAULT_MODEL
var _dotenv: Dictionary = {}
var _mock_responses: Array[Dictionary] = []
var _mock_web_searches: Array[Dictionary] = []
var _mock_web_pages: Array[Dictionary] = []
var _web_mocks_configured: bool = false
var _mock_guide_searches: Array[Dictionary] = []
var _mock_guide_chunks: Array[Dictionary] = []
var _guide_mocks_configured: bool = false
var _completion_request_count: int = 0
var _tool_call_count: int = 0
var _web_search_count: int = 0
var _web_page_count: int = 0
var _guide_search_count: int = 0
var _guide_read_count: int = 0
var _turn_web_searches: int = 0
var _turn_web_pages: int = 0
var _turn_guide_searches: int = 0
var _turn_guide_reads: int = 0
var _web_enabled: bool = true
var _turn_sources: Dictionary = {}
var _turn_guide_chunks: Dictionary = {}
var _turn_recipe_ids: Array[int] = []
var _last_evidence_issue: String = ""
var _last_rejected_answer: String = ""


func _init() -> void:
	_load_configuration()
	_reload_store()


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 60.0
	add_child(_http)
	if _web_enabled:
		_web = WEB_RESEARCH_SERVICE.new()
		add_child(_web)


func is_configured() -> bool:
	return not _api_key.is_empty()


func is_database_available() -> bool:
	return _repository.is_available()


func is_web_search_enabled() -> bool:
	return _web_enabled


func is_guideline_library_available() -> bool:
	return _guides.is_available()


func guideline_document_count() -> int:
	return _guides.document_count()


func is_busy() -> bool:
	return _busy


func model_name() -> String:
	return _model


func history() -> Array[Dictionary]:
	return _history.duplicate(true)


func long_term_memory() -> Dictionary:
	return _memory.duplicate(true)


func storage_root() -> String:
	return _storage_root


func clear_conversation() -> bool:
	if _busy:
		return false
	_history.clear()
	_memory.clear()
	return _store.clear()


func configure_storage(root_path: String) -> void:
	if _busy:
		return
	_storage_root = root_path
	_reload_store()


func configure_mock_responses(responses: Array[Dictionary]) -> void:
	_mock_responses = responses.duplicate(true)


func configure_mock_web_results(searches: Array[Dictionary], pages: Array[Dictionary]) -> void:
	_mock_web_searches = searches.duplicate(true)
	_mock_web_pages = pages.duplicate(true)
	_web_mocks_configured = true


func configure_mock_guideline_results(searches: Array[Dictionary], chunks: Array[Dictionary]) -> void:
	_mock_guide_searches = searches.duplicate(true)
	_mock_guide_chunks = chunks.duplicate(true)
	_guide_mocks_configured = true


func debug_counts() -> Dictionary:
	return {
		"completion_requests": _completion_request_count,
		"tool_calls": _tool_call_count,
		"web_searches": _web_search_count,
		"web_pages": _web_page_count,
		"guide_searches": _guide_search_count,
		"guide_reads": _guide_read_count,
	}


func debug_last_rejected_answer() -> String:
	return _last_rejected_answer


func ask(user_text: String) -> Dictionary:
	var clean_text: String = user_text.strip_edges()
	if clean_text.is_empty():
		return {"ok": false, "error": "请输入问题。"}
	if _busy:
		return {"ok": false, "error": "助手正在处理上一条消息。"}
	if not _repository.is_available():
		return {"ok": false, "error": "本地菜谱数据库不可用：" + _repository.last_error()}
	if _api_key.is_empty() and _mock_responses.is_empty():
		return {
			"ok": false,
			"error": "未配置 OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY。请使用已轮换的新密钥。",
		}
	if _needs_research_evidence(clean_text) and not _guides.is_available() and not _web_enabled:
		return {"ok": false, "error": "这个问题需要指南证据，但本地指南库不可用且联网搜索已关闭。"}
	if _requires_live_web(clean_text) and not _web_enabled:
		return {"ok": false, "error": "你明确要求查询最新或联网资料，但联网搜索当前被配置为关闭。"}

	_busy = true
	_turn_web_searches = 0
	_turn_web_pages = 0
	_turn_guide_searches = 0
	_turn_guide_reads = 0
	_turn_sources.clear()
	_turn_guide_chunks.clear()
	_turn_recipe_ids.clear()
	_last_evidence_issue = ""
	_last_rejected_answer = ""
	_append_history("user", clean_text)
	_store.append_log("message", {"role": "user", "content": clean_text})
	_save_state()
	var working_messages: Array[Dictionary] = _build_context_messages()
	if _needs_research_evidence(clean_text) and _guides.is_available() and not _guide_mocks_configured:
		var preflight: Dictionary = _guides.search(clean_text, 6)
		_guide_search_count += 1
		_turn_guide_searches += 1
		_register_guide_chunks(preflight)
		_store.append_log("local_guide_preflight", {
			"query": clean_text,
			"result_count": int(preflight.get("count", 0)),
		})
		_append_system_context(
			working_messages,
			"本轮客户端已先执行本地指南预检。以下是允许继续读取的结果；它们仍只是摘要。若要用本地结论，必须调用 read_local_guide 读取 chunk_id 对应正文并引用 citation_key。若用户明确要求联网，还必须继续使用网页工具。\n" + JSON.stringify(_compact_guide_preflight(preflight)),
		)
	if _requires_live_web(clean_text) and _web_enabled and not _web_mocks_configured:
		var live_preflight: Dictionary = await _run_live_web_preflight(clean_text)
		_append_system_context(
			working_messages,
			"用户明确要求联网，因此客户端已强制执行首次网页搜索和正文读取。以下内容来自实际读取结果；可直接引用其中 URL，也可继续调用网页工具追问。\n" + JSON.stringify(live_preflight),
		)

	for round_index: int in range(MAX_TOOL_ROUNDS):
		var completion: Dictionary = await _request_completion(working_messages)
		if not bool(completion.get("ok", false)):
			_busy = false
			return completion
		var response_value: Variant = completion.get("response", {})
		if response_value is not Dictionary:
			_busy = false
			return {"ok": false, "error": "DeepSeek 返回了无效响应。"}
		var response: Dictionary = response_value
		var choices_value: Variant = response.get("choices", [])
		if choices_value is not Array or choices_value.is_empty():
			_busy = false
			return {"ok": false, "error": "DeepSeek 响应中没有候选答案。"}
		var first_choice_value: Variant = choices_value[0]
		if first_choice_value is not Dictionary:
			_busy = false
			return {"ok": false, "error": "DeepSeek 候选答案格式无效。"}
		var first_choice: Dictionary = first_choice_value
		var message_value: Variant = first_choice.get("message", {})
		if message_value is not Dictionary:
			_busy = false
			return {"ok": false, "error": "DeepSeek 消息格式无效。"}
		var message: Dictionary = message_value
		var tool_calls_value: Variant = message.get("tool_calls", [])
		var tool_calls: Array = tool_calls_value if tool_calls_value is Array else []
		if not tool_calls.is_empty():
			working_messages.append(_assistant_tool_message(message, tool_calls))
			for tool_call_value: Variant in tool_calls:
				if tool_call_value is not Dictionary:
					continue
				var tool_call: Dictionary = tool_call_value
				var tool_result: Dictionary = await _execute_tool_call(tool_call)
				working_messages.append({
					"role": "tool",
					"tool_call_id": str(tool_call.get("id", "missing_tool_call_id")),
					"content": JSON.stringify(tool_result),
				})
			continue

		var content: String = _nullable_string(message.get("content", null)).strip_edges()
		if content.is_empty():
			_busy = false
			return {"ok": false, "error": "DeepSeek 没有生成可显示的回答。"}
		content = _soften_absolute_safety_claims(content)
		content = _append_verified_web_sources(content)
		var evidence_issue: String = _evidence_issue(clean_text, content)
		if not evidence_issue.is_empty():
			_last_evidence_issue = evidence_issue
			_last_rejected_answer = content
			working_messages.append({"role": "assistant", "content": content})
			working_messages.append({
				"role": "user",
				"content": "系统证据校验失败：%s 请先调用 search_local_guides 并用 read_local_guide 读取当前本地证据；只有本地资料不足、过期、冲突或用户要求最新时，才调用 web_search 和 read_web_page。最终回答必须引用实际读取到的本地引用键或完整 URL，不得声称已查询未读取的指南。" % evidence_issue,
			})
			continue
		_history.append({"role": "assistant", "content": content, "recipe_ids": _turn_recipe_ids.duplicate()})
		_store.append_log("message", {"role": "assistant", "content": content})
		_save_state()
		_busy = false
		return {
			"ok": true,
			"answer": content,
			"tool_rounds": round_index,
			"model": _model,
			"guide_searches": _turn_guide_searches,
			"guide_reads": _turn_guide_reads,
			"web_searches": _turn_web_searches,
			"web_pages": _turn_web_pages,
			"sources": _turn_sources.values(),
			"recommended_recipe_ids": _turn_recipe_ids.duplicate(),
		}

	_busy = false
	if not _last_evidence_issue.is_empty():
		return {
			"ok": false,
			"error": "DeepSeek 的回答未通过指南证据校验，已阻止显示：" + _last_evidence_issue,
		}
	return {"ok": false, "error": "数据库查询轮次超过上限，请缩小问题范围后重试。"}


func _compact_guide_preflight(preflight: Dictionary) -> Dictionary:
	var compact_items: Array[Dictionary] = []
	var items_value: Variant = preflight.get("items", [])
	if items_value is Array:
		var items: Array = items_value
		for index: int in range(mini(4, items.size())):
			var item_value: Variant = items[index]
			if item_value is not Dictionary:
				continue
			var item: Dictionary = item_value
			compact_items.append({
				"chunk_id": int(item.get("chunk_id", 0)),
				"citation_key": str(item.get("citation_key", "")),
				"title": str(item.get("title", "")),
				"organization": str(item.get("organization", "")),
				"source_url": str(item.get("source_url", "")),
				"evidence_status": str(item.get("evidence_status", "")),
				"fresh": bool(item.get("fresh", false)),
				"excerpt": str(item.get("excerpt", "")).left(500),
			})
	return {
		"ok": bool(preflight.get("ok", false)),
		"count": int(preflight.get("count", 0)),
		"items": compact_items,
	}


func _append_system_context(messages: Array[Dictionary], context: String) -> void:
	if messages.is_empty():
		return
	var system_message: Dictionary = messages[0]
	system_message["content"] = str(system_message.get("content", "")) + "\n\n" + context
	messages[0] = system_message


func _run_live_web_preflight(query: String) -> Dictionary:
	if _web == null:
		return {"ok": false, "error": "联网搜索服务尚未初始化。"}
	var search_query: String = _live_preflight_query(query)
	var search_result: Dictionary = await _web.search(search_query, 8)
	_web_search_count += 1
	_turn_web_searches += 1
	_register_search_sources(search_result)
	if not bool(search_result.get("ok", false)):
		return search_result
	var results_value: Variant = search_result.get("results", [])
	if results_value is not Array:
		return {"ok": false, "error": "联网搜索结果格式无效。"}
	var results: Array = results_value
	for result_value: Variant in results:
		if result_value is not Dictionary:
			continue
		var result: Dictionary = result_value
		var page_url: String = str(result.get("url", "")).strip_edges()
		if not _turn_sources.has(page_url) or not _is_authoritative_guideline_url(page_url):
			continue
		var page_result: Dictionary = await _web.read_page(page_url)
		_web_page_count += 1
		if not bool(page_result.get("ok", false)):
			continue
		_turn_web_pages += 1
		var source: Dictionary = _turn_sources[page_url]
		source["read"] = true
		source["title"] = str(page_result.get("title", source.get("title", "")))
		_turn_sources[page_url] = source
		return {
			"ok": true,
			"provider": str(search_result.get("provider", "")),
			"query": str(search_result.get("query", query)),
			"page": {
				"url": page_url,
				"title": str(page_result.get("title", "")),
				"content": str(page_result.get("content", "")).left(4000),
				"retrieved_at": str(page_result.get("retrieved_at", "")),
			},
		}
	return {"ok": false, "error": "联网搜索有结果，但未能读取任何结果正文。"}


func _live_preflight_query(query: String) -> String:
	var normalized: String = query.to_lower()
	var site_filter: String = ""
	if normalized.contains("livsmedelsverket"):
		site_filter = " site:livsmedelsverket.se"
	elif normalized.contains("who") or normalized.contains("世界卫生组织"):
		site_filter = " site:who.int"
	elif normalized.contains("nhs"):
		site_filter = " site:nhs.uk"
	elif normalized.contains("fda"):
		site_filter = " site:fda.gov"
	elif normalized.contains("cdc"):
		site_filter = " site:cdc.gov"
	return query + site_filter + " official pregnancy guidance"


func _is_authoritative_guideline_url(url: String) -> bool:
	if not url.begins_with("https://"):
		return false
	var host: String = url.trim_prefix("https://").get_slice("/", 0).get_slice(":", 0).to_lower()
	for allowed_domain: String in [
		"livsmedelsverket.se", "pub.norden.org", "norden.org", "nice.org.uk", "nhs.uk",
		"who.int", "acog.org", "cdc.gov", "fda.gov", "efsa.europa.eu", "canada.ca",
		"nhc.gov.cn", "chinacdc.cn", "health.gov.au",
	]:
		if host == allowed_domain or host.ends_with("." + allowed_domain):
			return true
	return false


func _request_completion(messages: Array[Dictionary]) -> Dictionary:
	_completion_request_count += 1
	if not _mock_responses.is_empty():
		return {"ok": true, "response": _mock_responses.pop_front()}
	if _http == null:
		return {"ok": false, "error": "HTTP 客户端尚未初始化。"}
	var body: Dictionary = {
		"model": _model,
		"messages": messages,
		"tools": _tool_definitions(),
		"tool_choice": "auto",
		"stream": false,
		"temperature": 0.2,
		"max_tokens": 1400,
	}
	var headers: PackedStringArray = [
		"Content-Type: application/json",
		"Authorization: Bearer " + _api_key,
	]
	var request_error: Error = _http.request(
		_base_url.trim_suffix("/") + "/chat/completions",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(body),
	)
	if request_error != OK:
		return {"ok": false, "error": "无法发起 DeepSeek 请求（错误 %d）。" % request_error}
	var completed_value: Variant = await _http.request_completed
	if completed_value is not Array or completed_value.size() < 4:
		return {"ok": false, "error": "DeepSeek 请求没有返回完整结果。"}
	var completed: Array = completed_value
	var transport_result: int = int(completed[0])
	var status_code: int = int(completed[1])
	var response_body_value: Variant = completed[3]
	var response_body: PackedByteArray = response_body_value if response_body_value is PackedByteArray else PackedByteArray()
	var response_text: String = response_body.get_string_from_utf8()
	if transport_result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "DeepSeek 网络请求失败（错误 %d）。" % transport_result}
	var parsed: Variant = JSON.parse_string(response_text)
	if status_code < 200 or status_code >= 300:
		return {"ok": false, "error": _api_error_message(status_code, parsed)}
	if parsed is not Dictionary:
		return {"ok": false, "error": "DeepSeek 返回了无法解析的 JSON。"}
	return {"ok": true, "response": parsed}


func _execute_tool_call(tool_call: Dictionary) -> Dictionary:
	_tool_call_count += 1
	var function_value: Variant = tool_call.get("function", {})
	if function_value is not Dictionary:
		return {"ok": false, "error": "Missing tool function"}
	var function: Dictionary = function_value
	var function_name: String = str(function.get("name", ""))
	var arguments_text: String = str(function.get("arguments", "{}"))
	var arguments_value: Variant = JSON.parse_string(arguments_text)
	if arguments_value is not Dictionary:
		return {"ok": false, "error": "Tool arguments must be a JSON object"}
	var arguments: Dictionary = arguments_value
	_store.append_log("tool_call", {"name": function_name, "arguments": arguments})
	match function_name:
		"search_recipes":
			var query: String = str(arguments.get("query", "")).strip_edges()
			var page: int = clampi(int(arguments.get("page", 0)), 0, 1000)
			if query.is_empty():
				return {"ok": false, "error": "query is required"}
			var search_recipes_result: Dictionary = _repository.search_recipes(query, page, SEARCH_PAGE_SIZE)
			_register_known_recipes(search_recipes_result)
			return search_recipes_result
		"get_recipe_details":
			var recipe_details_result: Dictionary = _repository.recipe_details(int(arguments.get("recipe_id", 0)))
			_register_known_recipes(recipe_details_result)
			return recipe_details_result
		"save_weekly_menu":
			return _save_weekly_menu(arguments)
		"search_ingredients":
			var ingredient_query: String = str(arguments.get("query", "")).strip_edges()
			if ingredient_query.is_empty():
				return {"ok": false, "error": "query is required"}
			return _repository.search_dictionary(ingredient_query, 0, SEARCH_PAGE_SIZE)
		"search_local_guides":
			var guide_query: String = str(arguments.get("query", "")).strip_edges()
			if guide_query.is_empty():
				return {"ok": false, "error": "query is required"}
			var guide_result: Dictionary
			if not _mock_guide_searches.is_empty():
				guide_result = _mock_guide_searches.pop_front()
			elif _guides.is_available():
				guide_result = _guides.search(
					guide_query, clampi(int(arguments.get("max_results", 6)), 1, 10)
				)
			else:
				guide_result = {"ok": false, "error": "本地指南库不可用：" + _guides.last_error()}
			_guide_search_count += 1
			_turn_guide_searches += 1
			_register_guide_chunks(guide_result)
			return guide_result
		"read_local_guide":
			var chunk_id: int = int(arguments.get("chunk_id", 0))
			if not _turn_guide_chunks.has(chunk_id):
				return {"ok": false, "error": "只能读取本轮 search_local_guides 实际返回的片段；请先检索。"}
			var chunk_result: Dictionary
			if not _mock_guide_chunks.is_empty():
				chunk_result = _mock_guide_chunks.pop_front()
			elif _guides.is_available():
				chunk_result = _guides.read_chunk(chunk_id)
			else:
				chunk_result = {"ok": false, "error": "本地指南库不可用：" + _guides.last_error()}
			_guide_read_count += 1
			if bool(chunk_result.get("ok", false)):
				_turn_guide_reads += 1
				_register_read_guide_chunk(chunk_id, chunk_result)
			return chunk_result
		"web_search":
			if not _web_enabled:
				return {"ok": false, "error": "联网搜索已关闭。"}
			var web_query: String = str(arguments.get("query", "")).strip_edges()
			if web_query.is_empty():
				return {"ok": false, "error": "query is required"}
			var search_result: Dictionary
			if not _mock_web_searches.is_empty():
				search_result = _mock_web_searches.pop_front()
			elif _web != null:
				search_result = await _web.search(web_query, clampi(int(arguments.get("max_results", 5)), 1, 8))
			else:
				search_result = {"ok": false, "error": "联网搜索服务尚未初始化。"}
			_web_search_count += 1
			_turn_web_searches += 1
			_register_search_sources(search_result)
			return search_result
		"read_web_page":
			if not _web_enabled:
				return {"ok": false, "error": "联网读取已关闭。"}
			var page_url: String = str(arguments.get("url", "")).strip_edges()
			if not _turn_sources.has(page_url):
				return {"ok": false, "error": "只能读取本轮 web_search 实际返回的 URL；请先搜索。"}
			var page_result: Dictionary
			if not _mock_web_pages.is_empty():
				page_result = _mock_web_pages.pop_front()
			elif _web != null:
				page_result = await _web.read_page(page_url)
			else:
				page_result = {"ok": false, "error": "联网读取服务尚未初始化。"}
			_web_page_count += 1
			if bool(page_result.get("ok", false)):
				_turn_web_pages += 1
				var source: Dictionary = _turn_sources[page_url]
				source["read"] = true
				source["title"] = str(page_result.get("title", source.get("title", "")))
				_turn_sources[page_url] = source
			return page_result
		"remember_preference":
			return _remember_preference(
				str(arguments.get("key", "")).strip_edges(),
				str(arguments.get("value", "")).strip_edges(),
			)
		"forget_preference":
			return _forget_preference(str(arguments.get("key", "")).strip_edges())
		_:
			return {"ok": false, "error": "Unknown tool: " + function_name}


func _register_known_recipes(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		return
	var items_value: Variant = result.get("items", null)
	if items_value is Array:
		for item_value: Variant in items_value:
			if item_value is Dictionary and item_value.has("id"):
				var item_recipe_id: int = int(item_value["id"])
				_known_recipe_ids[item_recipe_id] = true
				_remember_turn_recipe(item_recipe_id)
	var recipe_value: Variant = result.get("recipe", null)
	if recipe_value is Dictionary and recipe_value.has("id"):
		var detail_recipe_id: int = int(recipe_value["id"])
		_known_recipe_ids[detail_recipe_id] = true
		_remember_turn_recipe(detail_recipe_id)


func _remember_turn_recipe(recipe_id: int) -> void:
	if recipe_id <= 0 or _turn_recipe_ids.has(recipe_id):
		return
	if _turn_recipe_ids.size() < 12:
		_turn_recipe_ids.append(recipe_id)


func _save_weekly_menu(arguments: Dictionary) -> Dictionary:
	if not _planner.is_available():
		return {"ok": false, "error": "周计划数据库不可用：" + _planner.last_error()}
	var week_kind: String = str(arguments.get("week", "current")).strip_edges().to_lower()
	var week_start: String = _planner.current_week_start()
	if week_kind == "next":
		week_start = _planner.date_for_offset(week_start, 7)
	var entries_value: Variant = arguments.get("entries", [])
	if entries_value is not Array or entries_value.is_empty():
		return {"ok": false, "error": "entries is required and must be a non-empty array"}
	var saved: Array[Dictionary] = []
	var failed: Array[Dictionary] = []
	for entry_value: Variant in entries_value:
		if entry_value is not Dictionary:
			continue
		var entry: Dictionary = entry_value
		var recipe_id: int = int(entry.get("recipe_id", 0))
		var meal_slot: String = str(entry.get("meal_slot", "")).strip_edges().to_upper()
		var day_offset: int = clampi(int(entry.get("day_offset", -1)), 0, 6)
		if not _known_recipe_ids.has(recipe_id):
			failed.append({
				"day_offset": day_offset, "meal_slot": meal_slot, "recipe_id": recipe_id,
				"error": "recipe_id must come from an earlier search_recipes/get_recipe_details result in this conversation",
			})
			continue
		var meal_date: String = _planner.date_for_offset(week_start, day_offset)
		var servings: float = maxf(0.5, float(entry.get("servings", 2.0)))
		var result: Dictionary = _planner.set_meal(week_start, meal_date, meal_slot, recipe_id, servings)
		if bool(result.get("ok", false)):
			saved.append({
				"day_offset": day_offset, "meal_date": meal_date,
				"meal_slot": meal_slot, "recipe_id": recipe_id,
			})
		else:
			failed.append({
				"day_offset": day_offset, "meal_slot": meal_slot, "recipe_id": recipe_id,
				"error": str(result.get("error", "")),
			})
	return {
		"ok": not saved.is_empty(),
		"week_start": week_start,
		"saved": saved,
		"saved_count": saved.size(),
		"failed": failed,
	}


func _remember_preference(key: String, value: String) -> Dictionary:
	if key.is_empty() or value.is_empty():
		return {"ok": false, "error": "key and value are required"}
	if key.length() > 80 or value.length() > 500:
		return {"ok": false, "error": "memory entry is too long"}
	var combined: String = (key + " " + value).to_lower()
	for forbidden: String in ["password", "token", "secret", "api key", "密码", "令牌", "密钥"]:
		if combined.contains(forbidden):
			return {"ok": false, "error": "Secrets must not be stored in assistant memory"}
	_memory[key] = value
	_save_state()
	_store.append_log("memory_saved", {"key": key, "value": value})
	return {"ok": true, "saved": key}


func _forget_preference(key: String) -> Dictionary:
	if key.is_empty():
		return {"ok": false, "error": "key is required"}
	var existed: bool = _memory.has(key)
	_memory.erase(key)
	_save_state()
	_store.append_log("memory_removed", {"key": key, "existed": existed})
	return {"ok": true, "removed": key, "existed": existed}


func _register_search_sources(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		return
	var results_value: Variant = result.get("results", [])
	if results_value is not Array:
		return
	for item_value: Variant in results_value:
		if item_value is not Dictionary:
			continue
		var item: Dictionary = item_value
		var url: String = str(item.get("url", "")).strip_edges()
		if url.begins_with("https://"):
			_turn_sources[url] = {
				"url": url,
				"title": str(item.get("title", "")),
				"snippet": str(item.get("snippet", "")),
				"read": false,
			}


func _register_guide_chunks(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		return
	var items_value: Variant = result.get("items", [])
	if items_value is not Array:
		return
	for item_value: Variant in items_value:
		if item_value is not Dictionary:
			continue
		var item: Dictionary = item_value
		var chunk_id: int = int(item.get("chunk_id", 0))
		if chunk_id <= 0:
			continue
		var registered: Dictionary = item.duplicate(true)
		registered["read"] = false
		_turn_guide_chunks[chunk_id] = registered


func _register_read_guide_chunk(chunk_id: int, result: Dictionary) -> void:
	var item_value: Variant = result.get("item", {})
	if item_value is not Dictionary:
		return
	var item: Dictionary = item_value.duplicate(true)
	item["read"] = true
	_turn_guide_chunks[chunk_id] = item


func _needs_research_evidence(text: String) -> bool:
	var normalized: String = text.to_lower()
	for marker: String in [
		"孕妇", "怀孕", "孕期", "能不能吃", "可以吃吗", "安全吗", "是否安全",
		"适合孕", "适合吗", "合适吗", "有没有风险", "食品安全", "官方", "指南", "标准",
		"报告", "研究", "最新", "联网", "查一下",
		"gravid", "pregnan", "food safety", "official guidance", "guideline",
	]:
		if normalized.contains(marker):
			return true
	return false


func _requires_live_web(text: String) -> bool:
	var normalized: String = text.to_lower()
	for marker: String in [
		"联网", "上网", "网页", "实时", "最新", "今天", "目前规定", "当前规定", "刚发布",
		"live web", "browse", "online", "latest", "today", "current update", "up to date",
	]:
		if normalized.contains(marker):
			return true
	return false


func _evidence_issue(user_text: String, answer: String) -> String:
	var lower_answer: String = answer.to_lower()
	for absolute_claim: String in [
		"完全安全", "保证安全", "绝对安全", "零风险", "100% safe", "completely safe",
	]:
		if _has_unqualified_absolute_claim(lower_answer, absolute_claim):
			return "回答使用了禁止的绝对安全表述。"
	var names_external_authority: bool = false
	for marker: String in [
		"livsmedelsverket", "fda", "acog", "nhs", "who", "efsa", "官方指南",
		"根据指南", "研究报告", "最新规定", "联网查询", "网上查询", "官方资料", "国际公认",
	]:
		if lower_answer.contains(marker):
			names_external_authority = true
			break
	var evidence_required: bool = _needs_research_evidence(user_text) or names_external_authority
	if not evidence_required:
		return ""
	if _guides.is_available() and _turn_guide_searches == 0:
		return "本地指南库可用，但回答没有先检索本地指南。"
	var has_web_citation: bool = false
	for source_url: Variant in _turn_sources:
		var source: Dictionary = _turn_sources[source_url]
		if bool(source.get("read", false)) and _answer_cites_url(answer, str(source_url)):
			has_web_citation = true
			break
	if _requires_live_web(user_text):
		if _turn_web_searches == 0:
			return "用户明确要求最新或联网资料，但没有执行联网搜索。"
		if _turn_web_pages == 0:
			return "用户明确要求联网核实，但只拿到了搜索结果，没有读取来源正文。"
		return "" if has_web_citation else "回答没有引用本轮成功读取的来源 URL。"
	var has_fresh_local_citation: bool = false
	var has_stale_local_read: bool = false
	for chunk_key: Variant in _turn_guide_chunks:
		var chunk: Dictionary = _turn_guide_chunks[chunk_key]
		if not bool(chunk.get("read", false)):
			continue
		if not bool(chunk.get("fresh", false)):
			has_stale_local_read = true
			continue
		var citation_key: String = str(chunk.get("citation_key", ""))
		if not citation_key.is_empty() and answer.contains(citation_key):
			has_fresh_local_citation = true
			break
	if has_fresh_local_citation or has_web_citation:
		return ""
	if _turn_guide_reads > 0 and has_stale_local_read:
		return "读取到的本地指南已超过刷新日期；需要联网核实并引用读取到的 URL。"
	if _turn_guide_searches == 0 and _turn_web_searches == 0:
		return "回答涉及孕期安全或权威信息，但没有检索本地指南或实时网页。"
	if _turn_guide_searches > 0 and _turn_guide_reads == 0 and _turn_web_pages == 0:
		return "只拿到了本地检索结果或网页搜索摘要，没有读取任何证据正文。"
	return "回答没有引用本轮成功读取的本地引用键或网页 URL。"


func _answer_cites_url(answer: String, source_url: String) -> bool:
	var normalized_source: String = source_url.strip_edges().trim_suffix("/")
	if normalized_source.is_empty():
		return false
	return answer.contains(source_url) or answer.contains(normalized_source)


func _append_verified_web_sources(answer: String) -> String:
	if _turn_web_pages == 0:
		return answer
	var read_urls: Array[String] = []
	for source_url_value: Variant in _turn_sources:
		var source: Dictionary = _turn_sources[source_url_value]
		var source_url: String = str(source_url_value)
		if bool(source.get("read", false)):
			read_urls.append(source_url)
	if read_urls.is_empty():
		return answer
	var source_lines: Array[String] = []
	for source_url: String in read_urls:
		source_lines.append("- " + source_url)
	return answer + "\n\n### 本轮实际读取的网页来源（系统核验）\n\n" + "\n".join(source_lines)


func _has_unqualified_absolute_claim(answer: String, claim: String) -> bool:
	var search_from: int = 0
	while search_from < answer.length():
		var claim_at: int = answer.find(claim, search_from)
		if claim_at < 0:
			return false
		if not _claim_is_negated(answer, claim_at):
			return true
		search_from = claim_at + claim.length()
	return false


func _soften_absolute_safety_claims(answer: String) -> String:
	var replacements: Dictionary = {
		"完全安全": "按指南处理可显著降低相关风险",
		"保证安全": "有助于降低相关风险",
		"绝对安全": "不能视为无风险",
		"零风险": "较低风险（仍需遵循指南）",
		"100% safe": "lower risk when guidance is followed, not risk-free",
		"completely safe": "lower risk when guidance is followed, not risk-free",
	}
	var result: String = answer
	for claim_value: Variant in replacements:
		var claim: String = str(claim_value)
		var search_from: int = 0
		while search_from < result.length():
			var normalized: String = result.to_lower()
			var claim_at: int = normalized.find(claim, search_from)
			if claim_at < 0:
				break
			if _claim_is_negated(normalized, claim_at):
				search_from = claim_at + claim.length()
				continue
			var replacement: String = str(replacements[claim_value])
			result = result.left(claim_at) + replacement + result.substr(claim_at + claim.length())
			search_from = claim_at + replacement.length()
	return result


func _claim_is_negated(answer: String, claim_at: int) -> bool:
	var prefix_start: int = maxi(0, claim_at - 18)
	var prefix: String = answer.substr(prefix_start, claim_at - prefix_start)
	for negative_marker: String in [
		"不", "并非", "不能", "无法", "不可", "没有", "绝非", "未必", "谈不上",
		"not ", "never ", "cannot ", "can't ", "isn't ", "no food is ",
	]:
		if prefix.contains(negative_marker):
			return true
	return false


func _build_context_messages() -> Array[Dictionary]:
	var messages: Array[Dictionary] = [{"role": "system", "content": _system_prompt()}]
	var start_index: int = maxi(0, _history.size() - MAX_CONTEXT_MESSAGES)
	for index: int in range(start_index, _history.size()):
		var entry: Dictionary = _history[index]
		messages.append({"role": str(entry.get("role", "")), "content": str(entry.get("content", ""))})
	return messages


func _system_prompt() -> String:
	return """你是“孕味”的孕期菜谱与食品安全研究助手。菜谱事实只能来自本地菜谱 SQLite；指南结论只能来自本轮实际读取的本地指南片段或实时网页证据。你不能把训练记忆冒充已核对的资料。

必须遵守：
1. 推荐前至少调用一次 search_recipes；需要核对配料、安全调整或营养时再调用 get_recipe_details。可以连续多轮、换关键词或翻页查询。
2. 不得编造数据库中不存在的菜名、分数、配料、步骤或 URL。引用食谱时给出原始来源链接。
3. 只推荐 SAFE 或 SAFE_WITH_MODIFICATION。后者必须明确写出 required_modifications；LOW 置信度与自动初筛必须如实说明。
4. 用户询问孕妇是否适合、食品安全、营养指南、官方标准或研究报告时，客户端会先附上本地指南预检结果。对相关结果调用 read_local_guide；若预检不够聚焦，可继续调用 search_local_guides 改写查询。瑞典用户以当前 Livsmedelsverket 指南为最高优先级；跨国家资料只作补充，冲突时明确指出并服从瑞典现行指南。
5. 读取到的本地片段若 fresh=true 且足以回答，可直接使用，不必联网；回答必须原样附上该片段的 citation_key，并给出 source_url。若没有相关结果、fresh=false、资料相互冲突，或用户明确要求“最新/今天/联网”，再调用 web_search，并对至少一个结果调用 read_web_page。搜索摘要不能冒充已阅读全文。
6. 只有本轮 read_local_guide 或 read_web_page 成功读取过的来源才能称为“已查询/已核对”。网页结论必须附完整 HTTPS URL；本地结论必须附精确的【LOCAL:...】引用键。不得凭训练记忆引用 FDA、ACOG、Livsmedelsverket、NHS、WHO 等机构。
7. 不得使用“完全安全”“保证安全”等绝对表述。区分数据库 LOW 自动初筛、模型推理、本地指南、联网证据和人工/医学确认。
8. 这是菜谱筛选与证据整理，不是医疗诊断；存在个体病史、过敏或高风险情况时建议咨询助产士或医生。
9. 用户表达稳定偏好、过敏/忌口、家庭人数或常用时间预算时，调用 remember_preference。不得保存密码、令牌、密钥等秘密。用户要求遗忘某项时调用 forget_preference。
10. 如果精确结果不足，要说明放宽了什么条件，不要假装完全匹配。用用户当前使用的语言回答，默认简洁中文。
11. 用户要求生成一周菜单/周计划并保存时，先通过 search_recipes/get_recipe_details 挑选出足够的 SAFE 或 SAFE_WITH_MODIFICATION 食谱（结合已记住的忌口、人数、时间偏好），再调用 save_weekly_menu 一次性写入，entries 里的 recipe_id 必须是本次对话里工具真实返回过的 id。写入后用自然语言总结每天安排，并说明用户可以在“每周计划”页面查看或调整。

长期偏好记忆：
%s
""" % JSON.stringify(_memory)


func _tool_definitions() -> Array[Dictionary]:
	return [
		{
			"type": "function",
			"function": {
				"name": "search_recipes",
				"description": "Search the real local pregnancy-screened recipe database. Query may combine Chinese, English or Swedish ingredients, nutrition goals, time, exclusions and convenience needs.",
				"parameters": {
					"type": "object",
					"properties": {
						"query": {"type": "string", "description": "Natural-language recipe search query"},
						"page": {"type": "integer", "description": "Zero-based result page, defaults to 0", "minimum": 0},
					},
					"required": ["query"],
				},
			},
		},
		{
			"type": "function",
			"function": {
				"name": "get_recipe_details",
				"description": "Get ingredients, steps, safety reasons, required modifications, nutrition and source URL for one returned recipe ID.",
				"parameters": {
					"type": "object",
					"properties": {"recipe_id": {"type": "integer", "minimum": 1}},
					"required": ["recipe_id"],
				},
			},
		},
		{
			"type": "function",
			"function": {
				"name": "search_ingredients",
				"description": "Search the Chinese-English-Swedish ingredient dictionary and Swedish supermarket labels.",
				"parameters": {
					"type": "object",
					"properties": {"query": {"type": "string"}},
					"required": ["query"],
				},
			},
		},
		{
			"type": "function",
			"function": {
				"name": "search_local_guides",
				"description": "Search the local official pregnancy nutrition and food-safety guideline library. Use this before live web research. Current Livsmedelsverket evidence is prioritized for Sweden. Search results are excerpts only; follow with read_local_guide before citing a conclusion.",
				"parameters": {
					"type": "object",
					"properties": {
						"query": {"type": "string", "description": "Focused multilingual evidence query using the food, nutrient, risk and pregnancy context"},
						"max_results": {"type": "integer", "minimum": 1, "maximum": 10},
					},
					"required": ["query"],
				},
			},
		},
		{
			"type": "function",
			"function": {
				"name": "read_local_guide",
				"description": "Read one full local guideline chunk returned by search_local_guides in this turn. Cite its exact citation_key and source_url. If fresh is false, use live web tools before making a current claim.",
				"parameters": {
					"type": "object",
					"properties": {"chunk_id": {"type": "integer", "minimum": 1}},
					"required": ["chunk_id"],
				},
			},
		},
		{
			"type": "function",
			"function": {
				"name": "web_search",
				"description": "Search the live public web only when local guideline evidence is missing, stale, conflicting, or the user explicitly requests current/live information. Results include snippets, not verified page content; follow with read_web_page.",
				"parameters": {
					"type": "object",
					"properties": {
						"query": {"type": "string", "description": "Precise web query; use site: filters for authoritative domains"},
						"max_results": {"type": "integer", "minimum": 1, "maximum": 8},
					},
					"required": ["query"],
				},
			},
		},
		{
			"type": "function",
			"function": {
				"name": "read_web_page",
				"description": "Read and extract text from one HTTPS URL returned by web_search in the current turn. A successful result is required before citing an official page as checked.",
				"parameters": {
					"type": "object",
					"properties": {"url": {"type": "string"}},
					"required": ["url"],
				},
			},
		},
		{
			"type": "function",
			"function": {
				"name": "save_weekly_menu",
				"description": "Save a full week's meal plan into the user's Weekly Planner (每周计划) so it appears in the app immediately. Every recipe_id must come from a search_recipes or get_recipe_details result already returned earlier in this conversation - never invent an id.",
				"parameters": {
					"type": "object",
					"properties": {
						"week": {
							"type": "string",
							"enum": ["current", "next"],
							"description": "Which week to save into (Monday-start). Defaults to current.",
						},
						"entries": {
							"type": "array",
							"description": "Up to 21 meal entries (7 days x breakfast/lunch/dinner).",
							"items": {
								"type": "object",
								"properties": {
									"day_offset": {"type": "integer", "minimum": 0, "maximum": 6, "description": "0 = Monday of that week, 6 = Sunday"},
									"meal_slot": {"type": "string", "enum": ["BREAKFAST", "LUNCH", "DINNER"]},
									"recipe_id": {"type": "integer", "minimum": 1},
									"servings": {"type": "number", "minimum": 0.5, "description": "Defaults to 2"},
								},
								"required": ["day_offset", "meal_slot", "recipe_id"],
							},
						},
					},
					"required": ["entries"],
				},
			},
		},
		{
			"type": "function",
			"function": {
				"name": "remember_preference",
				"description": "Persist one stable user preference for future sessions. Never store credentials or secrets.",
				"parameters": {
					"type": "object",
					"properties": {"key": {"type": "string"}, "value": {"type": "string"}},
					"required": ["key", "value"],
				},
			},
		},
		{
			"type": "function",
			"function": {
				"name": "forget_preference",
				"description": "Remove one persisted preference when the user asks to forget it.",
				"parameters": {
					"type": "object",
					"properties": {"key": {"type": "string"}},
					"required": ["key"],
				},
			},
		},
	]


func _assistant_tool_message(message: Dictionary, tool_calls: Array) -> Dictionary:
	return {
		"role": "assistant",
		"content": message.get("content", null),
		"tool_calls": tool_calls,
	}


func _append_history(role: String, content: String) -> void:
	_history.append({"role": role, "content": content})


func _save_state() -> void:
	_store.save_state(_history, _memory)


func _reload_store() -> void:
	_store = AssistantMemoryStore.new(_storage_root)
	var state: Dictionary = _store.load_state()
	_history.clear()
	var messages_value: Variant = state.get("messages", [])
	if messages_value is Array:
		for message_value: Variant in messages_value:
			if message_value is Dictionary:
				var message: Dictionary = message_value
				var role: String = str(message.get("role", ""))
				var content: String = str(message.get("content", ""))
				if role in ["user", "assistant"] and not content.is_empty():
					_history.append({"role": role, "content": content})
	var memory_value: Variant = state.get("memory", {})
	_memory = memory_value.duplicate(true) if memory_value is Dictionary else {}


func _load_configuration() -> void:
	_load_dotenv()
	_api_key = _config_value("OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY", "")
	_base_url = _config_value("OPEN_CLAUDE_AGENT_DEEPSEEK_BASE_URL", DEFAULT_BASE_URL)
	_model = _config_value("OPEN_CLAUDE_AGENT_DEEPSEEK_MODEL", DEFAULT_MODEL)
	_web_enabled = _config_value("OPEN_CLAUDE_AGENT_ENABLE_WEB_SEARCH", "true").to_lower() in [
		"1", "true", "yes", "on",
	]


func _load_dotenv() -> void:
	var candidates: Array[String] = ["res://.env.local", "res://.env", "res://game_data/.env"]
	var configured_path: String = OS.get_environment("OPEN_CLAUDE_AGENT_ENV_FILE")
	if not configured_path.is_empty():
		candidates.push_front(configured_path)
	for path: String in candidates:
		if not FileAccess.file_exists(path):
			continue
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		while not file.eof_reached():
			var line: String = file.get_line().strip_edges()
			if line.is_empty() or line.begins_with("#") or not line.contains("="):
				continue
			var separator: int = line.find("=")
			var key: String = line.substr(0, separator).strip_edges()
			var value: String = line.substr(separator + 1).strip_edges()
			if (value.begins_with("\"") and value.ends_with("\"")) or (value.begins_with("'") and value.ends_with("'")):
				value = value.substr(1, value.length() - 2)
			_dotenv[key] = value
		return


func _config_value(key: String, fallback: String) -> String:
	var environment_value: String = OS.get_environment(key).strip_edges()
	if not environment_value.is_empty():
		return environment_value
	var dotenv_value: String = str(_dotenv.get(key, "")).strip_edges()
	return dotenv_value if not dotenv_value.is_empty() else fallback


func _api_error_message(status_code: int, parsed: Variant) -> String:
	var detail: String = ""
	if parsed is Dictionary:
		var parsed_dict: Dictionary = parsed
		var error_value: Variant = parsed_dict.get("error", {})
		if error_value is Dictionary:
			detail = str(error_value.get("message", ""))
	if detail.length() > 300:
		detail = detail.left(300)
	return "DeepSeek API 返回 HTTP %d%s" % [status_code, "：" + detail if not detail.is_empty() else "。"]


func _nullable_string(value: Variant) -> String:
	if value == null:
		return ""
	var text: String = str(value)
	return "" if text == "<null>" or text == "Null" else text
