extends "res://scripts/dev/ride_check_bot.gd"
## Dev-only real-play checks for drawn grind rails ([GrindRail]) on level 3's "Grind Rail 2"
## (the long rail high over the ground), through real InputEventKey / InputEventMouseButton
## and mouse look ([method SkaterCamera.look_mouse], what mouse motion calls) only. The
## skater is only placed at a start spot, as a spawn does.
##
## Scenarios ([member scenario]):
## [br]- [code]hook_rail[/code]: on the ground [member stand_off] m to the side of the rail at
##   [member rail_offset] m along it, the view turned with mouse look until the crosshair is
##   on the rail's tube, then the left mouse (grapple_left) held. The hook should stick on
##   the rail and pull the board up onto it, grinding.
## [br]- [code]hook_rail_air[/code]: the same, Space tapped first so the hook is fired in the
##   air.
## [br]- [code]throw_off[/code]: placed [constant DROP] m over the rail at
##   [member rail_offset] (a spawn in the air), it falls and catches the grind by itself;
##   then A/D lean the way the balance bar already tips (see [member lean]) until the rider
##   is thrown off. Read-out: how deep the body went into the rail's tube after that.
##
## Read-outs: [member aimed] (the crosshair reached the rail), [member hook_stuck],
## [member rail_grind] (a grind started on this very rail after the press, by itself),
## [member pull_seconds] (press to grind), [member grind_speed] (speed on the rail),
## [member thrown] (thrown off the rail), [member max_sink] (deepest overlap, m, of the
## body's capsule with the rail's tube after leaving it, not counting frames grinding it again;
## 0 = never inside it),
## [member rail_note] (level 2's grapple lesson tells about hooking rails).

const RAIL_PATH := ^"Art/Objects/Grind Rail 2/GrindRail"
const DROP := 5.0
const THROW_SPACING := 30.0
const STEER_BACK_TIME := 0.6
## The body's capsule (skater.tscn): radius, and its sphere centres over the origin.
const BODY_RADIUS := 0.5
const BODY_LOW := 0.5
const BODY_HIGH := 2.2
const AIM_DONE_DEG := 0.25
const MAX_LOOK_STEP := 60.0

var rail_offset: float = 50.0
var stand_off: float = 55.0
## Lean into the bar: "away" (the way it tips) throws the rider off that side.
var lean: String = "away"
## Lie-catchers: one GrappleAbility property set first, and the rail made passable.
var grapple_setting: String = ""
var grapple_value: Variant = 0.0
var rail_solid: bool = true
## After a throw, steer back toward the rail (A/D held [constant STEER_BACK_TIME] s).
var steer_back: bool = false

var aimed: bool = false
var hook_stuck: bool = false
var rail_grind: bool = false
var pull_seconds: float = -1.0
var grind_speed: float = 0.0
var thrown: bool = false
var max_sink: float = 0.0
var rail_note: bool = false
## A hook was still stuck 0.2 s into the grind it made.
var hook_left_on: bool = true

var _rail: GrindRail = null


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "RailHook")
	super._ready()
	if skater != null:
		skater.grapple_ability.hook_attached.connect(func(_side: int, point: Vector3) -> void:
			_log("HOOK at %s rail_gap=%.2f" % [_v(point), _rail_gap(point)]))


func _run() -> void:
	_read_note()
	var box := _dialogue_box()
	if box != null:
		await _read_through(box)
	await _wait_for_controls()
	_rail = level.get_node_or_null(RAIL_PATH) as GrindRail
	if _rail == null:
		_log("ERROR no rail at %s" % RAIL_PATH)
		_finish(PackedStringArray(["no rail"]))
		return
	if grapple_setting != "":
		skater.grapple_ability.set(grapple_setting, grapple_value)
	if "solid" in _rail:
		_rail.set("solid", rail_solid)
	match scenario:
		"hook_rail", "hook_rail_air":
			await _hook_rail(scenario == "hook_rail_air")
		"throw_off":
			await _throw_off()
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	_release_all()
	var fmt := "RAIL aimed=%s stuck=%s grind=%s pull=%.2f speed=%.1f thrown=%s sink=%.3f" \
			+ " note=%s hook_left_on=%s"
	_log(fmt % [
		aimed, hook_stuck, rail_grind, pull_seconds, grind_speed, thrown, max_sink, rail_note,
		hook_left_on])
	_finish(PackedStringArray())


