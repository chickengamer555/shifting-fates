extends Node2D

## Synthetic unit for the kernel's own runner-integration self-test. When `go` is set it
## advances `distance` one unit per physics frame and emits `moved` exactly once. It plays
## the role a real game scene plays for the matrix: the runner test needs a script that
## actually does something across real physics frames so the mount -> act -> step -> observe
## pipeline is exercised, not mocked.

signal moved

@export var go: bool = false
var distance: float = 0.0
var _announced: bool = false

func _physics_process(_delta: float) -> void:
	if not go:
		return
	distance += 1.0
	if not _announced:
		_announced = true
		moved.emit()
