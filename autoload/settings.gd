extends Node
## Player preferences: bus volumes, mouse sensitivity and display options, saved to a config
## file.
##
## Volumes are 0 to 1 per bus and reach the AudioServer through a perceptual curve. The Music
## and SFX buses are created at startup if the project's bus layout lacks them, so sliders work
## before any audio is authored. Changes apply at once; [method save_settings] writes them
## (the settings menu calls it when closed). Read [member mouse_sensitivity] for camera look.
##
## Display: the game is 4:3 by default ([constant SIZE_STANDARD], black bars on wider screens)
## or widescreen 16:9 ([constant SIZE_WIDESCREEN]); both keep the same height so UI scale is
## unchanged. The CRT filter flags are read by the [code]ScreenEffects[/code] autoload.
##
## [member photo_folder] is where free cam photos go; empty means
## [method default_photos_directory] ("Shifting Fates" in the system Pictures folder).

## Any preference changed (set, loaded or reset).
signal changed

const DEFAULT_PATH := "user://settings.cfg"
const BUS_MASTER := &"Master"
const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"
const BUSES: Array[StringName] = [BUS_MASTER, BUS_MUSIC, BUS_SFX]

const SECTION_AUDIO := "audio"
const SECTION_CONTROLS := "controls"
const SECTION_DISPLAY := "display"
const SECTION_PHOTOS := "photos"
const KEY_PHOTO_FOLDER := "folder"
const KEY_MUSIC_TRACK := "music_track"
const KEY_MOUSE_SENSITIVITY := "mouse_sensitivity"
const KEY_FULLSCREEN := "fullscreen"
const KEY_WIDESCREEN := "widescreen"
const KEY_CRT_ENABLED := "crt_enabled"
const KEY_CRT_INTENSITY := "crt_intensity"

## Folder made inside the system Pictures folder for photos.
const PHOTO_FOLDER_NAME := "Shifting Fates"
## Used for photos when the system has no Pictures folder.
const PHOTO_FALLBACK_DIR := "user://photos"
const DEFAULT_VOLUME := 1.0
const DEFAULT_MOUSE_SENSITIVITY := 1.0
const MIN_MOUSE_SENSITIVITY := 0.05
const MAX_MOUSE_SENSITIVITY := 5.0
## Content size in 4:3 and in widescreen; the height matches so UI keeps its scale.
const SIZE_STANDARD := Vector2i(960, 720)
const SIZE_WIDESCREEN := Vector2i(1280, 720)
const DEFAULT_CRT_INTENSITY := 1.0
## Decibels at volume 0+; volume 0 mutes the bus instead.
const SILENCE_DB := -40.0
const HEADLESS_DISPLAY := "headless"
## Launch arguments (after [code]--[/code]) that override the saved display options for one
## session, e.g. to render screenshots in each look.
const ARG_WIDESCREEN := "--widescreen"
const ARG_STANDARD := "--standard-aspect"
const ARG_NO_CRT := "--no-crt"

## Where preferences are saved. Set before the node enters the tree to use another file.
@export var settings_path: String = DEFAULT_PATH

## The music track the player picked ([MusicTracks] id); [constant MusicTracks.AUTO] (empty)
## plays the intro loop on the intro and shuffles elsewhere.
var music_track: StringName = MusicTracks.AUTO
## Multiplier for mouse-look speed; 1 is the camera's tuned default.
var mouse_sensitivity: float = DEFAULT_MOUSE_SENSITIVITY
var fullscreen: bool = false
## False = 4:3 (the default), true = 16:9.
var widescreen: bool = false
var crt_enabled: bool = true
## Strength of the CRT filter, 0 to 1.
var crt_intensity: float = DEFAULT_CRT_INTENSITY
## Folder (absolute path) the player picked for photos; empty = the default.
var photo_folder: String = ""
## True when something changed since the last save or load.
var is_dirty: bool = false

var master_volume: float:
	get:
		return get_volume(BUS_MASTER)
var music_volume: float:
	get:
		return get_volume(BUS_MUSIC)
var sfx_volume: float:
	get:
		return get_volume(BUS_SFX)
## The content size the window is set to now: (0, 0) until applied in a tree.
var applied_content_size: Vector2i:
	get:
		return get_window().content_scale_size if is_inside_tree() else Vector2i.ZERO

var _volumes: Dictionary[StringName, float] = {}


func _init() -> void:
	_reset_values()


func _ready() -> void:
	set_meta("verify_unit", "Settings")
	ensure_buses()
	load_settings()
	apply_launch_args(OS.get_cmdline_user_args())


