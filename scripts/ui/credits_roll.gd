class_name CreditsRoll
extends Control
## The credits rolling up at the very end of the game (GDD: "Credits roll"), over the levels.
##
## [method roll] fades the black in, then the levels fade in behind the words, flown through
## one after another in the order they are played (the main menu's [MenuLivePan], under a
## dark shade), while [GameCredits] scrolls from below the screen until the last line has
## gone off the top; then [signal finished] is emitted. Holding the advance key or
## the left mouse button speeds it up [member fast_factor] times.

## The last line has scrolled away.
signal finished
## The levels behind the words started showing the level art at [param path].
signal live_pan_ready(path: String)

const ADVANCE_ACTION := &"ui_accept"
const LIVE_PAN_SCENE := preload("res://scenes/ui/menu_live_pan.tscn")
## The level art behind the credits, in the order the levels are played.
const LEVEL_ART: PackedStringArray = [
	"res://Assets/Levels/intro level.tscn",
	"res://Assets/Levels/level 1.tscn",
	"res://Assets/Levels/level 2.tscn",
	"res://Assets/Levels/level 3.tscn",
	"res://Assets/Levels/level 4.tscn",
	"res://Assets/Levels/level 5.tscn",
	"res://Assets/Levels/level 6.tscn",
	"res://Assets/Levels/level 7.tscn",
	"res://Assets/Levels/level 8.tscn",
]
## How dark the shade over the levels is, so the words stay readable.
const SHADE_ALPHA := 0.5
const TITLE_SIZE := 64
const HEADING_SIZE := 30
const NAME_SIZE := 24
const LINE_GAP := 10

## Pixels per second the credits rise.
@export var scroll_speed: float = 45.0
## Seconds each level is shown behind the credits.
@export var seconds_per_level: float = 7.0
## How much faster they rise while the advance key is held.
@export var fast_factor: float = 5.0
## Seconds the black takes to come in.
@export var fade_in_seconds: float = 1.5

## True while the credits are rolling.
var rolling: bool = false
## How far the credits have risen (px).
var travelled: float = 0.0

var _column: VBoxContainer = null
var _black: ColorRect = null
var _shade: ColorRect = null
## The levels flying by behind the words (made when the roll starts).
var live_pan: MenuLivePan = null
var _done: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	visible = false
	_black = _cover("Black", Color.BLACK)
	_shade = _cover("Shade", Color(0.0, 0.0, 0.0, SHADE_ALPHA))
	_column = VBoxContainer.new()
	_column.name = "Column"
	_column.add_theme_constant_override("separation", LINE_GAP)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	_fill()


func _process(delta: float) -> void:
	if not rolling:
		return
	var fast := Input.is_action_pressed(ADVANCE_ACTION) \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	travelled += scroll_speed * delta * (fast_factor if fast else 1.0)
	_place()
	if _column.position.y + _column.size.y < 0.0 and not _done:
		_done = true
		rolling = false
		finished.emit()


## Shows the black and starts the credits rising from below the screen.
func roll() -> void:
	visible = true
	modulate.a = 0.0
	travelled = 0.0
	_done = false
	_place()
	create_tween().tween_property(self, "modulate:a", 1.0, fade_in_seconds)
	_start_levels()
	rolling = true


func _start_levels() -> void:
	if live_pan != null:
		return
	live_pan = LIVE_PAN_SCENE.instantiate() as MenuLivePan
	live_pan.name = "Levels"
	live_pan.seconds_per_level = seconds_per_level
	live_pan.fade_color = Color.BLACK
	live_pan.level_paths = LEVEL_ART
	live_pan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	live_pan.modulate.a = 0.0
	live_pan.level_loaded.connect(live_pan_ready.emit)
	add_child(live_pan)
	move_child(live_pan, _black.get_index() + 1)
	live_pan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	create_tween().tween_property(live_pan, "modulate:a", 1.0, fade_in_seconds) \
		.set_delay(fade_in_seconds)


func _cover(cover_name: String, colour: Color) -> ColorRect:
	var cover := ColorRect.new()
	cover.name = cover_name
	cover.color = colour
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cover)
	return cover


func _place() -> void:
	_column.size = Vector2(size.x, _column.get_combined_minimum_size().y)
	_column.position = Vector2(0.0, size.y - travelled)


func _fill() -> void:
	_column.add_child(_line(GameCredits.TITLE, TITLE_SIZE, FontLibrary.title_font(),
		Color(1.0, 0.95, 0.82)))
	for line: String in [GameCredits.AUTHOR, GameCredits.ENGINE]:
		_column.add_child(_line(line, NAME_SIZE, FontLibrary.ui_font(), Color(0.92, 0.92, 0.92)))
	_column.add_child(_gap(40))
	for section: Array in GameCredits.SECTIONS:
		_column.add_child(_line(String(section[0]), HEADING_SIZE, FontLibrary.title_font(),
			Color(1.0, 0.86, 0.55)))
		for index: int in range(1, section.size()):
			_column.add_child(_line(String(section[index]), NAME_SIZE, FontLibrary.ui_font(),
				Color(0.92, 0.92, 0.92)))
		_column.add_child(_gap(24))
	_column.add_child(_gap(60))
	_column.add_child(_line(GameCredits.THANKS, HEADING_SIZE, FontLibrary.title_font(),
		Color.WHITE))


static func _line(text: String, font_size: int, font: Font, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	if font != null:
		label.add_theme_font_override("font", font)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, height)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap
