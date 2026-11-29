class_name GlitchLevel
extends LevelController
## A level that glitches into another version of itself as the player arrives (level 5, user
## 2026-11-29: "when you spawn in camera pans towards the center kelp tree thing then glitch
## effects to glitch ver and then glitch back. Stays glitched for about 5 seconds").
##
## The glitched version is a second Chickbry export of the same level
## ([member glitch_art_path], "level 5 glitched.bry"). It is not loaded whole on top of the
## level (a second mirror floor and every collision): only named objects swap (user
## 2026-11-29: "Only the leg change glitches not any others stuff"). The level's own objects
## named in [member hide_names] hide and the glitched art's objects named in
## [member show_names] show (their meshes, no collision). A name matches the object's name
## or its start, so "suagraro" takes "suagraro 2" too. Empty lists: everything that differs
## between the two exports swaps (matched by name, or by place for Godot renames).
## [br]On arrival (not when riding back in from the next level), as a short cutscene (user
## 2026-11-29: "rotate the leg. Make it 3 seconds. Make it cutscene and camera pans out so
## its like this" - a shot of the leg from the glitched scene's own Chickbry camera):
## [br]1. [constant Phase.PANNING]: a camera leaves the player's view and pans out to the
##   glitched art's saved camera ([member glitch_view], its field of view too) over
##   [member pan_seconds]; the controls are off.
## [br]2. [constant Phase.GLITCHING]: a quick glitch flash ([code]glitch_burst.gdshader[/code],
##   with [member glitch_sound]); at its peak the level is the glitched version.
## [br]3. [constant Phase.GLITCHED]: it stays so, the screen clean, for
##   [member glitched_seconds].
## [br]4. [constant Phase.RESTORING]: another flash puts the level back, the camera pans back
##   to the player's view ([member return_seconds]) and the controls come back
##   ([constant Phase.DONE]).

enum Phase { IDLE, PANNING, GLITCHING, GLITCHED, RESTORING, DONE }

const GLITCH_SHADER := preload("res://scenes/ui/shaders/glitch_burst.gdshader")
const OBJECTS := ^"Objects"
## Over the level's UI, under the pause menu (50) and the screen fade.
const OVERLAY_LAYER := 45
## How white the flash gets at the burst's peak.
const FLASH := 0.75
## Two transforms closer than this (m, per basis column too) are the same place.
const SAME_PLACE := 0.01

## The glitched version's art. Empty or missing: the bursts still play, nothing swaps.
@export_file("*.tscn") var glitch_art_path: String = "res://Assets/Levels/level 5 glitched.tscn"
## The level's own objects that hide while glitched, and the glitched art's that show (names
## or name starts, see the class docs).
@export var hide_names: PackedStringArray = ["suagraro"]
@export var show_names: PackedStringArray = ["Low Poly Leg"]
## Play the glitch when the player arrives.
@export var spawn_glitch: bool = true
## Seconds the pan out takes, the hold before the first flash, a flash, the glitched wait and
## the pan back.
@export var pan_seconds: float = 1.6
@export var look_seconds: float = 0.25
@export var burst_seconds: float = 0.25
@export var glitched_seconds: float = 2.0
@export var return_seconds: float = 1.2
@export var glitch_sound: AudioStream = preload("res://Sfx/glitch_burst.ogg")
@export var glitch_sound_db: float = -4.0

var phase: Phase = Phase.IDLE
## The level shows its glitched version now.
var glitched: bool = false
## The art's own objects that the glitched version lacks (they hide), and the glitched
## version's own meshes (they show).
var own_only: Array[Node3D] = []
var glitch_only: Array[Node3D] = []
## Where the glitched art's own camera stands (in the world) and its field of view: the shot
## the cutscene pans out to. Without one, the camera only turns to the middle.
var glitch_view: Variant = null
var glitch_fov: float = 0.0
## The cutscene's camera while it is current.
var pan_camera: Camera3D = null
## Glitch strength on screen.
var glitch_amount: float = 0.0:
	set(value):
		glitch_amount = value
		if _overlay != null:
			_overlay.visible = value > 0.001
			(_overlay.material as ShaderMaterial).set_shader_parameter(&"amount", value)
			(_overlay.material as ShaderMaterial).set_shader_parameter(&"flash", value * FLASH)

var _overlay: ColorRect = null
var _sound: AudioStreamPlayer = null
var _compared: bool = false


