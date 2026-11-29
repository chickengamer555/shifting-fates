class_name GVReporter
extends RefCounted

## Renders matrix results into a human grid and a machine summary. Mirrors
## react-verify's Report: one source of truth, rendered for CI logs and for the
## /verify command. Applies the lie-catcher inversion: a fixture listed in a unit's
## expected_fail is GREEN precisely when it FAILED — and, when the contract names
## must_fail invariants, only when those are among the failures.

## results: Array of result dicts from GVRunner.
## Returns { text, line, green, failing, counts: {pass, fail, blocked, skip, warn,
## lie_caught, lie_missed} }. `failing` holds one {unit, fixture, verdict, reason} per bad
## cell; `line` is the one-line summary. Zero cells is RED: an empty matrix proves nothing.
static func summarize(results: Array) -> Dictionary:
	var lines := PackedStringArray()
	var counts := {"pass": 0, "fail": 0, "blocked": 0, "skip": 0, "warn": 0, "lie_caught": 0, "lie_missed": 0}
	var green := not results.is_empty()
	var failing: Array = []
	var by_unit := {}
	for r in results:
		by_unit.get_or_add(r["unit"], []).append(r)

	lines.append("verify matrix")
	lines.append("=============")
	for unit_id in by_unit:
		lines.append("")
		lines.append("• %s" % unit_id)
		for r in by_unit[unit_id]:
			var v: int = r["verdict"]
			var expected_fail: bool = r.get("expected_fail", false)
			var uncaught := _uncaught(r) if expected_fail else PackedStringArray()
			var cell_ok := _cell_ok(v, expected_fail) and uncaught.is_empty()
			var label: String = r["fixture"] if r["fixture"] != "" else "[static]"
			if not cell_ok:
				green = false
				failing.append({
					"unit": unit_id, "fixture": label,
					"verdict": GVTypes.verdict_to_string(v), "reason": _reason(r, uncaught),
				})
			_tally(counts, v, expected_fail, cell_ok)
			var probe: String = "🔍 " if r.get("probe", false) else ""
			var verdict_str := GVTypes.verdict_to_string(v)
			var mark := "✓" if cell_ok else "✗"
			var note := ""
			if expected_fail:
				note = "  (expected-fail: lie %s)" % ("caught" if cell_ok else "MISSED")
			lines.append("    %s %s%-20s %-7s%s" % [mark, probe, label, verdict_str, note])
			# Surface FAILs and WARNs alike: warnings (past-tense hints, missing verify
			# metadata, the reason behind a BLOCKED cell) used to be computed and dropped,
			# so a ✗/BLOCKED could show with no cause. They never flip the verdict.
			for c in r["checks"]:
				if c.status == GVTypes.STATUS_FAIL:
					lines.append("        ↳ ✗ [%s] %s — %s" % [c.verifier, c.label, c.detail])
				elif c.status == GVTypes.STATUS_WARN:
					counts["warn"] += 1
					lines.append("        ↳ ⚠ [%s] %s — %s" % [c.verifier, c.label, c.detail])
				elif c.status == GVTypes.STATUS_SKIP:
					lines.append("        ↳ – [%s] %s — %s" % [c.verifier, c.label, c.detail])

	if results.is_empty():
		lines.append("")
		lines.append("no cells ran")
	var line := "%s  %d pass · %d fail · %d blocked · %d skip · %d warn · lies %d/%d caught" % [
		("GREEN ✓" if green else "RED ✗"),
		counts["pass"], counts["fail"], counts["blocked"], counts["skip"], counts["warn"],
		counts["lie_caught"], counts["lie_caught"] + counts["lie_missed"],
	]
	lines.append("")
	lines.append(line)
	return {"text": "\n".join(lines), "line": line, "green": green, "failing": failing, "counts": counts}

## The must_fail invariants of an expected_fail cell that did NOT fail.
static func _uncaught(r: Dictionary) -> PackedStringArray:
	var failed := {}
	for c in r["checks"]:
		if c.status == GVTypes.STATUS_FAIL:
			failed[c.label] = true
	var out := PackedStringArray()
	for inv_id in r.get("must_fail", PackedStringArray()):
		if not failed.has(inv_id):
			out.append(inv_id)
	return out

static func _reason(r: Dictionary, uncaught: PackedStringArray) -> String:
	if r.get("expected_fail", false):
		if not uncaught.is_empty():
			return "lie missed: must_fail %s did not fail" % ", ".join(uncaught)
		return "lie missed: expected to FAIL but was %s" % GVTypes.verdict_to_string(r["verdict"])
	for c in r["checks"]:
		if c.status == GVTypes.STATUS_FAIL:
			return "%s: %s" % [c.label, c.detail]
	for c in r["checks"]:
		if c.status == GVTypes.STATUS_WARN:
			return "%s: %s" % [c.label, c.detail]
	return GVTypes.verdict_to_string(r["verdict"])

static func _cell_ok(v: int, expected_fail: bool) -> bool:
	if expected_fail:
		return v == GVTypes.Verdict.FAIL
	return v == GVTypes.Verdict.PASS or v == GVTypes.Verdict.SKIP

static func _tally(counts: Dictionary, v: int, expected_fail: bool, cell_ok: bool) -> void:
	if expected_fail:
		if cell_ok:
			counts["lie_caught"] += 1
		else:
			counts["lie_missed"] += 1
		return
	match v:
		GVTypes.Verdict.PASS: counts["pass"] += 1
		GVTypes.Verdict.FAIL: counts["fail"] += 1
		GVTypes.Verdict.BLOCKED: counts["blocked"] += 1
		GVTypes.Verdict.SKIP: counts["skip"] += 1
