extends Node
## Baton 30B 专项自检：
## 1) 33 幅末批名作正式定名 + art_city_hunter 1993 港片版考据 + 3 幅受保护名作原样；
## 2) 15 字长标题「一分钟的和好抵得上一辈子的友谊」在 1280×720 图鉴/详情/弹窗无越界裁切；
## 3) 琪露诺 1×1 凝霜冰柜复活、双路线可见且互相永久锁定、双向觉醒进化、旧档双实体/仅余锁安全兼容；
## 4) salvage_big_fat_fish 权重为 10；全仓事件 effect_hint 零残留「灵玉」；2 处门槛提示补全；
## 5) 13 张早期单人日常视角中性化；SaveManager.SCHEMA_VERSION == 1。

const Baseline = preload("res://tests/baseline_helper.gd")
const SANDBOX = preload("res://scenes/m2_sandbox.tscn")
const SAVE = preload("res://core/save_manager.gd")

const EXPECTED_TITLES: Dictionary = {
	"art_hello_mr_tree": "树",
	"art_asterix": "最后一个幻想者的村庄",
	"art_arzach": "翱翔天空",
	"art_the_truman_show": "现实的世界",
	"art_the_intouchables": "唾手可得",
	"art_doraemon": "从遥远的地方来",
	"art_slam_dunk": "一分钟的和好抵得上一辈子的友谊",
	"art_waterloo_bridge": "意料之外的重逢与别离",
	"art_the_legend_of_ji_gong": "酒肉穿肠过",
	"art_phoenix_tezuka": "生命",
	"art_breathless": "同行交流",
	"art_kikujiro": "忘不了的那个夏天",
	"art_dragon_ball": "经典",
	"art_five_centimeters_per_second": "隔",
	"art_despicable_me": "三妖精的新家",
	"art_merry_christmas_mr_lawrence": "圣诞快乐，灵梦小姐",
	"art_saint_seiya_twelve_temples": "黄金十二宫",
	"art_the_400_blows": "妖怪与浪潮",
	"art_castle_in_the_sky": "幻想乡的一角",
	"art_scent_of_a_woman": "一步之遥",
	"art_my_own_swordsman": "鲵吞客栈",
	"art_the_shawshank_redemption": "紫苑的救赎",
	"art_blade_runner": "绝不会忘记",
	"art_broadway_boogie_woogie": "幻想乡的爵士乐",
	"art_number_31_pollock": "第514号",
	"art_bacchus_caravaggio": "酒仙",
	"art_the_dream_rousseau": "梦",
	"art_immortal_in_splashed_ink": "泼墨鬼王",
	"art_the_gleaners": "秋收",
	"art_the_seasons_summer_mucha": "四季的花之领主·夏",
	"art_nude_descending_a_staircase": "下楼梯的天邪鬼",
	"art_angry_birds": "愤怒的夜雀",
	"art_mount_and_blade_warband": "中世纪的乡村教师",
}

const LONG_ART_ID := &"art_slam_dunk"
const LONG_TITLE := "一分钟的和好抵得上一辈子的友谊"
const FREEZER := &"frost_freezer_1x1"
const ICEMAKER := &"cirno_fumo_icemaker_2x4"

var _passed: int = 0
var _failed: int = 0
var _tmp_paths: Array[String] = []
var _serial: int = 0


