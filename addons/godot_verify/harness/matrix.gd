extends SceneTree

## THE ORACLE. The headless CI runner — the Godot analog of react-verify's
## `matrix.test.ts` under vitest. Run it through `run_matrix.sh`, which passes a fresh nonce
## and trusts nothing but the result file this script writes:
##
##   godot --headless --fixed-fps 60 --script res://addons/godot_verify/harness/matrix.gd \
##       -- --nonce=<n> [--unit=A,B] [--require-red] [--tier=quick|standard]
##       [--lock | --relock --reason=<text>]
##
## It registers the built-in verifiers, applies the project policy override, loads every
## spec under res://verify/specs, checks the lock (GVLock), runs each unit's static checks
## and each fixture's runtime checks, enforces the structural rules, prints the grid, and
## writes RESULT_PATH:
##   { nonce, verdict, summary, counts, cells (the failing ones), load_errors, units_run,
##     elapsed, error_capture, tier, lock: {status, files, drift}, policy_overrides }
## Anything that failed to load (a spec that won't parse, a contract no glue registered, a
## duplicate unit id) is a failing cell, and a run in which nothing ran is RED. Lock drift is
## a failing [lock] cell in any tier; a missing lock is allowed only in the quick tier and
## makes a standard run BLOCKED. With --lock / --relock it writes the lock instead of
## running, and the verdict is LOCKED (written) or BLOCKED (refused).

const POLICY_OVERRIDE := "res://verify/policy.gd"
const SPECS_DIR := "res://verify/specs"
const RESULT_PATH := "res://.verify/result.json"
const TIER_QUICK := "quick"
const TIER_STANDARD := "standard"

func _initialize() -> void:
	_run_main()

func _run_main() -> void:
	var code := await _execute()
	# Units hold Callables that capture glue scripts and preloaded scenes in static state.
	# Freeing them during engine teardown corrupted the heap (exit 134/139 after a correct
	# run), so release them while the engine is still up.
	GVRegistry.reset()
	await process_frame
	await process_frame
	quit(code)

func _execute() -> int:
	var started := Time.get_ticks_msec()
	var args := _args()
	if args["lock_mode"] != "":
		return _lock_command(args)
	GVRegistry.reset()
	GVVerifiers.register_all()
	_apply_policy_override()
	GVSpecLoader.load_all(SPECS_DIR)

	var load_errors := GVRegistry.load_errors()
	var results: Array = []
	for message in load_errors:
		results.append(_fail_row("[load]", "error", message))
	var lock := _check_lock(args["tier"], results)
	var units := _selected_units(args["units"], results)

	var sink := GVRunner.open_error_sink()
	var runner := GVRunner.new(GVPolicy.active(), sink)
	for unit in units:
		# Static surface (once per unit).
		var static_result := runner.run_static(unit)
		static_result["probe"] = false
		static_result["expected_fail"] = false
		results.append(static_result)

		var structure := _structure_row(unit)
		if not structure.is_empty():
			results.append(structure)

		# Runtime surface (per fixture).
		for fixture in unit.fixtures:
			var result := await runner.run_fixture(unit, fixture, self)
			result["probe"] = fixture.probe
			result["expected_fail"] = fixture.id in unit.expected_fail
			result["must_fail"] = unit.must_fail.get(fixture.id, PackedStringArray())
			if fixture.repro:
				GVRedproof.record(GVRedproof.DIR, unit, fixture, result, args["nonce"])
			results.append(result)
	GVRunner.close_error_sink(sink)

	if args["require_red"]:
		for cell in GVRedproof.missing(GVRedproof.DIR, units):
			results.append(_fail_row(cell.get_slice("/", 0), cell.substr(cell.find("/") + 1),
				"repro fixture has no recorded RED in %s; run it before the fix so it is seen failing"
				% GVRedproof.DIR))

	var summary := GVReporter.summarize(results)
	if sink == null:
		print("note: Godot %s has no Logger, so runtime errors are not captured per fixture; "
			% Engine.get_version_info()["string"] + "run_matrix.sh scans the log instead")
	var overrides := " · ".join(GVPolicy.overrides())
	if overrides != "":
		print("policy overrides: %s" % overrides)
	print(summary["text"])
	var verdict := "GREEN" if summary["green"] else "RED"
	if lock["status"] == "missing":
		verdict = "BLOCKED"
	_write_result({
		"nonce": args["nonce"],
		"verdict": verdict,
		"summary": summary["line"],
		"counts": summary["counts"],
		"cells": summary["failing"],
		"load_errors": load_errors,
		"units_run": units.size(),
		"elapsed": snappedf((Time.get_ticks_msec() - started) / 1000.0, 0.01),
		"error_capture": sink != null,
		"tier": args["tier"],
		"lock": lock,
		"policy_overrides": overrides,
	})
	return 0 if verdict == "GREEN" else 1

