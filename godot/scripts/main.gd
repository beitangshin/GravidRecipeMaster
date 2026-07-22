extends Control

const SCREEN_NAMES: Array[String] = [
	"今日概览", "食谱浏览", "每周计划", "购物清单", "食材词典", "审核队列"
]

@onready var screen_title: Label = %ScreenTitle
@onready var header_subtitle: Label = %HeaderSubtitle
@onready var date_label: Label = %Date
@onready var featured_title: Label = %FeaturedTitle
@onready var featured_meta: Label = %FeaturedMeta
@onready var hero_status: Label = %HeroStatus
@onready var open_recipe: Button = %OpenRecipe
@onready var safe_value: Label = %SafeValue
@onready var modify_value: Label = %ModifyValue
@onready var avoid_value: Label = %AvoidValue
@onready var review_value: Label = %ReviewValue
@onready var coverage_label: Label = %CoverageLabel
@onready var coverage_bar: ProgressBar = %CoverageBar
@onready var protein_label: Label = %ProteinLabel
@onready var protein_bar: ProgressBar = %ProteinBar
@onready var dictionary_label: Label = %DictionaryLabel
@onready var dictionary_bar: ProgressBar = %DictionaryBar

@onready var home_button: Button = %Home
@onready var recipes_button: Button = %Recipes
@onready var planner_button: Button = %Planner
@onready var shopping_button: Button = %Shopping
@onready var dictionary_button: Button = %Dictionary
@onready var review_button: Button = %Review
@onready var hero: PanelContainer = %Hero
@onready var stats: HBoxContainer = %Stats
@onready var lower: HBoxContainer = %Lower

@onready var module_page: PanelContainer = %ModulePage
@onready var module_eyebrow: Label = %ModuleEyebrow
@onready var module_title: Label = %ModuleTitle
@onready var module_description: Label = %ModuleDescription
@onready var module_input: LineEdit = %ModuleInput
@onready var module_action: Button = %ModuleAction
@onready var metric_1_value: Label = %Metric1Value
@onready var metric_1_label: Label = %Metric1Label
@onready var metric_2_value: Label = %Metric2Value
@onready var metric_2_label: Label = %Metric2Label
@onready var metric_3_value: Label = %Metric3Value
@onready var metric_3_label: Label = %Metric3Label
@onready var module_result_count: Label = %ModuleResultCount
@onready var module_footer: Label = %ModuleFooter

@onready var row_1: PanelContainer = %Row1
@onready var row_2: PanelContainer = %Row2
@onready var row_3: PanelContainer = %Row3
@onready var row_4: PanelContainer = %Row4
@onready var row_1_title: Label = %Row1Title
@onready var row_2_title: Label = %Row2Title
@onready var row_3_title: Label = %Row3Title
@onready var row_4_title: Label = %Row4Title
@onready var row_1_meta: Label = %Row1Meta
@onready var row_2_meta: Label = %Row2Meta
@onready var row_3_meta: Label = %Row3Meta
@onready var row_4_meta: Label = %Row4Meta
@onready var row_1_badge: Label = %Row1Badge
@onready var row_2_badge: Label = %Row2Badge
@onready var row_3_badge: Label = %Row3Badge
@onready var row_4_badge: Label = %Row4Badge

var database: DatabaseService = DatabaseService.new()
var featured_url: String = ""
var summary_data: Dictionary = {}
var current_screen: String = "今日概览"
var module_rows: Array[Dictionary] = []
var module_default_footer: String = ""
var navigation_buttons: Array[Button] = []
var row_panels: Array[PanelContainer] = []
var row_titles: Array[Label] = []
var row_metas: Array[Label] = []
var row_badges: Array[Label] = []
var nav_active_style: StyleBox
var nav_normal_style: StyleBox
var nav_hover_style: StyleBox


