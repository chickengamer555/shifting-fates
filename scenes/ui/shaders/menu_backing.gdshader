// The soft backing behind the title screen's name and wishes: inside the rect, the live pan
// behind is blurred (a lower mip of the screen) and darkened towards shade_color, both by
// the TextureRect's texture alpha (a soft radial mask), so close level debris passing
// behind the text turns into a calm dark haze. Where the mask is 0 the screen shows as is.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform vec4 shade_color : source_color = vec4(0.01, 0.012, 0.03, 1.0);
// Screen mip level read where the mask is full (higher is blurrier).
uniform float blur_lod : hint_range(0.0, 6.0) = 3.5;

void fragment() {
	float mask = texture(TEXTURE, UV).a;
	vec3 behind = textureLod(screen_texture, SCREEN_UV, blur_lod * sqrt(mask)).rgb;
	COLOR = vec4(mix(behind, shade_color.rgb, mask), 1.0);
}
