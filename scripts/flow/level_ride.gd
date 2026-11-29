class_name LevelRide
extends Node
## Hosts the levels: each in a world of its own, so the levels on either side of the one
## being played can stay built and asleep, and riding through a portal (either way) is only a
## switch of which world is on screen: no loading, nothing rebuilt or moved, no freeze.
##
## Every level lives in its own full-screen [SubViewport] (with its own [World3D]: its own
## physics, light and sky) inside a [SubViewportContainer], a "view". Only the view of the
## level being played is shown, drawn and heard; the others are hidden and not drawn.
## [br]- [method host] puts a new level on screen in a fresh view;
## [br]- [method prepare] builds a level from its scene in the background: the scene loads
##   on a thread, the slow parts are spread over frames (collision of detailed meshes, see
##   [TrimeshCache]; then each shape built in the physics engine, which Jolt otherwise did
##   for every art body at once as the level entered its world) or done on worker threads
##   (the art's open tops, [method OpenTopCaps.precompute]), then the level is built
##   [member LevelController.dormant] in a hidden view, its grind rails finished one a frame
##   after that, and the view drawn once, which prepares its shaders before the player first
##   sees it;
## [br]- [method keep] puts the level just left to sleep in its view, to ride back into;
## [br]- [method take] hands a kept level back, still asleep, for [method show_level] and
##   [method LevelController.activate];
## [br]- [method keep_only] frees the kept levels no longer next to the player;
##   [method discard] frees one level's view.
## The owner (the game flow, the test hub) wires each level through [param configure].
## [br]For [constant ARRIVAL_QUIET_SECONDS] after [method show_level] puts a built level on
## screen (a ride through a portal) nothing is built on the main thread (scene loads go on in
## their thread): the last step of a build (the level entering its view, its skater and look
## made) takes a few frames' time, and a stutter just as the player comes out of a portal
## would undo a seamless ride. A level [method host]ed from scratch gets the same quiet time.

## [br]Building the whole run up front ([member keep_all], [method queue_all]): every level of
## the run is built asleep one after another and kept until the run ends, so nothing is built
## while the player rides (user 2026-11-29: "ZERO LAG SPIKES ... preload the brunt of the game
## in the opening cutscene"). Measured on the GTX 1080, building during play cost 70-920 ms
## frames (the level entering its view, the threaded load itself, its rails and shapes); built
## during the opening and under the cover before the first level, play builds nothing.
## [member rush] does the work as fast as it can while the screen is covered.

## Microseconds a frame may spend building a level's collision ahead of time.
const BUILD_BUDGET_USEC := 6000
## Seconds after a level is shown before building on the main thread resumes.
const ARRIVAL_QUIET_SECONDS := 2.0
## Microseconds a frame may spend on build steps in [member rush] (the screen is covered).
const RUSH_BUDGET_USEC := 120000
## Physics frames a level's world still steps after it is kept (its bodies' compound shapes
## are committed on the first steps), before it sleeps.
const SETTLE_PHYSICS_FRAMES := 3
## Seconds a level out of sight keeps running before its world stops processing: its curved
## mirrors take their first pictures in that time (one a frame), its portal views settle.
const FREEZE_AFTER_SECONDS := 2.0
## Meta on a level view whose bodies were set to stay in physics while it doesn't process.
const KEEP_BODIES_META := &"level_ride_bodies_kept"

## Every level built or kept stays until the run ends: [method keep_only] keeps them all.
## [method end_run] turns it off and frees them.
var keep_all: bool = false
## Build steps run back to back in a frame (up to [constant RUSH_BUDGET_USEC]) and ignore the
## quiet time: for when the screen is covered, where a long frame shows nothing.
var rush: bool = false

