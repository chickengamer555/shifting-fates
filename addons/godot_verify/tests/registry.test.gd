extends RefCounted

## Self-tests for GVRegistry — registration, duplicate rejection, family + allow-list
## filtering of verifiers, and the flat unit x fixture manifest.

static func run(t: Object, _tree: SceneTree) -> void:
	GVRegistry.reset()
	t.eq(GVRegistry.all_units().size(), 0, "reset clears units")
	GVRegistry.report_load_error("x")
	GVRegistry.reset()
	t.eq(GVRegistry.load_errors().size(), 0, "reset clears load errors")

	var u := GVTypes.Unit.new("U")
	u.fixtures.append(GVTypes.Fixture.new("f1"))
	var p := GVTypes.Fixture.new("f2")
	p.probe = true
	u.fixtures.append(p)
	u.expected_fail = PackedStringArray(["f2"])
	GVRegistry.register_unit(u)
	GVRegistry.register_unit(GVTypes.Unit.new("U"))  # duplicate id
	t.eq(GVRegistry.all_units().size(), 1, "duplicate unit id rejected")
	t.eq(GVRegistry.load_errors().size(), 1, "duplicate unit id recorded as a load error")
	t.contains(GVRegistry.load_errors()[0] if not GVRegistry.load_errors().is_empty() else "", "duplicate",
		"load error names the duplicate")
	t.eq(GVRegistry.unit_by_id("U").id, "U", "lookup by id")
	t.eq(GVRegistry.unit_by_id("nope"), null, "missing lookup -> null")

	# Manifest: one row per fixture; probe + expected_fail flags carried through.
	var man := GVRegistry.build_manifest()
	t.eq(man.size(), 2, "one manifest row per fixture")
	t.eq(man[1]["probe"], true, "probe flag carried")
	t.eq(man[1]["expected_fail"], true, "expected_fail flag carried")

	# Verifier filtering by family, then by the unit's optional allow-list.
	GVRegistry.reset()
	GVVerifiers.register_all()
	var all_static := GVRegistry.verifiers_for(GVTypes.Unit.new("X"), GVTypes.FAMILY_STATIC)
	t.is_true(all_static.size() >= 4, "several static verifiers registered")
	var restricted := GVTypes.Unit.new("Y")
	restricted.verifiers = PackedStringArray(["gdscript-style"])
	var only := GVRegistry.verifiers_for(restricted, GVTypes.FAMILY_STATIC)
	t.eq(only.size(), 1, "allow-list restricts to one verifier")
	t.eq(only[0].id, "gdscript-style", "the allowed verifier is the one kept")


	# An allow-list naming a verifier that does not exist, or allowing none, is BLOCKED:
	# the static cell would otherwise PASS on zero checks.
	var typo := GVTypes.Unit.new("Typo")
	typo.verifiers = PackedStringArray(["gdscript-style", "no-such-verifier"])
	t.eq(Array(GVRegistry.unknown_verifiers(typo)), ["no-such-verifier"], "unknown verifier ids listed")
	typo.script_paths = PackedStringArray(["res://addons/godot_verify/tests/fixtures/moving_body.gd"])
	var typo_static := GVRunner.new(GVPolicy.active()).run_static(typo)
	t.eq(typo_static["verdict"], GVTypes.Verdict.BLOCKED, "unknown verifier id blocks the static cell")
	t.contains(_details(typo_static), "no-such-verifier", "the blocked cell names the unknown id")

	var none := GVTypes.Unit.new("None")
	none.verifiers_declared = true
	none.script_paths = typo.script_paths
	t.eq(GVRegistry.verifiers_for(none, GVTypes.FAMILY_STATIC).size(), 0, "an empty allow-list allows none")
	var none_static := GVRunner.new(GVPolicy.active()).run_static(none)
	t.eq(none_static["verdict"], GVTypes.Verdict.BLOCKED, "no applicable static verifier blocks the cell")

	var runtime_only := GVTypes.Unit.new("RuntimeOnly")
	runtime_only.verifiers = PackedStringArray(["runtime-errors"])
	runtime_only.script_paths = typo.script_paths
	t.eq(GVRunner.new(GVPolicy.active()).run_static(runtime_only)["verdict"], GVTypes.Verdict.BLOCKED,
		"a list with no static verifier blocks the static cell")

	GVRegistry.reset()

static func _details(result: Dictionary) -> String:
	var out := ""
	for c in result["checks"]:
		out += "%s:%s " % [c.label, c.detail]
	return out
