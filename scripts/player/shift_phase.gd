class_name ShiftPhase
extends SkaterAbility
## C (or W tapped twice quickly): a dash. An instant, short burst where the player is looking,
## phasing out of the world.
##
## On press the skater bursts [member dash_distance] m in [member dash_duration] s along the
## camera's view (the crosshair), pitched at most [member pitch_limit_deg] (the camera's own
## limit stops first), with no gravity while it lasts. On the ground a dash never dives into
## the floor: looking down it stays level, looking up it launches off. It then comes out of the
## dash along that direction at its old speed plus [member exit_boost] (at least
## [member min_exit_speed]), so a dash is also a speed boost: level for a flat or downward
## dash on the ground, still climbing (at most [member max_exit_rise] m/s up) after an upward
## one, still diving after a downward one in the air (never slower than the fall it cut).
## The camera's field of view kicks out by [member fov_kick] for the burst. The skater stops
## colliding with the [code]phaseable[/code] physics layer (3) for [member phase_duration].
## The rig turns translucent while phased. If the phase runs out while the body is still inside a
## phaseable object, it stays phased until it is clear, so it never gets stuck in a wall.
## Bodies on the [code]world[/code] layer stay solid throughout. On a grapple rope the dash
## never takes over: it adds [member rope_boost] m/s to the swing along the view
## ([method GrappleAbility.add_swing_speed]) and the rope keeps holding. On a grind rail
## ([method GrindAbility.rail_dash]) looking along the rail, the board surges along it, the
## grind keeps the boost and more, and the balance steadies; looking off it, the rider leaves
## the rail and dashes there.
## A [DashGhosts] child named [code]DashGhosts[/code] (when there is one) leaves chrome
## afterimages along the burst.
## In the air only [member max_air_dashes] dashes start before the skater is back on the
## ground, a grind or a rope (a dash on a rope never counts), so chained dashes can't keep it
## flying.

@export_group("Dash")
## How far (m) the burst carries the skater...
@export var dash_distance: float = 8.5
## ...in this many seconds (it owns the skater's movement meanwhile).
@export var dash_duration: float = 0.16
## Speed (m/s) added on top of the speed the skater had when it dashed.
@export var exit_boost: float = 7.0
## Speed (m/s) the skater comes out of a dash with at the least.
@export var min_exit_speed: float = 15.0
## Steepest (degrees) a dash goes up (or down in the air).
@export var pitch_limit_deg: float = 90.0
## Most upward speed (m/s) an upward dash comes out with, so it floats on a little.
@export var max_exit_rise: float = 9.0
## Speed (m/s) a dash adds to a grapple swing when it fires on a rope.
@export var rope_boost: float = 10.0
## Degrees the camera's field of view widens at the start of a dash, easing back after.
@export var fov_kick: float = 12.0

## Two presses of move forward this close together (s) also dash.
@export var double_tap_seconds: float = 0.28

@export_group("Phase")
## Seconds the skater is out of phase with the phaseable layer.
@export var phase_duration: float = 0.45
## Seconds from one shift to the next being allowed.
@export var cooldown: float = 0.9
## Dashes that may start in one air (refilled on the ground, a grind or a rope).
@export var max_air_dashes: int = 1

## True while the skater passes through phaseable bodies.
var phased: bool = false
## How many times the shift has fired (HUD, stats, tests).
var activation_count: int = 0
## Rolling speed (m/s) the skater had when it last dashed, and seconds since then (a grind
## starting off a dash enters at about that speed, not the burst's: [GrindAbility]).
var speed_before_dash: float = 0.0
var seconds_since_dash: float = INF

var _dash_left: float = 0.0
var _dash_direction: Vector3 = Vector3.FORWARD
var _exit_speed: float = 0.0
## Downward speed (m/s) the skater had when it dashed.
var _fall_before: float = 0.0
var _view_forward: Vector3 = Vector3.FORWARD
var _fov_tween: Tween = null
var _phase_left: float = 0.0
var _cooldown_left: float = 0.0
## Seconds since move forward was last pressed (large when it has not been).
var _since_forward_tap: float = INF
## Dashes started since the skater last stood on the ground, a grind or a rope.
var _air_dashes_used: int = 0
## Whether the skater was in the air (off the ground, not grinding, not hooked) this frame.
var _airborne: bool = false


func physics_tick(body: CharacterBody3D, delta: float) -> void:
	var skater := body as Skater
	if skater == null:
		return
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	seconds_since_dash += delta
	_airborne = not _is_grounded(skater)
	if not _airborne and _dash_left <= 0.0:
		_air_dashes_used = 0
	if input_enabled and (Input.is_action_just_pressed("shift_phase") or _double_tapped(delta)) \
			and can_activate():
		_activate(skater)
	if _dash_left > 0.0:
		_dash_left -= delta
		if _dash_left > 0.0:
			skater.velocity = _dash_direction * (dash_distance / maxf(dash_duration, 0.01))
		else:
			# Out of the burst along it, carrying the boost: still climbing after an upward
			# dash, still diving after a downward one (never slower than the fall it cut).
			var level := Vector3(_dash_direction.x, 0.0, _dash_direction.z)
			var rise := minf(_dash_direction.y * _exit_speed, max_exit_rise)
			if rise < 0.0:
				rise = -maxf(-rise, _fall_before)
				if skater.is_on_floor():
					rise = 0.0
			if level.is_zero_approx():
				level = skater.heading
			skater.velocity = level.normalized() * _exit_speed * maxf(level.length(), 0.35) \
				+ Vector3.UP * rise
			if rise > 0.0:
				skater.bounce(rise)
	if phased:
		_phase_left -= delta
		if _phase_left <= 0.0 and not _overlaps_phaseable(skater):
			_end_phase(skater)


