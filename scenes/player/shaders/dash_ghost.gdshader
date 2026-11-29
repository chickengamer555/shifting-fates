shader_type spatial;
// Chrome Halo afterimage of the rider left along a dash: a fake 1994 chrome reflection
// (sky-blue top, dark horizon line, tan earth, white glints) read from the reflected view
// ray, a bright rim, and see-through in the middle so it reads as a ghost, not a body.
render_mode unshaded, cull_back, depth_draw_never, blend_mix, shadows_disabled;

// 1 when the ghost is spawned, falling to 0 as it fades.
instance uniform float life : hint_range(0.0, 1.0) = 1.0;
uniform vec4 sky_top : source_color = vec4(0.42, 0.68, 1.0, 1.0);
uniform vec4 sky_low : source_color = vec4(0.86, 0.93, 1.0, 1.0);
uniform vec4 horizon : source_color = vec4(0.10, 0.09, 0.14, 1.0);
uniform vec4 earth_high : source_color = vec4(0.80, 0.62, 0.40, 1.0);
uniform vec4 earth_low : source_color = vec4(0.30, 0.19, 0.11, 1.0);
uniform vec4 rim_color : source_color = vec4(0.80, 0.94, 1.0, 1.0);
uniform float rim_power = 1.6;
uniform float core_alpha = 0.42;
uniform float rim_alpha = 1.0;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	vec3 r = reflect(-v, n);
	// The reflected ray's height in the world picks the chrome band.
	float y = (INV_VIEW_MATRIX * vec4(r, 0.0)).y;
	vec3 chrome;
	if (y > 0.0) {
		chrome = mix(sky_low.rgb, sky_top.rgb, smoothstep(0.0, 0.7, y));
	} else {
		chrome = mix(earth_high.rgb, earth_low.rgb, smoothstep(0.0, 0.6, -y));
	}
	chrome = mix(horizon.rgb, chrome, smoothstep(0.0, 0.07, abs(y)));
	// A hot glint where the reflection looks almost straight up.
	chrome += vec3(1.0) * smoothstep(0.82, 0.97, y);
	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), rim_power);
	ALBEDO = mix(chrome, rim_color.rgb, fres * 0.8) * 1.15;
	ALPHA = clamp(mix(core_alpha, rim_alpha, fres), 0.0, 1.0) * life;
}
