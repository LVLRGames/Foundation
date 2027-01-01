shader_type spatial;
// Words and logos of signs: one colour each, hard pixels, and a glow of their own at night.
render_mode diffuse_lambert, specular_disabled, shadows_disabled;

uniform sampler2D sheet : filter_nearest_mipmap, repeat_disable;
uniform float shine = 0.0;

void fragment() {
	// UV2.x is how far away it can still be read.
	if (length(VERTEX) > UV2.x || texture(sheet, UV).r < 0.45) {
		discard;
	}
	vec3 tone = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	ALBEDO = tone;
	EMISSION = tone * COLOR.a * shine;
	ROUGHNESS = 1.0;
}
