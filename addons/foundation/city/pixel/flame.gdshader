shader_type spatial;
// Animated pixel flames that turn around their upright axis to face the viewer. One quad each, foot at y = 0,
// as wide and high as the scale of its transform. Neighbouring flames are out of step.
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D picture : source_color, filter_nearest, repeat_disable;
const float FRAMES = 8.0;

varying flat float frame;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 away = INV_VIEW_MATRIX[3].xyz - foot;
	vec3 right = normalize(vec3(away.z, 0.0, -away.x) + vec3(1e-5, 0.0, 0.0));
	vec3 at = foot + right * VERTEX.x * length(MODEL_MATRIX[0].xyz) + vec3(0.0, VERTEX.y * length(MODEL_MATRIX[1].xyz), 0.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(normalize(away), 0.0)).xyz;
	frame = mod(floor(TIME * 11.0 + fract(dot(foot, vec3(3.7, 1.3, 5.1))) * FRAMES), FRAMES);
}

void fragment() {
	vec4 dot_ = texture(picture, vec2((UV.x + frame) / FRAMES, UV.y));
	if (dot_.a < 0.5) {
		discard;
	}
	ALBEDO = dot_.rgb * 1.25;
}
