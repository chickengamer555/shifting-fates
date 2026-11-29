class_name GVRedproof
extends RefCounted

## Repro-first evidence. A fixture tagged `"repro": true` reproduces a reported bug (its
## `"reported"` field keeps the user's words). The matrix records every FAIL of such a
## fixture as JSON under the redproof dir; run with `--require-red`, it turns any repro
## fixture without a record into a failing cell. A bug can therefore only be called fixed
## once its reproduction has been seen RED.

const DIR := "res://.verify/redproof"

static func path_for(dir: String, unit_id: String, fixture_id: String) -> String:
	return dir.path_join("%s-%s.json" % [unit_id, fixture_id])

## Record `result` as the red proof for `fixture` when, and only when, it FAILED.
static func record(dir: String, unit: GVTypes.Unit, fixture: GVTypes.Fixture, result: Dictionary,
		nonce: String) -> void:
	if result["verdict"] != GVTypes.Verdict.FAIL:
		return
	var reasons := PackedStringArray()
	for c in result["checks"]:
		if c.status == GVTypes.STATUS_FAIL:
			reasons.append("%s: %s" % [c.label, c.detail])
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path_for(dir, unit.id, fixture.id), FileAccess.WRITE)
	f.store_string(JSON.stringify({
		"unit": unit.id,
		"fixture": fixture.id,
		"reported": fixture.reported,
		"nonce": nonce,
		"recorded": Time.get_datetime_string_from_system(true),
		"reasons": reasons,
	}, "\t"))
	f.close()

## "unit/fixture" for every repro fixture in `units` that has no recorded red proof.
static func missing(dir: String, units: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for u in units:
		for f in u.fixtures:
			if f.repro and not FileAccess.file_exists(path_for(dir, u.id, f.id)):
				out.append("%s/%s" % [u.id, f.id])
	return out
