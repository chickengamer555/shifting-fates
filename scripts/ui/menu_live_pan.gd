class_name MenuLivePan
extends Control
## The main menu's live background: the real level art, rendered in a SubViewport, with a
## camera slowly orbiting through it, fading to [member fade_color] between levels.
##
## Only one level is on screen at a time: every [member seconds_per_level] the current one is
## freed and the next of [member level_paths] goes in. The next level loads and is instanced
## on worker threads while the current one is on screen, so the main thread never stalls on
## a load (a stall freezes the whole window, its close button included); if it is not ready
## in time, the current level stays on until it is. Each level is shown as scenery only:
## its cameras and character bodies are stripped and the viewport's physics space is paused.
## The camera path is worked out from the level's meshes: an orbit around their centre at a
## height above the floor, its radius slowly breathing in and out (a dolly). Meshes wider than
## [member floor_extent] (ground planes) count as floor, not as scenery to frame. A level may
## carry its own [Path3D]; then the camera travels along that instead.

## Emitted when a level has been loaded and the camera placed in it.
signal level_loaded(path: String)

const LEVEL_ONE := "res://Assets/Levels/level 1.tscn"
const LEVEL_TWO := "res://Assets/Levels/level 2.tscn"
const LEVEL_THREE := "res://Assets/Levels/level 3.tscn"
const INTRO_LEVEL := "res://Assets/Levels/intro level.tscn"
## Orbit radius used when a level has no scenery meshes to measure.
const FALLBACK_RADIUS := 20.0
## How far ahead on a [Path3D] the camera looks, in metres.
const PATH_LOOK_AHEAD := 10.0
## How close to straight up or down the view may get before look_at is skipped.
const VERTICAL_LIMIT := 0.999

## Level art scenes shown in turn. Paths (not preloaded scenes) so only one is in memory.
@export_file("*.tscn") var level_paths: PackedStringArray = [
	LEVEL_ONE, LEVEL_TWO, LEVEL_THREE, INTRO_LEVEL,
]:
	set(value):
		level_paths = value
		_pending_paths = PackedStringArray()
		if is_node_ready():
			_restart()
## Seconds each level is on screen, fades included.
@export_range(0.1, 120.0, 0.1, "suffix:s") var seconds_per_level: float = 14.0
## Seconds of the fade out of a level, and of the fade in of the next.
@export_range(0.0, 10.0, 0.05, "suffix:s") var fade_seconds: float = 1.2
@export var fade_color: Color = Color.WHITE
## Orbit speed of the camera around the level.
@export_range(0.0, 90.0, 0.5, "suffix:deg/s") var orbit_degrees_per_second: float = 5.0
## Orbit radius as a fraction of the scenery's horizontal half-diagonal.
@export_range(0.1, 3.0, 0.05) var orbit_radius_scale: float = 0.8
## How much the radius breathes in and out, as a fraction of it.
@export_range(0.0, 0.9, 0.01) var dolly_fraction: float = 0.15
## Seconds for one in-and-out of the dolly.
@export_range(1.0, 120.0, 0.5, "suffix:s") var dolly_seconds: float = 24.0
## Camera height above the floor as a fraction of the scenery's height.
@export_range(0.0, 2.0, 0.05) var height_fraction: float = 0.55
## The camera never comes closer to the floor than this.
@export_range(0.5, 100.0, 0.5, "suffix:m") var min_floor_clearance: float = 6.0
## Meshes wider than this are floor (ground planes), not scenery.
@export_range(10.0, 100000.0, 10.0, "suffix:m") var floor_extent: float = 2000.0
## Camera speed along a level's own [Path3D].
@export_range(0.1, 100.0, 0.1, "suffix:m/s") var path_speed: float = 6.0

## Index in [member level_paths] of the level on screen; -1 when none.
var level_index: int = -1
## Levels loaded since the list was set, the first one included.
var levels_shown: int = 0
## Path of the level on screen; empty when none.
var current_level_path: String = ""
## True while [method change_to] is loading the next list's first level.
var changing: bool:
	get:
		return not _pending_paths.is_empty()
## The list being shown, or the one [method change_to] is swapping to.
var target_paths: PackedStringArray:
	get:
		return level_paths if _pending_paths.is_empty() else _pending_paths
