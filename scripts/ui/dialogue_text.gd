class_name DialogueText
extends Control
## A dialogue line drawn straight onto the screen, with no box behind it.
##
## [member text] is wrapped to the control's width and revealed up to
## [member visible_characters] (set by the [DialogueBox] from its runner). With
## [constant Reveal.FADE_WORDS] each word fades in (and drifts up a little) as the reveal
## reaches it; with [constant Reveal.TYPE_CHARACTERS] letters simply appear. A soft dark halo
## keeps the text readable over bright skies, and a coloured glow sits over it. With
## [member backing_color] each wrapped line also stands on a soft dark band that fades out
## round it ([method backing_rects]), so pale or chrome letters read on a white sky without a
## box showing on a dark one.
## [br][method show_glyphs] briefly draws another text in another font in the same place
## (the god glyph flashes) while [member text] stays the readable line.
## [br]With [member extrude_pixels] each word stands on a solid extrusion down-right, with
## [member outline_pixels] of dark outline round it. Given a [ChromeKit] material
## ([method ChromeKit.text_material]) the faces are chromed; the text feeds it its line metrics.
## [br][member glitch] wrecks the drawing (the gods' flash): letters jump, swell and swap into
## [member glitch_fonts] or stray symbols, lines tear sideways and red/cyan ghosts split off.
## The text itself and its layout stay the same, so the reveal keeps lining up.

## A word became visible (its fade started). [param index] counts words from 0.
signal word_revealed(index: int)

enum Reveal {
	FADE_WORDS, ## Words fade in one by one.
	TYPE_CHARACTERS, ## Letters appear one by one.
}

const DEFAULT_FONT_SIZE := 26
## Where [method warm] draws: far outside any screen.
const WARM_POSITION := Vector2(-100000.0, -100000.0)
const WORD_SEPARATOR := " "
## Dark halo under the text: outline sizes (px) and the share of the halo alpha each gets.
const SHADE_OUTLINES: PackedInt32Array = [16, 10, 5]
const SHADE_SHARES: PackedFloat32Array = [0.2, 0.3, 0.55]
## Coloured glow over the halo: outline sizes and alpha shares.
const GLOW_OUTLINES: PackedInt32Array = [9, 4]
const GLOW_SHARES: PackedFloat32Array = [0.35, 0.6]
## The backing band's grid: vertices per feather width (smoothness of the fade).
const BACKING_STEPS := 6
## Corners of one grid cell.
const CELL_CORNERS := 4
## The band fades out above and below over this share of [member backing_feather] (it tapers
## long to the sides and short up and down, so the ends never read as a box's corners).
const BACKING_VERTICAL_SHARE := 0.4
## Grid coordinates closer than this (px) are merged.
const BACKING_MERGE := 0.5
## New glitch shapes per second (the wreckage holds still for a frame of this rate).
const GLITCH_FPS := 24.0
## Strays swapped in for letters during a glitch (drawn only when the font has them).
const GLITCH_STRAYS := "#%&?!*+=<>/\\|_~^"
## Glitch: share of letters swapped into another font, swapped for a stray, chance a line
## tears sideways, and the most a tear, a jump and a ghost split move (px, at glitch 1).
const GLITCH_FONT_SWAP := 0.3
const GLITCH_STRAY_SWAP := 0.12
const GLITCH_TEAR_CHANCE := 0.35
const GLITCH_TEAR_PIXELS := 18.0
const GLITCH_JUMP_PIXELS := 7.0
const GLITCH_SPLIT_PIXELS := 6.0
## Letter size swing during a glitch (fraction of the font size).
const GLITCH_SIZE_SWING := 0.4
## Smallest scale a glitched letter shrinks to.
const GLITCH_MIN_SCALE := 0.05
const GLITCH_GHOST_ALPHA := 0.55
const GLITCH_GHOST_RED := Color(1.0, 0.05, 0.2)
const GLITCH_GHOST_CYAN := Color(0.0, 0.9, 1.0)

## The readable line. Setting it starts the reveal again.
@export_multiline var text: String = "":
	set(value):
		text = value
		_restart()
