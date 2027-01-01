shader_type spatial;
// Flat pixel art cut-outs on the models, see sprites.gd. Kept out of the main material, whose hidden pixels are cheaper without holes.
render_mode cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled;

// Seconds, set every frame. With TIME here every lamp near a plant would redraw its shadows in every frame.
uniform float now = 0.0;
uniform sampler2DArray sprites : source_color, filter_nearest, repeat_disable;
uniform float glow = 0.0;
uniform float lit_from = 1000.0;
uniform float shine = 1.6;
uniform float sway = 0.03;      // metres

varying flat float layer;
varying flat float times;

void vertex() {
	layer = UV2.x;
	// Trim one metre long is stretched to the length of a wall; its leaves repeat instead.
	float stretch = length(MODEL_MATRIX[0].xyz) / length(MODEL_MATRIX[1].xyz);
	times = stretch > 1.5 && abs(NORMAL.x) < 0.5 ? round(stretch) : 1.0;
	UV.x *= times;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += UV2.y * sway * sin(now * 1.7 + at.x * 0.9 + at.z * 1.3);
	NORMAL = normalize(NORMAL + vec3(0.0, 0.7, 0.0));
}

void fragment() {
	// Rows of crops repeat their sprite every metre.
	vec4 dot_ = texture(sprites, vec3(UV.x > 1.01 || times > 1.0 ? fract(UV.x) : UV.x, UV.y, floor(layer + 0.5)));
	if (dot_.a < 0.5) {
		discard;
	}
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = dot_.rgb;
	ROUGHNESS = 1.0;
	EMISSION = ALBEDO * (glow + step(lit_from, layer + 0.5) * shine);
}
