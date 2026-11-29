class_name TickBlend
extends RefCounted
## When to draw a body between physics ticks ([SkaterCamera], [Skater]).
##
## Moving only on the tick looks fine while every drawn frame has a tick of its own (a 60 Hz
## screen, 60 ticks a second). Drawing between the last two ticks then only adds a tick of
## lag. It pays once frames come without a tick: a faster screen, or slow-mo and hit-stop
## ([member Engine.time_scale]), when ticks come far apart. [method blend] gives the share
## to draw toward the newest tick: 1 (the newest tick itself) while every recent frame had a
## tick, else [method Engine.get_physics_interpolation_fraction].

## Frames a frame without a tick keeps drawing between ticks for (about half a second).
const HOLD_FRAMES := 30

var _last_tick: int = -1
var _hold: int = 0


## Call once per drawn frame. Returns 0..1: how far from the last tick but one toward the
## last tick to draw this frame.
func blend() -> float:
	var tick := Engine.get_physics_frames()
	if tick == _last_tick:
		_hold = HOLD_FRAMES
	elif _hold > 0:
		_hold -= 1
	_last_tick = tick
	if _hold <= 0:
		return 1.0
	return clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
