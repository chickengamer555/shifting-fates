extends Node
## The score book (autoload [code]ScoreBook[/code]; user 2026-11-29: "Add i wish to see score
## book which shows you the time you got on courses and your highest score each level and your
## best combo"): the player's records, kept in [member save_path] and shown by the main menu's
## [ScoreBookScreen].
##
## For each level (its [member LevelController.level_number], 0 the intro) it keeps the
## highest score the level's [ScoreKeeper] reached, the best combo it banked, and each
## course's ([TimeTrial]) best finished time. Nothing in the game calls this: it watches the
## tree ([signal SceneTree.node_added]) and hooks every ScoreKeeper and TimeTrial that enters
## it, so the scoring code stays as it is. A keeper that banks no points
## ([member ScoreKeeper.banks_points] off, the tutorial's grapple course) records nothing.
##
## Headless runs (tests) don't record unless [member recording] is switched on, and keep their
## own file ([constant HEADLESS_SAVE_PATH]), so a test never writes the player's book.

## A record was beaten and saved.
signal changed

const DEFAULT_SAVE_PATH := "user://score_book.cfg"
const HEADLESS_SAVE_PATH := "user://verify_score_book.cfg"
const KEY_SCORE := "best_score"
const KEY_COMBO := "best_combo"
const KEY_COURSES := "courses"

## Where the book is kept.
var save_path: String = DEFAULT_SAVE_PATH
## Whether ScoreKeepers and TimeTrials entering the tree are recorded.
var recording: bool = true

## level -> {best_score: int, best_combo: int, courses: {course name: {time, practice}}}.
var _levels: Dictionary[int, Dictionary] = {}


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		save_path = HEADLESS_SAVE_PATH
		recording = false
	load_book()
	get_tree().node_added.connect(_on_node_added)


## Reads the book from [member save_path] (an empty book when there is none).
func load_book() -> void:
	_levels.clear()
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return
	for section: String in config.get_sections():
		if not section.is_valid_int():
			continue
		var courses: Variant = config.get_value(section, KEY_COURSES, {})
		_levels[section.to_int()] = {
			KEY_SCORE: int(config.get_value(section, KEY_SCORE, 0)),
			KEY_COMBO: int(config.get_value(section, KEY_COMBO, 0)),
			KEY_COURSES: (courses as Dictionary) if courses is Dictionary else {},
		}


## Empties the book (and its file).
func clear() -> void:
	_levels.clear()
	_save()
	changed.emit()


## Highest score reached on [param level] (0: none yet).
func best_score(level: int) -> int:
	return int(_level(level).get(KEY_SCORE, 0))


## Points of the best combo banked on [param level] (0: none yet).
func best_combo(level: int) -> int:
	return int(_level(level).get(KEY_COMBO, 0))


## The courses ridden to the end on [param level], in name order:
## [code]{"name": String, "time": float, "practice": bool}[/code].
func courses(level: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var all := _level(level).get(KEY_COURSES, {}) as Dictionary
	var names := all.keys()
	names.sort()
	for course: String in names:
		var entry := all[course] as Dictionary
		out.append({"name": course, "time": float(entry.get("time", INF)),
				"practice": bool(entry.get("practice", false))})
	return out


## True when [param level] has any record.
func has_records(level: int) -> bool:
	return best_score(level) > 0 or best_combo(level) > 0 or not courses(level).is_empty()


## Keeps [param score] as [param level]'s highest when it beats it.
func record_score(level: int, score: int) -> void:
	var entry := _entry(level)
	if score > int(entry[KEY_SCORE]):
		entry[KEY_SCORE] = score
		_saved()


## Keeps a banked combo of [param points] as [param level]'s best when it beats it.
func record_combo(level: int, points: int) -> void:
	var entry := _entry(level)
	if points > int(entry[KEY_COMBO]):
		entry[KEY_COMBO] = points
		_saved()


## Keeps [param time] (s) as course [param course]'s best on [param level] when it beats it.
func record_time(level: int, course: String, time: float, practice: bool = false) -> void:
	var all := _entry(level)[KEY_COURSES] as Dictionary
	var previous := all.get(course, {}) as Dictionary
	if time < float(previous.get("time", INF)):
		all[course] = {"time": time, "practice": practice}
		_saved()


## A course node's name as shown ("RingCourse" -> "Ring Course").
static func course_title(node_name: String) -> String:
	return node_name.capitalize()


func _level(level: int) -> Dictionary:
	return _levels.get(level, {}) as Dictionary


func _entry(level: int) -> Dictionary:
	if not _levels.has(level):
		_levels[level] = {KEY_SCORE: 0, KEY_COMBO: 0, KEY_COURSES: {}}
	return _levels[level]


func _saved() -> void:
	_save()
	changed.emit()


func _save() -> void:
	var config := ConfigFile.new()
	for level: int in _levels:
		var entry := _levels[level]
		var section := str(level)
		config.set_value(section, KEY_SCORE, entry[KEY_SCORE])
		config.set_value(section, KEY_COMBO, entry[KEY_COMBO])
		config.set_value(section, KEY_COURSES, entry[KEY_COURSES])
	var error := config.save(save_path)
	if error != OK:
		push_warning("ScoreBook: could not save to %s (%s)" % [save_path, error])


## The level number of the [LevelController] [param node] sits under, or -1.
static func level_of(node: Node) -> int:
	var at := node.get_parent()
	while at != null:
		if at is LevelController:
			return (at as LevelController).level_number
		at = at.get_parent()
	return -1


func _on_node_added(node: Node) -> void:
	if not recording:
		return
	var keeper := node as ScoreKeeper
	if keeper != null:
		keeper.score_changed.connect(_on_keeper_score_changed.bind(keeper))
		keeper.combo_banked.connect(_on_keeper_combo_banked.bind(keeper))
		return
	var trial := node as TimeTrial
	if trial != null and not Engine.is_editor_hint():
		trial.trial_finished.connect(_on_trial_finished.bind(trial))


func _keeper_level(keeper: ScoreKeeper) -> int:
	if not keeper.banks_points:
		return -1
	var level := level_of(keeper)
	return level if level >= 0 else keeper.hook_level


func _on_keeper_score_changed(score: int, keeper: ScoreKeeper) -> void:
	var level := _keeper_level(keeper)
	if level >= 0:
		record_score(level, score)


func _on_keeper_combo_banked(points: int, _clean: bool, keeper: ScoreKeeper) -> void:
	var level := _keeper_level(keeper)
	if level >= 0 and points > 0:
		record_combo(level, points)


func _on_trial_finished(time: float, _previous: float, _new_best: bool,
		trial: TimeTrial) -> void:
	var level := level_of(trial)
	if level >= 0:
		record_time(level, course_title(trial.name), time, trial.practice)
