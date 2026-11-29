class_name SkaterCamera
extends Node3D
## Third person orbit camera for the skater.
##
## This node is the pivot: it is [member Node3D.top_level], follows the skater's position
## and holds the yaw. Its [SpringArm3D] child holds the pitch and pulls the camera in when
## a wall gets between it and the skater. The mouse orbits freely; while the board rolls
## and the mouse has been still for [member follow_delay] seconds, the yaw drifts back
## behind the board. Sideways the pivot trails the rider a little ([member side_lag_rate]),
## so steering left or right softly pulls the camera along.
##
## Feel (see the Feel group): the arm backs off as speed builds; the pivot cushions the
## rider's height (ollies, bumps, landings) instead of moving 1:1; rolling up or down a slope
## tilts the pitch along it on top of the player's own; carves roll the view a little into
## the turn and the yaw leads into it; in the air the yaw holds. Set by the skater through
## [method set_ride_state] each tick. None of it acts standing still or while hooked.
##
## Mouse motion goes through [method look_mouse], which applies the player's
## [code]Settings.mouse_sensitivity[/code] multiplier ([member sensitivity_scale]), kept live
## through [signal Settings.changed]. [method look] takes the raw motion (tests, scripts).
## [method turn] turns at a rate instead, for stick-like input: the arrow keys and the
## controller's right stick. Its rates scale with the same setting.
##
## Drawn smoothly between physics ticks: [method follow] (called on the skater's physics tick)
## only records where the pivot should be; [method _process] draws it between the last two
## such places when frames come without ticks ([TickBlend]); the yaw, front view and arm
## ease on the tick, the yaw's step drawn smoothly between ticks. The rider is drawn
## between ticks the same way ([method Skater._process]), so the two stay together on any
## screen rate and in slow-mo. Engine physics interpolation stays off (each level lives in
## a SubViewport). Moving the pivot from outside
## ([code]global_position = ...[/code], a portal hand-off) is taken as a jump: no glide to it.

const SETTINGS_SCRIPT := preload("res://autoload/settings.gd")
## Most heading change (radians) in one tick taken as a turn; more is a jump (a portal).
const TURN_JUMP := 0.2
## How quickly (1/s) [member turn_rate] follows the heading's turning.
const TURN_RATE_SMOOTHING := 12.0

@export_group("Orbit")
## Radians of turn per pixel of mouse motion.
@export var mouse_sensitivity: float = 0.0025
## Lowest pitch (camera high above, looking down), radians.
@export var min_pitch: float = -1.2
## Highest pitch (camera low, looking up), radians. High enough to aim a grapple at things
## far overhead; near the ground the spring arm pulls the camera in along its line.
@export var max_pitch: float = 1.1
## Fastest [method turn] yaws and pitches (rad/s) at full stick, at sensitivity 1.
@export var max_yaw_rate: float = 3.5
@export var max_pitch_rate: float = 2.2

@export_group("Follow")
## Radius (m) of the sphere the spring arm sweeps, so the camera stays this far off walls.
@export var camera_clearance: float = 0.3
## Height of the pivot above the skater's feet (m).
@export var pivot_height: float = 1.4
## Extra pivot height at [member max_pitch] (m), rising with the upward pitch. Looking up
## pulls the arm in against the floor; the lift keeps the line of sight (the crosshair) over
## the rider's head instead of through the body.
@export var look_up_lift: float = 1.6
## Seconds after the last mouse motion before the camera drifts behind the board.
@export var follow_delay: float = 0.6
## How quickly the yaw catches up with the board (1/s), slowly rolling.
@export var follow_rate: float = 2.5
## Extra catch-up (1/s) per m/s of speed: at speed the board turns more per second, and a
## camera that trails it also aims the boost and the grapple off to the side.
@export var follow_rate_per_speed: float = 0.2
## The fastest the yaw catches up (1/s).
@export var max_follow_rate: float = 8.0
## The camera only drifts behind the board above this speed (m/s).
@export var follow_min_speed: float = 1.5
## How quickly the pivot catches up sideways with the rider (1/s): moving left or right the
## camera trails a little and is softly pulled along instead of being welded on. 0 = no lag.
@export var side_lag_rate: float = 5.0
## The most the pivot trails sideways (m).
@export var max_side_lag: float = 0.9

