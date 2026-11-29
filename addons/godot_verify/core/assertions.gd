class_name GVAssertions
extends RefCounted

## Compiles a declarative assertion (a Dictionary from a *.contract.json invariant)
## into a Callable(ctx: Dictionary) -> Variant that returns `true` on success, a
## `String` failure reason, or `{"skip": reason}` when this engine cannot observe it. The Godot analog of react-verify's `assertions.ts`, with
## extra kinds that suit a game runtime (groups, signals).
##
## Supported kinds:
##   node-present              { path }                         node exists under root
##   node-absent               { path }                         node does NOT exist (its parent does)
##   property-equals           { path?, property, op?, value }  node.<property> <op> value
##   property-matches-fixture  { path?, property, op?, key }    node.<property> <op> fixture.props[key]
##   property-in-range         { path?, property, min?, max? }  min <= node.<property> <= max (finite)
##   group-count               { group, op?, value }            nodes-in-group(group) <op> value
##   node-count                { path?, type?, op?, value }     descendants (of class type) <op> value
##   signal-emitted            { signal, op?, value? }          times a root signal fired (default >= 1)
##   text-matches              { path, matches | regex }        Control text equals / matches regex
##   no-errors                 {}                               no engine/script errors during the fixture
##
## `path` is a NodePath relative to the scene root; "." or "" means the root.
## `property` uses Godot indexed syntax for sub-properties, e.g. "velocity:x". A property
## the node does not have fails the assertion rather than reading as null.
## `op` is one of == != > < >= <= (default ==).

## Build the predicate. `assertion` is the raw spec dict; never throws — a malformed
## spec compiles to a Callable that reports the problem.
static func compile(assertion: Dictionary) -> Callable:
	var kind := str(assertion.get("kind", ""))
	match kind:
		"node-present": return func(ctx): return _node_present(ctx, assertion)
		"node-absent": return func(ctx): return _node_absent(ctx, assertion)
		"property-equals": return func(ctx): return _property_equals(ctx, assertion)
		"property-matches-fixture": return func(ctx): return _property_matches_fixture(ctx, assertion)
		"property-in-range": return func(ctx): return _property_in_range(ctx, assertion)
		"group-count": return func(ctx): return _group_count(ctx, assertion)
		"node-count": return func(ctx): return _node_count(ctx, assertion)
		"signal-emitted": return func(ctx): return _signal_emitted(ctx, assertion)
		"text-matches": return func(ctx): return _text_matches(ctx, assertion)
		"no-errors": return func(ctx): return _no_errors(ctx, assertion)
	return func(_ctx): return "unknown assertion kind '%s'" % kind

