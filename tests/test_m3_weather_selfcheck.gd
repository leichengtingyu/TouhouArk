extends Node
## M3 Step 1 专项无头自检：夜间灾害天气卡带系统 + SUMMARY 顶栏降噪。
##
## 用法：godot --headless --path <项目目录> res://tests/test_m3_weather_selfcheck.tscn

const VIEWPORT_SIZE: Vector2 = Vector2(768.0, 640.0)

var _passed: int = 0
var _failed: int = 0
var _forecast_events: Array[Dictionary] = []
var _state_events: Array[Dictionary] = []
var _warning_events: Array[Dictionary] = []


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	EventBus.weather_forecast_changed.connect(_on_forecast_changed)
	EventBus.weather_state_changed.connect(_on_state_changed)
	EventBus.weather_warning.connect(_on_warning)

	_test_schema_validation_and_fault_tolerance()
	_test_seeded_rng_determinism_and_min_day_filter()
	_test_virtual_card_zero_code_decoupling()
	_test_versioned_snapshot_roundtrip()
	_test_hud_weather_and_summary_denoise()
	_test_upper_window_breach_and_top_deck_surge()
	_test_exposed_roof_inflow_and_gravity_seepage()
	_test_night_preview_cleanup_and_weather_badge_unclipped()
	_test_debug_panel()
	_test_source_code_redline_audit()

	_test_baton21b_contract_extensions()
	if EventBus.weather_forecast_changed.is_connected(_on_forecast_changed):
		EventBus.weather_forecast_changed.disconnect(_on_forecast_changed)
	if EventBus.weather_state_changed.is_connected(_on_state_changed):
		EventBus.weather_state_changed.disconnect(_on_state_changed)
	if EventBus.weather_warning.is_connected(_on_warning):
		EventBus.weather_warning.disconnect(_on_warning)

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _on_forecast_changed(card_id: StringName, card_data: Dictionary) -> void:
	_forecast_events.append({"id": card_id, "data": card_data})


func _on_state_changed(active: bool, card_id: StringName, card_data: Dictionary) -> void:
	_state_events.append({"active": active, "id": card_id, "data": card_data})


func _on_warning(warning_text: String, card_id: StringName, duration_sec: float) -> void:
	_warning_events.append({"text": warning_text, "id": card_id, "duration": duration_sec})


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % label)


func _spawn_sandbox() -> Node:
	var packed: PackedScene = load("res://scenes/m2_sandbox.tscn") as PackedScene
	if packed == null:
		return null
	var sandbox: Node = packed.instantiate()
	add_child(sandbox)
	return sandbox


# —— 1. Schema 校验与容错 ——

func _test_schema_validation_and_fault_tolerance() -> void:
	print("[m3.1 天气卡带 Schema 校验与容错]")
	var reg: WeatherCardRegistry = WeatherCardRegistry.new()
	_check("成功加载 data/weather_cards.json", reg.load_from_file())
	_check("首批正式天气卡数量严格为 4 张", reg.get_card_count() == 4)
	_check("9D 巨浪袭舷第 4 夜起进入自然天气池", int(reg.get_card(&"rogue_wave").get("min_day", 0)) == 4)

	var all_cards: Array[Dictionary] = reg.get_all_cards()
	var day1_count: int = 0
	var all_valid_fields: bool = true
	for card: Dictionary in all_cards:
		if String(card.get("id", "")) == "" or String(card.get("name", "")) == "" \
			or String(card.get("short_tag", "")) == "" or String(card.get("description", "")) == "" \
			or int(card.get("min_day", 0)) < 1 or float(card.get("weight", 0.0)) <= 0.0 \
			or not Color.html_is_valid(String(card.get("ui_color", ""))):
			all_valid_fields = false
		if int(card.get("min_day", 99)) <= 1:
			day1_count += 1
		for chip: Variant in card.get("chips", []) as Array:
			var chip_dict: Dictionary = chip as Dictionary
			if not WeatherCardRegistry.is_allowed_chip_type(str(chip_dict.get("type", ""))):
				all_valid_fields = false
	_check("4 张正式卡带字段与芯片白名单全部合法", all_valid_fields and day1_count >= 1)

	# 容错测试：非法权重、非法 min_day、非法芯片类型与坏参数自动过滤且不崩溃
	var fault_reg: WeatherCardRegistry = WeatherCardRegistry.new()
	var loaded_ok: bool = fault_reg.load_from_array([
		"not_a_dict",
		{"id": "bad_neg_weight", "name": "负权重", "min_day": 1, "weight": -5, "chips": []},
		{"id": "bad_zero_weight", "name": "零权重", "min_day": 1, "weight": 0, "chips": []},
		{"id": "bad_min_day", "name": "零天数", "min_day": 0, "weight": 10, "chips": []},
		{"id": "missing_name", "min_day": 1, "weight": 10, "chips": []},
		{
			"id": "valid_partial",
			"name": "部分非法芯片容错卡",
			"short_tag": "容错",
			"description": "保留合法芯片并剔除非法芯片",
			"min_day": 1,
			"weight": 20,
			"ui_color": "invalid_color",
			"chips": [
				{"type": "illegal_chip_xyz", "params": {}},
				{"type": "stat_modifier", "params": {"target": "unknown", "stat_key": "x", "op": "ADD", "value": 1.0}},
				{"type": "periodic_hazard_burst", "params": {"first_delay_sec": -2.0, "interval_sec": 5.0, "burst_count": 1, "prefer_kind": "any"}},
				{"type": "hazard_target_bias", "params": {"zone": "bottom_deck", "weight_multiplier": -1.0}},
				{"type": "stat_modifier", "params": {"target": "flood", "stat_key": "leak_inflow_rate", "op": "MULT", "value": 0.1}},
				12345,
			],
		},
	])
	_check("容错加载过滤非法卡带后仅保留 1 张合法卡", loaded_ok and fault_reg.get_card_count() == 1)
	var kept: Dictionary = fault_reg.get_card(&"valid_partial")
	_check("非法 ui_color 回退默认色，且 6 条混杂芯片仅保留 1 条合法芯片",
		not kept.is_empty() \
		and String(kept.get("ui_color", "")) == WeatherCardRegistry.DEFAULT_UI_COLOR \
		and (kept.get("chips", []) as Array).size() == 1)


# —— 2. 分域 Seeded RNG 确定性与 min_day 过滤 ——

