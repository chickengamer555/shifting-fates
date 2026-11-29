extends "res://scripts/dev/ride_check_bot.gd"
## Dev-only real-play checks for the shift dash and the rocket boost's air refill, on level
## 1's flat run, through real InputEventKey / InputEventMouseButton
## only (the skater is only placed at the start spot, as a spawn does).
##
## Scenarios ([member scenario]):
## [br]- [code]air_refill[/code]: middle mouse held until the tank is under half, let go,
##   Space tapped (a jump). [member air_refill_rate] is the fuel gained per second on
##   airborne frames; [member ground_refill_rate] the same on rolling frames before the jump.
## [br]- [code]dash_up_ground[/code]: Shift held 0.5 s, arrow up held 0.9 s (the camera at its
##   highest pitch), then C tapped. [member dash_rise] = highest the body got above where it
##   dashed from within 1 s.
## [br]- [code]dash_up_air[/code]: as above but Space tapped first; C once airborne.
## [br]- [code]dash_down_ground[/code]: as dash_up_ground with arrow down held: the dash
##   stays on the ground ([member dash_rise], [member dash_forward]).
## [br]- [code]hook_dash[/code] / [code]hook_swing[/code]: a 1 m thick hookable slab is put
##   [constant SLAB_HEIGHT] m over level 1's flat run (the run has nothing overhead to hook).
##   Shift pushes 1 s, arrow up 0.5 s, Space jumps, the left mouse button hooks the slab at the
##   crosshair and stays held. hook_dash taps C [constant DASH_AFTER] s after the hook sticks;
##   hook_swing never dashes (the same swing for comparison). [member hooked_after_dash] =
##   the rope was still stuck 0.3 s after the dash (or that moment); [member swing_speed] the
##   body's speed then; [member speed_before_dash] its speed the frame before;
##   [member dash_gain] the difference.
## [br]- [code]land_slide[/code] / [code]land_slow[/code] / [code]land_ollie[/code]: the
##   landing grind. Shift pushes with the rocket boost (middle mouse) held until the board
##   rolls at [constant FAST_SPEED] m/s or more (land_slow: Shift only), then Space is held
##   [constant SPRING_HOLD] s for a full spring jump (about 4 m up: a slide needs a drop of
##   GrindAbility.min_grind_drop) and let go (land_ollie: tapped, a small ollie). No grind
##   key: the slide is automatic (2026-11-29, user: "just actually remove the grind
##   button", "only trigger if you fell from a high height"). [member land_speed] = speed on the landing frame, [member slid] = the landing
##   slide ran, [member slide_speed] = speed 0.6 s after landing, [member combo_open_late] =
##   the combo was still open 1.2 s after landing (past the 0.75 s chain window),
##   [member slide_peak] the top speed in the 0.25 s after landing (the slide's kick),
##   [member meter_seen] the HUD grind meter showed, [member slide_turn] how far (degrees)
##   the travel turned while A was held 0.4 s into the slide (it runs straight).
## [br]- [code]bail[/code]: Shift pushes 1 s, Space jumps, Q + S (back flip) is tapped as it
##   leaves the ground and again 0.12 s later (a double back flip that can't finish in an
##   ollie), so it lands mid-flip. [member bail_full] / [member bail_paid] = the combo's
##   points before / after the bail; [member slice_title], [member slice_old],
##   [member slice_new] what the HUD's bail read-out showed, [member slice_played] whether it
##   played. [code]no_bail[/code]: the same ollie with no trick (a clean landing).
## [br]- [code]dash_fx[/code]: Shift held, C tapped. [member ghost_peak] = most afterimages
##   alive at once, [member ghosts_left] how many are left 1 s later; [member pip_low] the
##   dash pip's lowest fill and [member pip_end] its fill once the cooldown has run out,
##   [member pip_seen] whether the pip showed while the shift was ready.

## Fuel gained per second while airborne / rolling and not boosting.
var air_refill_rate: float = -1.0
var ground_refill_rate: float = -1.0
## Highest the body rose (m) above the dash's start point within 1 s of it.
var dash_rise: float = 0.0
## Flat distance (m) from the dash's start point 0.3 s after it.
var dash_forward: float = 0.0
## Afterimages alive at once (most), and still alive 1 s after the dash.
var ghost_peak: int = 0
var ghosts_left: int = -1
## Hook + dash: still stuck 0.3 s after the dash, and speed then / just before it.
var hooked_after_dash: bool = false
var swing_speed: float = 0.0
var speed_before_dash: float = 0.0
## Whether the dash fired (hook_dash).
var dashed_on_rope: bool = false
## swing_speed - speed_before_dash (m/s).
var dash_gain: float = 0.0

