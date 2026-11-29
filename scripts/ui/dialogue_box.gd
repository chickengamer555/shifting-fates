class_name DialogueBox
extends Control
## On-screen dialogue at the top of the screen, with no box: the gods speak through one ball
## of light (the [GodOrb] in the %Orbs row, which takes each god's colour) and their words
## appear under it; the player answers in the
## same place in plain, quieter type ([method FontLibrary.player_font]) with no tag.
##
## Lines come from the %Runner. Gods use [member god_style]: their words fade in word by word,
## glow in their orb's colour and flicker with its light, and the readable font now and then
## flashes into glyphs (see [GodTextFlash]). The player uses [member player_style]; everyone
## else uses [member neutral_style]. A line's own [member DialogueLine.style] overrides this.
## The light comes up the first time a god speaks; scenes can also set presence themselves.
## [method set_frenzy] makes the current line go berserk: the light strobes through the gods'
## colours and the words glitch (see [member DialogueText.glitch]) until the next line.
## Hidden until [method play]; hides again when the sequence ends.
## [br]A [member passive] sequence (lines said in passing while the player rides, e.g. the
## gods remarking on an unlocked portal) takes no input: each line moves on by itself once it
## has been on screen long enough to read.
## [br]Each line of the unknown gods (???) gives the light a new random colour
## ([method GodOrbRow.reroll_unknown_tint]).

## Re-emitted from the runner so parents only need to know about the box.
signal event_triggered(event: StringName)
## The last line of the sequence was dismissed and the box has closed.
signal sequence_finished
## A new line appeared on screen (re-emitted from the runner), e.g. to react to who speaks.
signal line_started(line: DialogueLine)
## The current line has finished revealing (all of its text is on screen).
signal line_revealed(line: DialogueLine)
## A word of the current line began to appear; [param speaker] is the line's speaker.
signal word_revealed(speaker: StringName)

const STYLE_GOD := &"god"
const STYLE_PLAYER := &"player"
const STYLE_NEUTRAL := &"neutral"
## The only inputs that move the dialogue on: Space on the keyboard and Cross / A on a
## controller ([method is_advance_press]). Clicks, Enter and other keys do nothing.
const ADVANCE_KEY := KEY_SPACE
const ADVANCE_BUTTON := JOY_BUTTON_A
## The prompt under a fully shown line, filled with the advance input's name.
const HINT_TEXT := "press %s to continue"
const HINT_FONT_SIZE := 18
const HINT_GAP := 14.0
## The prompt breathes between these alphas, once every [constant HINT_PULSE_SECONDS].
const HINT_ALPHA_LOW := 0.45
const HINT_ALPHA_HIGH := 0.9
const HINT_PULSE_SECONDS := 1.6
## Shown after the speaker's name in a speaker tag (styles with a tag, e.g. narration).
const TAG_SUFFIX := " >"
## How much a god's text dims at the low point of its orb's breath (fraction).
const SHIMMER_DEPTH := 0.12
## Seconds for the top shade to fade in when the box opens.
const SHADE_FADE_SECONDS := 0.6
## The god text flash while in a frenzy: fonts change this often (s), glyph flashes come this
## often (s) and take this share of the time.
const FRENZY_FONT_STEP_SECONDS := 0.05
const FRENZY_FLASH_CYCLE_SECONDS := 0.23
const FRENZY_GLYPH_SHARE := 0.35
## Words glitch this hard in a frenzy (see [member DialogueText.glitch]).
const FRENZY_GLITCH := 1.0
## Lowest text alpha of the frenzy's random flicker.
const FRENZY_MIN_SHIMMER := 0.45
## The player cannot click past a frenzy before it has raged this long (s).
const FRENZY_MIN_SECONDS := 1.5
## A torn line ([member DialogueLine.torn_with]) flicks to the other speaker's colour after a
## random wait between these (s).
const TEAR_MIN_SECONDS := 0.05
const TEAR_MAX_SECONDS := 0.32
## Words glitch this hard while every god speaks at once ([method set_chorus]): the flash's
## strobe and fonts, but the words stay readable.
const CHORUS_GLITCH := 0.06
## ...and its fonts change this often (s), with glyph flashes this share of the time: calmer
## than the frenzy's, so every all-gods line can be read.
const CHORUS_FONT_STEP_SECONDS := 0.16
const CHORUS_GLYPH_SHARE := 0.08

