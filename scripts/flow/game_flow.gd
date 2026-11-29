class_name GameFlow
extends Node
## Owns the one screen on show and moves between them behind a fade.
##
## Lives in the persistent boot scene [code]scenes/game.tscn[/code]; every screen (menu,
## opening, levels) is a child of [code]Screens[/code] and is freed when the next one comes in.
## Order: main menu -> (new game) opening -> intro -> level 1 (tutorial) -> level 2 -> ...
## Load game reads the save and jumps straight to [member GameState.current_level]. Past the
## last level scene the flow returns to the menu.
## [br]Screens only signal up ([signal MainMenu.new_game_requested],
## [signal OpeningScene.finished], [signal LevelController.level_completed]); the flow decides.
## [br]The way out of the opening is one continuous shot: its white flash is taken over by
## the fade, burns to [member intro_reveal_color] (the intro's red sky), and the red unveils
## the intro. Never a black frame in between.
## [br]Riding through a level's exit portal is seamless, the GDD's "portals displaying next
## area that player gets to seamlessly fly through": no fade, the next level (loaded in the
## background from the moment the exit opened) comes in at once and the player rides on out
## of its way in with the speed and view they went in with
## ([member LevelController.exit_handoff], [member LevelController.arrival_handoff]). It
## works both ways: riding back through a level's way in returns to the previous level, out
## of its exit. A [LevelRide] keeps the previous level (the one just left) and the next one
## (built in the background once the exit opens) built and asleep, so the swap needs no
## loading and nothing freezes. Past the last level, or without a handoff, it fades as usual.
## [br]The first ride out of level [member hospital_after_level] (2) into the next stops dead
## in the [HospitalInterlude] (time slows, freezes, the hospital, then the ride carries on),
## once a game and never after the game is beaten.
## [br]Every swap calls [method AudioDirector.stop_all], so loops from one screen never play
## on into the next. The flow also owns the [PauseMenu]: enabled on the opening and levels,
## off on the menu and during transitions; its quit request returns to the menu.

## A new screen is on show. [param screen_id] is one of the [code]SCREEN_*[/code] ids.
signal screen_changed(screen_id: StringName)

const GAME_STATE := preload("res://autoload/game_state.gd")
const AUDIO_DIRECTOR := preload("res://autoload/audio_director.gd")
## Every current screen is in this group, so a leak shows up as a second member.
const SCREEN_GROUP := &"flow_screen"
## Frames a new screen is drawn under the shade before the reveal starts.
const COVERED_FRAMES := 3
const SCREEN_MENU := &"menu"
const SCREEN_OPENING := &"opening"
const SCREEN_INTRO := &"intro"
const SCREEN_LEVEL := &"level"
## Seconds the cover must have waited for the build before "Loading" shows.
const LOADING_SHOWS_AFTER := 0.4
## A frame at most this long (ms) counts as smooth for [method _settle_under_cover].
const SETTLED_FRAME_MS := 40.0
## Smooth frames in a row that end [method _settle_under_cover].
const SETTLED_FRAMES := 20
## Seconds [method _settle_under_cover] waits at most.
const SETTLE_MAX_SECONDS := 3.0

