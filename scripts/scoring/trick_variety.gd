class_name TrickVariety
extends RefCounted
## Points for variety in one combo: different tricks are worth more, repeats less.
##
## Each move scored in a combo (trick, spin, grab, manual) is weighed by two factors:
## [br]- variety: [code]1 + VARIETY_STEP x[/code] the number of DIFFERENT moves already in
##   the combo (capped at [constant VARIETY_MAX]), so a combo of five different tricks pays
##   its fifth at 2x;
## [br]- repeat decay: the nth time the same move is done in the combo pays
##   [constant REPEAT_FACTORS][n - 1] (100%, 50%, 25%, then 10%).
## The multiplier is untouched; only the points change. [method reset] when the combo ends.

## Extra share per different move already in the combo.
const VARIETY_STEP := 0.25
## Highest variety factor.
const VARIETY_MAX := 3.0
## Share paid by the 1st, 2nd, 3rd... time a move is repeated in one combo (the last one
## carries on).
const REPEAT_FACTORS: Array[float] = [1.0, 0.5, 0.25, 0.1]

## Moves scored so far in this combo, in order: [id, factor] pairs.
var _moves: Array[Array] = []


## Records [param id] as done once more and returns the factor its points are paid at.
func add(id: StringName) -> float:
	var factor := factor_for(id)
	_moves.append([id, factor])
	return factor


## The factor [param id] would be paid at if it were done now.
func factor_for(id: StringName) -> float:
	var repeats := times_done(id)
	var decay: float = REPEAT_FACTORS[mini(repeats, REPEAT_FACTORS.size() - 1)]
	return variety_factor(different_moves(id)) * decay


## Turns the last [param old_id] into [param new_id] (a trick upgraded mid-air) and returns
## the factor the new one is paid at; 0 if [param old_id] was never added.
func upgrade(old_id: StringName, new_id: StringName) -> float:
	for i in range(_moves.size() - 1, -1, -1):
		if _moves[i][0] == old_id:
			_moves.remove_at(i)
			var factor := factor_for(new_id)
			_moves.insert(i, [new_id, factor])
			return factor
	return 0.0


## The factor [param id] was last paid at, or 1.0 if it is not in the combo.
func last_factor(id: StringName) -> float:
	for i in range(_moves.size() - 1, -1, -1):
		if _moves[i][0] == id:
			return float(_moves[i][1])
	return 1.0


## How many times [param id] has been done in this combo.
func times_done(id: StringName) -> int:
	var count := 0
	for move: Array in _moves:
		if move[0] == id:
			count += 1
	return count


## Different moves in the combo so far, not counting [param except].
func different_moves(except: StringName = &"") -> int:
	var seen := {}
	for move: Array in _moves:
		if move[0] != except:
			seen[move[0]] = true
	return seen.size()


## Variety factor with [param different] other moves already in the combo.
static func variety_factor(different: int) -> float:
	return minf(1.0 + VARIETY_STEP * different, VARIETY_MAX)


## Forgets the combo.
func reset() -> void:
	_moves.clear()
