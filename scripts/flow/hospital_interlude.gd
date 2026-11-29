class_name HospitalInterlude
extends CanvasLayer
## Riding from level 2 into level 3 the player flies into the hospital instead (user
## 2026-11-29: "Make it you just fly into the hospital and it does slow down with you being
## able to look around and then when its over it returns to normal"). Not a cutscene: it is
## the player's own rider and camera, in the hospital art, and they can look around the
## whole time.
##
## [method play] runs it, from just after the flow has ridden into [param level]:
## [br]1. [constant Phase.ARRIVING]: a flash of torn bands, and the world around the rider is
##   the hospital (Chickbry's [code]hospital.bry[/code], placed so that the player's camera
##   stands where the art's own camera does, facing its way). Level 3 is hidden around them
##   and its sky swapped for the hospital's. The controls go, the looking stays.
## [br]2. [constant Phase.SLOWING]: time winds down (an [Engine.time_scale] ramp) to a crawl,
##   the music winding down and fading out with it, with the freeze sound ("brwooom"); the
##   rider drifts to a stop in mid air.
## [br]3. [constant Phase.HOSPITAL]: the rider hangs still (its physics held, flight kept)
##   while the [code]hospital[/code] dialogue plays over the heart monitor alone (user
##   2026-11-29: "go to just the montior sfx"); the mouse and the right stick still turn
##   the camera round the rider.
## [br]4. [constant Phase.RESUMING]: another flash, level 3 is back with its sky, the resume
##   sound ("bwoom"), and time and the music wind up from the crawl to full speed, the music
##   fading back in: the ride carries on.
## [br]Then [signal finished] and the node frees itself. Time, the music and the level are
## put back however it ends, even when it is freed half way.

## Time runs again and the player has the controls back.
signal finished

enum Phase { IDLE, ARRIVING, SLOWING, HOSPITAL, RESUMING, DONE }

## Chickbry's hospital.bry. Loaded when needed, not preloaded: like the other levels with
## Bryce library models it is kept out of git, and a checkout without it must still run
## (the rider then hangs in level 3 for the talk).
const HOSPITAL_ART_PATH := "res://Assets/Levels/hospital.tscn"
const DIALOGUE_BOX_SCENE := preload("res://scenes/ui/dialogue_box.tscn")
const TIME_STOP_SHADER := preload("res://scenes/ui/shaders/time_stop.gdshader")
const FREEZE_SOUND := preload("res://Sfx/time_freeze.ogg")
const RESUME_SOUND := preload("res://Sfx/time_resume.ogg")
const DIALOGUE_ID := &"hospital"
## Name of the hospital art once it is in the level.
const ART_NAME := &"HospitalArt"
## Above the levels' UI and the pause menu (50), under the screen fade (128).
const LAYER := 60
const SOUND_BUS := &"SFX"
const SOUND_DB := -2.0
## The crawl time slows to, and starts again from.
const SLOW_TIME_SCALE := 0.05
## The music's speed at the bottom of the wind-down and the start of the wind-up.
const SLOW_MUSIC_PITCH := 0.3
## The light smear while time slows (time_stop.gdshader's strength); gone once it hangs.
const SLOW_SMEAR := 0.3
const HEART_MONITOR := true
const CAMERA_NODE := ^"Camera"
const ENVIRONMENT_NODE := ^"WorldEnvironment"
## The art's own nodes that would fight the level's: its camera, its sky capture.
const DROPPED_NODES: Array[NodePath] = [^"Camera", ^"SkyCapture"]
## Meta on a built hospital art: its own sky, taken out of the art to swap in.
const SKY_META := &"hospital_sky"

## Seconds for the flash in and out, for time to wind down and to wind back up.
@export var cut_seconds: float = 0.3
@export var slow_seconds: float = 1.5
@export var resume_seconds: float = 0.8

var phase: Phase = Phase.IDLE
## The level the rider flew into (level 3), hidden round the hospital.
var level: LevelController = null
## Sound output; the [code]AudioDirector[/code] autoload unless set before [method play].
var audio_director: Node = null
## The hospital's dialogue box, and the hospital art (in the level, round the rider).
var dialogue_box: DialogueBox = null
var art: Node3D = null
## A hospital art built ahead ([method build_art]); taken out of wherever it is when used.
var prepared_art: Node3D = null
## The hospital is round the rider now.
var showing_hospital: bool:
	get:
		return art != null and is_instance_valid(art) and art.is_inside_tree() and art.visible
