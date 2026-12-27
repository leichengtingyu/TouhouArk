extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 28B 棒专项自检：
## 1) 35 名船员 / 35 进化 / 35 专武 / 35 登船招募卡零错误加载，全员 playable_captain==true，
##    全部 JSON 显式声明 sprite_default_facing，playable_cast 保持精确 6 人；
## 2) 14 名新人 98 张 PNG + 3 张匹配老角色返修图全部存在、.import 完整且 Texture2D 可实载；
## 3) 14 名新人 D3–D8 招募日分散核验（D3×2 / D4×4 / D5×2 / D6×1 / D7×3 / D8×2）；
## 4) 全部 47 组羁绊（含新增 20 组）满编可激活，实测 tag_four_seasons / pair_half_phantom_melancholy /
##    tag_night / tag_three_fairies 修饰器生效，且满编叠层准确受 data/synergy_caps.json 钳制；
## 5) 35 人选人页 1280×720 渲染、全名无截断、紧凑悬停正常；
## 6) 4 套新子集字库（2839 码点）全仓 JSON + 生产 .gd missing==[]，10 核心冻结文件 LF SHA256 零漂移，
##    art_manifest.json 精确为 sprites=247 / event_illustrations=658 / guest_portraits=5，SCHEMA_VERSION==1。

const M2_SANDBOX_SCENE: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const SaveManagerScript = preload("res://core/save_manager.gd")

