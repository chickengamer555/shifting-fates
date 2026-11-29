class_name TutorialCourse
extends Node3D
## A level's course: teaches one move at a time, on the fly, while the player rides.
##
## The steps are the level dialogue's lines that name a [member DialogueLine.course_step]
## (see [CourseProgress] for the step ids and what finishes each). The current step sits in
## a chrome prompt at the bottom of the screen ([ChromeKit]): a gold chrome title naming the
## move, a brushed-silver slab with the step count and the line's words (controls named for
## the device in use, [method DialogueLine.shown_text]) and, when the player gets it wrong, a
## hint under them (a bailed trick, a missed or refused grapple). A step with a target
## ([method set_target]) gets a big gold chrome arrow bobbing over it in the world (drawn
## through walls, so it can always be found) and, while the target is off screen, a gold
## arrow at the screen's edge pointing the way; a [CourseLandingZone] target is drawn as a
## gold circle on the ground while its step is on. A [constant CourseProgress.NOTE] step is
## read, not done: it moves on after [member note_seconds]. When a step is done the prompt
## flashes [member praise_text] and the next one comes up. While lessons are left the level
## keeps its portal shut ([signal lessons_completed]).
##
## Call down: the level calls [method bind], [method set_target] and [method start]; the
## course only listens to the skater's, its grapple's and the score keeper's signals. It
## shows only while the skater may ride ([member Skater.input_enabled]): hidden in
## cutscenes, the paint screen and while the level sleeps.

## The current step changed to [param id] (after the praise for the last one).
signal step_changed(id: StringName)
## Every step is done.
signal course_finished
## Every lesson is done: the course is on its [constant CourseProgress.PORTAL] step or past
## the end. The level keeps its portal shut until then.
signal lessons_completed

## The chrome's gold and bronze ([ChromeKit]): the arrows wear [constant ARROW_STOPS], edged
## in its darkest bronze.
## How much of the title's height stands above the slab's top edge.
const TITLE_RISE := 0.78
const ARROW_COLOR := Color("#e7b968")
const ARROW_EDGE := Color("#3a220c")
const ARROW_SHINE := Color("#fffbe9")
## The arrows' gold-bronze ramp, top to bottom: the chrome palette's gold and bronze (the
## gold text, plaque and ball stops) with less of the pale highlight, so it reads as metal
## gold rather than cream at a distance.
const ARROW_STOPS: Dictionary[float, Color] = {
	0.0: Color("#f6dc96"), 0.28: Color("#e0a530"), 0.46: Color("#a8742a"),
	0.52: Color("#5a3410"), 0.68: Color("#d9ae63"), 1.0: Color("#e7b968"),
}
## Thickness (m, before [member arrow_scale]) of the world arrow's dark bronze outline.
const ARROW_OUTLINE := 0.09
## Size (px) of the gold ramp texture the arrows are painted with.
const RAMP_SIZE := 64
const HINT_COLOR := Color("#7a1208")
const STEP_FORMAT := "STEP %d / %d"
const SLAB := preload("res://scenes/ui/themes/chrome/slab.png")
## Each step's title over the prompt.
const TITLES: Dictionary[StringName, String] = {
	&"ride": "RIDE", &"push": "PUSH HARD", &"drift": "DRIFT", &"jump": "OLLIE", &"spring": "SPRING JUMP",
	&"flip": "FLIP TRICKS",
	&"board": "BOARD TRICKS", &"ramp": "BIG AIR", &"upgrade": "UPGRADES", &"spin": "SPINS",
	&"grab": "GRABS", &"manual": "MANUALS", &"grind": "GRINDING", &"wall": "WALL RIDE",
	&"grind_trick": "GRIND TRICKS",
	&"dash": "DASH",
	&"combo": "COMBOS", &"hook": "GRAPPLE", &"zip": "ZIP", &"swing": "SWING",
	&"course": "COURSES", &"note": "GOOD TO KNOW", &"goal": "POINT GOAL", &"portal": "PORTAL",
}
const BAIL_HINT := "Bailed! The board must finish turning before you land: start the trick " \
		+ "higher, and let go of the keys before you touch down."
const MISS_HINT := "Missed: put the crosshair on something solid. The marker shows where it " \
		+ "will stick."
