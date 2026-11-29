extends Node
## Dev preview of the [HospitalInterlude] for screenshots (harness/shoot.sh): the real game
## flow on a throwaway save at level 2 rides into level 3 at speed, and the hospital dialogue
## moves on by itself [member read_seconds] after each line has fully shown.
## User args: [code]--read=<seconds>[/code].

const SCENE := preload("res://scenes/game.tscn")
const GAME_STATE := preload("res://autoload/game_state.gd")
const SAVE_PATH := "user://hospital_preview.cfg"
const LEVEL_2 := "res://scenes/levels/level_2.tscn"
const LEVEL_3 := "res://scenes/levels/level_3.tscn"
const RIDE_SPEED := 14.0
const LIFT := 5.0

@export var read_seconds: float = 1.6

var _flow: GameFlow = null
var _rode: bool = false
var _box: DialogueBox = null
var _read_left: float = -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--read="):
			read_seconds = float(arg.get_slice("=", 1))
	_flow = SCENE.instantiate() as GameFlow
	_flow.warm_shaders = false
	var state: GAME_STATE = GAME_STATE.new()
	state.save_path = SAVE_PATH
	state.current_level = 2
	_flow.add_child(state)
	_flow.game_state = state
	_flow.fade_seconds = 0.0
	add_child(_flow)
	_flow.play_level.call_deferred(2)


func _process(delta: float) -> void:
	var ride := _flow.get_node(^"LevelRide") as LevelRide
	var level := _flow.current_screen as LevelController
	if not _rode and level != null and level.scene_file_path == LEVEL_2 \
			and ride.has_level(LEVEL_3):
		_rode = true
		level.skater.set_speed(RIDE_SPEED)
		level.skater.velocity = level.skater.heading * RIDE_SPEED + Vector3.UP * LIFT
		level.skater.carry_flight(level.skater.velocity)
		level.open_portal(true)
		level.call(&"_leave_through", level.portal)
	var interlude := _flow.hospital
	if interlude == null or interlude.phase != HospitalInterlude.Phase.HOSPITAL:
		return
	if _box == null:
		_box = interlude.dialogue_box
		_box.line_revealed.connect(func(_line: DialogueLine) -> void: _read_left = read_seconds)
	if _read_left >= 0.0:
		_read_left -= delta
		if _read_left < 0.0:
			_box.advance()
