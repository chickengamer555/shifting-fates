extends Node

## Optional runtime handle — the Godot analog of react-verify's `window.__verify`.
## Add it as an autoload named `GVVerify` in a game that wants the LIVE channel to
## introspect the harness. With the MCP interaction server also running, Claude can do:
##
##   game_eval: "return GVVerify.manifest()"
##   game_eval: "return await GVVerify.run('Player', 'moving-right')"
##
## It is NOT the oracle — the headless matrix is. This is a convenience surface for
## interactive /play sessions and screenshots.

const VERSION := "0.1.0"

func _ready() -> void:
	if GVRegistry.all_verifiers().is_empty():
		GVVerifiers.register_all()
	if GVRegistry.all_units().is_empty():
		GVSpecLoader.load_all()

## The unit x fixture manifest, as plain dictionaries (JSON-friendly for game_eval).
func manifest() -> Array:
	return GVRegistry.build_manifest()

func version() -> String:
	return VERSION

## Run one unit x fixture in the LIVE tree and return a JSON-friendly result.
func run(unit_id: String, fixture_id: String) -> Dictionary:
	var unit := GVRegistry.unit_by_id(unit_id)
	if unit == null:
		return {"error": "no such unit '%s'" % unit_id}
	var fixture := unit.fixture_by_id(fixture_id)
	if fixture == null:
		return {"error": "no such fixture '%s' on '%s'" % [fixture_id, unit_id]}
	var runner := GVRunner.new(GVPolicy.active())
	var result := await runner.run_fixture(unit, fixture, get_tree())
	return _jsonify(result)

func _jsonify(result: Dictionary) -> Dictionary:
	var checks: Array = []
	for c in result["checks"]:
		checks.append(c.to_dict())
	return {
		"unit": result["unit"],
		"fixture": result["fixture"],
		"verdict": GVTypes.verdict_to_string(result["verdict"]),
		"checks": checks,
	}
