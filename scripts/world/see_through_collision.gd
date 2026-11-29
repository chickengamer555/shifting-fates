class_name SeeThroughCollision
extends RefCounted
## Gives see-through level art collision only where it is drawn. A Chickbry material can cut
## holes in a surface with its own image's alpha ([code]alpha_mode[/code] 3 with an image
## texture, [code]tex_mode[/code] 2): the shader discards the clear parts, but the exported
## collision ([code]chickbry_trimesh.gd[/code]) is the whole mesh, so the player hit walls
## nobody could see. A level can keep chosen bodies whole
## ([member LevelController.solid_art]). The cut splits each triangle in half along its
## longest edge until the pieces are at most [constant PIECE] m, keeps each piece whose
## middle is solid (alpha at least [constant SOLID], read exactly as the shader does) and
## merges halves back whenever both are kept, so solid areas stay big triangles. The art
## scene is never edited.
## [br]The cut is cached by its inputs: in the game folder ([constant SHIPPED_DIR], written
## when running from the editor binary, so it is committed and ships with the game) or else
## under [constant USER_DIR]; a level only pays for the cut (seconds) once after its art
## changes. Each cut is found by a quick key (the mesh's and image's paths and sizes, the
## transforms and the projection: nothing read back from the GPU, no triangles hashed) and
## kept in memory once made, so every copy of a level shares one shape: the physics engine
## builds it once a run. A quick key not yet stored falls back to the full key (the
## triangles and the image's alpha hashed), as cached before.
## [br][method apply_ahead] cuts a level not yet in the tree (being built ahead, see
## [TrimeshCache]), so its shapes are final before they are built in the physics engine;
## [method apply] (the level's _ready) then leaves those alone.
## [br]Noise-made holes (alpha_mode 1 and 2) are not handled: those objects keep full collision.

## Longest edge (m) of a piece on a hole's edge.
const PIECE := 1.0
## Alpha a piece needs to stay solid (the shader draws alpha as opacity; below this it is faint).
const SOLID := 0.35
const SHIPPED_DIR := "res://data/see_through_collision"
const USER_DIR := "user://see_through_collision"
const CACHE_VERSION := 4
## Version of the quick keys (prefix [constant QUICK_PREFIX] in the same folders).
const QUICK_VERSION := 1
const QUICK_PREFIX := "q_"
## Metadata on a shape node already given its cut: the cut shape's instance id.
const CUT_META := &"see_through_cut"
## Metadata on an [code]Art[/code] node whose see-through art was all cut ahead.
const DONE_META := &"see_through_done"
## Property of a level naming the bodies kept whole ([member LevelController.solid_art]).
const SOLID_ART_PROPERTY := &"solid_art"

## Cut shapes made this run, by quick key.
static var _cut_shapes: Dictionary[String, ConcavePolygonShape3D] = {}


## Rebuilds the collision of every image-alpha see-through object under [param art], except
## the bodies named in [param keep_solid] (they keep their whole collision) and those
## already cut ([method apply_ahead]). Returns how many objects were rebuilt.
static func apply(art: Node, keep_solid: PackedStringArray = PackedStringArray()) -> int:
	if art == null or art.has_meta(DONE_META):
		return 0
	var rebuilt := 0
	for node: Node in art.find_children("*", "CollisionShape3D", true, false):
		var shape_node := node as CollisionShape3D
		if not _wants_cut(shape_node, keep_solid):
			continue
		var mesh_node := _drawn_mesh(shape_node)
		if _cut(shape_node, mesh_node, mesh_node.global_transform, shape_node.global_transform):
			rebuilt += 1
	return rebuilt


## Cuts the see-through art of [param level] (its [code]Art[/code], keeping its
## [code]solid_art[/code] whole) before it enters the tree, as it will stand in its world (at
## its own transform). Returns how many objects were cut.
static func apply_ahead(level: Node) -> int:
	var art := level.get_node_or_null(^"Art")
	if art == null:
		return 0
	var keep_solid := PackedStringArray()
	if level.get(SOLID_ART_PROPERTY) is PackedStringArray:
		keep_solid = level.get(SOLID_ART_PROPERTY) as PackedStringArray
	var base := (level as Node3D).global_transform if level is Node3D and level.is_inside_tree() \
		else _own_transform(level)
	var rebuilt := 0
	for node: Node in art.find_children("*", "CollisionShape3D", true, false):
		var shape_node := node as CollisionShape3D
		if not _wants_cut(shape_node, keep_solid):
			continue
		var mesh_node := _drawn_mesh(shape_node)
		if _cut(shape_node, mesh_node, base * _relative(level, mesh_node),
				base * _relative(level, shape_node)):
			rebuilt += 1
	# Nothing left for the level's own apply() to look through (it scanned every shape).
	art.set_meta(DONE_META, true)
	return rebuilt


