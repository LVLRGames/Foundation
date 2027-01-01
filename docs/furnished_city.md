# Furnished city

`addons/foundation/city/` turns World-to-Chair areas into a city you can walk through and enter: one saved 256 m area, or a whole city that streams in around the player. It reads Foundation's records and never writes to them: stable IDs, serialized areas and saved states are byte-for-byte the same with or without it.

| File | Responsibility |
| --- | --- |
| `city_planner.gd` | Node-free plan: which buildings open, levels, interior walls, furniture placement. Works on a private copy of the world. |
| `city_layout.gd` | Node-free floor plans: what a building is, and which rooms go where on each floor. |
| `city_plans.gd` | Which rooms services have on each floor, and what homes, inns and shops of older periods look like inside. `city_layout.gd` follows these lists. |
| `city_trim.gd` | What finishes the walls of a room: panelling, cornices, casings around openings without a door, and wall lamps, all of one make per building. |
| `city_region.gd` | The whole city as a function of its seed: districts, density, ground height, streets and their names, and what closes the city in. |
| `city_tile.gd` | One 256 m tile of the region as a World-to-Chair area. |
| `city_shapes.gd` | Footprints shaped as L, T, U, E, + and octagons, cut corners, churches, and the floors added on top of a building. |
| `city_style.gd` | How a building looks: age, name, walls, roof, entrance, signs and rooftop. |
| `city_brands.gd` | What businesses are called, their logo, lettering and trade, and how a name fits on a board. |
| `city_letters.gd` | All words and logos of a tile as one mesh, cut from `pixel/letters.png`. |
| `kit/boards.gd` | Reads from the models what the catalog does not tell, into `kit/boards.json`: the colour of every sign board, so lettering always stands off from it, and which walls are nothing but ivy. Run it after taking a new kit. |
| `city_grounds.gd` | Paving, gardens, yards, car parks, parking garages and parks. |
| `city_streets.gd` | Street names, road markings, power lines, lamps, signals, signs, bus stops, medians, overpasses, parked cars and sidewalk furniture. |
| `city_roads.gd` | How wide and how high streets are, and the shapes that follow from it: carriageways, pavements, blocks with round corners. |
| `city_paving.gd` | Lays the road, kerbs, pavements, dropped kerbs and overpasses of one tile as meshes. |
| `city_site.gd` | Keeps track of free ground, so outdoor pieces never overlap. |
| `city_streamer.gd` | Loads and drops tiles around a moving point on worker threads. |
| `city_border.gd` | The coarse ground of the skyline and the mountains, cliffs or forest at the edge. |
| `city_water.gd` | The river and the sea: the channel in the ground, quays, bridges, piers, ships and the beach. |
| `city_services.gd` | What the people of a city need, how many of each, on which tile, and what it is called in each period. |
| `city_doors.gd` | The doors of one building: `find(point, ahead)`, `use(index, who)`. They swing, slide, roll up or draw aside. |
| `city_elevator.gd` | The elevator node: `call_to(floor)`, `level_at_door(point)`, `is_inside(point)`. |
| `city_builder.gd` | Turns the area and plan into disposable nodes, meshes and collision. |
| `city_kit.gd` | Loads kit models and their sizes. A missing model becomes a plain box of the same size. |
| `city_district.gd` | The 21 districts, their open places (market, harbour, farm, base...), the venues in them and the 8 periods. |
| `city_furniture.gd` | Groups of furniture and which groups stand in which room. |
| `kit/` | One pack per period: `modern.res` (18172 names, 65 MB), `western`, `primitive`, `tribal`, `wasteland`, `future`, `noir` and `medieval` (4546 to 6411 names, 12 to 19 MB each), each with a `.json` of sizes, attachment points and styles. Five single glTF models. |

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

A streamed city needs one node and a point to follow:

```gdscript
const Region = preload("res://addons/foundation/city/city_region.gd")
const Streamer = preload("res://addons/foundation/city/city_streamer.gd")

var city := Streamer.new()
add_child(city)
city.setup(Region.new(1337, 3))          # seed and radius in tiles; radius 0 never ends
# every frame:
city.focus = player.global_position
# before moving the player somewhere new, wait for city.is_ready_at(point)
var street := city.plan_at(point).street_at(point)   # {"name", "distance", "cross"} or {}
```

`Region.new(seed, radius, &"mountains")` picks the border; also `&"cliffs"` and `&"forest"`.

The same area always gives the same plan; `plan.fingerprint()` is a hash of it. Lighting, sky and the player belong to your scene; `demo/city_demo.gd` is a complete example.

### Adjusting light and camera effects

Open these in the editor and change them in the Inspector:

- `demo/look/day.tres`, `dusk.tres`, `night.tres`: the Environment of each hour (sky, ambient light, fog, glow, tonemap, colour adjustments).
- `demo/look/camera.tres`: the CameraAttributes (exposure, depth of field) for every hour.
- `demo/city_demo.tscn`, under `Suns`: the direction, colour, strength and shadows of the light of each hour.

Depth of field, automatic exposure, volumetric fog, SSAO, SSR and SDFGI need the Forward+ renderer, which the project uses. It needs a graphics card with Vulkan or Direct3D 12. The strengths of the suns, the ambient light and the lamp pools are tuned for it: in Compatibility, chosen at the top right of the editor, the city is too bright and these effects are ignored.

## Rules

- A building opens when it has a front door, a ramp or, where that would run into the road, stairs (`Planner._climb`) that pass the generator's own safety check, and a clear approach from the street. Otherwise `closed_reason` says why and the building is solid.
- Furniture stays inside its room and clear of doors. Pieces are removed until a walker can get from the room's door to its other doors and to most of the floor.
- A building's kind (house, apartments, shop and flats, offices, clinic, shop, café) follows its size, its district and the seed.
- Rooms hang off a hallway that starts at the front door. No bedroom, bathroom or office is the way to another room, except to its own bathroom or store room. Every house and flat has a place to sleep, cook and wash.
- **Openings**: `Planner.walls(item)` is the one list of holes in the outer walls: windows, shop glass, garage doors and the front door. The outside, the inside, the occluders and the tests all read it, so a wall looks the same from both sides. No window lies behind a shop front.
- **Garage doors** (`item.gates`) stand only on workshops, depots and warehouses, where the wall faces the street, the drive rises at most 1 in 5 and the floor behind stays clear. Nothing of the facade runs across them: the trim at the foot of a wall leaves out every garage door.
- **Doors** (`item.doors`): street doors start shut, and one garage door per building rolls up when somebody comes near. The garage of a house in the suburbs has a door of its own (`&"garage"`): it rolls, tilts or swings by key E, and one in five is found open. Bathrooms, store rooms and flats start shut, living rooms and kitchens open, 40% of the other rooms open. Halls and elevators have none. `door["open"]` lasts as long as the tile's plan. An open leaf has no collision.
- **Moving about**: hallways are 1.8 to 2.5 m wide, doorways 1.3 m, the way into a public room 2.4 m or more. Furniture leaves at least 0.9 m free in front of it (0.55 m in rooms under 9 m²).
- **Entrances**: a lobby or reception is a room, not a hallway, and its desk faces whoever comes in. Large offices have an anteroom in front of the best room.
- **Kitchens you can see into**: a café or diner serves through an opening in the kitchen wall (`LevelPlan.hatches`). Single-storey shops, cafés and warehouses have their back rooms straight behind the front room.
- **Open plan**: most houses since 1980 have one large room for living, eating and cooking.
- A window that an inner wall or the stairs would cross slides along the facade to a clear spot, or is left out when there is none. The saved facade records keep their own positions.
- Stairs and elevator stand in the same spot on every floor. Buildings of three or more floors get an elevator when they are large enough.
- The layout generator tries up to 28 seeded plans and keeps the one with the lowest penalty for awkward rooms, wasted space, long corridors and missing rooms.
- Outdoor pieces keep clear of the road, entrances, ramps, walls and each other.
- **Power lines** run above ground in residential and industrial districts only, along one side of each street, with a pole at every corner and at most 32 m between poles. Wires never cross a plot, and carry on into the next tile.
- **Lamps** stand at corners and about every 28 m: on the side without poles, or on both sides downtown.
- **Bus stops** are only on avenues, at most one per direction and tile, and outside the centre only on every second tile.
- **Cathedral**: every city with an edge has one on the tile `region.cathedral_tile()`, in the periods whose kit has the pieces. It joins several plots, on an avenue when possible; the nave is open.
- **Fires** are quads that turn towards the viewer (`pixel/flame.gdshader`), one for each `flame_N` anchor of a piece. Outdoors the larger ones light the ground.
- **Boulevards** cut diagonally through the grid from corner to corner of a tile and carry on in the next: one line of tiles in four, each way. `region.streets(tile)` lists them with the avenues.
- **Roundabouts** stand where boulevards meet other streets (`region.roundabouts(tile)`), on level ground, with a fountain, statue or garden in the middle. Plots around them are cut back, and there are no signals or crosswalks.
- **Bent streets**: local streets swing out by 22 m in the middle of some tiles, and some neighbourhoods have a grid turned by 12 to 22 degrees.
- **Kinds of street** (`Region.WIDTHS`, half the road and the pavement on each side): highway with two lanes each way and a planted median, avenue, street, one-way lane, and footpath. A period can have its own widths in `District.LEVELS[...]["streets"]`. A city with cars has two highways; no other city has any. `region.streets(tile)` gives each piece of a street its `kind`, `half`, `walk` and `one_way`.
- **Dead ends**: in suburbs, gated, wealthy and trailer districts and housing projects some streets end in a turning circle, with a footpath on to the next street. No driveway opens onto a footpath.
- **Overpasses** (`region.flyovers(tile)`) carry a highway over an avenue or the other highway, with a lane beside each ramp for those who turn off. A sign over the highway names the street ahead.
- **Kerbs**: pavements lie 15 cm above the road in every period but the medieval, tribal and Stone Age. They drop to it at crossings and driveways (`plan.drops`), and driveways keep clear of junctions. Roads follow the ground without steps.
- **River**: a city of radius 2 or more has a river that winds from the mountains to the sea, one tile from the centre, with a street on each bank. The channel is part of the ground, 4.5 m below the street. `region.river_side(point)` is the distance from its middle. Whatever street crosses it does so on a bridge.
- **Sea**: one side of the city (`region.sea`) meets the ocean instead of the mountains. The ground falls away below the water (`region.bed_at(point)`, water at `Region.SEA`), with a harbour of quays, piers and a lighthouse at the river's mouth and a beach at the far end. Nobody digs ponds in such a city. The demo's player floats and climbs out over a quay wall with a jump.
- **Landings**: every 128 m along each bank of the river, and here and there along the harbour, steps lead from the quay down to a floating platform with a boat.
- **Goods**: `Furniture.GOODS` says what a shop sells, and `Kit.stocked` finds a shelf or display case with that on it, in another style if need be. Weapons are shown in armouries only. Where no case fits, the shop has none. Full shelves have up to 7,300 triangles, so from 7 m on a plain twin (`"far"` in the kit) stands in.
- **Places** (`city_places.gd`): every plot without a house gets a use. `Places.find` looks at its size and how one gets in, and picks from the list of its district (`"open"` in `District.DISTRICTS`): park, playground, court, garden, parking, service yard, storage, allotments, and woodland where nothing else fits. Ground inside a block joins a place on the street, or gets a lane of its own. Each use has a layout with an entrance, a path, a middle and edges; nothing is strewn about. `INSTEAD` names what a use becomes in periods that lack its pieces, and the map shows all of them.
- **Walls**: a district with a `"wall"` (military base, gated community) is fenced in by `Places.enclose`, with a gate where a street leaves. Streets inside end before the avenue, and nothing opens onto it.
- **Gas stations** have two drives, pumps under a canopy that is lit at night, a shop at the back and a price sign. A front with an open bay (anchors `bay_left` and `bay_right`) has a workshop behind it, with a gate, a car and tools. **Stadium and arena**: one of each in a large city, with two tiers of stands facing the field, an outer wall, a gate, ticket booths and floodlights; a jousting yard in the Middle Ages.
- **Woods** of 64 m (`Region.WOODS`) lie between the last street and the cliffs. Some streets go on through them to a barred tunnel.
- **Services**: `Services.population(region)` estimates the people from the districts (about 17,000 in a city of radius 3), and `Services.NEEDS` says how many of them share a school, a clinic, a grocery and so on. Each one goes to the tile that brings it closest to the people who still lack it (`region.needs(tile)`). Those with a `site` claim ground inside a block before the houses are built: town hall, school, college, hospital, fire station, stadium, arena, cemetery and gas station. The others move into the shop or office that suits them best. The map shows them in yellow.
- **Farms**: a country tile is four farms and nothing else (`Shapes.claim_farms`). `Grounds._farm` gives each a farmhouse, a barn, silos and a track, and three fields of one crop each, with rows of trees and fences along the roads. Farms lie on the tiles farthest from the sea. Crops can be walked through; from afar a field is a patch in the colour of its crop.
- **Suburbs**: `Shapes.PLANS` holds four house plans, repeated in six colour schemes. Where a plot is wide enough the house stands beside a garage or a cart shed (none in the Stone Age and tribal cities; a steep plot keeps just the driveway), and behind it a fence closes off a back yard with a deck, and often a pool and a shed.
- **Room to stand**: furniture is left out of a room when less than a tenth of its floor could still be reached (`Planner.LEFT_SHARE`).
- **Junctions**: signals where avenues meet, stop signs where a street meets an avenue, yield signs between streets, one sign with both names at every junction. Crossings and stop lines are painted where people or cars need them.
- **Ground**: commercial districts are paved wall to wall. Civic buildings get a paved forecourt and lawns, industry gravel or asphalt yards behind chain fences, homes grass with a path and often a driveway.
- **Businesses that fit** (`city_plans.gd`): `SIZES` has the least and the most floor space per business, and a cinema or theatre also needs a hall of 10 x 13.5 m, so the building chooses the trade and not the other way round. `VENUES` are the plans for places with an order of rooms: one comes into a cinema or theatre by the foyer with tickets and snacks, and only from there into the hall; a bank has a strongroom behind its vault door; a gym has changing rooms. The first few metres behind the street door of any public room stay free.
- **Towers**: what stands on a roof is moved to the widest place and made smaller until its foot is wholly on it (`Style._seat`), or left out.
- **Parking**: the floor space of a tile decides how many cars it brings. The least valuable plots are given up until about half of them can park off the street: a garage first where land is dear, car parks otherwise.
- **Age and purpose**: every building has a year. District and era give its style, with its own walls, windows, doors, cornices and roofs; its purpose adds shop signs and awnings, balconies and fire escapes, porticos or smokestacks.
- **Names and signs** (`city_brands.gd`): every business has a trade, a name that no other in the city has, a logo and a typeface that suits trade and period. The trade also decides what the shop sells (`bookshop`, `florist`, `salon` and so on in `Furniture.THEMES`). Its name stands on a board over the shop front or door, its logo on a sign across the pavement. Houses set back from the street have a sign on the lawn or on a pole, places people look for from afar one on the roof, and office towers their name at the top. Tribal and primitive signs show pictures only. To write on a blank sign, give its model a `boards` entry and call `Brands.label`. To add a trade, add a row to `Brands.TRADES`; to add a typeface, put the file in `fonts/`, name it in `Brands.FACES` and run `fonts/bake.gd`.
- The floor plans exist only in this layer. The interior records saved by Phase 12 keep their own rooms; the chair building's saved chair stays where the world says it is and the plan is drawn around it.
- Floors are convex solids. A capsule can snag on a triangle-mesh floor and stop dead.
- The generator sets a floor from the footprint's corners, so a hill can rise through the middle of it. The builder lowers a display-only copy of the terrain under open buildings.

