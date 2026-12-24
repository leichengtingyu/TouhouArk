extends Node
## 第 6A 棒专项无头自检：三层作用域 + 电源修饰/配电失效 + 跳闸延时/每日自动复位 + 雷暴权重/浪涌三参数。
##
## 用法：godot --headless --path <项目目录> res://tests/test_baton6a_channels_selfcheck.tscn

var _passed: int = 0
var _failed: int = 0


class FakeVoyage:
	extends RefCounted
	var run_state: String = "running"


class FakeHost:
	extends Node
	var _flood: FloodSystem
	var _cycle: CycleStub = CycleStub.new()
	var voyage: FakeVoyage = FakeVoyage.new()


class CycleStub:
	extends RefCounted
	var phase: int = 0


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	_test_crew_reset_and_furniture_validation()
	_test_three_layer_and_bypasses()
	_test_floor_radius_condition_and_rejection()
	_test_power_bonus_and_distribution_dirty()
	_test_trip_delay_auto_reset_and_snapshot()
	_test_weather_weight_and_surge()
	_test_baton9d_flood_and_crew_limits()

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % label)


func _build_world(with_breaker: bool = true, overrides: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var grid: GridModel = GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	if with_breaker:
		ops.place_initial_breaker_box(cfg)
	for x: int in range(4, 8):
		ops.apply_build_upper_deck(1, x)
	ops.apply_build_ladder(Vector2i(4, 7))
	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, overrides)
	return {"config": cfg, "grid": grid, "ops": ops, "flood": flood}


func _add_spec(flood: FloodSystem, spec_id: StringName, mods: Array) -> void:
	flood.register_furniture_spec({"id": String(spec_id), "passive_modifiers": mods})


func _place(
	grid: GridModel,
	cell: Vector2i,
	block_type: StringName,
	traits: Array[String] = [],
	size: Vector2i = Vector2i(1, 1),
	row_step: int = 1
) -> int:
	var occupant_id: int = grid.place_occupant(
		cell, size, false, 1.0, block_type, GridModel.SLOT_FLOOR_SOLID, traits, row_step, true
	)
	EventBus.grid_changed.emit()
	return occupant_id


func _test_crew_reset_and_furniture_validation() -> void:
	print("[6A.1 家具被动 crew.reset_seconds 放行 / 优先级 / 非法拒绝]")
	var w: Dictionary = _build_world(true)
	var grid: GridModel = w["grid"] as GridModel
	var flood: FloodSystem = w["flood"] as FloodSystem

	_add_spec(flood, &"t_reset", [
		{"target": "crew", "stat_key": "reset_seconds", "scope": "ship", "op": "ADD", "value": 1.0}
	])
	_add_spec(flood, &"t_priority", [
		{"target": "crew", "stat_key": "move_speed", "scope": "ship", "op": "OVERRIDE", "value": 5.0, "priority": 0},
		{"target": "crew", "stat_key": "move_speed", "scope": "ship", "op": "OVERRIDE", "value": 9.0, "priority": 5},
	])
	_add_spec(flood, &"t_bad_priority", [
		{"target": "crew", "stat_key": "move_speed", "scope": "ship", "op": "OVERRIDE", "value": 99.0, "priority": NAN}
	])
	_add_spec(flood, &"t_bad_scope", [
		{"target": "crew", "stat_key": "move_speed", "scope": "galaxy", "op": "OVERRIDE", "value": 88.0}
	])
	_add_spec(flood, &"t_bad_combo", [
		{"target": "flood", "stat_key": "power_range_x_bonus", "scope": "compartment", "op": "ADD", "value": 77.0}
	])

	_place(grid, Vector2i(4, 8), &"t_reset")
	_place(grid, Vector2i(6, 8), &"t_priority")
	_place(grid, Vector2i(4, 6), &"t_bad_priority")
	_place(grid, Vector2i(5, 6), &"t_bad_scope")
	_place(grid, Vector2i(6, 6), &"t_bad_combo")

	var low: Vector2i = Vector2i(5, 8)
	_check("家具被动 crew.reset_seconds 放行并生效",
		is_equal_approx(flood.local_stat(low, "crew.reset_seconds", 1.0), 2.0))
	_check("家具 passive priority 高者生效",
		is_equal_approx(flood.local_stat(low, "crew.move_speed", 1.0), 9.0))
	_check("非法 priority / 未识别作用域 / 不支持键组合被拒绝",
		is_equal_approx(flood.local_stat(low, "crew.move_speed", 1.0), 9.0) \
		and is_equal_approx(flood.local_stat(low, "power_range_x_bonus", 0.0), 0.0))

	var rt: CrewTraits.RuntimeState = CrewTraits.create_runtime(&"test_crew", [])
	_check("CrewTraits.reset_seconds 默认速度下读入家具修饰",
		is_equal_approx(CrewTraits.reset_seconds(rt, low, flood, 1.0), 2.0))
	rt.work.set_modifier(&"speed_probe", &"reset", ModifierStack.Op.MULT, 1.0, -1.0)
	_check("CrewTraits.reset_seconds 除以 speed 后正常值不被误钳",
		is_equal_approx(CrewTraits.reset_seconds(rt, low, flood, 4.0), 2.5))
	rt.work.set_modifier(&"speed_probe", &"reset", ModifierStack.Op.MULT, 7.0, -1.0)
	_check("CrewTraits.reset_seconds 除以 speed 后最终下限 0.5s",
		is_equal_approx(CrewTraits.reset_seconds(rt, low, flood, 0.8), 0.5))

	flood.dispose()


