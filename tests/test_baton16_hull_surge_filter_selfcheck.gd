extends Node
## 第 16 棒无头自检：
## 1. 入夜强制清空建造选中态与供电范围预览；
## 2. 单层船雷暴 periodic_power_surge 命中底舱电源并跳闸；
## 3. 账本第 15 条速率单位一致（无倍率/秒数混写）；
## 4. 破洞生成瞬时涌水（受难度与容积稀释）、1 同伴压力与并发上限、6 列首槽；
## 5. 船体 3 刀（上限曲线 4..12、扩列不白回血、修船 8 废料、低血增漏、事件无 3~5 废料回血）；
## 6. 海水过滤器解耦与琪露诺/村纱招募链路可达；
## 7. 撞窗/破窗生成瞬间绝不误灌破洞 4% 拍浪涌水（genuine 守卫硬断言）。

const SANDBOX_SCENE := preload("res://scenes/m2_sandbox.tscn")

var _fails: Array[String] = []
var _checks: int = 0


func _ready() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails.append(msg)
		push_error("FAIL: " + msg)


func _run() -> void:
	_test_power_preview_clears_on_night()
	_test_single_deck_thunderstorm_surge()
	_test_ledger_row15_units()
	_test_leak_surge_companion_pressure_and_slots()
	_test_window_spawn_never_gets_leak_surge()
	_test_hull_rework_and_damage_thresholds()
	_test_event_no_cheap_heal()
	_test_seawater_filter_decouple_and_crew_events()

	print("BATON16_SELFCHECK: checks=%d fails=%d" % [_checks, _fails.size()])
	if _fails.is_empty():
		print("PASS: test_baton16_hull_surge_filter_selfcheck")
		get_tree().quit(0)
	else:
		for f: String in _fails:
			print("  - " + f)
		get_tree().quit(1)


func _test_power_preview_clears_on_night() -> void:
	var game := SANDBOX_SCENE.instantiate()
	add_child(game)
	var ctl: BuildController = game.get("_controller")
	var flood: FloodSystem = game.get("_flood")
	ctl.set_phase(GameCycle.Phase.DAY)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"pump_1x1")
	_check(ctl.get_mode() == BuildController.BuildMode.FURNITURE, "day selected pump sets FURNITURE mode")
	_check(ctl.preview_card() != null and ctl.preview_card().consumes_power, "day preview_card is power consumer")

	ctl.set_phase(GameCycle.Phase.NIGHT)
	flood.set_phase(GameCycle.Phase.NIGHT)
	_check(ctl.get_mode() == BuildController.BuildMode.NONE, "night resets build mode to NONE")
	_check(ctl.get_selected_id() == &"", "night clears selected block id")
	_check(ctl.preview_card() == null, "night clears preview_card so cyan range box vanishes")
	game.queue_free()


func _test_single_deck_thunderstorm_surge() -> void:
	var game := SANDBOX_SCENE.instantiate()
	add_child(game)
	var flood: FloodSystem = game.get("_flood")
	var weather: WeatherSystem = game.get("_weather")
	var ops: M2DeckOps = game.get("_ops")
	_check(ops.get_total_deck_columns() == 4, "baseline single deck ship has 4 columns")
	var candidates: Array[Vector2i] = flood.get_surge_candidates()
	_check(not candidates.is_empty(), "single deck ship has valid bottom-deck surge candidate")
	var hit: bool = weather.trigger_power_surge(1, "top_deck", 0.0)
	_check(hit, "top_deck surge falls back to single-deck bottom power source and trips it")
	_check(flood.is_power_tripped(), "single deck breaker is tripped after surge")
	game.queue_free()


