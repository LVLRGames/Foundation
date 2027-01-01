# Foundation

Foundation is LVLR Studios' deterministic, data-first world and city generation addon for Godot 4.7.

The completed Phase 0–13 baseline combines chunked terrain, the renderer-independent spatial model and city anchors, deterministic terrain-aware road planning, frontage-led parcel subdivision with at most four opposing street-facing rows per block, compact primitive building massing, modular facade grammar, deterministic district/land-use policy, reversible terrain grading, parking demand/layouts, public-feature placement, chunk streaming with terrain visual LOD, deterministic typed authoring overrides, opt-in room/portal topology, and derived lane cross-sections plus intersection movement/control metadata. A renderer-dependent playable-city adapter now turns that data into a disposable greybox city with terrain, primitive streets, solid building massing, and a capsule character. The furnished-city layer goes further: a textured, walkable city that streams in around the player, with districts and buildings of different ages, named streets, parking, parks, purpose-built floor plans, stairs, elevators and furnished rooms.

Addresses, prefabs, production road/bridge/parking/public-space assets, final materials, retaining-wall/foundation geometry, structural bridge supports, navigation, traffic simulation, runtime vehicles, utilities, and vegetation are intentionally not implemented. The runtime meshes and collision are greybox presentation only; Foundation's Phase 0–13 records remain Node-free authority.

## Walk the furnished city

1. Open the project in Godot 4.7 and press **F5**. The main scene is `demo/city_demo.tscn`. The first import takes a minute, and a new city about ten seconds before you can walk; the rest loads as you go.
2. Walk with **WASD**, sprint with **Shift**, jump with **Space**. Click to capture the mouse, **Escape** to release it.
3. Press **E** in front of a door to open or shut it. Rooms have furniture, interior walls and collision, and the labels at the top left name the street, the crossing, the district, the building and the room you are in.
4. **N** jumps to the next open building, **T** to the next district, **F** switches between flying and walking, **V** between third and first person, **F2** generates the next city, **F6** loads the area saved by the World-to-Chair demo, **H** hides the help.

The city is seven tiles of 256 m across and ends in mountains, cliffs or forest. Select the root node to change its seed, its radius (0 never ends) or its border, or to turn streaming off.

Most buildings are open; the rest have a closed door because their entrance is too steep or blocked. Every open building has a purpose (house, apartments, shop, café, offices, clinic, warehouse) and a floor plan to match. Multistorey buildings have stairs, and taller ones an elevator: **E** calls it or rides one floor up, **1-9** picks a floor.

See [docs/furnished_city.md](docs/furnished_city.md) for how it is built, its limits and how to use it from code, and [docs/player_character.md](docs/player_character.md) for the character you walk with.

## Walk the playable greybox city

1. Open `demo/spatial_model_demo.tscn` in Godot 4.7 and run the scene.
2. Use **WASD** to walk, **Shift** to sprint, **Space** to jump, and the mouse to look. Press **Escape** to release the mouse.
3. Press **H** to show or hide the compact data-inspection controls.
4. Switch to the retained fly-camera inspection mode when you need an overhead view of terrain, roads, parcels, or building generation.

The scene builds primitive road surfaces from Phase 13 cross-section widths, projects them onto the currently graded signed-origin terrain, extrudes Phase 5 building footprints with static collision, and places the capsule at a deterministic safe terrain-backed spawn. Roads use the existing terrain collision rather than adding a second overlapping collision surface.

See [docs/playable_city_runtime.md](docs/playable_city_runtime.md) for the renderer boundary, projection, winding, collision, spawn, character, lifecycle, and exclusion contracts.

## Run the World-to-Chair first playable

1. Open `demo/world_to_chair_demo.tscn` and run it (F6 in the editor). It generates a 256 m x 256 m (2x2 chunk) hilly area from seed 1337 and spawns a walker at the bottom of the selected building's entrance ramp.
2. The left panel is the world outliner (area > district > block > parcel > building > floor > room > furniture). Click an item to show a yellow outline and inspect its stable ID, parent, owning chunks and custom data. Double-click the row or press G to frame it in fly mode without moving the walking player. The status line reports whether the chair path validates.
3. Controls: WASD move, Space jump, Shift sprint, RMB capture/look, Esc release mouse. F toggles fly mode (hold RMB to look, Q/E down/up); leaving fly mode drops the walker where the camera is (Play From Here). F2 generates the next seed. F5 exports `export_rect` to `user://world_to_chair_export/area.tscn` plus `area_state.json`. F6 reloads that state, regenerates, and reports whether the data is identical.

