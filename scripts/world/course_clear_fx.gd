class_name CourseClearFx
extends Node3D
## The burst played when a [TimeTrial] is finished (user, 2026-11-29: "make more of a visual
## effect when a course is complete").
##
## At the End ring: a white-hot flash, two shockwave hoops racing out of the ring in the
## course's colour, a spray of sparks (white, the course colour, gold) and a light that lights
## up the world round it, plus a camera shake on the rider ([member RideFx.trauma]).
## On screen ([method mount_banner]): a quick additive flash and "COURSE CLEAR" punching in,
## in gold chrome, over a lens-flare streak, with the run's time under it.
## Frees itself when the last part has faded ([constant LIFETIME]).

## Seconds until the whole burst is gone.
const LIFETIME := 2.4
## The shockwave hoops: how many times wider than the ring they grow, and how long (s).
const WAVE_GROW := 7.0
const WAVE_SECONDS := 0.9
## The second hoop starts this much later (s) and grows this much less.
const WAVE_STAGGER := 0.12
const WAVE_SECOND_GROW := 0.65
## The flash ball at the ring's middle: size (times the ring's hole) and seconds.
const FLASH_SIZE := 1.6
const FLASH_SECONDS := 0.35
## Sparks: count, speed range (m/s) and life (s).
const SPARKS := 220
const SPARK_SPEED := Vector2(14.0, 42.0)
const SPARK_LIFE := 1.4
## The light: energy, range (times the ring's hole) and seconds it fades over.
const LIGHT_ENERGY := 12.0
const LIGHT_RANGE := 9.0
const LIGHT_SECONDS := 0.9
## Camera shake added to the rider.
const TRAUMA := 0.4
const GOLD := Color(1.0, 0.8, 0.3)
const HOT := Color(1.0, 0.97, 0.88)

## The course colour the burst wears.
var colour: Color = GOLD
## The ring's hole radius (m).
var ring_radius: float = 5.0
var wave: MeshInstance3D = null
var wave_second: MeshInstance3D = null
var flash: MeshInstance3D = null
var sparks: CPUParticles3D = null
var light: OmniLight3D = null
## The screen part, once [method mount_banner] put it up.
var banner: CourseClearBanner = null


## Plays the burst at [param ring] in [param tint], under [param parent]; shakes
## [param rider]'s camera when it has a RideFx. Returns the burst.
static func burst(parent: Node, ring: TrialRing, tint: Color, rider: Node = null) -> CourseClearFx:
	var fx := CourseClearFx.new()
	fx.name = "CourseClearFx"
	fx.colour = tint
	fx.ring_radius = ring.radius
	# Placed in world space before it enters the tree, so the sparks start at the ring. The
	# hole's middle is the ring's origin; its hole faces the ring's Z.
	fx.top_level = true
	fx.transform = ring.global_transform.orthonormalized()
	parent.add_child(fx)
	if rider != null:
		var ride_fx := rider.get_node_or_null(^"RideFx") as RideFx
		if ride_fx != null:
			ride_fx.trauma = minf(1.0, ride_fx.trauma + TRAUMA)
	return fx


## Puts the screen part ("COURSE CLEAR" and [param time]) up in [param layer].
func mount_banner(layer: Node, time_text: String) -> void:
	if layer == null:
		return
	banner = CourseClearBanner.new()
	banner.name = "CourseClearBanner"
	banner.colour = colour
	banner.time_text = time_text
	layer.add_child(banner)


