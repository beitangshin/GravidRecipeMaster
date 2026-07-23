class_name WeeklyPlannerPage
extends PanelContainer

signal slot_edit_requested(week_start: String, meal_date: String, meal_slot: String)
signal shopping_requested(week_start: String)

const DAY_NAMES: Array[String] = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
const SLOT_NAMES: Dictionary = {"BREAKFAST": "早餐", "LUNCH": "午餐", "DINNER": "晚餐"}

@onready var week_label: Label = %PlannerWeek
@onready var stats_label: Label = %PlannerStats
@onready var days_list: VBoxContainer = %DaysList
@onready var clear_confirmation: ConfirmationDialog = %PlannerClearConfirmation

var store: PlannerRepository
var week_start: String = ""


func _ready() -> void:
	if store == null:
		store = PlannerRepository.new()
	if week_start.is_empty():
		week_start = store.current_week_start()
	refresh()


func configure(planner_store: PlannerRepository) -> void:
	store = planner_store
	if is_node_ready():
		week_start = store.current_week_start()
		refresh()


func show_week(next_week_start: String) -> void:
	week_start = next_week_start
	if is_node_ready():
		refresh()


func refresh() -> void:
	if store == null or not store.is_available():
		stats_label.text = "周食谱数据库不可用"
		return
	var result: Dictionary = store.week_plan(week_start)
	if not bool(result.get("ok", false)):
		stats_label.text = str(result.get("error", store.last_error()))
		return
	var items_value: Variant = result.get("items", [])
	var items: Array = items_value if items_value is Array else []
	var by_slot: Dictionary = {}
	for item_value: Variant in items:
		if item_value is Dictionary:
			var item: Dictionary = item_value
			by_slot[_slot_key(str(item.get("meal_date", "")), str(item.get("meal_slot", "")))] = item
	week_label.text = "%s ～ %s" % [week_start, store.date_for_offset(week_start, 6)]
	stats_label.text = "已安排 %d / 21 餐 · 点击任意餐格即可搜索、替换或移除" % items.size()
	for child: Node in days_list.get_children():
		child.queue_free()
	for day_index: int in range(7):
		var date: String = store.date_for_offset(week_start, day_index)
		days_list.add_child(_build_day_section(date, DAY_NAMES[day_index], by_slot))


func _build_day_section(date: String, day_name: String, by_slot: Dictionary) -> Control:
	var section: VBoxContainer = VBoxContainer.new()
	section.add_theme_constant_override("separation", 6)
	var header: Label = Label.new()
	header.text = "%s · %s" % [day_name, date.substr(5)]
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color("16392d"))
	section.add_child(header)
	for slot_index: int in range(3):
		var slot: String = PlannerRepository.MEAL_SLOTS[slot_index]
		var key: String = _slot_key(date, slot)
		var planned_value: Variant = by_slot.get(key, {})
		var planned: Dictionary = planned_value if planned_value is Dictionary else {}
		var recipe_value: Variant = planned.get("recipe", {})
		var recipe: Dictionary = recipe_value if recipe_value is Dictionary else {}
		var title: String = _recipe_title(recipe)
		var row: Button = Button.new()
		row.custom_minimum_size = Vector2(0, 48)
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text = "%s   %s" % [SLOT_NAMES[slot], title if not title.is_empty() else "＋ 添加"]
		row.tooltip_text = "点击编辑%s%s" % [SLOT_NAMES[slot], "：" + title if not title.is_empty() else ""]
		row.add_theme_color_override("font_color", Color("16503e") if not title.is_empty() else Color("7f8d85"))
		row.pressed.connect(_on_slot_pressed.bind(date, slot))
		section.add_child(row)
	return section


func _on_slot_pressed(date: String, slot: String) -> void:
	slot_edit_requested.emit(week_start, date, slot)


func _previous_week() -> void:
	show_week(store.date_for_offset(week_start, -7))


func _next_week() -> void:
	show_week(store.date_for_offset(week_start, 7))


func _this_week() -> void:
	show_week(store.current_week_start())


func _create_week() -> void:
	store.ensure_week(week_start)
	store.auto_fill_dinners(week_start)
	refresh()


func _request_clear() -> void:
	clear_confirmation.popup_centered()


func _confirm_clear() -> void:
	store.clear_week(week_start)
	refresh()


func _generate_shopping() -> void:
	shopping_requested.emit(week_start)


func _slot_key(date: String, slot: String) -> String:
	return date + "|" + slot


func _recipe_title(recipe: Dictionary) -> String:
	var chinese: String = _clean(recipe.get("title_zh", null))
	return chinese if not chinese.is_empty() else _clean(recipe.get("title_sv", null))


func _clean(value: Variant) -> String:
	if value == null:
		return ""
	var text: String = str(value)
	return "" if text == "<null>" or text == "Null" else text.strip_edges()
