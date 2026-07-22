class_name AppState
extends Node

signal screen_changed(screen_name: String)

var current_screen: String = "HomeDashboard"
var saved_filters: Dictionary = {}


func navigate(screen_name: String) -> void:
	current_screen = screen_name
	screen_changed.emit(screen_name)
