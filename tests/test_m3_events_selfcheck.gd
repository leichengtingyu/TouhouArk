extends Node
## M3 Step 2a 专项无头自检：双货币底座 + 通用声明式事件引擎 + sim_dt 冻结与输入优先级栈 + P 社事件弹窗 UI。
##
## 用法：godot --headless --path <项目目录> res://tests/test_m3_events_selfcheck.tscn

const VIEWPORT_SIZE: Vector2 = Vector2(768.0, 640.0)

var _passed: int = 0
var _failed: int = 0
var _jade_events: Array[Dictionary] = []
var _modal_open_events: Array[Dictionary] = []
var _modal_close_events: Array[Dictionary] = []
var _option_resolved_events: Array[Dictionary] = []
var _toast_events: Array[Dictionary] = []


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	EventBus.spirit_jade_changed.connect(_on_jade_changed)
	EventBus.event_modal_opened.connect(_on_modal_opened)
	EventBus.event_modal_closed.connect(_on_modal_closed)
	EventBus.event_option_resolved.connect(_on_option_resolved)
	EventBus.event_toast.connect(_on_event_toast)

	_test_schema_validation_and_fault_tolerance()
	_test_dual_currency_spirit_jade_and_snapshot()
	_test_weather_and_crew_trait_conditions()
	_test_headliner_seawater_filter_end_to_end()
	_test_milestone_priority_and_daily_cap()
	await _test_sim_dt_freeze_and_input_priority_stack()
	_test_phantom_card_decoupling_and_source_audit()

	if EventBus.spirit_jade_changed.is_connected(_on_jade_changed):
		EventBus.spirit_jade_changed.disconnect(_on_jade_changed)
	if EventBus.event_modal_opened.is_connected(_on_modal_opened):
		EventBus.event_modal_opened.disconnect(_on_modal_opened)
	if EventBus.event_modal_closed.is_connected(_on_modal_closed):
		EventBus.event_modal_closed.disconnect(_on_modal_closed)
	if EventBus.event_option_resolved.is_connected(_on_option_resolved):
		EventBus.event_option_resolved.disconnect(_on_option_resolved)
	if EventBus.event_toast.is_connected(_on_event_toast):
		EventBus.event_toast.disconnect(_on_event_toast)

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _on_jade_changed(current_jade: int, delta: int, reason: StringName) -> void:
	_jade_events.append({"jade": current_jade, "delta": delta, "reason": reason})


func _on_modal_opened(event_id: StringName, card_data: Dictionary) -> void:
	_modal_open_events.append({"id": event_id, "card": card_data})


func _on_modal_closed(event_id: StringName, option_id: StringName) -> void:
	_modal_close_events.append({"id": event_id, "option_id": option_id})


func _on_option_resolved(event_id: StringName, option_id: StringName, card_data: Dictionary) -> void:
	_option_resolved_events.append({"id": event_id, "option_id": option_id, "card": card_data})


func _on_event_toast(message: String, event_id: StringName) -> void:
	_toast_events.append({"message": message, "id": event_id})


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


# —— 1. Schema 校验与非法芯片容错 ——

