class_name ContactShadow
extends Node3D
## A soft dark disc on whatever is under the rider, so the board reads as touching the
## ground and a jump's height can be judged. Level art (Chickbry materials) doesn't take the
## sun's shadows, so this blob stands in for one. A ray from the drawn rider ([member rig_path])
## straight down finds the surface; the disc lies on it, shrinking and fading with height,
## and hides when nothing is within [member max_height].
## [br]Lives under the skater's RideFx node (effect nodes stay off the Skater itself) and is
## top-level, so it never inherits the rider's tilt.

## The drawn rider (the smoothed visual), whose position the shadow follows.
@export var rig_path: NodePath = ^"../../Rig"
## Physics layers the shadow lands on (level art; not the invisible barriers).
@export_flags_3d_physics var ground_mask: int = 1
## Disc diameter (m) when the board is on the ground.
@export var size: float = 2.4
## Darkness at the ground (0..1).
@export var opacity: float = 0.55
## Height (m) above the surface at which the shadow has faded out.
@export var max_height: float = 24.0
## The disc's size share left at [member max_height].
@export var far_scale: float = 0.45
## Lift (m) off the surface so it never fights the floor's depth.
@export var lift: float = 0.04

const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float opacity = 0.55;
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float a = 1.0 - smoothstep(0.15, 1.0, r);
	ALBEDO = vec3(0.0);
	ALPHA = a * a * opacity;
}
"""

## Height (m) of the rider above the surface under it last frame (-1 = none found).
var height: float = -1.0

var _disc: MeshInstance3D = null
var _material: ShaderMaterial = null
var _rig: Node3D = null


func _ready() -> void:
	top_level = true
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.render_priority = -1
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	_disc = MeshInstance3D.new()
	_disc.name = "Disc"
	_disc.mesh = quad
	_disc.material_override = _material
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_disc)
	_rig = get_node_or_null(rig_path) as Node3D
	visible = false


func _physics_process(_delta: float) -> void:
	_place()


## Puts the disc on the surface under the rider (or hides it).
func _place() -> void:
	var from_node := _rig if _rig != null and is_instance_valid(_rig) else get_parent() as Node3D
	if from_node == null or not is_inside_tree():
		return
	var origin := from_node.global_position + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(origin,
			origin + Vector3.DOWN * (max_height + 0.5), ground_mask)
	query.exclude = _excluded()
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		height = -1.0
		visible = false
		return
	var point: Vector3 = hit["position"]
	var normal: Vector3 = (hit["normal"] as Vector3).normalized()
	height = maxf(origin.y - 0.5 - point.y, 0.0)
	var t := clampf(height / maxf(max_height, 0.001), 0.0, 1.0)
	var across := size * lerpf(1.0, far_scale, t)
	_material.set_shader_parameter(&"opacity", opacity * (1.0 - t) * (1.0 - t))
	global_transform = Transform3D(_flat_basis(normal).scaled(Vector3(across, 1.0, across)),
			point + normal * lift)
	visible = t < 1.0


func _excluded() -> Array[RID]:
	var rids: Array[RID] = []
	var node := get_parent()
	while node != null:
		if node is CollisionObject3D:
			rids.append((node as CollisionObject3D).get_rid())
			break
		node = node.get_parent()
	return rids


## A basis whose Y is [param normal] (the disc lies on the surface).
static func _flat_basis(normal: Vector3) -> Basis:
	var side := Vector3.FORWARD if absf(normal.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := side.cross(normal).normalized()
	var z := x.cross(normal).normalized()
	return Basis(x, normal, z)
