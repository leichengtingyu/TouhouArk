class_name ContraptionChipRuntime
extends RefCounted
## The runtime returns declarative commands for future adapters. Cards and
## snapshots contain no scene references. Prep alone spends the shared budget.
## A paid preparation is tied to the day's instance; moving does not reset it.

const DATA_PATH := "res://data/blocks/oddity"
const TRIGGERS := ["day_start", "night_start", "prepared", "power", "status", "warning", "repair"]
const STATS := ["power_capacity", "power_trip_threshold_bonus_pct", "pump_efficiency", "leak_inflow_rate", "repair_speed", "cold_resistance", "humidity", "oxygen", "power_draw"]
const PREP_REASON := &"contraption_prep"

var _prep: Dictionary = {}
var _last_prep_day := 0
var _fired: Dictionary = {}
var _salvage_count := 0
var _seen: Array[String] = []


## Optional fields are validated before attaching them to the shared card.
static func configure_card(card: BlockDefinition, raw: Dictionary) -> bool:
	var chips: Variant = raw.get("contraption_chips", [])
	var prep: Variant = raw.get("daily_prep", {})
	var tags: Variant = raw.get("counter_tags", [])
	if not chips is Array or not prep is Dictionary or not tags is Array:
		return false
	var parsed_tags: Array[String] = []
	for tag: Variant in tags:
		if not _text(tag):
			return false
		if not parsed_tags.has(tag):
			parsed_tags.append(tag)
	if raw.has("daily_prep") and not _valid_prep(prep):
		return false
	var parsed_chips: Array[Dictionary] = []
	var ids: Array[String] = []
	for chip: Variant in chips:
		if not chip is Dictionary or not _valid_chip(chip) or ids.has(chip.id):
			return false
		if (chip.get("requires_prep", false) or chip.trigger == "prepared") and prep.is_empty():
			return false
		ids.append(chip.id)
		parsed_chips.append(chip.duplicate(true))
	card.contraption_chips = parsed_chips
	card.daily_prep = prep.duplicate(true)
	card.counter_tags = parsed_tags
	return true


static func _text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _nonnegative(value: Variant) -> bool:
	return _number(value) and value >= 0.0


static func _positive_integer(value: Variant) -> bool:
	return _number(value) and value > 0 and value == floor(value) and value < float(9223372036854775807)


static func _valid_prep(prep: Dictionary) -> bool:
	return _text(prep.get("tag")) and _positive_integer(prep.get("scrap_cost")) and prep.get("requires_power", false) is bool


static func _valid_chip(chip: Dictionary) -> bool:
	if not _text(chip.get("id")) or not TRIGGERS.has(chip.get("trigger")):
		return false
	for key: String in ["requires_power", "requires_prep", "once_per_day"]:
		if not chip.get(key, false) is bool:
			return false
	var chance: Variant = chip.get("chance", 1.0)
	if not _nonnegative(chance) or chance > 1.0:
		return false
	match chip.get("type"):
		"stat_modifier":
			var op: Variant = chip.get("op")
			return STATS.has(chip.get("stat_key")) and _number(op) and op == floor(op) and op >= 0 and op <= 2 and _number(chip.get("value")) and _nonnegative(chip.get("duration_sec")) and chip.duration_sec > 0.0
		"power_side_effect":
			return chip.get("effect") in ["microshake", "overload"] and _nonnegative(chip.get("strength"))
		"repair_hull":
			return _positive_integer(chip.get("amount"))
		"status_guard":
			return _text(chip.get("status_tag")) and (chip.get("mode") == "absorb" or (chip.get("mode") == "shorten" and _nonnegative(chip.get("duration_sec")) and chip.duration_sec > 0.0))
		"warning_lead":
			return _nonnegative(chip.get("seconds")) and chip.seconds > 0.0
	return false


## Standalone optional card directory. Enumerate packaged resources first.
static func load_oddity_entries(path: String = DATA_PATH) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(path):
		return entries
	var files: Array[String] = []
	_collect_json(path, files)
	files.sort()
	for file: String in files:
		entries.append_array(CardLoader.load_card_entries(file).cards)
	return entries


