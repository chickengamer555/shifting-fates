class_name LaunchLane
extends Area3D
## A run that lines the board up for a launch and carries the jump home (level 4's drop and
## ramp into the exit), so holding only the rocket boost from roughly the right direction
## flies the rider into [member target_path].
## [br][b]On the run.[/b] While a [Skater] rolls on the floor inside the area, its heading is
## bent toward the target (flat, pure pursuit) at up to [member turn_rate_degrees] deg/s.
## [br][b]In the air.[/b] A rider who takes off from the lane's floor is guided for that
## flight: its velocity is eased, at up to [member air_accel] m/s², toward the throw that
## lands on the target's centre: the flat part turned straight at it (its speed kept), the
## vertical part the one that gets there under the rider's own gravity in the time the flat
## speed takes. A weaker or stronger run still goes in; the target's own pull
## ([PortalPull]) does the rest near the opening.
## [br]It lets go when the rider steers hard ([constant STEER_AWAY] on the steer axis; in the
## air that ends the flight's guidance), rolls slower than [constant MIN_SPEED] or faces
## more than [member max_angle_degrees] away from the target (turned around on purpose).

## A steer input this strong is the player's own line: the lane lets go.
const STEER_AWAY := 0.5
## Slowest rolling speed (m/s) the lane steers.
const MIN_SPEED := 1.0
## Slowest speed toward the target (m/s) a flight is guided at.
const MIN_CLOSING_SPEED := 5.0
## Closer than this (m, flat) to the target the guidance stops (the portal takes over).
const NEAR_DISTANCE := 3.0

## The node the lane aims at (the exit portal: its opening's centre).
@export var target_path: NodePath
## Fastest the heading is turned toward the target (deg/s).
@export var turn_rate_degrees: float = 45.0
## Riders facing further than this from the target (deg) are left alone.
@export var max_angle_degrees: float = 60.0
## Most the flight's velocity is changed per second (m/s²).
@export var air_accel: float = 30.0

## Degrees the lane turned riders by on the ground, summed (read-out).
var turned_degrees: float = 0.0
## Velocity change (m/s) the lane gave flights, summed (read-out).
var guided_speed: float = 0.0

var _riders: Array[Skater] = []
## Riders in a guided flight (took off from the lane's floor, not landed since).
var _flying: Array[Skater] = []
## Riders that were rolling on the lane's floor on the last physics frame.
var _on_lane: Array[Skater] = []


func _ready() -> void:
	monitoring = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _physics_process(delta: float) -> void:
	var target := get_node_or_null(target_path) as Node3D
	if target == null:
		return
	var point := _aim_point(target)
	for skater: Skater in _flying.duplicate():
		if not is_instance_valid(skater) or skater.is_on_floor() or not skater.is_airborne() \
				or _steering_hard(skater):
			_flying.erase(skater)
		else:
			_guide(skater, point, delta)
	var rolling: Array[Skater] = []
	for skater: Skater in _on_lane:
		if is_instance_valid(skater) and skater.is_airborne() and not _flying.has(skater):
			_flying.append(skater)
	for skater: Skater in _riders:
		if not is_instance_valid(skater):
			continue
		# Not yet airborne counts as still on the lane: the frame the board leaves the lip it
		# is off the floor before the skater calls it airborne.
		if not skater.is_airborne():
			rolling.append(skater)
		_steer(skater, point, delta)
	_on_lane = rolling


## [param target]'s centre (a portal's opening centre).
func _aim_point(target: Node3D) -> Vector3:
	if target is Portal:
		return PortalPlacement.opening(target.global_transform).origin
	return target.global_position


func _steer(skater: Skater, aim: Vector3, delta: float) -> void:
	if skater.is_airborne() or not skater.is_on_floor() or skater.speed < MIN_SPEED:
		return
	if _steering_hard(skater):
		return
	var to := aim - skater.global_position
	to.y = 0.0
	if to.length_squared() < 0.01:
		return
	var angle := skater.heading.signed_angle_to(to, Vector3.UP)
	if absf(angle) > deg_to_rad(max_angle_degrees):
		return
	var limit := deg_to_rad(turn_rate_degrees) * delta
	var step := clampf(angle, -limit, limit)
	if is_zero_approx(step):
		return
	skater.set_heading(skater.heading.rotated(Vector3.UP, step))
	turned_degrees += absf(rad_to_deg(step))


## Eases a flight's velocity toward the throw that lands on [param aim].
func _guide(skater: Skater, aim: Vector3, delta: float) -> void:
	var to := aim - skater.global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var distance := flat.length()
	if distance < NEAR_DISTANCE:
		return
	var toward := flat / distance
	var velocity := skater.velocity
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var closing := horizontal.dot(toward)
	if closing < MIN_CLOSING_SPEED:
		return
	var time := distance / closing
	var fall := -skater.body_gravity().y
	var wanted := toward * horizontal.length()
	wanted.y = (to.y + 0.5 * fall * time * time) / time
	var change := (wanted - velocity).limit_length(air_accel * delta)
	skater.velocity = velocity + change
	guided_speed += change.length()


func _steering_hard(skater: Skater) -> bool:
	return skater.input_enabled \
			and absf(Input.get_axis(&"move_left", &"move_right")) >= STEER_AWAY


func _on_body_entered(body: Node3D) -> void:
	var skater := body as Skater
	if skater != null and not _riders.has(skater):
		_riders.append(skater)


func _on_body_exited(body: Node3D) -> void:
	var skater := body as Skater
	if skater != null:
		_riders.erase(skater)
