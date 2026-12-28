class_name SeaMonsterAdapter
extends RefCounted
## Disabled by default. No route draw, simulation mutation or view allocation
## occurs until a configured encounter is explicitly enabled.

const SAVE_KEY := "sea_monster"
const SOURCE_PREFIX := SeaMonsterSystem.SOURCE_PREFIX
const BOTTOM_ZONE := "bottom_deck"

var system := SeaMonsterSystem.new()
var view: SeaMonsterView
var _game: Node
var _applied: Dictionary = {}
var _warning := ""
var _battle: Dictionary = {}
var last_loot: Dictionary = {}
var _anchor_cell := Vector2i(-1, -1)
var _anchor_kind: StringName = &""
var _anchor_repaired := false


func setup(game: Node) -> void:
	_game = game


func set_enabled(value: bool) -> void:
	if value == system.enabled:
		return
	system.enabled = value
	if value:
		if not EventBus.hazard_resolved.is_connected(_on_hazard_resolved):
			EventBus.hazard_resolved.connect(_on_hazard_resolved)
	else:
		_apply_commands(system.take_cleanup_commands())
		_clear_owned_sources()
		_reset_visual()
		_battle.clear()
		_disconnect_anchor()


func _disconnect_anchor() -> void:
	if EventBus.hazard_resolved.is_connected(_on_hazard_resolved):
		EventBus.hazard_resolved.disconnect(_on_hazard_resolved)


func _route_tags() -> Array:
	return _game._route.get_sea_monster_tags() if _game._route != null else []


func _eligibility() -> Dictionary:
	return {"day": _game._cycle.day_index, "voyage_mode": _game._weather.get_voyage_mode(), "encounter_tags": []}


## Pure white-day preview of the already drawn route. Never touches its RNG.
func can_preview_risky() -> bool:
	if not system.enabled or system.registry.get_all_ids().is_empty() or _game._route == null or not _game._route.is_offer_open():
		return false
	var context := _eligibility()
	context.encounter_tags = _route_tags()
	return not system.registry.get_eligible_cards(context).is_empty()


func _side(cell: Vector2i) -> String:
	var edges: Vector2i = _game._ops.hull_edges()
	var center := (edges.x + edges.y) * 0.5
	return "left" if cell.x < center else ("right" if cell.x > center else "any")


func _candidate_sides(zone: String) -> Array[String]:
	var result: Array[String] = []
	if _game._hazards.get_active_hazards().size() >= _game._hazards.get_max_active():
		return result
	for cell: Vector2i in _game._hazards.get_zone_candidate_cells(zone, "window"):
		var side := _side(cell)
		if side != "any" and not result.has(side):
			result.append(side)
	return result


func _layout() -> Array[Dictionary]:
	_game._flood.refresh_power_distribution_if_dirty()
	if _game.oddity_adapter != null:
		return _game.oddity_adapter.get_counter_snapshot()
	var ledger := ContraptionChipRuntime.new()
	return ledger.counter_snapshot(_game._grid, _game._cycle.day_index,
		OddityContraptionAdapter.powered_layout(_game._grid, _game._flood),
		OddityContraptionAdapter.side_layout(_game._grid, _game._ops))


func has_active_prep_counter(prep_tag: String) -> bool:
	if not system.enabled or prep_tag.is_empty():
		return false
	var encounter: Dictionary = system.export_state().get("encounter", {})
	if encounter.is_empty():
		return false
	var card: Dictionary = system.registry.get_card(str(encounter.get("card_id", "")))
	for rule: Dictionary in card.get("counter_rules", []):
		if str(rule.get("prep_tag", "")) == prep_tag:
			return true
	return false


func on_night_start() -> void:
	if not system.enabled or system.registry.get_all_ids().is_empty():
		return
	var context := _eligibility()
	var risky: bool = _game._route != null and _game._route.is_risky_selected()
	var peak: bool = context.voyage_mode == "endless" and _game._weather.is_peak_night(context.day)
	if risky:
		context.encounter_tags.append_array(_route_tags())
	if peak:
		context.encounter_tags.append("endless_peak")
	if system.registry.get_eligible_cards(context).is_empty():
		return
	context.merge({"run_seed": _game.run_seed, "risky_selected": risky, "peak_night": peak,
		"night_seconds": _game._cycle.time_left, "compound_active": _game._weather.is_compound_active(),
		"candidate_sides": _candidate_sides(BOTTOM_ZONE)})
	if int(system.export_state().last_day) >= int(context.day):
		return
	_warning = ""
	_anchor_cell = Vector2i(-1, -1)
	_anchor_kind = &""
	_anchor_repaired = false
	if not EventBus.hazard_resolved.is_connected(_on_hazard_resolved):
		EventBus.hazard_resolved.connect(_on_hazard_resolved)
	var opening := system.on_night_start(context, _layout())
	var encounter: Dictionary = system.export_state().encounter
	if not encounter.is_empty() and not encounter.silhouette_only:
		_battle = {"day": context.day, "card_id": encounter.card_id, "counter": false}
	_apply_commands(opening)
	_sync_view()


