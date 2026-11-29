@tool
class_name GrindRail
extends Path3D
## A rail the skater can grind along. The shape is this node's [member Path3D.curve].
##
## [b]Drawing one.[/b] Add [code]scenes/world/grind_rail.tscn[/code] to a level, select it
## and use the Path3D tools in the 3D view's toolbar (add, move and delete points). The rail
## is drawn in the editor as you go. With [member smooth] on, every point's handles are set
## for you (a Catmull-Rom curve through the points), so clicking points gives a free,
## winding rail; turn it off to pull the handles yourself. Point tilt banks the rail.
## The inspector's buttons start or extend a shape: [b]Extend[/b] adds a point ahead of the
## end, [b]Spiral[/b], [b]Wave[/b] and [b]S-Bend[/b] replace the curve with that shape
## (Ctrl+Z undoes them).
##
## On ready (and whenever the curve changes) it builds a round tube mesh along the curve (the
## curve is the tube's top, where the board rides), an optional row of posts under it, and a
## chain of capsules in [code]SnapArea[/code] (physics layer 4, [code]grind_rail[/code]) so
## other systems can detect it, and a solid [code]RailBody[/code] (capsules filling the tube,
## on the [code]world[/code] layer) the skater stands on and bumps into and grapple hooks
## stick to, so nothing falls through the tube ([member solid]). Capsules are never read as
## grind edges ([EdgeFinder] reads boxes, cylinders and meshes); the grind leaves the rail it
## rides out of its fit checks ([method body_rid]). The rail joins the
## [code]grind_rails[/code] group; [GrindAbility] searches that group and rides the rail
## through the query functions below, which all work in world space.

## Group every rail joins so abilities can find them.
const GROUP := "grind_rails"
## Distance (m) used to estimate the direction of the curve at an offset.
const TANGENT_STEP := 0.05
## Sides of the tube's round section.
const TUBE_SIDES := 10
## Longest piece (m) of tube between two rings.
const TUBE_STEP := 0.5
## Distance (m) [b]Extend[/b] adds ahead of the end.
const EXTEND_LENGTH := 8.0
## Spacing (m) of the points along the curve the solid tube and the snap capsules follow.
const BODY_STEP := 0.25
## How far (m) a capsule's axis may stray from the curve: straight runs become one long
## capsule instead of one every [constant BODY_STEP] m (a 524 m art rail was 2100 capsule
## nodes, seconds to build mid-level: user 2026-11-28 "lots of little lag spikes").
const RUN_TOLERANCE := 0.02
## Longest capsule (m), so merging stays cheap.
const MAX_RUN := 16.0
## Meta on the solid [code]RailBody[/code] naming its rail ([method of_collider]).
const BODY_META := &"grind_rail"

## Diameter (m) of the visible rail tube. The tube hangs below the curve: the curve is its
## top, where the board rides.
@export var rail_thickness: float = 0.5:
	set(value):
		rail_thickness = maxf(value, 0.02)
		_on_curve_changed()
## Set every point's handles for a smooth curve through the points (off: edit them by hand).
@export var smooth: bool = true:
	set(value):
		smooth = value
		_on_curve_changed()
## How far (as a fraction of the gap to the next point) the smoothing handles reach.
@export_range(0.0, 0.6) var smooth_amount: float = 0.33:
	set(value):
		smooth_amount = value
		_on_curve_changed()
## The tube is solid: the skater collides with it and hooks stick to it (off: only the
## grind and the detection area know it is there).
@export var solid: bool = true:
	set(value):
		solid = value
		if _body != null:
			_body.collision_layer = PhysicsLayers.WORLD_MASK if solid else 0
## Radius (m) of the detection capsules around the rail.
@export var snap_radius: float = 0.3
## Length (m) of each detection capsule segment.
@export var snap_segment_length: float = 2.0

@export_group("Posts")
## Metres between support posts along the rail (0 = no posts: a floating rail).
@export var post_spacing: float = 0.0:
	set(value):
		post_spacing = maxf(value, 0.0)
		_on_curve_changed()
