extends Node3D

## Keeps a city standing around one moving point. Three rings, each built on worker threads:
##   far     ground, streets and plain boxes for the skyline
##   near    full tiles: buildings, streets, gardens, trees, collision
##   inside  rooms and furniture of the few buildings next to the player
## Finished pieces join the scene a few nodes per frame, so arriving tiles do not cause a hitch.
## Tiles follow from the seed alone: leaving and coming back gives the same tile.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Tile = preload("res://addons/foundation/city/city_tile.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")
const Water = preload("res://addons/foundation/city/city_water.gd")
const Lights = preload("res://addons/foundation/city/city_lights.gd")
const Border = preload("res://addons/foundation/city/city_border.gd")

## Distances in metres from the player: load within the first, drop beyond the second.
const NEAR := Vector2(210.0, 330.0)
const INSIDE := Vector2(42.0, 70.0)
## Tiles of skyline around the player's own.
const FAR := 3
## Nodes added to or removed from the scene at a time, and the microseconds of a frame after which no
## further batch starts.
const BATCH := 12
const BUDGET := 2500
## While the city is hidden and going away, nobody notices slower frames.
const LEAVING_BUDGET := 10000
## Measured: four threads give 2.3 times the speed of one, eight give less than four, because script
## threads share the engine's locks. More would only slow the frame down.
const THREADS := 4

signal tile_ready(tile: Vector2i)


class TileState:
	extends RefCounted
	var tile := Vector2i.ZERO
	var result: Gen.AreaResult
	var plan: Planner.CityPlan
	var far: Node3D
	var near: Node3D
	## Building ID to its inside node, or null while it is being built.
	var inside: Dictionary = {}
	## What a worker is making for this tile: &"", &"far" or &"near".
	var working := &""
	var dropped := false


var region: Region
var assets: Builder.Assets
var focus := Vector3.ZERO
## Where the focus is heading: metres per second, smoothed.
var heading := Vector2.ZERO
var tiles: Dictionary = {}

var _mutex := Mutex.new()
## Finished work as callables to run on the main thread, a few per frame.
var _done: Array[Callable] = []
## Nodes on their way out, and below them the parts that go first.
var _old: Array = []
var _tasks: Dictionary = {}
## Work waiting for a free thread: insides, near tiles, far tiles.
var _waiting: Array[Array] = [[], [], []]
var _limit := clampi(OS.get_processor_count() - 2, 1, THREADS)
var _order: Array[Vector2i] = []
var _before := Vector2.INF
var _last := Vector2i(2147483647, 0)
var _leaving := false


func setup(p_region: Region, p_assets: Builder.Assets = null) -> void:
	region = p_region
	assets = p_assets
	if assets == null:
		assets = Builder.Assets.new()
		assets.warm()
	var lights := Lights.new()
	lights.name = "Lights"
	add_child(lights)
	if region.sea != Vector2i.ZERO:
		var horizon := Water.build_horizon(region, assets.water)
		horizon.name = "Horizon"
		add_child(horizon)


func _process(delta: float) -> void:
	if region == null:
		return
	assets.sprites.set_shader_parameter(&"now", Time.get_ticks_msec() / 1000.0)
	var here := Vector2(focus.x, focus.z)
	var speed := (here - _before) / maxf(delta, 0.001)
	_before = here
	# A jump to another place is not a direction.
	heading = heading.lerp(speed, minf(delta, 1.0)) if speed.length() < 60.0 else Vector2.ZERO
	_reap()
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < (LEAVING_BUDGET if _leaving else BUDGET):
		_mutex.lock()
		var job: Callable = _done.pop_front() if not _done.is_empty() else Callable()
		_mutex.unlock()
		if not job.is_valid():
			break
		job.call()
	while not _old.is_empty() and Time.get_ticks_usec() - start < (LEAVING_BUDGET if _leaving else BUDGET):
		_take_down()
	if _leaving:
		return
	_update()
	_dispatch()


## Await this before freeing the city: a node cannot be freed while worker threads run its code, and
## the period may not change while they plan. The city is taken down over several frames.
func leave() -> void:
	_leaving = true
	visible = false
	_waiting = [[], [], []]
	for state: TileState in tiles.values():
		for id in state.inside:
			_retire(state.inside[id])
		_retire(state.far)
		_retire(state.near)
		state.near = null
	tiles.clear()
	while not _tasks.is_empty() or not _done.is_empty() or not _old.is_empty():
		await get_tree().process_frame


func _exit_tree() -> void:
	_leaving = true
	_waiting = [[], [], []]
	for id: int in _tasks:
		# A worker that reads a mesh waits until this thread has served the renderer's queue.
		while not WorkerThreadPool.is_task_completed(id):
			RenderingServer.force_sync()
			OS.delay_msec(1)
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()
	for job in _done:
		job.call()
	_done.clear()
	for node: Variant in _old:
		if is_instance_valid(node) and node.get_parent() == null:
			node.free()


func _reap() -> void:
	for id: int in _tasks.keys():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_tasks.erase(id)


func _run(work: Callable, rank: int) -> void:
	_waiting[rank].append(work)