@export_file("*.tscn") var menu_scene_path: String = "res://scenes/ui/main_menu.tscn"
@export_file("*.tscn") var opening_scene_path: String = "res://scenes/levels/opening.tscn"
@export_file("*.tscn") var intro_scene_path: String = "res://scenes/levels/intro.tscn"
## Gameplay level scenes by level number: index 0 is [constant GAME_STATE.FIRST_LEVEL].
@export_file("*.tscn") var level_scene_paths: PackedStringArray = [
	"res://scenes/levels/level_1.tscn",
	"res://scenes/levels/level_2.tscn",
	"res://scenes/levels/level_3.tscn",
	"res://scenes/levels/level_4.tscn",
	"res://scenes/levels/level_5.tscn",
	"res://scenes/levels/level_6.tscn",
	"res://scenes/levels/level_7.tscn",
	"res://scenes/levels/level_8.tscn",
	# Past the last level: level 8's portal opens into the white void of the ending.
	"res://scenes/levels/void.tscn",
]
## Seconds for each half of a transition (cover, then reveal). 0 swaps at once.
@export var fade_seconds: float = 0.6
@export var fade_color: Color = Color.BLACK
## The opening ends in a white flash, so the way out of it starts from white...
@export var opening_exit_color: Color = Color.WHITE
## ...burns to this red and unveils the intro (the upper echelon's red sky) from it.
@export var intro_reveal_color: Color = Color(0.62, 0.02, 0.13)
## How much longer than [member fade_seconds] each half of the opening's exit takes.
@export var opening_exit_stretch: float = 2.5
## Riding out of this level into the next stops time for the [HospitalInterlude], the first
## time in a game. 0 or less: never.
@export var hospital_after_level: int = 2
## Open the first menu on the level select (the test hub, after its ending's credits).
@export var start_on_level_select: bool = false
## Before the first menu, prepare every level's shaders once per PC ([ShaderWarmup]). Off: the
## user (2026-11-29) wants no "Preparing graphics" screen. The builds bake their shaders
## (export presets' shader_baker) and the look's noise compiles fast, so what is left is the
## driver's own one-time step the first time a level is seen on a PC (1-2.5 s at most on the
## heaviest levels, measured cold on a GTX 1080), cached for good after that.
@export var warm_shaders: bool = false
## Build the whole run up front (user 2026-11-29: "ZERO LAG SPIKES ... preload the brunt of
## the game in the opening cutscene"): a new game builds every level asleep while the opening
## plays and the opening's closing red holds until it is done; Continue and the level select
## build them under the cover before the level is shown ("Loading"). They stay built for the
## whole run ([member LevelRide.keep_all]), so nothing is loaded or built while the player
## rides. The music and the hospital are loaded and held too. Off headless (the tests build
## the flow; [member force_run_build] turns it on there) and in the browser (its memory and
## GPU can't hold every level: it keeps building the levels next to the player).
@export var build_run_up_front: bool = true

## Progress store. Defaults to the [code]GameState[/code] autoload; tests inject their own.
var game_state: GAME_STATE = null
## Sound output. Defaults to the [code]AudioDirector[/code] autoload; tests inject their own.
var audio_director: AUDIO_DIRECTOR = null
## The screen on show.
var current_screen: Node = null
## Id of [member current_screen], one of the [code]SCREEN_*[/code] constants.
var current_screen_id: StringName = &""

var _switching: bool = false
## The next menu opens on the level select (the credits have just rolled).
var _select_on_menu: bool = false
## The next intro put on show is the level select's free roam ([member IntroLevel.free_roam]).
var _free_roam_next: bool = false
## Scene path of the screen on show.
var current_path: String = ""
var _ride: LevelRide = null
## The hospital has been shown in this game ([member hospital_after_level]).
var hospital_told: bool = false
## The [HospitalInterlude] playing now, or null.
var hospital: HospitalInterlude = null
## Builds the run up front even headless (tests).
var force_run_build: bool = false
## Music and other scenes loaded for the run, held so they stay loaded ([method _hold_run_media]).
var _held: Array[Resource] = []
var _loading_bar: LoadingBar = null
## The hospital built ahead for the run, drawn once in a hidden view of its own, for the
## [HospitalInterlude] to take; null when none is due.
var _hospital_art: Node3D = null

@onready var _screens: Node = $Screens
@onready var _fade: ScreenFade = $Fade
@onready var _pause_menu: PauseMenu = $PauseMenu


func _ready() -> void:
	set_meta("verify_unit", "GameFlow")
	if game_state == null:
		game_state = GameState
	if audio_director == null:
		audio_director = AudioDirector
	_pause_menu.quit_to_menu_requested.connect(_on_pause_menu_quit_to_menu_requested)
	_ride = LevelRide.new()
	_ride.name = "LevelRide"
	add_child(_ride)
	_select_on_menu = start_on_level_select
	if warm_shaders and ShaderWarmup.needed():
		_warm_then_menu()
	else:
		_swap_to(SCREEN_MENU, menu_scene_path)


