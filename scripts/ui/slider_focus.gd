class_name SliderFocus
extends RefCounted
## Shows which slider has the focus. Godot's sliders draw no focus style of their own, so a
## controller or keyboard player moving through a menu could not see a slider was picked:
## [method wire] draws the menu theme's gold focus ring (the one buttons get) round the
## focused slider, on top of its groove and ball, and lights its ball.

const GRABBER := &"grabber"
const GRABBER_LIT := &"grabber_highlight"
## The theme style drawn as the ring (the Button focus ring).
const RING_STYLE := &"focus"
const RING_TYPE := &"Button"
const LIT_META := &"slider_focus_lit"


## Rings [param slider] while it has the focus.
static func wire(slider: Range) -> void:
	slider.focus_entered.connect(_show.bind(slider, true))
	slider.focus_exited.connect(_show.bind(slider, false))
	slider.draw.connect(_draw_ring.bind(slider))


## True while [param slider] draws the focus ring.
static func is_lit(slider: Range) -> bool:
	return bool(slider.get_meta(LIT_META, false))


static func _show(slider: Range, on: bool) -> void:
	slider.set_meta(LIT_META, on)
	if on:
		slider.add_theme_icon_override(GRABBER, slider.get_theme_icon(GRABBER_LIT))
	else:
		slider.remove_theme_icon_override(GRABBER)
	slider.queue_redraw()


## Runs after the slider has drawn itself, so the ring sits on top.
static func _draw_ring(slider: Range) -> void:
	if not is_lit(slider):
		return
	var ring := slider.get_theme_stylebox(RING_STYLE, RING_TYPE)
	slider.draw_style_box(ring, Rect2(Vector2.ZERO, slider.size))
