extends "res://scripts/dev/play_bot.gd"
## Dev-only real-play checks for the rocket boost and for dialogue holding the player, on
## top of the play bot (real InputEventKey / InputEventMouseButton through
## [method Input.parse_input_event] only; nothing on the skater is set directly, except
## placing it at a start spot the way a spawn does).
##
## Scenarios ([member scenario]):
## [br]- [code]rough_boost[/code]: a level from its spawn (level 7 in the spec,
##   [member level_path]), middle mouse held for [member boost_hold] s, no steering key.
##   [member ground_yaw_drift] adds up how far the heading turned on frames the board
##   rolls on the ground.
## [br]- [code]flat_boost[/code] / [code]flat_push[/code]: level 1's flat run, middle mouse
##   (or Shift, the plain push) held for [member boost_hold] s. [member top_ground_speed].
## [br]- [code]boost_turn[/code]: level 1's flat run, middle mouse held; once past 20 m/s, D
##   held for 0.5 s. [member boost_turn_rate] is the mean turn rate (deg/s) on those frames.
## [br]- [code]aim_up[/code]: level 1's flat run, the view turned up until the view looks at
##   least [constant AIM_UP_DEG] degrees up, then middle mouse held for [member boost_hold] s
##   with no key. [member peak_rise] (m above the start), [member left_ground].
## [br]- [code]aim_side[/code]: level 1's flat run, middle mouse held until 20 m/s, then the
##   view turned right until it is [constant AIM_SIDE_DEG] degrees off the board, boost
##   still held for 1 s with no key. [member aim_turn_deg] (how far the heading turned),
##   [member aim_top_speed].
##   Both also record [member boost_trauma] (the most camera shake while boosting).
## [br]- [code]dialogue_hold[/code]: level 1 with its opening dialogue still on: W, Shift
##   and middle mouse held for 1.5 s ([member moved_in_dialogue]), then the dialogue read
##   through with Enter and Shift held for 1 s ([member moved_after_dialogue]).
## [br]- [code]portal_dialogue[/code]: level 1, dialogue read through, then the goal is
##   reached (setup: [method LevelController.open_portal] + announce_unlock); once the
##   portal remarks play (passive), Shift is held for 1 s ([member moved_in_portal_dialogue]).
## [br]- [code]r1_to_portal[/code]: level 4 ([member level_path]) from its spawn: the opening
##   dialogue read through with Enter, then only the pad's R1 (rocket_boost, a real
##   InputEventJoypadButton) held until the level is completed or 15 s pass.
##   [member exit_open_after_dialogue], [member points_banked], [member level_done],
##   [member seconds_to_portal]. [member arrive_yaw] turns the heading first (setup, as a
##   seamless arrival from level 3 leaves the board pointing wherever it went in);
##   [member r1_hold] lets R1 go early (a weaker run).
## [br]- [code]ground_hook[/code]: level 1's flat run; middle mouse ([member hook_with_boost])
##   or Shift held for [member run_up] s, then the left mouse (grapple_left) pressed at the aim (the
##   floor a few metres ahead) and held for 1.5 s with the speed still held.
##   [member hooked_frames], [member top_hooked_speed], [member biggest_step].

