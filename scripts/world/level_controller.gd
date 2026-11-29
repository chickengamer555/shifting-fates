class_name LevelController
extends Node3D
## Root script of a gameplay level: puts the skater at the spawn, runs the level's dialogue
## and opens the portal once the gods are appeased.
##
## A level scene instances its art (from [code]Assets/[/code]) and adds a [Marker3D]
## [code]SpawnPoint[/code], a [Portal], an optional [code]UI/DialogueBox[/code] and any
## [InvisibleBarrier]s on top. On ready the controller:
## [br]- reuses a [Skater] found in the art, or instances one, places it at the spawn and
##   binds it to [member game_state] for its ability unlocks;
## [br]- turns off any camera the art brought along and looks through the skater's camera;
## [br]- hands the skater to every [InvisibleBarrier] so their dots react to it, and keeps
##   the skater camera's spring arm from bumping into them;
## [br]- creates [member goal] from [member game_state] and a [ScoreKeeper] scoring the
##   skater into it, and binds the [Hud] (when its scene exists) to both;
## [br]- mounts an [AudioBridge] so the skater and combo are heard;
## [br]- plays the [DialogueSequence] [member dialogue_id], with a [DialogueVoice] for the gods.
## [br]The HUD is hidden while any dialogue is on screen, so it never sits under the text.
## [br]Tricks are the gods' to give ([member trick_gate]): open, closed (the intro) or given
## when the level's opening dialogue ends (the tutorial), which [method GameState.grant_ability]
## records so they stay given. Without [member scoring] nothing scores (no combo, no points)
## and the HUD shows no score, goal or combo.
## Every dialogue the player reads is a cutscene ([method set_cutscene]): the skater is
## frozen until it ends; only the passive portal remarks leave it riding.
## [br]Reaching the goal opens the portal. Riding through it (the camera following the
## skater through the opening, or [constant CROSSING_TIMEOUT] after the skater rode in)
## advances the level (when [member advances_level]), saves, and emits
## [signal level_completed] for the game flow.
## [br]Reaching the goal is announced: the [PortalBanner] says "PORTAL UNLOCKED" across the
## top of the screen, the holy unlock sound ([member unlock_sound]) plays and, once the banner
## has shown, the gods remark on it: the [code]portal_<level_number>[/code] dialogue, if it
## is authored, plays passively (it moves on by itself and takes no input, so jumping and
## grappling carry on; see [member DialogueBox.passive]).
## [br]Portals never close: the exit portal is already open at start when the player has
## passed this level before ([member level_number] below [member GameState.current_level]),
## in the test hub ([member GameState.unlock_all]) and once the game is beaten
## ([member GameState.game_beaten]) (user 2026-11-29: "when using test hub all the portals are
## all unlocked (same with once you beat game)").
## [br]Otherwise the exit opens only when the point goal is met AND every course
## ([TimeTrial], [member trials]) in the level has been ridden inside its time limit (user
## 2026-11-29: "to unlock the portal not only do you have to do the score challenge but all
## the time trial course"); practice courses ([member TimeTrial.practice]) do not count. When
## the goal is met with courses left, the banner says [constant COURSES_LEFT_TEXT].
## [br]The level art may carry a [code]Spawn[/code] and a [code]Portal[/code] marker
## ([member art_spawn_path], [member art_portal_path]). Then the way in, an always-open,
## not enterable [Portal] onto [member previous_art] ([code]ArrivalPortal[/code]), stands at
## [code]Spawn[/code], the skater starts a few metres in front of it heading for the
## [code]Portal[/code] marker, and the exit portal stands at that marker, facing the same
## way ([PortalPlacement] has the rule). Without markers the scene's
## [code]SpawnPoint[/code] and [code]Portal[/code] stay where they are.
## [br]Riding through is seamless and works both ways, through either face of a portal. When
## the player rides into an open portal (exit or way in) and the camera then passes through
## its opening, the level is left: through the exit forwards ([signal level_completed],
## [member exit_handoff]), through the way in back to the previous world
## ([signal level_left_back], [member back_handoff]). The handoff records the pose relative
## to the opening; the level arrived in puts the player out of the matching portal the same
## way ([method arrive_through] out of its way in, [method arrive_back_through] out of its
## exit), on the same side. A portal just ridden out of waits until the skater has left its
## trigger before it can be ridden again, so arriving never bounces straight back.
## [br]A level can be built ahead of time while another is played: made [member dormant]
## before it enters the tree, it builds everything but stays frozen (processing off, no
## sound, no dialogue, its portal views not drawn) until [method activate];
## [method deactivate] puts a level back to sleep. The game flow keeps the next and the
## previous level ready like this, so crossing a
## portal costs no loading.

## The player rode through the open portal. Progress is already saved, and
## [member exit_handoff] holds how they went through.
signal level_completed
## The player rode back through the way in. [member back_handoff] holds how.
signal level_left_back
## The exit portal opened (the goal was met, or it was open from the start). The game flow
## starts loading the next level then, so riding through needs no wait.
signal exit_opened
## A paint screen opened by [method open_repaint] closed (Done): the look is saved and shown.
signal repaint_finished

## When the player may do tricks in a level: always, never, or once the gods give them at
## the end of the level's opening dialogue (and on any later visit).
enum TrickGate { OPEN, CLOSED, AFTER_DIALOGUE }

const GAME_STATE := preload("res://autoload/game_state.gd")
const SKATER_SCENE := preload("res://scenes/player/skater.tscn")
## Instanced into the UI layer only if the file exists.
const HUD_SCENE_PATH := "res://scenes/ui/hud.tscn"
## Group every level joins; the pause menu finds the one on show here for Repaint.
const LEVEL_GROUP := &"levels"
## The paint screen Repaint opens (loaded when needed).
const REPAINT_SCENE_PATH := "res://scenes/paint/paint_creator.tscn"
const REPAINT_NODE_NAME := &"Repaint"
const PORTAL_SCENE := preload("res://scenes/world/portal.tscn")
## The way in's node: placed in the level scene, or made from the art's markers.
const ARRIVAL_PORTAL_NAME := ^"ArrivalPortal"
## The holy sound of a portal unlocking (made from the user's Sfx/Portal unlock.mp3).
const UNLOCK_SOUND := preload("res://Sfx/portal_unlock_holy.ogg")
const UNLOCK_SOUND_DB := -4.0
const UNLOCK_SOUND_BUS := &"SFX"
## The banner when the goal is met but courses are left to clear.
const COURSES_LEFT_TEXT := "CLEAR THE COURSE"
## Dialogue id of the gods' remarks when level N's portal unlocks: "portal_N".
const UNLOCK_DIALOGUE_FORMAT := "portal_%d"
## Keys of a handoff ([member exit_handoff], [method arrive_through]). Poses and directions
## are relative to the portal's opening, so they carry from one world to the next.
const HANDOFF_SKATER := &"skater"
const HANDOFF_VELOCITY := &"velocity"
const HANDOFF_HEADING := &"heading"
const HANDOFF_SPEED := &"speed"
const HANDOFF_CAMERA_BASIS := &"camera_basis"
const HANDOFF_CAMERA_PITCH := &"camera_pitch"
## The camera rig's pivot position, the camera's place on its arm and its field of view, so
## the first frame in the next world is seen from exactly where the last one in this world was.
const HANDOFF_CAMERA_PIVOT := &"camera_pivot"
const HANDOFF_CAMERA_OFFSET := &"camera_offset"
const HANDOFF_CAMERA_FOV := &"camera_fov"
## The camera arm's length, pulled in while following the rider through.
const HANDOFF_ARM_LENGTH := &"arm_length"
## The grapple hooks attached while riding through: [{side, anchor (opening frame), length}].
const HANDOFF_HOOKS := &"hooks"
## True when the rider went through in the air: it comes out still flying, its motion kept
## (a floor-lying portal is ridden through falling or rising; the ground code would flatten
## that and drop the rider straight back in).
const HANDOFF_AIRBORNE := &"airborne"
## What a hook sticks to in the world seen through a portal (as the grapple's own aim).
const HOOK_MASK := PhysicsLayers.WORLD_MASK | PhysicsLayers.PHASEABLE_MASK
## Coming out of a portal sunk in art (the pose is kept relative to the opening, so a rider
## who went low through a floating exit comes out below the floor a way in stands on), the
## rider is put on the surface found this far (m) above its feet.
const ARRIVAL_LIFT := 3.0
## Seconds a field of view carried through a portal (a speed kick) takes to settle back.
const FOV_SETTLE_SECONDS := 0.3
## The crossing is checked after everything else has moved in a physics step, so the frame
## on which the camera first passes the opening is already drawn in the next world.
const CROSSING_CHECK_PRIORITY := 1000
## Marks the rider in the stencil buffer while riding through, so the portal surface never
## hides the part of the rider already through (see portal_rider_mask.gdshader).
const RIDER_MASK_SHADER := preload("res://scenes/world/shaders/portal_rider_mask.gdshader")
## Seconds a ride into a portal waits for the camera to follow through once the rider is no
## longer through the opening; then it is called off (the player turned back inside it).
const CROSSING_TIMEOUT := 2.0
## Seconds after the rider's body went through by which the level is left even if the
## camera has not come through yet (it always has, the arm being pulled in).
const CROSSING_LIMIT := 1.0
## The camera's near plane counts as touching the opening this close to it (m).
const NEAR_MARGIN := 0.01

