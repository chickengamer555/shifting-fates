class_name SliverCollision
extends RefCounted
## Drops the slivers (spines, leaves, fringe) from imported models' collision, keeping their
## solid parts.
##
## The Chickbry export gives an object its own triangles as collision ([TrimeshCache]). Some
## models are mostly tiny loose cards: level 5's cactus ("suagraro", user 2026-11-29: "the
## collisions of the sea weed thing is absolutely horrendous") is 8 tube branches (644
## triangles) wrapped in 3513 detached spines, each an open fan 0.5-1.1 m long and 0.13 m
## thin (22918 triangles, 97% of its collision). Measured with the real skater and real keys:
## of 12 drops onto its branches (W held) 2 stuck wedged between spines and branch (floor and
## wall at once, speed 0) for 3.1-3.3 s; falling past the plant the grind caught it on spine
## edges (870 grind tracks, 1033 m of them) at 4 m/s from up to 46 m/s. Level 7's Elephant
## Foot trees are the same kind of model (13,900 loose leaves: 44114 -> ~3600 triangles).
## [br]Here each model's collision triangles are welded into connected pieces (by vertex
## position); a piece is a sliver when it is open (has an edge only one of its triangles
## uses: a card, not a closed solid) and fits in [constant MAX_SIZE] m every way. A model
## with at least [constant MIN_SLIVERS] slivers gets a collision without them: what is left
## is the drawn solid (trunk, branches), made solid by [TubeCollision]. Models with only a few
## small parts (a rail's posts, a face's details) keep everything. The art scene is never
## edited, so a re-export keeps the rule; names play no part.
## [br]The result is kept per mesh in memory and on disk ([constant SHIPPED_DIR], written when
## running from the editor binary, so it ships with the game; else [constant USER_DIR]),
## keyed like [TrimeshCache] (the mesh's path and sizes, its source file's MD5 checked in the
## editor). [method apply] runs from [method TrimeshCache.prepare] once a level's shapes are
## in, before the level is built in the physics engine.

## Art kinds whose collision is looked at (imported models).
const KINDS: Array[String] = ["model"]
const KIND_META := &"chickbry_kind"
## A loose piece no bigger than this (m) every way is a sliver.
const MAX_SIZE := 1.5
## A model needs at least this many slivers to lose them.
const MIN_SLIVERS := 50
## Meshes with fewer triangles than this can't hold [constant MIN_SLIVERS] slivers: skipped.
const MIN_TRIANGLES := 2 * MIN_SLIVERS
## Vertex weld (1 / metres): corners this close are the same point.
const WELD := 1000.0
const MESH_PROPERTY := &"mesh"
const SHIPPED_DIR := "res://data/sliver_collision"
const USER_DIR := "user://sliver_collision"
const CACHE_VERSION := 1
## Metadata on a cached shape: the model has no slivers to drop (its own shape is kept).
const UNCHANGED_META := &"sliver_unchanged"
## Metadata on a shape node given its solid shape: that shape's instance id.
const DONE_META := &"sliver_done"

## The shape each mesh's model collides with: its solid shape, or the shape it came with.
static var _solid: Dictionary[Mesh, Shape3D] = {}


## Gives every imported model under [param root] with at least [constant MIN_SLIVERS] slivers
## a collision without them. Returns how many shape nodes were changed.
static func apply(root: Node) -> int:
	var changed := 0
	for node: Node in root.find_children("*", "CollisionShape3D", true, false):
		var holder := node as CollisionShape3D
		var mesh := holder.get(MESH_PROPERTY) as Mesh
		var concave := holder.shape as ConcavePolygonShape3D
		if mesh == null or concave == null or holder.disabled:
			continue
		if holder.has_meta(DONE_META) \
				and int(holder.get_meta(DONE_META)) == holder.shape.get_instance_id():
			continue
		var body := holder.get_parent()
		if body == null or not KINDS.has(String(body.get_meta(KIND_META, ""))):
			continue
		var solid := solid_shape(mesh, concave)
		if solid != concave:
			holder.shape = solid
			# What is left of a spiky model is tubes: made solid, their ends covered.
			TubeCollision.apply(holder, root)
			changed += 1
		holder.set_meta(DONE_META, holder.shape.get_instance_id())
	return changed


## The collision [param mesh]'s model should have, given its full shape [param full]: a new
## shape without its slivers, or [param full] itself when it has too few.
static func solid_shape(mesh: Mesh, full: ConcavePolygonShape3D) -> Shape3D:
	if _solid.has(mesh):
		return _solid[mesh]
	var faces := full.get_faces()
	if faces.size() / 3 < MIN_TRIANGLES:
		_solid[mesh] = full
		return full
	var key := _key(mesh)
	var cached := _load(key, mesh)
	if cached != null:
		var kept: Shape3D = full if cached.has_meta(UNCHANGED_META) else cached
		if kept is ConcavePolygonShape3D:
			(kept as ConcavePolygonShape3D).backface_collision = full.backface_collision
		_solid[mesh] = kept
		return kept
	var started := Time.get_ticks_msec()
	var solid_faces := without_slivers(faces)
	var made := ConcavePolygonShape3D.new()
	if solid_faces.size() == faces.size():
		made.set_meta(UNCHANGED_META, true)
		_solid[mesh] = full
	else:
		made.set_faces(solid_faces)
		made.backface_collision = full.backface_collision
		_solid[mesh] = made
	print_verbose("SliverCollision: %s %d -> %d triangles in %d ms" % [mesh.resource_path,
		faces.size() / 3, solid_faces.size() / 3, Time.get_ticks_msec() - started])
	TrimeshCache.mark_source(mesh, made)
	_store(key, made)
	return _solid[mesh]


