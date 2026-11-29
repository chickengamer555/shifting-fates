class_name GrappleAnchor
extends RefCounted
## Where a grapple hook goes (GrappleV2 Amendment 1): a pure static picker with no nodes and
## no signals, so the [GrappleAbility] and its tests ask it the same question and get the
## same answer.
##
## [method pick] takes the EXACT aim-ray hit: the first hit of the camera's ray
## ([param aim_origin], [param aim_dir]) when it is hookable (any world or phaseable
## geometry, floors and points below or behind included, never an [InvisibleBarrier]),
## within [code]max_reach[/code] m of H and in clear line from H (source 1). Only when that
## fails (open sky, past reach, a barrier, blocked from H) does the ASSIST run: feelers cast
## from the camera in a cone of [code]assist_half_angle[/code] degrees round the aim ray,
## rings every 0.5 degrees (ring k = 1 .. 6 for 3 degrees, ceil(pi k) rays each, starting
## from the cone's "up" side). The assist takes the qualifying hit of the ring nearest the
## axis, ties going to the one nearest H (source 2). Otherwise the pick misses (source 0).
## An exact hit always wins over the assist, even when a nearer hookable lies within it.
## [br]An optional [code]tracer[/code] Callable in [param params], called as
## [code](from, to, hit) -> {position, normal, collider}[/code] or [code]{}[/code], may carry
## the exact aim ray on somewhere else (through an open portal); never the assist feelers.
## A traced point still has to be within reach and in clear line from H, where reaching the
## traced surface through the tracer counts as clear.
## [br]An optional [code]gate[/code] Callable, called as [code](from, to, hit) -> bool[/code],
## is true when a ray goes into an open portal's opening before [code]hit[/code]: past an
## opening lies the other world, so an untraced hit there (the exact aim, an assist feeler or
## a rope from H running through an opening) is never taken.

enum Source { NONE, EXACT, ASSIST }

## Spacing (degrees) of the assist rings.
const RING_STEP := 0.5
## How far (m) past P the clear-line ray from H runs, and how close to P (m) a blocker may
## be and still count as P itself.
const LINE_PAST := 0.05
const LINE_TOLERANCE := 0.05
## The floor probe starts this far (m) out from the anchor along the hit normal.
const PROBE_LIFT := 0.1
## A traced point counts as in clear line when the tracer, run from H, lands within this
## distance (m) of it.
const TRACE_TOLERANCE := 0.5


## The pick for one aim (see the class notes). [param params] holds the ability's tuning:
## max_reach (m), assist_half_angle (degrees), hit_mask, exclude (RIDs) and, optionally,
## tracer (the ground keys are for [method ground_length]). [param _yaw_fwd] is kept for the
## signature; Amendment 1 has no "ahead" rule. Returns {point, source, normal, collider,
## traced}; on a miss point is [constant Vector3.ZERO] and source is [constant Source.NONE].
static func pick(space: PhysicsDirectSpaceState3D, hand: Vector3, aim_origin: Vector3,
		aim_dir: Vector3, _yaw_fwd: Vector3, params: Dictionary) -> Dictionary:
	var direction := aim_dir.normalized()
	if direction.is_zero_approx():
		return _miss()
	var query := _query(params)
	var reach := float(params.get("max_reach", 500.0))
	# Long enough to reach any point within reach of H from the camera.
	var length := aim_origin.distance_to(hand) + reach
	var tracer: Callable = params.get("tracer", Callable())
	var gate: Callable = params.get("gate", Callable())
	var to := aim_origin + direction * length
	var hit := _cast(space, query, aim_origin, to)
	var traced := false
	if tracer.is_valid():
		var through: Dictionary = tracer.call(aim_origin, to, hit)
		if not through.is_empty():
			hit = through
			traced = true
	if not traced and not hit.is_empty() and gate.is_valid() \
			and bool(gate.call(aim_origin, to, hit)):
		hit = {}
	if not hit.is_empty():
		hit["traced"] = traced
		if _qualifies(space, query, hit, hand, reach, tracer, gate):
			return _result(hit, Source.EXACT)
	return _assist(space, query, hand, aim_origin, direction, length, reach, params)