## Kept (asleep) levels by scene path.
var _kept: Dictionary[String, LevelController] = {}
## Scene paths being loaded, with the callable that wires the level once built.
var _loading: Dictionary[String, Callable] = {}
## Levels instantiated but still having their collision built, a little each frame.
var _building: Dictionary[String, LevelController] = {}
## Copies of the worlds the levels being built show through their portals, warmed first.
var _warming: Array[Node] = []
## Seconds left before main-thread building resumes, just after a level is shown.
var _quiet_left: float = 0.0
## Levels in their hidden view whose grind rails are still to be finished, one a frame
## ([member GrindRail.build_deferred]), by scene path: [level, rails left].
var _finishing: Dictionary[String, Array] = {}
## Collision shapes of the levels being built still to be warmed in the physics engine.
var _shape_queue: Array[Shape3D] = []
## Shapes already warmed (the physics engine keeps what it built for each shape resource).
var _warmed_shapes: Dictionary = {}
## Levels whose shapes have been queued.
var _shapes_queued: Dictionary = {}
var _scratch_space: RID = RID()
## Rims of open-topped art ([OpenTopCaps]) being found on worker threads, by scene path.
var _caps_jobs: Dictionary[String, Dictionary] = {}
## Levels waiting to be built one after another ([method queue_all]): [path, configure].
var _queue: Array[Array] = []
## A level was just kept this frame (drawn once on the next): [member rush] stops for it.
var _just_kept: bool = false


func _ready() -> void:
	set_process(false)


## Puts [param level] (not yet in the tree) on screen in a new view and returns the view.
func host(level: LevelController) -> SubViewportContainer:
	var view := _new_view()
	add_child(view)
	_viewport_of(view).add_child(level)
	# show_level's quiet time holds here too: a level loaded from scratch (the menu, the level
	# select) used to start building its neighbours in its first frames, on top of its own first
	# draw (user 2026-11-28: "loaded into a new level immediate huge lag spike").
	show_level(level)
	return view


## Shows [param level]'s view (drawn, heard, taking input) and hides every other view.
func show_level(level: LevelController) -> void:
	_quiet_left = ARRIVAL_QUIET_SECONDS
	for child: Node in get_children():
		var view := child as SubViewportContainer
		if view == null:
			continue
		var showing := view.is_ancestor_of(level)
		view.visible = showing
		var viewport := _viewport_of(view)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if showing \
			else SubViewport.UPDATE_DISABLED
		viewport.audio_listener_enable_3d = showing
		viewport.gui_disable_input = not showing
		_set_world_stepping(viewport, showing)
		if showing:
			viewport.process_mode = Node.PROCESS_MODE_PAUSABLE
		elif viewport.process_mode != Node.PROCESS_MODE_DISABLED:
			_freeze_soon(view)


## Lets the physics world of [param viewport] step or not. A level asleep doesn't step its world:
## with every level of the run kept, the worlds asleep cost about 5 ms of physics a tick
## (headless, 10 levels). Queries into a sleeping world (a grapple traced through a portal)
## still work: only the step is skipped.
static func _set_world_stepping(viewport: SubViewport, on: bool) -> void:
	var world := viewport.find_world_3d()
	if world != null:
		PhysicsServer3D.space_set_active(world.space, on)


## Puts [param view]'s world to sleep once its first physics frames have run, unless it is on
## show by then.
func _sleep_world_soon(view: SubViewportContainer) -> void:
	var held: Node = view
	for i in SETTLE_PHYSICS_FRAMES:
		await get_tree().physics_frame
	if not is_instance_valid(held) or not held.is_inside_tree() \
			or (held as SubViewportContainer).visible:
		return
	_set_world_stepping(_viewport_of(view), false)
	_freeze_soon(view)


