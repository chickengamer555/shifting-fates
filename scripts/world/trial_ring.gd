@tool
class_name TrialRing
extends MeshInstance3D
## One ring of a [TimeTrial]: the start, a checkpoint or the end. Its role comes from its
## name (see [method role_of]): [code]Start[/code], [code]Checkpoint1[/code],
## [code]Checkpoint2[/code] ... and [code]End[/code].
##
## The ring stands in the node's local XY plane: ride through its hole along its blue (Z)
## axis, either way. Move, turn and scale-free resize it ([member radius]) in the editor; it
## draws there with its name above it. The node itself is the hoop (its mesh is the torus),
## so what you select and drag in the editor is exactly what is drawn.
## [br]In the game the [TimeTrial] sets [member state]: only the ring to ride through next
## shows (it glows); the rings still to come and the passed ones are hidden, so a
## checkpoint appears only once the ring before it is ridden through.
## [br]The ring to ride through next turns to face the rider (user 2026-11-28: 'make
## checkpoints for routes omnidirectional. They pivot and turn so wherever you're going to
## them they turn and adjust so you can go in front on'): see [member turns_to_rider]. The
## way it stands in the editor is only where it starts.
## [br]A small chrome orb floats in the middle of the hole (user 2026-11-29: 'each checkpoints
## had a little thing in the middle players can grapple to to make it easier'): its body is
## on the hook-target layer ([constant PhysicsLayers.HOOK_TARGET_MASK]), which the grapple
## hits and the skater rides through. A hook on it zips the rider straight through the ring
## ([method GrappleAbility] Ring hooks). It is there only while the ring shows
## ([member hook_target]); it brightens while the crosshair is on it ([member aimed]).

enum Role { START, CHECKPOINT, END }
enum State { WAITING, NEXT, PASSED }

## Thickness (m) of the ring's tube.
const TUBE := 0.35
const START_COLOUR := Color(0.35, 1.0, 0.55)
const CHECKPOINT_COLOUR := Color(1.0, 0.82, 0.3)
const END_COLOUR := Color(1.0, 0.35, 0.4)
## How far Start's shade goes towards white, and how much darker End's is
## ([method role_colour]).
const START_LIGHTEN := 0.25
const END_DARKEN := 0.3
## Brightness of the ring's glow per state: a soft glow under the metal, so it reads from
## afar and still looks made of the world's stuff.
const GLOW := {State.WAITING: 0.3, State.NEXT: 0.6, State.PASSED: 0.0}
## The ring's metal: shiny, like the worlds' chrome and gold art.
const METALLIC := 0.85
const ROUGHNESS := 0.22
## The hook orb: drawn radius (m), the radius of its body a hook sticks to (bigger, so it is
## easy to hit from far off), how fast it spins (rad/s) and bobs.
const ORB_RADIUS := 0.8
## Radius (m) of the thin halo hoop that spins round the orb.
const HALO_RADIUS := 1.5
const ORB_HIT_RADIUS := 1.6
const ORB_SPIN := 1.6
const ORB_PULSE := 3.0
## Glow of the orb while plain and while the crosshair is on it.
const ORB_GLOW := 0.8
const ORB_AIMED_GLOW := 2.5
## Opacity per state.
const ALPHA := {State.WAITING: 0.35, State.NEXT: 1.0, State.PASSED: 0.0}

## Radius (m) of the hole to ride through (to the middle of the tube).
@export var radius: float = 5.0:
	set(value):
		radius = maxf(value, 0.5)
		_rebuild()

## In the game, the ring to ride through next pivots about its middle to face the rider
## ([method face]), easing round at [member turn_rate]; within [member lock_distance] of it
## the rider finds it holding still, so a ride through it is never miscounted.
@export var turns_to_rider: bool = true
## How quickly (1/s) the ring eases round to face the rider (63 % of the way in 1/rate s).
@export var turn_rate: float = 4.0
## Closer than this (m, from the ring's middle, plus its hole's radius) it stops turning.
@export var lock_distance: float = 6.0

## A hookable orb in the middle of the hole (see the class notes). Off: no orb, no body.
@export var hook_target: bool = true:
	set(value):
		hook_target = value
		_paint()

