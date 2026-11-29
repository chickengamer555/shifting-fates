@tool
class_name TimeTrial
extends Node3D
## A timed run through rings placed around a level.
##
## [b]Setting one up.[/b] Add a TimeTrial node to a level scene (Add Child Node, search
## "TimeTrial"). It makes three [TrialRing] children for you: [code]Start[/code],
## [code]Checkpoint1[/code] and [code]End[/code]. Move and turn them where you want them
## (ride through along each ring's blue Z axis). For more checkpoints press
## [b]Add Checkpoint[/b] in the inspector or duplicate one (Ctrl+D names it Checkpoint2).
## Checkpoints are ridden in the order of the number in their names. A level can hold
## several TimeTrials.
## [br][b]In the game.[/b] Riding through Start starts the clock; the rings must then be
## ridden through in order (a ring out of turn does nothing), and End stops it. Riding
## through Start again restarts the run. The clock runs on physics time, so it stops while
## the game is paused, and is exact to the moment the rider crossed a ring's plane.
## The ring to ride through next turns to face the rider ([member TrialRing.turns_to_rider]),
## so it can be ridden into from any side. Before Start nothing points the way: the player
## finds the course (user 2026-11-29: "Remove arrow indicator from course the player will pick
## it up"). Once the run is on, a [TrialArrow] in [member ring_colour] points at the next ring
## (user 2026-11-29: "soon as you go through first checkpoint arrows point to the next and the
## arrows have color indicating the level").
## [br][b]Time limit.[/b] Every run has one ([method limit_seconds]): [member time_limit] when
## set, else worked out from the course itself ([method auto_limit]): its length, how far it
## climbs, how sharply it turns and how small its rings are. When the clock reaches the limit
## the run fails ([signal trial_failed]): the HUD says TIME UP and the course goes back to
## Start. A run finished inside the limit clears the course ([member cleared]); a level's exit
## portal stays shut until every course in it is cleared (practice courses aside,
## [member practice]) and its point goal is met.
## A [TrialHud] in the level's UI layer shows the time, the checkpoint count and how each
## checkpoint compares with the best run. The best time and its checkpoint times are kept
## in [member save_path].

## Emitted when the rider goes through Start.
signal trial_started
## Emitted at each checkpoint: [param index] is 1-based among the checkpoints,
## [param split] the time since Start and [param versus_best] the difference from the best
## run's time there (negative = faster), or NAN when there is no best run yet.
signal checkpoint_passed(index: int, count: int, split: float, versus_best: float)
## Emitted at End: the run's time, the best time before this run (INF if none) and whether
## this run beat it.
signal trial_finished(time: float, previous_best: float, new_best: bool)
## Emitted when the clock reaches [param limit] before End: the run is over.
signal trial_failed(limit: float)
## Emitted the first time a run finishes inside the limit on this visit ([member cleared]).
signal trial_cleared

## Where a new checkpoint goes from the one before it (m, along that ring's facing).
const AUDIO_DIRECTOR := preload("res://autoload/audio_director.gd")
const NEW_RING_GAP := 25.0
## A ride through a ring is the rider's middle (this far, m, over its origin at the feet)
## going through the hole, so a ring standing on the floor counts a rider on the ground.
const RIDER_MIDDLE := 1.3
const DEFAULT_SAVE_PATH := "user://time_trials.cfg"
## [method auto_limit]'s pace (m/s) over the course's length: a bit under a hard-pushed
## ride ([member Skater.max_push_speed] 16 m/s), as a run that finds the line first time.
const AUTO_PACE := 13.0
## Extra seconds a metre of climb costs (rising between rings takes a ramp, a spring jump
## or a grapple, not just riding); falling costs nothing.
const AUTO_CLIMB_SECONDS := 0.08
## Extra seconds a full turn-round (180 degrees between legs) costs.
const AUTO_TURN_SECONDS := 2.5
## Rings narrower than this (m, hole radius) are harder to thread: up to
## [constant AUTO_SMALL_RING_SECONDS] extra for a ring of no size.
const AUTO_SMALL_RING := 8.0
const AUTO_SMALL_RING_SECONDS := 2.0
## Seconds added to every limit (getting going after Start), and the step limits round up to.
const AUTO_GRACE := 4.0
const AUTO_ROUND := 5.0
## [method sample_world_colour]'s view: size (px), eye height (m) over Start's floor,
## distance (m) back from Start, and frames drawn before it is read.
const SAMPLE_SIZE := Vector2i(320, 180)
const SAMPLE_EYE := 2.0
const SAMPLE_BACK := 8.0
const SAMPLE_FRAMES := 12
## Chickbry art kinds left out of [method sample_world_colour]: the floor and water say
## little about a world's look.
const SAMPLE_SKIP_KINDS: Array[String] = ["ground_plane", "water_plane", "terrain", "sky"]

