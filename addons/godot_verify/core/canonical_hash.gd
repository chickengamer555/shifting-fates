class_name GVHash
extends RefCounted

## Deterministic hashing of a locked contract — the Godot analog of react-verify's
## `canonical-hash.ts`. A Tier-2 contract is canonicalised (dictionary keys sorted
## recursively) and hashed with SHA-256 so a negotiated, signed contract can be
## proven unchanged later.
##
## Caveat carried over verbatim from react-verify: this covers the declarative JSON
## only. Code invariants live in glue Callables and are NOT hashed — they are
## disclosed to the Critic instead.

## Canonical, stable string form of any JSON-like value (sorted keys, no whitespace).
static func canonicalize(value: Variant) -> String:
	match typeof(value):
		TYPE_DICTIONARY:
			var keys := (value as Dictionary).keys()
			keys.sort()
			var parts := PackedStringArray()
			for k in keys:
				parts.append("%s:%s" % [JSON.stringify(str(k)), canonicalize(value[k])])
			return "{%s}" % ",".join(parts)
		TYPE_ARRAY:
			var parts := PackedStringArray()
			for item in value:
				parts.append(canonicalize(item))
			return "[%s]" % ",".join(parts)
		TYPE_STRING, TYPE_STRING_NAME:
			return JSON.stringify(str(value))
		TYPE_BOOL:
			return "true" if value else "false"
		TYPE_NIL:
			return "null"
		_:
			return JSON.stringify(value)

## SHA-256 of the canonical form, as a lowercase hex string.
static func canonical_hash(value: Variant) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(canonicalize(value).to_utf8_buffer())
	return ctx.finish().hex_encode()

## True when `value` hashes to `expected_hex`. Empty `expected_hex` means "not locked
## yet" and always passes (so a contract can be authored before it is signed).
static func matches(value: Variant, expected_hex: String) -> bool:
	if expected_hex == "":
		return true
	return canonical_hash(value) == expected_hex.to_lower()