func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton30b timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _cleanup_tmp() -> void:
	for p: String in _tmp_paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", msg)


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	_check(SAVE.SCHEMA_VERSION == 1, "SaveManager.SCHEMA_VERSION stays 1")
	_test_artworks_metadata()
	await _test_long_title_ui_1280x720()
	await _test_cirno_dual_routes_and_compat()
	_test_events_and_wording()
	_cleanup_tmp()
	print("BATON30B SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_artworks_metadata() -> void:
	var reg := ArtworkCardRegistry.new()
	_check(reg.load_from_file(), "artwork registry loads cleanly")
	_check(reg.get_all_ids().size() == Baseline.count("artworks"), "artwork total matches baseline")
	for cid_str: String in EXPECTED_TITLES.keys():
		var card: Dictionary = reg.get_card(StringName(cid_str))
		_check(not card.is_empty(), "artwork exists: " + cid_str)
		_check(str(card.get("title", "")) == str(EXPECTED_TITLES[cid_str]),
			"title matches for %s: got=%s" % [cid_str, str(card.get("title", ""))])

	var city: Dictionary = reg.get_card(&"art_city_hunter")
	_check(str(city.get("title", "")) == "城市猎人", "city hunter title updated")
	_check(str(city.get("origin_title", "")) == "《城市猎人》", "city hunter origin_title")
	_check(str(city.get("origin_creator", "")) == "王晶 / 成龙（改编自北条司同名漫画）", "city hunter origin_creator")
	_check(str(city.get("origin_year", "")) == "1993年", "city hunter origin_year")
	_check(str(city.get("origin_country", "")) == "中国香港", "city hunter origin_country")
	var note: String = str(city.get("origin_note", ""))
	_check(note.contains("王晶") and note.contains("成龙") and note.contains("游轮"), "city hunter origin_note references 1993 HK film")
	_check(not str(city.get("epigraph", "")).contains("写下暗号"), "city hunter epigraph updated away from manga cipher")
	_check(str(city.get("image", "")) == "res://assets/artworks/art_city_hunter.webp", "city hunter image preserved")

	_check(str(reg.get_card(&"art_grand_theft_auto_v").get("title", "")) == "GTFⅢ", "protected GTFⅢ intact")
	_check(str(reg.get_card(&"art_ori_and_the_blind_forest").get("title", "")) == "精灵与萤火意志", "protected Ori intact")
	_check(str(reg.get_card(&"art_after_closing").get("title", "")) == "闭馆之后", "protected After Closing intact")


func _test_long_title_ui_1280x720() -> void:
	var reg := ArtworkCardRegistry.new()
	reg.load_from_file()
	var store_path := OS.get_temp_dir().path_join("baton30b_gallery_%d.json" % OS.get_process_id())
	var store := ArtGalleryStore.new(store_path)
	store.unlock(String(LONG_ART_ID))

	var svp := SubViewport.new()
	svp.size = Vector2i(1280, 720)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(svp)

	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svp.add_child(host)

	var modal := ArtworkModal.new()
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(modal)
	modal.setup(reg, store, null, null)

	# 1) 图鉴网格
	_check(modal.open_gallery(), "gallery modal opens")
	await get_tree().process_frame
	await get_tree().process_frame
	var gview: ArtworkGalleryView = modal.get_gallery_view()
	var item: Dictionary = gview.get_grid_item(LONG_ART_ID)
	_check(not item.is_empty(), "long title card rendered in gallery grid")
	if not item.is_empty():
		var btn: Button = item["button"] as Button
		var lbl: Label = item["name_label"] as Label
		_check(lbl.text == LONG_TITLE, "gallery grid label text exact")
		var btn_rect: Rect2 = btn.get_global_rect()
		var lbl_rect: Rect2 = lbl.get_global_rect()
		print("LAYOUT grid title=", lbl_rect, " btn=", btn_rect, " lines=", lbl.get_line_count(), "/", lbl.get_visible_line_count())
		_check(lbl_rect.position.x >= btn_rect.position.x - 1.0 and lbl_rect.end.x <= btn_rect.end.x + 1.0,
			"gallery grid title fits horizontally (lbl=%s btn=%s)" % [lbl_rect, btn_rect])
		_check(lbl_rect.position.y >= btn_rect.position.y - 1.0 and lbl_rect.end.y <= btn_rect.end.y + 1.0,
			"gallery grid title fits vertically (lbl=%s btn=%s)" % [lbl_rect, btn_rect])
		_check(lbl.get_visible_line_count() >= lbl.get_line_count(),
			"gallery grid title not truncated (vis=%d total=%d)" % [lbl.get_visible_line_count(), lbl.get_line_count()])

	# 2) 名作详情页
	_check(gview.show_detail(LONG_ART_ID), "gallery detail opens for long title")
	await get_tree().process_frame
	await get_tree().process_frame
	var dview: ArtworkDetailView = gview.get_detail_view()
	var d_lbl: Label = dview.title_label
	var d_panel: Rect2 = dview.info_panel.get_global_rect()
	var d_rect: Rect2 = d_lbl.get_global_rect()
	print("LAYOUT detail title=", d_rect, " panel=", d_panel, " lines=", d_lbl.get_line_count(), "/", d_lbl.get_visible_line_count())
	_check(d_lbl.text == LONG_TITLE, "detail view title text exact")
	_check(d_rect.end.x <= d_panel.end.x + 1.0 and d_rect.position.x >= d_panel.position.x - 1.0,
		"detail view title fits horizontally (lbl=%s panel=%s)" % [d_rect, d_panel])
	_check(d_rect.end.y <= 720.0 + 1.0, "detail view title fits inside 720p viewport (lbl=%s)" % [d_rect])
	_check(d_lbl.get_visible_line_count() >= d_lbl.get_line_count(),
		"detail view title not truncated")

	# 3) 获得弹窗 (WONDER)
	_check(modal.open_wonder(LONG_ART_ID), "wonder modal opens for long title")
	await get_tree().process_frame
	await get_tree().process_frame
	var wview: ArtworkDetailView = modal.get_wonder_detail()
	var w_lbl: Label = wview.title_label
	var w_panel: Rect2 = wview.info_panel.get_global_rect()
	var w_rect: Rect2 = w_lbl.get_global_rect()
	print("LAYOUT wonder title=", w_rect, " panel=", w_panel, " lines=", w_lbl.get_line_count(), "/", w_lbl.get_visible_line_count())
	_check(w_lbl.text == LONG_TITLE, "wonder modal title text exact")
	_check(w_rect.end.x <= w_panel.end.x + 1.0 and w_rect.position.x >= w_panel.position.x - 1.0,
		"wonder modal title fits horizontally (lbl=%s panel=%s)" % [w_rect, w_panel])
	_check(w_rect.end.y <= 720.0 + 1.0, "wonder modal title fits inside 720p viewport (lbl=%s)" % [w_rect])
	_check(w_lbl.get_visible_line_count() >= w_lbl.get_line_count(),
		"wonder modal title not truncated")

	svp.free()
	if FileAccess.file_exists(store_path):
		DirAccess.remove_absolute(store_path)


func _spawn_game(seed_val: int) -> Node:
	var game := SANDBOX.instantiate()
	var base: String = OS.get_temp_dir().path_join("touhouark_baton30b_%d_%d" % [OS.get_process_id(), _serial])
	_serial += 1
	_tmp_paths.append(base + ".json")
	_tmp_paths.append(base + "_gallery.json")
	game.formal_save_path = base + ".json"
	game.artwork_gallery_path = base + "_gallery.json"
	game.launch_seed = seed_val
	game.show_navigation = false
	add_child(game)
	return game


func _test_cirno_dual_routes_and_compat() -> void:
	# 路线 A：建凝霜冰柜 → 触发觉醒并永久锁定 BAKA 制冷器
	var game := _spawn_game(3001)
	await get_tree().process_frame
	var ctl: BuildController = game.get("_controller") as BuildController
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var grid: GridModel = game.get("_grid") as GridModel
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	econ.add_scrap(500, ScrapEconomy.REASON_EVENT)
	econ.add_spirit_jade(20, ScrapEconomy.REASON_EVENT)
	crew.unlock_all_slots()
	_check(crew.recruit_companion(&"cirno"), "cirno recruited for dual route test")
	hud.set_build_tab("special")
	var freezer: BlockDefinition = ctl.definition_for(FREEZER)
	var icemaker: BlockDefinition = ctl.definition_for(ICEMAKER)
	_check(freezer != null and not freezer.hide_from_build_bar, "frost_freezer_1x1 is visible")
	_check(icemaker != null and not icemaker.hide_from_build_bar, "cirno_fumo_icemaker_2x4 is visible")
	_check(hud.get_special_furniture_button(FREEZER) != null, "freezer button shown on build bar")
	_check(hud.get_special_furniture_button(ICEMAKER) != null, "icemaker button shown on build bar")
	_check(freezer.description.contains("互斥") and icemaker.description.contains("互斥"), "both descriptions explain mutual exclusion")

	var foot := Vector2i(6, 8)
	if grid.is_occupied(foot):
		foot = Vector2i(7, 8)
	var fresh: Dictionary = game.export_state()
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FREEZER)
	_check(ctl.place_at(foot), "place frost_freezer_1x1 succeeds")
	_check(crew.forms.available(crew, &"cirno"), "freezer triggers cirno evolution")
	_check(grid.is_exclusive_locked(icemaker), "freezer locks cirno_fumo_icemaker_2x4")
	var both_snap: Dictionary = JSON.parse_string(JSON.stringify(game.export_state()))

	# 旧档兼容 1：模拟双实体遗留旧档 → 读档不崩溃、不可继续加建任一设施
	var dual_base: Dictionary = game.export_state()
	_check(ops.apply_expand_deck(0, 3), "expand deck for legacy dual-entity simulation")
	for col: int in [3, 4, 5, 6]:
		ops.apply_build_upper_deck(1, col)
	var ice_cell := Vector2i(4, 8)
	if grid.is_occupied(ice_cell):
		ice_cell = Vector2i(3, 8)
	var ice_id_legacy: int = grid.place_occupant(
		ice_cell, icemaker.occupied_size(), icemaker.blocking, icemaker.speed_multiplier,
		ICEMAKER, icemaker.slot_layer, icemaker.traits, ops.furniture_step(icemaker))
	_check(ice_id_legacy > 0, "simulate legacy dual-entity occupant")
	var dual_save: Dictionary = JSON.parse_string(JSON.stringify(game.export_state()))
	_check(game.import_state(dual_save), "old save with both ice routes imports without crash")
	_check(grid.get_all_occupants().size() > 0 and crew.forms.available(crew, &"cirno"), "dual-entity old save keeps evolution active")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FREEZER)
	_check(not ctl.place_at(Vector2i(5, 8)), "dual-entity old save forbids building another freezer")
	ctl.select_block(ICEMAKER)
	_check(not ctl.place_at(Vector2i(4, 8)), "dual-entity old save forbids building another icemaker")
	_check(dual_base.size() > 0, "dual base snapshot captured")

	# 旧档兼容 2：仅余 frost_freezer_1x1 锁而无实体 → 可正常重建冰柜并完成觉醒
	_check(game.import_state(fresh), "reset to fresh state for orphan-lock test")
	grid.permanent_run_exclusive_locks["ice_core_specialty"] = "frost_freezer_1x1"
	var orphan_save: Dictionary = JSON.parse_string(JSON.stringify(game.export_state()))
	_check(game.import_state(orphan_save), "orphan freezer lock save imports cleanly")
	_check(not grid.is_exclusive_locked(freezer), "freezer itself is NOT locked by its own lock")
	_check(grid.is_exclusive_locked(icemaker), "icemaker remains locked by freezer lock")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FREEZER)
	_check(ctl.place_at(foot) and crew.forms.available(crew, &"cirno"), "orphan lock allows rebuilding freezer and evolving")

	# 路线 B：独立局建 BAKA 制冷器 → 触发觉醒并永久锁定凝霜冰柜
	_check(game.import_state(fresh), "reset to fresh state for reverse route test")
	_check(ops.apply_expand_deck(0, 3), "expand deck for 2x4 icemaker")
	for col: int in [3, 4, 5, 6]:
		ops.apply_build_upper_deck(1, col)
	EventBus.grid_changed.emit()
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(ICEMAKER)
	_check(ctl.place_at(Vector2i(4, 8)), "place cirno_fumo_icemaker_2x4 succeeds")
	_check(crew.forms.available(crew, &"cirno"), "icemaker triggers cirno evolution")
	_check(grid.is_exclusive_locked(freezer), "icemaker permanently locks frost_freezer_1x1")
	_check(both_snap.size() > 0, "snapshot check ok")
	game.free()


