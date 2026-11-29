extends RefCounted

## Self-tests for GVContractLoader — the completeness gate that stops a code:true invariant
## from silently passing when glue forgets its predicate, plus the small load mechanics
## (signal registration, frames -> __frames) the runner depends on.

static func run(t: Object, _tree: SceneTree) -> void:
	# code:true WITHOUT a matching glue check -> wired to a failing predicate, never silent.
	GVRegistry.reset()
	var unit := GVContractLoader.register_from_contract({
		"id": "Gate", "kind": "scene",
		"fixtures": [{"id": "f"}],
		"invariants": [{"id": "needs_code", "code": true}],
	}, {})
	var inv: GVTypes.Invariant = unit.invariants[0]
	t.is_true(inv.check.is_valid(), "unwired code invariant still has a predicate")
	var out: Variant = inv.check.call({})
	t.is_true(out is String, "unwired code invariant fails, not silently passes")
	t.contains(out, "not wired", "failure explains it is unwired")

	# A properly wired code check is used as-is.
	GVRegistry.reset()
	var unit2 := GVContractLoader.register_from_contract({
		"id": "Gate2", "kind": "scene",
		"fixtures": [{"id": "f"}],
		"invariants": [{"id": "ok_code", "code": true}],
	}, {"code_checks": {"ok_code": func(_ctx): return true}})
	t.eq(unit2.invariants[0].check.call({}), true, "wired code check is used")

	# A signal-emitted assertion auto-registers the signal for counting.
	GVRegistry.reset()
	var unit3 := GVContractLoader.register_from_contract({
		"id": "Sig", "kind": "scene",
		"fixtures": [{"id": "f"}],
		"invariants": [{"id": "s", "assertion": {"kind": "signal-emitted", "signal": "died"}}],
	}, {})
	t.eq(Array(unit3.watch_signals), ["died"], "signal-emitted registers a watched signal")

	# frames is lifted into props.__frames for the runner (authors never write __frames).
	GVRegistry.reset()
	var unit4 := GVContractLoader.register_from_contract({
		"id": "Fr", "kind": "scene",
		"fixtures": [{"id": "f", "frames": 7}],
		"invariants": [{"id": "x", "assertion": {"kind": "no-errors"}}],
	}, {})
	t.eq(unit4.fixtures[0].props.get("__frames"), 7, "frames lifted to __frames")

	# expected_fail accepts the old bare id and the new {fixture, must_fail} form side by side.
	GVRegistry.reset()
	var unit5 := GVContractLoader.register_from_contract({
		"id": "Lies", "kind": "scene",
		"expected_fail": ["old", {"fixture": "new", "must_fail": ["moves"]}],
		"fixtures": [
			{"id": "old"}, {"id": "new"},
			{"id": "bug", "repro": true, "reported": "it never moves"},
		],
		"invariants": [{"id": "moves", "assertion": {"kind": "no-errors"}}],
	}, {})
	t.eq(Array(unit5.expected_fail), ["old", "new"], "both expected_fail forms name their fixture")
	t.eq(Array(unit5.must_fail.get("new", PackedStringArray())), ["moves"], "must_fail ids kept per fixture")
	t.is_false(unit5.must_fail.has("old"), "bare id has no must_fail")
	t.is_true(unit5.fixture_by_id("bug").repro, "repro tag parsed")
	t.eq(unit5.fixture_by_id("bug").reported, "it never moves", "reported words kept verbatim")

	# A contract file that is missing or not JSON is a load error, not a silent skip.
	GVRegistry.reset()
	GVContractLoader.register_from_file("res://no/such.contract.json", {})
	t.eq(GVRegistry.load_errors().size(), 1, "missing contract file recorded as a load error")

	# script_paths come from the contract only: glue that sets them is a load error and is ignored.
	GVRegistry.reset()
	var unit6 := GVContractLoader.register_from_contract({
		"id": "Redirect", "kind": "scene", "script_paths": ["res://real.gd"],
		"fixtures": [{"id": "f"}],
		"invariants": [{"id": "x", "assertion": {"kind": "no-errors"}}],
	}, {"script_paths": ["res://decoy.gd"]})
	t.eq(Array(unit6.script_paths), ["res://real.gd"], "glue cannot redirect script_paths")
	t.eq(GVRegistry.load_errors().size(), 1, "glue setting script_paths is a load error")
	t.contains(GVRegistry.load_errors()[0] if not GVRegistry.load_errors().is_empty() else "",
		"script_paths", "the load error names script_paths")

	# An explicit empty verifier list is kept apart from "no list" (which means all).
	GVRegistry.reset()
	var listed := GVContractLoader.register_from_contract({"id": "None", "verifiers": []}, {})
	var unlisted := GVContractLoader.register_from_contract({"id": "All"}, {})
	t.is_true(listed.verifiers_declared, "an explicit verifiers list is recorded as declared")
	t.is_false(unlisted.verifiers_declared, "no verifiers key means every verifier")

	GVRegistry.reset()
