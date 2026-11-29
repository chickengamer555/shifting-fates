extends GVVerifier

## Static verifier: typed GDScript. Every `var` must be typed (`var x: T`) or inferred
## (`var x := v`); every `func` must declare a return type (`-> T`). Catches whole
## classes of bugs without running the code and unlocks the optimised typed opcodes.
## Source: docs.godotengine.org static typing + warning system guides.

func _init() -> void:
	super("static-typing", "Typed declarations: var x: T / var x := v, and func ... -> T.", GVTypes.FAMILY_STATIC)

func run(ctx: Dictionary) -> Array:
	var checks: Array = []
	var src := str(ctx.get("source_text", ""))
	var path := str(ctx.get("source_path", ""))
	var rules: Dictionary = ctx.get("policy", {}).get("typing", {})
	var lines := src.split("\n")

	if bool(rules.get("require_typed_vars", true)):
		checks.append(_check_typed_vars(lines, path))
	if bool(rules.get("require_typed_returns", true)):
		checks.append(_check_typed_returns(lines, path))
	return checks

func _check_typed_vars(lines: PackedStringArray, path: String) -> GVTypes.Check:
	# Anchor right after the identifier so ':' inside the value (dicts, lambdas)
	# never reads as a type annotation. Group 1 is the operator that follows.
	var re := _re("^\\s*(?:@export\\w*(?:\\([^)]*\\))?\\s+|@onready\\s+|static\\s+)?var\\s+[A-Za-z_]\\w*\\s*(:=|:|=|$)")
	var untyped: Array = []
	for i in lines.size():
		var m := re.search(lines[i])
		if m == null:
			continue
		var op := m.get_string(1)
		if op == "=" or op == "":
			untyped.append(i + 1)
	if untyped.is_empty():
		return ok("all vars typed or inferred", path)
	return fail("untyped var declaration(s)", "%s lines: %s" % [path, _nums(untyped)], untyped)

func _check_typed_returns(lines: PackedStringArray, path: String) -> GVTypes.Check:
	var re := _re("^\\s*(?:static\\s+)?func\\s+[A-Za-z_]\\w*\\s*\\(")
	var untyped: Array = []
	for i in lines.size():
		if re.search(lines[i]) == null:
			continue
		# A function header may wrap; scan forward to the ':' that opens the body.
		var header := _join_header(lines, i)
		if not "->" in header:
			untyped.append(i + 1)
	if untyped.is_empty():
		return ok("all funcs declare a return type", path)
	return fail("func(s) missing -> return type", "%s lines: %s" % [path, _nums(untyped)], untyped)

func _join_header(lines: PackedStringArray, start: int) -> String:
	var header := ""
	for j in range(start, mini(start + 6, lines.size())):
		header += lines[j]
		if lines[j].rstrip(" \t").ends_with(":") or "->" in lines[j]:
			break
	return header