func _test_ledger_row15_units() -> void:
	var game := SANDBOX_SCENE.instantiate()
	add_child(game)
	var hud: Node = game.get("_hud")
	var ledger: Control = hud.get_node_or_null("HudLedger") as Control
	var hazards: HazardManager = game.get("_hazards")
	hazards.set_stat_modifier(&"difficulty", &"spawn_rate_mult", ModifierStack.Op.MULT, 0.55)
	_check(ledger != null, "HudLedger node exists")
	if ledger != null:
		ledger.call("refresh_now")
		var rows: Array = ledger.call("get_cached_rows")
		var found: Dictionary = {}
		for r: Dictionary in rows:
			if int(r.get("index", 0)) == 15:
				found = r
				break
		_check(not found.is_empty(), "ledger row 15 exists")
		var detail: String = str(found.get("detail", ""))
		var value_txt: String = str(found.get("value", ""))
		_check(value_txt.contains("s / "), "ledger row 15 value shows seconds / cap")
		_check(detail.begins_with("速率 ") and not detail.contains("-> 3.87"), "ledger row 15 detail uses consistent rate multiplier unit: " + detail)
	game.queue_free()


func _test_leak_surge_companion_pressure_and_slots() -> void:
	var game := SANDBOX_SCENE.instantiate()
	add_child(game)
	var flood: FloodSystem = game.get("_flood")
	var hazards: HazardManager = game.get("_hazards")
	var ops: M2DeckOps = game.get("_ops")
	var crew: CrewSystem = game.get("_crew")

	# 破洞瞬时涌水（4 列单舱，常世 1.0x -> 4.0%）
	flood.drain_all()
	var leak_cell := Vector2i(5, 8)
	var before_lvl: float = flood.get_level_at(leak_cell)
	_check(flood.inject_leak_spawn_surge(leak_cell), "inject_leak_spawn_surge succeeds on valid floor cell")
	var after_lvl: float = flood.get_level_at(leak_cell)
	_check(is_equal_approx(after_lvl - before_lvl, 4.0), "normal 4-col leak surge injects ~4.0%% (got %.3f)" % (after_lvl - before_lvl))

	# 难度倍率（怒海 1.45x -> 5.8%）
	flood.drain_all()
	flood.set_stat_modifier(&"difficulty", &"leak_inflow_rate", ModifierStack.Op.MULT, 0.45)
	flood.inject_leak_spawn_surge(leak_cell)
	_check(is_equal_approx(flood.get_level_at(leak_cell), 5.8), "lunatic 4-col leak surge injects ~5.8%% (got %.3f)" % flood.get_level_at(leak_cell))
	flood.remove_stat_modifier(&"difficulty", &"leak_inflow_rate")

	# 0 同伴保持零变动；1 同伴 companion_bonus == 0.45 且并发上限 4 -> 5
	var p0: Dictionary = hazards.compute_night_pressure_profile(1, 8, 0)
	var p1: Dictionary = hazards.compute_night_pressure_profile(1, 8, 1)
	var p3: Dictionary = hazards.compute_night_pressure_profile(1, 8, 3)
	_check(is_equal_approx(float(p0["rate_multiplier"]), 1.0), "0 companion day 1 rate_multiplier stays 1.0")
	_check(int(p0["effective_max_concurrent"]) == 4, "0 companion day 1 max concurrent stays 4")
	_check(is_equal_approx(float(p1["rate_multiplier"]), 1.45), "1 companion rate_multiplier == 1.45 (bonus 0.45)")
	_check(int(p1["effective_max_concurrent"]) == 5, "1 companion max concurrent raised to 5")
	_check(int(p3["effective_max_concurrent"]) == 6, "3 companions max concurrent raised to 6")

	# 4 列船首槽未开、6 列解锁第 1 槽
	_check(crew.get_unlocked_crew_slots(4) == 0, "4-col ship has 0 crew slots")
	_check(crew.get_unlocked_crew_slots(5) == 0, "5-col ship has 0 crew slots")
	_check(crew.get_unlocked_crew_slots(6) == 1, "6-col ship unlocks 1st crew slot")

	# 扩列至 6 列后容积稀释（4.0 / 1.5 = 2.667%）
	_check(ops.apply_expand_deck(0, 3) and ops.apply_expand_deck(0, 8), "expand deck to 6 columns succeeds")
	_check(ops.get_total_deck_columns() == 6, "expanded deck has 6 columns (got %d)" % ops.get_total_deck_columns())
	flood.drain_all()
	flood.inject_leak_spawn_surge(leak_cell)
	_check(absf(flood.get_level_at(leak_cell) - (4.0 / 1.5)) < 0.05, "6-col diluted leak surge ~2.67%% (got %.3f)" % flood.get_level_at(leak_cell))
	game.queue_free()


