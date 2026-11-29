class_name PadPointer
extends Node
## Lets a controller work a mouse screen (the paint screen): the left stick moves the mouse
## pointer and Cross clicks (held, it drags), so painting, the colour wheel and the panel's
## buttons all work as with a mouse.
##
## Runs only while [member active] and the controller is the device in use
## ([member InputBindings.last_device]). The stick and Cross events it uses are marked handled,
## so menu focus never moves underneath it; every other controller event goes on to the
## owner. Mouse events it makes go straight into the viewport ([method Viewport.push_input])
## at [member position] (viewport pixels), and the real pointer is warped there too.
## [br]While the controller is in use the pointer is drawn as its own mark ([PadPointerMark]:
## a white arrow with a dark outline, readable on any paint) on a canvas layer above the
## owner's panels, so it shows over the paint and over the tool panel alike.
## [br]With [member steer] [constant Steer.DPAD] (free cam) the d-pad moves it instead and the
## left stick is left alone for the owner: a tap nudges it [constant DPAD_NUDGE_PX], holding
## a direction speeds up from [member dpad_speed] to [member dpad_fast_speed].

## Canvas layer of the drawn pointer: above every panel of the screen it works.
const MARK_LAYER := 120
## Device id on the mouse events this pointer makes, so they are told from the real mouse.
const OWN_EVENT_DEVICE := -7
## Recent spots the real pointer was warped to. A window reports each warp back as a real
## mouse motion, frames later: those echoes are dropped, or a paint stroke would be dragged
## back to where the pointer was (the lag of painting with a controller).
const WARP_ECHO_COUNT := 16
## How near (viewport pixels) a real mouse motion must be to a warp spot to count as its echo.
const WARP_ECHO_SLACK := 2.5
## A real mouse motion further than this from every warp spot is the player taking the mouse.
const MOUSE_TAKEOVER_PX := 3.0
## D-pad steering: how far one press moves the pointer at once (px).
const DPAD_NUDGE_PX := 6.0
const DPAD_DIRECTIONS: Dictionary[JoyButton, Vector2] = {
	JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT,
}

## What moves the pointer.
enum Steer { STICK, DPAD }

## Turned on by the owner while its screen is open.
@export var active: bool = false
## Pointer speed at full stick (px/s).
@export var speed: float = 720.0
## Stick travel ignored around the centre.
@export_range(0.0, 1.0) var deadzone: float = 0.2
## The left stick (paint screen) or the d-pad (free cam, where the stick flies the camera).
@export var steer: Steer = Steer.STICK
## Canvas layer of the drawn pointer; it must be above the panels it works (set before ready).
@export var mark_layer: int = MARK_LAYER
## D-pad steering: speed when a direction is first held, and after
## [member dpad_ramp_seconds] held (px/s).
@export var dpad_speed: float = 260.0
@export var dpad_fast_speed: float = 900.0
@export var dpad_ramp_seconds: float = 0.6

## Where the pointer is, in viewport pixels.
var position: Vector2 = Vector2.ZERO
## True while Cross holds the left mouse button down.
var holding: bool = false

var _placed: bool = false
var _mark: PadPointerMark = null
var _warped: Array[Vector2] = []
var _dpad_held: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Moves (and sends its motion) before its owner's frame, so the owner's brush is drawn
	# on the pointer in the same frame.
	process_priority = -1
	var layer := CanvasLayer.new()
	layer.name = "PointerLayer"
	layer.layer = mark_layer
	add_child(layer)
	_mark = PadPointerMark.new()
	_mark.name = "Mark"
	_mark.visible = false
	layer.add_child(_mark)


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouse:
		_check_real_mouse(event as InputEventMouse)
		return
	# The first controller event counts too (it reaches this node before the autoload that
	# notes the device). Only controller events: the clicks this pointer makes itself must not
	# hand the screen to the mouse.
	if not (_in_use() or InputBindings.device_of(event) == InputBindings.Device.PAD):
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		InputBindings.note_event(event)
	var motion := event as InputEventJoypadMotion
	if steer == Steer.STICK and motion != null \
			and motion.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		get_viewport().set_input_as_handled()
		return
	var button := event as InputEventJoypadButton
	if steer == Steer.DPAD and button != null and DPAD_DIRECTIONS.has(button.button_index):
		get_viewport().set_input_as_handled()
		if button.pressed:
			move_by(DPAD_DIRECTIONS[button.button_index] * DPAD_NUDGE_PX)
		return
	if button != null and button.button_index == JOY_BUTTON_A:
		get_viewport().set_input_as_handled()
		# Not inside this event's dispatch: the click goes in once it is over.
		press.call_deferred(button.pressed)


