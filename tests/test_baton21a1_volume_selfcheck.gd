extends Node
## 《TouhouArk》v0.2 第 21 棒 21a-1 实体积进排水专项自检（V01–V20 + 边界/AI/文案契约）。
## 用法：godot --headless --path <项目目录> res://tests/test_baton21a1_volume_selfcheck.tscn

const TOL: float = 0.0005

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + label)


func _run() -> void:
	await get_tree().process_frame
	_test_v01_to_v04_waterways()
	_test_v05_v06_pumps()
	_test_v07_v10_bail_and_limits()
	_test_v11_v14_conservation_basin_steady_mix()
	_test_v15_v17_dawn_capsize_snapshot()
	_test_v19_narrow_column_window()
	_test_v20_ledger_closure()
	await _test_v18_and_sandbox_ai_and_ui()
	_test_21a1b_extras()
	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# —————————————————————— 夹具 ——————————————————————

func _make_world(target_bottom_cols: int, overrides: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var grid: GridModel = GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	ops.place_initial_breaker_box(cfg)
	var guard := 0
	while ops.get_built_columns(0).size() < target_bottom_cols and guard < 60:
		guard += 1
		var progressed := false
		for x: int in range(1, grid.width - 1):
			if ops.check_expand_deck(0, x) == M2DeckOps.OK:
				ops.apply_expand_deck(0, x, false)
				progressed = true
				break
		if not progressed:
			break
	var flood := FloodSystem.new()
	flood.setup(grid, ops, overrides)
	flood.set_phase(GameCycle.Phase.NIGHT)
	return {"grid": grid, "ops": ops, "flood": flood, "cfg": cfg}


func _close_world(w: Dictionary) -> void:
	var flood: FloodSystem = w.get("flood") as FloodSystem
	if flood != null:
		flood.dispose()
	w.clear()


func _partition(world_grid: GridModel, ops: M2DeckOps, seam: Vector2i) -> void:
	ops.apply_build_partition(seam, true)


func _find_comp_by_width(flood: FloodSystem, cols: int) -> FloodSystem.Compartment:
	for comp: FloodSystem.Compartment in flood.get_compartments():
		if comp.cells.size() == cols * 2:
			return comp
	return null


func _comp_vol(comp: FloodSystem.Compartment) -> float:
	if comp == null:
		return 0.0
	return float(comp.volume())


func _window_cell_for(flood: FloodSystem, grid: GridModel, comp: FloodSystem.Compartment) -> Vector2i:
	var min_x := 999999
	var max_x := -999999
	for c: Vector2i in comp.cells:
		min_x = mini(min_x, c.x)
		max_x = maxi(max_x, c.x)
	for row_y: int in [comp.min_row, comp.min_row + 1]:
		for probe: Vector2i in [Vector2i(min_x - 1, row_y), Vector2i(max_x + 1, row_y), Vector2i(min_x, row_y), Vector2i(max_x, row_y)]:
			if grid.is_in_bounds(probe) and flood._resolve_window_compartment(probe) == comp:
				return probe
	return Vector2i(-1, -1)


func _place_pump(world: Dictionary, comp_id: int, twin: bool, ordinal: int = 0) -> Vector2i:
	var flood: FloodSystem = world["flood"]
	var grid: GridModel = world["grid"]
	var comp: FloodSystem.Compartment = flood.get_compartment_by_id(comp_id)
	var foots: Array[Vector2i] = []
	for c: Vector2i in comp.cells:
		if grid.floor_cell(c) == c:
			foots.append(c)
	foots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	var size := Vector2i(2, 1) if twin else Vector2i.ONE
	var bid: StringName = &"kappa_twin_turbopump_2x1" if twin else &"pump_1x1"
	var placed_origin := Vector2i(-1, -1)
	var tried := 0
	for c: Vector2i in foots:
		if tried < ordinal:
			tried += 1
			continue
		var ok_space := true
		for dx: int in range(size.x):
			var p := Vector2i(c.x + dx, c.y)
			if not comp.cells.has(p) or grid.get_occupant_id_at(p) != GridModel.NO_OCCUPANT:
				ok_space = false
				break
		if not ok_space:
			continue
		if grid.place_occupant(c, size, false, 1.0, bid, GridModel.SLOT_FLOOR_SOLID, ["powered_pump"]) != GridModel.NO_OCCUPANT:
			placed_origin = c
			break
	# 若供电不足，在同舱泵附近补 1 座基础配电箱保障覆盖
	flood.rebuild_topology()
	if placed_origin.x >= 0 and flood.get_compartment_effective_pump_drain_rate(comp_id) <= 0.0:
		for sc: Vector2i in foots:
			if absi(sc.x - placed_origin.x) <= 2 and grid.get_occupant_id_at(sc) == GridModel.NO_OCCUPANT:
				grid.place_occupant(sc, Vector2i.ONE, false, 1.0, &"donation_box_1x1", GridModel.SLOT_FLOOR_SOLID, [])
				break
	flood.rebuild_topology()
	return placed_origin


# —————————————————————— V01–V04 进水四路（7 列舱 N=14） ——————————————————————

func _test_v01_to_v04_waterways() -> void:
	# V01 7 列舱单洞持续进水
	var w := _make_world(7)
	var flood: FloodSystem = w["flood"]
	var comp: FloodSystem.Compartment = flood.get_compartments()[0]
	var cell: Vector2i = comp.cells[0]
	var v0 := _comp_vol(comp)
	flood.add_leak(cell)
	flood.advance(1.0)
	var dv := _comp_vol(comp) - v0
	_check("V01 7 列舱(N=14,cf=N/8=1.75)单洞 Q=0.20 vol/s", comp.cells.size() == 14
		and is_equal_approx(comp.capacity_factor, 1.75) and absf(dv - 0.20) <= TOL)
	_close_world(w)

	# V02 破洞生成瞬涌 0.32 vol（常世）与仅限 leak 类型守卫
	w = _make_world(7)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	cell = comp.cells[0]
	v0 = _comp_vol(comp)
	var ok_leak: bool = flood.inject_leak_spawn_surge(cell, &"leak")
	var ok_win_kind: bool = flood.inject_leak_spawn_surge(cell, &"window_threat")
	var surge_dv := _comp_vol(comp) - v0
	_check("V02 单洞生成瞬涌 ΔV=0.32 vol 且非 leak 拒绝", ok_leak and not ok_win_kind and absf(surge_dv - 0.32) <= TOL)
	# 怒海 1.45 倍漏率修饰 -> m_s=1.45 -> 0.32*1.45 = 0.464 vol
	var b_leak: float = flood.get_value("hole_leak_rate")
	flood.set_stat_modifier(&"diff_leak_probe", FloodSystem.STAT_LEAK_INFLOW_RATE, ModifierStack.Op.MULT, 0.45)
	var eff_l: float = flood.get_compartment_effective_leak_inflow_rate(comp.id, cell)
	var v1 := _comp_vol(comp)
	flood.inject_leak_spawn_surge(cell, &"leak")
	var surge_lunatic_dv := _comp_vol(comp) - v1
	var expected_ratio: float = clampf(eff_l / maxf(b_leak, 0.01), 0.55, 5.0 / b_leak)
	_check("V02b 难度漏率乘区下瞬涌 0.08*4*m_s（×1.45 得 0.464 vol）", absf(eff_l - 3.625) <= TOL
		and absf(surge_lunatic_dv - 0.32 * expected_ratio) <= TOL and absf(surge_lunatic_dv - 0.464) <= TOL)
	_close_world(w)

	# V03 破窗瞬灌 1.6 vol（区间 [0.4, 2.4]）
	w = _make_world(7)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	var w_cell := _window_cell_for(flood, w["grid"], comp)
	v0 = _comp_vol(comp)
	var blocked_by_crate: bool = flood.inject_window_surge(w_cell)
	var win_dv := _comp_vol(comp) - v0
	_check("V03 破窗瞬灌 ΔV=0.08*S_j（基础 S=20 → 1.60 vol）", w_cell.x >= 0 and not blocked_by_crate and absf(win_dv - 1.60) <= TOL)
	_close_world(w)

	# V04 雷暴露天渗水：21a-2 按独立露天列计雨，7 列露天舱 Q=0.08*(7/4)=0.14 格/秒，白昼/遮挡归零
	w = _make_world(7)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	flood.set_exposed_roof_inflow(&"rain_test", 1.0)
	flood.set_phase(GameCycle.Phase.NIGHT)
	_check("V04 分舱露天判定为真且独立露天列为 7", flood.is_compartment_roof_exposed(comp.id) and flood.get_compartment_exposed_columns(comp.id) == 7)
	comp = flood.get_compartment_by_id(comp.id)
	v0 = _comp_vol(comp)
	flood.advance(1.0)
	var rain_dv := _comp_vol(comp) - v0
	var rain_q7 := flood.get_exposed_roof_rain_vol_per_sec()
	flood.set_phase(GameCycle.Phase.DAY)
	v0 = _comp_vol(comp)
	flood.advance(1.0)
	var day_rain_dv := _comp_vol(comp) - v0
	_check("V04 7 列露天舱夜间 Q=0.08*(7/4)=0.14 格/秒，白昼归零", absf(rain_dv - 0.14) <= TOL and absf(rain_q7 - 0.14) <= TOL and absf(day_rain_dv) <= TOL)
	_close_world(w)

	# V04b 4 列标准露天基准舱：Q=0.08*(4/4)=0.08 格/秒
	w = _make_world(4)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	flood.set_exposed_roof_inflow(&"rain_test", 1.0)
	flood.set_phase(GameCycle.Phase.NIGHT)
	comp = flood.get_compartment_by_id(comp.id)
	v0 = _comp_vol(comp)
	flood.advance(1.0)
	var rain_dv4 := _comp_vol(comp) - v0
	_check("V04b 4 列标准露天舱夜间 Q=0.08 格/秒", absf(rain_dv4 - 0.08) <= TOL and absf(flood.get_exposed_roof_rain_vol_per_sec() - 0.08) <= TOL)
	_close_world(w)


# —————————————————————— V05–V06 泵 ——————————————————————

func _test_v05_v06_pumps() -> void:
	# V05 普通泵 0.16 vol/s
	var w := _make_world(7)
	var flood: FloodSystem = w["flood"]
	var comp: FloodSystem.Compartment = flood.get_compartments()[0]
	var cid_v05: int = comp.id
	_place_pump(w, cid_v05, false)
	comp = flood.get_compartment_by_id(cid_v05)
	flood.set_level_at(comp.cells[0], 50.0)
	flood.reset_water_ledger()
	var v0 := _comp_vol(comp)
	flood.advance(1.0)
	var pump_dv := v0 - _comp_vol(comp)
	var led: Dictionary = flood.get_water_ledger()
	_check("V05 普通泵基础 Q=0.08*2*1*1 = 0.16 vol/s（排水经 _remove_settled_volume 实记）",
		absf(flood.get_compartment_effective_pump_drain_rate(comp.id) - 2.0) <= 0.001
		and absf(pump_dv - 0.16) <= TOL and absf(float(led["pump_drained"]) - 0.16) <= TOL)
	_close_world(w)

	# V06 双联泵 0.32 vol/s
	w = _make_world(7)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	var cid_v06: int = comp.id
	_place_pump(w, cid_v06, true)
	comp = flood.get_compartment_by_id(cid_v06)
	flood.set_level_at(comp.cells[0], 50.0)
	flood.reset_water_ledger()
	v0 = _comp_vol(comp)
	flood.advance(1.0)
	pump_dv = v0 - _comp_vol(comp)
	led = flood.get_water_ledger()
	_check("V06 双联泵基础 Q=0.08*2*2 = 0.32 vol/s",
		absf(flood.get_compartment_effective_pump_drain_rate(comp.id) - 4.0) <= 0.001
		and absf(pump_dv - 0.32) <= TOL and absf(float(led["pump_drained"]) - 0.32) <= TOL)
	_close_world(w)


# —————————————————————— V07–V10 舀水/净变化/一舱一泵/上限 ——————————————————————

func _test_v07_v10_bail_and_limits() -> void:
	var pump_dv := 0.0
	# V07 舀水 0.32*m vol/s
	var w := _make_world(7)
	var flood: FloodSystem = w["flood"]
	var comp: FloodSystem.Compartment = flood.get_compartments()[0]
	flood.set_level_at(comp.cells[0], 60.0)
	flood.reset_water_ledger()
	var v0 := _comp_vol(comp)
	flood.manual_bail(comp.cells[0], 0.5, 1.0)
	var cap_dv := v0 - _comp_vol(comp)
	v0 = _comp_vol(comp)
	flood.crew_bail(comp.cells[0], 0.5, 0.65)
	var crew_dv := v0 - _comp_vol(comp)
	var led: Dictionary = flood.get_water_ledger()
	_check("V07 舀水 Q=0.32*m：船长 m=1 半秒排 0.16 vol、同伴 m=0.65 半秒排 0.104 vol",
		absf(cap_dv - 0.16) <= TOL and absf(crew_dv - 0.104) <= TOL
		and absf(float(led["captain_drained"]) - 0.16) <= TOL and absf(float(led["crew_drained"]) - 0.104) <= TOL)
	_close_world(w)

	# V08 1 洞 vs 泵净变化
	w = _make_world(7)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	var cid_v05: int = comp.id
	_place_pump(w, cid_v05, false)
	comp = flood.get_compartment_by_id(cid_v05)
	flood.set_level_at(comp.cells[0], 50.0)
	flood.add_leak(comp.cells[0])
	var net_rate_pre: float = flood.get_compartment_net_vol_rate(comp.id)
	flood.reset_water_ledger()
	v0 = _comp_vol(comp)
	flood.advance(1.0)
	var net_dv := _comp_vol(comp) - v0
	_check("V08 1 洞(0.20) vs 普通泵(0.16) 净变化 +0.04 vol/s", absf(net_rate_pre - 0.04) <= TOL and absf(net_dv - 0.04) <= TOL)
	_close_world(w)

	# V09 一舱一泵（装 2 台普通泵仅 1 台生效，冗余不排水不接替）
	w = _make_world(7)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	_place_pump(w, comp.id, false, 0)
	_place_pump(w, comp.id, false, 1)
	comp = flood.get_compartment_by_id(comp.id)
	flood.set_level_at(comp.cells[0], 50.0)
	flood.reset_water_ledger()
	v0 = _comp_vol(comp)
	flood.advance(2.0)
	pump_dv = v0 - _comp_vol(comp)
	_check("V09 同舱两普通泵强制 effective=1 且只排 1 台水量（2s 排 0.32 vol）",
		comp.pump_count >= 2 and comp.effective_pump_count == 1 and absf(pump_dv - 0.32) <= TOL)
	_close_world(w)

	# V10 可达水量上限（请求抽干远超存水时只扣实际可达水量，体积不为负）
	w = _make_world(4)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	flood.set_level_at(comp.cells[0], 5.0)
	var before_small := _comp_vol(comp)
	var drained_ret: float = flood._remove_settled_volume(comp, 50.0, comp.cells[0], false)
	_check("V10 排水量不超过舱内可达水量且剩余体积非负", absf(drained_ret - before_small) <= TOL and _comp_vol(comp) <= TOL and _comp_vol(comp) >= 0.0)
	_close_world(w)


# —————————————————————— V11–V14 守恒/满舱/稳态/混合舱容 ——————————————————————

func _test_v11_v14_conservation_basin_steady_mix() -> void:
	# V11 不等宽水盆（首次液面结算之前记录初始种子总体积，再对比结算后总体积）
	var w := _make_world(6)
	var flood: FloodSystem = w["flood"]
	var ops: M2DeckOps = w["ops"]
	ops.apply_build_upper_deck(1, 4, false)
	ops.apply_build_upper_deck(1, 5, false)
	ops.toggle_floor(Vector2i(4, 6), false)
	flood.rebuild_topology()
	var comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	var seed: Dictionary = {}
	var initial_seed_vol := 0.0
	for i: int in range(comp.cells.size()):
		var sv: float = float((i % 5) * 0.17)
		seed[comp.cells[i]] = sv
		initial_seed_vol += sv
	# 首次结算前初始体积 = initial_seed_vol（在 _settle_compartment 调用之前已确定）
	flood._settle_compartment(comp, seed)
	var v_after_first_settle := _comp_vol(comp)
	flood._settle_compartment(comp, comp.cell_fills.duplicate())
	var v_after_second_settle := _comp_vol(comp)
	_check("V11 不等宽水盆首次液面结算前后守恒且二次结算零漂移（ΔV <= 0.0005）",
		comp != null and absf(v_after_first_settle - initial_seed_vol) <= TOL
		and absf(v_after_second_settle - initial_seed_vol) <= TOL)
	_close_world(w)

	# V12 满舱 accepted + rejected == requested
	w = _make_world(4)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	flood.set_level_at(comp.cells[0], 100.0)
	flood.reset_water_ledger()
	flood.add_cell_volume(comp.cells[0], 3.0)
	var led: Dictionary = flood.get_water_ledger()
	_check("V12 满舱注 3 vol：accepted=0, rejected=3, accepted+rejected==requested",
		absf(float(led["in_requested"]) - 3.0) <= TOL and absf(float(led["in_accepted"])) <= TOL
		and absf(float(led["in_rejected"]) - 3.0) <= TOL
		and absf(float(led["in_accepted"]) + float(led["in_rejected"]) - float(led["in_requested"])) <= 0.00001)
	# 部分满：剩余 0.5 格空间时请求注 2.0 -> 收 0.5 拒 1.5
	flood.set_level_at(comp.cells[0], 100.0 - 100.0 * 0.5 / float(comp.cells.size()))
	flood.reset_water_ledger()
	flood.add_cell_volume(comp.cells[0], 2.0)
	led = flood.get_water_ledger()
	_check("V12b 临界半格余量：accepted≈0.5、rejected≈1.5 且账目闭合",
		absf(float(led["in_accepted"]) - 0.5) <= TOL and absf(float(led["in_rejected"]) - 1.5) <= TOL
		and absf(float(led["in_accepted"]) + float(led["in_rejected"]) - float(led["in_requested"])) <= 0.00001)
	_close_world(w)

	# V13 稳态零漂移（单洞 0.20 vol/s vs 泵效 +25% 后 0.20 vol/s）
	w = _make_world(4)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	_place_pump(w, comp.id, false)
	comp = flood.get_compartment_by_id(comp.id)
	flood.set_level_at(comp.cells[0], 30.0)
	flood.set_compartment_pump_efficiency_bonus(comp.id, 0.25)
	flood.add_leak(comp.cells[0])
	var v_start := _comp_vol(comp)
	for _i: int in range(200):
		flood.advance(0.1)
	var led13: Dictionary = flood.get_water_ledger()
	_check("V13 进水与排水精确相等时 20s 稳态零漂移（<=0.0005 vol）",
		absf(_comp_vol(comp) - v_start) <= TOL
		and absf(float(led13["in_accepted"]) - float(led13["pump_drained"])) <= TOL)
	_close_world(w)

	# V14 混合舱容（2 列 N=4 与 5 列 N=10 分舱各 1 洞，同绝对 vol/s，不同 %/s）
	w = _make_world(7)
	flood = w["flood"]
	var ops14: M2DeckOps = w["ops"]
	var built: Array[int] = ops14.get_built_columns(0)
	# 在最左 2 列与右侧 5 列之间立水密隔墙
	_partition(w["grid"], ops14, Vector2i(built[0] + 2, w["grid"].floor_cell(Vector2i(built[0], 8)).y))
	flood.rebuild_topology()
	var small_c: FloodSystem.Compartment = _find_comp_by_width(flood, 2)
	var large_c: FloodSystem.Compartment = _find_comp_by_width(flood, 5)
	if small_c != null and large_c != null:
		flood.add_leak(small_c.cells[0])
		flood.add_leak(large_c.cells[0])
		var sv0 := _comp_vol(small_c)
		var lv0 := _comp_vol(large_c)
		flood.advance(1.0)
		var sdv := _comp_vol(flood.get_compartment_by_id(small_c.id)) - sv0
		var ldv := _comp_vol(flood.get_compartment_by_id(large_c.id)) - lv0
		_check("V14 混合舱容（N=4 与 N=10）单洞各注入 0.20 vol 绝对体积", absf(sdv - 0.20) <= TOL and absf(ldv - 0.20) <= TOL)
	else:
		_check("V14 混合舱容分舱构造成功", false)
	_close_world(w)


# —————————————————————— V15–V17 黎明/倾覆/旧档 ——————————————————————

func _test_v15_v17_dawn_capsize_snapshot() -> void:
	# V15 黎明 60% 比例缩放与真实排出体积统计
	var w := _make_world(4)
	var flood: FloodSystem = w["flood"] as FloodSystem
	var comp: FloodSystem.Compartment = flood.get_compartments()[0]
	flood.set_level_at(comp.cells[0], 50.0)
	var v0 := _comp_vol(comp)
	flood.reset_water_ledger()
	var res: Dictionary = flood.apply_dawn_settlement()
	var led15: Dictionary = flood.get_water_ledger()
	_check("V15 黎明按 r=60% 缩放到 40% 并输出 ΔV_dawn 真实体积（兼容旧 drained 字段）",
		absf(_comp_vol(comp) - v0 * 0.4) <= TOL and absf(float(res.get("drained_vol", 0.0)) - v0 * 0.6) <= TOL
		and absf(float(led15["dawn_drained"]) - v0 * 0.6) <= TOL and res.has("drained") and res.has("power_restored"))
	_close_world(w)

	# V16 多舱倾覆：总水量/总格数加权与 75%/10s/1s/s 衰减
	w = _make_world(7)
	flood = w["flood"]
	var ops: M2DeckOps = w["ops"]
	var bcols16: Array[int] = ops.get_built_columns(0)
	ops.apply_build_partition(Vector2i(bcols16[0] + 2, 8), true)
	flood.rebuild_topology()
	var cs16: Array = flood.get_compartments()
	if cs16.size() == 2:
		cs16[0].level = 80.0
		cs16[0].cell_fills.clear()
		for c: Vector2i in cs16[0].cells:
			cs16[0].cell_fills[c] = 0.8
		cs16[1].level = 60.0
		cs16[1].cell_fills.clear()
		for c2: Vector2i in cs16[1].cells:
			cs16[1].cell_fills[c2] = 0.6
		var voy: RefCounted = load("res://core/voyage.gd").new()
		var w_ratio: float = float(voy.weighted(cs16))
		var expected_r: float = (cs16[0].cells.size() * 0.8 + cs16[1].cells.size() * 0.6) / float(cs16[0].cells.size() + cs16[1].cells.size())
		voy.capsize_timer = 0.0
		var t6: bool = bool(voy.tick(0.80, 6.0))
		var timer_after_6: float = float(voy.capsize_timer)
		voy.tick(0.50, 2.0)
		var timer_after_decay: float = float(voy.capsize_timer)
		var sank: bool = bool(voy.tick(0.80, 10.0))
		_check("V16 多舱按真实总水量/总格数加权且 75% 持续 10s 倾覆、低线按 1s/s 衰减",
			absf(w_ratio - expected_r) <= 0.0001 and not t6 and absf(timer_after_6 - 6.0) <= 0.001
			and absf(timer_after_decay - 4.0) <= 0.001 and sank)
	else:
		_check("V16 双舱构造成功", false)
	_close_world(w)

	# V17 旧快照兼容（v1 无 fills 均铺、旧 capacity_factor 钳制值不恢复；v3 按 fills 精确恢复）
	w = _make_world(8)
	flood = w["flood"]
	comp = flood.get_compartments()[0]
	flood.set_level_at(comp.cells[0], 35.0)
	var snap_v3: Dictionary = flood.export_snapshot()
	var legacy_v1: Dictionary = snap_v3.duplicate(true)
	legacy_v1["version"] = 1
	for entry: Dictionary in legacy_v1["compartments"]:
		entry.erase("fills")
		entry["capacity_factor"] = 2.5
	flood.restore_snapshot(legacy_v1)
	comp = flood.get_compartment_at(comp.cells[0])
	var lv_after_v1: float = comp.level
	var cf_after_v1: float = comp.capacity_factor
	flood.restore_snapshot(snap_v3)
	comp = flood.get_compartment_at(comp.cells[0])
	_check("V17 旧 v1 快照与旧钳制 capacity_factor 兼容恢复且倍率按 N/8 重算，v3 fills 精确恢复",
		absf(lv_after_v1 - 35.0) <= 0.01 and is_equal_approx(cf_after_v1, float(comp.cells.size()) / 8.0)
		and absf(comp.level - 35.0) <= 0.001)
	_close_world(w)


# —————————————————————— V19 1 列极窄分舱破窗 80% ——————————————————————

func _test_v19_narrow_column_window() -> void:
	var w := _make_world(4)
	var flood: FloodSystem = w["flood"]
	var ops: M2DeckOps = w["ops"]
	var grid: GridModel = w["grid"]
	var built: Array[int] = ops.get_built_columns(0)
	var cx: int = built[1]
	ops.apply_build_partition(Vector2i(cx, 8), true)
	ops.apply_build_partition(Vector2i(cx + 1, 8), true)
	flood.rebuild_topology()
	var single: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(cx, 8))
	if single == null:
		_check("V19 1 列窄舱构造成功", false)
		_close_world(w)
		return
	var wcell := _window_cell_for(flood, grid, single)
	flood.inject_window_surge(wcell)
	_check("V19 1 列极窄分舱（N=2，cf=0.25）基础破窗 1.6 vol = 80%",
		single.cells.size() == 2 and is_equal_approx(single.capacity_factor, 0.25) and absf(single.level - 80.0) <= TOL)
	_close_world(w)


