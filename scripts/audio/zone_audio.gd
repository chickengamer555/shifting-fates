class_name ZoneAudio
extends Node
## The sounds of the combo bar and the zone it opens ([StyleZone]), and the music's "bwoom"
## out and back in round the zone (user 2026-11-29: "we need sfx for hte super combo and the
## music needs to bwoom and bwoom back in. Get all sfx for the combo bar wired in").
##
## [br]- The bar filling: a short rising blip each time it passes a quarter, higher each
##   quarter ([code]zone_charge[/code]); a bail taking a share off it: a falling blip
##   ([code]zone_loss[/code]).
## [br]- The zone opening: a deep "bwoom" with a chrome shimmer ([code]zone_open[/code]),
##   while the music winds down and fades out ([member music_out_seconds]) and then holds.
## [br]- Each note's beat: a quiet tick ([code]zone_beat[/code]); a hit: a chime, brighter for
##   a perfect ([code]zone_good[/code], [code]zone_perfect[/code]); a miss: a dull buzz
##   ([code]zone_miss[/code]).
## [br]- The orb swinging in: a rising whoosh ([code]zone_release[/code]); the slam: a big
##   hit ([code]zone_slam[/code]), and the music winds up and swells back in
##   ([member music_in_seconds]).
## [br]The sounds are synthesised by Sfx/zone/make_zone_sfx.py. They play on the SFX bus
## from a few players of their own: they are not [SoundBank] cues. The [AudioBridge] makes
## one and calls [method bind] with the level's [ScoreKeeper]. Whatever ends a zone (a slam,
## a reset, leaving the level) the music is put back.

const AUDIO_DIRECTOR := preload("res://autoload/audio_director.gd")
## Sound name -> stream (Sfx/zone/<name>.ogg).
const SOUNDS: Dictionary[StringName, AudioStream] = {
	&"zone_charge": preload("res://Sfx/zone/zone_charge.ogg"),
	&"zone_loss": preload("res://Sfx/zone/zone_loss.ogg"),
	&"zone_open": preload("res://Sfx/zone/zone_open.ogg"),
	&"zone_beat": preload("res://Sfx/zone/zone_beat.ogg"),
	&"zone_good": preload("res://Sfx/zone/zone_good.ogg"),
	&"zone_perfect": preload("res://Sfx/zone/zone_perfect.ogg"),
	&"zone_miss": preload("res://Sfx/zone/zone_miss.ogg"),
	&"zone_release": preload("res://Sfx/zone/zone_release.ogg"),
	&"zone_slam": preload("res://Sfx/zone/zone_slam.ogg"),
}
## Each sound's loudness (dB).
## User 2026-11-29: "a bit to loud but good": every one 4 dB down from the first mix.
const SOUND_DB: Dictionary[StringName, float] = {
	&"zone_charge": -14.0, &"zone_loss": -12.0, &"zone_open": -5.0, &"zone_beat": -17.0,
	&"zone_good": -10.0, &"zone_perfect": -8.0, &"zone_miss": -11.0, &"zone_release": -9.0,
	&"zone_slam": -4.0,
}
const SOUND_BUS := &"SFX"
## Players of its own, so a beat, a chime and the open can sound together.
const VOICES := 4
## The meter passing each of these plays [code]zone_charge[/code] (higher each time).
const CHARGE_STEPS: Array[float] = [0.25, 0.5, 0.75]
const CHARGE_PITCH_STEP := 0.12
## A drop of the meter bigger than this in one frame while charging is a bail's loss (the
## idle drain is far slower).
const LOSS_MIN_DROP := 0.01
## The music's speed at the bottom of the wind-down.
const MUSIC_LOW_PITCH := 0.3

## Seconds the music takes to wind down and fade out as the zone opens, and to wind back up
## and fade in after the slam.
@export var music_out_seconds: float = 0.6
@export var music_in_seconds: float = 0.9

## Sound output; the [code]AudioDirector[/code] autoload unless set before [method bind].
var director: AUDIO_DIRECTOR = null
## The sounds played so far, in order (read-out for tests and the combo lab).
var played: Array[StringName] = []
## True from the zone opening until the music is back.
var music_dimmed: bool = false

var _keeper: ScoreKeeper = null
var _zone: StyleZone = null
var _players: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _last_meter: float = 0.0
var _was_charging: bool = true
var _beats_done: int = 0
var _tween: Tween = null


func _ready() -> void:
	set_meta("verify_unit", "ZoneAudio")
	for i: int in VOICES:
		var player := AudioStreamPlayer.new()
		player.name = "Voice%d" % i
		player.bus = SOUND_BUS
		add_child(player)
		_players.append(player)


