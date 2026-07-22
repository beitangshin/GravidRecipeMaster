class_name AddToPlanDialog
extends ConfirmationDialog

signal recipe_added(week_start: String)

const DAY_NAMES: Array[String] = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

@onready var recipe_label: Label = %AddRecipeTitle
@onready var day_option: OptionButton = %AddDay
@onready var meal_option: OptionButton = %AddMeal
@onready var servings: SpinBox = %AddServings
@onready var message_label: Label = %AddMessage

var store: PlannerRepository
var repository: SqliteRepository
var recipe_id: int = 0
var week_start: String = ""


func configure(planner_store: PlannerRepository, core_repository: SqliteRepository) -> void:
	store = planner_store
	repository = core_repository


func open_recipe(next_recipe_id: int, next_week_start: String = "") -> void:
	recipe_id = next_recipe_id
	week_start = next_week_start if not next_week_start.is_empty() else store.current_week_start()
	var recipe: Dictionary = repository.recipe_summary(recipe_id)
	if recipe.is_empty():
		return
	recipe_label.text = "加入：" + _title(recipe)
	day_option.clear()
	for index: int in range(7):
		var date: String = store.date_for_offset(week_start, index)
		day_option.add_item("%s · %s" % [DAY_NAMES[index], date])
		day_option.set_item_metadata(index, date)
	meal_option.clear()
	for entry: Dictionary in [
		{"label": "早餐", "slot": "BREAKFAST"},
		{"label": "午餐", "slot": "LUNCH"},
		{"label": "晚餐", "slot": "DINNER"},
	]:
		var option_index: int = meal_option.item_count
		meal_option.add_item(str(entry.get("label", "")))
		meal_option.set_item_metadata(option_index, str(entry.get("slot", "")))
	meal_option.select(2)
	servings.value = 2.0
	message_label.text = "如果该餐次已有菜谱，保存后会明确替换它。"
	popup_centered(Vector2i(520, 330))


func _confirm_add() -> void:
	var meal_date: String = str(day_option.get_item_metadata(day_option.selected))
	var meal_slot: String = str(meal_option.get_item_metadata(meal_option.selected))
	var result: Dictionary = store.set_meal(
		week_start, meal_date, meal_slot, recipe_id, float(servings.value)
	)
	if not bool(result.get("ok", false)):
		message_label.text = str(result.get("error", store.last_error()))
		return
	recipe_added.emit(week_start)
	hide()


func _title(recipe: Dictionary) -> String:
	var chinese: String = _clean(recipe.get("title_zh", null))
	return chinese if not chinese.is_empty() else _clean(recipe.get("title_sv", null))


func _clean(value: Variant) -> String:
	if value == null:
		return ""
	var text: String = str(value)
	return "" if text == "<null>" or text == "Null" else text.strip_edges()
