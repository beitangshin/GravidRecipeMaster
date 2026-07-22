class_name MenuRepository
extends RefCounted

var _planner: PlannerRepository


func _init(planner_store: PlannerRepository = null) -> void:
	_planner = planner_store if planner_store != null else PlannerRepository.new()


func latest_menu() -> Dictionary:
	return _planner.week_plan(_planner.current_week_start())


func create_week(week_start: String, auto_fill_dinners: bool = false) -> Dictionary:
	var result: Dictionary = _planner.ensure_week(week_start)
	if bool(result.get("ok", false)) and auto_fill_dinners:
		return _planner.auto_fill_dinners(week_start)
	return result


func set_meal(
	week_start: String,
	meal_date: String,
	meal_slot: String,
	recipe_id: int,
	servings: float = 2.0,
) -> Dictionary:
	return _planner.set_meal(week_start, meal_date, meal_slot, recipe_id, servings)
