extends RefCounted
## 正式槽位的版本、校验和文件替换。沙盒负责何时允许存取。

const DEFAULT_PATH := "user://save_slot_1.json"
const SCHEMA_VERSION := 1

var _path: String


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


func write(state: Dictionary) -> Error:
	var save_state: Dictionary = state.duplicate(true)
	# 调试满槽注入绝不写入正式存档；正式档 unlocked_slots 只含自然槽，读档恢复后调试标记恒为 false。
	if save_state.get("crew") is Dictionary:
		(save_state["crew"] as Dictionary).erase("debug_unlock_all")
	var meta := {
		"day": save_state.cycle.day_index,
		"voyage_mode": save_state.voyage.voyage_mode,
		"crew_count": save_state.crew.roster.size() + 1,
		"run_seed": save_state.run_seed,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
	}
	if save_state.crew.has("captain_id"):
		meta["captain_id"] = save_state.crew.captain_id
	if save_state.has("difficulty_id"):
		meta["difficulty_id"] = Difficulty.normalize_id(str(save_state.difficulty_id))
	var payload := _ascii_json(JSON.stringify(save_state, "", true, true))
	var envelope := {"schema_version": SCHEMA_VERSION, "meta": meta, "payload": payload, "sha256": payload.sha256_text()}
	var temp := "%s.tmp.%d" % [_path, OS.get_process_id()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(JSON.stringify(envelope))
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK:
		DirAccess.remove_absolute(temp)
		return error if error != OK else ERR_FILE_CANT_WRITE
	error = DirAccess.rename_absolute(temp, _path)
	if error != OK:
		DirAccess.remove_absolute(temp)
	return error


func read() -> Dictionary:
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return {"error": FileAccess.get_open_error()}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	# The writer escapes Unicode inside the JSON payload. Reject invalid bytes
	# before passing the envelope to the text parser.
	for byte: int in bytes:
		if byte == 0 or byte > 127:
			return {"error": ERR_FILE_CORRUPT}
	var envelope: Variant = _parse(bytes.get_string_from_ascii())
	if not envelope is Dictionary or envelope.get("schema_version") != SCHEMA_VERSION:
		return {"error": ERR_FILE_CORRUPT}
	var payload: Variant = envelope.get("payload")
	var meta: Variant = envelope.get("meta")
	if not payload is String or payload.sha256_text() != envelope.get("sha256") or not meta is Dictionary:
		return {"error": ERR_FILE_CORRUPT}
	var state: Variant = _parse(payload)
	if not state is Dictionary or not _valid_day_state(state, meta):
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "meta": meta, "state": state}