## Frames the board rolled on the ground with the boost on and no steering key.
var boost_ground_frames: int = 0
## Degrees the heading turned, summed over [member boost_ground_frames].
var ground_yaw_drift: float = 0.0
## Fastest speed (m/s) while rolling on the ground.
var top_ground_speed: float = 0.0
## aim_up: highest the skater rose above where it started (m).
var peak_rise: float = 0.0
## aim_up: the skater left the ground while boosting.
var left_ground: bool = false
## aim_side: degrees the heading turned toward the view while boosting, no key held.
var aim_turn_deg: float = 0.0
## aim_side: fastest speed (m/s) after the view turned.
var aim_top_speed: float = 0.0
## Most camera shake (RideFx trauma, 0..1) on a frame the boost burned.
var boost_trauma: float = 0.0
## Mean turn rate (deg/s) while boosting past 20 m/s with D held; 0 if never measured.
var boost_turn_rate: float = 0.0
## Frames that went into [member boost_turn_rate].
var turn_frames: int = 0
## True once the level's opening dialogue was seen playing (not passive).
var dialogue_seen: bool = false
## Metres the skater moved while the opening dialogue played and keys were held.
var moved_in_dialogue: float = -1.0
## Metres moved in 1 s of Shift after the dialogue was read through.
var moved_after_dialogue: float = -1.0
## True once the portal remarks were seen playing passively.
var portal_dialogue_seen: bool = false
## Metres moved in 1 s of Shift while the portal remarks played.
var moved_in_portal_dialogue: float = -1.0
## r1_to_portal: the exit was open right after the dialogue, before any riding.
var exit_open_after_dialogue: bool = false
## r1_to_portal: points in the level's goal when the level was completed (or at the end).
var points_banked: int = -1
## r1_to_portal: the level emitted level_completed (the player rode through the exit).
var level_done: bool = false
## r1_to_portal: seconds from R1 going down to level_completed (-1 if never).
var seconds_to_portal: float = -1.0
## How long the boost is held (s).
var boost_hold: float = 2.0
## dialogue_hold: read the opening dialogue through after the hold (false: never).
var read_through: bool = true
## r1_to_portal: seconds R1 stays down before it is let go (negative: until the end).
var r1_hold: float = -1.0
## r1_to_portal: when not NAN, the skater starts this far along z instead (setup, where
## riding out of level 4's way in from level 3 puts it: z -31.07).
var start_z: float = NAN
## r1_to_portal: reach the level through the real game flow (scenes/game.tscn on a private
## GameState and save) by riding out of the previous level's exit, as the player does,
## instead of loading the level scene alone. Setup: on the previous level the dialogue is
## read through with Enter, its exit opened and the skater set rolling at it from 12 m.
var via_flow: bool = false
## r1_to_portal: when above 0, a weaker run (setup, like a spawn): the skater is put on the
## ramp at z [constant RAMP_START_Z] rolling at this speed (m/s) before R1 goes down.
var ramp_start_speed: float = 0.0
## r1_to_portal: when not NAN, the skater is put on the ramp's run-in at this z (setup, like
## a spawn: on the surface, facing down the run toward the exit) rolling at
## [member ramp_start_speed] (0: from rest) before R1 goes down. 2026-11-29 (user: "It's
## fine now"): R1 held from the spawn flies over the drop at the boost cap and under the
## exit, which the user accepts; a launch from the run-in is the way in that is tested.
var ramp_z: float = NAN
## r1_to_portal: degrees the heading is turned (about up) before R1 goes down.
var arrive_yaw: float = 0.0
## ground_hook: the speed comes from the rocket boost (true) or Shift pushes (false).
var hook_with_boost: bool = true
## ground_hook: seconds of speed-building before the hook is pressed.
var run_up: float = 0.8
## ground_hook: press the grapple at all (false: the lie-catcher never hooks).
var press_hook: bool = true
## ground_hook: W (move forward) held from the hook on, as when circling the anchor.
var hold_forward: bool = false
## ground_hook: degrees the skater went round the first hook's anchor (flat), summed.
var orbit_degrees: float = 0.0
## ground_hook: mean speed (m/s) over the hooked frames.
var mean_hooked_speed: float = 0.0
## ground_hook: rolling speed (m/s) at the end of the 1.5 s hold.
var end_speed: float = 0.0
## ground_hook: physics frames a hook was stuck.
var hooked_frames: int = 0
## ground_hook: fastest speed (m/s) on a frame a hook was stuck.
var top_hooked_speed: float = 0.0
## ground_hook: the longest the skater moved in one physics frame (m) while hooked.
var biggest_step: float = 0.0

var _boost_held: bool = false

const FLAT_START := Vector3(-2.0, 0.0, 50.0)
const FLAT_FACING := Vector3(1.0, 0.0, 0.0)
const TURN_FROM_SPEED := 20.0
const AIM_UP_DEG := 35.0
const AIM_SIDE_DEG := 80.0
const RAMP_START_Z := 150.0
## rough_boost: seconds to wait for the first landing off the spawn before boosting.
const LAND_WAIT := 8.0
const GAME_FLOW_SCENE := "res://scenes/game.tscn"
const FLOW_SAVE_PATH := "user://ride_check_flow.cfg"

