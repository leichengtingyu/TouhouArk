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
	_test_source_code_redline_audit()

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
	controller._try_build_ladder(Vector2i(5, 6))
	for x: int in range(3, 9):
		controller._try_build_upper_deck(Vector2i(x, 5))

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
	_check("DAY 阶段顶栏宽度仍在 756px 安全区内", hud.get_status_row_min_width() <= 756.0)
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


# —— 6. 源码红线审计 ——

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