## First launch on this PC (or a new build, GPU or driver): every level's art is drawn once
## off-screen before the menu, so no level stalls on its shaders later ([ShaderWarmup]).
func _warm_then_menu() -> void:
	_pause_menu.enabled = false
	var warmup := ShaderWarmup.new()
	warmup.name = "ShaderWarmup"
	var paths := PackedStringArray([intro_scene_path])
	paths.append_array(level_scene_paths)
	warmup.art_paths = paths
	add_child(warmup)
	await warmup.run()
	warmup.queue_free()
	_swap_to(SCREEN_MENU, menu_scene_path)


## Back to level 1 and on to the opening.
func start_new_game() -> void:
	hospital_told = false
	game_state.reset_progress()
	await _transition(SCREEN_OPENING, opening_scene_path, fade_color)
	# The opening is a still, 2D screen: the run's levels are built behind it.
	var opening := current_screen as OpeningScene
	if opening == null or not opening.held:
		return
	# The opening waits in its darkness (heart monitor, the doctor) while the run is built
	# behind a loading bar; then the light comes and nothing builds while it plays.
	_begin_run_build(intro_scene_path)
	await _finish_run_build(true)
	if is_instance_valid(opening) and opening == current_screen:
		opening.release()


## Loads the save and goes straight to the saved level.
func continue_game() -> void:
	game_state.load_game()
	_transition(SCREEN_LEVEL, _level_scene_path(game_state.current_level, true), fade_color)


## Plays [param level] picked on the level select (0 the intro, as a free roam). Once the
## game is beaten progress is left as it is: every exit is open and every gift given. Before,
## the run starts afresh on that level ([method GameState.start_at_level]), with the gifts
## of the levels before it and the level's own story still to come.
func play_level(level: int) -> void:
	if level > 0 and not game_state.game_beaten:
		game_state.start_at_level(level)
	if level <= 0:
		_free_roam_next = true
		_transition(SCREEN_INTRO, intro_scene_path, fade_color)
	else:
		_transition(SCREEN_LEVEL, _level_scene_path(level), fade_color)


## Returns to the main menu.
func show_menu() -> void:
	_transition(SCREEN_MENU, menu_scene_path, fade_color)


## Path of the scene for [param level]; empty past the last one unless [param clamp_to_last].
func _level_scene_path(level: int, clamp_to_last: bool = false) -> String:
	if level_scene_paths.is_empty():
		return ""
	var index := level - GAME_STATE.FIRST_LEVEL
	if clamp_to_last:
		index = clampi(index, 0, level_scene_paths.size() - 1)
	if index < 0 or index >= level_scene_paths.size():
		return ""
	return level_scene_paths[index]


func _transition(screen_id: StringName, path: String, color: Color) -> void:
	if _switching:
		return
	if path.is_empty():
		screen_id = SCREEN_MENU
		path = menu_scene_path
	_switching = true
	_pause_menu.enabled = false
	# The scene loads on a thread while the screen fades out, not in one blocking frame after.
	# With no fade there is nothing to hide it behind: it loads at the swap, as before.
	var threaded := fade_seconds > 0.0 and _request_load(path)
	await _fade.cover(color, fade_seconds)
	if threaded:
		await _wait_loaded(path)
	if screen_id == SCREEN_LEVEL or screen_id == SCREEN_INTRO:
		# Continue, the level select: every other level of the run is built under the cover.
		_begin_run_build(path)
		await _finish_run_build()
	await _swap_and_reveal(screen_id, path, fade_seconds)


## From the opening's white to red, then the red unveils [param path].
func _transition_through_red(screen_id: StringName, path: String) -> void:
	if _switching:
		return
	_switching = true
	_pause_menu.enabled = false
	var seconds := fade_seconds * opening_exit_stretch
	var threaded := seconds > 0.0 and _request_load(path)
	await _fade.cover_through(opening_exit_color, intro_reveal_color, seconds)
	if threaded:
		await _wait_loaded(path)
	# Anything left of the run (a level's own exits found late) is finished under the red.
	await _finish_run_build()
	await _swap_and_reveal(screen_id, path, seconds)


## True when this flow builds the whole run up front ([member build_run_up_front]).
func builds_run_up_front() -> bool:
	if not build_run_up_front or OS.has_feature("web"):
		return false
	return force_run_build or DisplayServer.get_name() != "headless"


