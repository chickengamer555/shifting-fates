extends Node
## Dev-only real-play bot: loads a real level scene the way the game does and plays it the
## way a person does, through real key, mouse button and mouse motion events
## ([method Input.parse_input_event]) only. Nothing on the skater is set directly.
##
## Run it through the harness (real rendering, real physics, invisible display):
## [codeblock]
## ./shoot.sh res://scenes/dev/play_bot.tscn <outdir> <frames> -- --scenario=<name> \
##     [--level=res://scenes/levels/level_1.tscn] [--launch=flat|ramp]
## [/codeblock]
## Scenarios: plain_ollie, ollie_turning, every flip and board trick by its id (kickflip,
## front_flip, front_kickflip, pop_shove_it, tre_flip... see [constant TRICK_KEYS]), every
## grab by its id (melon_grab, nosegrab, tailgrab... see [constant GRAB_KEYS]), spin, grind.
## [code]--launch=ramp[/code] takes off from the level's kicker.
## [br]Every skater, grind and score event is logged with the skater's state, to stdout and to
## [code]user://play_bot_<scenario>.log[/code]. The last line is
## [code]RESULT <scenario> PASS|FAIL <reasons>[/code].
## [br]Options: [code]--hold=w,a,d[/code] keys held through the run-up and jump (cruising,
## steering), [code]--order=q_first|dir_first[/code], [code]--trick-at=<s>[/code] after
## Space, [code]--jump-hold=<s>[/code] (spring jump), [code]--air-steer=a|d[/code],
## [code]--jumps=<n>[/code] in a row, [code]--approach=along|side|ground|far|over[/code] for
## the rail, [code]--counter=no[/code] (no balance input), [code]--hold-trick=yes[/code]
## (keep the trick keys held to the landing: hold-to-repeat), [code]--min-tricks=<n>[/code]
## (tricks the run must make), [code]--spin-input=mouse|keys[/code] (spin with Q + mouse or
## by holding A). For shots only: [code]--cam=side|front|game[/code] (a camera beside the
## rider) and [code]--slowmo=<time scale>[/code]. Scenario [code]look_up[/code]
## checks the camera can look up. Scenario [code]edge_grind[/code] grinds a sharp edge of the
## level art (no GrindRail): [code]--edge=cube[/code] ollies up beside the long cube beam and
## holds C onto its top edge, [code]--edge=ramp[/code] rolls up a ramp beside its side edge
## holding C and grinds up it to the lip. [code]--lose-balance=yes[/code] leans into the
## grind's balance bar instead of against it, so the rider loses the grind. Scenarios
## [code]slope_down[/code] (stands still on the art's ramp facing down it, no keys) and
## [code]slope_up[/code] (on the ramp facing up it, two hard pushes, then coasts) measure
## how gravity along the ramp speeds the board up or slows it ([member slope_feel]).
## Before any scenario the bot reads the level's opening dialogue through with Enter, as a
## player does ([code]--read-dialogue=no[/code] skips that and plays while it runs).
## The matrix mounts the bot too (unit PlayBot), setting the same options as properties.
## [br]Levels get a fresh GameState with everything unlocked and a save path of the bot's
## own, so the player's save is never read into it nor written.

## The tree's physics_frame, relayed ([method _relay_physics_frame]).
signal physics_ticked

const GAME_STATE := preload("res://autoload/game_state.gd")
const DEFAULT_LEVEL := "res://scenes/levels/level_1.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"
const BOT_SAVE_PATH := "user://play_bot_save.cfg"
## Physical keys, as bound in project.godot.
const KEY_PUSH := KEY_SHIFT
const KEY_JUMP := KEY_SPACE
const KEY_TRICK := KEY_Q
const KEY_GRIND := KEY_X
const KEY_GRAB_LEFT := KEY_CTRL
const KEY_GRAB_RIGHT := KEY_ALT
## Steering stops correcting inside this angle (radians).
const STEER_DEADBAND := 0.06
## Seconds a scenario may take before it gives up.
const SCENARIO_TIMEOUT := 40.0
## Scenario lip_launch: metres short of the lip Shift is let go (hands off over the lip).
const LIP_HANDS_OFF := 4.0
## Grind scenarios on a box edge: the least seconds Space is held (a spring jump).
const GRIND_SPRING_HOLD := 0.6
## Grind scenarios on a box edge: seconds ground before the rider jumps off.
const BOX_GRIND_SECONDS := 1.2
## Where each level's set pieces are (world space). Kicker approach runs start -> lip.
const SPOTS := {
	"res://scenes/levels/level_1.tscn": {
		"flat_start": Vector3(-2.0, 0.0, 50.0),
		"flat_run": Vector3(40.0, 0.0, 50.0),
		# 2026-11-29: the old tutorial kicker and low rail are gone (the course teaches on the
		# user's own art). The kicker run is the art "Ramp" (18 degrees, 9.4 m tall, x -8.2 to
		# 25.5), straight up its middle from the flat between it and "Ramp 2" (z 91.6 to
		# 110.7) to its lip at z 63.3.
		"kicker_start": Vector3(8.67, 0.0, 104.0),
		"kicker_lip": Vector3(8.67, 0.0, 63.0),
		# The grind runs ride the long beam's (art "Cube") top edge on its +x side (see
		# grind_box): from 12 m short of its far end (z 108) along it toward z 24.
		"rail_start": Vector3(-89.71, 0.0, 118.33),
		"rail_end": Vector3(-31.60, 0.0, 24.20),
		"grind_box": ^"Art/Objects/Cube",
		# The long cube beam (art "Cube", top edges at y 3): a line 0.9 m beside its +x side
		# face, run towards its z 24 end. The jump spot is two thirds of the way along.
		"cube_start": Vector3(-77.75, 0.0, 100.68),
		"cube_jump": Vector3(-64.62, 0.0, 79.40),
		# Art "Ramp" (rises towards -z to its lip at z 63): 1.2 m inside its x -8.2 side edge.
		"ramp_start": Vector3(-6.97, 0.0, 104.0),
		"ramp_jump": Vector3(-6.97, 0.0, 86.0),
		# On the art "Ramp" (an 18 degree wedge climbing towards -z from z 91.6 to its lip
		# at z 63), 6 m in from its side edge: where the slope scenarios stand.
		"slope_spot": Vector3(-2.0, 0.0, 82.0),
		# 2026-11-29 (the tutorial kicker is gone): straight up the middle of the art "Ramp"
		# (18 degrees, rising towards -z from its foot at z 91.6 to its 9.4 m lip at z 63.3)
		# and over its lip; Shift is let go LIP_HANDS_OFF m before it.
		"lip_start": Vector3(8.67, 0.0, 104.0),
		"lip_past": Vector3(8.67, 0.0, 40.0),
		"lip_at": Vector3(8.67, 9.42, 63.3),
		# Art "Sphere 3": a dome (radius 5.91, centre 2.33 m under the ground) whose foot meets
		# the ground at about 67 degrees. steep_start is a straight run-up 24 m off it.
		"dome_centre": Vector3(-28.93, 0.0, 80.32),
		"steep_start": Vector3(-28.93, 0.0, 56.32),
	},
	"res://scenes/levels/level_7.tscn": {
		# Ride check rough_boost: the way it faces once landed off the spawn (2026-11-29: the
		# re-exported spawn faces a 67 degree ramp 4 m ahead; +x is open flat for 40 m).
		"rough_facing": Vector3(1.0, 0.0, 0.0),
	},
	"res://scenes/main.tscn": {
		"flat_start": Vector3(0.0, 0.0, 10.0),
		"flat_run": Vector3(0.0, 0.0, 40.0),
		"kicker_start": Vector3(0.0, 0.0, 2.0),
		"kicker_lip": Vector3(0.0, 0.0, -22.0),
		"rail_start": Vector3(5.0, 0.0, 12.0),
		"rail_end": Vector3(5.0, 0.0, -18.0),
	},
}
const KEY_BOARD_TRICK := KEY_C
## Single-direction flips (Q + one key), played with the key order options.
const TRICK_KEYS := {
	"kickflip": KEY_A,
	"heelflip": KEY_D,
	"front_flip": KEY_W,
	"back_flip": KEY_S,
}
## Every other trick: the trick key and the direction keys pressed together.
const CHORD_TRICKS := {
	"front_kickflip": [KEY_Q, KEY_W, KEY_A],
	"front_heelflip": [KEY_Q, KEY_W, KEY_D],
	"back_kickflip": [KEY_Q, KEY_S, KEY_A],
	"back_heelflip": [KEY_Q, KEY_S, KEY_D],
	"pop_shove_it": [KEY_C],
	"fs_shove_it": [KEY_C, KEY_S],
	"shove_it_360": [KEY_C, KEY_W],
	"varial_kickflip": [KEY_C, KEY_A],
	"varial_heelflip": [KEY_C, KEY_D],
	"tre_flip": [KEY_C, KEY_W, KEY_A],
	"laser_flip": [KEY_C, KEY_W, KEY_D],
	"hardflip": [KEY_C, KEY_S, KEY_A],
	"inward_heelflip": [KEY_C, KEY_S, KEY_D],
}
## Grabs: the grab key, then an optional direction key held with it.
const GRAB_KEYS := {
	"melon_grab": [KEY_CTRL],
	"nosegrab": [KEY_CTRL, KEY_W],
	"method_grab": [KEY_CTRL, KEY_S],
	"mute_grab": [KEY_CTRL, KEY_A],
	"seatbelt_grab": [KEY_CTRL, KEY_D],
	"indy_grab": [KEY_ALT],
	"crail_grab": [KEY_ALT, KEY_W],
	"tailgrab": [KEY_ALT, KEY_S],
	"stalefish_grab": [KEY_ALT, KEY_A],
	"roast_beef_grab": [KEY_ALT, KEY_D],
}
## Mouse pixels per physics frame while spinning with Q + mouse.
const SPIN_MOUSE_STEP := 40.0

