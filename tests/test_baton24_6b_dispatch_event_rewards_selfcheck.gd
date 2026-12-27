extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 24.6b 棒自检：船上角色探查提档 × 随机选项事件天数阶梯缩放 × 低性价比风险项加厚。
##
## 覆盖：
## - D：派遣三工位新基准、每日上限（24 / 16 / 玉 1）、天数缩放阶梯与契合名作保底 +1。
## - E：事件正废料奖励天数阶梯缩放、gallery_visit 与负向消耗豁免、4 项风险收益卡加厚。
## - A：SaveManager.SCHEMA_VERSION 保持 1、奉纳玉上限不变。

const SaveManagerScript = preload("res://core/save_manager.gd")

var _pass: int = 0
var _fail: int = 0
var _fails: Array[String] = []


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
		var msg := label if detail.is_empty() else "%s (%s)" % [label, detail]
		_fails.append(msg)
		push_error("[BATON24.6b FAIL] %s" % msg)


func _ready() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	_test_group_d_dispatch_config_and_scaling()
	_test_group_e_event_scaling_and_buffs()
	_test_group_a_invariants()
	print("[BATON24.6b] PASS=%d FAIL=%d" % [_pass, _fail])
	if _fail > 0:
		for f: String in _fails:
			print("  FAIL: %s" % f)
		get_tree().quit(1)
	else:
		get_tree().quit(0)


func _test_group_d_dispatch_config_and_scaling() -> void:
	_check("D: DAILY_SCRAP_CAP == 24", CrewDispatchSystem.DAILY_SCRAP_CAP == 24)
	_check("D: DAILY_JADE_SCRAP_CAP == 16", CrewDispatchSystem.DAILY_JADE_SCRAP_CAP == 16)
	_check("D: DAILY_JADE_CAP == 1", CrewDispatchSystem.DAILY_JADE_CAP == 1)

	_check("D: day_scrap_scale D1 == 1.0", is_equal_approx(CrewDispatchSystem.get_day_scrap_scale(1), 1.0))
	_check("D: day_scrap_scale D4 == 1.0", is_equal_approx(CrewDispatchSystem.get_day_scrap_scale(4), 1.0))
	_check("D: day_scrap_scale D5 == 1.4", is_equal_approx(CrewDispatchSystem.get_day_scrap_scale(5), 1.4))
	_check("D: day_scrap_scale D8 == 1.4", is_equal_approx(CrewDispatchSystem.get_day_scrap_scale(8), 1.4))
	_check("D: day_scrap_scale D9 == 1.8", is_equal_approx(CrewDispatchSystem.get_day_scrap_scale(9), 1.8))

	var cfg: Dictionary = ConfigLoader.load_dict("res://data/dispatch_config.json")
	var found_salvage := false
	var found_offering := false
	var found_investigation := false
	for st_var: Variant in cfg.get("stations", []):
		if not (st_var is Dictionary):
			continue
		var st: Dictionary = st_var as Dictionary
		var sid: String = str(st.get("id", ""))
		if sid == "salvage":
			found_salvage = int(st.get("base_scrap", -1)) == 5 and int(st.get("fit_scrap", -1)) == 8
		elif sid == "offering":
			found_offering = (
				is_equal_approx(float(st.get("jade_chance", -1.0)), 0.25)
				and is_equal_approx(float(st.get("fit_jade_chance", -1.0)), 0.35)
				and int(st.get("jade_amount", -1)) == 1
				and int(st.get("miss_scrap", -1)) == 4
			)
		elif sid == "investigation":
			found_investigation = (
				int(st.get("story_scrap", -1)) == 5
				and int(st.get("fit_story_scrap", -1)) == 7
				and int(st.get("fallback_scrap", -1)) == 5
				and int(st.get("fit_pity_boost", -1)) == 1
			)
	_check("D: dispatch_config salvage 5/8", found_salvage)
	_check("D: dispatch_config offering 0.25/0.35/1/4", found_offering)
	_check("D: dispatch_config investigation 5/7/5/pity1", found_investigation)

	var d := CrewDispatchSystem.new()
	var eco := ScrapEconomy.new()
	var eco_cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	eco.setup(eco_cfg, false)
	_check("D: dispatch setup ok", d.setup(null, eco, null, 2406))
	d.begin_day(5)
	_check("D: D5 salvage preview scaled", int(d.get_station_preview(&"", CrewDispatchSystem.STATION_SALVAGE).get("reward_scrap", 0)) == roundi(5.0 * 1.4))
	d.begin_day(9)
	var inv_pv: Dictionary = d.get_station_preview(&"", CrewDispatchSystem.STATION_INVESTIGATION)
	_check("D: D9 investigation preview scaled range",
		int(inv_pv.get("reward_scrap_min", 0)) == roundi(3.0 * 1.8)
		and int(inv_pv.get("reward_scrap_max", 0)) == roundi(8.0 * 1.8)
		and str(inv_pv.get("reward_text", "")).contains("波动废料 %d–%d" % [roundi(3.0 * 1.8), roundi(8.0 * 1.8)]))
	eco.free()


