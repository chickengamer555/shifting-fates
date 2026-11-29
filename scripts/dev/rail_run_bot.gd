extends "res://scripts/dev/rail_hook_bot.gd"
## Dev-only real-play checks for long grind rails, a dash on a rail and turning time-trial
## rings, through real InputEventKey and mouse look ([method SkaterCamera.look_mouse]) only.
## The skater is only placed at a start spot, as a spawn does.
##
## Scenarios ([member scenario]):
## [br]- [code]rail_run[/code]: dropped [constant DROP] m over [member run_rail] at
##   [member run_from] m along it (a spawn in the air), heading along it; it catches the
##   grind by itself, then A/D counter the balance bar the way a player does (the key
##   against the way it tips) until the grind ends. Read-outs: [member run_covered] (the
##   share of the rail ridden on the one grind, carried-on rails included),
##   [member run_breaks] (grinds that ended more than [constant END_SLACK] m short of the
##   last track's end), [member run_pace] (mean m/s along the track),
##   [member run_momentum] (mean velocity, m/s, while grinding) and
##   [member run_entry_speed] (velocity on the first grinding frame).
## [br]- [code]rail_dash[/code]: as [code]rail_run[/code]; [member dash_after] s into the
##   grind the view is turned [member dash_turn_deg] degrees off the rail with mouse look and
##   the dash key (E) tapped. Read-outs: [member dash_grinding] (still grinding 0.3 s after
##   the press), [member dash_advance] (m covered along the dash's aim in the 0.3 s after
##   the press, rail or not), [member dash_rail_advance] (m along the rail then),
##   [member dash_gain] (grind speed 0.5 s after the press minus
##   just before it; 0 when it left the rail).
## [br]- [code]rail_all[/code]: every [GrindRail] in the level in turn, as
##   [code]rail_run[/code] (dropped onto it [member run_from] m in, or further along every
##   [constant CATCH_STEP] m when it can't be caught there), balanced with A/D. Read-outs:
##   [member rails_tried], [member rails_held] (grinds that ended only at a track end, a
##   jump or a lost balance: [member GrindAbility.last_end_reason]) and
##   [member rails_kicked] (ended any other way: hopped, blocked), [member rails_note].
## [br]- [code]grind_tricks[/code]: as [code]rail_run[/code]; once on the rail, every
##   [constant GRIND_TRICK_KEYS] chord is pressed in turn, [constant TRICK_GAP] s apart,
##   balancing between. Read-outs: [member grind_tricks_seen] (how many of them the grind
##   took, [member GrindAbility.grind_trick] matching), [member grind_trick_points] (the
##   open combo's points gained by the tricks over a plain grind of the same time,
##   [member ScoreKeeper.combo]), [member grind_trick_named] (each one's name reached the combo
##   read-out, [member ScoreKeeper.trick_names]) and [member grind_trick_posed] (the rig's
##   board turned across the rail in the Boardslide).
## [br]- [code]ring_side[/code]: on the ground [member ring_back] m from the level's first
##   [TimeTrial]'s Start ring, off to the side of its hole ([member ring_angle_deg] degrees
##   from the way the ring faced in the editor), facing the ring and pushing at a point
##   [member ring_aim_off] m to the side of its middle. A ring whose middle is more than
##   [constant RING_LOW] m over the rider's feet (level 3's Start sits 7 m over the Torii
##   Gate top since the 2026-11-29 layout) is gone through with a spring jump: Space held
##   [constant SPRING_HOLD] s and let go so the peak comes at the ring.
##   Read-outs: [member ring_started]
##   (the trial started) and [member ring_turned] (degrees the ring turned from its editor
##   facing).