var scenario: String = "plain_ollie"
var level_path: String = DEFAULT_LEVEL
var launch: String = "flat"
## "place": the skater starts at the scenario's start spot (set once before any input, as a
## spawn does). "walk": it skates there from the level's own spawn.
var start_mode: String = "place"
## Keys a player keeps held through the run-up and the jump: "w" (cruising), "a" / "d"
## (steering). Comma separated.
var hold_keys: String = ""
## Trick key order: "q_first" (hold Q, tap the direction) or "dir_first" (hold the direction,
## tap Q).
var order: String = "q_first"
## Seconds after Space before the trick keys go down.
var trick_at: float = 0.12
## Seconds Space is held (longer = spring jump).
var jump_hold: float = 0.1
## "a" / "d": held from the jump to the landing (steering in the air).
var air_steer: String = ""
## Jumps in a row (each with the scenario's trick), for combo chaining.
var jumps: int = 1
## Grind run-up: "along" (from the rail's start), "side" (jump on from beside the rail's
## middle at an angle), "ground" (roll beside it on the ground holding C).
var approach: String = "along"
## Press A/D against the balance bar while grinding.
var counter_balance: bool = true
## Scenario edge_grind: which art edge, "cube" (the beam's top edge) or "ramp" (a side edge).
var edge: String = "cube"
## Seconds the edge grind is held before C is let go (rolls off clean).
var edge_hold: float = 3.0
## Keep the trick keys held until the landing (hold to repeat).
var hold_trick: bool = false
## Tricks the run must make (0: one per jump).
var min_tricks: int = 0
## Spin with "mouse" (Q + mouse) or "keys" (A held in the air).
var spin_input: String = "keys"
## Lean into the grind's balance bar (the way it already tips) instead of against it.
var lose_balance: bool = false
## Read the level's opening dialogue through (Enter) before the scenario starts.
var read_dialogue: bool = true
## False: the gods have not given the tricks yet (level 1 before its dialogue ends), so the
## run expects the trick keys to do nothing.
var tricks_given: bool = true
## Slope scenarios: the measured pull of the slope along the board over the pull real
## gravity has there (g sin a cos a for the floor's slope a, g the skater's own heavy
## gravity, [method Skater.body_gravity]), friction taken out. 1 = real gravity, 0 = the
## slope does nothing to the speed.
var slope_feel: float = 0.0
## Slope scenarios: the floor's slope (degrees) where it was measured.
var slope_degrees: float = 0.0
## Scenario steep_climb: the highest the board rode up the dome above the ground while
## still touching it (m), and the steepest floor it rode on (degrees).
var climb_height: float = 0.0
var climb_degrees: float = 0.0
## Scenario steep_climb: speed (m/s) as the board reached the dome's foot, and the height
## climbed over the height that speed buys against the skater's gravity (v^2 / 2g): 1 = all
## the run-up's momentum went into climbing, 0 = the slope stopped it dead.
var climb_entry_speed: float = 0.0
var climb_momentum_used: float = 0.0
## Scenario steep_climb: top speed of the run-up before letting go of Shift (m/s); 0 = no
## run-up at all (the lie-catcher), the board just stands there.
var climb_push_speed: float = 99.0
## Scenario steep_climb: the board rode right over the dome and down its far side.
var climb_cleared: bool = false
## Scenario steep_descent: take-offs while rolling down off the dome with no jump pressed,
## and the speed gained from the top to the foot (m/s).
var descent_takeoffs: int = 0
var descent_speed_gain: float = 0.0
## Scenario rough_ride: rides the level from its spawn over whatever ground is there, Shift
## pushes keeping about [member ride_speed], turning to each heading of [member ride_dirs]
## (degrees from the spawn heading, comma separated) for [member ride_leg] seconds each.
## No jump is pressed. It reads how smooth the ride was, on the ground only:
var ride_dirs: String = "0,60,150,250"
var ride_leg: float = 3.0
var ride_speed: float = 11.0
## Times the board lost the ground for a moment and came back without a take-off (a hop).
var ground_hops: int = 0
## Frames the speed dropped by more than 1 m/s in one frame on the ground (a snag).
var speed_snags: int = 0
## Frames the rider's tilt (rig up) jumped more than 3 degrees in one frame on the ground,
## and the biggest such jump (degrees).
var tilt_jumps: int = 0
var max_tilt_step: float = 0.0
## Frames the travel direction jumped more than 8 degrees in one frame on the ground.
var direction_jumps: int = 0
## Take-offs during the ride (none pressed) and physics frames ridden on the ground.
var ride_takeoffs: int = 0
var ride_frames: int = 0
## Physics frames on which the skater's last move slid against an [InvisibleBarrier] wall
## (any scenario).
var barrier_frames: int = 0
## Scenario lip_launch: rolls up level 1's tutorial kicker and over its lip at speed with NO
## jump pressed; the
## seconds in the air and the height reached above the lip. Scenario slope_ollie: an ollie
## while rolling down the art's 18 degree ramp; the height it pops.
var launch_air_time: float = 0.0
var launch_peak: float = 0.0
var ollie_peak: float = 0.0
## Grinds that ended with the rider thrown off (the balance bar tipped over).
var thrown_off_count: int = 0
## Physics frames the rig spent in its bail animation while judging.
var bail_anim_frames: int = 0
## Speed after the last grind ended over the speed on the rail just before (1 = all kept).
var grind_exit_speed_kept: float = 0.0
## Shots only: "side", "front" or "game" (the game's own camera).
var cam: String = "game"
## Shots only: engine time scale while the scenario runs (slow motion for frame grabs).
var slowmo: float = 1.0
## Spins landed (TrickCatalog spin ids) and the biggest one in degrees.
var spin_count: int:
	get:
		return _spins.size()
var best_spin_degrees: int = 0
## Average downward acceleration measured while airborne with no ability driving (m/s^2).
var air_gravity: float = 0.0
## Grabs started that were the scenario's own grab.
var grab_count: int:
	get:
		return _grabs.count(StringName(scenario))
## True when run as the main scene: the bot quits the game when its scenario ends.
var quit_when_done: bool = false
## Set when the scenario has been judged; [member problems] holds the reasons.
var finished: bool = false
var problems: PackedStringArray = []
## Read-outs for the matrix (PlayBot unit), valid once [member finished].
## How many reasons the judge found (0 = the run played as a player expects).
var problem_count: int:
	get:
		return problems.size()
## Times the scenario's own trick was performed.
var trick_count: int:
	get:
		return _tricks.count(StringName(scenario))
## Tricks performed that were not the one the keys asked for.
var wrong_trick_count: int:
	get:
		return _tricks.size() - trick_count
## Landings judged so far, and how many of them bailed.
var landing_count: int:
	get:
		return _landings.size()
var bail_count: int:
	get:
		return _landings.count(false)
## Grinds started.
var grind_count: int:
	get:
		return _count("grind_started")
## Grinds started on an edge of the level art (no GrindRail).
var edge_grind_count: int = 0
## Combos banked, how many of them clean, and their points in total.
var banked_count: int:
	get:
		return _banked.size()
var unclean_banked_count: int:
	get:
		return _banked_clean.count(false)
var banked_points: int:
	get:
		var total := 0
		for points in _banked:
			total += points
		return total
## Take-offs right after a grind ended that went up faster than the rail-end pop: a jump
## nobody pressed at that moment.
var surprise_hops: int = 0
## 3D render scale for the shots (llvmpipe renders slowly); physics is unaffected.
var render_scale: float = 0.35
## False until the controls are handed over: earlier events (the spawn drop) are not judged.
var _judging: bool = false
var level: Node = null
var skater: Skater = null
var score_keeper: ScoreKeeper = null
var progress: GAME_STATE = null
## Play on the level's real progress (only what its level number unlocks, its exit shut until
## earned), not the bot's unlock-everything GameState. Applied before the level is added
## (2026-11-29: set after, the level had already opened its exit for unlock_all).
var real_progress: bool = false

var _lines: PackedStringArray = []
var _held: Dictionary[Key, bool] = {}
var _time: float = 0.0
var _counts: Dictionary[String, int] = {}
var _landings: Array[bool] = []
var _tricks: Array[StringName] = []
var _spins: Array[StringName] = []
var _gravity_sum: float = 0.0
var _gravity_samples: int = 0
var _last_vy: float = NAN
var _shot_camera: Camera3D = null
var _grabs: Array[StringName] = []
var _banked: Array[int] = []
var _banked_clean: Array[bool] = []
var _grind_ends: Array[bool] = []
var _look_samples: Array[Dictionary] = []
var _grind_ended_at: float = -INF
var _rail_speed: float = 0.0
var _jump_time: float = 0.0
## Skater state at the end of the previous physics frame (before this frame's landing).
var _before: Dictionary = {}