## Where best times are kept.
static var save_path: String = DEFAULT_SAVE_PATH

## Name the best time is kept under (empty: the level's scene file plus this node's name).
@export var trial_id: String = ""
## Shows the [TrialHud] (off: only the signals).
@export var show_hud: bool = true
## Seconds a run may take; 0 works it out from the course ([method auto_limit]).
@export_range(0.0, 900.0, 0.5, "suffix:s") var time_limit: float = 0.0
## Scales the worked-out limit: above 1 gives more time (a harder line than its rings show),
## below 1 less. Not used with a [member time_limit] of its own.
@export_range(0.25, 4.0, 0.05) var difficulty: float = 1.0
## A practice course (the level-1 tutorial's): shown during the tutorial's course lesson as
## well as after it, and never needed to open the exit portal.
@export var practice: bool = false
@export_tool_button("Add Checkpoint", "Add") var add_checkpoint_action: Callable = \
		add_checkpoint
## The world's colour, worn by this course's rings: checkpoints wear it, Start a lighter
## and End a deeper shade of it ([method TrialRing.role_colour]). Press
## [b]Match World Colour[/b] to measure it from the art round Start (after moving the
## course or pasting it into another level), or pick one by hand.
@export var ring_colour: Color = Color(1.0, 0.82, 0.3):
	set(value):
		ring_colour = value
		for ring in rings():
			ring.repaint()
		if arrow != null:
			arrow.set_colour(value)
@export_tool_button("Match World Colour", "ColorPick") var match_world_action: Callable = \
		match_world_colour

## True from Start until End (or until the run restarts).
var running: bool = false
## Seconds since Start of the run in progress, or of the last finished run.
var elapsed: float = 0.0
## Index into [method rings] of the ring to ride through next (0 = Start).
var next_index: int = 0
## The HUD mounted for this trial, or null.
var hud: TrialHud = null
## True once a run finished inside the limit on this visit to the level.
var cleared: bool = false
## Points at the next ring while a run is on (made in the game only), or null.
var arrow: TrialArrow = null
## The burst the last finished run played ([method _celebrate]), until it frees itself.
var clear_fx: CourseClearFx = null
## The views [method sample_world_colour] last read (a row of four per spot), or null.
var last_sample: Image = null
## False while the course is put away: the level's tutorial is still teaching
## ([method LevelController.tutorial_active]; a [member practice] course shows during its
## lesson), or there is no rider. Rings and HUD are hidden then and nothing is timed.
var active: bool = true
## Plays the checkpoint and finish chimes ([constant SoundBank.TRIAL_CHECKPOINT],
## [constant SoundBank.TRIAL_FINISH]; user, 2026-11-28: "add checkpoint sfx for routes").
## Null: the AudioDirector autoload. Tests hand in their own.
var director: AUDIO_DIRECTOR = null

