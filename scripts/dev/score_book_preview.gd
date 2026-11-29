extends Node
## Dev preview of the score book (for screenshots): the real main menu with a seeded book on
## a private file, opened on trial III (or the main wishes with "menu" as a user arg).

const MENU := preload("res://scenes/ui/main_menu.tscn")
const PREVIEW_PATH := "user://preview_score_book.cfg"


func _ready() -> void:
	var book := get_node("/root/ScoreBook")
	book.set(&"recording", false)
	book.set(&"save_path", PREVIEW_PATH)
	book.call(&"clear")
	book.call(&"record_score", 3, 48210)
	book.call(&"record_combo", 3, 9640)
	book.call(&"record_time", 3, "Ring Course", 97.42, false)
	book.call(&"record_time", 3, "Tower Run", 41.08, false)
	var menu := MENU.instantiate() as MainMenu
	menu.reached_level = 4
	add_child(menu)
	if not OS.get_cmdline_user_args().has("menu"):
		menu.show_score_book()
		menu.score_book.step(-1)
