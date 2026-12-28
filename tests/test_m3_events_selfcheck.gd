extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## M3 Step 2a 专项无头自检：双货币底座 + 通用声明式事件引擎 + sim_dt 冻结与输入优先级栈 + P 社事件弹窗 UI。
##
## 用法：godot --headless --path <项目目录> res://tests/test_m3_events_selfcheck.tscn


var _passed: int = 0
var _failed: int = 0
var _jade_events: Array[Dictionary] = []
var _modal_open_events: Array[Dictionary] = []
var _modal_close_events: Array[Dictionary] = []
var _option_resolved_events: Array[Dictionary] = []
var _toast_events: Array[Dictionary] = []
var _artwork_gallery_path: String = ""
var _full_events: EventCardRegistry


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
	_test_layered_directory_loading_and_anti_inflation()
	_test_dual_currency_spirit_jade_and_snapshot()
	_test_weather_and_crew_trait_conditions()
	_test_guest_presence()
	_test_recruit_cards()
	_test_headliner_seawater_filter_end_to_end()
	_test_milestone_priority_and_daily_cap()
	await _test_sim_dt_freeze_and_input_priority_stack()
	await _test_real_sandbox_cross_day_auto_popup_and_summary_hud()
	await _test_m3_step2b_day_actions_and_ap_cap()
	await _test_m3_step2b_hazard_night_jade_reward()
	await _test_m3_step2b_milestone_furniture_and_phantom_card()
	_test_recursive_illustration_index_and_fallback()
	_test_event_catalog_illustrations_and_clean_root()
	_test_step3a_ssr_fish_and_meme_synergy()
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

	for suffix: String in ["", ".bak", ".tmp"]:
		if _artwork_gallery_path != "" and FileAccess.file_exists(_artwork_gallery_path + suffix):
			DirAccess.remove_absolute(_artwork_gallery_path + suffix)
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
	sandbox.artwork_gallery_path = _isolated_artwork_gallery_path()
	add_child(sandbox)
	return sandbox


## 第 8 棒：隔离图鉴路径并预填全部名作 ID，避免本测试打捞结算写入 user:// 图鉴或触发奇观交接锁。
func _isolated_artwork_gallery_path() -> String:
	if _artwork_gallery_path == "":
		_artwork_gallery_path = OS.get_temp_dir().path_join("touhouark-m3-events-gallery-%d.json" % OS.get_process_id())
		var ids: Array = []
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/artworks/artwork_cards.json"))
		if parsed is Dictionary:
			for card_var: Variant in (parsed as Dictionary).get("cards", []) as Array:
				if card_var is Dictionary:
					ids.append(str((card_var as Dictionary).get("id", "")))
		var file: FileAccess = FileAccess.open(_artwork_gallery_path, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify({"version": 1, "unlocked_ids": ids}))
			file.close()
	return _artwork_gallery_path


# —— 1. Schema 校验与非法芯片容错 ——

func _test_schema_validation_and_fault_tolerance() -> void:
	print("[m3.2a.1 事件卡 Schema 校验与非法芯片容错]")
	var reg: EventCardRegistry = EventCardRegistry.new()
	_check("成功加载 res://data/events 目录卡包", reg.load_from_file())
	_check("目录树共加载 218 个主题包且全量正式卡为 319 张",
		reg.get_loaded_files().size() == Baseline.count("events_files") and reg.get_card_count() == Baseline.count("events_cards") and reg.get_last_load_errors().is_empty())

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

	_check("319 张正式卡池分布覆盖 day_start/salvage/milestone/gallery_visit/dispatch_duo 且全部白名单合法",
		all_valid \
		and seen_pools.has("day_start") \
		and seen_pools.has("salvage") \
		and seen_pools.has("milestone") \
		and seen_pools.has("gallery_visit") \
		and seen_pools.has("dispatch_duo") and seen_pools.size() == 5)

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


# —— 1b. 三层目录确定性加载 + 跨文件重复 ID 拦截 + 奉纳玉防通胀守卫 ——

