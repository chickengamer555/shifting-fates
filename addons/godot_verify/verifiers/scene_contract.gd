extends GVVerifier

## Runtime verifier: the verify-metadata surface exists and self-identifies. The Godot
## analog of react-verify's dom-contract verifier: a scene that exposes no verify
## metadata isn't machine-readable, and a root that claims the wrong unit id is a
## contract mismatch.

func _init() -> void:
	super("scene-contract", "Scene exposes verify metadata and the root self-identifies.", GVTypes.FAMILY_RUNTIME)

func run(ctx: Dictionary) -> Array:
	var root: Node = ctx.get("root")
	var unit: Variant = ctx.get("unit")
	var fixture: Variant = ctx.get("fixture")
	var probe: bool = fixture != null and fixture.probe
	if root == null:
		return [fail("no mounted root", "scene did not instantiate")]

	var checks: Array = []
	if not GVContract.has_surface(root):
		checks.append(warn("no verify metadata", "set_meta(\"verify_unit\", ...) so the scene is observable"))
	else:
		checks.append(ok("verify surface present", "", probe))

	var claimed := GVContract.unit_id_of(root)
	if claimed == "":
		checks.append(warn("root does not declare verify_unit", "expected '%s'" % unit.id))
	elif claimed != unit.id:
		checks.append(fail("root claims wrong unit id", "got '%s', expected '%s'" % [claimed, unit.id]))
	else:
		checks.append(ok("root self-identifies as '%s'" % unit.id, "", probe))
	return checks
