class_name DeepSeekRecipeAgent
extends Node

const DEFAULT_BASE_URL: String = "https://api.deepseek.com"
const DEFAULT_MODEL: String = "deepseek-chat"
const MAX_TOOL_ROUNDS: int = 8
const MAX_CONTEXT_MESSAGES: int = 60
const SEARCH_PAGE_SIZE: int = 6

var _repository: SqliteRepository = SqliteRepository.new()
var _store: AssistantMemoryStore
var _storage_root: String = AssistantMemoryStore.DEFAULT_ROOT
var _history: Array[Dictionary] = []
var _memory: Dictionary = {}
var _http: HTTPRequest
var _busy: bool = false
var _api_key: String = ""
var _base_url: String = DEFAULT_BASE_URL
var _model: String = DEFAULT_MODEL
var _dotenv: Dictionary = {}
var _mock_responses: Array[Dictionary] = []
var _completion_request_count: int = 0
var _tool_call_count: int = 0


func _init() -> void:
	_load_configuration()
	_reload_store()


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 60.0
	add_child(_http)


func is_configured() -> bool:
	return not _api_key.is_empty()


func is_database_available() -> bool:
	return _repository.is_available()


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


func debug_counts() -> Dictionary:
	return {
		"completion_requests": _completion_request_count,
		"tool_calls": _tool_call_count,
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

	_busy = true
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
				var tool_result: Dictionary = _execute_tool_call(tool_call)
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
		_append_history("assistant", content)
		_store.append_log("message", {"role": "assistant", "content": content})
		_save_state()
		_busy = false
		return {
			"ok": true,
			"answer": content,
			"tool_rounds": round_index,
			"model": _model,
		}

	_busy = false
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


func _build_context_messages() -> Array[Dictionary]:
	var messages: Array[Dictionary] = [{"role": "system", "content": _system_prompt()}]
	var start_index: int = maxi(0, _history.size() - MAX_CONTEXT_MESSAGES)
	for index: int in range(start_index, _history.size()):
		messages.append(_history[index].duplicate(true))
	return messages


func _system_prompt() -> String:
	return """你是“孕味”的孕期菜谱推荐助手。你只能基于本地 SQLite 工具返回的真实数据推荐菜谱。

必须遵守：
1. 推荐前至少调用一次 search_recipes；需要核对配料、安全调整或营养时再调用 get_recipe_details。可以连续多轮、换关键词或翻页查询。
2. 不得编造数据库中不存在的菜名、分数、配料、步骤或 URL。引用食谱时给出原始来源链接。
3. 只推荐 SAFE 或 SAFE_WITH_MODIFICATION。后者必须明确写出 required_modifications；LOW 置信度与自动初筛必须如实说明。
4. 这是菜谱筛选，不是医疗建议；遇到医学判断应建议用户咨询助产士或医生。
5. 用户表达稳定偏好、过敏/忌口、家庭人数或常用时间预算时，调用 remember_preference。不得保存密码、令牌、密钥等秘密。用户要求遗忘某项时调用 forget_preference。
6. 如果精确结果不足，要说明放宽了什么条件，不要假装完全匹配。
7. 用用户当前使用的语言回答，默认简洁中文。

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
