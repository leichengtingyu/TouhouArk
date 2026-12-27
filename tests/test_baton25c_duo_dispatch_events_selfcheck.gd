extends Node
## 第 25c 棒专项自检：183 张双人怪诞/夜间探查插图 × 183 张 dispatch_duo 事件卡 × 双人在船加权 × 冻结/字库零漂移。

const DUO_DIR: String = "res://assets/sprites/events/dispatch_duo"
const FROZEN_SHA: Dictionary = {
	"core/flood_system.gd": "290c23ad8d56bd46c868f5c757db3922c178138a83bfdd1a3b8eda1bc1b647ec",
	"core/crew_traits.gd": "f800d9c9e1ae8f6296bd0dd8b0fbc1e8250e0493538dd654e706a96218b94810",
	"entities/hazards/hazard_manager.gd": "4dafa6b38bd7483f44b63cb366418f131189ac39220349134d7e82b770b623da",
	"core/scrap_economy.gd": "9952209c321aef44259e843243ef220bf67a757bc1c20322d4631103376df97a",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "04b431aad36c1bc7956e0d23f4935df4de8eecf619583769c9cc6c7bb5df1e98",
	"core/artwork_spatial_rules.gd": "24494f16de7abcf6d50c398d01ab2ec5ffab6690eeae62c691cf6b400f39875c",
	"data/artworks/artwork_cards.json": "e84bca3eb7fb31899d1f8e7af5b5c32c8c7be33af9d521a1bedcf19181059fcb",
	"data/artworks/artwork_spatial_rules.json": "c45d1470ab72719677dac6c07f6be7841d53a069400f915828084baabc9c4d6f",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}
const FONT_SHA: Dictionary = {
	"touhouark_kai_medium.ttf": "a0bcca945b6303c15ebf448499692642ecb8fec92b993eb923662bdd1904e8fc",
	"touhouark_serif_regular.otf": "8fed10e29a8550ba3911d2037c3378e807531417b2b5c34805dd473cef596d8b",
	"touhouark_serif_semibold.otf": "85d64139053788600e06e8fb9e6138e42c970c1b0c3440b029835a2d7da7c94e",
	"touhouark_serif_bold.otf": "35ed48a1bf37bb7c99890e48a51bf03d02f4bc27130eb33b1aaf917f8d55fb29",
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
	var files: Array[String] = []
	EventModal._collect_image_files_recursive(DUO_DIR, "", files)
	var art_ok := true
	var paths := {}
	for rel in files:
		var full := DUO_DIR + "/" + rel
		var key := rel.get_file().get_basename()
		if rel.get_extension().to_lower() not in ["png", "webp"] or paths.has(key):
			art_ok = false
		paths[key] = full
		if not FileAccess.file_exists(full + ".import") or not (ResourceLoader.load(full) is Texture2D):
			printerr("Invalid texture: ", full)
			art_ok = false
	_check("183 张探查 PNG/WebP 递归加载", art_ok and paths.size() == 183)
	var roster := CrewCardRegistry.new()
	_check("船员表加载", roster.load_from_file())

	# 2. art_manifest sprites=163 且 event_illustrations=301
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	_check("art_manifest.json sprites=247 且 event_illustrations=658",
		(manifest.get("sprites", {}) as Dictionary).size() == 247
		and (manifest.get("event_illustrations", {}) as Dictionary).size() == 658)

	# 3. 183 张双人探查卡全部加载、无重名、不泄漏进 day_start / salvage
	var ev_reg := EventCardRegistry.new()
	ev_reg.load_from_file()
	var duo_cards: Array[Dictionary] = ev_reg.get_cards_by_pool(&"dispatch_duo")
	var modal := EventModal.new()
	add_child(modal)
	modal.setup()
	var seen_keys := {}
	var cards_ok := duo_cards.size() == 183 and ev_reg.get_last_load_errors().is_empty()
	for card: Dictionary in duo_cards:
		var ikey := str(card.get("illustration_key", ""))
		var ipath := modal.get_illustration_path(ikey)
		if ikey == "" or seen_keys.has(ikey) or ipath == "" or not ResourceLoader.exists(ipath):
			printerr("DUO CARD ERROR: ", card.get("id", ""), " key=", ikey, " path=", ipath)
			cards_ok = false
		seen_keys[ikey] = true
		var dci: Array = card.get("dispatch_crew_ids", []) as Array
		if dci.size() < 2 or paths.get(ikey) != ipath:
			cards_ok = false
		var members := {}
		for member in dci:
			if members.has(member) or roster.get_card(StringName(member)).is_empty():
				cards_ok = false
			members[member] = true
	var leaked_day_start := false
	for pool_name: StringName in [&"day_start", &"salvage"]:
		for card: Dictionary in ev_reg.get_cards_by_pool(pool_name):
			if not (card.get("dispatch_crew_ids", []) as Array).is_empty():
				leaked_day_start = true
	_check("183 张双人探查卡全部加载、无重名、插图有效且未泄漏进 day_start/salvage", cards_ok and not leaked_day_start)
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
	_check("4 套字库（2839 码点）对全部 183 张双人探查文案 FontFile.has_char 零缺字", font_ok)

	print("BATON25C SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