func _test_events_and_wording() -> void:
	var reg := EventCardRegistry.new()
	_check(reg.load_from_file() and reg.get_last_load_errors().is_empty(), "event registry loads cleanly")

	var fish: Dictionary = reg.get_card(&"salvage_big_fat_fish")
	_check(not fish.is_empty() and int(fish.get("weight", -1)) == 10, "salvage_big_fat_fish weight is 10")
	_check(int(fish.get("priority", -1)) == 0 and bool(fish.get("unique_per_run", false)), "salvage_big_fat_fish preserves priority/unique")

	var lingering_jade: Array[String] = []
	for card: Dictionary in reg.get_all_cards():
		var card_id_str: String = str(card.get("id", ""))
		for opt_var: Variant in card.get("options", []):
			if not (opt_var is Dictionary):
				continue
			var opt: Dictionary = opt_var as Dictionary
			if str(opt.get("effect_hint", "")).contains("灵玉"):
				lingering_jade.append("%s/%s" % [card_id_str, str(opt.get("id", ""))])
	_check(lingering_jade.is_empty(), "zero lingering 灵玉 in effect_hint: %s" % [lingering_jade])

	var steamraft: Dictionary = reg.get_card(&"enc_duo_cirno_okuu_steamraft")
	var steam_hint := ""
	for opt_var: Variant in steamraft.get("options", []):
		if opt_var is Dictionary and str((opt_var as Dictionary).get("id", "")) == "opt_1":
			steam_hint = str((opt_var as Dictionary).get("effect_hint", ""))
	_check(steam_hint.begins_with("[需持有废料 >= 10]"), "steamraft opt_1 threshold hint updated: " + steam_hint)

	var bell: Dictionary = reg.get_card(&"salvage_myouren_bronze_bell")
	var bell_hint := ""
	for opt_var: Variant in bell.get("options", []):
		if opt_var is Dictionary and str((opt_var as Dictionary).get("id", "")) == "ring_the_bell":
			bell_hint = str((opt_var as Dictionary).get("effect_hint", ""))
	_check(bell_hint.begins_with("[需持有奉纳玉 >= 1]"), "bronze bell ring_the_bell threshold hint updated: " + bell_hint)

	# 抽查高违和旧句已清理
	var bad_phrases: Array[String] = [
		"故意激将",
		"趁她得意忘形",
		"叫醒她做一轮",
		"让魔理沙把苹果一口吞下去",
		"让琪露诺用冰把算盘珠子冻住",
		"放任她把底舱缝隙全冻上",
		"没收黄瓜当早点",
		"放任她拿零件给修补锤加装",
	]
	var check_ids: Array[String] = [
		"daily_cirno_ice_seal", "daily_reisen_eientei_med", "daily_remilia_fate_tea",
		"daily_sanae_wind_miracle", "daily_seija_reverse_mod", "daily_solo_cirno_arithmetic",
		"daily_solo_flandre_prism_lamp", "daily_solo_marisa_goodapple", "daily_solo_marisa_goodapple_b",
		"daily_solo_meiling_gate_nap", "daily_solo_tewi_lucky_haul", "day_marisa_borrowed_stash",
		"day_nitori_cucumber_overclock",
	]
	for cid: String in check_ids:
		var raw: String = JSON.stringify(reg.get_card(StringName(cid)))
		for bad: String in bad_phrases:
			_check(not raw.contains(bad), "card %s no longer contains '%s'" % [cid, bad])