func _test_layered_directory_loading_and_anti_inflation() -> void:
	print("[m3.2a-arch.1 分层目录确定性加载 + 重复 ID 拦截 + 奉纳玉防通胀]")
	var reg_a: EventCardRegistry = EventCardRegistry.new()
	var reg_b: EventCardRegistry = EventCardRegistry.new()
	_check("多次加载 res://data/events 均成功", reg_a.load_from_file() and reg_b.load_from_file())

	# Share only the read-only catalog. Fixture overrides use their own registries.
	_full_events = reg_a
	var files_a: Array[String] = reg_a.get_loaded_files()
	var files_b: Array[String] = reg_b.get_loaded_files()
	var ids_a: Array[String] = []
	var ids_b: Array[String] = []
	for card: Dictionary in reg_a.get_all_cards():
		ids_a.append(String(card.get("id", "")))
	for card: Dictionary in reg_b.get_all_cards():
		ids_b.append(String(card.get("id", "")))
	_check("三层目录加载文件顺序与卡片 ID 顺序 100% 确定性一致",
		not files_a.is_empty() and files_a == files_b and ids_a == ids_b)

	# 临时目录测试 CardLoader：多文件排序 + 单卡对象格式 + 跨文件重复 ID 拦截
	# Synthetic files belong to the isolated profile. Keep the real project read-only
	# so its full catalog can run from the same packed shadow as the other tests.
	var tmp_root := "user://m3_cards_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("%s/pool_a" % tmp_root))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("%s/pool_b" % tmp_root))

	var f1: FileAccess = FileAccess.open("%s/pool_a/01_first.json" % tmp_root, FileAccess.WRITE)
	if f1 != null:
		f1.store_string(JSON.stringify({
			"version": 1,
			"cards": [
				{
					"id": "dup_test_card",
					"pool": "salvage",
					"weight": 10,
					"title": "最先加载版本",
					"options": [
						{"id": "o1", "label": "A", "effects": []},
						{"id": "o2", "label": "B", "effects": []},
					],
				},
				{
					"id": "unique_from_a",
					"pool": "day_start",
					"weight": 10,
					"title": "A 池唯一卡",
					"options": [
						{"id": "o1", "label": "A", "effects": []},
						{"id": "o2", "label": "B", "effects": []},
					],
				},
			],
		}))
		f1.close()

	var f2: FileAccess = FileAccess.open("%s/pool_b/02_conflict.json" % tmp_root, FileAccess.WRITE)
	if f2 != null:
		f2.store_string(JSON.stringify({
			"version": 1,
			"cards": [
				{
					"id": "dup_test_card",
					"pool": "salvage",
					"weight": 99,
					"title": "后置重复覆写应被拦截",
					"options": [
						{"id": "o1", "label": "X", "effects": []},
						{"id": "o2", "label": "Y", "effects": []},
					],
				},
			],
		}))
		f2.close()

	var f3: FileAccess = FileAccess.open("%s/03_single.json" % tmp_root, FileAccess.WRITE)
	if f3 != null:
		f3.store_string(JSON.stringify({
			"id": "single_obj_card",
			"pool": "salvage",
			"weight": 12,
			"title": "单卡对象格式兼容测试",
			"options": [
				{"id": "o1", "label": "A", "effects": []},
				{"id": "o2", "label": "B", "effects": []},
			],
		}))
		f3.close()

	# 重复 ID 负例会主动 push_error，下面逐项验证返回的诊断。
	var previous: bool = Engine.print_error_messages
	Engine.print_error_messages = false
	var load_res: Dictionary = CardLoader.load_card_entries(tmp_root)
	Engine.print_error_messages = previous
	var loader_errors: Array = load_res.get("errors", []) as Array
	var dup_reg: EventCardRegistry = EventCardRegistry.new()
	Engine.print_error_messages = false
	var dup_ok: bool = dup_reg.load_from_file(tmp_root)
	Engine.print_error_messages = previous
	_remove_dir_recursive(tmp_root)

	_check("CardLoader 兼容多卡包与单卡对象并精准拦截跨文件重复 ID（不静默覆写）",
		dup_ok \
		and loader_errors.size() == 1 \
		and str(loader_errors[0]).contains("dup_test_card") \
		and str(loader_errors[0]).contains("01_first.json") \
		and str(loader_errors[0]).contains("02_conflict.json") \
		and dup_reg.get_last_load_errors().size() == 1 \
		and dup_reg.get_card_count() == 3 \
		and str(dup_reg.get_card(&"dup_test_card").get("title", "")) == "最先加载版本" \
		and dup_reg.has_card(&"single_obj_card"))

	# 奉纳玉防通胀守卫：非唯一日常/打捞卡禁止出现零代价白嫖奉纳玉选项
	var zero_cost_jade_leak: bool = false
	for card: Dictionary in reg_a.get_all_cards():
		var pool: String = str(card.get("pool", ""))
		var is_unique: bool = bool(card.get("unique_per_run", false))
		if is_unique or (pool != EventCardRegistry.POOL_SALVAGE and pool != EventCardRegistry.POOL_DAY_START):
			continue
		for opt_var: Variant in card.get("options", []) as Array:
			var opt: Dictionary = opt_var as Dictionary
			var gives_jade: bool = false
			var has_cost: bool = false
			for ef_var: Variant in opt.get("effects", []) as Array:
				var ef: Dictionary = ef_var as Dictionary
				var etype: String = str(ef.get("type", ""))
				var eparams: Dictionary = ef.get("params", {}) as Dictionary
				if etype == EventCardRegistry.EFF_ADD_SPIRIT_JADE and int(eparams.get("amount", 0)) > 0:
					gives_jade = true
				elif etype == EventCardRegistry.EFF_MODIFY_HULL and int(eparams.get("delta", 0)) < 0:
					has_cost = true
				elif etype == EventCardRegistry.EFF_ADD_SCRAP and int(eparams.get("amount", 0)) < 0:
					has_cost = true
				elif etype == EventCardRegistry.EFF_ADD_SPIRIT_JADE and int(eparams.get("amount", 0)) < 0:
					has_cost = true
				elif etype == EventCardRegistry.EFF_ADD_TEMP_MODIFIER:
					var sk: String = str(eparams.get("stat_key", ""))
					var sval: float = float(eparams.get("value", 0.0))
					if (sk == "leak_inflow_rate" or sk == "spawn_rate_multiplier" or sk == "repair_seconds") and sval > 0.0:
						has_cost = true
					elif (sk == "pump_efficiency" or sk == "power_trip_threshold_pct") and sval < 0.0:
						has_cost = true
			if gives_jade and not has_cost:
				printerr("防通胀守卫告警: 非唯一卡 %s.%s 存在无代价奉纳玉产出" % [str(card.get("id", "")), str(opt.get("id", ""))])
				zero_cost_jade_leak = true
	_check("奉纳玉防通胀守卫：常规/可重复事件卡不存在零代价白送奉纳玉", not zero_cost_jade_leak)

	# 校验调整后的 3 张卡新效果字段准确无误
	var ins_card: Dictionary = reg_a.get_card(StringName("salvage_" + "insulated_crate"))
	var ins_offer: Dictionary = {}
	for o: Variant in ins_card.get("options", []) as Array:
		if String((o as Dictionary).get("id", "")) == "force_open_offering":
			ins_offer = o as Dictionary
	var ins_hull_cost: int = 0
	var ins_jade_gain: int = 0
	for ef: Variant in ins_offer.get("effects", []) as Array:
		var ed: Dictionary = ef as Dictionary
		if str(ed.get("type", "")) == "modify_hull":
			ins_hull_cost = int((ed.get("params", {}) as Dictionary).get("delta", 0))
		elif str(ed.get("type", "")) == "add_spirit_jade":
			ins_jade_gain = int((ed.get("params", {}) as Dictionary).get("amount", 0))
	var ins_trip_mod_ok: bool = false
	for ef: Variant in ins_offer.get("effects", []) as Array:
		var ed: Dictionary = ef as Dictionary
		if str(ed.get("type", "")) == "add_temp_modifier":
			var ep: Dictionary = ed.get("params", {}) as Dictionary
			ins_trip_mod_ok = str(ep.get("target", "")) == "flood" \
				and str(ep.get("stat_key", "")) == "power_trip_threshold_pct" \
				and str(ep.get("op", "")).to_upper() == "ADD" \
				and is_equal_approx(float(ep.get("value", 0.0)), -10.0) \
				and int(ep.get("duration_days", 0)) == 1
	_check("避雷漂流箱 force_open_offering 为船体 -1 换取奉纳玉 +1 并附带今夜跳闸阈值 -10%（第 15b 棒卖血换玉纠偏）",
		ins_hull_cost == -1 and ins_jade_gain == 1 and ins_trip_mod_ok)

	var crate_card: Dictionary = reg_a.get_card(StringName("salvage_" + "floating_crates"))
	var has_pump_opt: bool = false
	for o: Variant in crate_card.get("options", []) as Array:
		if String((o as Dictionary).get("id", "")) == "overclock_valve":
			has_pump_opt = true
	var morning_card: Dictionary = reg_a.get_card(StringName("day_" + "morning_offering"))
	var morning_pray_mod: bool = false
	for o: Variant in morning_card.get("options", []) as Array:
		var od: Dictionary = o as Dictionary
		if String(od.get("id", "")) == "lightning_offering":
			for ef: Variant in od.get("effects", []) as Array:
				var ed: Dictionary = ef as Dictionary
				var ep: Dictionary = ed.get("params", {}) as Dictionary
				if str(ed.get("type", "")) == "add_temp_modifier" and str(ep.get("stat_key", "")) == "power_trip_threshold_pct":
					morning_pray_mod = is_equal_approx(float(ep.get("value", 0.0)), 10.0)
	_check("常规打捞与晨间祈愿卡已替换为战术增益而非白送奉纳玉", has_pump_opt and morning_pray_mod)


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
	restored.free()
	econ.free()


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

	var ev_reg: EventCardRegistry = _full_events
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

	# 标记打捞池全部 unique_per_run 卡已触发后，测试打捞池精准抽到对应天气绑定的卡
	var state_before: Dictionary = ev_sys.export_state()
	var unique_salvage_ids: Array[String] = []
	for scard: Dictionary in ev_reg.get_cards_by_pool("salvage"):
		if bool(scard.get("unique_per_run", false)):
			unique_salvage_ids.append(String(scard.get("id", "")))
	state_before["triggered_unique_ids"] = unique_salvage_ids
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
	ops.apply_expand_deck(0, 3)
	crew.recruit_companion(&"test_pump_tech")
	_check("带 compartment_pump_aura 同伴登船后 has_crew_trait 为 true",
		ev_sys.evaluate_condition(cond_aura, {"day": 1}))

	ev_sys.dispose()
	weather.dispose()
	crew.dispose()
	flood.dispose()
	hazards.free()
	econ.free()


# —— 4. 头牌卡完整闭环（选项 D 解锁差异 + ModifierStack 跨天到期清理） ——

func _test_guest_presence() -> void:
	var sandbox: Node = _spawn_sandbox()
	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var events: EventSystem = sandbox.call("get_event_system") as EventSystem
	var guest: String = "test_guest_fairy"
	crew.get_registry().register_card_override({
		"id": guest, "name": "虚构访客", "short_tag": "客", "role_tags": ["companion"],
		"recruit_rule": {"type": "deck_milestone", "min_net_expanded_cols": 1, "require_upper_deck": false},
		"traits": [],
	})
	var gates: Array[Dictionary] = [
		{"type": "crew_not_onboard", "params": {"card_id": guest}},
		{"type": "crew_onboard", "params": {"card_id": guest}},
	]
	var cards: Array[Dictionary] = []
	for i: int in range(2):
		cards.append({
			"id": "test_visit_%d" % i, "title": "访客测试", "pool": "salvage", "weight": 1,
			"conditions": [gates[i]], "options": [
				{"id": "outside", "label": "迎客", "conditions": [gates[0]]},
				{"id": "inside", "label": "同行", "conditions": [gates[1]]},
			],
		})
	_check("虚构双事件通过注册", events.get_registry().load_from_array(cards))
	_check("船长也在船", events.evaluate_condition({"type": "crew_onboard", "params": {"card_id": String(crew.get_captain_id())}}, {}))
	for i: int in range(2):
		if i == 1:
			# 第 16 棒：6 列才解锁首同伴槽，扩建两列后再招募虚构访客。
			ops.apply_expand_deck(0, 8)
			ops.apply_expand_deck(0, 3)
			crew.recruit_companion(StringName(guest))
		var chosen: Dictionary = events.trigger_pool("salvage")
		var opts: Array = chosen.get("options", [])
		_check("登船阶段 %d 仅匹配一张事件卡" % i, String(chosen.get("id", "")) == cards[i]["id"] and events.evaluate_condition(gates[i], {}) and not events.evaluate_condition(gates[1 - i], {}))
		_check("登船阶段 %d 选项显示及结算一致" % i, opts.size() == 2 and opts[i]["unlocked"] and not opts[1 - i]["unlocked"] and not events.resolve_option(opts[1 - i]["id"]) and events.resolve_option(opts[i]["id"]))
	sandbox.free()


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

	# 4.1 推进至 Day 2，无 compartment_pump_aura 成员时抽取头牌打捞卡：选项 D 灰显锁定且不可结算
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	if cycle != null:
		cycle.day_index = 2
	ev_sys.on_day_started(2)
	# 将抽卡池限制到本用例的目标卡，避免扩包后随机抽中其他卡。
	var headliner_id: String = "salvage_" + "seawater_filter"
	var registry: EventCardRegistry = ev_sys.get_registry()
	registry.load_from_array([registry.get_card(StringName(headliner_id))])
	var card_locked: Dictionary = sandbox.call("trigger_salvage_event") as Dictionary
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
	clean_state["cooldown_until_day"] = {}
	ev_sys.import_state(clean_state)

	econ.add_scrap(100, ScrapEconomy.REASON_REFUND)
	ops.apply_expand_deck(0, 8)
	ops.apply_expand_deck(0, 9)
	ops.apply_expand_deck(0, 3)
	crew.recruit_companion(&"nitori")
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
	_check("点击选项 D 结算后弹窗关闭、旗标置 true、HUD 同步",
		not ev_sys.is_modal_open() \
		and not modal.is_modal_visible() \
		and hud.get_spirit_jade_text() == "奉纳玉 0" \
		and bool(ev_sys.get_flag("unlocked_seawater_filter", false)))
	_check("选项 D 通过 ModifierStack 精确叠加泵效 +15%（MULT 0.15）且不篡改 FLOOD_CONFIG",
		is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp.id), pre_event_pump_mult + 0.15) \
		and is_equal_approx(float(FloodSystem.FLOOD_CONFIG["breaker_trip_threshold"]), base_trip))
	_check("选项 D 同步叠加 2 天跳闸阈值 +12",
		is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip + 12.0))

	# 4.3 第 16 棒：选项 D 为 2 天限时修饰器，跨 1 天仍生效，跨满 2 天后自动到期清理。
	ev_sys.on_day_started(3)
	_check("进入第 3 天（跨 1 天）后 2 天限时修饰器仍生效",
		not ev_sys.get_timed_modifiers().is_empty() \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp.id), pre_event_pump_mult + 0.15) \
		and is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip + 12.0))
	ev_sys.on_day_started(4)
	_check("跨过 2 天（进入第 4 天）后 ModifierStack 修饰器自动到期清理回基线",
		ev_sys.get_timed_modifiers().is_empty() \
		and is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip) \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp.id), pre_event_pump_mult))

	# 验证奉纳玉 +1 后 HUD 同步刷新
	econ.add_spirit_jade(1, ScrapEconomy.REASON_EVENT)
	_check("奉纳玉 +1 后 HUD 同步刷新", econ.get_spirit_jade() == 1 and hud.get_spirit_jade_text() == "奉纳玉 1")

	# 检查带顶栏奉纳玉后的 视口 顶栏宽度仍合法
	_check("顶栏接入「奉纳玉」后宽度仍在视口安全区内且总高度 <= 56px",
		hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0 \
		and hud.get_main_button_right_edge() <= get_viewport().get_visible_rect().size.x \
		and SandboxHud.get_total_height() <= 56.0)

	sandbox.free()


