extends Node
## 第 24a 棒专项：白昼航线抉择 × 浓雾迷航/涡流齐袭 × 移速/修速封顶护栏 × 字库与冻结红线。

const SANDBOX: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const HULL_REACH = preload("res://core/hull_reachability.gd")
const SEA_ECOLOGY = preload("res://scenes/sea_ecology.gd")
const RouteSystemScript = preload("res://core/route_system.gd")
const WEATHER_IDS: Array[String] = ["calm_swell", "rogue_wave", "thunderstorm", "reef_scrape", "dense_fog", "vortex_surge", "cold_snap", "driftwood_algae", "ghost_tide"]
const ROUTE_IDS: Array[String] = ["route_salvage_current", "route_mist_gallery", "route_hull_tailwind", "route_double_tide"]
const FONT_NAMES: Array[String] = ["touhouark_kai_medium.ttf", "touhouark_serif_regular.otf", "touhouark_serif_semibold.otf", "touhouark_serif_bold.otf"]

var _passed: int = 0
var _failed: int = 0
var _galleries: Array[String] = []
var _tmp_files: Array[String] = []
var _warn_texts: Array[String] = []


func _ready() -> void:
	get_tree().create_timer(300.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton24a timeout")
		get_tree().quit(2))
	EventBus.weather_warning.connect(_on_weather_warning)
	_run.call_deferred()


func _exit_tree() -> void:
	if EventBus.weather_warning.is_connected(_on_weather_warning):
		EventBus.weather_warning.disconnect(_on_weather_warning)


func _on_weather_warning(text: String, _cid: StringName, _dur: float) -> void:
	_warn_texts.append(text)


func check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _tmp_path(tag: String) -> String:
	var p := OS.get_temp_dir().path_join("b24a_%s_%d_%d.json" % [tag, OS.get_process_id(), _tmp_files.size()])
	_tmp_files.append(p)
	_tmp_files.append(p + ".bak")
	_tmp_files.append(p + ".tmp")
	return p


func _spawn(seed_value: int, diff: String = "normal") -> Node:
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value
	g.launch_difficulty_id = diff
	g.artwork_gallery_path = _tmp_path("gal")
	g.formal_save_path = _tmp_path("save")
	g.guest_chronicle_path = _tmp_path("gc")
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
	_test_w_weather()
	_test_f_fog_vision()
	await _test_r_routes()
	_test_s_cap_ledger()
	_test_a_assets()
	for p: String in _tmp_files:
		for suffix: String in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(p + suffix):
				DirAccess.remove_absolute(p + suffix)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# ———————————————————————— W 组：天气与齐袭 ————————————————————————