const REFUSED_HINT := "That hook can't be used right now."
const GROUND_HOOK_HINT := "Jump first: a hook only pulls you in while you're in the air."
const NEAR_HOOK_HINT := "Too close to pull you in: hook something further away."
## The edge arrow's shape, pointing along +x (px), and its outline.
const EDGE_ARROW_POINTS: Array[Vector2] = [Vector2(26, 0), Vector2(-14, -18), Vector2(-6, 0),
	Vector2(-14, 18)]
const EDGE_OUTLINE_POINTS: Array[Vector2] = [Vector2(32, 0), Vector2(-18, -23), Vector2(-10, 0),
	Vector2(-18, 23)]
const EDGE_SHINE_POINTS: Array[Vector2] = [Vector2(22, -1), Vector2(-11, -15), Vector2(-5, -1)]

## The skater counts as at a [constant CourseProgress.RIDE] target this close (m, level).
@export var reach_radius: float = 9.0
## Height (m) of the world arrow's tip over its target.
@export var arrow_height: float = 2.2
## Size of the world arrow (1: a 1.3 m head on a 1.4 m shaft).
@export var arrow_scale: float = 1.8
## How far (m) the world arrow bobs up and down, and how fast (cycles a second).
@export var bob_height: float = 0.35
@export var bob_rate: float = 1.2
## Turns a second the world arrow spins.
@export var spin_rate: float = 0.5
## Distance (px) of the edge arrow from the screen's border.
@export var edge_margin: float = 56.0
## Shown in the prompt for this long (s) when a step is done.
@export var praise_seconds: float = 1.1
@export var praise_text: String = "NICE!"
## How long (s) a hint stays under the step's words.
@export var hint_seconds: float = 4.0
## How long (s) a [constant CourseProgress.NOTE] step is shown before the next one.
@export var note_seconds: float = 6.0
## A drift steered this long (s) in a row finishes the drift step.
@export var drift_seconds: float = 0.5
## A hook held in the air this long (s) and let go of in the air counts as a swing.
@export var swing_seconds: float = 0.8
## Different moves one banked combo needs for the combo step.
@export var combo_moves: int = 3
## The grind lessons are made easy while they are on (user 2026-11-29: 'Improve grinding part
## of the intro tutorial ... easy to pickup'): a grind needs only [member easy_grind_drop] m
## of fall (a spring jump beside the beam is enough) and the balance bar wobbles at
## [member easy_grind_wobble] of its rate. Every other step, and after the course, uses the
## skater's own values.
@export var easy_grind_steps: Array[StringName] = [&"grind", &"grind_trick"]
@export var easy_grind_drop: float = 0.4
@export_range(0.0, 1.0) var easy_grind_wobble: float = 0.5
## The prompt's slab: its bottom edge this far (px) over the screen's bottom when nothing is
## in its way.
@export var prompt_bottom: float = 34.0
## Space (px) kept between the prompt (its title included) and a [member keep_clear] control.
@export var clear_gap: float = 10.0
## The prompt never lifts its title above this line (px from the screen's top: the HUD strip).
@export var lift_ceiling: float = 80.0
## How quickly (1/s) the prompt slides up out of the way and back down.
@export var lift_rate: float = 14.0

## The step logic.
var progress: CourseProgress = CourseProgress.new()
## Read-outs: the step whose words are shown, the prompt's words, the hint, the arrows.
var shown_step: StringName = &""
var shown_text: String = ""
var hint_text: String = ""
var praising: bool = false
## True once every lesson is done (see [signal lessons_completed]).
var lessons_finished: bool = false
var arrow: Node3D = null
var edge_arrow: Node2D = null
var prompt: Control = null
## Screen controls the prompt lifts itself above while they show where it would cover them:
## the HUD's grind meter (user 2026-11-29: "on tutoiral the text boxs hide the grinding ui
## so moive them up a bit"). The level adds them.
var keep_clear: Array[Control] = []
## How far (px) the prompt is lifted out of the way now.
var lift: float = 0.0