const NEW_14: Array[String] = [
	"chen", "daiyousei", "eternity_larva", "letty_whiterock", "lily_white", "luna_child",
	"lunasa_prismriver", "lyrica_prismriver", "merlin_prismriver", "mystia", "rumia",
	"star_sapphire", "sunny_milk", "wriggle",
]
const EXPECTED_NEW_SIG: Dictionary = {
	"chen": "chen_cat_paw_bell_1x1",
	"daiyousei": "daiyousei_lotus_umbrella_1x1",
	"eternity_larva": "eternity_larva_butterfly_lamp_1x1",
	"letty_whiterock": "letty_whiterock_frost_lantern_1x1",
	"lily_white": "lily_white_spring_bell_1x1",
	"luna_child": "luna_child_moon_bell_1x1",
	"lunasa_prismriver": "lunasa_prismriver_violin_lamp_1x1",
	"lyrica_prismriver": "lyrica_prismriver_keyboard_lamp_1x1",
	"merlin_prismriver": "merlin_prismriver_trumpet_lamp_1x1",
	"mystia": "mystia_sparrow_bell_1x1",
	"rumia": "rumia_dark_lantern_1x1",
	"star_sapphire": "star_sapphire_star_compass_1x1",
	"sunny_milk": "sunny_milk_prism_lamp_1x1",
	"wriggle": "wriggle_firefly_jar_1x1",
}
const REWORKED_3: Array[String] = [
	"res://assets/sprites/events/dispatch_duo/evt_duo_sakuya_satori_time_mind.png",
	"res://assets/sprites/events/dispatch_duo/evt_duo_satori_utsuho_forgotten_instruction.png",
	"res://assets/sprites/events/dispatch_duo/evt_duo_utsuho_youmu_glowing_radish.png",
]
const EXPECTED_CAST: Array[String] = ["marisa", "reimu", "reisen", "sakuya", "sanae", "youmu"]
const POSES: Array[String] = ["idle", "walk", "work", "bail", "panic"]
const NEW_20_SYNERGIES: Array[String] = [
	"tag_three_fairies", "tag_prismriver", "tag_fairy_alliance", "tag_night",
	"tag_perfect_cherry_blossom", "tag_four_seasons", "tag_baka_squad", "tag_moon_stillness",
	"tag_sun_clamor", "tag_star_spirit", "tag_shrine_residents",
	"pair_lakeside_fairies", "pair_i_am_a_cat", "pair_winter_is_coming", "pair_bug_and_bird",
	"pair_bug_butterfly_dance", "pair_red_and_black", "pair_third_generation",
	"pair_madness_melancholy", "pair_half_phantom_melancholy",
]
const FOUR_FONTS: Array[String] = [
	"res://assets/fonts/touhouark_kai_medium.ttf",
	"res://assets/fonts/touhouark_serif_bold.otf",
	"res://assets/fonts/touhouark_serif_regular.otf",
	"res://assets/fonts/touhouark_serif_semibold.otf",
]
var FONT_SHA: Dictionary = Baseline.hashes(true)
var FROZEN_SHA: Dictionary = Baseline.hashes()

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton28b timeout")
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
	_test_35_crew_data_and_dispersion()
	_test_assets_and_imports()
	await _test_synergies_live_and_caps()
	await _test_35_captain_picker_ui()
	_test_fonts_and_redlines()
	print("=== BATON 28B SUMMARY: passed=%d failed=%d ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_35_crew_data_and_dispersion() -> void:
	var reg := CrewCardRegistry.new()
	var ok_reg: bool = reg.load_from_file() and reg.get_last_load_errors().is_empty()
	_check("D1: 35 名船员卡零错误加载（count=%d）" % reg.get_card_count(),
		ok_reg and reg.get_card_count() == Baseline.count("crews") and reg.get_playable_captain_cards().size() == Baseline.count("crews"))

	var facing_ok := true
	var cast_ids: Array[String] = []
	for cid: String in Baseline.crew_ids():
		var raw: Dictionary = ConfigLoader.load_dict("res://data/crew/%s.json" % cid)
		if not raw.has("sprite_default_facing") or not (str(raw.get("sprite_default_facing", "")) in ["left", "right"]):
			printerr("MISSING FACING: ", cid)
			facing_ok = false
		var norm: Dictionary = reg.get_card(StringName(cid))
		if norm.is_empty() or not bool(norm.get("playable_captain", false)):
			facing_ok = false
		if (norm.get("tags", []) as Array).has("playable_cast"):
			cast_ids.append(cid)
	cast_ids.sort()
	_check("D2: 全部 35 人显式声明 sprite_default_facing 且 playable_captain==true", facing_ok)
	_check("D3: playable_cast 严格维持 6 人未扩张", cast_ids == EXPECTED_CAST)

	var forms := CrewForms.new()
	_check("D4: 35 份进化卡零错误加载", forms.load_cards("res://data/crew_evolutions") and forms.cards.size() == Baseline.count("evolutions"))
	var sigs: Dictionary = CardLoader.load_card_entries(BlockCatalog.SIGNATURE_DIR)
	_check("D5: 35 份专武卡零错误加载", (sigs.get("errors", []) as Array).is_empty() and (sigs.get("cards", []) as Array).size() == Baseline.count("crews"))

	var ev_reg := EventCardRegistry.new()
	var ev_ok: bool = ev_reg.load_from_file() and ev_reg.get_last_load_errors().is_empty()
	_check("D6: 事件注册表 302 文件 / 676 卡零错误加载（actual=%d/%d）" % [ev_reg.get_loaded_files().size(), ev_reg.get_card_count()],
		ev_ok and ev_reg.get_loaded_files().size() == Baseline.count("events_files") and ev_reg.get_card_count() == Baseline.count("events_cards"))

	var day_buckets: Dictionary = {}
	var arrivals_ok := true
	var expected_cells := {3: 12, 4: 14, 5: 16, 6: 18, 7: 18, 8: 20}
	for cid: String in NEW_14:
		var card: Dictionary = ev_reg.get_card(StringName("milestone_recruit_" + cid))
		if card.is_empty() or str(card.get("pool", "")) != "milestone":
			arrivals_ok = false
			continue
		var md := -1
		var mc := -1
		for cond_v: Variant in (card.get("conditions", []) as Array):
			var cond: Dictionary = cond_v as Dictionary
			var ct: String = str(cond.get("type", ""))
			var params: Dictionary = cond.get("params", {}) as Dictionary
			if ct == "min_day":
				md = int(params.get("day", -1))
			elif ct == "min_deck_cells":
				mc = int(params.get("cells", -1))
		if not expected_cells.has(md) or mc != int(expected_cells[md]):
			printerr("BAD ARRIVAL GATE: %s day=%d cells=%d" % [cid, md, mc])
			arrivals_ok = false
		day_buckets[md] = int(day_buckets.get(md, 0)) + 1
	var dist_ok: bool = int(day_buckets.get(3, 0)) == 2 and int(day_buckets.get(4, 0)) == 4 \
		and int(day_buckets.get(5, 0)) == 2 and int(day_buckets.get(6, 0)) == 1 \
		and int(day_buckets.get(7, 0)) == 3 and int(day_buckets.get(8, 0)) == 2
	_check("D7: 14 名新人登船卡 D3-D8 分散精确匹配（D3×2/D4×4/D5×2/D6×1/D7×3/D8×2）", arrivals_ok and dist_ok)


func _test_assets_and_imports() -> void:
	var new_png_ok := true
	var checked := 0
	for cid: String in NEW_14:
		for pose: String in POSES:
			var p := "res://assets/sprites/crew/%s/%s_%s.png" % [cid, cid, pose]
			checked += 1
			if not _check_tex_and_import(p, Vector2(128, 128)):
				new_png_ok = false
		var sig_id: String = str(EXPECTED_NEW_SIG[cid])
		checked += 1
		if not _check_tex_and_import("res://assets/sprites/blocks/signature/%s.png" % sig_id, Vector2(128, 128)):
			new_png_ok = false
		checked += 1
		if not _check_tex_and_import("res://assets/sprites/events/evt_crew_%s_arrival.png" % cid, Vector2(800, 450)):
			new_png_ok = false
	_check("A1: 14 名新人 98 张 PNG（70 精灵+14 专武+14 登船 CG）存在、.import 完整且尺寸精确", new_png_ok and checked == 98)

	var rw_ok := true
	for p: String in REWORKED_3:
		if not _check_tex_and_import(p, Vector2(800, 450)):
			rw_ok = false
	_check("A2: 3 张匹配老角色返修事件图存在、.import 完整且实载 800×450", rw_ok)


func _check_tex_and_import(path: String, expected_size: Vector2) -> bool:
	if not FileAccess.file_exists(path) or not FileAccess.file_exists(path + ".import"):
		printerr("MISSING FILE OR IMPORT: ", path)
		return false
	var tex := ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path) else null
	if tex == null or tex.get_size() != expected_size:
		printerr("BAD TEX: ", path, " tex=", tex)
		return false
	return true