## Air dash downwards: metres dropped in 0.2 s, downward speed then, the view's y.
var dash_drop: float = 0.0
var dash_down_speed: float = 0.0
var drop_view_y: float = 0.0
## Landing grind read-outs.
var land_speed: float = 0.0
var slid: bool = false
var slide_speed: float = 0.0
var combo_open_late: bool = false
var slide_peak: float = 0.0
var meter_seen: bool = false
var slide_turn: float = 0.0
## Bail read-outs.
var bail_full: int = -1
var bail_paid: int = -1
var slice_title: String = ""
var slice_old: String = ""
var slice_new: String = ""
var slice_played: bool = false
## bail_paid / bail_full, and whether the read-out's numbers were exactly those.
var bail_ratio: float = -1.0
var slice_matches: bool = false
## The first combo banked with points in the bail scenario: its points, its full points
## (before any bail cut) and whether it landed clean.
var first_bank_points: int = -1
## Tests only (a lie-catcher): when >= 0, the skater's landing and catch turn fractions are
## set to this before the bail scenarios ride.
var force_turn_fraction: float = -1.0
## Tests only: when >= 0, the style zone meter is set to this before the bail scenarios ride
## (so a loss can show). meter_start / meter_low / meter_end: the meter then, its lowest
## while the tricks ride, and when the run ends.
var start_meter: float = -1.0
var meter_start: float = -1.0
var meter_low: float = 2.0
var meter_end: float = -1.0
## trick_spam: metres the rider is lifted straight up just after take-off (test setup: a
## long air for many tricks), and how many rounds of four flips it taps.
var spam_lift: float = 0.0
var spam_rounds: int = 1
var first_bank_full: int = -1
var first_bank_clean: bool = false

## The HUD dash pip: shown while the dash is ready, lowest fill, fill once recharged.
var pip_seen: bool = false
var pip_low: float = 2.0
var pip_end: float = -1.0

const KEY_DASH := KEY_E
## Sign only: negative looks up, positive down (arrow keys held to the pitch limit).
const LOOK_FULL := 900.0
## Height (m) of the hook slab over the flat run, and seconds on the rope before the dash.
const SLAB_HEIGHT := 18.0
const DASH_AFTER := 0.35
## Rolling speed (m/s) the boosted run-up waits for before the jump.
const FAST_SPEED := 25.0
## Seconds Space is held for a full spring jump (the skater's charge_time is 0.6).
const SPRING_HOLD := 0.7
## Height (m) the downward air dash starts above the flat run.
const DROP_HEIGHT := 20.0


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "DashPolish")
	super._ready()


func _run() -> void:
	await _wait(0.5)
	match scenario:
		"air_refill":
			await _air_refill()
		"dash_up_ground":
			await _dash_from(false, -LOOK_FULL)
		"dash_up_air":
			await _dash_from(true, -LOOK_FULL)
		"dash_down_ground":
			await _dash_from(false, LOOK_FULL)
		"dash_down_air":
			await _dash_down_air(true)
		"fall_no_dash":
			await _dash_down_air(false)
		"dash_fx":
			await _dash_fx()
		"hook_dash":
			await _hook_dash(true)
		"hook_swing":
			await _hook_dash(false)
		"land_slide":
			await _land_slide(true, true)
		"land_slow":
			await _land_slide(false, true)
		"land_ollie":
			await _land_slide(true, false)
		"bail":
			await _bail(true)
		"no_bail":
			await _bail(false)
		"late_trick":
			await _bail(true, true)
		"trick_spam":
			await _bail(true, false, true)
	_release_all()
	_boost_button(false)
	_finish(PackedStringArray())