## True when [param shape_node] is see-through art still to be cut.
static func _wants_cut(shape_node: CollisionShape3D, keep_solid: PackedStringArray) -> bool:
	var mesh_node := _drawn_mesh(shape_node)
	if mesh_node == null or String(shape_node.get_parent().name) in keep_solid:
		return false
	return not (shape_node.shape != null and shape_node.has_meta(CUT_META)
		and int(shape_node.get_meta(CUT_META)) == shape_node.shape.get_instance_id())


## Gives [param shape_node] its cut (from memory, the quick cache, or made now). Returns
## false when the material reads no image.
static func _cut(shape_node: CollisionShape3D, mesh_node: MeshInstance3D, mesh_xf: Transform3D,
		shape_xf: Transform3D) -> bool:
	var material := mesh_node.material_override as ShaderMaterial
	var quick := _quick_key(mesh_node.mesh, material, mesh_xf, shape_xf)
	if quick.is_empty():
		return false
	var shape: ConcavePolygonShape3D = _cut_shapes.get(quick, null)
	if shape == null:
		shape = _load_quick(quick)
		if shape != null and not TrimeshCache.still_fresh(mesh_node.mesh, shape):
			shape = null
	if shape == null:
		var look := Look.from_material(material)
		if look == null:
			return false
		var started := Time.get_ticks_msec()
		var faces := _solid_faces(mesh_node.mesh, mesh_xf, shape_xf, look)
		print_verbose("SeeThroughCollision: %s cut to %d triangles in %d ms" % [
			shape_node.get_parent().name, faces.size() / 3, Time.get_ticks_msec() - started])
		shape = ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		TrimeshCache.mark_source(mesh_node.mesh, shape)
		_store_quick(quick, shape)
	_cut_shapes[quick] = shape
	shape_node.shape = shape
	shape_node.set_meta(CUT_META, shape.get_instance_id())
	return true


## The MeshInstance3D drawn for the body [param shape_node] belongs to, when its material
## cuts holes with its image's alpha.
static func _drawn_mesh(shape_node: CollisionShape3D) -> MeshInstance3D:
	var body := shape_node.get_parent()
	if body == null:
		return null
	for child: Node in body.get_children():
		var mesh_node := child as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var material := mesh_node.material_override as ShaderMaterial
		if material == null:
			continue
		# Glass, water and other shaders have no alpha_mode: those read null.
		if material.get_shader_parameter("alpha_mode") is int \
				and material.get_shader_parameter("tex_mode") is int \
				and int(material.get_shader_parameter("alpha_mode")) == 3 \
				and int(material.get_shader_parameter("tex_mode")) == 2:
			return mesh_node
	return null


