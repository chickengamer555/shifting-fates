@tool
class_name Portal
extends Node3D
## An opening of light that is a window into another world: the way out of a level (opened
## once its point goal is reached) or the way the player came in (open from the start).
##
## Hidden and closed until [method open]; once open it never closes. Opening mounts
## [member preview_scene] in its own world inside [code]PreviewViewport[/code] and blooms the
## opening out from a point of light. While open, the preview camera copies the viewer's
## camera, re-expressed relative to the opening and carried over to [member preview_view] in
## the other world, and the [code]Surface[/code] shader
## ([code]scenes/world/shaders/portal.gdshader[/code]) samples that render in screen space:
## the opening reads as a hole through to the other world, with parallax.
## [br]With [member opens_onto] set, the view is the matching portal of the preview world,
## found from its art's markers by [PortalPlacement] (the same rule the levels place their
## portals by), instead of [member preview_view]: an exit opens onto the next world's way
## in, a way in onto the previous world's exit, so looking through is exactly what the
## player rides into.
## [br]With [member auto_rim_color] the rim takes the other world's main colour
## ([method dominant_color] of its render) a moment after opening.
## [br]Both faces of the opening are windows: from behind, the view is of the other world
## behind its matching portal, as if the two portals were one doorway. [member open_face]
## can close one face: from there the portal is not drawn, ridden, pulled or hooked through.
## [br]The [code]Trigger[/code] (layer 5 [code]trigger[/code], watching layer 2
## [code]player[/code]), deep enough that even a dash cannot skip it, emits [signal entered]
## each time a player body comes into an open, [member enterable] portal (from either
## face) and [signal exited] when it leaves. Works headless: the viewport simply renders
## nothing.
## [br]In the editor a portal is drawn fully open ([method show_for_editor]) so it can be
## seen while it is placed (move/rotate gizmo) and sized ([member opening_radius], or the
## scale gizmo: a uniform scale is folded into the radius when the game runs, see
## [method folded]). A placed portal ([member follow_art_marker] off) in a level scene is
## recorded in [PortalLayout] when the scene is saved, so a portal in another world opening
## onto it looks out of exactly where it was placed.

## A player body came into the open, enterable portal (from either face).
signal entered
## A player body left the portal's trigger.
signal exited

## Which portal of the preview world this one opens onto (see [member opens_onto]).
enum OtherEnd { NONE, WAY_IN, EXIT }
## The faces of the opening that are open ([member open_face]): both, or only the side the
## portal's +Z (blue axis) points to, or only the side its -Z points to.
enum OpenFace { BOTH, PLUS_Z, MINUS_Z }

## Radius (m) of a free-standing portal's opening ([member opening_radius]'s default).
## A portal filling a ring of the art takes the ring's size instead.
const DEFAULT_RADIUS := 2.1
## Height of the opening's centre above the portal's origin (metres): the opening's lowest
## point stays half a metre off the floor.
const CENTRE_HEIGHT := DEFAULT_RADIUS + 0.5
## Quad half-side, trigger size and glow reach per metre of [member opening_radius].
const QUAD_PER_RADIUS := 2.5 / 1.4
const TRIGGER_PER_RADIUS := Vector2(2.8 / 1.4, 3.6 / 1.4)
const TRIGGER_DEPTH := 3.0
const GLOW_PER_RADIUS := 8.0 / 1.4
## How far (m) the glow stands in front of the opening.
const GLOW_FORWARD := 0.5
## A viewer in line with the opening sees it clear (no rim, mist or ripple over the view)
## from [constant CLEAR_REACH] m from it, fully clear at [constant CLEAR_FULL] m, so the
## last frames before riding through already look exactly like the world beyond.
const CLEAR_REACH := 3.0
const CLEAR_FULL := 1.0
## Within this many radii of the opening the view through renders at full resolution, so
## it is as sharp as the world it turns into.
const SHARP_REACH := 4.0
## Farther out the view through renders at most at this share of the screen's size.
const MAX_FAR_SCALE := 0.5
## Motes: the share flowing while no rider is drawn in, and the speed-up while one is.
const MOTES_REST_RATIO := 0.6
const MOTES_PULL_SPEED := 1.8
## Half-width (opening radii) of the slab the motes are born in: most of [PortalPull]'s
## catch cone at its far end.
const MOTES_WIDTH := 2.4
## Frames the preview renders before its colour is read for the rim.
const RIM_SAMPLE_DELAY_FRAMES := 12
## Side of the thumbnail the main colour is counted on.
const COLOR_SAMPLE_SIZE := 24
## Hue buckets for [method dominant_color]; one more bucket holds the greys.
const HUE_BUCKETS := 12
## Pixels less saturated than this count as grey (white, black, fog).
const GREY_SATURATION := 0.18
## Pixels darker than this are ignored: shadows say little about a world's colour.
const MIN_VALUE := 0.12
## Rim colours read from portal views, kept between runs: reading a render back from the
## GPU stalls a frame, so each world's colour is read once per install.
const RIM_COLORS_PATH := "user://portal_rim_colors.cfg"
## Microseconds a frame may spend putting a prewarmed preview's art into its world
## ([method prewarm] spreads it; at least one piece goes in each frame).
const PREVIEW_STEP_USEC := 6000
const RIM_COLORS_SECTION := "rim"

