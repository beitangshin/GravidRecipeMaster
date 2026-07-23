class_name ShoppingListPage
extends PanelContainer

signal planner_requested(week_start: String)

@onready var week_label: Label = %ShoppingWeek
@onready var stats_label: Label = %ShoppingStats
@onready var items_list: VBoxContainer = %ItemsList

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


func show_week(next_week_start: String, generate: bool = false) -> void:
	week_start = next_week_start
	if not is_node_ready():
		return
	if generate:
		store.generate_shopping_list(week_start)
	refresh()


func refresh() -> void:
	week_label.text = "%s ～ %s" % [week_start, store.date_for_offset(week_start, 6)]
	var result: Dictionary = store.shopping_list(week_start)
	if not bool(result.get("ok", false)):
		stats_label.text = str(result.get("error", store.last_error()))
		return
	var items_value: Variant = result.get("items", [])
	var items: Array = items_value if items_value is Array else []
	_update_stats(items)
	_render_items(items)


func _update_stats(items: Array) -> void:
	var checked_count: int = 0
	for item_value: Variant in items:
		if item_value is Dictionary:
			checked_count += int(item_value.get("checked", 0))
	stats_label.text = "共 %d 项 · 已完成 %d 项" % [items.size(), checked_count] if not items.is_empty() else "当前周还没有采购清单，点击“一键生成”按周食谱汇总真实配料。"


func _render_items(items: Array) -> void:
	for child: Node in items_list.get_children():
		child.queue_free()
	var department_sections: Dictionary = {}
	for item_value: Variant in items:
		if item_value is not Dictionary:
			continue
		var item: Dictionary = item_value
		var department: String = str(item.get("department", "其他"))
		if not department_sections.has(department):
			var section: VBoxContainer = VBoxContainer.new()
			section.add_theme_constant_override("separation", 4)
			var header: Label = Label.new()
			header.text = department
			header.add_theme_font_size_override("font_size", 13)
			header.add_theme_color_override("font_color", Color("16392d"))
			section.add_child(header)
			items_list.add_child(section)
			department_sections[department] = section
		var section: VBoxContainer = department_sections[department]
		section.add_child(_build_item_row(item))


func _build_item_row(item: Dictionary) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 44)
	row.add_theme_constant_override("separation", 10)

	var check: CheckBox = CheckBox.new()
	check.button_pressed = int(item.get("checked", 0)) == 1
	var item_id: int = int(item.get("id", 0))
	check.toggled.connect(_on_item_toggled.bind(item_id))
	row.add_child(check)

	var texts: VBoxContainer = VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 1)
	row.add_child(texts)

	var name_label: Label = Label.new()
	name_label.text = str(item.get("display_name", "未命名食材"))
	name_label.add_theme_color_override("font_color", Color("16503e"))
	texts.add_child(name_label)

	var references_value: Variant = item.get("recipe_references", [])
	var references: Array = references_value if references_value is Array else []
	var reference_strings: PackedStringArray = []
	for reference: Variant in references:
		reference_strings.append(str(reference))
	var detail_parts: PackedStringArray = [str(item.get("search_term", ""))]
	if not reference_strings.is_empty():
		detail_parts.append("用于 " + "、".join(reference_strings))
	var detail_label: Label = Label.new()
	detail_label.text = " · ".join(detail_parts)
	detail_label.add_theme_font_size_override("font_size", 11)
	detail_label.add_theme_color_override("font_color", Color("7f8d85"))
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(detail_label)

	var quantity_label: Label = Label.new()
	quantity_label.text = _quantity_text(item)
	quantity_label.add_theme_color_override("font_color", Color("38443c"))
	quantity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(quantity_label)

	return row


func _on_item_toggled(pressed: bool, item_id: int) -> void:
	if item_id <= 0:
		return
	var update: Dictionary = store.toggle_shopping_item(item_id, pressed)
	if not bool(update.get("ok", false)):
		stats_label.text = str(update.get("error", store.last_error()))
		return
	var result: Dictionary = store.shopping_list(week_start)
	var items_value: Variant = result.get("items", [])
	if bool(result.get("ok", false)) and items_value is Array:
		_update_stats(items_value)


func _generate() -> void:
	store.generate_shopping_list(week_start)
	refresh()


func _open_planner() -> void:
	planner_requested.emit(week_start)


func _quantity_text(item: Dictionary) -> String:
	var quantity_value: Variant = item.get("quantity_needed", null)
	if quantity_value == null or str(quantity_value) == "<null>":
		return "按需"
	var quantity: float = str(quantity_value).to_float()
	var amount: String = "%.0f" % quantity if is_equal_approx(quantity, roundf(quantity)) else "%.2f" % quantity
	var unit: String = str(item.get("unit", "")).strip_edges()
	return amount + (" " + unit if not unit.is_empty() and unit != "<null>" else "")
