class_name GrappleAbility
extends SkaterAbility
## Two grapple hooks (GrappleV2): left mouse fires the left hook, right mouse the right one.
## Every press fires at once (no cooldown) and a hook holds while its button is held, never
## letting go on its own. A momentum grapple: a lone hook is a real pendulum you can pump,
## the two hooks are two independent ropes (Swing V3).
##
## [b]Aim.[/b] The current camera's ray through the aim pixel ([member aim_screen_point]: the
## last real mouse motion while the mouse is not captured, else the screen centre) is handed
## to [GrappleAnchor]. The hook takes exactly what that ray hits, any surface but an
## invisible wall, when it is within [member max_reach] m of the hand and in clear line from
## it; only when it is not does a small assist look [member assist_half_angle] degrees round
## the ray. Past reach, at open sky or at an invisible wall a press misses
## ([signal hook_missed]). That pick runs at most once per physics frame: always on a frame
## with a press, else every [constant TARGET_REFRESH_FRAMES] frames for the HUD's marker
## ([member aim_point], [member target_hookable]), the frames between only re-checking the
## last point with one ray. [member hook_tracer] (the level's portal tracer) may carry the
## exact aim ray on through an open portal.
##
## [b]One hook.[/b] Each hook's line is a [GrappleRope]: it never grows, it is slack inside
## its length, and while taut the skater swings round the anchor on the Skater's own gravity,
## keeping its energy (no drag, no cap). A hook that sticks farther than
## [member swing_length] from H first ZIPS ([member zipping]): the skater is pulled straight
## at the anchor, its inward speed ramping at [member zip_accel] up to [member zip_speed],
## gravity held off and its sideways speed never past the angular momentum it started with,
## until the step that would bring H within [member swing_length]; there the rope takes the
## distance and the velocity turns along the swing at sqrt(|v_tan|^2 + ([member zip_keep]
## inward)^2). On the floor a zip only pops the skater up ([member zip_hop]). A hook that
## sticks while the skater drops faster than [member fall_zip_speed] never zips: it swings
## at the length it stuck at. A hook stuck through an open portal ([member hook_tracer])
## always zips, right through the opening, and keeps zipping as the portal carries it.
## A rope that is steep when it sticks ([member ground_lift_min_pitch] or more up from the
## hand) shortens at [member ground_safe_rate] m/s down to L_g = anchor.y - floor.y -
## [member ground_clearance] (the floor straight below the anchor), so its arc clears the
## ground; a shallow rope never shortens.
## [br]On a taut lone rope in the air the rider steers (Swing V3): W adds
## [member pump_accel] along the direction of travel, S takes [member pump_brake] off it, and
## A/D turn the velocity about the rope's axis at min([member steer_accel] / |v|,
## [member steer_max_rate]) rad/s, keeping its speed; a [Skater]'s heading follows the
## velocity at no more than that rate (its own A/D air steering waits while a hook is
## stuck). Letting go of the button while rising [member boost_min_pitch]..
## [member boost_max_pitch] degrees, off the floor, at least [member boost_min_time] s after
## sticking, adds [member release_boost] along the flat travel direction and
## [member release_lift] up ([signal swing_boosted]).
##
## [b]Both hooks.[/b] Left and right are independent: with both stuck the skater hangs on two
## ropes: each step is projected to end within both lengths, its speed set by energy while
## both stay taut (a snap onto them keeps only the motion along their circle), so two ropes
## never add energy. A fresh hook that zips lets go of the other (swapping webs); a fresh near
## hook keeps both and ends the other's zip. While only one of two ropes holds, it swings
## as a lone rope, pumped and steered when it is the hook stuck last. The ground-safe
## shortening and the release boost need a lone hook.
##
## [b]Wall zip (2026-11-28, only while [member wall_zip] is on).[/b] A hook stuck in a steep
## wall ([member wall_max_normal_y]) above H always zips (falling or not, near or far), not
## at the anchor but at a point [member wall_standoff] m out from the wall in front of it, so
## the rider rides up just off
## the wall instead of being dragged into it. There the hook lets go on its own and pops the
## rider [member wall_pop_height] m up and [member wall_pop_out] m/s out from the wall
## ([signal wall_popped]): time to fire the next hook. That is how level 6's sheer tower is
## climbed (user: "i keep just getting forced into the tower and couldnt climb well"; before,
## the zip pinned the rider to the wall, which never swings, the rope let go at once and
## 14 hooks peaked at 117 m of ~920 m).
##
## [b]Rail hooks.[/b] A hook that sticks on a [GrindRail]'s tube (never an edge of the level
## art) with [member hook_rails] on pulls the skater straight to the rail (gravity held off,
## at [member zip_accel] up to [member zip_speed]; on the floor it hops first) and, once in
## [member rail_catch_reach] of it, hands it to the grind ([member rail_catch], set up by the
## [Skater] to [method GrindAbility.catch_rail]) and lets go: the board lands on the rail
## grinding, the way the skater was going (or the view faces), at no less than
## [member rail_entry_speed] (never above [member exit_speed_cap] or the hook's entry speed).
##
## [b]Ring hooks.[/b] A hook on the orb in the middle of a [TrialRing] (the next ring of a
## course; user 2026-11-29: 'each checkpoints had a little thing in the middle players can
## grapple to to make it easier') anchors at the ring's middle and, with [member hook_rings]
## on, pulls H straight at it (gravity held off, at [member zip_accel] up to
## [member zip_speed]; on the floor it hops first, as any zip). [member ring_zip_end] m short
## of the middle the hook lets go ([signal ring_zipped]) and the rider flies on through the
## hole, at most max([member exit_speed_cap], the speed it hooked at) like every way off a
## rope. The ring's orb brightens while it is the target ([member TrialRing.aimed]).
##
## [b]Tug (Swing V4.7).[/b] A hook that sticks in the air above H and doesn't zip first
## reels its rope in [member tug_length] at [member tug_speed]: a tiny zip up toward the
## anchor, then the swing.
##
## [b]Feel (Swing V4.5).[/b] A lone taut rope shortens as needed so the board skims
## [member skim_height] over the floor through the bottom of its swing (hold S to land).
## Leaving a rope never puts the skater above max([member exit_speed_cap], its speed when
## that hook stuck): more speed than that comes from skating.
##
## [b]Serving the skating (Swing V4).[/b] A hook holds for [member rope_time] (2.5 s) of
## swinging after any zip, then lets go on its own as if its button were let go
## ([method hook_rope_time]; user 2026-11-29: "Make grapple unhook 2.5 secs instead").
## With [member release_at_swing_top] on (the Swing V4.3 rule) it lets go at the top of its
## upswing instead. Only a fresh press hooks again. Each
## hook that sticks is paid for through [member can_pay] /
## [member pay] ([member hook_price] banked points plus [member hook_combo_share] of the open
## combo, set up by a [ScoreKeeper]); one that can't be paid for is refused
## ([signal hook_refused]) and [member target_affordable] is false. The price grows
## [member hook_price_growth] times with each hook since the skater last touched the floor or
## a rail. On a lone taut rope the downswing gains [member downswing_gain] times gravity's
## pull along it. While Q/E or a grab is
## held, W/A/S/D make the trick or grab and leave the rope alone.
##
## Letting go of a button (or the rope time running out) releases its hook; switching input
## off or disabling the ability releases both (no boost). The ability only edits
## [code]velocity[/code], so the Skater
## keeps applying gravity and [code]move_and_slide()[/code]. A black line with a small hook
## head is drawn from the rider's hand bone to each anchor (see [GrappleLineMesh]); the
## physics uses a steady point [member fire_height] above the origin (H). Locked until the
## story unlocks it ([member SkaterAbility.unlock_id] [code]grapple[/code]).

## Emitted on every press while enabled and input is on, misses included.
signal hook_fired(side: int)
## Emitted when a hook sticks; [param side] is a [enum Side], [param point] the anchor.
signal hook_attached(side: int, point: Vector3)
## Emitted when a press finds nothing to stick to.
signal hook_missed(side: int)
## Emitted when a press has somewhere to stick but the hook can't be paid for.
signal hook_refused(side: int)
## Emitted when a hook lets go (button released, input switched off, disabled).
signal hook_released(side: int)
## Emitted when letting go of a swing gives the release boost, with the speed (m/s) after it,
## before [signal hook_released].
signal swing_boosted(speed: float)
## Emitted when a wall zip reaches the wall and pops the rider up off it, before
## [signal hook_released].
signal wall_popped(side: int)
## A ring hook let go just short of its ring's middle: the rider flies on through the hole.
signal ring_zipped(side: int, ring: TrialRing)
## A second hook stuck while the first still held, off the floor: the double hook kick
## ([member double_hook_kick]) was added; [param speed] is the speed (m/s) after it.
signal double_hooked(speed: float)
## Both hooks were let go within [member slingshot_window] s of each other in the air: the
## slingshot launch ([member slingshot_boost]) was added; [param speed] is the speed after it.
signal slingshot_launched(speed: float)
## A let-go earned the release boost; [param perfect] when it was in the sweet spot
## ([member perfect_min_pitch]..[member perfect_max_pitch]), which boosts
## [member perfect_boost_scale] times harder. Emitted before [signal swing_boosted].
signal release_timed(perfect: bool)

enum Side { LEFT, RIGHT }

const SIDES: Array[int] = [Side.LEFT, Side.RIGHT]
const ACTIONS: Array[String] = ["grapple_left", "grapple_right"]
const LINE_NAMES: Array[String] = ["LeftLine", "RightLine"]
## Rig bones each line starts from (Quaternius mannequin).
const HAND_BONES: Array[StringName] = [&"hand_l", &"hand_r"]
## Hooks stick to world and phaseable geometry, and to hook targets (ring orbs) the skater
## rides through.
const DEFAULT_HIT_MASK := PhysicsLayers.WORLD_MASK | PhysicsLayers.PHASEABLE_MASK \
		| PhysicsLayers.HOOK_TARGET_MASK
## GameState id that unlocks the hooks.
const UNLOCK_ID := &"grapple"
const EDGE_SHADER := preload("res://scripts/abilities/grapple_line_edge.gdshader")
## The HUD's target gets a full pick at most every this many physics frames (a press always
## gets one on its own frame).
const TARGET_REFRESH_FRAMES := 3
## While any of these is held, W/A/S/D make a trick or grab and don't pump or steer.
const TRICK_ACTIONS: Array[StringName] = [&"trick", &"board_trick", &"grab_left", &"grab_right"]
## Below this speed (m/s) there is no direction of travel to pump, steer or carry.
const MOVING := 0.01
## A rope slack this long (s) in a row lets go on its own.
const SLACK_LET_GO := 0.6
## How hard (m/s^2) the tug's reel eases to a stop at the end.
const TUG_EASE := 150.0
## Rising speed (m/s) a swing must pass after its bottom before its top can be the release.
const TOP_RISE := 0.5
## The skim only holds a skater that was on or above its line (m of slack allowed).
const SKIM_SLACK := 0.3
## The air skim reel never reels faster than this share of the skater's speed (m/s per m/s),
## so most of the swing's speed stays along the swing while it pays for the lift.
const SKIM_REEL_SHARE := 0.5
## How hard (m/s^2) the air skim reel eases in from rest and out to a stop (gently: it ends
## with the body barely coming in, so the rope stays taut as the reel stops).
const SKIM_REEL_ACCEL := 30.0
## A hook stuck through an open portal zips this near (m) to its anchor (so it pulls the
## skater right through the opening) before it would turn into a swing.
const PORTAL_ZIP_END := 2.0
## Projection passes that bring a two-rope step within both lengths.
const PAIR_PASSES := 8
## A two-rope step moved less than this (m) by the projection counts as free (both slack).
const PAIR_HELD := 0.000001
## A rope whose projected end is within this (m) of its length holds the step.
const PAIR_TAUT := 0.001
## The landing probe starts this far (m) above the feet; a surface whose normal points up
## at least this much counts as floor.
const FLOOR_PROBE_LIFT := 0.1
const FLOOR_NORMAL_Y := 0.7

