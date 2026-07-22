extends SceneTree


func _initialize() -> void:
	var renderer: MarkdownRenderer = MarkdownRenderer.new()
	var markdown: String = """## 🥇 推荐：真实菜谱
**高血压友好**，请查看下表：

| 项目 | 评分 |
|---|---|
| 补铁评分 | **100分** |
| 通便评分 | ⭐ 100分 |

- 牛肉
- 四季豆

**来源**：[ICA 食谱](https://www.ica.se/recept/example-123/)

裸地址：https://www.ica.se/recept/bare-example-456/。

> ⚠ 安全调整：所有肉类须彻底加热熟。

使用 `LOW` 置信度。"""
	var bbcode: String = renderer.to_bbcode(markdown)
	for required: String in ["[font_size=18]", "[b]100分[/b]", "[table=2]", "[url=https://www.ica.se/recept/example-123/]", "[url=https://www.ica.se/recept/bare-example-456/]", "[indent]• 牛肉[/indent]", "▌ ⚠"]:
		if not bbcode.contains(required):
			_fail("Markdown renderer missed: " + required + "\n" + bbcode)
			return
	for raw_marker: String in ["## ", "**", "|---|---|"]:
		if bbcode.contains(raw_marker):
			_fail("Raw Markdown marker remained: " + raw_marker + "\n" + bbcode)
			return
	var malicious: String = renderer.to_bbcode("[b]not trusted[/b] [local](file:///secret)")
	if malicious.contains("[b]not trusted[/b]") or malicious.contains("[url=file:"):
		_fail("Untrusted BBCode or local URL was accepted: " + malicious)
		return
	if bbcode.contains("[url=https://www.ica.se/recept/bare-example-456/。]"):
		_fail("Bare URL swallowed trailing punctuation: " + bbcode)
		return
	print("Markdown renderer smoke test passed: headings, emphasis, tables, lists, links, quotes and injection escaping.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
