extends Node
## The browser edition: rendering cut down for WebGL 2, and a notice saying so.
##
## A browser runs the Compatibility (WebGL 2) renderer, where each view of a world (the
## game camera, a portal's preview, a mirror floor's colour and depth views) draws its own
## directional shadow maps. The Chickbry level art lights its worlds with a Sun using four
## shadow splits out to 1500 m, so shadows were most of the frame (level 1: 1.19 M of 1.42 M
## primitives). On web this node, for everything that enters the tree:
## [br]- gives each [DirectionalLight3D] one shadow map reaching [constant SHADOW_REACH] and
##   switches shadows off on omni and spot lights;
## [br]- stops reflections: Chickbry's mirror floors (two extra full-size views a frame) show
##   only the sky their shader draws, curved mirrors never capture, the sky capture for
##   reflections runs once;
## [br]- switches glow off on every Environment;
## [br]- draws the 3D at [constant RENDER_SCALE] of the window (most levels' lo-fi look).
## [br]It also shows the browser edition's notice (scripts/ui/web_notice.gd) when it starts.
##
## Working on nodes as they enter the tree covers level art re-exported from Chickbry, levels
## built ahead for portals and the main menu's live pans without editing the scenes.
##
## Desktop builds start at full quality ([member active] is false) and watch their frame
## time: on a PC that cannot keep up (the median frame slower than [constant SLOW_FRAME]
## over [constant SLOW_WINDOWS] windows of [constant WATCH_WINDOW] s in a row, after
## [constant WATCH_DELAY] s of start-up) the same cuts switch on through [method activate]
## for the rest of the session, the watchdog then stepping further down if still slow. The
## launch option [code]-- --low-graphics[/code] and the Compatibility renderer switch them on
## from the start ([method starts_low]). No watching headless or while recording a movie.

## Directional shadows reach no further than this on web (m).
const SHADOW_REACH := 60.0
## The 3D is drawn at this share of the window on web.
const RENDER_SCALE := 0.5
## Mesh detail: higher picks coarser LODs sooner (Godot's default is 1).
const LOD_THRESHOLD := 4.0
## Chickbry's scripts, exported next to each level that uses them.
const MIRROR_PROBE_FILE := "chickbry_mirror_probe.gd"
const MIRROR_FLOOR_FILE := "chickbry_mirror_floor.gd"
const SKY_CAPTURE_FILE := "chickbry_sky_capture.gd"
const NOTICE := preload("res://scripts/ui/web_notice.gd")
## Steps quality down on machines that can't keep up (the library's adaptive watchdog).
const WATCHDOG := preload("res://recipes/rendering/adaptive-quality-watchdog/quality_watchdog.gd")
## The 3D's share of the window at each watchdog level (0 = full web quality).
const LEVEL_SCALES: Array[float] = [RENDER_SCALE, RENDER_SCALE, 0.35, 0.25]
## The longest a frame counts for the watchdog (s), and how long it waits after the screen
## changes before measuring again (s): loads are not a slow machine.
const HITCH_CAP := 0.05
const SETTLE_SECONDS := 3.0
## Chickbry's surface shaders all include this file.
const CHICKBRY_LOOK := "chickbry_look"
## Launch option (after [code]--[/code]) that switches the cuts on from the start.
const LOW_GRAPHICS_ARG := "--low-graphics"
## Launch option (after [code]--[/code]) that keeps full graphics: the desktop watchdog never
## switches the cuts on. For benches and screenshots under Xvfb, whose ~14 ms of present cost
## a frame reads as a slow PC.
const FULL_GRAPHICS_ARG := "--full-graphics"
## Desktop: a median frame slower than this (s) counts as slow (under 35 fps; at 45 a PC
## busy with other work for a few seconds went low, user 2026-11-29).
const SLOW_FRAME := 1.0 / 35.0
## Desktop: seconds of frames averaged at a time.
const WATCH_WINDOW := 2.0
## Desktop: slow windows in a row that switch the cuts on.
const SLOW_WINDOWS := 2
## Desktop: seconds after start-up before watching (first shader builds and loads).
const WATCH_DELAY := 8.0
## Desktop: a longer frame (a load, a hitch) counts as this long towards a window (s).
const MAX_COUNTED_FRAME := 0.1

## Emitted when the cuts switch on after start-up (a slow desktop PC).
signal activated

## Plain materials made so far, by the Chickbry material they stand in for.
static var _plain: Dictionary = {}

## True on web, on the Compatibility renderer, with [constant LOW_GRAPHICS_ARG], or once a
## slow desktop PC has switched the cuts on. Tests set it before the node enters the tree.
var active: bool = starts_low(OS.has_feature("web"), OS.get_cmdline_user_args(),
		RenderingServer.get_current_rendering_method())
