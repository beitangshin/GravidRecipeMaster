class_name RecipeFilter
extends RefCounted


func apply(recipes: Array, filters: Dictionary) -> Array:
	return recipes.filter(func(recipe: Dictionary) -> bool:
		if filters.has("pregnancy_status") and recipe.get("pregnancy_status") != filters["pregnancy_status"]:
			return false
		if filters.has("maximum_minutes") and recipe.get("total_minutes", 999999) > filters["maximum_minutes"]:
			return false
		if filters.has("main_protein") and recipe.get("main_protein") != filters["main_protein"]:
			return false
		return true
	)

