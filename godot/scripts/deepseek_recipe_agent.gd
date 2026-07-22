class_name DeepSeekRecipeAgent
extends Node

const DEFAULT_BASE_URL: String = "https://api.deepseek.com"
const DEFAULT_MODEL: String = "deepseek-chat"
const MAX_TOOL_ROUNDS: int = 8
const MAX_CONTEXT_MESSAGES: int = 60
const SEARCH_PAGE_SIZE: int = 6
const WEB_RESEARCH_SERVICE: Script = preload("res://godot/scripts/web_research_service.gd")

var _repository: SqliteRepository = SqliteRepository.new()
var _store: AssistantMemoryStore
var _storage_root: String = AssistantMemoryStore.DEFAULT_ROOT
var _history: Array[Dictionary] = []
var _memory: Dictionary = {}
var _http: HTTPRequest
var _web: Node
var _busy: bool = false
var _api_key: String = ""
var _base_url: String = DEFAULT_BASE_URL
var _model: String = DEFAULT_MODEL
var _dotenv: Dictionary = {}
var _mock_responses: Array[Dictionary] = []
var _mock_web_searches: Array[Dictionary] = []
var _mock_web_pages: Array[Dictionary] = []
var _completion_request_count: int = 0
var _tool_call_count: int = 0
var _web_search_count: int = 0
var _web_page_count: int = 0
var _turn_web_searches: int = 0
var _turn_web_pages: int = 0
var _web_enabled: bool = true
var _turn_sources: Dictionary = {}
var _last_evidence_issue: String = ""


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


func debug_counts() -> Dictionary:
	return {
		"completion_requests": _completion_request_count,
		"tool_calls": _tool_call_count,
		"web_searches": _web_search_count,
		"web_pages": _web_page_count,
	}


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
	if _needs_web_evidence(clean_text) and not _web_enabled:
		return {"ok": false, "error": "这个问题需要联网核实，但联网搜索当前被配置为关闭。"}

	_busy = true
	_turn_web_searches = 0
	_turn_web_pages = 0
	_turn_sources.clear()
	_last_evidence_issue = ""
	_append_history("user", clean_text)
	_store.append_log("message", {"role": "user", "content": clean_text})
	_save_state()
	var working_messages: Array[Dictionary] = _build_context_messages()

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
		var evidence_issue: String = _evidence_issue(clean_text, content)
		if not evidence_issue.is_empty():
			_last_evidence_issue = evidence_issue
			working_messages.append({"role": "assistant", "content": content})
			working_messages.append({
				"role": "user",
				"content": "系统证据校验失败：%s 请先调用 web_search，再用 read_web_page 读取来源，最后用实际 URL 引用；不得声称已查询未读取的指南。" % evidence_issue,
			})
			continue
		_append_history("assistant", content)
		_store.append_log("message", {"role": "assistant", "content": content})
		_save_state()
		_busy = false
		return {
			"ok": true,
			"answer": content,
			"tool_rounds": round_index,
			"model": _model,
			"web_searches": _turn_web_searches,
			"web_pages": _turn_web_pages,
			"sources": _turn_sources.values(),
		}

	_busy = false
	if not _last_evidence_issue.is_empty():
		return {
			"ok": false,
			"error": "DeepSeek 的回答未通过联网证据校验，已阻止显示：" + _last_evidence_issue,
		}
	return {"ok": false, "error": "数据库查询轮次超过上限，请缩小问题范围后重试。"}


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
			return _repository.search_recipes(query, page, SEARCH_PAGE_SIZE)
		"get_recipe_details":
			return _repository.recipe_details(int(arguments.get("recipe_id", 0)))
		"search_ingredients":
			var ingredient_query: String = str(arguments.get("query", "")).strip_edges()
			if ingredient_query.is_empty():
				return {"ok": false, "error": "query is required"}
			return _repository.search_dictionary(ingredient_query, 0, SEARCH_PAGE_SIZE)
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