func tick_night(delta: float, paused: bool = false) -> void:
	if not system.enabled:
		_clear_lure()
		_battle.clear()
		if not _applied.is_empty() or (view != null and view.visible):
			_apply_commands(system.take_cleanup_commands())
			_clear_owned_sources()
			_reset_visual()
			_disconnect_anchor()
		return
	if system.get_phase() == SeaMonsterSystem.Phase.IDLE:
		return
	var frozen: bool = paused or _game.night_paused or _game.is_event_modal_open()
	if not frozen and _game.oddity_adapter != null:
		system.refresh_prepared_chips(_game.oddity_adapter.get_counter_snapshot())
	var compound: bool = _game._weather.is_compound_active()
	if not frozen:
		if compound:
			_clear_lure()
			_battle.clear()
		elif _battle.has("lure_left"):
			_battle.lure_left -= delta
			if _battle.lure_left <= 0.0:
				_clear_lure()
	_apply_commands(system.tick(delta, frozen, compound, _anchor_repaired))
	_sync_view()


func _pick_anchor(side: String) -> void:
	if _anchor_kind != &"":
		return
	var candidates: Array[Interactable] = []
	for hazard: Interactable in _game._hazards.get_active_hazards():
		if not is_instance_valid(hazard) or hazard.is_resolved():
			continue
		var cell := hazard.get_cell()
		var deck: M2DeckOps.DeckInfo = _game._ops.get_deck_at_row(cell.y)
		if deck != null and deck.index == 0 and (side == "any" or _side(cell) == side):
			candidates.append(hazard)
	candidates.sort_custom(func(a: Interactable, b: Interactable) -> bool:
		var x := a.get_cell()
		var y := b.get_cell()
		return x.y < y.y or (x.y == y.y and x.x < y.x))
	if not candidates.is_empty():
		_anchor_cell = candidates[0].get_cell()
		_anchor_kind = candidates[0].get_kind()


func _on_hazard_resolved(kind: StringName, cell: Vector2i, outcome: StringName) -> void:
	if kind == _anchor_kind and cell == _anchor_cell and outcome == HazardManager.OUTCOME_REPAIRED:
		_anchor_repaired = true


func _apply_commands(commands: Array[Dictionary]) -> void:
	for command: Dictionary in commands:
		match command.type:
			"counter":
				_battle.counter = true
				_warning = command.message
			"apply_target_bias", "apply_flood_modifier":
				_apply_timed(command)
			"emit_warning":
				_warning = str(command.message)
			"consume_preparation":
				if _game.oddity_adapter != null:
					_game.oddity_adapter.consume_preparation(command)
			"clear_source":
				_clear_source(str(command.source_id))
		if command.has("impact"):
			_impact(command.impact, command.side)


func _clear_lure() -> void:
	if _battle.has("member") and is_instance_valid(_game._crew):
		_game._crew.set_lure()
	for key in ["member", "speed", "lure_left"]:
		_battle.erase(key)


func _impact(impact: Dictionary, side: String) -> void:
	var target := Vector2i(-1, -1)
	if impact.has("message"):
		_warning = impact.message
	match impact.type:
		"lure":
			for member: CrewSystem.CompanionState in _game._crew.get_companions():
				if member.task_kind not in [CrewSystem.ACTION_IDLE, CrewSystem.ACTION_BAIL] or member.command_task_kind != &"":
					continue
				_battle.member = String(member.card_id)
				_battle.speed = impact.speed_mult
				_battle.lure_left = impact.duration_sec
				_game._crew.set_lure(member.card_id, impact.speed_mult)
				target = member.cell
				break
		"slam":
			target = _directed_crisis(side, impact.kinds)
		"tangle":
			_pick_anchor(side)
			if _anchor_kind == &"":
				_directed_crisis(side, impact.kinds)
				_pick_anchor(side)
			if _anchor_kind == &"":
				_pick_anchor("any")
			target = _anchor_cell
		"power_disrupt":
			_clear_lure()
			for cell: Vector2i in _game._flood.get_surge_candidates():
				if target.x < 0 or _side(cell) == side:
					target = cell
				if _side(cell) == side:
					break
			if target.x >= 0:
				_game._flood.trip_source(target)
	var state: Dictionary = system.export_state().encounter
	_battle.impact_time = state.get("elapsed", 0.0)
	_battle.target = [target.x, target.y]
	_battle.effect = impact.type


