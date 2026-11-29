extends "res://scripts/dev/play_bot.gd"
## Dev-only real-play checks for the combo meter and its zone ([StyleZone], [ZoneHud];
## user 2026-11-28). Real InputEventKey only, on the real level 1 flat run, spring jumps
## (Space held [member jump_hold] s).
##
## Scenarios ([member scenario]):
## [br]- [code]zone_run[/code]: every air, one trick at [member trick_at] s: Q tapped with the
##   next direction key (A, D, W, S... so the tricks vary); again for up to [member jumps]
##   airs. Once the zone opens the bot lets
##   everything go and plays its notes: each note's button key (I / J / K / L) pressed
##   [member press_offset] s from the note's beat. [member miss_every] > 0 lets every n-th
##   note go by. Then it watches the orb's throw up and the landing.
## [br]- [code]zone_drain[/code]: one such air, then nothing at all for
##   [member idle_seconds].
## [br]- [code]spin_spam[/code]: every air, for [member jumps] airs, the stick spun the lazy
##   way ([member spin_style]): "turn" holds A from take-off to landing (the rider spins
##   round and round); "circle" holds the trick key and goes round W, D, S, A every
##   [member circle_seconds] (the stick circled with L1 held: a trick each way, again and
##   again); the meter is read
##   after each landing ([member spin_meter], [member spins_landed]; user 2026-11-29 "if i
##   just spam spins my stick i get it super quick").
## [br][member fill_points_override] > 0 sets [member StyleZone.fill_points] first, so the
## zone comes within the run (disclosed: the real meter is meant to fill rarely);
## [member zone_setting] / [member zone_value] set one more [StyleZone] property (the
## spec's lie-catchers).
##
## Read-outs: see the vars below.

const NOTE_KEYS := {
	&"zone_cross": KEY_K,
	&"zone_circle": KEY_L,
	&"zone_square": KEY_J,
	&"zone_triangle": KEY_I,
}

var zone_setting: String = ""
var zone_value: Variant = 0.0
var fill_points_override: float = 0.0
## zone_run / zone_drain airs so far (each takes the next direction).
var _zone_airs: int = 0
var idle_seconds: float = 4.0
var press_offset: float = 0.0
var miss_every: int = 0
## Lie-catcher: the rig's zone choreography switched off.
var plain_zone_moves: bool = false
## While zone tricks play, in the rig's own metres: the farthest the board got from the
## rider's middle, and the widest the hands and the feet got apart.
var board_reach_max: float = 0.0
var hand_spread_max: float = 0.0
var foot_spread_max: float = 0.0
## Seconds from the zone opening to the slam.
var zone_seconds: float = -1.0
## Horizontal speed (m/s) when the zone opened, and the horizontal distance (m) covered
## while it was on.
var entry_speed: float = -1.0
var zone_travel: float = -1.0
## Horizontal speed (m/s) a moment after the slam, and how far (degrees) holding D turned
## the flight over the next second.
var launch_flat_speed: float = -1.0
var steer_turn_deg: float = -1.0
## The least warning (s) any note gave: from its button first showing to its beat.
var note_warning_min: float = -1.0
var _warned: Dictionary[int, bool] = {}
var _zone_open_at: float = 0.0
var _zone_open_pos: Vector3 = Vector3.ZERO
## Horizontal speed on the last frame before the zone (the zone changes it as it opens).
var _flat_speed_before: float = 0.0
## Shots: show the pad's button marks (as if the controller were in use).
var pad_marks: bool = false

