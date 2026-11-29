class_name GVVerifier
extends RefCounted

## Base class for every verifier — the pluggable check unit of the harness.
##
## A verifier inspects either source text (family == "static") or a mounted scene
## (family == "runtime") and returns an Array of [GVTypes.Check]. New verifiers are
## added by subclassing and registering, without touching unit code — exactly the
## react-verify `Verifier` contract.
##
## The context Dictionary passed to [method run] carries (keys present depend on
## family):
##   unit         : GVTypes.Unit        — the unit under test
##   fixture      : GVTypes.Fixture     — runtime only: the active fixture
##   root         : Node                — runtime only: the mounted scene root
##   contract     : Dictionary          — runtime only: the verify-metadata surface
##   tree         : SceneTree           — runtime only: the live tree
##   errors       : Array               — runtime only: messages captured during act()
##   source_path  : String              — static only: a res:// .gd path
##   source_text  : String              — static only: that file's text
##   policy       : Dictionary          — the active GVPolicy ruleset

var id: String
var description: String
var family: String

func _init(p_id: String, p_description: String, p_family: String) -> void:
	id = p_id
	description = p_description
	family = p_family

## Override this. Return an Array[GVTypes.Check]. Returning an empty array means
## "this verifier had nothing to say about this unit" (e.g. no buttons to check).
func run(_ctx: Dictionary) -> Array:
	return []

## Convenience constructors so subclasses read cleanly.
func ok(label: String, detail: String = "", probe: bool = false) -> GVTypes.Check:
	var status := GVTypes.STATUS_PROBE if probe else GVTypes.STATUS_OK
	return GVTypes.Check.new(id, status, label, detail)

func fail(label: String, detail: String = "", evidence: Variant = null) -> GVTypes.Check:
	return GVTypes.Check.new(id, GVTypes.STATUS_FAIL, label, detail, evidence)

func warn(label: String, detail: String = "") -> GVTypes.Check:
	return GVTypes.Check.new(id, GVTypes.STATUS_WARN, label, detail)

## Process-lifetime cache of compiled RegEx, keyed by pattern. Verifiers scan many lines
## against a handful of fixed patterns; compiling per call is wasteful and clutters each
## verifier's body. Shared across all verifier instances — patterns are unique strings.
static var _re_cache: Dictionary = {}

## A compiled RegEx for `pattern`, compiled once and reused. Use this instead of
## `RegEx.new()` + `compile()` everywhere in a verifier.
func _re(pattern: String) -> RegEx:
	var cached: Variant = _re_cache.get(pattern)
	if cached != null:
		return cached
	var re := RegEx.new()
	re.compile(pattern)
	_re_cache[pattern] = re
	return re

## Join line numbers (or any values) into a compact "1, 5, 9" detail — shared so every
## line-scanning verifier's failure detail reads identically.
func _nums(values: Array) -> String:
	return ", ".join(values.map(func(n): return str(n)))

const _STRING_LITERAL_RE := "\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*'"

## Shared line-cleaning helpers so every line-scanning verifier strips the same way.
func _blank_strings(line: String) -> String:
	return _re(_STRING_LITERAL_RE).sub(line, "\"\"", true)

## Drop a trailing comment, ignoring a '#' that sits inside a string literal. Keeps the
## string body intact — use this for checks that must read inside strings (e.g. a ".."
## inside a node path like get_node("../Foo")).
func strip_comment(line: String) -> String:
	var idx := _blank_strings(line).find("#")
	return line if idx < 0 else line.substr(0, idx)

## Comment-stripped AND string bodies blanked — use this for checks that must NOT match
## text inside string literals: "use && not and" or "emit_signal('x')" in a string is
## not a policy violation, but the && / emit_signal token in code is.
func strip_code(line: String) -> String:
	return _blank_strings(strip_comment(line))