## Characters revealed; -1 shows them all.
@export var visible_characters: int = -1:
	set(value):
		visible_characters = value
		_reveal_words()
@export var font: Font = null:
	set(value):
		font = value
		_relayout()
@export var font_size: int = DEFAULT_FONT_SIZE:
	set(value):
		font_size = value
		_relayout()
@export var color: Color = Color.WHITE
## Glow drawn around the letters; alpha sets its strength (0 = none).
@export var glow_color: Color = Color(1.0, 1.0, 1.0, 0.0)
## Dark halo behind everything for contrast; alpha sets its strength (0 = none).
@export var shade_color: Color = Color(0.0, 0.0, 0.0, 0.0)
## Soft dark band behind each wrapped line, at full strength over the line's core; alpha
## sets its strength (0 = none).
@export var backing_color: Color = Color(0.0, 0.0, 0.0, 0.0):
	set(value):
		backing_color = value
		queue_redraw()
## How far (px) the band fades out to either side of its core; above and below it fades over
## [constant BACKING_VERTICAL_SHARE] of this (the corners are elliptical).
@export var backing_feather: float = 110.0:
	set(value):
		backing_feather = value
		_backing_dirty = true
		queue_redraw()
## How far (px) the band's core reaches past each end of a line, and above and below it.
@export var backing_padding: Vector2 = Vector2(14.0, 4.0):
	set(value):
		backing_padding = value
		_backing_dirty = true
		queue_redraw()
## Solid extrusion under each word, this many px down-right (0 = none), and its colour.
@export var extrude_pixels: int = 0
@export var extrude_color: Color = Color(0.165, 0.11, 0.06, 0.95)
## Thin dark outline round each word (px, 0 = none), drawn over the extrusion.
@export var outline_pixels: int = 0
@export var outline_color: Color = Color(0.1, 0.06, 0.03, 1.0)
@export var alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER:
	set(value):
		alignment = value
		_backing_dirty = true
		queue_redraw()
@export var reveal: Reveal = Reveal.FADE_WORDS
## Seconds a word takes to fade in.
@export var fade_seconds: float = 0.45
## How far (px) a word drifts up while it fades in.
@export var rise_pixels: float = 5.0
## Extra space between wrapped lines (px).
@export var line_spacing: float = 4.0
## Overall alpha, e.g. to flicker the text with a god's light (1 = steady).
@export_range(0.0, 1.0) var shimmer: float = 1.0:
	set(value):
		shimmer = value
		queue_redraw()
## How badly the drawing is wrecked, 0 (clean) to 1 (the gods' flash).
@export_range(0.0, 1.0) var glitch: float = 0.0:
	set(value):
		glitch = value
		queue_redraw()
## Words from this index on are always drawn fully wrecked, whatever [member glitch] is
## (words the reader must not make out). Negative: none.
var glitch_from_word: int = -1:
	set(value):
		glitch_from_word = value
		queue_redraw()
## Fonts letters jump into while glitching (readable and glyph fonts alike).
var glitch_fonts: Array[Font] = []

## Seconds since the line started; word fades are timed against it.
var _time: float = 0.0
## Start index in [member text] of every word.
var _word_starts: PackedInt32Array = []
## [member _time] at which each word was revealed; negative while hidden.
var _shown_at: PackedFloat32Array = []
## The wrapped layout: one entry per line, each an Array of [word index, x offset].
var _lines: Array[Array] = []
var _line_widths: PackedFloat32Array = []
var _glyph_font: Font = null
var _glyph_text: String = ""
var _glitch_rng := RandomNumberGenerator.new()
var _glitch_frame: int = 0
## The backing band's mesh, rebuilt when the layout changes: grid points, each cell's four
## corners (indices into the points, clockwise), and the band's weight (0 to 1) at every
## point: the strongest of the lines' bands there.
var _backing_points: PackedVector2Array = PackedVector2Array()
## Canvas commands the backing issued in the last draw (tests: it is one, not one per cell).
var backing_commands: int = 0
var _backing_indices: PackedInt32Array = PackedInt32Array()
## The grid's cells as triangles (two per cell), built with the grid.
var _backing_triangles: PackedInt32Array = PackedInt32Array()
var _backing_weights: PackedFloat32Array = PackedFloat32Array()
var _backing_dirty: bool = true
## Words waiting for [method warm]: [font, word] pairs.
var _warm_queue: Array[Array] = []