var zone_opened: bool = false
var meter_peak: float = 0.0
var super_tricks: int = 0
var super_names: PackedStringArray = []
## Flips and board tricks the player's own keys made during the zone (should be none: only
## notes make tricks there).
var plain_tricks_in_zone: int = 0
var notes_played: int = 0
var notes_hit: int = 0
var notes_missed: int = 0
## The most notes the zone was on screen for at once, and the bar's fill at the slam.
var zone_fill_at_slam: float = -1.0
var zone_points: int = 0
var launch_speed: float = 0.0
var rise_after_slam: float = 0.0
var slams: int = 0
var mega_seen: bool = false
var above_head_seen: bool = false
var camera_front_seen: bool = false
var chrome_seen: bool = false
var note_shown: bool = false
## The meter drawn on the left side of the screen.
var meter_left_shown: bool = false
var meter_after_air: float = -1.0
var meter_after_idle: float = -1.0
## spin_spam: the meter after the last air, spins landed, and seconds from the first jump
## until the meter filled (-1: it never did).
var spin_meter: float = -1.0
var spins_landed: int = 0
var spin_fill_seconds: float = -1.0
var tricks_done: int = 0
var _spam_start: float = -1.0
var spin_style: String = "turn"
var circle_seconds: float = 0.1
## spin_spam: meter filled per second of the spam (from the first jump to the last landing).
var spin_rate: float = -1.0
## spin_spam "land_fill": the meter is set a hair short of full as the rider takes off, so the
## spin's points at the landing fill it (user 2026-11-29: "if i land as i max the combo i just
## dont get boost"); then the notes are played and the throw is watched as in zone_run.
var land_fill: bool = false
## The fastest the rider fell (m/s down) between the zone opening and the slam.
var zone_max_fall: float = 0.0
## spin_spam "compare": the first half of the airs the same Kickflip each, the second half the
## stick circled; the meter filled per second by each ([member same_rate], [member circle_rate])
## and the circle's over the same trick's ([member spam_ratio]; -1 until both are known).
var same_rate: float = -1.0
var circle_rate: float = -1.0
var spam_ratio: float = -1.0
var _compare_airs: int = 0
## Seconds the rider spent grinding, sliding or wall riding between the zone opening and the
## slam (the rail held them down: no pop, and a throw swallowed by the grind).
var zone_grind_seconds: float = 0.0
## rail_fill: the rider was grinding when the zone opened (on the frame before it opened).
var zone_opened_grinding: bool = false
var _grinding_before: bool = false
## The rider was on the ground when the zone opened.
var zone_opened_grounded: bool = false
## The meter as it was before 2026-11-29 (no crowd or repeat rule, spins in full, 45000 points):
## the spec's lie-catcher for the spam fixtures.
var old_meter: bool = false
## The combo across the zone (user 2026-11-29 "make it not score your current points"):
## pending points when the zone opened, at the release, just after the slam, and the points
## of the first combo banked from the slam on (-1: none yet). [member zone_pending] is what the
## zone's tricks added (read at the top of the throw, when they have all paid).
var pending_at_open: int = -1
var pending_at_release: int = -1
var pending_after_slam: int = -1
var zone_pending: int = -1
var zone_combo_banked: int = -1
## The combo was banked at the slam (nothing left pending just after it).
var banked_at_slam: bool = false
## A second after the slam the read-out is back to its normal self: not mega, not tilted,
## its normal size.
var popup_normal_after: bool = false

var _zone: StyleZone = null
var _hud: Hud = null
var _slam_y: float = NAN
var _peak_after: float = -INF
var _zone_done: bool = false


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "StyleZone")
	super._ready()
	if score_keeper != null:
		_zone = score_keeper.style_zone
	if _zone != null:
		_zone.zone_started.connect(_on_zone_started)
		_zone.zone_released.connect(func(points: int, speed: float) -> void:
			pending_at_release = score_keeper.combo.pending_points
			zone_points = points
			launch_speed = speed
			zone_fill_at_slam = _zone.zone_fill)
		_zone.slammed.connect(_on_slammed)
		if _zone.has_signal(&"note_judged"):
			_zone.connect(&"note_judged", _on_note_judged)
	if skater != null:
		skater.trick_performed.connect(_on_any_trick)
	var controller := level as LevelController
	if controller != null:
		_hud = controller.hud


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _zone == null or skater == null:
		return
	meter_peak = maxf(meter_peak, _zone.meter)
	if not _zone.is_active():
		_flat_speed_before = Vector2(skater.velocity.x, skater.velocity.z).length()
	if not _zone.is_active():
		_grinding_before = skater.grind_ability != null and skater.grind_ability.is_active()
	if _zone.is_active():
		zone_max_fall = maxf(zone_max_fall, -skater.velocity.y)
		if skater.grind_ability != null and skater.grind_ability.is_active():
			zone_grind_seconds += delta
	if _zone.in_zone():
		var camera := skater.camera
		if camera != null:
			var look := -camera.global_basis.z
			look.y = 0.0
			if look.length() > 0.01 and look.normalized().dot(skater.heading) < -0.6:
				camera_front_seen = true
	if TrickCatalog.is_zone_trick(skater.current_trick):
		_measure_moves()
	if not is_nan(_slam_y):
		_peak_after = maxf(_peak_after, skater.global_position.y)
		rise_after_slam = _peak_after - _slam_y