Version 2 reserves the pavement and a 1 m verge before building placement, and validates that the chair building's ramp and approach do not intersect pavement. Blocks are still centerline topology; parcels now end at the reserved corridor. Pavement follows the same LOD-0 triangle planes as the terrain collider rather than bridging hills. Terrain uses flat facets and a shared 32 px/m neutral pixel texture; this is a debug material, not the production city atlas. Version 3 samples real 1 m by 1 m terrain cells for both geometry and collision, with 0.25 m vertical steps. The 256 m by 256 m map and four 128 m chunks are unchanged. Use F2 or restart the demo to generate version 3; version-1 and version-2 JSON states still restore their original 4 m layouts.

Code: `addons/foundation/world_to_chair/` (`area_generator.gd`, `furniture_record.gd`, `world_state.gd`, `area_scene_builder.gd`). These scripts intentionally have no `class_name`; preload them. Cliff/ledge bevels do not exist in Foundation, so the ramp is a single planar slab.

Double-click the 3D viewport to select what you hit in the outliner, expanding and scrolling to its row without moving the camera. Pavement, parcels, building shells, the furnished room/floor, and the chair can be picked. Uncovered land falls back to block, district, or area. The translucent placement ghost and highlight outlines are not targets. Click sky to leave the selection unchanged. If the mouse is captured for looking around, press Esc (walk) or release right-click (fly) first; outliner double-click still focuses the camera.

### Move, pin, and test the chair-building route

1. Select the chair building's **building** row in the outliner (not its floor, room or chair). For seed 1337, set **X** to **0.50 m** and **Z** to **0 m**, then select **Move & Pin**. As you type or use the stepper arrows, cyan shows a valid proposal and red shows a blocked one; yellow marks the current placement. The ghost is not saved or solid. Only **Move & Pin** commits it. Click the view or press Enter/Esc to return from deliberate number entry to WASD. Moves into a road, out of the original parcel, or without a clear entrance ramp and street approach are rejected.
2. Select **Regenerate Same Area** to regenerate the current seed and replay the pin. **F2** makes a different seed and deliberately starts it without that pin. Pinning and same-area regeneration keep your current fly camera, or your walker position when it is safe. Exit fly mode to drop from your current camera, not its old position.
3. Select **Walk from Street**, then use WASD to approach the entrance ramp and walk into the chair room. The building, outline, ramp, and chair move together.
4. Press **F5** to save the edited scene and its world state; **F6** reopens the saved state. The demo can replay the pin; editing is currently limited to translating the furnished building.

## Run the Phase 13 advanced-road metadata demo

1. Open `demo/spatial_model_demo.tscn` in Godot 4.7 and run the scene.
2. Enable **Phase 13 lanes, movements, and control policy**, hiding earlier overlays when desired.
3. Select a cross-section or intersection-traffic record to inspect stable lane IDs, directionality, turn permissions, approach lineage, control type, and signal phase groups.
4. Select **Advanced roads + traffic metadata** and regenerate to confirm same-input stability. Hold RMB and use WASD plus Q/E to inspect with the fly camera; press H to hide the compact panel.

Phase 13 is metadata only. Lane polylines and movement hints are disposable debug presentation, not driveable paths or production road geometry.

## Run the Phase 12 selective-interior demo

1. Open `demo/spatial_model_demo.tscn` in Godot 4.7 and run the scene.
2. Enable **Phase 12 selective rooms, portals, and connectors**. The demo intentionally generates a bounded two-building sample.
3. Select an interior record and inspect a generated floor's rooms, portals, entrance lineage, and vertical connectors.
4. In the editor, select a building and use **Generate Interior for Selected Building**. An empty selection never expands to city-wide generation.

Phase 12 changes data only through an explicit building/floor request. An empty request is a true no-op.

## Run the Phase 11 authoring demo

1. Open `demo/spatial_model_demo.tscn` in Godot 4.7 and run the scene.
2. Enable **Phase 11 overrides, tombstones, and conflicts** and select a Phase 1–10 spatial record.
3. Use **Nudge override**, **Revert override**, **Undo**, **Redo**, or **Reapply overrides** and inspect the override layer/status.
4. In the editor, use the **Foundation Authoring** dock for typed JSON edits, explicit create/delete, lock/unlock, validation, and affected-layer reporting.

Phase 11 changes data only through explicit commands. It preserves typed base/authored snapshots and reports dependency impact; it does not silently regenerate downstream layers.

## Run the Phase 10 parking/public-feature demo

