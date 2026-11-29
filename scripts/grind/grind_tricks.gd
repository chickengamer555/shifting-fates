class_name GrindTricks
extends RefCounted
## The grind tricks (user 2026-11-28: 'Make grind tricks'): stances picked while grinding a
## rail or an edge with the trick keys, like flips in the air.
##
## [br]- Q (trick) alone: Nosegrind; Q + W: Crooked Grind; Q + S: 5-0 Grind.
## [br]- Q held (the skater's board hold time) or C (board trick): Boardslide; with W:
##   Lipslide; with S: Smith Grind.
## [br]Each one pays its [code]points[/code] once when it starts (variety rules apply, see
## [TrickVariety]) and [code]points_per_second[/code] on top of the grind's own while it is
## held, and makes the balance wobble [code]wobble[/code] times as fast: the harder stance
## pays more. The same keys again go back to a plain 50-50. Each has a rig pose: the board
## turned across the rail ([code]yaw[/code], radians), tipped onto its nose or tail
## ([code]pitch[/code]) or on its edge ([code]roll[/code]). Static only.

const NONE := &""
## Per-second points doubled 2026-11-29 (user: "more points for gridning").
const TRICKS := {
	&"nosegrind": {"name": "Nosegrind", "points": 250, "points_per_second": 120.0,
		"wobble": 1.15, "yaw": 0.0, "pitch": -0.22, "roll": 0.0},
	&"crooked_grind": {"name": "Crooked Grind", "points": 400, "points_per_second": 180.0,
		"wobble": 1.3, "yaw": 0.35, "pitch": -0.2, "roll": 0.12},
	&"five_o": {"name": "5-0 Grind", "points": 250, "points_per_second": 120.0,
		"wobble": 1.15, "yaw": 0.0, "pitch": 0.22, "roll": 0.0},
	&"boardslide": {"name": "Boardslide", "points": 300, "points_per_second": 150.0,
		"wobble": 1.2, "yaw": PI * 0.5, "pitch": 0.0, "roll": 0.0},
	&"lipslide": {"name": "Lipslide", "points": 450, "points_per_second": 200.0,
		"wobble": 1.35, "yaw": -PI * 0.5, "pitch": 0.0, "roll": 0.0},
	&"smith_grind": {"name": "Smith Grind", "points": 500, "points_per_second": 220.0,
		"wobble": 1.4, "yaw": 0.25, "pitch": 0.2, "roll": -0.3},
}


## The trick the keys pick: [param board] for the board-trick key (C), else the trick key
## (Q); [param forward] / [param back] for W / S held.
static func pick(board: bool, forward: bool, back: bool) -> StringName:
	if board:
		if forward and not back:
			return &"lipslide"
		if back and not forward:
			return &"smith_grind"
		return &"boardslide"
	if forward and not back:
		return &"crooked_grind"
	if back and not forward:
		return &"five_o"
	return &"nosegrind"


static func has_trick(id: StringName) -> bool:
	return TRICKS.has(id)


static func display_name(id: StringName) -> String:
	return str((TRICKS.get(id, {}) as Dictionary).get("name", ""))


static func points(id: StringName) -> int:
	return int((TRICKS.get(id, {}) as Dictionary).get("points", 0))


static func points_per_second(id: StringName) -> float:
	return float((TRICKS.get(id, {}) as Dictionary).get("points_per_second", 0.0))


## How many times as fast the balance wobbles in [param id] (1 for a plain grind).
static func wobble(id: StringName) -> float:
	return float((TRICKS.get(id, {}) as Dictionary).get("wobble", 1.0))


## The rig pose of [param id] as (pitch, yaw, roll), radians (zero for none).
static func pose(id: StringName) -> Vector3:
	var entry: Dictionary = TRICKS.get(id, {})
	return Vector3(float(entry.get("pitch", 0.0)), float(entry.get("yaw", 0.0)),
			float(entry.get("roll", 0.0)))
