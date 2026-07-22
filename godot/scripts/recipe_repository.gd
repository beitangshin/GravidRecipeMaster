class_name RecipeRepository
extends RefCounted

var _database: DatabaseService


func _init(database: DatabaseService) -> void:
	_database = database


func all_recipes() -> Array:
	var data: Variant = _database.load_json("recipes.json")
	return data if data is Array else []


func safe_recommendations() -> Array:
	return all_recipes().filter(func(recipe: Dictionary) -> bool:
		return recipe.get("pregnancy_status") in ["SAFE", "SAFE_WITH_MODIFICATION"]
	)