## Ridden this close (m) to a track's end the grind counts as ridden to the end.
const END_SLACK := 3.0
const DASH_WATCH := 0.3
## rail_all: tries further along a rail by this much (m) when it can't be caught.
const CATCH_STEP := 15.0
## grind_tricks: the chords pressed (the first key is tapped, or held the third entry's
## seconds, while the rest are held) and the [GrindTricks] id each should pick. Q held is the
## pad's way to a slide.
const GRIND_TRICK_KEYS := [
	[[KEY_Q], &"nosegrind"], [[KEY_Q], &"boardslide", 0.35], [[KEY_Q, KEY_W], &"crooked_grind"],
	[[KEY_C, KEY_W], &"lipslide"], [[KEY_Q, KEY_S], &"five_o"], [[KEY_C, KEY_S], &"smith_grind"],
]
const TRICK_GAP := 0.6
## ring_side: a ring middle this far (m) over the feet is jumped through (a spring jump).
const RING_LOW := 3.0
const SPRING_HOLD := 0.65
## Seconds from letting go of a spring jump to its peak (spring_velocity / gravity, about).
const SPRING_RISE := 0.45

var run_rail: String = "Art/Objects/Grind Rail/GrindRail"
var run_from: float = 3.0
var run_limit: float = 60.0
var dash_after: float = 1.0
var dash_turn_deg: float = 0.0
## How the dash is fired: "e" taps the dash key, "ww" taps move forward twice quickly (the
## double-tap dash) - what a rider pressing W on a rail does.
var dash_key: String = "e"
## False: the rider never touches A/D (a player who doesn't know the balance bar).
var balance_keys: bool = true
var ring_back: float = 30.0
var ring_angle_deg: float = 90.0
## Pushes at a point this far (m) to the side of the ring's middle, across the approach.
var ring_aim_off: float = 2.5
## Lie-catchers: one GrindAbility / TrialRing property set first.
var grind_setting: String = ""
var grind_value: Variant = 0.0
var grind_setting_b: String = ""
var grind_value_b: Variant = 0.0
var ring_setting: String = ""
var ring_value: Variant = 0.0

var run_covered: float = 0.0
var run_breaks: int = 0
var run_pace: float = 0.0
var run_momentum: float = 0.0
var run_entry_speed: float = 0.0
var run_end_note: String = ""
## The grind ended with the rider thrown off (the balance minigame missed).
var run_thrown: bool = false
## [member run_pace] over [member run_momentum]: how much faster the board runs along the
## rail than the speed it carries.
var pace_ratio: float = 0.0
var dash_grinding: bool = false
var dash_advance: float = 0.0
var dash_gain: float = 0.0
## Metres along the rail covered in the 0.3 s after the press (0 when it left the rail).
var dash_rail_advance: float = 0.0
var rails_tried: int = 0
var rails_held: int = 0
var rails_kicked: int = 0
var rails_note: String = ""
var grind_tricks_seen: int = 0
var grind_trick_points: int = 0
var grind_trick_named: bool = false
var grind_trick_posed: bool = false
var ring_started: bool = false
var ring_turned: float = 0.0


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "RailRun")
	super._ready()


func _run() -> void:
	await _wait_for_controls()
	var box := _dialogue_box()
	if box != null:
		await _read_through(box)
	await _wait_for_controls()
	if grind_setting != "":
		skater.grind_ability.set(grind_setting, grind_value)
	if grind_setting_b != "":
		skater.grind_ability.set(grind_setting_b, grind_value_b)
	if ring_setting != "":
		for ring in level.find_children("*", "TrialRing", true, false):
			ring.set(ring_setting, ring_value)
	match scenario:
		"rail_run", "rail_dash":
			await _rail_run(scenario == "rail_dash")
		"rail_all":
			await _rail_all()
		"grind_tricks":
			await _grind_tricks()
		"ring_side":
			await _ring_side()
	_release_all()
	_log("RUN covered=%.3f breaks=%d pace=%.1f momentum=%.1f entry=%.1f end=%s" % [
		run_covered, run_breaks, run_pace, run_momentum, run_entry_speed, run_end_note])
	_log("DASH grinding=%s advance=%.2f gain=%.2f" % [dash_grinding, dash_advance, dash_gain])
	_log("RING started=%s turned=%.1f" % [ring_started, ring_turned])
	_finish(PackedStringArray())


