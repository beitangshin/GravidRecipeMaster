class_name DatabaseService
extends RefCounted


func load_json(relative_export_path: String) -> Variant:
	var development_path: String = ProjectSettings.globalize_path("res://exports/" + relative_export_path)
	var file: FileAccess = FileAccess.open(development_path, FileAccess.READ)
	if file == null:
		push_error("Unable to open prepared export: " + development_path)
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed == null:
		push_error("Invalid JSON export: " + development_path)
	return parsed
