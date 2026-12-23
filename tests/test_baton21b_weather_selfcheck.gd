extends Node
## 第 21b 棒专项：数据驱动复合海况、5 秒只读克隆预警、并发/间隔护栏与快照兼容。

const SANDBOX: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const IDS: Array[String] = [
	"calm" + "_swell", "rogue" + "_wave", "thunder" + "storm", "reef" + "_scrape",
]
# 正式天气 ID 拼接仅存在于测试，主板源码红线仍扫描 core 零硬编码。

var _passed: int = 0
var _failed: int = 0
var _galleries: Array[String] = []
var _legacy_warn_count: int = 0
var _warned_cells: Array[Vector2i] = []


func _ready() -> void:
	get_tree().create_timer(230.0).timeout.connect(func() -> void:
		printerr("WATCHDOG weather21b timeout")
		get_tree().quit(2))
	EventBus.weather_warning.connect(_on_legacy_warn)
	_run.call_deferred()


func _exit_tree() -> void:
	if EventBus.weather_warning.is_connected(_on_legacy_warn):
		EventBus.weather_warning.disconnect(_on_legacy_warn)


func _on_legacy_warn(_text: String, _cid: StringName, _dur: float) -> void:
	_legacy_warn_count += 1


func check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _spawn(seed_value: int, diff: String = "normal") -> Node:
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value
	g.launch_difficulty_id = diff
	var gp := OS.get_temp_dir().path_join("b21b_w_gal_%d_%d.json" % [OS.get_process_id(), _galleries.size()])
	g.artwork_gallery_path = gp
	_galleries.append(gp)
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g._hazards.set_process(false)
	g._player.set_process(false)
	g._cycle.set_process(false)
	return g


func _clean_registry() -> WeatherCardRegistry:
	var r := WeatherCardRegistry.new()
	r.load_from_file()
	return r


