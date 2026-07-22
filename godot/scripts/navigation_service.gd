class_name NavigationService
extends RefCounted

var app_state: AppState


func _init(state: AppState) -> void:
	app_state = state


func go_to(screen_name: String) -> void:
	app_state.navigate(screen_name)

