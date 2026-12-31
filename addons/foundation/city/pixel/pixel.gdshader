shader_type spatial;
// One material for everything in the "Pixel art" look. See pixel.gd.
render_mode diffuse_lambert, specular_disabled;

uniform sampler2DArray patterns : filter_nearest_mipmap, repeat_enable;
uniform sampler2D palette : source_color, filter_linear, repeat_disable;
// Rooms have no lamps of their own, so indoor things keep this much of their colour in the shade.
uniform float glow = 0.0;
uniform float shine_from = 1000.0;
uniform float shine = 1.6;

varying flat vec2 look;   // pattern, palette row
varying vec4 rim;         // texels to the hard edge above, below, left and right

void vertex() {
	look = UV2;
	// Plain walls carry no edges at all; a corner of a real face is never at all three.
	rim = vec4(floor(CUSTOM0.x / 4096.0), mod(CUSTOM0.x, 4096.0), floor(CUSTOM0.y / 4096.0), mod(CUSTOM0.y, 4096.0)) * 0.5;
	if (rim.x + rim.y + rim.z == 0.0) {
		rim = vec4(1000.0);
	}
	// Mouldings are one metre long and stretched to the length of a wall; their pattern repeats instead.
	float stretch = length(MODEL_MATRIX[0].xyz) / length(MODEL_MATRIX[1].xyz);
	if (stretch > 1.5 && abs(NORMAL.x) < 0.5) {
		UV.x *= stretch;
		rim.zw *= stretch;
	}
}

void fragment() {
	vec2 cell = floor(look + 0.5);
	vec2 dot_ = texture(patterns, vec3(UV, cell.x)).rg;
	float tone = dot_.r * 255.0 / 63.0;
	// Lines thinner than a screen pixel fade instead of flickering.
	vec2 step_ = fwidth(UV) * 128.0;
	float show = clamp(1.6 - max(step_.x, step_.y) * 0.5, 0.0, 1.0);
	float light = min(rim.x, rim.z);
	float dark = min(rim.y, rim.w);
	// Edges have no outline, only one texel a step lighter above and left, and a step darker below and right.
	tone = clamp(tone + show * (step(light, 1.0) - step(dark, 1.0) * step(1.0, light)), 0.0, 4.0);
	float rows = float(textureSize(palette, 0).y);
	float x = (tone + 0.5) / 5.0;
	vec3 color = mix(textureLod(palette, vec2(x, (cell.y + 0.5) / rows), 0.0).rgb, textureLod(palette, vec2(x, (cell.x + 0.5) / rows), 0.0).rgb, dot_.g);
	vec3 tint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {   // as Godot's own material does
		tint = mix(tint / 12.92, pow((tint + 0.055) / 1.055, vec3(2.4)), step(0.04045, tint));
	}
	ALBEDO = color * tint;
	ROUGHNESS = 1.0;
	// Lamps, signs and lit windows are drawn brighter than any light makes them, so a glow effect can pick them up.
	EMISSION = ALBEDO * (glow + step(shine_from, cell.x) * dot_.g * shine);
}