# —— 5. milestone 优先压过 day_start 且单日自动弹窗严格 <= 1 ——

func _test_milestone_priority_and_daily_cap() -> void:
	print("[m3.2a.5 milestone 优先级与单日自动弹窗 <= 1 封顶]")
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var econ: ScrapEconomy = ScrapEconomy.new()
	econ.setup(cfg, false)
	var reg: EventCardRegistry = _full_events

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

	# Day 2：主线节点 milestone(min_day=2, priority=100) 必定触发且不消耗当日 day_start 晨间配额
	var d2_first: Dictionary = ev_sys.try_trigger_day_start({"day": 2})
	_check("Day 2 优先抽取 milestone 压过 day_start",
		not d2_first.is_empty() and str(d2_first.get("pool", "")) == EventCardRegistry.POOL_MILESTONE)
	ev_sys.resolve_option((d2_first["options"][0] as Dictionary)["id"] as StringName)

	var d2_second: Dictionary = ev_sys.try_trigger_day_start({"day": 2})
	_check("Day 2 主线节点不占晨间位：二次调用正常连播 day_start 且配额记为 1",
		not d2_second.is_empty() and str(d2_second.get("pool", "")) == EventCardRegistry.POOL_DAY_START and ev_sys.get_auto_popups_today() == 1)
	ev_sys.close_modal_without_option()
	var d2_third: Dictionary = ev_sys.try_trigger_day_start({"day": 2})
	_check("Day 2 主线+晨间均弹出后三次调用严格被封顶拦截（<= 1）",
		d2_third.is_empty() and ev_sys.get_auto_popups_today() == 1)

	# Day 3：航程不复现；频道 A/B 解耦后晨间自动弹窗跳过招募卡并回退 day_start，招募候补进入舷边候船名录
	var d3_first: Dictionary = ev_sys.try_trigger_day_start({"day": 3})
	_check("Day 3 航程不重复，频道 A 跳过招募卡回退 day_start 且频道 B 有候船名单",
		not d3_first.is_empty() and d3_first.id != d2_first.id
		and d3_first.pool == EventCardRegistry.POOL_DAY_START
		and not ev_sys.get_dockside_candidate_ids({"day": 3}).is_empty())
	ev_sys.close_modal_without_option()
	ev_sys.dispose()
	econ.free()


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
	# 恢复唯一卡与冷却可重抽以便黑夜再次打开弹窗
	var st_reset: Dictionary = ev_sys.export_state()
	st_reset["triggered_unique_ids"] = []
	st_reset["cooldown_until_day"] = {}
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


# —— 6a. 2a-hotfix：真实 m2_sandbox 跨天自动弹窗集成链路 + SUMMARY 顶栏零重叠 ——

## 数据驱动挑选首个无条件且结算后奉纳玉净增 > 0 的选项（零具体选项 ID 硬编码）。
static func _find_jade_option(card: Dictionary) -> Dictionary:
	for opt_var: Variant in card.get("options", []) as Array:
		if not (opt_var is Dictionary):
			continue
		var opt: Dictionary = opt_var as Dictionary
		if not bool(opt.get("unlocked", true)):
			continue
		var jade_gain: int = 0
		for eff_var: Variant in opt.get("effects", []) as Array:
			if eff_var is Dictionary and str((eff_var as Dictionary).get("type", "")) == EventCardRegistry.EFF_ADD_SPIRIT_JADE:
				jade_gain += int(((eff_var as Dictionary).get("params", {}) as Dictionary).get("amount", 0))
		if jade_gain > 0:
			return {"id": opt.get("id", &"") as StringName, "jade": jade_gain}
	return {}


func _test_real_sandbox_cross_day_auto_popup_and_summary_hud() -> void:
	print("[m3.2a.6a 实机链路：Day1 -> Day2 milestone / Day3 day_start 自动弹窗 + SUMMARY 顶栏零重叠]")
	await get_tree().process_frame
	var packed: PackedScene = load("res://scenes/m2_sandbox.tscn") as PackedScene
	var sandbox: Node = packed.instantiate() if packed != null else null
	if sandbox != null:
		sandbox.artwork_gallery_path = _isolated_artwork_gallery_path()
		get_tree().root.add_child(sandbox)
	_check("实机链路 m2_sandbox 可实例化", sandbox != null)
	if sandbox == null:
		return
	await get_tree().process_frame

	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var econ: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var ev_sys: EventSystem = sandbox.call("get_event_system") as EventSystem
	var modal: EventModal = hud.get_event_modal()

	_check("实机默认开启结算 -> 白昼自动事件弹窗", bool(sandbox.call("is_auto_day_events_enabled")))
	_check("实机默认链路从 res://data/events 加载事件卡 >= 6 张",
		ev_sys.get_registry() != null and ev_sys.get_registry().get_card_count() >= 6)
	_check("实机开局 Day 1 白昼不自动弹窗",
		cycle.day_index == 1 and cycle.phase == GameCycle.Phase.DAY and not ev_sys.is_modal_open() and not modal.visible)
	var ctx: Dictionary = sandbox.call("build_event_context") as Dictionary
	_check("事件上下文携带最新 day / deck_cells / weather / crew",
		int(ctx.get("day", 0)) == 1 and int(ctx.get("deck_cells", 0)) == ops.get_total_deck_columns() * 2 \
		and ctx.get("weather", null) == sandbox.call("get_weather_system") \
		and ctx.get("crew", null) == sandbox.get("_crew"))


	ops.apply_expand_deck(0, 8)
	ops.apply_expand_deck(0, 9)
	ops.apply_expand_deck(0, 3)

	cycle.force_next_phase() # DAY -> NIGHT
	cycle.force_next_phase() # NIGHT -> SUMMARY
	(sandbox.get("_crew") as CrewSystem).recruit_companion(&"nitori")
	await get_tree().process_frame
	await get_tree().process_frame
	var status_rect: Rect2 = hud.get_status_label_rect()
	var stance_rect: Rect2 = hud.get_crew_stance_button_rect()
	_check("SUMMARY 阶段触发同伴登船提示",
		cycle.phase == GameCycle.Phase.SUMMARY and hud.get_recruit_notice_text().begins_with("新同伴登船："))
	_check("SUMMARY 登船提示改显示在黎明横幅独立一行（不再挤进顶栏战报）",
		hud.is_alert_visible() \
		and hud.get_alert_text().contains(hud.get_dawn_recruit_notice_text()) \
		and hud.get_dawn_recruit_notice_text().begins_with("新同伴登船：") \
		and not hud.get_status_text().contains("新同伴登船"))
	_check("SUMMARY 顶栏左侧状态标签右边界 <= 指令[C] 按钮左边界（零像素重叠）",
		stance_rect.size.x > 0.0 and status_rect.end.x <= stance_rect.position.x + 0.01)
	_check("SUMMARY 顶栏行内容不溢出且主按钮仍在视口内",
		not hud.is_status_row_overflowing() and hud.get_main_button_right_edge() <= get_viewport().get_visible_rect().size.x)
	_check("SUMMARY 期间不会提前弹出白昼事件", not ev_sys.is_modal_open())

	# SUMMARY -> Day 2 白昼：milestone 高优事件自动弹出
	cycle.force_next_phase()
	await get_tree().process_frame
	var d2_card: Dictionary = ev_sys.get_active_card()
	_check("Day 2 白昼自动弹窗已打开（EventSystem.is_modal_open）",
		cycle.day_index == 2 and cycle.phase == GameCycle.Phase.DAY and ev_sys.is_modal_open())
	_check("Day 2 弹出 milestone 池高优事件且 EventModal 可见",
		str(d2_card.get("pool", "")) == EventCardRegistry.POOL_MILESTONE and modal.visible and modal.is_visible_in_tree())
	_check("Day 2 弹窗期间 sim_dt == 0.0 且昼夜时钟停止处理",
		is_zero_approx(float(sandbox.call("get_effective_sim_dt", 0.5))) and not cycle.is_processing())
	_check("切入白昼后黎明横幅与登船行一并清空", hud.get_dawn_recruit_notice_text() == "")

	var jade_opt: Dictionary = _find_jade_option(d2_card)
	var jade_before: int = econ.get_spirit_jade()
	var opt_btn: Button = modal.get_option_button(jade_opt.get("id", &"") as StringName) if not jade_opt.is_empty() else null
	_check("Day 2 milestone 卡存在可点的奉纳玉选项按钮", opt_btn != null and not opt_btn.disabled)
	if opt_btn != null:
		opt_btn.pressed.emit()
	await get_tree().process_frame
	# 第 28A 棒同步：D2 主线节点关闭后自动延迟连播今日 day_start 卡，关闭连播卡后 sim_dt 恢复 0.5。
	if ev_sys.is_modal_open() and str(ev_sys.get_active_card().get("pool", "")) == EventCardRegistry.POOL_DAY_START:
		ev_sys.close_modal_without_option()
		await get_tree().process_frame
	_check("点击选项后弹窗关闭、sim_dt 恢复且奉纳玉正确增加",
		not ev_sys.is_modal_open() and not modal.visible \
		and is_equal_approx(float(sandbox.call("get_effective_sim_dt", 0.5)), 0.5) \
		and econ.get_spirit_jade() == jade_before + int(jade_opt.get("jade", 0)) \
		and hud.get_spirit_jade_text() == "奉纳玉 %d" % econ.get_spirit_jade())

	# Day 2 -> Day 3 白昼：频道 A/B 解耦后航程不复现，晨间自动弹出 day_start 日常卡，招募候补进入频道 B 舷边候船
	cycle.force_next_phase() # NIGHT
	cycle.force_next_phase() # SUMMARY
	cycle.force_next_phase() # Day 3 DAY
	await get_tree().process_frame
	var d3_card: Dictionary = ev_sys.get_active_card()
	_check("Day 3 白昼频道 A 回退 day_start 自动弹出且频道 B 有候船名单",
		cycle.day_index == 3 and ev_sys.is_modal_open() \
		and str(d3_card.get("pool", "")) == EventCardRegistry.POOL_DAY_START \
		and not ev_sys.get_dockside_candidate_ids({"day": 3}).is_empty() and modal.visible)
	_check("Day 3 单日自动弹窗计数严格为 1", ev_sys.get_auto_popups_today() == 1)
	ev_sys.close_modal_without_option()
	await get_tree().process_frame
	_check("Day 3 关闭弹窗后昼夜时钟恢复处理", not ev_sys.is_modal_open() and cycle.is_processing() == cycle.is_running)

	sandbox.free()