## Scene shown through the portal, e.g. the next level's art. Optional.
@export var preview_scene: PackedScene = null
## Where, inside [member preview_scene], the viewer stands when standing at the opening's
## centre facing through it (the portal's -Z). Seen from elsewhere, the preview camera moves
## with the viewer around this point. Replaced when [member opens_onto] is set.
@export var preview_view: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 0.0))
## The portal of [member preview_scene] this one opens onto; NONE keeps
## [member preview_view].
@export var opens_onto: OtherEnd = OtherEnd.NONE
## With [member opens_onto] EXIT: the name of the exit portal node it opens onto, when that
## is not [code]Portal[/code] (the gold ending's way in looks out of level 8's
## [code]GoldPortal[/code]).
@export var opens_onto_name: String = ""
## Preview render size as a fraction of the screen's size (keeps the screen's aspect).
@export_range(0.25, 1.0) var preview_scale: float = 0.75
## Seconds the opening takes to bloom out from a point once [method open] is called.
@export var open_seconds: float = 1.2
## False for a way in: the player can pass through without anything happening.
@export var enterable: bool = true
## Colour of the rim's light and mist (see [member auto_rim_color]).
@export_group("Look")
## Colour of the rim's light, mist and glow light. Replaced in the game by the other world's
## main colour while [member auto_rim_color] is on.
@export var rim_color: Color = Color(1.0, 0.86, 0.62):
	set(value):
		rim_color = value
		_apply_look()
## On: the game sets [member rim_color] from the other world's render shortly after opening.
## Off: your [member rim_color] is kept.
@export var auto_rim_color: bool = true
## The rim's hot centre runs towards this colour...
@export var rim_core_color: Color = Color.WHITE:
	set(value):
		rim_core_color = value
		_apply_look()
## ...by this much (0: the rim is all [member rim_color]).
@export_range(0.0, 1.0) var rim_core_mix: float = 0.55:
	set(value):
		rim_core_mix = value
		_apply_look()
## Brightness of the rim and mist.
@export_range(0.0, 10.0, 0.05, "or_greater") var glow_energy: float = 1.6:
	set(value):
		glow_energy = value
		_apply_look()
## Width (m) of the rim of light.
@export_range(0.02, 2.0, 0.01, "or_greater", "suffix:m") var rim_width: float = 1.0 / 9.0:
	set(value):
		rim_width = maxf(value, 0.01)
		_apply_look()
## How far (m) the rim wobbles in and out...
@export_range(0.0, 2.0, 0.01, "or_greater", "suffix:m") var rim_wobble: float = 0.35:
	set(value):
		rim_wobble = value
		_apply_look()
## ...and how fast.
@export_range(0.0, 5.0, 0.01, "or_greater") var rim_wobble_speed: float = 0.35:
	set(value):
		rim_wobble_speed = value
		_apply_look()
## How much mist frays out from the rim.
@export_range(0.0, 3.0, 0.01, "or_greater") var mist_amount: float = 0.8:
	set(value):
		mist_amount = value
		_apply_look()
## Brightness of the sparks drifting on the surface.
@export_range(0.0, 10.0, 0.05, "or_greater") var sparkle_amount: float = 2.0:
	set(value):
		sparkle_amount = value
		_apply_look()
## On: the sparkles take the rim's colour (towards white). Off: [member sparkle_color].
@export var sparkles_follow_rim: bool = true:
	set(value):
		sparkles_follow_rim = value
		_apply_look()
@export var sparkle_color: Color = Color.WHITE:
	set(value):
		sparkle_color = value
		_apply_look()
## On: the world seen through is tinted with [member rim_color]. Off: [member view_tint].
@export var view_tint_follows_rim: bool = true:
	set(value):
		view_tint_follows_rim = value
		_apply_look()
## The world seen through the opening is tinted towards this colour (see
## [member view_tint_follows_rim])...
@export var view_tint: Color = Color(0.6, 0.02, 0.08):
	set(value):
		view_tint = value
		_apply_look()
## ...by this much (0: the other world shows untinted).
@export_range(0.0, 1.0) var view_tint_amount: float = 0.0:
	set(value):
		view_tint_amount = value
		_apply_look()
## Share of the view through painted flat in the tint colour (see
## [member view_tint_follows_rim]), whatever the world beyond looks like: level 8's black
## portal shows black over the white void, its gold one gold over the black void (user
## 2026-11-29: "left portal is white (should be black) right portal is black (should be
## gold)"). It clears with the rest of the haze as the viewer reaches the opening.
@export_range(0.0, 1.0) var view_fill: float = 0.0:
	set(value):
		view_fill = value
		_apply_look()
## How dark the world beyond is shaded near the rim (0: not at all).
@export_range(0.0, 1.0) var edge_shade: float = 0.3:
	set(value):
		edge_shade = value
		_apply_look()
## Strength of the light the portal casts around it when fully open.
@export_range(0.0, 20.0, 0.1, "or_greater") var light_energy: float = 2.0:
	set(value):
		light_energy = value
		_apply_look()

@export_group("Motes")
## Motes drifting into the opening show where it catches a rider.
@export var motes_enabled: bool = true:
	set(value):
		motes_enabled = value
		_apply_look()
## On: motes take [member rim_color]. Off: [member motes_color].
@export var motes_follow_rim: bool = true:
	set(value):
		motes_follow_rim = value
		_apply_look()
@export var motes_color: Color = Color(1.0, 0.86, 0.62, 0.9):
	set(value):
		motes_color = value
		_apply_look()
