shader_type canvas_item;
// Anime-style speed streaks: thin light lines radiating from the point the rider is heading
// for, kept to the screen's edges, sliding outward. Everything scales with intensity (0..1).

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
// Where the streaks radiate from, in UV (the screen point the rider is moving towards).
uniform vec2 focus = vec2(0.5, 0.5);
uniform float aspect = 1.333;
// Pale glassy tint, see-through (user 2026-11-28: "semi transparent glass", not hard white).
uniform vec4 line_color : source_color = vec4(0.82, 0.9, 1.0, 1.0);
// Angular slots round the focus; only some hold a line, more as intensity rises.
uniform float slots = 150.0;
// Streaks start this far out (screen heights) and are solid past fade_end.
uniform float clear_radius = 0.28;
uniform float fade_end = 0.75;
uniform float max_alpha = 0.3;

// Glass: each streak bends the picture behind it, with a thin bright core and a faint dark
// rim, so it reads on bright skies and dark levels alike (user 2026-11-28).
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float refract_px = 10.0;
uniform float rim_dark = 0.5;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - focus) * vec2(aspect, 1.0);
	float r = length(p);
	float turn = atan(p.y, p.x) / 6.2831853 + 0.5;
	float id = floor(turn * slots);
	float h = hash(id);
	float h2 = hash(id + 17.0);
	float active = step(h, 0.12 + 0.55 * intensity);
	// Thin core across the slot, thinner for faint lines.
	float across = abs(fract(turn * slots) - 0.5);
	float width = 0.05 + 0.12 * h2 * intensity;
	float core = smoothstep(width, 0.0, across);
	// A long dash sliding outward, stretched more the faster it goes.
	float stretch = 0.55 + 0.35 * intensity;
	float s = fract(r * (1.1 - 0.5 * intensity) - TIME * (1.2 + 1.8 * h2) * (0.6 + intensity) + h * 7.0);
	float dash = smoothstep(0.0, 0.08, s) * smoothstep(stretch, stretch * 0.35, s);
	float edge = smoothstep(clear_radius, fade_end, r);
	float strength = intensity * active * dash * edge;
	// Bend the background across the streak (a lens along it), out from the focus.
	vec2 out_dir = normalize((UV - focus) + vec2(0.0001));
	vec2 bend = out_dir * SCREEN_PIXEL_SIZE * refract_px * strength * (1.0 - across * 2.0);
	vec3 behind = textureLod(screen_tex, SCREEN_UV - bend, 0.0).rgb;
	// Thin bright core, faint dark rim just outside it.
	float rim = smoothstep(width * 2.2, width, across) - core;
	vec3 glass = mix(behind, line_color.rgb, core * max_alpha) * (1.0 - rim * rim_dark * strength);
	COLOR = vec4(glass, clamp(strength * (core + rim) * 0.9, 0.0, 1.0) * line_color.a);
}
