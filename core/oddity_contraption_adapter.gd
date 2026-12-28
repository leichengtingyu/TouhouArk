class_name OddityContraptionAdapter
extends RefCounted
## Owns the optional voyage ledger and the bridge from cartridge instructions
## to public simulation APIs. Created only if the catalog has relevant cards.

const SAVE_KEY := "oddity_contraptions"
const SOURCE_PREFIX := "contraption/"
const STAT_KEYS := {"pump_efficiency": &"pump_efficiency", "leak_inflow_rate": &"leak_inflow_rate",
	"power_trip_threshold_bonus_pct": FloodSystem.STAT_POWER_TRIP_THRESHOLD_PCT, "repair_speed": &"crew.repair_speed"}

var runtime := ContraptionChipRuntime.new()
var panel: HudOddityPrep
var _game: Node
var _flags: Dictionary = {}
var _oddity_flags: Dictionary = {}
var _pending_salvage := ""
var _pending_oddity := false
var _sources: Dictionary = {}
var _last_power: Dictionary = {}
var _last_hazards: Dictionary = {}
var _last_status: Dictionary = {}
var _serial := 0
var _refreshing := false


static func has_cards(catalog: Dictionary) -> bool:
	for card: BlockDefinition in catalog.values():
		if not card.contraption_chips.is_empty() or not card.daily_prep.is_empty() or not card.counter_tags.is_empty():
			return true
	return false


func setup(game: Node) -> void:
	_game = game
	for id: StringName in game._grid.block_rules:
		var card: BlockDefinition = game._grid.block_rules[id]
		var meta: Dictionary = game._controller.get_block_meta(id)
		var flag: String = meta.get("required_flag", "")
		if flag.is_empty() or meta.get("owner", &"") != &"" or card.hide_from_build_bar:
			continue
		if not _flags.has(flag):
			_flags[flag] = []
		_flags[flag].append(id)
		if not card.contraption_chips.is_empty() or not card.daily_prep.is_empty() or not card.counter_tags.is_empty():
			_oddity_flags[flag] = true
	EventBus.scrap_changed.connect(_on_scrap_changed)
	EventBus.flood_updated.connect(_on_flood_updated)
	refresh_ui()


