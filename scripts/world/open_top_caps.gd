class_name OpenTopCaps
extends RefCounted
## Closes open-topped tubes in the level art with a solid, drawn lid. A model whose open end
## points up (level 5's cactus is the same model twice, one flipped, so its trunk's open base
## became an open top) lets the rider fall down inside it (user: "can fall into the catucs
## thing from the top"). For each solid art mesh, the open rims (mesh edges used by one
## triangle only) near the mesh's top are chained into loops; a loop that is closed, wide
## enough and lies roughly flat gets a lid: a convex collision slab and a drawn fan in the
## art's own material, named TopCap. Applied when the level loads; the art is never edited.

## Only rims within this many metres of a mesh's top are looked at.
const TOP_BAND := 3.0
## Rims narrower than this (m across) are left open (small details, not something to fall in).
const MIN_WIDTH := 1.5
## A rim whose points spread more than this share of its width up and down isn't flat.
const MAX_TILT_SHARE := 0.35
## Lid collision thickness (m), going down from the rim.
const THICKNESS := 0.4
## Position snap (m) used to match the same vertex across triangles.
const SNAP := 0.001
const CAP_NAME := "TopCap"
## A mesh must reach at least this far (m) down from its top to be a tube (flat sheets such
## as ground and water planes have an outline that looks like a rim).
const MIN_DEPTH := 2.0 * TOP_BAND
## Chickbry art kinds that are never tubes (and are big: skipping them keeps loads fast).
const KIND_META := &"chickbry_kind"
const SKIPPED_KINDS: Array[String] = ["terrain", "ground_plane"]
## Meta on an art mesh holding its rims, found ahead by [method precompute].
const RIMS_META := &"open_top_rims"


## Adds lids to the open-topped solid meshes under [param art]; returns the lids drawn. A mesh
## whose rims [method precompute] already found (on a worker thread, while the level was
## built ahead) uses those; any other is worked out here.
static func apply(art: Node) -> Array[MeshInstance3D]:
	var lids: Array[MeshInstance3D] = []
	if art == null:
		return lids
	for node: Node in art.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not is_candidate(mesh, mesh.global_transform):
			continue
		var body := mesh.get_parent() as CollisionObject3D
		var rims: Array[PackedVector3Array] = []
		if mesh.has_meta(RIMS_META):
			rims.assign(mesh.get_meta(RIMS_META))
			mesh.remove_meta(RIMS_META)
		else:
			rims = top_rims(mesh)
		for loop in rims:
			lids.append(_add_lid(body, mesh, loop))
	return lids


## True when [param mesh] (drawn at [param xf]) could be an open-topped tube worth looking at.
static func is_candidate(mesh: MeshInstance3D, xf: Transform3D) -> bool:
	var body := mesh.get_parent() as CollisionObject3D
	if body == null or body.collision_layer == 0 or mesh.mesh == null:
		return false
	if SKIPPED_KINDS.has(String(body.get_meta(KIND_META, ""))):
		return false
	return mesh.get_aabb().size.y * xf.basis.get_scale().y >= MIN_DEPTH


## Starts finding the rims of every candidate mesh under [param level] (not yet in the tree,
## its root where it will stand in its world) on worker threads, from the triangles of each
## mesh's art collision (already built: [TrimeshCache]). Returns a job for [method finish].
static func precompute(level: Node) -> Dictionary:
	var jobs: Array = []
	for node: Node in level.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var xf := _transform_in(level, mesh)
		if not is_candidate(mesh, xf):
			continue
		var faces := _collision_faces(mesh)
		if faces.is_empty():
			continue
		# [mesh, faces, transform, aabb, result]: each task writes only its own result array.
		var result: Array[PackedVector3Array] = []
		jobs.append([mesh, faces, xf, mesh.get_aabb(), result])
	var task := -1
	if not jobs.is_empty():
		task = WorkerThreadPool.add_group_task(func(i: int) -> void:
			var job: Array = jobs[i]
			(job[4] as Array).assign(rims_of(job[1], job[2], job[3])), jobs.size(), -1, true,
			"OpenTopCaps rims")
	return {"task": task, "jobs": jobs}


