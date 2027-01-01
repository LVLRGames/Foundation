extends Node3D

@onready var world: FoundationWorld = $FoundationWorld
@onready var debug_view: FoundationDebugView = $FoundationWorld/FoundationDebugView
@onready var camera: Camera3D = $Camera3D
@onready var city_runtime: FoundationCityRuntimeAdapter = $CityRuntime
@onready var player: FoundationCapsulePlayer = $Player
@onready var control_panel: Control = $UI/Margin
@onready var panel_toggle_button: Button = %PanelToggleButton
@onready var record_options: OptionButton = %RecordOptions
@onready var status_label: Label = %StatusLabel
@onready var mode_label: Label = %ModeLabel

var terrain_data: FoundationTerrainData
var terrain_origin_cell := Vector2i(-64, -64)
var road_result: FoundationRoadGenerationResult
var block_result: FoundationBlockGenerationResult
var parcel_result: FoundationParcelGenerationResult
var building_result: FoundationBuildingGenerationResult
var facade_result: FoundationFacadeGenerationResult
var district_result: FoundationDistrictGenerationResult
var grading_result: FoundationTerrainGradingResult
var site_feature_result: FoundationSiteFeatureGenerationResult
var interior_result: FoundationInteriorGenerationResult
var traffic_result: FoundationTrafficMetadataGenerationResult
var authoring_session := FoundationAuthoringSession.new()
var walk_mode := true


func _ready() -> void:
	_configure_generation_controls()
	_add_synthetic_records()
	_register_selected_patterns()
	_generate_road_topology()
	_add_phase_3_road_fixtures()
	road_result = FoundationRoadTopologyGenerator.regenerate_derived_topology(world.world_data)
	block_result = FoundationBlockExtractor.generate(world.world_data)
	parcel_result = FoundationParcelSubdivider.generate(world.world_data)
	building_result = FoundationBuildingGenerator.generate(world.world_data)
	facade_result = FoundationFacadeGenerator.generate(world.world_data)
	district_result = FoundationDistrictGenerator.generate(world.world_data)
	grading_result = FoundationTerrainGrader.create_plan(world.world_data, terrain_data, terrain_origin_cell)
	if grading_result.success:
		grading_result = FoundationTerrainGrader.apply_plan(world.world_data, terrain_data, grading_result.plan)
	site_feature_result = FoundationSiteFeatureGenerator.generate(world.world_data)
	interior_result = FoundationInteriorGenerator.generate(world.world_data, _demo_interior_request())
	traffic_result = FoundationTrafficMetadataGenerator.generate(world.world_data)
	_bind_controls()
	_populate_record_options()
	debug_view.set_debug_enabled(true)
	debug_view.show_terrain_grid = %GridToggle.button_pressed
	debug_view.show_road_topology = %RoadToggle.button_pressed
	debug_view.show_road_costs = %CostToggle.button_pressed
	debug_view.show_road_candidates = %CandidateToggle.button_pressed
	debug_view.show_road_validation = %ValidationToggle.button_pressed
	debug_view.show_blocks = %BlockToggle.button_pressed
	debug_view.show_parcels = %ParcelToggle.button_pressed
	debug_view.show_buildings = %BuildingToggle.button_pressed
	debug_view.show_facades = %FacadeToggle.button_pressed
	debug_view.show_districts = %DistrictToggle.button_pressed
	debug_view.show_terrain_grading = %GradingToggle.button_pressed
	debug_view.show_parking_facilities = %ParkingToggle.button_pressed
	debug_view.show_public_features = %PublicFeatureToggle.button_pressed
	debug_view.show_overrides = %OverrideToggle.button_pressed
	debug_view.show_interiors = %InteriorToggle.button_pressed
	debug_view.show_traffic_metadata = %TrafficToggle.button_pressed
	debug_view.rebuild()
	# Keep the expensive inspection buffers available for the existing demo and
	# editor contracts, but start the playable view free of overlapping planning
	# lines. The Debug rendering toggle restores them explicitly.
	debug_view.visible = %DebugToggle.button_pressed
	camera.look_at(Vector3.ZERO, Vector3.UP)
	_rebuild_playable_city(true)
	_set_walk_mode(true)
	_update_status()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_H:
				_toggle_control_panel()
				get_viewport().set_input_as_handled()
			elif key_event.keycode == KEY_F:
				_set_walk_mode(not walk_mode)
				get_viewport().set_input_as_handled()