var _skater: Skater = null
## Seconds of steered drift in a row (the drift step).
var _drift_time: float = 0.0
var _keeper: ScoreKeeper = null
var _lines: Array[DialogueLine] = []
var _targets: Dictionary[StringName, Node3D] = {}
var _running: bool = false
var _praise_left: float = 0.0
var _hint_left: float = 0.0
var _note_time: float = 0.0
var _clock: float = 0.0
## When (in [member _clock] seconds) each hook side stuck, while it holds.
var _hooked_at: Dictionary[int, float] = {}
var _ui: CanvasLayer = null
var _title_label: Label = null
var _step_label: Label = null
var _text_label: Label = null
var _hint_label: Label = null
## The skater's own grind values, kept while a grind lesson eases them (empty when not).
var _grind_normal: Dictionary[StringName, float] = {}


func _ready() -> void:
	set_meta("verify_unit", "TutorialCourse")
	_build_arrow()
	_build_ui()
	progress.combo_moves = combo_moves
	progress.step_completed.connect(_on_progress_step_completed)
	progress.step_started.connect(_on_progress_step_started)
	progress.finished.connect(_on_progress_finished)
	if not InputBindings.device_changed.is_connected(_on_input_bindings_device_changed):
		InputBindings.device_changed.connect(_on_input_bindings_device_changed)
	_refresh_visibility()


func _process(delta: float) -> void:
	_clock += delta
	if _running and _praise_left > 0.0:
		_praise_left -= delta
		if _praise_left <= 0.0:
			_show_step()
	if _hint_left > 0.0:
		_hint_left -= delta
		if _hint_left <= 0.0:
			_set_hint("")
	_check_reach()
	_refresh_visibility()
	_tick_note(delta)
	_tick_drift(delta)
	if prompt.visible:
		_place_prompt(delta)
		_place_title()
	_place_arrows()


## Listens to [param skater]'s moves, its grapple and [param keeper]'s combos.
func bind(skater: Skater, keeper: ScoreKeeper) -> void:
	_skater = skater
	_skater.jumped.connect(_on_skater_jumped)
	_skater.pushed.connect(_on_skater_pushed)
	_skater.landed.connect(_on_skater_landed)
	_skater.trick_performed.connect(_on_skater_trick_performed)
	_skater.trick_upgraded.connect(_on_skater_trick_upgraded)
	_skater.spin_landed.connect(_on_skater_spin_landed)
	_skater.grab_started.connect(_on_skater_grab_started)
	_skater.manual_started.connect(_on_skater_manual_started)
	_skater.grind_ability.grind_started.connect(_on_grind_ability_grind_started)
	_skater.grind_ability.grind_trick_changed.connect(_on_grind_ability_grind_trick_changed)
	_skater.shift_phase.activated.connect(_on_shift_phase_activated)
	var grapple := _skater.grapple_ability
	grapple.hook_attached.connect(_on_grapple_hook_attached)
	grapple.hook_missed.connect(_on_grapple_hook_missed)
	grapple.hook_refused.connect(_on_grapple_hook_refused)
	grapple.hook_released.connect(_on_grapple_hook_released)
	if keeper != null:
		_keeper = keeper
		_keeper.trick_scored.connect(_on_keeper_trick_scored)
		_keeper.combo_banked.connect(_on_keeper_combo_banked)


## The world arrow points at [param target] while step [param step] is on.
func set_target(step: StringName, target: Node3D) -> void:
	if target != null:
		_targets[step] = target


## Takes the world arrow off step [param step] (e.g. the practice course once its run is on:
## the course's own arrow points the way then). [method set_target] puts it back.
func clear_target(step: StringName) -> void:
	_targets.erase(step)
	if step == shown_step:
		arrow.visible = false
		edge_arrow.visible = false


## Starts the course with the lines of [param lines] that name a course step, in order.
func start(lines: Array[DialogueLine]) -> void:
	_lines.clear()
	var ids: Array[StringName] = []
	for line: DialogueLine in lines:
		if line.course_step != &"":
			_lines.append(line)
			ids.append(line.course_step)
	_running = not ids.is_empty()
	lessons_finished = false
	_praise_left = 0.0
	_set_hint("")
	progress.start(ids)
	_show_step()


## The level's practice course was ridden inside its time limit.
func notify_course() -> void:
	progress.notify(CourseProgress.EVENT_COURSE)


## The level's point goal was reached (also call it if it already was).
func notify_goal() -> void:
	progress.notify(CourseProgress.EVENT_GOAL)


