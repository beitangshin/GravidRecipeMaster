class_name AssistantPage
extends PanelContainer

signal recipe_requested(recipe_id: int)
signal recipe_add_requested(recipe_id: int)

@onready var status_label: Label = %AssistantStatus
@onready var transcript: RichTextLabel = %Transcript
@onready var input: LineEdit = %AssistantInput
@onready var send_button: Button = %AssistantSend
@onready var new_chat_button: Button = %NewConversation
@onready var clear_confirmation: ConfirmationDialog = %ClearConfirmation
@onready var activity_label: Label = %AssistantActivity

var agent: DeepSeekRecipeAgent
var markdown_renderer: MarkdownRenderer = MarkdownRenderer.new()
var recipe_repository: SqliteRepository = SqliteRepository.new()
var planner_store: PlannerRepository
var _sending: bool = false
var _transient_error: String = ""


func _ready() -> void:
	agent = DeepSeekRecipeAgent.new()
	add_child(agent)
	_render_history()
	_update_availability()


func configure(store: PlannerRepository) -> void:
	planner_store = store
	_render_history()


func focus_input() -> void:
	if not send_button.disabled:
		input.grab_focus()


func _send_message() -> void:
	if _sending:
		return
	var message: String = input.text.strip_edges()
	if message.is_empty():
		return
	_transient_error = ""
	input.text = ""
	_set_sending(true)
	activity_label.text = "DeepSeek 正在查询菜谱与本地官方指南；资料不足时才联网…"
	var result: Dictionary = await agent.ask(message)
	if not bool(result.get("ok", false)):
		_transient_error = str(result.get("error", "未知错误"))
	else:
		var rounds: int = int(result.get("tool_rounds", 0))
		var guide_searches: int = int(result.get("guide_searches", 0))
		var guide_reads: int = int(result.get("guide_reads", 0))
		var web_searches: int = int(result.get("web_searches", 0))
		var web_pages: int = int(result.get("web_pages", 0))
		activity_label.text = "已完成 · %d 轮 · 本地指南 %d 次检索 / %d 次读取 · 联网 %d 次搜索 / %d 页 · 历史已保存" % [
			rounds, guide_searches, guide_reads, web_searches, web_pages,
		]
	_render_history()
	_set_sending(false)
	if not _transient_error.is_empty():
		activity_label.text = "请求失败；你的消息仍保留，可修复配置后重试。"


func _input_submitted(_text: String) -> void:
	_send_message()


func _request_new_conversation() -> void:
	if _sending:
		return
	clear_confirmation.popup_centered()


func _confirm_new_conversation() -> void:
	if not agent.clear_conversation():
		_transient_error = "无法清除会话文件，请检查 user://assistant 目录权限。"
	else:
		_transient_error = ""
		activity_label.text = "新会话已建立；旧对话、日志和长期偏好已清除。"
	_render_history()
	input.grab_focus()


func _render_history() -> void:
	transcript.clear()
	var messages: Array[Dictionary] = agent.history()
	if messages.is_empty():
		transcript.append_text("[color=#6a7b71][font_size=18][b]可以直接这样问[/b][/font_size]\n\n")
		transcript.append_text("• 我想吃 30 分钟内、补铁又不容易便秘的牛肉菜\n")
		transcript.append_text("• 不要洋葱和乳糖，推荐三道简单的鸡肉菜\n")
		transcript.append_text("• 记住我不吃坚果，以后都避开\n")
		transcript.append_text("• 刚才第二道菜的配料和孕期调整是什么？[/color]")
	else:
		for message: Dictionary in messages:
			var role: String = str(message.get("role", ""))
			var raw_content: String = str(message.get("content", ""))
			if role == "user":
				transcript.append_text("[color=#d05d48][b]你[/b][/color]\n%s\n\n" % markdown_renderer.plain_text(raw_content))
			else:
				transcript.append_text("[color=#16503e][b]DeepSeek 菜谱助手[/b][/color]\n%s\n" % markdown_renderer.to_bbcode(raw_content))
				var recipe_ids_value: Variant = message.get("recipe_ids", [])
				var recipe_ids: Array = recipe_ids_value if recipe_ids_value is Array else []
				transcript.append_text(_recipe_actions(recipe_ids) + "\n")
	if not _transient_error.is_empty():
		transcript.append_text("[color=#b83f32][b]错误[/b]\n%s[/color]" % markdown_renderer.plain_text(_transient_error))
	call_deferred("_scroll_to_bottom")


