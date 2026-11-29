class_name RideFx
extends Node
## Feel polish for the [Skater] it is a child of (user picks, 2026-11-27): it only watches
## the skater and adds effects, it never steers the ride (except [b]unstick[/b], a safety
## net).
##
## [br]- [b]Landing dust[/b]: landing from a fall faster than [member dust_min_fall_speed]
##   throws a puff ([member dust]) in the colour of the ground landed on, bigger for harder
##   landings, and bumps the pad.
## [br]- [b]Hard-landing shake[/b]: hard landings and bails shake the camera (its
##   [code]h_offset[/code]/[code]v_offset[/code], see [member trauma]), scaled by the fall
##   speed.
## [br]- [b]Speed FOV kick[/b]: the field of view widens by up to [member fov_kick] degrees
##   between [member fov_kick_from] and [member fov_kick_full] m/s. It yields to anything
##   else that changes the field of view (the shift dash, a portal crossing) until that
##   settles.
## [br]- [b]Rocket rumble[/b]: while the rocket boost burns the camera shakes at least
##   [member rocket_shake] and the field of view widens by a further [member rocket_fov_kick]
##   degrees, so the boost's speed is felt.
## [br]- [b]Wall-scrape sparks[/b]: riding into a wall faster than [member scrape_min_speed]
##   sprays sparks at the contact ([member scrape]) with a scratchy metal tick.
## [br]- [b]Unstick[/b]: if the rider's body overlaps solid geometry for
##   [constant STUCK_FRAMES] frames running (wedged in art), it is moved to the nearest
##   clear spot (up first, then around) and [signal unstuck] fires.
## [br]- [b]Camera see-through[/b]: smaller art between the camera and the rider fades out
##   ([member see_through_alpha]) and stops pushing the camera in; it fades back once clear.
##   Big art (wider than [member see_through_max_size]: terrain, the huge faces) still pulls
##   the camera in as before.
## [br]- [b]Hand speed trails[/b]: thin ribbons follow both hands when faster than
##   [member trail_speed] or high in the air.
## [br]- [b]Perfect-land flash[/b]: a clean landing of a trick after at least
##   [member perfect_air_time] s of air flashes a chrome glint at the board
##   ([member glint]) and slows time to [member perfect_time_scale] for
##   [member perfect_slow_seconds] real seconds.
## [br]- [b]Combo-coloured sparks[/b]: the grind sparks run white-orange, then gold from a
##   2x multiplier, then a hot god-white-violet from 5x.

## Emitted when the rider was moved out of geometry it was wedged in.
signal unstuck(from: Vector3, to: Vector3)
## Emitted on a perfect landing (the glint and time slow).
signal perfect_landed

## Frames of overlap before the rider counts as wedged.
const STUCK_FRAMES := 8
## Names of the effect nodes added to the skater.
const DUST_NAME := "LandingDust"
const SCRAPE_NAME := "WallScrape"
const GLINT_NAME := "PerfectGlint"
const DRIFT_SPARKS_NAME := "DriftSparks"
const TRAIL_NAME := "HandTrails"
## Seconds of hand path a trail shows.
const TRAIL_SECONDS := 0.12
## Spark colours by combo heat: (hot, cool) per stage.
const SPARK_STAGES: Array[Array] = [
	[Color(1.0, 0.95, 0.7), Color(1.0, 0.35, 0.05)],
	[Color(1.0, 0.97, 0.6), Color(1.0, 0.75, 0.1)],
	[Color(1.0, 1.0, 1.0), Color(0.7, 0.4, 1.0)],
]

@export_group("Landing")
@export var dust_min_fall_speed: float = 7.0
## Fall speed (m/s) for the biggest puff and the strongest shake.
@export var hard_fall_speed: float = 28.0
## Camera shake strength (trauma 0..1) for the hardest landing; a bail adds
## [member bail_trauma].
@export var landing_trauma: float = 0.55
@export var bail_trauma: float = 0.5
## A long fall rumbles the camera: trauma is kept at least this much times
## [member Skater.fall_heaviness] squared while falling (it never builds up past that).
@export var fall_shake: float = 0.25
## Largest camera offset (m) at full trauma.
@export var shake_offset: float = 0.35

