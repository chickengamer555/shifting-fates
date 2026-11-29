extends Node
## Play-test frame log: writes every slow frame (and a line of average frame rate every 5 s)
## to user://perf_log.txt as the game runs, with what was on screen, so lag spikes the
## player feels can be matched to their cause afterwards (or watched live). Never headless.
## Each line: seconds since start, then the event.

const PATH := "user://perf_log.txt"
## A frame at least this long (ms) is written down.
const SLOW_MS := 33.0
const SUMMARY_SECONDS := 5.0

var _file: FileAccess = null
var _last_usec: int = 0
var _start_usec: int = 0
var _window_frames: int = 0
var _window_ms: float = 0.0
var _window_worst: float = 0.0
var _window_start: float = 0.0
var _last_pipelines: int = 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -2147483648
	_file = FileAccess.open(PATH, FileAccess.WRITE)
	_start_usec = Time.get_ticks_usec()
	_last_usec = _start_usec
	_write("start: %s, %s, %s" % [OS.get_name(), RenderingServer.get_video_adapter_name(),
		RenderingServer.get_current_rendering_driver_name()])


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_usec) / 1000.0
	_last_usec = now
	var seconds := (now - _start_usec) / 1000000.0
	var pipelines := _pipelines()
	var compiled := pipelines - _last_pipelines
	_last_pipelines = pipelines
	if ms >= SLOW_MS and seconds > 1.0:
		_write("SLOW %.0f ms  (%s)%s" % [ms, _where(),
			"  +%d pipelines compiled" % compiled if compiled > 0 else ""])
	_window_frames += 1
	_window_ms += ms
	_window_worst = maxf(_window_worst, ms)
	if seconds - _window_start >= SUMMARY_SECONDS:
		var fps := 1000.0 * _window_frames / maxf(_window_ms, 0.001)
		_write("avg %.0f fps, worst %.0f ms  (%s)" % [fps, _window_worst, _where()])
		_window_frames = 0
		_window_ms = 0.0
		_window_worst = 0.0
		_window_start = seconds


func _write(text: String) -> void:
	if _file == null:
		return
	_file.store_line("%7.1f  %s" % [(Time.get_ticks_usec() - _start_usec) / 1000000.0, text])
	_file.flush()


## What is on screen: the game flow's screen and level, and the rider's speed.
func _where() -> String:
	var flow := get_tree().root.find_child("Game", false, false)
	if flow == null:
		for child: Node in get_tree().root.get_children():
			if child is GameFlow:
				flow = child
	if flow == null or not flow is GameFlow:
		return "no game flow"
	var game := flow as GameFlow
	var parts := PackedStringArray([String(game.current_screen_id)])
	var level := game.current_screen as LevelController
	if level != null:
		parts.append("level %d" % level.level_number)
		if level.skater != null:
			parts.append("%.0f m/s" % level.skater.speed)
	return ", ".join(parts)


func _pipelines() -> int:
	var total := 0
	for info: int in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW]:
		total += RenderingServer.get_rendering_info(info)
	return total
