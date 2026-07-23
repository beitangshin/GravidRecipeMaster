extends Control

const SCREEN_NAMES: Array[String] = [
	"今日概览", "食谱浏览", "AI 助手", "每周计划", "购物清单", "食材词典", "审核队列"
]
const PAGE_SIZE: int = 4
const DAILY_FEATURED_COUNT: int = 8

@onready var screen_title: Label = %ScreenTitle
@onready var header_subtitle: Label = %HeaderSubtitle
@onready var date_label: Label = %Date
@onready var featured_eyebrow: Label = %Eyebrow
@onready var featured_title: Label = %FeaturedTitle
@onready var featured_meta: Label = %FeaturedMeta
@onready var hero_status: Label = %HeroStatus
@onready var open_recipe: Button = %OpenRecipe
@onready var previous_featured: Button = %PreviousFeatured
@onready var next_featured: Button = %NextFeatured
@onready var featured_position: Label = %FeaturedPosition
@onready var featured_timer: Timer = %FeaturedTimer
@onready var hero_image: TextureRect = %HeroImage
@onready var featured_image_request: HTTPRequest = %FeaturedImageRequest
@onready var featured_copy: VBoxContainer = $Shell/MainMargin/MainContent/HomeScroll/HomeContent/Hero/HeroPadding/HeroRow/HeroCopy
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
@onready var assistant_button: Button = %Assistant
@onready var planner_button: Button = %Planner
@onready var shopping_button: Button = %Shopping
@onready var dictionary_button: Button = %Dictionary
@onready var review_button: Button = %Review
@onready var home_scroll: Control = $Shell/MainMargin/MainContent/HomeScroll
@onready var hero: PanelContainer = %Hero
@onready var stats: GridContainer = %Stats
@onready var lower: VBoxContainer = %Lower

@onready var module_scroll: ScrollContainer = %ModuleScroll
@onready var assistant_scroll: ScrollContainer = %AssistantScroll
@onready var assistant_page: AssistantPage = $Shell/MainMargin/MainContent/AssistantScroll/AssistantPage
@onready var detail_scroll: ScrollContainer = %RecipeDetailScroll
@onready var detail_page: RecipeDetailPage = $Shell/MainMargin/MainContent/RecipeDetailScroll/RecipeDetail
@onready var planner_scroll: ScrollContainer = %WeeklyPlannerScroll
@onready var planner_page: WeeklyPlannerPage = $Shell/MainMargin/MainContent/WeeklyPlannerScroll/WeeklyPlanner
@onready var shopping_scroll: ScrollContainer = %ShoppingListScroll
@onready var shopping_page: ShoppingListPage = $Shell/MainMargin/MainContent/ShoppingListScroll/ShoppingList
@onready var help_scroll: ScrollContainer = %HelpScroll
@onready var help_page: HelpPage = $Shell/MainMargin/MainContent/HelpScroll/HelpPage
@onready var meal_slot_dialog: MealSlotDialog = $MealSlotDialog
@onready var add_to_plan_dialog: AddToPlanDialog = $AddToPlanDialog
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
@onready var pagination: HBoxContainer = %Pagination
@onready var previous_page: Button = %PreviousPage
@onready var next_page: Button = %NextPage
@onready var page_label: Label = %PageLabel
@onready var module_footer: Label = %ModuleFooter
@onready var module_fav_toggle: Button = %ModuleFavToggle
@onready var module_history_row: HFlowContainer = %ModuleHistoryRow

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
@onready var row_1_add: Button = %Row1Add
@onready var row_2_add: Button = %Row2Add
@onready var row_3_add: Button = %Row3Add
@onready var row_4_add: Button = %Row4Add
@onready var row_1_fav: Button = %Row1Fav
@onready var row_2_fav: Button = %Row2Fav
@onready var row_3_fav: Button = %Row3Fav
@onready var row_4_fav: Button = %Row4Fav

