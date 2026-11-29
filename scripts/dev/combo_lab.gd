extends Node
## Combo Lab: a dev scene to play with combos and the style zone by hand (user 2026-11-28:
## "make a test scene where I can test and see how combo works").
##
## Open [code]scenes/dev/combo_lab.tscn[/code] and press Play Scene (F6), or pick "Combo lab" in
## the [TestHub]. Level 1 loads with its tutorial dialogue and course off, every ability
## unlocked and tricks open, on a GameState of its own (the real save is never touched).
## A panel in the bottom right shows what the combo is doing live: multiplier and rank, pending
## points, the moves in the combo, the chain window after a landing, the combo meter, and in
## the zone the notes hit / missed, the bar and the throw the slam will give.
## [br]Keys (only here):
## [br]- 1: fill the combo meter to 90% (one more good trick opens the zone).
## [br]- 2: open the zone now.
## [br]- 3: fast meter on / off (fills in a few tricks instead of the real, rare rate).
## [br]- 4: empty the meter.
## [br]- 5: hide / show this panel.

const GAME_STATE := preload("res://autoload/game_state.gd")
const LEVEL_PATH := "res://scenes/levels/level_1.tscn"
const SAVE_PATH := "user://combo_lab_save.cfg"
## The meter's fill rate with the fast meter on (combo points to fill it).
const FAST_FILL_POINTS := 3000.0
const PANEL_WIDTH := 330.0
const RESULT_NAMES := {-1: "MISS", 1: "GOOD", 2: "PERFECT"}

var level: LevelController = null
var skater: Skater = null
var keeper: ScoreKeeper = null
var zone: StyleZone = null

var _progress: GAME_STATE = null
var _panel: PanelContainer = null
var _text: Label = null
var _real_fill_points: float = 0.0
var _fast: bool = false
var _last_launch: float = 0.0
var _last_banked: int = 0
var _best_banked: int = 0
## True while the panel is the compact zone read-out in the top right.
var _compact: bool = false


func _ready() -> void:
	_progress = GAME_STATE.new()
	_progress.name = "ComboLabProgress"
	_progress.save_path = SAVE_PATH
	_progress.appearance_path = ""
	_progress.unlock_all = true
	add_child(_progress)
	level = (load(LEVEL_PATH) as PackedScene).instantiate() as LevelController
	level.game_state = _progress
	# No tutorial talk or course: straight to riding with everything open.
	level.dialogue_id = &""
	level.trick_gate = LevelController.TrickGate.OPEN
	add_child(level)
	skater = _find(level, func(n: Node) -> bool: return n is Skater) as Skater
	keeper = _find(level, func(n: Node) -> bool: return n is ScoreKeeper) as ScoreKeeper
	if keeper != null:
		zone = keeper.style_zone
		keeper.combo_banked.connect(_on_combo_banked)
	if zone != null:
		_real_fill_points = zone.fill_points
		zone.slammed.connect(func(speed: float) -> void: _last_launch = speed)
	if skater != null:
		skater.set_tricks_enabled(true)
	_build_panel()
	# Shots only: --open-zone-after=<seconds> opens the zone by itself.
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--open-zone-after=") and zone != null:
			get_tree().create_timer(float(arg.get_slice("=", 1))).timeout.connect(
				zone.open_zone)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or zone == null:
		return
	match key.physical_keycode:
		KEY_1:
			if not zone.is_active():
				zone.meter = 0.9
		KEY_2:
			zone.open_zone()
		KEY_3:
			_fast = not _fast
			zone.fill_points = FAST_FILL_POINTS if _fast else _real_fill_points
		KEY_4:
			if not zone.is_active():
				zone.meter = 0.0
		KEY_5:
			_panel.visible = not _panel.visible
		_:
			return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _text == null or not _panel.visible or keeper == null:
		return
	var compact := zone != null and zone.is_active()
	if compact != _compact:
		_compact = compact
		_place_panel()
	if compact:
		_text.text = "\n".join(_zone_lines())
		# Hugs its few lines (it opened at the full read-out's height).
		_panel.reset_size()
		return
	var lines: PackedStringArray = []
	lines.append("COMBO LAB")
	lines.append("")
	lines.append("Score  %d    last bank %d    best %d" % [keeper.score, _last_banked,
		_best_banked])
	var open := keeper.combo.is_airborne() or keeper.grinding \
			or keeper.manual_id != TrickCatalog.NO_TRICK
	lines.append("Combo  %s" % ("OPEN" if open else "-"))
	lines.append("  x%.1f  %s" % [keeper.multiplier, keeper.rank_name])
	lines.append("  pending %d  (banks as %d)" % [keeper.combo.pending_points,
		roundi(keeper.combo.pending_points * keeper.multiplier)])
	if keeper.is_chaining():
		lines.append("  chain window %.2f s  (landing #%d in a row)" % [
			keeper.chain_time_left(), keeper.chained_landings()])
	var names := keeper.trick_names
	var shown := names.slice(maxi(names.size() - 6, 0))
	lines.append("  moves: %s" % (", ".join(shown) if not shown.is_empty() else "-"))
	lines.append("")
	if zone != null:
		lines.append("Meter  %d%%%s" % [roundi(zone.meter * 100.0),
			"   (fast meter)" if _fast else ""])
		lines.append("  fills with %d combo points" % roundi(zone.fill_points))
		lines.append("Zone  closed%s" % ("   last slam %.0f m/s" % _last_launch
			if _last_launch > 0.0 else ""))
	lines.append("")
	lines.append("Air %.1f m up   speed %.1f m/s" % [skater.global_position.y, skater.speed]
		if skater != null else "")
	lines.append("")
	lines.append("1 meter 90%   2 zone now   3 fast meter")
	lines.append("4 empty meter   5 hide panel   Esc pause")
	_text.text = "\n".join(lines)


