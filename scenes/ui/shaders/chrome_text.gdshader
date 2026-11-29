// Chrome lettering in the Bryce / Kai's Power Tools style of the early 90s: each line of text
// is filled with a vertical ramp that reflects a sky over a dark horizon over warm earth, and a
// glint sweeps across now and then. Only the letters' faces are chromed: anything drawn in a
// dark or strongly coloured vertex colour (outlines, extrusion shadows, red/cyan glitch ghosts,
// a label's dark background box) passes through untouched. A tinted face (e.g. a hot combo)
// tints the chrome.
// ChromeKit (scripts/ui/chrome_kit.gd) feeds the line metrics, in the canvas item's local px.
shader_type canvas_item;

// Vertical ramp, 0 = top of the capitals, 1 = the baseline.
uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
// Baseline of the first line, line pitch, the font's ascent and capital height (px).
uniform float first_baseline = 30.0;
uniform float line_height = 40.0;
uniform float ascent = 30.0;
uniform float cap_height = 22.0;
// A face is a vertex colour this bright and at most this saturated (max - min).
uniform float face_min_bright = 0.6;
uniform float face_max_spread = 0.66;
// Glint: one diagonal sweep every glint_period seconds, glint_width px wide.
uniform float glint_period = 6.0;
uniform float glint_width = 26.0;
uniform float glint_strength = 0.55;
uniform float glint_span = 1400.0;

varying vec4 vertex_color;
varying vec2 local_pos;

void vertex() {
	vertex_color = COLOR;
	local_pos = VERTEX;
}

void fragment() {
	vec3 v = vertex_color.rgb;
	float bright = max(v.r, max(v.g, v.b));
	float spread = bright - min(v.r, min(v.g, v.b));
	if (bright >= face_min_bright && spread <= face_max_spread) {
		float top = first_baseline - ascent;
		float line = floor((local_pos.y - top) / max(line_height, 1.0));
		float baseline = first_baseline + line * line_height;
		float t = (local_pos.y - (baseline - cap_height)) / max(cap_height, 1.0);
		vec3 chrome = texture(ramp, vec2(clamp(t, 0.0, 1.0), 0.5)).rgb;
		float sweep = fract(TIME / max(glint_period, 0.1)) * glint_span - glint_span * 0.25;
		float glint = 1.0 - smoothstep(0.0, glint_width, abs(local_pos.x + local_pos.y * 0.6 - sweep));
		chrome = min(chrome + glint * glint_strength, vec3(1.0));
		COLOR.rgb = chrome * (v / max(bright, 0.001));
	}
}
