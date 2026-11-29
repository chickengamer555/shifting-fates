class_name GrappleRope
extends RefCounted
## Rules for one grapple hook's line, with no nodes so it can be tested on its own.
##
## A hook attaches with the line just reaching the body ([method attach]; never shorter than
## [member min_length]). The line never grows. It only gets shorter when its owner says so,
## through [method shorten_toward] (the [GrappleAbility]'s ground-safe rule).
##
## The line is a rope, not a rod: [method sling_velocity] is a one-sided hard constraint. A
## body inside the length moves freely (slack); one that would end the step past it keeps
## only what the rope allows: it ends the step on the rope's sphere, with its speed set by
## energy. While the rope stays taut from one step to the next the swing neither bleeds nor
## invents speed (only gravity's work over the step changes it); a rope snapping taut after
## hanging slack keeps the tangential part of the incoming velocity and adds nothing; a
## rope being shortened pulls the body in, adding the radial speed that takes on top of the
## swing. [method pump] lets the rider pump a taut swing along its tangent.
## [br]The rope learns where the body is from [method sling_velocity]; [member slack] and
## [method pump] use that last point, so the owner calls sling_velocity before pump.

## Below this tangential speed (m/s) a step has no swing direction to keep.
const SIDEWAYS_EPSILON := 0.0001
## A step may end this far (m) past the length and still count as within it.
const TAUT_TOLERANCE := 0.001
## The rope never pulls the body in faster than this (m/s) in one step: a body held off the
## rope's length (by a floor, say) is caught up gradually, never yanked through it, so the
## pull can't build on itself frame after frame.
const MAX_CATCH := 60.0
## Fixed-point passes that make a step's end speed match the energy it ends with.
const ENERGY_PASSES := 4

## The line is never shorter than this (m).
var min_length: float = 1.5
## Pump tuning (see [method pump]): speed added per second along the tangent with the input
## fully along it, and speed taken off per second with the input fully against it.
var pump_accel: float = 8.0
var pump_brake: float = 1.0
## The rope counts as slack when the body is this far (m) inside the length.
var slack_margin: float = 0.05

## World point the hook is stuck to.
var anchor: Vector3 = Vector3.ZERO
## Current line length (m).
var length: float = 0.0
## True while the hook is stuck to something.
var attached: bool = false
## True when the last [method sling_velocity] changed the velocity it was given (the rope
## held the body, or a stopped shortening stopped it coming in); false while slack.
var acted: bool = false
## How far (m) inside its length the body was at the last [method sling_velocity] (negative:
## past it). 0 while not attached.
var slack: float:
	get:
		return length - anchor.distance_to(_point) if attached else 0.0

var _point: Vector3 = Vector3.ZERO
var _was_taut: bool = false
var _stepped_length: float = 0.0
## Inward speed (m/s) the rope's shortening has added to the body's own (never more than
## the body is still coming in at). Taken back off when the shortening stops.
var _pulled: float = 0.0


## Sticks the hook at [param anchor_point] with the line just reaching [param from_position].
func attach(anchor_point: Vector3, from_position: Vector3) -> void:
	anchor = anchor_point
	length = maxf(anchor_point.distance_to(from_position), min_length)
	_stepped_length = length
	_point = from_position
	attached = true
	_was_taut = true
	_pulled = 0.0


## Sets the line to [param value] m (never under [member min_length]) from outside, e.g.
## a hook carried through a portal; it does not count as shortening.
func set_length(value: float) -> void:
	length = maxf(value, min_length)
	_stepped_length = length
	_pulled = 0.0


## Lets go of the anchor (the caller chose to release).
func release() -> void:
	attached = false


## Shortens the line toward [param target] at [param rate] m/s for [param delta] seconds,
## never below [param target] or [member min_length]. Never lengthens it.
func shorten_toward(target: float, rate: float, delta: float) -> void:
	if not attached:
		return
	var floor_length := maxf(target, min_length)
	if length <= floor_length:
		return
	length = maxf(length - maxf(rate, 0.0) * delta, floor_length)


## The inward speed (m/s) the rope's shortening has added beyond [param most], taken off the
## rope's own account (the caller takes it off the body's velocity): a reel that slows down
## slows the body it pulls with it.
func trim_pull(most: float) -> float:
	var excess := maxf(_pulled - maxf(most, 0.0), 0.0)
	_pulled -= excess
	return excess


## Keeps the inward speed the last shortening added: it is not taken back when the
## shortening stops (the floor skim turns a fall into swing speed for good).
func keep_pull() -> void:
	_pulled = 0.0


## Distance (m) from [param point] to the anchor.
func distance_from(point: Vector3) -> float:
	return anchor.distance_to(point)


## Remembers [param point] as where the body is (for [member slack] and [method pump]) when
## the owner moves it some other way than [method sling_velocity].
func note_point(point: Vector3) -> void:
	_point = point


## True when the body at the last point given is within [member slack_margin] of the end.
func is_taut() -> bool:
	return attached and slack < slack_margin


