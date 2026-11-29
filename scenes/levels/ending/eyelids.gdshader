// Eyelids over the whole screen (GDD ending: "Scene wipes like eyes opening up to a hospital
// roof ... still very blurry", then "Eyes close fade"). `open` 0 is shut (all dark); about 1
// is a sleepy almond of view with dark corners; 2 and above no lids are drawn. `blur` smears
// what is seen through them (eyes not yet focused), with a faint double image.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float open : hint_range(0.0, 2.5) = 0.0;
// Width of the lids' soft edge (fraction of the screen height).
uniform float softness = 0.09;
// Light coming through shut eyelids is a dark warm red, not pure black.
uniform vec3 lid_color : source_color = vec3(0.07, 0.012, 0.01);
uniform vec3 lid_edge_color : source_color = vec3(0.22, 0.04, 0.03);
// 0 sharp; 1 very blurry.
uniform float blur : hint_range(0.0, 1.0) = 0.0;
// How far apart the double image is (fraction of the screen width) at full blur.
uniform float double_vision = 0.025;

// A soft disc of samples (golden-angle spiral), no mipmaps needed (Compatibility has none).
vec3 smeared(vec2 uv, float radius) {
	vec3 sum = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 24; i++) {
		float r = sqrt((float(i) + 0.5) / 24.0);
		float angle = float(i) * 2.39996;
		vec2 offset = vec2(cos(angle), sin(angle)) * r * radius * vec2(0.5625, 1.0);
		float weight = 1.0 - r * 0.6;
		sum += texture(screen, uv + offset).rgb * weight;
		total += weight;
	}
	return sum / total;
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float curve = 1.0 - x * x * 0.55;
	float half_height = open * 0.62 * curve;
	float d = abs(UV.y - 0.5);
	float soft = softness * (0.4 + open);
	float lid = smoothstep(half_height - soft, half_height + soft * 0.5, d);
	vec3 lids = mix(lid_edge_color, lid_color, smoothstep(half_height, half_height + soft * 2.0, d));
	if (blur > 0.0) {
		float radius = blur * 0.045;
		vec2 ghost = vec2(double_vision * blur, 0.0);
		vec3 seen = mix(smeared(SCREEN_UV, radius), smeared(SCREEN_UV + ghost, radius), 0.35);
		COLOR = vec4(mix(seen, lids, lid), 1.0);
	} else {
		COLOR = vec4(lids, lid);
	}
}