## The steep rope length L_g for an anchor at [param point] with hit normal [param normal]:
## anchor.y - floor.y - ground_clearance, never under min_rope_length, with the floor the
## first hit straight down from 0.1 m out along the normal, at most ground_probe_depth below.
## INF when there is no floor there.
static func ground_length(space: PhysicsDirectSpaceState3D, point: Vector3, normal: Vector3,
		params: Dictionary, query: PhysicsRayQueryParameters3D = null) -> float:
	var ray := query if query != null else _query(params)
	var start := point + normal.normalized() * PROBE_LIFT
	var depth := float(params.get("ground_probe_depth", 500.0))
	var floor_hit := _cast(space, ray, start, start + Vector3.DOWN * depth)
	if floor_hit.is_empty():
		return INF
	var floor_y := (floor_hit["position"] as Vector3).y
	return maxf(point.y - floor_y - float(params.get("ground_clearance", 2.0)),
			float(params.get("min_rope_length", 1.5)))


## The assist rings round the aim ray: the qualifying hit of the ring nearest the axis,
## nearest H within it.
static func _assist(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		hand: Vector3, origin: Vector3, direction: Vector3, length: float, reach: float,
		params: Dictionary) -> Dictionary:
	var rings := roundi(float(params.get("assist_half_angle", 8.0)) / RING_STEP)
	var up := Vector3.UP - direction * direction.dot(Vector3.UP)
	if up.is_zero_approx():
		up = Vector3.FORWARD
	up = up.normalized()
	var basis := Basis(direction, up, direction.cross(up).normalized())
	var no_tracer := Callable()
	var gate: Callable = params.get("gate", Callable())
	for ring: int in range(1, rings + 1):
		var count := ceili(PI * ring)
		var off := deg_to_rad(RING_STEP * ring)
		var best: Dictionary = {}
		var best_distance := INF
		for j: int in count:
			var turn := TAU * j / count
			var ray := basis * Vector3(cos(off), sin(off) * cos(turn), sin(off) * sin(turn))
			var hit := _cast(space, query, origin, origin + ray * length)
			if hit.is_empty():
				continue
			if gate.is_valid() and bool(gate.call(origin, origin + ray * length, hit)):
				continue
			var distance := hand.distance_to(hit["position"] as Vector3)
			if distance >= best_distance:
				continue
			hit["traced"] = false
			if _qualifies(space, query, hit, hand, reach, no_tracer, gate):
				best_distance = distance
				best = hit
		if not best.is_empty():
			return _result(best, Source.ASSIST)
	return _miss()


## Hookable (never a barrier), within [param reach] of H, in clear line from it and, unless
## traced, with no open portal's opening between H and it ([param gate]).
static func _qualifies(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		hit: Dictionary, hand: Vector3, reach: float, tracer: Callable,
		gate: Callable = Callable()) -> bool:
	if hit.get("collider") is InvisibleBarrier:
		return false
	if (hit["position"] as Vector3).distance_to(hand) > reach:
		return false
	if not bool(hit.get("traced", false)) and gate.is_valid() \
			and bool(gate.call(hand, hit["position"] as Vector3, {})):
		return false
	return _clear_line(space, query, hit, hand, tracer)


## True when nothing stands between [param hand] and the hit point (a traced point counts
## as clear when the tracer, run from H, reaches it too).
static func _clear_line(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		hit: Dictionary, hand: Vector3, tracer: Callable) -> bool:
	var point := hit["position"] as Vector3
	var along := point - hand
	if along.is_zero_approx():
		return true
	var past := point + along.normalized() * LINE_PAST
	var blocker := _cast(space, query, hand, past)
	if blocker.is_empty() or (blocker["position"] as Vector3).distance_to(point) <= LINE_TOLERANCE:
		return true
	if not bool(hit.get("traced", false)) or not tracer.is_valid():
		return false
	var through: Dictionary = tracer.call(hand, past, blocker)
	return not through.is_empty() \
			and (through["position"] as Vector3).distance_to(point) <= TRACE_TOLERANCE


## One ray query for a whole pick: the mask and the excluded bodies set once.
static func _query(params: Dictionary) -> PhysicsRayQueryParameters3D:
	var exclude: Array[RID] = []
	exclude.assign(params.get("exclude", []) as Array)
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = int(params.get("hit_mask", PhysicsLayers.WORLD_MASK))
	query.exclude = exclude
	return query


static func _cast(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		from: Vector3, to: Vector3) -> Dictionary:
	query.from = from
	query.to = to
	return space.intersect_ray(query)


static func _result(hit: Dictionary, source: Source) -> Dictionary:
	return {
		"point": hit["position"] as Vector3,
		"source": source,
		"normal": hit.get("normal", Vector3.UP) as Vector3,
		"collider": hit.get("collider"),
		"traced": bool(hit.get("traced", false)),
	}


static func _miss() -> Dictionary:
	return {"point": Vector3.ZERO, "source": Source.NONE, "normal": Vector3.UP,
			"collider": null, "traced": false}