func _ready() -> void:
	# The matrix may mount the bot under another unit (SlopeRide) and claim it first.
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "PlayBot")
	# Run as the main scene (shoot.sh): options from the command line, quit when done.
	# Mounted by the matrix instead: options come from the fixture, the run never quits.
	quit_when_done = get_tree().current_scene == self
	if quit_when_done:
		_read_args()
		get_viewport().scaling_3d_scale = render_scale
	progress = GAME_STATE.new()
	progress.name = "PlayBotProgress"
	progress.save_path = BOT_SAVE_PATH
	progress.appearance_path = ""
	progress.unlock_all = not real_progress
	add_child(progress)
	var scene := load(level_path) as PackedScene
	if scene == null:
		_log("ERROR cannot load %s" % level_path)
		_finish(["no level"])
		return
	level = scene.instantiate()
	var controller := level as LevelController
	if controller != null:
		controller.game_state = progress
		if real_progress:
			# Before the level enters the tree: it reads the progress in _ready (an exit
			# already earned starts open, 2026-11-29).
			progress.current_level = controller.level_number
	add_child(level)
	skater = _find(level, func(n: Node) -> bool: return n is Skater) as Skater
	score_keeper = _find(level, func(n: Node) -> bool: return n is ScoreKeeper) as ScoreKeeper
	if skater == null:
		_log("ERROR no skater in %s" % level_path)
		_finish(["no skater"])
		return
	_connect_events()
	_log("START scenario=%s level=%s launch=%s spawn=%s heading=%s" % [scenario, level_path,
		launch, _v(skater.global_position), _v(skater.heading)])
	_run.call_deferred()


func _enter_tree() -> void:
	if not get_tree().physics_frame.is_connected(_relay_physics_frame):
		get_tree().physics_frame.connect(_relay_physics_frame)


func _exit_tree() -> void:
	# Never leave a key held for whatever runs next (the matrix mounts units one by one).
	_release_all()
	if get_tree().physics_frame.is_connected(_relay_physics_frame):
		get_tree().physics_frame.disconnect(_relay_physics_frame)


## The tree's physics_frame, passed on: the bot's waits await this instead, so a bot freed
## mid-wait (the matrix ending a fixture) leaves its waits behind silently instead of
## resuming them on a freed instance.
func _relay_physics_frame() -> void:
	physics_ticked.emit()


func _physics_process(delta: float) -> void:
	_time += delta
	if skater != null:
		_measure_gravity(delta)
		_before = _snapshot()
		if skater.grind_ability.grinding:
			_rail_speed = skater.velocity.length()
		if _judging and skater.rig.anim_state == &"bail":
			bail_anim_frames += 1
		if _touching_barrier():
			barrier_frames += 1
		if OS.get_environment("BOT_TRACE") != "":
			print("TRACE %.3f grind=%s vy=%.2f charging=%s floor=%s air=%s space=%s" % [_time,
				skater.grind_ability.grinding, skater.velocity.y, skater.get("_charging"),
				skater.is_on_floor(), skater.is_airborne(), Input.is_action_pressed("jump")])


func _touching_barrier() -> bool:
	for i: int in skater.get_slide_collision_count():
		if skater.get_slide_collision(i).get_collider() is InvisibleBarrier:
			return true
	return false


func _read_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			scenario = arg.trim_prefix("--scenario=")
		elif arg.begins_with("--level="):
			level_path = arg.trim_prefix("--level=")
		elif arg.begins_with("--launch="):
			launch = arg.trim_prefix("--launch=")
		elif arg.begins_with("--start="):
			start_mode = arg.trim_prefix("--start=")
		elif arg.begins_with("--render-scale="):
			render_scale = float(arg.trim_prefix("--render-scale="))
		elif arg.begins_with("--hold="):
			hold_keys = arg.trim_prefix("--hold=")
		elif arg.begins_with("--order="):
			order = arg.trim_prefix("--order=")
		elif arg.begins_with("--trick-at="):
			trick_at = float(arg.trim_prefix("--trick-at="))
		elif arg.begins_with("--jump-hold="):
			jump_hold = float(arg.trim_prefix("--jump-hold="))
		elif arg.begins_with("--air-steer="):
			air_steer = arg.trim_prefix("--air-steer=")
		elif arg.begins_with("--jumps="):
			jumps = int(arg.trim_prefix("--jumps="))
		elif arg.begins_with("--approach="):
			approach = arg.trim_prefix("--approach=")
		elif arg.begins_with("--counter="):
			counter_balance = arg.trim_prefix("--counter=") != "no"
		elif arg.begins_with("--edge="):
			edge = arg.trim_prefix("--edge=")
		elif arg.begins_with("--edge-hold="):
			edge_hold = float(arg.trim_prefix("--edge-hold="))
		elif arg.begins_with("--hold-trick="):
			hold_trick = arg.trim_prefix("--hold-trick=") == "yes"
		elif arg.begins_with("--min-tricks="):
			min_tricks = int(arg.trim_prefix("--min-tricks="))
		elif arg.begins_with("--spin-input="):
			spin_input = arg.trim_prefix("--spin-input=")
		elif arg.begins_with("--lose-balance="):
			lose_balance = arg.trim_prefix("--lose-balance=") == "yes"
		elif arg.begins_with("--read-dialogue="):
			read_dialogue = arg.trim_prefix("--read-dialogue=") != "no"
		elif arg.begins_with("--tricks-given="):
			tricks_given = arg.trim_prefix("--tricks-given=") != "no"
		elif arg.begins_with("--ride-dirs="):
			ride_dirs = arg.trim_prefix("--ride-dirs=")
		elif arg.begins_with("--climb-push-speed="):
			climb_push_speed = float(arg.trim_prefix("--climb-push-speed="))
		elif arg.begins_with("--cam="):
			cam = arg.trim_prefix("--cam=")
		elif arg.begins_with("--slowmo="):
			slowmo = float(arg.trim_prefix("--slowmo="))


# --- input: real events only --------------------------------------------------------------

func _key(code: Key, pressed: bool) -> void:
	if bool(_held.get(code, false)) == pressed:
		return
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	# Modifier flags as a real keyboard reports them: the state of the other held keys.
	event.shift_pressed = bool(_held.get(KEY_SHIFT, false)) and code != KEY_SHIFT
	event.ctrl_pressed = bool(_held.get(KEY_CTRL, false)) and code != KEY_CTRL
	event.alt_pressed = bool(_held.get(KEY_ALT, false)) and code != KEY_ALT
	_held[code] = pressed
	Input.parse_input_event(event)


