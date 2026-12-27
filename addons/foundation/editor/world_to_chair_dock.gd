@tool
extends VBoxContainer

const Document = preload("res://addons/foundation/editor/world_to_chair_document.gd")
const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const State = preload("res://addons/foundation/world_to_chair/world_state.gd")
const Builder = preload("res://addons/foundation/world_to_chair/area_scene_builder.gd")
const Pin = preload("res://addons/foundation/world_to_chair/chair_pin.gd")

var plugin: EditorPlugin
var document: Document
var result: Gen.AreaResult
var projection: Node3D
var proxy: Node3D
var anchor: Vector3
var tree: Tree
var status: Label
var building_row: TreeItem
var actions: Array[Button] = []


func initialize(owner_plugin: EditorPlugin) -> void:
	plugin = owner_plugin
	name = "World to Chair"
	var hint := Label.new()
	hint.text = "Open demo/world_to_chair_authoring.tscn. Generate, select the chair building, then use Godot's Move tool (W). Cyan is a draft until Apply & Pin."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	_button("Generate / Reload Saved Area", generate)
	_button("Apply & Pin", apply)
	_button("Reset Draft", reset_draft)
	_button("Export Playable Area", export_area)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	tree = Tree.new()
	tree.hide_root = true
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.custom_minimum_size.y = 160
	tree.item_selected.connect(_tree_selected)
	add_child(tree)
	plugin.scene_changed.connect(set_document)
	EditorInterface.get_selection().selection_changed.connect(_native_selected)
	set_document(EditorInterface.get_edited_scene_root())


func _button(title: String, handler: Callable) -> void:
	var b := Button.new()
	b.text = title
	b.pressed.connect(handler)
	add_child(b)
	actions.append(b)


func set_document(node: Node) -> void:
	_clear_projection()
	document = node as Document
	proxy = document.get_node("ChairBuilding") if document != null else null
	var available := document != null
	for button in actions:
		button.disabled = not available
	tree.clear()
	building_row = null
	result = null
	status.text = "Generate the neighborhood." if available else "Open the Foundation authoring scene."
	if available and not document.authored_state.is_empty():
		generate.call_deferred()


func _clear_projection() -> void:
	if is_instance_valid(projection):
		projection.free()
	projection = null
	if is_instance_valid(proxy):
		var draft := proxy.get_node_or_null("DraftBounds")
		if draft != null:
			draft.free()

		proxy.update_gizmos()


func generate() -> void:
	if not is_instance_valid(document):
		return
	var state := document.authored_state
	result = Gen.generate(Gen.default_inputs(1337, Rect2(0, 0, 256, 256))) if state.is_empty() else State.regenerate(state)
	_rebuild()
	status.text = "Showing saved placement. Select the chair building to move it."


func _rebuild() -> void:
	_clear_projection()
	if result == null:
		return
	projection = Builder.build(result)
	document.add_child(projection)
	var building := Gen.get_selected_building(result)
	if building == null:
		return
	var bounds := Builder.element_bounds(result, {"id": String(building.stable_id), "kind": "building"})
	var box := BoxMesh.new()
	box.size = bounds.size
	anchor = bounds.get_center()
	reset_draft()

	proxy.update_gizmos()
	var draft := MeshInstance3D.new()
	draft.name = "DraftBounds"
	draft.mesh = box
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.12, 0.83, 0.95, 0.27)
	draft.material_override = mat
	proxy.add_child(draft)
	proxy.update_gizmos()
	_refresh_tree()


func reset_draft() -> void:
	if is_instance_valid(proxy) and result != null:
		proxy.transform = Transform3D(Basis.IDENTITY, anchor)


func apply() -> void:
	if result == null or not is_instance_valid(proxy):
		return
	var displacement := proxy.position - anchor
	if not is_zero_approx(displacement.y) or not proxy.basis.is_equal_approx(Basis.IDENTITY):
		status.text = "Only X/Z translation can be pinned. Use Reset Draft or restore Y and rotation."
		return
	var before := State.capture(result)
	var candidate := State.regenerate(before)
	var moved := Pin.move_and_pin(candidate, candidate.selected_building_id, Vector2(displacement.x, displacement.z))
	if not moved.success:
		status.text = moved.message
		return
	var after := State.capture(candidate)
	var undo := plugin.get_undo_redo()
	undo.create_action("Pin Foundation Chair Building", UndoRedo.MERGE_DISABLE, document)
	undo.add_do_property(document, "authored_state", after)
	undo.add_undo_property(document, "authored_state", document.authored_state)
	undo.add_do_method(self, "_restore_projection", document)
	undo.add_undo_method(self, "_restore_projection", document)
	undo.commit_action()
	status.text = "Pinned. Save the scene to keep it on disk."


func _restore_projection(target: Document) -> void:
	if target == document:
		generate()


func export_area() -> void:
	if result == null:
		return
	var error := Builder.export_area(result, result.rect, "user://world_to_chair_editor/area.tscn", "user://world_to_chair_editor/area_state.json")
	status.text = "Exported committed area to user://world_to_chair_editor/." if error == OK else error_string(error)


func _refresh_tree() -> void:
	tree.clear()
	building_row = null
	var root := tree.create_item()
	var rows := {}
	for element in result.elements:
		var item := tree.create_item(rows.get(element["parent"], root))
		item.set_text(0, "%s  %s" % [element["kind"], element["label"]])
		item.set_metadata(0, element["id"])
		item.collapsed = element["kind"] not in ["area", "floor", "room"]
		rows[element["id"]] = item
	building_row = rows.get(String(result.selected_building_id))
	if building_row != null and result.world.get_override_for_target(result.selected_building_id) != null:
		building_row.set_text(0, building_row.get_text(0) + "  (pinned)")
	_native_selected()


func _native_selected() -> void:
	if not is_instance_valid(proxy) or building_row == null:
		return
	if not EditorInterface.get_selection().get_selected_nodes().has(proxy):
		return
	var row := building_row
	while row != null:
		row.collapsed = false
		row = row.get_parent()
	building_row.select(0)
	tree.scroll_to_item(building_row)


func _tree_selected() -> void:
	if tree.get_selected() != building_row or not is_instance_valid(proxy):
		return
	var selection := EditorInterface.get_selection()
	if not selection.get_selected_nodes().has(proxy):
		selection.clear()
		selection.add_node(proxy)