func _process(delta: float) -> void:
	super._process(delta)
	if _hud == null or _hud.zone_hud == null:
		return
	var zone_hud := _hud.zone_hud
	var meter := zone_hud.find_child("Meter", false, false) as Control
	if meter != null and meter.visible \
			and meter.get_global_rect().end.x < get_viewport().get_visible_rect().size.x * 0.3:
		meter_left_shown = true
	if zone_hud.screen_amount > 0.8:
		chrome_seen = true
	if zone_hud.get("note_on_screen") == true:
		note_shown = true
		if _zone != null and _zone.in_zone():
			var note := _zone.next_note()
			if not note.is_empty() and not _warned.has(int(note["index"])):
				_warned[int(note["index"])] = true
				var warning := float(note["time"]) - _zone.clock()
				note_warning_min = warning if note_warning_min < 0.0 \
						else minf(note_warning_min, warning)
	var popup := _hud.find_child("ComboPopup", true, false) as ComboPopup
	if popup != null and popup.visible and popup.mega > 0.9:
		mega_seen = true
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			camera = skater.camera
		var head := camera.unproject_position(skater.global_position + Vector3.UP * 2.55)
		var rect := popup.get_global_rect()
		if rect.end.y < head.y + 40.0 and rect.position.x < head.x and rect.end.x > head.x - 400.0:
			above_head_seen = true


func _on_zone_started() -> void:
	zone_opened = true
	zone_opened_grounded = not skater.is_airborne()
	# The frame before: opening the zone lifts the rider off the rail at once.
	zone_opened_grinding = _grinding_before
	_log("ZONE opened grounded=%s vy=%.1f" % [zone_opened_grounded, skater.velocity.y])
	pending_at_open = score_keeper.combo.pending_points
	if not score_keeper.combo_banked.is_connected(_on_banked_after_slam):
		score_keeper.combo_banked.connect(_on_banked_after_slam)
	_zone_open_at = _time
	_zone_open_pos = skater.global_position
	entry_speed = _flat_speed_before
	if plain_zone_moves:
		skater.rig.zone_moves_enabled = false


func _measure_moves() -> void:
	var rig := skater.rig
	var size := maxf(rig.global_basis.get_scale().y, 0.001)
	var middle := rig.trick_pivot.global_position
	board_reach_max = maxf(board_reach_max,
		rig.board.global_position.distance_to(middle) / size)
	var pose := rig.pose
	hand_spread_max = maxf(hand_spread_max, pose.bone_global_position(&"hand_l")
		.distance_to(pose.bone_global_position(&"hand_r")) / size)
	foot_spread_max = maxf(foot_spread_max, pose.bone_global_position(&"foot_l")
		.distance_to(pose.bone_global_position(&"foot_r")) / size)


func _on_slammed(_speed: float) -> void:
	slams += 1
	if fill_points_override > 0.0:
		# The read-outs are the first zone's: with the tiny fill_points_override the throw's own
		# spin would fill the meter again and open a second one.
		_zone.enabled = false
	pending_after_slam = score_keeper.combo.pending_points
	zone_seconds = _time - _zone_open_at
	var travel := skater.global_position - _zone_open_pos
	zone_travel = Vector2(travel.x, travel.z).length()
	_slam_y = skater.global_position.y
	_peak_after = _slam_y
	_check_after_slam.call_deferred()


func _on_banked_after_slam(points: int, _clean: bool) -> void:
	if zone_combo_banked < 0:
		zone_combo_banked = points
		_log("ZONE combo banked %d (pending open=%d release=%d after slam=%d)" % [points,
			pending_at_open, pending_at_release, pending_after_slam])


