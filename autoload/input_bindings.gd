extends Node
## Every control the player can rebind, for the keyboard (keys and mouse buttons) and for a
## controller (buttons, sticks and triggers), saved to [member bindings_path].
##
## Each action in [constant ACTIONS] has one keyboard binding and one controller binding.
## The keyboard defaults are whatever [code]project.godot[/code] gives the action (read once
## at startup); the controller defaults are [constant PAD_DEFAULTS] (PlayStation names: L2 /
## R2 grapple, L3 flip tricks, R1 rocket boost, R3 push, L1 shift dash, Cross jump, Square /
## Circle grab). There is no grind control: grinding is automatic at speed.
## [method rebind] swaps with any other action that already had that input, so no two actions
## share one.
##
## Menus also answer W A S D and the controller (d-pad and left stick, Cross to pick, Circle
## to go back): [method _add_menu_inputs] adds them to Godot's [code]ui_*[/code] actions.
## While a menu control has the focus, the left stick works as the d-pad
## ([method _menu_stick]): a push moves the focus one step, and holding it repeats.
##
## [member last_device] is whatever the player touched last (a key, the mouse, or a
## controller button / stick past half way; mouse motion alone never switches it);
## [signal device_changed] fires when it changes.
## [method prompt] names an action's input on a device, and [method fill] swaps the
## [code]{action}[/code] tokens in a text (dialogue) for the names on the device in use,
## e.g. "Press {jump} to jump" reads "Press Space to jump" or "Press Cross to jump".
## [code]{move}[/code] names the four ride directions together (W A S D, or the left stick).

## The keyboard or the controller became the device in use.
signal device_changed(device: Device)
## A binding changed (rebound, reset or loaded).
signal bindings_changed

enum Device { KEYBOARD, PAD }

