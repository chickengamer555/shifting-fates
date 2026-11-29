class_name GVContractLoader
extends RefCounted

## Interprets a *.contract.json (the declarative truth) plus a glue Dictionary (the
## mechanics JSON can't carry) into a live [GVTypes.Unit], and registers it. The
## Godot analog of react-verify's `contract-loader.ts`, including its completeness
## gate: every invariant must resolve to a real predicate, or the unit is loaded
## with a failing wiring check so the matrix goes red rather than silently passing.
##
## `script_paths` come from the contract only: glue that sets them is a load error (the
## static verifiers could otherwise be pointed at a decoy file).
##
## Glue Dictionary keys (all optional except `build` for runtime units):
##   build        : Callable() -> Node         scene factory
##   code_checks  : { invariant_id: Callable } predicates for `code: true` invariants
##   acts         : { fixture_id: Callable }   act() setup per fixture

## Load a contract dict + glue and register the resulting unit. Returns the unit.
static func register_from_contract(contract: Dictionary, glue: Dictionary = {}) -> GVTypes.Unit:
	var unit := GVTypes.Unit.new(str(contract.get("id", "?")), str(contract.get("title", "")))
	unit.description = str(contract.get("description", ""))
	unit.kind = str(contract.get("kind", GVTypes.KIND_SCENE))

	if glue.has("build"):
		unit.build = glue["build"]

	if glue.has("script_paths"):
		GVRegistry.report_load_error(("GVContractLoader: unit '%s' glue sets script_paths; "
			+ "they come from the contract only") % unit.id)
	unit.script_paths = PackedStringArray(contract.get("script_paths", []))
	unit.verifiers = PackedStringArray(contract.get("verifiers", []))
	unit.verifiers_declared = contract.has("verifiers")
	# expected_fail entries are a bare fixture id (old form) or {fixture, must_fail: [ids]}.
	for entry in contract.get("expected_fail", []):
		if entry is Dictionary:
			var fixture_id := str(entry.get("fixture", ""))
			unit.expected_fail.append(fixture_id)
			unit.must_fail[fixture_id] = PackedStringArray(entry.get("must_fail", []))
		else:
			unit.expected_fail.append(str(entry))

	# Fixtures.
	var acts: Dictionary = glue.get("acts", {})
	for fx in contract.get("fixtures", []):
		var fixture := GVTypes.Fixture.new(str(fx.get("id", "?")), str(fx.get("description", "")))
		fixture.props = (fx.get("props", {}) as Dictionary).duplicate()
		if fx.has("frames"):
			fixture.props["__frames"] = int(fx["frames"])
		fixture.probe = bool(fx.get("probe", false))
		fixture.repro = bool(fx.get("repro", false))
		fixture.reported = str(fx.get("reported", ""))
		if acts.has(fixture.id):
			fixture.act = acts[fixture.id]
		unit.fixtures.append(fixture)

	# Invariants + completeness gate.
	var code_checks: Dictionary = glue.get("code_checks", {})
	var all_assertions: Array = []
	for iv in contract.get("invariants", []):
		var inv := GVTypes.Invariant.new(str(iv.get("id", "?")), str(iv.get("description", "")))
		inv.only_fixtures = PackedStringArray(iv.get("only_fixtures", []))
		if iv.has("assertion"):
			var spec: Dictionary = iv["assertion"]
			all_assertions.append(spec)
			inv.check = GVAssertions.compile(spec)
		elif bool(iv.get("code", false)):
			if code_checks.has(inv.id):
				inv.check = code_checks[inv.id]
			else:
				push_error("GVContractLoader: unit '%s' invariant '%s' is code:true but glue supplies no code_check" % [unit.id, inv.id])
				inv.check = _wiring_error(unit.id, inv.id)
		else:
			push_error("GVContractLoader: unit '%s' invariant '%s' has neither assertion nor code:true" % [unit.id, inv.id])
			inv.check = _wiring_error(unit.id, inv.id)
		unit.invariants.append(inv)

	# Stray-glue gate: a code_check with no matching invariant is a mistake.
	for check_id in code_checks:
		if not _has_invariant(unit, check_id):
			push_error("GVContractLoader: unit '%s' glue supplies code_check '%s' with no matching invariant" % [unit.id, check_id])

	unit.watch_signals = GVAssertions.signals_referenced(all_assertions)
	return GVRegistry.register_unit(unit)

## Load a contract from disk and register it with glue.
static func register_from_file(contract_path: String, glue: Dictionary = {}) -> GVTypes.Unit:
	if not FileAccess.file_exists(contract_path):
		GVRegistry.report_load_error("GVContractLoader: no contract at %s" % contract_path)
		return null
	var text := FileAccess.get_file_as_string(contract_path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		GVRegistry.report_load_error("GVContractLoader: %s is not a JSON object" % contract_path)
		return null
	return register_from_contract(parsed, glue)

static func _has_invariant(unit: GVTypes.Unit, inv_id: String) -> bool:
	for inv in unit.invariants:
		if inv.id == inv_id:
			return true
	return false

static func _wiring_error(unit_id: String, inv_id: String) -> Callable:
	return func(_ctx): return "invariant '%s' on unit '%s' is not wired to a predicate" % [inv_id, unit_id]
