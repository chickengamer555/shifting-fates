class_name Skater
extends CharacterBody3D
## Momentum-based skateboarder: the player's body in every level.
##
## The board rolls along [member heading] and never slides sideways. Controls (see
## docs/CONTROLS.md):
## [br]- Shift ([code]push[/code]): a hard push, an instant speed kick up to
##   [member max_push_speed]. Holding it pushes again every [member push_cooldown].
## [br]- W: a gentle push that keeps accelerating up to [member cruise_speed].
## [br]- A / D: steer the heading. Turning gets slower the faster you roll.
## [br]- Z: brake. S brakes too while rolling forwards; stopped, holding S rides the board
##   backwards at 3 m/s ([member reverse_speed_factor] of the gentle push). Coasting with
##   no input slows you by [member rolling_friction].
## [br]- Slopes: the board rolls along the surface under it, whatever its angle, up to
##   [member max_ride_angle] (only steeper, near-vertical faces are walls). Gravity pulls
##   along the ground ([member slope_gravity_scale]), so rolling up a ramp trades speed for
##   height (a run-up carries you up a steep ramp until gravity has taken the speed back)
##   and rolling down one speeds you up, wheels kept on it ([member slope_snap]). Stopped on
##   a slope (or slowed to a stop going up one) you roll back down it backwards (fakie), the
##   board still facing up. The rider tilts with the ground under the board.
## [br]- Space: tap for an ollie, hold to charge a spring jump, release to jump.
## [br]- In the air (see [TrickCatalog] for every name):
## [br]  Q + W/S/A/D flips (front flip, back flip, kickflip, heelflip; two keys at once combine,
##   W + A is a Front Kickflip). Either key may go down first: a direction pressed while Q
##   is held is used at once (after [member chord_time], so a second key can join it); a
##   Q press over held directions waits [member trick_choose_time] for a fresh one, then
##   uses the most recently pressed held direction (a W held for cruising or an A/D held for
##   steering never hijacks a fresh press). A trick asked for just before the take-off
##   counts too ([member trick_buffer_time]).
## [br]  Holding the trick key keeps tricks coming (user 2026-11-28, "i just keep forgeting
##   to press the trick button"): with Q (or E) still held after a trick, the next one starts
##   as soon as the last one ends, as long as there is air left to finish it (a repeat never
##   starts that would land mid-rotation; a fresh press always does). It is the trick for the
##   direction(s) held now, or the last trick again when none is held, and it carries over
##   landings: Q held into the next jump tricks straight away.
## [br]  Board tricks spin the board flat under the rider (Pop Shove-it, 360 Shove-it, Varial
##   Kickflip, 360 Flip...): hold Q for [member board_hold_time] and then press the
##   direction (Q tapped and let go with no direction is the Pop Shove-it). E
##   ([code]board_trick[/code]) is a shortcut that always does the board trick. Held, they
##   repeat.
## [br]  Q + mouse left/right spins the rider and board (the camera turns with the mouse
##   too, so the player can always look around); A/D alone turn the board and the
##   flight path together (not while a grapple hook is stuck: W/A/S/D pump the swing then,
##   see [GrappleAbility]). The whole turn made in the air is scored on a clean landing as
##   a Frontside / Backside 180, 360, 540...
## [br]  Ctrl (front hand) / Alt (back hand) grab, with an optional direction for the grab
##   (Ctrl + W Nosegrab, Alt + S Tailgrab...). The direction keys pick the grab then and
##   don't steer. Both grab keys together are the big two-handed grabs (Christ Air, W
##   Superman, S Rocket Air, A/D Judo).
## [br]  Upgrades: tapping the same trick again while it still turns makes it bigger
##   (Kickflip -> Double Kickflip, Back Flip -> Double Back Flip, 360 -> 540 Shove-it), and
##   a shove-it, back flip or front flip landed clean with a spin of
##   [constant TrickCatalog.SPIN_UPGRADE_DEG] or more in the same air becomes a Big Spin,
##   Rodeo Flip or Misty Flip ([signal trick_upgraded]); a spin under a 360 is part of it then
##   and is not scored again.
## [br]- Manuals: on the ground, Q + W (Manual) or Q + S (Nose Manual) rides on two wheels.
##   The balance ([member manual_balance], -1..1) drifts; W / S hold it, past 1 it is a bail.
##   Jumping out of a manual carries the combo on.
##
## In the zone ([member zone_active], opened by the [StyleZone] when the combo meter fills)
## the rider flies on with weak gravity, still steering, and only the zone's notes make
## tricks ([method play_zone_trick]); [method exit_zone] ends it with the orb's boost.
##
## Landings are forgiving: the board always lines up with the direction of travel on
## touch-down (steering in the air never bails), and a trick only bails when its rotation
## is less than [member landing_turn_fraction] done (mid-flip or upside down); the rest of
## the turn finishes on the ground.
##
## The camera orbits with the mouse independently of the board and drifts back behind it
## while rolling (not while a grapple hook is stuck: the view holds its yaw through a
## swing). Mouse capture lives here so it works in any scene the skater is in: the
## mouse is captured only while the skater has the controls ([member input_enabled]).
## The arrow keys ([code]look_*[/code]) turn the camera too, in every mode.
##
## Trick and grab ids come from [TrickCatalog], the single source of truth for what a
## direction does and what it scores.
##
## Tricks are the gods' to give: while [member tricks_enabled] is off (the level decides, see
## [member LevelController.trick_gate]) Q / E do nothing, grabs and the Q + mouse spin are
## off, and no spin is scored; ollies, steering and the air turn still work.
##
## Abilities are [SkaterAbility] children (grind, grapple, rocket boost, shift phase). Each
## physics frame the skater hands every enabled one the camera's forward and its heading
## ([method SkaterAbility.update_aim]) and ticks it. Then:
## [br]- If no ability controls the movement, the skater keeps any horizontal velocity an
##   ability added (boost, grapple pull) as its new rolling speed and heading, and runs its
##   own movement.
## [br]- If one [method SkaterAbility.is_controlling_movement] (a dash), the skater skips its
##   own movement and faces along the ability's velocity.
## [br]- If that ability also [method SkaterAbility.places_body_directly] (grinding), the
##   skater skips gravity, [method move_and_slide] and its air state as well: a rail is
##   neither ground nor air, so it never fires [signal took_off] or counts air time.
## [br]When an ability lets go, the skater adopts whatever velocity it left behind.
##
## Leaving the floor only counts as a take-off after [constant TAKEOFF_GRACE] seconds in
## the air, so a one-frame hop over a slope crest or kicker lip fires nothing.
##
## Gated abilities ([member SkaterAbility.unlock_id]) are switched on and off from GameState
## on ready and whenever the level changes ([method bind_progress]). A saved paint job
## ([Appearance]) is applied to the rig on ready and again by [method refresh_look].

## Left the ground (ollie, spring jump, rolling off a ledge or a kicker).
signal took_off
## Popped off the ground with the jump key, not rolled off: [param charge] 0 is an ollie, 1 a
## full spring jump.
signal jumped(charge: float)
## A hard push (the push key on the ground).
signal pushed
## A drift started (a grab button held while rolling) and ended.
signal drift_started
signal drift_ended
## Touched down. [param clean] is false when landing mid-trick (rotation under
## [member landing_turn_fraction] round).
signal landed(clean: bool)
## A flip or board trick started in the air ([TrickCatalog] id, e.g. kickflip, tre_flip).
signal trick_performed(trick_id: StringName)
## A spin was landed clean: [param spin_id] is a [TrickCatalog] spin (e.g. fs_360).
signal spin_landed(spin_id: StringName)
## A grab started in the air. [param grab_id] is a [TrickCatalog] grab (e.g. melon_grab).
signal grab_started(grab_id: StringName)
## A grab ended (key released or landed).
signal grab_ended(grab_id: StringName)
## The trick playing grew into a bigger one mid-air (see [TrickCatalog.RETAP_UPGRADES] and
## [TrickCatalog.SPIN_UPGRADES]).
signal trick_upgraded(old_id: StringName, new_id: StringName)
## A manual started on the ground ([TrickCatalog] id: manual or nose_manual).
signal manual_started(manual_id: StringName)
## The manual ended: [param clean] is false when the balance was lost.
signal manual_ended(clean: bool)

const GAME_STATE := preload("res://autoload/game_state.gd")
## Seconds a manual asked for waits before it starts: a jump in that time cancels it.
const MANUAL_DELAY := 0.12
const NO_TRICK := TrickCatalog.NO_TRICK
const NO_GRAB := TrickCatalog.NO_TRICK
## Seconds off the floor before it counts as a take-off (ignores one-frame flickers).
const TAKEOFF_GRACE := 0.1
## Off the ground past [constant TAKEOFF_GRACE] without a jump, the board only takes off
## once there is more than this much air under it (m), it rises faster than
## [constant HOP_RISE_SPEED] (m/s), or [constant HOP_MAX_TIME] (s) have gone by: until then
## it is a wheel lifting over a bump.
const HOP_GAP := 0.5
## Over a lip: a surface falling away ahead this much (radians) more steeply than the slope
## under the whole board, at [constant LIP_MIN_SPEED] m/s or more, launches the board for
## at least [constant LIP_LAUNCH_TIME] s (no snapping back down).
const LIP_ANGLE := 0.4
const LIP_MIN_SPEED := 5.0
const LIP_LAUNCH_TIME := 0.2
## Vert air (user 2026-11-28, whole half pipes and bowls): riding up a wall steeper than this
## (degrees from flat) to its top, where the floor under the board turns flatter by at least
## [constant VERT_TOP_TURN_DEG] within [constant VERT_TOP_REACH] m (the coping), launches the
## rider straight up at the speed it had on the wall, drifting back over the ramp at
## [constant VERT_DRIFT] m/s so it lands on the wall it left instead of rolling onto the deck.
## Kickers and gentle lips are not touched.
const VERT_AIR_MIN_DEG := 55.0
## A climb at least this steep (degrees) that turns flat at its top launches off it (see
## [method _check_vert]); gentler slopes are rolled over.
const RAMP_TOP_MIN_DEG := 20.0
const VERT_TOP_TURN_DEG := 30.0
const VERT_DRIFT := 1.2
## The flattening must come within this many metres of the steepest point of the climb: a
## coping is a sharp corner, a dome's crest flattens gradually (and is rolled over, not flown).
const VERT_TOP_REACH := 1.0
## A contact falling away ahead more than this much steeper than the board's own slope
## (radians) is an edge, not the ground to roll along.
const CONTACT_TRUST_ANGLE := 0.35
## The drawn rider never strays further than this from the body (m), and a body move
## longer than [constant VISUAL_TELEPORT] in one frame (a spawn or portal) snaps it back.
const VISUAL_SLACK := 0.3
const VISUAL_TELEPORT := 3.0
## Off the ground any smoothing offset left melts away this fast (per second).
const VISUAL_AIR_CATCHUP := 25.0
## A body moving less than this in a frame (m) is standing still: the rider is drawn
## exactly on it, tilted to the ground at once.
const STILL_STEP := 0.001
const HOP_RISE_SPEED := 3.0
const HOP_MAX_TIME := 0.35
## The two trick keys: Q flips, E board tricks.
const TRICK_ACTIONS: Array[StringName] = [&"trick", &"board_trick"]
## How far down the repeat guard looks for the ground it will land on (m).
const GROUND_PROBE := 80.0
## The rays that read the slope under the board start this far above the body's origin
## (its feet; high enough to start outside a steep face rising just ahead) and reach this
## far below it (m). The upright capsule meets a steep slope with its side, so its origin
## floats over the surface: about 2.4 m at 80 degrees.
const GROUND_RAY_LIFT := 1.5
const GROUND_RAY_DEPTH := 2.6
## Where the slope rays go down, in metres (along the heading, to the right): centre, nose,
## tail and both sides of the board.
const FOOTPRINT: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.7, 0.0), Vector2(-0.7, 0.0),
	Vector2(0.0, 0.35), Vector2(0.0, -0.35)]
## Direction actions and the stick input each one stands for (see
## [method TrickCatalog.trick_for_input]: negative y is forward).
## The controller's d-pad tricks (pad only, see [InputBindings]) and the direction each one
## means: a tap is the trick button + that direction (a flip), held [member board_hold_time]
## it is the board trick; two pressed together make the diagonal.
const DPAD_TRICKS: Dictionary[StringName, StringName] = {
	&"dpad_trick_up": &"move_forward",
	&"dpad_trick_down": &"move_backward",
	&"dpad_trick_left": &"move_left",
	&"dpad_trick_right": &"move_right",
}
const DIRECTION_INPUTS: Dictionary[StringName, Vector2] = {
	&"move_forward": Vector2(0.0, -1.0),
	&"move_backward": Vector2(0.0, 1.0),
	&"move_left": Vector2(-1.0, 0.0),
	&"move_right": Vector2(1.0, 0.0),
}
## Below this horizontal speed a landing keeps the board's heading (no travel to align to).
const ALIGN_MIN_SPEED := 1.0
## How quickly (1/s) the drawn rider catches up with a sudden turn of the board.
const YAW_CATCHUP := 14.0
## Below this speed, adopting an ability's velocity keeps the current heading.
const ADOPT_MIN_SPEED := 0.1
## Flat speed (m/s) above which the board turns to face its flight in the air.
const FLIGHT_FACE_MIN_SPEED := 3.0
## How fast (1/s, exponential) the board turns to face its flight in the air.
const FLIGHT_FACE_RATE := 6.0
## How fast (1/s, exponential) the drawn board turns to face the flight on a grapple rope (a
## zip snaps the flight round at once).
const ROPE_FACE_RATE := 12.0
## Ground rope orbit ([method _orbit_rope]): the smallest floor circle (m) it swings round,
## how far inside the rope's reach (m) the board still counts as on the circle, and how fast
## (m/s) an over-stretched rope is taken back in.
const ORBIT_MIN_RADIUS := 1.0
const ORBIT_SLACK := 0.05
const ORBIT_REEL_SPEED := 8.0
## Furthest (m) the drawn rider is moved out of a wall ([member keep_drawn_clear]), how fast
## (1/s) the move eases, the gap (m) it leaves, and how far over the feet (m) the rays start.
const CLEAR_MAX := 1.5
const CLEAR_RATE := 30.0
const CLEAR_MARGIN := 0.15
const CLEAR_LOW := 0.2
## S brakes while rolling forwards faster than this (m/s); slower, it rides backwards.
const REVERSE_START_SPEED := 0.05

