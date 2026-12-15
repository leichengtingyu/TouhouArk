extends Node

const SaveManager = preload("res://core/save_manager.gd")
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_custom()
	var g := preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g)
	var ops: M2DeckOps = g._ops
	var p := ops.physics
	var flood: FloodSystem = g._flood
	var controller: BuildController = g._controller
	g._economy.add_scrap(1000, ScrapEconomy.REASON_EVENT)
	controller.set_mode(BuildController.BuildMode.EXPAND_DECK)
	check(ops.get_deck_column_range() == Vector2i(1, 30) and ops.get_decks().size() == 4, "playable canvas")
	for x in range(8, 12):
		check(controller._try_expand_deck(Vector2i(x, 8)), "safe expansion")
	check(p.width == 8 and p.excess == 0 and p.wave == 1 and ops.get_cost_expand(3) == 12, "safe and left quote")
	check(is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(flood.get_compartment_at(Vector2i(4, 8)).id), flood.get_effective_leak_inflow_rate()), "no safe wave")
	var tip := Vector2i(12, 8)
	controller._update_preview_at_cell(tip)
	var label: Label = g._hud.get_node("ShipReadout")
	check(controller.get_preview_state(tip).cost == 12 and label.text.contains("12 废料"), "live quote")
	var before: int = g._economy.get_scrap()
	check(controller._try_expand_deck(tip) and g._economy.get_scrap() == before - 12, "charged quote")
	check(ops.get_removal_info(tip).refund == 9 and ops.get_cost_expand(13) == 14, "paid basis refund and second step")
	check(is_equal_approx(p.wave, 1.15), "first wave")
	check(controller._try_remove_m2(tip) and g._economy.get_scrap() == before - 3, "refund credited")
	check(p.wave == 1 and controller._try_expand_deck(tip), "wave cleared and restored")
	var expanded := true
	for x in range(3, 0, -1):
		expanded = ops.apply_expand_deck(0, x) and expanded
	for x in range(13, 31):
		expanded = ops.apply_expand_deck(0, x) and expanded
	check(expanded and not ops.apply_expand_deck(0, 31) and not ops.apply_expand_deck(0, 0), "both horizontal limits")
	for i in range(1, 4):
		check(ops.apply_build_upper_deck(i, 4) and ops.apply_build_ladder(Vector2i(4, ops.get_decks()[i-1].window_row)), "tier %d" % i)
	check(not ops.apply_build_upper_deck(4, 4), "fifth blocked")
	# Scope the wave factor with a historical compartment fixture.
	for x in [10, 20]:
		check(ops.apply_build_partition(Vector2i(x, 8)), "room divider %d" % x)
	check(g._grid.bulkheads.size() == 2, "three rooms")
	EventBus.grid_changed.emit()
	check(p.width == 30 and p.height == 4 and p.excess == 22 and is_equal_approx(p.wave, 1.6), "full hull cap")
	var cam: CameraRig = g._camera
	cam.pan_by_world_delta(Vector2(-10000, 0))
	check(cam.get_desired_position().x < g._grid.cell_to_world_center(Vector2i(1, 8)).x, "pan left")
	cam.pan_by_world_delta(Vector2(20000, 0))
	check(cam.get_desired_position().x > g._grid.cell_to_world_center(Vector2i(30, 8)).x, "pan right")
	for x in [1, 15, 30]:
		var id := flood.get_compartment_at(Vector2i(x, 8)).id
		var factor := 1.0 if x == 15 else 1.6
		check(is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(id), factor * flood.get_effective_leak_inflow_rate()), "wave scope %d" % x)
		flood.set_level_at(Vector2i(x, 8), 48)
	check(p.tier.id == "heavy" and label.text.contains("重载"), "wide heavy")
	g.debug_panel.show()
	g.debug_panel._process(0)
	check(g.debug_panel._voyage_info.text.contains("30×4") and g.debug_panel._voyage_info.text.contains("重载"), "F1")
	var path := OS.get_temp_dir().path_join("physics-%d.json" % OS.get_process_id())
	var slot := SaveManager.new(path)
	var expected := _readings(g)
	check(slot.write(g.export_state()) == OK, "write")
	flood.drain_all()
	check(p.tier.id == "normal", "drain")
	var saved := slot.read()
	check(saved.error == OK and g.import_state(saved.state), "read")
	check(expected == _readings(g), "derived stats round trip")
	DirAccess.remove_absolute(path)
	_fill_upper(g)
	_legacy(g)
	g.free()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


func _readings(g: Node) -> Array:
	var p: ShipPhysics = g._ops.physics
	var f: FloodSystem = g._flood
	var cell := Vector2i(1, 8)
	return [p.width, p.height, p.excess, p.total_weight, p.total_buoyancy, p.load_ratio, p.tier.id,
		f.get_compartment_effective_leak_inflow_rate(f.get_compartment_at(cell).id),
		f.local_stat(cell, "crew.move_speed", 1), g._hazards.repair_seconds_at(cell)]


