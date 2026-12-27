# Playable city runtime vertical slice

For the textured city with furnished interiors, see [furnished_city.md](furnished_city.md). This page covers the greybox adapter used by `demo/spatial_model_demo.tscn`.

The playable-city runtime is a renderer-dependent Godot adapter over Foundation's completed Phase 0–13 data pipeline. It turns the existing authoritative terrain, road cross-sections, and building massing records into a temporary greybox city that can be explored with a capsule character. It does not add a new generation phase or move scene-tree ownership into the data model.

## Runtime boundary

The runtime slice has four responsibilities:

| Type | Responsibility |
| --- | --- |
| `FoundationCityRuntimeGeometry` | Deterministically projects road surfaces and extruded building massing into Godot mesh/collision primitives. |
| `FoundationCityRuntimeAdapter` | Owns the disposable runtime nodes and rebuild/clear lifecycle for one world and terrain snapshot. |
| `FoundationPlayableSpawn` | Chooses a deterministic terrain-backed capsule spawn outside building footprints. |
| `FoundationCapsulePlayer` | Supplies `CharacterBody3D` walking, gravity, jump, sprint, mouse look, and camera control. |

`FoundationWorldData`, terrain arrays, road topology, cross-sections, parcels, buildings, authorship states, and stable IDs remain authoritative Node-free data. Runtime nodes may retain source stable IDs for inspection, but they never become save authority and are safe to discard and rebuild.

## Terrain and projection

The main demo terrain has a signed cell origin. `FoundationTerrainSampler` accepts terrain-local XZ, so a world point is sampled as:

```text
terrain_local_xz = world_xz - Vector2(terrain_origin_cell) * terrain.cell_size
```

Road and building presentation samples the current terrain after Phase 9 grading is applied. It does not assume that a road route's stored Y values or a Phase 5 building's `base_elevation` reflect the latest terrain revision.

Road surfaces are bounded greybox strips derived from Phase 2 route geometry and Phase 13 cross-section width policy. They sit just above the existing terrain to avoid z-fighting. Terrain remains the authoritative walking collision surface; the road overlay does not add a second overlapping collision plane.

Buildings are deterministic flat-roof extrusions of the complete Phase 5 footprint, including concave footprints. Their runtime collision is static and covers walls and roof. The adapter does not replace a footprint with its bounding rectangle.

Godot renders clockwise triangles as front-facing. For Foundation's XZ convention, an upward-visible road or roof triangle therefore has a geometric cross-product with negative Y, while its authored lighting normal points upward. Runtime geometry follows the same winding contract as `FoundationTerrainMesher`.

## Deterministic spawn

Spawn selection is independent of dictionary and scene-node order. It considers stable-sorted city-center and road-derived candidates, rejects candidates outside the registered terrain extent, rejects building interiors with capsule clearance, and samples final Y from the current terrain. The player origin is lifted by the capsule half-height plus a small clearance so it can settle onto terrain without beginning in penetration.

Equivalent world data, terrain data, and profile inputs reproduce the same spawn. A missing safe candidate is reported explicitly rather than placing the player inside a building.

## Capsule controls

The demo character provides:

- WASD camera-relative planar movement;
- mouse look with bounded pitch and zero roll;
- gravity and floor-gated jump;
- Shift sprint;
- Escape and application focus loss to release captured mouse input; and
- input suppression while a text field owns UI focus.

The existing fly camera remains available as a separate inspection mode. The compact controls start out of the way and can still be shown or hidden with **H**.

## Lifecycle

Runtime rebuild is idempotent. Rebuilding the same inputs replaces or reuses presentation without duplicating meshes, bodies, or collision shapes. Clearing an already-clear adapter is a no-op. Build, clear, and player movement never mutate Foundation world records, terrain arrays, terrain revision, stable IDs, ownership, or generated/locked/overridden state.

The initial vertical slice presents the complete bounded demo city. Chunk-driven road/building presentation can be layered onto this adapter later without changing the underlying projection or authority contracts.

## Explicit non-goals

- production architecture, roads, curbs, sidewalks, markings, materials, lighting, or art assets;
- addresses, doors, interior transitions, furniture, occupants, or gameplay interaction;
- navigation meshes, NPC pathfinding, pedestrian simulation, or crowd systems;
- runtime vehicles, lane following, queues, signal timing, or traffic simulation;
- structural foundations, retaining walls, bridge supports, utilities, or vegetation; and
- persistence of runtime nodes or collision shapes.

## Validation

Run the focused acceptance runner with Godot 4.7:

```powershell
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_playable_city_tests.gd
```

Then run the complete Phase 0–13 suite, main/terrain/streaming demo smokes, and the editor smoke. The focused runner covers signed-origin projection, upward winding, building static collision, deterministic safe spawn, capsule controls, lifecycle idempotence, non-mutation, and scope exclusions.
