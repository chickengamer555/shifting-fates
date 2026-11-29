class_name ScoreBookScreen
extends Control
## The score book (main menu: "I wish to see the score book"; user 2026-11-29): the player's
## records from the [code]ScoreBook[/code] autoload, one trial at a time, in the level
## select's Chrome Halo look.
##
## Under the question, the trial's place in gold over its name in chrome, arrows either side
## and a row of pips, as on the [LevelSelect]; left / right (keys, pad, the arrows) choose.
## Below, a dark plaque lists the trial's highest score, its best combo and each course's best
## time (the tutorial's practice course marked as such), "--" where there is none yet. A
## trial not reached yet ([member reached]) or not made ([method LevelNames.is_added]) is
## sealed: a gold lock, a dimmed name and "This trial is sealed" in place of the records.
## One wish below: return ([signal closed]; Escape / Circle too).

## The player went back.
signal closed

const TITLE_TEXT := "Your score book"
const BACK_TEXT := "I wish to return"
const SEALED_TEXT := "This trial is sealed"
const SCORE_TEXT := "Highest score"
const COMBO_TEXT := "Best combo"
const COURSES_TEXT := "Courses"
const NO_COURSES_TEXT := "No course ridden yet"
const NONE_TEXT := "--"
const PRACTICE_TEXT := " (practice)"
const LOCK_GLYPH := ""
const LOCK_SIZE := 40
const LOCK_GAP := 18.0
const SEALED_NAME_ALPHA := 0.45
## Sizes (px) and places (from the top, on the menu's 720 px tall layout).
const TITLE_SIZE := 32
const TRIAL_SIZE := 24
const NAME_SIZE := 46
const ROW_SIZE := 21
const HEAD_SIZE := 17
const TITLE_TOP := 236.0
const TRIAL_TOP := 290.0
const NAME_TOP := 318.0
const PIPS_TOP := 394.0
const PLAQUE_TOP := 414.0
const PLAQUE_WIDTH := 520.0
const PLAQUE_PAD := Vector2(26.0, 12.0)
const ROW_GAP := 4
const BACK_TOP := 640.0
const WISH_WIDTH := 460.0
const ARROW_SIZE := Vector2(64.0, 64.0)
const ARROW_SPREAD := 400.0
const ARROW_FONT_SIZE := 34
const PIP_SIZE := 9.0
const PIP_GAP := 12
const PIP_ON := Color(1.0, 0.86, 0.55)
const PIP_OFF := Color(1.0, 1.0, 1.0, 0.28)
const PIP_SEALED := Color(1.0, 1.0, 1.0, 0.4)
const PLAQUE_FILL := Color(0.02, 0.025, 0.05, 0.72)
const PLAQUE_EDGE := Color(1.0, 0.86, 0.55, 0.55)
const ROW_INK := Color(0.93, 0.94, 0.97)
const VALUE_INK := Color(1.0, 0.86, 0.55)
const DIM_INK := Color(0.93, 0.94, 0.97, 0.5)

## The trial on show (0 the prologue).
var selected: int = 1
## Furthest trial reached (0 the prologue): later trials are sealed. Defaults to all.
var reached: int = 8:
	set(value):
		reached = value
		if is_node_ready():
			show_selected()

var _trial_label: Label = null
var _name_label: Label = null
var _lock_label: Label = null
var _rows: VBoxContainer = null
var _pips: Array[Panel] = []
var _back: WishButton = null


func _ready() -> void:
	set_meta("verify_unit", "ScoreBook")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label("Title", TITLE_TEXT, TITLE_SIZE, TITLE_TOP, 700, false, 2)
	_trial_label = _label("Trial", "", TRIAL_SIZE, TRIAL_TOP, 700, true, 2)
	_name_label = _label("LevelName", "", NAME_SIZE, NAME_TOP, 900, false, 4)
	_lock_label = _add_lock()
	_add_arrow("Previous", "<", -1)
	_add_arrow("Next", ">", 1)
	_add_pips()
	_add_plaque()
	_back = WishButton.new()
	_back.name = "Back"
	_back.text = BACK_TEXT
	_back.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_back.offset_left = -WISH_WIDTH * 0.5
	_back.offset_right = WISH_WIDTH * 0.5
	_back.offset_top = BACK_TOP
	_back.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_back.pressed.connect(_on_back_pressed)
	add_child(_back)
	UiSounds.wire_back(_back)
	visibility_changed.connect(_on_visibility_changed)
	show_selected()