func _air_refill() -> void:
	await _ready_on_flat()
	_key(KEY_PUSH, true)
	await _wait(0.3)
	_boost_button(true)
	var rocket := skater.rocket_boost
	await _until(func() -> bool: return rocket.fuel < 0.5, 4.0)
	_boost_button(false)
	await get_tree().physics_frame
	var ground_gain := 0.0
	var ground_time := 0.0
	var last := rocket.fuel
	for i in 20:
		await get_tree().physics_frame
		if skater.is_on_floor() and not skater.is_airborne():
			ground_gain += rocket.fuel - last
			ground_time += get_physics_process_delta_time()
		last = rocket.fuel
	ground_refill_rate = ground_gain / ground_time if ground_time > 0.0 else -1.0
	_key(KEY_JUMP, true)
	await _wait(0.12)
	_key(KEY_JUMP, false)
	var air_gain := 0.0
	var air_time := 0.0
	last = rocket.fuel
	var end := _time + 3.0
	while _time < end:
		await get_tree().physics_frame
		var airborne := skater.is_airborne() and not skater.is_on_floor()
		if airborne and not rocket.boosting:
			air_gain += rocket.fuel - last
			air_time += get_physics_process_delta_time()
		elif air_time > 0.2 and not airborne:
			break
		last = rocket.fuel
	air_refill_rate = air_gain / air_time if air_time > 0.1 else -1.0
	_log("REFILL ground=%.3f/s air=%.3f/s (air %.2fs)" % [ground_refill_rate,
		air_refill_rate, air_time])


func _dash_from(airborne: bool, look_y: float) -> void:
	await _ready_on_flat()
	_key(KEY_PUSH, true)
	await _wait(0.5)
	# Headless Godot ignores mouse capture (mouse motion never reaches the look), so the
	# look keys (arrow up / down, also the pad's right stick) pitch the camera instead.
	var look_key := KEY_UP if look_y < 0.0 else KEY_DOWN
	_key(look_key, true)
	await _wait(0.9)
	_key(look_key, false)
	if airborne:
		_key(KEY_JUMP, true)
		await _wait(0.12)
		_key(KEY_JUMP, false)
		await _until(func() -> bool: return skater.is_airborne() and not skater.is_on_floor(), 1.0)
		await _wait(0.1)
	var from := skater.global_position
	_log("AIM pitch=%.2f view=%s mouse_mode=%d floor=%s" % [
		skater.camera_rig.spring_arm.rotation.x, _v(-skater.camera.global_basis.z),
		Input.mouse_mode, skater.is_on_floor()])
	await _tap(KEY_DASH, 0.06)
	var end := _time + 1.0
	var forward_at := _time + 0.24
	while _time < end:
		await get_tree().physics_frame
		dash_rise = maxf(dash_rise, skater.global_position.y - from.y)
		if _time <= forward_at:
			dash_forward = _flat_distance(skater.global_position, from)
	_log("DASH air=%s look=%.0f rise=%.2f forward=%.2f count=%d" % [airborne, look_y,
		dash_rise, dash_forward, skater.shift_phase.activation_count])


func _hook_dash(dash: bool) -> void:
	await _ready_on_flat()
	_add_slab()
	_key(KEY_PUSH, true)
	await _wait(1.0)
	_key(KEY_UP, true)
	await _wait(0.5)
	_key(KEY_UP, false)
	_key(KEY_JUMP, true)
	await _wait(0.12)
	_key(KEY_JUMP, false)
	await _wait(0.1)
	var grapple := skater.grapple_ability
	_mouse_button(MOUSE_BUTTON_LEFT, true)
	var stuck := await _until(func() -> bool: return grapple.is_active(), 0.5)
	await _wait(DASH_AFTER)
	speed_before_dash = skater.velocity.length()
	var count := skater.shift_phase.activation_count
	if dash:
		await _tap(KEY_DASH, 0.06)
		dashed_on_rope = skater.shift_phase.activation_count > count
		await _wait(0.24)
	else:
		await _wait(0.3)
	hooked_after_dash = grapple.is_active()
	swing_speed = skater.velocity.length()
	dash_gain = swing_speed - speed_before_dash
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	_log("HOOKDASH dash=%s stuck=%s dashed=%s before=%.1f after=%.1f hooked=%s at %s" % [
		dash, stuck, dashed_on_rope, speed_before_dash, swing_speed, hooked_after_dash,
		_v(skater.global_position)])


