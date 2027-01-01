shader_type spatial;
// One material for everything in the "Pixel art" look. See pixel.gd.
render_mode diffuse_lambert, specular_disabled;

#ifdef GLASS
// Out of doors glass mirrors the street. Shop fronts, towers and the windows of shut houses have rooms behind it.
#include "res://addons/foundation/city/pixel/glass.gdshaderinc"
uniform float glass = -1.0;
// The pane itself says where it is: UV in metres from the corner of its room, UV2.y which room.
uniform bool by_uv = false;
uniform bool rooms_behind = false;
// Closer than this there is a real room to look into.
uniform float open_to = 0.0;
varying vec3 spot;
varying vec3 sight;
varying flat vec3 face;
varying flat float house;
#endif

uniform sampler2DArray patterns : filter_nearest_mipmap, repeat_enable;
uniform sampler2D palette : source_color, filter_linear, repeat_disable;
// Indoor things keep this much of their colour where no lamp reaches them, and see less of the sky.
uniform float glow = 0.0;
uniform float open_air = 1.0;
uniform float shine_from = 1000.0;
// Patterns below this number are the first of five versions; every tile shows one of them. See Pixel.version().
uniform float varied = 0.0;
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
#ifdef GLASS
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	spot = VERTEX * size;
	face = NORMAL;
	sight = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD) * mat3(MODEL_MATRIX[0].xyz / size.x, MODEL_MATRIX[1].xyz / size.y, MODEL_MATRIX[2].xyz / size.z);
	house = by_uv ? UV2.y : fract(dot(MODEL_MATRIX[3].xyz, vec3(0.137, 0.313, 0.071)));
#endif
}

void fragment() {
	vec2 cell = floor(look + 0.5);
#ifdef GLASS
	if (cell.x == glass) {
#ifdef OPENS
		if (length(sight) < open_to) {
			discard;
		}
#endif
		vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), abs(face.y) > 0.9 ? vec3(0.0, 0.0, 1.0) : face));
		vec3 ray = normalize(vec3(dot(sight, side), sight.y, -dot(sight, face)));
		vec4 room = !rooms_behind ? vec4(0.24, 0.27, 0.36, 0.0) : room_behind(by_uv ? UV : vec2(dot(spot, side) + 2.0, spot.y), ray, vec2(4.0, 3.2), house);
		vec3 seen = mix(room.rgb, mirrored(reflect(normalize(sight), face)), mirror(ray.z) * (1.0 - 0.6 * room.a));
		if (!by_uv) {
			vec3 stain = textureLod(palette, vec2(0.7, (cell.y + 0.5) / float(textureSize(palette, 0).y)), 0.0).rgb;
			seen *= mix(vec3(1.0), stain / max(max(stain.r, stain.g), max(stain.b, 0.05)), 0.4);
		}
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		EMISSION = snap(seen) * (1.0 + 0.5 * shine * room.a);
	} else {
#endif
	float layer = cell.x;
	if (layer < varied) {
		ivec2 t = ivec2(mod(floor(UV), 32.0));
		int n = t.x + t.y * 57 + 11;
		int roll = (n * (n * 41 + 289) + 97) % 10007 % 1009 / 5;
		layer += float((t.x + t.y) % 2 == 0 ? roll % 2 : 2 + roll % 3);
	}
	vec2 dot_ = texture(patterns, vec3(UV, layer)).rg;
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
	AO = open_air;
	AO_LIGHT_AFFECT = 0.0;
	// Lamps, signs and lit windows are drawn brighter than any light makes them, so a glow effect can pick them up.
	EMISSION = ALBEDO * (glow + step(shine_from, cell.x) * dot_.g * shine);
#ifdef GLASS
	}
#endif
}