## Levels currently in the viewport (1 while panning, 0 with no levels).
var loaded_level_count: int:
	get:
		return _level_slot.get_child_count()
## Cameras of the level art that would draw into this background (stripped, so 0). Cameras
## of the art's own inner viewports (a mirror floor's reflection camera) do not count.
var level_camera_count: int:
	get:
		if _level == null:
			return 0
		var count := 0
		for node: Node in _level.find_children("*", "Camera3D", true, false):
			if node.get_viewport() == _viewport:
				count += 1
		return count
## True while the viewport's physics space is switched off.
var physics_paused: bool:
	get:
		return not PhysicsServer3D.space_is_active(_viewport.find_world_3d().space)
## Height of the camera above the level's floor.
var camera_clearance: float:
	get:
		return _camera.global_position.y - _floor_y
## Distance the camera moved since the level was loaded.
var camera_travel: float:
	get:
		return _camera.global_position.distance_to(_start_position)

var _level: Node3D = null
var _path: Path3D = null
var _elapsed: float = 0.0
var _center: Vector3 = Vector3.ZERO
var _radius: float = FALLBACK_RADIUS
var _floor_y: float = 0.0
var _height: float = 0.0
var _start_angle: float = 0.0
var _start_position: Vector3 = Vector3.ZERO
## The list [method change_to] is swapping to; empty when no swap is under way.
var _pending_paths: PackedStringArray = []
## Seconds the cross-fade of a [method change_to] takes.
var _crossfade_seconds: float = 0.8
## The level a [method change_to] is leaving: its viewport, kept on top and flying on while
## it fades out over the new one. Null when no cross-fade is under way.
var _outgoing: SubViewportContainer = null
var _outgoing_camera: Camera3D = null
var _outgoing_shot: Dictionary = {}
## Frames the new level renders under the old before the fade starts (its first frames
## compile shaders and fill caches, and are slow).
var _warm_frames: int = 0
## The new level being instanced on a worker thread; its task id, -1 when none.
var _prepared: Node3D = null
var _prepare_task: int = -1
## Where the worker puts the level it instanced ([method _prepare] is static, so the thread
## never runs a method on this node: a node busy in a call cannot be freed).
var _prepare_box: Array[Node3D] = []
var _prepared_path: String = ""
## True while the first level after a [method change_to] is on: it came in through the
## dissolve, so it has no fade in of its own.
var _crossfaded: bool = false
## The frame after a level is put in is not counted: its load makes that frame long, and
## counting it would skip the start of the fade in.
var _skip_frame: bool = false
## The level loading in the background to go on next; empty when none.
var _prefetch_path: String = ""
## True once [member _prefetch_path] is loaded and instanced, ready to go on.
var _next_ready: bool = false
## Index in [member level_paths] waiting for its background load to go on (no level is on
## screen yet); -1 when none.
var _waiting_index: int = -1
## Seconds the level on screen stays: [member seconds_per_level], lengthened while the next
## level is still loading.
var _level_seconds: float = 14.0

@onready var _viewport: SubViewport = %Viewport
@onready var _level_slot: Node3D = %LevelSlot
@onready var _camera: Camera3D = %PanCamera
@onready var _fade: ColorRect = %Fade


func _ready() -> void:
	set_meta("verify_unit", "MenuLivePan")
	PhysicsServer3D.space_set_active(_viewport.find_world_3d().space, false)
	_restart()


func _process(delta: float) -> void:
	if not _pending_paths.is_empty():
		_advance_change()
	elif not _prefetch_path.is_empty() and not _next_ready:
		_next_ready = _advance_prefetch()
	if _level == null:
		if _waiting_index >= 0 and _pending_paths.is_empty() \
				and (_next_ready or _prefetch_path.is_empty()):
			var index := _waiting_index
			_waiting_index = -1
			_show_level(index)
		else:
			# Waiting for the first level: show the fade colour, which it fades in from.
			_fade.color = Color(fade_color, 1.0 if _waiting_index >= 0 else 0.0)
		return
	if _skip_frame:
		_skip_frame = false
	else:
		_elapsed += delta
	_fly_outgoing(delta)
	# One level only: it stays, the camera carrying on, with no fade and no reload.
	# (Not while a change_to swap is loading: that swap brings the next level in itself.)
	if level_paths.size() > 1 and _pending_paths.is_empty():
		# The next level still loading: hold this one, its fade out not started yet.
		if not _next_ready and not _prefetch_path.is_empty() \
				and _elapsed > _level_seconds - _fade_length():
			_level_seconds = _elapsed + _fade_length()
		if _elapsed >= _level_seconds:
			_elapsed = maxf(_elapsed - _level_seconds, 0.0)
			_crossfaded = false
			_show_level((level_index + 1) % level_paths.size())
	_place_camera()
	_fade.color = Color(fade_color, _fade_alpha())


