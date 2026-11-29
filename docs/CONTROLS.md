# Controls

Every control below is rebindable in **Settings → Keyboard** and **Settings → Controller**
(pick a row, press the new key / button / stick / trigger; whatever had it swaps; Esc cancels).
Saved to `user://bindings.cfg` ([InputBindings](../autoload/input_bindings.gd)). Dialogue
names the controls on whichever device you used last.

## Controller (default, PlayStation names; Xbox pads show A / B / X / Y, LB / RB, LT / RT)

| Action | Button |
|---|---|
| Ride / steer (stick back: brake, then ride backwards at half speed) | Left stick |
| Look (also mid-trick; spin in the air by steering left / right) | Right stick |
| Jump | Cross |
| Push (hold to keep pushing) | R3 |
| Shift dash | L1 |
| Trick: tap + stick = flip trick; hold ~0.2 s, then stick = board trick; tap alone = Pop Shove-it; tap again mid-trick = upgrade; on the ground L3 + stick up / down = manual (L3 is the left stick click: press it in, then push the stick up / down) | L3 |
| Grind | Automatic: come down onto a rail or edge from at least 2.5 m above it, with it running your way, and you grind it. Anything near the floor (under 0.6 m above it, or the floor's own edges) also needs 24 m/s or more |
| Grab, front hand / back hand | Square / Circle |
| Brake | D-pad down |
| Grapple left / right | L2 / R2 |
| Rocket boost | R1 |
| Pause | Options |
| Menus | D-pad or left stick, Cross picks, Circle goes back, L1 / R1 change settings tab |
| Paint screen | Left stick moves the pointer, Cross paints / clicks, right stick turns, L2 / R2 zoom, Square next tool, Triangle mirror, L1 / R1 brush size, Circle undo, d-pad right / left next / last pose (painting yourself) |

Menus also answer W A S D and the arrow keys.

Dialogue moves on with Space or Cross (A on Xbox) only; clicks and other keys do nothing.

## Keyboard and mouse (default)

| Action | Key | Input action |
|---|---|---|
| Move / steer (third-person camera looks around with the mouse) | W A S D | `move_forward` `move_left` `move_backward` `move_right` |
| Hard push / start pushing | Shift | `push` |
| Jump (hold for a bigger spring jump) | Space | `jump` |
| Flip trick (in the air, Q with a direction in either order: W front flip, S back flip, A kickflip, D heelflip; two keys combine, e.g. Q + W + A = Front Kickflip). Hold the keys to keep repeating it while there is air | Q | `trick` |
| Spin (in the air: hold Q and move the mouse left / right; A / D alone also turn). Scored on landing: 180, 360, 540... | Q + mouse | `trick` |
| Board trick (in the air, the board spins under you). Hold Q about 0.2 s, then the direction: Q alone (tap and let go) Pop Shove-it, S Impossible, W 360 Shove-it, A Varial Kickflip, D Varial Heelflip, W + A 360 Flip, W + D Laser Flip, S + A Hardflip, S + D Inward Heelflip. C is a shortcut that always does the board trick (no hold needed): C Pop Shove-it, C + S Impossible, C + W 360 Shove-it, C + A Varial Kickflip, C + D Varial Heelflip, C + W + A 360 Flip, C + W + D Laser Flip, C + S + A Hardflip, C + S + D Inward Heelflip). Hold to repeat | C | `board_trick` |
| Brake | Z | `brake` |
| Ride backwards (stopped: S rides the board backwards at half the W push's speed; rolling forwards S brakes first) | S | `move_backward` |
| Grind (automatic: come down onto a rail or edge from at least 2.5 m above it, with it running your way, and you grind it. Anything near the floor (under 0.6 m above it) also needs 24 m/s or more. Riding along the ground or a small ollie never grinds. There is no grind key) | | |
| Shift (dash, phase in and out of the world) | E, or tap W twice quickly | `shift_phase` (`move_forward` twice within 0.28 s) |
| Grab, front hand / back hand (in the air; hold for more points). Add a direction for another grab: Ctrl Melon, Ctrl + W Nosegrab, Ctrl + S Method, Ctrl + A Mute, Ctrl + D Seatbelt; Alt Indy, Alt + W Crail, Alt + S Tailgrab, Alt + A Stalefish, Alt + D Roast Beef | Ctrl / Alt | `grab_left` / `grab_right` |
| Two-handed grab (in the air, both grab keys): Christ Air, + W Superman, + S Rocket Air, + A / D Judo | Ctrl + Alt | `grab_left` + `grab_right` |
| Upgrade: tap the same trick again while it still turns: Kickflip -> Double Kickflip, Heelflip -> Double Heelflip, Back Flip -> Double Back Flip, 360 Shove-it -> 540 Shove-it | Q / C again | `trick` / `board_trick` |
| Spin combo: land a shove-it, back flip or front flip with a 180 or more spin in the same air: Big Spin, Rodeo Flip, Misty Flip | Q / C + spin | |
| Manual (on the ground, rolling): Q + W Manual, Q + S Nose Manual. W / S keep the balance; jump out of it to carry the combo on | Q + W / S | `trick` |
| Combo meter (the chrome bar on the left): tricks in a row fill it slowly (it is meant to be rare); it only drains a little after 4 s of doing nothing, and a bail takes a fifth. Full, it opens the zone: a quick burst mid-flight, not a cutscene. The world freezes and goes chrome with light rays, you keep flying and steering (A / D) with weak gravity, and touching down pops you back up. Your own trick and grab keys do nothing there. 5 notes (0.7 s apart): a button appears beside you as a chrome ball (pad: Cross / Circle / Square / Triangle; keyboard: K / L / J / I) with a chrome ring closing on it; press it when the ring touches the button (PERFECT / GOOD / MISS; free cam is off in the zone). Every hit does a crazy trick (each zone deals one board throw, one board orbit, one overhead or layout, one cork spin and a wildcard) and fills a slice of the long bar; the multiplier climbs twice as fast. Then the bar shrinks to an orb that slams into you: your combo banks and you are boosted up (60 to 110 m/s) and forward (22 to 40 m/s, the way you hold the movement keys), higher the fuller the bar, and you can steer the flight with A / D | K L J I / face buttons in the zone | `zone_cross` / `zone_circle` / `zone_square` / `zone_triangle` |
| Grapple left / right: hold to swing (no cooldown). The hook goes to the marker (up to 200 m). A hook more than 25 m away zips you in (unless you are falling: then it swings), a hook above you in the air gives a tiny zip up, and the rope lets go at the top of the swing (or after 0.6 s slack). Swinging low skims the floor (hold S to land instead); landing while hooked lets go. W pumps, S brakes, A / D steer; hold Q / C or a grab for tricks mid-swing. Let go yourself while rising for a boost. Leaving a rope never puts you above 35 m/s (or the speed you hooked at). The first 2 hooks in a level are free; after that each costs 200 points in level 1, doubling each level up to at most 2000, and takes 0.2 off your combo multiplier (a red '-200' / '-0.2x' shows it); with too few points the crosshair turns red. Hooking through an open portal zips you through it | Left / right mouse | `grapple_left` / `grapple_right` |
| Rocket boost (hold) | Middle mouse | `rocket_boost` |
| Pause | Esc | `pause` |
| Free cam (photo mode; also the Free Cam button in the pause menu): freezes time, free spectator camera. W A S D fly, E / Q up / down, Shift faster, hold right mouse to look; Z / X (or the bar's pose arrows) change the rider's pose (grabs, flips, grind, bail); on a controller the left stick flies, the right stick looks and the d-pad moves a pointer that Cross clicks with (the bar's toggles, pose arrows, Download, Exit), H hides / shows the UI, Enter downloads a PNG to Pictures/Shifting Fates; P / Triangle or Esc exits | P / Triangle | `free_cam` `free_cam_toggle_ui` `free_cam_download` `free_cam_pose_prev` `free_cam_pose_next` |
| Dev: spectator camera | Tab | `toggle_spectator` |
| Dev: test hub (debug builds; every scene, everything unlocked) | F1 | `toggle_test_hub` |

## Paint screen

Opens in the intro (paint yourself, then your board) and from **Esc → Repaint** in any
level (choose Yourself or Your board; the game stays paused and Done brings the pause
menu back). Paint always carries on from your saved look.

| Action | Input |
|---|---|
| Paint / use the tool | Left drag on the model |
| Turn the view | Left drag off the model, or right drag |
| Zoom | Mouse wheel |
| Brush | B |
| Paint bucket (fills the connected area of the colour you click; "Whole part" in the panel fills the whole part) | F |
| Eraser (back to the unpainted look) | E |
| Eyedropper (take a colour off the model) | I, or Alt + click |
| Mirror left and right on / off | X |
| Brush size | [ and ] |
| Undo (strokes and fills) | Ctrl + Z |
| Pose (painting yourself: crouch, ollie, grabs, flips, grind... to reach what the standing pose hides; Done stands you back up) | P next, Shift + P last, or the panel's Pose button |

Opacity and softness are sliders in the panel's Brush section. Painting the board, the view
centres on the board and swings right round it, under the floor too, so the grip and the
underside can both be painted.

## Developer test hub

`scenes/dev/test_hub.tscn` lists every playable scene: the main menu (the full game flow),
the opening, the intro, the intro started at its paint step, levels 1 to 3 and the skate test
(`scenes/main.tscn`). Pick one to go there with every ability unlocked. The hub runs on its
own GameState (`unlock_all`) with its own save and paint files (`user://test_hub_save.cfg`,
`user://test_hub_appearance.tres`), so your real save and look are never touched.

- Open it directly, or press **F1** (`toggle_test_hub`) anywhere in a debug build.
- In a chosen scene, **Esc** then **Quit** returns to the hub list (inside the full game flow,
  use F1). Finishing a level goes on to the next one.
- Add a scene by adding one line to `TestHub.ENTRIES` (`scripts/dev/test_hub.gd`).
