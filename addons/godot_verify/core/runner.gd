class_name GVRunner
extends RefCounted

## Mount → act → observe → verdict. The Godot analog of react-verify's `runner.ts`,
## with two entry points because Godot units have two observable surfaces:
##   * [method run_static]  — read the unit's .gd source, run the static verifiers.
##   * [method run_fixture] — instantiate the scene, drive it, run runtime verifiers.
##
## Instance (not static) so per-fixture input presses and signal counts stay isolated
## between cells. Create one GVRunner per matrix run.
##
## A result is a plain Dictionary:
##   { unit, fixture, family, verdict (GVTypes.Verdict), observed, checks (Array[Check]) }

## The counter lambda tolerates this many signal args; a signal declaring more is warned
## and left uncounted rather than raising an arg-count mismatch on connect.
const MAX_WATCHED_SIGNAL_ARGS := 5
const ERROR_SINK := "res://addons/godot_verify/core/error_sink/error_sink.gd"

var _policy: Dictionary
var _sink: Object

## `error_sink` comes from [method open_error_sink]; null means errors are not observed.
func _init(policy: Dictionary = {}, error_sink: Object = null) -> void:
	_policy = policy
	_sink = error_sink

## Register an in-process error sink, or return null on engines without `Logger` (< 4.5).
## OS.add_logger is reached through call() so this file still parses on 4.4.
static func open_error_sink() -> Object:
	if not ClassDB.class_exists("Logger"):
		return null
	var sink: Object = load(ERROR_SINK).new()
	OS.call("add_logger", sink)
	return sink

## Unregister a sink from [method open_error_sink] (before quit, so none outlives the engine).
static func close_error_sink(sink: Object) -> void:
	if sink != null:
		OS.call("remove_logger", sink)

# ---------------------------------------------------------------------------
# Static surface
# ---------------------------------------------------------------------------

## Run every static verifier over each source file the unit owns. One result per
## unit (not per fixture), keyed with fixture "" .
func run_static(unit: GVTypes.Unit) -> Dictionary:
	var checks: Array = []
	var observed := true
	var verifiers := GVRegistry.verifiers_for(unit, GVTypes.FAMILY_STATIC)
	var unknown := GVRegistry.unknown_verifiers(unit)
	if not unknown.is_empty():
		return _blocked_static(unit, "unknown verifier id(s): %s" % ", ".join(unknown))
	if verifiers.is_empty():
		return _blocked_static(unit, "no static verifier applies (verifiers: %s)" % str(Array(unit.verifiers)))
	for path in unit.script_paths:
		if not FileAccess.file_exists(path):
			checks.append(GVTypes.Check.new("static", GVTypes.STATUS_FAIL, "missing source", path))
			continue
		var text := FileAccess.get_file_as_string(path)
		var ctx := {
			"unit": unit,
			"source_path": path,
			"source_text": text,
			"policy": _policy,
		}
		for v in verifiers:
			var emitted: Array = v.run(ctx)
			for c in emitted:
				checks.append(c)
	if unit.script_paths.is_empty():
		observed = false
		checks.append(GVTypes.Check.new("static", GVTypes.STATUS_WARN, "blocked", "unit declares no script_paths"))
	return {
		"unit": unit.id,
		"fixture": "",
		"family": GVTypes.FAMILY_STATIC,
		"verdict": GVTypes.verdict_of(checks, observed),
		"observed": observed,
		"checks": checks,
	}

# ---------------------------------------------------------------------------
# Runtime surface
# ---------------------------------------------------------------------------

