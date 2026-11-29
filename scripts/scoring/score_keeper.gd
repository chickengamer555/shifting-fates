class_name ScoreKeeper
extends Node
## Turns a [Skater]'s moves into points for the level.
##
## Call [method bind] with the skater once it is ready. The keeper drives a [ComboTracker]
## with [TrickCatalog] points and feeds every banked combo to the level's [LevelGoal]
## (from [code]GameState.create_level_goal()[/code] on ready, unless [method set_goal] was
## called first). One combo works like this:
## [br]- It opens when the skater takes off or locks onto a grind rail.
## [br]- Air time [b]and grind time[/b] grow the multiplier (0.1x per 0.3 s, see
##   [ComboTracker]): riding a rail keeps the combo alive between jumps. The Skater itself
##   never counts grinding as air time; that rule lives here.
## [br]- Flip and board tricks and landed spins add their one-off points; grabs and
##   grinding add points per second. The names of the combo's moves so far are kept in
##   [member trick_names] (and announced with [signal trick_scored]) for the combo read-out:
##   every trick, spin and grab, plus the moves made with abilities while the combo is open
##   ([constant MOVE_GRIND], [constant MOVE_GRAPPLE],
##   [constant MOVE_DASH], [constant MOVE_ROCKET]). Moves score nothing by themselves, and the
##   same move twice in a row is named once.
## [br]- Combos chain, but not forever: after a clean landing the combo stays open for a
##   window, multiplier held, that shrinks with every landing chained in a row
##   ([member chain_windows]: 0.75, 0.5, 0.3, 0.15 s, then none, so the next landing banks).
##   A clean end of a grind or wall ride opens the full [member chain_window], and locking
##   onto a rail starts the shrinking over (user 2026-11-28: endless hops farmed points).
##   Taking off again or locking onto a rail inside the window carries the whole combo on;
##   otherwise it banks pending points x multiplier, clean.
## [br]- An unclean landing or a grind bail banks a quarter at once and ends the combo.
## [br]- Variety pays ([TrickVariety]): every different trick, spin, grab or manual already in
##   the combo adds 25% to the next one's points, and doing the same one again in a combo
##   pays 50%, then 25%, then 10%. A trick upgraded mid-air (Kickflip tapped again into a
##   Double Kickflip, a back flip spun into a Rodeo) replaces the old one in the combo.
## [br]- Manuals (the trick key + W / S on the ground) keep the combo open like a rail: the
##   multiplier grows and points come per second; losing the balance banks a quarter.
## [br]- Moves done together read as one (user picks 2026-11-28): a flip or board trick
##   landed with a body spin is "<degrees> <trick>" ("180 Kickflip"; the spin is not listed
##   apart) and pays [constant COMBINE_BONUS] of the spin's points extra; a grab started
##   within [constant FLIP_GRAB_WINDOW] s of a trick in the same air makes it
##   "<trick> <grab>" ("Kickflip Indy"); a trick within [constant OUT_WINDOW] s of leaving
##   a grind cleanly, before landing, is "<trick> Out". Those two pay
##   [constant COMBINE_BONUS] of the trick's points extra.
##
## [br]- The combo meter and its zone ([StyleZone], [member style_zone], made here): tricks
##   in a row slowly fill the meter; full, it opens a rhythm zone of 10 notes, each hit a
##   crazy trick, where the multiplier climbs [member combo_rate] times as fast and a clean
##   landing never banks ([member hold_combo_open]); its slam banks the combo
##   ([method bank_now]).
##
## Runs its physics step after the default priority, so it sees the skater's state for the
## frame. Re-emits everything the HUD needs; nothing else has to watch the skater.

## Names of the ability moves in the combo read-out.
const MOVE_GRIND := "Grind"
## The combo name of riding along a wall ([member GrindAbility.wall_riding]).
const MOVE_WALL_RIDE := "Wall Ride"
const MOVE_GRAPPLE := "Grapple"
const MOVE_SWING_BOOST := "Swing Boost"
const MOVE_DASH := "Dash"
const MOVE_ROCKET := "Rocket"
const MOVE_PERFECT_RELEASE := "Perfect Release"
const MOVE_DOUBLE_HOOK := "Double Hook"
const MOVE_SLINGSHOT := "Slingshot"