## Height (m) of the rope's physics point H above the skater's origin (the line is drawn
## from the hand bone).
@export var fire_height: float = 1.2
## What the hooks can stick to.
@export_flags_3d_physics var hit_mask: int = DEFAULT_HIT_MASK

@export_group("Aim")
## The grapple's reach (m from H): nothing further away can be hooked. 250 m since
## 2026-11-28 (user: "increase hook range by 50m"; it was 200).
@export var max_reach: float = 250.0
## Half-angle (degrees) of the assist cone looked round the aim ray when the exact hit does
## not qualify.
@export var assist_half_angle: float = 5.0

@export_group("Rope")
## Ropes this steep (degrees up from H) when they stick shorten to clear the ground.
@export var ground_lift_min_pitch: float = 30.0
## Height (m) a steep rope keeps H above the floor beneath its anchor.
@export var ground_clearance: float = 2.0
## How far (m) below the anchor the floor is looked for.
@export var ground_probe_depth: float = 500.0
## How fast (m/s) a steep rope shortens toward its ground-safe length.
@export var ground_safe_rate: float = 25.0
## Shortest line (m).
@export var min_rope_length: float = 1.5

@export_group("Zip")
## A hook stuck farther than this (m) from H zips in to it first; nearer, it swings at once.
@export var swing_length: float = 25.0
## How fast (m/s^2) the zip's inward speed ramps up.
@export var zip_accel: float = 250.0
## Top inward speed (m/s) of a zip.
@export var zip_speed: float = 90.0
## Share of the zip's inward speed carried into the swing when it ends.
@export var zip_keep: float = 0.2
## A hook stuck while the skater drops faster than this (m/s) swings instead of zipping (a
## held or topping-out pose a frame's gravity below 0 still zips).
@export var fall_zip_speed: float = 2.0
## Vertical speed (m/s) a zip pops the skater up at while it is on the floor.
@export var zip_hop: float = 6.0
## Wall zips on (see Wall zip): off by default; a level that needs a sheer wall climbed
## (level 6's tower) switches it on through [member LevelController.wall_zip].
@export var wall_zip: bool = false
## A hook whose hit normal has at most this much up/down in it (|y|) is in a wall: it zips
## to just off the wall and pops (see Wall zip).
@export_range(0.0, 1.0) var wall_max_normal_y: float = 0.5
## How far out from the wall (m) a wall zip carries H.
@export var wall_standoff: float = 1.5
## How near (m) to its point off the wall a wall zip gets before it pops.
@export var wall_zip_end: float = 1.0
## How high (m) the pop at the end of a wall zip throws the rider (on its gravity).
@export var wall_pop_height: float = 10.0
## How fast (m/s) the pop pushes the rider out from the wall.
@export var wall_pop_out: float = 12.0

@export_group("Ring hooks")
## A hook on a [TrialRing]'s orb pulls the rider through the ring (see Ring hooks). Off: the
## orb is hooked like any surface.
@export var hook_rings: bool = true
## How near (m) to the ring's middle a ring zip gets before the hook lets go.
@export var ring_zip_end: float = 1.5
## Ring magnet: a shown ring's orb within this many degrees of the aim (as the camera sees
## it), in reach and in clear line from H, is the target even when the aim ray meets
## something else first (the floor under a far ring, say). 0: off.
@export_range(0.0, 15.0) var ring_assist_deg: float = 3.0

@export_group("Two hooks")
## Two hooks stuck with anchors this near (m) to each other make no two-rope V: both stay
## stuck (and drawn), but only the newest swings the rider and the other follows along at
## its length (user: "when i double grapple my momentum just stops": both buttons pressed a
## few frames apart put the anchors 2-5 m apart along the travel, and the pair's snap took
## all the speed). 0: every pair is a V.
@export var pair_merge_distance: float = 6.0
## Double hook impact (user 2026-11-29: "keep the two grapple hooks but add more like impact
## to using the two"): a second hook sticking while the first holds, in the air, adds this
## much speed (m/s) along the flat travel (toward the anchors' middle when nearly still) ...
@export var double_hook_kick: float = 9.0
## ... and this much straight up (m/s).
@export var double_hook_lift: float = 3.0
## Both hooks let go within this many seconds of each other in the air: the slingshot.
@export var slingshot_window: float = 0.15
## The slingshot adds this much speed (m/s) along the flat travel ...
@export var slingshot_boost: float = 10.0
## ... and this much up (m/s).
@export var slingshot_lift: float = 4.0

@export_group("Rail hooks")
## A hook on a grind rail pulls the skater onto it grinding (see Rail hooks).
@export var hook_rails: bool = true
## A hit this near (m) a rail's tube surface is on the rail (the floor under a low rail is not).
@export var rail_hit_reach: float = 0.15
## How near (m) the skater's origin gets to the rail before the grind takes it.
@export var rail_catch_reach: float = 3.0
## The pull aims this far (m) over the rail, so the board comes down onto it.
@export var rail_pull_over: float = 1.0
## Least speed (m/s) the grind starts at off a rail hook.
@export var rail_entry_speed: float = 12.0

@export_group("Rope time")
## Off (the default since 2026-11-29, user: "Set grapple unhook to never it doesnt auto
## unhook"): a hook holds until its button is let go. No rope time, top-of-swing or slack
## release; landing on the floor while hooked still lets go (not held S). On: the rules below.
@export var auto_unhook: bool = false
## On: a hook lets go on its own at the top of its swing, and a long rope holds for a full
## pendulum swing (the Swing V4.3 rule). Off (the default since 2026-11-29, user: "Make
## grapple unhook 2.5 secs instead"): every hook holds for [member rope_time] of swinging
## (after any zip), then lets go on its own ([method hook_rope_time]).
@export var release_at_swing_top: bool = false
## Seconds of swinging (after any zip) a hook holds before it lets go on its own. With
## [member release_at_swing_top] on it is the shortest hold, a longer rope holding for one
## pendulum swing, 2 PI sqrt(L / g).
@export var rope_time: float = 2.5
## A lone rope gone slack in the air lets go after [constant SLACK_LET_GO] s (off for tests of
## long loops).
@export var slack_let_go: bool = true

@export_group("Cost")
## Banked points each hook that sticks costs (paid through [member pay]).
@export var hook_cost: int = 200
## Share of the open combo's pending points each hook that sticks costs.
@export var hook_combo_share: float = 0.0
## Each hook since the skater last touched the floor or a rail costs this many times the one
## before it ([member hook_cost] first).
@export var hook_price_growth: float = 1.0

@export_group("Tug")
## Every hook that sticks without zipping first reels its rope in this far (m): a tiny zip
## toward the anchor. 0 turns it off.
@export var tug_length: float = 3.0
## How fast (m/s) that reel runs.
@export var tug_speed: float = 20.0

@export_group("Skim")
## A lone rope keeps the board this high (m) over the floor through the bottom of its swing,
## shortening as needed (hold S to land instead).
@export var skim_height: float = 0.5
## The top speed (m/s) at which a rope coming down reels in early so its swing clears the
## floor (the reel eases in and out and is paid for out of the swing: it adds no energy).
@export var skim_reel_speed: float = 60.0

@export_group("Exit")
## Leaving a rope never puts the skater above this speed (m/s), or above its speed when that
## hook stuck if that was faster: more speed than this comes from skating.
@export var exit_speed_cap: float = 35.0

@export_group("Downswing")
## While a lone taut rope swings the skater down, gravity's pull along the swing counts this
## many times (1 = plain gravity).
@export var downswing_gain: float = 1.5

@export_group("Pump")
## Speed (m/s per second) W adds along a taut lone swing's direction of travel.
@export var pump_accel: float = 24.0
## Speed (m/s per second) S takes off it (never below zero).
@export var pump_brake: float = 12.0

@export_group("Steer")
## A/D turn a taut lone swing at this sideways acceleration (m/s^2): steer_accel / |v| rad/s.
@export var steer_accel: float = 30.0
## Fastest turn (rad/s), for slow swings.
@export var steer_max_rate: float = 3.0

@export_group("Boost")
## A hook must have been stuck this long (s) for its release to boost.
@export var boost_min_time: float = 0.25
## The release boosts only while the velocity is rising between these pitches (degrees).
@export var boost_min_pitch: float = 5.0
@export var boost_max_pitch: float = 75.0
## The boost: this much (m/s) along the flat direction of travel, and this much straight up.
@export var release_boost: float = 6.0
@export var release_lift: float = 2.0
## The perfect release (user 2026-11-29: "Perfectly timing grapple let gos"): let go while
## rising this steeply (degrees) and the boost is [member perfect_boost_scale] times harder.
@export var perfect_min_pitch: float = 20.0
@export var perfect_max_pitch: float = 50.0
@export var perfect_boost_scale: float = 1.75

@export_group("Rocket")
## While the rocket boost burns, a zip pulls in up to this fast (m/s) instead of zip_speed.
@export var boost_zip_speed: float = 130.0
## While the rocket boost burns, the zip's end keeps this share of its speed, not zip_keep.
@export var boost_zip_keep: float = 0.45
## While the rocket boost burns, each stuck hook's exit cap rises to the speed reached, never
## past this (m/s): the fuel tank is the limit.
@export var boost_exit_cap: float = 60.0
## While the rocket boost burns, a swing lets go once it rises this steeply (degrees) after
## passing under its anchor (a boosted swing would loop over the anchor and stall on top).
@export var boost_release_pitch: float = 45.0

@export_group("Line")
## Radius (m) of the drawn line close up.
@export var line_radius: float = 0.016
## The line is never drawn thinner than this many pixels, however far away.
@export var line_min_pixels: float = 1.6
## Colour of the drawn line and hook head.
@export var line_color: Color = Color(0.015, 0.015, 0.02)
## Colour of the faint edge drawn round the line so it reads on dark skies.
@export var line_edge_color: Color = Color(0.7, 0.72, 0.78, 0.5)
## Width (px) of that edge.
@export var line_edge_pixels: float = 1.0
## How much a slack line sags (1 = a hanging rope of that length).
@export var line_sag: float = 1.0
## Deepest sag (m).
@export var line_max_sag: float = 2.0
## Seconds the drawn line takes to whip out to a fresh anchor (physics sticks at once).
@export var hook_fly_time: float = 0.07
## Length and radius (m) of the hook head drawn at the anchor.
@export var hook_head_length: float = 0.26
@export var hook_head_radius: float = 0.07

