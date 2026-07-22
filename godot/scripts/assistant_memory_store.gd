class_name AssistantMemoryStore
extends RefCounted

const DEFAULT_ROOT: String = "user://assistant"
const STATE_FILE: String = "state.json"
const LOG_FILE: String = "assistant.log.jsonl"

var _root_path: String


func _init(root_path: String = DEFAULT_ROOT) -> void:
	_root_path = root_path.trim_suffix("/")
	_ensure_directory()


func load_state() -> Dictionary:
	var state_path: String = _root_path + "/" + STATE_FILE
	if not FileAccess.file_exists(state_path):
		return _empty_state()
	var file: FileAccess = FileAccess.open(state_path, FileAccess.READ)
	if file == null:
		return _empty_state()
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is not Dictionary:
		return _empty_state()
	var parsed_state: Dictionary = parsed
	var messages_value: Variant = parsed_state.get("messages", [])
	var memory_value: Variant = parsed_state.get("memory", {})
	return {
		"messages": messages_value if messages_value is Array else [],
		"memory": memory_value if memory_value is Dictionary else {},
	}


func save_state(messages: Array, memory: Dictionary) -> bool:
	_ensure_directory()
	var file: FileAccess = FileAccess.open(_root_path + "/" + STATE_FILE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({
		"version": 1,
		"updated_at": Time.get_datetime_string_from_system(true),
		"messages": messages,
		"memory": memory,
	}, "  "))
	return true


func append_log(event_type: String, payload: Dictionary) -> bool:
	_ensure_directory()
	var log_path: String = _root_path + "/" + LOG_FILE
	var file: FileAccess = FileAccess.open(log_path, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(log_path, FileAccess.WRITE)
	if file == null:
		return false
	file.seek_end()
	file.store_line(JSON.stringify({
		"timestamp": Time.get_datetime_string_from_system(true),
		"event": event_type,
		"payload": payload,
	}))
	return true


func clear() -> bool:
	var success: bool = true
	for file_name: String in [STATE_FILE, LOG_FILE]:
		var absolute_path: String = ProjectSettings.globalize_path(_root_path + "/" + file_name)
		if FileAccess.file_exists(_root_path + "/" + file_name):
			success = DirAccess.remove_absolute(absolute_path) == OK and success
	return success


func root_path() -> String:
	return _root_path


func _ensure_directory() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_root_path))


func _empty_state() -> Dictionary:
	return {"messages": [], "memory": {}}