## The velocity for one step of a body at [param point] moving at [param velocity],
## [b]before[/b] the host adds [param gravity] for [param delta] seconds (the host adds it
## and moves after the ability ticks). A body that would end the step inside the length is
## left alone. One that would end past it is put on the rope's sphere at the end of the step,
## with the speed energy gives it: kept from the last step while taut (plus gravity's work
## over the step), only its tangential part on a snap, and the rope's own pull added while
## it is being shortened. With no sideways motion to keep, the body is simply caught.
func sling_velocity(point: Vector3, velocity: Vector3, gravity: Vector3, delta: float
		) -> Vector3:
	_point = point
	acted = false
	var shortening := length < _stepped_length - 0.000001
	_stepped_length = length
	if not attached or delta <= 0.0:
		return velocity
	var offset := point - anchor
	var distance := offset.length()
	if distance < 0.000001:
		return velocity
	var outward := offset / distance
	var given := velocity
	# Inward speed the body brings of its own (the rope's added share aside).
	var inward_now := maxf(-velocity.dot(outward), 0.0)
	if not shortening and _pulled > 0.0:
		# The rope stopped shortening: the speed it added comes off, as on a winch. The
		# body's own inward speed (a dive at the anchor) is never touched.
		velocity += outward * minf(inward_now, _pulled)
		acted = true
		_pulled = 0.0
	elif shortening:
		# Slack while it shortens: what the rope added is at most what is still coming in.
		_pulled = minf(_pulled, inward_now)
	else:
		_pulled = 0.0
	var next := velocity + gravity * delta
	if (point + next * delta).distance_to(anchor) <= length + TAUT_TOLERANCE:
		_was_taut = false
		return velocity
	acted = true
	var was_taut := _was_taut
	_was_taut = true
	var own_inward := maxf(-given.dot(outward) - _pulled, 0.0)
	var sideways := next - outward * next.dot(outward)
	if sideways.length() < SIDEWAYS_EPSILON:
		# Nothing to swing along: caught, ending the step on the rope.
		var caught := (length - distance) / delta
		if shortening:
			_pulled = maxf(-caught - own_inward, 0.0)
		return outward * caught - gravity * delta
	var along := sideways.normalized()
	var radial_now := velocity.dot(outward)
	var tangential_sq := maxf(velocity.length_squared() - radial_now * radial_now, 0.0)
	var end := Vector3.ZERO
	if shortening:
		end = _shortening_step(outward, along, distance, sqrt(tangential_sq), gravity, delta)
		_pulled = maxf(-end.dot(outward) - own_inward, 0.0)
	else:
		# Taut on the last step: the speed carries over (an outward drift of a step's turn
		# is the swing itself). A snap, or motion inward, keeps only the tangential part.
		var kept_sq := tangential_sq
		var turn := velocity.length_squared() * delta / maxf(length, 0.001)
		if was_taut and radial_now > 0.0:
			kept_sq += minf(radial_now, turn) * minf(radial_now, turn)
		end = _fixed_step(outward, along, distance, kept_sq, gravity, delta)
	return end - gravity * delta


## Pumps a taut swing: with k = [param input_dir] . t (t the unit tangent of [param velocity]
## round the anchor, at the last point given), k > 0 adds [member pump_accel] * k * t *
## [param delta]; k < 0 takes [member pump_brake] * |k| * [param delta] off the tangential
## speed, never below zero. A slack rope (or no tangential motion) changes nothing.
func pump(velocity: Vector3, input_dir: Vector3, delta: float) -> Vector3:
	if not is_taut() or input_dir.is_zero_approx():
		return velocity
	var offset := _point - anchor
	if offset.is_zero_approx():
		return velocity
	var outward := offset.normalized()
	var tangential := velocity - outward * velocity.dot(outward)
	var speed := tangential.length()
	if speed < SIDEWAYS_EPSILON:
		return velocity
	var along := tangential / speed
	var k := input_dir.dot(along)
	if k > 0.0:
		return velocity + along * pump_accel * k * delta
	if k < 0.0:
		var lost := minf(pump_brake * -k * delta, speed)
		return velocity - along * lost
	return velocity


## End velocity on a rope of fixed length: |v_end|^2 = [param kept_sq] + 2 g . (v_end delta)
## (energy, the work done by gravity over the step itself), aimed so the step ends on the
## sphere of radius [member length].
func _fixed_step(outward: Vector3, along: Vector3, distance: float, kept_sq: float,
		gravity: Vector3, delta: float) -> Vector3:
	# Seed: the speed along the swing with gravity's work over a step straight along it.
	var g_along := gravity.dot(along)
	var speed := g_along * delta + sqrt(g_along * g_along * delta * delta + maxf(kept_sq, 0.0))
	var end := Vector3.ZERO
	for i: int in ENERGY_PASSES:
		end = _on_sphere(outward, along, distance, speed, delta)
		speed = sqrt(maxf(kept_sq + 2.0 * gravity.dot(end * delta), 0.0))
	return _on_sphere(outward, along, distance, speed, delta)


## End velocity of total speed [param speed] (in the plane of [param outward] and
## [param along]) that ends the step exactly [member length] from the anchor. When that
## speed is too little to get there, the radial part takes it there anyway.
func _on_sphere(outward: Vector3, along: Vector3, distance: float, speed: float,
		delta: float) -> Vector3:
	# (d + a dt)^2 + b^2 dt^2 = L^2 with a^2 + b^2 = speed^2.
	var radial := (length * length - distance * distance - speed * speed * delta * delta) \
			/ (2.0 * distance * delta)
	if radial * radial > speed * speed:
		return outward * maxf((length - distance) / delta, -MAX_CATCH)
	return outward * radial + along * sqrt(speed * speed - radial * radial)


## End velocity while the rope is being shortened: the tangential speed carries on with
## gravity's tangential work, and the radial part is whatever brings the body to the new
## length (the rope's own pull).
func _shortening_step(outward: Vector3, along: Vector3, distance: float, tangential: float,
		gravity: Vector3, delta: float) -> Vector3:
	var g_along := gravity.dot(along)
	var swing := g_along * delta + sqrt(g_along * g_along * delta * delta
			+ tangential * tangential)
	var reach := length * length - swing * swing * delta * delta
	var radial := maxf((sqrt(maxf(reach, 0.0)) - distance) / delta, -MAX_CATCH)
	return outward * radial + along * swing