@export_group("Zone")
## How quickly (1/s) the camera swings round in front of the rider for the zone, and back.
@export var front_rate: float = 5.0
## Pitch (radians) the camera settles to in front of the rider: a little below, looking up.
@export var front_pitch: float = 0.18
## Share of the arm's length the camera keeps in front of the rider: closer, so the zone's
## tricks read.
@export var front_length_share: float = 0.6

@export_group("Feel")
## Extra arm length (m) at [member pullback_full] m/s: the camera backs off as speed builds.
## 0 = off.
@export var speed_pullback: float = 1.2
## Speeds (m/s) the pull-back starts at and is full at.
@export var pullback_from: float = 4.0
@export var pullback_full: float = 18.0
## How quickly (1/s) the pivot catches up in height: ollies, bumps and landings cushion
## instead of jolting the view 1:1. 0 = welded on. Never while hooked (grapple aim).
@export var vertical_lag_rate: float = 7.0
## The most the pivot trails in height (m).
@export var max_vertical_lag: float = 0.6
## Share of the ground's slope along the heading added to the pitch while rolling: up a
## quarter pipe the view tilts up the ramp instead of into it. 0 = off.
@export var slope_pitch_share: float = 0.55
## The most pitch (radians) the slope adds or takes away.
@export var max_slope_pitch: float = 0.45
## How quickly (1/s) the slope pitch and the carve roll ease in and out.
@export var lean_rate: float = 4.0
## Roll (radians) per rad/s the board turns while rolling: the view leans into carves.
## 0 = off.
@export var carve_roll: float = 0.035
## The most roll (radians) a carve gives.
@export var max_carve_roll: float = 0.07
## Speed (m/s) at and above which the carve roll is full (it fades in from standstill).
@export var carve_roll_full_speed: float = 8.0
## Seconds the yaw looks ahead into a turn: drifting behind the board it aims where the board
## will be heading this long from now, so the view opens up into the carve. 0 = off.
@export var turn_lead: float = 0.25
## The most the turn lead adds to the yaw (radians).
@export var max_turn_lead: float = 0.35
## Off the ground the yaw holds instead of drifting behind the board (spins and air steering
## don't drag the view round); it catches up after landing.
@export var hold_yaw_in_air: bool = true

## Set by the skater each tick before [method follow]: on the ground, the floor's normal, and
## whether a grapple hook is stuck (the height lag is off then, so aiming stays exact).
var on_ground: bool = true
var ground_normal: Vector3 = Vector3.UP
var hooked: bool = false
## How far the pivot trails in height (m, + = above where it wants to be).
var vertical_lag: float = 0.0
## The pitch (radians) the slope adds now, and the roll the carve gives now.
var slope_pitch: float = 0.0
var carve_lean: float = 0.0
## How fast (rad/s, + = left) the heading turns, smoothed over the last few ticks.
var turn_rate: float = 0.0
## The cushioned rider height the pivot followed on the last tick (m).
var _rider_y: float = 0.0
## Moved from outside (a portal hand-off) since the last [method follow]: the heading's change
## over that tick is a jump, not a turn.
var _jumped: bool = false

## While on (the [StyleZone]), the camera swings round to face the rider from the front.
var front_view: bool = false:
	set(value):
		if front_view and not value:
			# Back behind the board straight away, not after the mouse-still delay.
			_since_look = INF
		front_view = value

## Player multiplier on [member mouse_sensitivity] for mouse motion, from Settings.
var sensitivity_scale: float = 1.0

