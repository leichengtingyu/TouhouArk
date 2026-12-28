extends Node

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const L_MASK := [[0, 0], [0, 1], [1, 1]]
const REVERSE_MASK := [[1, 0], [0, 1], [1, 1]]
const IDS := ["iku_oarfish_generator", "mokou_fuji_boiler", "suwako_frog_bellows", "yuyuko_agitator_tub", "yukari_gap_beauty_machine", "taisui_catfish_generator_L", "hina_misfortune_spindryer", "eirin_hourai_ricecooker", "miko_ten_ear_pipenetwork_L", "byakuren_cyber_arcade_revL"]
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	get_tree().create_timer(30.0).timeout.connect(func() -> void:
		printerr("WATCHDOG: 31F timeout")
		get_tree().quit(1))
	_run.call_deferred()


func _stat(id: String, stat: String, value: float, trigger: String = "night_start", prep: bool = false) -> Dictionary:
	return {"id": id, "type": "stat_modifier", "trigger": trigger, "stat_key": stat, "op": 1, "value": value, "duration_sec": 10.0, "requires_prep": prep}


func _cards() -> Array[Dictionary]:
	var chips: Array = [
		[_stat("capacity", "power_capacity", 0.25)],
		[_stat("heat", "cold_resistance", 0.2), _stat("dry", "humidity", -0.15)],
		[_stat("assist", "pump_efficiency", 0.2)],
		[{"id": "repair", "type": "repair_hull", "amount": 10, "trigger": "prepared", "requires_prep": true}],
		[_stat("beauty", "repair_speed", 0.3, "prepared", true)],
		[_stat("capacity", "power_capacity", 0.5), {"id": "shake", "type": "power_side_effect", "trigger": "power", "effect": "microshake", "strength": 0.1, "chance": 0.5}],
		[{"id": "guard", "type": "status_guard", "trigger": "status", "status_tag": "slow", "mode": "shorten", "duration_sec": 4.0, "requires_prep": true}],
		[_stat("meal", "repair_speed", 0.25, "prepared", true)],
		[{"id": "early", "type": "warning_lead", "trigger": "warning", "seconds": 5.0}, _stat("leak", "leak_inflow_rate", -0.16)],
		[_stat("draw", "power_draw", 0.5, "repair"), _stat("speed", "repair_speed", 0.4, "repair")],
	]
	for chip: Dictionary in chips[9]:
		chip.requires_power = true
	var result: Array[Dictionary] = []
	for i: int in IDS.size():
		var raw := {"id": IDS[i], "display_name": IDS[i], "size": [1, 1], "passable": true,
			"cost": 10, "weight": 3.0, "contraption_chips": chips[i], "daily_prep": {"tag": "charge", "scrap_cost": 20}, "counter_tags": ["tag_%d" % i]}
		if i in [5, 8, 9]:
			raw.size = [2, 2]
			raw.cell_offsets = REVERSE_MASK if i == 9 else L_MASK
		result.append(raw)
	return result


func _run() -> void:
	var cards := _cards()
	for raw: Dictionary in cards:
		var card := BlockCatalog._parse(raw)
		check(card != null and card.contraption_chips.size() == raw.contraption_chips.size(), "valid card " + str(raw.id))
		if card != null:
			check(card.get_occupied_offsets().size() == (3 if raw.has("cell_offsets") else 1), "shape " + str(raw.id))
	var malformed := cards[5].duplicate(true)
	for mask: Variant in [[], [[2, 0]], [[-1, 0]], [[0.5, 1]], "bad"]:
		malformed.cell_offsets = mask
		check(BlockCatalog._parse(malformed) == null, "bad mask " + str(mask))
	malformed.cell_offsets = [[0, 0], [0, 0], [1, 1]]
	check(BlockCatalog._parse(malformed).get_occupied_offsets().size() == 2, "mask deduplicates")
	malformed.contraption_chips = [{"id": "bad", "type": "unknown", "trigger": "night_start"}]
	check(BlockCatalog._parse(malformed) == null, "unknown chip rejected")
	malformed = cards[0].duplicate(true)
	malformed.daily_prep.scrap_cost = -1
	check(BlockCatalog._parse(malformed) == null, "invalid prep rejected")
	_check_grid(cards)
	_check_ship(cards[5])
	_check_ship(cards[8])
	_check_ship(cards[9])
	_check_runtime(cards)
	_check_salvage()
	_check_source()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


