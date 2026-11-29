class_name PortalBanner
extends Control
## The gold "PORTAL UNLOCKED" announcement across the top of the screen, just under the HUD's
## strip.
##
## [method announce] fades it in, sweeps a band of white light through the gold letters
## (the gods' text style), holds and fades out. Fine rules of gold run out to either side.
## Builds its own label, so it needs no scene; the [LevelController] mounts it in its UI layer.

const DEFAULT_TEXT := "PORTAL UNLOCKED"
## Distance (px) from the top of the screen, below the HUD's top strip.
const TOP_OFFSET := 84.0
const HEIGHT := 64.0
const FONT_SIZE := 40
const LETTER_SPACING := 8
const GOLD := Color(1.0, 0.84, 0.46)
const OUTLINE := Color(0.16, 0.07, 0.0, 0.85)
const OUTLINE_SIZE := 10
## The rules beside the text: gap to the letters, length and thickness (px).
const RULE_GAP := 28.0
const RULE_LENGTH := 220.0
const RULE_WIDTH := 2.0
const SHADER_CODE := """
shader_type canvas_item;
uniform float sweep = -1.0;
uniform float band = 90.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float d = abs(FRAGCOORD.x - sweep);
	float light = smoothstep(band, 0.0, d);
	c.rgb = mix(c.rgb, vec3(1.0), light * 0.85 * step(0.5, c.a));
	COLOR = c;
}
"""

## Seconds to fade in, to hold and to fade out.
@export var fade_in_seconds: float = 0.35
@export var hold_seconds: float = 2.0
@export var fade_out_seconds: float = 0.6
## Seconds the light takes to sweep across the letters (it sweeps twice).
@export var sweep_seconds: float = 0.9

## What the banner says.
var text: String = DEFAULT_TEXT:
	set(value):
		text = value
		if _label != null:
			_label.text = value

var _label: Label = null
var _material: ShaderMaterial = null
var _tween: Tween = null
var _showing: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_top = TOP_OFFSET
	offset_bottom = TOP_OFFSET + HEIGHT
	resized.connect(queue_redraw)
	_label = Label.new()
	_label.name = "Text"
	_label.text = text
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var font := FontVariation.new()
	font.base_font = FontLibrary.title_font()
	font.spacing_glyph = LETTER_SPACING
	_label.add_theme_font_override("font", font)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", GOLD)
	_label.add_theme_color_override("font_outline_color", OUTLINE)
	_label.add_theme_constant_override("outline_size", OUTLINE_SIZE)
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	_label.material = _material
	add_child(_label)
	modulate.a = 0.0
	visible = false


func _draw() -> void:
	if _label == null:
		return
	var font := _label.get_theme_font("font")
	var half := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x * 0.5
	var centre := size * 0.5
	for side: float in [-1.0, 1.0]:
		var inner := centre + Vector2(side * (half + RULE_GAP), 0.0)
		var outer := inner + Vector2(side * RULE_LENGTH, 0.0)
		var steps := 12
		for i: int in steps:
			var a := inner.lerp(outer, float(i) / steps)
			var b := inner.lerp(outer, float(i + 1) / steps)
			draw_line(a, b, Color(GOLD, 0.9 * (1.0 - float(i) / steps)), RULE_WIDTH, true)
		draw_circle(inner, RULE_WIDTH * 1.6, GOLD)


## Shows the banner saying [param message]: fade in, two sweeps of light, hold, fade out.
func announce(message: String = DEFAULT_TEXT) -> void:
	text = message
	queue_redraw()
	if _tween != null:
		_tween.kill()
	visible = true
	_showing = true
	modulate.a = 0.0
	var left := global_position.x - 120.0
	var right := global_position.x + size.x + 120.0
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, fade_in_seconds)
	_tween.parallel().tween_method(_set_sweep, left, right, sweep_seconds)
	_tween.tween_method(_set_sweep, left, right, sweep_seconds)
	_tween.tween_interval(maxf(hold_seconds - sweep_seconds, 0.0))
	_tween.tween_property(self, "modulate:a", 0.0, fade_out_seconds)
	_tween.tween_callback(_on_done)


## True from [method announce] until the banner has faded out.
func is_showing() -> bool:
	return _showing


## Seconds [method announce] keeps the banner up, fades included.
func total_seconds() -> float:
	return fade_in_seconds + sweep_seconds + maxf(hold_seconds, sweep_seconds) + fade_out_seconds


func _set_sweep(x: float) -> void:
	_material.set_shader_parameter(&"sweep", x)


func _on_done() -> void:
	_showing = false
	visible = false
