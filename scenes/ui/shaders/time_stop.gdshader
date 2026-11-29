shader_type canvas_item;
// Time stopping (HospitalInterlude): the screen behind is pulled towards its centre in a
// zoom smear, its colours split and drain to a cold grey, the edges go dark. "tear" slices
// the picture sideways in bands, for the cut in and out of the hospital.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float tear : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform vec3 cold : source_color = vec3(0.62, 0.68, 0.82);

float hash(float n) {
	return fract(sin(n * 91.345 + seed * 13.17) * 47453.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// Bands torn sideways.
	float band = floor(uv.y * 24.0);
	float shove = (hash(band) - 0.5) * 0.12 * tear * step(0.55, hash(band + 7.0));
	uv.x += shove;
	vec2 to_centre = vec2(0.5) - uv;
	float split = 0.012 * strength + 0.02 * tear;
	vec3 sum = vec3(0.0);
	const int TAPS = 10;
	for (int i = 0; i < TAPS; i++) {
		float k = float(i) / float(TAPS - 1);
		vec2 p = uv + to_centre * k * 0.09 * strength;
		sum.r += texture(screen, p - to_centre * split).r;
		sum.g += texture(screen, p).g;
		sum.b += texture(screen, p + to_centre * split).b;
	}
	vec3 c = sum / float(TAPS);
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, grey * cold * 1.15, 0.8 * strength);
	float edge = length((SCREEN_UV - 0.5) * vec2(1.4, 1.0));
	c *= 1.0 - smoothstep(0.35, 0.95, edge) * 0.65 * strength;
	COLOR = vec4(c, 1.0);
}