@export_group("Speed")
## Cruising is 8 m/s and a full push 16, so the kick starts right at cruise: pushing harder
## reads on screen, not only boosts and long falls (cruising itself stays calm).
@export var fov_kick: float = 12.0
@export var fov_kick_from: float = 8.0
@export var fov_kick_full: float = 30.0
## Extra field of view (degrees) while the rocket boost burns.
@export var rocket_fov_kick: float = 10.0
## Camera shake (trauma) kept at least this high while the rocket boost burns.
@export var rocket_shake: float = 0.3
## Hand trails show above this speed (m/s), or after this long in the air.
@export var trail_speed: float = 24.0
@export var trail_air_time: float = 0.7

@export_group("Scrape")
@export var scrape_min_speed: float = 7.0

@export_group("Drift")
## Drift sparks spray from the tail wheels while [member Skater.drifting] at this speed or
## faster (m/s), thicker the faster and harder the turn.
@export var drift_spark_speed: float = 5.0

@export_group("Camera see-through")
@export var see_through_enabled: bool = true
## Art bigger than this (m, largest side) is never faded.
@export var see_through_max_size: float = 90.0
## How transparent faded art gets (0 = solid, 1 = gone).
@export var see_through_alpha: float = 0.8

@export_group("Perfect landing")
@export var perfect_air_time: float = 0.8
@export var perfect_time_scale: float = 0.35
@export var perfect_slow_seconds: float = 0.12

## Camera shake 0..1, decaying.
var trauma: float = 0.0
## The extra field of view applied now (degrees).
var fov_kick_now: float = 0.0
## Effect nodes (built when the skater is ready).
var dust: CPUParticles3D = null
var scrape: CPUParticles3D = null
var glint: CPUParticles3D = null
var drift_sparks: CPUParticles3D = null
## True while drift sparks are spraying.
var drift_sparking: bool = false
var _drift_tick: float = 0.0
var trails: MeshInstance3D = null
## True while the hand trails are drawn.
var trails_showing: bool = false
## True while scrape sparks are spraying.
var scraping: bool = false
## Art bodies faded for the camera now (instance ids).
var faded: Dictionary[int, float] = {}
## Frames in a row the body has overlapped geometry.
var stuck_frames: int = 0

var _skater: Skater = null
var _fall_speed: float = 0.0
var _trick_this_air: bool = false
var _fov_written: float = NAN
var _fov_base: float = NAN
var _fov_yield: float = 0.0
var _scrape_tick: float = 0.0
var _hands: PackedInt32Array = []
var _skeleton: Skeleton3D = null
var _trail_points: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
var _trail_times: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
## BoneAttachment3Ds on the hands: they follow the pose as drawn (after the pose modifier).
var _hand_marks: Array[BoneAttachment3D] = []
var _trail_clock: float = 0.0
var _trail_fade: float = 0.0
var _slow_active: bool = false
var _noise_t: float = 0.0
var _fit_shape: CapsuleShape3D = CapsuleShape3D.new()
var _fit_query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	_skater = get_parent() as Skater
	if _skater == null:
		set_physics_process(false)
		return
	_skater.landed.connect(_on_landed)
	_skater.took_off.connect(func() -> void: _trick_this_air = false)
	_skater.trick_performed.connect(func(_id: StringName) -> void: _trick_this_air = true)
	_skater.grab_started.connect(func(_id: StringName) -> void: _trick_this_air = true)
	_hook_grapple_impacts.call_deferred()
	dust = _make_dust()
	scrape = _make_scrape()
	glint = _make_glint()
	trails = _make_trails()
	drift_sparks = _make_drift_sparks()
	for node: Node3D in [dust, scrape, glint, trails, drift_sparks]:
		add_child.call_deferred(node)
	_fit_query.shape = _fit_shape
	_find_hands.call_deferred()


func _exit_tree() -> void:
	if _slow_active:
		Engine.time_scale = 1.0
		_slow_active = false
	_restore_all_faded()


func _physics_process(delta: float) -> void:
	if _skater == null or not _skater.is_inside_tree():
		return
	var grind := _skater.grind_ability
	var grinding := grind != null and grind.grinding
	_check_stuck(grinding)
	_tick_scrape(delta, grinding)
	_tick_drift_sparks(delta)
	_tint_sparks(grind)
	_fall_speed = maxf(-_skater.velocity.y, 0.0)


