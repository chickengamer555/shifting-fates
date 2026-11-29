extends RefCounted

## Self-tests for GVHash — the canonical hash that locks a signed contract must be
## deterministic and independent of dictionary key order, but sensitive to any value change.

static func run(t: Object, _tree: SceneTree) -> void:
	var a := {"b": 1, "a": [1, 2, {"y": 2, "x": 1}]}
	var b := {"a": [1, 2, {"x": 1, "y": 2}], "b": 1}  # same content, keys reordered
	t.eq(GVHash.canonical_hash(a), GVHash.canonical_hash(b), "key order does not change the hash")

	var c := {"a": [1, 2, {"x": 1, "y": 3}], "b": 1}  # one nested value differs
	t.ne(GVHash.canonical_hash(a), GVHash.canonical_hash(c), "different content -> different hash")

	t.eq(GVHash.canonical_hash(a).length(), 64, "sha-256 hex is 64 chars")

	# matches(): empty expected always passes (not locked yet); comparison is case-folded.
	t.is_true(GVHash.matches(a, ""), "empty expected hash always matches")
	t.is_true(GVHash.matches(a, GVHash.canonical_hash(a).to_upper()), "match is case-insensitive")
	t.is_false(GVHash.matches(a, "deadbeef"), "a wrong hash does not match")

	# Scalar canonical forms are stable.
	t.eq(GVHash.canonicalize(true), "true", "bool true")
	t.eq(GVHash.canonicalize(null), "null", "nil")
