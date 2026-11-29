class_name BailSlice
extends Control
## The bail read-out (Chrome Halo look): "BAILED!" slams in, the points the combo would have
## paid show under it, a bright slash cuts them in two, the halves slide apart and fade, and
## the points it really paid (a quarter, [constant ComboTracker.UNCLEAN_LANDING_FACTOR]) pop
## in where they were.
##
## Built in code by the [ComboPopup]; [method play] runs it once, [signal finished] fires when
## it has faded out. The number is cut with two masked copies split along a line slanted by
## [member cut_degrees]. [member title_text], [member old_text] and [member new_text] are what it
## shows (tests read them).

## The whole read-out has faded out.
signal finished

const TITLE_TEXT := "Bailed!"
## Layout (px, local): where the number's centre sits; HALF_SIZE.x is the read-out's width.
const NUMBER_CENTRE := Vector2(130.0, 92.0)
const HALF_SIZE := Vector2(320.0, 40.0)
## Size of each half's mask (the number is centred in it).
const MASK_SIZE := Vector2(320.0, 120.0)
const NUMBER_HEIGHT := 56.0
const TITLE_HEIGHT := 52.0

## Seconds: the title slam (then a short shake), when the old number shows after it, the
## slash, the split, the hold, the fade out.
@export var slam_seconds: float = 0.2
@export var old_at: float = 0.16
@export var slash_at: float = 0.62
@export var slash_seconds: float = 0.22
@export var split_seconds: float = 0.45
@export var hold_seconds: float = 0.75
@export var fade_seconds: float = 0.35
## Tilt of the cut (degrees) and how far (px) the halves slide apart.
@export var cut_degrees: float = -11.0
@export var split_distance: float = 42.0
@export var title_color: Color = Color(1.0, 0.42, 0.36, 1.0)
@export var old_color: Color = Color(0.92, 0.94, 1.0, 1.0)
@export var slash_color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var title_size: int = 44
@export var number_size: int = 38
@export var points_format: String = "+%d"

## What it shows: the title, the full points (cut) and the points paid.
var title_text: String = ""
var old_text: String = ""
var new_text: String = ""
## True from [method play] until [signal finished].
var playing: bool = false
## How many times it has played (tests).
var play_count: int = 0

var _title: Label = null
var _halves: Array[Control] = []
var _new: Label = null
## 0..1 progress of the slash across the number; < 0 hides it.
var _slash: float = -1.0
var _tween: Tween = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(HALF_SIZE.x, NUMBER_CENTRE.y + NUMBER_HEIGHT)
	_title = _label(title_size, true, 4)
	_title.add_theme_color_override("font_color", title_color)
	_title.uppercase = true
	_title.size = Vector2(HALF_SIZE.x, TITLE_HEIGHT)
	_title.position = Vector2(NUMBER_CENTRE.x - HALF_SIZE.x * 0.5, 0.0)
	_title.pivot_offset = _title.size * 0.5
	add_child(_title)
	for top: bool in [true, false]:
		_halves.append(_cut_half(top))
	_new = _label(number_size + 8, true, 3)
	_new.size = Vector2(HALF_SIZE.x, NUMBER_HEIGHT)
	_new.position = NUMBER_CENTRE - _new.size * 0.5
	_new.pivot_offset = _new.size * 0.5
	add_child(_new)
	_reset()


func _draw() -> void:
	if _slash < 0.0:
		return
	# A bright line sweeping along the cut, thick in the middle of its run, with a glow.
	var along := Vector2.RIGHT.rotated(deg_to_rad(cut_degrees))
	var reach := 78.0
	var from := NUMBER_CENTRE - along * reach
	var to := from + along * reach * 2.0 * _slash
	var fade := 1.0 - smoothstep(0.7, 1.0, _slash)
	draw_line(from, to, Color(title_color, 0.45 * fade), 12.0, true)
	draw_line(from, to, Color(slash_color, fade), 3.5, true)
	draw_circle(to, 5.0, Color(slash_color, fade))