# —————————————————————— V20 全船账目闭合 ——————————————————————

func _test_v20_ledger_closure() -> void:
	var flood: FloodSystem = null
	# 两个水密分舱，一侧装普通泵，两舱各 1 漏点 + 天窗雨水 + 窗灌 + 船长/同伴舀水 + 黎明排水
	var w := _make_world(8)
	flood = w["flood"]
	var ops: M2DeckOps = w["ops"]
	var bcols: Array[int] = ops.get_built_columns(0)
	ops.apply_build_partition(Vector2i(bcols[0] + 4, 8), true)
	flood.rebuild_topology()
	var c_left: FloodSystem.Compartment = flood.get_compartments()[0]
	var c_right: FloodSystem.Compartment = flood.get_compartments()[1]
	_place_pump(w, c_left.id, false)
	c_left = flood.get_compartment_by_id(c_left.id)
	c_right = flood.get_compartment_by_id(c_right.id)
	flood.set_level_at(c_left.cells[0], 40.0)
	flood.set_level_at(c_right.cells[0], 55.0)
	flood.add_leak(c_left.cells[0])
	flood.add_leak(c_right.cells[0])
	flood.set_exposed_roof_inflow(&"rain_close", 0.8)
	flood.set_phase(GameCycle.Phase.NIGHT)
	# set_phase(NIGHT) 重排拓扑会重置账本并清漏点，重登记后重记初始体积并清零账本
	flood.add_leak(c_left.cells[0])
	flood.add_leak(c_right.cells[0])
	flood.set_exposed_roof_inflow(&"rain_close", 0.8)
	flood.reset_water_ledger()
	var v_start := flood.get_ship_water_volume()
	flood.inject_window_surge(_window_cell_for(flood, w["grid"], c_right))
	var anchor_l: Vector2i = c_left.cells[0]
	var anchor_r: Vector2i = c_right.cells[0]
	for i: int in range(40):
		flood.advance(0.1)
		if i % 5 == 0:
			flood.manual_bail(anchor_l, 0.1, 1.1)
		if i % 4 == 0:
			flood.crew_bail(anchor_r, 0.1, 0.7)
	flood.apply_dawn_settlement()
	var v_end := flood.get_ship_water_volume()
	var led: Dictionary = flood.get_water_ledger()
	var lhs: float = v_end - v_start
	var rhs: float = float(led["in_accepted"]) - float(led["pump_drained"]) - float(led["captain_drained"]) - float(led["crew_drained"]) - float(led["dawn_drained"])
	var req_err: float = absf(float(led["in_requested"]) - (float(led["in_accepted"]) + float(led["in_rejected"])))
	_check("V20 全船账目闭合 ΔV == I_accepted - D_pump - D_captain - D_crew - D_dawn（误差<=0.0005）且 requested=accepted+rejected",
		absf(lhs - rhs) <= TOL and req_err <= 0.00001 and float(led["in_rejected"]) >= 0.0)
	_close_world(w)


