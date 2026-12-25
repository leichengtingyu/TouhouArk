extends Node
## 第 25c 棒专项自检：80 张双人怪诞/夜间探查插图 × 80 张 dispatch_duo 事件卡 × 双人在船加权 × 冻结/字库零漂移。

const DUO_DIR: String = "res://assets/sprites/events/dispatch_duo"
const FROZEN_SHA: Dictionary = {
	"core/flood_system.gd": "84c58bbd45739798ce8caa44fec7f97d5b008cff0c378aeedc528d143e3dde65",
	"core/crew_traits.gd": "4a0b3884a6a38a2557e70b4db25cda2888ccb769c18e18531d053422e064b7a9",
	"entities/hazards/hazard_manager.gd": "e3dfb313746afa5e313e13eec0e1af926b9b67d2c18f839e99ace81d23906c00",
	"core/scrap_economy.gd": "3a7589ca318331ad90ee539a886975e065ef0017ead3aed8c1b166f5d7b99fd8",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "9cb8696d85988a163b23353a2aef587dd7dc5651feec1e82e1809916783fe3c2",
	"core/artwork_spatial_rules.gd": "bd389f8aac36871b093292baa56de955855d65852a808f23f6563ed78033811b",
	"data/artworks/artwork_cards.json": "69eb2802f0f816151e6e7339788a0c8a4563addfd7fc366af32eaf8919300477",
	"data/artworks/artwork_spatial_rules.json": "b660109e48821b8d3d65ec5d51b7b640edd776040876af0a22848bf1e08ccc0b",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}