## Every scene a run can show after the opening, in the order they are met.
func run_paths() -> PackedStringArray:
	var paths := PackedStringArray([intro_scene_path])
	paths.append_array(level_scene_paths)
	return paths


## Starts building every level of the run asleep, one after another, except [param showing]
## (the screen about to be put on show, which is loaded on its own). Nothing when the run is
## not built up front.
func _begin_run_build(showing: String) -> void:
	if not builds_run_up_front():
		return
	_ride.keep_all = true
	var paths := run_paths()
	var index := paths.find(showing)
	if index > 0:
		# The levels from the one shown on first, then the ones before it.
		var ordered := paths.slice(index + 1)
		ordered.append_array(paths.slice(0, index))
		paths = ordered
	elif index == 0:
		paths = paths.slice(1)
	_ride.queue_all(paths, _wire_run_level)
	_hold_run_media()


## Wires a level built for the run and queues the scenes its own exits lead to (level 8's
## gold portal).
func _wire_run_level(level: LevelController) -> void:
	_wire(level)
	_ride.queue_all(level.other_exit_scenes(), _wire_run_level)


## While the screen is covered (or dark): builds what is left of the run as fast as it can,
## showing the loading bar when that takes a moment ([param bar_at_once]: from the start).
## Returns at once when the run is not built up front.
func _finish_run_build(bar_at_once: bool = false) -> void:
	if not _ride.keep_all or _ride.is_idle():
		return
	_ride.rush = true
	var total := _ride.kept_count() + _ride.pending_count()
	var waited := 0.0
	while not _ride.is_idle():
		if bar_at_once or waited >= LOADING_SHOWS_AFTER:
			total = maxi(total, _ride.kept_count() + _ride.pending_count())
			_show_loading(_ride.kept_count(), total)
		await get_tree().process_frame
		waited += get_process_delta_time()
	_ride.rush = false
	_prepare_hospital()
	# The last levels' first hidden draws and their mirrors' first pictures take a few heavy
	# frames after the build: they pass here, before anything moves on screen.
	await _settle_under_cover()
	_hide_loading()


## Builds the hospital ahead (under the cover) when this run will show it, and draws it once
## out of sight so its shaders are ready: the interlude only moves it into the level.
func _prepare_hospital() -> void:
	if _hospital_art != null or hospital_after_level <= 0 or game_state.game_beaten \
			or game_state.has_seen_scene(GAME_STATE.SCENE_HOSPITAL) \
			or game_state.current_level > hospital_after_level + 1:
		return
	var made := HospitalInterlude.build_art()
	if made == null:
		return
	var view := SubViewport.new()
	view.name = "HospitalAhead"
	view.own_world_3d = true
	view.size = Vector2i(get_viewport().get_visible_rect().size)
	view.audio_listener_enable_3d = false
	view.gui_disable_input = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	view.add_child(made)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.current = true
	_hospital_art = made


func _drop_hospital() -> void:
	if _hospital_art != null and is_instance_valid(_hospital_art):
		var view := _hospital_art.get_parent()
		if view != null and view.name == &"HospitalAhead":
			view.queue_free()
		else:
			_hospital_art.queue_free()
	_hospital_art = null


## Loads the music and the hospital on threads, one after another, and keeps them loaded
## (their first use loaded them on the main thread: a hitch when a track started mid-ride).
func _hold_run_media() -> void:
	if not _held.is_empty():
		return
	var paths := PackedStringArray(MusicTracks.PATHS.values())
	paths.append(HospitalInterlude.HOSPITAL_ART_PATH)
	_held.append(null)   # a run is holding (or loading) them
	for path: String in paths:
		if not ResourceLoader.exists(path):
			continue
		ResourceLoader.load_threaded_request(path)
		while ResourceLoader.load_threaded_get_status(path) \
				== ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		var loaded := ResourceLoader.load_threaded_get(path)
		if loaded != null:
			_held.append(loaded)


func _show_loading(done: int, total: int) -> void:
	if _loading_bar == null:
		_loading_bar = LoadingBar.new()
		_loading_bar.name = "Loading"
		_fade.add_child(_loading_bar)
	_loading_bar.show_progress(done, total)


func _hide_loading() -> void:
	if _loading_bar != null:
		_loading_bar.finish()
		_loading_bar = null