# —————————————————————— V18 倍率一致性 + AI 防抖动 + 玩家文案零 vol ——————————————————————

func _test_v18_and_sandbox_ai_and_ui() -> void:
	# V18a 底层 FloodSystem 倍率预测与结算一致、实时净速率含真实人力倍率
	var w := _make_world(4)
	var flood: FloodSystem = w["flood"]
	var comp: FloodSystem.Compartment = flood.get_compartments()[0]
	flood.set_level_at(comp.cells[0], 70.0)
	flood.manual_bail(comp.cells[0], 0.5, 1.25)
	var cap_v: float = flood.get_last_manual_bail_volume()
	flood.crew_bail(comp.cells[0], 0.5, 0.65)
	var crew_v: float = flood.get_last_crew_bail_volume()
	var pr: Dictionary = flood._passive_vol_rates(comp)
	var passive_v: float = float(pr["in_vol"]) - float(pr["pump_vol"])
	var human_v: float = FloodSystem.VOL_PER_PCT * flood.get_value("manual_bail_rate") * 1.25 + FloodSystem.VOL_PER_PCT * flood.get_value("manual_bail_rate") * 0.65
	var net_v: float = flood.get_compartment_net_vol_rate(comp.id)
	_check("V18 船长 m=1.25 与同伴 m=0.65 倍率只乘一次且预测=结算、实时净速率含两者",
		absf(cap_v - 0.32 * 1.25 * 0.5) <= TOL and absf(crew_v - 0.32 * 0.65 * 0.5) <= TOL
		and absf(net_v - (passive_v - human_v)) <= 0.001)
	_close_world(w)

	# 完整沙盒：Player.hold_interact 防重复乘算 + AI 被动净速率防抖动 + HUD 账本/雷暴文案零 vol
	var packed: PackedScene = load("res://scenes/m2_sandbox.tscn")
	var game: Node = packed.instantiate()
	game.launch_seed = 219901
	game.artwork_gallery_path = OS.get_temp_dir().path_join("ta21a1_gallery_%d.json" % OS.get_process_id())
	game.set_process(false)
	game.set_physics_process(false)
	get_tree().root.add_child(game)
	game.set_auto_day_events_enabled(false)
	game._hazards.clear_all_hazards()
	game._flood.clear_leaks()
	game._flood.drain_all()

	# Player 长按舀水倍率只应用一次
	var deck0: M2DeckOps.DeckInfo = game._ops.get_decks()[0]
	var bcell := Vector2i(5, deck0.floor_row)
	game._flood.set_level_at(bcell, 70.0)
	game._player._set_cell(bcell)
	game._player.position = game._player._cell_to_position(bcell)
	game._player.set_interaction_blocked(false)
	game._player.set_active(true)
	var expected_rate: float = CrewTraits.work_rate(game._player.form_traits, game._player._cell, game._flood, &"bail", game._player._crew_stats.get("bail_rate_mult", 1.0))
	var cap_vol_sig: Array = [0.0]
	var on_bv := func(dv: float, _m: float) -> void:
		cap_vol_sig[0] = float(cap_vol_sig[0]) + dv
	game._player.connect("water_bailed_volume", on_bv)
	game._player.hold_interact(0.5)
	var p_dv: float = game._flood.get_last_manual_bail_volume()
	_check("V18b 玩家 hold_interact(0.5) 实际排出体积 = 0.32*有效倍率*0.5（非 delta*rate 再乘 rate）",
		absf(p_dv - FloodSystem.VOL_PER_PCT * game._flood.get_value("manual_bail_rate") * expected_rate * 0.5) <= TOL
		and absf(float(cap_vol_sig[0]) - p_dv) <= TOL and p_dv > 0.0)

	# AI 被动净速率防抖动：无泵单洞舱同伴舀水把实时净速率拉负，但被动净速率仍正且重派不放弃
	game._hazards.clear_all_hazards()
	game._flood.clear_leaks()
	game._flood.drain_all()
	game._cycle.phase = GameCycle.Phase.NIGHT
	game._flood.set_phase(GameCycle.Phase.NIGHT)
	game._crew.set_phase(GameCycle.Phase.NIGHT)
	game._flood.set_level_at(bcell, 40.0)
	game._flood.add_leak(bcell)
	game._crew.unlock_all_slots()
	var rid := StringName(str((game._crew.get_registry().get_recruitable_companion_cards()[0] as Dictionary).id))
	game._crew.recruit_companion(rid)
	var comp_b: FloodSystem.Compartment = game._flood.get_compartment_at(bcell)
	game._crew.place_companion_at(rid, bcell)
	game._crew.set_stance(CrewSystem.CrewStance.BAIL)
	# 选能拉负实时净速率的倍率（> 0.2/0.32 = 0.625）
	var pull_mult: float = 0.85
	game._flood.crew_bail(bcell, 0.05, pull_mult)
	game._crew._retarget_timer = 0.0
	game._crew.advance(0.01)
	# 再次确保实时人力舀水在窗口内且负净速率成立
	game._flood.crew_bail(bcell, 0.01, pull_mult)
	var rt_net: float = game._flood.get_compartment_net_rate(comp_b.id)
	var passive_net: float = game._flood.get_compartment_passive_net_rate(comp_b.id)
	var kept_bail := true
	for _i: int in range(6):
		game._flood.crew_bail(bcell, 0.01, pull_mult)
		game._crew._assign_tasks(false)
		var cst: CrewSystem.CompanionState = game._crew.get_companion(rid)
		if cst == null or cst.task_kind != CrewSystem.ACTION_BAIL or cst.target_compartment_id != comp_b.id:
			kept_bail = false
	_check("AI 被动净速率解耦：实时净速率被舀水拉负时 passive_net_rate 仍正且 6 次 _assign_tasks 不放弃舀水",
		rt_net < 0.0 and passive_net > 0.0 and kept_bail)

	# HUD 账本 7 组 28 行与零 vol / inflow_factor 检查 + 雷暴文案
	var hud: Node = game._hud
	var ledger: Node = hud.get_node_or_null("HudLedger")
	var ui_ok := false
	var zero_vol_ok := true
	var row5_txt := ""
	var row6_txt := ""
	if ledger != null:
		ledger.set_expanded(true)
		var rows: Array = ledger.get_cached_rows()
		ui_ok = rows.size() == 28
		for r_var: Variant in rows:
			var r: Dictionary = r_var as Dictionary
			var text_all: String = str(r.get("value", "")) + " " + str(r.get("detail", "")) + " " + str(r.get("name", ""))
			if text_all.to_lower().contains("vol") or text_all.contains("inflow_factor"):
				zero_vol_ok = false
			if int(r.get("index", 0)) == 5:
				row5_txt = str(r.get("value", ""))
			elif int(r.get("index", 0)) == 6:
				row6_txt = str(r.get("value", ""))
	var weather_data: Dictionary = ConfigLoader.load_dict("res://data/weather_cards.json")
	var t_desc := ""
	var rain_val_ok := false
	for card: Dictionary in weather_data.get("cards", []):
		if String(card.get("id", "")) == "thunderstorm":
			t_desc = str(card.get("description", ""))
			for chip: Dictionary in card.get("chips", []):
				var params: Dictionary = chip.get("params", {}) as Dictionary
				if params.has("inflow_per_sec") and is_equal_approx(float(params["inflow_per_sec"]), 1.0):
					rain_val_ok = true
	_check("玩家文案零 vol：HUD 账本 7 组 28 行无 vol/inflow_factor 且第5/6行用格、格/秒",
		ui_ok and zero_vol_ok and row5_txt.contains("当前") and row5_txt.contains("格") and row6_txt.contains("格/秒"))
	_check("雷暴文案去除写死 +1.0%/s 改为人话按露天列渗水且 inflow_per_sec=1.0 不变",
		not t_desc.to_lower().contains("vol") and not t_desc.contains("+1.0%/s") and t_desc.contains("露天列") and t_desc.contains("0.02") and t_desc.contains("格/秒") and rain_val_ok)

	game.free()
	# 画廊临时文件按构造路径清理
	var gallery_p: String = OS.get_temp_dir().path_join("ta21a1_gallery_%d.json" % OS.get_process_id())
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(gallery_p + suffix):
			DirAccess.remove_absolute(gallery_p + suffix)
	await get_tree().process_frame