## Direction the player is aiming (the camera's forward), set by the Skater. Used for the
## aim only when there is no camera.
var aim_forward: Vector3 = Vector3.FORWARD
## Pixel (viewport) the hooks aim through: the cursor while the mouse is not captured, else
## the screen centre.
var aim_screen_point: Vector2 = Vector2.ZERO
## True while [member aim_screen_point] follows the cursor rather than the centre.
var aim_from_cursor: bool = false
## True while this frame's pick has somewhere for a hook to go.
var target_hookable: bool = false
## Distance (m) from the camera to [member aim_point], or INF when there is none.
var target_distance: float = INF
## Where a press made now would stick (meaningless while [member aim_source] is 0).
var aim_point: Vector3 = Vector3.ZERO
## [enum GrappleAnchor.Source] of this frame's pick: 0 none, 1 the exact aim-ray hit, 2 the
## assist.
var aim_source: int = GrappleAnchor.Source.NONE
## True while a hook is zipping in (see the class description).
var zipping: bool:
	get:
		return _zip[Side.LEFT] or _zip[Side.RIGHT]
## True while this frame's target can be paid for (always, without [member can_pay]).
var target_affordable: bool = true
## What the next paid hook costs (banked points): [member hook_cost] times
## [member hook_price_growth] to the number of paid hooks since the last floor or rail.
var hook_price: int:
	get:
		return roundi(hook_cost * pow(hook_price_growth, _air_hooks))
## Optional: [code](cost: int) -> bool[/code], true when a hook costing that many banked
## points can be paid for. Set by a [ScoreKeeper]; without it hooks are free.
var can_pay: Callable = Callable()
## Optional: [code](cost: int, share: float) -> bool[/code], pays for a hook that stuck;
## false when it was free (the price doesn't grow then).
var pay: Callable = Callable()
## Optional: [code](from: Vector3, to: Vector3, hit: Dictionary) -> Dictionary[/code] that
## carries the exact aim ray on (through an open portal), returning {position, normal,
## collider} or {}. Set by the level.
var hook_tracer: Callable = Callable()
## Hands the skater to the grind on a rail hook (see Rail hooks):
## [code]func(rail: GrindRail, way: Vector3, speed: float) -> bool[/code], true when the grind
## took it. Unset, rail hooks zip and swing like any hook.
var rail_catch: Callable = Callable()
## Optional: [code](from: Vector3, to: Vector3, hit: Dictionary) -> bool[/code], true when
## the ray goes into an open portal's opening before [param hit]: this world's geometry seen
## through an opening is never hooked. Set by the level.
var hook_gate: Callable = Callable()
## True while the left hook is stuck.
var left_attached: bool:
	get:
		return _ropes[Side.LEFT].attached
## True while the right hook is stuck.
var right_attached: bool:
	get:
		return _ropes[Side.RIGHT].attached
## Where the left hook is stuck (meaningless while not attached).
var left_anchor: Vector3:
	get:
		return _ropes[Side.LEFT].anchor
## Where the right hook is stuck (meaningless while not attached).
var right_anchor: Vector3:
	get:
		return _ropes[Side.RIGHT].anchor
## Current left line length (m).
var left_length: float:
	get:
		return _ropes[Side.LEFT].length
## Current right line length (m).
var right_length: float:
	get:
		return _ropes[Side.RIGHT].length

var _ropes: Array[GrappleRope] = []
var _lines: Array[MeshInstance3D] = []
var _meshes: Array[ImmediateMesh] = []
var _was_held: Array[bool] = [false, false]
var _fly: Array[float] = [1.0, 1.0]
## Per hook: the ground-safe length its steep rope shortens to (INF: none).
var _ground_length: Array[float] = [INF, INF]
## Per hook: the rope length whose swing bottoms out on the skim line over the floor under its
## anchor (INF: none); a rope in the air reels to it early (Swing V4.11).
var _air_skim_length: Array[float] = [INF, INF]
## Paid hooks stuck since the skater last touched the floor or a rail.
var _air_hooks: int = 0
## Per hook: its stuck time when [method carried_hooks] last reported it (a portal carry
## keeps it).
var _carry_time: Array[float] = [0.0, 0.0]
## Per hook: the failsafe (s after its zip ends) after which it lets go on its own when it
## never swings down and back up.
var _hold_time: Array[float] = [INF, INF]
## Per hook: zipping in; r |v_tan| (m^2/s) round its anchor when its zip began (or last
## hopped); seconds since its zip ended (or it stuck, without one); and how far through its
## swing it is (0 not yet swinging, 1 heading for the point under the anchor, 2 past it,
## 3 rising after that).
var _zip: Array[bool] = [false, false]
## Per hook: zipping up a wall (see Wall zip), the point off the wall it zips H to, and the
## wall's flat normal there.
var _wall_zip: Array[bool] = [false, false]
var _wall_point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _wall_out: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Per hook: the [TrialRing] it zips the rider through (see Ring hooks), or null.
var _ring_zip: Array[TrialRing] = [null, null]
## The ring whose orb this frame's pick is on (null if none), and the ring told it is aimed at.
var _aim_ring: TrialRing = null
var _lit_ring: TrialRing = null
var _zip_moment: Array[float] = [0.0, 0.0]
## Per hook: the rail it pulls the skater onto (see Rail hooks), the point on it, and the
## way along it the grind runs.
var _rail_pull: Array[GrindRail] = [null, null]
var _rail_point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _rail_way: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _swing_time: Array[float] = [0.0, 0.0]
## Per hook: the skater's speed (m/s) on the frame it stuck (the exit cap keeps at least it).
var _entry_speed: Array[float] = [0.0, 0.0]
var _phase: Array[int] = [0, 0]
## Per hook: the length its tug reels the rope to (INF: no tug), and whether it reeled this
## step.
var _tug_to: Array[float] = [INF, INF]
var _tugging: Array[bool] = [false, false]
var _tug_rate: Array[float] = [0.0, 0.0]
## Per hook: true while the floor skim shortened its rope this step.
var _skimming: Array[bool] = [false, false]
## Per hook: the skater's energy (J/kg, plain gravity) when its current skim began.
var _skim_energy: Array[float] = [0.0, 0.0]
## Per hook: true while its air skim reel (Swing V4.11) runs; once begun it reels on every
## step until the rope reaches its skim length (S, the floor, a tug or slack end it).
var _air_reeling: Array[bool] = [false, false]
## Per hook: the air skim reel's rate (m/s) on its last step (it eases in from 0).
var _air_reel_rate: Array[float] = [0.0, 0.0]
## Per hook: stuck in the air (not from the floor). Only such a rope takes in slack for the
## air skim: a hop under a hook stuck from the floor keeps its rope's length.
var _air_stuck: Array[bool] = [false, false]
## Per hook: seconds its rope has been slack in a row.
var _slack_time: Array[float] = [0.0, 0.0]
var _carry_phase: Array[int] = [0, 0]
var _carry_zip: Array[bool] = [false, false]
var _carry_entry: Array[float] = [0.0, 0.0]
## Per hook: how near (m) its zip pulls before it turns into a swing ([member swing_length],
## or [constant PORTAL_ZIP_END] for a hook stuck through a portal).
var _zip_end: Array[float] = [25.0, 25.0]
var _carry_swing: Array[float] = [0.0, 0.0]
## Per hook: seconds since it stuck.
var _stuck_time: Array[float] = [0.0, 0.0]
## The hook stuck last (the one the pump and steering act on).
var _last_side: int = Side.LEFT
## Physics frame the first of a stuck pair was let go of in the air (-1: none waiting).
var _pair_let_go_frame: int = -1
## True while both ropes held the skater on the last two-rope step.
var _pair_taut: bool = false
## The pick's normal (for the ground probe) and whether a tracer carried it.
var _aim_normal: Vector3 = Vector3.UP
var _aim_traced: bool = false
## Per hook: stuck on something seen through an open portal (its anchor is in the world
## beyond; only such a hook is carried through, see [method carried_hooks]).
var _traced: Array[bool] = [false, false]
## True while [signal hook_attached] is for a hook carried through a portal (not a new one).
var carrying: bool = false
## Physics frames since the last full pick (see [method _tick_target]).
var _target_age: int = TARGET_REFRESH_FRAMES
var _skater: CharacterBody3D = null
## The physics frame this last ticked on.
var _last_tick: int = -2
## Whether the skater was on the floor last tick, and hooked in the air then.
var _was_on_floor: bool = true
var _hooked_in_air: bool = false
## Per hook button: pressed while input was off, so not a press until let go.
var _swallowed: Array[bool] = [false, false]
var _rig: SkaterRig = null
var _cursor: Vector2 = Vector2.ZERO
var _cursor_known: bool = false


func _init() -> void:
	for side: int in SIDES:
		_ropes.append(GrappleRope.new())
	enabled = false
	unlock_id = UNLOCK_ID


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = line_color
	var edge := ShaderMaterial.new()
	edge.shader = EDGE_SHADER
	edge.set_shader_parameter("edge_color", line_edge_color)
	edge.set_shader_parameter("edge_pixels", line_edge_pixels)
	material.next_pass = edge
	for line_name in LINE_NAMES:
		var mesh := ImmediateMesh.new()
		var line := MeshInstance3D.new()
		line.name = line_name
		line.mesh = mesh
		line.material_override = material
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.top_level = true
		line.visible = false
		add_child(line)
		_lines.append(line)
		_meshes.append(mesh)


func _input(event: InputEvent) -> void:
	# A hook button pressed while input is off (the click that closes a dialogue) is not a
	# press: it is swallowed until that button is let go.
	if not input_enabled:
		for side: int in SIDES:
			if event.is_action_pressed(ACTIONS[side]):
				_swallowed[side] = true
	var motion := event as InputEventMouseMotion
	if motion != null:
		_cursor = motion.position
		_cursor_known = true


func _process(delta: float) -> void:
	for side: int in SIDES:
		_fly[side] = minf(_fly[side] + delta / maxf(hook_fly_time, 0.001), 1.0)
	_draw_lines()