## Points this level needs to open its exit; -1 takes [method GameState.point_goal]. 0: the
## exit unlocks by itself (banner, sound and remarks as usual) once the opening dialogue
## has been read (user 2026-11-27, level 4: "0 score it should auto unlock the portal").
@export var point_goal: int = -1
## Id of the [DialogueSequence] played on entering, e.g. [code]&"level_1"[/code]. Empty: none.
@export var dialogue_id: StringName = &""
## False for levels before the first numbered level (the intro), which must not advance.
@export var advances_level: bool = true
## Instance the HUD when its scene exists. Tests turn it off.
@export var show_hud: bool = true
## Kept for old scenes: every dialogue the player reads is a cutscene now (skater frozen,
## HUD hidden), whatever this says.
@export var freeze_during_dialogue: bool = false
@export var spawn_point_path: NodePath = ^"SpawnPoint"
@export var portal_path: NodePath = ^"Portal"
@export var ui_layer_path: NodePath = ^"UI"
@export var dialogue_box_path: NodePath = ^"UI/DialogueBox"
## Marker in the level art where the player arrives through the way in.
@export var art_spawn_path: NodePath = ^"Art/Spawn"
## Marker in the level art where the exit portal stands.
@export var art_portal_path: NodePath = ^"Art/Portal"
## The previous world's art, seen through the way in. Null: no way-in portal.
@export var previous_art: PackedScene = null
## This level's number in [GameState] (1 for level 1); 0 when it has none.
@export var level_number: int = 0
## When tricks may be done here (see [enum TrickGate]).
@export var trick_gate: TrickGate = TrickGate.OPEN
## Moves score here (combo, points). Off: nothing scores and the HUD shows no score.
@export var scoring: bool = true
## Names of see-through art bodies that keep their whole collision instead of colliding only
## where drawn ([SeeThroughCollision]): level 6's Tower of Babel, "Rock Spire" (user
## 2026-11-28, "you can easily clip in and out of it"; picked "fully solid").
@export var solid_art: PackedStringArray = PackedStringArray()
## A way in hung high over the floor (level 7's, 54 m up so the Rock Spire's exit looks up
## at the island's underside): the rider starts, and comes out of it, standing on the floor
## straight under where it would be, keeping its flat speed (user 2026-11-29: "land them on
## the floor" instead of a 54 m drop).
@export var way_in_lands_on_floor: bool = false
## Grapple hooks in steep walls zip up just off the wall and pop ([member GrappleAbility.wall_zip]):
## on for level 6, whose Tower of Babel is a sheer column climbed only by grapple (user
## 2026-11-28: "i keep just getting forced into the tower and couldnt climb well"; picked
## "wall zip + pop").
@export var wall_zip: bool = false
## While [member wall_zip] is on, the camera may look up this steeply (radians): from beside
## a sheer wall the usual limit only reaches ~15 m up it. Measured on level 6's tower: 6 hooks
## to the top with this and the pop, 19-20 with only one of them.
@export var wall_zip_max_pitch: float = 1.4
## The level's tutorial course ([TutorialCourse]), if it has one. Lines of the level's
## dialogue with a [member DialogueLine.course_step] are not read out with the rest: once the
## rest has been read, the course teaches them one at a time, on the fly (skipped once the
## game is beaten). While it has lessons left the portal stays shut, goal or not (and see
## [member course_teaches_hooks]).
@export var course_path: NodePath = ^"Course"
## The course teaches the grapple: while it has lessons left every hook is free and combos
## score nothing ([member ScoreKeeper.unlimited_free_hooks], [member ScoreKeeper.banks_points]);
## when the lessons end the score and combo start over ([method ScoreKeeper.reset_score]).
@export var course_teaches_hooks: bool = false
## Step id -> the node (from this level, usually its art) the course's arrow points at.
@export var course_targets: Dictionary[StringName, NodePath] = {}
## More exits than [member portal], each leading to a scene of its own: the exit portal's
## node path -> the scene it opens into (level 8: the gold portal -> the gold ending). They
## open with [member portal] ([method open_portal]) and ride like it; the game flow builds
## every one's scene ahead and goes to the one ridden through ([method next_scene_path]).
@export var exit_scenes: Dictionary[NodePath, String] = {}

## Progress store. Defaults to the [code]GameState[/code] autoload; tests inject their own.
var game_state: GAME_STATE = null
## The player's body in this level.
var skater: Skater = null
## Points needed to open the portal on this level.
var goal: LevelGoal = null
## Scores the skater's moves into [member goal].
var score_keeper: ScoreKeeper = null
var portal: Portal = null
## The exits named in [member exit_scenes] (not [member portal]).
var other_exits: Array[Portal] = []
## The exit the player rode out through, or null (see [method next_scene_path]).
var exit_taken: Portal = null
## The always-open way in at the art's [code]Spawn[/code] marker, when there is one.
var arrival_portal: Portal = null
## How the player rode out through the exit (see [method arrive_through]); empty until then.
var exit_handoff: Dictionary = {}
## Set before the level enters the tree to have the player come out of the way in as they
## went into the previous world's exit: same speed, heading and view. Empty: a normal start.
var arrival_handoff: Dictionary = {}
## With [member arrival_handoff]: true when the player comes back from the next world, out
## of this level's exit, instead of out of its way in.
var arrival_via_exit: bool = false
## How the player rode back through the way in; empty until then.
var back_handoff: Dictionary = {}
## True while the level is built but asleep (see the class notes). Set before it enters the
## tree to build it asleep.
var dormant: bool = false
var dialogue_box: DialogueBox = null
## The HUD instance, when one was mounted.
var hud: Hud = null
## Forwards the skater and the combo to the [code]AudioDirector[/code].
var audio_bridge: AudioBridge = null
## Voices the gods' lines of the level's dialogue, once the dialogue starts.
var dialogue_voice: DialogueVoice = null
## The "PORTAL UNLOCKED" banner, mounted in the UI layer.
var portal_banner: PortalBanner = null
## Plays the holy unlock sound when the goal is reached.
var unlock_sound: AudioStreamPlayer = null

var _completed: bool = false
## The portal being ridden through (the skater is in its trigger), or null.
var _crossing: Portal = null
## Which side of [member _crossing]'s opening the camera started on (+1 or -1).
var _crossing_side: float = 0.0
## Seconds left for the camera to pass through.
var _crossing_left: float = 0.0
## True when the camera was on its starting side of the opening on the last step.
var _crossing_ahead: bool = false
## Portals that may be ridden into; one just ridden out of waits until the skater leaves it.
var _armed: Dictionary[Portal, bool] = {}
## False from coming out of a portal until the skater first touches a floor: until then the
## portal it came out of stays unarmed, so a rider popped out of a floor-lying portal who
## falls back onto it drops through to the ground instead of bouncing between the worlds.
var _landed_since_out: bool = true
## The rider's body centre in each portal's opening frame on the last physics step.
var _rider_was: Dictionary[Portal, Vector3] = {}
## Seconds since the rider's body went through [member _crossing].
var _crossing_age: float = 0.0
## The portal the player came out of, whose plane the camera arm is kept clear of.
var _arm_hold: Portal = null
## The camera arm's own length.
var _arm_length: float = 0.0
## The gentle magnet of the open portals (on the skater).
var portal_pull: PortalPull = null
## The skater's grapple once found (see [method grapple]).
var _grapple: SkaterAbility = null
## True once the dialogue has been started (it runs once per level, not on every return).
var _dialogue_started: bool = false
## True while the dialogue playing was started as a cutscene.
var _dialogue_is_cutscene: bool = false
## True while a cutscene holds the skater still ([method set_cutscene]).
var _holding_skater: bool = false
## The portal remarks waiting to play (the banner is still up, or other dialogue is on).
var _unlock_lines: DialogueSequence = null
## True while the portal remarks play (they do not end the level's own dialogue).
var _unlock_lines_playing: bool = false
## The paint screen Repaint opened, or null; and whether the HUD showed before it.
var _repaint: PaintCreator = null
var _hud_before_repaint: bool = false
## Whether the dialogue box showed before Repaint hid it.
var _dialogue_before_repaint: bool = false
## The camera on show when Repaint opened (a cutscene's, or the skater's), shown again after.
var _camera_before_repaint: Camera3D = null
## The rider's stencil mark, laid over the skater's meshes while a crossing is under way.
var _rider_mask: ShaderMaterial = null
## The level's ring courses ([TimeTrial]) found under it at start.
var trials: Array[TimeTrial] = []
## The level's [TutorialCourse] (see [member course_path]), or null.
var course: TutorialCourse = null
var _course_lines: Array[DialogueLine] = []
var _course_started: bool = false
## Whether the level's dialogue holds course lessons (null until first asked).
var _has_lessons: Variant = null
## The way in of a level built ahead (dormant) is opened when the level wakes, not when built.
var _open_way_in_on_wake: bool = false


