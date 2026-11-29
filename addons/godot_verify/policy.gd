class_name GVPolicy
extends RefCounted

## The project's GDScript policy — the source of truth the static verifiers read on
## every run. The Godot analog of react-verify's design-token `policy.ts`, but the
## rules encode the official GDScript style guide, the static-typing guide, and the
## scene-organization best practices instead of Tailwind tokens.
##
## A consuming game overrides any subset by calling [method set_active] with a dict
## that is merged over [method defaults] — e.g. to relax line length or add an
## allow-list. See `docs/godot-best-practices.md` for the cited rationale of each
## rule.

static var _active: Dictionary = {}

## The default ruleset. Every key is overridable per-project.
static func defaults() -> Dictionary:
	return {
		"style": {
			"require_tabs": true,                       # style guide: tabs, not spaces
			"max_line_length": 100,                     # hard cap (soft target 80)
			"func_name_re": "^_?[a-z][a-z0-9_]*$",      # snake_case, private with leading _
			"var_name_re": "^_?[a-z][a-z0-9_]*$",       # snake_case
			"const_name_re": "^[A-Z][A-Z0-9_]*$",       # CONSTANT_CASE
			"signal_name_re": "^[a-z][a-z0-9_]*$",      # snake_case
			"class_name_re": "^[A-Z][A-Za-z0-9]*$",     # PascalCase
			"ban_logic_operators": true,                # use and/or/not, not &&/||/!
		},
		"typing": {
			"require_typed_vars": true,                 # var x: T  /  var x := v
			"require_typed_returns": true,              # func f() -> T
		},
		"architecture": {
			"ban_parent_paths": true,                   # no ".." in node paths
			"ban_get_node_in_process": true,            # cache in @onready, don't fetch per frame
		},
		"signals": {
			"prefer_emit_method": true,                 # signal.emit() over emit_signal("..")
			"prefer_callable_connect": true,            # signal.connect(cb) over connect("..", ..)
			"past_tense_hint": true,                    # warn on non-past-tense signal names
		},
		"performance": {
			"max_physics_ms": 0.0,                      # 0 disables the runtime perf gate
		},
	}

## The active ruleset (defaults deep-merged with any project overrides).
static func active() -> Dictionary:
	var base := defaults()
	_deep_merge(base, _active)
	return base

## Replace the project overrides. Call this from the game's verify/policy.gd.
static func set_active(overrides: Dictionary) -> void:
	_active = overrides.duplicate(true)

## The project overrides as sorted "group.key=value" entries, one per overridden leaf.
static func overrides() -> PackedStringArray:
	var out := PackedStringArray()
	_flatten(_active, "", out)
	out.sort()
	return out

static func _flatten(value: Dictionary, prefix: String, out: PackedStringArray) -> void:
	for k in value:
		var key := "%s%s" % [prefix, k]
		if value[k] is Dictionary:
			_flatten(value[k], key + ".", out)
		else:
			out.append("%s=%s" % [key, JSON.stringify(value[k]).trim_prefix("\"").trim_suffix("\"")])

static func _deep_merge(into: Dictionary, over: Dictionary) -> void:
	for k in over:
		if into.has(k) and into[k] is Dictionary and over[k] is Dictionary:
			_deep_merge(into[k], over[k])
		else:
			into[k] = over[k]
