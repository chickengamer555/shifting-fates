class_name ComboPopup
extends Control
## The combo read-out that floats beside the skater: multiplier, rank and pending points.
##
## The [Hud] places it each frame with [method place_beside] (the skater's head projected
## to the screen) and says when a combo is scoring with [method set_scoring]. It shows only
## while scoring; when the combo ends it flashes the banked points ([method flash_banked]) or
## [constant BAILED_TEXT] ([method flash_bailed]) and fades away. A bail that cost points
## plays the [BailSlice] instead ([method flash_bail_cut]): "Bailed!", the full points cut in
## two, the quarter that was paid. The read-out grows heavier
## and warmer as the multiplier rises.
## [br]Above the numbers it names the combo's latest moves ("Kickflip + Grind + Grapple"):
## tricks, spins, grabs and ability moves, read from the level's [ScoreKeeper]
## ([member ScoreKeeper.trick_names]), in heavy white with a dark outline.
## [br]All of its text (multiplier, rank, points, tricks, the bail) is drawn in
## [method FontLibrary.ui_font] (Inter), heavy and outlined so it reads over any scene. In the
## Chrome Halo look ([ChromeKit]) the multiplier is slanted chrome on a brown extrusion (its
## heat tints the chrome warmer), the rank and the flashes are gold chrome.
## [br]In the zone ([StyleZone]) it goes mega ([method set_mega]): it sits centred above the
## rider's head ([method place_above]), far bigger, never still, and every move shakes it
## hard ([method kick]).

const BAILED_TEXT := "Bailed"
## Where the read-out sits relative to the projected anchor point (px): right and above.
const ANCHOR_OFFSET := Vector2(56.0, -72.0)
## The read-out is kept this far (px) inside the screen and below the top strip.
const SCREEN_MARGIN := 24.0
const TOP_CLEARANCE := 84.0
## How quickly the read-out follows the skater on screen (1/s); high, but it smooths jitter.
const FOLLOW_RATE := 24.0
## Multiplier at which the read-out reaches its largest and warmest.
const FULL_HEAT_MULTIPLIER := 4.0
const BASE_MULTIPLIER := 1.0
## Seconds to fade in when a combo starts and out when it ends without points.
const FADE_SECONDS := 0.18
## Inter weights: the multiplier goes from [constant WARM_WEIGHT] to [constant HEAVY_WEIGHT]
## as it heats up; the rank and flashes are heavy, pending points semibold.
const WARM_WEIGHT := 700
const HEAVY_WEIGHT := 900
const MEDIUM_WEIGHT := 600
## How many of the combo's latest tricks are named, and how they are joined.
const TRICKS_SHOWN := 3
const TRICK_JOIN := " + "
## Outline (px) round the move names.
const TRICK_OUTLINE := 6
## The trick names are this share of the rank's font size.
const TRICK_FONT_SHARE := 0.72
## Canvas layer of the bank flash: the HUD's own layer (1), drawn over the world.
const BANK_FLASH_LAYER := 1
## Durations are clamped to at least this, so a zero setting never divides by zero.
const MIN_SECONDS := 0.001
## Forward slant of the multiplier (x shift per unit of height), like rendered italic chrome.
const SLANT := 0.2
## Extrusion depth (px) of the multiplier and of the rank and flashes.
const MULTIPLIER_DEPTH := 4
const RANK_DEPTH := 3