func _test_three_layer_and_bypasses() -> void:
	print("[6A.2 三层 local_stat 与三条独立旁路]")
	var w: Dictionary = _build_world(true)
	var grid: GridModel = w["grid"] as GridModel
	var flood: FloodSystem = w["flood"] as FloodSystem

	_add_spec(flood, &"t_ship_speed", [
		{"target": "crew", "stat_key": "move_speed", "scope": "ship", "op": "ADD", "value": 1.0}
	])
	_add_spec(flood, &"t_floor_speed", [
		{"target": "crew", "stat_key": "move_speed", "scope": "floor", "op": "ADD", "value": 2.0}
	])
	_add_spec(flood, &"t_comp_speed", [
		{"target": "crew", "stat_key": "move_speed", "scope": "compartment", "op": "ADD", "value": 4.0}
	])
	_add_spec(flood, &"t_floor_hazard", [
		{"target": "hazard", "stat_key": "repair_seconds", "scope": "floor", "op": "ADD", "value": 5.0}
	])
	_add_spec(flood, &"t_floor_trip", [
		{"target": "flood", "stat_key": "power_trip_threshold_pct", "scope": "floor", "op": "ADD", "value": -20.0}
	])
	_add_spec(flood, &"t_floor_leak", [
		{"target": "flood", "stat_key": "leak_inflow_rate", "scope": "floor", "op": "ADD", "value": 2.0}
	])
	_add_spec(flood, &"t_floor_pump", [
		{"target": "flood", "stat_key": "pump_efficiency", "scope": "floor", "op": "MULT", "value": 0.5}
	])

	_place(grid, Vector2i(4, 8), &"t_ship_speed")
	_place(grid, Vector2i(5, 6), &"t_floor_speed")
	_place(grid, Vector2i(6, 6), &"t_comp_speed")
	_place(grid, Vector2i(4, 5), &"t_floor_hazard")
	_place(grid, Vector2i(6, 5), &"t_floor_trip")
	_place(grid, Vector2i(7, 5), &"t_floor_leak")
	_place(grid, Vector2i(5, 5), &"t_floor_pump")
	_place(grid, Vector2i(7, 6), &"pump_1x1", ["powered_pump"])
	_place(grid, Vector2i(5, 8), &"pump_1x1", ["powered_pump"])

	var low: Vector2i = Vector2i(5, 8)
	var up: Vector2i = Vector2i(5, 6)
	var up_window: Vector2i = Vector2i(5, 5)
	var upper_comp: FloodSystem.Compartment = flood.get_compartment_at(up)
	var lower_comp: FloodSystem.Compartment = flood.get_compartment_at(low)
	_check("上下层分舱存在且不同",
		upper_comp != null and lower_comp != null and upper_comp.id != lower_comp.id)
	if upper_comp == null or lower_comp == null:
		flood.dispose()
		return

	_check("local_stat 三层叠加 ship -> floor -> compartment",
		is_equal_approx(flood.local_stat(up, "crew.move_speed", 1.0), 8.0))
	_check("local_stat 下层仅 ship 层不串层",
		is_equal_approx(flood.local_stat(low, "crew.move_speed", 1.0), 2.0))
	_check("local_stat WINDOW 保留分舱解析",
		is_equal_approx(flood.local_stat(up_window, "crew.move_speed", 1.0), 8.0))
	_check("家具 floor 作用域目标非 flood 生效且不污染下层",
		is_equal_approx(flood.local_stat(up, "hazard.repair_seconds", 1.0), 6.0) \
		and is_equal_approx(flood.local_stat(low, "hazard.repair_seconds", 1.0), 1.0))

	# 旁路 1：分舱跳闸阈值
	var base_thresh: float = flood.get_effective_power_trip_threshold_pct()
	_check("跳闸阈值旁路：设备在上层叠加楼层层",
		is_equal_approx(
			flood.get_compartment_effective_power_trip_threshold_pct(upper_comp.id, Vector2i(7, 6)),
			clampf(base_thresh - 20.0, 20.0, 95.0)
		))
	_check("跳闸阈值旁路：设备在下层不叠加楼层层",
		is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(upper_comp.id, low), base_thresh))
	_check("跳闸阈值旁路：无设备格参数保持旧单参语义",
		is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(upper_comp.id), base_thresh))
	flood.set_compartment_stat_modifier(upper_comp.id, &"probe_trip", &"power_trip_threshold_pct", ModifierStack.Op.ADD, -5.0)
	_check("跳闸阈值旁路：分舱阈值栈保留并叠加楼层层",
		is_equal_approx(
			flood.get_compartment_effective_power_trip_threshold_pct(upper_comp.id, Vector2i(7, 6)),
			clampf(base_thresh - 25.0, 20.0, 95.0)
		))
	flood.remove_compartment_stat_modifiers_by_source(&"probe_trip")

	# 旁路 2：分舱漏水与净流量预测
	var base_leak: float = flood.get_effective_leak_inflow_rate()
	_check("漏水旁路：漏点在上层叠加楼层层",
		is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(upper_comp.id, up), base_leak + 2.0))
	_check("漏水旁路：漏点在下层仅全船层",
		is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(upper_comp.id, low), base_leak))
	flood.set_phase(GameCycle.Phase.NIGHT)
	flood.add_leak(up)
	# 独立实体积公式校验：Q_in_vol = VOL_PER_PCT * L_j（不经舱容折算的漏率乘区换算），N 格舱 %/s = 100*Q_in_vol/N。
	var expected_q_vol: float = FloodSystem.VOL_PER_PCT * (base_leak + 2.0)
	var expected_pct: float = 100.0 * expected_q_vol / float(upper_comp.cells.size())
	_check("实体积进水公式含楼层漏水修饰（vol/s）",
		is_equal_approx(FloodSystem.VOL_PER_PCT * flood.get_compartment_effective_leak_inflow_rate(upper_comp.id, up), expected_q_vol))
	flood.trip_source(Vector2i(7, 8))
	_check("净流量预测 get_compartment_net_rate 与实体积进水一致",
		is_equal_approx(flood.get_compartment_net_rate(upper_comp.id), expected_pct)
		and is_equal_approx(flood.get_compartment_net_vol_rate(upper_comp.id), expected_q_vol))

	# 旁路 3：泵效率
	_check("泵效率旁路：唯一生效泵所在楼层叠加修饰",
		is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(upper_comp.id), 1.5))
	_check("泵效率旁路：下层不受上层修饰",
		is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(lower_comp.id), 1.0))
	_check("泵效率旁路：显式传入泵格同结果",
		is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(upper_comp.id, Vector2i(7, 6)), 1.5))
	flood.set_compartment_stat_modifier(upper_comp.id, &"probe_pump", &"pump_efficiency", ModifierStack.Op.MULT, 0.25)
	_check("泵效率旁路：保留原分舱泵栈叠加",
		is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(upper_comp.id), minf(1.5 * 1.25, FloodSystem.MAX_PUMP_EFFICIENCY_MULT)))
	flood.remove_compartment_stat_modifiers_by_source(&"probe_pump")

	flood.dispose()


