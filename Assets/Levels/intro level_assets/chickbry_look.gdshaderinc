// Chickbry 3D's look, written by Export to Godot: every exported surface includes it
// and shades itself with Chickbry's own light, haze, fog and sky, so the level keeps
// its look whatever sky, ambient light, fog or light colours Godot is given. The
// level's own values are on its materials: this file is the same for every level.

// Chickbry's deterministic Perlin noise (render.cpp hash3 / perlin / fbm).
// Always 0: a run-time loop bound keeps the compiler from unrolling every octave of every
// noise call (compile time; the look is the same).
uniform int cb_octave_shift = 0;
uint cb_hash3(int x, int y, int z, uint seed) {
	uint h = (seed * 0x9E3779B1u) ^ (uint(x) * 0x85EBCA77u) ^ (uint(y) * 0xC2B2AE3Du) ^ (uint(z) * 0x27D4EB2Fu);
	h ^= h >> 15u; h *= 0x2C1B3C6Du; h ^= h >> 12u; h *= 0x297A2D39u; h ^= h >> 15u;
	return h;
}
float cb_grad(uint h, float x, float y, float z) {
	// The 16-case gradient table, branch-free (same values, case for case): a switch here,
	// inlined 8 times per noise sample, made every look shader slow to compile.
	uint k = h & 15u;
	float u = k < 8u ? x : y;
	float v = k < 4u ? y : ((k == 12u || k == 14u) ? x : z);
	return ((k & 1u) == 0u ? u : -u) + ((k & 2u) == 0u ? v : -v);
}
float cb_fade(float t) { return t * t * t * (t * (t * 6.0 - 15.0) + 10.0); }
float cb_perlin(vec3 p, uint seed) {
	vec3 f = floor(p);
	int ix = int(f.x), iy = int(f.y), iz = int(f.z);
	vec3 q = p - f;
	float u = cb_fade(q.x), v = cb_fade(q.y), w = cb_fade(q.z);
	float g000 = cb_grad(cb_hash3(ix, iy, iz, seed), q.x, q.y, q.z);
	float g100 = cb_grad(cb_hash3(ix + 1, iy, iz, seed), q.x - 1.0, q.y, q.z);
	float g010 = cb_grad(cb_hash3(ix, iy + 1, iz, seed), q.x, q.y - 1.0, q.z);
	float g110 = cb_grad(cb_hash3(ix + 1, iy + 1, iz, seed), q.x - 1.0, q.y - 1.0, q.z);
	float g001 = cb_grad(cb_hash3(ix, iy, iz + 1, seed), q.x, q.y, q.z - 1.0);
	float g101 = cb_grad(cb_hash3(ix + 1, iy, iz + 1, seed), q.x - 1.0, q.y, q.z - 1.0);
	float g011 = cb_grad(cb_hash3(ix, iy + 1, iz + 1, seed), q.x, q.y - 1.0, q.z - 1.0);
	float g111 = cb_grad(cb_hash3(ix + 1, iy + 1, iz + 1, seed), q.x - 1.0, q.y - 1.0, q.z - 1.0);
	float x00 = g000 + u * (g100 - g000), x10 = g010 + u * (g110 - g010);
	float x01 = g001 + u * (g101 - g001), x11 = g011 + u * (g111 - g011);
	float y0 = x00 + v * (x10 - x00), y1 = x01 + v * (x11 - x01);
	return y0 + w * (y1 - y0);
}
float cb_fbm(vec3 p, int oct, uint seed, float gain) {
	float s = 0.0, a = 1.0, norm = 0.0;
	for (int i = 0; i < oct + cb_octave_shift; i++) {
		s += a * cb_perlin(p, seed + uint(i) * 101u);
		norm += a;
		a *= gain;
		p *= 2.03;
	}
	return 0.5 + 0.5 * s / norm * 1.6;
}
float cb_sstep(float a, float b, float x) {
	float t = clamp((x - a) / (b - a), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}
// Chickbry computes in display colour; Godot shades in linear light.
vec3 cb_linear(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }

// Sky&Fog, as Chickbry's renderer derives it
uniform int sky_mode;
uniform vec3 sky_color;
uniform vec3 horizon_color;
uniform vec3 haze_color;
uniform vec3 sun_color;
uniform vec3 ambient_color;
uniform vec3 dome_color;
uniform vec3 cloud_color;
uniform bool cumulus_on;
uniform bool stratus_on;
uniform bool sun_visible;
uniform vec3 sun_dir;
uniform vec3 zenith;
uniform vec3 peak;
uniform vec3 warm;
uniform vec3 night_col;
uniform float haze_w;
uniform float haze_rs;
uniform float hatm;
uniform float d50;
uniform float sunset_w;
uniform float night_w;
uniform float el_sun;
uniform float cl_alt;
uniform float cl_size;
uniform float cov_raw;
uniform float amp_raw;
uniform uint cl_seed;
// clouds, water and cloud planes flow once the game runs; 0 stops them
uniform float flow_speed;
uniform vec2 wind;

// the light on surfaces (render.cpp light_at): the sun or moon, ambient, shade
uniform bool CB_KEY_ON;
uniform vec3 CB_KEY_DIR;
uniform vec3 CB_KEY_COL;
uniform vec3 CB_AMBIENT;
uniform float CB_SHADOW_K;
uniform vec3 CB_SHADOW_COL;
// haze (above) and the fog layer
uniform vec3 CB_HAZE_K;
uniform float CB_FOG_K;
uniform float CB_FOG_HS;
uniform float CB_FOG_BASE;
uniform vec3 CB_FOG_COL;

// the ground plane, as reflections see it
uniform bool CB_GROUND;
uniform float CB_GROUND_Y;
uniform vec3 CB_GROUND_BASE;
uniform float CB_GROUND_DIFFUSION;
uniform float CB_GROUND_AMBIENCE;
uniform float CB_GROUND_SPECULARITY;
uniform vec3 CB_GROUND_SPEC;
uniform float CB_GROUND_REFLECTION;
uniform float CB_GROUND_METAL;
uniform float CB_GROUND_TRANSPARENCY;
uniform float CB_GROUND_IOR;
uniform bool CB_GROUND_MIRROR;
uniform uint CB_GROUND_LAYER_BIT;

// the water plane, as reflections see it
uniform bool CB_WATER;
uniform float CB_WATER_Y;
uniform vec3 CB_WATER_COLOR;
uniform float CB_WATER_REFLECT_MIN;
uniform uint CB_WATER_SEED;
uniform uint CB_DEPTH_LAYER_BIT;   // a mirror's depth camera sees only this
uniform float CB_DEPTH_RANGE;
uniform float CB_PANE_KEEP;   // glass drawn pane by pane: what each keeps of the light behind it beyond its own filter
uniform uint CB_PROBE_MASK;   // what a curved mirror's probe cameras see (chickbry_mirror_probe.gd)
uniform uint CB_WATER_LAYER_BIT;

vec3 sky_base(vec3 d, float e) {
	if (sky_mode == 0 || sky_mode == 9) return sky_color;
	vec3 sc = vec3(1.0, 1.7, 3.5) * haze_w;
	float ee = max(0.0, e);
	vec3 fch = 0.85 * exp(-ee / (1.5 * sc)) + 0.15 * exp(-ee / (6.0 * sc));
	vec3 c = mix(zenith, peak, fch);
	float g = pow(max(0.0, (1.0 + dot(d, sun_dir)) * 0.5), 5.0);
	c += sun_color * (0.55 * g);
	if (sunset_w > 0.0) c = mix(c, warm + sun_color * (0.35 * g), sunset_w);
	if (night_w > 0.0) c = mix(c, night_col, night_w);
	return c;
}

float haze_frac(float l) {
	if (d50 <= 0.0 || l <= 0.0) return 0.0;
	return 1.0 / (1.0 + pow(d50 / l, 1.5));
}

vec3 hazed(vec3 c, float l) {
	if (d50 <= 0.0 || l <= 0.0) return c;
	vec3 sc = vec3(haze_rs, 1.0, 1.15);
	vec3 o;
	for (int i = 0; i < 3; i++) {
		float f = haze_frac(l * sc[i]);
		float em = f > 0.0 ? pow(f, 1.2 * (1.0 - clamp(haze_color[i], 0.0, 1.0))) : 0.0;
		o[i] = c[i] * (1.0 - f) + haze_color[i] * em * f;
	}
	return o;
}

vec3 cloud_density(float x, float z) {
	float a = 0.0, sh = 0.0, shade = 0.0;
	if (cumulus_on) {
		float n = cb_fbm(vec3(x / cl_size, 0.37, z / cl_size), 6, cl_seed, 0.42);
		float d = cov_raw + 1.6 * amp_raw * (n - 0.5);
		a = 0.9 * cb_sstep(-0.3, 1.0, d);
		float fine = cb_fbm(vec3(x / (cl_size * 0.3), 2.7, z / (cl_size * 0.3)), 4, cl_seed + 31u, 0.5);
		shade = clamp(0.5 * clamp(d - 0.6, 0.0, 1.0) + 1.1 * (fine - 0.5) * min(1.5, 0.5 + abs(amp_raw)) + 0.3, 0.0, 1.0);
	}
	if (stratus_on) {
		float n = cb_fbm(vec3(x / (cl_size * 2.6), 1.9, z / (cl_size * 0.45)), 6, cl_seed + 77u, 0.6);
		float d = cov_raw + 1.6 * amp_raw * (n - 0.5);
		float b = (cumulus_on ? 0.55 : 0.7) * cb_sstep(-0.2, 1.0, d);
		sh = b / max(1e-6, a + b);
		a = a + b * (1.0 - a);
	}
	return vec3(a, sh, shade);
}

// the sky toward d (Chickbry coordinates) in display colour; clouds seen from `from`, `drift`
// Chickbry units moved by the wind
vec3 cb_sky(vec3 d, vec3 from, vec2 drift) {
	float e = degrees(asin(clamp(d.y, -1.0, 1.0)));
	vec3 c;
	if (e >= 0.0) {
		c = sky_base(d, e);
		float sine = max(d.y, 1e-6);
		if ((cumulus_on || stratus_on) && d.y > 1e-4) {
			float t = cl_alt / sine;
			vec3 den = cloud_density(from.x + d.x * t + drift.x, from.z + d.z * t + drift.y);
			float a = den.x * cb_sstep(0.0, 4.0, e);
			if (a > 0.0) {
				float dl = el_sun >= 0.0 ? 0.3 + 0.7 * sin(radians(min(90.0, el_sun + 10.0))) : 0.45;
				vec3 L = sun_color * dl + ambient_color * 0.3 + dome_color * 0.15;
				vec3 cuc = (cloud_color * 0.75 + vec3(0.25)) * L * (1.2 - 0.6 * den.z);
				vec3 stc = (sun_color * (0.8 * dl) + dome_color * 0.4 + cloud_color * 0.1) * (1.0 - 0.6 * night_w);
				stc = mix(stc, horizon_color, 0.85 * exp(-e / 8.0));
				c = mix(c, mix(cuc, stc, den.y), a);
			}
		}
		c = hazed(c, hatm / sine);
	} else {
		c = mix(haze_color, ambient_color * 0.35, cb_sstep(0.0, -25.0, e));
	}
	if (sun_visible && sky_mode != 0) {
		float ang = degrees(acos(clamp(dot(d, sun_dir), -1.0, 1.0)));
		if (ang < 0.9) c += sun_color * (2.0 * cb_sstep(0.9, 0.7, ang));
		c += sun_color * (0.5 * exp(-ang / 1.8));
	}
	return c;
}

// fragment() fills these; light() reads them
varying vec3 cb_lit;       // the finished colour, sunlit (linear)
varying vec3 cb_dark;      // the same in the sun's full shadow (linear)
varying vec3 cb_lamp;      // what a lamp placed in Godot lights (linear albedo)

vec3 cb_world(vec3 v) { return vec3(v.x, v.y, -v.z); }

// The sky Godot really draws (chickbry_sky_capture.gd renders it into six faces, in the game
// and the editor): what reflections see, so they show the user's own sky if they swap it.
// Until the first capture, Chickbry's sky.
uniform bool cb_sky_live = false;
uniform sampler2D cb_sky_f0 : filter_linear, repeat_disable;   // +X, -X, +Y, -Y, +Z, -Z (Godot axes)
uniform sampler2D cb_sky_f1 : filter_linear, repeat_disable;
uniform sampler2D cb_sky_f2 : filter_linear, repeat_disable;
uniform sampler2D cb_sky_f3 : filter_linear, repeat_disable;
uniform sampler2D cb_sky_f4 : filter_linear, repeat_disable;
uniform sampler2D cb_sky_f5 : filter_linear, repeat_disable;
// which of six 90-degree cameras (+X, -X, +Y, -Y, +Z, -Z, Godot axes, as the capture scripts
// place them) sees direction g (Godot coordinates), and where in its picture
int cb_cube_face(vec3 g, out vec2 uv) {
	vec3 a = abs(g);
	int f = a.x >= a.y && a.x >= a.z ? (g.x > 0.0 ? 0 : 1) : a.y >= a.z ? (g.y > 0.0 ? 2 : 3) : (g.z > 0.0 ? 4 : 5);
	vec3 fwd = f == 0 ? vec3(1.0, 0.0, 0.0) : f == 1 ? vec3(-1.0, 0.0, 0.0) : f == 2 ? vec3(0.0, 1.0, 0.0)
			: f == 3 ? vec3(0.0, -1.0, 0.0) : f == 4 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 0.0, -1.0);
	vec3 up = f == 2 ? vec3(0.0, 0.0, -1.0) : f == 3 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec3 z = -fwd, x = normalize(cross(up, z)), y = cross(z, x);   // Basis.looking_at(fwd, up)
	float k = dot(g, fwd);
	uv = clamp(vec2(0.5 + 0.5 * dot(g, x) / k, 0.5 - 0.5 * dot(g, y) / k), vec2(0.0), vec2(1.0));
	return f;
}
vec3 cb_sky_seen(vec3 r, vec3 eye, vec2 drift) {   // r in Chickbry coordinates
	// until the first capture (3 frames): the sky's gradient, no clouds. The cloud sky here put
	// every reflecting shader's compile at many seconds on a fresh PC (mirror 30 s, now 4 s)
	if (!cb_sky_live) return sky_base(r, degrees(asin(clamp(r.y, -1.0, 1.0))));
	vec2 uv;
	int f = cb_cube_face(normalize(cb_world(r)), uv);
	if (f == 0) return texture(cb_sky_f0, uv).rgb;
	if (f == 1) return texture(cb_sky_f1, uv).rgb;
	if (f == 2) return texture(cb_sky_f2, uv).rgb;
	if (f == 3) return texture(cb_sky_f3, uv).rgb;
	if (f == 4) return texture(cb_sky_f4, uv).rgb;
	return texture(cb_sky_f5, uv).rgb;
}