## A passive line stays this long once fully shown, plus [member passive_seconds_per_char]
## for each of its characters, before the next one starts.
@export var passive_read_seconds: float = 1.4
@export var passive_seconds_per_char: float = 0.03

@export var god_style: DialogueBoxStyle = null
@export var player_style: DialogueBoxStyle = null
@export var neutral_style: DialogueBoxStyle = null
## Show the row of god orbs. A scene that draws its own god light (the opening) turns it off.
@export var orbs_visible: bool = true:
	set(value):
		orbs_visible = value
		if is_node_ready():
			_orbs.visible = value

## [member DialogueBoxStyle.style_id] of the style on screen; empty before any line.
var active_style_id: StringName = &""
## How many times the font has flashed to the next one since [method play].
var font_cycles: int = 0
## True while the current line is in the gods' violent flash ([method set_frenzy]).
var frenzy: bool = false
## The line on screen is torn between two speakers ([member DialogueLine.torn_with]).
var torn: bool = false
## Speaker whose look the torn line wears right now.
var torn_speaker: StringName = &""
## How many times the torn line has jumped from one look to the other.
var tear_flips: int = 0
## While true the player can finish the typing line but not move past it (a scene holds the
## line, e.g. level 2 before the gods' flash). Cleared when the next line starts.
var hold_advance: bool = false
## True while a passive sequence plays (see the class docs): no input moves it on.
var passive: bool = false
## The god whose orb is talking now; empty while no god speaks.
var speaking_god: StringName:
	get:
		return _orbs.speaking_speaker
## File the line's current font was loaded from (see [method FontLibrary.source_path]).
var line_font_path: String:
	get:
		return FontLibrary.source_path(_text_label.font)

var _style: DialogueBoxStyle = null
## The chrome lettering material, made the first time a chrome style is shown.
var _chrome_material: ShaderMaterial = null
var _flash := GodTextFlash.new()
var _flashing_fonts: bool = false
var _line_text: String = ""
var _speaker: StringName = &""
var _frenzy_left: float = 0.0
## Seconds left before a passive line moves on; negative while it is still typing.
var _passive_left: float = -1.0
## The two speakers of a torn line and the time to the next flick.
var _tear_pair: Array[StringName] = []
var _tear_left: float = 0.0

@onready var _runner: DialogueRunner = %Runner
@onready var _orbs: GodOrbRow = %Orbs
@onready var _shade: CanvasItem = %TopShade
@onready var _content: Control = %Content
@onready var _name_plate: Control = %NamePlate
@onready var _speaker_label: Label = %SpeakerLabel
@onready var _text_label: DialogueText = %TextLabel

## The "press Space to continue" prompt under a line that has fully shown (%ContinueHint, made
## in [method _make_continue_hint]); hidden while typing, in passive sequences and while the
## box ignores presses ([member hold_advance], a frenzy).
var _continue_hint: Label = null
var _hint_time: float = 0.0


func _ready() -> void:
	set_meta("verify_unit", "DialogueBox")
	visible = false
	_make_continue_hint()
	_orbs.visible = orbs_visible
	_runner.line_started.connect(_on_runner_line_started)
	_runner.line_completed.connect(_on_runner_line_completed)
	_runner.event_triggered.connect(_on_runner_event_triggered)
	_runner.sequence_finished.connect(_on_runner_sequence_finished)
	_text_label.word_revealed.connect(_on_text_label_word_revealed)
	InputBindings.device_changed.connect(_on_input_bindings_device_changed)