func _process(delta: float) -> void:
	if _skater == null or not _skater.is_inside_tree():
		return
	var camera := _camera()
	_tick_shake(delta, camera)
	_tick_fov(delta, camera)
	_tick_see_through(camera)
	_tick_trails(delta)


# --- landing ---------------------------------------------------------------------------


func _on_landed(clean: bool) -> void:
	var fall := _fall_speed
	var hard := clampf((fall - dust_min_fall_speed) / maxf(hard_fall_speed - dust_min_fall_speed,
			0.01), 0.0, 1.0)
	if fall >= dust_min_fall_speed:
		_puff(hard)
		_rumble(0.25 + 0.5 * hard, 0.5 * hard, 0.15 + 0.1 * hard)
	var added := landing_trauma * hard * hard
	if not clean:
		added += bail_trauma
	trauma = clampf(trauma + added, 0.0, 1.0)
	if clean and _trick_this_air and _skater.last_air_time >= perfect_air_time:
		_perfect()
	_trick_this_air = false


func _puff(hard: float) -> void:
	if dust == null or not dust.is_inside_tree():
		return
	var feet := _skater.global_position
	var color: Variant = SurfaceColor.below(_skater.get_world_3d().direct_space_state,
			feet + Vector3.UP * 0.5, PhysicsLayers.WORLD_MASK, [_skater.get_rid()])
	var tint := (color as Color) if color is Color else Color(0.75, 0.72, 0.68)
	tint = tint.lerp(Color(0.85, 0.85, 0.85), 0.25)
	dust.color_ramp = _fade_ramp(Color(tint, 0.55), Color(tint, 0.0))
	dust.global_position = feet + Vector3.UP * 0.1
	dust.initial_velocity_min = 2.0 + 3.0 * hard
	dust.initial_velocity_max = 4.0 + 7.0 * hard
	dust.scale_amount_min = 0.6 + 0.8 * hard
	dust.scale_amount_max = 1.2 + 1.6 * hard
	dust.restart()


# --- shake and field of view -----------------------------------------------------------


func _tick_shake(delta: float, camera: Camera3D) -> void:
	if camera == null:
		return
	_noise_t += delta
	trauma = maxf(trauma - delta * 1.8, 0.0)
	if _skater != null:
		trauma = maxf(trauma, fall_shake * _skater.fall_heaviness * _skater.fall_heaviness)
		if _rocket_burning():
			trauma = maxf(trauma, rocket_shake)
	var amount := trauma * trauma * shake_offset
	camera.h_offset = amount * sin(_noise_t * 47.0) * cos(_noise_t * 13.0)
	camera.v_offset = amount * sin(_noise_t * 59.0 + 1.3) * cos(_noise_t * 17.0)


func _tick_fov(delta: float, camera: Camera3D) -> void:
	if camera == null:
		return
	if is_nan(_fov_base):
		# The first look only learns the view: a view carried in through a portal this frame
		# is someone else's, and the speed widening may be writing it too.
		_fov_base = camera.fov
		_fov_written = camera.fov
		return
	if not is_equal_approx(camera.fov, _fov_written):
		# Someone else (the shift dash, a portal crossing) moved it: stand back until it is
		# left alone for a moment, then carry on from there.
		_fov_yield = 0.4
		_fov_written = camera.fov
		return
	if _fov_yield > 0.0:
		_fov_yield -= delta
		return
	var speed := _skater.velocity.length()
	var target := fov_kick * clampf((speed - fov_kick_from) / maxf(fov_kick_full - fov_kick_from,
			0.01), 0.0, 1.0)
	if _rocket_burning():
		target += rocket_fov_kick
	fov_kick_now = lerpf(fov_kick_now, target, 1.0 - exp(-4.0 * delta))
	var base := camera.fov - _last_kick(camera)
	camera.fov = base + fov_kick_now
	camera.set_meta(&"ride_fx_kick", fov_kick_now)
	_fov_written = camera.fov


func _rocket_burning() -> bool:
	var rocket := _skater.rocket_boost if _skater != null else null
	return rocket != null and rocket.enabled and rocket.boosting