func _test_synergies_live_and_caps() -> void:
	var g: Node = M2_SANDBOX_SCENE.instantiate()
	g.set("artwork_gallery_path", "user://_test_isolated/baton28b_gallery_%d.json" % Time.get_ticks_usec())
	g.set("guest_chronicle_path", "user://_test_isolated/baton28b_guest_%d.json" % Time.get_ticks_usec())
	add_child(g)
	g.set_auto_day_events_enabled(false)
	await get_tree().process_frame
	await get_tree().process_frame

	var crew: CrewSystem = g._crew as CrewSystem
	var reg: CrewCardRegistry = crew.get_registry()
	var flood: FloodSystem = g._flood as FloodSystem
	var ops: M2DeckOps = g._ops as M2DeckOps
	var stack: ModifierStack = flood.get_stat_modifier_stack()

	var syn := SynergySystem.new()
	_check("S1: 47 组羁绊卡（23 tag + 24 crew_pair）零错误加载",
		syn.load_cards() and syn.cards.size() == Baseline.count("synergies") and syn.labels.size() == Baseline.count("tag"))

	# 满编 35 人全部 47 组可激活
	syn.rebuild(reg, Baseline.crew_ids(), flood, ops.physics, true)
	var inactive: Array[String] = []
	var seen_ids: Dictionary = {}
	for b: Dictionary in syn.badges:
		seen_ids[str(b.get("id", ""))] = true
		if not bool(b.get("active", false)):
			inactive.append(str(b.get("id", "")))
	var new20_ok := true
	for nid: String in NEW_20_SYNERGIES:
		if not seen_ids.has(nid):
			new20_ok = false
	_check("S2: 满编 35 人激活全部 47 组羁绊（含新增 20 组，休眠=%s）" % str(inactive),
		syn.badges.size() == Baseline.count("synergies") and inactive.is_empty() and new20_ok)

	# 高叠层羁绊受 data/synergy_caps.json 精确钳制
	var caps_raw: Dictionary = ConfigLoader.load_dict("res://data/synergy_caps.json")
	var cap_rules: Dictionary = caps_raw.get("caps", {}) as Dictionary
	var capped: Dictionary = syn.get_capped_stats()
	var caps_ok := not capped.is_empty()
	for entry_v: Variant in capped.values():
		var e: Dictionary = entry_v as Dictionary
		var sk: String = str(e.get("stat_key", ""))
		var lim: float = float(e.get("cap", 0.0))
		var sc: String = str(e.get("scope", "ship"))
		if sc == "ship":
			var op_str: String = str(e.get("op", "ADD"))
			var base: float = 1.0 if op_str == "MULT" else 0.0
			var actual: float = stack.evaluate(base, StringName(sk))
			var eff: float = actual - base
			if absf(eff - lim) > 0.001:
				printerr("CAP MISMATCH: %s eff=%.4f lim=%.4f" % [sk, eff, lim])
				caps_ok = false
	_check("S3: 满编高叠层羁绊精确受 data/synergy_caps.json 钳制（触发封顶=%d/%d）" % [capped.size(), cap_rules.size()], caps_ok)
	syn.clear_effects()

	# 逐组实测新羁绊修饰器：tag_four_seasons (混合 outer inflow + ship scrap_daily_bonus)
	syn.rebuild(reg, ["lily_white", "eternity_larva", "letty_whiterock"], flood, ops.physics, false)
	var outer_ok := not ops.physics.outer_edge_compartments.is_empty()
	for room in ops.physics.outer_edge_compartments:
		if not is_equal_approx(stack.evaluate(1.0, FloodSystem.leak_inflow_rate_stat_key(room)), 0.93):
			outer_ok = false
	var bonus_ok := is_equal_approx(stack.evaluate(0.0, &"scrap_daily_bonus"), 2.0)
	_check("S4: tag_four_seasons 混合作用域生效（outer inflow -7% 且 ship scrap_daily_bonus +2）", outer_ok and bonus_ok)
	syn.clear_effects()

	# pair_half_phantom_melancholy (混合 bottom inflow + ship hull_damage_taken_mult)
	syn.rebuild(reg, ["lunasa_prismriver", "youmu"], flood, ops.physics, false)
	var bottom_ok := not ops.physics.bottom.is_empty()
	for room in ops.physics.bottom:
		if not is_equal_approx(stack.evaluate(1.0, FloodSystem.leak_inflow_rate_stat_key(room)), 0.96):
			bottom_ok = false
	var hull_ok := stack.has_modifier(&"synergy:pair_half_phantom_melancholy", &"hull_damage_taken_mult") \
		and is_equal_approx(stack.evaluate(1.0, &"hull_damage_taken_mult"), 0.94)
	_check("S5: pair_half_phantom_melancholy 混合作用域生效（bottom inflow -4% 且 ship hull_damage_taken_mult 叠加妖妖梦合计 -6%）", bottom_ok and hull_ok)
	syn.clear_effects()

	# tag_night (night_only)
	syn.rebuild(reg, ["rumia", "mystia", "wriggle"], flood, ops.physics, false)
	var night_day_dormant: bool = is_equal_approx(stack.evaluate(0.0, &"power_surge_trip_chance"), 0.0)
	syn.rebuild(reg, ["rumia", "mystia", "wriggle"], flood, ops.physics, true)
	var night_active: bool = stack.has_modifier(&"synergy:tag_night", &"power_surge_trip_chance") \
		and is_equal_approx(stack.evaluate(0.0, &"power_surge_trip_chance"), -0.16) \
		and is_equal_approx(stack.evaluate(0.0, &"power_trip_delay_seconds"), 2.8)
	_check("S6: tag_night 白昼休眠 / 夜间生效（surge -16%、delay 叠加虫与鸟合计 +2.8s）", night_day_dormant and night_active)
	syn.clear_effects()

	# tag_three_fairies
	syn.rebuild(reg, ["sunny_milk", "luna_child", "star_sapphire"], flood, ops.physics, false)
	_check("S7: tag_three_fairies 生效（evade +7%、scrap_gain_mult +8%）",
		is_equal_approx(stack.evaluate(0.0, &"hull_damage_evade_chance"), 0.07)
		and is_equal_approx(stack.evaluate(1.0, &"scrap_gain_mult"), 1.08))
	syn.clear_effects()

	g.queue_free()
	await get_tree().process_frame


