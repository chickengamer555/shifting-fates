extends Node
## Developer preview of the [GrindMeter] over level 1's art: the meter sits under the
## screen centre and its balance sweeps from one end to the other and back, through the safe
## zone into the danger zones, so its look can be rendered without input.

const METER_SCENE_SIZE := Vector2(420.0, 120.0)
const ART := preload("res://Assets/Levels/level 1.tscn")

## Seconds for one full sweep left -> right -> left.
@export var sweep_seconds: float = 3.0

var _meter: GrindMeter = null
var _time: float = 0.0


func _ready() -> void:
	add_child(ART.instantiate())
	var layer := CanvasLayer.new()
	add_child(layer)
	_meter = GrindMeter.new()
	_meter.size = METER_SCENE_SIZE
	layer.add_child(_meter)
	var screen := get_viewport().get_visible_rect().size
	_meter.position = Vector2(screen.x * 0.5, screen.y * 0.62) - METER_SCENE_SIZE * 0.5


func _process(delta: float) -> void:
	_time += delta
	_meter.balance = sin(_time * TAU / maxf(sweep_seconds, 0.1))