## The smear and tear on screen now (time_stop.gdshader's strength and tear).
var smear: float = 0.0:
	set(value):
		smear = value
		_apply_effect()
var tear: float = 0.0:
	set(value):
		tear = value
		_apply_effect()

var _effect: ColorRect = null
var _voice: DialogueVoice = null
var _sound: AudioStreamPlayer = null
var _tween: Tween = null
var _held_nodes: Array[Node] = []
var _hidden_nodes: Array[Node3D] = []
var _environment: WorldEnvironment = null
var _level_sky: Environment = null
var _hospital_sky: Environment = null
var _music_held: bool = false
var _level_ui: CanvasLayer = null


## Plays the interlude as a child of [param host] (the [GameFlow], or the test hub) over
## [param on_level], the level just ridden into, with [param pause_menu] off until time runs
## again. Returns it ([signal finished] tells when it is over).
## [param prepared] is a hospital art made ahead with [method build_art] (and drawn once out of
## sight, so its shaders are ready): it is used instead of loading and building one then.
static func start(host: Node, on_level: LevelController, pause_menu: PauseMenu,
		director: Node = null, prepared: Node3D = null) -> HospitalInterlude:
	var interlude := HospitalInterlude.new()
	interlude.name = "HospitalInterlude"
	interlude.audio_director = director
	interlude.prepared_art = prepared
	host.add_child(interlude)
	if pause_menu != null:
		var was := pause_menu.enabled
		pause_menu.enabled = false
		interlude.finished.connect(func() -> void:
			if is_instance_valid(pause_menu):
				pause_menu.enabled = was)
	interlude.play(on_level)
	return interlude


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_meta("verify_unit", "HospitalInterlude")
	dialogue_box = DIALOGUE_BOX_SCENE.instantiate() as DialogueBox
	dialogue_box.name = "DialogueBox"
	add_child(dialogue_box)
	dialogue_box.sequence_finished.connect(_on_dialogue_box_sequence_finished)
	_effect = ColorRect.new()
	_effect.name = "TimeStop"
	_effect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = TIME_STOP_SHADER
	_effect.material = material
	add_child(_effect)
	_apply_effect()
	_sound = AudioStreamPlayer.new()
	_sound.name = "Sound"
	_sound.bus = SOUND_BUS
	_sound.volume_db = SOUND_DB
	add_child(_sound)


## The player looks round the whole time: the mouse turns the camera round the rider.
func _unhandled_input(event: InputEvent) -> void:
	if not _looking() or not event is InputEventMouseMotion:
		return
	level.skater.camera_rig.look_mouse((event as InputEventMouseMotion).relative)
	get_viewport().set_input_as_handled()


## ...and so does the right stick (in real seconds, time may be crawling).
func _process(delta: float) -> void:
	if not _looking():
		return
	var real := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	level.skater.camera_rig.turn(stick * level.skater.arrow_look_scale, real)


func _exit_tree() -> void:
	_restore()


## Flies the rider of [param on_level] (the level the flow has just ridden into) into the
## hospital, as the class docs tell. Does nothing without a level with a skater.
func play(on_level: LevelController) -> void:
	if phase != Phase.IDLE or on_level == null or on_level.skater == null:
		return
	level = on_level
	if audio_director == null:
		audio_director = AudioDirector
	level.skater.set_input_enabled(false)
	MouseCursor.capture()
	phase = Phase.ARRIVING
	await _tear_in()
	_enter_hospital()
	await _tear_out()
	phase = Phase.SLOWING
	await _slow_down()
	_hold_level(true)
	Engine.time_scale = 1.0
	phase = Phase.HOSPITAL
	_start_hospital_sound()
	dialogue_box.play(DialogueLibrary.load_directory().get(DIALOGUE_ID) as DialogueSequence)


## True while the player may look round (from flying in until time runs again).
func _looking() -> bool:
	return phase != Phase.IDLE and phase != Phase.DONE and is_instance_valid(level) \
		and level.skater != null


## Puts the hospital round the rider and hides the level.
func _enter_hospital() -> void:
	art = _make_art()
	if art == null:
		return
	level.add_child(art)
	art.global_transform = _art_place(art)
	for child: Node in level.get_children():
		if child is Node3D and child != art and child != level.skater \
				and (child as Node3D).visible:
			(child as Node3D).visible = false
			_hidden_nodes.append(child as Node3D)
	if level.hud != null:
		level.hud.visible = false
	# Level 3's own on-screen marks (the route arrow, its dialogue) go too.
	_level_ui = level.get_node_or_null(level.ui_layer_path) as CanvasLayer
	if _level_ui != null and _level_ui.visible:
		_level_ui.visible = false
	else:
		_level_ui = null
	_environment = _find_environment(level.get_node_or_null(^"Art"))
	if _environment != null and _hospital_sky != null:
		_level_sky = _environment.environment
		_environment.environment = _hospital_sky