var _since_look: float = INF
var _settings: SETTINGS_SCRIPT = null
## How far the pivot trails sideways (m, along the camera's flat right).
var side_lag: float = 0.0
## False until the first follow or snap (the first one puts the pivot straight on).
var _has_followed: bool = false
## The spring arm's own length, kept while the front view pulls it in (-1 until read).
var _arm_length: float = -1.0
## Where the pivot was wanted on the last physics tick but one, and on the last one.
var _pivot_from: Vector3 = Vector3.ZERO
var _pivot_to: Vector3 = Vector3.ZERO
## Where [method _process] last drew the pivot (a different place means it was moved).
var _pivot_drawn: Vector3 = Vector3.INF
## The heading and speed of the last [method follow], eased toward on the tick.
var _follow_heading: Vector3 = Vector3.ZERO
var _follow_speed: float = 0.0
## When to draw between ticks at all (only once frames come without a tick).
var _blend: TickBlend = TickBlend.new()
## The yaw the last tick's easing turned the view by, and the share of it taken back for this
## drawn frame (so the easing is drawn smoothly; mouse look between ticks is never delayed).
var _yaw_step: float = 0.0
var _yaw_offset: float = 0.0

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D


func _ready() -> void:
	# Drawn in _process between its physics targets instead (see the class notes).
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	bind_settings(Settings)
	# The arm's own length, read before anything (a portal hand-off) sets a pulled-back one.
	_arm_length = spring_arm.spring_length
	# A bare spring arm casts a ray: grazing a wall it put the camera on the surface, its near
	# plane cutting into it (the torii gate's pillars). A sphere keeps it clear.
	if spring_arm.shape == null and camera_clearance > 0.0:
		var sphere := SphereShape3D.new()
		sphere.radius = camera_clearance
		spring_arm.shape = sphere


## Follows [param source]'s mouse sensitivity from now on (the Settings autoload by default).
func bind_settings(source: SETTINGS_SCRIPT) -> void:
	if _settings != null and _settings.changed.is_connected(_on_settings_changed):
		_settings.changed.disconnect(_on_settings_changed)
	_settings = source
	if _settings != null:
		_settings.changed.connect(_on_settings_changed)
		_on_settings_changed()


## Orbits by a mouse motion of [param relative] pixels, scaled by the player's setting.
func look_mouse(relative: Vector2) -> void:
	look(relative * sensitivity_scale)


## Orbits by a mouse motion: x turns the yaw, y the pitch (clamped).
func look(relative: Vector2) -> void:
	rotation.y -= relative.x * mouse_sensitivity
	var pitch := spring_arm.rotation.x - relative.y * mouse_sensitivity
	spring_arm.rotation.x = clampf(pitch, min_pitch, max_pitch)
	_since_look = 0.0


## Turns like a joystick: [param stick] (-1..1 per axis, +x right, +y down) times the
## [member max_yaw_rate] / [member max_pitch_rate] and the player's sensitivity, for
## [param delta] seconds. A zero stick changes nothing.
func turn(stick: Vector2, delta: float) -> void:
	if stick.is_zero_approx():
		return
	var rate := Vector2(max_yaw_rate, max_pitch_rate) * sensitivity_scale * delta
	look(stick * rate / maxf(mouse_sensitivity, 0.000001))


## Records where the pivot goes this physics tick (onto the skater) and the board's
## [param heading] and [param speed] that the yaw eases toward while rolling.
func follow(target: Vector3, heading: Vector3, speed: float, delta: float) -> void:
	_take_outside_move()
	turn_rate = _turn_rate_toward(heading, delta, _jumped)
	_jumped = false
	var rider := Vector3(target.x, _cushioned(target.y, delta), target.z)
	var wanted := rider + Vector3.UP * _pivot_height()
	_pivot_from = _pivot_to if _has_followed else wanted
	_pivot_to = _trailed(wanted, delta)
	_follow_heading = heading
	_follow_speed = speed
	var yaw_before := rotation.y
	_ease_view(delta)
	_yaw_step = wrapf(rotation.y - yaw_before, -PI, PI)
	if not _has_followed:
		_pivot_from = _pivot_to
		_has_followed = true
	_put_on_tick_place()


