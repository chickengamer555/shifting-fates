extends RefCounted

## Self-tests for GVSpecLoader's fail-closed loading: a spec that does not parse, a spec with
## no register(), and a contract no glue registers must each become a load error. Each used
## to be a push_error the matrix ignored, so a broken spec still printed GREEN.

const DIR := "user://gv_selftest_specs"

static func run(t: Object, _tree: SceneTree) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_write("Good.contract.json", JSON.stringify({
		"id": "Good", "kind": "script", "fixtures": [{"id": "f"}], "invariants": [],
	}))
	_write("Good.verify.gd", "extends RefCounted\nstatic func register() -> void:\n" +
		"\tGVContractLoader.register_from_file(\"%s/Good.contract.json\")\n" % DIR)
	_write("Broken.verify.gd", "extends RefCounted\nstatic func register( -> void:\n")
	_write("NoRegister.verify.gd", "extends RefCounted\n")
	_write("Orphan.contract.json", JSON.stringify({
		"id": "Orphan", "kind": "script", "fixtures": [{"id": "f"}], "invariants": [],
	}))

	GVRegistry.reset()
	GVSpecLoader.load_all(DIR)
	var errors := "\n".join(GVRegistry.load_errors())
	t.ne(GVRegistry.unit_by_id("Good"), null, "a sound spec still registers")
	t.contains(errors, "Broken.verify.gd", "unparseable spec is a load error")
	t.contains(errors, "NoRegister.verify.gd", "spec with no register() is a load error")
	t.contains(errors, "Orphan", "contract with no glue is a load error")
	t.eq(GVRegistry.load_errors().size(), 3, "exactly the three broken inputs are reported")
	GVRegistry.reset()

static func _write(file: String, text: String) -> void:
	var f := FileAccess.open(DIR.path_join(file), FileAccess.WRITE)
	f.store_string(text)
	f.close()
