class_name ZoneHud
extends Control
## Everything the [StyleZone] puts on screen (user 2026-11-28), made by the [Hud]:
## [br]- %Meter: the combo meter, a chrome capsule on the left of the screen that fills with
##   molten gold from the bottom as tricks are chained ([member StyleZone.meter]). It glows
##   as it nears the top and pulses while the zone is on.
## [br]- %Screen: the zone's chrome screen ([code]zone_screen.gdshader[/code]): the frame
##   whites out, then turns to liquid chrome for as long as the zone lasts.
## [br]- %ZoneBar: a long chrome bar under the rider cut into one segment per note, filling
##   a slice with every note hit ([member StyleZone.zone_fill]).
## [br]- The notes (buttons, never the stick): the coming note's button as a chrome ball
##   button beside the rider (%NoteButton, the same chrome as the orb) wearing the button's
##   mark: the PlayStation shape (cross, circle, square, triangle) on a pad, the key's letter
##   in chrome lettering (%NoteKey) on the keyboard. A bevelled chrome ring closes on it and
##   touches it on the beat, when the button glows gold; then PERFECT (gold chrome), GOOD
##   (silver chrome) or MISS (red chrome) flies off it.
## [br]- When the zone releases, the bar slims down into a chrome orb, swings out and round
##   and slams into the rider ([member StyleZone.release_progress] drives it, so the slam
##   lands exactly when the rider is thrown): a white flash, a shock ring and a camera kick.
## [br]Bind it with [method bind]; with [member active] off (no tricks or scoring here)
## nothing shows.

const BAR_SHADER := preload("res://scenes/ui/shaders/zone_bar.gdshader")
const SCREEN_SHADER := preload("res://scenes/ui/shaders/zone_screen.gdshader")
## Share of the release spent slimming the bar to an orb; the rest is the swing.
const SLIM_SHARE := 0.3
## Height above the skater's feet (m) the orb slams into.
const SLAM_HEIGHT := 1.3
const MIN_SECONDS := 0.001

## The letter on an Xbox pad's face button, by [enum JoyButton] (A B X Y).
const XBOX_LETTERS: PackedStringArray = ["A", "B", "X", "Y"]

@export_group("Meter")
## The meter's capsule size (px, without its glow pad) and its gap from the left edge.
@export var meter_size: Vector2 = Vector2(38.0, 320.0)
@export var meter_left_margin: float = 34.0
## How quickly (1/s) the drawn fill follows the meter.
@export var fill_rate: float = 10.0
@export_group("Zone bar")
## The zone bar's capsule size (px) and how far (px) under the rider's feet it sits.
@export var bar_size: Vector2 = Vector2(560.0, 28.0)
@export var bar_drop: float = 50.0
## The zone bar never goes lower than this far (px) above the screen's bottom (clear of the
## tutorial's prompt panel).
@export var bar_bottom_clearance: float = 170.0
## The orb's size (px) when the bar has slimmed down, and when it hits.
@export var orb_size: float = 44.0
@export var orb_hit_size: float = 76.0
## How far (px) the orb swings out sideways and up on its way round.
@export var swing_out: Vector2 = Vector2(320.0, -300.0)
@export_group("Notes")
## Where a note's button sits from the rider's chest on screen (px), and its size.
@export var note_offset: Vector2 = Vector2(240.0, -50.0)
@export var keycap_size: Vector2 = Vector2(70.0, 70.0)
## The closing ring's radius when the note appears, as a share of the button's width.
@export var ring_start_share: float = 1.9
## How long (s) PERFECT / GOOD / MISS stays up, and how far (px) it rises.
@export var verdict_seconds: float = 0.55
@export var verdict_rise: float = 60.0
@export var perfect_color: Color = Color(1.0, 0.86, 0.42, 1.0)
@export var good_color: Color = Color(0.86, 0.92, 1.0, 1.0)
@export var miss_color: Color = Color(1.0, 0.36, 0.3, 1.0)
## Radius (in screen heights) round the rider where the chrome lets the real picture through.
@export var rider_clear_radius: float = 0.22
@export_group("Hits")
## Seconds the screen's white flash takes to clear on opening and on the slam.
@export var flash_seconds: float = 0.4
## Seconds the chrome screen takes to fade out after the slam.
@export var fade_seconds: float = 0.45
## How long (s) the slam kicks the camera (shake through the rider's [RideFx] trauma).
@export var kick_seconds: float = 0.4
@export_group("Punch")
## How hard the zone's opening, a hit and the slam punch (0..): colour fringes
## ([member aberration_pixels] at 1), a zoom blur, a field-of-view kick
## ([member fov_punch] degrees at 1) and light rays from the rider.
@export var open_punch: float = 1.0
@export var hit_punch: float = 0.55
@export var perfect_punch: float = 0.8
@export var slam_punch: float = 1.6
## How fast (1/s) a punch dies away.
@export var punch_decay: float = 2.4
@export var aberration_pixels: float = 9.0
@export var fov_punch: float = 16.0
## How long (real seconds) the game holds nearly still on the opening and the slam (a
## hit-stop), and how slow it runs meanwhile. Never in headless runs.
@export var hitstop_seconds: float = 0.07
@export var slam_hitstop_seconds: float = 0.11
@export var hitstop_time_scale: float = 0.06
## Light rays bursting from the rider: how many, and their colour at full strength.
@export var ray_count: int = 20
@export var ray_color: Color = Color(1.0, 0.9, 0.62, 0.34)
## The shock ring's widest radius (px) and life (s).
@export var ring_radius: float = 260.0
@export var ring_seconds: float = 0.45