func _test_baton9d_flood_and_crew_limits() -> void:
	var w := _build_world()
	var flood: FloodSystem = w.flood
	var grid: GridModel = w.grid
	var source := Vector2i(7, 8)
	var pump := Vector2i(5, 8)
	_place(grid, pump, &"pump_1x1", ["powered_pump"])
	var room := flood.get_compartment_at(pump)
	var rt := CrewTraits.create_runtime(&"test_bounds", [])
	var source_definition: BlockDefinition = flood.get_sources()[source]
	var original_bonus := source_definition.power_trip_threshold_bonus_pct
	for upper: bool in [false, true]:
		var extreme := 1000.0 if upper else -1000.0
		source_definition.power_trip_threshold_bonus_pct = 12.0 if upper else -12.0
		for stat: StringName in [&"power_trip_threshold_pct", &"power_trip_delay_seconds",
			&"power_auto_reset_per_day", &"leak_inflow_rate", &"pump_efficiency",
			&"crew.repair_speed", &"crew.bail_speed", &"crew.move_speed"]:
			flood.set_stat_modifier(&"probe", stat, ModifierStack.Op.OVERRIDE, extreme)
		flood.set_compartment_stat_modifier(room.id, &"probe", &"leak_inflow_rate", ModifierStack.Op.OVERRIDE, extreme)
		flood.set_compartment_stat_modifier(room.id, &"probe", &"pump_efficiency", ModifierStack.Op.OVERRIDE, extreme)
		var expected_leak_min: float = flood.get_min_effective_leak_inflow_rate()
		_check("9D ship and compartment leak limit %s" % upper,
			is_equal_approx(flood.get_effective_leak_inflow_rate(), 5.0 if upper else expected_leak_min)
			and is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(room.id, pump), 5.0 if upper else expected_leak_min))
		_check("9D pump limit %s" % upper,
			is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(room.id, pump), FloodSystem.MAX_PUMP_EFFICIENCY_MULT if upper else 0.0))
		_check("9D breaker threshold, delay and quota limits %s" % upper,
			flood.get_compartment_effective_power_trip_threshold_pct(room.id, source) == (FloodSystem.MAX_POWER_TRIP_THRESHOLD_PCT if upper else 20.0)
			and flood._power_trip_delay_seconds_at(source) == (8.0 if upper else 0.0)
			and flood._get_auto_reset_quota() == (2 if upper else 0))
		var rate := 1.85 if upper else 0.25
		_check("9D repair, bail and movement limits %s" % upper,
			CrewTraits.work_rate(rt, pump, flood, &"repair", 1.0) == rate
			and CrewTraits.work_rate(rt, pump, flood, &"bail", 1.0) == rate
			and CrewTraits.move_speed(pump, flood, 220, 220) == 220 * rate)
		rt.work.set_modifier(&"probe", &"reset", ModifierStack.Op.OVERRIDE, extreme)
		var reset_limit := 3.0 if upper else 0.25
		_check("9D breaker reset speed limit %s" % upper,
			is_equal_approx(CrewTraits.reset_seconds(rt, pump, flood, 3.0), 3.0 / reset_limit))
		flood.set_stat_modifier(&"probe", &"ship.window_surge", ModifierStack.Op.OVERRIDE, extreme)
		flood.drain_all()
		flood.inject_window_surge(Vector2i(3, 7))
		_check("9D window surge limit %s" % upper,
			is_equal_approx(room.level, 30.0 if upper else 5.0))
	source_definition.power_trip_threshold_bonus_pct = original_bonus
	flood.remove_stat_modifiers_by_source(&"probe")
	flood.remove_compartment_stat_modifiers_by_source(&"probe")
	flood.set_stat_modifier(&"no_drain", &"pump_efficiency", ModifierStack.Op.OVERRIDE, 0.0)
	flood.set_phase(GameCycle.Phase.NIGHT)
	flood.set_level_at(pump, 85.0)
	flood.advance(0.1)
	_check("9D first water fault stays immediate", flood.is_power_tripped())
	_check("9D manual reset restores the pump with four seconds of grace",
		flood.hold_breaker_reset(source, 10.0) and flood.circuit_state(pump) == 4.0)
	flood.advance(3.9)
	_check("9D downstream pump stays online during the grace", not flood.is_power_tripped())
	flood.advance(0.11)
	_check("9D sustained high water trips pump after grace ends", flood.circuit_state(pump) < 0.0)
	flood.dispose()


