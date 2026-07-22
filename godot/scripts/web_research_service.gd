class_name WebResearchService
extends Node

const SEARCH_ENDPOINT: String = "https://www.bing.com/search?format=rss&q="
const USER_AGENT: String = "GravidRecipeMaster/1.0 (+local evidence research)"
const MAX_RESPONSE_BYTES: int = 2 * 1024 * 1024
const MAX_PAGE_CHARACTERS: int = 16000

var _http: HTTPRequest


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 25.0
	_http.body_size_limit = MAX_RESPONSE_BYTES
	_http.accept_gzip = true
	_http.max_redirects = 4
	add_child(_http)


func search(query: String, requested_results: int = 5) -> Dictionary:
	var clean_query: String = query.strip_edges()
	if clean_query.is_empty():
		return {"ok": false, "error": "搜索词不能为空。"}
	var response: Dictionary = await _fetch_url(SEARCH_ENDPOINT + clean_query.uri_encode())
	if not bool(response.get("ok", false)):
		return response
	var body_value: Variant = response.get("body", PackedByteArray())
	var body: PackedByteArray = body_value if body_value is PackedByteArray else PackedByteArray()
	var results: Array[Dictionary] = _parse_rss(body, clampi(requested_results, 1, 8))
	if results.is_empty():
		return {"ok": false, "error": "联网搜索没有返回可读取的公开 HTTPS 结果。"}
	return {
		"ok": true,
		"query": clean_query,
		"provider": "Bing RSS",
		"retrieved_at": Time.get_datetime_string_from_system(true),
		"results": results,
	}


func read_page(url: String) -> Dictionary:
	if not _is_public_https_url(url):
		return {"ok": false, "error": "只允许读取联网搜索返回的公开 HTTPS 页面。"}
	var response: Dictionary = await _fetch_url(url)
	if not bool(response.get("ok", false)):
		return response
	var content_type: String = str(response.get("content_type", "")).to_lower()
	if content_type.contains("pdf"):
		return {"ok": false, "error": "该来源是 PDF；当前网页读取器不提取 PDF 正文，请改读同一机构的 HTML 页面。", "url": url}
	var body_value: Variant = response.get("body", PackedByteArray())
	var body: PackedByteArray = body_value if body_value is PackedByteArray else PackedByteArray()
	var html: String = body.get_string_from_utf8()
	var title: String = _extract_title(html)
	var content: String = _html_to_text(html)
	if content.length() > MAX_PAGE_CHARACTERS:
		content = content.left(MAX_PAGE_CHARACTERS) + "\n[正文已截断]"
	if content.length() < 80:
		return {"ok": false, "error": "页面未返回足够的可读正文，不能作为已核实证据。", "url": url}
	return {
		"ok": true,
		"url": url,
		"title": title,
		"content": content,
		"retrieved_at": Time.get_datetime_string_from_system(true),
	}


func _fetch_url(url: String) -> Dictionary:
	if _http == null:
		return {"ok": false, "error": "联网读取器尚未初始化。"}
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_http.cancel_request()
	var headers: PackedStringArray = [
		"User-Agent: " + USER_AGENT,
		"Accept: text/html,application/xhtml+xml,application/rss+xml;q=0.9,text/plain;q=0.8",
	]
	var request_error: Error = _http.request(url, headers)
	if request_error != OK:
		return {"ok": false, "error": "无法发起联网请求（错误 %d）。" % request_error}
	var completed_value: Variant = await _http.request_completed
	if completed_value is not Array or completed_value.size() < 4:
		return {"ok": false, "error": "联网请求没有返回完整响应。"}
	var completed: Array = completed_value
	var transport_result: int = int(completed[0])
	var status_code: int = int(completed[1])
	var response_headers_value: Variant = completed[2]
	var response_headers: PackedStringArray = response_headers_value if response_headers_value is PackedStringArray else PackedStringArray()
	var body_value: Variant = completed[3]
	var body: PackedByteArray = body_value if body_value is PackedByteArray else PackedByteArray()
	if transport_result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "联网请求失败（错误 %d）。" % transport_result}
	if status_code < 200 or status_code >= 300:
		return {"ok": false, "error": "网页返回 HTTP %d。" % status_code}
	return {
		"ok": true,
		"status_code": status_code,
		"content_type": _header_value(response_headers, "content-type"),
		"body": body,
	}