func _test_seeded_rng_determinism_and_min_day_filter() -> void:
	print("[m3.2 分域 Seeded RNG 确定性与 min_day 过滤]")
	var reg: WeatherCardRegistry = WeatherCardRegistry.new()
	reg.load_from_file()

	var ws_a: WeatherSystem = WeatherSystem.new()
	var ws_b: WeatherSystem = WeatherSystem.new()
	ws_a.setup(null, null, reg, 424242)
	ws_b.setup(null, null, reg, 424242)

	# Day 1 仅抽取 min_day <= 1 的合法卡（无芯片）
	var day1_card: Dictionary = ws_a.draw_forecast(1)
	_check("Day 1 自然抽取 min_day <= 1 的合法卡（零 ID 硬编码）",
		not day1_card.is_empty() \
		and int(day1_card.get("min_day", 99)) <= 1 \
		and (day1_card.get("chips", []) as Array).is_empty())

	var all_match: bool = true
	var all_min_day_ok: bool = true
	for day: int in range(1, 15):
		var c_a: Dictionary = ws_a.draw_forecast(day)
		var c_b: Dictionary = ws_b.draw_forecast(day)
		if day % 3 == 0:
			_check("周期灾害天气保底 %d" % day, not (c_a.get("chips", []) as Array).is_empty())
		if (c_a.get("id", &"") as StringName) != (c_b.get("id", &"") as StringName):
			all_match = false
		if int(c_a.get("min_day", 99)) > day:
			all_min_day_ok = false
	_check("相同 (run_seed, day) 跨实例抽取 14 天结果 100% 一致", all_match)
	_check("所有天数抽取结果均严格满足 min_day <= day", all_min_day_ok)

	# Day 2 绝不抽到 min_day == 3 的卡带
	var ws_seed_scan: WeatherSystem = WeatherSystem.new()
	ws_seed_scan.setup(null, null, reg, 1)
	var day2_respects_min_day: bool = true
	for s: int in range(100, 140):
		ws_seed_scan.set_run_seed(s)
		var c2: Dictionary = ws_seed_scan.draw_forecast(2)
		if int(c2.get("min_day", 99)) > 2:
			day2_respects_min_day = false
			break
	_check("Day 2 在 40 个不同种子下绝不抽取 min_day > 2 卡带", day2_respects_min_day)


# —— 3. 虚构天气卡带 test_acid_squall 零代码真解耦验证 ——

