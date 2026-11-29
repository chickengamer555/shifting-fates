shader_type canvas_item;
// A digital glitch over the whole screen (GlitchLevel): blocks of the picture jump sideways,
// the colour channels tear apart, some blocks invert or crush to a few colours, scan lines
// jitter. "amount" 0 leaves the screen untouched; "seed" changes every frame.

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
// The burst's white flash (0 none, 1 all white).
uniform float flash : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.13) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float a = amount;
	// Coarse blocks and thin slices jump sideways.
	vec2 block = floor(uv * vec2(9.0, 22.0));
	float pick = hash(block);
	float jump = step(1.0 - 0.45 * a, pick) * (hash(block + 3.1) - 0.5) * 0.35 * a;
	float slice = floor(uv.y * 140.0);
	jump += step(1.0 - 0.25 * a, hash(vec2(slice, 9.0))) * (hash(vec2(slice, 2.0)) - 0.5) * 0.08;
	uv.x = fract(uv.x + jump);
	// Channels torn apart.
	float split = 0.03 * a * (0.4 + hash(vec2(slice, 5.0)));
	vec3 c;
	c.r = texture(screen, vec2(uv.x + split, uv.y)).r;
	c.g = texture(screen, uv).g;
	c.b = texture(screen, vec2(uv.x - split, uv.y + split * 0.3)).b;
	// Some blocks invert, some crush to a few levels.
	float odd = hash(block + 7.7);
	if (odd > 1.0 - 0.12 * a) {
		c = vec3(1.0) - c;
	} else if (odd > 1.0 - 0.3 * a) {
		c = floor(c * 3.0) / 3.0;
	}
	// Scan line jitter.
	c *= 1.0 - 0.25 * a * step(0.5, fract(SCREEN_UV.y * 360.0 + seed));
	c = mix(c, vec3(1.0), flash);
	COLOR = vec4(c, 1.0);
}