## Changes to [param paths] seamlessly: the level on screen carries on while the first of
## [param paths] loads on a thread, then its last frame dissolves into the new level over
## [param crossfade] seconds, with no fade through [member fade_color]. Setting
## [member level_paths] instead swaps at once, loading on the spot.
func change_to(paths: PackedStringArray, crossfade: float = 0.8) -> void:
	if paths == target_paths:
		return
	if paths.is_empty() or _level == null:
		_pending_paths = PackedStringArray()
		level_paths = paths
		return
	_pending_paths = paths
	_crossfade_seconds = maxf(crossfade, 0.01)
	ResourceLoader.load_threaded_request(paths[0], "PackedScene")


func _advance_change() -> void:
	if _outgoing != null:
		return
	var path := _pending_paths[0]
	if _prepare_task < 0:
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		var scene: PackedScene = null
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			scene = ResourceLoader.load_threaded_get(path) as PackedScene
		if scene == null:
			_pending_paths = PackedStringArray()
			return
		_prepared_path = path
		_prepare_task = _start_prepare(scene)
		return
	if not WorkerThreadPool.is_task_completed(_prepare_task):
		return
	_finish_prepare()
	if _prepared_path != path:
		# The choice moved on while this one was being built: build the new one.
		if _prepared != null:
			_prepared.free()
			_prepared = null
		ResourceLoader.load_threaded_request(path, "PackedScene")
		return
	var paths := _pending_paths
	_pending_paths = PackedStringArray()
	_begin_crossfade()
	level_paths = paths
	_crossfaded = true
	_warm_frames = 3


