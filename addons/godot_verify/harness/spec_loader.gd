class_name GVSpecLoader
extends RefCounted

## Discovers and registers unit specs. The convention (the GDScript stand-in for
## react-verify's auto-imported `*.verify.ts`): every spec file is named
## `<Unit>.verify.gd`, extends RefCounted, and exposes `static func register() -> void`
## that calls GVContractLoader to register its unit. The matrix calls
## [method load_all] once, before running.

const SPEC_SUFFIX := ".verify.gd"
const CONTRACT_SUFFIX := ".contract.json"

## Recursively find and register every spec under `dir`. Returns the registered count.
## Every problem — a spec that won't load, a spec with no register(), a contract that no
## glue registered — is reported to [method GVRegistry.report_load_error], which the matrix
## turns into a failing cell.
static func load_all(dir: String = "res://verify/specs") -> int:
	var count := 0
	for path in _find(dir, SPEC_SUFFIX):
		var script: Variant = load(path)
		if script == null:
			GVRegistry.report_load_error("GVSpecLoader: failed to load spec %s" % path)
			continue
		if not script.has_method("register"):
			GVRegistry.report_load_error("GVSpecLoader: spec %s has no static register()" % path)
			continue
		script.call("register")
		count += 1
	for path in _find(dir, CONTRACT_SUFFIX):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var unit_id := str(parsed.get("id", "")) if parsed is Dictionary else ""
		if GVRegistry.unit_by_id(unit_id) == null:
			GVRegistry.report_load_error("GVSpecLoader: contract %s (id '%s') was not registered by any glue"
				% [path, unit_id])
	return count

static func _find(dir: String, suffix: String) -> PackedStringArray:
	var out := PackedStringArray()
	var da := DirAccess.open(dir)
	if da == null:
		return out
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		var full := dir.path_join(name)
		if da.current_is_dir() and not name.begins_with("."):
			out.append_array(_find(full, suffix))
		elif name.ends_with(suffix):
			out.append(full)
		name = da.get_next()
	da.list_dir_end()
	return out