// a camera whose picture shows no sky (a mirror's, a curved mirror's probe): the shader draws it
bool cb_clear_cam(uint layers) {
	return (CB_GROUND_MIRROR && (layers & CB_GROUND_LAYER_BIT) == 0u) || (CB_WATER && (layers & CB_WATER_LAYER_BIT) == 0u)
			|| layers == CB_PROBE_MASK;
}

// Chickbry's own light on a surface: the sun (or moon) and the ambient; in_shadow is the
// sun's full shadow (Sky&Fog's shadow amount, the ambient tinted by the shadow colour)
vec3 cb_light(vec3 base, vec3 n, vec3 d, float diffusion, float ambience, float specularity, vec3 spec_col, float shininess, bool in_shadow) {
	float ndl = dot(n, CB_KEY_DIR);
	vec3 diff = vec3(0.0), spec = vec3(0.0);
	float sh = 0.0;
	if (CB_KEY_ON && ndl > 0.0) {
		sh = in_shadow ? CB_SHADOW_K : 0.0;
		diff = CB_KEY_COL * (ndl * (1.0 - sh));
		vec3 h = normalize(CB_KEY_DIR - d);
		spec = CB_KEY_COL * (pow(max(0.0, dot(n, h)), shininess) * (1.0 - sh));
	} else if (ndl <= 0.0) {
		sh = CB_SHADOW_K * 0.5;
	}
	vec3 amb = CB_AMBIENT * mix(vec3(1.0), CB_SHADOW_COL, sh);
	return base * (diff * diffusion + amb * ambience) + spec_col * spec * specularity;
}

