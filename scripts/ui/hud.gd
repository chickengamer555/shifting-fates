class_name Hud
extends CanvasLayer
## In-game overlay: one chrome capsule bar across the top (score, goal progress, unlocked
## abilities) in the Chrome Halo look ([ChromeKit]), the combo read-out beside the skater and
## the grind balance meter (also the manual's balance).
##
## Hand it what to show with [method bind]; it never searches the tree. Score, goal and
## combo come from the [ScoreKeeper]'s signals; ability state (grind balance, fuel, hooks)
## is read each frame from the bound [Skater]'s abilities.
## [br]- The %TopStrip shows the score, the goal bar with "points / goal", and the rocket
##   fuel and grapple hooks only once those abilities are unlocked.
## [br]- The %ComboPopup ([ComboPopup]) floats beside the skater (its head projected through
##   the active camera) only while a combo is scoring: the multiplier has risen or points are
##   pending. It then flashes the banked points or "Bailed" and fades.
## [br]- The [TrickNudge] (made here, named TrickNudge) pulses the trick key beside the rider
##   when an air goes by without a trick, and flashes "NO TRICK" when it lands so; only
##   while [member shows_score] is on.
## [br]- The %GrindMeter shows only while grinding, right under the rider on screen.
## [br]- The %Crosshair ([Crosshair]) marks where a hook would go once the grapple is
##   unlocked: on the grapple's aim point as the camera sees it while there is one, else on
##   the aim pixel (the screen centre, or the free cursor). Round it it shows whether a press
##   would stick and each hook's state (ready or stuck; there is no cooldown). The strip's
##   hook lights ([HookPip]) repeat the hooks' state: lit, glowing gold while a hook is
##   ready, a dark socket while it is stuck.
## [br]- The %DashPip ([DashPip]) sits just under the screen centre once the shift dash is
##   unlocked: it empties on a dash and refills over its cooldown, gold when ready.
## [br]- The %SpeedLines ([SpeedLines]) streak in from the edges and widen the view as the
##   bound skater goes fast.
## [br]With [member shows_score] off (a level where nothing scores, the intro) the strip shows
##   no score or goal and the combo read-out never comes up.
## [br]The [ZoneHud] (made here, named ZoneHud, behind everything else) shows the combo meter
##   on the left, and the [StyleZone]'s chrome screen, notes, zone bar and orb. While the zone is
##   on, the combo read-out goes mega above the rider's head ([method ComboPopup.set_mega]).
## [br]The rocket fuel is a chunky [FuelBar] that glows once it is full.
## [br]Numbers are always drawn in [method FontLibrary.ui_font]; captions in
## [method FontLibrary.title_font]; only the rank's letters use the combo font. On the bar the
## score is chrome in a dark sunken pill; captions and the goal figures are inked onto the
## chrome; the goal bar fills with gold.

## Inter weights for the score and the small numbers.
const SCORE_WEIGHT := 800
const SMALL_WEIGHT := 700
## Cinzel weight and letter spacing (px) for the strip's small captions.
const CAPTION_WEIGHT := 900
const CAPTION_SPACING := 2
## Where the combo read-out goes when there is no camera to project through.
const FALLBACK_ANCHOR := Vector2(0.58, 0.55)
const BASE_MULTIPLIER := 1.0
## Gap (px) between the rider's head on screen and the right edge of a pinned score.
const SCORE_BESIDE_GAP := 40.0

## How the goal is written: points so far, then the goal.
@export var goal_format: String = "%d / %d"
## How the goal reads in a level with no point goal (threshold 0): points only.
@export var goal_free_format: String = "%d / free"
## Height above the skater's origin (m) the combo read-out is placed beside (the rider's
## head; the rider stands about 2.6 m tall).
@export var head_height: float = 2.55
## Colour of a hook light while that hook is stuck (a dark socket: the hook is out).
@export var hook_on_color: Color = Color("#16202f")
## How fast (1/s) the crosshair glides to a new aim point (Swing V4.5: no harsh snap); it
## jumps only when a target appears from none.
@export var aim_glide_rate: float = 20.0
## Colour of a hook light while that hook is free and ready (lit gold; a bright colour makes
## the [HookPip] glow).
@export var hook_off_color: Color = Color("#ffc94d")

