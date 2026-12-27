extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 11 棒专项自检：名作池 48 -> 99 扩容（+51 新增，97 基础 + 2 隐藏差分）、
## 51 条拍板标题逐字核验、3 幅重绘换图贴图加载、长标题排版防爆与图鉴全量渲染。

const ArtworkCardRegistryScript = preload("res://core/artwork_card_registry.gd")
const ArtGalleryStoreScript = preload("res://core/art_gallery_store.gd")
const ArtworkGalleryViewScript = preload("res://scenes/artwork_gallery_view.gd")
const ArtworkDetailViewScript = preload("res://scenes/artwork_detail_view.gd")

const NEW_CLASSICAL_IDS: Array[String] = [
	"art_three_musicians_egypt",
	"art_court_of_gayumars",
	"art_fine_wind_clear_morning",
	"art_madonna_and_donors_ethiopia",
	"art_nighthawks",
	"art_ophelia",
	"art_las_meninas",
	"art_angler_on_a_wintry_lake",
	"art_they_did_not_expect_him",
	"art_woman_with_a_parasol",
	"art_portrait_of_an_unknown_woman",
	"art_emperor_justinian_mosaic",
	"art_empress_theodora_mosaic",
	"art_hyakki_yagyo_emaki",
	"art_codex_zouche_nuttall",
	"art_jahangir_embracing_shah_abbas",
	"art_lovers_under_umbrella_snow",
	"art_wanderer_above_the_sea_of_fog",
	"art_malat_courtly_romance",
]

const NEW_FILM_IDS: Array[String] = [
	"art_dances_with_wolves",
	"art_ice_age",
	"art_kung_fu_hustle",
	"art_city_hunter",
	"art_modern_times",
	"art_the_godfather",
	"art_ghosts_before_breakfast",
	"art_bleach",
	"art_one_piece",
	"art_naruto",
	"art_getting_home",
	"art_the_dark_knight",
	"art_batman_the_killing_joke",
	"art_the_usual_suspects",
	"art_the_painted_veil",
]

const NEW_VIDEO_IDS: Array[String] = [
	"art_minecraft",
	"art_skyrim",
	"art_assassins_creed",
	"art_dragon_quest",
	"art_counter_strike_16",
	"art_pac_man",
	"art_zelda_ocarina_of_time",
	"art_the_legend_of_zelda",
	"art_ori_and_the_blind_forest",
	"art_silent_hill_2",
	"art_king_of_fighters_98",
	"art_civilization",
	"art_shadow_of_the_colossus",
	"art_dead_space",
	"art_terraria",
	"art_bayonetta",
	"art_super_mario_odyssey",
]

const REDRAWN_EXISTING_IDS: Array[String] = [
	"art_sonic_the_hedgehog",
	"art_super_mario",
	"art_fireboy_and_watergirl",
]