const DEFAULT_PATH := "user://bindings.cfg"
const SECTION_KEYBOARD := "keyboard"
const SECTION_PAD := "controller"
## The rebindable actions, in the order the settings menu lists them, with their names there.
const ACTIONS: Dictionary[StringName, String] = {
	&"move_forward": "Ride forward",
	&"move_backward": "Ride backward",
	&"move_left": "Steer left",
	&"move_right": "Steer right",
	&"look_up": "Look up",
	&"look_down": "Look down",
	&"look_left": "Look left",
	&"look_right": "Look right",
	&"jump": "Jump",
	&"push": "Push",
	&"brake": "Brake",
	&"trick": "Trick (hold for board tricks)",
	&"board_trick": "Board trick (shortcut)",
	&"dpad_trick_up": "Trick up (tap flip, hold board)",
	&"dpad_trick_down": "Trick down (tap flip, hold board)",
	&"dpad_trick_left": "Trick left (tap flip, hold board)",
	&"dpad_trick_right": "Trick right (tap flip, hold board)",
	&"grab_left": "Grab (front hand)",
	&"grab_right": "Grab (back hand)",
	&"shift_phase": "Shift dash",
	&"grapple_left": "Grapple left",
	&"grapple_right": "Grapple right",
	&"rocket_boost": "Rocket boost",
	&"pause": "Pause",
	&"free_cam": "Free cam",
	&"free_cam_toggle_ui": "Free cam: hide UI",
	&"free_cam_download": "Free cam: save shot",
}
## Controller defaults: a joypad button index, or "axis:<index>:<+1 or -1>".
const PAD_DEFAULTS: Dictionary[StringName, String] = {
	&"move_forward": "axis:1:-1",
	&"move_backward": "axis:1:1",
	&"move_left": "axis:0:-1",
	&"move_right": "axis:0:1",
	&"look_up": "axis:3:-1",
	&"look_down": "axis:3:1",
	&"look_left": "axis:2:-1",
	&"look_right": "axis:2:1",
	&"jump": "button:0",
	&"push": "button:8",
	# Brake on a pad is the left stick held back; the d-pad makes tricks.
	&"brake": "",
	&"trick": "button:7",
	# Board tricks come from holding the trick button (L3); free to bind here.
	&"board_trick": "",
	# One-button tricks (user 2026-11-29: "Add dpad trick controls ... controller only keep
	# original tho"): a d-pad direction is the trick button plus that direction.
	&"dpad_trick_up": "button:11",
	&"dpad_trick_down": "button:12",
	&"dpad_trick_left": "button:13",
	&"dpad_trick_right": "button:14",
	&"grab_left": "button:2",
	&"grab_right": "button:1",
	&"shift_phase": "button:9",
	&"grapple_left": "axis:4:1",
	&"grapple_right": "axis:5:1",
	&"rocket_boost": "button:10",
	&"pause": "button:6",
	&"free_cam": "button:3",
}
## Layout version saved with the bindings. Version 2 swapped the controller's dash and trick
## (L1 dash, R3 trick) and the keyboard's dash and board trick (E dash, C board trick);
## version 3 swapped the controller's L3 and R3 (L3 trick, R3 push); version 4 dropped the
## grind control (grinding is automatic) and moved grab left to Square; version 5 moved the
## controller's brake off d-pad down (the d-pad makes tricks). A file saved on an
## older layout drops every entry still on that layout's default for an action whose default
## has changed since ([constant OLD_PAD_DEFAULTS], [constant OLD_KEY_DEFAULTS], by version),
## so the new default applies; entries the player rebound themselves stay. A saved grind
## entry is ignored (grind is not in [constant ACTIONS]).
const SECTION_META := "meta"
const KEY_LAYOUT := "layout"
const LAYOUT_VERSION := 5
const OLD_PAD_DEFAULTS: Dictionary[int, Dictionary] = {
	1: {&"trick": "button:9", &"shift_phase": "button:8", &"push": "button:7",
		&"grab_left": "button:14", &"brake": "button:12"},
	2: {&"trick": "button:8", &"shift_phase": "button:9", &"push": "button:7",
		&"grab_left": "button:14", &"brake": "button:12"},
	3: {&"grab_left": "button:14", &"brake": "button:12"},
	4: {&"brake": "button:12"},
}
const OLD_KEY_DEFAULTS: Dictionary[int, Dictionary] = {
	1: {&"shift_phase": "key:67", &"board_trick": "key:69"},
	2: {},
	3: {},
	4: {},
}
## Headless runs (tests) bind the controller inputs to this joypad id only, so a real
## controller left plugged in (device 0, its sticks never quite still) can't steer, look or
## grapple during a test; the tests send their controller events from it.
const HEADLESS_PAD := 9
## Menu actions and what they also answer: W A S D keys and the controller.
const MENU_KEYS: Dictionary[StringName, Key] = {
	&"ui_up": KEY_W, &"ui_down": KEY_S, &"ui_left": KEY_A, &"ui_right": KEY_D,
}
const MENU_PAD: Dictionary[StringName, Array] = {
	&"ui_up": ["button:11", "axis:1:-1"],
	&"ui_down": ["button:12", "axis:1:1"],
	&"ui_left": ["button:13", "axis:0:-1"],
	&"ui_right": ["button:14", "axis:0:1"],
	&"ui_accept": ["button:0"],
	&"ui_cancel": ["button:1"],
}
## A stick or trigger counts as touched (for [member last_device]) past this much.
const AXIS_TOUCH := 0.5
## Axis bindings fire past this much ([method InputMap.action_set_deadzone] stays per action).
const AXIS_VALUE := 1.0
## Left stick menu steps: first repeat after this long held, then one per interval (s).
const MENU_REPEAT_DELAY := 0.4
const MENU_REPEAT_INTERVAL := 0.12
const MENU_STICK_BUTTONS: Dictionary[Vector2i, JoyButton] = {
	Vector2i.UP: JOY_BUTTON_DPAD_UP, Vector2i.DOWN: JOY_BUTTON_DPAD_DOWN,
	Vector2i.LEFT: JOY_BUTTON_DPAD_LEFT, Vector2i.RIGHT: JOY_BUTTON_DPAD_RIGHT,
}
## PlayStation names of the joypad buttons ([enum JoyButton] order).
const PS_BUTTONS: PackedStringArray = [
	"Cross", "Circle", "Square", "Triangle", "Share", "PS", "Options", "L3", "R3", "L1",
	"R1", "D-pad up", "D-pad down", "D-pad left", "D-pad right", "Mic", "Paddle 1",
	"Paddle 2", "Paddle 3", "Paddle 4", "Touchpad",
]
const XBOX_BUTTONS: PackedStringArray = [
	"A", "B", "X", "Y", "View", "Xbox", "Menu", "LS", "RS", "LB", "RB", "D-pad up",
	"D-pad down", "D-pad left", "D-pad right", "Share", "Paddle 1", "Paddle 2", "Paddle 3",
	"Paddle 4", "Touchpad",
]
const PS_AXES: PackedStringArray = ["Left stick", "Left stick", "Right stick", "Right stick",
	"L2", "R2"]
