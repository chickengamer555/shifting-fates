class_name ChromeKit
extends RefCounted
## The game's "Chrome Halo" look: early-90s Bryce / Kai's Power Tools chrome. Text faces
## reflect a sky over a dark horizon over warm earth ([constant SKY_STOPS]), or gold for
## selected and precious things ([constant GOLD_STOPS]); a brown extrusion sits under them.
## Buttons are bevelled chrome plaques and the HUD is a chrome capsule bar.
## [br]Text is chromed by [code]chrome_text.gdshader[/code]: [method chrome_label] dresses a
## [Label] (white face, dark outline, brown extrusion, the shader) and keeps the shader's line
## metrics in step with the label. [DialogueText] feeds the same shader itself.
## [br]The plaque and bar pictures are drawn by [method plaque_image] and [method bar_image];
## [code]scripts/dev/chrome_texture_baker.gd[/code] bakes them into
## [constant TEXTURE_DIR] for the themes.

const SHADER := preload("res://scenes/ui/shaders/chrome_text.gdshader")
const TEXTURE_DIR := "res://scenes/ui/themes/chrome"

## Chrome text ramps, top of the capitals (0) to the baseline (1).
const SKY_STOPS: Dictionary[float, Color] = {
	0.0: Color("#ffffff"), 0.26: Color("#d6e7ff"), 0.46: Color("#7d9cc8"),
	0.49: Color("#1d1812"), 0.56: Color("#6b4a26"), 0.74: Color("#d8b27a"),
	0.92: Color("#fff3d6"), 1.0: Color("#ffffff"),
}
const GOLD_STOPS: Dictionary[float, Color] = {
	0.0: Color("#fffbe9"), 0.4: Color("#f6dc96"), 0.5: Color("#7a4a14"),
	0.66: Color("#e7b968"), 1.0: Color("#fff5d6"),
}
## Plaque and bar faces, top to bottom of the face.
const SILVER_PLAQUE_STOPS: Dictionary[float, Color] = {
	0.0: Color("#f4f7fb"), 0.46: Color("#b7c2d0"), 0.5: Color("#6c7686"),
	0.62: Color("#a9b4c2"), 1.0: Color("#e9eef4"),
}
const GOLD_PLAQUE_STOPS: Dictionary[float, Color] = {
	0.0: Color("#fffbe9"), 0.46: Color("#f1d48e"), 0.5: Color("#8a5a22"),
	0.62: Color("#d9ae63"), 1.0: Color("#fff4d0"),
}
## A switched-off plaque: dark gunmetal, so it never reads as lit.
const DARK_PLAQUE_STOPS: Dictionary[float, Color] = {
	0.0: Color("#5d6470"), 0.48: Color("#3d434d"), 0.5: Color("#22262d"), 1.0: Color("#353a43"),
}
## The settings slab: brushed silver, lighter at the top.
const SLAB_STOPS: Dictionary[float, Color] = {
	0.0: Color("#d3dae3"), 0.55: Color("#a7b2bf"), 1.0: Color("#8a96a5"),
}
## The menu slab: dark gunmetal chrome, a brighter sheen band near the top.
const DARK_SLAB_STOPS: Dictionary[float, Color] = {
	0.0: Color("#737d8d"), 0.08: Color("#4e5663"), 0.5: Color("#2f353f"), 1.0: Color("#1f232a"),
}
## Its bevel: a cool highlight on top, near-black under, and the drop.
const DARK_SLAB_EDGES: Array[Color] = [Color("#d4dce8"), Color("#0c0e12"), Color("#08090c")]
## The glass ball knob, from its highlight out to its rim.
const BALL_STOPS: Dictionary[float, Color] = {
	0.0: Color("#ffffff"), 0.22: Color("#d6e6ff"), 0.55: Color("#5a7aa8"), 0.88: Color("#0f1828"),
	1.0: Color("#0f1828"),
}
const GOLD_BALL_STOPS: Dictionary[float, Color] = {
	0.0: Color("#ffffff"), 0.2: Color("#fff2c0"), 0.5: Color("#e0a530"), 0.85: Color("#5a3008"),
	1.0: Color("#5a3008"),
}
const BAR_STOPS: Dictionary[float, Color] = {
	0.0: Color("#f2f5fa"), 0.45: Color("#aeb9c8"), 0.5: Color("#555f6e"),
	0.64: Color("#9aa6b6"), 1.0: Color("#dfe5ec"),
}
## Bevel edges and the solid drop under plaques: silver and gold.
const SILVER_EDGES: Array[Color] = [Color("#ffffff"), Color("#3c4452"), Color("#2b313c")]
const GOLD_EDGES: Array[Color] = [Color("#ffffff"), Color("#5a3410"), Color("#3a220c")]
const BAR_EDGES: Array[Color] = [Color("#ffffff"), Color("#333b48"), Color("#232831")]
const DARK_EDGES: Array[Color] = [Color("#7d8591"), Color("#15181d"), Color("#15181d")]

