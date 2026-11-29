extends RefCounted

## Self-tests for GVValidate — the structural silent-pass guards: a real lie-catcher must
## exist, and every only_fixtures / expected_fail reference must resolve to a declared
## fixture (otherwise an invariant quietly never runs, or a lie-catcher watches nothing).

static func run(t: Object, _tree: SceneTree) -> void:
	# A sound unit: a real probe lie-catcher and a resolvable only_fixtures reference.
	var good := GVTypes.Unit.new("Good")
	good.fixtures.append(GVTypes.Fixture.new("happy"))
	var probe := GVTypes.Fixture.new("lie")
	probe.probe = true
	good.fixtures.append(probe)
	var inv := GVTypes.Invariant.new("i")
	inv.only_fixtures = PackedStringArray(["happy"])
	good.invariants.append(inv)
	t.eq(Array(GVValidate.structural_issues(good)), [], "sound unit has no issues")

	# Fixtures but no lie-catcher.
	var no_lie := GVTypes.Unit.new("NoLie")
	no_lie.fixtures.append(GVTypes.Fixture.new("only"))
	var nl := GVValidate.structural_issues(no_lie)
	t.is_true(_any(nl, "lie-catcher"), "missing lie-catcher flagged")

	# Dangling only_fixtures reference.
	var dangling := GVTypes.Unit.new("Dangling")
	var p := GVTypes.Fixture.new("real")
	p.probe = true
	dangling.fixtures.append(p)
	var bad := GVTypes.Invariant.new("bad")
	bad.only_fixtures = PackedStringArray(["ghost"])
	dangling.invariants.append(bad)
	t.is_true(_any(GVValidate.structural_issues(dangling), "ghost"), "dangling only_fixtures flagged")

	# Dangling expected_fail: not a lie-catcher AND flagged as unresolved.
	var de := GVTypes.Unit.new("DE")
	de.fixtures.append(GVTypes.Fixture.new("happy"))
	de.expected_fail = PackedStringArray(["nope"])
	var de_issues := GVValidate.structural_issues(de)
	t.is_true(_any(de_issues, "nope"), "dangling expected_fail flagged")
	t.is_true(_any(de_issues, "lie-catcher"), "bogus expected_fail is not a lie-catcher")

	# expected_fail naming a real fixture IS a valid lie-catcher.
	var ok := GVTypes.Unit.new("OK")
	ok.fixtures.append(GVTypes.Fixture.new("h"))
	ok.fixtures.append(GVTypes.Fixture.new("liar"))
	ok.expected_fail = PackedStringArray(["liar"])
	t.eq(Array(GVValidate.structural_issues(ok)), [], "real expected_fail is a valid lie-catcher")

	# must_fail must name invariants that actually run on that fixture.
	var mf := GVTypes.Unit.new("MF")
	mf.fixtures.append(GVTypes.Fixture.new("h"))
	mf.fixtures.append(GVTypes.Fixture.new("liar"))
	mf.expected_fail = PackedStringArray(["liar"])
	var scoped := GVTypes.Invariant.new("happy-only")
	scoped.only_fixtures = PackedStringArray(["h"])
	mf.invariants.append(scoped)
	mf.invariants.append(GVTypes.Invariant.new("moves"))
	mf.must_fail = {"liar": PackedStringArray(["moves"])}
	t.eq(Array(GVValidate.structural_issues(mf)), [], "must_fail on a real, applicable invariant is sound")
	t.eq(Array(GVValidate.structural_warnings(mf)), [], "new-form expected_fail raises no warning")
	mf.must_fail = {"liar": PackedStringArray(["ghost"])}
	t.is_true(_any(GVValidate.structural_issues(mf), "ghost"), "must_fail on an unknown invariant flagged")
	mf.must_fail = {"liar": PackedStringArray(["happy-only"])}
	t.is_true(_any(GVValidate.structural_issues(mf), "happy-only"), "must_fail on an invariant scoped away flagged")

	# Old forms still work but are warned: a bare expected_fail id, and a probe with no expected_fail.
	t.is_true(_any(GVValidate.structural_warnings(ok), "must_fail"), "bare expected_fail id warned")
	t.is_true(_any(GVValidate.structural_warnings(good), "probe"), "probe-only lie-catcher warned")

	# A fixtureless unit (pure script/static) has nothing structural to prove.
	t.eq(Array(GVValidate.structural_issues(GVTypes.Unit.new("Script"))), [], "fixtureless unit is fine")

static func _any(issues: PackedStringArray, needle: String) -> bool:
	for s in issues:
		if needle in s:
			return true
	return false