# —————————————————————— 21a-1b 补修盲区自检 ——————————————————————

func _ledger_visible_line_text(ledger: Node, needle: String) -> String:
	var box: Node = ledger.get("_content_box") as Node
	if box == null:
		return ""
	for child: Node in box.get_children():
		if child is RichTextLabel and (child as RichTextLabel).get_parsed_text().contains(needle):
			return (child as RichTextLabel).get_parsed_text()
	return ""


func _test_21a1b_extras() -> void:
	# A. 全船流量按分舱干湿/满舱边界汇总（纯 FloodSystem 世界）
	# A1: 全干船有通电普通泵 -> 全部 0
	var w1 := _make_world(4)
	var f1: FloodSystem = w1["flood"]
	var c1: FloodSystem.Compartment = f1.get_compartments()[0]
	_place_pump(w1, c1.id, false)
	f1.drain_all()
	var fl_dry: Dictionary = f1.get_ship_water_flows_vol_per_sec()
	_check("边界流量 A1：全干船有通电泵时 进=0 / 排=0 / 净=0 / 拒收=0",
		absf(float(fl_dry["in_vol"])) <= 0.000001 and absf(float(fl_dry["out_vol"])) <= 0.000001
		and absf(float(fl_dry["net_vol"])) <= 0.000001 and absf(float(fl_dry["rejected_vol"])) <= 0.000001
		and float(fl_dry["rated_pump_vol"]) > 0.0)
	_close_world(w1)

	# A2/A3: A 舱干且有双联泵，B 舱湿且有 1 破洞无泵；再把 B 灌满看满舱拒收
	var w2 := _make_world(7)
	var f2: FloodSystem = w2["flood"]
	var ops2: M2DeckOps = w2["ops"]
	var bcols2: Array[int] = ops2.get_built_columns(0)
	ops2.apply_build_partition(Vector2i(bcols2[0] + 3, 8), true)
	f2.rebuild_topology()
	# 选择 A = 3 列舱、B = 4 列舱（或按宽区分）
	var comp_a: FloodSystem.Compartment = _find_comp_by_width(f2, 3)
	var comp_b: FloodSystem.Compartment = _find_comp_by_width(f2, 4)
	if comp_a == null or comp_b == null:
		_check("边界流量 A2/A3 双舱构造成功", false)
		_close_world(w2)
	else:
		var aid: int = comp_a.id
		var bid_comp: int = comp_b.id
		_place_pump(w2, aid, true)
		comp_a = f2.get_compartment_by_id(aid)
		comp_b = f2.get_compartment_by_id(bid_comp)
		# 确保 A 舱内确实装着双联泵且额定排水能力非零
		var counts_a: Array[int] = _v21_count_pumps_simple(w2["grid"], comp_a)
		f2.drain_all()
		# 只给 B 舱注水与加洞，A 舱保持干
		f2.set_level_at(comp_b.cells[0], 50.0)
		f2.add_leak(comp_b.cells[0])
		var q_in_b_expected: float = FloodSystem.VOL_PER_PCT * f2.get_compartment_effective_leak_inflow_rate(bid_comp, comp_b.cells[0])
		f2._publish_flood()
		var fl_mix: Dictionary = f2.get_ship_water_flows_vol_per_sec()
		_check("边界流量 A2：A 干舱双联泵（额定>0）不抵消 B 舱单洞进水（排_eff=0、净为正）",
			counts_a[1] == 1 and counts_a[0] == 0 and float(fl_mix["rated_pump_vol"]) > 0.0
			and absf(float(fl_mix["out_vol"])) <= 0.0001 and float(fl_mix["net_vol"]) > 0.0
			and absf(float(fl_mix["net_vol"]) - q_in_b_expected) <= 0.0005
			and absf(_comp_vol(comp_a)) <= 0.00001)
		# A3 满舱截断：B 灌到 100% 且持续进水（泵仍无或不足）-> 有效进水=有效排水、净=0、拒收>0
		f2.set_level_at(comp_b.cells[0], 100.0)
		f2._publish_flood()
		var fl_full: Dictionary = f2.get_ship_water_flows_vol_per_sec()
		_check("边界流量 A3：满舱持续进水时有效净流量为 0 且暴露拒收流速 rejected_vol",
			absf(float(fl_full["net_vol"])) <= 0.0001 and float(fl_full["rejected_vol"]) > 0.1
			and absf(float(fl_full["rejected_vol"]) - (float(fl_full["rated_in_vol"]) - float(fl_full["out_vol"]))) <= 0.0005)
	_close_world(w2)

	# B. HUD 账本展开自动刷新（0.25s 节流）与折叠不重建 + 全干船文案
	var game: Node = load("res://scenes/m2_sandbox.tscn").instantiate()
	game.launch_seed = 211021
	game.artwork_gallery_path = OS.get_temp_dir().path_join("ta21a1b_ledger_%d.json" % OS.get_process_id())
	game.set_process(false)
	game.set_physics_process(false)
	get_tree().root.add_child(game)
	game.set_auto_day_events_enabled(false)
	game._hazards.clear_all_hazards()
	game._flood.clear_leaks()
	game._flood.drain_all()

	var ledger: Node = game._hud.get_node_or_null("HudLedger")
	_check("账本刷新夹具存在", ledger != null)
	if ledger != null:
		ledger.set_process(false)
		ledger.set_expanded(true)
		var deck0: M2DeckOps.DeckInfo = game._ops.get_decks()[0]
		var lcell := Vector2i(5, deck0.floor_row)
		game._flood.set_level_at(lcell, 10.0)
		ledger._process(0.3) # 确保节流后已同步初始态
		ledger._process(0.3)
		var before_line: String = _ledger_visible_line_text(ledger, "05.")
		var before_val: String = str((ledger.get_cached_rows()[4] as Dictionary).get("value", ""))

		var scrap0: int = game._economy.get_scrap()
		var hull0: int = game._hazards.get_hull()
		var phase0: int = game._cycle.phase
		var rooms0: int = game._flood.get_compartment_count()
		var fu_count: Array = [0]
		var on_fu := func(_lv: float, _tr: bool) -> void:
			fu_count[0] = int(fu_count[0]) + 1
		EventBus.flood_updated.connect(on_fu)
		# 仅推进积水（触发 flood_updated），不改废料/船体/阶段/拓扑；清零节流累计确保计时窗口起点干净
		ledger.set("_refresh_accum", 0.0)
		game._flood.set_level_at(lcell, 46.0)
		ledger._process(0.10) # 尚未跨过 0.25s 节流：不应立即刷新
		var mid_line: String = _ledger_visible_line_text(ledger, "05.")
		ledger._process(0.20) # 累计 0.30s 跨过 0.25s 节流
		EventBus.flood_updated.disconnect(on_fu)
		var after_line: String = _ledger_visible_line_text(ledger, "05.")
		var after_val: String = str((ledger.get_cached_rows()[4] as Dictionary).get("value", ""))
		_check("账本展开仅进水变化跨过 0.25s 节流后自动刷新显示文本（未改钱/血/阶段/拓扑）",
			int(fu_count[0]) > 0 and before_line != "" and after_line != before_line and after_val != before_val
			and game._economy.get_scrap() == scrap0 and game._hazards.get_hull() == hull0
			and game._cycle.phase == phase0 and game._flood.get_compartment_count() == rooms0)
		_check("账本 0.25s 节流未到时（仅 0.10s）不提前重建显示行", mid_line == before_line)

		# 折叠态不重建行内容
		ledger.set_expanded(false)
		var collapsed_val: String = str((ledger.get_cached_rows()[4] as Dictionary).get("value", ""))
		game._flood.set_level_at(lcell, 80.0)
		ledger._process(0.5)
		var collapsed_val_after: String = str((ledger.get_cached_rows()[4] as Dictionary).get("value", ""))
		_check("账本折叠态不重建行内容", collapsed_val == collapsed_val_after)

		# 全干船有通电泵时第 6 行显示 进 +0.00 / 排 -0.00 / 净 0.00（格/秒）且无 vol
		ledger.set_expanded(true)
		# 直接放置一台泵并确保有电，再把全船抽干
		_expand_to_simple(game, 7)
		_place_sandbox_pump_simple(game)
		game._flood.drain_all()
		ledger._process(0.3)
		var row6_dry: String = str((ledger.get_cached_rows()[5] as Dictionary).get("value", ""))
		_check("HUD 第6行全干船有泵显示 进+0.00/排-0.00/净0.00 且无 vol",
			row6_dry.contains("进 +0.00") and row6_dry.contains("排 -0.00") and row6_dry.contains("净 0.00")
			and not row6_dry.to_lower().contains("vol"))
		game._hazards.clear_all_hazards()
	game.free()
	for suffix: String in ["", ".bak", ".tmp"]:
		var lp: String = OS.get_temp_dir().path_join("ta21a1b_ledger_%d.json" % OS.get_process_id())
		if FileAccess.file_exists(lp + suffix):
			DirAccess.remove_absolute(lp + suffix)

	# C. 全船累计舀水（AFK 船长 0 + 同伴实际舀水）与存读档不重复累加
	var game2: Node = load("res://scenes/m2_sandbox.tscn").instantiate()
	game2.launch_seed = 211022
	game2.artwork_gallery_path = OS.get_temp_dir().path_join("ta21a1b_bail_%d.json" % OS.get_process_id())
	game2.set_process(false)
	game2.set_physics_process(false)
	get_tree().root.add_child(game2)
	game2.set_auto_day_events_enabled(false)
	game2._hazards.clear_all_hazards()
	game2._flood.clear_leaks()
	game2._flood.drain_all()
	game2._cycle.phase = GameCycle.Phase.NIGHT
	game2._flood.set_phase(GameCycle.Phase.NIGHT)
	game2._crew.set_phase(GameCycle.Phase.NIGHT)
	game2._hazards.clear_all_hazards()
	var d0_c: M2DeckOps.DeckInfo = game2._ops.get_decks()[0]
	var bcell2 := Vector2i(5, d0_c.floor_row)
	game2._flood.set_level_at(bcell2, 70.0)
	game2._crew.unlock_all_slots()
	var cards2: Array = game2._crew.get_registry().get_recruitable_companion_cards()
	var comp_id := StringName(str((cards2[0] as Dictionary).id))
	game2._crew.recruit_companion(comp_id)
	game2._crew.place_companion_at(comp_id, bcell2)
	game2._crew.set_stance(CrewSystem.CrewStance.BAIL)
	# 让同伴在 21a-fix 目标让位/被动净速率规则下实际舀水
	var steps_run := 0
	while game2._crew.get_total_bail_vol_run() < 0.3 and steps_run < 30:
		game2._crew.advance(0.2)
		steps_run += 1
	var crew_run_total: float = game2._crew.get_total_bail_vol_run()
	var comp_stat_vol: float = float(game2._crew.get_night_contribution(comp_id).get("water_bailed_vol", 0.0))
	var ship_bail_before: float = float(game2.feedback.get_ship_total_bailed_vol())
	var cap_bail_zero: bool = is_zero_approx(float(game2.feedback.total_bailed_vol))
	game2._player.set_active(false)
	var snap_b: Dictionary = game2.export_state()
	game2.import_state(snap_b)
	var ship_bail_after_1: float = float(game2.feedback.get_ship_total_bailed_vol())
	game2.import_state(snap_b)
	var ship_bail_after_2: float = float(game2.feedback.get_ship_total_bailed_vol())
	_check("全船累计舀水=船长0+同伴实排且与同伴贡献一致，存读档往返两次不重算",
		crew_run_total > 0.2 and absf(crew_run_total - comp_stat_vol) <= 0.001
		and cap_bail_zero and absf(ship_bail_before - crew_run_total) <= 0.0005
		and absf(ship_bail_after_1 - ship_bail_before) <= 0.0005
		and absf(ship_bail_after_2 - ship_bail_before) <= 0.0005)

	# D. 船长获得 MVP 时贡献字典含 water_bailed_vol 且黎明战报文本含真实排出格数
	var game3: Node = load("res://scenes/m2_sandbox.tscn").instantiate()
	game3.launch_seed = 211023
	game3.artwork_gallery_path = OS.get_temp_dir().path_join("ta21a1b_mvp_%d.json" % OS.get_process_id())
	game3.set_process(false)
	game3.set_physics_process(false)
	get_tree().root.add_child(game3)
	game3.set_auto_day_events_enabled(false)
	game3._flood.set_phase(GameCycle.Phase.NIGHT)
	game3._cycle.phase = GameCycle.Phase.NIGHT
	game3._hazards.clear_all_hazards()
	game3._flood.clear_leaks()
	game3._flood.drain_all()
	var d0_c3: M2DeckOps.DeckInfo = game3._ops.get_decks()[0]
	var bcell3 := Vector2i(5, d0_c3.floor_row)
	game3._flood.set_level_at(bcell3, 85.0)
	game3._player._set_cell(bcell3)
	game3._player.position = game3._player._cell_to_position(bcell3)
	game3._player.set_interaction_blocked(false)
	game3._player.set_active(true)
	game3._player.hold_interact(0.5)
	game3._player._interact_held = false
	game3._flood.release_breaker_reset()
	var fb3: Node = game3.feedback
	var merit3: Dictionary = fb3.compute_night_merit()
	var expected_score3: float = float(fb3.get("bailed")) / 100.0
	var b_vol_mvp: float = float(merit3.get("contribution", {}).get("water_bailed_vol", -1.0))
	var banner3: Node = fb3.get("banner") as Node
	var actions_plain := ""
	if banner3 != null:
		fb3.call("report")
		var actions_node: RichTextLabel = banner3.get("actions") as RichTextLabel
		if actions_node != null:
			actions_plain = actions_node.get_parsed_text()
		banner3.hide()
	var expected_piece: String = "排出 %.1f 格" % float(fb3.get("bailed_vol"))
	_check("船长 MVP：merit 贡献字典含真实 water_bailed_vol、评分公式不变且黎明战报文本含排出格数",
		str(merit3.get("mvp_id", &"")) == str(game3._crew.get_captain_id()) and b_vol_mvp > 0.0
		and absf(b_vol_mvp - float(fb3.get("bailed_vol"))) <= 0.0005
		and absf(float(merit3.get("score", 0.0)) - expected_score3) <= 0.001
		and actions_plain.contains(expected_piece) and not actions_plain.to_lower().contains("vol"))
	game3.free()

	# E. 快照恢复后 level 由 cell_fills 派生且 voyage.weighted 分子与全船水量严格一致
	var w3 := _make_world(6)
	var f3: FloodSystem = w3["flood"]
	var comp3: FloodSystem.Compartment = f3.get_compartments()[0]
	f3.set_level_at(comp3.cells[0], 37.5)
	var snap3: Dictionary = f3.export_snapshot()
	# 篡改快照外部 level 为错误值 99，恢复后绝不能用其覆盖 fills 重算值
	snap3["compartments"][0]["level"] = 99.0
	f3.restore_snapshot(snap3)
	var voy3: RefCounted = load("res://core/voyage.gd").new()
	var comps3: Array = f3.get_compartments()
	var vol_sum_manual := 0.0
	var cells_n3 := 0
	for c_v: Variant in comps3:
		var c3r: FloodSystem.Compartment = c_v as FloodSystem.Compartment
		vol_sum_manual += c3r.volume()
		cells_n3 += c3r.cells.size()
	var ship_v3: float = f3.get_ship_water_volume()
	var w_ratio3: float = float(voy3.weighted(comps3))
	_check("同源水量：快照外部 level=99 不覆盖恢复值，volume 分子与 get_ship_water_volume 严格相等且 weighted 一致",
		absf(comp3.volume() - 37.5 / 100.0 * float(comp3.cells.size())) <= 0.01
		and comp3.level < 50.0 and vol_sum_manual == ship_v3
		and absf(w_ratio3 - ship_v3 / float(maxi(cells_n3, 1))) <= 0.000001)
	_close_world(w3)
	_ai_two_comp_check()