## Off where nothing scores or tricks are not given yet: nothing shows.
var active: bool = true
## The fill drawn now (eases toward the meter).
var shown_fill: float = 0.0
## The zone bar's fill drawn now.
var shown_zone_fill: float = 0.0
## The chrome screen's strength now (0..1).
var screen_amount: float = 0.0
## Slams seen so far.
var slams: int = 0
## Which marks the note buttons wear: -1 follows the device in use
## ([member InputBindings.last_device]); an [enum InputBindings.Device] forces one (shots).
var marks_device: int = -1
## With [member marks_device] forced to a pad: true shows Xbox letters (shots, tests).
var marks_xbox: bool = false
## True while a note's keycap is on screen.
var note_on_screen: bool = false
## The combo read-out the zone makes mega (the [Hud]'s); kicked on every move in the zone.
var combo_popup: ComboPopup = null

var _skater: Skater = null
var _keeper: ScoreKeeper = null
var _zone: StyleZone = null
var _flash: float = 0.0
var _kick_left: float = 0.0
var _ring_left: float = 0.0
var _ring_at: Vector2 = Vector2.ZERO
var _trail: PackedVector2Array = []
var _rng := RandomNumberGenerator.new()
var _gold_ramp: GradientTexture1D = null
## The punch now (see [member open_punch]); the light rays' strength and spin.
var punch: float = 0.0
var _rays: float = 0.0
var _ray_turn: float = 0.0
## The field-of-view kick in play: the camera it is on, its fov before, the kick now (0..).
var _fov_camera: Camera3D = null
var _fov_before: float = 0.0
var _fov_extra: float = 0.0
## Verdicts flying off judged notes: {"text", "colour", "at" (px), "age" (s)}.
var _verdicts: Array[Dictionary] = []
var _key_font: Font = FontLibrary.ui_font(900)
## The note being drawn now: its button's centre, size and action, and whether it is on the
## beat (for [method _draw_fx]); empty when no note is up.
var _note_draw: Dictionary = {}

@onready var _screen: ColorRect = _make_rect("Screen", SCREEN_SHADER)
@onready var _meter: ColorRect = _make_rect("Meter", BAR_SHADER)
@onready var _bar: ColorRect = _make_rect("ZoneBar", BAR_SHADER)
@onready var _note_button: ColorRect = _make_rect("NoteButton", BAR_SHADER)
@onready var _fx: Control = _make_fx()
@onready var _note_key: Label = _make_key_label()


