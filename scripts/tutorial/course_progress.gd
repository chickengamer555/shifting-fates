class_name CourseProgress
extends RefCounted
## A tutorial course's steps, one at a time: which step is on and what finishes it.
##
## Pure logic: the [TutorialCourse] feeds it what the skater does with [method notify] and
## shows whatever step is on. Steps run in the order given to [method start]; a step only
## counts what happens while it is the current one. Known step ids and what finishes each:
## [br]- [constant RIDE]: [constant EVENT_REACHED] (the skater got to the step's target).
## [br]- [constant PUSH]: [constant EVENT_PUSHED] (a hard push).
## [br]- [constant DRIFT]: [constant EVENT_DRIFT] (a grab held through a steered ground drift,
##   see [member Skater.drifting]; the course times it).
## [br]- [constant JUMP]: [constant EVENT_JUMPED] (the jump key, not rolling off a ledge).
## [br]- [constant SPRING]: [constant EVENT_JUMPED] with a charge of [member spring_charge]
##   or more (the jump key held before letting go).
## [br]- [constant FLIP]: an [constant EVENT_TRICK] that is not a board trick, then a clean
##   [constant EVENT_LANDED] ([code]true[/code]). A bail forgets the trick.
## [br]- [constant BOARD]: the same with a board trick ([method TrickCatalog.is_board_trick]).
## [br]- [constant RAMP]: [constant EVENT_ZONE_LANDED] (a clean landing inside the step's
##   [CourseLandingZone], e.g. off the far end of a ramp; no trick needed).
## [br]- [constant UPGRADE]: [constant EVENT_UPGRADED]. [constant SPIN]: [constant EVENT_SPIN].
## [br]- [constant GRAB]: [constant EVENT_GRAB]. [constant MANUAL]: [constant EVENT_MANUAL].
## [br]- [constant GRIND]: [constant EVENT_GRIND]. [constant DASH]: [constant EVENT_DASH].
## [br]- [constant GRIND_TRICK]: [constant EVENT_GRIND_TRICK] (a grind trick started on a
##   rail or edge, [GrindTricks]).
## [br]- [constant WALL]: [constant EVENT_WALL] (a wall ride started).
## [br]- [constant COMBO]: a clean [constant EVENT_BANKED] ([code]true[/code]) of a combo
##   holding at least [member combo_moves] different moves ([constant EVENT_MOVE] with the
##   move's name). Every bank, clean or not, starts the count again.
## [br]- [constant HOOK]: [constant EVENT_HOOKED] (a grapple stuck anywhere).
## [br]- [constant ZIP]: [constant EVENT_HOOKED] with the hook at least [member zip_distance]
##   m away, made in the air (the course sends 0 for a hook made on the ground: there a far
##   hook only pops the skater up).
## [br]- [constant SWING]: [constant EVENT_SWUNG] (a hook held in the air for a moment, then
##   let go of in the air: swing and fly off; no timing needed).
## [br]- [constant COURSE]: [constant EVENT_COURSE] (the level's practice [TimeTrial] ridden
##   from Start to End inside its time limit).
## [br]- [constant NOTE]: [constant EVENT_TIMER] (something to read; the course times it).
## [br]- [constant GOAL]: [constant EVENT_GOAL].
## [br]- [constant PORTAL]: never: it stays on until the level is left.
## [br]An unknown id finishes at once (with a warning), so a typo never stalls the course.

## A step finished: [param index] in the step list, [param id] its id.
signal step_completed(index: int, id: StringName)
## Step [param index] ([param id]) is now the current one.
signal step_started(index: int, id: StringName)
## The last step finished.
signal finished

const RIDE := &"ride"
const PUSH := &"push"
const DRIFT := &"drift"
const JUMP := &"jump"
const SPRING := &"spring"
const FLIP := &"flip"
const BOARD := &"board"
const RAMP := &"ramp"
const UPGRADE := &"upgrade"
const SPIN := &"spin"
const GRAB := &"grab"
const MANUAL := &"manual"
const GRIND := &"grind"
const GRIND_TRICK := &"grind_trick"
const WALL := &"wall"
const DASH := &"dash"
const COMBO := &"combo"
const HOOK := &"hook"
const ZIP := &"zip"
const SWING := &"swing"
const COURSE := &"course"
const NOTE := &"note"
const GOAL := &"goal"
const PORTAL := &"portal"
const KNOWN: Array[StringName] = [RIDE, PUSH, DRIFT, JUMP, SPRING, FLIP, BOARD, RAMP, UPGRADE, SPIN, GRAB,
	MANUAL, GRIND, GRIND_TRICK, WALL, DASH, COMBO, HOOK, ZIP, SWING, COURSE, NOTE, GOAL, PORTAL]
## Steps a trick is landed in: a bail during them earns the landing hint.
const TRICK_STEPS: Array[StringName] = [FLIP, BOARD, RAMP, UPGRADE, SPIN, COMBO]