## Score, goal and combo on show. Off where nothing scores (the intro).
var shows_score: bool = true:
	set = set_shows_score

var _skater: Skater = null
## Where the crosshair is drawn now (it glides toward the aim), and whether it had a target.
var _aim_shown: Vector2 = Vector2.ZERO
var _aim_had_target: bool = false
var _frame_delta: float = 0.0
var _keeper: ScoreKeeper = null
## True while [method pin_score] has the score beside the rider.
var _score_pinned: bool = false
## The score's place in the top bar, kept while it is pinned.
var _score_home: Vector2 = Vector2.ZERO

## What a paid grapple hook spent: the colour, size (px), rise (px) and life (s) of the
## floating "-points" / "-0.2x", and how long the combo read-out flashes.
@export var spent_color: Color = Color(1.0, 0.32, 0.28, 1.0)
@export var spent_font_size: int = 22
@export var spent_rise: float = 40.0
@export var spent_float_seconds: float = 0.9
@export var spent_flash_seconds: float = 0.45

@onready var _top_strip: Control = %TopStrip
@onready var _combo_popup: ComboPopup = %ComboPopup
## A bail was heard and its banked points are due on the same frame.
var _bail_pending: bool = false
@onready var _score_label: Label = %ScoreLabel
@onready var _goal_bar: ProgressBar = %GoalBar
@onready var _goal_label: Label = %GoalLabel
@onready var _score_group: Control = %TopStrip/ScoreGroup
@onready var _goal_group: Control = %TopStrip/GoalGroup
@onready var _grind_meter: GrindMeter = %GrindMeter
@onready var _fuel: Control = %Fuel
@onready var _fuel_bar: ProgressBar = %FuelBar
@onready var _grapple_hooks: Control = %GrappleHooks
@onready var _left_hook: ColorRect = %LeftHook
@onready var _right_hook: ColorRect = %RightHook
@onready var _crosshair: Crosshair = %Crosshair
@onready var _dash_pip: DashPip = %DashPip
@onready var _speed_lines: SpeedLines = %SpeedLines
## Made in [method _ready]; see [TrickNudge].
var trick_nudge: TrickNudge = null
## The balance meter under the rider while grinding or in a manual (the tutorial's prompt
## keeps clear of it).
var grind_meter: GrindMeter:
	get:
		return _grind_meter
## Made in [method _ready]; see [ZoneHud].
var zone_hud: ZoneHud = null


func _ready() -> void:
	set_meta("verify_unit", "Hud")
	trick_nudge = TrickNudge.new()
	trick_nudge.name = "TrickNudge"
	_combo_popup.get_parent().add_child(trick_nudge)
	zone_hud = ZoneHud.new()
	zone_hud.name = "ZoneHud"
	zone_hud.combo_popup = _combo_popup
	var root := _combo_popup.get_parent()
	root.add_child(zone_hud)
	# Behind the rest of the HUD: its chrome screen reads the frame drawn so far.
	root.move_child(zone_hud, 0)
	_apply_fonts()
	set_shows_score(shows_score)
	_show_abilities()


func _process(delta: float) -> void:
	_frame_delta = delta
	# The trick key does nothing in the style zone: no "Q TRICK!" nagging there.
	if trick_nudge != null:
		trick_nudge.active = shows_score and not (zone_hud != null and zone_hud.zone_showing())
	_show_abilities()
	_follow_combo(delta)
	_follow_nudge(delta)


