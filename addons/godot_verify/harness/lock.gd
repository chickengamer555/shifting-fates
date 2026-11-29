class_name GVLock
extends RefCounted

## The lock over everything that decides what the matrix checks: every `*.contract.json`
## (fixtures, invariants, `expected_fail` lie-catchers, the per-unit `verifiers` list),
## every `*.verify.gd` glue file, the `verify/policy.gd` override, and the kernel's
## built-in verifier list (`verifiers/_registry.gd`). `run_matrix.sh --lock` records a
## sha256 per file in `verify/lock.json`; every run recomputes them, and any changed,
## added or removed file is a failing `[lock]` cell. Only a human re-locks
## (`--relock --reason`), and each re-lock is appended to `verify/lock-history.jsonl`.

const SCHEMA := 1
const LOCK_FILE := "verify/lock.json"
const HISTORY_FILE := "verify/lock-history.jsonl"
const LOCK_PATH := "res://" + LOCK_FILE
const HISTORY_PATH := "res://" + HISTORY_FILE
const VERIFY_DIR := "verify"
const LOCKED_SUFFIXES := [".contract.json", ".verify.gd"]
const POLICY_FILE := "verify/policy.gd"
const VERIFIER_LIST := "addons/godot_verify/verifiers/_registry.gd"

## Locked path (relative to `root`) -> sha256 of that file, for every locked file present.
static func compute(root: String = "res://") -> Dictionary:
	var out := {}
	for rel in _find(root, VERIFY_DIR):
		out[rel] = FileAccess.get_sha256(root.path_join(rel))
	for rel in [POLICY_FILE, VERIFIER_LIST]:
		if FileAccess.file_exists(root.path_join(rel)):
			out[rel] = FileAccess.get_sha256(root.path_join(rel))
	return out

## The lock document at `path`: {} when there is none, {"error": reason} when it is not a
## lock this kernel can read, else {schema, locked_at, files}.
static func load_lock(path: String = LOCK_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or not (parsed.get("files") is Dictionary):
		return {"error": "%s is not a lock file (expected {schema, files})" % path}
	if int(parsed.get("schema", 0)) != SCHEMA:
		return {"error": "%s has schema %s; this kernel reads schema %d"
			% [path, str(parsed.get("schema")), SCHEMA]}
	return parsed

## Every difference between the locked hashes and the current ones, sorted by path:
## [{file, change: "changed" | "added" | "removed"}].
static func diff(locked: Dictionary, current: Dictionary) -> Array:
	var paths := {}
	for rel in locked:
		paths[rel] = true
	for rel in current:
		paths[rel] = true
	var sorted_paths := paths.keys()
	sorted_paths.sort()
	var out: Array = []
	for rel in sorted_paths:
		if not current.has(rel):
			out.append({"file": rel, "change": "removed"})
		elif not locked.has(rel):
			out.append({"file": rel, "change": "added"})
		elif str(locked[rel]) != str(current[rel]):
			out.append({"file": rel, "change": "changed"})
	return out

## "a (changed), b (added)" — the drift on one line.
static func describe(changes: Array) -> String:
	var parts := PackedStringArray()
	for c in changes:
		parts.append("%s (%s)" % [c["file"], c["change"]])
	return ", ".join(parts)

static func write_lock(path: String, files: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({
		"schema": SCHEMA,
		"locked_at": Time.get_datetime_string_from_system(true),
		"files": files,
	}, "\t") + "\n")
	f.close()

## Append one {time, reason, changed} line to the re-lock history.
static func append_history(path: String, reason: String, changes: Array) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE
	var f := FileAccess.open(path, mode)
	f.seek_end()
	f.store_string(JSON.stringify({
		"time": Time.get_datetime_string_from_system(true),
		"reason": reason,
		"changed": changes,
	}) + "\n")
	f.close()

static func _find(root: String, rel_dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var da := DirAccess.open(root.path_join(rel_dir))
	if da == null:
		return out
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		var rel := rel_dir.path_join(name)
		if da.current_is_dir():
			if not name.begins_with("."):
				out.append_array(_find(root, rel))
		elif _is_locked(name):
			out.append(rel)
		name = da.get_next()
	da.list_dir_end()
	return out

static func _is_locked(file_name: String) -> bool:
	for suffix in LOCKED_SUFFIXES:
		if file_name.ends_with(suffix):
			return true
	return false
