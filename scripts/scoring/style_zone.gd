class_name StyleZone
extends Node
## The combo meter and the rhythm zone it opens (user 2026-11-28).
##
## [b]The meter[/b] ([member meter], 0..1, the chrome bar on the left of the HUD) fills from
## the points a combo earns: every point added to the open combo, times its multiplier,
## adds [code]1 / fill_points[/code]. It is meant to fill rarely (user: "it should happen very
## rarely"): one good air is a few percent. A one-off move (trick, spin, grind trick) fills
## by its plain catalogue points, never its variety bonus, and the same move again fills as
## much as the first time (user 2026-11-29: "make it easier to build combo score by doing same
## tricks and harder to build doing multiple tricks ... if i spam spin my stick its like 15
## seconds"). What it punishes is crowding moves together ([method weigh_move]): a move made
## within [member crowd_seconds] of other moves fills only [constant CROWD_SHARE] of its
## points by how many came in that time: the second half, the third a quarter, then a tenth
## (never taking any back), so a stick circled with the trick key held fills
## less than one clean trick a hop.
## Spins fill [member spin_share] of theirs (spins are the easiest points to farm). With nothing
## earned for [member idle_grace] seconds it drains slowly ([member drain_per_second]); a bail
## takes [member bail_loss].
## [br][b]Full, it opens the zone[/b], a quick burst mid-flight, never a cutscene (user: "we
## don't want a cutscene mid swing, we want a quick combo, big boost"): the world holds still
## and the HUD chromes the screen, while the rider flies on, still steering, with weak gravity
## ([method Skater.enter_zone]). The player's own trick keys do nothing there. Instead
## [member note_count] notes play, one every [member beat_seconds] after
## [member lead_in_seconds]: each is a button ([constant NOTE_ACTIONS]: a pad face button, or
## I / J / K / L) the HUD shows as a chrome button with a ring closing on it. Pressing that
## button within [member good_window]
## seconds of its beat hits it (within [member perfect_window]: perfect): the rider plays the
## next crazy trick ([constant TrickCatalog.ZONE_TRICK_IDS], scored like any trick) and the
## long zone bar ([member zone_fill]) gains a slice (a full one for a perfect,
## [member good_share] of one for a good). A wrong key or no key in time misses it: no trick,
## no slice. A zone trick pays only [member trick_points_share] of its catalogue points, with
## no variety bonus (user 2026-11-29: "make it give less points"). The combo's multiplier
## climbs [member zone_combo_rate] times as fast and landing never banks it meanwhile.
## [br][b]After the last note[/b] the zone releases: for [member release_seconds] the HUD
## shrinks the bar to an orb and swings it round into the rider; then the orb slams in
## ([signal slammed]): the combo is NOT banked (user 2026-11-29: "make it not score your
## current points, rn it does like a reset"); it carries on through the throw and banks on
## a landing as any combo does. The rider is boosted up at [method launch_speed] (from
## [member launch_min_speed] to [member launch_max_speed] by [member zone_fill]) and on along
## the ground at
## [member boost_min_speed]..[member boost_max_speed], the way the movement keys point and
## steerable, chrome afterimages trailing for [member boost_trail_seconds]. The meter starts
## again from empty.
## [br]The [ScoreKeeper] that owns this binds it to the skater ([method bind]); nothing here
## draws anything: the [Hud] reads the state each frame.

enum State { CHARGING, ZONE, RELEASE }

## Share of a move's points that fills the meter when 0, 1, 2, 3, 4+ other one-off moves came
## in the [member crowd_seconds] before it. Never below 0 (user 2026-11-29: "i still lose super
## combo bar while doing tricks"; it was [1, 0.2, -0.4, -0.6], so a string of tricks in one
## big air took the bar back): crowded moves fill less, they never take any away.
const CROWD_SHARE: Array[float] = [1.0, 0.5, 0.25, 0.1]
## How a note went: still to come, missed, hit, hit perfectly.
enum Result { PENDING = 0, MISS = -1, GOOD = 1, PERFECT = 2 }