func _enter_tree() -> void:
	add_to_group(LEVEL_GROUP)
	# The art's collision, shared with every other copy of the same art (see TrimeshCache).
	TrimeshCache.prepare(self)
	# Torii gates: solid convex pieces, not a hollow triangle shell a rider can be held inside.
	GateCollision.apply(self)
	# Chickbry exports fire with no body; give it one so the rider can't pass through it.
	FireCollision.add(self)
	RailArt.add(self)
	# Chickbry's terrain collision (a coarse heightmap) lies metres inside the drawn rock.
	TerrainCollision.fit(self)


func _ready() -> void:
	if game_state == null:
		game_state = GameState
	process_physics_priority = CROSSING_CHECK_PRIORITY
	portal = get_node_or_null(portal_path) as Portal
	for exit_path: NodePath in exit_scenes:
		var other := get_node_or_null(exit_path) as Portal
		if other != null and other != portal:
			other_exits.append(other)
	dialogue_box = get_node_or_null(dialogue_box_path) as DialogueBox
	_place_at_art_markers()
	_refit_bounds()
	# See-through art collides only where it is drawn, except art named in solid_art.
	SeeThroughCollision.apply(get_node_or_null(^"Art"), solid_art)
	# The exported sun's 1500 m shadow reach made coarse, crawling shadows.
	SunShadows.apply(get_node_or_null(^"Art"))
	# The ground plane drawn out to the horizon (no sky band under it past the camera's reach).
	HorizonSkirt.apply(get_node_or_null(^"Art"), self)
	_place_skater()
	_mount_portal_pull()
	_wire_grapple()
	_use_skater_camera()
	_track_barriers()
	_apply_trick_gate()
	game_state.level_changed.connect(_on_game_state_level_changed)
	game_state.ability_unlocked.connect(_on_game_state_ability_unlocked)
	goal = LevelGoal.new(_own_point_goal())
	goal.goal_reached.connect(_on_goal_reached)
	_mount_score_keeper()
	_mount_course()
	_find_trials()
	if show_hud:
		_mount_hud()
	_mount_unlock_announcement()
	for way: Portal in _ways():
		if way != null:
			_armed[way] = true
			way.exited.connect(_on_portal_exited.bind(way))
	if not exit_portals().is_empty() and portal_already_earned():
		open_portal(true)
	for exit: Portal in exit_portals():
		if not exit.is_open:
			# A frame after the level: mounting the view through the portal took 30-95 ms, on
			# top of the level entering its view in the same frame.
			get_tree().process_frame.connect(exit.prewarm, CONNECT_ONE_SHOT)
	if dormant:
		_sleep()
		return
	_wake(arrival_handoff, arrival_via_exit)


## Wakes a [member dormant] level that was built ahead of time, now that it is in the world
## the player sees, and puts the player out of the portal [param handoff] says (see
## [member arrival_handoff], [member arrival_via_exit]).
func activate(handoff: Dictionary, via_exit: bool) -> void:
	if not dormant:
		return
	_wake(handoff, via_exit)


## Puts the level to sleep so it can be kept for the player to ride back into.
func deactivate() -> void:
	if dormant:
		return
	_set_crossing(null)
	if audio_bridge != null:
		audio_bridge.queue_free()
		audio_bridge = null
	_sleep()


## Only the skater and the portal views stop: switching the whole level's processing off
## would take every one of its bodies out of physics, and putting them back is slow.
func _sleep() -> void:
	dormant = true
	skater.set_input_enabled(false)
	skater.process_mode = Node.PROCESS_MODE_DISABLED
	for way: Portal in _ways():
		if way != null:
			way.set_asleep(true)
	if hud != null:
		hud.visible = false
	# A combo left open (rode out mid-air) would keep growing here unseen and bank at a huge
	# multiplier on the way back.
	if score_keeper != null:
		score_keeper.combo.drop_combo()
		score_keeper.process_mode = Node.PROCESS_MODE_DISABLED
	# Passive remarks would keep advancing out of sight and drive the shared god voice.
	_set_dialogue_held(true)
	# Its curved mirrors would keep drawing this unseen world six times over each (level 7
	# kept behind level 8: 16 mirrors, the slow frames there; see MirrorCalm.hold).
	MirrorCalm.hold(get_node_or_null(^"Art"), true)


func _set_dialogue_held(held: bool) -> void:
	var mode := Node.PROCESS_MODE_DISABLED if held else Node.PROCESS_MODE_INHERIT
	if dialogue_box != null:
		dialogue_box.process_mode = mode
	if dialogue_voice != null:
		dialogue_voice.process_mode = mode


func _wake(handoff: Dictionary, via_exit: bool) -> void:
	dormant = false
	MirrorCalm.hold(get_node_or_null(^"Art"), false)
	_completed = false
	_set_crossing(null)
	skater.process_mode = Node.PROCESS_MODE_INHERIT
	if score_keeper != null:
		score_keeper.process_mode = Node.PROCESS_MODE_INHERIT
	_set_dialogue_held(false)
	# Built (or last shown) before the player may have repainted elsewhere: wear the saved look.
	skater.refresh_look()
	if _open_way_in_on_wake and arrival_portal != null:
		_open_way_in_on_wake = false
		arrival_portal.open(true)
	for way: Portal in _ways():
		if way != null:
			way.set_asleep(false)
	if not handoff.is_empty():
		var through := _exit_back_in() if via_exit else arrival_portal
		if through != null:
			_arrive_out_of(through, handoff)
			_armed[through] = false
			_landed_since_out = false
	_rider_was.clear()
	_use_skater_camera()
	skater.set_input_enabled(true)
	_mount_audio_bridge()
	if hud != null:
		hud.visible = true
	if via_exit and not handoff.is_empty():
		_handle_returned()
	elif not _dialogue_started:
		_dialogue_started = true
		_start_dialogue()
	if _unlock_lines != null:
		_play_unlock_lines()
	if exits_open():
		# Tell the game flow again: it may only listen to the level being played.
		exit_opened.emit()


## Hook for subclasses: the player came back into this level from the next one.
func _handle_returned() -> void:
	pass


## Banks [param amount] extra points towards [member goal], e.g. from a level event.
func add_points(amount: int) -> void:
	goal.add_points(amount)


## Opens the portal (fully at once with [param instant]). Called when the goal is met;
## levels may also call it from a cutscene. It stays open.
func open_portal(instant: bool = false) -> void:
	var opened := false
	for exit: Portal in exit_portals():
		if not exit.is_open and exit_usable(exit):
			exit.open(instant)
			opened = true
	if opened:
		exit_opened.emit()


## [member portal] and [member other_exits], the ones there are.
func exit_portals() -> Array[Portal]:
	var exits: Array[Portal] = []
	if portal != null:
		exits.append(portal)
	exits.append_array(other_exits)
	return exits


## True when some exit is open.
func exits_open() -> bool:
	for exit: Portal in exit_portals():
		if exit.is_open:
			return true
	return false


## Hook for subclasses: false keeps [param _exit] shut for good (level 8's ending not chosen).
func exit_usable(_exit: Portal) -> bool:
	return true


