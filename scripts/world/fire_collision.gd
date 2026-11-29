class_name FireCollision
extends RefCounted
## Makes the level art's fire solid.
##
## The Chickbry export writes a fire object (metadata [code]chickbry_kind = "fire"[/code]) as a
## bare [MeshInstance3D]: no body, so the rider passes straight through it. [method add] gives
## every such fire a [StaticBody3D] child on the world layer holding the convex hull of its
## mesh (the fire's visible volume). The art file is not edited, so a re-export keeps it.

const KIND_META := &"chickbry_kind"
const FIRE_KIND := "fire"
const BODY_NAME := "FireBody"

static var _shapes: Dictionary[Mesh, Shape3D] = {}


## Gives every fire under [param root] that has no body yet a solid one.
static func add(root: Node) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var fire := node as MeshInstance3D
		if str(fire.get_meta(KIND_META, "")) != FIRE_KIND or fire.mesh == null:
			continue
		if fire.has_node(NodePath(BODY_NAME)) or _inside_body(fire, root):
			continue
		var body := StaticBody3D.new()
		body.name = BODY_NAME
		body.set_meta(KIND_META, FIRE_KIND)
		var holder := CollisionShape3D.new()
		holder.shape = shape_for(fire.mesh)
		body.add_child(holder)
		fire.add_child(body)


## The shared convex hull of [param mesh], built on first use.
static func shape_for(mesh: Mesh) -> Shape3D:
	if not _shapes.has(mesh):
		_shapes[mesh] = mesh.create_convex_shape(true, false)
	return _shapes[mesh]


static func _inside_body(node: Node, root: Node) -> bool:
	var up := node.get_parent()
	while up != null and up != root:
		if up is CollisionObject3D:
			return true
		up = up.get_parent()
	return false