## The buttons notes ask for (user 2026-11-28: "BUTTON quick time events, not stick events"):
## the pad's four face buttons, and on the keyboard I / J / K / L laid out the same way
## (I top, J left, L right, K bottom). Made by [method ensure_note_actions].
const NOTE_ACTIONS: Array[StringName] = [&"zone_cross", &"zone_circle", &"zone_square",
	&"zone_triangle"]
## Each note action's key and pad button (PlayStation: 0 Cross, 1 Circle, 2 Square,
## 3 Triangle).
const NOTE_INPUTS: Dictionary[StringName, Array] = {
	&"zone_cross": [KEY_K, JOY_BUTTON_A],
	&"zone_circle": [KEY_L, JOY_BUTTON_B],
	&"zone_square": [KEY_J, JOY_BUTTON_X],
	&"zone_triangle": [KEY_I, JOY_BUTTON_Y],
}

## The zone tricks by style ([constant SkaterRig.ZONE_MOVES]): a zone deals one from each
## group, in a shuffled order, then wildcards, so even 5 notes show the whole range.
const TRICK_GROUPS: Array[Array] = [
	[&"triple_kickflip", &"dolphin_flip", &"hardflip_360"],
	[&"nightmare_flip", &"gazelle_flip", &"ghetto_bird"],
	[&"the_1080", &"triple_back_flip"],
	[&"mctwist", &"double_cork_1080", &"kickflip_mctwist"],
]

## The meter filled and the zone opened.
signal zone_started
## Note [param index] was judged: a [enum Result].
signal note_judged(index: int, result: int)
## The last note was judged with [param points] scored in the zone: the orb is on its way.
signal zone_released(points: int, launch_speed: float)
## The orb hit the rider, throwing them up at [param launch_speed] m/s.
signal slammed(launch_speed: float)

## Combo points (pending points times the multiplier) that fill the meter from empty.
@export var fill_points: float = 14000.0
## Share of a spin's points that fills the meter (spins are the easiest points to farm: the
## stick held sideways spins every air, and repeats count in full).
@export var spin_share: float = 0.08
## Seconds back a one-off move looks for other moves crowding it ([constant CROWD_SHARE]);
## 0 = no crowd rule.
@export var crowd_seconds: float = 1.2
## Seconds without earning anything before the meter starts to drain.
@export var idle_grace: float = 4.0
## Share of the meter drained per second once idle.
@export var drain_per_second: float = 0.005
## Share of the meter a bail takes away.
@export var bail_loss: float = 0.2
## How many times as fast the combo multiplier climbs in the zone.
@export var zone_combo_rate: float = 1.0
## Share of a zone trick's catalogue points it adds to the combo (no variety bonus): five
## perfect notes add about 1000 points before the multiplier.
@export var trick_points_share: float = 0.06
@export_group("Notes")
## Notes in a zone.
@export var note_count: int = 5
## Seconds between notes, and before the first.
@export var beat_seconds: float = 0.7
@export var lead_in_seconds: float = 0.9
## How far (s) from its beat a press still hits a note, and still hits it perfectly.
@export var good_window: float = 0.18
@export var perfect_window: float = 0.08
## How early (s) before its beat a note takes key presses at all (an earlier press is
## nobody's).
@export var press_reach: float = 0.35
## Share of a note's slice of the bar a good hit fills (a perfect fills all of it).
@export var good_share: float = 0.6
@export_group("Slam")
## How long the orb takes from the last note to the slam (s).
@export var release_seconds: float = 0.4
## Seconds between chrome afterimages of the rider while a zone trick plays.
@export var ghost_spacing: float = 0.12
## Most afterimages alive at once (each is a copy of every rider part; many at once ran the
## renderer out of instances).
@export var max_live_ghosts: int = 4
## Upward throw (m/s) of the slam with an empty zone bar (user: "boost should send you much
## higher, right now it's like a hop", then "send higher up with more velocity", then
## 2026-11-29 "make the boost send you higher into the air": 75 m/s is about 85 m up, 145 m/s
## about 310 m).
@export var launch_min_speed: float = 75.0
## Upward throw (m/s) of the slam with a full zone bar.
@export var launch_max_speed: float = 145.0
## Speed (m/s) the slam boosts the rider along the ground with an empty bar, and a full one
## (their own speed when faster), steerable (see [method Skater.exit_zone]).
@export var boost_min_speed: float = 22.0
@export var boost_max_speed: float = 40.0
## Seconds the chrome afterimages keep trailing the rider after the slam.
@export var boost_trail_seconds: float = 1.2