func _ready() -> void:
	set_meta("verify_unit", "ZoneHud")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.visible = false
	(_screen.material as ShaderMaterial).set_shader_parameter(&"ramp", ChromeKit.ramp_texture())
	_meter.visible = false
	_bar.visible = false
	_note_button.visible = false
	(_bar.material as ShaderMaterial).set_shader_parameter(&"horizontal", true)
	(_meter.material as ShaderMaterial).set_shader_parameter(&"segments", 4.0)


## Shows [param keeper]'s [StyleZone] for [param skater] from now on (either may be null).
func bind(skater: Skater, keeper: ScoreKeeper) -> void:
	if _zone != null and _zone.slammed.is_connected(_on_slammed):
		_zone.slammed.disconnect(_on_slammed)
		_zone.zone_started.disconnect(_on_zone_started)
		_zone.note_judged.disconnect(_on_note_judged)
	if _keeper != null and _keeper.trick_scored.is_connected(_on_trick_scored):
		_keeper.trick_scored.disconnect(_on_trick_scored)
	_skater = skater
	_keeper = keeper
	_zone = keeper.style_zone if keeper != null else null
	if _zone != null:
		_zone.slammed.connect(_on_slammed)
		_zone.zone_started.connect(_on_zone_started)
		_zone.note_judged.connect(_on_note_judged)
	if _keeper != null:
		_keeper.trick_scored.connect(_on_trick_scored)


## True while the zone is on screen (from opening to the slam).
func zone_showing() -> bool:
	return active and _zone != null and _zone.is_active()


func _process(delta: float) -> void:
	var shown := active and _zone != null and _skater != null and _skater.tricks_enabled
	_meter.visible = shown
	if not shown:
		_screen.visible = false
		_bar.visible = false
		_note_button.visible = false
		_note_key.visible = false
		_fx.queue_redraw()
		return
	_flash = maxf(_flash - delta / maxf(flash_seconds, MIN_SECONDS), 0.0)
	_ring_left = maxf(_ring_left - delta, 0.0)
	_show_meter(delta)
	_show_screen(delta)
	punch = maxf(punch - punch_decay * delta * maxf(punch, 0.35), 0.0)
	_rays = maxf(_rays - 1.6 * delta, 0.0)
	_ray_turn += delta * 0.7
	_show_bar(delta)
	_show_note()
	_kick_fov(delta)
	_age_verdicts(delta)
	_kick_camera(delta)
	_fx.queue_redraw()


func _show_meter(delta: float) -> void:
	var target := 1.0 if _zone.in_zone() else _zone.meter
	shown_fill = lerpf(shown_fill, target, 1.0 - exp(-fill_rate * delta))
	var pad := 18.0
	var full := meter_size + Vector2(pad, pad) * 2.0
	_meter.size = full
	var screen := get_viewport_rect().size
	_meter.position = Vector2(meter_left_margin - pad, (screen.y - full.y) * 0.5 + 20.0)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
	var near := smoothstep(0.65, 1.0, shown_fill)
	var glow := near * (0.55 + 0.45 * pulse)
	if _zone.is_active():
		glow = 0.8 + 0.2 * pulse
	_uniform(_meter, &"size", full)
	_uniform(_meter, &"pad", pad)
	_uniform(_meter, &"fill", shown_fill)
	_uniform(_meter, &"glow", glow)
	_uniform(_meter, &"flash", _flash * 0.8)


func _show_screen(delta: float) -> void:
	var target := 1.0 if _zone.is_active() else 0.0
	var rate := 1.0 / maxf(fade_seconds if target < screen_amount else 0.12, MIN_SECONDS)
	screen_amount = move_toward(screen_amount, target, rate * delta)
	_screen.visible = screen_amount > 0.0 or _flash > 0.0 or punch > 0.01
	_uniform(_screen, &"aberration", aberration_pixels * punch)
	_uniform(_screen, &"zoom_blur", clampf(punch * 0.6, 0.0, 1.0))
	_uniform(_screen, &"amount", screen_amount * 0.92)
	var screen := get_viewport_rect().size
	var rider := _on_screen(_skater.global_position + Vector3.UP * SLAM_HEIGHT)
	_uniform(_screen, &"clear_at", rider / screen.max(Vector2.ONE))
	_uniform(_screen, &"clear_radius", rider_clear_radius)
	_uniform(_screen, &"flash", _flash * 0.85)
	_uniform(_screen, &"warp", _flash)