@export_group("Pushing")
## Speed added by one hard push (m/s).
@export var push_impulse: float = 5.0
## Hard pushes stop adding speed at this speed (m/s). Dashes and ramps can go faster.
@export var max_push_speed: float = 16.0
## Seconds between hard pushes while Shift is held.
@export var push_cooldown: float = 0.45
## Gentle W push acceleration (m/s^2).
@export var cruise_acceleration: float = 4.0
## The gentle push stops accelerating at this speed (m/s).
@export var cruise_speed: float = 8.0

@export_group("Steering")
## Turn rate when standing still (rad/s).
@export var max_turn_rate: float = 3.0
## Turn rate at [member max_push_speed] and above (rad/s).
@export var min_turn_rate: float = 1.6
## How fast A / D turn the board in the air (rad/s). The flight path turns with it, so
## the board always lands pointing where it travels. The turn counts toward a spin.
@export var air_spin_rate: float = 3.2
## Share of [member air_spin_rate] A / D still turn with the trick or a grab key held.
@export_range(0.0, 1.0) var trick_air_steer: float = 0.6
## Q + mouse spin: radians of spin per pixel of sideways mouse motion.
@export var spin_mouse_sensitivity: float = 0.008
## Fastest the Q + mouse spin turns the rider (rad/s).
@export var max_spin_rate: float = 14.0
## Arrow key look: share of the camera's full [method SkaterCamera.turn] rate.
@export var arrow_look_scale: float = 0.75
## How fast a spin left part way round (e.g. a 180 landed fakie) turns back to forward on
## the ground (rad/s), like a revert.
@export var revert_rate: float = 9.0

## Turn rate (rad/s) on the ground while the rocket boost burns, at any speed: the boost
## carves (without it a roll past [member max_push_speed] turns at [member min_turn_rate]).
@export var boost_turn_rate: float = 2.8
## Drift (user 2026-11-29: "Add drifting with tighter turns when play grabs boards on
## ground"): a grab button held while rolling. The board turns [member drift_turn_scale] times
## as hard (never under [member drift_min_turn_rate] rad/s), its tail kicks out
## [member drift_angle] rad into the turn, and steering through it scrubs
## [member drift_speed_loss] m/s^2. Slower than [member drift_min_speed] m/s it is a plain roll.
@export var drift_turn_scale: float = 2.0
@export var drift_min_turn_rate: float = 3.0
@export var drift_angle: float = 0.5
@export var drift_speed_loss: float = 1.5
@export var drift_min_speed: float = 3.0
@export_group("Slowing")
## Deceleration while coasting (m/s^2). Heavier rider, 2026-11-28 (user: "make player heavier
## so more momentum"): halved from 0.8, so a coast carries twice as far.
@export var rolling_friction: float = 0.4
## Deceleration while braking (m/s^2).
@export var brake_deceleration: float = 12.0

@export_group("Jumping")
## Upward speed of a tapped ollie (m/s): about 1.2 m up and 0.55 s in the air under
## [member gravity_scale] times the world's gravity.
@export var ollie_velocity: float = 9.0
## Upward speed of a fully charged spring jump (m/s): about 4 m up, 1 s in the air.
@export var spring_velocity: float = 16.5
## Seconds of holding Space to reach a full charge.
@export var charge_time: float = 0.6

@export_group("Air")
## The skater falls at this many times the world's gravity ([method body_gravity]): heavy
## and snappy, never floaty (a 10 m drop takes under 0.8 s). Slopes and grapple swings use
## the same gravity, so downhill and swing speed build fast.
@export var gravity_scale: float = 3.4
## A fall gets heavier the longer it lasts (Swing V4.4): gravity ramps from 1x to this many
## times [member gravity_scale] over [member fall_ramp_time] s of falling (airborne, not
## hooked, not grinding, moving down) and is back to 1x the moment that ends.
@export var fall_gravity_max: float = 1.6
@export var fall_ramp_time: float = 1.5
## Seconds a body flip takes; other tricks scale it ([method TrickCatalog.time_scale]).
## A tapped ollie stays up about 0.55 s, room for one flip; more air (spring jump, kicker,
## grapple swing) fits more.
@export var trick_duration: float = 0.28
## Share of gravity left while the [StyleZone] is on ([member zone_active]): the rider floats
## on through the quick burst (no fall weight, [member fall_gravity_max]).
@export var zone_gravity_scale: float = 0.12
## Fastest the rider falls (m/s) while the [StyleZone] is on (user 2026-11-29: "fall slower
## when doing the mega combo"; it reached 10 m/s).
@export var zone_max_fall_speed: float = 3.0
## Upward speed (m/s) the zone pops the rider with when it opens on the ground (half that, at
## least, when it opens in the air).
@export var zone_pop_speed: float = 9.0
## A landing is clean once the trick's rotation ([method SkaterRig.trick_turn]) is at least
## this far round: 0.75 leaves the board under a quarter turn from upright, and the rest
## finishes on the ground. Less than that (mid-flip, upside down) is a bail.
@export_range(0.0, 1.0) var landing_turn_fraction: float = 0.75
## Auto-catch (user 2026-11-29, air control "too hard"): a flip still turning at touch-down
## but at least this far round is caught: it finishes at once and lands sloppy (the combo
## lands, the board keeps [member catch_speed_factor] of its speed). Under it is a bail.
@export_range(0.0, 1.0) var catch_turn_fraction: float = 0.25
@export_range(0.0, 1.0) var catch_speed_factor: float = 0.85
## Seconds a Q / E tap with only already-held directions waits for a fresh direction press
## before doing the held direction's trick.
@export var trick_choose_time: float = 0.12
## Seconds a fresh direction waits for a second key to join it (two keys = a diagonal).
@export var chord_time: float = 0.06
## Q does the board tricks too (one trick button, L3 on a controller): held this long (s)
## before the direction goes down, it is the board trick for that direction instead of the
## flip; a Q tap with no direction at all is the Pop Shove-it (on letting go).
@export var board_hold_time: float = 0.2
## Seconds a Q + direction press is remembered, so a quick tap right after the jump (before
## the take-off is committed, see [constant TAKEOFF_GRACE]) still does the trick.
@export var trick_buffer_time: float = 0.25
## A tap of the same trick upgrades it only up to this far through it.
@export_range(0.0, 1.0) var retap_window: float = 0.75

@export_group("Manual")
## Manuals (Q + W / S while rolling) are off: the user found holding the trick button on
## the ground dropped them into a grind-like balance that bails (2026-11-28). True brings
## them back.
@export var manuals_enabled: bool = false
## Slowest roll a manual holds at (m/s); slower, it ends (clean).
@export var manual_min_speed: float = 1.5
## How hard W / S push the balance back (per s^2).
@export var manual_control: float = 6.0
## How strongly the balance falls further the way it leans (per s^2).
@export var manual_instability: float = 1.6
## Random wobble at the start of a manual (per s^2); it grows with time held.
@export var manual_wobble: float = 1.4
## Extra wobble per second held.
@export var manual_wobble_growth: float = 0.35
## Fraction of speed kept after an unclean landing.
@export_range(0.0, 1.0) var bail_speed_factor: float = 0.6
## Grind save (user 2026-11-28: "make it alot eaiser to transtion to grind from falling"): a
## landing mid-trick next to a rail or edge waits this long (s) before it counts as a bail;
## a grind started in that time cancels the bail and the combo rides on into the grind.
@export var grind_save_time: float = 0.15

@export_group("Slopes")
## Share of the world's gravity that pulls along a sloped floor (1 = real gravity). The pull
## along the board is g sin(a) cos(a) for a floor sloped a, on the rolling speed. 1.25 since
## the heavier rider (2026-11-28): a downhill builds a quarter more speed.
@export var slope_gravity_scale: float = 1.25
## Fastest the board rolls backwards (fakie) down a slope it faces up (m/s).
@export var max_fakie_speed: float = 8.0
## Fastest a slope (rolling down it, or a landing turned into speed down it) makes the board
## go (m/s); faster speed from elsewhere (a boost) is kept, not added to. Without it a big
## half pipe pumped itself up every pass (level 5's 27 m mini-ramp: 46 -> 62 m/s, user
## 2026-11-29 picked landings that keep their speed, capped).
@export var max_slope_speed: float = 45.0
## Steepest surface the board rides (degrees from flat). Anything steeper is a wall.
@export_range(45.0, 89.0) var max_ride_angle: float = 80.0
## Ramp tops launch (see [method _check_vert]): a steep climb into an unridable vertical top
## goes straight up, a ramp onto a flat deck flies off along its face. Off: only real lips
## and vert copings launch.
@export var ramp_top_launch: bool = true
## How far down (m per m/s of speed, on top of a 0.15 m base) the wheels reach for the
## ground each frame, so rolling over a crest or down a curve keeps them on it. Never
## pulls down while the board is moving up (a ramp's lip still launches).
@export var slope_snap: float = 0.03
## How fast the rider tilts to the ground under the board (per second).
@export var ground_tilt_rate: float = 8.0
## How hard the drawn rider and camera are pulled onto the body (per second): lower glides
## more smoothly over rough ground, higher sticks closer. 0 = draw exactly at the body.
@export var visual_smoothing: float = 9.0
## Share of [member slope_gravity_scale] that slows the board rolling UP a slope: low keeps
## a run-up's speed going a long way up a ramp. Rolling down keeps the full pull, so pumping
## ramps builds speed.
@export_range(0.0, 1.0) var uphill_gravity_scale: float = 0.35

## The drawn rider is kept out of walls (in the air every part; on the ground what is over
## the feet; never while grinding) (user 2026-11-28: 'I meant clipping into
## tori gate'): a body flip turns the rider about its centre of mass, reaching well past the
## 0.5 m capsule, so pressed against a wall half of it was drawn inside. Each frame a ray
## from the capsule's axis to every bone and deck corner finds any that is past a surface,
## and the rig is moved back by the deepest one (eased, at most [constant CLEAR_MAX] m). The
## body itself never moves for it.
@export var keep_drawn_clear: bool = true

@export_group("Reversing")
## Holding S (or the stick back) once stopped rides backwards at this share of
## [member cruise_speed], accelerating at the same share of [member cruise_acceleration]
## (0.375 of 8 m/s: 3 m/s backwards).
@export_range(0.0, 1.0) var reverse_speed_factor: float = 0.375

## Board forward direction, flat and normalized. Use [method set_heading] to change it.
var heading: Vector3 = Vector3.FORWARD
## Horizontal speed (m/s).
var speed: float:
	get:
		return Vector2(velocity.x, velocity.z).length()
## Seconds of the fall under way (0 while not falling, see [member fall_gravity_max]).
var fall_time: float = 0.0
## Seconds left on a messy landing's grind save (0: none pending).
var _bail_pending_left: float = 0.0
## How far a fall's extra weight has built, 0..1 ([member fall_time] over
## [member fall_ramp_time]); effects (speed lines, shake, wind) build with it too.
var fall_heaviness: float:
	get:
		return clampf(fall_time / maxf(fall_ramp_time, 0.001), 0.0, 1.0)
## Off while a cutscene, menu or the spectator owns the controls. Passed on to abilities.
var input_enabled: bool = true:
	set = set_input_enabled
## Flips, board tricks, grabs and spins allowed. The level switches it off until the gods
## have given the tricks (the intro never has them).
var tricks_enabled: bool = true:
	set = set_tricks_enabled