## Listens to [param keeper]'s [member ScoreKeeper.style_zone] (found once it exists).
func bind(keeper: ScoreKeeper) -> void:
	_unbind()
	if director == null:
		director = AudioDirector
	_keeper = keeper


func _physics_process(_delta: float) -> void:
	if _zone == null:
		if _keeper == null or _keeper.style_zone == null:
			return
		_hook(_keeper.style_zone)
	var charging := _zone.state == StyleZone.State.CHARGING
	if charging and _was_charging:
		_follow_meter(_zone.meter)
	if _zone.in_zone():
		_tick_beats()
	if music_dimmed and charging and not _zone.is_active() \
			and (_tween == null or not _tween.is_valid()):
		# The zone ended without a slam (a reset): the music must not stay out.
		_music_in(false)
	_was_charging = charging
	_last_meter = _zone.meter


## Plays [param sound] ([constant SOUNDS]) at [param pitch].
func play(sound: StringName, pitch: float = 1.0) -> void:
	var stream: AudioStream = SOUNDS.get(sound)
	if stream == null or _players.is_empty():
		return
	var player := _players[_next_voice]
	_next_voice = (_next_voice + 1) % _players.size()
	player.stream = stream
	player.volume_db = SOUND_DB.get(sound, 0.0)
	player.pitch_scale = pitch
	player.play()
	played.append(sound)


func _hook(zone: StyleZone) -> void:
	_zone = zone
	_last_meter = zone.meter
	_zone.zone_started.connect(_on_zone_started)
	_zone.note_judged.connect(_on_zone_note_judged)
	_zone.zone_released.connect(_on_zone_released)
	_zone.slammed.connect(_on_zone_slammed)


func _unbind() -> void:
	if _zone != null and is_instance_valid(_zone):
		_zone.zone_started.disconnect(_on_zone_started)
		_zone.note_judged.disconnect(_on_zone_note_judged)
		_zone.zone_released.disconnect(_on_zone_released)
		_zone.slammed.disconnect(_on_zone_slammed)
	_zone = null
	_keeper = null


func _follow_meter(meter: float) -> void:
	for i: int in CHARGE_STEPS.size():
		if _last_meter < CHARGE_STEPS[i] and meter >= CHARGE_STEPS[i]:
			play(&"zone_charge", 1.0 + CHARGE_PITCH_STEP * i)
	if _last_meter - meter > LOSS_MIN_DROP:
		play(&"zone_loss")


func _tick_beats() -> void:
	while _beats_done < _zone.notes.size() \
			and _zone.clock() >= float(_zone.notes[_beats_done]["time"]):
		_beats_done += 1
		play(&"zone_beat")


func _on_zone_started() -> void:
	_beats_done = 0
	play(&"zone_open")
	_music_out()


func _on_zone_note_judged(_index: int, result: int) -> void:
	match result:
		StyleZone.Result.PERFECT:
			play(&"zone_perfect")
		StyleZone.Result.GOOD:
			play(&"zone_good")
		StyleZone.Result.MISS:
			play(&"zone_miss")


func _on_zone_released(_points: int, _launch_speed: float) -> void:
	play(&"zone_release")


func _on_zone_slammed(_launch_speed: float) -> void:
	play(&"zone_slam")
	_music_in(true)


## Winds the music down and fades it out (real time: the zone's hit-stops slow the clock),
## then holds it.
func _music_out() -> void:
	if director == null:
		return
	music_dimmed = true
	_kill_tween()
	_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_tween.tween_method(_set_pitch, 1.0, MUSIC_LOW_PITCH, music_out_seconds) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_method(_set_fade, 1.0, 0.0, music_out_seconds) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	_tween.chain().tween_callback(director.hold_music.bind(true))


## Lets the music go on, winding it up and swelling it back in ([param swell]), or puts it
## straight back.
func _music_in(swell: bool) -> void:
	if director == null:
		return
	_kill_tween()
	director.hold_music(false)
	if not swell or not is_inside_tree():
		_set_pitch(1.0)
		_set_fade(1.0)
		music_dimmed = false
		return
	_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_tween.tween_method(_set_pitch, MUSIC_LOW_PITCH, 1.0, music_in_seconds) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_tween.tween_method(_set_fade, 0.0, 1.0, music_in_seconds) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	_tween.chain().tween_callback(func() -> void: music_dimmed = false)


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


func _set_pitch(scale: float) -> void:
	director.set_music_pitch(scale)


func _set_fade(level: float) -> void:
	director.set_music_fade(level)


func _exit_tree() -> void:
	if music_dimmed:
		_music_in(false)
	_unbind()