func _test_schema_validation_and_fault_tolerance() -> void:
	print("[m3.2a.1 事件卡 Schema 校验与非法芯片容错]")
	var reg: EventCardRegistry = EventCardRegistry.new()
	_check("成功加载 data/events.json", reg.load_from_file())
	_check("首批正式事件卡数量严格为 6 张", reg.get_card_count() == 6)

	var seen_pools: Dictionary = {}
	var all_valid: bool = true
	for card: Dictionary in reg.get_all_cards():
		var pool: String = str(card.get("pool", ""))
		seen_pools[pool] = true
		var opts: Array = card.get("options", []) as Array
		if String(card.get("id", "")) == "" or String(card.get("title", "")) == "" \
			or not EventCardRegistry.is_allowed_pool(pool) \
			or int(card.get("weight", 0)) <= 0 \
			or opts.size() < 2 or opts.size() > 4:
			all_valid = false
		for cond_var: Variant in card.get("conditions", []) as Array:
			var cond: Dictionary = cond_var as Dictionary
			if not EventCardRegistry.is_allowed_condition_type(str(cond.get("type", ""))):
				all_valid = false
		for opt_var: Variant in opts:
			var opt: Dictionary = opt_var as Dictionary
			for oc_var: Variant in opt.get("conditions", []) as Array:
				if not EventCardRegistry.is_allowed_condition_type(str((oc_var as Dictionary).get("type", ""))):
					all_valid = false
			for ef_var: Variant in opt.get("effects", []) as Array:
				if not EventCardRegistry.is_allowed_effect_type(str((ef_var as Dictionary).get("type", ""))):
					all_valid = false

	_check("6 张正式卡池分布覆盖 day_start/salvage/milestone 且全部白名单合法",
		all_valid \
		and seen_pools.has("day_start") \
		and seen_pools.has("salvage") \
		and seen_pools.has("milestone"))

	var fault_reg: EventCardRegistry = EventCardRegistry.new()
	var loaded_fault: bool = fault_reg.load_from_array([
		"not_a_dict",
		{"id": "bad_pool", "pool": "night_boss", "weight": 10, "title": "非法池", "options": [
			{"id": "a", "label": "A", "effects": []},
			{"id": "b", "label": "B", "effects": []},
		]},
		{"id": "bad_weight", "pool": "salvage", "weight": 0, "title": "零权重", "options": [
			{"id": "a", "label": "A", "effects": []},
			{"id": "b", "label": "B", "effects": []},
		]},
		{"id": "bad_too_few_opts", "pool": "salvage", "weight": 10, "title": "单选项", "options": [
			{"id": "a", "label": "A", "effects": []},
		]},
		{"id": "bad_too_many_opts", "pool": "salvage", "weight": 10, "title": "五选项", "options": [
			{"id": "a", "label": "A", "effects": []},
			{"id": "b", "label": "B", "effects": []},
			{"id": "c", "label": "C", "effects": []},
			{"id": "d", "label": "D", "effects": []},
			{"id": "e", "label": "E", "effects": []},
		]},
		{
			"id": "valid_sanitized",
			"pool": "salvage",
			"weight": 15,
			"title": "容错测试卡",
			"body": "剔除非法条件与非法效果",
			"conditions": [
				{"type": "bogus_cond", "params": {}},
				{"type": "min_day", "params": {"day": 0}},
				{"type": "min_day", "params": {"day": 1}},
			],
			"options": [
				{
					"id": "opt_a",
					"label": "选项A",
					"conditions": [{"type": "unknown_opt_cond", "params": {}}],
					"effects": [
						{"type": "bogus_eff", "params": {}},
						{"type": "add_temp_modifier", "params": {"target": "unknown", "stat_key": "x", "op": "ADD", "value": 1, "duration_days": 1}},
						{"type": "add_scrap", "params": {"amount": 5}},
					],
				},
				{
					"id": "opt_b",
					"label": "选项B",
					"effects": [{"type": "add_spirit_jade", "params": {"amount": 1}}],
				},
			],
		},
	])
	_check("非法卡带被全部拒绝，仅保留 1 张合法容错卡", loaded_fault and fault_reg.get_card_count() == 1)
	var san: Dictionary = fault_reg.get_card(&"valid_sanitized")
	var san_opts: Array = san.get("options", []) as Array
	var san_opt_a: Dictionary = san_opts[0] as Dictionary
	_check("非法条件与非法效果芯片被自动剔除，合法芯片完整保留",
		(san.get("conditions", []) as Array).size() == 1 \
		and (san_opt_a.get("conditions", []) as Array).is_empty() \
		and (san_opt_a.get("effects", []) as Array).size() == 1)


# —— 2. 双货币 spirit_jade 增减、防负保护及版本化快照 ——

func _test_dual_currency_spirit_jade_and_snapshot() -> void:
	print("[m3.2a.2 双货币 spirit_jade 增减、防负保护与版本化快照]")
	_jade_events.clear()
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var econ: ScrapEconomy = ScrapEconomy.new()
	econ.setup(cfg, false)

	_check("奉纳玉初始值为 0", econ.get_spirit_jade() == 0)
	_check("初始余额不足以花费 1 奉纳玉", not econ.can_spend_spirit_jade(1) and not econ.spend_spirit_jade(1))

	econ.add_spirit_jade(4)
	_check("add_spirit_jade(4) 后余额为 4 且广播变更信号",
		econ.get_spirit_jade() == 4 \
		and not _jade_events.is_empty() \
		and int(_jade_events[_jade_events.size() - 1]["jade"]) == 4 \
		and int(_jade_events[_jade_events.size() - 1]["delta"]) == 4)

	_check("can_spend_spirit_jade(3) 为 true 且扣款成功余 1",
		econ.can_spend_spirit_jade(3) \
		and econ.spend_spirit_jade(3) \
		and econ.get_spirit_jade() == 1)
	_check("超额扣款 spend_spirit_jade(5) 被拒且不动账",
		not econ.spend_spirit_jade(5) and econ.get_spirit_jade() == 1)
	_check("负数扣款 spend_spirit_jade(-2) 被拒且不动账",
		not econ.can_spend_spirit_jade(-2) and not econ.spend_spirit_jade(-2) and econ.get_spirit_jade() == 1)

	econ.add_spirit_jade(-99)
	_check("负数增减触发下限 0 防负保护", econ.get_spirit_jade() == 0)

	econ.add_spirit_jade(7)
	var snap: Dictionary = econ.export_state()
	_check("export_state 包含 version 与 spirit_jade",
		int(snap.get("version", 0)) >= 1 and int(snap.get("spirit_jade", -1)) == 7)

	var restored: ScrapEconomy = ScrapEconomy.new()
	_check("import_state 完整还原双货币",
		restored.import_state(snap) \
		and restored.get_scrap() == econ.get_scrap() \
		and restored.get_spirit_jade() == 7)

	var legacy_snap: Dictionary = {"scrap": 33, "enabled": false, "per_repair": 5, "survive_night": 15}
	_check("兼容旧快照（无 spirit_jade 字段时默认归 0）",
		restored.import_state(legacy_snap) \
		and restored.get_scrap() == 33 \
		and restored.get_spirit_jade() == 0)