## What the ride is doing this tick (the skater calls this before [method follow]): on the
## ground ([param grounded]), the floor's [param normal], and whether a hook is stuck.
func set_ride_state(grounded: bool, normal: Vector3, is_hooked: bool) -> void:
	on_ground = grounded
	ground_normal = normal if not normal.is_zero_approx() else Vector3.UP
	hooked = is_hooked


## Puts the pivot back where the physics tick wants it (the skater calls this first thing on
## its tick): aiming (the grapple, the boost) and anything else read on the tick sees the
## camera where the rider really is, not where it was drawn between ticks.
func hold_tick_place() -> void:
	if not _has_followed:
		return
	_clear_yaw_offset()
	_take_outside_move()
	_put_on_tick_place()


func _put_on_tick_place() -> void:
	global_position = _pivot_to
	_pivot_drawn = global_position


## Jumps straight behind the board (spawns, respawns, teleports).
func snap_behind(target: Vector3, heading: Vector3) -> void:
	global_position = target + Vector3.UP * _pivot_height()
	_pivot_from = global_position
	_pivot_to = global_position
	_pivot_drawn = global_position
	rotation.y = _yaw_of(heading)
	_yaw_step = 0.0
	_yaw_offset = 0.0
	_follow_heading = heading
	side_lag = 0.0
	vertical_lag = 0.0
	_rider_y = target.y
	turn_rate = 0.0
	_has_followed = true


func _process(_delta: float) -> void:
	if not _has_followed:
		return
	_take_outside_move()
	_clear_yaw_offset()
	var fraction := _blend.blend()
	_draw_pivot(fraction)
	_yaw_offset = -(1.0 - fraction) * _yaw_step
	rotation.y += _yaw_offset


func _clear_yaw_offset() -> void:
	rotation.y -= _yaw_offset
	_yaw_offset = 0.0


## Draws the pivot [param fraction] of the way from the last physics target but one to the last.
func _draw_pivot(fraction: float) -> void:
	global_position = _pivot_from.lerp(_pivot_to, fraction)
	_pivot_drawn = global_position


## A pivot moved from outside since it was last drawn (a portal hand-off sets it) is put there
## at once: both targets jump with it.
func _take_outside_move() -> void:
	if _pivot_drawn == Vector3.INF or global_position.is_equal_approx(_pivot_drawn):
		return
	var shift := global_position - _pivot_drawn
	_pivot_from += shift
	_pivot_to += shift
	_rider_y += shift.y
	_pivot_drawn = global_position
	_jumped = true


## How fast the heading turns (rad/s, + = left), smoothed. A jump (a portal, a teleport, a
## heading set from outside: more than [constant TURN_JUMP] in one tick) is no turn.
func _turn_rate_toward(heading: Vector3, delta: float, jumped: bool) -> float:
	if jumped or delta <= 0.0 or _follow_heading.is_zero_approx() or heading.is_zero_approx():
		return 0.0
	var step := _follow_heading.signed_angle_to(heading, Vector3.UP)
	if absf(step) > TURN_JUMP:
		return 0.0
	return lerpf(turn_rate, step / delta, 1.0 - exp(-TURN_RATE_SMOOTHING * delta))


## The rider's height [param rider_y] as the pivot follows it: trailing by
## [member vertical_lag] and easing in at [member vertical_lag_rate], so ollies, bumps and
## landings cushion. The look-up lift is added after this, so the mouse is never delayed.
func _cushioned(rider_y: float, delta: float) -> float:
	if not _has_followed or vertical_lag_rate <= 0.0 or hooked:
		vertical_lag = 0.0
	else:
		var trail := (_rider_y - rider_y) * exp(-vertical_lag_rate * delta)
		vertical_lag = clampf(trail, -max_vertical_lag, max_vertical_lag)
	_rider_y = rider_y + vertical_lag
	return _rider_y