func _test_window_spawn_never_gets_leak_surge() -> void:
	var game := SANDBOX_SCENE.instantiate()
	add_child(game)
	var flood: FloodSystem = game.get("_flood")
	var hazards: HazardManager = game.get("_hazards")
	var comp_cell := Vector2i(5, 8)
	flood.drain_all()

	# 守卫硬断言：破窗 kind 调用破洞涌水函数必须拒绝，分舱水位严格保持 0.0%。
	_check(not flood.inject_leak_spawn_surge(comp_cell, &"window_breach"), "inject_leak_spawn_surge rejects window_breach kind")
	_check(not flood.inject_leak_spawn_surge(comp_cell, &"window_threat"), "inject_leak_spawn_surge rejects window_threat kind")
	_check(is_zero_approx(flood.get_level_at(comp_cell)), "window_breach spawn instant compartment level is strictly 0.0%%")

	# 正向对照：普通破洞生成仍注入 4.0%（容量 1.0）。
	hazards.set_phase(GameCycle.Phase.NIGHT)
	flood.set_phase(GameCycle.Phase.NIGHT)
	_check(hazards.spawn_at(&"window_threat", Vector2i(3, 7)), "normal window threat spawns on outer window")
	_check(is_zero_approx(flood.get_level_at(comp_cell)), "window threat spawn instant adds 0 percent (got %.3f)" % flood.get_level_at(comp_cell))
	hazards.clear_all_hazards()
	flood.drain_all()
	_check(hazards.spawn_at(&"leak", comp_cell), "normal leak spawns")
	_check(is_equal_approx(flood.get_level_at(comp_cell), 4.0), "normal leak spawn still injects exactly 4.0 percent (got %.3f)" % flood.get_level_at(comp_cell))

	# 破窗决堤（超时）仍精准 +20%，且不叠加破洞 4% 瞬时涌水。
	hazards.clear_all_hazards()
	flood.drain_all()
	hazards._spawn_timer = 9999.0
	_check(hazards.spawn_at(&"window_threat", Vector2i(3, 7)), "window threat respawns for breach check")
	var steps: int = int(ceilf(hazards.get_breach_seconds())) + 2
	for _i: int in range(steps):
		if hazards.get_active_count() == 0:
			break
		hazards.advance(1.0)
	_check(is_equal_approx(flood.get_level_at(comp_cell), 20.0), "window breach resolution injects exactly +20.0 percent (got %.3f)" % flood.get_level_at(comp_cell))
	game.queue_free()


func _test_hull_rework_and_damage_thresholds() -> void:
	var game := SANDBOX_SCENE.instantiate()
	add_child(game)
	var ops: M2DeckOps = game.get("_ops")
	var hazards: HazardManager = game.get("_hazards")
	var flood: FloodSystem = game.get("_flood")

	_check(ops.get_hull_repair_cost() == 8, "dock hull repair cost is 8 scrap")
	_check(ops.compute_max_hull_hp() == 4, "4-col max hull is 4")

	# 残血扩列不白回血
	hazards.modify_hull(-2, &"generic")
	_check(hazards.get_hull() == 2 and hazards.get_hull_max() == 4, "hull dropped to 2/4")
	var hull_before_expand: int = hazards.get_hull()
	for col: int in [3, 8, 2, 1]:
		ops.apply_expand_deck(0, col)
	_check(ops.get_total_deck_columns() >= 8, "expanded to >= 8 cols (got %d)" % ops.get_total_deck_columns())
	_check(ops.compute_max_hull_hp() == 5, "8-col max hull is 5")
	_check(hazards.get_hull() == hull_before_expand, "expanding deck does NOT heal current_hull")

	# 低船体增漏阈值：<=50% (+10%) / <=25% (+20%) / >50% (清除)
	var base_leak: float = flood.get_value("hole_leak_rate")
	flood.sync_hull_damage_inflow_penalty(4, 8)
	_check(is_equal_approx(flood.get_effective_leak_inflow_rate(), base_leak * 1.10), "50%% hull applies +10%% leak inflow")
	flood.sync_hull_damage_inflow_penalty(2, 8)
	_check(is_equal_approx(flood.get_effective_leak_inflow_rate(), base_leak * 1.20), "25%% hull applies +20%% leak inflow")
	flood.sync_hull_damage_inflow_penalty(5, 8)
	_check(is_equal_approx(flood.get_effective_leak_inflow_rate(), base_leak), ">50%% hull clears damage inflow penalty")

	# 老存档高于新上限钳制
	var snap: Dictionary = hazards.export_state()
	snap["hull"] = 12
	hazards.import_state(snap)
	_check(hazards.get_hull() <= hazards.get_hull_max(), "old save hull > max is safely clamped")
	game.queue_free()