## True once the rims [param job] ([method precompute]) looks for are found.
static func is_done(job: Dictionary) -> bool:
	var task: int = job.get("task", -1)
	return task < 0 or WorkerThreadPool.is_group_task_completed(task)


## Waits for [param job] and stores each mesh's rims on it, for [method apply].
static func finish(job: Dictionary) -> void:
	var task: int = job.get("task", -1)
	if task < 0:
		return
	WorkerThreadPool.wait_for_group_task_completion(task)
	job["task"] = -1
	for entry: Array in job["jobs"]:
		var mesh := entry[0] as MeshInstance3D
		if is_instance_valid(mesh):
			mesh.set_meta(RIMS_META, entry[4])


## [param node]'s transform in its level's world, before the level is in the tree.
static func _transform_in(level: Node, node: Node3D) -> Transform3D:
	var xf := node.transform
	var up := node.get_parent()
	while up != null:
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		if up == level:
			break
		up = up.get_parent()
	return xf


## The triangles of [param mesh]'s art collision, in its body's space as the mesh draws them;
## empty when it has none of its own.
static func _collision_faces(mesh: MeshInstance3D) -> PackedVector3Array:
	var body := mesh.get_parent()
	for child: Node in body.get_children():
		var holder := child as CollisionShape3D
		if holder == null or holder.get(&"mesh") != mesh.mesh:
			continue
		var shape := holder.shape as ConcavePolygonShape3D
		if shape == null or not holder.transform.is_equal_approx(mesh.transform):
			return PackedVector3Array()
		return shape.get_faces()
	return PackedVector3Array()


## Open rims (world points, in order) near the top of [param mesh] that are worth a lid.
static func top_rims(mesh: MeshInstance3D) -> Array[PackedVector3Array]:
	return rims_of(mesh.mesh.get_faces(), mesh.global_transform, mesh.get_aabb())


## Open rims (points in [param xf]'s space, in order) of the triangles [param faces] (in the
## mesh's own space, bounded by [param aabb]) near their top that are worth a lid. Touches no
## node: safe on a worker thread.
static func rims_of(faces: PackedVector3Array, xf: Transform3D,
		aabb: AABB) -> Array[PackedVector3Array]:
	var rims: Array[PackedVector3Array] = []
	var band_floor := (xf * aabb).end.y - TOP_BAND
	# World height of a local point, cheap: only this is worked out for every triangle.
	var height_row := Vector3(xf.basis.x.y, xf.basis.y.y, xf.basis.z.y)
	var lift := xf.origin.y
	# Vertices of the top band's triangles get ids; each triangle counts once (Chickbry
	# models are double-sided: every triangle is stored twice); edges are id pairs.
	var ids: Dictionary[Vector3i, int] = {}
	var points := PackedVector3Array()
	var seen_tris: Dictionary[Vector3i, bool] = {}
	var edge_count: Dictionary[Vector2i, int] = {}
	for t in range(0, faces.size() - 2, 3):
		if maxf(height_row.dot(faces[t]), maxf(height_row.dot(faces[t + 1]),
				height_row.dot(faces[t + 2]))) + lift < band_floor:
			continue
		var tri := PackedInt32Array()
		for corner in 3:
			var world := xf * faces[t + corner]
			var key := Vector3i((world / SNAP).round())
			if not ids.has(key):
				ids[key] = points.size()
				points.append(world)
			tri.append(ids[key])
		if tri[0] == tri[1] or tri[1] == tri[2] or tri[0] == tri[2]:
			continue
		var sorted_tri := tri.duplicate()
		sorted_tri.sort()
		var tri_key := Vector3i(sorted_tri[0], sorted_tri[1], sorted_tri[2])
		if seen_tris.has(tri_key):
			continue
		seen_tris[tri_key] = true
		for i in 3:
			var a := tri[i]
			var b := tri[(i + 1) % 3]
			var edge := Vector2i(mini(a, b), maxi(a, b))
			edge_count[edge] = edge_count.get(edge, 0) + 1
	# Boundary edges (used once), as neighbour lists, only those up in the top band.
	var neighbours: Dictionary[int, PackedInt32Array] = {}
	for edge: Vector2i in edge_count:
		if edge_count[edge] != 1:
			continue
		if points[edge.x].y < band_floor or points[edge.y].y < band_floor:
			continue
		for pair: Vector2i in [edge, Vector2i(edge.y, edge.x)]:
			var list: PackedInt32Array = neighbours.get(pair.x, PackedInt32Array())
			list.append(pair.y)
			neighbours[pair.x] = list
	var used: Dictionary[int, bool] = {}
	for start: int in neighbours:
		if used.has(start):
			continue
		var loop := _walk(start, neighbours, used)
		if loop.is_empty():
			continue
		var rim := PackedVector3Array()
		for id in loop:
			rim.append(points[id])
		if _worth_a_lid(rim):
			rims.append(rim)
	return rims