## Shows [param skater]'s abilities and [param keeper]'s score from now on. Either may be
## null to show nothing for it.
func bind(skater: Skater, keeper: ScoreKeeper) -> void:
	if _keeper != null:
		_keeper.score_changed.disconnect(_on_keeper_score_changed)
		_keeper.combo_changed.disconnect(_on_keeper_combo_changed)
		_keeper.combo_banked.disconnect(_on_keeper_combo_banked)
		_keeper.combo.combo_failed.disconnect(_on_combo_failed)
		_keeper.hook_paid.disconnect(_on_keeper_hook_paid)
	_skater = skater
	_keeper = keeper
	_speed_lines.target = skater
	trick_nudge.bind(skater)
	zone_hud.bind(skater, keeper)
	if _keeper != null:
		_keeper.score_changed.connect(_on_keeper_score_changed)
		_keeper.combo_changed.connect(_on_keeper_combo_changed)
		_keeper.combo_banked.connect(_on_keeper_combo_banked)
		_keeper.combo.combo_failed.connect(_on_combo_failed)
		_keeper.hook_paid.connect(_on_keeper_hook_paid)
		_show_score(_keeper.score)
		_show_combo()
	_show_abilities()


## Shows or hides the score, the goal and the combo read-out.
## Carries the field of view [param fov] a portal crossing brought onto [param camera] into
## the speed widening (which would set its own at once); false when it does not widen that
## camera.
func carry_fov(camera: Camera3D, fov: float) -> bool:
	if _speed_lines == null or _speed_lines.camera != camera:
		return false
	_speed_lines.carry_fov(fov)
	return true


func set_shows_score(value: bool) -> void:
	shows_score = value
	if not is_node_ready():
		return
	_score_group.visible = value
	_goal_group.visible = value
	if trick_nudge != null:
		trick_nudge.active = value
	if zone_hud != null:
		zone_hud.active = value
	if not value:
		_combo_popup.set_scoring(false)
		_combo_popup.visible = false


## True while a combo is earning something: the multiplier has risen or points are pending.
func is_combo_scoring() -> bool:
	if not shows_score:
		return false
	if _keeper == null or not _keeper.combo.is_airborne():
		return false
	return _keeper.multiplier > BASE_MULTIPLIER or _keeper.combo.pending_points > 0


func _apply_fonts() -> void:
	_score_label.add_theme_font_override("font", FontLibrary.ui_font(SCORE_WEIGHT))
	_score_label.add_theme_stylebox_override("normal", ChromeKit.pill_style())
	ChromeKit.chrome_label(_score_label, false, 2, 1)
	var small := FontLibrary.ui_font(SMALL_WEIGHT)
	_goal_label.add_theme_font_override("font", small)
	ChromeKit.ink_label(_goal_label)
	var caption := FontLibrary.title_font(CAPTION_WEIGHT)
	if caption is FontVariation:
		(caption as FontVariation).spacing_glyph = CAPTION_SPACING
	for label: Node in _top_strip.find_children("*Caption", "Label"):
		(label as Label).add_theme_font_override("font", caption)
		ChromeKit.ink_label(label as Label)


func _show_combo() -> void:
	if _keeper == null:
		return
	_combo_popup.show_combo(_keeper.multiplier, _keeper.rank_name, _keeper.combo.pending_points)


func _show_score(score: int) -> void:
	_score_label.text = str(score)
	var goal := _keeper.goal if _keeper != null else null
	if goal == null:
		_goal_bar.value = 0.0
		_goal_label.text = ""
		return
	_goal_bar.value = goal.progress()
	if goal.threshold <= 0:
		_goal_label.text = goal_free_format % goal.points
	else:
		_goal_label.text = goal_format % [goal.points, goal.threshold]


func _show_abilities() -> void:
	var grind := _skater.grind_ability if _skater != null else null
	var rocket := _skater.rocket_boost if _skater != null else null
	var grapple := _skater.grapple_ability if _skater != null else null
	var manualling := _skater != null and _skater.current_manual != TrickCatalog.NO_TRICK
	_grind_meter.visible = (grind != null and grind.riding_meter()) or manualling
	if _grind_meter.visible:
		# The same meter balances a manual (nose to tail) as a grind.
		_grind_meter.balance = _skater.manual_balance if manualling else grind.balance
		_grind_meter.follow(_skater.global_position)
	_fuel.visible = rocket != null and rocket.enabled
	_fuel_bar.visible = _fuel.visible
	if _fuel.visible:
		_fuel_bar.value = rocket.fuel
	_grapple_hooks.visible = grapple != null and grapple.enabled
	# No crosshair over the rider in the style zone (the camera faces them; nothing to aim).
	_crosshair.visible = _grapple_hooks.visible \
			and not (zone_hud != null and zone_hud.zone_showing())
	var shift := _skater.shift_phase if _skater != null else null
	_dash_pip.visible = shift != null and shift.enabled
	if _dash_pip.visible:
		_dash_pip.fill = shift.get_charge()
	# Nothing to show on the strip (no score here, no abilities yet): no empty band either.
	_top_strip.visible = shows_score or _fuel.visible or _grapple_hooks.visible
	if _grapple_hooks.visible:
		_show_hooks(grapple)


