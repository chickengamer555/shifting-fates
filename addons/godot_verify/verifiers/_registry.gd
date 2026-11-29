class_name GVVerifiers
extends RefCounted

## Registers the built-in verifier set. GDScript has no import side effects, so this
## is the explicit analog of react-verify's `verifiers/index.ts` barrel: the matrix
## calls register_all() once before running any unit.

const _STYLE := preload("res://addons/godot_verify/verifiers/gdscript_style.gd")
const _TYPING := preload("res://addons/godot_verify/verifiers/static_typing.gd")
const _PARSE := preload("res://addons/godot_verify/verifiers/parse_clean.gd")
const _ARCH := preload("res://addons/godot_verify/verifiers/node_architecture.gd")
const _SIGNALS := preload("res://addons/godot_verify/verifiers/signals_verifier.gd")
const _SCENE := preload("res://addons/godot_verify/verifiers/scene_contract.gd")
const _ERRORS := preload("res://addons/godot_verify/verifiers/runtime_errors.gd")
const _PERF := preload("res://addons/godot_verify/verifiers/performance.gd")

static func register_all() -> void:
	GVRegistry.register_verifier(_STYLE.new())
	GVRegistry.register_verifier(_TYPING.new())
	GVRegistry.register_verifier(_PARSE.new())
	GVRegistry.register_verifier(_ARCH.new())
	GVRegistry.register_verifier(_SIGNALS.new())
	GVRegistry.register_verifier(_SCENE.new())
	GVRegistry.register_verifier(_ERRORS.new())
	GVRegistry.register_verifier(_PERF.new())
