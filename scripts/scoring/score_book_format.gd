class_name ScoreBookFormat
extends RefCounted
## How the score book writes its records.


## [param seconds] as "m:ss.cc" ("1:05.42"); "--" for none.
static func time(seconds: float) -> String:
	if is_inf(seconds) or is_nan(seconds) or seconds < 0.0:
		return "--"
	var centis := roundi(seconds * 100.0)
	return "%d:%02d.%02d" % [centis / 6000, (centis / 100) % 60, centis % 100]


## [param value] with thousands separated by commas ("12,345").
static func grouped(value: int) -> String:
	var digits := str(absi(value))
	var parts: PackedStringArray = []
	while digits.length() > 3:
		parts.insert(0, digits.substr(digits.length() - 3))
		digits = digits.substr(0, digits.length() - 3)
	parts.insert(0, digits)
	return ("-" if value < 0 else "") + ",".join(parts)