func _land_slide(fast: bool, spring: bool) -> void:
	await _ready_on_flat()
	_key(KEY_PUSH, true)
	if fast:
		_boost_button(true)
		await _until(func() -> bool: return skater.speed >= FAST_SPEED, 5.0)
	else:
		await _wait(2.0)
	_boost_button(false)
	_key(KEY_JUMP, true)
	await _wait(SPRING_HOLD if spring else 0.12)
	_key(KEY_JUMP, false)
	await _until(func() -> bool: return skater.is_airborne(), 1.0)
	await _until(func() -> bool: return not skater.is_airborne() and skater.is_on_floor(), 3.0)
	land_speed = skater.speed
	var landed_at := _time
	var keeper := (level as LevelController).score_keeper
	var meter := (level as LevelController).hud.find_child("GrindMeter", true, false) \
		as Control
	var turn_from := Vector3.ZERO
	while _time < landed_at + 1.2:
		await get_tree().physics_frame
		var now_sliding: bool = skater.grind_ability.get("sliding") == true
		slid = slid or now_sliding
		meter_seen = meter_seen or (now_sliding and meter != null and meter.visible)
		if _time <= landed_at + 0.25:
			slide_peak = maxf(slide_peak, skater.speed)
		if _time <= landed_at + 0.6:
			slide_speed = skater.speed
		if now_sliding and turn_from.is_zero_approx() and _time >= landed_at + 0.2:
			turn_from = _flat_dir(skater.velocity)
			_key(KEY_A, true)
		if not turn_from.is_zero_approx() and _time <= landed_at + 0.6 and now_sliding:
			slide_turn = maxf(slide_turn, rad_to_deg(turn_from.angle_to(_flat_dir(
				skater.velocity))))
		if _time > landed_at + 0.6:
			_key(KEY_A, false)
	combo_open_late = keeper != null and (keeper.combo.is_airborne() or keeper.grinding)
	_log("SLIDE fast=%s spring=%s land=%.1f slid=%s speed_0.6s=%.1f combo_open=%s at %s" % [
		fast, spring, land_speed, slid, slide_speed, combo_open_late,
		_v(skater.global_position)])
	_log("SLIDE peak=%.1f meter=%s turn=%.1f" % [slide_peak, meter_seen, slide_turn])


func _bail(flip: bool, late: bool = false, spam: bool = false) -> void:
	await _ready_on_flat()
	var controller := level as LevelController
	var keeper := controller.score_keeper
	keeper.trick_scored.connect(func(move: String) -> void:
		_log("MOVE %s meter=%.4f" % [move, keeper.style_zone.meter if keeper.style_zone != null
				else -1.0]))
	if start_meter >= 0.0 and keeper.style_zone != null:
		keeper.style_zone.meter = start_meter
		meter_start = start_meter
		var watch := func() -> void:
			# Only while the tricks' combo is open: after it banks the idle drain may run.
			if first_bank_points >= 0 or bail_paid >= 0:
				return
			meter_low = minf(meter_low, keeper.style_zone.meter)
			meter_end = keeper.style_zone.meter
		get_tree().physics_frame.connect(watch)
	if force_turn_fraction >= 0.0:
		skater.landing_turn_fraction = force_turn_fraction
		skater.catch_turn_fraction = force_turn_fraction
	keeper.combo.combo_banked.connect(func(points: int, clean: bool) -> void:
		if points > 0 and first_bank_points < 0:
			first_bank_points = points
			first_bank_full = keeper.combo.last_full_points
			first_bank_clean = clean
		if not clean and bail_paid < 0:
			bail_paid = points
			bail_full = keeper.combo.last_full_points)
	_key(KEY_PUSH, true)
	await _wait(1.0)
	_key(KEY_JUMP, true)
	await _wait(0.12)
	_key(KEY_JUMP, false)
	await _until(func() -> bool: return skater.is_airborne(), 0.6)
	_log("BAIL press tricks=%s airborne=%s" % [skater.tricks_enabled, skater.is_airborne()])
	if late:
		# One flip early (the combo has points), then another tapped just before touch-down.
		var start_y := skater.global_position.y
		_key(KEY_TRICK, true)
		_key(KEY_S, true)
		await _wait(0.05)
		_key(KEY_S, false)
		_key(KEY_TRICK, false)
		await _until(func() -> bool: return skater.velocity.y < -1.0 \
				and skater.global_position.y - start_y < 0.35, 2.0)
		_log("LATE tap height=%.2f vy=%.2f" % [skater.global_position.y - start_y,
				skater.velocity.y])
	if spam:
		# Four different flips tapped 0.1 s apart, then the trick key held with A (a spin
		# direction) for the rest of the air: as many moves as the air allows.
		if spam_lift > 0.0:
			skater.global_position += Vector3.UP * spam_lift
		var keys: Array[Key] = []
		for round_index: int in maxi(spam_rounds, 1):
			keys.append_array([KEY_W, KEY_A, KEY_D, KEY_S])
		for key: Key in keys:
			_key(KEY_TRICK, true)
			_key(key, true)
			await _wait(0.05)
			_key(key, false)
			_key(KEY_TRICK, false)
			await _wait(0.15)
	for i in (2 if flip and not spam else 0):
		_key(KEY_TRICK, true)
		_key(KEY_S, true)
		await _wait(0.05)
		_key(KEY_S, false)
		_key(KEY_TRICK, false)
		await _wait(0.07)
	await _until(func() -> bool: return bail_paid >= 0 or first_bank_points >= 0, 2.0)
	var popup := controller.hud.find_child("ComboPopup", true, false)
	var slice := popup.get("bail_slice") as Node if popup != null else null
	for i in 180:
		await get_tree().physics_frame
		if slice_played and slice != null and not bool(slice.get("playing")):
			break
		if slice != null and bool(slice.get("playing")):
			slice_played = true
			slice_title = str(slice.get("title_text"))
			slice_old = str(slice.get("old_text"))
			slice_new = str(slice.get("new_text"))
	if bail_full > 0:
		bail_ratio = float(bail_paid) / float(bail_full)
	slice_matches = slice_old == "+%d" % bail_full and slice_new == "+%d" % bail_paid
	_log("BANK first=%d full=%d clean=%s" % [first_bank_points, first_bank_full,
		first_bank_clean])
	_log("BAIL full=%d paid=%d played=%s title=%s old=%s new=%s" % [bail_full, bail_paid,
		slice_played, slice_title, slice_old, slice_new])


