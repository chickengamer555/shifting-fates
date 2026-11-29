@tool
class_name PortalLayout
extends Resource
## Where the portals placed by hand in the level scenes stand, per level art scene, so a
## portal looking into another world (whose level scene is not loaded) can look out of the
## portal placed there. Kept in [constant PATH]; written whenever a level scene is saved in
## the editor (a placed [Portal] calls [method save_scene] on
## [code]NOTIFICATION_EDITOR_PRE_SAVE[/code]) and read by [Portal] when it opens.
## [br]Frames are in the art scene's frame (the level's [code]Art[/code] node), with any
## scale folded into the radius ([method Portal.folded]). Only portals with
## [member Portal.follow_art_marker] off are kept: the rest are placed by the art's markers.

## Where the layout lives.
const PATH := "res://data/portal_layout.tres"
## The level's portal nodes: its exit and its way in.
## Level 8 also has a second exit, the gold portal.
const PORTAL_NAMES: Array[String] = ["Portal", "ArrivalPortal", "GoldPortal"]
## The level node holding the art.
const ART_NODE := ^"Art"
const KEY_FRAME := "frame"
const KEY_RADIUS := "radius"

## "art scene path::portal node name" -> {"frame": Transform3D, "radius": float}.
@export var entries: Dictionary = {}


## The layout in [constant PATH], or null when there is none.
static func shared() -> PortalLayout:
	if not ResourceLoader.exists(PATH):
		return null
	return ResourceLoader.load(PATH, "", ResourceLoader.CACHE_MODE_REUSE) as PortalLayout


## Records the portals of [param level_root] and saves the layout to [constant PATH].
static func save_scene(level_root: Node) -> void:
	var layout := shared()
	if layout == null:
		layout = PortalLayout.new()
	if not layout.record(level_root):
		return
	var error := ResourceSaver.save(layout, PATH)
	if error != OK:
		push_error("PortalLayout: could not save %s (%s)" % [PATH, error_string(error)])
	else:
		layout.take_over_path(PATH)


## Sets the entry for portal [param portal_name] of the art [param art_path].
func put(art_path: String, portal_name: String, frame: Transform3D, radius: float) -> void:
	entries[_key(art_path, portal_name)] = {KEY_FRAME: frame, KEY_RADIUS: radius}


## The entry for portal [param portal_name] of the art [param art_path]
## ({"frame", "radius"}), or null.
func find(art_path: String, portal_name: String) -> Variant:
	return entries.get(_key(art_path, portal_name))


## Takes the placed portals of the level [param level_root] (its art from its
## [constant ART_NODE] child). Returns false when it is not a level with art.
func record(level_root: Node) -> bool:
	var art := level_root.get_node_or_null(ART_NODE) as Node3D
	if art == null or art.scene_file_path.is_empty():
		return false
	var to_art := art.transform.affine_inverse()
	for portal_name: String in PORTAL_NAMES:
		var node := level_root.get_node_or_null(portal_name) as Portal
		var key := _key(art.scene_file_path, portal_name)
		if node == null or node.follow_art_marker:
			entries.erase(key)
			continue
		var folded := Portal.folded(node.transform, node.opening_radius)
		put(art.scene_file_path, portal_name, to_art * (folded[0] as Transform3D),
			float(folded[1]))
	emit_changed()
	return true


static func _key(art_path: String, portal_name: String) -> String:
	return "%s::%s" % [art_path, portal_name]
