class_name Crosshair
extends Control
## The grapple's aim marker, in the game's Chrome Halo look ([ChromeKit]): it sits where a
## hook would go now (the [GrappleAbility]'s aim point, or the aim pixel when there is none)
## and says plainly whether a press would stick (user 2026-11-29: 'make it more notiblate when
## you can and cant grapple. Make the grapple indicator chrome ui').
##
## [br]- Can't hook: a thin dark gunmetal ring with four short gunmetal ticks set wide and
##   dimmed. Nothing gold anywhere.
## [br]- Can hook ([member hookable]): the ring turns thick gold chrome and pops (it swells and
##   settles, [member pop_time]), four gold chevrons close in on a gold glass ball in the
##   middle and a sparkle glints on the ring, like a selected menu plaque.
## [br]- Too poor to hook ([member locked]: hookable, but the points aren't there): a dark red
##   ring with a red chrome slash through it.
## [br]- Ring halves = the level's free hooks left (user 2026-11-29: the ring should be 'the
##   indication of grapple hooks left to use', not full whenever a hook would stick): one gold
##   half per free hook left ([member free_hooks_left]; the left half is spent first), a spent
##   one gunmetal. With none left, hooks cost points: both halves gunmetal, the gold ball and
##   ticks still say a press would stick. Unlimited free hooks (the test hub): both gold.
##   While a hook is stuck its half fills silver chrome, from the bottom, to [member left_meter].
## [br]- Hook gems: a small diamond either side, dark gunmetal while the hook is ready, gold
##   chrome while it is stuck. There is no cooldown: a hook let go is ready at once.
## The [Hud] sets the fields every frame from the [GrappleAbility].

enum HookState { READY, ATTACHED }

const DIRECTIONS: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
## Gap (radians) left at the top and bottom of the ring between the two halves.
const RING_GAP := 0.42
## Segments in a full circle of chrome band (each gets its own ramp colours).
const SEGMENTS := 64
## Dark outline round every chrome mark (px).
const OUTLINE := 1.5
const OUTLINE_COLOR := Color("#0b0d12")
## Gunmetal for the "can't hook" marks, a little see-through so it stays quiet.
const IDLE_STOPS: Dictionary[float, Color] = {
	0.0: Color("#8a93a1"), 0.46: Color("#4e5663"), 0.5: Color("#1c2027"),
	0.62: Color("#3d444f"), 1.0: Color("#6b7482"),
}
const LOCKED_STOPS: Dictionary[float, Color] = {
	0.0: Color("#ffb3a8"), 0.46: Color("#c24a3c"), 0.5: Color("#4a0f0a"),
	0.62: Color("#a2362a"), 1.0: Color("#e8806f"),
}

## True while the crosshair points at something a hook would stick to.
var hookable: bool = false:
	set(value):
		if hookable != value:
			hookable = value
			if value:
				_pop = 1.0
			queue_redraw()
## True while the crosshair points at something hookable that can't be paid for yet (Swing
## V4: hooks cost points): drawn red with a slash, no ball.
var locked: bool = false:
	set(value):
		if locked != value:
			locked = value
			queue_redraw()
## [enum HookState] of the left and right hooks.
var left_state: int = HookState.READY:
	set(value):
		if left_state != value:
			left_state = value
			queue_redraw()
var right_state: int = HookState.READY:
	set(value):
		if right_state != value:
			right_state = value
			queue_redraw()
## Left and right meters (0..1): how much of each ring half is lit while its hook is stuck
## (1 while ready).
var left_meter: float = 1.0:
	set(value):
		if not is_equal_approx(left_meter, value):
			left_meter = value
			queue_redraw()
var right_meter: float = 1.0:
	set(value):
		if not is_equal_approx(right_meter, value):
			right_meter = value
			queue_redraw()

## Free hooks left this level, out of [member free_hooks] (-1: unlimited).
var free_hooks_left: int = -1:
	set(value):
		if free_hooks_left != value:
			free_hooks_left = value
			queue_redraw()
var free_hooks: int = 2:
	set(value):
		if free_hooks != value:
			free_hooks = value
			queue_redraw()