var export_database: DatabaseService = DatabaseService.new()
var repository: SqliteRepository = SqliteRepository.new()
var planner_store: PlannerRepository
var featured_url: String = ""
var featured_recipe_id: int = 0
var featured_recipes: Array[Dictionary] = []
var featured_index: int = 0
var featured_tween: Tween
var default_hero_texture: Texture2D
var requested_featured_image_id: int = 0
var featured_image_cache: Dictionary = {}
var summary_data: Dictionary = {}
var current_screen: String = "今日概览"
var current_page: int = 0
var current_page_count: int = 1
var current_total: int = 0
var current_rows: Array[Dictionary] = []
var navigation_buttons: Array[Button] = []
var row_panels: Array[PanelContainer] = []
var row_titles: Array[Label] = []
var row_metas: Array[Label] = []
var row_badges: Array[Label] = []
var row_add_buttons: Array[Button] = []
var row_fav_buttons: Array[Button] = []
var showing_favorites: bool = false
var detail_return_screen: String = "食谱浏览"
var help_return_screen: String = "今日概览"
var nav_active_style: StyleBox
var nav_normal_style: StyleBox
var nav_hover_style: StyleBox


func _ready() -> void:
	navigation_buttons = [
		home_button, recipes_button, assistant_button, planner_button,
		shopping_button, dictionary_button, review_button,
	]
	row_panels = [row_1, row_2, row_3, row_4]
	row_titles = [row_1_title, row_2_title, row_3_title, row_4_title]
	row_metas = [row_1_meta, row_2_meta, row_3_meta, row_4_meta]
	row_badges = [row_1_badge, row_2_badge, row_3_badge, row_4_badge]
	row_add_buttons = [row_1_add, row_2_add, row_3_add, row_4_add]
	row_fav_buttons = [row_1_fav, row_2_fav, row_3_fav, row_4_fav]
	planner_store = PlannerRepository.new()
	planner_page.configure(planner_store)
	shopping_page.configure(planner_store)
	meal_slot_dialog.configure(planner_store, repository)
	add_to_plan_dialog.configure(planner_store, repository)
	assistant_page.configure(planner_store)
	detail_page.configure(planner_store)
	assistant_page.recipe_requested.connect(_show_recipe_detail)
	assistant_page.recipe_add_requested.connect(_open_add_dialog)
	detail_page.back_requested.connect(_back_from_detail)
	detail_page.add_requested.connect(_open_add_dialog)
	planner_page.slot_edit_requested.connect(_open_slot_editor)
	planner_page.shopping_requested.connect(_generate_and_show_shopping)
	shopping_page.planner_requested.connect(_show_planner_week)
	meal_slot_dialog.meal_changed.connect(_planner_changed)
	meal_slot_dialog.recipe_preview_requested.connect(_show_recipe_detail)
	add_to_plan_dialog.recipe_added.connect(_recipe_added_to_plan)
	nav_active_style = home_button.get_theme_stylebox("normal")
	nav_normal_style = recipes_button.get_theme_stylebox("normal")
	nav_hover_style = recipes_button.get_theme_stylebox("hover")
	date_label.text = _format_today()
	default_hero_texture = hero_image.texture

	var summary_value: Variant = export_database.load_json("app_summary.json")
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

	_load_daily_featured(summary, ica_recipes)


func _load_daily_featured(summary: Dictionary, ica_recipes: int) -> void:
	featured_recipes.clear()
	var result: Dictionary = repository.daily_featured_recipes(_today_seed(), DAILY_FEATURED_COUNT)
	var items_value: Variant = result.get("items", [])
	if bool(result.get("ok", false)) and items_value is Array:
		for item_value: Variant in items_value:
			if item_value is Dictionary:
				featured_recipes.append(item_value)
	if featured_recipes.is_empty():
		var fallback: Variant = summary.get("featured_recipe", null)
		if fallback is Dictionary:
			featured_recipes.append(fallback)
	if featured_recipes.is_empty():
		featured_title.text = "今日推荐正在准备中"
		featured_meta.text = "%s 道 ICA 配方已进入本地知识库" % _format_count(ica_recipes)
		hero_status.text = "✓ 数据可用 · 推荐卡片待生成"
		featured_position.text = "0 / 0"
		open_recipe.disabled = true
		previous_featured.disabled = true
		next_featured.disabled = true
		return
	featured_index = 0
	previous_featured.disabled = featured_recipes.size() <= 1
	next_featured.disabled = featured_recipes.size() <= 1
	_show_featured(0, false)