## Takes the hospital away and shows the level again.
func _leave_hospital() -> void:
	if art != null and is_instance_valid(art):
		art.queue_free()
		art.visible = false
	for node: Node3D in _hidden_nodes:
		if is_instance_valid(node):
			node.visible = true
	_hidden_nodes.clear()
	if is_instance_valid(level) and level.hud != null:
		level.hud.visible = true
	if _level_ui != null and is_instance_valid(_level_ui):
		_level_ui.visible = true
	_level_ui = null
	if _environment != null and is_instance_valid(_environment) and _level_sky != null:
		_environment.environment = _level_sky
	_level_sky = null


## The hospital art: [member prepared_art] when one was built ahead, else built now.
func _make_art() -> Node3D:
	var made: Node3D = null
	if prepared_art != null and is_instance_valid(prepared_art):
		made = prepared_art
		prepared_art = null
		if made.get_parent() != null:
			made.get_parent().remove_child(made)
	else:
		made = build_art()
	if made != null:
		_hospital_sky = made.get_meta(SKY_META, null) as Environment
	return made


## The hospital art, ready to stand in the level: no camera, sky capture or collision of its
## own, its sky kept (meta [constant SKY_META]) to swap in. Null when the art is missing.
static func build_art() -> Node3D:
	if not ResourceLoader.exists(HOSPITAL_ART_PATH):
		return null
	var scene := load(HOSPITAL_ART_PATH) as PackedScene
	var made := scene.instantiate() as Node3D if scene != null else null
	if made == null:
		return null
	made.name = String(ART_NAME)
	# The art's root script sets the viewport's render scale; the level's art already has.
	made.set_script(null)
	var environment := made.get_node_or_null(ENVIRONMENT_NODE) as WorldEnvironment
	if environment != null:
		made.set_meta(SKY_META, environment.environment)
		made.remove_child(environment)
		environment.free()
	for path: NodePath in DROPPED_NODES:
		var node := made.get_node_or_null(path)
		if node != null:
			node.get_parent().remove_child(node)
			node.free()
	for shape: Node in made.find_children("*", "CollisionShape3D", true, false):
		shape.get_parent().remove_child(shape)
		shape.free()
	return made


## Where the art goes: its own camera's place (on the level) lands on the player's camera,
## turned the same way about the vertical, so the player sees the room as Chickbry framed it.
func _art_place(made: Node3D) -> Transform3D:
	var player_view := level.skater.camera.global_transform
	var scene := load(HOSPITAL_ART_PATH) as PackedScene
	var own_camera := Transform3D.IDENTITY
	var probe := scene.instantiate() as Node3D
	var camera := probe.get_node_or_null(CAMERA_NODE) as Node3D
	if camera != null:
		own_camera = camera.transform
	probe.free()
	var place := made.transform
	return _flat(player_view) * _flat(own_camera).affine_inverse() * place


## [param t] turned only about the vertical (its heading kept, any tilt dropped).
static func _flat(t: Transform3D) -> Transform3D:
	var forward := -t.basis.z
	var yaw := atan2(-forward.x, -forward.z)
	return Transform3D(Basis(Vector3.UP, yaw), t.origin)


static func _find_environment(node: Node) -> WorldEnvironment:
	if node == null:
		return null
	if node is WorldEnvironment:
		return node as WorldEnvironment
	for child: Node in node.get_children():
		var found := _find_environment(child)
		if found != null:
			return found
	return null


func _tear_in() -> void:
	_tween = _real_tween()
	_tween.tween_property(self, ^"tear", 1.0, cut_seconds * 0.5)
	await _tween.finished


func _tear_out() -> void:
	_tween = _real_tween()
	_tween.tween_property(self, ^"tear", 0.0, cut_seconds * 0.5)
	await _tween.finished


