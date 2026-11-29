class_name QualityWatchdog
extends Node

## Watches the frame rate and steps graphics quality down when the game keeps running slow.
## Frame times are averaged over a [member window] of seconds. If the average is slower than
## [member slow_frame_time], quality drops one level. It never steps back up, so it can't
## flip-flop, and the level is static: it holds for the whole session, across scene changes.
##
##     watchdog.quality_changed.connect(func(level): bg.res_div = watchdog.value(&"res_div"))
##     watchdog.watching = state == PLAYING   # menus and loading screens don't count

## Emitted when the level drops, and once (deferred) when a new watchdog starts at a level above 0.
signal quality_changed(level: int)

## Seconds of frames averaged per measurement.
@export var window: float = 1.5
## Average frame time that counts as struggling. 1/45 s means "below 45 fps".
@export var slow_frame_time: float = 1.0 / 45.0
## Each frame counts as at most this many seconds, so one long hitch (a load, a shader compile)
## can't trip the watchdog on its own.
@export var max_frame_time: float = 0.1
## The lowest quality level. Level 0 is full quality.
@export var max_level: int = 3
## Only measure while true. Turning it off throws the partial window away.
@export var watching: bool = true:
	set(value):
		watching = value
		if not value:
			_reset_window()
## Per-level settings, read with [method value]. Each entry is an Array indexed by level; if it is
## shorter than the level, its last item is used. For example
## [code]{"res_div": [2.5, 4.0, 6.0, 8.0], "shadows": [true, true, false]}[/code].
@export var levels: Dictionary = {}

## The current level for the whole session. 0 = full quality.
static var level: int = 0

var _time: float = 0.0
var _frames: int = 0


func _ready() -> void:
	if level > 0:
		_announce.call_deferred()


func _process(delta: float) -> void:
	if watching:
		feed(delta)


## Counts one frame of [param delta] seconds. Returns true if this frame stepped quality down.
## Called every frame while watching; call it yourself to test.
func feed(delta: float) -> bool:
	_time += minf(maxf(delta, 0.0), max_frame_time)
	_frames += 1
	if _time < window:
		return false
	var average: float = _time / float(_frames)
	_reset_window()
	if average > slow_frame_time and level < max_level:
		step_down()
		return true
	return false


## Drops one level now (for a "lower quality" button). Does nothing at [member max_level].
func step_down() -> void:
	if level >= max_level:
		return
	level += 1
	quality_changed.emit(level)


## The setting [param key] for the current level, or [param default] if there is none.
func value(key: Variant, default: Variant = null) -> Variant:
	var list: Variant = levels.get(key)
	if not (list is Array) or (list as Array).is_empty():
		return default
	return list[mini(level, (list as Array).size() - 1)]


## Back to full quality for a new session (tests, or a "reset graphics" option). Emits nothing.
static func reset_session() -> void:
	level = 0


func _announce() -> void:
	quality_changed.emit(level)


func _reset_window() -> void:
	_time = 0.0
	_frames = 0
