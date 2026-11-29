class_name TestHub
extends Node
## Developer test hub: pick any playable scene and go there with every ability unlocked.
##
## Not part of the shipped flow. Open [code]scenes/dev/test_hub.tscn[/code] directly, or press
## F1 ([code]toggle_test_hub[/code]) anywhere in a debug build (see [code]DevHotkeys[/code]).
## The hub runs on a GameState of its own with [member GameState.unlock_all] on and its own
## save and paint files, so the player's real save and look are never touched.
## [br]It shows one screen at a time under [code]Screens[/code], swapped behind a fade, and
## wires each the way the game flow would: levels get the hub's GameState, finishing one goes
## on to the next listed level through its portal without a fade, as in the game (or back
## to the hub), the opening leads into the intro, and the
## main menu entry runs the whole game flow ([code]scenes/game.tscn[/code]) on the hub's
## GameState. The hub's pause menu (Esc) offers Quit, which returns to the hub list; inside
## the full game flow its own pause menu applies and F1 comes back here.
## [br]Scenes are listed in [constant ENTRIES], one line each; entries whose scene file is
## missing are left out.
## [br]Dev arg (after [code]--[/code]): [code]--go=<scene path or entry title>[/code] opens
## that entry at once, e.g. [code]--go=intro[/code] or [code]--go="Intro: paint step"[/code].

const GAME_STATE := preload("res://autoload/game_state.gd")
const MENU_SCENE_PATH := "res://scenes/dev/test_hub_menu.tscn"
const GAME_FLOW_PATH := "res://scenes/game.tscn"
## The game flow opening on its level select ([member GameFlow.start_on_level_select]).
const LEVEL_SELECT_PATH := "res://scenes/dev/level_select_hub.tscn"
## Entry key: the hub's progress counts the game as beaten while the scene plays.
const KEY_BEATEN := "beaten"
const INTRO_PATH := "res://scenes/levels/intro.tscn"
const OPENING_PATH := "res://scenes/levels/opening.tscn"
## Screen ids the music follows (as [GameFlow]'s).
const SCREEN_LEVEL := &"level"
const SCREEN_INTRO := &"intro"
const SCREEN_OPENING := &"opening"
const SAVE_PATH := "user://test_hub_save.cfg"
const APPEARANCE_PATH := "user://test_hub_appearance.tres"
## Keys of an entry in [constant ENTRIES].
const KEY_TITLE := "title"
const KEY_PATH := "path"
const KEY_NOTE := "note"
## GameState level set while the scene plays; 0 leaves it as it is.
const KEY_LEVEL := "level"
## True for the numbered level scenes: finishing level N goes on to level N + 1's entry.
const KEY_RUN := "run"
## User arg that opens an entry at start (see the class docs).
const GO_ARG := "--go="
## Every scene on offer, in list order.
## Riding out of this level stops in the [HospitalInterlude] (as
## [member GameFlow.hospital_after_level]).
const HOSPITAL_AFTER_LEVEL := 2
const ENTRIES: Array[Dictionary] = [
	{"title": "Main menu", "path": GAME_FLOW_PATH, "level": 1,
		"note": "the full game flow from the title screen"},
	{"title": "Level select", "path": LEVEL_SELECT_PATH, "level": 9, "beaten": true,
		"note": "the game beaten: its level select, points carried between levels"},
	{"title": "Opening", "path": "res://scenes/levels/opening.tscn", "level": 1,
		"note": "the story opening, then the intro"},
	{"title": "Intro", "path": INTRO_PATH, "level": 1,
		"note": "dialogue, painting, the title cross"},
	{"title": "Intro: paint step", "path": "res://scenes/dev/intro_paint.tscn", "level": 1,
		"note": "straight to painting the skater"},
	{"title": "Level 1", "path": "res://scenes/levels/level_1.tscn", "level": 1, "run": true,
		"note": "tutorial"},
	{"title": "Combo lab", "path": "res://scenes/dev/combo_lab.tscn", "level": 1,
		"note": "level 1, no tutorial: live combo / meter / zone readout, keys 1-5"},
	{"title": "Level 2", "path": "res://scenes/levels/level_2.tscn", "level": 2, "run": true,
		"note": "the god lights"},
	{"title": "Level 3", "path": "res://scenes/levels/level_3.tscn", "level": 3, "run": true,
		"note": "the torii gate"},
	{"title": "Level 4", "path": "res://scenes/levels/level_4.tscn", "level": 4, "run": true,
		"note": "rocket boots"},
	{"title": "Level 5", "path": "res://scenes/levels/level_5.tscn", "level": 5, "run": true,
		"note": "balloons"},
	{"title": "Level 6", "path": "res://scenes/levels/level_6.tscn", "level": 6, "run": true,
		"note": "the rock spire"},
	{"title": "Level 7", "path": "res://scenes/levels/level_7.tscn", "level": 7, "run": true,
		"note": "portals to place"},
	{"title": "Level 8", "path": "res://scenes/levels/level_8.tscn", "level": 8, "run": true,
		"note": "portals to place"},
	{"title": "Void", "path": "res://scenes/levels/void.tscn", "level": 9, "run": true,
		"note": "the ending: white void, hospital, credits, then the level select"},
	{"title": "Gold ending", "path": "res://scenes/levels/void_gold.tscn", "level": 9,
		"note": "level 8's gold portal: the black void, ascension, credits"},
	{"title": "Skate test", "path": "res://scenes/main.tscn", "level": 0,
		"note": "rails, kicker, towers, spectator camera (Tab)"},
]