var _skater: Node3D = null
var _level: LevelController = null
var _last_position: Vector3 = Vector3.INF
var _splits: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	if Engine.is_editor_hint():
		_make_first_rings.call_deferred()
		return
	_level = _find_level()
	arrow = TrialArrow.new()
	arrow.name = "Arrow"
	add_child(arrow)
	arrow.set_colour(ring_colour)
	if show_hud:
		_mount_hud.call_deferred()
	_mount_arrow.call_deferred()
	_mark_rings()


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		_point_arrow()


## Puts the arrow over the next ring while a run is on (after Start), and a smaller one
## ([constant TrialArrow.START_SHARE]) over Start before it (user 2026-11-29: "add back in the
## arrow pointing towards start of checkpint but makje it smaller"); not during the level's
## tutorial (its lesson arrow points at the practice Start), nor while the course is put away.
func _point_arrow() -> void:
	if arrow == null:
		return
	var all := rings()
	if active and running and next_index < all.size():
		arrow.point_at(all[next_index])
	elif active and not running and all.size() >= 2 \
			and (_level == null or not _level.tutorial_active()):
		arrow.point_at(all[0], TrialArrow.START_SHARE)
	else:
		arrow.hide_all()


func _mount_arrow() -> void:
	var layer: Node = null
	if _level != null:
		layer = _level.get_node_or_null(_level.ui_layer_path)
	if layer == null and hud != null:
		layer = hud.get_parent()
	if layer != null:
		arrow.mount(layer)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var skater := _rider()
	_set_active(skater != null and _course_allowed())
	if skater == null or not active:
		_last_position = Vector3.INF
		return
	var now := skater.global_position + Vector3.UP * RIDER_MIDDLE
	var all := rings()
	# The ring to ride through next turns to face the rider (TrialRing.turns_to_rider).
	if next_index < all.size():
		all[next_index].face(now, delta)
	if _last_position == Vector3.INF:
		_last_position = now
		return
	var from := _last_position
	_last_position = now
	if all.size() < 2:
		return
	if running:
		elapsed += delta
		var target := all[next_index]
		var t := target.crossed_at(from, now)
		if t >= 0.0 and elapsed - delta * (1.0 - t) <= limit_seconds():
			_pass(all, elapsed - delta * (1.0 - t))
			return
		if elapsed >= limit_seconds():
			_fail()
			return
	var start := all[0]
	if start.role() == TrialRing.Role.START:
		var s := start.crossed_at(from, now)
		if s >= 0.0:
			_start(delta * (1.0 - s))


## Rides this trial with [param skater] (a level's trial finds its rider by itself).
func watch(skater: Node3D) -> void:
	_skater = skater
	_last_position = Vector3.INF


## The rings in riding order: Start, the checkpoints by their number, End.
func rings() -> Array[TrialRing]:
	var start: Array[TrialRing] = []
	var checkpoints: Array[TrialRing] = []
	var ends: Array[TrialRing] = []
	for child in get_children():
		var ring := child as TrialRing
		if ring == null:
			continue
		match ring.role():
			TrialRing.Role.START:
				start.append(ring)
			TrialRing.Role.END:
				ends.append(ring)
			_:
				checkpoints.append(ring)
	checkpoints.sort_custom(func(a: TrialRing, b: TrialRing) -> bool:
		return TrialRing.number_of(String(a.name)) < TrialRing.number_of(String(b.name)))
	var out: Array[TrialRing] = []
	out.append_array(start.slice(0, 1))
	out.append_array(checkpoints)
	out.append_array(ends.slice(0, 1))
	return out


## Seconds a run may take: [member time_limit], or [method auto_limit] when that is 0.
func limit_seconds() -> float:
	if time_limit > 0.0:
		return time_limit
	return auto_limit()


## Seconds left in the run in progress (the full limit when none is on).
func remaining() -> float:
	if not running:
		return limit_seconds()
	return maxf(limit_seconds() - elapsed, 0.0)


## The limit worked out from the rings in riding order ([method limit_for]), scaled by
## [member difficulty].
func auto_limit() -> float:
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	for ring in rings():
		points.append(ring.global_position if ring.is_inside_tree() else ring.position)
		radii.append(ring.radius)
	return limit_for(points, radii, difficulty)