# —— 3. 天气强绑定条件与同伴词条条件精准生效 ——

func _test_weather_and_crew_trait_conditions() -> void:
	print("[m3.2a.3 天气强绑定与同伴词条条件精准生效]")
	var cfg: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	var m2_cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	cfg.merge(m2_cfg, true)

	var grid: GridModel = GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, cfg.get("flood", {}) as Dictionary)
	var hazards: HazardManager = HazardManager.new()
	hazards.setup(cfg, grid, false, ops.get_window_cells(), ops.get_leak_rows())
	var crew: CrewSystem = CrewSystem.new()
	crew.setup(grid, ops, flood, hazards, null)

	var weather_reg: WeatherCardRegistry = WeatherCardRegistry.new()
	weather_reg.load_from_array([
		{
			"id": "w_surge",
			"name": "脉冲测试天",
			"min_day": 1,
			"weight": 10,
			"chips": [{"type": "periodic_power_surge", "params": {"first_delay_sec": 10.0, "interval_sec": 20.0}}],
		},
		{
			"id": "w_burst",
			"name": "浪涌测试天",
			"min_day": 2,
			"weight": 10,
			"chips": [{"type": "periodic_hazard_burst", "params": {"first_delay_sec": 10.0, "interval_sec": 20.0}}],
		},
		{
			"id": "w_calm",
			"name": "平静测试天",
			"min_day": 3,
			"weight": 10,
			"chips": [],
		},
	])
	var weather: WeatherSystem = WeatherSystem.new()
	weather.setup(flood, hazards, weather_reg, 1001)

	var ev_reg: EventCardRegistry = EventCardRegistry.new()
	ev_reg.load_from_file()
	var econ: ScrapEconomy = ScrapEconomy.new()
	econ.setup(cfg, false)
	var ev_sys: EventSystem = EventSystem.new()
	ev_sys.setup(econ, flood, hazards, crew, weather, ops, ev_reg, 2002)

	var cond_surge: Dictionary = {"type": "forecast_has_chip", "params": {"chip_type": "periodic_power_surge"}}
	var cond_burst: Dictionary = {"type": "forecast_has_chip", "params": {"chip_type": "periodic_hazard_burst"}}
	var cond_aura: Dictionary = {"type": "has_crew_trait", "params": {"trait_type": "compartment_pump_aura"}}

	# Day 1 预告仅含 periodic_power_surge
	weather.draw_forecast(1)
	_check("预告含 periodic_power_surge 时条件匹配正确",
		ev_sys.evaluate_condition(cond_surge, {"day": 1}) \
		and not ev_sys.evaluate_condition(cond_burst, {"day": 1}))

	# 标记头牌唯一卡已触发后，测试打捞池精准抽到对应天气绑定的卡
	var state_before: Dictionary = ev_sys.export_state()
	state_before["triggered_unique_ids"] = [String(ev_reg.get_cards_by_pool("salvage")[0]["id"])]
	ev_sys.import_state(state_before)
	var surge_drawn: Dictionary = ev_sys.trigger_pool("salvage", {"day": 1})
	_check("含 periodic_power_surge 预告时打捞池命中绑定该芯片的事件卡",
		not surge_drawn.is_empty() \
		and JSON.stringify(surge_drawn.get("conditions", [])).contains("periodic_power_surge"))
	ev_sys.close_modal_without_option()

	# 切到 Day 2（仅 w_burst? 不，min_day<=2 含 w_surge 与 w_burst，强制只留 burst 卡验证）
	weather_reg.clear()
	weather_reg.register_card_for_test({
		"id": "w_only_burst",
		"name": "纯巨浪测试天",
		"min_day": 1,
		"weight": 10,
		"chips": [{"type": "periodic_hazard_burst", "params": {"first_delay_sec": 10.0, "interval_sec": 20.0}}],
	})
	weather.draw_forecast(1)
	_check("预告含 periodic_hazard_burst 时条件匹配反转正确",
		ev_sys.evaluate_condition(cond_burst, {"day": 1}) \
		and not ev_sys.evaluate_condition(cond_surge, {"day": 1}))

	# 未招募 pump aura 成员时 has_crew_trait 为 false；招募任意带该芯片的虚构同伴后变为 true
	_check("未在船时 has_crew_trait(compartment_pump_aura) 为 false",
		not ev_sys.evaluate_condition(cond_aura, {"day": 1}))
	var crew_reg: CrewCardRegistry = crew.get_registry()
	crew_reg.register_card_override({
		"id": "test_pump_tech",
		"name": "测试水工",
		"short_tag": "工",
		"role_tags": ["companion"],
		"recruit_rule": {"type": "deck_milestone", "min_net_expanded_cols": 1, "require_upper_deck": false},
		"traits": [{"type": "compartment_pump_aura", "pump_efficiency_bonus": 0.25}],
	})
	ops.apply_expand_deck(0, 8)
	crew.evaluate_recruitment()
	_check("带 compartment_pump_aura 同伴登船后 has_crew_trait 为 true",
		ev_sys.evaluate_condition(cond_aura, {"day": 1}))

	ev_sys.dispose()
	weather.dispose()
	crew.dispose()
	flood.dispose()
	hazards.free()


