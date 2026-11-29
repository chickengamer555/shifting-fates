class_name ShaderWarmup
extends CanvasLayer
## Prepares the GPU for every level before the menu, once per PC: each level is built asleep
## (as [LevelRide] builds the next one during play: its art, portals, barriers, lids, lights
## and the next world seen through its portal) and drawn off-screen until the graphics driver
## has compiled all its pipelines, behind a progress screen ("first launch only").
##
## The Chickbry art's shaders are huge and are set as material overrides, which Godot can't
## precompile while a scene loads: the driver compiled each pipeline (about 0.5-2 s apiece) on
## the frame a level was first drawn. Unwarmed, that froze the game for up to 14 s right at a
## portal unlock or just after riding into a new level, about 41 s in all over a first
## playthrough on a GTX 1080 (user 2026-11-28: "crazy lag when unlock portals and going to new
## zone"). The driver and Godot keep what they compiled on disk, so later launches skip this:
## [method needed] compares a stamp of this build, engine, GPU, driver and renderer with the
## one saved after the last warmup. The art's collision is built here too ([TrimeshCache] and
## the physics engine keep it), so levels built ahead during play cost less as well.

signal finished

const STAMP_PATH := "user://shader_warmup.cfg"
## Folders searched for the shader sources the stamp covers ([method shader_sources_md5]).
const SHADER_ROOTS: PackedStringArray = ["res://Assets", "res://scenes", "res://scripts",
	"res://third_party"]
const STAMP_SECTION := "warmup"
const STAMP_KEY := "stamp"
## Frames an art view is drawn at least, and at most.
const MIN_FRAMES := 4
const MAX_FRAMES := 240
## Frames in a row with no new pipeline compiled that count as done.
const SETTLED_FRAMES := 3
## Directions the warmup camera looks, a few frames each (the sky, mirrors and the art around).
const LOOKS: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT,
	Vector3(0.0, -0.5, -1.0)]

## Scenes to warm, in order: levels (built asleep) or bare art. Defaults to every level's
## art ([constant LevelNames.ART]); [GameFlow] gives its level scenes.
var art_paths: PackedStringArray = PackedStringArray(LevelNames.ART)
## Scenes warmed so far (a path that fails to load is skipped).
var done_count: int = 0

var _label: Label = null
var _bar: ProgressBar = null


## True when this PC has not been warmed for this build, engine, GPU, driver and renderer.
## Never headless (no GPU), where tests build GameFlow.
static func needed() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var config := ConfigFile.new()
	if config.load(STAMP_PATH) != OK:
		return true
	return String(config.get_value(STAMP_SECTION, STAMP_KEY, "")) != stamp()


## What a warmup is good for: the game's shaders (their source), the engine, the renderer,
## the GPU and its driver. Not the executable: Godot's shader cache and the driver's pipeline
## cache are keyed by shader code, so a new build with the same shaders needs no warmup (the
## executable's time in the stamp made every new build warm again; user 2026-11-29:
## "preparing graphics is still there??").
static func stamp() -> String:
	var parts := PackedStringArray([
		shader_sources_md5(),
		Engine.get_version_info().get("string", ""),
		RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_vendor(),
		RenderingServer.get_video_adapter_name(),
		" ".join(OS.get_video_adapter_driver_info()),
	])
	return "|".join(parts).md5_text()


## One MD5 over every shader source file the game ships (*.gdshader, *.gdshaderinc under
## [constant SHADER_ROOTS]), by path and content.
static func shader_sources_md5() -> String:
	var files := PackedStringArray()
	for root: String in SHADER_ROOTS:
		_collect_shaders(root, files)
	files.sort()
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_MD5)
	for path: String in files:
		hashing.update(path.to_utf8_buffer())
		hashing.update(FileAccess.get_md5(path).to_utf8_buffer())
	return hashing.finish().hex_encode()