## False after Esc, so regaining focus doesn't grab the mouse back.
var wants_mouse: bool = true
## Seconds in the current air phase (0 on the ground).
var air_time: float = 0.0
## Duration of the last completed air phase.
var last_air_time: float = 0.0
## Highest point above the take-off height in the current (or last) air phase (m).
var air_peak_height: float = 0.0
## Whether the last landing was clean.
var last_landing_clean: bool = true
## The last landing caught a late flip (see [member catch_turn_fraction]).
var last_landing_caught: bool = false
## Trick playing right now, or empty.
var current_trick: StringName = NO_TRICK
## True while the [StyleZone] is on: the rider flies on with weak gravity and only the zone's
## notes make tricks. See [method enter_zone].
var zone_active: bool = false
## Manual being ridden ([TrickCatalog] id), or empty.
var current_manual: StringName = NO_TRICK
## Manual balance, -1 (nose heavy) .. 1 (tail heavy); past either end is a bail.
var manual_balance: float = 0.0
var _manual_balance_speed: float = 0.0
var _manual_time: float = 0.0
var _manual_drift: float = 0.0
var _manual_drift_left: float = 0.0
## A manual asked for (Q + W / S on the ground), waiting [constant MANUAL_DELAY] s so a
## Q + direction pressed for a trick right at the jump stays a trick.
var _manual_asked: StringName = NO_TRICK
var _manual_asked_left: float = 0.0
## The last trick this air that a spin can upgrade ([TrickCatalog.SPIN_UPGRADES]), or none.
var _spin_candidate: StringName = NO_TRICK
## Signed turn made in the air so far (radians, + = frontside): A/D turning plus the
## Q + mouse spin. Scored as a spin on a clean landing.
var air_turn: float = 0.0
## The rider's spin about the vertical on top of the heading (radians), from Q + mouse.
var spin_yaw: float = 0.0
## How far (radians) the drawn rider still trails a sudden turn of the board that no steering
## made (a landing lining up, a wall glance, an ability's pull): eases out at
## [constant YAW_CATCHUP], so the rider turns instead of snapping round.
var _yaw_lag: float = 0.0
## Drawn-only yaw (radians) that turns the rider and board toward the flight while a grapple
## hook is stuck (the heading, and with it the camera, turns slowly then; see
## [method _adopt_velocity]). Eases back to 0 off the rope.
var _rope_face_yaw: float = 0.0
## Drawn between physics ticks ([method _process]): where the body was on the last tick but
## one and on the last one, its yaw then, the physics frame they were read on, and the move
## of the rig applied for this drawn frame (taken off again before the next tick).
var _draw_from: Vector3 = Vector3.INF
var _draw_to: Vector3 = Vector3.INF
var _yaw_from: float = 0.0
var _yaw_to: float = 0.0
var _draw_tick: int = -1
var _draw_applied: Transform3D = Transform3D.IDENTITY
## When to draw between ticks at all (only once frames come without a tick).
var _blend: TickBlend = TickBlend.new()
## True when [member _buffered_trick] was asked for before take-off (on the ground).
var _buffered_on_ground: bool = false
## Grab held right now, or empty.
var current_grab: StringName = NO_GRAB
## Jump charge 0..1 while Space is held on the ground.
var jump_charge: float = 0.0

## Rolling speed along the heading, measured along the surface (m/s); negative while
## rolling back fakie down a slope.
var _forward_speed: float = 0.0
## Last A/D steer input on the ground (-1..1), for the rig's lean.
var _steer: float = 0.0
## True while drifting (a grab held on the ground, see [member drift_turn_scale]).
var drifting: bool = false
## The drawn board's drift slide (rad), eased toward the steer.
var _drift_yaw: float = 0.0
## True while the gentle W push is still accelerating (the rig keeps kicking).
var _cruising: bool = false
var _push_cooldown_left: float = 0.0
var _charging: bool = false
## The jump button was still down when the controls came back (it closed the dialogue):
## ignored until it is let go.
var _jump_held_from_dialogue: bool = false
var _airborne: bool = false
## True while off the floor but not yet past [constant TAKEOFF_GRACE].
var _leaving_floor: bool = false
var _off_floor_time: float = 0.0
var _takeoff_height: float = 0.0
var _trick_elapsed: float = 0.0
## Physics time (s) each direction action was last pressed (for "most recent wins").
var _direction_pressed_at: Dictionary[StringName, float] = {}
var _clock: float = 0.0
## The trick key (Q or E) whose press is waiting [member _window_left] s for directions,
## or empty; the directions freshly pressed meanwhile.
var _window_action: StringName = &""
var _window_left: float = 0.0
var _window_dirs: Array[StringName] = []
## True when the open window picks a board trick (E, or Q held [member board_hold_time]).
var _window_board: bool = false
## Physics time (s) Q last went down.
var _trick_down_at: float = -INF
## Q went down and its window closed with no direction: letting go of it is a Pop Shove-it.
var _trick_alone: bool = false
## D-pad trick buttons pressed and not yet turned into a trick, and when the first went down.
var _dpad_pending: Array[StringName] = []
var _dpad_down_at: float = 0.0
## A trick asked for, waiting for the air for [member _trick_buffer_left] s.
var _buffered_trick: StringName = NO_TRICK
var _trick_buffer_left: float = 0.0
## The key and directions of the last trick asked for: held, they repeat it.
var _repeat_action: StringName = &""
var _repeat_dirs: Array[StringName] = []
var _repeat_board: bool = false
## Sideways mouse motion to turn into spin on the next physics frame (radians).
var _spin_pending: float = 0.0
var _ability_had_control: bool = false
## Upward speed of a jump let go this frame, added once the ground velocity is set.
var _jump_pending: float = 0.0
## The charge of the jump in [member _jump_pending] (for [signal jumped]).
var _jump_pending_charge: float = 0.0
## Speed off the ground (m/s) that abilities have added while it rolls (a hook pulling it
## up): kept on top of the roll until it lifts off. Only an ability's push counts: the
## velocity Godot hands back after sliding down a slope has no vertical part, and reading
## that as lift would throw the board off every downhill.
var _lift_speed: float = 0.0
## The ground normal of this physics frame ([method _ground_normal]).
var _ground_normal_cached: Vector3 = Vector3.UP
var _ground_normal_frame: int = -1
## A jump went off this frame (no snapping back onto the ground).
var _popped_this_frame: bool = false
## Where the rider and camera are drawn (world space): the body's position with its
## frame-to-frame bumps over rough ground filtered out ([method _smooth_visual]).
var _visual_position: Vector3 = Vector3.ZERO
var _visual_velocity: Vector3 = Vector3.ZERO
var _last_body_position: Vector3 = Vector3.ZERO
var _visual_started: bool = false
## How far the body moved this physics frame (m).
var _last_step: float = INF
## The offset last added to the rig's position for the smoothing (so a position set on the
## rig by anyone else is kept).
var _rig_offset: Vector3 = Vector3.ZERO
## The offset (body space) last added to the rig's position to keep it out of walls.
var _clear_offset: Vector3 = Vector3.ZERO
var _clear_skeleton: Skeleton3D = null
var _clear_deck: MeshInstance3D = null
## The rider's up (world space), eased towards the ground under the board.
var _rig_up: Vector3 = Vector3.UP
## The board left the ground by a jump (it takes off without waiting for a real drop).
var _jumped: bool = false
## The steep wall the board is climbing ([method _check_vert]; zero when not) and the speed
## it had on it.
var _vert_wall: Vector3 = Vector3.ZERO
var _vert_speed: float = 0.0
var _vert_at: Vector3 = Vector3.ZERO
## Seconds left of a launch off a lip ([method _check_lip]): not ground, never snapped.
var _launch_left: float = 0.0
## The velocity this physics frame had before [method move_and_slide]: on the frame it lands
## on a floor Godot slides the velocity flat (off [member up_direction]), which dropped the
## fall [method _land] turns into speed down a slope.
var _velocity_before_move: Vector3 = Vector3.ZERO
var _abilities: Array[SkaterAbility] = []
var _progress: GAME_STATE = null

@onready var body_shape: CollisionShape3D = $CollisionShape3D
@onready var rig: SkaterRig = $Rig
@onready var camera_rig: SkaterCamera = $CameraRig
@onready var camera: Camera3D = $CameraRig/SpringArm3D/Camera3D
## Hold C near a rail to grind it.
@onready var grind_ability: GrindAbility = $GrindAbility
## Mouse buttons fire the hooks (unlocked from level 2).
@onready var grapple_ability: GrappleAbility = $GrappleAbility
## Middle mouse boosts (unlocked from level 4).
@onready var rocket_boost: RocketBoostAbility = $RocketBoost
## X dashes and phases.
@onready var shift_phase: ShiftPhase = $ShiftPhase


func _ready() -> void:
	set_meta("verify_unit", "Skater")
	heading = _flat(-global_basis.z, Vector3.FORWARD)
	floor_max_angle = deg_to_rad(max_ride_angle)
	child_order_changed.connect(_refresh_abilities)
	_refresh_abilities()
	if grapple_ability != null and grind_ability != null:
		# A hook on a grind rail pulls the board onto it and the grind takes it from there.
		grapple_ability.rail_catch = func(rail: GrindRail, way: Vector3, speed: float) -> bool:
			return grind_ability.catch_rail(self, rail, way, speed)
	# Binding shows the bound progress's look (refresh_look): no second read of the file.
	bind_progress(GameState)
	camera_rig.snap_behind(global_position, heading)
	# Deferred: the level may freeze the controls in its own _ready, right after this one.
	refresh_mouse.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		# Notifications arrive while paused (the pause menu owns the cursor then) and in kept,
		# dormant levels (the active skater owns it): only a running skater takes the mouse.
		if is_inside_tree() and can_process():
			refresh_mouse()


func _unhandled_input(event: InputEvent) -> void:
	# Esc frees the mouse even while input is off, so it comes before the input check. A
	# controller's back button (also ui_cancel) is a game button here and leaves it alone.
	if event.is_action_pressed("ui_cancel") and not event is InputEventJoypadButton:
		wants_mouse = false
		MouseCursor.release()
		return
	# While frozen the cursor belongs to whatever froze the skater (dialogue, paint, menus).
	if not input_enabled:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and event.is_pressed() and not captured:
		wants_mouse = true
		MouseCursor.capture()
		return
	if not captured:
		return
	var motion := event as InputEventMouseMotion
	if motion == null:
		return
	look_with_mouse(motion.relative)


## A captured mouse moved [param relative] pixels: the camera always looks around with it,
## mid-trick too (user 2026-11-28: "where your doing tricks you cant move camera left and
## right"). In the air with Q held the same sideways motion also spins the rider.
func look_with_mouse(relative: Vector2) -> void:
	if _airborne and tricks_enabled and Input.is_action_pressed("trick"):
		_spin_pending -= relative.x * spin_mouse_sensitivity
	camera_rig.look_mouse(relative)


## Draws the rider between the last two physics ticks: the body only moves on the tick, so on
## a screen faster than the tick (or in slow-mo and hit-stop, when ticks come far apart) the
## rider would step ([TickBlend]: only while frames come without ticks). The rig is moved for
## this drawn frame only ([method _undo_draw] puts it
## back before the next tick). The camera pivot does the same ([SkaterCamera]). Godot's own
## physics interpolation is not used: each level lives in a [SubViewport], whose branch it
## would turn on for all the art moved in _process.
func _process(_delta: float) -> void:
	_undo_draw()
	var tick := Engine.get_physics_frames()
	if tick != _draw_tick:
		_draw_tick = tick
		_draw_from = _draw_to
		_yaw_from = _yaw_to
		_draw_to = global_position
		_yaw_to = rotation.y
		if _draw_from == Vector3.INF or _draw_from.distance_to(_draw_to) > VISUAL_TELEPORT:
			# Put somewhere else (spawn, portal, respawn): drawn there, not glided to.
			_draw_from = _draw_to
			_yaw_from = _yaw_to
	var fraction := _blend.blend()
	var world_shift := _draw_from.lerp(_draw_to, fraction) - global_position
	var turn := wrapf(lerp_angle(_yaw_from, _yaw_to, fraction) - rotation.y, -PI, PI)
	if world_shift.is_zero_approx() and is_zero_approx(turn):
		return
	var local_shift := global_basis.orthonormalized().inverse() * world_shift
	_draw_applied = Transform3D(Basis(Vector3.UP, turn), local_shift)
	rig.transform = _draw_applied * rig.transform


## Takes this drawn frame's move ([method _process]) off the rig again.
func _undo_draw() -> void:
	if _draw_applied == Transform3D.IDENTITY:
		return
	rig.transform = _draw_applied.affine_inverse() * rig.transform
	_draw_applied = Transform3D.IDENTITY