1. Open `demo/spatial_model_demo.tscn` in Godot 4.7 and run the scene.
2. Enable **Parking demand, facilities, stalls, and access** and **Parks, plazas, transit, landmark, and civic sites**.
3. Inspect residual parcel footprints, ordered stalls/aisles, accessible spaces, demand/supply labels, service radii, and anchor links.
4. Select **Parking and public features** and regenerate to confirm same-input stability; select individual records to exercise generated/locked/overridden states.

Phase 10 owns abstract site/layout data only. It does not create production markings, props, furniture, meshes, materials, collision, driveable connections, vehicle/pedestrian navigation, or traffic simulation.

## Run the Phase 9 terrain-grading demo

1. Open `demo/spatial_model_demo.tscn` in Godot 4.7 and run the scene.
2. Enable **Terrain grading, pads, bridge spans, and cut/fill** and optionally hide earlier overlays.
3. Inspect road corridors, flat primary-road-aligned building pads, bridge decks/approaches, cut/fill edits, and diagnostics.
4. Select **Terrain grading: roads, pads, bridges** and regenerate to confirm same-input planning and application.

Planning is read-only. Application is explicit and revision-checked; safe reversion refuses to overwrite later terrain edits. Phase 9 mutates only authoritative terrain arrays and records provenance/dirty chunks. It does not create production geometry.

## Run the Phase 8 district-generation demo

1. Open `demo/spatial_model_demo.tscn` in Godot 4.7 and run the scene.
2. Enable **District coverage, character, and use policy** and optionally hide earlier overlays.
3. Inspect contiguous block membership, seed-influence links, character, primary/allowed uses, density, and validation labels.
4. Select **District generation + use policy** and regenerate to confirm same-seed stability.

District policies are abstract planning data. They do not grade terrain, assign addresses, place parking/public geometry, instantiate architecture, or create gameplay navigation and traffic.

## Run the Phase 7 facade grammar demo

1. Open `demo/spatial_model_demo.tscn` in Godot 4.7 and run the scene.
2. Enable **Facade bays, windows, and entrances** and optionally hide the earlier data layers.
3. Inspect primary, side, and rear edge roles plus deterministic floor/bay grids and the single semantic primary entrance.
4. Select **Modular facade grammar** in the stage control and regenerate to confirm same-seed stability.

Facade openings are renderer-independent grammar records. They are not final wall/window/door meshes, materials, collision, navigation portals, or interiors.

## Run the Phase 6 streaming demo

1. Open `demo/streaming_demo.tscn` in Godot 4.7 and run the scene.
2. Hold RMB and use WASD plus Q/E to fly across the 8×8 terrain.
3. Inspect the colored `Unloaded`/`Data`/`Proxy`/`Visual`/`Physics`/`Gameplay` chunk rings and LOD labels.
4. Pause, step one bounded streaming update, or reset the runtime lifecycle from the compact panel.

The camera is only a demo adapter. Core planning consumes Node-free `FoundationChunkInterest` data and is independent of rendering and frame timing.

## Run the Phase 5 demo

1. Open the repository in Godot 4.7 and confirm **Project > Project Settings > Plugins > Foundation** is enabled.
2. Open `demo/spatial_model_demo.tscn` and run that scene (F6).
3. Select a seed/profile and enable any combination of downtown-grid, suburban-loop, and rural terrain-following pattern areas.
4. Toggle topology, routing-cost, candidate, validation, block, parcel/frontage, and building-massing overlays.
5. Inspect stable pattern, node, edge, logical-road, intersection, block, parcel, or building records and exercise authorship states.
6. Hold the right mouse button to look around; use **WASD** to fly, **Q/E** to descend/ascend, **Shift** to boost, and the mouse wheel to adjust speed.
7. Press **H** or use the top-right button to hide/show the compact scrolling control panel while inspecting the city.

The demo generates a signed-origin terrain, Phase 2 roads, Phase 3 blocks, Phase 4 parcels, and Phase 5 footprints/massing. It keeps terrain and debug geometry upright in Godot's Y-up world, includes a concave L-shaped block, rectangular parcelized blocks, an open component that produces no false block, and explicit access-required center land skipped by building generation. Default blocks use at most four real road-backed frontage rows; buildable parcels and massing are depth/span/aspect bounded, while long-form exceptions require an explicit profile opt-in. The demo covers stable regeneration, frontage/corner setbacks, positive and negative ownership, validation, inspection, and authorship controls.

## Locked spatial defaults