static func _collect_shaders(dir_path: String, into: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file: String in dir.get_files():
		if file.ends_with(".gdshader") or file.ends_with(".gdshaderinc"):
			into.append(dir_path.path_join(file))
	for sub: String in dir.get_directories():
		if not sub.begins_with("."):
			_collect_shaders(dir_path.path_join(sub), into)


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_screen()


## Warms every art scene in [member art_paths], then saves the stamp and emits [signal finished].
func run() -> void:
	if not art_paths.is_empty():
		ResourceLoader.load_threaded_request(art_paths[0])
	for i in art_paths.size():
		_show_progress(i)
		var path := art_paths[i]
		var scene := ResourceLoader.load_threaded_get(path) as PackedScene
		# The next art loads on a thread while this one is drawn.
		if i + 1 < art_paths.size():
			ResourceLoader.load_threaded_request(art_paths[i + 1])
		if scene != null:
			await _warm(scene)
			done_count += 1
	_show_progress(art_paths.size())
	_save_stamp()
	finished.emit()


func _warm(scene: PackedScene) -> void:
	var art := scene.instantiate()
	if art is LevelController:
		(art as LevelController).dormant = true
	TrimeshCache.prepare(art)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = get_viewport().get_visible_rect().size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.audio_listener_enable_3d = false
	view.gui_disable_input = true
	add_child(view)
	_add_feature_lights(view)
	view.add_child(art)
	var camera := Camera3D.new()
	view.add_child(camera)
	var eye := art.find_child("Camera", true, false) as Node3D
	camera.global_position = eye.global_position if eye != null else Vector3(0.0, 2.0, 0.0)
	camera.current = true
	var settled := 0
	var last := _compiled()
	var frame := 0
	while frame < MAX_FRAMES:
		var look := LOOKS[(frame / 2) % LOOKS.size()]
		camera.look_at(camera.global_position + look, Vector3.UP)
		await get_tree().process_frame
		frame += 1
		var now := _compiled()
		settled = settled + 1 if now == last else 0
		last = now
		if frame >= MIN_FRAMES + LOOKS.size() * 2 and settled >= SETTLED_FRAMES:
			break
	view.queue_free()
	await get_tree().process_frame


## Godot compiles each surface's pipelines for the render features met so far in the run. A
## shadowed omni light (level 3's fire) switched one on part-way through: every level drawn
## before it needed new pipelines in play (5 s on level 1's build of level 2). Lights casting
## each kind of shadow go into every view first, so all levels are warmed with them on.
static func _add_feature_lights(view: SubViewport) -> void:
	var far := Vector3(0.0, -10000.0, 0.0)
	for mode: OmniLight3D.ShadowMode in [OmniLight3D.SHADOW_CUBE, OmniLight3D.SHADOW_DUAL_PARABOLOID]:
		var omni := OmniLight3D.new()
		omni.shadow_enabled = true
		omni.omni_shadow_mode = mode
		omni.omni_range = 0.5
		omni.position = far
		view.add_child(omni)
	var spot := SpotLight3D.new()
	spot.shadow_enabled = true
	spot.spot_range = 0.5
	spot.position = far
	view.add_child(spot)


## Pipelines compiled so far (all steps but the background specializations).
static func _compiled() -> int:
	return RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS) \
		+ RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH) \
		+ RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE) \
		+ RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)


func _save_stamp() -> void:
	var config := ConfigFile.new()
	config.set_value(STAMP_SECTION, STAMP_KEY, stamp())
	config.save(STAMP_PATH)


func _build_screen() -> void:
	var cover := ColorRect.new()
	cover.color = Color.BLACK
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(cover)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(centre)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(480.0, 0.0)
	box.add_theme_constant_override(&"separation", 14)
	centre.add_child(box)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_label)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0.0, 10.0)
	box.add_child(_bar)
	var note := Label.new()
	note.text = "First launch only: this keeps the game smooth later."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.modulate = Color(1.0, 1.0, 1.0, 0.55)
	box.add_child(note)


func _show_progress(index: int) -> void:
	var total := maxi(art_paths.size(), 1)
	if _label != null:
		_label.text = "Preparing graphics for this PC...  %d / %d" % [
				mini(index + 1, total), total]
	if _bar != null:
		_bar.max_value = total
		_bar.value = index