## Seconds for each half of a swap (cover, then reveal). 0 swaps at once.
@export var fade_seconds: float = 0.3
@export var fade_color: Color = Color.BLACK

## The hub's own progress store: everything unlocked, its own save files.
var game_state: GAME_STATE = null
## The screen on show (the hub list or a chosen scene).
var current_screen: Node = null

var _switching: bool = false
## Scene path of the screen on show.
var current_path: String = ""
var _ride: LevelRide = null
## The next game flow opened starts on its level select (the ending has just finished).
var _flow_on_level_select: bool = false

@onready var _screens: Node = $Screens
@onready var _fade: ScreenFade = $Fade
@onready var _pause_menu: PauseMenu = $PauseMenu


func _ready() -> void:
	set_meta("verify_unit", "TestHub")
	game_state = GAME_STATE.new()
	game_state.name = "HubGameState"
	game_state.save_path = SAVE_PATH
	game_state.appearance_path = APPEARANCE_PATH
	game_state.unlock_all = true
	add_child(game_state)
	_pause_menu.quit_to_menu_requested.connect(_on_pause_menu_quit_to_menu_requested)
	_ride = LevelRide.new()
	_ride.name = "LevelRide"
	add_child(_ride)
	_swap_to(MENU_SCENE_PATH)
	var go := _go_arg_path()
	if not go.is_empty():
		open_entry.call_deferred(go)


## Scene paths on offer, in list order (entries whose scene is missing are left out).
func entry_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	for entry: Dictionary in _available_entries():
		paths.append(entry[KEY_PATH])
	return paths


## Goes to the listed scene at [param path] with its entry's level set.
func open_entry(path: String) -> void:
	var entry := _entry_for(path)
	if entry.is_empty():
		push_warning("TestHub: %s is not listed" % path)
		return
	var level: int = entry[KEY_LEVEL]
	if level > 0:
		game_state.current_level = level
	if entry.get(KEY_BEATEN, false):
		game_state.game_beaten = true
	# Each pick from the list chooses level 8's ending afresh, so both can be tried; within
	# the ride it stays chosen, as in the game (CrossroadsLevel).
	game_state.seen_scenes.erase(GAME_STATE.SCENE_ENDING_BLACK)
	game_state.seen_scenes.erase(GAME_STATE.SCENE_ENDING_GOLD)
	_transition(path)


## Back to the hub list.
func show_hub() -> void:
	if _pause_menu.is_open:
		_pause_menu.resume()
	_transition(MENU_SCENE_PATH)