## Motes per face.
@export_range(1, 500, 1, "or_greater") var motes_amount: int = 72:
	set(value):
		motes_amount = maxi(value, 1)
		_apply_look()
## Size (m) of each mote.
@export_range(0.01, 2.0, 0.01, "or_greater", "suffix:m") var motes_size: float = 0.22:
	set(value):
		motes_size = value
		_apply_look()
## Seconds a mote takes to drift into the opening.
@export_range(0.1, 10.0, 0.05, "or_greater", "suffix:s") var motes_lifetime: float = 1.8:
	set(value):
		motes_lifetime = maxf(value, 0.1)
		_apply_look()
## How far out (opening radii) the motes are born.
@export_range(0.5, 10.0, 0.05, "or_greater") var motes_reach: float = 3.5:
	set(value):
		motes_reach = value
		_apply_look()

@export_group("Placement")
## Radius (m) of the opening. At run time the frame is never scaled: the surface, trigger
## and glow are resized instead, so the view through and the ride through stay true to scale
## (a scale given in the editor is folded in here, see [method folded]).
@export_range(0.5, 30.0, 0.05, "or_greater", "suffix:m") var opening_radius: float = \
		DEFAULT_RADIUS:
	set(value):
		opening_radius = maxf(value, 0.1)
		_apply_radius()
## True: the level stands this portal at its art's markers ([PortalPlacement]). False:
## it stays exactly where it is placed in the level scene, at the size set here.
@export var follow_art_marker: bool = true
## Which face of the opening is a way through (see [enum OpenFace]): BOTH, or only the
## side its blue +Z axis points to, or only the side -Z points to. From a closed face the
## portal is not there at all: no window or motes drawn, no ride through, no pull, and a
## hook or rope passes the opening by. Level 7's way in lies flat a little over the floor
## with its -Z up: only its top face is open, so from under it the island above is seen
## and hooked (user, 2026-11-29: "i can zip onto the bottom of the floating island").
@export var open_face: OpenFace = OpenFace.BOTH
@export_group("", "")
## Where portals placed in other worlds stand; null: [method PortalLayout.shared].
var layout: PortalLayout = null

## True once [method open] has been called.
var is_open: bool = false

## True once the preview is fully mounted (all its art in, the view placed).
var _preview_mounted: bool = false
## The mounted preview's root (the other world's art, in [code]PreviewViewport[/code]'s world).
var _preview_root: Node3D = null
## A preview being put in a piece per frame ([method prewarm]): its root (in the world, the
## art's pieces held back) and the pieces still to go in with their parents.
var _pending_preview: Node = null
var _pending_pieces: Array[Array] = []
var _asleep: bool = false
var _material: ShaderMaterial = null
var _frames_until_rim_sample: int = -1
## How far open the opening is drawn (0..1).
var _openness: float = 0.0
## Rim colours read this run (or kept from earlier runs), by [method _rim_key].
static var _rim_colors: Dictionary[String, Color] = {}
static var _rim_colors_loaded: bool = false

@onready var _surface: MeshInstance3D = $Surface
@onready var _glow: OmniLight3D = $Glow
@onready var _viewport: SubViewport = $PreviewViewport
@onready var _preview_camera: Camera3D = $PreviewViewport/PreviewCamera
@onready var _trigger: Area3D = $Trigger
## Motes drifting into the opening from in front of each face ([code]MotesFront[/code],
## [code]MotesBack[/code]): the hint of where the portal catches a rider.
var _motes: Array[GPUParticles3D] = []


func _ready() -> void:
	set_meta("verify_unit", "Portal")
	set_process(false)
	if Engine.is_editor_hint():
		_dress()
		show_for_editor()
		return
	_fold_scale()
	visible = false
	_dress()
	_trigger.body_entered.connect(_on_trigger_body_entered)
	_trigger.body_exited.connect(_on_trigger_body_exited)


func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE and Engine.is_editor_hint():
		var root := get_tree().edited_scene_root if is_inside_tree() else null
		if root != null and get_parent() == root:
			PortalLayout.save_scene(root)


## Draws the portal fully open with a soft fill in the rim's colour where the other world
## will show, and its motes flowing: how it looks in the editor.
func show_for_editor() -> void:
	visible = true
	_set_openness(1.0)
	_material.set_shader_parameter(&"editor_fill", 1.0)
	for motes: GPUParticles3D in _motes:
		motes.emitting = true


## The frame and radius a portal at [param xform] with opening radius [param radius] has
## once any (uniform) scale is folded into the radius: [Transform3D, float]. The opening's
## centre stays where the scaled portal drew it.
static func folded(xform: Transform3D, radius: float) -> Array:
	var scale := xform.basis.get_scale()
	var factor := (absf(scale.x) + absf(scale.y) + absf(scale.z)) / 3.0
	if is_equal_approx(factor, 1.0) or factor <= 0.0:
		return [xform.orthonormalized(), radius]
	var basis := xform.basis.orthonormalized()
	var origin := xform.origin + basis.y * CENTRE_HEIGHT * (factor - 1.0)
	return [Transform3D(basis, origin), radius * factor]


func _fold_scale() -> void:
	var result := folded(transform, opening_radius)
	transform = result[0] as Transform3D
	opening_radius = float(result[1])