## True from a zone opening until its slam: the world holds still ([ArtNotes] spinners stop,
## particles in the rider's world pause; the rider and their effects keep going).
static var world_frozen: bool = false

## The meter, 0..1.
var meter: float = 0.0
## Where the zone is.
var state: State = State.CHARGING
## Seconds into the zone (the notes' clock).
var zone_clock: float = 0.0
## Seconds left of the release.
var time_left: float = 0.0
## This zone's notes: each {"index", "action", "time" (s on [member zone_clock]),
## "result" ([enum Result]), "trick" (the trick a hit played, or empty)}.
var notes: Array[Dictionary] = []
## Points scored in this zone so far (combo points times the multiplier).
var zone_points: float = 0.0
## The zone bar, 0..1: a slice per note hit.
var zone_fill: float = 0.0
## Zones opened since the level started.
var zones_opened: int = 0
## False keeps the meter empty and the zone shut (no tricks or scoring here).
var enabled: bool = true

var _skater: Skater = null
var _keeper: ScoreKeeper = null
var _idle: float = 0.0
var _last_pending: float = 0.0
## Combo points just added that the meter must not count (see [method weigh_move]).
var _held_back: float = 0.0
## This frame's combo points times the multiplier, before anything is held back.
var _raw_earned: float = 0.0
## Meter points of one-off moves not yet counted ([method weigh_move]; before the multiplier).
var _move_credit: float = 0.0
## Seconds on the meter's clock ([member _clock]) of the one-off moves in the last
## [member crowd_seconds].
var _recent_moves: Array[float] = []
## Seconds the meter has run (its own clock, for [member _recent_moves]).
var _clock: float = 0.0
## Particles paused for the zone, with the speed to give back.
var _paused: Dictionary[Node, float] = {}
var _rng := RandomNumberGenerator.new()
## Zone tricks still to play this zone, in a shuffled order.
var _trick_bag: Array[StringName] = []
## Chrome afterimages of the zone's tricks (a sibling of the rider).
var _ghosts: DashGhosts = null
var _ghost_left: float = 0.0
## Seconds of the afterimage trail left after a slam.
var _trail_left: float = 0.0


func _ready() -> void:
	set_meta("verify_unit", "StyleZone")
	process_physics_priority = ScoreKeeper.AFTER_SKATER_PRIORITY + 1
	ensure_note_actions()


## Adds the note actions to the [InputMap] (once): each its key and its pad face button on
## any pad. The face buttons also do other things outside the zone (jump, grabs, free cam);
## in the zone those stand down ([method Skater.enter_zone], [FreeCamMode]).
static func ensure_note_actions() -> void:
	for action: StringName in NOTE_INPUTS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var key := InputEventKey.new()
		key.physical_keycode = NOTE_INPUTS[action][0]
		InputMap.action_add_event(action, key)
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = NOTE_INPUTS[action][1]
		InputMap.action_add_event(action, button)


## Watches [param keeper]'s combos and drives [param skater] in and out of the zone.
func bind(skater: Skater, keeper: ScoreKeeper) -> void:
	if _keeper != null and _keeper.combo.combo_failed.is_connected(_on_combo_failed):
		_keeper.combo.combo_failed.disconnect(_on_combo_failed)
	if is_active() and _skater != null:
		_skater.exit_zone()
	_skater = skater
	_keeper = keeper
	reset()
	if _keeper != null:
		_keeper.combo.combo_failed.connect(_on_combo_failed)