func _ready() -> void:
	resized.connect(_relayout)
	_restart()


func _process(delta: float) -> void:
	_time += delta
	if _is_fading():
		queue_redraw()
	if glitch > 0.0 or glitch_from_word >= 0:
		var frame := int(_time * GLITCH_FPS)
		if frame != _glitch_frame:
			_glitch_frame = frame
			queue_redraw()


func _get_minimum_size() -> Vector2:
	if _active_font() == null:
		return Vector2.ZERO
	return Vector2(0.0, maxf(1.0, float(_lines.size())) * _line_height())


## Queues the letters of [param warm_text] in [param warm_font] to be drawn off-screen, one
## letter a frame, with every halo, glow and outline layer: each layer is its own set of
## glyphs to rasterize, and a font's first showing (a god's glyph flash) did it all in one
## frame (up to ~120 ms).
func warm(warm_font: Font, warm_text: String) -> void:
	if warm_font == null:
		return
	var seen := {}
	for index: int in warm_text.length():
		var letter := warm_text[index]
		if letter == WORD_SEPARATOR or seen.has(letter):
			continue
		seen[letter] = true
		_warm_queue.append([warm_font, letter])
	queue_redraw()


func _draw() -> void:
	_draw_warm_step()
	var draw_font := _active_font()
	if draw_font == null:
		return
	var words := _shown_text().split(WORD_SEPARATOR)
	var ascent := _readable_font().get_ascent(font_size)
	if material is ShaderMaterial:
		ChromeKit.set_metrics(material as ShaderMaterial, ascent, _line_height(), ascent)
	_draw_backing()
	_glitch_rng.seed = hash(_glitch_frame)
	for line_index: int in _lines.size():
		var start_x := _line_start_x(_line_widths[line_index])
		if glitch > 0.0 and _glitch_rng.randf() < GLITCH_TEAR_CHANCE * glitch:
			start_x += _glitch_rng.randf_range(-1.0, 1.0) * GLITCH_TEAR_PIXELS * glitch
		var baseline := float(line_index) * _line_height() + ascent
		for entry: Array in _lines[line_index]:
			var word_index: int = entry[0]
			var shown := _visible_part(words, word_index)
			var alpha := _word_alpha(word_index) * shimmer
			if shown.is_empty() or alpha <= 0.0:
				continue
			var rise := rise_pixels * (1.0 - _word_alpha(word_index))
			var pos := Vector2(start_x + float(entry[1]), baseline + rise)
			var wreck := 1.0 if glitch_from_word >= 0 and word_index >= glitch_from_word else glitch
			if wreck > 0.0:
				_draw_glitched_word(draw_font, pos, shown, alpha, wreck)
			else:
				_draw_word(draw_font, pos, shown, alpha)


## The next queued letter of [method warm], drawn far outside the screen.
func _draw_warm_step() -> void:
	if _warm_queue.is_empty():
		return
	var entry: Array = _warm_queue.pop_front()
	_draw_word(entry[0] as Font, WARM_POSITION, entry[1] as String, 1.0)
	queue_redraw.call_deferred()


## Draws [param glyphs] in [param glyph_font] instead of [member text] until
## [method clear_glyphs]. Same length as the text, so the reveal still lines up.
func show_glyphs(glyph_font: Font, glyphs: String) -> void:
	_glyph_font = glyph_font
	_glyph_text = glyphs
	_relayout()


## Back to drawing [member text] in [member font].
func clear_glyphs() -> void:
	if _glyph_font == null and _glyph_text.is_empty():
		return
	_glyph_font = null
	_glyph_text = ""
	_relayout()


## Where each wrapped line's text sits (local px): from its first letter to its last, and
## from the top of the ascent to the bottom of the descent.
func line_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var readable := _readable_font()
	if readable == null:
		return rects
	var height := readable.get_height(font_size)
	for index: int in _lines.size():
		var top := float(index) * _line_height()
		var width := _line_widths[index]
		rects.append(Rect2(_line_start_x(width), top, width, height))
	return rects