func _dress() -> void:
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# No omni or spot shadows in the view through: a second world's shadow maps for a window.
	_viewport.positional_shadow_atlas_size = 0
	_material = (_surface.material_override as ShaderMaterial).duplicate() as ShaderMaterial
	_material.set_shader_parameter(&"preview", _viewport.get_texture())
	_material.set_shader_parameter(&"openness", 0.0)
	_surface.material_override = _material
	_make_motes()
	_apply_radius()
	_apply_look()


func _process(_delta: float) -> void:
	_follow_viewer()
	_update_preview_rendering()
	if _frames_until_rim_sample > 0:
		_frames_until_rim_sample -= 1
		if _frames_until_rim_sample == 0:
			_sample_rim_color()


## Shows the portal and its preview and, when [member enterable], lets the player through.
## With [param instant] it is fully open at once instead of blooming. Calling it again is
## harmless; nothing closes it.
func open(instant: bool = false) -> void:
	if is_open:
		return
	is_open = true
	visible = true
	for motes: GPUParticles3D in _motes:
		motes.emitting = enterable and _motes_face_open(motes)
	_mount_preview()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if _asleep \
		else SubViewport.UPDATE_ALWAYS
	set_process(not _asleep)
	_follow_viewer()
	if auto_rim_color and _preview_mounted and DisplayServer.get_name() != "headless":
		if not _apply_known_rim_color():
			_frames_until_rim_sample = RIM_SAMPLE_DELAY_FRAMES
	_update_preview_rendering()
	if instant:
		_set_openness(1.0)
	else:
		var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_method(_set_openness, 0.0, 1.0, maxf(open_seconds, 0.01))
	# A player already standing in the ring when it opens goes through too.
	_check_bodies_inside.call_deferred()


## Thickness (m) of a rope drawn in the view through the opening.
const ROPE_WIDTH := 0.05


## Where [param point] (this world) is in the world seen through the opening.
func to_other_world(point: Vector3) -> Vector3:
	return preview_pose_for(Transform3D(Basis.IDENTITY, point)).origin


## Where [param point] of the world seen through the opening appears in this world (behind
## the opening, where it is seen through it).
func from_other_world(point: Vector3) -> Vector3:
	var centre := global_transform * Transform3D(Basis.IDENTITY, Vector3.UP * CENTRE_HEIGHT)
	return centre * preview_view.affine_inverse() * point


## The open side in the opening's frame: +1 (only +Z), -1 (only -Z) or 0 (both faces).
func open_side() -> float:
	match open_face:
		OpenFace.PLUS_Z:
			return 1.0
		OpenFace.MINUS_Z:
			return -1.0
	return 0.0


## True when [param point] (global) is on an open face's side of the opening's plane
## (always, for a portal open on both faces).
func opens_toward(point: Vector3) -> bool:
	var side := open_side()
	if side == 0.0:
		return true
	var local := PortalPlacement.opening(global_transform).affine_inverse() * point
	return local.z * side > 0.0


## Where the segment [param from] -> [param to] (this world) passes through the open
## opening, or null when it does not (or comes at it from a closed face).
func pierce(from: Vector3, to: Vector3) -> Variant:
	if not is_open:
		return null
	var opening := PortalPlacement.opening(global_transform)
	var a := opening.affine_inverse() * from
	if open_side() != 0.0 and a.z * open_side() <= 0.0:
		return null
	var b := opening.affine_inverse() * to
	if signf(a.z) == signf(b.z) or is_equal_approx(a.z, b.z):
		return null
	var at := a.lerp(b, a.z / (a.z - b.z))
	if Vector2(at.x, at.y).length() > opening_radius:
		return null
	return opening * at


## A ray [param from] -> [param to] (this world) carried on through the open opening into
## the world seen through it: what it hits there, as intersect_ray gives it, with
## "position" and "normal" carried back to where they are seen in this world (behind the
## opening) and "other_position" the point in the other world. Empty when the ray misses the
## opening or hits nothing there.
## [br]A preview placed from the baked layout has no collision (see [method _mount_preview]),
## so with [param far_art] (the same art in the other level itself, built in its own world:
## [method LevelRide.art_built]) the ray is carried on in that real world instead, as the
## preview shows it; without it, it goes on in the preview's own world.
func trace_through(from: Vector3, to: Vector3, mask: int, far_art: Node3D = null) -> Dictionary:
	var through: Variant = pierce(from, to)
	if through == null or not _preview_mounted:
		return {}
	var start := to_other_world(through as Vector3)
	var end := to_other_world(to)
	var hit := _trace_far(start, end, mask, far_art)
	if hit.is_empty():
		var world := _viewport.find_world_3d()
		if world == null:
			return {}
		var query := PhysicsRayQueryParameters3D.create(start, end, mask)
		hit = world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var back := (global_transform * Transform3D(Basis.IDENTITY, Vector3.UP * CENTRE_HEIGHT)) \
		* preview_view.affine_inverse()
	hit["other_position"] = hit["position"]
	hit["position"] = back * (hit["position"] as Vector3)
	hit["normal"] = (back.basis * (hit["normal"] as Vector3)).normalized()
	hit["portal"] = self
	return hit


