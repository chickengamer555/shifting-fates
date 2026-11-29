// A god as a 1994 rendered lens flare (the Chrome Halo look): a hot white core, a tinted
// glow, a thin horizontal streak and a short vertical one, a pale ring and a flicker. Drawn
// over the whole rect of a GodOrb; the light sits at the rect's centre. The script feeds
// intensity (how bright, already including the breathing pulse) and speak (0 calm, 1 talking).

shader_type canvas_item;

uniform vec4 tint : source_color = vec4(1.0, 0.98, 0.92, 1.0);
// Overall brightness, roughly 0..1.5. Zero draws nothing.
uniform float intensity = 0.6;
// 0 = calm, 1 = speaking: faster flicker, longer streaks.
uniform float speak = 0.0;
// Per-orb offset so neighbouring orbs never flicker in step.
uniform float seed = 0.0;
// Core radius as a fraction of the half-size of the rect.
uniform float core_radius = 0.075;
// Inner glow hugging the core (exponential) and the wide, faint haze (gaussian).
uniform float glow_falloff = 7.0;
uniform float glow_strength = 0.9;
uniform float haze_falloff = 6.0;
uniform float haze_strength = 0.35;
// Streak thickness (fraction of the half-size) and strengths; ring radius and strength.
uniform float streak_thickness = 0.022;
uniform float streak_strength = 0.9;
uniform float vertical_strength = 0.55;
uniform float ring_radius = 0.5;
uniform float ring_strength = 0.16;

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

float noise(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float t = TIME + seed * 17.0;
	float flicker = 1.0 + (noise(t * mix(2.5, 8.0, speak)) - 0.5) * mix(0.06, 0.14, speak);
	float energy = max(intensity, 0.0) * flicker;
	float core_r = core_radius * (0.8 + 0.35 * energy);
	float core = 1.0 - smoothstep(core_r * 0.45, core_r * 1.3, d);
	float glow = exp(-d * glow_falloff / (0.6 + 0.4 * energy)) * glow_strength;
	float haze = exp(-d * d * haze_falloff) * haze_strength;
	float th = streak_thickness * (0.8 + 0.4 * energy);
	float h_streak = exp(-(p.y * p.y) / (th * th)) * (1.0 - smoothstep(0.0, 1.0, abs(p.x)))
		* streak_strength * (0.7 + 0.5 * speak);
	float v_streak = exp(-(p.x * p.x) / (th * th * 0.4)) * (1.0 - smoothstep(0.0, 0.7, abs(p.y)))
		* vertical_strength;
	float ring = exp(-pow((d - ring_radius) / 0.025, 2.0)) * ring_strength;
	float edge = 1.0 - smoothstep(0.55, 1.0, d);
	float light = (glow + haze + ring) * energy * edge + (h_streak + v_streak) * energy;
	vec3 col = mix(tint.rgb, vec3(1.0), clamp(core * 0.85 + glow * 0.25 + h_streak * 0.4, 0.0, 1.0));
	col = mix(col, vec3(0.75, 0.88, 1.0), ring / max(light, 0.001) * 0.5 * energy);
	float alpha = clamp(core * min(energy * 1.8, 1.0) + light, 0.0, 1.0);
	COLOR = vec4(col, alpha * tint.a);
}