func _ready() -> void:
	navigation_buttons = [
		home_button, recipes_button, planner_button,
		shopping_button, dictionary_button, review_button,
	]
	row_panels = [row_1, row_2, row_3, row_4]
	row_titles = [row_1_title, row_2_title, row_3_title, row_4_title]
	row_metas = [row_1_meta, row_2_meta, row_3_meta, row_4_meta]
	row_badges = [row_1_badge, row_2_badge, row_3_badge, row_4_badge]
	nav_active_style = home_button.get_theme_stylebox("normal")
	nav_normal_style = recipes_button.get_theme_stylebox("normal")
	nav_hover_style = recipes_button.get_theme_stylebox("hover")
	date_label.text = _format_today()

	var summary_value: Variant = database.load_json("app_summary.json")
	if summary_value is Dictionary:
		summary_data = summary_value
		_populate_dashboard(summary_data)
	else:
		header_subtitle.text = "数据摘要载入失败，请先运行 Python 导出命令。"
		open_recipe.disabled = true

	_show_screen("今日概览")


func _populate_dashboard(summary: Dictionary) -> void:
	var status_value: Variant = summary.get("status_counts", {})
	var statuses: Dictionary = status_value if status_value is Dictionary else {}
	var total_recipes: int = int(summary.get("total_recipes", 0))
	var ica_recipes: int = int(summary.get("ica_recipes", 0))
	var safe_count: int = int(statuses.get("SAFE", 0))
	var modify_count: int = int(statuses.get("SAFE_WITH_MODIFICATION", 0))
	var avoid_count: int = int(statuses.get("AVOID", 0))
	var review_count: int = int(statuses.get("REVIEW_REQUIRED", 0))
	var dictionary_count: int = int(summary.get("ingredient_dictionary_count", 0))
	var exact_protein_count: int = int(summary.get("exact_protein_count", 0))

	safe_value.text = _format_count(safe_count)
	modify_value.text = _format_count(modify_count)
	avoid_value.text = _format_count(avoid_count)
	review_value.text = _format_count(review_count)
	coverage_label.text = "安全初筛  %s / %s" % [_format_count(total_recipes), _format_count(total_recipes)]
	protein_label.text = "精确蛋白质值  %s 道" % _format_count(exact_protein_count)
	dictionary_label.text = "三语食材词典  %s 条" % _format_count(dictionary_count)
	coverage_bar.value = 100.0 if total_recipes > 0 else 0.0
	protein_bar.value = 100.0 * float(exact_protein_count) / maxf(float(total_recipes), 1.0)
	dictionary_bar.value = minf(100.0, 100.0 * float(dictionary_count) / 250.0)
	coverage_bar.tooltip_text = "%s / %s 道已分类" % [_format_count(total_recipes), _format_count(total_recipes)]
	protein_bar.tooltip_text = "%s 道含精确蛋白质数据" % _format_count(exact_protein_count)
	dictionary_bar.tooltip_text = "%s 个标准化食材词条" % _format_count(dictionary_count)

	var featured_value: Variant = summary.get("featured_recipe", null)
	if featured_value is Dictionary:
		_apply_featured_recipe(featured_value)
	else:
		featured_title.text = "今日推荐正在准备中"
		featured_meta.text = "%s 道 ICA 配方已进入本地知识库" % _format_count(ica_recipes)
		hero_status.text = "✓ 数据可用 · 推荐卡片待生成"
		open_recipe.disabled = true


func _apply_featured_recipe(recipe: Dictionary) -> void:
	featured_url = str(recipe.get("canonical_url", ""))
	featured_title.text = str(recipe.get("title_sv", "今日推荐"))
	featured_meta.text = "%d 分钟 · 蛋白 %.0f · 铁 %.0f · 纤维 %.0f · 综合 %.1f" % [
		int(recipe.get("total_minutes", 0)),
		float(recipe.get("protein_score", 0.0)),
		float(recipe.get("iron_score", 0.0)),
		float(recipe.get("fiber_score", 0.0)),
		float(recipe.get("overall_score", 0.0)),
	]
	hero_status.text = "✓ 自动初筛：可食用 · %s 置信度" % str(recipe.get("safety_confidence", "LOW"))
	open_recipe.disabled = featured_url.is_empty()


