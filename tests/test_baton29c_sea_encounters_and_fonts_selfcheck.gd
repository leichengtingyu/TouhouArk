extends "res://tests/test_baton28b_35crew_synergies_merge_selfcheck.gd"
## 第 29C 棒终局专项自检：
## 1) 125 张海上偶遇 WebP 与 .import 完整存在并可实载为 800x450 Texture2D；
## 2) 25 个新 JSON 包全部 <= 430 行、零重名 ID、零开发残留词，art_manifest.json 与全仓引用 1:1 相等（658）；
## 3) 全部 125 张新海遇均被 EventPoolBalancer 归入 sea_encounter 桶，且任意主角登船后立即被 crew_not_onboard 拦截防穿帮；
## 4) 全部 8 类灾厄海况均有 >= 4 张顶层芯片覆盖（无 1 张孤岛），且船上已有 6 人时海遇桶仍保持充沛余量；
## 5) 4 套终版子集字体（2839 码点）全仓 FontFile.has_char missing==[]；
## 6) 10 个核心冻结文件 LF SHA256 逐字节零漂移，SaveManager.SCHEMA_VERSION == 1。

const SEA_PACK_COUNT: int = 25
const SEA_CARD_COUNT: int = 125
const BAD_TOKENS: Array[String] = ["TODO", "FIXME", "DEBUG", "占位", "待补", "测试", "Baton", "v0.5", "placeholder", "WIP"]

const WEATHER_CHIPS: Dictionary = {
	"rogue_wave": "periodic_hazard_burst",
	"thunderstorm": "periodic_power_surge",
	"reef_scrape": "hazard_target_bias",
	"dense_fog": "crew_vision_limit",
	"vortex_surge": "periodic_hazard_burst",
	"cold_snap": "cold_deck_slip",
	"driftwood_algae": "periodic_pump_impairment",
	"ghost_tide": "tide_draft_pressure",
}


