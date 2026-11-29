extends GVVerifier

## Static verifier: the official GDScript style guide, the parts a linter can see.
## Naming per identifier kind, tabs-not-spaces, line length, and the and/or/not rule.
## Source: docs.godotengine.org GDScript style guide (see docs/godot-best-practices.md).

func _init() -> void:
	super("gdscript-style", "Official GDScript style guide: naming, tabs, line length.", GVTypes.FAMILY_STATIC)

func run(ctx: Dictionary) -> Array:
	var checks: Array = []
	var src := str(ctx.get("source_text", ""))
	var path := str(ctx.get("source_path", ""))
	var rules: Dictionary = ctx.get("policy", {}).get("style", {})
	var lines := src.split("\n")

	checks.append_array(_check_indent_and_length(lines, path, rules))
	checks.append_array(_check_names(lines, path, rules))
	checks.append_array(_check_logic_operators(lines, path, rules))
	return checks

func _check_indent_and_length(lines: PackedStringArray, path: String, rules: Dictionary) -> Array:
	var out: Array = []
	var space_indent: Array = []
	var too_long: Array = []
	var max_len: int = int(rules.get("max_line_length", 100))
	var require_tabs: bool = bool(rules.get("require_tabs", true))
	for i in lines.size():
		var line := lines[i]
		if require_tabs and line.length() > 0 and line[0] == " " and line.strip_edges() != "":
			space_indent.append(i + 1)
		if line.length() > max_len:
			too_long.append(i + 1)
	if require_tabs:
		out.append(ok("indentation uses tabs", path) if space_indent.is_empty()
			else fail("space indentation", "%s lines: %s" % [path, _nums(space_indent)]))
	out.append(ok("lines within %d chars" % max_len, path) if too_long.is_empty()
		else fail("line(s) over %d chars" % max_len, "%s lines: %s" % [path, _nums(too_long)]))
	return out

func _check_names(lines: PackedStringArray, path: String, rules: Dictionary) -> Array:
	var out: Array = []
	out.append(_name_rule(lines, path, "^\\s*func\\s+([A-Za-z_][\\w]*)\\s*\\(", str(rules.get("func_name_re", "")), "function"))
	out.append(_name_rule(lines, path, "^\\s*(?:@export\\w*(?:\\([^)]*\\))?\\s+|@onready\\s+|static\\s+)?var\\s+([A-Za-z_][\\w]*)", str(rules.get("var_name_re", "")), "variable"))
	out.append(_name_rule(lines, path, "^\\s*const\\s+([A-Za-z_][\\w]*)", str(rules.get("const_name_re", "")), "constant"))
	out.append(_name_rule(lines, path, "^\\s*signal\\s+([A-Za-z_][\\w]*)", str(rules.get("signal_name_re", "")), "signal"))
	out.append(_name_rule(lines, path, "^\\s*class_name\\s+([A-Za-z_][\\w]*)", str(rules.get("class_name_re", "")), "class_name"))
	return out

func _name_rule(lines: PackedStringArray, path: String, capture_re: String, name_re: String, kind: String) -> GVTypes.Check:
	if name_re == "":
		return ok("%s naming (no rule)" % kind, path)
	var finder := _re(capture_re)
	var validator := _re(name_re)
	var bad: Array = []
	for line in lines:
		var m := finder.search(line)
		if m == null:
			continue
		var name := m.get_string(1)
		if validator.search(name) == null:
			bad.append(name)
	if bad.is_empty():
		return ok("%s names well-formed" % kind, path)
	return fail("%s name(s) violate %s" % [kind, name_re], "%s: %s" % [path, ", ".join(bad)], bad)

func _check_logic_operators(lines: PackedStringArray, path: String, rules: Dictionary) -> Array:
	if not bool(rules.get("ban_logic_operators", true)):
		return []
	var re := _re("(&&|\\|\\|)")
	var bad: Array = []
	for i in lines.size():
		var code := strip_code(lines[i])
		if re.search(code) != null:
			bad.append(i + 1)
	return [ok("uses and/or/not", path) if bad.is_empty()
		else fail("uses && or || (use and/or)", "%s lines: %s" % [path, _nums(bad)])]