// haze and fog over the path from o along d (unit) for t
vec3 cb_atmosphere(vec3 c, vec3 o, vec3 d, float t) {
	if (sky_mode == 3 || sky_mode == 5) {
		vec3 f = vec3(1.0) - exp(-CB_HAZE_K * t);
		c = mix(c, mix(peak, night_col, night_w), f);
	}
	c = hazed(c, t);
	if (CB_FOG_K <= 0.0) return c;
	float dy = d.y, I = 0.0;
	if (CB_FOG_BASE != 0.0) {   // a layer from the base altitude up, clear below it
		float s0 = 0.0, s1 = t;
		if (abs(dy) < 1e-6) {
			if (o.y >= CB_FOG_BASE) I = exp(-(o.y - CB_FOG_BASE) / CB_FOG_HS) * min(t, 1e7);
		} else {
			float sb = (CB_FOG_BASE - o.y) / dy;
			if (dy > 0.0) s0 = max(0.0, sb);
			else s1 = o.y >= CB_FOG_BASE ? min(t, sb) : -1.0;
			if (s1 > s0) {
				float ya = o.y + dy * s0 - CB_FOG_BASE, yb = o.y + dy * s1 - CB_FOG_BASE;
				I = max(0.0, CB_FOG_HS / dy * (exp(-ya / CB_FOG_HS) - exp(-yb / CB_FOG_HS)));
			}
		}
	} else {
		float y0 = max(0.0, o.y);
		if (abs(dy) < 1e-6) I = exp(-y0 / CB_FOG_HS) * min(t, 1e7);
		else {
			float y1 = max(0.0, o.y + dy * t);
			I = CB_FOG_HS / dy * (exp(-y0 / CB_FOG_HS) - exp(-y1 / CB_FOG_HS));
			if (I < 0.0) I = exp(-y0 / CB_FOG_HS) * t;
		}
	}
	return mix(c, CB_FOG_COL, 1.0 - exp(-CB_FOG_K * I));
}