func _parse_rss(body: PackedByteArray, limit: int) -> Array[Dictionary]:
	var parser: XMLParser = XMLParser.new()
	if parser.open_buffer(body) != OK:
		return []
	var results: Array[Dictionary] = []
	var inside_item: bool = false
	var current_field: String = ""
	var item: Dictionary = {}
	while parser.read() == OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var element: String = parser.get_node_name().to_lower()
				if element == "item":
					inside_item = true
					item = {}
				elif inside_item and element in ["title", "link", "description"]:
					current_field = element
			XMLParser.NODE_TEXT, XMLParser.NODE_CDATA:
				if inside_item and not current_field.is_empty():
					item[current_field] = str(item.get(current_field, "")) + parser.get_node_data()
			XMLParser.NODE_ELEMENT_END:
				var closing: String = parser.get_node_name().to_lower()
				if closing == current_field:
					current_field = ""
				if closing == "item":
					inside_item = false
					var url: String = str(item.get("link", "")).strip_edges()
					if _is_public_https_url(url):
						results.append({
							"title": _html_to_text(str(item.get("title", ""))),
							"url": url,
							"snippet": _html_to_text(str(item.get("description", ""))),
						})
					if results.size() >= limit:
						break
	return results


func _extract_title(html: String) -> String:
	var regex: RegEx = RegEx.new()
	regex.compile("(?is)<title[^>]*>(.*?)</title>")
	var matched: RegExMatch = regex.search(html)
	return _html_to_text(matched.get_string(1)) if matched != null else ""


func _html_to_text(html: String) -> String:
	var text: String = html
	for pattern: String in [
		"(?is)<script\\b[^>]*>.*?</script>",
		"(?is)<style\\b[^>]*>.*?</style>",
		"(?is)<svg\\b[^>]*>.*?</svg>",
		"(?is)<(?:nav|footer|form)\\b[^>]*>.*?</(?:nav|footer|form)>",
	]:
		var block_regex: RegEx = RegEx.new()
		block_regex.compile(pattern)
		text = block_regex.sub(text, " ", true)
	var tag_regex: RegEx = RegEx.new()
	tag_regex.compile("(?is)<[^>]+>")
	text = tag_regex.sub(text, " ", true)
	var entities: Dictionary = {
		"&nbsp;": " ", "&#160;": " ", "&amp;": "&", "&lt;": "<",
		"&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
		"&aring;": "å", "&auml;": "ä", "&ouml;": "ö",
		"&Aring;": "Å", "&Auml;": "Ä", "&Ouml;": "Ö",
	}
	for encoded: Variant in entities:
		text = text.replace(str(encoded), str(entities[encoded]))
	var whitespace: RegEx = RegEx.new()
	whitespace.compile("[\\t\\r\\n ]+")
	return whitespace.sub(text, " ", true).strip_edges()


func _header_value(headers: PackedStringArray, wanted_name: String) -> String:
	var prefix: String = wanted_name.to_lower() + ":"
	for header: String in headers:
		if header.to_lower().begins_with(prefix):
			return header.substr(header.find(":") + 1).strip_edges()
	return ""


func _is_public_https_url(url: String) -> bool:
	if not url.begins_with("https://"):
		return false
	var authority: String = url.trim_prefix("https://").get_slice("/", 0)
	if authority.contains("@"):
		authority = authority.get_slice("@", authority.get_slice_count("@") - 1)
	var host: String = authority.get_slice(":", 0).to_lower()
	if host.is_empty() or host == "localhost" or host.ends_with(".local") or host.contains("["):
		return false
	for blocked_prefix: String in ["127.", "10.", "192.168.", "169.254.", "0."]:
		if host.begins_with(blocked_prefix):
			return false
	if host.begins_with("172."):
		var parts: PackedStringArray = host.split(".")
		if parts.size() > 1 and parts[1].to_int() >= 16 and parts[1].to_int() <= 31:
			return false
	return true