## [param node]'s transform relative to its ancestor [param root].
static func _relative(root: Node, node: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var at := node
	while at != null and at != root:
		if at is Node3D:
			xf = (at as Node3D).transform * xf
		at = at.get_parent()
	return xf


static func _own_transform(node: Node) -> Transform3D:
	return (node as Node3D).transform if node is Node3D else Transform3D.IDENTITY


## The solid pieces of [param mesh]'s triangles (drawn at [param mesh_xf]), in the space of
## a shape at [param shape_xf].
static func _solid_faces(mesh: Mesh, mesh_xf: Transform3D, shape_xf: Transform3D,
		look: Look) -> PackedVector3Array:
	var to_shape := shape_xf.affine_inverse()
	# Each triangle once: the export draws "model" art double-sided, and the cut collides
	# with both sides anyway (half the cutting, half the physics engine's build).
	var source := TrimeshCache.single_sided(mesh.get_faces())
	var key := _cache_key(mesh_xf, shape_xf, look, source)
	for dir: String in [SHIPPED_DIR, USER_DIR]:
		var cached_path := "%s/%s.res" % [dir, key]
		if ResourceLoader.exists(cached_path):
			var cached := load(cached_path) as ConcavePolygonShape3D
			if cached != null:
				return cached.get_faces()
	var kept := PackedVector3Array()
	for i: int in range(0, source.size(), 3):
		var tri := PackedVector3Array([mesh_xf * source[i], mesh_xf * source[i + 1],
			mesh_xf * source[i + 2]])
		if _split(tri, look, kept):
			kept.append_array(tri)
	for i: int in kept.size():
		kept[i] = to_shape * kept[i]
	_store(key, kept)
	return kept


## Cuts world triangle [param tri] by the alpha. Returns true when all of it is solid (the
## caller keeps it whole, so solid areas stay big triangles); otherwise appends its solid
## pieces to [param kept] and returns false.
static func _split(tri: PackedVector3Array, look: Look, kept: PackedVector3Array) -> bool:
	var a := tri[0]
	var b := tri[1]
	var c := tri[2]
	var ab := a.distance_squared_to(b)
	var bc := b.distance_squared_to(c)
	var ca := c.distance_squared_to(a)
	var longest := maxf(ab, maxf(bc, ca))
	if longest <= PIECE * PIECE:
		var normal := (b - a).cross(c - a)
		if normal.length_squared() < 1e-12:
			return false
		return look.alpha((a + b + c) / 3.0, normal.normalized()) >= SOLID
	# Split the longest edge in two.
	var halves: Array[PackedVector3Array] = []
	if longest == ab:
		var m := (a + b) * 0.5
		halves = [PackedVector3Array([a, m, c]), PackedVector3Array([m, b, c])]
	elif longest == bc:
		var m := (b + c) * 0.5
		halves = [PackedVector3Array([a, b, m]), PackedVector3Array([a, m, c])]
	else:
		var m := (c + a) * 0.5
		halves = [PackedVector3Array([a, b, m]), PackedVector3Array([m, b, c])]
	var first := _split(halves[0], look, kept)
	var second := _split(halves[1], look, kept)
	if first and second:
		return true
	if first:
		kept.append_array(halves[0])
	if second:
		kept.append_array(halves[1])
	return false


## The full key: every input of the cut, the triangles and the image's alpha included.
static func _cache_key(mesh_xf: Transform3D, shape_xf: Transform3D, look: Look,
		source: PackedVector3Array) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes([CACHE_VERSION, PIECE, SOLID, mesh_xf, shape_xf,
		look.signature()]))
	hashing.update(source.to_byte_array())
	hashing.update(look.alpha_bytes)
	return hashing.finish().hex_encode().substr(0, 32)


## The quick key: the mesh (path and sizes, [method TrimeshCache.mesh_signature]), the image
## (path and size), the projection and the transforms; empty when the material reads no image.
static func _quick_key(mesh: Mesh, material: ShaderMaterial, mesh_xf: Transform3D,
		shape_xf: Transform3D) -> String:
	if material == null:
		return ""
	var texture := material.get_shader_parameter("tex_image") as Texture2D
	if texture == null:
		return ""
	var projection := [material.get_shader_parameter("tex_pos"),
		material.get_shader_parameter("tex_rot"), material.get_shader_parameter("tex_k"),
		material.get_shader_parameter("tex_world"), material.get_shader_parameter("img_scale"),
		material.get_shader_parameter("img_size")]
	var bytes := var_to_bytes([QUICK_VERSION, CACHE_VERSION, PIECE, SOLID,
		TrimeshCache.mesh_signature(mesh), texture.resource_path, texture.get_size(),
		projection, mesh_xf, shape_xf])
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return QUICK_PREFIX + hashing.finish().hex_encode().substr(0, 32)


static func _load_quick(quick: String) -> ConcavePolygonShape3D:
	for dir: String in [SHIPPED_DIR, USER_DIR]:
		var path := "%s/%s.res" % [dir, quick]
		if ResourceLoader.exists(path):
			var shape := load(path) as ConcavePolygonShape3D
			if shape != null:
				shape.backface_collision = true
				return shape
	return null


