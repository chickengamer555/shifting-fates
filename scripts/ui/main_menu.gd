class_name MainMenu
extends Control
## Title screen in the Chrome Halo look ([ChromeKit]): the god ([GodOrb]) at the top centre
## as a rendered lens flare (streaks and ring from [code]lens_flare.gdshader[/code]; its
## hexagon ghosts are switched off), "SHIFTING FATES" and "What do you wish for?" beneath
## in chrome Cinzel, five wishes
## ([WishButton]s) as chrome plaques down the middle and the real levels panning by live
## behind ([MenuLivePan]) under a soft vignette. Behind the name and the wishes a soft oval
## backing (%UiBacking, [code]menu_backing.gdshader[/code]) blurs and darkens the pan, so
## level debris drifting past never clutters the text; the pan stays clear round the edges.
##
## Play opens the [LevelSelect] (since 2026-11-28, before the game is beaten too; the user:
## "make the credits' full unlock menu the normal level select"). There, the prologue before
## the game is beaten is a new game ([signal new_game_requested]); any other open trial is
## [signal level_chosen]. Load and quit are signalled up for the game flow to handle;
## settings and the score book ([ScoreBookScreen]) open as sub-screens inside this scene.
## Set [member has_save] so loading is only
## offered when a save exists; without one the load wish is a dark, switched-off plaque that
## focus skips.

signal new_game_requested
signal load_game_requested
## The player wished to quit; the game flow closes the game.
signal quit_requested
## The player picked [param level] on the level select (0 the intro, only once the game is
## beaten: before, the intro is [signal new_game_requested]).
signal level_chosen(level: int)

## Cinzel weight and letter spacing (px) of the question, and of the game's name above it.
const TITLE_WEIGHT := 700
const TITLE_SPACING := 2
const NAME_WEIGHT := 900
const NAME_SPACING := 3
## Extrusion depth (px) of the game's name and of the question.
const NAME_DEPTH := 5
const TITLE_DEPTH := 2
## The "DEMO" tag under the name's last letter: size (px), tilt (rad) and its offset (px)
## from the bottom-right corner of the name as drawn.
const DEMO_SIZE := Vector2(108.0, 40.0)
const DEMO_TILT := -0.07
const DEMO_OFFSET := Vector2(10.0, -20.0)

## Whether there is a save to load; the load wish is disabled without one.
@export var has_save: bool = false:
	set(value):
		has_save = value
		if is_node_ready():
			_show_load_state()

## True once the game is beaten: then load opens the [LevelSelect] too, and its prologue is
## a free roam instead of a new game.
var game_beaten: bool = false
## The level select sub-screen (made on ready).
var level_select: LevelSelect = null
## The score book sub-screen (made on ready).
var score_book: ScoreBookScreen = null
## Once the game is beaten: the points the player carries, shown on the level select.
var carried_points: int = -1
## Furthest trial reached (0 the prologue); the level select seals the trials past it.
var reached_level: int = 8

## File the title's font was loaded from (see [method FontLibrary.source_path]).
var title_font_path: String:
	get:
		return FontLibrary.source_path(_title_label.get_theme_font("font"))
## File the wishes' font was loaded from.
var wish_font_path: String:
	get:
		return FontLibrary.source_path(_new_game_button.get_theme_font("font"))

@onready var _main_panel: Control = %MainPanel
@onready var _title_label: Label = %TitleLabel
@onready var _game_title: Label = %GameTitle
@onready var _new_game_button: BaseButton = %NewGameButton
@onready var _load_button: BaseButton = %LoadButton
@onready var _settings_button: BaseButton = %SettingsButton
@onready var _score_book_button: BaseButton = %ScoreBookButton
@onready var _quit_button: BaseButton = %QuitButton
@onready var _settings_menu: SettingsMenu = %SettingsMenu
@onready var _orb: GodOrb = %MenuOrb
var _demo_tag: Control = null
@onready var _light: ColorRect = %LightBranches
@onready var _light_material: ShaderMaterial = _light.material as ShaderMaterial
@onready var _shade_material: ShaderMaterial = (%Shade as CanvasItem).material as ShaderMaterial


func _ready() -> void:
	set_meta("verify_unit", "MainMenu")
	_apply_title_font()
	_add_demo_tag()
	_show_load_state()
	_new_game_button.pressed.connect(_on_new_game_button_pressed)
	_load_button.pressed.connect(_on_load_button_pressed)
	_settings_button.pressed.connect(_on_settings_button_pressed)
	_score_book_button.pressed.connect(_on_score_book_button_pressed)
	_quit_button.pressed.connect(_on_quit_button_pressed)
	# A browser page can't close itself, so the web build offers no quit.
	_quit_button.visible = not OS.has_feature("web")
	_settings_menu.closed.connect(_on_sub_screen_closed)
	level_select = LevelSelect.new()
	level_select.name = "LevelSelect"
	level_select.visible = false
	level_select.live_pan = %LivePan as MenuLivePan
	add_child(level_select)
	level_select.level_chosen.connect(_on_level_select_level_chosen)
	level_select.closed.connect(_on_sub_screen_closed)
	score_book = ScoreBookScreen.new()
	score_book.name = "ScoreBook"
	score_book.visible = false
	add_child(score_book)
	score_book.closed.connect(_on_sub_screen_closed)
	resized.connect(_on_resized)
	_orb.snap_presence()
	_show_only(_main_panel)
	_on_resized()
	# Focus the first wish before the sounds are wired, so opening the menu is silent.
	_new_game_button.grab_focus()
	UiSounds.wire(self)


