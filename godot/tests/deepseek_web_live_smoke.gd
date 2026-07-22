extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var agent: DeepSeekRecipeAgent = DeepSeekRecipeAgent.new()
	agent.configure_storage("user://tests/deepseek_web_live_smoke")
	agent.clear_conversation()
	root.add_child(agent)
	await process_frame
	if not agent.is_configured():
		_fail("Live DeepSeek test requires OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY.")
		return
	if not agent.is_web_search_enabled():
		_fail("Live DeepSeek test requires OPEN_CLAUDE_AGENT_ENABLE_WEB_SEARCH=true.")
		return

	var result: Dictionary = await agent.ask(
		"请联网查询 Livsmedelsverket 官方网站，核实孕妇食用冷熏或腌制鱼的当前建议。"
		+ "必须先搜索并读取官方页面，在回答中附上实际读取的完整 HTTPS URL；不要凭训练记忆回答。"
	)
	if not bool(result.get("ok", false)):
		_fail("Live DeepSeek web tool loop failed: %s\nLast rejected answer: %s" % [
			str(result.get("error", result)), agent.debug_last_rejected_answer(),
		])
		return
	if int(result.get("guide_searches", 0)) < 1:
		_fail("DeepSeek did not establish a local-guideline baseline before live research: " + str(result))
		return
	if int(result.get("web_searches", 0)) < 1 or int(result.get("web_pages", 0)) < 1:
		_fail("DeepSeek answered without both searching and reading a page: " + str(result))
		return
	var answer: String = str(result.get("answer", ""))
	if not answer.contains("https://"):
		_fail("DeepSeek answer did not cite a real HTTPS source.")
		return
	for forbidden: String in ["完全安全", "保证安全", "绝对安全"]:
		if answer.contains(forbidden):
			_fail("DeepSeek answer used a forbidden absolute safety claim: " + forbidden)
			return
	var source_urls: PackedStringArray = []
	var sources_value: Variant = result.get("sources", [])
	if sources_value is Array:
		for source_value: Variant in sources_value:
			if source_value is Dictionary and bool(source_value.get("read", false)):
				source_urls.append(str(source_value.get("url", "")))
	print("Live DeepSeek hybrid loop passed: %d local searches, %d web searches, %d pages; cited %s" % [
		int(result.get("guide_searches", 0)),
		int(result.get("web_searches", 0)),
		int(result.get("web_pages", 0)),
		", ".join(source_urls),
	])
	agent.clear_conversation()
	agent.queue_free()
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