func _test_w_weather() -> void:
	print("[W 天气与齐袭]")
	var reg := _clean_registry()
	check("W1 正式天气卡加载 9 张", reg.get_card_count() == 9)
	var schema_ok := true
	for card: Dictionary in reg.get_all_cards():
		if str(card.get("id", "")) == "" or str(card.get("name", "")) == "" or int(card.get("min_day", 0)) < 1 or float(card.get("weight", 0.0)) <= 0.0:
			schema_ok = false
		for chip: Dictionary in card.get("chips", []):
			if not WeatherCardRegistry.is_allowed_chip_type(str(chip.get("type", ""))):
				schema_ok = false
	check("W2 9 张卡 Schema 与芯片白名单全部合法", schema_ok)
	var df: Dictionary = reg.get_card(&"dense_fog")
	var vs: Dictionary = reg.get_card(&"vortex_surge")
	var df_chip: Dictionary = (df.get("chips", []) as Array)[0] if (df.get("chips", []) as Array).size() > 0 else {}
	var df_params: Dictionary = df_chip.get("params", {}) as Dictionary
	var df_over: Dictionary = ((df.get("compound", {}).get("chip_param_overrides", {}) as Dictionary).get("crew_vision_limit", {}) as Dictionary)
	check("W3 浓雾迷航数据卡字段与视野芯片参数精确", str(df.get("name", "")) == "浓雾迷航" and str(df.get("short_tag", "")) == "视野受限" and int(df.get("min_day", 0)) == 3 and is_equal_approx(float(df.get("weight", 0.0)), 25.0) and str(df.get("ui_color", "")) == "#7E9AA8" and str(df_chip.get("type", "")) == "crew_vision_limit" and int(df_params.get("vision_radius_cells", 0)) == 2 and not bool(df_params.get("same_compartment_always_visible", true)) and is_equal_approx(float(df_params.get("fog_visual_intensity", 0.0)), 0.85))
	check("W4 浓雾复合夜视野放宽与雾效覆写", bool(df.get("compound", {}).get("enabled", false)) and int(df_over.get("vision_radius_cells", 0)) == 3 and not bool(df_over.get("same_compartment_always_visible", true)) and is_equal_approx(float(df_over.get("fog_visual_intensity", 0.0)), 0.78))
	var vs_chip: Dictionary = (vs.get("chips", []) as Array)[0] if (vs.get("chips", []) as Array).size() > 0 else {}
	var vs_params: Dictionary = vs_chip.get("params", {}) as Dictionary
	var vs_over: Dictionary = ((vs.get("compound", {}).get("chip_param_overrides", {}) as Dictionary).get("periodic_hazard_burst", {}) as Dictionary)
	check("W5 涡流齐袭数据卡与周期齐袭芯片参数精确", str(vs.get("name", "")) == "涡流齐袭" and str(vs.get("short_tag", "")) == "多点并发" and int(vs.get("min_day", 0)) == 5 and is_equal_approx(float(vs.get("weight", 0.0)), 25.0) and str(vs.get("ui_color", "")) == "#2D9C9C" and str(vs_chip.get("type", "")) == "periodic_hazard_burst" and is_equal_approx(float(vs_params.get("first_delay_sec", 0.0)), 9.0) and is_equal_approx(float(vs_params.get("interval_sec", 0.0)), 15.0) and int(vs_params.get("burst_count", 0)) == 3 and str(vs_params.get("prefer_kind", "")) == "any" and not bool(vs_params.get("strict_prefer_kind", true)) and bool(vs_params.get("spread_targets", false)) and is_equal_approx(float(vs_params.get("warning_lead_sec", 0.0)), 5.0) and str(vs_params.get("warning_text", "")) == "暗流旋涡蓄力！即将多点齐袭")
	check("W6 涡流复合夜并发与间隔覆写", bool(vs.get("compound", {}).get("enabled", false)) and int(vs_over.get("burst_count", 0)) == 3 and is_equal_approx(float(vs_over.get("interval_sec", 0.0)), 17.0) and bool(vs_over.get("spread_targets", false)))
	var bad1 := WeatherCardRegistry.validate_and_normalize_card({"id": "bad_fog_a", "name": "坏雾甲", "weight": 10, "chips": [{"type": "crew_vision_limit", "params": {"vision_radius_cells": 0, "fog_visual_intensity": 0.5}}]})
	var bad2 := WeatherCardRegistry.validate_and_normalize_card({"id": "bad_fog_b", "name": "坏雾乙", "weight": 10, "chips": [{"type": "crew_vision_limit", "params": {"vision_radius_cells": 3, "fog_visual_intensity": 1.2}}]})
	var bad3 := WeatherCardRegistry.validate_and_normalize_card({"id": "bad_fog_c", "name": "坏雾丙", "weight": 10, "chips": [{"type": "crew_vision_limit", "params": {"vision_radius_cells": 2, "fog_visual_intensity": 0.4, "same_compartment_always_visible": "yes"}}]})
	var good := WeatherCardRegistry.validate_and_normalize_card({"id": "good_fog", "name": "好雾", "weight": 10, "chips": [{"type": "crew_vision_limit", "params": {"vision_radius_cells": 3, "fog_visual_intensity": 0.4}}]})
	check("W7 注册器强校验 reject 非法视野参数并默认同舱可见", (bad1.get("chips", []) as Array).is_empty() and (bad2.get("chips", []) as Array).is_empty() and (bad3.get("chips", []) as Array).is_empty() and (good.get("chips", []) as Array).size() == 1 and bool(good.chips[0].params.same_compartment_always_visible))

	var ws := WeatherSystem.new()
	ws.setup(null, null, reg, 1)
	ws.set_voyage_context("standard", 9, 3)
	var gate_bad := false
	var dense_d3 := false
	var dense_d2 := false
	var vortex_d5 := false
	var vortex_d4 := false
	for s: int in range(140):
		ws.set_run_seed(20000 + s)
		ws.draw_forecast(1)
		if ws.get_forecast_card_id() in [&"dense_fog", &"vortex_surge"]:
			gate_bad = true
		ws.draw_forecast(2)
		var c2: StringName = ws.get_forecast_card_id()
		if c2 == &"dense_fog":
			dense_d2 = true
		if c2 == &"vortex_surge":
			gate_bad = true
		ws.draw_forecast(3)
		if ws.get_forecast_card_id() == &"dense_fog":
			dense_d3 = true
		if ws.get_forecast_card_id() == &"vortex_surge":
			gate_bad = true
		ws.draw_forecast(4)
		if ws.get_forecast_card_id() == &"vortex_surge":
			vortex_d4 = true
		ws.draw_forecast(5)
		if ws.get_forecast_card_id() == &"vortex_surge":
			vortex_d5 = true
	check("W8 自然预报池 min_day 门控：浓雾 D3+、涡流 D5+、D1-D2 不提前进入", not gate_bad and not dense_d2 and dense_d3 and not vortex_d4 and vortex_d5)
	ws.dispose()

	# 涡流齐袭：单夜 3 点并发 + 5 秒只读空间预警
	var g := _spawn(24001)
	var w: WeatherSystem = g._weather
	var hz: HazardManager = g._hazards
	hz.clear_all_hazards()
	_warn_texts.clear()
	w.override_forecast(&"vortex_surge")
	w.activate_night(1)
	for _i: int in range(39):
		w.tick(0.1)
	var early_wave := 0
	for sw0: Dictionary in w.get_structured_warnings():
		if str(sw0.get("visual", "")) == "wave":
			early_wave += 1
	check("W9 涡流齐袭 5 秒前不提前给出结构化预警", early_wave == 0)
	for _i2: int in range(2):
		w.tick(0.1)
	var wave_warns: Array[Dictionary] = []
	for sw: Dictionary in w.get_structured_warnings():
		if str(sw.get("visual", "")) == "wave":
			wave_warns.append(sw)
	var warn_5s_ok := not wave_warns.is_empty() and float(wave_warns[0].get("remaining_sec", 0.0)) > 4.0 and float(wave_warns[0].get("remaining_sec", 0.0)) <= 5.01
	check("W10 涡流齐袭触发 5 秒空间预警与预警横幅文本", warn_5s_ok and _warn_texts.has("暗流旋涡蓄力！即将多点齐袭"))
	var wr0: int = w.get_weather_rng().state
	var hr0: int = hz.get("_rng").state
	var active0: int = hz.get_active_count()
	for _p: int in range(4):
		w.get_structured_warnings()
	check("W11 结构化预警查询只读不消耗主随机流/危机并发", w.get_weather_rng().state == wr0 and hz.get("_rng").state == hr0 and hz.get_active_count() == active0)
	for _i3: int in range(50):
		w.tick(0.1)
	var single_triggers := 0
	for rt_w: Dictionary in w.get_chip_runtimes():
		if str(rt_w.get("type", "")) == "periodic_hazard_burst" and str(rt_w.get("card_id", "")) == "vortex_surge":
			single_triggers = int(rt_w.get("trigger_count", 0))
	var kind_ok := true
	for hv0: Variant in hz.get_active_hazards():
		var hz0: Interactable = hv0 as Interactable
		if hz0.get_kind() not in [&"leak", &"window_threat"]:
			kind_ok = false
	print("B24A_W12 active=%d max=%d triggers=%d" % [hz.get_active_count(), hz.get_max_active(), single_triggers])
	check("W12 涡流齐袭单夜一次爆发 3 点并发", hz.get_active_count() == 3 and single_triggers == 1 and kind_ok)
	w.deactivate_night()
	hz.clear_all_hazards()
	# 复合夜 2 点并发
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._cycle.day_index = 12
	g._sync_voyage()
	w.set_voyage_context("endless", 9, 3)
	var pair_ok: bool = w.override_forecast_pair(&"vortex_surge", &"thunderstorm")
	w.activate_night(12)
	var eff_burst := -1
	var eff_interval := -1.0
	for card: Dictionary in w.get_active_effective_cards():
		if str(card.get("id", "")) == "vortex_surge":
			var ch: Dictionary = (card.get("chips", []) as Array)[0] as Dictionary
			eff_burst = int(ch.params.burst_count)
			eff_interval = float(ch.params.interval_sec)
	check("W13 复合夜涡流生效参数覆写为 3 点并发/17 秒", pair_ok and w.is_compound_active() and eff_burst == 3 and is_equal_approx(eff_interval, 17.0))
	for _i4: int in range(122):
		w.tick(0.1)
	var comp_exec := -1
	for imp2: Dictionary in w.get_compound_impact_log():
		if str(imp2.get("chip_type", "")) == "periodic_hazard_burst" and str(imp2.get("card_id", "")) == "vortex_surge":
			comp_exec = int(imp2.get("executed", 0))
	check("W14 涡流齐袭复合夜单次爆发 3 点并发", comp_exec == 3)
	w.deactivate_night()
	g.free()

	var clean_src := true
	for path: String in ["res://core/weather_system.gd", "res://core/weather_card_registry.gd", "res://core/route_system.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		for tok: String in WEATHER_IDS + ROUTE_IDS + ["randf(", "randi("]:
			if text.contains(tok):
				clean_src = false
	check("W15 天气主板/注册器/航线核心零具体天气与航线 ID 硬编码、零裸随机", clean_src)


# ———————————————————————— F 组：浓雾与应急穿透 ————————————————————————

func _same_comp_far_pair(fl: FloodSystem) -> Dictionary:
	var best := {"a": Vector2i(-1, -1), "b": Vector2i(-1, -1), "dist": -1}
	for comp: FloodSystem.Compartment in fl.get_compartments():
		for ca: Vector2i in comp.cells:
			for cb: Vector2i in comp.cells:
				var d: int = absi(ca.x - cb.x) + absi(ca.y - cb.y)
				if d > int(best["dist"]):
					best = {"a": ca, "b": cb, "dist": d, "comp": comp.id}
	return best


func _cross_comp_pairs(fl: FloodSystem) -> Dictionary:
	var min_d := 999999
	var max_d := -1
	var min_pair := {}
	var max_pair := {}
	var exact4 := {}
	var exact5 := {}
	var exact6 := {}
	var comps: Array = fl.get_compartments()
	for i: int in range(comps.size()):
		for j: int in range(i + 1, comps.size()):
			var ci: FloodSystem.Compartment = comps[i]
			var cj: FloodSystem.Compartment = comps[j]
			for ca: Vector2i in ci.cells:
				for cb: Vector2i in cj.cells:
					var d: int = absi(ca.x - cb.x) + absi(ca.y - cb.y)
					if d < min_d:
						min_d = d
						min_pair = {"a": ca, "b": cb, "dist": d, "comp_a": ci.id, "comp_b": cj.id}
					if d > max_d:
						max_d = d
						max_pair = {"a": ca, "b": cb, "dist": d, "comp_a": ci.id, "comp_b": cj.id}
					if d == 4 and exact4.is_empty():
						exact4 = {"a": ca, "b": cb, "dist": d, "comp_a": ci.id, "comp_b": cj.id}
					if d == 5 and exact5.is_empty():
						exact5 = {"a": ca, "b": cb, "dist": d, "comp_a": ci.id, "comp_b": cj.id}
					if d == 6 and exact6.is_empty():
						exact6 = {"a": ca, "b": cb, "dist": d, "comp_a": ci.id, "comp_b": cj.id}
	return {"min": min_pair, "max": max_pair, "exact4": exact4, "exact5": exact5, "exact6": exact6}


func _test_f_fog_vision() -> void:
	print("[F 浓雾与应急穿透]")
	var g := _spawn(24002)
	var made_two: bool = _ensure_two_compartments(g)
	var w: WeatherSystem = g._weather
	var crew: CrewSystem = g._crew
	var fl: FloodSystem = g._flood
	print("B24A_SPLIT made=%s comps=%d" % [str(made_two), fl.get_compartments().size()])
	var inactive_seen: Dictionary = w.get_crew_vision_limit()
	check("F1 未激活时视野查询返回约定缺省且雾效为 0", inactive_seen == {"active": false, "radius_cells": 0, "same_compartment_always_visible": true, "hide_distant_indicators": false} and is_zero_approx(w.get_fog_visual_intensity()))
	w.override_forecast(&"dense_fog")
	w.activate_night(1)
	var lim: Dictionary = w.get_crew_vision_limit()
	check("F2 浓雾夜视野限制激活：2 格、关闭同舱常显、雾效 0.85", bool(lim.get("active", false)) and int(lim.get("radius_cells", 0)) == 2 and not bool(lim.get("same_compartment_always_visible", true)) and is_equal_approx(w.get_fog_visual_intensity(), 0.85))
	var comp := CrewSystem.CompanionState.new()
	var same_pair: Dictionary = _same_comp_far_pair(fl)
	comp.cell = same_pair["a"] as Vector2i
	check("F3 浓雾下同舱超视野目标不可见、自身格可见", not crew._is_cell_visible_to(comp, same_pair["b"] as Vector2i, lim) and crew._is_cell_visible_to(comp, same_pair["a"] as Vector2i, lim))
	var pairs: Dictionary = _cross_comp_pairs(fl)
	var min_pair: Dictionary = pairs["min"]
	var max_pair: Dictionary = pairs["max"]
	print("B24A_GEOM same_far=%s min_cross=%s max_cross=%s exact4=%s exact5=%s exact6=%s" % [str(same_pair.get("dist", -1)), str(min_pair.get("dist", -1)), str(max_pair.get("dist", -1)), str(not (pairs["exact4"] as Dictionary).is_empty()), str(not (pairs["exact5"] as Dictionary).is_empty()), str(not (pairs["exact6"] as Dictionary).is_empty())])
	var cross_le2_ok := true
	var cross_ge3_ok := true
	if not (pairs["exact4"] as Dictionary).is_empty():
		var p4: Dictionary = pairs["exact4"]
		comp.cell = p4["a"] as Vector2i
		cross_ge3_ok = not crew._is_cell_visible_to(comp, p4["b"] as Vector2i, lim)
	if int(min_pair.get("dist", 999)) <= 2:
		comp.cell = min_pair["a"] as Vector2i
		cross_le2_ok = cross_le2_ok and crew._is_cell_visible_to(comp, min_pair["b"] as Vector2i, lim)
	if int(max_pair.get("dist", 0)) >= 3:
		comp.cell = max_pair["a"] as Vector2i
		cross_ge3_ok = cross_ge3_ok and not crew._is_cell_visible_to(comp, max_pair["b"] as Vector2i, lim)
	print("B24A_F4 le2=%s ge3=%s mind=%d maxd=%d" % [str(cross_le2_ok), str(cross_ge3_ok), int(min_pair.get("dist", 999)), int(max_pair.get("dist", 0))])
	check("F4 跨舱曼哈顿距离 <=2 可见、>=3 自主 AI 忽略", cross_le2_ok and cross_ge3_ok and int(min_pair.get("dist", 999)) <= 2 and int(max_pair.get("dist", 0)) >= 3)

	# 自主 AI 实际过滤：跨舱远目标不可见
	var comps: Array = fl.get_compartments()
	var assign_ok := _verify_autonomous_filtering(g, crew, fl, comps)
	check("F5 浓雾下 _try_assign_* 跨舱远距目标被自主 AI 忽略，同舱/近距仍分配", assign_ok)

	# 复合夜放宽到 5 格
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._cycle.day_index = 12
	g._sync_voyage()
	w.set_voyage_context("endless", 9, 3)
	w.deactivate_night()
	w.override_forecast_pair(&"dense_fog", &"thunderstorm")
	w.activate_night(12)
	var lim_c: Dictionary = w.get_crew_vision_limit()
	var comp_fog3_ok := bool(lim_c.get("active", false)) and int(lim_c.get("radius_cells", 0)) == 3 and not bool(lim_c.get("same_compartment_always_visible", true)) and is_equal_approx(w.get_fog_visual_intensity(), 0.78)
	if int(min_pair.get("dist", 999)) <= 3:
		comp.cell = min_pair["a"] as Vector2i
		comp_fog3_ok = comp_fog3_ok and crew._is_cell_visible_to(comp, min_pair["b"] as Vector2i, lim_c)
	if not (pairs["exact4"] as Dictionary).is_empty():
		var p4c: Dictionary = pairs["exact4"]
		comp.cell = p4c["a"] as Vector2i
		comp_fog3_ok = comp_fog3_ok and not crew._is_cell_visible_to(comp, p4c["b"] as Vector2i, lim_c)
	check("F6 复合夜浓雾视野为 3 格、关闭同舱常显、雾效 0.78", comp_fog3_ok and int(max_pair.get("dist", 0)) >= 4)
	w.deactivate_night()

	# sea_ecology 雾效开关与旧 update_sea 兼容 + 沙盒联动
	var eco: Node2D = SEA_ECOLOGY.new()
	eco.call("update_sea", Rect2(0, 0, 640, 360), 200.0, 1.5, false, null)
	eco.call("set_fog_intensity", 0.65)
	var fog_mid: float = float(eco.call("get_fog_intensity"))
	eco.call("set_fog_intensity", 2.0)
	var fog_high: float = float(eco.call("get_fog_intensity"))
	eco.call("set_fog_intensity", -1.0)
	var fog_low: float = float(eco.call("get_fog_intensity"))
	check("F7 sea_ecology 雾效开关钳制与旧 update_sea 签名兼容", is_equal_approx(fog_mid, 0.65) and is_equal_approx(fog_high, 1.0) and is_zero_approx(fog_low))
	eco.free()
	g._cycle.day_index = 1
	g.voyage.voyage_mode = "standard"
	g._sync_voyage()
	w.override_forecast(&"dense_fog")
	g._cycle.force_next_phase()
	g._sync_sea_fog_visual()
	var scene_fog_on: float = float(g.sea.scenery.call("get_fog_intensity"))
	w.deactivate_night()
	g._sync_sea_fog_visual()
	var scene_fog_off: float = float(g.sea.scenery.call("get_fog_intensity"))
	check("F8 沙盒浓雾夜海面雾效接入并在停用/非夜归零", is_equal_approx(scene_fog_on, 0.85) and is_zero_approx(scene_fog_off))
	g.free()

	# 21b 应急指挥完全穿透浓雾定向调度
	var g2 := _spawn(24003)
	var made_two2: bool = _ensure_two_compartments(g2)
	var crew2: CrewSystem = g2._crew
	var fl2: FloodSystem = g2._flood
	print("B24A_SPLIT2 made=%s comps=%d" % [str(made_two2), fl2.get_compartments().size()])
	crew2.unlock_all_slots()
	crew2.recruit_companion(&"sakuya")
	var comps2: Array = fl2.get_compartments()
	var target_comp: FloodSystem.Compartment = null
	var target_cell := Vector2i(-1, -1)
	var far_cell := Vector2i(-1, -1)
	var far_dist := -1
	for tcand: FloodSystem.Compartment in comps2:
		var cell_l := _leak_cell_in(g2, tcand)
		if cell_l.x < 0:
			continue
		for cc2: FloodSystem.Compartment in comps2:
			if cc2.id == tcand.id:
				continue
			for c2: Vector2i in cc2.cells:
				var dd: int = 999999
				for tc: Vector2i in tcand.cells:
					dd = mini(dd, absi(c2.x - tc.x) + absi(c2.y - tc.y))
				if dd > far_dist:
					far_dist = dd
					far_cell = c2
					target_comp = tcand
					target_cell = cell_l
	print("B24A_EMERG target_comp=%d far_dist=%d" % [target_comp.id if target_comp != null else -1, far_dist])
	if target_comp != null and far_cell.x >= 0 and far_dist > 4:
		var cstate: CrewSystem.CompanionState = crew2.get_companions()[0]
		cstate.cell = far_cell
		cstate.path.clear()
		g2._weather.override_forecast(&"dense_fog")
		g2._cycle.force_next_phase()
		fl2.set_level_at(target_cell, 55.0)
		# 自主路径在浓雾下不跨舱远距抱团
		crew2._assign_tasks()
		var auto_ignored: bool = not (cstate.task_kind == CrewSystem.ACTION_BAIL and cstate.target_compartment_id == target_comp.id)
		print("B24A_F9 active=%s lim=%s comps=%d target_comp=%d far=%s far_comp=%d task=%s tgt_comp=%d dist=%d comp_level=%.1f" % [str(g2._weather.is_active()), str(g2._weather.get_crew_vision_limit()), fl2.get_compartments().size(), target_comp.id, str(far_cell), fl2.get_compartment_id_for_cell(far_cell), str(cstate.task_kind), cstate.target_compartment_id, far_dist, target_comp.level])
		check("F9 浓雾下未受指挥的自主同伴忽略远距跨舱目标", auto_ignored)
		var cmd_res: Dictionary = g2.request_emergency_command("focus", target_cell)
		crew2.advance(0.2)
		var member_ids: Array = g2.get_emergency_command_members()
		var commanded: bool = cstate.task_kind == CrewSystem.ACTION_BAIL and cstate.target_compartment_id == target_comp.id
		check("F10 21b 重点抢险完全穿透浓雾指派远距同伴", bool(cmd_res.get("ok", false)) and member_ids.has("sakuya") and commanded)
	else:
		check("F9 浓雾下未受指挥的自主同伴忽略远距跨舱目标", false)
		check("F10 21b 重点抢险完全穿透浓雾指派远距同伴", false)
	g2.free()


func _leak_cell_in(g: Node, comp: FloodSystem.Compartment) -> Vector2i:
	if comp == null:
		return Vector2i(-1, -1)
	for c: Vector2i in comp.cells:
		if g._grid.get_cell_type(c) == GridModel.CellType.FLOOR and not g._grid.is_occupied(c):
			var stands: Array[Vector2i] = HULL_REACH.get_repair_stand_cells(g._grid, g._ops, c, HazardManager.REACH_RADIUS)
			if not stands.is_empty():
				return c
	return Vector2i(-1, -1)


func _expand_bottom_for_fog(g: Node, target_cols: int) -> void:
	var guard := 0
	while g._ops.get_built_columns(0).size() < target_cols and guard < 40:
		guard += 1
		var cells: Array = g._ops.get_expandable_cells()
		if cells.is_empty():
			break
		var center := 0.0
		for x: int in g._ops.get_built_columns(0):
			center += float(x)
		center /= float(maxi(g._ops.get_built_columns(0).size(), 1))
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := absf(float(a.x) - center)
			var db := absf(float(b.x) - center)
			return da < db if da != db else a.x < b.x)
		if not g._controller._try_expand_deck(cells[0]):
			break
	g._flood.rebuild_topology()


func _ensure_two_compartments(g: Node) -> bool:
	_expand_bottom_for_fog(g, 14)
	if g._flood.get_compartments().size() >= 2:
		return true
	var edge_card: BlockDefinition = g._ops._edge_cards.get("vertical_bulkhead")
	if edge_card == null:
		return false
	g._grid.block_rules[edge_card.id] = edge_card
	var main: FloodSystem.Compartment = null
	for cc: FloodSystem.Compartment in g._flood.get_compartments():
		if main == null or cc.cells.size() > main.cells.size():
			main = cc
	if main == null:
		return false
	var by_x: Dictionary = {}
	for c: Vector2i in main.cells:
		var arr: Array = by_x.get(c.x, [])
		arr.append(c)
		by_x[c.x] = arr
	var xs: Array = by_x.keys()
	xs.sort()
	var mid: int = xs.size() / 2
	var order: Array = []
	for off: int in range(1, xs.size()):
		for sign_i: int in [1, -1]:
			var idx: int = mid + off * sign_i
			if idx >= 0 and idx < xs.size() and not order.has(xs[idx]):
				order.append(xs[idx])
	for xv: Variant in order:
		var col_cells: Array = by_x[xv]
		var ok_any := true
		for c2: Vector2i in col_cells:
			if g._grid.is_occupied(c2):
				ok_any = false
				break
		if not ok_any:
			continue
		for c3: Vector2i in col_cells:
			g._grid.place_occupant(c3, Vector2i.ONE, false, 1.0, edge_card.id, GridModel.SLOT_FLOOR_SOLID, edge_card.traits)
		g._flood.rebuild_topology()
		if g._flood.get_compartments().size() >= 2:
			for dbg_cc: FloodSystem.Compartment in g._flood.get_compartments():
				var minx := 999
				var maxx := -999
				for dc: Vector2i in dbg_cc.cells:
					minx = mini(minx, dc.x)
					maxx = maxi(maxx, dc.x)
				print("B24A_COMP id=%d cells=%d x=%d..%d wall_x=%s" % [dbg_cc.id, dbg_cc.cells.size(), minx, maxx, str(xv)])
			return true
	return false


func _fabric_comp(cell: Vector2i) -> CrewSystem.CompanionState:
	var c := CrewSystem.CompanionState.new()
	c.cell = cell
	return c


func _verify_autonomous_filtering(g: Node, crew: CrewSystem, fl: FloodSystem, comps: Array) -> bool:
	var w: WeatherSystem = g._weather
	# 1) 舀水：目标分舱积水，远距跨舱同伴在浓雾下忽略、晴夜可分配、叠舱内可见
	var bail_cross_ok := false
	var bail_same_ok := false
	var bail_fog_ignore := false
	for comp_b_var: Variant in comps:
		var comp_b: FloodSystem.Compartment = comp_b_var as FloodSystem.Compartment
		for water_cell: Vector2i in comp_b.cells:
			var clear_cell := Vector2i(-1, -1)
			var far_cell := Vector2i(-1, -1)
			var fog_ok := false
			for comp_a_var: Variant in comps:
				var comp_a: FloodSystem.Compartment = comp_a_var as FloodSystem.Compartment
				if comp_a.id == comp_b.id:
					continue
				for ca: Vector2i in comp_a.cells:
					var dist_try: int = absi(ca.x - water_cell.x) + absi(ca.y - water_cell.y)
					if dist_try < 5:
						continue
					fl.drain_all()
					w.deactivate_night()
					fl.set_level_at(water_cell, 55.0)
					if not crew._try_assign_bail(_fabric_comp(ca), 0.001, {}):
						continue
					clear_cell = ca
					if clear_cell.x >= 0:
						break
				if clear_cell.x >= 0:
					break
			if clear_cell.x < 0:
				continue
			bail_cross_ok = true
			far_cell = clear_cell
			fl.drain_all()
			fl.set_level_at(water_cell, 55.0)
			w.override_forecast(&"dense_fog")
			w.activate_night(1)
			fog_ok = crew._try_assign_bail(_fabric_comp(far_cell), 0.001, {})
			var cid_a: int = fl.get_compartment_id_for_cell(far_cell)
			var dist_a: int = absi(far_cell.x - water_cell.x) + absi(far_cell.y - water_cell.y)
			if cid_a != comp_b.id and dist_a >= 5 and not fog_ok:
				bail_fog_ignore = true
			# 同舱必可见
			fl.drain_all()
			fl.set_level_at(water_cell, 55.0)
			w.deactivate_night()
			w.override_forecast(&"dense_fog")
			w.activate_night(1)
			bail_same_ok = crew._try_assign_bail(_fabric_comp(water_cell), 0.001, {})
			break
		if bail_cross_ok and bail_same_ok and bail_fog_ignore:
			break
	# 2) 危机：远距跨舱破洞在浓雾下忽略，同舱可见
	var hazard_ok := false
	var hz: HazardManager = g._hazards
	for comp_b2_var: Variant in comps:
		var comp_b2: FloodSystem.Compartment = comp_b2_var as FloodSystem.Compartment
		var hcell: Vector2i = _leak_cell_in(g, comp_b2)
		if hcell.x < 0:
			continue
		for comp_a2_var: Variant in comps:
			var comp_a2: FloodSystem.Compartment = comp_a2_var as FloodSystem.Compartment
			if comp_a2.id == comp_b2.id:
				continue
			for ca2: Vector2i in comp_a2.cells:
				var dist2: int = absi(ca2.x - hcell.x) + absi(ca2.y - hcell.y)
				if dist2 < 5:
					continue
				hz.clear_all_hazards()
				w.deactivate_night()
				if not hz.spawn_at(&"leak", hcell):
					continue
				if not crew._try_assign_hazard(_fabric_comp(ca2), Vector2i(-1, -1), {}, true, true):
					continue
				hz.clear_all_hazards()
				if not hz.spawn_at(&"leak", hcell):
					continue
				w.override_forecast(&"dense_fog")
				w.activate_night(1)
				var fog_far_ignored: bool = not crew._try_assign_hazard(_fabric_comp(ca2), Vector2i(-1, -1), {}, true, true)
				hz.clear_all_hazards()
				if not hz.spawn_at(&"leak", hcell):
					continue
				var fog_same_visible: bool = crew._try_assign_hazard(_fabric_comp(hcell), Vector2i(-1, -1), {}, true, true)
				hazard_ok = fog_far_ignored and fog_same_visible
				if hazard_ok:
					break
			if hazard_ok:
				break
		if hazard_ok:
			break
	hz.clear_all_hazards()
	fl.drain_all()
	w.deactivate_night()
	print("B24A_FILTER bail_cross=%s bail_same=%s bail_ignore=%s hazard=%s" % [str(bail_cross_ok), str(bail_same_ok), str(bail_fog_ignore), str(hazard_ok)])
	return bail_cross_ok and bail_same_ok and bail_fog_ignore and hazard_ok


# ———————————————————————— R 组：航线抉择与存档 ————————————————————————

func _route_test_weather(seed_val: int, mode: String, day: int, diff: String = "normal") -> Dictionary:
	var reg := _clean_registry()
	var ws := WeatherSystem.new()
	ws.setup(null, null, reg, seed_val)
	ws.set_voyage_context(mode, 9, 3, diff)
	ws.draw_forecast(day)
	return {"ws": ws, "reg": reg}


func _gift_state(reward_type: String, amount: int, day: int = 2, target_weather: String = "thunderstorm") -> Dictionary:
	var route_id := "route_salvage_current"
	if reward_type == "artwork_pity_boost":
		route_id = "route_mist_gallery"
	elif reward_type == "repair_hull":
		route_id = "route_hull_tailwind"
	elif reward_type == "next_day_bonus_ap":
		route_id = "route_double_tide"
	return {
		"version": 1, "day": day,
		"offer": {"day": day, "route_card_id": route_id, "target_weather_id": target_weather, "reward": {"type": reward_type, "amount": amount}},
		"offer_open": true, "choice": "risky", "locked": true,
		"pending_dawn_reward": {"type": reward_type, "amount": amount},
		"pending_next_day_ap": 0, "reward_granted_day": -1,
	}


func _test_r_routes() -> void:
	print("[R 航线抉择与存档]")
	# 1) 数据卡加载
	var rs_load = RouteSystemScript.new()
	var loaded_raw: bool = rs_load.load_from_file()
	check("R1 4 张通用航线卡加载且含完整字段", loaded_raw and rs_load.get_card_count() == 4)
	var all_route_ok := true
	var seen_types: Dictionary = {}
	for card: Dictionary in rs_load.get_cards():
		var rw: Dictionary = card.get("reward", {}) as Dictionary
		seen_types[str(rw.get("type", ""))] = int(rw.get("amount", 0))
		if not ROUTE_IDS.has(str(card.get("id", ""))) or str(card.get("name", "")) == "" or str(card.get("subtitle", "")) == "" or str(card.get("reward_text", "")) == "" or float(card.get("weight", 0.0)) <= 0.0:
			all_route_ok = false
	var route_json_text: String = FileAccess.get_file_as_string("res://data/route_cards.json")
	check("R2 4 张航线卡字段完整、赏格类型/数值精确且零奉纳玉直发", all_route_ok and int(seen_types.get("add_scrap", -1)) == 8 and int(seen_types.get("artwork_pity_boost", -1)) == 2 and int(seen_types.get("repair_hull", -1)) == 1 and int(seen_types.get("next_day_bonus_ap", -1)) == 1 and seen_types.size() == 4 and not route_json_text.contains("spirit_jade") and not route_json_text.contains("jade"))

	# 2) 开放范围评估
	var rt_s1: Dictionary = _route_test_weather(8801, "standard", 1)
	var ws_s1: WeatherSystem = rt_s1["ws"]
	var rs = RouteSystemScript.new()
	rs.load_from_file()
	check("R3 标准 D1 不开放（留给新航指引）", not bool(rs.evaluate_open(1, ws_s1, "standard", 9).get("open", true)))
	ws_s1.draw_forecast(9)
	check("R4 标准终局夜 D9 不开放", not bool(rs.evaluate_open(9, ws_s1, "standard", 9).get("open", true)))
	var d_open_ok := true
	var determinism_ok := true
	var hazard_candidates_ok := true
	for day: int in range(2, 9):
		var rt: Dictionary = _route_test_weather(8801 + day, "standard", day)
		var ws_d: WeatherSystem = rt["ws"]
		var ev: Dictionary = rs.evaluate_open(day, ws_d, "standard", 9)
		if not bool(ev.get("open", false)):
			d_open_ok = false
		var cands: Array = ev.get("candidates", []) as Array
		if not (cands.has("dense_fog") and cands.has("vortex_surge")) and not (ws_d.get_forecast_card_id() in [&"dense_fog", &"vortex_surge"]):
			hazard_candidates_ok = false
		var ra = RouteSystemScript.new()
		ra.load_from_file()
		var off_a: Dictionary = ra.begin_day(8801 + day, day, ws_d, "standard", 9)
		var ws_d2: WeatherSystem = _route_test_weather(8801 + day, "standard", day)["ws"]
		var rb = RouteSystemScript.new()
		rb.load_from_file()
		var off_b: Dictionary = rb.begin_day(8801 + day, day, ws_d2, "standard", 9)
		if off_a.is_empty() or str(off_a.get("route_card_id", "")) == "" or str(off_a.get("target_weather_id", "")) != str(off_b.get("target_weather_id", "")) or str(off_a.get("route_card_id", "")) != str(off_b.get("route_card_id", "")) or str(off_a.get("target_weather_id", "")) == String(ws_d.get_forecast_card_id()):
			determinism_ok = false
		ra.begin_day(8801 + day, day, ws_d, "standard", 9)
		ra.reset_state()
		(rt["ws"] as WeatherSystem).dispose()
		ws_d2.dispose()
		ra = null
		rb = null
		ws_d = null
	check("R5 标准 D2-D8 开放且独立域 day_route_offer 确定性抽取、灾害候选含新灾害卡", d_open_ok and determinism_ok and hazard_candidates_ok)
	ws_s1.dispose()
	# 无尽复合夜不开放、非复合夜开放
	var reg_e := _clean_registry()
	var pol_e: Dictionary = reg_e.get_compound_policy()
	pol_e["probability_curve"] = {"12": 1.0, "15": 1.0, "18": 1.0}
	reg_e.set_compound_policy_for_test(pol_e)
	var ws_e := WeatherSystem.new()
	ws_e.setup(null, null, reg_e, 9901)
	ws_e.set_voyage_context("endless", 9, 3)
	ws_e.draw_forecast(12)
	var endless_comp_closed: bool = ws_e.get_forecast_secondary_id() != &"" and not bool(rs.evaluate_open(12, ws_e, "endless", 9).get("open", true))
	ws_e.draw_forecast(11)
	var endless_plain_open: bool = ws_e.get_forecast_secondary_id() == &"" and bool(rs.evaluate_open(11, ws_e, "endless", 9).get("open", false))
	check("R6 无尽复合夜不开放、非复合夜开放", endless_comp_closed and endless_plain_open)
	ws_e.dispose()

	# 3) 沙盒：默认零阻塞、选险道改预报并锁定、模态互斥、UI 双分辨率
	var g := _spawn(24010)
	var route_sys = g.get_route_system()
	var w: WeatherSystem = g._weather
	g._cycle.day_index = 2
	w.draw_forecast(2)
	route_sys.begin_day(g.run_seed, 2, w, g.voyage.voyage_mode, g.voyage.target())
	g._refresh_day_actions_ui()
	var da: HudDayActions = g._hud.get_day_actions()
	var route_btn: Button = da.get_route_button()
	check("R7 默认稳妥航道零阻塞：入日不自动弹窗、航线按钮可见可点", not g.is_event_modal_open() and route_btn != null and route_btn.visible and route_btn.text == "航线抉择" and route_btn.tooltip_text.contains("查看今日航线抉择"))
	var da_panel_ok := true
	for sz: Vector2i in [Vector2i(1280, 720), Vector2i(768, 640)]:
		get_window().size = sz
		await get_tree().process_frame
		await get_tree().process_frame
		g._refresh_day_actions_ui()
		da.set_visitor_reception_available(true)
		await get_tree().process_frame
		var recv_btn: Button = da.get_reception_button()
		var vp: Rect2 = route_btn.get_viewport().get_visible_rect()
		var r_route: Rect2 = route_btn.get_global_rect()
		var r_recv: Rect2 = recv_btn.get_global_rect()
		var r_panel: Rect2 = da.get_global_rect()
		var both_visible: bool = route_btn.visible and recv_btn.visible and da.is_panel_visible()
		var in_vp: bool = vp.encloses(r_route) and vp.encloses(r_recv) and vp.encloses(r_panel)
		var no_overlap: bool = not r_route.intersects(r_recv) and not r_route.intersects(da.get_salvage_button().get_global_rect()) and not r_route.intersects(da.get_prayer_button().get_global_rect()) and not r_recv.intersects(da.get_salvage_button().get_global_rect())
		if not (both_visible and in_vp and no_overlap):
			da_panel_ok = false
			print("B24A_UI_FAIL sz=%s both=%s in_vp=%s no_overlap=%s route=%s recv=%s panel=%s vp=%s" % [str(sz), str(both_visible), str(in_vp), str(no_overlap), str(r_route), str(r_recv), str(r_panel), str(vp)])
		# 模态打开时的布局与账本互斥
		da.set_visitor_reception_available(false)
		g._ledger.set_expanded(true)
		route_btn.pressed.emit()
		await get_tree().process_frame
		var modal = g.get_route_modal()
		var modal_open_ok: bool = g.is_route_choice_modal_open() and g.is_ledger_modal_blocked() and bool(g._ledger.is_host_suppressed())
		var safe_card: Control = modal.find_child("SafeRouteCard", true, false) as Control
		var risky_card: Control = modal.find_child("RiskyRouteCard", true, false) as Control
		var modal_layout_ok: bool = safe_card != null and risky_card != null and vp.encloses(safe_card.get_global_rect()) and vp.encloses(risky_card.get_global_rect()) and not safe_card.get_global_rect().intersects(risky_card.get_global_rect())
		if not (modal_open_ok and modal_layout_ok):
			da_panel_ok = false
			print("B24A_MODAL_FAIL sz=%s open=%s blocked=%s layout=%s safe=%s risky=%s vp=%s" % [str(sz), str(g.is_route_choice_modal_open()), str(g.is_ledger_modal_blocked()), str(modal_layout_ok), str(safe_card.get_global_rect() if safe_card != null else Rect2()), str(risky_card.get_global_rect() if risky_card != null else Rect2()), str(vp)])
		# 取消关闭不改海况
		var fc_before: StringName = w.get_forecast_card_id()
		modal.get_cancel_button().pressed.emit()
		await get_tree().process_frame
		if g.is_route_choice_modal_open() or g.is_ledger_modal_blocked() or w.get_forecast_card_id() != fc_before or route_sys.is_locked():
			da_panel_ok = false
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	g._refresh_day_actions_ui()
	check("R8 双分辨率下访客+航线双按钮 / 航线面板零重叠零越界，账本互斥与取消不改海况", da_panel_ok)
	check("R9 默认选择保持稳妥航道未改预报未锁定", not route_sys.is_locked() and route_sys.get_pending_dawn_reward().is_empty())
	# 确认险道
	var offer: Dictionary = route_sys.get_offer()
	var target_id: StringName = StringName(str(offer.get("target_weather_id", "")))
	var fc0: StringName = w.get_forecast_card_id()
	route_btn.pressed.emit()
	await get_tree().process_frame
	var modal2 = g.get_route_modal()
	modal2.get_risky_button().pressed.emit()
	await get_tree().process_frame
	var locked_ok: bool = route_sys.is_locked() and route_sys.is_risky_selected() and w.get_forecast_card_id() == target_id and target_id != fc0 and not route_sys.get_pending_dawn_reward().is_empty() and not modal2.is_open()
	var second_try: bool = g.confirm_route_risky()
	var after_second: bool = w.get_forecast_card_id() == target_id and route_sys.is_locked() and not second_try
	g._refresh_day_actions_ui()
	check("R10 选险道立刻改写今晚海况并锁定防重随/防反悔，按钮显示已选险道与锁定提示", locked_ok and after_second and route_btn.text == "已选险道" and route_btn.tooltip_text.contains("锁定航线"))

	# 5) 存读档往返与旧档兼容（在再生成沙盒前完成，避免全局 phase_changed 串扰）
	var snap: Dictionary = g.export_state()
	check("R16 正式存档导出含 route 字段且 SCHEMA_VERSION 保持 1", snap.has("route") and preload("res://core/save_manager.gd").SCHEMA_VERSION == 1)
	var expect_pending: Dictionary = route_sys.get_pending_dawn_reward()
	var g2 := _spawn(24012)
	var imp_ok: bool = g2.import_state(snap)
	var rs2 = g2.get_route_system()
	var route_same: bool = imp_ok and rs2.is_locked() and str(rs2.get_offer().get("route_card_id", "")) == str(offer.get("route_card_id", "")) and str(rs2.get_offer().get("target_weather_id", "")) == str(offer.get("target_weather_id", "")) and rs2.get_pending_dawn_reward() == expect_pending
	print("B24A_R17 imp=%s lock=%s route=%s/%s pend=%s" % [str(imp_ok), str(rs2.is_locked()), str(rs2.get_offer().get("route_card_id", "?")), str(rs2.get_offer().get("target_weather_id", "?")), str(rs2.get_pending_dawn_reward())])
	check("R17 险道锁定状态/报价/待兑现赏格随正式存档往返恢复", route_same)
	var old_snap: Dictionary = snap.duplicate(true)
	old_snap.erase("route")
	var imp_old: bool = g2.import_state(old_snap)
	check("R18 不含 route 的旧档静默兼容导入", imp_old and g2.get_route_system() != null)
	g2.free()
	route_sys = g.get_route_system()
	w = g._weather
	var offer_after: Dictionary = route_sys.get_offer()
	print("B24A_POST_SAVE lock=%s route=%s" % [str(route_sys.is_locked()), str(offer_after.get("route_card_id", "?"))])


	# 4) 四种赏格逐一验证
	# 4a +8 废料不受 1.5 倍产出放大
	var g_r := _spawn(24011)
	var ec: ScrapEconomy = g_r._economy
	g_r._flood.set_stat_modifier(&"probe_gain", &"scrap_gain_mult", ModifierStack.Op.MULT, 0.5, -1.0)
	g_r.get_route_system().import_state(_gift_state("add_scrap", 8), g_r.run_seed)
	var scrap_before: int = ec.get_scrap()
	g_r._apply_route_dawn_reward()
	var scrap_after: int = ec.get_scrap()
	g_r._apply_route_dawn_reward()
	check("R11 暗流打捞道黎明存活固定 +8 废料且不吃 scrap_gain_mult=1.5、不重复发奖", scrap_after - scrap_before == 8 and ec.get_scrap() == scrap_after)
	# 4b +2 名作保底并可随存档保存
	g_r.get_route_system().import_state(_gift_state("artwork_pity_boost", 2), g_r.run_seed)
	var pity_before: int = int(g_r._artworks.call("get_salvage_pity"))
	g_r._apply_route_dawn_reward()
	var pity_after: int = int(g_r._artworks.call("get_salvage_pity"))
	var art_saved: Dictionary = g_r._artworks.export_state()
	check("R12 雾海名作道黎明存活打捞保底进度 +2 且随名作存档导出", pity_after - pity_before == 2 and int(art_saved.get("miss_streak", -1)) == pity_after)
	# 4c +1 船体受上限钳制
	g_r.get_route_system().import_state(_gift_state("repair_hull", 1), g_r.run_seed)
	var hmax: int = g_r._hazards.get_hull_max()
	g_r._hazards._hull = maxi(hmax - 1, 1)
	g_r._apply_route_dawn_reward()
	var hull_after_heal: int = g_r._hazards.get_hull()
	g_r.get_route_system().import_state(_gift_state("repair_hull", 1), g_r.run_seed)
	g_r._hazards._hull = hmax
	g_r._apply_route_dawn_reward()
	check("R13 顺风抢修道黎明存活恢复 +1 船体并受当前上限钳制", hull_after_heal == mini(hmax, hmax) and g_r._hazards.get_hull() == hmax and hull_after_heal == hmax)
	# 4d 次日 AP +1 仅 1 日
	g_r.get_route_system().import_state(_gift_state("next_day_bonus_ap", 1), g_r.run_seed)
	var base_ap: int = int(g_r.call("_compute_day_ap_max"))
	g_r._apply_route_dawn_reward()
	var pending_ap: int = g_r.get_route_system().get_pending_next_day_ap()
	var ap_unchanged_today: bool = g_r.get_day_ap_max() == base_ap
	g_r._reset_day_actions_for_new_day()
	var ap_bonus_day: int = g_r.get_day_ap_max()
	var ap_bonus_rem: int = g_r.get_day_ap_remaining()
	g_r._reset_day_actions_for_new_day()
	var ap_back: int = g_r.get_day_ap_max()
	check("R14 风潮双工道黎明挂起次日 +1 AP，次日生效并跨日清零", pending_ap == 1 and ap_unchanged_today and ap_bonus_day == base_ap + 1 and ap_bonus_rem == ap_bonus_day and ap_back == base_ap and g_r.get_route_system().get_pending_next_day_ap() == 0)
	# 4e 沉船/跳夜不兑现
	g_r.get_route_system().import_state(_gift_state("add_scrap", 8), g_r.run_seed)
	var scrap_guard: int = ec.get_scrap()
	g_r._cycle.was_night_skipped = true
	g_r._apply_route_dawn_reward()
	var skipped_no_gain: bool = ec.get_scrap() == scrap_guard and not g_r.get_route_system().get_pending_dawn_reward().is_empty()
	g_r._cycle.was_night_skipped = false
	g_r.voyage.run_state = "game_over"
	g_r._apply_route_dawn_reward()
	var dead_no_gain: bool = ec.get_scrap() == scrap_guard and not g_r.get_route_system().get_pending_dawn_reward().is_empty()
	g_r.voyage.run_state = "running"
	g_r._apply_route_dawn_reward()
	check("R15 跳夜/沉船不兑现赏格，存活后仅兑现一次", skipped_no_gain and dead_no_gain and ec.get_scrap() == scrap_guard + 8 and g_r.get_route_system().get_pending_dawn_reward().is_empty())
	g_r.free()

	g.free()


# ———————————————————————— S 组：封顶与账本 ————————————————————————

func _test_s_cap_ledger() -> void:
	print("[S 封顶与账本]")
	check("S1 CrewTraits 封顶常量与纯辅助钳制", is_equal_approx(CrewTraits.WORK_RATE_MIN, 0.25) and is_equal_approx(CrewTraits.WORK_RATE_MAX, 1.85) and is_equal_approx(CrewTraits.MOVE_SPEED_MIN, 0.25) and is_equal_approx(CrewTraits.MOVE_SPEED_MAX, 1.85) and is_equal_approx(CrewTraits.clamp_work_rate(3.0), 1.85) and is_equal_approx(CrewTraits.clamp_work_rate(0.1), 0.25) and is_equal_approx(CrewTraits.clamp_move_speed_mult(2.4), 1.85) and is_equal_approx(CrewTraits.clamp_move_speed_mult(0.05), 0.25))
	var g := _spawn(24020)
	var fl: FloodSystem = g._flood
	var cell: Vector2i = fl.get_power_source_cells()[0] if not fl.get_power_source_cells().is_empty() else Vector2i.ZERO
	fl.set_stat_modifier(&"probe_cap_rep", &"crew.repair_speed", ModifierStack.Op.MULT, 1.5, -1.0)
	fl.set_stat_modifier(&"probe_cap_bail", &"crew.bail_speed", ModifierStack.Op.MULT, 1.5, -1.0)
	fl.set_stat_modifier(&"probe_cap_move", &"crew.move_speed", ModifierStack.Op.MULT, 1.5, -1.0)
	var rt := CrewTraits.RuntimeState.new()
	var wr: float = CrewTraits.work_rate(rt, cell, fl, &"repair", 1.0)
	var wb: float = CrewTraits.work_rate(rt, cell, fl, &"bail", 1.0)
	var mv: float = CrewTraits.move_speed(cell, fl, 220.0, 220.0)
	var mv_mult: float = mv / 220.0
	check("S2 修速/舀速/移速原始叠加 2.5 倍时严格钳制在 1.85", is_equal_approx(wr, 1.85) and is_equal_approx(wb, 1.85) and is_equal_approx(mv_mult, 1.85))
	g._ledger.call("refresh_now")
	var rows: Array = g._ledger.call("get_cached_rows")
	var row23: Dictionary = {}
	var groups: Dictionary = {}
	for row: Dictionary in rows:
		groups[str(row.get("group", ""))] = true
		if int(row.get("index", -1)) == 23:
			row23 = row
	check("S3 账本保持 7 组 28 行且第 23 行显示封顶倍率与上限提示", rows.size() == 28 and groups.size() == 7 and str(row23.get("value", "")).contains("×1.85") and str(row23.get("detail", "")).contains("上限 ×1.85") and str(row23.get("detail", "")).contains("（已封顶）"))
	fl.remove_stat_modifiers_by_source(&"probe_cap_rep")
	fl.remove_stat_modifiers_by_source(&"probe_cap_bail")
	fl.remove_stat_modifiers_by_source(&"probe_cap_move")
	g._ledger.call("refresh_now")
	var rows2: Array = g._ledger.call("get_cached_rows")
	var row23b: Dictionary = {}
	for row2: Dictionary in rows2:
		if int(row2.get("index", -1)) == 23:
			row23b = row2
	check("S4 未超限时第 23 行显示真实倍率且不附封顶提示", str(row23b.get("value", "")).contains("×1.00") and not str(row23b.get("detail", "")).contains("（已封顶）"))
	g.free()


# ———————————————————————— A 组：资产与字库 ————————————————————————

func _collect_files(dir_path: String, suffix: String, out: Array[String]) -> void:
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var entry: String = d.get_next()
	while entry != "":
		if entry != "." and entry != ".." and not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if d.current_is_dir():
				_collect_files(full, suffix, out)
			elif entry.ends_with(suffix):
				out.append(full)
		entry = d.get_next()
	d.list_dir_end()


func _extract_gd_literals(text: String) -> Array[String]:
	var out: Array[String] = []
	var i: int = 0
	var n: int = text.length()
	while i < n:
		var ch: String = text[i]
		if ch == "#":
			while i < n and text[i] != "\n":
				i += 1
		elif text.substr(i, 3) == "\"\"\"" or text.substr(i, 3) == "'''":
			var q3: String = text.substr(i, 3)
			var j3: int = text.find(q3, i + 3)
			if j3 < 0:
				break
			out.append(text.substr(i + 3, j3 - i - 3))
			i = j3 + 3
		elif ch == "\"" or ch == "'":
			var q1: String = ch
			i += 1
			var buf: String = ""
			while i < n and text[i] != q1:
				if text[i] == "\\" and i + 1 < n:
					var nx: String = text[i + 1]
					if nx == "n":
						buf += "\n"
					elif nx == "t":
						buf += "\t"
					else:
						buf += nx
					i += 2
				else:
					buf += text[i]
					i += 1
			out.append(buf)
			i += 1
		else:
			i += 1
	return out


func _test_a_assets() -> void:
	print("[A 资产与字库]")
	var fonts: Array[FontFile] = []
	for fn: String in FONT_NAMES:
		var ff := FontFile.new()
		var err: int = ff.load_dynamic_font(ProjectSettings.globalize_path("res://assets/fonts/" + fn))
		if err == OK:
			fonts.append(ff)
	var chars: Dictionary = {}
	var json_files: Array[String] = []
	_collect_files("res://data", ".json", json_files)
	for jp: String in json_files:
		var txt: String = FileAccess.get_file_as_string(jp)
		for i: int in range(txt.length()):
			var code: int = txt.unicode_at(i)
			if code >= 32 and code != 127:
				chars[code] = true
	var gd_files: Array[String] = []
	for dir_p: String in ["res://core", "res://scenes", "res://entities"]:
		_collect_files(dir_p, ".gd", gd_files)
	for gp: String in gd_files:
		for lit: String in _extract_gd_literals(FileAccess.get_file_as_string(gp)):
			for i2: int in range(lit.length()):
				var code2: int = lit.unicode_at(i2)
				if code2 >= 32 and code2 != 127:
					chars[code2] = true
	var missing_report: Dictionary = {}
	var all_clean: bool = fonts.size() == 4
	for fi: int in range(fonts.size()):
		var miss: Array[String] = []
		for code_var: Variant in chars.keys():
			if not fonts[fi].has_char(int(code_var)):
				miss.append(String.chr(int(code_var)))
		miss.sort()
		missing_report[FONT_NAMES[fi]] = miss
		if not miss.is_empty():
			all_clean = false
	print("B24A_FONT_SCAN chars=%d missing=%s" % [chars.size(), JSON.stringify(missing_report)])
	check("A1 4 套字库全仓 JSON 与生产 GD 字面量 missing=[]", all_clean)

	var need_rx := RegEx.new()
	need_rx.compile("\\[需[^\\]]*\\]")
	var ev_jsons: Array[String] = []
	_collect_files("res://data/events", ".json", ev_jsons)
	var total_need: int = 0
	for jp2: String in ev_jsons:
		total_need += need_rx.search_all(FileAccess.get_file_as_string(jp2)).size()
	check("A2 全库 [需...] 提示严格维持 48 条（34 + 14 新登船卡）", total_need == 48)

	var expected_sha: Dictionary = {
		# 25d 授权同步：同步 25b 解冻更新的 artwork_cards.json 与 art_gallery_store.gd SHA-256。
		"data/artworks/artwork_cards.json": "e84bca3eb7fb31899d1f8e7af5b5c32c8c7be33af9d521a1bedcf19181059fcb",
		"data/artworks/artwork_spatial_rules.json": "c45d1470ab72719677dac6c07f6be7841d53a069400f915828084baabc9c4d6f",
		"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
		"core/artwork_modifier_bridge.gd": "04b431aad36c1bc7956e0d23f4935df4de8eecf619583769c9cc6c7bb5df1e98",
		"core/artwork_spatial_rules.gd": "24494f16de7abcf6d50c398d01ab2ec5ffab6690eeae62c691cf6b400f39875c",
		"core/flood_system.gd": "290c23ad8d56bd46c868f5c757db3922c178138a83bfdd1a3b8eda1bc1b647ec",
		"core/scrap_economy.gd": "9952209c321aef44259e843243ef220bf67a757bc1c20322d4631103376df97a",
		"entities/hazards/hazard_manager.gd": "4dafa6b38bd7483f44b63cb366418f131189ac39220349134d7e82b770b623da",
		"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
	}
	var sha_ok: bool = true
	for rel: Variant in expected_sha.keys():
		if FileAccess.get_sha256("res://" + str(rel)) != str(expected_sha[rel]):
			sha_ok = false
	check("A3 其余 9 个冻结文件 SHA256 逐字节不变", sha_ok)

	var id_leaks: Array[String] = []
	var scan_files: Array[String] = [
		"res://core/weather_system.gd", "res://core/weather_card_registry.gd", "res://core/route_system.gd",
		"res://core/crew_system.gd", "res://core/crew_traits.gd", "res://core/artwork_system.gd",
		"res://core/emergency_command_system.gd", "res://scenes/m2_sandbox.gd", "res://scenes/sea_ecology.gd",
		"res://scenes/route_choice_modal.gd", "res://scenes/hud_day_actions.gd", "res://scenes/hud_ledger.gd",
		"res://scenes/ukiyoe_sea_backdrop.gd",
	]
	for gp2: String in scan_files:
		var t: String = FileAccess.get_file_as_string(gp2)
		for wid: String in ["dense_fog", "vortex_surge"]:
			if t.contains(wid):
				id_leaks.append("%s:%s" % [gp2, wid])
		for rid: String in ROUTE_IDS:
			if t.contains(rid):
				id_leaks.append("%s:%s" % [gp2, rid])
		if gp2 in ["res://core/weather_system.gd", "res://core/weather_card_registry.gd", "res://core/route_system.gd"]:
			for wid2: String in WEATHER_IDS:
				if t.contains(wid2):
					id_leaks.append("%s:%s" % [gp2, wid2])
	print("B24A_A4 leaks=%s" % str(id_leaks.slice(0, 12)))
	check("A4 全部生产 .gd 零具体天气 ID 与航线 ID 硬编码", id_leaks.is_empty())