func _physics_process(delta: float) -> void:
	_undo_draw()
	camera_rig.hold_tick_place()
	_tick_grind_save(delta)
	var horizontal_before := _horizontal(velocity)
	var was_rolling := is_on_floor() and not _airborne
	_tick_trick(delta)
	_tick_look(delta)
	var before_abilities := velocity
	var on_rope := _on_ground() and not _airborne and _lone_rope() != null
	var rolling_boost := _on_ground() and not _airborne and (not _is_hooked() or on_rope)
	rocket_boost.on_ground = rolling_boost
	# A/D steering on the ground: the boost follows the board, so a boost-turn stays hard.
	rocket_boost.push_along_forward = rolling_boost and input_enabled \
			and absf(Input.get_axis("move_left", "move_right")) > 0.1
	var mover := _tick_abilities(delta)
	_tick_fall(delta)
	var orbiting := false
	if mover != null:
		_end_manual(true)
	elif on_rope and _orbit_rope():
		# A taut rope on the ground swings the board round its anchor (donuts) instead of
		# the rope's own pendulum, which (the anchor below the hand) lifted the board off the
		# floor: its velocity change is dropped; the boost's push still counts, along the board.
		orbiting = true
		if rocket_boost.enabled and rocket_boost.boosting:
			_forward_speed += _horizontal(rocket_boost.last_push).dot(heading)
		velocity = before_abilities
	elif rolling_boost and rocket_boost.enabled and rocket_boost.boosting and not _is_hooked():
		# On the ground the boost bends the board's roll toward the crosshair: heading and
		# speed come from the roll plus the push, never from the body's velocity after a
		# slide (every bump knocks that aside, which veered the board). Aimed up, it lifts off.
		var push := velocity - before_abilities
		_roll_with_push(_horizontal(push))
		velocity = before_abilities
		if push.y > 0.0:
			bounce(maxf(push.y, rocket_boost.lift_off_speed))
	_track_lift(velocity - before_abilities)
	if mover == null:
		var nudged := not _horizontal(velocity).is_equal_approx(horizontal_before)
		if (_ability_had_control or nudged) and not orbiting:
			_adopt_velocity()
		_ability_had_control = false
		_move(delta)
	else:
		_ability_had_control = true
		# A jump being charged when an ability took over (e.g. snapping onto a rail on
		# the frame Space was let go) is dropped, so it can't fire later by surprise. A dash
		# keeps it (user 2026-11-29: "When holding jump and you dash it cancels the jump"):
		# held, it goes on charging; let go mid-dash, it pops once the dash is back on the
		# ground (a dash that ends in the air drops it at take-off).
		_set_drifting(false)
		if mover is ShiftPhase and input_enabled:
			_charge_through_dash(delta)
		else:
			_charging = false
			jump_charge = 0.0
		_face_travel()
	if mover != null and mover.places_body_directly():
		_leaving_floor = false
	else:
		_launch_left = maxf(_launch_left - delta, 0.0)
		var hooked := _is_hooked()
		# Never pulled back down while launching off a lip or hanging on a hook.
		var sticky := (not hooked or orbiting) and _launch_left <= 0.0
		floor_snap_length = 0.15 + slope_snap * absf(_forward_speed) if sticky else 0.0
		# Still rolling along the ground (nothing threw it up off it: no jump, no hook pull).
		var along_ground := was_rolling and sticky and mover == null \
				and not _popped_this_frame and _lift_speed < 0.5
		_velocity_before_move = velocity
		move_and_slide()
		# Godot only snaps a body moving down; rolling up over a curve (a dome, the top of a
		# quarter pipe) would hop off it every other frame. Keep the wheels on it.
		if along_ground and not is_on_floor():
			apply_floor_snap()
		if along_ground and is_on_floor():
			_check_lip()
		if is_on_floor() and _launch_left <= 0.0 and mover == null:
			_check_vert()
		_popped_this_frame = false
		_update_air_state(delta)
		if _on_ground() and (is_on_wall() or is_on_ceiling()) and not hooked:
			_glance_off_wall()
	_face_flight(delta, mover)
	_turn_body(delta, mover)
	# While a grapple hook is stuck the view holds its yaw: a swing turns the board round
	# every half swing, and drifting behind it would whip the camera (and the pump keys)
	# round with it.
	_smooth_visual(delta, mover != null and mover.places_body_directly())
	camera_rig.set_ride_state(not _airborne, _ground_normal() if is_on_floor() else Vector3.UP,
			_is_hooked())
	camera_rig.follow(_visual_position, heading, 0.0 if _is_hooked() else speed, delta)
	_update_rig()
	_tilt_rig(delta)
	_keep_drawn_clear(delta)


## How far through the trick playing now (0..1); 0 when none is playing.
func trick_progress() -> float:
	if not _trick_playing():
		return 0.0
	return clampf(_trick_elapsed / trick_length(current_trick), 0.0, 1.0)


## Seconds the trick [param trick_id] takes ([member trick_duration] times its catalog
## time scale).
func trick_length(trick_id: StringName) -> float:
	return maxf(trick_duration * TrickCatalog.time_scale(trick_id), 0.01)


## The gravity the skater falls with: the world's ([method get_gravity]) times
## [member gravity_scale] (and [member zone_gravity_scale] in the zone).
func body_gravity() -> Vector3:
	if zone_active:
		# No extra fall weight in the zone (user 2026-11-29: "fall slower when doing the mega
		# combo").
		return get_gravity() * gravity_scale * zone_gravity_scale
	return get_gravity() * gravity_scale * lerpf(1.0, fall_gravity_max, fall_heaviness)


## Counts a fall: airborne, moving down, not hanging on a grapple hook and not grinding.
func _tick_fall(delta: float) -> void:
	var grinding := grind_ability != null and grind_ability.is_active()
	if _airborne and velocity.y < 0.0 and not _is_hooked() and not grinding:
		fall_time += delta
	else:
		fall_time = 0.0


## Seconds until the board comes down on the ground below, falling under gravity from here
## (the take-off height if there is no ground under it); 0 on the ground.
func air_time_left() -> float:
	if not _airborne:
		return 0.0
	var g := maxf(body_gravity().length(), 0.01)
	var ground := _takeoff_height
	var from := global_position + Vector3.UP * 0.2
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * GROUND_PROBE,
		collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		ground = (hit["position"] as Vector3).y
	var drop := maxf(global_position.y - ground, 0.0)
	return (velocity.y + sqrt(velocity.y * velocity.y + 2.0 * g * drop)) / g


## How far round the playing trick's rotation is (0..1, see [method SkaterRig.trick_turn]);
## 0 when none is playing.
func trick_turn() -> float:
	return SkaterRig.trick_turn(current_trick, trick_progress())


## True while the board is off the ground.
func is_airborne() -> bool:
	return _airborne


## Points the board along [param direction] (flattened). Rolling speed is kept.
func set_heading(direction: Vector3) -> void:
	heading = _flat(direction, heading)
	if not _airborne:
		_apply_ground_velocity()


## Sets the rolling speed along the heading (m/s), e.g. for spawns or boost pads.
func set_speed(value: float) -> void:
	_forward_speed = maxf(value, 0.0)
	_apply_ground_velocity()


## Throws the skater up at [param up_speed] m/s (a bounce pad), keeping its rolling speed.
## The ground code would otherwise flatten the push on the same frame: the board is held off
## the floor for [constant LIP_LAUNCH_TIME] s like a lip launch, so it takes off.
func bounce(up_speed: float) -> void:
	velocity.y = maxf(velocity.y, up_speed)
	_launch_left = LIP_LAUNCH_TIME
	_jumped = true


## Comes out of a portal mid-flight: in the air at once, moving at [param motion], as the
## flight carries on from the other world (no take-off is signalled; the air time and peak
## start again here). Without it the ground code would flatten the motion for a moment.
func carry_flight(motion: Vector3) -> void:
	velocity = motion
	if _airborne:
		return
	_off_floor_time = 0.0
	_takeoff_height = global_position.y
	_airborne = true
	_leaving_floor = false
	_charging = false
	jump_charge = 0.0
	air_time = 0.0
	air_peak_height = 0.0
	air_turn = 0.0
	_spin_candidate = NO_TRICK
	_end_manual(true)


## Turns the controls on or off for the skater and all its abilities. The mouse follows:
## captured while the skater has the controls (and [member wants_mouse]), free otherwise.
func set_input_enabled(value: bool) -> void:
	# Space / Cross also moves the dialogue on: the press that closes it must not jump.
	_jump_held_from_dialogue = value and not input_enabled and Input.is_action_pressed("jump")
	input_enabled = value
	if not value:
		_charging = false
		jump_charge = 0.0
	for ability in _abilities:
		ability.input_enabled = value
	if is_node_ready():
		refresh_mouse()


## Turns the tricks on or off. Off drops any trick asked for, grab held and spin pending; a
## trick already turning in the air finishes (it is the rider, not the keys, by then).
func set_tricks_enabled(value: bool) -> void:
	tricks_enabled = value
	if value:
		return
	_window_action = &""
	_trick_alone = false
	_buffered_trick = NO_TRICK
	_trick_buffer_left = 0.0
	_repeat_action = &""
	_spin_pending = 0.0
	_end_manual(true)
	if is_node_ready():
		_set_grab(NO_GRAB)


## Captures the mouse when the skater has the controls and [member wants_mouse], frees it
## otherwise. Call it after something else (a menu, the paint creator) used the cursor.
func refresh_mouse() -> void:
	if input_enabled and wants_mouse:
		MouseCursor.capture()
	else:
		MouseCursor.release()


## Takes ability unlocks from [param source] (the GameState autoload by default) now and
## whenever its level changes.
func bind_progress(source: GAME_STATE) -> void:
	if _progress != null and _progress.level_changed.is_connected(_on_progress_level_changed):
		_progress.level_changed.disconnect(_on_progress_level_changed)
	_progress = source
	if _progress != null:
		_progress.level_changed.connect(_on_progress_level_changed)
	apply_unlocks()
	refresh_look()


## Shows the look saved at the bound progress's [member GameState.appearance_path] (the
## default file without one) on the rig. Called on ready, on [method bind_progress] and by
## the level when it wakes, so a skater built before the player repainted (a level kept
## behind a portal) wears the new look when it is next on show.
func refresh_look() -> void:
	if rig == null:
		return
	var path := _progress.appearance_path if _progress != null else Appearance.DEFAULT_PATH
	Appearance.apply_saved(rig, path)


## Enables each gated ability exactly when the bound progress has it unlocked.
func apply_unlocks() -> void:
	if _progress == null:
		return
	for ability in _abilities:
		if ability.unlock_id != SkaterAbility.ALWAYS_UNLOCKED:
			ability.enabled = _progress.is_ability_unlocked(ability.unlock_id)


## Paints the rig with [param appearance] (e.g. one fresh from the paint creator).
func apply_appearance(appearance: Appearance) -> void:
	if appearance != null:
		appearance.apply_to(rig)


## Makes the rig see-through (used by the shift phase).
func set_translucent(on: bool) -> void:
	rig.set_phased(on)


## Aims and ticks every enabled ability. Returns the one that owns the movement this
## frame (the last in tree order if several do), or null.
func _tick_abilities(delta: float) -> SkaterAbility:
	var mover: SkaterAbility = null
	var view_forward := -camera.global_basis.z
	for ability in _abilities:
		if not ability.enabled:
			continue
		ability.update_aim(view_forward, heading)
		ability.physics_tick(self, delta)
		if ability.is_controlling_movement():
			mover = ability
	return mover


func _move(delta: float) -> void:
	_push_cooldown_left = maxf(_push_cooldown_left - delta, 0.0)
	_read_trick_input(delta)
	if _airborne:
		velocity += body_gravity() * delta
		if zone_active:
			velocity.y = maxf(velocity.y, -zone_max_fall_speed)
		_air_controls(delta)
		return
	if not _on_ground():
		velocity += body_gravity() * delta
	_revert_spin(delta)
	_ground_controls(delta)
	if _on_ground():
		_apply_ground_velocity()
	else:
		# Just off the ground (the take-off grace): fly on as it left, steered along the
		# heading; rebuilding a flat roll from the speed along a steep slope would add speed.
		var along := _horizontal(velocity).dot(heading)
		velocity.x = heading.x * along
		velocity.z = heading.z * along
	if _jump_pending > 0.0:
		# Pop straight up from whatever the slope gives: never weaker than on flat ground.
		velocity.y = maxf(velocity.y, 0.0) + _jump_pending
		_jump_pending = 0.0
		_popped_this_frame = true
		_jumped = true
		jumped.emit(_jump_pending_charge)


func _ground_controls(delta: float) -> void:
	_steer = 0.0
	var gentle_push := false
	var braking := false
	var back := 0.0
	_manual_controls(delta)
	if input_enabled:
		_steer = Input.get_axis("move_left", "move_right")
		gentle_push = Input.is_action_pressed("move_forward")
		back = Input.get_action_strength("move_backward")
		braking = Input.is_action_pressed("brake")
		if current_manual != NO_TRICK:
			# W / S hold the balance in a manual: no pushing, braking or reversing.
			gentle_push = false
			back = 0.0
		# S rolling forwards brakes; W rolling backwards brakes too.
		braking = braking or (back > 0.0 and _forward_speed > REVERSE_START_SPEED)
		braking = braking or (gentle_push and _forward_speed < -REVERSE_START_SPEED)
		if Input.is_action_pressed("push") and _push_cooldown_left <= 0.0:
			_hard_push()
		_jump_controls(delta)
	_cruising = gentle_push and not braking and _forward_speed < cruise_speed
	_roll_on_slope(delta)
	var reversing := back > 0.0 and not braking and not gentle_push
	if braking:
		_forward_speed = move_toward(_forward_speed, 0.0, brake_deceleration * delta)
	elif reversing:
		# Stopped (or already rolling back), S rides the board backwards at half the
		# gentle push's speed; a stick only part way back rolls slower.
		var target := -cruise_speed * reverse_speed_factor * back
		var rate := cruise_acceleration * reverse_speed_factor * delta
		if _forward_speed < target:
			# Already backwards faster (down a slope): coast like any roll.
			rate = rolling_friction * delta
		_forward_speed = move_toward(_forward_speed, target, rate)
	elif gentle_push and _forward_speed < cruise_speed:
		_forward_speed = minf(_forward_speed + cruise_acceleration * delta, cruise_speed)
	else:
		_forward_speed = move_toward(_forward_speed, 0.0, rolling_friction * delta)
	var speed_ratio := clampf(_forward_speed / max_push_speed, 0.0, 1.0)
	var turn_rate := lerpf(max_turn_rate, min_turn_rate, speed_ratio)
	if rocket_boost.enabled and rocket_boost.boosting:
		turn_rate = maxf(turn_rate, boost_turn_rate)
	_set_drifting(input_enabled and current_manual == NO_TRICK and not zone_active
			and absf(_forward_speed) >= drift_min_speed
			and (Input.is_action_pressed("grab_left") or Input.is_action_pressed("grab_right")))
	if drifting:
		turn_rate = maxf(turn_rate * drift_turn_scale, drift_min_turn_rate)
		_forward_speed = move_toward(_forward_speed, 0.0,
				drift_speed_loss * absf(_steer) * delta)
	heading = heading.rotated(Vector3.UP, -_steer * turn_rate * delta)


## The grab pose a drift holds: the front hand's (Ctrl, heel edge) or the back hand's.
func _drift_grab_pose() -> StringName:
	return &"melon_grab" if Input.is_action_pressed("grab_left") else &"indy_grab"