func _show_featured(index: int, animate: bool = true) -> void:
	if featured_recipes.is_empty():
		return
	featured_index = posmod(index, featured_recipes.size())
	_apply_featured_recipe(featured_recipes[featured_index])
	featured_position.text = "%d / %d" % [featured_index + 1, featured_recipes.size()]
	if animate:
		if featured_tween != null and featured_tween.is_valid():
			featured_tween.kill()
		featured_copy.modulate.a = 0.35
		featured_tween = create_tween()
		featured_tween.tween_property(featured_copy, "modulate:a", 1.0, 0.28)


func _previous_featured() -> void:
	_show_featured(featured_index - 1)
	featured_timer.start()


func _next_featured() -> void:
	_show_featured(featured_index + 1)
	featured_timer.start()


func _apply_featured_recipe(recipe: Dictionary) -> void:
	featured_recipe_id = int(recipe.get("id", 0))
	featured_url = str(recipe.get("canonical_url", ""))
	featured_title.text = str(recipe.get("title_sv", "今日推荐"))
	featured_eyebrow.text = "今日随机精选 · %d 分钟" % int(recipe.get("total_minutes", 0))
	featured_meta.text = "%d 分钟 · 蛋白 %.0f · 铁 %.0f · 纤维 %.0f · 综合 %.1f" % [
		int(recipe.get("total_minutes", 0)), float(recipe.get("protein_score", 0.0)),
		float(recipe.get("iron_score", 0.0)), float(recipe.get("fiber_score", 0.0)),
		float(recipe.get("overall_score", 0.0)),
	]
	hero_status.text = "✓ 自动初筛：可食用 · %s 置信度" % str(recipe.get("safety_confidence", "LOW"))
	open_recipe.disabled = featured_recipe_id <= 0 and featured_url.is_empty()
	_load_featured_image(recipe)


func _load_featured_image(recipe: Dictionary) -> void:
	requested_featured_image_id = int(recipe.get("id", 0))
	if featured_image_cache.has(requested_featured_image_id):
		hero_image.texture = featured_image_cache[requested_featured_image_id]
		return
	hero_image.texture = default_hero_texture
	if DisplayServer.get_name() == "headless":
		return
	var image_url: String = str(recipe.get("image_url", "")).strip_edges()
	if not image_url.begins_with("https://"):
		return
	if featured_image_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		featured_image_request.cancel_request()
	var error: Error = featured_image_request.request(image_url)
	if error != OK:
		hero_image.texture = default_hero_texture


func _featured_image_completed(
	result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray
) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or body.is_empty():
		return
	var image: Image = Image.new()
	var loaded: Error = image.load_jpg_from_buffer(body)
	if loaded != OK:
		loaded = image.load_png_from_buffer(body)
	if loaded != OK:
		loaded = image.load_webp_from_buffer(body)
	if loaded != OK or image.is_empty() or requested_featured_image_id <= 0:
		return
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	featured_image_cache[requested_featured_image_id] = texture
	hero_image.texture = texture