static func _store_quick(quick: String, shape: ConcavePolygonShape3D) -> void:
	var dir := SHIPPED_DIR if OS.has_feature("editor") else USER_DIR
	var path := "%s/%s.res" % [dir, quick]
	DirAccess.make_dir_recursive_absolute(dir)
	var err := ResourceSaver.save(shape, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_warning("SeeThroughCollision: could not cache %s (%s)" % [path, error_string(err)])


static func _store(key: String, faces: PackedVector3Array) -> void:
	# The editor binary may write into the game folder; an exported game may not.
	var dir := SHIPPED_DIR if OS.has_feature("editor") else USER_DIR
	var path := "%s/%s.res" % [dir, key]
	DirAccess.make_dir_recursive_absolute(dir)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var err := ResourceSaver.save(shape, path)
	if err != OK:
		push_warning("SeeThroughCollision: could not cache %s (%s)" % [path, error_string(err)])

## A material's image projection and its alpha, read the way chickbry_look.gdshaderinc reads
## them (cb_tex_point, cb_tex_image4, cb_img_fetch, cb_mirror_wrap), in Chickbry's axes
## (Godot's with z flipped).
class Look:
	extends RefCounted

	var tex_pos: Vector3
	var tex_rot: Basis
	var tex_rot_t: Basis
	var tex_k: float
	var tex_world: bool
	var img_scale: float
	var width: int
	var height: int
	## One byte of alpha per texel, row by row.
	var alpha_bytes: PackedByteArray

	static func from_material(material: ShaderMaterial) -> Look:
		if material == null:
			return null
		var texture := material.get_shader_parameter("tex_image") as Texture2D
		if texture == null:
			return null
		var image := texture.get_image()
		if image == null or image.is_empty():
			push_warning("SeeThroughCollision: the see-through image could not be read")
			return null
		image = image.duplicate() as Image
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		var look := Look.new()
		look.tex_pos = material.get_shader_parameter("tex_pos")
		look.tex_rot = material.get_shader_parameter("tex_rot")
		look.tex_rot_t = look.tex_rot.transposed()
		look.tex_k = float(material.get_shader_parameter("tex_k"))
		look.tex_world = bool(material.get_shader_parameter("tex_world"))
		look.img_scale = float(material.get_shader_parameter("img_scale"))
		var size: Vector2 = material.get_shader_parameter("img_size")
		look.width = int(size.x)
		look.height = int(size.y)
		if look.width != image.get_width() or look.height != image.get_height():
			image.resize(look.width, look.height, Image.INTERPOLATE_NEAREST)
		var rgba := image.get_data()
		look.alpha_bytes.resize(look.width * look.height)
		for i: int in look.alpha_bytes.size():
			look.alpha_bytes[i] = rgba[i * 4 + 3]
		return look

	func signature() -> Array:
		return [tex_pos, tex_rot, tex_k, tex_world, img_scale, width, height]

	## The drawn alpha (0..1) at Godot world point [param point] with surface normal
	## [param normal].
	func alpha(point: Vector3, normal: Vector3) -> float:
		var p := Vector3(point.x, point.y, -point.z)
		var n := Vector3(normal.x, normal.y, -normal.z)
		var q := p if tex_world else (tex_rot_t * (p - tex_pos)) * tex_k
		q *= img_scale
		if tex_world:
			return _fetch(q.x, -q.z)
		var l := tex_rot_t * n
		var wx := pow(absf(l.x), 4.0)
		var wy := pow(absf(l.y), 4.0)
		var wz := pow(absf(l.z), 4.0)
		var sum := wx + wy + wz + 1e-12
		var c := 0.0
		if wx > 1e-6:
			c += _fetch(q.z, -q.y) * wx
		if wy > 1e-6:
			c += _fetch(q.x, -q.z) * wy
		if wz > 1e-6:
			c += _fetch(q.x, -q.y) * wz
		return clampf(c / sum, 0.0, 1.0)

	func _fetch(u: float, v: float) -> float:
		u = _mirror_wrap(u + width / 2.0, float(width)) - 0.5
		v = _mirror_wrap(v + height / 2.0, float(height)) - 0.5
		var x0 := clampi(floori(u), 0, width - 1)
		var y0 := clampi(floori(v), 0, height - 1)
		var x1 := mini(x0 + 1, width - 1)
		var y1 := mini(y0 + 1, height - 1)
		var fx := clampf(u - x0, 0.0, 1.0)
		var fy := clampf(v - y0, 0.0, 1.0)
		var top := lerpf(alpha_bytes[y0 * width + x0], alpha_bytes[y0 * width + x1], fx)
		var bottom := lerpf(alpha_bytes[y1 * width + x0], alpha_bytes[y1 * width + x1], fx)
		return lerpf(top, bottom, fy) / 255.0

	static func _mirror_wrap(x: float, n: float) -> float:
		var period := 2.0 * n
		x = x - period * floorf(x / period)
		return period - x - 1e-4 if x >= n else x
