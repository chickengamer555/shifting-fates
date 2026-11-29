# Architecture

Godot 4.7, GDScript, Jolt physics. Statically typed GDScript throughout.

## Folder layout

| Folder | What lives there |
|---|---|
| `autoload/` | Singletons registered in `project.godot`: `GameState` (progress, unlocks, saves), `Settings` (preferences). No `class_name` on autoload scripts (avoids name clashes). |
| `scripts/core/` | Shared constants, e.g. `PhysicsLayers` (layer numbers and bit masks). |
| `scripts/player/` | The skater body, its camera, its visual rig and the shift phase ability. |
| `scripts/abilities/` | `SkaterAbility` base and subclasses: grind, grapple, rocket boost. |
| `scripts/scoring/` | Pure logic: tricks, combo multiplier, rank names, level point goal. No nodes needed to test them. `ScoreKeeper` is the one node: it turns a bound Skater's signals into banked points. |
| `scripts/grind/` | Grind rails and the grind balance minigame logic. |
| `scripts/world/` | Level pieces: portals, invisible barriers, level controller. |
| `scripts/levels/` | Scripts of specific story scenes: the opening, the intro, level 2's god lights. |
| `scripts/flow/` | `GameFlow`: the screen flow (menu, opening, levels) in the boot scene `scenes/game.tscn`. |
| `scripts/dialogue/` | Dialogue data resources and the runner that plays them. |
| `scripts/ui/` | Menus, HUD, dialogue box. |
| `scripts/dev/` | Developer tools (spectator camera). Not part of the shipped game flow. |
| `scenes/<same>/` | Scenes, mirroring the `scripts/` folders. |
| `data/` | Authored content as resources (dialogue sequences, trick tables). |
| `Assets/` | Original art, levels, environments and shaders. **All rights reserved** (see `ASSETS_LICENSE.md`). |

## Conventions

- **Call down, signal up.** Parents call methods on children; children emit signals.
  No `get_node("..")`. Cross-scene references use `%UniqueName` or exported `NodePath`s.
- **Logic separate from presentation.** Scoring, combo, grind balance and grapple-rope
  rules are plain `RefCounted`/`Resource` classes, so they are unit-testable without a scene.
- **Abilities are components.** The `Skater` hosts `SkaterAbility` child nodes and ticks
  them each physics frame (see `scripts/abilities/skater_ability.gd`). It feeds them the
  camera forward and heading (`update_aim`), keeps the horizontal velocity they add, skips
  its own movement while one `is_controlling_movement()`, and also skips gravity,
  `move_and_slide()` and air state while it `places_body_directly()` (grinding). Gated
  abilities name an `unlock_id`; the Skater enables them from GameState. Tricks are not an
  ability but are gated the same way: `LevelController.trick_gate` switches
  `Skater.tricks_enabled` (the intro never has them; level 1 gives them when its dialogue
  ends via `GameState.grant_ability(&"tricks")`; every later level has them).
- **Scoring flow.** A level wires `ScoreKeeper.bind(skater)` and `Hud.bind(skater, keeper)`.
  Air time and grind time both grow the combo multiplier; the Skater never counts a grind
  as air time.
- **Fonts** come from `FontLibrary` (`scripts/ui/font_library.gd`): the licensed fonts in the
  git-ignored `local_fonts/` when present, bundled `third_party/fonts/` otherwise. Never
  preload a `local_fonts/` file: it is absent in a fresh clone.
- **Dialogue** is drawn at the top of the screen with no panel (`DialogueBox`): every god is
  speaks through ONE `GodOrb` (an oscillating ball of light) at the top centre, which glides
  to the speaking god's colour (`DialogueSpeakers.TINTS`). Lines are `DialogueText` (god lines
  fade in word by word in Cinzel under the light; player lines fade in below it in plain,
  quieter Inter with no tag). `DialogueBox.set_frenzy` sends one line berserk (strobing
  light, glitched text) until the next line: level 2's `gods_flash` on the blue god's
  "I concur"; the white god's next line carries `gods_gift`, which grants the grapple. `scenes/dev/dialogue_preview_*` step the dialogue on
  a timer for screenshots.
