class_name ExternalDataPath
extends RefCounted

## Windows distribution ships as a client + folder (exe + a loose game_data/
## folder sitting next to it), not a single embedded file - so at runtime we
## resolve straight to a real OS path next to the running executable instead
## of packing these into the .pck. In the editor there is no "next to the
## exe" folder, so fall back to the project's own game_data/ mirror.
static func resolve(relative_path: String) -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://game_data/" + relative_path)
	return OS.get_executable_path().get_base_dir().path_join("game_data").path_join(relative_path)


## Resolves a file expected to sit directly next to the executable (not under
## game_data/), such as the .env holding the DeepSeek API key.
static func resolve_next_to_executable(relative_path: String) -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://" + relative_path)
	return OS.get_executable_path().get_base_dir().path_join(relative_path)