## Show the browser edition's notice when this node starts (web only).
var show_notice: bool = OS.has_feature("web")
## Desktop: watch the frame time and switch the cuts on when it is slow.
var watch_frame_time: bool = not OS.has_feature("web") \
		and DisplayServer.get_name() != "headless" and Engine.get_write_movie_path().is_empty() \
		and watches_desktop(OS.get_cmdline_user_args())

var _scale_before: float = 1.0
var _lod_before: float = 1.0
## The quality watchdog (web only): level 1 hides the CRT filter and every shadow, levels 2
## and 3 lower the 3D resolution.
var watchdog: Node = null
var _was_paused: bool = false
var _settle: float = SETTLE_SECONDS
var _last_screen: String = ""
var _watched_seconds: float = 0.0
var _window_seconds: float = 0.0
## Desktop: the frame times of the window being watched (s).
var _window_times: PackedFloat32Array = PackedFloat32Array()
var _slow_windows: int = 0
## Set when a slow desktop PC switched the cuts on (not web, not --low-graphics): the art
## keeps its own materials, environment and sky, only resolution, LOD, shadows and mirrors are
## cut (user 2026-11-29: "misisng textures on tutorial", flat colours mid-session).
var keep_surfaces: bool = false


## True when the cuts are on from the start: in the browser, when the player asks for
## [constant LOW_GRAPHICS_ARG], and on the Compatibility renderer, which Godot falls back to on
## GPUs without Vulkan or Direct3D 12 (older laptops): OpenGL compiles Chickbry's shaders as
## slowly as WebGL does, and level 1 drew no frame for over 6 minutes on a GTX 1080.
static func starts_low(web: bool, user_args: PackedStringArray, rendering_method: String) -> bool:
	return web or LOW_GRAPHICS_ARG in user_args or rendering_method == "gl_compatibility"


## False when the player (or a bench) launched with [constant FULL_GRAPHICS_ARG].
static func watches_desktop(user_args: PackedStringArray) -> bool:
	return not FULL_GRAPHICS_ARG in user_args


func _enter_tree() -> void:
	if not active:
		return
	_switch_on()


## Switches the cuts on now, for everything in the tree and all that enters it later.
func activate() -> void:
	if active:
		return
	active = true
	if is_inside_tree():
		_switch_on()
	activated.emit()


func _switch_on() -> void:
	_scale_before = get_viewport().scaling_3d_scale
	get_viewport().scaling_3d_scale = minf(_scale_before, RENDER_SCALE)
	_lod_before = get_viewport().mesh_lod_threshold
	get_viewport().mesh_lod_threshold = maxf(_lod_before, LOD_THRESHOLD)
	get_tree().node_added.connect(_on_node_added)
	for node: Node in get_tree().root.find_children("*", "", true, false):
		_on_node_added(node)
	if watchdog == null:
		watchdog = WATCHDOG.new()
		watchdog.name = "QualityWatchdog"
		watchdog.set(&"max_level", LEVEL_SCALES.size() - 1)
		# a load or shader compile is a burst of long frames: each counts as one slow frame
		watchdog.set(&"max_frame_time", HITCH_CAP)
		watchdog.connect(&"quality_changed", _apply_level)
		add_child(watchdog)
	if show_notice:
		show_notice = false
		add_child.call_deferred(NOTICE.new())


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(active or watch_frame_time)


# Web status lines for the browser console (F12): which screen is up and when the game pauses.
func _process(delta: float) -> void:
	if not active:
		_watch_desktop(delta)
		return
	var paused := get_tree().paused
	_settle -= delta
	var flow := get_tree().current_scene
	var screen := ""
	if flow != null and flow.get(&"current_screen_id") != null:
		screen = str(flow.get(&"current_screen_id"))
	if screen != _last_screen:
		_settle = SETTLE_SECONDS
	if watchdog != null:
		watchdog.set(&"watching", not paused and _settle <= 0.0)
	if paused != _was_paused or screen != _last_screen:
		_was_paused = paused
		_last_screen = screen
		print("[web] t=%.1f s screen=%s paused=%s mouse=%d fps=%d" % [
				Time.get_ticks_msec() / 1000.0, screen, paused, Input.mouse_mode,
				Engine.get_frames_per_second()])