func _test_event_no_cheap_heal() -> void:
	var reg := EventCardRegistry.new()
	reg.load_from_file()
	var cheap_count: int = 0
	for card: Dictionary in reg.get_all_cards():
		var cid: String = str(card.get("id", ""))
		for o_var: Variant in card.get("options", []):
			var o: Dictionary = o_var as Dictionary
			var effs: Array = o.get("effects", [])
			var pos_hull: bool = false
			var cheap_scrap: bool = false
			for e_var: Variant in effs:
				var e: Dictionary = e_var as Dictionary
				var t: String = str(e.get("type", ""))
				var p: Dictionary = e.get("params", {})
				if t == "modify_hull" and int(p.get("delta", 0)) > 0:
					pos_hull = true
				if t == "add_scrap" and int(p.get("amount", 0)) in [-3, -4, -5]:
					cheap_scrap = true
			if pos_hull and cheap_scrap:
				cheap_count += 1
				push_error("CHEAP HEAL REMAINS: %s.%s" % [cid, str(o.get("id", ""))])
	_check(cheap_count == 0, "no 3-5 scrap hull-heal options remain in event registry (found %d)" % cheap_count)


func _test_seawater_filter_decouple_and_crew_events() -> void:
	var reg := EventCardRegistry.new()
	reg.load_from_file()
	var sf: Dictionary = reg.get_card(&"salvage_seawater_filter")
	_check(not sf.is_empty(), "salvage_seawater_filter exists")
	_check(int(sf.get("priority", -1)) == 0, "salvage_seawater_filter priority lowered to 0")

	var blocks := ConfigLoader.load_dict("res://data/blocks_data.json")
	var sf_block: Dictionary = {}
	for list_key: String in ["blocks", "milestone_blocks"]:
		for b_var: Variant in blocks.get(list_key, []):
			if str((b_var as Dictionary).get("id", "")) == "seawater_filter_1x1":
				sf_block = b_var as Dictionary
				break
		if not sf_block.is_empty():
			break
	_check(not sf_block.is_empty(), "seawater_filter_1x1 exists in blocks_data.json milestone_blocks")
	_check(str(sf_block.get("required_flag", "")) == "", "seawater_filter_1x1 has no required_flag hard lock")
	_check(str(sf_block.get("required_crew_onboard", "")) == "nitori", "seawater_filter_1x1 keeps required_crew_onboard=nitori")

	# 琪露诺与村纱招募事件不依赖隐藏旧家具 frost_freezer_1x1
	var cirno_evt: Dictionary = reg.get_card(&"milestone_recruit_cirno")
	var murasa_evt: Dictionary = reg.get_card(&"milestone_recruit_murasa")
	_check(not cirno_evt.is_empty() and not murasa_evt.is_empty(), "cirno and murasa unlock events exist")
	for evt: Dictionary in [cirno_evt, murasa_evt]:
		var raw: String = JSON.stringify(evt)
		_check(not raw.contains("frost_freezer_1x1"), "recruit event does not reference hidden frost_freezer_1x1")
