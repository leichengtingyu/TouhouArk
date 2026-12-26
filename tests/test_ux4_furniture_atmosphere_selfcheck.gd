extends Node

const GAME := preload("res://scenes/m2_sandbox.tscn")
const SAVE := preload("res://core/save_manager.gd")
const TWIN := &"kappa_twin_turbopump_2x1"
const POST := &"keel_pillar_1x2"
const MAST := &"lightning_vane_mast_1x1"
const FLOAT_ID := &"outrigger_pontoon_1x1"
const WALL := &"probe_tide_clock"
const BASE := Vector2i(8,8)
const LOW := Vector2i(10,8)
const HIGH := Vector2i(10,6)
var passed := 0
var failed := 0
var game: Node
var grid: GridModel
var ctl: BuildController
var ops: M2DeckOps
var flood: FloodSystem
var path := OS.get_temp_dir().path_join("ark-ux4-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280,720)
	game = GAME.instantiate()
	game.launch_seed = 1234
	add_child(game)
	grid = game._grid
	ctl = game._controller
	ops = game._ops
	flood = game._flood
	game._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	game._view.hull_tiers.unlocked_tier_index = 2
	await get_tree().process_frame
	await get_tree().process_frame
	_catalog()
	_pump()
	_space()
	_save()
	await _dawn()
	game.free()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


func _select(id: StringName) -> void:
	EventBus.block_selection_requested.emit(id)


func _catalog() -> void:
	var slots: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json").general_furniture
	game._hud.set_build_tab("energy")
	for id in [TWIN,POST,MAST,FLOAT_ID]:
		var card := ctl.definition_for(id)
		check(card != null and slots.has(card.art_key), "registry + art " + str(id))
		var button: Button = game._hud.get_special_furniture_button(id)
		check(button.visible and button.text.contains("进阶"), "drawer " + str(id))
	game._hud.set_build_tab("normal")
	check(not game._hud.is_status_row_overflowing(), "toolbar")
	check(BlockCatalog._parse({"id":"bad","size":[0,2]}) == null, "invalid footprint")
	check(BlockCatalog._parse({"id":"bad","bottom_deck_only":1}) == null, "invalid chip")
	var fixture := {"id":str(WALL),"wall_mounted":true,"bottom_deck_only":true,"cost":5,"display_name":"潮钟"}
	var file := FileAccess.open(path+".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(fixture))
	file.close()
	var data := BlockCatalog.furniture_data(BlockCatalog.DEFAULT_PATH, BlockCatalog.SIGNATURE_DIR, path+".json")
	DirAccess.remove_absolute(path+".json")
	for item: Dictionary in data.milestone_blocks:
		if item.id == str(WALL):
			ctl._catalog[WALL] = BlockCatalog._parse(item)
			ctl.register_block_meta(item)
	var probe := ctl.definition_for(WALL)
	check(probe != null and probe.size == Vector2i.ONE and not probe.blocking and probe.slot_layer == GridModel.SLOT_WALL_MOUNT, "injected wall")
	for x in range(8,15):
		check(ctl._try_expand_deck(Vector2i(x,8)), "extend " + str(x))
	check(ctl._try_build_upper_deck(Vector2i(11,6)) and ctl._try_build_ladder(Vector2i(11,7)), "upper anchor")
	check(ctl._try_build_upper_deck(HIGH) and ctl._try_build_upper_deck(Vector2i(9,6)), "upper columns")


func _pump() -> void:
	_select(FloodSystem.PUMP_BLOCK_ID)
	check(ctl.place_at(BASE), "ordinary pump")
	var room := flood.get_compartment_at(BASE)
	var ordinary := flood.get_compartment_effective_pump_drain_rate(room.id)
	check(ordinary > 0, "supplied")
	_select(WALL)
	check(not ctl.place_at(HIGH) and game.feedback.error.text.contains("底舱"), "bottom restriction")
	check(ctl.place_at(BASE) and grid.get_occupants_at(BASE).size() == 2, "wall over pump")
	check(not ctl.place_at(BASE) and grid.get_occupants_at(BASE).size() == 2, "second wall")
	check(ctl.remove_at(BASE) and grid.get_occupant_at(BASE).block_type == FloodSystem.PUMP_BLOCK_ID, "peel wall")
	check(ctl.remove_at(BASE) and not grid.is_occupied(BASE), "remove pump")
	_select(TWIN)
	var money: int = game._economy.get_scrap()
	var depth := ctl.get_undo_stack().get_count()
	check(not ctl.place_at(Vector2i(14,8)) and game.feedback.error.text.contains("平整"), "missing right deck")
	check(not ctl.place_at(BASE + Vector2i.UP) and ctl.get_undo_stack().get_count() == depth, "no midair history")
	check(ctl.get_preview_state(BASE).size == Vector2i(2,1), "wide preview")
	var before := ops.physics.total_weight
	check(ctl.place_at(BASE) and game._economy.get_scrap() == money - ctl.get_block_meta(TWIN).cost, "charge once")
	var id := grid.get_occupant_id_at(BASE)
	check(not ctl.place_at(BASE) and game._economy.get_scrap() == money - ctl.get_block_meta(TWIN).cost, "duplicate placement is free")
	check(id != 0 and id == grid.get_occupant_id_at(BASE + Vector2i.RIGHT), "one device")
	check(is_equal_approx(ops.physics.total_weight - before, ctl.definition_for(TWIN).weight), "weight once")
	room = flood.get_compartment_at(BASE)
	check(room.pump_count == 1 and is_equal_approx(flood.get_compartment_effective_pump_drain_rate(room.id),ordinary*2.0), "one pump 2.0x")
	var source: BlockDefinition = flood._sources[Vector2i(7,8)]
	var capacity := source.power_capacity
	source.power_capacity = 1
	flood._distribute()
	check(flood.get_compartment_effective_pump_drain_rate(room.id) == 0, "cannot split load")
	source.power_capacity = capacity
	flood._distribute()
	check(ctl.remove_at(BASE + Vector2i.RIGHT) and game._economy.get_scrap() == money, "refund once from tail")
	check(not grid.is_occupied(BASE) and not grid.is_occupied(BASE + Vector2i.RIGHT) and not game._view.has_block_visual(id), "no ghosts")
	check(ctl.request_undo() and grid.get_occupant_id_at(BASE) == id and game._view.has_block_visual(id), "undo demolition")
	check(ctl.request_undo() and not grid.is_occupied(BASE + Vector2i.RIGHT) and game._economy.get_scrap() == money, "undo placement")
	_select(WALL)
	check(ctl.place_at(BASE), "wall first")
	_select(TWIN)
	check(ctl.place_at(BASE) and grid.get_occupants_at(BASE).size() == 2, "floor after wall")


func _space() -> void:
	_select(POST)
	check(ctl.definition_for(POST).structure_back, "pillar is structural")
	check(ctl.get_preview_state(Vector2i(12,8)).state == 0, "one deck is sufficient")
	var shape := ctl.get_preview_state(LOW)
	check(shape.origin == LOW + Vector2i.UP and shape.size == Vector2i(1,2), "single deck preview")
	var wave := ops.physics.wave
	check(ctl.place_at(LOW) and ops.physics.wave < wave, "stress relief")
	var room := flood.get_compartment_at(BASE)
	check(is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(room.id), flood.get_effective_leak_inflow_rate()*ops.physics.wave), "effective compartment wave")
	var oid := grid.get_occupant_id_at(LOW)
	check(oid > 0 and grid.get_occupant_id_at(LOW + Vector2i.UP) == oid and not grid.is_occupied(HIGH), "both cabin cells")
	var slab := HIGH + Vector2i.DOWN
	var support_type := grid.get_cell_type(slab)
	var wall := grid.place_occupant(LOW, Vector2i.ONE, false, 1.0, WALL, GridModel.SLOT_WALL_MOUNT)
	check(wall != GridModel.NO_OCCUPANT and ctl._removal_info_at(slab).occupant_ids == [oid],
		"the pillar's hitbox selects it through a shared wall slot")
	check(ctl.remove_at(slab) and grid.get_cell_type(slab) == support_type and grid.get_occupant(oid) == null
		and grid.get_occupant_id_in_slot(LOW, GridModel.SLOT_WALL_MOUNT) == wall
		and is_equal_approx(ops.physics.wave,wave), "remove pillar while preserving its support")
	check(ctl.request_undo() and grid.get_occupant_id_at(LOW) == oid, "undo vertical")
	grid.remove_occupant(wall)
	game._view.remove_block_visual(wall)
	_select(MAST)
	var roof := Vector2i(9,4)
	check(not ctl.place_at(Vector2i(11,8)) and game.feedback.error.text.contains("露天"), "roof rejected")
	check(ctl.get_preview_state(Vector2i(10,4)).state == 0, "roof surface free")
	var threshold := flood.get_effective_power_trip_threshold_pct()
	check(ctl.place_at(roof) and flood.get_effective_power_trip_threshold_pct() > threshold, "sky + trip threshold")
	check(ops.apply_build_upper_deck(2,11) and ops.apply_build_ladder(Vector2i(11,5)) and ops.apply_build_upper_deck(2,10), "third layer")
	EventBus.grid_changed.emit()
	check(not ctl._try_build_upper_deck(Vector2i(9,4)) and game.feedback.error.text.contains("不可加盖"), "no roof over mast")
	_three_decks()
	_select(FLOAT_ID)
	check(not ctl.place_at(Vector2i(12,8)) and game.feedback.error.text.contains("舷侧外挂槽"), "inside rejected")
	check(ctl.get_preview_state(Vector2i(2,7)).state == BuildController.PreviewState.OK, "left external mount slot")
	var p := ops.physics
	var buoyancy := p.total_buoyancy
	wave = p.wave
	var share := float(flood.get_compartment_at(BASE).cells.size()) / (2.0 * ops.get_total_deck_columns())
	var target: float = (0.62 - p.dry_draft_ratio) / (p.config.buoyancy_draft.full_flood_ratio - p.dry_draft_ratio)
	flood.set_level_at(BASE, 100.0 * target / share)
	check(p.tier.id == "heavy", "heavy")
	var dry_before_float := p.dry_draft_ratio
	var right_slot := Vector2i(-1, -1)
	for slot: Vector2i in ops.get_external_mount_slots():
		if slot.x >= 12 and ctl.get_preview_state(slot).state == BuildController.PreviewState.OK:
			right_slot = slot
			break
	check(right_slot.x >= 12 and ctl.place_at(right_slot) and p.total_buoyancy > buoyancy and p.wave < wave, "right external mount lift and wave")
	check(p.dry_draft_ratio < dry_before_float, "pontoon lowers dry draft")
	for card in grid.get_all_occupants():
		if card.block_type in [WALL,TWIN,POST,MAST,FLOAT_ID]:
			var visual: BlockVisual = game._view._visuals[card.id]
			check(visual.ornament != null and visual.ornament.visible and not visual._rect.visible, "render " + str(card.block_type))


func _three_decks() -> void:
	check(ops.physics.height == 3 and ops.physics.width >= 6, "three decks")
	ctl._update_preview_at_cell(Vector2i(9,4))
	check(game.feedback.error.text == "已达全船建造上限", "limit before collision")
	check(ctl.remove_at(Vector2i(9,4)), "remove vane")
	ctl._update_preview_at_cell(Vector2i(11,7))
	check(game.feedback.error.text.contains("顶部露天"), "indoor roof-zone rejected")
	check(ctl.request_undo(), "restore vane")
	_select(POST)
	check(not ctl.place_at(LOW), "shared deck")
	var mid := HIGH
	check(ctl.get_preview_state(mid + Vector2i.UP).state == BuildController.PreviewState.OK, "upper cabin hover")
	check(ctl.place_at(mid + Vector2i.UP), "cross transition")
	var id := grid.get_occupant_id_at(mid)
	check(id > 0 and grid.get_occupant_id_at(mid + Vector2i.UP) == id and not grid.is_occupied(mid + 2 * Vector2i.UP), "one story")
	var art: Node2D = game._view._visuals[id].ornament
	var top := art.position.y + (mid.y - 1) * grid.cell_size
	check(top == 5 * grid.cell_size - CabinEdgesView.FLOOR_SURFACE_INSET and top + art.extent.y == 7 * grid.cell_size - CabinEdgesView.FLOOR_SURFACE_INSET, "ceiling to floor")
	check(art.extent.y == 2 * grid.cell_size, "two rows")
	check(ctl.request_undo() and not grid.is_occupied(mid), "clear upper pair")
	ctl.set_mode(BuildController.BuildMode.BUILD_UPPER)
	var supported := true
	for rect: ColorRect in game._view._highlight_rects:
		supported = supported and ops.get_buildable_upper_cells().has(grid.world_to_cell(rect.position))
	check(supported, "no floating highlight")
	_select(POST)
	check(game.hull.base_anchor(true).x == 16*grid.cell_size and game.hull.base_anchor(false).x == 3*grid.cell_size, "base ends")


func _save() -> void:
	var slot := SAVE.new(path)
	var snapshot: Dictionary = game.export_state()
	var expected := JSON.stringify(snapshot.ship.grid)
	var physics := [ops.physics.total_buoyancy, ops.physics.wave, ops.physics.tier.id]
	check(slot.write(snapshot) == OK, "formal save")
	check(ctl.remove_at(LOW) and ctl.remove_at(BASE) and ctl.remove_at(BASE), "alter ship")
	var disk := slot.read()
	check(disk.error == OK and game.import_state(disk.state), "restore formal slot")
	check(JSON.stringify(grid.serialize()) == expected, "all cell types, IDs, slots, strides and metadata")
	check(grid.get_occupants_at(BASE).size() == 2 and grid.get_occupant_id_at(LOW + Vector2i.UP) == grid.get_occupant_id_at(LOW), "rebuilt indices")
	check(physics == [ops.physics.total_buoyancy, ops.physics.wave, ops.physics.tier.id], "recomputed physics")
	check(game._economy.get_scrap() == snapshot.ship.economy.scrap and ctl.get_undo_stack().is_empty(), "ledger")
	check(ctl.remove_at(LOW) and game.import_state(snapshot) and JSON.stringify(grid.serialize()) == expected, "snapshot")
	DirAccess.remove_absolute(path)


func _dawn() -> void:
	game.free()
	game = GAME.instantiate()
	game.launch_seed = 1234
	add_child(game)
	var sea: Node = game.sea
	var cfg: Dictionary = sea.rules
	check(sea.valid_rules(cfg) and sea.scenery.z_index < game.hull.z_index and sea.depths.z_index < game.hull.z_index and sea.front.z_index == Z_LAYER.SEA_FRONT, "depth order")
	var bad := cfg.duplicate(true)
	bad.ecology.debris[0].spacing = 0
	check(not sea.valid_rules(bad), "reject zero spacing")
	check(sea.scenery.rules.landmarks.shapes.is_empty() and sea.props._pool.size() == 18, "surface groups")
	check(sea.depths.rules.ruins.shapes.size() == 2 and sea.depths.colors.deep.a < 1, "deep groups")
	game._weather.override_forecast(&"thunderstorm")
	game._cycle.day_index = 3
	game._cycle.force_next_phase()
	sea._process(0.25)
	check(sea.scenery.storm, "storm active")
	var t: float = sea.elapsed
	var y: float = sea.scenery.surface(90,2)
	game.set_night_paused(true)
	sea._process(1.0)
	check(sea.depths.time == t and sea.scenery.surface(90,2) == y, "paused")
	game.set_night_paused(false)
	game.feedback.toggle(KEY_F)
	sea._process(0.25)
	check(is_equal_approx(sea.scenery.time,t+0.5) and sea.depths.time == sea.scenery.time, "double time")
	game.feedback.repairs = 3
	game.feedback.resets = 2
	game._cycle.advance(game._cycle.time_left)
	game.debug_panel.show()
	await get_tree().process_frame
	await get_tree().process_frame
	var report: Button = game.feedback.banner
	var rect := report.get_global_rect()
	check(report.visible and report.portrait.texture != null and report.winner.text.contains("MVP"), "MVP portrait")
	check(report.fixed.text == "3" and report.restored.text == "2" and report.actions.get_parsed_text().contains("修补 3"), "report stats")
	check(rect.size.y >= 200 and get_viewport().get_visible_rect().encloses(rect), "report bounds")
	check(not game.debug_panel.get_global_rect().intersects(rect) and rect.position.y > game._hud._alert_label.get_global_rect().end.y, "safe layout")
	check(report.reward.get_parsed_text().contains("+1 玉") and report.payout.get_parsed_text().contains("+2") and game._economy.get_spirit_jade() == 2, "bonus + actual jade")
	report.close.pressed.emit()
	check(not report.visible, "close button")
	game.feedback.report()
	game._cycle.day_index = 1
	game.set_auto_day_events_enabled(true)
	game._hud._main_button.pressed.emit()
	check(not report.visible and game.is_event_modal_open(), "next day and event")