func _show_screen(name: String) -> void:
	current_screen = name
	_update_navigation_state(name)
	var is_home: bool = name == "今日概览"
	hero.visible = is_home
	stats.visible = is_home
	lower.visible = is_home
	module_page.visible = not is_home

	if is_home:
		screen_title.text = "今天也要好好吃饭"
		var total: int = int(summary_data.get("total_recipes", 0))
		header_subtitle.text = "本地知识库 · %s 道配方已完成孕期安全初筛" % _format_count(total)
		return

	screen_title.text = name
	_configure_module(name)
	header_subtitle.text = module_description.text


func _update_navigation_state(name: String) -> void:
	for index: int in range(navigation_buttons.size()):
		var button: Button = navigation_buttons[index]
		var is_active: bool = SCREEN_NAMES[index] == name
		button.add_theme_stylebox_override("normal", nav_active_style if is_active else nav_normal_style)
		button.add_theme_stylebox_override("hover", nav_active_style if is_active else nav_hover_style)
		button.add_theme_stylebox_override("pressed", nav_active_style if is_active else nav_hover_style)
		var color: Color = Color("16392d") if is_active else Color("d1e3d9")
		button.add_theme_color_override("font_color", color)
		button.add_theme_color_override("font_hover_color", color if is_active else Color.WHITE)
		button.add_theme_color_override("font_pressed_color", color if is_active else Color.WHITE)


func _configure_module(name: String) -> void:
	module_rows.clear()
	module_input.text = ""
	match name:
		"食谱浏览":
			_configure_recipes()
		"每周计划":
			_configure_planner()
		"购物清单":
			_configure_shopping()
		"食材词典":
			_configure_dictionary()
		"审核队列":
			_configure_review()
		_:
			_configure_recipes()
	_render_rows()


func _configure_recipes() -> void:
	_set_module_header(
		"ICA RECIPE LIBRARY", "安全食谱浏览",
		"浏览当前评分最高、耗时不超过 45 分钟的孕期友好食谱。",
		true, "在当前精选中搜索", "筛选",
	)
	_set_metrics(
		[_format_count(int(summary_data.get("ica_recipes", 0))), _format_count(_status_count("SAFE")), "6"],
		["ICA 食谱", "直接通过初筛", "当前精选"],
	)
	var preview: Array = _summary_array("recipe_preview")
	for item_value: Variant in preview:
		if item_value is Dictionary:
			var item: Dictionary = item_value
			module_rows.append({
				"title": str(item.get("title_sv", "未命名食谱")),
				"meta": "%d 分钟 · 综合 %.1f · 蛋白 %.0f" % [
					int(item.get("total_minutes", 0)),
					float(item.get("overall_score", 0.0)),
					float(item.get("protein_score", 0.0)),
				],
				"badge": _status_label(str(item.get("pregnancy_status", ""))),
			})
	module_default_footer = "当前展示本地导出的 6 道高分候选；完整搜索仍通过查询系统执行。"
	module_footer.text = module_default_footer


func _configure_planner() -> void:
	_set_module_header(
		"WEEKLY PLANNER", "一周晚餐草稿",
		"把高分候选分配到工作日，生成后可继续整理购物清单。",
		false, "", "生成草稿",
	)
	var preview: Array = _summary_array("recipe_preview")
	_set_metrics(["7", "0", str(preview.size())], ["待规划餐次", "已保存计划", "候选食谱"])
	var weekdays: Array[String] = ["周一", "周二", "周三", "周四"]
	for index: int in range(mini(4, preview.size())):
		var item_value: Variant = preview[index]
		if item_value is Dictionary:
			var item: Dictionary = item_value
			module_rows.append({
				"title": "%s晚餐 · %s" % [weekdays[index], str(item.get("title_sv", "待安排"))],
				"meta": "%d 分钟 · 综合 %.1f" % [
					int(item.get("total_minutes", 0)), float(item.get("overall_score", 0.0))
				],
				"badge": "候选",
			})
	module_default_footer = "当前周计划尚未写入；点击“生成草稿”先在界面中预览。"
	module_footer.text = module_default_footer