# —— 6b-1. M3 Step 2b：白昼硬封顶 AP / 零弹窗祈愿 / 打捞容错 / UI 防点击失效 ——

func _test_m3_step2b_day_actions_and_ap_cap() -> void:
	print("[m3.2b.1 白昼硬封顶 AP、打捞/祈愿双行动与 UI 防点击失效]")
	var sandbox: Node = _spawn_sandbox()
	_check("2b.1 m2_sandbox 可实例化", sandbox != null)
	if sandbox == null:
		return
	await get_tree().process_frame

	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var econ: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var ev_sys: EventSystem = sandbox.call("get_event_system") as EventSystem
	var da_panel: HudDayActions = hud.get_day_actions()

	_check("开局基础白昼行动点为 1/1",
		int(sandbox.call("get_day_ap_max")) == 1 and int(sandbox.call("get_day_ap_remaining")) == 1)
	_check("HudDayActions 在 DAY 阶段可见且不与镜头胶囊/同伴条重叠",
		da_panel != null and da_panel.is_panel_visible() \
		and da_panel.get_global_rect().end.y <= hud.get_camera_capsule_rect().position.y + 0.5)

	var salvage_btn: Button = da_panel.get_salvage_button()
	var prayer_btn: Button = da_panel.get_prayer_button()
	var salvage_id_before: int = salvage_btn.get_instance_id()
	var prayer_id_before: int = prayer_btn.get_instance_id()
	var children_ignore_mouse: bool = true
	for b: Button in [salvage_btn, prayer_btn]:
		for ch: Node in b.get_children():
			if ch is Control and (ch as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
				children_ignore_mouse = false
	_check("行动按钮内部无阻挡点击的子节点（MOUSE_FILTER_IGNORE）", children_ignore_mouse)

	# 扩建到 >= 24 甲板格 + 招募同伴：AP 仅提升到硬封顶 2，绝不随同伴线性膨胀
	econ.add_scrap(500, ScrapEconomy.REASON_REFUND)
	for col: int in [3, 2, 1, 8, 9, 10, 11, 12, 13]:
		ops.apply_expand_deck(0, col)
	crew.recruit_companion(&"nitori")
	sandbox.call("_reset_day_actions_for_new_day")
	_check("大船达标 (>=24 格) 后 AP 硬封顶为 2 且不随同伴数超限",
		ops.get_total_deck_columns() * 2 >= 24 \
		and crew.get_companion_count() >= 1 \
		and int(sandbox.call("get_day_ap_max")) == 2 \
		and int(sandbox.call("get_day_ap_remaining")) == 2)

	# 铺设 1 台抽水泵以校验祈愿对 pump_efficiency 的加成
	var controller: BuildController = sandbox.get("_controller") as BuildController
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"pump_1x1")
	controller.place_at(Vector2i(5, 8))
	flood.rebuild_topology()
	var comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	var base_trip: float = flood.get_effective_power_trip_threshold_pct()
	var base_pump_mult: float = flood.get_compartment_pump_efficiency_multiplier(comp.id)

	# 通过真实按钮 pressed 触发海上打捞（弹窗成功开启才扣 1 AP）
	salvage_btn.pressed.emit()
	_check("点击海上打捞按钮成功拉起弹窗并消耗 1 AP (2 -> 1)",
		ev_sys.is_modal_open() and int(sandbox.call("get_day_ap_remaining")) == 1)
	ev_sys.close_modal_without_option()
	_check("弹窗关闭后按钮节点实例 ID 复用未重建",
		da_panel.get_salvage_button().get_instance_id() == salvage_id_before \
		and da_panel.get_prayer_button().get_instance_id() == prayer_id_before)

	# 通过真实按钮 pressed 触发神社祈愿（零弹窗、即时生效、每日限 1 次）
	prayer_btn.pressed.emit()
	_check("点击神社祈愿按钮零弹窗生效并消耗 1 AP (1 -> 0)",
		not ev_sys.is_modal_open() \
		and bool(sandbox.call("is_prayed_today")) \
		and int(sandbox.call("get_day_ap_remaining")) == 0 \
		and prayer_btn.disabled and salvage_btn.disabled)
	_check("祈愿通过 ModifierStack 精确施加 +8.0 跳闸阈值与 +0.05 泵效",
		is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip + 8.0) \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp.id), base_pump_mult + 0.05))

	# 阶段切换显隐与次日清除祈愿 Buff
	cycle.force_next_phase() # NIGHT
	_check("HudDayActions 在 NIGHT 阶段自动隐藏", not da_panel.is_panel_visible())
	cycle.force_next_phase() # SUMMARY
	_check("HudDayActions 在 SUMMARY 阶段自动隐藏", not da_panel.is_panel_visible())
	cycle.force_next_phase() # 次日 DAY
	_check("次日 DAY 自动清除祈愿 Buff 并刷新 AP=2",
		da_panel.is_panel_visible() \
		and not bool(sandbox.call("is_prayed_today")) \
		and int(sandbox.call("get_day_ap_remaining")) == 2 \
		and is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip) \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp.id), base_pump_mult))

	# 无卡可捞时不扣 AP 且给出提示
	var empty_reg: EventCardRegistry = EventCardRegistry.new()
	ev_sys.setup(econ, flood, sandbox.get("_hazards"), crew, sandbox.call("get_weather_system"), ops, empty_reg, 1234)
	var salvage_empty_ok: bool = bool(sandbox.call("perform_day_salvage"))
	_check("打捞池无可用事件时不扣 AP 并给出顶栏提示",
		not salvage_empty_ok \
		and int(sandbox.call("get_day_ap_remaining")) == 2 \
		and hud.get_status_text().contains("暂无漂流物可打捞"))

	# AP 状态快照导入导出
	sandbox.call("import_day_actions_state", {"version": 1, "day_ap_remaining": 1, "day_ap_max": 2, "prayed_today": true})
	var snap: Dictionary = sandbox.call("export_day_actions_state") as Dictionary
	_check("AP 与祈愿状态完整接入版本化快照",
		int(snap.get("day_ap_remaining", -1)) == 1 and bool(snap.get("prayed_today", false)) \
		and is_equal_approx(flood.get_effective_power_trip_threshold_pct(), base_trip + 8.0))

	sandbox.free()


# —— 6b-2. M3 Step 2b：高危天气夜奉纳玉确定性保底 ——