func _ready() -> void:
	super._ready()
	if spawn_glitch and ResourceLoader.exists(glitch_art_path):
		ResourceLoader.load_threaded_request(glitch_art_path)


func _process(_delta: float) -> void:
	if _overlay != null and _overlay.visible:
		(_overlay.material as ShaderMaterial).set_shader_parameter(&"seed", randf() * 100.0)


func _begin_dialogue() -> void:
	# A one-time scene: once per save (GAME_STATE.SCENE_GLITCH).
	if spawn_glitch and not game_state.has_seen_scene(GAME_STATE.SCENE_GLITCH):
		game_state.mark_scene_seen(GAME_STATE.SCENE_GLITCH)
		game_state.save_game()
		_spawn_glitch()
	super._begin_dialogue()


func _exit_tree() -> void:
	if pan_camera != null and is_instance_valid(skater) and skater.is_inside_tree():
		skater.camera.make_current()


## The whole arrival cutscene (see the class docs).
func _spawn_glitch() -> void:
	if phase != Phase.IDLE:
		return
	_mount_overlay()
	_compare_art()
	set_cutscene(true)
	phase = Phase.PANNING
	pan_camera = Camera3D.new()
	pan_camera.name = "GlitchPanCamera"
	add_child(pan_camera)
	pan_camera.global_transform = skater.camera.global_transform
	pan_camera.fov = skater.camera.fov
	pan_camera.near = skater.camera.near
	pan_camera.far = skater.camera.far
	pan_camera.make_current()
	var from := pan_camera.global_transform
	var to: Transform3D = glitch_view if glitch_view != null \
		else _turned_to(from, focus_point())
	var to_fov := glitch_fov if glitch_view != null and glitch_fov > 0.0 else pan_camera.fov
	await _move_camera(from, to, pan_camera.fov, to_fov, pan_seconds)
	await _wait(look_seconds)
	phase = Phase.GLITCHING
	await _burst(true)
	phase = Phase.GLITCHED
	await _wait(glitched_seconds)
	phase = Phase.RESTORING
	await _burst(false)
	await _wait(look_seconds)
	await _move_camera(pan_camera.global_transform, skater.camera.global_transform,
		pan_camera.fov, skater.camera.fov, return_seconds)
	skater.camera.make_current()
	pan_camera.queue_free()
	pan_camera = null
	set_cutscene(false)
	phase = Phase.DONE


func _move_camera(from: Transform3D, to: Transform3D, from_fov: float, to_fov: float,
		seconds: float) -> void:
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(t: float) -> void:
		if pan_camera != null:
			pan_camera.global_transform = from.interpolate_with(to, t)
			pan_camera.fov = lerpf(from_fov, to_fov, t), 0.0, 1.0, seconds)
	await tween.finished


## [param view] turned on the spot to look at [param target].
static func _turned_to(view: Transform3D, target: Vector3) -> Transform3D:
	if (target - view.origin).length() < 0.01:
		return view
	return Transform3D(Basis.looking_at(target - view.origin, Vector3.UP), view.origin)


## Middle of everything that changes between the two versions (the art's middle if nothing
## does).
func focus_point() -> Vector3:
	_compare_art()
	var nodes: Array[Node3D] = own_only + glitch_only
	var box := AABB()
	var found := false
	for node: Node3D in nodes:
		for visual: VisualInstance3D in _visuals(node):
			var world_box := visual.global_transform * visual.get_aabb()
			box = world_box if not found else box.merge(world_box)
			found = true
	if found:
		return box.get_center()
	return global_position


## Shows the glitched version ([param on]) or the level's own.
func set_glitched(on: bool) -> void:
	_compare_art()
	glitched = on
	for node: Node3D in own_only:
		node.visible = not on
	for node: Node3D in glitch_only:
		node.visible = on


## A burst: the glitch flares up, the level swaps to [param to_glitched] at its peak, and it
## settles (to the glitched twitch, or to nothing).
func _burst(to_glitched: bool) -> void:
	_play_glitch_sound()
	var tween := create_tween()
	tween.tween_property(self, ^"glitch_amount", 1.0, burst_seconds * 0.5)
	await tween.finished
	set_glitched(to_glitched)
	tween = create_tween()
	tween.tween_property(self, ^"glitch_amount", 0.0, burst_seconds * 0.5)
	await tween.finished


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