func physics_tick(skater: CharacterBody3D, delta: float) -> void:
	_bind(skater)
	var frame := Engine.get_physics_frames()
	if frame - _last_tick > 1:
		# Not ticked last frame (frozen, a cutscene, a dialogue): a button already down now
		# was pressed while this was away, so it isn't a fresh press.
		for side: int in SIDES:
			_was_held[side] = Input.is_action_pressed(ACTIONS[side])
	_last_tick = frame
	if not input_enabled:
		release_all()
		# Buttons still count as held while input is off, so the click that hands control back
		# (closing a dialogue, say) is not a fresh press: a hook needs the button let go first.
		for side: int in SIDES:
			_was_held[side] = Input.is_action_pressed(ACTIONS[side])
		_clear_target()
		_feed_rocket(skater)
		return
	if _touches_skating(skater):
		_air_hooks = 0
	var on_floor := skater.is_on_floor()
	if on_floor and not _was_on_floor and _hooked_in_air and is_active() \
			and not Input.is_action_pressed(&"move_backward"):
		# Came down onto the floor on a rope (a dive the skim couldn't turn): the hooks let go
		# and the skater rolls on, never dragged along the floor by them. Holding S keeps
		# them (landing on purpose).
		release_all()
	_was_on_floor = on_floor
	_hooked_in_air = is_active() and not on_floor
	var held: Array[bool] = []
	var pressing := false
	for side: int in SIDES:
		var down := Input.is_action_pressed(ACTIONS[side])
		if not down:
			_swallowed[side] = false
		held.append(down and not _swallowed[side])
		pressing = pressing or (held[side] and not _was_held[side])
	_tick_target(skater, pressing)
	# Letting go first (a let-go swing may boost), then fresh presses.
	for side: int in SIDES:
		if not held[side] or _swing_done(skater, side):
			_let_go(skater, side)
	for side: int in SIDES:
		if held[side] and not _was_held[side]:
			_press(skater, side)
	_was_held = held
	_step(skater, delta)
	_feed_rocket(skater)
	# Sampled after this tick's presses too: a hook stuck on the frame before touchdown counts.
	_hooked_in_air = is_active() and not skater.is_on_floor()


## True while the skater's rocket boost is burning.
func _boosting(skater: CharacterBody3D) -> bool:
	var host := skater as Skater
	return host != null and host.rocket_boost != null and host.rocket_boost.enabled \
			and host.rocket_boost.boosting


## Tells the rocket boost which way the rope runs (so it pushes along the swing), and while
## it burns raises each stuck hook's exit cap to the speed reached (up to boost_exit_cap).
func _feed_rocket(skater: CharacterBody3D) -> void:
	var host := skater as Skater
	if host == null or host.rocket_boost == null:
		return
	var outward := Vector3.ZERO
	var side := _last_side if _ropes[_last_side].attached \
		else (Side.RIGHT if _last_side == Side.LEFT else Side.LEFT)
	if _ropes[side].attached and not _zip[side] and not skater.is_on_floor():
		var offset := _hand(skater) - _ropes[side].anchor
		if not offset.is_zero_approx():
			outward = offset.normalized()
	host.rocket_boost.rope_outward = outward
	if not _boosting(skater):
		return
	var speed := minf(skater.velocity.length(), boost_exit_cap)
	for each: int in SIDES:
		if _ropes[each].attached:
			_entry_speed[each] = maxf(_entry_speed[each], speed)


## True when the hook on [param side] has made its swing: it swung toward the point under
## its anchor, past it and up again, and has now stopped rising (the top of the upswing), or
## its failsafe time ran out. Advances the swing's phase (held still while skimming).
func _swing_done(skater: CharacterBody3D, side: int) -> bool:
	var rope_on_side := _ropes[side]
	if not rope_on_side.attached or _zip[side] or not auto_unhook:
		return false
	if _swing_time[side] >= _hold_time[side]:
		return true
	if not rope_on_side.is_taut():
		# A lone rope that stays slack in the air isn't holding the skater: after a moment it
		# lets go (no flying on a loose rope until the failsafe). Not one of two ropes (the
		# other holds), nor while S is held (landing on purpose).
		var other := _ropes[Side.RIGHT if side == Side.LEFT else Side.LEFT]
		if other.attached or skater.is_on_floor() or not slack_let_go \
				or Input.is_action_pressed(&"move_backward"):
			_slack_time[side] = 0.0
			return false
		_slack_time[side] += get_physics_process_delta_time()
		return _slack_time[side] >= SLACK_LET_GO
	_slack_time[side] = 0.0
	if _skimming[side]:
		# Skimming the floor: the swing's phase waits, the bottom isn't passed yet.
		return false
	var velocity := skater.velocity
	var offset := _hand(skater) - rope_on_side.anchor
	# Toward or away from the point under the anchor, along the ground.
	var closing := Vector2(offset.x, offset.z).dot(Vector2(velocity.x, velocity.z))
	if _phase[side] == 0 and closing < 0.0 and velocity.length() >= MOVING:
		_phase[side] = 1
	elif _phase[side] == 1 and closing > 0.0:
		_phase[side] = 2
	elif _phase[side] == 2 and velocity.y > TOP_RISE:
		_phase[side] = 3
	elif _phase[side] == 3 and velocity.y <= 0.0:
		return release_at_swing_top
	if _phase[side] >= 2 and _boosting(skater) and velocity.y > 0.0 \
			and velocity.y >= velocity.length() * sin(deg_to_rad(boost_release_pitch)):
		# A boosted swing would loop over its anchor and stall at the top; it flings off on the
		# way up instead, with the speed the boost built (with or without the top release).
		return true
	return false


## True while [param skater] is on the floor or grinding (the hook price starts over).
func _touches_skating(skater: CharacterBody3D) -> bool:
	if skater.is_on_floor():
		return true
	var host := skater as Skater
	return host != null and host.grind_ability != null and host.grind_ability.is_active()


func update_aim(view_forward: Vector3, _facing: Vector3) -> void:
	aim_forward = view_forward


func is_active() -> bool:
	return left_attached or right_attached


## The rope of the hook on [param side].
func rope(side: int) -> GrappleRope:
	return _ropes[side]


## Lets go of the hook on [param side], if it is stuck (no boost).
func release(side: int) -> void:
	var rope_on_side := _ropes[side]
	if not rope_on_side.attached:
		return
	if _skater != null:
		# Every way off a rope (button, top of the swing, landing, a swap, input off) leaves at
		# most max(exit_speed_cap, the speed this hook stuck at): more comes from skating.
		var most := maxf(exit_speed_cap, _entry_speed[side])
		var speed := _skater.velocity.length()
		if speed > most:
			_skater.velocity *= most / speed
	rope_on_side.release()
	_zip[side] = false
	_wall_zip[side] = false
	_rail_pull[side] = null
	_ring_zip[side] = null
	if side < _lines.size():
		_lines[side].visible = false
	hook_released.emit(side)
	if not is_active():
		deactivated.emit()


## A dash while hooked (the [ShiftPhase] calls it instead of its own burst): adds
## [param amount] m/s to the swing along [param direction] with its part along the rope
## taken out, so the rope keeps holding and the swing goes faster; when the dash points
## along the rope it goes along the travel instead. Each stuck hook's exit cap rises to the
## new speed, so letting go keeps what the dash added.
func add_swing_speed(skater: CharacterBody3D, direction: Vector3, amount: float) -> void:
	if not is_active():
		return
	var side := _last_side if _ropes[_last_side].attached \
		else (Side.RIGHT if _last_side == Side.LEFT else Side.LEFT)
	var outward := _hand(skater) - _ropes[side].anchor
	outward = outward.normalized() if not outward.is_zero_approx() else Vector3.UP
	var along := direction - outward * direction.dot(outward)
	if along.length() < 0.3:
		along = skater.velocity - outward * skater.velocity.dot(outward)
	if along.is_zero_approx():
		along = direction
	skater.velocity += along.normalized() * amount
	for each: int in SIDES:
		if _ropes[each].attached:
			_entry_speed[each] = maxf(_entry_speed[each], skater.velocity.length())


## Seconds (after its zip ends, or it sticks) after which the hook on [param side] lets go
## on its own: [member rope_time]; with [member release_at_swing_top] on, the failsafe for a
## hook that never swings down and back up, one pendulum period 2 PI sqrt(L / g), never
## under [member rope_time].
func hook_rope_time(side: int) -> float:
	return _hold_time[side]


## Lets go of both hooks (no boost).
func release_all() -> void:
	for side: int in range(_ropes.size()):
		release(side)


## {side, anchor, length, zipping, stuck, swing, phase, entry} for each stuck hook (a portal
## carries them across, see [method take_carried_hook]).
func carried_hooks() -> Array[Dictionary]:
	var hooks: Array[Dictionary] = []
	for side: int in SIDES:
		var rope_on_side := _ropes[side]
		if rope_on_side.attached:
			_carry_time[side] = _stuck_time[side]
			_carry_phase[side] = _phase[side]
			_carry_zip[side] = _zip[side]
			_carry_entry[side] = _entry_speed[side]
			_carry_swing[side] = _swing_time[side]
			hooks.append({"side": side, "anchor": rope_on_side.anchor,
					"length": rope_on_side.length, "zipping": _zip[side],
					"stuck": _stuck_time[side], "swing": _swing_time[side],
					"phase": _phase[side], "entry": _entry_speed[side],
					"traced": _traced[side]})
	return hooks


## Attaches the hook on [param side] at [param anchor] with a line of [param length], as if
## it had just stuck (a hook carried through a portal): the line is drawn fully out and
## [signal hook_attached] is emitted. [param state] is that hook's entry from
## [method carried_hooks] (zipping, stuck, swing, phase, entry): it zips on, its clock and
## swing run on and it is not paid for again (without it, what this ability last reported).
func take_carried_hook(side: int, anchor: Vector3, length: float,
		skater: CharacterBody3D, state: Dictionary = {}) -> void:
	_bind(skater)
	var was_active := is_active()
	_attach(skater, side, anchor, Vector3.UP, false, true)
	_ropes[side].set_length(length)
	# The same hook, carried: a zip goes on (a portal hook zips all the way through, then as
	# any zip in its new world), and its clock and swing go on where they were.
	_zip[side] = bool(state.get("zipping", _carry_zip[side]))
	_zip_end[side] = swing_length
	_wall_zip[side] = false
	_ring_zip[side] = null
	_zip_moment[side] = _moment(_hand(skater), anchor, skater.velocity)
	_entry_speed[side] = float(state.get("entry", _carry_entry[side]))
	_set_hold_time(skater, side)
	_stuck_time[side] = float(state.get("stuck", _carry_time[side]))
	_swing_time[side] = float(state.get("swing", _carry_swing[side]))
	_phase[side] = int(state.get("phase", _carry_phase[side]))
	_fly[side] = 1.0
	# Its button is (still) held: no fresh press next frame.
	_was_held[side] = true
	carrying = true
	hook_attached.emit(side, anchor)
	carrying = false
	if not was_active:
		activated.emit()


func _on_disabled() -> void:
	release_all()
	var host := _skater as Skater
	if host != null and host.rocket_boost != null:
		host.rocket_boost.rope_outward = Vector3.ZERO
	_was_held = [false, false]
	_clear_target()


## No pick this frame: nothing for a press to take, nothing for the HUD to mark.
func _clear_target() -> void:
	target_hookable = false
	target_distance = INF
	aim_source = GrappleAnchor.Source.NONE
	_aim_ring = null
	_light_ring()
	# The next frame that needs a target picks it afresh.
	_target_age = TARGET_REFRESH_FRAMES


## This frame's target. A press always gets a full pick on its own frame. Otherwise (the
## HUD's marker) the full pick runs every [constant TARGET_REFRESH_FRAMES] physics frames,
## and the frames between only check the last pick still holds ([method _recheck_target]).
func _tick_target(skater: CharacterBody3D, pressing: bool) -> void:
	target_affordable = _affordable()
	_target_age += 1
	if pressing or _target_age >= TARGET_REFRESH_FRAMES:
		_target_age = 0
		_update_target(skater)
	else:
		_recheck_target(skater)


