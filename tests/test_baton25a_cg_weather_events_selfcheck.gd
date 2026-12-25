extends Node
## 第 25a 棒专项自检：3 张核心大 CG × 4 张新海况专属打捞事件 × 3 张远景奇观与暴风夜天象 × 冻结/硬编码卫生。

const SANDBOX: PackedScene = preload("res://scenes/m2_sandbox.tscn")

const NEW_ASSETS: Array[String] = [
	"res://assets/cg/cg_title_menu_cover.png",
	"res://assets/cg/cg_ending_victory_dawn.png",
	"res://assets/cg/cg_ending_defeat_adrift.png",
	"res://assets/sprites/events/weather/evt_salvage_dense_fog_buoy.png",
	"res://assets/sprites/events/weather/evt_salvage_cold_snap_icebox.png",
	"res://assets/sprites/events/weather/evt_salvage_driftwood_algae_raft.png",
	"res://assets/sprites/events/weather/evt_salvage_ghost_tide_torii_box.png",
	"res://assets/bg/bg_landmark_shipwreck.png",
	"res://assets/bg/bg_landmark_floating_shrine.png",
	"res://assets/bg/bg_sky_storm_crimson_moon.png",
]

const NEW_EVENT_SPECS: Array[Dictionary] = [
	{
		"id": "salvage_dense_fog_buoy_lantern",
		"illustration_key": "evt_salvage_dense_fog_buoy",
		"chip_type": "crew_vision_limit",
		"chip_kind": "",
		"weather_id": "dense_fog",
	},
	{
		"id": "salvage_cold_snap_icebox_supplies",
		"illustration_key": "evt_salvage_cold_snap_icebox",
		"chip_type": "cold_deck_slip",
		"chip_kind": "",
		"weather_id": "cold_snap",
	},
	{
		"id": "salvage_driftwood_algae_raft_bundle",
		"illustration_key": "evt_salvage_driftwood_algae_raft",
		"chip_type": "periodic_pump_impairment",
		"chip_kind": "algae",
		"weather_id": "driftwood_algae",
	},
	{
		"id": "salvage_ghost_tide_torii_box",
		"illustration_key": "evt_salvage_ghost_tide_torii_box",
		"chip_type": "tide_draft_pressure",
		"chip_kind": "",
		"weather_id": "ghost_tide",
	},
]

const FROZEN_SHA: Dictionary = {
	"data/artworks/artwork_cards.json": "69eb2802f0f816151e6e7339788a0c8a4563addfd7fc366af32eaf8919300477",
	"data/artworks/artwork_spatial_rules.json": "b660109e48821b8d3d65ec5d51b7b640edd776040876af0a22848bf1e08ccc0b",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "9cb8696d85988a163b23353a2aef587dd7dc5651feec1e82e1809916783fe3c2",
	"core/artwork_spatial_rules.gd": "bd389f8aac36871b093292baa56de955855d65852a808f23f6563ed78033811b",
	"core/flood_system.gd": "84c58bbd45739798ce8caa44fec7f97d5b008cff0c378aeedc528d143e3dde65",
	"core/scrap_economy.gd": "3a7589ca318331ad90ee539a886975e065ef0017ead3aed8c1b166f5d7b99fd8",
	"entities/hazards/hazard_manager.gd": "e3dfb313746afa5e313e13eec0e1af926b9b67d2c18f839e99ace81d23906c00",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}