func _test_virtual_card_zero_code_decoupling() -> void:
	print("[m3.3 虚构卡带 test_acid_squall 零代码全芯片解耦]")
	_forecast_events.clear()
	_state_events.clear()
	_warning_events.clear()

	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var player: Player = sandbox.get("_player") as Player
	var weather: WeatherSystem = sandbox.call("get_weather_system") as WeatherSystem

	# 搭建两层船体（底层 x=2..9, y=8 + 二层 x=3..8, y=5），用于检验 hazard_target_bias 底层加权
	economy.add_scrap(3000, &"test_setup")
	for x: int in [3, 2, 8, 9]:
		controller._try_expand_deck(Vector2i(x, 8))
	for x: int in range(3, 9):
		controller._try_build_upper_deck(Vector2i(x, 5))
	controller._try_build_ladder(Vector2i(5, 7))

	# 清空正式卡带并动态注入虚构测试卡 test_acid_squall（含全部 4 种芯片 + 1 条非法芯片）
	var reg: WeatherCardRegistry = weather.get_registry()
	reg.clear()
	var ok_inject: bool = reg.register_card_for_test({
		"id": "test_acid_squall",
		"name": "测试酸雾",
		"short_tag": "酸蚀脉冲",
		"description": "测试四芯片全挂载与容错过滤",
		"min_day": 1,
		"weight": 50,
		"ui_color": "#64D97B",
		"chips": [
			{
				"type": "stat_modifier",
				"params": {"target": "flood", "stat_key": "power_trip_threshold_pct", "op": "ADD", "value": -25.0}
			},
			{
				"type": "stat_modifier",
				"params": {"target": "flood", "stat_key": "leak_inflow_rate", "op": "MULT", "value": 0.40}
			},
			{
				"type": "periodic_hazard_burst",
				"params": {
					"first_delay_sec": 10.0,
					"interval_sec": 15.0,
					"burst_count": 2,
					"prefer_kind": "window_breach",
					"warning_lead_sec": 3.0,
					"warning_text": "测试酸雾逼近！即将破窗"
				}
			},
			{
				"type": "periodic_power_surge",
				"params": {
					"first_delay_sec": 12.0,
					"interval_sec": 20.0,
					"target_count": 1,
					"min_water_pct": 10.0,
					"warning_lead_sec": 3.0,
					"warning_text": "测试酸雾电磁脉冲！"
				}
			},
			{
				"type": "hazard_target_bias",
				"params": {"zone": "bottom_deck", "weight_multiplier": 3.0}
			},
			{
				"type": "bogus_invalid_chip",
				"params": {"foo": 123}
			},
		],
	})
	var acid_card: Dictionary = reg.get_card(&"test_acid_squall")
	_check("动态注入 test_acid_squall 成功且非法芯片被自动剔除（保留 5 条芯片）",
		ok_inject and (acid_card.get("chips", []) as Array).size() == 5)

	sandbox.debug_panel.refresh_catalogs()
	_check("动态虚构天气进入面板", sandbox.debug_panel._weather_list.get_item_metadata(1) == &"test_acid_squall")
	# 白昼抽取预告
	var fc: Dictionary = weather.draw_forecast(1)
	_check("白昼抽取虚构卡带预告 test_acid_squall", (fc.get("id", &"") as StringName) == &"test_acid_squall")
	_check("入夜前 FloodSystem 跳闸阈值保持 65% 与进水速率 2.5",
		is_equal_approx(flood.get_effective_power_trip_threshold_pct(), 65.0) \
		and is_equal_approx(flood.get_effective_leak_inflow_rate(), 2.5))

	# 入夜激活
	cycle.force_next_phase() # NIGHT
	_check("入夜激活虚构卡带 test_acid_squall",
		weather.is_active() and weather.get_active_card_id() == &"test_acid_squall")
	_check("ModifierStack 将跳闸阈值精准从 65% 降至 40%、进水率提升 +40% 至 3.5",
		is_equal_approx(flood.get_effective_power_trip_threshold_pct(), 40.0) \
		and is_equal_approx(flood.get_effective_leak_inflow_rate(), 3.5))
	_check("FLOOD_CONFIG 基础常量未被篡改",
		is_equal_approx(float(FloodSystem.FLOOD_CONFIG["breaker_trip_threshold"]), 65.0) \
		and is_equal_approx(float(FloodSystem.FLOOD_CONFIG["hole_leak_rate"]), 2.5))

	# 验证 40% 新跳闸阈值真正在 advance() 中生效，再合闸获得 15s 过载保护缓冲
	flood.set_level_at(Vector2i(5, 8), 42.0)
	flood.advance(0.1)
	_check("水位 42% 在 40% 新阈值下立即触发跳闸", flood.is_power_tripped())
	player.set_active(true)
	player.position = player._cell_to_position(Vector2i(7, 8))
	player._cell = Vector2i(7, 8)
	player.hold_interact(1.2)
	_check("灵梦在塞钱箱合闸成功并获得 15s 过载保护缓冲",
		not flood.is_power_tripped() and flood.get_overload_buffer_timer() > 14.0)

	# 降低水位到 20%（>= 10% min_water_pct 但 < 40% 阈值），推进 sim_dt 跨越预警点与爆发点
	flood.set_level_at(Vector2i(5, 8), 20.0)
	_warning_events.clear()
	weather.tick(6.9)
	_check("t=6.9s（距爆发 3.1s）尚未提前派发破窗预警", _warning_events.is_empty())
	weather.tick(0.2) # t = 7.1s (remaining = 2.9s <= 3.0s)
	_check("t=7.1s 精准触发破窗预警信号",
		_warning_events.size() == 1 and String(_warning_events[0]["text"]) == "测试酸雾逼近！即将破窗")

	# t=9.1s（距脉冲 2.9s <= 3.0s）触发电磁脉冲预警
	weather.tick(2.0) # t = 9.1s
	_check("t=9.1s 精准触发电磁脉冲预警信号",
		_warning_events.size() == 2 and String(_warning_events[1]["text"]) == "测试酸雾电磁脉冲！")

	# t=10.1s 跨越破窗爆发点（10.0s）
	hazards.clear_all_hazards()
	weather.tick(1.0) # t = 10.1s
	var burst_windows: int = 0
	for h: Interactable in hazards.get_active_hazards():
		if h.get_kind() == &"window_threat":
			burst_windows += 1
	_check("t=10.1s 精准齐射生成 2 处破窗危机", hazards.get_active_count() == 2 and burst_windows == 2)

	# 验证并发接近上限时 spawn_directed_burst 仍允许爆发至少 1 处且不超过安全硬上限
	hazards.clear_all_hazards()
	var max_conc: int = hazards.get_max_active()
	for sx: int in range(3, 3 + max_conc - 1):
		hazards.spawn_at(&"leak", Vector2i(sx, 8))
	var burst_near_cap: int = hazards.spawn_directed_burst(2, "window_breach", weather.get_weather_rng())
	_check("并发接近上限时允许爆发至少 1 处且不超过安全硬上限",
		burst_near_cap >= 1 and hazards.get_active_count() <= 6)
	hazards.clear_all_hazards()

	# t=12.1s 跨越首次电磁脉冲（此时仍在 15s 过载缓冲期内，必须免疫！）
	weather.tick(2.0) # t = 12.1s
	_check("15s 过载缓冲期内免疫周期电磁脉冲跳闸", not flood.is_power_tripped())

	# 隔离刚才两轮齐射的真实进水，恢复脉冲测试前置水位。
	for compartment: FloodSystem.Compartment in flood.get_compartments():
		flood.set_level_at(compartment.cells[0], 0.0)
	flood.set_level_at(Vector2i(5, 8), 20.0)
	# 耗尽 15s 过载缓冲（保留 20% 水位 >= 10% 但 < 40% 常规阈值），再推进到第 2 次电磁脉冲（32.0s）
	flood.advance(16.0)
	_check("耗尽过载缓冲后 20% 水位（< 40% 阈值）尚未自动跳闸", not flood.is_power_tripped())
	weather.tick(20.0) # t = 32.1s -> 跨过 12.0 + 20.0 = 32.0s
	_check("缓冲期结束后电磁脉冲对 >=10% 水位分舱精准触发跳闸", flood.is_power_tripped())

	# 验证 hazard_target_bias 显著提升底层命中权重（对比带偏置 vs 无偏置的 60 次抽样）
	var biased_bottom_hits: int = _count_bottom_window_hits(hazards, ops, true, 60)
	var unbiased_bottom_hits: int = _count_bottom_window_hits(hazards, ops, false, 60)
	_check("hazard_target_bias(bottom_deck=3.0) 显著提升底层目标命中次数 (%d > %d)" % [biased_bottom_hits, unbiased_bottom_hits],
		biased_bottom_hits > unbiased_bottom_hits and biased_bottom_hits >= 38)

	flood.drain_all() # 清除齐射灌水产生的物理吃水来源，保留待清理的天气来源。
	_check("入结算前天气修饰仍在", flood.get_stat_modifier_stack().get_modifier_count() > 0)
	# 切入 SUMMARY 与次日 DAY：全部修饰器与偏置彻底清零，无串夜残留
	cycle.force_next_phase() # SUMMARY
	_check("进入 SUMMARY 后天气停用且 ModifierStack / target_bias 彻底清零",
		not weather.is_active() \
		and flood.get_stat_modifier_stack().get_modifier_count() == 0 \
		and is_equal_approx(flood.get_effective_power_trip_threshold_pct(), 65.0) \
		and is_equal_approx(flood.get_effective_leak_inflow_rate(), 2.5) \
		and hazards.get_target_biases().is_empty())

	cycle.force_next_phase() # DAY 2
	_check("进入次日 DAY 后无串夜修饰器残留",
		flood.get_stat_modifier_stack().get_modifier_count() == 0 \
		and hazards.get_target_biases().is_empty())

	sandbox.free()


func _count_bottom_window_hits(hazards: HazardManager, ops: M2DeckOps, keep_bias: bool, trials: int) -> int:
	var saved_biases: Array[Dictionary] = hazards.get_target_biases()
	if not keep_bias:
		hazards.clear_target_biases()
	var bottom_row: int = ops.get_decks()[0].window_row
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 987654
	var hits: int = 0
	for _i: int in range(trials):
		hazards.clear_all_hazards()
		var cell: Vector2i = hazards._pick_window_cell(rng)
		if cell.y == bottom_row:
			hits += 1
	hazards.clear_all_hazards()
	if not keep_bias:
		for b: Dictionary in saved_biases:
			hazards.set_target_bias(b["source_id"] as StringName, str(b["zone"]), float(b["weight_multiplier"]))
	return hits


