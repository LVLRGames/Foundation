@tool
extends VBoxContainer

const SEMANTICS: Array[StringName] = [
	&"pelvis", &"chest", &"upper_chest", &"neck", &"head",
	&"left_upper_leg", &"left_lower_leg", &"left_foot",
	&"right_upper_leg", &"right_lower_leg", &"right_foot",
	&"left_upper_arm", &"left_lower_arm", &"left_hand",
	&"right_upper_arm", &"right_lower_arm", &"right_hand",
]

var _status: RichTextLabel
var _rows: Dictionary = {}
var _skeleton: Skeleton3D


func _ready() -> void:
	name = "Marionette Rig"
	custom_minimum_size = Vector2(330, 460)
	var title := Label.new()
	title.text = "Marionette Humanoid Binder"
	title.add_theme_font_size_override("font_size", 18)
	add_child(title)
	var help := Label.new()
	help.text = "Select a Skeleton3D, then detect and correct mappings."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(help)
	var detect := Button.new()
	detect.text = "Detect Selected Skeleton"
	detect.pressed.connect(_detect_selected)
	add_child(detect)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for semantic in SEMANTICS:
		var label := Label.new()
		label.text = String(semantic).capitalize()
		grid.add_child(label)
		var option := OptionButton.new()
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rows[semantic] = option
		grid.add_child(option)
	var save := Button.new()
	save.text = "Create Rig Profile…"
	save.pressed.connect(_save_profile)
	add_child(save)
	_status = RichTextLabel.new()
	_status.fit_content = true
	_status.bbcode_enabled = true
	_status.text = "[color=gray]Waiting for a Skeleton3D selection.[/color]"
	add_child(_status)


func _detect_selected() -> void:
	_skeleton = null
	for node in EditorInterface.get_selection().get_selected_nodes():
		if node is Skeleton3D:
			_skeleton = node
			break
		var candidates := node.find_children("*", "Skeleton3D", true, false)
		if not candidates.is_empty():
			_skeleton = candidates[0]
			break
	if _skeleton == null:
		_status.text = "[color=tomato]Select a Skeleton3D or imported model root.[/color]"
		return
	var names := PackedStringArray()
	for index in _skeleton.get_bone_count():
		names.append(_skeleton.get_bone_name(index))
	for semantic in SEMANTICS:
		var option: OptionButton = _rows[semantic]
		option.clear()
		option.add_item("— not mapped —")
		for bone_name in names:
			option.add_item(bone_name)
		var detected := _best_match(semantic, names)
		if not detected.is_empty():
			option.select(names.find(detected) + 1)
	_status.text = "[color=light_green]Detected %d bones. Verify bend direction and axes in the 3D view.[/color]" % names.size()


func _best_match(semantic: StringName, names: PackedStringArray) -> String:
	var target := String(semantic).to_lower().replace("_", "")
	var aliases := _aliases(semantic)
	var best := ""
	var best_score := -1
	for bone_name in names:
		var normalized := bone_name.to_lower().replace("_", "").replace("-", "").replace("mixamorig", "")
		var score := 0
		for alias in aliases:
			if normalized.contains(alias):
				score = maxi(score, alias.length() * 10)
		if normalized == target:
			score += 1000
		# Hierarchy is the tie-breaker: distal bones are deeper, pelvis is near root.
		var index := _skeleton.find_bone(bone_name)
		var depth := 0
		while index >= 0:
			depth += 1
			index = _skeleton.get_bone_parent(index)
		if semantic in [&"head", &"left_hand", &"right_hand", &"left_foot", &"right_foot"]:
			score += depth
		if score > best_score and score > 0:
			best_score = score
			best = bone_name
	return best


func _aliases(semantic: StringName) -> PackedStringArray:
	var table := {
		&"pelvis": ["hips", "pelvis", "rootpelvis"], &"chest": ["chest", "spine2", "spine01"],
		&"upper_chest": ["upperchest", "spine3", "spine02"], &"neck": ["neck"], &"head": ["head"],
		&"left_upper_leg": ["leftupleg", "thighl", "lthigh", "upperlegl"],
		&"left_lower_leg": ["leftleg", "calfl", "shinl", "lowerlegl"], &"left_foot": ["leftfoot", "footl"],
		&"right_upper_leg": ["rightupleg", "thighr", "rthigh", "upperlegr"],
		&"right_lower_leg": ["rightleg", "calfr", "shinr", "lowerlegr"], &"right_foot": ["rightfoot", "footr"],
		&"left_upper_arm": ["leftarm", "upperarml", "luparm"], &"left_lower_arm": ["leftforearm", "forearml", "lowerarml"],
		&"left_hand": ["lefthand", "handl"], &"right_upper_arm": ["rightarm", "upperarmr", "ruparm"],
		&"right_lower_arm": ["rightforearm", "forearmr", "lowerarmr"], &"right_hand": ["righthand", "handr"],
	}
	return PackedStringArray(table.get(semantic, [String(semantic).replace("_", "")]))


func _save_profile() -> void:
	if _skeleton == null:
		_status.text = "[color=tomato]Detect a skeleton first.[/color]"
		return
	var profile := MarionetteRigProfile.new()
	profile.profile_name = _skeleton.name
	profile.rig_definition = MarionetteRigDefinition.new()
	for semantic in SEMANTICS:
		var option: OptionButton = _rows[semantic]
		if option.selected > 0:
			profile.bones[semantic] = option.get_item_text(option.selected)
	var errors := profile.validate(_skeleton)
	if not errors.is_empty():
		_status.text = "[color=tomato]%s[/color]" % "\n".join(errors)
		return
	profile.measure(_skeleton)
	var path := "res://%s_marionette_profile.tres" % _skeleton.name.to_snake_case()
	var result := ResourceSaver.save(profile, path)
	if result == OK:
		_status.text = "[color=light_green]Saved %s[/color]\nHeight %.2fm · legs %.2fm · shoulders %.2fm" % [path, profile.metrics.height, profile.metrics.leg_length, profile.metrics.shoulder_width]
		EditorInterface.get_resource_filesystem().scan()
	else:
		_status.text = "[color=tomato]Could not save profile (error %d).[/color]" % result

