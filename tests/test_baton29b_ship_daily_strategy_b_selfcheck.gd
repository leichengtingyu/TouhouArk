extends "res://tests/test_baton28b_35crew_synergies_merge_selfcheck.gd"

# Key to the exact inventory participants and expected Strategy B split.
const EXPECTED := {
	"evt_ship_chen_orin_patchouli_yarn_chaos": [["chen", "orin", "patchouli"], 3],
	"evt_ship_daiyousei_cirno_letty_icebox_supply": [["daiyousei", "cirno", "letty_whiterock"], 2],
	"evt_ship_lily_larva_reimu_spring_deck": [["lily_white", "eternity_larva", "reimu"], 3],
	"evt_ship_merlin_meiling_wake_up_trumpet": [["merlin_prismriver", "meiling"], 1],
	"evt_ship_mystia_rumia_youmu_galley_skewer": [["mystia", "rumia", "youmu"], 3],
	"evt_ship_prismriver_marisa_deck_jam": [["lunasa_prismriver", "merlin_prismriver", "lyrica_prismriver", "marisa"], 2],
	"evt_ship_three_fairies_sakuya_cookie_heist": [["sunny_milk", "luna_child", "star_sapphire", "sakuya"], 2],
	"evt_ship_wriggle_nitori_firefly_lantern": [["wriggle", "nitori"], 1],
	"evt_ship_daiyousei_alice_koakuma_sail_mending": [["daiyousei", "alice", "koakuma"], 3],
	"evt_ship_larva_wriggle_sanae_deck_garden": [["eternity_larva", "wriggle", "sanae"], 3],
	"evt_ship_lunasa_satori_remilia_rainy_tea": [["lunasa_prismriver", "satori", "remilia"], 3],
	"evt_ship_lyrica_koishi_flandre_hammock_jam": [["lyrica_prismriver", "koishi", "flandre"], 3],
	"evt_ship_mystia_lily_luna_morning_chorus": [["mystia", "lily_white", "luna_child"], 3],
	"evt_ship_rumia_seija_chen_upside_down_mess": [["rumia", "seija", "chen"], 3],
	"evt_ship_star_reisen_tewi_radar_prank": [["star_sapphire", "reisen", "tewi"], 3],
	"evt_ship_sunny_okuu_murasa_boiler_laundry": [["sunny_milk", "utsuho", "murasa"], 3],
	"evt_ship_chen_cirno_fish_ice": [["chen", "cirno"], 1],
	"evt_ship_chen_okuu_murasa_helm_lesson": [["chen", "utsuho", "murasa"], 3],
	"evt_ship_chen_orin_rumia_fish_feast": [["chen", "orin", "rumia"], 2],
	"evt_ship_chen_reimu_catnip_shrine": [["chen", "reimu"], 1],
	"evt_ship_chen_sakuya_fish_market": [["chen", "sakuya"], 1],
	"evt_ship_daiyousei_lily_larva_rainbow_deck": [["daiyousei", "lily_white", "eternity_larva"], 2],
	"evt_ship_daiyousei_orin_deck_lanterns": [["daiyousei", "orin"], 1],
	"evt_ship_daiyousei_reimu_broom_help": [["daiyousei", "reimu"], 1],
	"evt_ship_daiyousei_rumia_hair_ribbon": [["daiyousei", "rumia"], 1],
	"evt_ship_daiyousei_sanae_tea_harvest": [["daiyousei", "sanae"], 1],
	"evt_ship_larva_alice_wing_embroidery": [["eternity_larva", "alice"], 1],
	"evt_ship_larva_flandre_stained_glass": [["eternity_larva", "flandre"], 1],
	"evt_ship_larva_patchouli_pressed_flower": [["eternity_larva", "patchouli"], 1],
	"evt_ship_larva_youmu_butterfly_sword": [["eternity_larva", "youmu"], 1],
	"evt_ship_letty_koakuma_book_drying": [["letty_whiterock", "koakuma"], 1],
	"evt_ship_letty_murasa_iceberg_lookout": [["letty_whiterock", "murasa"], 1],
	"evt_ship_letty_patchouli_alice_winter_knitting": [["letty_whiterock", "patchouli", "alice"], 3],
	"evt_ship_letty_remilia_iced_wine": [["letty_whiterock", "remilia"], 1],
	"evt_ship_letty_sanae_snow_frog": [["letty_whiterock", "sanae"], 1],
	"evt_ship_lily_alice_flower_crown": [["lily_white", "alice"], 1],
	"evt_ship_lily_cirno_youmu_snow_vs_sakura": [["lily_white", "cirno", "youmu"], 3],
	"evt_ship_lily_meiling_spring_stretch": [["lily_white", "meiling"], 1],
	"evt_ship_lily_reisen_petal_sneeze": [["lily_white", "reisen"], 1],
	"evt_ship_lily_satori_tea_petals": [["lily_white", "satori"], 1],
	"evt_ship_luna_meiling_quiet_nap": [["luna_child", "meiling"], 1],
	"evt_ship_luna_reisen_tea_leaves": [["luna_child", "reisen"], 1],
	"evt_ship_luna_satori_quiet_coffee": [["luna_child", "satori"], 1],
	"evt_ship_luna_star_marisa_stargazing_deck": [["luna_child", "star_sapphire", "marisa"], 3],
	"evt_ship_lunasa_merlin_lyrica_teatime": [["lunasa_prismriver", "merlin_prismriver", "lyrica_prismriver"], 2],
	"evt_ship_lunasa_murasa_anchor_shanty": [["lunasa_prismriver", "murasa"], 1],
	"evt_ship_lunasa_patchouli_lullaby": [["lunasa_prismriver", "patchouli"], 1],
	"evt_ship_lunasa_youmu_blade_tuning": [["lunasa_prismriver", "youmu"], 1],
	"evt_ship_lyrica_nitori_synth_gears": [["lyrica_prismriver", "nitori"], 1],
	"evt_ship_lyrica_seija_upside_down_keys": [["lyrica_prismriver", "seija"], 1],
	"evt_ship_lyrica_tewi_lucky_jingle": [["lyrica_prismriver", "tewi"], 1],
	"evt_ship_merlin_cirno_snow_fanfare": [["merlin_prismriver", "cirno"], 1],
	"evt_ship_merlin_okuu_loud_alarm": [["merlin_prismriver", "utsuho"], 1],
	"evt_ship_merlin_tewi_festival_march": [["merlin_prismriver", "tewi"], 1],
	"evt_ship_mystia_chen_grilled_mackerel": [["mystia", "chen"], 1],
	"evt_ship_mystia_koakuma_snack_delivery": [["mystia", "koakuma"], 1],
	"evt_ship_mystia_marisa_campfire_song": [["mystia", "marisa"], 1],
	"evt_ship_mystia_reisen_earplug_concert": [["mystia", "reisen"], 1],
	"evt_ship_mystia_wriggle_letty_lantern_night": [["mystia", "wriggle", "letty_whiterock"], 3],
	"evt_ship_prismriver_mystia_deck_band": [["lunasa_prismriver", "merlin_prismriver", "lyrica_prismriver", "mystia"], 2],
	"evt_ship_rumia_flandre_sakuya_midnight_snack": [["rumia", "flandre", "sakuya"], 2],
	"evt_ship_rumia_flandre_shadow_puppets": [["rumia", "flandre"], 1],
	"evt_ship_rumia_reimu_lantern_hide": [["rumia", "reimu"], 1],
	"evt_ship_rumia_wriggle_midnight_watch": [["rumia", "wriggle"], 1],
	"evt_ship_star_koishi_hide_and_seek": [["star_sapphire", "koishi"], 1],
	"evt_ship_star_nitori_compass_tinker": [["star_sapphire", "nitori"], 1],
	"evt_ship_star_sakuya_silver_polish": [["star_sapphire", "sakuya"], 1],
	"evt_ship_sunny_koishi_sunbeam_nap": [["sunny_milk", "koishi"], 1],
	"evt_ship_sunny_luna_star_chart_picnic": [["sunny_milk", "luna_child", "star_sapphire"], 2],
	"evt_ship_sunny_marisa_mirror_beam": [["sunny_milk", "marisa"], 1],
	"evt_ship_sunny_remilia_parasol_duel": [["sunny_milk", "remilia"], 1],
	"evt_ship_sunny_tewi_seija_prank_blueprint": [["sunny_milk", "tewi", "seija"], 3],
	"evt_ship_wriggle_larva_koishi_butterfly_lanterns": [["wriggle", "eternity_larva", "koishi"], 3],
	"evt_ship_wriggle_marisa_bug_jar": [["wriggle", "marisa"], 1],
	"evt_ship_wriggle_orin_beetle_race": [["wriggle", "orin"], 1],
	"evt_ship_wriggle_sanae_firefly_wish": [["wriggle", "sanae"], 1],
	"evt_solo_chen_fish_bucket_heist": [["chen"], 0],
	"evt_solo_chen_helm_wheel_spin": [["chen"], 0],
	"evt_solo_daiyousei_deck_garden": [["daiyousei"], 0],
	"evt_solo_daiyousei_laundry_breeze": [["daiyousei"], 0],
	"evt_solo_larva_honey_barrel_feast": [["eternity_larva"], 0],
	"evt_solo_larva_rigging_sunbath": [["eternity_larva"], 0],
	"evt_solo_letty_frost_window_art": [["letty_whiterock"], 0],
	"evt_solo_letty_icebox_cellar": [["letty_whiterock"], 0],
	"evt_solo_lily_figurehead_spring": [["lily_white"], 0],
	"evt_solo_lily_sakura_tea_deck": [["lily_white"], 0],
	"evt_solo_luna_midnight_coffee": [["luna_child"], 0],
	"evt_solo_luna_storm_reading_nook": [["luna_child"], 0],
	"evt_solo_lunasa_moonlit_bow": [["lunasa_prismriver"], 0],
	"evt_solo_lunasa_violin_tuning_cabin": [["lunasa_prismriver"], 0],
	"evt_solo_lyrica_crow_nest_dj": [["lyrica_prismriver"], 0],
	"evt_solo_lyrica_storm_synth": [["lyrica_prismriver"], 0],
	"evt_solo_merlin_morning_reveille": [["merlin_prismriver"], 0],
	"evt_solo_merlin_whale_duet": [["merlin_prismriver"], 0],
	"evt_solo_mystia_crow_nest_concert": [["mystia"], 0],
	"evt_solo_mystia_galley_yakitori": [["mystia"], 0],
	"evt_solo_rumia_blind_mast_bump": [["rumia"], 0],
	"evt_solo_rumia_lantern_nap": [["rumia"], 0],
	"evt_solo_star_glass_bottle_stars": [["star_sapphire"], 0],
	"evt_solo_star_navigation_chart": [["star_sapphire"], 0],
	"evt_solo_sunny_sail_shadow_puppet": [["sunny_milk"], 0],
	"evt_solo_sunny_sunbeam_lookout": [["sunny_milk"], 0],
	"evt_solo_wriggle_firefly_compass": [["wriggle"], 0],
	"evt_solo_wriggle_timber_beetle_inspection": [["wriggle"], 0]
}