func _add_synthetic_records() -> void:
	var data := world.world_data
	data.register_layer_type(&"sample")
	var parent_id := _make_id(&"sample_site", &"", "western-campus")
	var child_id := _make_id(&"sample_feature", parent_id, "central-court")
	var spanning_id := _make_id(&"sample_feature", parent_id, "multi-chunk-envelope")

	var parent := FoundationSpatialRecord.new(
		parent_id,
		&"sample_site",
		&"sample",
		Rect2(-190.0, -74.0, 44.0, 44.0)
	)
	parent.authorship_state = FoundationSpatialRecord.AuthorshipState.LOCKED
	parent.tags = PackedStringArray(["synthetic", "locked"])
	parent.source_pass = &"phase_1_demo_fixture"

	var child := FoundationSpatialRecord.new(
		child_id,
		&"sample_feature",
		&"sample",
		Rect2(-44.0, 24.0, 48.0, 32.0),
		parent_id
	)
	child.tags = PackedStringArray(["synthetic", "generated"])
	child.source_pass = &"phase_1_demo_fixture"

	var spanning := FoundationSpatialRecord.new(
		spanning_id,
		&"sample_feature",
		&"sample",
		Rect2(-24.0, -28.0, 184.0, 76.0),
		parent_id
	)
	spanning.authorship_state = FoundationSpatialRecord.AuthorshipState.OVERRIDDEN
	spanning.tags = PackedStringArray(["synthetic", "multi_chunk", "overridden"])
	spanning.source_pass = &"phase_1_demo_fixture"

	parent.add_child(child_id)
	parent.add_child(spanning_id)
	data.register_record(parent)
	data.register_record(child)
	data.register_record(spanning)

	var city_center := FoundationCityAnchor.create(
		data.metadata,
		FoundationCityAnchor.CATEGORY_CITY_CENTER,
		Vector3(-96.0, 0.0, -32.0),
		"western-city-center",
		28.0,
		1.0
	)
	city_center.authorship_state = FoundationSpatialRecord.AuthorshipState.LOCKED
	city_center.tags = PackedStringArray(["synthetic", "anchor", "primary"])
	city_center.metadata = {"display_name": "Western City Center"}
	city_center.source_pass = &"phase_1_demo_fixture"

	var map_exit := FoundationCityAnchor.create(
		data.metadata,
		FoundationCityAnchor.CATEGORY_MAP_EXIT,
		Vector3(128.0, 0.0, 0.0),
		"east-map-exit",
		24.0,
		0.8
	)
	map_exit.tags = PackedStringArray(["synthetic", "anchor", "multi_chunk_influence"])
	map_exit.metadata = {"display_name": "Eastern Map Exit"}
	map_exit.source_pass = &"phase_1_demo_fixture"

	var district_seed := FoundationCityAnchor.create(
		data.metadata,
		FoundationCityAnchor.CATEGORY_DISTRICT_SEED,
		Vector3(72.0, 0.0, 164.0),
		"north-district-seed",
		0.0,
		0.55
	)
	district_seed.authorship_state = FoundationSpatialRecord.AuthorshipState.OVERRIDDEN
	district_seed.tags = PackedStringArray(["synthetic", "anchor", "point"])
	district_seed.metadata = {"display_name": "Northern District Seed"}
	district_seed.source_pass = &"phase_1_demo_fixture"

	data.register_record(city_center)
	data.register_record(map_exit)
	data.register_record(district_seed)
	var commercial_center := FoundationCityAnchor.create(
		data.metadata,
		FoundationCityAnchor.CATEGORY_COMMERCIAL_CENTER,
		Vector3(12.0, 0.0, -164.0),
		"southern-commercial-center",
		20.0,
		0.7
	)
	commercial_center.metadata = {"display_name": "Southern Commercial Center"}
	commercial_center.source_pass = &"phase_2_demo_fixture"
	var highway_entrance := FoundationCityAnchor.create(
		data.metadata,
		FoundationCityAnchor.CATEGORY_HIGHWAY_ENTRANCE,
		Vector3(-190.0, 0.0, 150.0),
		"northwest-highway-entrance",
		24.0,
		0.95
	)
	highway_entrance.metadata = {"display_name": "Northwest Highway Entrance"}
	highway_entrance.source_pass = &"phase_2_demo_fixture"
	var public_square := FoundationCityAnchor.create(
		data.metadata,
		FoundationCityAnchor.CATEGORY_PUBLIC_SQUARE,
		Vector3(-72.0, 0.0, -48.0),
		"phase-10-public-square",
		36.0,
		0.85
	)
	public_square.metadata = {"display_name": "Phase 10 Public Square"}
	public_square.source_pass = &"phase_10_demo_fixture"
	data.register_record(commercial_center)
	data.register_record(highway_entrance)
	data.register_record(public_square)
	data.mark_layer_dirty(&"sample", Rect2(-4.0, -4.0, 8.0, 8.0))