## The full-strength core of the band behind each wrapped line (local px), one per line; empty
## while [member backing_color] has no alpha. The band fades out over
## [member backing_feather] round each core.
func backing_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if backing_color.a <= 0.0:
		return rects
	for line: Rect2 in line_rects():
		rects.append(line.grow_individual(backing_padding.x, backing_padding.y,
			backing_padding.x, backing_padding.y))
	return rects


## True while words are still fading in.
func is_revealing() -> bool:
	return _is_fading()


func _restart() -> void:
	_time = 0.0
	_word_starts = PackedInt32Array()
	var index := 0
	for word: String in text.split(WORD_SEPARATOR):
		_word_starts.append(index)
		index += word.length() + WORD_SEPARATOR.length()
	_shown_at = PackedFloat32Array()
	_shown_at.resize(_word_starts.size())
	_shown_at.fill(-1.0)
	_relayout()
	_reveal_words()


func _reveal_words() -> void:
	var limit := text.length() if visible_characters < 0 else visible_characters
	for index: int in _word_starts.size():
		if _shown_at[index] < 0.0 and _word_starts[index] < limit:
			_shown_at[index] = _time
			word_revealed.emit(index)
	queue_redraw()


func _relayout() -> void:
	var lines_before := _lines.size()
	_lines.clear()
	_line_widths = PackedFloat32Array()
	var draw_font := _active_font()
	if draw_font != null:
		_wrap(draw_font, _shown_text().split(WORD_SEPARATOR))
	if _lines.size() != lines_before:
		update_minimum_size()
	_backing_dirty = true
	queue_redraw()


## Greedy word wrap to the control's width (no wrap while it has no width yet).
func _wrap(draw_font: Font, words: PackedStringArray) -> void:
	var space := _width_of(draw_font, WORD_SEPARATOR)
	var line: Array = []
	var x := 0.0
	for index: int in words.size():
		var width := _width_of(draw_font, words[index])
		if not line.is_empty() and size.x > 0.0 and x + space + width > size.x:
			_lines.append(line)
			_line_widths.append(x)
			line = []
			x = 0.0
		if not line.is_empty():
			x += space
		line.append([index, x])
		x += width
	_lines.append(line)
	_line_widths.append(x)


## The soft band behind the lines. It comes up with the first word, under every line at once
## (the reader's eye gets a dark place to land before the words arrive); where the lines'
## bands overlap the stronger wins, so there are no darker seams between lines.
func _draw_backing() -> void:
	backing_commands = 0
	if backing_color.a <= 0.0 or _lines.is_empty():
		return
	if _backing_dirty:
		_build_backing()
	var alpha := _word_alpha(0) * shimmer * backing_color.a
	if alpha <= 0.0:
		return
	var colors := PackedColorArray()
	colors.resize(_backing_points.size())
	for point: int in _backing_points.size():
		colors[point] = Color(backing_color, _backing_weights[point] * alpha)
	# The whole grid in one command: one draw_polygon per cell was hundreds of draw calls a
	# frame, most of the frame's CPU in a browser.
	if _backing_triangles.is_empty():
		for cell: int in range(0, _backing_indices.size(), CELL_CORNERS):
			for corner: int in [0, 1, 2, 0, 2, 3]:
				_backing_triangles.append(_backing_indices[cell + corner])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _backing_triangles,
		_backing_points, colors)
	backing_commands = 1