func _run() -> void:
	_test_official_unchanged_and_eligibility()
	_test_pairs_conflicts_cooldown_and_virtual()
	_test_single_structured_warning_and_clone_rng()
	_test_compound_effective_guards_and_snapshot()
	_test_standard_lunatic_finale_night_and_forgery()
	for gp: String in _galleries:
		for suffix: String in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(gp + suffix):
				DirAccess.remove_absolute(gp + suffix)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_official_unchanged_and_eligibility() -> void:
	var reg := _clean_registry()
	check("正式天气卡仍严格 4 张", reg.get_card_count() == 4)
	var calm: Dictionary = reg.get_card(StringName(IDS[0]))
	var wave: Dictionary = reg.get_card(StringName(IDS[1]))
	var thunder: Dictionary = reg.get_card(StringName(IDS[2]))
	var reef: Dictionary = reg.get_card(StringName(IDS[3]))
	check("常世卡 compound.enabled=false 且未改原参数", not bool(calm.get("compound", {}).get("enabled", true)) and (calm.get("chips", []) as Array).is_empty())
	check("注册器保留 power_trip_threshold_cap_pct=60", is_equal_approx(float(thunder.get("power_trip_threshold_cap_pct", 0.0)), 60.0))
	check("原始单卡芯片参数保持冻结", int(wave.chips[0].params.burst_count) == 2 and is_equal_approx(float(thunder.chips[0].params.value), -30.0) and is_equal_approx(float(reef.chips[1].params.value), 0.25))
	var pol := reg.get_compound_policy()
	check("compound_policy 阈值与曲线符合规格且怒海终局复合配置入册", int(pol.max_cards) == 2 and bool(pol.peak_only) and int(pol.min_day) == 10 and is_equal_approx(float(pol.probability_curve["12"]), 0.5) and is_equal_approx(float(pol.probability_curve["15"]), 0.75) and is_equal_approx(float(pol.probability_curve["18"]), 1.0) and pol.get("standard_finale_difficulty_ids", []) == ["lunatic"] and is_equal_approx(float(pol.get("standard_finale_chance", 0.0)), 1.0))
	check("compound_policy 缺省可选字段向后兼容为空数组与 0.0", WeatherCardRegistry.normalize_compound_policy({}).get("standard_finale_difficulty_ids", null) == [] and is_equal_approx(float(WeatherCardRegistry.normalize_compound_policy({}).get("standard_finale_chance", -1.0)), 0.0))

	var forced_policy := pol.duplicate(true)
	forced_policy["probability_curve"] = {"1": 1.0}
	forced_policy["min_day"] = 1
	forced_policy["peak_only"] = false
	for diff_id: String in ["normal", "easy", "hard"]:
		var reg_d := _clean_registry()
		reg_d.set_compound_policy_for_test(forced_policy)
		var ws_d := WeatherSystem.new()
		ws_d.setup(null, null, reg_d, 8888)
		ws_d.set_voyage_context("standard", 9, 3, diff_id)
		var diff_zero := true
		for d: int in range(1, 10):
			ws_d.draw_forecast(d)
			if ws_d.get_forecast_card_ids().size() != 1 or ws_d.get_forecast_secondary_id() != &"" or not is_zero_approx(ws_d.compound_probability_for_day(d)):
				diff_zero = false
		check("标准模式 %s D1-D9 即使复合曲线拉满也严格 0 副卡" % diff_id, diff_zero)
		ws_d.dispose()

	# 怒海 D1-D8 保持 0 副卡；仅 D9 终局夜确定性触发合法复合海况且同日幂等
	var reg_l := _clean_registry()
	var ws_l := WeatherSystem.new()
	ws_l.setup(null, null, reg_l, 8888)
	ws_l.set_voyage_context("standard", 9, 3, "lunatic")
	var lun_early_zero := true
	for dl: int in range(1, 9):
		ws_l.draw_forecast(dl)
		if ws_l.get_forecast_card_ids().size() != 1 or ws_l.get_forecast_secondary_id() != &"":
			lun_early_zero = false
	check("标准模式 lunatic D1-D8 严格 0 副卡", lun_early_zero)
	ws_l.draw_forecast(9)
	var l_ids_1: Array[StringName] = ws_l.get_forecast_card_ids()
	var l_sec: StringName = ws_l.get_forecast_secondary_id()
	ws_l.draw_forecast(9)
	var l_ids_2: Array[StringName] = ws_l.get_forecast_card_ids()
	var ws_l2 := WeatherSystem.new()
	ws_l2.setup(null, null, _clean_registry(), 8888)
	ws_l2.set_voyage_context("standard", 9, 3, "lunatic")
	ws_l2.draw_forecast(9)
	var lun_d9_ok: bool = ws_l.is_compound_forecast() and l_ids_1.size() == 2 and l_sec != &"" and l_sec != ws_l.get_forecast_card_id() \
		and WeatherCardRegistry.are_compound_pair_compatible(ws_l.get_forecast_card(), reg_l.get_card(l_sec)) \
		and is_equal_approx(ws_l.compound_probability_for_day(9), 1.0) \
		and l_ids_1 == l_ids_2 and l_ids_1 == ws_l2.get_forecast_card_ids() \
		and int(ws_l.get("_compound_history").size()) == 1
	check("标准模式 lunatic 仅 D9 终局夜触发合法复合且同日重抽/跨实例幂等确定", lun_d9_ok)
	ws_l2.dispose()
	ws_l.dispose()

	var ws_end := WeatherSystem.new()
	ws_end.setup(null, null, reg, 9999)
	ws_end.set_voyage_context("endless", 9, 3)
	var official_policy_no_roll: Dictionary = pol.duplicate(true)
	official_policy_no_roll["probability_curve"] = {"12": 1.0, "15": 1.0, "18": 1.0}
	reg.set_compound_policy_for_test(official_policy_no_roll)
	var endless_early_zero := true
	for d2: int in range(1, 12):
		ws_end.draw_forecast(d2)
		if ws_end.get_forecast_secondary_id() != &"":
			endless_early_zero = false
	check("直接无尽 D1-D11 严格 0 副卡（含 D10-D11）", endless_early_zero)

	reg.set_compound_policy_for_test(official_policy_no_roll)
	var w12a := WeatherSystem.new()
	var w12b := WeatherSystem.new()
	w12a.setup(null, null, _clean_registry(), 4242)
	w12b.setup(null, null, _clean_registry(), 4242)
	w12a.set_voyage_context("endless", 9, 3)
	w12b.set_voyage_context("endless", 9, 3)
	var det_ok := true
	for d3: int in [12, 15, 18]:
		w12a.draw_forecast(d3)
		w12b.draw_forecast(d3)
		if w12a.get_forecast_card_ids() != w12b.get_forecast_card_ids():
			det_ok = false
	check("D12/D15/D18 同种子跨实例抽取完全确定", det_ok and is_equal_approx(w12a.compound_probability_for_day(12), 0.5) and is_equal_approx(w12a.compound_probability_for_day(15), 0.75) and is_equal_approx(w12a.compound_probability_for_day(18), 1.0))

	# D12/D15/D18 必出复合曲线验证（强制 100% 概率，不改原始 JSON）
	var reg_p := _clean_registry()
	var p3: Dictionary = reg_p.get_compound_policy()
	p3["probability_curve"] = {"12": 1.0}
	reg_p.set_compound_policy_for_test(p3)
	var wp := WeatherSystem.new()
	wp.setup(null, null, reg_p, 13579)
	wp.set_voyage_context("endless", 9, 3)
	var all_three_comp := true
	for day_p: int in [12, 15, 18]:
		wp.draw_forecast(day_p)
		if not wp.is_compound_forecast():
			all_three_comp = false
	check("概率 100% 曲线驱动下 D12/D15/D18 均确定性复合", all_three_comp)
	wp.dispose()
	ws_end.dispose()
	w12a.dispose()
	w12b.dispose()


