class_name SpeedLines
extends ColorRect
## Speed you can see: light streaks rush in from the screen's edges and the camera's field of
## view widens as the rider goes fast.
##
## Every frame it reads [member target]'s speed (its velocity's length). Nothing shows below
## [member start_speed]; the streaks' [member intensity] (density, opacity and stretch, see
## speed_lines.gdshader) grows to full at [member full_speed], eased in and out over
## [member response] so it never flickers. The streaks radiate from the screen point the
## rider is heading for. The [member camera]'s field of view widens with speed, from nothing
## at [member fov_start_speed] to [member max_fov_widen] degrees at [member fov_full_speed];
## a grapple swing's release boost ([signal GrappleAbility.swing_boosted]) adds a
## [member boost_kick] that settles
## over [member kick_settle] seconds. The camera's own field of view when bound is the base,
## so leaving the target (or binding null) puts it back.

## Falling speed counts this many times toward the effect (Swing V4.1: falls read fast):
## the speed used is |v| + (fall_weight - 1) * max(-v.y, 0).
@export var fall_weight: float = 1.5
## A long fall adds this much (m/s) to the speed used, times the skater's
## [member Skater.fall_heaviness] (Swing V4.4: falls get heavier and read faster).
@export var fall_fx_speed: float = 5.0
## Below this speed (m/s) there are no streaks.
@export var start_speed: float = 12.0
## At this speed (m/s) and above the streaks are at full strength.
@export var full_speed: float = 35.0
## How quickly (1/s) the shown strength and the widening follow the speed.
@export var response: float = 5.0
## Field of view widening (degrees) at and above [member fov_full_speed].
@export var max_fov_widen: float = 15.0
@export var fov_start_speed: float = 15.0
@export var fov_full_speed: float = 50.0
## Degrees the view kicks out on a grapple release boost, and seconds a kick takes to settle.
@export var boost_kick: float = 6.0
@export var kick_settle: float = 0.8

## The body whose speed drives the effect (usually the [Skater]).
var target: CharacterBody3D = null:
	set = set_target
## The camera whose field of view widens (usually the target skater's own camera).
var camera: Camera3D = null:
	set = set_camera
## Shown strength of the streaks (0..1), following the speed.
var intensity: float = 0.0
## Degrees the field of view is currently widened by speed (without the launch kick).
var fov_widen: float = 0.0
## Field of view (degrees) of [member camera] when it was bound.
var base_fov: float = 75.0

var _kick: float = 0.0
var _grapple: GrappleAbility = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	# Its own material: every level's HUD has a SpeedLines and the neighbour levels kept loaded
	# in the background would otherwise write their own (zero) intensity into a shared one,
	# so only some levels ever showed the streaks.
	if material != null:
		material = material.duplicate()


func _process(delta: float) -> void:
	var speed := 0.0
	if target != null:
		speed = target.velocity.length() + (fall_weight - 1.0) * maxf(-target.velocity.y, 0.0)
		var faller := target as Skater
		if faller != null:
			speed += fall_fx_speed * faller.fall_heaviness
	var follow := 1.0 - exp(-response * maxf(delta, 0.0))
	intensity = lerpf(intensity, _ramp(speed, start_speed, full_speed), follow)
	if intensity < 0.005:
		intensity = 0.0
	fov_widen = lerpf(fov_widen, _ramp(speed, fov_start_speed, fov_full_speed) * max_fov_widen,
			follow)
	_kick *= exp(-delta * 4.0 / maxf(kick_settle, 0.001))
	visible = intensity > 0.0
	var shader := material as ShaderMaterial
	if shader != null:
		shader.set_shader_parameter("intensity", intensity)
		shader.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
		shader.set_shader_parameter("focus", _focus(speed))
	if camera != null:
		camera.fov = base_fov + fov_widen + _kick


## Follows [param body]'s speed from now on (null: nothing).
func set_target(body: CharacterBody3D) -> void:
	if _grapple != null and _grapple.swing_boosted.is_connected(_on_grapple_swing_boosted):
		_grapple.swing_boosted.disconnect(_on_grapple_swing_boosted)
		_grapple.double_hooked.disconnect(_on_grapple_double_hooked)
		_grapple.slingshot_launched.disconnect(_on_grapple_slingshot)
	target = body
	var skater := body as Skater
	_grapple = skater.grapple_ability if skater != null else null
	if _grapple != null:
		_grapple.swing_boosted.connect(_on_grapple_swing_boosted)
		_grapple.double_hooked.connect(_on_grapple_double_hooked)
		_grapple.slingshot_launched.connect(_on_grapple_slingshot)
	set_camera(skater.camera if skater != null else null)


## Shows [param fov] on [member camera] now (a portal crossing carried the view over from the
## other world) and eases it from there to the widening the speed asks for.
func carry_fov(fov: float) -> void:
	if camera == null:
		return
	fov_widen = fov - base_fov - _kick
	camera.fov = fov


## Widens [param view]'s field of view from now on, from what it is now.
func set_camera(view: Camera3D) -> void:
	if camera != null and camera != view:
		camera.fov = base_fov
	camera = view
	if camera != null:
		base_fov = camera.fov
	fov_widen = 0.0
	_kick = 0.0


## Kicks the field of view out by [param degrees], settling back over [member kick_settle].
func kick(degrees: float) -> void:
	_kick += degrees


## 0 at [param from] and below, 1 at [param to] and above, eased in between.
static func _ramp(speed: float, from: float, to: float) -> float:
	return smoothstep(from, maxf(to, from + 0.001), speed)


## The screen point (UV) the target is heading for, or the centre.
func _focus(speed: float) -> Vector2:
	var view := camera if camera != null else get_viewport().get_camera_3d()
	if view == null or target == null or speed < 0.5:
		return Vector2(0.5, 0.5)
	var ahead := view.global_position + target.velocity.normalized() * 20.0
	if view.is_position_behind(ahead):
		return Vector2(0.5, 0.5)
	var screen := view.get_viewport().get_visible_rect().size
	var point := view.unproject_position(ahead) / screen
	return point.clamp(Vector2(0.15, 0.15), Vector2(0.85, 0.85))


func _on_grapple_swing_boosted(_speed: float) -> void:
	kick(boost_kick)


## The double hook and the slingshot kick the view out harder than a release boost.
func _on_grapple_double_hooked(_speed: float) -> void:
	kick(boost_kick * 1.5)


func _on_grapple_slingshot(_speed: float) -> void:
	kick(boost_kick * 2.0)
