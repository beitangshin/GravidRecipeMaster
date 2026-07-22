class_name MarkdownRenderer
extends RefCounted

var _link_regex: RegEx = RegEx.new()
var _bare_link_regex: RegEx = RegEx.new()
var _code_regex: RegEx = RegEx.new()
var _bold_regex: RegEx = RegEx.new()
var _bold_underscore_regex: RegEx = RegEx.new()
var _strike_regex: RegEx = RegEx.new()
var _italic_regex: RegEx = RegEx.new()
var _ordered_list_regex: RegEx = RegEx.new()


func _init() -> void:
	_link_regex.compile("\\[([^\\]]+)\\]\\((https?://[^\\s\\)]+)\\)")
	_bare_link_regex.compile("(https?://[^\\s<>()\\[\\]]+)")
	_code_regex.compile("`([^`\\n]+)`")
	_bold_regex.compile("\\*\\*(.+?)\\*\\*")
	_bold_underscore_regex.compile("__(.+?)__")
	_strike_regex.compile("~~(.+?)~~")
	_italic_regex.compile("(?<!\\*)\\*([^*\\n]+)\\*(?!\\*)")
	_ordered_list_regex.compile("^(\\d+)\\.\\s+(.+)$")


func to_bbcode(markdown: String) -> String:
	var normalized: String = markdown.replace("\r\n", "\n").replace("\r", "\n")
	var lines: PackedStringArray = normalized.split("\n", true)
	var rendered: PackedStringArray = []
	var code_lines: PackedStringArray = []
	var in_code_block: bool = false
	var index: int = 0
	while index < lines.size():
		var line: String = lines[index]
		var stripped: String = line.strip_edges()
		if stripped.begins_with("```"):
			if in_code_block:
				rendered.append(_render_code_block(code_lines))
				code_lines.clear()
				in_code_block = false
			else:
				in_code_block = true
			index += 1
			continue
		if in_code_block:
			code_lines.append(line)
			index += 1
			continue
		if _is_table_start(lines, index):
			var table_result: Dictionary = _render_table(lines, index)
			rendered.append(str(table_result.get("bbcode", "")))
			index = int(table_result.get("next_index", index + 1))
			continue
		if stripped.is_empty():
			rendered.append("")
			index += 1
			continue
		if _is_horizontal_rule(stripped):
			rendered.append("[color=#d4cbbd]────────────────────────────────[/color]")
			index += 1
			continue
		var heading_level: int = _heading_level(stripped)
		if heading_level > 0:
			var heading_text: String = stripped.substr(heading_level).strip_edges()
			var font_size: int = 20 if heading_level == 1 else (18 if heading_level == 2 else 16)
			rendered.append("[font_size=%d][b]%s[/b][/font_size]" % [font_size, _render_inline(heading_text)])
			index += 1
			continue
		if stripped.begins_with(">"):
			var quote: String = stripped.substr(1).strip_edges()
			rendered.append("[indent][color=#8a6035]▌ %s[/color][/indent]" % _render_inline(quote))
			index += 1
			continue
		if stripped.begins_with("- ") or stripped.begins_with("* ") or stripped.begins_with("+ "):
			rendered.append("[indent]• %s[/indent]" % _render_inline(stripped.substr(2)))
			index += 1
			continue
		var ordered_match: RegExMatch = _ordered_list_regex.search(stripped)
		if ordered_match != null:
			rendered.append("[indent]%s. %s[/indent]" % [
				ordered_match.get_string(1), _render_inline(ordered_match.get_string(2)),
			])
			index += 1
			continue
		rendered.append(_render_inline(line))
		index += 1
	if in_code_block:
		rendered.append(_render_code_block(code_lines))
	return "\n".join(rendered).strip_edges()


func plain_text(text: String) -> String:
	return _escape_bbcode(text)


func _render_inline(source: String) -> String:
	var tokens: Array[String] = []
	var tokenized: String = _extract_code_tokens(source, tokens)
	tokenized = _extract_link_tokens(tokenized, tokens)
	tokenized = _extract_bare_link_tokens(tokenized, tokens)
	var rendered: String = _escape_bbcode(tokenized)
	rendered = _bold_regex.sub(rendered, "[b]$1[/b]", true)
	rendered = _bold_underscore_regex.sub(rendered, "[b]$1[/b]", true)
	rendered = _strike_regex.sub(rendered, "[s]$1[/s]", true)
	rendered = _italic_regex.sub(rendered, "[i]$1[/i]", true)
	for token_index: int in range(tokens.size()):
		rendered = rendered.replace(_token_marker(token_index), tokens[token_index])
	return rendered


func _extract_code_tokens(source: String, tokens: Array[String]) -> String:
	var result: String = source
	while true:
		var code_match: RegExMatch = _code_regex.search(result)
		if code_match == null:
			break
		var token: String = "[bgcolor=#e8e3d8][color=#315c4b]%s[/color][/bgcolor]" % _escape_bbcode(code_match.get_string(1))
		var marker: String = _token_marker(tokens.size())
		tokens.append(token)
		result = result.substr(0, code_match.get_start()) + marker + result.substr(code_match.get_end())
	return result


