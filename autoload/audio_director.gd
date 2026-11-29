extends Node
## Plays the game's sound: skating loops, speed-based wind, combo hits, one-shots and voices.
##
## Every sound comes from a [SoundBank] (by default [constant BANK_PATH]); an empty slot is
## silent (no player starts) unless the bank has [member SoundBank.use_placeholders] on.
## One-shots go through a fixed [CuePlayerPool] on the SFX bus, music through two
## crossfading players on the Music bus. Gameplay code calls in each frame or on
## events and never holds a player:
## [codeblock]
## AudioDirector.set_speed(velocity.length())   # rolling loop + wind
## AudioDirector.set_grounded(is_on_floor())
## AudioDirector.set_surface(SurfaceTable.Surface.WOOD)  # crossfades the rolling loop
## AudioDirector.play_landing()                  # the landing for the current surface
## AudioDirector.play_cue(SoundBank.DASH)
## AudioDirector.play_cue(SoundBank.GRAPPLE_ATTACH, hook_point)  # positional
## AudioDirector.on_combo_changed(tracker.multiplier)
## AudioDirector.start_voice(&"god")             # call per line; the voice holds its middle
## [/codeblock]
## Unknown cues and speakers are a warning and are counted in [member rejected_requests].
## [br]Music follows the screen: the game flow calls [method on_screen] on every swap and
## [MusicTracks] decides (the intro loop on the intro, shuffle elsewhere, or the one track the
## player picked in the music player, see [method set_music_choice]). A track nearing its end
## crossfades (equal power, ending where the song falls silent, see [AudioMix]) into another
## random one in shuffle, or into its own start when one track is fixed (the intro loop).
## [br]Every cue and song plays with its [AudioMix] loudness trim on top of the asked level.

## A one-shot cue started.
signal cue_played(cue: StringName)
## A music track started; [param track] is a [MusicTracks] id, empty when music stopped.
signal music_changed(track: StringName)

const BANK_PATH := "res://scenes/audio/sound_bank.tres"
const SETTINGS_SCRIPT := preload("res://autoload/settings.gd")
const BUS_SFX := &"SFX"
const BUS_MUSIC := &"Music"
## Name of the Amplify effect [method set_music_fade] keeps on the Music bus.
const MUSIC_FADE_EFFECT := "MusicFade"
## Level used for a silent loop, in dB.
const SILENT_DB := AudioLevels.SILENT_DB
const POOL_SIZE := 8
## Speeds (m/s) at or under this are standing still: physics jitter never starts the rolling.
const ROLL_MIN_SPEED := 0.1
## Speed (m/s) where the rolling loop reaches full volume and top pitch.
const ROLL_FULL_SPEED := 12.0
const ROLL_MIN_PITCH := 0.9
const ROLL_MAX_PITCH := 1.3
## Grind loop level at a standstill and at [constant ROLL_FULL_SPEED].
const GRIND_MIN_LEVEL := 0.5
const GRIND_MIN_PITCH := 0.9
const GRIND_MAX_PITCH := 1.2
const HEART_LEVEL := 1.0
const ROCKET_LEVEL := 1.0
## Seconds the rolling loop takes to crossfade to a new surface's loop.
const SURFACE_FADE_SECONDS := 0.25
## Level of the rope-reel loop while both hooks pull: about -16.5 dB, under the rest of the mix
## (the user: "the grapple hook vrahhh zip effect is way to loud", and again 2026-11-27).
const REEL_LEVEL := 0.15
## Seconds music crossfades over when the track changes.
const MUSIC_FADE_SECONDS := 1.5
## Seconds before a track's end that it starts crossfading into the next one, for a track
## [AudioMix] has no figures for (known songs use [method AudioMix.track_fade], ending at
## their audible end).
const MUSIC_END_FADE_SECONDS := 3.0
## Slack added before flooring a multiplier to its whole number.
const COMBO_WHOLE_SLACK := 0.001
## Children that hold the gameplay loops: skating, grind, reel, rocket, heart monitor, wind and
## voices. They pause with the game (the director itself runs ALWAYS, for music and the pause
## menu's UI sounds), so nothing loops on behind the pause menu (the user, 2026-11-27: "If i
## pause while skating some sounds infinite loop").
const PAUSABLE_HOLDERS: Array[String] = ["Loops", "Wind", "Voices"]
## Node names for each voice speaker.
const VOICE_NODE_NAMES: Dictionary[StringName, String] = {
	SoundBank.SPEAKER_GOD: "God",
	SoundBank.SPEAKER_DOCTOR: "Doctor",
}

