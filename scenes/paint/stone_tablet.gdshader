// The paint screen's panel as a slab of the level it opens in: mottled stone in that
// level's colours (strata for the sandstone levels, glowing haze motes for the intro's red
// sky), a carved bevel and an inlay in the level's accent colour, drawn in coarse pixels
// with a few colour steps, like the levels' lo-fi render.
shader_type canvas_item;

// Size of the panel in pixels (set by the panel when it is resized).
uniform vec2 rect_size = vec2(240.0, 640.0);
// Screen pixels per lo-fi pixel.
uniform float pixel = 3.0;
uniform vec4 stone_light : source_color = vec4(0.47, 0.37, 0.27, 1.0);
uniform vec4 stone_dark : source_color = vec4(0.15, 0.11, 0.08, 1.0);
uniform vec4 gold : source_color = vec4(0.95, 0.76, 0.38, 1.0);
// How strongly the stone shows strata (sandstone) and how many glowing motes float in it.
uniform float strata_amount = 0.3;
uniform float motes = 0.0;
uniform vec4 mote_color : source_color = vec4(1.0, 0.3, 0.55, 1.0);
// Width of the carved rim and the gold inlay inside it (pixels).
uniform float rim = 7.0;
uniform float inlay = 2.0;
// How much darker the middle of the slab is than its rim (keeps the writing readable).
uniform float inner_shade = 0.62;
// Colour steps per channel.
uniform float steps = 20.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += amp * value_noise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return sum;
}

// 4x4 ordered dither threshold, 0..1.
float bayer(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int index = x + y * 4;
	const float table[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
			3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return table[index] / 16.0;
}

void fragment() {
	vec2 cell = floor(UV * rect_size / pixel);
	vec2 at = cell * pixel;
	// Sandstone: mottled fbm, bent strata running across the slab, a few dark grains.
	float mottle = fbm(at * 0.018);
	float strata = 0.5 + 0.5 * sin(at.y * 0.075 + mottle * 7.0 + fbm(at * 0.006) * 4.0);
	float grain = step(0.965, hash(cell));
	float tone = clamp(mottle * 0.85 + strata * strata_amount - grain * 0.25, 0.0, 1.0);
	vec3 colour = mix(stone_dark.rgb, stone_light.rgb, tone);
	// Haze motes: soft glowing dots, one in some cells of a coarse grid.
	if (motes > 0.0) {
		vec2 grid = at / 46.0;
		vec2 home = floor(grid);
		float glow = 0.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 near = home + vec2(float(x), float(y));
				if (hash(near * 1.7) > 0.45) {
					continue;
				}
				vec2 spot = near + vec2(hash(near), hash(near + 9.1));
				float d = length(grid - spot) * 46.0;
				glow += exp(-d * d / (2.0 * 36.0)) * (0.5 + 0.5 * hash(near + 3.3));
			}
		}
		colour = mix(colour, mote_color.rgb, clamp(glow * motes, 0.0, 0.85));
	}
	// Distance to the slab's edge, and which way the edge faces (for the bevel's light).
	float left = at.x;
	float top = at.y;
	float right = rect_size.x - at.x - pixel;
	float bottom = rect_size.y - at.y - pixel;
	float edge = min(min(left, right), min(top, bottom));
	if (edge < rim) {
		// Carved rim: lit from the top left, in shadow at the bottom right.
		float lit = (min(left, top) <= min(right, bottom)) ? 1.18 : 0.6;
		colour *= lit;
	} else if (edge < rim + inlay + pixel) {
		colour = gold.rgb * (0.8 + 0.35 * fbm(at * 0.05));
	} else {
		// Sunk face of the slab: darker towards the middle so the writing reads.
		vec2 centre = abs(UV - 0.5) * 2.0;
		float sink = mix(inner_shade, 0.85, smoothstep(0.55, 1.0, max(centre.x, centre.y)));
		colour *= sink;
	}
	// Lo-fi colour steps with an ordered dither.
	colour = floor(colour * steps + bayer(cell)) / steps;
	COLOR = vec4(colour, 1.0);
}