## [param faces] (a triangle list) without the triangles of its slivers, when it has at least
## [constant MIN_SLIVERS] of them; else [param faces] unchanged.
static func without_slivers(faces: PackedVector3Array) -> PackedVector3Array:
	var count := faces.size() / 3
	var keys: Array[Vector3i] = []
	keys.resize(faces.size())
	var parent: Dictionary[Vector3i, Vector3i] = {}
	for i: int in faces.size():
		var key := Vector3i((faces[i] * WELD).round())
		keys[i] = key
		if not parent.has(key):
			parent[key] = key
	for t: int in count:
		var a := _find(parent, keys[t * 3])
		var b := _find(parent, keys[t * 3 + 1])
		var c := _find(parent, keys[t * 3 + 2])
		if a != b:
			parent[b] = a
		if a != c and _find(parent, c) != a:
			parent[_find(parent, c)] = a
	# Each triangle's piece, and each piece's bounds.
	var piece_of := PackedInt32Array()
	piece_of.resize(count)
	var ids: Dictionary[Vector3i, int] = {}
	var bounds: Array[AABB] = []
	for t: int in count:
		var root := _find(parent, keys[t * 3])
		var box := AABB(faces[t * 3], Vector3.ZERO).expand(faces[t * 3 + 1]) \
			.expand(faces[t * 3 + 2])
		var id: int = ids.get(root, -1)
		if id < 0:
			id = bounds.size()
			ids[root] = id
			bounds.append(box)
		else:
			bounds[id] = bounds[id].merge(box)
		piece_of[t] = id
	# Triangles grouped by piece (a counting sort): piece i owns order[start[i]..start[i+1]).
	var pieces := bounds.size()
	var start := PackedInt32Array()
	start.resize(pieces + 1)
	start.fill(0)
	for t: int in count:
		start[piece_of[t] + 1] += 1
	for i: int in pieces:
		start[i + 1] += start[i]
	var fill := start.duplicate()
	var order := PackedInt32Array()
	order.resize(count)
	for t: int in count:
		order[fill[piece_of[t]]] = t
		fill[piece_of[t]] += 1
	var sliver := PackedByteArray()
	sliver.resize(pieces)
	sliver.fill(0)
	var slivers := 0
	for i: int in pieces:
		var size := bounds[i].size
		if maxf(size.x, maxf(size.y, size.z)) <= MAX_SIZE \
				and _is_open(order.slice(start[i], start[i + 1]), keys):
			sliver[i] = 1
			slivers += 1
	if slivers < MIN_SLIVERS:
		return faces
	var kept := PackedVector3Array()
	for t: int in count:
		if sliver[piece_of[t]] == 0:
			kept.append(faces[t * 3])
			kept.append(faces[t * 3 + 1])
			kept.append(faces[t * 3 + 2])
	return kept


## True when some edge of the triangles [param tris] is used by only one of them.
static func _is_open(tris: PackedInt32Array, keys: Array[Vector3i]) -> bool:
	var index: Dictionary[Vector3i, int] = {}
	var uses: Dictionary[int, int] = {}
	for t: int in tris:
		var corners := PackedInt32Array()
		for k: int in 3:
			var key := keys[t * 3 + k]
			if not index.has(key):
				index[key] = index.size()
			corners.append(index[key])
		for k: int in 3:
			var a := corners[k]
			var b := corners[(k + 1) % 3]
			var edge := mini(a, b) * 65536 + maxi(a, b)
			uses[edge] = uses.get(edge, 0) + 1
	for n: int in uses.values():
		if n == 1:
			return true
	return false


static func _find(parent: Dictionary[Vector3i, Vector3i], key: Vector3i) -> Vector3i:
	while parent[key] != key:
		parent[key] = parent[parent[key]]
		key = parent[key]
	return key


## The disk cache key of [param mesh] (as [TrimeshCache]'s, with this pass's own settings).
static func _key(mesh: Mesh) -> String:
	if mesh.resource_path.is_empty():
		return ""
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes([CACHE_VERSION, MAX_SIZE, MIN_SLIVERS, WELD,
		TrimeshCache.mesh_signature(mesh)]))
	return hashing.finish().hex_encode().substr(0, 32)


static func _load(key: String, mesh: Mesh) -> Shape3D:
	if key.is_empty():
		return null
	for dir: String in [SHIPPED_DIR, USER_DIR]:
		var path := "%s/%s.res" % [dir, key]
		if not ResourceLoader.exists(path):
			continue
		var shape := load(path) as Shape3D
		if shape != null and TrimeshCache.still_fresh(mesh, shape):
			return shape
	return null


static func _store(key: String, shape: Shape3D) -> void:
	if key.is_empty():
		return
	# The editor binary may write into the game folder; an exported game may not.
	var dir := SHIPPED_DIR if OS.has_feature("editor") else USER_DIR
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.res" % [dir, key]
	var err := ResourceSaver.save(shape, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_warning("SliverCollision: could not cache %s (%s)" % [path, error_string(err)])


## Forgets every kept shape.
static func clear() -> void:
	_solid.clear()