func _test_pairs_conflicts_cooldown_and_virtual() -> void:
	var pairs: Array = [[IDS[1], IDS[2]], [IDS[1], IDS[3]], [IDS[2], IDS[3]]]
	var ws := WeatherSystem.new()
	ws.setup(null, null, _clean_registry(), 777)
	ws.set_voyage_context("endless", 9, 3)
	ws.draw_forecast(12)
	var pair_ok := true
	var main_preserved := true
	for p: Array in pairs:
		if not ws.override_forecast_pair(StringName(p[0]), StringName(p[1])) or ws.get_forecast_secondary_id() != StringName(p[1]) or ws.get_forecast_card_id() != StringName(p[0]):
			pair_ok = false
		if not ws.override_forecast_pair(StringName(p[1]), StringName(p[0])) or ws.get_forecast_secondary_id() != StringName(p[0]) or ws.get_forecast_card_id() != StringName(p[1]):
			pair_ok = false
			main_preserved = false
	check("3 组官方复合海况正反主副顺序均合法且主卡 API 保持首参数", pair_ok and main_preserved)
	check("暗涌不可复合、同卡不可复合", not ws.override_forecast_pair(StringName(IDS[0]), StringName(IDS[1])) and not ws.override_forecast_pair(StringName(IDS[1]), StringName(IDS[1])))
	ws.override_forecast(StringName(IDS[1]))
	check("override_forecast 单卡覆盖清除副卡且只读多卡接口兼容", not ws.is_compound_forecast() and ws.get_forecast_card_ids().size() == 1 and ws.get_forecast_card_id() == StringName(IDS[1]))

	# 互斥标签与未声明 compound 的旧卡
	var va: Dictionary = {"id": "virt_a", "name": "虚甲", "min_day": 1, "weight": 50, "compound": {"enabled": true, "exclusive_tags": ["zone_tag"]}, "chips": []}
	var vb: Dictionary = {"id": "virt_b", "name": "虚乙", "min_day": 1, "weight": 50, "compound": {"enabled": true, "conflict_tags": ["zone_tag"]}, "chips": []}
	var vc: Dictionary = {"id": "virt_c", "name": "旧虚卡", "min_day": 1, "weight": 50, "chips": []}
	var vr := WeatherCardRegistry.new()
	vr.load_from_array([va, vb, vc])
	check("虚构互斥卡标签冲突拒绝、未声明 compound 默认不复合", not WeatherCardRegistry.are_compound_pair_compatible(vr.get_card(&"virt_a"), vr.get_card(&"virt_b")) and not WeatherCardRegistry.are_compound_pair_compatible(vr.get_card(&"virt_a"), vr.get_card(&"virt_c")))
	var wsv := WeatherSystem.new()
	wsv.setup(null, null, vr, 1001)
	wsv.set_voyage_context("endless", 9, 3)
	var pv: Dictionary = vr.get_compound_policy()
	pv["probability_curve"] = {"12": 1.0}
	vr.set_compound_policy_for_test(pv)
	wsv.draw_forecast(12)
	check("旧虚构单卡即便作为预告主卡也保持仅单卡运行", wsv.get_forecast_secondary_id() == &"")

	# 冷却：全局冷却天数 + 组合重复冷却均按天推进且不会永久锁死唯一组合
	var vx: Dictionary = {"id": "virt_x", "name": "虚丙", "min_day": 1, "weight": 50, "compound": {"enabled": true}, "chips": []}
	var vy: Dictionary = {"id": "virt_y", "name": "虚丁", "min_day": 1, "weight": 50, "compound": {"enabled": true}, "chips": []}
	var r_cd := WeatherCardRegistry.new()
	r_cd.load_from_array([vx, vy])
	r_cd.set_compound_policy_for_test({"min_day": 1, "peak_only": false, "cooldown_days": 2, "repeat_pair_cooldown": 1, "probability_curve": {"1": 1.0}})
	var wcd := WeatherSystem.new()
	wcd.setup(null, null, r_cd, 2024)
	wcd.set_voyage_context("endless", 9, 3)
	wcd.draw_forecast(10)
	var first_comp := wcd.is_compound_forecast()
	wcd.draw_forecast(11)
	var cd_blocked := not wcd.is_compound_forecast()
	wcd.draw_forecast(12)
	var pair_cd_blocked := not wcd.is_compound_forecast()
	wcd.draw_forecast(13)
	check("组合冷却：cooldown_days 阻断相邻冷却日，repeat_pair_cooldown 阻断次日同组合且之后恢复", first_comp and cd_blocked and pair_cd_blocked and wcd.is_compound_forecast())

	# 零有效权重副卡不复活（weight_stat_key 被修正为 0）
	var g := _spawn(51001)
	g._cycle.day_index = 12
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._weather.set_voyage_context("endless", 9, 3)
	var zw_card: Dictionary = {"id": "virt_zero_w", "name": "虚零权", "min_day": 1, "weight": 50, "weight_stat_key": "test_secondary_weight_mult", "compound": {"enabled": true}, "chips": []}
	var pr_card: Dictionary = {"id": "virt_main_p", "name": "虚主卡", "min_day": 1, "weight": 100, "compound": {"enabled": true}, "chips": []}
	var rz := WeatherCardRegistry.new()
	rz.load_from_array([pr_card, zw_card])
	rz.set_compound_policy_for_test({"min_day": 10, "peak_only": true, "cooldown_days": 0, "repeat_pair_cooldown": 0, "probability_curve": {"12": 1.0}})
	g._weather.get_registry().clear()
	g._weather._registry = rz
	g._flood.set_stat_modifier(&"test_zero_w", StringName("test_secondary_weight_mult"), ModifierStack.Op.MULT, -1.0)
	g._weather.draw_forecast(12)
	check("有效权重被修正为 0 的卡不可作为副卡复活", g._weather.get_forecast_secondary_id() == &"")
	g._flood.remove_stat_modifiers_by_source(&"test_zero_w")

	# 虚构复合卡数据覆写驱动零代码特化
	var vf1: Dictionary = {
		"id": "virt_burst_x", "name": "虚浪卡", "min_day": 1, "weight": 50, "power_trip_threshold_cap_pct": 70.0,
		"compound": {"enabled": true, "chip_param_overrides": {"periodic_hazard_burst": {"burst_count": 1, "interval_sec": 19.0, "strict_prefer_kind": true}}},
		"chips": [{"type": "periodic_hazard_burst", "params": {"first_delay_sec": 8.0, "interval_sec": 30.0, "burst_count": 3, "prefer_kind": "window_breach", "warning_lead_sec": 3.0}}],
	}
	var vf2: Dictionary = {
		"id": "virt_leak_y", "name": "虚漏卡", "min_day": 1, "weight": 50,
		"compound": {"enabled": true, "stat_param_overrides": {"leak_inflow_rate": 0.12}},
		"chips": [{"type": "stat_modifier", "params": {"target": "flood", "stat_key": "leak_inflow_rate", "op": "MULT", "value": 0.4}}],
	}
	var rvf := WeatherCardRegistry.new()
	rvf.load_from_array([vf1, vf2])
	g._weather._registry = rvf
	g._weather.set_voyage_context("endless", 9, 3)
	g._weather.override_forecast_pair(&"virt_burst_x", &"virt_leak_y")
	g._cycle.force_next_phase()
	var eff_cards: Array[Dictionary] = g._weather.get_active_effective_cards()
	var found_b1 := false
	var found_s012 := false
	for ec: Dictionary in eff_cards:
		for ch: Dictionary in (ec.get("chips", []) as Array):
			if str(ch.type) == "periodic_hazard_burst" and int(ch.params.burst_count) == 1 and is_equal_approx(float(ch.params.interval_sec), 19.0):
				found_b1 = true
			if str(ch.type) == "stat_modifier" and is_equal_approx(float(ch.params.value), 0.12):
				found_s012 = true
	var stat_entries: Array[Dictionary] = g._flood.get_stat_modifier_stack().entries_for(&"leak_inflow_rate")
	check("虚构复合卡通过 chip/stat 覆写零代码改变当夜副本", found_b1 and found_s012 and stat_entries.size() == 1 and is_equal_approx(float(stat_entries[0].value), 0.12))
	# 确认原始卡未被覆写篡改
	check("当夜副本覆写不篡改注册器原始卡配置", int(rvf.get_card(&"virt_burst_x").chips[0].params.burst_count) == 3 and is_equal_approx(float(rvf.get_card(&"virt_leak_y").chips[0].params.value), 0.4))
	_free_weather(g)
	g.free()