func _show_screen(name: String) -> void:
	current_screen = name
	_update_navigation_state(name)
	var is_home: bool = name == "今日概览"
	var is_assistant: bool = name == "AI 助手"
	var is_planner: bool = name == "每周计划"
	var is_shopping: bool = name == "购物清单"
	featured_timer.paused = not is_home
	home_scroll.visible = is_home
	hero.visible = is_home
	stats.visible = is_home
	lower.visible = is_home
	assistant_scroll.visible = is_assistant
	detail_scroll.visible = false
	help_scroll.visible = false
	planner_scroll.visible = is_planner
	shopping_scroll.visible = is_shopping
	module_scroll.visible = not is_home and not is_assistant and not is_planner and not is_shopping
	if is_home:
		screen_title.text = "今天也要好好吃饭"
		var total: int = int(summary_data.get("total_recipes", 0))
		header_subtitle.text = "本地知识库 · %s 道配方已完成孕期安全初筛" % _format_count(total)
		return
	if is_assistant:
		screen_title.text = "AI 菜谱助手"
		header_subtitle.text = "DeepSeek 多轮调用受控 SQLite 工具；对话和长期偏好仅在手动新建会话时清除"
		assistant_page.call_deferred("focus_input")
		return
	if is_planner:
		screen_title.text = "我的周食谱"
		header_subtitle.text = "七天三餐都可点击搜索、替换或移除；搜索结果和 AI 推荐也能直接加入"
		planner_page.refresh()
		return
	if is_shopping:
		screen_title.text = "采购清单"
		header_subtitle.text = "从当前周食谱的真实配料汇总，可勾选并随时一键重新生成"
		shopping_page.show_week(planner_page.week_start)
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
	module_input.text = ""
	showing_favorites = false
	module_fav_toggle.visible = name == "食谱浏览"
	module_fav_toggle.set_pressed_no_signal(false)
	module_history_row.visible = false
	match name:
		"食谱浏览":
			_configure_recipes()
		"食材词典":
			_configure_dictionary()
		"审核队列":
			_configure_review()


func _configure_recipes() -> void:
	_set_module_header(
		"SMART SQLITE SEARCH", "智能食谱搜索",
		"可组合菜名、任意食材、中英瑞别名、营养目标、耗时、忌口和烹饪类型；结果来自 23,426 道真实菜谱。",
		true, "例如：30分钟内、高纤维、无乳糖、不要洋葱的鸡肉", "搜索", true,
	)
	_set_metrics(
		[_format_count(int(summary_data.get("ica_recipes", 0))), _format_count(_status_count("SAFE")), "—"],
		["ICA 食谱", "直接通过初筛", "查询结果"],
	)
	_refresh_search_history_chips()
	_run_current_query(0)


func _configure_dictionary() -> void:
	_set_module_header(
		"SQLITE INGREDIENT SEARCH", "中英瑞食材词典",
		"直接查询食材表、别名表、超市标签和孕期备注。",
		true, "搜索中文 / English / svenska", "查询", true,
	)
	_set_metrics(
		[_format_count(int(summary_data.get("ingredient_dictionary_count", 0))), "3", "—"],
		["标准食材", "语言字段", "查询结果"],
	)
	_run_current_query(0)


func _configure_review() -> void:
	_set_module_header(
		"SQLITE REVIEW QUEUE", "未解决审核队列",
		"直接读取 review_queue 表中的真实未解决条目和原因。",
		true, "按标题或审核原因查询", "查询", true,
	)
	_set_metrics(["27", "OPEN", "—"], ["数据库条目", "队列状态", "查询结果"])
	_run_current_query(0)


func _toggle_favorites_view(pressed: bool) -> void:
	showing_favorites = pressed
	module_fav_toggle.text = "★ 我的收藏" if pressed else "☆ 我的收藏"
	module_input.editable = not pressed
	module_action.disabled = pressed
	_run_current_query(0)


func _refresh_search_history_chips() -> void:
	for child: Node in module_history_row.get_children():
		child.queue_free()
	if planner_store == null:
		module_history_row.visible = false
		return
	var queries: Array[String] = planner_store.recent_searches(8)
	module_history_row.visible = not queries.is_empty()
	for query: String in queries:
		var chip: Button = Button.new()
		chip.text = "🕘 " + query
		chip.pressed.connect(_apply_history_chip.bind(query))
		module_history_row.add_child(chip)


func _apply_history_chip(query: String) -> void:
	if showing_favorites:
		showing_favorites = false
		module_fav_toggle.set_pressed_no_signal(false)
		module_fav_toggle.text = "☆ 我的收藏"
		module_input.editable = true
		module_action.disabled = false
	module_input.text = query
	_run_current_query(0)


func _set_module_header(
	eyebrow: String,
	title: String,
	description: String,
	show_input: bool,
	placeholder: String,
	action_text: String,
	action_enabled: bool,
) -> void:
	module_eyebrow.text = eyebrow
	module_title.text = title
	module_description.text = description
	module_input.visible = show_input
	module_input.placeholder_text = placeholder
	module_action.text = action_text
	module_action.disabled = not action_enabled