func _mouse_move(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	event.screen_relative = relative
	event.position = get_viewport().get_visible_rect().size * 0.5
	event.global_position = event.position
	Input.parse_input_event(event)


func _click() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = get_viewport().get_visible_rect().size * 0.5
		event.global_position = event.position
		Input.parse_input_event(event)


func _release_all() -> void:
	for code: Key in _held.keys():
		_key(code, false)


func _tap(code: Key, seconds: float = 0.08) -> void:
	_key(code, true)
	await _wait(seconds)
	_key(code, false)


func _wait(seconds: float) -> void:
	var end := _time + seconds
	while _time < end:
		await physics_ticked


func _until(condition: Callable, timeout: float) -> bool:
	var end := _time + timeout
	while _time < end:
		if bool(condition.call()):
			return true
		await physics_ticked
	return false


## Skates to [param target] with Shift pushes and A/D steering, like a player does.
## Holds speed near [param want_speed]. Returns true on arrival.
func _drive_to(target: Vector3, want_speed: float, radius: float = 2.0) -> bool:
	var end := _time + SCENARIO_TIMEOUT * 0.5
	while _time < end:
		var to := target - skater.global_position
		to.y = 0.0
		if to.length() < radius:
			_key(KEY_A, false)
			_key(KEY_D, false)
			return true
		_steer_toward(to.normalized())
		_key(KEY_PUSH, skater.speed < want_speed)
		await physics_ticked
	_key(KEY_A, false)
	_key(KEY_D, false)
	_key(KEY_PUSH, false)
	_log("WARN drive_to %s timed out at %s" % [_v(target), _v(skater.global_position)])
	return false


func _steer_toward(direction: Vector3) -> void:
	var angle := skater.heading.signed_angle_to(direction, Vector3.UP)
	_key(KEY_A, angle > STEER_DEADBAND)
	_key(KEY_D, angle < -STEER_DEADBAND)


## Waits for the level's opening dialogue to hand over the controls (Space advances it).
func _wait_for_controls() -> void:
	var end := _time + SCENARIO_TIMEOUT
	while _time < end and not skater.input_enabled:
		await _tap(KEY_SPACE, 0.05)
		await _wait(0.3)


# --- scenarios ------------------------------------------------------------------------------

func _run() -> void:
	await _wait(0.5)
	await _wait_for_controls()
	if read_dialogue:
		await _finish_dialogue()
	_log("CONTROLS input_enabled=%s mouse_mode=%d tricks_enabled=%s" % [skater.input_enabled,
		Input.mouse_mode, skater.get("tricks_enabled")])
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_click()
		await _wait(0.1)
		_log("CLICK mouse_mode=%d" % Input.mouse_mode)
	var spots: Dictionary = SPOTS.get(level_path, {})
	if start_mode == "place":
		_place_at_start(spots)
		await _wait(0.4)
	_judging = true
	_add_shot_camera()
	if scenario == "grind":
		await _scenario_grind(spots)
	elif scenario == "look_up":
		await _scenario_look_up()
	elif scenario == "edge_grind":
		await _scenario_edge_grind(spots)
	elif scenario in ["slope_down", "slope_up"]:
		await _scenario_slope(spots)
	elif scenario == "lip_launch":
		await _scenario_lip_launch(spots)
	elif scenario == "slope_ollie":
		await _scenario_slope_ollie(spots)
	elif scenario == "rough_ride":
		await _scenario_rough_ride()
	elif scenario == "steep_climb":
		await _scenario_steep_climb(spots)
	elif scenario == "steep_descent":
		await _scenario_steep_descent(spots)
	else:
		await _approach_launch(spots)
		for i in jumps:
			await _scenario_air()
			if i < jumps - 1:
				# Straight back up, as a player chaining jumps does.
				await _wait(0.2)
	await _wait(1.2)
	_release_all()
	Engine.time_scale = 1.0
	_finish(_judge())


## Setup only (no input): stands the skater at the scenario's first spot facing the next,
## the way a level spawn does, so the run fits in the shot's time budget.
func _place_at_start(spots: Dictionary) -> void:
	var keys := ["flat_start", "flat_run"]
	if scenario == "grind":
		keys = ["rail_start", "rail_end"]
	elif scenario == "edge_grind":
		keys = [edge + "_start", edge + "_jump"]
	elif launch == "ramp":
		keys = ["kicker_start", "kicker_lip"]
	if not spots.has(keys[0]):
		return
	var from: Vector3 = spots[keys[0]]
	var to: Vector3 = spots[keys[1]]
	skater.global_position = from + Vector3.UP * 0.1
	skater.set_heading(to - from)
	skater.camera_rig.snap_behind(skater.global_position, skater.heading)
	_log("SETUP placed at %s heading %s" % [_v(from), _v(skater.heading)])


func _place(at: Vector3, facing: Vector3) -> void:
	skater.global_position = at + Vector3.UP * 0.1
	skater.set_heading(facing)
	skater.camera_rig.snap_behind(skater.global_position, skater.heading)
	_log("SETUP placed at %s heading %s" % [_v(at), _v(skater.heading)])


## Keys from [member hold_keys] ("w", "a", "d").
func _held_habit_keys() -> Array[Key]:
	var keys: Array[Key] = []
	for part: String in hold_keys.split(",", false):
		match part.strip_edges().to_lower():
			"w":
				keys.append(KEY_W)
			"a":
				keys.append(KEY_A)
			"d":
				keys.append(KEY_D)
			"s":
				keys.append(KEY_S)
	return keys


## Gets rolling towards a take-off: flat ground, or up the kicker.
func _approach_launch(spots: Dictionary) -> void:
	var habits := _held_habit_keys()
	if habits.has(KEY_W):
		_key(KEY_W, true)
	if launch == "ramp" and spots.has("kicker_start"):
		await _drive_to(spots["kicker_start"] as Vector3, 6.0, 3.0)
		await _drive_to(spots["kicker_lip"] as Vector3, 11.0, 2.5)
	else:
		if spots.has("flat_start"):
			await _drive_to(spots["flat_start"] as Vector3, 6.0, 3.0)
		# Line up and push hard on the flat for two seconds, like "push 2s, jump".
		var run_to: Vector3 = spots.get("flat_run",
			skater.global_position + skater.heading * 30.0)
		var end := _time + 2.0
		while _time < end:
			var to := run_to - skater.global_position
			to.y = 0.0
			_steer_toward(to.normalized())
			_key(KEY_PUSH, true)
			await physics_ticked
		_key(KEY_PUSH, false)
	if scenario != "ollie_turning":
		_key(KEY_A, false)
		_key(KEY_D, false)
	# Steering keys held into the jump, as players do.
	for code in habits:
		_key(code, true)
	_log("RUNUP done pos=%s speed=%.2f held=%s" % [_v(skater.global_position), skater.speed,
		_held_now()])


func _scenario_air() -> void:
	var turning := scenario == "ollie_turning"
	if turning:
		# Steering into the jump and orbiting the camera with the mouse, as players do.
		_key(KEY_D, true)
		for i in 10:
			_mouse_move(Vector2(25.0, -4.0))
			await physics_ticked
	var landings_before := _count("landed")
	_jump_time = _time
	# Shots only: slow motion from the jump to just after the landing.
	Engine.time_scale = slowmo
	if launch != "ramp" or skater.is_on_floor() or landings_before > 0:
		await _tap(KEY_JUMP, jump_hold)
	if air_steer == "a":
		_key(KEY_A, true)
	elif air_steer == "d":
		_key(KEY_D, true)
	if TRICK_KEYS.has(scenario):
		await _wait(maxf(trick_at - jump_hold, 0.0))
		var direction: Key = TRICK_KEYS[scenario]
		_log("TRICK KEYS order=%s dir=%s held=%s airborne=%s air_time=%.2f" % [order,
			OS.get_keycode_string(direction), _held_now(), skater.is_airborne(), skater.air_time])
		if hold_trick:
			# Q and the direction held down until the landing: the trick repeats.
			_key(KEY_TRICK, true)
			_key(direction, true)
			await _until(func() -> bool: return _count("landed") > landings_before, 6.0)
			_key(KEY_TRICK, false)
			if not _held_habit_keys().has(direction):
				_key(direction, false)
		elif order == "dir_first":
			# A direction held, then Q tapped a moment later.
			_key(direction, false)
			await physics_ticked
			_key(direction, true)
			await _wait(0.05)
			await _tap(KEY_TRICK, 0.1)
			await _wait(0.1)
			if not _held_habit_keys().has(direction) and air_steer != OS.get_keycode_string(
					direction).to_lower():
				_key(direction, false)
		else:
			# Q held, then a direction tapped a moment later.
			_key(KEY_TRICK, true)
			await _wait(0.05)
			var was_held := bool(_held.get(direction, false))
			_key(direction, false)
			await physics_ticked
			await _tap(direction, 0.15)
			if was_held:
				_key(direction, true)
			_key(KEY_TRICK, false)
	elif CHORD_TRICKS.has(scenario):
		await _wait(maxf(trick_at - jump_hold, 0.0))
		var keys: Array = CHORD_TRICKS[scenario]
		_log("TRICK KEYS %s hold=%s airborne=%s air_time=%.2f" % [_names(keys), hold_trick,
			skater.is_airborne(), skater.air_time])
		for code: Key in keys:
			_key(code, true)
		if hold_trick:
			await _until(func() -> bool: return _count("landed") > landings_before, 6.0)
		else:
			await _wait(0.15)
		for code: Key in keys:
			_key(code, false)
	elif GRAB_KEYS.has(scenario):
		await _wait(0.15)
		var keys: Array = GRAB_KEYS[scenario]
		_log("GRAB KEYS %s" % _names(keys))
		for code: Key in keys:
			_key(code, true)
		await _wait(0.45)
		for code: Key in keys:
			_key(code, false)
	elif scenario == "spin":
		await _wait(0.1)
		_log("SPIN input=%s mouse_mode=%d" % [spin_input, Input.mouse_mode])
		if spin_input == "mouse":
			_key(KEY_TRICK, true)
			while _count("landed") == landings_before and _time < _jump_time + 6.0:
				_mouse_move(Vector2(-SPIN_MOUSE_STEP, 0.0))
				await physics_ticked
			_key(KEY_TRICK, false)
		else:
			_key(KEY_A, true)
			await _until(func() -> bool: return _count("landed") > landings_before, 6.0)
			_key(KEY_A, false)
	elif turning:
		for i in 12:
			_mouse_move(Vector2(-20.0, 3.0))
			await physics_ticked
	await _until(func() -> bool: return _count("landed") > landings_before, 4.0)
	if not is_equal_approx(slowmo, 1.0):
		# Shots only: keep the landing in slow motion too.
		await _wait(0.3)
		Engine.time_scale = 1.0
	if jumps == 1:
		await _settle()
	if turning:
		_key(KEY_D, false)
	if air_steer != "":
		_key(KEY_A, false)
		_key(KEY_D, false)


## Pushes the mouse up as far as it goes, standing and rolling, and checks the camera
## stays above the floor and off the skater while looking up.
func _scenario_look_up() -> void:
	for i in 40:
		_mouse_move(Vector2(0.0, -30.0))
		await physics_ticked
	for rolling: bool in [false, true]:
		_key(KEY_PUSH, rolling)
		await _wait(0.8)
		var cam := skater.camera
		var pitch := skater.camera_rig.spring_arm.rotation.x
		var floor_y := skater.global_position.y
		var to_pivot := cam.global_position.distance_to(skater.camera_rig.global_position)
		var clearance := _crosshair_clearance(cam)
		_look_samples.append({"pitch": pitch, "cam_above_floor": cam.global_position.y - floor_y,
			"arm": to_pivot, "looks_up": -cam.global_basis.z.y, "clearance": clearance})
		_log("LOOK rolling=%s pitch=%.2f cam_above_floor=%.2f arm=%.2f view_up=%.2f "
			% [rolling, pitch, cam.global_position.y - floor_y, to_pivot,
			-cam.global_basis.z.y] + "crosshair_clearance=%.2f" % clearance)
	_key(KEY_PUSH, false)


## Closest the screen-centre ray passes to the rider's body (feet to head: the height of
## the body's capsule), in m.
func _crosshair_clearance(cam: Camera3D) -> float:
	var forward := -cam.global_basis.z.normalized()
	var best := INF
	var capsule := skater.body_shape.shape as CapsuleShape3D
	var height := capsule.height if capsule != null else 1.8
	for i in 10:
		var point := skater.global_position + Vector3.UP * height * (0.11 + 0.1 * i)
		var along := maxf((point - cam.global_position).dot(forward), 0.0)
		best = minf(best, point.distance_to(cam.global_position + forward * along))
	return best


func _held_now() -> String:
	var names: PackedStringArray = []
	for code: Key in _held.keys():
		if bool(_held[code]):
			names.append(OS.get_keycode_string(code))
	return ",".join(names)


## The grind scenarios. On a level with a [GrindRail] near [code]rail_start[/code] they ride
## that rail; on level 1 (2026-11-29: no rail there since the old tutorial pieces went, the
## course teaches grinding on the user's long beam) they ride the top edge of the art box
## [code]grind_box[/code] on the side facing [code]rail_start[/code], with the course put on
## its grind lesson first (setup, as reaching that lesson does), so the grind takes the
## lesson's short fall the way a player's spring jump beside the beam does. Grinding is
## automatic (no grind key), so every approach jumps on: Space is held [member jump_hold] s
## (at least [constant GRIND_SPRING_HOLD] on a box edge, a spring jump: a full one rises about
## 4 m) and let go at the take-off spot.
func _scenario_grind(spots: Dictionary) -> void:
	if not spots.has("rail_start"):
		_log("ERROR no rail known in %s" % level_path)
		return
	var line := _grind_line(spots)
	if line.is_empty():
		_log("ERROR no GrindRail node or grind box in %s" % level_path)
		return
	var on_box := not bool(line["rail"])
	var start: Vector3 = line["start"]
	var along: Vector3 = line["along"]
	var side: Vector3 = line["side"]
	var length: float = line["length"]
	_log("RAIL %s from %s to %s length=%.1f approach=%s" % [line["name"], _v(start),
		_v(start + along * length), length, approach])
	if on_box:
		_course_on_grind_lesson()
	var hold := maxf(jump_hold, GRIND_SPRING_HOLD) if on_box else jump_hold
	var mid := start + along * (length * 0.5)
	mid.y = 0.0
	if approach == "over":
		# Setup only: stand 14 m out from the track's middle, facing it (square on to a rail;
		# 45 degrees across a box edge, since crossing an edge square on never grabs it).
		var facing := -side if not on_box else (along - side).normalized()
		_place(mid - facing * 14.0, facing)
		await _wait(0.4)
	elif approach == "far":
		_place(Vector3(start.x, 0.0, start.z) + side * 2.2 - along * 10.0, along)
		await _wait(0.4)
	else:
		await _drive_to(spots["rail_start"] as Vector3, 6.0, 2.0)
	# Where the take-off (or the C press, on the ground) happens, and which way to roll there.
	var jump_at := start - along * (4.0 if on_box else 1.5) + side * (0.3 if on_box else 0.0)
	var aim_along := along
	if approach == "side":
		# Angle in at ~30 degrees towards the track's first third, taking off beside it (1.2 m
		# from a rail; 2 m from a box edge, so the rising board clears the box's side).
		jump_at = start + along * (length * 0.3) + side * (2.0 if on_box else 1.2)
		aim_along = (along - side * 0.6).normalized()
	elif approach == "ground":
		jump_at = start + side * 0.8
	elif approach == "far":
		# Rolling parallel 2.2 m beside the track (eyeballing a thin rail from behind).
		jump_at = start + along * (length * 0.4) + side * 2.2
	elif approach == "over":
		# Towards the track's middle, taking off 1.6 m short of it to cross over it.
		aim_along = -side if not on_box else (along - side).normalized()
		jump_at = mid + Vector3(0.0, start.y, 0.0) - aim_along * (1.6 if not on_box else 2.4)
	jump_at.y = 0.0
	var jumps_on := approach not in ["ground", "far"] or on_box
	var end := _time + 10.0
	var lined_up := false
	var pressed := false
	while _time < end:
		var to := jump_at - skater.global_position
		to.y = 0.0
		if to.dot(aim_along) <= 0.0:
			break
		var aim := (to + aim_along * 2.0).normalized()
		if approach == "side" and not lined_up and to.length() > 6.0:
			aim = to.normalized()
		else:
			lined_up = true
		_steer_toward(aim)
		_key(KEY_PUSH, skater.speed < 8.0 and not pressed)
		# Charging the jump so it goes off at the take-off spot.
		if jumps_on and on_box and not pressed \
				and to.dot(aim_along) <= maxf(skater.speed, 1.0) * hold:
			pressed = true
			_key(KEY_PUSH, false)
			_key(KEY_JUMP, true)
		await physics_ticked
	_key(KEY_A, false)
	_key(KEY_D, false)
	_key(KEY_PUSH, false)
	_log("APPROACH pos=%s heading=%s speed=%.2f dist_to_rail=%.2f" % [
		_v(skater.global_position), _v(skater.heading), skater.speed,
		_line_distance(line, skater.global_position)])
	if on_box:
		_key(KEY_JUMP, false)
	elif jumps_on:
		await _tap(KEY_JUMP, hold)
	_key(KEY_GRIND, true)
	var started := await _until(func() -> bool: return _count("grind_started") > 0, 2.5)
	if started:
		var grind := skater.grind_ability
		var riding_velocity := skater.velocity
		# On a box edge (the level's bounds just past the beam's end) the rider jumps off after
		# BOX_GRIND_SECONDS, as players leave a long beam; a rail is ridden to its end.
		var until_end := _time + (BOX_GRIND_SECONDS if on_box and not lose_balance else 8.0)
		while _time < until_end and _count("grind_ended") == 0:
			riding_velocity = skater.velocity
			if lose_balance:
				# Leaning the way the bar already tips: it runs away and the rider is off.
				_key(KEY_D, grind.balance >= 0.0)
				_key(KEY_A, grind.balance < 0.0)
			elif counter_balance:
				# Lean against the bar: A when it tips right, D when it tips left.
				_key(KEY_A, grind.balance > 0.1)
				_key(KEY_D, grind.balance < -0.1)
			await physics_ticked
		_key(KEY_A, false)
		_key(KEY_D, false)
		if _count("grind_ended") == 0:
			# Jumping off, steering out away from the box (not straight back onto its edge).
			_key(KEY_JUMP, true)
			var off_end := _time + 0.6
			while _time < off_end:
				if _time > off_end - 0.52:
					_key(KEY_JUMP, false)
				_steer_toward(side)
				await physics_ticked
			_key(KEY_A, false)
			_key(KEY_D, false)
		elif on_box:
			await _credit_edge_launch(riding_velocity.y + grind.end_pop_speed)
	_key(KEY_GRIND, false)
	await _settle()


## The grind scenarios' track as a straight line: [code]start[/code] (on the track),
## [code]along[/code] (flat, the way it is ridden), [code]side[/code] (flat, out toward the
## approach side), [code]length[/code], [code]name[/code], [code]rail[/code] (a GrindRail,
## not a box edge). Empty when there is neither.
func _grind_line(spots: Dictionary) -> Dictionary:
	var near: Vector3 = spots["rail_start"]
	var rail := _nearest_rail(near)
	if rail != null and (not spots.has("grind_box") or rail.distance_to(near) < 20.0):
		var a := rail.position_at(0.0)
		var along := _flat_dir(rail.tangent_at(0.0))
		return {"start": a, "along": along, "side": along.cross(Vector3.UP).normalized(),
			"length": rail.length(), "name": rail.name, "rail": true}
	if not spots.has("grind_box"):
		return {}
	var body := level.get_node_or_null(spots["grind_box"] as NodePath) as Node3D
	if body == null:
		return {}
	var box: BoxShape3D = null
	for child: Node in body.get_children():
		var holder := child as CollisionShape3D
		if holder != null and holder.shape is BoxShape3D:
			box = holder.shape as BoxShape3D
	if box == null:
		return {}
	var basis := body.global_basis.orthonormalized()
	var half := box.size * 0.5
	var x := _flat_dir(basis.x)
	var out := _flat_dir(basis.z)
	var centre := body.global_position
	if (_flat_point(near) - _flat_point(centre)).dot(out) < 0.0:
		out = -out
	var along := x if (_flat_point(near) - _flat_point(centre)).dot(x) < 0.0 else -x
	var start := centre - along * half.x + out * half.z + Vector3.UP * half.y
	return {"start": start, "along": along, "side": out, "length": box.size.x,
		"name": body.name, "rail": false}


## Flat metres from [param point] to the track line [param line] (see [method _grind_line]).
func _line_distance(line: Dictionary, point: Vector3) -> float:
	var start: Vector3 = line["start"]
	var along: Vector3 = line["along"]
	var t := clampf((point - start).dot(along), 0.0, float(line["length"]))
	return _flat_point(point).distance_to(_flat_point(start + along * t))


## Setup: level 1's course put on its grind lesson (lines from the grind step on), as a
## player reaching it has it.
func _course_on_grind_lesson() -> void:
	var controller := level as LevelController
	if controller == null or controller.course == null:
		return
	var lines: Array[DialogueLine] = []
	var on := false
	var dialogue := controller.find_dialogue(&"level_1")
	if dialogue == null:
		return
	for line: DialogueLine in dialogue.lines:
		on = on or line.course_step == CourseProgress.GRIND
		if on and line.course_step != &"":
			lines.append(line)
	if not lines.is_empty():
		controller.course.start(lines)
		_log("SETUP course on its grind lesson (%d lessons)" % lines.size())


## Stands on the art's ramp ([code]slope_spot[/code], set down on its surface like a spawn)
## facing down it ([code]slope_down[/code]: no keys at all) or up it ([code]slope_up[/code]:
## Shift held for two hard pushes, then nothing), and measures over the next second how the
## speed along the board changes while it rolls on the slope. [member slope_feel] compares
## that with what real gravity does on that slope. It ends with an ollie, landed.
func _scenario_slope(spots: Dictionary) -> void:
	if not spots.has("slope_spot"):
		_log("ERROR no slope known in %s" % level_path)
		return
	var spot: Vector3 = spots["slope_spot"]
	var space := skater.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 60.0,
		spot + Vector3.DOWN * 60.0, skater.collision_mask, [skater.get_rid()])
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_log("ERROR no floor under the slope spot")
		return
	var normal := (hit["normal"] as Vector3).normalized()
	var downhill := Vector3(normal.x, 0.0, normal.z).normalized()
	var facing := downhill if scenario == "slope_down" else -downhill
	var surface := hit["position"] as Vector3
	_place(surface, facing)
	skater.global_position = surface + Vector3.UP * 0.05
	if scenario == "slope_up":
		_key(KEY_PUSH, true)
		await _wait(0.5)
		_key(KEY_PUSH, false)
	else:
		await _wait(0.2)
	var g := skater.body_gravity().length()
	var samples := 0
	var pull_sum := 0.0
	var angle_sum := 0.0
	var last := NAN
	var end := _time + 1.0
	while _time < end:
		await physics_ticked
		var along := skater.velocity.dot(skater.heading)
		if skater.is_on_floor() and not skater.is_airborne() and not is_nan(last):
			var n := skater.get_floor_normal()
			var angle := n.angle_to(Vector3.UP)
			var flat_n := Vector3(n.x, 0.0, n.z)
			# The pull real gravity has along the board: + down the slope the board faces.
			var expected := g * sin(angle) * cos(angle) * flat_n.normalized().dot(
				skater.heading) if not flat_n.is_zero_approx() else 0.0
			var friction := skater.rolling_friction * signf(along)
			var measured := (along - last) * Engine.physics_ticks_per_second + friction
			if absf(expected) > 0.5:
				pull_sum += measured / expected
				angle_sum += rad_to_deg(angle)
				samples += 1
		last = along
	if samples > 0:
		slope_feel = pull_sum / samples
		slope_degrees = angle_sum / samples
	_log("SLOPE %s degrees=%.1f feel=%.2f samples=%d speed=%.2f along=%.2f" % [scenario,
		slope_degrees, slope_feel, samples, skater.speed, skater.velocity.dot(skater.heading)])
	# An ollie to finish, as a player rolling on a ramp does.
	var landings_before := _count("landed")
	await _tap(KEY_JUMP, jump_hold)
	await _until(func() -> bool: return _count("landed") > landings_before, 4.0)
	await _settle()


