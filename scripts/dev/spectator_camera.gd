class_name SpectatorCamera
extends Camera3D
## Free-fly camera: WASD flies where it looks, E/Q go up/down, Shift is faster.
## Mouse motion is scaled by the player's [code]Settings.mouse_sensitivity[/code] multiplier;
## [method look] itself takes the raw motion. The arrow keys turn it at a rate
## ([method turn]).

const SETTINGS_SCRIPT := preload("res://autoload/settings.gd")

const PITCH_LIMIT := 1.55

@export var fly_speed: float = 8.0
@export var fast_multiplier: float = 4.0
@export var mouse_sensitivity: float = 0.002
## Fastest [method turn] yaws and pitches (rad/s) at full stick, at sensitivity 1.
@export var max_yaw_rate: float = 3.5
@export var max_pitch_rate: float = 2.2
## Arrow key look: share of the full [method turn] rate.
@export var arrow_look_scale: float = 0.75

var active: bool = false
## Player multiplier on [member mouse_sensitivity] for mouse motion, from Settings.
var sensitivity_scale: float = 1.0

var _settings: SETTINGS_SCRIPT = null


func _ready() -> void:
	set_meta("verify_unit", "SpectatorCamera")
	bind_settings(Settings)


func _unhandled_input(event: InputEvent) -> void:
	if not active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		look(motion.relative * sensitivity_scale)


func _process(delta: float) -> void:
	if not active:
		return
	var arrows := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	turn(arrows * arrow_look_scale, delta)
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var vertical := Input.get_axis("fly_down", "fly_up")
	var direction := global_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	direction += Vector3.UP * vertical
	if direction.length() > 1.0:
		direction = direction.normalized()
	var move_speed := fly_speed
	if Input.is_action_pressed("fly_fast"):
		move_speed *= fast_multiplier
	global_position += direction * move_speed * delta


## Follows [param source]'s mouse sensitivity from now on (the Settings autoload by default).
func bind_settings(source: SETTINGS_SCRIPT) -> void:
	if _settings != null and _settings.changed.is_connected(_on_settings_changed):
		_settings.changed.disconnect(_on_settings_changed)
	_settings = source
	if _settings != null:
		_settings.changed.connect(_on_settings_changed)
		_on_settings_changed()


## Makes this the active view (or not).
func set_active(value: bool) -> void:
	active = value
	current = value


## Turns like a joystick: [param stick] (-1..1, +x right, +y down) times the max rates and
## the player's sensitivity, for [param delta] seconds.
func turn(stick: Vector2, delta: float) -> void:
	if stick.is_zero_approx():
		return
	var rate := Vector2(max_yaw_rate, max_pitch_rate) * sensitivity_scale * delta
	look(stick * rate / maxf(mouse_sensitivity, 0.000001))


## Yaw around world up, pitch clamped so it can't flip over.
func look(relative: Vector2) -> void:
	rotation.y -= relative.x * mouse_sensitivity
	rotation.x = clampf(rotation.x - relative.y * mouse_sensitivity, -PITCH_LIMIT, PITCH_LIMIT)


func _on_settings_changed() -> void:
	sensitivity_scale = _settings.mouse_sensitivity