static func _parse(source: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(source) == OK else null


static func _ascii_json(source: String) -> String:
	var parts := PackedStringArray()
	var start := 0
	for index in source.length():
		var code := source.unicode_at(index)
		if code <= 127:
			continue
		parts.append(source.substr(start, index - start))
		if code <= 0xffff:
			parts.append("\\u%04x" % code)
		else:
			code -= 0x10000
			parts.append("\\u%04x\\u%04x" % [0xd800 + (code >> 10), 0xdc00 + (code & 0x3ff)])
		start = index + 1
	parts.append(source.substr(start))
	return "".join(parts)


static func _valid_day_state(state: Dictionary, meta: Dictionary) -> bool:
	if state.get("version") != 1 or not state.has_all(["run_seed", "report", "surged", "start_hull", "next_weather", "paused"]):
		return false
	if state.has(OddityContraptionAdapter.SAVE_KEY) and not state[OddityContraptionAdapter.SAVE_KEY] is Dictionary:
		return false
	if state.has(SeaMonsterAdapter.SAVE_KEY) and not state[SeaMonsterAdapter.SAVE_KEY] is Dictionary:
		return false
	if not valid_exclusive_locks(state.get("permanent_run_exclusive_locks", {})):
		return false
	for key: String in ["voyage", "ship", "cycle", "crew", "weather", "events", "actions", "hazards", "player"]:
		if not state.get(key) is Dictionary or state[key].is_empty():
			return false
	if not state.report is Dictionary or not state.surged is Array or state.paused != false:
		return false
	if not state.report.has_all(["report", "active", "dawn", "crew", "damaged", "jade", "recruit", "summary"]):
		return false
	if not state.player.has_all(["cell", "position", "target", "moving", "climb", "fall", "landing", "velocity", "speed"]):
		return false
	if not state.hazards.has_all(["active", "phase", "running", "survived", "hull", "repairs", "timer", "index", "rng", "serial"]):
		return false
	if not _valid_hazard_optional_fields(state.hazards):
		return false
	for key: String in ["grid", "deck_ops", "economy", "flood"]:
		if not state.ship.get(key) is Dictionary or state.ship[key].is_empty():
			return false
	if not _valid_flood_optional_fields(state.ship.flood):
		return false
	if not _valid_grid_optional_fields(state.ship.grid):
		return false
	if not _valid_hull_tier_optional_state(state):
		return false
	if not _valid_emergency_items_optional_state(state):
		return false
	var grid: Dictionary = state.ship.grid
	if not _integer_in_range(grid.get("width"), GridModel.MIN_DIMENSION, GridModel.MAX_DIMENSION):
		return false
	if not _integer_in_range(grid.get("height"), GridModel.MIN_DIMENSION, GridModel.MAX_DIMENSION):
		return false
	if not _integer_in_range(grid.get("cell_size"), GridModel.MIN_CELL_SIZE, GridModel.MAX_CELL_SIZE):
		return false
	if not _integer_in_range(grid.get("top_extent"), 0, GridModel.MAX_TOP_EXTENT):
		return false
	if not grid.get("cell_types") is Array or grid.cell_types.size() != grid.width * (grid.height + grid.top_extent):
		return false
	if not state.ship.deck_ops.get("registry") is Dictionary or not state.ship.deck_ops.registry.get("segments") is Array:
		return false
	var cycle: Dictionary = state.cycle
	for key: String in ["day_duration", "night_duration", "summary_duration"]:
		var duration: Variant = cycle.get(key)
		if not (duration is int or duration is float) or duration < GameCycle.MIN_DURATION or duration > GameCycle.MAX_DURATION:
			return false
	if not _positive_integer(state.hazards.get("hull")):
		return false
	var seed: Variant = state.run_seed
	var mode: Variant = state.voyage.get("voyage_mode")
	return (
		cycle.get("phase") == GameCycle.Phase.DAY and cycle.get("is_running") == true
		and state.voyage.get("run_state") == "running" and mode in ["standard", "endless"]
		and seed is String and str(int(seed)) == seed
		and state.weather.get("run_seed") == seed and state.events.get("run_seed") == seed
		and meta.get("run_seed") == seed and meta.get("voyage_mode") == mode
		and _positive_integer(meta.get("day")) and meta.day == cycle.get("day_index")
		and (not meta.has("captain_id") or (meta.captain_id is String and meta.captain_id == state.crew.get("captain_id")))
		and state.crew.get("roster") is Array and meta.get("crew_count") == state.crew.roster.size() + 1
		and _positive_integer(meta.get("saved_at_unix"))
		and (not state.has("difficulty_id") or (state.difficulty_id is String
			and Difficulty.order().has(state.difficulty_id)))
		and (not meta.has("difficulty_id") or (meta.difficulty_id is String
			and (not state.has("difficulty_id") or meta.difficulty_id == state.difficulty_id)))
	)


static func valid_exclusive_locks(locks: Variant) -> bool:
	if not locks is Dictionary:
		return false
	for key: Variant in locks:
		if not key is String or key.is_empty() or not locks[key] is String or locks[key].is_empty():
			return false
	return true


static func _positive_integer(value: Variant) -> bool:
	return (value is int or value is float) and value > 0 and value == floor(value)


static func _integer_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and value >= minimum and value <= maximum and value == floor(value)


## 第 6B 棒新增可选字段校验：旧档缺失全部放行；存在时严格校验类型与范围。
static func _valid_hazard_optional_fields(hazards: Dictionary) -> bool:
	if hazards.has("mitigation_bank"):
		var bank: Variant = hazards["mitigation_bank"]
		if not (bank is int or bank is float) or not is_finite(float(bank)):
			return false
	if hazards.has("daily_first_damage_used") and not hazards["daily_first_damage_used"] is bool:
		return false
	if hazards.has("evade_rng_state"):
		var evade_state: Variant = hazards["evade_rng_state"]
		if not evade_state is String or (evade_state as String).strip_edges().is_empty():
			return false
	return true


static func _valid_flood_optional_fields(flood: Dictionary) -> bool:
	if flood.has("auto_reset_used_today"):
		if not _non_negative_integer(flood["auto_reset_used_today"]):
			return false
	if flood.has("trip_delay_timers"):
		var timers: Variant = flood["trip_delay_timers"]
		if not timers is Array:
			return false
		for item_var: Variant in timers as Array:
			if not item_var is Dictionary:
				return false
			var item: Dictionary = item_var as Dictionary
			if not _integer_number(item.get("x")) or not _integer_number(item.get("y")):
				return false
			var sec: Variant = item.get("sec")
			if not (sec is int or sec is float) or not is_finite(float(sec)) or float(sec) < 0.0:
				return false
	return true


static func _valid_grid_optional_fields(grid: Dictionary) -> bool:
	var occupants: Variant = grid.get("occupants", [])
	if not occupants is Array:
		return false
	for entry_var: Variant in occupants as Array:
		if not entry_var is Dictionary:
			continue
		var entry: Dictionary = entry_var as Dictionary
		if entry.has("paid_scrap"):
			var paid: Variant = entry["paid_scrap"]
			if not _integer_number(paid) or int(paid) < -1:
				return false
		if entry.has("cell_offsets"):
			var size: Variant = entry.get("size")
			if not size is Array or size.size() != 2 or not _integer_number(size[0]) or not _integer_number(size[1]) or size[0] <= 0 or size[1] <= 0 or size[0] > GridModel.MAX_DIMENSION or size[1] > GridModel.MAX_DIMENSION:
				return false
			if entry.get("row_step", 1) != 1 or CellFootprint.parse(entry.cell_offsets, Vector2i(int(size[0]), int(size[1]))).is_empty():
				return false
	if grid.has("structure_paid"):
		var raw_paid: Variant = grid["structure_paid"]
		if not raw_paid is Dictionary:
			return false
		var paid_map: Dictionary = raw_paid as Dictionary
		for key: String in ["ladders", "platforms", "cantilevers"]:
			if not paid_map.has(key):
				continue
			var entries: Variant = paid_map[key]
			if not entries is Array:
				return false
			for item_var: Variant in entries as Array:
				if not item_var is Array or (item_var as Array).size() < 3:
					return false
				var triple: Array = item_var as Array
				if not _integer_number(triple[0]) or not _integer_number(triple[1]) \
						or not _integer_number(triple[2]) or int(triple[2]) < 0:
					return false
	return true


static func _non_negative_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value == floor(value)


static func _integer_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floor(value)


static func _valid_hull_tier_optional_state(state: Dictionary) -> bool:
	if not state.has("hull_tier_state"):
		return true
	var raw: Variant = state.get("hull_tier_state")
	if not raw is Dictionary:
		return false
	var hts: Dictionary = raw as Dictionary
	if hts.has("unlocked_tier_index") and not _integer_in_range(hts.get("unlocked_tier_index"), 1, 3):
		return false
	if hts.has("visual_tier_id"):
		var vid: Variant = hts.get("visual_tier_id")
		if not vid is String or (vid as String).strip_edges().is_empty():
			return false
	if hts.has("claimed_milestone_tiers"):
		var claimed: Variant = hts.get("claimed_milestone_tiers")
		if not claimed is Array:
			return false
		for item: Variant in claimed as Array:
			if not item is String or (item as String).strip_edges().is_empty():
				return false
	return true


static func _valid_emergency_items_optional_state(state: Dictionary) -> bool:
	if not state.has("emergency_items_state"):
		return true
	var raw: Variant = state.get("emergency_items_state")
	if not raw is Dictionary:
		return false
	var es: Dictionary = raw as Dictionary
	if es.has("inventory"):
		var inv: Variant = es.get("inventory")
		if not inv is Dictionary:
			return false
		for key_var: Variant in (inv as Dictionary).keys():
			if not key_var is String or not _non_negative_integer((inv as Dictionary)[key_var]):
				return false
	if es.has("ward_active") and not (es.get("ward_active") is bool):
		return false
	return true
