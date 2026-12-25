extends Node2D
## 第 24.6a 棒自检（第 67 套）：早苗扶正 × 真浓雾/寒潮/浮木/鬼火/复合激化 × 四字灾难名/梯子投影/报错/预警框。
## 分组：
## - S: 早苗基础/进化数值与特性
## - M: 浓雾真遮蔽、寒潮冻停与减速、浮木砸水/手舀惩罚/格挡名、鬼火列数缩放、复合激化与盲潮方位预警
## - U: 四字灾难名、航线弹窗文案、梯子最多向下投影 1 格、报错提示、预警框无循环推挤
## - A: 源码零硬编码天气 ID 与冻结契约校验

const GAME: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const WeatherAtmoScript = preload("res://scenes/weather_atmosphere_overlay.gd")
const SaveManagerScript = preload("res://core/save_manager.gd")
const CHANGED_CORE_SHA: Dictionary = {
	"core/flood_system.gd": "84c58bbd45739798ce8caa44fec7f97d5b008cff0c378aeedc528d143e3dde65",
	"entities/hazards/hazard_manager.gd": "e3dfb313746afa5e313e13eec0e1af926b9b67d2c18f839e99ace81d23906c00",
}
const UNTOUCHED_FROZEN_SHA: Dictionary = {
	# 25d 授权同步：同步 25b 解冻更新的 artwork_cards.json 与 art_gallery_store.gd SHA-256。
	"data/artworks/artwork_cards.json": "69eb2802f0f816151e6e7339788a0c8a4563addfd7fc366af32eaf8919300477",
	"data/artworks/artwork_spatial_rules.json": "b660109e48821b8d3d65ec5d51b7b640edd776040876af0a22848bf1e08ccc0b",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "9cb8696d85988a163b23353a2aef587dd7dc5651feec1e82e1809916783fe3c2",
	"core/artwork_spatial_rules.gd": "bd389f8aac36871b093292baa56de955855d65852a808f23f6563ed78033811b",
	"core/crew_traits.gd": "4a0b3884a6a38a2557e70b4db25cda2888ccb769c18e18531d053422e064b7a9",
	"core/scrap_economy.gd": "3a7589ca318331ad90ee539a886975e065ef0017ead3aed8c1b166f5d7b99fd8",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== test_baton24_6a_sanae_hazards_ui_selfcheck ===")
	_test_sanae_buff()
	_test_fog_and_atmosphere()
	_test_cold_drift_and_compound()
	_test_ui_ladder_and_errors()
	_test_source_audit()
	print("BATON24_6A_RESULT: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		print("[FAIL] %s%s" % [label, (" :: " + detail) if detail != "" else ""])


func _test_sanae_buff() -> void:
	var base: Dictionary = ConfigLoader.load_dict("res://data/crew/sanae.json")
	var evo: Dictionary = ConfigLoader.load_dict("res://data/crew_evolutions/sanae.json")
	var stats: Dictionary = base.get("stats", {}) as Dictionary
	check("S1 早苗基础数值扶正",
		is_equal_approx(float(stats.get("move_speed_mult", 0.0)), 1.00)
		and is_equal_approx(float(stats.get("repair_rate_mult", 0.0)), 0.96)
		and is_equal_approx(float(stats.get("breaker_reset_sec", 0.0)), 1.8)
		and is_equal_approx(float(stats.get("bail_rate_mult", 0.0)), 1.15))

	var base_traits: Array = base.get("traits", []) as Array
	var has_pump_aura := false
	for t_var: Variant in base_traits:
		var t: Dictionary = t_var as Dictionary
		if str(t.get("type", "")) == "compartment_pump_aura" and is_equal_approx(float(t.get("pump_efficiency_bonus", 0.0)), 0.10):
			has_pump_aura = true
	check("S2 早苗基础特性含同舱泵效率 +10%", has_pump_aura)

	var cards: Array = evo.get("cards", []) as Array
	var sig: Dictionary = (cards[0] as Dictionary).get("signature_evolution", {}) as Dictionary
	var evo_traits: Array = sig.get("add_or_replace_traits", []) as Array
	var evo_pump_ok := false
	var evo_dry_ok := false
	for t_var2: Variant in evo_traits:
		var t2: Dictionary = t_var2 as Dictionary
		if str(t2.get("type", "")) == "compartment_pump_aura" and is_equal_approx(float(t2.get("pump_efficiency_bonus", 0.0)), 0.22):
			evo_pump_ok = true
		if str(t2.get("type", "")) == "dry_work_bonus" and is_equal_approx(float(t2.get("max_water_pct", 0.0)), 45.0):
			evo_dry_ok = true
	check("S3 早苗进化泵效率 +22% 且低水舱阈值 45%", evo_pump_ok and evo_dry_ok)


func _test_fog_and_atmosphere() -> void:
	var reg := WeatherCardRegistry.new()
	reg.load_from_file()
	var fog_card: Dictionary = reg.get_card(&"dense_fog")
	var fog_chip: Dictionary = (fog_card.get("chips", []) as Array)[0] as Dictionary
	check("M1 浓雾基础卡启用 hide_distant_indicators",
		bool((fog_chip.get("params", {}) as Dictionary).get("hide_distant_indicators", false)))

	var node := Interactable.new()
	node.setup(Vector2i(1, 1), 64)
	node.set_fog_masked(true)
	check("M2 Interactable 纯视觉浓雾遮蔽开关生效", node.is_fog_masked() and not node._rect.visible and not node._label.visible)
	node.set_fog_masked(false)
	check("M3 Interactable 解除遮蔽立即恢复可见", not node.is_fog_masked() and node._rect.visible and node._label.visible)
	node.free()

	var overlay := WeatherAtmoScript.new()
	var r0: float = overlay.get_lantern_radius_px()
	overlay.set_lookout_bonus(2)
	var r1: float = overlay.get_lantern_radius_px()
	check("M4 高阁瞭望放大提灯清亮圈半径", r1 > r0)
	overlay.free()


func _test_cold_drift_and_compound() -> void:
	var reg := WeatherCardRegistry.new()
	reg.load_from_file()
	var cold: Dictionary = reg.get_card(&"cold_snap")
	var cold_chips: Array = cold.get("chips", []) as Array
	var slip_p: Dictionary = (cold_chips[0] as Dictionary).get("params", {}) as Dictionary
	var frost_p: Dictionary = (cold_chips[1] as Dictionary).get("params", {}) as Dictionary
	check("M5 寒潮冻停与湿冷移速/修补参数精确",
		is_equal_approx(float(slip_p.get("chill_move_mult_add", 0.0)), -0.25)
		and is_equal_approx(float(slip_p.get("chill_repair_sec_mult_add", 0.0)), 0.35)
		and is_equal_approx(float(frost_p.get("efficiency_penalty", 0.0)), 1.0)
		and str(frost_p.get("label", "")) == "结霜冻停"
		and is_equal_approx(float(frost_p.get("duration_sec", 0.0)), 16.0))

	var drift: Dictionary = reg.get_card(&"driftwood_algae")
	var dp: Dictionary = ((drift.get("chips", []) as Array)[0] as Dictionary).get("params", {}) as Dictionary
	check("M6 浮木堵转/砸水/手舀惩罚参数精确",
		is_equal_approx(float(dp.get("efficiency_penalty", 0.0)), 0.90)
		and is_equal_approx(float(dp.get("impact_surge_pct", 0.0)), 12.0)
		and is_equal_approx(float(dp.get("bail_rate_penalty", 0.0)), 0.40))

	var g: Node = GAME.instantiate()
	g.launch_seed = 246001
	g.set_process(false)
	add_child(g)
	g._cycle.force_next_phase()
	var fl: FloodSystem = g._flood
	var comps: Array = fl.get_compartments()
	if not comps.is_empty():
		var c0: FloodSystem.Compartment = comps[0]
		var sample_cell: Vector2i = c0.cells[0]
		fl.set_weather_deck_chill({
			"active": true, "min_water_pct": 0.0, "outer_edge_always_wet": true,
			"chill_move_mult_add": -0.25, "chill_repair_sec_mult_add": 0.35,
		})
		var mv: float = fl.local_stat(sample_cell, "crew.move_speed", 1.0)
		var rp: float = fl.local_stat(sample_cell, "hazard.repair_seconds", 1.0)
		check("M7 FloodSystem.local_stat 应用寒潮湿冷移速与修补耗时",
			is_equal_approx(mv, 0.75) and is_equal_approx(rp, 1.35))
		fl.clear_weather_deck_chill()
		check("M8 离夜清理后 local_stat 恢复基准",
			is_equal_approx(fl.local_stat(sample_cell, "crew.move_speed", 1.0), 1.0))
	g._hazards.set_compound_spawn_rate_mult(1.15)
	check("M9 复合灾夜刷新倍率接口生效",
		is_equal_approx(g._hazards.get_compound_spawn_rate_mult(), 1.15))
	g._hazards.set_compound_spawn_rate_mult(1.0)
	g.free()


func _test_ui_ladder_and_errors() -> void:
	var hud_src: String = FileAccess.get_file_as_string("res://scenes/hud.gd")
	var ledger_src: String = FileAccess.get_file_as_string("res://scenes/hud_ledger.gd")
	var route_src: String = FileAccess.get_file_as_string("res://scenes/route_choice_modal.gd")
	check("U1 HUD 单卡海况文案去掉括号短标签",
		hud_src.contains("\"今晚海况：%s\" % w_name") and hud_src.contains("\"海况：%s\" % w_name"))
	check("U2 航线弹窗目标灾害文案精简为四字名",
		route_src.contains("desc_lines.append(\"目标灾害：%s\" % w_name)"))
	check("U3 HUD 错误码映射补齐竖梯与高架平台重叠",
		hud_src.contains("该家具不可与竖梯重叠")
		and hud_src.contains("该家具不可与高架平台重叠")
		and hud_src.contains("该结构需建在对应楼层或甲板位"))
	check("U4 解除 WeatherForecastLabel/LedgerToggleButton/SpaceWeatherWarningPanel 循环推挤",
		not ledger_src.contains("hud.get_node_or_null(\"SpaceWeatherWarningPanel\")")
		and hud_src.contains("func bind_ledger(")
		and hud_src.contains("get_node_or_null(\"HudLedger\")")
		and hud_src.contains("func _ledger_toggle_bottom_in_hud_space(")
		and not hud_src.contains("var ledger_btn := get_node_or_null(\"LedgerToggleButton\")"))


func _test_source_audit() -> void:
	var forbidden: Array[String] = [
		"calm_" + "swell", "rogue_" + "wave", "thunder" + "storm", "reef_" + "scrape",
		"dense_" + "fog", "vortex_" + "surge", "cold_" + "snap", "driftwood_" + "algae", "ghost_" + "tide",
	]
	var files: Array[String] = [
		"res://core/weather_system.gd",
		"res://core/weather_card_registry.gd",
		"res://scenes/weather_atmosphere_overlay.gd",
	]
	var clean := true
	var bad_hit := ""
	for path: String in files:
		var src: String = FileAccess.get_file_as_string(path)
		for fid: String in forbidden:
			if src.contains(fid):
				clean = false
				bad_hit = "%s:%s" % [path, fid]
				break
	check("A1 天气核心与氛围层零天气 ID 硬编码", clean, bad_hit)
	check("A2 SaveManager.SCHEMA_VERSION 保持 1", SaveManagerScript.SCHEMA_VERSION == 1)
	var changed_ok := true
	var changed_detail := ""
	for rel: String in CHANGED_CORE_SHA.keys():
		var actual: String = FileAccess.get_sha256("res://" + rel)
		if actual != str(CHANGED_CORE_SHA[rel]):
			changed_ok = false
			changed_detail = "%s=%s" % [rel, actual]
	check("A3 flood_system.gd 与 hazard_manager.gd 小写 SHA-256 与定稿一致", changed_ok, changed_detail)
	var frozen_ok := true
	var frozen_detail := ""
	for rel: String in UNTOUCHED_FROZEN_SHA.keys():
		var actual: String = FileAccess.get_sha256("res://" + rel)
		if actual != str(UNTOUCHED_FROZEN_SHA[rel]):
			frozen_ok = false
			frozen_detail = "%s=%s" % [rel, actual]
	check("A4 其余 8 个冻结文件 SHA-256 零漂移（含 core/crew_traits.gd）", frozen_ok, frozen_detail)