## Runs the read-out once: [param full] the points before the bail, [param paid] after.
## With no points it only shows the title.
func play(full: int, paid: int) -> void:
	title_text = TITLE_TEXT
	old_text = points_format % full if full > 0 else ""
	new_text = points_format % paid if full > 0 else ""
	_title.text = title_text
	for half in _halves:
		(half.get_child(0) as Label).text = old_text
	_new.text = new_text
	_reset()
	visible = true
	playing = true
	play_count += 1
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	# The title slams in and gives a little shake.
	_tween.tween_property(_title, "modulate:a", 1.0, slam_seconds * 0.5)
	_tween.parallel().tween_property(_title, "scale", Vector2.ONE, slam_seconds) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var home := _title.position
	for i: int in 4:
		var kick := Vector2(6.0 if i % 2 == 0 else -6.0, 0.0) * (1.0 - i * 0.22)
		_tween.tween_property(_title, "position", home + kick, 0.035)
	_tween.tween_property(_title, "position", home, 0.035)
	var finish := slam_seconds + 0.18
	if not old_text.is_empty():
		_tween.tween_property(_halves[0], "modulate:a", 1.0, 0.14)
		_tween.parallel().tween_property(_halves[1], "modulate:a", 1.0, 0.14)
		_tween.tween_interval(maxf(slash_at - old_at - 0.14, 0.0))
		_tween.tween_method(_set_slash, 0.0, 1.0, slash_seconds)
		# Split: the top half up and back along the cut, the bottom down and on; both fade.
		var along := Vector2.RIGHT.rotated(deg_to_rad(cut_degrees))
		var normal := along.orthogonal()
		var top := _halves[0]
		var bottom := _halves[1]
		_tween.tween_property(top, "position",
			top.position + (normal * 1.0 - along * 0.6) * split_distance, split_seconds) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.parallel().tween_property(top, "rotation", top.rotation - 0.18, split_seconds)
		_tween.parallel().tween_property(bottom, "position",
			bottom.position + (-normal * 1.0 + along * 0.6) * split_distance, split_seconds) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.parallel().tween_property(bottom, "rotation", bottom.rotation + 0.14,
			split_seconds)
		for half in _halves:
			_tween.parallel().tween_property(half, "modulate:a", 0.0, split_seconds) \
				.set_ease(Tween.EASE_IN)
		# The points really paid pop in where the old ones were.
		_tween.parallel().tween_property(_new, "modulate:a", 1.0, 0.12) \
			.set_delay(split_seconds * 0.6)
		_tween.parallel().tween_property(_new, "scale", Vector2.ONE, 0.28) \
			.set_delay(split_seconds * 0.6).set_trans(Tween.TRANS_BACK) \
			.set_ease(Tween.EASE_OUT)
		finish = 0.0
	_tween.tween_interval(hold_seconds + finish)
	_tween.tween_property(self, "modulate:a", 0.0, fade_seconds)
	_tween.parallel().tween_property(self, "position:y", position.y - 18.0, fade_seconds)
	_tween.tween_callback(_done)


## Seconds [method play] runs from start to [signal finished] (with points).
func duration() -> float:
	return slash_at + slash_seconds + split_seconds + hold_seconds + fade_seconds + 0.2


## Stops it at once and hides it.
func stop() -> void:
	if _tween != null:
		_tween.kill()
	_reset()
	if playing:
		playing = false
		finished.emit()


func _done() -> void:
	_reset()
	playing = false
	finished.emit()


func _reset() -> void:
	visible = false
	modulate.a = 1.0
	_slash = -1.0
	queue_redraw()
	_title.modulate.a = 0.0
	_title.scale = Vector2.ONE * 1.7
	_new.modulate.a = 0.0
	_new.scale = Vector2.ONE * 1.6
	for i: int in _halves.size():
		_place_half(_halves[i], i == 0)


func _set_slash(value: float) -> void:
	_slash = value
	queue_redraw()


## One half of the cut number: a mask ([code]clip_children[/code]) drawing the part of a box
## above (or below) the slanted cut through the number's centre, holding a level copy of the
## number. (A tilted [code]clip_contents[/code] box does not clip in the Compatibility
## renderer; a drawn mask does.)
func _cut_half(top: bool) -> Control:
	var mask := Control.new()
	mask.name = "TopHalf" if top else "BottomHalf"
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.size = MASK_SIZE
	mask.pivot_offset = MASK_SIZE * 0.5
	mask.draw.connect(_draw_mask.bind(mask, top))
	var number := _label(number_size, false, 2)
	number.add_theme_color_override("font_color", old_color)
	number.size = Vector2(MASK_SIZE.x, NUMBER_HEIGHT)
	number.position = Vector2(0.0, (MASK_SIZE.y - NUMBER_HEIGHT) * 0.5)
	mask.add_child(number)
	add_child(mask)
	return mask


func _draw_mask(mask: Control, top: bool) -> void:
	var centre := MASK_SIZE * 0.5
	var slope := tan(deg_to_rad(cut_degrees))
	var left := Vector2(0.0, centre.y - centre.x * slope)
	var right := Vector2(MASK_SIZE.x, centre.y + (MASK_SIZE.x - centre.x) * slope)
	var points := PackedVector2Array([Vector2.ZERO, Vector2(MASK_SIZE.x, 0.0), right, left]) \
		if top else PackedVector2Array([left, right, MASK_SIZE, Vector2(0.0, MASK_SIZE.y)])
	mask.draw_colored_polygon(points, Color.WHITE)


func _place_half(mask: Control, _top: bool) -> void:
	mask.position = NUMBER_CENTRE - MASK_SIZE * 0.5
	mask.rotation = 0.0
	mask.modulate.a = 0.0


func _label(font_size: int, gold: bool, depth: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FontLibrary.ui_font(900))
	label.add_theme_font_size_override("font_size", font_size)
	ChromeKit.chrome_label(label, gold, depth, 3)
	return label