## How the multiplier is written, e.g. "x1.5".
@export var multiplier_format: String = "x%.1f"
## How pending and banked points are written.
@export var points_format: String = "+%d"
## Extra scale at [constant FULL_HEAT_MULTIPLIER] (0.7 = 70 % bigger).
@export var heat_scale: float = 0.7
## Scale the read-out pops to when the multiplier changes, then settles back.
@export var pop_scale: float = 1.12
@export var pop_seconds: float = 0.22
## Seconds a banked / bailed flash stays before it has faded out.
@export var flash_seconds: float = 1.1
## How far (px) a flash drifts up while it fades.
@export var flash_rise: float = 22.0
@export var cool_color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var hot_color: Color = Color(1.0, 0.8, 0.42, 1.0)
@export var banked_color: Color = Color(1.0, 0.86, 0.5, 1.0)
@export var bailed_color: Color = Color(1.0, 0.48, 0.42, 1.0)
## Screen flash when a combo banks: colour, strength (alpha) for a small and a big bank, the
## points that count as big, and how long it takes to fade (s). 0 strength = no flash.
@export var bank_flash_color: Color = Color(1.0, 0.86, 0.55, 1.0)
@export var bank_flash_min: float = 0.05
@export var bank_flash_max: float = 0.16
@export var bank_flash_big_points: int = 10000
@export var bank_flash_seconds: float = 0.35
## Light line drawn down the read-out's left edge (0 wide = none); also tints the tricks.
@export var accent_color: Color = Color(1.0, 0.92, 0.75, 0.55)
@export var accent_width: float = 0.0

## True while a combo is scoring (the read-out is up).
var scoring: bool = false
## True while a banked / bailed flash is on screen.
var flashing: bool:
	get:
		return _flash_left > 0.0
## The point the read-out was last placed beside (screen px), e.g. the skater's head.
var anchor: Vector2 = Vector2.ZERO
var _heat: float = 0.0
var _flash_left: float = 0.0
var _fade: Tween = null
var _pop: Tween = null
var _placed: bool = false
var _heavy_font: Font = null
var _keeper: ScoreKeeper = null
## The combo's latest trick names, above the numbers (made in [method _ready]).
var _trick_label: Label = null
## The full-screen bank flash (made in [method _ready]), on its own layer under the HUD text.
var bank_flash: ColorRect = null
var _bank_flash_tween: Tween = null
## The bail read-out (made in [method _ready]).
var bail_slice: BailSlice = null
var _tricks_shown: int = 0

@export_group("Mega")
## Extra scale at full mega (on top of the heat's).
@export var mega_extra_scale: float = 0.5
## How far (px) a [method kick] throws the read-out about, and how much it tilts (radians).
@export var mega_kick_pixels: float = 26.0
@export var mega_kick_tilt: float = 0.16
## The constant buzz (px) at full mega.
@export var mega_buzz_pixels: float = 3.0
## How fast (1/s) a kick's shake dies away, and mega eases in and out.
@export var mega_shake_decay: float = 7.0
@export var mega_ease_rate: float = 8.0
## Gap (px) between the head and the bottom of the read-out when above it.
@export var mega_head_gap: float = 70.0
## 0..1: how mega the read-out is now (eases to [member mega_target]).
var mega: float = 0.0
var mega_target: bool = false
## 0..1: what is left of the last kick's shake.
var shake: float = 0.0
var _stack_home: Vector2 = Vector2.ZERO
var _shake_rng := RandomNumberGenerator.new()

@onready var _stack: Control = %ComboStack
@onready var _multiplier_label: Label = %MultiplierLabel
@onready var _rank_label: Label = %RankLabel
@onready var _pending_label: Label = %PendingLabel
@onready var _flash_label: Label = %FlashLabel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0
	_flash_label.visible = false
	_heavy_font = FontLibrary.ui_font(HEAVY_WEIGHT)
	_multiplier_label.add_theme_font_override("font", _slanted(WARM_WEIGHT))
	_pending_label.add_theme_font_override("font", FontLibrary.ui_font(MEDIUM_WEIGHT))
	_rank_label.add_theme_font_override("font", _heavy_font)
	_flash_label.add_theme_font_override("font", _heavy_font)
	ChromeKit.chrome_label(_multiplier_label, false, MULTIPLIER_DEPTH)
	ChromeKit.chrome_label(_rank_label, true, RANK_DEPTH)
	ChromeKit.chrome_label(_flash_label, true, RANK_DEPTH)
	_add_trick_label()
	_add_bank_flash()
	bail_slice = BailSlice.new()
	bail_slice.name = "BailSlice"
	add_child(bail_slice)
	bail_slice.finished.connect(_on_bail_slice_finished)
	_stack_home = _stack.position