func _test_m3_step2b_hazard_night_jade_reward() -> void:
	print("[m3.2b.2 高潮夜保底与无伤额外奉纳玉]")
	var sandbox: Node = _spawn_sandbox()
	_check("2b.2 m2_sandbox 可实例化", sandbox != null)
	if sandbox == null:
		return
	await get_tree().process_frame

	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var econ: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var weather: WeatherSystem = sandbox.call("get_weather_system") as WeatherSystem

	# 1) 含芯片灾害夜 + 0 掉血 -> 发放 +1 奉纳玉并在黎明横幅展示
	var hazard_card: Dictionary = {}
	for c: Dictionary in weather.get_registry().get_all_cards():
		if (c.get("chips", []) as Array).size() >= 1:
			hazard_card = c
			break
	_check("存在含芯片灾害天气卡", not hazard_card.is_empty())
	var jade_before: int = econ.get_spirit_jade()
	cycle.day_index = 3
	weather.import_state({"current_day": cycle.day_index, "forecast_card_id": String(hazard_card["id"]), "is_active": false})
	cycle.force_next_phase() # DAY -> NIGHT
	var scrap_before: int = econ.get_scrap()
	var open_panel := InputEventKey.new()
	open_panel.pressed = true
	open_panel.keycode = KEY_F1
	sandbox.debug_panel._input(open_panel)
	var skip := sandbox.debug_panel.find_child("SkipNight", true, false) as Button
	_check("跳夜仅从 F1 面板操作", not hud._main_button.visible and skip != null and skip.is_visible_in_tree())
	skip.pressed.emit()
	sandbox.debug_panel._input(open_panel)
	_check("跳过高危夜不奖励过夜废料", cycle.phase == GameCycle.Phase.SUMMARY and cycle.was_night_skipped and econ.get_scrap() == scrap_before)
	_check("跳过高危夜无奉纳玉且标明跳过与额度", econ.get_spirit_jade() == jade_before and hud.get_dawn_jade_reward_text().is_empty() and hud.get_alert_text().contains("调试跳过黑夜") and hud.get_alert_text().contains("抢修废料 0/25"))
	cycle.day_index = 1
	cycle.force_next_phase()
	weather.import_state({"current_day": cycle.day_index, "forecast_card_id": String(hazard_card["id"]), "is_active": false})
	cycle.force_next_phase()
	scrap_before = econ.get_scrap()
	cycle.advance(cycle.time_left)
	_check("正常过夜恢复 +15 废料", not cycle.was_night_skipped and econ.get_scrap() == scrap_before + 15)
	_check("第2天灾害夜无伤仅给废料", cycle.day_index == 2 and econ.get_spirit_jade() == jade_before and hud.get_alert_text().contains("普通夜"))
	cycle.force_next_phase()
	_check("第3天保底灾害且显示高潮夜", cycle.day_index == 3 and weather.get_forecast_card().chips.size() > 0 and hud.get_weather_label_text().contains("高潮夜"))
	cycle.force_next_phase()
	_check("夜间保留高潮提示", hud.get_weather_label_text().contains("高潮夜"))
	cycle.advance(cycle.time_left)
	_check("高潮夜无伤通关发放 +2 奉纳玉且黎明横幅展示",
		econ.get_spirit_jade() == jade_before + 2 and hud.get_alert_text().contains("高潮夜保底 +1 玉") \
		and hud.get_alert_text().contains("无伤额外奖励 +1 玉"))

	# 2) 无芯片常规夜 + 0 掉血 -> 不发放奉纳玉
	cycle.force_next_phase() # DAY
	var calm_card: Dictionary = {}
	for c: Dictionary in weather.get_registry().get_all_cards():
		if (c.get("chips", []) as Array).is_empty():
			calm_card = c
			break
	if not calm_card.is_empty():
		var jade_calm_before: int = econ.get_spirit_jade()
		weather.import_state({"current_day": cycle.day_index, "forecast_card_id": String(calm_card["id"]), "is_active": false})
		cycle.force_next_phase() # NIGHT
		cycle.advance(cycle.time_left) # SUMMARY
		_check("无芯片平静夜不发放灾害抗洪奉纳玉", econ.get_spirit_jade() == jade_calm_before)
		cycle.force_next_phase() # DAY

	# 3) 含芯片灾害夜但船体掉血 > 0 -> 只发保底
	cycle.day_index = 6
	var jade_dmg_before: int = econ.get_spirit_jade()
	weather.import_state({"current_day": cycle.day_index, "forecast_card_id": String(hazard_card["id"]), "is_active": false})
	cycle.force_next_phase() # NIGHT
	hazards.apply_flood_damage(1)
	cycle.advance(cycle.time_left) # SUMMARY
	_check("含芯片灾害夜船体掉血时只发放保底奉纳玉", econ.get_spirit_jade() == jade_dmg_before + 1)

	sandbox.free()


# —— 6b-3. M3 Step 2b：奉纳玉限定家具闭环 + 虚构家具卡零代码真解耦 ——

func _test_m3_step2b_milestone_furniture_and_phantom_card() -> void:
	print("[m3.2b.3 奉纳玉限定家具闭环、泵配额隔离、撤销退玉与虚构卡零代码解耦]")
	var sandbox: Node = _spawn_sandbox()
	_check("2b.3 m2_sandbox 可实例化", sandbox != null)
	if sandbox == null:
		return
	await get_tree().process_frame

	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var econ: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var ev_sys: EventSystem = sandbox.call("get_event_system") as EventSystem
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var catalog: Dictionary = sandbox.get("_controller").get("_catalog") as Dictionary

	var bell_id: StringName = StringName("shrine_bell_" + "1x1")
	var filter_id: StringName = StringName("seawater_filter_" + "1x1")
	hud.set_build_tab("energy")
	var bell_btn: Button = hud.get_special_furniture_button(bell_id)
	var filter_btn: Button = hud.get_special_furniture_button(filter_id)
	_check("HUD 能源与家具栏存在风铃与滤水器按钮，且未解锁前滤水器隐藏、风铃可见",
		bell_btn != null and filter_btn != null and bell_btn.visible and not filter_btn.visible)

	# 铺设 1 台抽水泵并扩建第二个分舱
	econ.add_scrap(200, ScrapEconomy.REASON_REFUND)
	ops.apply_expand_deck(0, 8)
	ops.apply_expand_deck(0, 9)
	ops.apply_expand_deck(0, 10)
	# 为滤水器的舱域效果构造历史双分舱夹具。
	ops.apply_build_partition(Vector2i(8, 8))
	flood.rebuild_topology()
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"pump_1x1")
	_check("左舱放置抽水泵 (6,8)", controller.place_at(Vector2i(6, 8)))
	flood.rebuild_topology()
	var comp_left: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(6, 8))
	var comp_right: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(9, 8))
	_check("左右双水密分舱就绪", comp_left != null and comp_right != null and comp_left.id != comp_right.id)

	var owner: StringName = catalog[filter_id].owner_crew_id
	_check("招募滤水器归属船员", controller.crew.recruit_companion(owner))
	# 第 16 棒：滤水器已移除 required_flag 硬锁，仅保留荷取在船条件；招募后无需旗标即显露并可建造。
	hud.set_build_tab("special")
	hud.refresh_special_furniture_buttons()
	_check("招募荷取后滤水器无需旗标立即显露", filter_btn.visible)
	hud.set_build_tab("energy")
	hud.refresh_special_furniture_buttons()
	econ.add_spirit_jade(5, ScrapEconomy.REASON_EVENT)
	# 另选仍带 required_flag 的算力锅验证限定家具未解锁旗标时被拒绝。
	var pot_id: StringName = StringName("big_fat_fish_pot_" + "1x1")
	var pot_btn: Button = hud.get_special_furniture_button(pot_id)
	_check("带 required_flag 的算力锅未解锁前隐藏", pot_btn != null and not pot_btn.visible)
	controller.select_block(pot_id)
	_check("未解锁 required_flag 时建造限定家具被拒绝", not controller.place_at(Vector2i(4, 8)))

	controller.select_block(filter_id)
	var base_left_trip: float = flood.get_compartment_effective_power_trip_threshold_pct(comp_left.id)
	var base_right_trip: float = flood.get_compartment_effective_power_trip_threshold_pct(comp_right.id)
	var jade_before_filter: int = econ.get_spirit_jade()
	_check("同舱已装泵时仍可建造滤水器 (4,8) 且扣除 1 奉纳玉",
		controller.place_at(Vector2i(4, 8)) and econ.get_spirit_jade() == jade_before_filter - 1)
	_check("滤水器不占用单舱 1 台抽水泵配额且仅提升所在分舱跳闸阈值至常规上限 80.0%",
		comp_left.effective_pump_count == 1 \
		and is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(comp_left.id), minf(base_left_trip + 20.0, 80.0)) \
		and is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(comp_right.id), base_right_trip))

	# 建造全船限 1 座的风铃：全船泵效 +10%、扣 2 奉纳玉、二次建造被 max_per_ship 拦截
	var mult_before_bell: float = flood.get_compartment_pump_efficiency_multiplier(comp_left.id)
	var jade_before_bell: int = econ.get_spirit_jade()
	controller.select_block(bell_id)
	_check("建造镇浪风铃 (9,8) 成功并扣除 2 奉纳玉",
		controller.place_at(Vector2i(9, 8)) and econ.get_spirit_jade() == jade_before_bell - 2)
	_check("镇浪风铃被动修饰器生效：全船泵效 +0.10",
		is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_left.id), mult_before_bell + 0.10))
	_check("镇浪风铃受 max_per_ship=1 限制无法建造第 2 座", not controller.place_at(Vector2i(10, 8)))

	# Ctrl+Z 撤销后奉纳玉原样退还且修饰器立即移除
	_check("撤销建造风铃成功", controller.request_undo())
	_check("撤销风铃后奉纳玉原样退还且全船泵效修饰器立即移除",
		econ.get_spirit_jade() == jade_before_bell \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_left.id), mult_before_bell))

	# X 键拆除滤水器后奉纳玉退还且分舱跳闸阈值恢复基线
	_check("拆除滤水器 (4,8) 成功", controller.remove_at(Vector2i(4, 8)))
	_check("拆除滤水器后奉纳玉退还且分舱跳闸阈值恢复基线",
		econ.get_spirit_jade() == jade_before_filter \
		and is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(comp_left.id), base_left_trip))

	# 虚构家具卡 test_relic_totem 零引擎改动真解耦验证
	var phantom_id: StringName = &"test_relic_totem"
	var phantom_spec: Dictionary = {
		"id": "test_relic_totem",
		"display_name": "虚构图腾",
		"size": {"x": 1, "y": 1},
		"blocking": false,
		"speed_multiplier": 1.0,
		"color": "#AA66CC",
		"cost": 5,
		"spirit_jade_cost": 1,
		"max_per_ship": 1,
		"required_flag": "",
		"passive_modifiers": [
			{"scope": "ship", "target": "flood", "stat_key": "pump_efficiency", "op": "MULT", "value": 0.25}
		],
	}
	var phantom_def: BlockDefinition = BlockDefinition.new()
	phantom_def.id = phantom_id
	phantom_def.display_name = "虚构图腾"
	phantom_def.size = Vector2i(1, 1)
	phantom_def.blocking = false
	phantom_def.speed_multiplier = 1.0
	phantom_def.color = Color.html("#AA66CC")
	catalog[phantom_id] = phantom_def
	controller.register_block_meta(phantom_spec)
	flood.register_furniture_spec(phantom_spec)

	var jade_before_phantom: int = econ.get_spirit_jade()
	var mult_before_phantom: float = flood.get_compartment_pump_efficiency_multiplier(comp_left.id)
	controller.select_block(phantom_id)
	_check("动态注入虚构家具卡 test_relic_totem 零代码建造与被动修饰器生效",
		controller.place_at(Vector2i(10, 8)) \
		and econ.get_spirit_jade() == jade_before_phantom - 1 \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_left.id), mult_before_phantom + 0.25))
	_check("撤销虚构家具卡后奉纳玉退还且修饰器移除",
		controller.request_undo() \
		and econ.get_spirit_jade() == jade_before_phantom \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_left.id), mult_before_phantom))

	grid.get_all_occupants() if grid.has_method("get_all_occupants") else []
	sandbox.free()