# —— 4. 头牌卡完整闭环（选项 D 解锁差异 + ModifierStack 跨天到期清理） ——

func _test_headliner_seawater_filter_end_to_end() -> void:
	print("[m3.2a.4 头牌卡闭环：选项 D 解锁差异 + ModifierStack 跨天清理]")
	var sandbox: Node = _spawn_sandbox()
	_check("m2_sandbox 可实例化", sandbox != null)
	if sandbox == null:
		return

	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var econ: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var ev_sys: EventSystem = sandbox.call("get_event_system") as EventSystem
	var modal: EventModal = hud.get_event_modal()

	# 铺设 1 台抽水泵以观察 pump_efficiency 修饰器变化
	var controller: BuildController = sandbox.get("_controller") as BuildController
	econ.add_scrap(50, ScrapEconomy.REASON_REFUND)
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"pump_1x1")
	_check("白昼铺设抽水泵 (5,8)", controller.place_at(Vector2i(5, 8)))
	flood.rebuild_topology()
	var comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	_check("测试分舱及生效抽水泵就绪", comp != null and comp.effective_pump_count == 1)
	var base_trip: float = flood.get_effective_power_trip_threshold_pct()
	var base_pump_mult: float = flood.get_compartment_pump_efficiency_multiplier(comp.id)

	# 4.1 无 compartment_pump_aura 成员时抽取头牌打捞卡：选项 D 灰显锁定且不可结算
	var card_locked: Dictionary = sandbox.call("trigger_salvage_event") as Dictionary
	var headliner_id: String = "salvage_" + "seawater_filter"
	_check("无词条同伴时抽取头牌打捞卡成功且弹窗可见",
		String(card_locked.get("id", "")) == headliner_id \
		and ev_sys.is_modal_open() \
		and modal.is_modal_visible())
	var btn_d_locked: Button = modal.get_option_button(&"kappa_ultimate_mod")
	_check("无词条同伴时选项 D 按钮灰显禁用且 resolve_option 被拒绝",
		btn_d_locked != null and btn_d_locked.disabled \
		and not ev_sys.resolve_option(&"kappa_ultimate_mod"))
	ev_sys.close_modal_without_option()

	# 重置事件状态，招募带 compartment_pump_aura 词条成员
	var clean_state: Dictionary = ev_sys.export_state()
	clean_state["triggered_unique_ids"] = []
	ev_sys.import_state(clean_state)

	econ.add_scrap(100, ScrapEconomy.REASON_REFUND)
	ops.apply_expand_deck(0, 8)
	ops.apply_expand_deck(0, 9)
	ops.apply_expand_deck(0, 3)
	crew.evaluate_recruitment()
	flood.rebuild_topology()
	comp = flood.get_compartment_at(Vector2i(5, 8))
	var pre_event_pump_mult: float = flood.get_compartment_pump_efficiency_multiplier(comp.id)

	# 4.2 有词条成员时重抽头牌卡：选项 D 解锁并点击结算
	var card_unlocked: Dictionary = sandbox.call("trigger_salvage_event") as Dictionary
	_check("有词条同伴时重抽头牌卡且选项 D 解锁可点",
		String(card_unlocked.get("id", "")) == headliner_id \
		and modal.get_option_button(&"kappa_ultimate_mod") != null \
		and not modal.get_option_button(&"kappa_ultimate_mod").disabled)

	modal.get_option_button(&"kappa_ultimate_mod").pressed.emit()
	_check("点击选项 D 结算后弹窗关闭、奉纳玉 +1、旗标置 true、HUD 同步刷新",
		not ev_sys.is_modal_open() \
		and not modal.is_modal_visible() \
		and econ.get_spirit_jade() == 1 \
		and hud.get_spirit_jade_text() == "奉纳玉 1" \
		and bool(ev_sys.get_flag("unlocked_seawater_filter", false)))
	_check("选项 D 通过 ModifierStack 精确提升跳闸阈值 +15.0 且不篡改 FLOOD_CONFIG",
		is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip + 15.0) \
		and is_equal_approx(float(FloodSystem.FLOOD_CONFIG["breaker_trip_threshold"]), base_trip))
	_check("选项 D 通过 ModifierStack 精确叠加泵效 +0.15",
		is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp.id), pre_event_pump_mult + 0.15))

	# 4.3 跨过 3 天后验证自动到期清理（第 2、3 天保留，第 4 天清理）
	ev_sys.on_day_started(2)
	_check("第 2 天（剩余 2 天）修饰器仍生效",
		is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip + 15.0) \
		and ev_sys.get_timed_modifiers().size() == 2)
	ev_sys.on_day_started(3)
	_check("第 3 天（剩余 1 天）修饰器仍生效",
		is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip + 15.0) \
		and ev_sys.get_timed_modifiers().size() == 2)
	ev_sys.on_day_started(4)
	_check("跨过 3 天（进入第 4 天）后 ModifierStack 修饰器自动到期清理回基线",
		ev_sys.get_timed_modifiers().is_empty() \
		and is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip) \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp.id), pre_event_pump_mult))

	# 检查带顶栏奉纳玉后的 768px 顶栏宽度仍合法
	_check("顶栏接入「奉纳玉」后宽度仍在 756px 安全区内且总高度 <= 56px",
		hud.get_status_row_min_width() <= 756.0 \
		and hud.get_main_button_right_edge() <= VIEWPORT_SIZE.x \
		and SandboxHud.get_total_height() <= 56.0)

	sandbox.free()