func _extract_link_tokens(source: String, tokens: Array[String]) -> String:
	var result: String = source
	while true:
		var link_match: RegExMatch = _link_regex.search(result)
		if link_match == null:
			break
		var label: String = _apply_emphasis(_escape_bbcode(link_match.get_string(1)))
		var url: String = link_match.get_string(2).replace("[", "").replace("]", "")
		var token: String = "[url=%s][color=#176e55][u]%s[/u][/color][/url]" % [url, label]
		var marker: String = _token_marker(tokens.size())
		tokens.append(token)
		result = result.substr(0, link_match.get_start()) + marker + result.substr(link_match.get_end())
	return result


func _extract_bare_link_tokens(source: String, tokens: Array[String]) -> String:
	var result: String = source
	while true:
		var link_match: RegExMatch = _bare_link_regex.search(result)
		if link_match == null:
			break
		var raw_url: String = link_match.get_string(1)
		var url: String = _trim_url_suffix(raw_url)
		if url.is_empty():
			break
		var suffix: String = raw_url.substr(url.length())
		var token: String = "[url=%s][color=#176e55][u]%s[/u][/color][/url]" % [
			url, _escape_bbcode(url),
		]
		var marker: String = _token_marker(tokens.size())
		tokens.append(token)
		result = (
			result.substr(0, link_match.get_start())
			+ marker
			+ suffix
			+ result.substr(link_match.get_end())
		)
	return result


func _trim_url_suffix(raw_url: String) -> String:
	var trimmed: String = raw_url
	var trailing_punctuation: PackedStringArray = [
		".", ",", ";", ":", "!", "?", "。", "，", "；", "：", "！", "？",
	]
	while not trimmed.is_empty():
		var last_character: String = trimmed.right(1)
		if not trailing_punctuation.has(last_character):
			break
		trimmed = trimmed.left(trimmed.length() - 1)
	return trimmed


func _apply_emphasis(text: String) -> String:
	var rendered: String = _bold_regex.sub(text, "[b]$1[/b]", true)
	rendered = _bold_underscore_regex.sub(rendered, "[b]$1[/b]", true)
	rendered = _strike_regex.sub(rendered, "[s]$1[/s]", true)
	return _italic_regex.sub(rendered, "[i]$1[/i]", true)


func _is_table_start(lines: PackedStringArray, index: int) -> bool:
	return index + 1 < lines.size() and lines[index].contains("|") and _is_table_separator(lines[index + 1])


func _is_table_separator(line: String) -> bool:
	var cells: Array[String] = _split_table_row(line)
	if cells.is_empty():
		return false
	for cell: String in cells:
		var marker: String = cell.strip_edges().replace(":", "")
		if marker.length() < 3 or not marker.replace("-", "").is_empty():
			return false
	return true


func _render_table(lines: PackedStringArray, start_index: int) -> Dictionary:
	var headers: Array[String] = _split_table_row(lines[start_index])
	var column_count: int = maxi(1, headers.size())
	var table: String = "[table=%d]" % column_count
	for header: String in headers:
		table += "[cell][bgcolor=#e5ede3][b]%s[/b][/bgcolor][/cell]" % _render_inline(header.strip_edges())
	var index: int = start_index + 2
	while index < lines.size():
		var row_line: String = lines[index]
		if row_line.strip_edges().is_empty() or not row_line.contains("|"):
			break
		var cells: Array[String] = _split_table_row(row_line)
		for column: int in range(column_count):
			var cell: String = cells[column].strip_edges() if column < cells.size() else ""
			table += "[cell]%s[/cell]" % _render_inline(cell)
		index += 1
	table += "[/table]"
	return {"bbcode": table, "next_index": index}


func _split_table_row(line: String) -> Array[String]:
	var trimmed: String = line.strip_edges()
	if trimmed.begins_with("|"):
		trimmed = trimmed.substr(1)
	if trimmed.ends_with("|"):
		trimmed = trimmed.left(trimmed.length() - 1)
	var cells: Array[String] = []
	for cell: String in trimmed.split("|", true):
		cells.append(cell)
	return cells


func _heading_level(stripped: String) -> int:
	for level: int in range(3, 0, -1):
		if stripped.begins_with("#".repeat(level) + " "):
			return level
	return 0


func _is_horizontal_rule(stripped: String) -> bool:
	var compact: String = stripped.replace(" ", "")
	return compact.length() >= 3 and (
		compact.replace("-", "").is_empty()
		or compact.replace("*", "").is_empty()
		or compact.replace("_", "").is_empty()
	)


func _render_code_block(lines: PackedStringArray) -> String:
	return "[bgcolor=#e8e3d8][color=#315c4b]%s[/color][/bgcolor]" % _escape_bbcode("\n".join(lines))


func _escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]")


func _token_marker(index: int) -> String:
	return "@@GRM_MD_%d@@" % index
