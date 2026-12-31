shader_type spatial;
// Real glass, in front of a real room: only what it mirrors.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
#include "res://addons/foundation/city/pixel/glass.gdshaderinc"

varying vec3 sight;
varying flat vec3 face;

void vertex() {
	face = NORMAL;
	sight = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
}

void fragment() {
	vec3 line = normalize(sight);
	ALBEDO = snap(mirrored(reflect(line, face)));
	ALPHA = floor(mirror(-dot(line, face)) * 8.0) / 8.0 * 0.85;
}