func _check_after_slam() -> void:
	await get_tree().physics_frame
	banked_at_slam = score_keeper.combo.pending_points == 0
	await _wait(1.0)
	var popup := _hud.find_child("ComboPopup", true, false) as ComboPopup if _hud != null else null
	if popup == null:
		return
	var stack := popup.get_node("%ComboStack") as Control
	var rest := float(popup.call("_rest_scale"))
	popup_normal_after = popup.mega < 0.05 and is_zero_approx(stack.rotation) \
			and stack.scale.x <= rest * 1.13 + 0.01
	_log("ZONE after slam mega=%.2f rot=%.3f scale=%.2f rest=%.2f banked=%s" % [popup.mega,
		stack.rotation, stack.scale.x, rest, banked_at_slam])


func _on_any_trick(id: StringName) -> void:
	if TrickCatalog.is_zone_trick(id):
		super_tricks += 1
		super_names.append(TrickCatalog.display_name(id))
	elif _zone != null and _zone.in_zone() and ScoreKeeper.is_flip_trick(id):
		plain_tricks_in_zone += 1


func _on_note_judged(_index: int, result: int) -> void:
	if slams > 0:
		# Only the first zone counts (with a tiny fill_points_override the meter can fill again).
		return
	if result > 0:
		notes_hit += 1
	else:
		notes_missed += 1


func _scenario_air() -> void:
	if scenario == "rail_fill":
		await _rail_fill()
		return
	if scenario == "spin_spam":
		await _spin_spam_air()
		return
	if not scenario in ["zone_run", "zone_drain"]:
		await super._scenario_air()
		return
	if _zone == null:
		return
	if not has_meta("zone_set"):
		set_meta("zone_set", true)
		if fill_points_override > 0.0:
			_zone.fill_points = fill_points_override
		if zone_setting != "":
			_zone.set(zone_setting, zone_value)
	if _zone_done:
		return
	if _zone.is_active():
		# It opened on the last landing, after that air was over.
		await _ride_zone()
		return
	var landings_before := _count("landed")
	_jump_time = _time
	# A push first, as a player keeps their speed up between hops.
	await _tap(KEY_PUSH, 0.12)
	await _tap(KEY_JUMP, jump_hold)
	await _wait(maxf(trick_at - jump_hold, 0.0))
	# One trick an air, a different way each air (since 2026-11-29 a crowd of tricks in one
	# air fills the meter less than one clean trick: StyleZone.CROWD_SHARE).
	var dirs: Array[Key] = [KEY_A, KEY_D, KEY_W, KEY_S]
	var dir := dirs[_zone_airs % dirs.size()]
	_zone_airs += 1
	_key(dir, true)
	await _tap(KEY_TRICK, 0.08)
	_key(dir, false)
	await _until(func() -> bool: return _count("landed") != landings_before \
			or _zone.is_active(), 6.0)
	# The meter can fill on the landing itself: give the zone that frame to open.
	await get_tree().physics_frame
	if _zone.is_active():
		await _ride_zone()
		return
	_log("ZONE air meter=%.3f peak=%.3f" % [_zone.meter, meter_peak])
	if scenario == "zone_drain":
		meter_after_air = _zone.meter
		await _wait(idle_seconds)
		meter_after_idle = _zone.meter
		_log("ZONE idle meter=%.3f" % meter_after_idle)
		_zone_done = true


## rail_fill (user 2026-11-29: "if i land as i max the combo i just dont get boost"): dropped
## onto level 2's first [GrindRail] (as the RailRun spec does; scoring switched on, which its
## hook lesson holds off), 3 m in, heading along it; once it grinds the meter is
## set a hair short of full, so the grind's own points fill it on the rail, A / D balancing
## the way a player does. Then the notes are played and the throw watched as in zone_run.
func _rail_fill() -> void:
	if _zone == null or has_meta("rail_done"):
		return
	set_meta("rail_done", true)
	if zone_setting != "":
		_zone.set(zone_setting, zone_value)
	# Level 2's hook lesson scores nothing; the meter needs a scoring combo.
	score_keeper.banks_points = true
	var rail := level.get_node_or_null(^"Art/Objects/Grind Rail/GrindRail") as GrindRail
	if rail == null:
		_log("RAIL none in the level")
		return
	_place(rail.position_at(3.0) + Vector3.UP * 5.0, rail.tangent_at(4.0) * Vector3(1, 0, 1))
	var grind := skater.grind_ability
	if not await _until(func() -> bool: return grind.is_active(), 3.0):
		_log("RAIL never caught")
		return
	_zone.meter = 0.99995
	var end := _time + 4.0
	while _time < end and not _zone.is_active():
		var tips := grind.balance >= 0.0
		_key(KEY_A, grind.grinding and tips and absf(grind.balance) > 0.02)
		_key(KEY_D, grind.grinding and not tips and absf(grind.balance) > 0.02)
		await get_tree().physics_frame
	_key(KEY_A, false)
	_key(KEY_D, false)
	_log("RAIL zone=%s grinding_at_open=%s meter=%.4f" % [_zone.is_active(),
		zone_opened_grinding, _zone.meter])
	if _zone.is_active():
		await _ride_zone()


