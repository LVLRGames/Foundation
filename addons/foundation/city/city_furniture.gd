extends RefCounted

## What stands in which room. Groups name types of furniture and how they stand together; the pieces
## come from the furniture style of the building, and their real sizes decide the distances.

const Kit = preload("res://addons/foundation/city/city_kit.gd")

const GAP := 0.03
const FACING := 180.0

## Each piece is [type, rule, ...]:
## "row": beside the previous one, backs to the wall. "mid": in the middle of the group.
## "front", gap, yaw, [x...]: in front of everything so far, once per x.
## "behind", gap: at the back, looking the same way. "sides", [x as a share of the width...], yaw: on both long sides, yaw 180 looks inward.
## "on", x as a share of the width, index: on top of that piece. "rug": beneath the group.
## "hang", height: on the wall.
const WALL_GROUPS := {
	&"sofa": [["sofa", "row"], ["coffee_table", "front", 0.4, 0.0, [0.0]], ["rug", "rug"]],
	&"small_sofa": [["sofa", "row"]],
	&"armchair": [["armchair", "row"], ["side_table", "row"]],
	&"guest_chairs": [["guest_chair", "row"], ["side_table", "row"], ["guest_chair", "row"]],
	&"ottoman": [["ottoman", "row"]],
	&"bench": [["bench", "row"]],
	&"stool": [["stool", "row"]],
	&"tv": [["tv_stand", "row"], ["television", "on", 0.0, 0]],
	&"lamp": [["floor_lamp", "row"]],
	&"plant": [["potted_plant", "row"]],
	&"bookcase": [["bookcase", "row"]],
	&"cupboard": [["cupboard", "row"]],
	&"console": [["console_table", "row"], ["vessels", "on", 0.2, 0]],
	&"credenza": [["credenza", "row"], ["printer", "on", 0.22, 0]],
	&"dresser": [["dresser", "row"], ["light_source", "on", -0.3, 0]],
	&"wardrobe": [["wardrobe", "row"]],
	&"mirror": [["mirror", "row"]],
	&"clock": [["clock", "row"]],
	&"coats": [["coat_rack", "row"]],
	&"chest": [["chest", "row"]],
	&"music": [["music_player", "row"]],
	&"radio": [["radio_set", "row"]],
	&"altar": [["altar", "row"]],
	&"organ": [["organ", "row"]],
	&"font": [["font", "row"]],
	&"pulpit": [["pulpit", "row"]],
	&"piano": [["piano", "row"], ["stool", "front", 0.05, FACING, [0.0]]],
	&"hearth": [["hearth", "row"]],
	&"decor": [["wall_decor", "hang", 1.35]],
	&"shrine": [["shrine", "row"], ["rug", "front", 0.1, 0.0, [0.0]]],
	&"weapons": [["weapon_rack", "row"]],
	&"safe": [["safe", "row"]],
	&"bed_single": [["single_bed", "row"], ["nightstand", "row"], ["desk_lamp", "on", 0.0, 1]],
	&"bed_small": [["single_bed", "row"]],
	&"bed_double": [["double_bed", "row"], ["nightstand", "row"], ["desk_lamp", "on", 0.0, 1]],
	&"bed_king": [["nightstand", "row"], ["double_bed", "row"], ["nightstand", "row"], ["desk_lamp", "on", 0.0, 0], ["light_source", "on", 0.0, 2]],
	&"bunk": [["bunk_bed", "row"], ["chest", "row"]],
	&"bedroll": [["bedroll", "row"]],
	&"sleep_pod": [["sleep_pod", "row"]],
	&"kitchen_long": [["kitchen_counter", "row"], ["kitchen_sink", "row"], ["stove", "row"], ["microwave", "on", -0.2, 0]],
	&"kitchen_short": [["kitchen_sink", "row"], ["stove", "row"]],
	&"counter": [["kitchen_counter", "row"], ["vessels", "on", 0.25, 0]],
	&"iron_stove": [["iron_stove", "row"]],
	&"fridge": [["fridge", "row"]],
	&"icebox": [["icebox", "row"]],
	&"food_unit": [["food_unit", "row"]],
	&"toilet": [["toilet", "row"]],
	&"basin": [["washbasin", "row"]],
	&"tub": [["bathtub", "row"]],
	&"shower": [["shower", "row"]],
	&"bin": [["waste_bin", "row"]],
	&"laundry": [["laundry", "row"], ["laundry", "row"]],
	&"desk": [["desk", "row"], ["writing_set", "on", 0.1, 0], ["desk_lamp", "on", -0.35, 0], ["dining_chair", "front", 0.05, FACING, [0.0]]],
	&"computer": [["desk", "row"], ["monitor", "on", 0.0, 0], ["office_chair", "front", 0.05, FACING, [0.0]]],
	&"corner": [["corner_desk", "row"], ["laptop", "on", -0.2, 0], ["office_chair", "front", 0.05, FACING, [0.3]]],
	&"standing": [["standing_desk", "row"], ["laptop", "on", 0.0, 0], ["drafting_chair", "front", 0.05, FACING, [0.0]]],
	&"boss": [["executive_chair", "row"], ["executive_desk", "front", 0.1, FACING, [0.0]], ["laptop", "on", 0.0, 1], ["desk_lamp", "on", 0.36, 1], ["guest_chair", "front", 0.3, FACING, [-0.55, 0.55]]],
	&"files": [["filing_cabinet", "row"], ["filing_cabinet", "row"]],
	&"copier": [["copier", "row"]],
	&"cooler": [["water_cooler", "row"]],
	&"whiteboard": [["whiteboard", "row"]],
	&"menu": [["menu_board", "row"]],
	&"vending": [["vending_machine", "row"]],
	&"servers": [["server_rack", "row"], ["server_rack", "row"]],
	&"console_desk": [["control_console", "row"], ["office_chair", "front", 0.05, FACING, [0.0]]],
	&"generator": [["generator", "row"]],
	&"core": [["power_core", "row"]],
	&"still": [["water_still", "row"]],
	&"hydroponics": [["hydroponics", "row"]],
	&"robot": [["robot", "row"]],
	&"craft": [["craft_frame", "row"]],
	&"drying": [["drying_rack", "row"]],
	&"saddle": [["saddle_stand", "row"]],
	&"workbench": [["workbench", "row"], ["stool", "front", 0.05, FACING, [0.0]]],
	&"lab_bench": [["lab_bench", "row"], ["microscope", "on", 0.2, 0], ["drafting_chair", "front", 0.05, FACING, [0.0]]],
	&"fume_hood": [["fume_hood", "row"]],
	&"cart": [["utility_cart", "row"]],
	&"lockers": [["lockers", "row"]],
	&"rack": [["storage_rack", "row"]],
	&"cargo": [["cargo", "row"]],
	&"exam": [["exam_table", "row"]],
	&"hospital": [["hospital_bed", "row"], ["iv_stand", "row"]],
	&"med_pod": [["med_pod", "row"]],
	&"screen": [["privacy_screen", "row"]],
	&"waiting_row": [["waiting_row", "row"]],
	&"checkout": [["storage_rack", "row"], ["checkout", "front", 0.9, 0.0, [0.0]]],
	&"case": [["display_case", "row"]],
	&"drinks": [["drinks_fridge", "row"]],
	&"rail": [["clothes_rail", "row"]],
	&"bar": [["back_bar", "row"], ["bar_counter", "front", 0.9, 0.0, [0.0]], ["bar_stool", "front", 0.05, FACING, [-0.8, 0.0, 0.8]]],
	&"cafe_bar": [["cupboard", "row"], ["bar_counter", "front", 0.9, 0.0, [0.0]], ["bar_stool", "front", 0.05, FACING, [-0.8, 0.0, 0.8]]],
	&"teller": [["safe", "row"], ["reception_desk", "front", 1.0, 0.0, [0.0]]],
	&"slots": [["slot_machine", "row"], ["slot_machine", "row"], ["slot_machine", "row"], ["bar_stool", "front", 0.05, FACING, [-0.75, 0.0, 0.75]]],
	&"arcade": [["arcade", "row"], ["arcade", "row"]],
	&"treadmills": [["treadmill", "row"], ["treadmill", "row"]],
	&"bikes": [["exercise_bike", "row"], ["exercise_bike", "row"]],
	&"dumbbells": [["dumbbell_rack", "row"], ["dumbbell_rack", "row"]],
	&"squat_rack": [["squat_rack", "row"]],
	&"cables": [["cable_machine", "row"]],
	&"treadmill_plain": [["gym_treadmill", "row"]],
	&"golf_clubs": [["gym_clubs", "row"]],
	&"open_kitchen": [["kitchen_counter", "row"], ["kitchen_sink", "row"], ["stove", "row"], ["fridge", "row"], ["kitchen_island", "front", 1.1, 0.0, [0.0]], ["bar_stool", "front", 0.05, FACING, [-0.45, 0.45]]],
	&"ranges": [["fryer", "row"], ["range_hood", "row"], ["prep_table", "row"]],
	&"range": [["range_hood", "row"]],
	&"wash_up": [["dish_sink", "row"]],
	&"pizza_oven": [["pizza_oven", "row"]],
	&"cold_store": [["tall_freezer", "row"]],
	&"chest_freezer": [["chest_freezer", "row"]],
	&"pass": [["kitchen_counter", "row"]],
	&"serving_bar": [["bar_counter", "front", 1.0, 0.0, [0.0]], ["bar_stool", "front", 0.05, FACING, [-0.8, 0.0, 0.8]]],
	&"secretary": [["office_chair", "row"], ["desk", "front", 0.08, 0.0, [0.0]], ["monitor", "on", 0.0, 1]],
	&"stage_big": [["speaker_stack", "row"], ["stage", "row"], ["speaker_stack", "row"]],
	&"stage": [["stage", "row"]],
	&"speakers": [["speaker_stack", "row"]],
	&"totem": [["totem", "row"]],
	&"drums": [["drums", "row"], ["stool", "front", 0.05, FACING, [0.0]]],
	&"blackboard": [["blackboard", "row"], ["teacher_desk", "front", 0.9, 0.0, [0.0]]],
	&"judge": [["judge_bench", "row"]],
	&"witness": [["witness_stand", "row"]],
	&"jury": [["jury_box", "row"]],
	&"throne": [["throne", "row"]],
	&"cell": [["bedroll", "row"], ["cell_bars", "front", 1.0, 0.0, [0.0]]],
	&"booking": [["booking_counter", "row"]],
	&"evidence": [["evidence_board", "row"]],
	&"gear": [["gear_rack", "row"], ["gear_rack", "row"]],
	&"books": [["library_shelf", "row"], ["library_shelf", "row"]],
	&"book_pile": [["book_pile", "row"]],
	&"order": [["order_counter", "row"]],
	&"trade": [["trade_counter", "row"]],
	&"bread": [["bakery_case", "row"]],
	&"meat": [["butcher_counter", "row"]],
	&"produce": [["produce_stand", "row"], ["produce_stand", "row"]],
	&"potions": [["potion_shelf", "row"], ["potion_shelf", "row"]],
	&"sitting": [["public_benches", "row"]],
}
const CENTER_GROUPS := {
	&"dining": [["dining_table", "mid"], ["vessels", "on", 0.0, 0], ["dining_chair", "sides", [-0.25, 0.25], FACING]],
	&"conference": [["conference_table", "mid"], ["office_chair", "sides", [-0.32, 0.0, 0.32], FACING]],
	&"council": [["conference_table", "mid"], ["light_source", "on", 0.0, 0], ["bench", "sides", [-0.24, 0.24], FACING]],
	&"bistro": [["cafe_table", "mid"], ["dining_chair", "sides", [0.0], FACING]],
	&"booths": [["cafe_table", "mid"], ["booth", "sides", [0.0], FACING]],
	&"island": [["kitchen_island", "mid"], ["bar_stool", "front", 0.05, FACING, [-0.4, 0.4]]],
	&"reception": [["reception_desk", "mid"], ["monitor", "on", 0.2, 0], ["office_chair", "behind", 0.1]],
	&"doorman": [["reception_desk", "mid"], ["desk_lamp", "on", 0.3, 0], ["office_chair", "behind", 0.1]],
	&"rower": [["rowing_machine", "mid"]],
	&"bench_press": [["bench_press", "mid"]],
	&"leg_press": [["leg_press", "mid"]],
	&"mats": [["gym_mat", "mid"]],
	&"boxing": [["punching_bag", "mid"]],
	&"prep": [["prep_table", "mid"]],
	&"weights": [["gym_weights", "mid"]],
	&"punch_bag": [["gym_bag", "mid"]],
	&"lab_island": [["lab_bench", "mid"], ["microscope", "on", -0.2, 0], ["drafting_chair", "front", 0.05, FACING, [0.3]]],
	&"desk_pair": [["partition", "mid"], ["desk", "sides", [0.0], 0.0], ["monitor", "on", 0.0, 1], ["monitor", "on", 0.0, 2], ["office_chair", "sides", [0.0], FACING]],
	&"lounge": [["coffee_table", "mid"], ["armchair", "sides", [0.0], FACING], ["rug", "rug"]],
	&"shelving": [["shop_shelving", "mid"]],
	&"clothes": [["clothes_rail", "mid"]],
	&"gaming": [["gaming_table", "mid"], ["bar_stool", "sides", [-0.25, 0.25], FACING]],
	&"pool": [["pool_table", "mid"]],
	&"map": [["map_table", "mid"], ["stool", "sides", [0.0], FACING]],
	&"holo": [["holo_table", "mid"], ["stool", "sides", [0.0], FACING]],
	&"seats": [["theatre_seats", "mid"]],
	&"pews": [["bench", "mid"]],
	&"church_pews": [["pew", "mid"]],
	&"fire": [["fire_pit", "mid"], ["stool", "sides", [0.0], FACING]],
	&"sick_bed": [["hospital_bed", "mid"]],
	&"cargo_stack": [["cargo", "mid"]],
	&"pallets": [["pallets_sacks", "mid"]],
	&"drum_stack": [["pallets_drums", "mid"]],
	&"crates": [["pallets_crates", "mid"]],
	&"pupils": [["pupil_desk", "mid"]],
	&"pupil_row": [["pupil_desk", "row"], ["pupil_desk", "row"], ["pupil_desk", "row"]],
	&"engine": [["service_vehicle_fire_engine", "mid"]],
	&"audience": [["public_benches", "mid"]],
	&"canteen": [["canteen_table", "mid"]],
	&"stacks": [["library_shelf", "mid"]],
	&"tills": [["till_belt", "mid"]],
	&"market": [["produce_stand", "mid"]],
}