func _last_kick(camera: Camera3D) -> float:
	return float(camera.get_meta(&"ride_fx_kick", 0.0))


# --- wall scrape -----------------------------------------------------------------------


func _tick_scrape(delta: float, grinding: bool) -> void:
	_scrape_tick = maxf(_scrape_tick - delta, 0.0)
	var contact := Vector3.ZERO
	var normal := Vector3.ZERO
	var speed := Vector2(_skater.velocity.x, _skater.velocity.z).length()
	if not grinding and _skater.is_on_wall() and speed >= scrape_min_speed:
		for i: int in _skater.get_slide_collision_count():
			var hit := _skater.get_slide_collision(i)
			var n := hit.get_normal()
			if absf(n.y) < 0.5:
				contact = hit.get_position()
				normal = n
				break
	scraping = normal != Vector3.ZERO
	if scrape == null or not scrape.is_inside_tree():
		return
	scrape.emitting = scraping
	if not scraping:
		return
	var back := -_skater.velocity.normalized()
	var side := normal.cross(Vector3.UP)
	if side.is_zero_approx():
		side = Vector3.RIGHT
	scrape.global_transform = Transform3D(Basis(side.normalized(), Vector3.UP,
			(back + normal * 0.6).normalized()).orthonormalized(), contact)
	if _scrape_tick <= 0.0:
		_scrape_tick = 0.11
		var director := get_node_or_null(^"/root/AudioDirector")
		if director != null and director.has_method(&"play_cue"):
			director.call(&"play_cue", &"land_metal", contact, -12.0, randf_range(1.6, 2.1))


## Sparks off the tail wheels through a drift, thrown out of the turn and back, with a quiet
## scratchy metal tick.
func _tick_drift_sparks(delta: float) -> void:
	_drift_tick = maxf(_drift_tick - delta, 0.0)
	var speed := Vector2(_skater.velocity.x, _skater.velocity.z).length()
	drift_sparking = _skater.drifting and _skater.is_on_floor() and speed >= drift_spark_speed
	if drift_sparks == null or not drift_sparks.is_inside_tree():
		return
	drift_sparks.emitting = drift_sparking
	if not drift_sparking:
		return
	var heading := _skater.heading
	var side := heading.cross(Vector3.UP).normalized()
	var steer := Input.get_axis("move_left", "move_right")
	# The tail swings out of the turn: sparks come off the outside, behind the rider.
	var out := -side * signf(steer) if absf(steer) > 0.1 else Vector3.ZERO
	var at := _skater.global_position - heading * 0.45 + out * 0.2 + Vector3.UP * 0.06
	var spray := (-heading + out * 0.8 + Vector3.UP * 0.35).normalized()
	var across := spray.cross(Vector3.UP)
	if across.is_zero_approx():
		across = Vector3.RIGHT
	drift_sparks.global_transform = Transform3D(Basis(across.normalized(), Vector3.UP,
			spray).orthonormalized(), at)
	# Faster and harder turns throw the sparks further.
	var throw := clampf(0.6 + 0.4 * absf(steer) + speed / 60.0, 0.6, 1.6)
	drift_sparks.initial_velocity_min = 3.0 * throw
	drift_sparks.initial_velocity_max = 8.0 * throw
	if _drift_tick <= 0.0:
		_drift_tick = 0.14
		var director := get_node_or_null(^"/root/AudioDirector")
		if director != null and director.has_method(&"play_cue"):
			director.call(&"play_cue", &"land_metal", at, -18.0, randf_range(1.8, 2.3))


# --- unstick ---------------------------------------------------------------------------


func _check_stuck(grinding: bool) -> void:
	if grinding or not _skater.collision_layer:
		stuck_frames = 0
		return
	var holder := _skater.body_shape
	var capsule := holder.shape as CapsuleShape3D if holder != null else null
	if capsule == null or holder.disabled:
		stuck_frames = 0
		return
	if _overlaps(_skater.global_position, capsule, holder):
		stuck_frames += 1
	else:
		stuck_frames = 0
	if stuck_frames < STUCK_FRAMES:
		return
	stuck_frames = 0
	var from := _skater.global_position
	for offset: Vector3 in _escape_offsets():
		if not _overlaps(from + offset, capsule, holder):
			_skater.global_position = from + offset
			_skater.velocity.y = maxf(_skater.velocity.y, 0.0)
			unstuck.emit(from, from + offset)
			return


