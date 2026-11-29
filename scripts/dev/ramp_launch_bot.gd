extends "res://scripts/dev/ride_check_bot.gd"
## Dev-only real-play checks for riding off level 3's ramps, through real InputEventMouseButton
## (middle mouse rocket boost) only: no steering. The skater is only placed at a start spot
## facing the ramp, as a spawn does.
##
## [member piece] names the ramp under Art/Objects ("half-pipe 2", "bowl-side-low",
## "Ramp 2"); [member travel_sign] is the way along the piece's own z the run goes up it (+1 or
## -1) and [member run_from_z] where on that axis the run starts (in the piece's frame). The
## boost is held until [member want_speed] m/s and let go [member coast] m short of the
## piece's foot ([member foot_z]).
##
## Read-outs: [member reached] (the board got onto the ramp), [member speed_at_foot],
## [member took_off] (in the air from the ramp's top: high on it or past it),
## [member peak_over_top] (most the feet got above the piece's top), [member air_time]
## (seconds of that flight), [member rolled_back] (rolled back down it instead).

var piece: String = "half-pipe 2"
var travel_sign: float = 1.0
var run_from_z: float = -30.0
var foot_z: float = -4.0
var want_speed: float = 20.0
var coast: float = 6.0
var trace: bool = false
## Lie-catchers: one Skater property set first.
var skater_setting: String = ""
var skater_value: Variant = 0.0

var reached: bool = false
var speed_at_foot: float = 0.0
var took_off: bool = false
var peak_over_top: float = -INF
var air_time: float = 0.0
var rolled_back: bool = false
## Fastest upward speed (m/s) in the flight off the top.
var launch_vy: float = 0.0

var _top_y: float = 0.0


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "RampLaunch")
	super._ready()


func _run() -> void:
	var box := _dialogue_box()
	if box != null:
		await _read_through(box)
	await _wait_for_controls()
	var body := level.get_node_or_null(NodePath("Art/Objects/" + piece)) as Node3D
	if body == null:
		_log("ERROR no piece %s" % piece)
		_finish(PackedStringArray(["no piece"]))
		return
	var mesh := body.get_node_or_null("Mesh") as MeshInstance3D
	var box_aabb := body.global_transform * mesh.get_aabb() if mesh != null else AABB()
	_top_y = box_aabb.end.y
	if skater_setting != "":
		skater.set(skater_setting, skater_value)
	var z := body.global_basis.z.normalized()
	var travel := Vector3(z.x, 0.0, z.z).normalized() * travel_sign
	var centre := body.global_position
	var start := centre + z * run_from_z
	var foot := centre + z * foot_z
	start.y = _floor_at(start, box_aabb.position.y + 1.0)
	_place(start, travel)
	_log("RAMP piece=%s top=%.2f start=%s travel=%s" % [piece, _top_y, _v(start), _v(travel)])
	await _wait(0.4)
	_boost_button(true)
	var end := _time + 12.0
	var on_ramp := false
	var airborne_from := -1.0
	var was_forward := false
	while _time < end:
		var to_foot := (foot - skater.global_position).dot(travel)
		if skater.speed >= want_speed or to_foot <= coast:
			_boost_button(false)
		var feet_y := skater.global_position.y
		var rise := feet_y - foot.y
		var along := Vector3(skater.velocity.x, 0.0, skater.velocity.z).dot(travel)
		if not on_ramp and to_foot <= 0.0:
			on_ramp = true
			speed_at_foot = skater.speed
		if on_ramp and rise > 0.5:
			reached = true
		if reached and trace:
			var n := skater.get_floor_normal() if skater.is_on_floor() else Vector3.ZERO
			_log("TRACE y=%.2f v=%s spd=%.1f floor=%s slope=%.0f air=%s wall=%s %s" % [
				feet_y - foot.y,
				_v(skater.velocity), skater.velocity.length(), skater.is_on_floor(),
				rad_to_deg(n.angle_to(Vector3.UP)) if n != Vector3.ZERO else -1.0,
				skater.is_airborne(), skater.is_on_wall(),
				_v(skater.get_wall_normal()) if skater.is_on_wall() else "-"])
		if reached:
			peak_over_top = maxf(peak_over_top, feet_y - _top_y)
			if skater.is_airborne() and feet_y > _top_y - 1.0:
				if airborne_from < 0.0:
					airborne_from = _time
				took_off = true
				launch_vy = maxf(launch_vy, skater.velocity.y)
			elif airborne_from >= 0.0 and skater.is_on_floor():
				air_time = _time - airborne_from
				break
			if along > 1.0:
				was_forward = true
			if was_forward and along < -1.0 and skater.velocity.y < 0.0 and skater.is_on_floor() \
					and not took_off:
				rolled_back = true
				break
		await get_tree().physics_frame
	if airborne_from >= 0.0 and air_time <= 0.0:
		air_time = _time - airborne_from
	_boost_button(false)
	_release_all()
	_log("RAMP reached=%s foot_speed=%.1f took_off=%s peak_over_top=%.2f air=%.2f back=%s vy=%.1f" % [
		reached, speed_at_foot, took_off, peak_over_top, air_time, rolled_back, launch_vy])
	_finish(PackedStringArray())


func _floor_at(at: Vector3, from_y: float) -> float:
	var from := Vector3(at.x, from_y + 3.0, at.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 60.0,
			PhysicsLayers.WORLD_MASK, [skater.get_rid()])
	var hit := skater.get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else from_y
