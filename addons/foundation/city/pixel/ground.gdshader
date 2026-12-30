shader_type spatial;
// Terrain and roads: their own vertex colours, broken up by a pixel pattern laid over the map.
render_mode diffuse_lambert, specular_disabled;

uniform sampler2DArray patterns : filter_nearest_mipmap, repeat_enable;
uniform float grass = 37.0;
uniform float bare = 22.0;
uniform bool one_pattern = false;
// Replaces the vertex colours when it is not transparent.
uniform vec4 dye : source_color = vec4(0.0);

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz * 0.5;
}

void fragment() {
	float layer = !one_pattern && COLOR.g > COLOR.r ? grass : bare;
	vec2 cell = texture(patterns, vec3(at, layer)).rg;
	float tone = cell.r * 255.0 / 63.0 - 2.0;
	// Shade towards violet, light towards yellow, like the palettes.
	vec3 color = mix(COLOR.rgb, dye.rgb, dye.a) * (tone < 0.0 ? mix(vec3(1.0), vec3(0.5, 0.46, 0.62), -tone * 0.6) : mix(vec3(1.0), vec3(1.5, 1.45, 1.1), tone * 0.6));
	ALBEDO = mix(color, vec3(0.87, 0.74, 0.16), cell.g);
	ROUGHNESS = 1.0;
}
