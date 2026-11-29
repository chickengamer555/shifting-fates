class_name LevelSelect
extends Control
## The level select: the main menu's Play opens it (from the start since 2026-11-28; it was
## offered only once the game was beaten), and the credits end on it.
##
## One trial at a time, in the main menu's Chrome Halo look: under the question, the trial's
## place in gold ("Prologue", "Trial III") over its name in big chrome letters, arrows either
## side and a row of pips for where it sits among the nine. The menu's live background
## ([member live_pan]) flies through the chosen level's own art. Left / right (keys, pad,
## the arrows) choose; two wishes below, as on the main menu: ride this trial, or return.
## A trial not made yet ([method LevelNames.is_added]) shows a gold lock beside its dimmed
## name and a hollow pip, and its ride wish is sealed (disabled, never emits).

## The player picked [param level] (0 the intro, 1..8 the numbered levels).
signal level_chosen(level: int)
## The player went back.
signal closed

const TITLE_TEXT := "Which trial do you wish to ride?"
const RIDE_TEXT := "I wish to ride this trial"
const BACK_TEXT := "I wish to return"
const SEALED_TEXT := "This trial is sealed"
## Font Awesome Solid's lock.
const LOCK_GLYPH := "\uf023"
const LOCK_SIZE := 40
## Gap (px) between the lock and the start of the name.
const LOCK_GAP := 18.0
## A sealed trial's name is drawn this see-through.
const SEALED_NAME_ALPHA := 0.45
const POINTS_TEXT := "Your points: %s"
## Sizes (px) and places (from the top, on the menu's 720 px tall layout).
const TITLE_SIZE := 32
const TRIAL_SIZE := 26
const NAME_SIZE := 54
const POINTS_SIZE := 18
const TITLE_TOP := 252.0
const TRIAL_TOP := 318.0
const NAME_TOP := 352.0
const PIPS_TOP := 438.0
const POINTS_TOP := 456.0
const WISHES_TOP := 500.0
const WISH_WIDTH := 460.0
const ARROW_SIZE := Vector2(64.0, 64.0)
const ARROW_SPREAD := 400.0
const ARROW_FONT_SIZE := 34
const PIP_SIZE := 9.0
const PIP_GAP := 12
const PIP_ON := Color(1.0, 0.86, 0.55)
const PIP_OFF := Color(1.0, 1.0, 1.0, 0.28)
## A sealed trial's pip: a hollow ring of this colour.
const PIP_SEALED := Color(1.0, 1.0, 1.0, 0.4)
## Seconds the choice must rest before the background loads that level (each load is a
## whole level's art, so flicking through does not load every one on the way).
const ART_DELAY := 0.35

## The menu's live background, shown flying through the chosen level. Null: none.
var live_pan: MenuLivePan = null
## The points carried after the game is beaten; negative hides the line.
var points: int = -1:
	set(value):
		points = value
		if is_node_ready():
			_show_points()
## The level on show (0 the intro).
var selected: int = 0
## Furthest trial the player has reached (0 the prologue): trials past it are sealed like
## trials not made yet (user 2026-11-29: a fresh save must not start with trials open).
## Defaults to every trial (the test hub and a beaten game).
var reached: int = 8:
	set(value):
		reached = value
		if is_node_ready():
			_show_selected()

var _trial_label: Label = null
var _name_label: Label = null
var _points_label: Label = null
var _lock_label: Label = null
var _pips: Array[Panel] = []
var _ride: WishButton = null
var _back: WishButton = null
var _art_wait: float = -1.0
## The live background's own levels, put back when the select closes.
var _pan_paths: PackedStringArray = []