func _register_selected_patterns() -> void:
	for pattern in world.world_data.get_road_pattern_areas():
		world.world_data.unregister_record(pattern.stable_id)
	var patterns: Array[FoundationRoadPatternArea] = []
	if %DowntownPatternToggle.button_pressed:
		var downtown := FoundationRoadPatternArea.create(
			world.world_data.metadata, "demo-downtown", Rect2(-150.0, -120.0, 100.0, 88.0),
			FoundationRoadPatternArea.DOWNTOWN_GRID
		)
		downtown.preferred_orientation_degrees = 0.0
		downtown.preferred_spacing = 28.0
		patterns.append(downtown)
	if %SuburbanPatternToggle.button_pressed:
		var suburban := FoundationRoadPatternArea.create(
			world.world_data.metadata, "demo-suburban", Rect2(34.0, -96.0, 130.0, 108.0),
			FoundationRoadPatternArea.SUBURBAN_LOOPS
		)
		suburban.preferred_orientation_degrees = 20.0
		suburban.preferred_spacing = 28.0
		suburban.curvature_allowance = 1.0
		patterns.append(suburban)
	if %RuralPatternToggle.button_pressed:
		var rural := FoundationRoadPatternArea.create(
			world.world_data.metadata, "demo-rural", Rect2(-70.0, 72.0, 160.0, 100.0),
			FoundationRoadPatternArea.RURAL_TERRAIN_FOLLOWING
		)
		rural.preferred_orientation_degrees = 8.0
		rural.preferred_spacing = 34.0
		rural.terrain_following_strength = 1.0
		patterns.append(rural)
	for pattern in patterns:
		pattern.source_pass = &"phase_2_demo_pattern"
		world.world_data.register_record(pattern)


func _generate_road_topology() -> void:
	world.world_data.metadata.seed = int(%SeedSpin.value)
	var terrain_profile := FoundationTerrainProfile.new()
	terrain_profile.seed = world.world_data.metadata.seed
	terrain_profile.grid_cells = Vector2i(128, 128)
	terrain_profile.cell_size = world.world_data.coordinate_system.cell_size
	terrain_profile.height_step = world.world_data.coordinate_system.height_step
	terrain_profile.chunk_cells = world.world_data.coordinate_system.chunk_cells
	terrain_profile.height_amplitude = 18.0
	terrain_data = FoundationTerrainGenerator.generate(terrain_profile)
	world.register_terrain_extent(terrain_data, terrain_origin_cell)
	var road_profile := FoundationRoadGenerationProfile.new()
	road_profile.extra_edge_count = 1
	match %ProfileOptions.selected:
		1:
			road_profile.slope_cost_weight = 40.0
			road_profile.protected_penalty = 1200.0
			road_profile.water_penalty = 500.0
		2:
			road_profile.search_diagonals = false
			road_profile.slope_cost_weight = 8.0
	road_result = FoundationRoadTopologyGenerator.generate(
		world.world_data,
		terrain_data,
		terrain_origin_cell,
		road_profile
	)