## Starts loading [param path] on a thread ([method _load_scene] picks the result up); true
## when a threaded load is under way or done for it.
static func _request_load(path: String) -> bool:
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_request(path) == OK
	return true


## Waits, frame by frame, until the threaded load of [param path] is no longer under way.
func _wait_loaded(path: String) -> void:
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame


func _swap_and_reveal(screen_id: StringName, path: String, seconds: float) -> void:
	_swap_to(screen_id, path)
	# The new screen's first frames (its first draw: the GPU preparing its shaders) happen
	# under the shade, not in the reveal.
	if seconds > 0.0:
		for i in COVERED_FRAMES:
			await get_tree().process_frame
		if builds_run_up_front() and current_screen is LevelController:
			await _settle_under_cover()
	await _fade.reveal(seconds)
	_switching = false


## Waits (the cover up, or the opening dark) until frames come smoothly
## ([constant SETTLED_FRAME_MS] for [constant SETTLED_FRAMES] in a row) or
## [constant SETTLE_MAX_SECONDS] pass: a level loaded
## from scratch still had 95-135 ms frames in its first second on show (its mirrors' first
## pictures, its portal views), seen right as the cover lifted.
func _settle_under_cover() -> void:
	var smooth := 0
	var waited := 0.0
	var last := Time.get_ticks_usec()
	while smooth < SETTLED_FRAMES and waited < SETTLE_MAX_SECONDS:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		waited += ms / 1000.0
		smooth = smooth + 1 if ms <= SETTLED_FRAME_MS else 0


func _swap_to(screen_id: StringName, path: String, handoff: Dictionary = {}) -> void:
	var scene := _load_scene(path)
	if scene == null:
		push_error("GameFlow: cannot load screen '%s'" % path)
		return
	_carry_points_out(current_screen as LevelController)
	_retire(current_screen)
	audio_director.stop_all()
	if _ride.has_level(path):
		# Built for the run already: shown as a ride through a portal shows it.
		var kept := _ride.take(path)
		kept.add_to_group(SCREEN_GROUP)
		current_screen = kept
		current_screen_id = screen_id
		current_path = path
		_ride.show_level(kept)
		kept.activate(handoff, false)
		_carry_points_in(kept)
		_pause_menu.enabled = true
		_tell_audio()
		screen_changed.emit(screen_id)
		return
	var screen := scene.instantiate()
	if screen is IntroLevel and _free_roam_next:
		(screen as IntroLevel).free_roam = true
	_free_roam_next = false
	_wire(screen)
	if screen is LevelController:
		(screen as LevelController).arrival_handoff = handoff
	else:
		# The menu or the opening: the run is over, its levels go.
		_ride.end_run()
		_held.clear()
		_drop_hospital()
	screen.add_to_group(SCREEN_GROUP)
	current_screen = screen
	current_screen_id = screen_id
	current_path = path
	if screen is LevelController:
		_ride.host(screen as LevelController)
		_carry_points_in(screen as LevelController)
	else:
		_screens.add_child(screen)
	_pause_menu.enabled = screen_id != SCREEN_MENU
	_tell_audio()
	screen_changed.emit(screen_id)
	if screen is LevelController:
		_stage_previous.call_deferred()


## Rides from the level on show into the level from [param path] through a portal: forwards
## out of its way in, or with [param back] out of its exit. The level left is kept asleep to
## ride back into; the one entered comes from the [LevelRide] when it was built ahead.
func _ride_into(path: String, handoff: Dictionary, back: bool) -> void:
	if _switching:
		return
	var old := current_screen as LevelController
	var old_path := current_path
	var level := _ride.take(path)
	_carry_points_out(old)
	if old != null:
		old.remove_from_group(SCREEN_GROUP)
		_ride.keep(old, old_path)
	audio_director.stop_all()
	current_screen_id = SCREEN_INTRO if path == intro_scene_path else SCREEN_LEVEL
	current_path = path
	if level == null:
		var scene := _load_scene(path)
		level = scene.instantiate() as LevelController if scene != null else null
		if level == null:
			push_error("GameFlow: cannot load level '%s'" % path)
			return
		_wire(level)
		level.arrival_handoff = handoff
		level.arrival_via_exit = back
		current_screen = level
		level.add_to_group(SCREEN_GROUP)
		_ride.host(level)
	else:
		current_screen = level
		level.add_to_group(SCREEN_GROUP)
		_ride.show_level(level)
		level.activate(handoff, back)
	_carry_points_in(level)
	# The level ridden into may have started building the one after it already (its exit is
	# open: activate/host re-announce that), so that build stays too.
	var kept := PackedStringArray([old_path])
	kept.append_array(_exit_paths(level))
	_ride.keep_only(kept)
	_pause_menu.enabled = true
	_tell_audio()
	screen_changed.emit(current_screen_id)
	_stage_previous.call_deferred()