- **Tutorial courses** (`LevelController.course_path` / `course_targets` + `TutorialCourse`):
  a level's dialogue lines with a `course_step` are not read out with the rest; once the
  rest is read, the course teaches them one at a time on the fly, in a chrome prompt
  (`ChromeKit`: gold chrome title, silver slab, ink words, a hint after a bail or a missed
  hook) with a gold arrow over the step's target in the level art and an edge-of-screen
  arrow while it is off screen. Level 1 teaches riding, jumps, flips, board tricks,
  upgrades, spins, grabs, manuals, grinding, the dash and combos on the art's Ramp, bounce
  pad and Cube beam; level 2 teaches the grapple after the gods' gift. Step rules live in
  `CourseProgress` (pure logic). `scenes/dev/course_preview.tscn` shows level 1's.
- **HUD** (`Hud`) is one thin strip across the top (score, goal bar, unlocked abilities) plus
  a `ComboPopup` drawn beside the skater (projected through the active camera) only while a
  combo is scoring; it flashes the banked points or "Bailed" and fades. Numbers are always
  Inter: The Jacatra draws its "0" as a logo, so it only ever gets the rank's letters.
- **Main menu** puts the `GodOrb` at top centre with `god_rays.gdshader` light branching
  out of it across the top, the title in Cinzel and four `WishButton`s bottom left.
- **Main menu background** is `MenuLivePan`: the level art scenes rendered live in a
  SubViewport, one at a time, with cameras and bodies stripped and physics paused.
- **Input actions** are declared in `project.godot` (see `docs/CONTROLS.md`).
- **Physics layers:** 1 `world`, 2 `player`, 3 `phaseable` (solid normally, passable while
  shifted), 4 `grind_rail`, 5 `trigger`. In code always use `PhysicsLayers`.
- Style: tabs, lines <= 100 chars, `snake_case` members, `PascalCase` classes, typed vars and
  return types, `signal.emit()` / `signal.connect()`, past-tense signal names.

## Testing

Behaviour is verified with the godot-verify headless matrix, kept outside this repo in a
sibling `harness/` folder (`harness/run.sh` stages a copy of the game and runs it).

## Portals

**Placing them.** Each level scene (`scenes/levels/*.tscn`) holds its exit as `Portal` and its
way in as `ArrivalPortal`. Both are drawn fully open in the editor, so you can see them while
you work.

- **Move or turn:** use the gizmo.
- **Resize:** set `opening_radius` in the Inspector, or use a uniform scale. The scale is folded
  into the radius when the game runs.
- **Saving:** when you save the scene, the portals are written to `data/portal_layout.tres`.
  That is how a portal in another world knows where its partner stands.
- **Using art markers instead:** turn on `follow_art_marker` and the portal is placed by the
  art's `Spawn` and `Portal` markers again.
- **Skater start:** the skater always starts in front of the way in.
- **Look:** each portal's Inspector has a **Look** group (rim colour and its hot core, glow,
  rim width and wobble, mist, sparkles, edge shading, light) and a **Motes** group (on/off,
  colour, amount, size, drift time, reach). Changes show at once in the editor. Untick
  `auto_rim_color` to keep your own rim colour; otherwise the game replaces it with the
  other world's main colour. Very high `glow_energy` burns the rim's core to white.

**Riding into them** (`scripts/world/portal_crossing.gd`, `portal_pull.gd`), after Portal 2:

- **Crossing:** the level is left when the rider's *body* passes the opening within 1.4× its
  drawn radius. A teleport never counts.
- **Camera:** the trailing camera's arm is pulled in so the camera follows the rider through.
  After arriving, the arm grows back, kept on the rider's side of the way in.
- **Magnet:** a gentle pull in a cone in front of each face steers sideways and, in the air,
  up/down drift into the opening. Forward speed is never changed, and steering hard away
  lets go.
- **Hint:** drifting motes in the rim's colour show the catch zone.

**Grappling through them.** The grapple's aim ray is carried on through an open opening into
the world seen beyond (`LevelController.trace_hook`, `Portal.trace_through`). The anchor sits
where the surface is seen through the opening. Hooks are carried across the crossing in the
handoff.
