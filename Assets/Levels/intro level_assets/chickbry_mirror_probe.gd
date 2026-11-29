@tool
extends MeshInstance3D
## Chickbry 3D's curved mirror (a reflective object: gold, chrome). Chickbry ray traces its
## reflections, so they show the level's other objects (the terrain, fires, models, the other
## mirrors), not only the sky and the ground. Six small cameras at the object's centre draw the
## level round it and the object's shader reads them where its reflected rays meet something
## (the sky and the ground it still draws itself, exactly). The cameras live in the renderer
## only (no Camera3D nodes) and nothing goes into the scene file.

@export var resolution := 256
## Fires flicker and things move: draw the surroundings again this often (0: only once).
@export var refresh_seconds := 1.0

## Mirrors draw on SEEN (in the renderer only), which every camera sees; while its own cameras
## draw, a mirror moves to SELF, which they skip (a mirror can't see itself). Mirrors take
## turns, a frame each, so they show in each other.
const SEEN := 16
const SELF := 17
## Nor do the cameras draw water or a mirror ground (their shaders show those) or a mirror's depth layer.
const SKIP := [17, 18, 19, 20]
const DIRS := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
const UPS := [Vector3.UP, Vector3.UP, Vector3.FORWARD, Vector3.BACK, Vector3.UP, Vector3.UP]

static var _mirrors := 0

## The render layers this object really draws on (chickbry_mirror_floor.gd adds its own too).
var cb_render_layers := 0
var _vps: Array[RID] = []
var _cams: Array[RID] = []
var _mat: ShaderMaterial
var _turn := 0
var _wait := 0.0
var _frames := 0
var _shared := false


func _ready() -> void:
	_turn = _mirrors % 16
	_mirrors += 1
	# off its own layers (a camera sees an object sharing any layer with it), onto SEEN, which
	# every camera draws; a layer chickbry_mirror_floor.gd added (its depth layer) stays
	cb_render_layers = ((cb_render_layers if cb_render_layers else layers) & ~layers) | (1 << (SEEN - 1))
	RenderingServer.instance_set_layer_mask(get_instance(), cb_render_layers)
	var mask := 0xFFFFF
	for l in SKIP:
		mask &= ~(1 << (l - 1))
	for i in 6:
		var vp := RenderingServer.viewport_create()
		var cam := RenderingServer.camera_create()
		RenderingServer.viewport_set_size(vp, resolution, resolution)
		RenderingServer.viewport_set_scenario(vp, get_world_3d().scenario)
		RenderingServer.viewport_attach_camera(vp, cam)
		RenderingServer.viewport_set_update_mode(vp, RenderingServer.VIEWPORT_UPDATE_DISABLED)
		RenderingServer.viewport_set_active(vp, true)
		RenderingServer.viewport_set_transparent_background(vp, true)   # clear where only sky is
		RenderingServer.camera_set_perspective(cam, 90.0, 0.05, 60000.0)
		RenderingServer.camera_set_cull_mask(cam, mask)
		_vps.append(vp)
		_cams.append(cam)
	_wait = -0.05 * _turn
	# a private copy of the material, so the scene file never stores the pictures
	if material_override is ShaderMaterial:
		_mat = material_override.duplicate()
		RenderingServer.instance_geometry_set_material_override(get_instance(), _mat.get_rid())


func _exit_tree() -> void:
	for r in _vps + _cams:
		RenderingServer.free_rid(r)
	_vps.clear()
	_cams.clear()


func _process(delta: float) -> void:
	if _vps.is_empty():
		return
	_frames += 1
	_wait += delta
	if _frames == 3 + 2 * _turn:   # its first turn: the level is in place, all six at once
		_at = global_transform * get_aabb().get_center()
		_face = 0
		_draw(6)
		return
	if _face < 6:   # redrawing: when no other mirror draws this frame
		if _slot != Engine.get_process_frames():
			_draw(FACES_PER_FRAME)
		return
	if _frames < 3 + 2 * _turn or refresh_seconds <= 0.0 or _wait < refresh_seconds:
		return
	_wait = 0.0
	_at = global_transform * get_aabb().get_center()   # it may spin or move
	_face = 0
	if _slot != Engine.get_process_frames():
		_draw(FACES_PER_FRAME)


# Redrawing all six faces at once cost six renders of the level in one frame, for every
# mirror once a second: a stutter. Now one mirror draws in a frame, FACES_PER_FRAME faces of
# it, so a frame never pays for more than that (a level with many mirrors redraws each a
# little less often). The mirror leaves the other mirrors' sight (SELF) only for the frame
# its own faces are drawn in, so they still show it while they draw theirs.
const FACES_PER_FRAME := 1
static var _slot := -1   # the frame a mirror last drew its faces in
var _face := 6   # the next face to draw; 6 when not redrawing
var _at := Vector3.ZERO


# draw up to n more faces of the surroundings from _at, without itself
func _draw(n: int) -> void:
	_slot = Engine.get_process_frames()
	RenderingServer.instance_set_layer_mask(get_instance(), (cb_render_layers & ~(1 << (SEEN - 1))) | (1 << (SELF - 1)))
	for k in n:
		if _face >= 6:
			break
		RenderingServer.camera_set_transform(_cams[_face], Transform3D(Basis.looking_at(DIRS[_face], UPS[_face]), _at))
		RenderingServer.viewport_set_update_mode(_vps[_face], RenderingServer.VIEWPORT_UPDATE_ONCE)
		_face += 1
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	RenderingServer.instance_set_layer_mask(get_instance(), cb_render_layers)
	if _face >= 6 and not _shared:
		_share()


func _share() -> void:
	if _mat == null:
		return
	_shared = true
	var rid := _mat.get_rid()
	RenderingServer.material_set_param(rid, "cb_scene_live", true)
	for i in 6:
		RenderingServer.material_set_param(rid, "cb_scene_f%d" % i, RenderingServer.viewport_get_texture(_vps[i]))