func _v21_count_pumps_simple(grid: GridModel, comp: FloodSystem.Compartment) -> Array[int]:
	var norm := 0
	var twin := 0
	for occ: GridModel.Occupant in grid.get_all_occupants():
		if comp.cells.has(occ.origin):
			if occ.block_type == &"pump_1x1":
				norm += 1
			elif occ.block_type == &"kappa_twin_turbopump_2x1":
				twin += 1
	return [norm, twin]


func _expand_to_simple(game: Node, n_cols: int) -> void:
	var ops: M2DeckOps = game._ops
	var guard := 0
	while ops.get_total_deck_columns() < n_cols and guard < 40:
		guard += 1
		var ok_any := false
		for c: Vector2i in ops.get_expandable_cells():
			if game._controller._try_expand_deck(Vector2i(c.x, c.y)):
				ok_any = true
				break
		if not ok_any:
			break


func _place_sandbox_pump_simple(game: Node) -> void:
	game._economy.add_scrap(500, ScrapEconomy.REASON_EVENT)
	var ops: M2DeckOps = game._ops
	var d0: M2DeckOps.DeckInfo = ops.get_decks()[0]
	for x: int in ops.get_built_columns(0):
		var c := Vector2i(x, d0.floor_row)
		if not game._grid.is_occupied(c):
			game._controller.select_block(&"pump_1x1")
			if game._controller.place_at(c):
				return


