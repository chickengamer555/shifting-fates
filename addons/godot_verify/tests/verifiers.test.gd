extends RefCounted

## Self-tests for the static verifiers — each flags its own violation and passes clean code.
## This also guards the shared _re (cached regex) + _nums refactor by driving every
## verifier's patterns through real source, catching a broken pattern the matrix would miss.

const STYLE := preload("res://addons/godot_verify/verifiers/gdscript_style.gd")
const TYPING := preload("res://addons/godot_verify/verifiers/static_typing.gd")
const ARCH := preload("res://addons/godot_verify/verifiers/node_architecture.gd")
const SIGNALS := preload("res://addons/godot_verify/verifiers/signals_verifier.gd")

static func run(t: Object, _tree: SceneTree) -> void:
	var policy := GVPolicy.defaults()

	var style := STYLE.new()
	_fails(t, style, policy, "func BadName() -> int:\n\treturn 1\n", "PascalCase func flagged")
	_fails(t, style, policy, "    var x := 1\n", "space indentation flagged")
	_fails(t, style, policy, "var a := b if c && d else e\n", "&& operator flagged")
	_clean(t, style, policy, "func good_name() -> int:\n\treturn 1\n", "clean style passes")
	# '#' inside a string must not read as a comment, and && inside a string is not a violation.
	_clean(t, style, policy, "var s := \"a && b\"\n", "&& inside a string is not flagged")

	var typing := TYPING.new()
	_fails(t, typing, policy, "var x = 5\n", "untyped var flagged")
	_fails(t, typing, policy, "func f():\n\tpass\n", "missing return type flagged")
	_clean(t, typing, policy, "var x: int = 5\nfunc f() -> void:\n\tpass\n", "typed code passes")
	# ':' inside a dict literal value must not read as a type annotation.
	_clean(t, typing, policy, "var d := {\"a\": 1}\n", "dict literal is not an untyped var")

	var arch := ARCH.new()
	_fails(t, arch, policy, "func _ready() -> void:\n\tadd_child(get_node(\"../Foo\"))\n", "'..' path flagged")
	_fails(t, arch, policy, "func _process(d: float) -> void:\n\tvar n := $Sprite\n", "get_node in _process flagged")
	_clean(t, arch, policy, "func _ready() -> void:\n\tvar n := $Sprite\n", "clean architecture passes")

	var sig := SIGNALS.new()
	_fails(t, sig, policy, "func f() -> void:\n\temit_signal(\"died\")\n", "emit_signal flagged")
	_fails(t, sig, policy, "func f() -> void:\n\tt.connect(\"timeout\", _on)\n", "string connect flagged")
	_clean(t, sig, policy, "signal door_opened\nfunc f() -> void:\n\tdied.emit()\n", "clean signals pass")

	# Policy override actually relaxes a rule: disabling the operator ban clears the &&.
	var relaxed := GVPolicy.defaults()
	relaxed["style"]["ban_logic_operators"] = false
	_clean(t, style, relaxed, "var a := b if c && d else e\n", "relaxed policy allows &&")

## The verifier must emit at least one FAIL over `src`.
static func _fails(t: Object, verifier: Object, policy: Dictionary, src: String, msg: String) -> void:
	t.is_true(_has_fail(verifier, policy, src), msg)

## The verifier must emit NO FAIL over `src`.
static func _clean(t: Object, verifier: Object, policy: Dictionary, src: String, msg: String) -> void:
	t.is_false(_has_fail(verifier, policy, src), msg)

static func _has_fail(verifier: Object, policy: Dictionary, src: String) -> bool:
	var ctx := {"source_text": src, "source_path": "res://x.gd", "policy": policy}
	for c in verifier.run(ctx):
		if c.status == GVTypes.STATUS_FAIL:
			return true
	return false