func _blank_grid() -> GridModel:
	var grid := GridModel.new(15, 10, 64)
	for y: int in grid.height:
		for x: int in grid.width:
			grid.set_cell_type(Vector2i(x, y), GridModel.CellType.FLOOR)
	return grid


func _check_grid(cards: Array[Dictionary]) -> void:
	var grid := _blank_grid()
	var card := BlockCatalog._parse(cards[9])
	grid.block_rules[card.id] = card
	var origin := Vector2i(2, 2)
	var id := grid.place_occupant(origin, card.size, false, 1.0, card.id)
	var occ := grid.get_occupant(id)
	check(id > 0 and occ.get_occupied_cells().size() == 3 and not grid.is_occupied(origin), "reverse missing top-left indexed empty")
	var plug := grid.place_occupant(origin, Vector2i.ONE, false, 1.0, &"pump_1x1")
	check(plug > 0 and grid.get_occupant_id_at(origin) == plug, "independent gap occupant")
	check(grid.place_occupant(origin + Vector2i.RIGHT, Vector2i.ONE, false, 1.0) == 0, "occupied cell conflict")
	check(grid.check_placement(Vector2i(14, 9), card.size, card.slot_layer, 1, 0, false, card.cell_offsets) == GridModel.REASON_OUT_OF_BOUNDS, "mask boundary")
	check(grid.relayout_occupant(occ, origin + Vector2i(3, 0), 1) and grid.get_occupant_id_at(origin) == plug, "move frees only own cells")
	var saved := JSON.parse_string(JSON.stringify(grid.serialize())) as Dictionary
	var restored := _blank_grid()
	check(restored.deserialize(saved), "JSON grid restore")
	check(restored.get_occupant(id).get_occupied_cells() == occ.get_occupied_cells() and restored.get_occupant_id_at(origin) == plug, "mask and gap roundtrip")
	var legacy := restored.place_occupant(Vector2i(8, 2), Vector2i(2, 2), false, 1.0)
	check(legacy > 0 and restored.get_occupant(legacy).get_occupied_cells().size() == 4, "legacy full rectangle")
	var mask: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO, Vector2i.ONE]
	var dedup := restored.place_occupant(Vector2i(12, 2), Vector2i(2, 2), false, 1.0, &"", GridModel.SLOT_FLOOR_SOLID, [], 1, false, mask)
	check(dedup > 0 and restored.get_occupant(dedup).get_occupied_cells().size() == 2, "direct mask deduplicates")
	check(restored.remove_occupant(id) and restored.get_occupant_id_at(origin) == plug, "mask removal preserves plug")
	var broken := saved.duplicate(true)
	broken.occupants[0].cell_offsets = []
	check(not restored.deserialize(broken) and restored.get_occupant_id_at(origin) == plug, "invalid snapshot atomic rejection")


