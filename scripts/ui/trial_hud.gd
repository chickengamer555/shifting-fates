class_name TrialHud
extends Control
## The clock of a [TimeTrial], centred under the HUD's top strip, in the Chrome Halo look
## ([ChromeKit]) of that strip: a chrome capsule holding the caption and the clock.
##
## Hidden until the rider goes through Start. While the run is on it counts down the time
## left ([method TimeTrial.remaining], [method format_time]) in sky chrome Inter with tabular
## figures in the bar's dark sunken pill (like the score), tinted red for the last
## [constant HURRY_SECONDS]; "CHECKPOINT 2 / 4" is inked onto the chrome beside it in Cinzel.
## When the time runs out it shows [constant TIME_UP_TEXT] in red, [constant RETRY_TEXT]
## under the bar, then fades.
## At each checkpoint the difference from the best run there flashes in chrome right of the
## clock (tinted green when faster, red when slower). At End the clock turns gold chrome and
## shows the result ("NEW BEST" or the best to beat) for [constant RESULT_SECONDS], then
## fades out.
## Builds its own labels, so it needs no scene; [method follow] binds it to its trial.

## Distance (px) from the top of the screen, below the HUD's top strip.
const TOP_OFFSET := 84.0
const HEIGHT := 120.0
## The chrome capsule: the HUD bar's picture, its size and patch margins (px).
const BAR_TEXTURE := preload("res://scenes/ui/themes/chrome/bar.png")
const BAR_WIDTH := 560.0
const BAR_HEIGHT := 62.0
const BAR_PATCH := 30
## Gap (px) between the caption and the clock's pill, and the pill's size.
const BAR_GAP := 16
const PILL_SIZE := Vector2(156.0, 40.0)
const CLOCK_SIZE := 30
const CAPTION_SIZE := 18
const SPLIT_SIZE := 24
const NOTE_SIZE := 22
## Room (px) kept right of the clock for the split, so the clock never shifts.
const SPLIT_WIDTH := 100.0
const SPLIT_RADIUS := 12
## Room (px) for the caption left of the clock.
const CAPTION_WIDTH := 200.0
const CLOCK_WEIGHT := 800
const SPLIT_WEIGHT := 800
## Caption letter spacing (px), as on the top bar's captions.
const CAPTION_SPACING := 2
const CAPTION_WEIGHT := 900
const WHITE := Color(1.0, 1.0, 1.0)
## Tints over the chrome faces.
const FASTER := Color(0.45, 1.0, 0.55)
const SLOWER := Color(1.0, 0.42, 0.42)
## The countdown turns red with this little time left (s).
const HURRY_SECONDS := 10.0
const TIME_UP_TEXT := "TIME UP"
const RETRY_TEXT := "Back to the start ring"
## Seconds a checkpoint's split stays up.
const SPLIT_SECONDS := 2.0
## Seconds the finish result stays up before fading.
const RESULT_SECONDS := 5.0
const FADE_SECONDS := 0.5

var bar: NinePatchRect = null
var clock: Label = null
var caption: Label = null
var split: Label = null
## Under the bar: what to do after the time ran out.
var note: Label = null

var _trial: TimeTrial = null
var _tween: Tween = null
var _split_left: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_top = TOP_OFFSET
	offset_bottom = TOP_OFFSET + HEIGHT
	bar = NinePatchRect.new()
	bar.name = "ChromeBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.texture = BAR_TEXTURE
	bar.patch_margin_left = BAR_PATCH
	bar.patch_margin_right = BAR_PATCH
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.offset_left = -BAR_WIDTH * 0.5
	bar.offset_right = BAR_WIDTH * 0.5
	bar.offset_bottom = BAR_HEIGHT
	add_child(bar)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", BAR_GAP)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The face is BAR_HEIGHT minus the drop under it; centre the row on the face.
	row.offset_bottom = -float(ChromeKit.BAR_DROP)
	bar.add_child(row)
	caption = _label("Caption", _caption_font(), CAPTION_SIZE)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	caption.custom_minimum_size = Vector2(CAPTION_WIDTH, 0.0)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ChromeKit.ink_label(caption)
	row.add_child(caption)
	clock = _label("Clock", FontLibrary.ui_font(CLOCK_WEIGHT), CLOCK_SIZE)
	clock.custom_minimum_size = PILL_SIZE
	clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clock.add_theme_stylebox_override("normal", ChromeKit.pill_style())
	row.add_child(clock)
	ChromeKit.chrome_label(clock, false, 2, 1)
	split = _label("Split", FontLibrary.ui_font(SPLIT_WEIGHT), SPLIT_SIZE)
	split.custom_minimum_size = Vector2(SPLIT_WIDTH, 0.0)
	split.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	split.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	split.custom_minimum_size.y = PILL_SIZE.y - 8.0
	row.add_child(split)
	ChromeKit.chrome_label(split, false, 2, 1)
	_set_split("")
	note = _label("Note", FontLibrary.ui_font(SPLIT_WEIGHT), NOTE_SIZE)
	note.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	note.offset_top = BAR_HEIGHT + 4.0
	note.offset_bottom = HEIGHT
	add_child(note)
	ChromeKit.chrome_label(note, false, 3)
	visible = false


