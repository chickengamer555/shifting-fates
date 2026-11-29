class_name GVContract
extends RefCounted

## Reads the verify-metadata surface off a mounted scene — the Godot analog of
## react-verify's `data-verify-*` DOM contract.
##
## A unit self-identifies by setting metadata on its root (and optionally on inner
## nodes it wants to expose):
##   set_meta("verify_unit", "Player")          # who am I
##   set_meta("verify_state", "moving")         # optional coarse state tag
##   add_to_group("coins")                      # countable collections
##
## Making the runtime machine-readable is the whole game: if a scene exposes no
## verify metadata, the surface isn't observable and `scene_contract` will warn.

const META_UNIT := "verify_unit"
const META_PREFIX := "verify_"

## Read the contract block declared on a single node.
static func read_node(node: Node) -> Dictionary:
	var out: Dictionary = {}
	if node == null:
		return out
	for key in node.get_meta_list():
		if (key as String).begins_with(META_PREFIX):
			out[(key as String).substr(META_PREFIX.length())] = node.get_meta(key)
	return out

## Read the contract for the scene root (the unit's primary surface).
static func read(root: Node) -> Dictionary:
	return read_node(root)

## Collect every verify-tagged node under `root` (root included), each as
## { "node": Node, "contract": Dictionary }. Mirrors readAllContracts().
static func read_all(root: Node) -> Array:
	var out: Array = []
	_collect(root, out)
	return out

static func _collect(node: Node, out: Array) -> void:
	var c := read_node(node)
	if not c.is_empty():
		out.append({"node": node, "contract": c})
	for child in node.get_children():
		_collect(child, out)

## True when the scene declares any verify metadata at all.
static func has_surface(root: Node) -> bool:
	return not read_all(root).is_empty()

## The unit id a node claims, or "" if none.
static func unit_id_of(node: Node) -> String:
	if node != null and node.has_meta(META_UNIT):
		return str(node.get_meta(META_UNIT))
	return ""
