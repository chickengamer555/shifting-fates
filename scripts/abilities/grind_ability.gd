class_name GrindAbility
extends SkaterAbility
## Grinding, automatic (user 2026-11-28: 'just actually remove the grind button', then 'they
## should only trigger if you fell from a high height'): coming down onto a [GrindRail] or any
## sharp edge of the level art, in the air and falling, at least [member min_grind_drop] m
## below the highest point the feet reached since the rider last stood on the ground or a
## grind, locks on and the rider slides along it. Riding along the ground, a small ollie or a
## dash along the ground never grinds. There is no grind key: the grind action is never read.
## A grind starting within [member dash_grind_window] s of a dash enters at no more than the
## speed before the dash plus [member dash_grind_margin] (the burst is not carried on).
##
## What can be ground: every hand-placed rail (group [constant GrindRail.GROUP]) and every
## sharp convex edge of the solid level geometry (the top edges of a box, the lip of a ramp,
## the rim of a disc), found by [GrindEdges] / [EdgeFinder] once when the level loads.
## Either is ridden as a [GrindTrack] ([member track]).
## [br]While grinding this ability owns the skater's movement ([method is_controlling_movement]
## is true) and [method places_body_directly]: every tick it places the body on the track at
## [member ride_height] above it and sets [code]velocity[/code] along it, so the host
## skips its own gravity, [code]move_and_slide()[/code] and air state that frame (a rail is
## neither ground nor air: no take-off, no air time). Speed is kept with slight friction, never
## dropping below [member min_grind_speed]; the full rolling speed carries onto the track
## whatever the entry angle. A/D feed a [GrindBalance] minigame (read
## [member balance] for the HUD bar). The grind ends:
## [br]- at the track end, or where an edge runs into other geometry (a ramp's side edge
##   meeting the ground): launched off with the speed plus a small pop (clean); a round rim
##   (a loop) has no end,
## [br]- on a fresh jump press: jumps off along the track (clean),
## [br]- when the balance bar hits an end: [signal thrown_off]. Losing the balance is not a
##   bail: the rider is thrown off the side it leant to with a small hop, keeps most of the
##   speed ([member throw_speed_keep]) and rides on; the grind still ends clean, so the combo
##   carries on.
## Slowing down mid-grind does not end it (friction and the balance do).
## [br]After any end the ability waits [member rearm_time] before it can snap again, and
## after being thrown off nothing snaps until the board is back on the ground. A track only
## snaps while the
## feet are alongside it, not past either end, so the skater never re-grabs the track it just
## left.
## [br]The rider never grinds inside other geometry: a track is only snapped onto where the
## rider's own collision shape fits at its rail spot ([method _clear_at]) and nothing stands
## between the rider and that spot (no snapping through a wall or floor), and a grind ends
## cleanly the moment the way on is blocked (an overhang, a wall across the edge). A rail
## ([GrindRail]) is different ([member rails_hold]): it holds the rider until its end, a jump,
## a dash off it or the balance lost; whatever stands across it is ridden through.
## [br]Bends and bumps (user 2026-11-28): at a track end the grind carries on onto a track
## that continues from it ([method _carry_on], up to [member max_join_turn_deg]); a low
## obstacle across the way just ahead is hopped ([method _hop_needed]).
## [br]A floor-level track (on or under [member low_track_clearance] over the floor, or a
## floor's own edge) also needs [member low_track_min_speed].
## [br]Snapping reaches [member air_snap_distance] for a track running within
## [member catch_parallel_deg] of the way the rider travels, else only
## [member catch_side_reach] m flat (the board lands on it); never a track more than
## [member auto_align_deg] off the travel (crossing an edge never grabs it), an edge of the
## art shorter than [member catch_min_edge_length], or while the rocket boost fires
## ([method _catchable]). While the rider is falling, the edge it would lock
## onto glows
## ([member highlight], up to [member highlight_distance] away). Locking on throws a spark
## burst ([member burst]) with a metal clack and a pad rumble; a light rumble runs while
## grinding.
## [br]While grinding, [member sparks] (a [CPUParticles3D] the ability adds to the skater,
## "GrindSparks") spray from the contact point, faster the faster the grind.
## Disabling the ability mid-grind ends the grind cleanly.
## [br][b]Landing slide[/b] (user 2026-11-28): landing clean, after a drop of at least
## [member min_grind_drop] m like a grind, at [member slide_min_speed] m/s or more (and at
## least [member low_track_min_speed]: it is a floor grind), on any
## surface (the ground too), starts a slide
## grind instead of a plain landing ([member sliding]). It plays like a rail: the board runs
## straight on the way it landed, [member slide_boost] m/s faster, the speed held with only
## [member slide_friction]; A/D balance the same [GrindBalance] meter (shown by the HUD) and
## losing it throws the rider off the side it leant to ([signal thrown_off], clean); sparks
## spray from the board and the combo stays open as on a rail ([signal grind_started] with no
## rail, [member track] null). It owns the movement (no steering) but the skater still
## moves and slides against the world. It ends cleanly when a jump is pressed (the skater's
## own jump then takes it), the board leaves the surface, S brakes,
## or the speed falls under [member slide_end_speed]. A rail or edge in reach while sliding
## still locks on.

## Emitted when the skater locks onto a track: [param rail] is the [GrindRail], or null on
## an edge of the level art (read [member track]).
signal grind_started(rail: GrindRail)
## Emitted when the grind finishes; [param clean] is false only when it was cut short by
## something other than the rider (never for a lost balance).
signal grind_ended(clean: bool)
## Emitted when the balance bar tipped over and the rider was thrown off the rail.
signal thrown_off
## Emitted when a dash surged along the rail, still grinding ([method rail_dash]).
signal rail_dashed
## Emitted when a grind trick ([GrindTricks]) starts, or &"" when the rider goes back to a
## plain grind.
signal grind_trick_changed(trick_id: StringName)

const JUMP_ACTION := "jump"
const LEFT_ACTION := "move_left"
const RIGHT_ACTION := "move_right"
const TRICK_ACTION := "trick"
const BOARD_TRICK_ACTION := "board_trick"
const FORWARD_ACTION := "move_forward"
const BACK_ACTION := "move_backward"
## Q held this long (s) picks a slide when the skater has no board_hold_time of its own.
const BOARD_HOLD_TIME := 0.2
## Distance (m) from each rail end inside which a rail can't be snapped onto.
const END_MARGIN := 0.05
## An edge counts as buried (ends the grind) when other geometry sits between
## [constant BURY_CLEARANCE] and [constant BURY_PROBE] metres above it (the ground it runs
## into, or no room for the rider).
const BURY_CLEARANCE := 0.05
const BURY_PROBE := 0.9
## The fit test lifts the rider's shape this far (m) off the track and narrows it to
## [constant CLEARANCE_SHRINK] of its radius, so the track's own faces (sloping away from
## the crease, or rising with a steep edge) never count as being in the way.
const CLEARANCE_LIFT := 0.3
const CLEARANCE_SHRINK := 0.8
## The ridden edge's own art counts as in the way only for the rider's body narrowed to this
## share of its radius and lifted [constant OWN_ART_LIFT] m off its feet
## ([method _inside_own_art]), so the faces meeting at the edge never do.
const OWN_ART_SHRINK := 0.5
const OWN_ART_LIFT := 0.6
## Points along the way in that the snap tests for that ([method _can_reach]).
const ENTRY_SAMPLES := 4
## Node name of the sparks added to the skater.
const SPARKS_NAME := "GrindSparks"
## Grind speed (m/s) at which the sparks are at full strength.
const SPARKS_FULL_SPEED := 16.0
## Node names of the lock-on spark burst and the edge highlight added to the skater.
const BURST_NAME := "GrindBurst"
const HIGHLIGHT_NAME := "GrindHighlight"
## Seconds between refreshes of the light pad rumble while grinding.
const RUMBLE_INTERVAL := 0.1
## Metres of the highlighted edge shown either side of the point you'd lock onto.
const HIGHLIGHT_SPAN := 2.5
## A grind carries on at a track end onto a track this close (m) to a point this far (m)
## past the end (see [member max_join_turn_deg]).
const JOIN_REACH := 0.3
const JOIN_PROBE := 0.3
## How far ahead (s at the grind speed, past the rider's radius) a low obstacle is hopped.
const HOP_LOOKAHEAD := 0.2
## Height steps (m) tried for a hop, and the extra height (m) the hop clears.
const HOP_STEP := 0.1
const HOP_MARGIN := 0.3
## The floor-clearance ray starts this far (m) under the contact.
const CLEARANCE_START := 0.02
## Standing on a rail tube slower than this (m/s), the grind runs the way the rider faces.
const UNDERFOOT_FACE_SPEED := 2.5
## A tube contact counts as standing on the rail only when its normal is within this many
## degrees of straight up: a board on the ground brushing a low rail's side (normal mostly
## sideways, still a "floor" under floor_max_angle 80) must not grab it.
const UNDERFOOT_MAX_DEG := 50.0

## Sizes of shapes already measured for [method _is_floor].
static var _shape_sizes: Dictionary[Shape3D, Vector3] = {}

## Furthest (m) the skater's feet may be from a rail or edge to snap onto it. Generous:
## rolling beside a rail locks on from up to this far.
@export var snap_distance: float = 2.5
## The same while in the air: dropping onto a wing or a rim locks on from further away.
@export var air_snap_distance: float = 3.5
## While the rider is falling (and not grinding) the edge it would lock onto glows from
## up to this far (m), so odd shapes show what can be ground.
@export var highlight_distance: float = 9.0
## Colour of the edge highlight.
@export var highlight_color: Color = Color(0.45, 0.95, 1.0, 0.95)
## Pad rumble on lock-on and while grinding.
@export var rumble_enabled: bool = true
## Seconds the body takes to slide from where it was onto the rail when it snaps, so a
## snap from a metre or two away reads as a hop onto the rail, not a teleport.
@export var entry_blend_time: float = 0.12
## Height (m) of the skater's origin above the rail while grinding.
@export var ride_height: float = 0.9
## Speed lost per second while grinding (m/s²).
@export var friction: float = 0.6
## Grinds never run slower than this (m/s); also the entry speed when nearly stopped.
@export var min_grind_speed: float = 4.0
## Upward speed (m/s) added when the rail ends under the skater: a small launch, about
## 0.8 m up under the skater's heavy gravity ([member Skater.gravity_scale]).
@export var end_pop_speed: float = 7.5
## Upward speed (m/s) of a jump off the rail.
@export var jump_off_speed: float = 10.4
## Sideways speed (m/s) of the throw when the balance is lost, towards the side leant to.
@export var throw_side_speed: float = 2.5
## Upward speed (m/s) of the hop off the rail when the balance is lost.
@export var throw_pop_speed: float = 4.3
## Fraction of the rail speed kept when thrown off.
@export_range(0.0, 1.0) var throw_speed_keep: float = 0.9
## Seconds after a grind ends before another can start.
@export var rearm_time: float = 0.35
## The board runs along the track this many times its grind speed (user 2026-11-28: 'make
## grinding much faster. Dont change the momentum gained from grinding just grinding
## itself'): only how fast the rider covers a rail changes; the speed it carries (the
## velocity, friction, what it leaves the rail with) stays the grind speed.
@export var grind_pace: float = 2.0
## ...and never slower than this (m/s) along the track, so a slow drop onto a long rail still
## flies along it.
@export var min_grind_pace: float = 20.0