func _test_floor_radius_condition_and_rejection() -> void:
	print("[6A.3 floor + floor_radius 与 same_floor_trait_count_gte 条件]")
	# floor_radius = 1 跨楼层扩展与去重
	var w: Dictionary = _build_world(true)
	var grid: GridModel = w["grid"] as GridModel
	var flood: FloodSystem = w["flood"] as FloodSystem
	_add_spec(flood, &"t_radius", [
		{"target": "hazard", "stat_key": "repair_seconds", "scope": "floor", "op": "ADD", "value": 7.0, "floor_radius": 1}
	])
	_place(grid, Vector2i(4, 6), &"t_radius")
	_check("floor_radius=1 从 deck1 扩散到 deck0/deck1/deck2",
		is_equal_approx(flood.local_stat(Vector2i(5, 8), "hazard.repair_seconds", 1.0), 8.0) \
		and is_equal_approx(flood.local_stat(Vector2i(5, 6), "hazard.repair_seconds", 1.0), 8.0) \
		and is_equal_approx(flood.local_stat(Vector2i(5, 4), "hazard.repair_seconds", 1.0), 8.0))
	flood.dispose()

	# same_floor_trait_count_gte：同层 2 台泵（含待机冗余泵）判定 + 非通电依赖 + 不得用跨层拼凑
	var w2: Dictionary = _build_world(true)
	var grid2: GridModel = w2["grid"] as GridModel
	var flood2: FloodSystem = w2["flood"] as FloodSystem
	_add_spec(flood2, &"t_cond", [{
		"target": "hazard",
		"stat_key": "repair_seconds",
		"scope": "floor",
		"op": "ADD",
		"value": 100.0,
		"floor_radius": 1,
		"condition": {"type": "same_floor_trait_count_gte", "trait": "powered_pump", "min": 2},
	}])
	_place(grid2, Vector2i(4, 5), &"t_cond")
	var up_floor: Vector2i = Vector2i(4, 6)
	var low_floor: Vector2i = Vector2i(5, 8)
	_check("条件未满足（0 台泵）不扩散",
		is_equal_approx(flood2.local_stat(up_floor, "hazard.repair_seconds", 1.0), 1.0) \
		and is_equal_approx(flood2.local_stat(low_floor, "hazard.repair_seconds", 1.0), 1.0))
	var pump_a: int = _place(grid2, Vector2i(4, 6), &"pump_1x1", ["powered_pump"])
	_check("仅 1 台泵条件仍未达标",
		is_equal_approx(flood2.local_stat(up_floor, "hazard.repair_seconds", 1.0), 1.0))
	var pump_b: int = _place(grid2, Vector2i(5, 6), &"pump_1x1", ["powered_pump"])
	_check("同层 2 台泵条件达成，增益扩散至目标楼层（含下层）",
		is_equal_approx(flood2.local_stat(up_floor, "hazard.repair_seconds", 1.0), 101.0) \
		and is_equal_approx(flood2.local_stat(low_floor, "hazard.repair_seconds", 1.0), 101.0))
	_check("条件统计含待机冗余泵",
		flood2.is_pump_cell_redundant(Vector2i(5, 6)))
	flood2.trip_source(Vector2i(7, 8))
	EventBus.grid_changed.emit()
	_check("断电/跳闸后仍按在位词条计数（含冗余/未通电泵）",
		flood2.is_power_tripped() \
		and not flood2.is_compartment_powered(flood2.get_compartment_at(up_floor).id) \
		and is_equal_approx(flood2.local_stat(up_floor, "hazard.repair_seconds", 1.0), 101.0))

	grid2.remove_occupant(pump_a)
	grid2.remove_occupant(pump_b)
	# 将 2 台泵移到下层：即使 floor_radius 覆盖下层，也不得用其他楼层数量拼凑实际占用层。
	_place(grid2, Vector2i(4, 8), &"pump_1x1", ["powered_pump"])
	_place(grid2, Vector2i(5, 8), &"pump_1x1", ["powered_pump"])
	_check("下层 2 台泵不得拼凑上层条件（floor_radius 不参与条件计数）",
		is_equal_approx(flood2.local_stat(up_floor, "hazard.repair_seconds", 1.0), 1.0) \
		and is_equal_approx(flood2.local_stat(low_floor, "hazard.repair_seconds", 1.0), 1.0))

	# 跨层家具按占用层各计 1 次：size 1x3 / row_step -1 从 (6,6) 占 y6,y5(deck1) 与 y4(deck2)
	var cross_id: int = _place(
		grid2, Vector2i(6, 6), &"pump_1x1", ["powered_pump"], Vector2i(1, 3), -1
	)
	_check("跨层泵实例放置成功", cross_id != GridModel.NO_OCCUPANT)
	var counts: Dictionary = flood2._floor_trait_counts("powered_pump")
	_check("跨层家具每个占用层各计 1 次且同层去重",
		int(counts.get(1, 0)) == 1 and int(counts.get(2, 0)) == 1 and int(counts.get(0, 0)) == 2)
	flood2.dispose()

	# 非法条件/作用域拒绝与 floor_radius 非负校验
	var w3: Dictionary = _build_world(true)
	var grid3: GridModel = w3["grid"] as GridModel
	var flood3: FloodSystem = w3["flood"] as FloodSystem
	_add_spec(flood3, &"t_bad_cond", [{
		"target": "hazard", "stat_key": "repair_seconds", "scope": "floor", "op": "ADD", "value": 50.0,
		"condition": {"type": "not_supported", "trait": "powered_pump", "min": 1},
	}])
	_add_spec(flood3, &"t_bad_radius", [{
		"target": "hazard", "stat_key": "repair_seconds", "scope": "floor", "op": "ADD", "value": 60.0,
		"floor_radius": -1,
	}])
	_place(grid3, Vector2i(4, 6), &"t_bad_cond")
	_place(grid3, Vector2i(5, 6), &"t_bad_radius")
	_check("非法 condition / 负 floor_radius 拒绝且不回落全船",
		is_equal_approx(flood3.local_stat(Vector2i(5, 8), "hazard.repair_seconds", 1.0), 1.0) \
		and is_equal_approx(flood3.local_stat(Vector2i(4, 6), "hazard.repair_seconds", 1.0), 1.0))
	flood3.dispose()