func _scenario_lip_launch(spots: Dictionary) -> void:
	var start: Vector3 = spots["lip_start"]
	var past: Vector3 = spots["lip_past"]
	var lip: Vector3 = spots.get("lip_at", past)
	_place(start, past - start)
	await _wait(0.3)
	# Push up to speed on the flat and up the ramp, then hands off for the last
	# LIP_HANDS_OFF m and over the lip (2026-11-29: the 9.4 m art Ramp replaces the small
	# tutorial kicker, which a hands-off roll from its foot cleared).
	var line := (past - start).normalized()
	var flat_lip := Vector3(lip.x, 0.0, lip.z)
	var timeout := _time + 12.0
	while (flat_lip - _flat_point(skater.global_position)).dot(line) > LIP_HANDS_OFF \
			and _time < timeout and not skater.is_airborne():
		_key(KEY_PUSH, skater.speed < 12.0)
		var aim := start + line * ((skater.global_position - start).dot(line) + 6.0)
		_steer_toward(_flat_dir(aim - skater.global_position))
		await physics_ticked
	_key(KEY_PUSH, false)
	_key(KEY_A, false)
	_key(KEY_D, false)
	await _until(func() -> bool: return skater.is_airborne(), 3.0)
	var lip_speed := skater.speed
	if skater.is_airborne():
		await _until(func() -> bool: return not skater.is_airborne(), 4.0)
	launch_air_time = skater.last_air_time
	launch_peak = skater.air_peak_height
	_log("LIP air=%.2f peak=%.2f lip_speed=%.2f" % [launch_air_time, launch_peak, lip_speed])


