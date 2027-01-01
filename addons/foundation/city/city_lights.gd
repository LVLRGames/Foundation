extends Node3D

## Real lights for the lamps nearest to the camera. A city has thousands of lamps: those farther away only
## show as pools of light on the ground (light_pool.gdshader), which fade out where the real ones take over.
## Finds lamps as the "lamps" of nodes in the group LAMPS: arrays of [position, colour, energy, reach, indoors].

const LAMPS := &"foundation_lamps"
const COUNT := 20
## How many of them street lamps get before any other.
const OUTSIDE := 8
## Lamps farther away than this get no light of their own.
const FAR := 34.0
## Within this distance a lamp also throws shadows.
const SHADOWS := 13.0
const EVERY := 0.1
## How fast light fades with distance. Real light fades with the square of it, which burns out a wall next to a lamp
## before the ground below has any.
const FADE := 0.5

## Whether street lamps are lit: 0 by day, 1 at night.
var streets := 0.0

var _lights: Array[OmniLight3D] = []
var _wait := 0.0


func _ready() -> void:
	# Room for the shadows of 32 lamps, all of one size. With places of different sizes, lamps keep moving to
	# a better one, and every move draws the shadow anew, each frame.
	for quadrant in 4:
		get_viewport().set_positional_shadow_atlas_quadrant_subdiv(quadrant, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16)
	for index in COUNT:
		var light := OmniLight3D.new()
		light.visible = false
		light.omni_attenuation = FADE
		light.shadow_enabled = true
		light.shadow_blur = 0.8
		light.shadow_normal_bias = 1.0
		light.distance_fade_enabled = true
		light.distance_fade_begin = FAR - 8.0
		light.distance_fade_length = 8.0
		light.distance_fade_shadow = SHADOWS
		add_child(light)
		_lights.append(light)


func _process(delta: float) -> void:
	_wait -= delta
	var camera := get_viewport().get_camera_3d()
	if _wait > 0.0 or camera == null:
		return
	_wait = EVERY
	var here := camera.global_position
	var near: Array[Array] = []
	for node in get_tree().get_nodes_in_group(LAMPS):
		var owner := node as Node3D
		if not owner.is_visible_in_tree() or not (owner.get_meta(&"reach") as AABB).has_point(here):
			continue
		for lamp: Array in owner.get_meta(&"lamps"):
			var gap: Vector3 = lamp[0] - here
			# Lamps on other floors light nothing that can be seen from here.
			if absf(gap.x) > FAR or absf(gap.z) > FAR or (not lamp[4] and streets <= 0.0) or (lamp[4] and absf(gap.y) > 4.5):
				continue
			near.append([gap.length() + absf(gap.y) * 2.0, lamp])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# A row of lit shops must not leave the street before it dark.
	var outside := near.filter(func(entry: Array) -> bool: return not entry[1][4]).slice(0, OUTSIDE)
	var wanted: Dictionary = {}
	for entry: Array in outside + near:
		if wanted.size() < COUNT:
			wanted[entry[1][0]] = entry[1]
	var free: Array[OmniLight3D] = []
	for light in _lights:
		# What is left in `wanted` has no light yet.
		if not light.visible or not wanted.erase(light.position):
			light.visible = false
			free.append(light)
	for at: Vector3 in wanted:
		var lamp: Array = wanted[at]
		var light: OmniLight3D = free.pop_back()
		light.position = at
		light.light_color = lamp[1]
		# The strengths are measured with a fade of 1.4, at the floor below the lamp.
		light.light_energy = lamp[2] * (1.0 if lamp[4] else streets) * pow(lamp[3] * 0.3, FADE - 1.4)
		light.omni_range = lamp[3]
		light.visible = true