# —— 5. milestone 优先压过 day_start 且单日自动弹窗严格 <= 1 ——

func _test_milestone_priority_and_daily_cap() -> void:
	print("[m3.2a.5 milestone 优先级与单日自动弹窗 <= 1 封顶]")
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var econ: ScrapEconomy = ScrapEconomy.new()
	econ.setup(cfg, false)
	var reg: EventCardRegistry = EventCardRegistry.new()
	reg.load_from_file()

	var ev_sys: EventSystem = EventSystem.new()
	ev_sys.setup(econ, null, null, null, null, null, reg, 5050)

	# Day 1：milestone min_day=2 不满足，应抽 day_start
	var d1_first: Dictionary = ev_sys.try_trigger_day_start({"day": 1})
	_check("Day 1 自动触发抽取 day_start 池",
		not d1_first.is_empty() and str(d1_first.get("pool", "")) == EventCardRegistry.POOL_DAY_START)
	ev_sys.resolve_option((d1_first["options"][0] as Dictionary)["id"] as StringName)

	var d1_second: Dictionary = ev_sys.try_trigger_day_start({"day": 1})
	_check("Day 1 同天二次调用 try_trigger_day_start 严格被封顶拦截（<= 1）",
		d1_second.is_empty() and ev_sys.get_auto_popups_today() == 1)

	# Day 2：milestone(min_day=2, priority=100) 压过 day_start
	var d2_first: Dictionary = ev_sys.try_trigger_day_start({"day": 2})
	_check("Day 2 优先抽取 milestone 压过 day_start",
		not d2_first.is_empty() and str(d2_first.get("pool", "")) == EventCardRegistry.POOL_MILESTONE)
	ev_sys.resolve_option((d2_first["options"][0] as Dictionary)["id"] as StringName)

	var d2_second: Dictionary = ev_sys.try_trigger_day_start({"day": 2})
	_check("Day 2 同天二次调用 try_trigger_day_start 严格被封顶拦截（<= 1）",
		d2_second.is_empty() and ev_sys.get_auto_popups_today() == 1)

	# Day 3：unique_per_run 的 milestone 不复现，回退 day_start
	var d3_first: Dictionary = ev_sys.try_trigger_day_start({"day": 3})
	_check("Day 3 唯一里程碑不再重复，回退抽取 day_start",
		not d3_first.is_empty() and str(d3_first.get("pool", "")) == EventCardRegistry.POOL_DAY_START)
	ev_sys.close_modal_without_option()
	ev_sys.dispose()


# —— 6. 弹窗期间 sim_dt == 0.0 与输入优先级栈拦截 ——