func _show_bar(delta: float) -> void:
	if not _zone.is_active():
		_bar.visible = false
		_trail.clear()
		return
	_bar.visible = true
	var feet := _on_screen(_skater.global_position)
	var torso := _on_screen(_skater.global_position + Vector3.UP * SLAM_HEIGHT)
	var screen := get_viewport_rect().size
	var home := Vector2(clampf(feet.x, bar_size.x * 0.5 + 24.0, screen.x - bar_size.x * 0.5 - 24.0),
		minf(feet.y + bar_drop, screen.y - bar_bottom_clearance))
	shown_zone_fill = lerpf(shown_zone_fill, _zone.zone_fill, 1.0 - exp(-fill_rate * delta))
	var p := _zone.release_progress()
	var slim := clampf(p / SLIM_SHARE, 0.0, 1.0)
	var swing := clampf((p - SLIM_SHARE) / (1.0 - SLIM_SHARE), 0.0, 1.0)
	var capsule := bar_size.lerp(Vector2(orb_size, orb_size), _ease_in_out(slim))
	var centre := home
	if swing > 0.0:
		var t := pow(swing, 2.2)
		var side := 1.0 if home.x < screen.x * 0.5 else -1.0
		var control := home + Vector2(swing_out.x * side, swing_out.y)
		centre = home.lerp(control, t).lerp(control.lerp(torso, t), t)
		capsule = Vector2.ONE * lerpf(orb_size, orb_hit_size, t)
		_trail.append(centre)
		if _trail.size() > 10:
			_trail.remove_at(0)
	var pad := 16.0 + 10.0 * slim
	var full := capsule + Vector2(pad, pad) * 2.0
	_bar.size = full
	_bar.position = centre - full * 0.5
	_uniform(_bar, &"size", full)
	_uniform(_bar, &"pad", pad)
	_uniform(_bar, &"rim", lerpf(5.0, 3.0, slim))
	_uniform(_bar, &"fill", maxf(shown_zone_fill, slim))
	_uniform(_bar, &"orb", _ease_in_out(slim))
	_uniform(_bar, &"glow", 0.6 + 0.4 * slim)
	_uniform(_bar, &"flash", 0.0)
	_uniform(_bar, &"segments", float(maxi(_zone.note_count, 1)) * (1.0 - slim))


func _kick_camera(delta: float) -> void:
	if _kick_left <= 0.0:
		return
	_kick_left = maxf(_kick_left - delta, 0.0)
	var fx := _skater.get_node_or_null(^"RideFx") as RideFx
	if fx != null:
		fx.trauma = maxf(fx.trauma, clampf(_kick_left / maxf(kick_seconds, MIN_SECONDS), 0.0, 1.0))


## The field-of-view kick: widens with [member _fov_extra] and comes back to exactly where it
## was ([RideFx] stands back while anything else moves the view).
func _kick_fov(delta: float) -> void:
	var camera := _skater.camera
	if camera == null:
		return
	if _fov_extra <= 0.0:
		if _fov_camera != null and is_instance_valid(_fov_camera):
			_fov_camera.fov = _fov_before
		_fov_camera = null
		return
	if _fov_camera != camera:
		_fov_camera = camera
		_fov_before = camera.fov
	_fov_extra = maxf(_fov_extra - 1.4 * delta * maxf(_fov_extra, 0.3), 0.0)
	camera.fov = clampf(_fov_before + fov_punch * _fov_extra, 1.0, 170.0)