## The ray [param start] -> [param end] (the preview's world) cast in [param far_art]'s real
## world, its hit carried back into the preview's world; {} without [param far_art].
func _trace_far(start: Vector3, end: Vector3, mask: int, far_art: Node3D) -> Dictionary:
	if far_art == null or not is_instance_valid(far_art) or not far_art.is_inside_tree():
		return {}
	var local := far_art.transform
	if _preview_root != null and is_instance_valid(_preview_root):
		local = _preview_root.transform
	var to_far := far_art.global_transform * local.affine_inverse()
	var query := PhysicsRayQueryParameters3D.create(to_far * start, to_far * end, mask)
	var hit := far_art.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var back := to_far.affine_inverse()
	hit["position"] = back * (hit["position"] as Vector3)
	hit["normal"] = (back.basis * (hit["normal"] as Vector3)).normalized()
	return hit


## Draws a rope in the view through the opening from where [param from] -> [param to]
## (this world) passes through it on to [param to]; with no crossing it hides the rope.
func show_rope_through(from: Vector3, to: Vector3) -> void:
	var through: Variant = pierce(from, to)
	var line := _rope_line()
	if through == null or line == null:
		hide_rope_through()
		return
	var a := to_other_world(through as Vector3)
	var b := to_other_world(to)
	var mesh := line.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = along.cross(Vector3.RIGHT)
	side = side.normalized() * ROPE_WIDTH
	var up := along.cross(side).normalized() * ROPE_WIDTH
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for offset: Vector3 in [side, up]:
		for corner: Vector3 in [a - offset, a + offset, b + offset, a - offset, b + offset,
				b - offset]:
			mesh.surface_add_vertex(corner)
	mesh.surface_end()
	line.visible = true


## Hides the rope drawn by [method show_rope_through].
func hide_rope_through() -> void:
	var line := _viewport.get_node_or_null(^"RopeThrough") as MeshInstance3D \
		if _viewport != null else null
	if line != null:
		line.visible = false


func _rope_line() -> MeshInstance3D:
	if _viewport == null:
		return null
	var line := _viewport.get_node_or_null(^"RopeThrough") as MeshInstance3D
	if line == null:
		line = MeshInstance3D.new()
		line.name = "RopeThrough"
		line.mesh = ImmediateMesh.new()
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
		look.albedo_color = Color(0.92, 0.88, 0.8)
		line.material_override = look
		_viewport.add_child(line)
	return line


## True while a rider is being drawn in by the portal's magnet ([PortalPull]).
var is_pulling: bool = false


## Marks the portal as drawing a rider in (or not): its motes brighten while it pulls.
func set_pull(on: bool) -> void:
	is_pulling = on
	for motes: GPUParticles3D in _motes:
		motes.amount_ratio = 1.0 if on else MOTES_REST_RATIO
		motes.speed_scale = MOTES_PULL_SPEED if on else 1.0


## Mounts the world behind the opening and draws it once while the portal is still shut, so
## its first draw (the other world's shaders) happens at the level's load, not when the
## portal opens mid-ride. [LevelController] calls it when its exit starts shut.
## The art goes in a few pieces a frame ([constant PREVIEW_STEP_USEC]) when the portal is placed
## from the baked layout: a big mesh entering its world took up to 14 ms, a whole level's art
## 60-94 ms of one frame (the frame after the next level was built ahead). Without a layout
## entry the view is placed by ray casts into the art's collision, so it all goes in at once.
func prewarm() -> void:
	if is_open or preview_scene == null or _preview_mounted or _pending_preview != null:
		return
	if _layout_entry() == null:
		_mount_preview()
		_finish_prewarm()
		return
	var preview := preview_scene.instantiate()
	_strip_collision(preview)
	MirrorCalm.apply(preview)
	_pending_pieces = _hold_back_pieces(preview)
	_pending_preview = preview
	_viewport.add_child(preview)
	get_tree().process_frame.connect(_step_pending_preview)


## Takes the art's pieces (the children of its [code]Objects[/code] node, or of the root) out
## of [param preview] before it enters the world; returns them as [parent, piece, owner]
## (the owner is unset while a piece is out, and set again when it goes back).
static func _hold_back_pieces(preview: Node) -> Array[Array]:
	var holder := preview.get_node_or_null(^"Objects")
	if holder == null:
		holder = preview
	var pieces: Array[Array] = []
	for piece: Node in holder.get_children():
		var owner_was := piece.owner
		holder.remove_child(piece)
		piece.owner = null
		pieces.append([holder, piece, owner_was])
	return pieces


## Puts held-back pieces in until this frame's [constant PREVIEW_STEP_USEC] is spent.
func _step_pending_preview() -> void:
	if _pending_preview == null or not is_instance_valid(_pending_preview):
		_drop_pending_preview()
		return
	var start := Time.get_ticks_usec()
	while not _pending_pieces.is_empty():
		_put_back(_pending_pieces.pop_front())
		if Time.get_ticks_usec() - start >= PREVIEW_STEP_USEC:
			return
	_complete_pending_preview()
	_finish_prewarm()


static func _put_back(pair: Array) -> void:
	var parent := pair[0] as Node
	var piece := pair[1] as Node
	if is_instance_valid(parent) and is_instance_valid(piece):
		parent.add_child(piece)
		var owner_was := pair[2] as Node
		if owner_was != null and is_instance_valid(owner_was) and owner_was.is_ancestor_of(piece):
			piece.owner = owner_was
	elif is_instance_valid(piece):
		piece.free()