const EXPECTED_NEW_TITLES: Dictionary = {
	# 艺术名作 (19)
	"art_three_musicians_egypt": "尼罗河畔日月星",
	"art_court_of_gayumars": "顺流而下？逆流而上？",
	"art_fine_wind_clear_morning": "凯风快晴",
	"art_madonna_and_donors_ethiopia": "朝圣",
	"art_nighthawks": "夜雀",
	"art_ophelia": "流雏",
	"art_las_meninas": "恶魔之馆的掌上明珠",
	"art_angler_on_a_wintry_lake": "三途川渔夫",
	"art_they_did_not_expect_him": "是你？是你！",
	"art_woman_with_a_parasol": "撑阳伞的兔子",
	"art_portrait_of_an_unknown_woman": "龙宫女郎",
	"art_emperor_justinian_mosaic": "圣白莲及其随从",
	"art_empress_theodora_mosaic": "丰聪耳神子及其随从",
	"art_hyakki_yagyo_emaki": "付丧神夜行",
	"art_codex_zouche_nuttall": "渡",
	"art_jahangir_embracing_shah_abbas": "牢不可破的同盟",
	"art_lovers_under_umbrella_snow": "茄伞",
	"art_wanderer_above_the_sea_of_fog": "玄云海之上",
	"art_malat_courtly_romance": "感情丰富的面具",
	# 影视漫画 (15)
	"art_dances_with_wolves": "双袜与四足",
	"art_ice_age": "Cirno Times",
	"art_kung_fu_hustle": "博丽的女房东",
	"art_city_hunter": "城市猎人",
	"art_modern_times": "流水线",
	"art_the_godfather": "话事人",
	"art_ghosts_before_breakfast": "瞧！她先出去了",
	"art_bleach": "死神与境界",
	"art_one_piece": "永恒的友谊",
	"art_naruto": "贤者岩",
	"art_getting_home": "蜡炬成灰",
	"art_the_dark_knight": "bat and joker",
	"art_batman_the_killing_joke": "不致命玩笑",
	"art_the_usual_suspects": "异变的嫌疑犯们",
	"art_the_painted_veil": "慈悲",
	# 电子游戏 (17)
	"art_minecraft": "第一夜",
	"art_skyrim": "嘿，你醒了",
	"art_assassins_creed": "即使没有伊述血统…",
	"art_dragon_quest": "The first war",
	"art_counter_strike_16": "中门对狙！",
	"art_pac_man": "朋友？好吃！",
	"art_zelda_ocarina_of_time": "奏响3“笛”时代",
	"art_the_legend_of_zelda": "It's dangerous to go alone! Take this.",
	"art_ori_and_the_blind_forest": "精灵与萤火意志",
	"art_silent_hill_2": "您还没死？",
	"art_king_of_fighters_98": "这把父子局",
	"art_civilization": "野蛮与“核”平（仅限游戏）",
	"art_shadow_of_the_colossus": "小碗与巨鞋",
	"art_dead_space": "第一工程师",
	"art_terraria": "寻宝",
	"art_bayonetta": "现在是魔女时间",
	"art_super_mario_odyssey": "传承至今的祭典",
}

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	call_deferred("_run_all")


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("  PASS %s" % label)
	else:
		_failed += 1
		print("  FAIL %s%s" % [label, "" if detail.is_empty() else " | " + detail])


