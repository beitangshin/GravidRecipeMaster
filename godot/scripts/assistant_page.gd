class_name AssistantPage
extends PanelContainer

@onready var status_label: Label = %AssistantStatus
@onready var transcript: RichTextLabel = %Transcript
@onready var input: LineEdit = %AssistantInput
@onready var send_button: Button = %AssistantSend
@onready var new_chat_button: Button = %NewConversation
@onready var clear_confirmation: ConfirmationDialog = %ClearConfirmation
@onready var activity_label: Label = %AssistantActivity

var agent: DeepSeekRecipeAgent
var markdown_renderer: MarkdownRenderer = MarkdownRenderer.new()
var _sending: bool = false
var _transient_error: String = ""


func _ready() -> void:
	agent = DeepSeekRecipeAgent.new()
	add_child(agent)
	_render_history()
	_update_availability()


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
	activity_label.text = "DeepSeek 正在多轮查询本地数据库…"
	var result: Dictionary = await agent.ask(message)
	if not bool(result.get("ok", false)):
		_transient_error = str(result.get("error", "未知错误"))
	else:
		var rounds: int = int(result.get("tool_rounds", 0))
		activity_label.text = "已完成 · %d 轮数据库工具查询 · 历史已保存" % rounds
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
				transcript.append_text("[color=#16503e][b]DeepSeek 菜谱助手[/b][/color]\n%s\n\n" % markdown_renderer.to_bbcode(raw_content))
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
		status_label.text = "%s · SQLite 工具已就绪" % agent.model_name()
		status_label.add_theme_color_override("font_color", Color("327a55"))
		activity_label.text = "对话与偏好保存在 user://assistant；点击“新会话”才会清除。"
	_set_sending(false)


func _open_meta(meta: Variant) -> void:
	var url: String = str(meta)
	if url.begins_with("https://") or url.begins_with("http://"):
		OS.shell_open(url)