## Between full picks: the aim pixel follows the cursor, and the last pick's point stays
## the target while it is still within [member max_reach] of H and (unless a tracer carried
## it) in clear line from H (one ray). Otherwise there is no target until the next full
## pick.
func _recheck_target(skater: CharacterBody3D) -> void:
	_update_aim_pixel(skater)
	if not target_hookable:
		return
	var hand := _hand(skater)
	var still := aim_point.distance_to(hand) <= max_reach
	if still and not _aim_traced:
		var along := aim_point - hand
		if not along.is_zero_approx():
			var past := aim_point + along.normalized() * GrappleAnchor.LINE_PAST
			var query := PhysicsRayQueryParameters3D.create(hand, past, hit_mask,
					[skater.get_rid()])
			var blocker := skater.get_world_3d().direct_space_state.intersect_ray(query)
			still = blocker.is_empty() or (blocker["position"] as Vector3).distance_to(
					aim_point) <= GrappleAnchor.LINE_TOLERANCE \
					or (_aim_ring != null and TrialRing.of_hook_collider(
					blocker.get("collider")) == _aim_ring)
	if still and _aim_ring != null and not _aim_ring.hook_target_live():
		still = false
	if not still:
		target_hookable = false
		target_distance = INF
		aim_source = GrappleAnchor.Source.NONE
		_aim_ring = null
	_light_ring()


## [member aim_screen_point] and [member aim_from_cursor] for this frame.
func _update_aim_pixel(skater: CharacterBody3D) -> void:
	var viewport := skater.get_viewport()
	aim_from_cursor = _cursor_known and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	aim_screen_point = _cursor if aim_from_cursor else viewport.get_visible_rect().size * 0.5


func _bind(skater: CharacterBody3D) -> void:
	if skater == _skater:
		return
	_skater = skater
	var host := skater as Skater
	_rig = host.rig if host != null else null


# --- aim ----------------------------------------------------------------------------------

## This frame's pick (once per physics frame; the HUD and a press share it).
func _update_target(skater: CharacterBody3D) -> void:
	var camera := skater.get_viewport().get_camera_3d()
	_update_aim_pixel(skater)
	var hand := _hand(skater)
	var origin := hand
	var direction := _aim_forward()
	var flat_forward := direction
	if camera != null:
		origin = camera.project_ray_origin(aim_screen_point)
		direction = camera.project_ray_normal(aim_screen_point)
		flat_forward = -camera.global_basis.z
	flat_forward.y = 0.0
	flat_forward = flat_forward.normalized() if not flat_forward.is_zero_approx() \
			else Vector3.FORWARD
	var params := pick_params(skater)
	if hook_tracer.is_valid():
		params["tracer"] = hook_tracer
	if hook_gate.is_valid():
		params["gate"] = hook_gate
	var picked := GrappleAnchor.pick(skater.get_world_3d().direct_space_state, hand, origin,
			direction, flat_forward, params)
	aim_source = int(picked["source"])
	target_hookable = aim_source != GrappleAnchor.Source.NONE
	aim_point = picked["point"] as Vector3
	_aim_normal = picked["normal"] as Vector3
	_aim_traced = bool(picked["traced"])
	_aim_ring = TrialRing.of_hook_collider(picked["collider"]) if target_hookable else null
	if _aim_ring == null and hook_rings:
		var magnet := _ring_magnet(skater, hand, origin, direction)
		if magnet != null:
			_aim_ring = magnet
			target_hookable = true
			aim_source = GrappleAnchor.Source.ASSIST
			_aim_normal = Vector3.UP
			_aim_traced = false
	if _aim_ring != null and hook_rings:
		# The orb's body is bigger than the orb: the hook goes to the ring's very middle.
		aim_point = _aim_ring.hook_point()
	target_distance = origin.distance_to(aim_point) if target_hookable else INF
	_light_ring()


## The shown ring whose orb lies nearest the aim ray from [param origin] along
## [param direction], within [member ring_assist_deg], in reach of [param hand] and in clear
## line from it (see the ring magnet); null if none.
func _ring_magnet(skater: CharacterBody3D, hand: Vector3, origin: Vector3,
		direction: Vector3) -> TrialRing:
	if ring_assist_deg <= 0.0:
		return null
	var best: TrialRing = null
	var best_angle := deg_to_rad(ring_assist_deg)
	var space := skater.get_world_3d().direct_space_state
	for node: Node in skater.get_tree().get_nodes_in_group(TrialRing.GROUP):
		var ring := node as TrialRing
		if ring == null or not ring.hook_target_live():
			continue
		var middle := ring.hook_point()
		var angle := direction.angle_to(middle - origin)
		if angle > best_angle or middle.distance_to(hand) > max_reach:
			continue
		var query := PhysicsRayQueryParameters3D.create(hand, middle, hit_mask,
				[skater.get_rid()])
		var blocker := space.intersect_ray(query)
		if not blocker.is_empty() and TrialRing.of_hook_collider(blocker.get("collider")) != ring:
			continue
		best = ring
		best_angle = angle
	return best


## Tells the ring whose orb is the target (only it) that the crosshair is on it.
func _light_ring() -> void:
	var want := _aim_ring if target_hookable else null
	if want == _lit_ring:
		return
	if _lit_ring != null and is_instance_valid(_lit_ring):
		_lit_ring.aimed = false
	_lit_ring = want
	if _lit_ring != null:
		_lit_ring.aimed = true


## The tuning [GrappleAnchor.pick] takes, for [param skater].
func pick_params(skater: CharacterBody3D) -> Dictionary:
	return {
		"exclude": [skater.get_rid()],
		"max_reach": max_reach,
		"assist_half_angle": assist_half_angle,
		"ground_clearance": ground_clearance,
		"ground_probe_depth": ground_probe_depth,
		"min_rope_length": min_rope_length,
		"hit_mask": hit_mask,
	}


## A fresh press on [param side]: sticks at this frame's pick, or misses.
func _press(skater: CharacterBody3D, side: int) -> void:
	hook_fired.emit(side)
	if not target_hookable:
		hook_missed.emit(side)
		return
	# Checked and paid press by press: a second press on the same frame pays the next price.
	if not _affordable():
		hook_refused.emit(side)
		return
	var price := hook_price
	var was_active := is_active()
	_attach(skater, side, aim_point, _aim_normal, _aim_traced, false,
			_aim_ring if hook_rings else null)
	# A free hook (the level's first few) doesn't raise the price.
	var charged := true
	if pay.is_valid():
		charged = bool(pay.call(price, hook_combo_share))
	if charged:
		_air_hooks += 1
	_fly[side] = 0.0 if hook_fly_time > 0.0 else 1.0
	hook_attached.emit(side, aim_point)
	if not was_active:
		activated.emit()
	elif _ropes[Side.LEFT].attached and _ropes[Side.RIGHT].attached \
			and not skater.is_on_floor():
		_double_kick(skater)


## The second of two hooks stuck in the air: a kick along the travel and up, which the exit
## cap keeps when the rider lets go (see [member double_hook_kick]).
func _double_kick(skater: CharacterBody3D) -> void:
	var velocity := skater.velocity
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 2.0:
		var middle := (_ropes[Side.LEFT].anchor + _ropes[Side.RIGHT].anchor) * 0.5 \
				- _hand(skater)
		flat = Vector3(middle.x, 0.0, middle.z)
	if flat.is_zero_approx():
		flat = -skater.global_basis.z
	skater.velocity = velocity + flat.normalized() * double_hook_kick \
			+ Vector3.UP * double_hook_lift
	var speed := skater.velocity.length()
	for each: int in SIDES:
		_entry_speed[each] = maxf(_entry_speed[each], minf(speed, boost_exit_cap))
	double_hooked.emit(speed)


## True when the next hook can be paid for (always, without [member can_pay]).
func _affordable() -> bool:
	return not can_pay.is_valid() or bool(can_pay.call(hook_price))


## The button on [param side] is up: its hook lets go, with the release boost when the swing
## earns it.
func _let_go(skater: CharacterBody3D, side: int) -> void:
	if not _ropes[side].attached:
		return
	var other := _ropes[Side.RIGHT if side == Side.LEFT else Side.LEFT]
	var frame := Engine.get_physics_frames()
	var airborne := not skater.is_on_floor()
	if other.attached:
		# The first of a pair let go: the second within the window is the slingshot.
		_pair_let_go_frame = frame if airborne else -1
		release(side)
		return
	var window := roundi(slingshot_window * Engine.physics_ticks_per_second)
	if _pair_let_go_frame >= 0 and frame - _pair_let_go_frame <= window and airborne:
		_pair_let_go_frame = -1
		var velocity := skater.velocity
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		if flat.is_zero_approx():
			flat = -skater.global_basis.z
		_entry_speed[side] = maxf(_entry_speed[side], minf(velocity.length()
				+ slingshot_boost + slingshot_lift, boost_exit_cap))
		skater.velocity = velocity + flat.normalized() * slingshot_boost \
				+ Vector3.UP * slingshot_lift
		slingshot_launched.emit(skater.velocity.length())
		release(side)
		return
	_pair_let_go_frame = -1
	if _earns_boost(skater, side):
		var velocity := skater.velocity
		var flat := Vector3(velocity.x, 0.0, velocity.z).normalized()
		var pitch := rad_to_deg(asin(clampf(velocity.normalized().y, -1.0, 1.0)))
		var perfect := pitch >= perfect_min_pitch and pitch <= perfect_max_pitch
		var scale := perfect_boost_scale if perfect else 1.0
		skater.velocity = velocity + flat * release_boost * scale \
				+ Vector3.UP * release_lift * scale
		release_timed.emit(perfect)
		swing_boosted.emit(skater.velocity.length())
	release(side)


## True when letting go of [param side] now boosts: a lone, taut, settled swing in the air,
## rising on the forward part of its arc.
func _earns_boost(skater: CharacterBody3D, side: int) -> bool:
	var rope_on_side := _ropes[side]
	var other := _ropes[Side.RIGHT if side == Side.LEFT else Side.LEFT]
	if other.attached or _zip[side] or not rope_on_side.is_taut() or skater.is_on_floor():
		return false
	if _stuck_time[side] < boost_min_time:
		return false
	var velocity := skater.velocity
	if velocity.length() < MOVING:
		return false
	var pitch := rad_to_deg(asin(clampf(velocity.normalized().y, -1.0, 1.0)))
	return pitch >= boost_min_pitch and pitch <= boost_max_pitch