func _set_metrics(values: Array[String], labels: Array[String]) -> void:
	metric_1_value.text = values[0]
	metric_2_value.text = values[1]
	metric_3_value.text = values[2]
	metric_1_label.text = labels[0]
	metric_2_label.text = labels[1]
	metric_3_label.text = labels[2]


func _run_current_query(page: int) -> void:
	var result: Dictionary = {}
	match current_screen:
		"食谱浏览":
			if showing_favorites:
				result = planner_store.list_favorites(page, PAGE_SIZE)
			else:
				var query: String = module_input.text.strip_edges()
				if not query.is_empty():
					planner_store.record_search(query)
					_refresh_search_history_chips()
				result = repository.search_recipes(module_input.text, page, PAGE_SIZE)
		"食材词典":
			result = repository.search_dictionary(module_input.text, page, PAGE_SIZE)
		"审核队列":
			result = repository.search_review_queue(module_input.text, page, PAGE_SIZE)
		_:
			return
	_apply_query_result(result)


func _apply_query_result(result: Dictionary) -> void:
	var ok: bool = bool(result.get("ok", false))
	var rows_value: Variant = result.get("items", [])
	var rows: Array = rows_value if rows_value is Array else []
	current_rows.clear()
	for row_value: Variant in rows:
		if row_value is Dictionary:
			current_rows.append(row_value)
	current_total = int(result.get("total", 0))
	current_page = int(result.get("page", 0))
	current_page_count = int(result.get("page_count", 1))
	metric_3_value.text = _format_count(current_total)
	module_result_count.text = "共 %s 条" % _format_count(current_total)
	_render_database_rows()
	_update_pagination()
	if not ok:
		module_footer.text = "数据库查询失败：%s" % str(result.get("summary", repository.last_error()))
	elif current_total == 0:
		module_footer.text = "数据库中没有匹配“%s”的条目。" % module_input.text
	else:
		var click_hint: String = " · 点击查看本地完整配料和做法" if current_screen == "食谱浏览" else ""
		module_footer.text = "SQLite 实时查询 · %s · 第 %d/%d 页%s" % [
			str(result.get("summary", "")), current_page + 1, current_page_count, click_hint,
		]


func _render_database_rows() -> void:
	for panel: PanelContainer in row_panels:
		panel.visible = false
	for add_button: Button in row_add_buttons:
		add_button.visible = false
	for fav_button: Button in row_fav_buttons:
		fav_button.visible = false
	for index: int in range(mini(current_rows.size(), row_panels.size())):
		var row: Dictionary = current_rows[index]
		var presentation: Dictionary = _row_presentation(row)
		row_panels[index].visible = true
		row_titles[index].text = str(presentation.get("title", ""))
		row_metas[index].text = str(presentation.get("meta", ""))
		row_badges[index].text = str(presentation.get("badge", ""))
		row_add_buttons[index].visible = current_screen == "食谱浏览"
		row_fav_buttons[index].visible = current_screen == "食谱浏览"
		if current_screen == "食谱浏览":
			var recipe_id: int = int(row.get("id", 0))
			var is_favorite: bool = planner_store != null and planner_store.is_favorite(recipe_id)
			row_fav_buttons[index].text = "★" if is_favorite else "☆"


func _row_presentation(row: Dictionary) -> Dictionary:
	if current_screen == "食谱浏览":
		var chinese_title: String = _nullable_text(row.get("title_zh", null))
		var swedish_title: String = _nullable_text(row.get("title_sv", null))
		var title: String = chinese_title if not chinese_title.is_empty() else swedish_title
		if title.is_empty():
			title = "未命名食谱"
		var minutes_value: Variant = row.get("total_minutes", null)
		var minutes: String = "%d 分钟" % int(minutes_value) if minutes_value != null else "时间未知"
		return {
			"title": title,
			"meta": "%s · %s · %s" % [
				str(row.get("source", "")), minutes, _recipe_score_summary(row),
			],
			"badge": _status_label(str(row.get("pregnancy_status", ""))) + "  ↗",
		}
	if current_screen == "食材词典":
		return {
			"title": str(row.get("chinese_simplified", "未命名食材")),
			"meta": "%s · %s · 超市标签：%s" % [
				str(row.get("english", "—")), str(row.get("swedish", "—")),
				str(row.get("supermarket_label_sv", "—")),
			],
			"badge": _category_label(str(row.get("category", ""))),
		}
	var review_title: String = _nullable_text(row.get("title_zh", null))
	if review_title.is_empty():
		review_title = _nullable_text(row.get("title_sv", null))
	if review_title.is_empty():
		review_title = "未命名条目"
	return {
		"title": review_title,
		"meta": "%s · 优先级 %d · %s" % [
			str(row.get("review_type", "REVIEW")), int(row.get("priority", 0)),
			str(row.get("reason", "")),
		],
		"badge": str(row.get("queue_status", "OPEN")),
	}


