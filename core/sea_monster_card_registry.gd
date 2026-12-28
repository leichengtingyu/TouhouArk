class_name SeaMonsterCardRegistry
extends RefCounted
## One card per encounter. All queries return detached data.
## Eligibility uses day, voyage_mode and encounter_tags (any matching tag).
## phases maps each phase name to seconds. Optional phase_jitter_sec is a
## symmetric per-phase offset. Actions have unique local IDs and a phase.
## Counter rules address a local action ID; an empty prep_tag is permanent.

const DEFAULT_DATA_PATH := "res://data/sea_monsters"
const PHASES := ["telegraph", "strike", "sustained", "retreat"]
const SIDES := ["any", "left", "right"]

var _cards: Dictionary = {}
var _sources: Dictionary = {}
var _order: Array[String] = []
var _last_load_errors: Array[String] = []


func load_from_file(path: String = DEFAULT_DATA_PATH) -> bool:
	clear()
	var clean_path := path.strip_edges().trim_suffix("/")
	var files: Array[String] = []
	if clean_path.to_lower().ends_with(".json"):
		if not FileAccess.file_exists(clean_path):
			_last_load_errors.append("Missing card file: %s" % clean_path)
			return false
		files.append(clean_path)
	elif DirAccess.dir_exists_absolute(clean_path):
		_collect_files(clean_path, files)
		files.sort()
	for file_path: String in files:
		var result := CardLoader.load_card_entries(file_path)
		_last_load_errors.append_array(result.errors)
		for raw: Dictionary in result.cards:
			_register(raw, file_path)
	return not _order.is_empty()


static func _collect_files(path: String, files: Array[String]) -> void:
	var entries: PackedStringArray = []
	if path.begins_with("res://") and ResourceLoader.has_method("list_directory"):
		entries = ResourceLoader.call("list_directory", path)
	else:
		for folder: String in DirAccess.get_directories_at(path):
			entries.append(folder + "/")
		entries.append_array(DirAccess.get_files_at(path))
	for entry: String in entries:
		if entry.begins_with("."):
			continue
		if entry.ends_with("/"):
			_collect_files(path.path_join(entry.trim_suffix("/")), files)
			continue
		var name := entry.trim_suffix(".remap").trim_suffix(".import")
		var full_path := path.path_join(name)
		if name.to_lower().ends_with(".json") and not files.has(full_path):
			files.append(full_path)


func clear() -> void:
	_cards.clear()
	_sources.clear()
	_order.clear()
	_last_load_errors.clear()


func load_from_array(cards: Array) -> bool:
	clear()
	for index: int in cards.size():
		if cards[index] is Dictionary:
			_register(cards[index], "array[%d]" % index)
		else:
			_last_load_errors.append("Invalid card at array[%d]" % index)
	return not _order.is_empty()


func register_card_for_test(raw: Dictionary) -> bool:
	return _register(raw, "memory")


func _register(raw: Dictionary, source: String) -> bool:
	var id := str(raw.get("id", "")).strip_edges() if raw.get("id") is String else ""
	if _sources.has(id):
		_last_load_errors.append("Duplicate ID '%s': %s and %s" % [id, _sources[id], source])
		return false
	if not id.is_empty():
		_sources[id] = source
	var error := _schema_error(raw)
	if not error.is_empty():
		_last_load_errors.append("Invalid card '%s' at %s: %s" % [id, source, error])
		return false
	var card := raw.duplicate(true)
	card.id = id
	card.min_day = int(card.min_day)
	card.weight = float(card.weight)
	card["attack_side"] = card.get("attack_side", "random")
	card["phase_jitter_sec"] = float(card.get("phase_jitter_sec", 0.0))
	for phase: String in PHASES:
		card.phases[phase] = float(card.phases[phase])
	for action: Dictionary in card.actions:
		normalize_action_numbers(action)
	for rule: Dictionary in card.counter_rules:
		if rule.get("effect") == "replace":
			normalize_action_numbers(rule.replacement)
		elif rule.get("effect") == "shorten":
			rule.duration_sec = float(rule.duration_sec)
	_cards[id] = card
	_order.append(id)
	return true


func get_card(id: String) -> Dictionary:
	return _cards.get(id, {}).duplicate(true)


func get_all_ids() -> Array[String]:
	return _order.duplicate()


func get_last_load_errors() -> Array[String]:
	return _last_load_errors.duplicate()


func get_eligible_cards(context: Dictionary) -> Array[Dictionary]:
	var eligible: Array[Dictionary] = []
	var tags: Variant = context.get("encounter_tags", [])
	var day: Variant = context.get("day", 0)
	if not tags is Array or not is_number(day):
		return eligible
	for id: String in _order:
		var card: Dictionary = _cards[id]
		if card.enabled and day >= card.min_day and card.voyage_modes.has(context.get("voyage_mode")):
			if overlaps(card.encounter_tags, tags):
				eligible.append(card.duplicate(true))
	return eligible


static func is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func nonnegative(value: Variant) -> bool:
	return is_number(value) and value >= 0.0


