extends GVVerifier

## Runtime verifier: the fixture raised no engine or script errors. The runner fills
## ctx.errors / ctx.warnings from the in-process Logger sink (Godot 4.5+). Without one
## (Godot 4.4) nothing was observed, so this verifier says nothing rather than a hollow
## "ok"; run_matrix.sh's log scan is the error gate there.

func _init() -> void:
	super("runtime-errors", "No engine/script errors during the fixture run.", GVTypes.FAMILY_RUNTIME)

func run(ctx: Dictionary) -> Array:
	if not ctx.get("errors_observed", false):
		return []
	var out: Array = []
	for w in ctx.get("warnings", []):
		out.append(warn("runtime warning", w))
	var errors: Array = ctx.get("errors", [])
	if errors.is_empty():
		out.append(ok("no runtime errors"))
	else:
		var detail := "%d: %s" % [errors.size(), "; ".join(errors.slice(0, 5))]
		out.append(fail("runtime error(s) during fixture", detail, errors))
	return out