## A punch of [param strength]: fringes, zoom blur, rays, a field-of-view kick and, with
## [param hitstop] seconds, a moment held nearly still.
func _punch(strength: float, hitstop: float = 0.0) -> void:
	punch = maxf(punch, strength)
	_rays = maxf(_rays, minf(strength, 1.2))
	_fov_extra = maxf(_fov_extra, strength)
	if hitstop > 0.0 and DisplayServer.get_name() != "headless" and is_inside_tree():
		Engine.time_scale = hitstop_time_scale
		get_tree().create_timer(hitstop, true, false, true).timeout.connect(func() -> void:
			Engine.time_scale = 1.0)


func _draw_fx() -> void:
	if not active or _zone == null:
		return
	_draw_rays()
	_draw_note()
	for i: int in _trail.size():
		var a := float(i + 1) / float(_trail.size() + 1)
		_fx.draw_circle(_trail[i], orb_size * 0.5 * a, Color(1.0, 0.85, 0.5, 0.18 * a))
	if _ring_left > 0.0:
		var t := 1.0 - _ring_left / maxf(ring_seconds, MIN_SECONDS)
		var radius := lerpf(orb_hit_size * 0.5, ring_radius, 1.0 - pow(1.0 - t, 3.0))
		var colour := Color(1.0, 0.92, 0.7, 1.0 - t)
		_fx.draw_arc(_ring_at, radius, 0.0, TAU, 64, colour, lerpf(14.0, 2.0, t), true)
		_fx.draw_arc(_ring_at, radius * 0.7, 0.0, TAU, 48, Color(colour, (1.0 - t) * 0.5),
			lerpf(6.0, 1.0, t), true)


## Puts the coming note's chrome button, its letter and its ring's numbers in place.
func _show_note() -> void:
	_note_draw = {}
	note_on_screen = false
	var note := _zone.next_note() if _zone.in_zone() else {}
	var lead := float(note["time"]) - _zone.clock() if not note.is_empty() else INF
	if note.is_empty() or lead > _zone.beat_seconds:
		_note_button.visible = false
		_note_key.visible = false
		return
	var centre := _note_centre()
	var t := clampf(1.0 - lead / maxf(_zone.beat_seconds, MIN_SECONDS), 0.0, 1.0)
	var appear := smoothstep(0.0, 0.25, t)
	var diameter := keycap_size.x * lerpf(0.6, 1.0, appear)
	var on_beat := absf(lead) <= _zone.perfect_window
	var pad := 14.0
	var full := Vector2.ONE * (diameter + pad * 2.0)
	_note_button.visible = true
	_note_button.size = full
	_note_button.position = centre - full * 0.5
	_note_button.modulate.a = appear
	_uniform(_note_button, &"size", full)
	_uniform(_note_button, &"pad", pad)
	_uniform(_note_button, &"orb", 1.0)
	_uniform(_note_button, &"segments", 1.0)
	_uniform(_note_button, &"fill", 1.0 if on_beat else 0.15)
	_uniform(_note_button, &"glow", 1.0 if on_beat else 0.25)
	var action := StringName(note["action"])
	var device := InputBindings.last_device if marks_device < 0 else marks_device
	var on_pad := device == InputBindings.Device.PAD
	# An Xbox pad gets its button's letter (A B X Y), never the PlayStation marks.
	var xbox := on_pad and (marks_xbox if marks_device >= 0 else InputBindings.is_xbox())
	var pad_marks := on_pad and not xbox
	_note_key.visible = not pad_marks
	if not pad_marks:
		_note_key.text = XBOX_LETTERS[StyleZone.NOTE_INPUTS[action][1]] if xbox \
				else OS.get_keycode_string(StyleZone.NOTE_INPUTS[action][0])
		_note_key.add_theme_font_size_override("font_size", int(diameter * 0.5))
		_note_key.size = Vector2.ZERO
		_note_key.position = centre - _note_key.get_combined_minimum_size() * 0.5
		_note_key.modulate.a = appear
	_note_draw = {"centre": centre, "diameter": diameter, "t": t, "appear": appear,
		"on_beat": on_beat, "action": action, "marks": pad_marks}
	note_on_screen = appear > 0.5