## Where every sound comes from. Set before the node enters the tree to swap banks.
@export var bank: SoundBank

## 0 to 1 level of the rolling loop, from speed.
var rolling_level: float = 0.0
## 0 to 1 level of the grind loop; 0 when not grinding.
var grind_level: float = 0.0
## 0 to 1 multiplier on hospital and wind ambience; lowered by [method duck_ambience].
var ambience_level: float = 1.0:
	set(value):
		ambience_level = clampf(value, 0.0, 1.0)
		_apply_ambience()
var speed: float = 0.0
var grounded: bool = true
var grinding: bool = false
## The [enum SurfaceTable.Surface] under the wheels (see [method set_surface]).
var surface: SurfaceTable.Surface = SurfaceTable.Surface.CONCRETE
## The cue the rolling loop ([code]Loops/Rolling[/code]) plays: the surface's own, or
## [constant SoundBank.ROLLING] when that slot is empty.
var rolling_cue: StringName = SoundBank.ROLLING
## 0 to 1 progress of a surface crossfade; 1 when none is running.
var surface_blend: float = 1.0
## Surface changes heard so far (each one starts a crossfade).
var surface_changes: int = 0
## True while the grapple is reeling the skater in.
var reeling: bool = false
var rocket_active: bool = false
var heart_monitor_active: bool = false
## Last combo multiplier given to [method on_combo_changed].
var combo_multiplier: float = ComboAudioMapping.BASE_MULTIPLIER
## Pitch the last combo-gain hit played at (always neutral now).
var combo_pitch: float = ComboAudioMapping.NEUTRAL_PITCH
## Combo-gain coins played so far (whole-number steps).
var combo_gains: int = 0
## Quiet combo ticks played so far (0.1x steps inside a whole number).
var combo_ticks: int = 0
## Every combo sound played so far: coins plus ticks.
var combo_sounds: int:
	get:
		return combo_gains + combo_ticks
## The last one-shot cue started.
var last_cue: StringName = &""
## The level (dB) [member last_cue] was played at.
var last_cue_db: float = 0.0
## The pitch scale [member last_cue] was played at.
var last_cue_pitch: float = 1.0
## Score impacts played so far (landings that banked points).
var score_impacts: int = 0
## Requests for an unknown cue or speaker, which were ignored with a warning.
var rejected_requests: int = 0
## True while a music track is playing or fading in.
var music_playing: bool = false
## The [MusicTracks] id playing now; empty when silent.
var music_track: StringName = MusicTracks.AUTO
## Level (dB) the current track plays at once faded in: its [method AudioMix.track_db] trim.
var music_target_db: float = 0.0
## How the current screen picks music ([enum MusicTracks.Mode]).
var music_mode: MusicTracks.Mode = MusicTracks.Mode.SILENT
## The player's track choice from settings; [constant MusicTracks.AUTO] for none.
var music_choice: StringName = MusicTracks.AUTO
## The screen id last given to [method on_screen].
var music_screen: StringName = &""
## Tracks started so far.
var music_starts: int = 0
## The music's own fade, 0 (silent) to 1 (full), on top of the player's Music volume: the
## [HospitalInterlude] fades it out as time winds down and back in as it winds up. Set it
## with [method set_music_fade].
var music_fade: float = 1.0
## True while the game is paused: the gameplay loops are held (see [constant PAUSABLE_HOLDERS]).
var gameplay_paused: bool = false
## Random source for shuffle. Seed it in tests.
var music_rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Where [member music_choice] comes from: the [code]Settings[/code] autoload unless set
## before the node enters the tree. Null (no autoload) leaves the choice to
## [method set_music_choice].
var settings_source: Node = null