## The compact read-out while the zone is on.
func _zone_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	if zone.state == StyleZone.State.RELEASE:
		lines.append("ZONE  slam coming: %.0f m/s" % zone.launch_speed())
	else:
		lines.append("ZONE  notes %d / %d   hits %d" % [_judged(), zone.note_count, zone.hits()])
		lines.append("bar %d%%   throw %.0f m/s" % [roundi(zone.zone_fill * 100.0),
			zone.launch_speed()])
		lines.append(_note_line())
	lines.append("x%.1f   pending %d" % [keeper.multiplier, keeper.combo.pending_points])
	return lines


func _judged() -> int:
	var count := 0
	for note: Dictionary in zone.notes:
		if int(note["result"]) != StyleZone.Result.PENDING:
			count += 1
	return count


## The last few notes' verdicts, newest last.
func _note_line() -> String:
	var parts: PackedStringArray = []
	for note: Dictionary in zone.notes:
		var result := int(note["result"])
		if result != StyleZone.Result.PENDING:
			parts.append(RESULT_NAMES.get(result, "?"))
	return " ".join(parts.slice(maxi(parts.size() - 5, 0)))


func _on_combo_banked(points: int, _clean: bool) -> void:
	_last_banked = points
	_best_banked = maxi(_best_banked, points)


func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ComboLabUi"
	layer.layer = 20
	add_child(layer)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.08, 0.72)
	style.border_color = Color(0.85, 0.9, 0.97, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", style)
	layer.add_child(_panel)
	_text = Label.new()
	_text.name = "Readout"
	_text.add_theme_font_override("font", FontLibrary.ui_font(600))
	_text.add_theme_font_size_override("font_size", 13)
	_text.add_theme_color_override("font_color", Color(0.93, 0.95, 1.0))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = PANEL_WIDTH - 24.0
	_panel.add_child(_text)
	_place_panel()


## Bottom right normally, clear of the meter (left) and the read-out (above the head); in
## the zone a compact read-out in the top right, clear of the notes beside the rider.
func _place_panel() -> void:
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	var top := 0.0 if _compact else 1.0
	_panel.anchor_top = top
	_panel.anchor_bottom = top
	_panel.grow_vertical = Control.GROW_DIRECTION_END if _compact \
			else Control.GROW_DIRECTION_BEGIN
	var width := 230.0 if _compact else PANEL_WIDTH
	_panel.offset_left = -width - 12.0
	_panel.offset_right = -12.0
	_panel.offset_top = 84.0 if _compact else -12.0
	_panel.offset_bottom = 84.0 if _compact else -12.0
	_text.custom_minimum_size.x = width - 24.0
	_panel.reset_size()


static func _find(root: Node, test: Callable) -> Node:
	if test.call(root):
		return root
	for child in root.get_children():
		var found := _find(child, test)
		if found != null:
			return found
	return null
