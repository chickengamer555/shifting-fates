class_name TrimeshCache
extends RefCounted
## Builds the level art's collision once per mesh and shares it.
##
## The Chickbry art builds each object's collision from its visible mesh when it enters the
## tree (a [CollisionShape3D] with a [code]mesh[/code] property and no shape yet), which is
## slow for detailed meshes and was repeated for every copy of the art: the level itself, the
## portal views of it, levels built ahead. [method prepare] fills those shapes in before the
## art enters the tree, from a cache keyed by mesh, so each mesh is turned into a shape only
## once per run. Each such shape is also moved to where its body's mesh is drawn
## ([method _follow_drawn]).
## [br]Shapes are kept on disk too ([constant SHIPPED_DIR], written when running from the
## editor binary, so they ship with the game; else [constant USER_DIR]), keyed by
## [method mesh_signature] (the mesh's path and sizes: nothing read back from the GPU). With
## a time budget [method prepare] never waits: shapes on disk are loaded on the resource
## loader's threads, and a mesh met for the first time is turned into a shape on the main
## thread (reading a mesh's triangles is a GPU readback) one mesh per call, then written to
## disk on a worker thread. It returns false until every shape is in; call it again next
## frame. Without a budget it fills everything in at once. Each shape keeps each of the
## art's triangles once ([method single_sided]).
## [br]A re-export can change a mesh's triangles but keep its path and sizes, so every cached
## shape also carries the MD5 of the file its mesh came from ([constant SOURCE_META]); run from
## the editor binary (where the art can change) a shape whose file has changed since is built
## again and overwritten ([method still_fresh]). An exported game's art can't change, so it
## trusts the shipped shapes.
## [br]Once every shape of a level is in, the slivers of its spiky models are dropped
## ([SliverCollision]), its terrain is fitted ([TerrainCollision]) and its see-through art cut
## ([method SeeThroughCollision.apply_ahead]) right away, so those shapes too are final
## before the level is built in the physics engine.
## [br]Building a shape in the physics engine (Jolt does it the first time a body uses it, up
## to 0.16 s for one detailed mesh) is left to [LevelRide]: done on a worker thread it only
## moved the stall, as Jolt serialises its server calls (measured: the main thread's next
## [method PhysicsServer3D.body_create] waited 146 ms for a worker's build).

const MESH_PROPERTY := &"mesh"
const SHIPPED_DIR := "res://data/trimesh_collision"
const USER_DIR := "user://trimesh_collision"
const CACHE_VERSION := 3
## Chickbry's object kind metadata, and the terrain kind ([TerrainCollision]).
const KIND_META := &"chickbry_kind"
const TERRAIN_KIND := "terrain"
const TERRAIN_MESH_NODE := ^"Mesh"
## Metadata on a cached shape: the MD5 of its mesh's source file when it was built.
const SOURCE_META := &"trimesh_source_md5"
## Metadata on a level whose terrain and see-through art were done ahead.
const FINISHED_META := &"trimesh_cache_finished"

static var _shapes: Dictionary[Mesh, Shape3D] = {}
## Shapes being loaded from disk (resource loader threads): mesh -> cache path.
static var _loading: Dictionary[Mesh, String] = {}
## Shapes being written to disk (worker threads): task ids.
static var _saving: Array[int] = []
## Source file MD5s already read this run, by file path.
static var _source_md5s: Dictionary[String, String] = {}


## Fills in the art collision shapes under [param root] (not yet in the tree). With
## [param budget_usec] at or above zero it never waits on a load and stops once that much time
## is spent, returning false; call it again to go on. Returns true when every shape is in.
static func prepare(root: Node, budget_usec: int = -1) -> bool:
	var start := Time.get_ticks_usec()
	var done := true
	for node: Node in root.find_children("*", "CollisionShape3D", true, false):
		var holder := node as CollisionShape3D
		var mesh := holder.get(MESH_PROPERTY) as Mesh
		if mesh == null:
			continue
		_follow_drawn(holder, mesh)
		if holder.shape != null:
			continue
		if budget_usec < 0:
			holder.shape = shape_for(mesh)
			continue
		var shape := _advance(mesh)
		if shape != null:
			holder.shape = shape
		else:
			done = false
		if Time.get_ticks_usec() - start >= budget_usec:
			return false
	for mesh: Mesh in _terrain_meshes(root):
		if budget_usec < 0:
			shape_for(mesh)
		elif _advance(mesh) == null:
			done = false
		if budget_usec >= 0 and Time.get_ticks_usec() - start >= budget_usec:
			return false
	if not done:
		return false
	_finish_level(root)
	return true