var _flow: GameFlow = null


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "RocketRide")
	# Mounted by the matrix, the fixture's props (scenario, level_path) are set right after
	# the bot enters the tree: the level is loaded once they are in.
	_start.call_deferred()


func _start() -> void:
	if via_flow:
		await _start_via_flow()
		return
	# real_progress (play_bot) is applied before the level enters the tree.
	super._ready()


func _run() -> void:
	await _wait(0.5)
	match scenario:
		"rough_boost":
			await _rough_boost()
		"flat_boost", "flat_push":
			await _flat(scenario == "flat_boost")
		"boost_turn":
			await _boost_turn()
		"aim_up":
			await _aim_up()
		"aim_side":
			await _aim_side()
		"dialogue_hold":
			await _dialogue_hold()
		"portal_dialogue":
			await _portal_dialogue()
		"r1_to_portal":
			await _r1_to_portal()
		"ground_hook":
			await _ground_hook()
	_release_all()
	_boost_button(false)
	_finish(PackedStringArray())


func _exit_tree() -> void:
	_boost_button(false)
	if FileAccess.file_exists(FLOW_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FLOW_SAVE_PATH))
	super._exit_tree()


## [member via_flow]: the game flow on the level before [member level_path]'s, ridden out of
## its exit into it; then the scenario runs there.
func _start_via_flow() -> void:
	var target := (load(level_path) as PackedScene).instantiate() as LevelController
	var number := target.level_number
	target.free()
	var config := ConfigFile.new()
	config.set_value(GAME_STATE.SAVE_SECTION, GAME_STATE.SAVE_KEY_LEVEL, number - 1)
	config.save(FLOW_SAVE_PATH)
	_flow = (load(GAME_FLOW_SCENE) as PackedScene).instantiate() as GameFlow
	progress = GAME_STATE.new()
	progress.name = "RideCheckProgress"
	progress.save_path = FLOW_SAVE_PATH
	_flow.add_child(progress)
	_flow.game_state = progress
	_flow.fade_seconds = 0.0
	add_child(_flow)
	await get_tree().physics_frame
	_flow.continue_game()
	await _until(func() -> bool: return _flow.current_screen is LevelController, 5.0)
	var before := _flow.current_screen as LevelController
	if before == null:
		_log("ERROR the game flow did not open a level")
		_finish(["no level"])
		return
	level = before
	skater = before.skater
	await _wait(1.0)
	if before.dialogue_box != null:
		await _read_through(before.dialogue_box)
	await _wait_for_controls()
	before.open_portal()
	var opening := PortalPlacement.opening(before.portal.global_transform)
	_place(opening.origin + opening.basis.z * 12.0 - Vector3.UP, -opening.basis.z)
	skater.set_speed(20.0)
	await _until(func() -> bool: return _flow.current_screen != before, 5.0)
	var after := _flow.current_screen as LevelController
	if after == null or after == before or after.level_number != number:
		_log("ERROR did not ride into level %d" % number)
		_finish(["no crossing"])
		return
	level = after
	skater = after.skater
	score_keeper = _find(level, func(n: Node) -> bool: return n is ScoreKeeper) as ScoreKeeper
	_connect_events()
	_log("START via flow into %s at %s heading %s" % [level_path, _v(skater.global_position),
		_v(skater.heading)])
	_run.call_deferred()


# --- scenarios ------------------------------------------------------------------------------