func _dispatch() -> void:
	for queue in _waiting:
		while not queue.is_empty() and _tasks.size() < _limit:
			_start(queue.pop_front())


func _start(work: Callable) -> void:
	# High priority only means that more than a third of the pool may work at once; `_limit` is the cap.
	_tasks[WorkerThreadPool.add_task(work, true)] = true


## Hands a finished node to the main thread a few children at a time. `parent` returns the node to
## add it to, or null when it is no longer wanted; `ready` runs once everything is in place.
func _finish(node: Node3D, parent: Callable, ready: Callable) -> void:
	var parts: Array = []
	var branches: Array[Node] = [node]
	for child in node.get_children():
		if child.get_child_count() > BATCH and not child is CollisionObject3D:
			branches.append(child)
	for branch in branches:
		var children := branch.get_children().filter(func(child: Node) -> bool: return not (branch == node and child in branches))
		for index in range(children.size() - 1, -1, -1):
			branch.remove_child(children[index])
		for batch in _batches(children, 1 if branch == node else BATCH):
			parts.append([branch, batch])
	var jobs: Array[Callable] = []
	jobs.append(func() -> void:
		var target: Node = parent.call()
		if target != null:
			node.visible = false
			target.add_child(node))
	for part: Array in parts:
		jobs.append(func() -> void:
			for child: Node in part[1]:
				if parent.call() != null:
					part[0].add_child(child)
				else:
					child.free())
	jobs.append(func() -> void:
		if parent.call() != null:
			node.visible = true
			ready.call()
		else:
			node.free())
	_mutex.lock()
	_done.append_array(jobs)
	_mutex.unlock()


## Splits nodes into portions of about equal work. A body with many shapes takes as long as several models.
static func _batches(nodes: Array[Node], most: int) -> Array[Array]:
	var out: Array[Array] = []
	var weight := most
	for node in nodes:
		if weight >= most:
			out.append([])
			weight = 0
		out[-1].append(node)
		weight += 1 + node.get_child_count() / BATCH
	return out


## Removes a node over several frames.
func _retire(node: Node3D) -> void:
	if node != null:
		node.visible = false
		_old.append(node)


## Frees one piece of what is no longer wanted, from the leaves down.
func _take_down() -> void:
	var node: Variant = _old[-1]
	if not is_instance_valid(node):
		# It went with its parent.
		_old.pop_back()
		return
	var child: Node = node.get_child(-1) if node.get_child_count() > 0 else null
	if child == null:
		_old.pop_back()
		node.free()
	elif child.is_in_group(&"foundation_elevators") or child.get_child_count() == 0:
		# An elevator is a machine that needs all of its parts until it goes.
		child.free()
	else:
		if child is CollisionObject3D:
			# In the world, a body is put together again for every shape it loses.
			node.remove_child(child)
		_old.append(child)


static func _distance(tile: Vector2i, point: Vector2) -> float:
	var rect := Region.tile_rect(tile)
	return point.distance_to(point.clamp(rect.position, rect.end))


## Decides what to build or drop next. Cheap enough for every frame.
func _update() -> void:
	var here := Vector2(focus.x, focus.z)
	var home := Region.tile_at(here)
	if home != _last:
		_last = home
		_order.clear()
		for y in range(home.y - FAR, home.y + FAR + 1):
			for x in range(home.x - FAR, home.x + FAR + 1):
				_order.append(Vector2i(x, y))
		_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - home).length_squared() < (b - home).length_squared())
		for tile: Vector2i in tiles.keys():
			var state: TileState = tiles[tile]
			if maxi(absi(tile.x - home.x), absi(tile.y - home.y)) > FAR + 1:
				state.dropped = true
				_retire(state.far)
				_retire(state.near)
				state.near = null
				tiles.erase(tile)
	# The nearest unfinished tile goes first, judged from where the player will be in eight seconds.
	var next: TileState
	var nearest := INF
	var ahead := here + heading * 8.0
	for state: TileState in tiles.values():
		var distance := _distance(state.tile, here)
		if state.near != null:
			if distance > NEAR.y:
				_drop_near(state)
			else:
				_update_inside(state, here)
		elif state.working == &"" and distance < NEAR.x and distance * 0.3 + _distance(state.tile, ahead) < nearest:
			nearest = distance * 0.3 + _distance(state.tile, ahead)
			next = state
	# Nothing else is started before the ground under the player.
	var own: TileState = tiles.get(home)
	if own != null and own.near == null and own.working != &"near":
		next = own if own.working == &"" else null
	if next != null and _waiting[1].is_empty():
		next.working = &"near"
		_start_near(next)
	for tile in _order:
		if not tiles.has(tile):
			if not _waiting[2].is_empty() or (own != null and own.near == null):
				break
			var state := TileState.new()
			state.tile = tile
			state.working = &"far"
			tiles[tile] = state
			# Next door may be the end of the city: nobody should look into the void there.
			if maxi(absi(tile.x - home.x), absi(tile.y - home.y)) == 1:
				_waiting[1].push_front(_make_far.bind(state))
			else:
				_run(_make_far.bind(state), 2)


# --- Far and near tiles