func _run_all() -> void:
	print("=== Baton 11 Artworks Expansion SelfCheck ===")
	_test_registry_and_51_new_cards()
	await _test_gallery_full_99_render()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_registry_and_51_new_cards() -> void:
	var reg = ArtworkCardRegistryScript.new()
	var loaded: bool = reg.load_from_file()
	_check(loaded and reg.get_validation_errors().is_empty(), "registry loads 99 cards with 0 validation errors", str(reg.get_validation_errors()))
	# 25d 授权同步：合入 25b 后共 133 张启用名作（130 基础 + 2 隐藏差分 + 1 全收集典藏）。
	_check(reg.get_card_count() == Baseline.count("artworks") and reg.get_enabled_ids().size() == Baseline.count("artworks"), "total 133 enabled artworks", "count=%d enabled=%d" % [reg.get_card_count(), reg.get_enabled_ids().size()])
	_check(reg.get_base_cards().size() == Baseline.count("base_artworks"), "base gallery denominator is 130 (133 minus 2 hidden variants and 1 completion reward)", "base=%d" % reg.get_base_cards().size())

	var all_ids: Array[StringName] = reg.get_all_ids()
	var seen: Dictionary = {}
	var unique_ok: bool = true
	for cid: StringName in all_ids:
		if seen.has(cid):
			unique_ok = false
		seen[cid] = true
	_check(unique_ok and seen.size() == Baseline.count("artworks"), "all 133 artwork IDs are unique")

	# Verify exact 51 new IDs and category counts
	_check(NEW_CLASSICAL_IDS.size() == 19 and NEW_FILM_IDS.size() == 15 and NEW_VIDEO_IDS.size() == 17 and EXPECTED_NEW_TITLES.size() == 51, "new inventory split is 19 + 15 + 17 = 51")
	var expected_new_cat: Dictionary = {}
	for sid: String in NEW_CLASSICAL_IDS:
		expected_new_cat[StringName(sid)] = "classical_art"
	for sid: String in NEW_FILM_IDS:
		expected_new_cat[StringName(sid)] = "film_tv"
	for sid: String in NEW_VIDEO_IDS:
		expected_new_cat[StringName(sid)] = "video_game"

	var new_present_ok: bool = true
	var new_titles_ok: bool = true
	var new_textures_ok: bool = true
	var bad_titles: Array[String] = []
	var bad_textures: Array[String] = []
	for nid_var: Variant in expected_new_cat.keys():
		var nid: StringName = nid_var as StringName
		if not reg.has_card(nid):
			new_present_ok = false
			continue
		var card: Dictionary = reg.get_card(nid)
		if str(card.get("category", "")) != str(expected_new_cat[nid]):
			new_present_ok = false
		var expected_title: String = str(EXPECTED_NEW_TITLES.get(String(nid), ""))
		var actual_title: String = str(card.get("title", ""))
		if actual_title != expected_title:
			new_titles_ok = false
			bad_titles.append("%s: got='%s' want='%s'" % [String(nid), actual_title, expected_title])
		var img_path: String = str(card.get("image", ""))
		var expected_path: String = "res://assets/artworks/%s.webp" % String(nid)
		if img_path != expected_path or not (FileAccess.file_exists(img_path) or ResourceLoader.exists(img_path)):
			new_textures_ok = false
			bad_textures.append(String(nid))
			continue
		var tex: Resource = load(img_path)
		if not (tex is Texture2D) or (tex as Texture2D).get_width() <= 0 or (tex as Texture2D).get_height() <= 0:
			new_textures_ok = false
			bad_textures.append(String(nid))
	_check(new_present_ok, "all 51 new artwork IDs exist with exact category bindings")
	_check(new_titles_ok, "all 51 new artwork titles match finalized spec verbatim", str(bad_titles))
	_check(new_textures_ok, "all 51 new .webp textures load cleanly with positive dimensions", str(bad_textures))

	# Verify 3 redrawn existing artworks load cleanly and existing GTAV card remains intact
	var redrawn_ok: bool = true
	var bad_redrawn: Array[String] = []
	for rid_str: String in REDRAWN_EXISTING_IDS:
		var rid: StringName = StringName(rid_str)
		if not reg.has_card(rid):
			redrawn_ok = false
			bad_redrawn.append(rid_str)
			continue
		var img_path: String = str(reg.get_card(rid).get("image", ""))
		var tex: Resource = load(img_path)
		if not (tex is Texture2D) or (tex as Texture2D).get_width() <= 0 or (tex as Texture2D).get_height() <= 0:
			redrawn_ok = false
			bad_redrawn.append(rid_str)
	_check(redrawn_ok, "3 redrawn existing artworks (Sonic / Mario / Fireboy&Watergirl) load cleanly", str(bad_redrawn))
	_check(reg.has_card(&"art_grand_theft_auto_v") and str(reg.get_card(&"art_grand_theft_auto_v").get("title", "")) == "GTFⅢ",
		"existing GTAV card remains intact as GTFⅢ without duplicate")

	# Verify boundary disambiguation pairs remain distinct
	var boundary_ok: bool = reg.has_card(&"art_super_mario") and reg.has_card(&"art_super_mario_odyssey") \
		and reg.has_card(&"art_the_legend_of_zelda") and reg.has_card(&"art_zelda_ocarina_of_time") \
		and reg.has_card(&"art_sonic_the_hedgehog") and reg.has_card(&"art_sonic_adventure_2") \
		and reg.has_card(&"art_grand_theft_auto_v")
	_check(boundary_ok, "boundary items (Mario/Odyssey, Zelda/Ocarina, Sonic 1/SA2, GTAV) all distinct and present")

	# Verify all 99 cards fields, modifiers, and category labels
	var allowed_stats: Dictionary = ArtworkCardRegistryScript.ALLOWED_TARGET_STATS
	var fields_ok: bool = true
	var mods_ok: bool = true
	var labels_ok: bool = true
	var valid_labels := {"艺术名作": true, "影视漫画": true, "电子游戏": true}
	var bad_field_ids: Array[String] = []
	var bad_mod_ids: Array[String] = []
	for cid: StringName in all_ids:
		var card: Dictionary = reg.get_card(cid)
		var title: String = str(card.get("title", "")).strip_edges()
		if title.is_empty() or title.begins_with("《") or title.ends_with("》") \
			or str(card.get("epigraph", "")).strip_edges().is_empty() \
			or str(card.get("origin_title", "")).strip_edges().is_empty() \
			or str(card.get("origin_creator", "")).strip_edges().is_empty() \
			or str(card.get("origin_year", "")).strip_edges().is_empty() \
			or str(card.get("origin_country", "")).strip_edges().is_empty() \
			or str(card.get("origin_note", "")).strip_edges().is_empty():
			fields_ok = false
			bad_field_ids.append(String(cid))
		var disp: String = ArtworkDetailViewScript.category_display_name(str(card.get("category", "")))
		if not valid_labels.has(disp):
			labels_ok = false
		var mods: Array = card.get("modifiers", []) as Array
		if mods.is_empty():
			mods_ok = false
			bad_mod_ids.append(String(cid))
		for mod_var: Variant in mods:
			var mod: Dictionary = mod_var as Dictionary
			var target: String = str(mod.get("target", ""))
			var stat_key: String = str(mod.get("stat_key", ""))
			if not allowed_stats.has(target) or not (allowed_stats[target] as Array).has(stat_key):
				mods_ok = false
				bad_mod_ids.append("%s:%s.%s" % [String(cid), target, stat_key])
	_check(fields_ok, "all 99 cards have complete title/epigraph/origin_* fields without outer 《》", str(bad_field_ids))
	_check(mods_ok, "all 99 cards modifiers strictly within ALLOWED_TARGET_STATS", str(bad_mod_ids))
	_check(labels_ok, "all 99 cards map to 3 renamed category labels (艺术名作/影视漫画/电子游戏)")


func _test_gallery_full_99_render() -> void:
	var reg = ArtworkCardRegistryScript.new()
	reg.load_from_file()
	var tmp_path: String = "user://_tmp_baton11_gallery_99.json"
	var store = ArtGalleryStoreScript.new(tmp_path)
	for cid: StringName in reg.get_all_ids():
		store.unlock(String(cid))
	var root := Control.new()
	root.size = Vector2(1280, 720)
	add_child(root)
	var view = ArtworkGalleryViewScript.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.setup(reg, store)
	view.open()
	await get_tree().process_frame
	await get_tree().process_frame
	# 25d 授权同步：130 基础 + 2 隐藏差分（《闭馆之后》在荣誉展位单独展示）。
	_check(view.is_open() and view.get_grid_item_count() == Baseline.count("base_artworks") + 2 \
		and view.get_unlocked_count() == Baseline.count("base_artworks") and view.get_hidden_unlocked_count() == 2 \
		and view.get_progress_text() == ("已解锁 %d / %d（含隐藏彩蛋 +2）" % [Baseline.count("base_artworks"), Baseline.count("base_artworks")]),
		"gallery renders all 132 unlocked cards cleanly (130 base + 2 hidden variants)",
		"items=%d text=%s" % [view.get_grid_item_count(), view.get_progress_text()])

	# Long-title layout guard checks in Gallery & Detail views (#42 Zelda & #46 Civilization)
	var zelda_item: Dictionary = view.get_grid_item(&"art_the_legend_of_zelda")
	var civ_item: Dictionary = view.get_grid_item(&"art_civilization")
	var zelda_btn: Button = zelda_item.get("button", null) as Button
	var zelda_lbl: Label = zelda_item.get("name_label", null) as Label
	var civ_lbl: Label = civ_item.get("name_label", null) as Label
	_check(zelda_btn != null and zelda_lbl != null and civ_lbl != null \
		and zelda_lbl.text == "It's dangerous to go alone! Take this." \
		and civ_lbl.text == "野蛮与“核”平（仅限游戏）" \
		and zelda_lbl.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART \
		and zelda_lbl.max_lines_visible == 3 \
		and zelda_btn.clip_contents and zelda_btn.size.y <= 152.0,
		"gallery cards render long titles (#42 Zelda / #46 Civilization) without card blowout",
		"h=%.1f" % (zelda_btn.size.y if zelda_btn != null else -1.0))

	var opened_detail: bool = view.show_detail(&"art_the_legend_of_zelda")
	await get_tree().process_frame
	var dv = view.get_detail_view()
	_check(opened_detail and dv != null and dv.get_title_text() == "It's dangerous to go alone! Take this." \
		and dv.title_label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART \
		and dv.title_label.size.x <= root.size.x,
		"detail view renders 38-char Zelda title with wrap and no horizontal overflow")

	root.queue_free()
	await get_tree().process_frame
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
