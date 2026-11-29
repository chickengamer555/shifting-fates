extends RefCounted

## Self-tests for GVAssertions — every declarative kind, the loose-eq semantics, and the
## crash-guards that stop a bad spec from taking the whole matrix down (an ordered compare
## against null or a Vector2 used to call float() and access-violate the process).

static func run(t: Object, tree: SceneTree) -> void:
	var root := Node2D.new()
	root.name = "Root"
	root.position = Vector2(5, 0)
	root.set_meta("verify_unit", "T")
	var sprite := Sprite2D.new()
	sprite.name = "Sprite2D"
	root.add_child(sprite)
	var body := Node2D.new()
	body.name = "Body"
	body.position = Vector2(NAN, INF)
	root.add_child(body)
	var inner := Sprite2D.new()
	inner.name = "Inner"
	body.add_child(inner)
	root.add_user_signal("pinged")
	root.add_user_signal("never")
	tree.root.add_child(root)
	sprite.add_to_group("selftest_coins")
	inner.add_to_group("selftest_coins")

	var ctx := {
		"root": root, "tree": tree, "fixture": null, "emitted": {"pinged": 2},
		"errors": [], "errors_observed": true,
	}

	# node-present / node-absent
	_pass(t, {"kind": "node-present", "path": "Sprite2D"}, ctx, "sprite present")
	_fail(t, {"kind": "node-present", "path": "Nope"}, ctx, "missing node")
	_pass(t, {"kind": "node-absent", "path": "Nope"}, ctx, "node-absent when gone")
	_fail(t, {"kind": "node-absent", "path": "Sprite2D"}, ctx, "node-absent when present")
	_pass(t, {"kind": "node-absent", "path": "Body/Gone"}, ctx, "node-absent under a real parent")
	_fail(t, {"kind": "node-absent", "path": "Bdy/Gone"}, ctx, "node-absent under a typo'd parent")

	# property-equals: loose numeric eq, indexed property, bool
	_pass(t, {"kind": "property-equals", "property": "position:x", "value": 5}, ctx, "pos.x == 5")
	_pass(t, {"kind": "property-equals", "property": "position:x", "op": ">", "value": 0}, ctx, "pos.x > 0")
	_pass(t, {"kind": "property-equals", "property": "visible", "value": true}, ctx, "visible")

	# THE CRASH-GUARDS: an ordered compare against null / a Vector2 must fail cleanly.
	_fail(t, {"kind": "property-equals", "property": "does_not_exist", "op": ">", "value": 0}, ctx, "null > 0")
	_fail(t, {"kind": "property-equals", "property": "position", "op": ">", "value": 0}, ctx, "Vector2 > 0")
	var detail: Variant = GVAssertions.compile(
		{"kind": "property-equals", "property": "position", "op": ">", "value": 0}).call(ctx)
	t.contains(detail, "non-numbers", "clean message names the cause")

	# A property that does not exist must fail, not read null and compare.
	_fail(t, {"kind": "property-equals", "property": "helth", "op": "!=", "value": 5}, ctx, "typo != 5")
	_fail(t, {"kind": "property-equals", "property": "helth", "value": null}, ctx, "typo == null")
	_fail(t, {"kind": "property-equals", "property": "positon:x", "op": "!=", "value": 5}, ctx, "typo:x != 5")
	_fail(t, {"kind": "property-equals", "property": "position:q", "op": "!=", "value": 5}, ctx, "x:typo != 5")
	_fail(t, {"kind": "property-matches-fixture", "property": "helth", "op": "!=", "key": "k"},
		{"root": root, "fixture": _fixture({"k": 5})}, "typo != fixture value")
	_pass(t, {"kind": "property-equals", "property": "material", "value": null}, ctx, "real null property")
	t.contains(GVAssertions.compile({"kind": "property-equals", "property": "helth", "value": 1}).call(ctx),
		"no property 'helth'", "missing property is named")

	# property-in-range
	_pass(t, {"kind": "property-in-range", "property": "position:x", "min": 0, "max": 10}, ctx, "0<=5<=10")
	_fail(t, {"kind": "property-in-range", "property": "position:x", "min": 6}, ctx, "5 < min 6")
	_fail(t, {"kind": "property-in-range", "property": "position", "min": 0}, ctx, "Vector2 not numeric")
	_fail(t, {"kind": "property-in-range", "path": "Body", "property": "position:x", "min": 0, "max": 10}, ctx, "NaN")
	_fail(t, {"kind": "property-in-range", "path": "Body", "property": "position:y", "min": 0}, ctx, "INF")
	_fail(t, {"kind": "property-in-range", "property": "position:x"}, ctx, "no bounds")
	_fail(t, {"kind": "property-in-range", "property": "position:x", "minimum": 0}, ctx, "typo'd bound")
	_fail(t, {"kind": "property-in-range", "property": "position:x", "min": 10, "max": 0}, ctx, "min > max")
	_fail(t, {"kind": "property-in-range", "property": "helth", "min": 0}, ctx, "missing property")

	# group-count
	_pass(t, {"kind": "group-count", "group": "selftest_coins", "op": ">=", "value": 2}, ctx, "2 coins >= 2")
	_fail(t, {"kind": "group-count", "group": "selftest_coins", "value": 5}, ctx, "coins != 5")

	# node-count by engine class and total descendants
	_pass(t, {"kind": "node-count", "type": "Sprite2D", "op": "==", "value": 2}, ctx, "2 sprites")
	_pass(t, {"kind": "node-count", "op": ">=", "value": 3}, ctx, "3+ descendants")
	_fail(t, {"kind": "node-count", "type": "Camera2D", "op": ">", "value": 0}, ctx, "no cameras")

	# signal-emitted reads ctx.emitted
	_pass(t, {"kind": "signal-emitted", "signal": "pinged"}, ctx, "pinged fired")
	_pass(t, {"kind": "signal-emitted", "signal": "pinged", "op": "==", "value": 2}, ctx, "pinged twice")
	_fail(t, {"kind": "signal-emitted", "signal": "never"}, ctx, "never never fired")
	_pass(t, {"kind": "signal-emitted", "signal": "never", "op": "==", "value": 0}, ctx, "never fired 0 times")
	_fail(t, {"kind": "signal-emitted", "signal": "nevr", "op": "==", "value": 0}, ctx, "unknown signal")

	# no-errors
	_pass(t, {"kind": "no-errors"}, ctx, "clean run")
	ctx["errors"] = ["boom"]
	_fail(t, {"kind": "no-errors"}, ctx, "errors present")
	ctx["errors"] = []
	# Without in-process capture (Godot < 4.5) no-errors cannot observe anything: it must say
	# so with a skip, never pass.
	ctx["errors_observed"] = false
	var unobserved: Variant = GVAssertions.compile({"kind": "no-errors"}).call(ctx)
	t.is_true(unobserved is Dictionary and unobserved.has("skip"), "unobserved no-errors skips (got %s)" % str(unobserved))
	ctx["errors_observed"] = true

	# unknown kind compiles to a clean failure, never a crash
	_fail(t, {"kind": "bogus-kind"}, ctx, "unknown kind")

	# signals_referenced dedups and filters to signal-emitted only
	var refs := GVAssertions.signals_referenced([
		{"kind": "signal-emitted", "signal": "a"},
		{"kind": "signal-emitted", "signal": "a"},
		{"kind": "node-present", "path": "x"},
		{"kind": "signal-emitted", "signal": "b"},
	])
	t.eq(Array(refs), ["a", "b"], "signals_referenced dedups + filters")

	root.free()

static func _fixture(props: Dictionary) -> GVTypes.Fixture:
	var f := GVTypes.Fixture.new("f")
	f.props = props
	return f

## A spec that must PASS returns exactly `true`.
static func _pass(t: Object, spec: Dictionary, ctx: Dictionary, msg: String) -> void:
	var out: Variant = GVAssertions.compile(spec).call(ctx)
	t.eq(out, true, "%s should pass (got %s)" % [msg, str(out)])

## A spec that must FAIL returns a String reason — never `false`, never a crash.
static func _fail(t: Object, spec: Dictionary, ctx: Dictionary, msg: String) -> void:
	var out: Variant = GVAssertions.compile(spec).call(ctx)
	t.is_true(out is String, "%s should fail with a reason (got %s)" % [msg, str(out)])