## Finds what differs between the art and the glitched art, once, and brings the glitched
## art's own meshes in (hidden). The glitched art itself is let go afterwards.
func _compare_art() -> void:
	if _compared:
		return
	_compared = true
	var own_objects := get_node_or_null(^"Art").get_node_or_null(OBJECTS) as Node3D \
		if get_node_or_null(^"Art") != null else null
	var glitch_scene := _glitch_scene()
	if own_objects == null or glitch_scene == null:
		return
	var other := glitch_scene.instantiate() as Node3D
	var other_objects := other.get_node_or_null(OBJECTS) as Node3D
	if other_objects == null:
		other.free()
		return
	var art := get_node(^"Art") as Node3D
	var their_camera := other.get_node_or_null(^"Camera") as Camera3D
	if their_camera != null:
		glitch_view = art.global_transform * other.transform * their_camera.transform
		glitch_fov = their_camera.fov
	for own: Node in own_objects.get_children():
		if own is Node3D and _swaps(own as Node3D, hide_names, other_objects):
			own_only.append(own as Node3D)
	for theirs: Node in other_objects.get_children():
		if not theirs is Node3D or not _swaps(theirs as Node3D, show_names, own_objects):
			continue
		var holder := Node3D.new()
		holder.name = "Glitch " + theirs.name
		# The glitched art's root and Objects sit where the level's art's do.
		holder.transform = other.transform * other_objects.transform \
			* (theirs as Node3D).transform
		holder.visible = false
		for visual: VisualInstance3D in _visuals(theirs as Node3D):
			var at := _relative(visual, theirs as Node3D)
			visual.get_parent().remove_child(visual)
			visual.owner = null
			visual.transform = at
			holder.add_child(visual)
		art.add_child(holder)
		glitch_only.append(holder)
	other.free()


func _glitch_scene() -> PackedScene:
	if glitch_art_path.is_empty() or not ResourceLoader.exists(glitch_art_path):
		return null
	if ResourceLoader.load_threaded_get_status(glitch_art_path) \
			!= ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(glitch_art_path) as PackedScene
	return load(glitch_art_path) as PackedScene


## True when [param node] swaps: its name (or the start of it) is in [param names], or, with
## no names given, [param others] (the other version's objects) has no counterpart for it.
static func _swaps(node: Node3D, names: PackedStringArray, others: Node3D) -> bool:
	if names.is_empty():
		return _match(node, others) == null
	for wanted: String in names:
		if String(node.name).begins_with(wanted):
			return true
	return false


## The child of [param objects] that is [param node]'s counterpart: the same name, or the
## same place.
static func _match(node: Node3D, objects: Node3D) -> Node3D:
	var named := objects.get_node_or_null(NodePath(String(node.name))) as Node3D
	if named != null:
		return named
	for other: Node in objects.get_children():
		if other is Node3D and _same_place(node.transform, (other as Node3D).transform):
			return other as Node3D
	return null


static func _same_place(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) < SAME_PLACE \
		and a.basis.x.distance_to(b.basis.x) < SAME_PLACE \
		and a.basis.y.distance_to(b.basis.y) < SAME_PLACE \
		and a.basis.z.distance_to(b.basis.z) < SAME_PLACE


## Every visual (mesh) under [param node], itself included.
static func _visuals(node: Node3D) -> Array[VisualInstance3D]:
	var found: Array[VisualInstance3D] = []
	if node is VisualInstance3D:
		found.append(node as VisualInstance3D)
	for child: Node in node.find_children("*", "VisualInstance3D", true, false):
		found.append(child as VisualInstance3D)
	return found


## [param node]'s transform relative to its ancestor [param top] (outside the tree).
static func _relative(node: Node3D, top: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != top:
		if at is Node3D:
			t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


func _mount_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "GlitchOverlay"
	layer.layer = OVERLAY_LAYER
	add_child(layer)
	_overlay = ColorRect.new()
	_overlay.name = "Glitch"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = GLITCH_SHADER
	_overlay.material = material
	_overlay.visible = false
	layer.add_child(_overlay)
	_sound = AudioStreamPlayer.new()
	_sound.name = "GlitchSound"
	_sound.bus = &"SFX"
	_sound.volume_db = glitch_sound_db
	add_child(_sound)


func _play_glitch_sound() -> void:
	if _sound != null and glitch_sound != null:
		_sound.stream = glitch_sound
		_sound.play()
