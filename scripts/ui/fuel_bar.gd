class_name FuelBar
extends ProgressBar
## The rocket boost's fuel on the HUD's top strip: a chunky gold bar set in a dark bezel,
## glowing once it is full.
##
## The [Hud] only sets [member Range.value] (fuel, 0 to 1). While the bar is full it swaps its
## fill for [member full_fill] (brighter) and a warm glow spills round it ([member glowing]);
## otherwise it shows its normal fill.

## Fill shown while the bar is full (brighter).
@export var full_fill: StyleBox = null
## Fuel at or above this share of [member Range.max_value] counts as full.
@export_range(0.0, 1.0) var full_share: float = 0.999
## Dark bezel drawn round the bar (px) so it stands out on the silver strip, and its colour.
@export var bezel_pixels: float = 2.0
@export var bezel_color: Color = Color(0.06, 0.04, 0.025, 1.0)
## Glow round the full bar: its colour, rings this many px apart, and each ring's alpha.
@export var glow_color: Color = Color(1.0, 0.62, 0.16, 1.0)
@export var glow_step: float = 2.0
@export var glow_alphas: PackedFloat32Array = [0.55, 0.32, 0.16, 0.06]

## True while the bar is full and glowing.
var glowing: bool = false

## The normal fill style, from the theme overrides when the bar enters the tree.
var _normal_fill: StyleBox = null


func _ready() -> void:
	_normal_fill = get_theme_stylebox("fill")
	value_changed.connect(_on_value_changed)
	_on_value_changed(value)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if glowing:
		var reach := bezel_pixels
		for alpha: float in glow_alphas:
			reach += glow_step
			draw_rect(rect.grow(reach - glow_step * 0.5), Color(glow_color, alpha), false,
				glow_step)
	draw_rect(rect.grow(bezel_pixels * 0.5), bezel_color, false, bezel_pixels)


func _on_value_changed(new_value: float) -> void:
	var full := new_value >= max_value * full_share
	if full != glowing:
		queue_redraw()
	glowing = full
	if glowing and full_fill != null:
		add_theme_stylebox_override("fill", full_fill)
	elif _normal_fill != null:
		add_theme_stylebox_override("fill", _normal_fill)