## Converts a 0 to 1 volume to decibels: 0 -> -40 dB, 0.5 -> -30 dB, 1 -> 0 dB.
static func volume_to_db(volume: float) -> float:
	return SILENCE_DB - SILENCE_DB * volume * volume


## Adds the Music and SFX buses, routed to Master, if the bus layout lacks them.
static func ensure_buses() -> void:
	for bus: StringName in BUSES:
		if AudioServer.get_bus_index(bus) != -1:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
		AudioServer.set_bus_send(index, BUS_MASTER)


## The 0 to 1 volume of [param bus]; unknown buses read as full volume.
func get_volume(bus: StringName) -> float:
	return _volumes.get(bus, DEFAULT_VOLUME)


## Sets and applies a bus volume, clamped to 0 to 1. Returns false for a bus not in
## [constant BUSES], which is ignored.
func set_volume(bus: StringName, volume: float) -> bool:
	if not BUSES.has(bus):
		return false
	_volumes[bus] = clampf(volume, 0.0, 1.0)
	_apply_volume(bus)
	_mark_changed()
	return true


## Picks the music track; an unknown id becomes [constant MusicTracks.AUTO]. The
## AudioDirector hears it through [signal changed].
func set_music_track(track: StringName) -> void:
	music_track = track if MusicTracks.is_track(track) else MusicTracks.AUTO
	_mark_changed()


## Sets the camera mouse sensitivity multiplier, clamped to
## [constant MIN_MOUSE_SENSITIVITY]..[constant MAX_MOUSE_SENSITIVITY].
func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = clampf(value, MIN_MOUSE_SENSITIVITY, MAX_MOUSE_SENSITIVITY)
	_mark_changed()


## Switches the window between fullscreen and windowed and applies it at once.
func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	_apply_fullscreen()
	_mark_changed()


## Switches between 4:3 and widescreen and applies it to the window at once. A windowed game
## also resizes the window to the new shape, keeping its height.
func set_widescreen(enabled: bool) -> void:
	var was := widescreen
	widescreen = enabled
	_apply_aspect()
	if was != enabled:
		_fit_window_to_aspect()
	_mark_changed()


## Turns the CRT filter on or off.
func set_crt_enabled(enabled: bool) -> void:
	crt_enabled = enabled
	_mark_changed()


## Sets the CRT filter strength, clamped to 0 to 1.
func set_crt_intensity(value: float) -> void:
	crt_intensity = clampf(value, 0.0, 1.0)
	_mark_changed()


## Sets the photo folder; an empty [param path] goes back to the default.
func set_photo_folder(path: String) -> void:
	photo_folder = path.strip_edges()
	_mark_changed()


## Where photos are saved: [member photo_folder] if set, else the default. Absolute.
func photos_directory() -> String:
	if photo_folder != "":
		return ProjectSettings.globalize_path(photo_folder)
	return default_photos_directory()


## "Shifting Fates" in the system Pictures folder, else [constant PHOTO_FALLBACK_DIR].
static func default_photos_directory() -> String:
	var pictures := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pictures != "":
		return pictures.path_join(PHOTO_FOLDER_NAME)
	return ProjectSettings.globalize_path(PHOTO_FALLBACK_DIR)


## The content size for the current aspect choice.
func content_size() -> Vector2i:
	return SIZE_WIDESCREEN if widescreen else SIZE_STANDARD


## Writes every preference to [member settings_path].
func save_settings() -> void:
	var config := ConfigFile.new()
	for bus: StringName in BUSES:
		config.set_value(SECTION_AUDIO, String(bus), get_volume(bus))
	config.set_value(SECTION_AUDIO, KEY_MUSIC_TRACK, String(music_track))
	config.set_value(SECTION_CONTROLS, KEY_MOUSE_SENSITIVITY, mouse_sensitivity)
	config.set_value(SECTION_DISPLAY, KEY_FULLSCREEN, fullscreen)
	config.set_value(SECTION_DISPLAY, KEY_WIDESCREEN, widescreen)
	config.set_value(SECTION_DISPLAY, KEY_CRT_ENABLED, crt_enabled)
	config.set_value(SECTION_DISPLAY, KEY_CRT_INTENSITY, crt_intensity)
	config.set_value(SECTION_PHOTOS, KEY_PHOTO_FOLDER, photo_folder)
	var result := config.save(settings_path)
	if result != OK:
		push_warning("Couldn't save settings to %s: %s" % [settings_path, error_string(result)])
		return
	mark_clean()