func _test_power_bonus_and_distribution_dirty() -> void:
	print("[6A.4 power_capacity_bonus / power_range_x_bonus 与配电脏标记]")
	# 容量 +1：三隔离分舱各 1 台泵，基础容量 2 -> 3
	var w: Dictionary = _build_world(false)
	var grid: GridModel = w["grid"] as GridModel
	var ops: M2DeckOps = w["ops"] as M2DeckOps
	var flood: FloodSystem = w["flood"] as FloodSystem
	var source: Vector2i = Vector2i(7, 8)
	_place(grid, source, &"donation_box_1x1")
	_check("隔墙建造成功",
		ops.apply_build_partition(Vector2i(5, 8)) and ops.apply_build_partition(Vector2i(6, 8)))
	var pump_cells: Array[Vector2i] = [Vector2i(4, 8), Vector2i(5, 8), Vector2i(6, 8)]
	var lower_comp_ids: Array[int] = []
	for p: Vector2i in pump_cells:
		var comp_at: FloodSystem.Compartment = flood.get_compartment_at(p)
		if comp_at != null and not lower_comp_ids.has(comp_at.id):
			lower_comp_ids.append(comp_at.id)
	_check("切出 3 个独立下层分舱", lower_comp_ids.size() == 3)
	for p: Vector2i in pump_cells:
		_place(grid, p, &"pump_1x1", ["powered_pump"])
	var all_effective: bool = true
	for p: Vector2i in pump_cells:
		if not flood.is_pump_cell_effective(p):
			all_effective = false
	_check("三台泵均为各自分舱生效泵", all_effective)
	var powered_count := func() -> int:
		var total: int = 0
		for p: Vector2i in pump_cells:
			var comp: FloodSystem.Compartment = flood.get_compartment_at(p)
			if comp != null and flood.is_compartment_powered(comp.id):
				total += 1
		return total
	_check("基础容量 2 仅供电 2 台泵", powered_count.call() == 2)
	_check("修饰器变动触发配电脏标记并自动刷新",
		flood.set_stat_modifier(&"probe_cap", &"power_capacity_bonus", ModifierStack.Op.ADD, 1.0) \
		and not flood.is_power_distribution_dirty() \
		and powered_count.call() == 3)
	flood.remove_stat_modifier(&"probe_cap", &"power_capacity_bonus")
	_check("移除容量修饰后自动失效重回容量 2", powered_count.call() == 2)
	flood.mark_power_distribution_dirty()
	_check("脏标记批量刷新一次生效",
		flood.is_power_distribution_dirty() and flood.flush_power_distribution_if_dirty() \
		and not flood.is_power_distribution_dirty())
	flood.dispose()

	# 横扩 +1：扩建到 x=11，基础 range_x=3 仅到 x=10，+1 后覆盖 x=11
	var w2: Dictionary = _build_world(false)
	var grid2: GridModel = w2["grid"] as GridModel
	var ops2: M2DeckOps = w2["ops"] as M2DeckOps
	var flood2: FloodSystem = w2["flood"] as FloodSystem
	var expanded := true
	for x: int in range(8, 12):
		if not ops2.apply_expand_deck(0, x):
			expanded = false
	_check("下层横向扩建至 x=11", expanded)
	_place(grid2, Vector2i(7, 8), &"donation_box_1x1")
	var far_pump: Vector2i = Vector2i(11, 8)
	_place(grid2, far_pump, &"pump_1x1", ["powered_pump"])
	var far_comp: FloodSystem.Compartment = flood2.get_compartment_at(far_pump)
	_check("远端点泵基础范围外无电",
		far_comp != null and not flood2.is_compartment_powered(far_comp.id))
	var source_card: BlockDefinition = (flood2.get_sources()[Vector2i(7, 8)] as BlockDefinition)
	var bounds_before: Rect2i = flood2.power_bounds(Vector2i(7, 8), source_card)
	_check("power_bounds 基础右界覆盖到 x=10（Rect2i.end=11）",
		bounds_before.position.x == 4 and bounds_before.end.x == 11 \
		and bounds_before.has_point(Vector2i(10, 8)) and not bounds_before.has_point(Vector2i(11, 8)))
	_check("power_range_x_bonus +1 自动重配电并覆盖 x=11",
		flood2.set_stat_modifier(&"probe_range", &"power_range_x_bonus", ModifierStack.Op.ADD, 1.0) \
		and flood2.is_compartment_powered(far_comp.id) \
		and flood2.power_bounds(Vector2i(7, 8), source_card).end.x == 12 \
		and flood2.power_bounds(Vector2i(7, 8), source_card).position.x == 3 \
		and flood2.power_bounds(Vector2i(7, 8), source_card).has_point(Vector2i(11, 8)))
	flood2.remove_stat_modifier(&"probe_range", &"power_range_x_bonus")
	_check("移除横扩修饰后自动失效重回无电",
		not flood2.is_compartment_powered(far_comp.id))
	flood2.set_stat_modifier(&"probe_range", &"power_range_x_bonus", ModifierStack.Op.ADD, 100.0)
	var clipped: Rect2i = flood2.power_bounds(Vector2i(7, 8), source_card)
	_check("power_bounds 极端横扩裁边到全图范围",
		clipped.position.x == grid2.get_full_bounds().position.x \
		and clipped.end.x == grid2.get_full_bounds().end.x)
	flood2.dispose()


