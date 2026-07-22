class_name MenuRepository
extends RefCounted

var _database: DatabaseService


func _init(database: DatabaseService) -> void:
	_database = database


func latest_menu() -> Dictionary:
	var data: Variant = _database.load_json("weekly_menu_latest.json")
	return data if data is Dictionary else {"status": "NOT_AVAILABLE"}
