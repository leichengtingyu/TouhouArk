extends Node

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const CARD := &"gap_portal_1x1"
const PROBE := &"test_ribbon_gate"
const OTHER := &"test_other_gate"
const MATE := &"marisa"
const START := Vector2i(5, 8)
const ENTRANCE := Vector2i(2, 8)
const EXIT := Vector2i(29, 4)
const AI_START := Vector2i(4, 8)
const STEP := 0.05

var _path := OS.get_temp_dir().path_join("ark-m43b-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
var _game: Node
var _grid: GridModel
var _ops: M2DeckOps
var _controller: BuildController
var _crew: CrewSystem
var _player: Player
var _flood: FloodSystem
var _hazards: HazardManager
var _portals: PortalNetwork
var _day: Dictionary
var _passed := 0
var _failed := 0
var _crossings: Array[Vector2i] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = SANDBOX.instantiate()
	_game.launch_seed = 734
	_game.formal_save_path = _path
	_game.set_auto_day_events_enabled(false)
	add_child(_game)
	_grid = _game._grid
	_ops = _game._ops
	_controller = _game._controller
	_crew = _game._crew
	_player = _game._player
	_flood = _game._flood
	_hazards = _game._hazards
	_portals = _game._portals
	_game._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	EventBus.portal_crossed.connect(_record_crossing)
	_build_ship()
	_pair_and_restore()
	_fictional_cards()
	_captain_and_clock()
	_ai_routes()
	_game.free()
	for path: String in [_path, _path + ".f1"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("FAIL ", label)


func _record_crossing(grid: GridModel, _entrance: Vector2i, exit: Vector2i) -> void:
	if grid == _grid:
		_crossings.append(exit)


func _build_ship() -> void:
	for x: int in range(3, 0, -1):
		_ops.apply_expand_deck(0, x)
	for x: int in range(8, 31):
		_ops.apply_expand_deck(0, x)
	_check(_ops.get_built_columns(0).size() == 30, "30-column deck")
	for deck: int in [1, 2]:
		var ladder_x := 24
		var row: int = _ops.get_decks()[deck - 1].window_row
		for x: int in range(ladder_x, 31):
			_ops.apply_build_upper_deck(deck, x)
		_check(_ops.apply_build_ladder(Vector2i(ladder_x, row)), "ladder to deck %d" % deck)
	EventBus.grid_changed.emit()
	_check(_ops.get_deck_at_row(EXIT.y).index == 2 and CrewNavigator.is_reachable(_grid, _ops, ENTRANCE, EXIT), "third deck has a conventional route")
	_check(_place(M2DeckOps.BREAKER_BOX_BLOCK_ID, EXIT), "power source shares exit floor")
	_check(_place(FloodSystem.PUMP_BLOCK_ID, ENTRANCE), "pump shares entrance floor")
	_check(_crew.recruit_companion(MATE), "recruit companion")


func _place(id: StringName, cell: Vector2i) -> bool:
	EventBus.block_selection_requested.emit(id)
	return _controller.place_at(cell)


func _ornament(cell: Vector2i) -> Node:
	var id := _grid.get_occupant_id_in_slot(cell, GridModel.SLOT_WALL_MOUNT)
	var visual: BlockVisual = _game._view._visuals.get(id)
	return visual.ornament if visual != null else null


func _is_open(cell: Vector2i) -> bool:
	var ornament := _ornament(cell)
	return ornament != null and ornament._portal_open


func _pair_and_restore() -> void:
	_game._hud.set_build_tab("energy")
	var button: Button = _game._hud.get_special_furniture_button(CARD)
	_check(button != null and button.visible, "card appears in energy & furniture panel")
	var card := _controller.definition_for(CARD)
	_check(card != null and card.size == Vector2i.ONE and card.wall_mounted and not card.blocking and card.weight == 1.0, "card size, wall slot and weight")
	var meta := _controller.get_block_meta(CARD)
	_check(meta.cost == 22 and meta.spirit_jade_cost == 0 and meta.max_per_ship == 2, "card price and cap")
	_check(_place(CARD, ENTRANCE), "first portal shares pump tile")
	_check(_grid.get_occupants_at(ENTRANCE).size() == 2 and CrewNavigator.can_stand(_grid, _ops, ENTRANCE), "both slots and normal traversal")
	_check(_portals.has_endpoint(ENTRANCE) and _portals.partner_at(ENTRANCE) == PortalNetwork.NO_CELL and _portals.navigation_edges().is_empty(), "single endpoint has no edge or exit")
	var closed := _ornament(ENTRANCE)
	_check(closed != null and not closed._portal_open, "single endpoint ornament is closed")
	_check(_game._portal_overlay.preview_or_hover_partner(EXIT) == ENTRANCE, "preview identifies the matching endpoint")
	_check(_place(CARD, EXIT), "place third-deck endpoint above power source")
	_check(_portals.partner_at(ENTRANCE) == EXIT and _portals.partner_at(EXIT) == ENTRANCE, "bidirectional link")
	_check(_game._portal_overlay.preview_or_hover_partner(ENTRANCE) == EXIT, "built portal hover identifies the two endpoints")
	_check(_is_open(ENTRANCE) and _is_open(EXIT), "paired ornaments open")
	var spare := ENTRANCE + Vector2i.RIGHT
	_check(_controller.get_preview_state(spare).reason == BuildController.REASON_MAX_PER_SHIP and not _controller.place_at(spare), "third card rejected by cap")
	_check(_game.session.save_formal(), "write formal slot with pair")
	var undo := InputEventKey.new()
	undo.keycode = KEY_Z
	undo.ctrl_pressed = true
	undo.pressed = true
	_controller._unhandled_input(undo)
	_check(_portals.navigation_edges().is_empty() and not _portals.has_endpoint(EXIT) and _ornament(ENTRANCE) != null and not _is_open(ENTRANCE), "Ctrl+Z removes edge and closes the surviving ornament")
	_check(_game.session.load_formal(), "read formal slot")
	_check(_grid.get_occupants_at(ENTRANCE).size() == 2 and _grid.get_occupants_at(EXIT).size() == 2, "formal slot restores both wall and floor occupants")
	var edges := _portals.navigation_edges()
	_check(CrewNavigator.find_path(_grid, _ops, ENTRANCE, EXIT, edges) == [ENTRANCE, EXIT] and _is_open(EXIT), "formal restore rebuilds the shortcut immediately")
	_day = _game.export_state()
	_grid.set_cell_type(EXIT, GridModel.CellType.VOID)
	# 仅移除顶层楼板时该格会成为下层船舱的屋顶，仍属可站立的顶甲板；同时移除下层脚格才能真正破坏 geometry。
	_grid.set_cell_type(Vector2i(EXIT.x, _ops.get_decks()[1].floor_row), GridModel.CellType.VOID)
	EventBus.grid_changed.emit()
	_check(_portals.navigation_edges().is_empty() and not _is_open(ENTRANCE), "deck geometry invalidates an unsupported exit")
	_check(_game.import_state(_day) and _portals.partner_at(ENTRANCE) == EXIT, "restoring the deck re-enables the shortcut")


func _inject(id: StringName, portal: Dictionary, cap := 3) -> BlockDefinition:
	var fixture := {"id": String(id), "wall_mounted": true, "cost": 1, "max_count": cap, "portal_link": portal}
	var card := BlockCatalog._parse(fixture)
	if card != null:
		_controller._catalog[id] = card
		_controller.register_block_meta(fixture)
	return card


func _fictional_cards() -> void:
	var a := Vector2i(8, START.y)
	var b := Vector2i(11, START.y)
	var c := Vector2i(13, START.y)
	var probe := _inject(PROBE, {"enabled": true, "group": "fiction", "cooldown_sec": 0.45, "path_cost_cells": 5.5})
	var other := _inject(OTHER, {"enabled": true, "group": "elsewhere"})
	_check(probe != null and other != null and other.portal_link.cooldown_sec == 1.2 and other.portal_link.path_cost_cells == 1.0, "fictional cards and defaults")
	_check(_inject(&"bad_group", {"enabled": true}) == null and _inject(&"bad_type", {"enabled": 1}) == null and _inject(&"bad_cost", {"path_cost_cells": -1}) == null, "reject malformed portal data")
	_check(_place(PROBE, a) and _place(OTHER, c) and _portals.partner_at(a) == PortalNetwork.NO_CELL, "different groups stay separate")
	_begin_night(a)
	_press_g()
	_player.hold_interact(STEP)
	_check(_player.get_grid_cell() == a and _crossings.is_empty(), "unpaired portal cannot be used by captain")
	_check(_game.import_state(_day), "restore day for fictional pair")
	_check(_place(PROBE, a) and _place(PROBE, b), "build fictional pair without engine changes")
	var edges := _portals.navigation_edges()
	_check(edges.get(a, {}).get("cost") == 5.5 and edges.get(b, {}).get("cost") == 5.5 and _portals.partner_at(a) == b, "custom edge cost in both directions")
	_check(CrewNavigator.find_path(_grid, _ops, a, b, edges).size() == 4, "expensive shortcut loses to three walking steps")
	var divider := a + Vector2i.RIGHT
	_check(_ops.apply_build_partition(divider) and _grid.place_occupant(divider, Vector2i.ONE, true, 0.0) > 0,
		"fixture separates same-floor endpoints")
	EventBus.grid_changed.emit()
	_check(_flood.get_compartment_at(a) != _flood.get_compartment_at(b) and not CrewNavigator.is_reachable(_grid, _ops, a, b)
		and CrewNavigator.find_path(_grid, _ops, a, b, _portals.navigation_edges()) == [a, b], "same-floor shortcut reconnects separated compartments")
	_check(_place(PROBE, c) and _portals.partner_at(a) == PortalNetwork.NO_CELL and _portals.partner_at(ENTRANCE) == EXIT, "ambiguous group fails closed independently")
	_check(_controller.remove_at(c) and _portals.partner_at(a) == b, "removal restores exact pair")
	_begin_night(a)
	_player.hold_interact(STEP)
	_check(_player.get_grid_cell() == a and _crossings.is_empty(), "E hold never crosses fictional portal pair")
	_press_g()
	_check(_player.get_grid_cell() == b and is_equal_approx(_player.portal_cooldown, 0.45), "G key crosses fictional pair using custom cooldown")


func _press_g(echo: bool = false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_G
	ev.physical_keycode = KEY_G
	ev.pressed = true
	ev.echo = echo
	_player._input(ev)


func _begin_night(captain: Vector2i) -> void:
	_game._cycle.force_next_phase()
	_player._set_cell(captain)
	_player.position = _player._cell_to_position(captain)
	_crossings.clear()


func _captain_and_clock() -> void:
	_check(_game.import_state(_day), "restore official portals for captain probe")
	_begin_night(ENTRANCE)
	_game._view._update_interact_prompt()
	_check(_game._view._interact_prompt_label.visible and _game._view._interact_prompt_label.text == "[G] 穿过隙间", "paired portal shows the G prompt")
	_player.hold_interact(STEP)
	_check(_player.get_grid_cell() == ENTRANCE and _crossings.is_empty(), "bare E on portal never crosses")
	_check(_hazards.spawn_at(&"leak", ENTRANCE), "same-cell emergency leak")
	_game._view._update_interact_prompt()
	_check(_game._view._interact_prompt_label.visible and _game._view._interact_prompt_label.text.contains("[E]") and _game._view._interact_prompt_label.text.contains("[G] 穿过隙间"), "same-cell hazard keeps E main prompt plus G crossing hint")
	var repairs := _hazards.get_repairs()
	_player.hold_interact(5.0)
	_check(_hazards.get_repairs() == repairs + 1 and _player.get_grid_cell() == ENTRANCE, "E repairs before portal")
	_player.hold_interact(STEP)
	_check(_crossings.is_empty(), "holding E through completed repair cannot trigger portal")
	_press_g(true)
	_check(_player.get_grid_cell() == ENTRANCE and _crossings.is_empty(), "echo auto-repeat G cannot cross portal")
	_flood.set_level_at(ENTRANCE, 12.0)
	_player.advance(0.0)
	var water := _flood.get_level_at(ENTRANCE)
	_player.hold_interact(STEP)
	_check(_flood.get_level_at(ENTRANCE) < water and _player.get_grid_cell() == ENTRANCE, "E bails before portal")
	_flood.set_level_at(ENTRANCE, 0.0)
	_player.advance(0.0)
	_press_g()
	_check(_player.get_grid_cell() == EXIT and _player.get_interaction_cell() == EXIT and _crossings == [EXIT], "G key lands captain in the destination grid cell")
	_check(_ops.get_deck_at_row(_player.get_grid_cell().y).index == 2 and _flood.get_compartment_at(_player.get_grid_cell()) != _flood.get_compartment_at(ENTRANCE), "captain changes deck and compartment synchronously")
	_check(is_equal_approx(_player.portal_cooldown, 1.2) and _game._portal_overlay._flashes.size() == 2, "one cooldown and two crossing flashes")
	_check(_game.debug_panel.save_snapshot(_path + ".f1"), "write F1 snapshot at night after transfer")
	_game.set_night_paused(true)
	_press_g()
	_check(_player.get_grid_cell() == EXIT, "night pause blocks G portal crossing")
	_game._process(0.5)
	_player._process(0.5)
	_check(is_equal_approx(_player.portal_cooldown, 1.2) and is_equal_approx(_game._portal_overlay._flashes.get(EXIT, -1.0), 0.32), "tactical pause freezes cooldown and flash")
	_game.set_night_paused(false)
	_game.night_speed_mult = 2.0
	_game._process(0.10)
	_player._process(0.10)
	_check(is_equal_approx(_player.portal_cooldown, 1.0) and is_equal_approx(_game._portal_overlay._flashes.get(EXIT, -1.0), 0.12), "2x advances both by twice the wall-clock step")
	_press_g()
	_player.hold_interact(STEP)
	_check(_player.get_grid_cell() == EXIT, "cooldown blocks the reverse crossing")
	_check(_flood.trip_source(EXIT), "same-cell breaker tripped")
	_player.advance(0.0)
	_player.hold_interact(5.0)
	_check(not _flood.is_power_tripped() and _player.get_grid_cell() == EXIT, "E resets the breaker without portal crossing")
	_player._process(0.55)
	_player.hold_interact(STEP)
	_check(_player.get_grid_cell() == EXIT, "E after cooldown still never crosses portal")
	_press_g()
	_check(_player.get_grid_cell() == ENTRANCE and _crossings == [EXIT, ENTRANCE], "captain crosses in reverse via G after cooldown")
	_check(_game.import_state(_day) and _controller.remove_at(EXIT) and _portals.navigation_edges().is_empty(), "remove one wall mount before F1 restore")
	_check(_game.debug_panel.load_snapshot(_path + ".f1") and _player.get_grid_cell() == EXIT and is_equal_approx(_player.portal_cooldown, 1.2), "F1 restores captain position and cooldown")
	_check(_portals.partner_at(ENTRANCE) == EXIT and _portals.navigation_edges().size() == 2, "F1 restores both shortcut directions")


func _setup_ai(with_portal: bool) -> CrewSystem.CompanionState:
	_game.import_state(_day)
	if not with_portal:
		_controller.remove_at(EXIT)
	_begin_night(START)
	_crew.set_stance(CrewSystem.CrewStance.REPAIR)
	_crew.place_companion_at(MATE, AI_START)
	return _crew.get_companion(MATE)


func _time_to_repair(limit: int) -> float:
	var repairs := _hazards.get_repairs()
	for i: int in limit:
		_crew.advance(STEP)
		if _hazards.get_repairs() > repairs:
			return (i + 1) * STEP
	return INF


func _ai_routes() -> void:
	var companion := _setup_ai(false)
	_check(_hazards.spawn_at(&"leak", EXIT + Vector2i.RIGHT), "walk-only remote leak")
	var walking_time := _time_to_repair(320)
	_check(is_finite(walking_time) and _crossings.is_empty(), "walk-only companion completes repair by ladders")
	companion = _setup_ai(true)
	_check(_hazards.spawn_at(&"leak", EXIT + Vector2i.RIGHT), "paired remote leak")
	var portal_time := _time_to_repair(320)
	print("Cross-deck repair seconds, walking %.2f / portal %.2f" % [walking_time, portal_time])
	_check(is_finite(portal_time) and portal_time < walking_time * 0.55 and _crossings == [EXIT], "companion chooses the shortcut and finishes substantially sooner")
	_check(_flood.get_compartment_at(companion.cell) == _flood.get_compartment_at(EXIT), "AI uses the exit compartment")
	companion = _setup_ai(true)
	_check(_hazards.spawn_at(&"leak", EXIT + Vector2i.RIGHT), "short-lived remote assignment for cooldown probe")
	for _i: int in 40:
		_crew.advance(STEP)
		if not _crossings.is_empty():
			break
	_check(is_equal_approx(companion.portal_cooldown, 1.2), "AI receives its own cooldown on arrival")
	_hazards.clear_all_hazards()
	_game.set_night_paused(true)
	_game._process(0.10)
	_check(is_equal_approx(companion.portal_cooldown, 1.2), "tactical pause freezes AI cooldown")
	_game.set_night_paused(false)
	_game.night_speed_mult = 2.0
	_game._process(0.10)
	_check(is_equal_approx(companion.portal_cooldown, 1.0), "2x advances AI cooldown by twice the wall-clock step")
	for _i: int in 6:
		_crew.advance(STEP)
	_check(_crossings == [EXIT] and companion.portal_cooldown > 0, "no AI bounce even when standby target switches back")
	companion = _setup_ai(true)
	_check(_flood.trip_source(EXIT), "far breaker tripped for AI")
	for _i: int in 80:
		_crew.advance(STEP)
		if not _flood.is_power_tripped():
			break
	_check(not _flood.is_power_tripped() and _crossings == [EXIT], "AI crosses and resets the far breaker")
	companion = _setup_ai(true)
	_crew.set_stance(CrewSystem.CrewStance.BAIL)
	_flood.set_level_at(EXIT, 25.0)
	for _i: int in 45:
		_crew.advance(STEP)
		if _flood.get_level_at(EXIT) < 25.0:
			break
	_check(_crossings == [EXIT] and _flood.get_level_at(EXIT) < 25.0, "AI crosses and bails the far compartment")
	companion = _setup_ai(true)
	_player._set_cell(EXIT)
	_player.position = _player._cell_to_position(EXIT)
	for _i: int in 40:
		_crew.advance(STEP)
		if not _crossings.is_empty():
			break
	_check(_crossings == [EXIT], "idle companion regroups via the shortcut")
	companion = _setup_ai(true)
	_check(_hazards.spawn_at(&"leak", EXIT + Vector2i.RIGHT), "remote leak for mid-route removal")
	_crew.advance(STEP)
	_check(companion.path.has(ENTRANCE) and companion.path.has(EXIT), "companion committed to portal route")
	var id := _grid.get_occupant_id_in_slot(EXIT, GridModel.SLOT_WALL_MOUNT)
	_grid.remove_occupant(id)
	EventBus.furniture_crushed.emit(id, EXIT)
	_check(_portals.navigation_edges().is_empty() and _ornament(ENTRANCE) != null and not _is_open(ENTRANCE), "destroyed exit clears edges immediately")
	_crew.advance(STEP)
	_check(_crossings.is_empty() and companion.world_pos.distance_to(_grid.cell_to_world_center(AI_START)) < _grid.cell_size, "in-flight companion stays on the ship")
	_check(is_finite(_time_to_repair(320)) and _crossings.is_empty(), "in-flight companion falls back to walking and completes repair")
	companion = _setup_ai(true)
	_check(_crew.place_companion_at(MATE, ENTRANCE), "companion can stand on the portal stacked with the pump")
	var entrance_id := _grid.get_occupant_id_in_slot(ENTRANCE, GridModel.SLOT_WALL_MOUNT)
	_grid.remove_occupant(entrance_id)
	EventBus.furniture_crushed.emit(entrance_id, ENTRANCE)
	_crew.advance(STEP)
	_check(not _grid.is_blocked(ENTRANCE) and companion.cell == ENTRANCE and _portals.navigation_edges().is_empty()
		and _crossings.is_empty(), "destroying the occupied entrance clears the portal and respects pump passability")
