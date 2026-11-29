class_name GVRegistry
extends RefCounted

## Central discovery for units and verifiers. Mirrors react-verify's `registry.ts`.
##
## Static state lives for the life of the process, so the matrix can register every
## spec and every verifier up front, then query them. Because GDScript has no
## module-load side effects, registration is explicit: spec glue calls
## [method register_unit] from its `register()` entry point, and
## [GVVerifiers].register_all() registers the built-in verifiers.

static var _units: Array = []
static var _verifiers: Array = []
## Problems hit while loading specs (unparseable glue, bad contract, duplicate id, orphan
## contract). The matrix turns each into a failing cell, so a broken spec can't vanish.
static var _load_errors: PackedStringArray = PackedStringArray()

static func reset() -> void:
	_units.clear()
	_verifiers.clear()
	_load_errors.clear()

static func report_load_error(message: String) -> void:
	push_error(message)
	_load_errors.append(message)

static func load_errors() -> PackedStringArray:
	return _load_errors.duplicate()

static func register_unit(unit: GVTypes.Unit) -> GVTypes.Unit:
	for u in _units:
		if u.id == unit.id:
			report_load_error("GVRegistry: duplicate unit id '%s'" % unit.id)
			return unit
	_units.append(unit)
	return unit

static func register_verifier(verifier: GVVerifier) -> GVVerifier:
	for v in _verifiers:
		if v.id == verifier.id:
			push_error("GVRegistry: duplicate verifier id '%s'" % verifier.id)
			return verifier
	_verifiers.append(verifier)
	return verifier

static func all_units() -> Array:
	return _units.duplicate()

static func all_verifiers() -> Array:
	return _verifiers.duplicate()

static func unit_by_id(unit_id: String) -> GVTypes.Unit:
	for u in _units:
		if u.id == unit_id:
			return u
	return null

## The verifiers that apply to a unit, filtered by family and the unit's optional
## `verifiers` allow-list (a declared empty list allows none).
static func verifiers_for(unit: GVTypes.Unit, family: String) -> Array:
	var restricted := unit.verifiers_declared or not unit.verifiers.is_empty()
	var out: Array = []
	for v in _verifiers:
		if v.family != family:
			continue
		if restricted and not (v.id in unit.verifiers):
			continue
		out.append(v)
	return out

## The ids in the unit's `verifiers` allow-list that no registered verifier has.
static func unknown_verifiers(unit: GVTypes.Unit) -> PackedStringArray:
	var known := {}
	for v in _verifiers:
		known[v.id] = true
	var out := PackedStringArray()
	for verifier_id in unit.verifiers:
		if not known.has(verifier_id):
			out.append(verifier_id)
	return out

## A flat manifest of unit x fixture cells, for the runtime verify_handle and the
## reporter. Each entry: { unit, fixture, probe, expected_fail }.
static func build_manifest() -> Array:
	var manifest: Array = []
	for u in _units:
		if u.fixtures.is_empty():
			manifest.append({"unit": u.id, "fixture": "", "probe": false, "expected_fail": false})
			continue
		for f in u.fixtures:
			manifest.append({
				"unit": u.id,
				"fixture": f.id,
				"probe": f.probe,
				"expected_fail": f.id in u.expected_fail,
			})
	return manifest
