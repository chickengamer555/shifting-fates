class_name TubeCollision
extends RefCounted
## Makes the tube branches of a spiky model ([SliverCollision]) solid and covers their open
## ends.
##
## Once its spines are gone, level 5's cactus is 8 open-ended tubes (trunk and branches). Its
## triangle collision is a hollow shell: the rider got inside the trunk through its open top
## (14 m under the plant's top, held there 2.3 s with W held) and when a grind along a branch
## ended inside the trunk (2.9 s). User 2026-11-29: "for loose ends just give it a cover top
## and make it so you cant go inside".
## [br]A piece of the model's collision whose open edges make exactly two closed loops is a
## tube. It is cut into [constant SLICE] m slices along its length (the shortest way over its
## edges from one end loop; each triangle cut at the slice boundaries) and each slice becomes a
## convex hull: solid, so a body inside is pushed out, and the shell's triangles are dropped.
## Each end loop gets a cover: a convex slab and a drawn fan in the art's material
## ([constant COVER_NAME]). Pieces that are not tubes keep their triangles.
## [br]The top [constant OpenTopCaps.TOP_BAND] m of the model (plus [constant POCKET]) is left
## as it was: that is where [OpenTopCaps] lids an open top, under a lid of its own.

const COVER_NAME := "TubeCover"
const FILL_NAME := "TubeFill"
## Vertex weld (1 / metres).
const WELD := 1000.0
## Cover thickness (m), into the tube from its end loop.
const THICKNESS := 0.4
## Extra depth (m) under [OpenTopCaps]' top band also left as it was.
const POCKET := 1.0
## Length (m) of each solid slice along a tube (a bend of radius r overfills by SLICE² / 8r).
const SLICE := 1.5
## A band thinner than this (m) every way off its own plane is not a solid: left as triangles.
const MIN_DEPTH := 0.02
const MESH_PROPERTY := &"mesh"
## Kept with [SliverCollision]'s results (same folders), prefixed.
const CACHE_PREFIX := "tube_"
const CACHE_VERSION := 1
const FILLS_META := &"fills"
const COVERS_META := &"covers"
const INWARD_META := &"inward"
const REST_META := &"rest"

## Worked-out tubes by cache key: the result resource, with its convex shapes made once
## ([constant FILLS_META] turned into shapes, under "shapes").
static var _results: Dictionary[String, Resource] = {}


## Fills the tubes of the collision on [param holder] (a model's triangle shape, its body
## under [param level], not yet in the tree or in it). Returns how many tubes were filled.
static func apply(holder: CollisionShape3D, level: Node) -> int:
	var concave := holder.shape as ConcavePolygonShape3D
	var body := holder.get_parent() as CollisionObject3D
	if concave == null or body == null or body.has_node(NodePath(FILL_NAME + "0")):
		return 0
	var to_level := _transform_in(level, holder)
	var drawn := _drawn(body, holder.get(MESH_PROPERTY) as Mesh)
	var top := -INF
	if drawn != null:
		top = (_transform_in(level, drawn) * drawn.get_aabb()).end.y
	var band_floor := top - OpenTopCaps.TOP_BAND - POCKET
	var result := _result(holder.get(MESH_PROPERTY) as Mesh, concave, to_level, band_floor)
	var fills: Array = result.get_meta(FILLS_META, [])
	if fills.is_empty():
		return 0
	var shapes: Array = result.get_meta(&"shapes")
	for i in shapes.size():
		var piece := CollisionShape3D.new()
		piece.name = FILL_NAME + str(i)
		piece.shape = shapes[i]
		piece.transform = holder.transform
		body.add_child(piece)
	var covers: Array = result.get_meta(COVERS_META, [])
	var inward: Array = result.get_meta(INWARD_META, [])
	for i in covers.size():
		_add_cover(body, holder.transform, drawn, covers[i], inward[i], i)
	var rest: PackedVector3Array = result.get_meta(REST_META, PackedVector3Array())
	if rest.is_empty():
		holder.disabled = true
	else:
		var shell := ConcavePolygonShape3D.new()
		shell.set_faces(rest)
		shell.backface_collision = concave.backface_collision
		holder.shape = shell
	return shapes.size()