## Periods and districts

```gdscript
const Kit = preload("res://addons/foundation/city/city_kit.gd")
Kit.use(&"western")     # before planning or building anything; also modern, primitive, tribal, wasteland, future, noir, medieval
```

One period is in use at a time, for the whole program. Call `await streamer.leave()` and free the old city before changing it, because its worker threads read the same tables. In the demo set `period`, or press P.

- **Modern** mixes three ages in every district: before 1940, 1940 to 1979 and since 1980, each with its own facades, street furniture and furniture inside.
- Every other period has four to seven looks per district. The Old West, Stone Age, Tribal and Medieval cities have dirt roads and no motor traffic; wagons stand at the kerb.
- A tile is one of 21 districts. All of them occur in a city of radius 3.
- What a period does not have is replaced (`Kit.SWAPS`), or left out. `Kit.FOREIGN` lists pieces of a period's kit that do not belong in it, such as factory chimneys in a medieval town.
- **The medieval town** (`"town_wall"` in `District.LEVELS`) has a wall with towers and a gatehouse for every street that leads out; only the harbour and the river open it. Farms, hovels and tents at the edge of the city lie outside. One castle stands on a hill 18 m high: a road up its front, a moat with a drawbridge, two wards, a hall to enter and three keeps. `Region.ramparts` and `Region.castle` hold both, `city_ramparts.gd` plans and places them. Stairs lead up to the walks on the walls.
- Furniture is chosen by type and by the style of the building; `city_furniture.gd` never names a model.

