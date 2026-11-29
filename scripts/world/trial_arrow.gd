class_name TrialArrow
extends Node3D
## Points a [TimeTrial]'s rider at its Start ring (small) and, once the run is on, at the next ring.
##
## User 2026-11-29: "soon as you go through first checkpoint arrows point to the next and the
## arrows have color indicating the level", then "add back in the arrow pointing towards
## start of checkpint but makje it smaller": before Start a smaller arrow
## ([constant START_SHARE]) shows the way to the Start ring; from Start to End a full-size
## arrow in the course's [member TimeTrial.ring_colour] (the world's
## colour) bobs over the next ring, drawn through walls.
##
## [b]Guide.[/b] User 2026-11-29: "When checkpoints make the arrow omni directional in front of
## player so it doesnt disappear" and "Make pointing arrow colors stand out more": a second 3D
## arrow, [member guide], floats in front of the camera ([constant GUIDE_AHEAD] m ahead,
## [constant GUIDE_RISE] m up, so above the rider) and turns in any direction (behind, up, down)
## to point at the ring, so it never leaves the screen. It replaces the old screen-edge arrow,
## which is kept (in the colour, scaled) but no longer shown while the guide is on
## ([member show_edge]). Every arrow wears the course colour inside a white rim and a
## near-black outline ([constant RIM_COLOUR], [constant OUTLINE_COLOUR]), so it reads against
## any sky or wall. Built in code; [method mount] puts the edge arrow in a UI layer,
## [method point_at] / [method hide_all] drive it each frame.

## Height (m) of the arrow's tip over the ring's top.
const LIFT := 2.0
## Size of the world arrow (1: a 1.3 m head on a 1.4 m shaft).
const SIZE := 2.4
## Share of full size the arrows are while pointing at a course's Start.
const START_SHARE := 0.45
const BOB_HEIGHT := 0.5
const BOB_RATE := 1.2
const SPIN_RATE := 0.25
## The thin rim right around every arrow's fill.
const RIM_COLOUR := Color(1.0, 1.0, 1.0)
## The outline outside the rim.
const OUTLINE_COLOUR := Color(0.03, 0.03, 0.05)
## Distance (m) of the guide in front of the camera, and its lift on the camera's up
## (negative: low on the screen, in front of the board, clear of the HUD over the rider, and
## seen from above so its flat top shows the way).
const GUIDE_AHEAD := 6.0
const GUIDE_RISE := -2.9
## Size of the guide (1: a flat arrow 1.2 m wide and 2 m long).
const GUIDE_SIZE := 0.7
## Steepest the guide tips up or down (degrees): steeper and its flat top would turn edge-on.
const GUIDE_MAX_PITCH := 55.0
## The guide's smallest share of its size (before Start).
const GUIDE_MIN_SHARE := 0.75
## How much the guide pulses bigger (share of its size) and how often (Hz).
const GUIDE_PULSE := 0.08
const GUIDE_PULSE_RATE := 1.5
## Distance (px) of the edge arrow from the screen's edge.
const EDGE_MARGIN := 48.0
const EDGE_POINTS: Array[Vector2] = [Vector2(26, 0), Vector2(-14, -18), Vector2(-6, 0),
	Vector2(-14, 18)]
const EDGE_RIM_POINTS: Array[Vector2] = [Vector2(31, 0), Vector2(-17, -22), Vector2(-9, 0),
	Vector2(-17, 22)]
const EDGE_OUTLINE_POINTS: Array[Vector2] = [Vector2(37, 0), Vector2(-21, -27), Vector2(-13, 0),
	Vector2(-21, 27)]

## The arrow drawn over the ring.
var arrow: Node3D = null
## The arrow floating in front of the camera, pointing at the ring.
var guide: Node3D = null
## The arrow at the screen's edge (null until [method mount]).
var edge_arrow: Node2D = null
## Whether the screen-edge arrow shows while its ring is off screen (off: the guide points).
var show_edge: bool = false
## The colour both arrows wear.
var colour: Color = Color(1.0, 0.82, 0.3)