func _hook_rail(jump_first: bool) -> void:
	var on_rail := _rail.position_at(rail_offset)
	var side := _rail.tangent_at(rail_offset).cross(Vector3.UP)
	side.y = 0.0
	side = side.normalized()
	var start := on_rail + side * stand_off
	start.y = _floor_y(start)
	var facing := -side
	_place(start, facing)
	await _wait(0.5)
	var target := on_rail + Vector3.DOWN * _rail.rail_thickness * 0.5
	var end := _time + 4.0
	while _time < end and not _aimed_at(target):
		_look_toward(target)
		await get_tree().physics_frame
	await _wait(0.1)
	var grapple := skater.grapple_ability
	aimed = grapple.target_hookable and _rail.distance_to(grapple.aim_point) \
			<= _rail.rail_thickness + 0.3
	_log("AIM camera_ok=%s hookable=%s aim_point=%s rail_gap=%.2f" % [_aimed_at(target),
		grapple.target_hookable, _v(grapple.aim_point), _rail.distance_to(grapple.aim_point)])
	if jump_first:
		# A spring jump (Space held a moment), the view kept on the rail on the way up.
		_key(KEY_JUMP, true)
		await _wait(0.3)
		_key(KEY_JUMP, false)
		var up_until := _time + 0.3
		while _time < up_until:
			_look_toward(target)
			await get_tree().physics_frame
		_log("AIR airborne=%s y=%.2f" % [skater.is_airborne(), skater.global_position.y])
	var pressed_at := _time
	_mouse_button(MOUSE_BUTTON_LEFT, true)
	var limit := _time + 6.0
	while _time < limit:
		hook_stuck = hook_stuck or grapple.is_active()
		var grind := skater.grind_ability
		if grind.grinding and grind.rail == _rail:
			rail_grind = true
			pull_seconds = _time - pressed_at
			break
		await get_tree().physics_frame
	await _wait(0.2)
	hook_left_on = grapple.is_active()
	await _wait(0.2)
	if rail_grind and skater.grind_ability.grinding:
		grind_speed = skater.velocity.length()
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	await _wait(0.5)


## Throws off at [member rail_offset] and at every [constant THROW_SPACING] m after it.
func _throw_off() -> void:
	var at := rail_offset
	while at < _rail.length() - 10.0:
		await _throw_off_at(at)
		at += THROW_SPACING