- terrain cell: 4 m by 4 m
- elevation step: 1 m
- chunk: 32 by 32 terrain cells (128 m square)
- terrain chunk vertex region: 33 by 33 shared vertices
- region size: configurable in whole chunks
- building footprint quantization: configurable, with a default 0.01 m deterministic geometry grid

All coordinate conversion goes through `FoundationCoordinateSystem`. Negative positions use floor division, so -1 m is in chunk -1 and -128 m begins chunk -1.

## Generate parcel-aware building massing

Copy `addons/foundation/` into another project's `addons/` directory and enable **Foundation**. After creating Phase 0 terrain, Phase 1 anchors, and Phase 2 road topology:

```gdscript
var metadata := FoundationWorldMetadata.new()
metadata.seed = 12345
metadata.world_bounds = Rect2(-256, -256, 512, 512)

var coordinates := FoundationCoordinateSystem.new()
var world_data := FoundationWorldData.new(metadata, coordinates)
world_data.initialize_default_layers()
world_data.initialize_partitions()

var anchor := FoundationCityAnchor.create(
    metadata,
    FoundationCityAnchor.CATEGORY_CIVIC_CENTER,
    Vector3(32, 0, -16),
    "primary-civic-center",
    24.0,
    0.9
)
world_data.register_record(anchor)

var downtown := FoundationRoadPatternArea.create(
    metadata,
    "downtown-core",
    Rect2(-96, -96, 128, 128),
    FoundationRoadPatternArea.DOWNTOWN_GRID
)
world_data.register_record(downtown)

var terrain_profile := FoundationTerrainProfile.new()
terrain_profile.seed = metadata.seed
terrain_profile.grid_cells = Vector2i(128, 128)
var terrain := FoundationTerrainGenerator.generate(terrain_profile)
var terrain_origin_cell := Vector2i(-64, -64)

var road_profile := FoundationRoadGenerationProfile.new()
var road_result := FoundationRoadTopologyGenerator.generate(
    world_data,
    terrain,
    terrain_origin_cell,
    road_profile
)
assert(road_result.success)

var block_profile := FoundationBlockGenerationProfile.new()
block_profile.minimum_block_area = 16.0
var block_result := FoundationBlockExtractor.generate(world_data, block_profile)
assert(block_result.success)

var parcel_profile := FoundationParcelGenerationProfile.new()
var parcel_result := FoundationParcelSubdivider.generate(world_data, parcel_profile)
assert(parcel_result.success)

var building_profile := FoundationBuildingGenerationProfile.new()
building_profile.front_setback = 4.0
building_profile.side_setback = 2.0
building_profile.rear_setback = 4.0
var building_result := FoundationBuildingGenerator.generate(world_data, building_profile)
assert(building_result.success)

var facade_profile := FoundationFacadeGenerationProfile.new()
var facade_result := FoundationFacadeGenerator.generate(world_data, facade_profile)
assert(facade_result.success)

var district_profile := FoundationDistrictGenerationProfile.new()
var district_result := FoundationDistrictGenerator.generate(world_data, district_profile)
assert(district_result.success)

var grading_profile := FoundationTerrainGradingProfile.new()
var grading_result := FoundationTerrainGrader.create_plan(
    world_data,
    terrain,
    terrain_origin_cell,
    grading_profile
)
assert(grading_result.success)
grading_result = FoundationTerrainGrader.apply_plan(world_data, terrain, grading_result.plan)
assert(grading_result.success)

var site_profile := FoundationSiteFeatureGenerationProfile.new()
var site_result := FoundationSiteFeatureGenerator.generate(
    world_data,
    site_profile,
    terrain,
    terrain_origin_cell
)
assert(site_result.success)

var buildings: Array[FoundationBuildingRecord] = world_data.get_buildings()
var interior_request := FoundationInteriorGenerationRequest.new()
interior_request.building_ids = [buildings[0].stable_id]
interior_request.floor_indices_by_building = {
    String(buildings[0].stable_id): [0, 1],
}
var interior_result := FoundationInteriorGenerator.generate(
    world_data,
    interior_request
)
assert(interior_result.success)

var traffic_profile := FoundationTrafficMetadataProfile.new()
var traffic_result := FoundationTrafficMetadataGenerator.generate(
    world_data,
    traffic_profile
)
assert(traffic_result.success)

var blocks: Array[FoundationBlockRecord] = world_data.get_blocks()
var parcels: Array[FoundationParcelRecord] = world_data.get_parcels()
var facades: Array[FoundationFacadeRecord] = world_data.get_facades()
var districts: Array[FoundationDistrictRecord] = world_data.get_districts()
var parking: Array[FoundationParkingFacilityRecord] = world_data.get_parking_facilities()
var public_features: Array[FoundationPublicFeatureRecord] = world_data.get_public_features()
var interiors: Array[FoundationInteriorRecord] = world_data.get_interiors()
var road_cross_sections: Array[FoundationRoadCrossSectionRecord] = world_data.get_road_cross_sections()
var intersection_traffic: Array[FoundationIntersectionTrafficRecord] = world_data.get_intersection_traffic()
var authoring := FoundationAuthoringSession.new()
var moved := authoring.translate_record(world_data, buildings[0].stable_id, Vector2(4.0, 0.0))
assert(moved.success)
var authoring_issues := FoundationAuthoringValidator.validate(world_data, authoring.policy, authoring.history)
var signed_chunk_blocks := world_data.get_records_in_chunk(Vector2i(-1, 0), &"blocks")

var streaming_profile := FoundationChunkStreamingProfile.new()
var camera_interest := FoundationChunkInterest.new(&"primary_camera", Vector3.ZERO)
var streaming_plan := FoundationChunkStreamingScheduler.build_plan(
    world_data,
    [camera_interest],
    streaming_profile
)
var applied_transitions := FoundationChunkStreamingScheduler.apply_plan(
    world_data,
    streaming_plan
)
```

