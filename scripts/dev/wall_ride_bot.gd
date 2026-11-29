extends "res://scripts/dev/ride_check_bot.gd"
## Dev-only real-play checks for the wall ride ([member GrindAbility.wall_riding]) on level 1's
## tall wall (the art's "Cube 2", 59 x 43 x 3 m) and its long grind beam ("Cube", 3 m tall),
## through real InputEventKey / InputEventMouseButton only. The skater is only placed at a
## start spot facing its run, as a spawn does; the speed comes from the rocket boost (middle
## mouse) or Shift pushes.
##
## Scenarios ([member scenario]):
## [br]- [code]wall_ground[/code]: [constant RUN_UP] m from the wall's face, heading at it
##   [member approach_deg] off head on (toward the wall's -x end), middle mouse held until
##   [constant FAST] m/s, then rolling on into the wall. The level's course is restarted on
##   its wall step first.
## [br]- [code]wall_air[/code]: the same, Space held from [constant CHARGE_AHEAD] m short of
##   the wall and let go [constant JUMP_AHEAD] m short (a spring jump), so the board hits it
##   in the air.
## [br]- [code]wall_slow[/code]: the same run with Shift pushes only (about 12 m/s).
## [br]- [code]head_on[/code]: straight at the wall ([member approach_deg] 0), [member side_key]
##   ("a" or "d") held for the last [constant SIDE_KEY_AHEAD] m.
## [br]- [code]dash_head_on[/code]: straight at the wall at a gentle 6 m/s, the dash key (E)
##   tapped 6 m short of it (what the course's wall step tells the player to do).
## [br]- [code]jump_off[/code]: wall_ground, Space tapped [constant KICK_AFTER] s into the ride.
## [br]- [code]short_wall[/code]: the wall_ground run at the side of the 3 m grind beam.
## [br]- [code]hook_into_wall[/code]: the wall_ground run with the view tipped
##   [constant HOOK_PITCH_DEG] up, the left mouse (grapple_left) pressed [constant HOOK_AHEAD]
##   m short of the wall and held: the hook sticks in the wall and the board rolls into it
##   at wall ride speed with the hook in.
## [br]- [code]hook_on_wall[/code]: the wall_ground run, the left mouse pressed
##   [constant KICK_AFTER] s into the ride (aimed at the wall further along) and held.
## [br][member wall_setting] / [member wall_value] set one GrindAbility property first (the
## spec's lie-catchers).
##
## Read-outs: [member wall_rode], [member ride_time], [member ride_travel] (flat metres made
## along the wall), [member ride_rise] (most the feet got above where the ride began),
## [member ride_drop] (how much lower the ride ended than its highest point),
## [member ride_side] (+1 toward the wall's +x end, -1 the other way), [member entry_speed],
## [member combo_named] (the score keeper named a "Wall Ride"), [member course_done] (the
## course's wall step finished), [member kick_away] (metres off the wall's face 0.5 s after
## the jump-off), [member lean_deg] (the drawn rider's up tilted off upright mid ride),
## [member bails] (bailed landings in the run), [member min_gap] (closest the body got to the
## face before a ride: the run really reached it), [member entered_airborne],
## [member hooked] (a grapple hook stuck during the run), [member hooked_ride_time] (seconds
## the board rode the wall with a hook stuck).

const WALL_PATH := ^"Art/Objects/Cube 2"
const BEAM_PATH := ^"Art/Objects/Cube"
## Metres from the face the run starts, and the rolling speed (m/s) the boost stops at.
const RUN_UP := 45.0
const FAST := 20.0
## Metres short of the wall the air run presses Space (charging a spring jump) and lets it
## go, and the head-on run presses its side key.
const CHARGE_AHEAD := 20.0
const JUMP_AHEAD := 11.0
const SIDE_KEY_AHEAD := 3.0
## Metres short of the wall the hook run presses the grapple, and how far up (degrees) the
## view is tipped first so the crosshair is on the wall, not the floor. 2026-11-29: 6 m, was
## 22 m. The grapple no longer adds energy (the user removed the yank), so a hook from 22 m
## out zipped the board up off the floor, nearly stopped it and let go: it rolled into the
## wall at about 14 m/s, under the wall ride's 18 m/s, hook or no hook, and the lie-catcher
## could not ride. From 6 m the hook sticks within swing reach and the board reaches the
## wall at ride speed with the hook still in.
const HOOK_AHEAD := 6.0
const HOOK_PITCH_DEG := 12.0
## Seconds into the ride the jump-off presses Space.
const KICK_AFTER := 0.4
## Metres along the face (from its middle, toward +x) the run aims at: past the big ramps'
## far end, which stand in front of the wall's -x half.
const AIM_ALONG := 14.0

