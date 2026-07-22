class_name WeeklyMenuGenerator
extends RefCounted


func generate(recipes: Array, constraints: Dictionary) -> Dictionary:
	var requested: int = maxi(1, int(constraints.get("meal_count", 7)))
	var excluded_value: Variant = constraints.get("excluded_recipe_ids", [])
	var excluded_ids: Array = excluded_value if excluded_value is Array else []
	var selected: Array[Dictionary] = []
	var used: Dictionary = {}
	var last_protein: String = ""
	var protein_streak: int = 0
	for recipe_value: Variant in recipes:
		if recipe_value is not Dictionary:
			continue
		var recipe: Dictionary = recipe_value
		var recipe_id: int = int(recipe.get("id", 0))
		var status: String = str(recipe.get("pregnancy_status", ""))
		if recipe_id <= 0 or used.has(recipe_id) or excluded_ids.has(recipe_id):
			continue
		if status != "SAFE" and status != "SAFE_WITH_MODIFICATION":
			continue
		var protein: String = str(recipe.get("main_protein", "")).strip_edges()
		if not protein.is_empty() and protein == last_protein and protein_streak >= 2:
			continue
		selected.append(recipe)
		used[recipe_id] = true
		if protein.is_empty() or protein != last_protein:
			last_protein = protein
			protein_streak = 1
		else:
			protein_streak += 1
		if selected.size() >= requested:
			break
	return {
		"status": "OK" if selected.size() == requested else "PARTIAL",
		"recipes": selected,
		"requested": requested,
		"selected": selected.size(),
	}