## Light rays bursting out from the rider, turning slowly, while a punch lasts.
func _draw_rays() -> void:
	if _rays <= 0.01 or _skater == null:
		return
	var centre := _on_screen(_skater.global_position + Vector3.UP * SLAM_HEIGHT)
	var reach := get_viewport_rect().size.length()
	for i: int in ray_count:
		var angle := _ray_turn + TAU * float(i) / float(maxi(ray_count, 1))
		var width := 0.05 + 0.03 * sin(float(i) * 2.7)
		var tip_a := centre + Vector2.from_angle(angle - width) * reach
		var tip_b := centre + Vector2.from_angle(angle + width) * reach
		var colour := Color(ray_color, ray_color.a * _rays * (0.6 + 0.4 * sin(float(i) * 1.9)))
		_fx.draw_colored_polygon(PackedVector2Array([centre, tip_a, tip_b]), colour)


## The coming note's ring (and on a pad, its button's mark), drawn over its chrome button.
func _draw_note() -> void:
	if _note_draw.is_empty():
		return
	var centre: Vector2 = _note_draw["centre"]
	var diameter := float(_note_draw["diameter"])
	var t := float(_note_draw["t"])
	var appear := float(_note_draw["appear"])
	if bool(_note_draw["marks"]):
		_draw_mark(StringName(_note_draw["action"]), centre, diameter * 0.26, appear)
	# A bevelled chrome ring: bright face, dark inner edge; gold on the beat.
	var rest := diameter * 0.5 + 6.0
	var radius := lerpf(keycap_size.x * ring_start_share, rest, t)
	var width := lerpf(4.0, 8.0, t)
	var face := perfect_color if bool(_note_draw["on_beat"]) else Color("#e9eef4")
	_fx.draw_arc(centre, radius + width * 0.5, 0.0, TAU, 64,
		Color(ChromeKit.OUTLINE_COLOR, appear * 0.9), 2.0, true)
	_fx.draw_arc(centre, radius, 0.0, TAU, 64, Color(face, appear), width, true)
	_fx.draw_arc(centre, radius - width * 0.35, 0.0, TAU, 64, Color("#555f6e", appear * 0.9),
		1.5, true)
	_fx.draw_arc(centre, radius + width * 0.2, PI * 1.1, PI * 1.6, 16,
		Color(1.0, 1.0, 1.0, appear), 2.0, true)


## The PlayStation mark of a note button, inked onto the chrome ball with a light emboss.
func _draw_mark(action: StringName, centre: Vector2, size: float, alpha: float) -> void:
	for pass_index: int in 2:
		var offset := Vector2(0.0, 1.5) if pass_index == 0 else Vector2.ZERO
		var colour := Color(ChromeKit.EMBOSS, alpha) if pass_index == 0 \
				else Color(ChromeKit.INK, alpha)
		var c := centre + offset
		var line := maxf(size * 0.28, 3.0)
		match action:
			&"zone_cross":
				_fx.draw_line(c + Vector2(-size, -size), c + Vector2(size, size), colour, line, true)
				_fx.draw_line(c + Vector2(-size, size), c + Vector2(size, -size), colour, line, true)
			&"zone_circle":
				_fx.draw_arc(c, size, 0.0, TAU, 40, colour, line, true)
			&"zone_square":
				_fx.draw_rect(Rect2(c - Vector2.ONE * size * 0.9, Vector2.ONE * size * 1.8),
					colour, false, line)
			_:
				var top := c + Vector2(0.0, -size * 1.05)
				var left := c + Vector2(-size * 1.05, size * 0.75)
				var right := c + Vector2(size * 1.05, size * 0.75)
				_fx.draw_polyline(PackedVector2Array([top, right, left, top]), colour, line, true)


## Where notes sit on screen: beside the rider's chest, kept on screen.
func _note_centre() -> Vector2:
	var chest := _on_screen(_skater.global_position + Vector3.UP * SLAM_HEIGHT)
	var screen := get_viewport_rect().size
	var at := chest + note_offset
	return at.clamp(keycap_size, screen - keycap_size)


