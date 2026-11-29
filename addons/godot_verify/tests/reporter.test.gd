extends RefCounted

## Self-tests for GVReporter — the green rollup and the lie-catcher inversion: an
## expected_fail cell is green precisely when it FAILED (the lie was caught).

static func run(t: Object, _tree: SceneTree) -> void:
	# All pass, no lie-catchers -> GREEN.
	var green := GVReporter.summarize([
		_cell("U", "a", GVTypes.Verdict.PASS, false),
		_cell("U", "b", GVTypes.Verdict.PASS, false),
	])
	t.is_true(green["green"], "all pass -> GREEN")
	t.eq(green["counts"]["pass"], 2, "two passes tallied")

	# A plain FAIL -> RED.
	t.is_false(GVReporter.summarize([_cell("U", "a", GVTypes.Verdict.FAIL, false)])["green"],
		"a plain FAIL -> RED")

	# Lie-catcher inversion: expected_fail that FAILED -> GREEN (lie caught).
	var caught := GVReporter.summarize([_cell("U", "lie", GVTypes.Verdict.FAIL, true)])
	t.is_true(caught["green"], "expected_fail that FAILS -> GREEN")
	t.eq(caught["counts"]["lie_caught"], 1, "one lie caught")

	# Lie-catcher that PASSED -> RED (lie missed).
	var missed := GVReporter.summarize([_cell("U", "lie", GVTypes.Verdict.PASS, true)])
	t.is_false(missed["green"], "expected_fail that PASSES -> RED")
	t.eq(missed["counts"]["lie_missed"], 1, "one lie missed")

	# BLOCKED on a normal cell -> RED (the harness couldn't observe; not a pass).
	t.is_false(GVReporter.summarize([_cell("U", "a", GVTypes.Verdict.BLOCKED, false)])["green"],
		"BLOCKED -> RED")

	# Nothing ran -> RED: an empty matrix proves nothing.
	t.is_false(GVReporter.summarize([])["green"], "zero cells -> RED")

	# must_fail: a lie is caught only when the named invariant is the one that failed.
	var wrong := _cell("U", "lie", GVTypes.Verdict.FAIL, true)
	wrong["must_fail"] = PackedStringArray(["moves"])
	wrong["checks"] = [GVTypes.Check.new("invariants", GVTypes.STATUS_FAIL, "typo-path", "no node")]
	var wrong_sum := GVReporter.summarize([wrong])
	t.is_false(wrong_sum["green"], "lie failing for the wrong reason -> RED")
	t.eq(wrong_sum["counts"]["lie_missed"], 1, "wrong-reason failure is a missed lie")
	var right := _cell("U", "lie", GVTypes.Verdict.FAIL, true)
	right["must_fail"] = PackedStringArray(["moves"])
	right["checks"] = [GVTypes.Check.new("invariants", GVTypes.STATUS_FAIL, "moves", "0 > 0 is false")]
	t.is_true(GVReporter.summarize([right])["green"], "lie failing on its must_fail invariant -> GREEN")

	# The failing list carries one row per bad cell, with the first failure as the reason.
	var bad := _cell("U", "a", GVTypes.Verdict.FAIL, false)
	bad["checks"] = [GVTypes.Check.new("invariants", GVTypes.STATUS_FAIL, "speed", "0 > 0 is false")]
	var failing: Array = GVReporter.summarize([bad, _cell("U", "b", GVTypes.Verdict.PASS, false)])["failing"]
	t.eq(failing.size(), 1, "only the failing cell is listed")
	t.eq(failing[0]["unit"], "U", "failing row names the unit")
	t.eq(failing[0]["fixture"], "a", "failing row names the fixture")
	t.contains(failing[0]["reason"], "speed", "failing row carries the reason")
	t.contains(GVReporter.summarize([wrong])["failing"][0]["reason"], "moves", "missed lie names its must_fail")

static func _cell(unit: String, fixture: String, verdict: int, expected_fail: bool) -> Dictionary:
	return {
		"unit": unit, "fixture": fixture, "verdict": verdict,
		"observed": true, "probe": false, "expected_fail": expected_fail, "checks": [],
	}
