extends GVVerifier

## Static verifier: signal hygiene (Godot 4).
##   * Prefer signal.emit(...) over the legacy emit_signal("name", ...).
##   * Prefer signal.connect(callable) over the legacy connect("name", ...).
##   * Past-tense naming hint: door_opened, not open_door (warn only — heuristic).
## Source: using-signals tutorial + style guide signal naming.

func _init() -> void:
	super("signals", "Godot-4 signal idioms: .emit()/.connect(), past-tense names.", GVTypes.FAMILY_STATIC)

func run(ctx: Dictionary) -> Array:
	var checks: Array = []
	var src := str(ctx.get("source_text", ""))
	var path := str(ctx.get("source_path", ""))
	var rules: Dictionary = ctx.get("policy", {}).get("signals", {})
	var lines := src.split("\n")

	if bool(rules.get("prefer_emit_method", true)):
		checks.append(_ban_pattern(lines, path, "emit_signal\\(", "emit_signal(\"..\") — use signal.emit()"))
	if bool(rules.get("prefer_callable_connect", true)):
		checks.append(_ban_pattern(lines, path, "\\.connect\\(\\s*\"", "connect(\"..\") — use signal.connect(callable)"))
	if bool(rules.get("past_tense_hint", true)):
		checks.append(_past_tense(lines, path))
	return checks

func _ban_pattern(lines: PackedStringArray, path: String, pattern: String, label: String) -> GVTypes.Check:
	var re := _re(pattern)
	var bad: Array = []
	for i in lines.size():
		var code := strip_code(lines[i])
		if re.search(code) != null:
			bad.append(i + 1)
	return ok("no " + label, path) if bad.is_empty() \
		else fail(label, "%s lines: %s" % [path, _nums(bad)], bad)

func _past_tense(lines: PackedStringArray, path: String) -> GVTypes.Check:
	var re := _re("^\\s*signal\\s+([A-Za-z_]\\w*)")
	var suspicious: Array = []
	for line in lines:
		var m := re.search(line)
		if m == null:
			continue
		var name := m.get_string(1)
		# Heuristic: past tense usually ends in 'ed' or 'd' (opened, changed, died).
		if not (name.ends_with("ed") or name.ends_with("d")):
			suspicious.append(name)
	if suspicious.is_empty():
		return ok("signal names read as past tense", path)
	return warn("signal name(s) may not be past tense", "%s: %s" % [path, ", ".join(suspicious)])