## Moves the background load of [member _prefetch_path] on; true once it is instanced and
## ready in [member _prepared]. Never blocks: a task is only waited on once it is done.
func _advance_prefetch() -> bool:
	if _prepare_task >= 0:
		if not WorkerThreadPool.is_task_completed(_prepare_task):
			return false
		_finish_prepare()
		return _prepared != null and _prepared_path == _prefetch_path
	if _prepared != null and _prepared_path == _prefetch_path:
		return true
	var status := ResourceLoader.load_threaded_get_status(_prefetch_path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	var scene: PackedScene = null
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		scene = ResourceLoader.load_threaded_get(_prefetch_path) as PackedScene
	if scene == null:
		# The background load failed: drop it ([method _show_level] then loads on the spot).
		_prefetch_path = ""
		return false
	if _prepared != null:
		_prepared.free()
		_prepared = null
	_prepared_path = _prefetch_path
	_prepare_task = _start_prepare(scene)
	return false


## Starts loading [param path] in the background to go on next.
func _start_prefetch(path: String) -> void:
	_prefetch_path = path
	_next_ready = false
	if _prepare_task < 0 and _prepared != null and _prepared_path == path:
		_next_ready = true
		return
	if ResourceLoader.load_threaded_request(path, "PackedScene") != OK:
		_prefetch_path = ""


func _fade_length() -> float:
	return minf(fade_seconds, seconds_per_level * 0.5)


## Instances [param scene] on a worker thread; [method _finish_prepare] collects it.
func _start_prepare(scene: PackedScene) -> int:
	_prepare_box = []
	return WorkerThreadPool.add_task(MenuLivePan._prepare.bind(scene, _prepare_box), false,
			"MenuLivePan")


## Waits for the worker's task (call once it is done, or when the pan is going away) and
## takes the level it instanced into [member _prepared].
func _finish_prepare() -> void:
	WorkerThreadPool.wait_for_task_completion(_prepare_task)
	_prepare_task = -1
	if not _prepare_box.is_empty():
		_prepared = _prepare_box.pop_back()


## On a worker thread: instances the level and strips it, out of the tree, into [param box].
static func _prepare(scene: PackedScene, box: Array[Node3D]) -> void:
	var level := scene.instantiate() as Node3D
	if level != null:
		_strip(level)
		box.append(level)


## Keeps the level on screen flying in its own viewport, on top, and puts a fresh viewport
## under it for the next level.
func _begin_crossfade() -> void:
	var old_container := _viewport.get_parent() as SubViewportContainer
	_outgoing = old_container
	_outgoing_camera = _camera
	_outgoing_shot = _shot()
	for node: Node in [old_container, _viewport, _level_slot, _camera]:
		node.unique_name_in_owner = false
	old_container.name = "Outgoing"
	var fresh := SubViewportContainer.new()
	fresh.name = "ViewportContainer"
	fresh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fresh.stretch = true
	var viewport := SubViewport.new()
	viewport.name = "Viewport"
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.gui_disable_input = true
	viewport.audio_listener_enable_3d = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var slot := Node3D.new()
	slot.name = "LevelSlot"
	var camera := Camera3D.new()
	camera.name = "PanCamera"
	camera.fov = _camera.fov
	camera.near = _camera.near
	camera.far = _camera.far
	viewport.add_child(slot)
	viewport.add_child(camera)
	fresh.add_child(viewport)
	add_child(fresh)
	move_child(fresh, old_container.get_index())
	fresh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	camera.current = true
	_viewport = viewport
	_level_slot = slot
	_camera = camera
	for node: Node in [fresh, _viewport, _level_slot, _camera]:
		node.owner = self
	for node: Node in [_viewport, _level_slot, _camera]:
		node.unique_name_in_owner = true
	PhysicsServer3D.space_set_active(_viewport.find_world_3d().space, false)
	_level = null
	_path = null


## Flies the outgoing level's camera on and, once the new level has warmed up, fades it out.
func _fly_outgoing(delta: float) -> void:
	if _outgoing == null:
		return
	# A long frame (the new level going in) is not let jolt the old camera on.
	_outgoing_shot.elapsed += minf(delta, 1.0 / 30.0)
	_aim(_outgoing_camera, _outgoing_shot)
	if _warm_frames > 0:
		_warm_frames -= 1
		return
	_outgoing.modulate.a -= delta / _crossfade_seconds
	if _outgoing.modulate.a <= 0.0:
		_outgoing.queue_free()
		_outgoing = null
		_outgoing_camera = null
		_outgoing_shot = {}


func _restart() -> void:
	_crossfaded = false
	levels_shown = 0
	_elapsed = 0.0
	_free_level()
	level_index = -1
	current_level_path = ""
	_waiting_index = -1
	if level_paths.is_empty():
		_prefetch_path = ""
		return
	if _prepare_task < 0 and _prepared != null and _prepared_path == level_paths[0]:
		_show_level(0)
		return
	# Load the first level in the background too: the window stays live while it loads.
	_start_prefetch(level_paths[0])
	_waiting_index = 0


func _show_level(index: int) -> void:
	_free_level()
	level_index = index
	current_level_path = level_paths[index]
	var level: Node3D = null
	if _prepared != null and _prepared_path == current_level_path:
		level = _prepared
		_prepared = null
	else:
		var scene := load(current_level_path) as PackedScene
		if scene == null:
			return
		level = scene.instantiate() as Node3D
		if level == null:
			return
		_strip(level)
	_level = level
	_level_slot.add_child(level)
	_path = _find_path(level)
	_frame_level(level)
	levels_shown += 1
	_skip_frame = true
	_level_seconds = seconds_per_level
	_prefetch_path = ""
	_next_ready = false
	if level_paths.size() > 1:
		var next_path := level_paths[(index + 1) % level_paths.size()]
		if next_path != current_level_path:
			_start_prefetch(next_path)
	_place_camera()
	_start_position = _camera.global_position
	level_loaded.emit(current_level_path)


func _free_level() -> void:
	_path = null
	if _level == null:
		return
	_level_slot.remove_child(_level)
	_level.queue_free()
	_level = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# A worker may still be instancing the next level: let it finish before it is freed.
		if _prepare_task >= 0:
			_finish_prepare()
		if _prepared != null:
			_prepared.free()
			_prepared = null


## Removes what would make the art more than scenery: its cameras (one is current) and any
## character bodies (a skater) with their scripts. Its collision shapes go too: physics is
## off in this viewport, and the Chickbry art builds each shape from its mesh's triangles as
## it enters the tree, on the main thread (hundreds of ms for the intro level).
static func _strip(level: Node) -> void:
	for type: String in ["CharacterBody3D", "Camera3D"]:
		for node: Node in level.find_children("*", type, true, false):
			if is_instance_valid(node):
				node.get_parent().remove_child(node)
				node.free()
	for node: Node in level.find_children("*", "CollisionShape3D", true, false):
		if is_instance_valid(node) and node.get_child_count() == 0:
			node.get_parent().remove_child(node)
			node.free()


func _find_path(level: Node) -> Path3D:
	var paths := level.find_children("*", "Path3D", true, false)
	for node: Node in paths:
		var path := node as Path3D
		if path.curve != null and path.curve.get_baked_length() > 0.0:
			return path
	return null


## Measures the level's meshes and sets the orbit's centre, radius, floor and height.
func _frame_level(level: Node3D) -> void:
	var scenery := AABB()
	var has_scenery := false
	var floor_top := -INF
	var lowest := INF
	for node: Node in level.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var box := mesh.global_transform * mesh.get_aabb()
		lowest = minf(lowest, box.position.y)
		if maxf(box.size.x, box.size.z) > floor_extent:
			floor_top = maxf(floor_top, box.end.y)
		elif has_scenery:
			scenery = scenery.merge(box)
		else:
			scenery = box
			has_scenery = true
	_floor_y = floor_top if floor_top > -INF else (lowest if lowest < INF else 0.0)
	if not has_scenery:
		_center = Vector3(0.0, _floor_y, 0.0)
		_radius = FALLBACK_RADIUS
		_height = _floor_y + min_floor_clearance
		return
	_center = scenery.get_center()
	var half_diagonal := Vector2(scenery.size.x, scenery.size.z).length() * 0.5
	_radius = maxf(half_diagonal * orbit_radius_scale, FALLBACK_RADIUS)
	var scenery_height := maxf(scenery.end.y - _floor_y, 0.0)
	_height = _floor_y + maxf(scenery_height * height_fraction, min_floor_clearance)
	_start_angle = randf() * TAU


func _place_camera() -> void:
	_aim(_camera, _shot())


## Where the camera is in the level on screen: what [method _aim] needs to place it.
func _shot() -> Dictionary:
	return {
		center = _center, radius = _radius, floor_y = _floor_y, height = _height,
		start_angle = _start_angle, path = _path, elapsed = _elapsed,
	}


func _aim(camera: Camera3D, shot: Dictionary) -> void:
	var elapsed: float = shot.elapsed
	var center: Vector3 = shot.center
	var floor_y: float = shot.floor_y
	var path := shot.path as Path3D
	var target := center
	var position_now: Vector3
	if path != null and is_instance_valid(path):
		var curve := path.curve
		var length := curve.get_baked_length()
		var offset := fmod(elapsed * path_speed, length)
		position_now = path.to_global(curve.sample_baked(offset))
		target = path.to_global(curve.sample_baked(fmod(offset + PATH_LOOK_AHEAD, length)))
	else:
		var angle: float = shot.start_angle + deg_to_rad(orbit_degrees_per_second) * elapsed
		var breath := 1.0 + dolly_fraction * sin(TAU * elapsed / dolly_seconds)
		var radius: float = shot.radius
		position_now = center + Vector3(cos(angle), 0.0, sin(angle)) * radius * breath
		position_now.y = shot.height
	position_now.y = maxf(position_now.y, floor_y + min_floor_clearance)
	camera.global_position = position_now
	if not position_now.is_equal_approx(target):
		var to_target := (target - position_now).normalized()
		if absf(to_target.dot(Vector3.UP)) < VERTICAL_LIMIT:
			camera.look_at(target, Vector3.UP)


## Fades out over the last [member fade_seconds] of a level and in over its first ones.
func _fade_alpha() -> float:
	var fade := _fade_length()
	if fade <= 0.0:
		return 0.0
	var fade_in := 0.0 if _crossfaded else clampf(1.0 - _elapsed / fade, 0.0, 1.0)
	if level_paths.size() <= 1:
		return fade_in
	if _elapsed > _level_seconds - fade:
		return clampf((_elapsed - (_level_seconds - fade)) / fade, 0.0, 1.0)
	return fade_in