var _fill: StandardMaterial3D = null
var _outline: StandardMaterial3D = null
var _edge_fill: Polygon2D = null
var _edge_outline: Polygon2D = null
var _guide_fill: StandardMaterial3D = null
var _clock: float = 0.0
var _target: Vector3 = Vector3.ZERO
var _share: float = 1.0


func _ready() -> void:
	# Late, so the guide is placed after the camera has moved this frame.
	process_priority = 100
	_build()


func _process(delta: float) -> void:
	_clock += delta
	if guide != null and guide.visible:
		_place_guide()


## Paints every arrow's fill [param value] (inside the white rim and dark outline).
func set_colour(value: Color) -> void:
	colour = value
	if _fill != null:
		_fill.albedo_color = value
	if _guide_fill != null:
		_guide_fill.albedo_color = value
	if _edge_fill != null:
		_edge_fill.color = value


## Puts the edge arrow in [param layer] (a CanvasLayer or Control of the level's UI).
func mount(layer: Node) -> void:
	if edge_arrow == null or edge_arrow.get_parent() == layer:
		return
	if edge_arrow.get_parent() != null:
		edge_arrow.get_parent().remove_child(edge_arrow)
	layer.add_child(edge_arrow)


## Shows the arrow over [param ring] (and the edge arrow while it is off screen), at
## [param share] of full size (both arrows).
func point_at(ring: TrialRing, share: float = 1.0) -> void:
	if arrow == null:
		return
	arrow.scale = Vector3.ONE * SIZE * share
	if edge_arrow != null:
		edge_arrow.scale = Vector2.ONE * share
	var tip := ring.global_position + Vector3.UP * (ring.radius + LIFT * share)
	var bob := sin(_clock * TAU * BOB_RATE) * BOB_HEIGHT * share
	arrow.global_position = tip + Vector3.UP * bob
	arrow.rotation.y = fposmod(_clock * TAU * SPIN_RATE, TAU)
	arrow.visible = true
	_target = ring.global_position
	_share = share
	if guide != null:
		guide.visible = true
		_place_guide()
	_place_edge(tip)


## Hides every arrow.
func hide_all() -> void:
	if arrow != null:
		arrow.visible = false
	if guide != null:
		guide.visible = false
	if edge_arrow != null:
		edge_arrow.visible = false


## Floats the guide in front of the camera and turns it to point at the ring.
func _place_guide() -> void:
	if not is_inside_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		guide.visible = false
		return
	var view := camera.global_basis
	var spot := camera.global_position - view.z * GUIDE_AHEAD + view.y * GUIDE_RISE
	var to := _target - spot
	if to.length() < 0.01:
		return
	var flat := Vector2(to.x, to.z).length()
	var limit := tan(deg_to_rad(GUIDE_MAX_PITCH))
	if flat > 0.01 and absf(to.y) > flat * limit:
		to.y = signf(to.y) * flat * limit
	var up := Vector3.UP if absf(to.normalized().y) < 0.98 else view.z
	var pulse := 1.0 + sin(_clock * TAU * GUIDE_PULSE_RATE) * GUIDE_PULSE
	guide.global_transform = Transform3D(Basis.looking_at(to, up), spot)
	guide.scale = Vector3.ONE * GUIDE_SIZE * maxf(_share, GUIDE_MIN_SHARE) * pulse


func _place_edge(tip: Vector3) -> void:
	if edge_arrow == null or not edge_arrow.is_inside_tree():
		return
	edge_arrow.visible = false
	if not show_edge and guide != null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var view := get_viewport().get_visible_rect().size
	var inner := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	var spot := camera.unproject_position(tip)
	var behind := camera.is_position_behind(tip)
	if not behind and inner.has_point(spot):
		return
	var centre := inner.get_center()
	var dir := spot - centre
	if behind:
		dir = Vector2(-1.0 if dir.x > 0.0 else 1.0, 0.0)
	if dir.length() < 0.001:
		return
	dir = dir.normalized()
	var half := inner.size * 0.5
	var reach := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	edge_arrow.position = centre + dir * reach
	edge_arrow.rotation = dir.angle()
	edge_arrow.visible = true