func _show_static_state(title: String, meta: String, badge: String) -> void:
	current_rows = [{"title": title, "meta": meta, "badge": badge}]
	current_total = 0
	current_page = 0
	current_page_count = 1
	for panel: PanelContainer in row_panels:
		panel.visible = false
	for add_button: Button in row_add_buttons:
		add_button.visible = false
	row_panels[0].visible = true
	row_titles[0].text = title
	row_metas[0].text = meta
	row_badges[0].text = badge
	module_result_count.text = "真实数据：0 条"
	pagination.visible = false
	module_footer.text = "此模块未完成；当前页面只报告数据库真实状态。"


func _update_pagination() -> void:
	pagination.visible = true
	page_label.text = "第 %d / %d 页" % [current_page + 1, current_page_count]
	previous_page.disabled = current_page <= 0
	next_page.disabled = current_page >= current_page_count - 1


func _module_action() -> void:
	_run_current_query(0)


func _module_search_submitted(_new_text: String) -> void:
	_run_current_query(0)


func _previous_page() -> void:
	if current_page > 0:
		_run_current_query(current_page - 1)


func _next_page() -> void:
	if current_page < current_page_count - 1:
		_run_current_query(current_page + 1)


func _row_gui_input(event: InputEvent, row_index: int) -> void:
	if event is not InputEventMouseButton:
		return
	var mouse_event: InputEventMouseButton = event
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	if row_index < 0 or row_index >= current_rows.size():
		return
	var row: Dictionary = current_rows[row_index]
	if current_screen == "食谱浏览":
		_show_recipe_detail(int(row.get("id", 0)))
		return
	var url: String = str(row.get("canonical_url", ""))
	if url.begins_with("https://") or url.begins_with("http://"):
		OS.shell_open(url)


func _row_add(row_index: int) -> void:
	if row_index < 0 or row_index >= current_rows.size():
		return
	_open_add_dialog(int(current_rows[row_index].get("id", 0)))


func _row_favorite(row_index: int) -> void:
	if row_index < 0 or row_index >= current_rows.size() or planner_store == null:
		return
	var recipe_id: int = int(current_rows[row_index].get("id", 0))
	if recipe_id <= 0:
		return
	planner_store.toggle_favorite(recipe_id)
	if showing_favorites:
		_run_current_query(current_page)
	else:
		var is_favorite: bool = planner_store.is_favorite(recipe_id)
		row_fav_buttons[row_index].text = "★" if is_favorite else "☆"


func _open_featured_recipe() -> void:
	if featured_recipe_id > 0:
		_show_recipe_detail(featured_recipe_id)
	elif not featured_url.is_empty():
		OS.shell_open(featured_url)


func _show_recipe_detail(recipe_id: int) -> void:
	if recipe_id <= 0:
		return
	detail_return_screen = current_screen
	featured_timer.paused = true
	home_scroll.visible = false
	hero.visible = false
	stats.visible = false
	lower.visible = false
	module_scroll.visible = false
	assistant_scroll.visible = false
	planner_scroll.visible = false
	shopping_scroll.visible = false
	help_scroll.visible = false
	detail_scroll.visible = true
	screen_title.text = "本地菜谱详情"
	header_subtitle.text = "配料、份量、完整做法和孕期调整均直接从本地 SQLite 读取"
	detail_page.show_recipe(recipe_id)