## Reads [member settings_path] and applies it. A missing file keeps the current values;
## a value of the wrong type is skipped.
func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		for bus: StringName in BUSES:
			var saved: Variant = _read(config, SECTION_AUDIO, String(bus))
			if _is_number(saved):
				_volumes[bus] = clampf(float(saved), 0.0, 1.0)
		var saved_track: Variant = _read(config, SECTION_AUDIO, KEY_MUSIC_TRACK)
		if saved_track is String and MusicTracks.is_track(StringName(saved_track)):
			music_track = StringName(saved_track)
		var sensitivity: Variant = _read(config, SECTION_CONTROLS, KEY_MOUSE_SENSITIVITY)
		if _is_number(sensitivity):
			mouse_sensitivity = clampf(
				float(sensitivity), MIN_MOUSE_SENSITIVITY, MAX_MOUSE_SENSITIVITY)
		var saved_fullscreen: Variant = _read(config, SECTION_DISPLAY, KEY_FULLSCREEN)
		if saved_fullscreen is bool:
			fullscreen = saved_fullscreen
		var saved_widescreen: Variant = _read(config, SECTION_DISPLAY, KEY_WIDESCREEN)
		if saved_widescreen is bool:
			widescreen = saved_widescreen
		var saved_crt: Variant = _read(config, SECTION_DISPLAY, KEY_CRT_ENABLED)
		if saved_crt is bool:
			crt_enabled = saved_crt
		var saved_intensity: Variant = _read(config, SECTION_DISPLAY, KEY_CRT_INTENSITY)
		if _is_number(saved_intensity):
			crt_intensity = clampf(float(saved_intensity), 0.0, 1.0)
		var saved_folder: Variant = _read(config, SECTION_PHOTOS, KEY_PHOTO_FOLDER)
		if saved_folder is String:
			photo_folder = (saved_folder as String).strip_edges()
	apply_all()
	mark_clean()
	changed.emit()


## Applies display overrides from launch arguments ([constant ARG_WIDESCREEN],
## [constant ARG_STANDARD], [constant ARG_NO_CRT]) without marking anything changed.
func apply_launch_args(args: PackedStringArray) -> void:
	var before := [widescreen, crt_enabled]
	if args.has(ARG_WIDESCREEN):
		widescreen = true
	if args.has(ARG_STANDARD):
		widescreen = false
	if args.has(ARG_NO_CRT):
		crt_enabled = false
	if [widescreen, crt_enabled] != before:
		_apply_aspect()
		changed.emit()


## Restores the defaults in memory and applies them. Does not save.
func reset_to_defaults() -> void:
	_reset_values()
	apply_all()
	_mark_changed()


## Sends every stored value to the AudioServer and the window.
func apply_all() -> void:
	for bus: StringName in BUSES:
		_apply_volume(bus)
	_apply_fullscreen()
	_apply_aspect()


## Marks the current values as saved.
func mark_clean() -> void:
	is_dirty = false


func _reset_values() -> void:
	for bus: StringName in BUSES:
		_volumes[bus] = DEFAULT_VOLUME
	music_track = MusicTracks.AUTO
	mouse_sensitivity = DEFAULT_MOUSE_SENSITIVITY
	fullscreen = false
	widescreen = false
	crt_enabled = true
	crt_intensity = DEFAULT_CRT_INTENSITY
	photo_folder = ""


func _mark_changed() -> void:
	is_dirty = true
	changed.emit()


func _apply_volume(bus: StringName) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index == -1:
		return
	var volume := get_volume(bus)
	AudioServer.set_bus_volume_db(index, volume_to_db(volume))
	AudioServer.set_bus_mute(index, volume <= 0.0)


func _apply_fullscreen() -> void:
	# A headless run (tests, servers) has no window to resize.
	if not is_inside_tree() or DisplayServer.get_name() == HEADLESS_DISPLAY:
		return
	var window := get_window()
	var wanted := Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED
	var is_fullscreen := window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	if is_fullscreen != fullscreen:
		window.mode = wanted


func _apply_aspect() -> void:
	if not is_inside_tree():
		return
	var window := get_window()
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_size = content_size()


## Reshapes a windowed game to the chosen aspect so a live switch shows no bars.
func _fit_window_to_aspect() -> void:
	if not is_inside_tree() or DisplayServer.get_name() == HEADLESS_DISPLAY:
		return
	var window := get_window()
	if window.mode != Window.MODE_WINDOWED:
		return
	var size := content_size()
	window.size = Vector2i(roundi(float(window.size.y) * size.x / size.y), window.size.y)


## The stored value, or null when the file lacks it.
static func _read(config: ConfigFile, section: String, key: String) -> Variant:
	if not config.has_section_key(section, key):
		return null
	return config.get_value(section, key)


static func _is_number(value: Variant) -> bool:
	return value is float or value is int
