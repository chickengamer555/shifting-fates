class_name LandSquash
extends Node
## Squashes the rider into the board on landing and springs it back (with a little stretch
## past rest), harder for a harder fall. Scales only the rig's Body (its origin is at the
## feet, on the deck), so the board stays on the ground and tricks/IK are untouched.
## [br]Lives under the skater's RideFx node (effect nodes stay off the Skater itself).

## The skater whose landings squash (the RideFx node's parent by default).
@export var skater_path: NodePath = ^"../.."
## The node scaled (the rig's rider body), relative to the skater.
@export var body_path: NodePath = ^"Rig/TrickPivot/Body"
## Fall speed (m/s) below which a landing doesn't squash.
@export var min_fall_speed: float = 4.0
## Fall speed (m/s) that gives the full squash.
@export var hard_fall_speed: float = 22.0
## Height lost at the full squash (0.2 = 20 % shorter).
@export var max_squash: float = 0.22
## Share of the height lost that is gained in width (keeps the volume roughly).
@export var widen_share: float = 0.5
## Spring stiffness (1/s^2) and damping (1/s) of the bounce back to rest.
@export var stiffness: float = 420.0
@export var damping: float = 16.0

## Current squash (0 = rest, >0 squashed, <0 stretched).
var squash: float = 0.0
## Deepest squash since the last landing (for checks).
var last_peak: float = 0.0

var _skater: Skater = null
var _body: Node3D = null
var _rest_scale: Vector3 = Vector3.ONE
var _velocity: float = 0.0
var _fall_speed: float = 0.0


func _ready() -> void:
	_skater = get_node_or_null(skater_path) as Skater
	if _skater == null:
		return
	_body = _skater.get_node_or_null(body_path) as Node3D
	if _body != null:
		_rest_scale = _body.scale
	_skater.landed.connect(_on_landed)


func _physics_process(delta: float) -> void:
	if _skater == null or _body == null:
		return
	if _skater.is_airborne():
		_fall_speed = maxf(-_skater.velocity.y, 0.0)
	if is_zero_approx(squash) and is_zero_approx(_velocity):
		return
	var accel := -stiffness * squash - damping * _velocity
	_velocity += accel * delta
	squash += _velocity * delta
	if absf(squash) < 0.001 and absf(_velocity) < 0.01:
		squash = 0.0
		_velocity = 0.0
	_apply()


func _on_landed(_clean: bool) -> void:
	var hard := clampf((_fall_speed - min_fall_speed) / maxf(hard_fall_speed - min_fall_speed,
			0.01), 0.0, 1.0)
	_fall_speed = 0.0
	if hard <= 0.0:
		return
	squash = max_squash * hard
	last_peak = squash
	_velocity = 0.0
	_apply()


func _apply() -> void:
	var tall := 1.0 - squash
	var wide := 1.0 + squash * widen_share
	_body.scale = Vector3(_rest_scale.x * wide, _rest_scale.y * tall, _rest_scale.z * wide)