func _add_phase_3_road_fixtures() -> void:
	var l_boundary := PackedVector2Array([
		Vector2(-236.0, -236.0), Vector2(-116.0, -236.0),
		Vector2(-116.0, -196.0), Vector2(-176.0, -196.0),
		Vector2(-176.0, -116.0), Vector2(-236.0, -116.0),
		Vector2(-236.0, -236.0),
	])
	_register_demo_road("phase-3-l-shaped-loop", l_boundary, true)
	_register_demo_road("phase-3-open-component", PackedVector2Array([
		Vector2(-236.0, 204.0), Vector2(-164.0, 232.0), Vector2(-84.0, 208.0),
	]), false)
	_register_demo_road("phase-4-access-required-triangle", PackedVector2Array([
		Vector2(184.0, -236.0), Vector2(208.0, -236.0),
		Vector2(184.0, -224.0), Vector2(184.0, -236.0),
	]), true)


func _register_demo_road(semantic_key: String, points: PackedVector2Array, closed: bool) -> void:
	var route := PackedVector3Array()
	var sampler := FoundationTerrainSampler.new(terrain_data)
	var terrain_origin := Vector2(terrain_origin_cell) * terrain_data.cell_size
	for point in points:
		var local := point - terrain_origin
		route.append(Vector3(point.x, sampler.get_height_at_world(local), point.y))
	var edge := FoundationRoadEdge.new(
		_make_id(FoundationRoadEdge.ENTITY_TYPE, &"", semantic_key),
		&"",
		&"",
		route,
		FoundationRoadEdge.CLASS_CONNECTOR
	)
	edge.authorship_state = FoundationSpatialRecord.AuthorshipState.LOCKED
	edge.source_pass = &"phase_3_demo_fixture"
	edge.tags = PackedStringArray([
		"phase_3", "demo", "bounded_loop" if closed else "open_component",
	])
	edge.metadata = {"phase_3_demo_fixture": true, "closed": closed}
	world.world_data.register_record(edge)


func _make_id(entity_type: StringName, parent_id: StringName, semantic_key: String) -> StringName:
	return FoundationSpatialId.make(
		world.world_data.metadata.seed,
		world.world_data.metadata.generator_version,
		world.world_data.metadata.content_pack_version,
		entity_type,
		parent_id,
		semantic_key
	)


func _bind_controls() -> void:
	panel_toggle_button.pressed.connect(_toggle_control_panel)
	%DebugToggle.toggled.connect(_debug_toggled)
	%WorldToggle.toggled.connect(_layer_toggled.bind(&"world_bounds"))
	%RegionToggle.toggled.connect(_layer_toggled.bind(&"regions"))
	%ChunkToggle.toggled.connect(_layer_toggled.bind(&"chunks"))
	%GridToggle.toggled.connect(_layer_toggled.bind(&"terrain_grid"))
	%RecordToggle.toggled.connect(_layer_toggled.bind(&"records"))
	%AnchorToggle.toggled.connect(_layer_toggled.bind(&"anchors"))
	%RoadToggle.toggled.connect(_layer_toggled.bind(&"road_topology"))
	%CostToggle.toggled.connect(_layer_toggled.bind(&"road_costs"))
	%CandidateToggle.toggled.connect(_layer_toggled.bind(&"road_candidates"))
	%ValidationToggle.toggled.connect(_layer_toggled.bind(&"road_validation"))
	%BlockToggle.toggled.connect(_layer_toggled.bind(&"blocks"))
	%ParcelToggle.toggled.connect(_layer_toggled.bind(&"parcels"))
	%BuildingToggle.toggled.connect(_layer_toggled.bind(&"buildings"))
	%FacadeToggle.toggled.connect(_layer_toggled.bind(&"facades"))
	%DistrictToggle.toggled.connect(_layer_toggled.bind(&"districts"))
	%GradingToggle.toggled.connect(_layer_toggled.bind(&"terrain_grading"))
	%ParkingToggle.toggled.connect(_layer_toggled.bind(&"parking_facilities"))
	%PublicFeatureToggle.toggled.connect(_layer_toggled.bind(&"public_features"))
	%OverrideToggle.toggled.connect(_layer_toggled.bind(&"overrides"))
	%InteriorToggle.toggled.connect(_layer_toggled.bind(&"interiors"))
	%TrafficToggle.toggled.connect(_layer_toggled.bind(&"traffic_metadata"))
	%RelationshipToggle.toggled.connect(_layer_toggled.bind(&"relationships"))
	%RebuildButton.pressed.connect(_rebuild_debug)
	%RegenerateButton.pressed.connect(_regenerate_selected_stage)
	%ClearRoadButton.pressed.connect(_clear_road_data)
	%ApplyStateButton.pressed.connect(_apply_selected_state)
	%NudgeOverrideButton.pressed.connect(_nudge_selected_override)
	%RevertOverrideButton.pressed.connect(_revert_selected_override)
	%UndoAuthoringButton.pressed.connect(_undo_authoring)
	%RedoAuthoringButton.pressed.connect(_redo_authoring)
	%ReapplyOverridesButton.pressed.connect(_reapply_overrides)
	record_options.item_selected.connect(_record_selected)