## One spin_spam air: a push, a spring jump, A held until the landing.
func _spin_spam_air() -> void:
	if _zone == null or _zone.is_active() or spin_fill_seconds >= 0.0:
		return
	if _spam_start < 0.0:
		_spam_start = _time
		if zone_setting != "":
			_zone.set(zone_setting, zone_value)
		if old_meter:
			_zone.fill_points = 45000.0
			_zone.spin_share = 1.0
			_zone.crowd_seconds = 0.0
		if not skater.spin_landed.is_connected(_on_spam_spin):
			skater.spin_landed.connect(_on_spam_spin)
	var style := spin_style
	if spin_style == "compare":
		_compare_airs += 1
		style = "same" if _compare_airs <= jumps / 2 else "circle"
		if _compare_airs == jumps / 2 + 1:
			same_rate = _zone.meter / maxf(_time - _spam_start, 0.01)
			_zone.reset()
			_spam_start = _time
	var landings_before := _count("landed")
	_jump_time = _time
	await _tap(KEY_PUSH, 0.12)
	_key(KEY_JUMP, true)
	if style == "same":
		# The same trick every air: one Kickflip (trick key tapped with W), nothing else.
		await _wait(jump_hold)
		_key(KEY_JUMP, false)
		await _wait(0.1)
		_key(KEY_W, true)
		await _tap(KEY_TRICK, 0.08)
		_key(KEY_W, false)
		await _until(func() -> bool: return _count("landed") != landings_before \
				or _zone.is_active(), 6.0)
	elif style == "circle":
		await _wait(jump_hold)
		_key(KEY_JUMP, false)
		_key(KEY_TRICK, true)
		var dirs: Array[Key] = [KEY_W, KEY_D, KEY_S, KEY_A]
		var turn := 0
		while _count("landed") == landings_before and not _zone.is_active() \
				and _time - _jump_time < 6.0:
			var dir := dirs[turn % dirs.size()]
			_key(dir, true)
			await _wait(circle_seconds)
			_key(dir, false)
			turn += 1
		_key(KEY_TRICK, false)
	else:
		_key(KEY_A, true)
		await _wait(jump_hold)
		_key(KEY_JUMP, false)
		if land_fill and not has_meta("primed"):
			set_meta("primed", true)
			await _until(func() -> bool: return skater.is_airborne(), 2.0)
			_zone.meter = 0.99995
		await _until(func() -> bool: return _count("landed") != landings_before \
				or _zone.is_active(), 6.0)
		_key(KEY_A, false)
	await _wait(0.05)
	if land_fill and _zone.is_active():
		await _ride_zone()
		spin_fill_seconds = 0.0
		return
	spin_meter = _zone.meter
	spin_rate = spin_meter / maxf(_time - _spam_start, 0.01)
	if spin_style == "compare" and _compare_airs > jumps / 2:
		circle_rate = spin_rate
		spam_ratio = circle_rate / maxf(same_rate, 0.0001)
	tricks_done = _count("trick_performed")
	if _zone.is_active() and spin_fill_seconds < 0.0:
		spin_fill_seconds = _time - _spam_start
		_release_all()
	_log("SPIN %s air meter=%.4f rate=%.5f/s t=%.1f spins=%d tricks=%d mult=%.1f same=%.5f ratio=%.2f" % [
		style, spin_meter, spin_rate, _time - _spam_start, spins_landed, _count("trick_performed"),
		score_keeper.multiplier, same_rate, spam_ratio])


func _on_spam_spin(_id: StringName) -> void:
	spins_landed += 1


