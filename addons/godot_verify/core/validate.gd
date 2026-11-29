class_name GVValidate
extends RefCounted

## Structural validation of a unit — the rules that need no mounted scene but that, if
## violated, would let the matrix pass for the wrong reason. The matrix runs these once per
## unit and turns each violation into a failing "[structure]" cell. Keeping them here rather
## than inline in the SceneTree main loop makes them unit-testable in isolation and gives the
## harness one home for "silent-pass" guards.

## Human-readable structural violations for `unit`; an empty result means structurally sound.
static func structural_issues(unit: GVTypes.Unit) -> PackedStringArray:
	var issues := PackedStringArray()
	var fixture_ids := {}
	for f in unit.fixtures:
		fixture_ids[f.id] = true

	# 1. A unit with fixtures must ship a real lie-catcher (a probe fixture, or an
	#    expected_fail that names a fixture it actually declares), or it never proves it can
	#    report failure — only success.
	if not unit.fixtures.is_empty() and not _has_lie_catcher(unit, fixture_ids):
		issues.append("unit has fixtures but no probe / expected_fail (lie-catcher) — the matrix can't prove it catches lies")

	# 2. Every only_fixtures reference must resolve, or the invariant silently never runs and
	#    the cell passes for the wrong reason.
	for inv in unit.invariants:
		for fx in inv.only_fixtures:
			if not fixture_ids.has(fx):
				issues.append("invariant '%s' is scoped to fixture '%s' the unit doesn't declare" % [inv.id, fx])

	# 3. Every expected_fail reference must resolve, or a "lie-catcher" is watching a cell
	#    that doesn't exist — catching nothing.
	for fx in unit.expected_fail:
		if not fixture_ids.has(fx):
			issues.append("expected_fail names fixture '%s' the unit doesn't declare" % fx)

	# 4. Every must_fail id must be an invariant that runs on that fixture, or the lie can
	#    never be caught for the reason the contract claims.
	for fx in unit.must_fail:
		var runs_there := {}
		for inv in unit.invariants_for(fx):
			runs_there[inv.id] = true
		for inv_id in unit.must_fail[fx]:
			if not runs_there.has(inv_id):
				issues.append("expected_fail '%s' must_fail names '%s', which is not an invariant run on that fixture"
					% [fx, inv_id])

	return issues

## Soft problems: old forms that still work but prove less than they look like they do.
static func structural_warnings(unit: GVTypes.Unit) -> PackedStringArray:
	var warnings := PackedStringArray()
	for fx in unit.expected_fail:
		if unit.must_fail.get(fx, PackedStringArray()).is_empty():
			warnings.append(("expected_fail '%s' names no must_fail invariants, so any failure counts as caught; "
				+ "use {\"fixture\": \"%s\", \"must_fail\": [ids]}") % [fx, fx])
	if unit.expected_fail.is_empty():
		for f in unit.fixtures:
			if f.probe:
				warnings.append(("probe fixture '%s' is the only lie-catcher, but nothing requires it to fail; "
					+ "list it in expected_fail with must_fail") % f.id)
	return warnings

static func _has_lie_catcher(unit: GVTypes.Unit, fixture_ids: Dictionary) -> bool:
	for f in unit.fixtures:
		if f.probe:
			return true
	for fx in unit.expected_fail:
		if fixture_ids.has(fx):
			return true
	return false