func _toggle_control_panel() -> void:
	control_panel.visible = not control_panel.visible
	panel_toggle_button.text = "Hide controls (H)" if control_panel.visible else "Show controls (H)"
	if walk_mode:
		player.set_control_enabled(not control_panel.visible, not control_panel.visible)


func _populate_record_options() -> void:
	record_options.clear()
	record_options.add_item("No record selected")
	record_options.set_item_metadata(0, "")
	for record in world.world_data.spatial_index.get_all_records():
		record_options.add_item("%s [%s]" % [record.stable_id, record.layer_type])
		record_options.set_item_metadata(record_options.item_count - 1, String(record.stable_id))


func _debug_toggled(enabled: bool) -> void:
	debug_view.set_debug_enabled(enabled)
	debug_view.visible = enabled
	if enabled:
		debug_view.rebuild()
	_update_status()


func _layer_toggled(enabled: bool, layer_id: StringName) -> void:
	match layer_id:
		&"world_bounds": debug_view.show_world_bounds = enabled
		&"regions": debug_view.show_regions = enabled
		&"chunks": debug_view.show_chunks = enabled
		&"terrain_grid": debug_view.show_terrain_grid = enabled
		&"records": debug_view.show_records = enabled
		&"anchors": debug_view.show_anchors = enabled
		&"road_topology": debug_view.show_road_topology = enabled
		&"road_costs": debug_view.show_road_costs = enabled
		&"road_candidates": debug_view.show_road_candidates = enabled
		&"road_validation": debug_view.show_road_validation = enabled
		&"blocks": debug_view.show_blocks = enabled
		&"parcels": debug_view.show_parcels = enabled
		&"buildings": debug_view.show_buildings = enabled
		&"facades": debug_view.show_facades = enabled
		&"districts": debug_view.show_districts = enabled
		&"terrain_grading": debug_view.show_terrain_grading = enabled
		&"parking_facilities": debug_view.show_parking_facilities = enabled
		&"public_features": debug_view.show_public_features = enabled
		&"overrides": debug_view.show_overrides = enabled
		&"interiors": debug_view.show_interiors = enabled
		&"traffic_metadata": debug_view.show_traffic_metadata = enabled
		&"relationships": debug_view.show_relationships = enabled
	_rebuild_debug()


func _record_selected(index: int) -> void:
	debug_view.selected_record_id = StringName(record_options.get_item_metadata(index))
	var record := world.world_data.get_record(debug_view.selected_record_id)
	if record != null:
		%StateOptions.select(int(record.authorship_state))
	_rebuild_debug()


func _rebuild_debug() -> void:
	debug_view.rebuild()
	_update_status()


