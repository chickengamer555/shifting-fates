// A hospital bed curtain: pale cloth in soft folds.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 cloth_color : source_color = vec3(0.56, 0.72, 0.71);
uniform float folds = 9.0;
uniform float depth = 0.06;

void vertex() {
	VERTEX.z += sin(VERTEX.x * folds) * depth;
}

void fragment() {
	float shade = 0.78 + 0.22 * sin(UV.x * folds * 3.0);
	ALBEDO = cloth_color * shade;
	ROUGHNESS = 1.0;
}