## Opacity of the "can't hook" marks.
@export_range(0.0, 1.0) var idle_alpha: float = 0.85
@export_group("Centre")
## Gap (px) between the centre and each tick, plain and hookable.
@export var gap: float = 9.0
@export var hookable_gap: float = 6.5
## Each tick's length and width (px).
@export var tick_length: float = 5.0
@export var tick_width: float = 2.5
## Radius (px) of the hookable gold ball.
@export var ball_radius: float = 4.0
@export_group("Ring")
## Radius (px) of the ring, and its band width plain and hookable.
@export var ring_radius: float = 17.0
@export var ring_width: float = 2.5
@export var hookable_ring_width: float = 5.0
## How much bigger the ring starts when it turns hookable, and how long (s) it takes to settle.
@export var pop_scale: float = 0.45
@export var pop_time: float = 0.22
## Distance (px) from the centre to each hook gem, and the gem's half size.
@export var icon_offset: float = 30.0
@export var icon_size: float = 5.0

## 1 just after turning hookable, easing to 0 over [member pop_time].
var _pop: float = 0.0
var _clock: float = 0.0

static var _gold: Gradient = null
static var _idle: Gradient = null
static var _red: Gradient = null
static var _silver: Gradient = null
static var _ball: ImageTexture = null


func _ready() -> void:
	if _gold == null:
		_gold = ChromeKit.gradient(ChromeKit.GOLD_PLAQUE_STOPS)
		_idle = ChromeKit.gradient(IDLE_STOPS)
		_red = ChromeKit.gradient(LOCKED_STOPS)
		_silver = ChromeKit.gradient(ChromeKit.SKY_STOPS)
		_ball = ImageTexture.create_from_image(ChromeKit.ball_image(true))


func _process(delta: float) -> void:
	if _pop > 0.0:
		_pop = maxf(_pop - delta / maxf(pop_time, 0.001), 0.0)
		queue_redraw()
	if hookable and not locked:
		# The sparkle glints round: redraw a few times a second only.
		var before := int(_clock * 12.0)
		_clock += delta
		if int(_clock * 12.0) != before:
			queue_redraw()


func _draw() -> void:
	var centre := size * 0.5
	var live := hookable and not locked
	var ease := _pop * _pop
	var radius := ring_radius * (1.0 + pop_scale * ease)
	var band := hookable_ring_width if hookable else ring_width
	var shade := _gold if live else (_red if locked else _idle)
	var alpha := 1.0 if hookable else idle_alpha
	for side: float in [-1.0, 1.0]:
		var bottom := PI * 0.5 - RING_GAP * 0.5 * side
		var top := PI * 0.5 - (PI - RING_GAP * 0.5) * side
		var half_shade := shade
		var half_alpha := alpha
		if not locked:
			var left := half_free(int(side > 0.0))
			half_shade = _gold if left else _idle
			# A free hook left reads even while nothing is aimed at: dimmer gold.
			half_alpha = alpha if not left or hookable else 0.7
		_chrome_arc(centre, radius, band, bottom, top, half_shade, half_alpha)
		var state := left_state if side < 0.0 else right_state
		var meter := left_meter if side < 0.0 else right_meter
		if state == HookState.ATTACHED and meter > 0.0:
			# A stuck hook fills its half silver, from the bottom (gold stays the free count).
			_chrome_arc(centre, radius, maxf(band, hookable_ring_width), bottom,
					lerpf(bottom, top, clampf(meter, 0.0, 1.0)), _silver, 1.0)
	_draw_ticks(centre, live, shade, alpha)
	if live:
		var ball := ball_radius * (1.0 + 0.6 * ease)
		draw_circle(centre, ball + OUTLINE, OUTLINE_COLOR, true, -1.0, true)
		draw_texture_rect(_ball, Rect2(centre - Vector2.ONE * ball, Vector2.ONE * ball * 2.0),
				false)
		_draw_sparkle(centre + Vector2(0.7071, -0.7071) * (radius + band * 0.5 + 2.0))
	elif locked:
		var slash := Vector2(0.7071, -0.7071) * (radius + band * 0.5)
		_chrome_bar(centre - slash, centre + slash, 3.0, _red)
	_draw_gem(centre + Vector2.LEFT * icon_offset, left_state)
	_draw_gem(centre + Vector2.RIGHT * icon_offset, right_state)


## True when ring half [param half] (0 left, 1 right) stands for a free hook still left: the
## halves count down from the left.
func half_free(half: int) -> bool:
	if free_hooks_left < 0:
		return true
	return half >= 2 - mini(free_hooks_left, 2)


## Four ticks round the centre: set wide in gunmetal, or closed in and gold.
func _draw_ticks(centre: Vector2, live: bool, shade: Gradient, alpha: float) -> void:
	var inner := hookable_gap if hookable else gap
	for direction: Vector2 in DIRECTIONS:
		var near := centre + direction * inner
		var far := centre + direction * (inner + tick_length)
		_chrome_bar(near, far, tick_width + (1.0 if live else 0.0), shade, alpha)