## A time limit (s) for rings at [param points] (riding order) with hole radii [param radii]:
## [constant AUTO_GRACE], plus each leg's length at [constant AUTO_PACE], its climb at
## [constant AUTO_CLIMB_SECONDS] a metre and the turn into it at [constant AUTO_TURN_SECONDS]
## a turn-round, plus [constant AUTO_SMALL_RING_SECONDS] for each ring after Start scaled by how
## far under [constant AUTO_SMALL_RING] its hole is; all times [param scale], rounded up to
## [constant AUTO_ROUND] s. Longer, higher, twistier and tighter courses get more time.
static func limit_for(points: PackedVector3Array, radii: PackedFloat32Array,
		scale: float = 1.0) -> float:
	var seconds := 0.0
	for i in range(1, points.size()):
		var leg := points[i] - points[i - 1]
		seconds += leg.length() / AUTO_PACE + maxf(leg.y, 0.0) * AUTO_CLIMB_SECONDS
		if i >= 2:
			var before := points[i - 1] - points[i - 2]
			if before.length() > 0.01 and leg.length() > 0.01:
				seconds += before.angle_to(leg) / PI * AUTO_TURN_SECONDS
		var hole := radii[i] if i < radii.size() else AUTO_SMALL_RING
		seconds += clampf(1.0 - hole / AUTO_SMALL_RING, 0.0, 1.0) * AUTO_SMALL_RING_SECONDS
	seconds = (seconds + AUTO_GRACE) * maxf(scale, 0.05)
	return ceilf(seconds / AUTO_ROUND) * AUTO_ROUND


## Number of checkpoints (rings between Start and End).
func checkpoint_count() -> int:
	return maxi(rings().size() - 2, 0)


## Best time (s) for this trial, or INF when it was never finished.
func best_time() -> float:
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return INF
	return float(config.get_value(_key(), "best", INF))


## Sets [member ring_colour] to [method sample_world_colour] (marks the scene unsaved in the
## editor).
func match_world_colour() -> void:
	var colour := await sample_world_colour()
	ring_colour = colour
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").call(&"mark_scene_as_unsaved")


## The world's main colour: the colour of its art (the sky, the ground and water planes and
## the rings left out) drawn on black from two spots, four ways each (a quarter turn apart):
## the art's own camera (the view saved in Chickbry, [method world_view]) and
## [constant SAMPLE_EYE] m over Start's floor. The eight views are read together with
## [method Portal.dominant_color] (the portals' rim colour; dark pixels are skipped), so a
## course inside a rock or a far-off Chickbry camera does not decide it alone.
## Takes [constant SAMPLE_FRAMES] frames a view. Needs a renderer: headless runs get white.
func sample_world_colour() -> Color:
	var all := rings()
	var start: Node3D = all[0] if not all.is_empty() else self
	var radius := (start as TrialRing).radius if start is TrialRing else 0.0
	var view := SubViewport.new()
	view.size = SAMPLE_SIZE
	view.world_3d = get_world_3d()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var eye := Camera3D.new()
	eye.far = 2000.0
	var world_env := get_world_3d().environment
	var env := world_env.duplicate() as Environment if world_env != null else Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	eye.environment = env
	view.add_child(eye)
	add_child(view, false, Node.INTERNAL_MODE_BACK)
	var hidden: Array[Node3D] = []
	for ring in all:
		hidden.append(ring)
	var top := _scene_top()
	if top != null:
		for node: Node in top.find_children("*", "Node3D", true, false):
			if String(node.get_meta(&"chickbry_kind", "")) in SAMPLE_SKIP_KINDS:
				hidden.append(node as Node3D)
	var shown: Array[bool] = []
	for node in hidden:
		shown.append(node.visible)
		node.visible = false
	var spots: Array[Transform3D] = [Transform3D(global_basis.orthonormalized(),
			start.global_position + Vector3.DOWN * radius + Vector3.UP * SAMPLE_EYE)]
	var art_view := world_view()
	if art_view != Transform3D.IDENTITY:
		spots.append(art_view)
	var sheet := Image.create(SAMPLE_SIZE.x * 4, SAMPLE_SIZE.y * spots.size(), false,
			Image.FORMAT_RGBA8)
	for row in spots.size():
		for turn in 4:
			eye.transform = Transform3D(Basis(Vector3.UP, TAU * 0.25 * turn) \
					* spots[row].basis, spots[row].origin)
			for i in SAMPLE_FRAMES:
				await get_tree().process_frame
			var shot := view.get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, SAMPLE_SIZE),
					Vector2i(turn, row) * SAMPLE_SIZE)
	for i in hidden.size():
		hidden[i].visible = shown[i]
	view.queue_free()
	last_sample = sheet
	return Portal.dominant_color(sheet)


