class_name DashGhosts
extends Node3D
## Chrome afterimages left along a shift dash (Chrome Halo look).
##
## [method burst] snapshots the rider's pose once (skinned parts baked with
## [method MeshInstance3D.bake_mesh_from_current_skeleton_pose], board parts as they are),
## then while the burst lasts drops a copy of it every [member spacing] seconds where the
## rider is, plus one at the start. Each copy drifts on with [member carry] of the rider's
## velocity (easing off at [member drag]) so the trail stays just behind the rider instead of
## being left behind the camera. Each copy is a top-level [Node3D] in group
## [code]dash_ghost[/code] drawn with [code]dash_ghost.gdshader[/code] (chrome, bright rim,
## see-through core) and fades out over [member fade_seconds], then frees itself.
## Child of the ShiftPhase node (effect nodes never go straight under the Skater).

const GROUP := &"dash_ghost"
const GHOST_SHADER := preload("res://scenes/player/shaders/dash_ghost.gdshader")

## Seconds between afterimages while the burst lasts.
@export var spacing: float = 0.035
## Seconds an afterimage takes to fade out.
@export var fade_seconds: float = 0.45
## Most afterimages one burst leaves.
@export var max_ghosts: int = 6
## How much a ghost grows as it fades (1 = not at all).
@export var fade_scale: float = 1.06
## Share of the rider's velocity a ghost keeps drifting with, and how fast (1/s) it eases off.
@export var carry: float = 0.72
@export var drag: float = 3.0

var _material: ShaderMaterial = null
## The pose snapshot: one [code]{mesh, transform}[/code] per part, relative to the rig.
var _parts: Array[Dictionary] = []
var _rig: Node3D = null
var _body: CharacterBody3D = null
## Each live ghost's drift velocity.
var _drift: Dictionary = {}
var _left: float = 0.0
var _next: float = 0.0
var _dropped: int = 0


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = GHOST_SHADER


## Starts a trail of afterimages of [param rig] lasting [param seconds].
func burst(rig: Node3D, seconds: float, body: CharacterBody3D = null) -> void:
	_rig = rig
	_body = body
	_parts = _snapshot(rig)
	_left = seconds
	_next = 0.0
	_dropped = 0


func _physics_process(delta: float) -> void:
	var slow := exp(-drag * delta)
	for key: Variant in _drift.keys():
		if not is_instance_valid(key):
			_drift.erase(key)
			continue
		var ghost := key as Node3D
		var velocity: Vector3 = _drift[key]
		ghost.global_position += velocity * delta
		_drift[key] = velocity * slow
	if _left <= 0.0 or _rig == null or not is_instance_valid(_rig):
		return
	_left -= delta
	_next -= delta
	if _next <= 0.0 and _dropped < max_ghosts:
		_drop()
		_next = spacing
	if _left <= 0.0 and _dropped < max_ghosts:
		_drop()


func _drop() -> void:
	if _parts.is_empty():
		return
	_dropped += 1
	var ghost := Node3D.new()
	ghost.name = "DashGhost%d" % _dropped
	ghost.top_level = true
	ghost.add_to_group(GROUP)
	add_child(ghost)
	ghost.global_transform = _rig.global_transform
	if _body != null:
		_drift[ghost] = _body.velocity * carry
	for part in _parts:
		var copy := MeshInstance3D.new()
		copy.mesh = part["mesh"]
		copy.transform = part["transform"]
		copy.material_override = _material
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(copy)
	var tween := ghost.create_tween().set_parallel(true)
	for child in ghost.get_children():
		var mesh := child as GeometryInstance3D
		mesh.set_instance_shader_parameter(&"life", 1.0)
		tween.tween_method(func(life: float) -> void:
			if is_instance_valid(mesh):
				mesh.set_instance_shader_parameter(&"life", life), 1.0, 0.0, fade_seconds) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(ghost, "scale", Vector3.ONE * fade_scale, fade_seconds)
	tween.chain().tween_callback(func() -> void:
		_drift.erase(ghost)
		ghost.queue_free())


## Every visible mesh part of [param rig], posed as it is now, relative to the rig.
static func _snapshot(rig: Node3D) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var inverse := rig.global_transform.affine_inverse()
	for node in rig.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		var mesh: Mesh = part.mesh
		# Baking reads the pose back from the GPU, which headless runs do not have.
		if part.get_node_or_null(part.skeleton) is Skeleton3D \
				and DisplayServer.get_name() != "headless":
			var baked := part.bake_mesh_from_current_skeleton_pose()
			if baked != null and baked.get_surface_count() > 0:
				mesh = baked
		parts.append({"mesh": mesh, "transform": inverse * part.global_transform})
	return parts
