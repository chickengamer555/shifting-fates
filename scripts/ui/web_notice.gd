extends CanvasLayer
## The browser edition's opening notice: the game was cut down to run in a browser, and the
## full experience is the downloadable demo. WebQuality shows it once when a web build starts.
## The game waits (paused) behind it until the player presses a key, clicks or presses a pad
## button; that press is also the gesture browsers want before they play sound.

const THEME := preload("res://scenes/ui/themes/menu_theme.tres")
const TITLE := "Browser Edition"
const BODY := ("This game has been optimised and graphically reduced to run in your browser.\n"
		+ "Expect lag and glitches while playing this version.\n"
		+ "Please download the demo for the full experience.")
const PROMPT := "Press any key or click to play"

var _was_paused: bool = false
var _mouse_before: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _closed: bool = false


func _ready() -> void:
	name = &"WebNotice"
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_was_paused = get_tree().paused
	get_tree().paused = true
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if _closed or not _is_press(event):
		return
	get_viewport().set_input_as_handled()
	dismiss()


## Closes the notice and lets the game run again.
func dismiss() -> void:
	if _closed:
		return
	_closed = true
	visible = false
	get_tree().paused = _was_paused
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = _mouse_before
	queue_free()


static func _is_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return (event as InputEventKey).pressed and not (event as InputEventKey).echo
	if event is InputEventMouseButton or event is InputEventJoypadButton:
		return event.is_pressed()
	return false


func _build() -> void:
	var root := Control.new()
	root.theme = THEME
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.025, 0.04, 1.0)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(centre)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(620.0, 0.0)
	column.add_theme_constant_override(&"separation", 22)
	centre.add_child(column)
	column.add_child(_label(TITLE, 40, Color(0.95, 0.84, 0.55)))
	column.add_child(_rule())
	column.add_child(_label(BODY, 22, Color(0.9, 0.92, 0.96)))
	column.add_child(_rule())
	var prompt := _label(PROMPT, 18, Color(0.7, 0.75, 0.82))
	column.add_child(prompt)
	var pulse := prompt.create_tween().set_loops()
	pulse.tween_property(prompt, ^"modulate:a", 0.35, 0.9)
	pulse.tween_property(prompt, ^"modulate:a", 1.0, 0.9)


static func _label(text: String, size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", colour)
	label.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	label.add_theme_constant_override(&"shadow_offset_y", 2)
	return label


static func _rule() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(0.85, 0.72, 0.42, 0.55)
	line.custom_minimum_size = Vector2(0.0, 2.0)
	return line
