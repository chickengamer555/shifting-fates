class_name AudioMix
extends RefCounted
## The game's mix: a loudness trim per sound cue and per music track, and the crossfade curve.
##
## The source files were never levelled against each other (the songs run from -16 to -7 LUFS,
## the skate loops sit near -22 LUFS and the coin is a bright peak), so each cue gets a trim in
## dB on top of whatever level the game asks for. The figures come from measuring each file
## with ffmpeg (ebur128 integrated loudness, or volumedetect mean for sub-second clips) and then
## leaning the balance the user asked for on 2026-11-27: skateboard louder, combo quieter.
## [br]Re-measure a song after re-exporting it:
## [code]ffmpeg -i "composing/X.wav" -af ebur128 -f null -[/code] (the "I:" line) for
## [constant TRACK_LUFS], and
## [code]ffmpeg -i "composing/X.wav" -af silencedetect=n=-45dB:d=0.5 -f null -[/code] (the last
## silence_start) for [constant TRACK_AUDIBLE_END]. Static only.

## Loudness every song is brought to, in LUFS. Was -21 (under the skate loops); the user asked
## for louder music overall (2026-11-27), so -14: the loudest songs are still turned down 5 to
## 7 dB, and the quiet Intro loop (peak -6 dBFS) gains 2 dB without clipping.
const MUSIC_TARGET_LUFS := -14.0
## Seconds a song crossfades into the next one, ending at its audible end.
const TRACK_FADE_SECONDS := 4.0
## Trim in dB for each one-shot and loop cue; a cue not listed plays untrimmed.
const CUE_DB: Dictionary[StringName, float] = {
	SoundBank.COMBO_GAIN: -6.0,
	SoundBank.COMBO_TICK: -16.0,
	SoundBank.COMBO_SUB: -6.0,
	SoundBank.DASH: -7.0,
	SoundBank.OLLIE: 2.0,
	SoundBank.LAND_METAL: -3.0,
	SoundBank.LAND_GRASS: 4.0,
	SoundBank.LAND_WATER: -7.0,
	SoundBank.TRICK: -5.0,
	# The grapple sat over the mix (the user, 2026-11-27: "grapple sounds to be quieter").
	SoundBank.GRAPPLE_FIRE: -4.0,
	SoundBank.GRAPPLE_ATTACH: -14.0,
	# The lock-on ping (user 2026-11-29: "Audio feedback for successful grapples"): heard at
	# the rider, just over the trial chimes, under the fire whoosh.
	SoundBank.GRAPPLE_LOCK: -9.0,
	SoundBank.GRAPPLE_RELEASE: -14.0,
	SoundBank.UI_CLICK: -2.0,
	SoundBank.ROLLING: 3.0,
	SoundBank.ROLLING_WOOD: 3.0,
	SoundBank.ROLLING_METAL: 3.0,
	SoundBank.ROLLING_GRASS: 3.0,
	# The splashy water loop runs non-stop on the water floors of levels 2 and 3 (the user,
	# 2026-11-27: "ambient sounds like water splashing are too loud").
	SoundBank.ROLLING_WATER: -8.0,
	SoundBank.GRIND: 3.0,
	SoundBank.ROCKET: -3.0,
	# The route chimes (made 2026-11-28, mean -17.6 / -18.7 dB) sit just over the UI click.
	SoundBank.TRIAL_CHECKPOINT: -8.0,
	SoundBank.TRIAL_FINISH: -8.0,
}
## Banked points at or under which the score impact is at its softest and brightest, and the
## points where it is as heavy as it gets (a big multi-trick combo).
const IMPACT_SOFT_POINTS := 200.0
const IMPACT_FULL_POINTS := 10000.0
## Score impact level (dB) and pitch for the smallest and the biggest landings.
const IMPACT_SOFT_DB := -16.0
const IMPACT_FULL_DB := 0.0
const IMPACT_SOFT_PITCH := 1.05
const IMPACT_FULL_PITCH := 0.75
## Lowest share of full level the rolling loop plays at once the board moves at all, so slow
## rolling is still heard (0 to 1, linear amplitude).
const ROLL_FLOOR := 0.4
## Integrated loudness of each song file, in LUFS (measured 2026-11-27).
const TRACK_LUFS: Dictionary[StringName, float] = {
	MusicTracks.INTRO: -16.2,
	MusicTracks.UPPER_ECHELON: -7.1,
	MusicTracks.ETERNAL_SYNTH: -11.4,
	MusicTracks.FOREVER_GLORY: -8.9,
	MusicTracks.GODS_TORMENT: -13.5,
	MusicTracks.CONCORDS_SYMPHONY: -10.3,
}
## Second where each song falls silent (most end on 10 to 15 s of silence). A song not listed
## plays to its file end.
const TRACK_AUDIBLE_END: Dictionary[StringName, float] = {
	MusicTracks.UPPER_ECHELON: 84.6,
	MusicTracks.ETERNAL_SYNTH: 65.8,
	MusicTracks.GODS_TORMENT: 81.1,
	MusicTracks.CONCORDS_SYMPHONY: 95.9,
}
## Crossfade length for a song whose loop is short; the rest use [constant TRACK_FADE_SECONDS].
const TRACK_FADE: Dictionary[StringName, float] = {}


