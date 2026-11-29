// The zone's chrome screen (scripts/ui/zone_hud.gd): the frame turns to liquid chrome in the
// Bryce look. Brightness picks a place on the chrome ramp (sky over a dark horizon over warm
// earth), banded so it reads as reflections, the outlines of things are inked dark, and the
// edges of the screen darken. "amount" fades it in and out; "flash" whites it out (the
// zone opening, the orb's slam); "warp" pulls the picture toward the centre for a punch.
// A soft circle round the rider (clear_at) keeps the real picture so their tricks read.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform float amount = 0.0;
uniform float flash = 0.0;
uniform float warp = 0.0;
uniform float bands = 1.6;
// Round the rider (screen UV, radius in screen heights) the chrome lets the real picture
// through by clear_strength, so their tricks read.
uniform vec2 clear_at = vec2(0.5, 0.5);
uniform float clear_radius = 0.0;
uniform float clear_strength = 0.8;
// Punches: colour fringes split apart (px) and a zoom blur rushing out from the rider (0..1).
uniform float aberration = 0.0;
uniform float zoom_blur = 0.0;

vec3 punched(vec2 uv, vec2 centre_uv, vec2 px) {
	vec2 away = uv - centre_uv;
	vec2 dir = length(away) > 0.0001 ? normalize(away) : vec2(0.0);
	vec2 split = dir * aberration * px;
	vec3 col = vec3(texture(screen, uv + split).r, texture(screen, uv).g,
		texture(screen, uv - split).b);
	if (zoom_blur > 0.001) {
		vec3 sum = col;
		for (int i = 1; i <= 6; i++) {
			float k = float(i) / 6.0 * zoom_blur * 0.12;
			sum += texture(screen, uv - away * k).rgb;
		}
		col = sum / 7.0;
	}
	return col;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 centre = vec2(0.5);
	vec2 uv = SCREEN_UV;
	uv = centre + (uv - centre) * (1.0 - warp * 0.06 * (1.0 - length(uv - centre)));
	vec3 base = punched(uv, clear_at, SCREEN_PIXEL_SIZE);
	vec2 px = SCREEN_PIXEL_SIZE * 1.5;
	float lx = luma(texture(screen, uv + vec2(px.x, 0.0)).rgb) - luma(texture(screen, uv - vec2(px.x, 0.0)).rgb);
	float ly = luma(texture(screen, uv + vec2(0.0, px.y)).rgb) - luma(texture(screen, uv - vec2(0.0, px.y)).rgb);
	float edge = clamp(length(vec2(lx, ly)) * 5.0, 0.0, 1.0);
	float l = luma(base);
	// Bright things reflect the sky, dark ones the earth; the screen's height bends it a little.
	// Never quite white: the brightest things sit on the pale blue, so the rider still reads.
	float t = 0.12 + fract((1.0 - l) * bands + (uv.y - 0.5) * 0.35) * 0.86;
	vec3 chrome = texture(ramp, vec2(clamp(t, 0.0, 1.0), 0.5)).rgb;
	// Keep a hint of the scene's own colour so things stay readable.
	chrome = mix(chrome, chrome * (base / max(l, 0.05)), 0.18);
	// Outlines inked dark, so shapes (the rider) read against the chrome.
	chrome = mix(chrome, vec3(0.06, 0.05, 0.08), edge * 0.85);
	float vignette = smoothstep(0.95, 0.35, length((SCREEN_UV - centre) * vec2(1.2, 1.0)));
	chrome *= mix(0.45, 1.05, vignette);
	vec2 from_rider = (SCREEN_UV - clear_at) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float clear = clear_radius > 0.0
		? (1.0 - smoothstep(clear_radius * 0.55, clear_radius, length(from_rider))) * clear_strength
		: 0.0;
	vec3 col = mix(base, chrome, amount * (1.0 - clear));
	col = mix(col, vec3(1.0, 0.98, 0.92), flash);
	COLOR = vec4(col, 1.0);
}