## Every held-back piece in at once, the view placed: the preview is fully mounted.
func _complete_pending_preview() -> void:
	var preview := _pending_preview
	while not _pending_pieces.is_empty():
		_put_back(_pending_pieces.pop_front())
	_drop_pending_preview()
	if preview == null or not is_instance_valid(preview):
		return
	_preview_mounted = true
	_preview_root = preview as Node3D
	_place_view_at_anchors(preview)
	# Art scenes may bring their own camera; the portal's camera is the one that looks.
	_preview_camera.make_current()
	HorizonSkirt.apply(preview, _viewport)


func _drop_pending_preview() -> void:
	if get_tree() != null and get_tree().process_frame.is_connected(_step_pending_preview):
		get_tree().process_frame.disconnect(_step_pending_preview)
	for pair: Array in _pending_pieces:
		var piece := pair[1] as Node
		if is_instance_valid(piece) and not piece.is_inside_tree():
			piece.free()
	_pending_pieces.clear()
	_pending_preview = null


## The prewarm's single draw of the mounted preview, while the portal is still shut.
func _finish_prewarm() -> void:
	if is_open:
		return
	_follow_viewer()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Stops (or restarts) drawing the view through an open portal, for a level kept asleep.
func set_asleep(asleep: bool) -> void:
	_asleep = asleep
	if not is_open:
		return
	set_process(not asleep)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if asleep \
		else SubViewport.UPDATE_ALWAYS
	_update_preview_rendering()


## Draws the world behind the opening only while it can be seen: the whole other world is
## rendered again each frame it draws (on WebGL about as dear as the main view).
func _update_preview_rendering() -> void:
	if _asleep or not is_open:
		return
	var wanted := SubViewport.UPDATE_ALWAYS if _preview_wanted() else SubViewport.UPDATE_DISABLED
	if _viewport.render_target_update_mode != wanted:
		_viewport.render_target_update_mode = wanted


## True while the preview should render: the rim colour is still to be sampled from it, no
## camera views this world (nothing to judge by), or the opening's bounding sphere is inside
## the viewing camera's frustum.
func _preview_wanted() -> bool:
	if _frames_until_rim_sample > 0:
		return true
	var viewer := get_viewport().get_camera_3d()
	if viewer == null:
		return true
	if not opens_toward(viewer.global_position):
		return false
	var frame := global_transform
	var centre := PortalPlacement.opening(frame).origin
	var scale := frame.basis.get_scale()
	var reach := opening_radius * QUAD_PER_RADIUS * maxf(absf(scale.x), absf(scale.y)) * sqrt(2.0)
	for plane: Plane in viewer.get_frustum():
		if plane.distance_to(centre) > reach:
			return false
	return true


## Where the preview camera should be for a viewer at [param viewer] (global): the viewer's
## pose relative to the opening's centre, carried over to [member preview_view].
func preview_pose_for(viewer: Transform3D) -> Transform3D:
	var centre := global_transform * Transform3D(Basis.IDENTITY, Vector3.UP * CENTRE_HEIGHT)
	return preview_view * centre.affine_inverse() * viewer


## The main colour of [param image]: pixels are sorted into hue buckets (greys in a bucket of
## their own, dark pixels ignored) and the average of the fullest bucket is returned, kept
## bright enough to glow. White when nothing counts.
static func dominant_color(image: Image) -> Color:
	if image == null or image.is_empty():
		return Color.WHITE
	var small := image.duplicate() as Image
	if small.is_compressed():
		small.decompress()
	small.convert(Image.FORMAT_RGBA8)
	small.resize(COLOR_SAMPLE_SIZE, COLOR_SAMPLE_SIZE, Image.INTERPOLATE_BILINEAR)
	var counts := PackedInt32Array()
	counts.resize(HUE_BUCKETS + 1)
	var sums: Array[Color] = []
	sums.resize(HUE_BUCKETS + 1)
	sums.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y: int in COLOR_SAMPLE_SIZE:
		for x: int in COLOR_SAMPLE_SIZE:
			var pixel := small.get_pixel(x, y)
			if pixel.v < MIN_VALUE:
				continue
			var bucket := HUE_BUCKETS
			if pixel.s >= GREY_SATURATION:
				bucket = mini(int(pixel.h * HUE_BUCKETS), HUE_BUCKETS - 1)
			counts[bucket] += 1
			sums[bucket] += pixel
	var best := -1
	for bucket: int in counts.size():
		if counts[bucket] > 0 and (best < 0 or counts[bucket] > counts[best]):
			best = bucket
	if best < 0:
		return Color.WHITE
	var mean := sums[best] / float(counts[best])
	return Color.from_hsv(mean.h, mean.s, maxf(mean.v, 0.85))


func _follow_viewer() -> void:
	var viewer := get_viewport().get_camera_3d()
	if viewer == null:
		return
	_preview_camera.transform = preview_pose_for(viewer.global_transform)
	_preview_camera.fov = viewer.fov
	_preview_camera.near = viewer.near
	_preview_camera.far = viewer.far
	var local := PortalPlacement.opening(global_transform).affine_inverse() \
		* viewer.global_position
	# From a closed face there is no window: the world behind the opening shows as it is.
	_surface.visible = open_side() == 0.0 or local.z * open_side() > 0.0
	var in_line := Vector2(local.x, local.y).length() < opening_radius
	var clear := 0.0
	if in_line:
		clear = clampf((CLEAR_REACH - absf(local.z)) / (CLEAR_REACH - CLEAR_FULL), 0.0, 1.0)
	_material.set_shader_parameter(&"clarity", clear)
	var near := local.length() < opening_radius * SHARP_REACH
	var share := 1.0 if near else minf(preview_scale, MAX_FAR_SCALE)
	var screen := get_viewport().get_visible_rect().size * share
	var wanted := Vector2i(maxi(int(screen.x), 1), maxi(int(screen.y), 1))
	if _viewport.size != wanted:
		_viewport.size = wanted