func _test_sim_dt_freeze_and_input_priority_stack() -> void:
	print("[m3.2a.6 弹窗 sim_dt == 0.0 冻结与输入优先级栈拦截]")
	var sandbox: Node = _spawn_sandbox()
	_check("m2_sandbox 可实例化", sandbox != null)
	if sandbox == null:
		return

	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var camera: CameraRig = sandbox.get("_camera") as CameraRig
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var view: GridView = sandbox.get("_view") as GridView
	var ev_sys: EventSystem = sandbox.call("get_event_system") as EventSystem
	var modal: EventModal = hud.get_event_modal()
	var vp: Viewport = sandbox.get_viewport()

	# 先在白昼建 1 块家具，留出撤销栈条数以测 Ctrl+Z 在弹窗打开时被拦截
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"crate_1x1")
	_check("白昼放置测试家具 (4,8) 入撤销栈", controller.place_at(Vector2i(4, 8)))
	var undo_stack: BuildUndoStack = sandbox.get("_undo_stack") as BuildUndoStack
	var undo_before: int = undo_stack.get_count()
	_check("白昼撤销栈条数为 1", undo_before == 1)

	var day_card: Dictionary = sandbox.call("trigger_salvage_event") as Dictionary
	_check("白昼弹窗开启", not day_card.is_empty() and modal.is_modal_visible())
	var ctrl_z_ev: InputEventKey = InputEventKey.new()
	ctrl_z_ev.keycode = KEY_Z
	ctrl_z_ev.ctrl_pressed = true
	ctrl_z_ev.pressed = true
	vp.push_input(ctrl_z_ev, true)
	sandbox._unhandled_input(ctrl_z_ev)
	_check("弹窗开启期间 Ctrl+Z 撤销被阻断", undo_stack.get_count() == undo_before)
	ev_sys.close_modal_without_option()
	# 恢复唯一卡可重抽以便黑夜再次打开弹窗
	var st_reset: Dictionary = ev_sys.export_state()
	st_reset["triggered_unique_ids"] = []
	ev_sys.import_state(st_reset)

	# 切入黑夜并制造漏水，确认正常时水与倒计时推进
	cycle.force_next_phase() # DAY -> NIGHT
	hazards.spawn_at(&"leak", Vector2i(6, 8))
	await get_tree().process_frame

	var card: Dictionary = sandbox.call("trigger_salvage_event") as Dictionary
	_check("弹窗成功开启", not card.is_empty() and ev_sys.is_modal_open() and modal.is_modal_visible())
	_check("弹窗开启时 get_effective_sim_dt(0.5) == 0.0",
		is_zero_approx(float(sandbox.call("get_effective_sim_dt", 0.5))))

	var time_before: float = cycle.time_left
	var water_before: float = flood.get_max_level()
	var active_hazards_before: int = hazards.get_active_count()
	var cam_mode_before: int = camera.get_mode()
	var cam_zoom_before: float = camera.zoom.x
	var cam_pos_before: Vector2 = camera.position
	var stance_before: int = crew.get_stance()
	var build_mode_before: int = controller.get_mode()

	# 模拟多帧经过与直接 _process(1.0)：倒计时与水位完全冻结
	sandbox._process(1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("弹窗打开期间昼夜倒计时与水位严格冻结（不推进）",
		is_equal_approx(cycle.time_left, time_before) \
		and is_equal_approx(flood.get_max_level(), water_before) \
		and hazards.get_active_count() == active_hazards_before)

	# 注入各类底层快捷键与鼠标事件，验证全部被优先级栈拦截
	var send_key := func(keycode: Key, ctrl: bool = false) -> void:
		var ev: InputEventKey = InputEventKey.new()
		ev.keycode = keycode
		ev.ctrl_pressed = ctrl
		ev.pressed = true
		vp.push_input(ev, true)
		sandbox._unhandled_input(ev)

	send_key.call(KEY_TAB)
	send_key.call(CrewSystem.STANCE_CYCLE_KEY)
	send_key.call(KEY_X)

	# 滚轮缩放与右键拖拽、左键世界点击
	var wheel_ev: InputEventMouseButton = InputEventMouseButton.new()
	wheel_ev.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_ev.pressed = true
	wheel_ev.position = Vector2(200.0, 200.0)
	vp.push_input(wheel_ev, true)

	var left_ev: InputEventMouseButton = InputEventMouseButton.new()
	left_ev.button_index = MOUSE_BUTTON_LEFT
	left_ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	left_ev.pressed = true
	left_ev.position = Vector2(32.0, 32.0)
	vp.push_input(left_ev, true)

	# 尝试点击被遮挡的 HUD 主按钮位置（右上角）
	var main_btn: Button = hud.get("_main_button") as Button
	if main_btn != null:
		var btn_pos: Vector2 = main_btn.get_global_rect().get_center()
		var hud_motion: InputEventMouseMotion = InputEventMouseMotion.new()
		hud_motion.position = btn_pos
		hud_motion.global_position = btn_pos
		vp.push_input(hud_motion, true)
		var hud_press: InputEventMouseButton = InputEventMouseButton.new()
		hud_press.button_index = MOUSE_BUTTON_LEFT
		hud_press.button_mask = MOUSE_BUTTON_MASK_LEFT
		hud_press.pressed = true
		hud_press.position = btn_pos
		hud_press.global_position = btn_pos
		vp.push_input(hud_press, true)
		var hud_release: InputEventMouseButton = InputEventMouseButton.new()
		hud_release.button_index = MOUSE_BUTTON_LEFT
		hud_release.button_mask = 0
		hud_release.pressed = false
		hud_release.position = btn_pos
		hud_release.global_position = btn_pos
		vp.push_input(hud_release, true)

	_check("弹窗开启期间 Tab 切换视角被阻断", camera.get_mode() == cam_mode_before)
	_check("弹窗开启期间滚轮缩放与相机位置被阻断",
		is_equal_approx(camera.zoom.x, cam_zoom_before) and camera.position.is_equal_approx(cam_pos_before))
	_check("弹窗开启期间 C 键切换指令被阻断", crew.get_stance() == stance_before)
	_check("弹窗开启期间 X 键与建造工具状态被阻断", controller.get_mode() == build_mode_before)
	_check("弹窗开启期间 HUD 主按钮点击被遮罩吞没（未切阶段）", cycle.phase == GameCycle.Phase.NIGHT)

	# 验证兼容 F3 白盒模式切换
	view.set_art_whitebox_mode(true)
	_check("弹窗兼容 F3 白盒态同步切换", modal.is_whitebox_mode())
	view.set_art_whitebox_mode(false)
	_check("退出 F3 后弹窗同步恢复和纸外观", not modal.is_whitebox_mode() and modal.has_paper_panel_style())

	# 点击弹窗选项按钮关闭弹窗并恢复 sim_dt
	var first_opt_id: StringName = (card["options"][0] as Dictionary)["id"] as StringName
	modal.get_option_button(first_opt_id).pressed.emit()
	_check("选项结算后弹窗关闭且 sim_dt 恢复正值",
		not ev_sys.is_modal_open() \
		and not modal.is_modal_visible() \
		and is_equal_approx(float(sandbox.call("get_effective_sim_dt", 0.5)), 0.5))

	sandbox._process(1.0)
	await get_tree().process_frame
	_check("弹窗关闭后模拟时钟恢复推进（水位上升、倒计时减少）",
		flood.get_max_level() > water_before and cycle.time_left < time_before)

	sandbox.free()


# —— 7. 虚构事件卡带零代码真解耦验证 + 源码红线审计 ——

func _test_phantom_card_decoupling_and_source_audit() -> void:
	print("[m3.2a.7 虚构事件卡带零代码解耦与源码红线审计]")
	_toast_events.clear()
	var cfg: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	var m2_cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	cfg.merge(m2_cfg, true)

	var grid: GridModel = GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, cfg.get("flood", {}) as Dictionary)
	var hazards: HazardManager = HazardManager.new()
	hazards.setup(cfg, grid, false, ops.get_window_cells(), ops.get_leak_rows())
	var econ: ScrapEconomy = ScrapEconomy.new()
	econ.setup(cfg, false)
	var reg: EventCardRegistry = EventCardRegistry.new()

	var phantom_card: Dictionary = {
		"id": "test_phantom_crate",
		"pool": "salvage",
		"priority": 10,
		"weight": 50,
		"unique_per_run": true,
		"cooldown_days": 0,
		"title": "虚构幽灵补给箱",
		"body": "动态注入的测试卡带，验证零代码硬编码解耦。",
		"illustration_key": "evt_test_phantom_missing",
		"speaker_card_id": "test_missing_speaker",
		"conditions": [
			{"type": "min_scrap", "params": {"amount": 10}},
			{"type": "flag_not_set", "params": {"flag": "phantom_opened"}},
		],
		"options": [
			{
				"id": "phantom_take",
				"label": "全套收下",
				"effect_hint": "废料 +12 · 奉纳玉 +2 · 阈值 +8% (2天) · 提示",
				"effects": [
					{"type": "bogus_illegal_effect", "params": {"foo": 1}},
					{"type": "add_scrap", "params": {"amount": 12}},
					{"type": "add_spirit_jade", "params": {"amount": 2}},
					{"type": "add_temp_modifier", "params": {"target": "flood", "stat_key": "power_trip_threshold_pct", "op": "ADD", "value": 8.0, "duration_days": 2}},
					{"type": "set_flag", "params": {"flag": "phantom_opened", "value": true}},
					{"type": "emit_toast", "params": {"message": "虚构事件已结算"}},
				],
			},
			{
				"id": "phantom_skip",
				"label": "放归大海",
				"effect_hint": "无事发生",
				"effects": [],
			},
		],
	}
	_check("动态注入虚构事件卡成功且非法效果芯片已自动剔除",
		reg.register_card_for_test(phantom_card) \
		and ((reg.get_card(&"test_phantom_crate")["options"][0] as Dictionary)["effects"] as Array).size() == 5)

	var ev_sys: EventSystem = EventSystem.new()
	ev_sys.setup(econ, flood, hazards, null, null, ops, reg, 777)

	var modal: EventModal = EventModal.new()
	add_child(modal)
	modal.setup()
	modal.bind_event_system(ev_sys)

	var drawn: Dictionary = ev_sys.trigger_pool("salvage", {"day": 1})
	_check("虚构卡完整跑通抽取与弹窗展示（含缺失插图占位兜底）",
		String(drawn.get("id", "")) == "test_phantom_crate" \
		and modal.is_modal_visible() \
		and modal.get_title_text() == "虚构幽灵补给箱" \
		and modal.is_illustration_placeholder_visible() \
		and modal.is_speaker_badge_visible() \
		and modal.get_option_button_count() == 2)

	var scrap_before: int = econ.get_scrap()
	var base_trip: float = flood.get_effective_power_trip_threshold_pct()
	modal.get_option_button(&"phantom_take").pressed.emit()

	_check("虚构卡选项完整结算：废料/奉纳玉/ModifierStack/旗标/Toast 全部生效",
		not modal.is_modal_visible() \
		and econ.get_scrap() == scrap_before + 12 \
		and econ.get_spirit_jade() == 2 \
		and is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip + 8.0) \
		and bool(ev_sys.get_flag("phantom_opened", false)) \
		and not _toast_events.is_empty() \
		and str(_toast_events[_toast_events.size() - 1]["message"]) == "虚构事件已结算")

	# 快照存档 / 读档恢复验证
	var ev_snap: Dictionary = ev_sys.export_state()
	var econ_snap: Dictionary = econ.export_state()

	var flood2: FloodSystem = FloodSystem.new()
	flood2.setup(grid, ops, cfg.get("flood", {}) as Dictionary)
	var econ2: ScrapEconomy = ScrapEconomy.new()
	econ2.setup(cfg, false)
	econ2.import_state(econ_snap)
	var ev_sys2: EventSystem = EventSystem.new()
	ev_sys2.setup(econ2, flood2, null, null, null, ops, reg, 777)
	ev_sys2.import_state(ev_snap)

	_check("快照读档完整恢复旗标、唯一记录、双货币与持续 ModifierStack",
		bool(ev_sys2.get_flag("phantom_opened", false)) \
		and ev_sys2.get_triggered_unique_ids().has("test_phantom_crate") \
		and econ2.get_spirit_jade() == 2 \
		and econ2.get_scrap() == econ.get_scrap() \
		and is_equal_approx(flood2.get_effective_power_trip_threshold_pct(), base_trip + 8.0))

	modal.free()
	ev_sys.dispose()
	ev_sys2.dispose()
	flood.dispose()
	flood2.dispose()
	hazards.free()

	# 源码红线审计：零具体事件/天气/角色 ID 硬编码、零裸调随机数
	var forbidden_ids: Array[String] = [
		"salvage_" + "seawater_filter",
		"salvage_" + "insulated_crate",
		"salvage_" + "crest_wreck",
		"salvage_" + "floating_crates",
		"day_" + "morning_offering",
		"milestone_" + "day2_voyage",
		"calm_" + "swell",
		"rogue_" + "wave",
		"thunder" + "storm",
		"reef_" + "scrape",
		"rei" + "mu",
		"nit" + "ori",
		"mar" + "isa",
	]
	var bare_rng_tokens: Array[String] = ["randf(", "randi("]
	var id_audited: Array[String] = [
		"res://core/event_card_registry.gd",
		"res://core/event_system.gd",
		"res://scenes/event_modal.gd",
		"res://core/scrap_economy.gd",
	]
	var rng_audited: Array[String] = [
		"res://core/event_card_registry.gd",
		"res://core/event_system.gd",
		"res://core/scrap_economy.gd",
	]

	var clean_ids: bool = true
	for path: String in id_audited:
		var text: String = _read_text(path)
		if text == "":
			clean_ids = false
			continue
		for token: String in forbidden_ids:
			if text.contains(token):
				printerr("审计违规 [%s] 发现硬编码 ID: %s" % [path, token])
				clean_ids = false
	_check("事件引擎与弹窗脚本零具体事件/天气/角色 ID 硬编码", clean_ids)

	var clean_rng: bool = true
	for path: String in rng_audited:
		var text: String = _read_text(path)
		if text == "":
			clean_rng = false
			continue
		for token: String in bare_rng_tokens:
			if text.contains(token):
				printerr("审计违规 [%s] 发现裸调随机数: %s" % [path, token])
				clean_rng = false
	_check("事件引擎与货币脚本零裸调 randf()/randi()", clean_rng)


static func _read_text(path: String) -> String:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var content: String = f.get_as_text()
	f.close()
	return content
