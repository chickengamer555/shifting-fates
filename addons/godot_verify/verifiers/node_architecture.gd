extends GVVerifier

## Static verifier: scene-organization hygiene.
##   * No "go up the tree" node paths (".." in get_node()/$): they couple a node to
##     its environment. Source: scene-organization best practices.
##   * No get_node()/$ inside _process / _physics_process: cache the reference in an
##     @onready var instead of refetching every frame. Source: notifications best
##     practices + caching guidance.

func _init() -> void:
	super("node-architecture", "No '..' node paths; no per-frame get_node in process callbacks.", GVTypes.FAMILY_STATIC)

func run(ctx: Dictionary) -> Array:
	var checks: Array = []
	var src := str(ctx.get("source_text", ""))
	var path := str(ctx.get("source_path", ""))
	var rules: Dictionary = ctx.get("policy", {}).get("architecture", {})
	var lines := src.split("\n")

	if bool(rules.get("ban_parent_paths", true)):
		checks.append(_check_parent_paths(lines, path))
	if bool(rules.get("ban_get_node_in_process", true)):
		checks.append(_check_get_node_in_process(lines, path))
	return checks

func _check_parent_paths(lines: PackedStringArray, path: String) -> GVTypes.Check:
	var re := _re("(get_node\\(|\\$)[^\\n]*\\.\\.")
	var bad: Array = []
	for i in lines.size():
		# strip_comment (not strip_code): the ".." lives inside the path string, so the
		# string body must stay readable; only a trailing comment is dropped.
		var code := strip_comment(lines[i])
		if re.search(code) != null:
			bad.append(i + 1)
	return ok("no '..' node paths", path) if bad.is_empty() \
		else fail("brittle '..' node path(s)", "%s lines: %s" % [path, _nums(bad)], bad)

func _check_get_node_in_process(lines: PackedStringArray, path: String) -> GVTypes.Check:
	var func_re := _re("^\\s*func\\s+([A-Za-z_]\\w*)\\s*\\(")
	var node_re := _re("(get_node\\(|\\$)")
	var process_funcs := ["_process", "_physics_process"]
	var current := ""
	var bad: Array = []
	for i in lines.size():
		var m := func_re.search(lines[i])
		if m != null:
			current = m.get_string(1)
			continue
		if current in process_funcs:
			var code := strip_code(lines[i])
			if node_re.search(code) != null:
				bad.append(i + 1)
	return ok("no get_node in process callbacks", path) if bad.is_empty() \
		else fail("get_node/$ inside _process/_physics_process", "%s lines: %s (cache in @onready)" % [path, _nums(bad)], bad)