## True when the rider's capsule (a little narrower and lifted, so resting contact never
## counts) at origin [param at] overlaps solid geometry.
func _overlaps(at: Vector3, capsule: CapsuleShape3D, holder: CollisionShape3D) -> bool:
	_fit_shape.radius = capsule.radius * 0.85
	_fit_shape.height = maxf(capsule.height - 0.3, _fit_shape.radius * 2.0)
	_fit_query.transform = Transform3D(Basis.IDENTITY, at + holder.position + Vector3.UP * 0.15)
	_fit_query.collision_mask = _skater.collision_mask & GrindEdges.MASK
	_fit_query.exclude = [_skater.get_rid()]
	return not _skater.get_world_3d().direct_space_state.intersect_shape(_fit_query, 1).is_empty()


static func _escape_offsets() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for up: float in [0.5, 1.0, 1.5, 2.0, 3.0]:
		out.append(Vector3.UP * up)
	for reach: float in [0.75, 1.5, 3.0]:
		for lift: float in [0.0, 1.0]:
			for k: int in 8:
				var angle := TAU * k / 8.0
				out.append(Vector3(cos(angle) * reach, lift, sin(angle) * reach))
	for up: float in [4.0, 6.0, 9.0]:
		out.append(Vector3.UP * up)
	return out


# --- camera see-through ----------------------------------------------------------------

## Most art bodies whose lookups are kept (see [member _drawn_cache]); past it they are
## dropped and found again.
const DRAWN_CACHE_MAX := 256

## The meshes each art body draws, by body instance id, and whether it is small enough to
## fade. The camera's rays meet the same few bodies frame after frame; finding their meshes
## (find_children) and boxing them for every hit, every frame, was wasted work.
var _drawn_cache: Dictionary[int, Array] = {}
var _fadeable_cache: Dictionary[int, bool] = {}


func _tick_see_through(camera: Camera3D) -> void:
	if not see_through_enabled or camera == null:
		_restore_all_faded()
		return
	var rig := _skater.camera_rig
	var arm := rig.get_node_or_null(^"SpringArm3D") as SpringArm3D if rig != null else null
	if arm == null:
		return
	var head := _skater.global_position + Vector3.UP * 1.6
	# Where the camera would be with nothing in the way.
	var ideal := arm.global_position + arm.global_basis.z * arm.spring_length
	var space := _skater.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_skater.get_rid()]
	var seen: Dictionary[int, bool] = {}
	for i: int in 4:
		var query := PhysicsRayQueryParameters3D.create(head, ideal, arm.collision_mask, exclude)
		query.hit_back_faces = true
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var body := hit["collider"] as CollisionObject3D
		if body == null:
			break
		exclude.append(body.get_rid())
		if body.is_in_group(InvisibleBarrier.GROUP) or not _fadeable(body):
			continue
		seen[body.get_instance_id()] = true
		if not faded.has(body.get_instance_id()):
			_fade(body, arm, true)
		faded[body.get_instance_id()] = 0.3
	for id: int in faded.keys():
		if seen.has(id):
			continue
		faded[id] -= get_process_delta_time()
		if faded[id] <= 0.0:
			var body := instance_from_id(id) as CollisionObject3D
			if body != null:
				_fade(body, arm, false)
			faded.erase(id)


func _fadeable(body: CollisionObject3D) -> bool:
	if not (body is StaticBody3D or body is AnimatableBody3D):
		return false
	var id := body.get_instance_id()
	if _fadeable_cache.has(id):
		return _fadeable_cache[id]
	var drawn := _drawn_cached(body)
	if drawn.is_empty():
		return false
	var box := AABB()
	for i: int in drawn.size():
		var b := drawn[i].global_transform * drawn[i].get_aabb()
		box = b if i == 0 else box.merge(b)
	var fits := maxf(box.size.x, maxf(box.size.y, box.size.z)) <= see_through_max_size
	_fadeable_cache[id] = fits
	return fits