func _configure_generation_controls() -> void:
	%ProfileOptions.clear()
	%ProfileOptions.add_item("Balanced")
	%ProfileOptions.add_item("Terrain following")
	%ProfileOptions.add_item("Rectilinear")
	%StageOptions.clear()
	%StageOptions.add_item("Full Phase 2 through Phase 13")
	%StageOptions.add_item("Logical roads + intersections")
	%StageOptions.add_item("Block extraction")
	%StageOptions.add_item("Parcel subdivision")
	%StageOptions.add_item("Building footprints + massing")
	%StageOptions.add_item("Modular facade grammar")
	%StageOptions.add_item("District generation + use policy")
	%StageOptions.add_item("Terrain grading: roads, pads, bridges")
	%StageOptions.add_item("Parking and public features")
	%StageOptions.add_item("Selective interiors")
	%StageOptions.add_item("Advanced roads + traffic metadata")
	%StateOptions.clear()
	%StateOptions.add_item("Generated")
	%StateOptions.add_item("Locked")
	%StateOptions.add_item("Overridden")


func _regenerate_selected_stage() -> void:
	if %StageOptions.selected != 9:
		FoundationInteriorGenerator.clear_generated(world.world_data)
	if %StageOptions.selected != 10:
		FoundationTrafficMetadataGenerator.clear_generated(world.world_data)
	if %StageOptions.selected not in [8, 9, 10] and not _revert_grading_if_applied():
		status_label.text = "Regeneration refused: applied terrain grading no longer matches the terrain."
		return
	if %StageOptions.selected not in [8, 9, 10]:
		FoundationSiteFeatureGenerator.clear_generated(world.world_data)
	match %StageOptions.selected:
		0:
			FoundationDistrictGenerator.clear_generated(world.world_data)
			FoundationFacadeGenerator.clear_generated(world.world_data)
			FoundationBuildingGenerator.clear_generated(world.world_data)
			FoundationParcelSubdivider.clear_generated(world.world_data)
			_register_selected_patterns()
			_generate_road_topology()
			_add_phase_3_road_fixtures()
			road_result = FoundationRoadTopologyGenerator.regenerate_derived_topology(world.world_data)
			block_result = FoundationBlockExtractor.generate(world.world_data)
			parcel_result = FoundationParcelSubdivider.generate(world.world_data)
			building_result = FoundationBuildingGenerator.generate(world.world_data)
			facade_result = FoundationFacadeGenerator.generate(world.world_data)
			district_result = FoundationDistrictGenerator.generate(world.world_data)
			grading_result = FoundationTerrainGrader.create_plan(world.world_data, terrain_data, terrain_origin_cell)
			if grading_result.success:
				grading_result = FoundationTerrainGrader.apply_plan(world.world_data, terrain_data, grading_result.plan)
			site_feature_result = FoundationSiteFeatureGenerator.generate(world.world_data)
			interior_result = FoundationInteriorGenerator.generate(world.world_data, _demo_interior_request())
			traffic_result = FoundationTrafficMetadataGenerator.generate(world.world_data)
		1:
			FoundationDistrictGenerator.clear_generated(world.world_data)
			road_result = FoundationRoadTopologyGenerator.regenerate_derived_topology(world.world_data)
		2:
			FoundationDistrictGenerator.clear_generated(world.world_data)
			FoundationFacadeGenerator.clear_generated(world.world_data)
			FoundationBuildingGenerator.clear_generated(world.world_data)
			FoundationParcelSubdivider.clear_generated(world.world_data)
			block_result = FoundationBlockExtractor.generate(world.world_data)
		3:
			FoundationDistrictGenerator.clear_generated(world.world_data)
			FoundationFacadeGenerator.clear_generated(world.world_data)
			FoundationBuildingGenerator.clear_generated(world.world_data)
			parcel_result = FoundationParcelSubdivider.generate(world.world_data)
		4:
			FoundationDistrictGenerator.clear_generated(world.world_data)
			FoundationFacadeGenerator.clear_generated(world.world_data)
			building_result = FoundationBuildingGenerator.generate(world.world_data)
		5:
			FoundationDistrictGenerator.clear_generated(world.world_data)
			facade_result = FoundationFacadeGenerator.generate(world.world_data)
		6:
			district_result = FoundationDistrictGenerator.generate(world.world_data)
		7:
			grading_result = FoundationTerrainGrader.create_plan(world.world_data, terrain_data, terrain_origin_cell)
			if grading_result.success:
				grading_result = FoundationTerrainGrader.apply_plan(world.world_data, terrain_data, grading_result.plan)
		8:
			site_feature_result = FoundationSiteFeatureGenerator.generate(world.world_data)
		9:
			interior_result = FoundationInteriorGenerator.generate(world.world_data, _demo_interior_request())
		_:
			traffic_result = FoundationTrafficMetadataGenerator.generate(world.world_data)
	authoring_session.reapply_all(world.world_data)
	_populate_record_options()
	_rebuild_playable_city(true)
	_rebuild_debug()