func _ready() -> void:
	wave = _hoop("Wave", 1.0)
	wave_second = _hoop("WaveSecond", 0.8)
	flash = _flash_ball()
	sparks = _sparks()
	light = OmniLight3D.new()
	light.name = "Light"
	light.light_color = colour.lerp(HOT, 0.4)
	light.light_energy = LIGHT_ENERGY
	light.omni_range = ring_radius * LIGHT_RANGE
	light.shadow_enabled = false
	add_child(light)
	var tween := create_tween().set_parallel(true)
	_grow(tween, wave, WAVE_GROW, 0.0)
	_grow(tween, wave_second, WAVE_GROW * WAVE_SECOND_GROW, WAVE_STAGGER)
	tween.tween_property(flash, ^"scale", Vector3.ONE * 1.6, FLASH_SECONDS) \
			.from(Vector3.ONE * 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(flash.material_override, ^"albedo_color:a", 0.0, FLASH_SECONDS) \
			.from(1.0)
	tween.tween_property(light, ^"light_energy", 0.0, LIGHT_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	sparks.emitting = true
	get_tree().create_timer(LIFETIME, false).timeout.connect(queue_free)


## A shockwave hoop in the ring's plane (the ring's local XY), as wide as the ring.
func _hoop(hoop_name: String, alpha: float) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = ring_radius * 0.92
	torus.outer_radius = ring_radius
	torus.rings = 48
	torus.ring_segments = 8
	var hoop := MeshInstance3D.new()
	hoop.name = hoop_name
	hoop.mesh = torus
	# TorusMesh lies in XZ; the ring's hole faces its Z.
	hoop.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	hoop.material_override = _glow(colour.lerp(HOT, 0.35), alpha)
	hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hoop)
	return hoop


func _flash_ball() -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = ring_radius * FLASH_SIZE * 0.5
	ball.height = ring_radius * FLASH_SIZE
	ball.radial_segments = 24
	ball.rings = 12
	var mesh := MeshInstance3D.new()
	mesh.name = "Flash"
	mesh.mesh = ball
	mesh.material_override = _glow(HOT, 1.0)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	return mesh


func _sparks() -> CPUParticles3D:
	var spray := CPUParticles3D.new()
	spray.name = "Sparks"
	spray.emitting = false
	spray.one_shot = true
	spray.amount = SPARKS
	spray.lifetime = SPARK_LIFE
	spray.explosiveness = 1.0
	spray.local_coords = false
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	spray.emission_ring_axis = Vector3.BACK
	spray.emission_ring_radius = ring_radius
	spray.emission_ring_inner_radius = ring_radius * 0.6
	spray.emission_ring_height = 0.2
	spray.direction = Vector3.FORWARD
	spray.spread = 180.0
	spray.initial_velocity_min = SPARK_SPEED.x
	spray.initial_velocity_max = SPARK_SPEED.y
	spray.gravity = Vector3(0.0, -14.0, 0.0)
	spray.damping_min = 8.0
	spray.damping_max = 16.0
	spray.scale_amount_min = 0.7
	spray.scale_amount_max = 1.5
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	spray.scale_amount_curve = shrink
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.55, 1.0])
	ramp.colors = PackedColorArray([HOT, GOLD, colour, Color(colour, 0.0)])
	spray.color_ramp = ramp
	var spark := BoxMesh.new()
	spark.size = Vector3(0.32, 2.0, 0.32)
	var look := _glow(Color.WHITE, 1.0)
	look.vertex_color_use_as_albedo = true
	spark.material = look
	spray.mesh = spark
	# Streaks: each spark's long Y axis follows its flight.
	spray.particle_flag_align_y = true
	add_child(spray)
	return spray


## Grows [param hoop] to [param grow] times its size while it fades, after [param delay] s.
func _grow(tween: Tween, hoop: MeshInstance3D, grow: float, delay: float) -> void:
	tween.tween_property(hoop, ^"scale", Vector3.ONE * grow, WAVE_SECONDS) \
			.from(Vector3.ONE * 0.6).set_delay(delay) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	var material := hoop.material_override as StandardMaterial3D
	tween.tween_property(material, ^"albedo_color:a", 0.0, WAVE_SECONDS) \
			.set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## An unshaded, additive glow in [param tint] at [param alpha].
static func _glow(tint: Color, alpha: float) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.no_depth_test = false
	look.albedo_color = Color(tint, alpha)
	return look
