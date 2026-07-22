extends Control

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

var database: DatabaseService = DatabaseService.new()
var featured_url: String = ""


func _ready() -> void:
	date_label.text = _format_today()
	var summary_value: Variant = database.load_json("app_summary.json")
	if summary_value is not Dictionary:
		header_subtitle.text = "数据摘要载入失败，请先运行 Python 导出命令。"
		open_recipe.disabled = true
		return

	var summary: Dictionary = summary_value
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

	header_subtitle.text = "本地知识库 · %s 道配方已完成孕期安全初筛" % _format_count(total_recipes)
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
		int(today.get("year", 0)),
		int(today.get("month", 0)),
		int(today.get("day", 0)),
		weekdays[weekday_index],
	]


func _show_screen(name: String) -> void:
	if name == "今日概览":
		screen_title.text = "今天也要好好吃饭"
		header_subtitle.text = "给今天的饮食决定一个清晰、安心的起点"
	else:
		screen_title.text = name
		header_subtitle.text = "%s模块已选中，数据界面正在接入" % name


func _open_featured_recipe() -> void:
	if not featured_url.is_empty():
		OS.shell_open(featured_url)


func _apply_quick_filter(filter_name: String) -> void:
	screen_title.text = "食谱浏览"
	header_subtitle.text = "快捷筛选：%s" % filter_name