static func _collect_json(path: String, files: Array[String]) -> void:
	var names: PackedStringArray = []
	if path.begins_with("res://") and ResourceLoader.has_method("list_directory"):
		names = ResourceLoader.call("list_directory", path)
	else:
		for folder: String in DirAccess.get_directories_at(path):
			names.append(folder + "/")
		names.append_array(DirAccess.get_files_at(path))
	for name: String in names:
		if name.begins_with("."):
			continue
		if name.ends_with("/"):
			_collect_json(path.path_join(name.trim_suffix("/")), files)
		else:
			var file := path.path_join(name.trim_suffix(".remap").trim_suffix(".import"))
			if file.to_lower().ends_with(".json") and not files.has(file):
				files.append(file)


func try_prepare(day: int, is_day: bool, grid: GridModel, occupant_id: int, economy: ScrapEconomy, powered: bool = false) -> bool:
	if not is_day or day <= _last_prep_day or grid == null or economy == null:
		return false
	var occupant := grid.get_occupant(occupant_id)
	if occupant == null:
		return false
	var card: BlockDefinition = grid.block_rules.get(occupant.block_type)
	if card == null or card.daily_prep.is_empty() or not _valid_prep(card.daily_prep):
		return false
	var prep := card.daily_prep
	var cost := int(prep.scrap_cost)
	if (prep.get("requires_power", false) and not powered) or not economy.can_afford(cost):
		return false
	# Reserve before the economy emits its synchronous balance signal.
	var previous_day := _last_prep_day
	var previous_prep := _prep
	_last_prep_day = day
	_prep = {"day": day, "instance_key": str(occupant_id), "block_type": str(card.id), "tag": prep.tag, "used": false}
	if not economy.spend_scrap(cost, PREP_REASON):
		_last_prep_day = previous_day
		_prep = previous_prep
		return false
	return true


func on_dawn(day: int) -> void:
	if not _prep.is_empty() and day > _prep.day:
		_prep = {}
	for key: String in _fired.keys():
		if int(_fired[key]) < day:
			_fired.erase(key)


func _prepared(day: int, occupant: GridModel.Occupant) -> bool:
	return not _prep.is_empty() and not _prep.used and _prep.day == day and _prep.instance_key == str(occupant.id) and _prep.block_type == str(occupant.block_type)


## Consumes a previously paid daily chip; no second charge. This can accept
## the consume_preparation command emitted by SeaMonsterSystem directly.
func consume_preparation(command: Dictionary) -> bool:
	if _prep.is_empty() or _prep.used or command.get("day") != _prep.day or command.get("instance_key") != _prep.instance_key or command.get("prep_tag") != _prep.tag:
		return false
	_prep.used = true
	return true