A room in `THEMES` takes `wall`, `some`, `center` and `fill`. `fill` is a list of zones from the entrance to the far end, `most` limits how often one group repeats. `near` and `far` pull wall groups towards the door or away from it. `desk` faces the door, `hatch` stands at a serving window. The first `must` entries of `wall` are what makes the room that room: they get their place before everything else, and a small room tries up to eight arrangements to hold them all. `focus` is for rooms where everybody looks one way: a `stage` across from the entrance, a `lead` before it and `rows` that face it, with an aisle.

Halls for the public take a few keys more. `focus` is the stage and what faces it: `Planner._place_focus` tries every wall, keeps the one with the most seats, and leaves the floor between them empty. A `rail` parts the audience from a court. `columns` carry the ceiling of rooms over 90 m², `trusses` or beams span a warehouse or a nave. Cells and toilet cubicles (`Kit.GATED`) have doors of their own, which open like all others. Cinemas and theatres (`Planner.DARK_ROOMS`) have no windows. Lamps follow the room: work lamps over a warehouse, chandeliers in a bank (`LAMP_SHAPES` in the builder).

`Planner.ROOMY` turns an oversized room for one person into a room for many. A single-storey hall of more than 200 m² in the streamed city is 4.6 m high, a theatre, warehouse or fire station 6 m (`Style.assign`).