func _process(delta: float) -> void:
	_show_tricks()
	_shake_stack(delta)
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	var t := 1.0 - _flash_left / maxf(flash_seconds, MIN_SECONDS)
	_flash_label.position.y = -flash_rise * t
	_flash_label.modulate.a = 1.0 - smoothstep(0.45, 1.0, t)
	if _flash_left <= 0.0:
		_flash_label.visible = false
		if not scoring:
			visible = false
			modulate.a = 0.0


func _draw() -> void:
	if not _stack.visible or accent_width <= 0.0:
		return
	var top := _stack.position.y + 6.0
	var bottom := _stack.position.y + _stack.size.y - 4.0
	var faded := Color(accent_color, 0.0)
	draw_polyline_colors(PackedVector2Array([Vector2(0.0, top), Vector2(0.0, bottom)]),
		PackedColorArray([accent_color, faded]), accent_width, true)


## Shows the combo's [param multiplier], [param rank] and [param pending] points.
func show_combo(multiplier: float, rank: String, pending: int) -> void:
	var text := multiplier_format % multiplier
	var changed := text != _multiplier_label.text
	_multiplier_label.text = text
	_pending_label.text = points_format % pending if pending > 0 else ""
	_heat = clampf((multiplier - BASE_MULTIPLIER) / (FULL_HEAT_MULTIPLIER - BASE_MULTIPLIER),
		0.0, 1.0)
	if rank != _rank_label.text:
		_rank_label.text = rank
		var weight := roundi(lerpf(WARM_WEIGHT, HEAVY_WEIGHT, _heat))
		_multiplier_label.add_theme_font_override("font", _slanted(weight))
	var tint := cool_color.lerp(hot_color, _heat)
	_multiplier_label.add_theme_color_override("font_color", tint)
	if changed and scoring:
		_punch()
	else:
		_stack.scale = Vector2.ONE * _rest_scale()


## Shows the read-out while [param active], fades it out otherwise (unless a flash is up).
func set_scoring(active: bool) -> void:
	if active == scoring:
		return
	scoring = active
	if active:
		_flash_left = 0.0
		_flash_label.visible = false
		if bail_slice != null:
			bail_slice.stop()
		_stack.visible = true
		visible = true
		_fade_to(1.0)
	elif _flash_left <= 0.0:
		_fade_to(0.0)


## Places the read-out beside [param point] (screen px), kept on screen: on the point's right,
## or on its left when the read-out (a long trick chain, a hot scale) won't fit there.
func place_beside(point: Vector2, delta: float) -> void:
	anchor = point
	var screen := get_viewport_rect().size
	var width := drawn_width()
	var target := point + ANCHOR_OFFSET
	var right_edge := screen.x - SCREEN_MARGIN
	if target.x + width > right_edge:
		target.x = point.x - ANCHOR_OFFSET.x - width
	target.x = clampf(target.x, SCREEN_MARGIN, maxf(right_edge - width, SCREEN_MARGIN))
	target.y = clampf(target.y, TOP_CLEARANCE, screen.y - SCREEN_MARGIN - size.y)
	if not _placed or not visible:
		position = target
		_placed = true
	else:
		position = position.lerp(target, 1.0 - exp(-FOLLOW_RATE * delta))


## Width (px) the read-out takes on screen at its resting scale, trick names included.
func drawn_width() -> float:
	return maxf(_stack.position.x + _stack.size.x * _rest_scale(), size.x)


## The combo ended clean: flashes [param points] and fades out.
func flash_banked(points: int) -> void:
	_flash(points_format % points, banked_color)
	_flash_screen(points)


func _add_bank_flash() -> void:
	var layer := CanvasLayer.new()
	layer.name = "BankFlashLayer"
	layer.layer = BANK_FLASH_LAYER
	add_child(layer)
	bank_flash = ColorRect.new()
	bank_flash.name = "BankFlash"
	bank_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bank_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	bank_flash.color = Color(bank_flash_color, 0.0)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	bank_flash.material = additive
	layer.add_child(bank_flash)


