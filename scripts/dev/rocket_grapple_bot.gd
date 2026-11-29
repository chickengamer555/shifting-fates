extends "res://scripts/dev/dash_check_bot.gd"
## Dev-only real-play checks for the rocket boost on a grapple rope, on level 1's flat run,
## through real InputEventKey / InputEventMouseButton only (the skater is only placed at the
## start spot, as a spawn does). A hookable slab is added over the run (disclosed: the run
## has nothing overhead to hook).
##
## Scenarios ([member scenario]):
## [br]- [code]rope_boost[/code] / [code]rope_plain[/code]: Shift pushes 1 s, arrow up 0.5 s,
##   Space jumps, the left mouse button hooks the slab ([member slab_height] m up) and stays
##   held until the rope lets go on its own (or 3 s). rope_boost presses middle mouse (the
##   boost) as the hook sticks and holds it; rope_plain never boosts. [member top_rope_speed]
##   = fastest the body went while hooked, [member exit_speed] its speed 2 frames after the
##   rope let go, [member fuel_used] tank burned while hooked.
## [br]- [code]zip_boost[/code] / [code]zip_plain[/code]: the same with the slab high enough
##   that the hook zips first; [member zip_time] = seconds from sticking until the zip ends.

## Height (m) of the slab over the run (setup).
var slab_height: float = 18.0
var top_rope_speed: float = 0.0
var exit_speed: float = 0.0
var fuel_used: float = 0.0
var zip_time: float = -1.0
var rope_let_go: bool = false
var hooked_at_all: bool = false


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "RocketGrapple")
	super._ready()


func _run() -> void:
	await _wait(0.5)
	match scenario:
		"rope_boost", "zip_boost":
			await _rope(true)
		"rope_plain", "zip_plain":
			await _rope(false)
	_release_all()
	_boost_button(false)
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	_finish(PackedStringArray())


func _rope(boost: bool) -> void:
	await _ready_on_flat()
	var slab := StaticBody3D.new()
	slab.name = "HookSlab"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# The low slab ends just past where the crosshair hooks it (x ~40.5), so the swing rises
	# past its edge instead of into its underside; the high one is long (a far zip).
	var low := slab_height < 30.0
	box.size = Vector3(66.0 if low else 160.0, 1.0, 60.0)
	shape.shape = box
	slab.add_child(shape)
	level.add_child(slab)
	slab.global_position = FLAT_START + FLAT_FACING * (13.0 if low else 60.0) \
		+ Vector3.UP * slab_height
	_key(KEY_PUSH, true)
	await _wait(1.0)
	_key(KEY_UP, true)
	await _wait(0.5)
	_key(KEY_UP, false)
	_key(KEY_JUMP, true)
	await _wait(0.12)
	_key(KEY_JUMP, false)
	await _wait(0.1)
	_key(KEY_PUSH, false)
	var grapple := skater.grapple_ability
	var rocket := skater.rocket_boost
	_mouse_button(MOUSE_BUTTON_LEFT, true)
	hooked_at_all = await _until(func() -> bool: return grapple.is_active(), 0.5)
	if not hooked_at_all:
		_log("ROPE never stuck")
		return
	_log("ANCHOR %s from %s" % [_v(grapple.rope(0).anchor if grapple.rope(0).attached
		else grapple.rope(1).anchor), _v(skater.global_position)])
	if boost:
		_boost_button(true)
	var fuel_from := rocket.fuel
	var stuck_at := _time
	var end := _time + 3.0
	while _time < end and grapple.is_active():
		await get_tree().physics_frame
		top_rope_speed = maxf(top_rope_speed, skater.velocity.length())
		if zip_time < 0.0 and not bool(grapple.get("_zip")[0]) \
				and not bool(grapple.get("_zip")[1]):
			zip_time = _time - stuck_at
	rope_let_go = not grapple.is_active()
	fuel_used = fuel_from - rocket.fuel
	await get_tree().physics_frame
	await get_tree().physics_frame
	exit_speed = skater.velocity.length()
	_boost_button(false)
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	_log("ROPE boost=%s slab=%.0f top=%.1f exit=%.1f fuel=%.2f zip=%.2f let_go=%s" % [boost,
		slab_height, top_rope_speed, exit_speed, fuel_used, zip_time, rope_let_go])
