@tool
class_name CourseLandingZone
extends Node3D
## A gold circle on the ground where a course step wants the skater to land (e.g. off the far
## end of a ramp), with a low wall of light round its edge so it reads from far off. Place
## it with the gizmo and size it with [member radius]; it is drawn in the editor too. The [TutorialCourse] shows it only while its step is on, and a clean
## landing counts when [method contains] the skater.

## The chrome's gold, glowing in its bronze ([ChromeKit]).
const COLOR := Color("#d9a24a")
const GLOW := Color("#a8742a")
## How high (m) over this node the circle is drawn (clear of the ground, no flicker).
const LIFT := 0.06
## A landing counts this far (m) over or under the circle.
const HEIGHT_REACH := 3.0
## Height (m) of the glowing wall round the circle's edge.
const GLOW_HEIGHT := 1.2

## Radius (m) of the circle.
@export_range(1.0, 30.0, 0.1, "or_greater", "suffix:m") var radius: float = 7.0:
	set(value):
		radius = value
		_dress()

var _ring: MeshInstance3D = null
var _fill: MeshInstance3D = null
var _glow: MeshInstance3D = null


func _ready() -> void:
	add_to_group(CourseHookTarget.GROUP)
	_dress()
	if not Engine.is_editor_hint():
		visible = false


## True when [param point] is inside the circle (level distance, and near its height).
func contains(point: Vector3) -> bool:
	var gap := point - global_position
	if absf(gap.y) > HEIGHT_REACH:
		return false
	gap.y = 0.0
	return gap.length() <= radius


func _dress() -> void:
	if not is_inside_tree():
		return
	if _ring == null:
		_ring = _make_part("Ring")
		_fill = _make_part("Fill")
		_glow = _make_part("Glow")
		_glow.position = Vector3.UP * GLOW_HEIGHT * 0.5
	var ring := TorusMesh.new()
	ring.inner_radius = maxf(radius - 0.9, 0.1)
	ring.outer_radius = radius
	ring.rings = 64
	ring.ring_segments = 8
	ring.material = _material(1.0, 1.6)
	_ring.mesh = ring
	_ring.scale = Vector3(1.0, 0.25, 1.0)
	var fill := CylinderMesh.new()
	fill.top_radius = radius
	fill.bottom_radius = radius
	fill.height = 0.02
	fill.radial_segments = 64
	fill.material = _material(0.22, 0.6)
	_fill.mesh = fill
	# A low wall of light round the edge, so the circle reads from far off and low down.
	var glow := CylinderMesh.new()
	glow.top_radius = radius
	glow.bottom_radius = radius
	glow.height = GLOW_HEIGHT
	glow.radial_segments = 64
	glow.cap_top = false
	glow.cap_bottom = false
	var glow_material := _material(0.3, 1.2)
	glow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.material = glow_material
	_glow.mesh = glow


func _make_part(part_name: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.position = Vector3.UP * LIFT
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _material(alpha: float, glow: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(COLOR, alpha)
	if alpha < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = GLOW
	material.emission_energy_multiplier = glow
	return material