## Copies the hooks' state onto the crosshair and the strip's hook lights.
func _show_hooks(grapple: GrappleAbility) -> void:
	_crosshair.hookable = grapple.target_hookable and grapple.target_affordable
	_crosshair.locked = grapple.target_hookable and not grapple.target_affordable
	if _keeper != null:
		_crosshair.free_hooks = _keeper.free_hooks
		# No free hooks any more (2026-11-29: hooks cost only combo): both halves gold.
		_crosshair.free_hooks_left = -1 if _keeper.unlimited_free_hooks \
				or _keeper.free_hooks <= 0 else _keeper.free_hooks_left
	# On the aim point while there is one, else where the hooks aim through: the cursor
	# when it is free, else the centre.
	var aim := grapple.aim_screen_point if grapple.aim_from_cursor else (
			_crosshair.get_parent_area_size() * 0.5)
	var camera := get_viewport().get_camera_3d()
	var has_target := grapple.target_hookable and camera != null \
			and not camera.is_position_behind(grapple.aim_point)
	if has_target:
		aim = camera.unproject_position(grapple.aim_point)
	if has_target and _aim_had_target:
		aim = _aim_shown.lerp(aim, 1.0 - exp(-aim_glide_rate * maxf(_frame_delta, 0.0)))
	_aim_shown = aim
	_aim_had_target = has_target
	_crosshair.position = aim - _crosshair.size * 0.5
	var lights: Array[ColorRect] = [_left_hook, _right_hook]
	for side: int in GrappleAbility.SIDES:
		var state := Crosshair.HookState.READY
		var light := hook_off_color
		if grapple.rope(side).attached:
			state = Crosshair.HookState.ATTACHED
			light = hook_on_color
		var meter := 1.0
		lights[side].color = light
		if side == GrappleAbility.Side.LEFT:
			_crosshair.left_state = state
			_crosshair.left_meter = meter
		else:
			_crosshair.right_state = state
			_crosshair.right_meter = meter


## Keeps the combo read-out up only while scoring, beside the skater's head on screen.
func _follow_combo(delta: float) -> void:
	var scoring := is_combo_scoring()
	if scoring:
		_show_combo()
	_combo_popup.set_scoring(scoring)
	var mega := zone_hud != null and zone_hud.zone_showing()
	_combo_popup.set_mega(mega)
	if _skater == null or not _combo_popup.visible:
		return
	var head := _skater.global_position + Vector3.UP * head_height
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		camera = _skater.camera
	var point := get_viewport().get_visible_rect().size * FALLBACK_ANCHOR
	if camera != null and not camera.is_position_behind(head):
		point = camera.unproject_position(head)
	if mega or _combo_popup.mega > 0.05:
		# Still above the head while the mega read-out eases back down.
		_combo_popup.place_above(point, delta)
	else:
		_combo_popup.place_beside(point, delta)


## Keeps the [TrickNudge] beside the skater's head on screen.
func _follow_nudge(delta: float) -> void:
	if _skater == null or not trick_nudge.visible:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		camera = _skater.camera
	var head := _skater.global_position + Vector3.UP * head_height
	var point := get_viewport().get_visible_rect().size * FALLBACK_ANCHOR
	if camera != null and not camera.is_position_behind(head):
		point = camera.unproject_position(head)
	trick_nudge.place_beside(point, delta)