## The entry path named by a [constant GO_ARG] user arg (a path, or a title matched
## without case), or empty.
static func _go_arg_path() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with(GO_ARG):
			continue
		var wanted := arg.trim_prefix(GO_ARG)
		for entry: Dictionary in _available_entries():
			var title: String = entry[KEY_TITLE]
			if entry[KEY_PATH] == wanted or title.to_lower() == wanted.to_lower():
				return entry[KEY_PATH]
		push_warning("TestHub: no entry '%s'" % wanted)
	return ""


static func _available_entries() -> Array[Dictionary]:
	var available: Array[Dictionary] = []
	for entry: Dictionary in ENTRIES:
		if ResourceLoader.exists(entry[KEY_PATH]):
			available.append(entry)
	return available


static func _entry_for(path: String) -> Dictionary:
	for entry: Dictionary in _available_entries():
		if entry[KEY_PATH] == path:
			return entry
	return {}


## The numbered level entry for [param level], or empty past the last one.
static func _level_entry(level: int) -> Dictionary:
	for entry: Dictionary in _available_entries():
		if entry.get(KEY_RUN, false) and entry[KEY_LEVEL] == level:
			return entry
	return {}


func _transition(path: String) -> void:
	if _switching:
		return
	_switching = true
	_pause_menu.enabled = false
	await _fade.cover(fade_color, fade_seconds)
	_swap_to(path)
	await _fade.reveal(fade_seconds)
	_switching = false


func _swap_to(path: String, handoff: Dictionary = {}) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("TestHub: cannot load '%s'" % path)
		return
	_retire(current_screen)
	AudioDirector.stop_all()
	var screen := scene.instantiate()
	_wire(screen)
	if screen is LevelController:
		(screen as LevelController).arrival_handoff = handoff
	else:
		_ride.keep_only([])
	current_screen = screen
	current_path = path
	if screen is LevelController:
		_ride.host(screen as LevelController)
	else:
		_screens.add_child(screen)
	if screen is LevelController:
		_stage_previous.call_deferred()
	# The hub list needs no pause; the full game flow brings its own pause menu.
	_pause_menu.enabled = not (screen is TestHubMenu or screen is GameFlow)
	if not screen is GameFlow:
		_tell_audio(path)


## Lets the music follow the screen at [param path] as the game flow would: the intro loop on
## the intro, silence on the opening, shuffle on the levels and on the hub list (music while
## testing). The full game flow tells the music itself.
func _tell_audio(path: String) -> void:
	if not AudioDirector.has_method(&"on_screen"):
		return
	var screen_id := SCREEN_LEVEL
	if path == INTRO_PATH:
		screen_id = SCREEN_INTRO
	elif path == OPENING_PATH:
		screen_id = SCREEN_OPENING
	AudioDirector.call(&"on_screen", screen_id)


func _retire(screen: Node) -> void:
	if screen == null:
		return
	if screen is LevelController:
		_ride.discard(screen as LevelController)
		return
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	if screen is CanvasItem:
		(screen as CanvasItem).visible = false
	elif screen is Node3D:
		(screen as Node3D).visible = false
	screen.queue_free()


func _wire(screen: Node) -> void:
	if screen is TestHubMenu:
		var menu := screen as TestHubMenu
		menu.entries = _available_entries()
		menu.entry_picked.connect(open_entry)
		MouseCursor.release()
	elif screen is GameFlow:
		(screen as GameFlow).game_state = game_state
		if _flow_on_level_select:
			(screen as GameFlow).start_on_level_select = true
		_flow_on_level_select = false
	elif screen is OpeningScene:
		(screen as OpeningScene).finished.connect(_on_opening_finished)
	elif screen is LevelController:
		var level := screen as LevelController
		level.game_state = game_state
		level.level_completed.connect(_on_level_completed.bind(level))
		level.level_left_back.connect(_on_level_left_back.bind(level))
		level.exit_opened.connect(_on_level_exit_opened.bind(level))


func _on_pause_menu_quit_to_menu_requested() -> void:
	show_hub()


func _on_opening_finished() -> void:
	open_entry.call_deferred(INTRO_PATH)