@export_group("Rail dash")
## A dash ([ShiftPhase]) looking within this angle (degrees) of the rail, either way, bursts
## along the rail and stays on it; looking further off it leaves the rail where the view
## looks ([method rail_dash]).
@export var rail_dash_max_deg: float = 60.0
## The surge along the rail (user 2026-11-28: 'dash on rails need to do more'): the board
## runs along it at least this fast (m/s)...
@export var rail_dash_pace: float = 75.0
## ...for at least this long (s): about 37 m of rail in a blink.
@export var rail_dash_seconds: float = 0.5
## Speed (m/s) a rail dash adds on top of the dash's own exit speed (or the grind speed when
## that is more), so dashes along a rail stack up momentum...
@export var rail_dash_boost: float = 10.0
## ...up to this grind speed (m/s); never cuts a faster grind.
@export var rail_dash_max_speed: float = 45.0
## A rail dash re-centres the balance bar (it steadies the rider).
@export var rail_dash_steadies: bool = true
## Extra upward speed (m/s) when the surge carries the board off the rail's end: a launch.
@export var rail_dash_end_pop: float = 8.0

@export_group("Landing slide")
## Land clean at this rolling speed (m/s) or more to slide.
@export var slide_min_speed: float = 22.0
## The slide ends below this speed (m/s).
@export var slide_end_speed: float = 10.0
## Speed (m/s) added when a landing slide starts.
@export var slide_boost: float = 6.0
## Speed lost per second while sliding (m/s^2).
@export var slide_friction: float = 1.5
## Seconds off the surface before a slide ends (bumps don't end it).
@export var slide_air_grace: float = 0.1

## At a track end the grind carries on onto a rail or edge that continues from it, turning
## by at most this many degrees (a bend in a ledge, a curve made of straight pieces).
@export var max_join_turn_deg: float = 75.0
## Something across the track this low (m above the rider's grind spot) is hopped: the grind
## ends just before it with a pop high enough to clear it, instead of running into it.
@export var max_hop_height: float = 1.0
## A rail ([GrindRail], not an edge of the art) holds the rider (user 2026-11-28: 'make it
## so im stuck to a rail untill i leave or fall'): something across it (a deck over it, a
## low wall) never ends the grind or hops the rider off it; the board rides on through. The
## grind on a rail ends only at its end (with no rail carrying on), on a jump, a dash off it
## or the balance minigame missed (thrown off, user 2026-11-29: 'it wont fall off ever even
## if i miss the minigame').
@export var rails_hold: bool = true
## The trick keys pick grind tricks while grinding a rail or an edge ([GrindTricks]).
@export var grind_tricks_enabled: bool = true

@export_group("Auto grind")
## A grind (or a landing slide) starts only this far (m) below the highest point the feet
## reached since the rider last stood on the ground or a grind.
@export var min_grind_drop: float = 2.5
## A track whose floor (straight down from the contact, the track's own body left out) is
## less than this far (m) below it counts as floor-level, as does any edge of a floor itself
## (a body at least [member floor_extent] m across both ways)...
@export var low_track_clearance: float = 0.6
## ...and a grind on a floor-level track also needs this speed (m/s): twice the 12 m/s push
## top speed, so a dash on top of real speed, a ramp, a rope or the rocket (user: 'you have
## to be going very fast and from high to floor grind').
@export var low_track_min_speed: float = 24.0
## A body this wide (m) on both X and Z is a floor: its own edges are floor-level.
@export var floor_extent: float = 40.0
## A grind starting this soon (s) after a dash...
@export var dash_grind_window: float = 1.0
## ...enters at no more than the speed before the dash plus this (m/s).
@export var dash_grind_margin: float = 3.0
## Most degrees between the way the skater travels and the track for a grind to start, so
## crossing an edge (riding off a platform) never grabs it.
@export var auto_align_deg: float = 60.0
## Catching is predictable (user 2026-11-29: "Auto grind feels too random"; a drop survey of
## levels 2 and 3 found 11 of 13 catches pulled the board 1.8-3.1 m sideways onto a crease
## 40-58 degrees off its way, half of them 2-4 m creases of a model). A track running within
## [member catch_parallel_deg] of the way the rider travels catches from up to
## [member air_snap_distance] away (riding alongside a ledge and dropping onto it); any other
## only when the feet come down within [member catch_side_reach] m of it, measured flat (the
## board really lands on it)...
@export var catch_parallel_deg: float = 20.0
@export var catch_side_reach: float = 1.2
## ...and an edge of the level art shorter than this (m) never catches by itself (a model's
## small creases); a [GrindRail] of any length does.
@export var catch_min_edge_length: float = 4.0

@export_group("Wall ride")
## Rolling or flying into a tall wall fast rides along it instead of crashing into it
## (user 2026-11-28: 'wall grind'). Off: walls are only glanced off, as before.
@export var wall_rides: bool = true
## Whether a wall ride may start (or go on) while a grapple hook is stuck. Off (user
## 2026-11-28: "make it so you cant wall wide while grappling"): a stuck hook keeps the board
## off walls, and a hook that sticks mid ride ends it cleanly so the combo carries on.
@export var wall_ride_while_hooked: bool = false
## Slowest the rider may hit a wall (m/s, flat) and still ride it. Above push top speed (16):
## a wall ride takes a dash, a boost or a drop, never pushing alone (user 2026-11-29 chose to
## keep that when push top speed went from 12 to 16).
@export var wall_min_speed: float = 18.0
## The hit must push into the wall at least this steeply (degrees off running alongside it).
@export var wall_min_angle_deg: float = 12.0
## Steepest a face may lean off upright (degrees) and still count as a wall.
@export var wall_max_tilt_deg: float = 20.0
## A wall must rise at least this far (m) above the feet: a low box's side is not ridden.
@export var wall_min_height: float = 4.0
## Fastest a wall ride runs (m/s); a dash's burst never carries onto the wall.
@export var wall_max_speed: float = 30.0
## Speed lost each second along the wall (m/s/s).
@export var wall_friction: float = 1.2
## Under this speed (m/s) the rider drops off the wall.
@export var wall_end_speed: float = 6.0
## Gravity on the wall, times the world's: the rider sinks slowly as it runs along it.
@export var wall_gravity_scale: float = 0.3
## Fastest the rider sinks down the wall (m/s).
@export var wall_max_sink: float = 6.0
## Up speed (m/s) a ride started from the ground hops onto the wall with (the board has to
## get off the floor to ride it); from the air it never rises.
@export var wall_ground_pop: float = 2.5
## A fall the rider hits the wall with is caught down to this much of it (the rest of the
## fall turns into the ride).
@export_range(0.0, 1.0) var wall_catch: float = 0.35
## Hitting a wall in the air lower than this (m, floor to the bottom of the body) hops on
## like off the floor, less the higher it is (a small ollie into a wall still rides it).
@export var wall_low_height: float = 1.2
## How far (degrees) the rider's up leans over toward the wall while riding it.
@export var wall_lean_deg: float = 55.0
## Jumping off a wall: speed (m/s) straight away from it, and up.
@export var wall_kick_speed: float = 6.0
@export var wall_kick_up: float = 7.0

@export_group("Balance")
## Starting wobble rate of the balance bar (see [GrindBalance]).
@export var wobble_base_rate: float = 0.5
## Wobble rate growth per second of grinding.
@export var wobble_growth: float = 0.3
## Wobble rate cap.
@export var max_wobble_rate: float = 2.0

@export_group("Sparks")
## Spray sparks from the contact point while grinding.
@export var sparks_enabled: bool = true
## Sparks per second at full speed.
@export var sparks_amount: int = 72
## Hot end and cool end of a spark's life.
@export var sparks_hot: Color = Color(1.0, 0.95, 0.7)
@export var sparks_cool: Color = Color(1.0, 0.35, 0.05)

@export_group("Edges")
## Sharp edges of the level art can be ground, not only GrindRails.
@export var grind_edges: bool = true

## Optional seeded generator for the balance gusts (tests); null = random.
var balance_rng: RandomNumberGenerator = null
## True while riding a rail or an edge.
var grinding: bool = false
## True during a landing slide (see the class notes); never at the same time as grinding.
var sliding: bool = false
## True while riding along a wall (see [member wall_rides]); [member track] is null.
var wall_riding: bool = false
## The wall being ridden: its flat outward normal (zero when not wall riding).
var wall_normal: Vector3 = Vector3.ZERO
## What is being ground (a rail or an edge), or null.
var track: GrindTrack = null
## The rail being ground, or null (also null on an edge of the art).
var rail: GrindRail = null
## True while grinding an edge of the level art rather than a GrindRail.
var on_edge: bool:
	get:
		return grinding and rail == null
## Whether the most recent grind ended cleanly (a lost balance still ends clean).
var last_end_clean: bool = true
## Whether the most recent grind ended with the rider thrown off (the balance lost).
var last_end_thrown: bool = false
## Why the most recent grind ended: &"jump", &"end" (the track ran out), &"hop" (hopped
## over something across it), &"blocked" (the way on was blocked), &"buried" (an edge ran
## into the ground), &"thrown" (the balance lost), &"dash" (a dash off it) or &"stopped".
var last_end_reason: StringName = &""
## The grind trick held now ([GrindTricks] id), or &"" for a plain 50-50.
var grind_trick: StringName = &""
## Balance bar position -1..1 for the HUD (0 when not grinding, sliding or wall riding).
## Wall rides count too: their bar throws the rider just like a rail's (user 2026-11-29:
## "mini game doesnt work on walls", the needle stood still while the bar drifted).
var balance: float:
	get:
		return _balance.balance if riding_meter() and _balance != null else 0.0