func _enter_tree() -> void:
	var book := _book()
	if book != null and not book.is_connected(&"changed", show_selected):
		book.connect(&"changed", show_selected)


func _exit_tree() -> void:
	var book := _book()
	if book != null and book.is_connected(&"changed", show_selected):
		book.disconnect(&"changed", show_selected)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# The left stick arrives as d-pad steps (InputBindings' menu stick), not motion.
	if event is InputEventJoypadMotion:
		return
	if event.is_action_pressed(&"ui_left", true):
		step(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_right", true):
		step(1)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


## True if trial [param index] is made and reached (its records are shown).
func is_open(index: int) -> bool:
	return LevelNames.is_added(index) and index <= reached


## Shows the trial [param by] places on (wrapping round the nine).
func step(by: int) -> void:
	selected = posmod(selected + by, LevelNames.NAMES.size())
	show_selected()


## The record rows on show, as text ("Highest score: 12,345", ...), for checks.
func row_texts() -> PackedStringArray:
	var out := PackedStringArray()
	if _rows == null:
		return out
	for row: Node in _rows.get_children():
		var parts := PackedStringArray()
		for label: Node in row.get_children():
			if label is Label:
				parts.append((label as Label).text)
		if row is Label:
			parts.append((row as Label).text)
		out.append(": ".join(parts) if parts.size() == 2 else "".join(parts))
	return out


func show_selected() -> void:
	if _trial_label == null or not is_inside_tree():
		return
	_trial_label.text = LevelNames.trial_of(selected)
	_name_label.text = LevelNames.name_of(selected)
	var open := is_open(selected)
	_name_label.modulate.a = 1.0 if open else SEALED_NAME_ALPHA
	_lock_label.visible = not open
	_place_lock()
	for index: int in _pips.size():
		var style := _pips[index].get_theme_stylebox("panel") as StyleBoxFlat
		var sealed := not is_open(index)
		var colour := PIP_ON if index == selected else (PIP_SEALED if sealed else PIP_OFF)
		style.draw_center = not sealed or index == selected
		style.bg_color = colour
		style.border_color = colour
		style.set_border_width_all(1 if sealed else 0)
	_fill_rows(open)


func _fill_rows(open: bool) -> void:
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	if not open:
		_rows.add_child(_line(SEALED_TEXT, ROW_SIZE, DIM_INK, HORIZONTAL_ALIGNMENT_CENTER))
		return
	var book := _book()
	var score := 0 if book == null else int(book.call(&"best_score", selected))
	var combo := 0 if book == null else int(book.call(&"best_combo", selected))
	_rows.add_child(_pair(SCORE_TEXT, _points(score)))
	_rows.add_child(_pair(COMBO_TEXT, _points(combo)))
	var head := _line(COURSES_TEXT.to_upper(), HEAD_SIZE, VALUE_INK, HORIZONTAL_ALIGNMENT_LEFT)
	head.name = "CoursesHead"
	_rows.add_child(head)
	var courses: Array = [] if book == null else book.call(&"courses", selected) as Array
	if courses.is_empty():
		_rows.add_child(_line(NO_COURSES_TEXT, ROW_SIZE, DIM_INK, HORIZONTAL_ALIGNMENT_LEFT))
	for course: Dictionary in courses:
		var title := String(course["name"]) + (PRACTICE_TEXT if bool(course["practice"]) \
				else "")
		_rows.add_child(_pair(title, ScoreBookFormat.time(float(course["time"]))))


func _pair(title: String, value: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := _line(title, ROW_SIZE, ROW_INK, HORIZONTAL_ALIGNMENT_LEFT)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	row.add_child(_line(value, ROW_SIZE, VALUE_INK if value != NONE_TEXT else DIM_INK,
			HORIZONTAL_ALIGNMENT_RIGHT))
	return row


static func _line(text: String, font_size: int, ink: Color,
		align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_font_override("font", FontLibrary.title_font(700))
	label.add_theme_color_override("font_color", ink)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _points(value: int) -> String:
	return NONE_TEXT if value <= 0 else ScoreBookFormat.grouped(value)


func _book() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"ScoreBook") if tree != null else null


func _place_lock() -> void:
	var font := _name_label.get_theme_font("font")
	var width := font.get_string_size(_name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			NAME_SIZE).x
	var right := -width * 0.5 - LOCK_GAP
	_lock_label.offset_left = right - LOCK_SIZE * 1.5
	_lock_label.offset_right = right


func _add_plaque() -> void:
	var plaque := PanelContainer.new()
	plaque.name = "Records"
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = PLAQUE_FILL
	style.border_color = PLAQUE_EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = PLAQUE_PAD.x
	style.content_margin_right = PLAQUE_PAD.x
	style.content_margin_top = PLAQUE_PAD.y
	style.content_margin_bottom = PLAQUE_PAD.y
	plaque.add_theme_stylebox_override("panel", style)
	plaque.set_anchors_preset(Control.PRESET_CENTER_TOP)
	plaque.offset_left = -PLAQUE_WIDTH * 0.5
	plaque.offset_right = PLAQUE_WIDTH * 0.5
	plaque.offset_top = PLAQUE_TOP
	plaque.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(plaque)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", ROW_GAP)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(_rows)


func _label(label_name: String, text: String, font_size: int, top: float, weight: int,
		gold: bool, depth: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_font_override("font", FontLibrary.title_font(weight))
	ChromeKit.chrome_label(label, gold, depth)
	label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	label.offset_left = -440.0
	label.offset_right = 440.0
	label.offset_top = top
	label.offset_bottom = top + font_size * 1.5
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _add_lock() -> Label:
	var lock := Label.new()
	lock.name = "Lock"
	lock.text = LOCK_GLYPH
	lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lock.add_theme_font_size_override("font_size", LOCK_SIZE)
	var icons := FontLibrary.icon_font()
	if icons != null:
		lock.add_theme_font_override("font", icons)
	ChromeKit.chrome_label(lock, true, 3)
	lock.set_anchors_preset(Control.PRESET_CENTER_TOP)
	lock.offset_top = NAME_TOP
	lock.offset_bottom = NAME_TOP + NAME_SIZE * 1.5
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.visible = false
	add_child(lock)
	return lock


func _add_arrow(arrow_name: String, text: String, by: int) -> void:
	var arrow := WishButton.new()
	arrow.name = arrow_name
	arrow.text = text
	arrow.custom_minimum_size = ARROW_SIZE
	arrow.add_theme_font_size_override("font_size", ARROW_FONT_SIZE)
	arrow.set_anchors_preset(Control.PRESET_CENTER_TOP)
	var centre := ARROW_SPREAD * float(by)
	arrow.offset_left = centre - ARROW_SIZE.x * 0.5
	arrow.offset_right = centre + ARROW_SIZE.x * 0.5
	arrow.offset_top = NAME_TOP + NAME_SIZE * 0.75 - ARROW_SIZE.y * 0.5
	arrow.offset_bottom = arrow.offset_top + ARROW_SIZE.y
	arrow.pressed.connect(step.bind(by))
	add_child(arrow)
	arrow.focus_mode = Control.FOCUS_NONE


func _add_pips() -> void:
	var row := HBoxContainer.new()
	row.name = "Pips"
	row.add_theme_constant_override("separation", PIP_GAP)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.set_anchors_preset(Control.PRESET_CENTER_TOP)
	row.offset_left = -200.0
	row.offset_right = 200.0
	row.offset_top = PIPS_TOP
	row.offset_bottom = PIPS_TOP + PIP_SIZE
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for index: int in LevelNames.NAMES.size():
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2.ONE * PIP_SIZE
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(int(PIP_SIZE))
		style.bg_color = PIP_OFF
		pip.add_theme_stylebox_override("panel", style)
		row.add_child(pip)
		_pips.append(pip)


func _on_back_pressed() -> void:
	closed.emit()


func _on_visibility_changed() -> void:
	if visible:
		show_selected()
		_back.grab_focus.call_deferred()
