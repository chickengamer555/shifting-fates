extends "res://scripts/dev/play_bot.gd"
## Dev-only real-play checks for "keep tricking" (user 2026-11-28: "i just keep forgeting to
## press the trick button"): hold-to-keep-tricking in [Skater] and the HUD's [TrickNudge].
## Real InputEventKey only, on the real level 1 flat run, spring jumps (Space held
## [member jump_hold] s).
##
## Scenarios ([member scenario]):
## [br]- [code]hold_q_let_dir_go[/code]: Q + A (a kickflip) at [member trick_at] s, A let go
##   0.15 s later, Q held to the landing: the held key should keep tricking.
## [br]- [code]hold_q_across_jumps[/code]: the same in the first air, Q kept held over the
##   landing and through the next jump (no new press): the second air should trick too.
## [br]- [code]no_trick_air[/code]: a spring jump and nothing else.
## [br]- [code]trick_air[/code]: a spring jump with a kickflip (Q + A tapped) at
##   [member trick_at] s.
## [br][member nudge_setting] / [member nudge_value] set one [TrickNudge] property first (the
## spec's lie-catchers).
##
## Read-outs: [member most_tricks_in_an_air], [member tricks_second_air],
## [member prompts_shown], [member no_trick_flashes], [member prompt_seen] (the nudge was on
## screen with the trick key's name in it), [member flash_seen] ("NO TRICK" was on screen).

var nudge_setting: String = ""
var nudge_value: Variant = 0.0

var most_tricks_in_an_air: int = 0
var tricks_second_air: int = 0
var prompt_seen: bool = false
var flash_seen: bool = false
var prompts_shown: int:
	get:
		return _nudge.prompts_shown if _nudge != null else -1
var no_trick_flashes: int:
	get:
		return _nudge.no_trick_flashes if _nudge != null else -1

var _nudge: TrickNudge = null
var _airs: Array[int] = []
var _air_index: int = 0


func _ready() -> void:
	if not has_meta("verify_unit"):
		set_meta("verify_unit", "TrickNudge")
	super._ready()
	if skater != null:
		skater.took_off.connect(func() -> void: _airs.append(0))
		skater.trick_performed.connect(_on_air_trick)
	var controller := level as LevelController
	if controller != null and controller.hud != null:
		_nudge = controller.hud.get("trick_nudge") as TrickNudge


func _process(delta: float) -> void:
	super._process(delta)
	if _nudge == null or not _nudge.visible or _nudge.modulate.a < 0.5:
		return
	var text := ""
	for label: Node in _nudge.find_children("*", "Label", true, false):
		if (label as Label).visible:
			text += (label as Label).text + " "
	if "TRICK!" in text and InputBindings.prompt(&"trick") in text:
		prompt_seen = true
	if "NO TRICK" in text:
		flash_seen = true


func _on_air_trick(_id: StringName) -> void:
	if _airs.is_empty():
		return
	_airs[_airs.size() - 1] += 1
	most_tricks_in_an_air = maxi(most_tricks_in_an_air, _airs[_airs.size() - 1])
	if _airs.size() == 2:
		tricks_second_air = _airs[1]


func _scenario_air() -> void:
	if not scenario in ["hold_q_let_dir_go", "hold_q_across_jumps", "no_trick_air",
			"trick_air"]:
		await super._scenario_air()
		return
	if _air_index == 0 and _nudge != null and nudge_setting != "":
		# The fixture's props are in by now (they are set after the bot enters the tree).
		_nudge.set(nudge_setting, nudge_value)
	var landings_before := _count("landed")
	_air_index += 1
	await _tap(KEY_JUMP, jump_hold)
	match scenario:
		"hold_q_let_dir_go":
			await _wait(trick_at)
			_key(KEY_TRICK, true)
			_key(KEY_A, true)
			await _wait(0.15)
			_key(KEY_A, false)
		"hold_q_across_jumps":
			# Later airs: Q still held from the first one, only Space pressed.
			if _air_index == 1:
				await _wait(trick_at)
				_key(KEY_TRICK, true)
				_key(KEY_A, true)
				await _wait(0.15)
				_key(KEY_A, false)
		"trick_air":
			await _wait(trick_at)
			_key(KEY_TRICK, true)
			_key(KEY_A, true)
			await _wait(0.12)
			_key(KEY_A, false)
			_key(KEY_TRICK, false)
	await _until(func() -> bool: return _count("landed") > landings_before, 6.0)
	if scenario == "hold_q_let_dir_go" or (scenario == "hold_q_across_jumps"
			and _air_index >= jumps):
		_key(KEY_TRICK, false)
	_log("NUDGE air=%d tricks=%s prompts=%d flashes=%d" % [_air_index, _airs, prompts_shown,
		no_trick_flashes])