func _rough_boost() -> void:
	await _wait_for_controls()
	# The boost is read on the ground: wait for the first landing off the spawn (2026-11-29:
	# level 7's re-exported spawn drops about 44 m, so the boost was all airborne).
	await _until(func() -> bool: return skater.is_on_floor() and not skater.is_airborne(),
			LAND_WAIT)
	_log("ROUGH landed=%s at %s" % [skater.is_on_floor(), _v(skater.global_position)])
	var facing: Vector3 = (SPOTS.get(level_path, {}) as Dictionary).get("rough_facing",
			Vector3.ZERO)
	if not facing.is_zero_approx():
		# Setup, as a spawn does: turned to the level's open flat (2026-11-29: level 7's
		# re-exported spawn faces a steep ramp about 4 m ahead, so the boost ran up it).
		_place(skater.global_position, facing)
		await _wait(0.3)
	_boost_button(true)
	var last := skater.heading
	var end := _time + boost_hold
	while _time < end:
		await get_tree().physics_frame
		var now := skater.heading
		if skater.rocket_boost.boosting and skater.is_on_floor() and not skater.is_airborne():
			boost_ground_frames += 1
			ground_yaw_drift += absf(rad_to_deg(last.signed_angle_to(now, Vector3.UP)))
			top_ground_speed = maxf(top_ground_speed, skater.speed)
		last = now
	_boost_button(false)
	_log("ROUGH frames=%d drift=%.2f deg" % [boost_ground_frames, ground_yaw_drift])


func _flat(boost: bool) -> void:
	await _ready_on_flat()
	if boost:
		_boost_button(true)
	else:
		_key(KEY_PUSH, true)
	var end := _time + boost_hold
	while _time < end:
		await get_tree().physics_frame
		if skater.is_on_floor() and not skater.is_airborne():
			top_ground_speed = maxf(top_ground_speed, skater.speed)
	_log("FLAT boost=%s top=%.2f" % [boost, top_ground_speed])


func _boost_turn() -> void:
	await _ready_on_flat()
	_boost_button(true)
	await _until(func() -> bool: return skater.speed >= TURN_FROM_SPEED, 3.0)
	_key(KEY_D, true)
	var last := skater.heading
	var turned := 0.0
	var end := _time + 0.5
	while _time < end:
		await get_tree().physics_frame
		var now := skater.heading
		if skater.rocket_boost.boosting and skater.is_on_floor() and not skater.is_airborne() \
				and skater.speed >= TURN_FROM_SPEED:
			turn_frames += 1
			turned += absf(rad_to_deg(last.signed_angle_to(now, Vector3.UP)))
		last = now
	_key(KEY_D, false)
	if turn_frames > 0:
		boost_turn_rate = turned / (float(turn_frames) / Engine.physics_ticks_per_second)
	_log("TURN frames=%d rate=%.1f deg/s speed=%.1f" % [turn_frames, boost_turn_rate,
		skater.speed])


func _aim_up() -> void:
	await _ready_on_flat()
	await _look_until(Vector2(0.0, -20.0), func() -> bool:
		return -skater.camera.global_basis.z.y >= sin(deg_to_rad(AIM_UP_DEG)))
	var start_y := skater.global_position.y
	_boost_button(true)
	var end := _time + boost_hold
	while _time < end:
		await get_tree().physics_frame
		_note_trauma()
		peak_rise = maxf(peak_rise, skater.global_position.y - start_y)
		left_ground = left_ground or (skater.rocket_boost.boosting and skater.is_airborne())
	_boost_button(false)
	_log("AIM_UP rise=%.2f left_ground=%s view_up=%.2f" % [peak_rise, left_ground,
		-skater.camera.global_basis.z.y])


func _aim_side() -> void:
	await _ready_on_flat()
	_boost_button(true)
	await _until(func() -> bool: return skater.speed >= TURN_FROM_SPEED, 3.0)
	var from := skater.heading
	await _look_until(Vector2(20.0, 0.0), func() -> bool:
		var view := -skater.camera.global_basis.z
		var flat := Vector3(view.x, 0.0, view.z).normalized()
		return absf(rad_to_deg(skater.heading.signed_angle_to(flat, Vector3.UP))) >= AIM_SIDE_DEG)
	var end := _time + 1.0
	while _time < end:
		await get_tree().physics_frame
		_note_trauma()
		aim_top_speed = maxf(aim_top_speed, skater.velocity.length())
	aim_turn_deg = absf(rad_to_deg(from.signed_angle_to(skater.heading, Vector3.UP)))
	_boost_button(false)
	_log("AIM_SIDE turned=%.1f deg speed=%.1f top=%.1f" % [aim_turn_deg, skater.speed,
		aim_top_speed])