## How far (m) each post reaches down from the rail.
@export var post_length: float = 1.0:
	set(value):
		post_length = maxf(value, 0.0)
		_on_curve_changed()

@export_group("Shapes")
## Length (m) of the shapes the buttons below make.
@export var shape_length: float = 40.0
## Width (m) of a spiral, or how far a wave or bend swings to the side.
@export var shape_width: float = 10.0
## Height (m) a shape climbs (a spiral) or bobs (a wave) over its length.
@export var shape_height: float = 6.0
## Turns of a spiral, or swings of a wave.
@export var shape_turns: float = 2.0
@export_tool_button("Extend", "Add") var extend_action: Callable = extend_end
@export_tool_button("Spiral", "CurveCreate") var spiral_action: Callable = make_spiral
@export_tool_button("Wave", "CurveCreate") var wave_action: Callable = make_wave
@export_tool_button("S-Bend", "CurveCreate") var bend_action: Callable = make_s_bend

var _smoothing: bool = false
var _body: StaticBody3D = null
## Set before the rail enters the tree: its tube and shapes are built later, by
## [method finish_build] ([LevelRide] puts a level built ahead together over several frames).
var build_deferred: bool = false
## The tube mesh is out of date (it was hidden when the curve changed).
var _mesh_dirty: bool = false

@onready var _mesh_instance: MeshInstance3D = $RailMesh
@onready var _snap_area: Area3D = $SnapArea


func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group(GROUP)
	_snap_area.collision_layer = PhysicsLayers.GRIND_RAIL_MASK
	_snap_area.collision_mask = 0
	curve_changed.connect(_on_curve_changed)
	_mesh_instance.visibility_changed.connect(_on_mesh_visibility_changed)
	if build_deferred:
		return
	_on_curve_changed()


## Builds the tube and shapes a [member build_deferred] rail left for later.
func finish_build() -> void:
	if not build_deferred:
		return
	build_deferred = false
	_on_curve_changed()


## Total length (m) of the rail along its curve.
func length() -> float:
	if curve == null:
		return 0.0
	return curve.get_baked_length()


## Distance along the rail (m) of the point closest to [param world_pos].
func closest_offset(world_pos: Vector3) -> float:
	if curve == null:
		return 0.0
	return curve.get_closest_offset(to_local(world_pos))


## True when the curve is closed: a ring you grind round and round ([member Curve3D.closed]).
func is_loop() -> bool:
	return curve != null and curve.closed


## World position on the rail at [param offset] (clamped to the rail, or wrapped on a ring).
func position_at(offset: float) -> Vector3:
	if curve == null:
		return global_position
	return to_global(curve.sample_baked(_fit(offset), true))


## Unit world-space direction of travel (towards larger offsets) at [param offset].
func tangent_at(offset: float) -> Vector3:
	var total := length()
	if total <= 0.0:
		return global_basis.x.normalized()
	var a := _fit(offset - TANGENT_STEP)
	var b := _fit(offset + TANGENT_STEP)
	if is_loop():
		var ahead := position_at(b) - position_at(a)
		return global_basis.x.normalized() if ahead.is_zero_approx() else ahead.normalized()
	var along := position_at(b) - position_at(a)
	if along.is_zero_approx():
		return global_basis.x.normalized()
	return along.normalized()


## Straight-line distance (m) from [param world_pos] to the nearest point on the rail.
func distance_to(world_pos: Vector3) -> float:
	return world_pos.distance_to(position_at(closest_offset(world_pos)))


## Handles for a smooth curve through [param points] (Catmull-Rom: each point's handles lie
## along the line from the point before it to the point after it, [param amount] of the gap
## long). Returns [code][in, out][/code] per point, local to the curve.
## On a closed ring ([param closed]) the first and last points are neighbours.
static func smooth_handles(points: PackedVector3Array, amount: float,
		closed: bool = false) -> Array[PackedVector3Array]:
	var ins := PackedVector3Array()
	var outs := PackedVector3Array()
	var count := points.size()
	var ring := closed and count >= 3
	for i in range(count):
		var before := points[posmod(i - 1, count) if ring else maxi(i - 1, 0)]
		var after := points[posmod(i + 1, count) if ring else mini(i + 1, count - 1)]
		var along := after - before
		var direction := along.normalized() if not along.is_zero_approx() else Vector3.ZERO
		var gap_in := points[i].distance_to(before)
		var gap_out := points[i].distance_to(after)
		ins.append(-direction * gap_in * amount)
		outs.append(direction * gap_out * amount)
	return [ins, outs]


