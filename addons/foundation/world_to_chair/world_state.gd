extends RefCounted

## Render-independent world state: seed, generator version, inputs, authored overrides (pins),
## authoring history, edits, and typed namespaced custom data. Reload = regenerate baseline,
## then re-register overrides and reconcile them through FoundationAuthoringSession.reapply_all.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")

const ChairPin = preload("res://addons/foundation/world_to_chair/chair_pin.gd")

const FORMAT := "foundation.world_to_chair.state"
const FORMAT_VERSION := 1


static func capture(result: Gen.AreaResult, edits: Array = []) -> Dictionary:
	var overrides: Array = []
	var records := result.world.get_overrides()
	records.sort_custom(func(a: FoundationOverrideRecord, b: FoundationOverrideRecord) -> bool: return String(a.stable_id) < String(b.stable_id))
	for record in records:
		overrides.append(record.to_dict())
	return {
		"format": FORMAT,
		"format_version": FORMAT_VERSION,
		"seed": int(result.inputs.get("seed", 0)),
		"generator_version": int(result.inputs.get("generator_version", Gen.GENERATOR_VERSION)),
		"inputs": result.inputs.duplicate(true),
		"overrides": overrides,
		"authoring_history": result.authoring.history.to_dict(),
		"edits": edits.duplicate(true),
		"custom_data": Gen.encode_custom_data(result.custom_data),
	}


static func save_json(state: Dictionary, path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	# full_precision keeps authored float snapshots bit-exact across save/load.
	file.store_string(JSON.stringify(state, "  ", true, true))
	file.close()
	return OK


static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## Rebuilds the full area from a state dictionary (freshly captured or JSON-loaded).
static func regenerate(state: Dictionary) -> Gen.AreaResult:
	if String(state.get("format", "")) != FORMAT:
		push_error("Not a world-to-chair state dictionary.")
		return null
	var inputs: Dictionary = state.get("inputs", {}).duplicate(true)
	# JSON turns ints into floats; restore the integer inputs so serialization matches exactly.
	inputs["seed"] = int(state.get("seed", inputs.get("seed", 0)))
	inputs["generator_version"] = int(state.get("generator_version", inputs.get("generator_version", Gen.GENERATOR_VERSION)))
	var result := Gen.generate(inputs, Gen.decode_custom_data(state.get("custom_data", {})))
	for data: Dictionary in state.get("overrides", []):
		# The spatial index recomputes owning chunks/regions from world_bounds on registration.
		result.world.register_record(FoundationOverrideRecord.from_dict(data))
	var history: Dictionary = state.get("authoring_history", {})
	if not history.is_empty():
		result.authoring.history = FoundationAuthoringHistory.from_dict(history)
	var reconciled: FoundationAuthoringResult = result.authoring.reapply_all(result.world)
	if not reconciled.success:
		result.diagnostics.append("Override reconciliation: %s" % reconciled.message)
	var derived_issue := ChairPin.reconcile(result)
	if not derived_issue.is_empty():
		result.diagnostics.append(derived_issue)
	Gen.rebuild_elements(result)
	return result
