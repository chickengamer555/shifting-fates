class_name LoadingBar
extends Control
## The run's loading bar (user 2026-11-29: build the game in the opening "with loading bar"):
## a chrome "Loading" caption over a thin gold bar, low on the screen, shown while the game
## flow builds every level up front in the opening's darkness or under the cover before a
## level ([GameFlow]). It fades in, eases towards each new count and fades out at the end.

const THEME := preload("res://scenes/ui/themes/menu_theme.tres")
const GOLD_STRIP := preload("res://scenes/ui/themes/chrome/gold_strip.png")
## The bar's size (px) and its distance from the bottom of the screen.
const BAR_SIZE := Vector2(300.0, 5.0)
const BOTTOM_MARGIN := 92.0
## Gap (px) between the caption and the bar.
const CAPTION_GAP := 12.0
const CAPTION_SIZE := 17
const TRACK_COLOR := Color(0.06, 0.07, 0.09, 0.9)
const TRACK_EDGE := Color(0.49, 0.52, 0.57, 0.55)
const FADE_SECONDS := 0.4
## How fast the fill eases towards the count (fraction of the gap per second).
const EASE_RATE := 6.0

## The fill shown, 0..1, easing towards [member target].
var shown: float = 0.0
## The fill the last count asked for, 0..1.
var target: float = 0.0

var _track: Panel = null
var _fill: TextureRect = null
var _caption: Label = null
var _fading_out: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = THEME
	modulate.a = 0.0
	_caption = Label.new()
	_caption.name = "Caption"
	_caption.text = "LOADING"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override(&"font_size", CAPTION_SIZE)
	_caption.add_theme_constant_override(&"letter_spacing", 4)
	ChromeKit.chrome_label(_caption, false, 2, 2)
	add_child(_caption)
	_track = Panel.new()
	_track.name = "Track"
	var style := StyleBoxFlat.new()
	style.bg_color = TRACK_COLOR
	style.border_color = TRACK_EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	_track.add_theme_stylebox_override(&"panel", style)
	add_child(_track)
	_fill = TextureRect.new()
	_fill.name = "Fill"
	_fill.texture = GOLD_STRIP
	_fill.stretch_mode = TextureRect.STRETCH_SCALE
	_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_track.add_child(_fill)
	_layout()
	resized.connect(_layout)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, FADE_SECONDS)


## Shows [param done] of [param total] built.
func show_progress(done: int, total: int) -> void:
	target = clampf(float(done) / float(maxi(total, 1)), 0.0, 1.0)


## Fills the bar, fades out and frees itself.
func finish() -> void:
	if _fading_out:
		return
	_fading_out = true
	target = 1.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
	tween.tween_callback(queue_free)


func _process(delta: float) -> void:
	shown = move_toward(shown, target, maxf(target - shown, 0.02) * EASE_RATE * delta)
	if _fill != null:
		_fill.size = Vector2(maxf(BAR_SIZE.x * shown - 2.0, 0.0), BAR_SIZE.y - 2.0)


func _layout() -> void:
	if _track == null:
		return
	var screen := size
	var bar_top := screen.y - BOTTOM_MARGIN
	_track.position = Vector2((screen.x - BAR_SIZE.x) * 0.5, bar_top)
	_track.size = BAR_SIZE
	_fill.position = Vector2(1.0, 1.0)
	var caption_height := _caption.get_combined_minimum_size().y
	_caption.position = Vector2(0.0, bar_top - CAPTION_GAP - caption_height)
	_caption.size = Vector2(screen.x, caption_height)
