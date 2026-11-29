// The god's light as a 1994 rendered lens flare (Bryce / KPT): a long thin horizontal streak,
// a short vertical one, a pale ring round the source and (off unless ghost_strength is raised)
// a line of coloured hexagon ghosts running from the source down across the screen. Additive;
// drawn over a full-screen rect.
// Same feed as the menu's old light: rect_size, origin (px, in the rect) and breath (-1..1).
shader_type canvas_item;
render_mode blend_add;

uniform vec4 light_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform vec2 rect_size = vec2(960.0, 720.0);
// Where the light comes from, in px inside the rect (the orb's centre).
uniform vec2 origin = vec2(480.0, 90.0);
// The orb's breathing, -1..1: the flare swells and fades with it.
uniform float breath = 0.0;
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
// Streaks: horizontal reach (fraction of the rect width) and thickness (px); vertical reach.
uniform float streak_reach = 0.3;
uniform float streak_thickness = 2.6;
uniform float vertical_reach = 95.0;
// Ring radius and width (px).
uniform float ring_radius = 78.0;
uniform float ring_width = 3.0;
// Direction the ghosts run in (towards the lower left, like the mockup) and their spacing.
uniform vec2 ghost_direction = vec2(-0.48, 1.0);
uniform float ghost_scale = 1.0;
// How strongly the hexagon ghosts show. 0: none (the user did not want the specks).
uniform float ghost_strength : hint_range(0.0, 1.0) = 0.0;

// Distance to a regular hexagon of circumradius r (negative inside).
float hexagon(vec2 p, float r) {
	const vec3 k = vec3(-0.866025404, 0.5, 0.577350269);
	p = abs(p);
	p -= 2.0 * min(dot(k.xy, p), 0.0) * k.xy;
	p -= vec2(clamp(p.x, -k.z * r, k.z * r), r);
	return length(p) * sign(p.y);
}

void fragment() {
	vec2 px = UV * rect_size;
	vec2 d = px - origin;
	float swell = 1.0 + 0.18 * breath;
	float energy = intensity * swell;

	float reach = rect_size.x * streak_reach * swell;
	float h_streak = exp(-(d.y * d.y) / (streak_thickness * streak_thickness))
			* exp(-abs(d.x) / reach);
	float h_haze = exp(-(d.y * d.y) / 120.0) * exp(-abs(d.x) / (reach * 0.35)) * 0.25;
	float v_streak = exp(-(d.x * d.x) / 2.2) * exp(-abs(d.y) / (vertical_reach * swell));
	float ring = exp(-pow((length(d) - ring_radius * swell) / ring_width, 2.0)) * 0.2;
	vec3 light = light_color.rgb * (h_streak * 0.6 + h_haze + v_streak * 0.7) * energy;
	light += vec3(0.7, 0.86, 1.0) * ring * energy;

	vec2 axis = normalize(ghost_direction);
	// Distance along the axis (px), radius (px), colour and strength of each ghost.
	vec4 ghosts[4] = vec4[4](
		vec4(95.0, 15.0, 0.0, 0.0), vec4(170.0, 25.0, 0.0, 0.0),
		vec4(215.0, 9.0, 0.0, 0.0), vec4(315.0, 36.0, 0.0, 0.0));
	vec4 tints[4] = vec4[4](
		vec4(0.47, 1.0, 0.67, 0.30), vec4(1.0, 0.43, 0.82, 0.22),
		vec4(1.0, 0.75, 0.35, 0.42), vec4(0.43, 0.63, 1.0, 0.16));
	for (int i = 0; i < 4; i++) {
		vec2 centre = axis * ghosts[i].x * ghost_scale;
		float r = ghosts[i].y * ghost_scale;
		float body = 1.0 - smoothstep(-1.5, 1.0, hexagon(d - centre, r));
		light += tints[i].rgb * body * tints[i].a * energy * ghost_strength;
	}
	COLOR = vec4(light, 1.0);
}
