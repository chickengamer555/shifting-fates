extends Control

## Hold Space to make every frame slow (a 35 ms busy wait). After about 1.5 s the watchdog drops
## quality one level, and again every 1.5 s while you hold it, down to level 3. It never goes back.

var changes: int = 0
var last_level: int = -1

@onready var watchdog: QualityWatchdog = $Watchdog
@onready var _label: Label = $Info
@onready var _pattern: ColorRect = $Pattern


func _ready() -> void:
	set_meta("verify_unit", "QualityWatchdog")
	watchdog.quality_changed.connect(_on_quality_changed)


func _process(_delta: float) -> void:
	if Input.is_key_pressed(KEY_SPACE):
		OS.delay_msec(35)
	_label.text = "Quality level %d (res_div %s). Hold Space to make frames slow. %d fps" % [
		QualityWatchdog.level, watchdog.value(&"res_div"), Engine.get_frames_per_second()]


func _on_quality_changed(level: int) -> void:
	changes += 1
	last_level = level
	# A stand-in for real settings: the pattern gets coarser each level.
	_pattern.modulate = Color.WHITE.darkened(0.2 * level)