func _free_weather(g: Node) -> void:
	g._weather.deactivate_night()


func _test_single_structured_warning_and_clone_rng() -> void:
	var g := _spawn(52001)
	g._cycle.force_next_phase()
	var w: WeatherSystem = g._weather
	var hz: HazardManager = g._hazards
	var fl: FloodSystem = g._flood
	w.override_forecast(StringName(IDS[1]))
	w.activate_night(1)
	_legacy_warn_count = 0
	for i: int in range(51):
		w.tick(0.1) # t=5.1s
	var warns5: Array[Dictionary] = w.get_structured_warnings()
	var wave_targets: Array[Vector2i] = []
	for ww: Dictionary in warns5:
		if str(ww.get("visual", "")) == "wave":
			wave_targets.append(ww["target_cell"])
	check("巨浪提前 5s 输出结构化舷窗预警且带分舱/楼层/舷侧", not wave_targets.is_empty() and warns5[0].has("warning_id") and warns5[0].has("compartment_id") and str(warns5[0].location_label) != "" and float(warns5[0].remaining_sec) > 4.0 and float(warns5[0].remaining_sec) < 5.1)
	check("保留原 3s 旧预警信号（t=5.1s 时尚未发旧信号）", _legacy_warn_count == 0)
	var wr0: int = w.get_weather_rng().state
	var hr0: int = hz.get("_rng").state
	var active_before_pred: int = hz.get_active_count()
	for i2: int in range(5):
		w.get_structured_warnings()
		hz.preview_directed_burst(2, "window_breach", w.get_weather_rng().state)
	check("只读克隆预测零污染主天气 RNG/危机 RNG/并发槽", w.get_weather_rng().state == wr0 and hz.get("_rng").state == hr0 and hz.get_active_count() == active_before_pred)
	for i3: int in range(20):
		w.tick(0.1) # t=7.1s
	check("原 3s 预警在 7.1s 正常发出", _legacy_warn_count == 1)
	for i4: int in range(31):
		w.tick(0.1) # t=10.2s
	var actual_win: Array[Vector2i] = []
	for hv: Variant in hz.get_active_hazards():
		var hh: Interactable = hv as Interactable
		if hh.get_kind() == &"window_threat":
			actual_win.append(hh.get_cell())
	actual_win.sort()
	wave_targets.sort()
	check("5s 克隆预测舷窗目标与 10s 真实破窗落点一致", wave_targets == actual_win)

	# 雷暴预警电源区且全保护时不虚构目标
	w.deactivate_night()
	w.override_forecast(StringName(IDS[2]))
	w.activate_night(1)
	for i5: int in range(91):
		w.tick(0.1) # t=9.1s -> rem=4.9
	var sw: Array[Dictionary] = w.get_structured_warnings()
	var all_in_surge := not sw.is_empty()
	for s_w: Dictionary in sw:
		if str(s_w.get("visual", "")) != "surge" or not fl.get_surge_candidates().has(s_w.get("target_cell", Vector2i(-1, -1))):
			all_in_surge = false
	check("雷暴 5s 预警标记真实电源候选区（建议保电）", all_in_surge and str(sw[0].get("recommended_command", "")) == "power")
	for sc: Vector2i in fl.get_power_source_cells():
		fl._circuits[sc] = 10.0
	fl._distribute()
	w.tick(0.01)
	var prot_warn_left := false
	for pw2: Dictionary in w.get_structured_warnings():
		if str(pw2.get("visual", "")) == "surge":
			prot_warn_left = true
	check("电源全部受保护时不虚构击穿目标预警", not prot_warn_left)

	# 暗礁入夜底舱高亮且无独立刷洞计时器
	w.deactivate_night()
	w.override_forecast(StringName(IDS[3]))
	w.activate_night(1)
	var rw: Array[Dictionary] = w.get_structured_warnings()
	var reef_found := false
	for rwi: Dictionary in rw:
		if str(rwi.get("type", "")) == "reef_pressure" and bool(rwi.get("persistent", false)):
			reef_found = true
	check("暗礁入夜即高亮底层承压区且不新增周期刷洞计时器", reef_found and w.get_chip_runtimes().is_empty())

	# 平稳卡只暴露真实局部险情
	w.deactivate_night()
	fl.set_level_at(fl.get_compartments()[0].cells[0], 75.0)
	w.override_forecast(StringName(IDS[0]))
	w.activate_night(1)
	var cw: Array[Dictionary] = w.get_structured_warnings()
	var calm_only_real := cw.size() == 1 and str(cw[0].type) == "local_risk" and str(cw[0].certainty) == "实测"
	check("平稳海况不造假事件仅暴露真实局部高水位险情", calm_only_real)
	_free_weather(g)
	g.free()


