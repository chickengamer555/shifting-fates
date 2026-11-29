// A hospital's suspended ceiling: off-white acoustic tiles with speckles in a grey grid.
shader_type spatial;

uniform vec3 tile_color : source_color = vec3(0.86, 0.87, 0.84);
uniform vec3 grid_color : source_color = vec3(0.55, 0.57, 0.56);
// Tiles per metre (0.6 m tiles).
uniform float tiles_per_metre = 1.6667;
uniform float grid_width = 0.035;

float speck(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec2 tile = world * tiles_per_metre;
	vec2 cell = fract(tile);
	float grid = 1.0 - step(grid_width, cell.x) * step(grid_width, cell.y);
	float dots = step(0.82, speck(floor(world * 90.0))) * 0.08;
	ALBEDO = mix(tile_color - dots, grid_color, grid);
	ROUGHNESS = 0.95;
}