var _balance: GrindBalance = null
var _offset: float = 0.0
var _direction: float = 1.0
var _speed: float = 0.0
var _rearm_left: float = 0.0
## Seconds left of a dash's burst along the track, and its pace (m/s) meanwhile.
var _dash_left: float = 0.0
var _dash_pace: float = 0.0
## Where the body was relative to its rail spot when it snapped; fades out over
## [member entry_blend_time].
var _entry_offset: Vector3 = Vector3.ZERO
var _entry_left: float = 0.0
var _jump_was_held: bool = false
var _throw_pending: bool = false
## Seconds the trick key has been held on the rail, waiting to tell a tap from a hold (-1:
## not waiting).
var _trick_held_for: float = -1.0
var _trick_way: Vector2i = Vector2i.ZERO
var _needs_regrip: bool = false
## The body last ticked, so a mid-grind disable can let it go.
var _host: CharacterBody3D = null
var _watching: bool = false
var _watching_landing: bool = false
## The skater's spark spray (built on first use), or null.
var sparks: CPUParticles3D = null
## The lock-on spark burst and the edge highlight (built on first use), or null.
var burst: CPUParticles3D = null
var highlight: MeshInstance3D = null
## Whether the edge highlight is showing now (for the HUD and tests).
var highlight_showing: bool = false
var _rumble_left: float = 0.0
var _fit_shape: CapsuleShape3D = null
var _fit_query: PhysicsShapeQueryParameters3D = null
var _own_shape: CapsuleShape3D = null
var _own_query: PhysicsShapeQueryParameters3D = null
var _slide_speed: float = 0.0
var _slide_air: float = 0.0
## The way the landing slide runs (flat, unit).
var _slide_direction: Vector3 = Vector3.FORWARD
## Physics frame of the last clean landing heard from the skater (-1: none).
var _landed_frame: int = -1
## Highest the feet have been (world y) since the rider last stood on the ground or a grind.
var _peak_y: float = -INF
## How far (m) the last clean landing came down from that peak.
var _landing_drop: float = 0.0
var _wall_direction: Vector3 = Vector3.ZERO
var _wall_speed: float = 0.0
var _wall_vy: float = 0.0
var _wall_time: float = 0.0
## A / D held when the ride started (picking the side) only balance once let go.
var _wall_steer_wait: bool = false
var _wall_last_position: Vector3 = Vector3.ZERO
## How far (m, from the body's middle) the wall is looked for: at the start as far as it
## was seen ahead (a dash spots it metres away), back to touching once the board is on it.
var _wall_reach: float = 0.0
var _prev_flat: Vector3 = Vector3.ZERO


func physics_tick(skater: CharacterBody3D, delta: float) -> void:
	_host = skater
	_listen_for_landing(skater)
	var host := skater as Skater
	if host != null and host.zone_active:
		# No grinds in the style zone: a rail would hold the rider down through it and swallow
		# the slam's throw (user 2026-11-29: "if i land as i max the combo i just dont get
		# boost").
		if is_active():
			stop_grind(skater)
		_rearm_left = maxf(_rearm_left - delta, 0.0)
		return
	_build_edges(skater)
	_rearm_left = maxf(_rearm_left - delta, 0.0)
	if _needs_regrip and skater.is_on_floor() and not _just_landed():
		_needs_regrip = false
	if wall_riding and _hook_blocks_wall(skater):
		_end_wall(skater, Vector3.ZERO)
	if wall_riding:
		_tick_wall(skater, delta)
		_peak_y = _feet(skater).y
		_prev_flat = Vector3(skater.velocity.x, 0.0, skater.velocity.z)
		return
	if not grinding and _rearm_left <= 0.0 and input_enabled and _try_wall_start(skater):
		_peak_y = _feet(skater).y
		return
	_prev_flat = Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	if sliding:
		_tick_slide(skater, delta)
	elif not grinding and _just_landed() and input_enabled and not _needs_regrip \
			and _landing_drop >= min_grind_drop \
			and Vector2(skater.velocity.x, skater.velocity.z).length() \
				>= maxf(slide_min_speed, low_track_min_speed):
		_start_slide(skater)
	var feet_y := _feet(skater).y
	if skater.is_on_floor() or grinding or sliding or is_inf(_peak_y):
		_peak_y = feet_y
	else:
		_peak_y = maxf(_peak_y, feet_y)
	if not grinding:
		if _rearm_left <= 0.0 and input_enabled and not _needs_regrip:
			_try_auto_start(skater)
		if not grinding and _rearm_left <= 0.0 and input_enabled:
			_try_rail_underfoot(skater)
		if not grinding:
			_update_highlight(skater)
		return
	_tick_grind(skater, delta)


func is_controlling_movement() -> bool:
	return grinding or sliding or wall_riding


func places_body_directly() -> bool:
	return grinding


func is_active() -> bool:
	return grinding or sliding or wall_riding


## True while the board rides something with the grind meter: a rail or edge, a landing
## slide or a wall.
func riding_meter() -> bool:
	return grinding or sliding or wall_riding


## The way the rider's up leans while wall riding: [member wall_lean_deg] over toward the
## wall (the board laid against it). [code]Vector3.UP[/code] when not wall riding.
func wall_rig_up() -> Vector3:
	if not wall_riding or wall_normal.is_zero_approx():
		return Vector3.UP
	var lean := deg_to_rad(wall_lean_deg)
	# The wheels on the wall: the rider's up points out of it.
	return (Vector3.UP * cos(lean) + wall_normal * sin(lean)).normalized()


## Ends the current grind (e.g. the Skater got hit or a cutscene started).
func stop_grind(skater: CharacterBody3D) -> void:
	if wall_riding:
		_end_wall(skater, Vector3.ZERO)
	if sliding:
		_end_slide()
	if grinding:
		_end(skater, true, Vector3.ZERO)


func _on_disabled() -> void:
	if _host != null:
		stop_grind(_host)


## True while the rider is in the air and coming down (a grind can start).
func _falling(skater: CharacterBody3D) -> bool:
	return not skater.is_on_floor() and skater.velocity.y <= 0.0


## Locks on when falling onto a track in [member air_snap_distance], at least
## [member min_grind_drop] below the peak, that runs along the way the skater travels.
func _try_auto_start(skater: CharacterBody3D) -> void:
	# Flying under rocket power is the rider steering: never take it over.
	var rider := skater as Skater
	if rider != null and rider.rocket_boost != null and rider.rocket_boost.is_active():
		return
	if not _falling(skater):
		return
	var found := _candidate(skater, air_snap_distance)
	if found.is_empty():
		return
	var target := found["track"] as GrindTrack
	var offset := float(found["offset"])
	if _peak_y - target.position_at(offset).y < min_grind_drop:
		return
	if not _catchable(skater, target, offset, true):
		return
	var flat := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	if flat.length() < low_track_min_speed and _floor_level(skater, target, offset):
		return
	_start(skater, target, found["rail"] as GrindRail)


## True when falling onto [param target] at [param offset] catches it: long enough (an edge
## at least [member catch_min_edge_length]), within [member auto_align_deg] of the way the
## rider travels (a straight drop, hardly moving sideways, takes any way, but only from
## right over it) and, with
## [param check_reach], the feet over it: within [member catch_side_reach] m flat, or
## anywhere in the snap reach for a track within [member catch_parallel_deg] of the travel.
## The edge glow ([member highlight]) shows only tracks that pass the same rules.
func _catchable(skater: CharacterBody3D, target: GrindTrack, offset: float,
		check_reach: bool) -> bool:
	if target is EdgeTrack and not target.is_loop() and target.length() < catch_min_edge_length:
		return false
	var tangent := target.tangent_at(offset)
	tangent.y = 0.0
	if tangent.is_zero_approx():
		return false
	var flat := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	var parallel := false
	if flat.length() > 0.5:
		var along := absf(tangent.normalized().dot(flat.normalized()))
		if along < cos(deg_to_rad(auto_align_deg)):
			return false
		parallel = along >= cos(deg_to_rad(catch_parallel_deg))
	if not check_reach or parallel:
		return true
	var point := target.position_at(offset)
	var feet := _feet(skater)
	return Vector2(point.x - feet.x, point.z - feet.z).length() <= catch_side_reach


## True when [param target] at [param offset] sits on or just over the floor (see
## [member low_track_clearance]).
func _floor_level(skater: CharacterBody3D, target: GrindTrack, offset: float) -> bool:
	var body: CollisionObject3D = null
	if target is EdgeTrack:
		var owner := (target as EdgeTrack).owner_node
		if owner != null and is_instance_valid(owner):
			body = owner.get_parent() as CollisionObject3D
			if _is_floor(owner):
				return true
	var point := target.position_at(offset)
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.DOWN * CLEARANCE_START,
			point + Vector3.DOWN * (low_track_clearance + CLEARANCE_START), GrindEdges.MASK)
	var exclude: Array[RID] = [skater.get_rid()]
	if body != null:
		exclude.append(body.get_rid())
	if target.body_rid().is_valid():
		exclude.append(target.body_rid())
	query.exclude = exclude
	query.hit_from_inside = true
	return not skater.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## True when [param holder]'s shape spans [member floor_extent] or more on X and Z.
func _is_floor(holder: Node3D) -> bool:
	var shape_node := holder as CollisionShape3D
	if shape_node == null or shape_node.shape == null:
		return false
	# An imported model is never a floor by size: level 3's war hog planes (51 x 47 m) are
	# foreign objects to grind at any speed (user: "make it easier to grind on foregin objects
	# like the war hog plains"; 2026-11-29 "have it be what it was orignalt"). A model edge on
	# the ground is still floor-level by the clearance ray in _floor_level.
	if str(shape_node.get_parent().get_meta(&"chickbry_kind", "")) == "model":
		return false
	var shape := shape_node.shape
	if not _shape_sizes.has(shape):
		_shape_sizes[shape] = shape.get_debug_mesh().get_aabb().size
	var size: Vector3 = _shape_sizes[shape] * shape_node.global_basis.get_scale().abs()
	return size.x >= floor_extent and size.z >= floor_extent