## Signal names referenced by signal-emitted assertions, so the runner knows which
## to wire up before running act().
static func signals_referenced(assertions: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for a in assertions:
		if a is Dictionary and a.get("kind", "") == "signal-emitted":
			var s := str(a.get("signal", ""))
			if s != "" and not (s in out):
				out.append(s)
	return out

# ---------------------------------------------------------------------------
# Kind implementations
# ---------------------------------------------------------------------------

static func _node_present(ctx: Dictionary, a: Dictionary) -> Variant:
	var node := _resolve_node(ctx, str(a.get("path", ".")))
	return true if node != null else "no node at path '%s'" % a.get("path", ".")

static func _node_absent(ctx: Dictionary, a: Dictionary) -> Variant:
	# The parent must exist, or a typo'd path would "prove" absence of anything.
	var path := str(a.get("path", "."))
	var cut := path.rfind("/")
	var parent := "." if cut < 0 else path.substr(0, cut)
	if _resolve_node(ctx, parent) == null:
		return "parent '%s' of '%s' does not exist, so absence proves nothing" % [parent, path]
	return true if _resolve_node(ctx, path) == null else "node unexpectedly present at '%s'" % path

static func _property_equals(ctx: Dictionary, a: Dictionary) -> Variant:
	var node := _resolve_node(ctx, str(a.get("path", ".")))
	if node == null:
		return "no node at path '%s'" % a.get("path", ".")
	var property := str(a.get("property", ""))
	if not _has_property(node, property):
		return _no_property(node, property)
	return _compare(_read_property(node, property), a.get("value"), str(a.get("op", "==")), property)

static func _property_matches_fixture(ctx: Dictionary, a: Dictionary) -> Variant:
	var node := _resolve_node(ctx, str(a.get("path", ".")))
	if node == null:
		return "no node at path '%s'" % a.get("path", ".")
	var fixture: Variant = ctx.get("fixture")
	var props: Dictionary = fixture.props if fixture != null else {}
	var key := str(a.get("key", a.get("property", "")))
	if not props.has(key):
		return "fixture has no prop '%s' to match against" % key
	var property := str(a.get("property", ""))
	if not _has_property(node, property):
		return _no_property(node, property)
	return _compare(_read_property(node, property), props[key], str(a.get("op", "==")), property)

static func _property_in_range(ctx: Dictionary, a: Dictionary) -> Variant:
	if not a.has("min") and not a.has("max"):
		return "property-in-range needs min and/or max"
	if not _is_number(a.get("min", 0)) or not _is_number(a.get("max", 0)):
		return "property-in-range bounds must be numbers"
	var lo: float = float(a.get("min", -INF))
	var hi: float = float(a.get("max", INF))
	if lo > hi:
		return "property-in-range min %s > max %s" % [_bound(lo), _bound(hi)]
	var node := _resolve_node(ctx, str(a.get("path", ".")))
	if node == null:
		return "no node at path '%s'" % a.get("path", ".")
	var property := str(a.get("property", ""))
	if not _has_property(node, property):
		return _no_property(node, property)
	var got: Variant = _read_property(node, property)
	if not _is_number(got):
		return "property '%s' is %s, not a number" % [property, _show(got)]
	var v := float(got)
	if is_nan(v) or is_inf(v):
		return "%s = %s is not finite" % [property, str(got)]
	if v < lo or v > hi:
		return "%s = %s outside [%s, %s]" % [property, str(got), _bound(lo), _bound(hi)]
	return true

static func _group_count(ctx: Dictionary, a: Dictionary) -> Variant:
	var tree: SceneTree = ctx.get("tree")
	var group := str(a.get("group", ""))
	if tree == null:
		return "no tree in context"
	var count := tree.get_nodes_in_group(group).size()
	return _compare(count, a.get("value"), str(a.get("op", "==")), "group '%s' count" % group)

static func _node_count(ctx: Dictionary, a: Dictionary) -> Variant:
	var base := _resolve_node(ctx, str(a.get("path", ".")))
	if base == null:
		return "no node at path '%s'" % a.get("path", ".")
	var want_type := str(a.get("type", ""))
	var count := _count_descendants(base, want_type)
	var what := "descendant count" if want_type == "" else "'%s' descendant count" % want_type
	return _compare(count, a.get("value"), str(a.get("op", "==")), what)

static func _signal_emitted(ctx: Dictionary, a: Dictionary) -> Variant:
	var emitted: Dictionary = ctx.get("emitted", {})
	var sig := str(a.get("signal", ""))
	var root: Node = ctx.get("root")
	if root == null or not root.has_signal(sig):
		return "root has no signal '%s' to watch" % sig
	var count: int = emitted.get(sig, 0)
	if a.has("value"):
		return _compare(count, a.get("value"), str(a.get("op", "==")), "signal '%s' emit count" % sig)
	return true if count >= 1 else "signal '%s' was never emitted" % sig

static func _text_matches(ctx: Dictionary, a: Dictionary) -> Variant:
	var node := _resolve_node(ctx, str(a.get("path", ".")))
	if node == null:
		return "no node at path '%s'" % a.get("path", ".")
	var text := _read_text(node)
	if a.has("regex"):
		var re := _compiled(str(a.get("regex")))
		if re == null:
			return "invalid regex '%s'" % a.get("regex")
		return true if re.search(text) != null else "text '%s' does not match /%s/" % [text, a.get("regex")]
	var want := str(a.get("matches", ""))
	return true if text == want else "text '%s' != '%s'" % [text, want]

static func _no_errors(ctx: Dictionary, _a: Dictionary) -> Variant:
	if not ctx.get("errors_observed", false):
		return {"skip": "errors are not captured in-process on this engine (needs Godot 4.5+ Logger)"}
	var errors: Array = ctx.get("errors", [])
	if errors.is_empty():
		return true
	return "%d runtime error(s): %s" % [errors.size(), "; ".join(errors.slice(0, 3))]

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

static func _resolve_node(ctx: Dictionary, path: String) -> Node:
	var root: Node = ctx.get("root")
	if root == null:
		return null
	if path == "" or path == ".":
		return root
	return root.get_node_or_null(NodePath(path))

## True when `property` (plain or indexed) names something the node really has. An indexed
## sub-property that resolves to null ("position:q") counts as missing.
static func _has_property(node: Node, property: String) -> bool:
	if property == "" or not (property.get_slice(":", 0) in node):
		return false
	return not (":" in property) or node.get_indexed(NodePath(property)) != null

static func _no_property(node: Node, property: String) -> String:
	return "no property '%s' on %s (%s)" % [property, node.name, node.get_class()]

static func _read_property(node: Node, property: String) -> Variant:
	if property == "":
		return null
	if ":" in property:
		return node.get_indexed(NodePath(property))
	return node.get(property)

static func _read_text(node: Node) -> String:
	if "text" in node:
		return str(node.get("text"))
	return ""

## Count descendants of `node` (recursively), optionally restricted to an engine class
## `want_type` (checked with is_class, e.g. "Sprite2D", "CollisionShape2D").
static func _count_descendants(node: Node, want_type: String) -> int:
	var total := 0
	for child in node.get_children():
		if want_type == "" or child.is_class(want_type):
			total += 1
		total += _count_descendants(child, want_type)
	return total

static func _compare(got: Variant, want: Variant, op: String, what: String) -> Variant:
	var pass_it := false
	match op:
		"==": pass_it = _loose_eq(got, want)
		"!=": pass_it = not _loose_eq(got, want)
		">", "<", ">=", "<=":
			# Ordered comparison needs two real numbers. A null/missing property or a
			# non-numeric type (Vector2, String, null) would crash float(), taking the
			# whole matrix down mid-run — so refuse cleanly and report an honest failure
			# instead of an access violation the run scripts can't distinguish from a crash.
			if not _is_number(got) or not _is_number(want):
				return "%s: cannot order-compare non-numbers (%s %s %s)" % [what, _show(got), op, _show(want)]
			pass_it = _ordered(float(got), float(want), op)
		_: return "unknown op '%s'" % op
	if pass_it:
		return true
	return "%s: %s %s %s is false" % [what, str(got), op, str(want)]

static func _ordered(a: float, b: float, op: String) -> bool:
	match op:
		">": return a > b
		"<": return a < b
		">=": return a >= b
		"<=": return a <= b
	return false

static func _is_number(v: Variant) -> bool:
	return v is int or v is float

## JSON numbers arrive as float/int; compare leniently so 3 == 3.0 and "a" == "a".
static func _loose_eq(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	return a == b

## Render a value for a failure message: quote strings, spell out infinities readably.
static func _show(v: Variant) -> String:
	return "'%s'" % v if v is String else str(v)

static func _bound(v: float) -> String:
	if v == INF:
		return "+inf"
	if v == -INF:
		return "-inf"
	return str(v)

## Process-lifetime cache of user-supplied regexes (text-matches runs per fixture).
## Returns null on an invalid pattern so the caller can report it cleanly.
static var _re_cache: Dictionary = {}

static func _compiled(pattern: String) -> RegEx:
	var cached: Variant = _re_cache.get(pattern)
	if cached != null:
		return cached
	var re := RegEx.new()
	if re.compile(pattern) != OK:
		return null
	_re_cache[pattern] = re
	return re
