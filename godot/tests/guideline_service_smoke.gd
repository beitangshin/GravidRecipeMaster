extends SceneTree

const GUIDELINE_SERVICE: Script = preload("res://godot/scripts/guideline_service.gd")


func _initialize() -> void:
	var guides = GUIDELINE_SERVICE.new()
	if not guides.is_available():
		_fail("Guideline database is unavailable: " + guides.last_error())
		return
	if guides.document_count() < 18:
		_fail("Guideline database has fewer documents than expected: %d" % guides.document_count())
		return
	var result: Dictionary = guides.search("孕妇 冷熏三文鱼 李斯特菌", 8)
	var items_value: Variant = result.get("items", [])
	var items: Array = items_value if items_value is Array else []
	if not bool(result.get("ok", false)) or items.is_empty():
		_fail("Real guideline search returned no results: " + str(result))
		return
	var first_value: Variant = items[0]
	if first_value is not Dictionary:
		_fail("First guideline result is malformed")
		return
	var first: Dictionary = first_value
	if str(first.get("organization", "")) != "Livsmedelsverket":
		_fail("Swedish guidance was not prioritized: " + str(first))
		return
	if not bool(first.get("fresh", false)):
		_fail("Fresh local guidance was unexpectedly marked stale: " + str(first))
		return
	var chunk: Dictionary = guides.read_chunk(int(first.get("chunk_id", 0)))
	var item_value: Variant = chunk.get("item", {})
	if not bool(chunk.get("ok", false)) or item_value is not Dictionary:
		_fail("Guideline chunk could not be read: " + str(chunk))
		return
	var item: Dictionary = item_value
	if not str(item.get("citation_key", "")).begins_with("【LOCAL:"):
		_fail("Guideline chunk is missing its stable citation key: " + str(item))
		return
	if str(item.get("content", "")).length() < 100:
		_fail("Guideline chunk content is unexpectedly short")
		return
	print("Guideline service smoke test passed: %d documents, real local search, Sweden priority, freshness and citation read." % guides.document_count())
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