func _process(delta: float) -> void:
	_show_mark()
	if not active or not _in_use():
		if holding:
			press(false)
		return
	var device := InputBindings.last_pad
	if steer == Steer.DPAD:
		move_by(_dpad_step(device, delta))
		return
	var stick := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
	move_by(_shaped(stick) * speed * delta)


## Puts the pointer at [param at] (viewport pixels) without sending a motion.
func place_at(at: Vector2) -> void:
	_placed = true
	position = at
	_show_mark()


## This frame's d-pad move: held directions, speeding up the longer they are held.
func _dpad_step(device: int, delta: float) -> Vector2:
	var direction := Vector2.ZERO
	for button: JoyButton in DPAD_DIRECTIONS:
		if Input.is_joy_button_pressed(device, button):
			direction += DPAD_DIRECTIONS[button]
	if direction.is_zero_approx():
		_dpad_held = 0.0
		return Vector2.ZERO
	_dpad_held += delta
	var ramp := clampf(_dpad_held / maxf(dpad_ramp_seconds, 0.001), 0.0, 1.0)
	return direction.normalized() * lerpf(dpad_speed, dpad_fast_speed, ramp * ramp) * delta


## Moves the pointer by [param offset] pixels (kept on screen) and sends the mouse motion.
func move_by(offset: Vector2) -> void:
	_place()
	if offset.is_zero_approx():
		return
	var bounds := get_viewport().get_visible_rect().size
	var to := (position + offset).clamp(Vector2.ZERO, bounds - Vector2.ONE)
	var event := InputEventMouseMotion.new()
	event.position = to
	event.global_position = to
	event.relative = to - position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if holding else 0
	position = to
	_show_mark()
	_warped.append(to)
	if _warped.size() > WARP_ECHO_COUNT:
		_warped.pop_front()
	event.device = OWN_EVENT_DEVICE
	get_viewport().warp_mouse(to)
	get_viewport().push_input(event, true)


## Presses ([param down]) or lets go of the left mouse button at the pointer.
func press(down: bool) -> void:
	_place()
	if down == holding:
		return
	holding = down
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = position
	event.global_position = position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.device = OWN_EVENT_DEVICE
	get_viewport().push_input(event, true)


## While the controller is in use: drops a real mouse motion that only echoes a warp, and
## hands the screen to the mouse when the player really moves it.
func _check_real_mouse(event: InputEventMouse) -> void:
	if event.device == OWN_EVENT_DEVICE or not _in_use():
		return
	var motion := event as InputEventMouseMotion
	if motion == null:
		return
	for spot in _warped:
		if spot.distance_to(motion.position) <= WARP_ECHO_SLACK:
			get_viewport().set_input_as_handled()
			return
	if motion.relative.length() < MOUSE_TAKEOVER_PX:
		get_viewport().set_input_as_handled()
		return
	if holding:
		press(false)
	InputBindings.use_device(InputBindings.Device.KEYBOARD)


## True while this pointer is on and the controller is the device in use.
func in_use() -> bool:
	return _in_use()


func _show_mark() -> void:
	if _mark == null:
		return
	var shown := _in_use()
	if shown:
		_place()
	_mark.visible = shown
	if shown and _mark.at != position:
		_mark.at = position
		_mark.queue_redraw()


func _in_use() -> bool:
	return active and InputBindings.last_device == InputBindings.Device.PAD


## The first use starts from wherever the mouse is.
func _place() -> void:
	if _placed:
		return
	_placed = true
	position = get_viewport().get_mouse_position()


## Past the deadzone, squared for fine control near the centre.
func _shaped(stick: Vector2) -> Vector2:
	var length := stick.length()
	if length <= deadzone:
		return Vector2.ZERO
	var amount := (length - deadzone) / (1.0 - deadzone)
	return stick / length * amount * amount
