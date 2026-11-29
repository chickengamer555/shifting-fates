extends Node
## Developer preview of the main menu: shows it with one screen open and one wish lit, so
## each look can be rendered without input. The credits are no longer on the menu, so the
## CREDITS screen shows the [CreditsScreen] on its own.

enum Screen { MAIN, SETTINGS, CREDITS }

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const CREDITS_SCENE := preload("res://scenes/ui/credits_screen.tscn")

@export var screen: Screen = Screen.MAIN
## Wish shown focused (0 = new game, 1 = load, 2 = settings).
@export_range(0, 2) var lit_wish: int = 0
@export var has_save: bool = true


func _ready() -> void:
	if screen == Screen.CREDITS:
		add_child(CREDITS_SCENE.instantiate())
		return
	var menu := MENU_SCENE.instantiate() as MainMenu
	menu.has_save = has_save
	add_child(menu)
	var wishes: Array[BaseButton] = [
		menu.get_node("%NewGameButton") as BaseButton,
		menu.get_node("%LoadButton") as BaseButton,
		menu.get_node("%SettingsButton") as BaseButton,
	]
	match screen:
		Screen.SETTINGS:
			wishes[2].pressed.emit()
		_:
			wishes[lit_wish].grab_focus.call_deferred()