## The yaw behind the board, the front view and the arm length, eased on the physics tick
## (aiming reads the camera on the tick; [method _process] draws the yaw step smoothly).
func _ease_view(delta: float) -> void:
	_since_look += delta
	if _arm_length < 0.0:
		_arm_length = spring_arm.spring_length
	var swing := 1.0 - exp(-front_rate * delta)
	var length := _arm_length * (front_length_share if front_view else 1.0)
	if not front_view:
		length += speed_pullback * _speed_share(pullback_from, pullback_full)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, length, swing)
	_ease_lean(delta)
	if _follow_heading.is_zero_approx():
		return
	if front_view:
		rotation.y = lerp_angle(rotation.y, _yaw_of(-_follow_heading), swing)
		spring_arm.rotation.x = lerpf(spring_arm.rotation.x, front_pitch, swing)
		return
	if _follow_speed < follow_min_speed or _since_look < follow_delay:
		return
	if hold_yaw_in_air and not on_ground:
		return
	var rate := minf(follow_rate + follow_rate_per_speed * _follow_speed, max_follow_rate)
	var weight := 1.0 - exp(-rate * delta)
	var lead := clampf(turn_rate * turn_lead, -max_turn_lead, max_turn_lead)
	rotation.y = lerp_angle(rotation.y, _yaw_of(_follow_heading.rotated(Vector3.UP, lead)), weight)


## The slope pitch and the carve roll, eased toward what the ground and the turn ask for now.
## The slope pitch is added on top of the player's own pitch and taken back off again, so the
## mouse's pitch is kept.
func _ease_lean(delta: float) -> void:
	var weight := 1.0 - exp(-lean_rate * delta)
	var pitch_target := 0.0
	var roll_target := 0.0
	if on_ground and not hooked and not front_view and not _follow_heading.is_zero_approx():
		var up := ground_normal.normalized()
		var along := _follow_heading - up * _follow_heading.dot(up)
		if not along.is_zero_approx():
			var slope := asin(clampf(along.normalized().y, -1.0, 1.0))
			pitch_target = clampf(slope * slope_pitch_share, -max_slope_pitch, max_slope_pitch)
		var fade := clampf(_follow_speed / maxf(carve_roll_full_speed, 0.01), 0.0, 1.0)
		roll_target = clampf(turn_rate * carve_roll, -max_carve_roll, max_carve_roll) * fade
	var own_pitch := spring_arm.rotation.x - slope_pitch
	slope_pitch = lerpf(slope_pitch, pitch_target, weight)
	spring_arm.rotation.x = clampf(own_pitch + slope_pitch, min_pitch, max_pitch)
	slope_pitch = spring_arm.rotation.x - own_pitch
	carve_lean = lerpf(carve_lean, roll_target, weight)
	spring_arm.rotation.z = carve_lean


## 0 at or below [param from] m/s of follow speed, 1 at or above [param full], eased between.
func _speed_share(from: float, full: float) -> float:
	return smoothstep(from, maxf(full, from + 0.01), _follow_speed)


## [param wanted] but for the sideways trail: the share of the move across the view since the
## last tick is kept as [member side_lag] and eases out at [member side_lag_rate]. Height and
## the move along the view are never lagged.
func _trailed(wanted: Vector3, delta: float) -> Vector3:
	var right := Vector3(global_basis.x.x, 0.0, global_basis.x.z)
	if not _has_followed or side_lag_rate <= 0.0 or right.is_zero_approx():
		side_lag = 0.0
		return wanted
	right = right.normalized()
	var trail := (_pivot_to - wanted).dot(right)
	trail *= exp(-side_lag_rate * delta)
	side_lag = clampf(trail, -max_side_lag, max_side_lag)
	return wanted + right * side_lag


## [member pivot_height] plus the share of [member look_up_lift] for the upward pitch.
func _pivot_height() -> float:
	var up := clampf(spring_arm.rotation.x / max_pitch, 0.0, 1.0) if max_pitch > 0.0 else 0.0
	return pivot_height + look_up_lift * up


static func _yaw_of(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


func _on_settings_changed() -> void:
	sensitivity_scale = _settings.mouse_sensitivity