## [member score] changed to [param score] (a combo was banked).
signal score_changed(score: int)
## The combo multiplier or its rank changed.
signal combo_changed(multiplier: float, rank_name: String)
## A combo scored [param points] (> 0); [param clean] is false when a bail cut it to a quarter.
signal combo_banked(points: int, clean: bool)
## A grapple hook was paid for: [param points] banked points and [param multiplier_cut] off
## the combo's multiplier (what was really taken; free hooks emit nothing).
signal hook_paid(points: int, multiplier_cut: float)
## The level's point goal was reached (once per goal).
signal goal_reached
## A trick, grab or spin joined the combo: [param trick_name] is its display name.
signal trick_scored(trick_name: String)

## Group the keeper joins, so a combo read-out can find it.
const GROUP := &"score_keeper"

## Physics priority after the Skater's default (0), so the skater has moved this frame.
const AFTER_SKATER_PRIORITY := 1
## Share of the joined move's points paid extra when moves combine into one name.
const COMBINE_BONUS := 0.5
## Seconds after a trick that a grab still joins it ("Kickflip Indy").
const FLIP_GRAB_WINDOW := 0.6
## Seconds after leaving a grind that a trick is "<trick> Out".
const OUT_WINDOW := 0.6

## Pending points earned per second of grinding (300 since 2026-11-29, user: "more points
## for gridning"; it was 100).
@export var grind_points_per_second: float = 450.0
## Passive points (user 2026-11-29: "More passive points such as grinding. Perfectly timing
## grapple let gos. Things like that"), all into the open combo:
## pending points per second of air time (off any rope) while a combo is open ...
@export var air_points_per_second: float = 60.0
## ... per second swinging on a grapple rope in the air ...
@export var swing_points_per_second: float = 120.0
## ... for a release boost let go in the arc's window, and for a perfect one (its sweet spot,
## [member GrappleAbility.perfect_min_pitch]..[member GrappleAbility.perfect_max_pitch]) ...
@export var release_points: int = 150
@export var perfect_release_points: int = 500
## ... for a second hook stuck while the first holds, and for letting go of both together.
@export var double_hook_points: int = 300
@export var slingshot_points: int = 400
## Seconds a clean end of a grind keeps the combo open for the next jump or rail. Longer
## than the skater's take-off grace, so rolling off a rail end into a hop still chains.
@export var chain_window: float = 0.75
## Seconds each clean landing in a row keeps the combo open: the first landing since the
## combo opened (or since the last rail) gets the first, the next the second... Past the
## end there is no window: that landing banks the combo.
@export var chain_windows: PackedFloat32Array = PackedFloat32Array([0.75, 0.5, 0.3, 0.15])

## How many times as fast the multiplier climbs (2 in the zone, see [StyleZone]).
var combo_rate: float = 1.0
## While on, a clean landing keeps the combo open instead of banking it (the zone).
var hold_combo_open: bool = false
## The combo meter and the zone it opens; made in [method _ready], bound with the skater.
var style_zone: StyleZone = null
## The combo rules; read-only for callers.
var combo: ComboTracker = ComboTracker.new()
## The level's point goal, or null before ready.
var goal: LevelGoal = null
## Points banked so far this level.
var score: int:
	get:
		return combo.total_score
## Current combo multiplier.
var multiplier: float:
	get:
		return combo.multiplier
## Rank name of the current multiplier.
var rank_name: String:
	get:
		return combo.rank_name
## Fraction of the goal collected (0..1); 0 without a goal.
var goal_progress: float:
	get:
		return goal.progress() if goal != null else 0.0