func _check_ship(raw: Dictionary) -> void:
	var game := SANDBOX.instantiate()
	game.launch_seed = 31415
	game.artwork_gallery_path = "user://baton31f_gallery.json"
	game.formal_save_path = "user://baton31f_save.json"
	add_child(game)
	var grid: GridModel = game._grid
	var ops: M2DeckOps = game._ops
	var ctl: BuildController = game._controller
	var card := BlockCatalog._parse(raw)
	grid.block_rules[card.id] = card
	ctl.register_block_meta(raw)
	game._economy.add_scrap(1000, ScrapEconomy.REASON_EVENT)
	var row: int = ops.get_decks()[0].floor_row
	var foot := Vector2i(4, row)
	var anchor := foot + Vector2i.UP
	var gap := anchor + Vector2i.RIGHT if raw.cell_offsets == L_MASK else anchor
	ctl.select_block(card.id)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	var preview := ctl.get_preview_state(foot)
	check(preview.get("footprint_cells", []).size() == 3 and not preview.footprint_cells.has(gap), "preview exact mask " + str(card.id))
	ctl._update_preview_at_cell(foot)
	check(game._view.get_preview_footprint_cells().size() == 3, "render mask " + str(card.id))
	if not ctl.place_at(foot):
		check(false, "place shape: %s %s" % [card.id, preview])
		game.free()
		return
	var id := grid.get_occupant_id_at(foot)
	check(id > 0 and grid.get_occupant(id).origin == anchor and not grid.is_occupied(gap), "real ship origin and empty gap")
	ctl.select_block(&"pump_1x1")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	var pump_preview := ctl.get_preview_state(gap)
	check(ctl.place_at(gap), "controller pump in gap: %s" % [pump_preview])
	var pump := grid.get_occupant_id_at(gap)
	check(pump > 0 and pump != id and grid.get_occupant(pump).block_type == &"pump_1x1", "gap pick pump")
	if pump <= 0:
		game.free()
		return
	ctl.set_mode(BuildController.BuildMode.MOVE)
	check(ctl.get_preview_state(gap).get("occupant_id") == pump, "move picks plug")
	check(ctl.get_preview_state(foot).get("occupant_id") == id, "move picks shape")
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	check(ctl.remove_at(gap) and grid.get_occupant(id) != null, "remove gap only")
	check(ctl.request_undo() and grid.get_occupant_id_at(gap) == pump, "undo plug removal")
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	check(ctl.remove_at(foot) and grid.get_occupant_id_at(gap) == pump and grid.get_occupant(id) == null, "remove shape only")
	check(ctl.request_undo() and grid.get_occupant(id).get_occupied_cells().size() == 3 and grid.get_occupant_id_at(gap) == pump, "undo shape and preserve gap")
	ctl.set_mode(BuildController.BuildMode.MOVE)
	check(ctl._enter_move_place(id, foot), "lock shape for move")
	var dest := anchor + Vector2i(1, 0)
	# Move into a clear expanded area, leaving the independently indexed plug.
	if raw.cell_offsets == L_MASK:
		dest = anchor + Vector2i(-1, 0)
		ctl._try_expand_deck(Vector2i(3, row))
	# Remove the plug before moving so both orientations have a clear route.
	ctl.cancel_move()
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	check(ctl.remove_at(gap), "clear plug before move")
	ctl.set_mode(BuildController.BuildMode.MOVE)
	check(ctl._enter_move_place(id, foot), "lock shape again")
	check(ctl._commit_move(dest), "move 3-cell shape to new origin")
	check(grid.get_occupant(id).origin == dest and grid.get_occupant(id).get_occupied_cells().size() == 3, "move shape identity")
	check(ctl.request_undo() and grid.get_occupant(id).origin == anchor, "atomic move undo")
	check(ctl.request_undo() and grid.get_occupant_id_at(gap) == pump, "restore gap after move undo")
	var snapshot: Dictionary = game.export_state()
	var manager = preload("res://core/save_manager.gd").new(game.formal_save_path)
	check(manager.write(snapshot) == OK, "formal save writes mask")
	var loaded: Dictionary = manager.read()
	check(loaded.get("error") == OK and game.import_state(loaded.get("state", {})), "formal save read and import")
	check(grid.get_occupant(id).get_occupied_cells().size() == 3 and grid.get_occupant_id_at(gap) == pump, "formal save mask and pump restored")
	var mass: Dictionary = game._flood.get_ship_physics().get_occupant_floor_shares(anchor, card.size, 1, card, 3.0, ops)
	check(is_equal_approx(float(mass.values()[0]), 3.0), "single-deck mass conserved")
	game.free()


