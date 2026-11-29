class_name TrickNudge
extends Control
## Reminds the player to trick (user 2026-11-28: "i just keep forgeting to press the trick
## button").
##
## [br]- Prompt: once the bound [Skater] has been in the air [member prompt_delay] s without a
##   trick, grab or spin, and there is still air left for a quick trick, the trick key
##   ([method InputBindings.prompt], "Q" or "L1") and "TRICK" pulse beside the rider's head
##   (left of it; the combo read-out is on the right). Not while grinding, wall riding or
##   hooked, nor when tricks are not given yet ([member Skater.tricks_enabled]).
## [br]- "NO TRICK": landing an air that showed the prompt without doing anything flashes
##   [member no_trick_text] there and fades.
## [br]Chrome Halo look ([ChromeKit]), like the [ComboPopup]: the word is gold chrome on a
## brown extrusion (the rank and "Bailed" style; "NO TRICK" tinted [member no_trick_color]
## like "Bailed"), the key sits in the top bar's dark sunken pill in sky chrome (the score's
## style).
## [br]The [Hud] makes it, calls [method bind] and moves it with [method place_beside]; the
## read-outs [member prompt_showing], [member prompts_shown] and [member no_trick_flashes]
## are for tests.

## Where the nudge sits relative to the rider's head on screen (px): its right edge this far
## left of the head, its middle this far up.
const ANCHOR_OFFSET := Vector2(-56.0, -72.0)
const SCREEN_MARGIN := 24.0
const FOLLOW_RATE := 24.0
## Inter weight of the nudge text, the chrome extrusion depth (px) of the word and of the
## key (the combo rank's and the score's), and the key pill's corner radius.
const WEIGHT := 900
const WORD_DEPTH := 3
const KEY_DEPTH := 2
const KEY_OUTLINE := 1
const KEY_RADIUS := 10
## The quickest trick, whose length decides whether there is air left to prompt.
const QUICK_TRICK := &"pop_shove_it"

## Seconds in the air without a trick before the prompt shows.
@export var prompt_delay: float = 0.4
## How the prompt's word reads beside the key.
@export var prompt_text: String = "TRICK!"
@export var no_trick_text: String = "NO TRICK"
## Seconds the "NO TRICK" flash takes to fade, and how far (px) it drifts up meanwhile.
@export var flash_seconds: float = 0.9
@export var flash_rise: float = 18.0
## Pulses per second of the prompt and how much bigger it grows at the top of a pulse.
@export var pulse_rate: float = 3.5
@export var pulse_scale: float = 0.14
@export var font_size: int = 30
## Tint over the gold chrome word: none for the prompt, the "Bailed" red for "NO TRICK".
@export var prompt_color: Color = Color.WHITE
@export var no_trick_color: Color = Color(1.0, 0.48, 0.42, 1.0)

## True while the prompt is up.
var prompt_showing: bool = false
## Airs the prompt came up in, and "NO TRICK" flashes played, since [method bind].
var prompts_shown: int = 0
var no_trick_flashes: int = 0
## Whether the HUD scores this level (off: nothing shows).
var active: bool = true

var _skater: Skater = null
var _tricked: bool = false
var _prompted: bool = false
var _flash_left: float = 0.0
var _pulse: float = 0.0
var _placed: bool = false
var _row: HBoxContainer = null
var _key_label: Label = null
var _word_label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 10)
	add_child(_row)
	_key_label = _make_label()
	var cap := ChromeKit.pill_style(KEY_RADIUS)
	cap.content_margin_left = 14.0
	cap.content_margin_right = 14.0
	cap.content_margin_top = 1.0
	cap.content_margin_bottom = 1.0
	_key_label.add_theme_stylebox_override("normal", cap)
	_key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_key_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ChromeKit.chrome_label(_key_label, false, KEY_DEPTH, KEY_OUTLINE)
	_row.add_child(_key_label)
	_word_label = _make_label()
	ChromeKit.chrome_label(_word_label, true, WORD_DEPTH)
	_row.add_child(_word_label)
	visible = false