## Turns the view by [param step] (mouse pixels) a frame until [param done] (at most 3 s).
## Setup: through the camera rig's look_mouse, the call mouse motion makes once the mouse is
## captured (a headless display server never captures it, so motion events are dropped).
func _look_until(step: Vector2, done: Callable) -> void:
	var end := _time + 3.0
	while not done.call() and _time < end:
		skater.camera_rig.look_mouse(step)
		await get_tree().physics_frame


func _note_trauma() -> void:
	var fx := skater.get_node_or_null(^"RideFx") as RideFx
	if fx != null and skater.rocket_boost.boosting:
		boost_trauma = maxf(boost_trauma, fx.trauma)


func _dialogue_hold() -> void:
	var box := _dialogue_box()
	if box == null:
		_log("ERROR no dialogue box")
		return
	await _until(func() -> bool: return box.is_playing(), 3.0)
	dialogue_seen = box.is_playing() and not box.passive
	var from := skater.global_position
	_key(KEY_W, true)
	_key(KEY_PUSH, true)
	_boost_button(true)
	await _wait(1.5)
	moved_in_dialogue = _flat_distance(from, skater.global_position)
	_release_all()
	_boost_button(false)
	if read_through:
		await _read_through(box)
	from = skater.global_position
	_key(KEY_PUSH, true)
	await _wait(1.0)
	_key(KEY_PUSH, false)
	moved_after_dialogue = _flat_distance(from, skater.global_position)
	_log("DIALOGUE seen=%s moved_in=%.2f moved_after=%.2f" % [dialogue_seen, moved_in_dialogue,
		moved_after_dialogue])


func _portal_dialogue() -> void:
	await _ready_on_flat()
	var controller := level as LevelController
	var box := _dialogue_box()
	if controller == null or box == null:
		_log("ERROR no level controller or dialogue box")
		return
	# Setup: the goal is reached (the score it takes is not what this checks).
	controller.open_portal()
	controller.announce_unlock()
	await _until(func() -> bool: return box.is_playing() and box.passive, 12.0)
	portal_dialogue_seen = box.is_playing() and box.passive
	var from := skater.global_position
	_key(KEY_PUSH, true)
	await _wait(1.0)
	_key(KEY_PUSH, false)
	moved_in_portal_dialogue = _flat_distance(from, skater.global_position)
	_log("PORTAL seen=%s moved=%.2f" % [portal_dialogue_seen, moved_in_portal_dialogue])


func _r1_to_portal() -> void:
	var controller := level as LevelController
	var box := _dialogue_box()
	if controller == null:
		_log("ERROR no level controller")
		return
	controller.level_completed.connect(func() -> void: level_done = true)
	if box != null:
		await _read_through(box)
	await _wait_for_controls()
	if not is_nan(start_z):
		var at := skater.global_position
		_place(Vector3(at.x, at.y, start_z), skater.heading)
	if ramp_start_speed > 0.0 or not is_nan(ramp_z):
		var on_ramp := _ramp_point(ramp_z if not is_nan(ramp_z) else RAMP_START_Z)
		_place(on_ramp, Vector3.FORWARD.rotated(Vector3.UP, PI))
		skater.set_speed(ramp_start_speed)
	if arrive_yaw != 0.0:
		_place(skater.global_position, skater.heading.rotated(Vector3.UP, deg_to_rad(arrive_yaw)))
	await _wait(0.1)
	exit_open_after_dialogue = controller.portal != null and controller.portal.is_open
	var from := _time
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	var next_trace := 0.0
	var let_go := r1_hold >= 0.0
	while _time - from < 15.0 and not level_done:
		await get_tree().physics_frame
		if let_go and _time - from >= r1_hold:
			let_go = false
			_pad_button(JOY_BUTTON_RIGHT_SHOULDER, false)
		if _time - from >= next_trace:
			next_trace += 0.5
			var lane := level.get_node_or_null(^"LaunchLane")
			_log("R1 t=%.1f at %s speed %.1f air=%s boost=%s lane turned %s guided %s" % [
				_time - from, _v(skater.global_position), skater.speed, skater.is_airborne(),
				skater.rocket_boost.boosting, lane.get(&"turned_degrees") if lane else "-",
				lane.get(&"guided_speed") if lane else "-"])
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	if level_done:
		seconds_to_portal = _time - from
	points_banked = controller.goal.points if controller.goal != null else -1
	_log("R1 open_after_dialogue=%s done=%s seconds=%.2f points=%d at %s" % [
		exit_open_after_dialogue, level_done, seconds_to_portal, points_banked,
		_v(skater.global_position)])