const XBOX_AXES: PackedStringArray = ["Left stick", "Left stick", "Right stick",
	"Right stick", "LT", "RT"]
## Controller names that use Xbox labels; anything else gets PlayStation ones.
const XBOX_NAMES: PackedStringArray = ["xbox", "xinput", "microsoft", "x-box", "8bitdo"]
const MOUSE_NAMES: Dictionary[MouseButton, String] = {
	MOUSE_BUTTON_LEFT: "Left click",
	MOUSE_BUTTON_RIGHT: "Right click",
	MOUSE_BUTTON_MIDDLE: "Middle click",
	MOUSE_BUTTON_XBUTTON1: "Mouse back",
	MOUSE_BUTTON_XBUTTON2: "Mouse forward",
}
const MOVE_TOKEN := "move"
const UNBOUND := "(none)"

## Where bindings are saved. Set before the node enters the tree to use another file.
@export var bindings_path: String = DEFAULT_PATH

## The device the player used last.
var last_device: Device = Device.KEYBOARD
## The joypad id used last (for its button names).
var last_pad: int = 0

## Action -> keyboard default binding (a code from [method encode]).
var _keyboard_defaults: Dictionary[StringName, String] = {}
## Action -> current binding code, per device.
var _keyboard: Dictionary[StringName, String] = {}
var _pad: Dictionary[StringName, String] = {}
## The left stick's menu direction now, and seconds until it steps again.
var _menu_dir: Vector2i = Vector2i.ZERO
var _menu_repeat_left: float = 0.0


func _ready() -> void:
	set_meta("verify_unit", "InputBindings")
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: StringName in ACTIONS:
		_keyboard_defaults[action] = _first_keyboard_code(action)
	_add_menu_inputs()
	reset_to_defaults(false)
	# Headless runs (tests) always play on the defaults, whatever the player saved.
	if DisplayServer.get_name() != "headless":
		load_bindings()


func _input(event: InputEvent) -> void:
	var motion := event as InputEventJoypadMotion
	if motion != null and motion.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] \
			and get_viewport().gui_get_focus_owner() != null:
		# A menu has the focus: the stick steps it like the d-pad (see _menu_stick).
		get_viewport().set_input_as_handled()
		last_pad = motion.device
		_menu_stick(motion, 0.0)
	note_event(event)


## Makes [param device] the one in use (e.g. the paint screen's pad pointer handing back to
## the mouse when the real mouse moves; mouse motion alone never switches, see
## [method device_of]).
func use_device(device: Device) -> void:
	if device != last_device:
		last_device = device
		device_changed.emit(last_device)


## Notes the device [param event] comes from as the one in use. The [method _input] here
## does it for every event; a node that uses up an event before it gets here (the paint
## screen's pad pointer) calls it itself.
func note_event(event: InputEvent) -> void:
	var device := device_of(event)
	if device == -1:
		return
	if device == Device.PAD:
		last_pad = event.device
	if device != last_device:
		last_device = device as Device
		device_changed.emit(last_device)


func _process(delta: float) -> void:
	if _menu_dir != Vector2i.ZERO:
		_menu_stick(null, delta)