## [method _drawn] of [param body], kept from the first time it is asked (meshes since freed
## are left out).
func _drawn_cached(body: Node) -> Array[MeshInstance3D]:
	var id := body.get_instance_id()
	var out: Array[MeshInstance3D] = []
	if _drawn_cache.has(id):
		for node: Variant in _drawn_cache[id]:
			if is_instance_valid(node):
				out.append(node as MeshInstance3D)
		return out
	if _drawn_cache.size() >= DRAWN_CACHE_MAX:
		_drawn_cache.clear()
		_fadeable_cache.clear()
	out = _drawn(body)
	_drawn_cache[id] = out
	return out


static func _drawn(body: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: Node in body.find_children("*", "MeshInstance3D", true, false):
		out.append(node as MeshInstance3D)
	return out


func _fade(body: CollisionObject3D, arm: SpringArm3D, out: bool) -> void:
	if out:
		arm.add_excluded_object(body.get_rid())
	else:
		arm.remove_excluded_object(body.get_rid())
	for drawn: MeshInstance3D in _drawn_cached(body):
		var tween := drawn.create_tween()
		tween.tween_property(drawn, "transparency", see_through_alpha if out else 0.0, 0.18)


func _restore_all_faded() -> void:
	if faded.is_empty():
		return
	var rig := _skater.camera_rig if _skater != null else null
	var arm := rig.get_node_or_null(^"SpringArm3D") as SpringArm3D if rig != null else null
	for id: int in faded.keys():
		var body := instance_from_id(id) as CollisionObject3D
		if body == null:
			continue
		if arm != null:
			arm.remove_excluded_object(body.get_rid())
		for drawn: MeshInstance3D in _drawn_cached(body):
			drawn.transparency = 0.0
	faded.clear()


# --- hand trails -----------------------------------------------------------------------


func _find_hands() -> void:
	_skeleton = _skater.rig.find_child("Skeleton3D", true, false) as Skeleton3D \
			if _skater.rig != null else null
	if _skeleton == null:
		return
	var picks := PackedInt32Array()
	for side: String in ["l", "r"]:
		for bone: int in _skeleton.get_bone_count():
			var bone_name := _skeleton.get_bone_name(bone).to_lower()
			if bone_name.contains("hand") and not bone_name.contains("index") \
					and not bone_name.contains("thumb") and not bone_name.contains("finger") \
					and (bone_name.ends_with("_" + side) or bone_name.ends_with("." + side)
						or bone_name.begins_with(side + "_")
						or bone_name.contains("left" if side == "l" else "right")):
				picks.append(bone)
				break
	_hands = picks
	for bone: int in picks:
		var mark := BoneAttachment3D.new()
		mark.name = "RideFxHand%d" % bone
		mark.bone_idx = bone
		_skeleton.add_child(mark)
		_hand_marks.append(mark)


func _tick_trails(delta: float) -> void:
	if trails == null or not trails.is_inside_tree() or _hand_marks.size() < 2:
		return
	var speed := _skater.velocity.length()
	var want := speed >= trail_speed or _skater.air_time >= trail_air_time
	_trail_fade = move_toward(_trail_fade, 1.0 if want else 0.0, delta * 4.0)
	_trail_clock += delta
	trails_showing = _trail_fade > 0.01
	for h: int in 2:
		var points := _trail_points[h]
		var times := _trail_times[h]
		var now := _trail_clock
		points.append(_hand_marks[h].global_position)
		times.append(now)
		while times.size() > 2 and now - times[0] > TRAIL_SECONDS:
			points.remove_at(0)
			times.remove_at(0)
		_trail_points[h] = points
		_trail_times[h] = times
	var mesh := trails.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if not trails_showing:
		trails.visible = false
		return
	trails.visible = true
	var camera := _camera()
	var eye := camera.global_position if camera != null else _skater.global_position
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var drew := false
	for h: int in 2:
		var points := _trail_points[h]
		for i: int in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			if a.distance_squared_to(b) < 1e-6:
				continue
			var t0 := float(i) / (points.size() - 1)
			var t1 := float(i + 1) / (points.size() - 1)
			var side := (b - a).cross(eye - a)
			if side.is_zero_approx():
				continue
			side = side.normalized()
			var w0 := side * 0.03 * t0
			var w1 := side * 0.03 * t1
			var c0 := Color(0.85, 0.95, 1.0, 0.45 * t0 * t0 * _trail_fade)
			var c1 := Color(0.85, 0.95, 1.0, 0.45 * t1 * t1 * _trail_fade)
			for corner: Array in [[a - w0, c0], [b - w1, c1], [b + w1, c1],
					[a - w0, c0], [b + w1, c1], [a + w0, c0]]:
				mesh.surface_set_color(corner[1] as Color)
				mesh.surface_add_vertex(corner[0] as Vector3)
			drew = true
	if not drew:
		# An empty surface is an error: add one invisible triangle.
		for k: int in 3:
			mesh.surface_set_color(Color(0, 0, 0, 0))
			mesh.surface_add_vertex(_skater.global_position)
	mesh.surface_end()


# --- perfect landing -------------------------------------------------------------------


func _perfect() -> void:
	if glint != null and glint.is_inside_tree():
		glint.global_position = _skater.global_position + Vector3.UP * 0.25
		glint.restart()
	_rumble(0.3, 0.6, 0.18)
	perfect_landed.emit()
	if _slow_active or not is_equal_approx(Engine.time_scale, 1.0) or get_tree().paused:
		return
	_slow_active = true
	Engine.time_scale = perfect_time_scale
	var timer := get_tree().create_timer(perfect_slow_seconds, true, false, true)
	timer.timeout.connect(func() -> void:
		if _slow_active:
			Engine.time_scale = 1.0
			_slow_active = false)


# --- grapple impacts ------------------------------------------------------------------


## Camera shake added by the double hook kick and by the slingshot (user 2026-11-29: "add
## more like impact to using the two").
@export var double_hook_trauma: float = 0.5
@export var slingshot_trauma: float = 0.65
## Last impact shake the grapple gave (read-out for tests): 0 until one.
var last_grapple_impact: float = 0.0


func _hook_grapple_impacts() -> void:
	var grapple := _skater.grapple_ability if _skater != null else null
	if grapple == null or not grapple.has_signal(&"double_hooked"):
		return
	grapple.double_hooked.connect(func(_speed: float) -> void:
		_grapple_impact(double_hook_trauma, 0.5, 0.9, 0.22))
	grapple.slingshot_launched.connect(func(_speed: float) -> void:
		_grapple_impact(slingshot_trauma, 0.7, 1.0, 0.3))
	grapple.release_timed.connect(func(perfect: bool) -> void:
		if perfect:
			_grapple_impact(0.3, 0.3, 0.6, 0.15))


func _grapple_impact(shake: float, weak: float, strong: float, seconds: float) -> void:
	trauma = clampf(trauma + shake, 0.0, 1.0)
	last_grapple_impact = shake
	if glint != null and glint.is_inside_tree():
		glint.global_position = _skater.global_position + Vector3.UP * 0.6
		glint.restart()
	_rumble(weak, strong, seconds)


# --- combo-coloured sparks -------------------------------------------------------------


var _spark_stage: int = -1


func _tint_sparks(grind: GrindAbility) -> void:
	if grind == null:
		return
	var multiplier := 1.0
	var level := _level()
	if level != null and level.score_keeper != null:
		multiplier = level.score_keeper.combo.multiplier
	var stage := 0 if multiplier < 2.0 else (1 if multiplier < 5.0 else 2)
	if stage == _spark_stage:
		return
	_spark_stage = stage
	grind.tint_sparks(SPARK_STAGES[stage][0] as Color, SPARK_STAGES[stage][1] as Color)


# --- helpers ---------------------------------------------------------------------------


func _level() -> LevelController:
	var node := _skater.get_parent()
	while node != null:
		if node is LevelController:
			return node as LevelController
		node = node.get_parent()
	return null


func _camera() -> Camera3D:
	var rig := _skater.camera_rig
	if rig == null:
		return null
	return rig.get_node_or_null(^"SpringArm3D/Camera3D") as Camera3D


func _rumble(weak: float, strong: float, seconds: float) -> void:
	for pad: int in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, weak, strong, seconds)


