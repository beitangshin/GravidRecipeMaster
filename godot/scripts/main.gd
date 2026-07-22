extends Control

@onready var screen_title: Label = %ScreenTitle
@onready var status_text: Label = %StatusText

var database := DatabaseService.new()
var recipe_repository := RecipeRepository.new(database)


func _ready() -> void:
	var recipes := recipe_repository.all_recipes()
	status_text.text = "已载入 %d 道配方；当前可安全推荐 %d 道。\nREVIEW_REQUIRED 不会作为安全配方展示。" % [
		recipes.size(), recipe_repository.safe_recommendations().size()
	]


func _show_screen(name: String) -> void:
	screen_title.text = name