## `center` takes the first group that fits. `wall` places every entry; a list is a choice between
## sizes. `some` adds a few of its entries, others in every room. `fill` repeats groups over the rest of
## a large room, one list for each zone from the entrance to the far end, `most` times at most.
## `desk` faces whoever comes in. `near` and `far` name wall groups that keep to the door or away from it.
## `hatch` stands at a serving window; the wall groups in `instead` are left out then.
const THEMES := {
	&"hall": {"label": "Hall", "wall": [&"bench", &"coats", &"mirror"], "some": [&"console", &"plant", &"clock", &"decor"]},
	&"lobby": {"label": "Lobby", "desk": &"doorman", "wall": [&"bench", &"plant", &"small_sofa"], "some": [&"guest_chairs", &"coats", &"clock", &"decor", &"console"]},
	&"reception": {"label": "Reception", "desk": &"reception", "wall": [&"waiting_row", &"plant", &"small_sofa", &"decor"], "some": [&"coats", &"clock", &"lamp", &"cooler", &"guest_chairs"]},
	&"anteroom": {"label": "Anteroom", "wall": [&"secretary", &"guest_chairs"], "some": [&"plant", &"files", &"clock", &"decor", &"coats"]},
	&"great_room": {"label": "Living room and kitchen", "wall": [[&"open_kitchen", &"kitchen_long", &"kitchen_short"], &"tv", &"sofa", &"bookcase"], "some": [&"plant", &"lamp", &"armchair", &"decor", &"console", &"music"],
		"far": [&"open_kitchen"], "near": [&"sofa"], "fill": [[&"lounge"], [&"dining", &"bistro"]], "most": 3},
	&"galley": {"label": "Kitchen", "hatch": &"pass", "wall": [[&"ranges", &"range"], &"wash_up", [&"cold_store", &"fridge"], &"rack"], "some": [&"bin", &"pizza_oven", &"chest_freezer", &"icebox", &"cupboard"], "fill": [[&"prep"]], "most": 3},
	&"corridor": {"label": "Corridor"},
	&"passage": {"label": "Passage"},
	&"stairs": {"label": "Stairs"},
	&"elevator": {"label": "Elevator"},
	&"living": {"label": "Living room", "center": [&"lounge"], "wall": [&"tv", [&"sofa", &"small_sofa"], &"bookcase", &"lamp"], "some": [&"plant", &"armchair", &"ottoman", &"console", &"decor", &"clock", &"music", &"piano", &"hydroponics", &"robot"]},
	&"living_kitchen": {"label": "Living room and kitchen", "center": [&"bistro"], "wall": [[&"kitchen_long", &"kitchen_short"], &"fridge", [&"sofa", &"small_sofa"], &"tv"], "some": [&"plant", &"lamp", &"decor", &"radio"]},
	&"studio": {"label": "Studio", "wall": [&"bed_double", &"kitchen_short", &"fridge", &"wardrobe", &"armchair", &"tv"], "some": [&"decor", &"bin", &"lamp", &"chest"]},
	&"dining": {"label": "Dining room", "center": [&"dining", &"bistro"], "wall": [&"credenza", &"plant"], "some": [&"cupboard", &"decor", &"clock", &"lamp"]},
	&"kitchen": {"label": "Kitchen", "center": [&"island"], "wall": [[&"kitchen_long", &"kitchen_short"], &"fridge", &"counter", &"cupboard"], "some": [&"bin", &"iron_stove", &"icebox", &"food_unit"]},
	&"bedroom": {"label": "Bedroom", "wall": [[&"bed_king", &"bed_double"], &"wardrobe", &"dresser"], "some": [&"armchair", &"mirror", &"lamp", &"ottoman", &"decor", &"chest"]},
	&"small_bedroom": {"label": "Bedroom", "wall": [[&"bed_double", &"bed_single"], &"wardrobe", &"desk"], "some": [&"decor", &"chest", &"mirror", &"bookcase"]},
	&"guest_room": {"label": "Guest room", "wall": [&"bed_single", &"dresser"], "some": [&"plant", &"decor", &"chest", &"armchair"]},
	&"study": {"label": "Study", "wall": [[&"boss", &"corner", &"computer"], &"bookcase", &"files"], "some": [&"armchair", &"decor", &"lamp", &"safe"]},
	&"bathroom": {"label": "Bathroom", "wall": [&"toilet", &"basin", [&"tub", &"shower"]], "some": [&"bin", &"mirror"]},
	&"ensuite": {"label": "Bathroom", "wall": [&"toilet", &"basin", &"shower"], "some": [&"bin"]},
	&"wc": {"label": "Toilet", "wall": [&"toilet", &"basin"]},
	&"laundry": {"label": "Laundry", "wall": [&"laundry", &"rack", &"cupboard"], "some": [&"bin", &"drying"]},
	&"storage": {"label": "Storage", "wall": [&"rack", &"lockers"], "some": [&"cargo", &"chest", &"cart", &"bedroll", &"servers"]},
	&"open_office": {"label": "Open office", "wall": [&"copier", &"whiteboard", &"files", &"plant", &"cooler"], "some": [&"standing", &"corner", &"credenza", &"bin", &"vending", &"decor", &"servers"], "fill": [[&"desk_pair"], [&"desk_pair"], [&"desk_pair"], [&"lounge", &"bistro"]]},
	&"office": {"label": "Office", "wall": [[&"boss", &"corner", &"computer"], &"files", &"bookcase"], "some": [&"credenza", &"plant", &"decor", &"lamp", &"bin"]},
	&"meeting": {"label": "Meeting room", "center": [&"conference", &"dining", &"bistro"], "wall": [&"whiteboard", &"credenza"], "some": [&"plant", &"tv", &"decor"]},
	&"break_room": {"label": "Break room", "center": [&"dining", &"bistro"], "wall": [&"kitchen_short", &"fridge", &"cooler"], "some": [&"small_sofa", &"vending", &"bin", &"decor"]},
	&"waiting": {"label": "Waiting room", "wall": [&"waiting_row", &"waiting_row", &"cooler", &"waiting_row"], "some": [&"plant", &"menu", &"clock", &"decor"]},
	&"exam": {"label": "Examination room", "wall": [&"exam", &"basin", &"computer", &"cart", &"screen"], "some": [&"cupboard", &"bin", &"stool"]},
	&"lab": {"label": "Laboratory", "center": [&"lab_island"], "wall": [&"lab_bench", &"fume_hood", &"cupboard", &"cart"], "some": [&"drinks", &"lockers", &"bin", &"basin"]},
	&"shop": {"label": "Shop floor", "wall": [&"checkout", &"drinks", &"case", &"rack", &"menu"], "some": [&"vending", &"case", &"mirror", &"rail", &"decor"], "near": [&"checkout"], "fill": [[&"clothes"], [&"shelving"], [&"shelving"]]},
	&"cafe": {"label": "Café", "wall": [&"cafe_bar", &"drinks", &"menu", &"plant"], "some": [&"music", &"vending", &"decor", &"coats", &"iron_stove"], "far": [&"cafe_bar"], "hatch": &"serving_bar", "instead": [&"cafe_bar"], "fill": [[&"booths"], [&"bistro"], [&"dining", &"bistro"]]},
	&"stock": {"label": "Stock room", "wall": [&"rack", &"rack", &"cargo", &"lockers"]},
	&"warehouse": {"label": "Warehouse floor", "wall": [&"rack", &"workbench", &"rack", &"lockers", &"rack"], "some": [&"generator", &"cart", &"saddle", &"craft"], "fill": [[&"pallets"], [&"drum_stack", &"crates"], [&"cargo_stack"]]},
	# Venues, see District.VENUES.
	&"casino": {"label": "Casino", "wall": [&"bar", &"slots", &"slots", &"safe"], "some": [&"decor", &"plant", &"music"], "far": [&"bar"], "fill": [[&"gaming"], [&"gaming"], [&"pool"]]},
	&"arcade": {"label": "Games room", "wall": [&"arcade", &"arcade", &"vending", &"arcade", &"music"], "some": [&"small_sofa", &"decor", &"slots"], "fill": [[&"pool"], [&"gaming"]]},
	&"theatre": {"label": "Theatre", "wall": [[&"stage_big", &"stage"], &"piano", &"speakers"], "some": [&"decor", &"drums", &"coats"], "far": [&"stage_big", &"stage"], "fill": [[&"seats"]]},
	&"saloon": {"label": "Bar", "wall": [&"bar", &"piano", &"slots"], "some": [&"decor", &"iron_stove", &"music", &"coats", &"hearth"], "far": [&"bar"], "fill": [[&"bistro"], [&"gaming", &"bistro"], [&"pool"]]},
	&"bank": {"label": "Bank hall", "wall": [&"teller", &"bench", &"desk", &"clock", &"safe"], "some": [&"decor", &"plant", &"weapons", &"guest_chairs"]},
	&"gym": {"label": "Gym", "desk": &"reception", "wall": [&"treadmills", &"mirror", &"bikes", &"dumbbells", &"lockers", &"squat_rack", &"mirror", &"cables", &"cooler"], "some": [&"speakers", &"vending", &"golf_clubs", &"treadmill_plain", &"bench"],
		"near": [&"cooler", &"treadmills", &"bikes"], "far": [&"dumbbells", &"squat_rack"], "fill": [[&"rower", &"mats"], [&"leg_press", &"mats", &"weights"], [&"bench_press", &"boxing", &"punch_bag"]], "most": 4},
	&"nave": {"label": "Nave", "wall": [&"altar", &"organ", &"font", &"pulpit"], "some": [&"decor", &"plant"], "far": [&"altar", &"organ", &"pulpit"], "near": [&"font"], "fill": [[&"church_pews"]]},
	&"shrine": {"label": "Chapel", "wall": [&"shrine", &"piano"], "some": [&"decor", &"hearth", &"plant"], "far": [&"shrine"], "fill": [[&"pews"]]},
	&"control_room": {"label": "Control room", "center": [&"holo", &"map"], "wall": [&"console_desk", &"console_desk", &"servers", &"generator", &"radio"], "some": [&"whiteboard", &"robot", &"core", &"weapons", &"lockers"], "fill": [[&"map"]]},
	&"bunk_room": {"label": "Bunk room", "wall": [&"bunk", &"bunk", &"lockers", &"bench"], "some": [&"weapons", &"decor", &"radio", &"stool"]},
	&"mess": {"label": "Mess", "center": [&"dining", &"bistro"], "wall": [&"kitchen_short", &"bunk", &"cupboard"], "some": [&"cooler", &"decor", &"radio"]},
	&"laboratory": {"label": "Research laboratory", "center": [&"lab_island"], "wall": [&"fume_hood", &"lab_bench", &"cupboard", &"servers"], "some": [&"robot", &"cart", &"bin", &"standing"], "fill": [[&"lab_island"]]},
	&"med_bay": {"label": "Medical bay", "wall": [&"med_pod", &"hospital", &"hospital", &"basin", &"screen", &"cart"], "some": [&"cupboard", &"stool", &"drinks"], "fill": [[&"sick_bed"]]},
	# Rooms of Services.NEEDS.
	&"classroom": {"label": "Classroom", "wall": [&"blackboard", &"bookcase"], "some": [&"book_pile", &"lockers", &"decor", &"clock"], "far": [&"blackboard"], "fill": [[&"pupil_row"], [&"pupil_row", &"pupils"]], "most": 24},
	&"lecture_hall": {"label": "Lecture hall", "wall": [&"blackboard", &"books"], "some": [&"book_pile", &"decor", &"coats"], "far": [&"blackboard"], "fill": [[&"audience"]], "most": 18},
	&"canteen": {"label": "Canteen", "wall": [&"order", &"drinks", &"bin"], "some": [&"menu", &"decor", &"cooler"], "far": [&"order"], "fill": [[&"canteen"]], "most": 8},
	&"council_chamber": {"label": "Council chamber", "wall": [[&"judge", &"throne"], &"weapons"], "some": [&"decor", &"clock", &"plant"], "far": [&"throne", &"judge"], "fill": [[&"audience"], [&"audience"], [&"conference", &"council"]], "most": 14},
	&"courtroom": {"label": "Courtroom", "wall": [&"judge", &"witness", &"jury"], "some": [&"decor", &"clock", &"files"], "far": [&"judge", &"witness"], "fill": [[&"audience"]], "most": 12},
	&"cells": {"label": "Cells", "wall": [&"cell", &"cell", &"cell"], "some": [&"bench", &"lockers"]},
	&"squad_room": {"label": "Squad room", "wall": [&"booking", &"evidence", &"files", &"lockers", &"weapons"], "some": [&"cooler", &"radio", &"clock", &"coats"], "near": [&"booking"], "fill": [[&"desk_pair"]], "most": 5},
	&"engine_hall": {"label": "Engine hall", "center": [&"engine"], "wall": [&"gear", &"lockers", &"gear", &"workbench", &"radio"], "some": [&"generator", &"bench", &"clock"]},
	&"library": {"label": "Library", "wall": [&"order", &"books", &"books", &"computer", &"books"], "some": [&"book_pile", &"armchair", &"lamp", &"clock"], "near": [&"order"], "fill": [[&"dining", &"bistro"], [&"stacks"], [&"stacks"]]},
	&"post_office": {"label": "Post office", "wall": [[&"trade", &"order"], &"cargo", &"rack", &"sitting"], "some": [&"clock", &"menu", &"plant", &"safe"], "far": [&"trade", &"order"], "fill": [[&"audience"]], "most": 4},
	&"supermarket": {"label": "Supermarket", "wall": [&"meat", &"produce", &"drinks", &"bread", &"drinks", [&"order", &"trade"]], "some": [&"vending", &"menu", &"rack"], "near": [&"order", &"trade", &"produce"], "far": [&"meat"], "fill": [[&"tills", &"market"], [&"shelving"], [&"shelving"], [&"shelving"]]},
	&"bakery": {"label": "Bakery", "wall": [&"bread", [&"order", &"trade"], &"rack", &"bread"], "some": [&"menu", &"drinks", &"plant"], "far": [&"order", &"trade", &"bread"], "fill": [[&"bistro"]], "most": 4},
	&"pharmacy": {"label": "Pharmacy", "wall": [[&"order", &"trade"], &"potions", &"potions", &"waiting_row"], "some": [&"drinks", &"cooler", &"plant", &"case"], "far": [&"order", &"trade", &"potions"], "near": [&"waiting_row"], "fill": [[&"shelving"]], "most": 6},
	# Rooms of other periods, see District.LEVELS.
	&"parlour": {"label": "Parlour", "center": [&"lounge"], "wall": [&"hearth", &"piano", [&"sofa", &"small_sofa"], &"clock"], "some": [&"bookcase", &"armchair", &"decor", &"weapons", &"console"]},
	&"homestead": {"label": "Homestead", "center": [&"dining", &"bistro"], "wall": [&"hearth", &"bed_small", &"chest", &"laundry"], "some": [&"bench", &"decor", &"iron_stove", &"icebox", &"drying", &"bedroll"]},
	&"cave": {"label": "Fireside", "center": [&"fire"], "wall": [&"bedroll", &"bedroll", &"drying", &"craft", &"chest"], "some": [&"decor", &"totem", &"weapons", &"drums"]},
	&"great_hall": {"label": "Great hall", "center": [&"council", &"fire"], "wall": [&"hearth", &"totem", &"drums", &"weapons"], "some": [&"decor", &"shrine", &"bench", &"craft"], "fill": [[&"lounge"]]},
	&"den": {"label": "Sleeping place", "wall": [[&"bed_double", &"bed_small"], &"bedroll", &"chest"], "some": [&"decor", &"drying", &"craft", &"weapons", &"ottoman"]},
	&"tack_room": {"label": "Tack room", "wall": [&"saddle", &"laundry", &"rack"], "some": [&"chest", &"still", &"craft"]},
	&"shelter": {"label": "Shelter", "center": [&"map", &"fire"], "wall": [&"bunk", &"generator", &"still", &"radio", &"cargo"], "some": [&"weapons", &"hydroponics", &"decor", &"chest"]},
	&"still": {"label": "Water room", "wall": [&"still", &"generator", &"hydroponics", &"rack"], "some": [&"cargo", &"drying", &"core"]},
	&"habitat": {"label": "Habitat", "center": [&"bistro"], "wall": [&"sleep_pod", &"food_unit", &"hydroponics", &"robot"], "some": [&"clock", &"decor", &"tv", &"lockers"]},
	&"pod_room": {"label": "Sleeping pod", "wall": [&"sleep_pod", &"lockers", &"desk"], "some": [&"decor", &"mirror", &"robot"]},
	&"holo_room": {"label": "Holo room", "center": [&"holo"], "wall": [&"console_desk", &"servers"], "some": [&"plant", &"decor", &"robot", &"small_sofa"]},
	&"core_room": {"label": "Core room", "wall": [&"core", &"laundry", &"generator"], "some": [&"rack", &"robot", &"hydroponics"]},
}