func _rail_run(dash: bool) -> void:
	_rail = level.get_node_or_null(NodePath(run_rail)) as GrindRail
	if _rail == null:
		_log("ERROR no rail at %s" % run_rail)
		return
	_place(_rail.position_at(run_from) + Vector3.UP * DROP,
			_level_dir(_rail.tangent_at(run_from + 1.0)))
	var grind := skater.grind_ability
	if not await _until(func() -> bool: return grind.grinding, 3.0):
		run_end_note = "never caught the rail"
		return
	run_entry_speed = skater.velocity.length()
	_log("CAUGHT at %.1f m dir=%.0f heading=%s v=%s" % [float(grind.get("_offset")),
		float(grind.get("_direction")), _v(skater.heading), _v(skater.velocity)])
	var ridden := 0.0
	var last_offset := float(grind.get("_offset"))
	var last_track: GrindTrack = grind.track
	var frames := 0
	var momentum := 0.0
	var started_at := _time
	var dashed := false
	var end := _time + run_limit
	while _time < end and grind.grinding:
		if dash and not dashed and _time - started_at >= dash_after:
			dashed = true
			await _dash_on_rail()
			if not grind.grinding:
				break
			last_offset = float(grind.get("_offset"))
			last_track = grind.track
		_hold_balance()
		await get_tree().physics_frame
		if not grind.grinding:
			break
		var offset := float(grind.get("_offset"))
		if grind.track == last_track:
			var step := absf(offset - last_offset)
			if grind.track.is_loop():
				step = minf(step, grind.track.length() - step)
			ridden += step
		last_offset = offset
		last_track = grind.track
		frames += 1
		momentum += skater.velocity.length()
	_key(KEY_A, false)
	_key(KEY_D, false)
	var riding := _time - started_at
	run_covered = ridden / maxf(_rail.length() - run_from, 0.01)
	run_pace = ridden / maxf(riding, 0.001)
	run_momentum = momentum / maxf(frames, 1)
	pace_ratio = run_pace / maxf(run_momentum, 0.001)
	var room := INF
	if last_track != null:
		room = minf(last_offset, last_track.length() - last_offset)
	run_thrown = not grind.grinding and grind.last_end_thrown
	if grind.grinding:
		run_end_note = "still grinding after %.0f s" % run_limit
	elif room > END_SLACK:
		run_breaks += 1
		run_end_note = "ended %.1f m from the track end (thrown=%s clean=%s)" % [room,
			grind.last_end_thrown, grind.last_end_clean]
	else:
		run_end_note = "rode to the end"
	_log("RIDE %.1f m in %.2f s on %.1f m rail, %s" % [ridden, riding, _rail.length(),
		run_end_note])


func _rail_all() -> void:
	var rails := level.find_children("*", "GrindRail", true, false)
	var grind := skater.grind_ability
	for node in rails:
		var target := node as GrindRail
		if target == null or target.length() < 8.0:
			continue
		var caught := false
		var from := run_from
		while from < target.length() - 5.0 and not caught:
			_release_all()
			_place(target.position_at(from) + Vector3.UP * DROP,
					_level_dir(target.tangent_at(from + 1.0)))
			caught = await _until(func() -> bool: return grind.grinding and grind.rail == target,
					2.0)
			if not caught:
				from += CATCH_STEP
		var path := str(level.get_path_to(target))
		if not caught:
			_log("RAIL %s (%.0f m) never caught" % [path, target.length()])
			continue
		rails_tried += 1
		var end := _time + run_limit
		while _time < end and grind.grinding:
			_hold_balance()
			await get_tree().physics_frame
		_key(KEY_A, false)
		_key(KEY_D, false)
		var reason := grind.last_end_reason if not grind.grinding else &"still grinding"
		var at := float(grind.get("_offset"))
		if reason in [&"end", &"jump", &"thrown", &"still grinding"]:
			rails_held += 1
		else:
			rails_kicked += 1
			rails_note += "%s:%s@%.0f " % [path, reason, float(at)]
		_log("RAIL %s (%.0f m) from %.0f ended %s at %.1f" % [path, target.length(), from,
			reason, float(at)])
		# Land and stand before the next one (a thrown rider must touch the ground again).
		_place(skater.global_position, skater.heading)
		await _wait(1.0)
	_log("RAILS tried=%d held=%d kicked=%d %s" % [rails_tried, rails_held, rails_kicked,
		rails_note])


