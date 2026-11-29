// The combo meter, the zone bar and the orb (scripts/ui/zone_hud.gd), in the Chrome Halo look:
// a chrome capsule (the sky-over-earth chrome ramp across the tube) around a dark groove that
// fills with molten gold from one end, a sheen running through it. "orb" turns the capsule
// into a chrome ball: sphere shading, a hot highlight, the gold glowing through it.
// The rect is the capsule plus "pad" px all round for the glow.
shader_type canvas_item;

// Chrome ramp (ChromeKit SKY_STOPS) and gold ramp (GOLD_STOPS).
uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform sampler2D gold : source_color, filter_linear, repeat_disable;
// The rect's size in px, the glow pad and the chrome rim width.
uniform vec2 size = vec2(40.0, 300.0);
uniform float pad = 18.0;
uniform float rim = 6.0;
// 0..1 filled; true fills left to right, false bottom to top.
uniform float fill = 0.0;
uniform bool horizontal = false;
// 0..1: glow strength (near full / in the zone); 0..1 orb-ness; 0..1 white-hot flash.
uniform float glow = 0.0;
uniform float orb = 0.0;
uniform float flash = 0.0;
// How many segments the groove is cut into (ticks between them).
uniform float segments = 4.0;
uniform vec4 glow_color : source_color = vec4(1.0, 0.78, 0.35, 1.0);
uniform vec4 groove_color : source_color = vec4(0.05, 0.078, 0.125, 1.0);

float capsule(vec2 p, vec2 half_size) {
	float r = min(half_size.x, half_size.y);
	vec2 q = abs(p) - half_size + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = UV * size - size * 0.5;
	vec2 half_size = size * 0.5 - vec2(pad);
	float d = capsule(p, half_size);
	float aa = 1.0;
	// Across the tube (0..1) and along it (0 = empty end, 1 = full end).
	float across = horizontal ? (p.y / half_size.y) * 0.5 + 0.5 : (p.x / half_size.x) * 0.5 + 0.5;
	float along = horizontal ? (p.x / half_size.x) * 0.5 + 0.5 : 0.5 - (p.y / half_size.y) * 0.5;
	// Chrome tube: the ramp across it, so the sky band runs down one side.
	vec3 chrome = texture(ramp, vec2(clamp(across * 0.92 + 0.04, 0.0, 1.0), 0.5)).rgb;
	float edge_light = smoothstep(-rim, 0.0, d) * (1.0 - smoothstep(-1.5, 0.0, d));
	chrome = mix(chrome, vec3(1.0), edge_light * 0.35);
	// Groove inside the rim.
	float inner = d + rim;
	vec3 col = chrome;
	if (inner < 0.0) {
		vec3 groove = groove_color.rgb * (0.7 + 0.5 * (1.0 - across));
		float sheen = 0.5 + 0.5 * sin(along * 26.0 - TIME * 7.0);
		vec3 molten = texture(gold, vec2(clamp(across, 0.0, 1.0), 0.5)).rgb;
		molten *= 0.85 + 0.35 * sheen * smoothstep(0.0, 0.3, fill);
		float filled = 1.0 - smoothstep(fill - 0.004, fill + 0.004, along);
		float lip = smoothstep(0.02, 0.0, abs(along - fill)) * step(0.001, fill);
		col = mix(groove, molten, filled);
		col += vec3(1.0, 0.95, 0.8) * lip * 0.9;
		// A tick between segments.
		float seg = max(segments, 1.0);
		float tick = (1.0 - smoothstep(0.0, 1.6 / max(size.x, size.y), abs(fract(along * seg + 0.5) - 0.5) / seg)) * step(1.5, seg);
		col = mix(col, vec3(0.06, 0.05, 0.04), tick * 0.85);
		// Inner shadow under the rim.
		col *= 0.6 + 0.4 * smoothstep(0.0, 4.0, -inner);
	}
	// The orb: a chrome ball, gold-hot inside.
	vec2 n = p / max(min(half_size.x, half_size.y), 1.0);
	float r2 = dot(n, n);
	vec3 normal = vec3(n, sqrt(max(1.0 - r2, 0.0)));
	vec3 ball = texture(ramp, vec2(clamp(0.5 - normal.y * 0.48 + normal.x * 0.05, 0.0, 1.0), 0.5)).rgb;
	ball = mix(ball, texture(gold, vec2(clamp(0.5 + normal.y * 0.4, 0.0, 1.0), 0.5)).rgb, fill * 0.55);
	float spec = pow(max(dot(normal, normalize(vec3(-0.45, -0.55, 0.7))), 0.0), 24.0);
	ball += vec3(spec) * 1.2;
	ball *= 0.55 + 0.45 * normal.z;
	col = mix(col, ball, orb);
	col = mix(col, vec3(1.0, 0.97, 0.88), flash);
	float body = 1.0 - smoothstep(-aa, aa, d);
	// Dark outline, then the glow outside.
	float outline = (1.0 - smoothstep(0.0, 2.0, d)) * (1.0 - body);
	float halo = exp(-max(d, 0.0) / (pad * 0.35)) * glow * (1.0 - body);
	vec3 out_col = col * body + vec3(0.1, 0.063, 0.03) * outline;
	float alpha = body + outline * 0.9;
	out_col += glow_color.rgb * halo;
	alpha = max(alpha, halo * glow_color.a);
	COLOR = vec4(out_col / max(alpha, 0.001), clamp(alpha, 0.0, 1.0) * COLOR.a);
}
