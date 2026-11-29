class_name PortalPull
extends SkaterAbility
## The gentle magnet of open portals (after Portal 2's "funneling"): a rider heading into a
## cone in front of either open face of an open, enterable portal has their sideways (and, in
## the air, up/down) drift nudged so they pass through the opening instead of just beside
## it. Forward speed is left alone, steering hard away (A/D away from the opening) lets go,
## and a rider already set to pass well inside the opening is not touched at all.
##
## Works out, for each portal [member portals_source] lists, when the rider will reach the
## opening's plane at their speed towards it, and where (with gravity, in the air). When
## that point is outside [constant INNER_SHARE] of the opening, the rider's velocity across
## the opening is eased towards the one that arrives at the nearest point inside it, at most
## [constant MAX_ACCEL] m/s². The cone reaches [constant REACH_SECONDS] of travel (at least
## [constant MIN_REACH] m) out and widens from [constant NEAR_WIDTH] opening radii at the
## opening to [constant FAR_WIDTH] at its far end; a rider is in it when the point where they
## would cross the plane is within that width. Added to the skater by
## [LevelController]; [member strength] 0 switches it off.

## Emitted when the magnet starts pulling towards [param portal].
signal pull_started(portal: Portal)
## Emitted when it stops pulling.
signal pull_ended

## Seconds of travel the cone reaches out...
const REACH_SECONDS := 1.2
## ...but at least this far (metres).
const MIN_REACH := 8.0
## Cone half-width, in opening radii, at the opening and at its far end.
const NEAR_WIDTH := 1.5
const FAR_WIDTH := 3.0
## A rider set to pass within this share of the opening's radius is left alone.
const INNER_SHARE := 0.5
## Slowest speed towards the opening (m/s) that counts as heading into it.
const MIN_APPROACH_SPEED := 1.0
## How fast the velocity across the opening closes on the wanted one (per second)...
const GAIN := 6.0
## ...and the most it may change per second (m/s²).
const MAX_ACCEL := 40.0
## A steer input this strong away from the opening lets go.
const STEER_AWAY := 0.5

## Returns the portals that may pull (Array of Portal); set by the level.
var portals_source: Callable = Callable()
## 1 = as designed, 0 = off.
var strength: float = 1.0
## The portal pulling this frame, or null.
var pulling: Portal = null


func physics_tick(skater: CharacterBody3D, delta: float) -> void:
	var best: Portal = null
	var best_change := Vector3.ZERO
	if strength > 0.0 and portals_source.is_valid():
		var best_time := INF
		for candidate: Variant in portals_source.call():
			var portal := candidate as Portal
			if portal == null:
				continue
			var plan := _plan(portal, skater)
			if plan.is_empty() or float(plan["time"]) >= best_time:
				continue
			best_time = float(plan["time"])
			best = portal
			best_change = plan["change"] as Vector3
	if best != null and _steering_away(skater, best):
		best = null
	if best != null:
		var step := best_change * minf(GAIN * delta, 1.0) * strength
		step = step.limit_length(MAX_ACCEL * delta)
		skater.velocity += step
	_set_pulling(best)


## What it would take for [param skater] to pass inside [param portal]: empty when the
## portal is not pulling them, else "time" (s to the plane) and "change" (the full velocity
## change, global, that would make them arrive inside).
func _plan(portal: Portal, skater: CharacterBody3D) -> Dictionary:
	if not portal.is_open or not portal.visible:
		return {}
	var opening := PortalPlacement.opening(portal.global_transform)
	var inverse := opening.affine_inverse()
	var here := inverse * skater.global_position
	var motion := inverse.basis * skater.velocity
	var side := signf(here.z)
	if side == 0.0 or (portal.open_side() != 0.0 and side != portal.open_side()):
		return {}
	var towards := -motion.z * side
	if towards < MIN_APPROACH_SPEED:
		return {}
	var distance := absf(here.z)
	var time := distance / towards
	var reach := maxf(MIN_REACH, towards * REACH_SECONDS)
	if distance > reach:
		return {}
	var radius := portal.opening_radius
	var width := radius * lerpf(NEAR_WIDTH, FAR_WIDTH, distance / reach)
	var airborne := not skater.is_on_floor()
	var gravity := inverse.basis * _gravity_of(skater) if airborne else Vector3.ZERO
	# Where they would cross the plane as things are.
	var arrive := Vector2(here.x + motion.x * time + 0.5 * gravity.x * time * time,
		here.y + motion.y * time + 0.5 * gravity.y * time * time)
	if not airborne:
		# On the floor only the sideways drift can change; judge by that alone.
		arrive.y = 0.0
	# Judged by where they would cross: a falling arc high above is still on its way in.
	if arrive.length() > width:
		return {}
	var inner := radius * INNER_SHARE
	if arrive.length() <= inner:
		return {}
	var target := arrive.normalized() * inner
	var fix := (target - arrive) / time
	var change := opening.basis * Vector3(fix.x, fix.y, 0.0)
	return {"time": time, "change": change}


func _gravity_of(skater: CharacterBody3D) -> Vector3:
	if skater.has_method("body_gravity"):
		return skater.call("body_gravity") as Vector3
	return skater.get_gravity()


func _steering_away(skater: CharacterBody3D, portal: Portal) -> bool:
	if not input_enabled:
		return false
	var steer := Input.get_axis("move_left", "move_right")
	if absf(steer) < STEER_AWAY:
		return false
	var heading := skater.velocity
	heading.y = 0.0
	if heading.length_squared() < 0.0001:
		return false
	var right := heading.normalized().cross(Vector3.UP)
	var centre := PortalPlacement.opening(portal.global_transform).origin
	var offset := skater.global_position - centre
	return steer * right.dot(offset) > 0.0


func _set_pulling(portal: Portal) -> void:
	if portal == pulling:
		return
	if pulling != null:
		pulling.set_pull(false)
	pulling = portal
	if portal != null:
		portal.set_pull(true)
		pull_started.emit(portal)
	else:
		pull_ended.emit()


func is_active() -> bool:
	return pulling != null