func _configure_shopping() -> void:
	_set_module_header(
		"SHOPPING LIST", "按区域整理采购",
		"购物项目会根据周计划按超市区域合并，避免重复购买。",
		false, "", "从计划生成",
	)
	_set_metrics(["0", "0", "0"], ["待购买", "已勾选", "已归类区域"])
	module_rows = [
		{"title": "蔬菜与水果", "meta": "生成周计划后自动合并用量", "badge": "等待计划"},
		{"title": "鱼、肉与蛋白质", "meta": "自动标记需要彻底加热的食材", "badge": "等待计划"},
		{"title": "主食、谷物与罐头", "meta": "按常见包装规格整理", "badge": "等待计划"},
		{"title": "乳品与其他", "meta": "保留无乳糖替代提示", "badge": "等待计划"},
	]
	module_default_footer = "尚无已保存的周计划，因此没有生成购物项目。"
	module_footer.text = module_default_footer


func _configure_dictionary() -> void:
	_set_module_header(
		"INGREDIENT DICTIONARY", "中英瑞食材词典",
		"核对瑞典超市标签、中文名称、储存方式与孕期备注。",
		true, "搜索中文 / English / svenska", "筛选",
	)
	var preview: Array = _summary_array("dictionary_preview")
	_set_metrics(
		[_format_count(int(summary_data.get("ingredient_dictionary_count", 0))), "3", str(preview.size())],
		["标准食材", "语言字段", "当前预览"],
	)
	for item_value: Variant in preview:
		if item_value is Dictionary:
			var item: Dictionary = item_value
			module_rows.append({
				"title": str(item.get("chinese_simplified", "未命名食材")),
				"meta": "%s · %s · %s" % [
					str(item.get("english", "—")), str(item.get("swedish", "—")),
					_status_storage(str(item.get("storage_type", ""))),
				],
				"badge": _category_label(str(item.get("category", ""))),
			})
	module_default_footer = "当前显示词典预览；导出文件中包含全部 113 个标准食材词条。"
	module_footer.text = module_default_footer


func _configure_review() -> void:
	_set_module_header(
		"REVIEW QUEUE", "需要人工确认的条目",
		"集中处理资料不完整、来源不清楚或需要重新核对的家庭菜谱。",
		true, "按标题筛选待复核条目", "筛选",
	)
	var preview: Array = _summary_array("review_preview")
	_set_metrics(
		[_format_count(_status_count("REVIEW_REQUIRED")), str(preview.size()), "LOW"],
		["待复核", "当前预览", "默认置信度"],
	)
	for item_value: Variant in preview:
		if item_value is Dictionary:
			var item: Dictionary = item_value
			var chinese_title: String = str(item.get("title_zh", ""))
			var title: String = chinese_title if not chinese_title.is_empty() else str(item.get("title_sv", "未命名条目"))
			module_rows.append({
				"title": title,
				"meta": "%s · %s · %s" % [
					str(item.get("source", "未知来源")),
					str(item.get("source_recipe_id", "无编号")),
					str(item.get("reconstruction_status", "待核对")),
				],
				"badge": "待人工复核",
			})
	module_default_footer = "自动规则不会替代人工医学审核；处理前请检查原始来源和最新官方建议。"
	module_footer.text = module_default_footer


func _set_module_header(
	eyebrow: String,
	title: String,
	description: String,
	show_input: bool,
	placeholder: String,
	action_text: String,
) -> void:
	module_eyebrow.text = eyebrow
	module_title.text = title
	module_description.text = description
	module_input.visible = show_input
	module_input.placeholder_text = placeholder
	module_action.text = action_text


func _set_metrics(values: Array[String], labels: Array[String]) -> void:
	metric_1_value.text = values[0]
	metric_2_value.text = values[1]
	metric_3_value.text = values[2]
	metric_1_label.text = labels[0]
	metric_2_label.text = labels[1]
	metric_3_label.text = labels[2]