func _test_compound_effective_guards_and_snapshot() -> void:
	var g := _spawn(53001, "lunatic")
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._cycle.day_index = 12
	g._sync_voyage()
	# 只抽一次白昼预告，避免冷却历史干扰强制对；使用 override_pair 做精确配对
	g._weather.override_forecast_pair(StringName(IDS[1]), StringName(IDS[2]))
	g._cycle.force_next_phase()
	var w: WeatherSystem = g._weather
	var fl: FloodSystem = g._flood
	var hz: HazardManager = g._hazards
	check("复合入夜后主卡 ID API 保持主卡且多卡接口为 2 张", w.get_active_card_id() == StringName(IDS[1]) and w.get_active_card_ids().size() == 2 and w.is_compound_active())
	var rain_sources_count: int = fl.get("_exposed_roof_inflow_sources").size()
	check("雷暴副卡时跳闸裸值 45%/上限 60% 且雨源仅一份", is_equal_approx(fl.get_effective_power_trip_threshold_pct(), 45.0) and is_equal_approx(fl.get_power_trip_threshold_cap_pct(), 60.0) and rain_sources_count == 1)

	# 正反差幂次：主副颠倒后有效芯片参数与雨源一致
	var norm_params := func(ids: Array[StringName]) -> Array:
		var out: Array = []
		for cid: StringName in ids:
			var c := w.get_effective_card(cid)
			out.append([String(cid), c.get("chips", [])])
		out.sort_custom(func(a: Array, b: Array) -> bool: return str(a[0]) < str(b[0]))
		return out
	var params_forward: Array = norm_params.call(w.get_active_card_ids())
	w.deactivate_night()
	w.override_forecast_pair(StringName(IDS[2]), StringName(IDS[1]))
	w.activate_night(12)
	var params_reverse: Array = norm_params.call(w.get_active_card_ids())
	check("复合压力参数不依赖主副顺序", params_forward == params_reverse and fl.get("_exposed_roof_inflow_sources").size() == 1)

	# 暗礁 +15% 与底层 ×2 覆写核验
	w.deactivate_night()
	w.override_forecast_pair(StringName(IDS[1]), StringName(IDS[3]))
	w.activate_night(12)
	var reef_mult_found := false
	for entry: Dictionary in fl.get_stat_modifier_stack().entries_for(&"leak_inflow_rate"):
		if is_equal_approx(float(entry.value), 0.15):
			reef_mult_found = true
	var bias2_found := false
	for b: Dictionary in hz.get_target_biases():
		if str(b.get("zone", "")) == "bottom_deck" and is_equal_approx(float(b.get("weight_multiplier", 0.0)), 2.0):
			bias2_found = true
	check("复合暗礁漏率覆写为 +15% 且底层权重 ×2", reef_mult_found and bias2_found)

	# 复合巨浪无合法舷窗时绝不回退普通破洞
	w.deactivate_night()
	hz.clear_all_hazards()
	fl.clear_leaks()
	w.override_forecast_pair(StringName(IDS[1]), StringName(IDS[3]))
	w.activate_night(12)
	hz._max_active = 20
	for wc: Vector2i in hz.get_window_cells():
		if hz._is_outermost_window(wc):
			hz._spawn_at_with_cap(&"window_threat", wc, 50)
	check("严格巨浪测试前置：真实窗口候选池确已为空", (hz._gather_window_candidates() as Array).is_empty())
	# 清空非窗口漏水只保留舷窗占位，若原候选池已空则直接验证
	var leak_before := 0
	for hh: Interactable in hz.get_active_hazards():
		if hh.get_kind() == &"leak":
			leak_before += 1
	var wave_rt: Dictionary = {}
	for rt: Dictionary in w.get_chip_runtimes():
		if str(rt.get("type", "")) == WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST:
			wave_rt = rt
	check("严格巨浪测试前置：周期巨浪运行器存在", not wave_rt.is_empty())
	w._execute_periodic_chip(str(wave_rt["type"]), wave_rt["params"], str(wave_rt.get("role", "primary")))
	var leak_after := 0
	for hh2: Interactable in hz.get_active_hazards():
		if hh2.get_kind() == &"leak":
			leak_after += 1
	check("复合巨浪 strict_prefer_kind 且无舷窗候选时不回退普通破洞", int(wave_rt.get("params", {}).get("strict_prefer_kind", false)) and leak_after == leak_before)

	# 并发上限：活动危机不超过 max_active
	hz.clear_all_hazards()
	fl.clear_leaks()
	var real_max: int = hz.get_max_active()
	hz._max_active = 3
	for i6: int in range(3):
		var placed := false
		for c6: Vector2i in fl.get_compartments()[0].cells:
			if g._grid.get_cell_type(c6) == GridModel.CellType.FLOOR and hz.get("_active") is Array and hz._spawn_at_with_cap(&"leak", c6, 3):
				placed = true
				break
		if not placed:
			break
	var before_full_n := hz.get_active_count()
	w._execute_periodic_chip(WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST, wave_rt["params"], str(wave_rt.get("role", "primary")))
	check("满并发测试前置：活动危机起始确已占满 max_active 上限", before_full_n == hz.get_max_active() and before_full_n == 3)
	check("复合爆发严格服从 max(0, max_active-active) 不临时扩并发", hz.get_active_count() <= hz.get_max_active() and hz.get_active_count() == before_full_n)
	hz._max_active = real_max

	# 跨类重击最小间隔 >=6s、同帧不双爆
	hz.clear_all_hazards()
	fl.clear_leaks()
	w.deactivate_night()
	w.override_forecast_pair(StringName(IDS[1]), StringName(IDS[2]))
	w.activate_night(12)
	var max_seen := 0
	for step: int in range(360):
		w.tick(0.1)
		max_seen = maxi(max_seen, hz.get_active_count())
	var impacts: Array[Dictionary] = w.get_compound_impact_log()
	var gap_ok := impacts.size() >= 2
	var wave_exec_le1 := true
	for ii: int in range(impacts.size()):
		var imp: Dictionary = impacts[ii]
		if str(imp.get("chip_type", "")) == WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST and int(imp.get("executed", 0)) > 1:
			wave_exec_le1 = false
		if ii > 0 and float(imp.get("time_sec", 0.0)) - float(impacts[ii - 1].get("time_sec", 0.0)) < 5.999:
			gap_ok = false
	var surge_log_found := false
	var surge_stats_ok := false
	for imp_s: Dictionary in impacts:
		if str(imp_s.get("chip_type", "")) == WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE:
			surge_log_found = true
			if imp_s.has("trigger_count") and imp_s.has("candidate_count") and imp_s.has("hit_count") and imp_s.has("trip_count") \
					and int(imp_s.get("trigger_count", 0)) >= 1 and int(imp_s.get("candidate_count", -1)) >= 0 \
					and int(imp_s.get("trip_count", 99)) <= int(imp_s.get("hit_count", -1)) and int(imp_s.get("executed", 0)) >= 1:
				surge_stats_ok = true
	check("脉冲调度日志区分触发/候选/命中/跳闸计数且不再恒记 0", surge_log_found and surge_stats_ok)
	check("异类重击间隔 >=6.0s 且同帧无双爆、复合巨浪每次 <=1 处", gap_ok and wave_exec_le1 and max_seen <= hz.get_max_active())

	# 黎明清零与复合快照/标准模式拒绝副卡字段
	var snap: Dictionary = w.export_state()
	w.import_state(snap)
	var exp_a: String = JSON.stringify(w.export_state(), "", true)
	w.import_state(snap)
	var exp_b: String = JSON.stringify(w.export_state(), "", true)
	check("复合快照重复导入幂等且副卡/周期计时恢复", exp_a == exp_b and w.get_active_secondary_id() == StringName(IDS[2]) and w.get_chip_runtimes().size() == 2)
	var ws_forge := WeatherSystem.new()
	ws_forge.setup(fl, hz, w.get_registry(), 999)
	ws_forge.set_voyage_context("standard", 9, 3, "normal")
	var forged := snap.duplicate(true)
	forged["voyage_mode"] = "endless"
	ws_forge.import_state(forged)
	var sec_forged_str := str(snap.get("active_secondary_id", ""))
	var runtimes_clean_on_forge := true
	for rtf: Dictionary in ws_forge.get_chip_runtimes():
		if str(rtf.get("card_id", "")) == sec_forged_str:
			runtimes_clean_on_forge = false
	check("标准模式上下文读入伪造复合副卡字段拒绝激活副卡且清空副卡运行器", ws_forge.get_active_secondary_id() == &"" and ws_forge.get_active_card_ids().size() <= 1 and runtimes_clean_on_forge)
	var log_base_n: int = ws_forge.get_compound_impact_log().size()
	for step_f: int in range(300):
		ws_forge.tick(0.1)
	var sec_impacts_after_30s := 0
	var full_imp_after: Array[Dictionary] = ws_forge.get_compound_impact_log()
	for idx_f: int in range(log_base_n, full_imp_after.size()):
		var imp_f: Dictionary = full_imp_after[idx_f]
		if str(imp_f.get("card_id", "")) == sec_forged_str:
			sec_impacts_after_30s += 1
	check("标准模式拒绝副卡后推进 30s 零副卡冲击/脉冲触发", sec_impacts_after_30s == 0)
	ws_forge.dispose()
	w.deactivate_night()
	check("黎明/停用后复合修饰、偏置、雨源与活动卡全清", not w.is_active() and w.get_active_card_ids().is_empty() and fl.get("_exposed_roof_inflow_sources").is_empty() and hz.get_target_biases().is_empty())

	# 主板源码零硬编码 ID 与零裸随机扫描
	var clean_src := true
	for path: String in ["res://core/weather_system.gd", "res://core/weather_card_registry.gd"]:
		var text := FileAccess.get_file_as_string(path)
		for tok: String in IDS + ["randf(", "randi("]:
			if text.contains(tok):
				clean_src = false
	check("WeatherSystem/注册器源码零正式天气 ID 硬编码、零裸随机函数", clean_src)
	g.free()