func _card_flags(card: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for option: Dictionary in card.get("options", []):
		for effect: Dictionary in option.get("effects", []):
			if effect.type == EventCardRegistry.EFF_SET_FLAG and effect.params.get("value", true) == true:
				var flag: String = effect.params.flag
				if _oddity_flags.has(flag) and not result.has(flag):
					result.append(flag)
	return result


func is_unlocked_oddity(card: Dictionary) -> bool:
	var flags := _card_flags(card)
	return not flags.is_empty() and flags.all(func(flag: String) -> bool: return _game._event_system.has_flag(flag))


func guarantee_due() -> bool:
	return not _oddity_flags.is_empty() and (int(runtime.export_state().salvage_count) + 1) % 3 == 0


func pick_salvage_guarantee(eligible: Array[Dictionary], run_seed: int, day: int) -> Dictionary:
	var candidates: Array[Dictionary] = []
	var by_id := {}
	for card: Dictionary in eligible:
		if _card_flags(card).is_empty() or is_unlocked_oddity(card):
			continue
		var id := str(card.id)
		candidates.append({"id": id, "contraption": true, "weight": card.weight})
		by_id[id] = card
	var picked := runtime.pick_salvage_guarantee(candidates, run_seed, day)
	return by_id.get(picked.get("id", ""), {})


## Stage a successfully selected C card. Commit only on the player's actual
## choice, so closing the modal without an option never advances the seat.
func stage_salvage(card: Dictionary) -> void:
	_pending_salvage = str(card.get("id", ""))
	_pending_oddity = not _card_flags(card).is_empty()


func cancel_salvage() -> void:
	_pending_salvage = ""
	_pending_oddity = false


func on_option_resolved(before: Dictionary, card: Dictionary) -> void:
	if not _pending_salvage.is_empty() and _pending_salvage == str(card.get("id", "")):
		runtime.record_salvage_opened(_pending_salvage, _pending_oddity)
	cancel_salvage()
	var ids: Array[StringName] = []
	for flag: String in _flags:
		if not before.has(flag) and _game._event_system.has_flag(flag):
			ids.append_array(_flags[flag])
	if not ids.is_empty():
		_game._hud.refresh_special_furniture_buttons()
		_game.blueprints.enqueue_facility_ids(ids)


static func powered_layout(grid: GridModel, flood: FloodSystem) -> Dictionary:
	var powered := {}
	var sources := flood.get_sources()
	var loads := flood.get_load_cells()
	for occupant: GridModel.Occupant in grid.get_all_occupants():
		var card: BlockDefinition = grid.block_rules.get(occupant.block_type)
		if card == null:
			continue
		var cell := occupant.origin
		powered[occupant.id] = (sources.has(cell) and card.is_power_source and flood.circuit_state(cell) >= 0.0) or (card.consumes_power and loads.has(cell) and not flood.is_pump_cell_redundant(cell) and flood.power_status(cell).is_empty())
	return powered


static func side_layout(grid: GridModel, ops: M2DeckOps) -> Dictionary:
	var sides := {}
	var edges := ops.hull_edges()
	var center := (edges.x + edges.y) * 0.5
	for occupant: GridModel.Occupant in grid.get_all_occupants():
		var cells := occupant.get_occupied_cells()
		var mean_x := 0.0
		for cell: Vector2i in cells:
			mean_x += cell.x
		mean_x /= maxf(1.0, cells.size())
		sides[occupant.id] = "left" if mean_x < center else ("right" if mean_x > center else "any")
	return sides


func get_counter_snapshot() -> Array[Dictionary]:
	return runtime.counter_snapshot(_game._grid, _game._cycle.day_index, powered_layout(_game._grid, _game._flood), side_layout(_game._grid, _game._ops))


func consume_preparation(command: Dictionary) -> bool:
	var consumed := runtime.consume_preparation(command)
	if consumed:
		refresh_ui()
	return consumed


func can_prepare(instance_key: int) -> bool:
	if _game._cycle.phase != GameCycle.Phase.DAY or _game.is_event_modal_open() or _game.voyage.run_state != "running":
		return false
	var occupant: GridModel.Occupant = _game._grid.get_occupant(instance_key)
	if occupant == null or _game._cycle.day_index <= int(runtime.export_state().last_prep_day):
		return false
	var card: BlockDefinition = _game._grid.block_rules.get(occupant.block_type)
	if card == null or card.daily_prep.is_empty():
		return false
	return _game._economy.can_afford(int(card.daily_prep.scrap_cost)) and (not card.daily_prep.get("requires_power", false) or powered_layout(_game._grid, _game._flood).get(instance_key, false))


func try_prepare(instance_key: int) -> bool:
	_game._flood.refresh_power_distribution_if_dirty()
	if not can_prepare(instance_key):
		return false
	var powered := powered_layout(_game._grid, _game._flood)
	if not runtime.try_prepare(_game._cycle.day_index, true, _game._grid, instance_key, _game._economy, powered.get(instance_key, false)):
		return false
	_trigger("prepared", powered)
	refresh_ui()
	return true


func on_day_start(day: int) -> void:
	clear_sources()
	runtime.on_dawn(day)
	_trigger("day_start")
	refresh_ui()


func on_night_start() -> void:
	_game._flood.refresh_power_distribution_if_dirty()
	_last_power = {}
	_last_hazards = {}
	_last_status = {}
	var prep_info: Dictionary = runtime.export_state().get("prep", {})
	var prep_tag: String = str(prep_info.get("tag", "")) if not prep_info.is_empty() and not bool(prep_info.get("used", true)) else ""
	var reserve_prep: bool = not prep_tag.is_empty() and _game.sea_monster_adapter != null and _game.sea_monster_adapter.has_active_prep_counter(prep_tag)
	if reserve_prep:
		var masked := runtime.export_state()
		masked.prep.used = true
		runtime.import_state(masked)
	_trigger("night_start")
	_trigger("warning")
	if reserve_prep:
		var unmasked := runtime.export_state()
		if not unmasked.prep.is_empty():
			unmasked.prep.used = false
		runtime.import_state(unmasked)
	tick_night(0.0)
	refresh_ui()


func on_night_end() -> void:
	clear_sources()
	runtime.on_dawn(_game._cycle.day_index + 1)
	refresh_ui()


func tick_night(_delta: float) -> void:
	var power := powered_layout(_game._grid, _game._flood)
	for source: String in _sources.keys():
		var info: Dictionary = _sources[source]
		if _game._grid.get_occupant(int(info.instance_key)) == null or (info.requires_power and not power.get(int(info.instance_key), false)):
			_game._flood.remove_stat_modifiers_by_source(StringName(source))
			_sources.erase(source)
	# Power-trigger instructions are emitted on a new live power edge.
	var live_edge := false
	for id: int in power:
		if power[id] and not _last_power.get(id, false):
			live_edge = true
	_last_power = power
	if live_edge:
		_trigger("power", power)
	var hazards := {}
	var new_hazard := false
	for hazard: Interactable in _game._hazards.get_active_hazards():
		hazards[hazard.get_instance_id()] = true
		new_hazard = new_hazard or not _last_hazards.has(hazard.get_instance_id())
	_last_hazards = hazards
	if new_hazard:
		_trigger("repair", power)
	var status := {}
	for cell: Vector2i in _game._flood.get_impaired_pump_cells():
		var impairment: Dictionary = _game._flood.get_pump_impairment(cell)
		var tag: String = impairment.get("kind", "")
		if tag.is_empty():
			continue
		status[cell] = tag
		if _last_status.get(cell, "") != tag:
			_trigger("status", power, {"status_tag": tag, "status_cell": cell})
	_last_status = status


func _trigger(trigger: String, powered: Dictionary = {}, extra: Dictionary = {}) -> Array[Dictionary]:
	if powered.is_empty():
		powered = powered_layout(_game._grid, _game._flood)
	_serial += 1
	var context := {"run_seed": _game.run_seed, "serial": _serial}
	context.merge(extra, true)
	var commands := runtime.evaluate_trigger(trigger, _game._cycle.day_index, _game._grid, powered, context)
	for command: Dictionary in commands:
		if extra.has("status_cell"):
			command["status_cell"] = extra.status_cell
		_apply(command)
	return commands


## Status adapters may request the matching guard when a tagged condition occurs.
func evaluate_status_guard(status_tag: String) -> Array[Dictionary]:
	return _trigger("status", {}, {"status_tag": status_tag})


func _apply(command: Dictionary) -> void:
	var source := StringName(command.source_id)
	match command.type:
		"stat_modifier":
			var key: StringName = STAT_KEYS.get(command.stat_key, StringName(command.stat_key))
			var op := int(command.op)
			var value := float(command.value)
			if command.stat_key == "power_capacity":
				var occupant: GridModel.Occupant = _game._grid.get_occupant(int(command.instance_key))
				if occupant == null:
					return
				var card: BlockDefinition = _game._grid.block_rules.get(occupant.block_type)
				if card == null or not card.is_power_source:
					return
				key = FloodSystem.STAT_POWER_CAPACITY_BONUS
				if op == ModifierStack.Op.MULT:
					value *= card.power_capacity
					op = ModifierStack.Op.ADD
				elif op == ModifierStack.Op.OVERRIDE:
					value -= card.power_capacity
					op = ModifierStack.Op.ADD
			if key != &"" and _game._flood.set_stat_modifier(source, key, op, value, float(command.duration_sec)):
				_sources[str(source)] = {"instance_key": command.instance_key, "requires_power": command.get("requires_power", false)}
		"repair_hull":
			# The preparation cost was paid already. The normal repair_hull()
			# entry would charge a second fee; use the public hull transaction.
			_game._hazards.modify_hull(int(command.amount), source)
		"power_side_effect":
			if command.effect == "overload":
				var occupant: GridModel.Occupant = _game._grid.get_occupant(int(command.instance_key))
				if occupant != null:
					_game._flood.trip_source(occupant.origin)
			else:
				EventBus.weather_warning.emit("船体震动", source, 2.0)
		"status_guard":
			if command.get("status_cell") is Vector2i:
				_apply_pump_guard(command)
		"warning_lead":
			EventBus.weather_warning.emit("注意海况", source, float(command.seconds))


func _apply_pump_guard(command: Dictionary) -> void:
	var cell: Vector2i = command.status_cell
	var flood: FloodSystem = _game._flood
	var entry := flood.get_pump_impairment(cell)
	if entry.is_empty() or entry.get("kind") != command.status_tag:
		return
	var absorb: bool = command.mode == "absorb"
	var remaining := 0.0 if absorb else minf(float(entry.remaining_sec), float(command.duration_sec))
	if absorb:
		flood.remove_compartment_pump_modifier(int(entry.compartment_id), StringName(entry.source_id))
	flood.apply_pump_impairment(cell, entry.kind, entry.label, entry.action_label,
		0.0 if absorb else float(entry.efficiency_penalty), remaining, float(entry.clear_hold_sec),
		false, [], [], 0.0, 0.0 if absorb else float(entry.get("bail_rate_penalty", 0.0)))


func clear_sources() -> void:
	if _game == null:
		return
	for row: Dictionary in _game._flood.get_stat_modifier_stack().export_state().entries:
		if str(row.source_id).begins_with(SOURCE_PREFIX):
			_game._flood.remove_stat_modifiers_by_source(StringName(row.source_id))
	_sources.clear()


func export_state() -> Dictionary:
	var state := runtime.export_state()
	state["serial"] = _serial
	state["pending_salvage"] = _pending_salvage
	state["pending_oddity"] = _pending_oddity
	state["sources"] = _sources.duplicate(true)
	return state


func import_state(data: Variant) -> void:
	var state: Dictionary = data if data is Dictionary else {}
	runtime.import_state(state)
	_serial = maxi(0, int(state.get("serial", 0)))
	_pending_salvage = str(state.get("pending_salvage", ""))
	_pending_oddity = state.get("pending_oddity", false) == true
	_sources.clear()
	var sources: Variant = state.get("sources", {})
	if sources is Dictionary:
		for source: Variant in sources:
			var entry: Variant = sources[source]
			if source is String and source.begins_with(SOURCE_PREFIX) and entry is Dictionary and entry.get("instance_key") is String and entry.instance_key.is_valid_int() and entry.get("requires_power") is bool:
				_sources[source] = entry.duplicate(true)
	if _game._event_system.get_active_event_id() != StringName(_pending_salvage):
		cancel_salvage()
	if state.is_empty():
		clear_sources()
	_last_power = {}
	_last_hazards = {}
	_last_status = {}
	refresh_ui()


func _prep_location_bucket(occupant: GridModel.Occupant) -> String:
	var deck_idx: int = _game._grid.deck_index(occupant.origin.y)
	var deck_label: String = "底层" if deck_idx <= 0 else "上层"
	var edges: Vector2i = _game._ops.hull_edges()
	var span: float = maxf(1.0, float(edges.y - edges.x + 1))
	var rel: float = (float(occupant.origin.x) + float(occupant.size.x) * 0.5 - float(edges.x)) / span
	var side_label: String = "左" if rel < (1.0 / 3.0) else ("右" if rel > (2.0 / 3.0) else "中")
	return "%s·%s" % [deck_label, side_label]


func _format_prep_name(occupant: GridModel.Occupant, card: BlockDefinition, name_counts: Dictionary, loc_counts: Dictionary, ordinal_map: Dictionary) -> String:
	var base_name: String = card.display_name
	if int(name_counts.get(base_name, 0)) <= 1:
		return base_name
	var bucket: String = _prep_location_bucket(occupant)
	var loc_key: String = "%s|%s" % [base_name, bucket]
	if int(loc_counts.get(loc_key, 0)) <= 1:
		return "%s（%s）" % [base_name, bucket]
	return "%s（第%d座）" % [base_name, int(ordinal_map.get(occupant.id, 1))]


func refresh_ui() -> void:
	if _refreshing or _game == null or _game._hud == null or _game.restoring:
		return
	_refreshing = true
	var entries: Array[Dictionary] = []
	if _game._cycle.phase == GameCycle.Phase.DAY and _game.voyage.run_state == "running" and not _game.is_event_modal_open():
		var prep_items: Array[Dictionary] = []
		var name_counts: Dictionary = {}
		var loc_counts: Dictionary = {}
		var ordinal_map: Dictionary = {}
		for occupant: GridModel.Occupant in _game._grid.get_all_occupants():
			var card: BlockDefinition = _game._grid.block_rules.get(occupant.block_type)
			if card == null or card.daily_prep.is_empty():
				continue
			prep_items.append({"occupant": occupant, "card": card})
			var base_name: String = card.display_name
			var next_idx: int = int(name_counts.get(base_name, 0)) + 1
			name_counts[base_name] = next_idx
			ordinal_map[occupant.id] = next_idx
			var loc_key: String = "%s|%s" % [base_name, _prep_location_bucket(occupant)]
			loc_counts[loc_key] = int(loc_counts.get(loc_key, 0)) + 1
		for item: Dictionary in prep_items:
			var occupant: GridModel.Occupant = item.occupant
			var card: BlockDefinition = item.card
			var description: String = "当夜生效"
			for chip: Dictionary in card.contraption_chips:
				if chip.trigger == "prepared":
					description = "备料后生效"
					break
			var label: String = _format_prep_name(occupant, card, name_counts, loc_counts, ordinal_map)
			entries.append({"id": occupant.id, "name": label, "cost": int(card.daily_prep.scrap_cost), "requires_power": card.daily_prep.get("requires_power", false), "trigger_text": description, "available": can_prepare(occupant.id)})
	if not entries.is_empty() and panel == null:
		panel = HudOddityPrep.new()
		_game._hud.add_child(panel)
		panel.prepare_requested.connect(try_prepare)
	if panel != null:
		panel.refresh(entries, _game._cycle.day_index <= int(runtime.export_state().last_prep_day))
	_refreshing = false


func _on_scrap_changed(_balance: int, _delta: int, _reason: StringName) -> void:
	refresh_ui()


func _on_flood_updated(_level: float, _tripped: bool) -> void:
	if panel != null and panel.visible:
		refresh_ui()


func dispose() -> void:
	if EventBus.scrap_changed.is_connected(_on_scrap_changed):
		EventBus.scrap_changed.disconnect(_on_scrap_changed)
	if EventBus.flood_updated.is_connected(_on_flood_updated):
		EventBus.flood_updated.disconnect(_on_flood_updated)
	clear_sources()
	_game = null
