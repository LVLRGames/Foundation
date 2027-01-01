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
## "line", gap, count: in front of everything so far, joined side by side. "at", [x...], z, yaw, height: there, by its
## origin; "back", [x...], z: with its back there. A number after "row" makes the piece smaller.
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
	&"flowers": [["planter", "row"], ["potted_plant", "row"]],
	&"styling": [["mirror", "row"], ["guest_chair", "front", 0.55, FACING, [0.0]]],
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
	&"cells_2": [["cell_wall", "at", [-2.0, 0.0, 2.0], 1.06, 90.0], ["cell_wall_corner", "at", [-2.0, 0.0, 2.0], 2.32, 0.0], ["cell_gate", "at", [-1.0, 1.0], 2.32, 0.0],
		["bedroll", "back", [-1.35, 0.65], 0.05], ["toilet", "back", [-0.35, 1.65], 0.05]],
	&"cells_3": [["cell_wall", "at", [-3.0, -1.0, 1.0, 3.0], 1.06, 90.0], ["cell_wall_corner", "at", [-3.0, -1.0, 1.0, 3.0], 2.32, 0.0], ["cell_gate", "at", [-2.0, 0.0, 2.0], 2.32, 0.0],
		["bedroll", "back", [-2.35, -0.35, 1.65], 0.05], ["toilet", "back", [-1.35, 0.65, 2.65], 0.05]],
	&"tellers_2": [["filing_cabinet", "row"], ["filing_cabinet", "row"], ["teller_line", "line", 1.3, 2], ["office_chair", "at", [-1.0, 1.0], 1.6, 0.0]],
	&"tellers_3": [["filing_cabinet", "row"], ["safe", "row"], ["filing_cabinet", "row"], ["teller_line", "line", 1.3, 3], ["office_chair", "at", [-2.0, 0.0, 2.0], 1.6, 0.0]],
	&"tellers_4": [["filing_cabinet", "row"], ["filing_cabinet", "row"], ["safe", "row"], ["filing_cabinet", "row"], ["filing_cabinet", "row"], ["teller_line", "line", 1.3, 4], ["office_chair", "at", [-3.0, -1.0, 1.0, 3.0], 1.6, 0.0]],
	&"cubicle": [["toilet_cubicle", "at", [0.0], 0.03, 0.0], ["cubicle_end", "at", [0.6], 0.03, 0.0]],
	&"cubicles_2": [["toilet_cubicle", "at", [-0.6, 0.6], 0.03, 0.0], ["cubicle_end", "at", [1.2], 0.03, 0.0]],
	&"cubicles_3": [["toilet_cubicle", "at", [-1.2, 0.0, 1.2], 0.03, 0.0], ["cubicle_end", "at", [1.8], 0.03, 0.0]],
	&"urinals": [["urinal", "row"], ["urinal", "row"]],
	&"snacks": [["fridge", "row"], ["snack_counter", "front", 1.0, 0.0, [0.0]]],
	&"tickets": [["ticket_counter", "at", [0.0], 1.75, 0.0], ["office_chair", "at", [0.0], 0.65, 0.0]],
	&"film": [["cinema_screen", "row"]],
	&"film_small": [["cinema_screen", "row", 0.55]],
	# Six metres by four, with steps on one side.
	&"platform": [["stage_unit", "at", [-2.0], 1.05, -90.0], ["stage_unit_middle", "at", [0.0], 1.05, 0.0], ["stage_unit_steps", "at", [2.0], 1.05, 90.0],
		["stage_unit_corner", "at", [-2.0], 3.05, -90.0], ["stage_unit", "at", [0.0], 3.05, 0.0], ["stage_unit_corner", "at", [2.0], 3.05, 0.0],
		["piano", "at", [-1.6], 1.0, 0.0, 0.9], ["stool", "at", [-1.6], 1.95, 180.0, 0.9], ["speaker_stack", "at", [1.9], 0.6, 0.0, 0.9]],
	&"column": [["column", "row"]],
	&"column_tall": [["column_tall", "row"]],
	&"booking": [["filing_cabinet", "row"], ["filing_cabinet", "row"], ["booking_counter", "front", 1.0, 0.0, [0.0]]],
	&"booking_wall": [["booking_counter", "row"]],
	&"evidence": [["evidence_board", "row"]],
	&"gear": [["gear_rack", "row"], ["gear_rack", "row"]],
	&"tyres": [["tyre_stack_stack_tyres", "row"]],
	&"tools": [["workbench", "row"]],
	&"books": [["library_shelf", "row"], ["library_shelf", "row"]],
	&"book_pile": [["book_pile", "row"]],
	# Counters leave a metre for whoever stands behind them.
	&"order": [["cupboard", "row"], ["cupboard", "row"], ["order_counter", "front", 1.0, 0.0, [0.0]]],
	&"order_wall": [["order_counter", "row"]],
	&"trade": [["storage_rack", "row"], ["storage_rack", "row"], ["trade_counter", "front", 1.0, 0.0, [0.0]]],
	&"trade_wall": [["trade_counter", "row"]],
	&"bread": [["storage_rack", "row"], ["bakery_case", "front", 1.0, 0.0, [0.0]]],
	&"bread_wall": [["bakery_case", "row"]],
	&"meat": [["tall_freezer", "row"], ["butcher_counter", "front", 1.0, 0.0, [0.0]]],
	&"meat_wall": [["butcher_counter", "row"]],
	&"produce": [["produce_stand", "row"], ["produce_stand", "row"]],
	&"potions": [["potion_shelf", "row"], ["potion_shelf", "row"]],
	&"sitting": [["public_benches", "row"]],
	&"privy": [["privy_seat", "row"]],
	&"wash_tub": [["wash_tub", "row"]],
	&"cook_hearth": [["cook_hearth", "row"], ["cupboard", "row"], ["cauldron", "front", 0.1, 0.0, [0.4]]],
	&"healer_cot": [["healer_cot", "row"]],
	&"wine_rack": [["wine_rack", "row"]],
	&"claw_machine": [["claw_machine", "row"], ["claw_machine", "row"]],
	# Its origin is at the top.
	&"tapestry": [["tapestry", "hang", 2.45]],
	&"neon_wall": [["neon_wall", "hang", 1.5]],
	&"gumball": [["gumball", "row"], ["gumball", "row"]],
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
	&"flower_table": [["planter", "mid"]],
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
	&"rail": [["court_rail", "mid"]],
	&"nurses": [["nurse_station", "mid"]],
	&"operation": [["operating_table", "mid"], ["iv_stand", "at", [-1.35], -0.5, 0.0], ["utility_cart", "at", [1.5], 0.1, 90.0]],
	&"canteen": [["canteen_table", "mid"]],
	&"stacks": [["library_shelf", "mid"]],
	&"tills": [["till_belt", "mid"]],
	&"market": [["produce_stand", "mid"]],
	&"scribe": [["desk", "mid"], ["writing_set", "on", 0.1, 0], ["dining_chair", "front", 0.05, FACING, [0.0]]],
	&"counsel": [["desk", "mid"], ["guest_chair", "front", 0.05, FACING, [-0.35, 0.35]]],
}
## What people of another time call a room.
const NAMES := {
	&"western": {&"cafe": "Dining room", &"break_room": "Back room", &"med_bay": "Sickroom", &"squad_room": "Deputies' room"},
	&"medieval": {&"cafe": "Taproom", &"waiting": "Waiting bench", &"reception": "Entrance hall", &"med_bay": "Infirmary", &"exam": "Healer's room", &"squad_room": "Guardroom", &"classroom": "Schoolroom", &"break_room": "Common room"},
	&"tribal": {&"cafe": "Cooking place", &"waiting": "Waiting place", &"reception": "Meeting place", &"med_bay": "Healing place", &"council_chamber": "Council fire", &"squad_room": "Watch place", &"classroom": "Learning place", &"great_hall": "Long house"},
	&"primitive": {&"cafe": "Cooking place", &"waiting": "Waiting place", &"reception": "Meeting place", &"med_bay": "Healing place", &"council_chamber": "Council fire", &"squad_room": "Watch place", &"classroom": "Learning place", &"great_hall": "Gathering place"},
}
## Groups that stand end to end, so many in a row before the next way through.
const RUNS := {
	&"shelving": 3, &"clothes": 2, &"pallets": 3, &"drum_stack": 3, &"crates": 3, &"cargo_stack": 2, &"stacks": 2, &"desk_pair": 2, &"market": 2,
}