func _set_drifting(on: bool) -> void:
	if on == drifting:
		return
	drifting = on
	if on:
		drift_started.emit()
	else:
		drift_ended.emit()


## Starts a manual on Q + W / S while rolling, and keeps its balance: the balance falls
## the way it leans, wobbles more the longer it is held, and W / S push it back.
func _manual_controls(delta: float) -> void:
	if not manuals_enabled:
		_manual_asked = NO_TRICK
		_end_manual(true)
		return
	if current_manual != NO_TRICK and not (input_enabled and tricks_enabled):
		_end_manual(true)
		return
	if current_manual == NO_TRICK:
		var jumping := _charging or _jumped or _leaving_floor or _jump_pending > 0.0
		if not (input_enabled and tricks_enabled) or absf(_forward_speed) < manual_min_speed \
				or jumping:
			_manual_asked = NO_TRICK
			return
		if _manual_asked != NO_TRICK:
			_manual_asked_left -= delta
			if _manual_asked_left <= 0.0:
				_start_manual(_manual_asked)
				_manual_asked = NO_TRICK
			return
		if not Input.is_action_pressed(&"trick"):
			return
		var fresh := Input.is_action_just_pressed(&"trick") \
				or Input.is_action_just_pressed(&"move_forward") \
				or Input.is_action_just_pressed(&"move_backward")
		if not fresh:
			return
		var input := Vector2(0.0, Input.get_axis("move_forward", "move_backward"))
		var manual := TrickCatalog.manual_for_input(input)
		if manual != NO_TRICK:
			_manual_asked = manual
			_manual_asked_left = MANUAL_DELAY
		return
	if absf(_forward_speed) < manual_min_speed:
		_end_manual(true)
		return
	_manual_time += delta
	_manual_drift_left -= delta
	if _manual_drift_left <= 0.0:
		_manual_drift_left = 0.45
		_manual_drift = randf_range(-1.0, 1.0) * (manual_wobble
				+ manual_wobble_growth * _manual_time)
	var push := Input.get_axis("move_forward", "move_backward") * manual_control \
			if input_enabled else 0.0
	_manual_balance_speed += (manual_balance * manual_instability + _manual_drift + push) \
			* delta
	_manual_balance_speed *= exp(-1.5 * delta)
	manual_balance += _manual_balance_speed * delta
	if absf(manual_balance) >= 1.0:
		_forward_speed *= bail_speed_factor
		rig.play_landing(false)
		_end_manual(false)


func _start_manual(manual: StringName) -> void:
	current_manual = manual
	_manual_time = 0.0
	_manual_drift_left = 0.0
	manual_balance = randf_range(-0.15, 0.15)
	_manual_balance_speed = 0.0
	manual_started.emit(manual)


func _end_manual(clean: bool) -> void:
	if current_manual == NO_TRICK:
		return
	current_manual = NO_TRICK
	manual_balance = 0.0
	_manual_balance_speed = 0.0
	manual_ended.emit(clean)


## Gravity along a sloped floor speeds the board up down the slope and slows it going up.
## Running out of speed going up, it rolls back down fakie (negative speed), no faster than
## [member max_fakie_speed]. A slope too gentle to beat the rolling friction holds a board
## that stands still.
func _roll_on_slope(delta: float) -> void:
	if not _on_ground():
		return
	# The surface the board moves along: the speed it gains or loses is the height it
	# really goes down or up.
	var normal := _rolling_normal()
	var gravity := body_gravity() * slope_gravity_scale
	# The part of gravity along the floor, along the way the board rolls on it.
	var along_floor := gravity - normal * gravity.dot(normal)
	var pull := along_floor.dot(_ground_tangent())
	if is_zero_approx(pull):
		return
	if pull * _forward_speed < 0.0:
		# Rolling up the slope (either way round): the gentle uphill share.
		pull *= uphill_gravity_scale
	if is_zero_approx(_forward_speed) and absf(pull) <= rolling_friction:
		return
	var rolled := maxf(_forward_speed + pull * delta, -max_fakie_speed)
	if absf(rolled) > max_slope_speed and absf(rolled) > absf(_forward_speed):
		# Downhill past the cap: the slope adds nothing more (speed already over it is kept).
		rolled = signf(rolled) * maxf(absf(_forward_speed), max_slope_speed)
	_forward_speed = rolled


func _hard_push() -> void:
	_push_cooldown_left = push_cooldown
	if _forward_speed < max_push_speed:
		_forward_speed = minf(_forward_speed + push_impulse, max_push_speed)
	rig.play_push()
	pushed.emit()


## During a dash the jump button still charges (pressed or held); a release waits for
## [method _jump_controls] back on the ground to pop.
func _charge_through_dash(delta: float) -> void:
	if _jump_held_from_dialogue or not Input.is_action_pressed("jump"):
		return
	if not _charging:
		_charging = true
		jump_charge = 0.0
	jump_charge = minf(jump_charge + delta / charge_time, 1.0)


## Space starts a charge on the ground; letting go jumps with a charge-weighted velocity.
func _jump_controls(delta: float) -> void:
	if _jump_held_from_dialogue:
		if Input.is_action_pressed("jump"):
			return
		_jump_held_from_dialogue = false
	if Input.is_action_just_pressed("jump"):
		_charging = true
		jump_charge = 0.0
		return
	if not _charging:
		return
	if Input.is_action_pressed("jump"):
		jump_charge = minf(jump_charge + delta / charge_time, 1.0)
		return
	_jump_pending = lerpf(ollie_velocity, spring_velocity, jump_charge)
	_jump_pending_charge = jump_charge
	_charging = false
	jump_charge = 0.0


func _air_controls(delta: float) -> void:
	if not input_enabled:
		_set_grab(NO_GRAB)
		_spin_pending = 0.0
		return
	if tricks_enabled and not _trick_playing() and not zone_active:
		if _buffered_trick != NO_TRICK:
			# A trick asked for before take-off starts only if the air can fit it; one that
			# can't would be a bail on landing the player never chose. One asked for in the
			# air always starts (a late press is the player's own risk).
			if not _buffered_on_ground or air_time_left() >= trick_length(_buffered_trick):
				_start_trick(_buffered_trick)
			else:
				_buffered_trick = NO_TRICK
		else:
			_repeat_held_trick()
	var grabbing := Input.is_action_pressed("grab_left") or Input.is_action_pressed(
		"grab_right")
	# A/D steer: the board and the flight path turn together. Not while Q or E is held (the
	# keys are making a trick then), nor while grabbing (they pick the grab), nor while a
	# grapple hook is stuck (W/A/S/D pump the swing then; steering resumes on release).
	var trick_keys := Input.is_action_pressed("trick") or Input.is_action_pressed(
		"board_trick")
	if not tricks_enabled or zone_active:
		# (In the zone the trick and grab keys stand down; A / D steer.)
		grabbing = false
		trick_keys = false
	if not _is_hooked():
		# While Q / E or a grab is held the keys also pick the trick, so A / D still steer
		# but weaker ([member trick_air_steer]; user 2026-11-29: "Steer while tricking").
		var rate := air_spin_rate * (trick_air_steer if trick_keys or grabbing else 1.0)
		var turn := -Input.get_axis("move_left", "move_right") * rate * delta
		heading = heading.rotated(Vector3.UP, turn)
		var horizontal := _horizontal(velocity).rotated(Vector3.UP, turn)
		velocity.x = horizontal.x
		velocity.z = horizontal.z
		air_turn += turn
	# Q + mouse: the rider and board spin, the flight path stays.
	var limit := max_spin_rate * delta
	var spin := clampf(_spin_pending, -limit, limit)
	_spin_pending = 0.0
	spin_yaw += spin
	air_turn += spin
	_set_grab(_grab_from_input() if tricks_enabled and not zone_active else NO_GRAB)


## True while a grapple hook is stuck (A/D air steering and the camera's drift behind the
## board wait then).
func _is_hooked() -> bool:
	return grapple_ability != null and grapple_ability.enabled and grapple_ability.is_active()


## Turns Q / E presses into a trick request, remembered for [member trick_buffer_time] in
## any state (ground, take-off, air) so the air controls can fire it once airborne:
## [br]- a direction pressed while Q (or E) is held asks at once, after [member chord_time]
##   for a second key to join it (W + A = a diagonal trick);
## [br]- a Q / E press waits [member trick_choose_time] for a fresh direction, then takes
##   the held directions (the latest one, plus a perpendicular one pressed with it). E with
##   no direction is the Pop Shove-it.
func _read_trick_input(delta: float) -> void:
	_clock += delta
	# The buffer waits while another trick is still turning in the air (queued tricks).
	if not (_airborne and _trick_playing()):
		_trick_buffer_left = maxf(_trick_buffer_left - delta, 0.0)
		if is_zero_approx(_trick_buffer_left):
			_buffered_trick = NO_TRICK
	if not input_enabled or not tricks_enabled or zone_active:
		_window_action = &""
		_trick_alone = false
		_dpad_pending.clear()
		return
	if _read_dpad_tricks():
		return
	if _airborne and _trick_playing() and (Input.is_action_just_pressed(&"trick")
			or Input.is_action_just_pressed(&"board_trick")) and _try_retap_upgrade():
		return
	var fresh: Array[StringName] = []
	for action: StringName in DIRECTION_INPUTS:
		if Input.is_action_just_pressed(action):
			_direction_pressed_at[action] = _clock
			fresh.append(action)
	if Input.is_action_just_pressed(&"trick"):
		_trick_down_at = _clock
		_trick_alone = false
	if _trick_alone and not fresh.is_empty():
		_trick_alone = false
	elif _trick_alone and not Input.is_action_pressed(&"trick"):
		# Q tapped (or held) and let go with no direction: the Pop Shove-it.
		_trick_alone = false
		_remember_trick(&"trick", [], true)
		return
	for action in TRICK_ACTIONS:
		if Input.is_action_just_pressed(action):
			_open_window(action, trick_choose_time if fresh.is_empty() else chord_time, fresh)
			return
	if _window_action != &"":
		for action in fresh:
			if not _window_dirs.has(action):
				_window_dirs.append(action)
		if not fresh.is_empty():
			_window_left = minf(_window_left, chord_time)
		_window_left -= delta
		if _window_left <= 0.0:
			_close_window()
		return
	if fresh.is_empty():
		return
	for action in TRICK_ACTIONS:
		if Input.is_action_pressed(action):
			# Q held long enough before the direction: the board trick.
			var held_long := action == &"trick" and _clock - _trick_down_at >= board_hold_time
			_open_window(action, chord_time, fresh, held_long)
			return


## The d-pad tricks: a press waits; let go before [member board_hold_time] it is the flip
## that way, held that long the board trick (a second d-pad direction pressed in
## [member chord_time] joins it: a diagonal). Returns true on the tick a trick is asked for.
func _read_dpad_tricks() -> bool:
	for action: StringName in DPAD_TRICKS:
		if not InputMap.has_action(action) or not Input.is_action_just_pressed(action):
			continue
		if _dpad_pending.is_empty():
			_dpad_down_at = _clock
		if not _dpad_pending.has(action) and _dpad_pending.size() < 2 \
				and _clock - _dpad_down_at <= chord_time:
			_dpad_pending.append(action)
	if _dpad_pending.is_empty():
		return false
	var held := true
	for action: StringName in _dpad_pending:
		held = held and Input.is_action_pressed(action)
	var board := held and _clock - _dpad_down_at >= board_hold_time
	if held and not board:
		return false
	var dirs: Array[StringName] = []
	for action: StringName in _dpad_pending:
		dirs.append(DPAD_TRICKS[action])
	var first: StringName = _dpad_pending[0]
	_dpad_pending.clear()
	if _airborne and _trick_playing() and _try_retap_upgrade():
		return true
	_remember_trick(&"trick", dirs, board)
	# Hold to repeat follows the d-pad button, not the trick button.
	_repeat_action = first
	return true


func _open_window(action: StringName, seconds: float, fresh: Array[StringName],
		board: bool = false) -> void:
	_window_action = action
	_window_left = seconds
	_window_dirs = fresh.duplicate()
	_window_board = board or action == &"board_trick"


## Picks the trick for the window's key and directions and remembers it.
func _close_window() -> void:
	var action := _window_action
	_window_action = &""
	var dirs := _window_dirs if not _window_dirs.is_empty() else _held_chord()
	if action == &"trick" and dirs.is_empty() and not _window_board:
		# Q with no direction yet: hold it for a board trick, or let go for a Pop Shove-it.
		_trick_alone = true
		return
	_remember_trick(action, dirs, _window_board)


## Asks for the trick [param action] does with [param dirs] ([param board]: the board-trick
## family) and remembers it for the hold-to-repeat.
func _remember_trick(action: StringName, dirs: Array[StringName], board: bool) -> void:
	var trick_id := _trick_for(action, dirs, board)
	if trick_id == NO_TRICK:
		return
	_repeat_action = action
	_repeat_dirs = dirs.duplicate()
	_repeat_board = board
	_buffered_trick = trick_id
	_buffered_on_ground = not _airborne
	_trick_buffer_left = trick_buffer_time


## The trick [param action] (Q or E) does with [param dirs] held, or none: a board trick
## for E or when [param board], a flip otherwise.
static func _trick_for(action: StringName, dirs: Array[StringName],
		board: bool = false) -> StringName:
	var input := Vector2.ZERO
	for dir in dirs:
		input += DIRECTION_INPUTS[dir]
	if board or action == &"board_trick":
		return TrickCatalog.board_trick_for_input(input)
	return TrickCatalog.trick_for_input(input)


