extends Node

const GAME := preload("res://scenes/m2_sandbox.tscn")
const SAVE := preload("res://core/save_manager.gd")
const MAST := &"lightning_vane_mast_1x1"
const PONTOON := &"outrigger_pontoon_1x1"
const CRATE := &"crate_1x1"

var passed := 0
var failed := 0
var game: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	_test_difficulty_config_and_runtime()
	_test_platform_refactor()
	_test_daytime_movement_and_companions()
	_test_roof_and_external_mounts()
	_test_cantilever()
	_test_placement_zone_schema_and_redlines()
	if game != null and is_instance_valid(game):
		game.free()
		game = null
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", message)


func _spawn_game(difficulty_id: String = "", seed_override: Variant = null) -> Node:
	if game != null and is_instance_valid(game):
		game.free()
		game = null
	game = GAME.instantiate()
	if difficulty_id != "":
		game.launch_difficulty_id = difficulty_id
	if seed_override != null:
		game.launch_seed = seed_override
	add_child(game)
	return game


func _test_difficulty_config_and_runtime() -> void:
	var config: Dictionary = ConfigLoader.load_dict("res://data/difficulty_config.json")
	_check(Difficulty.order() == ["easy", "normal", "hard", "lunatic"], "four difficulty tiers load")
	var normal: Dictionary = config.get("normal", {})
	_check(is_equal_approx(float(normal.get("starting_resource_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("hazard_rate_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("leak_rate_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("sink_pressure_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("night_duration_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("endless_slope_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("endless_cap", 0.0)), 1.8)
		and is_equal_approx(float(normal.get("reward_mult", 0.0)), 1.0)
		and int(normal.get("day9_base_orbs", -1)) == 1
		and int(normal.get("day9_no_damage_bonus_orbs", -1)) == 1,
		"Normal difficulty stays the 1.00x identity baseline")
	var expected := {
		"easy": {"scrap": 27, "night": 51.0, "leak": 1.875, "sink": 0.80, "cap": 1.45, "base": 1, "bonus": 0, "ordinary": 0},
		"normal": {"scrap": 20, "night": 60.0, "leak": 2.5, "sink": 1.00, "cap": 1.80, "base": 1, "bonus": 1, "ordinary": 1},
		"hard": {"scrap": 18, "night": 66.0, "leak": 3.125, "sink": 1.15, "cap": 2.10, "base": 2, "bonus": 1, "ordinary": 2},
		"lunatic": {"scrap": 16, "night": 72.0, "leak": 3.625, "sink": 1.30, "cap": 2.50, "base": 3, "bonus": 1, "ordinary": 2},
	}
	for id: String in Difficulty.order():
		var want: Dictionary = expected[id]
		var g: Node = _spawn_game(id, 424242)
		var economy: ScrapEconomy = g._economy
		_check(economy.get_scrap() == int(want["scrap"]), "%s initial scrap %d matches config multiplier" % [id, int(want["scrap"])])
		_check(is_equal_approx(g._cycle.night_duration, float(want["night"])), "%s night duration scales by night_duration_mult" % id)
		_check(is_equal_approx(g._flood.get_effective_leak_inflow_rate(), float(want["leak"])), "%s leak inflow scales by leak_rate_mult" % id)
		_check(is_equal_approx(g._ops.physics.get_sink_pressure_mult(), float(want["sink"])), "%s sink pressure multiplier wired" % id)
		_check(g._hud.get_difficulty_text().contains(Difficulty.short_name(id)), "%s HUD shows difficulty label" % id)
		var normal_sink: float = g._ops.physics.get_max_sink_px()
		for room: FloodSystem.Compartment in g._flood.get_compartments():
			g._flood.set_level_at(room.cells[0], 50.0)
		var expected_fraction: float = clampf(0.5 * float(want["sink"]), 0.0, 1.0)
		_check(is_equal_approx(g._ops.physics.flood_fraction, expected_fraction) and normal_sink > 0.0,
			"%s sink pressure changes draft under identical flooding without touching the sink cap" % id)
		var reward: Dictionary = g.voyage.climax_reward(9, true)
		_check(int(reward.get("base", -1)) == int(want["base"]) and int(reward.get("bonus", -1)) == int(want["bonus"]),
			"%s day-9 offering reward matches day9_base_orbs / no-damage bonus" % id)
		var damaged: Dictionary = g.voyage.climax_reward(9, false)
		_check(int(damaged.get("bonus", -1)) == 0, "%s day-9 no-damage bonus withheld when damaged" % id)
		var ordinary: Dictionary = g.voyage.climax_reward(3, true)
		_check(int(ordinary.get("base", -1)) == int(want["ordinary"])
			and int(ordinary.get("bonus", -1)) == int(want["ordinary"]),
			"%s ordinary climax reward scales by reward_mult" % id)
		# 夜长倍率、危机刷新倍率与无尽曲线。
		g._cycle.force_next_phase()
		var interval: float = g._hazards.get_spawn_interval()
		var rate: float = Difficulty.mult(id, "hazard_rate_mult")
		_check(is_equal_approx(interval, 6.0 / rate), "%s hazard spawn interval scales by hazard_rate_mult" % id)
		g.voyage.voyage_mode = "endless"
		_check(is_equal_approx(g.voyage.pressure(99999), float(want["cap"])), "%s endless pressure caps at configured value" % id)
		_check(g.voyage.pressure(10) > 1.0, "%s endless pressure grows after day 10" % id)
		# 存档字段与旧存档回退。
		var state: Dictionary = g.export_state()
		_check(str(state.get("difficulty_id", "")) == id, "%s difficulty_id exported in state" % id)
		g._flood.set_level_at(g._flood.get_compartments()[0].cells[0], 0.0)
		if id == "normal":
			_check(not g._flood.get_stat_modifier_stack().has_modifier(&"difficulty", FloodSystem.STAT_LEAK_INFLOW_RATE)
				and not g._hazards.get_stat_modifier_stack().has_modifier(&"difficulty", &"spawn_rate_mult"),
				"Normal registers no difficulty modifiers (zero offset)")
	# 旧存档缺少 difficulty_id 时安全回退 normal。
	var hard_game: Node = _spawn_game("hard", 777)
	var saved_state: Dictionary = hard_game.export_state()
	var save_path: String = OS.get_temp_dir().path_join(
		"touhouark-baton4-difficulty-%d.json" % OS.get_process_id())
	var save_manager := SAVE.new(save_path)
	_check(save_manager.write(saved_state) == OK, "difficulty-aware formal save writes")
	var saved_slot: Dictionary = save_manager.read()
	_check(saved_slot.get("error", ERR_FILE_CORRUPT) == OK
		and str((saved_slot.get("meta", {}) as Dictionary).get("difficulty_id", "")) == "hard",
		"formal save meta persists difficulty_id")
	DirAccess.remove_absolute(save_path)
	var legacy_state: Dictionary = saved_state.duplicate(true)
	legacy_state.erase("difficulty_id")
	if legacy_state.get("voyage") is Dictionary:
		(legacy_state.voyage as Dictionary).erase("difficulty_id")
	var restored: Node = _spawn_game("lunatic", 777)
	_check(restored.import_state(legacy_state), "legacy save without difficulty_id imports")
	_check(restored.get_difficulty_id() == "normal"
		and is_equal_approx(restored._flood.get_effective_leak_inflow_rate(), 2.5)
		and not restored._hazards.get_stat_modifier_stack().has_modifier(&"difficulty", &"spawn_rate_mult"),
		"legacy save safely falls back to Normal baseline")
	# 新航程启动流程可携带选择难度。
	var launched: Node = restored.session.make_new_voyage("standard", 777, &"reimu", "lunatic")
	add_child(launched)
	_check(launched.get_difficulty_id() == "lunatic" and launched._economy.get_scrap() == 16,
		"new voyage launch path carries selected difficulty")
	launched.free()
	# 开局界面的四档难度选择器默认 Normal，并可将选择交给启动链路。
	var title_game: Node = GAME.instantiate()
	title_game.show_navigation = true
	add_child(title_game)
	var nav = title_game.session._navigation
	_check(nav != null and nav._difficulty_picker != null and nav._difficulty_picker.item_count == 4,
		"title screen exposes a four-tier difficulty selector")
	if nav != null and nav._difficulty_picker != null:
		var selected_index: int = nav._difficulty_picker.selected
		_check(selected_index >= 0 and str(nav._difficulty_picker.get_item_metadata(selected_index)) == "normal",
			"difficulty selector defaults to Normal")
		nav._choose_difficulty("hard")
		_check(nav._picked_difficulty == "hard", "difficulty selector updates the pending choice")
	title_game.free()
	# 有正式存档时，开局确认页会携带所选难度但不提前启动。
	var confirm_path: String = OS.get_temp_dir().path_join(
		"touhouark-baton4-confirm-%d.json" % OS.get_process_id())
	var confirm_save := SAVE.new(confirm_path)
	_check(confirm_save.write(saved_state) == OK, "confirmation fixture formal save writes")
	var title_confirm: Node = GAME.instantiate()
	title_confirm.show_navigation = true
	title_confirm.formal_save_path = confirm_path
	add_child(title_confirm)
	var nav_confirm = title_confirm.session._navigation
	if nav_confirm != null:
		nav_confirm._choose_difficulty("hard")
		nav_confirm.request_new("standard", 321, &"reimu", "hard")
		_check(nav_confirm.is_confirm()
			and nav_confirm._confirmed_difficulty == "hard",
			"new-game confirmation carries the selected difficulty without launching prematurely")
	title_confirm.free()
	DirAccess.remove_absolute(confirm_path)
	if is_instance_valid(restored):
		restored.free()
	game = null


func _test_platform_refactor() -> void:
	var g: Node = _spawn_game("normal", 1234)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "platform fixture builds 2F")
	var foot := Vector2i(4, 6)
	_check(ctl._try_toggle_floor(foot), "platform fixture opens an interdeck H-Edge")
	var before_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	var before_cells: int = before_comp.cells.size() if before_comp != null else -1
	_check(ctl._try_build_platform(foot) and grid.is_platform(foot), "T builds a platform directly on the opened H-Edge gap")
	_check(CrewNavigator.can_stand(grid, ops, foot) and not ops.has_floor_below(foot),
		"gap platform is standable while the interdeck opening stays open")
	_check(ctl._try_build_platform(foot) and not grid.is_platform(foot), "T toggles the gap platform off")
	_check(ctl._try_build_platform(foot), "gap platform can be rebuilt")
	var after_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	_check(after_comp != null and after_comp.cells.size() == before_cells,
		"gap platform stays fully water-permeable and does not change compartment cells")
	# 轻型 1×1 可放，重件仍拒绝。
	var crate: BlockDefinition = ctl.definition_for(CRATE)
	var heavy: BlockDefinition = ctl.definition_for(&"pump_1x1")
	_check(FurnitureSpace.check(grid, ops, foot, crate) == BuildController.OK, "light 1x1 furniture fits on gap platform")
	_check(FurnitureSpace.check(grid, ops, foot, heavy) == &"platform_capacity", "heavy furniture is rejected on platform")
	var wide_light := BlockCatalog._parse({
		"id": "fixture_wide_light", "display_name": "测试宽轻件",
		"size": [2, 1], "passable": true, "blocks_water": false, "weight_class": "light",
	})
	_check(wide_light != null and FurnitureSpace.check(grid, ops, foot, wide_light) == &"platform_capacity",
		"platform capacity is strictly limited to 1x1 light furniture")
	# 平台单向速降 + 禁止无梯向上。
	_check(CrewNavigator.get_neighbors(grid, ops, foot).has(Vector2i(4, 8)),
		"gap platform offers a one-way drop to the lower floor")
	_check(not CrewNavigator.get_neighbors(grid, ops, Vector2i(4, 8)).has(foot),
		"crew cannot climb up through an open gap platform without a ladder")
	# 层内中线平台语义保持；封闭半高平台不能站人。
	_check(ctl._try_build_platform(Vector2i(5, 8)) and grid.is_platform(Vector2i(5, 7)),
		"T still builds the intra-deck midline platform")
	_check(not CrewNavigator.can_stand(grid, ops, Vector2i(5, 7)),
		"closed single-height midline shelf remains a storage rack, not a walkable floor")
	_check(ctl._try_build_platform(Vector2i(4, 7)) and grid.is_platform(Vector2i(4, 7)),
		"fixture builds a ladder-free platform for the coexistence-schema check")
	# 平台与竹梯互相允许共存，且无需梯子不能向上。
	_check(ctl._try_build_ladder(Vector2i(5, 8)), "ladder can be built through an existing platform")
	_check(grid.ladders.has(Vector2i(5, 7)) and grid.is_platform(Vector2i(5, 7)),
		"ladder and platform coexist on the same head cell")
	_check(ctl._try_build_platform(Vector2i(6, 8)) and grid.is_platform(Vector2i(6, 7)), "fixture second platform")
	_check(ctl._try_build_ladder(Vector2i(6, 8)), "ladder can still be built after a platform")
	# 卡带 allows_platform_pass 通用字段。
	var pass_card := BlockCatalog._parse({
		"id": "fixture_platform_ladder", "display_name": "测试穿台梯",
		"size": [1, 2], "passable": true, "blocks_water": false,
		"weight_class": "light", "allows_platform_pass": true,
	})
	var block_card := BlockCatalog._parse({
		"id": "fixture_platform_blocker", "display_name": "测试穿台大件",
		"size": [1, 2], "passable": true, "blocks_water": false,
		"weight_class": "light",
	})
	_check(pass_card != null and pass_card.allows_platform_pass and block_card != null and not block_card.allows_platform_pass,
		"allows_platform_pass defaults false and parses true")
	_check(FurnitureSpace.check(grid, ops, Vector2i(4, 7), pass_card) == BuildController.OK,
		"allow-platform card may pass through a platform")
	_check(FurnitureSpace.check(grid, ops, Vector2i(4, 7), block_card) == &"crossing_platform",
		"ordinary tall cards remain mutually exclusive with platforms")


func _test_daytime_movement_and_companions() -> void:
	var g: Node = _spawn_game("normal", 2026)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var player: Player = g._player
	var crew: CrewSystem = g._crew
	var cycle: GameCycle = g._cycle
	_check(cycle.phase == GameCycle.Phase.DAY and player.is_day_controllable() and not player.is_active(),
		"daytime player is controllable while night-active semantics stay intact")
	_check(player.try_move(Vector2i(-1, 0)), "player can walk during daytime")
	player.advance(2.0)
	_check(player.get_grid_cell() == Vector2i(4, 8), "daytime walk reaches the neighbouring cabin cell")
	# 点击目标格寻路（默认无工具态）。
	var target := Vector2i(6, 8)
	var point: Vector2 = g._view.get_global_transform_with_canvas() * (
		(Vector2(target) + Vector2(0.5, 0.5)) * float(grid.cell_size))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = point
	g._unhandled_input(click)
	_check(player.has_day_path(), "clicking a target cell starts daytime path movement")
	for _i: int in 60:
		player.advance(0.1)
	_check(player.get_grid_cell() == target, "daytime click-to-move arrives at the target cell")
	# 同伴白昼巡舱与残留积水协作。
	crew.unlock_all_slots()
	_check(crew.recruit_companion(&"nitori"), "fixture companion recruited")
	var comp: CrewSystem.CompanionState = crew.get_companion(&"nitori")
	g._hazards.clear_all_hazards()
	g._flood.drain_all()
	var floor_speed: float = float(crew.call("_compute_move_speed", comp, Vector2i(5, 8)))
	var roof_speed: float = float(crew.call("_compute_move_speed", comp, Vector2i(4, 6)))
	_check(is_equal_approx(roof_speed, floor_speed),
		"daytime companions keep full walking speed on open roof cells")
	_check(player._speed_multiplier(Vector2i(4, 6)) == 1.0,
		"daytime player keeps full walking speed on open roof cells")
	var start_cell: Vector2i = comp.cell
	for _i: int in 30:
		crew.advance(0.1)
	_check(comp.cell != start_cell or not comp.path.is_empty(),
		"idle daytime companion strolls lightly around reachable cabins")
	# 白天在同伴脚下放实心阻挡：自动迁到合法格。
	var blocker_id: int = grid.place_occupant(comp.cell, Vector2i.ONE, true, 1.0)
	EventBus.grid_changed.emit()
	_check(blocker_id != 0 and CrewNavigator.can_stand(grid, ops, comp.cell),
		"daytime solid placement under a companion relocates them safely")
	grid.remove_occupant(blocker_id)
	EventBus.grid_changed.emit()
	# 白天残留积水：自动协作排水。
	crew.place_companion_at(&"nitori", Vector2i(4, 8))
	crew.set_stance(CrewSystem.CrewStance.AUTO)
	g._flood.set_level_at(Vector2i(4, 8), 12.0)
	crew.advance(0.1)
	_check(comp.task_kind == CrewSystem.ACTION_BAIL,
		"daytime companion helps drain residual water")
	for _i: int in 20:
		crew.advance(0.1)
	_check(g._flood.get_level_at(Vector2i(4, 8)) < 12.0, "daytime companion actually lowers residual water")
	# 昼夜无线衔接：切换时保持真实站位，不做瞬移。
	var before_cell: Vector2i = comp.cell
	var player_cell: Vector2i = player.get_grid_cell()
	cycle.force_next_phase()
	_check(cycle.phase == GameCycle.Phase.NIGHT and player.is_active() and not player.is_day_controllable()
		and comp.cell == before_cell and player.get_grid_cell() == player_cell,
		"DAY -> NIGHT keeps real positions and switches control mode")
	cycle.force_next_phase()
	cycle.force_next_phase()
	_check(cycle.phase == GameCycle.Phase.DAY and player.is_day_controllable()
		and comp.cell == before_cell and player.get_grid_cell() == player_cell,
		"NIGHT -> SUMMARY -> DAY returns daytime control without teleport reset")


func _test_roof_and_external_mounts() -> void:
	var g: Node = _spawn_game("normal", 3141)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	_check(ops.is_roof_cell(Vector2i(4, 6)) and ops.is_roof_cell(Vector2i(7, 6)),
		"topmost closed cabins expose a walkable roof surface above their ceiling row")
	_check(CrewNavigator.can_stand(grid, ops, Vector2i(4, 6)), "roof surface is standable")
	_check(not CrewNavigator.is_reachable(grid, ops, Vector2i(5, 8), Vector2i(4, 6)),
		"roof is unreachable before a top-edge ladder exists")
	_check(ctl._try_build_ladder(Vector2i(4, 7)), "top-edge ladder built to the roof")
	_check(CrewNavigator.is_reachable(grid, ops, Vector2i(4, 8), Vector2i(4, 6)),
		"top-edge ladder unlocks the roof deck")
	_check(not CrewNavigator.can_stand(grid, ops, Vector2i(8, 6)),
		"roof horizontal bounds stop at the hull edge")
	var compartments_before: int = flood.get_compartment_count()
	var mast: BlockDefinition = ctl.definition_for(MAST)
	_check(mast != null and mast.allows_zone("roof") and mast.allows_zone("cantilever"),
		"lightning vane card moves to roof/cantilever placement zones")
	_check(mast != null and mast.placement_zone.has("roof"), "lightning vane placement_zone parsed")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(MAST)
	_check(not ctl.place_at(Vector2i(5, 8)) and g.feedback.error.text.contains("指定区域"),
		"roof-only facility is rejected indoors")
	_check(ctl.place_at(Vector2i(4, 6)), "roof facility can be built on the roof deck")
	_check(flood.get_compartment_count() == compartments_before and flood.get_compartment_at(Vector2i(4, 6)) == null,
		"roof facilities never enter the indoor compartment BFS")
	# 外挂槽随 Q 扩建自动外移。
	var pontoon: BlockDefinition = ctl.definition_for(PONTOON)
	_check(pontoon != null and pontoon.placement_zone == ["external_mount"], "pontoon placement_zone is external_mount")
	_check(ops.is_external_mount_cell(Vector2i(3, 7)) and ops.is_external_mount_cell(Vector2i(8, 7)),
		"standard external mount slots sit on both hull sides")
	var buoyancy_before: float = ops.physics.total_buoyancy
	ctl.select_block(PONTOON)
	_check(ctl.place_at(Vector2i(3, 7)) and grid.is_occupied(Vector2i(3, 7)),
		"outrigger pontoon mounts on an external hull-side slot")
	_check(ops.physics.total_buoyancy > buoyancy_before, "external pontoon keeps its buoyancy bonus")
	var mount_occ: GridModel.Occupant = grid.get_occupant_at(Vector2i(3, 7))
	var mount_id: int = mount_occ.id if mount_occ != null else 0
	_check(ctl._try_expand_deck(Vector2i(3, 8)), "Q expansion succeeds with an external mount attached")
	_check(grid.get_occupant_id_at(Vector2i(2, 7)) == mount_id and not grid.is_occupied(Vector2i(3, 7)),
		"external mount auto-shifts outward to the new hull-side slot after Q expansion")
	_check(ops.is_external_mount_cell(Vector2i(2, 7)), "external mount slot follows the expanded hull")
	var visual: Node2D = g._view._visuals.get(mount_id) as Node2D
	_check(visual != null and visual.position.is_equal_approx(Vector2(2, 7) * float(grid.cell_size)),
		"relocated external mount visual follows the new slot")
	_check(not ctl._try_build_upper_deck(Vector2i(4, 6)) or not grid.is_occupied(Vector2i(4, 6)),
		"roof mast blocks covering the roof cell with a new deck")


func _test_cantilever() -> void:
	var g: Node = _spawn_game("normal", 2718)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	var compartment_before: int = flood.get_compartment_count()
	var cells_before: int = 0
	for room: FloodSystem.Compartment in flood.get_compartments():
		cells_before += room.cells.size()
	_check(ops.get_max_cantilever_cells() == 2, "cantilever max length comes from ship_physics_config")
	_check(ops.check_build_cantilever(Vector2i(3, 8)) == M2DeckOps.OK, "left-side cantilever starts flush with the hull")
	_check(ctl._try_build_cantilever(Vector2i(3, 8)) and grid.is_cantilever(Vector2i(3, 8)),
		"first cantilever cell builds")
	_check(ctl._try_build_cantilever(Vector2i(2, 8)) and grid.is_cantilever(Vector2i(2, 8)),
		"second contiguous cantilever cell builds")
	_check(ops.check_build_cantilever(Vector2i(1, 8)) == M2DeckOps.ERR_CANTILEVER_LIMIT
		and not ctl._try_build_cantilever(Vector2i(1, 8)),
		"third contiguous cell is rejected by the configured max length")
	_check(flood.get_compartment_at(Vector2i(3, 8)) == null
		and flood.get_compartment_count() == compartment_before and cells_before > 0,
		"cantilever cells never enter indoor compartment BFS")
	_check(CrewNavigator.can_stand(grid, ops, Vector2i(3, 8))
		and CrewNavigator.is_reachable(grid, ops, Vector2i(4, 8), Vector2i(2, 8)),
		"crew can walk out onto the cantilever from the outer cabin")
	_check(g._player._speed_multiplier(Vector2i(3, 8)) == 1.0,
		"player keeps full walking speed on cantilever cells")
	g._crew.unlock_all_slots()
	_check(g._crew.recruit_companion(&"nitori"), "cantilever fixture companion recruited")
	var cantilever_comp: CrewSystem.CompanionState = g._crew.get_companion(&"nitori")
	var cantilever_floor_speed: float = float(g._crew.call("_compute_move_speed", cantilever_comp, Vector2i(4, 8)))
	var cantilever_speed: float = float(g._crew.call("_compute_move_speed", cantilever_comp, Vector2i(3, 8)))
	_check(is_equal_approx(cantilever_speed, cantilever_floor_speed),
		"companions keep full walking speed on cantilever cells")
	# 仅在 light 1×1 且 placement_zone 含 cantilever 时允许放置家具。
	var lamp := BlockCatalog._parse({
		"id": "fixture_cantilever_lamp", "display_name": "测试挑台灯", "size": [1, 1],
		"passable": true, "blocks_water": false, "weight_class": "light",
		"placement_zone": ["cantilever"], "cost": 1,
	})
	var heavy := BlockCatalog._parse({
		"id": "fixture_cantilever_heavy", "display_name": "测试挑台重物", "size": [1, 1],
		"passable": true, "blocks_water": false, "weight_class": "heavy",
		"placement_zone": ["cantilever"], "cost": 1,
	})
	var indoor := BlockCatalog._parse({
		"id": "fixture_cantilever_indoor", "display_name": "测试室内灯", "size": [1, 1],
		"passable": true, "blocks_water": false, "weight_class": "light", "cost": 1,
	})
	_check(lamp != null and heavy != null and indoor != null, "fixture cantilever cards parse")
	_check(FurnitureSpace.check(grid, ops, Vector2i(3, 8), lamp) == BuildController.OK,
		"light 1x1 cantilever-zone facility fits")
	_check(FurnitureSpace.check(grid, ops, Vector2i(3, 8), heavy) == &"cantilever_capacity",
		"heavy facility is rejected on cantilever")
	_check(FurnitureSpace.check(grid, ops, Vector2i(3, 8), indoor) == &"wrong_zone",
		"indoor-only facility is rejected on cantilever")
	# 安全拆除：只能从外往内拆，且拆前先清空家具。
	_check(ctl._try_build_cantilever(Vector2i(8, 8)), "right-side cantilever also builds")
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(not ctl._try_remove_m2(Vector2i(3, 8)), "inner cantilever cannot be removed while the outer cell remains")
	_check(grid.is_cantilever(Vector2i(3, 8)) and grid.is_cantilever(Vector2i(2, 8)),
		"blocked inner cantilever removal changes nothing")
	var scrap_before: int = g._economy.get_scrap()
	_check(ctl._try_remove_m2(Vector2i(2, 8)), "outermost cantilever cell removes successfully")
	_check(g._economy.get_scrap() > scrap_before, "cantilever removal refunds part of its cost")
	_check(not grid.is_cantilever(Vector2i(2, 8)) and grid.is_cantilever(Vector2i(3, 8)),
		"outer removal keeps the inner cell until it becomes outermost")
	_check(ctl._try_remove_m2(Vector2i(3, 8)), "inner cantilever can be removed after the outer cell")
	_check(not grid.is_cantilever(Vector2i(3, 8)), "all cantilever cells removed")
	# 家具放置与 X 统一拆除（用虚构卡，零 ID 硬编码）。
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl._catalog[lamp.id] = lamp
	g._flood._catalog[lamp.id] = lamp
	grid.block_rules[lamp.id] = lamp
	ctl.register_block_meta({"id": String(lamp.id), "cost": 1, "display_name": lamp.display_name})
	ctl.select_block(lamp.id)
	_check(ctl._try_build_cantilever(Vector2i(3, 8)), "cantilever rebuilt for furniture fixture")
	_check(ctl.place_at(Vector2i(3, 8)) and grid.is_occupied(Vector2i(3, 8)),
		"light cantilever fixture can be placed through the controller")
	_check(ctl.remove_at(Vector2i(3, 8)) and not grid.is_occupied(Vector2i(3, 8)),
		"furniture on cantilever can be removed safely")


func _test_placement_zone_schema_and_redlines() -> void:
	var default_card := BlockCatalog._parse({"id": "fixture_zone_default"})
	_check(default_card != null and default_card.placement_zone == ["indoor"] and not default_card.allows_platform_pass,
		"placement_zone defaults to indoor and allows_platform_pass defaults to false")
	_check(BlockCatalog._parse({"id": "fixture_zone_bad", "placement_zone": ["basement"]}) == null,
		"unknown placement_zone is rejected")
	var combo := BlockCatalog._parse({"id": "fixture_zone_combo", "placement_zone": ["roof", "cantilever"]})
	_check(combo != null and combo.placement_zone == ["roof", "cantilever"], "placement_zone supports combinations")
	var staging_hits: Array[String] = []
	for directory: String in ["res://core", "res://entities", "res://scenes"]:
		for path: String in _gd_files(directory):
			if FileAccess.get_file_as_string(path).contains("TouhouArk_ArtStaging"):
				staging_hits.append(path)
	_check(staging_hits.is_empty(), "runtime code never references the forbidden art staging directory")
	var water_source: String = FileAccess.get_file_as_string("res://scenes/cabin_water_fx.gd")
	_check(water_source.contains("_spawn_h_edge_pours") and water_source.contains("_downward_surface_y"),
		"accepted seam-pour water effects remain intact")


func _gd_files(directory: String) -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(directory)
	if dir == null:
		return result
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if file_name.begins_with("."):
			file_name = dir.get_next()
			continue
		var path: String = directory.path_join(file_name)
		if dir.current_is_dir():
			result.append_array(_gd_files(path))
		elif file_name.get_extension() == "gd":
			result.append(path)
		file_name = dir.get_next()
	dir.list_dir_end()
	return result
