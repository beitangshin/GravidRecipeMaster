class_name ShoppingRepository
extends RefCounted


func grouped_items(items: Array) -> Dictionary:
	var groups: Dictionary = {}
	for item in items:
		var department: String = item.get("department", "Other")
		if not groups.has(department):
			groups[department] = []
		groups[department].append(item)
	return groups
