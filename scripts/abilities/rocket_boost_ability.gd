class_name RocketBoostAbility
extends SkaterAbility
## Rocket boost: hold middle mouse to blast where the crosshair points, like the dash.
##
## While boosting, the skater's speed along the aim grows by [member acceleration], up to
## [member max_boost_speed]; motion across the aim is kept, but the whole speed never grows
## past [member max_boost_speed] from the push (it bends toward the aim instead). The aim is
## the camera's view ([member view], fed through [method update_aim]), in 3D: up, down,
## sideways. On the ground ([member on_ground]) it never dives into the floor: a view lower than
## [member ground_lift_deg] above level pushes level, and a steeper one also pushes up, so
## looking up lifts the board off. While [member push_along_forward] is set (the Skater sets
## it while A/D steer the board on the ground) it pushes along [member forward] instead, so a
## hard boost-turn stays the player's. With no view it pushes along [member forward]. Upward
## speed never goes past [member max_rise_speed] from the push, so it is a rocket, not a lift.
## Boosting burns [member fuel] (0..1). A boost starts on a fresh press with at least
## [member min_start_fuel]; it stops when released or when the tank runs dry, and then
## needs a new press. Fuel refills while not boosting: at [member recharge_per_second] on
## the ground, and slower ([member air_recharge_per_second]) in the air.
##
## A [CPUParticles3D] child named [code]PixelSpray[/code] (small unshaded squares with
## nearest filtering) sprays out behind the push only while boosting. The ability only
## edits [code]velocity[/code]; the Skater keeps its own movement and adopts the boosted
## speed. The Skater feeds [member forward] (its facing) through [method update_aim] every
## frame. On a grapple rope ([member rope_outward] set by the [GrappleAbility] while a taut
## rope holds the skater in the air) the push goes along the swing: its part along the rope
## is taken out (the rope would only eat it), and when that leaves little it pushes along
## the travel instead. Locked until the story unlocks it: [member enabled] starts false and
## [member SkaterAbility.unlock_id] is [code]rocket[/code]. Disabling it stops the boost.

const BOOST_ACTION := "rocket_boost"
## GameState id that unlocks the boost.
const UNLOCK_ID := &"rocket"

## Speed along the aim gained per second while boosting (m/s²).
@export var acceleration: float = 90.0
## The boost never pushes the speed along the aim above this (m/s).
@export var max_boost_speed: float = 60.0
## The push never lifts the upward speed above this (m/s).
@export var max_rise_speed: float = 22.0
## On the ground, a view at least this many degrees above level also pushes up (lift-off).
@export var ground_lift_deg: float = 12.0
## Upward speed (m/s) the Skater pops off the ground with when the push first points up.
@export var lift_off_speed: float = 5.0
## Fuel burned per second of boosting (a full tank lasts 1 / this seconds).
@export var drain_per_second: float = 0.4
## Fuel regained per second on the ground while not boosting.
@export var recharge_per_second: float = 0.5
## Fuel regained per second in the air while not boosting (slower: landing still pays).
@export var air_recharge_per_second: float = 0.25
## Fuel needed to start a boost.
@export var min_start_fuel: float = 0.1
## How far (m) above the skater's origin the spray comes out.
@export var spray_height: float = 0.2

## The skater's facing, pushed along when there is no view or while steering.
var forward: Vector3 = Vector3.FORWARD
## Where the camera looks (the crosshair); zero: none, push along [member forward].
var view: Vector3 = Vector3.ZERO
## True while the skater rolls on the ground: the push never points below level.
var on_ground: bool = false
## True: push along [member forward] (level), not the view. The Skater sets it while A/D
## steer the board on the ground.
var push_along_forward: bool = false
## The direction the boost pushed along on the last frame it pushed.
var push_direction: Vector3 = Vector3.FORWARD
## The velocity the boost added on the last physics frame (zero when it did not push).
var last_push: Vector3 = Vector3.ZERO
## Tank level, 0 (empty) .. 1 (full).
var fuel: float = 1.0
## True while the boost is pushing.
var boosting: bool = false
## Unit direction from a grapple anchor out to the hand while a rope holds the skater in the
## air (set every frame by the [GrappleAbility]); zero when not on a rope.
var rope_outward: Vector3 = Vector3.ZERO

