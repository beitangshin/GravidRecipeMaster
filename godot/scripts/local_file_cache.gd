class_name LocalFileCache
extends RefCounted

## Native GDExtensions (e.g. the SQLite addon) call into C/C++ and need a real
## OS file path - they can't read a resource packed inside the exported .pck
## the way Godot's own FileAccess can. This copies a res:// file out to
## user:// once (skipped on later runs if already present) and returns the
## globalized, always-real path to that copy.
static func ensure_local_copy(res_path: String) -> String:
	var user_path: String = res_path.replace("res://", "user://")
	if not FileAccess.file_exists(user_path):
		DirAccess.make_dir_recursive_absolute(user_path.get_base_dir())
		var source: FileAccess = FileAccess.open(res_path, FileAccess.READ)
		if source == null:
			push_error("LocalFileCache: source %s not found/openable (error %d)" % [res_path, FileAccess.get_open_error()])
			return ProjectSettings.globalize_path(user_path)
		var bytes: PackedByteArray = source.get_buffer(source.get_length())
		source.close()
		var dest: FileAccess = FileAccess.open(user_path, FileAccess.WRITE)
		if dest == null:
			push_error("LocalFileCache: failed to open destination %s (error %d)" % [user_path, FileAccess.get_open_error()])
			return ProjectSettings.globalize_path(user_path)
		dest.store_buffer(bytes)
		dest.close()
	return ProjectSettings.globalize_path(user_path)