func _render_rows(query: String = "") -> void:
	for panel: PanelContainer in row_panels:
		panel.visible = false
	var normalized_query: String = query.strip_edges().to_lower()
	var shown: int = 0
	for row: Dictionary in module_rows:
		var haystack: String = "%s %s %s" % [
			str(row.get("title", "")), str(row.get("meta", "")), str(row.get("badge", ""))
		]
		if not normalized_query.is_empty() and not haystack.to_lower().contains(normalized_query):
			continue
		if shown >= row_panels.size():
			break
		row_panels[shown].visible = true
		row_titles[shown].text = str(row.get("title", ""))
		row_metas[shown].text = str(row.get("meta", ""))
		row_badges[shown].text = str(row.get("badge", ""))
		shown += 1
	module_result_count.text = "显示 %d 条" % shown
	if shown == 0:
		module_footer.text = "当前预览里没有匹配“%s”的条目。" % query
	elif normalized_query.is_empty():
		module_footer.text = module_default_footer
	else:
		module_footer.text = "已在当前预览中筛选“%s”。" % query


func _module_action() -> void:
	match current_screen:
		"食谱浏览", "食材词典", "审核队列":
			_render_rows(module_input.text)
		"每周计划":
			for index: int in range(module_rows.size()):
				var row: Dictionary = module_rows[index]
				row["badge"] = "已加入草稿"
				module_rows[index] = row
			_render_rows()
			module_footer.text = "本周草稿已在当前界面生成；持久化保存功能尚未接入。"
		"购物清单":
			module_footer.text = "没有可用的已保存周计划，请先到“每周计划”生成并保存菜单。"


func _module_search_submitted(_new_text: String) -> void:
	_module_action()


func _open_featured_recipe() -> void:
	if not featured_url.is_empty():
		OS.shell_open(featured_url)


func _apply_quick_filter(filter_name: String) -> void:
	_show_screen("食谱浏览")
	module_input.text = filter_name
	module_footer.text = "已带入快捷条件“%s”；当前精选仍可继续按标题搜索。" % filter_name


func _summary_array(key: String) -> Array:
	var value: Variant = summary_data.get(key, [])
	return value if value is Array else []


func _status_count(key: String) -> int:
	var value: Variant = summary_data.get("status_counts", {})
	if value is Dictionary:
		return int(value.get(key, 0))
	return 0


func _status_label(status: String) -> String:
	if status == "SAFE":
		return "初筛通过"
	if status == "SAFE_WITH_MODIFICATION":
		return "调整后可用"
	return status


func _category_label(category: String) -> String:
	var labels: Dictionary = {
		"VEGETABLES": "蔬菜", "FRUIT": "水果", "NUTS_SEEDS": "坚果种子",
		"MEAT": "肉类", "SEAFOOD": "水产", "DAIRY": "乳品",
		"GRAINS": "谷物", "LEGUMES": "豆类",
	}
	return str(labels.get(category, category.capitalize()))


func _status_storage(storage: String) -> String:
	var labels: Dictionary = {
		"PANTRY": "常温储存",
		"REFRIGERATED": "冷藏",
		"FROZEN": "冷冻",
		"COOL_DRY_OR_REFRIGERATED": "阴凉处或冷藏",
	}
	return str(labels.get(storage, "按包装说明储存"))


func _format_count(value: int) -> String:
	var digits: String = str(value)
	var formatted: String = ""
	for index: int in range(digits.length()):
		if index > 0 and (digits.length() - index) % 3 == 0:
			formatted += ","
		formatted += digits[index]
	return formatted


func _format_today() -> String:
	var today: Dictionary = Time.get_date_dict_from_system()
	var weekdays: Array[String] = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
	var weekday_index: int = int(today.get("weekday", 0))
	return "%d年%d月%d日 · %s" % [
		int(today.get("year", 0)), int(today.get("month", 0)),
		int(today.get("day", 0)), weekdays[weekday_index],
	]