const WEATHER_IDS_FOR_LEAK_CHECK: Array[String] = [
	"dense_fog", "cold_snap", "driftwood_algae", "ghost_tide",
	"rogue_wave", "thunderstorm", "reef_scrape", "vortex_surge",
]

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton25a timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _run() -> void:
	# 1. 10 张新增 PNG 存在、有 .import 且 ResourceLoader 可加载
	var assets_ok := true
	for path: String in NEW_ASSETS:
		var has_import := FileAccess.file_exists(path + ".import")
		var tex: Texture2D = ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path) else null
		if not has_import or tex == null:
			printerr("ASSET ERROR: ", path, " import=", has_import, " tex=", tex != null)
			assets_ok = false
	_check("10 张新增 PNG 存在、具备 .import 且 ResourceLoader.load 成功", assets_ok)

	# 2. art_manifest 163 精灵硬契约保持不变，event_illustrations = 221
	var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
	_check("art_manifest.json 精灵硬契约保持 163 且 event_illustrations 扩至 301",
		(manifest.get("sprites", {}) as Dictionary).size() == 163
		and (manifest.get("event_illustrations", {}) as Dictionary).size() == 301)

	# 3. 冻结文件 SHA 零漂移
	var sha_ok := true
	for rel: String in FROZEN_SHA.keys():
		var actual := FileAccess.get_sha256("res://" + rel)
		if actual != str(FROZEN_SHA[rel]):
			printerr("FROZEN SHA MISMATCH: ", rel, " got=", actual)
			sha_ok = false
	_check("9 个核心冻结文件 SHA256 逐字节一致", sha_ok)

	# 4. 本棒涉及的生产脚本零新增天气 ID 字面量硬编码
	var touched_gd: Array[String] = [
		"res://scenes/navigation_overlay.gd",
		"res://scenes/voyage_overlay.gd",
		"res://scenes/ukiyoe_sea_backdrop.gd",
		"res://core/event_card_registry.gd",
		"res://core/event_system.gd",
	]
	var leak_ok := true
	for gd_path: String in touched_gd:
		var src := FileAccess.get_file_as_string(gd_path)
		for wid: String in WEATHER_IDS_FOR_LEAK_CHECK:
			if src.contains('"' + wid + '"') or src.contains("'" + wid + "'"):
				printerr("WEATHER ID LEAK: ", gd_path, " -> ", wid)
				leak_ok = false
	_check("本棒修改的生产 .gd 脚本零天气 ID 字面量硬编码", leak_ok)

	# 5. 4 张新打捞事件均被 EventCardRegistry & EventSystem 加载、规范使用 params.chip_type 且对应海况可命中
	var ev_reg := EventCardRegistry.new()
	ev_reg.load_from_file()
	var w_reg := WeatherCardRegistry.new()
	w_reg.load_from_file()
	var ev_sys := EventSystem.new()
	ev_sys.setup(null, null, null, null, null, null, ev_reg)
	var modal := EventModal.new()
	add_child(modal)
	modal.setup()
	var events_ok := true
	for spec: Dictionary in NEW_EVENT_SPECS:
		var cid := StringName(str(spec["id"]))
		var card: Dictionary = ev_reg.get_card(cid)
		if card.is_empty():
			printerr("EVENT MISSING: ", cid)
			events_ok = false
			continue
		var ikey := str(card.get("illustration_key", ""))
		var ipath := modal.get_illustration_path(ikey)
		var itex := ResourceLoader.load(ipath, "Texture2D") as Texture2D if ipath != "" and ResourceLoader.exists(ipath) else null
		if ikey != str(spec["illustration_key"]) or itex == null:
			printerr("EVENT ART ERROR: ", cid, " key=", ikey, " path=", ipath)
			events_ok = false
		var conds: Array = card.get("conditions", []) as Array
		if conds.is_empty() or str((conds[0] as Dictionary).get("type", "")) != EventCardRegistry.COND_FORECAST_HAS_CHIP:
			printerr("EVENT COND ERROR: ", cid)
			events_ok = false
		else:
			var cp: Dictionary = (conds[0] as Dictionary).get("params", {}) as Dictionary
			if str(cp.get("chip_type", "")) != str(spec["chip_type"]) or str(cp.get("chip_kind", "")) != str(spec["chip_kind"]):
				printerr("EVENT CHIP PARAM ERROR: ", cid, " got=", cp)
				events_ok = false
		var w_card: Dictionary = w_reg.get_card(StringName(str(spec["weather_id"])))
		if not ev_sys.evaluate_conditions(conds, {"day": 5, "forecast_chips": w_card.get("chips", [])}):
			printerr("EVENT NOT MATCHED FOR WEATHER: ", cid, " weather=", spec["weather_id"])
			events_ok = false
	# 互斥核验：浮木藻潮专属事件不应在寒潮预报下命中
	var algae_card: Dictionary = ev_reg.get_card(&"salvage_driftwood_algae_raft_bundle")
	var cold_card: Dictionary = w_reg.get_card(&"cold_snap")
	var algae_not_on_cold: bool = not ev_sys.evaluate_conditions(
		algae_card.get("conditions", []) as Array,
		{"day": 5, "forecast_chips": cold_card.get("chips", [])}
	)
	_check("4 张新海况专属打捞事件加载、插图、chip_type 规范及对应海况命中全部通过", events_ok and algae_not_on_cold)
	modal.queue_free()

	# 6. 实机沙盒检验：封面 CG、胜/负结算 CG、远景奇观节点与暴风夜天象节点
	var sandbox := SANDBOX.instantiate()
	sandbox.show_navigation = true
	add_child(sandbox)
	await get_tree().process_frame
	await get_tree().process_frame

	var nav: Node = sandbox.session.get("_navigation") if sandbox.session != null else null
	var cover_bg: TextureRect = nav.get("_cover_bg") as TextureRect if nav != null else null
	_check("主菜单封面 CG 节点正确绑定非空纹理且为等比铺底",
		cover_bg != null and cover_bg.texture != null
		and cover_bg.expand_mode == TextureRect.EXPAND_IGNORE_SIZE
		and cover_bg.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED)

	var v_ui: Node = sandbox.get("voyage_ui")
	if v_ui != null:
		v_ui.call("_apply_result_cg", true, true)
		var v_bg: TextureRect = v_ui.get("_result_bg") as TextureRect
		var v_ok := v_bg != null and v_bg.visible and v_bg.texture != null and v_bg.texture.resource_path.ends_with("cg_ending_victory_dawn.png")
		v_ui.call("_apply_result_cg", false, false)
		var d_ok := v_bg != null and v_bg.visible and v_bg.texture != null and v_bg.texture.resource_path.ends_with("cg_ending_defeat_adrift.png")
		_check("胜利/沉船结算 CG 正确绑定对应非空纹理", v_ok and d_ok)
	else:
		_check("胜利/沉船结算 CG 正确绑定对应非空纹理", false)

	var sea: Node = sandbox.get("sea")
	var wonders: Node = sea.get("distant_wonders") if sea != null else null
	var wonders_pool: Array = wonders.get("_pool") if wonders != null else []
	var storm_sky: TextureRect = sea.get("storm_sky") as TextureRect if sea != null else null
	_check("远景海面奇观（2 张）与暴风夜红月黑云节点成功挂入背景层",
		wonders != null and wonders_pool.size() == 2
		and storm_sky != null and storm_sky.texture != null)

	sandbox.queue_free()
	await get_tree().process_frame

	print("BATON25A SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
