extends Logger

## Captures engine and script errors in-process (Godot 4.5+ `Logger`) so the runner can hand
## each fixture the errors it caused. Godot 4.4 has no Logger class, so this file would not
## parse there: it has no class_name, is only ever load()ed after a ClassDB check, and sits
## in a folder with a .gdignore so the 4.4 editor and --import never try to parse it.
##
## Godot may call _log_error from any thread, and printing from inside it would recurse, so
## the callback only appends under a mutex.

var _mutex := Mutex.new()
var _errors := PackedStringArray()
var _warnings := PackedStringArray()

func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	var where := "%s:%d" % [file, line]
	if not script_backtraces.is_empty() and script_backtraces[0].get_frame_count() > 0:
		where = "%s:%d" % [script_backtraces[0].get_frame_file(0), script_backtraces[0].get_frame_line(0)]
	var message := "%s (%s)" % [rationale if rationale != "" else code, where]
	_mutex.lock()
	if error_type == ERROR_TYPE_WARNING:
		_warnings.append(message)
	else:
		_errors.append(message)
	_mutex.unlock()

## Everything captured since the last drain, as {errors, warnings}, and clear the buffer.
func drain() -> Dictionary:
	_mutex.lock()
	var out := {"errors": _errors, "warnings": _warnings}
	_errors = PackedStringArray()
	_warnings = PackedStringArray()
	_mutex.unlock()
	return out