var _pool: CuePlayerPool
var _wind: WindAmbience
var _rolling: AudioStreamPlayer
## The previous surface's loop, fading out under [member _rolling] during a crossfade.
var _rolling_out: AudioStreamPlayer
var _reel: AudioStreamPlayer
var _grind: AudioStreamPlayer
var _rocket: AudioStreamPlayer
var _heart: AudioStreamPlayer
var _voices: Dictionary[StringName, SustainedVoice] = {}
var _music_players: Array[AudioStreamPlayer] = []
var _music_index: int = 0
var _ambience_tween: Tween
## The one running fade per music player or voice: a new fade replaces it.
var _fades: Dictionary[Node, Tween] = {}


func _ready() -> void:
	set_meta("verify_unit", "AudioDirector")
	process_mode = Node.PROCESS_MODE_ALWAYS
	SETTINGS_SCRIPT.ensure_buses()
	if bank == null:
		bank = _load_default_bank()
	_pool = CuePlayerPool.new()
	_pool.name = "Pool"
	_pool.flat_size = POOL_SIZE
	_pool.spatial_size = POOL_SIZE
	_pool.bus = BUS_SFX
	add_child(_pool)
	_build_loops()
	_wind = WindAmbience.new()
	_wind.name = "Wind"
	_wind.bank = bank
	_wind.bus = BUS_SFX
	add_child(_wind)
	_build_voices()
	_build_music()
	for holder_name: String in PAUSABLE_HOLDERS:
		get_node(holder_name).process_mode = Node.PROCESS_MODE_PAUSABLE
	_bind_settings()


func _process(delta: float) -> void:
	_follow_pause()
	_check_music_end()
	if surface_blend < 1.0:
		surface_blend = move_toward(surface_blend, 1.0, delta / SURFACE_FADE_SECONDS)
		_apply_skating()


## Follows the tree's pause: holds every player under [constant PAUSABLE_HOLDERS] (its
## [member AudioStreamPlayer.stream_paused]) while paused and resumes it, from where it was, on
## unpause. The holders are also [constant Node.PROCESS_MODE_PAUSABLE], so their scripts (wind,
## voices) stop with the game.
func _follow_pause() -> void:
	var paused := is_inside_tree() and get_tree().paused
	if paused == gameplay_paused:
		return
	gameplay_paused = paused
	for holder_name: String in PAUSABLE_HOLDERS:
		_hold_players(get_node(holder_name), paused)


## Sets [member AudioStreamPlayer.stream_paused] on every player under [param node].
static func _hold_players(node: Node, held: bool) -> void:
	for child: Node in node.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).stream_paused = held
		_hold_players(child, held)


## Plays the one-shot [param cue] from the bank, at [param volume_db] plus the cue's
## [method AudioMix.cue_db] trim. Pass a [Vector3] as [param at_position] for a
## positional sound. Returns false for an unknown cue (with a warning) or an empty slot
## (silently: an empty slot is meant to be quiet).
func play_cue(cue: StringName, at_position: Variant = null, volume_db: float = 0.0,
		pitch: float = 1.0) -> bool:
	if not SoundBank.is_cue(cue):
		_reject("unknown sound cue '%s'" % cue)
		return false
	var stream: AudioStream = bank.get_stream(cue) if bank != null else null
	if stream == null:
		return false
	var played_db := volume_db + AudioMix.cue_db(cue)
	if at_position is Vector3:
		_pool.play_at(stream, at_position, played_db, pitch)
	else:
		_pool.play_flat(stream, played_db, pitch)
	last_cue = cue
	last_cue_db = played_db
	last_cue_pitch = pitch
	cue_played.emit(cue)
	return true


## The skater's speed in m/s: drives the rolling and grind loops and the wind. Call every frame.
func set_speed(new_speed: float) -> void:
	speed = maxf(new_speed, 0.0) if is_finite(new_speed) else 0.0
	_wind.set_speed(speed)
	_apply_skating()


## Whether the wheels are on the ground. Rolling is silent in the air.
func set_grounded(on_ground: bool) -> void:
	grounded = on_ground
	_apply_skating()


## Whether the skater is grinding a rail: swaps the rolling loop for the grind loop.
func set_grinding(on: bool) -> void:
	grinding = on
	_apply_skating()


