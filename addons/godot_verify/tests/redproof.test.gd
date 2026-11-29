extends RefCounted

## Self-tests for GVRedproof — the repro-first record. A fixture tagged repro must have been
## seen RED (a stored result under the redproof dir) before a fix may be called green.

const DIR := "user://gv_selftest_redproof"

static func run(t: Object, _tree: SceneTree) -> void:
	_clear()
	var unit := GVTypes.Unit.new("Door")
	var bug := GVTypes.Fixture.new("opens-twice")
	bug.repro = true
	bug.reported = "the door opens twice when I press E"
	unit.fixtures.append(bug)
	unit.fixtures.append(GVTypes.Fixture.new("closed"))

	t.eq(Array(GVRedproof.missing(DIR, [unit])), ["Door/opens-twice"], "unrecorded repro is missing")

	# Only a FAIL is a reproduction; a PASS or BLOCKED cell records nothing.
	GVRedproof.record(DIR, unit, bug, _result(GVTypes.Verdict.PASS), "n1")
	GVRedproof.record(DIR, unit, bug, _result(GVTypes.Verdict.BLOCKED), "n1")
	t.eq(GVRedproof.missing(DIR, [unit]).size(), 1, "PASS / BLOCKED is not a red proof")

	GVRedproof.record(DIR, unit, bug, _result(GVTypes.Verdict.FAIL), "n2")
	t.eq(Array(GVRedproof.missing(DIR, [unit])), [], "a recorded FAIL satisfies the repro")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(GVRedproof.path_for(DIR, "Door", "opens-twice")))
	t.is_true(saved is Dictionary, "red proof is JSON")
	if saved is Dictionary:
		t.eq(saved.get("nonce"), "n2", "red proof keeps the run nonce")
		t.eq(saved.get("reported"), bug.reported, "red proof keeps the user's words")
		t.contains(str(saved.get("reasons")), "door opened 2 times", "red proof keeps the failure")
	_clear()

static func _result(verdict: int) -> Dictionary:
	return {
		"unit": "Door", "fixture": "opens-twice", "verdict": verdict,
		"checks": [GVTypes.Check.new("invariants", GVTypes.STATUS_FAIL, "opens-once", "door opened 2 times")],
	}

static func _clear() -> void:
	var da := DirAccess.open(DIR)
	if da == null:
		return
	for f in da.get_files():
		da.remove(f)