func _build() -> void:
	arrow = Node3D.new()
	arrow.name = "Pointer"
	arrow.top_level = true
	arrow.scale = Vector3.ONE * SIZE
	add_child(arrow)
	_fill = _fill_material(10, 0.05, 0.13)
	_outline = _fill.next_pass as StandardMaterial3D
	var head := CylinderMesh.new()
	head.top_radius = 0.9
	head.bottom_radius = 0.0
	head.height = 1.3
	head.radial_segments = 24
	head.material = _fill
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.3
	shaft.bottom_radius = 0.3
	shaft.height = 1.4
	shaft.radial_segments = 16
	shaft.material = _fill
	for part: Array in [["Head", head, 0.65], ["Shaft", shaft, 2.0]]:
		var node := MeshInstance3D.new()
		node.name = part[0] as String
		node.mesh = part[1] as Mesh
		node.position = Vector3.UP * (part[2] as float)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arrow.add_child(node)
	_build_guide()
	edge_arrow = Node2D.new()
	edge_arrow.name = "TrialEdgeArrow"
	_edge_outline = Polygon2D.new()
	_edge_outline.polygon = PackedVector2Array(EDGE_OUTLINE_POINTS)
	_edge_outline.color = OUTLINE_COLOUR
	var rim := Polygon2D.new()
	rim.polygon = PackedVector2Array(EDGE_RIM_POINTS)
	rim.color = RIM_COLOUR
	_edge_outline.add_child(rim)
	edge_arrow.add_child(_edge_outline)
	_edge_fill = Polygon2D.new()
	_edge_fill.polygon = PackedVector2Array(EDGE_POINTS)
	edge_arrow.add_child(_edge_fill)
	set_colour(colour)
	hide_all()


## An unshaded fill drawn over the world at [param priority], with a white rim pass grown
## [param rim] and a dark outline pass grown [param outline] (in the mesh's own units).
func _fill_material(priority: int, rim: float, outline: float) -> StandardMaterial3D:
	var fill := StandardMaterial3D.new()
	fill.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill.no_depth_test = true
	fill.render_priority = priority
	var rim_pass := _shell(RIM_COLOUR, rim, priority - 1)
	fill.next_pass = rim_pass
	rim_pass.next_pass = _shell(OUTLINE_COLOUR, outline, priority - 2)
	return fill


func _shell(shade: Color, grow_by: float, priority: int) -> StandardMaterial3D:
	var shell := StandardMaterial3D.new()
	shell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shell.cull_mode = BaseMaterial3D.CULL_FRONT
	shell.grow = true
	shell.grow_amount = grow_by
	shell.no_depth_test = true
	shell.render_priority = priority
	shell.albedo_color = shade
	return shell


## The guide: an arrow along its -Z (head first), drawn over everything.
func _build_guide() -> void:
	guide = Node3D.new()
	guide.name = "Guide"
	guide.top_level = true
	guide.scale = Vector3.ONE * GUIDE_SIZE
	add_child(guide)
	_guide_fill = _fill_material(20, 0.06, 0.15)
	# Flat (a thick plate seen from above), head first along -Z.
	var head := PrismMesh.new()
	head.size = Vector3(1.2, 0.9, 0.3)
	head.material = _guide_fill
	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.45, 1.1, 0.3)
	shaft.material = _guide_fill
	# Tip at -1.0 m, the middle of the arrow about the guide's own origin.
	for part: Array in [["Head", head, -0.55], ["Shaft", shaft, 0.45]]:
		var node := MeshInstance3D.new()
		node.name = part[0] as String
		node.mesh = part[1] as Mesh
		node.rotation.x = -PI * 0.5
		node.position = Vector3.BACK * (part[2] as float)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		guide.add_child(node)


func _exit_tree() -> void:
	if edge_arrow != null and is_instance_valid(edge_arrow) and edge_arrow.get_parent() != null \
			and edge_arrow.get_parent() != self:
		edge_arrow.queue_free()