## The surface under the wheels changed: the rolling loop crossfades to that surface's loop
## over [constant SURFACE_FADE_SECONDS] (an empty surface slot keeps the concrete loop).
func set_surface(new_surface: SurfaceTable.Surface) -> void:
	if new_surface == surface:
		return
	surface = new_surface
	surface_changes += 1
	var cue := _surface_rolling_cue()
	if cue == rolling_cue:
		return
	var was_playing := _rolling.playing
	if was_playing:
		_rolling_out.stream = _rolling.stream
		_rolling_out.pitch_scale = _rolling.pitch_scale
		_rolling_out.play(_rolling.get_playback_position())
		surface_blend = 0.0
	rolling_cue = cue
	_rolling.stream = bank.get_stream(cue) if bank != null else null
	if was_playing:
		_rolling.play()
	_apply_skating()


## Plays the landing for the current [member surface] ([constant SoundBank.LAND] when its slot
## is empty). Returns false if nothing played.
func play_landing(volume_db: float = 0.0) -> bool:
	var cue := SoundBank.land_cue(surface)
	if bank == null or bank.get_stream(cue) == null:
		cue = SoundBank.LAND
	return play_cue(cue, null, volume_db)


## Starts or stops the rope-reel loop (both grapple hooks pulling the skater in).
func set_reeling(on: bool) -> void:
	reeling = on
	_set_loop(_reel, SoundBank.GRAPPLE_REEL, REEL_LEVEL if on else 0.0)


## Starts or stops the rocket boost loop.
func set_rocket(on: bool) -> void:
	rocket_active = on
	_set_loop(_rocket, SoundBank.ROCKET, ROCKET_LEVEL if on else 0.0)


## Starts or stops the hospital heart monitor (scaled by [member ambience_level]).
func set_heart_monitor(on: bool) -> void:
	heart_monitor_active = on
	_apply_ambience()


## The combo multiplier changed. A rise that reaches or passes a whole number (1.9 -> 2.0)
## plays the combo-gain coin; a smaller 0.1x rise inside the same whole number plays the quiet
## low [constant SoundBank.COMBO_TICK] boop (the user, 2026-11-27: "the 0.1 should be low subtle
## boop with the coin for the whole numbers"). A fall or reset is silent.
func on_combo_changed(multiplier: float) -> void:
	var previous := combo_multiplier
	combo_multiplier = multiplier
	if not multiplier > previous:
		return
	combo_pitch = ComboAudioMapping.NEUTRAL_PITCH
	if _whole_part(multiplier) > _whole_part(previous):
		combo_gains += 1
		play_cue(SoundBank.COMBO_GAIN, null, 0.0, combo_pitch)
	else:
		combo_ticks += 1
		play_cue(SoundBank.COMBO_TICK)


## The whole number at or under [param multiplier], with float slack so 2.0 built from tenths
## (1.9999...) still counts as 2.
static func _whole_part(multiplier: float) -> int:
	return floori(multiplier + COMBO_WHOLE_SLACK)


## A landing banked [param points]: plays the score impact, louder and deeper the bigger the
## score ([method AudioMix.impact_db], [method AudioMix.impact_pitch]); nothing for 0 points.
## It layers over the surface landing (the user, 2026-11-27: "a sound for landing with like a
## bigger impact based on your score").
func play_score_impact(points: int) -> bool:
	if points <= 0:
		return false
	if not play_cue(SoundBank.SCORE_IMPACT, null, AudioMix.impact_db(points),
			AudioMix.impact_pitch(points)):
		return false
	score_impacts += 1
	return true


## Lowers hospital and wind ambience by [param amount] (0 = full, 1 = silent) over
## [param fade_time] seconds. [code]duck_ambience(0.0)[/code] restores it.
func duck_ambience(amount: float, fade_time: float = 0.0) -> void:
	var target := 1.0 - clampf(amount, 0.0, 1.0)
	if _ambience_tween != null:
		_ambience_tween.kill()
	if fade_time <= 0.0 or not is_inside_tree():
		ambience_level = target
		return
	_ambience_tween = create_tween()
	_ambience_tween.tween_property(self, "ambience_level", target, fade_time)


## Starts [param speaker] talking. Calling it again for each line keeps the voice in its loop
## rather than restarting it. Returns false for an unknown speaker (with a warning) or one
## whose loop slot is empty (silently: nothing plays).
func start_voice(speaker: StringName) -> bool:
	var voice := voice_player(speaker)
	if voice == null:
		_reject("no voice for speaker '%s'" % speaker)
		return false
	return voice.start()


