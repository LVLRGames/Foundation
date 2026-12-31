shader_type spatial;
// The sea and the river: waves of large pixels in few colours, drifting over the map. Red vertex colour is
// how shallow the water is; foam gathers where it meets the land.
render_mode diffuse_lambert, specular_disabled, cull_disabled, shadows_disabled;

uniform vec3 dark : source_color = vec3(0.12, 0.24, 0.38);
uniform vec3 deep : source_color = vec3(0.15, 0.32, 0.48);
uniform vec3 body : source_color = vec3(0.17, 0.41, 0.58);
uniform vec3 shoal : source_color = vec3(0.043, 0.541, 0.561);
uniform vec3 crest : source_color = vec3(0.30, 0.61, 0.78);
uniform vec3 foam : source_color = vec3(0.78, 0.863, 0.816);

varying vec2 at;

float dice(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 13.7);
}

float swell(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(dice(cell), dice(cell + vec2(1.0, 0.0)), f.x), mix(dice(cell + vec2(0.0, 1.0)), dice(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 step_ = fwidth(at);
	float blur = max(step_.x, step_.y);
	// Pixels as large as those of the ground, larger ones far away.
	float size = exp2(floor(max(log2(blur * 8.0), 0.0))) / 8.0;
	vec2 p = (floor(at / size) + 0.5) * size;
	float time = floor(TIME * 6.0) / 6.0;
	float waves = swell(p * vec2(0.35, 0.8) + vec2(time * 0.3, time * 0.22)) + swell(p * vec2(0.75, 0.5) - vec2(time * 0.24, time * 0.1));
	float large = swell(p * 0.045 + time * 0.03);
	float shallow = COLOR.r;
	vec3 color = mix(body, shoal, step(0.5, shallow + (waves - 1.0) * 0.12));
	color = mix(color, deep, step(waves + shallow * 0.4 + large * 0.3, 0.75));
	color = mix(color, dark, step(waves + shallow * 0.6 + large * 0.3, 0.45));
	color = mix(color, crest, step(1.42, waves + large * 0.15));
	color = mix(color, foam, max(step(1.68, waves + large * 0.1), step(1.02, shallow + (waves - 1.0) * 0.16)));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);   // also when seen from below
	ALBEDO = color;
	EMISSION = color * 0.12;
	ROUGHNESS = 1.0;
}