var approach_deg: float = 40.0
var side_key: String = "d"
var wall_setting: String = ""
var wall_value: Variant = 0.0

var wall_rode: bool = false
var ride_time: float = 0.0
var ride_travel: float = 0.0
var ride_rise: float = 0.0
var ride_drop: float = 0.0
var ride_side: int = 0
var entry_speed: float = 0.0
var combo_named: bool = false
var course_done: bool = false
var kick_away: float = -1.0
var lean_deg: float = 0.0
## Closest (m) the body's side got to the face plane before any ride (0: touching it).
var min_gap: float = INF
## Whether the board was in the air when the ride began.
var entered_airborne: bool = false
var hooked: bool = false
var hooked_ride_time: float = 0.0
var bails: int:
	get:
		return bail_count

var _face_point: Vector3 = Vector3.ZERO
var _face_out: Vector3 = Vector3.ZERO
var _face_along: Vector3 = Vector3.ZERO
var _ride_start: Vector3 = Vector3.ZERO
var _ride_top: float = -INF
var _ride_low: float = INF
var _was_riding: bool = false
var _ride_frames: int = 0


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "WallRide")
	super._ready()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if skater == null:
		return
	var grind := skater.grind_ability
	var hook_on := skater.grapple_ability != null and skater.grapple_ability.is_active()
	hooked = hooked or hook_on
	if grind.wall_riding and hook_on:
		hooked_ride_time += delta
	if grind.wall_riding:
		var y := skater.global_position.y
		if not _was_riding:
			wall_rode = true
			_ride_start = skater.global_position
			entry_speed = Vector2(skater.velocity.x, skater.velocity.z).length()
			_ride_top = y
			_ride_low = y
			entered_airborne = skater.is_airborne()
		ride_time += delta
		_ride_frames += 1
		_ride_top = maxf(_ride_top, y)
		_ride_low = minf(_ride_low, y)
		ride_rise = maxf(ride_rise, y - _ride_start.y)
		ride_drop = _ride_top - _ride_low
		var made := skater.global_position - _ride_start
		ride_travel = absf(Vector3(made.x, 0.0, made.z).dot(_face_along))
		if absf(made.dot(_face_along)) > 0.5:
			ride_side = 1 if made.dot(_face_along) > 0.0 else -1
		if _ride_frames == 20:
			lean_deg = rad_to_deg(skater.rig.global_basis.y.normalized().angle_to(Vector3.UP))
	_was_riding = grind.wall_riding
	if score_keeper != null and "Wall Ride" in score_keeper.trick_names:
		combo_named = true


func _read_args() -> void:
	super._read_args()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--side="):
			side_key = arg.trim_prefix("--side=")


func _run() -> void:
	await _ready_on_flat()
	if wall_setting != "":
		skater.grind_ability.set(wall_setting, wall_value)
	var controller := level as LevelController
	if controller != null and controller.course != null:
		var lines: Array[DialogueLine] = []
		for line: DialogueLine in controller.find_dialogue(&"level_1").lines:
			if line.course_step in [CourseProgress.WALL, CourseProgress.PORTAL]:
				lines.append(line)
		controller.course.start(lines)
	match scenario:
		"wall_ground":
			await _run_at(WALL_PATH, approach_deg, true, false)
		"wall_air":
			await _run_at(WALL_PATH, approach_deg, true, true)
		"wall_slow":
			await _run_at(WALL_PATH, approach_deg, false, false)
		"head_on":
			await _run_at(WALL_PATH, 0.0, true, false)
		"dash_head_on":
			await _run_at(WALL_PATH, 0.0, false, false)
		"jump_off", "hook_into_wall", "hook_on_wall":
			await _run_at(WALL_PATH, approach_deg, true, false)
		"short_wall":
			await _run_at(BEAM_PATH, approach_deg, true, false)
	if controller != null and controller.course != null:
		course_done = controller.course.progress.current() != CourseProgress.WALL
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	_release_all()
	_boost_button(false)
	_log("WALL hooked=%s hooked_ride=%.2f" % [hooked, hooked_ride_time])
	var fmt := "WALL rode=%s time=%.2f travel=%.1f rise=%.2f drop=%.2f side=%d entry=%.1f" \
			+ " named=%s course=%s kick=%.2f lean=%.0f bails=%d gap=%.2f air=%s"
	_log(fmt % [wall_rode, ride_time, ride_travel, ride_rise, ride_drop, ride_side, entry_speed,
		combo_named, course_done, kick_away, lean_deg, bail_count, min_gap, entered_airborne])
	_finish(PackedStringArray())


