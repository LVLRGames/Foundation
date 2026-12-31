// Glass of buildings: a room behind every pane, and the sky and the houses across the street mirrored in it.
// Colours are chosen as they look on screen and end as one of the 64 of the palette, like everything else.
uniform sampler2D nearest : filter_nearest, repeat_disable;
uniform sampler2D tones : source_color, filter_nearest, repeat_disable;
uniform float first_row = 0.0;
uniform vec3 sky_low = vec3(0.56, 0.83, 1.0);
uniform vec3 sky_top = vec3(0.30, 0.40, 0.71);
// Share of the rooms with the light on.
uniform float lamps = 0.1;

float chance(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 snap(vec3 color) {
	ivec3 want = ivec3(clamp(color, 0.0, 1.0) * 31.0 + 0.5);
	float row = first_row + floor(texelFetch(nearest, ivec2(want.b * 32 + want.r, want.g), 0).r * 255.0 + 0.5);
	return texelFetch(tones, ivec2(2, int(row)), 0).rgb;
}

vec3 mirrored(vec3 ray) {
	float turn = atan(ray.z, ray.x);
	float block = floor(turn * 7.0);
	vec3 sky = mix(sky_low, sky_top, floor(smoothstep(0.0, 0.8, ray.y) * 6.0) / 6.0);
	sky = mix(sky, vec3(1.0), 0.35 * step(0.72, chance(vec2(floor(turn * 5.0 + ray.y * 9.0), floor(ray.y * 14.0)))) * step(0.3, sky_low.b));
	return ray.y < 0.02 + 0.22 * chance(vec2(block, 4.0)) ? sky_low * mix(0.32, 0.6, chance(vec2(block, 2.0))) : sky;
}

// How much of what is seen is mirrored, from the cosine of the angle to the pane.
float mirror(float straight) {
	return 0.3 + 0.7 * pow(1.0 - clamp(straight, 0.0, 1.0), 3.0);
}

// `at` is in metres on the pane, `ray` the line of sight with z into the building. Alpha is 1 where a lamp is on.
vec4 room_behind(vec2 at, vec3 ray, vec2 size, float seed) {
	vec2 cell = floor(at / size);
	vec2 p = at - cell * size;
	float id = chance(cell + seed);
	float other = chance(cell.yx + seed * 3.0 + 3.7);
	float deep = 2.5 + 3.0 * other;
	ray += vec3(0.0001, 0.0001, 0.0);
	ray /= max(ray.z, 0.05);
	vec3 reach = vec3((ray.x > 0.0 ? size.x - p.x : -p.x) / ray.x, (ray.y > 0.0 ? size.y - p.y : -p.y) / ray.y, deep);
	float far_ = min(reach.x, min(reach.y, reach.z));
	vec3 hit = floor((vec3(p, 0.0) + ray * far_) * 12.0) / 12.0;
	vec3 wall = id < 0.45 ? vec3(0.82, 0.8, 0.74) : (id < 0.7 ? vec3(0.7, 0.78, 0.76) : (id < 0.88 ? vec3(0.8, 0.7, 0.6) : vec3(0.64, 0.6, 0.68)));
	vec3 color = wall;
	float lit = step(chance(cell + seed + 9.1), lamps);
	if (far_ == reach.y) {
		bool lamp = ray.y > 0.0 && abs(hit.x - size.x * 0.5) < 0.5 && fract(hit.z * 0.5) < 0.4;
		color = ray.y > 0.0 ? vec3(0.8, 0.82, 0.78) * (lamp ? 1.0 + lit : 1.0) : vec3(0.45, 0.33, 0.27);
	} else if (far_ == reach.z) {
		float door = floor(other * (size.x - 1.0) * 4.0) / 4.0;
		color *= hit.x > door && hit.x < door + 0.9 && hit.y < 2.1 ? 0.6 : 0.92;
	} else {
		color *= 0.8;
	}
	// Tables, shelves and people, half way into the room.
	vec2 stand = floor((p + ray.xy * deep * 0.5) * 12.0) / 12.0;
	float thing = chance(vec2(floor(stand.x / 0.6), id));
	if (far_ > deep * 0.5 && thing > 0.45 && stand.y < 0.6 + 1.3 * chance(vec2(thing, 1.0))) {
		color = mix(vec3(0.24, 0.2, 0.24), vec3(0.5, 0.38, 0.32), chance(vec2(thing, 2.0)));
	}
	color *= 1.0 - 0.4 * min(far_ / deep, 1.0);
	// Blinds, some of them half down.
	if (id > 0.62 && p.y > size.y * (0.25 + 0.6 * other)) {
		color = vec3(0.78, 0.76, 0.68) * (fract(p.y * 6.0) < 0.25 ? 0.75 : 0.95);
	}
	return vec4(color * mix(vec3(0.36, 0.38, 0.46), vec3(1.1, 0.98, 0.76), lit), lit);
}