func _clear_road_data() -> void:
	if not _revert_grading_if_applied():
		status_label.text = "Road clearing refused: applied terrain grading no longer matches the terrain."
		return
	FoundationSiteFeatureGenerator.clear_generated(world.world_data)
	FoundationInteriorGenerator.clear_generated(world.world_data)
	FoundationTrafficMetadataGenerator.clear_generated(world.world_data)
	FoundationDistrictGenerator.clear_generated(world.world_data)
	FoundationFacadeGenerator.clear_generated(world.world_data)
	FoundationBuildingGenerator.clear_generated(world.world_data)
	FoundationParcelSubdivider.clear_generated(world.world_data)
	FoundationRoadTopologyGenerator.clear_generated_road_data(world.world_data)
	for edge in world.world_data.get_road_edges():
		if bool(edge.metadata.get("phase_3_demo_fixture", false)):
			world.world_data.unregister_record(edge.stable_id)
	FoundationRoadTopologyGenerator.clear_generated_road_data(world.world_data)
	for block in world.world_data.get_blocks():
		if block.authorship_state == FoundationSpatialRecord.AuthorshipState.GENERATED:
			world.world_data.unregister_record(block.stable_id)
	_populate_record_options()
	_rebuild_playable_city(true)
	_rebuild_debug()


func _revert_grading_if_applied() -> bool:
	if terrain_data == null or world.world_data.terrain_grading_plan == null:
		return true
	if world.world_data.terrain_grading_plan.state == FoundationTerrainGradingPlan.STATE_APPLIED:
		return FoundationTerrainGrader.revert_plan(world.world_data, terrain_data, world.world_data.terrain_grading_plan).success
	return true


func _apply_selected_state() -> void:
	var record := world.world_data.get_record(debug_view.selected_record_id)
	if record == null:
		return
	var target_id: StringName = record.target_record_id if record is FoundationOverrideRecord else record.stable_id
	var result: FoundationAuthoringResult
	match %StateOptions.selected as FoundationSpatialRecord.AuthorshipState:
		FoundationSpatialRecord.AuthorshipState.GENERATED:
			result = authoring_session.revert_override(world.world_data, target_id) if world.world_data.get_override_for_target(target_id) != null else authoring_session.unlock_record(world.world_data, target_id)
		FoundationSpatialRecord.AuthorshipState.LOCKED:
			if world.world_data.get_override_for_target(target_id) != null:
				var reverted := authoring_session.revert_override(world.world_data, target_id)
				if not reverted.success:
					_show_authoring_result(reverted)
					return
			result = authoring_session.lock_record(world.world_data, target_id)
		_:
			var target := world.world_data.get_record(target_id)
			result = authoring_session.apply_override(world.world_data, target_id, target.to_dict(), "Demo authored override") if target != null else null
	_show_authoring_result(result)


func _nudge_selected_override() -> void:
	_show_authoring_result(authoring_session.translate_record(world.world_data, _selected_target_id(), Vector2(8.0, -4.0), "Demo nudge"))


func _revert_selected_override() -> void:
	_show_authoring_result(authoring_session.revert_override(world.world_data, _selected_target_id()))


func _undo_authoring() -> void:
	_show_authoring_result(authoring_session.undo(world.world_data))


func _redo_authoring() -> void:
	_show_authoring_result(authoring_session.redo(world.world_data))


func _reapply_overrides() -> void:
	_show_authoring_result(authoring_session.reapply_all(world.world_data))


