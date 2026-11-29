class_name MirrorCalm
extends RefCounted
## Chickbry's curved mirrors (gold, chrome: [code]chickbry_mirror_probe.gd[/code]) draw the
## level round them six times over, again every [code]refresh_seconds[/code]. Level 8's 37
## gold legs did that every second: 222 extra views of the level a second (user 2026-11-29:
## "it was super laggy"; measured riding the gates: mean frame 35.9 -> 28.6 ms, 95th
## percentile 50 -> 35 ms with them drawn once). Calmed, a mirror captures its surroundings
## once, when the level is in place, and keeps that picture: the legs, gates and sky never
## move. Used by level 8 ([CrossroadsLevel]) and every portal's preview world, which is
## only ever seen through a small opening.

const MIRROR_PROBE_FILE := "chickbry_mirror_probe.gd"
## Chickbry's flat mirrors (a reflective ground plane, water): two views of the level of their
## own in the renderer, drawn every frame.
const MIRROR_FLOOR_FILE := "chickbry_mirror_floor.gd"
## A held mirror floor's views, stopped while its level sleeps.
const FLOOR_HELD_META := &"mirror_calm_floor_held"
## A held mirror's own refresh time, kept until it is released.
const HELD_META := &"mirror_calm_refresh"


## Stops ([param held]) or restarts every curved mirror under [param root]. A level kept
## asleep out of sight for the player to ride back into (LevelController._sleep) still drew
## each of its mirrors' six views every second: level 7 behind level 8 made level 8 stutter
## (user 2026-11-29: "still super laggy"; draws jumped 100 -> 2800 on those frames).
## Held, a mirror still takes its first picture (spread a frame apart per mirror, while the
## level is built in the background, as before) and then stops refreshing; released, it
## refreshes as authored again. Stopping it outright put all its first pictures on the
## frame the player rode in (level 6 -> 7: a 210 ms hitch).
static func hold(root: Node, held: bool) -> int:
	if root == null:
		return 0
	_hold_floors(root, held)
	var mirrors := _mirrors(root)
	for node: Node in mirrors:
		if held:
			if not node.has_meta(HELD_META):
				node.set_meta(HELD_META, node.get(&"refresh_seconds"))
			node.set(&"refresh_seconds", INF)
		elif node.has_meta(HELD_META):
			node.set(&"refresh_seconds", node.get_meta(HELD_META))
			node.remove_meta(HELD_META)
	return mirrors.size()


## Makes every curved mirror under [param root] capture once. Call before they are ready
## (it works after too: they stop refreshing). Returns how many it calmed.
static func apply(root: Node) -> int:
	var mirrors := _mirrors(root)
	for node: Node in mirrors:
		node.set(&"refresh_seconds", 0.0)
	return mirrors.size()


## Stops ([param held]) or restarts the flat mirrors under [param root]. Their two views are
## made straight in the renderer, set to draw every frame, so a level asleep out of sight still
## drew its mirror floor twice a frame: with every level of the run kept (levels 2-5 and the
## intro have one) that was up to ten extra views of hidden levels each frame. A floor the
## browser edition already stilled ([WebQuality], not processing) is left as it is.
static func _hold_floors(root: Node, held: bool) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var script := node.get_script() as Script
		if script == null or script.resource_path.get_file() != MIRROR_FLOOR_FILE:
			continue
		if held:
			if node.has_meta(FLOOR_HELD_META) or not node.is_processing():
				continue
			node.set_meta(FLOOR_HELD_META, true)
		elif not node.has_meta(FLOOR_HELD_META):
			continue
		else:
			node.remove_meta(FLOOR_HELD_META)
		node.set_process(not held)
		for key: StringName in [&"_vp", &"_dvp"]:
			var view: Variant = node.get(key)
			if view is RID and (view as RID).is_valid():
				var mode := RenderingServer.VIEWPORT_UPDATE_DISABLED if held \
					else RenderingServer.VIEWPORT_UPDATE_ALWAYS
				RenderingServer.viewport_set_update_mode(view, mode)


## The curved mirrors under [param root].
static func _mirrors(root: Node) -> Array[Node]:
	var found: Array[Node] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var script := node.get_script() as Script
		if script != null and script.resource_path.get_file() == MIRROR_PROBE_FILE:
			found.append(node)
	return found
