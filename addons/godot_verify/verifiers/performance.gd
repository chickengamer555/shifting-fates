extends GVVerifier

## Runtime verifier: physics-step budget. Opt-in — disabled unless the project sets
## policy.performance.max_physics_ms > 0. Meaningful mostly on the live channel
## (game_get_performance), but the headless matrix can still read the physics-process
## monitor as a coarse regression signal.
## Source: notifications/performance best practices.

func _init() -> void:
	super("performance", "Physics-step time within the project budget (opt-in).", GVTypes.FAMILY_RUNTIME)

func run(ctx: Dictionary) -> Array:
	var budget: float = float(ctx.get("policy", {}).get("performance", {}).get("max_physics_ms", 0.0))
	if budget <= 0.0:
		return []
	var seconds := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var ms := seconds * 1000.0
	if ms <= budget:
		return [ok("physics step %.2fms <= %.2fms" % [ms, budget])]
	return [fail("physics step over budget", "%.2fms > %.2fms" % [ms, budget])]