## Points of the last banked combo that scored anything.
var last_banked: int = 0
## Whether the last banked combo landed clean.
var last_banked_clean: bool = true
## True while the bound skater grinds.
var grinding: bool = false
## Grapple hooks each level gets for free (Swing V4.2); [method reset_score] gives them back.
@export var free_hooks: int = 0
## A paid grapple hook's price in level 1; it doubles each level after ([member hook_level]).
@export var hook_base_cost: int = 200
## No paid grapple hook ever costs more than this (Swing V4.10; 1000 since 2026-11-29, user:
## "Make max graple cost 1000").
@export var hook_max_cost: int = 1000
## Each paid grapple hook also takes this off the combo multiplier (in tenths: 2 = 0.2x).
@export var hook_multiplier_cut_tenths: int = 2
## The level this keeper scores (its LevelController sets it before binding).
var hook_level: int = 1
## Free grapple hooks left this level.
var free_hooks_left: int = 2
## Every hook is free while this is on (the level's tutorial course teaching the grapple):
## nothing is charged and [member free_hooks_left] is kept for after.
var unlimited_free_hooks: bool = false
## Banked combos score nothing while this is off (the grapple course: free hooks must not
## farm points; user 2026-11-28 "They shouldnt gain points untill they compelte the hook").
var banks_points: bool = true
## Display names of the tricks in the combo so far, in order (cleared when it banks).
var trick_names: PackedStringArray = []
## Goes up every time [member trick_names] changes, also when a name is replaced.
var trick_names_version: int = 0
## Variety and repeat weighting for the combo in progress.
var variety: TrickVariety = TrickVariety.new()
## The manual being held ([TrickCatalog] id), or none.
var manual_id: StringName = TrickCatalog.NO_TRICK

var _skater: Skater = null
var _grind: GrindAbility = null
## Variety factor the held grind trick's per-second points are paid at.
var _grind_trick_factor: float = 1.0
## Ability signals connected to name moves: [signal, callable] pairs, for unbinding.
var _move_links: Array[Array] = []
var _grab_id: StringName = TrickCatalog.NO_TRICK
## Factor the held grab and manual are paid at (see [TrickVariety]).
var _grab_factor: float = 1.0
var _manual_factor: float = 1.0
## Seconds left to chain the combo after a clean landing; 0 when not waiting.
var _chain_left: float = 0.0
## Clean landings chained in a row since the combo opened or the last rail (picks the next
## of [member chain_windows]).
var _chained_landings: int = 0
## The flip or board trick of this air that spins, grabs and "Out" join: its id, where its
## name is in [member trick_names] (-1: none), and the parts joined so far.
var _flip_id: StringName = TrickCatalog.NO_TRICK
var _flip_index: int = -1
var _flip_spin: String = ""
var _flip_grab: String = ""
var _flip_out: bool = false
## Seconds since [member _flip_id] was done.
var _flip_age: float = 0.0
## Seconds left in which a trick is "<trick> Out" (after a clean grind end).
var _out_left: float = 0.0


func _ready() -> void:
	set_meta("verify_unit", "ScoreKeeper")
	add_to_group(GROUP)
	process_physics_priority = AFTER_SKATER_PRIORITY
	if style_zone == null:
		style_zone = StyleZone.new()
		style_zone.name = "StyleZone"
		add_child(style_zone)
	combo.multiplier_changed.connect(_on_combo_multiplier_changed)
	combo.combo_banked.connect(_on_combo_banked)
	if goal == null:
		set_goal(GameState.create_level_goal())


