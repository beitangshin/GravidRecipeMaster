class_name WeeklyPlannerPage
extends PanelContainer

signal slot_edit_requested(week_start: String, meal_date: String, meal_slot: String)
signal shopping_requested(week_start: String)

const DAY_NAMES: Array[String] = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
const SLOT_NAMES: Dictionary = {"BREAKFAST": "早餐", "LUNCH": "午餐", "DINNER": "晚餐"}

@onready var week_label: Label = %PlannerWeek
@onready var stats_label: Label = %PlannerStats
@onready var tree: Tree = %PlannerTree
@onready var clear_confirmation: ConfirmationDialog = %PlannerClearConfirmation

var store: PlannerRepository
var week_start: String = ""


func _ready() -> void:
	_configure_tree()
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
	tree.clear()
	var root: TreeItem = tree.create_item()
	for day_index: int in range(7):
		var date: String = store.date_for_offset(week_start, day_index)
		var row: TreeItem = tree.create_item(root)
		row.set_text(0, "%s\n%s" % [DAY_NAMES[day_index], date.substr(5)])
		row.set_metadata(0, date)
		for slot_index: int in range(3):
			var slot: String = PlannerRepository.MEAL_SLOTS[slot_index]
			var key: String = _slot_key(date, slot)
			var planned_value: Variant = by_slot.get(key, {})
			var planned: Dictionary = planned_value if planned_value is Dictionary else {}
			var recipe_value: Variant = planned.get("recipe", {})
			var recipe: Dictionary = recipe_value if recipe_value is Dictionary else {}
			var title: String = _recipe_title(recipe)
			row.set_text(slot_index + 1, title if not title.is_empty() else "＋ 添加")
			row.set_tooltip_text(slot_index + 1, "点击编辑%s%s" % [SLOT_NAMES[slot], "：" + title if not title.is_empty() else ""])
			row.set_metadata(slot_index + 1, {
				"week_start": week_start, "meal_date": date, "meal_slot": slot,
				"recipe_id": int(planned.get("recipe_id", 0)),
			})
			if title.is_empty():
				row.set_custom_color(slot_index + 1, Color("7f8d85"))
			else:
				row.set_custom_color(slot_index + 1, Color("16503e"))


func _configure_tree() -> void:
	tree.columns = 4
	tree.hide_root = true
	tree.column_titles_visible = true
	tree.set_column_title(0, "日期")
	tree.set_column_title(1, "早餐")
	tree.set_column_title(2, "午餐")
	tree.set_column_title(3, "晚餐")
	tree.set_column_expand(0, false)
	tree.set_column_custom_minimum_width(0, 96)
	for column: int in range(1, 4):
		tree.set_column_expand(column, true)


func _selected_cell() -> void:
	var selected: TreeItem = tree.get_selected()
	var column: int = tree.get_selected_column()
	if selected == null or column <= 0:
		return
	var metadata: Variant = selected.get_metadata(column)
	if metadata is not Dictionary:
		return
	var cell: Dictionary = metadata
	slot_edit_requested.emit(
		str(cell.get("week_start", week_start)),
		str(cell.get("meal_date", "")),
		str(cell.get("meal_slot", "")),
	)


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