func _test_35_captain_picker_ui() -> void:
	get_window().size = Vector2i(1280, 720)
	var g: Node = M2_SANDBOX_SCENE.instantiate()
	g.set("show_navigation", true)
	g.set("artwork_gallery_path", "user://_test_isolated/baton28b_ui_gallery_%d.json" % Time.get_ticks_usec())
	g.set("guest_chronicle_path", "user://_test_isolated/baton28b_ui_guest_%d.json" % Time.get_ticks_usec())
	add_child(g)
	await get_tree().process_frame
	await get_tree().process_frame

	var nav: CanvasLayer = g.session._navigation
	var new_btn := nav.find_child("NewVoyage", true, false) as Button
	if new_btn != null:
		new_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	var scroll: ScrollContainer = nav._captain_scroll
	var grid: GridContainer = nav._captain_options
	var vp := get_viewport().get_visible_rect()
	var names_fit := true
	var hover_ok := true
	for cid: String in Baseline.crew_ids():
		var btn := grid.get_node_or_null("Captain_" + cid) as Button
		if btn == null:
			names_fit = false
			continue
		var lbl := btn.find_child("NameLabel", true, false) as Label
		if lbl == null or lbl.clip_text or lbl.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
			names_fit = false
			continue
		var f: Font = lbl.get_theme_font("font")
		var fs: int = lbl.get_theme_font_size("font_size")
		if f.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x >= btn.custom_minimum_size.x - 8.0:
			printerr("NAME CLIP: %s text=%s" % [cid, lbl.text])
			names_fit = false
		if not btn.tooltip_text.contains("固有词条："):
			hover_ok = false
	_check("U1: 35 人选人页 1280×720 渲染 35 卡且滚动区不越界",
		grid.get_child_count() == Baseline.count("crews") and grid.columns == 7 and vp.encloses(scroll.get_global_rect()))
	_check("U2: 全部 35 位船长全名（含 10 字名）无截断且紧凑悬停完整", names_fit and hover_ok)

	g.queue_free()
	await get_tree().process_frame