## Empties the meter and closes any zone at once (no slam).
func reset() -> void:
	if is_active() and _skater != null:
		_skater.exit_zone()
	if is_active():
		_freeze_world(false)
	if _keeper != null:
		_keeper.hold_combo_open = false
		_keeper.combo_rate = 1.0
	state = State.CHARGING
	meter = 0.0
	time_left = 0.0
	zone_clock = 0.0
	notes.clear()
	zone_points = 0.0
	zone_fill = 0.0
	_idle = 0.0
	_held_back = 0.0
	_move_credit = 0.0
	_recent_moves.clear()
	_sync_counters()


## True from the zone opening until the slam.
func is_active() -> bool:
	return state != State.CHARGING


## True while the notes play (not the release).
func in_zone() -> bool:
	return state == State.ZONE


## Seconds into the zone.
func clock() -> float:
	return zone_clock


## The first note still to be judged (a copy), or {} when none is left.
func next_note() -> Dictionary:
	for note: Dictionary in notes:
		if int(note["result"]) == Result.PENDING:
			return note.duplicate()
	return {}


## How note [param index] went ([enum Result]; PENDING for an unknown index).
func note_result(index: int) -> int:
	if index < 0 or index >= notes.size():
		return Result.PENDING
	return int(notes[index]["result"])


## Notes hit so far this zone.
func hits() -> int:
	var count := 0
	for note: Dictionary in notes:
		if int(note["result"]) > 0:
			count += 1
	return count


## How far through the release the orb is (0..1); 0 outside it.
func release_progress() -> float:
	if state != State.RELEASE:
		return 0.0
	return 1.0 - clampf(time_left / maxf(release_seconds, 0.001), 0.0, 1.0)


## The slam's upward throw (m/s) for the zone bar as it is now.
func launch_speed() -> float:
	return lerpf(launch_min_speed, launch_max_speed, clampf(zone_fill, 0.0, 1.0))


func _physics_process(delta: float) -> void:
	if _keeper == null:
		return
	_clock += delta
	var earned := _earned()
	if _trail_left > 0.0:
		_trail_left -= delta
		_drop_ghosts(delta, true)
	match state:
		State.CHARGING:
			_charge(earned, delta)
		State.ZONE:
			zone_points += _raw_earned
			zone_clock += delta
			_play_notes()
			_drop_ghosts(delta)
		State.RELEASE:
			time_left -= delta
			if time_left <= 0.0:
				_slam()


## Combo points earned since last frame (pending growth times the multiplier). Banking
## or paying for a hook empties the pending points: that is not a loss of earnings.
func _earned() -> float:
	var pending := float(_keeper.combo.pending_points)
	if pending < _last_pending:
		# Banked or paid out: whatever was held back went with it.
		_held_back = 0.0
	var grown := maxf(pending - _last_pending, 0.0)
	_last_pending = pending
	_raw_earned = grown * _keeper.multiplier
	var credited := maxf(grown - _held_back, 0.0) + _move_credit
	_held_back = maxf(_held_back - grown, 0.0)
	_move_credit = 0.0
	return credited * _keeper.multiplier


## The [ScoreKeeper] adds [param points] for the one-off move [param id] (a trick, spin,
## upgrade or grind trick). The meter keeps all of those combo points back and counts the
## move's plain catalogue points instead (no variety bonus, repeats in full), cut by how
## crowded it came ([constant CROWD_SHARE]) and, for a spin, by [member spin_share]. A zone
## trick counts nothing (its points land after the slam: they must not refill it). The
## combo's points are untouched.
func weigh_move(id: StringName, points: float) -> void:
	if points <= 0.0:
		return
	_held_back += points
	if TrickCatalog.is_zone_trick(id):
		return
	var base := float(TrickCatalog.base_points(id)) if TrickCatalog.has_trick(id) else points
	var keep := 1.0
	if crowd_seconds > 0.0:
		while not _recent_moves.is_empty() and _clock - _recent_moves[0] > crowd_seconds:
			_recent_moves.pop_front()
		keep = CROWD_SHARE[mini(_recent_moves.size(), CROWD_SHARE.size() - 1)]
		_recent_moves.append(_clock)
	if meter_family(id) == &"spin":
		keep *= spin_share
	_move_credit += base * keep