func _age_verdicts(delta: float) -> void:
	for verdict: Dictionary in _verdicts:
		verdict["age"] = float(verdict["age"]) + delta
		var label: Label = verdict["label"]
		var t := clampf(float(verdict["age"]) / maxf(verdict_seconds, MIN_SECONDS), 0.0, 1.0)
		var at: Vector2 = verdict["at"]
		label.position = at - label.size * 0.5 \
				+ Vector2(0.0, -verdict_rise * (1.0 - pow(1.0 - t, 2.0)))
		label.scale = Vector2.ONE * lerpf(1.25, 1.0, smoothstep(0.0, 0.25, t))
		label.modulate.a = 1.0 - smoothstep(0.6, 1.0, t)
		if t >= 1.0:
			label.queue_free()
	_verdicts = _verdicts.filter(func(v: Dictionary) -> bool:
		return float(v["age"]) < verdict_seconds)


func _on_note_judged(_index: int, result: int) -> void:
	if _skater == null:
		return
	if result > 0:
		# A hit punches: a quick white pop and a short camera kick.
		_flash = maxf(_flash, 0.35 if result == StyleZone.Result.PERFECT else 0.2)
		_kick_left = maxf(_kick_left, kick_seconds * 0.45)
		_punch(perfect_punch if result == StyleZone.Result.PERFECT else hit_punch)
	var text := "MISS"
	var colour := miss_color
	var gold := false
	if result == StyleZone.Result.PERFECT:
		text = "PERFECT"
		colour = Color.WHITE
		gold = true
	elif result == StyleZone.Result.GOOD:
		text = "GOOD"
		colour = Color.WHITE
	var label := Label.new()
	label.name = "Verdict"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.add_theme_font_override("font", _key_font)
	label.add_theme_font_size_override("font_size", 34)
	label.add_theme_color_override("font_color", colour)
	ChromeKit.chrome_label(label, gold, 3)
	add_child(label)
	label.size = label.get_combined_minimum_size()
	label.pivot_offset = label.size * 0.5
	_verdicts.append({"label": label,
		"at": _note_centre() - Vector2(0.0, keycap_size.y * 0.85), "age": 0.0})


func _make_key_label() -> Label:
	var label := Label.new()
	label.name = "NoteKey"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.visible = false
	label.add_theme_font_override("font", _key_font)
	ChromeKit.chrome_label(label, false, 2)
	add_child(label)
	return label


## Where [param point] is on this screen, through the active camera (or the skater's).
func _on_screen(point: Vector3) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	if camera == null and _skater != null:
		camera = _skater.camera
	if camera == null or camera.is_position_behind(point):
		return get_viewport_rect().size * Vector2(0.5, 0.6)
	return camera.unproject_position(point)


func _on_zone_started() -> void:
	_flash = 1.0
	_punch(open_punch, hitstop_seconds)
	shown_zone_fill = 0.0


func _on_slammed(_launch_speed: float) -> void:
	slams += 1
	_flash = 1.0
	_kick_left = kick_seconds
	_ring_left = ring_seconds
	_punch(slam_punch, slam_hitstop_seconds)
	if _skater != null:
		_ring_at = _on_screen(_skater.global_position + Vector3.UP * SLAM_HEIGHT)
	_trail.clear()


func _on_trick_scored(_name: String) -> void:
	if zone_showing() and combo_popup != null:
		combo_popup.kick()


func _make_rect(rect_name: String, shader: Shader) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = rect_name
	rect.unique_name_in_owner = false
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = shader
	if shader == BAR_SHADER:
		material.set_shader_parameter(&"ramp", ChromeKit.ramp_texture())
		material.set_shader_parameter(&"gold", _gold())
	rect.material = material
	add_child(rect)
	return rect


func _make_fx() -> Control:
	var fx := Control.new()
	fx.name = "Fx"
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fx)
	fx.draw.connect(_draw_fx)
	return fx


func _gold() -> GradientTexture1D:
	if _gold_ramp == null:
		_gold_ramp = ChromeKit.ramp_texture(true)
	return _gold_ramp


static func _uniform(rect: ColorRect, uniform: StringName, value: Variant) -> void:
	(rect.material as ShaderMaterial).set_shader_parameter(uniform, value)


static func _ease_in_out(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)