## In the zone: hands off, then each note's key pressed on its beat (Q held now and then
## too, as a player mashing the trick key would: it must do nothing), then the throw up
## watched to its top and the landing.
func _ride_zone() -> void:
	for code: Key in [KEY_A, KEY_D, KEY_W, KEY_S, KEY_TRICK]:
		_key(code, false)
	if pad_marks and _hud != null and _hud.zone_hud != null:
		_hud.zone_hud.marks_device = InputBindings.Device.PAD
	var played := 0
	while _zone.in_zone() and _time - _jump_time < 30.0:
		var note: Dictionary = _zone.call("next_note") if _zone.has_method("next_note") else {}
		if note.is_empty():
			# The 3 s zone of old: mash the trick key with W.
			_key(KEY_TRICK, true)
			_key(KEY_W, true)
			await get_tree().physics_frame
			continue
		var index := int(note["index"])
		var wait: float = float(note["time"]) + press_offset - float(_zone.call("clock"))
		if wait > 0.0:
			await _wait(wait)
		if not _zone.in_zone():
			break
		played += 1
		notes_played = played
		if miss_every > 0 and played % miss_every == 0:
			await _until(func() -> bool: return _zone.call("note_result", index) != 0 \
					or not _zone.in_zone(), 2.0)
			continue
		var key: Key = NOTE_KEYS.get(StringName(note["action"]), KEY_W)
		await _tap(key, 0.06)
		await _until(func() -> bool: return _zone.call("note_result", index) != 0 \
				or not _zone.in_zone(), 1.0)
	_key(KEY_W, false)
	_key(KEY_TRICK, false)
	await _until(func() -> bool: return slams > 0, 12.0)
	# Steer the flight: D held for a second after the slam.
	await _wait(0.1)
	var flat_before := Vector2(skater.velocity.x, skater.velocity.z)
	launch_flat_speed = flat_before.length()
	_key(KEY_D, true)
	await _wait(1.0)
	_key(KEY_D, false)
	var flat_after := Vector2(skater.velocity.x, skater.velocity.z)
	if flat_before.length() > 0.5 and flat_after.length() > 0.5:
		steer_turn_deg = absf(rad_to_deg(flat_before.angle_to(flat_after)))
	else:
		steer_turn_deg = 0.0
	_log("ZONE fall max=%.1f grind_s=%.2f" % [zone_max_fall, zone_grind_seconds])
	_log("ZONE flight zone_s=%.2f entry=%.1f travel=%.1f flat=%.1f steer=%.0f" % [
		zone_seconds, entry_speed, zone_travel, launch_flat_speed, steer_turn_deg])
	await _until(func() -> bool: return skater.velocity.y < 0.0, 8.0)
	# By the top of the throw every zone trick (2.3 s each) has finished and paid.
	zone_pending = score_keeper.combo.pending_points - pending_at_open
	_log("ZONE done supers=%s hits=%d misses=%d fill=%.2f points=%d launch=%.1f rise=%.1f" % [
		super_names, notes_hit, notes_missed, zone_fill_at_slam, zone_points, launch_speed,
		rise_after_slam])
	_log("ZONE moves board_reach=%.2f hands=%.2f feet=%.2f" % [board_reach_max,
		hand_spread_max, foot_spread_max])
	await _until(func() -> bool: return not skater.is_airborne(), 10.0)
	await _wait(1.2)
	_zone_done = true


func _judge() -> PackedStringArray:
	if scenario in ["spin_spam", "rail_fill"]:
		return PackedStringArray()
	if not scenario in ["zone_run", "zone_drain"]:
		return super._judge()
	var found: PackedStringArray = []
	if scenario == "zone_run" and not zone_opened:
		found.append("the meter never filled (peak %.2f)" % meter_peak)
	return found


## Shots: [code]--zone-setting=<property>:<number>[/code] sets one [StyleZone] property;
## [code]--fill-points=<n>[/code] makes the meter fill fast enough for a shot.
func _read_args() -> void:
	super._read_args()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--zone-setting="):
			var pair := arg.trim_prefix("--zone-setting=").split(":")
			if pair.size() == 2:
				zone_setting = pair[0]
				zone_value = float(pair[1])
		elif arg.begins_with("--fill-points="):
			fill_points_override = float(arg.trim_prefix("--fill-points="))
		elif arg == "--pad-marks":
			pad_marks = true
		elif arg.begins_with("--miss-every="):
			miss_every = int(arg.trim_prefix("--miss-every="))