## Adds a point [constant EXTEND_LENGTH] m ahead of the end, along the end's direction.
func extend_end() -> void:
	var points := _points()
	if points.is_empty():
		points = PackedVector3Array([Vector3.ZERO])
	var direction := Vector3.RIGHT
	if points.size() >= 2:
		direction = (points[-1] - points[-2]).normalized()
	points.append(points[-1] + direction * EXTEND_LENGTH)
	_replace_points(points, "Extend rail")


## Replaces the curve with a spiral that climbs [member shape_height] over
## [member shape_turns] turns of [member shape_width] across.
func make_spiral() -> void:
	var points := PackedVector3Array()
	var steps := maxi(8, ceili(shape_turns * 8.0))
	var radius := shape_width * 0.5
	for i in range(steps + 1):
		var t := float(i) / steps
		var angle := t * shape_turns * TAU
		points.append(Vector3(sin(angle) * radius, t * shape_height, (1.0 - cos(angle)) * radius))
	_replace_points(points, "Spiral rail")


## Replaces the curve with a wave [member shape_length] long that swings
## [member shape_width] side to side and bobs [member shape_height] up and down.
func make_wave() -> void:
	var points := PackedVector3Array()
	var steps := maxi(6, ceili(shape_turns * 6.0))
	for i in range(steps + 1):
		var t := float(i) / steps
		var angle := t * shape_turns * TAU
		points.append(Vector3(t * shape_length, sin(angle * 2.0) * shape_height * 0.5,
				sin(angle) * shape_width * 0.5))
	_replace_points(points, "Wave rail")


## Replaces the curve with one S-bend [member shape_length] long, [member shape_width] wide,
## dropping [member shape_height] from start to end.
func make_s_bend() -> void:
	var points := PackedVector3Array()
	var steps := 6
	for i in range(steps + 1):
		var t := float(i) / steps
		points.append(Vector3(t * shape_length, -t * shape_height,
				-cos(t * PI) * shape_width * 0.5 + shape_width * 0.5))
	_replace_points(points, "S-bend rail")


func _points() -> PackedVector3Array:
	var points := PackedVector3Array()
	if curve != null:
		for i in range(curve.point_count):
			points.append(curve.get_point_position(i))
	return points


## Swaps in a new curve through [param points] (one undo step in the editor).
func _replace_points(points: PackedVector3Array, action: String) -> void:
	var fresh := Curve3D.new()
	fresh.resource_local_to_scene = true
	if curve != null:
		fresh.bake_interval = curve.bake_interval
		fresh.up_vector_enabled = curve.up_vector_enabled
	for point in points:
		fresh.add_point(point)
	var old := curve
	var undo: Object = null
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var editor: Object = Engine.get_singleton("EditorInterface")
		undo = editor.call("get_editor_undo_redo")
	if undo == null:
		curve = fresh
		_watch_curve()
		_on_curve_changed()
		return
	undo.call("create_action", action)
	undo.call("add_do_property", self, &"curve", fresh)
	undo.call("add_do_method", self, &"_watch_curve")
	undo.call("add_undo_property", self, &"curve", old)
	undo.call("add_undo_method", self, &"_watch_curve")
	undo.call("commit_action")


## Path3D re-emits curve_changed for a swapped curve itself; this just rebuilds now.
func _watch_curve() -> void:
	_on_curve_changed()


## [param offset] kept on the rail: wrapped round a ring, clamped to the ends otherwise.
func _fit(offset: float) -> float:
	var total := length()
	if total <= 0.0:
		return 0.0
	return fposmod(offset, total) if is_loop() else clampf(offset, 0.0, total)


func _on_curve_changed() -> void:
	if not is_node_ready() or _smoothing or build_deferred:
		return
	if smooth:
		_apply_smoothing()
	_rebuild()