To add a type of furniture, pack it, add a group in `city_furniture.gd` and name that group in a room. The tests fail for a type that nothing places, unless it is in their `WAITING` list: the insides of schools, courts and shops are in the kit but have no place yet.

### Pieces with fixed ways to fit

- **Room linings:** each period's `.json` has `finishes[age][kind]` with `walls` and `floors`, lists of names for `context.surface()`. Outside modern, the age is the period's own name. Kinds: `home`, `public` (shops, offices, classrooms), `grand` (lobbies, courts, halls), `work`, `wet` (kitchens, bathrooms, clinics) and `poor` (any room of a run-down house). Pick one of each per building, or per flat; any wall goes with any floor of the same kind.
- **`ceiling_lamp`** hangs from its `ceiling` anchor. **`wall_sconce`** has its origin on the wall face.
- **`interior_door`** fits a hole 1.3 m wide and 2.4 m high, names with `_double` one 2.4 m wide; names with `_open` have open leaves. `door_left` and `door_right` mark the clear opening. **`swing_door`** has the same sizes.
- **Doors in parts:** every facade, inner, swing and roller door also comes as `_frame`, `_leaf` and, for pairs, `_leaf_right` (before the `@` of an age: `_leaf@mid`). The origin of a leaf goes on the frame's anchor `hinge` or `hinge_right`; `opens` says how it moves (`swing`, `slide`, `lift`, `curtain`, `turn`, `vanish`, or `fixed` for barricades). `Kit.door_part` finds the names.
- **`hatch`** stands on the wall face towards the guests (z = 0), with y = 0 on the counter top. `open_left` (bottom) and `open_right` (top) are the corners of the hole: 2.6 m wide, or 1.6 m for `_narrow`, and 1.1 m high.
- **`church_door`** with `_open` in its name goes round a hole 1.3 m wide and 2.4 m high in a whole wall, `door_left` and `door_right` mark it. Its leaves stand 0.8 m into the room. The shut ones are 2.2 m wide.
- **`roundabout`** is the middle of a roundabout, about 12.5 m across, with a `foot` anchor.
- **Stands:** `stands`, `stands_corner`, `stands_upper` and `stands_upper_corner` of one look share a name: `stands_seated`, `stands_seated_corner`, `stands_seated_upper`, `stands_seated_upper_corner`. Join them at `join_left` and `join_right`. The upper tier goes right behind a lower one.
- **`crop_field`** is a seamless 8 x 8 m tile, **`tree_line`** an 8 m row.
- **Landmarks** (`city_dome` for a roof, `great_arch`, `great_statue`, `ferris_wheel`, `water_tower`, `observatory`, `stone_circle`, `giant_totem`, `tall_idol`, `keep_tower`) have a `foot` anchor.