func _physics_process(delta: float) -> void:
	# The multiplier only grows in the air and on rails, not while waiting to chain, nor while
	# a grapple hook holds the skater up (Swing V4.1: a rope is not air time).
	if _chain_left <= 0.0 and not _hooked():
		combo.tick(delta * combo_rate)
	if _grab_id != TrickCatalog.NO_TRICK:
		combo.add_grab(TrickCatalog.grab_points_per_second(_grab_id) * _grab_factor, delta)
	if manual_id != TrickCatalog.NO_TRICK:
		combo.add_grab(TrickCatalog.grab_points_per_second(manual_id) * _manual_factor, delta)
	if _skater != null and combo.is_airborne() and _skater.is_airborne() and not grinding:
		combo.add_grab(swing_points_per_second if _hooked() else air_points_per_second, delta)
	if grinding:
		combo.add_grab(grind_points_per_second, delta)
		if _grind != null and _grind.grind_trick != GrindTricks.NONE:
			combo.add_grab(GrindTricks.points_per_second(_grind.grind_trick)
					* _grind_trick_factor, delta)
	_flip_age += delta
	_out_left = maxf(_out_left - delta, 0.0)
	if _chain_left > 0.0:
		_chain_left -= delta
		if _chain_left <= 0.0:
			_chain_left = 0.0
			if _skater == null or not _skater.is_airborne():
				combo.land(true)


## True while a landed combo is waiting for the next jump or rail.
func is_chaining() -> bool:
	return _chain_left > 0.0


## Seconds left to chain the waiting combo (0 when not waiting).
func chain_time_left() -> float:
	return _chain_left


## Clean landings chained in a row so far (resets on a rail and when the combo banks).
func chained_landings() -> int:
	return _chained_landings


## The window the next clean landing in a row gets, and counts it.
func _take_landing_window() -> float:
	var index := _chained_landings
	_chained_landings += 1
	return chain_windows[index] if index < chain_windows.size() else 0.0


## Starts scoring [param skater]'s moves (and its [member Skater.grind_ability]).
## Binding another skater lets go of the previous one.
func bind(skater: Skater) -> void:
	_unbind()
	_skater = skater
	if style_zone != null:
		style_zone.bind(skater, self)
	if _skater == null:
		return
	_skater.took_off.connect(_on_skater_took_off)
	_skater.landed.connect(_on_skater_landed)
	_skater.trick_performed.connect(_on_skater_trick_performed)
	_skater.spin_landed.connect(_on_skater_spin_landed)
	_skater.grab_started.connect(_on_skater_grab_started)
	_skater.grab_ended.connect(_on_skater_grab_ended)
	_skater.trick_upgraded.connect(_on_skater_trick_upgraded)
	_skater.manual_started.connect(_on_skater_manual_started)
	_skater.manual_ended.connect(_on_skater_manual_ended)
	_grind = _skater.grind_ability
	if _grind != null:
		_grind.grind_started.connect(_on_grind_started)
		_grind.grind_ended.connect(_on_grind_ended)
		if _grind.has_signal(&"grind_trick_changed"):
			_grind.grind_trick_changed.connect(_on_grind_trick_changed)
	_link_move(_skater.grapple_ability, &"hook_attached", MOVE_GRAPPLE)
	_link_move(_skater.grapple_ability, &"swing_boosted", MOVE_SWING_BOOST)
	var grapple := _skater.grapple_ability
	if grapple != null and grapple.has_signal(&"release_timed"):
		_link_paid(Signal(grapple, &"release_timed"), func(perfect: bool) -> void:
			if perfect:
				_award_move(MOVE_PERFECT_RELEASE, perfect_release_points)
			else:
				combo.add_trick(release_points if _combo_open() else 0))
		_link_paid(Signal(grapple, &"double_hooked"), func(_speed: float) -> void:
			_award_move(MOVE_DOUBLE_HOOK, double_hook_points))
		_link_paid(Signal(grapple, &"slingshot_launched"), func(_speed: float) -> void:
			_award_move(MOVE_SLINGSHOT, slingshot_points))
	if grapple != null:
		# Grapple hooks are paid for out of the score (Swing V4).
		# A hook costs hook_base_cost in level 1 and twice the level before's after that
		# (Swing V4.8), never more than hook_max_cost (V4.10): the price is this keeper's level's.
		# Since 2026-11-29 a hook costs no banked points (user: "Remove grapple point cost, it
		# just costs combo"): only hook_multiplier_cut_tenths off the combo multiplier.
		grapple.hook_cost = 0
		grapple.can_pay = can_pay_hook
		grapple.pay = pay_hook
	_link_move(_skater.shift_phase, &"activated", MOVE_DASH)
	_link_move(_skater.rocket_boost, &"activated", MOVE_ROCKET)