func _process(delta: float) -> void:
	_update_continue_hint(delta)
	if not _runner.is_running:
		return
	if passive and _passive_left >= 0.0:
		_passive_left -= delta
		if _passive_left < 0.0:
			advance()
			if not _runner.is_running:
				return
	_text_label.visible_characters = _runner.visible_characters
	if _flashing_fonts:
		_tick_font_flash(delta)
		_shimmer_with_orb()
	if frenzy:
		_frenzy_left -= delta
		_frenzy_tick()
	if torn:
		_tear_tick(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _runner.is_running or passive:
		return
	if is_advance_press(event):
		var held := hold_advance and not _runner.is_typing
		if held or (frenzy and _frenzy_left > 0.0):
			get_viewport().set_input_as_handled()
			return
		advance()
		get_viewport().set_input_as_handled()


## Shows the box and plays [param sequence] from its first line; [param as_passive] plays it
## [member passive]ly.
func play(sequence: DialogueSequence, as_passive: bool = false) -> void:
	font_cycles = 0
	passive = as_passive
	_passive_left = -1.0
	if not visible:
		_shade.modulate.a = 0.0
		create_tween().tween_property(_shade, "modulate:a", 1.0, SHADE_FADE_SECONDS)
	visible = true
	_runner.play(sequence)


## True for a fresh press of Space ([constant ADVANCE_KEY]) or Cross / A
## ([constant ADVANCE_BUTTON]): the only inputs that move the dialogue on.
static func is_advance_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key := event as InputEventKey
		return key.pressed and not key.echo \
			and (key.physical_keycode == ADVANCE_KEY or key.keycode == ADVANCE_KEY)
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		return button.pressed and button.button_index == ADVANCE_BUTTON
	return false


## Finishes the line being typed, or shows the next one.
func advance() -> void:
	_runner.advance()


## True while a sequence is playing.
func is_playing() -> bool:
	return _runner.is_running


## The speaker of the line on screen (empty before the first line).
func current_speaker() -> StringName:
	return _speaker


## Fades [param god]'s orb to [param amount] (0 gone, 1 fully there), e.g. a distant god.
func set_god_presence(god: StringName, amount: float) -> void:
	_orbs.set_presence(god, amount)


## Extra brightness for [param god]'s orb (0 = none), e.g. while the gods flash.
func set_god_flare(god: StringName, amount: float) -> void:
	_orbs.set_flare(god, amount)


## Sends the current line berserk ([param on]) or calms it. The next line always starts calm.
func set_frenzy(on: bool) -> void:
	frenzy = on
	_frenzy_left = FRENZY_MIN_SECONDS if on else 0.0
	_orbs.set_frenzy(on)
	if _style != null:
		_apply_flash_timing(_style)
	_text_label.glitch = FRENZY_GLITCH if on else 0.0
	if not on:
		_text_label.shimmer = 1.0
		_text_label.glow_color = _glow_for(_style, _speaker) if _style != null else _text_label.glow_color
	_apply_font()


## Every god at once ([constant DialogueSpeakers.ALL_GODS]): the gods' flash (strobing light,
## racing fonts) from the line's first word, glitching only [constant CHORUS_GLITCH] so it can
## be read, and never holding the player's click. Every all-gods line starts in it.
func set_chorus() -> void:
	set_frenzy(true)
	_frenzy_left = 0.0
	_text_label.glitch = CHORUS_GLITCH
	_flash.font_step_seconds = CHORUS_FONT_STEP_SECONDS
	_flash.glyph_share = CHORUS_GLYPH_SHARE


## The one god light every god speaks through (null if the box has none).
func god_light() -> GodOrb:
	return _orbs.light()


## Global centre of [param god]'s place in the orb row (even while the row is hidden).
func god_slot_center(god: StringName) -> Vector2:
	return _orbs.slot_center(god)


func _style_for(line: DialogueLine) -> DialogueBoxStyle:
	var wanted := line.style
	if wanted == &"":
		if DialogueSpeakers.is_god(line.speaker):
			wanted = STYLE_GOD
		elif line.speaker == DialogueSpeakers.PLAYER:
			wanted = STYLE_PLAYER
	match wanted:
		STYLE_GOD:
			return god_style
		STYLE_PLAYER:
			return player_style
	return neutral_style


func _apply_style(style: DialogueBoxStyle, speaker: StringName) -> void:
	_style = style
	active_style_id = style.style_id if style != null else &""
	if style == null:
		_flash = GodTextFlash.new()
		return
	_runner.characters_per_second = style.characters_per_second
	_content.anchor_left = style.left
	_content.anchor_right = style.right
	_content.offset_left = 0.0
	_content.offset_right = 0.0
	_content.offset_top = style.drop
	_text_label.color = style.text_color
	_text_label.glow_color = _glow_for(style, speaker)
	_text_label.shade_color = style.shade_color
	_text_label.backing_color = style.backing_color
	_text_label.backing_feather = style.backing_feather
	_text_label.font_size = style.font_size
	_text_label.alignment = style.alignment
	_text_label.reveal = style.reveal
	_text_label.shimmer = 1.0
	_text_label.extrude_pixels = style.extrude_pixels
	_text_label.extrude_color = style.extrude_color
	_text_label.outline_pixels = style.outline_pixels
	_text_label.outline_color = style.outline_color
	if style.chrome:
		if _chrome_material == null:
			_chrome_material = ChromeKit.text_material()
		_text_label.material = _chrome_material
	else:
		_text_label.material = null
	_speaker_label.add_theme_color_override("font_color", style.tag_color)
	_speaker_label.add_theme_font_size_override("font_size", style.font_size)
	_flash.readable_fonts = style.resolved_fonts()
	_flash.glyph_fonts = style.resolved_glyph_fonts()
	var glitch_fonts: Array[Font] = style.resolved_fonts().duplicate()
	glitch_fonts.append_array(style.resolved_glyph_fonts())
	_text_label.glitch_fonts = glitch_fonts
	_apply_flash_timing(style)
	_flash.reset()
	_apply_font()


## The style's font flash timing, or the frenzy's much faster one.
func _apply_flash_timing(style: DialogueBoxStyle) -> void:
	_flash.font_step_seconds = FRENZY_FONT_STEP_SECONDS if frenzy else style.font_cycle_seconds
	_flash.flash_cycle_seconds = \
		FRENZY_FLASH_CYCLE_SECONDS if frenzy else style.flash_cycle_seconds
	_flash.glyph_share = FRENZY_GLYPH_SHARE if frenzy else style.glyph_share


## A god's glow takes its orb's colour at the style's strength.
func _glow_for(style: DialogueBoxStyle, speaker: StringName) -> Color:
	var orbs := _orbs.orbs_for(speaker)
	if orbs.is_empty():
		return style.glow_color
	return Color(orbs[0].tint, style.glow_color.a)


## Shows the flash's current font, or its glyphs over the line during a flash.
func _apply_font() -> void:
	var readable := _flash.readable_fonts
	var readable_font: Font = null
	if _style != null and not readable.is_empty():
		readable_font = readable[0]
	if _flash.is_showing_glyphs():
		_text_label.show_glyphs(_flash.current_font(), _flash.display_text(_line_text))
	else:
		_text_label.clear_glyphs()
		var current := _flash.current_font() if _style != null else null
		readable_font = current if current != null else readable_font
		_text_label.font = readable_font
	if readable_font == null:
		_speaker_label.remove_theme_font_override("font")
	else:
		_speaker_label.add_theme_font_override("font", readable_font)


func _tick_font_flash(delta: float) -> void:
	if _style == null or not _flash.advance(delta):
		return
	font_cycles += 1
	_apply_font()


## A god's words breathe with its light; glyph flashes ghost at the style's glyph alpha.
func _shimmer_with_orb() -> void:
	var orbs := _orbs.orbs_for(_speaker)
	var breath := orbs[0].breath if not orbs.is_empty() else 0.0
	var shimmer := 1.0 - SHIMMER_DEPTH * (0.5 - 0.5 * breath)
	if _style != null and _flash.is_showing_glyphs():
		shimmer *= _style.glyph_alpha
	_text_label.shimmer = shimmer


## The frenzy's text: glow takes the strobing light's colour and the words flicker at random.
func _frenzy_tick() -> void:
	var orb := _orbs.light()
	if orb != null and _style != null:
		_text_label.glow_color = Color(orb.tint, _style.glow_color.a)
	_text_label.shimmer = randf_range(FRENZY_MIN_SHIMMER, 1.0)


func _on_runner_line_started(line: DialogueLine) -> void:
	hold_advance = false
	if frenzy:
		set_frenzy(false)
	_speaker = line.speaker
	_passive_left = -1.0
	_flashing_fonts = DialogueSpeakers.is_god(line.speaker)
	if line.speaker == DialogueSpeakers.UNKNOWN_GOD:
		_orbs.reroll_unknown_tint()
	if _flashing_fonts:
		_orbs.ensure_present(line.speaker)
	_orbs.set_speaking(line.speaker if _flashing_fonts else &"")
	_line_text = line.shown_text()
	var style := _style_for(line)
	_apply_style(style, line.speaker)
	var speaker_name := DialogueSpeakers.display_name(line.speaker)
	var tagged := style != null and style.show_speaker_tag and not speaker_name.is_empty()
	_speaker_label.text = speaker_name.to_lower() + TAG_SUFFIX if tagged else ""
	_name_plate.visible = tagged
	_text_label.visible_characters = 0
	_text_label.glitch_from_word = line.glitch_from_word
	_text_label.text = _line_text
	if _flashing_fonts:
		# Rasterize the glyph flashes ahead (in the order they come), a letter a frame.
		for glyph_font: Font in _flash.glyph_fonts:
			_text_label.warm(glyph_font,
				GodTextFlash.glyph_text(_line_text, glyph_font, _flash.icon_codepoints))
	if line.speaker == DialogueSpeakers.ALL_GODS:
		set_chorus()
	_start_tear(line)
	line_started.emit(line)


func _on_runner_line_completed(line: DialogueLine) -> void:
	_text_label.visible_characters = _line_text.length()
	_orbs.set_speaking(&"")
	if passive:
		_passive_left = passive_read_seconds + passive_seconds_per_char * float(_line_text.length())
	line_revealed.emit(line)


func _on_runner_event_triggered(event: StringName) -> void:
	event_triggered.emit(event)


func _on_runner_sequence_finished() -> void:
	visible = false
	passive = false
	_passive_left = -1.0
	_flashing_fonts = false
	if frenzy:
		set_frenzy(false)
	_end_tear()
	_orbs.set_speaking(&"")
	sequence_finished.emit()


func _on_text_label_word_revealed(_index: int) -> void:
	if DialogueSpeakers.is_god(_speaker):
		_orbs.pulse_speaking()
	word_revealed.emit(_speaker)


## Picking up the controller (or the keyboard) mid-line renames the controls in it.
func _on_input_bindings_device_changed(_device: int) -> void:
	var line := _runner.current_line() if _runner.is_running else null
	if line == null or line.shown_text() == _line_text:
		return
	_line_text = line.shown_text()
	_text_label.text = _line_text


## Makes %ContinueHint: a small centred label in the panel, under the text.
func _make_continue_hint() -> void:
	_continue_hint = Label.new()
	_continue_hint.name = "ContinueHint"
	_continue_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_continue_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_continue_hint.add_theme_font_override(&"font", FontLibrary.ui_font())
	_continue_hint.add_theme_font_size_override(&"font_size", HINT_FONT_SIZE)
	_continue_hint.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.5))
	_continue_hint.add_theme_constant_override(&"outline_size", 6)
	_continue_hint.visible = false
	_content.get_parent().add_child(_continue_hint)
	_continue_hint.owner = self
	_continue_hint.unique_name_in_owner = true