## Flashes the screen warm for a bank of [param points] (stronger for bigger banks, log scale).
func _flash_screen(points: int) -> void:
	if bank_flash == null or bank_flash_max <= 0.0 or points <= 0:
		return
	var big := log(float(maxi(bank_flash_big_points, 2)))
	var share := clampf(log(float(maxi(points, 1))) / big, 0.0, 1.0)
	var strength := lerpf(bank_flash_min, bank_flash_max, share)
	if _bank_flash_tween != null:
		_bank_flash_tween.kill()
	bank_flash.color = Color(bank_flash_color, strength)
	_bank_flash_tween = create_tween()
	_bank_flash_tween.tween_property(bank_flash, "color:a", 0.0,
			maxf(bank_flash_seconds, MIN_SECONDS)).set_ease(Tween.EASE_OUT) \
			.set_trans(Tween.TRANS_CUBIC)


## The combo ended in a bail that paid [param paid] of [param full] points: plays the
## [BailSlice] ("Bailed!", the full points sliced, the paid points).
func flash_bail_cut(full: int, paid: int) -> void:
	scoring = false
	if _fade != null:
		_fade.kill()
	_stack.visible = false
	_flash_label.visible = false
	queue_redraw()
	visible = true
	modulate.a = 1.0
	bail_slice.position = Vector2(_flash_label.position.x - 18.0, -24.0)
	bail_slice.play(full, paid)
	_flash_left = bail_slice.duration()


func _on_bail_slice_finished() -> void:
	if not scoring and _flash_left <= 0.0:
		visible = false
		modulate.a = 0.0


## The combo ended in a bail: flashes [constant BAILED_TEXT] and fades out.
func flash_bailed() -> void:
	_flash(BAILED_TEXT, bailed_color)


func _flash(text: String, colour: Color) -> void:
	scoring = false
	if _fade != null:
		_fade.kill()
	_stack.visible = false
	queue_redraw()
	visible = true
	modulate.a = 1.0
	_flash_label.text = text
	_flash_label.add_theme_color_override("font_color", colour)
	_flash_label.position.y = 0.0
	_flash_label.modulate.a = 1.0
	_flash_label.visible = true
	_flash_left = flash_seconds


## Names the combo's latest tricks, e.g. "Kickflip + Melon Grab" ("" hides the line).
func show_tricks(names: PackedStringArray) -> void:
	# Mega (the zone): only the trick just done, big; a chain would run off the screen.
	var shown := 1 if mega_target else TRICKS_SHOWN
	var latest := names.slice(maxi(names.size() - shown, 0))
	var text := TRICK_JOIN.join(latest)
	if names.size() > shown and not mega_target:
		text = "... " + text
	_trick_label.text = text
	_trick_label.visible = not text.is_empty()


func _add_trick_label() -> void:
	_trick_label = Label.new()
	_trick_label.name = "TrickLabel"
	_trick_label.add_theme_font_override("font", FontLibrary.ui_font(HEAVY_WEIGHT))
	var font_size := roundi(_rank_label.get_theme_font_size("font_size") * TRICK_FONT_SHARE)
	_trick_label.add_theme_font_size_override("font_size", maxi(font_size, 12))
	_trick_label.add_theme_constant_override("outline_size", TRICK_OUTLINE)
	_trick_label.add_theme_color_override("font_outline_color", ChromeKit.OUTLINE_COLOR)
	_trick_label.add_theme_color_override("font_color", Color.WHITE)
	_trick_label.visible = false
	_stack.add_child(_trick_label)
	_stack.move_child(_trick_label, 0)


## While scoring, follows the level's ScoreKeeper's trick names.
func _show_tricks() -> void:
	if not scoring:
		return
	if _keeper == null or not is_instance_valid(_keeper):
		_keeper = get_tree().get_first_node_in_group(ScoreKeeper.GROUP) as ScoreKeeper
		if _keeper == null:
			return
	if _keeper.trick_names_version != _tricks_shown:
		_tricks_shown = _keeper.trick_names_version
		show_tricks(_keeper.trick_names)