func _needs_web_evidence(text: String) -> bool:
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


func _evidence_issue(user_text: String, answer: String) -> String:
	var lower_answer: String = answer.to_lower()
	for absolute_claim: String in [
		"完全安全", "保证安全", "绝对安全", "零风险", "100% safe", "completely safe",
	]:
		if lower_answer.contains(absolute_claim):
			return "回答使用了禁止的绝对安全表述。"
	var names_external_authority: bool = false
	for marker: String in [
		"livsmedelsverket", "fda", "acog", "nhs", "who", "efsa", "官方指南",
		"根据指南", "研究报告", "最新规定", "联网查询", "网上查询", "官方资料", "国际公认",
	]:
		if lower_answer.contains(marker):
			names_external_authority = true
			break
	var evidence_required: bool = _needs_web_evidence(user_text) or names_external_authority
	if not evidence_required:
		return ""
	if _turn_web_searches == 0:
		return "回答涉及食品安全或外部权威信息，但没有执行联网搜索。"
	if _turn_web_pages == 0:
		return "只拿到了搜索结果，没有成功读取任何来源正文。"
	for source_url: Variant in _turn_sources:
		var source: Dictionary = _turn_sources[source_url]
		if bool(source.get("read", false)) and answer.contains(str(source_url)):
			return ""
	return "回答没有引用本轮成功读取的来源 URL。"


func _build_context_messages() -> Array[Dictionary]:
	var messages: Array[Dictionary] = [{"role": "system", "content": _system_prompt()}]
	var start_index: int = maxi(0, _history.size() - MAX_CONTEXT_MESSAGES)
	for index: int in range(start_index, _history.size()):
		messages.append(_history[index].duplicate(true))
	return messages


func _system_prompt() -> String:
	return """你是“孕味”的孕期菜谱与食品安全研究助手。菜谱事实只能来自本地 SQLite；外部标准、最新信息和官方指南只能来自本轮联网工具实际返回的证据。

必须遵守：
1. 推荐前至少调用一次 search_recipes；需要核对配料、安全调整或营养时再调用 get_recipe_details。可以连续多轮、换关键词或翻页查询。
2. 不得编造数据库中不存在的菜名、分数、配料、步骤或 URL。引用食谱时给出原始来源链接。
3. 只推荐 SAFE 或 SAFE_WITH_MODIFICATION。后者必须明确写出 required_modifications；LOW 置信度与自动初筛必须如实说明。
4. 用户询问孕妇是否适合、食品安全、官方标准、最新规定或研究报告时，必须先调用 web_search，再对至少一个搜索结果调用 read_web_page。优先政府、公共卫生机构和原始研究；搜索摘要不能冒充已阅读全文。
5. 只有本轮 read_web_page 成功读取过的来源才能称为“已查询/已核对”。相关结论必须附该工具返回的完整 HTTPS URL。未成功读取时明确说“未能联网核实”，不得凭训练记忆引用 FDA、ACOG、Livsmedelsverket、NHS、WHO 等机构。
6. 不得使用“完全安全”“保证安全”等绝对表述。区分数据库 LOW 自动初筛、模型推理、联网证据和人工/医学确认。
7. 这是菜谱筛选与证据整理，不是医疗诊断；存在个体病史、过敏或高风险情况时建议咨询助产士或医生。
8. 用户表达稳定偏好、过敏/忌口、家庭人数或常用时间预算时，调用 remember_preference。不得保存密码、令牌、密钥等秘密。用户要求遗忘某项时调用 forget_preference。
9. 如果精确结果不足，要说明放宽了什么条件，不要假装完全匹配。
10. 用用户当前使用的语言回答，默认简洁中文。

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
				"name": "web_search",
				"description": "Search the live public web. Use this for current facts, official guidance, safety standards and research. Results include titles, snippets and real URLs; follow with read_web_page before claiming a source was checked.",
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
	var candidates: Array[String] = ["res://.env.local", "res://.env"]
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
