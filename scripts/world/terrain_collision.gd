class_name TerrainCollision
extends RefCounted
## Makes the level art's terrain collide exactly where it is drawn.
##
## The Chickbry export gives a terrain (metadata [code]chickbry_kind = "terrain"[/code]) a
## collision that is not its visible surface: a coarse [HeightMapShape3D] that can lie metres
## inside the drawn rock, or a reduced mesh. [method fit] replaces each terrain body's
## collision with its visible mesh's own triangles (the shared [TrimeshCache] shape), placed
## where the mesh is drawn. The art file is not edited, so a re-export keeps it.

const KIND_META := &"chickbry_kind"
const TERRAIN_KIND := "terrain"
const MESH_NODE := ^"Mesh"


## Fits the collision of every terrain body under [param root] to its drawn mesh.
static func fit(root: Node) -> void:
	for node: Node in root.find_children("*", "CollisionObject3D", true, false):
		if str(node.get_meta(KIND_META, "")) != TERRAIN_KIND:
			continue
		var drawn := node.get_node_or_null(MESH_NODE) as MeshInstance3D
		if drawn == null or drawn.mesh == null:
			continue
		var holders := node.find_children("*", "CollisionShape3D", false, false)
		if holders.is_empty():
			var added := CollisionShape3D.new()
			added.name = "Collision"
			node.add_child(added)
			holders.append(added)
		var holder := holders[0] as CollisionShape3D
		holder.shape = TrimeshCache.shape_for(drawn.mesh)
		holder.transform = drawn.transform
		for extra: Node in holders.slice(1):
			(extra as CollisionShape3D).disabled = true
