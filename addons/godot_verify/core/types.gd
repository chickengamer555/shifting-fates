class_name GVTypes
extends RefCounted

## Core data types for the Godot Verify kernel.
##
## Mirrors the react-verify kernel's `core/types.ts`: a [Verdict] is the rolled-up
## outcome of running a [Fixture] of a [Unit] through the applicable [Verifier]s,
## each of which emits one or more [Check]s. The whole point of the harness is that
## these verdicts are produced by an oracle (the headless matrix), never asserted by
## a human or an agent.
##
## Everything here is a leaf type with no dependencies, so it can be preloaded first
## by every other kernel file without creating a cycle.

## The rolled-up outcome of a single unit x fixture cell.
## PASS   — every observed check is ok/warn/probe.
## FAIL   — at least one check reported status "fail".
## BLOCKED— the harness could not honestly observe (scene failed to mount, no
##          verifiers applied, setup threw). BLOCKED is NOT failure — it is the
##          harness refusing to lie about what it saw.
## SKIP   — nothing to run (a unit declared zero fixtures), or a check could not be
##          observed on this engine (e.g. no-errors without in-process error capture).
enum Verdict { PASS, FAIL, BLOCKED, SKIP }

## A check is the atomic unit of evidence emitted by a verifier.
const STATUS_OK := "ok"
const STATUS_FAIL := "fail"
const STATUS_WARN := "warn"
## "probe" marks a check that ran against an off-happy-path fixture. A probe that
## stays ok is fine; the lie-catcher contract lives at the fixture level
## (EXPECTED_FAIL), not here.
const STATUS_PROBE := "probe"
## "skip" marks a check that could not be observed here. It never passes a cell: the cell
## rolls up to SKIP so the grid says what went unverified.
const STATUS_SKIP := "skip"

## A unit is a scene, a script, or a feature slice.
const KIND_SCENE := "scene"
const KIND_SCRIPT := "script"
const KIND_FEATURE := "feature"

## A verifier runs either over source text (static) or a mounted scene (runtime).
const FAMILY_STATIC := "static"
const FAMILY_RUNTIME := "runtime"


## One piece of evidence from a verifier. The same shape as react-verify's Check.
class Check:
	extends RefCounted

	var verifier: String
	var status: String
	var label: String
	var detail: String = ""
	var evidence: Variant = null

	func _init(p_verifier: String, p_status: String, p_label: String, p_detail: String = "", p_evidence: Variant = null) -> void:
		verifier = p_verifier
		status = p_status
		label = p_label
		detail = p_detail
		evidence = p_evidence

	func is_fail() -> bool:
		return status == STATUS_FAIL

	func to_dict() -> Dictionary:
		return {
			"verifier": verifier,
			"status": status,
			"label": label,
			"detail": detail,
			"evidence": evidence,
		}


## A named, reproducible state of a unit, plus optional imperative act() steps.
## `props` are property overrides applied to the mounted scene root.
## `act` is a Callable(ctx: Dictionary) -> void, supplied by glue, that drives the
## scene (advancing frames, simulating input, calling methods) before observation.
## `probe` marks an off-happy-path / stress fixture.
## `repro` marks a fixture that reproduces a reported bug; `reported` keeps the user's words.
class Fixture:
	extends RefCounted

	var id: String
	var description: String = ""
	var props: Dictionary = {}
	var probe: bool = false
	var repro: bool = false
	var reported: String = ""
	var act: Callable = Callable()

	func _init(p_id: String, p_description: String = "") -> void:
		id = p_id
		description = p_description


## A runtime predicate. `check` is a Callable(ctx: Dictionary) -> Variant returning
## `true` on success or a `String` failure reason (false is treated as a generic
## failure). `only_fixtures`, when non-empty, restricts the invariant to those
## fixture ids.
class Invariant:
	extends RefCounted

	var id: String
	var description: String = ""
	var check: Callable = Callable()
	var only_fixtures: PackedStringArray = PackedStringArray()

	func _init(p_id: String, p_description: String = "") -> void:
		id = p_id
		description = p_description

	func applies_to(fixture_id: String) -> bool:
		return only_fixtures.is_empty() or fixture_id in only_fixtures


## A verifiable unit: a scene/script/feature with fixtures and invariants.
## `build` is a Callable() -> Node scene factory (glue), used by runtime verifiers.
## `script_paths` are the res:// .gd files this unit owns, fed to static verifiers. They
## come from the contract only; glue may not set them.
## `verifiers` restricts this unit to a subset of verifier ids when the contract declares a
## list (`verifiers_declared`); no list means every verifier. A declared list that names an
## unknown id, or leaves a cell with no verifier, makes that cell BLOCKED.
class Unit:
	extends RefCounted

	var id: String
	var title: String = ""
	var description: String = ""
	var kind: String = KIND_SCENE
	var build: Callable = Callable()
	var script_paths: PackedStringArray = PackedStringArray()
	var fixtures: Array[Fixture] = []
	var invariants: Array[Invariant] = []
	var verifiers: PackedStringArray = PackedStringArray()
	var verifiers_declared: bool = false
	## Signal names the runner connects to (and counts) before running act(), so
	## signal-emitted assertions have data to read. Populated by the loader.
	var watch_signals: PackedStringArray = PackedStringArray()
	## Fixture ids the matrix expects to FAIL — the lie-catcher contract.
	var expected_fail: PackedStringArray = PackedStringArray()
	## fixture id -> PackedStringArray of invariant ids that must be among the failures for
	## that expected_fail cell to count as a caught lie.
	var must_fail: Dictionary = {}

	func _init(p_id: String, p_title: String = "") -> void:
		id = p_id
		title = p_title if p_title != "" else p_id

	func fixture_by_id(fixture_id: String) -> Fixture:
		for f in fixtures:
			if f.id == fixture_id:
				return f
		return null

	func invariants_for(fixture_id: String) -> Array[Invariant]:
		var out: Array[Invariant] = []
		for inv in invariants:
			if inv.applies_to(fixture_id):
				out.append(inv)
		return out


## Helper: roll a list of [Check]s up into a [Verdict].
static func verdict_of(checks: Array, observed: bool) -> Verdict:
	if not observed:
		return Verdict.BLOCKED
	var skipped := false
	for c in checks:
		if c == null:
			continue
		if c.status == STATUS_FAIL:
			return Verdict.FAIL
		skipped = skipped or c.status == STATUS_SKIP
	return Verdict.SKIP if skipped else Verdict.PASS


static func verdict_to_string(v: Verdict) -> String:
	match v:
		Verdict.PASS: return "PASS"
		Verdict.FAIL: return "FAIL"
		Verdict.BLOCKED: return "BLOCKED"
		Verdict.SKIP: return "SKIP"
	return "?"