# Preview and commit share a private RNG state. Only one legal bottom cell is committed.
func _directed_crisis(side: String, kinds: Array) -> Vector2i:
	var manager: HazardManager = _game._hazards
	var cap := manager.get_max_active()
	if manager.get_active_count() >= cap:
		return Vector2i(-1, -1)
	var rng := EventSystem.create_domain_rng(_game.run_seed, _game._cycle.day_index, "sea_impact_" + side)
	for kind: String in kinds:
		var cells := manager.get_zone_candidate_cells(BOTTOM_ZONE, "leak" if kind == "leak" else "window")
		if not cells.any(func(cell: Vector2i) -> bool: return _side(cell) == side):
			continue
		for attempt in 64:
			var preview := manager.preview_directed_burst(1, kind, rng.state, true, cap)
			if not preview.is_empty() and cells.has(preview[0]) and _side(preview[0]) == side:
				if manager.spawn_directed_burst(1, kind, rng, true, cap) == 1:
					return preview[0]
				break
			rng.randi()
	return Vector2i(-1, -1)


func claim_dawn() -> void:
	if _battle.is_empty() or _game._cycle.phase != GameCycle.Phase.SUMMARY:
		return
	var record := _battle.duplicate()
	_clear_lure()
	_battle.clear()
	if _game.voyage.run_state != "running" or _game._cycle.was_night_skipped or int(record.day) != _game._cycle.day_index:
		return
	var loot: Dictionary = system.registry.get_card(record.card_id).get("loot", {})
	if loot.is_empty() or int(last_loot.get("day", -1)) == int(record.day):
		return
	var scrap := int(loot.scrap) + (int(loot.counter_scrap) if record.counter else 0)
	var jade := int(loot.counter_jade) if record.counter else 0
	last_loot = {"day": record.day, "scrap": scrap, "jade": jade}
	_game._economy.add_scrap(scrap, &"sea_monster_reward")
	_game._economy.add_spirit_jade(jade, &"sea_monster_reward")
	_game.voyage.jade_earned += jade
	_game._hud.show_artwork_toast(loot_text(), 5.0)


func loot_text() -> String:
	if not last_loot.has_all(["day", "scrap", "jade"]):
		return ""
	var jade := int(last_loot.jade)
	var message := "击退海怪收获：废料 +%d" % int(last_loot.scrap)
	if jade > 0:
		message += " · 奉纳玉 +%d" % jade
	return message


func _apply_timed(command: Dictionary, restoring: bool = false) -> void:
	var source := str(command.source_id)
	if not source.begins_with(SOURCE_PREFIX):
		return
	if command.type == "apply_target_bias":
		var candidates := _candidate_sides(command.zone)
		if candidates.is_empty() or (command.side != "any" and not candidates.has(command.side)):
			return
		_game._hazards.set_target_bias(StringName(source), command.zone, float(command.weight_multiplier))
	else:
		if not _game._flood.set_stat_modifier(StringName(source), StringName(command.stat_key), int(command.op), float(command.value), float(command.duration_sec)):
			return
		if command.get("ends_on_repair", false) and not restoring:
			_pick_anchor(command.side)
	_applied[source] = true


func _clear_source(source: String) -> void:
	if not source.begins_with(SOURCE_PREFIX):
		return
	_game._hazards.remove_target_biases_by_source(StringName(source))
	_game._flood.remove_stat_modifiers_by_source(StringName(source))
	_applied.erase(source)


func _owned_sources() -> Array[String]:
	var result: Array[String] = []
	for row: Dictionary in _game._hazards.get_target_biases() + _game._flood.get_stat_modifier_stack().export_state().entries:
		var source := str(row.source_id)
		if source.begins_with(SOURCE_PREFIX) and not result.has(source):
			result.append(source)
	return result