# —— 6b. 递归插图索引与缺失占位回退验证 ——

func _test_recursive_illustration_index_and_fallback() -> void:
	print("[m3.2a-arch.2 EventModal 递归插图索引与回退校验]")
	var modal: EventModal = EventModal.new()
	add_child(modal)
	modal.setup()

	var built_idx: Dictionary = modal.rebuild_illustration_index()
	_check("EventModal 默认扫描 res://assets/sprites/events 建立索引且缺失键返回空串",
		built_idx.has("evt_bg_deck_dawn") \
		and modal.get_illustration_path("evt_bg_deck_dawn").ends_with("evt_bg_deck_dawn.png") \
		and modal.get_illustration_path("evt_nonexistent_placeholder_key") == "")

	# 展示缺失插图键的卡带应安全回退占位框，不崩溃
	modal.show_card({
		"id": &"test_illus_fallback",
		"title": "缺失插图测试",
		"body": "回退占位校验",
		"illustration_key": "evt_nonexistent_placeholder_key",
		"options": [
			{"id": &"a", "label": "A", "unlocked": true},
			{"id": &"b", "label": "B", "unlocked": true},
		],
	})
	_check("缺失插图键时安全显示和纸占位框",
		modal.is_modal_visible() and modal.is_illustration_placeholder_visible())
	modal.hide_modal()

	# 递归子目录扫描与重名文件告警校验
	var tmp_sprite_dir := "user://m3_sprites_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("%s/generic" % tmp_sprite_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("%s/special" % tmp_sprite_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("%s/weather" % tmp_sprite_dir))

	for rel_p: String in [
		"%s/generic/evt_sub_alpha.png" % tmp_sprite_dir,
		"%s/special/evt_sub_dup.png" % tmp_sprite_dir,
		"%s/weather/evt_sub_dup.png" % tmp_sprite_dir,
	]:
		var f: FileAccess = FileAccess.open(rel_p, FileAccess.WRITE)
		if f != null:
			f.store_string("dummy")
			f.close()

	var tmp_idx: Dictionary = modal.rebuild_illustration_index(tmp_sprite_dir)
	var dup_warnings: Array[String] = modal.get_illustration_duplicates()
	var alpha_path: String = modal.get_illustration_path("evt_sub_alpha", tmp_sprite_dir)
	var dup_path: String = modal.get_illustration_path("evt_sub_dup", tmp_sprite_dir)
	_remove_dir_recursive(tmp_sprite_dir)

	_check("EventModal 支持多子目录递归索引并捕获重名贴图键告警",
		tmp_idx.size() == 2 \
		and alpha_path == "%s/generic/evt_sub_alpha.png" % tmp_sprite_dir \
		and dup_path == "%s/special/evt_sub_dup.png" % tmp_sprite_dir \
		and dup_warnings.size() == 1 \
		and dup_warnings[0].contains("evt_sub_dup"))

	modal.free()


# —— 6b. 正式事件卡、三层插图闭环、头像回退与残留清理校验 ——

func _test_event_catalog_illustrations_and_clean_root() -> void:
	print("[M3 正式事件、500 行红线、三层插图闭环与残留清理]")
	var reg: EventCardRegistry = EventCardRegistry.new()
	_check("插图自检加载正式事件目录且零错误",
		reg.load_from_file() and reg.get_last_load_errors().is_empty())

	var all_under_500: bool = true
	for fpath: String in reg.get_loaded_files():
		var txt: String = _read_text(fpath)
		var lines: int = txt.split("\n").size()
		if lines > 500:
			printerr("防膨胀超限: %s 行数 %d > 500" % [fpath, lines])
			all_under_500 = false
	_check("全部事件 JSON 子包 <= 500 行", all_under_500)

	var modal: EventModal = EventModal.new()
	add_child(modal)
	modal.setup()
	var crew_reg: CrewCardRegistry = CrewCardRegistry.new()
	crew_reg.load_from_file()
	modal.bind_crew_registry(crew_reg)
	var index: Dictionary = modal.rebuild_illustration_index()
	var valid_layers: Array[String] = ["generic", "weather", "special", "dispatch_duo", "recycled", "ship_daily_v05", "sea_encounters_v05"]
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	var explicit_art := ConfigLoader.get_dict(manifest, "event_illustrations")
	var all_indexed_art_ok := true
	# Cache a successful decode by exact path, not hundreds of live textures.
	var decoded_paths := {}
	for key: String in index:
		var path: String = index[key]
		var layer := path.trim_prefix("res://assets/sprites/events/").get_slice("/", 0)
		var texture := ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null
		if (not valid_layers.has(layer) and explicit_art.get(key) != path) or texture == null:
			printerr("插图分层或加载错误: %s" % path)
			all_indexed_art_ok = false
		else:
			decoded_paths[path] = true
	_check("658 张插图均来自分层目录或显式登记、可加载且零未声明重名",
		index.size() == Baseline.count("manifest_event_illustrations") and all_indexed_art_ok and modal.get_illustration_duplicates().is_empty())

	var seen_layers: Dictionary = {}
	var all_art_ok: bool = true
	for card: Dictionary in reg.get_all_cards():
		var ikey: String = str(card.get("illustration_key", ""))
		var ipath: String = modal.get_illustration_path(ikey)
		if ikey == "" or ipath == "" or not ResourceLoader.exists(ipath):
			printerr("缺图: card=%s key=%s path=%s" % [str(card.get("id", "")), ikey, ipath])
			all_art_ok = false
			continue
		if not decoded_paths.has(ipath):
			printerr("事件卡插图未通过 Texture2D 实载: %s" % ipath)
			all_art_ok = false
		if ipath.contains("/generic/"):
			seen_layers["generic"] = true
		elif ipath.contains("/weather/"):
			seen_layers["weather"] = true
		elif ipath.contains("/special/"):
			seen_layers["special"] = true
	_check("676 张事件卡全部解析到非空 Texture2D 且覆盖 generic/weather/special 三层",
		all_art_ok and seen_layers.has("generic") and seen_layers.has("weather") and seen_layers.has("special"))
	var ref_keys: Array[String] = reg.get_all_referenced_illustration_keys()
	var declared_keys: Array = explicit_art.keys()
	declared_keys.sort()
	_check("get_all_referenced_illustration_keys 同时收集主图与差分并与 658 清单键集合一致",
		ref_keys.size() == Baseline.count("manifest_event_illustrations") and ref_keys == declared_keys and ref_keys == _sorted_strings(ref_keys))
	var gp_declared: Dictionary = ConfigLoader.get_dict(manifest, "guest_portraits")
	var gp_ok: bool = gp_declared.size() == Baseline.count("manifest_guest_portraits")
	for gpk: Variant in gp_declared.keys():
		var gpp: String = str(gp_declared[gpk])
		var gpt: Texture2D = ResourceLoader.load(gpp) as Texture2D if ResourceLoader.exists(gpp, "Texture2D") else null
		if gpt == null or gpt.get_size() != Vector2(256, 256):
			gp_ok = false
	_check("manifest guest_portraits 5 张客座头像均实载且精确 256×256", gp_ok)

	# 独立弹窗使用专属事件的显式发言人。
	var explicit_card := reg.get_card(&"milestone_recruit_" + String(crew_reg.get_default_captain_card().id))
	modal.show_card(explicit_card)
	var portrait_rect: TextureRect = modal.get("_speaker_portrait") as TextureRect
	_check("专属事件的显式发言人头像可加载",
		modal.is_speaker_badge_visible() and portrait_rect != null and portrait_rect.visible and portrait_rect.texture != null)
	modal.hide()
	modal.free()

	# 检查 events 根目录无平铺图片残留，且项目根目录无 event_salvaged_seawater_filter* 残留
	var events_root_clean: bool = true
	var ev_dir: DirAccess = DirAccess.open("res://assets/sprites/events")
	if ev_dir != null:
		ev_dir.list_dir_begin()
		var fname: String = ev_dir.get_next()
		while fname != "":
			if not fname.begins_with(".") and not ev_dir.current_is_dir():
				var path := "res://assets/sprites/events/" + fname.trim_suffix(".import")
				if not explicit_art.values().has(path):
					events_root_clean = false
			fname = ev_dir.get_next()
		ev_dir.list_dir_end()
	var proj_root_clean: bool = true
	var root_dir: DirAccess = DirAccess.open("res://")
	if root_dir != null:
		root_dir.list_dir_begin()
		var rname: String = root_dir.get_next()
		while rname != "":
			if rname.begins_with("event_salvaged_seawater_filter"):
				proj_root_clean = false
			rname = root_dir.get_next()
		root_dir.list_dir_end()
	_check("events/ 根目录只允许显式登记的插图和导入旁文件，项目根目录无过滤桶图片残留",
		events_root_clean and proj_root_clean)