## Text dressing: the outline round the faces and the extrusion under them.
const OUTLINE_COLOR := Color("#1a1008")
const EXTRUDE_COLOR := Color(0.165, 0.11, 0.06, 0.95)
## Ink for text set ON chrome (plaques, the bar): dark navy with a light emboss under it.
const INK := Color("#16202f")
const GOLD_INK := Color("#2a1606")
const EMBOSS := Color(1.0, 1.0, 1.0, 0.75)
## Dark sunken pill behind chrome numbers on the bar.
const PILL_COLOR := Color("#0d1420")
## Capital height as a share of the ascent, for Cinzel and Inter alike.
const CAP_SHARE := 0.74

## Plaque picture size (px): face height, drop under it, corner radius.
const PLAQUE_WIDTH := 64
const PLAQUE_HEIGHT := 46
const PLAQUE_DROP := 5
const PLAQUE_RADIUS := 5
## Bar picture: a capsule this tall (radius = half), and its drop.
const BAR_WIDTH := 128
const BAR_HEIGHT := 56
const BAR_DROP := 6
## Bevel thickness (px) of the light top edge and dark bottom edge.
const BEVEL := 2
## Settings slab picture: size, corner radius, drop, and the screws in its corners (inset
## from the corner and radius, px).
const SLAB_SIZE := 96
const SLAB_RADIUS := 12
const SLAB_DROP := 8
const SCREW_INSET := 16
const SCREW_RADIUS := 7
## Glass ball knob diameter, and the toggle switch picture size (px).
const BALL_SIZE := 30
const TOGGLE_WIDTH := 70
const TOGGLE_HEIGHT := 32
## Dark groove colour (slider tracks, switch tracks, pills).
const GROOVE_COLOR := Color("#0d1420")

static var _ramps: Dictionary[bool, GradientTexture1D] = {}


## A new chrome material (sky, or gold when [param gold]) for one canvas item.
static func text_material(gold: bool = false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"ramp", ramp_texture(gold))
	return material


## The text ramp as a texture (shared).
static func ramp_texture(gold: bool = false) -> GradientTexture1D:
	if not _ramps.has(gold):
		var texture := GradientTexture1D.new()
		texture.gradient = gradient(GOLD_STOPS if gold else SKY_STOPS)
		texture.width = 256
		_ramps[gold] = texture
	return _ramps[gold]


static func gradient(stops: Dictionary[float, Color]) -> Gradient:
	var result := Gradient.new()
	result.offsets = PackedFloat32Array(stops.keys())
	result.colors = PackedColorArray(stops.values())
	return result


## Dresses [param label] as chrome: white face (a font colour override still tints it), dark
## outline [param outline] px, brown extrusion [param depth] px down-right, the chrome shader.
static func chrome_label(label: Label, gold: bool = false, depth: int = 3,
		outline: int = 2) -> void:
	if not label.has_theme_color_override("font_color"):
		label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_color_override("font_shadow_color", EXTRUDE_COLOR)
	label.add_theme_constant_override("shadow_offset_x", depth)
	label.add_theme_constant_override("shadow_offset_y", depth)
	label.add_theme_constant_override("shadow_outline_size", outline + 2)
	label.material = text_material(gold)
	var sync := sync_label.bind(label)
	if not label.draw.is_connected(sync):
		label.draw.connect(sync)
	sync_label(label)


## Text set on chrome (a plaque, the bar): ink with a light emboss line under it.
static func ink_label(label: Label, gold: bool = false) -> void:
	label.add_theme_color_override("font_color", GOLD_INK if gold else INK)
	label.add_theme_color_override("font_shadow_color", EMBOSS)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 0)
	label.add_theme_constant_override("outline_size", 0)