static func _flat_dir(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


static func _flat_point(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _scenario_slope_ollie(spots: Dictionary) -> void:
	var spot: Vector3 = spots["slope_spot"]
	var space := skater.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 60.0,
		spot + Vector3.DOWN * 60.0, skater.collision_mask, [skater.get_rid()])
	var hit := space.intersect_ray(query)
	var normal := (hit["normal"] as Vector3).normalized()
	var downhill := Vector3(normal.x, 0.0, normal.z).normalized()
	# Start up the ramp, facing down it, so it is rolling fast down the slope at the ollie.
	_place((hit["position"] as Vector3) - downhill * 8.0 + Vector3.UP * 3.0, downhill)
	await _until(func() -> bool: return skater.is_on_floor(), 2.0)
	await _tap(KEY_PUSH, 0.05)
	await _wait(0.5)
	var landings_before := _count("landed")
	await _tap(KEY_JUMP, 0.08)
	await _until(func() -> bool: return _count("landed") > landings_before, 3.0)
	ollie_peak = skater.air_peak_height
	_log("SLOPE_OLLIE peak=%.2f air=%.2f" % [ollie_peak, skater.last_air_time])


func _scenario_rough_ride() -> void:
	var base := skater.heading
	var takeoffs_before := _count("took_off")
	var last_pos := skater.rig.global_position
	var last_v := Vector3.ZERO
	var last_up := skater.rig.global_basis.y.normalized()
	var was_floor := skater.is_on_floor()
	var hop := false
	for part in ride_dirs.split(","):
		var want := base.rotated(Vector3.UP, deg_to_rad(float(part)))
		var end := _time + ride_leg
		while _time < end:
			_steer_toward(want)
			_key(KEY_PUSH, skater.speed < ride_speed)
			await physics_ticked
			# The drawn rider's real motion this frame (what the player sees), not the
			# velocity Godot hands back after sliding (it drops the vertical part going
			# downhill only).
			var drawn := skater.rig.global_position
			var v := (drawn - last_pos) * Engine.physics_ticks_per_second
			last_pos = drawn
			var up := skater.rig.global_basis.y.normalized()
			var on_floor := skater.is_on_floor()
			if not skater.is_airborne():
				if was_floor and not on_floor:
					hop = true
				elif hop and on_floor:
					ground_hops += 1
					hop = false
				if on_floor and was_floor:
					ride_frames += 1
					if last_v.length() - v.length() > 1.0:
						speed_snags += 1
					var step := rad_to_deg(last_up.angle_to(up))
					if step > 3.0:
						tilt_jumps += 1
					max_tilt_step = maxf(max_tilt_step, step)
					if v.length() > 2.0 and last_v.length() > 2.0 \
							and rad_to_deg(last_v.angle_to(v)) > 8.0:
						direction_jumps += 1
			else:
				hop = false
			last_v = v
			last_up = up
			was_floor = on_floor
	_release_all()
	ride_takeoffs = _count("took_off") - takeoffs_before
	_log(("RIDE frames=%d hops=%d snags=%d tilt_jumps=%d max_tilt=%.1f dir_jumps=%d "
		+ "takeoffs=%d end=%s") % [
		ride_frames, ground_hops, speed_snags, tilt_jumps, max_tilt_step, direction_jumps,
		ride_takeoffs, _v(skater.global_position)])


## Run-up straight at the dome (Shift held to top speed), then hands off and lets the
## board ride up its steep foot on its momentum. Reads how high it got while touching it.
func _scenario_steep_climb(spots: Dictionary) -> void:
	if not spots.has("dome_centre"):
		_log("ERROR no dome known in %s" % level_path)
		return
	var centre: Vector3 = spots["dome_centre"]
	var start: Vector3 = spots["steep_start"]
	_place(start, centre - start)
	await _wait(0.3)
	var ground := skater.global_position.y
	var end := _time + 8.0
	var touched := false
	var entry_speed := 0.0
	while _time < end:
		var to := centre - skater.global_position
		to.y = 0.0
		_key(KEY_PUSH, to.length() > 12.0 and skater.speed < climb_push_speed)
		await physics_ticked
		if not touched:
			entry_speed = skater.velocity.length()
		if skater.is_on_floor() and not skater.is_airborne():
			var degrees := rad_to_deg(skater.get_floor_normal().angle_to(Vector3.UP))
			if degrees > 30.0:
				if not touched:
					climb_entry_speed = entry_speed
				touched = true
				climb_degrees = maxf(climb_degrees, degrees)
				climb_height = maxf(climb_height, skater.global_position.y - ground)
		if touched and skater.velocity.y < -0.5 and skater.global_position.y - ground < 0.3:
			break
	_key(KEY_PUSH, false)
	climb_cleared = (skater.global_position - start).dot((centre - start).normalized()) \
			> start.distance_to(centre) + 4.0
	var g := skater.body_gravity().length() * skater.slope_gravity_scale \
			* skater.uphill_gravity_scale
	if climb_entry_speed > 0.5:
		climb_momentum_used = climb_height / (climb_entry_speed * climb_entry_speed / (2.0 * g))
	_log("CLIMB height=%.2f degrees=%.1f entry=%.2f used=%.2f cleared=%s speed=%.2f at=%s" % [
		climb_height, climb_degrees, climb_entry_speed, climb_momentum_used, climb_cleared,
		skater.speed, _v(skater.global_position)])


## Stands on top of the dome facing out, one push, then no keys: the board rolls down its
## curved side to the ground. Counts take-offs on the way (none pressed) and the speed gained.
func _scenario_steep_descent(spots: Dictionary) -> void:
	if not spots.has("dome_centre"):
		_log("ERROR no dome known in %s" % level_path)
		return
	var centre: Vector3 = spots["dome_centre"]
	var space := skater.get_world_3d().direct_space_state
	var top := centre + Vector3(0.0, 0.0, -0.6)
	var query := PhysicsRayQueryParameters3D.create(top + Vector3.UP * 30.0,
		top + Vector3.DOWN * 30.0, skater.collision_mask, [skater.get_rid()])
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_log("ERROR no dome top")
		return
	_place(hit["position"] as Vector3, Vector3.FORWARD)
	skater.global_position = (hit["position"] as Vector3) + Vector3.UP * 0.05
	await _wait(0.3)
	var takeoffs_before := _count("took_off")
	var top_speed := skater.velocity.length()
	await _tap(KEY_PUSH, 0.05)
	var best := 0.0
	var end := _time + 3.0
	while _time < end:
		await physics_ticked
		var to := skater.global_position - centre
		to.y = 0.0
		best = maxf(best, skater.velocity.length())
		if to.length() > 9.0:
			break
	descent_takeoffs = _count("took_off") - takeoffs_before
	descent_speed_gain = best - top_speed
	_log("DESCENT takeoffs=%d gain=%.2f speed=%.2f at=%s" % [descent_takeoffs,
		descent_speed_gain, skater.speed, _v(skater.global_position)])


## Rolls along the line from the edge's start spot to its jump spot (pushing to about 8 m/s),
## then: "cube" ollies at the jump spot and holds C, "ramp" holds C from the jump spot on
## (already rolling up the ramp beside its side edge). Rides the edge, countering the
## balance with A/D, for [member edge_hold] seconds and lets go of C.
func _scenario_edge_grind(spots: Dictionary) -> void:
	if not spots.has(edge + "_start"):
		_log("ERROR no %s edge known in %s" % [edge, level_path])
		return
	await _finish_dialogue()
	var from: Vector3 = spots[edge + "_start"]
	var jump_at: Vector3 = spots[edge + "_jump"]
	var along := Vector3(jump_at.x - from.x, 0.0, jump_at.z - from.z).normalized()
	var end := _time + 12.0
	while _time < end:
		var to := jump_at - skater.global_position
		to.y = 0.0
		if to.dot(along) <= 0.0:
			break
		# Hold the line: aim a little ahead along it, back onto it if drifted off.
		var off_line := to - along * to.dot(along)
		_steer_toward((along * 4.0 + off_line).normalized())
		_key(KEY_PUSH, skater.speed < 8.0)
		await physics_ticked
	_key(KEY_A, false)
	_key(KEY_D, false)
	_key(KEY_PUSH, false)
	_log("APPROACH edge=%s pos=%s heading=%s speed=%.2f" % [edge, _v(skater.global_position),
		_v(skater.heading), skater.speed])
	if edge == "cube":
		await _tap(KEY_JUMP, jump_hold)
	_key(KEY_GRIND, true)
	var started := await _until(func() -> bool: return _count("grind_started") > 0, 2.5)
	if started:
		var grind := skater.grind_ability
		_log("EDGE %s from %s to %s length=%.1f loop=%s" % [grind.track.label(),
			_v(grind.track.position_at(0.0)), _v(grind.track.position_at(grind.track.length())),
			grind.track.length(), grind.track.is_loop()])
		var until_end := _time + edge_hold
		var next_sample := _time
		var riding_velocity := skater.velocity
		while _time < until_end and _count("grind_ended") == 0:
			riding_velocity = skater.velocity
			if counter_balance:
				# Lean against the needle: A when it tips right, D when it tips left.
				_key(KEY_A, grind.balance > 0.1)
				_key(KEY_D, grind.balance < -0.1)
			if _time >= next_sample:
				next_sample = _time + 0.5
				_log("RIDE pos=%s balance=%.2f on_edge=%s" % [_v(skater.global_position),
					grind.balance, grind.on_edge])
			await physics_ticked
		_key(KEY_A, false)
		_key(KEY_D, false)
		await _credit_edge_launch(riding_velocity.y + grind.end_pop_speed)
	_key(KEY_GRIND, false)
	await _settle()


## Leaving the top of an edge that climbs carries its climb: a take-off right after the
## grind going up no faster than [param allowed] (the edge's own climb plus the end pop) is
## the edge launching the rider, not a jump nobody pressed.
func _credit_edge_launch(allowed: float) -> void:
	var take_offs := _count("took_off")
	var end := _time + 0.3
	while _time < end and _count("took_off") == take_offs:
		await physics_ticked
	if _count("took_off") > take_offs and surprise_hops > 0 \
			and skater.velocity.y <= allowed + 0.05:
		surprise_hops -= 1
		_log("EDGE LAUNCH vel_y=%.2f within climb + pop %.2f" % [skater.velocity.y, allowed])


## Reads through the level's opening dialogue with Enter, as a player does, until the HUD
## (hidden while the dialogue plays) is back on screen.
func _finish_dialogue() -> void:
	var controller := level as LevelController
	if controller == null or controller.hud == null:
		return
	var end := _time + SCENARIO_TIMEOUT * 0.5
	while _time < end and not controller.hud.visible:
		await _tap(KEY_SPACE, 0.05)
		await _wait(0.15)
	_log("DIALOGUE done hud_visible=%s" % controller.hud.visible)


## Waits until the skater has been rolling on the floor for a moment (past any take-off
## grace), so a hop off the rail end is landed before judging.
func _settle() -> void:
	var grounded_for := 0.0
	var end := _time + 4.0
	while _time < end and grounded_for < 0.3:
		await physics_ticked
		grounded_for = grounded_for + 1.0 / 60.0 if skater.is_on_floor() else 0.0


func _nearest_rail(near: Vector3) -> GrindRail:
	var best: GrindRail = null
	var best_distance := INF
	for node: Node in get_tree().get_nodes_in_group(GrindRail.GROUP):
		var rail := node as GrindRail
		if rail == null:
			continue
		var distance := rail.distance_to(near)
		if distance < best_distance:
			best = rail
			best_distance = distance
	return best


# --- judging --------------------------------------------------------------------------------

func _judge() -> PackedStringArray:
	var found: PackedStringArray = []
	if scenario == "look_up":
		for sample in _look_samples:
			if float(sample["looks_up"]) < 0.7:
				found.append("camera can't look up (view up %.2f)" % float(sample["looks_up"]))
			if float(sample["cam_above_floor"]) < -0.01:
				found.append("camera under the floor")
			if float(sample["clearance"]) < 0.35:
				found.append("rider covers the crosshair (%.2f m)" % float(sample["clearance"]))
		return found
	if scenario == "steep_climb":
		if climb_height < 1.5:
			found.append("rode only %.2f m up the dome's %.0f degree foot" % [climb_height,
				climb_degrees])
		if climb_momentum_used < 0.6 and not climb_cleared:
			found.append("climbed with %.0f%% of the run-up's momentum" % [
				climb_momentum_used * 100.0])
		return found
	if scenario == "rough_ride":
		if ground_hops > 2:
			found.append("the board hopped off the ground %d times" % ground_hops)
		if max_tilt_step > 12.0:
			found.append("the rider's tilt jumped %.1f degrees in one frame" % max_tilt_step)
		return found
	if scenario == "steep_descent":
		if descent_takeoffs > 0:
			found.append("left the ground %d time(s) rolling down the dome" % descent_takeoffs)
		if descent_speed_gain < 3.0:
			found.append("gained only %.2f m/s rolling down the dome" % descent_speed_gain)
		return found
	if scenario == "slope_up":
		# Rolling up costs much less (Skater.uphill_gravity_scale; user 2026-11-27: "the slow
		# down going up stuff needs to be much less harsh").
		if slope_feel < 0.25 or slope_feel > 0.5:
			found.append("slope pull %.2f of real gravity rolling up a %.1f degree slope" % [
				slope_feel, slope_degrees])
		return found
	if scenario in ["slope_down", "slope_up"]:
		if slope_feel < 0.7 or slope_feel > 1.6:
			found.append("slope pull %.2f of real gravity on a %.1f degree slope" % [slope_feel,
				slope_degrees])
		return found
	if lose_balance and scenario == "grind":
		if thrown_off_count == 0:
			found.append("never lost the grind")
		if bail_anim_frames > 0:
			found.append("losing the grind played the bail (%d frames)" % bail_anim_frames)
		if grind_exit_speed_kept < 0.7:
			found.append("losing the grind kept only %.0f%% of the speed" % [
				grind_exit_speed_kept * 100.0])
	if scenario == "edge_grind":
		if edge_grind_count == 0:
			found.append("no grind started on an edge of the art")
		elif _grind_ends.is_empty() or not _grind_ends[0]:
			found.append("edge grind did not end clean")
		if _banked.is_empty():
			found.append("edge grind scored nothing")
	elif scenario == "grind":
		if _count("grind_started") == 0:
			found.append("no grind started")
		elif _grind_ends.is_empty() or not _grind_ends[0]:
			found.append("grind did not end clean")
		if _banked.is_empty():
			found.append("grind scored nothing")
	else:
		if _count("took_off") == 0:
			found.append("never took off")
		var is_trick := TRICK_KEYS.has(scenario) or CHORD_TRICKS.has(scenario)
		var wanted := maxi(jumps, min_tricks)
		if not tricks_given:
			if not _tricks.is_empty() or not _grabs.is_empty():
				found.append("tricks before the gods gave them: %s %s" % [_tricks, _grabs])
			is_trick = false
		elif is_trick and trick_count < wanted:
			found.append("trick %s not performed %d times (got %s)" % [scenario, wanted,
				_tricks])
		if GRAB_KEYS.has(scenario) and grab_count == 0:
			found.append("no %s (grabs %s)" % [scenario, _grabs])
		if scenario == "spin" and spin_count == 0:
			found.append("no spin landed")
		if (is_trick or GRAB_KEYS.has(scenario) or scenario == "spin") and _banked.is_empty():
			found.append("scored nothing")
	if _landings.is_empty():
		found.append("never landed")
	elif _landings.has(false):
		found.append("bailed: landings %s" % [_landings])
	if _banked_clean.has(false):
		found.append("combo failed")
	if surprise_hops > 0:
		found.append("%d jump(s) nobody pressed after the rail" % surprise_hops)
	return found


func _finish(found: PackedStringArray) -> void:
	problems = found
	finished = true
	var verdict := "PASS" if problems.is_empty() else "FAIL " + "; ".join(problems)
	_log("RESULT %s %s %s" % [scenario, launch, verdict])
	var file := FileAccess.open("user://play_bot_%s.log" % scenario, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_lines) + "\n")
		file.close()
	if quit_when_done:
		get_tree().quit.call_deferred()