## Lays a grid over the bands (dense across each feather, sparse over the cores) and works out
## the band's weight at each grid point (the strongest line's).
func _build_backing() -> void:
	_backing_dirty = false
	_backing_triangles = PackedInt32Array()
	var cores := backing_rects()
	var xs := PackedFloat32Array()
	var ys := PackedFloat32Array()
	var reach := _backing_reach()
	for core: Rect2 in cores:
		for step: int in BACKING_STEPS + 1:
			var out := reach * float(step) / float(BACKING_STEPS)
			xs.append_array([core.position.x - out.x, core.end.x + out.x])
			ys.append_array([core.position.y - out.y, core.end.y + out.y])
	xs = _merged(xs)
	ys = _merged(ys)
	_backing_points = PackedVector2Array()
	for y: float in ys:
		for x: float in xs:
			_backing_points.append(Vector2(x, y))
	_backing_weights = PackedFloat32Array()
	_backing_weights.resize(_backing_points.size())
	_backing_weights.fill(0.0)
	for core: Rect2 in cores:
		for point: int in _backing_points.size():
			var at := _backing_points[point]
			var outside := Vector2(
				maxf(maxf(core.position.x - at.x, at.x - core.end.x), 0.0),
				maxf(maxf(core.position.y - at.y, at.y - core.end.y), 0.0))
			_backing_weights[point] = maxf(_backing_weights[point],
				_backing_fade((outside / reach).length()))
	_backing_indices = PackedInt32Array()
	var columns := xs.size()
	for row: int in ys.size() - 1:
		for column: int in columns - 1:
			var corner := row * columns + column
			if not _any_weight(PackedInt32Array([corner, corner + 1, corner + columns,
					corner + columns + 1])):
				continue
			_backing_indices.append_array([corner, corner + 1, corner + columns + 1,
				corner + columns])


## The band's weight [param t] of the way out across its feather: (1 - t^2)^2, flat where it
## leaves the core and where it ends, so neither edge shows as a line (no box).
static func _backing_fade(t: float) -> float:
	var inner := 1.0 - minf(t * t, 1.0)
	return inner * inner


## How far (px) the band fades out to the sides (x) and above and below (y).
func _backing_reach() -> Vector2:
	var side := maxf(backing_feather, 1.0)
	return Vector2(side, maxf(side * BACKING_VERTICAL_SHARE, 1.0))


## True when the band reaches any of the grid points [param points].
func _any_weight(points: PackedInt32Array) -> bool:
	for point: int in points:
		if _backing_weights[point] > 0.0:
			return true
	return false


## [param values] sorted, with values closer than [constant BACKING_MERGE] merged.
static func _merged(values: PackedFloat32Array) -> PackedFloat32Array:
	values.sort()
	var merged := PackedFloat32Array()
	for value: float in values:
		if merged.is_empty() or value - merged[merged.size() - 1] > BACKING_MERGE:
			merged.append(value)
	return merged


## [param draw_size] overrides [member font_size] when above 0 (glitched letters swell).
func _draw_word(draw_font: Font, pos: Vector2, word: String, alpha: float,
		draw_size: int = 0) -> void:
	var size_px := draw_size if draw_size > 0 else font_size
	for layer: int in SHADE_OUTLINES.size():
		var shade := Color(shade_color, shade_color.a * SHADE_SHARES[layer] * alpha)
		if shade.a > 0.0:
			draw_font.draw_string_outline(get_canvas_item(), pos, word, HORIZONTAL_ALIGNMENT_LEFT,
				-1.0, size_px, SHADE_OUTLINES[layer], shade)
	for layer: int in GLOW_OUTLINES.size():
		var glow := Color(glow_color, glow_color.a * GLOW_SHARES[layer] * alpha)
		if glow.a > 0.0:
			draw_font.draw_string_outline(get_canvas_item(), pos, word, HORIZONTAL_ALIGNMENT_LEFT,
				-1.0, size_px, GLOW_OUTLINES[layer], glow)
	var depth := Color(extrude_color, extrude_color.a * alpha)
	for step: int in range(extrude_pixels, 0, -1):
		var offset := Vector2(step, step)
		if outline_pixels > 0:
			draw_font.draw_string_outline(get_canvas_item(), pos + offset, word,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px, outline_pixels, depth)
		draw_font.draw_string(get_canvas_item(), pos + offset, word, HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, size_px, depth)
	if outline_pixels > 0:
		draw_font.draw_string_outline(get_canvas_item(), pos, word, HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, size_px, outline_pixels, Color(outline_color, outline_color.a * alpha))
	draw_font.draw_string(get_canvas_item(), pos, word, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		size_px, Color(color, color.a * alpha))