## True while the bound skater hangs on a grapple hook.
func _hooked() -> bool:
	return _skater != null and _skater.grapple_ability != null \
			and _skater.grapple_ability.enabled and _skater.grapple_ability.is_active()


## True while a grapple hook costing [param cost] points can be had: a free one is left,
## or the banked score covers it.
func can_pay_hook(cost: int) -> bool:
	return unlimited_free_hooks or free_hooks_left > 0 or score >= cost or cost <= 0


## Pays for a grapple hook that stuck: one of the level's free hooks while any are left
## (returns false: nothing charged), else [param cost] banked points, also taken off the level
## goal's progress, and [param share] of the open combo's pending points (returns true).
func pay_hook(cost: int, share: float) -> bool:
	if unlimited_free_hooks:
		return false
	if free_hooks_left > 0:
		free_hooks_left -= 1
		return false
	var before := score
	combo.spend(cost, share)
	if goal != null:
		goal.take_points(cost)
	var cut := combo.cut_multiplier(hook_multiplier_cut_tenths)
	score_changed.emit(score)
	if cut > 0.0:
		combo_changed.emit(multiplier, rank_name)
	hook_paid.emit(before - score, cut)
	return true


## Banks the open combo now, clean, as a clean landing would (the [StyleZone]'s slam).
## With [param reopen] a fresh combo starts straight away (the rider is in the air).
func bank_now(reopen: bool) -> void:
	_chain_left = 0.0
	_grab_id = TrickCatalog.NO_TRICK
	_forget_flip()
	_out_left = 0.0
	combo.land(true)
	if reopen:
		_open_combo()


## Replaces the level goal (e.g. a new level started). Points already banked stay.
func set_goal(new_goal: LevelGoal) -> void:
	if goal != null and goal.goal_reached.is_connected(_on_goal_reached):
		goal.goal_reached.disconnect(_on_goal_reached)
	goal = new_goal
	if goal != null:
		goal.goal_reached.connect(_on_goal_reached)


## Drops the combo in progress and zeroes the score (the goal keeps its own points).
func reset_score() -> void:
	combo.reset()
	trick_names.clear()
	trick_names_version += 1
	variety.reset()
	_grab_id = TrickCatalog.NO_TRICK
	manual_id = TrickCatalog.NO_TRICK
	_chain_left = 0.0
	_forget_flip()
	_out_left = 0.0
	free_hooks_left = free_hooks
	if style_zone != null:
		style_zone.reset()
	score_changed.emit(score)


func _unbind() -> void:
	if _skater != null:
		_skater.took_off.disconnect(_on_skater_took_off)
		_skater.landed.disconnect(_on_skater_landed)
		_skater.trick_performed.disconnect(_on_skater_trick_performed)
		_skater.spin_landed.disconnect(_on_skater_spin_landed)
		_skater.grab_started.disconnect(_on_skater_grab_started)
		_skater.grab_ended.disconnect(_on_skater_grab_ended)
		_skater.trick_upgraded.disconnect(_on_skater_trick_upgraded)
		_skater.manual_started.disconnect(_on_skater_manual_started)
		_skater.manual_ended.disconnect(_on_skater_manual_ended)
	if _grind != null:
		_grind.grind_started.disconnect(_on_grind_started)
		_grind.grind_ended.disconnect(_on_grind_ended)
		if _grind.grind_trick_changed.is_connected(_on_grind_trick_changed):
			_grind.grind_trick_changed.disconnect(_on_grind_trick_changed)
	for link: Array in _move_links:
		var source: Signal = link[0]
		if source.is_connected(link[1]):
			source.disconnect(link[1])
	_move_links.clear()
	if _skater != null and _skater.grapple_ability != null:
		_skater.grapple_ability.can_pay = Callable()
		_skater.grapple_ability.pay = Callable()
	_skater = null
	_grind = null
	grinding = false
	manual_id = TrickCatalog.NO_TRICK