## True while the grapple's crosshair is on this ring's orb (the [GrappleAbility] sets it):
## the orb glows brighter and grows a little.
var aimed: bool = false:
	set(value):
		if aimed != value:
			aimed = value
			_paint()

## Where the ring stood when the game started (its editor placement).
var rest_transform: Transform3D = Transform3D.IDENTITY

## False while its course is put away ([member TimeTrial.active]): the ring is not drawn.
var course_shown: bool = true:
	set(value):
		course_shown = value
		_paint()

## Where the ring is in its trial (set by the [TimeTrial] in the game).
var state: State = State.WAITING:
	set(value):
		state = value
		_paint()

var _label: Label3D = null
var _material: StandardMaterial3D = null
## The orb's body: made straight on the [PhysicsServer3D] (no node), unscaled at the hole's
## middle whatever the ring's own scale (Jolt can't take an unevenly scaled sphere, and a
## child body inherits the ring's scale even top_level). Its collider object is this ring.
var _orb_body: RID = RID()
var _orb_shape: SphereShape3D = null
var _orb_layer: int = 0
var _orb: MeshInstance3D = null
var _orb_material: StandardMaterial3D = null
var _orb_clock: float = 0.0


## Group every ring joins in the game (the grapple's ring magnet looks through it).
const GROUP := &"trial_rings"


func _ready() -> void:
	rest_transform = global_transform
	if not Engine.is_editor_hint():
		add_to_group(GROUP)
	_rebuild()
	renamed.connect(_rebuild)


func _process(delta: float) -> void:
	if _orb == null:
		return
	# The orb stands apart from the ring's own transform (top_level): a ring scaled unevenly
	# in the editor must not squash it. It and its body only follow the hole's middle.
	if _orb_body.is_valid() and _orb_layer != 0:
		PhysicsServer3D.body_set_state(_orb_body, PhysicsServer3D.BODY_STATE_TRANSFORM,
				Transform3D(Basis.IDENTITY, global_position))
	if not _orb.visible:
		return
	_orb_clock += delta
	var grow := 1.25 if aimed else 1.0
	var beat := 1.0 + 0.08 * sin(_orb_clock * ORB_PULSE)
	_orb.global_transform = Transform3D(Basis(Vector3.UP, _orb_clock * ORB_SPIN)
			* Basis.from_scale(Vector3.ONE * grow * beat), global_position)


## The ring whose hook orb [param collider] is (a grapple hit), or null.
static func of_hook_collider(collider: Object) -> TrialRing:
	return collider as TrialRing


## The middle of the hole (world), where the hook orb floats.
func hook_point() -> Vector3:
	return global_position


## True while the orb is out and can be hooked.
func hook_target_live() -> bool:
	return _orb_body.is_valid() and _orb_layer != 0


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_WORLD:
			if _orb_body.is_valid():
				PhysicsServer3D.body_set_space(_orb_body, get_world_3d().space)
		NOTIFICATION_EXIT_WORLD:
			if _orb_body.is_valid():
				PhysicsServer3D.body_set_space(_orb_body, RID())
		NOTIFICATION_PREDELETE:
			if _orb_body.is_valid():
				PhysicsServer3D.free_rid(_orb_body)
				_orb_body = RID()


## What a ring named [param ring_name] is: [code]Start[/code] / [code]Begin[/code] (any case)
## is the start, [code]End[/code] / [code]Finish[/code] the end, anything else a checkpoint.
static func role_of(ring_name: String) -> Role:
	var lower := ring_name.to_lower()
	if lower.begins_with("start") or lower.begins_with("begin"):
		return Role.START
	if lower.begins_with("end") or lower.begins_with("finish"):
		return Role.END
	return Role.CHECKPOINT


## The number in a checkpoint's name ([code]Checkpoint12[/code] is 12; none is 0).
static func number_of(ring_name: String) -> int:
	var digits := ""
	for i in range(ring_name.length() - 1, -1, -1):
		var c := ring_name[i]
		if not c.is_valid_int():
			break
		digits = c + digits
	return digits.to_int() if not digits.is_empty() else 0


## This ring's role (from its name).
func role() -> Role:
	return role_of(String(name))