## Desktop, cuts off: watches the frame time and switches the cuts on when it stays slow. A
## window counts as slow by its median frame: at 60 Hz the normal frame is already 16.7 ms, so
## by the average a burst of long frames (a portal's first draw, a level built ahead) in two
## windows running passed for a slow PC and a fast one went to low graphics for the rest of
## the session (user 2026-11-28: "all water disspear glitch").
func _watch_desktop(delta: float) -> void:
	if active or get_tree().paused:
		return
	_watched_seconds += delta
	if _watched_seconds < WATCH_DELAY:
		return
	_window_seconds += minf(delta, MAX_COUNTED_FRAME)
	_window_times.append(delta)
	if _window_seconds < WATCH_WINDOW:
		return
	_window_times.sort()
	var median := _window_times[_window_times.size() / 2]
	_window_seconds = 0.0
	_window_times.clear()
	_slow_windows = _slow_windows + 1 if median > SLOW_FRAME else 0
	if _slow_windows >= SLOW_WINDOWS:
		print("WebQuality: frames taking %.1f ms (median), low graphics on." % (median * 1000.0))
		keep_surfaces = true
		activate()


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
		get_viewport().scaling_3d_scale = _scale_before
		get_viewport().mesh_lod_threshold = _lod_before


## Applies the web shadow settings to [param light].
static func tune(light: Light3D) -> void:
	if light == null or not light.shadow_enabled:
		return
	if WATCHDOG.level >= 1:
		light.shadow_enabled = false
		return
	# a portal's preview world: seen through a small opening, its shadows were the dearest
	# part of the frame (level 8: most of 401k primitives)
	if light.is_inside_tree() and light.get_viewport() is SubViewport:
		light.shadow_enabled = false
		return
	if light is DirectionalLight3D:
		var sun := light as DirectionalLight3D
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = minf(sun.directional_shadow_max_distance,
				SHADOW_REACH)
	else:
		light.shadow_enabled = false


## Curved mirrors never capture their surroundings: their shader draws sky and ground itself.
static func calm_mirror(node: Node) -> void:
	if _script_file(node) != MIRROR_PROBE_FILE:
		return
	node.set(&"refresh_seconds", 0.0)
	_after_ready(node, func() -> void: node.set_process(false))


## A mirror floor stops drawing the level twice a frame; its pictures are cleared once, so
## the floor shows only the sky its shader draws.
static func still_floor(node: Node) -> void:
	if _script_file(node) != MIRROR_FLOOR_FILE:
		return
	_after_ready(node, func() -> void: _clear_floor(node))


static func _clear_floor(node: Node) -> void:
	node.set_process(false)
	for pair: Array in [[&"_vp", &"_cam"], [&"_dvp", &"_dcam"]]:
		var view: RID = node.get(pair[0])
		var cam: RID = node.get(pair[1])
		if not view.is_valid():
			continue
		RenderingServer.camera_set_cull_mask(cam, 0)
		# At the level's lo-fi 3D scale a 2 px view drew at 1 px: no mip levels, and every
		# draw of it failed ("Too many mipmaps requested").
		RenderingServer.viewport_set_scaling_3d_scale(view, 1.0)
		RenderingServer.viewport_set_size(view, 2, 2)
		RenderingServer.viewport_set_update_mode(view, RenderingServer.VIEWPORT_UPDATE_ONCE)


## The sky picture reflections read is drawn once.
static func still_sky(node: Node) -> void:
	if _script_file(node) == SKY_CAPTURE_FILE:
		node.set(&"refresh_seconds", INF)


## Swaps a Chickbry surface shader on [param mesh] for a plain material in its colour. The
## shader (chickbry_look.gdshaderinc: twelve reflection pictures, palettes, glass traced
## through) took Chrome about 100 s to compile at the fade into the intro, then failed to
## link: the game froze on red. Materials are swapped once each and shared.
static func plain_surface(mesh: MeshInstance3D) -> void:
	var source := mesh.material_override as ShaderMaterial
	if source == null or source.shader == null \
			or not source.shader.code.contains(CHICKBRY_LOOK):
		return
	if not _plain.has(source):
		_plain[source] = plain_copy(source)
	mesh.material_override = _plain[source]


