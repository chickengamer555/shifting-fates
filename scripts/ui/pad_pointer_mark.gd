class_name PadPointerMark
extends Control
## The controller's pointer on a mouse screen ([PadPointer]): a white arrow with a thick dark
## outline, its tip at [member at]. Light fill on a dark edge reads on any colour (red paint
## included). Purely visual, it never takes the mouse.

## Arrow outline, tip at the origin, in pixels before [constant SCALE].
const SHAPE: PackedVector2Array = [Vector2(0, 0), Vector2(0, 21), Vector2(5, 16.5),
		Vector2(8.5, 24.5), Vector2(12, 23), Vector2(8.5, 15), Vector2(15, 15)]
const SCALE := 1.7
const OUTLINE_WIDTH := 5.0

## Tip of the arrow, in this control's coordinates (viewport pixels).
var at: Vector2 = Vector2.ZERO
## Arrow fill.
var fill_color: Color = Color(1.0, 1.0, 1.0)
## Arrow edge.
var outline_color: Color = Color(0.03, 0.03, 0.05)


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	var points := PackedVector2Array()
	for point in SHAPE:
		points.append(at + point * SCALE)
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, outline_color, OUTLINE_WIDTH, true)
	draw_colored_polygon(points, fill_color)
	draw_polyline(closed, outline_color, 1.5, true)
