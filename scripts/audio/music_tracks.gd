class_name MusicTracks
extends RefCounted
## The game's music tracks and which one plays where. Static only.
##
## Each track has an id (saved in settings), a display title and a file under
## [code]res://composing/[/code]. [method plan] decides what a screen wants:
## [br]- the main menu (from the moment the game starts) loops [constant INTRO_TRACK]
## (composing/Intro.wav; the user, 2026-11-27, picked the main menu for it, replacing the
## earlier silent menu);
## [br]- the opening (hospital) is silent;
## [br]- every other screen, the intro (the upper echelon) included, shuffles
## [constant SHUFFLE_IDS]: a random track, never the one just heard (the intro loop is never
## shuffled in). The intro used to loop Intro.wav too; the user, 2026-11-28 ("Looping same
## music"), kept that short loop to the menu only.
## [br]A track picked in the music player ([MusicPlayerMenu]; [constant AUTO] means none) plays
## on every screen that has music, looping. The choice is saved in [code]Settings[/code].

## No track picked: intro loop on the menu, shuffle on the levels (the intro too).
const AUTO := &""
const UPPER_ECHELON := &"upper_echelon"
const ETERNAL_SYNTH := &"eternal_synth"
const FOREVER_GLORY := &"forever_glory"
const GODS_TORMENT := &"gods_torment"
const CONCORDS_SYMPHONY := &"concords_symphony"
## The short intro loop.
const INTRO := &"intro"
const INTRO_TRACK := INTRO
## Every track id, in music player order.
const IDS: Array[StringName] = [
	UPPER_ECHELON, ETERNAL_SYNTH, FOREVER_GLORY, GODS_TORMENT, CONCORDS_SYMPHONY, INTRO,
]
## Tracks shuffle picks from: every song but the intro loop.
const SHUFFLE_IDS: Array[StringName] = [
	UPPER_ECHELON, ETERNAL_SYNTH, FOREVER_GLORY, GODS_TORMENT, CONCORDS_SYMPHONY,
]
const TITLES: Dictionary[StringName, String] = {
	UPPER_ECHELON: "The Upper Echelon",
	ETERNAL_SYNTH: "Eternal Synth",
	FOREVER_GLORY: "Forever Glory",
	GODS_TORMENT: "Gods Torment",
	CONCORDS_SYMPHONY: "Concords Symphony",
	INTRO: "Intro",
}
const PATHS: Dictionary[StringName, String] = {
	UPPER_ECHELON: "res://composing/The Upper Echelon.wav",
	ETERNAL_SYNTH: "res://composing/Eternal synth.wav",
	FOREVER_GLORY: "res://composing/Forever Glory.wav",
	GODS_TORMENT: "res://composing/Gods Torment.wav",
	CONCORDS_SYMPHONY: "res://composing/Concords Symphony.wav",
	## Intro.wav cut to its 8 bars (16.000 s at 120 BPM) with the 2.7 s ring-out folded over
	## the start: it loops itself sample-accurately (import loop_end 705600), never crossfaded.
	INTRO: "res://composing/Intro_loop.wav",
}
## Label for [constant AUTO] in the music player.
const AUTO_TITLE := "Auto (intro loop on the menu, then shuffle)"

## Screen ids, matching [GameFlow]'s [code]SCREEN_*[/code] constants.
const SCREEN_MENU := &"menu"
const SCREEN_OPENING := &"opening"
const SCREEN_INTRO := &"intro"

enum Mode { SILENT, FIXED, SHUFFLE }


## Whether [param id] names a track.
static func is_track(id: StringName) -> bool:
	return IDS.has(id)


## Display title of [param id]; [constant AUTO_TITLE] for [constant AUTO] or an unknown id.
static func title(id: StringName) -> String:
	return TITLES.get(id, AUTO_TITLE)


## What [param screen_id] wants with the settings choice [param chosen]:
## [code]{"mode": Mode, "track": StringName}[/code] ([code]track[/code] only for FIXED).
static func plan(screen_id: StringName, chosen: StringName) -> Dictionary:
	if screen_id == SCREEN_OPENING:
		return {"mode": Mode.SILENT, "track": AUTO}
	if is_track(chosen):
		return {"mode": Mode.FIXED, "track": chosen}
	if screen_id == SCREEN_MENU:
		return {"mode": Mode.FIXED, "track": INTRO_TRACK}
	return {"mode": Mode.SHUFFLE, "track": AUTO}


## The track after [param track] in [constant IDS], wrapping round; the first for AUTO.
static func next_in_list(track: StringName) -> StringName:
	return IDS[(IDS.find(track) + 1) % IDS.size()]


## A random track for shuffle, never [param previous] (when there is another to pick).
static func shuffle_pick(previous: StringName, rng: RandomNumberGenerator) -> StringName:
	var pool: Array[StringName] = SHUFFLE_IDS.duplicate()
	if pool.size() > 1:
		pool.erase(previous)
	return pool[rng.randi_range(0, pool.size() - 1)]


## The stream for [param id], or null for an unknown id or a missing file.
static func load_stream(id: StringName) -> AudioStream:
	var path: String = PATHS.get(id, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStream
