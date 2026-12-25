extends Node
## 第 25b 棒专项自检：33 张新常规名作 × 全收集隐藏彩蛋《闭馆之后》× 8 未解冻核心文件 SHA × 字库零缺字。

const NEW_REGULAR_IDS: Array[String] = [
	"art_hello_mr_tree", "art_doraemon", "art_the_400_blows", "art_saint_seiya_twelve_temples",
	"art_merry_christmas_mr_lawrence", "art_castle_in_the_sky", "art_the_truman_show",
	"art_my_own_swordsman", "art_the_legend_of_ji_gong", "art_slam_dunk", "art_phoenix_tezuka",
	"art_despicable_me", "art_five_centimeters_per_second", "art_breathless",
	"art_the_shawshank_redemption", "art_kikujiro", "art_the_intouchables", "art_blade_runner",
	"art_scent_of_a_woman", "art_arzach", "art_asterix", "art_waterloo_bridge", "art_dragon_ball",
	"art_angry_birds", "art_mount_and_blade_warband",
	"art_nude_descending_a_staircase", "art_the_seasons_summer_mucha", "art_the_gleaners",
	"art_the_dream_rousseau", "art_immortal_in_splashed_ink", "art_broadway_boogie_woogie",
	"art_number_31_pollock", "art_bacchus_caravaggio",
]

const EASTER_EGG_ID: StringName = &"art_after_closing"

const UNTOUCHED_FROZEN_SHA: Dictionary = {
	"core/flood_system.gd": "84c58bbd45739798ce8caa44fec7f97d5b008cff0c378aeedc528d143e3dde65",
	"core/crew_traits.gd": "4a0b3884a6a38a2557e70b4db25cda2888ccb769c18e18531d053422e064b7a9",
	"entities/hazards/hazard_manager.gd": "e3dfb313746afa5e313e13eec0e1af926b9b67d2c18f839e99ace81d23906c00",
	"core/scrap_economy.gd": "3a7589ca318331ad90ee539a886975e065ef0017ead3aed8c1b166f5d7b99fd8",
	"core/artwork_modifier_bridge.gd": "9cb8696d85988a163b23353a2aef587dd7dc5651feec1e82e1809916783fe3c2",
	"core/artwork_spatial_rules.gd": "bd389f8aac36871b093292baa56de955855d65852a808f23f6563ed78033811b",
	"data/artworks/artwork_spatial_rules.json": "b660109e48821b8d3d65ec5d51b7b640edd776040876af0a22848bf1e08ccc0b",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}