## A band of chrome along the circle of [param radius] from [param from] to [param to]
## (radians, clockwise on screen from +x): its colour runs down [param shade] by screen height,
## sky at the top of the ring, the dark horizon across its middle, earth below.
func _chrome_arc(centre: Vector2, radius: float, width: float, from: float, to: float,
		shade: Gradient, alpha: float) -> void:
	var steps := maxi(int(ceil(absf(to - from) / TAU * SEGMENTS)), 2)
	var outer := radius + width * 0.5
	var inner := radius - width * 0.5
	var outline := Color(OUTLINE_COLOR, OUTLINE_COLOR.a * alpha)
	draw_arc(centre, radius, from, to, steps, outline, width + OUTLINE * 2.0, true)
	for i in steps:
		var a := lerpf(from, to, float(i) / steps)
		var b := lerpf(from, to, float(i + 1) / steps)
		var da := Vector2(cos(a), sin(a))
		var db := Vector2(cos(b), sin(b))
		var quad := PackedVector2Array([centre + da * outer, centre + db * outer,
				centre + db * inner, centre + da * inner])
		var colours := PackedColorArray()
		for point: Vector2 in quad:
			var c := shade.sample(clampf((point.y - (centre.y - outer)) / (outer * 2.0), 0.0, 1.0))
			c.a *= alpha
			colours.append(c)
		draw_primitive(quad, colours, PackedVector2Array())
	# The rim catches the light along the top edge.
	draw_arc(centre, outer - 0.5, from, to, steps, Color(1.0, 1.0, 1.0, 0.35 * alpha), 1.0, true)


## A short chrome bar from [param from] to [param to]: light above its middle, dark under.
func _chrome_bar(from: Vector2, to: Vector2, width: float, shade: Gradient,
		alpha: float = 1.0) -> void:
	draw_line(from, to, Color(OUTLINE_COLOR, OUTLINE_COLOR.a * alpha), width + OUTLINE * 2.0, true)
	var normal := (to - from).orthogonal().normalized()
	if normal.y > 0.0:
		normal = -normal
	var half := width * 0.25
	var top := shade.sample(0.2)
	var low := shade.sample(0.75)
	top.a *= alpha
	low.a *= alpha
	draw_line(from + normal * half, to + normal * half, top, width * 0.5, true)
	draw_line(from - normal * half, to - normal * half, low, width * 0.5, true)


## A four-point sparkle, slowly turning and breathing.
func _draw_sparkle(at: Vector2) -> void:
	var beat := 0.75 + 0.25 * sin(_clock * 6.0)
	var long := 8.0 * beat
	var short := 1.8
	var turn := _clock * 0.8
	# A dark halo first, so the white star reads over bright sky and pale chrome alike.
	for pass_index: int in 2:
		var grow := 1.4 if pass_index == 0 else 0.0
		var paint := Color(0.0, 0.0, 0.0, 0.55) if pass_index == 0 else Color(1.0, 0.99, 0.92)
		for arm: int in 2:
			var direction := Vector2.from_angle(turn + arm * PI * 0.5)
			var across := direction.orthogonal() * (short + grow)
			var star := PackedVector2Array([at + direction * (long + grow * 1.5), at + across,
					at - direction * (long + grow * 1.5), at - across])
			draw_colored_polygon(star, paint)
	draw_circle(at, 2.0, Color.WHITE, true, -1.0, true)


## A hook gem: dark gunmetal while ready, gold chrome while stuck.
func _draw_gem(at: Vector2, state: int) -> void:
	var stuck := state == HookState.ATTACHED
	var half := icon_size * (1.15 if stuck else 1.0)
	var points := PackedVector2Array([at + Vector2.UP * half, at + Vector2.RIGHT * half,
			at + Vector2.DOWN * half, at + Vector2.LEFT * half])
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, OUTLINE_COLOR, OUTLINE * 2.0 + 1.0, true)
	var shade := _gold if stuck else _idle
	var alpha := 1.0 if stuck else idle_alpha
	# Top facets light, bottom facets dark: a cut stone catching the sky.
	var light := shade.sample(0.15)
	var dark := shade.sample(0.7)
	light.a *= alpha
	dark.a *= alpha
	draw_colored_polygon(PackedVector2Array([points[3], points[0], points[1], at]), light)
	draw_colored_polygon(PackedVector2Array([points[3], at, points[1], points[2]]), dark)