func _back_from_detail() -> void:
	_show_screen(detail_return_screen)


func _show_help() -> void:
	help_return_screen = current_screen
	featured_timer.paused = true
	home_scroll.visible = false
	hero.visible = false
	stats.visible = false
	lower.visible = false
	module_scroll.visible = false
	assistant_scroll.visible = false
	planner_scroll.visible = false
	shopping_scroll.visible = false
	detail_scroll.visible = false
	help_scroll.visible = true
	screen_title.text = "帮助与常见问题"
	header_subtitle.text = "怎么用这个 App，以及一些提示语是什么意思"


func _back_from_help() -> void:
	_show_screen(help_return_screen)


func _open_add_dialog(recipe_id: int) -> void:
	if recipe_id > 0:
		add_to_plan_dialog.open_recipe(recipe_id, planner_page.week_start)


func _open_slot_editor(week_start: String, meal_date: String, meal_slot: String) -> void:
	meal_slot_dialog.open_slot(week_start, meal_date, meal_slot)


func _planner_changed() -> void:
	planner_page.refresh()


func _recipe_added_to_plan(week_start: String) -> void:
	planner_page.show_week(week_start)
	module_footer.text = "已保存到我的周食谱；同一日期和餐次会明确替换原菜谱。"


func _generate_and_show_shopping(week_start: String) -> void:
	planner_store.generate_shopping_list(week_start)
	shopping_page.show_week(week_start)
	_show_screen("购物清单")


func _show_planner_week(week_start: String) -> void:
	planner_page.show_week(week_start)
	_show_screen("每周计划")


func _apply_quick_filter(filter_name: String) -> void:
	_show_screen("食谱浏览")
	module_input.text = filter_name
	_run_current_query(0)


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


func _recipe_score_summary(row: Dictionary) -> String:
	var query: String = module_input.text.to_lower()
	var parts: Array[String] = ["综合 %.1f" % float(row.get("overall_score", 0.0))]
	if _contains_query_term(query, ["高蛋白", "protein", "proteinrik"]):
		parts.append("蛋白 %.0f" % float(row.get("protein_score", 0.0)))
	if _contains_query_term(query, ["补铁", "高铁", "iron", "järn"]):
		parts.append("铁 %.0f" % float(row.get("iron_score", 0.0)))
	if _contains_query_term(query, ["高纤维", "便秘", "通便", "fiber", "fibre"]):
		parts.append("纤维 %.0f" % float(row.get("fiber_score", 0.0)))
	if _contains_query_term(query, ["补钙", "高钙", "calcium", "kalcium"]):
		parts.append("钙 %.0f" % float(row.get("calcium_score", 0.0)))
	if _contains_query_term(query, ["omega", "欧米伽", "奥米加"]):
		parts.append("Omega-3 %.0f" % float(row.get("omega3_score", 0.0)))
	if _contains_query_term(query, ["简单", "容易", "易做", "easy", "lättlagad"]):
		parts.append("易做 %.0f" % float(row.get("ease_score", 0.0)))
	if _contains_query_term(query, ["省钱", "便宜", "预算", "budget", "billig"]):
		parts.append("预算 %.0f" % float(row.get("budget_score", 0.0)))
	if _contains_query_term(query, ["低胀气", "少胀气", "bloating"]):
		parts.append("低胀气 %.0f" % float(row.get("low_bloating_score", 0.0)))
	if parts.size() == 1:
		parts.append("铁 %.0f" % float(row.get("iron_score", 0.0)))
		parts.append("纤维 %.0f" % float(row.get("fiber_score", 0.0)))
	return " · ".join(parts)


func _contains_query_term(query: String, terms: Array[String]) -> bool:
	for term: String in terms:
		if query.contains(term):
			return true
	return false


func _nullable_text(value: Variant) -> String:
	if value == null:
		return ""
	var text: String = str(value)
	return "" if text == "<null>" or text == "Null" else text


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


func _today_seed() -> int:
	var today: Dictionary = Time.get_date_dict_from_system()
	return (
		int(today.get("year", 1970)) * 10000
		+ int(today.get("month", 1)) * 100
		+ int(today.get("day", 1))
	)