## Sticks the hook on [param side] at [param point] (hit normal [param normal]) and works out
## its ground-safe length.
func _attach(skater: CharacterBody3D, side: int, point: Vector3, normal: Vector3,
		traced: bool = false, carried: bool = false, ring: TrialRing = null) -> void:
	var rope_on_side := _ropes[side]
	_apply_rope_tuning(rope_on_side)
	var hand := _hand(skater)
	rope_on_side.attach(point, hand)
	_traced[side] = traced
	_stuck_time[side] = 0.0
	_swing_time[side] = 0.0
	# A hook taken while another holds can't launder that rope's speed: its entry speed is
	# never above what the other may hand out.
	var other_side := Side.RIGHT if side == Side.LEFT else Side.LEFT
	var inherited := INF
	if _ropes[other_side].attached:
		inherited = maxf(exit_speed_cap, _entry_speed[other_side])
	_entry_speed[side] = minf(skater.velocity.length(), inherited)
	_phase[side] = 0
	_skimming[side] = false
	_skim_energy[side] = 0.0
	_air_reeling[side] = false
	_air_reel_rate[side] = 0.0
	_air_stuck[side] = not skater.is_on_floor()
	_tugging[side] = false
	_tug_rate[side] = 0.0
	_slack_time[side] = 0.0
	_set_hold_time(skater, side)
	_last_side = side
	_pair_taut = false
	_tug_to[side] = INF
	_ground_length[side] = _ground_safe_length(skater, point, normal, hand)
	_air_skim_length[side] = INF
	if point.y > hand.y:
		var params := pick_params(skater)
		params["ground_clearance"] = fire_height + skim_height
		_air_skim_length[side] = GrappleAnchor.ground_length(
				skater.get_world_3d().direct_space_state, point, normal, params)
	if carried:
		# A hook carried through a portal: its zip state is the caller's (it goes on as it was).
		return
	# Falling onto a hook swings on it: only a hook stuck from the floor or while rising zips.
	var falling := not skater.is_on_floor() and skater.velocity.y < -fall_zip_speed
	# A hook stuck through an open portal always zips, all the way through the opening (a
	# swing on it would carry the skater into the empty space behind the portal).
	_zip[side] = traced or (point.distance_to(hand) > swing_length and not falling)
	_zip_end[side] = PORTAL_ZIP_END if traced else swing_length
	_wall_zip[side] = not traced and _is_wall_hook(point, normal, hand)
	if _wall_zip[side]:
		# Up a wall: always a zip, to just off the wall in front of the anchor, then a pop.
		_zip[side] = true
		_wall_out[side] = Vector3(normal.x, 0.0, normal.z).normalized()
		_wall_point[side] = point + _wall_out[side] * wall_standoff
	_rail_pull[side] = null
	var hooked_rail := _rail_hit(point) if not traced else null
	if hooked_rail != null:
		# On a grind rail: a straight pull onto it, then the grind (see Rail hooks).
		_zip[side] = true
		_wall_zip[side] = false
		_rail_pull[side] = hooked_rail
		_rail_point[side] = hooked_rail.position_at(hooked_rail.closest_offset(point))
		_rail_way[side] = _rail_direction(skater, hooked_rail, _rail_point[side])
	_ring_zip[side] = ring
	if ring != null:
		# Through a ring: always a straight zip, falling or not, near or far.
		_zip[side] = true
		_wall_zip[side] = false
		_rail_pull[side] = null
	# A hook that swings straight away first gives a tiny zip: its rope reels in a little.
	# Only up, and only in the air: never a pull down, never a drag along the floor.
	var tugs := not _zip[side] and point.y > hand.y and not skater.is_on_floor()
	_tug_to[side] = maxf(rope_on_side.length - tug_length, min_rope_length) if tugs else INF
	_zip_moment[side] = _moment(hand, point, skater.velocity)
	var other := Side.RIGHT if side == Side.LEFT else Side.LEFT
	if _zip[side]:
		# A fresh hook that zips swaps webs: the other lets go.
		release(other)
	else:
		# A fresh near hook ends the other's zip: that rope keeps the length it has and its
		# swing starts.
		if _zip[other]:
			_zip[other] = false
			_set_hold_time(skater, other)


## True when a hook stuck at [param point] with hit normal [param normal] is in a steep wall
## above [param hand] (see Wall zip in the class notes).
func _is_wall_hook(point: Vector3, normal: Vector3, hand: Vector3) -> bool:
	if not wall_zip or point.y <= hand.y:
		return false
	var flat := Vector2(normal.x, normal.z).length()
	return flat > 0.0001 and absf(normal.y) <= wall_max_normal_y


## The ground-safe length of a rope from [param hand] to [param point] (hit normal
## [param normal]): INF unless it is steep.
func _ground_safe_length(skater: CharacterBody3D, point: Vector3, normal: Vector3,
		hand: Vector3) -> float:
	var to_anchor := point - hand
	var steep := to_anchor.length() > 0.0 \
			and asin(clampf(to_anchor.normalized().y, -1.0, 1.0)) \
			>= deg_to_rad(ground_lift_min_pitch)
	if not steep:
		return INF
	return GrappleAnchor.ground_length(skater.get_world_3d().direct_space_state, point,
			normal, pick_params(skater))


# --- motion -------------------------------------------------------------------------------

## The tug of the hook on [param side]: its rope reels in toward its tug length at
## [member tug_speed] after it sticks, then the tug is done.
func _tug(side: int, delta: float) -> void:
	var rope_on_side := _ropes[side]
	if _skater != null and _skater.is_on_floor():
		# Touched down mid-tug: the tug is over (it is a lift in the air, never a floor drag).
		_tug_to[side] = INF
	_tugging[side] = rope_on_side.length > _tug_to[side]
	if not _tugging[side]:
		_tug_to[side] = INF
		return
	# Eased out: the reel slows to a stop (rate at most sqrt(2 a left)), so it ends with
	# almost no inward speed and the rope stays taut, rather than flinging the skater slack.
	var left := rope_on_side.length - _tug_to[side]
	var rate := minf(tug_speed, sqrt(2.0 * TUG_EASE * left))
	_tug_rate[side] = rate
	rope_on_side.shorten_toward(_tug_to[side], rate, delta)


## The failsafe for the hook on [param side], from its rope's length now.
func _set_hold_time(skater: CharacterBody3D, side: int) -> void:
	var g := maxf(_gravity_of(skater).length(), 0.001)
	_hold_time[side] = maxf(rope_time, TAU * sqrt(_ropes[side].length / g)) \
			if release_at_swing_top else rope_time


func _step(skater: CharacterBody3D, delta: float) -> void:
	if not is_active():
		return
	var gravity := Vector3.ZERO if skater.is_on_floor() else _gravity_of(skater)
	for side: int in SIDES:
		if _ropes[side].attached:
			_stuck_time[side] += delta
			if not _zip[side]:
				_swing_time[side] += delta
				_tug(side, delta)
	var follower := -1
	if _ropes[Side.LEFT].attached and _ropes[Side.RIGHT].attached:
		if not _close_pair():
			_pair_step(skater, gravity, delta)
			return
		# A double tap (see [member pair_merge_distance]): the newest rope swings, the other
		# only follows along at the length it has, so no V forms.
		follower = Side.RIGHT if _last_side == Side.LEFT else Side.LEFT
	_pair_taut = false
	for side: int in SIDES:
		if not _ropes[side].attached:
			continue
		if side == follower:
			var hand := _hand(skater)
			_ropes[side].set_length(hand.distance_to(_ropes[side].anchor))
			_ropes[side].note_point(hand)
			continue
		if _rail_pull[side] != null:
			_rail_pull_step(skater, side, gravity, delta)
		elif _zip[side] and _ring_zip[side] != null:
			_ring_zip_step(skater, side, gravity, delta)
		elif _zip[side] and _wall_zip[side]:
			_wall_zip_step(skater, side, gravity, delta)
		elif _zip[side]:
			_zip_step(skater, side, gravity, delta)
		else:
			_swing(skater, side, gravity, delta)


## Both hooks stuck: the step the skater would make is projected to end
## within both lengths. While both ropes held it on the last step too, its speed is set by
## energy (|v|^2 + 2 g . dp); on a snap it is never more than that nor than the projected step
## itself, so a catch loses speed rather than turning it sideways.
func _pair_step(skater: CharacterBody3D, gravity: Vector3, delta: float) -> void:
	var hand := _hand(skater)
	for rope_on_side in _ropes:
		rope_on_side.note_point(hand)
	var start := _floor_clipped(skater, skater.velocity, gravity, delta)
	var free := hand + (start + gravity * delta) * delta
	var end := free
	for i: int in PAIR_PASSES:
		for rope_on_side in _ropes:
			var off := end - rope_on_side.anchor
			if off.length() > rope_on_side.length:
				end = rope_on_side.anchor + off.normalized() * rope_on_side.length
	if end.distance_to(free) <= PAIR_HELD:
		_pair_taut = false
		return
	# Which ropes hold the step: those the free step would pass, unless taking it back
	# within one of them alone already keeps it within the other.
	var held: Array[GrappleRope] = []
	for rope_on_side in _ropes:
		if free.distance_to(rope_on_side.anchor) > rope_on_side.length:
			held.append(rope_on_side)
	if held.size() == 1:
		var other := _ropes[1 - _ropes.find(held[0])]
		var alone := held[0].anchor + (free - held[0].anchor).normalized() * held[0].length
		if alone.distance_to(other.anchor) > other.length + PAIR_TAUT:
			held = _ropes.duplicate()
	if held.size() == 1:
		# One rope holds and the other stays slack: a lone swing on it (pumped and steered
		# when it is the hook stuck last), but never the ground-safe shortening.
		_pair_taut = false
		var side := _ropes.find(held[0])
		var velocity := held[0].sling_velocity(hand, start, gravity, delta)
		if not held[0].acted:
			velocity = skater.velocity
		if side == _last_side and not skater.is_on_floor() and held[0].is_taut():
			velocity = _steer(skater, held[0], velocity, delta)
		skater.velocity = velocity
		return
	var step := (end - hand) / delta
	var energy := sqrt(maxf(skater.velocity.length_squared() + 2.0 * gravity.dot(end - hand),
			0.0))
	var speed := energy
	if not _pair_taut:
		# A snap onto both ropes keeps only the motion along their circle (the step's
		# velocity with its parts along both ropes taken out), as one rope keeps only its
		# tangential part.
		var along_circle := start + gravity * delta
		var first := (end - held[0].anchor).normalized()
		var second := end - held[1].anchor
		second -= first * second.dot(first)
		along_circle -= first * along_circle.dot(first)
		if second.length() > 0.0001:
			second = second.normalized()
			along_circle -= second * along_circle.dot(second)
		speed = minf(minf(step.length(), energy), along_circle.length())
	_pair_taut = true
	var along := step.normalized() if step.length() >= MOVING else Vector3.ZERO
	skater.velocity = along * speed - gravity * delta