// what a mirror tints its reflection to (render.cpp trace()): a metal keeps its own hue
vec3 cb_mirror_tint(vec3 rc, vec3 base, float metal) {
	vec3 seen = rc * mix(vec3(1.0), base, 0.3 + 0.7 * metal);
	if (metal > 0.0) seen = mix(seen, base * (dot(rc, vec3(0.299, 0.587, 0.114)) * 1.2), 0.6 * metal);
	return seen;
}

// the water's ripple height field (render.cpp water(); the water shader's ripple())
float cb_water_ripple(float x, float z) {
	float tt = TIME * flow_speed;
	return cb_fbm(vec3(x * 0.08 + tt * 0.35, 0.5 + tt * 0.6, z * 0.08 + tt * 0.2), 4, CB_WATER_SEED, 0.5);
}

// what a reflected ray from p along r sees: the ground (lit, reflecting the sky) or the sky
vec3 cb_seen(vec3 p, vec3 r, vec3 eye, vec2 drift) {
	// water above the ground is met first (render.cpp water(): its rippled normal, as the
	// water's own shader ripples it, so a mirror metal standing in a pool shows the ripples)
	if (CB_WATER && r.y < -1e-4 && p.y > CB_WATER_Y && (!CB_GROUND || CB_WATER_Y >= CB_GROUND_Y)) {
		float t = (p.y - CB_WATER_Y) / -r.y;
		vec3 q = p + r * t;
		vec3 up = vec3(0.0, 1.0, 0.0);
		float amp = 2.0 / (1.0 + t / 120.0);
		float c0 = cb_water_ripple(q.x, q.z);
		float gx = (cb_water_ripple(q.x + 0.5, q.z) - c0) / 0.5, gz = (cb_water_ripple(q.x, q.z + 0.5) - c0) / 0.5;
		vec3 rn = normalize(vec3(-gx * amp, 1.0, -gz * amp));
		float F = max(0.12 + 0.88 * pow(1.0 - max(0.0, -dot(r, rn)), 5.0), CB_WATER_REFLECT_MIN);
		vec3 rr = reflect(r, rn);
		rr.y = max(rr.y, 0.002);
		vec3 body = cb_light(CB_WATER_COLOR, up, r, 0.6, 0.35, 0.9, vec3(1.0), 200.0, false);
		return cb_atmosphere(mix(body, cb_sky_seen(normalize(rr), eye, drift), F), p, r, t);
	}
	if (CB_GROUND && r.y < -1e-4 && p.y > CB_GROUND_Y) {
		float t = (p.y - CB_GROUND_Y) / -r.y;
		vec3 g = cb_light(CB_GROUND_BASE, vec3(0.0, 1.0, 0.0), r, CB_GROUND_DIFFUSION, CB_GROUND_AMBIENCE,
				CB_GROUND_SPECULARITY, CB_GROUND_SPEC, 40.0, false);
		if (CB_GROUND_REFLECTION > 0.0)
			g = mix(g, cb_mirror_tint(cb_sky_seen(reflect(r, vec3(0.0, 1.0, 0.0)), eye, drift), CB_GROUND_BASE, CB_GROUND_METAL), CB_GROUND_REFLECTION);
		if (CB_GROUND_TRANSPARENCY > 0.0) {   // glass ground: what is under it, bent and filtered
			vec3 under = refract(r, vec3(0.0, 1.0, 0.0), 1.0 / CB_GROUND_IOR);
			vec3 tc = cb_sky_seen(dot(under, under) > 1e-6 ? normalize(under) : reflect(r, vec3(0.0, 1.0, 0.0)), eye, drift);
			float rw = CB_GROUND_REFLECTION, tw = CB_GROUND_TRANSPARENCY;
			if (rw + tw > 1.0) { rw /= rw + tw; tw = 1.0 - rw; }
			g = g * (1.0 - tw) + tc * mix(vec3(1.0), CB_GROUND_BASE, 0.6) * tw;
		}
		return cb_atmosphere(g, p, r, t);
	}
	return cb_sky_seen(r, eye, drift);
}