func _ai_two_comp_check() -> void:
	# 构造同水位两舱：A 有 1 洞且同伴舀水（实时净速率负、被动正），B 无洞同水位（被动 0）
	var game: Node = load("res://scenes/m2_sandbox.tscn").instantiate()
	game.launch_seed = 211024
	game.artwork_gallery_path = OS.get_temp_dir().path_join("ta21a1b_ai_%d.json" % OS.get_process_id())
	game.set_process(false)
	game.set_physics_process(false)
	get_tree().root.add_child(game)
	game.set_auto_day_events_enabled(false)
	game._hazards.clear_all_hazards()
	game._flood.drain_all()
	game._flood.clear_leaks()
	_expand_to_simple(game, 8)
	var ops: M2DeckOps = game._ops
	var cols: Array[int] = ops.get_built_columns(0)
	cols.sort()
	var deck_row: int = ops.get_decks()[0].floor_row
	var part_ok := false
	for i: int in range(1, cols.size()):
		var sx: int = cols[i]
		if game._grid.bulkheads.has(Vector2i(sx, deck_row)):
			part_ok = true
			break
		if ops.apply_build_partition(Vector2i(sx, deck_row), false):
			part_ok = true
			break
	game._flood.rebuild_topology()
	game._cycle.phase = GameCycle.Phase.NIGHT
	game._flood.set_phase(GameCycle.Phase.NIGHT)
	game._crew.set_phase(GameCycle.Phase.NIGHT)
	game._hazards.clear_all_hazards()
	game._flood.clear_leaks()
	var all_rooms: Array = game._flood.get_compartments().duplicate()
	if all_rooms.size() < 2:
		_check("AI 双舱对照构造成功（至少 2 个分舱）", part_ok and false)
		game.free()
		return
	# 取面积最大的两间舱作为 A / B
	all_rooms.sort_custom(func(a: FloodSystem.Compartment, b: FloodSystem.Compartment) -> bool: return a.cells.size() > b.cells.size())
	var room_a: FloodSystem.Compartment = all_rooms[0] as FloodSystem.Compartment
	var room_b: FloodSystem.Compartment = all_rooms[1] as FloodSystem.Compartment
	var cell_a := Vector2i(-1, -1)
	var cell_b := Vector2i(-1, -1)
	var stand_a := Vector2i(-1, -1)
	# 先用普通可站立格并在注水后筛 can_bail_at 格
	for c: Vector2i in room_a.cells:
		if game._grid.floor_cell(c) == c and CrewNavigator.can_stand(game._grid, ops, c) and cell_a.x < 0:
			cell_a = c
		if CrewNavigator.can_stand(game._grid, ops, c) and stand_a.x < 0:
			stand_a = c
	for c2: Vector2i in room_b.cells:
		if game._grid.floor_cell(c2) == c2 and cell_b.x < 0:
			cell_b = c2
	if cell_a.x < 0 or cell_b.x < 0:
		_check("AI 双舱找到可站立格", false)
		game.free()
		return
	game._flood.set_level_at(cell_a, 30.0)
	game._flood.set_level_at(cell_b, 30.0)
	# 选 A 内可舀水位格
	for c3: Vector2i in room_a.cells:
		if game._flood.can_bail_at(c3):
			cell_a = c3
			break
	game._flood.set_level_at(cell_a, 30.0)
	game._flood.set_level_at(cell_b, 30.0)
	game._flood.add_leak(cell_a)
	game._crew.unlock_all_slots()
	var cards: Array = game._crew.get_registry().get_recruitable_companion_cards()
	var cid := StringName(str((cards[0] as Dictionary).id))
	game._crew.recruit_companion(cid)
	game._crew.place_companion_at(cid, stand_a if stand_a.x >= 0 else cell_a)
	game._crew.set_stance(CrewSystem.CrewStance.BAIL)
	var aid_comp: int = room_a.id
	var bid_comp: int = room_b.id
	var always_a := true
	var neg_rt_seen := false
	for i: int in range(8):
		game._flood.crew_bail(cell_a, 0.02, 0.85)
		game._flood.set_level_at(cell_b, game._flood.get_level_at(cell_a))
		game._crew._assign_tasks(false)
		var st: CrewSystem.CompanionState = game._crew.get_companion(cid)
		if game._flood.get_compartment_net_rate(aid_comp) < 0.0:
			neg_rt_seen = true
		if st == null or st.task_kind != CrewSystem.ACTION_BAIL or st.target_compartment_id != aid_comp:
			always_a = false
	var rt_a: float = game._flood.get_compartment_net_rate(aid_comp)
	var ps_a: float = game._flood.get_compartment_passive_net_rate(aid_comp)
	var ps_b: float = game._flood.get_compartment_passive_net_rate(bid_comp)
	_check("AI 双舱同水位防抖动：A 实时净速率负但被动净速率正、B 被动=0，连续 8 次重派始终锁定 A 不跳 B",
		neg_rt_seen and rt_a < 0.0 and ps_a > 0.0 and absf(ps_b) <= 0.0005 and absf(ps_a - ps_b) > 0.1 and always_a)
	game.free()
	for suffix: String in ["", ".bak", ".tmp"]:
		var gp: String = OS.get_temp_dir().path_join("ta21a1b_ai_%d.json" % OS.get_process_id())
		if FileAccess.file_exists(gp + suffix):
			DirAccess.remove_absolute(gp + suffix)
