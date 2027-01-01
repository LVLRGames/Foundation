# What the city still lacks, and how to make it

Collected while planning every district, block, building and room. Each entry says what is missing, why the city
cannot do it yet, and what would make it happen. Nothing here is built. Sizes: **S** is one change, **M** one pull
request, **L** several.

Entries marked **ask first** touch the generators of phases 0 to 13, stable IDs or the saved-state format.

## Order

1. Life on the streets: traffic, people, day and night. An empty city looks wrong however well it is built.
2. Tall ground floors. They open the way to grand lobbies, atriums, balconies and indoor arenas.
3. Ground that goes down: ponds, basements, underground parking, subway.
4. Everything else, as it is needed.

## Life

| Missing | Why not yet | What it takes | Size |
|---|---|---|---|
| Moving cars | Roads have lanes only as paint. The traffic records of phase 13 describe lanes and turns but no path to drive, and the city draws its own streets | A lane graph per tile from `city_roads.gd` (centre lines, turns, stop lines), joined at tile edges. Cars as one MultiMesh per model on a worker thread, real bodies only within 40 m. Lights that change phase | L |
| People | No walkable graph outdoors, no characters in the kit | The same graph for pavements and crossings. HD-2D sprites with 8 directions per period from ArtBench. Crowds by district and hour. Indoors: seats and counters are known already (their anchors are in the kit), so people can sit where chairs are | L |
| Day and night | The hour is fixed per period and changed by hand (L) | A clock that blends the environment files of each hour, moves the sun in small steps (shadows are costly to redraw) and lights windows by use: offices until evening, homes at night | M |
| Weather | Nothing but fog | Rain and snow particles around the camera, a wetness value in the ground and facade shaders, puddles in gutters | M |
| Sound | No audio at all | Beds per district and hour, footsteps by floor material (the kit knows each floor), doors, lifts, water. Needs licensed or made sounds | M |
| Opened doors stay open after a reload | Door states live with the tile and are lost when it unloads | Keep changed doors by stable ID in the saved state. **Ask first** | S |

## Architecture

| Missing | Why not yet | What it takes | Size |
|---|---|---|---|
| Double-height lobbies, and the 4.8 m lobby fronts the kit has for 11 styles of tower | All storeys of a building have the same height | A height per storey in the city planner (`floor_height` is read in 18 places of the planner, the style and the builder), then stairs, lifts, facades and collision follow it. The record keeps its one height, so no generator changes | L |
| Atriums, galleries, theatre balconies | Every floor covers the whole outline | Holes in a floor with a railing. `_slabs` cuts holes for stairs already; rooms need to know that they are open above | M |
| Indoor arenas and sports halls | Halls are one storey of 6 m at most | Needs tall ground floors, and trusses that span 40 m from ArtBench | M |
| Different rooms on each upper floor | All upper floors share one plan, so stairs, lifts and pipes line up | Plan a second and third upper floor with the same shafts and hallway, used in turn | M |
| Towers that can be entered above their lower floors | Rooms exist up to the floors of the building record, the shaft above is a shell | Let the lift go to a few furnished floors up the shaft, built only when someone rides there | M |
| Courtyard blocks (a ring of buildings in one) | Outlines have no holes | Two or four wings that share walls already come close. A true ring needs polygons with holes. **Ask first** | L |
| Basements and underground parking | The ground is one height everywhere | Cut the terrain below a building (holes in the height map exist in the collision shape), ramp from the street, concrete kit | L |
| Garage doors of suburban homes that move | The garages are open and can be walked into, but their rolled-up door is part of the model | A frame and a `_leaf` from ArtBench, as the workshop gates have. `city_doors.gd` moves it then without a change | S |
| Roof doors that lead out | Stairs end under the roof. The stair heads stand above them | One more flight, a hole in the roof, and a railing | M |

## Ground and streets

| Missing | Why not yet | What it takes | Size |
|---|---|---|---|
| Ponds and fountains one can wade in | Water exists only at sea level | A level per body of water in `city_water.gd`, a bowl in the terrain, banks with plants | M |
| Highway ramps and interchanges | Overpasses cross streets without joining them | A ramp is a curved street with a slope; the road planner needs streets that leave the ground over their length | L |
| Subway and its stations | Nothing below ground | After basements: stations as rooms under a crossing, entrances on the pavement | L |
| Streets that the block finder loses | Rounding in the extractor makes a block cross itself now and then. The city tries again with another rounding | Fix it where it happens, in `blocks/block_extractor.gd`. **Ask first** | S |

## Assets to ask ArtBench for

- People of every period as sprites: walking, sitting, standing at a counter.
- Cars with wheels as separate parts and a far version, for traffic.
- Far versions of filled racks and shelves, which are the most costly thing in a shop.
- More tower styles for the years before 1940, where there are five.
- Trusses for spans of 30 to 40 m, balcony fronts for theatres, seats in tiers.
- The door of suburban garages as a separate part.
- Concrete columns, ramps and signs for underground parking; subway stairs and platforms.
- Sprites for rain, snow and splashes.

## What the kit has and the city leaves out

- `tower_lobby`: needs the tall ground floor above.
- `quay_steps`: stairs along a quay. The river has landings with a platform in their place.
- `kerb`: kerbs are built with the pavement, which costs fewer triangles and follows curves.