func _selected_target_id() -> StringName:
	var record := world.world_data.get_record(debug_view.selected_record_id)
	return record.target_record_id if record is FoundationOverrideRecord else debug_view.selected_record_id


func _show_authoring_result(result: FoundationAuthoringResult) -> void:
	_populate_record_options()
	_rebuild_playable_city(true)
	_rebuild_debug()
	if result != null:
		var impact := PackedStringArray()
		for layer in result.affected_layers:
			impact.append(String(layer))
		status_label.text = ("OK: " if result.success else "ERROR: ") + result.message
		if not impact.is_empty():
			status_label.text += " Impact: %s. No generators ran." % ", ".join(impact)


func _rebuild_playable_city(respawn_player := false) -> void:
	if terrain_data == null or world.world_data == null:
		city_runtime.clear_runtime()
		return
	var result := city_runtime.rebuild(world.world_data, terrain_data, terrain_origin_cell)
	if not result.success:
		push_error("Playable-city projection failed: %s" % "; ".join(result.errors))
		return
	if respawn_player:
		var spawn_position := FoundationPlayableSpawn.find_spawn(
			world.world_data,
			terrain_data,
			terrain_origin_cell,
			player.capsule_height,
			player.capsule_radius
		)
		if spawn_position.is_finite():
			player.global_position = spawn_position
			player.velocity = Vector3.ZERO


func _set_walk_mode(enabled: bool) -> void:
	walk_mode = enabled
	if walk_mode:
		camera.current = false
		player.get_view_camera().make_current()
		player.set_control_enabled(not control_panel.visible, not control_panel.visible)
		mode_label.text = "WALK  WASD / Shift / Space / mouse  |  F: fly  H: controls"
	else:
		camera.global_transform = player.get_view_camera().global_transform
		player.set_control_enabled(false, false)
		camera.make_current()
		camera.call("set_look_active", false)
		mode_label.text = "FLY  RMB + WASD / Q E / wheel  |  F: walk  H: controls"


func _demo_interior_request() -> FoundationInteriorGenerationRequest:
	var request := FoundationInteriorGenerationRequest.new()
	var buildings := world.world_data.get_buildings()
	buildings.sort_custom(func(a: FoundationBuildingRecord, b: FoundationBuildingRecord) -> bool: return String(a.stable_id) < String(b.stable_id))
	for index in range(mini(2, buildings.size())):
		request.building_ids.append(buildings[index].stable_id)
		var floors: Array[int] = [0]
		if buildings[index].floor_count > 1:
			floors.append(1)
		request.floor_indices_by_building[String(buildings[index].stable_id)] = floors
	return request


func _update_status() -> void:
	var issue_count := road_result.validation_issues.size() if road_result != null else 0
	var authoring_conflicts := 0
	for override_record in world.world_data.get_overrides():
		if override_record.conflict_state != FoundationOverrideRecord.CONFLICT_NONE:
			authoring_conflicts += 1
	var lane_count := 0
	for cross_section in world.world_data.get_road_cross_sections():
		lane_count += cross_section.lanes.size()
	status_label.text = "%d anchors | %d patterns | %d nodes | %d edges | %d logical | %d intersections | %d issues | %d blocks | %d parcels | %d buildings | %d facades | %d districts | %d parking | %d public | %d interiors | %d lanes | %d controls | %d overrides/%d conflicts | %d debug" % [
		world.world_data.get_anchors().size(),
		world.world_data.get_road_pattern_areas().size(),
		world.world_data.get_road_nodes().size(),
		world.world_data.get_road_edges().size(),
		world.world_data.get_logical_roads().size(),
		world.world_data.get_road_intersections().size(),
		issue_count,
		world.world_data.get_blocks().size(),
		world.world_data.get_parcels().size(),
		world.world_data.get_buildings().size(),
		world.world_data.get_facades().size(),
		world.world_data.get_districts().size(),
		world.world_data.get_parking_facilities().size(),
		world.world_data.get_public_features().size(),
		world.world_data.get_interiors().size(),
		lane_count,
		world.world_data.get_intersection_traffic().size(),
		world.world_data.get_overrides().size(),
		authoring_conflicts,
		debug_view.last_primitive_count,
	]