func _check_runtime(cards: Array[Dictionary]) -> void:
	var grid := _blank_grid()
	var ids: Array[int] = []
	for i: int in cards.size():
		var card := BlockCatalog._parse(cards[i])
		grid.block_rules[card.id] = card
		ids.append(grid.place_occupant(Vector2i(i % 5 * 3, (i / 5) * 3), card.size, false, 1.0, card.id))
	var runtime := ContraptionChipRuntime.new()
	var economy := ScrapEconomy.new()
	add_child(economy)
	economy.setup({"initial": {"initial_scrap": 19}, "night_reward": {"per_repair": 0, "survive_night": 0}}, false)
	check(not runtime.try_prepare(4, true, grid, ids[0], economy) and economy.get_scrap() == 19, "insufficient prep no spend")
	economy.add_scrap(101, ScrapEconomy.REASON_EVENT)
	check(not runtime.try_prepare(4, false, grid, ids[0], economy), "night prep rejected")
	check(runtime.try_prepare(4, true, grid, ids[8], economy) and economy.get_scrap() == 100, "single paid prep")
	check(not runtime.try_prepare(4, true, grid, ids[0], economy) and economy.get_scrap() == 100, "daily cap across ship")
	var moved := grid.get_occupant(ids[8])
	check(grid.relayout_occupant(moved, Vector2i(9, 6), 1), "prepared facility moves")
	check(not runtime.try_prepare(4, true, grid, ids[8], economy), "move cannot refresh daily prep")
	var counters := runtime.counter_snapshot(grid, 4, {ids[8]: true}, {ids[8]: "left"})
	var entry: Dictionary = counters.filter(func(item: Dictionary) -> bool: return item.instance_key == str(ids[8]))[0]
	check(entry.counter_tags.has("tag_8") and entry.prepared_chips == ["charge"] and entry.powered and entry.side == "left", "31E layout contract")
	var monster := {"id": "custom_counter_contract", "enabled": true, "min_day": 1, "weight": 1, "voyage_modes": ["standard"], "encounter_tags": ["pool"],
		"phases": {"telegraph": 1, "strike": 0, "sustained": 3, "retreat": 1}, "actions": [{"id": "pressure", "phase": "strike", "type": "apply_flood_modifier", "stat_key": "pump_efficiency", "op": 1, "value": -0.15, "duration_sec": 3}],
		"counter_rules": [{"action_id": "pressure", "counter_tags": ["tag_8"], "prep_tag": "charge", "requires_power": true}], "visual_assets": {}}
	var registry := SeaMonsterCardRegistry.new()
	check(registry.load_from_array([monster]), "31E fixture loads")
	var sea := SeaMonsterSystem.new(registry)
	sea.enabled = true
	sea.on_night_start({"day": 4, "run_seed": 77, "voyage_mode": "standard", "encounter_tags": ["pool"], "risky_selected": true, "night_seconds": 20}, counters)
	var response := sea.tick(1.0)
	check(response.size() == 1 and response[0].type == "consume_preparation" and runtime.consume_preparation(response[0]), "counter consumes paid marker only")
	check(economy.get_scrap() == 100 and not runtime.consume_preparation(response[0]), "no duplicate charge or consumption")
	var effects := runtime.evaluate_trigger("night_start", 4, grid)
	check(effects.size() >= 5 and runtime.evaluate_trigger("night_start", 4, grid).is_empty(), "parameterized timed chips once")
	var custom := cards[0].duplicate(true)
	custom.id = "custom_eleventh"
	custom.contraption_chips = [_stat("new", "pump_efficiency", 0.71, "repair")]
	var new_card := BlockCatalog._parse(custom)
	grid.block_rules[new_card.id] = new_card
	check(grid.place_occupant(Vector2i(0, 7), new_card.size, false, 1.0, new_card.id) > 0, "dynamic eleventh facility")
	check(runtime.evaluate_trigger("repair", 4, grid).any(func(command: Dictionary) -> bool: return command.get("value") == 0.71), "dynamic chip executes")
	var powered_commands := runtime.evaluate_trigger("repair", 4, grid, {ids[9]: true})
	check(powered_commands.filter(func(command: Dictionary) -> bool: return command.instance_key == str(ids[9])).size() == 2, "powered arcade trades draw for repair")
	check(runtime.evaluate_trigger("repair", 4, grid).all(func(command: Dictionary) -> bool: return command.instance_key != str(ids[9])), "arcade stops when unpowered")
	check(runtime.evaluate_trigger("warning", 4, grid).any(func(command: Dictionary) -> bool: return command.type == "warning_lead"), "warning lead chip")
	var chance_hit := false
	for serial: int in 20:
		var context := {"run_seed": 101, "serial": serial}
		var first := runtime.evaluate_trigger("power", 4, grid, {}, context)
		check(first == runtime.evaluate_trigger("power", 4, grid, {}, context), "side effect RNG domain")
		chance_hit = chance_hit or not first.is_empty()
	check(chance_hit, "power side effect can occur")
	grid.remove_occupant(ids[8])
	check(not runtime.try_prepare(4, true, grid, ids[0], economy), "remove cannot reset prep")
	var restored := ContraptionChipRuntime.new()
	restored.import_state(JSON.parse_string(JSON.stringify(runtime.export_state())))
	check(restored.export_state() == runtime.export_state(), "runtime persisted ledger")
	restored.on_dawn(5)
	check(restored.export_state().prep.is_empty() and restored.try_prepare(5, true, grid, ids[3], economy) and economy.get_scrap() == 80, "dawn expires, new day may prepare")
	var repair := restored.evaluate_trigger("prepared", 5, grid)
	check(repair.size() == 1 and repair[0].type == "repair_hull" and restored.evaluate_trigger("prepared", 5, grid).is_empty(), "paid conversion executes once")
	restored.on_dawn(6)
	check(restored.try_prepare(6, true, grid, ids[6], economy), "status prep")
	check(restored.evaluate_trigger("status", 6, grid, {}, {"status_tag": "other"}).is_empty(), "unrelated status preserves prep")
	var status := restored.evaluate_trigger("status", 6, grid, {}, {"status_tag": "slow"})
	check(status.size() == 1 and status[0].mode == "shorten" and status[0].duration_sec == 4.0, "matching negative state shortened")
	economy.free()