func _grind_tricks() -> void:
	_rail = level.get_node_or_null(NodePath(run_rail)) as GrindRail
	if _rail == null:
		_log("ERROR no rail at %s" % run_rail)
		return
	_place(_rail.position_at(run_from) + Vector3.UP * DROP,
			_level_dir(_rail.tangent_at(run_from + 1.0)))
	var grind := skater.grind_ability
	if not await _until(func() -> bool: return grind.grinding, 3.0):
		_log("ERROR never caught the rail")
		return
	await _balanced_wait(0.3)
	var keeper := score_keeper
	var start_points := keeper.combo.pending_points if keeper != null else 0
	var start_time := _time
	var names_before := keeper.trick_names.size() if keeper != null else 0
	var named := 0
	for entry: Array in GRIND_TRICK_KEYS:
		if not grind.grinding:
			break
		var keys: Array = entry[0]
		var want: StringName = entry[1]
		for i in range(1, keys.size()):
			_key(keys[i], true)
		await get_tree().physics_frame
		_key(keys[0], true)
		if entry.size() > 2:
			await _balanced_wait(float(entry[2]))
		else:
			await get_tree().physics_frame
		_key(keys[0], false)
		for i in range(1, keys.size()):
			_key(keys[i], false)
		await _balanced_wait(0.15)
		if grind.grind_trick == want:
			grind_tricks_seen += 1
		if keeper != null and keeper.trick_names.has(GrindTricks.display_name(want)):
			named += 1
		await _balanced_wait(TRICK_GAP - 0.15)
		var board := skater.rig.get("board") as Node3D if skater.rig != null else null
		if want == &"boardslide" and board != null:
			grind_trick_posed = absf(wrapf(board.rotation.y, -PI, PI)) > 1.0
		_log("GRIND TRICK %s -> %s board=%s" % [want, grind.grind_trick,
			_v(board.rotation) if board != null else "?"])
	if keeper != null and grind.grinding:
		var plain := roundi(keeper.grind_points_per_second * (_time - start_time))
		grind_trick_points = keeper.combo.pending_points - start_points - plain
		grind_trick_named = named == GRIND_TRICK_KEYS.size() \
				and keeper.trick_names.size() > names_before
	_key(KEY_A, false)
	_key(KEY_D, false)
	_log("GRIND TRICKS seen=%d points=%d named=%s posed=%s names=%s" % [grind_tricks_seen,
		grind_trick_points, grind_trick_named, grind_trick_posed,
		keeper.trick_names if keeper != null else []])


func _balanced_wait(seconds: float) -> void:
	var end := _time + seconds
	while _time < end:
		_hold_balance()
		await get_tree().physics_frame


## A/D against the way the balance bar tips, as a player does.
func _hold_balance() -> void:
	var grind := skater.grind_ability
	if not balance_keys:
		return
	var tips := grind.balance >= 0.0
	_key(KEY_A, grind.grinding and tips and absf(grind.balance) > 0.02)
	_key(KEY_D, grind.grinding and not tips and absf(grind.balance) > 0.02)


