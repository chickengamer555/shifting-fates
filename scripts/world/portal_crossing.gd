class_name PortalCrossing
extends RefCounted
## The rules of riding through a portal, after Portal 2 (the body teleports on its centre;
## the view follows on its own): the [b]rider's body[/b] decides, never the trailing camera.
##
## [br]- [method crossed]: the rider's body centre moved from one side of the opening's plane
##   to the other since the last step, through a point within [constant CATCH_SHARE] of the
##   opening's radius (the drawn opening plus a margin, as racing games make gates bigger than
##   they look). Tested on the segment between the two steps, so no speed can skip it; a
##   step longer than [constant MAX_STEP] is a teleport and never counts.
## [br]- While committed, [method pull_arm] shortens the camera's spring arm so the camera,
##   trailing behind, comes through the opening within a fraction of a second even when the
##   rider stops just past it.
## [br]- After arriving out of a portal, [method hold_arm] lets the arm grow back to its own
##   length only as far as keeps the camera on the rider's side of that portal.

## A body moving further than this in one physics step was put somewhere (a spawn, a
## respawn), not ridden: it never counts as passing through.
const MAX_STEP := 5.0
## The rider's body counts as passing through within this share of the opening's radius.
const CATCH_SHARE := 1.4
## Height of the rider's body centre above the skater's origin (its feet), metres.
const BODY_CENTRE := 0.9
## A portal just ridden out of may be ridden into again once the rider is this far from its
## plane (or outside its catch radius).
const REARM_DISTANCE := 2.5
## How fast (m/s) the arm shortens while the camera follows the rider through.
const ARM_PULL_SPEED := 14.0
## Shortest the arm gets (m).
const ARM_MIN := 0.25
## How fast (m/s) the arm grows back after arriving.
const ARM_RETURN_SPEED := 5.0
## The camera's near plane is kept this far (m) on the rider's side of a portal it arrived
## out of.
const ARM_CLEARANCE := 0.15


## The rider's body centre for a skater at [param feet] (global).
static func body_centre(feet: Vector3) -> Vector3:
	return feet + Vector3.UP * BODY_CENTRE


## [param point] (global) in [param portal]'s opening frame (-Z the way through).
static func local(portal: Portal, point: Vector3) -> Vector3:
	return PortalPlacement.opening(portal.global_transform).affine_inverse() * point


## The side (+1 or -1) the rider came from when the body moved from [param before] to
## [param now] (both in the opening frame) through [param portal]'s catch radius; 0 when
## it did not pass through, or came from a closed face ([member Portal.open_face]).
static func crossed(portal: Portal, before: Vector3, now: Vector3) -> float:
	if before.distance_to(now) > MAX_STEP or before.z == now.z:
		return 0.0
	if before.z != 0.0 and now.z != 0.0 and signf(before.z) == signf(now.z):
		return 0.0
	if before.z == 0.0 and now.z == 0.0:
		return 0.0
	# A body that was right on the plane went through the way it moved.
	var side := signf(before.z) if before.z != 0.0 else -signf(now.z)
	# A one-faced portal is only ridden into from its open face.
	if portal.open_side() != 0.0 and side != portal.open_side():
		return 0.0
	var share := before.z / (before.z - now.z)
	var at := before.lerp(now, share)
	if Vector2(at.x, at.y).length() > portal.opening_radius * CATCH_SHARE:
		return 0.0
	return side


## True when a rider at [param now] (opening frame) is clear of [param portal] again.
static func clear_of(portal: Portal, now: Vector3) -> bool:
	return absf(now.z) > REARM_DISTANCE \
		or Vector2(now.x, now.y).length() > portal.opening_radius * CATCH_SHARE * 1.2


## Shortens [param arm] for [param delta] seconds while the camera follows through.
static func pull_arm(arm: SpringArm3D, delta: float) -> void:
	arm.spring_length = maxf(arm.spring_length - ARM_PULL_SPEED * delta, ARM_MIN)


## Grows [param arm] back towards [param own] length for [param delta] seconds, never so far
## that the camera (near plane [param near]) would be behind [param portal]'s plane on the
## far side from the rider at [param rider_side] (+1/-1, opening frame). Returns true once
## the arm is back to its own length.
static func hold_arm(arm: SpringArm3D, own: float, portal: Portal, rider_side: float,
		near: float, delta: float) -> bool:
	var opening := PortalPlacement.opening(portal.global_transform)
	var pivot := opening.affine_inverse() * arm.global_position
	var out := opening.affine_inverse().basis * arm.global_basis.z
	var allowed := own
	# The arm points from the pivot to the camera; it meets the plane at t.
	if pivot.z * rider_side > 0.0 and out.z * rider_side < -0.0001:
		var t := pivot.z / -out.z
		allowed = minf(own, t - ARM_CLEARANCE - near)
	allowed = maxf(allowed, ARM_MIN)
	if arm.spring_length < allowed:
		arm.spring_length = minf(arm.spring_length + ARM_RETURN_SPEED * delta, allowed)
	elif arm.spring_length > allowed:
		arm.spring_length = maxf(arm.spring_length - ARM_PULL_SPEED * delta, allowed)
	return is_equal_approx(arm.spring_length, own)
