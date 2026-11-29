class_name WishButton
extends Button
## A menu choice on a bevelled chrome plaque, set in the gods' Cinzel (the Chrome Halo look,
## see [ChromeKit]). The plaques come from the theme's [code]Button[/code] styles: silver at
## rest, gold when lit, dark gunmetal when disabled. A lit wish also gets a small lens-flare
## sparkle on its left end, the god's light catching the chrome.
## [br]Only one wish is ever lit: the one under the mouse, or, while the mouse is over none,
## the one with keyboard focus. (The theme draws no focus overlay; this script lights the
## focused wish itself, so a focused wish never stays gold while the mouse lights another.)
## [br]Moving through a menu with the d-pad, the left stick or the keys (arrows, W A S D)
## takes the light from the mouse: the focused wish lights even with the cursor resting on
## another, until the mouse moves again.

## Cinzel weight and letter spacing (px) of the wish text.
const WEIGHT := 900
const LETTER_SPACING := 1
## Durations are clamped to at least this, so a zero setting never divides by zero.
const MIN_SECONDS := 0.001
## Every wish joins this group, so a hover change can relight the others.
const GROUP := &"wish_buttons"
const NAV_ACTIONS: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right",
	&"ui_focus_next", &"ui_focus_prev"]

## The wish under the mouse, if any (shared by every wish).
static var _mouse_over: WishButton = null

## Seconds the sparkle takes to come and go.
@export var ease_seconds: float = 0.18
@export var light_color: Color = Color(1.0, 0.98, 0.9, 1.0)
## Half-length (px) of the sparkle's long arms, and its core radius.
@export var sparkle_reach: float = 26.0
@export var sparkle_core: float = 3.5

## 0 at rest, 1 fully lit (hovered or focused); eased.
var lit: float = 0.0


func _ready() -> void:
	flat = false
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	focus_mode = Control.FOCUS_ALL
	# The theme's focus ring is for plain controls; a wish lights itself instead.
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var font := FontLibrary.title_font(WEIGHT)
	if font is FontVariation:
		(font as FontVariation).spacing_glyph = LETTER_SPACING
	add_theme_font_override("font", font)
	add_to_group(GROUP)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_animate)
	focus_exited.connect(_animate)
	tree_exiting.connect(_on_tree_exiting)
	set_process(false)
	_animate()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		# The mouse is back: the wish under it lights again.
		if is_hovered() and _mouse_over != self and not disabled:
			_mouse_over = self
			_animate_all()
		return
	if _mouse_over == null:
		return
	for action: StringName in NAV_ACTIONS:
		if event.is_action_pressed(action, true):
			_mouse_over = null
			_animate_all()
			return


func _process(delta: float) -> void:
	var step := delta / maxf(ease_seconds, MIN_SECONDS)
	lit = move_toward(lit, _target(), step)
	queue_redraw()
	if is_equal_approx(lit, _target()):
		set_process(false)


func _draw() -> void:
	if lit <= 0.0:
		return
	var eased := ease(lit, -2.0)
	var centre := Vector2(0.0, size.y * 0.5)
	var reach := sparkle_reach * eased
	for arm: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		var long := arm * reach * (1.0 if arm == Vector2.RIGHT else 0.7)
		draw_line(centre - long, centre + long, Color(light_color, 0.25 * eased), 4.0, true)
		draw_line(centre - long, centre + long, Color(light_color, 0.95 * eased), 1.5, true)
	draw_circle(centre, sparkle_core * 3.2, Color(light_color, 0.12 * eased))
	draw_circle(centre, sparkle_core * 1.8, Color(light_color, 0.3 * eased))
	draw_circle(centre, sparkle_core, Color(light_color, eased))


## True when this wish is the one lit: under the mouse, or focused while the mouse is over
## no wish.
func is_lit() -> bool:
	if disabled:
		return false
	if _mouse_over == self:
		return true
	return has_focus() and _mouse_over == null


func _target() -> float:
	return 1.0 if is_lit() else 0.0


## Shows the gold plaque while lit by focus (hover already draws it), then eases the sparkle.
func _animate() -> void:
	if is_lit() and _mouse_over != self:
		add_theme_stylebox_override("normal", get_theme_stylebox("hover"))
	elif has_theme_stylebox_override("normal"):
		remove_theme_stylebox_override("normal")
	# The cursor resting on a wish the menu keys moved off: no gold for it.
	if _mouse_over != self and not is_lit():
		add_theme_stylebox_override("hover", get_theme_stylebox("normal"))
	elif has_theme_stylebox_override("hover"):
		remove_theme_stylebox_override("hover")
	set_process(true)


func _animate_all() -> void:
	if not is_inside_tree():
		return
	for wish: Node in get_tree().get_nodes_in_group(GROUP):
		(wish as WishButton)._animate()


func _on_mouse_entered() -> void:
	if disabled:
		return
	_mouse_over = self
	_animate_all()


func _on_mouse_exited() -> void:
	if _mouse_over == self:
		_mouse_over = null
	_animate_all()


func _on_tree_exiting() -> void:
	if _mouse_over == self:
		_mouse_over = null
