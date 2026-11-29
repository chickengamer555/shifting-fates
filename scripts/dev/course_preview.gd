extends Node
## Developer preview of level 1's course: loads the real level, reads the welcome through and
## puts the skater where the course's arrows can be seen, so it can be watched or rendered
## without input. The user arg [code]--course-away[/code] turns the skater away from the
## ramp (shows the screen-edge arrow); [code]--course-step=<n>[/code] skips to step n.

const LEVEL := preload("res://scenes/levels/level_1.tscn")
const ARG_AWAY := "--course-away"
const ARG_STEP := "--course-step="
## Where the skater stands, from the art Ramp (m): out on the flat in front of it.
const STAND_OFF := Vector3(0.0, 0.0, 22.0)

var _level: LevelController = null
var _frame: int = 0


func _ready() -> void:
	_level = LEVEL.instantiate() as LevelController
	add_child(_level)


func _physics_process(_delta: float) -> void:
	_frame += 1
	if _frame != 2:
		return
	var box := _level.dialogue_box
	var guard := 0
	while box.is_playing() and guard < 50:
		box.advance()
		guard += 1
	var args := OS.get_cmdline_user_args()
	var skip := 0
	for arg: String in args:
		if arg.begins_with(ARG_STEP):
			skip = int(arg.trim_prefix(ARG_STEP))
	_skip_steps(skip)
	var mark := (_level.get_node("Art/Objects/Ramp") as Node3D).global_position
	var skater := _level.skater
	skater.global_position = Vector3(mark.x, skater.global_position.y, mark.z) + STAND_OFF
	var facing := mark - skater.global_position
	if args.has(ARG_AWAY):
		facing = -facing
	facing.y = 0.0
	skater.set_heading(facing.normalized())
	skater.camera_rig.snap_behind(skater.global_position, skater.heading)


func _skip_steps(count: int) -> void:
	var course := _level.course
	var lines: Array[DialogueLine] = []
	for line: DialogueLine in _level.find_dialogue(&"level_1").lines:
		if line.course_step != &"":
			lines.append(line)
	course.start(lines.slice(mini(count, lines.size() - 1)))
