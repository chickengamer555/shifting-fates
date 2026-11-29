extends RefCounted

## Glue for ScoreKeeper: drives its ComboTracker directly (no skater) and ends a
## grapple-teaching tutorial course through LevelController's lessons-completed handler.

const LEVEL_CONTROLLER := preload("res://scripts/world/level_controller.gd")


static func register() -> void:
	GVContractLoader.register_from_file("res://verify/specs/ScoreKeeper.contract.json", {
		"build": func() -> Node:
			return ScoreKeeper.new(),
		"acts": {
			"trick-banks-unscaled": func(ctx: Dictionary) -> void:
				var keeper := ctx["root"] as ScoreKeeper
				keeper.combo.start_air()
				keeper.combo.add_trick(500)
				keeper.combo.land(true),
			"tutorial-end-resets": func(ctx: Dictionary) -> void:
				var keeper := ctx["root"] as ScoreKeeper
				_play_through_tutorial(keeper)
				var level: Node = LEVEL_CONTROLLER.new()
				level.set("score_keeper", keeper)
				level.set("course_teaches_hooks", true)
				level.call("_on_course_lessons_completed")
				level.free(),
			"lie-tutorial-not-ended": func(ctx: Dictionary) -> void:
				_play_through_tutorial(ctx["root"] as ScoreKeeper),
		},
		"code_checks": {
			"goals-raised": func(ctx: Dictionary) -> Variant:
				var keeper := ctx["root"] as ScoreKeeper
				var want: Array[int] = [12500, 62500, 95000, 0, 125000, 140000, 190000, 0]
				if GameState.LEVEL_POINT_GOALS != want:
					return "goals are %s" % [GameState.LEVEL_POINT_GOALS]
				if keeper.goal == null or keeper.goal.threshold != GameState.point_goal(GameState.current_level):
					return "keeper's goal is not the level's goal"
				return true,
			"tutorial-end-drops-combo": func(ctx: Dictionary) -> Variant:
				var keeper := ctx["root"] as ScoreKeeper
				if keeper.combo.is_airborne() or keeper.combo.pending_points > 0 \
						or keeper.multiplier > 1.0:
					return "combo still open: pending %d, x%.1f" \
							% [keeper.combo.pending_points, keeper.multiplier]
				return true,
			"tutorial-end-scores-again": func(ctx: Dictionary) -> Variant:
				var keeper := ctx["root"] as ScoreKeeper
				if not keeper.banks_points or keeper.unlimited_free_hooks:
					return "tutorial flags still on after the lessons ended"
				return true,
		},
	})


## Banks one combo, then leaves a second one open in the air at x1.3 (a rider mid-combo
## when the tutorial's last lesson ends).
static func _play_through_tutorial(keeper: ScoreKeeper) -> void:
	keeper.combo.start_air()
	keeper.combo.add_trick(500)
	keeper.combo.land(true)
	keeper.combo.start_air()
	keeper.combo.add_trick(300)
	keeper.combo.tick(1.0)
