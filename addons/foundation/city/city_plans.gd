extends RefCounted

## Which rooms a building has on which floor, where that differs from what city_layout.gd does by itself.
## "ground" and "upper" list the rooms of one floor, most important first: each is there once, as far as there
## is space. The rest of the floor is filled with more of the rooms in "again", [on the ground, above].
## "front" is what lies left and right of the visitors' room. Without a "hall" the rooms open onto the first
## one in the list, and so do the stairs. "only" replaces "ground" in a building of one storey, and "wash" the
## bathroom of a narrow house. Rooms are names of Furniture.THEMES; Layout.BUILT_AS says how they are built.

const Kit = preload("res://addons/foundation/city/city_kit.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")

const NEEDS := {
	&"school": {"front": [&"office", &"classroom"], "ground": [&"classroom", &"canteen", &"wc", &"break_room", &"classroom", &"office", &"wc"], "upper": [&"classroom", &"laboratory", &"wc", &"library", &"classroom", &"wc"], "again": [[&"classroom"], [&"classroom"]]},
	&"college": {"front": [&"office", &"meeting"], "ground": [&"lecture_hall", &"canteen", &"wc", &"library", &"office", &"wc"], "upper": [&"lecture_hall", &"laboratory", &"wc", &"laboratory", &"office", &"wc"], "again": [[&"classroom", &"office"], [&"classroom", &"office"]]},
	&"hospital": {"front": [&"waiting", &"office"], "ground": [&"waiting", &"med_bay", &"wc", &"exam", &"lab", &"exam", &"stock"], "upper": [&"med_bay", &"surgery", &"wc", &"med_bay", &"break_room", &"stock"], "again": [[&"exam"], [&"med_bay"]]},
	&"police": {"front": [&"waiting", &"office"], "ground": [&"squad_room", &"cells", &"wc", &"meeting", &"stock", &"office"], "upper": [&"open_office", &"meeting", &"wc", &"office", &"break_room", &"armoury"], "again": [[&"office"], [&"office"]]},
	&"fire": {"ground": [&"engine_hall", &"bunk_room", &"wc", &"mess", &"office"], "upper": [&"bunk_room", &"wc", &"mess"], "again": [[], [&"bunk_room"]]},
	&"town_hall": {"front": [&"waiting", &"office"], "ground": [&"council_chamber", &"open_office", &"wc", &"office", &"meeting", &"wc"], "upper": [&"open_office", &"meeting", &"wc", &"office", &"break_room", &"stock"], "again": [[&"office"], [&"office"]]},
	&"court": {"front": [&"waiting", &"office"], "ground": [&"courtroom", &"cells", &"wc", &"office", &"meeting"], "upper": [&"courtroom", &"office", &"wc", &"meeting", &"stock"], "again": [[&"office"], [&"office"]]},
	&"castle": {"front": [&"armoury", &"armoury"], "ground": [&"great_hall", &"galley", &"wc", &"shrine", &"stock", &"armoury", &"bunk_room"], "upper": [&"solar", &"study", &"wc", &"parlour", &"bedroom", &"small_bedroom", &"stock"], "again": [[&"stock", &"bunk_room"], [&"bedroom", &"small_bedroom"]]},
}

## People live upstairs, or let rooms to travellers, while shops and offices of several floors are a thing of our time.
const OLD := {
	Layout.SHOP: {"upper": [&"living_kitchen", &"bedroom", &"wc", &"small_bedroom"], "again": [[], [&"small_bedroom"]]},
	Layout.CAFE: {"upper": [&"guest_room", &"guest_room", &"wc", &"guest_room"], "again": [[], [&"guest_room"]]},
}
const VILLAGE := {
	Layout.HOUSE: {"hall": false, "wash": &"storage", "only": [&"cave", &"den", &"storage"], "ground": [&"cave", &"storage", &"den"], "upper": [&"solar", &"den"], "again": [[&"den"], [&"den"]]},
	Layout.OFFICE: {"hall": false, "wash": &"storage", "ground": [&"great_hall", &"den", &"storage"], "upper": [&"great_hall", &"den"], "again": [[&"den"], [&"den"]]},
	Layout.CLINIC: {"hall": false, "wash": &"storage", "ground": [&"med_bay", &"shrine", &"stock"], "upper": [&"med_bay", &"den"], "again": [[&"den"], [&"den"]]},
	Layout.SHOP: {"upper": [&"cave", &"den", &"storage"], "again": [[], [&"den"]]},
	Layout.CAFE: {"upper": [&"cave", &"den", &"storage"], "again": [[], [&"den"]]},
}
const PERIODS := {
	&"western": OLD,
	&"medieval": {
		Layout.HOUSE: {"hall": false, "wash": &"wc", "only": [&"hearth_hall", &"den", &"storage", &"wc"], "ground": [&"hearth_hall", &"storage", &"wc", &"den"], "upper": [&"solar", &"den", &"wc"], "again": [[&"den"], [&"den"]]},
		Layout.OFFICE: {"hall": false, "wash": &"wc", "ground": [&"great_hall", &"office", &"wc", &"stock", &"office"], "upper": [&"open_office", &"office", &"wc", &"guest_room", &"stock"], "again": [[&"office"], [&"office"]]},
		Layout.SHOP: OLD[Layout.SHOP], Layout.CAFE: OLD[Layout.CAFE],
	},
	&"primitive": VILLAGE,
	&"tribal": VILLAGE,
}


## What the services of a period do without.
const NEVER := {
	&"western": [&"laboratory"], &"medieval": [&"laboratory", &"open_office"],
	&"primitive": [&"laboratory", &"wc", &"open_office", &"office", &"break_room", &"library", &"surgery", &"study", &"parlour"],
	&"tribal": [&"laboratory", &"wc", &"open_office", &"office", &"break_room", &"library", &"surgery", &"study", &"parlour"],
}


static func of(kind: StringName, need: StringName) -> Dictionary:
	if not NEEDS.has(need):
		return PERIODS.get(Kit.period, {}).get(kind, {})
	var never: Array = NEVER.get(Kit.period, [])
	var known := func(rooms: Array) -> Array: return rooms.filter(func(room: StringName) -> bool: return not room in never)
	var plan: Dictionary = NEEDS[need].duplicate()
	plan["ground"] = known.call(plan["ground"])
	plan["upper"] = known.call(plan["upper"])
	plan["again"] = plan["again"].map(func(rooms: Array) -> Array: return known.call(rooms) if not known.call(rooms).is_empty() or not District.level().get("crooked", false) else [&"den"])
	if plan.has("front"):
		plan["front"] = plan["front"].map(func(room: StringName) -> StringName: return &"storage" if room in never else room)
	return plan