func _test_fonts_and_redlines() -> void:
	var frozen_ok := true
	for rel: String in FROZEN_SHA.keys():
		if FileAccess.get_sha256("res://" + rel) != str(FROZEN_SHA[rel]):
			printerr("FROZEN DRIFT: ", rel)
			frozen_ok = false
	_check("R1: 10 个核心冻结文件 LF SHA256 逐字节零漂移", frozen_ok)

	var font_sha_ok := true
	var fonts: Array[FontFile] = []
	for rel_f: String in FONT_SHA.keys():
		if FileAccess.get_sha256("res://" + rel_f) != str(FONT_SHA[rel_f]):
			printerr("FONT SHA DRIFT: ", rel_f)
			font_sha_ok = false
	for fp: String in FOUR_FONTS:
		var ff := FontFile.new()
		if ff.load_dynamic_font(ProjectSettings.globalize_path(fp)) != OK:
			font_sha_ok = false
		fonts.append(ff)
	_check("R2: 4 套新子集字体 SHA256 精确匹配且可动态加载", font_sha_ok and fonts.size() == 4)

	# 全仓字形覆盖由 test_global_integrity_selfcheck 统一验证。

	var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
	_check("R4: art_manifest.json 精确为 sprites=247, event_illustrations=658, guest_portraits=5",
		(manifest.get("sprites", {}) as Dictionary).size() == Baseline.count("manifest_sprites")
		and (manifest.get("event_illustrations", {}) as Dictionary).size() == Baseline.count("manifest_event_illustrations")
		and (manifest.get("guest_portraits", {}) as Dictionary).size() == Baseline.count("manifest_guest_portraits"))
	_check("R5: SaveManager.SCHEMA_VERSION 维持为 1", SaveManagerScript.SCHEMA_VERSION == Baseline.count("save_schema_version"))