func _process(_delta: float) -> void:
	_light_material.set_shader_parameter(&"breath", _orb.breath)
	_light_material.set_shader_parameter(&"origin",
		_orb.global_position + _orb.size * 0.5 - _light.global_position)


func _apply_title_font() -> void:
	_title_label.add_theme_font_override("font", _spaced_title_font(TITLE_WEIGHT, TITLE_SPACING))
	_game_title.add_theme_font_override("font", _spaced_title_font(NAME_WEIGHT, NAME_SPACING))
	ChromeKit.chrome_label(_game_title, false, NAME_DEPTH)
	ChromeKit.chrome_label(_title_label, false, TITLE_DEPTH)


## Sets a small gold "DEMO" plaque just under the last letter of the game's name.
func _add_demo_tag() -> void:
	_demo_tag = Control.new()
	_demo_tag.name = "DemoTag"
	_demo_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_demo_tag.size = DEMO_SIZE
	_demo_tag.pivot_offset = DEMO_SIZE * 0.5
	_demo_tag.rotation = DEMO_TILT
	var plaque := TextureRect.new()
	plaque.texture = ImageTexture.create_from_image(
		ChromeKit.plaque_image(true, int(DEMO_SIZE.x), int(DEMO_SIZE.y) - 4, 4, 6))
	plaque.size = DEMO_SIZE
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_demo_tag.add_child(plaque)
	var text := Label.new()
	text.text = "DEMO"
	text.size = Vector2(DEMO_SIZE.x, DEMO_SIZE.y - 4.0)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_override("font", _spaced_title_font(NAME_WEIGHT, NAME_SPACING))
	text.add_theme_font_size_override("font_size", 21)
	ChromeKit.ink_label(text, true)
	_demo_tag.add_child(text)
	_main_panel.add_child(_demo_tag)


## Pins the demo tag under the end of the name as drawn (the label spans the screen).
func _place_demo_tag() -> void:
	if _demo_tag == null:
		return
	var font := _game_title.get_theme_font("font")
	var font_size := _game_title.get_theme_font_size("font_size")
	var text_size := font.get_string_size(_game_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		font_size)
	var corner := Vector2(_game_title.position.x + (_game_title.size.x + text_size.x) * 0.5,
		_game_title.position.y + (_game_title.size.y + text_size.y) * 0.5)
	_demo_tag.position = corner + Vector2(-DEMO_SIZE.x, 0.0) + DEMO_OFFSET


static func _spaced_title_font(weight: int, spacing: int) -> Font:
	var font := FontLibrary.title_font(weight)
	if font is FontVariation:
		(font as FontVariation).spacing_glyph = spacing
	return font


## Load is offered only with a save; without one it can't be pressed or focused.
func _show_load_state() -> void:
	_load_button.disabled = not has_save
	_load_button.focus_mode = Control.FOCUS_ALL if has_save else Control.FOCUS_NONE


func _show_only(screen: Control) -> void:
	for candidate: Control in [_main_panel, _settings_menu, level_select, score_book]:
		if candidate == null:
			continue
		candidate.visible = candidate == screen


func _on_resized() -> void:
	_place_demo_tag()
	_light_material.set_shader_parameter(&"rect_size", _light.size)
	if size.y > 0.0:
		_shade_material.set_shader_parameter(&"aspect", size.x / size.y)


## Shows the level select.
func show_level_select() -> void:
	level_select.points = carried_points
	level_select.reached = reached_level
	_show_only(level_select)


func _on_new_game_button_pressed() -> void:
	show_level_select()


func _on_load_button_pressed() -> void:
	if game_beaten:
		show_level_select()
	elif has_save:
		load_game_requested.emit()


func _on_level_select_level_chosen(level: int) -> void:
	if level <= LevelNames.INTRO and not game_beaten:
		new_game_requested.emit()
		return
	level_chosen.emit(level)


func _on_settings_button_pressed() -> void:
	_show_only(_settings_menu)


## Shows the score book, from the trial last reached (its records are the newest).
func show_score_book() -> void:
	var newest := clampi(reached_level, 0, LevelNames.NAMES.size() - 1)
	while newest > 0 and not LevelNames.is_added(newest):
		newest -= 1
	score_book.selected = newest
	score_book.reached = reached_level
	score_book.show_selected()
	_show_only(score_book)


func _on_score_book_button_pressed() -> void:
	show_score_book()


func _on_quit_button_pressed() -> void:
	quit_requested.emit()


func _on_sub_screen_closed() -> void:
	_show_only(_main_panel)
	_new_game_button.grab_focus.call_deferred()