## Stops everything in [param view]'s world processing a moment after it went out of sight,
## unless it is on show again by then. Asleep, a level still ran every node's _process: 215
## mirror probes, 70 barriers, 42 rings, its HUD... in each of the run's 9 kept levels. Its
## bodies are set to stay in physics while it doesn't process ([constant
## CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE]), so waking it (processing on again) rebuilds
## nothing.
func _freeze_soon(view: SubViewportContainer) -> void:
	var held: Node = view
	await get_tree().create_timer(FREEZE_AFTER_SECONDS, true, false, true).timeout
	if not is_instance_valid(held) or not held.is_inside_tree() \
			or (held as SubViewportContainer).visible:
		return
	if not view.has_meta(KEEP_BODIES_META):
		view.set_meta(KEEP_BODIES_META, true)
		for body: Node in view.find_children("*", "CollisionObject3D", true, false):
			(body as CollisionObject3D).disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	_viewport_of(view).process_mode = Node.PROCESS_MODE_DISABLED


## True when the level from [param path] is kept and ready to take.
func has_level(path: String) -> bool:
	return _kept.has(path)


## Starts building the level from [param path] asleep, unless it is kept or under way.
## [param configure] is called with the new level before it enters the tree.
func prepare(path: String, configure: Callable) -> void:
	if path.is_empty() or _kept.has(path) or _loading.has(path) or _building.has(path):
		return
	if ResourceLoader.load_threaded_request(path) != OK:
		return
	_loading[path] = configure
	set_process(true)


## The art (its [code]Art[/code] node) of a level built and in its view (kept, or finishing
## its rails) whose art is the scene at [param art_path]; null when there is none yet. A
## portal's view of that world has no collision, so a grapple aimed through the opening is
## traced on in this real one ([method Portal.trace_through]).
func art_built(art_path: String) -> Node3D:
	if art_path.is_empty():
		return null
	var levels: Array = _kept.values()
	for entry: Array in _finishing.values():
		levels.append(entry[0])
	for level: Variant in levels:
		if not is_instance_valid(level) or not (level as Node).is_inside_tree():
			continue
		var art := (level as Node).get_node_or_null(^"Art") as Node3D
		if art != null and art.scene_file_path == art_path:
			return art
	return null


## Puts [param level] (from [param path]) to sleep in its view, replacing a kept copy.
func keep(level: LevelController, path: String) -> void:
	if level == null or path.is_empty():
		return
	if _kept.has(path) and _kept[path] != level:
		discard(_kept[path])
	level.deactivate()
	_kept[path] = level


## The kept level from [param path], still asleep in its hidden view; null if none.
func take(path: String) -> LevelController:
	if _finishing.has(path):   # wanted before its rails were all done: finish them now
		var entry: Array = _finishing[path]
		_finishing.erase(path)
		for rail: Variant in entry[1]:
			if is_instance_valid(rail):
				(rail as GrindRail).finish_build()
		if is_instance_valid(entry[0]):
			_kept[path] = entry[0]
	if not _kept.has(path):
		return null
	var level := _kept[path]
	_kept.erase(path)
	return level


## Queues every level in [param paths] to be built asleep, one at a time, in that order
## (skipping any kept or under way). [param configure] wires each before it enters the tree.
func queue_all(paths: PackedStringArray, configure: Callable) -> void:
	for path: String in paths:
		if path.is_empty() or _wanted(path):
			continue
		_queue.append([path, configure])
	if not _queue.is_empty():
		set_process(true)


## True when nothing is queued, loading or being built: every level asked for is kept.
func is_idle() -> bool:
	return _queue.is_empty() and _loading.is_empty() and _building.is_empty() \
		and _warming.is_empty() and _finishing.is_empty()


## Levels kept, and the ones still to come (queued, loading or being built).
func kept_count() -> int:
	return _kept.size()


## Levels still to be built (queued, loading, being built or finishing).
func pending_count() -> int:
	return _queue.size() + _loading.size() + _building.size() + _finishing.size()


## The run is over (back to the menu, a new game): frees every kept and under-way level.
func end_run() -> void:
	keep_all = false
	rush = false
	_queue.clear()
	keep_only([])


func _wanted(path: String) -> bool:
	if _kept.has(path) or _loading.has(path) or _building.has(path) or _finishing.has(path):
		return true
	for entry: Array in _queue:
		if entry[0] == path:
			return true
	return false