## The scene the exit ridden through opens into when [member exit_scenes] names one; empty
## for [member portal] (the game flow takes the next level by number).
func next_scene_path() -> String:
	if exit_taken == null:
		return ""
	for exit_path: NodePath in exit_scenes:
		if get_node_or_null(exit_path) == exit_taken:
			return exit_scenes[exit_path]
	return ""


## The scenes [member exit_scenes] lead to (built ahead by the game flow).
func other_exit_scenes() -> PackedStringArray:
	var paths := PackedStringArray()
	for exit_path: NodePath in exit_scenes:
		paths.append(exit_scenes[exit_path])
	return paths


## The player's pose, motion and view relative to the exit's opening, for the next level's
## [method arrive_through]. Empty without an exit portal.
func capture_exit_handoff() -> Dictionary:
	return capture_handoff(exit_taken if exit_taken != null else portal)


## The player's pose, motion and view relative to [param through]'s opening. Empty without
## that portal.
func capture_handoff(through: Portal) -> Dictionary:
	if through == null:
		return {}
	var inverse := PortalPlacement.opening(through.global_transform).affine_inverse()
	return {
		HANDOFF_SKATER: inverse * skater.global_transform,
		HANDOFF_VELOCITY: inverse.basis * skater.velocity,
		HANDOFF_HEADING: inverse.basis * skater.heading,
		HANDOFF_SPEED: skater.speed,
		HANDOFF_CAMERA_BASIS: inverse.basis * skater.camera_rig.global_basis,
		HANDOFF_CAMERA_PITCH: skater.camera_rig.spring_arm.rotation.x,
		HANDOFF_CAMERA_PIVOT: inverse * skater.camera_rig.global_position,
		HANDOFF_CAMERA_OFFSET: skater.camera.position,
		HANDOFF_CAMERA_FOV: skater.camera.fov,
		HANDOFF_ARM_LENGTH: skater.camera_rig.spring_arm.spring_length,
		HANDOFF_HOOKS: _hooks_relative_to(inverse),
		HANDOFF_AIRBORNE: skater.is_airborne(),
	}


## Puts the skater out of the way in as [param handoff] (from the previous level's
## [method capture_exit_handoff]) went into the previous exit: the same pose, motion and view
## relative to the opening, so the ride carries on without a cut. Needs the way in.
func arrive_through(handoff: Dictionary) -> void:
	_arrive_out_of(arrival_portal, handoff)


## Puts the skater out of the exit as [param handoff] (from the next level's way in) went
## into that way in: coming back the way they rode.
func arrive_back_through(handoff: Dictionary) -> void:
	_arrive_out_of(_exit_back_in(), handoff)


## The exit coming back from the next scene puts the player out of: the one they left by.
func _exit_back_in() -> Portal:
	return exit_taken if exit_taken != null else portal


func _arrive_out_of(through: Portal, handoff: Dictionary) -> void:
	if through == null or handoff.is_empty():
		return
	var out := PortalPlacement.stepping_out_of(through.global_transform)
	skater.global_transform = out * (handoff[HANDOFF_SKATER] as Transform3D)
	skater.set_heading(out.basis * (handoff[HANDOFF_HEADING] as Vector3))
	skater.set_speed(float(handoff[HANDOFF_SPEED]))
	skater.velocity = out.basis * (handoff[HANDOFF_VELOCITY] as Vector3)
	var landed := false
	if way_in_lands_on_floor and through == arrival_portal:
		var floor_at: Variant = _floor_below(skater.global_position)
		if floor_at != null:
			skater.global_position = floor_at as Vector3
			skater.velocity.y = 0.0
			landed = true
	if bool(handoff.get(HANDOFF_AIRBORNE, false)) and not landed:
		skater.carry_flight(skater.velocity)
	_lift_out_of_art()
	var rig := skater.camera_rig
	var view := out.basis * (handoff[HANDOFF_CAMERA_BASIS] as Basis)
	rig.rotation.y = view.get_euler().y
	rig.spring_arm.rotation.x = float(handoff[HANDOFF_CAMERA_PITCH])
	# The pivot and the camera's place on the arm exactly as they were, so the first frame
	# here is seen from where the last one there was (the arm only moves on its next step).
	if handoff.has(HANDOFF_CAMERA_PIVOT) and not landed:
		rig.global_position = out * (handoff[HANDOFF_CAMERA_PIVOT] as Vector3)
		rig.camera.position = handoff[HANDOFF_CAMERA_OFFSET] as Vector3
	else:
		rig.global_position = skater.global_position + Vector3.UP * rig.pivot_height
		rig.camera.position = Vector3(0.0, 0.0, rig.spring_arm.spring_length)
	if handoff.has(HANDOFF_CAMERA_FOV):
		_carry_fov(rig.camera, float(handoff[HANDOFF_CAMERA_FOV]))
	if _arm_length <= 0.0:
		_arm_length = rig.spring_arm.spring_length
	if handoff.has(HANDOFF_ARM_LENGTH):
		rig.spring_arm.spring_length = float(handoff[HANDOFF_ARM_LENGTH])
	_arm_hold = through
	_take_hooks(handoff.get(HANDOFF_HOOKS, []) as Array, out)