func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton29c timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _run() -> void:
	var crew_reg := CrewCardRegistry.new()
	_check("35 crew registry loaded", crew_reg.load_from_file() and crew_reg.get_card_count() == Baseline.count("crews"))

	var ev_reg := EventCardRegistry.new()
	_check("302 packs / 676 cards loaded cleanly",
		ev_reg.load_from_file()
		and ev_reg.get_last_load_errors().is_empty()
		and ev_reg.get_loaded_files().size() == Baseline.count("events_files")
		and ev_reg.get_card_count() == Baseline.count("events_cards"))
	_check("pool counts: day_start=358 salvage=86 milestone=38 gallery_visit=11 dispatch_duo=183",
		ev_reg.get_cards_by_pool("day_start").size() == Baseline.count("day_start")
		and ev_reg.get_cards_by_pool("salvage").size() == Baseline.count("salvage")
		and ev_reg.get_cards_by_pool("milestone").size() == Baseline.count("milestone")
		and ev_reg.get_cards_by_pool("gallery_visit").size() == Baseline.count("gallery_visit")
		and ev_reg.get_cards_by_pool("dispatch_duo").size() == Baseline.count("dispatch_duo"))

	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	var ev_ill: Dictionary = manifest.get("event_illustrations", {}) as Dictionary
	var ref_keys: Array[String] = ev_reg.get_all_referenced_illustration_keys()
	var decl_keys: Array = ev_ill.keys()
	decl_keys.sort()
	_check("manifest sprites=247 event_illustrations=658 guest_portraits=5",
		(manifest.get("sprites", {}) as Dictionary).size() == Baseline.count("manifest_sprites")
		and ev_ill.size() == Baseline.count("manifest_event_illustrations")
		and (manifest.get("guest_portraits", {}) as Dictionary).size() == Baseline.count("manifest_guest_portraits"))
	_check("referenced illustration keys 1:1 equal manifest (658)",
		ref_keys.size() == Baseline.count("manifest_event_illustrations") and ref_keys == decl_keys)

	# Validate 25 new sea encounter packs and 125 WebP images
	var roster := CrewSystem.new()
	var engine := EventSystem.new()
	engine.setup(null, null, null, roster, null, null, ev_reg, 2903)

	var seen_ids: Dictionary = {}
	var seen_keys: Dictionary = {}
	var new_cards: Array[Dictionary] = []
	var packs_ok := true
	var art_ok := true
	var bucket_and_gate_ok := true
	var max_lines := 0
	var weather_cnt := 0
	var tier2_cnt := 0
	var endless_cnt := 0
	var item_cnt := 0
	var jade_cnt := 0

	for i: int in range(1, SEA_PACK_COUNT + 1):
		var path := "res://data/events/day_start/sea_encounters/sea_encounters_v05_%02d.json" % i
		if not FileAccess.file_exists(path):
			printerr("MISSING PACK: ", path)
			packs_ok = false
			continue
		var raw_text := FileAccess.get_file_as_string(path)
		var lns := raw_text.split("\n").size()
		max_lines = maxi(max_lines, lns)
		if lns > 430:
			printerr("PACK TOO LONG: %s (%d lines)" % [path, lns])
			packs_ok = false
		for tok: String in BAD_TOKENS:
			if raw_text.contains(tok):
				printerr("BAD TOKEN %s in %s" % [tok, path])
				packs_ok = false
		var data := ConfigLoader.load_dict(path)
		var cards: Array = data.get("cards", []) as Array
		if cards.size() != 5:
			printerr("BAD CARD COUNT in %s: %d" % [path, cards.size()])
			packs_ok = false
		for cv: Variant in cards:
			var card: Dictionary = cv as Dictionary
			var cid := str(card.get("id", ""))
			var ikey := str(card.get("illustration_key", ""))
			if seen_ids.has(cid) or seen_keys.has(ikey):
				printerr("DUP ID/KEY: ", cid, " ", ikey)
				packs_ok = false
			seen_ids[cid] = true
			seen_keys[ikey] = true
			new_cards.append(card)

			# WebP + import + 800x450 check
			var img := "res://assets/sprites/events/sea_encounters_v05/%s.webp" % ikey
			if str(ev_ill.get(ikey, "")) != img or not FileAccess.file_exists(img) or not FileAccess.file_exists(img + ".import"):
				printerr("BAD ART ENTRY: ", ikey, " -> ", img)
				art_ok = false
			else:
				var tex := ResourceLoader.load(img, "Texture2D") as Texture2D
				if tex == null or tex.get_size() != Vector2(800, 450):
					printerr("BAD TEX LOAD/SIZE: ", img)
					art_ok = false

			# Bucket & anti-duplicate crew_not_onboard check
			if EventPoolBalancer.classify_day_start_bucket(card) != EventPoolBalancer.BUCKET_SEA_ENCOUNTER:
				printerr("WRONG BUCKET: ", cid)
				bucket_and_gate_ok = false
			var gate_ids: Array[String] = []
			for cond_v: Variant in (card.get("conditions", []) as Array):
				var cond: Dictionary = cond_v as Dictionary
				var ctype := str(cond.get("type", ""))
				var params: Dictionary = cond.get("params", {}) as Dictionary
				if ctype == EventCardRegistry.COND_CREW_NOT_ONBOARD:
					var m := str(params.get("card_id", ""))
					if crew_reg.get_card(StringName(m)).is_empty():
						printerr("INVALID CREW ID in %s: %s" % [cid, m])
						bucket_and_gate_ok = false
					gate_ids.append(m)
				elif ctype == EventCardRegistry.COND_FORECAST_HAS_CHIP:
					weather_cnt += 1
				elif ctype == EventCardRegistry.COND_MIN_HULL_TIER and int(params.get("tier", 0)) >= 2:
					tier2_cnt += 1
				elif ctype == EventCardRegistry.COND_VOYAGE_MODE and str(params.get("mode", "")) == "endless":
					endless_cnt += 1
			if gate_ids.is_empty():
				printerr("NO CREW_NOT_ONBOARD GATE: ", cid)
				bucket_and_gate_ok = false
			# Verify each gated crew member blocks the card when onboard
			var crew_conds: Array = []
			for m: String in gate_ids:
				crew_conds.append({"type": "crew_not_onboard", "params": {"card_id": m}})
			roster.set("_captain_id", &"")
			if not engine.evaluate_conditions(crew_conds, {"crew": roster}):
				bucket_and_gate_ok = false
			for m: String in gate_ids:
				roster.set("_captain_id", StringName(m))
				if engine.evaluate_conditions(crew_conds, {"crew": roster}):
					printerr("GATE FAILED TO BLOCK %s WHEN %s ONBOARD" % [cid, m])
					bucket_and_gate_ok = false
			roster.set("_captain_id", &"")

			# Options budget check
			var opts: Array = card.get("options", []) as Array
			if opts.size() != 3:
				packs_ok = false
			for ov: Variant in opts:
				var opt: Dictionary = ov as Dictionary
				if str(opt.get("effect_hint", "")).is_empty() or (opt.get("effects", []) as Array).is_empty():
					packs_ok = false
				for efv: Variant in (opt.get("effects", []) as Array):
					var ef: Dictionary = efv as Dictionary
					if str(ef.get("type", "")) == "add_emergency_item":
						item_cnt += 1
					elif str(ef.get("type", "")) == "add_spirit_jade":
						jade_cnt += 1

	_check("25 packs / 125 unique cards / max_lines=%d <= 430 / 0 bad tokens" % max_lines,
		packs_ok and new_cards.size() == SEA_CARD_COUNT)
	_check("125 sea encounter WebP + .import + 800x450 Texture2D valid", art_ok)
	_check("all 125 classified sea_encounter and blocked when any member onboard", bucket_and_gate_ok)
	_check("stratification & budget (weather=%d tier2=%d endless=%d items=%d jade=%d)" % [weather_cnt, tier2_cnt, endless_cnt, item_cnt, jade_cnt],
		weather_cnt >= 18 and weather_cnt <= 25
		and tier2_cnt >= 15 and tier2_cnt <= 20
		and endless_cnt >= 6 and endless_cnt <= 8
		and item_cnt >= 18 and item_cnt <= 22
		and jade_cnt <= 6)

	# Check all 8 weather chips coverage across entire event registry (>= 4 each)
	var chip_counts: Dictionary = {}
	for card: Dictionary in ev_reg.get_all_cards():
		for cond_v: Variant in (card.get("conditions", []) as Array):
			var cond: Dictionary = cond_v as Dictionary
			if str(cond.get("type", "")) == EventCardRegistry.COND_FORECAST_HAS_CHIP:
				var ct := str((cond.get("params", {}) as Dictionary).get("chip_type", ""))
				chip_counts[ct] = int(chip_counts.get(ct, 0)) + 1
	var weather_ok := true
	for wid: String in WEATHER_CHIPS.keys():
		var chip: String = str(WEATHER_CHIPS[wid])
		var cnt := int(chip_counts.get(chip, 0))
		if cnt < 4:
			printerr("LOW WEATHER COVERAGE: %s (%s) -> %d" % [wid, chip, cnt])
			weather_ok = false
	_check("all 8 weather hazards have >= 4 forecast_has_chip cards (no 1-card island)", weather_ok)

	# Verify mid/late game sea encounter pool stays plentiful with 6 crew onboard (T2 standard)
	var roster_mid := CrewSystem.new()
	roster_mid.set("_captain_id", &"reimu")
	for mid_id: StringName in [&"marisa", &"sakuya", &"youmu", &"sanae", &"reisen"]:
		var comp := CrewSystem.CompanionState.new()
		comp.card_id = mid_id
		roster_mid.get_companions().append(comp)
	var mid_ctx := {
		"day": 8,
		"hull_tier": 2,
		"voyage_mode": "standard",
		"crew": roster_mid,
		"forecast_chips": [],
	}
	var eligible_sea := 0
	for card: Dictionary in ev_reg.get_cards_by_pool("day_start"):
		if EventPoolBalancer.classify_day_start_bucket(card) != EventPoolBalancer.BUCKET_SEA_ENCOUNTER:
			continue
		if engine.evaluate_conditions(card.get("conditions", []) as Array, mid_ctx):
			eligible_sea += 1
	_check("mid-game (6 crew onboard, T2 standard, calm) eligible sea_encounter=%d >= 40" % eligible_sea,
		eligible_sea >= 40)

	engine.dispose()

	# Reuse Baton 28B font loading & 10 frozen files + SCHEMA_VERSION check
	_test_fonts_and_redlines()
	var cmap_ok := true
	for path: String in FOUR_FONTS:
		var ff := FontFile.new()
		if ff.load_dynamic_font(ProjectSettings.globalize_path(path)) != OK or ff.get_supported_chars().length() != Baseline.cmap(path):
			printerr("FONT CMAP MISMATCH: ", path, " len=", ff.get_supported_chars().length())
			cmap_ok = false
	_check("4 final subset fonts have baseline cmap sizes", cmap_ok)

	print("BATON29C SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