## Frees every kept or under-way level whose path is not in [param paths]. With
## [member keep_all] nothing is freed.
func keep_only(paths: PackedStringArray) -> void:
	if keep_all:
		return
	var queued: Array[Array] = []
	for entry: Array in _queue:
		if paths.has(entry[0]):
			queued.append(entry)
	_queue = queued
	for path: String in _kept.keys():
		if not paths.has(path):
			discard(_kept[path])
			_kept.erase(path)
	for path: String in _loading.keys():
		if not paths.has(path):
			_loading.erase(path)
	for path: String in _building.keys():
		if not paths.has(path):
			_drop_build_jobs(path)
			_building[path].free()
			_building.erase(path)
	for path: String in _finishing.keys():
		if not paths.has(path):
			discard(_finishing[path][0])
			_finishing.erase(path)


## Frees [param level] with its view.
func discard(level: LevelController) -> void:
	if level == null or not is_instance_valid(level):
		return
	var view := _view_of(level)
	if view != null:
		view.queue_free()
	else:
		level.queue_free()


func _process(delta: float) -> void:
	if rush:
		_quiet_left = 0.0
		var start := Time.get_ticks_usec()
		while not is_idle() and Time.get_ticks_usec() - start < RUSH_BUDGET_USEC:
			if not _step(RUSH_BUDGET_USEC):
				break
			# A level just put in its view is drawn once on the next frame: let it.
			if _just_kept:
				_just_kept = false
				break
		if is_idle():
			set_process(false)
		return
	if _quiet_left > 0.0:
		_quiet_left -= delta
		return
	_step(BUILD_BUDGET_USEC)



## One build step (the first piece of work found, in order), [param budget] the microseconds
## its spreadable parts may take.
func _step(budget: int) -> bool:
	# A level in its hidden view: its rails, one a frame (30-74 ms each), then it is kept.
	for path: String in _finishing.keys():
		var entry: Array = _finishing[path]
		var rails: Array = entry[1]
		while not rails.is_empty():
			var rail := rails.pop_front() as GrindRail
			if is_instance_valid(rail):
				rail.finish_build()
				return true
		_finishing.erase(path)
		var level := entry[0] as LevelController
		if not is_instance_valid(level):
			return true
		_kept[path] = level
		# Drawn once while hidden, so its shaders are ready before it is first seen.
		_viewport_of(_view_of(level)).render_target_update_mode = SubViewport.UPDATE_ONCE
		_sleep_world_soon(_view_of(level))
		_just_kept = true
		return true
	# Spread the slow part (collision from detailed meshes) over frames.
	if not _warming.is_empty():
		if TrimeshCache.prepare(_warming[0], budget):
			_warming.pop_front().free()
		return true
	for path: String in _building.keys():
		var building := _building[path]
		if not TrimeshCache.prepare(building, budget):
			return true
		if not _shapes_queued.has(path):
			_shapes_queued[path] = true
			_queue_shapes(building)
		if not _shape_queue.is_empty():
			_warm_shapes(budget)
			return true
		_shapes_queued.erase(path)
		# The art's open tops: found on worker threads, so the level's ArtNotes need not.
		if not _caps_jobs.has(path):
			_caps_jobs[path] = OpenTopCaps.precompute(building)
		if not OpenTopCaps.is_done(_caps_jobs[path]):
			return false
		OpenTopCaps.finish(_caps_jobs[path])
		_caps_jobs.erase(path)
		_building.erase(path)
		var view := _new_view()
		view.visible = false
		add_child(view)
		var viewport := _viewport_of(view)
		viewport.audio_listener_enable_3d = false
		viewport.gui_disable_input = true
		viewport.add_child(building)
		# Its rails were left unbuilt (asleep): they are finished on the frames after this one.
		var rails: Array = []
		for rail: Node in building.find_children("*", "GrindRail", true, false):
			if (rail as GrindRail).build_deferred:
				rails.append(rail)
		_finishing[path] = [building, rails]
		return true
	for path: String in _loading.keys():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var configure: Callable = _loading[path]
		_loading.erase(path)
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			continue
		var scene := ResourceLoader.load_threaded_get(path) as PackedScene
		var level := scene.instantiate() as LevelController if scene != null else null
		if level == null:
			continue
		level.dormant = true
		if configure.is_valid():
			configure.call(level)
		_building[path] = level
		_warm_views_of(level)
		return true
	# The next queued level starts loading once nothing else is (one level at a time: several
	# threaded loads at once stalled the main thread longer).
	if _loading.is_empty() and _building.is_empty() and not _queue.is_empty():
		var entry: Array = _queue.pop_front()
		prepare(entry[0], entry[1])
		return true
	if is_idle():
		set_process(false)
	return false