## Trim in dB for [param cue]; 0 for a cue with no entry.
static func cue_db(cue: StringName) -> float:
	return CUE_DB.get(cue, 0.0)


## Trim in dB that brings [param track] to [constant MUSIC_TARGET_LUFS]; 0 for an unknown one.
static func track_db(track: StringName) -> float:
	if not TRACK_LUFS.has(track):
		return 0.0
	return MUSIC_TARGET_LUFS - TRACK_LUFS[track]


## Second where [param track] falls silent, at most [param file_length].
static func audible_end(track: StringName, file_length: float) -> float:
	return minf(TRACK_AUDIBLE_END.get(track, file_length), file_length)


## Seconds [param track] crossfades over at its end.
static func track_fade(track: StringName) -> float:
	return TRACK_FADE.get(track, TRACK_FADE_SECONDS)


## Rolling loop amplitude (0 to 1) for a 0 to 1 [param level]: 0 stays silent, anything above
## starts at [constant ROLL_FLOOR].
static func rolling_amplitude(level: float) -> float:
	if level <= 0.0:
		return 0.0
	return lerpf(ROLL_FLOOR, 1.0, clampf(level, 0.0, 1.0))


## 0 to 1: how heavy a landing that banked [param points] is, on a log scale from
## [constant IMPACT_SOFT_POINTS] to [constant IMPACT_FULL_POINTS] (each doubling of the score
## adds the same weight).
static func impact_weight(points: int) -> float:
	if points <= IMPACT_SOFT_POINTS:
		return 0.0
	return clampf(log(points / IMPACT_SOFT_POINTS) / log(IMPACT_FULL_POINTS / IMPACT_SOFT_POINTS),
		0.0, 1.0)


## Level in dB of the score impact for [param points].
static func impact_db(points: int) -> float:
	return lerpf(IMPACT_SOFT_DB, IMPACT_FULL_DB, impact_weight(points))


## Pitch of the score impact for [param points]: lower (heavier) as the score grows.
static func impact_pitch(points: int) -> float:
	return lerpf(IMPACT_SOFT_PITCH, IMPACT_FULL_PITCH, impact_weight(points))


## Equal-power fade-in gain at progress [param t] (0 to 1): about -3 dB halfway, so two songs
## crossfading keep the same loudness instead of dipping in the middle.
static func crossfade_in(t: float) -> float:
	return sin(clampf(t, 0.0, 1.0) * PI * 0.5)


## Equal-power fade-out gain at progress [param t] (0 to 1).
static func crossfade_out(t: float) -> float:
	return cos(clampf(t, 0.0, 1.0) * PI * 0.5)
