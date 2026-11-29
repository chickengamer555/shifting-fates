class_name EndingLevel
extends LevelController
## The end of the game, past level 8's portal (GDD "Ending").
##
## The player rides out of level 8's portal into a white void. The music fades away, the
## rider rolls to a stop, and every god speaks at once through the god light (speaker
## [constant DialogueSpeakers.ALL_GODS], shown in the gods' flash), dialogue [code]ending[/code]:
## [br]- the player's line carrying [constant EVENT_RIDER_FADE] ("What's happening to me?")
##   makes the rider come apart in screen pixels ([code]pixel_fade.gdshader[/code]) that drift
##   up as gold motes, until nothing is left;
## [br]- each [constant EVENT_OH_GOD] line ("Oh god" x3) dims the void a step and brings the
##   hospital heart monitor in; the last one blinks the eyelids ([code]UI/EyeLids[/code]).
## [br]When it has been read the eyes shut, and open, blinking and very blurry, onto a hospital
## ceiling ([code]Hospital[/code], seen through its own blurred camera): no player model, no
## god light. Dialogue [code]ending_hospital[/code] plays (the mother, the player, the
## doctor). Then the eyes slowly close, the heart monitor fades and the credits roll
## ([CreditsRoll]) to [constant CREDITS_TRACK]. When they have gone the game is beaten
## ([member GameState.game_beaten], saved) and the level completes: the game flow fades back
## to the main menu, open on the [LevelSelect].

## Fired when the stage of the ending changes ([enum Stage]).
signal stage_changed(stage: Stage)

enum Stage { ARRIVING, VOID, WAKING, HOSPITAL, CLOSING, CREDITS, DONE }

const AUDIO_DIRECTOR := preload("res://autoload/audio_director.gd")
const PIXEL_FADE_SHADER := preload("res://scenes/levels/ending/pixel_fade.gdshader")
const EVENT_RIDER_FADE := &"rider_fade"
const EVENT_OH_GOD := &"oh_god"
const HOSPITAL_DIALOGUE_ID := &"ending_hospital"
const CREDITS_TRACK := MusicTracks.FOREVER_GLORY
## Eyelids fully out of the way (see eyelids.gdshader).
const LIDS_GONE := 2.5
## How many "Oh god" lines the void dims over.
const OH_GOD_COUNT := 3
## How bright the void (sky, ambient and sun together) is at the last "Oh god".
const DIM_LEVEL := 0.45
## Gold motes the rider comes apart into.
const MOTE_COLOR := Color(1.0, 0.82, 0.45)
const MOTE_SIZE := 0.05
## The off-screen prewarm view's size (px) and how many frames it draws.
const PREWARM_SIZE := Vector2i(96, 72)
const PREWARM_FRAMES := 12

## Seconds the rider rolls on into the void before the gods speak, easing to a stop from at
## least [member arrival_min_speed] m/s, so the way in is well behind them.
@export var arrival_seconds: float = 3.0
@export var arrival_min_speed: float = 7.0
## How far from the rider the void's shot stands (m), the height it looks at, and the
## seconds it takes to glide there from the follow camera.
@export var void_camera_distance: float = 4.5
@export var rider_look_height: float = 1.0
@export var void_camera_glide: float = 2.5
## Seconds the level's music takes to fade away in the void.
@export var music_fade_seconds: float = 4.0
## Seconds the rider takes to come apart.
@export var rider_fade_seconds: float = 3.5
## Seconds the eyes take to shut at the end of the void.
@export var shut_seconds: float = 1.4
## Seconds of dark before the eyes first open in the hospital.
@export var dark_hold_seconds: float = 2.0
## How far the eyes open in the hospital (eyelids.gdshader `open`): still sleepy.
@export var hospital_open: float = 0.62
## How blurry the hospital stays once the eyes have settled (1 = just woken).
@export_range(0.0, 1.0) var hospital_blur: float = 0.7
## Seconds the eyes take to close after the hospital dialogue (the GDD's "eyes close fade").
@export var close_seconds: float = 4.0
## Seconds of black between the eyes closing and the credits.
@export var credits_delay: float = 1.5

## Sound output. Null at ready means the [code]AudioDirector[/code] autoload.
var audio_director: AUDIO_DIRECTOR = null
## Where the ending is.
var stage: Stage = Stage.ARRIVING
## How far the rider has come apart (0 whole, 1 gone).
var rider_fade: float = 0.0:
	set(value):
		rider_fade = value
		for material: ShaderMaterial in _fade_materials:
			material.set_shader_parameter(&"dissolve", value)
## How far the eyes are open (see eyelids.gdshader): 0 shut, [constant LIDS_GONE] no lids.
var lids_open: float = LIDS_GONE:
	set(value):
		lids_open = value
		_apply_lids()
## How blurry the eyes see (see eyelids.gdshader): 1 just woken, never fully sharp.
var eye_blur: float = 0.0:
	set(value):
		eye_blur = value
		_apply_lids()
## "Oh god" lines said so far.
var oh_gods: int = 0

var _fade_materials: Array[ShaderMaterial] = []
var _void_camera: Camera3D = null
## A small off-screen view drawing everything the ending shows later (see [method _prewarm]).
var _prewarm_view: SubViewport = null
var _prewarm_frames: int = 0
## The credits' level art, loading on threads ahead of when it is shown.
var _art_requested: Dictionary[String, bool] = {}
var _motes: GPUParticles3D = null
var _lid_tween: Tween = null
var _sky_white: Color = Color.WHITE
var _ambient_bright: float = 1.0
var _sun_bright: float = 1.0
var _sway_time: float = 0.0
var _hospital_rest: Transform3D = Transform3D.IDENTITY

## Optional in a subclass's scene (the gold ending has no eyes to open and no hospital).
@onready var _lids: ColorRect = get_node_or_null(^"UI/EyeLids") as ColorRect
@onready var _credits: CreditsRoll = $UI/CreditsRoll
@onready var _hospital_camera: Camera3D = get_node_or_null(^"Hospital/Camera") as Camera3D
@onready var _void_environment: Environment = \
	($Art/WorldEnvironment as WorldEnvironment).environment
@onready var _void_light: DirectionalLight3D = $Art/Glow


func _ready() -> void:
	if audio_director == null:
		audio_director = AudioDirector
	_void_environment = _void_environment.duplicate() as Environment
	($Art/WorldEnvironment as WorldEnvironment).environment = _void_environment
	_sky_white = _void_environment.background_color
	_ambient_bright = _void_environment.ambient_light_energy
	_sun_bright = _void_light.light_energy
	if _hospital_camera != null:
		_hospital_rest = _hospital_camera.transform
	lids_open = LIDS_GONE
	_credits.finished.connect(_on_credits_finished)
	_credits.live_pan_ready.connect(_on_credits_live_pan_ready)
	super._ready()
	_prewarm()


func _process(delta: float) -> void:
	if _prewarm_view != null:
		_prewarm_frames -= 1
		if _prewarm_frames <= 0:
			_prewarm_view.queue_free()
			_prewarm_view = null
	if _hospital_camera != null and (stage == Stage.HOSPITAL or stage == Stage.CLOSING
			or stage == Stage.WAKING):
		# Lying there, breathing: the view drifts a little.
		_sway_time += delta
		var sway := Vector3(sin(_sway_time * 0.45) * 0.012, sin(_sway_time * 0.31) * 0.01,
			sin(_sway_time * 0.23) * 0.008)
		_hospital_camera.transform = _hospital_rest * Transform3D(
			Basis.from_euler(sway), Vector3.ZERO)
	if _motes != null and skater != null:
		_motes.global_position = skater.global_position + Vector3.UP * 0.9


func _begin_dialogue() -> void:
	# No controls, but no cutscene hold yet either: the rider rolls on clear of the way in
	# and eases to a stop before the gods speak.
	if skater != null:
		skater.set_input_enabled(false)
		var tween := create_tween()
		tween.tween_method(skater.set_speed, maxf(skater.speed, arrival_min_speed), 0.0,
			arrival_seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_set_stage(Stage.ARRIVING)
	get_tree().create_timer(arrival_seconds, false).timeout.connect(_speak_in_void)


func _speak_in_void() -> void:
	audio_director.stop_music(music_fade_seconds)
	_frame_rider()
	_set_stage(Stage.VOID)
	play_dialogue(find_dialogue(dialogue_id))


## The rider stops, and the view glides from behind them to a side-on shot that keeps the
## way in (and level 8 seen through it) out of the picture: nothing but white.
func _frame_rider() -> void:
	if skater == null:
		return
	skater.set_speed(0.0)
	skater.velocity = Vector3.ZERO
	var from := get_viewport().get_camera_3d()
	_void_camera = Camera3D.new()
	_void_camera.name = "VoidCamera"
	add_child(_void_camera)
	if from != null:
		_void_camera.global_transform = from.global_transform
		_void_camera.fov = from.fov
	_void_camera.make_current()
	var chest := skater.global_position + Vector3.UP * rider_look_height
	var away := -skater.heading
	if arrival_portal != null:
		away = skater.global_position - arrival_portal.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	var side := away.cross(Vector3.UP).normalized()
	var spot := chest + side * void_camera_distance + away * void_camera_distance * 0.3 \
		+ Vector3.UP * 0.5
	var target := Transform3D(Basis.looking_at(chest - spot, Vector3.UP), spot)
	var tween := create_tween().set_parallel()
	tween.tween_property(_void_camera, "global_transform", target, void_camera_glide) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_void_camera, "fov", 55.0, void_camera_glide)


