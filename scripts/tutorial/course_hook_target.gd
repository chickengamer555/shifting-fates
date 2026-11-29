@tool
class_name CourseHookTarget
extends Node3D
## A big glowing gold ball showing where a course step wants the grapple aimed (put it on
## the surface to hook). Drawn over everything and slowly pulsing so it can be found from far
## off; shown in the editor too, and in the game only while its step is on ([TutorialCourse]).
## It has no collision: the hook passes through it and sticks to what is behind.

## The chrome's gold, glowing in its bronze ([ChromeKit]).
const COLOR := Color("#d9a24a")
const GLOW := Color("#a8742a")
const GROUP := &"course_marker"

## Radius (m) of the ball.
@export_range(0.5, 40.0, 0.1, "or_greater", "suffix:m") var radius: float = 7.0:
	set(value):
		radius = value
		_dress()
## How much the ball swells and shrinks (fraction of its size), and how fast (cycles a second).
@export var pulse: float = 0.12
@export var pulse_rate: float = 0.8

var _ball: MeshInstance3D = null
var _core: MeshInstance3D = null
var _clock: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	_dress()
	if not Engine.is_editor_hint():
		visible = false


func _process(delta: float) -> void:
	if not visible or _ball == null:
		return
	_clock += delta
	var swell := 1.0 + sin(_clock * TAU * pulse_rate) * pulse
	_ball.scale = Vector3.ONE * swell


func _dress() -> void:
	if not is_inside_tree():
		return
	if _ball == null:
		_ball = _make_part("Ball")
		_core = _make_part("Core")
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.material = _material(0.28, 1.0)
	_ball.mesh = ball
	var core := SphereMesh.new()
	core.radius = radius * 0.3
	core.height = radius * 0.6
	core.material = _material(0.9, 2.0)
	_core.mesh = core


func _make_part(part_name: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _material(alpha: float, glow: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(COLOR, alpha)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = 9
	material.emission_enabled = true
	material.emission = GLOW
	material.emission_energy_multiplier = glow
	return material