## [param word] wrecked by [member glitch]: colour ghosts split off, then every letter is drawn
## on its own, jumping, swelling and now and then swapped into another font or a stray.
func _draw_glitched_word(draw_font: Font, pos: Vector2, word: String, alpha: float,
		amount: float) -> void:
	var rng := _glitch_rng
	var split := rng.randf_range(0.3, 1.0) * GLITCH_SPLIT_PIXELS * amount
	var ghost := GLITCH_GHOST_ALPHA * alpha * amount
	draw_font.draw_string(get_canvas_item(), pos + Vector2(-split, 0.0), word,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color(GLITCH_GHOST_RED, ghost))
	draw_font.draw_string(get_canvas_item(), pos + Vector2(split, 0.0), word,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color(GLITCH_GHOST_CYAN, ghost))
	var x := 0.0
	for index: int in word.length():
		var code := word.unicode_at(index)
		var advance := draw_font.get_char_size(code, font_size).x
		var letter_font := draw_font
		var letter := char(code)
		if not glitch_fonts.is_empty() and rng.randf() < GLITCH_FONT_SWAP * amount:
			var other := glitch_fonts[rng.randi_range(0, glitch_fonts.size() - 1)]
			var shown := GodTextFlash.glyph_text(letter, other, GodTextFlash.DEFAULT_ICONS)
			if other.has_char(shown.unicode_at(0)):
				letter_font = other
				letter = shown
		if rng.randf() < GLITCH_STRAY_SWAP * amount:
			var stray := GLITCH_STRAYS.unicode_at(rng.randi_range(0, GLITCH_STRAYS.length() - 1))
			if letter_font.has_char(stray):
				letter = char(stray)
		var jump := Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-1.0, 1.0))
		var size_scale := 1.0 + rng.randf_range(-0.3, 1.0) * GLITCH_SIZE_SWING * amount
		# Swollen letters are the font-size glyphs scaled, never a new font size: each size
		# was a fresh set of glyphs in every halo, glow and outline layer to rasterize, which
		# made the gods' flash cost 30-80 ms a frame.
		var at := pos + Vector2(x, 0.0) + jump * GLITCH_JUMP_PIXELS * amount
		draw_set_transform(at, 0.0, Vector2.ONE * maxf(size_scale, GLITCH_MIN_SCALE))
		_draw_word(letter_font, Vector2.ZERO, letter, alpha)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		x += advance


## The part of word [param index] to draw: all of it when fading words, else the typed part.
func _visible_part(words: PackedStringArray, index: int) -> String:
	if index >= words.size() or index >= _word_starts.size():
		return ""
	var word := words[index]
	if reveal == Reveal.FADE_WORDS or visible_characters < 0:
		return word
	return word.left(clampi(visible_characters - _word_starts[index], 0, word.length()))


func _word_alpha(index: int) -> float:
	if index >= _shown_at.size() or _shown_at[index] < 0.0:
		return 0.0
	if reveal == Reveal.TYPE_CHARACTERS or fade_seconds <= 0.0:
		return 1.0
	return smoothstep(0.0, fade_seconds, _time - _shown_at[index])


func _is_fading() -> bool:
	if reveal == Reveal.TYPE_CHARACTERS:
		return false
	for shown_at: float in _shown_at:
		if shown_at >= 0.0 and _time - shown_at < fade_seconds:
			return true
	return false


func _line_start_x(line_width: float) -> float:
	match alignment:
		HORIZONTAL_ALIGNMENT_CENTER:
			return (size.x - line_width) * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT:
			return size.x - line_width
	return 0.0


## Lines keep the readable font's height during glyph flashes, so nothing jumps.
func _line_height() -> float:
	var readable := _readable_font()
	return readable.get_height(font_size) + line_spacing if readable != null else 0.0


func _active_font() -> Font:
	return _glyph_font if _glyph_font != null else _readable_font()


func _readable_font() -> Font:
	return font if font != null else get_theme_default_font()


func _shown_text() -> String:
	return _glyph_text if not _glyph_text.is_empty() else text


func _width_of(draw_font: Font, part: String) -> float:
	return draw_font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
