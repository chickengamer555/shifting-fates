class_name GoldEndingLevel
extends EndingLevel
## The ending past level 8's gold portal (user 2026-11-29, "Ending 2 (gold)"). The player
## rides out into a black void and rolls to a stop, as in the white one ([EndingLevel]). The
## god speaks torn into the player (every god line has [member DialogueLine.torn_with] the
## player: the words keep jumping between the god's look and the player's), dialogue
## [code]ending_gold[/code]. When it has been read the rider fades off the screen (the pixel
## fade, gold motes) to a heart monitor's flat line ([member flatline_sound]). Still in the
## black, the mother and the doctor talk ([constant AFTER_DIALOGUE_ID]): the surgery failed.
## Then the void fades to nothing and the credits roll; the game is beaten.

const AFTER_DIALOGUE_ID := &"ending_gold_after"
const FLATLINE_DB := -8.0
const FLATLINE_BUS := &"SFX"

## The flat line under the rider's fade: two last beeps, then one long tone.
@export var flatline_sound: AudioStream = preload("res://Sfx/flatline.ogg")
## Seconds of empty black after the rider is gone before the mother speaks.
@export var after_fade_hold: float = 2.0
## Seconds the last of the void's light takes to go after the doctor's last line.
@export var close_fade_seconds: float = 3.0

## Plays [member flatline_sound].
var flatline: AudioStreamPlayer = null


func _ready() -> void:
	flatline = AudioStreamPlayer.new()
	flatline.name = "Flatline"
	flatline.stream = flatline_sound
	flatline.volume_db = FLATLINE_DB
	if AudioServer.get_bus_index(FLATLINE_BUS) >= 0:
		flatline.bus = FLATLINE_BUS
	add_child(flatline)
	super._ready()


func _handle_dialogue_event(_event: StringName) -> void:
	pass


func _handle_dialogue_finished() -> void:
	set_cutscene(true)
	match stage:
		Stage.VOID:
			_flat_line()
		Stage.HOSPITAL:
			_fade_out()


## The rider fades off the screen to the flat line, then the bedside talk in the black.
func _flat_line() -> void:
	_set_stage(Stage.WAKING)
	flatline.play()
	fade_rider()
	await get_tree().create_timer(rider_fade_seconds + after_fade_hold, false).timeout
	if dialogue_box != null:
		dialogue_box.orbs_visible = false
	_set_stage(Stage.HOSPITAL)
	play_dialogue(find_dialogue(AFTER_DIALOGUE_ID))


## The last of the light goes, then the credits.
func _fade_out() -> void:
	_set_stage(Stage.CLOSING)
	var tween := create_tween().set_parallel()
	tween.tween_property(_void_light, "light_energy", 0.0, close_fade_seconds)
	tween.tween_property(_void_environment, "ambient_light_energy", 0.0, close_fade_seconds)
	tween.tween_property(_void_environment, "background_color", Color.BLACK, close_fade_seconds)
	await tween.finished
	await get_tree().create_timer(credits_delay, false).timeout
	roll_credits()