## The best track within [param reach] of the feet that the rider can really snap onto
## ([code]{"track", "rail", "offset"}[/code]), or empty.
## True when a grind could start for [param skater] from where it is now (a rail or edge in
## [member snap_distance]): the Skater's grind save waits on a messy landing then.
func can_catch(skater: CharacterBody3D) -> bool:
	return enabled and not _candidate(skater, snap_distance).is_empty()


func _candidate(skater: CharacterBody3D, reach: float) -> Dictionary:
	var feet := _feet(skater)
	var best: GrindTrack = null
	var best_rail: GrindRail = null
	var best_distance := reach
	for node in skater.get_tree().get_nodes_in_group(GrindRail.GROUP):
		var candidate := node as GrindRail
		if candidate == null or candidate.length() <= 0.0:
			continue
		var offset := candidate.closest_offset(feet)
		if not candidate.is_loop() and (offset <= END_MARGIN
				or offset >= candidate.length() - END_MARGIN):
			continue   # a ring has no ends
		var distance := candidate.distance_to(feet)
		if distance <= best_distance:
			best_rail = candidate
			best_distance = distance
	if best_rail != null:
		best = RailTrack.new(best_rail)
	if grind_edges:
		var edge := GrindEdges.nearest(skater, feet, best_distance, END_MARGIN)
		if not edge.is_empty() and float(edge["distance"]) < best_distance:
			var edge_track := edge["track"] as EdgeTrack
			if not _buried(skater, edge_track, float(edge["offset"])):
				best = edge_track
				best_rail = null
	if best == null:
		return {}
	var offset := best.closest_offset(feet)
	if not _can_reach(skater, best, offset):
		return {}
	return {"track": best, "rail": best_rail, "offset": offset}


## Starts a grind on [param target_rail] where the skater is nearest it, running along
## [param way] at [param speed] (a grapple hook on the rail pulled the skater in, see
## [GrappleAbility]). Returns false (nothing changes) when the rider can't fit on the rail
## there, or the ability is off.
func catch_rail(skater: CharacterBody3D, target_rail: GrindRail, way: Vector3,
		speed: float) -> bool:
	if not enabled or not input_enabled or target_rail == null or target_rail.length() <= 0.0:
		return false
	var target := RailTrack.new(target_rail)
	var offset := target.closest_offset(_feet(skater))
	if not target.is_loop():
		offset = clampf(offset, END_MARGIN * 2.0, target.length() - END_MARGIN * 2.0)
	if not _clear_at(skater, target.position_at(offset) + Vector3.UP * ride_height,
			target.body_rid()):
		return false
	if wall_riding:
		_end_wall(skater, Vector3.ZERO)
	if grinding:
		_end(skater, true, Vector3.ZERO)
	_needs_regrip = false
	_rearm_left = 0.0
	var tangent := target.tangent_at(offset)
	skater.velocity = (tangent if way.dot(tangent) >= 0.0 else -tangent) \
			* maxf(speed, min_grind_speed)
	_start_at(skater, target, target_rail, offset)
	return true


## A board standing on a solid rail's tube ([GrindRail.solid]) grinds it: never rolls along
## the top of a rail.
func _try_rail_underfoot(skater: CharacterBody3D) -> void:
	if not skater.is_on_floor():
		return
	for i in range(skater.get_slide_collision_count()):
		var contact := skater.get_slide_collision(i)
		var hit_rail := GrindRail.of_collider(contact.get_collider())
		if hit_rail == null:
			continue
		if contact.get_normal().y < cos(deg_to_rad(UNDERFOOT_MAX_DEG)):
			continue   # touching its side, not standing on it
		var flat := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
		# Barely moving (a slow drop sliding back down a steep tube): the way it faces.
		if flat.length() < UNDERFOOT_FACE_SPEED and skater is Skater:
			flat = (skater as Skater).heading
		catch_rail(skater, hit_rail, flat,
				Vector2(skater.velocity.x, skater.velocity.z).length())
		return


func _start(skater: CharacterBody3D, target: GrindTrack, target_rail: GrindRail) -> void:
	_start_at(skater, target, target_rail, target.closest_offset(_feet(skater)))


func _start_at(skater: CharacterBody3D, target: GrindTrack, target_rail: GrindRail,
		at: float) -> void:
	if sliding:
		_end_slide()
	track = target
	rail = target_rail
	grinding = true
	_offset = at
	# The way the rider travels over the ground picks the way along: the fall onto a steep
	# rail must not tip it backwards; a straight drop (hardly moving sideways) runs the way
	# the rider faces. A rail that runs (nearly) straight up goes by the whole velocity.
	var tangent := track.tangent_at(_offset)
	var flat_tangent := Vector3(tangent.x, 0.0, tangent.z)
	var way := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	if way.length() < 1.0 and skater is Skater:
		way = (skater as Skater).heading
	var along := way.dot(flat_tangent) if flat_tangent.length() > 0.2 \
			else skater.velocity.dot(tangent)
	_direction = -1.0 if along < 0.0 else 1.0
	_dash_left = 0.0
	# Arcade: the whole rolling speed carries onto the track, whatever the entry angle.
	var rolling := Vector2(skater.velocity.x, skater.velocity.z).length()
	_speed = maxf(rolling, min_grind_speed)
	# Off a dash: the speed from before it (plus a little), never the 53 m/s burst.
	var rider := skater as Skater
	var dash := rider.shift_phase if rider != null else null
	if dash != null and dash.seconds_since_dash <= dash_grind_window:
		_speed = minf(_speed, maxf(dash.speed_before_dash + dash_grind_margin, min_grind_speed))
		dash.cancel_burst()
	_balance = GrindBalance.new(balance_rng)
	grind_trick = GrindTricks.NONE
	_trick_held_for = -1.0
	_balance.base_wobble_rate = wobble_base_rate
	_balance.wobble_growth = wobble_growth
	_balance.max_wobble_rate = max_wobble_rate
	_throw_pending = false
	_balance.bailed.connect(_on_balance_bailed)
	_jump_was_held = Input.is_action_pressed(JUMP_ACTION)
	_entry_offset = skater.global_position - _rail_spot()
	_entry_left = entry_blend_time
	_place(skater)
	_update_sparks(skater)
	_update_highlight(skater)
	_lock_on_burst(skater)
	_rumble(0.5, 0.35, 0.12)
	_rumble_left = RUMBLE_INTERVAL
	grind_started.emit(rail)
	activated.emit()


func _tick_grind(skater: CharacterBody3D, delta: float) -> void:
	var jump_held := input_enabled and Input.is_action_pressed(JUMP_ACTION)
	var jump_pressed := jump_held and not _jump_was_held
	_jump_was_held = jump_held
	if jump_pressed:
		_end(skater, true, Vector3.UP * jump_off_speed, false, &"jump")
		return
	_read_grind_trick(skater, delta)
	var steer := Input.get_axis(LEFT_ACTION, RIGHT_ACTION) if input_enabled else 0.0
	# A grind trick's stance wobbles faster (gusts, lean and the counter all run quicker).
	_balance.tick(delta * GrindTricks.wobble(grind_trick), steer)
	if _throw_pending:
		_throw_off(skater)
		return
	_speed = maxf(_speed - friction * delta, min_grind_speed)
	var was_at := _offset
	_offset += _direction * pace() * delta
	_entry_left = maxf(_entry_left - delta, 0.0)
	if track.is_loop():
		_offset = fposmod(_offset, track.length())
	elif _offset <= 0.0 or _offset >= track.length():
		_offset = clampf(_offset, 0.0, track.length())
		if not _carry_on(skater):
			_place(skater)
			var pop := end_pop_speed + (rail_dash_end_pop if _dash_left > 0.0 else 0.0)
			_end(skater, true, Vector3.UP * pop, false, &"end")
			return
	_dash_left = maxf(_dash_left - delta, 0.0)
	if rail != null and rails_hold:
		_ride_on(skater, delta)
		return
	var hop := _hop_needed(skater)
	if hop > 0.0:
		_place(skater)
		_end(skater, true, Vector3.UP * hop, false, &"hop")
		# On a ledge top the ground code would flatten the hop on the same frame.
		if skater is Skater:
			(skater as Skater).bounce(hop)
		return
	if rail == null and _buried(skater, track, _offset):
		_place(skater)
		_end(skater, true, Vector3.UP * end_pop_speed, false, &"buried")
		return
	if not _clear_at(skater, _rail_spot(), track.body_rid()):
		# Something across the way on (an overhang, a wall): stop short of it, not in it.
		_offset = was_at
		_place(skater)
		_end(skater, true, Vector3.ZERO, false, &"blocked")
		return
	_ride_on(skater, delta)


## The board stays on the track this frame: placed, sparks and the grind rumble.
func _ride_on(skater: CharacterBody3D, delta: float) -> void:
	_place(skater)
	_update_sparks(skater)
	_rumble_left -= delta
	if _rumble_left <= 0.0:
		_rumble_left = RUMBLE_INTERVAL
		_rumble(0.12 + 0.1 * absf(balance), 0.0, RUMBLE_INTERVAL + 0.05)


## The trick keys while grinding pick a [GrindTricks] stance, with W / S: Q tapped (let go
## within the skater's board hold time) a grind, Q held that long or C a slide, as in the air
## (a pad has no C). The same one again goes back to a plain grind.
func _read_grind_trick(skater: CharacterBody3D, delta: float) -> void:
	if not grind_tricks_enabled or not input_enabled:
		_trick_held_for = -1.0
		return
	var board := Input.is_action_just_pressed(BOARD_TRICK_ACTION)
	if not board:
		if Input.is_action_just_pressed(TRICK_ACTION):
			_trick_held_for = 0.0
			_trick_way = _held_way()
			return
		if _trick_held_for < 0.0:
			return
		_trick_held_for += delta
		var hold := float(skater.get("board_hold_time")) if "board_hold_time" in skater \
				else BOARD_HOLD_TIME
		var held := Input.is_action_pressed(TRICK_ACTION)
		if held and _trick_held_for < hold:
			return
		board = held
	else:
		_trick_way = Vector2i.ZERO
	_trick_held_for = -1.0
	# W / S held at the press or now (a quick chord lets go of both together).
	var way := _held_way()
	var picked := GrindTricks.pick(board, way.x > 0 or _trick_way.x > 0,
			way.y > 0 or _trick_way.y > 0)
	_set_grind_trick(skater, GrindTricks.NONE if picked == grind_trick else picked)


