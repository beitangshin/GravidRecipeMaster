class_name RecipeDetailPage
extends PanelContainer

signal back_requested
signal add_requested(recipe_id: int)

@onready var title_label: Label = %DetailTitle
@onready var subtitle_label: Label = %DetailSubtitle
@onready var status_label: Label = %DetailStatus
@onready var content: RichTextLabel = %DetailContent
@onready var add_button: Button = %DetailAdd
@onready var source_button: Button = %DetailSource
@onready var fav_button: Button = %DetailFav

var repository: SqliteRepository = SqliteRepository.new()
var planner_store: PlannerRepository
var renderer: MarkdownRenderer = MarkdownRenderer.new()
var recipe_id: int = 0
var source_url: String = ""


func configure(store: PlannerRepository) -> void:
	planner_store = store


func show_recipe(next_recipe_id: int) -> void:
	recipe_id = next_recipe_id
	var result: Dictionary = repository.recipe_details(recipe_id)
	if not bool(result.get("ok", false)):
		title_label.text = "菜谱暂时无法读取"
		subtitle_label.text = str(result.get("error", repository.last_error()))
		status_label.text = "读取失败"
		content.text = ""
		add_button.disabled = true
		source_button.disabled = true
		fav_button.disabled = true
		return
	var recipe: Dictionary = result.get("recipe", {})
	source_url = str(recipe.get("canonical_url", ""))
	title_label.text = _title(recipe)
	var servings_text: String = "%.0f 人份" % _number(recipe.get("servings", null), 0.0) if _number(recipe.get("servings", null), 0.0) > 0.0 else "份量待补齐"
	var minutes_text: String = "%d 分钟" % int(_number(recipe.get("total_minutes", null), 0.0)) if _number(recipe.get("total_minutes", null), 0.0) > 0.0 else "时间未知"
	subtitle_label.text = "%s · %s · %s" % [str(recipe.get("source", "")), servings_text, minutes_text]
	status_label.text = _status_text(str(recipe.get("pregnancy_status", "")), str(recipe.get("safety_confidence", "LOW")))
	content.text = _render_detail(result)
	add_button.disabled = false
	source_button.disabled = source_url.is_empty()
	fav_button.disabled = false
	_refresh_favorite_button()


func _refresh_favorite_button() -> void:
	var is_favorite: bool = planner_store != null and planner_store.is_favorite(recipe_id)
	fav_button.text = "★ 已收藏" if is_favorite else "☆ 收藏"


func _toggle_favorite() -> void:
	if recipe_id <= 0 or planner_store == null:
		return
	planner_store.toggle_favorite(recipe_id)
	_refresh_favorite_button()


func _render_detail(result: Dictionary) -> String:
	var recipe: Dictionary = result.get("recipe", {})
	var ingredients_value: Variant = result.get("ingredients", [])
	var ingredients: Array = ingredients_value if ingredients_value is Array else []
	var steps_value: Variant = result.get("steps", [])
	var steps: Array = steps_value if steps_value is Array else []
	var sections: PackedStringArray = []
	var description: String = _clean(recipe.get("description", null))
	if not description.is_empty():
		sections.append("[font_size=14]%s[/font_size]" % renderer.plain_text(description))
	var modifications: Array = recipe.get("required_modifications", [])
	if not modifications.is_empty():
		sections.append("[bgcolor=#fff0e8][color=#9b4632][b]孕期调整[/b]\n%s[/color][/bgcolor]" % _bullet_lines(modifications))
	sections.append("[font_size=18][b]配料[/b][/font_size]\n" + _ingredient_lines(ingredients))
	if steps.is_empty():
		sections.append("[font_size=18][b]做法[/b][/font_size]\n[color=#9b4632]这道菜的原站步骤仍在断点抓取队列中；完成前不会伪造步骤。[/color]")
	else:
		sections.append("[font_size=18][b]做法[/b][/font_size]\n" + _step_lines(steps))
	var reasons: Array = recipe.get("pregnancy_reasons", [])
	if not reasons.is_empty():
		sections.append("[font_size=16][b]安全依据[/b][/font_size]\n%s" % _bullet_lines(reasons))
	sections.append("[font_size=16][b]评分[/b][/font_size]\n综合 %.1f · 蛋白 %.0f · 铁 %.0f · 纤维 %.0f" % [
		_number(recipe.get("overall_score", null), 0.0),
		_number(recipe.get("protein_score", null), 0.0),
		_number(recipe.get("iron_score", null), 0.0),
		_number(recipe.get("fiber_score", null), 0.0),
	])
	return "\n\n".join(sections)


func _ingredient_lines(ingredients: Array) -> String:
	var lines: PackedStringArray = []
	for ingredient_value: Variant in ingredients:
		if ingredient_value is not Dictionary:
			continue
		var ingredient: Dictionary = ingredient_value
		var section: String = _clean(ingredient.get("preparation_note", null))
		var prefix: String = "[color=#9a6a38][b]%s[/b][/color]  " % renderer.plain_text(section) if not section.is_empty() else ""
		var original_text: String = str(ingredient.get("original_text", ""))
		if not section.is_empty() and original_text.begins_with("[" + section + "]"):
			original_text = original_text.trim_prefix("[" + section + "]").strip_edges()
		var original: String = renderer.plain_text(original_text)
		var swedish: String = _clean(ingredient.get("supermarket_label_sv", null))
		var suffix: String = "  [color=#6a7b71](%s)[/color]" % renderer.plain_text(swedish) if not swedish.is_empty() and not original.to_lower().contains(swedish.to_lower()) else ""
		lines.append("• %s%s%s" % [prefix, original, suffix])
	return "\n".join(lines)


func _step_lines(steps: Array) -> String:
	var lines: PackedStringArray = []
	for step_value: Variant in steps:
		if step_value is not Dictionary:
			continue
		var step: Dictionary = step_value
		lines.append("[b]%d.[/b] %s" % [int(step.get("position", lines.size() + 1)), renderer.plain_text(str(step.get("instruction", "")))])
	return "\n\n".join(lines)


func _bullet_lines(values: Array) -> String:
	var lines: PackedStringArray = []
	for value: Variant in values:
		lines.append("• " + renderer.plain_text(str(value)))
	return "\n".join(lines)


func _title(recipe: Dictionary) -> String:
	var chinese: String = _clean(recipe.get("title_zh", null))
	return chinese if not chinese.is_empty() else str(recipe.get("title_sv", "未命名食谱"))


func _status_text(status: String, confidence: String) -> String:
	if status == "SAFE":
		return "✓ 初筛通过 · %s 置信度" % confidence
	if status == "SAFE_WITH_MODIFICATION":
		return "⚠ 调整后可用 · %s 置信度" % confidence
	return "%s · %s 置信度" % [status, confidence]


func _clean(value: Variant) -> String:
	if value == null:
		return ""
	var text: String = str(value)
	return "" if text == "<null>" or text == "Null" else text.strip_edges()


func _number(value: Variant, fallback: float) -> float:
	var text: String = _clean(value)
	return text.to_float() if text.is_valid_float() else fallback


func _back() -> void:
	back_requested.emit()


func _add() -> void:
	if recipe_id > 0:
		add_requested.emit(recipe_id)


func _open_source() -> void:
	if source_url.begins_with("https://") or source_url.begins_with("http://"):
		OS.shell_open(source_url)
