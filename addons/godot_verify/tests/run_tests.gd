extends SceneTree

## THE KERNEL SELF-TEST RUNNER — the sibling of harness/matrix.gd, for the framework
## itself. The matrix proves a *game* meets policy; this proves the *kernel* that runs the
## matrix is correct. Run it with:
##
##   godot --headless --path <test-project> --script res://addons/godot_verify/tests/run_tests.gd
##   (or just ./run_tests.ps1 / ./run_tests.sh at the repo root)
##
## It discovers every `*.test.gd` beside it, calls each one's `static func run(t, tree)`,
## runs a built-in end-to-end runner test, prints a grid, and emits the machine-readable
## `TESTS_RESULT: GREEN|RED` sentinel the run scripts gate on (the raw exit code is
## unreliable on headless SceneTree teardown, exactly as for the matrix).

const TESTS_DIR := "res://addons/godot_verify/tests"
const GVTest := preload("res://addons/godot_verify/tests/gv_test.gd")
const SPEC_SUFFIX := ".test.gd"

func _initialize() -> void:
	_main()

var _sink: Object

func _main() -> void:
	_sink = GVRunner.open_error_sink()
	var code := await _run_all()
	GVRunner.close_error_sink(_sink)
	_sink = null
	# Static registries hold Callables that capture scripts and scenes; freeing them during
	# engine teardown corrupts the heap, so clear them while the engine is still up.
	GVRegistry.reset()
	# Let deferred frees flush before tearing down the custom main loop.
	await process_frame
	await process_frame
	quit(code)

func _run_all() -> int:
	var suites: Array = []

	# Step one frame so the SceneTree is live: nodes a sync suite adds to `root` are then
	# actually in-tree (is_inside_tree() == true), so group queries and the like resolve
	# synchronously. Before the first frame, add_child does not enter the tree.
	await process_frame

	# 1. Discovered synchronous unit-test suites (pure functions + in-memory nodes).
	var files := _find_tests(TESTS_DIR)
	files.sort()
	for path in files:
		var script: Variant = load(path)
		var t: Object = GVTest.new(path.get_file().replace(SPEC_SUFFIX, ""))
		suites.append(t)
		if script == null or not script.has_method("run"):
			t.ok(false, "suite did not load or has no static run(t, tree)")
			continue
		script.call("run", t, self)

	# 2. Built-in async integration test: the full mount -> act -> frames -> observe ->
	#    verdict loop, which needs real physics frames and so cannot be a sync suite.
	var integ: Object = GVTest.new("runner-integration")
	await _test_runner_integration(integ)
	await _test_error_capture(integ)
	suites.append(integ)

	return _report(suites)

# ---------------------------------------------------------------------------
# Reporting
# ---------------------------------------------------------------------------

func _report(suites: Array) -> int:
	var lines := PackedStringArray()
	lines.append("kernel self-tests")
	lines.append("=================")
	var total_pass := 0
	var total_fail := 0
	for t in suites:
		total_pass += t.passed
		total_fail += t.failures.size()
		var mark := "✓" if not t.has_failures() else "✗"
		lines.append("  %s %-24s %d passed, %d failed" % [mark, t.suite, t.passed, t.failures.size()])
		for f in t.failures:
			lines.append("      ↳ ✗ %s" % f)
	lines.append("")
	var green := total_fail == 0
	lines.append("%s  %d passed · %d failed  (%d suites)" % [
		("GREEN ✓" if green else "RED ✗"), total_pass, total_fail, suites.size(),
	])
	print("\n".join(lines))
	print("TESTS_RESULT: %s" % ("GREEN" if green else "RED"))
	return 0 if green else 1

# ---------------------------------------------------------------------------
# Built-in end-to-end runner test
# ---------------------------------------------------------------------------

## Drive a synthetic unit through GVRunner exactly as the matrix does: a scene factory,
## a fixture with a property override + an act() that presses input, N physics frames,
## and both a declarative assertion and a code_check. Proves the whole runtime pipeline —
## mount, override, signal counting, frame stepping, verdict roll-up — end to end.
func _test_runner_integration(t: Object) -> void:
	var unit := GVTypes.Unit.new("SelfTestBody", "self-test body")
	unit.build = func() -> Node:
		var body := preload("res://addons/godot_verify/tests/fixtures/moving_body.gd").new()
		body.set_meta("verify_unit", "SelfTestBody")
		return body
	unit.watch_signals = PackedStringArray(["moved"])

	var happy := GVTypes.Fixture.new("moves")
	happy.props = {"__frames": 3}
	happy.act = func(ctx: Dictionary) -> void:
		(ctx["root"] as Node).set("go", true)
	unit.fixtures.append(happy)

	var moved := GVTypes.Invariant.new("advances")
	moved.check = GVAssertions.compile({"kind": "property-equals", "property": "distance", "op": ">", "value": 0})
	unit.invariants.append(moved)
	var signalled := GVTypes.Invariant.new("emits-moved")
	signalled.check = GVAssertions.compile({"kind": "signal-emitted", "signal": "moved"})
	unit.invariants.append(signalled)

	GVRegistry.reset()
	GVVerifiers.register_all()
	var runner := GVRunner.new(GVPolicy.active(), _sink)
	var result: Dictionary = await runner.run_fixture(unit, happy, self)

	t.eq(result["verdict"], GVTypes.Verdict.PASS, "moving body over 3 frames should PASS")
	t.eq(result["observed"], true, "runtime cell is observed")
	# Every invariant that ran should be ok — collect any failing check details.
	var fail_details := ""
	for c in result["checks"]:
		if c.status == GVTypes.STATUS_FAIL:
			fail_details += "%s:%s " % [c.label, c.detail]
	t.eq(fail_details, "", "no failing checks in the happy cell")

## A fixture whose act() raises a script error must not pass `no-errors`. With the Godot 4.5+
## Logger sink the error is captured and the cell FAILs; on 4.4 there is no Logger, so the
## invariant must report SKIP rather than a false PASS.
func _test_error_capture(t: Object) -> void:
	var unit := GVTypes.Unit.new("SelfTestErrors")
	unit.build = func() -> Node: return Node.new()
	var broken := GVTypes.Fixture.new("calls-on-null")
	broken.act = func(_ctx: Dictionary) -> void: _call_on_null()
	unit.fixtures.append(broken)
	var clean := GVTypes.Invariant.new("clean")
	clean.check = GVAssertions.compile({"kind": "no-errors"})
	unit.invariants.append(clean)

	var result: Dictionary = await GVRunner.new(GVPolicy.active(), _sink).run_fixture(unit, broken, self)
	var details := ""
	for c in result["checks"]:
		details += "%s:%s " % [c.label, c.detail]
	if _sink == null:
		t.eq(result["verdict"], GVTypes.Verdict.SKIP, "no Logger: no-errors cell is SKIP, not PASS")
	else:
		t.eq(result["verdict"], GVTypes.Verdict.FAIL, "captured script error FAILs the cell")
		t.contains(details, "Nonexistent function", "the captured error text reaches the checks")

func _call_on_null() -> void:
	var nothing: Variant = null
	nothing.queue_free()

# ---------------------------------------------------------------------------
# Discovery
# ---------------------------------------------------------------------------

func _find_tests(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var da := DirAccess.open(dir)
	if da == null:
		return out
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		if not da.current_is_dir() and name.ends_with(SPEC_SUFFIX):
			out.append(dir.path_join(name))
		name = da.get_next()
	da.list_dir_end()
	return out
