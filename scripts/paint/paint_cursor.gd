class_name PaintCursor
extends Control
## The brush under the mouse while painting: a thin ring exactly as wide as the paint it
## leaves, with a dot of the paint colour in its middle. The fill tool shows a small cross.
## Purely visual, it never takes the mouse.

const RING_WIDTH := 2.0
const RING_COLOR := Color(1.0, 1.0, 1.0, 0.9)
## A darker ring just outside the white one keeps the outline readable on light paint.
## Drawn under the white ring on both sides of it, so the ring reads on light and dark paint.
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.8)
const SHADOW_WIDTH := 4.5
const SEGMENTS := 48
const DOT_RADIUS := 3.0
## White then dark rings round the centre dot, so a brush colour on paint of the same
## colour (red on red) still shows.
const DOT_LIGHT_RIM := 1.5
const DOT_DARK_RIM := 1.5
const CROSS_ARM := 7.0
const MIN_RADIUS := 2.0

## Ring radius in pixels.
var radius: float = 10.0
## Ring centre in this control's coordinates.
var at: Vector2 = Vector2.ZERO
## Colour of the centre dot.
var tint: Color = Color.WHITE
## Edge round the centre dot.
var dot_outline_color: Color = Color(0.03, 0.03, 0.05)
## Show a cross (fill tool) instead of the ring.
var cross: bool = false


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## Shows the cursor at [param position_px] with a ring of [param radius_px].
func show_at(position_px: Vector2, radius_px: float, color: Color, as_cross: bool) -> void:
	at = position_px
	radius = maxf(radius_px, MIN_RADIUS)
	tint = color
	cross = as_cross
	visible = true
	queue_redraw()


func _draw() -> void:
	if cross:
		for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			draw_line(at - axis * CROSS_ARM, at + axis * CROSS_ARM, SHADOW_COLOR, SHADOW_WIDTH, true)
			draw_line(at - axis * CROSS_ARM, at + axis * CROSS_ARM, RING_COLOR, RING_WIDTH, true)
		_draw_dot()
		return
	draw_arc(at, radius, 0.0, TAU, SEGMENTS, SHADOW_COLOR, SHADOW_WIDTH, true)
	draw_arc(at, radius, 0.0, TAU, SEGMENTS, RING_COLOR, RING_WIDTH, true)
	_draw_dot()


func _draw_dot() -> void:
	draw_circle(at, DOT_RADIUS + DOT_LIGHT_RIM + DOT_DARK_RIM, dot_outline_color, true, -1.0, true)
	draw_circle(at, DOT_RADIUS + DOT_LIGHT_RIM, RING_COLOR, true, -1.0, true)
	draw_circle(at, DOT_RADIUS, tint, true, -1.0, true)