static func text_value(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


static func string_array(value: Variant) -> bool:
	if not value is Array:
		return false
	for item: Variant in value:
		if not text_value(item):
			return false
	return true


static func overlaps(a: Array, b: Array) -> bool:
	for item: Variant in a:
		if b.has(item):
			return true
	return false


static func _schema_error(raw: Dictionary) -> String:
	if not text_value(raw.get("id")) or not raw.get("enabled") is bool:
		return "id / enabled"
	var day: Variant = raw.get("min_day")
	if not nonnegative(day) or day < 1 or day != floor(day) or day >= float(9223372036854775807):
		return "min_day"
	if not nonnegative(raw.get("weight")) or raw.weight <= 0.0:
		return "weight"
	for key: String in ["voyage_modes", "encounter_tags"]:
		if not string_array(raw.get(key)) or raw[key].is_empty():
			return key
	if not raw.get("phases") is Dictionary or not nonnegative(raw.get("phase_jitter_sec", 0.0)):
		return "phases / phase_jitter_sec"
	var total := 0.0
	for phase: String in PHASES:
		if not nonnegative(raw.phases.get(phase)):
			return "phases.%s" % phase
		total += float(raw.phases[phase])
	if not is_finite(total) or total <= 0.0:
		return "phases total"
	if not (raw.get("attack_side", "random") in ["random", "any", "left", "right"]):
		return "attack_side"
	if not raw.get("actions") is Array or not raw.get("counter_rules") is Array:
		return "actions / counter_rules"
	if raw.has("loot"):
		if not raw.loot is Dictionary:
			return "loot"
		for key in ["scrap", "counter_scrap", "counter_jade"]:
			if not nonnegative(raw.loot.get(key)) or raw.loot[key] != floor(raw.loot[key]):
				return "loot." + key
	var action_ids: Array[String] = []
	for action: Variant in raw.actions:
		if not action is Dictionary or not text_value(action.get("id")) or not PHASES.has(action.get("phase")):
			return "action id / phase"
		if action_ids.has(action.id) or not valid_action(action):
			return "action: %s" % action.id
		action_ids.append(action.id)
	for rule: Variant in raw.counter_rules:
		if not rule is Dictionary or not action_ids.has(rule.get("action_id")) or not _valid_rule(rule):
			return "counter_rule"
	if not raw.get("visual_assets") is Dictionary:
		return "visual_assets"
	for key: Variant in raw.visual_assets:
		if not text_value(key) or not raw.visual_assets[key] is String:
			return "visual_assets entry"
	return ""


static func valid_action(action: Dictionary) -> bool:
	if not action.get("requires_side_candidate", false) is bool or not action.get("ends_on_repair", false) is bool:
		return false
	if action.has("impact"):
		var hit: Variant = action.impact
		if not hit is Dictionary or not nonnegative(hit.get("endless_repeat_sec", 0.0)):
			return false
		if hit.has("message") and not text_value(hit.message):
			return false
		match hit.get("type"):
			"lure":
				if not _positive_duration(hit) or not nonnegative(hit.get("speed_mult")) or hit.speed_mult > 1:
					return false
			"slam", "tangle":
				if not string_array(hit.get("kinds")) or hit.kinds.is_empty():
					return false
			"power_disrupt":
				pass
			_:
				return false
	match action.get("type"):
		"emit_warning":
			return text_value(action.get("message")) and not action.has("duration_sec")
		"apply_target_bias":
			return text_value(action.get("zone")) and nonnegative(action.get("weight_multiplier")) and _positive_duration(action)
		"apply_flood_modifier":
			var op: Variant = action.get("op")
			return text_value(action.get("stat_key")) and is_number(op) and op == floor(op) and op >= 0 and op <= 2 and is_number(action.get("value")) and _positive_duration(action)
	return false


static func normalize_action_numbers(action: Dictionary) -> void:
	match action.type:
		"apply_target_bias":
			action.weight_multiplier = float(action.weight_multiplier)
			action.duration_sec = float(action.duration_sec)
		"apply_flood_modifier":
			action.op = int(action.op)
			action.value = float(action.value)
			action.duration_sec = float(action.duration_sec)


static func _positive_duration(action: Dictionary) -> bool:
	return nonnegative(action.get("duration_sec")) and action.duration_sec > 0.0


static func _valid_rule(rule: Dictionary) -> bool:
	if not nonnegative(rule.get("repel_after", 0.0)) or (rule.has("banner") and not text_value(rule.banner)):
		return false
	var tags: Variant = rule.get("counter_tags", [])
	var traits: Variant = rule.get("traits", [])
	if not string_array(tags) or not string_array(traits) or (tags.is_empty() and traits.is_empty()):
		return false
	if not rule.get("side", "any") in ["any", "attack", "left", "right"]:
		return false
	if not rule.get("requires_power", false) is bool or not rule.get("prep_tag", "") is String:
		return false
	match rule.get("effect", "block"):
		"block":
			return true
		"shorten":
			return _positive_duration(rule)
		"replace":
			return rule.get("replacement") is Dictionary and valid_action(rule.replacement)
	return false