## Ends [param speaker]'s voice with its outro; an empty id ends every voice.
## Cuts every one-shot cue still ringing in the pool (loops and voices are untouched).
func stop_one_shots() -> void:
	if _pool != null:
		_pool.stop_all()


func stop_voice(speaker: StringName = &"") -> void:
	for id: StringName in _voices:
		if speaker == &"" or speaker == id:
			_voices[id].stop_talking()


## Sets [param speaker]'s voice loudness (0 to 1), over [param fade_time] seconds if given.
## The doctor fades out as the light grows and God starts to talk.
func set_voice_level(speaker: StringName, level: float, fade_time: float = 0.0) -> void:
	var voice := voice_player(speaker)
	if voice == null:
		_reject("no voice for speaker '%s'" % speaker)
		return
	var target := clampf(level, 0.0, 1.0)
	_kill_fade(voice)
	if fade_time <= 0.0 or not is_inside_tree():
		voice.level = target
		return
	_fades[voice] = create_tween()
	_fades[voice].tween_property(voice, "level", target, fade_time)


## The player for [param speaker]'s voice, with its segments loaded; null for an unknown one.
func voice_player(speaker: StringName) -> SustainedVoice:
	var voice: SustainedVoice = _voices.get(speaker)
	if voice != null and voice.loop_segment == null:
		voice.intro = bank.get_stream(SoundBank.voice_cue(speaker, SoundBank.SEGMENT_INTRO))
		voice.loop_segment = bank.get_stream(SoundBank.voice_cue(speaker, SoundBank.SEGMENT_LOOP))
		voice.outro = bank.get_stream(SoundBank.voice_cue(speaker, SoundBank.SEGMENT_OUTRO))
	return voice


## Plays [param stream] on the Music bus at [param target_db], crossfading (equal power) from
## the current track over [param fade_time] seconds.
func play_music(stream: AudioStream, fade_time: float = 0.0, target_db: float = 0.0) -> void:
	if stream == null:
		stop_music(fade_time)
		return
	var outgoing := _music_players[_music_index]
	_music_index = (_music_index + 1) % _music_players.size()
	var incoming := _music_players[_music_index]
	incoming.stream = stream
	incoming.play()
	music_playing = true
	music_target_db = target_db
	_fade(incoming, SILENT_DB, target_db, fade_time)
	if outgoing.playing:
		_fade(outgoing, outgoing.volume_db, SILENT_DB, fade_time, true)


## A new screen is on show ([param screen_id] is a [GameFlow] screen id): plays the music it
## wants. A screen that wants what is already playing (the same fixed track, or shuffle while
## shuffle runs) carries on without a restart.
func on_screen(screen_id: StringName) -> void:
	music_screen = screen_id
	_apply_music_plan()


## The player picked [param track] (a [MusicTracks] id, or [constant MusicTracks.AUTO]) in
## settings: the music changes at once. An unknown id reads as AUTO.
func set_music_choice(track: StringName) -> void:
	music_choice = track if MusicTracks.is_track(track) else MusicTracks.AUTO
	if music_screen != &"":
		_apply_music_plan()


## Crossfades now to the next track: another random one in shuffle, the next in the list
## when one track is fixed (which becomes the choice). Does nothing while music is silent.
func skip_track() -> void:
	match music_mode:
		MusicTracks.Mode.SHUFFLE:
			_start_track(MusicTracks.shuffle_pick(music_track, music_rng))
		MusicTracks.Mode.FIXED:
			var following := MusicTracks.next_in_list(music_track)
			if MusicTracks.is_track(music_choice):
				music_choice = following
				if settings_source != null and settings_source.has_method(&"set_music_track"):
					settings_source.call(&"set_music_track", following)
			_start_track(following)


## Silences every gameplay loop (rolling, grind, reel, rocket, heart monitor), ends the voices with
## their outros and restores the ambience level. Music is left playing. The game flow calls
## this on every screen swap so nothing from one screen plays on into the next.
func stop_all() -> void:
	speed = 0.0
	grounded = true
	grinding = false
	if _wind == null:
		return  # Not ready yet: nothing has been built, so nothing can be playing.
	_wind.set_speed(0.0)
	surface_blend = 1.0
	_apply_skating()
	set_rocket(false)
	set_reeling(false)
	set_heart_monitor(false)
	stop_voice()
	duck_ambience(0.0)