## Inter at [param weight], slanted forward by [constant SLANT].
static func _slanted(weight: int) -> Font:
	var font := FontLibrary.ui_font(weight)
	if font is FontVariation:
		(font as FontVariation).variation_transform = Transform2D(Vector2.RIGHT,
			Vector2(SLANT, 1.0), Vector2.ZERO)
	return font


func _fade_to(alpha: float) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", alpha, FADE_SECONDS)
	if alpha <= 0.0:
		_fade.tween_callback(_hide_unless_scoring)
	queue_redraw()


func _hide_unless_scoring() -> void:
	if not scoring and _flash_left <= 0.0:
		visible = false


func _rest_scale() -> float:
	return 1.0 + heat_scale * _heat + mega_extra_scale * mega


## Turns the zone's mega read-out on or off (it eases in and out).
func set_mega(on: bool) -> void:
	if on != mega_target:
		_tricks_shown = -1
	mega_target = on


## A move in the zone: the read-out jumps, tilts and punches bigger.
func kick() -> void:
	shake = 1.0
	if scoring:
		_punch()


## Places the read-out centred above [param point] (the head on screen), kept on screen. In
## mega the stack scales about its centre, so this places that centre.
func place_above(point: Vector2, delta: float) -> void:
	anchor = point
	var screen := get_viewport_rect().size
	var half := _stack.size * _rest_scale() * 0.5
	var centre := Vector2(point.x, point.y - mega_head_gap - half.y)
	if half.x * 2.0 > screen.x - SCREEN_MARGIN * 2.0:
		centre.x = screen.x * 0.5
	else:
		centre.x = clampf(centre.x, SCREEN_MARGIN + half.x, screen.x - SCREEN_MARGIN - half.x)
	centre.y = clampf(centre.y, TOP_CLEARANCE + half.y, maxf(screen.y - SCREEN_MARGIN - half.y,
		TOP_CLEARANCE + half.y))
	var target := centre - _stack_home - _stack.size * 0.5
	if not _placed or not visible:
		position = target
		_placed = true
	else:
		position = position.lerp(target, 1.0 - exp(-FOLLOW_RATE * delta))


func _shake_stack(delta: float) -> void:
	var goal := 1.0 if mega_target else 0.0
	var was := mega
	mega = lerpf(mega, goal, 1.0 - exp(-mega_ease_rate * delta))
	if absf(mega - goal) < 0.01:
		mega = goal
	shake *= exp(-mega_shake_decay * delta)
	if shake < 0.01:
		shake = 0.0
	if mega <= 0.0 and shake <= 0.0:
		if was > 0.0:
			# Back to the normal read-out: still, untilted, its normal size and pivot.
			_stack.position = _stack_home
			_stack.rotation = 0.0
			_stack.pivot_offset = Vector2(0.0, _stack.size.y)
			_stack.scale = Vector2.ONE * _rest_scale()
		return
	var jolt := mega_kick_pixels * shake * shake + mega_buzz_pixels * mega
	_stack.position = _stack_home + Vector2(_shake_rng.randf_range(-1.0, 1.0),
		_shake_rng.randf_range(-1.0, 1.0)) * jolt
	_stack.pivot_offset = _stack.size * 0.5
	_stack.rotation = _shake_rng.randf_range(-1.0, 1.0) * mega_kick_tilt * shake
	if _pop == null or not _pop.is_running():
		_stack.scale = Vector2.ONE * _rest_scale()


func _punch() -> void:
	if _pop != null:
		_pop.kill()
	_stack.pivot_offset = _stack.size * 0.5 if mega_target else Vector2(0.0, _stack.size.y)
	_stack.scale = Vector2.ONE * _rest_scale() * pop_scale
	_pop = create_tween()
	_pop.tween_property(_stack, "scale", Vector2.ONE * _rest_scale(), pop_seconds) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