## Starts building the level before the one on show, so riding back costs no loading.
func _stage_previous() -> void:
	var level := current_screen as LevelController
	if level == null:
		return
	var previous := _previous_path(level)
	if not previous.is_empty() and not _ride.has_level(previous):
		_ride.prepare(previous, _wire_kept)
	# The level after it too: building it when the exit opened put a hitch (the art's first
	# draw, the level entering its view) right at the unlock, mid-ride.
	for next: String in _exit_paths(level):
		if not _ride.has_level(next):
			_ride.prepare(next, _wire_kept)


## Path of the level after [param level] (level 1 after the intro); empty past the last.
## An exit of its own ([member LevelController.exit_scenes], level 8's gold portal) leads to
## its own scene once ridden through.
func _next_path(level: LevelController) -> String:
	var own := level.next_scene_path()
	if not own.is_empty():
		return own
	return _level_scene_path(level.level_number + 1)


## Every scene [param level]'s exits can lead to: the next level and its own exits' scenes.
func _exit_paths(level: LevelController) -> PackedStringArray:
	var paths := PackedStringArray()
	var next := _level_scene_path(level.level_number + 1)
	if not next.is_empty():
		paths.append(next)
	paths.append_array(level.other_exit_scenes())
	return paths


## Path of the level before [param level] (the intro before level 1); empty before the intro.
func _previous_path(level: LevelController) -> String:
	if level.level_number <= 0:
		return ""
	if level.level_number == GAME_STATE.FIRST_LEVEL:
		return intro_scene_path
	return _level_scene_path(level.level_number - 1)


## Lets the audio director follow the screen (music per screen), once it can.
func _tell_audio() -> void:
	if audio_director.has_method(&"on_screen"):
		audio_director.call(&"on_screen", current_screen_id)


func _wire_kept(level: LevelController) -> void:
	_wire(level)


## Takes [param screen] off show at once and frees it at the end of the frame. Not removed
## from the tree right away: a swap can be triggered from inside a physics callback.
func _retire(screen: Node) -> void:
	if screen == null:
		return
	if screen is LevelController:
		screen.remove_from_group(SCREEN_GROUP)
		_ride.discard(screen as LevelController)
		return
	screen.remove_from_group(SCREEN_GROUP)
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	if screen is CanvasItem:
		(screen as CanvasItem).visible = false
	elif screen is Node3D:
		(screen as Node3D).visible = false
	screen.queue_free()


func _wire(screen: Node) -> void:
	if screen is MainMenu:
		var menu := screen as MainMenu
		menu.has_save = FileAccess.file_exists(game_state.save_path)
		menu.game_beaten = game_state.game_beaten
		# Only trials the player has reached are open: none but the prologue on a fresh save.
		if game_state.game_beaten or game_state.unlock_all:
			menu.reached_level = LevelNames.NAMES.size() - 1
		elif menu.has_save:
			menu.reached_level = game_state.current_level
		else:
			menu.reached_level = 0
		if game_state.game_beaten:
			menu.carried_points = game_state.carried_points
		menu.new_game_requested.connect(start_new_game)
		menu.load_game_requested.connect(continue_game)
		menu.level_chosen.connect(play_level)
		menu.quit_requested.connect(_on_menu_quit_requested)
		if _select_on_menu:
			_select_on_menu = false
			menu.ready.connect(menu.show_level_select, CONNECT_ONE_SHOT)
		MouseCursor.release()
	elif screen is OpeningScene:
		(screen as OpeningScene).finished.connect(_on_opening_finished)
		(screen as OpeningScene).held = builds_run_up_front()
	elif screen is LevelController:
		var level := screen as LevelController
		level.game_state = game_state
		if game_state.game_beaten and not level is EndingLevel:
			# The story has been told: levels picked again start without their opening lines.
			level.dialogue_id = &""
		level.level_completed.connect(_on_level_completed.bind(level))
		level.level_left_back.connect(_on_level_left_back.bind(level))
		level.exit_opened.connect(_on_level_exit_opened.bind(level))