## Turns the view [member dash_turn_deg] off the rail, taps the dash key and watches.
func _dash_on_rail() -> void:
	var grind := skater.grind_ability
	var camera := skater.get_viewport().get_camera_3d()
	var way := Vector3.FORWARD
	# Looking along the rail is where the camera already is: no mouse look then.
	var turn_until := _time + (1.0 if not is_zero_approx(dash_turn_deg) else 0.0)
	way = (grind.track.tangent_at(float(grind.get("_offset"))) \
			* float(grind.get("_direction"))).normalized()
	while _time < turn_until and grind.grinding:
		# The rail bends while the view turns: aim off the way it runs now.
		way = (grind.track.tangent_at(float(grind.get("_offset"))) \
				* float(grind.get("_direction"))).normalized()
		var aim := way.rotated(Vector3.UP, deg_to_rad(dash_turn_deg))
		var target := camera.global_position + aim * 50.0
		if _aimed_at(target):
			break
		_look_toward(target)
		_hold_balance()
		await get_tree().physics_frame
	if not grind.grinding:
		return
	var before_speed := float(grind.get("_speed"))
	var before_offset := float(grind.get("_offset"))
	var from := skater.global_position
	var view := -camera.global_basis.z
	if dash_key == "ww":
		for tap in 2:
			_key(KEY_W, true)
			await get_tree().physics_frame
			await get_tree().physics_frame
			_key(KEY_W, false)
			await get_tree().physics_frame
			await get_tree().physics_frame
	else:
		_key(KEY_E, true)
		await get_tree().physics_frame
		_key(KEY_E, false)
	await _balanced_wait(DASH_WATCH)
	dash_grinding = grind.grinding
	if grind.grinding:
		dash_rail_advance = absf(float(grind.get("_offset")) - before_offset)
	_log("DASH dir=%s view=%s way=%s" % [_v(skater.shift_phase.get("_dash_direction")),
		_v(view), _v(way)])
	dash_advance = (skater.global_position - from).dot(view.normalized())
	await _balanced_wait(0.2)
	dash_gain = float(grind.get("_speed")) - before_speed if grind.grinding else 0.0
	_log("DASH view %.0f deg off the rail" % rad_to_deg(view.angle_to(way)))
	_log("DASHED turn=%.0f grinding=%s advance=%.2f gain=%.2f pos=%s" % [dash_turn_deg,
		dash_grinding, dash_advance, dash_gain, _v(skater.global_position)])


func _ring_side() -> void:
	var trials := level.find_children("*", "TimeTrial", true, false)
	if trials.is_empty():
		_log("ERROR no TimeTrial in the level")
		return
	var trial := trials[0] as TimeTrial
	await _until(func() -> bool: return trial.active, 3.0)
	var ring := trial.rings()[0]
	var rest: Variant = ring.get("rest_transform")
	var facing := (rest as Transform3D).basis.z if rest is Transform3D else ring.global_basis.z
	var face := _level_dir(facing)
	var side := face.rotated(Vector3.UP, deg_to_rad(ring_angle_deg))
	var start := ring.global_position + side * ring_back
	start.y = _floor_y(start + Vector3.UP * 20.0)
	var toward := _level_dir(ring.global_position - start)
	var aim := ring.global_position + toward.cross(Vector3.UP).normalized() * ring_aim_off
	toward = _level_dir(aim - start)
	_place(start, toward)
	trial.trial_started.connect(func() -> void: ring_started = true)
	await _wait(0.3)
	var end := _time + 12.0
	var high := ring.global_position.y - start.y > RING_LOW
	var charge_from := -1.0
	while _time < end and not ring_started:
		var to_aim := aim - skater.global_position
		# Past the aim point (it was missed): straight on.
		if _level_dir(to_aim).dot(toward) > 0.0:
			_steer_toward(_level_dir(to_aim))
		_key(KEY_W, true)
		_key(KEY_PUSH, skater.speed < 12.0)
		if high and charge_from < 0.0 and skater.is_on_floor():
			var ahead := Vector2(to_aim.x, to_aim.z).length()
			if ahead <= skater.speed * (SPRING_HOLD + SPRING_RISE):
				charge_from = _time
				_key(KEY_JUMP, true)
		if charge_from >= 0.0 and _time >= charge_from + SPRING_HOLD:
			_key(KEY_JUMP, false)
		await get_tree().physics_frame
	_key(KEY_JUMP, false)
	_key(KEY_W, false)
	_key(KEY_PUSH, false)
	ring_turned = rad_to_deg(facing.normalized().angle_to(ring.global_basis.z.normalized()))
	ring_turned = minf(ring_turned, 180.0 - ring_turned)
	_log("RING from %s started=%s turned=%.1f jumped=%s" % [_v(start), ring_started,
		ring_turned, charge_from >= 0.0])
