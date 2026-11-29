extends "res://scripts/dev/ride_check_bot.gd"
## Dev-only real-play check of both grapple hooks fired on the same frame, on level 3, through
## real InputEventMouseButton (left + right mouse together, middle mouse rocket boost) and
## mouse look ([method SkaterCamera.look_mouse], what mouse motion calls) only. The skater is
## only placed at a start spot, as a spawn does.
##
## The run: placed at [member start] heading [member facing], boosted to [member want_speed]
## m/s, the view turned onto [member target] (aimed on the way), then both hook buttons pressed
## on one frame and held [member hold] s.
##
## Read-outs: [member speed_before] (speed on the press frame), [member both_stuck] (both
## hooks stuck at once at some point), [member min_ratio] (lowest speed over the hooked time
## over speed_before), [member stall_frames] (frames under 30% of speed_before while hooked),
## [member speed_after] (speed 0.1 s after letting go).

## Near runs press only with at least this much air under the rider (m), so the swing has
## room before any landing lets the hooks go.
const MIN_CLEARANCE := 8.0

## Hook point distance (m) the bot looks for while rolling, near (both swing) by default.
var near_min: float = 10.0
var near_max: float = 24.0
## Start somewhere other than the level's spawn: on the floor under (spot_x, spot_z),
## heading +z (a spawn's placing).
var start_floor: bool = false
var spot_x: float = 0.0
var spot_z: float = -60.0
var want_speed: float = 25.0
var hold: float = 1.0
var press_gap: float = 0.0
## Lie-catchers: one GrappleAbility property set first.
var grapple_setting: String = ""
var grapple_value: Variant = 0.0

var speed_before: float = 0.0
var both_stuck: bool = false
var any_stuck: bool = false
var min_ratio: float = INF
var stall_frames: int = 0
var speed_after: float = 0.0
## Metres between the two anchors when both first stuck (-1: never both).
var anchor_gap: float = -1.0
## Double hook impact (2026-11-29): double_hooked / slingshot signals seen, the speed the
## kick left (-1: none), the camera shake the RideFx added for it, and whether the combo
## read-out named "Double Hook" / "Slingshot".
var double_kicks: int = 0
var slingshots: int = 0
var kick_speed: float = -1.0
var impact_shake: float = 0.0
var named_double: bool = false
var named_slingshot: bool = false
## Single-hook runs: only the left button is pressed.
var single: bool = false
## release_timed signals seen, and how many were perfect; whether "Perfect Release" was named.
var timed_releases: int = 0
var perfect_releases: int = 0
var named_perfect: bool = false
## Pending combo points gained over the hooked hold (air and swing points, moves).
var pending_gain: float = -1.0


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "DoubleHook")
	super._ready()


