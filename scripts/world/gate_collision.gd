class_name GateCollision
extends RefCounted
## Solid collision for art built of closed convex pieces (the torii gates).
##
## The Chickbry export gives an object its own triangles as collision ([TrimeshCache], with
## backface collision on): for a torii gate (two 12-sided prism pillars, box beams, a block)
## that is a hollow shell. A rider who got through a face by any route was then held inside
## by the inner faces (user 2026-11-28, playtest: "clipped into tori gate", the view from
## inside a pillar). Here each closed piece of the drawn mesh (triangles welded by vertex
## position) becomes its own convex shape, and the shell is switched off: a body inside a
## piece is pushed out, as from any solid. Pieces are built once per mesh and shared.

## Art kinds (metadata [code]chickbry_kind[/code] on the body) built of closed convex pieces.
const KINDS: Array[String] = ["torii_gate"]
const KIND_META := &"chickbry_kind"
## Vertex weld (1 / metres): points this close are the same corner.
const WELD := 1000.0
const PIECE_NAME := "GatePiece"

static var _pieces: Dictionary[Mesh, Array] = {}


## Gives every gate body under [param root] (not yet in the tree, its art collision filled in
## by [TrimeshCache]) convex pieces in place of its triangle shell. Returns the bodies done.
static func apply(root: Node) -> int:
	var done := 0
	for node: Node in root.find_children("*", "CollisionObject3D", true, false):
		if not KINDS.has(String(node.get_meta(KIND_META, ""))):
			continue
		if node.has_node(NodePath(PIECE_NAME + "0")):
			continue
		var drawn: MeshInstance3D = null
		var shell: CollisionShape3D = null
		for child: Node in node.get_children():
			if child is MeshInstance3D and drawn == null:
				drawn = child as MeshInstance3D
			elif child is CollisionShape3D and (child as CollisionShape3D).shape \
					is ConcavePolygonShape3D:
				shell = child as CollisionShape3D
		if drawn == null or drawn.mesh == null or shell == null:
			continue
		var pieces := pieces_for(drawn.mesh,
				(shell.shape as ConcavePolygonShape3D).get_faces())
		if pieces.is_empty():
			continue
		shell.disabled = true
		for i in pieces.size():
			var holder := CollisionShape3D.new()
			holder.name = PIECE_NAME + str(i)
			holder.shape = pieces[i]
			holder.transform = shell.transform
			node.add_child(holder)
		done += 1
	return done


## The convex pieces of [param mesh], from its triangles [param faces] (shared per mesh).
static func pieces_for(mesh: Mesh, faces: PackedVector3Array) -> Array:
	if _pieces.has(mesh):
		return _pieces[mesh]
	var parent: Dictionary[Vector3i, Vector3i] = {}
	var keys: Array[Vector3i] = []
	for point in faces:
		var key := Vector3i((point * WELD).round())
		keys.append(key)
		if not parent.has(key):
			parent[key] = key
	for i in range(0, keys.size() - 2, 3):
		_join(parent, keys[i], keys[i + 1])
		_join(parent, keys[i], keys[i + 2])
	var points: Dictionary[Vector3i, Dictionary] = {}
	for i in faces.size():
		var root := _find(parent, keys[i])
		if not points.has(root):
			points[root] = {}
		(points[root] as Dictionary)[keys[i]] = faces[i]
	var out: Array = []
	for group: Dictionary in points.values():
		if group.size() < 4:
			continue
		var shape := ConvexPolygonShape3D.new()
		shape.points = PackedVector3Array(group.values())
		out.append(shape)
	_pieces[mesh] = out
	return out


static func _find(parent: Dictionary[Vector3i, Vector3i], key: Vector3i) -> Vector3i:
	while parent[key] != key:
		parent[key] = parent[parent[key]]
		key = parent[key]
	return key


static func _join(parent: Dictionary[Vector3i, Vector3i], a: Vector3i, b: Vector3i) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb
