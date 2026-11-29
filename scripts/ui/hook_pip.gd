class_name HookPip
extends ColorRect
## One grapple hook's light on the HUD's top strip: a chunky jewel set in a dark bezel, so it
## reads at a glance.
##
## The [Hud] only sets [member ColorRect.color] (its hook colours); the pip draws itself from
## that. A bright colour is [member lit]: the face gets a strong highlight and a soft glow
## spills round it. A dark colour is a dim, sunken socket. The bezel covers the whole rect,
## so the plain [ColorRect] fill underneath never shows.

## A colour at least this bright (luminance) is lit.
const LIT_LUMINANCE := 0.45
## Dark bezel round the jewel: width (px) and colour.
const BEZEL_PIXELS := 2.0
const BEZEL_COLOR := Color(0.06, 0.04, 0.025, 1.0)
## Corner rounding of the jewel's face (px).
const FACE_RADIUS := 3.0
## The face's top highlight: share of the height and its strength (lit / dim).
const HIGHLIGHT_SHARE := 0.4
const HIGHLIGHT_LIT := 0.5
const HIGHLIGHT_DIM := 0.1
## Lower face shade: share of the height and its strength.
const SHADE_SHARE := 0.3
const SHADE_ALPHA := 0.3
## Glow round a lit pip: its colour (warmer than the face, so it shows on the silver strip),
## rings outward this many px apart, with these alphas.
const GLOW_COLOR := Color(1.0, 0.62, 0.16, 1.0)
const GLOW_STEP := 2.0
const GLOW_ALPHAS: PackedFloat32Array = [0.6, 0.34, 0.17, 0.06]
## Points per rounded corner.
const CORNER_POINTS := 4

## True while the pip's colour is bright (the hook is ready); it glows.
var lit: bool:
	get:
		return color.get_luminance() >= LIT_LUMINANCE


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if lit:
		# Widest ring first; the rings stack, so the glow thickens toward the pip.
		for ring: int in range(GLOW_ALPHAS.size() - 1, -1, -1):
			var grow := GLOW_STEP * float(ring + 1)
			_fill_rounded(rect.grow(grow), grow + FACE_RADIUS,
				Color(GLOW_COLOR, GLOW_ALPHAS[ring]))
	draw_rect(rect, BEZEL_COLOR)
	var face := rect.grow(-BEZEL_PIXELS)
	_fill_rounded(face, FACE_RADIUS, color)
	var low := face.grow_side(SIDE_TOP, -face.size.y * (1.0 - SHADE_SHARE))
	_fill_rounded(low, FACE_RADIUS, Color(Color.BLACK, SHADE_ALPHA))
	var shine := face.grow_side(SIDE_BOTTOM, -face.size.y * (1.0 - HIGHLIGHT_SHARE)) \
		.grow_individual(-BEZEL_PIXELS, 0.0, -BEZEL_PIXELS, 0.0)
	_fill_rounded(shine, FACE_RADIUS, Color(Color.WHITE, HIGHLIGHT_LIT if lit else HIGHLIGHT_DIM))


## [param rect] filled with [param fill], its corners rounded by [param radius] px.
func _fill_rounded(rect: Rect2, radius: float, fill: Color) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var round_px := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var centres: Array[Vector2] = [
		rect.end - Vector2(round_px, round_px),
		Vector2(rect.position.x + round_px, rect.end.y - round_px),
		rect.position + Vector2(round_px, round_px),
		Vector2(rect.end.x - round_px, rect.position.y + round_px),
	]
	var points := PackedVector2Array()
	for corner: int in centres.size():
		for step: int in CORNER_POINTS + 1:
			var angle := (float(corner) + float(step) / float(CORNER_POINTS)) * PI * 0.5
			points.append(centres[corner] + Vector2(cos(angle), sin(angle)) * round_px)
	draw_colored_polygon(points, fill)