func _on_menu_quit_requested() -> void:
	get_tree().quit()


func _on_pause_menu_quit_to_menu_requested() -> void:
	show_menu()


func _on_opening_finished() -> void:
	_transition_through_red.call_deferred(SCREEN_INTRO, intro_scene_path)


## [param path] loaded, from the background load when one was started.
static func _load_scene(path: String) -> PackedScene:
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(path) as PackedScene
	return load(path) as PackedScene


func _on_level_exit_opened(level: LevelController) -> void:
	if level != current_screen:
		return
	# Build the level the exit leads to now, so riding through needs no loading.
	for path: String in _exit_paths(level):
		_ride.prepare(path, _wire_kept)


func _on_level_completed(finished: LevelController) -> void:
	if finished != current_screen:
		return
	var path := _next_path(finished)
	var handoff: Dictionary = finished.exit_handoff
	if path.is_empty() and game_state.game_beaten:
		# The credits have rolled: the menu opens on the level select.
		_select_on_menu = true
	if path.is_empty() or handoff.is_empty():
		_transition.call_deferred(SCREEN_LEVEL, path, fade_color)
	else:
		_ride_into.call_deferred(path, handoff, false)
		if _hospital_due(finished):
			_play_hospital.call_deferred()


## True when riding out of [param finished] should stop in the hospital.
func _hospital_due(finished: LevelController) -> bool:
	return hospital_after_level > 0 and finished.level_number == hospital_after_level \
		and not hospital_told and not game_state.game_beaten and hospital == null \
		and not game_state.has_seen_scene(GAME_STATE.SCENE_HOSPITAL)


## Stops time in the level just ridden into and plays the [HospitalInterlude] over it.
func _play_hospital() -> void:
	var level := current_screen as LevelController
	if level == null or level.level_number != hospital_after_level + 1:
		return
	hospital_told = true
	# Once per save: Continue, the level select or a ride back and forth never shows it again.
	game_state.mark_scene_seen(GAME_STATE.SCENE_HOSPITAL)
	game_state.save_game()
	var prepared := _hospital_art if is_instance_valid(_hospital_art) else null
	_hospital_art = null
	hospital = HospitalInterlude.start(self, level, _pause_menu, audio_director, prepared)
	if prepared != null:
		var view := prepared.get_parent()
		hospital.finished.connect(func() -> void:
			if is_instance_valid(view) and view.name == &"HospitalAhead":
				view.queue_free(), CONNECT_ONE_SHOT)
	hospital.finished.connect(_on_hospital_finished)


func _on_hospital_finished() -> void:
	hospital = null


func _on_level_left_back(left: LevelController) -> void:
	if left != current_screen:
		return
	var path := _previous_path(left)
	if path.is_empty() or left.back_handoff.is_empty():
		return
	_ride_into.call_deferred(path, left.back_handoff, true)


## After the game is beaten, the points the player has go with them into [param level].
func _carry_points_in(level: LevelController) -> void:
	if not game_state.game_beaten or level == null or not level.scoring:
		return
	var keeper := level.score_keeper
	if keeper == null or level.goal == null:
		return
	keeper.combo.total_score = game_state.carried_points
	level.goal.threshold = game_state.point_goal(level.level_number)
	level.goal.points = game_state.carried_points
	keeper.score_changed.emit(keeper.score)


## After the game is beaten, keeps (and saves) the points the player leaves [param level] with.
func _carry_points_out(level: LevelController) -> void:
	if not game_state.game_beaten or level == null or not level.scoring:
		return
	if level.score_keeper == null:
		return
	game_state.carried_points = level.score_keeper.score
	game_state.save_game()
