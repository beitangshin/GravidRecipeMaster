class_name AppState
extends Node

signal screen_changed(screen_name: String)

var current_screen := "HomeDashboard"
var saved_filters := {}


func navigate(screen_name: String) -> void:
	current_screen = screen_name
	screen_changed.emit(screen_name)