## The kind of move [param id] is for the meter: every body spin is one, "spin".
static func meter_family(id: StringName) -> StringName:
	var text := String(id)
	if (text.begins_with("fs_") or text.begins_with("bs_")) and text.substr(3).is_valid_int():
		return &"spin"
	return id


func _charge(earned: float, delta: float) -> void:
	if not enabled or not _keeper.banks_points:
		meter = 0.0
		return
	if earned > 0.0:
		meter = minf(meter + earned / maxf(fill_points, 1.0), 1.0)
		_idle = 0.0
	elif earned < 0.0:
		# Nothing earns less than nothing now (CROWD_SHARE >= 0); kept for safety.
		meter = maxf(meter + earned / maxf(fill_points, 1.0), 0.0)
		_idle = 0.0
	else:
		_idle += delta
		if _idle >= idle_grace:
			meter = maxf(meter - drain_per_second * delta, 0.0)
	if meter >= 1.0 and _skater != null:
		_open()


## Opens the zone now (the meter filled; tests may call it too).
func open_zone() -> void:
	if state == State.CHARGING and _skater != null:
		meter = 1.0
		_open()


func _open() -> void:
	state = State.ZONE
	zone_clock = 0.0
	zone_points = 0.0
	zone_fill = 0.0
	zones_opened += 1
	_rng.randomize()
	_make_notes()
	_trick_bag.clear()
	_keeper.hold_combo_open = true
	_keeper.combo_rate = zone_combo_rate
	_skater.enter_zone()
	_freeze_world(true)
	zone_started.emit()


## Lays out [member note_count] notes on the beat, never the same key twice in a row.
func _make_notes() -> void:
	notes.clear()
	var last := -1
	for i: int in maxi(note_count, 0):
		var pick := _rng.randi_range(0, NOTE_ACTIONS.size() - 1)
		if pick == last:
			pick = (pick + 1 + _rng.randi_range(0, NOTE_ACTIONS.size() - 2)) % NOTE_ACTIONS.size()
		last = pick
		notes.append({"index": i, "action": NOTE_ACTIONS[pick],
			"time": lead_in_seconds + i * beat_seconds, "result": Result.PENDING, "trick": &""})


## While a zone trick turns, leaves a chrome afterimage of the rider every
## [member ghost_spacing] seconds, so the spins and flips smear into a trail.
func _drop_ghosts(delta: float, always: bool = false) -> void:
	if _skater == null or not (always or TrickCatalog.is_zone_trick(_skater.current_trick)):
		return
	if _ghosts == null or not is_instance_valid(_ghosts):
		_ghosts = DashGhosts.new()
		_ghosts.name = "ZoneGhosts"
		_ghosts.max_ghosts = 1
		_ghosts.carry = 0.0
		_ghosts.fade_seconds = 0.4
		# Beside the rider, never under the rig: a snapshot of the rig would copy the ghosts.
		_skater.get_parent().add_child(_ghosts)
	_ghost_left -= delta
	if _ghost_left > 0.0:
		return
	_ghost_left = ghost_spacing
	if get_tree().get_nodes_in_group(DashGhosts.GROUP).size() < max_live_ghosts:
		_ghosts.burst(_skater.rig, 0.001)