## `center` takes the first group that fits. `wall` places every entry; a list is a choice between
## sizes. The first `must` of them make the room what it is: they get their place before all others.
## `focus` is what everybody looks at: `stage` stands across from the entrance, `lead` in front of it and
## `rows` face it, `legroom` apart and `front` metres from it, on both sides of an aisle. `some` adds a few of its entries, others in every room. `fill` repeats groups over the rest of
## a large room, one list for each zone from the entrance to the far end, `most` times at most.
## `columns` and `trusses` are what carries the roof of a large one.
## `desk` faces whoever comes in. `near` and `far` name wall groups that keep to the door or away from it.
## `hatch` stands at a serving window; the wall groups in `instead` are left out then.
const THEMES := {
	&"hall": {"label": "Hall", "wall": [&"bench", &"coats", &"mirror"], "some": [&"console", &"plant", &"clock", &"decor"]},
	&"lobby": {"label": "Lobby", "columns": true, "desk": &"doorman", "wall": [&"bench", &"plant", &"small_sofa"], "some": [&"guest_chairs", &"coats", &"clock", &"decor", &"console"], "fill": [[&"lounge"]], "most": 1},
	&"reception": {"label": "Reception", "desk": &"reception", "wall": [&"waiting_row", &"plant", &"small_sofa", &"decor"], "some": [&"coats", &"clock", &"lamp", &"cooler", &"guest_chairs"], "fill": [[&"lounge"]], "most": 1},
	&"anteroom": {"label": "Anteroom", "must": 1, "wall": [[&"secretary", &"desk"], &"guest_chairs"], "some": [&"plant", &"files", &"clock", &"decor", &"coats"]},
	&"great_room": {"label": "Living room and kitchen", "must": 3, "wall": [[&"open_kitchen", &"kitchen_long", &"kitchen_short", &"cook_hearth"], [&"sofa", &"small_sofa"], &"tv", &"bookcase"], "some": [&"plant", &"lamp", &"armchair", &"decor", &"console", &"music"],
		"far": [&"open_kitchen"], "near": [&"sofa"], "fill": [[&"lounge"], [&"dining", &"bistro"]], "most": 3},
	&"galley": {"label": "Kitchen", "hatch": &"pass", "must": 3, "wall": [[&"ranges", &"range", &"cook_hearth"], &"wash_up", [&"cold_store", &"fridge", &"icebox", &"wine_rack"], &"rack"], "some": [&"bin", &"pizza_oven", &"chest_freezer", &"icebox", &"cupboard"], "fill": [[&"prep"]], "most": 3},
	&"corridor": {"label": "Corridor"},
	&"passage": {"label": "Passage"},
	&"stairs": {"label": "Stairs"},
	&"elevator": {"label": "Elevator"},
	&"living": {"label": "Living room", "center": [&"lounge"], "must": 2, "wall": [[&"sofa", &"small_sofa"], &"tv", &"bookcase", &"lamp"], "some": [&"plant", &"armchair", &"ottoman", &"console", &"decor", &"clock", &"music", &"piano", &"hydroponics", &"robot"]},
	&"living_kitchen": {"label": "Living room and kitchen", "center": [&"bistro"], "must": 3, "wall": [[&"kitchen_long", &"kitchen_short", &"cook_hearth"], &"fridge", [&"sofa", &"small_sofa"], &"tv"], "some": [&"plant", &"lamp", &"decor", &"radio"]},
	&"studio": {"label": "Studio", "must": 3, "wall": [[&"bed_double", &"bed_small"], &"kitchen_short", &"fridge", &"wardrobe", &"armchair", &"tv"], "some": [&"decor", &"bin", &"lamp", &"chest"]},
	&"dining": {"label": "Dining room", "center": [&"dining", &"bistro"], "wall": [&"credenza", &"plant"], "some": [&"cupboard", &"decor", &"clock", &"lamp"]},
	&"kitchen": {"label": "Kitchen", "center": [&"island"], "must": 2, "wall": [[&"kitchen_long", &"kitchen_short", &"cook_hearth"], &"fridge", &"counter", &"cupboard"], "some": [&"bin", &"iron_stove", &"icebox", &"food_unit"]},
	&"bedroom": {"label": "Bedroom", "must": 2, "wall": [[&"bed_king", &"bed_double", &"bed_small"], [&"wardrobe", &"dresser", &"chest"], &"dresser"], "some": [&"armchair", &"mirror", &"lamp", &"ottoman", &"decor", &"chest"]},
	&"small_bedroom": {"label": "Bedroom", "must": 1, "wall": [[&"bed_double", &"bed_single", &"bed_small"], &"wardrobe", &"desk"], "some": [&"decor", &"chest", &"mirror", &"bookcase"]},
	&"guest_room": {"label": "Guest room", "must": 1, "wall": [[&"bed_single", &"bed_small"], &"dresser"], "some": [&"plant", &"decor", &"chest", &"armchair"]},
	&"study": {"label": "Study", "must": 1, "wall": [[&"boss", &"corner", &"computer", &"desk"], &"bookcase", &"files"], "some": [&"armchair", &"decor", &"lamp", &"safe"]},
	&"bathroom": {"label": "Bathroom", "must": 3, "wall": [[&"tub", &"shower", &"wash_tub"], [&"basin", &"wash_tub"], [&"toilet", &"privy"]], "far": [&"tub", &"shower", &"wash_tub"], "some": [&"bin", &"mirror"]},
	&"ensuite": {"label": "Bathroom", "must": 3, "wall": [[&"shower", &"wash_tub"], [&"basin", &"wash_tub"], [&"toilet", &"privy"]], "far": [&"shower"], "some": [&"bin"]},
	&"wc": {"label": "Toilet", "must": 2, "wall": [[&"toilet", &"privy"], &"basin"]},
	&"washroom": {"label": "Toilets", "must": 2, "wall": [[&"cubicles_3", &"cubicles_2", &"cubicle", &"toilet", &"privy"], &"basin", &"urinals", &"basin"], "some": [&"bin"]},
	&"laundry": {"label": "Laundry", "must": 1, "wall": [&"laundry", &"rack", &"cupboard"], "some": [&"bin", &"drying"]},
	&"storage": {"label": "Storage", "must": 1, "wall": [&"rack", &"lockers"], "some": [&"cargo", &"chest", &"cart", &"bedroll", &"servers"]},
	&"open_office": {"label": "Open office", "wall": [&"copier", &"whiteboard", &"files", &"plant", &"cooler"], "some": [&"standing", &"corner", &"credenza", &"bin", &"vending", &"decor", &"servers"], "fill": [[&"desk_pair"], [&"desk_pair"], [&"desk_pair"], [&"lounge", &"bistro"]]},
	&"scriptorium": {"label": "Writing room", "must": 1, "wall": [[&"bookcase", &"files"], &"hearth", &"files", &"plant"], "some": [&"credenza", &"chest", &"decor", &"clock", &"book_pile"], "fill": [[&"scribe"]]},
	&"office": {"label": "Office", "must": 1, "wall": [[&"boss", &"corner", &"computer", &"desk"], &"files", &"bookcase"], "some": [&"credenza", &"plant", &"decor", &"lamp", &"bin"]},
	&"meeting": {"label": "Meeting room", "center": [&"conference", &"dining", &"bistro"], "wall": [&"whiteboard", &"credenza"], "some": [&"plant", &"tv", &"decor"], "fill": [[&"lounge"]], "most": 1},
	&"break_room": {"label": "Break room", "center": [&"dining", &"bistro"], "wall": [&"kitchen_short", &"fridge", &"cooler"], "some": [&"small_sofa", &"vending", &"bin", &"decor"], "fill": [[&"bistro"]], "most": 2},
	&"waiting": {"label": "Waiting room", "desk": [&"nurses", &"reception"], "must": 2, "wall": [[&"waiting_row", &"sitting"], [&"waiting_row", &"bench"], &"cooler", &"waiting_row"], "some": [&"plant", &"menu", &"clock", &"decor"], "fill": [[&"audience", &"lounge"]], "most": 2},
	&"exam": {"label": "Examination room", "must": 3, "wall": [&"exam", &"basin", [&"computer", &"desk"], &"cart", &"screen"], "some": [&"cupboard", &"bin", &"stool"]},
	&"surgery": {"label": "Operating theatre", "center": [&"operation"], "must": 2, "wall": [&"basin", &"cart", &"screen", &"cupboard", &"cart"], "some": [&"stool", &"bin"]},
	&"lab": {"label": "Laboratory", "center": [&"lab_island"], "must": 1, "wall": [&"lab_bench", &"fume_hood", &"cupboard", &"cart"], "some": [&"drinks", &"lockers", &"bin", &"basin"]},
	&"shop": {"label": "Shop floor", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"drinks", &"case", &"rack", &"menu"], "some": [&"vending", &"case", &"mirror", &"rail", &"decor", &"gumball"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"clothes"], [&"shelving"], [&"shelving"]]},
	&"cafe": {"label": "Café", "must": 1, "wall": [&"cafe_bar", &"drinks", &"menu", &"plant"], "some": [&"music", &"vending", &"decor", &"coats", &"iron_stove"], "far": [&"cafe_bar"], "hatch": &"serving_bar", "instead": [&"cafe_bar"], "fill": [[&"booths"], [&"bistro"], [&"dining", &"bistro"]]},
	&"stock": {"label": "Stock room", "must": 1, "wall": [&"rack", &"rack", &"cargo", &"lockers"], "fill": [[&"crates", &"pallets"]], "most": 2},
	&"warehouse": {"label": "Warehouse floor", "trusses": true, "must": 1, "wall": [&"rack", &"workbench", &"rack", &"lockers", &"rack"], "some": [&"generator", &"cart", &"saddle", &"craft"], "fill": [[&"pallets"], [&"drum_stack", &"crates"], [&"cargo_stack"]]},
	# Shops by what they sell, see Brands.TRADES.
	&"boutique": {"label": "Clothes shop", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"mirror", &"rail", &"rail", &"case"], "some": [&"small_sofa", &"plant", &"decor", &"mirror"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"clothes"], [&"clothes"], [&"clothes", &"lounge"]]},
	&"bookshop": {"label": "Bookshop", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"books", &"books", &"books"], "some": [&"book_pile", &"plant", &"decor", &"clock"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"stacks", &"shelving"], [&"stacks", &"shelving"], [&"lounge"]]},
	&"tool_shop": {"label": "Tool shop", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"rack", &"workbench", &"rack", &"case"], "some": [&"saddle", &"cart", &"decor", &"rack"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"shelving"], [&"shelving"], [&"crates"]]},
	&"jeweller": {"label": "Showroom", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"case", &"case", &"clock", &"safe", &"case"], "some": [&"mirror", &"plant", &"decor"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"lounge"]], "most": 3},
	&"music_shop": {"label": "Music shop", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"music", &"piano", &"case", &"speakers", &"rack"], "some": [&"drums", &"decor", &"plant"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"shelving"], [&"shelving"]]},
	&"toy_shop": {"label": "Toy shop", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"gumball", &"case", &"rack", &"claw_machine"], "some": [&"decor", &"vending", &"case"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"shelving"], [&"shelving"]]},
	&"florist": {"label": "Florist", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"flowers", &"plant", &"flowers", &"plant", &"basin"], "some": [&"plant", &"plant", &"decor"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"flower_table"], [&"flower_table"]]},
	&"salon": {"label": "Barber", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"styling", &"styling", &"basin", &"styling", &"waiting_row"], "some": [&"plant", &"coats", &"decor", &"clock"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"lounge"]], "most": 2},
	&"butcher": {"label": "Butcher", "must": 1, "wall": [[&"meat", &"meat_wall", &"trade", &"order"], &"cold_store", &"chest_freezer", &"menu", &"wash_up"], "some": [&"case", &"decor"], "near": [&"meat", &"meat_wall"], "fill": [[&"shelving"]]},
	&"greengrocer": {"label": "Greengrocer", "must": 1, "wall": [[&"checkout", &"trade", &"trade_wall", &"order"], &"produce", &"produce", &"drinks"], "some": [&"plant", &"rack", &"decor"], "near": [&"checkout", &"trade", &"trade_wall", &"order"], "fill": [[&"market"], [&"market"], [&"shelving"]]},
	&"launderette": {"label": "Launderette", "must": 2, "wall": [&"laundry", &"laundry", &"laundry", &"laundry", &"vending", &"bench"], "some": [&"plant", &"cooler", &"decor"], "fill": [[&"audience", &"lounge"]], "most": 2},
	&"pizzeria": {"label": "Pizzeria", "must": 2, "wall": [&"cafe_bar", &"pizza_oven", &"menu", &"drinks", &"plant"], "some": [&"music", &"decor", &"coats"], "far": [&"cafe_bar", &"pizza_oven"], "hatch": &"serving_bar", "instead": [&"cafe_bar"], "fill": [[&"dining", &"bistro"], [&"bistro"], [&"booths"]]},
	# Venues, see District.VENUES.
	&"casino": {"label": "Casino", "must": 2, "wall": [&"bar", &"slots", &"slots", &"safe"], "some": [&"decor", &"plant", &"music"], "far": [&"bar"], "fill": [[&"gaming"], [&"gaming"], [&"pool"]]},
	&"arcade": {"label": "Games room", "must": 2, "wall": [&"arcade", &"arcade", &"vending", &"arcade", &"music"], "some": [&"small_sofa", &"decor", &"slots", &"claw_machine", &"neon_wall", &"gumball"], "fill": [[&"pool"], [&"gaming"]]},
	&"theatre": {"label": "Theatre", "focus": {"stage": [&"platform", &"stage_big", &"stage"], "rows": [&"seats"], "legroom": 0.6}, "wall": [&"piano", &"speakers"], "some": [&"decor", &"drums", &"coats"]},
	&"cinema": {"label": "Cinema", "focus": {"stage": [&"film", &"film_small"], "rows": [&"seats"], "legroom": 0.6, "front": 2.6}, "wall": [&"speakers"], "some": [&"decor", &"bin"]},
	&"cinema_foyer": {"label": "Cinema foyer", "must": 3, "wall": [&"tickets", &"snacks", &"menu", &"bin", &"plant"], "near": [&"tickets"], "some": [&"vending", &"decor", &"small_sofa", &"gumball", &"claw_machine", &"clock"], "fill": [[&"lounge"]], "most": 2},
	&"theatre_foyer": {"label": "Theatre foyer", "columns": true, "must": 2, "wall": [&"tickets", &"coats", &"bar", &"mirror", &"plant"], "near": [&"tickets", &"coats"], "some": [&"small_sofa", &"decor", &"clock", &"plant", &"console"], "fill": [[&"lounge"], [&"bistro"]], "most": 3},
	&"saloon": {"label": "Bar", "must": 1, "wall": [&"bar", &"piano", &"slots"], "some": [&"decor", &"iron_stove", &"music", &"coats", &"hearth", &"wine_rack", &"neon_wall"], "far": [&"bar"], "fill": [[&"bistro"], [&"gaming", &"bistro"], [&"pool"]]},
	&"bank": {"label": "Bank hall", "columns": true, "must": 1, "wall": [[&"tellers_4", &"tellers_3", &"tellers_2", &"teller"], &"teller", &"bench", &"clock", &"safe"], "some": [&"decor", &"plant", &"files", &"guest_chairs"], "far": [&"tellers_4", &"tellers_3", &"tellers_2", &"teller", &"safe"], "fill": [[&"lounge"], [&"desk_pair"]], "most": 6},
	&"vault": {"label": "Vault", "must": 1, "wall": [[&"safe", &"chest"], &"lockers", [&"safe", &"chest"], &"lockers", [&"safe", &"chest"]], "some": [&"chest", &"cargo"]},
	&"changing": {"label": "Changing room", "must": 2, "wall": [&"lockers", &"bench", [&"shower", &"basin"], &"lockers", &"basin"], "some": [&"mirror", &"bin"]},
	&"gym": {"label": "Gym", "desk": &"reception", "must": 2, "wall": [&"treadmills", &"mirror", &"bikes", &"dumbbells", &"lockers", &"squat_rack", &"mirror", &"cables", &"cooler"], "some": [&"speakers", &"vending", &"golf_clubs", &"treadmill_plain", &"bench"],
		"near": [&"cooler", &"treadmills", &"bikes"], "far": [&"dumbbells", &"squat_rack"], "fill": [[&"rower", &"mats"], [&"leg_press", &"mats", &"weights"], [&"bench_press", &"boxing", &"punch_bag"]], "most": 14},
	&"nave": {"label": "Nave", "trusses": true, "focus": {"stage": [&"altar"], "rows": [&"church_pews"], "legroom": 0.6}, "wall": [&"organ", &"font", &"pulpit"], "some": [&"decor", &"plant"], "far": [&"organ", &"pulpit"], "near": [&"font"]},
	&"shrine": {"label": "Chapel", "focus": {"stage": [&"shrine"], "rows": [&"pews"], "legroom": 0.7}, "wall": [&"piano"], "some": [&"decor", &"hearth", &"plant", &"tapestry"]},
	&"control_room": {"label": "Control room", "center": [&"holo", &"map"], "must": 2, "wall": [&"console_desk", &"console_desk", &"servers", &"generator", &"radio"], "some": [&"whiteboard", &"robot", &"core", &"weapons", &"lockers"], "fill": [[&"map"]]},
	&"bunk_room": {"label": "Bunk room", "must": 2, "wall": [&"bunk", &"bunk", &"lockers", &"bench"], "some": [&"weapons", &"decor", &"radio", &"stool"]},
	&"mess": {"label": "Mess", "center": [&"dining", &"bistro"], "must": 1, "wall": [&"kitchen_short", &"bunk", &"cupboard"], "some": [&"cooler", &"decor", &"radio"]},
	&"laboratory": {"label": "Laboratory", "center": [&"lab_island"], "must": 2, "wall": [&"fume_hood", &"lab_bench", &"cupboard", &"servers"], "some": [&"robot", &"cart", &"bin", &"standing"], "fill": [[&"lab_island"]]},
	&"med_bay": {"label": "Medical bay", "must": 2, "wall": [[&"hospital", &"healer_cot"], [&"med_pod", &"hospital", &"healer_cot"], &"hospital", &"basin", &"screen", &"cart"], "some": [&"cupboard", &"stool", &"drinks"], "fill": [[&"sick_bed"]]},
	# Rooms of Services.NEEDS.
	&"classroom": {"label": "Classroom", "focus": {"stage": [&"blackboard"], "rows": [&"pupils"], "front": 0.7, "legroom": 0.3, "gap": 0.35}, "wall": [&"bookcase"], "some": [&"book_pile", &"lockers", &"decor", &"clock"]},
	&"lecture_hall": {"label": "Lecture hall", "focus": {"stage": [&"blackboard"], "rows": [&"audience"], "legroom": 0.7}, "wall": [&"books"], "some": [&"book_pile", &"decor", &"coats"]},
	&"canteen": {"label": "Canteen", "must": 1, "wall": [[&"order", &"order_wall"], &"drinks", &"bin"], "some": [&"menu", &"decor", &"cooler"], "far": [&"order", &"order_wall"], "fill": [[&"canteen"]], "most": 8},
	&"council_chamber": {"label": "Council chamber", "columns": true, "focus": {"stage": [&"judge", &"throne"], "lead": [&"conference", &"council"], "rows": [&"audience"], "legroom": 0.7}, "wall": [&"weapons"], "some": [&"decor", &"clock", &"plant", &"tapestry"]},
	&"courtroom": {"label": "Courtroom", "columns": true, "focus": {"stage": [&"judge"], "lead": [&"counsel"], "rail": &"rail", "rows": [&"audience"], "legroom": 0.7}, "must": 2, "wall": [&"witness", &"jury"], "some": [&"decor", &"clock", &"files"], "far": [&"witness", &"jury"]},
	&"cells": {"label": "Cells", "must": 1, "wall": [[&"cells_3", &"cells_2", &"cell"], &"cell"], "some": [&"bench", &"lockers"]},
	&"squad_room": {"label": "Squad room", "must": 1, "wall": [[&"booking", &"booking_wall"], &"evidence", &"files", &"lockers", &"weapons"], "some": [&"cooler", &"radio", &"clock", &"coats"], "near": [&"booking", &"booking_wall"], "fill": [[&"desk_pair"]], "most": 5},
	&"workshop": {"label": "Workshop", "must": 1, "wall": [&"tools", &"tyres", &"rack"], "some": [&"cart", &"clock"]},
	&"engine_hall": {"label": "Engine hall", "trusses": true, "center": [&"engine"], "wall": [&"gear", &"lockers", &"gear", &"workbench", &"radio"], "some": [&"generator", &"bench", &"clock"]},
	&"library": {"label": "Library", "columns": true, "must": 2, "wall": [[&"order", &"order_wall"], &"books", &"books", &"computer", &"books"], "some": [&"book_pile", &"armchair", &"lamp", &"clock"], "near": [&"order", &"order_wall"], "fill": [[&"dining", &"bistro"], [&"stacks"], [&"stacks"]]},
	&"post_office": {"label": "Post office", "must": 1, "wall": [[&"trade", &"order", &"trade_wall", &"order_wall"], &"cargo", &"rack", &"sitting"], "some": [&"clock", &"menu", &"plant", &"safe"], "far": [&"trade", &"order", &"trade_wall", &"order_wall"], "fill": [[&"audience"]], "most": 4},
	&"supermarket": {"label": "Supermarket", "must": 2, "wall": [[&"meat", &"meat_wall"], &"produce", &"drinks", [&"bread", &"bread_wall"], &"drinks", [&"order", &"trade"]], "some": [&"vending", &"menu", &"rack"], "near": [&"order", &"trade", &"produce"], "far": [&"meat", &"meat_wall"], "fill": [[&"tills", &"market"], [&"shelving"], [&"shelving"], [&"shelving"]]},
	&"bakery": {"label": "Bakery", "must": 2, "wall": [[&"bread", &"bread_wall"], [&"order_wall", &"trade_wall"], &"rack"], "some": [&"menu", &"drinks", &"plant"], "far": [&"order_wall", &"trade_wall", &"bread", &"bread_wall"], "fill": [[&"bistro"]], "most": 4},
	&"pharmacy": {"label": "Pharmacy", "must": 2, "wall": [[&"order", &"trade", &"order_wall", &"trade_wall"], &"potions", &"potions", &"waiting_row"], "some": [&"drinks", &"cooler", &"plant", &"case"], "far": [&"order", &"trade", &"order_wall", &"trade_wall", &"potions"], "near": [&"waiting_row"], "fill": [[&"shelving"]], "most": 6},
	# Rooms of other periods, see District.LEVELS.
	&"parlour": {"label": "Parlour", "center": [&"lounge"], "must": 3, "wall": [&"hearth", &"piano", [&"sofa", &"small_sofa"], &"clock"], "some": [&"bookcase", &"armchair", &"decor", &"weapons", &"console"]},
	&"homestead": {"label": "Homestead", "center": [&"dining", &"bistro"], "must": 2, "wall": [&"hearth", &"bed_small", &"chest", &"laundry"], "some": [&"bench", &"decor", &"iron_stove", &"icebox", &"drying", &"bedroll"]},
	&"cave": {"label": "Fireside", "center": [&"fire"], "must": 2, "wall": [&"bedroll", &"bedroll", &"drying", &"craft", &"chest"], "some": [&"decor", &"totem", &"weapons", &"drums"]},
	&"great_hall": {"label": "Great hall", "trusses": true, "center": [&"council", &"fire"], "must": 1, "wall": [&"hearth", &"totem", &"drums", &"weapons"], "some": [&"tapestry", &"decor", &"shrine", &"bench", &"craft"], "fill": [[&"lounge"]]},
	&"hearth_hall": {"label": "Hall", "center": [&"dining", &"bistro"], "must": 2, "wall": [[&"cook_hearth", &"hearth"], &"cupboard", &"bench", &"chest"], "some": [&"tapestry", &"laundry", &"decor", &"drying", &"lamp", &"craft"]},
	&"solar": {"label": "Chamber", "must": 2, "wall": [[&"bed_king", &"bed_double", &"bed_small"], [&"wardrobe", &"chest", &"dresser"], &"hearth", &"chest"], "some": [&"tapestry", &"armchair", &"decor", &"lamp", &"mirror"]},
	&"armoury": {"label": "Armoury", "must": 1, "wall": [&"weapons", &"rack", &"weapons", &"workbench", &"lockers"], "fill": [[&"crates"]], "most": 2},
	&"den": {"label": "Sleeping place", "must": 1, "wall": [[&"bed_double", &"bed_small"], &"bedroll", &"chest"], "some": [&"decor", &"drying", &"craft", &"weapons", &"ottoman"]},
	&"tack_room": {"label": "Tack room", "must": 1, "wall": [&"saddle", &"laundry", &"rack"], "some": [&"chest", &"still", &"craft"]},
	&"shelter": {"label": "Shelter", "center": [&"map", &"fire"], "must": 2, "wall": [&"bunk", &"generator", &"still", &"radio", &"cargo"], "some": [&"weapons", &"hydroponics", &"decor", &"chest"]},
	&"still": {"label": "Water room", "must": 1, "wall": [&"still", &"generator", &"hydroponics", &"rack"], "some": [&"cargo", &"drying", &"core"]},
	&"habitat": {"label": "Habitat", "center": [&"bistro"], "must": 2, "wall": [&"sleep_pod", &"food_unit", &"hydroponics", &"robot"], "some": [&"clock", &"decor", &"tv", &"lockers"]},
	&"pod_room": {"label": "Sleeping pod", "must": 1, "wall": [&"sleep_pod", &"lockers", &"desk"], "some": [&"decor", &"mirror", &"robot"]},
	&"holo_room": {"label": "Holo room", "center": [&"holo"], "must": 1, "wall": [&"console_desk", &"servers"], "some": [&"plant", &"decor", &"robot", &"small_sofa"]},
	&"core_room": {"label": "Core room", "must": 1, "wall": [&"core", &"laundry", &"generator"], "some": [&"rack", &"robot", &"hydroponics"]},
}