## Where a move from [param from] to [param to] (world) went through the hole, as a
## fraction 0..1 of the move, or -1 when it did not.
func crossed_at(from: Vector3, to: Vector3) -> float:
	var local_from := to_local(from)
	var local_to := to_local(to)
	if signf(local_from.z) == signf(local_to.z) or is_equal_approx(local_from.z, local_to.z):
		return -1.0
	var t := local_from.z / (local_from.z - local_to.z)
	var hit := local_from.lerp(local_to, t)
	if Vector2(hit.x, hit.y).length() > radius:
		return -1.0
	return t


## Turns the ring a step toward facing [param rider] (world; its hole's axis along the line
## from the rider to the ring's middle) over [param delta] s, unless it is off
## ([member turns_to_rider]), in the editor, or the rider is within [method locked_within].
func face(rider: Vector3, delta: float) -> void:
	if not turns_to_rider or Engine.is_editor_hint():
		return
	var to_ring := global_position - rider
	if to_ring.length() <= locked_within() or to_ring.is_zero_approx():
		return
	var scale_now := global_basis.get_scale()
	var now := global_basis.orthonormalized()
	# Either face of the hole will do: turn the nearer one to the rider.
	var axis := to_ring.normalized()
	if now.z.dot(axis) < 0.0:
		axis = -axis
	var up := now.y
	if absf(up.dot(axis)) > 0.98:
		up = now.x.cross(axis)
	var want := Basis.looking_at(-axis, up)
	var weight := 1.0 - exp(-turn_rate * delta)
	var turned := Quaternion(now).slerp(Quaternion(want), weight)
	global_basis = Basis(turned).scaled_local(scale_now)


## How near (m) the rider gets before the ring stops turning: [member lock_distance] past
## its hole's edge.
func locked_within() -> float:
	return radius * global_basis.get_scale().x + lock_distance


## The colour a ring of [param ring_role] wears on a course of [param base] (the world's
## colour, [member TimeTrial.ring_colour]): checkpoints wear it, Start a lighter shade
## ([constant START_LIGHTEN] towards white), End a deeper one (more saturated, darker by
## [constant END_DARKEN]), so the three read apart and all belong to the world.
static func role_colour(ring_role: Role, base: Color) -> Color:
	match ring_role:
		Role.START:
			return base.lerp(Color.WHITE, START_LIGHTEN)
		Role.END:
			return Color.from_hsv(base.h, minf(base.s * 1.25 + 0.1, 1.0), base.v * (1.0 - END_DARKEN))
	return base


## True while the ring is drawn (in the game: it is the next to ride through and its course
## is out).
func is_shown() -> bool:
	return is_visible_in_tree() and mesh != null


## Redraws the ring in its course's colour (the [TimeTrial] calls it when that changes).
func repaint() -> void:
	_paint()


func _colour() -> Color:
	var trial := get_parent() as TimeTrial
	if trial != null:
		return role_colour(role(), trial.ring_colour)
	match role():
		Role.START:
			return START_COLOUR
		Role.END:
			return END_COLOUR
	return CHECKPOINT_COLOUR


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _material == null:
		# Older rings drew their hoop in an internal child "Ring" (and an editor script reload
		# could strand it): clear any such leftovers, the node is the hoop now.
		for child in get_children(true):
			if child.name in [&"Ring", &"Name"] and get_children().find(child) < 0:
				child.queue_free()
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_material = StandardMaterial3D.new()
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.metallic = METALLIC
		_material.roughness = ROUGHNESS
		_material.emission_enabled = true
		material_override = _material
		_label = Label3D.new()
		_label.name = "Name"
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.font_size = 96
		_label.outline_size = 24
		add_child(_label, false, Node.INTERNAL_MODE_FRONT)
		_build_orb()
	mesh = hoop_mesh(radius)
	_label.text = String(name)
	_label.position = Vector3(0.0, radius + 1.2, 0.0)
	_label.visible = Engine.is_editor_hint()
	_paint()


