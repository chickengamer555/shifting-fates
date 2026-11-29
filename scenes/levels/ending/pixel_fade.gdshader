// The rider coming apart in the ending's white void (GDD: "Player models pixel fades away").
// Draws the surface's own colour (texture x colour), and throws away whole screen-space
// blocks of pixels as `dissolve` rises 0 -> 1: the blocks about to go burn bright first.
shader_type spatial;
render_mode cull_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform bool use_texture = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
// 0: whole, 1: gone.
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
// Size of one block, in screen pixels.
uniform float pixel_size = 7.0;
// Colour of the blocks just before they go.
uniform vec3 edge_color : source_color = vec3(1.0, 0.86, 0.55);
uniform float edge_width = 0.12;

float block_hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec4 colour = albedo;
	if (use_texture) {
		colour *= texture(albedo_texture, UV);
	}
	float h = block_hash(floor(FRAGCOORD.xy / pixel_size));
	if (h < dissolve) {
		discard;
	}
	ALBEDO = colour.rgb;
	ROUGHNESS = roughness;
	float edge = dissolve > 0.0 ? 1.0 - smoothstep(dissolve, dissolve + edge_width, h) : 0.0;
	EMISSION = edge_color * edge * 1.6;
}
