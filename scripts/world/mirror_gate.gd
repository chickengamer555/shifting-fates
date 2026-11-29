extends Node
## Chickbry mirror floors draw their two views (colour and depth: the level drawn twice more)
## only while the world they are in is being drawn.
##
## A mirror floor (chickbry_mirror_floor.gd, exported next to each level that has one) sets its
## views to update always. Levels shown through a portal's preview live in that portal's
## SubViewport, which the portal switches off when no preview is wanted; their floors kept
## drawing anyway, every frame, for nothing (level 4: four of its five floors). Each frame this
## node switches each floor's views off while the floor is hidden or any SubViewport it is in
## is not updating (or only updating once), and back on when it is. Floors whose processing
## is off (WebQuality's browser cuts have frozen them) are left as they are.
##
## It also keeps each floor's depth view smaller than the main view
## ([method RenderBudget.fit_mirror]): a quarter of the pixels, which only shift the ripples.
##
## Working on nodes as they enter the tree covers every level re-exported from Chickbry
## without editing the exported scripts.

## Chickbry's mirror floor script, exported next to each level that uses it.
const FLOOR_FILE := "chickbry_mirror_floor.gd"
## Meta on a floor: whether its views are switched on now.
const META_ON := &"mirror_gate_on"

## The floors seen so far that are in the tree.
var floors: Array[Node] = []


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)
	for node: Node in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		_on_node_added(node)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _process(_delta: float) -> void:
	for i: int in range(floors.size() - 1, -1, -1):
		var floor_node := floors[i]
		if not is_instance_valid(floor_node) or not floor_node.is_inside_tree():
			floors.remove_at(i)
			continue
		if not floor_node.is_processing():
			continue
		RenderBudget.fit_mirror(floor_node)
		var on := is_world_drawn(floor_node)
		if bool(floor_node.get_meta(META_ON, true)) == on:
			continue
		floor_node.set_meta(META_ON, on)
		var mode := RenderingServer.VIEWPORT_UPDATE_ALWAYS if on \
				else RenderingServer.VIEWPORT_UPDATE_DISABLED
		for view_name: StringName in [&"_vp", &"_dvp"]:
			var view: Variant = floor_node.get(view_name)
			if view is RID and (view as RID).is_valid():
				RenderingServer.viewport_set_update_mode(view as RID, mode)


## True while [param node] is visible and every SubViewport it is in is updating.
static func is_world_drawn(node: Node) -> bool:
	if node is Node3D and not (node as Node3D).is_visible_in_tree():
		return false
	var view := node.get_viewport()
	while view is SubViewport:
		var sub := view as SubViewport
		# UPDATE_ONCE: a view drawn a single time to prepare its shaders (LevelRide), then
		# idle; the floor's own views would go on drawing every frame.
		if sub.render_target_update_mode == SubViewport.UPDATE_DISABLED \
				or sub.render_target_update_mode == SubViewport.UPDATE_ONCE:
			return false
		var parent := sub.get_parent()
		if parent == null:
			break
		if parent is CanvasItem and not (parent as CanvasItem).is_visible_in_tree():
			return false
		view = parent.get_viewport()
	return true


func _on_node_added(node: Node) -> void:
	if not node is MeshInstance3D or node.get_script() == null:
		return
	if (node.get_script() as Script).resource_path.get_file() != FLOOR_FILE:
		return
	if not floors.has(node):
		floors.append(node)