func _apply_radius() -> void:
	if not is_node_ready() or _material == null:
		return
	var half := opening_radius * QUAD_PER_RADIUS
	_surface.position = Vector3.UP * CENTRE_HEIGHT
	_glow.position = Vector3(0.0, CENTRE_HEIGHT, GLOW_FORWARD)
	var quad := QuadMesh.new()
	quad.size = Vector2(half, half) * 2.0
	_surface.mesh = quad
	_material.set_shader_parameter(&"half_size", half)
	_material.set_shader_parameter(&"radius", opening_radius)
	var trigger_shape := _trigger.get_node("CollisionShape3D") as CollisionShape3D
	var box := BoxShape3D.new()
	var face := TRIGGER_PER_RADIUS * opening_radius
	box.size = Vector3(face.x, face.y, TRIGGER_DEPTH)
	trigger_shape.shape = box
	trigger_shape.position = Vector3.UP * CENTRE_HEIGHT
	_glow.omni_range = GLOW_PER_RADIUS * opening_radius
	_shape_motes()


func _make_motes() -> void:
	for face: String in ["MotesFront", "MotesBack"]:
		var motes := GPUParticles3D.new()
		motes.name = face
		motes.amount_ratio = MOTES_REST_RATIO
		motes.emitting = false
		motes.local_coords = true
		motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var stuff := ParticleProcessMaterial.new()
		stuff.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		stuff.gravity = Vector3.ZERO
		stuff.direction = Vector3.ZERO
		stuff.spread = 0.0
		stuff.color = Color(rim_color, 0.9)
		var fade := Gradient.new()
		fade.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
		fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		fade.add_point(0.25, Color(1.0, 1.0, 1.0, 1.0))
		fade.add_point(0.85, Color(1.0, 1.0, 1.0, 0.8))
		var ramp := GradientTexture1D.new()
		ramp.gradient = fade
		stuff.color_ramp = ramp
		motes.process_material = stuff
		var speck := QuadMesh.new()
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		look.vertex_color_use_as_albedo = true
		look.albedo_texture = _soft_dot()
		speck.material = look
		motes.draw_pass_1 = speck
		add_child(motes)
		_motes.append(motes)


## A round speck of light fading out from its middle.
static func _soft_dot() -> GradientTexture2D:
	var glow := Gradient.new()
	glow.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	glow.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	glow.add_point(0.3, Color(1.0, 1.0, 1.0, 0.55))
	var dot := GradientTexture2D.new()
	dot.gradient = glow
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	return dot


## True when [param motes] drift in from an open face ([member open_face]).
func _motes_face_open(motes: GPUParticles3D) -> bool:
	var face := 1.0 if motes.name == "MotesFront" else -1.0
	return open_side() == 0.0 or face == open_side()


## Sizes the motes' catch cone to the opening: born in a slab [member motes_reach] radii
## out in front of each face, as wide as the cone there, drawn to the opening's centre.
func _shape_motes() -> void:
	var reach := opening_radius * motes_reach
	var speed := reach / motes_lifetime
	for motes: GPUParticles3D in _motes:
		var face := 1.0 if motes.name == "MotesFront" else -1.0
		var stuff := motes.process_material as ParticleProcessMaterial
		motes.position = Vector3.UP * CENTRE_HEIGHT
		var width := opening_radius * MOTES_WIDTH
		stuff.emission_box_extents = Vector3(width, width, reach * 0.25)
		stuff.emission_shape_offset = Vector3(0.0, 0.0, reach * face)
		stuff.radial_velocity_min = -speed * 1.1
		stuff.radial_velocity_max = -speed * 0.8
		stuff.radial_accel_min = -speed * 0.3
		stuff.radial_accel_max = -speed * 0.1
		motes.visibility_aabb = AABB(Vector3(-width, -width, minf(0.0, reach * face * 1.3)),
			Vector3(width * 2.0, width * 2.0, reach * 1.3))


func _set_openness(value: float) -> void:
	_openness = value
	_material.set_shader_parameter(&"openness", value)
	_glow.light_energy = light_energy * value


## Puts the Look and Motes settings on what draws them (the surface shader, the glow light,
## the motes); called whenever one changes, so the editor shows it at once.
func _apply_look() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"rim_color", rim_color)
	_material.set_shader_parameter(&"rim_core_color", rim_core_color)
	_material.set_shader_parameter(&"rim_core_mix", rim_core_mix)
	_material.set_shader_parameter(&"glow_energy", glow_energy)
	_material.set_shader_parameter(&"rim_sharpness", 1.0 / rim_width)
	_material.set_shader_parameter(&"rim_wobble", rim_wobble)
	_material.set_shader_parameter(&"rim_wobble_speed", rim_wobble_speed)
	_material.set_shader_parameter(&"mist_amount", mist_amount)
	_material.set_shader_parameter(&"sparkle_amount", sparkle_amount)
	_material.set_shader_parameter(&"sparkle_follow_rim", sparkles_follow_rim)
	_material.set_shader_parameter(&"sparkle_color", sparkle_color)
	_material.set_shader_parameter(&"view_tint",
		rim_color if view_tint_follows_rim else view_tint)
	_material.set_shader_parameter(&"view_fill", view_fill)
	_material.set_shader_parameter(&"view_tint_amount", view_tint_amount)
	_material.set_shader_parameter(&"edge_shade", edge_shade)
	_glow.light_color = rim_color
	_glow.light_energy = light_energy * _openness
	var mote_colour := Color(rim_color, 0.9) if motes_follow_rim else motes_color
	for motes: GPUParticles3D in _motes:
		motes.visible = motes_enabled and _motes_face_open(motes)
		if motes.amount != motes_amount:
			motes.amount = motes_amount
		motes.lifetime = motes_lifetime
		(motes.process_material as ParticleProcessMaterial).color = mote_colour
		(motes.draw_pass_1 as QuadMesh).size = Vector2.ONE * motes_size
	_shape_motes()