func _open_combo() -> void:
	var was_open := combo.is_airborne()
	combo.start_air()
	if not was_open:
		combo_changed.emit(multiplier, rank_name)


func _on_skater_took_off() -> void:
	_chain_left = 0.0
	_open_combo()


func _on_skater_landed(clean: bool) -> void:
	_grab_id = TrickCatalog.NO_TRICK
	_forget_flip()
	_out_left = 0.0
	if clean and hold_combo_open and combo.is_airborne():
		# The zone: touching down keeps the whole combo going.
		_chain_left = 0.0
		return
	if clean and combo.is_airborne():
		_chain_left = _take_landing_window()
		if _chain_left > 0.0:
			return
	_chain_left = 0.0
	combo.land(clean)


func _on_skater_trick_performed(trick_id: StringName) -> void:
	_score_trick(trick_id)


func _on_skater_spin_landed(spin_id: StringName) -> void:
	# The landing that follows decides whether the combo stays open; the spin counts first.
	if not _has_flip() or not TrickCatalog.has_trick(spin_id):
		_score_trick(spin_id)
		return
	# Spun with this air's trick: one move, "180 Kickflip".
	var points := TrickCatalog.base_points(spin_id)
	var added := roundi(points * variety.add(spin_id)) + roundi(points * COMBINE_BONUS)
	_weigh_for_meter(spin_id, added)
	combo.add_trick(added)
	_flip_spin = String(spin_id).get_slice("_", 1)
	_rename_flip()


## Adds a one-off trick's points, weighed by [member variety], and names it. A flip or board
## trick becomes this air's trick that spins and grabs join ("<trick> Out" just after a
## grind).
func _score_trick(trick_id: StringName) -> void:
	if not TrickCatalog.has_trick(trick_id):
		return
	var added := 0
	if TrickCatalog.is_zone_trick(trick_id) and style_zone != null:
		# A zone trick pays a small flat share, no variety bonus (user 2026-11-29: "make it
		# give less points").
		added = roundi(TrickCatalog.base_points(trick_id) * style_zone.trick_points_share)
		_weigh_for_meter(trick_id, added)
	else:
		added = roundi(TrickCatalog.base_points(trick_id) * variety.add(trick_id))
		_weigh_for_meter(trick_id, added)
	combo.add_trick(added)
	if not is_flip_trick(trick_id):
		_name_trick(trick_id)
		return
	_flip_id = trick_id
	_flip_index = trick_names.size()
	_flip_spin = ""
	_flip_grab = ""
	_flip_out = _out_left > 0.0
	_flip_age = 0.0
	if _flip_out:
		_out_left = 0.0
		combo.add_trick(roundi(TrickCatalog.base_points(trick_id) * COMBINE_BONUS))
	trick_names.append(flip_move_name(trick_id, _flip_spin, _flip_grab, _flip_out))
	trick_names_version += 1
	trick_scored.emit(trick_names[_flip_index])


## Tells the combo meter a one-off move is adding [param points], so it can count less of a
## repeat or a spin ([method StyleZone.weigh_move]).
func _weigh_for_meter(id: StringName, points: int) -> void:
	if style_zone != null:
		style_zone.weigh_move(id, float(points))


## True for a one-off flip or board trick (not a spin, grab or manual).
static func is_flip_trick(id: StringName) -> bool:
	var text := String(id)
	return TrickCatalog.base_points(id) > 0 and not text.begins_with("fs_") \
			and not text.begins_with("bs_")


## The combo name of a trick with what joined it: "180 Kickflip Indy Out".
static func flip_move_name(id: StringName, spin: String, grab: String, out: bool) -> String:
	var parts: PackedStringArray = []
	if not spin.is_empty():
		parts.append(spin)
	parts.append(TrickCatalog.display_name(id))
	if not grab.is_empty():
		parts.append(grab)
	if out:
		parts.append("Out")
	return " ".join(parts)


