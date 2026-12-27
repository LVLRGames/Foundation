# Furnished city

`addons/foundation/city/` turns one World-to-Chair area into a city you can walk through and enter. It reads Foundation's records and never writes to them: stable IDs, serialized areas and saved states are byte-for-byte the same with or without it.

| File | Responsibility |
| --- | --- |
| `city_planner.gd` | Node-free plan: which buildings open, interior walls, room themes, furniture placement. Works on a private copy of the world. |
| `city_builder.gd` | Turns the area and plan into disposable nodes, meshes and collision. |
| `city_kit.gd` | Loads kit models and their sizes. A missing model becomes a plain box of the same size. |
| `kit/` | ArtBench glTF furniture, windows and textures. |

## Use it from code

```gdscript
const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")

var area := Gen.generate(Gen.default_inputs(1337))
var plan := Planner.plan(area)
add_child(Builder.build(area, plan))

var here := plan.locate(player.global_position)  # {"building": ..., "room": ...} or {}
```

The same area always gives the same plan; `plan.fingerprint()` is a hash of it. Lighting, sky and the player belong to your scene; `demo/city_demo.gd` is a complete example.

## Rules

- A building opens when it has a front door, a ramp that passes the generator's own safety check, and a clear approach from the street. Otherwise `closed_reason` says why and the building is solid.
- Furniture stays inside its room and clear of doors. Pieces are removed until a walker can get from the room's door to its other doors and to most of the floor.
- Room themes follow the building's use: homes, workplaces or laboratories. The default area is all residential.
- Floors are convex solids. A capsule can snag on a triangle-mesh floor and stop dead.
- The generator sets a floor from the footprint's corners, so a hill can rise through the middle of it. The builder lowers a display-only copy of the terrain under open buildings.

## Limits

- Ground floors only: no stairs or upper-floor interiors, and windows are opaque.
- Buildings with a steep or blocked entrance stay closed.
- Rooms are unlit art with fixed brightness, not baked or dynamic lighting.
- Planning and building run on the main thread and take a few seconds per 256 m area.

## Test

Run `--import` once so the kit models exist, then `tests/run_city_tests.gd`. Add `-- --seed=42` to plan and walk only that city. The suite walks a physics capsule from the street into every open building.