## One zip step: straight at the anchor (gravity held off, the sideways velocity kept), the
## inward speed ramping up; on the step that would reach [member swing_length] the rope
## takes the distance and the speed turns along the swing.
func _zip_step(skater: CharacterBody3D, side: int, gravity: Vector3, delta: float) -> void:
	var rope_on_side := _ropes[side]
	var hand := _hand(skater)
	var offset := hand - rope_on_side.anchor
	var distance := offset.length()
	var outward := offset / distance if distance > 0.0001 else Vector3.UP
	var velocity := skater.velocity
	rope_on_side.set_length(distance)
	rope_on_side.note_point(hand)
	if skater.is_on_floor():
		# Never dragged along the floor: the zip pops the skater up and pulls once airborne.
		skater.velocity.y = maxf(velocity.y, zip_hop)
		_zip_moment[side] = _moment(hand, rope_on_side.anchor, skater.velocity)
		return
	var inward := maxf(-velocity.dot(outward), 0.0)
	var tangential := velocity - outward * velocity.dot(outward)
	var boosting := _boosting(skater)
	var top := boost_zip_speed if boosting else zip_speed
	var speed := inward if inward >= top else minf(inward + zip_accel * delta, top)
	var most := _zip_moment[side] / maxf(distance, 0.0001)
	if tangential.length() > most:
		# Closing in on the anchor spins the sideways speed up as its angular momentum is kept
		# (r |v_tan| stays what it was), never past that: a knock off something on the way
		# can't feed the zip extra speed.
		tangential = tangential.normalized() * most
	if distance - speed * delta > _zip_end[side]:
		skater.velocity = tangential - outward * speed - gravity * delta
		return
	_zip[side] = false
	# The swing (and its failsafe clock) starts now, on the rope's new length.
	_set_hold_time(skater, side)
	var keep := boost_zip_keep if boosting else zip_keep
	var carried := sqrt(tangential.length_squared() + pow(keep * speed, 2.0))
	var along := tangential
	if along.length() < MOVING:
		var forward := _camera_forward(skater)
		along = forward - outward * forward.dot(outward)
	along = along.normalized() if along.length() >= MOVING else Vector3.ZERO
	# Tangent over the step (at its middle), not where it starts: v . (offset + v dt / 2) = 0
	# takes an inward part of |v|^2 dt / (2 d).
	var radial := minf(carried * carried * delta / maxf(2.0 * distance, 0.0001), carried)
	var ending := along * sqrt(carried * carried - radial * radial) - outward * radial
	skater.velocity = ending - gravity * delta


## A wall zip (see Wall zip): H is pulled at [member zip_accel] up to [member zip_speed]
## straight at its point off the wall, gravity held off; on the floor it only hops first, like
## any zip. Within [member wall_zip_end] of the point the hook lets go and the rider pops up
## and out.
func _wall_zip_step(skater: CharacterBody3D, side: int, gravity: Vector3, delta: float) -> void:
	var rope_on_side := _ropes[side]
	var hand := _hand(skater)
	rope_on_side.set_length(hand.distance_to(rope_on_side.anchor))
	rope_on_side.note_point(hand)
	if skater.is_on_floor():
		skater.velocity.y = maxf(skater.velocity.y, zip_hop)
		return
	var to_point := _wall_point[side] - hand
	var distance := to_point.length()
	var toward := to_point / distance if distance > 0.0001 else Vector3.UP
	var closing := maxf(skater.velocity.dot(toward), 0.0)
	var speed := minf(closing + zip_accel * delta, zip_speed)
	if distance - speed * delta > wall_zip_end:
		skater.velocity = toward * speed - gravity * delta
		return
	var out := _wall_out[side]
	release(side)
	var rise := sqrt(2.0 * maxf(gravity.length(), 0.001) * wall_pop_height)
	skater.velocity = Vector3.UP * rise + out * wall_pop_out
	wall_popped.emit(side)


## A ring hook (see Ring hooks): H is pulled straight at the ring's middle, gravity held
## off; on the floor it only hops first. Within [member ring_zip_end] of the middle the hook
## lets go and the rider flies on through.
func _ring_zip_step(skater: CharacterBody3D, side: int, gravity: Vector3, delta: float) -> void:
	var rope_on_side := _ropes[side]
	var hand := _hand(skater)
	rope_on_side.set_length(hand.distance_to(rope_on_side.anchor))
	rope_on_side.note_point(hand)
	var ring := _ring_zip[side]
	if not is_instance_valid(ring):
		release(side)
		return
	if skater.is_on_floor():
		skater.velocity.y = maxf(skater.velocity.y, zip_hop)
		return
	var to_middle := rope_on_side.anchor - hand
	var distance := to_middle.length()
	var toward := to_middle / distance if distance > 0.0001 else skater.velocity.normalized()
	var closing := maxf(skater.velocity.dot(toward), 0.0)
	var top := boost_zip_speed if _boosting(skater) else zip_speed
	var speed := minf(closing + zip_accel * delta, top)
	skater.velocity = toward * speed - gravity * delta
	if distance - speed * delta > ring_zip_end:
		return
	release(side)
	ring_zipped.emit(side, ring)


## A rail hook (see Rail hooks): H is pulled straight at the point
## [member rail_pull_over] m over the rail, gravity held off; on the floor it only hops first.
## Within [member rail_catch_reach] of the rail the grind takes the skater and the hook lets
## go.
func _rail_pull_step(skater: CharacterBody3D, side: int, gravity: Vector3,
		delta: float) -> void:
	var rope_on_side := _ropes[side]
	var hand := _hand(skater)
	rope_on_side.set_length(hand.distance_to(rope_on_side.anchor))
	rope_on_side.note_point(hand)
	var rail := _rail_pull[side]
	if rail == null or not is_instance_valid(rail) or not rail.is_inside_tree():
		release(side)
		return
	if rail.distance_to(skater.global_position) <= rail_catch_reach and rail_catch.is_valid():
		var speed := clampf(_entry_speed[side], rail_entry_speed,
				maxf(exit_speed_cap, _entry_speed[side]))
		var way := _rail_way[side]
		if bool(rail_catch.call(rail, way, speed)):
			# The grind owns the board now: the hook lets go without touching its speed.
			_entry_speed[side] = INF
			release(side)
			return
	if skater.is_on_floor():
		skater.velocity.y = maxf(skater.velocity.y, zip_hop)
		return
	var goal := _rail_point[side] + Vector3.UP * (rail_pull_over + fire_height)
	var to_goal := goal - hand
	var distance := to_goal.length()
	if distance < 0.05:
		skater.velocity = -gravity * delta
		return
	var toward := to_goal / distance
	var closing := maxf(skater.velocity.dot(toward), 0.0)
	var speed := minf(minf(closing + zip_accel * delta, zip_speed), distance / delta)
	skater.velocity = toward * speed - gravity * delta


## True when both hooks are stuck with anchors at most [member pair_merge_distance] m apart
## (a double tap, or both on one point: see [member pair_merge_distance]).
func _close_pair() -> bool:
	return pair_merge_distance > 0.0 and _ropes[Side.LEFT].anchor.distance_to(
			_ropes[Side.RIGHT].anchor) <= pair_merge_distance


## The grind rail whose tube [param point] is on (within [member rail_hit_reach] of the
## tube's surface: the tube hangs its radius below the rail's curve), or null (also with
## [member hook_rails] off).
func _rail_hit(point: Vector3) -> GrindRail:
	if not hook_rails or _skater == null:
		return null
	for node: Node in _skater.get_tree().get_nodes_in_group(GrindRail.GROUP):
		var rail := node as GrindRail
		if rail == null or rail.length() <= 0.0:
			continue
		var radius := rail.rail_thickness * 0.5
		var top := rail.position_at(rail.closest_offset(point))
		var centre := top - rail.global_basis.y.normalized() * radius
		if point.distance_to(centre) <= radius + rail_hit_reach:
			return rail
	return null


## The way along [param rail] at [param at] a grind off a rail hook runs: the skater's way
## (its velocity, else the view) taken along the rail.
func _rail_direction(skater: CharacterBody3D, rail: GrindRail, at: Vector3) -> Vector3:
	var tangent := rail.tangent_at(rail.closest_offset(at))
	var flat := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	if absf(flat.dot(tangent)) < 1.0:
		flat = _camera_forward(skater)
	return tangent if flat.dot(tangent) >= 0.0 else -tangent


## One hook: shortening a steep rope to its ground-safe length, the rope step, then the
## rider's pump and steering (in that order: they act on the point the rope step saw).
func _swing(skater: CharacterBody3D, side: int, gravity: Vector3, delta: float) -> void:
	var rope_on_side := _ropes[side]
	var step_length := rope_on_side.length
	if rope_on_side.length > _ground_length[side]:
		rope_on_side.shorten_toward(_ground_length[side], ground_safe_rate, delta)
	# The ground-safe rule shortened the rope this step: the air skim reel waits for it.
	var ground_safe_on := rope_on_side.length < step_length
	# The skim line under the anchor (H height a swing bottoming out there skims at).
	var line_y := rope_on_side.anchor.y - _air_skim_length[side]
	var host := skater as Skater
	var airborne := host.is_airborne() if host != null else not skater.is_on_floor()
	var holding_s := Input.is_action_pressed(&"move_backward")
	if airborne and _air_stuck[side] and not holding_s and skater.velocity.y < 0.0 \
			and rope_on_side.length > _air_skim_length[side] and not rope_on_side.is_taut():
		# Falling on a slack rope that is still too long: it takes in the slack (S3), no faster
		# than the reel and never past the body, so the rope catches the fall as a swing over
		# the floor. Only length is taken; the skater's own speed is left alone.
		rope_on_side.shorten_toward(maxf(_air_skim_length[side],
				rope_on_side.distance_from(_hand(skater))), skim_reel_speed, delta)
	var reel_left := rope_on_side.length - _air_skim_length[side]
	var reel_on := airborne and reel_left > 0.0 and rope_on_side.is_taut() \
			and not _tugging[side] and not holding_s
	# Coming down on a rope whose swing would bottom out under the skim line starts the reel
	# (after any tug: two reels at once outrun the body); once begun it runs on every step
	# (the reel's own pull turning v.y upward must not stop it, or it pulls only every other
	# step) until the rope reaches its skim length.
	# The reel pulled on the last step (its rate is kept only while it pulls).
	var was_reeling := _air_reel_rate[side] > 0.0
	_air_reeling[side] = reel_on and (_air_reeling[side] or (skater.velocity.y < 0.0
			and _hand(skater).y >= line_y - SKIM_SLACK))
	var air_skim := _air_reeling[side]
	# One shortening at a time: while the ground-safe rule shortens the rope (its own pull,
	# Ground-safe arc), the reel neither pulls nor clamps that pull's energy.
	var reel_pulls := air_skim and not ground_safe_on
	if was_reeling and not reel_pulls:
		# The reel stopped: the inward speed it added was paid for out of the swing, so it
		# turns back into swing speed (same speed, along the swing) rather than being taken
		# back (which would lose it, or carry the skater on inward and slacken the rope).
		var excess := rope_on_side.trim_pull(0.0)
		var turned := skater.velocity \
				+ (_hand(skater) - rope_on_side.anchor).normalized() * excess
		if excess > 0.0 and turned.length() >= MOVING:
			skater.velocity = turned.normalized() * skater.velocity.length()
	if reel_pulls:
		# It reels in early so the swing passes over the floor instead of landing on it: eased
		# in from rest and to a stop (like the tug), and never faster than a share of the
		# skater's own speed, so the pull is paid for out of the swing (see the energy clamp
		# below), never added.
		var rate := minf(minf(skim_reel_speed, sqrt(2.0 * SKIM_REEL_ACCEL * reel_left)),
				SKIM_REEL_SHARE * skater.velocity.length())
		rate = minf(rate, _air_reel_rate[side] + SKIM_REEL_ACCEL * delta)
		_air_reel_rate[side] = rate
		# What the slack take-up took this step counts toward it.
		var taken := (step_length - rope_on_side.length) / delta
		rope_on_side.shorten_toward(_air_skim_length[side], maxf(rate - taken, 0.0), delta)
	else:
		_air_reel_rate[side] = 0.0
	if _skimming[side]:
		# Last step's skim pull lifted the skater onto its line; what is left of it turns into
		# swing speed (same speed, along the swing) instead of carrying the skater on inward,
		# past the rope, or being taken back (which would drop it).
		var excess := rope_on_side.trim_pull(0.0)
		var hand := _hand(skater)
		var turned := skater.velocity + (hand - rope_on_side.anchor).normalized() * excess
		# Same speed, but never more energy than the skater had when the skim began: the
		# skim turns a fall into swing speed, it never adds any.
		var speed := minf(skater.velocity.length(),
				sqrt(maxf(2.0 * (_skim_energy[side] + gravity.dot(hand)), 0.0)))
		if excess > 0.0 and turned.length() >= MOVING:
			skater.velocity = turned.normalized() * speed
	var skim := _skim_length(skater, rope_on_side, gravity, delta)
	if skim < rope_on_side.length and not _skimming[side]:
		# Energy (per kg) as the skim begins: the most it may hand back as swing speed.
		_skim_energy[side] = 0.5 * skater.velocity.length_squared() \
				- gravity.dot(_hand(skater))
	_skimming[side] = skim < rope_on_side.length
	if _skimming[side]:
		rope_on_side.shorten_toward(skim, (rope_on_side.length - skim) / delta, delta)
	# The rope judges the step the floor lets the skater make: a landing is the floor's to
	# stop, not the rope going taut (which would swing it toward the anchor).
	var landing := _floor_clipped(skater, skater.velocity, gravity, delta)
	var velocity := rope_on_side.sling_velocity(_hand(skater), landing, gravity, delta)
	if not rope_on_side.acted:
		velocity = skater.velocity
	if reel_pulls and rope_on_side.acted:
		velocity = _reel_energy_clamp(skater, rope_on_side, velocity, gravity, delta)
	if _tugging[side] and not _skimming[side]:
		# The tug's pull follows its eased reel: the body slows with it and never outruns the
		# rope (which would leave it slack, then drop it).
		var excess := rope_on_side.trim_pull(_tug_rate[side])
		if excess > 0.0:
			velocity += (_hand(skater) - rope_on_side.anchor).normalized() * excess
	if not skater.is_on_floor() and rope_on_side.is_taut():
		if side == _last_side:
			velocity = _steer(skater, rope_on_side, velocity, delta)
		velocity = _downswing(velocity, gravity, delta)
	skater.velocity = velocity