func _test_trip_delay_auto_reset_and_snapshot() -> void:
	print("[6A.5 跳闸延时 / 每日自动复位 / 快照字段]")
	# 合法 0.5s 复位耗时不被误判回退默认 1.2s
	var w0: Dictionary = _build_world(true)
	var flood0: FloodSystem = w0["flood"] as FloodSystem
	var src0: Vector2i = Vector2i(7, 8)
	flood0.trip_source(src0)
	_check("浪涌直接故障提交", flood0.is_power_tripped())
	flood0._advance_breaker_reset(src0, 0.25, 0.5)
	_check("合法 0.5s 耗时半程未提前复位",
		flood0.circuit_state(src0) < 0.0 and is_equal_approx(flood0.get_breaker_reset_progress(), 0.5))
	flood0._advance_breaker_reset(src0, 0.25, 0.5)
	_check("合法 0.5s 耗时到期立即复位",
		flood0.circuit_state(src0) >= 0.0 and not flood0.is_power_tripped())
	flood0.dispose()

	# 跳闸延时：单步只扣一次 delta；水位回落取消不耗额度；电源移除清理
	var w1: Dictionary = _build_world(true)
	var grid1: GridModel = w1["grid"] as GridModel
	var flood1: FloodSystem = w1["flood"] as FloodSystem
	var src1: Vector2i = Vector2i(7, 8)
	flood1.set_phase(GameCycle.Phase.NIGHT)
	flood1.set_stat_modifier(&"probe_delay", &"power_trip_delay_seconds", ModifierStack.Op.ADD, 2.0)
	flood1.set_stat_modifier(&"probe_auto", &"power_auto_reset_per_day", ModifierStack.Op.ADD, 1.0)
	flood1.set_level_at(Vector2i(5, 8), 70.0)
	flood1.advance(0.5)
	_check("延时单步只扣一次 delta（两次 _check_breaker_trip 不重复扣减）",
		is_equal_approx(float(flood1._trip_delay_timers.get(src1, 0.0)), 1.5) \
		and flood1.circuit_state(src1) >= 0.0)
	flood1.advance(1.0)
	_check("延时继续递减至 0.5s 未跳闸",
		is_equal_approx(float(flood1._trip_delay_timers.get(src1, 0.0)), 0.5) \
		and flood1.circuit_state(src1) >= 0.0)
	flood1.set_level_at(Vector2i(5, 8), 50.0)
	flood1.advance(0.1)
	_check("水位回落立即清除延时且不耗自动复位额度",
		flood1._trip_delay_timers.is_empty() and flood1._auto_reset_used_today == 0 \
		and flood1.circuit_state(src1) >= 0.0 and not flood1.is_power_tripped())
	flood1.set_level_at(Vector2i(5, 8), 70.0)
	flood1.advance(0.5)
	_check("重新蓄水延时记录恢复", flood1._trip_delay_timers.has(src1))
	var breaker_id: int = GridModel.NO_OCCUPANT
	for occ: GridModel.Occupant in grid1.get_occupants_at(src1):
		breaker_id = occ.id
	grid1.remove_occupant(breaker_id)
	EventBus.grid_changed.emit()
	_check("设备移除立即清除延时且不耗自动复位额度",
		flood1._trip_delay_timers.is_empty() and flood1._auto_reset_used_today == 0)
	flood1.dispose()

	# 自动复位：双电源同一模拟步整批仅耗 1 次；overload_buffer=0 仍防同帧二次跳闸；不计船长贡献
	var w2: Dictionary = _build_world(true, {"overload_buffer_sec": 0.0})
	var grid2: GridModel = w2["grid"] as GridModel
	var flood2: FloodSystem = w2["flood"] as FloodSystem
	var src_a: Vector2i = Vector2i(7, 8)
	var src_b: Vector2i = Vector2i(4, 8)
	_place(grid2, src_b, &"donation_box_1x1")
	_check("双电源同舱就位", flood2.get_sources().size() == 2)
	flood2.set_stat_modifier(&"probe_auto", &"power_auto_reset_per_day", ModifierStack.Op.ADD, 1.0)
	flood2.set_phase(GameCycle.Phase.NIGHT)
	flood2.set_level_at(Vector2i(5, 8), 70.0)

	var toasts: Array[String] = []
	var reset_count: Array[int] = [0]
	var trip_count: Array[int] = [0]
	var on_toast := func(msg: String, _tag: StringName) -> void:
		toasts.append(msg)
	var on_reset := func() -> void:
		reset_count[0] += 1
	var on_trip := func() -> void:
		trip_count[0] += 1
	EventBus.event_toast.connect(on_toast)
	EventBus.breaker_reset.connect(on_reset)
	EventBus.breaker_tripped.connect(on_trip)

	flood2.advance(0.1)
	_check("联锁整批故障自动复位仅耗 1 次额度",
		flood2._auto_reset_used_today == 1)
	_check("自动复位后双电源均未跳闸",
		flood2.circuit_state(src_a) >= 0.0 and flood2.circuit_state(src_b) >= 0.0 \
		and not flood2.is_power_tripped())
	_check("overload_buffer=0 时同帧保护集合阻止二次跳闸",
		trip_count[0] == 0 and reset_count[0] == 1)
	_check("自动复位发出轻提示",
		toasts.size() == 1 and toasts[0].contains("自动复位"))
	_check("最近一次复位标记为自动",
		flood2.was_last_breaker_reset_auto() \
		and flood2._auto_reset_step_guard.has(src_a) and flood2._auto_reset_step_guard.has(src_b))

	var fake_host: FakeHost = FakeHost.new()
	fake_host._flood = flood2
	fake_host._cycle.phase = GameCycle.Phase.NIGHT
	var night_feedback: Node = preload("res://scenes/night_feedback.gd").new()
	night_feedback.set("host", fake_host)
	night_feedback.set("resets", 0)
	night_feedback.call("_reset")
	_check("自动复位不计入船长复电贡献（night_feedback resets 不增）",
		int(night_feedback.get("resets")) == 0)

	flood2.advance(0.05)
	_check("额度耗尽后正常跳闸且额度不再扣减",
		flood2.is_power_tripped() and trip_count[0] == 1 and flood2._auto_reset_used_today == 1)
	flood2._reset_breaker(src_a)
	night_feedback.call("_reset")
	_check("手动/黎明复位仍计入船长复电贡献且标记为非自动",
		not flood2.was_last_breaker_reset_auto() and int(night_feedback.get("resets")) == 1)

	EventBus.event_toast.disconnect(on_toast)
	EventBus.breaker_reset.disconnect(on_reset)
	EventBus.breaker_tripped.disconnect(on_trip)
	night_feedback.free()
	fake_host.free()
	flood2.dispose()

	# 快照字段兼前向兼容 / 读档不清零自动复位计数 / 真实进入新 DAY 才清零
	var w3: Dictionary = _build_world(true)
	var flood3: FloodSystem = w3["flood"] as FloodSystem
	var src3: Vector2i = Vector2i(7, 8)
	flood3.set_stat_modifier(&"probe_delay", &"power_trip_delay_seconds", ModifierStack.Op.ADD, 2.0)
	flood3.set_phase(GameCycle.Phase.NIGHT)
	flood3.set_level_at(Vector2i(5, 8), 70.0)
	flood3.advance(0.5)
	flood3._auto_reset_used_today = 2
	var snap: Dictionary = flood3.export_snapshot()
	_check("快照导出 auto_reset_used_today 字段",
		int(snap.get("auto_reset_used_today", -1)) == 2)
	var timers_raw: Variant = snap.get("trip_delay_timers", null)
	_check("快照 trip_delay_timers 为 JSON 数组对象",
		timers_raw is Array and (timers_raw as Array).size() == 1)
	var timer_entry: Dictionary = {}
	if timers_raw is Array and (timers_raw as Array).size() == 1:
		timer_entry = (timers_raw as Array)[0] as Dictionary
	_check("延时快照条目为 x/y/sec 且非 Vector2i 键",
		not timer_entry.is_empty() and int(timer_entry.get("x", -1)) == 7 \
		and int(timer_entry.get("y", -1)) == 8 \
		and is_equal_approx(float(timer_entry.get("sec", 0.0)), 1.5) \
		and not timer_entry.has(Vector2i(7, 8)))
	flood3._auto_reset_used_today = 0
	flood3._trip_delay_timers.clear()
	flood3.set_level_at(Vector2i(5, 8), 0.0)
	flood3.restore_snapshot(snap)
	_check("读档恢复不清零 auto_reset_used_today",
		flood3._auto_reset_used_today == 2)
	_check("读档恢复 trip_delay_timers 字典键",
		flood3._trip_delay_timers.has(src3) \
		and is_equal_approx(float(flood3._trip_delay_timers.get(src3, 0.0)), 1.5))
	flood3._auto_reset_used_today = 2
	flood3.restore_phase(GameCycle.Phase.DAY, [])
	_check("restore_phase 不清零自动复位计数", flood3._auto_reset_used_today == 2)
	flood3.set_phase(GameCycle.Phase.NIGHT)
	_check("进入 NIGHT 不清零自动复位计数", flood3._auto_reset_used_today == 2)
	flood3.set_phase(GameCycle.Phase.DAY)
	_check("真实进入新 Phase.DAY 清零自动复位计数", flood3._auto_reset_used_today == 0)

	var legacy: Dictionary = snap.duplicate(true)
	legacy.erase("auto_reset_used_today")
	legacy.erase("trip_delay_timers")
	flood3.restore_snapshot(legacy)
	_check("旧版快照缺省 auto_reset_used_today=0 且 timers 为空",
		flood3._auto_reset_used_today == 0 and flood3._trip_delay_timers.is_empty())
	flood3.dispose()


