class_name HelpPage
extends PanelContainer

signal back_requested


func _back() -> void:
	back_requested.emit()