// A planar mirror's reflection (water, a mirror floor): its camera's picture (uv0, unbent) shows
// the objects above the plane over a clear sky. A ripple bends a reflected ray by `off` on screen
// for something far away (the sky: drawn here, exactly, along r) but hardly at all for an object
// standing in the plane, so objects are read only a little way over: they stay under themselves.
// How far over: a reflected thing h behind the plane shifts by off * h / (D + h) at D from the eye;
// h from the mirror's depth picture (chickbry_mirror_floor.gd), CB_MIRROR_NEAR until it has one.
const float CB_MIRROR_NEAR = 8.0;
vec3 cb_mirror_read(sampler2D mirror, sampler2D depth, vec2 uv0, vec2 off, vec3 q, vec3 r, vec3 eye, vec2 drift) {
	vec3 seen = cb_seen(q, r, eye, drift);   // once: the same either way, half the code to compile
	float D = length(q - eye);
	vec4 dd = texture(depth, uv0);
	float h = dd.a > 0.01 ? dd.r / dd.a * CB_DEPTH_RANGE : CB_MIRROR_NEAR;
	vec2 uv = uv0 + off * (h / (D + h));
	if (all(greaterThan(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) {
		vec4 m = texture(mirror, uv);
		if (m.a > 0.01) return mix(seen, m.rgb / m.a, m.a);
	}
	return seen;
}

// light(): Godot's directional light only casts the sun's shadow (Chickbry's own sun is in
// cb_lit); lamps placed in the game light the surface as Godot's Lambert would
vec3 cb_light_pass(bool directional, float att, vec3 light_col, float nl, vec3 lit, vec3 dark, vec3 lamp) {
	if (directional) return CB_SHADOW_K > 0.0 ? (dark - lit) * clamp((1.0 - att) / CB_SHADOW_K, 0.0, 1.0) : vec3(0.0);
	return lamp * light_col * (max(nl, 0.0) * att / PI);
}