const FONT_SHA: Dictionary = {
	"touhouark_kai_medium.ttf": "eee1dda7d1a8a2c947943c5615fbb94d6ec0756cc169a3806d11039795b46f59",
	"touhouark_serif_regular.otf": "da24f5353b86200c68a3a2364f08345019aca31d1505496f0b84c07a80021cd8",
	"touhouark_serif_semibold.otf": "1b8a7751dc95869cd1abc1e5f9ddac3e01b833a591b4c6e049be75ba0752666c",
	"touhouark_serif_bold.otf": "feec784387176b690e6a80d164326b55a040c3cb6b613eeb730254e348f739b3",
}

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton25c timeout")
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
	# 1. 80 张 dispatch_duo PNG 全部存在、.import 完整且 ResourceLoader 可加载
	var dir := DirAccess.open(DUO_DIR)
	var png_files: Array[String] = []
	var art_ok := dir != null
	if dir != null:
		dir.list_dir_begin()
		var fn: String = dir.get_next()
		while fn != "":
			if not dir.current_is_dir() and fn.ends_with(".png"):
				png_files.append(fn)
				var full := DUO_DIR + "/" + fn
				if not FileAccess.file_exists(full + ".import"):
					printerr("MISSING IMPORT: ", full)
					art_ok = false
				var tex: Texture2D = ResourceLoader.load(full, "Texture2D") as Texture2D if ResourceLoader.exists(full) else null
				if tex == null:
					printerr("LOAD FAIL: ", full)
					art_ok = false
			fn = dir.get_next()
		dir.list_dir_end()
	_check("80 张 dispatch_duo PNG 存在、.import 完整且可加载", art_ok and png_files.size() == 80)

	# 2. art_manifest sprites=163 且 event_illustrations=301
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	_check("art_manifest.json 精灵契约保持 163 且 event_illustrations 扩至 301",
		(manifest.get("sprites", {}) as Dictionary).size() == 163
		and (manifest.get("event_illustrations", {}) as Dictionary).size() == 301)

	# 3. 80 张双人探查卡全部加载、无重名、不泄漏进 day_start / salvage
	var ev_reg := EventCardRegistry.new()
	ev_reg.load_from_file()
	var duo_cards: Array[Dictionary] = ev_reg.get_cards_by_pool(&"dispatch_duo")
	var modal := EventModal.new()
	add_child(modal)
	modal.setup()
	var seen_keys := {}
	var cards_ok := duo_cards.size() == 80 and ev_reg.get_last_load_errors().is_empty()
	for card: Dictionary in duo_cards:
		var ikey := str(card.get("illustration_key", ""))
		var ipath := modal.get_illustration_path(ikey)
		if ikey == "" or seen_keys.has(ikey) or ipath == "" or not ResourceLoader.exists(ipath):
			printerr("DUO CARD ERROR: ", card.get("id", ""), " key=", ikey, " path=", ipath)
			cards_ok = false
		seen_keys[ikey] = true
		var dci: Array = card.get("dispatch_crew_ids", []) as Array
		if dci.size() != 2:
			cards_ok = false
	var leaked_day_start := false
	for pool_name: StringName in [&"day_start", &"salvage"]:
		for card: Dictionary in ev_reg.get_cards_by_pool(pool_name):
			if not (card.get("dispatch_crew_ids", []) as Array).is_empty():
				leaked_day_start = true
	_check("80 张双人探查卡全部加载、无重名、插图有效且未泄漏进 day_start/salvage", cards_ok and not leaked_day_start)
	modal.queue_free()

	# 4. 实机沙盒检验：派遣主角命中对应双人卡，且双人同船权重严格高于单人在船
	var sandbox_scene: PackedScene = preload("res://scenes/m2_sandbox.tscn")
	var sandbox := sandbox_scene.instantiate()
	add_child(sandbox)
	await get_tree().process_frame
	await get_tree().process_frame
	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var ev_sys: EventSystem = sandbox.get("_event_system") as EventSystem
	var solo_cands := ev_sys.get_dispatch_candidates(&"reimu", {"day": 2, "dispatch_pool_ids": ["dispatch_duo"], "dispatch_preferred_pools": ["dispatch_duo"]})
	var target_id: String = "dispatch_duo_reimu_youmu_ghost_ticket"
	var partner_id: StringName = &"youmu"
	var w_solo := 0.0
	for c: Dictionary in solo_cands:
		if str(c.get("id", "")) == target_id:
			w_solo = float(c.get("dispatch_weight", 0.0))
	var recruited_ok := false
	if crew != null:
		crew.unlock_all_slots()
		if not crew.is_onboard(&"reimu"):
			crew.recruit_companion(&"reimu")
		recruited_ok = crew.is_onboard(partner_id) or crew.recruit_companion(partner_id)
	var duo_cands := ev_sys.get_dispatch_candidates(&"reimu", {"day": 2, "dispatch_pool_ids": ["dispatch_duo"], "dispatch_preferred_pools": ["dispatch_duo"]})
	var w_duo := 0.0
	var both_flag := false
	for c: Dictionary in duo_cands:
		if str(c.get("id", "")) == target_id:
			w_duo = float(c.get("dispatch_weight", 0.0))
			both_flag = bool(c.get("dispatch_duo_both_onboard", false))
	print("B25C_WEIGHT target=%s w_solo=%.1f w_duo=%.1f both=%s recruited=%s" % [target_id, w_solo, w_duo, str(both_flag), str(recruited_ok)])
	_check("派遣主角命中对应双人卡，且双人同船权重严格高于单人在船",
		w_solo > 0.0 and w_duo > w_solo and both_flag)
	sandbox.queue_free()
	await get_tree().process_frame

	# 5. 10 个核心冻结文件 + 4 套字库（2744 码点）SHA 零漂移
	var sha_ok := true
	for rel: String in FROZEN_SHA.keys():
		if FileAccess.get_sha256("res://" + rel) != str(FROZEN_SHA[rel]):
			printerr("FROZEN SHA MISMATCH: ", rel)
			sha_ok = false
	for fn: String in FONT_SHA.keys():
		if FileAccess.get_sha256("res://assets/fonts/" + fn) != str(FONT_SHA[fn]):
			printerr("FONT SHA MISMATCH: ", fn)
			sha_ok = false
	_check("10 个核心冻结文件与 4 套字库 SHA256 逐字节零漂移", sha_ok)

	# 6. 4 套字库对全部 11 个 dispatch_duo JSON 零缺字
	var font_ok := true
	var duo_json_dir := DirAccess.open("res://data/events/dispatch_duo")
	var all_text := ""
	if duo_json_dir != null:
		duo_json_dir.list_dir_begin()
		var jn: String = duo_json_dir.get_next()
		while jn != "":
			if not duo_json_dir.current_is_dir() and jn.ends_with(".json"):
				all_text += FileAccess.get_file_as_string("res://data/events/dispatch_duo/" + jn)
			jn = duo_json_dir.get_next()
		duo_json_dir.list_dir_end()
	for fn: String in FONT_SHA.keys():
		var ff := load("res://assets/fonts/" + fn) as FontFile
		if ff == null:
			font_ok = false
			continue
		for i: int in range(all_text.length()):
			var cp: int = all_text.unicode_at(i)
			if cp > 0x7F and not ff.has_char(cp):
				printerr("FONT MISSING: ", fn, " ch=", char(cp))
				font_ok = false
				break
	_check("4 套字库（2744 码点）对全部 80 张双人探查文案 FontFile.has_char 零缺字", font_ok)

	print("BATON25C SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
