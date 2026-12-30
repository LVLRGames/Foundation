shader_type spatial;
// Terrain and roads: a pixel pattern laid over the map, in the palette colour nearest to their own vertex colour.
render_mode diffuse_lambert, specular_disabled;

uniform sampler2DArray patterns : filter_nearest_mipmap, repeat_enable;
uniform sampler2D palette : source_color, filter_nearest, repeat_disable;
// Number of the nearest of the 64 colours, as 32 slices of blue side by side.
uniform sampler2D nearest : filter_nearest, repeat_disable;
uniform float first_row = 0.0;
uniform float grass = 0.0;
uniform float bare = 0.0;
uniform bool one_pattern = false;
// Replaces the vertex colours when it is not transparent.
uniform vec4 dye = vec4(0.0);

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz * 0.5;
}

void fragment() {
	float layer = !one_pattern && COLOR.g > COLOR.r ? grass : bare;
	vec2 cell = texture(patterns, vec3(at, layer)).rg;
	float tone = clamp(cell.r * 255.0 / 63.0, 0.0, 4.0);
	// The pattern decides which colour wins where two kinds of ground meet, so the border is made of pixels.
	ivec3 want = ivec3(clamp(mix(COLOR.rgb, dye.rgb, dye.a) + (tone - 2.0) * 0.02, 0.0, 1.0) * 31.0 + 0.5);
	float row = first_row + floor(texelFetch(nearest, ivec2(want.b * 32 + want.r, want.g), 0).r * 255.0 + 0.5);
	vec2 spot = vec2((tone + 0.5) / 5.0, (mix(row, layer, step(0.5, cell.g)) + 0.5) / float(textureSize(palette, 0).y));
	ALBEDO = textureLod(palette, spot, 0.0).rgb;
	ROUGHNESS = 1.0;
}