## True while the course has steps left.
func is_running() -> bool:
	return _running


## The node the current shown step points at, or null.
func current_target() -> Node3D:
	return _targets.get(shown_step, null) as Node3D


## Where the world arrow's tip points this frame (over the target), or [code]null[/code].
func arrow_tip() -> Variant:
	var target := current_target()
	if target == null:
		return null
	var lift := arrow_height
	if target is Portal:
		# Over the ring, not in the opening.
		lift += Portal.CENTRE_HEIGHT + (target as Portal).opening_radius
	return target.global_position + target.global_basis.y.normalized() * lift


## The frame the edge arrow runs along: the screen inset by [member edge_margin], stopping
## above the prompt (px).
func edge_rect() -> Rect2:
	var view := get_viewport().get_visible_rect().size
	var bottom := view.y - edge_margin
	var panel := prompt.get_node_or_null(^"Panel") as Control
	if panel != null and panel.size.y > 0.0:
		bottom = minf(bottom, panel.get_global_rect().position.y - edge_margin * 0.5)
	return Rect2(Vector2.ONE * edge_margin,
		Vector2(view.x - edge_margin * 2.0, bottom - edge_margin))


func _show_step() -> void:
	praising = false
	_note_time = 0.0
	shown_step = progress.current()
	if shown_step == &"":
		shown_text = ""
		_running = false
	else:
		shown_text = _lines[progress.index].shown_text()
		_step_label.text = STEP_FORMAT % [progress.index + 1, progress.steps.size()]
		_title_label.text = TITLES.get(shown_step, String(shown_step).to_upper())
	_text_label.text = shown_text
	# Course markers (landing circles, hook targets) show only while their step is on.
	for target: Node3D in _targets.values():
		if target.is_in_group(CourseHookTarget.GROUP):
			target.visible = target == current_target()
	if shown_step == CourseProgress.GOAL and _keeper != null and _keeper.goal != null \
			and _keeper.goal.is_met():
		notify_goal.call_deferred()
	_ease_grind(_running and easy_grind_steps.has(shown_step))
	step_changed.emit(shown_step)


## Eases the skater's grinding while [param on] (a grind lesson), puts it back otherwise.
func _ease_grind(on: bool) -> void:
	if _skater == null:
		return
	var grind := _skater.grind_ability
	if on and _grind_normal.is_empty():
		_grind_normal = {&"min_grind_drop": grind.min_grind_drop,
			&"wobble_base_rate": grind.wobble_base_rate, &"wobble_growth": grind.wobble_growth}
		grind.min_grind_drop = minf(grind.min_grind_drop, easy_grind_drop)
		grind.wobble_base_rate *= easy_grind_wobble
		grind.wobble_growth *= easy_grind_wobble
	elif not on and not _grind_normal.is_empty():
		for key: StringName in _grind_normal:
			grind.set(key, _grind_normal[key])
		_grind_normal.clear()


func _exit_tree() -> void:
	_ease_grind(false)


func _set_hint(text: String) -> void:
	hint_text = text
	_hint_label.text = text
	_hint_label.visible = text != ""
	_hint_left = hint_seconds if text != "" else 0.0


func _tick_note(delta: float) -> void:
	if not prompt.visible or praising or progress.current() != CourseProgress.NOTE:
		return
	_note_time += delta
	if _note_time >= note_seconds:
		progress.notify(CourseProgress.EVENT_TIMER)


func _check_reach() -> void:
	if not _running or _skater == null or progress.current() != CourseProgress.RIDE:
		return
	var target := _targets.get(CourseProgress.RIDE, null) as Node3D
	if target == null:
		progress.notify(CourseProgress.EVENT_REACHED)
		return
	var gap := target.global_position - _skater.global_position
	gap.y = 0.0
	if gap.length() <= reach_radius:
		progress.notify(CourseProgress.EVENT_REACHED)


func _refresh_visibility() -> void:
	var on := _running and _skater != null and _skater.input_enabled
	prompt.visible = on
	if not on:
		arrow.visible = false
		edge_arrow.visible = false


