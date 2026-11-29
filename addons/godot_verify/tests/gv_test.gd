extends RefCounted

## Tiny assertion accumulator for the kernel self-tests. This is NOT the harness — the
## headless matrix is the game oracle; this is the framework's own unit-test scaffold,
## the analog of vitest's `expect` for the react-verify kernel. Each suite gets one
## instance, which tallies passes and collects human-readable failure lines. No
## `class_name` on purpose: the test layer must add zero globals to a consuming game.

var suite: String
var passed: int = 0
var failures: Array[String] = []

func _init(p_suite: String) -> void:
	suite = p_suite

## Core assertion: record a pass, or a failure with a message.
func ok(condition: bool, message: String) -> void:
	if condition:
		passed += 1
	else:
		failures.append(message)

func is_true(value: Variant, message: String = "expected true") -> void:
	ok(value is bool and value, "%s (got %s)" % [message, _show(value)])

func is_false(value: Variant, message: String = "expected false") -> void:
	ok(value is bool and not value, "%s (got %s)" % [message, _show(value)])

func eq(got: Variant, want: Variant, message: String = "eq") -> void:
	ok(_deep_eq(got, want), "%s: got %s, want %s" % [message, _show(got), _show(want)])

func ne(got: Variant, want: Variant, message: String = "ne") -> void:
	ok(not _deep_eq(got, want), "%s: both %s" % [message, _show(got)])

func approx(got: float, want: float, message: String = "approx") -> void:
	ok(is_equal_approx(got, want), "%s: got %f, want %f" % [message, got, want])

## `got` must be a String containing `needle`. Handy for verifier failure details.
func contains(got: Variant, needle: String, message: String = "contains") -> void:
	var s := str(got)
	ok(needle in s, "%s: %s does not contain '%s'" % [message, _show(s), needle])

## Assert a Callable does NOT crash the process — returns whatever it produced. GDScript
## has no try/catch, so this cannot trap a hard error; it documents intent and guards the
## common "returns an error string instead of throwing" contract the kernel relies on.
func no_throw(callable: Callable, message: String = "should not throw") -> Variant:
	var result: Variant = callable.call()
	passed += 1
	return result

func has_failures() -> bool:
	return not failures.is_empty()

# ---------------------------------------------------------------------------

func _deep_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		# Allow int/float cross-comparison so 3 == 3.0 in expectations.
		if (a is float or a is int) and (b is float or b is int):
			return is_equal_approx(float(a), float(b))
		return false
	match typeof(a):
		TYPE_ARRAY:
			if (a as Array).size() != (b as Array).size():
				return false
			for i in (a as Array).size():
				if not _deep_eq(a[i], b[i]):
					return false
			return true
		TYPE_DICTIONARY:
			var da := a as Dictionary
			var db := b as Dictionary
			if da.size() != db.size():
				return false
			for k in da:
				if not db.has(k) or not _deep_eq(da[k], db[k]):
					return false
			return true
		_:
			return a == b

func _show(v: Variant) -> String:
	if v is String:
		return "'%s'" % v
	return str(v)