## The art's own camera (the view saved in Chickbry: a [Camera3D] named "Camera" in the
## level's art), or the identity when the level has none.
func world_view() -> Transform3D:
	var top := _scene_top()
	if top == null:
		return Transform3D.IDENTITY
	for node: Node in top.find_children("Camera", "Camera3D", true, false):
		if node.owner != null and node.owner != top:
			return (node as Camera3D).global_transform.orthonormalized()
	return Transform3D.IDENTITY


func _scene_top() -> Node:
	var top: Node = get_tree().edited_scene_root if Engine.is_editor_hint() else _find_level()
	if top == null:
		top = owner
	return top


## Adds the next checkpoint, [constant NEW_RING_GAP] m on from the last one, before End.
func add_checkpoint() -> void:
	var highest := 0
	var last: TrialRing = null
	for ring in rings():
		if ring.role() == TrialRing.Role.CHECKPOINT:
			highest = maxi(highest, TrialRing.number_of(String(ring.name)))
			last = ring
		elif ring.role() == TrialRing.Role.START and last == null:
			last = ring
	var place := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -NEW_RING_GAP))
	if last != null:
		place = last.transform.translated_local(Vector3(0.0, 0.0, -NEW_RING_GAP))
	_add_ring("Checkpoint%d" % (highest + 1), place)


func _start(already: float) -> void:
	running = true
	elapsed = already
	next_index = 1
	_splits = PackedFloat32Array()
	_mark_rings()
	trial_started.emit()


func _pass(all: Array[TrialRing], at: float) -> void:
	var ring := all[next_index]
	if ring.role() == TrialRing.Role.END or next_index == all.size() - 1:
		_finish(at)
		return
	_splits.append(at)
	var best := _best_splits()
	var index := _splits.size()
	var versus := NAN
	if best.size() >= index:
		versus = at - best[index - 1]
	next_index += 1
	_mark_rings()
	_chime(SoundBank.TRIAL_CHECKPOINT)
	checkpoint_passed.emit(index, all.size() - 2, at, versus)


func _finish(time: float) -> void:
	running = false
	elapsed = time
	next_index = 0
	var previous := best_time()
	var new_best := time < previous
	if new_best:
		_save(time)
	_mark_rings()
	_chime(SoundBank.TRIAL_FINISH)
	_celebrate(time)
	trial_finished.emit(time, previous, new_best)
	if not cleared:
		cleared = true
		trial_cleared.emit()


## The course-complete burst at End ([CourseClearFx]) and its "COURSE CLEAR" banner in the
## HUD's layer (user, 2026-11-29: "make more of a visual effect when a course is complete").
func _celebrate(time: float) -> void:
	var all := rings()
	if all.is_empty() or not is_inside_tree():
		return
	var end := all[all.size() - 1]
	clear_fx = CourseClearFx.burst(self, end, ring_colour, _rider())
	var layer: Node = hud.get_parent() if hud != null else null
	if layer == null and _level != null:
		layer = _level.get_node_or_null(_level.ui_layer_path)
	clear_fx.mount_banner(layer, TrialHud.format_time(time))


