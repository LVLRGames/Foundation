# Furnished city

`addons/foundation/city/` turns one World-to-Chair area into a city you can walk through and enter. It reads Foundation's records and never writes to them: stable IDs, serialized areas and saved states are byte-for-byte the same with or without it.

| File | Responsibility |
| --- | --- |
| `city_planner.gd` | Node-free plan: which buildings open, levels, interior walls, furniture placement. Works on a private copy of the world. |
| `city_layout.gd` | Node-free floor plans: what a building is, and which rooms go where on each floor. |
| `city_streets.gd` | Node-free street furniture along the sidewalks. |
| `city_elevator.gd` | The elevator node: `call_to(floor)`, `level_at_door(point)`, `is_inside(point)`. |
| `city_builder.gd` | Turns the area and plan into disposable nodes, meshes and collision. |
| `city_kit.gd` | Loads kit models and their sizes. A missing model becomes a plain box of the same size. |
| `kit/` | ArtBench glTF furniture, windows, street props and textures. |

## Use it from code

```gdscript
const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")

var area := Gen.generate(Gen.default_inputs(1337))
var plan := Planner.plan(area)
add_child(Builder.build(area, plan))

var here := plan.locate(player.global_position)  # {"building": ..., "level": ..., "room": ...} or {}
```

The same area always gives the same plan; `plan.fingerprint()` is a hash of it. Lighting, sky and the player belong to your scene; `demo/city_demo.gd` is a complete example.

## Rules

- A building opens when it has a front door, a ramp that passes the generator's own safety check, and a clear approach from the street. Otherwise `closed_reason` says why and the building is solid.
- Furniture stays inside its room and clear of doors. Pieces are removed until a walker can get from the room's door to its other doors and to most of the floor.
- A building's kind (house, apartments, shop and flats, offices, clinic, shop, café) follows its size, its district and the seed.
- Rooms hang off a hallway that starts at the front door. No bedroom, bathroom or office is the way to another room, except to its own bathroom or store room. Every house and flat has a place to sleep, cook and wash.
- A window that an inner wall or the stairs would cross slides along the facade to a clear spot, or is left out when there is none. The saved facade records keep their own positions.
- Stairs and elevator stand in the same spot on every floor. Buildings of three or more floors get an elevator when they are large enough.
- The layout generator tries up to 28 seeded plans and keeps the one with the lowest penalty for awkward rooms, wasted space, long corridors and missing rooms.
- Street props keep clear of the road, entrances, ramps, walls and each other. Lamps stand every 18 m and alternate sides.
- The floor plans exist only in this layer. The interior records saved by Phase 12 keep their own rooms; the chair building's saved chair stays where the world says it is and the plan is drawn around it.
- Floors are convex solids. A capsule can snag on a triangle-mesh floor and stop dead.
- The generator sets a floor from the footprint's corners, so a hill can rise through the middle of it. The builder lowers a display-only copy of the terrain under open buildings.

## Limits

- Windows are opaque.
- A few narrow or sharply tapered buildings have no room for stairs; only their ground floor can be entered.
- All upper floors of a building share one floor plan, with different furniture.
- Doorways are open: rooms and flats have no door leaves.
- Buildings with a steep or blocked entrance stay closed.
- Rooms are unlit art with fixed brightness, not baked or dynamic lighting.
- Planning and building run on the main thread and take about six seconds per 256 m area.

## Test

Run `--import` once so the kit models exist, then `tests/run_city_tests.gd`. Add `-- --seed=42` to plan and walk only that city, and `--part=1/4` to split the walk over processes. The suite checks 200 made-up footprints, walks a physics capsule from the street through every room to the top floor of every open building, and rides every elevator.