## [param velocity] (before gravity's step) for an air skim reel step, with no more energy
## than the skater brought into the step plus gravity's work over it: the reel's inward
## (radial) part is kept, so the rope still shortens evenly, and the swing's tangential part
## gives up what the reel's lift costs.
func _reel_energy_clamp(skater: CharacterBody3D, rope_on_side: GrappleRope,
		velocity: Vector3, gravity: Vector3, delta: float) -> Vector3:
	var end := velocity + gravity * delta
	var given_sq := skater.velocity.length_squared()
	if end.length_squared() <= given_sq + 2.0 * gravity.dot(end * delta):
		return velocity
	var outward := (_hand(skater) - rope_on_side.anchor).normalized()
	var radial := outward * end.dot(outward)
	var tangential := end - radial
	if tangential.length() < MOVING:
		return velocity
	var along := tangential.normalized()
	# Gravity's work depends on where the step ends, so the tangential speed is found by a
	# few fixed-point passes (as GrappleRope's own energy step does).
	var swing := tangential.length()
	for _pass: int in GrappleRope.ENERGY_PASSES:
		var allowed_sq := given_sq + 2.0 * gravity.dot((radial + along * swing) * delta)
		swing = minf(sqrt(maxf(allowed_sq - radial.length_squared(), 0.0)),
				tangential.length())
	return radial + along * swing - gravity * delta


## The rope length that keeps the board [member skim_height] over the floor at the end of
## this step, or INF when no skim is needed: a taut rope to an anchor above H, in the air,
## whose step would end lower than that over the rideable floor below it. Holding S lets the
## skater land instead.
func _skim_length(skater: CharacterBody3D, rope_on_side: GrappleRope, gravity: Vector3,
		delta: float) -> float:
	if skater.is_on_floor() or Input.is_action_pressed(&"move_backward"):
		return INF
	var hand := _hand(skater)
	if rope_on_side.anchor.y <= hand.y or not rope_on_side.is_taut() \
			or skater.velocity.y > MOVING:
		return INF
	var next := hand + (skater.velocity + gravity * delta) * delta
	var lowest_reach := fire_height + skim_height
	var query := PhysicsRayQueryParameters3D.create(Vector3(next.x, hand.y, next.z),
			Vector3(next.x, next.y - lowest_reach - 1.0, next.z), skater.collision_mask,
			[skater.get_rid()])
	var hit := skater.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit["normal"] as Vector3).y < FLOOR_NORMAL_Y:
		return INF
	var lowest := (hit["position"] as Vector3).y + lowest_reach
	if hand.y < lowest - SKIM_SLACK:
		# Already under the line (just off the floor): the skim only stops a swing coming
		# down from crossing it, it never yanks the skater up to it.
		return INF
	# Where the rope will hold the step: on its sphere, along the line from the anchor.
	var along := (next - rope_on_side.anchor).normalized()
	var held := rope_on_side.anchor + along * minf(rope_on_side.length,
			rope_on_side.anchor.distance_to(next))
	if held.y >= lowest or along.y >= -0.01:
		return INF
	# The length that ends that line at the skim height.
	return (lowest - rope_on_side.anchor.y) / along.y


## [param velocity] with the downswing's extra pull: while it heads down, gravity's pull
## along it counts [member downswing_gain] times.
func _downswing(velocity: Vector3, gravity: Vector3, delta: float) -> Vector3:
	if velocity.y >= 0.0 or velocity.length() < MOVING:
		return velocity
	var along := velocity.normalized()
	return velocity + along * (downswing_gain - 1.0) * maxf(gravity.dot(along), 0.0) * delta


## The rider's input on a taut swing: W/S pump or brake along the direction of travel, A/D
## turn the velocity about the rope's axis (its speed kept); a [Skater]'s heading follows.
func _steer(skater: CharacterBody3D, rope_on_side: GrappleRope, velocity: Vector3,
		delta: float) -> Vector3:
	for action: StringName in TRICK_ACTIONS:
		if Input.is_action_pressed(action):
			# W/A/S/D are making a trick or picking a grab: the rope is left alone.
			return velocity
	var forward_axis := Input.get_axis(&"move_backward", &"move_forward")
	var right_axis := Input.get_axis(&"move_left", &"move_right")
	var hand := _hand(skater)
	var axis := hand - rope_on_side.anchor
	if axis.is_zero_approx():
		return velocity
	axis = axis.normalized()
	if not is_zero_approx(forward_axis):
		var tangential := velocity - axis * velocity.dot(axis)
		if tangential.length() >= MOVING:
			velocity = rope_on_side.pump(velocity, tangential.normalized() * forward_axis, delta)
	var speed := velocity.length()
	if is_zero_approx(right_axis) or speed < MOVING:
		return velocity
	# About the axis from the anchor down to H a positive turn is clockwise seen from above
	# the anchor: D (right_axis > 0) turns right.
	var angle := minf(steer_accel / speed, steer_max_rate) * delta * right_axis
	return velocity.rotated(axis, angle)


## [param velocity] with its fall this step cut short where the floor straight below the
## skater stops it (unchanged when nothing is there to land on).
func _floor_clipped(skater: CharacterBody3D, velocity: Vector3, gravity: Vector3,
		delta: float) -> Vector3:
	var next := velocity + gravity * delta
	var drop := -next.y * delta
	if drop <= 0.0:
		return velocity
	var feet := skater.global_position
	var query := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * FLOOR_PROBE_LIFT,
			feet + Vector3.DOWN * drop, skater.collision_mask, [skater.get_rid()])
	var hit := skater.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit["normal"] as Vector3).y < FLOOR_NORMAL_Y:
		return velocity
	next.y = -maxf(feet.y - (hit["position"] as Vector3).y, 0.0) / delta
	return next - gravity * delta


func _apply_rope_tuning(rope_on_side: GrappleRope) -> void:
	rope_on_side.min_length = min_rope_length
	rope_on_side.pump_accel = pump_accel
	rope_on_side.pump_brake = pump_brake


## The gravity [param skater] falls with: a [Skater]'s own (heavier than the world's),
## else the world's.
func _gravity_of(skater: CharacterBody3D) -> Vector3:
	var host := skater as Skater
	# The plain gravity, never a long fall's extra weight (a rope swing is not a fall).
	return host.get_gravity() * host.gravity_scale if host != null else skater.get_gravity()


## r |v_tan| of [param velocity] at [param point] round [param anchor].
static func _moment(point: Vector3, anchor: Vector3, velocity: Vector3) -> float:
	var offset := point - anchor
	return offset.cross(velocity).length()


## The camera's forward, else the aim's.
func _camera_forward(skater: CharacterBody3D) -> Vector3:
	var camera := skater.get_viewport().get_camera_3d()
	return -camera.global_basis.z if camera != null else _aim_forward()


func _aim_forward() -> Vector3:
	var forward := aim_forward.normalized()
	if forward.is_zero_approx():
		forward = Vector3.FORWARD
	return forward


func _hand(skater: CharacterBody3D) -> Vector3:
	return skater.global_position + Vector3.UP * fire_height


# --- drawing ------------------------------------------------------------------------------

## Where the line on [param side] starts: the rig's hand bone, or the rope's physics point
## on a skater without a rig.
func _line_start(side: int) -> Vector3:
	if _rig != null and _rig.pose != null:
		return _rig.pose.bone_global_position(HAND_BONES[side])
	return _hand(_skater)


func _draw_lines() -> void:
	if _skater == null:
		return
	var camera := get_viewport().get_camera_3d()
	for side: int in SIDES:
		var line := _lines[side]
		var rope_on_side := _ropes[side]
		line.visible = rope_on_side.attached
		if not line.visible:
			continue
		var start := _line_start(side)
		var reach := ease(_fly[side], 0.4)
		var end := start.lerp(rope_on_side.anchor, reach)
		line.global_transform = Transform3D(Basis.IDENTITY, start)
		var slack := rope_on_side.length - rope_on_side.distance_from(_hand(_skater))
		var mesh := GrappleLineMesh.new(_meshes[side], start, camera, line_radius, line_min_pixels)
		mesh.draw(end, _sag(start.distance_to(end), slack * reach), hook_head_length,
				hook_head_radius)


## How deep (m) a line spanning [param span] with [param slack] of extra rope sags.
func _sag(span: float, slack: float) -> float:
	if slack <= 0.0 or span <= 0.0:
		return 0.0
	# A shallow hanging rope of length span + slack sags by about sqrt(3 span slack / 8).
	return minf(sqrt(3.0 * span * slack / 8.0) * line_sag, line_max_sag)