## Update the kit

Run `tools/pack_city.sh` in ArtBench Workshop. It writes `exports/city_pack/` in about two minutes: a `.res` and `.json` per period for `kit/`, and `pixel.gd`, `pixel.gdshader`, `sprite.gdshader` and `patterns.res` for `pixel/`. Copy them here and run `--import`. Repack every period after changing the list of patterns, and copy the `kit/` and `pixel/` files together: rows shift when a pattern is added. Then run `kit/boards.gd` (usage is at the top of the file): it finds the sign boards and what each wall, roof and tower looks like from afar (`Kit.SEEN`). Workshop's `tests/check_pack.gd` checks that every stored pixel is one of the palette colours.

In a `.json`, a style has `looks`: each has its own `walls`, `roof`, `cladding`, `pieces`, `windows` (the same window with different things on it), `signs` and `corners` (fitted pieces for 90° and 135° corners of the trim; at other angles one wall runs on past the other). Homes that stand as models have the anchors `door_left`, `door_right` and `inner_0` onwards, the outline of the space inside. `Grounds.home_inside` reads them: the builder makes walls with a doorway from them, and the ground below is levelled. `"camps"` in `District.LEVELS` is the share of low buildings that such homes replace.

## Limits

- Buildings on wedge-shaped plots get a plain box or lose their thin end; a plot too small for that stays open ground.
- Only the lower floors of a tower can be entered; the floors above them are closed, with dark rooms behind the glass.
- **Skylines**: `District.LEVELS[...]["rise"]` is the most floors a building may have in a period (modern 36, future 44, noir 30, wasteland 26, western 7, medieval 5). `Style._raise` decides how a building grows: as a tower from one family of kit pieces (`"family"` in the `.json`) from the pavement to the crown, or by adding floors of its own walls, set back or not, up to about 13. A family needs at least `tower_wall` and `tower_entrance`; everything else (base, lobby, pier, corners, ledges, bands, top, crown) is used if it is there. A tower's walls have bays of 4 m by one storey; the rooms behind them get the same glass, and rooms without daylight get dark panes.
- **Streets of a period**: in `District.LEVELS`, `"crooked"` lets lanes run at an angle, `&"main"` under `"streets"` gives a town one main street along the river, and `"boards"` is the surface of its sidewalks downtown.
- **Rows**: `city_rows.gd` picks stretches of street where houses share walls (`"rows"` in the district's facts sets the share) and, in periods with cars, reserves ground for strip malls behind a car park (`"malls"`). Each house keeps its plot and record. Meta `"party"` holds its shared walls, which get no windows, doors or trim; `"row"` makes houses of one terrace alike; `"shop"` marks the units of a mall.
- **Ways in**: a house whose floor is 0.3 to 1.2 m above the pavement gets a stoop with a landing (`Planner._add_stoop`), others a porch. `Grounds._back_doors` offers places for a back door, and the floor plan takes one that leads into a public room. Other buildings have a back exit (`Grounds._exits`): up to three places at the rear or the sides, of which the floor plan takes the first that opens into a room a stranger may walk through, with a lamp and the bins beside it. Shops, cafés, offices and clinics of more than 180 m² whose plot reaches a second street get a delivery gate there, into their stockroom. Gates have a loading dock where the yard lies 0.55 to 1.12 m below the floor.
- `Style._dress_roof` gives every roof level what belongs on it: stairs and lift houses over their real shafts (`_ways_up`), plant, terraces, gardens, greenhouses, sawtooth or lantern lights on halls.
- Courtyards are open at the back (U, E): a footprint cannot have a hole, so there is no O shape.
- The seed decides the shapes, so a city differs from the one the same seed gave before they were added.
- The pixel art look is one shader (`pixel/pixel.gdshader`). A texture array holds each pattern once, a small palette holds five tones per colour, and the outlines come from distances to the edges stored in each corner. Everything outdoors shares one material, furniture and room walls two more, terrain and roads two.
- All surface colours come from a palette of 256 soft colours (`Duel`). `Surface.row_for` and `ground.gdshader` pick the nearest one, so any colour may be asked for. Light and fog then shade it. The greys of Duel lean towards violet, so stone, concrete and metal of the kit use neutral ones that the pack adds to the palette. Small flat pictures (vines, signs, hanging things) are the second surface of a mesh, drawn by `sprite.gdshader`.
- `Assets.set_lights` sets how bright lit things are and the light under street lamps. In the demo, L goes through day, dusk and night.
- **Lamps**: `city_lights.gd` holds 20 real lights and gives them to the lamps nearest to the camera, the first eight to street lamps (`Builder.LAMPS` sets the light of each type). Farther street lamps only show as pools on the ground, which fade out where the real light takes over. Their shadows are kept until something in reach changes, so no shader that casts shadows may use `TIME` (`sprite.gdshader` gets its time from the streamer), and all places in the shadow atlas have one size: with several sizes, lamps move between them in every frame.
- **Glass** mirrors the sky and a skyline (`glass.gdshaderinc`). On shop fronts, towers and shut houses it also shows a drawn room; open houses have real rooms behind clear panes. Shop fronts and tower walls need `"glass": [x0, y0, x1, y1, z]` in the kit's `.json`; mall fronts have theirs in `Kit.MALLS`. `Kit.unglazed` gives the same piece without its panes, since the builder puts clear ones into the wall.
- **Hidden parts**: buildings, floors and roofs are occluders, those of open houses with holes for windows and doors. Trim and things under 0.7 m throw no sun shadow, and suns skip furniture (`INDOOR_LAYER`).
- From about 60 m a window is a flat picture of two triangles (`_add_panes`); the real one stops at 100 m.
- Do not store shader data as half floats: Godot 4.7's Compatibility renderer passes on only half of the numbers.
- Windows of a building whose rooms are not loaded show dark rooms or drawn curtains.
- A few narrow or sharply tapered buildings have no room for stairs; only their ground floor can be entered.
- **Floor plans by purpose** (`city_plans.gd`): a list of rooms for the ground floor and one for the floors above, most important first, and what fills the rest. `"hall": false` lets the rooms open onto the first one, as in a medieval or tribal home. To add a service, give it an entry in `NEEDS`; rooms are names from `Furniture.THEMES`, and `Layout.BUILT_AS` says which plain room their walls and doors follow. `Furniture.NAMES` holds what a period calls a room.
- **Trim** (`city_trim.gd`): rooms in `FINE` get panelling and a cornice, those in `PLAIN` a cornice, those in `LAMPLIT` wall lamps. New homes keep bare walls. Panels stop at doors, hatches, low windows and tall furniture.
- What the city still lacks, and how to make it, is in [city_gaps_plan.md](city_gaps_plan.md).
- All upper floors of a building share one floor plan, with different furniture.
- House garages have a door that moves only where the house can be entered. Cart and wagon sheds have none.
- A worker thread that reads a mesh waits for the main thread. Code that waits for workers must call `RenderingServer.force_sync()` meanwhile, as `city_streamer.gd` does.
- Buildings with a steep or blocked entrance stay closed.
- Room walls and floors come from `finishes` in the kit (`LININGS` in `city_builder.gd` says which rooms count as wet, work or grand).
- Rooms have no baked light: they get a share of the sky (`INDOOR_SKY`) and the lamps near the camera.
- `Planner.plan()` and `Builder.build()` for a single area run on the calling thread and take several seconds.
- A streamed city takes roughly ten seconds before the first building can be entered, and uses up to four worker threads.
- Streamed ground collides as a height map, which can differ from the visible ground by up to 12 cm on slopes.
- Streaming under `--headless` can log `Initializing already initialized RID` or, rarely, crash: Godot 4.7's stand-in renderer does not guard mesh creation against threads. The real renderers do.
- Water has no current and no swimming animation. One can swim about 90 m out from the shore.
- A streamed city is not saved: it follows from its seed. Pinned chairs and authoring overrides belong to single areas.
- Cars are parked scenery; nothing drives.

## Streaming

| Ring | Distance | Holds |
| --- | --- | --- |
| far | 3 tiles around the player's own | coarse ground, streets, larger lawns and squares, trees of 16 triangles, and buildings as plain boxes in the colours of their walls and roofs |
| near | loads within 210 m, drops beyond 330 m | everything outdoors, with collision |
| inside | loads within 42 m, drops beyond 70 m | rooms, furniture, stairs and elevator of single buildings |

Work happens on worker threads; finished nodes join the scene 12 at a time until 2.5 ms of the frame are used. Old tiles are taken down piece by piece in what is left of that time, since freeing one at once takes up to 20 ms. Four threads are the useful maximum, because script threads share the engine's locks. The tile under the player always comes first, then the ones they are heading for. In the demo a player who outruns the loading waits instead of falling.

The city ends in woods, and behind them ground too steep to climb or a thicket, with an invisible wall at its foot.

## Test

Run `--import` once so the kit models exist, then `tests/run_city_tests.gd`. Add `-- --seed=42` to plan and walk only that city, and `--part=1/4` to split the walk over processes. The suite checks 200 made-up footprints, walks a physics capsule from the street through every room to the top floor of every open building, and rides every elevator. `--tile=0,0` does the same for one tile of the streamed city, climbs its parking garage and walks into every hut and tent.

`tests/run_streaming_tests.gd` checks the placement rules, street names and tile seams in every district, that every place has a free way in and that walls have a gate for each street and no gaps, then streams: it crosses the city at sprint speed, travels away and back, and tries to walk out of it. Then it changes the period and the city while they are still being built. `-- --only=streets`, `--only=stream` and `--only=periods` run one part.

The same suite checks in three cities of every period that only medieval towns have a wall and a castle, and that no street runs into the wall. `tests/run_city_tests.gd -- --period=medieval --tile=-2,-2` walks up to the castle, into its wards and along its wall. `tests/run_city_tests.gd -- --homes=1-40` checks only the rooms of many seeds, which finds what odd plots do to a floor plan.

`tests/run_water_tests.gd` checks the depth of the river and the sea, the bridges and piers, and lets a player fall into the river and climb out.

`tests/run_services_tests.gd` counts the services of a city against its people, compares that estimate with the homes really built, and checks that every service is there, open, furnished for its work and not too far from where people live. It also checks that every tile is divided into blocks without a gap, that rooms hold their essentials, that rows of seats face the stage, and that there are no lifts before the age of cars. It takes `--seed=42` and `--period=medieval`.

In the demo F flies, and F again drops the player where the camera is. The map in the corner is north up: orange buildings can be entered, grey ones are shut, yellow lines are avenues. M enlarges it and names the districts. Both suites take `--period=western` and so on; `--only=streets --part=1/4` checks every fourth district.