func _ground_hook() -> void:
	await _ready_on_flat()
	if hook_with_boost:
		_boost_button(true)
	else:
		_key(KEY_PUSH, true)
	await _wait(run_up)
	var grapple := skater.grapple_ability
	if press_hook:
		_mouse_button(MOUSE_BUTTON_LEFT, true)
	if hold_forward:
		_key(KEY_W, true)
	var last := skater.global_position
	var last_out := Vector3.ZERO
	var speed_sum := 0.0
	var end := _time + 1.5
	while _time < end:
		await get_tree().physics_frame
		var now := skater.global_position
		if grapple.is_active():
			hooked_frames += 1
			top_hooked_speed = maxf(top_hooked_speed, skater.velocity.length())
			biggest_step = maxf(biggest_step, now.distance_to(last))
			speed_sum += skater.speed
			var out := now - grapple.rope(0).anchor
			out.y = 0.0
			# Only real going round counts: passing over the anchor flips the direction at once.
			var turn := absf(rad_to_deg(last_out.signed_angle_to(out, Vector3.UP))) \
					if not last_out.is_zero_approx() else 0.0
			if out.length() > 1.5 and last_out.length() > 1.5 and turn < 30.0:
				orbit_degrees += turn
			last_out = out
		last = now
	end_speed = skater.speed
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	_key(KEY_W, false)
	if hooked_frames > 0:
		mean_hooked_speed = speed_sum / hooked_frames
	_log("HOOK end=%.1f" % end_speed)
	_log("HOOK boost=%s frames=%d top=%.1f mean=%.1f orbit=%.0f step=%.2f at %s" % [
		hook_with_boost, hooked_frames, top_hooked_speed, mean_hooked_speed, orbit_degrees,
		biggest_step, _v(skater.global_position)])


# --- helpers --------------------------------------------------------------------------------

## Reads level 1's opening dialogue through and stands the skater on the flat run.
func _ready_on_flat() -> void:
	var box := _dialogue_box()
	if box != null:
		await _read_through(box)
	await _wait_for_controls()
	_place(FLAT_START, FLAT_FACING)
	await _wait(0.4)


## The ramp's surface under (spawn x, [param z]): a ray straight down from high above.
func _ramp_point(z: float) -> Vector3:
	var at := skater.global_position
	var from := Vector3(at.x, at.y + 200.0, z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 400.0)
	query.exclude = [skater.get_rid()]
	var hit := skater.get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3) + Vector3.UP * 0.3 if not hit.is_empty() \
		else Vector3(at.x, 0.0, z)


func _read_through(box: DialogueBox) -> void:
	var end := _time + SCENARIO_TIMEOUT * 0.5
	while _time < end and box.is_playing() and not box.passive:
		await _tap(KEY_SPACE, 0.05)
		await _wait(0.15)


func _dialogue_box() -> DialogueBox:
	var controller := level as LevelController
	return controller.dialogue_box if controller != null else null


func _boost_button(pressed: bool) -> void:
	if _boost_held == pressed:
		return
	_boost_held = pressed
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_MIDDLE
	event.pressed = pressed
	event.position = get_viewport().get_visible_rect().size * 0.5
	event.global_position = event.position
	Input.parse_input_event(event)


func _mouse_button(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = get_viewport().get_visible_rect().size * 0.5
	event.global_position = event.position
	Input.parse_input_event(event)


func _pad_button(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = InputBindings.HEADLESS_PAD
	event.button_index = button
	event.pressed = pressed
	event.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(event)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