func _apply_smoothing() -> void:
	if curve == null or curve.point_count < 2:
		return
	var points := _points()
	var handles := smooth_handles(points, smooth_amount, curve.closed)
	_smoothing = true
	for i in range(points.size()):
		if not curve.get_point_in(i).is_equal_approx(handles[0][i]):
			curve.set_point_in(i, handles[0][i])
		if not curve.get_point_out(i).is_equal_approx(handles[1][i]):
			curve.set_point_out(i, handles[1][i])
	_smoothing = false


func _rebuild() -> void:
	# A hidden tube (an art rail: the art draws it, [RailArt]) is built when it is shown.
	_mesh_dirty = not _mesh_instance.visible
	_mesh_instance.mesh = null if _mesh_dirty else _build_mesh()
	if not Engine.is_editor_hint():
		_rebuild_snap_shapes()
		_rebuild_body()


func _build_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var total := length()
	if curve == null or curve.point_count < 2 or total <= 0.0:
		return mesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := maxi(2, ceili(total / TUBE_STEP) + 1)
	var radius := rail_thickness * 0.5
	var previous := PackedVector3Array()
	for r in range(rings):
		var frame := curve.sample_baked_with_rotation(total * r / (rings - 1), true, true)
		var ring := PackedVector3Array()
		for s in range(TUBE_SIDES):
			var angle := TAU * s / TUBE_SIDES
			ring.append(frame.origin + Vector3.DOWN * radius
					+ (frame.basis.x * cos(angle) + frame.basis.y * sin(angle)) * radius)
		if not previous.is_empty():
			_add_tube_piece(tool, previous, ring)
		previous = ring
	_add_posts(tool, total)
	tool.generate_normals()
	return tool.commit()


func _add_tube_piece(tool: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array) -> void:
	for s in range(TUBE_SIDES):
		var n := (s + 1) % TUBE_SIDES
		for v: Vector3 in [a[s], b[s], b[n], a[s], b[n], a[n]]:
			tool.add_vertex(v)


## Square posts straight down (the rail node's own down) every [member post_spacing] m.
func _add_posts(tool: SurfaceTool, total: float) -> void:
	if post_spacing <= 0.0 or post_length <= 0.0:
		return
	var half := rail_thickness * 0.2
	var count := floori(total / post_spacing) + 1
	var start := (total - (count - 1) * post_spacing) * 0.5
	for i in range(count):
		var top := curve.sample_baked(start + i * post_spacing, true) + Vector3.DOWN * rail_thickness
		var bottom := top + Vector3.DOWN * post_length
		var corners: Array[Vector3] = [Vector3(half, 0, half), Vector3(-half, 0, half),
				Vector3(-half, 0, -half), Vector3(half, 0, -half)]
		for k in range(corners.size()):
			var c0 := corners[k]
			var c1 := corners[(k + 1) % corners.size()]
			for v: Vector3 in [top + c0, bottom + c0, bottom + c1, top + c0, bottom + c1, top + c1]:
				tool.add_vertex(v)


func _rebuild_snap_shapes() -> void:
	var refit := _lift_out(_snap_area)
	for child in _snap_area.get_children():
		_snap_area.remove_child(child)
		child.queue_free()
	var total := length()
	if total > 0.0:
		for run: PackedVector3Array in _runs(Vector3.ZERO, minf(snap_segment_length, MAX_RUN)):
			_snap_area.add_child(_capsule_between(run[0], run[1]))
	refit.call()


## The solid tube: capsules of the tube's radius along its middle (the curve less the
## radius, straight down in the rail's own frame, as the mesh hangs), one per
## [constant BODY_STEP] m so tight coils stay round.
func _rebuild_body() -> void:
	if _body == null:
		_body = StaticBody3D.new()
		_body.name = "RailBody"
		_body.collision_mask = 0
		_body.set_meta(BODY_META, self)
		_body.set_meta(GrindEdges.NO_GRIND_META, true)
		add_child(_body, false, Node.INTERNAL_MODE_BACK)
	_body.collision_layer = PhysicsLayers.WORLD_MASK if solid else 0
	var refit := _lift_out(_body)
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var total := length()
	if total > 0.0:
		var radius := rail_thickness * 0.5
		for run: PackedVector3Array in _runs(Vector3.DOWN * radius, MAX_RUN):
			_body.add_child(_capsule_between(run[0], run[1], radius))
	refit.call()