## The floor (world collision, the skater left out) straight under [param from], just over it;
## null when there is none.
func _floor_below(from: Vector3) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5,
			from + Vector3.DOWN * 3000.0, PhysicsLayers.WORLD_MASK)
	if skater != null:
		query.exclude = [skater.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.5:
		return null
	return (hit["position"] as Vector3) + Vector3.UP * 0.05


## Puts a skater that came out of a portal with its body sunk in level collision on top of
## the surface within [constant ARRIVAL_LIFT] m above its feet (no downward motion kept).
## From inside a mesh nothing collides, so it would otherwise fall out of the world.
func _lift_out_of_art() -> void:
	var own := skater.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
	if own == null or not (own.shape is CapsuleShape3D):
		return
	var capsule := (own.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
	capsule.radius = maxf(capsule.radius - 0.05, 0.05)
	capsule.height = maxf(capsule.height - 0.1, capsule.radius * 2.0)
	var space := skater.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = own.global_transform
	query.collision_mask = skater.collision_mask
	query.exclude = [skater.get_rid()]
	var sunk := false
	for hit: Dictionary in space.intersect_shape(query, 4):
		if not (hit.get("collider") is InvisibleBarrier):
			sunk = true
			break
	if not sunk:
		return
	var feet := skater.global_position
	var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * ARRIVAL_LIFT, feet,
		skater.collision_mask, [skater.get_rid()])
	var top := space.intersect_ray(ray)
	if top.is_empty() or top.get("collider") is InvisibleBarrier:
		return
	skater.global_position = (top["position"] as Vector3) + Vector3.UP * 0.05
	skater.velocity.y = maxf(skater.velocity.y, 0.0)


## Shows [param camera] at the field of view [param fov] carried through a portal, then
## eases it back to its own.
func _carry_fov(camera: Camera3D, fov: float) -> void:
	var own := camera.fov
	if is_equal_approx(own, fov):
		return
	# The HUD's speed widening writes the field of view every frame: it eases from the
	# carried one itself (a tween here was overwritten the same frame).
	if hud != null and hud.carry_fov(camera, fov):
		return
	camera.fov = fov
	var tween := create_tween()
	tween.tween_property(camera, "fov", own, FOV_SETTLE_SECONDS)


## True when the exit portal starts open: the player is already past this level. Unlocking
## everything (the test hub) does not open it: the goal is still needed.
func portal_already_earned() -> bool:
	if level_number <= 0:
		return false
	return game_state.unlock_all or game_state.game_beaten \
			or game_state.current_level > level_number


## True when every course the portal waits for ([member trials] that are not practice) has
## been cleared on this visit; true with none.
func courses_cleared() -> bool:
	return courses_left() == 0


## How many of the courses the portal waits for are not cleared yet.
func courses_left() -> int:
	var left := 0
	for trial in trials:
		if is_instance_valid(trial) and not trial.practice and not trial.cleared:
			left += 1
	return left


## True when Repaint can open here: this level is on show (not dormant), has a skater
## and no paint screen is open.
func can_repaint() -> bool:
	return skater != null and not dormant and is_visible_in_tree() and _repaint == null


## Repaint: opens the paint screen on the skater where it stands, painting [param mode]
## (body or board), carrying on from the saved look and saving to
## [member GameState.appearance_path] on Done. Works while the game is paused. Emits
## [signal repaint_finished] after Done. Returns the paint screen, or null when it cannot open.
func open_repaint(mode: PaintCreator.Mode) -> PaintCreator:
	if not can_repaint():
		return null
	var scene := load(REPAINT_SCENE_PATH) as PackedScene
	var creator := scene.instantiate() as PaintCreator if scene != null else null
	if creator == null:
		push_warning("LevelController: no paint screen at %s" % REPAINT_SCENE_PATH)
		return null
	creator.name = REPAINT_NODE_NAME
	creator.mode = mode
	creator.save_path = game_state.appearance_path
	creator.target_rig = skater.rig
	creator.glide_from = skater.camera
	creator.finished.connect(_on_repaint_finished)
	# A paint screen that leaves without Done (the level is freed, say) still closes Repaint.
	creator.tree_exiting.connect(_on_repaint_exiting.bind(creator))
	_camera_before_repaint = get_viewport().get_camera_3d()
	_hud_before_repaint = hud != null and hud.visible
	if hud != null:
		hud.visible = false
	# The gods' lines would sit over the paint panel and the skater being painted.
	_dialogue_before_repaint = dialogue_box != null and dialogue_box.visible
	if dialogue_box != null:
		dialogue_box.visible = false
	_repaint = creator
	add_child(creator)
	return creator


## Starts or ends a cutscene: the skater loses (or gets back) its controls and the HUD hides
## (or shows again). The HUD is only on screen while the player is free to skate. While it
## lasts the skater is also held still ([method _hold_skater]): the speed it came out of a
## portal with no longer rolls it on through the dialogue (user 2026-11-28: "your movment
## is stoped in intro dialouge like rn you can still passive move").
func set_cutscene(active: bool) -> void:
	skater.set_input_enabled(not active)
	_holding_skater = active
	if active:
		_hold_skater()
	if hud != null:
		hud.visible = not active


## True when the player may do tricks here now (see [member trick_gate]).
func tricks_allowed() -> bool:
	match trick_gate:
		TrickGate.CLOSED:
			return false
		TrickGate.AFTER_DIALOGUE:
			return game_state.is_ability_unlocked(GAME_STATE.TRICKS)
	return true


## The gods give the tricks (the end of the tutorial's dialogue): from now on, on every level.
func give_tricks() -> void:
	game_state.grant_ability(GAME_STATE.TRICKS)
	_apply_trick_gate()


## Plays [param sequence] in the dialogue box as a cutscene ([method set_cutscene]): the
## skater is frozen and the HUD hidden until the player has read it through (user
## 2026-11-27: "in dialogue the player cant move untill theyve gone through it all unless
## its a portal dialouge"). [param _as_cutscene] is kept for callers and no longer frees the
## skater: only the passive portal remarks ([method announce_unlock]) leave it riding.
func play_dialogue(sequence: DialogueSequence, _as_cutscene: bool = true) -> void:
	if dialogue_box == null or sequence == null:
		return
	if _unlock_lines_playing:
		# The level's own story wins over the gods' passing remarks.
		_unlock_lines_playing = false
		_unlock_lines = null
	_dialogue_is_cutscene = true
	set_cutscene(true)
	dialogue_box.play(sequence)


## The [DialogueSequence] with [param id] from the dialogue library, or null (with a warning).
func find_dialogue(id: StringName) -> DialogueSequence:
	var sequence := DialogueLibrary.load_directory().get(id) as DialogueSequence
	if sequence == null:
		push_warning("LevelController: no dialogue sequence '%s'" % id)
	return sequence


## Hook for subclasses: the level's dialogue starts. By default plays [member dialogue_id],
## keeping its course lines back for the course ([method split_course]).
func _begin_dialogue() -> void:
	if dialogue_id == &"":
		return
	var sequence := split_course(find_dialogue(dialogue_id))
	if sequence != null and not sequence.lines.is_empty():
		play_dialogue(sequence, freeze_during_dialogue)


## [param sequence] without its course lines (kept for the course), or null.
func split_course(sequence: DialogueSequence) -> DialogueSequence:
	if sequence == null:
		return null
	var told := DialogueSequence.new()
	told.id = sequence.id
	_course_lines.clear()
	for line: DialogueLine in sequence.lines:
		if line.course_step == &"":
			told.lines.append(line)
		else:
			_course_lines.append(line)
	return told


## Starts the course with the lines kept back, once (never after the game is beaten).
func start_course() -> void:
	if course == null or _course_started or _course_lines.is_empty() \
			or game_state.game_beaten:
		return
	_course_started = true
	# Hooks cost nothing while the course teaches them, and score nothing either (user
	# 2026-11-28: "infite free hooks untill turoial ends", "They shouldnt gain points untill
	# they compelte the hook").
	if score_keeper != null and course_teaches_hooks:
		score_keeper.unlimited_free_hooks = true
		score_keeper.banks_points = false
	course.start(_course_lines)


## True while the level's tutorial course still has lessons to teach, or will (its dialogue
## has lessons and it has not reached them yet): ring courses ([TimeTrial]) stay hidden then.
## False with no course, once the lessons are done, and after the game is beaten (the course
## never starts then).
func tutorial_active() -> bool:
	if course == null or course.lessons_finished or game_state == null \
			or game_state.game_beaten:
		return false
	if _course_started:
		return true
	if _has_lessons == null:
		_has_lessons = false
		var sequence := DialogueLibrary.load_directory().get(dialogue_id) as DialogueSequence
		if sequence != null:
			for line: DialogueLine in sequence.lines:
				if line.course_step != &"":
					_has_lessons = true
					break
	return _has_lessons as bool


func _mount_course() -> void:
	course = get_node_or_null(course_path) as TutorialCourse
	if course == null:
		return
	course.bind(skater, score_keeper)
	for step: StringName in course_targets:
		var target := get_node_or_null(course_targets[step]) as Node3D
		if target == null:
			push_warning("LevelController: course target %s not found" % course_targets[step])
		course.set_target(step, target)
	goal.goal_reached.connect(course.notify_goal)
	course.lessons_completed.connect(_on_course_lessons_completed)


## Hook for subclasses: [param line] of the level's dialogue appeared on screen.
func _handle_dialogue_line_started(_line: DialogueLine) -> void:
	pass


## Hook for subclasses: a dialogue line carrying [param event] started.
func _handle_dialogue_event(_event: StringName) -> void:
	pass


## Hook for subclasses: the level's dialogue ended.
func _handle_dialogue_finished() -> void:
	pass


func _place_at_art_markers() -> void:
	var placed_way_in := get_node_or_null(ARRIVAL_PORTAL_NAME) as Portal
	var plan := _marker_plan()
	var way_in_at: Variant = null
	if previous_art != null:
		if placed_way_in != null and not placed_way_in.follow_art_marker:
			way_in_at = placed_way_in.global_transform
		elif plan.has(PortalPlacement.KEY_WAY_IN):
			way_in_at = plan[PortalPlacement.KEY_WAY_IN]
	var exit_placed := portal != null and not portal.follow_art_marker
	if portal != null and not exit_placed and plan.has(PortalPlacement.KEY_EXIT):
		portal.global_transform = plan[PortalPlacement.KEY_EXIT] as Transform3D
		if plan.has(PortalPlacement.KEY_EXIT_RADIUS):
			portal.opening_radius = float(plan[PortalPlacement.KEY_EXIT_RADIUS])
	var start: Variant = null
	if way_in_at != null and placed_way_in != null and not placed_way_in.follow_art_marker:
		# Placed by hand: the skater starts in front of it, wherever it is.
		var exit_at: Variant = PortalPlacement.opening(portal.global_transform).origin \
			if portal != null else null
		start = PortalPlacement.start_out_of(get_world_3d().direct_space_state,
			way_in_at as Transform3D, exit_at)
	elif plan.has(PortalPlacement.KEY_START):
		start = plan[PortalPlacement.KEY_START]
	if start != null:
		var spawn := get_node_or_null(spawn_point_path) as Node3D
		if spawn == null:
			spawn = Marker3D.new()
			spawn.name = String(spawn_point_path.get_name(spawn_point_path.get_name_count() - 1))
			add_child(spawn)
		if way_in_lands_on_floor and way_in_at != null:
			var floor_at: Variant = _floor_below((start as Transform3D).origin)
			if floor_at != null:
				start = Transform3D((start as Transform3D).basis, floor_at as Vector3)
		spawn.global_transform = start as Transform3D
	if way_in_at != null:
		_mount_arrival_portal(way_in_at as Transform3D, placed_way_in)
	elif placed_way_in != null:
		# Nothing to look back at: the way in stays closed (hidden).
		arrival_portal = null


## The portals' and the start's places from the art's Spawn and Portal markers
## ([PortalPlacement]); empty when the art has no Spawn marker.
func _marker_plan() -> Dictionary:
	var spawn_marker := get_node_or_null(art_spawn_path) as Node3D
	if spawn_marker == null:
		return {}
	var portal_marker := get_node_or_null(art_portal_path) as Node3D
	if portal_marker == null:
		# The user notes things in marker names too, e.g. "Portal (in donut)".
		portal_marker = PortalPlacement.find_marker(spawn_marker.get_parent(),
			PortalPlacement.PORTAL_MARKER)
	var ring := {}
	if portal_marker != null:
		ring = PortalPlacement.find_ring(spawn_marker.get_parent(), portal_marker.global_position)
	return PortalPlacement.plan(get_world_3d().direct_space_state,
		spawn_marker.global_position,
		portal_marker.global_position if portal_marker != null else null, ring)


## The way in: looking back through it shows the previous world from its exit portal. Uses
## the [param placed] node of the level scene when there is one, else makes one.
func _mount_arrival_portal(where: Transform3D, placed: Portal = null) -> void:
	arrival_portal = placed
	if arrival_portal == null:
		arrival_portal = PORTAL_SCENE.instantiate() as Portal
		arrival_portal.name = String(ARRIVAL_PORTAL_NAME)
		add_child(arrival_portal)
	arrival_portal.enterable = true
	arrival_portal.preview_scene = previous_art
	arrival_portal.opens_onto = Portal.OtherEnd.EXIT
	arrival_portal.preview_scale = 0.5
	arrival_portal.global_transform = where
	if dormant:
		# Built ahead in a hidden view (LevelRide): opening now mounted the whole world behind
		# it in this frame (27-84 ms, on top of the level entering its view). The view goes in
		# a piece a frame from the next frame on, and the way in opens when the level wakes.
		_open_way_in_on_wake = true
		get_tree().process_frame.connect(arrival_portal.prewarm, CONNECT_ONE_SHOT)
		return
	arrival_portal.open(true)


## The walls fitted themselves before the spawn and portals were placed (children are ready
## first): fit them again so those places are inside too.
func _refit_bounds() -> void:
	for child: Node in get_children():
		if child is LevelBounds:
			(child as LevelBounds).fit()


func _place_skater() -> void:
	skater = _find_skater(self)
	var spawn := get_node_or_null(spawn_point_path) as Node3D
	if skater == null:
		skater = SKATER_SCENE.instantiate() as Skater
		skater.name = "Skater"
		if spawn != null:
			skater.transform = global_transform.affine_inverse() * spawn.global_transform
		add_child(skater)
	elif spawn != null:
		skater.global_transform = spawn.global_transform
		skater.set_heading(-spawn.global_basis.z)
		skater.camera_rig.snap_behind(skater.global_position, skater.heading)
	skater.bind_progress(game_state)


func _use_skater_camera() -> void:
	for node: Node in find_children("*", "Camera3D", true, false):
		var camera := node as Camera3D
		if camera.get_viewport() == get_viewport() and camera != skater.camera:
			camera.current = false
	skater.camera.make_current()


func _track_barriers() -> void:
	for node: Node in get_tree().get_nodes_in_group(InvisibleBarrier.GROUP):
		if is_ancestor_of(node):
			var barrier := node as InvisibleBarrier
			barrier.track(skater)
			# The camera looks straight through the see-through walls instead of being pushed
			# in by them.
			skater.camera_rig.spring_arm.add_excluded_object(barrier.get_rid())


func _mount_score_keeper() -> void:
	score_keeper = ScoreKeeper.new()
	score_keeper.name = "ScoreKeeper"
	score_keeper.set_goal(goal)
	score_keeper.hook_level = level_number
	add_child(score_keeper)
	if scoring:
		score_keeper.bind(skater)


func _mount_audio_bridge() -> void:
	audio_bridge = AudioBridge.new()
	audio_bridge.name = "AudioBridge"
	add_child(audio_bridge)
	audio_bridge.bind(skater, score_keeper)


func _mount_hud() -> void:
	if not ResourceLoader.exists(HUD_SCENE_PATH):
		return
	var hud_scene := load(HUD_SCENE_PATH) as PackedScene
	hud = hud_scene.instantiate() as Hud if hud_scene != null else null
	if hud == null:
		push_warning("LevelController: %s is not a Hud scene" % HUD_SCENE_PATH)
		return
	var layer := get_node_or_null(ui_layer_path)
	(layer if layer != null else self).add_child(hud)
	hud.shows_score = scoring
	hud.bind(skater, score_keeper)
	if course != null:
		course.keep_clear.append(hud.grind_meter)


func _start_dialogue() -> void:
	_dialogue_started = true
	if dialogue_box == null:
		if trick_gate == TrickGate.AFTER_DIALOGUE:
			give_tricks()
		_unlock_free_goal()
		return
	dialogue_box.line_started.connect(_on_dialogue_box_line_started)
	dialogue_box.event_triggered.connect(_on_dialogue_box_event_triggered)
	dialogue_box.sequence_finished.connect(_on_dialogue_box_sequence_finished)
	dialogue_voice = DialogueVoice.new()
	dialogue_voice.name = "DialogueVoice"
	add_child(dialogue_voice)
	dialogue_voice.bind(dialogue_box)
	_begin_dialogue()
	if trick_gate == TrickGate.AFTER_DIALOGUE and not dialogue_box.is_playing():
		# No dialogue to wait for: nothing to hold the gift back.
		give_tricks()
	if not dialogue_box.is_playing():
		_unlock_free_goal()
		start_course()


static func _find_skater(node: Node) -> Skater:
	for child: Node in node.get_children():
		if child is Skater:
			return child as Skater
		var found := _find_skater(child)
		if found != null:
			return found
	return null


## A level whose goal is 0 points ([member point_goal]) unlocks its exit by itself.
func _unlock_free_goal() -> void:
	if goal == null or goal.threshold > 0 or exit_portals().is_empty() or exits_open():
		return
	_on_goal_reached()


func _on_goal_reached() -> void:
	if course_holds_portal():
		# The portal waits for the course too (user 2026-11-28: "Portal shouldnt unlokc
		# untill its complete"); see _on_course_lessons_completed.
		return
	if not courses_cleared():
		if portal_banner != null and not exit_portals().is_empty() and not exits_open():
			portal_banner.announce(COURSES_LEFT_TEXT)
		return
	open_portal()
	announce_unlock()


## Opens the exit (with the announcement) once the goal is met, the tutorial is done and
## every course is cleared; does nothing while any is missing or the portal is open.
func _try_open_earned_portal() -> void:
	if exit_portals().is_empty() or exits_open() or goal == null or not goal.is_met() \
			or course_holds_portal() or not courses_cleared():
		return
	open_portal()
	announce_unlock()


func _find_trials() -> void:
	trials.clear()
	for node: Node in find_children("*", "Node3D", true, false):
		var trial := node as TimeTrial
		if trial == null:
			continue
		trials.append(trial)
		trial.trial_cleared.connect(_on_trial_cleared.bind(trial))
		if trial.practice:
			trial.trial_started.connect(_on_practice_started)
			trial.trial_failed.connect(_on_practice_failed.bind(trial))


## The practice run is on: the lesson's arrow steps aside for the course's own arrow.
func _on_practice_started() -> void:
	if course != null:
		course.clear_target(CourseProgress.COURSE)


## The practice run ran out of time: the lesson's arrow points at the Start ring again.
func _on_practice_failed(_limit: float, trial: TimeTrial) -> void:
	var all := trial.rings()
	if course != null and not all.is_empty():
		course.set_target(CourseProgress.COURSE, all[0])


func _on_trial_cleared(trial: TimeTrial) -> void:
	if trial.practice and course != null:
		course.notify_course()
	_try_open_earned_portal()


## True while the level's course still has lessons left: the portal stays shut until then.
func course_holds_portal() -> bool:
	return course != null and course.is_running() and not course.lessons_finished


func _on_course_lessons_completed() -> void:
	if score_keeper != null and course_teaches_hooks:
		score_keeper.unlimited_free_hooks = false
		score_keeper.banks_points = true
		# The real run starts here: nothing from the tutorial carries over (user 2026-11-29:
		# "when it ends restart the players current score and combo").
		score_keeper.reset_score()
	_try_open_earned_portal()


## Announces the exit portal unlocking: the banner, the holy sound and, after the banner,
## the gods' remarks for this level (see the class docs).
func announce_unlock() -> void:
	if goal != null and goal.threshold <= 0:
		# A level with no point goal (level 4) opens its exit for nothing earned: no banner and
		# no unlock sound (user 2026-11-29: "Shouldn't play portal unlocked on level 4").
		_queue_unlock_lines()
		return
	if portal_banner != null:
		portal_banner.announce()
	if unlock_sound != null:
		unlock_sound.play()
	_queue_unlock_lines(portal_banner.total_seconds() if portal_banner != null else 0.0)


## Plays this level's portal remarks (if any are authored) after [param wait] seconds.
func _queue_unlock_lines(wait: float = 0.0) -> void:
	var lines := unlock_dialogue()
	if lines == null or dialogue_box == null:
		return
	_unlock_lines = lines
	get_tree().create_timer(wait, false).timeout.connect(_play_unlock_lines)


## The gods' remarks on this level's portal unlocking, or null when none are authored.
func unlock_dialogue() -> DialogueSequence:
	var id := StringName(UNLOCK_DIALOGUE_FORMAT % level_number)
	return DialogueLibrary.load_directory().get(id) as DialogueSequence


## Plays the waiting portal remarks, unless other dialogue is on (then they wait for it).
func _play_unlock_lines() -> void:
	# Asleep: keep them for when the player rides back in (_wake plays them).
	if dormant or _unlock_lines == null or dialogue_box == null or dialogue_box.is_playing():
		return
	if not dialogue_box.sequence_finished.is_connected(_on_dialogue_box_sequence_finished):
		dialogue_box.sequence_finished.connect(_on_dialogue_box_sequence_finished)
	_unlock_lines_playing = true
	var lines := _unlock_lines
	_unlock_lines = null
	dialogue_box.play(lines, true)


func _mount_unlock_announcement() -> void:
	var layer := get_node_or_null(ui_layer_path)
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "UnlockLayer"
		add_child(layer)
	portal_banner = PortalBanner.new()
	portal_banner.name = "PortalBanner"
	layer.add_child(portal_banner)
	unlock_sound = AudioStreamPlayer.new()
	unlock_sound.name = "PortalUnlockSound"
	unlock_sound.stream = UNLOCK_SOUND
	unlock_sound.volume_db = UNLOCK_SOUND_DB
	if AudioServer.get_bus_index(UNLOCK_SOUND_BUS) >= 0:
		unlock_sound.bus = UNLOCK_SOUND_BUS
	add_child(unlock_sound)


func _physics_process(delta: float) -> void:
	if _completed or dormant or skater == null:
		return
	if _holding_skater:
		_hold_skater()
	if _crossing == null:
		_watch_portals()
	else:
		_follow_through(delta)
	_tend_arm(delta)
	_draw_hooks_through()


## Stops the skater's rolling and sideways motion (a fall still falls). Runs after the
## skater's own physics step every frame of a cutscene, so slopes cannot roll it on either.
func _hold_skater() -> void:
	skater.set_speed(0.0)
	skater.velocity.x = 0.0
	skater.velocity.z = 0.0


## The rider's body passing through an open portal's opening commits the ride (see
## [PortalCrossing]); a portal just ridden out of is armed again once the rider is clear
## and has touched a floor since coming out.
func _watch_portals() -> void:
	if skater.is_on_floor():
		_landed_since_out = true
	var centre := PortalCrossing.body_centre(skater.global_position)
	for way: Portal in _ways():
		if way == null:
			continue
		var now := PortalCrossing.local(way, centre)
		var before: Variant = _rider_was.get(way)
		_rider_was[way] = now
		if not _armed.get(way, true):
			if _landed_since_out and PortalCrossing.clear_of(way, now):
				_armed[way] = true
			continue
		if before == null or not way.is_open or not way.enterable:
			continue
		var side := PortalCrossing.crossed(way, before as Vector3, now)
		if side != 0.0:
			_commit(way, side)
			return


func _commit(through: Portal, side: float) -> void:
	_set_crossing(through)
	_crossing_side = side
	_crossing_left = CROSSING_TIMEOUT
	_crossing_age = 0.0
	_arm_hold = null
	_crossing_ahead = _in_opening(through, skater.camera.global_position).z * side > 0.0
	if not _crossing_ahead:
		# The camera is already through (it was beside the rider): leave now.
		_leave_through(through)


## Committed: the camera follows the rider through (its arm pulled in) and the level is
## left on the step its near plane reaches the opening's plane.
func _follow_through(delta: float) -> void:
	_crossing_left -= delta
	_crossing_age += delta
	var rider := PortalCrossing.local(_crossing, PortalCrossing.body_centre(
		skater.global_position))
	if rider.z * _crossing_side < 0.0:
		# However slowly they ride, the crossing lasts while the rider is through.
		_crossing_left = CROSSING_TIMEOUT
	elif _crossing_left <= 0.0 or rider.z * _crossing_side > PortalCrossing.REARM_DISTANCE:
		# They turned back out of it before the camera came through.
		_set_crossing(null)
		return
	var camera := skater.camera
	PortalCrossing.pull_arm(skater.camera_rig.spring_arm, delta)
	var view := _in_opening(_crossing, camera.global_position)
	var ahead := _near_gap(camera, _crossing) * _crossing_side
	var was_ahead := _crossing_ahead
	_crossing_ahead = view.z * _crossing_side > 0.0
	if (was_ahead and ahead <= NEAR_MARGIN) or not _crossing_ahead \
			or _crossing_age >= CROSSING_LIMIT:
		_leave_through(_crossing)


## Out of a crossing: the camera arm grows back to its own length, kept on the rider's side
## of the portal just come out of.
func _tend_arm(delta: float) -> void:
	if _crossing != null or skater == null:
		return
	var arm := skater.camera_rig.spring_arm
	if _arm_length <= 0.0:
		_arm_length = arm.spring_length
	if _arm_hold == null:
		if arm.spring_length < _arm_length:
			arm.spring_length = minf(arm.spring_length
				+ PortalCrossing.ARM_RETURN_SPEED * delta, _arm_length)
		return
	var side := signf(PortalCrossing.local(_arm_hold, PortalCrossing.body_centre(
		skater.global_position)).z)
	if PortalCrossing.hold_arm(arm, _arm_length, _arm_hold, side if side != 0.0 else 1.0,
			skater.camera.near, delta):
		_arm_hold = null


## How far (m) in front of [param through]'s opening plane, on the camera's side (signed
## along the opening's +Z), the nearest corner of [param camera]'s near plane is.
static func _near_gap(camera: Camera3D, through: Portal) -> float:
	var size := camera.get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	var half_h := camera.near * tan(deg_to_rad(camera.fov) * 0.5)
	var half_w := half_h * aspect
	var view := camera.global_transform
	var centre := view.origin - view.basis.z * camera.near
	var inverse := PortalPlacement.opening(through.global_transform).affine_inverse()
	var side := signf((inverse * view.origin).z)
	if side == 0.0:
		side = 1.0
	var gap := INF
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var corner := centre + view.basis.x * half_w * sx + view.basis.y * half_h * sy
			gap = minf(gap, (inverse * corner).z * side)
	return gap * side


## [param point] in [param through]'s opening frame (-Z is the way through).
static func _in_opening(through: Portal, point: Vector3) -> Vector3:
	return PortalPlacement.opening(through.global_transform).affine_inverse() * point


func _on_portal_exited(through: Portal) -> void:
	if _landed_since_out:
		_armed[through] = true


## Starts ([param through]) or ends (null) a crossing. While one is under way the rider is
## marked so the portal surface draws around them, not over them.
func _set_crossing(through: Portal) -> void:
	_crossing = through
	if skater == null:
		return
	if _rider_mask == null:
		_rider_mask = ShaderMaterial.new()
		_rider_mask.shader = RIDER_MASK_SHADER
		_rider_mask.render_priority = Material.RENDER_PRIORITY_MIN
	for node: Node in skater.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if through != null and mesh.material_overlay == null:
			mesh.material_overlay = _rider_mask
		elif through == null and mesh.material_overlay == _rider_mask:
			mesh.material_overlay = null


## Gives the skater the gentle magnet of this level's open portals (see [PortalPull]).
func _mount_portal_pull() -> void:
	if skater == null:
		return
	_arm_length = skater.camera_rig.spring_arm.spring_length
	portal_pull = PortalPull.new()
	portal_pull.name = "PortalPull"
	portal_pull.portals_source = _pulling_portals
	skater.add_child(portal_pull)


## The skater's grapple, or null.
func grapple() -> SkaterAbility:
	if _grapple == null and skater != null:
		for child: Node in skater.get_children():
			if child.has_method("carried_hooks"):
				_grapple = child as SkaterAbility
	return _grapple


## Lets the grapple hook onto things seen through an open portal (see [method trace_hook]).
func _wire_grapple() -> void:
	var hook := grapple()
	if hook != null and "hook_tracer" in hook:
		hook.set("hook_tracer", trace_hook)
	if hook != null and "hook_gate" in hook:
		hook.set("hook_gate", portal_swallows)
	if hook != null and "wall_zip" in hook:
		hook.set("wall_zip", wall_zip)
	if wall_zip and skater != null:
		skater.camera_rig.max_pitch = maxf(skater.camera_rig.max_pitch, wall_zip_max_pitch)


## The grapple's aim ray [param from] -> [param to], which hit [param hit] in this world (or
## nothing): when it passes through an open portal's opening before that, what it hits in the
## world seen through it, placed where it is seen ([method Portal.trace_through]); else {}.
func trace_hook(from: Vector3, to: Vector3, hit: Dictionary) -> Dictionary:
	var blocked_at := INF
	if not hit.is_empty():
		blocked_at = from.distance_to(hit["position"] as Vector3)
	var best := {}
	var best_at := INF
	for way: Portal in _ways():
		if way == null or not way.is_open:
			continue
		var through: Variant = way.pierce(from, to)
		if through == null:
			continue
		var at := from.distance_to(through as Vector3)
		if at >= blocked_at or at >= best_at:
			continue
		var beyond := way.trace_through(from, to, HOOK_MASK, _far_art(way))
		if not beyond.is_empty():
			best = beyond
			best_at = at
	return best


## The world [param way] opens onto, built for real by the [LevelRide] hosting this level:
## its art, or null (not built yet, or no LevelRide: the trace then falls back to the view).
func _far_art(way: Portal) -> Node3D:
	if way.preview_scene == null:
		return null
	var node := get_parent()
	while node != null and not node is LevelRide:
		node = node.get_parent()
	if node == null:
		return null
	return (node as LevelRide).art_built(way.preview_scene.resource_path)


## True when [param from] -> [param to] goes into an open portal's opening before
## [param hit] (or anywhere along it when [param hit] is empty). Past the opening lies the
## other world, so this world's geometry behind it is never what the ray reaches: a hook
## stuck there (level 2's way in, whose view of level 1 has no collision) dragged the rider
## through backwards at 80-90 m/s with its anchor under level 1's ground.
func portal_swallows(from: Vector3, to: Vector3, hit: Dictionary) -> bool:
	var blocked_at := INF
	if not hit.is_empty():
		blocked_at = from.distance_to(hit["position"] as Vector3)
	for way: Portal in _ways():
		if way == null or not way.is_open:
			continue
		var through: Variant = way.pierce(from, to)
		if through != null and from.distance_to(through as Vector3) < blocked_at:
			return true
	return false


## The attached hooks, their anchors in the frame [param inverse] takes them to.
func _hooks_relative_to(inverse: Transform3D) -> Array:
	var hooks: Array = []
	var hook := grapple()
	if hook == null:
		return hooks
	for carried: Variant in hook.call("carried_hooks"):
		var entry := (carried as Dictionary).duplicate()
		# Only a hook stuck through the portal goes with the rider. One stuck in this world
		# would come out anchored in thin air on the far side, dragging the rider on through
		# at speed (user 2026-11-29: "grapple stays going through portal for high speed"):
		# it lets go at the crossing ([method _leave_through]).
		if not bool(entry.get("traced", true)):
			continue
		entry["anchor"] = inverse * (entry["anchor"] as Vector3)
		hooks.append(entry)
	return hooks


## Hooks carried through a portal: attached again, their anchors put out through [param out].
func _take_hooks(hooks: Array, out: Transform3D) -> void:
	var hook := grapple()
	if hook == null or not hook.has_method("take_carried_hook"):
		return
	for carried: Variant in hooks:
		var entry := carried as Dictionary
		hook.call("take_carried_hook", int(entry["side"]), out * (entry["anchor"] as Vector3),
			float(entry["length"]), skater, entry)


## A hook's rope that runs through an open portal is drawn on in the view through it too.
func _draw_hooks_through() -> void:
	var hook := grapple()
	var ropes: Array = hook.call("carried_hooks") if hook != null else []
	var hand := PortalCrossing.body_centre(skater.global_position)
	for way: Portal in _ways():
		if way == null or not way.is_open:
			continue
		var shown := false
		for carried: Variant in ropes:
			var anchor := (carried as Dictionary)["anchor"] as Vector3
			if way.pierce(hand, anchor) != null:
				way.show_rope_through(hand, anchor)
				shown = true
				break
		if not shown:
			way.hide_rope_through()


## Every portal of the level: the exits and the way in, the ones there are.
func _ways() -> Array[Portal]:
	var ways: Array[Portal] = [portal, arrival_portal]
	ways.append_array(other_exits)
	return ways


## The portals that may pull the rider in now: open, enterable, armed, no ride under way.
func _pulling_portals() -> Array[Portal]:
	var result: Array[Portal] = []
	if _completed or dormant or _crossing != null:
		return result
	for way: Portal in _ways():
		if way != null and way.is_open and way.enterable and _armed.get(way, true):
			result.append(way)
	return result


## True while the rider is marked to show through a portal surface (a crossing).
func is_rider_masked() -> bool:
	return _rider_mask != null and _crossing != null


func _leave_through(through: Portal) -> void:
	_set_crossing(null)
	if through == arrival_portal:
		_completed = true
		back_handoff = capture_handoff(arrival_portal)
		level_left_back.emit()
	else:
		exit_taken = through
		_complete()
	# The rider has left this world: no hook stays stuck in it (the ones aimed through went
	# with the handoff; a dormant level must not wake still hooked).
	var hook := grapple()
	if hook != null and hook.has_method("release_all"):
		hook.call("release_all")


func _complete() -> void:
	_completed = true
	exit_handoff = capture_exit_handoff()
	# Riding forwards again after coming back must not skip a level.
	if advances_level and game_state.current_level <= level_number:
		game_state.advance_level()
	elif advances_level and level_number == 0:
		game_state.advance_level()
	game_state.save_game()
	level_completed.emit()


func _on_dialogue_box_line_started(line: DialogueLine) -> void:
	if _unlock_lines_playing:
		return
	_handle_dialogue_line_started(line)


func _on_dialogue_box_event_triggered(event: StringName) -> void:
	if _unlock_lines_playing:
		return
	_handle_dialogue_event(event)


func _apply_trick_gate() -> void:
	if skater != null:
		skater.tricks_enabled = tricks_allowed()


## This level's point threshold. Levels are built ahead of time (LevelRide.prepare) while
## GameState still names the previous level, so a numbered level asks for its own goal.
func _own_point_goal() -> int:
	if point_goal >= 0:
		return point_goal
	if level_number > 0:
		return game_state.point_goal(level_number)
	return game_state.point_goal(game_state.current_level)


func _on_game_state_level_changed(_level: int) -> void:
	_apply_trick_gate()


func _on_game_state_ability_unlocked(_id: StringName) -> void:
	_apply_trick_gate()


func _on_dialogue_box_sequence_finished() -> void:
	if _unlock_lines_playing:
		_unlock_lines_playing = false
		return
	if _unlock_lines != null:
		_play_unlock_lines.call_deferred()
	if trick_gate == TrickGate.AFTER_DIALOGUE:
		give_tricks()
	if _dialogue_is_cutscene:
		_dialogue_is_cutscene = false
		set_cutscene(false)
	elif hud != null:
		hud.visible = true
	_unlock_free_goal()
	start_course()
	_handle_dialogue_finished()


func _on_repaint_finished(_look: Appearance) -> void:
	var creator := _repaint
	if creator != null:
		creator.name = "%sClosing" % REPAINT_NODE_NAME
		creator.hide_ui()
		creator.queue_free()
	_close_repaint()


func _on_repaint_exiting(creator: PaintCreator) -> void:
	if creator == _repaint:
		_close_repaint()


func _close_repaint() -> void:
	if _repaint == null:
		return
	_repaint = null
	var camera := _camera_before_repaint
	_camera_before_repaint = null
	if is_instance_valid(camera) and camera.is_inside_tree():
		camera.make_current()
	elif skater != null:
		skater.camera.make_current()
	if hud != null:
		hud.visible = _hud_before_repaint
	if is_instance_valid(dialogue_box) and _dialogue_before_repaint:
		dialogue_box.visible = true
	repaint_finished.emit()