## True once [param mesh]'s shared shape is made (in memory).
static func has_shape(mesh: Mesh) -> bool:
	return _shapes.has(mesh)


## What identifies [param mesh] for the disk cache, read without touching the GPU: its path
## and class, bounds and every surface's sizes and format.
static func mesh_signature(mesh: Mesh) -> Array:
	var signature: Array = [CACHE_VERSION, mesh.resource_path, mesh.get_class(),
		mesh.get_aabb(), mesh.get_surface_count()]
	var arrays := mesh as ArrayMesh
	if arrays != null:
		for i: int in arrays.get_surface_count():
			signature.append_array([arrays.surface_get_array_len(i),
				arrays.surface_get_array_index_len(i), arrays.surface_get_format(i),
				arrays.surface_get_primitive_type(i)])
	return signature


## Puts [param holder] where its body draws [param mesh]: an art mesh moved in the editor
## (the intro's Symmetrical Lattice, 5.3 m) otherwise left its collision behind, an invisible
## wall on one side and nothing to stop the rider on the other.
static func _follow_drawn(holder: CollisionShape3D, mesh: Mesh) -> void:
	var body := holder.get_parent()
	if body == null:
		return
	for child: Node in body.get_children():
		var drawn := child as MeshInstance3D
		if drawn != null and drawn.mesh == mesh:
			if not holder.transform.is_equal_approx(drawn.transform):
				holder.transform = drawn.transform
			return


## The shared collision shape for [param mesh]: from memory, from disk, or built now.
static func shape_for(mesh: Mesh) -> Shape3D:
	if _shapes.has(mesh):
		return _shapes[mesh]
	if _loading.has(mesh):
		var shape := ResourceLoader.load_threaded_get(_loading[mesh]) as Shape3D
		_loading.erase(mesh)
		if shape != null and still_fresh(mesh, shape):
			return _keep(mesh, shape)
	var path := _cached_path(mesh)
	if not path.is_empty():
		var cached := load(path) as Shape3D
		if cached != null and still_fresh(mesh, cached):
			return _keep(mesh, cached)
	return _build(mesh)


## One step towards [param mesh]'s shape without waiting: the shape once it is in, else
## null (a disk load started or still running, or the shape built now).
static func _advance(mesh: Mesh) -> Shape3D:
	if _shapes.has(mesh):
		return _shapes[mesh]
	if _loading.has(mesh):
		var path := _loading[mesh]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return null
		_loading.erase(mesh)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var loaded := ResourceLoader.load_threaded_get(path) as Shape3D
			if loaded != null and still_fresh(mesh, loaded):
				return _keep(mesh, loaded)
		return _build(mesh)
	var cached := _cached_path(mesh)
	if not cached.is_empty() \
			and ResourceLoader.load_threaded_request(cached, "", false,
				ResourceLoader.CACHE_MODE_IGNORE) == OK:
		_loading[mesh] = cached
		return null
	return _build(mesh)


static func _build(mesh: Mesh) -> Shape3D:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(single_sided(mesh.get_faces()))
	var kept := _keep(mesh, shape)
	var key := _key(mesh)
	if not key.is_empty():
		mark_source(mesh, shape)
		_save_later(shape, key)
	return kept


