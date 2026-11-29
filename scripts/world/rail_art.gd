class_name RailArt
extends RefCounted
## Makes the level art's grind rails grindable.
##
## A Grind Rail drawn in Chickbry (Skate tab) exports as a bare [MeshInstance3D] tube with
## [code]metadata/chickbry_kind = "rail"[/code] and its drawn points in
## [code]metadata/rail_points[/code] (node-local). [method add] gives every such mesh a
## [GrindRail] child through those points (a closed ring when [code]rail_closed[/code] is
## set). The rail smooths them with the same rule Chickbry
## draws the tube with, so the ride follows the tube; its own mesh is hidden (the art's tube,
## with the material chosen in Chickbry, is what shows). The art file is not edited, so a
## re-export keeps working. Called from [method LevelController._enter_tree].

const KIND_META := &"chickbry_kind"
const POINTS_META := &"rail_points"
const CLOSED_META := &"rail_closed"
const RAIL_KIND := "rail"
const RAIL_NAME := "GrindRail"
const RAIL_SCENE := preload("res://scenes/world/grind_rail.tscn")


## Gives every exported rail under [param root] that has none yet a [GrindRail]; returns
## the rails it made.
static func add(root: Node) -> Array[GrindRail]:
	var made: Array[GrindRail] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var art := node as MeshInstance3D
		if str(art.get_meta(KIND_META, "")) != RAIL_KIND or art.has_node(NodePath(RAIL_NAME)):
			continue
		var points: Variant = art.get_meta(POINTS_META, PackedVector3Array())
		if not points is PackedVector3Array or (points as PackedVector3Array).size() < 2:
			push_warning("RailArt: %s has no rail_points; re-export it from Chickbry" % art.name)
			continue
		var rail := RAIL_SCENE.instantiate() as GrindRail
		rail.name = RAIL_NAME
		var curve := Curve3D.new()
		for point: Vector3 in points as PackedVector3Array:
			curve.add_point(point)
		curve.closed = bool(art.get_meta(CLOSED_META, false))   # a ring drawn with Circle
		rail.curve = curve
		# Hidden before it is built: the art's tube is what shows, so the rail's isn't made.
		(rail.get_node("RailMesh") as Node3D).visible = false
		# A level built ahead, asleep: LevelRide finishes its rails a frame each.
		rail.build_deferred = root is LevelController and (root as LevelController).dormant
		art.add_child(rail)
		made.append(rail)
	return made