func _clear_owned_sources() -> void:
	for source: String in _owned_sources():
		_clear_source(source)
	_applied.clear()


func _sync_view() -> void:
	var state: Dictionary = system.export_state().encounter
	if state.is_empty():
		_reset_visual()
		return
	if view == null:
		view = SeaMonsterView.new()
		view.setup(_game)
	if not _warning.is_empty():
		view.set_warning(_warning)
	state["battle"] = _battle
	state["repaired"] = _anchor_repaired
	view.present(state, system.registry.get_card(state.card_id), _anchor_cell if _anchor_kind != &"" else null, _game.is_event_modal_open())


func refresh_modal() -> void:
	if view != null:
		view.set_modal_open(_game.is_event_modal_open())


func _reset_visual() -> void:
	_clear_lure()
	_warning = ""
	_anchor_kind = &""
	_anchor_cell = Vector2i(-1, -1)
	_anchor_repaired = false
	if view != null:
		view.hide_all()


func on_night_end() -> void:
	_clear_lure()
	_battle.clear()
	if not system.enabled and view == null and _applied.is_empty():
		return
	_apply_commands(system.on_night_end())
	_clear_owned_sources()
	_reset_visual()


func should_export() -> bool:
	return system.enabled and not system.registry.get_all_ids().is_empty()


func export_state() -> Dictionary:
	return {"battle": _battle.duplicate(true), "last_loot": last_loot.duplicate(),
		"system": system.export_state(), "applied": _applied.keys(), "warning": _warning,
		"anchor": [_anchor_cell.x, _anchor_cell.y], "anchor_kind": str(_anchor_kind), "anchor_repaired": _anchor_repaired}


func import_state(raw: Variant) -> void:
	_clear_lure()
	_battle = {}
	last_loot = {}
	if not raw is Dictionary or raw.is_empty():
		if system.enabled or view != null or not _applied.is_empty() or not _owned_sources().is_empty():
			_apply_commands(system.import_state({}))
			_clear_owned_sources()
			_reset_visual()
		return
	var state: Dictionary = raw.get("system", {}) if raw.get("system") is Dictionary else {}
	_apply_commands(system.import_state(state))
	if raw.get("last_loot") is Dictionary and ["day", "scrap", "jade"].all(
			func(key): return SeaMonsterCardRegistry.nonnegative(raw.last_loot.get(key))):
		last_loot = raw.last_loot.duplicate()
	if system.enabled and raw.get("battle") is Dictionary and raw.battle.has_all(["day", "card_id", "counter"]) \
			and raw.battle.day == state.get("last_day") and raw.battle.counter is bool \
			and raw.battle.card_id is String and not system.registry.get_card(raw.battle.card_id).is_empty():
		_battle = raw.battle.duplicate(true)
		if not _battle.get("target") is Array or _battle.target.size() != 2 or not _battle.target.all(SeaMonsterCardRegistry.is_number):
			_battle.erase("target")
		if system.get_phase() == SeaMonsterSystem.Phase.TELEGRAPH and _battle.get("member") is String \
				and SeaMonsterCardRegistry.nonnegative(_battle.get("speed")) and SeaMonsterCardRegistry.nonnegative(_battle.get("lure_left")):
			_game._crew.set_lure(StringName(_battle.member), _battle.speed)
		else:
			_clear_lure()
	_applied.clear()
	var recorded: Variant = raw.get("applied", [])
	var active := system.get_active_instructions()
	var owned := _owned_sources()
	for command: Dictionary in active:
		var source: String = command.source_id
		if recorded is Array and recorded.has(source):
			if owned.has(source):
				_applied[source] = true
			else:
				_apply_timed(command, true)
	for source: String in owned:
		if not _applied.has(source):
			_clear_source(source)
	_warning = str(raw.get("warning", ""))
	var anchor: Variant = raw.get("anchor", [])
	if anchor is Array and anchor.size() == 2 and SeaMonsterCardRegistry.is_number(anchor[0]) and SeaMonsterCardRegistry.is_number(anchor[1]):
		_anchor_cell = Vector2i(int(anchor[0]), int(anchor[1]))
		_anchor_kind = StringName(str(raw.get("anchor_kind", "")))
	_anchor_repaired = raw.get("anchor_repaired", false) == true
	_sync_view()


func dispose() -> void:
	on_night_end()
	_disconnect_anchor()
	if view != null and is_instance_valid(view):
		view.dispose()
	view = null
	_game = null