func _test_weather_weight_and_surge() -> void:
	print("[6A.6 雷暴 weight_stat_key 与浪涌三参数/概率]")
	var real_reg: WeatherCardRegistry = WeatherCardRegistry.new()
	real_reg.load_from_file()
	_check("正式雷暴卡声明 weight_stat_key",
		str(real_reg.get_card(&"thunderstorm").get("weight_stat_key", "")) == "weather_thunderstorm_weight_mult")

	var reg: WeatherCardRegistry = WeatherCardRegistry.new()
	var loaded: bool = reg.load_from_array([
		{"id": "calm", "name": "平静", "short_tag": "静", "description": "无", "min_day": 1, "weight": 1, "ui_color": "#336699", "chips": []},
		{"id": "storm", "name": "雷暴", "short_tag": "雷", "description": "雷暴", "min_day": 1, "weight": 1, "ui_color": "#663399", "weight_stat_key": "weather_thunderstorm_weight_mult", "chips": []},
	])
	_check("权重测试卡带加载并透传 weight_stat_key",
		loaded and str(reg.get_card(&"storm").get("weight_stat_key", "")) == "weather_thunderstorm_weight_mult")

	var ww: Dictionary = _build_world(true)
	var flood_w: FloodSystem = ww["flood"] as FloodSystem
	var ws: WeatherSystem = WeatherSystem.new()
	_check("WeatherSystem setup", ws.setup(flood_w, null, reg, 12345))
	flood_w.set_stat_modifier(&"probe_weight", &"weather_thunderstorm_weight_mult", ModifierStack.Op.MULT, 99.0)
	var storm_high: int = 0
	for s: int in range(30):
		ws.set_run_seed(5000 + s)
		var card: Dictionary = ws.draw_forecast(1)
		if str(card.get("id", "")) == "storm":
			storm_high += 1
	_check("weight_stat_key 放大后雷暴高概率抽中", storm_high >= 25)
	flood_w.set_stat_modifier(&"probe_weight", &"weather_thunderstorm_weight_mult", ModifierStack.Op.MULT, -0.99)
	var storm_low: int = 0
	for s: int in range(30):
		ws.set_run_seed(6000 + s)
		var card: Dictionary = ws.draw_forecast(1)
		if str(card.get("id", "")) == "storm":
			storm_low += 1
	_check("weight_stat_key 缩小时雷暴低概率抽中", storm_low <= 5)
	flood_w.set_stat_modifier(&"probe_weight", &"weather_thunderstorm_weight_mult", ModifierStack.Op.MULT, -1.0)
	var only_calm: bool = true
	for s: int in range(20):
		ws.set_run_seed(7000 + s)
		var card: Dictionary = ws.draw_forecast(1)
		if str(card.get("id", "")) != "calm":
			only_calm = false
	_check("weight_stat_key 修正为 0 时过滤候选", only_calm)

	var zero_reg: WeatherCardRegistry = WeatherCardRegistry.new()
	zero_reg.load_from_array([
		{"id": "calm", "name": "平静", "short_tag": "静", "description": "无", "min_day": 1, "weight": 1, "ui_color": "#336699", "weight_stat_key": "weather_thunderstorm_weight_mult", "chips": []},
		{"id": "storm", "name": "雷暴", "short_tag": "雷", "description": "雷暴", "min_day": 1, "weight": 1, "ui_color": "#663399", "weight_stat_key": "weather_thunderstorm_weight_mult", "chips": []},
	])
	var ws_zero: WeatherSystem = WeatherSystem.new()
	ws_zero.setup(flood_w, null, zero_reg, 42)
	var empty_forecast: Dictionary = ws_zero.draw_forecast(1)
	_check("全部候选权重归零时优雅返回空预告",
		empty_forecast.is_empty() and ws_zero.get_forecast_card_id() == &"")
	ws_zero.dispose()
	ws.dispose()
	flood_w.dispose()

	# 浪涌：target_zone=top_deck 优先排序，上层无电源时仍命中下层
	var w0: Dictionary = _build_world(true)
	var grid0: GridModel = w0["grid"] as GridModel
	var flood0: FloodSystem = w0["flood"] as FloodSystem
	_place(grid0, Vector2i(4, 6), &"donation_box_1x1")
	var weather0: WeatherSystem = WeatherSystem.new()
	weather0.setup(flood0, null, reg, 999)
	_check("上/下层电源坐标楼层索引正确",
		flood0.get_sources().size() == 2 and flood0.get_cell_deck_index(Vector2i(4, 6)) == 1 \
		and flood0.get_cell_deck_index(Vector2i(7, 8)) == 0)
	var hit_top: bool = weather0.trigger_power_surge(1, "top_deck", 0.0)
	_check("target_zone top_deck 优先命中上层电源",
		hit_top and flood0.circuit_state(Vector2i(4, 6)) < 0.0 \
		and is_equal_approx(flood0.circuit_state(Vector2i(7, 8)), 0.0))
	weather0.dispose()
	flood0.dispose()

	var w1: Dictionary = _build_world(true)
	var flood1: FloodSystem = w1["flood"] as FloodSystem
	var weather1: WeatherSystem = WeatherSystem.new()
	weather1.setup(flood1, null, reg, 1001)
	var hit_fallback: bool = weather1.trigger_power_surge(1, "top_deck", 0.0)
	_check("上层无电源时 top_deck 仍命中下层电源（不硬过滤最高层）",
		hit_fallback and flood1.circuit_state(Vector2i(7, 8)) < 0.0)
	weather1.dispose()
	flood1.dispose()

	# min_water_pct 过滤：上舱水位不足，即使 top_deck 也只命中下层
	var w2: Dictionary = _build_world(true)
	var grid2: GridModel = w2["grid"] as GridModel
	var flood2: FloodSystem = w2["flood"] as FloodSystem
	_place(grid2, Vector2i(4, 6), &"donation_box_1x1")
	flood2.set_level_at(Vector2i(5, 8), 60.0)
	flood2.set_level_at(Vector2i(5, 6), 10.0)
	var weather2: WeatherSystem = WeatherSystem.new()
	weather2.setup(flood2, null, reg, 1002)
	var hit_water: bool = weather2.trigger_power_surge(1, "top_deck", 50.0)
	_check("min_water_pct 过滤后命中下层电源",
		hit_water and flood2.circuit_state(Vector2i(7, 8)) < 0.0 \
		and is_equal_approx(flood2.circuit_state(Vector2i(4, 6)), 0.0))
	weather2.dispose()
	flood2.dispose()

	# power_surge_trip_chance = 0 / 1 不耗 RNG；0<p<1 掷骰拦截
	var w3: Dictionary = _build_world(true)
	var flood3: FloodSystem = w3["flood"] as FloodSystem
	var weather3: WeatherSystem = WeatherSystem.new()
	weather3.setup(flood3, null, reg, 321)
	flood3.set_stat_modifier(&"probe_chance", &"power_surge_trip_chance", ModifierStack.Op.OVERRIDE, 0.0)
	var rng_before0: int = weather3.get_weather_rng().state
	var hit0: bool = weather3.trigger_power_surge(1, "any", 0.0)
	var rng_after0: int = weather3.get_weather_rng().state
	_check("chance=0 直接未命中且不耗 _weather_rng",
		not hit0 and flood3.circuit_state(Vector2i(7, 8)) >= 0.0 and rng_before0 == rng_after0)
	flood3.set_stat_modifier(&"probe_chance", &"power_surge_trip_chance", ModifierStack.Op.OVERRIDE, 1.0)
	var rng_before1: int = weather3.get_weather_rng().state
	var hit1: bool = weather3.trigger_power_surge(1, "any", 0.0)
	var rng_after1: int = weather3.get_weather_rng().state
	_check("chance=1 直接命中且不耗 _weather_rng",
		hit1 and flood3.circuit_state(Vector2i(7, 8)) < 0.0 and rng_before1 == rng_after1)
	weather3.dispose()
	flood3.dispose()

	var w4: Dictionary = _build_world(true)
	var flood4: FloodSystem = w4["flood"] as FloodSystem
	var weather4: WeatherSystem = WeatherSystem.new()
	weather4.setup(flood4, null, reg, 2027)
	flood4.set_stat_modifier(&"probe_chance", &"power_surge_trip_chance", ModifierStack.Op.OVERRIDE, 0.5)
	var rng_before_p: int = weather4.get_weather_rng().state
	var probe_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	probe_rng.state = rng_before_p
	var expected_hit: bool = probe_rng.randf_range(0.0, 1.0) < 0.5
	var hit_p: bool = weather4.trigger_power_surge(1, "any", 0.0)
	var rng_after_p: int = weather4.get_weather_rng().state
	_check("0<p<1 按 _weather_rng 掷骰并拦截未命中",
		hit_p == expected_hit and rng_after_p != rng_before_p \
		and ((flood4.circuit_state(Vector2i(7, 8)) < 0.0) == expected_hit))
	weather4.dispose()
	flood4.dispose()

	# 未命中不补抽：top_deck 第 1 目标 chance=0 时不得顺延下层
	var w5: Dictionary = _build_world(true)
	var grid5: GridModel = w5["grid"] as GridModel
	var flood5: FloodSystem = w5["flood"] as FloodSystem
	_place(grid5, Vector2i(4, 6), &"donation_box_1x1")
	flood5.set_stat_modifier(&"probe_chance_ship", &"power_surge_trip_chance", ModifierStack.Op.OVERRIDE, 0.0)
	flood5.set_stat_modifier(&"probe_chance_lower", StringName("power_surge_trip_chance@deck:0"), ModifierStack.Op.OVERRIDE, 1.0)
	var weather5: WeatherSystem = WeatherSystem.new()
	weather5.setup(flood5, null, reg, 888)
	_check("三层 local_stat 对 surge chance 生效",
		is_equal_approx(flood5.local_stat(Vector2i(7, 8), "power_surge_trip_chance", 1.0), 1.0) \
		and is_equal_approx(flood5.local_stat(Vector2i(4, 6), "power_surge_trip_chance", 1.0), 0.0))
	var miss_no_redraw: bool = weather5.trigger_power_surge(1, "top_deck", 0.0)
	_check("顶层 miss 不补抽下层（target_count=1）",
		not miss_no_redraw and flood5.circuit_state(Vector2i(4, 6)) >= 0.0 \
		and is_equal_approx(flood5.circuit_state(Vector2i(7, 8)), 0.0))
	var hit_second: bool = weather5.trigger_power_surge(2, "top_deck", 0.0)
	_check("target_count=2 抽取顶层 miss 后正常命中下层",
		hit_second and flood5.circuit_state(Vector2i(7, 8)) < 0.0 \
		and is_equal_approx(flood5.circuit_state(Vector2i(4, 6)), 0.0))
	weather5.dispose()
	flood5.dispose()

	# 周期芯片参数透传 _execute_periodic_chip
	var w6: Dictionary = _build_world(true)
	var flood6: FloodSystem = w6["flood"] as FloodSystem
	var weather6: WeatherSystem = WeatherSystem.new()
	weather6.setup(flood6, null, reg, 123)
	weather6._execute_periodic_chip(
		WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE,
		{"target_count": 1, "target_zone": "top_deck", "min_water_pct": 0.0}
	)
	_check("periodic_power_surge 芯片透传 target_zone 命中下层",
		flood6.circuit_state(Vector2i(7, 8)) < 0.0)
	weather6.dispose()
	flood6.dispose()