## W and S held now: (1 if W, 1 if S).
func _held_way() -> Vector2i:
	return Vector2i(1 if Input.is_action_pressed(FORWARD_ACTION) else 0,
			1 if Input.is_action_pressed(BACK_ACTION) else 0)


func _set_grind_trick(skater: CharacterBody3D, id: StringName) -> void:
	if id == grind_trick:
		return
	grind_trick = id
	if id != GrindTricks.NONE:
		_lock_on_burst(skater)
		_rumble(0.35, 0.25, 0.1)
	grind_trick_changed.emit(id)


## How fast (m/s) the board runs along the track now: [member grind_pace] times the grind
## speed, at least [member min_grind_pace], and a dash's burst while it lasts.
func pace() -> float:
	var running := maxf(_speed * grind_pace, min_grind_pace)
	if _dash_left > 0.0:
		running = maxf(running, _dash_pace)
	return running


## A dash fired while grinding, aimed along [param aim] (unit): looking within
## [member rail_dash_max_deg] of the rail, either way, the board surges along it at
## [param burst_speed] (m/s, at least [member rail_dash_pace] and its pace) for
## [param seconds] (at least [member rail_dash_seconds]), the grind speed becomes
## [param exit_speed] (or the grind speed if more) plus [member rail_dash_boost], at most
## [member rail_dash_max_speed], the balance re-centres ([member rail_dash_steadies]) and
## [signal rail_dashed] fires, still grinding; a surge that runs off the rail's end launches
## with [member rail_dash_end_pop] more pop. A dash back along the rail turns the grind round.
## Returns true then. Looking further off the rail, the grind ends cleanly (the dash takes the
## rider off where it looks) and it returns false. Not grinding: false.
func rail_dash(skater: CharacterBody3D, aim: Vector3, burst_speed: float, seconds: float,
		exit_speed: float) -> bool:
	if not grinding or track == null:
		return false
	# Against the way the rail runs here and where it is heading over the burst (on a bend
	# the view trails the rail), whichever the view is nearer.
	burst_speed = maxf(burst_speed, rail_dash_pace)
	seconds = maxf(seconds, rail_dash_seconds)
	var way := _travel_direction()
	var along := aim.normalized().dot(way)
	var reach := _offset + _direction * burst_speed * seconds
	if track.is_loop():
		reach = fposmod(reach, track.length())
	var chord := track.position_at(clampf(reach, 0.0, track.length())) \
			- track.position_at(_offset)
	if chord.length() > 0.5:
		var along_ahead := aim.normalized().dot(chord.normalized())
		if absf(along_ahead) > absf(along):
			along = along_ahead
	if absf(along) < cos(deg_to_rad(rail_dash_max_deg)):
		_end(skater, true, Vector3.ZERO, false, &"dash")
		return false
	if along < 0.0:
		_direction = -_direction
	_dash_left = seconds
	_dash_pace = maxf(burst_speed, pace())
	_speed = maxf(minf(maxf(_speed, exit_speed) + rail_dash_boost, rail_dash_max_speed), _speed)
	if rail_dash_steadies and _balance != null:
		_balance.balance = 0.0
	rail_dashed.emit()
	_lock_on_burst(skater)
	_rumble(0.6, 0.4, seconds + 0.05)
	_place(skater)
	return true


## The balance is lost: off the side the rider leant to, with a hop, most speed kept.
func _throw_off(skater: CharacterBody3D) -> void:
	var side := _travel_direction().cross(Vector3.UP).normalized()
	var lean := signf(_balance.balance)
	var throw := side * lean * throw_side_speed + Vector3.UP * throw_pop_speed
	_speed *= throw_speed_keep
	_needs_regrip = true
	thrown_off.emit()
	_end(skater, true, throw, true, &"thrown")


func _end(skater: CharacterBody3D, clean: bool, extra_velocity: Vector3,
		thrown: bool = false, reason: StringName = &"stopped") -> void:
	last_end_reason = reason
	grind_trick = GrindTricks.NONE
	skater.velocity = _travel_direction() * _speed + extra_velocity
	if _balance != null and _balance.bailed.is_connected(_on_balance_bailed):
		_balance.bailed.disconnect(_on_balance_bailed)
	grinding = false
	rail = null
	track = null
	_balance = null
	_dash_left = 0.0
	last_end_clean = clean
	last_end_thrown = thrown
	_rearm_left = rearm_time
	if sparks != null:
		sparks.emitting = false
	_rumble(0.0, 0.0, 0.0)
	grind_ended.emit(clean)
	deactivated.emit()


func _place(skater: CharacterBody3D) -> void:
	var blend := _entry_left / entry_blend_time if entry_blend_time > 0.0 else 0.0
	var at := _rail_spot() + _entry_offset * blend
	# Drawn in through the edge's own art (rising past the face under it): straight on.
	if blend > 0.0 and rail == null and track != null and _fit_shape != null:
		var holder := _body_holder(skater)
		var capsule := holder.shape as CapsuleShape3D if holder != null else null
		if capsule != null and _inside_own_art(skater, at, track.body_rid(),
				holder.position.y + capsule.height * 0.5):
			_entry_left = 0.0
			at = _rail_spot()
	skater.global_position = at
	skater.velocity = _travel_direction() * _speed


## Where the body rides at the current offset: [member ride_height] above the track.
## At a track end: moves the grind onto another rail or edge that carries on from it (within
## [constant JOIN_REACH] of a point [constant JOIN_PROBE] past the end, turning at most
## [member max_join_turn_deg]) and returns true, or returns false (the grind ends).
func _carry_on(skater: CharacterBody3D) -> bool:
	if max_join_turn_deg <= 0.0:
		return false
	var way := _travel_direction()
	var probe := track.position_at(_offset) + way * JOIN_PROBE
	var best: GrindTrack = null
	var best_rail: GrindRail = null
	var best_distance := JOIN_REACH
	for node in skater.get_tree().get_nodes_in_group(GrindRail.GROUP):
		var candidate := node as GrindRail
		if candidate == null or candidate == rail or candidate.length() <= 0.0:
			continue
		var distance := candidate.distance_to(probe)
		if distance <= best_distance:
			best_distance = distance
			best_rail = candidate
			best = RailTrack.new(candidate)
	if grind_edges:
		var edge := GrindEdges.nearest(skater, probe, best_distance, END_MARGIN)
		if not edge.is_empty() and edge["track"] != track \
				and float(edge["distance"]) < best_distance:
			best = edge["track"] as GrindTrack
			best_rail = null
	if best == null:
		return false
	var offset := best.closest_offset(probe)
	var tangent := best.tangent_at(offset)
	var sign_on := -1.0 if tangent.dot(way) < 0.0 else 1.0
	if (tangent * sign_on).angle_to(way) > deg_to_rad(max_join_turn_deg):
		return false
	if not best.is_loop():
		var room := best.length() - offset if sign_on > 0.0 else offset
		if room <= END_MARGIN:
			return false
	if best_rail == null and _buried(skater, best, offset):
		return false
	# A rail holds the rider onto the next rail too, whatever stands over the join.
	if not (best_rail != null and rails_hold) and not _clear_at(skater,
			best.position_at(offset) + Vector3.UP * ride_height, best.body_rid()):
		return false
	track = best
	rail = best_rail
	_offset = offset
	_direction = sign_on
	return true


## Upward speed (m/s) that hops the rider over something low across the track just ahead
## (it fits at most [member max_hop_height] m higher there), or 0 when the way is clear or
## the thing is too tall to hop.
func _hop_needed(skater: CharacterBody3D) -> float:
	if max_hop_height <= 0.0:
		return 0.0
	var holder := _body_holder(skater)
	var capsule := holder.shape as CapsuleShape3D if holder != null else null
	var radius := capsule.radius if capsule != null else 0.3
	var ahead := _offset + _direction * (radius + pace() * HOP_LOOKAHEAD)
	if track.is_loop():
		ahead = fposmod(ahead, track.length())
	elif ahead <= 0.0 or ahead >= track.length():
		return 0.0
	var spot := track.position_at(ahead) + Vector3.UP * ride_height
	if _clear_at(skater, spot, track.body_rid()):
		return 0.0
	var gravity := 9.8
	if skater is Skater:
		gravity = (skater as Skater).body_gravity().length()
	var lift := HOP_STEP
	while lift <= max_hop_height + 0.001:
		if _clear_at(skater, spot + Vector3.UP * lift, track.body_rid()):
			# The fit test already stands the shape CLEARANCE_LIFT up: the body must too.
			var rise := lift + CLEARANCE_LIFT + HOP_MARGIN
			return maxf(sqrt(2.0 * gravity * rise), end_pop_speed)
		lift += HOP_STEP
	return 0.0


func _rail_spot() -> Vector3:
	return track.position_at(_offset) + Vector3.UP * ride_height


func _travel_direction() -> Vector3:
	return track.tangent_at(_offset) * _direction


## Builds the level's edges once, the frame after its shapes enter the skater's world.
func _build_edges(skater: CharacterBody3D) -> void:
	if not grind_edges:
		return
	if not _watching:
		_watching = true
		GrindEdges.watch(skater.get_tree(), skater.get_tree().root, skater.get_world_3d())
	if GrindEdges.has_pending():
		GrindEdges.build_pending(skater.get_world_3d())


## True when other geometry covers the edge at [param offset] (it runs into the ground or
## a wall): a short ray from above down to just above the edge hits something else, or
## starts inside something (the edge is deep underground).
func _buried(skater: CharacterBody3D, edge: GrindTrack, offset: float) -> bool:
	var point := edge.position_at(offset)
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * BURY_PROBE,
			point + Vector3.UP * BURY_CLEARANCE, GrindEdges.MASK)
	var exclude: Array[RID] = [skater.get_rid()]
	if edge.body_rid().is_valid():
		exclude.append(edge.body_rid())
	query.exclude = exclude
	query.hit_from_inside = true
	return not skater.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## True when [param target] at [param offset] can be snapped onto: the rider fits at its