func _check_salvage() -> void:
	var runtime := ContraptionChipRuntime.new()
	var pool := [{"id": "ordinary", "weight": 100}, {"id": "a", "weight": 1, "contraption": true}, {"id": "b", "weight": 2, "contraption": true}, {"id": "locked", "weight": 100, "contraption": true, "eligible": false}, {"id": "unlocked", "weight": 100, "contraption": true, "unlocked": true}]
	check(runtime.pick_salvage_guarantee(pool, 77, 4).is_empty(), "first slot normal")
	runtime.record_salvage_opened("a", true)
	check(runtime.pick_salvage_guarantee(pool, 77, 4).is_empty(), "second slot normal")
	runtime.record_salvage_opened("ordinary")
	var state := runtime.export_state()
	check(runtime.pick_salvage_guarantee(pool, 77, 4).get("id") == "b", "third prioritizes unseen eligible")
	check(runtime.pick_salvage_guarantee(pool, 77, 4).get("id") == "b" and runtime.export_state() == state, "cancel and repeat no state advance")
	check(runtime.pick_salvage_guarantee([pool[0], pool[3], pool[4]], 77, 4).is_empty(), "empty eligible pool fallback")
	runtime.record_salvage_opened("b", true)
	runtime.record_salvage_opened("ordinary")
	runtime.record_salvage_opened("ordinary")
	var other := ContraptionChipRuntime.new()
	other.import_state(JSON.parse_string(JSON.stringify(runtime.export_state())))
	check(other.export_state() == runtime.export_state() and other.pick_salvage_guarantee(pool, 3030, 4) == runtime.pick_salvage_guarantee(pool, 3030, 4), "weighted deterministic restored selector")
	other.import_state({})
	check(other.export_state().salvage_count == 0, "legacy defaults")


func _check_source() -> void:
	var ids := IDS.duplicate()
	ids.append_array(["pump_1x1", "lantern", "octopus", "whale", "custom_eleventh"])
	for path: String in ["res://core/cell_footprint.gd", "res://core/contraption_chip_runtime.gd"]:
		var code := FileAccess.get_file_as_string(path)
		for id: String in ids:
			check(not code.contains('"%s"' % id), "no content ID in new runtime: " + id)
