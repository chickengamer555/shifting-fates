extends "res://scripts/dev/rail_hook_bot.gd"
## Dev-only real-play check of ring hooks (see Ring hooks in [GrappleAbility]) on level 3's
## RingCourse, through real InputEventMouseButton and mouse look
## ([method SkaterCamera.look_mouse]) only. The skater is only placed at a start spot, as a
## spawn does.
##
## Scenario [code]ring_hook[/code]: on the ground [member stand_back] m back from the Start
## ring (flat), the view turned with mouse look onto the ring's middle, then the left mouse
## held. The hook should stick on the orb in the middle and zip the rider through the ring,
## starting the run. Then, in the air, the view is turned onto Checkpoint1's middle and the
## left mouse pressed again: through that one too.
##
## Read-outs: [member aimed] (the crosshair's target is the Start ring's orb),
## [member hook_gap] (m, the first hook's anchor from the Start ring's middle),
## [member started] / [member start_seconds] (press to the run starting),
## [member checkpoint] / [member checkpoint_seconds] (second press to Checkpoint1),
## [member hidden_live] (hidden rings whose orb could be hooked: should be 0),
## [member orb_lit] (the Start ring was told it is aimed at).

const COURSE_PATH := ^"RingCourse"

var stand_back: float = 60.0
## Lie-catchers: one TrialRing property set on every ring first.
var ring_setting: String = ""
var ring_value: Variant = null

var hook_gap: float = INF
var started: bool = false
var start_seconds: float = -1.0
var checkpoint: bool = false
var checkpoint_seconds: float = -1.0
var hidden_live: int = -1
var orb_lit: bool = false

var _trial: TimeTrial = null
var _passed: int = 0


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "RingHook")
	super._ready()


func _run() -> void:
	var box := _dialogue_box()
	if box != null:
		await _read_through(box)
	await _wait_for_controls()
	_trial = level.get_node_or_null(COURSE_PATH) as TimeTrial
	if _trial == null:
		_log("ERROR no course at %s" % COURSE_PATH)
		_finish(PackedStringArray(["no course"]))
		return
	if grapple_setting != "":
		skater.grapple_ability.set(grapple_setting, grapple_value)
	var rings: Array[TrialRing] = []
	for child in _trial.get_children():
		if child is TrialRing:
			rings.append(child as TrialRing)
			if ring_setting != "":
				child.set(ring_setting, ring_value)
	_trial.trial_started.connect(func() -> void: started = true)
	_trial.checkpoint_passed.connect(func(_i: int, _c: int, _s: float, _v2: float) -> void:
		_passed += 1)
	var start := _trial.get_node("Start") as TrialRing
	var first := _trial.get_node("Checkpoint1") as TrialRing
	hidden_live = 0
	for ring in rings:
		if not ring.is_shown() and ring.hook_target_live():
			hidden_live += 1
	await _ring_hook(start, true)
	if started:
		await _ring_hook(first, false)
		checkpoint = _passed > 0
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	_release_all()
	_log("RING aimed=%s gap=%.2f started=%s (%.2f s) checkpoint=%s (%.2f s) hidden_live=%d lit=%s"
			% [aimed, hook_gap, started, start_seconds, checkpoint, checkpoint_seconds,
			hidden_live, orb_lit])
	_finish(PackedStringArray())


func _ring_hook(ring: TrialRing, from_ground: bool) -> void:
	var grapple := skater.grapple_ability
	if from_ground:
		var at := _clear_stand(ring)
		var back := at - ring.global_position
		back.y = 0.0
		_place(at, -back.normalized())
		await _wait(0.5)
	var end := _time + 4.0
	while _time < end and not (grapple.target_hookable
			and grapple.aim_point.distance_to(ring.hook_point()) <= 0.05):
		_look_toward(ring.hook_point())
		await get_tree().physics_frame
	var on_orb := grapple.target_hookable \
			and grapple.aim_point.distance_to(ring.hook_point()) <= TrialRing.ORB_HIT_RADIUS + 0.1
	_log("AIM %s hookable=%s aim=%s middle=%s lit=%s" % [ring.name, grapple.target_hookable,
		_v(grapple.aim_point), _v(ring.hook_point()), ring.aimed])
	if from_ground:
		aimed = on_orb
		orb_lit = ring.aimed
	var anchor := [INF]
	var note := func(_side: int, point: Vector3) -> void:
		anchor[0] = point.distance_to(ring.hook_point())
		_log("ATTACH %s gap=%.2f ring_zip=%s zip=%s aim_ring=%s" % [ring.name, anchor[0],
			grapple.get(&"_ring_zip"), grapple.get(&"_zip"), grapple.get(&"_aim_ring")])
	grapple.hook_attached.connect(note)
	var pressed_at := _time
	var passed_before := _passed
	_mouse_button(MOUSE_BUTTON_LEFT, true)
	var limit := _time + 5.0
	while _time < limit:
		if from_ground and started:
			start_seconds = _time - pressed_at
			break
		if not from_ground and _passed > passed_before:
			checkpoint_seconds = _time - pressed_at
			break
		await get_tree().physics_frame
	grapple.hook_attached.disconnect(note)
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	if from_ground:
		hook_gap = anchor[0]
	await get_tree().physics_frame


## A floor spot [member stand_back] m (or a bit nearer or further) from [param ring] flat,
## from which the line to its middle is clear of the level (set-up, as a spawn spot is).
func _clear_stand(ring: TrialRing) -> Vector3:
	var space := skater.get_world_3d().direct_space_state
	var middle := ring.hook_point()
	var fallback := Vector3.ZERO
	for distance: float in [stand_back, stand_back * 1.5, stand_back * 0.7, stand_back * 2.0]:
		for step: int in 12:
			var way := Vector3.FORWARD.rotated(Vector3.UP, step * TAU / 12.0)
			var at := middle + way * distance
			at.y = middle.y + 50.0
			at.y = _floor_y(at)
			if fallback == Vector3.ZERO:
				fallback = at
			var eye := at + Vector3.UP * 2.0
			var query := PhysicsRayQueryParameters3D.create(eye, middle,
					PhysicsLayers.WORLD_MASK | PhysicsLayers.PHASEABLE_MASK, [skater.get_rid()])
			if space.intersect_ray(query).is_empty() and middle.y - at.y < 150.0:
				_log("STAND %s from %s (%.0f m)" % [_v(at), ring.name, eye.distance_to(middle)])
				return at
	return fallback
