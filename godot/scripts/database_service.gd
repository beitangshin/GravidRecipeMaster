class_name DatabaseService
extends RefCounted


func load_json(relative_export_path: String) -> Variant:
	var resource_path: String = "res://game_data/" + relative_export_path
	var local_path: String = LocalFileCache.ensure_local_copy(resource_path)
	var file: FileAccess = FileAccess.open(local_path, FileAccess.READ)
	if file == null:
		push_error("Unable to open prepared export: " + local_path)
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed == null:
		push_error("Invalid JSON export: " + local_path)
	return parsed