## Holds the music where it is ([param held]) or lets it play on from there, e.g. while the
## [HospitalInterlude] stops time.
func hold_music(held: bool) -> void:
	for player: AudioStreamPlayer in _music_players:
		player.stream_paused = held


## Plays the music at [param scale] times its speed and pitch (1 is normal): the tape winds
## down as time slows and back up as it starts again.
func set_music_pitch(scale: float) -> void:
	for player: AudioStreamPlayer in _music_players:
		player.pitch_scale = maxf(scale, 0.01)


## Sets [member music_fade] (clamped to 0..1) through an Amplify effect, named
## [constant MUSIC_FADE_EFFECT], on the Music bus, so the bus volume (the player's setting)
## and the tracks' own crossfades are left alone.
func set_music_fade(level: float) -> void:
	music_fade = clampf(level, 0.0, 1.0)
	var effect := _music_fade_effect()
	if effect != null:
		effect.volume_db = SILENT_DB if music_fade <= 0.0 else linear_to_db(music_fade)


## Fades the current track out over [param fade_time] seconds.
func stop_music(fade_time: float = 0.0) -> void:
	music_playing = false
	if music_track != MusicTracks.AUTO:
		music_track = MusicTracks.AUTO
		music_changed.emit(music_track)
	for player: AudioStreamPlayer in _music_players:
		if player.playing:
			_fade(player, player.volume_db, SILENT_DB, fade_time, true)


func _load_default_bank() -> SoundBank:
	if ResourceLoader.exists(BANK_PATH):
		var loaded := load(BANK_PATH) as SoundBank
		if loaded != null:
			return loaded
	return SoundBank.new()


func _build_loops() -> void:
	var loops := Node.new()
	loops.name = "Loops"
	add_child(loops)
	_rolling = _make_player(loops, "Rolling", BUS_SFX)
	_rolling_out = _make_player(loops, "RollingOut", BUS_SFX)
	_reel = _make_player(loops, "GrappleReel", BUS_SFX)
	_grind = _make_player(loops, "Grind", BUS_SFX)
	_rocket = _make_player(loops, "Rocket", BUS_SFX)
	_heart = _make_player(loops, "HeartMonitor", BUS_SFX)


func _build_voices() -> void:
	var holder := Node.new()
	holder.name = "Voices"
	add_child(holder)
	for speaker: StringName in SoundBank.VOICE_SPEAKERS:
		var voice := SustainedVoice.new()
		voice.name = VOICE_NODE_NAMES.get(speaker, String(speaker))
		voice.bus = BUS_SFX
		holder.add_child(voice)
		_voices[speaker] = voice


func _build_music() -> void:
	var holder := Node.new()
	holder.name = "Music"
	add_child(holder)
	for node_name: String in ["MusicA", "MusicB"]:
		var player := _make_player(holder, node_name, BUS_MUSIC)
		player.finished.connect(_on_music_finished.bind(player))
		_music_players.append(player)


## The Music bus's [constant MUSIC_FADE_EFFECT] amplifier, added the first time it is
## needed; null without a Music bus.
func _music_fade_effect() -> AudioEffectAmplify:
	var bus := AudioServer.get_bus_index(BUS_MUSIC)
	if bus < 0:
		return null
	for i: int in AudioServer.get_bus_effect_count(bus):
		var found := AudioServer.get_bus_effect(bus, i) as AudioEffectAmplify
		if found != null and found.resource_name == MUSIC_FADE_EFFECT:
			return found
	var effect := AudioEffectAmplify.new()
	effect.resource_name = MUSIC_FADE_EFFECT
	AudioServer.add_bus_effect(bus, effect)
	return effect


func _bind_settings() -> void:
	if settings_source == null:
		settings_source = get_node_or_null(^"/root/Settings")
	if settings_source == null or not &"music_track" in settings_source:
		return
	music_choice = settings_source.get(&"music_track")
	if settings_source.has_signal(&"changed"):
		settings_source.connect(&"changed", _on_settings_changed)


