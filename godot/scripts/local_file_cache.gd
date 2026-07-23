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
		var error: Error = DirAccess.copy_absolute(res_path, user_path)
		if error != OK:
			push_error("LocalFileCache: failed to copy %s to %s (error %d)" % [res_path, user_path, error])
	return ProjectSettings.globalize_path(user_path)