## The held directions a Q / E press over held keys means: the most recently pressed one,
## plus a held perpendicular one pressed within [member chord_time] of it.
func _held_chord() -> Array[StringName]:
	var latest := &""
	var latest_at := -INF
	for action: StringName in DIRECTION_INPUTS:
		var at: float = _direction_pressed_at.get(action, -INF)
		if Input.is_action_pressed(action) and at > latest_at:
			latest = action
			latest_at = at
	var chord: Array[StringName] = []
	if latest == &"":
		return chord
	chord.append(latest)
	for action: StringName in DIRECTION_INPUTS:
		var at: float = _direction_pressed_at.get(action, -INF)
		var across := absf(DIRECTION_INPUTS[action].dot(DIRECTION_INPUTS[latest])) < 0.5
		if across and Input.is_action_pressed(action) and latest_at - at <= chord_time:
			chord.append(action)
			break
	return chord


## Hold to repeat: with the last trick's key still held, starts [method _held_repeat_trick],
## but only if there is air left to finish it.
func _repeat_held_trick() -> void:
	if _window_action != &"" or _trick_alone:
		return
	var trick_id := _held_repeat_trick()
	if trick_id == NO_TRICK or air_time_left() < trick_length(trick_id):
		return
	_start_trick(trick_id)


## The trick the held trick key repeats: the one for the directions held now, or the last
## trick again when none is held; none once the key is let go.
func _held_repeat_trick() -> StringName:
	if _repeat_action == &"" or not Input.is_action_pressed(_repeat_action):
		return NO_TRICK
	var dirs := _held_chord()
	if dirs.is_empty():
		dirs = _repeat_dirs
	return _trick_for(_repeat_action, dirs, _repeat_board)


## The [StyleZone] opened: a quick burst mid-flight, not a cutscene (user 2026-11-28: "we
## don't want a cutscene mid swing, we want a quick combo, big boost"). The rider keeps all
## their speed and still steers (A / D), is lifted off any rail or wall (no grinding in the
## zone, see [GrindAbility]); gravity eases off ([member zone_gravity_scale], falls capped at
## [member zone_max_fall_speed]) and,
## from the ground, a pop ([member zone_pop_speed]) gives air. Only the zone's notes make
## tricks ([method play_zone_trick]); the trick and grab keys stand down, and every landing
## in the zone counts as clean.
func enter_zone() -> void:
	zone_active = true
	# Off any rail or wall first: a grind owns the movement and would hold the rider down
	# (user 2026-11-29: "if i land as i max the combo i just dont get boost").
	if grind_ability != null and grind_ability.is_active():
		grind_ability.stop_grind(self)
	if _airborne:
		velocity.y = maxf(velocity.y, zone_pop_speed * 0.5)
	else:
		bounce(zone_pop_speed)
	_end_manual(true)


## Plays the zone trick [param trick_id] at once (a note was hit), cutting off any trick
## still turning, and tells the score like any trick ([signal trick_performed]).
func play_zone_trick(trick_id: StringName) -> void:
	current_trick = trick_id
	_trick_elapsed = 0.0
	_buffered_trick = NO_TRICK
	trick_performed.emit(trick_id)


## The zone closed: normal gravity and tricks again, and the orb's slam boosts the rider: up
## at [param launch_speed] m/s and along the ground at [param forward_speed] m/s (or the speed
## they had, if faster) the way the movement keys point (relative to the camera), or straight
## on when none is held. A / D steer the flight as in any air (user: "let me control the
## direction, right now it shoots me straight up").
func exit_zone(launch_speed: float = 0.0, forward_speed: float = 0.0) -> void:
	zone_active = false
	if camera_rig != null:
		camera_rig.front_view = false
	if launch_speed <= 0.0:
		return
	if grind_ability != null and grind_ability.is_active():
		grind_ability.stop_grind(self)
	var direction := _boost_direction()
	var flat := maxf(_horizontal(velocity).length(), forward_speed)
	heading = direction
	velocity.x = direction.x * flat
	velocity.z = direction.z * flat
	bounce(launch_speed)


## Where the movement keys point on the ground, relative to the camera; the heading when none
## is held.
func _boost_direction() -> Vector3:
	var stick := Input.get_vector(&"move_left", &"move_right", &"move_forward",
		&"move_backward") if input_enabled else Vector2.ZERO
	if stick.length() < TrickCatalog.INPUT_DEADZONE or camera_rig == null:
		return heading
	var forward := _horizontal(-camera_rig.global_basis.z).normalized()
	var right := _horizontal(camera_rig.global_basis.x).normalized()
	var direction := right * stick.x - forward * stick.y
	return direction.normalized() if direction.length() > 0.01 else heading


## True while the trick playing will start again the moment it ends (its keys held, air
## left for another), so the rig can flow from one into the next.
func _repeat_coming() -> bool:
	if not _airborne or not _trick_playing() or not input_enabled:
		return false
	if _trick_alone or _held_repeat_trick() != current_trick:
		return false
	var left := trick_length(current_trick) - _trick_elapsed
	return air_time_left() - left >= trick_length(current_trick)


## Runs the trick clock in the air and on the ground (a trick landed far enough through
## finishes its rotation after touch-down).
func _tick_trick(delta: float) -> void:
	if not _trick_playing():
		return
	_trick_elapsed += delta
	if _trick_elapsed >= trick_length(current_trick):
		current_trick = NO_TRICK


func _start_trick(trick_id: StringName) -> void:
	current_trick = trick_id
	_trick_elapsed = 0.0
	if TrickCatalog.SPIN_UPGRADES.has(trick_id):
		_spin_candidate = trick_id
	_buffered_trick = NO_TRICK
	_trick_buffer_left = 0.0
	trick_performed.emit(trick_id)


## Grows the playing trick into [param new_id], picking up where the old one's rotation is
## (a double carries on from the single's turn), and tells the score.
func _upgrade_trick(new_id: StringName) -> void:
	var old := current_trick
	var ratio := _turn_size(old) / maxf(_turn_size(new_id), 0.001)
	var target := SkaterRig.trick_turn(old, trick_progress()) * ratio
	var low := 0.0
	var high := 1.0
	for i in 24:
		var middle := (low + high) * 0.5
		if SkaterRig.trick_turn(new_id, middle) < target:
			low = middle
		else:
			high = middle
	current_trick = new_id
	_trick_elapsed = high * trick_length(new_id)
	trick_upgraded.emit(old, new_id)


## The biggest rotation [param trick_id] makes (radians).
static func _turn_size(trick_id: StringName) -> float:
	var motion: Dictionary = SkaterRig.TRICK_MOTIONS.get(trick_id, {})
	var size := 0.0
	for key in ["body", "roll", "yaw", "pitch"]:
		size = maxf(size, absf(float(motion.get(key, 0.0))))
	return size


## A trick key tapped again while the trick turns: upgrade it if it has a bigger version,
## it is early enough, and there is air left to finish it.
func _try_retap_upgrade() -> bool:
	var upgrade := TrickCatalog.retap_upgrade(current_trick)
	if upgrade == NO_TRICK or trick_progress() > retap_window:
		return false
	if air_time_left() < trick_length(upgrade) * (1.0 - trick_progress() * 0.5):
		return false
	_buffered_trick = NO_TRICK
	_trick_buffer_left = 0.0
	_window_action = &""
	_trick_alone = false
	_upgrade_trick(upgrade)
	return true


func _trick_playing() -> bool:
	return current_trick != NO_TRICK


## True when touching down now would land the trick: none playing, or turned far enough
## round that the board is nearly upright again.
func _trick_landable() -> bool:
	return not _trick_playing() or trick_turn() >= landing_turn_fraction


## The grab the held keys make: Ctrl (front hand) or Alt (back hand), with the direction
## held picking which one.
func _grab_from_input() -> StringName:
	var direction := Input.get_vector("move_left", "move_right", "move_forward",
		"move_backward")
	if Input.is_action_pressed("grab_left") and Input.is_action_pressed("grab_right"):
		return TrickCatalog.both_hands_grab_for(direction)
	if Input.is_action_pressed("grab_left"):
		return TrickCatalog.grab_for(TrickCatalog.GrabSide.LEFT, direction)
	if Input.is_action_pressed("grab_right"):
		return TrickCatalog.grab_for(TrickCatalog.GrabSide.RIGHT, direction)
	return NO_GRAB


func _set_grab(side: StringName) -> void:
	if side == current_grab:
		return
	var previous := current_grab
	current_grab = side
	if previous != NO_GRAB:
		grab_ended.emit(previous)
	if side != NO_GRAB:
		grab_started.emit(side)


func _update_air_state(delta: float) -> void:
	var on_floor := _on_ground()
	if _airborne:
		if on_floor:
			_land()
		else:
			air_time += delta
			air_peak_height = maxf(air_peak_height, global_position.y - _takeoff_height)
		return
	if on_floor:
		_leaving_floor = false
		_jumped = false
		return
	if not _leaving_floor:
		_leaving_floor = true
		_off_floor_time = 0.0
		_takeoff_height = global_position.y
	_off_floor_time += delta
	if _off_floor_time < TAKEOFF_GRACE:
		return
	# A wheel lifting over a bump or a crease is not a take-off: only a jump, a real climb
	# away from the ground, real air under the board or a long enough float are.
	if _jumped or _launch_left > 0.0 or _is_hooked() or velocity.y > HOP_RISE_SPEED \
			or _off_floor_time >= HOP_MAX_TIME or not _ground_within(HOP_GAP):
		_take_off()


## Adds this frame's ability push away from the ground to [member _lift_speed]; it is
## dropped once nothing pushes or the board is off the ground.
func _track_lift(push: Vector3) -> void:
	if _airborne or not _on_ground():
		_lift_speed = 0.0
		return
	var away := push.dot(_ground_normal())
	_lift_speed = _lift_speed + away if away > 0.001 else 0.0


## Rolling on the ground: touching a floor and not launching off a lip.
func _on_ground() -> bool:
	return is_on_floor() and _launch_left <= 0.0


## Rolling over a lip: the surface it now touches falls away ahead much more steeply than
## the slope under the whole board (a kicker's lip, a box's edge, a sharp crest) at speed.
## Then the board flies off on the line it was rolling along instead of being pulled down
## the far side.
func _check_lip() -> void:
	if absf(_forward_speed) < LIP_MIN_SPEED:
		return
	var contact := get_floor_normal()
	var footprint := _ground_normal()
	var rolling := heading * signf(_forward_speed)
	if contact.dot(rolling) <= 0.01 or contact.angle_to(footprint) < LIP_ANGLE:
		return
	if not _floor_contact_ahead(contact, rolling):
		# A face behind the board (the foot of a slope it just rolled down) is no lip.
		return
	var tangent := heading - footprint * heading.dot(footprint)
	if tangent.is_zero_approx():
		return
	velocity = tangent.normalized() * _forward_speed
	_launch_left = LIP_LAUNCH_TIME


## Vert air ([constant VERT_AIR_MIN_DEG]): climbing a steep wall, the board's floor turning
## flatter than the steepest of the climb by [constant VERT_TOP_TURN_DEG] or more means it
## reached the top: it goes straight up. A steep climb that runs into a face too steep to
## ride (a quarter pipe's vertical top) goes straight up there too, with the climb's speed,
## instead of stopping against it. A climb of [constant RAMP_TOP_MIN_DEG] to
## [constant VERT_AIR_MIN_DEG] that turns flatter by [constant LIP_ANGLE] or more (a ramp
## onto a flat deck) launches along the ramp's face, as off a kicker's lip.
func _check_vert() -> void:
	var floor_normal := get_floor_normal()
	var steepness := floor_normal.angle_to(Vector3.UP)
	if ramp_top_launch and _vert_wall != Vector3.ZERO and _hits_vert_top():
		var into := Vector3(_vert_wall.x, 0.0, _vert_wall.z).normalized()
		velocity = Vector3.UP * maxf(_vert_speed, velocity.length()) + into * VERT_DRIFT
		_vert_wall = Vector3.ZERO
		_launch_left = LIP_LAUNCH_TIME
		return
	if velocity.y <= 1.0:   # not climbing: no wall to fly off
		_vert_wall = Vector3.ZERO
		return
	if steepness >= deg_to_rad(RAMP_TOP_MIN_DEG):
		# the steepest of the climb (Godot eases the normal over the coping, so the floor
		# flattens over a few frames)
		if _vert_wall == Vector3.ZERO or steepness >= _vert_wall.angle_to(Vector3.UP):
			_vert_wall = floor_normal
			_vert_at = global_position
		_vert_speed = maxf(_vert_speed if _vert_wall != floor_normal else 0.0, velocity.length())
		if steepness >= deg_to_rad(VERT_AIR_MIN_DEG) \
				or _vert_wall.angle_to(Vector3.UP) - steepness < LIP_ANGLE:
			return
	var wall := _vert_wall
	if wall == Vector3.ZERO:
		return
	var wall_steepness := wall.angle_to(Vector3.UP)
	var vert := wall_steepness >= deg_to_rad(VERT_AIR_MIN_DEG)
	var turn := wall_steepness - steepness
	if turn < (deg_to_rad(VERT_TOP_TURN_DEG) if vert else LIP_ANGLE):
		return
	_vert_wall = Vector3.ZERO
	# A frame's travel is added: fast enough, the board covers more than the reach in one
	# frame and a real coping read as a rounded crest (level 5's mini-ramp at 56 m/s rolled
	# over its coping onto the deck).
	var reach := VERT_TOP_REACH + velocity.length() / float(Engine.physics_ticks_per_second)
	if global_position.distance_to(_vert_at) > reach:
		return   # a rounded crest, not a coping
	if not vert:
		if not ramp_top_launch:
			return
		# Off the top of a ramp onto a deck: away along the ramp's face, as off a lip.
		var speed := maxf(_vert_speed, velocity.length())
		if speed < LIP_MIN_SPEED:
			return
		var face := heading - wall * heading.dot(wall)
		if face.is_zero_approx() or face.y <= 0.0:
			return
		velocity = face.normalized() * speed
		_launch_left = LIP_LAUNCH_TIME
		return
	var into := Vector3(wall.x, 0.0, wall.z).normalized()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var along := flat - into * flat.dot(into)   # sideways along the ramp: kept
	velocity = Vector3.UP * maxf(_vert_speed, velocity.length()) + into * VERT_DRIFT + along
	_launch_left = LIP_LAUNCH_TIME