# —— 4. 版本化快照 export_state / import_state 验证 ——

func _test_versioned_snapshot_roundtrip() -> void:
	print("[m3.4 天气状态版本化快照验证]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var weather: WeatherSystem = sandbox.call("get_weather_system") as WeatherSystem

	var reg: WeatherCardRegistry = weather.get_registry()
	reg.clear()
	reg.register_card_for_test({
		"id": "test_acid_squall",
		"name": "测试酸雾",
		"short_tag": "酸蚀",
		"min_day": 1,
		"weight": 100,
		"chips": [
			{"type": "stat_modifier", "params": {"target": "flood", "stat_key": "power_trip_threshold_pct", "op": "ADD", "value": -20.0}},
			{
				"type": "periodic_hazard_burst",
				"params": {
					"first_delay_sec": 10.0,
					"interval_sec": 18.0,
					"burst_count": 1,
					"prefer_kind": "window_breach",
					"warning_lead_sec": 3.0,
					"warning_text": "快照预警测试"
				}
			},
		],
	})

	weather.draw_forecast(1)
	cycle.force_next_phase() # NIGHT
	weather.tick(6.0) # remaining = 4.0s (距预警还剩 1.0s，距爆发还剩 4.0s)
	var snap: Dictionary = weather.export_state()
	_check("快照包含 version=1 与正确卡带 ID",
		int(snap.get("version", 0)) == WeatherSystem.SNAPSHOT_VERSION \
		and String(snap.get("active_card_id", "")) == "test_acid_squall")

	# 切到黎明清零，再新建 WeatherSystem 导入快照验证完整还原
	cycle.force_next_phase() # SUMMARY (清空修饰器)
	_check("清零后跳闸阈值恢复 65%", is_equal_approx(flood.get_effective_power_trip_threshold_pct(), 65.0))

	var restored: WeatherSystem = WeatherSystem.new()
	restored.setup(flood, hazards, reg, 1)
	restored.import_state(snap)
	_check("import_state 恢复激活卡带与被动 stat_modifier (阈值 45%)",
		restored.is_active() \
		and restored.get_active_card_id() == &"test_acid_squall" \
		and is_equal_approx(flood.get_effective_power_trip_threshold_pct(), 45.0))

	_warning_events.clear()
	restored.tick(1.0) # 到达 7.0s 预警点
	_check("快照恢复后推进 1.0s 精准触发预警",
		_warning_events.size() == 1 and String(_warning_events[0]["text"]) == "快照预警测试")
	hazards.clear_all_hazards()
	restored.tick(3.0) # 到达 10.0s 爆发点
	_check("快照恢复后推进 3.0s 精准触发破窗爆发",
		hazards.get_active_count() == 1 and hazards.get_active_hazards()[0].get_kind() == &"window_threat")

	restored.dispose()
	sandbox.free()


# —— 5. HUD 天气预告/预警与 SUMMARY 顶栏降噪验证 ——

func _test_hud_weather_and_summary_denoise() -> void:
	print("[m3.5 HUD 天气预告/预警与 SUMMARY 降噪]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var weather: WeatherSystem = sandbox.call("get_weather_system") as WeatherSystem

	var reg: WeatherCardRegistry = weather.get_registry()
	reg.register_card_for_test({
		"id": "test_acid_squall",
		"name": "测试酸雾",
		"short_tag": "酸蚀脉冲",
		"description": "酸雾测试说明文案",
		"min_day": 1,
		"weight": 100000,
		"ui_color": "#64D97B",
		"chips": [],
	})
	# 用隔离注册表替换后抽卡，确保 DAY 预告显示测试卡
	reg.clear()
	reg.register_card_for_test({
		"id": "test_acid_squall",
		"name": "测试酸雾",
		"short_tag": "酸蚀脉冲",
		"description": "酸雾测试说明文案",
		"min_day": 1,
		"weight": 100,
		"ui_color": "#64D97B",
		"chips": [],
	})
	weather.draw_forecast(1)

	_check("DAY 阶段显示今晚海况预告标签与 Tooltip",
		hud.is_weather_label_visible() \
		and hud.get_weather_label_text().contains("今晚海况：测试酸雾（酸蚀脉冲）") \
		and hud.get_weather_tooltip_text().contains("酸雾测试说明文案"))
	_check("DAY 阶段顶栏宽度仍在视口安全区内", hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)
	_check("DAY 阶段选中标签可见", hud.is_selection_label_visible())

	# 切入 NIGHT：海况短标签融入夜间概览区，预警横幅显示约 3.0s 后自动隐藏，且不阻断输入
	cycle.force_next_phase() # NIGHT
	_check("NIGHT 阶段隐藏选中标签且展示海况短标签",
		not hud.is_selection_label_visible() \
		and hud.is_weather_label_visible() \
		and hud.get_weather_label_text().contains("测试酸雾"))

	EventBus.weather_warning.emit("强酸风暴即将来袭！", &"test_acid_squall", 3.0)
	var warn_node: Label = hud.get("_weather_warning_label") as Label
	_check("weather_warning 驱动安全区预警横幅显示且不阻断鼠标输入",
		hud.is_weather_warning_visible() \
		and hud.get_weather_warning_text().contains("强酸风暴即将来袭！") \
		and warn_node != null and warn_node.mouse_filter == Control.MOUSE_FILTER_IGNORE \
		and warn_node.offset_top >= SandboxHud.get_total_height())
	hud._process(1.5)
	_check("1.5s 后预警横幅仍可见", hud.is_weather_warning_visible())
	hud._process(1.6)
	_check("3.1s 后预警横幅自动淡出隐藏", not hud.is_weather_warning_visible())

	# 切入 SUMMARY：验证白昼选中文案与「无法放置：xxx」均隐藏
	cycle.force_next_phase() # SUMMARY
	EventBus.placement_rejected.emit(GridModel.REASON_OCCUPIED, Vector2i(1, 1), Vector2i(1, 1))
	_check("SUMMARY 阶段隐藏「选中：xxx」且拦截「无法放置：xxx」",
		not hud.is_selection_label_visible() \
		and not hud.get_status_text().contains("无法放置") \
		and not hud.get_status_text().contains("选中："))

	sandbox.free()


# —— 6. M3 Step 1.5：上层破窗注水 + 雷暴高层干舱直击 ——

func _test_upper_window_breach_and_top_deck_surge() -> void:
	print("[m3.6 上层破窗注水 + 高层干舱跳闸]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var weather: WeatherSystem = sandbox.call("get_weather_system") as WeatherSystem

	# 验证 data/weather_cards.json 中的正式雷暴卡带已配置高层干舱直击与露天暴雨芯片
	var thunder_card: Dictionary = weather.get_registry().get_card(StringName("thunder" + "storm"))
	var has_top_surge: bool = false
	var has_roof_rain: bool = false
	for chip_var: Variant in thunder_card.get("chips", []):
		if not (chip_var is Dictionary):
			continue
		var chip: Dictionary = chip_var as Dictionary
		var ctype: String = String(chip.get("type", ""))
		var cparams: Dictionary = chip.get("params", {}) as Dictionary
		if ctype == "periodic_power_surge" \
				and String(cparams.get("target_zone", "")) == "top_deck" \
				and is_equal_approx(float(cparams.get("min_water_pct", -1.0)), 0.0):
			has_top_surge = true
		elif ctype == "exposed_roof_inflow" \
				and is_equal_approx(float(cparams.get("inflow_per_sec", 0.0)), 1.0):
			has_roof_rain = true
	_check("正式雷暴卡带配置 target_zone=top_deck / min_water_pct=0 与 exposed_roof_inflow(1.0)",
		has_top_surge and has_roof_rain)

	# 搭建标准 4 列两层船体：底层 x=4..7, y=8；梯子 (5,6)；二层 x=4..7, y=5
	economy.add_scrap(2000, &"test_upper_win")
	for x: int in range(4, 8):
		controller._try_build_upper_deck(Vector2i(x, 5))
	controller._try_build_ladder(Vector2i(5, 7))

	# 清空卡带以免无关爆发干扰，先测上层破窗注水
	var reg: WeatherCardRegistry = weather.get_registry()
	reg.clear()
	reg.register_card_for_test({
		"id": "test_calm_base",
		"name": "测试平海",
		"short_tag": "无芯片",
		"description": "空卡带",
		"min_day": 1,
		"weight": 100,
		"ui_color": "#64D97B",
		"chips": [],
	})
	weather.draw_forecast(1)
	cycle.force_next_phase() # NIGHT

	var upper_win: Vector2i = Vector2i(-1, -1)
	for w: Vector2i in ops.get_window_cells():
		if w.y < 6:
			upper_win = w
			break
	_check("二层舷窗已被注册到 ops.get_window_cells()", upper_win.x >= 0 and upper_win.y == 5)

	if upper_win.x >= 0:
		var spawned_win: bool = hazards.spawn_at(&"window_threat", upper_win)
		_check("二层最外侧舷窗可生成 window_threat", spawned_win)
		# 第 16 棒：隔离自动刷洞，避免 25s 决堤观察窗口内新刷普通破洞的 +4% 瞬涌污染底层 0% 断言。
		hazards._spawn_timer = 9999.0
		var breach_steps: int = int(ceilf(hazards.get_breach_seconds())) + 2
		for _step: int in range(breach_steps):
			if hazards.get_active_count() == 0:
				break
			hazards.advance(1.0)
	_check("二层破窗决堤后二层分舱水位精准升至 +20% 且底层仍为 0%",
		is_equal_approx(flood.get_level_at(Vector2i(5, 5)), 20.0) \
		and is_equal_approx(flood.get_level_at(Vector2i(5, 8)), 0.0))

	hazards.clear_all_hazards()
	flood.set_level_at(Vector2i(5, 5), 0.0)
	hazards.set_window_cells([upper_win])
	var directed_rng := RandomNumberGenerator.new()
	directed_rng.seed = 7
	_check("定向破窗命中二层外窗，当帧仅向相邻二层内舱灌水",
		hazards.spawn_directed_burst(1, "window_breach", directed_rng) == 1 and is_equal_approx(flood.get_level_at(Vector2i(5, 5)), 20.0) and is_zero_approx(flood.get_level_at(Vector2i(5, 8))))
	hazards.set_window_cells(ops.get_window_cells())

	# 退回 DAY -> 测试高层 0% 干舱直击与 15s 过载保护缓冲免疫
	cycle.force_next_phase() # SUMMARY
	cycle.force_next_phase() # DAY 2
	hazards.clear_all_hazards()
	reg.clear()
	reg.register_card_for_test({
		"id": "test_top_surge",
		"name": "测试高层脉冲",
		"short_tag": "高层直击",
		"description": "专门校验 top_deck 干舱直击",
		"min_day": 1,
		"weight": 100,
		"ui_color": "#E6A85C",
		"chips": [
			{
				"type": "periodic_power_surge",
				"params": {
					"first_delay_sec": 1.0,
					"interval_sec": 5.0,
					"target_count": 1,
					"min_water_pct": 0.0,
					"target_zone": "top_deck",
					"warning_lead_sec": 0.5,
					"warning_text": "高层干舱电磁脉冲测试"
				}
			}
		],
	})
	weather.draw_forecast(2)
	cycle.force_next_phase() # NIGHT
	flood.set_level_at(Vector2i(5, 5), 0.0)
	flood.set_level_at(Vector2i(5, 8), 0.0)
	var upper_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 5))
	var lower_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))

	weather.tick(1.2)
	_check("干舱雷击命中唯一在运电源，跳过无电源的上舱",
		upper_comp != null and lower_comp != null \
		and flood.is_power_tripped() \
		and flood.is_compartment_surge_tripped(lower_comp.id) \
		and not flood.is_compartment_surge_tripped(upper_comp.id) \
		and not flood.is_compartment_powered(lower_comp.id))

	# 合闸获得 15s 过载保护缓冲后，再次跨越间隔必须免疫
	var player: Player = sandbox.get("_player") as Player
	player.set_active(true)
	player.position = player._cell_to_position(Vector2i(7, 8))
	player._cell = Vector2i(7, 8)
	player.hold_interact(1.2)
	_check("合闸后进入 15s 过载缓冲期",
		not flood.is_power_tripped() \
		and flood.is_in_overload_buffer() \
		and not flood.is_compartment_surge_tripped(lower_comp.id))
	weather.tick(6.0)
	_check("15s 过载保护缓冲期内免疫高层电磁脉冲直击",
		not flood.is_power_tripped() and not flood.is_compartment_surge_tripped(lower_comp.id))

	sandbox.free()