func _process(delta: float) -> void:
	if _trial == null or not is_instance_valid(_trial):
		return
	if _trial.running:
		var left := _trial.remaining()
		clock.text = format_time(left)
		_tint(clock, SLOWER if left <= HURRY_SECONDS else WHITE)
	if _split_left > 0.0:
		_split_left -= delta
		if _split_left <= 0.0:
			_set_split("")


## Shows [param trial]'s runs.
func follow(trial: TimeTrial) -> void:
	_trial = trial
	trial.trial_started.connect(_on_trial_started)
	trial.checkpoint_passed.connect(_on_trial_checkpoint_passed)
	trial.trial_finished.connect(_on_trial_finished)
	trial.trial_failed.connect(_on_trial_failed)


## [param seconds] as [code]m:ss.cc[/code] ("1:05.32"); INF as "--:--.--".
static func format_time(seconds: float) -> String:
	if is_inf(seconds) or is_nan(seconds):
		return "--:--.--"
	var hundredths := roundi(maxf(seconds, 0.0) * 100.0)
	@warning_ignore("integer_division")
	return "%d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]


## [param delta] seconds as a signed split ("-1.25", "+0.40").
static func format_split(delta: float) -> String:
	return "%s%.2f" % ["-" if delta < 0.0 else "+", absf(delta)]


func _on_trial_started() -> void:
	_show()
	_gold_clock(false)
	_tint(clock, WHITE)
	clock.text = format_time(_trial.remaining()) if _trial != null else ""
	caption.text = _count_text(0)
	_set_split("")
	note.text = ""


func _on_trial_checkpoint_passed(index: int, count: int, _split: float, versus: float) -> void:
	caption.text = _count_text(index, count)
	if is_nan(versus):
		_set_split("")
		return
	_set_split(format_split(versus))
	_tint(split, FASTER if versus < 0.0 else SLOWER)
	_split_left = SPLIT_SECONDS


func _on_trial_finished(time: float, previous_best: float, new_best: bool) -> void:
	_show()
	clock.text = format_time(time)
	note.text = ""
	_gold_clock(true)
	_tint(clock, WHITE)
	if new_best:
		caption.text = "NEW BEST"
		_set_split("" if is_inf(previous_best) else format_split(time - previous_best))
		_tint(split, FASTER)
	else:
		caption.text = "BEST  %s" % format_time(previous_best)
		_set_split(format_split(time - previous_best))
		_tint(split, SLOWER)
	_split_left = 0.0
	_fade_later()


func _on_trial_failed(_limit: float) -> void:
	_show()
	clock.text = format_time(0.0)
	_gold_clock(false)
	_tint(clock, SLOWER)
	caption.text = TIME_UP_TEXT
	_set_split("")
	note.text = RETRY_TEXT
	_split_left = 0.0
	_fade_later()


func _fade_later() -> void:
	_tween = create_tween()
	_tween.tween_interval(RESULT_SECONDS)
	_tween.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
	_tween.tween_callback(hide)


func _show() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	modulate.a = 1.0
	visible = true


func _count_text(index: int, count: int = -1) -> String:
	if count < 0:
		count = _trial.checkpoint_count() if _trial != null else 0
	if count == 0:
		return "TIME TRIAL"
	return "CHECKPOINT %d / %d" % [index, count]


## Shows [param text] as the split, in its own small dark pill (no pill when empty, so the
## silver bar shows through).
func _set_split(text: String) -> void:
	split.text = text
	if text.is_empty():
		split.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	else:
		var pill := ChromeKit.pill_style(SPLIT_RADIUS)
		pill.content_margin_left = 10.0
		pill.content_margin_right = 10.0
		split.add_theme_stylebox_override("normal", pill)


## The clock's chrome: gold at End, sky otherwise.
func _gold_clock(gold: bool) -> void:
	(clock.material as ShaderMaterial).set_shader_parameter(&"ramp", ChromeKit.ramp_texture(gold))


## Tints a chrome label's face (white = plain chrome).
static func _tint(label: Label, colour: Color) -> void:
	label.add_theme_color_override("font_color", colour)


## Cinzel spaced like the top bar's captions.
static func _caption_font() -> Font:
	var font := FontLibrary.title_font(CAPTION_WEIGHT)
	if font is FontVariation:
		var spaced := (font as FontVariation).duplicate() as FontVariation
		spaced.spacing_glyph = CAPTION_SPACING
		return spaced
	return font


func _label(label_name: String, font: Font, font_size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	return label