func _make_far(state: TileState) -> void:
	if _leaving or state.dropped:
		return
	var node := Node3D.new()
	node.name = "Far_%d_%d" % [state.tile.x, state.tile.y]
	if region.is_city(state.tile):
		# The ground of near tiles is made here too, so both views agree.
		state.result = Tile.generate(region, state.tile)
		state.plan = Planner.survey(state.result)
		node.add_child(Builder.build_far(state.plan, assets))
	node.add_child(Border.build_far_ground(region, state.tile, assets))
	if Water.has_water(region, state.tile):
		node.add_child(Water.build_water(region, state.tile, assets.water))
	_finish(node, func() -> Node: return null if _leaving or state.dropped else self, func() -> void:
		state.far = node
		state.working = &"")


## Rooms decide where windows can go, so every building needs its floor plan before the outside can
## be built. The buildings are shared out; whichever task finishes last builds the tile. Tasks never
## wait for each other, which would lock up the pool.
func _start_near(state: TileState) -> void:
	var share := 6
	var count := state.plan.buildings.size() if state.plan != null else 0
	if count == 0:
		_run(_make_near.bind(state), 1)
		return
	var left := [ceili(float(count) / share)]
	for first in range(0, count, share):
		_run(func() -> void:
			for index in range(first, mini(first + share, count)):
				if not _leaving and not state.dropped:
					Planner.outline(state.result, state.plan.buildings[index])
			_mutex.lock()
			left[0] -= 1
			var last: bool = left[0] == 0
			_mutex.unlock()
			if last:
				_make_near(state), 1)


func _make_near(state: TileState) -> void:
	if state.result == null:
		state.result = Tile.generate(region, state.tile)
		state.plan = Planner.survey(state.result)
	if _leaving or state.dropped:
		return
	var node := Builder.build_outside(state.result, state.plan, assets) if region.is_city(state.tile) else Border.build(region, state.result, assets)
	node.name = "Near_%d_%d" % [state.tile.x, state.tile.y]
	_finish(node, func() -> Node: return null if _leaving or state.dropped else self, func() -> void:
		state.near = node
		state.working = &""
		if state.far != null:
			state.far.visible = false
		tile_ready.emit(state.tile))


func _drop_near(state: TileState) -> void:
	_retire(state.near)
	state.near = null
	state.inside.clear()
	if state.far != null:
		state.far.visible = true


# --- Insides

func _update_inside(state: TileState, here: Vector2) -> void:
	for item in state.plan.buildings:
		if not item.enterable:
			continue
		var bounds := item.building.world_bounds
		var distance := here.distance_to(here.clamp(bounds.position, bounds.end))
		var id := item.building.stable_id
		if distance < INSIDE.x:
			if not state.inside.has(id):
				state.inside[id] = null
				_run(_make_inside.bind(state, item, state.near.get_instance_id()), 0)
		elif distance > INSIDE.y and state.inside.get(id) != null:
			Builder.shut_building(state.near, item, assets)
			_retire(state.inside[id])
			state.inside.erase(id)


func _make_inside(state: TileState, item: Planner.BuildingPlan, near_id: int) -> void:
	if _leaving:
		return
	Planner.furnish(state.result, item)
	var node := Builder.build_inside(state.result, item, assets)
	var id := item.building.stable_id
	var parent := func() -> Node:
		# The tile may have been dropped, or even built again, in the meantime.
		if _leaving or state.near == null or state.near.get_instance_id() != near_id:
			return null
		return state.near.get_node("Buildings/Building_%s" % id)
	_finish(node, parent, func() -> void:
		Builder.open_building(state.near, item)
		state.inside[id] = node)


# --- Questions about the city

## True once everything within reach of a point is standing, down to the furniture.
func is_ready_at(point: Vector2) -> bool:
	var state: TileState = tiles.get(Region.tile_at(point))
	if state == null or state.near == null:
		return false
	for item in state.plan.buildings:
		var bounds := item.building.world_bounds
		if item.enterable and point.distance_to(point.clamp(bounds.position, bounds.end)) < INSIDE.x * 0.6 and state.inside.get(item.building.stable_id) == null:
			return false
	return true


## True when nothing is being built or taken down.
func is_idle() -> bool:
	return _tasks.is_empty() and _done.is_empty() and _old.is_empty() and _waiting.all(func(queue: Array) -> bool: return queue.is_empty())


func has_ground(point: Vector2) -> bool:
	var state: TileState = tiles.get(Region.tile_at(point))
	return state != null and state.near != null


func plan_at(point: Vector2) -> Planner.CityPlan:
	var state: TileState = tiles.get(Region.tile_at(point))
	return state.plan if state != null and state.working != &"far" else null


## The plans of all tiles known so far, by tile.
func plans() -> Dictionary:
	var out: Dictionary = {}
	for state: TileState in tiles.values():
		if state.plan != null and state.working != &"far":
			out[state.tile] = state.plan
	return out


func height_at(point: Vector2) -> float:
	var state: TileState = tiles.get(Region.tile_at(point))
	return Gen.terrain_height(state.plan.ground, point) if state != null and state.near != null else region.height_at(point)