## Reads the view's main colour back from the GPU (a stall) and keeps it for next time.
func _sample_rim_color() -> void:
	rim_color = dominant_color(_viewport.get_texture().get_image())
	var key := _rim_key()
	if key.is_empty():
		return
	_rim_colors[key] = rim_color
	var config := ConfigFile.new()
	config.load(RIM_COLORS_PATH)
	config.set_value(RIM_COLORS_SECTION, key, rim_color)
	config.save(RIM_COLORS_PATH)


## Takes the rim colour read before for this view, if there is one; true when it did.
func _apply_known_rim_color() -> bool:
	if not _rim_colors_loaded:
		_rim_colors_loaded = true
		var config := ConfigFile.new()
		if config.load(RIM_COLORS_PATH) == OK and config.has_section(RIM_COLORS_SECTION):
			for key: String in config.get_section_keys(RIM_COLORS_SECTION):
				var value: Variant = config.get_value(RIM_COLORS_SECTION, key)
				if value is Color:
					_rim_colors[key] = value as Color
	var known := _rim_key()
	if known.is_empty() or not _rim_colors.has(known):
		return false
	rim_color = _rim_colors[known]
	return true


## What the view shows: the preview scene and the portal of it opened onto.
func _rim_key() -> String:
	if preview_scene == null or preview_scene.resource_path.is_empty():
		return ""
	return "%s|%d" % [preview_scene.resource_path.replace("=", "_"), opens_onto]


func _mount_preview() -> void:
	if _pending_preview != null:
		# Opened while a prewarm was still putting the art in: the rest goes in now.
		_complete_pending_preview()
		return
	if _preview_mounted or preview_scene == null:
		return
	_preview_mounted = true
	var preview := preview_scene.instantiate()
	MirrorCalm.apply(preview)
	if _layout_entry() != null:
		# Placed from the baked layout: nothing in this world is ever collided with, so the
		# art's collision is not built (each detailed mesh's took ~50 ms of one frame).
		_strip_collision(preview)
	else:
		# Placement falls back to ray casts into this world: it needs the art's collision.
		TrimeshCache.prepare(preview)
	_viewport.add_child(preview)
	_preview_root = preview as Node3D
	_place_view_at_anchors(preview)
	# Art scenes may bring their own camera; the portal's camera is the one that looks.
	_preview_camera.make_current()
	HorizonSkirt.apply(preview, _viewport)


## The baked layout's entry for the portal this one opens onto; null when there is none.
func _layout_entry() -> Variant:
	if opens_onto == OtherEnd.NONE or preview_scene == null:
		return null
	var placed := layout if layout != null else PortalLayout.shared()
	if placed == null:
		return null
	var other := "ArrivalPortal" if opens_onto == OtherEnd.WAY_IN else "Portal"
	if opens_onto == OtherEnd.EXIT and not opens_onto_name.is_empty():
		other = opens_onto_name
	return placed.find(preview_scene.resource_path, other)


## Frees every collision shape under [param root] (not yet in the tree).
static func _strip_collision(root: Node) -> void:
	for node: Node in root.find_children("*", "CollisionShape3D", true, false):
		if is_instance_valid(node) and node.get_child_count() == 0:
			node.get_parent().remove_child(node)
			node.free()


func _place_view_at_anchors(preview: Node) -> void:
	if opens_onto == OtherEnd.NONE:
		return
	var entry: Variant = _layout_entry()
	if entry != null:
		preview_view = PortalPlacement.stepping_out_of(
			(entry as Dictionary)[PortalLayout.KEY_FRAME] as Transform3D)
		return
	var plan := PortalPlacement.plan_for_art(preview, _viewport.find_world_3d().direct_space_state)
	var key := PortalPlacement.KEY_WAY_IN if opens_onto == OtherEnd.WAY_IN \
		else PortalPlacement.KEY_EXIT
	if not plan.has(key):
		push_warning("Portal: preview has no markers for the portal it opens onto")
		return
	preview_view = PortalPlacement.stepping_out_of(plan[key] as Transform3D)


func _check_bodies_inside() -> void:
	for body: Node3D in _trigger.get_overlapping_bodies():
		_on_trigger_body_entered(body)


func _on_trigger_body_entered(_body: Node3D) -> void:
	if not is_open or not enterable:
		return
	entered.emit()


func _on_trigger_body_exited(_body: Node3D) -> void:
	exited.emit()


func _exit_tree() -> void:
	# A prewarm still putting the art in: its held-back pieces are freed with it.
	if _pending_preview != null:
		_drop_pending_preview()
