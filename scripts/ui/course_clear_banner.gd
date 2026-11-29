class_name CourseClearBanner
extends Control
## The screen part of a [CourseClearFx]: an additive flash over the whole screen, a
## lens-flare streak across the middle in the course's colour, and "COURSE CLEAR" in gold
## chrome punching in over it (big, then settling with an overshoot), with the run's time
## under it in sky chrome. Holds for [constant HOLD_SECONDS], then fades and frees itself.
## Builds its own nodes, so it needs no scene.

const TITLE_TEXT := "COURSE CLEAR"
## Where the title sits (share of the screen's height, from the top).
const TITLE_HEIGHT := 0.34
const TITLE_SIZE := 92
const TIME_SIZE := 34
const TITLE_WEIGHT := 900
const TIME_WEIGHT := 800
const TITLE_SPACING := 6
## Room (px) for the title and the time line.
const BLOCK := Vector2(1100.0, 190.0)
## The screen flash: peak alpha and seconds to fade.
const FLASH_ALPHA := 0.55
const FLASH_SECONDS := 0.45
## The punch-in: starting scale and seconds to settle.
const PUNCH_FROM := 2.2
const PUNCH_SECONDS := 0.45
## The streak: its height (px) and seconds to open across the screen.
const STREAK_HEIGHT := 10.0
const STREAK_SECONDS := 0.35
const HOLD_SECONDS := 1.6
const FADE_SECONDS := 0.5
const HOT := Color(1.0, 0.97, 0.88)

## The course colour the streak wears.
var colour: Color = Color(1.0, 0.8, 0.3)
## The run's time, shown under the title.
var time_text: String = ""
var flash: ColorRect = null
var streak: ColorRect = null
var block: Control = null
var title: Label = null
var time_label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flash = ColorRect.new()
	flash.name = "Flash"
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(colour.lerp(HOT, 0.6), FLASH_ALPHA)
	flash.material = add
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(flash)
	streak = ColorRect.new()
	streak.name = "Streak"
	streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	streak.material = add
	streak.color = Color(colour.lerp(HOT, 0.5), 0.9)
	streak.anchor_left = 0.0
	streak.anchor_right = 1.0
	streak.anchor_top = TITLE_HEIGHT
	streak.anchor_bottom = TITLE_HEIGHT
	streak.offset_top = -STREAK_HEIGHT * 0.5
	streak.offset_bottom = STREAK_HEIGHT * 0.5
	add_child(streak)
	block = Control.new()
	block.name = "Block"
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.anchor_left = 0.5
	block.anchor_right = 0.5
	block.anchor_top = TITLE_HEIGHT
	block.anchor_bottom = TITLE_HEIGHT
	block.offset_left = -BLOCK.x * 0.5
	block.offset_right = BLOCK.x * 0.5
	block.offset_top = -TITLE_SIZE * 0.75
	block.offset_bottom = block.offset_top + BLOCK.y
	block.pivot_offset = Vector2(BLOCK.x * 0.5, TITLE_SIZE * 0.75)
	add_child(block)
	title = _label("Title", _title_font(), TITLE_SIZE)
	title.offset_bottom = TITLE_SIZE * 1.5
	block.add_child(title)
	ChromeKit.chrome_label(title, true, 5, 3)
	time_label = _label("Time", FontLibrary.ui_font(TIME_WEIGHT), TIME_SIZE)
	time_label.text = time_text
	time_label.offset_top = TITLE_SIZE * 1.45
	time_label.offset_bottom = BLOCK.y
	block.add_child(time_label)
	ChromeKit.chrome_label(time_label, false, 3, 2)
	title.text = TITLE_TEXT
	_play()


func _play() -> void:
	var tween := create_tween().set_parallel(true)
	tween.tween_property(flash, ^"color:a", 0.0, FLASH_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	streak.scale = Vector2(0.0, 1.0)
	streak.pivot_offset = Vector2(get_viewport_rect().size.x * 0.5, STREAK_HEIGHT * 0.5)
	tween.tween_property(streak, ^"scale:x", 1.0, STREAK_SECONDS) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(streak, ^"scale:y", 0.15, HOLD_SECONDS).set_delay(STREAK_SECONDS)
	block.scale = Vector2.ONE * PUNCH_FROM
	block.modulate.a = 0.0
	tween.tween_property(block, ^"scale", Vector2.ONE, PUNCH_SECONDS) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(block, ^"modulate:a", 1.0, PUNCH_SECONDS * 0.4)
	var out := create_tween()
	out.tween_interval(HOLD_SECONDS)
	out.tween_property(self, ^"modulate:a", 0.0, FADE_SECONDS)
	out.tween_callback(queue_free)


## Cinzel, spaced wide.
static func _title_font() -> Font:
	var font := FontLibrary.title_font(TITLE_WEIGHT)
	if font is FontVariation:
		var spaced := (font as FontVariation).duplicate() as FontVariation
		spaced.spacing_glyph = TITLE_SPACING
		return spaced
	return font


func _label(label_name: String, font: Font, font_size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.anchor_right = 1.0
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	return label