## A hookable slab (world layer) high over the flat run, ahead of the start.
func _add_slab() -> void:
	var slab := StaticBody3D.new()
	slab.name = "HookSlab"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 60.0)
	shape.shape = box
	slab.add_child(shape)
	level.add_child(slab)
	slab.global_position = FLAT_START + FLAT_FACING * 60.0 + Vector3.UP * SLAB_HEIGHT


## Dropped from [constant DROP_HEIGHT] m over the flat run (setup, like a spawn) rolling
## at push speed, arrow down held to the camera's lowest pitch, C tapped (dash) or not:
## [member dash_drop] = metres fallen in the 0.2 s after the tap, [member dash_down_speed]
## the downward speed then, [member drop_view_y] the view's y when it dashed.
func _dash_down_air(dash: bool) -> void:
	await _ready_on_flat()
	_key(KEY_PUSH, true)
	await _wait(0.6)
	_key(KEY_PUSH, false)
	_key(KEY_DOWN, true)
	skater.global_position += Vector3.UP * DROP_HEIGHT
	await _wait(0.5)
	_key(KEY_DOWN, false)
	drop_view_y = -skater.camera.global_basis.z.y
	var from := skater.global_position.y
	if dash:
		await _tap(KEY_DASH, 0.06)
	else:
		await _wait(0.06)
	await _wait(0.14)
	dash_drop = from - skater.global_position.y
	dash_down_speed = -skater.velocity.y
	_log("DOWN dash=%s view_y=%.2f drop=%.2f down_speed=%.1f airborne=%s" % [dash,
		drop_view_y, dash_drop, dash_down_speed, skater.is_airborne()])


func _dash_fx() -> void:
	await _ready_on_flat()
	_key(KEY_PUSH, true)
	await _wait(0.4)
	var pip := _pip()
	pip_seen = pip != null and pip.is_visible_in_tree()
	await _tap(KEY_DASH, 0.06)
	var end := _time + 0.6
	while _time < end:
		await get_tree().physics_frame
		ghost_peak = maxi(ghost_peak, _ghosts())
		if pip != null:
			pip_low = minf(pip_low, float(pip.get("fill")))
	await _wait(0.6)
	ghosts_left = _ghosts()
	if pip != null:
		pip_end = float(pip.get("fill"))
	_log("FX ghosts peak=%d left=%d pip seen=%s low=%.2f end=%.2f" % [ghost_peak,
		ghosts_left, pip_seen, pip_low, pip_end])


func _ghosts() -> int:
	return get_tree().get_nodes_in_group(&"dash_ghost").size()


func _pip() -> Control:
	var controller := level as LevelController
	if controller == null or controller.hud == null:
		return null
	return controller.hud.find_child("DashPip", true, false) as Control