## Keeps the chrome shader's line metrics matched to where [param label] draws its lines.
static func sync_label(label: Label) -> void:
	var material := label.material as ShaderMaterial
	var font := label.get_theme_font("font")
	if material == null or font == null:
		return
	var font_size := label.get_theme_font_size("font_size")
	var spacing := float(label.get_theme_constant("line_spacing"))
	var pitch := font.get_height(font_size) + spacing
	var lines := maxi(label.get_visible_line_count(), 1)
	var total := pitch * lines - spacing
	var box := label.get_theme_stylebox("normal")
	var top := box.get_margin(SIDE_TOP) if box != null else 0.0
	var bottom := box.get_margin(SIDE_BOTTOM) if box != null else 0.0
	var room := label.size.y - top - bottom
	match label.vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER:
			top += floorf((room - total) * 0.5)
		VERTICAL_ALIGNMENT_BOTTOM:
			top += room - total
	set_metrics(material, top + font.get_ascent(font_size), pitch, font.get_ascent(font_size))


## Sets the shader's line metrics: first baseline, line pitch and ascent (px).
static func set_metrics(material: ShaderMaterial, first_baseline: float, pitch: float,
		ascent: float) -> void:
	material.set_shader_parameter(&"first_baseline", first_baseline)
	material.set_shader_parameter(&"line_height", pitch)
	material.set_shader_parameter(&"ascent", ascent)
	material.set_shader_parameter(&"cap_height", ascent * CAP_SHARE)


## The dark sunken pill chrome numbers sit in on the bar.
static func pill_style(radius: int = 14) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = PILL_COLOR
	box.set_corner_radius_all(radius)
	box.border_width_bottom = 1
	box.border_width_top = 2
	box.border_color = Color(0.0, 0.0, 0.0, 0.9)
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 1.0
	box.content_margin_bottom = 0.0
	return box


## A bevelled chrome plaque: [param height] px face plus a [param drop] px solid drop.
static func plaque_image(gold: bool, width: int = PLAQUE_WIDTH, height: int = PLAQUE_HEIGHT,
		drop: int = PLAQUE_DROP, radius: int = PLAQUE_RADIUS) -> Image:
	var stops := GOLD_PLAQUE_STOPS if gold else SILVER_PLAQUE_STOPS
	return _bevel_image(gradient(stops), GOLD_EDGES if gold else SILVER_EDGES, width, height,
		drop, radius)


## A switched-off plaque (a disabled button): dark gunmetal with a shallow drop.
static func dark_plaque_image() -> Image:
	return _bevel_image(gradient(DARK_PLAQUE_STOPS), DARK_EDGES, PLAQUE_WIDTH, PLAQUE_HEIGHT,
		PLAQUE_DROP, PLAQUE_RADIUS)


## The settings slab: brushed silver with a bevel, a drop and a screw in each corner, like the
## control panel of a 90s CD-ROM. Use it as a 9-patch with margins of
## [constant SCREW_INSET] * 2 so the screws stay in the corners.
static func slab_image() -> Image:
	return _slab(SLAB_STOPS, BAR_EDGES)


## The menu slab (settings, music player): the same slab in dark gunmetal chrome, so it reads
## as chrome while the light menu labels still stand out on it. 9-patch like [method slab_image].
static func dark_slab_image() -> Image:
	return _slab(DARK_SLAB_STOPS, DARK_SLAB_EDGES)


static func _slab(stops: Dictionary[float, Color], edges: Array[Color]) -> Image:
	var image := _bevel_image(gradient(stops), edges, SLAB_SIZE, SLAB_SIZE, SLAB_DROP,
		SLAB_RADIUS)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1994
	for y: int in range(BEVEL, SLAB_SIZE - BEVEL):
		var streak := rng.randf_range(-0.035, 0.035)
		for x: int in SLAB_SIZE:
			var colour := image.get_pixel(x, y)
			image.set_pixel(x, y, Color(colour.r + streak, colour.g + streak, colour.b + streak,
				colour.a))
	var far := SLAB_SIZE - SCREW_INSET
	for centre: Vector2 in [Vector2(SCREW_INSET, SCREW_INSET), Vector2(far, SCREW_INSET),
			Vector2(SCREW_INSET, far), Vector2(far, far)]:
		_draw_screw(image, centre)
	return image


## A glass ball knob (gold when [param gold]), transparent round it.
static func ball_image(gold: bool = false) -> Image:
	var image := Image.create(BALL_SIZE, BALL_SIZE, false, Image.FORMAT_RGBA8)
	_draw_ball(image, Vector2(BALL_SIZE, BALL_SIZE) * 0.5, BALL_SIZE * 0.5 - 1.0,
		gradient(GOLD_BALL_STOPS if gold else BALL_STOPS))
	return image