# --- event log ------------------------------------------------------------------------------

func _connect_events() -> void:
	skater.took_off.connect(_on_skater_took_off)
	skater.landed.connect(_on_skater_landed)
	skater.trick_performed.connect(_on_skater_trick_performed)
	if skater.has_signal(&"spin_landed"):
		skater.connect(&"spin_landed", _on_skater_spin_landed)
	skater.grab_started.connect(_on_skater_grab_started)
	skater.grab_ended.connect(_on_skater_grab_ended)
	skater.grind_ability.grind_started.connect(_on_grind_started)
	skater.grind_ability.grind_ended.connect(_on_grind_ended)
	if skater.grind_ability.has_signal(&"thrown_off"):
		skater.grind_ability.connect(&"thrown_off", _on_grind_thrown_off)
	if skater.grind_ability.has_signal(&"bailed"):
		skater.grind_ability.connect(&"bailed", _on_grind_thrown_off)
	if score_keeper != null:
		score_keeper.combo_banked.connect(_on_combo_banked)


func _snapshot() -> Dictionary:
	var horizontal := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	var angle := 0.0
	if horizontal.length() > 0.01:
		angle = rad_to_deg(skater.heading.angle_to(horizontal))
	return {
		"pos": _v(skater.global_position),
		"heading_vs_velocity_deg": snappedf(angle, 0.1),
		"speed": snappedf(skater.speed, 0.01),
		"trick": skater.current_trick,
		"trick_progress": snappedf(skater.trick_progress(), 0.01),
		"board_up": _v(skater.rig.board.global_basis.y.normalized()),
		"anim": skater.rig.anim_state,
		"on_floor": skater.is_on_floor(),
		"floor_normal": _v(skater.get_floor_normal()),
		"airborne": skater.is_airborne(),
	}