func _on_settings_changed() -> void:
	var chosen: StringName = settings_source.get(&"music_track")
	if chosen != music_choice:
		set_music_choice(chosen)


func _apply_music_plan() -> void:
	var wanted := MusicTracks.plan(music_screen, music_choice)
	var mode: MusicTracks.Mode = wanted["mode"]
	match mode:
		MusicTracks.Mode.SILENT:
			music_mode = mode
			stop_music(MUSIC_FADE_SECONDS)
		MusicTracks.Mode.FIXED:
			var track: StringName = wanted["track"]
			var keep := music_playing and music_track == track
			music_mode = mode
			if not keep:
				_start_track(track)
		MusicTracks.Mode.SHUFFLE:
			var keep := music_playing and music_mode == MusicTracks.Mode.SHUFFLE
			music_mode = mode
			if not keep:
				_start_track(MusicTracks.shuffle_pick(music_track, music_rng))


func _start_track(track: StringName, fade_time: float = MUSIC_FADE_SECONDS) -> void:
	var stream := MusicTracks.load_stream(track)
	if stream == null:
		push_warning("AudioDirector: no music file for track '%s'" % track)
		stop_music(MUSIC_FADE_SECONDS)
		return
	play_music(stream, fade_time, AudioMix.track_db(track))
	music_track = track
	music_starts += 1
	music_changed.emit(track)


## Seconds until the current track falls silent (its [method music_audible_end]); INF when
## silent or the length is unknown. Negative once it plays into its silent tail.
func music_time_left() -> float:
	var player := _music_players[_music_index] if not _music_players.is_empty() else null
	if player == null or not music_playing or not player.playing or player.stream == null:
		return INF
	if _loops_itself(player.stream):
		return INF
	var end := music_audible_end()
	if end <= 0.0:
		return INF
	return end - player.get_playback_position()


## True for a stream that loops on its own (the intro loop): it is never restarted or
## crossfaded into itself, so its wrap stays on the beat.
static func _loops_itself(stream: AudioStream) -> bool:
	var wav := stream as AudioStreamWAV
	return wav != null and wav.loop_mode != AudioStreamWAV.LOOP_DISABLED


## Second where the current track falls silent ([method AudioMix.audible_end]); its file
## length for a track with no figure, 0 when nothing plays.
func music_audible_end() -> float:
	var player := _music_players[_music_index] if not _music_players.is_empty() else null
	if player == null or player.stream == null:
		return 0.0
	return AudioMix.audible_end(music_track, player.stream.get_length())


## Seconds the current track crossfades over at its end.
func _end_fade_seconds() -> float:
	if MusicTracks.is_track(music_track):
		return AudioMix.track_fade(music_track)
	return MUSIC_END_FADE_SECONDS


## Near the (audible) end of a track: crossfade into what follows it, so the fade finishes as
## the music falls silent rather than starting in the silence.
func _check_music_end() -> void:
	var fade_seconds := _end_fade_seconds()
	if music_time_left() <= fade_seconds:
		_follow_track(fade_seconds)


## Starts what comes after the current track: itself again when fixed, another random one in
## shuffle, crossfading over [param fade_time].
func _follow_track(fade_time: float) -> void:
	if music_mode == MusicTracks.Mode.FIXED:
		_start_track(music_track, fade_time)
	elif music_mode == MusicTracks.Mode.SHUFFLE:
		_start_track(MusicTracks.shuffle_pick(music_track, music_rng), fade_time)


## A track played to its very end without crossfading (a track shorter than the fade).
func _on_music_finished(player: AudioStreamPlayer) -> void:
	if player != _music_players[_music_index] or not music_playing:
		return
	_follow_track(MUSIC_FADE_SECONDS)