func _throw_off_at(offset: float) -> void:
	var on_rail := _rail.position_at(offset)
	_place(on_rail + Vector3.UP * DROP, _level_dir(_rail.tangent_at(offset)))
	var grind := skater.grind_ability
	if not await _until(func() -> bool: return grind.grinding, 3.0):
		_log("THROW never caught the rail")
		return
	var end := _time + 10.0
	while _time < end and grind.grinding:
		var tips := grind.balance >= 0.0
		if lean != "away":
			tips = not tips
		_key(KEY_D, tips)
		_key(KEY_A, not tips)
		await get_tree().physics_frame
	_key(KEY_A, false)
	_key(KEY_D, false)
	thrown = thrown or grind.last_end_thrown
	var watch := _time + 1.5
	var sunk := 0.0
	var back_key := KEY_NONE
	if steer_back:
		# The rail to the rider's left or right, seen along its heading.
		var to_rail := _rail.position_at(_rail.closest_offset(skater.global_position)) \
				- skater.global_position
		var right := skater.heading.cross(Vector3.UP)
		back_key = KEY_D if to_rail.dot(right) > 0.0 else KEY_A
		_key(back_key, true)
	while _time < watch:
		# Riding it again (landed back on the tube) is the grind's own seat, not a fall
		# through.
		var now_sink := 0.0 if skater.grind_ability.grinding else _sink()
		if now_sink > 0.03:
			var hit := skater.get_last_slide_collision()
			_log("SINK %.3f pos=%s v=%s floor=%s wall=%s hit=%s grind=%s" % [now_sink,
				_v(skater.global_position), _v(skater.velocity), skater.is_on_floor(),
				skater.is_on_wall(), (hit.get_collider() as Node).name
					if hit != null and hit.get_collider() is Node else "-",
				skater.grind_ability.grinding])
		sunk = maxf(sunk, now_sink)
		if back_key != KEY_NONE and _time > watch - 1.5 + STEER_BACK_TIME:
			_key(back_key, false)
		await get_tree().physics_frame
	_key(KEY_A, false)
	_key(KEY_D, false)
	max_sink = maxf(max_sink, sunk)
	_log("THROW at=%.0f thrown=%s sink=%.3f" % [offset, grind.last_end_thrown, sunk])


## How deep (m) the body's capsule is inside the rail's tube now (0: apart).
func _sink() -> float:
	var low := skater.global_position + Vector3.UP * BODY_LOW
	var high := skater.global_position + Vector3.UP * BODY_HIGH
	var near := _rail.closest_offset(skater.global_position + Vector3.UP * 1.3)
	var tube := _rail.rail_thickness * 0.5
	var best := INF
	var o := near - 3.0
	while o <= near + 3.0:
		var centre := _rail.position_at(o) + Vector3.DOWN * tube
		var point := Geometry3D.get_closest_point_to_segment(centre, low, high)
		best = minf(best, point.distance_to(centre))
		o += 0.05
	return maxf(BODY_RADIUS + tube - best, 0.0)


func _rail_gap(point: Vector3) -> float:
	var rail := level.get_node_or_null(RAIL_PATH) as GrindRail
	return rail.distance_to(point) if rail != null else INF


func _aimed_at(target: Vector3) -> bool:
	var camera := skater.get_viewport().get_camera_3d()
	var want := (target - camera.global_position).normalized()
	return rad_to_deg((-camera.global_basis.z).angle_to(want)) <= AIM_DONE_DEG


## One mouse-look step turning the view toward [param target].
func _look_toward(target: Vector3) -> void:
	var camera := skater.get_viewport().get_camera_3d()
	var want := (target - camera.global_position).normalized()
	var now := -camera.global_basis.z
	var yaw_error := wrapf(atan2(-want.x, -want.z) - atan2(-now.x, -now.z), -PI, PI)
	var pitch_error := asin(clampf(want.y, -1.0, 1.0)) - asin(clampf(now.y, -1.0, 1.0))
	var scale := skater.camera_rig.mouse_sensitivity * skater.camera_rig.sensitivity_scale
	var step := Vector2(-yaw_error, -pitch_error) / maxf(scale, 0.00001) * 0.5
	step = step.limit_length(MAX_LOOK_STEP)
	skater.camera_rig.look_mouse(step)


func _floor_y(at: Vector3) -> float:
	var from := Vector3(at.x, at.y, at.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 300.0,
			PhysicsLayers.WORLD_MASK, [skater.get_rid()])
	var hit := skater.get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else 2.0


func _read_note() -> void:
	var lines: DialogueSequence = load("res://data/dialogue/level_2.tres") as DialogueSequence
	if lines == null:
		return
	for line: DialogueLine in lines.lines:
		if line.course_step == CourseProgress.NOTE and "rail" in line.text.to_lower():
			rail_note = true


static func _level_dir(v: Vector3) -> Vector3:
	var flat := Vector3(v.x, 0.0, v.z)
	return flat.normalized() if not flat.is_zero_approx() else Vector3.FORWARD