# —— 7. M3 Step 1.5：露天顶棚暴雨 + 梯井重力下渗 ——

func _test_exposed_roof_inflow_and_gravity_seepage() -> void:
	print("[m3.7 露天顶棚暴雨与梯井重力下渗]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var weather: WeatherSystem = sandbox.call("get_weather_system") as WeatherSystem

	# 测试一：虚构卡带注入 exposed_roof_inflow(1.2%/s)，100% 被二层覆盖的一层分舱免疫，二层露天持续进水，黎明清零
	economy.add_scrap(3000, &"test_roof_and_seep")
	for x: int in range(4, 8):
		controller._try_build_upper_deck(Vector2i(x, 5))
	controller._try_build_ladder(Vector2i(5, 7))

	var reg: WeatherCardRegistry = weather.get_registry()
	reg.clear()
	reg.register_card_for_test({
		"id": "test_exposed_rain",
		"name": "测试露天酸雨",
		"short_tag": "露天渗漏",
		"description": "验证被上层遮挡分舱免疫暴雨",
		"min_day": 1,
		"weight": 100,
		"ui_color": "#5DA3E8",
		"chips": [
			{
				"type": "exposed_roof_inflow",
				"params": {"inflow_per_sec": 1.2}
			}
		],
	})
	weather.draw_forecast(1)
	cycle.force_next_phase() # NIGHT

	var lower_covered: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	var upper_exposed: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 5))
	_check("被二层完全覆盖的一层分舱 is_compartment_roof_exposed=false 且暴雨进水为 0",
		lower_covered != null \
		and not flood.is_compartment_roof_exposed(lower_covered.id) \
		and is_equal_approx(flood.get_exposed_roof_inflow_rate(lower_covered.id), 0.0))
	_check("无上层遮挡的二层分舱 is_compartment_roof_exposed=true 且净速率反映 1.2%/s",
		upper_exposed != null \
		and flood.is_compartment_roof_exposed(upper_exposed.id) \
		and is_equal_approx(flood.get_exposed_roof_inflow_rate(upper_exposed.id), 1.2) \
		and is_equal_approx(flood.get_compartment_net_rate(upper_exposed.id), 1.2))

	flood.advance(5.0)
	_check("露天暴雨推进 5s 后二层涨水 6.0% 而受遮挡一层仍为 0%",
		is_equal_approx(flood.get_level_at(Vector2i(5, 5)), 6.0) \
		and is_equal_approx(flood.get_level_at(Vector2i(5, 8)), 0.0))

	cycle.force_next_phase() # SUMMARY（黎明退夜）
	_check("离开 NIGHT 后露天暴雨渗漏自动归零",
		is_equal_approx(flood.get_exposed_roof_inflow_rate(upper_exposed.id), 0.0))
	cycle.force_next_phase() # DAY 2

	# 使用历史分舱夹具验证水流按梯井联通。
	sandbox._ops.flush_layout = null
	# 测试二：梯井重力下渗（含梯井分舱 40% -> 5s 后 35%/下层 5% -> 降到 30% 后停止；无梯井隔离分舱不渗水）
	for x: int in [3, 2, 8, 9]:
		controller._try_expand_deck(Vector2i(x, 8))
	controller._try_build_partition(Vector2i(6, 8))
	for x: int in [3, 2, 8, 9]:
		controller._try_build_upper_deck(Vector2i(x, 5))
	controller._try_build_partition(Vector2i(6, 5))

	reg.clear()
	reg.register_card_for_test({
		"id": "test_seep_calm",
		"name": "测试平静海面",
		"short_tag": "无进水",
		"description": "纯检重力下渗",
		"min_day": 1,
		"weight": 100,
		"ui_color": "#64D97B",
		"chips": [],
	})
	weather.draw_forecast(2)
	cycle.force_next_phase() # NIGHT

	# 左侧 x=2..5（4 列）：二层 (3,5) 有梯井 (5,6) 通向一层 (3,8)
	# 右侧 x=7..9（3 列）：被水密隔墙 (6,5)/(6,8) 隔离且无向下梯井
	flood.set_level_at(Vector2i(3, 5), 40.0)
	flood.set_level_at(Vector2i(3, 8), 0.0)
	flood.set_level_at(Vector2i(8, 5), 40.0)
	flood.set_level_at(Vector2i(8, 8), 0.0)

	flood.advance(5.0)
	_check("梯口楼板水密",
		is_equal_approx(flood.get_level_at(Vector2i(3, 5)), 40.0) \
		and is_equal_approx(flood.get_level_at(Vector2i(3, 8)), 0.0))
	_check("水密隔墙隔离且无向下梯井的右侧二层分舱不向一层渗水",
		is_equal_approx(flood.get_level_at(Vector2i(8, 5)), 40.0) \
		and is_equal_approx(flood.get_level_at(Vector2i(8, 8)), 0.0))

	flood.advance(8.0)
	_check("持续水密",
		is_equal_approx(flood.get_level_at(Vector2i(3, 5)), 40.0) \
		and is_equal_approx(flood.get_level_at(Vector2i(3, 8)), 0.0))

	sandbox.free()