func _test_standard_lunatic_finale_night_and_forgery() -> void:
	var g := _spawn(53109, "lunatic")
	g.voyage.voyage_mode = "standard"
	g.voyage.has_won_standard = false
	g._cycle.day_index = 9
	g.apply_difficulty("lunatic")
	g._sync_voyage()
	var w: WeatherSystem = g._weather
	w.draw_forecast(9)
	var fc_ids: Array[StringName] = w.get_forecast_card_ids()
	check("标准 lunatic D9 白昼预报即确定主副两张合法卡", w.is_compound_forecast() and fc_ids.size() == 2 and w.get_forecast_secondary_id() != &"" and w.get_forecast_secondary_id() != w.get_forecast_card_id())
	g._cycle.force_next_phase()
	var hz: HazardManager = g._hazards
	var uses_st: Dictionary = g._crew.get_emergency_command_status()
	check("标准 lunatic D9 入夜复合生效且应急指挥自动配发 3 次", w.is_compound_active() and w.get_active_card_ids().size() == 2 and int(uses_st.get("uses_max", 0)) == 3 and int(uses_st.get("uses_remaining", 0)) == 3)

	var max_seen: int = 0
	for step: int in range(360):
		w.tick(0.1)
		max_seen = maxi(max_seen, hz.get_active_count())
	var impacts: Array[Dictionary] = w.get_compound_impact_log()
	var gap_ok: bool = impacts.size() >= 2
	var wave_exec_le1: bool = true
	for ii: int in range(impacts.size()):
		var imp: Dictionary = impacts[ii]
		if str(imp.get("chip_type", "")) == WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST and int(imp.get("executed", 0)) > 1:
			wave_exec_le1 = false
		if ii > 0 and float(imp.get("time_sec", 0.0)) - float(impacts[ii - 1].get("time_sec", 0.0)) < 5.999:
			gap_ok = false
	check("标准 lunatic D9 复用 21b 护栏：跨类间隔 >=6s、单波 <=1 处、并发不超上限", gap_ok and wave_exec_le1 and max_seen <= hz.get_max_active())

	var snap_d9: Dictionary = w.export_state()
	var rt_before_n: int = w.get_chip_runtimes().size()
	w.import_state(snap_d9)
	var idem_a: String = JSON.stringify(w.export_state(), "", true)
	w.import_state(snap_d9)
	var idem_b: String = JSON.stringify(w.export_state(), "", true)
	check("标准 lunatic D9 复合快照读入保留合法副卡且重复读档幂等", w.get_active_secondary_id() != &"" and w.get_active_card_ids().size() == 2 and w.get_chip_runtimes().size() == rt_before_n and idem_a == idem_b)
	_free_weather(g)
	g.free()

	var sec_id: String = str(snap_d9.get("active_secondary_id", ""))
	var forged_base: Dictionary = snap_d9.duplicate(true)
	forged_base["voyage_mode"] = "standard"
	var forged_rts: Array = forged_base.get("chip_runtimes", []).duplicate(true)
	forged_rts.append({"card_id": sec_id, "index": 0, "type": WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST, "remaining_sec": 5.0, "params": {}, "role": "secondary"})
	forged_base["chip_runtimes"] = forged_rts

	var clean_cases: Array[Dictionary] = [
		{"mode": "standard", "diff": "normal", "day": 9},
		{"mode": "standard", "diff": "easy", "day": 9},
		{"mode": "standard", "diff": "hard", "day": 9},
		{"mode": "standard", "diff": "lunatic", "day": 1},
		{"mode": "standard", "diff": "lunatic", "day": 8},
	]
	for cc: Dictionary in clean_cases:
		var wf := WeatherSystem.new()
		wf.setup(null, null, _clean_registry(), 999)
		wf.set_voyage_context(str(cc["mode"]), 9, 3, str(cc["diff"]))
		var fd: Dictionary = forged_base.duplicate(true)
		fd["current_day"] = int(cc["day"])
		wf.import_state(fd)
		var no_sec_rt := true
		for rt: Dictionary in wf.get_chip_runtimes():
			if str(rt.get("card_id", "")) == sec_id or str(rt.get("role", "")) == "secondary":
				no_sec_rt = false
		var log_base: int = wf.get_compound_impact_log().size()
		for st: int in range(300):
			wf.tick(0.1)
		var sec_imp: int = 0
		var full_log: Array[Dictionary] = wf.get_compound_impact_log()
		for li: int in range(log_base, full_log.size()):
			if str(full_log[li].get("card_id", "")) == sec_id:
				sec_imp += 1
		check("读入伪造副卡彻底清洗副卡与运行器：%s D%d" % [str(cc["diff"]), int(cc["day"])],
			wf.get_active_secondary_id() == &"" and wf.get_forecast_secondary_id() == &"" and wf.get_active_card_ids().size() <= 1 and no_sec_rt and sec_imp == 0)
		wf.dispose()