When using a scene-facing `FoundationWorld` node, call its `register_terrain_extent()` helper to expose the terrain footprint through the spatial index. The topology generator itself consumes the authoritative terrain arrays directly.

Queries return stable-ID order:

```gdscript
var nearby := world_data.query_bounds(Rect2(-64, -64, 128, 128))
var road_nodes := world_data.get_road_nodes()
var road_edges := world_data.get_road_edges()
var logical_roads := world_data.get_logical_roads()
var intersections := world_data.get_road_intersections()
var blocks := world_data.get_blocks()
var parcels := world_data.get_parcels()
var buildings := world_data.get_buildings()
var facades := world_data.get_facades()
var districts := world_data.get_districts()
var parking := world_data.get_parking_facilities()
var public_features := world_data.get_public_features()
var interiors := world_data.get_interiors()
var road_cross_sections := world_data.get_road_cross_sections()
var intersection_traffic := world_data.get_intersection_traffic()
var overrides := world_data.get_overrides()
var parcel_district := world_data.get_district_for_parcel(parcels[0].stable_id)
var parcel_parking := world_data.get_parking_for_parcel(parcels[0].stable_id)
```

The Phase 11 authoring workflow can author supported spatial records through Phase 13 while preserving generator-owned base snapshots and explicit conflict state. Terrain arrays and grading plans remain outside the override policy. Addresses, production architecture/roads/bridges/parking/public spaces, furniture, driveable navigation, runtime traffic simulation, utilities, and vegetation remain outside the current contract.

## Validation

```powershell
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_0_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_1_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_2_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_3_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_4_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_5_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_6_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_7_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_8_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_9_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_10_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_11_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_12_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_phase_13_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_world_to_chair_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_playable_city_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --import
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --script res://tests/run_city_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --resolution 640x360 --path . --script res://tests/run_streaming_tests.gd
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --path . --quit-after 5 --verbose
& 'D:\Program Files\Godot\v4.7\Godot_v4.7-stable_win64.exe' --headless --editor --path . --quit-after 5 --verbose
```

See [docs/playable_city_runtime.md](docs/playable_city_runtime.md) for the greybox runtime adapter contract and [docs/advanced_roads_traffic.md](docs/advanced_roads_traffic.md) for the Phase 13 lane, approach, movement, control, validation, and exclusion contract. Phase 12 remains documented in [docs/selective_interiors.md](docs/selective_interiors.md), Phase 11 in [docs/authoring_overrides.md](docs/authoring_overrides.md), Phase 10 in [docs/parking_public_features.md](docs/parking_public_features.md), terrain grading in [docs/terrain_grading.md](docs/terrain_grading.md), districts in [docs/district_generation.md](docs/district_generation.md), facades in [docs/facade_grammar.md](docs/facade_grammar.md), streaming in [docs/chunk_streaming.md](docs/chunk_streaming.md), and massing in [docs/building_massing.md](docs/building_massing.md). Earlier contracts remain in [docs/parcel_subdivision.md](docs/parcel_subdivision.md), [docs/block_extraction.md](docs/block_extraction.md), [docs/road_topology.md](docs/road_topology.md), [docs/spatial_model.md](docs/spatial_model.md), and [docs/architecture.md](docs/architecture.md). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for visual-reference attribution.
