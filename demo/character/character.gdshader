shader_type spatial;
// The player's character: matt, with the hard pixels of the city. Goes away dot by dot when the camera comes close.
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D picture : source_color, filter_nearest_mipmap, repeat_disable;
uniform float shown = 1.0;

void fragment() {
	vec4 dot_ = texture(picture, UV);
	const float STEPS[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	ivec2 cell = ivec2(FRAGCOORD.xy) & ivec2(3);
	if (dot_.a < 0.5 || (!IN_SHADOW_PASS && shown < (STEPS[cell.y * 4 + cell.x] + 0.5) / 16.0)) {
		discard;
	}
	ALBEDO = dot_.rgb;
}