static func _fade_ramp(start: Color, end: Color) -> Gradient:
	var ramp := Gradient.new()
	ramp.set_color(0, start)
	ramp.set_color(1, end)
	return ramp


func _make_dust() -> CPUParticles3D:
	var made := CPUParticles3D.new()
	made.name = DUST_NAME
	made.top_level = true
	made.local_coords = false
	made.one_shot = true
	made.emitting = false
	made.explosiveness = 0.9
	made.amount = 22
	made.lifetime = 0.7
	made.direction = Vector3(0.0, 0.15, 0.0)
	made.spread = 180.0
	made.flatness = 0.85
	made.gravity = Vector3(0.0, 0.6, 0.0)
	made.damping_min = 4.0
	made.damping_max = 7.0
	made.scale_amount_curve = _grow_curve()
	var puff := SphereMesh.new()
	puff.radius = 0.18
	puff.height = 0.36
	puff.radial_segments = 8
	puff.rings = 4
	var soft := StandardMaterial3D.new()
	soft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	soft.vertex_color_use_as_albedo = true
	soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = soft
	made.mesh = puff
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


static func _grow_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.4))
	curve.add_point(Vector2(1.0, 1.0))
	return curve


func _make_scrape() -> CPUParticles3D:
	var made := CPUParticles3D.new()
	made.name = SCRAPE_NAME
	made.top_level = true
	made.local_coords = false
	made.emitting = false
	made.amount = 40
	made.lifetime = 0.3
	made.direction = Vector3(0.0, 0.5, 1.0)
	made.spread = 40.0
	made.initial_velocity_min = 2.0
	made.initial_velocity_max = 6.0
	made.gravity = Vector3(0.0, -14.0, 0.0)
	made.particle_flag_align_y = true
	made.color_ramp = _fade_ramp(Color(1.0, 0.95, 0.7), Color(1.0, 0.35, 0.05, 0.0))
	made.mesh = _streak_mesh(Vector3(0.035, 0.22, 0.035))
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


