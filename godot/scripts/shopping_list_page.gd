class_name ShoppingListPage
extends PanelContainer

signal planner_requested(week_start: String)

@onready var week_label: Label = %ShoppingWeek
@onready var stats_label: Label = %ShoppingStats
@onready var tree: Tree = %ShoppingTree

var store: PlannerRepository
var week_start: String = ""
var _rendering: bool = false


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
	# Clearing a Tree while a checkbox edit is being committed can synchronously
	# emit item_edited. Ignore that re-entrant signal or the nested refresh clears
	# the TreeItems that this render is still building.
	_rendering = true
	tree.clear()
	var root: TreeItem = tree.create_item()
	if root == null:
		_rendering = false
		stats_label.text = "采购清单渲染失败，请重试。"
		return
	var department_rows: Dictionary = {}
	for item_value: Variant in items:
		if item_value is not Dictionary:
			continue
		var item: Dictionary = item_value
		var department: String = str(item.get("department", "其他"))
		if not department_rows.has(department):
			var header: TreeItem = tree.create_item(root)
			if header == null:
				continue
			header.set_text(0, department)
			header.set_text(1, "")
			header.set_custom_bg_color(0, Color("e5ede3"))
			header.set_custom_bg_color(1, Color("e5ede3"))
			header.set_selectable(0, false)
			department_rows[department] = header
		var parent: TreeItem = department_rows[department]
		var row: TreeItem = tree.create_item(parent)
		if row == null:
			continue
		row.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		row.set_editable(0, true)
		row.set_checked(0, int(item.get("checked", 0)) == 1)
		row.set_text(0, str(item.get("display_name", "未命名食材")))
		row.set_text(1, _quantity_text(item))
		var references_value: Variant = item.get("recipe_references", [])
		var references: Array = references_value if references_value is Array else []
		var reference_strings: PackedStringArray = []
		for reference: Variant in references:
			reference_strings.append(str(reference))
		row.set_text(2, "、".join(reference_strings))
		row.set_text(3, str(item.get("search_term", "")))
		row.set_metadata(0, int(item.get("id", 0)))
		row.collapsed = false
	_rendering = false


func _configure_tree() -> void:
	tree.columns = 4
	tree.hide_root = true
	tree.column_titles_visible = true
	tree.set_column_title(0, "食材")
	tree.set_column_title(1, "需要数量")
	tree.set_column_title(2, "用于菜谱")
	tree.set_column_title(3, "ICA 搜索词")
	tree.set_column_expand(0, true)
	tree.set_column_expand(1, false)
	tree.set_column_custom_minimum_width(1, 105)
	tree.set_column_expand(2, true)
	tree.set_column_expand(3, true)


func _item_edited() -> void:
	if _rendering:
		return
	var item: TreeItem = tree.get_edited()
	if item == null:
		return
	var item_id: int = int(item.get_metadata(0))
	if item_id > 0:
		var update: Dictionary = store.toggle_shopping_item(item_id, item.is_checked(0))
		if not bool(update.get("ok", false)):
			stats_label.text = str(update.get("error", store.last_error()))
			return
		# The edited TreeItem already has the new checkbox value. Updating only the
		# summary avoids clearing the Tree from inside its own item_edited signal.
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