## True when a press of the advance input would move the dialogue on right now.
func _waiting_for_press() -> bool:
	return visible and _runner.is_running and not passive and not _runner.is_typing \
		and not hold_advance and not (frenzy and _frenzy_left > 0.0)


## Shows the prompt (naming Space or Cross / A for the device in use) under a finished line.
func _update_continue_hint(delta: float) -> void:
	var show := _waiting_for_press()
	_continue_hint.visible = show
	if not show:
		_hint_time = 0.0
		return
	_hint_time += delta
	var pad := InputBindings.last_device == InputBindings.Device.PAD
	var event: InputEvent = null
	if pad:
		var button := InputEventJoypadButton.new()
		button.button_index = ADVANCE_BUTTON
		event = button
	else:
		var key := InputEventKey.new()
		key.physical_keycode = ADVANCE_KEY
		event = key
	_continue_hint.text = HINT_TEXT % InputBindings.describe(InputBindings.encode(event))
	var wave := 0.5 + 0.5 * sin(TAU * _hint_time / HINT_PULSE_SECONDS)
	_continue_hint.modulate.a = lerpf(HINT_ALPHA_LOW, HINT_ALPHA_HIGH, wave)
	var below := _content.position.y + _content.size.y + HINT_GAP
	_continue_hint.position = Vector2(_content.position.x, below)
	_continue_hint.size = Vector2(_content.size.x, 0.0)