var _was_held: bool = false

@onready var _spray: CPUParticles3D = $PixelSpray


func _init() -> void:
	enabled = false
	unlock_id = UNLOCK_ID


func _ready() -> void:
	_spray.emitting = false


func physics_tick(skater: CharacterBody3D, delta: float) -> void:
	last_push = Vector3.ZERO
	var held := input_enabled and Input.is_action_pressed(BOOST_ACTION)
	var pressed := held and not _was_held
	_was_held = held
	if boosting and (not held or fuel <= 0.0):
		_set_boosting(false)
	elif not boosting and pressed and fuel >= min_start_fuel:
		_set_boosting(true)
	if boosting:
		var direction := boost_direction()
		if not rope_outward.is_zero_approx():
			direction = along_swing(direction, skater.velocity)
		push_direction = direction
		_push(skater, direction, delta)
		fuel = maxf(fuel - drain_per_second * delta, 0.0)
		_aim_spray(skater, direction)
	else:
		var rate := recharge_per_second if skater.is_on_floor() else air_recharge_per_second
		fuel = minf(fuel + rate * delta, 1.0)


func update_aim(view_forward: Vector3, facing: Vector3) -> void:
	view = view_forward
	forward = facing


func is_active() -> bool:
	return boosting


func _on_disabled() -> void:
	_was_held = false
	if boosting:
		_set_boosting(false)


## Where a push now goes (unit): the view, kept off the floor on the ground, or the facing.
func boost_direction() -> Vector3:
	var facing := Vector3(forward.x, 0.0, forward.z)
	facing = facing.normalized() if not facing.is_zero_approx() else Vector3.FORWARD
	if push_along_forward or view.is_zero_approx():
		return facing
	var aim := view.normalized()
	if not on_ground:
		return aim
	var level := Vector3(aim.x, 0.0, aim.z)
	level = level.normalized() if not level.is_zero_approx() else facing
	var pitch := asin(clampf(aim.y, -1.0, 1.0))
	if pitch < deg_to_rad(ground_lift_deg):
		return level
	return (level * cos(pitch) + Vector3.UP * sin(pitch)).normalized()


## [param direction] with its part along the rope ([member rope_outward]) taken out, so the
## whole push turns into swing speed; when that leaves under a third of it, the travel
## ([param velocity]) off the rope instead.
func along_swing(direction: Vector3, velocity: Vector3) -> Vector3:
	var along := direction - rope_outward * direction.dot(rope_outward)
	if along.length() < 0.33:
		along = velocity - rope_outward * velocity.dot(rope_outward)
	return along.normalized() if not along.is_zero_approx() else direction


## Raises the speed along [param direction] (keeping motion across it), never past
## max_boost_speed, and the upward speed never past max_rise_speed. The whole speed never
## grows past max_boost_speed (or the speed it had, when that was more).
func _push(skater: CharacterBody3D, direction: Vector3, delta: float) -> void:
	var along := skater.velocity.dot(direction)
	if along >= max_boost_speed:
		return
	var boosted := minf(along + acceleration * delta, max_boost_speed)
	var push := direction * (boosted - along)
	if push.y > 0.0:
		push.y = minf(push.y, maxf(max_rise_speed - skater.velocity.y, 0.0))
	# Pushed across the motion it bends the motion toward the aim but adds no speed past the
	# cap (or past the speed it already had above the cap).
	var limit := maxf(max_boost_speed, skater.velocity.length())
	var after := skater.velocity + push
	if after.length() > limit:
		push = after.normalized() * limit - skater.velocity
	last_push = push
	skater.velocity += push


## Places the spray behind the push with its +Z (the emit direction) pointing back.
func _aim_spray(skater: CharacterBody3D, direction: Vector3) -> void:
	var origin := skater.global_position + Vector3.UP * spray_height
	# Straight up or down, "up" can't be the world's up.
	var up := Vector3.FORWARD if absf(direction.y) > 0.99 else Vector3.UP
	_spray.global_transform = Transform3D(Basis.looking_at(direction, up), origin)


func _set_boosting(on: bool) -> void:
	boosting = on
	_spray.emitting = on
	if on:
		activated.emit()
	else:
		deactivated.emit()