func _place_arrows() -> void:
	if not prompt.visible:
		return
	var tip: Variant = arrow_tip()
	arrow.visible = tip != null and not praising
	edge_arrow.visible = false
	if not arrow.visible:
		return
	var bob := sin(_clock * TAU * bob_rate) * bob_height
	arrow.global_position = (tip as Vector3) + Vector3.UP * bob
	arrow.rotation.y = fposmod(_clock * TAU * spin_rate, TAU)
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var inner := edge_rect()
	var centre := inner.get_center()
	var spot := camera.unproject_position(tip as Vector3)
	var behind := camera.is_position_behind(tip as Vector3)
	if not behind and inner.has_point(spot):
		return
	var dir := spot - centre
	if behind:
		# Behind the camera: point left or right (turn round), never down into the prompt.
		dir = Vector2(-1.0 if dir.x > 0.0 else 1.0, 0.0)
	dir = dir.normalized()
	var half := inner.size * 0.5
	var reach := minf(half.x / maxf(absf(dir.x), 0.0001), half.y / maxf(absf(dir.y), 0.0001))
	edge_arrow.position = centre + dir * reach
	edge_arrow.rotation = dir.angle()
	edge_arrow.visible = true


func _build_arrow() -> void:
	arrow = Node3D.new()
	arrow.name = "Arrow"
	add_child(arrow)
	arrow.top_level = true
	arrow.scale = Vector3.ONE * arrow_scale
	# The chrome's gold: the gold-bronze ramp painted top to bottom, unlit so it reads the same
	# in sun and shade, drawn over everything, with a dark bronze outline like the chrome text
	# so it stands out on gold and brown level art too.
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = gold_ramp()
	material.no_depth_test = true
	material.render_priority = 10
	var outline := StandardMaterial3D.new()
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.albedo_color = ARROW_EDGE
	outline.cull_mode = BaseMaterial3D.CULL_FRONT
	outline.grow = true
	outline.grow_amount = ARROW_OUTLINE
	outline.no_depth_test = true
	outline.render_priority = 9
	material.next_pass = outline
	var head := CylinderMesh.new()
	head.top_radius = 0.9
	head.bottom_radius = 0.0
	head.height = 1.3
	head.radial_segments = 24
	head.material = material
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.3
	shaft.bottom_radius = 0.3
	shaft.height = 1.4
	shaft.radial_segments = 16
	shaft.material = material
	for part: Array in [["Head", head, 0.65], ["Shaft", shaft, 2.0]]:
		var node := MeshInstance3D.new()
		node.name = part[0] as String
		node.mesh = part[1] as Mesh
		node.position = Vector3.UP * (part[2] as float)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arrow.add_child(node)
	arrow.visible = false


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.name = "CourseUi"
	_ui.layer = 2
	add_child(_ui)
	prompt = Control.new()
	prompt.name = "Prompt"
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(prompt)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -prompt_bottom
	panel.custom_minimum_size = Vector2(600, 0)
	var slab := StyleBoxTexture.new()
	slab.texture = SLAB
	slab.texture_margin_left = 30.0
	slab.texture_margin_top = 30.0
	slab.texture_margin_right = 30.0
	slab.texture_margin_bottom = 38.0
	slab.content_margin_left = 26.0
	slab.content_margin_right = 26.0
	slab.content_margin_top = 16.0
	slab.content_margin_bottom = 16.0
	panel.add_theme_stylebox_override(&"panel", slab)
	prompt.add_child(panel)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 2)
	panel.add_child(column)
	_step_label = _make_label("StepLabel", FontLibrary.ui_font(800), 13)
	ChromeKit.ink_label(_step_label)
	_step_label.add_theme_constant_override(&"line_spacing", 0)
	column.add_child(_step_label)
	_text_label = _make_label("TextLabel", FontLibrary.ui_font(650), 21)
	ChromeKit.ink_label(_text_label)
	column.add_child(_text_label)
	_hint_label = _make_label("HintLabel", FontLibrary.ui_font(700), 17)
	ChromeKit.ink_label(_hint_label)
	_hint_label.add_theme_color_override(&"font_color", HINT_COLOR)
	_hint_label.visible = false
	column.add_child(_hint_label)
	# The move's name in gold chrome, standing on the slab's top edge (placed each frame by
	# _place_title: a PanelContainer would stretch it over the slab).
	_title_label = _make_label("TitleLabel", FontLibrary.title_font(), 34)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title_label.custom_minimum_size = Vector2.ZERO
	prompt.add_child(_title_label)
	ChromeKit.chrome_label(_title_label, true, 3, 3)
	edge_arrow = Node2D.new()
	edge_arrow.name = "EdgeArrow"
	edge_arrow.scale = Vector2.ONE * 1.6
	for part: Array in [["Outline", EDGE_OUTLINE_POINTS, ARROW_EDGE],
			["Fill", EDGE_ARROW_POINTS, ARROW_COLOR], ["Shine", EDGE_SHINE_POINTS, ARROW_SHINE]]:
		var shape := Polygon2D.new()
		shape.name = part[0] as String
		var points: Array[Vector2] = part[1]
		shape.polygon = PackedVector2Array(points)
		shape.color = part[2] as Color
		edge_arrow.add_child(shape)
		if shape.name == "Fill":
			_paint_gold(shape, points)
	edge_arrow.visible = false
	prompt.add_child(edge_arrow)