## Layout snapshot for other plug-ins. Power and side are live adapter inputs,
## keyed by occupant ID; missing power is false and missing side is any.
func counter_snapshot(grid: GridModel, day: int, powered: Dictionary = {}, sides: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if grid == null:
		return result
	for occupant: GridModel.Occupant in grid.get_all_occupants():
		var card: BlockDefinition = grid.block_rules.get(occupant.block_type)
		if card == null:
			continue
		result.append({"instance_key": str(occupant.id), "counter_tags": card.counter_tags.duplicate(),
			"traits": card.traits.duplicate(), "side": sides.get(occupant.id, "any"),
			"powered": powered.get(occupant.id, false) == true,
			"prepared_chips": [_prep.tag] if _prepared(day, occupant) else []})
	return result


## Evaluate a trigger against the final layout. The adapter supplies a serial
## for repeatable per-event chance. Timed modifiers carry a scoped source ID.
## Status guards apply only to the named incoming status. Paid effects consume
## the daily marker once, while several chips on that prepared card may fire
## atomically as part of the same trigger.
func evaluate_trigger(trigger: String, day: int, grid: GridModel, powered: Dictionary = {}, context: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if grid == null or not TRIGGERS.has(trigger) or day < 1:
		return result
	for occupant: GridModel.Occupant in grid.get_all_occupants():
		var card: BlockDefinition = grid.block_rules.get(occupant.block_type)
		if card == null:
			continue
		var has_prep := _prepared(day, occupant)
		var use_prep := false
		for chip: Dictionary in card.contraption_chips:
			if chip.trigger != trigger or (chip.get("requires_power", false) and powered.get(occupant.id, false) != true):
				continue
			var needs_prep: bool = chip.get("requires_prep", false) or trigger == "prepared"
			if needs_prep and not has_prep:
				continue
			if chip.type == "status_guard" and chip.status_tag != context.get("status_tag"):
				continue
			var key := "%d/%s" % [occupant.id, chip.id]
			var once: bool = chip.get("once_per_day", trigger in ["day_start", "night_start", "prepared"])
			if once and _fired.get(key, 0) == day:
				continue
			var chance: float = chip.get("chance", 1.0)
			if chance < 1.0:
				var rng := EventSystem.create_domain_rng(int(context.get("run_seed", 0)), day, "contraption/%s/%s/%d" % [key, trigger, int(context.get("serial", 0))])
				if rng.randf() >= chance:
					continue
			var command := chip.duplicate(true)
			command["source_id"] = "contraption/%d/%s" % [day, key]
			command["instance_key"] = str(occupant.id)
			result.append(command)
			if once:
				_fired[key] = day
			use_prep = use_prep or needs_prep
		if use_prep:
			_prep.used = true
	return result


## The caller passes eligibility-filtered salvage cards marked contraption.
## Unlocked cards are excluded here as a second guard. Empty result means
## fall back to the existing pool. Querying does not advance the counter.
func pick_salvage_guarantee(candidates: Array, run_seed: int, day: int) -> Dictionary:
	if (_salvage_count + 1) % 3 != 0:
		return {}
	var pool: Array[Dictionary] = []
	var unseen: Array[Dictionary] = []
	for item: Variant in candidates:
		if not item is Dictionary or item.get("contraption", false) != true or item.get("unlocked", false) == true or item.get("eligible", true) != true:
			continue
		if not _text(item.get("id")) or not _nonnegative(item.get("weight")) or item.weight <= 0.0:
			continue
		pool.append(item)
		if not _seen.has(item.id):
			unseen.append(item)
	if not unseen.is_empty():
		pool = unseen
	if pool.is_empty():
		return {}
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	var maximum := 0.0
	for card: Dictionary in pool:
		maximum = maxf(maximum, card.weight)
	var total := 0.0
	for card: Dictionary in pool:
		total += card.weight / maximum
	var rng := EventSystem.create_domain_rng(run_seed, day, "contraption_salvage/%d" % _salvage_count)
	var roll := rng.randf() * total
	for card: Dictionary in pool:
		roll -= card.weight / maximum
		if roll < 0.0:
			return card.duplicate(true)
	return pool.back().duplicate(true)


func record_salvage_opened(card_id: String, contraption: bool = false) -> void:
	if card_id.is_empty():
		return
	_salvage_count += 1
	if contraption and not _seen.has(card_id):
		_seen.append(card_id)


func export_state() -> Dictionary:
	return {"last_prep_day": _last_prep_day, "prep": _prep.duplicate(true), "fired": _fired.duplicate(true), "salvage_count": _salvage_count, "seen": _seen.duplicate()}


func import_state(data: Dictionary) -> void:
	_last_prep_day = int(data.last_prep_day) if _positive_integer(data.get("last_prep_day")) else 0
	_salvage_count = int(data.salvage_count) if _positive_integer(data.get("salvage_count")) else 0
	_prep = {}
	var prep: Variant = data.get("prep")
	if prep is Dictionary and prep.get("day") == _last_prep_day and _last_prep_day > 0 and _text(prep.get("instance_key")) and _text(prep.get("block_type")) and _text(prep.get("tag")) and prep.get("used") is bool:
		_prep = prep.duplicate(true)
		_prep.day = _last_prep_day
	_fired = {}
	var fired: Variant = data.get("fired")
	if fired is Dictionary:
		for key: Variant in fired:
			if _text(key) and _positive_integer(fired[key]):
				_fired[key] = int(fired[key])
	_seen.clear()
	var seen: Variant = data.get("seen")
	if seen is Array:
		for id: Variant in seen:
			if _text(id) and not _seen.has(id):
				_seen.append(id)