func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton29b timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _run() -> void:
	var crew_reg := CrewCardRegistry.new()
	_check("35 crew registry", crew_reg.load_from_file() and crew_reg.get_card_count() == Baseline.count("crews"))
	var reg := EventCardRegistry.new()
	_check("302 files, 676 cards", reg.load_from_file() and reg.get_last_load_errors().is_empty() and reg.get_loaded_files().size() == Baseline.count("events_files") and reg.get_card_count() == Baseline.count("events_cards"))
	_check("358 day_start, 183 dispatch", reg.get_cards_by_pool("day_start").size() == Baseline.count("day_start") and reg.get_cards_by_pool("dispatch_duo").size() == Baseline.count("dispatch_duo"))
	var art: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json").event_illustrations
	var keys := art.keys()
	keys.sort()
	_check("658 exact reference keys", keys.size() == Baseline.count("manifest_event_illustrations") and keys == reg.get_all_referenced_illustration_keys())
	var seen := {}
	for card in reg.get_all_cards():
		_check("unique " + str(card.id), not seen.has(card.id))
		seen[card.id] = true
	var used := {}
	var counts := [0, 0, 0, 0]
	var items := 0
	var tiers := 0
	var weather := 0
	var jade := 0
	var hashes := {}
	for i in range(1, 22):
		var path := "res://data/events/day_start/crew_daily_v05/ship_daily_v05_%02d.json" % i
		var txt := FileAccess.get_file_as_string(path)
		var clean := txt.split("\n").size() <= 430 and not txt.contains("\r")
		for token in ["TODO", "FIXME", "trait_type", "需代码核验", "set_flag", "recruit_crew"]:
			clean = clean and not txt.contains(token)
		var cards: Array = ConfigLoader.load_dict(path).cards
		_check(path, clean and cards.size() == (4 if i == 21 else 5))
		for card: Dictionary in cards:
			var key: String = card.illustration_key
			var expectation: Array = EXPECTED.get(key, [])
			var expected_ids: Array = expectation[0] if not expectation.is_empty() else []
			var kind: int = expectation[1] if not expectation.is_empty() else -1
			var img := "res://assets/sprites/events/ship_daily_v05/" + key + ".webp"
			var img_hash := FileAccess.get_sha256(img)
			_check("asset " + key, not used.has(key) and art.get(key) == img and not img_hash.is_empty() and not hashes.has(img_hash) and _check_tex_and_import(img, Vector2(800, 450)))
			used[key] = true
			hashes[img_hash] = true
			var normal := reg.get_card(StringName(card.id))
			var mode_ok: bool = kind >= 0 and kind < 4 and not normal.is_empty() and normal.illustration_key == key and str(normal.pool) == "day_start" and normal.priority == 15 and not normal.unique_per_run and normal.options.size() == 3
			mode_ok = mode_ok and EventPoolBalancer.classify_day_start_bucket(normal) == EventPoolBalancer.BUCKET_SHIP_DAILY
			var ids: Array = []
			if kind == 3:
				mode_ok = mode_ok and normal.conditions.size() == 1 and normal.conditions[0].type == "min_crew_onboard_from" and normal.conditions[0].params.min == 2 and normal.weight == 40 and normal.cooldown_days == 5
				ids = normal.conditions[0].params.card_ids
			else:
				for chip: Dictionary in normal.conditions:
					mode_ok = mode_ok and chip.type == "crew_onboard"
					ids.append(chip.params.card_id)
				mode_ok = mode_ok and normal.weight == [32,38,42][kind] and normal.cooldown_days == (5 if kind == 2 else 4)
			for id: String in ids:
				mode_ok = mode_ok and not crew_reg.get_card(StringName(id)).is_empty()
			_check("gate " + key, mode_ok and ids == expected_ids)
			if kind >= 0 and kind < 4:
				counts[kind] += 1
			for option: Dictionary in normal.options:
				_check("option " + key + "." + str(option.id), not str(option.effect_hint).is_empty() and not option.effects.is_empty())
				for chip: Dictionary in option.effects:
					if chip.type == "add_emergency_item":
						items += 1
					if chip.type == "add_spirit_jade":
						jade += 1
				for chip: Dictionary in option.conditions:
					if chip.type == "min_hull_tier":
						tiers += 1
					if chip.type == "forecast_has_chip":
						weather += 1
	_check("104 cards and split", used.size() == 104 and EXPECTED.size() == 104 and counts == [28,49,9,18])
	_check("item/tier/weather/jade budgets", items == 17 and tiers == 12 and weather == 9 and jade == 4)
	_test_strategy()
	_test_fonts_and_redlines()
	for path in FOUR_FONTS:
		var font := FontFile.new()
		_check(path, font.load_dynamic_font(ProjectSettings.globalize_path(path)) == OK and font.get_supported_chars().length() == Baseline.cmap(path))
	print("Baton29B passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _fixture(id: String, cons: Array, weight: int = 1, cooldown: int = 5) -> Dictionary:
	return {"id": id, "pool": "day_start", "title": id, "body": id, "priority": 15, "weight": weight,
		"unique_per_run": false, "cooldown_days": cooldown, "conditions": cons,
		"options": [{"id":"a", "label":"a", "effects":[{"type":"add_scrap","params":{"amount":4}}]},
			{"id":"b", "label":"b", "effects":[{"type":"add_scrap","params":{"amount":5}}]}]}


func _add_member(roster: CrewSystem, id: StringName) -> void:
	var comp := CrewSystem.CompanionState.new()
	comp.card_id = id
	roster.get_companions().append(comp)


func _test_strategy() -> void:
	var kind := EventCardRegistry.COND_MIN_CREW_ONBOARD_FROM
	var params := {"card_ids": ["fixture_a", "fixture_b", "fixture_c"], "min": 2}
	var gate := {"type": kind, "params": params}
	for bad: Dictionary in [
		{"card_ids": [], "min": 1}, {"card_ids":["fixture_a","fixture_a"],"min":2},
		{"card_ids":["fixture_a"," "], "min":1}, {"card_ids":["fixture_a",5], "min":1},
		{"card_ids":["fixture_a"],"min":0}, {"card_ids":["fixture_a"],"min":2},
		{"card_ids":["fixture_a"],"min":0.5}, {"card_ids":["fixture_a"],"min":"1"}]:
		_check("invalid group rejected", EventCardRegistry.normalize_group_condition_params(bad).is_empty() and EventCardRegistry.validate_and_normalize_card(_fixture("bad", [{"type":kind,"params":bad}])).is_empty())
	_check("valid group accepted", not EventCardRegistry.normalize_group_condition_params(params).is_empty())
	var four: Array = []
	for id in ["fixture_a","fixture_b","fixture_c","fixture_d"]:
		four.append({"type":"crew_onboard","params":{"card_id":id}})
	var solo := [{"type":"crew_onboard","params":{"card_id":"fixture_a"}}]
	var reg := EventCardRegistry.new()
	_check("fixture cards", reg.load_from_array([_fixture("trio", [gate]), _fixture("quartet", four), _fixture("ordinary", solo, 10000, 0)]) and reg.get_card_count() == 3)
	var roster := CrewSystem.new()
	roster.set("_captain_id", &"fixture_a")
	var engine := EventSystem.new()
	engine.setup(null,null,null,roster,null,null,reg,197)
	var ctx := {"crew":roster}
	var lookup := func(id: StringName) -> bool:
		return roster.get_captain_id() == id or roster.get_companion(id) != null
	var trio := reg.get_card(&"trio")
	var quartet := reg.get_card(&"quartet")
	_check("one aboard denied", not engine.evaluate_condition(gate, ctx))
	_add_member(roster, &"fixture_b")
	_check("two aboard allowed, not premiere", engine.evaluate_condition(gate, ctx) and not EventPoolBalancer.is_unseen_full_crew_daily(trio, lookup, []))
	_add_member(roster, &"fixture_c")
	_check("three aboard allowed, premiere", engine.evaluate_condition(gate, ctx) and EventPoolBalancer.is_unseen_full_crew_daily(trio, lookup, []) and not EventPoolBalancer.is_unseen_full_crew_daily(quartet, lookup, []))
	var opened := engine.try_trigger_day_start({"day": 1})
	_check("first full trio beats high weight ordinary", str(opened.get("id")) == "trio" and engine.export_state().seen_day_start_ids == ["trio"])
	engine.close_modal_without_option()
	_add_member(roster, &"fixture_d")
	opened = engine.try_trigger_day_start({"day": 2})
	_check("first full quartet beats high weight ordinary", str(opened.get("id")) == "quartet" and engine.export_state().seen_day_start_ids == ["trio","quartet"])
	engine.close_modal_without_option()
	opened = engine.try_trigger_day_start({"day": 3})
	_check("cooldown and no repeat premiere", str(opened.get("id")) == "ordinary")
	engine.close_modal_without_option()
	var snap: Dictionary = JSON.parse_string(JSON.stringify(engine.export_state()))
	engine.import_state(snap)
	_check("serialized state restored", engine.export_state().seen_day_start_ids == ["trio","quartet","ordinary"])
	_check("both seen excluded from premiere priority", not EventPoolBalancer.is_unseen_full_crew_daily(trio, lookup, snap.seen_day_start_ids) and not EventPoolBalancer.is_unseen_full_crew_daily(quartet, lookup, snap.seen_day_start_ids))
	var rng := RandomNumberGenerator.new()
	rng.seed = 27
	var candidates: Array[Dictionary] = [trio, quartet, reg.get_card(&"ordinary")]
	var res := EventPoolBalancer.pick_balanced_day_start(candidates, "", 0, rng, 2, lookup, snap.seen_day_start_ids)
	_check("normal weighted draw after premiere", str(res.card.id) == "ordinary")
	# Cooldown expired, seen state still prevents another guaranteed draw.
	opened = engine.try_trigger_day_start({"day": 7})
	_check("after long cooldown normal weight", str(opened.get("id")) == "ordinary")
	engine.close_modal_without_option()
	snap.erase("seen_day_start_ids")
	engine.import_state(snap)
	_check("old save missing key defaults safely", engine.export_state().seen_day_start_ids.is_empty() and engine.export_state().day_start_last_bucket == snap.day_start_last_bucket and SaveManagerScript.SCHEMA_VERSION == Baseline.count("save_schema_version"))
	engine.dispose()