## User args after `--`: --nonce=<n>, --unit=A,B, --require-red, --tier=<t>, --lock,
## --relock, --reason=<text>.
func _args() -> Dictionary:
	var out := {"nonce": "", "units": PackedStringArray(), "require_red": false,
		"tier": TIER_STANDARD, "lock_mode": "", "reason": ""}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--nonce="):
			out["nonce"] = arg.trim_prefix("--nonce=")
		elif arg.begins_with("--unit="):
			out["units"] = arg.trim_prefix("--unit=").split(",", false)
		elif arg == "--require-red":
			out["require_red"] = true
		elif arg.begins_with("--tier="):
			out["tier"] = arg.trim_prefix("--tier=")
		elif arg == "--lock" or arg == "--relock":
			out["lock_mode"] = arg.trim_prefix("--")
		elif arg.begins_with("--reason="):
			out["reason"] = arg.trim_prefix("--reason=")
	return out

## Compare the locked hashes with the files on disk. Drift (or an unreadable lock) is a
## failing [lock] row; a missing lock is a BLOCKED row unless the tier is quick.
func _check_lock(tier: String, results: Array) -> Dictionary:
	var current := GVLock.compute()
	var doc := GVLock.load_lock()
	var lock := {"status": "ok", "files": current, "drift": []}
	if doc.is_empty():
		lock["status"] = "none" if tier == TIER_QUICK else "missing"
		if tier != TIER_QUICK:
			results.append(_row("[lock]", "missing", [GVTypes.Check.new("lock", GVTypes.STATUS_WARN,
				"missing", "no %s; agree the contracts, then run ./run_matrix.sh --lock "
				% GVLock.LOCK_FILE + "(or pass --tier quick for an unlocked quick build)")], false))
		return lock
	if doc.has("error"):
		lock["status"] = "invalid"
		results.append(_fail_row("[lock]", "invalid", str(doc["error"])))
		return lock
	var drift := GVLock.diff(doc["files"], current)
	if not drift.is_empty():
		lock["status"] = "drift"
		lock["drift"] = drift
		results.append(_fail_row("[lock]", "drift", "locked files changed: %s. Never edit a locked "
			% GVLock.describe(drift) + "file to get green; a human re-locks with --relock --reason"))
	return lock