func _ready() -> void:
	set_meta("verify_unit", "LevelSelect")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label("Title", TITLE_TEXT, TITLE_SIZE, TITLE_TOP, 700, false, 2)
	_trial_label = _label("Trial", "", TRIAL_SIZE, TRIAL_TOP, 700, true, 2)
	_name_label = _label("LevelName", "", NAME_SIZE, NAME_TOP, 900, false, 4)
	_points_label = _label("Points", "", POINTS_SIZE, POINTS_TOP, 600, false, 1)
	_lock_label = _add_lock()
	_add_arrow("Previous", "<", -1)
	_add_arrow("Next", ">", 1)
	_add_pips()
	var column := VBoxContainer.new()
	column.name = "Wishes"
	column.add_theme_constant_override("separation", 16)
	column.set_anchors_preset(Control.PRESET_CENTER_TOP)
	column.offset_left = -WISH_WIDTH * 0.5
	column.offset_right = WISH_WIDTH * 0.5
	column.offset_top = WISHES_TOP
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(column)
	_ride = _wish(RIDE_TEXT)
	_ride.name = "Ride"
	_ride.pressed.connect(_on_ride_pressed)
	column.add_child(_ride)
	_back = _wish(BACK_TEXT)
	_back.name = "Back"
	_back.pressed.connect(_on_back_pressed)
	column.add_child(_back)
	UiSounds.wire_back(_back)
	visibility_changed.connect(_on_visibility_changed)
	_show_points()
	_show_selected()


func _process(delta: float) -> void:
	if _art_wait < 0.0:
		return
	_art_wait -= delta
	if _art_wait < 0.0:
		_show_art()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# A held stick streams motion events, and each one past the deadzone reads as a fresh
	# ui_left / ui_right press: answering them stepped a trial every frame (user, 2026-11-28:
	# "the joystick way too sensitive"). InputBindings turns the left stick into d-pad steps
	# for menus (one per push, then a timed repeat), which arrive here as buttons.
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


## True if the trial on show can be ridden (it is made yet).
func is_selected_open() -> bool:
	return is_open(selected)


## True if trial [param index] is made yet and reached.
func is_open(index: int) -> bool:
	return LevelNames.is_added(index) and index <= reached


## Shows the trial [param by] places on (wrapping round the nine).
func step(by: int) -> void:
	selected = posmod(selected + by, LevelNames.NAMES.size())
	_show_selected()
	_art_wait = ART_DELAY


func _show_selected() -> void:
	_trial_label.text = LevelNames.trial_of(selected)
	_name_label.text = LevelNames.name_of(selected)
	var open := is_selected_open()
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
	var had_focus := _ride.has_focus()
	_ride.disabled = not open
	_ride.text = RIDE_TEXT if open else SEALED_TEXT
	_ride.focus_mode = Control.FOCUS_ALL if open else Control.FOCUS_NONE
	if had_focus and not open:
		_back.grab_focus()
	elif open and _back.has_focus() and is_visible_in_tree():
		_ride.grab_focus()


## Puts the lock just left of the name's first letter.
func _place_lock() -> void:
	var font := _name_label.get_theme_font("font")
	var width := font.get_string_size(_name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			NAME_SIZE).x
	var right := -width * 0.5 - LOCK_GAP
	_lock_label.offset_left = right - LOCK_SIZE * 1.5
	_lock_label.offset_right = right


func _show_points() -> void:
	_points_label.visible = points >= 0
	_points_label.text = POINTS_TEXT % _grouped(points)


func _show_art() -> void:
	if live_pan == null:
		return
	live_pan.change_to(PackedStringArray([LevelNames.ART[selected]]))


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
	# WishButton takes focus on ready; the arrows are for the mouse (keys and pad use left /
	# right), so focus stays on the two wishes.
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


static func _wish(text: String) -> WishButton:
	var button := WishButton.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


## [param value] with thousands separated by commas ("12,345").
static func _grouped(value: int) -> String:
	var digits := str(absi(value))
	var parts: PackedStringArray = []
	while digits.length() > 3:
		parts.insert(0, digits.substr(digits.length() - 3))
		digits = digits.substr(0, digits.length() - 3)
	parts.insert(0, digits)
	return ",".join(parts)


func _on_ride_pressed() -> void:
	if is_selected_open():
		level_chosen.emit(selected)


func _on_back_pressed() -> void:
	closed.emit()


func _on_visibility_changed() -> void:
	if visible:
		(_ride if is_selected_open() else _back).grab_focus.call_deferred()
		if live_pan != null and _pan_paths.is_empty():
			_pan_paths = live_pan.target_paths
		_show_art()
	elif live_pan != null and not _pan_paths.is_empty():
		live_pan.change_to(_pan_paths)
		_pan_paths = PackedStringArray()