## rail spot and nothing stands between the rider and that spot.
func _can_reach(skater: CharacterBody3D, target: GrindTrack, offset: float) -> bool:
	var spot := target.position_at(offset) + Vector3.UP * ride_height
	if not _clear_at(skater, spot, target.body_rid()):
		return false
	var lift := _shape_bottom(skater) + CLEARANCE_LIFT + 0.2
	var from := skater.global_position + Vector3.UP * lift
	var exclude: Array[RID] = [skater.get_rid()]
	# A rail's own tube is left out; an edge's own art is not: the snap must not pull the
	# rider up through the mesh whose edge it catches (from under an overhang or a fold).
	if target.body_rid().is_valid() and target is RailTrack:
		exclude.append(target.body_rid())
	var query := PhysicsRayQueryParameters3D.create(from, spot + Vector3.UP * lift,
			_fit_mask(skater), exclude)
	query.hit_back_faces = true
	if not skater.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return false
	# The snap draws the body along the way in ([member entry_blend_time]): no point of that
	# way may sink it into the edge's own art (rising past the face under the edge).
	if target is RailTrack:
		return true
	var holder := _body_holder(skater)
	var capsule := holder.shape as CapsuleShape3D if holder != null else null
	if capsule == null:
		return true
	var top := holder.position.y + capsule.height * 0.5
	for i in range(1, ENTRY_SAMPLES):
		var at := skater.global_position.lerp(spot, float(i) / ENTRY_SAMPLES)
		if _inside_own_art(skater, at, target.body_rid(), top):
			return false
	return true


## True when the rider's collision shape, put at [param spot] (where its origin would be),
## lifted [constant CLEARANCE_LIFT] and narrowed, overlaps nothing it collides with but
## [param ignore] (the solid tube of the rail being ridden).
func _clear_at(skater: CharacterBody3D, spot: Vector3, ignore: RID = RID()) -> bool:
	var holder := _body_holder(skater)
	if holder == null:
		return true
	var capsule := holder.shape as CapsuleShape3D
	if _fit_query == null:
		_fit_shape = CapsuleShape3D.new()
		_fit_query = PhysicsShapeQueryParameters3D.new()
		_fit_query.shape = _fit_shape
	var bottom := _shape_bottom(skater)
	var top := holder.position.y + (capsule.height * 0.5 if capsule != null else 0.5)
	var radius := (capsule.radius if capsule != null else 0.3) * CLEARANCE_SHRINK
	var low := bottom + CLEARANCE_LIFT
	_fit_shape.radius = radius
	_fit_shape.height = maxf(top - low, radius * 2.0)
	_fit_query.transform = Transform3D(Basis.IDENTITY,
			spot + Vector3.UP * (low + _fit_shape.height * 0.5))
	_fit_query.collision_mask = _fit_mask(skater)
	_fit_query.exclude = [skater.get_rid(), ignore] if ignore.is_valid() else [skater.get_rid()]
	var space := skater.get_world_3d().direct_space_state
	if not space.intersect_shape(_fit_query, 1).is_empty():
		return false
	return not _inside_own_art(skater, spot, ignore, top)


## True when [param own] is level art whose edge is ridden (not a rail's tube) and the
## rider's body at [param spot], narrowed to [constant OWN_ART_SHRINK] of its radius and lifted
## [constant OWN_ART_LIFT] off its feet, is inside it: the edge runs under or into its own
## mesh (a balloon's underside, a sculpture's fold). The fit test above leaves that body out
## so the edge's own faces never block it; this catches the body sinking into it instead
## (user 2026-11-29: "i know lots of clip in glitches exist").
func _inside_own_art(skater: CharacterBody3D, spot: Vector3, own: RID, top: float) -> bool:
	if not own.is_valid():
		return false
	var owner_id := PhysicsServer3D.body_get_object_instance_id(own)
	var holder_node := instance_from_id(owner_id) as Node if owner_id != 0 else null
	if holder_node == null or holder_node.has_meta(&"grind_rail"):
		return false
	if _own_query == null:
		_own_shape = CapsuleShape3D.new()
		_own_query = PhysicsShapeQueryParameters3D.new()
		_own_query.shape = _own_shape
	var low := _shape_bottom(skater) + OWN_ART_LIFT
	_own_shape.radius = _fit_shape.radius / CLEARANCE_SHRINK * OWN_ART_SHRINK
	_own_shape.height = maxf(top - low, _own_shape.radius * 2.0)
	_own_query.transform = Transform3D(Basis.IDENTITY,
			spot + Vector3.UP * (low + _own_shape.height * 0.5))
	_own_query.collision_mask = _fit_mask(skater)
	_own_query.exclude = [skater.get_rid()]
	for hit: Dictionary in skater.get_world_3d().direct_space_state.intersect_shape(
			_own_query, 8):
		if hit.get("rid") == own:
			return true
	return false


## Height of the bottom of the rider's collision shape above its origin.
func _shape_bottom(skater: CharacterBody3D) -> float:
	var holder := _body_holder(skater)
	if holder == null:
		return 0.0
	var capsule := holder.shape as CapsuleShape3D
	return holder.position.y - (capsule.height * 0.5 if capsule != null else 0.5)


func _body_holder(skater: CharacterBody3D) -> CollisionShape3D:
	for child: Node in skater.get_children():
		var holder := child as CollisionShape3D
		if holder != null and not holder.disabled and holder.shape != null:
			return holder
	return null


## What the rider can bump into: its own mask, solid layers only (solid rail tubes count;
## never the rail detection areas or triggers).
func _fit_mask(skater: CharacterBody3D) -> int:
	return skater.collision_mask & GrindEdges.MASK


## Keeps the spark spray at the contact point, aimed back along the travel, as strong as
## the speed; builds it on first use.
func _update_sparks(skater: CharacterBody3D) -> void:
	if not sparks_enabled:
		return
	if sparks == null or not is_instance_valid(sparks):
		sparks = _make_sparks()
		add_child(sparks)
	var travel := _travel_direction()
	var contact := track.position_at(_offset) + Vector3.UP * 0.04
	var back := -travel
	var up := Vector3.UP
	var side := back.cross(up)
	if side.is_zero_approx():
		side = Vector3.RIGHT
	sparks.global_transform = Transform3D(Basis(side.normalized(), up, -back).orthonormalized(),
			contact)
	sparks.initial_velocity_max = 3.0 + _speed * 0.35
	sparks.emitting = true


## Re-colours the sparks (hot = the start of a spark's life, cool = its end), e.g. by the
## combo's heat.
func tint_sparks(hot: Color, cool: Color) -> void:
	sparks_hot = hot
	sparks_cool = cool
	for spray: CPUParticles3D in [sparks, burst]:
		if spray != null and is_instance_valid(spray):
			spray.color_ramp = _spark_ramp()


func _spark_ramp() -> Gradient:
	var ramp := Gradient.new()
	ramp.set_color(0, sparks_hot)
	ramp.set_color(1, Color(sparks_cool, 0.0))
	ramp.add_point(0.45, sparks_cool)
	return ramp


## A one-shot burst of sparks and a metal clack where the board locks on.
func _lock_on_burst(skater: CharacterBody3D) -> void:
	if not sparks_enabled:
		return
	if burst == null or not is_instance_valid(burst):
		burst = _make_sparks()
		burst.name = BURST_NAME
		burst.one_shot = true
		burst.explosiveness = 0.95
		burst.amount = 28
		burst.spread = 80.0
		burst.direction = Vector3(0.0, 1.0, 0.3)
		burst.initial_velocity_min = 3.0
		burst.initial_velocity_max = 8.0
		add_child(burst)
	burst.global_transform = sparks.global_transform if sparks != null \
			else Transform3D(Basis.IDENTITY, track.position_at(_offset))
	burst.restart()
	var director := get_node_or_null(^"/root/AudioDirector")
	if director != null and director.has_method(&"play_cue"):
		director.call(&"play_cue", &"land_metal", burst.global_position, -4.0, 1.7)


## Shows (or hides) a glowing stretch of the edge the rider would lock onto, while it is
## falling and nothing is ground yet.
func _update_highlight(skater: CharacterBody3D) -> void:
	var found: Dictionary = {}
	if not grinding and input_enabled and _falling(skater) and highlight_distance > 0.0:
		found = _candidate(skater, highlight_distance)
		if not found.is_empty() and not _catchable(skater, found["track"] as GrindTrack,
				float(found["offset"]), false):
			found = {}
	highlight_showing = not found.is_empty()
	if not highlight_showing:
		if highlight != null and is_instance_valid(highlight):
			highlight.visible = false
		return
	if highlight == null or not is_instance_valid(highlight):
		highlight = _make_highlight()
		add_child(highlight)
	var target := found["track"] as GrindTrack
	var at := float(found["offset"])
	var mesh := highlight.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 10
	var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.012)
	for i: int in steps:
		var o0 := at - HIGHLIGHT_SPAN + HIGHLIGHT_SPAN * 2.0 * i / steps
		var o1 := at - HIGHLIGHT_SPAN + HIGHLIGHT_SPAN * 2.0 * (i + 1) / steps
		if not target.is_loop():
			o0 = clampf(o0, 0.0, target.length())
			o1 = clampf(o1, 0.0, target.length())
		var a := target.position_at(o0) + Vector3.UP * 0.03
		var b := target.position_at(o1) + Vector3.UP * 0.03
		if a.is_equal_approx(b):
			continue
		# Bright in the middle, fading towards both ends.
		var fade_a := 1.0 - absf(o0 - at) / HIGHLIGHT_SPAN
		var fade_b := 1.0 - absf(o1 - at) / HIGHLIGHT_SPAN
		var ca := Color(highlight_color, highlight_color.a * fade_a * pulse)
		var cb := Color(highlight_color, highlight_color.a * fade_b * pulse)
		var along := (b - a).normalized()
		for side: Vector3 in [along.cross(Vector3.UP), Vector3.UP]:
			if side.is_zero_approx():
				continue
			var w := side.normalized() * 0.09
			for corner: Array in [[a - w, ca], [b - w, cb], [b + w, cb],
					[a - w, ca], [b + w, cb], [a + w, ca]]:
				mesh.surface_set_color(corner[1] as Color)
				mesh.surface_add_vertex(corner[0] as Vector3)
	mesh.surface_end()
	highlight.visible = true