## The worked-out tubes of [param mesh]'s collision [param concave] standing at
## [param to_level] with [param band_floor]: from memory, from disk, or worked out now.
static func _result(mesh: Mesh, concave: ConcavePolygonShape3D, to_level: Transform3D,
		band_floor: float) -> Resource:
	var key := ""
	if mesh != null and not mesh.resource_path.is_empty():
		var hashing := HashingContext.new()
		hashing.start(HashingContext.HASH_SHA256)
		hashing.update(var_to_bytes([CACHE_VERSION, SLICE, POCKET, THICKNESS, WELD, to_level,
			snappedf(band_floor, 0.001), TrimeshCache.mesh_signature(mesh),
			concave.get_faces().size()]))
		key = CACHE_PREFIX + hashing.finish().hex_encode().substr(0, 32)
	if not key.is_empty() and _results.has(key):
		return _results[key]
	var result: Resource = null
	if not key.is_empty():
		for dir: String in [SliverCollision.SHIPPED_DIR, SliverCollision.USER_DIR]:
			var path := "%s/%s.res" % [dir, key]
			if ResourceLoader.exists(path):
				var loaded := load(path)
				if loaded != null and TrimeshCache.still_fresh(mesh, _as_marker(loaded)):
					result = loaded
					break
	if result == null:
		var tubes := Tubes.new(concave.get_faces())
		tubes.band_floor = band_floor
		tubes.to_level = to_level
		tubes.find()
		result = Resource.new()
		result.set_meta(FILLS_META, tubes.fills)
		result.set_meta(COVERS_META, tubes.covers)
		result.set_meta(INWARD_META, tubes.cover_inward)
		result.set_meta(REST_META, tubes.rest)
		if not key.is_empty():
			if mesh != null:
				var source := ConcavePolygonShape3D.new()
				TrimeshCache.mark_source(mesh, source)
				result.set_meta(TrimeshCache.SOURCE_META,
					source.get_meta(TrimeshCache.SOURCE_META, ""))
			_store(key, result)
	var shapes: Array = []
	for hull: PackedVector3Array in result.get_meta(FILLS_META, []):
		var convex := ConvexPolygonShape3D.new()
		convex.points = hull
		shapes.append(convex)
	result.set_meta(&"shapes", shapes)
	if not key.is_empty():
		_results[key] = result
	return result


## A shape carrying [param loaded]'s source MD5, for [method TrimeshCache.still_fresh].
static func _as_marker(loaded: Resource) -> Shape3D:
	var marker := ConcavePolygonShape3D.new()
	marker.set_meta(TrimeshCache.SOURCE_META, loaded.get_meta(TrimeshCache.SOURCE_META, ""))
	return marker