## Steps the focused menu one d-pad press in the left stick's direction when the stick is
## pushed past half way, again after [constant MENU_REPEAT_DELAY] held, then every
## [constant MENU_REPEAT_INTERVAL]. [param motion] is a fresh stick event (or null to just
## time the repeat).
func _menu_stick(motion: InputEventJoypadMotion, delta: float) -> void:
	var stick := Vector2(Input.get_joy_axis(last_pad, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(last_pad, JOY_AXIS_LEFT_Y))
	if motion != null:
		# The event may come before Input has stored it (scripts, tests).
		if motion.axis == JOY_AXIS_LEFT_X:
			stick.x = motion.axis_value
		else:
			stick.y = motion.axis_value
	var dir := Vector2i.ZERO
	if stick.length() >= AXIS_TOUCH:
		dir = Vector2i(signi(roundi(stick.x)), 0) if absf(stick.x) > absf(stick.y) \
				else Vector2i(0, signi(roundi(stick.y)))
	if get_viewport().gui_get_focus_owner() == null:
		dir = Vector2i.ZERO
	if dir != _menu_dir:
		_menu_dir = dir
		_menu_repeat_left = MENU_REPEAT_DELAY
		if dir != Vector2i.ZERO:
			_menu_step(dir)
		return
	if dir == Vector2i.ZERO:
		return
	_menu_repeat_left -= delta
	if _menu_repeat_left <= 0.0:
		_menu_repeat_left = MENU_REPEAT_INTERVAL
		_menu_step(dir)


func _menu_step(dir: Vector2i) -> void:
	for down: bool in [true, false]:
		var button := InputEventJoypadButton.new()
		button.button_index = MENU_STICK_BUTTONS[dir]
		button.pressed = down
		button.device = last_pad
		Input.parse_input_event(button)


## The device [param event] comes from, or -1 when it doesn't count as touching one (a stick
## barely moved, a tiny mouse jitter, a release).
static func device_of(event: InputEvent) -> int:
	if event is InputEventJoypadButton:
		return Device.PAD if (event as InputEventJoypadButton).pressed else -1
	if event is InputEventJoypadMotion:
		return Device.PAD if absf((event as InputEventJoypadMotion).axis_value) >= AXIS_TOUCH \
				else -1
	if event is InputEventKey:
		return Device.KEYBOARD if (event as InputEventKey).pressed else -1
	if event is InputEventMouseButton:
		# The clicks a pad pointer makes for Cross are the controller, not the mouse.
		if event.device == PadPointer.OWN_EVENT_DEVICE:
			return -1
		return Device.KEYBOARD if (event as InputEventMouseButton).pressed else -1
	# Mouse motion never switches: the pad's paint pointer moves the mouse too.
	return -1


## The binding code of [param action] on [param device] ("key:<physical>", "mouse:<button>",
## "button:<index>", "axis:<index>:<sign>"), or "" when unbound.
func binding(action: StringName, device: Device) -> String:
	return (_pad if device == Device.PAD else _keyboard).get(action, "")


## True when [param event] can be bound on [param device]: a key or mouse button for the
## keyboard, a joypad button or a stick / trigger pushed past half way for the controller.
static func accepts(event: InputEvent, device: Device) -> bool:
	var code := encode(event)
	if code.is_empty():
		return false
	var is_pad := code.begins_with("button:") or code.begins_with("axis:")
	return is_pad == (device == Device.PAD)


## The other rebindable action [param event] is bound to on its own device (keyboard and
## mouse, or the controller), or empty when nothing but [param except] uses it.
func action_using(event: InputEvent, except: StringName = &"") -> StringName:
	var code := encode(event)
	if code.is_empty():
		return &""
	var table := _pad if code.begins_with("button:") or code.begins_with("axis:") else _keyboard
	for other: StringName in ACTIONS:
		if other != except and table.get(other, "") == code:
			return other
	return &""


## Binds [param event] to [param action] on the device it belongs to. Another action that had
## the same input gets [param action]'s old one (a swap). Saves at once. Returns false for an
## unknown action or an event that can't be bound.
func rebind(action: StringName, event: InputEvent) -> bool:
	var code := encode(event)
	if not ACTIONS.has(action) or code.is_empty():
		return false
	var device := Device.PAD if code.begins_with("button:") or code.begins_with("axis:") \
			else Device.KEYBOARD
	var table := _pad if device == Device.PAD else _keyboard
	var old: String = table.get(action, "")
	for other: StringName in table:
		if other != action and table[other] == code:
			table[other] = old
			_apply(other)
	table[action] = code
	_apply(action)
	save_bindings()
	bindings_changed.emit()
	return true


## Puts the bindings of [param device] ([enum Device]; -1 = both) back to their defaults;
## [param save] writes the file too.
func reset_to_defaults(save: bool = true, device: int = -1) -> void:
	for action: StringName in ACTIONS:
		if device != Device.PAD:
			_keyboard[action] = _keyboard_defaults.get(action, "")
		if device != Device.KEYBOARD:
			_pad[action] = PAD_DEFAULTS.get(action, "")
		_apply(action)
	if save:
		save_bindings()
	bindings_changed.emit()


func save_bindings() -> void:
	var config := ConfigFile.new()
	for action: StringName in ACTIONS:
		config.set_value(SECTION_KEYBOARD, String(action), _keyboard.get(action, ""))
		config.set_value(SECTION_PAD, String(action), _pad.get(action, ""))
	config.set_value(SECTION_META, KEY_LAYOUT, LAYOUT_VERSION)
	var result := config.save(bindings_path)
	if result != OK:
		push_warning("Couldn't save bindings to %s: %s" % [bindings_path, error_string(result)])


## Reads [member bindings_path]; a missing file or a bad entry keeps the default.
func load_bindings() -> void:
	var config := ConfigFile.new()
	if config.load(bindings_path) != OK:
		return
	var layout := int(config.get_value(SECTION_META, KEY_LAYOUT, 1))
	var old_pad: Dictionary = OLD_PAD_DEFAULTS.get(layout, {})
	var old_keys: Dictionary = OLD_KEY_DEFAULTS.get(layout, {})
	for action: StringName in ACTIONS:
		# An action newer than the file (e.g. the d-pad tricks) keeps its default quietly.
		var key_code: Variant = config.get_value(SECTION_KEYBOARD, String(action)) \
				if config.has_section_key(SECTION_KEYBOARD, String(action)) else null
		if key_code != null and key_code == old_keys.get(action, null):
			key_code = null
		if key_code is String and _valid_code(key_code, Device.KEYBOARD):
			_keyboard[action] = key_code
		var pad_code: Variant = config.get_value(SECTION_PAD, String(action)) \
				if config.has_section_key(SECTION_PAD, String(action)) else null
		if pad_code != null and pad_code == old_pad.get(action, null):
			pad_code = null
		if pad_code is String and _valid_code(pad_code, Device.PAD):
			_pad[action] = pad_code
		_apply(action)
	bindings_changed.emit()


## The name of [param action]'s input on [param device] (the device in use by default), e.g.
## "Space", "Left click", "Cross", "L2".
func prompt(action: StringName, device: int = -1) -> String:
	var on: Device = last_device if device == -1 else device as Device
	if action == StringName(MOVE_TOKEN):
		return _move_prompt(on)
	return describe(binding(action, on))


## [param text] with every [code]{action}[/code] token (an action in [constant ACTIONS], or
## [code]{move}[/code]) replaced by [method prompt] on [param device] (the device in use by
## default). Unknown tokens stay as they are.
func fill(text: String, device: int = -1) -> String:
	if not text.contains("{"):
		return text
	var out := text
	for action: StringName in ACTIONS:
		var token := "{%s}" % action
		if out.contains(token):
			out = out.replace(token, prompt(action, device))
	var move_token := "{%s}" % MOVE_TOKEN
	if out.contains(move_token):
		out = out.replace(move_token, prompt(StringName(MOVE_TOKEN), device))
	return out


## True when [method DisplayServer.keyboard_get_keycode_from_physical] can be asked: only the
## Linux, macOS and Windows display servers know the keyboard layout. The web one prints
## "Not supported by this display server" for every call; headless has no layout.
static func layout_lookup_supported(os_name: String, display_name: String) -> bool:
	if display_name == "headless":
		return false
	return os_name in ["Linux", "FreeBSD", "NetBSD", "OpenBSD", "BSD", "macOS", "Windows"]


## The readable name of a binding code.
func describe(code: String) -> String:
	if code.is_empty():
		return UNBOUND
	var parts := code.split(":")
	match parts[0]:
		"key":
			var physical := int(parts[1]) as Key
			# The key's name in the player's layout; headless has no layout to ask.
			var shown := KEY_NONE
			if layout_lookup_supported(OS.get_name(), DisplayServer.get_name()):
				shown = DisplayServer.keyboard_get_keycode_from_physical(physical)
			var label := OS.get_keycode_string(shown if shown != KEY_NONE else physical)
			return label if not label.is_empty() else UNBOUND
		"mouse":
			return MOUSE_NAMES.get(int(parts[1]) as MouseButton, "Mouse %s" % parts[1])
		"button":
			var names := XBOX_BUTTONS if is_xbox() else PS_BUTTONS
			var index := int(parts[1])
			return names[index] if index >= 0 and index < names.size() else "Button %d" % index
		"axis":
			return _axis_name(int(parts[1]), int(parts[2]))
	return UNBOUND


## The binding code of [param event] ("" if it can't be a binding). Keys use their physical
## code, sticks the direction pushed.
static func encode(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		var physical := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return "key:%d" % physical if physical != KEY_NONE else ""
	if event is InputEventMouseButton:
		var button := (event as InputEventMouseButton).button_index
		if button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT,
				MOUSE_BUTTON_WHEEL_RIGHT]:
			return ""
		return "mouse:%d" % button
	if event is InputEventJoypadButton:
		return "button:%d" % (event as InputEventJoypadButton).button_index
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if absf(motion.axis_value) < AXIS_TOUCH:
			return ""
		return "axis:%d:%d" % [motion.axis, 1 if motion.axis_value > 0.0 else -1]
	return ""


## A fresh input event for a binding code (null for "").
static func decode(code: String) -> InputEvent:
	var parts := code.split(":")
	match parts[0]:
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = int(parts[1]) as Key
			return key
		"mouse":
			var mouse := InputEventMouseButton.new()
			mouse.button_index = int(parts[1]) as MouseButton
			return mouse
		"button":
			var button := InputEventJoypadButton.new()
			button.button_index = int(parts[1]) as JoyButton
			button.device = -1
			return button
		"axis":
			if parts.size() < 3:
				return null
			var motion := InputEventJoypadMotion.new()
			motion.axis = int(parts[1]) as JoyAxis
			motion.axis_value = AXIS_VALUE * signf(float(parts[2]))
			motion.device = -1
			return motion
	return null


## Rewrites [param action]'s events in the InputMap from the stored codes.
func _apply(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	for code: String in [_keyboard.get(action, ""), _pad.get(action, "")]:
		var event := decode(code)
		if event == null:
			continue
		if DisplayServer.get_name() == "headless" and (event is InputEventJoypadButton
				or event is InputEventJoypadMotion):
			event.device = HEADLESS_PAD
		InputMap.action_add_event(action, event)


## The project's first key or mouse button for [param action], as a binding code.
static func _first_keyboard_code(action: StringName) -> String:
	if not InputMap.has_action(action):
		return ""
	for event: InputEvent in InputMap.action_get_events(action):
		var code := encode(event)
		if code.begins_with("key:") or code.begins_with("mouse:"):
			return code
	return ""


## Adds W A S D and the controller to the menu actions (once).
static func _add_menu_inputs() -> void:
	for action: StringName in MENU_KEYS:
		var key := InputEventKey.new()
		key.physical_keycode = MENU_KEYS[action]
		_add_once(action, key)
	for action: StringName in MENU_PAD:
		for code: String in MENU_PAD[action]:
			_add_once(action, decode(code))


static func _add_once(action: StringName, event: InputEvent) -> void:
	if event == null or not InputMap.has_action(action):
		return
	var code := encode(event)
	for existing: InputEvent in InputMap.action_get_events(action):
		if encode(existing) == code:
			return
	InputMap.action_add_event(action, event)


static func _valid_code(code: String, device: Device) -> bool:
	if code.is_empty():
		return true
	var is_pad := code.begins_with("button:") or code.begins_with("axis:")
	return decode(code) != null and is_pad == (device == Device.PAD)


func _move_prompt(device: Device) -> String:
	if device == Device.PAD and binding(&"move_forward", device) \
			== PAD_DEFAULTS[&"move_forward"]:
		return "the left stick"
	var names: PackedStringArray = []
	for action: StringName in [&"move_forward", &"move_left", &"move_backward", &"move_right"]:
		names.append(describe(binding(action, device)))
	return "".join(names) if names == PackedStringArray(["W", "A", "S", "D"]) \
			else " ".join(names)


func _axis_name(axis: int, direction: int) -> String:
	var names := XBOX_AXES if is_xbox() else PS_AXES
	if axis < 0 or axis >= names.size():
		return "Axis %d %s" % [axis, "+" if direction > 0 else "-"]
	if axis >= JOY_AXIS_TRIGGER_LEFT:
		return names[axis]
	var way := ""
	if axis == JOY_AXIS_LEFT_X or axis == JOY_AXIS_RIGHT_X:
		way = "right" if direction > 0 else "left"
	else:
		way = "down" if direction > 0 else "up"
	return "%s %s" % [names[axis], way]


## True when the last pad used has Xbox labels (A B X Y, LB RB...) rather than PlayStation ones.
func is_xbox() -> bool:
	var pad_name := Input.get_joy_name(last_pad).to_lower()
	for marker: String in XBOX_NAMES:
		if pad_name.contains(marker):
			return true
	return false