## A chrome toggle switch: a dark groove with a ball at its left end (off) or a glowing gold
## ball at its right end over a gold-lit groove (on).
static func toggle_image(on: bool) -> Image:
	var image := Image.create(TOGGLE_WIDTH, TOGGLE_HEIGHT, false, Image.FORMAT_RGBA8)
	var radius := TOGGLE_HEIGHT / 2
	var fill := gradient(GOLD_PLAQUE_STOPS)
	for y: int in TOGGLE_HEIGHT:
		for x: int in TOGGLE_WIDTH:
			var colour := GROOVE_COLOR
			if on:
				colour = fill.sample(float(y) / float(TOGGLE_HEIGHT - 1)).darkened(0.15)
			if y < 3:
				colour = colour.darkened(0.6)
			elif y >= TOGGLE_HEIGHT - 1:
				colour = Color(1.0, 1.0, 1.0, 0.8)
			colour.a *= _corner_alpha(x, y, TOGGLE_WIDTH, TOGGLE_HEIGHT, radius)
			image.set_pixel(x, y, colour)
	var ball_x := TOGGLE_WIDTH - radius if on else radius
	_draw_ball(image, Vector2(ball_x, radius), radius - 2.0,
		gradient(GOLD_BALL_STOPS if on else BALL_STOPS))
	return image


## The HUD's chrome capsule.
static func bar_image() -> Image:
	return _bevel_image(gradient(BAR_STOPS), BAR_EDGES, BAR_WIDTH, BAR_HEIGHT, BAR_DROP,
		BAR_HEIGHT / 2)


## A small vertical gold chrome strip (the goal bar's fill).
static func gold_strip_image(width: int = 8, height: int = 12) -> Image:
	return _bevel_image(gradient(GOLD_PLAQUE_STOPS), GOLD_EDGES, width, height, 0, 2)


static func _bevel_image(face: Gradient, edges: Array[Color], width: int, height: int,
		drop: int, radius: int) -> Image:
	var image := Image.create(width, height + drop, false, Image.FORMAT_RGBA8)
	var full := height + drop
	for y: int in full:
		for x: int in width:
			var colour := edges[2]
			if y < height:
				colour = face.sample(float(y) / float(maxi(height - 1, 1)))
				if y < BEVEL:
					colour = colour.lerp(edges[0], 0.85)
				elif y >= height - BEVEL:
					colour = colour.lerp(edges[1], 0.85)
				elif x < 1:
					colour = colour.lerp(edges[0], 0.4)
				elif x >= width - 1:
					colour = colour.lerp(edges[1], 0.5)
			colour.a = _corner_alpha(x, y, width, full, radius)
			image.set_pixel(x, y, colour)
	return image


## Paints a shaded glass ball of [param radius] at [param centre] over [param image].
static func _draw_ball(image: Image, centre: Vector2, radius: float, shade: Gradient) -> void:
	var light := centre + Vector2(-0.3, -0.38) * radius
	for y: int in image.get_height():
		for x: int in image.get_width():
			var point := Vector2(x + 0.5, y + 0.5)
			var cover := clampf(radius + 0.5 - point.distance_to(centre), 0.0, 1.0)
			if cover <= 0.0:
				continue
			var colour := shade.sample(clampf(point.distance_to(light) / (radius * 1.55), 0.0, 1.0))
			var under := image.get_pixel(x, y)
			image.set_pixel(x, y, under.blend(Color(colour, cover)))


## A chrome screw head with a slot, painted over [param image] at [param centre].
static func _draw_screw(image: Image, centre: Vector2) -> void:
	_draw_ball(image, centre + Vector2(0.0, 1.0), SCREW_RADIUS, gradient({
		0.0: Color("#3c4452"), 1.0: Color("#3c4452")}))
	_draw_ball(image, centre, SCREW_RADIUS, gradient(SILVER_PLAQUE_STOPS))
	for step: int in range(-SCREW_RADIUS + 2, SCREW_RADIUS - 1):
		var slot := Vector2i(centre + Vector2(step, step) * 0.7)
		image.set_pixelv(slot, Color("#2b313c"))


## 1 inside a rounded rect of [param radius], soft at the corner edge, 0 outside.
static func _corner_alpha(x: int, y: int, width: int, height: int, radius: int) -> float:
	if radius <= 0:
		return 1.0
	var r := float(radius)
	var cx := clampf(float(x) + 0.5, r, float(width) - r)
	var cy := clampf(float(y) + 0.5, r, float(height) - r)
	var distance := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
	return clampf(r + 0.5 - distance, 0.0, 1.0)