## --lock writes the lock when there is none (or it already matches); with drift it refuses
## and points at --relock. --relock rewrites it and appends the change to the history.
func _lock_command(args: Dictionary) -> int:
	var current := GVLock.compute()
	var doc := GVLock.load_lock()
	var drift := GVLock.diff(doc.get("files", {}) if not doc.has("error") else {}, current)
	var verdict := "LOCKED"
	var line := ""
	if args["lock_mode"] == "relock":
		if str(args["reason"]).strip_edges() == "":
			verdict = "BLOCKED"
			line = "--relock needs --reason \"<why the locked files changed>\""
		else:
			GVLock.write_lock(GVLock.LOCK_PATH, current)
			GVLock.append_history(GVLock.HISTORY_PATH, args["reason"], drift)
			line = "RELOCKED  %d file%s (%s): %s · logged to %s" % [drift.size(),
				"" if drift.size() == 1 else "s", args["reason"],
				GVLock.describe(drift) if not drift.is_empty() else "no changes",
				GVLock.HISTORY_FILE]
	elif doc.has("error"):
		verdict = "BLOCKED"
		line = "%s; replace it with --relock --reason \"<why>\"" % doc["error"]
	elif not doc.is_empty() and not drift.is_empty():
		verdict = "BLOCKED"
		line = "%s exists and %s drifted; a human re-locks with --relock --reason \"<why>\"" % [
			GVLock.LOCK_FILE, GVLock.describe(drift)]
	elif not doc.is_empty():
		line = "LOCKED  %s unchanged, %d files" % [GVLock.LOCK_FILE, current.size()]
	else:
		GVLock.write_lock(GVLock.LOCK_PATH, current)
		line = "LOCKED  %d files -> %s" % [current.size(), GVLock.LOCK_FILE]
	if verdict == "BLOCKED":
		line = "BLOCKED  " + line
	print(line)
	_write_result({
		"nonce": args["nonce"],
		"verdict": verdict,
		"summary": line,
		"lock": {"status": "written" if verdict == "LOCKED" else "refused", "files": current,
			"drift": drift},
	})
	return 0 if verdict == "LOCKED" else 2

## Every registered unit, or only the `wanted` ids; an id that matches nothing is a failing row.
func _selected_units(wanted: PackedStringArray, results: Array) -> Array:
	if wanted.is_empty():
		return GVRegistry.all_units()
	var out: Array = []
	for unit_id in wanted:
		var unit := GVRegistry.unit_by_id(unit_id)
		if unit == null:
			results.append(_fail_row("[load]", "error", "--unit names '%s', which no spec registers" % unit_id))
		else:
			out.append(unit)
	return out

func _apply_policy_override() -> void:
	if not FileAccess.file_exists(POLICY_OVERRIDE):
		return
	var script: Variant = load(POLICY_OVERRIDE)
	if script == null or not script.has_method("apply"):
		GVRegistry.report_load_error("matrix: %s did not load or has no static apply()" % POLICY_OVERRIDE)
		return
	script.call("apply")

## The unit's structural cell: FAIL on any issue, PASS carrying the warnings, or {} if clean.
func _structure_row(unit: GVTypes.Unit) -> Dictionary:
	var checks: Array = []
	for issue in GVValidate.structural_issues(unit):
		checks.append(GVTypes.Check.new("structure", GVTypes.STATUS_FAIL, "structure", issue))
	for warning in GVValidate.structural_warnings(unit):
		checks.append(GVTypes.Check.new("structure", GVTypes.STATUS_WARN, "structure", warning))
	if checks.is_empty():
		return {}
	return _row(unit.id, "[structure]", checks)

func _fail_row(unit_id: String, fixture: String, reason: String) -> Dictionary:
	return _row(unit_id, fixture, [GVTypes.Check.new("structure", GVTypes.STATUS_FAIL, fixture, reason)])

func _row(unit_id: String, fixture: String, checks: Array, observed: bool = true) -> Dictionary:
	return {
		"unit": unit_id,
		"fixture": fixture,
		"family": "structure",
		"verdict": GVTypes.verdict_of(checks, observed),
		"observed": observed,
		"probe": false,
		"expected_fail": false,
		"checks": checks,
	}

## Write and close (so flush) the result before quitting: the wrapper reads only this file,
## so a teardown crash or swallowed stdout can no longer lose or fake the verdict.
func _write_result(doc: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(RESULT_PATH.get_base_dir())
	var f := FileAccess.open(RESULT_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc, "\t"))
	f.close()