# —— 6c. Step 3a：SSR 大肥鱼奇遇、红澡盆彩蛋联动、文文新闻双刃剑与 min_scrap 门控 ——

func _test_step3a_ssr_fish_and_meme_synergy() -> void:
	print("[m3.3a.2 SSR 奇遇、红澡盆彩蛋联动、刷怪倍率修饰器与 min_scrap 门控]")
	var cfg: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	cfg.merge(ConfigLoader.load_dict("res://data/m2_config.json"), true)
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
	var reg: EventCardRegistry = _full_events
	var ev_sys: EventSystem = EventSystem.new()
	ev_sys.setup(econ, flood, hazards, null, null, ops, reg, 2026)

	# 1) SSR 大肥鱼元数据校验与选项 1（5 天修饰器 + unlocked_big_fat_fish_pot）
	var fish_card: Dictionary = reg.get_card(&"salvage_big_fat_fish")
	var fish_min_day: int = 0
	for c_var: Variant in fish_card.get("conditions", []) as Array:
		var cd: Dictionary = c_var as Dictionary
		if str(cd.get("type", "")) == "min_day":
			fish_min_day = int((cd.get("params", {}) as Dictionary).get("day", 0))
	_check("Step3a: salvage_big_fat_fish 权重为 10、unique_per_run=true、min_day=3",
		int(fish_card.get("weight", 0)) == 10 and bool(fish_card.get("unique_per_run", false)) and fish_min_day == 3)

	# 废料不足时 feed_white_rice 锁定
	econ.spend_scrap(econ.get_scrap(), ScrapEconomy.REASON_BUILD)
	ev_sys.on_day_started(3)
	var base_repair: float = hazards.get_repair_seconds()
	ev_sys.call("_open_event", fish_card, 3, ev_sys.call("_build_eval_context", 3, {}))
	_check("Step3a: 废料为 0 时 feed_white_rice 锁定且 resolve_option 被拒绝",
		not ev_sys.resolve_option(&"feed_white_rice"))
	ev_sys.close_modal_without_option()

	# 补足废料后结算 feed_white_rice
	var st_fish: Dictionary = ev_sys.export_state()
	st_fish["triggered_unique_ids"] = []
	ev_sys.import_state(st_fish)
	econ.add_scrap(20, ScrapEconomy.REASON_EVENT)
	var scrap_pre_fish: int = econ.get_scrap()
	ev_sys.call("_open_event", fish_card, 3, ev_sys.call("_build_eval_context", 3, {}))
	_check("Step3a: 废料充足时 feed_white_rice 结算成功：扣10废料、+2玉、修补-0.5s、置旗标",
		ev_sys.resolve_option(&"feed_white_rice") \
		and econ.get_scrap() == scrap_pre_fish - 10 \
		and econ.get_spirit_jade() == 2 \
		and is_equal_approx(hazards.get_repair_seconds(), maxf(base_repair - 0.5, 0.5)) \
		and bool(ev_sys.get_flag("unlocked_big_fat_fish_pot", false)))

	# 5 天修饰器跨天倒计时：Day 4~7 仍生效，Day 8 到期清理
	ev_sys.on_day_started(7)
	_check("Step3a: 第 7 天（经过 4 天）大肥鱼 5 天修饰器仍生效",
		ev_sys.get_timed_modifiers().size() == 2 and is_equal_approx(hazards.get_repair_seconds(), maxf(base_repair - 0.5, 0.5)))
	ev_sys.on_day_started(8)
	_check("Step3a: 第 8 天（经过 5 天）大肥鱼 5 天修饰器自动清理回基线",
		ev_sys.get_timed_modifiers().is_empty() and is_equal_approx(hazards.get_repair_seconds(), base_repair))

	# 2) 红澡盆彩蛋联动：unlocked_seawater_filter 为 false 时锁定，true 时解锁
	var tub_card: Dictionary = reg.get_card(&"salvage_red_tub")
	ev_sys.call("_open_event", tub_card, 8, ev_sys.call("_build_eval_context", 8, {}))
	_check("Step3a: 未解锁海水过滤器时红澡盆联动彩蛋锁定",
		not ev_sys.resolve_option(&"shout_filter_back"))
	ev_sys.close_modal_without_option()

	var st_tub: Dictionary = ev_sys.export_state()
	st_tub["triggered_unique_ids"] = []
	(st_tub["flags"] as Dictionary)["unlocked_seawater_filter"] = true
	ev_sys.import_state(st_tub)
	var scrap_pre_tub: int = econ.get_scrap()
	var jade_pre_tub: int = econ.get_spirit_jade()
	ev_sys.call("_open_event", tub_card, 8, ev_sys.call("_build_eval_context", 8, {}))
	_check("Step3a: 解锁海水过滤器后红澡盆联动彩蛋解锁并正确发放废料+16（D8 阶梯 ×1.35）/奉纳玉+1",
		ev_sys.resolve_option(&"shout_filter_back") \
		and econ.get_scrap() == scrap_pre_tub + 16 \
		and econ.get_spirit_jade() == jade_pre_tub + 1)

	# 3) 文文新闻双刃剑：hazard.spawn_rate_multiplier +15% 写入 HazardManager 并跨天清零
	hazards.configure_night_context(8, 10, 0)
	var rate_before: float = float(hazards.get_current_pressure_profile().get("rate_multiplier", 1.0))
	var interval_before: float = hazards.get_spawn_interval()
	var bun_card: Dictionary = reg.get_card(&"day_bunbunmaru_extra")
	ev_sys.call("_open_event", bun_card, 8, ev_sys.call("_build_eval_context", 8, {}))
	_check("Step3a: 文文新闻 play_along_drama 结算成功并精准提升 spawn_rate_multiplier +15%",
		ev_sys.resolve_option(&"play_along_drama") \
		and is_equal_approx(float(hazards.get_current_pressure_profile().get("rate_multiplier", 1.0)), rate_before * 1.15) \
		and hazards.get_spawn_interval() < interval_before)
	ev_sys.on_day_started(9)
	hazards.configure_night_context(9, 10, 0)
	_check("Step3a: 跨天后文文新闻 spawn_rate_multiplier 自动清理",
		ev_sys.get_timed_modifiers().is_empty() \
		and is_equal_approx(float(hazards.get_current_pressure_profile().get("rate_multiplier", 1.0)), float(hazards.compute_night_pressure_profile(9, 10, 0).get("rate_multiplier", 1.0))))

	ev_sys.dispose()
	flood.dispose()
	hazards.free()
	econ.free()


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
	econ2.free()
	flood.dispose()
	flood2.dispose()
	hazards.free()
	econ.free()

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
		"pump_" + "1x1",
		"crate_" + "1x1",
		"shrine_bell_" + "1x1",
		"seawater_filter_" + "1x1",
		"test_relic_" + "totem",
	]
	var bare_rng_tokens: Array[String] = ["randf(", "randi("]
	var id_audited: Array[String] = [
		"res://core/card_loader.gd",
		"res://core/event_card_registry.gd",
		"res://core/event_system.gd",
		"res://scenes/event_modal.gd",
		"res://core/scrap_economy.gd",
		"res://scenes/hud_day_actions.gd",
	]
	var furniture_2b_tokens: Array[String] = [
		"shrine_bell_" + "1x1",
		"seawater_filter_" + "1x1",
		"test_relic_" + "totem",
	]
	var furniture_2b_audited: Array[String] = [
		"res://scenes/build_controller.gd",
		"res://core/flood_system.gd",
	]
	var rng_audited: Array[String] = [
		"res://core/card_loader.gd",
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
	for path: String in furniture_2b_audited:
		var text: String = _read_text(path)
		if text == "":
			clean_ids = false
			continue
		for token: String in furniture_2b_tokens:
			if text.contains(token):
				printerr("审计违规 [%s] 发现硬编码 2b 家具 ID: %s" % [path, token])
				clean_ids = false
	_check("事件引擎、行动面板与 2b 家具管线零具体 ID 硬编码", clean_ids)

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


static func _remove_dir_recursive(res_dir: String) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(res_dir)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child_res: String = "%s/%s" % [res_dir, entry]
			if dir.current_is_dir():
				_remove_dir_recursive(child_res)
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child_res))
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _test_recruit_cards() -> void:
	var path: String = "res://data/events/milestone/crew_unlock/"
	var tested: int = 0
	# Take the catalog, captain and starting balance from a real sandbox once.
	# Keep mutable recruitment state local to each card. The actor test below
	# still runs through the complete scene and its EventBus subscriptions.
	var recruit_game: Node = _spawn_sandbox()
	var cfg: Dictionary = recruit_game._load_config()
	var catalog: Dictionary = recruit_game._grid.block_rules
	var cards: CrewCardRegistry = recruit_game._crew.get_registry()
	var captain: StringName = recruit_game._crew.get_captain_id()
	var run_seed: int = recruit_game.run_seed
	var slot_rules: Dictionary = recruit_game.voyage.config.get("crew_slots", {})
	recruit_game._economy.add_scrap(100, ScrapEconomy.REASON_EVENT)
	recruit_game._economy.add_spirit_jade(2)
	var initial: Dictionary = recruit_game._economy.export_state()
	var starting_scrap: int = recruit_game._economy.get_scrap()
	recruit_game.free()
	for file: String in DirAccess.get_files_at(path):
		if not file.ends_with(".json"):
			continue
		var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + file))
		var card: Dictionary = pack.cards[0]
		var grid := GridModel.from_config(cfg)
		grid.allow_interior_windows = true
		grid.block_rules = catalog
		var ops := M2DeckOps.new()
		ops.setup(grid, cfg, true)
		ops.build_initial_world(cfg)
		ops.place_initial_breaker_box(cfg)
		var flood := FloodSystem.new()
		flood.setup(grid, ops, cfg.get("flood", {}) as Dictionary)
		var hazards := HazardManager.new()
		hazards.setup(cfg, grid, false, ops.get_window_cells(), ops.get_leak_rows())
		hazards.bind_hull_ops(ops)
		var econ := ScrapEconomy.new()
		econ.setup(cfg, true)
		econ.bind_shared_modifier_stack(flood.get_stat_modifier_stack())
		hazards.bind_shared_modifier_stack(flood.get_stat_modifier_stack())
		hazards.bind_economy(econ)
		var crew := CrewSystem.new()
		crew.setup(grid, ops, flood, hazards, null, cards, captain, captain, slot_rules)
		var events := EventSystem.new()
		events.block_catalog = catalog
		events.setup(econ, flood, hazards, crew, null, ops, EventCardRegistry.new(), run_seed)
		crew.forms.events = events
		ops.apply_expand_deck(0, 3)
		ops.apply_expand_deck(0, 8)
		var restored: bool = econ.import_state(initial)
		_check("招募前还原初始船员、余额和事件状态 " + file,
			restored and crew.get_captain_id() == captain and crew.get_companion_count() == 0
			and econ.get_scrap() == starting_scrap and econ.get_spirit_jade() == 2
			and not events.is_modal_open() and events.get_opened_today().is_empty())
		var ctx: Dictionary = {"day": 10, "deck_cells": 30}
		var member: StringName = StringName(card.speaker_card_id)
		_check("单卡注册 " + file, events.get_registry().load_from_array(pack.cards))
		for gate: Dictionary in card.conditions:
			if gate.type == "min_block_count":
				_check("缺设施不能造访", events.trigger_pool(card.pool, ctx).is_empty())
				grid.place_occupant(Vector2i(4, 8), Vector2i.ONE, false, 1.0, StringName(gate.params.block_id))
		if member == crew.get_captain_id():
			_check("默认船长禁止分身 " + file, events.trigger_pool(card.pool, ctx).is_empty())
			crew.import_state({"captain_id": crew.get_registry().get_recruitable_companion_cards()[0].id})
		var prior: Dictionary = events.export_state()
		var opened: Dictionary = events.trigger_pool(card.pool, ctx)
		_check("达到门槛造访 " + file, not opened.is_empty())
		var scrap: int = econ.get_scrap()
		_check("暂缓无收益且冷却 " + file, events.resolve_option(StringName(card.options[1].id), ctx)
			and econ.get_scrap() == scrap and econ.get_spirit_jade() == 2 and events.trigger_pool(card.pool, ctx).is_empty())
		ctx.day += int(card.cooldown_days)
		_check("婉拒不送玉且设置永久旗标 " + file, not events.trigger_pool(card.pool, ctx).is_empty()
			and events.resolve_option(StringName(card.options[2].id), ctx) and econ.get_spirit_jade() == 2
			and events.has_flag("declined_" + String(member)))
		ctx.day += int(card.cooldown_days)
		_check("婉拒后不再出现 " + file, events.trigger_pool(card.pool, ctx).is_empty())
		events.import_state(prior)
		opened = events.trigger_pool(card.pool, ctx)
		var price: int = -int(card.options[0].effects[0].params.amount)
		_check("正式卡结算 " + file, not opened.is_empty() and events.resolve_option(StringName(card.options[0].id), ctx)
			and crew.has_recruited(member) and econ.get_spirit_jade() == 2 - price)
		tested += 1
		events.dispose()
		crew.dispose()
		flood.dispose()
		hazards.free()
		econ.free()
	_check("三十五位访客逐卡实测", tested == Baseline.count("crews"))

	var sandbox: Node = _spawn_sandbox()
	var crew: CrewSystem = sandbox.get("_crew")
	var events: EventSystem = sandbox.get("_event_system")
	var grid: GridModel = sandbox.get("_grid")
	var econ: ScrapEconomy = sandbox.get("_economy")
	var ops: M2DeckOps = sandbox.get("_ops")
	# 第 16 棒：6 列开启首同伴槽，使 has_free_crew_slot 门控与缴玉登船可验证。
	ops.apply_expand_deck(0, 3)
	ops.apply_expand_deck(0, 8)
	var guest: String = "test_recruit_tengu"
	var block: String = "test_shrine_gate"
	crew.get_registry().register_card_override({"id": guest, "name": "测试天狗", "short_tag": "天", "role_tags": ["companion"]})
	var slot: Dictionary = {"type": "has_free_crew_slot", "params": {}}
	var built: Dictionary = {"type": "min_block_count", "params": {"block_id": block, "count": 1}}
	var paid: Dictionary = {"type": "min_spirit_jade", "params": {"amount": 2}}
	var fixture: Dictionary = {
		"id": "test_gate_guest", "title": "访客", "body": "测试", "pool": "salvage", "weight": 1,
		"conditions": [slot, built],
		"options": [{"id": "join", "label": "登船", "conditions": [slot, built, paid],
			"effects": [{"type": "add_spirit_jade", "params": {"amount": -2}}, {"type": "recruit_crew", "params": {"card_id": guest}}]}, {"id": "later", "label": "暂缓"}]
	}
	_check("虚构事件注册且缺家具时不触发", events.get_registry().load_from_array([fixture]) and events.trigger_pool("salvage").is_empty())
	grid.place_occupant(Vector2i(4, 8), Vector2i(2, 1), false, 1.0, StringName(block))
	_check("多格家具只计一次，余额不足锁定", crew.count_built_blocks(StringName(block)) == 1 and not events.trigger_pool("salvage").is_empty() and not events.resolve_option(&"join"))
	events.close_modal_without_option()
	econ.add_spirit_jade(2)
	_check("缴玉登船并刷新演员", not events.trigger_pool("salvage").is_empty() and events.resolve_option(&"join")
		and crew.has_recruited(StringName(guest)) and econ.get_spirit_jade() == 0 and sandbox.call("get_companion_actor", StringName(guest)) != null)
	_check("满槽拒绝新访客", events.trigger_pool("salvage").is_empty() and not crew.recruit_companion(crew.get_registry().get_recruitable_companion_cards()[0].id))
	sandbox.free()


static func _sorted_strings(arr: Array[String]) -> Array[String]:
	var out: Array[String] = arr.duplicate()
	out.sort()
	return out
