---
name: adaptive-quality-watchdog
category: rendering
dimension: either
summary: Averages frame time over a short window and steps graphics quality down one level when the game keeps running slow, never back up, for the whole session.
source: LSD Detective (own game)
license: Own code
classes: QualityWatchdog
---

# Adaptive quality watchdog

A node that watches how long frames take. Every 1.5 seconds it works out the average frame time.
If that is slower than 45 frames a second, it drops quality one level and emits
`quality_changed(level)`. Your code listens and turns things down: a lower-resolution background,
fewer shader layers, no post-process.

It never steps back up. If it did, a machine on the edge would drop, speed up, go back up, slow
down, and flicker between levels forever. The level is a static variable, so once a slow machine
has dropped it stays dropped for the rest of the session, even across scene changes.

## Use it when

The game has a heavy effect that some machines (old laptops, browsers, phones) can't run, and you
would rather it quietly get cheaper than ship a settings menu. It suits web exports, where you
can't know the player's hardware.

## Don't use it when

The player should choose quality themselves, or the slowdown comes from game logic rather than
drawing. Turning graphics down won't fix a slow script. It also can't help a game that is slow
from the first frame of a loading screen, because it only measures while `watching` is true.

## How to use it

Add `quality_watchdog.gd` to your main scene and fill `levels` with one array per setting:

    levels = {"res_div": [2.5, 4.0, 6.0, 8.0], "post_fx": [true, true, true, false]}

Then:

    watchdog.quality_changed.connect(_apply_quality)
    watchdog.watching = phase == Phase.PLAY   # only measure real gameplay

    func _apply_quality(level: int) -> void:
        background.set_res_div(watchdog.value(&"res_div"))
        trip_layer.visible = watchdog.value(&"post_fx")

A new watchdog that starts at a level above 0 emits `quality_changed` once on the next frame, so a
reloaded scene applies the dropped settings without extra code. `step_down()` drops a level by
hand, and `QualityWatchdog.reset_session()` goes back to 0.

A cheap trick that pairs with it, from the same game: draw a heavy full-screen pattern into a small
`SubViewport` (say a quarter of the screen size), and show it stretched up in a `TextureRect` with
linear filtering. Soft, flowing patterns look the same and cost a fraction. Each quality level can
then just use a bigger divisor for the SubViewport size.

## Traps

- Only measure while the game is doing the thing you want to protect. Menus, pauses and loading
  screens have odd frame times. Set `watching` false there; it throws the partial window away.
- With vsync on, a machine that can't keep 60 fps often drops straight to 30. That's below 45, so
  it steps down. That's usually what you want.
- A long hitch counts as `max_frame_time` (0.1 s), so a single load or shader compile can't trip it.
  Many hitches in one window still can.
- The level is static, so it outlives the node and the scene. Tests and a "reset graphics" button
  must call `QualityWatchdog.reset_session()`.
- `value()` uses the last item of a short array, so `[true, true, false]` stays false at level 3.
  A missing key returns the default you pass.
- Frame timing is tested by feeding made-up frame times. Nobody has checked it against a real
  slow machine from these tests.

## Try it

Run `demo.tscn` and hold Space. Each frame then takes an extra 35 ms. About every 1.5 s the level
goes down one, to 3, and the background darkens. Let go: it stays there.

## Changed from the source

- The watchdog was a few lines inside the game's main script. It is a node now, with the window,
  threshold, clamp and level count as exports and the per-level settings as a dictionary.
- Each frame was clamped at 0.5 s. At 60 fps a single hitch longer than about 0.4 s then pushed the
  window's average over 1/45 s and dropped quality on its own. The clamp is now 0.1 s, and a test
  shows the old value tripping.
- It emits `quality_changed` instead of calling the game's background, figure, lamp and trip layer
  directly. A new instance announces a level above 0 on the next frame, which the game did by hand.
- The game reset the window whenever it wasn't in play or countdown. That is `watching` now.
- `step_down()`, `value()` and `reset_session()` were added.
