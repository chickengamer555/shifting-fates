class_name CrossroadsLevel
extends LevelController
## Level 8 (user 2026-11-29): the last choice. The player starts at the first of the gold
## torii gates and has to ride through every one of them (walls run along both rows of
## pillars, [code]GateWalls[/code]). Riding out past the last gate (across [member gates_end_path])
## plays [member gates_dialogue_id], and then the two exits open: the black portal on the
## black leg ([member LevelController.portal]: the white void, the hospital, the credits) and
## the gold portal on the gold leg ([member LevelController.exit_scenes]: the black void, the
## ascension, the credits).
## [br]The choice is made once per save (user: "even if you go into complete mode you cant
## choose the portal its a one time thing"): riding through one records it
## ([constant GameState.SCENE_ENDING_BLACK] / [constant GameState.SCENE_ENDING_GOLD], saved),
## and from then on only that portal ever opens here, game beaten or not. A New Game clears
## it.

## Farther than this (m) in one physics step is being put somewhere, not riding.
const MAX_STEP := 10.0

## Fired when the gods' words past the gates start.
signal gates_talk_started

## The marker past the last gate: the rider is out of the gates once ahead of it (its -Z).
@export var gates_end_path: NodePath = ^"GatesEnd"
## Said once the rider is out of the gates, while the ending is still to choose.
@export var gates_dialogue_id: StringName = &"level_8_gates"
## The gold portal (also named in [member LevelController.exit_scenes]).
@export var gold_portal_path: NodePath = ^"GoldPortal"
## Keep the engine's fog off here. The art draws its own mist (Chickbry's look ignores the
## engine fog); the engine's height fog (dense below 87 m) only washed the portals, the walls'
## dots and the rider to white, so the two portals could not be told apart a few metres off.
@export var engine_fog: bool = false

## The rider has come out of the gates on this visit.
var gates_passed: bool = false
## The gods' words past the gates are on screen.
var gates_talking: bool = false

var _gates_end: Node3D = null
## The rider was behind [member gates_end_path] last step (null before the first look).
var _was_behind: Variant = null
var _was_at: Vector3 = Vector3.ZERO
var _gold: Portal = null


func _enter_tree() -> void:
	# 37 gold legs re-drawing the level six times each every second made it lag (MirrorCalm).
	MirrorCalm.apply(self)
	super._enter_tree()


func _ready() -> void:
	_gates_end = get_node_or_null(gates_end_path) as Node3D
	_gold = get_node_or_null(gold_portal_path) as Portal
	var world := get_node_or_null(^"Art/WorldEnvironment") as WorldEnvironment
	if world != null and world.environment != null and not engine_fog:
		world.environment = world.environment.duplicate() as Environment
		world.environment.fog_enabled = false
	super._ready()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if gates_passed or dormant or skater == null or _gates_end == null:
		return
	# Coming out: crossing the line from behind it. Put down ahead of it (a test moving the
	# rider to the exits) is not riding out of the gates.
	var at := skater.global_position
	var behind := not past_gates(at)
	if _was_behind == true and not behind and at.distance_to(_was_at) < MAX_STEP:
		_on_gates_passed()
	_was_behind = behind
	_was_at = at


## True when [param point] is ahead of [member gates_end_path] (out of the gates).
func past_gates(point: Vector3) -> bool:
	return (_gates_end.global_transform.affine_inverse() * point).z < 0.0


## The ending already chosen in this save ([constant GameState.SCENE_ENDING_BLACK] or
## [constant GameState.SCENE_ENDING_GOLD]), or empty.
func chosen_ending() -> StringName:
	if game_state.has_seen_scene(GAME_STATE.SCENE_ENDING_GOLD):
		return GAME_STATE.SCENE_ENDING_GOLD
	if game_state.has_seen_scene(GAME_STATE.SCENE_ENDING_BLACK):
		return GAME_STATE.SCENE_ENDING_BLACK
	return &""


## The gold portal, or null.
func gold_portal() -> Portal:
	return _gold


## Once an ending is chosen only its portal opens.
func exit_usable(exit: Portal) -> bool:
	var chosen := chosen_ending()
	if chosen.is_empty():
		return true
	return (exit == _gold) == (chosen == GAME_STATE.SCENE_ENDING_GOLD)


## True while the gods still have to speak past the gates before the exits open.
func gates_talk_pending() -> bool:
	return not gates_passed and _wants_gates_talk()


func _wants_gates_talk() -> bool:
	return gates_dialogue_id != &"" and chosen_ending().is_empty() \
		and not game_state.game_beaten


## The exits (free on this level: no point goal) wait for the words past the gates.
func _unlock_free_goal() -> void:
	if gates_talk_pending():
		return
	super._unlock_free_goal()


## No "PORTAL UNLOCKED": the god has just said to pick a portal (user 2026-11-29: "it
## played the portal unlock when it shouldnt of"). The two exits just open: no banner, no
## unlock sound, no gods' portal_8 remark.
func announce_unlock() -> void:
	pass


func _on_gates_passed() -> void:
	var talk := _wants_gates_talk()
	gates_passed = true
	if not talk:
		_unlock_free_goal()
		return
	var sequence := find_dialogue(gates_dialogue_id)
	if sequence == null:
		_unlock_free_goal()
		return
	gates_talking = true
	play_dialogue(sequence)
	gates_talk_started.emit()


func _handle_dialogue_finished() -> void:
	# The base has opened the exits (_unlock_free_goal) by now.
	gates_talking = false


## Riding through an exit chooses that ending for good.
func _complete() -> void:
	if exit_taken != null and chosen_ending().is_empty():
		game_state.mark_scene_seen(GAME_STATE.SCENE_ENDING_GOLD if exit_taken == _gold
			else GAME_STATE.SCENE_ENDING_BLACK)
	super._complete()
