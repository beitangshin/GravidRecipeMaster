extends Control

@onready var screen_title: Label = %ScreenTitle
@onready var status_text: Label = %StatusText

var database: DatabaseService = DatabaseService.new()
func _ready() -> void:
	var summary: Variant = database.load_json("app_summary.json")
	if summary is not Dictionary:
		status_text.text = "数据摘要载入失败，请先运行 Python 导出命令。"
		return
	status_text.text = "已载入 %d 道配方（ICA %d 道）。\nSAFE %d · 需修改 %d · 避免 %d · 待复核 %d" % [
		summary.get("total_recipes", 0),
		summary.get("ica_recipes", 0),
		summary.get("status_counts", {}).get("SAFE", 0),
		summary.get("status_counts", {}).get("SAFE_WITH_MODIFICATION", 0),
		summary.get("status_counts", {}).get("AVOID", 0),
		summary.get("status_counts", {}).get("REVIEW_REQUIRED", 0)
	]


func _show_screen(name: String) -> void:
	screen_title.text = name