static func _store(key: String, result: Resource) -> void:
	# The editor binary may write into the game folder; an exported game may not.
	var dir := SliverCollision.SHIPPED_DIR if OS.has_feature("editor") \
		else SliverCollision.USER_DIR
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.res" % [dir, key]
	var err := ResourceSaver.save(result, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_warning("TubeCollision: could not cache %s (%s)" % [path, error_string(err)])


## The art mesh [param body] draws [param mesh] with.
static func _drawn(body: Node, mesh: Mesh) -> MeshInstance3D:
	for child: Node in body.get_children():
		var drawn := child as MeshInstance3D
		if drawn != null and drawn.mesh == mesh:
			return drawn
	return null


## [param node]'s transform in [param level]'s own space (wherever the level stands).
static func _transform_in(level: Node, node: Node3D) -> Transform3D:
	var xf := node.transform
	var up := node.get_parent()
	while up != null and up != level:
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf


static func _add_cover(body: Node, xf: Transform3D, drawn: MeshInstance3D,
		loop: PackedVector3Array, inward: Vector3, index: int) -> void:
	var centre := Vector3.ZERO
	for p in loop:
		centre += p
	centre /= float(loop.size())
	var slab := PackedVector3Array()
	for p in loop:
		slab.append(p)
		slab.append(p + inward * THICKNESS)
	var holder := CollisionShape3D.new()
	holder.name = COVER_NAME + "Shape" + str(index)
	var convex := ConvexPolygonShape3D.new()
	convex.points = slab
	holder.shape = convex
	holder.transform = xf
	body.add_child(holder)
	if drawn == null:
		return
	var fan := SurfaceTool.new()
	fan.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in loop.size():
		var a := loop[i]
		var b := loop[(i + 1) % loop.size()]
		for corner: Vector3 in [centre, a, b, centre, b, a]:
			fan.set_normal(-inward)
			fan.add_vertex(corner)
	var lid := MeshInstance3D.new()
	lid.name = COVER_NAME + str(index)
	lid.mesh = fan.commit()
	lid.material_override = drawn.material_override
	lid.transform = xf
	body.add_child(lid)


## The tubes of a triangle list (in its shape's own space): their convex bands, end loops and
## the triangles left as they were.
class Tubes:
	extends RefCounted

	## As [constant TubeCollision.WELD] and [constant TubeCollision.MIN_DEPTH].
	const WELD_SCALE := 1000.0
	const SOLID_DEPTH := 0.02
	## As [constant TubeCollision.SLICE].
	const SLICE := 1.5

	## Corners above this level height stay as they were (see [constant POCKET]).
	var band_floor: float = INF
	## The shape's space to the level's (for heights).
	var to_level: Transform3D = Transform3D.IDENTITY
	## Point sets of the convex bands.
	var fills: Array[PackedVector3Array] = []
	## End loops to cover, and the way into the tube from each.
	var covers: Array[PackedVector3Array] = []
	var cover_inward: Array[Vector3] = []
	## Triangles kept as triangles.
	var rest: PackedVector3Array = PackedVector3Array()

	var _faces: PackedVector3Array
	var _verts: PackedVector3Array = PackedVector3Array()
	var _corners: PackedInt32Array = PackedInt32Array()
	var _links: Array[PackedInt32Array] = []

	func _init(faces: PackedVector3Array) -> void:
		_faces = faces
		var ids: Dictionary[Vector3i, int] = {}
		for p in faces:
			var key := Vector3i((p * WELD_SCALE).round())
			if not ids.has(key):
				ids[key] = _verts.size()
				_verts.append(p)
			_corners.append(ids[key])
		_links.resize(_verts.size())
		for i in _verts.size():
			_links[i] = PackedInt32Array()
		for t in _corners.size() / 3:
			for k in 3:
				var a := _corners[t * 3 + k]
				var b := _corners[t * 3 + (k + 1) % 3]
				var from_a := _links[a]
				if not from_a.has(b):
					from_a.append(b)
					_links[a] = from_a
					var from_b := _links[b]
					from_b.append(a)
					_links[b] = from_b

	## Works out the bands, covers and rest; returns how many tubes were found.
	func find() -> int:
		var tri_count := _corners.size() / 3
		# Pieces: triangles joined through shared corners.
		var piece_of := PackedInt32Array()
		piece_of.resize(_verts.size())
		piece_of.fill(-1)
		var pieces: Array[PackedInt32Array] = []
		for v in _verts.size():
			if piece_of[v] >= 0:
				continue
			var members := PackedInt32Array([v])
			piece_of[v] = pieces.size()
			var i := 0
			while i < members.size():
				for n in _links[members[i]]:
					if piece_of[n] < 0:
						piece_of[n] = pieces.size()
						members.append(n)
				i += 1
			pieces.append(members)
		var tris_of: Array[PackedInt32Array] = []
		tris_of.resize(pieces.size())
		for i in pieces.size():
			tris_of[i] = PackedInt32Array()
		for t in tri_count:
			var own := tris_of[piece_of[_corners[t * 3]]]
			own.append(t)
			tris_of[piece_of[_corners[t * 3]]] = own
		var tubes := 0
		for i in pieces.size():
			if _fill_tube(tris_of[i]):
				tubes += 1
			else:
				_keep(tris_of[i])
		return tubes

	func _keep(tris: PackedInt32Array) -> void:
		for t in tris:
			for k in 3:
				rest.append(_faces[t * 3 + k])

	func _high(v: int) -> bool:
		return (to_level * _verts[v]).y > band_floor

	## Fills the piece of triangles [param tris] if it is a tube; false if it is not.
	func _fill_tube(tris: PackedInt32Array) -> bool:
		var uses: Dictionary[Vector2i, int] = {}
		for t in tris:
			for k in 3:
				var a := _corners[t * 3 + k]
				var b := _corners[t * 3 + (k + 1) % 3]
				var edge := Vector2i(mini(a, b), maxi(a, b))
				uses[edge] = uses.get(edge, 0) + 1
		var border: Dictionary[int, PackedInt32Array] = {}
		for edge: Vector2i in uses:
			if uses[edge] != 1:
				continue
			for pair: Vector2i in [edge, Vector2i(edge.y, edge.x)]:
				var list: PackedInt32Array = border.get(pair.x, PackedInt32Array())
				list.append(pair.y)
				border[pair.x] = list
		var loops: Array[PackedInt32Array] = []
		var used: Dictionary[int, bool] = {}
		for start: int in border:
			if border[start].size() != 2:
				return false
			if used.has(start):
				continue
			var loop := _walk(start, border, used)
			if loop.size() < 3:
				return false
			loops.append(loop)
		if loops.size() != 2:
			return false
		# How far along the tube each corner is: the shortest way over its edges from the first
		# loop. Strands are long thin triangles, so bands of whole triangles would bridge bends:
		# each triangle is cut at whole slices of that distance instead.
		var along := _distances(loops[0])
		var length := 0.0
		for v: int in along:
			length = maxf(length, along[v])
		if length <= 0.0:
			return false
		var slices := maxi(1, ceili(length / SLICE))
		var slice_points: Array[PackedVector3Array] = []
		var slice_high: Array[bool] = []
		slice_points.resize(slices)
		slice_high.resize(slices)
		for k in slices:
			slice_points[k] = PackedVector3Array()
			slice_high[k] = false
		for t in tris:
			var corners := PackedInt32Array([_corners[t * 3], _corners[t * 3 + 1],
				_corners[t * 3 + 2]])
			var lo := minf(along[corners[0]], minf(along[corners[1]], along[corners[2]]))
			var hi := maxf(along[corners[0]], maxf(along[corners[1]], along[corners[2]]))
			for k in range(mini(floori(lo / SLICE), slices - 1),
					mini(floori(hi / SLICE), slices - 1) + 1):
				var cut := _clip(corners, along, k * SLICE, (k + 1) * SLICE)
				var list := slice_points[k]
				list.append_array(cut)
				slice_points[k] = list
				for p in cut:
					if (to_level * p).y > band_floor:
						slice_high[k] = true
		var solid: Array[bool] = []
		solid.resize(slices)
		for k in slices:
			solid[k] = not slice_high[k] and _is_solid(slice_points[k])
			if solid[k]:
				fills.append(slice_points[k])
		for t in tris:
			var lo := INF
			var hi := -INF
			for c in 3:
				lo = minf(lo, along[_corners[t * 3 + c]])
				hi = maxf(hi, along[_corners[t * 3 + c]])
			for k in range(mini(floori(lo / SLICE), slices - 1),
					mini(floori(hi / SLICE), slices - 1) + 1):
				if not solid[k]:
					_keep(PackedInt32Array([t]))
					break
		for end in 2:
			var loop := loops[end]
			var high := false
			var points := PackedVector3Array()
			var centre := Vector3.ZERO
			for v in loop:
				high = high or _high(v)
				points.append(_verts[v])
				centre += _verts[v]
			centre /= float(loop.size())
			var slice := 0 if end == 0 else slices - 1
			if high or not solid[slice]:
				continue
			var inward := _middle(slice_points[slice]) - centre
			if inward.is_zero_approx():
				continue
			covers.append(points)
			cover_inward.append(inward.normalized())
		return true

	## Shortest distance over the mesh's edges from the corners [param start] to every corner
	## joined to them.
	func _distances(start: PackedInt32Array) -> Dictionary[int, float]:
		var best: Dictionary[int, float] = {}
		var done: Dictionary[int, bool] = {}
		for v in start:
			best[v] = 0.0
		while true:
			var next := -1
			for v: int in best:
				if not done.has(v) and (next < 0 or best[v] < best[next]):
					next = v
			if next < 0:
				break
			done[next] = true
			for n in _links[next]:
				var d := best[next] + _verts[next].distance_to(_verts[n])
				if not best.has(n) or d < best[n]:
					best[n] = d
		return best

	## The part of triangle [param corners] whose distance along (interpolated from
	## [param along] at its corners) lies between [param from] and [param to], as points.
	func _clip(corners: PackedInt32Array, along: Dictionary[int, float], from: float,
			to: float) -> PackedVector3Array:
		var points := PackedVector3Array()
		var values := PackedFloat32Array()
		for c in corners:
			points.append(_verts[c])
			values.append(along[c])
		for side in 2:
			var limit := from if side == 0 else to
			var sign := 1.0 if side == 0 else -1.0
			var kept_points := PackedVector3Array()
			var kept_values := PackedFloat32Array()
			for i in points.size():
				var j := (i + 1) % points.size()
				var vi := (values[i] - limit) * sign
				var vj := (values[j] - limit) * sign
				if vi >= 0.0:
					kept_points.append(points[i])
					kept_values.append(values[i])
				if (vi >= 0.0) != (vj >= 0.0):
					var t := vi / (vi - vj)
					kept_points.append(points[i].lerp(points[j], t))
					kept_values.append(lerpf(values[i], values[j], t))
			points = kept_points
			values = kept_values
			if points.is_empty():
				break
		return points

	static func _walk(start: int, border: Dictionary[int, PackedInt32Array],
			used: Dictionary[int, bool]) -> PackedInt32Array:
		var loop := PackedInt32Array([start])
		used[start] = true
		var previous := -1
		var current := start
		while true:
			var next := -1
			for candidate in border[current]:
				if candidate != previous and (candidate == start or not used.has(candidate)):
					next = candidate
					break
			if next < 0:
				return PackedInt32Array()
			if next == start:
				return loop
			used[next] = true
			loop.append(next)
			previous = current
			current = next
		return PackedInt32Array()

	static func _middle(points: PackedVector3Array) -> Vector3:
		var sum := Vector3.ZERO
		for p in points:
			sum += p
		return sum / float(maxi(points.size(), 1))

	## True when [param points] span a volume (not all within [constant MIN_DEPTH] of a plane).
	static func _is_solid(points: PackedVector3Array) -> bool:
		if points.size() < 4:
			return false
		var a := points[0]
		var b := a
		for p in points:
			if p.distance_squared_to(a) > b.distance_squared_to(a):
				b = p
		var c := a
		var best := 0.0
		for p in points:
			var area := (b - a).cross(p - a).length_squared()
			if area > best:
				best = area
				c = p
		var normal := (b - a).cross(c - a)
		if normal.is_zero_approx():
			return false
		normal = normal.normalized()
		for p in points:
			if absf((p - a).dot(normal)) > SOLID_DEPTH:
				return true
		return false