## Watches [param skater]'s airs from now on (null: nothing).
func bind(skater: Skater) -> void:
	if _skater != null and is_instance_valid(_skater):
		_skater.took_off.disconnect(_on_took_off)
		_skater.landed.disconnect(_on_landed)
		_skater.trick_performed.disconnect(_on_tricked)
		_skater.grab_started.disconnect(_on_tricked)
		_skater.spin_landed.disconnect(_on_tricked)
	_skater = skater
	_reset_air()
	_flash_left = 0.0
	if _skater == null:
		return
	_skater.took_off.connect(_on_took_off)
	_skater.landed.connect(_on_landed)
	_skater.trick_performed.connect(_on_tricked)
	_skater.grab_started.connect(_on_tricked)
	_skater.spin_landed.connect(_on_tricked)


## Moves the nudge beside [param head] (the rider's head on screen).
func place_beside(head: Vector2, delta: float) -> void:
	if not _placed:
		_placed = true
		position = _anchored(head)
		return
	position = position.lerp(_anchored(head), 1.0 - exp(-FOLLOW_RATE * delta))


func _physics_process(_delta: float) -> void:
	var show := _wants_prompt()
	if show and not prompt_showing:
		if not _prompted:
			prompts_shown += 1
		_prompted = true
		_pulse = 0.0
	prompt_showing = show


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - delta, 0.0)
		var t := 1.0 - _flash_left / maxf(flash_seconds, 0.001)
		_show_word(no_trick_text, no_trick_color, false)
		_row.position.y = -flash_rise * t
		modulate.a = 1.0 - t * t
		scale = Vector2.ONE
		visible = _flash_left > 0.0
		_fit()
		return
	if not prompt_showing:
		visible = false
		return
	_pulse += delta
	_key_label.text = InputBindings.prompt(&"trick")
	_show_word(prompt_text, prompt_color, true)
	_row.position.y = 0.0
	var beat := 0.5 + 0.5 * sin(_pulse * TAU * pulse_rate)
	scale = Vector2.ONE * (1.0 + pulse_scale * beat)
	modulate.a = clampf(_pulse / 0.12, 0.0, 1.0)
	visible = true
	_fit()


func _wants_prompt() -> bool:
	if not active or _skater == null or not is_instance_valid(_skater):
		return false
	if not (_skater.is_airborne() and _skater.tricks_enabled and _skater.input_enabled):
		return false
	if _tricked or _skater.current_trick != TrickCatalog.NO_TRICK \
			or _skater.current_grab != TrickCatalog.NO_TRICK:
		return false
	if _skater.air_time < prompt_delay:
		return false
	if _skater.grind_ability != null and _skater.grind_ability.is_active():
		return false
	if _skater.grapple_ability != null and _skater.grapple_ability.enabled \
			and _skater.grapple_ability.is_active():
		return false
	if prompt_showing:
		return true
	return _skater.air_time_left() >= _skater.trick_length(QUICK_TRICK)


func _on_took_off() -> void:
	_reset_air()


func _on_tricked(_id: StringName) -> void:
	_tricked = true
	prompt_showing = false


func _on_landed(_clean: bool) -> void:
	if _prompted and not _tricked and active:
		no_trick_flashes += 1
		_flash_left = flash_seconds
	_reset_air()


func _reset_air() -> void:
	_tricked = false
	_prompted = false
	prompt_showing = false


func _show_word(text: String, colour: Color, with_key: bool) -> void:
	_word_label.text = text
	_word_label.add_theme_color_override("font_color", colour)
	_key_label.visible = with_key


## Sizes the row to its text and pivots round its middle so the pulse grows in place.
func _fit() -> void:
	_row.reset_size()
	size = _row.size
	pivot_offset = size * 0.5


func _anchored(head: Vector2) -> Vector2:
	var at := head + ANCHOR_OFFSET - Vector2(size.x, size.y * 0.5)
	var screen := get_viewport_rect().size
	return at.clamp(Vector2.ONE * SCREEN_MARGIN,
			(screen - size - Vector2.ONE * SCREEN_MARGIN).max(Vector2.ONE * SCREEN_MARGIN))


func _make_label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FontLibrary.ui_font(WEIGHT))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	return label