## What lies on the shelves and in the cases of a shop.
const GOODS := {
	&"shop": ["jar", "jug", "bottle", "cooking_pot", "basket", "small_box"], &"supermarket": ["jar", "jug", "bottle", "food_board", "basket", "small_box"],
	&"greengrocer": ["jar", "jug", "bottle", "basket", "food_board"], &"butcher": ["jar", "bottle", "food_board", "cutlery"],
	&"toy_shop": ["toy", "doll", "figurine"], &"bookshop": ["book", "book_stack"], &"pharmacy": ["potion"], &"boutique": ["hat", "shoes", "folded_cloth"],
	&"tool_shop": ["hand_lantern", "oil_lamp", "hand_torch", "cooking_pot"], &"jeweller": ["desk_clock", "figurine", "picture_stand", "vase", "candle"],
	&"music_shop": ["figurine", "book"], &"armoury": Kit.ARMS,
}


## Places a group in its own frame, z = 0 at the wall or the middle: [asset, x, z, yaw, y, scale, solid].
## Pieces taller than `room` are shrunk to it. Empty when the style lacks what the group is about.
static func label(theme: StringName) -> String:
	return NAMES.get(Kit.period, {}).get(theme, THEMES[theme]["label"])


static func arrange(group: Array, style: String, pick: int, room: float, theme := &"") -> Array[Array]:
	var out: Array[Array] = []
	var sizes: Array[Vector3] = []
	var depth := 0.0
	var width := 0.0
	# Styles of the modern city end in their age.
	var age := StringName(style.get_slice("_", style.get_slice_count("_") - 1))
	if not age in [&"old", &"mid", &"new"]:
		age = &""
	var family := ""
	for entry: Array in group:
		var asset := Kit.stocked(entry[0], GOODS.get(theme, []), style, pick) if entry[0] in ["shop_shelving", "display_case"] else Kit.furniture(entry[0], style, pick)
		if asset.is_empty():
			# The pieces of one group are of one make.
			asset = Kit.member(family, entry[0], pick, age)
		if asset.is_empty():
			asset = Kit.one_of(StringName(entry[0]), pick, age)
			family = Kit.PIECES[asset].get("family", "") if family.is_empty() and Kit.PIECES.has(asset) else family
		if asset.is_empty():
			if out.is_empty():
				return out
			# Keeps the numbers that "on" refers to.
			if entry[1] == "row":
				return [] as Array[Array]
			continue
		var scale := minf(entry[2] if entry[1] == "row" and entry.size() > 2 else 1.0, room / Kit.SIZES[asset].y)
		var size: Vector3 = Kit.SIZES[asset] * scale
		var middle := Kit.middle(asset) * scale
		var before := out.size()
		match entry[1]:
			"row":
				# The row grows to the right and moves left by half, so it stays centred.
				var step := size.x + (GAP if width > 0.0 else 0.0)
				for piece in out:
					piece[1] -= step * 0.5
				width += step
				out.append([asset, (width - size.x) * 0.5 - middle.x, GAP + size.z * 0.5 - middle.z, 0.0, 0.0, scale, true])
				depth = maxf(depth, GAP + size.z)
			"mid":
				out.append([asset, 0.0, 0.0, 0.0, 0.0, scale, true])
				depth = size.z * 0.5
				width = size.x
			"front":
				for x: float in entry[4]:
					out.append([asset, x, depth + entry[2] + size.z * 0.5, entry[3], 0.0, scale, not Kit.FLAT.has(asset)])
				depth += entry[2] + size.z
			"line":
				var step := snappedf(size.x, 0.5)
				for number: int in entry[3]:
					out.append([asset, (number - (entry[3] - 1) * 0.5) * step, depth + entry[2] + size.z * 0.5, 0.0, 0.0, scale, true])
				depth += entry[2] + size.z
			"at":
				var high: float = entry[5] if entry.size() > 5 else 0.0
				for x: float in entry[2]:
					out.append([asset, x, entry[3], entry[4], high, scale, high == 0.0])
			"back":
				for x: float in entry[2]:
					out.append([asset, x - middle.x, entry[3] + size.z * 0.5 - middle.z, 0.0, 0.0, scale, true])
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