func _custom() -> void:
	var cfg := ConfigLoader.load_dict("res://data/m2_config.json")
	var rules := ConfigLoader.load_dict(ShipPhysics.PATH)
	rules.span_stress.merge({"safe_span_width": 3, "extra_scrap_per_cell": 7, "first_outer_wave_mult": 1.21}, true)
	rules.canvas = {"max_width": 11, "max_height": 2}
	var d: Dictionary = rules.buoyancy_draft
	d.base_buoyancy_per_hull_cell = 10 # 独立注入，保持边界样本的 40 浮力。
	d.tiers[1].min_ratio = lerpf(d.dry_ratio_min, d.dry_ratio_limit, 1.0 / 3.0)
	d.tiers[2].min_ratio = lerpf(d.tiers[1].min_ratio, d.full_flood_ratio, 0.24)
	d.tiers[2].move_speed = 0.51
	d.block_weights.ballast = 10
	ShipPhysics.configure(cfg, rules)
	var grid := GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops := M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	check(ops.get_deck_column_range().y == 11 and ops.get_decks().size() == 2, "injected bounds")
	check(ops.get_cost_expand(8) == 24 and ops.get_cost_upper(1, 4) == 12, "per deck stress")
	check(ops.apply_build_upper_deck(1, 4) and ops.apply_build_ladder(Vector2i(4, 7)), "upper room")
	var f := FloodSystem.new()
	f.setup(grid, ops)
	var p := ops.physics
	var low := Vector2i(5, 8)
	var high := Vector2i(4, 6)
	check(p.total_weight == 10 and p.total_buoyancy == 40 and p.tier.id == "normal", "dry")
	check(is_equal_approx(p.wave, 1.21), "injected wave")
	var ballast := grid.place_occupant(low, Vector2i.ONE, false, 1, &"ballast")
	EventBus.grid_changed.emit()
	check(is_equal_approx(p.load_ratio, d.tiers[1].min_ratio) and p.tier.id == "heavy", "heavy inclusive")
	for i in [1, 2]:
		if i == 2:
			f.set_level_at(low, 30)
			check(is_equal_approx(p.load_ratio, d.tiers[2].min_ratio) and p.tier.id == "deep", "deep inclusive")
		var t: Dictionary = d.tiers[i]
		var rate := f.get_compartment_effective_leak_inflow_rate(f.get_compartment_at(low).id)
		check(is_equal_approx(rate / f.get_effective_leak_inflow_rate(), t.inflow + p.wave - 1), "combined inflow")
		check(is_equal_approx(f.local_stat(low, "crew.move_speed", 1), t.move_speed), "bottom speed")
		check(is_equal_approx(f.local_stat(low, "hazard.repair_seconds", 1), t.repair_seconds), "bottom repair")
		check(f.local_stat(high, "crew.move_speed", 1) == 1 and f.local_stat(high, "hazard.repair_seconds", 1) == 1, "upper unaffected")
	f.drain_all()
	check(p.tier.id == "heavy", "drain to dry ballast")
	grid.remove_occupant(ballast)
	EventBus.grid_changed.emit()
	check(p.tier.id == "normal" and f.local_stat(low, "crew.move_speed", 1) == 1, "source removed")
	f.dispose()


func _fill_upper(g: Node) -> void:
	var ops: M2DeckOps = g._ops
	var c: BuildController = g._controller
	c.set_mode(BuildController.BuildMode.BUILD_UPPER)
	var filled := true
	for i in range(1, 4):
		for x in range(3, 0, -1):
			filled = ops.apply_build_upper_deck(i, x) and filled
		for x in range(5, 31):
			if i == 1 and x == 9:
				var cell := Vector2i(x, ops.get_decks()[i].floor_row)
				var before: int = g._economy.get_scrap()
				check(c.get_preview_state(cell).cost == 14, "upper quote")
				check(c._try_build_upper_deck(cell) and g._economy.get_scrap() == before - 14, "upper debit")
			else:
				filled = ops.apply_build_upper_deck(i, x) and filled
	EventBus.grid_changed.emit()
	check(filled and ops.get_total_deck_columns() == 120, "all 120 columns")
	check(not ops.apply_build_upper_deck(3, 31), "upper width blocked")


func _legacy(g: Node) -> void:
	var cfg := ConfigLoader.load_dict("res://data/m2_config.json")
	var grid := GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops := M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	for i in range(1, 5):
		ops.apply_build_upper_deck(i, 4)
		ops.apply_build_ladder(Vector2i(4, ops.get_decks()[i-1].window_row))
	var state: Dictionary = g.export_state()
	state.ship.grid = grid.export_snapshot()
	state.ship.deck_ops = ops.export_snapshot()
	state.ship.flood.compartments = []
	check(g.import_state(state), "legacy restore")
	check(g._ops.physics.height == 5 and g._flood.get_compartment_at(Vector2i(4, 0)) != null, "legacy fifth retained")
	check(g._view._cell_positions.has(Vector2i(4, -1)), "legacy fifth upper row rendered")
	check(not g._ops.apply_build_upper_deck(4, 5) and g._ops.get_deck_column_range().y == 30, "legacy upgrade")
