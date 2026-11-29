class_name HorizonSkirt
extends MeshInstance3D
## Closes the gap between a Chickbry ground plane and the horizon. Chickbry's ground plane is
## endless; the export's is a 120 km square, and the camera draws only [member Camera3D.far]
## (4 km) of it. Past that, a thin band just under the horizon showed the sky's below-horizon
## colour, which on level 6 (black ground, black sky, white horizon haze) is a bright white
## line across the screen (the user: "weird white line artifacts on level 6"); it widens the
## higher the rider is (about 9 degrees from the tower's top).
## [br]The skirt is a ring wall round the camera drawn with the ground's own material and
## normals pointing up, so it is shaded as the ground beyond: from the ground at
## [constant RADIUS_SHARE] of the camera's reach up to just over eye height, which is
## exactly the horizon. It follows the current camera of its viewport every frame, has no
## collision and casts no shadow. Levels call [method apply] on their art when they start
## (the art scenes are never edited: a re-export would undo it).

## The ring's radius, as a share of the camera's far distance (inside it, so it is drawn).
const RADIUS_SHARE := 0.9
## How far over eye height the ring reaches, as a share of its radius (closes the last pixel
## row at the horizon; ~0.03 degrees).
const OVERLAP := 0.0005
## Corners round the ring.
const SEGMENTS := 96
## How far (m) the ring's foot goes under the ground (no seam where they meet).
const FOOT := 2.0

var ground_y: float = 0.0
var _radius: float = -1.0
var _limit: float = INF


## Adds a skirt for each Chickbry ground plane under [param art] (a StaticBody3D with
## metadata chickbry_kind "ground_plane" and a drawn MeshInstance3D), as a child of
## [param holder] (default: the art's parent; never inside the art, whose meshes other code
## scans for collision and grind edges). Returns the skirts.
static func apply(art: Node, holder: Node = null) -> Array[HorizonSkirt]:
	var made: Array[HorizonSkirt] = []
	if art == null:
		return made
	if holder == null:
		holder = art.get_parent() if art.get_parent() != null else art
	for node: Node in art.find_children("*", "StaticBody3D", true, false):
		if String(node.get_meta(&"chickbry_kind", "")) != "ground_plane":
			continue
		var ground: MeshInstance3D = null
		for child: Node in node.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
				ground = child as MeshInstance3D
				break
		if ground == null:
			continue
		var skirt := HorizonSkirt.new()
		skirt.name = "HorizonSkirt"
		skirt.material_override = ground.material_override
		if skirt.material_override == null and ground.mesh.get_surface_count() > 0:
			skirt.material_override = ground.get_active_material(0)
		skirt.ground_y = (ground.global_transform if ground.is_inside_tree() \
			else _global_of(ground)).origin.y
		var box := ground.mesh.get_aabb()
		skirt._limit = minf(box.size.x, box.size.z) * 0.5
		skirt.layers = ground.layers
		holder.add_child(skirt)
		made.append(skirt)
	return made


static func _global_of(node: Node3D) -> Transform3D:
	var xf := node.transform
	var parent := node.get_parent() as Node3D
	while parent != null:
		xf = parent.transform * xf
		parent = parent.get_parent() as Node3D
	return xf


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Always drawn: its bounds are set by hand to the ring, which moves with the camera.
	extra_cull_margin = 16384.0
	top_level = true
	process_priority = 1000
	_follow()


func _process(_delta: float) -> void:
	_follow()


func _follow() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		visible = false
		return
	var eye := camera.global_position
	var height := eye.y - ground_y
	if height <= 0.0:
		visible = false
		return
	var radius := minf(camera.far * RADIUS_SHARE, _limit)
	if not is_equal_approx(radius, _radius):
		_radius = radius
		mesh = _ring(radius)
	visible = true
	# The ring is a unit-high wall: scaled to reach from under the ground to just over the eye.
	var top := height + radius * OVERLAP
	global_transform = Transform3D(
		Basis.from_scale(Vector3(1.0, top + FOOT, 1.0)),
		Vector3(eye.x, ground_y - FOOT, eye.z))


## A ring wall of [param radius], y 0..1, every normal pointing up (shaded as the ground).
static func _ring(radius: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i: int in SEGMENTS + 1:
		var angle := TAU * float(i) / float(SEGMENTS)
		var at := Vector3(cos(angle), 0.0, sin(angle)) * radius
		verts.append(at)
		verts.append(at + Vector3.UP)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
	for i: int in SEGMENTS:
		var a := i * 2
		indices.append_array([a, a + 1, a + 2, a + 2, a + 1, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var ring := ArrayMesh.new()
	ring.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ring.custom_aabb = AABB(Vector3(-radius, 0.0, -radius), Vector3(radius * 2.0, 1.0, radius * 2.0))
	return ring