## Starts tearing [param line] between its speaker and [member DialogueLine.torn_with] (or
## ends the last line's tear). The line keeps its own style's size, place and font the whole
## time (user 2026-11-29: "Text should flicker white and chrome (not sizes tho)"): only the
## lettering flicks between a god's chrome and the player's plain white.
func _start_tear(line: DialogueLine) -> void:
	_end_tear()
	if line.torn_with == &"" or line.torn_with == line.speaker:
		return
	torn = true
	_tear_pair = [line.speaker, line.torn_with]
	torn_speaker = line.speaker
	_tear_left = randf_range(TEAR_MIN_SECONDS, TEAR_MAX_SECONDS)
	# One font throughout: the font flash would change the letters' widths.
	_flashing_fonts = false
	_flash.reset()
	_apply_font()


func _end_tear() -> void:
	if not torn:
		return
	torn = false
	_tear_pair.clear()


## Counts down to the torn line's next flick, which puts on the other speaker's lettering:
## chrome and glow for a god (with the god light lit), plain white for anyone else (dark).
func _tear_tick(delta: float) -> void:
	_tear_left -= delta
	if _tear_left > 0.0:
		return
	_tear_left = randf_range(TEAR_MIN_SECONDS, TEAR_MAX_SECONDS)
	var next := _tear_pair[1] if torn_speaker == _tear_pair[0] else _tear_pair[0]
	torn_speaker = next
	tear_flips += 1
	var godly := DialogueSpeakers.is_god(next)
	_orbs.set_speaking(next if godly and _runner.is_typing else &"")
	if godly and _style != null:
		_text_label.material = _chrome_material if _style.chrome else null
		_text_label.color = _style.text_color
		_text_label.glow_color = _glow_for(_style, next)
		_text_label.extrude_pixels = _style.extrude_pixels
	else:
		var plain := player_style if player_style != null else _style
		_text_label.material = null
		_text_label.color = plain.text_color if plain != null else Color.WHITE
		_text_label.glow_color = Color(1.0, 1.0, 1.0, 0.0)
		_text_label.extrude_pixels = 0


## True while the torn line wears the chrome lettering (false: plain white).
func tear_is_chrome() -> bool:
	return torn and _text_label.material != null