func _on_level_completed(finished: LevelController) -> void:
	if finished != current_screen:
		return
	var next := _next_path(finished)
	if finished is EndingLevel:
		# The credits have rolled: on into the game itself, open on its level select.
		_flow_on_level_select = true
		_transition.call_deferred(GAME_FLOW_PATH)
	elif next.is_empty():
		show_hub.call_deferred()
	elif finished.exit_handoff.is_empty():
		open_entry.call_deferred(next)
	else:
		# Through the portal like the game: no fade, the ride carries on.
		_ride_into.call_deferred(next, finished.exit_handoff, false)
		if finished.level_number == HOSPITAL_AFTER_LEVEL \
				and not game_state.has_seen_scene(GAME_STATE.SCENE_HOSPITAL):
			# As in the game: the ride stops dead in the hospital, once (the hub's progress
			# is not loaded at start, so restarting the hub shows it again).
			_play_hospital.call_deferred()


## Plays the [HospitalInterlude] over the level just ridden into.
func _play_hospital() -> void:
	var level := current_screen as LevelController
	if level != null and level.level_number == HOSPITAL_AFTER_LEVEL + 1:
		game_state.mark_scene_seen(GAME_STATE.SCENE_HOSPITAL)
		HospitalInterlude.start(self, level, _pause_menu, AudioDirector)


func _on_level_left_back(left: LevelController) -> void:
	if left != current_screen:
		return
	var previous := _previous_path(left)
	if not previous.is_empty() and not left.back_handoff.is_empty():
		_ride_into.call_deferred(previous, left.back_handoff, true)


func _on_level_exit_opened(level: LevelController) -> void:
	if level == current_screen:
		for path: String in _exit_paths(level):
			_ride.prepare(path, _wire)


## Path of the level after [param level] (level 1 after the intro); empty past the last.
## An exit of its own ([member LevelController.exit_scenes], level 8's gold portal) leads to
## its own scene once ridden through.
func _next_path(level: LevelController) -> String:
	var own := level.next_scene_path()
	if not own.is_empty():
		return own
	var entry := _level_entry(level.level_number + 1)
	return entry[KEY_PATH] if not entry.is_empty() else ""


## Every scene [param level]'s exits can lead to: the next level and its own exits' scenes.
func _exit_paths(level: LevelController) -> PackedStringArray:
	var paths := PackedStringArray()
	var entry := _level_entry(level.level_number + 1)
	if not entry.is_empty():
		paths.append(entry[KEY_PATH])
	paths.append_array(level.other_exit_scenes())
	return paths


## Path of the level before [param level] (the intro before level 1); empty before that.
func _previous_path(level: LevelController) -> String:
	if level.level_number <= 0:
		return ""
	if level.level_number == GAME_STATE.FIRST_LEVEL:
		return INTRO_PATH
	var entry := _level_entry(level.level_number - 1)
	return entry[KEY_PATH] if not entry.is_empty() else ""


func _stage_previous() -> void:
	var level := current_screen as LevelController
	if level != null:
		var previous := _previous_path(level)
		if not previous.is_empty() and not _ride.has_level(previous):
			_ride.prepare(previous, _wire)


## Rides into the level from [param path] through a portal (see [GameFlow]): the level
## left is kept asleep; the one entered comes from the [LevelRide] when built ahead.
func _ride_into(path: String, handoff: Dictionary, back: bool) -> void:
	if _switching:
		return
	var old := current_screen as LevelController
	var old_path := current_path
	var level := _ride.take(path)
	if old != null:
		_ride.keep(old, old_path)
	AudioDirector.stop_all()
	current_path = path
	if level == null:
		var scene := load(path) as PackedScene
		level = scene.instantiate() as LevelController if scene != null else null
		if level == null:
			push_error("TestHub: cannot load level '%s'" % path)
			return
		_wire(level)
		level.arrival_handoff = handoff
		level.arrival_via_exit = back
		current_screen = level
		_ride.host(level)
	else:
		current_screen = level
		_ride.show_level(level)
		level.activate(handoff, back)
	# The level ridden into may have started building the one after it already (its exit is
	# open: activate/host re-announce that), so that build stays too.
	var kept := PackedStringArray([old_path])
	kept.append_array(_exit_paths(level))
	_ride.keep_only(kept)
	_pause_menu.enabled = true
	_tell_audio(path)
	_stage_previous.call_deferred()