## Places a group in its own frame, z = 0 at the wall or the middle: [asset, x, z, yaw, y, scale, solid].
## Pieces taller than `room` are shrunk to it. Empty when the style lacks what the group is about.
static func arrange(group: Array, style: String, pick: int, room: float) -> Array[Array]:
	var out: Array[Array] = []
	var sizes: Array[Vector3] = []
	var depth := 0.0
	var width := 0.0
	for entry: Array in group:
		var asset := Kit.furniture(entry[0], style, pick)
		if asset.is_empty():
			asset = Kit.one_of(StringName(entry[0]), pick)
		if asset.is_empty():
			if out.is_empty():
				return out
			# Keeps the numbers that "on" refers to.
			if entry[1] == "row":
				return [] as Array[Array]
			continue
		var scale := minf(1.0, room / Kit.SIZES[asset].y)
		var size: Vector3 = Kit.SIZES[asset] * scale
		var before := out.size()
		match entry[1]:
			"row":
				# The row grows to the right and moves left by half, so it stays centred.
				var step := size.x + (GAP if width > 0.0 else 0.0)
				for piece in out:
					piece[1] -= step * 0.5
				width += step
				out.append([asset, (width - size.x) * 0.5, GAP + size.z * 0.5, 0.0, 0.0, scale, true])
				depth = maxf(depth, GAP + size.z)
			"mid":
				out.append([asset, 0.0, 0.0, 0.0, 0.0, scale, true])
				depth = size.z * 0.5
				width = size.x
			"front":
				for x: float in entry[4]:
					out.append([asset, x, depth + entry[2] + size.z * 0.5, entry[3], 0.0, scale, not Kit.FLAT.has(asset)])
				depth += entry[2] + size.z
			"behind":
				out.append([asset, 0.0, -(sizes[0].z * 0.5 + entry[2] + size.z * 0.5), 0.0, 0.0, scale, true])
			"sides":
				for x: float in entry[2]:
					for side: float in [1.0, -1.0]:
						out.append([asset, x * width, side * (depth + GAP + size.z * 0.5), entry[3] + (0.0 if side > 0.0 else 180.0), 0.0, scale, true])
				depth += GAP + size.z
			"on":
				if entry[3] < out.size():
					var below: Array = out[entry[3]]
					var top: Array = Kit.PIECES[below[0]]["anchors"].get("support", [0.0, sizes[entry[3]].y, 0.0])
					var turn := Vector3(entry[2] * sizes[entry[3]].x, 0.0, 0.0).rotated(Vector3.UP, deg_to_rad(below[3]))
					out.append([asset, below[1] + turn.x, below[2] + turn.z, below[3], top[1] * below[5], scale, false])
			"rug":
				out.append([asset, 0.0, maxf(size.z * 0.5 + GAP, depth * 0.5 + 0.1) if group[0][1] == "row" else 0.0, 0.0, 0.0, scale, false])
			"hang":
				out.append([asset, 0.0, GAP * 0.5 + size.z * 0.5, 0.0, entry[2], scale, true])
				depth = size.z
		for index in out.size() - before:
			sizes.append(size)
	return out