## A plain material standing in for Chickbry's [param source]: its colour (a palette
## texture's average colour, an image texture as the image), transparency and glow.
static func plain_copy(source: ShaderMaterial) -> StandardMaterial3D:
	var plain := StandardMaterial3D.new()
	var base: Vector3 = _param(source, &"base_color", Vector3(0.78, 0.78, 0.78))
	var colour := Color(base.x, base.y, base.z)
	# Chickbry's water has no base colour: it went flat grey. It keeps its own body colour,
	# with a glossy top that still catches the sky.
	var water: Variant = source.get_shader_parameter(&"water_color")
	if water is Vector3:
		var body := water as Vector3
		plain.albedo_color = Color(body.x, body.y, body.z)
		plain.roughness = 0.15
		plain.metallic = 0.3
		plain.metallic_specular = 1.0
		return plain
	var mode: int = _param(source, &"tex_mode", 0)
	if mode == 1:
		colour = _palette_average(source, colour)
	elif mode == 2 and source.get_shader_parameter(&"tex_image") is Texture2D:
		var image: Texture2D = source.get_shader_parameter(&"tex_image")
		var pixels: Vector2 = _param(source, &"img_size", Vector2.ONE)
		var per_unit: float = _param(source, &"img_scale", 4.0)
		plain.albedo_texture = image
		plain.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		plain.uv1_triplanar = true
		plain.uv1_world_triplanar = true
		plain.uv1_scale = Vector3.ONE * per_unit / maxf(pixels.x, 1.0)
		colour = Color.WHITE
	var metal: float = clampf(_param(source, &"metal", 0.0), 0.0, 1.0)
	var see_through: float = _param(source, &"transparency", 0.0)
	# Chickbry's metals take their brightness from what they reflect, and read nearly solid
	if metal > 0.0:
		see_through *= 0.5
	if see_through > 0.0:
		colour.a = clampf(1.0 - see_through, 0.15, 1.0)
		plain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		plain.cull_mode = BaseMaterial3D.CULL_DISABLED
	plain.albedo_color = colour
	plain.roughness = 1.0
	plain.metallic_specular = clampf(float(_param(source, &"specularity", 0.3)), 0.0, 1.0)
	# without reflections a metal would go grey: it keeps its colour lit from within instead
	var glow: float = maxf(_param(source, &"glow", 0.0), metal * 0.45)
	if glow > 0.0:
		plain.emission_enabled = true
		plain.emission = Color(colour.r, colour.g, colour.b)
		plain.emission_energy_multiplier = glow
	return plain


## Glow off: a chain of blur passes a frame on WebGL.
static func plain_environment(environment: Environment) -> void:
	if environment != null:
		environment.glow_enabled = false


func _on_node_added(node: Node) -> void:
	if node is Light3D:
		tune(node as Light3D)
	elif node is MeshInstance3D:
		if not keep_surfaces:
			plain_surface(node as MeshInstance3D)
		calm_mirror(node)
		still_floor(node)
	elif node is WorldEnvironment:
		if not keep_surfaces:
			plain_environment((node as WorldEnvironment).environment)
	elif node is Camera3D:
		if not keep_surfaces:
			plain_environment((node as Camera3D).environment)
	elif node is SubViewport:
		(node as SubViewport).scaling_3d_scale = minf(
				(node as SubViewport).scaling_3d_scale, _level_scale())
	elif node is Node3D:
		still_sky(node)


## Applies watchdog [param level] to everything already in the game.
func _apply_level(level: int) -> void:
	var root := get_tree().root
	if level >= 1:
		var crt := root.get_node_or_null(^"ScreenEffects/Crt") as CanvasItem
		if crt != null:
			crt.visible = false
		for light: Node in root.find_children("*", "Light3D", true, false):
			(light as Light3D).shadow_enabled = false
	var scale := _level_scale()
	get_viewport().scaling_3d_scale = minf(get_viewport().scaling_3d_scale, scale)
	for view: Node in root.find_children("*", "SubViewport", true, false):
		(view as SubViewport).scaling_3d_scale = minf((view as SubViewport).scaling_3d_scale, scale)
	print("[web] quality level %d: 3D at %.2f, shadows %s" % [level, scale,
			"off" if level >= 1 else "on"])


static func _level_scale() -> float:
	return LEVEL_SCALES[clampi(WATCHDOG.level, 0, LEVEL_SCALES.size() - 1)]


static func _param(source: ShaderMaterial, name: StringName, fallback: Variant) -> Variant:
	var value: Variant = source.get_shader_parameter(name)
	return fallback if value == null else value


# The palette's colours weighted by their shares (tex_cum is cumulative).
static func _palette_average(source: ShaderMaterial, fallback: Color) -> Color:
	var cols: Variant = source.get_shader_parameter(&"tex_cols")
	var cum: Variant = source.get_shader_parameter(&"tex_cum")
	var count: int = _param(source, &"tex_n", 0)
	if not (cols is Array or cols is PackedVector4Array) or not (cum is Array \
			or cum is PackedFloat32Array) or count <= 0:
		return fallback
	var sum := Vector4.ZERO
	var before := 0.0
	for i in mini(count, mini(cols.size(), cum.size())):
		var share := float(cum[i]) - before
		before = float(cum[i])
		var c: Variant = cols[i]
		var v := Vector4(c.r, c.g, c.b, 1.0) if c is Color else c as Vector4
		sum += v * share
	if before <= 0.0:
		return fallback
	return Color(sum.x / before, sum.y / before, sum.z / before)


static func _script_file(node: Node) -> String:
	var script := node.get_script() as Script
	return script.resource_path.get_file() if script != null else ""


static func _after_ready(node: Node, work: Callable) -> void:
	if node.is_node_ready():
		work.call()
	else:
		node.ready.connect(work, CONNECT_ONE_SHOT)