const EVENT_REACHED := &"reached"
const EVENT_PUSHED := &"pushed"
const EVENT_DRIFT := &"drift"
const EVENT_JUMPED := &"jumped"
const EVENT_TRICK := &"trick"
const EVENT_LANDED := &"landed"
const EVENT_ZONE_LANDED := &"zone_landed"
const EVENT_UPGRADED := &"upgraded"
const EVENT_SPIN := &"spin"
const EVENT_GRAB := &"grab"
const EVENT_MANUAL := &"manual"
const EVENT_GRIND := &"grind"
const EVENT_GRIND_TRICK := &"grind_trick"
const EVENT_WALL := &"wall"
const EVENT_DASH := &"dash"
const EVENT_MOVE := &"move"
const EVENT_BANKED := &"banked"
const EVENT_HOOKED := &"hooked"
const EVENT_SWUNG := &"swung"
const EVENT_TIMER := &"timer"
const EVENT_COURSE := &"course"
const EVENT_GOAL := &"goal"

## Different moves one banked combo needs for [constant COMBO].
var combo_moves: int = 3
## Jump charge (0..1) that counts as a spring jump.
var spring_charge: float = 0.6
## Hook distance (m) that counts as a zip.
var zip_distance: float = 25.0
## The step ids, in order.
var steps: Array[StringName] = []
## Index of the current step; [code]steps.size()[/code] once all are done, -1 before start.
var index: int = -1
## Steps finished so far.
var done_count: int = 0

var _trick_in_air: StringName = &""
var _moves: Dictionary[String, bool] = {}


## Starts the course over at the first of [param step_ids].
func start(step_ids: Array[StringName]) -> void:
	steps = step_ids.duplicate()
	index = -1
	done_count = 0
	_advance()


## The current step's id, or [code]&""[/code] before the start and after the end.
func current() -> StringName:
	if index < 0 or index >= steps.size():
		return &""
	return steps[index]


## True once every step is done.
func is_finished() -> bool:
	return index >= steps.size() and index >= 0


## Tells the course the skater did [param event] (one of the [code]EVENT_*[/code] ids);
## [param value] carries the landing's or bank's cleanness, a trick or move's name, a jump's
## charge or a hook's distance.
func notify(event: StringName, value: Variant = null) -> void:
	var step := current()
	if step == &"":
		return
	if _finishes(step, event, value):
		_complete()


func _finishes(step: StringName, event: StringName, value: Variant) -> bool:
	match step:
		RIDE:
			return event == EVENT_REACHED
		PUSH:
			return event == EVENT_PUSHED
		DRIFT:
			return event == EVENT_DRIFT
		JUMP:
			return event == EVENT_JUMPED
		SPRING:
			return event == EVENT_JUMPED and value is float and value >= spring_charge
		FLIP, BOARD:
			return _landed_trick(step, event, value)
		RAMP:
			return event == EVENT_ZONE_LANDED
		UPGRADE:
			return event == EVENT_UPGRADED
		SPIN:
			return event == EVENT_SPIN
		GRAB:
			return event == EVENT_GRAB
		MANUAL:
			return event == EVENT_MANUAL
		GRIND:
			return event == EVENT_GRIND
		GRIND_TRICK:
			return event == EVENT_GRIND_TRICK
		WALL:
			return event == EVENT_WALL
		DASH:
			return event == EVENT_DASH
		COMBO:
			if event == EVENT_MOVE:
				_moves[str(value)] = true
			elif event == EVENT_BANKED:
				var enough := _moves.size() >= combo_moves
				_moves.clear()
				return enough and value == true
		HOOK:
			return event == EVENT_HOOKED
		ZIP:
			return event == EVENT_HOOKED and value is float and value >= zip_distance
		SWING:
			return event == EVENT_SWUNG
		COURSE:
			return event == EVENT_COURSE
		NOTE:
			return event == EVENT_TIMER
		GOAL:
			return event == EVENT_GOAL
	return false


## The trick steps: remember the right kind of trick in the air, finish on its landing.
func _landed_trick(step: StringName, event: StringName, value: Variant) -> bool:
	if event == EVENT_TRICK:
		var board := TrickCatalog.is_board_trick(StringName(str(value)))
		if (step == BOARD) == board:
			_trick_in_air = StringName(str(value))
	elif event == EVENT_LANDED:
		var landed: bool = _trick_in_air != &"" and value == true
		_trick_in_air = &""
		return landed
	return false


func _complete() -> void:
	var finished_index := index
	done_count += 1
	step_completed.emit(finished_index, steps[finished_index])
	_advance()


func _advance() -> void:
	index += 1
	_trick_in_air = &""
	_moves.clear()
	if index >= steps.size():
		finished.emit()
		return
	var step := steps[index]
	step_started.emit(index, step)
	if not KNOWN.has(step):
		push_warning("CourseProgress: unknown step '%s', skipped" % step)
		_complete()