func _scroll_to_bottom() -> void:
	transcript.scroll_to_line(maxi(0, transcript.get_line_count() - 1))


func _set_sending(sending: bool) -> void:
	_sending = sending
	input.editable = not sending
	send_button.disabled = sending or not agent.is_configured() or not agent.is_database_available()
	new_chat_button.disabled = sending
	send_button.text = "查询中…" if sending else "发送"


func _update_availability() -> void:
	if not agent.is_database_available():
		status_label.text = "数据库不可用"
		status_label.add_theme_color_override("font_color", Color("b83f32"))
		activity_label.text = agent.storage_root()
	elif not agent.is_configured():
		status_label.text = "未配置 DeepSeek API Key"
		status_label.add_theme_color_override("font_color", Color("b26b25"))
		activity_label.text = "请配置 OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY"
	else:
		var guide_summary: String = "本地指南 %d 份" % agent.guideline_document_count() if agent.is_guideline_library_available() else "本地指南不可用"
		var web_summary: String = "联网兜底已开启" if agent.is_web_search_enabled() else "联网兜底已关闭"
		status_label.text = "%s · SQLite + %s + %s" % [agent.model_name(), guide_summary, web_summary]
		status_label.add_theme_color_override("font_color", Color("327a55"))
		activity_label.text = "本地先检索；仅命中的指南片段发送给 DeepSeek，必要时才把搜索词发送到 Bing。"
	_set_sending(false)


func _open_meta(meta: Variant) -> void:
	var url: String = str(meta)
	if url.begins_with("grm-recipe://"):
		var recipe_id: int = url.trim_prefix("grm-recipe://").to_int()
		if recipe_id > 0:
			recipe_requested.emit(recipe_id)
		return
	if url.begins_with("grm-plan://"):
		var plan_recipe_id: int = url.trim_prefix("grm-plan://").to_int()
		if plan_recipe_id > 0:
			recipe_add_requested.emit(plan_recipe_id)
		return
	if url.begins_with("grm-fav://"):
		var fav_recipe_id: int = url.trim_prefix("grm-fav://").to_int()
		if fav_recipe_id > 0 and planner_store != null:
			planner_store.toggle_favorite(fav_recipe_id)
			_render_history()
		return
	if url.begins_with("https://") or url.begins_with("http://"):
		var local_recipe: Dictionary = recipe_repository.recipe_for_url(url)
		if not local_recipe.is_empty():
			recipe_requested.emit(int(local_recipe.get("id", 0)))
			return
		OS.shell_open(url)


func _recipe_actions(recipe_ids: Array) -> String:
	var lines: PackedStringArray = []
	for recipe_id_value: Variant in recipe_ids:
		var recipe_id: int = int(recipe_id_value)
		if recipe_id <= 0:
			continue
		var recipe: Dictionary = recipe_repository.recipe_summary(recipe_id)
		if recipe.is_empty():
			continue
		var chinese: String = _clean_text(recipe.get("title_zh", null))
		var title: String = chinese if not chinese.is_empty() else _clean_text(recipe.get("title_sv", null))
		var is_favorite: bool = planner_store != null and planner_store.is_favorite(recipe_id)
		var favorite_label: String = "★ 已收藏" if is_favorite else "☆ 收藏"
		lines.append("[url=grm-recipe://%d][color=#176e55][u]查看 %s[/u][/color][/url]   [url=grm-plan://%d][color=#d05d48][u]＋ 加入本周[/u][/color][/url]   [url=grm-fav://%d][color=#b26b25][u]%s[/u][/color][/url]" % [
			recipe_id, markdown_renderer.plain_text(title), recipe_id, recipe_id, favorite_label,
		])
	if lines.is_empty():
		return ""
	return "\n[color=#6a7b71][b]可操作推荐[/b][/color]\n" + "\n".join(lines) + "\n"


func _clean_text(value: Variant) -> String:
	if value == null:
		return ""
	var text: String = str(value)
	return "" if text == "<null>" or text == "Null" else text.strip_edges()