## The grab's name as it joins a trick: "Indy Grab" -> "Indy".
static func short_grab_name(id: StringName) -> String:
	return TrickCatalog.display_name(id).trim_suffix(" Grab")


func _has_flip() -> bool:
	return _flip_id != TrickCatalog.NO_TRICK and _flip_index >= 0 \
			and _flip_index < trick_names.size()


func _rename_flip() -> void:
	trick_names[_flip_index] = flip_move_name(_flip_id, _flip_spin, _flip_grab, _flip_out)
	trick_names_version += 1
	trick_scored.emit(trick_names[_flip_index])


func _forget_flip() -> void:
	_flip_id = TrickCatalog.NO_TRICK
	_flip_index = -1


## A trick turned into a bigger one mid-air: pays the difference and renames it.
func _on_skater_trick_upgraded(old_id: StringName, new_id: StringName) -> void:
	var paid := roundi(TrickCatalog.base_points(old_id) * variety.last_factor(old_id))
	var factor := variety.upgrade(old_id, new_id)
	if is_zero_approx(factor):
		_score_trick(new_id)
		return
	var extra := roundi(TrickCatalog.base_points(new_id) * factor) - paid
	_weigh_for_meter(new_id, extra)
	combo.add_trick(extra)
	if _has_flip() and _flip_id == old_id:
		_flip_id = new_id
		_rename_flip()
		return
	var old_name := TrickCatalog.display_name(old_id)
	for i in range(trick_names.size() - 1, -1, -1):
		if trick_names[i] == old_name:
			trick_names[i] = TrickCatalog.display_name(new_id)
			trick_names_version += 1
			trick_scored.emit(trick_names[i])
			return
	_name_trick(new_id)


func _on_skater_manual_started(id: StringName) -> void:
	manual_id = id
	_chain_left = 0.0
	_open_combo()
	_manual_factor = variety.add(id)
	_name_trick(id)


func _on_skater_manual_ended(clean: bool) -> void:
	manual_id = TrickCatalog.NO_TRICK
	if clean:
		_chain_left = _take_landing_window()
		if _chain_left <= 0.0:
			combo.land(true)
	else:
		_chain_left = 0.0
		combo.land(false)


func _name_trick(trick_id: StringName) -> void:
	var trick_name := TrickCatalog.display_name(trick_id)
	if trick_name.is_empty():
		return
	trick_names.append(trick_name)
	trick_names_version += 1
	trick_scored.emit(trick_name)


## Names [param move] in the combo whenever [param ability] emits [param signal_name] (any
## arguments). Skips an ability that is missing or has no such signal.
func _link_move(ability: Node, signal_name: StringName, move: String) -> void:
	if ability == null or not ability.has_signal(signal_name):
		return
	var source := Signal(ability, signal_name)
	var arity := 0
	for info: Dictionary in ability.get_signal_list():
		if info["name"] == signal_name:
			arity = (info["args"] as Array).size()
	var callable := _name_move.bind(move)
	if arity > 0:
		callable = callable.unbind(arity)
	source.connect(callable)
	_move_links.append([source, callable])


## True while a combo is open (in the air, on a rail or in a manual).
func _combo_open() -> bool:
	return combo.is_airborne() or grinding or manual_id != TrickCatalog.NO_TRICK


## Connects [param callable] to [param source] until the skater is let go of.
func _link_paid(source: Signal, callable: Callable) -> void:
	source.connect(callable)
	_move_links.append([source, callable])


## A scored ability move: [param points] into the open combo and its name in the read-out
## (nothing while no combo is open).
func _award_move(move: String, points: int) -> void:
	if not _combo_open():
		return
	combo.add_trick(points)
	_name_move(move)


## Names an ability move, while a combo is open and unless it was the last thing named.
func _name_move(move: String) -> void:
	if not (combo.is_airborne() or grinding or manual_id != TrickCatalog.NO_TRICK):
		return
	if not trick_names.is_empty() and trick_names[trick_names.size() - 1] == move:
		return
	trick_names.append(move)
	trick_names_version += 1
	trick_scored.emit(move)


