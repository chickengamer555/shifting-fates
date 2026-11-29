class_name DashPip
extends Control
## The shift dash's charge, a small chrome pill just under the crosshair (Chrome Halo look).
##
## [member fill] (0..1) is how far the dash has recharged; the [Hud] sets it every frame from
## the [ShiftPhase]. A dark sunken pill holds a bar that grows out from the middle while it
## recharges (dim silver) and turns gold chrome once the dash is ready. When it fills a glint
## sweeps across it and a gold outline swells out and fades; when a dash empties it, it
## flashes white for a moment. Lines carry the same soft dark under-stroke as the crosshair.

## Pill size (px) and how far below the control's centre it sits.
@export var pill_size: Vector2 = Vector2(38.0, 6.0)
## Seconds the "ready" pulse and glint last, and the "spent" flash.
@export var ready_seconds: float = 0.42
@export var spent_seconds: float = 0.18
@export var under_color: Color = Color(0.0, 0.0, 0.0, 0.6)
@export var track_color: Color = Color(0.09, 0.12, 0.18, 0.85)
@export var charging_color: Color = Color(0.82, 0.86, 0.92, 0.75)
@export var gold_light: Color = Color("#fff1c4")
@export var gold: Color = Color("#f1d48e")
@export var gold_dark: Color = Color("#9a6a2c")

## How far the dash has recharged (1 = ready).
var fill: float = 1.0:
	set(value):
		value = clampf(value, 0.0, 1.0)
		if value >= 1.0 and fill < 1.0:
			_ready_left = ready_seconds
		elif value < fill - 0.5:
			_spent_left = spent_seconds
		if not is_equal_approx(fill, value):
			fill = value
			queue_redraw()

var _ready_left: float = 0.0
var _spent_left: float = 0.0


func _process(delta: float) -> void:
	if _ready_left > 0.0 or _spent_left > 0.0:
		_ready_left = maxf(_ready_left - delta, 0.0)
		_spent_left = maxf(_spent_left - delta, 0.0)
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(size * 0.5 - pill_size * 0.5, pill_size)
	_pill(rect.grow(1.5), under_color)
	_pill(rect, track_color)
	var ready := fill >= 1.0
	if fill > 0.0:
		var width := maxf(rect.size.x * fill, rect.size.y)
		var bar := Rect2(rect.get_center() - Vector2(width, rect.size.y) * 0.5,
			Vector2(width, rect.size.y))
		if ready:
			_chrome_bar(bar)
		else:
			_pill(bar, charging_color)
	if _spent_left > 0.0:
		var flash := _spent_left / spent_seconds
		_pill(rect.grow(1.0), Color(1.0, 1.0, 1.0, 0.85 * flash))
	if _ready_left > 0.0:
		var t := 1.0 - _ready_left / ready_seconds
		# Glint: a white sliver sweeping left to right.
		var x := lerpf(rect.position.x, rect.end.x, t)
		draw_line(Vector2(x - 2.0, rect.end.y), Vector2(x + 2.0, rect.position.y),
			Color(1.0, 1.0, 1.0, 1.0 - t), 2.0, true)
		# Pulse: a gold outline swelling out and fading.
		var grow := lerpf(1.0, 7.0, t)
		_outline(rect.grow(grow), Color(gold, (1.0 - t) * 0.9), 1.5)


## Gold chrome: light top half, dark lower edge, a bright line along the top.
func _chrome_bar(bar: Rect2) -> void:
	_pill(bar, gold_dark)
	var top := Rect2(bar.position, Vector2(bar.size.x, bar.size.y * 0.62))
	_pill(top, gold)
	var inset := bar.size.y * 0.5
	draw_line(bar.position + Vector2(inset, 1.0), Vector2(bar.end.x - inset, bar.position.y + 1.0),
		gold_light, 1.0, true)


func _pill(rect: Rect2, colour: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(int(ceil(rect.size.y * 0.5)))
	box.anti_aliasing = true
	draw_style_box(box, rect)


func _outline(rect: Rect2, colour: Color, width: float) -> void:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = colour
	box.set_border_width_all(int(ceil(width)))
	box.set_corner_radius_all(int(ceil(rect.size.y * 0.5)))
	box.anti_aliasing = true
	draw_style_box(box, rect)