## Judges this frame's presses and the notes whose time ran out; releases after the last.
func _play_notes() -> void:
	var pressed := _pressed_action()
	if pressed != &"":
		var note := _note_in_reach()
		if not note.is_empty():
			var off := absf(zone_clock - float(note["time"]))
			if pressed != StringName(note["action"]) or off > good_window:
				_judge(int(note["index"]), Result.MISS)
			else:
				_judge(int(note["index"]), Result.PERFECT if off <= perfect_window
					else Result.GOOD)
	for note: Dictionary in notes:
		if int(note["result"]) == Result.PENDING \
				and zone_clock > float(note["time"]) + good_window:
			_judge(int(note["index"]), Result.MISS)
	if next_note().is_empty():
		_release()


## The note action pressed this frame (the first, if several), or none.
func _pressed_action() -> StringName:
	if _skater == null or not _skater.input_enabled:
		return &""
	for action: StringName in NOTE_ACTIONS:
		if InputMap.has_action(action) and Input.is_action_just_pressed(action):
			return action
	return &""


## The earliest note still to come that takes presses now, or {}.
func _note_in_reach() -> Dictionary:
	for note: Dictionary in notes:
		if int(note["result"]) != Result.PENDING:
			continue
		if float(note["time"]) - zone_clock <= press_reach:
			return note
		return {}
	return {}


func _judge(index: int, result: int) -> void:
	notes[index]["result"] = result
	if result > 0:
		var slice := 1.0 / float(maxi(note_count, 1))
		zone_fill = minf(zone_fill + slice * (1.0 if result == Result.PERFECT else good_share),
			1.0)
		var trick := _next_trick()
		notes[index]["trick"] = trick
		_skater.play_zone_trick(trick)
	note_judged.emit(index, result)


## The next crazy trick: one from each of [constant TRICK_GROUPS] in a shuffled order, then
## any zone trick not yet played this zone.
func _next_trick() -> StringName:
	if _trick_bag.is_empty():
		var used: Array[StringName] = []
		for group: Array in TRICK_GROUPS:
			used.append(group[_rng.randi_range(0, group.size() - 1)])
		_shuffle(used)
		var rest: Array[StringName] = []
		for id: StringName in TrickCatalog.ZONE_TRICK_IDS:
			if not used.has(id):
				rest.append(id)
		_shuffle(rest)
		# pop_back takes from the end: the grouped picks go last in the array.
		_trick_bag = rest + used
	return _trick_bag.pop_back()


func _shuffle(list: Array[StringName]) -> void:
	for i: int in range(list.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var held := list[i]
		list[i] = list[j]
		list[j] = held


func _release() -> void:
	state = State.RELEASE
	_keeper.combo_rate = 1.0
	time_left = release_seconds
	zone_released.emit(roundi(zone_points), launch_speed())


func _slam() -> void:
	var launch := launch_speed()
	state = State.CHARGING
	time_left = 0.0
	meter = 0.0
	_idle = 0.0
	_keeper.hold_combo_open = false
	_freeze_world(false)
	_skater.exit_zone(launch, lerpf(boost_min_speed, boost_max_speed, zone_fill))
	_trail_left = boost_trail_seconds
	# The combo carries on through the throw (never banked here, user 2026-11-29).
	slammed.emit(launch)
	_sync_counters()


## Holds the world still (or lets it go): particles in the rider's world, not the rider's own.
func _freeze_world(on: bool) -> void:
	world_frozen = on
	if not on:
		for node: Node in _paused:
			if is_instance_valid(node):
				node.set("speed_scale", _paused[node])
		_paused.clear()
		return
	if _skater == null:
		return
	var world := _skater.get_viewport()
	for kind: String in ["GPUParticles3D", "CPUParticles3D"]:
		for node: Node in world.find_children("*", kind, true, false):
			if _skater.is_ancestor_of(node) or _paused.has(node):
				continue
			_paused[node] = float(node.get("speed_scale"))
			node.set("speed_scale", 0.0)


func _exit_tree() -> void:
	if is_active():
		_freeze_world(false)


func _sync_counters() -> void:
	_last_pending = float(_keeper.combo.pending_points) if _keeper != null else 0.0


func _on_combo_failed() -> void:
	if state == State.CHARGING:
		meter *= 1.0 - bail_loss