## The clock reached the limit before End: the run is over and the course goes back to Start.
func _fail() -> void:
	running = false
	elapsed = limit_seconds()
	next_index = 0
	_mark_rings()
	trial_failed.emit(elapsed)


## Whether the level lets the course out now: always outside a level and once its tutorial
## is done; during the tutorial only a [member practice] course, on the course lesson.
func _course_allowed() -> bool:
	if _level == null or not _level.tutorial_active():
		return true
	return practice and _level.course != null \
			and _level.course.progress.current() == CourseProgress.COURSE


## Puts the course away or brings it back (see [member active]); a run in progress is
## dropped when it is put away.
func _set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	if not on:
		running = false
		next_index = 0
	if hud != null:
		hud.visible = hud.visible and on
	_mark_rings()


func _mark_rings() -> void:
	var all := rings()
	for i in range(all.size()):
		all[i].course_shown = active
		var state := TrialRing.State.WAITING
		if running and i < next_index:
			state = TrialRing.State.PASSED
		elif i == next_index:
			state = TrialRing.State.NEXT
		all[i].state = state
	_point_arrow()


func _key() -> String:
	if not trial_id.is_empty():
		return trial_id
	var scene := owner.scene_file_path if owner != null else ""
	return "%s:%s" % [scene, name]


func _best_splits() -> PackedFloat32Array:
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return PackedFloat32Array()
	return config.get_value(_key(), "splits", PackedFloat32Array()) as PackedFloat32Array


func _save(time: float) -> void:
	var config := ConfigFile.new()
	config.load(save_path)
	config.set_value(_key(), "best", time)
	config.set_value(_key(), "splits", _splits)
	var error := config.save(save_path)
	if error != OK:
		push_warning("TimeTrial: could not save best time to %s (%s)" % [save_path, error])


func _chime(cue: StringName) -> void:
	var target := director
	if target == null and not Engine.is_editor_hint():
		target = get_node_or_null(^"/root/AudioDirector") as AUDIO_DIRECTOR
	if target != null:
		target.play_cue(cue)


func _rider() -> Node3D:
	if _skater != null and is_instance_valid(_skater) and _skater.is_inside_tree():
		return _skater
	if _level != null and not _level.dormant and _level.skater != null \
			and _level.skater.is_inside_tree():
		return _level.skater
	return null


func _find_level() -> LevelController:
	var node := get_parent()
	while node != null:
		if node is LevelController:
			return node as LevelController
		node = node.get_parent()
	return null


func _mount_hud() -> void:
	hud = TrialHud.new()
	hud.name = "TrialHud%s" % name
	var layer: Node = null
	if _level != null:
		layer = _level.get_node_or_null(_level.ui_layer_path)
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "TrialLayer"
		add_child(layer)
	layer.add_child(hud)
	hud.follow(self)


func _make_first_rings() -> void:
	if not is_inside_tree() or not rings().is_empty():
		return
	var root := get_tree().edited_scene_root
	if root == null or (root != self and not root.is_ancestor_of(self)):
		return
	_add_ring("Start", Transform3D.IDENTITY)
	_add_ring("Checkpoint1", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -NEW_RING_GAP)))
	_add_ring("End", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -NEW_RING_GAP * 2.0)))


## Adds a ring named [param ring_name] at [param place]; in the editor it is saved with the
## scene and End stays last in the tree.
func _add_ring(ring_name: String, place: Transform3D) -> void:
	var ring := TrialRing.new()
	ring.name = ring_name
	ring.transform = place
	add_child(ring, true)
	var end: TrialRing = null
	for other in rings():
		if other.role() == TrialRing.Role.END:
			end = other
	if end != null and end != ring:
		move_child(ring, end.get_index())
	if Engine.is_editor_hint() and is_inside_tree():
		var root := get_tree().edited_scene_root
		ring.owner = root if root != null else self