func _make_highlight() -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.name = HIGHLIGHT_NAME
	made.top_level = true
	made.mesh = ImmediateMesh.new()
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.no_depth_test = false
	made.material_override = glow
	made.global_transform = Transform3D.IDENTITY
	return made


## Pad rumble on every connected pad (off when [member rumble_enabled] is false). Zero
## strength stops it.
func _rumble(weak: float, strong: float, seconds: float) -> void:
	if not rumble_enabled:
		return
	for pad: int in Input.get_connected_joypads():
		if weak <= 0.0 and strong <= 0.0:
			Input.stop_joy_vibration(pad)
		else:
			Input.start_joy_vibration(pad, weak, strong, seconds)


func _make_sparks() -> CPUParticles3D:
	var made := CPUParticles3D.new()
	made.name = SPARKS_NAME
	made.top_level = true
	made.local_coords = false
	made.emitting = false
	made.amount = sparks_amount
	made.lifetime = 0.35
	made.explosiveness = 0.0
	made.randomness = 0.5
	# Basis z points back along the travel: spray backwards and up in a wide cone.
	made.direction = Vector3(0.0, 0.6, 1.0)
	made.spread = 35.0
	made.initial_velocity_min = 2.0
	made.initial_velocity_max = 7.0
	made.gravity = Vector3(0.0, -14.0, 0.0)
	made.damping_min = 1.0
	made.damping_max = 3.0
	made.scale_amount_min = 0.5
	made.scale_amount_max = 1.2
	made.particle_flag_align_y = true
	made.color_ramp = _spark_ramp()
	var streak := BoxMesh.new()
	streak.size = Vector3(0.04, 0.26, 0.04)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak.material = glow
	made.mesh = streak
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


func _listen_for_landing(skater: CharacterBody3D) -> void:
	if _watching_landing or not skater.has_signal(&"landed"):
		return
	_watching_landing = true
	skater.connect(&"landed", _on_skater_landed)


func _on_skater_landed(clean: bool) -> void:
	if clean:
		_landed_frame = Engine.get_physics_frames()
		if _host != null:
			_landing_drop = _peak_y - _feet(_host).y


## True on the tick right after a clean landing (the skater lands after its abilities tick).
func _just_landed() -> bool:
	return _landed_frame >= 0 and Engine.get_physics_frames() - _landed_frame <= 1


func _start_slide(skater: CharacterBody3D) -> void:
	sliding = true
	track = null
	rail = null
	var flat := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	_slide_direction = flat.normalized()
	_slide_speed = flat.length() + slide_boost
	_slide_air = 0.0
	_landed_frame = -1
	_new_balance()
	_jump_was_held = Input.is_action_pressed(JUMP_ACTION)
	_set_slide_velocity(skater, 0.0)
	_update_slide_sparks(skater)
	_lock_on_burst(skater)
	_rumble(0.5, 0.35, 0.12)
	_rumble_left = RUMBLE_INTERVAL
	grind_started.emit(null)
	activated.emit()


## Runs the slide straight on, balanced with A/D like a rail, and ends it when a jump is
## pressed, the board leaves the surface, S brakes or the speed runs out.
func _tick_slide(skater: CharacterBody3D, delta: float) -> void:
	var host := skater as Skater
	var on_surface := skater.is_on_floor() and (host == null or not host.is_airborne())
	_slide_air = 0.0 if on_surface else _slide_air + delta
	var jump_held := input_enabled and Input.is_action_pressed(JUMP_ACTION)
	var jump_pressed := jump_held and not _jump_was_held
	_jump_was_held = jump_held
	var flat := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	# Never more than the body really has (plus a margin): a wall that slows the board slows
	# the slide.
	_slide_speed = minf(_slide_speed - slide_friction * delta, flat.length() + 1.0)
	if jump_pressed or _slide_air > slide_air_grace \
			or (input_enabled and Input.is_action_pressed(&"move_backward")) \
			or _slide_speed < slide_end_speed:
		# The skater's own controls take over this same frame (a jump press included).
		_end_slide()
		return
	var steer := Input.get_axis(LEFT_ACTION, RIGHT_ACTION) if input_enabled else 0.0
	_balance.tick(delta, steer)
	if _throw_pending:
		_throw_off_slide(skater)
		return
	_set_slide_velocity(skater, delta)
	_update_slide_sparks(skater)
	_rumble_left -= delta
	if _rumble_left <= 0.0:
		_rumble_left = RUMBLE_INTERVAL
		_rumble(0.12 + 0.1 * absf(balance), 0.0, RUMBLE_INTERVAL + 0.05)


## Straight on at the slide speed; gravity keeps the board pressed to the surface.
func _set_slide_velocity(skater: CharacterBody3D, delta: float) -> void:
	var fall := minf(skater.velocity.y, 0.0) + skater.get_gravity().y * delta
	if skater.is_on_floor():
		fall = minf(fall, 0.0)
	skater.velocity = _slide_direction * _slide_speed + Vector3.UP * fall


## The slide's balance is lost: off the side the rider leant to, with a hop.
func _throw_off_slide(skater: CharacterBody3D) -> void:
	var side := _slide_direction.cross(Vector3.UP).normalized()
	var lean := signf(_balance.balance)
	skater.velocity = _slide_direction * _slide_speed * throw_speed_keep \
		+ side * lean * throw_side_speed
	var host := skater as Skater
	if host != null:
		host.bounce(throw_pop_speed)
	else:
		skater.velocity.y = throw_pop_speed
	_needs_regrip = true
	thrown_off.emit()
	_end_slide(true)


func _end_slide(thrown: bool = false) -> void:
	if not sliding:
		return
	sliding = false
	_rearm_left = rearm_time
	_drop_balance()
	if sparks != null:
		sparks.emitting = false
	_rumble(0.0, 0.0, 0.0)
	last_end_clean = true
	last_end_thrown = thrown
	grind_ended.emit(true)
	deactivated.emit()


func _new_balance() -> void:
	_balance = GrindBalance.new(balance_rng)
	_balance.base_wobble_rate = wobble_base_rate
	_balance.wobble_growth = wobble_growth
	_balance.max_wobble_rate = max_wobble_rate
	_throw_pending = false
	_balance.bailed.connect(_on_balance_bailed)


func _drop_balance() -> void:
	if _balance != null and _balance.bailed.is_connected(_on_balance_bailed):
		_balance.bailed.disconnect(_on_balance_bailed)
	_balance = null


## The spark spray at the board's contact with the surface, aimed back along the travel.
func _update_slide_sparks(skater: CharacterBody3D) -> void:
	if not sparks_enabled:
		return
	if sparks == null or not is_instance_valid(sparks):
		sparks = _make_sparks()
		add_child(sparks)
	var flat := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	var back := -flat.normalized() if not flat.is_zero_approx() else Vector3.BACK
	var side := back.cross(Vector3.UP)
	var contact := skater.global_position + Vector3.UP * (_shape_bottom(skater) + 0.04)
	sparks.global_transform = Transform3D(
			Basis(side.normalized(), Vector3.UP, -back).orthonormalized(), contact)
	sparks.initial_velocity_max = 3.0 + _slide_speed * 0.35
	sparks.emitting = true


## [b]Wall ride[/b]: starts when the rider is about to hit (or has just hit) an upright wall
## at least [member wall_min_height] m tall, at [member wall_min_speed] m/s or more and at
## least [member wall_min_angle_deg] into it. Returns true when it started. From the ground
## only off flat floor (the steep top of a ramp is ridden as a ramp, not a wall).
func _try_wall_start(skater: CharacterBody3D) -> bool:
	if not wall_rides or _needs_regrip or _hook_blocks_wall(skater):
		return false
	var rider := skater as Skater
	if rider != null and rider.is_on_floor() and not rider.is_airborne() \
			and rider.get_floor_normal().y < cos(deg_to_rad(wall_max_tilt_deg)):
		return false
	var flat := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	var approach := flat
	var normal := Vector3.ZERO
	var hit := _wall_ahead(skater, flat)
	if not hit.is_empty():
		normal = hit["normal"] as Vector3
	elif skater.is_on_wall() and _prev_flat.length() > flat.length():
		# Already pressed into it last frame: the slide took the push into the wall away.
		normal = skater.get_wall_normal()
		approach = _prev_flat
	if not _upright(normal):
		return false
	var out := Vector3(normal.x, 0.0, normal.z).normalized()
	var speed := approach.length()
	if speed < wall_min_speed or speed < 0.01:
		return false
	if -approach.dot(out) / speed < sin(deg_to_rad(wall_min_angle_deg)):
		return false
	if not _wall_rises(skater, out):
		return false
	_wall_reach = _body_radius(skater) + 0.9
	if not hit.is_empty():
		_wall_reach = maxf(_wall_reach, _body_middle(skater).distance_to(
				hit["position"] as Vector3) + 0.5)
	_start_wall(skater, out, approach)
	return true


## True when a stuck grapple hook keeps [param skater] off walls
## ([member wall_ride_while_hooked] off).
func _hook_blocks_wall(skater: CharacterBody3D) -> bool:
	if wall_ride_while_hooked:
		return false
	var rider := skater as Skater
	return rider != null and rider.grapple_ability != null and rider.grapple_ability.enabled \
			and rider.grapple_ability.is_active()


## The wall the body would hit within this frame and the next along [param flat], or empty.
func _wall_ahead(skater: CharacterBody3D, flat: Vector3) -> Dictionary:
	if flat.length() < 0.1:
		return {}
	var delta := 1.0 / maxf(Engine.physics_ticks_per_second, 1)
	var reach := _body_radius(skater) + flat.length() * delta * 2.0 + 0.15
	return _ray(skater, _body_middle(skater), flat.normalized() * reach)


## True for a face no more than [member wall_max_tilt_deg] off upright.
func _upright(normal: Vector3) -> bool:
	return not normal.is_zero_approx() \
			and absf(normal.normalized().y) <= sin(deg_to_rad(wall_max_tilt_deg))


## True when the wall with outward normal [param out] still stands
## [member wall_min_height] m above the feet.
func _wall_rises(skater: CharacterBody3D, out: Vector3) -> bool:
	var from := skater.global_position + Vector3.UP * (_shape_bottom(skater) + wall_min_height)
	var hit := _ray(skater, from, -out * (_body_radius(skater) + 2.0))
	return not hit.is_empty() and _upright(hit["normal"] as Vector3)