func _run() -> void:
	var box := _dialogue_box()
	if box != null:
		await _read_through(box)
	await _wait_for_controls()
	if grapple_setting != "":
		skater.grapple_ability.set(grapple_setting, grapple_value)
	if start_floor:
		var top := Vector3(spot_x, 300.0, spot_z)
		var query := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 400.0,
				PhysicsLayers.WORLD_MASK, [skater.get_rid()])
		var hit := skater.get_world_3d().direct_space_state.intersect_ray(query)
		var at := (hit["position"] as Vector3) if not hit.is_empty() else Vector3(spot_x, 2.0,
				spot_z)
		_place(at, Vector3(0.0, 0.0, 1.0))
	await _wait(0.4)
	_boost_button(true)
	var end := _time + 6.0
	while _time < end and skater.speed < want_speed:
		await get_tree().physics_frame
	_boost_button(false)
	await _wait(0.2)
	var grapple := skater.grapple_ability
	var target := _find_target()
	_log("DOUBLE target=%s" % _v(target))
	# Aim while falling, re-finding the point now and then, and press only once the aim is on
	# a point near_min..near_max m off while dropping and off any rail or edge (a near falling
	# hook swings, never zips: the two-rope pair the repro needs). 2026-11-29: level 3's art
	# now edge-grinds the drop off the spawn deck, so a fixed 0.5 s aim pressed mid-grind at
	# 30 m and zipped.
	# start_floor (far-*) runs keep the plain 0.5 s aim.
	var aim_end := _time + (0.5 if start_floor else 4.0)
	var aim_frames := 0
	while _time < aim_end:
		if start_floor:
			if target != Vector3.INF:
				_look_toward(target)
			await get_tree().physics_frame
			continue
		var falling := skater.velocity.y < -grapple.fall_zip_speed \
				and not skater.grind_ability.is_active() and _clearance() > MIN_CLEARANCE
		if falling and grapple.target_hookable and aim_frames >= 6 \
				and grapple.target_distance >= near_min and grapple.target_distance <= near_max:
			break
		if aim_frames % 10 == 0 or target == Vector3.INF:
			var found := _find_target()
			if found != Vector3.INF:
				target = found
		if target != Vector3.INF:
			_look_toward(target)
		aim_frames += 1
		await get_tree().physics_frame
	speed_before = skater.velocity.length()
	_log("DOUBLE press speed=%.1f pos=%s hookable=%s aim=%s dist=%.1f" % [speed_before,
		_v(skater.global_position), grapple.target_hookable, _v(grapple.aim_point),
		grapple.target_distance])
	grapple.double_hooked.connect(func(speed: float) -> void:
		double_kicks += 1
		kick_speed = speed)
	grapple.slingshot_launched.connect(func(_speed: float) -> void: slingshots += 1)
	grapple.release_timed.connect(func(perfect: bool) -> void:
		timed_releases += 1
		if perfect:
			perfect_releases += 1)
	var keeper := (level as LevelController).score_keeper if level is LevelController else null
	if keeper != null:
		keeper.trick_scored.connect(func(move: String) -> void:
			named_double = named_double or move == ScoreKeeper.MOVE_DOUBLE_HOOK
			named_slingshot = named_slingshot or move == ScoreKeeper.MOVE_SLINGSHOT
			named_perfect = named_perfect or move == ScoreKeeper.MOVE_PERFECT_RELEASE)
	var pending_start: float = keeper.combo.pending_points if keeper != null else 0.0
	_mouse_button(MOUSE_BUTTON_LEFT, true)
	if press_gap > 0.0:
		await _wait(press_gap)
	if not single:
		_mouse_button(MOUSE_BUTTON_RIGHT, true)
	var hooked_end := _time + hold
	var frame := 0
	while _time < hooked_end:
		await get_tree().physics_frame
		frame += 1
		var left := grapple.rope(GrappleAbility.Side.LEFT).attached
		var right := grapple.rope(GrappleAbility.Side.RIGHT).attached
		if left and right and anchor_gap < 0.0:
			anchor_gap = grapple.rope(GrappleAbility.Side.LEFT).anchor.distance_to(
					grapple.rope(GrappleAbility.Side.RIGHT).anchor)
			_log("DOUBLE anchors gap=%.2f" % anchor_gap)
		both_stuck = both_stuck or (left and right)
		if left or right:
			any_stuck = true
			var ratio := skater.velocity.length() / maxf(speed_before, 0.01)
			min_ratio = minf(min_ratio, ratio)
			if ratio < 0.3:
				stall_frames += 1
		if frame % 3 == 0:
			var hit := skater.get_last_slide_collision()
			_log("DOUBLE t=%.2f L=%s R=%s v=%s spd=%.1f pos=%s hit=%s" % [frame / 60.0, left,
				right, _v(skater.velocity), skater.velocity.length(), _v(skater.global_position),
				(hit.get_collider() as Node).name if hit != null and hit.get_collider() is Node
					else "-"])
	if keeper != null:
		pending_gain = keeper.combo.pending_points - pending_start
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	if not single:
		_mouse_button(MOUSE_BUTTON_RIGHT, false)
	await _wait(0.1)
	speed_after = skater.velocity.length()
	var fx := skater.find_child("RideFx", true, false)
	if fx != null:
		impact_shake = float(fx.get("last_grapple_impact"))
	if not any_stuck:
		min_ratio = -1.0
	_release_all()
	_log("DOUBLE before=%.1f both=%s min_ratio=%.2f stall=%d after=%.1f" % [speed_before,
		both_stuck, min_ratio, stall_frames, speed_after])
	_log("RELEASE timed=%d perfect=%d named=%s pending_gain=%.0f" % [timed_releases,
		perfect_releases, named_perfect, pending_gain])
	_log("IMPACT kicks=%d kick_speed=%.1f slingshots=%d shake=%.2f named=%s/%s" % [
		double_kicks, kick_speed, slingshots, impact_shake, named_double, named_slingshot])
	_finish(PackedStringArray())


## Metres of air straight under the rider (INF over nothing).
func _clearance() -> float:
	var from := skater.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 200.0,
			PhysicsLayers.WORLD_MASK, [skater.get_rid()])
	var hit := skater.get_world_3d().direct_space_state.intersect_ray(query)
	return INF if hit.is_empty() else from.y - (hit["position"] as Vector3).y


func _look_toward(point: Vector3) -> void:
	var camera := skater.get_viewport().get_camera_3d()
	var want := (point - camera.global_position).normalized()
	var now := -camera.global_basis.z
	var yaw_error := wrapf(atan2(-want.x, -want.z) - atan2(-now.x, -now.z), -PI, PI)
	var pitch_error := asin(clampf(want.y, -1.0, 1.0)) - asin(clampf(now.y, -1.0, 1.0))
	var scale := skater.camera_rig.mouse_sensitivity * skater.camera_rig.sensitivity_scale
	var step := Vector2(-yaw_error, -pitch_error) / maxf(scale, 0.00001) * 0.5
	skater.camera_rig.look_mouse(step.limit_length(60.0))


## A solid point [member near_min]..[member near_max] m from the hand, above it and ahead
## (rays fanned up and to the sides of the travel), or [code]Vector3.INF[/code].
func _find_target() -> Vector3:
	var hand := skater.global_position + Vector3.UP * skater.grapple_ability.fire_height
	var travel := Vector3(skater.velocity.x, 0.0, skater.velocity.z).normalized()
	var space := skater.get_world_3d().direct_space_state
	for pitch_deg: float in [20.0, 30.0, 40.0, 50.0, 60.0, 70.0]:
		for yaw_deg: float in [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0]:
			var dir := travel.rotated(Vector3.UP, deg_to_rad(yaw_deg))
			dir = (dir * cos(deg_to_rad(pitch_deg)) + Vector3.UP * sin(deg_to_rad(pitch_deg)))
			var query := PhysicsRayQueryParameters3D.create(hand, hand + dir * near_max,
					PhysicsLayers.WORLD_MASK, [skater.get_rid()])
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				continue
			var point := hit["position"] as Vector3
			if point.distance_to(hand) >= near_min:
				return point
	return Vector3.INF