static func _make_player(parent: Node, node_name: String, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = bus
	player.volume_db = SILENT_DB
	parent.add_child(player)
	return player


func _apply_skating() -> void:
	var amount := clampf(speed / ROLL_FULL_SPEED, 0.0, 1.0)
	var rolling := grounded and not grinding and speed > ROLL_MIN_SPEED
	rolling_level = amount if rolling else 0.0
	grind_level = lerpf(GRIND_MIN_LEVEL, 1.0, amount) if grinding else 0.0
	_set_loop(_rolling, rolling_cue, AudioMix.rolling_amplitude(rolling_level) * surface_blend)
	_rolling.pitch_scale = lerpf(ROLL_MIN_PITCH, ROLL_MAX_PITCH, amount)
	_apply_rolling_out()
	_set_loop(_grind, SoundBank.GRIND, grind_level)
	_grind.pitch_scale = lerpf(GRIND_MIN_PITCH, GRIND_MAX_PITCH, amount)


## The fading-out loop of a surface crossfade: the rest of the level, then stopped.
func _apply_rolling_out() -> void:
	var level := AudioMix.rolling_amplitude(rolling_level) * (1.0 - surface_blend)
	if level <= 0.0 or _rolling_out.stream == null:
		_rolling_out.volume_db = SILENT_DB
		if _rolling_out.playing:
			_rolling_out.stop()
		return
	_rolling_out.volume_db = maxf(linear_to_db(level), SILENT_DB) + AudioMix.cue_db(rolling_cue)
	_rolling_out.pitch_scale = _rolling.pitch_scale


func _surface_rolling_cue() -> StringName:
	var cue := SoundBank.rolling_cue(surface)
	if bank == null or bank.get_stream(cue) == null:
		return SoundBank.ROLLING
	return cue


func _apply_ambience() -> void:
	if _wind != null:
		_wind.level = ambience_level
	if _heart != null:
		_set_loop(_heart, SoundBank.HEART_MONITOR,
			HEART_LEVEL * ambience_level if heart_monitor_active else 0.0)


## Plays [param player] at [param level] (0 to 1) plus [param cue]'s [method AudioMix.cue_db]
## trim, loading [param cue] on first use; level 0 or an empty slot stops it.
func _set_loop(player: AudioStreamPlayer, cue: StringName, level: float) -> void:
	if player.stream == null and level > 0.0:
		player.stream = bank.get_stream(cue)
	if level <= 0.0 or player.stream == null:
		player.volume_db = SILENT_DB
		if player.playing:
			player.stop()
		return
	player.volume_db = maxf(linear_to_db(level), SILENT_DB) + AudioMix.cue_db(cue)
	# A held player reads as not playing: starting it here would undo the pause.
	if not player.playing and not player.stream_paused:
		player.play()


## Fades [param player] between two levels, replacing any fade already running on it, so a
## stale fade-out can never stop a track that has since started fading back in. A fade from or
## to silence follows the equal-power curve ([method AudioMix.crossfade_in]); a fade between two
## audible levels moves linearly in amplitude.
func _fade(player: AudioStreamPlayer, from_db: float, to_db: float, fade_time: float,
		stop_after: bool = false) -> void:
	_kill_fade(player)
	if fade_time <= 0.0 or not is_inside_tree():
		player.volume_db = to_db
		if stop_after:
			player.stop()
		return
	player.volume_db = from_db
	var from_amp := 0.0 if from_db <= SILENT_DB else db_to_linear(from_db)
	var to_amp := 0.0 if to_db <= SILENT_DB else db_to_linear(to_db)
	var tween := create_tween()
	tween.tween_method(_set_fade_level.bind(player, from_amp, to_amp), 0.0, 1.0, fade_time)
	if stop_after:
		tween.tween_callback(player.stop)
	_fades[player] = tween


## One step of [method _fade]: [param t] (0 to 1) of the way from [param from_amp] to
## [param to_amp] (linear amplitudes).
func _set_fade_level(t: float, player: AudioStreamPlayer, from_amp: float,
		to_amp: float) -> void:
	var amp: float
	if from_amp <= 0.0:
		amp = to_amp * AudioMix.crossfade_in(t)
	elif to_amp <= 0.0:
		amp = from_amp * AudioMix.crossfade_out(t)
	else:
		amp = lerpf(from_amp, to_amp, t)
	player.volume_db = maxf(linear_to_db(amp), SILENT_DB) if amp > 0.0 else SILENT_DB


func _kill_fade(target: Node) -> void:
	var running: Tween = _fades.get(target)
	if running != null:
		running.kill()
	_fades.erase(target)


func _reject(reason: String) -> void:
	rejected_requests += 1
	push_warning("AudioDirector: %s" % reason)