func _start_wall(skater: CharacterBody3D, out: Vector3, approach: Vector3) -> void:
	if sliding:
		_end_slide()
	var on_floor := skater.is_on_floor()
	wall_riding = true
	track = null
	rail = null
	wall_normal = out
	var speed := approach.length()
	var along := approach - out * approach.dot(out)
	if along.length() >= 0.25 * speed:
		_wall_direction = along.normalized()
	else:
		# Head on: A / D pick the side, else the way it was drifting, else the rider's right.
		var right := (-out).cross(Vector3.UP).normalized()
		var steer := Input.get_axis(LEFT_ACTION, RIGHT_ACTION) if input_enabled else 0.0
		var side := 1.0
		if absf(steer) > 0.1:
			side = signf(steer)
		elif along.length() > 0.01:
			side = signf(along.dot(right))
		_wall_direction = right * side
	_wall_steer_wait = input_enabled \
			and absf(Input.get_axis(LEFT_ACTION, RIGHT_ACTION)) > 0.1
	# Arcade: the whole speed turns along the wall, never less than it takes to start one
	# (a dash into it from a slow roll still rides; user 2026-11-28: 'doesnt do the side to
	# side thing'), never a dash's burst.
	_wall_speed = clampf(speed, wall_min_speed, wall_max_speed)
	var host := skater as Skater
	var dash := host.shift_phase if host != null else null
	if dash != null and dash.seconds_since_dash <= dash_grind_window:
		_wall_speed = minf(_wall_speed,
				maxf(dash.speed_before_dash + dash_grind_margin, wall_min_speed))
		dash.cancel_burst()
	# Never upwards: from the air it runs on level and sinks; off the floor (or just over
	# it) it hops on, never higher than off the floor.
	_wall_vy = wall_ground_pop if on_floor else minf(skater.velocity.y, 0.0) * wall_catch
	var low := _floor_gap(skater, wall_low_height)
	if not on_floor and low < wall_low_height:
		_wall_vy = maxf(_wall_vy, wall_ground_pop * (1.0 - low / wall_low_height))
	_wall_time = 0.0
	_wall_last_position = skater.global_position
	_new_balance()
	_jump_was_held = Input.is_action_pressed(JUMP_ACTION)
	if highlight != null and is_instance_valid(highlight):
		highlight.visible = false
	highlight_showing = false
	var contact := _wall_contact(skater)
	_set_wall_velocity(skater, contact)
	_update_wall_sparks(skater, contact)
	_lock_on_burst(skater)
	_rumble(0.6, 0.4, 0.14)
	_rumble_left = RUMBLE_INTERVAL
	grind_started.emit(null)
	activated.emit()


## Runs the rider along the wall and slowly down it; ends on a jump (kicked off it), at the
## floor, where the wall ends or stops being upright, when the speed runs out or the balance
## is lost (thrown off it).
func _tick_wall(skater: CharacterBody3D, delta: float) -> void:
	_wall_time += delta
	var jump_held := input_enabled and Input.is_action_pressed(JUMP_ACTION)
	var jump_pressed := jump_held and not _jump_was_held
	_jump_was_held = jump_held
	if jump_pressed:
		_end_wall(skater, wall_normal * wall_kick_speed + Vector3.UP * wall_kick_up)
		return
	# Never more than the body really moved along the wall last frame (plus a margin):
	# something across the way slows the ride. Read from where the body went, not its
	# velocity: an ability ticking first (the dash) sets that each frame.
	var moved := skater.global_position - _wall_last_position
	_wall_last_position = skater.global_position
	if _wall_time > delta * 1.5 and delta > 0.0:
		var made := Vector3(moved.x, 0.0, moved.z).dot(_wall_direction) / delta
		_wall_speed = minf(_wall_speed, maxf(made, 0.0) + 1.0)
	_wall_speed -= wall_friction * delta
	if _wall_speed < wall_end_speed:
		_end_wall(skater, wall_normal * 2.0)
		return
	var contact := _wall_contact(skater)
	if contact.is_empty() or not _upright(contact["normal"] as Vector3):
		# Off the wall's end (or its top): flies on as it was going.
		_end_wall(skater, Vector3.ZERO)
		return
	var normal := contact["normal"] as Vector3
	wall_normal = Vector3(normal.x, 0.0, normal.z).normalized()
	var along := _wall_direction - wall_normal * _wall_direction.dot(wall_normal)
	if not along.is_zero_approx():
		_wall_direction = along.normalized()
	_wall_vy = maxf(_wall_vy + skater.get_gravity().y * wall_gravity_scale * delta,
			-wall_max_sink)
	if _wall_vy <= 0.0 and _floor_below(skater, -_wall_vy * delta + 0.25):
		_end_wall(skater, Vector3.ZERO)
		return
	var steer := Input.get_axis(LEFT_ACTION, RIGHT_ACTION) if input_enabled else 0.0
	if _wall_steer_wait:
		_wall_steer_wait = absf(steer) > 0.1
		steer = 0.0
	_balance.tick(delta, steer)
	if _throw_pending:
		_needs_regrip = true
		thrown_off.emit()
		_end_wall(skater, wall_normal * throw_side_speed + Vector3.UP * throw_pop_speed, true)
		return
	_set_wall_velocity(skater, contact)
	_update_wall_sparks(skater, contact)
	_rumble_left -= delta
	if _rumble_left <= 0.0:
		_rumble_left = RUMBLE_INTERVAL
		_rumble(0.15 + 0.1 * absf(balance), 0.0, RUMBLE_INTERVAL + 0.05)


## Along the wall at the ride speed, sinking, pressed lightly onto it (pulled in or pushed
## out to keep the body just touching it).
func _set_wall_velocity(skater: CharacterBody3D, contact: Dictionary) -> void:
	var press := 0.5
	if not contact.is_empty():
		var gap := (contact["distance"] as float) - _body_radius(skater) - 0.02
		press = clampf(gap * 12.0, -2.0, 20.0) + 0.5
	skater.velocity = _wall_direction * _wall_speed + Vector3.UP * _wall_vy - wall_normal * press


## The wall beside the body (a ray from its middle into the wall):
## [code]{"position", "normal", "distance"}[/code], or empty when there is none in reach.
func _wall_contact(skater: CharacterBody3D) -> Dictionary:
	var from := _body_middle(skater)
	var touching := _body_radius(skater) + 0.9
	var hit := _ray(skater, from, -wall_normal * maxf(_wall_reach, touching))
	if hit.is_empty():
		return hit
	hit["distance"] = from.distance_to(hit["position"] as Vector3)
	# Closing in from where it was seen: the reach shrinks with the gap, never past touching.
	_wall_reach = maxf(minf(_wall_reach, float(hit["distance"]) + 0.5), touching)
	return hit


## Metres from the bottom of the body down to the floor, [param reach] when there is none
## that close.
func _floor_gap(skater: CharacterBody3D, reach: float) -> float:
	var bottom := skater.global_position + Vector3.UP * (_shape_bottom(skater) + 0.1)
	var hit := _ray(skater, bottom, Vector3.DOWN * (reach + 0.1))
	if hit.is_empty() or (hit["normal"] as Vector3).y <= 0.5:
		return reach
	return maxf(bottom.y - 0.1 - (hit["position"] as Vector3).y, 0.0)


## True when there is floor within [param reach] under the bottom of the body.
func _floor_below(skater: CharacterBody3D, reach: float) -> bool:
	var bottom := skater.global_position + Vector3.UP * (_shape_bottom(skater) + 0.1)
	var hit := _ray(skater, bottom, Vector3.DOWN * (reach + 0.1))
	return not hit.is_empty() and (hit["normal"] as Vector3).y > 0.5


func _end_wall(skater: CharacterBody3D, extra_velocity: Vector3, thrown: bool = false) -> void:
	if not wall_riding:
		return
	var sink := minf(_wall_vy, 0.0)
	skater.velocity = _wall_direction * _wall_speed + Vector3.UP * sink \
			+ Vector3(extra_velocity.x, 0.0, extra_velocity.z)
	var host := skater as Skater
	if extra_velocity.y > 0.0:
		if host != null:
			host.bounce(extra_velocity.y)
		else:
			skater.velocity.y = extra_velocity.y
	wall_riding = false
	wall_normal = Vector3.ZERO
	_rearm_left = rearm_time
	_drop_balance()
	if sparks != null:
		sparks.emitting = false
	_rumble(0.0, 0.0, 0.0)
	last_end_clean = true
	last_end_thrown = thrown
	grind_ended.emit(true)
	deactivated.emit()


## The spark spray where the board meets the wall, aimed back along the travel.
func _update_wall_sparks(skater: CharacterBody3D, contact: Dictionary) -> void:
	if not sparks_enabled:
		return
	if sparks == null or not is_instance_valid(sparks):
		sparks = _make_sparks()
		add_child(sparks)
	var back := -_wall_direction if not _wall_direction.is_zero_approx() else Vector3.BACK
	var at := skater.global_position - wall_normal * _body_radius(skater) \
			+ Vector3.UP * 0.3
	if not contact.is_empty():
		at = (contact["position"] as Vector3) + Vector3.UP * (_shape_bottom(skater) + 0.3 \
				- (_body_middle(skater).y - skater.global_position.y))
	var side := back.cross(Vector3.UP)
	sparks.global_transform = Transform3D(
			Basis(side.normalized(), Vector3.UP, -back).orthonormalized(), at)
	sparks.initial_velocity_max = 3.0 + _wall_speed * 0.35
	sparks.emitting = true


func _body_radius(skater: CharacterBody3D) -> float:
	var holder := _body_holder(skater)
	var capsule := holder.shape as CapsuleShape3D if holder != null else null
	return capsule.radius if capsule != null else 0.4


## The middle of the body's collision shape (world).
func _body_middle(skater: CharacterBody3D) -> Vector3:
	var holder := _body_holder(skater)
	var lift := holder.position.y if holder != null else 0.9
	return skater.global_position + Vector3.UP * lift


func _ray(skater: CharacterBody3D, from: Vector3, motion: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + motion, _fit_mask(skater),
			[skater.get_rid()])
	return skater.get_world_3d().direct_space_state.intersect_ray(query)


func _feet(skater: CharacterBody3D) -> Vector3:
	return skater.global_position - Vector3.UP * ride_height


func _on_balance_bailed() -> void:
	_throw_pending = true
