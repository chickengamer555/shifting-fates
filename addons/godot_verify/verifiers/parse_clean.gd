extends GVVerifier

## Static verifier: the source parses. An in-process gate: it loads the GDScript and
## confirms the engine produced a usable script object. Parse errors (including warnings a
## project raises to errors) also print SCRIPT ERROR, which run_matrix.sh's log scan turns
## RED. Nothing in the harness runs `godot --check-only`.

func _init() -> void:
	super("parse-clean", "Source compiles to a usable GDScript (no hard parse errors).", GVTypes.FAMILY_STATIC)

func run(ctx: Dictionary) -> Array:
	var path := str(ctx.get("source_path", ""))
	if path == "":
		return []
	var res: Variant = load(path)
	if res == null:
		return [fail("failed to load/parse", path)]
	if not (res is GDScript):
		return [fail("not a GDScript resource", path)]
	var script: GDScript = res
	if not script.can_instantiate() and script.get_instance_base_type() == &"":
		return [warn("loaded but reports no base type", path)]
	return [ok("parses cleanly", path)]