## True on the second of two quick presses of move forward (a third tap starts a new pair).
func _double_tapped(delta: float) -> bool:
	_since_forward_tap += delta
	if not input_enabled or not Input.is_action_just_pressed("move_forward"):
		return false
	# Keys only: a stick pushed forward twice is steering, not a dash (the pad has L1).
	if InputBindings.last_device != InputBindings.Device.KEYBOARD:
		return false
	var second := _since_forward_tap <= double_tap_seconds
	_since_forward_tap = INF if second else 0.0
	return second


func update_aim(view_forward: Vector3, _facing: Vector3) -> void:
	_view_forward = view_forward


func is_controlling_movement() -> bool:
	return _dash_left > 0.0


## Stops the burst where it is (a grind took over); the phase runs on as usual.
func cancel_burst() -> void:
	_dash_left = 0.0


func is_active() -> bool:
	return phased


## True when a press would shift now (enabled, not already phased, cooldown over, and in
## the air an air dash left).
func can_activate() -> bool:
	if _airborne and _air_dashes_used >= max_air_dashes:
		return false
	return enabled and not phased and _cooldown_left <= 0.0


## On the ground, a grind or a rope: where the air dashes refill.
func _is_grounded(skater: Skater) -> bool:
	if skater.is_on_floor():
		return true
	if skater.grind_ability != null and skater.grind_ability.is_active():
		return true
	var grapple := skater.grapple_ability
	return grapple != null and grapple.enabled and grapple.is_active()


## Seconds until the next shift is allowed.
func get_cooldown_left() -> float:
	return _cooldown_left


## How far the shift has recharged: 0 right after one, 1 once the cooldown is over.
func get_charge() -> float:
	return 1.0 - _cooldown_left / cooldown if cooldown > 0.0 else 1.0


func _activate(skater: Skater) -> void:
	phased = true
	activation_count += 1
	speed_before_dash = skater.speed
	seconds_since_dash = 0.0
	_dash_direction = dash_direction(skater)
	_fall_before = maxf(-skater.velocity.y, 0.0)
	var grapple := skater.grapple_ability
	var grind := skater.grind_ability
	var exit := maxf(skater.speed + exit_boost, min_exit_speed)
	if grind != null and grind.grinding and grind.rail_dash(skater, _dash_direction,
			dash_distance / maxf(dash_duration, 0.01), dash_duration, exit):
		# On a rail, looking along it: the burst runs along the rail and the grind keeps the
		# boost (a rail it carries on to, or lands on soon after, keeps it too).
		speed_before_dash = exit
	elif grapple != null and grapple.enabled and grapple.is_active():
		# On a rope: the swing gets the speed, the rope keeps holding (no burst).
		grapple.add_swing_speed(skater, _dash_direction, rope_boost)
	else:
		# Off a rail looking away from it, the grind has ended: the dash goes where it looks.
		if _airborne:
			_air_dashes_used += 1
		_dash_left = dash_duration
		_exit_speed = exit
	_kick_fov(skater)
	_phase_left = phase_duration
	_cooldown_left = cooldown
	skater.set_collision_mask_value(PhysicsLayers.PHASEABLE_LAYER, false)
	skater.set_translucent(true)
	var ghosts := get_node_or_null(^"DashGhosts") as DashGhosts
	if ghosts != null:
		ghosts.burst(skater.rig, dash_duration, skater)
	activated.emit()


## Where a dash starting now goes: the camera's view, pitched at most
## [member pitch_limit_deg]; on the ground never below level.
func dash_direction(skater: Skater) -> Vector3:
	var view := _view_forward
	if view.is_zero_approx():
		view = skater.heading
	var level := Vector3(view.x, 0.0, view.z)
	if level.is_zero_approx():
		level = skater.heading
	level = level.normalized()
	var limit := deg_to_rad(pitch_limit_deg)
	var lowest := 0.0 if skater.is_on_floor() else -limit
	var pitch := clampf(asin(clampf(view.normalized().y, -1.0, 1.0)), lowest, limit)
	return (level * cos(pitch) + Vector3.UP * sin(pitch)).normalized()


func _kick_fov(skater: Skater) -> void:
	var camera := skater.camera
	if camera == null or fov_kick <= 0.0:
		return
	if _fov_tween != null and _fov_tween.is_valid():
		_fov_tween.kill()
		camera.fov = float(camera.get_meta(&"base_fov", camera.fov))
	camera.set_meta(&"base_fov", camera.fov)
	var base := camera.fov
	_fov_tween = create_tween()
	_fov_tween.tween_property(camera, "fov", base + fov_kick, dash_duration * 0.4) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fov_tween.tween_property(camera, "fov", base, 0.35) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _end_phase(skater: Skater) -> void:
	phased = false
	skater.set_collision_mask_value(PhysicsLayers.PHASEABLE_LAYER, true)
	skater.set_translucent(false)
	deactivated.emit()


## Whether the skater's collision shape currently overlaps anything on the phaseable layer.
func _overlaps_phaseable(skater: Skater) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = skater.body_shape.shape
	query.transform = skater.body_shape.global_transform
	query.collision_mask = PhysicsLayers.PHASEABLE_MASK
	query.exclude = [skater.get_rid()]
	var hits := skater.get_world_3d().direct_space_state.intersect_shape(query, 1)
	return not hits.is_empty()