## Places the combo read-out beside the skater's head as [param camera] sees it (the free cam
## calls this while the game is frozen). Returns false, leaving it where it is, when the
## head is behind the camera or off this HUD's screen.
func place_combo(camera: Camera3D, delta: float) -> bool:
	var point := _head_on_screen(camera)
	if not point.is_finite():
		return false
	_combo_popup.place_beside(point, delta)
	return true


## Moves the score out of the top bar to beside the skater's head (on the left, across from
## the combo read-out) as [param camera] sees it; the free cam calls this. Returns false,
## leaving it where it was, when the head is behind the camera or off this HUD's screen.
func pin_score(camera: Camera3D) -> bool:
	var point := _head_on_screen(camera)
	if not point.is_finite():
		return false
	if not _score_pinned:
		_score_home = _score_group.position
		_score_pinned = true
		_score_group.top_level = true
	var size := _score_group.get_combined_minimum_size()
	_score_group.size = size
	var target := point - Vector2(SCORE_BESIDE_GAP + size.x, size.y * 0.5)
	var screen := get_viewport().get_visible_rect().size
	_score_group.position = target.clamp(Vector2.ZERO, (screen - size).max(Vector2.ZERO))
	return true


## Puts a pinned score ([method pin_score]) back in the top bar.
func unpin_score() -> void:
	if not _score_pinned:
		return
	_score_pinned = false
	_score_group.top_level = false
	_score_group.position = _score_home


## The skater's head on screen as [param camera] sees it, or [code]Vector2.INF[/code] when
## it is behind the camera or off this HUD's screen.
func _head_on_screen(camera: Camera3D) -> Vector2:
	if _skater == null or camera == null:
		return Vector2.INF
	var head := _skater.global_position + Vector3.UP * head_height
	if camera.is_position_behind(head):
		return Vector2.INF
	var point := camera.unproject_position(head)
	if not get_viewport().get_visible_rect().has_point(point):
		return Vector2.INF
	return point


func _on_keeper_score_changed(score: int) -> void:
	_show_score(score)


func _on_keeper_combo_changed(_multiplier: float, _rank_name: String) -> void:
	_show_combo()


## A paid grapple hook: a red "-points" floats up from the score, and "-0.2x" from the combo
## read-out, which flashes red (free hooks never get here).
func _on_keeper_hook_paid(points: int, multiplier_cut: float) -> void:
	if points > 0:
		_float_cost("-%d" % points, _score_label)
	if multiplier_cut > 0.0:
		_float_cost("-%sx" % String.num(multiplier_cut, 1), _combo_popup)
		var flash := create_tween()
		_combo_popup.modulate = spent_color
		flash.tween_property(_combo_popup, "modulate", Color.WHITE, spent_flash_seconds)


## A small red [param text] that pops beside [param near], floats up and fades out.
func _float_cost(text: String, near: Control) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", spent_color)
	label.add_theme_font_size_override("font_size", spent_font_size)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	var rect := near.get_global_rect()
	label.position = Vector2(rect.end.x + 6.0, rect.position.y)
	var rise := create_tween().set_parallel(true)
	rise.tween_property(label, "position:y", label.position.y - spent_rise, spent_float_seconds)
	rise.tween_property(label, "modulate:a", 0.0, spent_float_seconds).set_ease(Tween.EASE_IN)
	rise.chain().tween_callback(label.queue_free)


func _on_keeper_combo_banked(points: int, clean: bool) -> void:
	if clean and shows_score:
		_combo_popup.flash_banked(points)
	elif not clean and _bail_pending:
		# A bail: "Bailed!", the full points sliced, then the quarter really paid.
		_bail_pending = false
		var full := _keeper.combo.last_full_points if _keeper != null else 0
		if full > 0 and shows_score:
			_combo_popup.flash_bail_cut(full, points)
		else:
			_combo_popup.flash_bailed()


func _on_combo_failed() -> void:
	# The banked points follow on the same frame ([method _on_keeper_combo_banked]).
	_bail_pending = _combo_popup.scoring or _combo_popup.visible
