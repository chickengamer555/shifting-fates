extends RefCounted

## Self-tests for GVTypes — the verdict roll-up that decides every cell's colour, plus the
## small data-class helpers the loader and runner lean on.

static func run(t: Object, _tree: SceneTree) -> void:
	# verdict_of: unobserved always BLOCKED, regardless of checks.
	t.eq(GVTypes.verdict_of([], false), GVTypes.Verdict.BLOCKED, "unobserved -> BLOCKED")
	t.eq(GVTypes.verdict_of([], true), GVTypes.Verdict.PASS, "observed + no checks -> PASS")

	var ok_check := GVTypes.Check.new("v", GVTypes.STATUS_OK, "y")
	var fail_check := GVTypes.Check.new("v", GVTypes.STATUS_FAIL, "x")
	var warn_check := GVTypes.Check.new("v", GVTypes.STATUS_WARN, "z")
	var probe_check := GVTypes.Check.new("v", GVTypes.STATUS_PROBE, "q")

	t.eq(GVTypes.verdict_of([ok_check, fail_check], true), GVTypes.Verdict.FAIL, "any fail -> FAIL")
	t.eq(GVTypes.verdict_of([ok_check, warn_check, probe_check], true), GVTypes.Verdict.PASS, "warn/probe never fail")
	t.eq(GVTypes.verdict_of([null, ok_check], true), GVTypes.Verdict.PASS, "null checks tolerated")
	# A check that could not be observed makes the cell SKIP, never PASS; a fail still wins.
	var skip_check := GVTypes.Check.new("v", GVTypes.STATUS_SKIP, "s")
	t.eq(GVTypes.verdict_of([ok_check, skip_check], true), GVTypes.Verdict.SKIP, "any skip -> SKIP")
	t.eq(GVTypes.verdict_of([skip_check, fail_check], true), GVTypes.Verdict.FAIL, "fail beats skip")

	# Stringification is used by the reporter and the live handle.
	t.eq(GVTypes.verdict_to_string(GVTypes.Verdict.PASS), "PASS")
	t.eq(GVTypes.verdict_to_string(GVTypes.Verdict.FAIL), "FAIL")
	t.eq(GVTypes.verdict_to_string(GVTypes.Verdict.BLOCKED), "BLOCKED")
	t.eq(GVTypes.verdict_to_string(GVTypes.Verdict.SKIP), "SKIP")

	# Invariant fixture-scoping.
	var inv := GVTypes.Invariant.new("i")
	t.is_true(inv.applies_to("anything"), "empty only_fixtures applies everywhere")
	inv.only_fixtures = PackedStringArray(["a", "b"])
	t.is_true(inv.applies_to("a"), "listed fixture applies")
	t.is_false(inv.applies_to("c"), "unlisted fixture does not apply")

	# Unit lookups.
	var u := GVTypes.Unit.new("U")
	u.fixtures.append(GVTypes.Fixture.new("only"))
	t.eq(u.fixture_by_id("only").id, "only", "fixture_by_id finds it")
	t.eq(u.fixture_by_id("nope"), null, "missing fixture -> null")
	# title defaults to id when unset.
	t.eq(GVTypes.Unit.new("Bare").title, "Bare", "title defaults to id")
