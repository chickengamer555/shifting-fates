extends RefCounted

## Self-tests for GVPolicy — defaults are complete and overrides deep-merge without
## clobbering sibling keys or mutating the pristine defaults.

static func run(t: Object, _tree: SceneTree) -> void:
	GVPolicy.set_active({})  # order-independent starting point
	var d := GVPolicy.defaults()
	t.is_true(d.has("style") and d.has("typing") and d.has("architecture"), "rule groups present")
	t.eq(d["style"]["max_line_length"], 100, "default line length is 100")
	t.eq(d["style"]["require_tabs"], true, "tabs required by default")

	# Deep merge: override one nested key; its siblings and other groups survive.
	GVPolicy.set_active({"style": {"max_line_length": 120}})
	var a := GVPolicy.active()
	t.eq(a["style"]["max_line_length"], 120, "override applied")
	t.eq(a["style"]["require_tabs"], true, "sibling key preserved through deep merge")
	t.eq(a["typing"]["require_typed_vars"], true, "untouched group preserved")

	# active() must not mutate defaults().
	t.eq(GVPolicy.defaults()["style"]["max_line_length"], 100, "defaults() stays pristine")

	# Overrides flatten to one sorted "group.key=value" entry each, for the summary line.
	GVPolicy.set_active({})
	t.eq(Array(GVPolicy.overrides()), [], "no overrides, nothing to report")
	GVPolicy.set_active({"typing": {"require_typed_vars": false}, "style": {"max_line_length": 120}})
	t.eq(Array(GVPolicy.overrides()), ["style.max_line_length=120", "typing.require_typed_vars=false"],
		"each override is reported as group.key=value")
	GVPolicy.set_active({})