## Instantiate the unit's scene, apply the fixture's property overrides, run its
## act() setup, advance the requested number of physics frames, then run the runtime
## verifiers and the unit's invariants. Async: await it.
func run_fixture(unit: GVTypes.Unit, fixture: GVTypes.Fixture, tree: SceneTree) -> Dictionary:
	var checks: Array = []
	var pressed: Array = []
	var emitted: Dictionary = {}
	var errors: Array = []
	var warnings: Array = []

	# 1. Mount. A unit with no build factory cannot be observed at runtime. Errors raised
	#    before this cell (spec loading, earlier cells' teardown) are not this cell's.
	_drain_sink()
	if not unit.build.is_valid():
		return _blocked(unit, fixture, "unit declares no build() scene factory")
	var unknown := GVRegistry.unknown_verifiers(unit)
	if not unknown.is_empty():
		return _blocked(unit, fixture, "unknown verifier id(s): %s" % ", ".join(unknown))
	var root: Node = unit.build.call()
	if root == null:
		return _blocked(unit, fixture, "build() returned null")
	tree.root.add_child(root)

	# 2. Apply fixture property overrides onto the root. A direct key that targets no real
	#    property (a typo, or a property that actually lives on a child) would otherwise be
	#    silently dropped — and the cell could then pass or fail for the wrong reason — so
	#    surface it as a warning. Reserved harness keys (e.g. __frames) are skipped.
	for key in fixture.props:
		if key.begins_with("__"):
			continue
		if ":" in key:
			root.set_indexed(NodePath(key), fixture.props[key])
		elif key in root:
			root.set(key, fixture.props[key])
		else:
			checks.append(GVTypes.Check.new("fixture", GVTypes.STATUS_WARN, "override ignored",
				"fixture '%s' sets '%s' but the root exposes no such property" % [fixture.id, key]))

	# 3. Wire signal counting for any watched signals. A signal declaring more args than the
	#    counter tolerates would raise an arg-count mismatch on connect, so guard and warn
	#    rather than let it error mid-run.
	var counters: Array = []
	for sig in unit.watch_signals:
		if not root.has_signal(sig):
			continue
		if _signal_arg_count(root, sig) > MAX_WATCHED_SIGNAL_ARGS:
			checks.append(GVTypes.Check.new("runner", GVTypes.STATUS_WARN, "signal not counted",
				"signal '%s' declares over %d args; not watched" % [sig, MAX_WATCHED_SIGNAL_ARGS]))
			continue
		var counter := _make_signal_counter(sig, emitted)
		root.connect(sig, counter)
		counters.append({"signal": sig, "callable": counter})

	# 4. Build the context handed to act() and to every invariant/verifier.
	var ctx := {
		"unit": unit,
		"fixture": fixture,
		"root": root,
		"tree": tree,
		"contract": GVContract.read(root),
		"errors": errors,
		"warnings": warnings,
		"errors_observed": _sink != null,
		"emitted": emitted,
		"policy": _policy,
		"press": func(action: String) -> void:
			pressed.append(action)
			Input.action_press(action),
	}

	# 5. Let the scene settle one frame, run act() setup, then step physics frames.
	await tree.physics_frame
	if fixture.act.is_valid():
		fixture.act.call(ctx)
	var frames: int = int(fixture.props.get("__frames", 1))
	for _i in range(maxi(frames, 1)):
		await tree.physics_frame
	var captured := _drain_sink()
	errors.append_array(captured["errors"])
	warnings.append_array(captured["warnings"])

	# 6. Observe: runtime verifiers, then invariants.
	for v in GVRegistry.verifiers_for(unit, GVTypes.FAMILY_RUNTIME):
		for c in v.run(ctx):
			checks.append(c)
	for inv in unit.invariants_for(fixture.id):
		checks.append(_run_invariant(inv, ctx, fixture.probe))

	# 7. Teardown: release input, disconnect counters, free the scene.
	for action in pressed:
		if Input.is_action_pressed(action):
			Input.action_release(action)
	for c in counters:
		root.disconnect(c["signal"], c["callable"])
	# Free synchronously so nothing is left pending when the matrix tears down.
	root.free()

	return {
		"unit": unit.id,
		"fixture": fixture.id,
		"family": GVTypes.FAMILY_RUNTIME,
		"verdict": GVTypes.verdict_of(checks, true),
		"observed": true,
		"checks": checks,
	}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _run_invariant(inv: GVTypes.Invariant, ctx: Dictionary, probe: bool) -> GVTypes.Check:
	if not inv.check.is_valid():
		return GVTypes.Check.new("invariants", GVTypes.STATUS_FAIL, inv.id, "invariant has no check wired")
	var outcome: Variant = inv.check.call(ctx)
	if outcome is bool and outcome:
		var status := GVTypes.STATUS_PROBE if probe else GVTypes.STATUS_OK
		return GVTypes.Check.new("invariants", status, inv.id, inv.description)
	if outcome is Dictionary and outcome.has("skip"):
		return GVTypes.Check.new("invariants", GVTypes.STATUS_SKIP, inv.id, str(outcome["skip"]))
	var detail: String = str(outcome) if outcome is String else "invariant returned false"
	return GVTypes.Check.new("invariants", GVTypes.STATUS_FAIL, inv.id, detail)

func _drain_sink() -> Dictionary:
	if _sink == null:
		return {"errors": [], "warnings": []}
	return _sink.call("drain")

func _blocked(unit: GVTypes.Unit, fixture: GVTypes.Fixture, reason: String) -> Dictionary:
	return {
		"unit": unit.id,
		"fixture": fixture.id,
		"family": GVTypes.FAMILY_RUNTIME,
		"verdict": GVTypes.Verdict.BLOCKED,
		"observed": false,
		"checks": [GVTypes.Check.new("runner", GVTypes.STATUS_WARN, "blocked", reason)],
	}

func _blocked_static(unit: GVTypes.Unit, reason: String) -> Dictionary:
	return {
		"unit": unit.id,
		"fixture": "",
		"family": GVTypes.FAMILY_STATIC,
		"verdict": GVTypes.Verdict.BLOCKED,
		"observed": false,
		"checks": [GVTypes.Check.new("static", GVTypes.STATUS_WARN, "blocked", reason)],
	}

func _make_signal_counter(sig: String, emitted: Dictionary) -> Callable:
	# Optional params up to MAX_WATCHED_SIGNAL_ARGS so signals of any realistic arity
	# connect without a mismatch; the body just tallies emissions per signal name.
	return func(_a1 = null, _a2 = null, _a3 = null, _a4 = null, _a5 = null) -> void:
		emitted[sig] = emitted.get(sig, 0) + 1

func _signal_arg_count(node: Object, sig: String) -> int:
	for s in node.get_signal_list():
		if s["name"] == sig:
			return (s["args"] as Array).size()
	return 0