func _make_drift_sparks() -> CPUParticles3D:
	var made := CPUParticles3D.new()
	made.name = DRIFT_SPARKS_NAME
	made.top_level = true
	made.local_coords = false
	made.emitting = false
	made.amount = 70
	made.lifetime = 0.35
	made.direction = Vector3(0.0, 0.0, 1.0)
	made.spread = 28.0
	made.initial_velocity_min = 3.0
	made.initial_velocity_max = 8.0
	made.gravity = Vector3(0.0, -16.0, 0.0)
	made.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	made.emission_sphere_radius = 0.12
	made.particle_flag_align_y = true
	made.color_ramp = _fade_ramp(Color(1.0, 0.85, 0.35), Color(1.0, 0.35, 0.0, 0.0))
	made.mesh = _streak_mesh(Vector3(0.03, 0.2, 0.03))
	# Mixed, not added: added light washes out to white over pale concrete.
	((made.mesh as BoxMesh).material as StandardMaterial3D).blend_mode = \
			BaseMaterial3D.BLEND_MODE_MIX
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


func _make_glint() -> CPUParticles3D:
	var made := CPUParticles3D.new()
	made.name = GLINT_NAME
	made.top_level = true
	made.local_coords = false
	made.one_shot = true
	made.emitting = false
	made.explosiveness = 1.0
	made.amount = 16
	made.lifetime = 0.35
	made.direction = Vector3.UP
	made.spread = 180.0
	made.flatness = 0.3
	made.initial_velocity_min = 3.0
	made.initial_velocity_max = 5.0
	made.gravity = Vector3.ZERO
	made.damping_min = 8.0
	made.damping_max = 10.0
	made.particle_flag_align_y = true
	made.color_ramp = _fade_ramp(Color(1.0, 1.0, 1.0), Color(0.75, 0.85, 1.0, 0.0))
	made.mesh = _streak_mesh(Vector3(0.03, 0.5, 0.03))
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


static func _streak_mesh(size: Vector3) -> BoxMesh:
	var streak := BoxMesh.new()
	streak.size = size
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak.material = glow
	return streak


func _make_trails() -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.name = TRAIL_NAME
	made.top_level = true
	made.mesh = ImmediateMesh.new()
	made.visible = false
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	made.material_override = glow
	return made