func _slow_down() -> void:
	_play_sound(FREEZE_SOUND)
	_tween = _real_tween()
	_tween.set_parallel(true)
	_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_method(_set_time_scale, 1.0, SLOW_TIME_SCALE, slow_seconds)
	_tween.tween_method(_set_music_pitch, 1.0, SLOW_MUSIC_PITCH, slow_seconds)
	# The volume holds a moment and then goes with the pitch: "bwooom", then gone.
	_tween.tween_method(_set_music_fade, 1.0, 0.0, slow_seconds) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(self, ^"smear", SLOW_SMEAR, slow_seconds * 0.4)
	_tween.chain().tween_property(self, ^"smear", 0.0, slow_seconds * 0.6)
	await _tween.finished
	_hold_music(true)


func _resume() -> void:
	phase = Phase.RESUMING
	_stop_hospital_sound()
	await _tear_in()
	dialogue_box.visible = false
	_leave_hospital()
	Engine.time_scale = SLOW_TIME_SCALE
	_hold_level(false)
	_play_sound(RESUME_SOUND)
	_set_music_fade(0.0)
	_hold_music(false)
	_set_music_pitch(SLOW_MUSIC_PITCH)
	_tween = _real_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, ^"tear", 0.0, cut_seconds)
	_tween.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_tween.tween_method(_set_time_scale, SLOW_TIME_SCALE, 1.0, resume_seconds)
	_tween.tween_method(_set_music_pitch, SLOW_MUSIC_PITCH, 1.0, resume_seconds)
	# Swells back in quickly as the tape spins up: "bwoom", and it is playing again.
	_tween.tween_method(_set_music_fade, 0.0, 1.0, resume_seconds) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	await _tween.finished
	_restore()
	phase = Phase.DONE
	finished.emit()
	queue_free()


## Puts back whatever the interlude still holds: time, the music, the level, the controls.
func _restore() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if phase == Phase.IDLE or phase == Phase.DONE:
		return
	Engine.time_scale = 1.0
	_set_music_pitch(1.0)
	_set_music_fade(1.0)
	_hold_music(false)
	_hold_level(false)
	_leave_hospital()
	_stop_hospital_sound()
	smear = 0.0
	tear = 0.0
	if is_instance_valid(level) and level.skater != null:
		level.skater.set_input_enabled(true)
		level.skater.refresh_mouse()


## Holds the rider still in mid air ([param held], flight kept) with its score keeper and
## ride sounds, or lets them go. The camera still turns: look input comes in here.
func _hold_level(held: bool) -> void:
	if not is_instance_valid(level):
		return
	if held:
		_held_nodes.clear()
		for node: Node in [level.skater, level.score_keeper, level.audio_bridge]:
			if node != null and node.process_mode != Node.PROCESS_MODE_DISABLED:
				node.process_mode = Node.PROCESS_MODE_DISABLED
				_held_nodes.append(node)
		if audio_director != null:
			audio_director.call(&"stop_all")
		return
	for node: Node in _held_nodes:
		if is_instance_valid(node):
			node.process_mode = Node.PROCESS_MODE_INHERIT
	_held_nodes.clear()


func _start_hospital_sound() -> void:
	if audio_director == null:
		return
	audio_director.call(&"set_heart_monitor", HEART_MONITOR)
	_voice = DialogueVoice.new()
	_voice.name = "DialogueVoice"
	add_child(_voice)
	_voice.bind(dialogue_box)


func _stop_hospital_sound() -> void:
	if audio_director == null or phase == Phase.IDLE:
		return
	audio_director.call(&"set_heart_monitor", false)


func _hold_music(held: bool) -> void:
	if audio_director == null or _music_held == held:
		return
	_music_held = held
	audio_director.call(&"hold_music", held)


func _set_music_pitch(scale: float) -> void:
	if audio_director != null:
		audio_director.call(&"set_music_pitch", scale)


func _set_music_fade(level: float) -> void:
	if audio_director != null and audio_director.has_method(&"set_music_fade"):
		audio_director.call(&"set_music_fade", level)


func _set_time_scale(scale: float) -> void:
	Engine.time_scale = scale


func _play_sound(stream: AudioStream) -> void:
	_sound.stream = stream
	_sound.play()


## A tween on real time: it runs while time itself is slowed or stopped.
func _real_tween() -> Tween:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	return create_tween().set_ignore_time_scale(true)


func _apply_effect() -> void:
	if _effect == null:
		return
	_effect.visible = smear > 0.001 or tear > 0.001
	var material := _effect.material as ShaderMaterial
	material.set_shader_parameter(&"strength", smear)
	material.set_shader_parameter(&"tear", tear)


func _on_dialogue_box_sequence_finished() -> void:
	_resume()