## Takes [param holder] (the body or snap area, if in the tree) out of the tree while its
## capsules are swapped, and returns what puts it back where it was. Each shape added to a
## body already in its physics space made Jolt rebuild the body's whole compound shape, so a
## rail's few hundred capsules cost quadratically: measured 32 ms for 300 and 54 ms for 400
## capsules added in place, 0.6 ms for the same body filled first and added once (level 2's
## and level 3's rails were 40-55 ms of the frame that put the level into its view).
func _lift_out(holder: Node) -> Callable:
	var parent := holder.get_parent()
	if parent == null or not holder.is_inside_tree():
		return func() -> void: pass
	var internal := not parent.get_children(false).has(holder)
	var index := holder.get_index(true)
	parent.remove_child(holder)
	return func() -> void:
		if internal:
			parent.add_child(holder, false, Node.INTERNAL_MODE_BACK)
			return
		parent.add_child(holder)
		parent.move_child(holder, index)


## The curve (moved by [param shift]) as straight runs [from, to]: points every
## [constant BODY_STEP] m, each run as long as every point it passes stays within
## [constant RUN_TOLERANCE] of it, and no longer than [param longest].
func _runs(shift: Vector3, longest: float) -> Array[PackedVector3Array]:
	var runs: Array[PackedVector3Array] = []
	var total := length()
	var count := maxi(1, ceili(total / BODY_STEP))
	var points := PackedVector3Array()
	for i in range(count + 1):
		points.append(curve.sample_baked(total * i / count, true) + shift)
	var reach := maxi(1, floori(longest / (total / count)))
	var start := 0
	while start < count:
		var end := start + 1
		while end < count and end + 1 - start <= reach \
				and _straight(points, start, end + 1):
			end += 1
		runs.append(PackedVector3Array([points[start], points[end]]))
		start = end
	return runs


## True when every point between [param from] and [param to] lies within
## [constant RUN_TOLERANCE] of the line between them.
static func _straight(points: PackedVector3Array, from: int, to: int) -> bool:
	var a := points[from]
	var b := points[to]
	for k in range(from + 1, to):
		if Geometry3D.get_closest_point_to_segment(points[k], a, b).distance_to(points[k]) \
				> RUN_TOLERANCE:
			return false
	return true


func _on_mesh_visibility_changed() -> void:
	if _mesh_dirty and _mesh_instance.visible and is_node_ready():
		_mesh_dirty = false
		_mesh_instance.mesh = _build_mesh()


## The solid tube's physics body ([code]RailBody[/code]), or an invalid RID before it is built.
func body_rid() -> RID:
	return _body.get_rid() if _body != null else RID()


## The rail a hit [param collider] belongs to (its [code]RailBody[/code]), or null.
static func of_collider(collider: Object) -> GrindRail:
	if collider == null or not is_instance_valid(collider) or not collider is Node:
		return null
	var node := collider as Node
	if not node.has_meta(BODY_META):
		return null
	var rail: Variant = node.get_meta(BODY_META)
	return rail as GrindRail if rail is GrindRail else null


func _capsule_between(from: Vector3, to: Vector3, radius: float = -1.0) -> CollisionShape3D:
	if radius <= 0.0:
		radius = snap_radius
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = from.distance_to(to) + radius * 2.0
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	var dir := (to - from).normalized()
	var shape_basis := Basis.IDENTITY
	if dir.dot(Vector3.UP) < -MathLimits.NEAR_PARALLEL_DOT:
		shape_basis = Basis(Vector3.RIGHT, PI)
	elif not dir.is_zero_approx():
		shape_basis = Basis(Quaternion(Vector3.UP, dir))
	shape.transform = Transform3D(shape_basis, (from + to) * 0.5)
	return shape
