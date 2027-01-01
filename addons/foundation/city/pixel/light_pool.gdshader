shader_type spatial;
// The light a street lamp throws on the ground, in rings of large pixels. Nothing by day.
render_mode unshaded, blend_add, fog_disabled, shadows_disabled, depth_draw_never;

uniform vec3 color : source_color = vec3(0.98, 0.73, 0.33);
uniform float strength = 0.0;
// Nearer than this the lamps are real, see city_lights.gd.
uniform vec2 real = vec2(24.0, 32.0);

// The pool is flat, so its height is free to say that the lamp is white.
varying flat float white;

void vertex() {
	white = step(1.5, length(MODEL_MATRIX[1].xyz));
}

void fragment() {
	vec2 at = (floor(UV * 56.0) + 0.5) / 28.0 - 1.0;
	float near = clamp(1.0 - length(at), 0.0, 1.0);
	ALBEDO = mix(color, vec3(0.8, 0.86, 1.0), white) * strength * floor(near * 6.0) / 6.0 * smoothstep(real.x, real.y, length(VERTEX));
}