## [param faces] (a triangle list) with each triangle kept once whatever its winding. The
## Chickbry export draws "model" art double-sided: every triangle twice, once each way round.
## The collision collides with both sides of one copy anyway
## ([member ConcavePolygonShape3D.backface_collision], and every ray here hits back faces,
## the normal facing the ray either way: measured), so the second copy only doubled the
## physics engine's first build of the shape (measured 86 -> 42 ms for an 88k-triangle mesh)
## and its memory. [EdgeFinder] drops the copies too, so the edges are the same.
static func single_sided(faces: PackedVector3Array) -> PackedVector3Array:
	var seen: Dictionary = {}
	var out := PackedVector3Array()
	for i: int in range(0, faces.size() - 2, 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var key := _triangle_key(a, b, c)
		if seen.has(key):
			continue
		seen[key] = true
		out.append(a)
		out.append(b)
		out.append(c)
	return out


## The same key for a triangle's corners in any order (either winding).
static func _triangle_key(a: Vector3, b: Vector3, c: Vector3) -> Array:
	var corners: Array[Vector3] = [a, b, c]
	corners.sort()
	return corners


## Notes on [param shape] the MD5 of the file [param mesh] comes from, for [method still_fresh].
static func mark_source(mesh: Mesh, shape: Shape3D) -> void:
	var source := _source_md5(mesh)
	if not source.is_empty():
		shape.set_meta(SOURCE_META, source)


## False when, run from the editor binary, [param mesh]'s source file has changed since
## [param shape] was cached from it (a re-export that kept the mesh's path and sizes).
static func still_fresh(mesh: Mesh, shape: Shape3D) -> bool:
	if not OS.has_feature("editor"):
		return true
	var now := _source_md5(mesh)
	if now.is_empty():
		return true
	return String(shape.get_meta(SOURCE_META, "")) == now


## The MD5 of the file [param mesh] comes from (its own file, or the scene it is saved in),
## read once per run; "" when there is none to read (made in code, or an exported game).
static func _source_md5(mesh: Mesh) -> String:
	var file := mesh.resource_path.get_slice("::", 0)
	if file.is_empty():
		return ""
	if not _source_md5s.has(file):
		_source_md5s[file] = FileAccess.get_md5(file) if FileAccess.file_exists(file) else ""
	return _source_md5s[file]


static func _keep(mesh: Mesh, shape: Shape3D) -> Shape3D:
	var concave := shape as ConcavePolygonShape3D
	if concave != null:
		concave.backface_collision = true
	_shapes[mesh] = shape
	return shape


## The disk cache file for [param mesh] if there is one, else "".
static func _cached_path(mesh: Mesh) -> String:
	var key := _key(mesh)
	if key.is_empty():
		return ""
	for dir: String in [SHIPPED_DIR, USER_DIR]:
		var path := "%s/%s.res" % [dir, key]
		if ResourceLoader.exists(path):
			return path
	return ""


## The disk cache key of [param mesh]; "" for a mesh with no path (made in code).
static func _key(mesh: Mesh) -> String:
	if mesh.resource_path.is_empty():
		return ""
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes(mesh_signature(mesh)))
	return hashing.finish().hex_encode().substr(0, 32)


## Writes [param shape] to the disk cache under [param key] on a worker thread.
static func _save_later(shape: Shape3D, key: String) -> void:
	for task: int in _saving.duplicate():
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			_saving.erase(task)
	# The editor binary may write into the game folder; an exported game may not.
	var dir := SHIPPED_DIR if OS.has_feature("editor") else USER_DIR
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.res" % [dir, key]
	_saving.append(WorkerThreadPool.add_task(_save.bind(shape, path), false, "trimesh save"))


static func _save(shape: Shape3D, path: String) -> void:
	var err := ResourceSaver.save(shape, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_warning("TrimeshCache: could not cache %s (%s)" % [path, error_string(err)])


## Drawn meshes of the terrain under [param root] ([TerrainCollision] gives those bodies
## their mesh's shape when the level enters the tree).
static func _terrain_meshes(root: Node) -> Array[Mesh]:
	var meshes: Array[Mesh] = []
	for node: Node in root.find_children("*", "CollisionObject3D", true, false):
		if str(node.get_meta(KIND_META, "")) != TERRAIN_KIND:
			continue
		var drawn := node.get_node_or_null(TERRAIN_MESH_NODE) as MeshInstance3D
		if drawn != null and drawn.mesh != null:
			meshes.append(drawn.mesh)
	return meshes


## A level's slivers dropped, terrain fitted and see-through art cut ahead, once its shapes
## are all in.
static func _finish_level(root: Node) -> void:
	if not root.get(SeeThroughCollision.SOLID_ART_PROPERTY) is PackedStringArray \
			or root.has_meta(FINISHED_META):
		return
	root.set_meta(FINISHED_META, true)
	SliverCollision.apply(root)
	TerrainCollision.fit(root)
	SeeThroughCollision.apply_ahead(root)


## Forgets every shared shape (e.g. to free memory after leaving the game).
static func clear() -> void:
	_shapes.clear()
	_loading.clear()
