# Godot Verify kernel

The framework. Vendored into a game at `addons/godot_verify/` (every `preload` path is
`res://addons/godot_verify/...`). Pure GDScript, no third-party dependencies. The
public types are global `class_name`s (`GVTypes`, `GVRegistry`, `GVVerifier`,
`GVRunner`, `GVContractLoader`, `GVAssertions`, `GVContract`, `GVHash`, `GVPolicy`,
`GVReporter`, `GVSpecLoader`, `GVRedproof`, `GVVerifiers`) — reference them directly, don't `preload`
them (that just shadows the global).

## `core/`

- **types.gd (`GVTypes`)** — `Verdict` enum, status/kind/family constants, and the
  `Check` / `Fixture` / `Invariant` / `Unit` data classes. `verdict_of(checks,
  observed)` rolls checks up: not observed → BLOCKED, any `fail` → FAIL, else PASS.
- **verifier_base.gd (`GVVerifier`)** — base class. Override `run(ctx) -> Array` of
  `Check`. `ok/fail/warn` constructors. `family` is `"static"` or `"runtime"`.
- **registry.gd (`GVRegistry`)** — static registries for units + verifiers;
  `verifiers_for(unit, family)`, `build_manifest()`, and the `load_errors()` the matrix
  turns into failing cells.
- **runner.gd (`GVRunner`)** — `run_static(unit)` and `await run_fixture(unit, fixture,
  tree)`. Owns mount → property overrides → signal counters → `act()` → frame stepping
  → observe → free. Input pressed via `ctx["press"].call(action)` is auto-released.
  `open_error_sink()` / `close_error_sink()` manage the Logger sink; pass it to
  `GVRunner.new(policy, sink)` and each fixture's errors land in `ctx.errors`.
- **error_sink/error_sink.gd** — a Godot 4.5+ `Logger` that buffers errors under a mutex.
  It has no `class_name`, is only `load()`ed after a `ClassDB` check, and its folder has a
  `.gdignore`, so a 4.4 project never parses it.
- **contract.gd (`GVContract`)** — reads the `verify_*` metadata surface off a mounted
  scene (`read`, `read_all`, `has_surface`, `unit_id_of`).
- **assertions.gd (`GVAssertions`)** — compiles a declarative assertion dict into a
  `Callable(ctx) -> true | String`. Kinds: node-present, node-absent, property-equals,
  property-matches-fixture, property-in-range, group-count, node-count, signal-emitted,
  text-matches, no-errors. Ordered comparisons (`>`, `<`, …) against a non-number fail
  cleanly rather than crashing the run. Nothing passes vacuously: a missing property, an
  unknown signal, a NaN/INF or unbounded range, or a missing parent for `node-absent`
  fails. `no-errors` returns `{skip}` when errors aren't captured (4.4).
- **contract_loader.gd (`GVContractLoader`)** — merges `*.contract.json` (truth) + glue
  (mechanics) into a `Unit` and registers it. **Completeness gate**: a `code: true`
  invariant with no matching glue check (or a stray glue check) is reported, and the
  unit gets a failing wiring predicate so the matrix goes red rather than silently
  passing.
- **canonical_hash.gd (`GVHash`)** — sorted-key canonical form + SHA-256 to lock a
  signed contract (covers the JSON, not glue predicates — same caveat as react-verify).
- **validate.gd (`GVValidate`)** — structural "silent-pass" guards for a unit: a real
  lie-catcher exists, and every `only_fixtures` / `expected_fail` reference resolves to a
  declared fixture. The matrix turns each violation into a failing `[structure]` cell;
  the rules live here so they are unit-testable in isolation.

## `verifiers/`

Static: `gdscript_style`, `static_typing`, `parse_clean`, `node_architecture`,
`signals`. Runtime: `scene_contract`, `invariants` (run by the runner),
`runtime_errors`, `performance`. `_registry.gd (`GVVerifiers`)` preloads and registers
them all (these have no `class_name`, so they ARE preloaded). Their rules and citations
live in `../docs/godot-best-practices.md`.

## `harness/`

- **matrix.gd** — the headless oracle, run by `run_matrix.sh` (user args `--nonce=`,
  `--unit=A,B`, `--require-red`, `--tier=`, `--lock`, `--relock`, `--reason=`). Prints the
  grid and writes `res://.verify/result.json`. Enforces the structural rules and the lock,
  records repro red proofs, and clears the registry before quitting (static Callables
  freed at engine teardown used to corrupt the heap).
- **reporter.gd (`GVReporter`)** — grid + summary + failing-cell list; applies the
  lie-catcher inversion (an `expected_fail` cell is green when it FAILED on its
  `must_fail` invariants). Zero cells is RED.
- **spec_loader.gd (`GVSpecLoader`)** — discovers `*.verify.gd` and calls their
  `static register()`; a spec that won't load and a contract no glue registered are
  load errors.
- **redproof.gd (`GVRedproof`)** — records each FAIL of a `repro: true` fixture under
  `res://.verify/redproof/`, and lists repro fixtures with no record (`--require-red`).
- **lock.gd (`GVLock`)** — sha256 of every contract, glue file, `verify/policy.gd` and
  `verifiers/_registry.gd` into `res://verify/lock.json`; diffs it on every run (drift is a
  `[lock]` cell) and appends re-locks to `res://verify/lock-history.jsonl`.
- **verify_handle.gd** — the `GVVerify` autoload; the live-channel `window.__verify`
  analog.

## `tests/`

The kernel's own unit tests — the sibling of the matrix, for the framework itself.
`run_tests.gd` is a `SceneTree` (like `matrix.gd`): it discovers every `*.test.gd`, calls
each one's `static func run(t, tree)` (a suite that fails to load is a failure), runs
end-to-end runner and error-capture tests, and prints a `TESTS_RESULT: GREEN|RED`
sentinel. The repo's `tests/run_matrix.test.sh` then drives the real wrapper. Run from the repo root with `run_tests.ps1` /
`run_tests.sh`, or in CI. Add a suite by dropping `<name>.test.gd` (with a
`static func run(t, tree)`) beside the others — the `t` accumulator offers
`ok/eq/ne/is_true/is_false/approx/contains`. These ship with the kernel so a consuming game
can validate its vendored copy too.

## Authoring a unit

`<Unit>.contract.json` (see `schemas/unit-contract.schema.json`) carries fixtures and
invariants. `<Unit>.verify.gd` carries the mechanics:

```gdscript
extends RefCounted
const SCENE := preload("res://scenes/player.tscn")

static func register() -> void:
	GVContractLoader.register_from_file("res://verify/specs/Player.contract.json", {
		"build": func() -> Node: return SCENE.instantiate(),
		"acts": { "moving-right": func(ctx): (ctx["press"] as Callable).call("move_right") },
		"code_checks": { "speed-positive": func(ctx): return (ctx["root"] as Player).speed > 0.0 },
	})
```

See `../test-project/verify/specs/Body.*` for a worked unit with a lie-catcher.