const FONT_PATHS: Array[String] = [
	"res://assets/fonts/touhouark_kai_medium.ttf",
	"res://assets/fonts/touhouark_serif_regular.otf",
	"res://assets/fonts/touhouark_serif_semibold.otf",
	"res://assets/fonts/touhouark_serif_bold.otf",
]

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton25b timeout")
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
	var reg := ArtworkCardRegistry.new()
	var loaded := reg.load_from_file()
	_check("注册表加载成功且零校验错误（133 卡 / 130 基础 / 2 差分 / 1 典藏彩蛋）",
		loaded and reg.get_validation_errors().is_empty()
		and reg.get_card_count() == 133
		and reg.get_base_cards().size() == 130
		and reg.get_hidden_completion_reward_ids() == [EASTER_EGG_ID])

	# 1. 34 张新增 WebP 存在、有 .import 且 ResourceLoader 可加载
	var img_ok := true
	var check_ids: Array[String] = NEW_REGULAR_IDS.duplicate()
	check_ids.append(String(EASTER_EGG_ID))
	for aid: String in check_ids:
		var path := "res://assets/artworks/%s.webp" % aid
		var has_imp := FileAccess.file_exists(path + ".import")
		var tex: Texture2D = ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path) else null
		if not has_imp or tex == null:
			printerr("ARTWORK ASSET ERROR: ", path, " import=", has_imp, " tex=", tex != null)
			img_ok = false
	_check("33 张新常规名作 + 《闭馆之后》共 34 张 .webp 存在、有 .import 且可加载", img_ok)

	# 2. 打捞候选池包含 33 张新常规名作，严禁包含《闭馆之后》
	var sys := ArtworkSystem.new()
	var tmp_path := "user://tmp_baton25b_gallery_%d.json" % Time.get_ticks_usec()
	var store := ArtGalleryStore.new(tmp_path)
	sys.setup(reg, store, null, null, null, 20261225)
	var rem: Array[StringName] = sys.get_remaining_ids()
	var pool_ok := rem.size() == 130 and not rem.has(EASTER_EGG_ID)
	for aid: String in NEW_REGULAR_IDS:
		if not rem.has(StringName(aid)):
			pool_ok = false
	_check("打捞池包含全部 130 张常规名作（含 33 张新增），严禁包含《闭馆之后》", pool_ok)

	# 3. 未全收集前分母为 130 且《闭馆之后》完全隐藏；全收集后自动解锁、持久化、幂等且展示荣誉展位
	var gv := ArtworkGalleryView.new()
	add_child(gv)
	gv.setup(reg, store)
	gv.open()
	var hidden_before := (not store.is_unlocked(String(EASTER_EGG_ID))) \
		and gv.get_total_count() == 130 \
		and gv.get_grid_item_count() == 130 \
		and not gv.is_completion_banner_visible()
	_check("未全收集前分母为 130，无《闭馆之后》占位或荣誉展位（零剧透）", hidden_before)

	# 逐一解锁全部 130 张常规基础名作
	for cid_var: Variant in reg.get_base_cards():
		store.unlock(String(cid_var))
	var first_unlock := store.evaluate_completion_reward(reg)
	var second_unlock := store.evaluate_completion_reward(reg)
	var pending := store.consume_pending_completion_rewards()
	var pending_after := store.consume_pending_completion_rewards()

	# 持久化回读校验
	var store_reload := ArtGalleryStore.new(tmp_path)
	store_reload.load_store()

	gv.refresh()
	var after_ok := first_unlock == [EASTER_EGG_ID] \
		and second_unlock.is_empty() \
		and pending == [EASTER_EGG_ID] \
		and pending_after.is_empty() \
		and store_reload.is_unlocked(String(EASTER_EGG_ID)) \
		and gv.is_completion_banner_visible()
	_check("全收集后自动解锁《闭馆之后》、可持久化、重复触发幂等且画廊展示荣誉展位", after_ok)
	gv.queue_free()
	DirAccess.remove_absolute(tmp_path)
	DirAccess.remove_absolute(tmp_path + ".bak")
	DirAccess.remove_absolute(tmp_path + ".tmp")

	# 4. 8 个未解冻核心文件 SHA 零漂移 & art_manifest sprites=163
	var sha_ok := true
	for rel: String in UNTOUCHED_FROZEN_SHA.keys():
		var actual := FileAccess.get_sha256("res://" + rel)
		if actual != str(UNTOUCHED_FROZEN_SHA[rel]):
			printerr("FROZEN SHA MISMATCH: ", rel, " got=", actual)
			sha_ok = false
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	_check("8 个未解冻核心文件 SHA256 零漂移且 art_manifest sprites 保持 163",
		sha_ok and (manifest.get("sprites", {}) as Dictionary).size() == 163)

	# 5. 4 套字库对全部 artwork_cards.json 汉字零缺字
	var art_text := FileAccess.get_file_as_string("res://data/artworks/artwork_cards.json")
	var font_ok := true
	for fp: String in FONT_PATHS:
		var ff := load(fp) as FontFile
		if ff == null:
			printerr("FONT LOAD FAIL: ", fp)
			font_ok = false
			continue
		for i: int in range(art_text.length()):
			var cp: int = art_text.unicode_at(i)
			if cp > 0x7F and not ff.has_char(cp):
				printerr("FONT MISSING: ", fp, " ch=", char(cp), " U+%04X" % cp)
				font_ok = false
				break
	_check("4 套子集字库对全部 133 张名作文案 FontFile.has_char 零缺字", font_ok)

	print("BATON25B SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
