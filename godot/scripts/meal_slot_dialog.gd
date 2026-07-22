class_name MealSlotDialog
extends ConfirmationDialog

signal meal_changed
signal recipe_preview_requested(recipe_id: int)

@onready var slot_title: Label = %SlotTitle
@onready var current_label: Label = %SlotCurrent
@onready var search_input: LineEdit = %SlotSearch
@onready var results: ItemList = %SlotResults
@onready var servings: SpinBox = %SlotServings
@onready var remove_button: Button = %SlotRemove
@onready var message_label: Label = %SlotMessage

var store: PlannerRepository
var repository: SqliteRepository
var week_start: String = ""
var meal_date: String = ""
var meal_slot: String = ""
var current_recipe_id: int = 0


func configure(planner_store: PlannerRepository, core_repository: SqliteRepository) -> void:
	store = planner_store
	repository = core_repository


func open_slot(next_week_start: String, next_date: String, next_slot: String) -> void:
	week_start = next_week_start
	meal_date = next_date
	meal_slot = next_slot
	current_recipe_id = 0
	var slot_names: Dictionary = {"BREAKFAST": "早餐", "LUNCH": "午餐", "DINNER": "晚餐"}
	slot_title.text = "%s · %s" % [meal_date, str(slot_names.get(meal_slot, meal_slot))]
	current_label.text = "当前：未安排"
	remove_button.disabled = true
	servings.value = 2.0
	var week: Dictionary = store.week_plan(week_start)
	var items_value: Variant = week.get("items", [])
	var items: Array = items_value if items_value is Array else []
	for item_value: Variant in items:
		if item_value is not Dictionary:
			continue
		var item: Dictionary = item_value
		if str(item.get("meal_date", "")) == meal_date and str(item.get("meal_slot", "")) == meal_slot:
			current_recipe_id = int(item.get("recipe_id", 0))
			var recipe_value: Variant = item.get("recipe", {})
			var recipe: Dictionary = recipe_value if recipe_value is Dictionary else {}
			current_label.text = "当前：" + _title(recipe)
			servings.value = _number(item.get("servings", null), 2.0)
			remove_button.disabled = false
			break
	search_input.text = ""
	message_label.text = "搜索本地 23,399 道 ICA 菜谱，选中后保存即可替换当前餐次。"
	_search()
	popup_centered(Vector2i(680, 530))
	search_input.grab_focus()


func _search(_submitted: String = "") -> void:
	results.clear()
	var response: Dictionary = repository.search_recipes(search_input.text, 0, 8)
	var items_value: Variant = response.get("items", [])
	var items: Array = items_value if items_value is Array else []
	for item_value: Variant in items:
		if item_value is not Dictionary:
			continue
		var item: Dictionary = item_value
		var index: int = results.add_item("%s\n%s · %s 分钟 · 综合 %.1f" % [
			_title(item), str(item.get("pregnancy_status", "")),
			str(item.get("total_minutes", "?")), _number(item.get("overall_score", null), 0.0),
		])
		results.set_item_metadata(index, int(item.get("id", 0)))
	message_label.text = "找到 %d 道 · 这里显示前 %d 道" % [int(response.get("total", 0)), items.size()]


func _save() -> void:
	var selected: PackedInt32Array = results.get_selected_items()
	var recipe_id: int = current_recipe_id
	if not selected.is_empty():
		recipe_id = int(results.get_item_metadata(selected[0]))
	if recipe_id <= 0:
		message_label.text = "请先选择一道菜。"
		return
	var result: Dictionary = store.set_meal(
		week_start, meal_date, meal_slot, recipe_id, float(servings.value)
	)
	if not bool(result.get("ok", false)):
		message_label.text = str(result.get("error", store.last_error()))
		return
	meal_changed.emit()
	hide()


func _remove() -> void:
	if current_recipe_id <= 0:
		return
	store.remove_meal(week_start, meal_date, meal_slot)
	meal_changed.emit()
	hide()


func _preview(index: int) -> void:
	var recipe_id: int = int(results.get_item_metadata(index))
	if recipe_id > 0:
		recipe_preview_requested.emit(recipe_id)


func _title(recipe: Dictionary) -> String:
	var chinese: String = _clean(recipe.get("title_zh", null))
	return chinese if not chinese.is_empty() else _clean(recipe.get("title_sv", null))


func _clean(value: Variant) -> String:
	if value == null:
		return ""
	var text: String = str(value)
	return "" if text == "<null>" or text == "Null" else text.strip_edges()


func _number(value: Variant, fallback: float) -> float:
	var text: String = _clean(value)
	return text.to_float() if text.is_valid_float() else fallback