## True when a steep climb ([member _vert_wall], [constant VERT_AIR_MIN_DEG] or more) has run
## into a face too steep to ride that faces the same way (a quarter pipe's vertical top).
func _hits_vert_top() -> bool:
	if _vert_wall.angle_to(Vector3.UP) < deg_to_rad(VERT_AIR_MIN_DEG) or not is_on_wall():
		return false
	if _vert_speed < LIP_MIN_SPEED \
			or global_position.distance_to(_vert_at) > VERT_TOP_REACH * 3.0:
		return false
	var face := Vector3(_vert_wall.x, 0.0, _vert_wall.z).normalized()
	var blocking := _blocking_normal()
	return not blocking.is_zero_approx() and blocking.dot(face) > 0.7


## True when the floor contact with normal [param contact] touches the board at or ahead
## of its middle, along [param rolling].
func _floor_contact_ahead(contact: Vector3, rolling: Vector3) -> bool:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		for j in hit.get_collision_count():
			if hit.get_normal(j).is_equal_approx(contact):
				return (hit.get_position(j) - global_position).dot(rolling) >= -0.05
	return false


## True when there is ground within [param gap] metres below the board.
func _ground_within(gap: float) -> bool:
	var from := global_position + Vector3.UP * 0.1
	var query := PhysicsRayQueryParameters3D.create(from, global_position - Vector3.UP * gap,
		collision_mask, [get_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Commits the air phase that started [member _off_floor_time] seconds ago.
func _take_off() -> void:
	_airborne = true
	_set_drifting(false)
	_leaving_floor = false
	_charging = false
	jump_charge = 0.0
	air_time = _off_floor_time
	air_peak_height = maxf(global_position.y - _takeoff_height, 0.0)
	air_turn = 0.0
	_spin_candidate = NO_TRICK
	_end_manual(true)
	took_off.emit()


func _land() -> void:
	_airborne = false
	last_air_time = air_time
	air_time = 0.0
	# What carries on is the velocity along the ground landed on (a ramp turns a fall into
	# speed down it, as a transition does).
	var rolling := _along_ground(velocity)
	# Landing flattened the velocity (see [member _velocity_before_move]). On ground that falls
	# away the way the board flies (a transition after vert air, the back of a kicker) the
	# fall itself turns into speed down it, up to [member max_slope_speed] (user 2026-11-29:
	# level 5's half pipe stopped dead on every landing, 29.9 -> 0.5 m/s). Into a face rising
	# ahead it does not (that would throw the board back the way it came).
	var from_fall := _along_ground(_velocity_before_move)
	if from_fall.y < 0.0 and from_fall.length() > rolling.length() \
			and _horizontal(from_fall).dot(_horizontal(_velocity_before_move)) >= 0.0:
		var kept := maxf(rolling.length(), minf(from_fall.length(), max_slope_speed))
		rolling = from_fall.normalized() * kept
	var horizontal := _horizontal(rolling)
	# In the style zone every landing is clean (a note's trick may be mid-turn).
	var clean := _trick_landable() or zone_active
	# A late flip far enough round is caught: it lands, sloppy.
	var caught := not clean and _trick_playing() and trick_turn() >= catch_turn_fraction
	clean = clean or caught
	last_landing_caught = caught
	var save := not clean and grind_ability != null and grind_ability.can_catch(self)
	# Auto-align: the board lines up with the direction of travel, whatever it faced.
	if horizontal.length() >= ALIGN_MIN_SPEED:
		heading = horizontal.normalized()
	_forward_speed = rolling.length()
	if not clean and not save:
		_forward_speed *= bail_speed_factor
		current_trick = NO_TRICK
	elif caught:
		_forward_speed *= catch_speed_factor
		current_trick = NO_TRICK
	_buffered_trick = NO_TRICK
	_trick_buffer_left = 0.0
	_set_grab(NO_GRAB)
	_window_action = &""
	_trick_alone = false
	# A spin left part way round turns back to forward on the ground (see _revert_spin).
	spin_yaw = wrapf(spin_yaw, -PI, PI)
	_spin_pending = 0.0
	var spin_id := TrickCatalog.spin_for_degrees(rad_to_deg(air_turn)) if tricks_enabled \
			else NO_TRICK
	var landed_turn := air_turn
	var spin_candidate := _spin_candidate
	air_turn = 0.0
	if save:
		# Next to a rail: the bail waits (see _tick_grind_save); a grind now saves it.
		_bail_pending_left = grind_save_time
		_spin_candidate = NO_TRICK
		_apply_ground_velocity()
		return
	last_landing_clean = clean
	rig.play_landing(clean)
	_apply_ground_velocity()
	var spun := TrickCatalog.spin_upgrade(_spin_candidate, rad_to_deg(landed_turn)) \
			if clean and tricks_enabled else NO_TRICK
	_spin_candidate = NO_TRICK
	if spun != NO_TRICK:
		trick_upgraded.emit(spin_candidate, spun)
		if absf(rad_to_deg(landed_turn)) < 360.0 - TrickCatalog.SPIN_TOLERANCE_DEG:
			spin_id = NO_TRICK
	if clean and spin_id != NO_TRICK:
		spin_landed.emit(spin_id)
	landed.emit(clean)
	if zone_active:
		# The style zone keeps the rider in the air: touching down pops straight back up.
		bounce(zone_pop_speed)


## A landing held back by the grind save: a grind started in time cancels the bail (the trick
## and combo carry into it); when the time runs out the bail lands as it would have.
func _tick_grind_save(delta: float) -> void:
	if _bail_pending_left <= 0.0:
		return
	if grind_ability != null and grind_ability.grinding:
		_bail_pending_left = 0.0
		return
	_bail_pending_left -= delta
	if _bail_pending_left > 0.0:
		return
	_bail_pending_left = 0.0
	_forward_speed *= bail_speed_factor
	current_trick = NO_TRICK
	last_landing_clean = false
	rig.play_landing(false)
	landed.emit(false)


## On the ground the rider's leftover spin turns back to face forward, easing out.
## Stick-like camera look each physics frame: the arrow keys and the controller's right stick
## always (also mid-trick).
func _tick_look(delta: float) -> void:
	if not input_enabled:
		return
	var arrows := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	# Always the camera, tricks or not: the player must be able to look round mid-trick.
	camera_rig.turn(arrows * arrow_look_scale, delta)


func _revert_spin(delta: float) -> void:
	if is_zero_approx(spin_yaw):
		return
	var step := revert_rate * delta * clampf(absf(spin_yaw) / 0.6 + 0.25, 0.25, 1.0)
	spin_yaw = move_toward(spin_yaw, 0.0, step)


## After an ability let go or pushed: roll on along whatever horizontal velocity it left.
## While a grapple hook is stuck the heading only turns toward it at the grapple's
## [member GrappleAbility.steer_max_rate] (a near-vertical swing's tiny flat part can point
## anywhere from one frame to the next; the board and camera must not whip round with it).
## On the ground the board then rolls on only with the part of that velocity along its
## heading: a hook behind the rider pulls it back toward the anchor, and taking that pull as
## speed along the heading (away from the anchor) stretched the rope further each frame and
## flung the rider (GroundHook).
func _adopt_velocity() -> void:
	var rolling := _along_ground(velocity) if _on_ground() else _horizontal(velocity)
	var horizontal := _horizontal(rolling)
	var speed_now := rolling.length()
	if horizontal.length() > ADOPT_MIN_SPEED:
		var toward := horizontal.normalized()
		if _is_hooked():
			var limit := grapple_ability.steer_max_rate * get_physics_process_delta_time()
			var turn := clampf(heading.signed_angle_to(toward, Vector3.UP), -limit, limit)
			var turned := heading.rotated(Vector3.UP, turn)
			if _on_ground():
				speed_now *= maxf(toward.dot(turned), 0.0)
			toward = turned
		heading = toward
	_forward_speed = speed_now


## On the ground a lone taut grapple rope swings the board round its anchor (donuts): the
## board keeps its own rolling speed (the rope adds none), its heading runs along the circle
## the rope allows on the floor (radius sqrt(L^2 - h^2), h the hand's height over the anchor)
## the way it was already turning, and an over-stretched rope is taken back in at
## [constant ORBIT_REEL_SPEED] m/s. False (nothing done) while the rope is slack, the board
## rolls back in toward the anchor, both hooks hold or the circle is too small.
func _orbit_rope() -> bool:
	var rope := _lone_rope()
	if rope == null:
		return false
	var hand_drop := global_position.y + grapple_ability.fire_height - rope.anchor.y
	var reach := sqrt(maxf(rope.length * rope.length - hand_drop * hand_drop, 0.0))
	var out := _horizontal(global_position - rope.anchor)
	var distance := out.length()
	var delta := get_physics_process_delta_time()
	var speed := absf(_forward_speed)
	# Judged where the board is about to be: the rope catches it a step before the circle.
	if reach < ORBIT_MIN_RADIUS or distance < 0.01 \
			or distance + speed * delta < reach - ORBIT_SLACK:
		return false
	var radial := out / distance
	if heading.dot(radial) < 0.0 and distance <= reach:
		return false
	var round := Vector3.UP.cross(radial)
	var way := signf(heading.dot(round))
	if way == 0.0:
		way = signf(Input.get_axis(&"move_right", &"move_left")) if input_enabled else 0.0
	if way == 0.0:
		way = 1.0
	var radius := move_toward(distance, reach, ORBIT_REEL_SPEED * delta)
	var centre := Vector3(rope.anchor.x, global_position.y, rope.anchor.z)
	var next := centre + radial.rotated(Vector3.UP, way * speed * delta / radius) * radius
	var step := _horizontal(next - global_position)
	if step.length() < 0.000001:
		return false
	heading = step.normalized()
	_forward_speed = step.length() / delta
	return true


## The grapple's rope while exactly one hook is stuck, else null.
func _lone_rope() -> GrappleRope:
	if grapple_ability == null:
		return null
	var stuck: Array[GrappleRope] = []
	for side: int in GrappleAbility.SIDES:
		var rope := grapple_ability.rope(side)
		if rope != null and rope.attached:
			stuck.append(rope)
	return stuck[0] if stuck.size() == 1 else null


## While an ability drives: point the board where the body is going.
## Adds a flat [param push] to the roll: rolling forward, the heading turns toward the roll
## plus the push and the speed is its length; rolling backwards or pushed against the roll
## it only changes the speed along the heading.
func _roll_with_push(push: Vector3) -> void:
	var rolling := heading * _forward_speed + push
	if _forward_speed >= 0.0 and rolling.dot(heading) > 0.0 \
			and rolling.length() > ADOPT_MIN_SPEED:
		heading = rolling.normalized()
		_forward_speed = rolling.length()
	else:
		_forward_speed += push.dot(heading)


func _face_travel() -> void:
	var horizontal := _horizontal(velocity)
	if horizontal.length() > ADOPT_MIN_SPEED:
		heading = horizontal.normalized()


## Rolling into a wall: the board turns along it and keeps the speed along it (a glancing
## touch costs little, head-on stops it), once, so it slides on along the wall instead of
## scraping into it frame after frame. Overhanging art counts as a wall too (a contact facing
## down: the foot of a tree, a hand's fingers, a fire's hull): the body wedged under it
## between floor and overhang, and with only walls turning the board, it pushed on into the
## overhang forever, stuck in place with the board still rolling.
func _glance_off_wall() -> void:
	var wall := _blocking_normal()
	if wall.is_zero_approx():
		return
	var rolling := heading * signf(_forward_speed)
	var into := rolling.dot(wall)
	if into >= -0.01:
		return
	var along := rolling - wall * into
	if along.length() < 0.05:
		_forward_speed = 0.0
		return
	_forward_speed *= along.length()
	heading = along.normalized() * signf(_forward_speed)


## The flat (unit) normal of the wall or overhang the last move pushed into hardest against
## the roll; zero when none blocks it. A contact facing straight down (a flat ceiling) has
## no flat part to turn along and blocks nothing sideways.
func _blocking_normal() -> Vector3:
	var rolling := heading * signf(_forward_speed)
	var best := Vector3.ZERO
	var best_into := INF
	for i: int in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if normal.angle_to(up_direction) <= floor_max_angle + 0.01:
			continue
		var flat := _horizontal(normal)
		if flat.length() < 0.05:
			continue
		flat = flat.normalized()
		var into := rolling.dot(flat)
		if into < best_into:
			best_into = into
			best = flat
	return best


## On the ground the board rolls along the surface ([method _ground_tangent]); just off it
## (the take-off grace) it keeps its flat roll and falls.
func _apply_ground_velocity() -> void:
	if _is_hooked():
		# On a hook the rope owns the height: roll flat along the heading, keep the rest.
		velocity.x = heading.x * _forward_speed
		velocity.z = heading.z * _forward_speed
		return
	if _on_ground():
		# What an ability adds lifting it off the ground (a hook's pull) is kept; the rest
		# rolls along it.
		velocity = _ground_tangent() * _forward_speed + _ground_normal() * _lift_speed
		return
	velocity.x = heading.x * _forward_speed
	velocity.z = heading.z * _forward_speed


## The heading laid onto the floor under the board (unit length): the way it rolls on a
## slope. The flat heading off the floor.
func _ground_tangent() -> Vector3:
	if not _on_ground():
		return heading
	var normal := _rolling_normal()
	var tangent := heading - normal * heading.dot(normal)
	if tangent.is_zero_approx():
		return heading
	return tangent.normalized()


## The slope the board rolls on, as smooth as a deck spanning the ground: the normals under
## its nose, tail, sides and centre (short rays straight down, [constant FOOTPRINT]) are
## averaged, so a bumpy mesh (terrain triangles, a ledge's rounded corner) reads as the
## surface the whole board sits on, and a ramp face just ahead counts from the first
## touch. It is never eased over time: a lagging slope would peel the board off a curve
## at speed (the rider's tilt is eased instead, [member ground_tilt_rate]). Over nothing
## (past a ledge) the ground counts as flat. Read once per physics frame.
func _ground_normal() -> Vector3:
	var frame := Engine.get_physics_frames()
	if frame == _ground_normal_frame:
		return _ground_normal_cached
	_ground_normal_frame = frame
	if not is_inside_tree():
		return _ground_normal_cached
	_ground_normal_cached = _footprint_normal()
	return _ground_normal_cached


## The average ground normal under the board's footprint (straight up over nothing).
func _footprint_normal() -> Vector3:
	var space := get_world_3d().direct_space_state
	var side := Vector3.UP.cross(heading).normalized()
	var sum := Vector3.ZERO
	for spot: Vector2 in FOOTPRINT:
		var at := global_position + heading * spot.x + side * spot.y
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * GROUND_RAY_LIFT,
			at - Vector3.UP * GROUND_RAY_DEPTH, collision_mask, [get_rid()])
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var normal := (hit["normal"] as Vector3).normalized()
		if normal.angle_to(Vector3.UP) <= floor_max_angle + 0.01:
			sum += normal
	if sum.is_zero_approx():
		return Vector3.UP
	return sum.normalized()


## The plane the board moves along this frame: the surface it touches, so no speed is lost
## pushing into it, unless that contact falls away ahead much steeper than the ground
## under the whole board (a ledge's rounded corner, a crease going over a crest): then the
## board's own slope ([method _ground_normal]), so it does not dive over the edge.
func _rolling_normal() -> Vector3:
	var footprint := _ground_normal()
	if not _on_ground():
		return footprint
	var contact := get_floor_normal()
	var rolling := heading * signf(_forward_speed)
	if contact.dot(rolling) > 0.01 and contact.angle_to(footprint) > CONTACT_TRUST_ANGLE:
		return footprint
	return contact


## [param vector] without its part into the floor under the board (all of it off the floor).
func _along_ground(vector: Vector3) -> Vector3:
	if not _on_ground():
		return vector
	var normal := _ground_normal()
	return vector - normal * vector.dot(normal)


## Moves the rig (not the body) back out of any wall it is drawn into while airborne
## ([member keep_drawn_clear]); eases the shift back to nothing otherwise.
func _keep_drawn_clear(delta: float) -> void:
	var basis := global_basis.orthonormalized()
	var target := Vector3.ZERO
	var grinding := grind_ability != null and grind_ability.is_active()
	if keep_drawn_clear and not grinding and is_inside_tree():
		target = basis.inverse() * _drawn_clearance(basis * _clear_offset)
	# Out of a wall at once (a flip turns fast); back onto the body eased.
	var eased := target if target.length() >= _clear_offset.length() \
			else _clear_offset.lerp(target, 1.0 - exp(-CLEAR_RATE * delta))
	rig.position += eased - _clear_offset
	_clear_offset = eased


## How far (world) to move the drawn rider, without the [param shift] it has now, so no bone
## or deck corner is past a surface seen from the capsule's axis.
func _drawn_clearance(shift: Vector3) -> Vector3:
	if _clear_skeleton == null:
		_clear_skeleton = rig.find_child("Skeleton3D", true, false) as Skeleton3D
		_clear_deck = rig.find_child("Deck", true, false) as MeshInstance3D
	var points := PackedVector3Array()
	if _clear_skeleton != null:
		var xform := _clear_skeleton.global_transform
		for bone: int in _clear_skeleton.get_bone_count():
			points.append(xform * _clear_skeleton.get_bone_global_pose(bone).origin)
	if _clear_deck != null:
		var box := _clear_deck.get_aabb()
		for i: int in 8:
			points.append(_clear_deck.global_transform * box.get_endpoint(i))
	var space := get_world_3d().direct_space_state
	var base := global_position
	var capsule := body_shape.shape as CapsuleShape3D
	var top := base.y + body_shape.position.y + (capsule.height * 0.5 if capsule != null else 1.0)
	var best := Vector3.ZERO
	var low := base.y + CLEAR_LOW
	for point: Vector3 in points:
		var at := point - shift
		# On the ground the board and feet sit on the floor: only what is above them counts.
		if not _airborne and at.y < low:
			continue
		var from := Vector3(base.x, clampf(at.y, low, top), base.z)
		var way := at - from
		if way.length() < 0.01:
			continue
		var query := PhysicsRayQueryParameters3D.create(from, at, collision_mask, [get_rid()])
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var direction := way.normalized()
		var depth := (at - (hit["position"] as Vector3)).dot(direction) + CLEAR_MARGIN
		var push := -direction * depth
		if push.length() > best.length():
			best = push
	return best.limit_length(CLEAR_MAX)


## The rider and camera glide over the body's small bumps: the drawn position follows a
## smoothed velocity of the body (so it never trails behind at speed) and is pulled back
## onto the body ([member visual_smoothing]), never more than [constant VISUAL_SLACK] m
## off it. A jump of the body (spawn, portal, respawn) or a grind snaps it back on.
func _smooth_visual(delta: float, exact: bool) -> void:
	var body := global_position
	var moved := body - _last_body_position
	_last_body_position = body
	_last_step = moved.length()
	# Standing still the rider is drawn exactly on the body (painting it, a cutscene): no
	# easing left creeping on.
	var still := moved.length() < STILL_STEP and not _airborne
	# Only rolling on the ground is smoothed: jumps, launches and swings stay crisp.
	var free := _airborne or _is_hooked() or not is_on_floor()
	if free and _visual_started and moved.length() <= VISUAL_TELEPORT:
		_visual_velocity = moved / maxf(delta, 0.0001)
		_visual_position += moved
		_visual_position = _visual_position.lerp(body, 1.0 - exp(-VISUAL_AIR_CATCHUP * delta))
		_visual_position = body + (_visual_position - body).limit_length(VISUAL_SLACK)
	elif not _visual_started or exact or still or visual_smoothing <= 0.0 \
			or moved.length() > VISUAL_TELEPORT:
		_visual_started = true
		_visual_position = body
		_visual_velocity = moved / maxf(delta, 0.0001) if _visual_started else Vector3.ZERO
	else:
		var real := moved / maxf(delta, 0.0001)
		_visual_velocity = _visual_velocity.lerp(real, 1.0 - exp(-visual_smoothing * 1.6 * delta))
		_visual_position += _visual_velocity * delta
		_visual_position = _visual_position.lerp(body, 1.0 - exp(-visual_smoothing * delta))
		var off := _visual_position - body
		if off.length() > VISUAL_SLACK:
			_visual_position = body + off.normalized() * VISUAL_SLACK
	var offset := global_basis.orthonormalized().inverse() * (_visual_position - body)
	rig.position += offset - _rig_offset
	_rig_offset = offset


## Faces the body along [member heading]. A turn faster than steering can make (a landing
## lining up, a wall glance, a push from an ability or a magnet) is taken by the body at once
## but the drawn rider trails it ([member _yaw_lag]); a jump of the body (spawn, portal) or
## a grind placing it does not trail.
func _turn_body(delta: float, mover: SkaterAbility) -> void:
	var yaw := atan2(-heading.x, -heading.z)
	var turn := wrapf(yaw - rotation.y, -PI, PI)
	var steering := maxf(max_turn_rate, maxf(boost_turn_rate, air_spin_rate)) * delta * 1.5
	var placed := mover != null and mover.places_body_directly()
	var jumped := global_position.distance_to(_last_body_position) > VISUAL_TELEPORT
	if placed or jumped:
		_yaw_lag = 0.0
	elif absf(turn) > steering:
		_yaw_lag = clampf(_yaw_lag - turn, -PI, PI)
	rotation.y = yaw


## In the air (no ability driving, no hook stuck) the board turns to face where it flies:
## anything that bends the flight from outside the skater (a portal's pull, a launch lane, a
## bump) left the heading where it was, so the board flew on sideways (BoardFacesTravel).
## Flying backwards (fakie) stays backwards. Not a spin: [member air_turn] is untouched.
func _face_flight(delta: float, mover: SkaterAbility) -> void:
	if not _airborne or mover != null or _is_hooked():
		return
	var flat := _horizontal(velocity)
	if flat.length() < FLIGHT_FACE_MIN_SPEED:
		return
	var toward := flat.normalized()
	if heading.dot(toward) < 0.0:
		toward = -toward
	var turn := heading.signed_angle_to(toward, Vector3.UP)
	heading = heading.rotated(Vector3.UP, turn * (1.0 - exp(-FLIGHT_FACE_RATE * delta)))


## Radians the drawn board turns from the heading to face the flight on a grapple rope
## (folded: a swing coming back rides backwards rather than whipping round); 0 off it.
func _rope_face_target() -> float:
	if not _airborne or not _is_hooked():
		return 0.0
	var flat := _horizontal(velocity)
	if flat.length() < FLIGHT_FACE_MIN_SPEED:
		return 0.0
	var angle := heading.signed_angle_to(flat.normalized(), Vector3.UP)
	if angle > PI * 0.5:
		angle -= PI
	elif angle < -PI * 0.5:
		angle += PI
	return angle


## The rider leans with the ground under the board, and straightens up in the air. The tilt
## goes on top of the rig's own spin ([method SkaterRig.set_spin]).
func _tilt_rig(delta: float) -> void:
	var up := Vector3.UP
	if grind_ability != null and grind_ability.wall_riding:
		# Riding a wall: the board laid against it.
		up = grind_ability.wall_rig_up()
	elif _on_ground() and not _airborne:
		up = _ground_normal()
	# Eased in world space: the board turning (steering, a wall glance, a landing lining up)
	# never swings the tilt round with it.
	# A normalized lerp: Vector3.slerp trips on nearly parallel vectors (level ground).
	var eased := _rig_up.lerp(up, clampf(ground_tilt_rate * delta, 0.0, 1.0))
	_rig_up = up if eased.is_zero_approx() else eased.normalized()
	if _last_step < STILL_STEP and not _airborne:
		_rig_up = up
	var local_up := (global_basis.orthonormalized().inverse() * _rig_up).normalized()
	var tilt := Basis.IDENTITY
	var axis := Vector3.UP.cross(local_up)
	if axis.length() > 0.0001:
		tilt = Basis(axis.normalized(), Vector3.UP.angle_to(local_up))
	_yaw_lag *= exp(-YAW_CATCHUP * delta)
	_rope_face_yaw = lerp_angle(_rope_face_yaw, _rope_face_target(),
		1.0 - exp(-ROPE_FACE_RATE * delta))
	# A drift kicks the tail out: the board points further into the turn than it travels.
	var slide := -_steer * drift_angle if drifting and not _airborne else 0.0
	_drift_yaw = lerp_angle(_drift_yaw, slide, 1.0 - exp(-10.0 * delta))
	var yaw := spin_yaw + _yaw_lag + _rope_face_yaw + _drift_yaw
	rig.basis = (tilt * Basis(Vector3.UP, yaw)).scaled(rig.scale)


func _update_rig() -> void:
	# A still pose held for the paint screen or free cam is not ridden over.
	if rig.holding_photo_pose():
		return
	var lean := 0.0 if _airborne else _steer
	rig.set_lean(lean * clampf(_forward_speed / max_push_speed, 0.0, 1.0))
	rig.set_crouch(jump_charge if _charging else 0.0)
	rig.set_trick_chain(_repeat_coming())
	rig.set_trick(current_trick, trick_progress())
	rig.set_spin(spin_yaw)
	rig.set_airborne(_airborne)
	rig.set_cruising(_cruising and not _airborne)
	rig.set_grab(current_grab)
	rig.set_drift(_drift_grab_pose() if drifting and not _airborne else &"", _steer)
	rig.set_grind(grind_ability.riding_meter(), grind_ability.balance)
	rig.set_grind_trick(GrindTricks.pose(grind_ability.grind_trick)
			if grind_ability.grinding else Vector3.ZERO)
	rig.set_manual(current_manual, manual_balance)


func _refresh_abilities() -> void:
	_abilities.clear()
	for child in get_children():
		var ability := child as SkaterAbility
		if ability != null:
			ability.input_enabled = input_enabled
			_abilities.append(ability)
	apply_unlocks()


func _on_progress_level_changed(_level: int) -> void:
	apply_unlocks()


static func _horizontal(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)


## A flat, normalized copy of [param direction], or [param fallback] if it has no length.
static func _flat(direction: Vector3, fallback: Vector3) -> Vector3:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.is_zero_approx():
		return fallback
	return flat.normalized()
