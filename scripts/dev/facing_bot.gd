extends "res://scripts/dev/ride_check_bot.gd"
## Dev-only real-play check that the board points the way it is going (BoardFacesTravel).
## User, 2026-11-29: "Sometimes the player or board just doesnt point in the direction its
## going like baord will be flying foward and the boward is side ways."
##
## Every physics frame with no trick playing, no grab and the board moving faster than
## [constant MIN_SPEED] m/s flat, it measures the angle between the drawn board's forward
## (the rig's -Z, flattened) and the flat velocity, folded to 0..90 degrees (riding fakie,
## board backwards along the travel, is 0). [member worst_air_deg] / [member worst_ground_deg]
## keep the worst; [member air_frames_off] counts air frames over [constant OFF_DEG].
##
## Scenarios ([member facing_scenario]); input is real events only, setups are placements:
## [br]- [code]air_wall[/code]: level 1's flat run; Shift pushes to speed toward an invisible
##   level wall at [member wall_angle] degrees off its normal, Space jumps 1 s before it; the
##   board flies into the wall and slides along it. [member hit_wall] once it touched.
## [br]- [code]air_hook[/code]: level 1's flat run; Shift pushes, Space jumps, the view turned
##   [member hook_view_deg] right and up, left mouse hooks for [member hook_hold] s, then
##   lets go and flies on to the landing. The air frames after the release are measured
##   ([member worst_after_hook_deg]).
## [br]- [code]air_pull[/code]: level 1's flat run; Shift pushes, Space jumps, then (setup, a
##   magnet or launch lane does this from outside the skater) the flight is bent sideways
##   by 45 deg at 120 deg/s.
## [br]- [code]air_spin[/code] (lie-catcher): level 1's flat run; Shift pushes, Space jumps,
##   Q held while the mouse turns (the call a captured mouse's motion makes; headless never
##   captures it) until the rider has spun 90 deg, then Q let go: the rider flies on
##   sideways on purpose, which the read-outs must see.

const MIN_SPEED := 4.0
const OFF_DEG := 30.0

var facing_scenario: String = "air_wall"
var wall_angle: float = 50.0
var hook_view_deg: float = 70.0
var hook_hold: float = 1.0

var worst_air_deg: float = 0.0
var worst_ground_deg: float = 0.0
var air_frames: int = 0
var air_frames_off: int = 0
var worst_after_hook_deg: float = 0.0
var hit_wall: bool = false
var measured_frames: int = 0
## Air frames measured while a grapple hook was stuck.
var hooked_air_frames: int = 0
## Longest unbroken stretch (s) of air frames over [constant OFF_DEG].
var longest_off_air: float = 0.0

var _off_run: float = 0.0

var _after_hook: bool = false


func _ready() -> void:
	set_meta("verify_unit", "BoardFacesTravel")
	if get_tree().current_scene == self:
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with("--facing="):
				facing_scenario = arg.trim_prefix("--facing=")
			elif arg.begins_with("--wall-angle="):
				wall_angle = float(arg.trim_prefix("--wall-angle="))
			elif arg.begins_with("--hook-view="):
				hook_view_deg = float(arg.trim_prefix("--hook-view="))
	super._ready()


func _run() -> void:
	await _wait(0.5)
	await _ready_on_flat()
	match facing_scenario:
		"air_wall":
			await _air_wall()
		"air_hook":
			await _air_hook()
		"air_pull":
			await _air_pull()
		"air_spin":
			await _air_spin()
	_release_all()
	_log(("FACING %s worst_air=%.1f worst_ground=%.1f air_frames=%d off=%d after_hook=%.1f"
		+ " wall=%s longest_off=%.2f hooked=%d") % [
		facing_scenario, worst_air_deg, worst_ground_deg, air_frames, air_frames_off,
		worst_after_hook_deg, hit_wall, longest_off_air, hooked_air_frames])
	_finish(PackedStringArray())


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if skater == null or not skater.input_enabled:
		return
	for i: int in skater.get_slide_collision_count():
		if skater.get_slide_collision(i).get_collider() is InvisibleBarrier:
			hit_wall = true
	if skater.current_trick != &"" or skater.current_grab != &"":
		return
	if skater.grind_ability != null and skater.grind_ability.is_active():
		return
	var flat := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	if flat.length() < MIN_SPEED:
		return
	var forward := -skater.rig.global_basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		return
	var deg := rad_to_deg(forward.normalized().angle_to(flat.normalized()))
	deg = minf(deg, 180.0 - deg)
	measured_frames += 1
	if skater.is_airborne():
		air_frames += 1
		if skater.grapple_ability != null and skater.grapple_ability.is_active():
			hooked_air_frames += 1
		worst_air_deg = maxf(worst_air_deg, deg)
		if deg > OFF_DEG:
			air_frames_off += 1
			_off_run += delta
			longest_off_air = maxf(longest_off_air, _off_run)
		else:
			_off_run = 0.0
		if _after_hook:
			worst_after_hook_deg = maxf(worst_after_hook_deg, deg)
	else:
		_off_run = 0.0
		worst_ground_deg = maxf(worst_ground_deg, deg)