func _test_group_e_event_scaling_and_buffs() -> void:
	_check("E: event scale D1 == 1.0", is_equal_approx(EventSystem.get_scrap_day_scale(1), 1.0))
	_check("E: event scale D4 == 1.0", is_equal_approx(EventSystem.get_scrap_day_scale(4), 1.0))
	_check("E: event scale D5 == 1.35", is_equal_approx(EventSystem.get_scrap_day_scale(5), 1.35))
	_check("E: event scale D8 == 1.35", is_equal_approx(EventSystem.get_scrap_day_scale(8), 1.35))
	_check("E: event scale D9 == 1.75", is_equal_approx(EventSystem.get_scrap_day_scale(9), 1.75))
	_check("E: event scale D12 == 1.75", is_equal_approx(EventSystem.get_scrap_day_scale(12), 1.75))
	_check("E: event scale D13 == 2.15", is_equal_approx(EventSystem.get_scrap_day_scale(13), 2.15))
	_check("E: gallery_visit exempt from scaling", is_equal_approx(EventSystem.get_scrap_day_scale(15, "gallery_visit"), 1.0))

	_check("E: koishi trinket buffed to 12", _find_positive_scrap("res://data/events/day_start/crew_daily/daily_koishi_hat_stowaway.json", "buy_the_lucky_trinket") == 12)
	_check("E: red tub buffed to 10", _find_positive_scrap("res://data/events/salvage/special_meme.json", "saw_tub_bucket") == 10)
	_check("E: ice bridge buffed to 12", _find_positive_scrap("res://data/events/salvage/weather_blizzard_ice_bridge.json", "grind_ice_nails") == 12)
	_check("E: tool basket buffed to 16", _find_positive_scrap("res://data/events/salvage/weather_bound_ext_1.json", "rush_the_heavy_tools") == 16)


func _test_group_a_invariants() -> void:
	_check("A: SaveManager.SCHEMA_VERSION == 1", SaveManagerScript.SCHEMA_VERSION == Baseline.count("save_schema_version"))


func _find_positive_scrap(path: String, option_id: String) -> int:
	var txt: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return -1
	var cards: Array = (parsed as Dictionary).get("cards", []) as Array
	for card_var: Variant in cards:
		if not (card_var is Dictionary):
			continue
		var opts: Array = (card_var as Dictionary).get("options", []) as Array
		for opt_var: Variant in opts:
			if not (opt_var is Dictionary):
				continue
			var opt: Dictionary = opt_var as Dictionary
			if str(opt.get("id", "")) != option_id:
				continue
			for eff_var: Variant in opt.get("effects", []):
				if not (eff_var is Dictionary):
					continue
				var eff: Dictionary = eff_var as Dictionary
				if str(eff.get("type", "")) == "add_scrap":
					var amt: int = int((eff.get("params", {}) as Dictionary).get("amount", 0))
					if amt > 0:
						return amt
	return -1