## Rolls from [constant RUN_UP] m out at the face of the box at [param path] (its -z face
## for the wall, the +z side for the beam), [param degrees] off head on.
func _run_at(path: NodePath, degrees: float, boost: bool, jump: bool) -> void:
	_read_face(path, path == WALL_PATH)
	var aim := _face_point + _face_along * AIM_ALONG
	var turn := deg_to_rad(degrees)
	var travel := (-_face_out * cos(turn) - _face_along * sin(turn)).normalized()
	var start := aim - travel * RUN_UP
	start.y = 0.0
	_place(start, travel)
	await _wait(0.3)
	if scenario == "hook_into_wall":
		await _look_until(Vector2(0.0, -6.0), func() -> bool:
			return -skater.camera.global_basis.z.y >= sin(deg_to_rad(HOOK_PITCH_DEG)))
	var hook_pressed := false
	if boost:
		_boost_button(true)
	else:
		_key(KEY_PUSH, true)
	var pressed_side := false
	var jumped := false
	var charging := false
	var end := _time + 12.0
	while _time < end and not skater.grind_ability.wall_riding:
		var gap := _gap()
		min_gap = minf(min_gap, gap)
		if boost and skater.speed >= FAST:
			_boost_button(false)
		if jump and not charging and not jumped and gap <= CHARGE_AHEAD:
			charging = true
			_boost_button(false)
			_key(KEY_JUMP, true)
		if charging and not jumped and gap <= JUMP_AHEAD:
			jumped = true
			_key(KEY_JUMP, false)
		if scenario == "dash_head_on":
			# A gentle roll (Shift let go at 6 m/s), then the dash key 6 m short of the wall.
			_key(KEY_PUSH, skater.speed < 6.0)
			if not jumped and gap <= 6.0:
				jumped = true
				await _tap(KEY_E, 0.08)
		if scenario == "hook_into_wall" and not hook_pressed and gap <= HOOK_AHEAD:
			hook_pressed = true
			_mouse_button(MOUSE_BUTTON_LEFT, true)
		if scenario == "head_on" and not pressed_side and gap <= SIDE_KEY_AHEAD:
			pressed_side = true
			_key(KEY_D if side_key == "d" else KEY_A, true)
		if gap < -2.0 or (gap < 1.5 and skater.speed < 2.0):
			break
		await get_tree().physics_frame
	_boost_button(false)
	_key(KEY_JUMP, false)
	_key(KEY_PUSH, false)
	if not skater.grind_ability.wall_riding:
		await _wait(1.0)
		return
	if scenario == "jump_off":
		await _wait(KICK_AFTER)
		_key(KEY_A, false)
		_key(KEY_D, false)
		await _tap(KEY_JUMP, 0.08)
		await _wait(0.5)
		kick_away = _gap()
	if scenario == "hook_on_wall":
		await _wait(KICK_AFTER)
		_mouse_button(MOUSE_BUTTON_LEFT, true)
	await _until(func() -> bool: return not skater.grind_ability.wall_riding, 6.0)
	_key(KEY_A, false)
	_key(KEY_D, false)
	await _wait(1.5)


## Metres from the body's side to the face plane (negative: through it).
func _gap() -> float:
	return (skater.global_position - _face_point).dot(_face_out) - 0.5


func _read_face(path: NodePath, near_side: bool) -> void:
	var body := level.get_node(path) as Node3D
	var box: BoxShape3D = null
	for child: Node in body.get_children():
		var holder := child as CollisionShape3D
		if holder != null and holder.shape is BoxShape3D:
			box = holder.shape as BoxShape3D
	var basis := body.global_basis.orthonormalized()
	var half := box.size * 0.5 if box != null else Vector3.ONE
	var z := basis.z.normalized()
	_face_out = -z if near_side else z
	_face_out.y = 0.0
	_face_out = _face_out.normalized()
	_face_along = basis.x.normalized()
	_face_point = body.global_position + _face_out * half.z
	_face_point.y = 0.0