func _collect(node: Node, into: Array) -> void:
	if node is InvisibleBarrier:
		into.append(node)
	for child: Node in node.get_children():
		_collect(child, into)


func _air_wall() -> void:
	# A ray along the board finds the wall ahead; the run starts facing it at wall_angle off.
	var space := skater.get_world_3d().direct_space_state
	var start := skater.global_position + Vector3.UP * 1.0
	var best_dir := Vector3.ZERO
	var best_hit := {}
	for i: int in 16:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
		var query := PhysicsRayQueryParameters3D.create(start, start + dir * 900.0)
		query.exclude = [skater.get_rid()]
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not (hit["collider"] is InvisibleBarrier):
			continue
		if best_hit.is_empty() or start.distance_to(hit["position"]) \
				< start.distance_to(best_hit["position"]):
			best_hit = hit
			best_dir = dir
	if best_hit.is_empty():
		_log("ERROR no invisible wall found from the flat run")
		return
	var normal: Vector3 = best_hit["normal"]
	normal.y = 0.0
	normal = normal.normalized()
	var wall_at: Vector3 = best_hit["position"]
	# Start 70 m out from the wall, aimed into it wall_angle off its normal.
	var into := (-normal).rotated(Vector3.UP, deg_to_rad(wall_angle))
	var from := wall_at - into * 70.0
	from.y = skater.global_position.y
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 50.0,
		from + Vector3.DOWN * 200.0)
	query.exclude = [skater.get_rid()]
	var ground := space.intersect_ray(query)
	if not ground.is_empty():
		from = ground["position"]
	_place(from, into)
	await _wait(0.3)
	_key(KEY_PUSH, true)
	await _until(func() -> bool:
		return _flat_distance(skater.global_position, wall_at) < 9.0 or hit_wall, 8.0)
	_key(KEY_PUSH, false)
	_key(KEY_JUMP, true)
	await _wait(0.12)
	_key(KEY_JUMP, false)
	await _until(func() -> bool: return skater.is_airborne(), 1.0)
	await _until(func() -> bool: return not skater.is_airborne(), 4.0)
	await _wait(0.3)


func _air_hook() -> void:
	_key(KEY_PUSH, true)
	await _wait(1.2)
	_key(KEY_PUSH, false)
	_key(KEY_JUMP, true)
	await _wait(0.3)
	_key(KEY_JUMP, false)
	await _until(func() -> bool: return skater.is_airborne(), 1.0)
	var from := skater.heading
	await _look_until(Vector2(60.0, -20.0), func() -> bool:
		var view := -skater.camera.global_basis.z
		var flat := Vector3(view.x, 0.0, view.z).normalized()
		return absf(rad_to_deg(from.signed_angle_to(flat, Vector3.UP))) >= hook_view_deg)
	_log("HOOK press at %s air=%s view %s" % [_v(skater.global_position), skater.is_airborne(),
		_v(-skater.camera.global_basis.z)])
	_mouse_button(MOUSE_BUTTON_LEFT, true)
	await _wait(hook_hold)
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	_after_hook = true
	await _until(func() -> bool: return not skater.is_airborne(), 6.0)
	_after_hook = false
	await _wait(0.3)


func _air_pull() -> void:
	_key(KEY_PUSH, true)
	await _wait(1.2)
	_key(KEY_PUSH, false)
	_key(KEY_JUMP, true)
	await _wait(0.12)
	_key(KEY_JUMP, false)
	await _until(func() -> bool: return skater.is_airborne(), 1.0)
	var turned := 0.0
	while turned < 45.0 and skater.is_airborne():
		await get_tree().physics_frame
		var step := minf(120.0 * get_physics_process_delta_time(), 45.0 - turned)
		turned += step
		var v := skater.velocity
		var flat := Vector3(v.x, 0.0, v.z).rotated(Vector3.UP, deg_to_rad(step))
		skater.velocity = Vector3(flat.x, v.y, flat.z)
	await _until(func() -> bool: return not skater.is_airborne(), 4.0)
	await _wait(0.3)


func _air_spin() -> void:
	_key(KEY_PUSH, true)
	await _wait(1.2)
	_key(KEY_PUSH, false)
	_key(KEY_JUMP, true)
	await _wait(0.25)
	_key(KEY_JUMP, false)
	await _until(func() -> bool: return skater.is_airborne(), 1.0)
	_key(KEY_TRICK, true)
	var end := _time + 1.0
	while absf(skater.spin_yaw) < deg_to_rad(90.0) and _time < end and skater.is_airborne():
		skater.look_with_mouse(Vector2(-30.0, 0.0))
		await get_tree().physics_frame
	_key(KEY_TRICK, false)
	await _until(func() -> bool: return not skater.is_airborne(), 4.0)
	await _wait(0.3)