func _build_orb() -> void:
	if not Engine.is_editor_hint():
		_orb_shape = SphereShape3D.new()
		_orb_shape.radius = ORB_HIT_RADIUS
		_orb_body = PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(_orb_body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(_orb_body, _orb_shape.get_rid())
		PhysicsServer3D.body_set_collision_layer(_orb_body, 0)
		PhysicsServer3D.body_set_collision_mask(_orb_body, 0)
		PhysicsServer3D.body_attach_object_instance_id(_orb_body, get_instance_id())
		PhysicsServer3D.body_set_state(_orb_body, PhysicsServer3D.BODY_STATE_TRANSFORM,
				Transform3D(Basis.IDENTITY, global_position))
		PhysicsServer3D.body_set_space(_orb_body, get_world_3d().space)
	_orb = MeshInstance3D.new()
	_orb.name = "HookOrb"
	_orb.top_level = true
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A faceted gem, not a smooth ball: its flat faces flash the sky like the menus' chrome.
	var gem := SphereMesh.new()
	gem.radius = ORB_RADIUS
	gem.height = ORB_RADIUS * 2.0
	gem.radial_segments = 8
	gem.rings = 4
	_orb.mesh = gem
	_orb_material = StandardMaterial3D.new()
	_orb_material.metallic = 1.0
	_orb_material.roughness = 0.08
	_orb_material.emission_enabled = true
	_orb_material.rim_enabled = true
	_orb_material.rim = 1.0
	_orb_material.rim_tint = 0.2
	_orb.material_override = _orb_material
	add_child(_orb, false, Node.INTERNAL_MODE_FRONT)
	_orb.global_transform = Transform3D(Basis.IDENTITY, global_position)
	# A thin hoop round the orb, spinning on a tilt: it reads as "aim here" from afar.
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hoop := TorusMesh.new()
	hoop.inner_radius = HALO_RADIUS - 0.07
	hoop.outer_radius = HALO_RADIUS + 0.07
	hoop.rings = 32
	hoop.ring_segments = 6
	halo.mesh = hoop
	halo.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	halo.material_override = _orb_material
	_orb.add_child(halo)


## A torus of hole radius [param hole_radius] standing in the local XY plane (hole along Z).
## [TorusMesh] lies flat with its hole along Y; its arrays are turned a quarter round X.
static func hoop_mesh(hole_radius: float) -> ArrayMesh:
	var torus := TorusMesh.new()
	torus.inner_radius = hole_radius - TUBE
	torus.outer_radius = hole_radius + TUBE
	torus.rings = 48
	var arrays := torus.get_mesh_arrays()
	var turn := Basis(Vector3.RIGHT, PI * 0.5)
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	for i in points.size():
		points[i] = turn * points[i]
		normals[i] = turn * normals[i]
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var hoop := ArrayMesh.new()
	hoop.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return hoop


func _paint() -> void:
	if _material == null:
		return
	var colour := _colour()
	var shown := State.NEXT if Engine.is_editor_hint() else state
	colour.a = ALPHA[shown]
	_material.albedo_color = colour
	_material.emission = colour
	_material.emission_energy_multiplier = GLOW[shown]
	# In the game only the ring to ride through next shows: the next appears once it is passed.
	visible = course_shown and shown == State.NEXT
	if _label != null:
		_label.modulate = Color(colour, 1.0)
	_paint_orb(colour)


func _paint_orb(colour: Color) -> void:
	if _orb == null:
		return
	var out := hook_target and visible
	_orb.visible = out
	# Only the orb of the ring shown in the game is hookable (a hidden body still collides).
	var live := out and not Engine.is_editor_hint()
	_orb_layer = PhysicsLayers.HOOK_TARGET_MASK if live else 0
	if _orb_body.is_valid():
		PhysicsServer3D.body_set_collision_layer(_orb_body, _orb_layer)
		if live:
			PhysicsServer3D.body_set_state(_orb_body, PhysicsServer3D.BODY_STATE_TRANSFORM,
					Transform3D(Basis.IDENTITY, global_position))
	var tint := Color(colour, 1.0).lerp(Color.WHITE, 0.35)
	_orb_material.albedo_color = tint
	_orb_material.emission = Color(colour, 1.0)
	_orb_material.emission_energy_multiplier = ORB_AIMED_GLOW if aimed else ORB_GLOW