func _handle_dialogue_event(event: StringName) -> void:
	match event:
		EVENT_RIDER_FADE:
			fade_rider()
		EVENT_OH_GOD:
			_oh_god()


func _handle_dialogue_finished() -> void:
	# The ending is one cutscene: the player never gets the board back.
	set_cutscene(true)
	match stage:
		Stage.VOID:
			_wake_up()
		Stage.HOSPITAL:
			_close_eyes()


## The rider comes apart into pixels and motes (the GDD's "player models pixel fades away").
func fade_rider() -> void:
	if skater == null or not _fade_materials.is_empty():
		return
	for node: Node in skater.rig.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		for surface: int in mesh.mesh.get_surface_count():
			var material := _fade_material(mesh.get_active_material(surface))
			mesh.set_surface_override_material(surface, material)
			_fade_materials.append(material)
	_start_motes()
	var tween := create_tween()
	tween.tween_property(self, "rider_fade", 1.0, rider_fade_seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(_on_rider_gone)


static func _fade_material(source: Material) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PIXEL_FADE_SHADER
	var base := source as BaseMaterial3D
	if base != null:
		material.set_shader_parameter(&"albedo", base.albedo_color)
		material.set_shader_parameter(&"roughness", base.roughness)
		if base.albedo_texture != null:
			material.set_shader_parameter(&"albedo_texture", base.albedo_texture)
			material.set_shader_parameter(&"use_texture", true)
	return material


func _start_motes() -> void:
	_motes = _make_motes()
	_motes.name = "RiderMotes"
	add_child(_motes)
	_motes.global_position = skater.global_position + Vector3.UP * 0.9
	_motes.emitting = true


static func _make_motes() -> GPUParticles3D:
	var motes := GPUParticles3D.new()
	motes.amount = 420
	motes.lifetime = 2.6
	motes.local_coords = false
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.35, 0.9, 0.35)
	process.direction = Vector3.UP
	process.spread = 70.0
	process.initial_velocity_min = 0.2
	process.initial_velocity_max = 1.0
	process.gravity = Vector3(0.0, 0.7, 0.0)
	process.damping_min = 0.3
	process.damping_max = 0.6
	var fade := Gradient.new()
	fade.set_color(0, MOTE_COLOR)
	fade.set_color(1, Color(MOTE_COLOR, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	motes.process_material = process
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * MOTE_SIZE
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.vertex_color_use_as_albedo = true
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cube.material = look
	motes.draw_pass_1 = cube
	return motes


func _on_rider_gone() -> void:
	skater.visible = false
	if _motes != null:
		_motes.emitting = false


## One of the "Oh god" lines: the void dims a step and the heart monitor comes in; on the
## last one the eyes blink.
func _oh_god() -> void:
	oh_gods += 1
	var dim := clampf(float(oh_gods) / float(OH_GOD_COUNT), 0.0, 1.0)
	var level := lerpf(1.0, DIM_LEVEL, dim)
	var tween := create_tween().set_parallel()
	tween.tween_property(_void_environment, "background_color",
		Color(_sky_white * level, 1.0), 0.8)
	tween.tween_property(_void_environment, "ambient_light_energy", _ambient_bright * level, 0.8)
	tween.tween_property(_void_light, "light_energy", _sun_bright * level, 0.8)
	if oh_gods == 1:
		audio_director.set_heart_monitor(true)
	if oh_gods >= OH_GOD_COUNT:
		# Only the last one: the eyes flicker, about to open somewhere else.
		_lids_to([[0.25, 0.18], [LIDS_GONE, 0.5]])


## The void ends: the eyes shut and open onto the hospital ceiling, then the bedside talk.
func _wake_up() -> void:
	_set_stage(Stage.WAKING)
	_lids_to([[0.0, shut_seconds]])
	await _lid_tween.finished
	if skater != null:
		skater.visible = false
	if _motes != null:
		_motes.emitting = false
	_void_light.visible = false
	_hospital_camera.make_current()
	if dialogue_box != null:
		dialogue_box.orbs_visible = false
	eye_blur = 1.0
	await get_tree().create_timer(dark_hold_seconds, false).timeout
	# Blinking awake: a crack of light, shut again, then sleepily open.
	_lids_to([[hospital_open * 0.5, 1.6], [0.06, 0.35], [hospital_open * 1.1, 1.8],
		[hospital_open, 0.9]])
	# Focus comes back a little while they lie there, never all the way.
	create_tween().tween_property(self, "eye_blur", hospital_blur, 12.0) \
		.set_delay(4.0).set_trans(Tween.TRANS_SINE)
	await _lid_tween.finished
	_set_stage(Stage.HOSPITAL)
	play_dialogue(find_dialogue(HOSPITAL_DIALOGUE_ID))


## The GDD's "eyes close fade", then the credits.
func _close_eyes() -> void:
	_set_stage(Stage.CLOSING)
	_lids_to([[hospital_open * 0.7, close_seconds * 0.4], [hospital_open * 0.8, 0.5],
		[0.0, close_seconds * 0.6]])
	audio_director.duck_ambience(1.0, close_seconds)
	await _lid_tween.finished
	audio_director.set_heart_monitor(false)
	await get_tree().create_timer(credits_delay, false).timeout
	roll_credits()


## The credits roll over black to [constant CREDITS_TRACK].
func roll_credits() -> void:
	_set_stage(Stage.CREDITS)
	if dialogue_box != null:
		dialogue_box.visible = false
	audio_director.duck_ambience(0.0)
	audio_director.play_music(MusicTracks.load_stream(CREDITS_TRACK), 2.0,
		AudioMix.track_db(CREDITS_TRACK))
	_credits.roll()


func _on_credits_finished() -> void:
	_set_stage(Stage.DONE)
	audio_director.stop_music(1.5)
	# The game is beaten: from now on Play opens the level select (the game flow shows it
	# next) and points carry from level to level.
	game_state.game_beaten = true
	_complete()


## Tweens the eyelids through [param steps]: [[open, seconds], ...].
func _lids_to(steps: Array) -> void:
	if _lid_tween != null and _lid_tween.is_valid():
		_lid_tween.kill()
	_lid_tween = create_tween()
	for step: Array in steps:
		_lid_tween.tween_property(self, "lids_open", float(step[0]), float(step[1])) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Draws, once and off screen, everything the ending only shows later: the hospital
## through its own camera and environment, the eyelids' blur, the rider's pixel fade and
## the gold motes. Their shaders are compiled now, while the void is built in the background
## (the game flow builds it as soon as level 8's exit opens), so nothing hitches when they
## first appear.
func _prewarm() -> void:
	_prewarm_view = SubViewport.new()
	_prewarm_view.name = "Prewarm"
	_prewarm_view.size = PREWARM_SIZE
	_prewarm_view.world_3d = get_world_3d()
	_prewarm_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera := Camera3D.new()
	if _hospital_camera != null:
		camera.environment = _hospital_camera.environment
		camera.fov = _hospital_camera.fov
	_prewarm_view.add_child(camera)
	if _lids != null:
		var lids := ColorRect.new()
		lids.material = (_lids.material as ShaderMaterial).duplicate()
		(lids.material as ShaderMaterial).set_shader_parameter(&"blur", 1.0)
		(lids.material as ShaderMaterial).set_shader_parameter(&"open", 0.6)
		lids.size = Vector2(PREWARM_SIZE)
		_prewarm_view.add_child(lids)
	if _hospital_camera != null:
		$Hospital.add_child(_prewarm_view)
		camera.global_transform = _hospital_camera.global_transform
	else:
		add_child(_prewarm_view)
	camera.current = true
	var sample := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.2
	sample.mesh = quad
	var fade := _fade_material(null)
	fade.set_shader_parameter(&"dissolve", 0.5)
	sample.material_override = fade
	_prewarm_view.add_child(sample)
	sample.global_transform = camera.global_transform * Transform3D(Basis.IDENTITY,
		Vector3(0.0, 0.0, -1.0))
	var motes := _make_motes()
	motes.amount = 8
	_prewarm_view.add_child(motes)
	motes.global_position = sample.global_position
	motes.emitting = true
	_prewarm_frames = PREWARM_FRAMES
	# The credits' first level art loads on a thread now, long before it is needed.
	_request_art(CreditsRoll.LEVEL_ART[0])


func _request_art(path: String) -> void:
	if _art_requested.has(path):
		return
	_art_requested[path] = true
	ResourceLoader.load_threaded_request(path)


## The credits started flying through [param path]: the next level art starts loading.
func _on_credits_live_pan_ready(path: String) -> void:
	var index := CreditsRoll.LEVEL_ART.find(path)
	if index >= 0:
		_request_art(CreditsRoll.LEVEL_ART[(index + 1) % CreditsRoll.LEVEL_ART.size()])


func _apply_lids() -> void:
	if _lids == null:
		return
	var material := _lids.material as ShaderMaterial
	material.set_shader_parameter(&"open", lids_open)
	material.set_shader_parameter(&"blur", eye_blur)
	_lids.visible = lids_open < LIDS_GONE or eye_blur > 0.0


func _set_stage(next: Stage) -> void:
	stage = next
	stage_changed.emit(next)
