extends RefCounted

## Self-tests for GVLock — the sha256 lock over everything that defines what the matrix
## checks (contracts, glue, the policy override, the built-in verifier list). Any change,
## addition or removal of a locked file must show up as drift.

const ROOT := "user://gv_selftest_lock"

static func run(t: Object, _tree: SceneTree) -> void:
	_clear(ROOT)
	_put("verify/specs/A.contract.json", "{\"id\": \"A\"}")
	_put("verify/specs/A.verify.gd", "extends RefCounted\n")
	_put("verify/specs/sub/B.contract.json", "{\"id\": \"B\"}")
	_put("verify/policy.gd", "extends RefCounted\n")
	_put("verify/notes.md", "not locked")
	_put("verify/specs/A.verify.gd.uid", "uid://x")
	_put("addons/godot_verify/verifiers/_registry.gd", "class_name GVVerifiers\n")
	_put("addons/godot_verify/verifiers/static_typing.gd", "not the list")

	var files := GVLock.compute(ROOT)
	t.eq(_sorted(files.keys()), [
		"addons/godot_verify/verifiers/_registry.gd",
		"verify/policy.gd",
		"verify/specs/A.contract.json",
		"verify/specs/A.verify.gd",
		"verify/specs/sub/B.contract.json",
	], "contracts, glue, policy and the verifier list are locked; nothing else")
	t.eq(files.get("verify/policy.gd"), FileAccess.get_sha256(ROOT.path_join("verify/policy.gd")),
		"each entry is the file's sha256")

	# Round trip: the written lock reads back with its schema and the same hashes.
	var lock_path := ROOT.path_join("verify/lock.json")
	t.eq(GVLock.load_lock(lock_path), {}, "a missing lock reads as empty")
	GVLock.write_lock(lock_path, files)
	var doc := GVLock.load_lock(lock_path)
	t.eq(doc.get("schema"), GVLock.SCHEMA, "lock carries its schema version")
	t.eq(doc.get("files"), files, "lock keeps every hash")
	t.eq(GVLock.diff(doc["files"], GVLock.compute(ROOT)), [], "writing the lock does not drift it")

	# Changed, added and removed files are all drift, reported in path order.
	_put("verify/specs/A.contract.json", "{\"id\": \"A\", \"fixtures\": []}")
	_put("verify/specs/C.verify.gd", "extends RefCounted\n")
	DirAccess.remove_absolute(ROOT.path_join("verify/policy.gd"))
	var changes := GVLock.diff(doc["files"], GVLock.compute(ROOT))
	t.eq(changes, [
		{"file": "verify/policy.gd", "change": "removed"},
		{"file": "verify/specs/A.contract.json", "change": "changed"},
		{"file": "verify/specs/C.verify.gd", "change": "added"},
	], "changed, added and removed locked files are drift")
	t.eq(GVLock.describe(changes),
		"verify/policy.gd (removed), verify/specs/A.contract.json (changed), verify/specs/C.verify.gd (added)",
		"drift reads as one line naming each file")

	# A lock that is not JSON, or has another schema, is an error rather than an empty lock.
	_put("verify/lock.json", "not json")
	t.is_true(GVLock.load_lock(lock_path).has("error"), "malformed lock is an error")
	_put("verify/lock.json", "{\"schema\": 999, \"files\": {}}")
	t.contains(GVLock.load_lock(lock_path).get("error", ""), "schema", "unknown schema is an error")

	# Re-lock history: one JSON object per line, newest last.
	var history := ROOT.path_join("verify/lock-history.jsonl")
	GVLock.append_history(history, "clause 3 widened", changes)
	GVLock.append_history(history, "second", [])
	var lines := FileAccess.get_file_as_string(history).strip_edges().split("\n")
	t.eq(lines.size(), 2, "each re-lock appends one line")
	var first: Variant = JSON.parse_string(lines[0])
	t.is_true(first is Dictionary, "history line is JSON")
	if first is Dictionary:
		t.eq(first.get("reason"), "clause 3 widened", "history keeps the reason")
		t.eq(first.get("changed"), changes, "history keeps the changed files")
		t.is_true(str(first.get("time", "")) != "", "history keeps the time")
	_clear(ROOT)

static func _put(rel: String, text: String) -> void:
	var path := ROOT.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

static func _sorted(values: Array) -> Array:
	var out := values.duplicate()
	out.sort()
	return out

static func _clear(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for sub in da.get_directories():
		_clear(dir.path_join(sub))
	for f in da.get_files():
		da.remove(f)
	DirAccess.remove_absolute(dir)
