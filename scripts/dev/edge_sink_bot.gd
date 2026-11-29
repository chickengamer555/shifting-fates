extends "res://scripts/dev/play_bot.gd"
## Dev-only real-play check that an edge grind never carries the rider into the art whose
## edge it rides (user 2026-11-29: "i know lots of clip in glitches exist").
##
## For each body named in [member targets] (level art, [member level_path]) the rider is
## stood (setup, as a spawn does) [member run_up] m short of and [member drop_height] m over
## the top of the body's mesh, facing it from one of [member headings] compass directions,
## then plays with real input only: middle mouse (rocket boost) for [member boost_seconds] s
## onto the top, then Shift held for [member ride_seconds] s (pushing), no steering.
## Every tick an edge grind runs on that body, the rider's own collision capsule (narrowed
## to [constant PROBE_SHRINK] of its radius and lifted [constant PROBE_LIFT] m off its feet,
## so a board resting on the edge
## never counts) is tested against that body alone.
## Read-outs: [member own_sink_ticks] (ticks the narrowed body was inside the ridden art),
## [member edge_grind_ticks] (ticks spent edge grinding the targets at all),
## [member runs_done].

## Narrowed body: this share of the capsule's radius.
const PROBE_SHRINK := 0.5
## Lifted this far (m) over the feet.
const PROBE_LIFT := 0.6

## Art body names (level art StaticBody3D names) to ride onto, comma separated.
var targets: String = ""
## Compass directions (degrees) tried on each target.
var headings: String = ""
var drop_height: float = 1.2
## How far (m) back from the top the rider starts, and how long the rocket burns.
var run_up: float = 8.0
var boost_seconds: float = 0.35
var ride_seconds: float = 2.5
## Offset (m, x,z) from the top of the mesh's box where the rider is stood.
var top_offset: Vector2 = Vector2.ZERO

var own_sink_ticks: int = 0
var edge_grind_ticks: int = 0
var runs_done: int = 0
var worst_target: String = ""

var _probe: CapsuleShape3D = null
var _query: PhysicsShapeQueryParameters3D = null


func _init() -> void:
	level_path = "res://scenes/levels/level_4.tscn"
	scenario = "edge_sink"
	targets = "12ZCND01"
	headings = "0,135,180,225"


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "EdgeGrindSink")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--targets="):
			targets = arg.trim_prefix("--targets=")
		elif arg.begins_with("--headings="):
			headings = arg.trim_prefix("--headings=")
		elif arg.begins_with("--run-up="):
			run_up = float(arg.trim_prefix("--run-up="))
		elif arg.begins_with("--boost="):
			boost_seconds = float(arg.trim_prefix("--boost="))
		elif arg.begins_with("--drop="):
			drop_height = float(arg.trim_prefix("--drop="))
		elif arg.begins_with("--edge-level="):
			level_path = arg.trim_prefix("--edge-level=")
	super._ready()


func _run() -> void:
	await _wait(0.5)
	await _wait_for_controls()
	await _finish_dialogue()
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_click()
		await _wait(0.1)
	var holder := skater.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
	var capsule := holder.shape as CapsuleShape3D if holder != null else null
	if capsule == null:
		_finish(["no capsule"])
		return
	_probe = CapsuleShape3D.new()
	_probe.radius = capsule.radius * PROBE_SHRINK
	var bottom := holder.position.y - capsule.height * 0.5
	var top := holder.position.y + capsule.height * 0.5
	_probe.height = maxf(top - bottom - PROBE_LIFT, _probe.radius * 2.0)
	_query = PhysicsShapeQueryParameters3D.new()
	_query.shape = _probe
	_query.collision_mask = skater.collision_mask
	_query.exclude = [skater.get_rid()]
	var lift := bottom + PROBE_LIFT + _probe.height * 0.5
	var per_target: Dictionary = {}
	for name: String in targets.split(","):
		var body := _art_body(name.strip_edges())
		if body == null:
			_log("WARN no art body %s" % name)
			continue
		var mesh := body.get_node_or_null(^"Mesh") as MeshInstance3D
		if mesh == null:
			continue
		var box := mesh.global_transform * mesh.get_aabb()
		var spot := box.get_center() + Vector3(top_offset.x, box.size.y * 0.5 + drop_height,
				top_offset.y)
		for h: String in headings.split(","):
			var facing := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(float(h)))
			_release_all()
			_place(spot - facing * run_up, facing)
			skater.velocity = Vector3.ZERO
			await _wait(0.1)
			# Real input: the rocket (middle mouse) carries the rider onto the top.
			_mouse_button(MOUSE_BUTTON_MIDDLE, true)
			await _wait(boost_seconds)
			_mouse_button(MOUSE_BUTTON_MIDDLE, false)
			_key(KEY_PUSH, true)
			var end := _time + ride_seconds
			var sunk := 0
			while _time < end:
				await physics_ticked
				var ga := skater.grind_ability
				if not ga.grinding or ga.rail != null or ga.track == null:
					continue
				if ga.track.body_rid() != body.get_rid():
					continue
				edge_grind_ticks += 1
				_query.transform = Transform3D(Basis.IDENTITY,
						skater.global_position + Vector3.UP * lift)
				for hit: Dictionary in skater.get_world_3d().direct_space_state.intersect_shape(_query, 8):
					if hit.get("rid") == body.get_rid():
						sunk += 1
						_log("INSIDE %s at %s offset=%.2f/%.2f entry_left=%.2f spot=%s" % [name,
							_v(skater.global_position), float(ga.get("_offset")),
							ga.track.length(), float(ga.get("_entry_left")),
							_v(ga.call("_rail_spot"))])
						break
			_key(KEY_PUSH, false)
			runs_done += 1
			own_sink_ticks += sunk
			per_target[name] = int(per_target.get(name, 0)) + sunk
			if sunk > 0:
				_log("SINK %s heading %s: %d ticks inside" % [name, h, sunk])
	for name: String in per_target:
		if worst_target == "" or int(per_target[name]) > int(per_target.get(worst_target, 0)):
			worst_target = name
	_log("EDGE_SINK runs=%d edge_ticks=%d own_sink_ticks=%d worst=%s" % [runs_done,
		edge_grind_ticks, own_sink_ticks, worst_target])
	_release_all()
	_finish([])


func _art_body(name: String) -> StaticBody3D:
	for node: Node in level.find_children(name, "StaticBody3D", true, false):
		return node as StaticBody3D
	return null


func _mouse_button(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = get_viewport().get_visible_rect().size * 0.5
	event.global_position = event.position
	Input.parse_input_event(event)