## Queues copies of the worlds [param level]'s portals will show, so their collision is
## built (and cached) a little at a time before the level is.
func _warm_views_of(level: LevelController) -> void:
	var scenes: Array[PackedScene] = [level.previous_art]
	var exit := level.get_node_or_null(level.portal_path) as Portal
	if exit != null:
		scenes.append(exit.preview_scene)
	for scene: PackedScene in scenes:
		if scene != null:
			_warming.append(scene.instantiate())


func _new_view() -> SubViewportContainer:
	var view := SubViewportContainer.new()
	view.name = "LevelView"
	view.stretch = true
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_PASS
	# The view runs while the game is paused so it still hands input to its world: Repaint
	# (opened from the pause menu, PROCESS_MODE_ALWAYS) paints inside the level's world. The
	# world itself pauses as before, so a paused level stays paused.
	view.process_mode = Node.PROCESS_MODE_ALWAYS
	var viewport := SubViewport.new()
	viewport.name = "World"
	viewport.process_mode = Node.PROCESS_MODE_PAUSABLE
	viewport.own_world_3d = true
	viewport.handle_input_locally = true
	viewport.audio_listener_enable_3d = true
	view.add_child(viewport)
	return view


static func _viewport_of(view: SubViewportContainer) -> SubViewport:
	return view.get_child(0) as SubViewport


func _view_of(level: Node) -> SubViewportContainer:
	var node := level.get_parent()
	while node != null and node != self:
		if node is SubViewportContainer and node.get_parent() == self:
			return node as SubViewportContainer
		node = node.get_parent()
	return null


## Queues every collision shape under [param root] the physics engine has not built yet.
func _queue_shapes(root: Node) -> void:
	for node: Node in root.find_children("*", "CollisionShape3D", true, false):
		var shape := (node as CollisionShape3D).shape
		if shape == null or _warmed_shapes.has(shape.get_instance_id()):
			continue
		if not _shape_queue.has(shape):
			_shape_queue.append(shape)


## Builds queued shapes in the physics engine until [param budget_usec] is spent (at least
## one): each joins a body in a scratch space for a moment, so the level's own bodies find
## them built when the level enters its world.
func _warm_shapes(budget_usec: int) -> void:
	if not _scratch_space.is_valid():
		_scratch_space = PhysicsServer3D.space_create()
	var start := Time.get_ticks_usec()
	while not _shape_queue.is_empty():
		var shape: Shape3D = _shape_queue.pop_front()
		var body := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(body, shape.get_rid())
		PhysicsServer3D.body_set_space(body, _scratch_space)
		PhysicsServer3D.free_rid(body)
		_warmed_shapes[shape.get_instance_id()] = true
		if Time.get_ticks_usec() - start >= budget_usec:
			return


## Ends the work under way for the level from [param path] that is being dropped.
func _drop_build_jobs(path: String) -> void:
	if _caps_jobs.has(path):
		OpenTopCaps.finish(_caps_jobs[path])
		_caps_jobs.erase(path)
	_shapes_queued.erase(path)


func _exit_tree() -> void:
	for path: String in _caps_jobs.keys():
		_drop_build_jobs(path)
	if _scratch_space.is_valid():
		PhysicsServer3D.free_rid(_scratch_space)
		_scratch_space = RID()