## [constant ARROW_STOPS] as a picture, top to bottom.
static func gold_ramp() -> GradientTexture2D:
	var ramp := GradientTexture2D.new()
	ramp.gradient = ChromeKit.gradient(ARROW_STOPS)
	ramp.width = RAMP_SIZE
	ramp.height = RAMP_SIZE
	ramp.fill_from = Vector2(0.0, 0.0)
	ramp.fill_to = Vector2(0.0, 1.0)
	return ramp


## Paints [param shape] with the gold ramp, its top edge pale gold and its bottom warm gold.
func _paint_gold(shape: Polygon2D, points: Array[Vector2]) -> void:
	var top := INF
	var bottom := -INF
	for point: Vector2 in points:
		top = minf(top, point.y)
		bottom = maxf(bottom, point.y)
	var uv := PackedVector2Array()
	for point: Vector2 in points:
		uv.append(Vector2(RAMP_SIZE * 0.5, (point.y - top) / (bottom - top) * RAMP_SIZE))
	shape.texture = gold_ramp()
	shape.uv = uv
	shape.color = Color.WHITE


func _make_label(label_name: String, font: Font, size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(548, 0)
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", size)
	return label


## Slides the slab up over any shown [member keep_clear] control it (or its title) would
## cover at its home at the bottom, and back down once that is gone.
func _place_prompt(delta: float) -> void:
	var panel := prompt.get_node(^"Panel") as Control
	var view := get_viewport().get_visible_rect().size
	var home := view.y - prompt_bottom
	# From the slab's bottom up to the top of the title standing on it.
	var reach := panel.size.y + _title_label.get_combined_minimum_size().y * TITLE_RISE
	var left := panel.get_global_rect().position.x
	var right := panel.get_global_rect().end.x
	var wanted := 0.0
	for control: Control in keep_clear:
		if not is_instance_valid(control) or not control.is_visible_in_tree():
			continue
		var spot := control.get_global_rect()
		if spot.end.x <= left or spot.position.x >= right:
			continue
		if spot.end.y <= home - reach - clear_gap or spot.position.y >= home:
			continue
		wanted = maxf(wanted, home - spot.position.y + clear_gap)
	wanted = minf(wanted, maxf(home - reach - lift_ceiling, 0.0))
	lift = lerpf(lift, wanted, 1.0 - exp(-lift_rate * delta))
	if absf(lift - wanted) < 0.25:
		lift = wanted
	panel.offset_bottom = -(prompt_bottom + lift)


## Stands the title on the slab's top edge, centred.
func _place_title() -> void:
	var panel := prompt.get_node(^"Panel") as Control
	var title_size := _title_label.get_combined_minimum_size()
	_title_label.size = title_size
	_title_label.position = panel.position + Vector2((panel.size.x - title_size.x) * 0.5,
		-title_size.y * TITLE_RISE)


func _on_progress_step_completed(_index: int, _id: StringName) -> void:
	praising = true
	_praise_left = praise_seconds
	_title_label.text = praise_text
	_text_label.text = shown_text
	_set_hint("")
	arrow.visible = false


func _on_progress_step_started(_index: int, id: StringName) -> void:
	if id == CourseProgress.PORTAL:
		_finish_lessons()


func _on_progress_finished() -> void:
	_finish_lessons()
	course_finished.emit()


func _finish_lessons() -> void:
	if lessons_finished:
		return
	lessons_finished = true
	lessons_completed.emit()


## Times a steered drift (a grab held on the ground with A / D) for the drift step.
func _tick_drift(delta: float) -> void:
	if _skater == null or progress.current() != CourseProgress.DRIFT:
		_drift_time = 0.0
		return
	var steering := absf(Input.get_axis("move_left", "move_right")) > 0.3
	_drift_time = _drift_time + delta if _skater.drifting and steering else 0.0
	if _drift_time >= drift_seconds:
		_drift_time = 0.0
		progress.notify(CourseProgress.EVENT_DRIFT)


func _on_skater_pushed() -> void:
	progress.notify(CourseProgress.EVENT_PUSHED)


func _on_skater_jumped(charge: float) -> void:
	progress.notify(CourseProgress.EVENT_JUMPED, charge)


func _on_skater_landed(clean: bool) -> void:
	var zone := current_target() as CourseLandingZone
	if clean and zone != null and zone.contains(_skater.global_position):
		progress.notify(CourseProgress.EVENT_ZONE_LANDED)
	var step := progress.current()
	progress.notify(CourseProgress.EVENT_LANDED, clean)
	if not clean and CourseProgress.TRICK_STEPS.has(step):
		_set_hint(BAIL_HINT)


func _on_skater_trick_performed(trick_id: StringName) -> void:
	progress.notify(CourseProgress.EVENT_TRICK, trick_id)


func _on_skater_trick_upgraded(_old_id: StringName, _new_id: StringName) -> void:
	progress.notify(CourseProgress.EVENT_UPGRADED)


func _on_skater_spin_landed(_spin_id: StringName) -> void:
	progress.notify(CourseProgress.EVENT_SPIN)


func _on_skater_grab_started(_grab_id: StringName) -> void:
	progress.notify(CourseProgress.EVENT_GRAB)


func _on_skater_manual_started(_manual_id: StringName) -> void:
	progress.notify(CourseProgress.EVENT_MANUAL)


func _on_grind_ability_grind_started(_rail: GrindRail) -> void:
	if _skater != null and _skater.grind_ability.wall_riding:
		progress.notify(CourseProgress.EVENT_WALL)
		return
	progress.notify(CourseProgress.EVENT_GRIND)


func _on_grind_ability_grind_trick_changed(trick_id: StringName) -> void:
	if trick_id != GrindTricks.NONE:
		progress.notify(CourseProgress.EVENT_GRIND_TRICK)


func _on_shift_phase_activated() -> void:
	progress.notify(CourseProgress.EVENT_DASH)


func _on_grapple_hook_attached(side: int, point: Vector3) -> void:
	var airborne := _skater.is_airborne()
	_hooked_at[side] = _clock if airborne else -1.0
	var distance := _skater.global_position.distance_to(point)
	if progress.current() == CourseProgress.ZIP:
		if not airborne:
			_set_hint(GROUND_HOOK_HINT)
		elif distance < progress.zip_distance:
			_set_hint(NEAR_HOOK_HINT)
	# A hook on the ground never zips: it counts as no distance.
	progress.notify(CourseProgress.EVENT_HOOKED, distance if airborne else 0.0)


func _on_grapple_hook_released(side: int) -> void:
	var since: float = _hooked_at.get(side, -1.0)
	_hooked_at.erase(side)
	if since >= 0.0 and _skater.is_airborne() and _clock - since >= swing_seconds:
		progress.notify(CourseProgress.EVENT_SWUNG)


func _on_grapple_hook_missed(_side: int) -> void:
	if _running:
		_set_hint(MISS_HINT)


func _on_grapple_hook_refused(_side: int) -> void:
	if _running:
		_set_hint(REFUSED_HINT)




func _on_keeper_trick_scored(trick_name: String) -> void:
	progress.notify(CourseProgress.EVENT_MOVE, trick_name)


func _on_keeper_combo_banked(_points: int, clean: bool) -> void:
	progress.notify(CourseProgress.EVENT_BANKED, clean)


func _on_input_bindings_device_changed(_device: int) -> void:
	if _running and not praising and shown_step != &"":
		shown_text = _lines[progress.index].shown_text()
		_text_label.text = shown_text