func _count(event_name: String) -> int:
	return int(_counts.get(event_name, 0))


func _event(event_name: String, detail: String) -> void:
	if not _judging:
		_log("PRE %s %s" % [event_name, detail])
		return
	_counts[event_name] = _count(event_name) + 1
	_log("EVENT %s %s" % [event_name, detail])


func _log(line: String) -> void:
	var stamped := "[play_bot %6.2fs f%d] %s" % [_time, Engine.get_frames_drawn(), line]
	_lines.append(stamped)
	print(stamped)


func _on_skater_took_off() -> void:
	var since_grind := _time - _grind_ended_at
	if _judging and since_grind < 0.3 and skater.velocity.y > skater.grind_ability.end_pop_speed:
		surprise_hops += 1
	_event("took_off", "pos=%s speed=%.2f vel_y=%.2f" % [_v(skater.global_position),
		skater.speed, skater.velocity.y])


func _on_skater_landed(clean: bool) -> void:
	if _judging:
		_landings.append(clean)
	_event("landed", "clean=%s air=%.2fs now=%s before=%s" % [clean, skater.last_air_time,
		_snapshot(), _before])


func _on_skater_trick_performed(trick_id: StringName) -> void:
	if _judging:
		_tricks.append(trick_id)
	_event("trick_performed", "%s air_time=%.2f" % [trick_id, skater.air_time])


func _on_skater_spin_landed(spin_id: StringName) -> void:
	if _judging:
		_spins.append(spin_id)
		var degrees := int(String(spin_id).get_slice("_", 1))
		best_spin_degrees = maxi(best_spin_degrees, degrees)
	_event("spin_landed", String(spin_id))


func _on_skater_grab_started(grab_id: StringName) -> void:
	_grabs.append(grab_id)
	_event("grab_started", String(grab_id))


func _on_skater_grab_ended(grab_id: StringName) -> void:
	_event("grab_ended", String(grab_id))


func _on_grind_started(rail: GrindRail) -> void:
	var track := skater.grind_ability.track
	var what := String(rail.name) if rail != null \
		else (track.label() if track != null else "slide")
	if rail == null and track != null and _judging:
		edge_grind_count += 1
	_event("grind_started", "%s at %s" % [what, _v(skater.global_position)])


func _on_grind_ended(clean: bool) -> void:
	_grind_ended_at = _time
	if _rail_speed > 0.0:
		grind_exit_speed_kept = skater.velocity.length() / _rail_speed
	if _judging:
		_grind_ends.append(clean)
	_event("grind_ended", "clean=%s at %s" % [clean, _v(skater.global_position)])


func _on_grind_thrown_off() -> void:
	if _judging:
		thrown_off_count += 1
	_event("grind_thrown_off", "balance bar tipped")


func _on_combo_banked(points: int, clean: bool) -> void:
	if _judging:
		_banked.append(points)
		_banked_clean.append(clean)
	_event("combo_banked", "points=%d clean=%s score=%d" % [points, clean, score_keeper.score])


## Downward acceleration while airborne on the skater's own movement: the change in
## vertical speed per second between two airborne frames with no ability driving.
func _measure_gravity(delta: float) -> void:
	var free_fall := _judging and skater.is_airborne() and not skater.is_on_floor()
	for ability: Node in [skater.grapple_ability, skater.rocket_boost, skater.shift_phase,
			skater.grind_ability]:
		var driving := ability as SkaterAbility
		if driving != null and driving.enabled and driving.is_controlling_movement():
			free_fall = false
	if free_fall and not is_nan(_last_vy) and delta > 0.0:
		_gravity_sum += (_last_vy - skater.velocity.y) / delta
		_gravity_samples += 1
		air_gravity = _gravity_sum / _gravity_samples
	_last_vy = skater.velocity.y if free_fall else NAN


## Shots only: a camera beside or in front of the rider, so tricks read side-on.
func _add_shot_camera() -> void:
	if cam == "game" or not quit_when_done:
		return
	_shot_camera = Camera3D.new()
	_shot_camera.fov = 50.0
	add_child(_shot_camera)
	_shot_camera.current = true
	_place_shot_camera()


func _process(_delta: float) -> void:
	if _shot_camera != null and skater != null:
		_place_shot_camera()


func _place_shot_camera() -> void:
	var side := skater.heading.cross(Vector3.UP).normalized()
	var offset := side * 3.6 + Vector3.UP * 0.9
	if cam == "front":
		offset = skater.heading * 3.6 + side * 1.2 + Vector3.UP * 0.9
	elif cam == "back":
		offset = -skater.heading * 3.6 + Vector3.UP * 1.3
	var focus := skater.global_position + Vector3.UP * 0.9
	_shot_camera.global_position = focus + offset
	_shot_camera.look_at(focus)


static func _names(keys: Array) -> String:
	var names: PackedStringArray = []
	for code: Key in keys:
		names.append(OS.get_keycode_string(code))
	return "+".join(names)


static func _find(node: Node, matches: Callable) -> Node:
	for child: Node in node.get_children():
		if bool(matches.call(child)):
			return child
		var found := _find(child, matches)
		if found != null:
			return found
	return null


static func _v(value: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [value.x, value.y, value.z]