## Follows boundary edges from [param start] round to it again; empty if the chain is open.
static func _walk(start: int, neighbours: Dictionary[int, PackedInt32Array],
		used: Dictionary[int, bool]) -> PackedInt32Array:
	var loop := PackedInt32Array([start])
	used[start] = true
	var previous := -1
	var current := start
	while true:
		var next := -1
		for candidate in neighbours[current]:
			if candidate != previous and (candidate == start or not used.has(candidate)):
				next = candidate
				break
		if next < 0:
			return PackedInt32Array()
		if next == start:
			return loop if loop.size() >= 3 else PackedInt32Array()
		used[next] = true
		loop.append(next)
		previous = current
		current = next
	return PackedInt32Array()


static func _worth_a_lid(rim: PackedVector3Array) -> bool:
	var low := Vector3.INF
	var high := -Vector3.INF
	for p in rim:
		low = low.min(p)
		high = high.max(p)
	var width := minf(high.x - low.x, high.z - low.z)
	return width >= MIN_WIDTH and high.y - low.y <= MAX_TILT_SHARE * maxf(width, 0.001)


static func _add_lid(body: CollisionObject3D, art_mesh: MeshInstance3D,
		rim: PackedVector3Array) -> MeshInstance3D:
	var centre := Vector3.ZERO
	for p in rim:
		centre += p
	centre /= float(rim.size())
	var to_body := body.global_transform.affine_inverse()
	# Collision: the rim and the same points a slab's thickness lower, as one convex hull.
	var hull := PackedVector3Array()
	for p in rim:
		hull.append(to_body * p)
		hull.append(to_body * (p + Vector3.DOWN * THICKNESS))
	var slab := ConvexPolygonShape3D.new()
	slab.points = hull
	var shape := CollisionShape3D.new()
	shape.name = CAP_NAME + "Shape"
	shape.shape = slab
	body.add_child(shape)
	# Drawn: a fan from the centre to the rim, both faces, in the art's own material.
	var fan := SurfaceTool.new()
	fan.begin(Mesh.PRIMITIVE_TRIANGLES)
	var local_centre := to_body * centre
	for i in rim.size():
		var a := to_body * rim[i]
		var b := to_body * rim[(i + 1) % rim.size()]
		for corner: Vector3 in [local_centre, a, b, local_centre, b, a]:
			fan.set_normal(Vector3.UP)
			fan.add_vertex(corner)
	var lid := MeshInstance3D.new()
	lid.name = CAP_NAME
	lid.mesh = fan.commit()
	lid.material_override = art_mesh.material_override
	body.add_child(lid)
	return lid