# —— 8. M3 Step 1.5：入夜清空建造预览 + 顶栏预告完整显示不截断 ——

func _test_night_preview_cleanup_and_weather_badge_unclipped() -> void:
	print("[m3.8 入夜清空建造预览 + 顶栏天气预告不截断]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var view: GridView = sandbox.get("_view") as GridView
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var weather: WeatherSystem = sandbox.call("get_weather_system") as WeatherSystem
	var rig: CameraRig = sandbox.get("_camera") as CameraRig

	# 白昼先搭设梯子以提供上层可建槽位，再切换到 BUILD_UPPER 并模拟预览激活
	economy.add_scrap(500, &"test_preview")
	controller._try_build_ladder(Vector2i(5, 6))
	controller.set_mode(BuildController.BuildMode.BUILD_UPPER)
	if view._preview != null:
		view._preview.visible = true
	_check("白昼进入上层建造模式时存在高亮可建槽位",
		controller.get_mode() == BuildController.BuildMode.BUILD_UPPER \
		and view._highlight_rects.size() > 0)

	# 切入 NIGHT：建造模式、可建槽位高亮与预览框必须立即清空
	cycle.force_next_phase() # NIGHT
	_check("切入 NIGHT 瞬间自动重置建造模式并清空高亮与预览方块",
		controller.get_mode() == BuildController.BuildMode.NONE \
		and view._highlight_rects.is_empty() \
		and (view._preview == null or not view._preview.visible))

	# 切入次日 DAY：校验顶栏天气预告完整显示不被截断且落在顶栏安全区内
	cycle.force_next_phase() # SUMMARY
	cycle.force_next_phase() # DAY 2
	var reg: WeatherCardRegistry = weather.get_registry()
	reg.clear()
	reg.register_card_for_test({
		"id": "test_long_weather_badge",
		"name": "雷暴狂涛预警",
		"short_tag": "高层直击+暴雨",
		"description": "用于测试白昼独立徽章完整渲染",
		"min_day": 1,
		"weight": 100,
		"ui_color": "#E6A85C",
		"chips": [],
	})
	weather.draw_forecast(2)
	var badge_rect: Rect2 = hud.get_weather_label_rect()
	var safe_top: float = float(rig._config.get("safe_margin_top", 80.0)) if rig != null else 80.0
	_check("白昼天气预告徽章完整显示且未发生宽度截断",
		hud.is_weather_label_visible() \
		and hud.get_weather_label_text().contains("今晚海况：雷暴狂涛预警（高层直击+暴雨）") \
		and not hud.is_weather_label_clipped() \
		and hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0 \
		and badge_rect.end.y <= safe_top)

	sandbox.free()


# —— 9. 源码红线审计 ——

func _test_source_code_redline_audit() -> void:
	print("[m3.6 源码红线审计]")
	var weather_ids: Array[String] = [
		"calm_" + "swell",
		"rogue_" + "wave",
		"thunder" + "storm",
		"reef_" + "scrape",
	]
	var crew_ids: Array[String] = [
		"rei" + "mu",
		"nit" + "ori",
		"mar" + "isa",
	]
	var bare_rng_tokens: Array[String] = ["randf(", "randi("]

	var registry_and_system_scripts: Array[String] = [
		"res://core/weather_card_registry.gd",
		"res://core/weather_system.gd",
		"res://scenes/debug_panel.gd",
	]
	var rng_audited_scripts: Array[String] = [
		"res://core/weather_card_registry.gd",
		"res://core/weather_system.gd",
		"res://core/flood_system.gd",
		"res://entities/hazards/hazard_manager.gd",
	]

	var clean_ids: bool = true
	for path: String in registry_and_system_scripts:
		var text: String = _read_text(path)
		if text == "":
			clean_ids = false
			continue
		for token: String in weather_ids + crew_ids:
			if text.contains(token):
				printerr("审计违规 [%s] 发现硬编码 ID: %s" % [path, token])
				clean_ids = false
	_check("weather_card_registry.gd 与 weather_system.gd 零天气/角色 ID 硬编码", clean_ids)

	var clean_rng: bool = true
	for path: String in rng_audited_scripts:
		var text: String = _read_text(path)
		if text == "":
			clean_rng = false
			continue
		for token: String in bare_rng_tokens:
			if text.contains(token):
				printerr("审计违规 [%s] 发现裸调随机数: %s" % [path, token])
				clean_rng = false
	_check("weather/flood/hazard 核心脚本零裸调 randf()/randi()", clean_rng)


static func _read_text(path: String) -> String:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var content: String = f.get_as_text()
	f.close()
	return content


func _test_debug_panel() -> void:
	var ship := _spawn_sandbox()
	var panel = ship.debug_panel
	var cycle: GameCycle = ship._cycle
	var economy: ScrapEconomy = ship._economy
	var flood: FloodSystem = ship._flood
	var crew: CrewSystem = ship._crew
	var hazards: HazardManager = ship._hazards
	var player: Player = ship._player
	var view: GridView = ship._view
	_check("F5 默认隐藏", panel != null and not panel.visible)
	var key := InputEventKey.new()
	key.keycode = KEY_F1
	key.pressed = true
	var fake: Dictionary = crew.get_registry().get_recruitable_companion_cards()[0]
	fake.id = &"test_f1_crew"
	crew.get_registry().register_card_override(fake)
	var registry: EventCardRegistry = ship.get_event_system().get_registry()
	var event := registry.get_all_cards()[0]
	event.id = &"test_f1_event"
	registry.register_card_for_test(event)
	panel._input(key)
	_check("F1 展开且拦截鼠标", panel.visible and panel.mouse_filter == Control.MOUSE_FILTER_STOP)
	var roster: OptionButton = panel._crew_list
	var events: OptionButton = panel._event_list
	var roster_ids: Array[StringName] = []
	for i: int in range(roster.item_count):
		roster_ids.append(StringName(roster.get_item_metadata(i)))
	var expected_roster: Array[StringName] = []
	for card: Dictionary in crew.get_registry().get_recruitable_companion_cards():
		var card_id := StringName(card.id)
		if card_id != crew.get_captain_id():
			expected_roster.append(card_id)
	var event_ids: Array[StringName] = []
	for i: int in range(events.item_count):
		event_ids.append(StringName(events.get_item_metadata(i)))
	var expected_events: Array[StringName] = []
	for card: Dictionary in registry.get_all_cards():
		expected_events.append(StringName(card.id))
	_check("F1 下拉完整显示正式可招募船员与事件目录", roster_ids == expected_roster and event_ids == expected_events)
	roster.select(roster.item_count - 1)
	events.select(events.item_count - 1)
	_check("动态同伴与事件目录", roster.get_selected_metadata() == fake.id and events.get_selected_metadata() == event.id)
	panel._unlock()
	panel._manage(true)
	_check("满编解锁与虚构同伴招入", crew.get_unlocked_crew_slots() == crew.get_max_crew_slots() and ship.get_companion_actor(fake.id) != null)
	panel._open_event()
	_check("虚构事件进入正式弹窗", ship.is_event_modal_open() and ship.get_event_system().get_active_event_id() == event.id)
	ship.get_event_system().close_modal_without_option()
	panel._select_weather(1)
	panel.advance_phase(GameCycle.Phase.DAY)
	_check("定向入夜并收起 HUD 跳夜", ship._weather.get_active_card_id() == panel._weather_list.get_item_metadata(1) and not ship._hud._main_button.visible)
	panel._toggle_pause()
	_check("夜停不锁镜头", not cycle.is_processing() and not hazards.is_processing() and ship._camera.is_processing() and ship.get_effective_sim_dt(1.0) == 0)
	var cell := Vector2i(6, 8)
	var source := Vector2i(7, 8)
	panel.toggle_tool(panel.Tool.WATER)
	panel.pick(cell)
	_check("注水 35%", is_equal_approx(flood.get_level_at(cell), 35))
	panel.toggle_tool(panel.Tool.LEAK)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	panel._input(esc)
	_check("Esc 清除互斥点选", panel.tool == panel.Tool.NONE)
	panel.toggle_tool(panel.Tool.LEAK)
	panel.pick(cell)
	_check("点选期间不提示普通交互", player.resolve_interact_intent().is_empty())
	panel.toggle_tool(panel.Tool.LEAK)
	panel._emp()
	var hud: SandboxHud = ship._hud
	hud._on_weather_warning("双条测试", ship._weather.get_active_card_id(), 3.0)
	_check("海况徽章避让双条", hud._alert_label.visible and hud._weather_warning_label.visible
		and hud._weather_label.position.y >= hud._weather_warning_label.get_rect().end.y + 10)
	player._set_cell(cell)
	player.position = player._cell_to_position(cell)
	view._process(0.0)
	var intent := player.resolve_interact_intent()
	_check("相邻破口与跳闸仅仲裁目标提示 E", hazards.get_active_count() == 1 and flood.power_status(source) == "跳闸"
		and view.is_interact_prompt_visible() and view.get_interact_prompt_text() == intent.get("label") and intent.get("cell") == cell)
	var overlay := view.get_node("PowerOverlay") as Node2D
	ship._camera.zoom_by(0.25)
	ship._camera.pan_by_screen_delta(Vector2(42, 15))
	_check("平移缩放后外挂与网格同变换", overlay.get_global_transform_with_canvas() == view.get_global_transform_with_canvas())
	panel.toggle_tool(panel.Tool.WATER)
	panel._input(key)
	_check("收起清除点选", not panel.visible and panel.tool == panel.Tool.NONE)
	var before := economy.get_scrap()
	var jade := economy.get_spirit_jade()
	var temp := FileAccess.create_temp(FileAccess.READ_WRITE, "ta_f1_", "json")
	var path := temp.get_path_absolute()
	temp.close()
	var saved_water: float = flood.get_level_at(cell)
	_check("独立临时槽保存", panel.save_snapshot(path))
	panel._manage(false)
	_check("移出同伴清理角色", not crew.has_recruited(fake.id) and ship.get_companion_actor(fake.id) == null)
	flood.drain_all()
	_check("全船抽干", flood.get_max_level() == 0)
	panel.advance_phase(GameCycle.Phase.NIGHT)
	_check("跳夜退出暂停且无双币", not ship.night_paused and cycle.was_night_skipped and economy.get_scrap() == before and economy.get_spirit_jade() == jade)
	_check("恢复现场", panel.load_snapshot(path))
	# 第 16 棒：调试面板刷破洞会叠加生成瞬时涌水（水位高于注水的 35%）；读档必须原样恢复保存时水位，不得重放涌水。
	_check("跨阶段恢复夜间危机、水电、同伴与暂停", cycle.phase == GameCycle.Phase.NIGHT and ship.night_paused and hazards.get_active_count() == 1
		and ship.get_companion_actor(fake.id) != null and flood.circuit_state(source) < 0
		and saved_water > 35.0 and is_equal_approx(flood.get_level_at(cell), saved_water))
	ship.free()


func _test_baton21b_contract_extensions() -> void:
	print("[21b 复合海况/空间预警/注册器兼容扩展]")
	var reg := WeatherCardRegistry.new()
	_check("21b 注册器加载 4 张正式卡与 compound_policy", reg.load_from_file() and reg.get_card_count() == 4 and int(reg.get_compound_policy().get("max_cards", 0)) == 2)
	var th_card: Dictionary = reg.get_card(&"thunderstorm")
	_check("21b 雷暴卡 power_trip_threshold_cap_pct=60 保留", is_equal_approx(float(th_card.get("power_trip_threshold_cap_pct", 0.0)), 60.0))
	var cap_norm: Dictionary = WeatherCardRegistry.validate_and_normalize_card({"id": "test_cap_card", "name": "测试上限卡", "weight": 10, "power_trip_threshold_cap_pct": 66.0, "chips": []})
	var no_cap_norm: Dictionary = WeatherCardRegistry.validate_and_normalize_card({"id": "test_nocap_card", "name": "测试无上限卡", "weight": 10, "chips": []})
	_check("21b 自定义卡上限字段校验保留且缺省回退 0", is_equal_approx(float(cap_norm.get("power_trip_threshold_cap_pct", 0.0)), 66.0) and is_equal_approx(float(no_cap_norm.get("power_trip_threshold_cap_pct", -1.0)), 0.0))
	_check("21b 暗涌不可复合且原始巨浪 burst_count=2 不变", not bool(reg.get_card(&"calm_swell").get("compound", {}).get("enabled", true)) and int(reg.get_card(&"rogue_wave").chips[0].params.burst_count) == 2)

	var ws := WeatherSystem.new()
	ws.setup(null, null, reg, 20261219)
	ws.set_voyage_context("standard", 9, 3)
	ws.draw_forecast(12)
	_check("21b 标准模式第 12 天也绝不产生副卡", ws.get_forecast_secondary_id() == &"" and ws.get_forecast_card_ids().size() == 1)
	ws.set_voyage_context("endless", 9, 3)
	ws.draw_forecast(11)
	_check("21b 无尽第 11 天非高潮/超门槛条件仍 0 副卡", ws.get_forecast_secondary_id() == &"")
	ws.draw_forecast(12)
	var pair_ok: bool = ws.override_forecast_pair(&"rogue_wave", &"thunderstorm")
	_check("21b 只读多卡查询返回主副两卡且主卡接口不变", pair_ok and ws.get_forecast_card_ids().size() == 2 and ws.get_forecast_card_id() == &"rogue_wave" and ws.get_forecast_secondary_id() == &"thunderstorm")
	var eff_cards: Array[Dictionary] = ws.get_forecast_effective_cards()
	_check("21b 复合当夜副本巨浪为 1 处且原卡仍为 2 处", eff_cards.size() == 2 and int(eff_cards[0].chips[0].params.burst_count) == 1 and int(reg.get_card(&"rogue_wave").chips[0].params.burst_count) == 2)
	var snap: Dictionary = ws.export_state()
	ws.override_forecast(&"rogue_wave")
	_check("21b override_forecast 覆盖单卡清副卡", not ws.is_compound_forecast() and ws.get_forecast_secondary_id() == &"")
	ws.import_state(snap)
	_check("21b 天气快照扩展字段恢复副卡预告与副卡 RNG 字符串", ws.get_forecast_secondary_id() == &"thunderstorm" and (snap.get("compound_rng_state") is String))
	ws.import_state(snap)
	_check("21b 未激活时结构化预警列表为空且幂等恢复", ws.get_structured_warnings().is_empty() and ws.get_forecast_card_ids().size() == 2)
	ws.dispose()