func _on_skater_grab_started(grab_id: StringName) -> void:
	_grab_id = grab_id
	_grab_factor = variety.add(grab_id)
	if _has_flip() and _flip_grab.is_empty() and _flip_age <= FLIP_GRAB_WINDOW:
		# Grabbed straight out of the trick: one move, "Kickflip Indy".
		_flip_grab = short_grab_name(grab_id)
		combo.add_trick(roundi(TrickCatalog.base_points(_flip_id) * COMBINE_BONUS))
		_rename_flip()
		return
	_name_trick(grab_id)


func _on_skater_grab_ended(_grab_id_ended: StringName) -> void:
	_grab_id = TrickCatalog.NO_TRICK


func _on_grind_started(rail: GrindRail) -> void:
	grinding = true
	_forget_flip()
	_out_left = 0.0
	_chain_left = 0.0
	_chained_landings = 0
	_open_combo()
	if _grind != null and _grind.wall_riding:
		_name_move(MOVE_WALL_RIDE)
		return
	_name_move(grind_move_name(_grind.track if _grind != null else null, rail))


## The combo name of a grind: a rail is a plain "Grind"; an edge of level art is named after
## the object ("Wart Hog Grind" for "wart_hog 2"), so grinding odd models reads as special.
static func grind_move_name(track: GrindTrack, rail: GrindRail) -> String:
	var edge := track as EdgeTrack
	if rail != null or edge == null or edge.owner_node == null \
			or not is_instance_valid(edge.owner_node):
		return MOVE_GRIND
	var body := edge.owner_node.get_parent()
	var raw := str(body.name if body != null else edge.owner_node.name)
	# Drop notes in brackets ("Torus (needs to spin)") and copy numbers ("wart_hog 2").
	var bracket := raw.find("(")
	if bracket >= 0:
		raw = raw.substr(0, bracket)
	var words: PackedStringArray = []
	for word: String in raw.replace("_", " ").split(" ", false):
		if word.is_valid_int():
			continue
		words.append(word.capitalize())
	if words.is_empty():
		return MOVE_GRIND
	return "%s %s" % [" ".join(words), MOVE_GRIND]


## A grind trick ([GrindTricks]) started on the rail: its points once (variety rules) and
## its name in the combo; its per-second points run while it is held.
func _on_grind_trick_changed(trick_id: StringName) -> void:
	if not GrindTricks.has_trick(trick_id):
		return
	_grind_trick_factor = variety.add(trick_id)
	var added := roundi(GrindTricks.points(trick_id) * _grind_trick_factor)
	_weigh_for_meter(trick_id, added)
	combo.add_trick(added)
	trick_names.append(GrindTricks.display_name(trick_id))
	trick_names_version += 1
	trick_scored.emit(GrindTricks.display_name(trick_id))


func _on_grind_ended(clean: bool) -> void:
	grinding = false
	if clean:
		_out_left = OUT_WINDOW
		_chain_left = chain_window
	else:
		_chain_left = 0.0
		combo.land(false)


func _on_combo_multiplier_changed(value: float) -> void:
	combo_changed.emit(value, ComboRanks.rank_name(value))


## Empty combos (a plain ollie, the hop after a bail) bank 0 and are not reported.
func _on_combo_banked(points: int, clean: bool) -> void:
	_chained_landings = 0
	trick_names.clear()
	trick_names_version += 1
	_forget_flip()
	variety.reset()
	if points <= 0:
		return
	if not banks_points:
		# The tracker already added them to its total: take them back out.
		combo.total_score = maxi(combo.total_score - points, 0)
		return
	last_banked = points
	last_banked_clean = clean
	if goal != null:
		goal.add_points(points)
	combo_banked.emit(points, clean)
	score_changed.emit(score)


func _on_goal_reached() -> void:
	goal_reached.emit()
