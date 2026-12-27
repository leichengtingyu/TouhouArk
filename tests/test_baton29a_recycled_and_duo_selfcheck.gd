extends "res://tests/test_baton28b_35crew_synergies_merge_selfcheck.gd"

const ARRIVALS := {
  "assets/sprites/events/special/evt_crew_marisa_arrival.png": "1ca3c7859e2b63d493e76cc1685a0ce19f50dcbfe432ca0441066d144d77d620",
  "assets/sprites/events/recycled/evt_recycled_marisa_arrival.png": "c40f0cbbcaa914966b4b2ec83c7ae3044786aa8cf452044524e5277d8b88949f",
  "assets/sprites/events/special/evt_crew_reisen_arrival.png": "ba747cacaec295ea815d314af3c6c169649d7b226c77d2b75e8ee5adfb2e2583",
  "assets/sprites/events/recycled/evt_recycled_reisen_arrival.png": "0b73b8cc08e16bc7d6184bea234238b46ab8c39a40e0e4f9852bec42948e8e84",
  "assets/sprites/events/special/evt_crew_youmu_arrival.png": "0489a0c1611ac839c8f4c14e532f866fb90ec0e59352ad1e14e66132c873cfb7",
  "assets/sprites/events/recycled/evt_recycled_youmu_arrival.png": "3a76db1a07f7b76dc47274bbd5c3befb95f2ee310d8f5e543f38f43194bc5ce9",
  "assets/sprites/events/special/evt_crew_satori_arrival.png": "0dfaed24c27806617cfa6dc63a37d3336e9d646dfd0991ec5596ea234904aa8e",
  "assets/sprites/events/recycled/evt_recycled_satori_arrival.png": "bf2eefb053480a2e38690cb01bdebfa27c7df885db1d415af0857251cfa54517",
  "assets/sprites/events/special/evt_crew_koishi_arrival.png": "cc824d6f1e7cb40593e334544bf7a816592c3d4d39fbc48659c02144cf59f818",
  "assets/sprites/events/recycled/evt_recycled_koishi_arrival.png": "a5022bbb560cdae9d8e891775b7d0eb193a913816d24289f825e74ca65f7b81a",
  "assets/sprites/events/special/evt_crew_remilia_arrival.png": "229f4260b3bb37012309d69f045a4f3f61c900798b1899bddfedb47de83e3862",
  "assets/sprites/events/recycled/evt_recycled_remilia_arrival.png": "16dd52542f20f3333ba26acb9c148662da4c7df636209c2c34be61bff440d110",
  "assets/sprites/events/special/evt_crew_flandre_arrival.png": "7f1c9dd654a00b77f671807bfc2931841bf926135aa33eb86e8c6c35219eb9cf",
  "assets/sprites/events/recycled/evt_recycled_flandre_arrival.png": "8087e78d0df9a844023ee4ddac06c00ccfbfded7256ab04f82738bf2ba7fcba1",
  "assets/sprites/events/special/evt_crew_orin_arrival.png": "b81ef62af889153ae50371258c106678b166b38637ac6c0b68420a617f5eebfc",
  "assets/sprites/events/recycled/evt_recycled_orin_arrival.png": "41abab6ffdc899cdcb29833bd014c6d8ab6b1515e964fa12680c9a166dab21a0",
  "assets/sprites/events/special/evt_crew_sanae_arrival.png": "b0421d5aad1d64f67d1727e1fc056245371520671d0fb2d404ea64f408d3465b",
  "assets/sprites/events/recycled/evt_recycled_sanae_arrival.png": "7152469d164afcec602e0fbd019ec6867d50547d4cc3470f49d8ed056394aaab",
  "assets/sprites/events/special/evt_crew_murasa_arrival.png": "c800616a97abac72619a124ad1d84cb73328895ac812f512bd970138523eac27",
  "assets/sprites/events/recycled/evt_recycled_murasa_arrival.png": "00f8b714ee5f6eb3821177f8be8f2e1f7cfb2b6571f9752babaf443a5c436c8f",
  "assets/sprites/events/special/evt_crew_nitori_arrival.png": "c4c1e521e8d6a450f536a942b43b3e17ef959755fca4d69e6118db6739a6c4c0",
  "assets/sprites/events/recycled/evt_recycled_nitori_arrival.png": "bde730296f9035b56617d1e7233474b229d36cd652fb5a8cb71e5f66b27dcef3"
}

const PAIRS := {
 "evt_duo_alice_flandre_crystal_sewing": ["alice", "flandre"],
 "evt_duo_flandre_sakuya_tea_splash": ["flandre", "sakuya"],
 "evt_duo_marisa_satori_secret_collection": ["marisa", "satori"],
 "evt_duo_reimu_utsuho_sun_offering": ["reimu", "utsuho"],
 "evt_duo_rin_utsuho_ghost_lantern": ["orin", "utsuho"],
 "evt_duo_seija_utsuho_gravity_sun": ["seija", "utsuho"],
 "evt_duo_koishi_sanae_unseen_miracle": ["koishi", "sanae"],
 "evt_duo_sanae_satori_faith_detector": ["sanae", "satori"],
 "evt_duo_sanae_seija_reverse_miracle": ["sanae", "seija"],
 "evt_duo_sanae_tewi_miracle_lottery": ["sanae", "tewi"],
 "evt_duo_chen_orin_dry_barrel_fish": ["chen", "orin"],
 "evt_duo_daiyousei_cirno_frozen_bucket": ["daiyousei", "cirno"],
 "evt_duo_larva_koishi_butterfly_chase": ["eternity_larva", "koishi"],
 "evt_duo_letty_okuu_snow_sun": ["letty_whiterock", "utsuho"],
 "evt_duo_lily_sanae_spring_blessing": ["lily_white", "sanae"],
 "evt_duo_luna_sakuya_coffee_heist": ["luna_child", "sakuya"],
 "evt_duo_lunasa_youmu_melancholy_slice": ["lunasa_prismriver", "youmu"],
 "evt_duo_lyrica_seija_upside_down_duet": ["lyrica_prismriver", "seija"],
 "evt_duo_merlin_flandre_manic_jam": ["merlin_prismriver", "flandre"],
 "evt_duo_rumia_mystia_midnight_grill": ["rumia", "mystia"],
 "evt_duo_star_nitori_sonar_radar": ["star_sapphire", "nitori"],
 "evt_duo_sunny_marisa_prism_laser": ["sunny_milk", "marisa"],
 "evt_duo_wriggle_alice_firefly_stage": ["wriggle", "alice"],
 "evt_duo_chen_koakuma_yarn_archive": ["chen", "koakuma"],
 "evt_duo_daiyousei_sakuya_herb_tea_service": ["daiyousei", "sakuya"],
 "evt_duo_larva_tewi_nectar_trap": ["eternity_larva", "tewi"],
 "evt_duo_letty_meiling_ice_sculpt_kungfu": ["letty_whiterock", "meiling"],
 "evt_duo_lily_nitori_spring_sprinkler": ["lily_white", "nitori"],
 "evt_duo_lunasa_patchouli_quiet_violin": ["lunasa_prismriver", "patchouli"],
 "evt_duo_lyrica_marisa_spark_synth": ["lyrica_prismriver", "marisa"],
 "evt_duo_merlin_okuu_furnace_fanfare": ["merlin_prismriver", "utsuho"],
 "evt_duo_rumia_murasa_anchor_fog": ["rumia", "murasa"],
 "evt_duo_star_youmu_starlight_pruning": ["star_sapphire", "youmu"],
 "evt_duo_chen_meiling_kungfu_lesson": ["chen", "meiling"],
 "evt_duo_daiyousei_murasa_anchor_polish": ["daiyousei", "murasa"],
 "evt_duo_letty_lily_winter_vs_spring": ["letty_whiterock", "lily_white"],
 "evt_duo_luna_patchouli_quiet_reading": ["luna_child", "patchouli"],
 "evt_duo_lunasa_merlin_tempo_clash": ["lunasa_prismriver", "merlin_prismriver"],
 "evt_duo_lyrica_koakuma_sheet_music": ["lyrica_prismriver", "koakuma"],
 "evt_duo_mystia_reisen_earplug_concert": ["mystia", "reisen"],
 "evt_duo_rumia_remilia_parasol_shade": ["rumia", "remilia"],
 "evt_duo_sunny_star_prank_blueprint": ["sunny_milk", "star_sapphire"],
 "evt_duo_wriggle_larva_bug_parade": ["wriggle", "eternity_larva"],
 "evt_duo_chen_nitori_fish_drone": ["chen", "nitori"],
 "evt_duo_larva_marisa_scale_jar": ["eternity_larva", "marisa"],
 "evt_duo_letty_patchouli_cool_tea": ["letty_whiterock", "patchouli"],
 "evt_duo_lily_flandre_flower_crown": ["lily_white", "flandre"],
 "evt_duo_luna_tewi_pitfall_trip": ["luna_child", "tewi"],
 "evt_duo_lunasa_lyrica_secret_duet": ["lunasa_prismriver", "lyrica_prismriver"],
 "evt_duo_mystia_youmu_sashimi_showdown": ["mystia", "youmu"],
 "evt_duo_rumia_cirno_brain_freeze": ["rumia", "cirno"],
 "evt_duo_star_satori_mind_vs_radar": ["star_sapphire", "satori"],
 "evt_duo_sunny_reimu_coin_mirage": ["sunny_milk", "reimu"],
 "evt_duo_daiyousei_reisen_herb_tea": ["daiyousei", "reisen"],
 "evt_duo_larva_youmu_garden_trim": ["eternity_larva", "youmu"],
 "evt_duo_luna_koishi_invisible_bump": ["luna_child", "koishi"],
 "evt_duo_lyrica_okuu_nuclear_beat": ["lyrica_prismriver", "utsuho"],
 "evt_duo_merlin_reimu_loud_wake": ["merlin_prismriver", "reimu"],
 "evt_duo_mystia_murasa_sea_shanty": ["mystia", "murasa"],
 "evt_duo_rumia_meiling_nap_stack": ["rumia", "meiling"],
 "evt_duo_star_marisa_telescope_race": ["star_sapphire", "marisa"],
 "evt_duo_sunny_sakuya_cookie_heist": ["sunny_milk", "sakuya"],
 "evt_duo_wriggle_sanae_bug_shrine": ["wriggle", "sanae"],
 "evt_duo_chen_remilia_red_yarn": ["chen", "remilia"],
 "evt_duo_daiyousei_alice_doll_tea": ["daiyousei", "alice"],
 "evt_duo_letty_sakuya_ice_sculpture": ["letty_whiterock", "sakuya"],
 "evt_duo_lily_satori_spring_report": ["lily_white", "satori"],
 "evt_duo_luna_murasa_anchor_nap": ["luna_child", "murasa"],
 "evt_duo_lunasa_koishi_silent_violin": ["lunasa_prismriver", "koishi"],
 "evt_duo_lyrica_reimu_busking_box": ["lyrica_prismriver", "reimu"],
 "evt_duo_merlin_orin_scrap_jazz": ["merlin_prismriver", "orin"],
 "evt_duo_sunny_seija_upside_mirror": ["sunny_milk", "seija"],
 "evt_duo_wriggle_tewi_pitfall_beetles": ["wriggle", "tewi"],
 "evt_duo_chen_sakuya_fish_prep": ["chen", "sakuya"],
 "evt_duo_larva_sanae_pollen_miracle": ["eternity_larva", "sanae"],
 "evt_duo_letty_orin_ice_sled": ["letty_whiterock", "orin"],
 "evt_duo_lily_cirno_snowball_petals": ["lily_white", "cirno"],
 "evt_duo_lunasa_reimu_calm_tea": ["lunasa_prismriver", "reimu"],
 "evt_duo_merlin_satori_too_loud_mind": ["merlin_prismriver", "satori"],
 "evt_duo_mystia_marisa_mushroom_grill": ["mystia", "marisa"],
 "evt_duo_rumia_koakuma_midnight_snack": ["rumia", "koakuma"],
 "evt_duo_star_flandre_crystal_prism": ["star_sapphire", "flandre"],
 "evt_duo_wriggle_nitori_beetle_mech": ["wriggle", "nitori"],
 "evt_duo_daiyousei_patchouli_herb_bookmark": ["daiyousei", "patchouli"],
 "evt_duo_larva_okuu_sun_butterfly": ["eternity_larva", "utsuho"],
 "evt_duo_lily_meiling_spring_stretch": ["lily_white", "meiling"],
 "evt_duo_luna_alice_quiet_sewing": ["luna_child", "alice"],
 "evt_duo_lunasa_murasa_foghorn_duet": ["lunasa_prismriver", "murasa"],
 "evt_duo_lyrica_orin_scrap_percussion": ["lyrica_prismriver", "orin"],
 "evt_duo_mystia_flandre_midnight_song": ["mystia", "flandre"],
 "evt_duo_star_reisen_ear_radar": ["star_sapphire", "reisen"],
 "evt_duo_sunny_cirno_melting_snowman": ["sunny_milk", "cirno"],
 "evt_duo_wriggle_koakuma_bookworm_rescue": ["wriggle", "koakuma"],
 "evt_duo_chen_reimu_catnip_shrine": ["chen", "reimu"],
 "evt_duo_daiyousei_youmu_flower_sword": ["daiyousei", "youmu"],
 "evt_duo_letty_remilia_winter_tea": ["letty_whiterock", "remilia"],
 "evt_duo_luna_seija_upside_coffee": ["luna_child", "seija"],
 "evt_duo_merlin_nitori_brass_megaphone": ["merlin_prismriver", "nitori"],
 "evt_duo_mystia_satori_soothing_ballad": ["mystia", "satori"],
 "evt_duo_rumia_sanae_shadow_puppets": ["rumia", "sanae"],
 "evt_duo_star_alice_starlight_dolls": ["star_sapphire", "alice"],
 "evt_duo_sunny_tewi_pitfall_refraction": ["sunny_milk", "tewi"],
 "evt_duo_wriggle_orin_night_lantern_patrol": ["wriggle", "orin"]
}

func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton29a timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _run() -> void:
	var crew := CrewCardRegistry.new()
	_check("35 crew", crew.load_from_file() and crew.get_card_count() == Baseline.count("crews"))
	var covered := {}
	for member in crew.get_all_cards():
		var id := str(member.id)
		var left := id in ["remilia", "daiyousei"]
		var raw := ConfigLoader.load_dict("res://data/crew/%s.json" % id)
		_check(id + " facing", raw.get("sprite_default_facing") == ("left" if left else "right") and CrewArtLibrary.card_needs_inverted_flip(member) == left)
		covered[id] = false

	var reg := EventCardRegistry.new()
	_check("clean registry", reg.load_from_file() and reg.get_last_load_errors().is_empty() and reg.get_card_count() == Baseline.count("events_cards") and reg.get_loaded_files().size() == Baseline.count("events_files"))
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	var art: Dictionary = manifest.event_illustrations
	var keys := art.keys()
	keys.sort()
	_check("exact references", keys.size() == Baseline.count("manifest_event_illustrations") and keys == reg.get_all_referenced_illustration_keys())
	_check("22 PNG", ARRIVALS.size() == 22)
	for rel: String in ARRIVALS:
		var path := "res://" + rel
		_check(rel, art.get(rel.get_file().get_basename()) == path and FileAccess.get_sha256(path) == ARRIVALS[rel] and _check_tex_and_import(path, Vector2(800, 450)))

	var engine := EventSystem.new()
	var roster := CrewSystem.new()
	var seen := {}
	var used := {}
	for card in reg.get_all_cards():
		_check(str(card.id), not seen.has(card.id))
		seen[card.id] = true
		if card.pool == &"dispatch_duo" and card.conditions.is_empty():
			for id in card.dispatch_crew_ids:
				if covered.has(str(id)):
					covered[str(id)] = true
	for id in covered:
		_check("dispatch " + id, covered[id])

	for i in range(1, 25):
		var sea := i > 21
		var rel := ("day_start/sea_encounters/recycled_arrival_sea_%02d" % (i - 21)) if sea else ("dispatch_duo/dispatch_duo_v05_%02d" % i)
		var path := "res://data/events/" + rel + ".json"
		var text := FileAccess.get_file_as_string(path)
		var clean := text.split("\n").size() <= 430
		for token in ["TODO", "FIXME", "trait_type", "需代码核验", "recruit_crew", "set_flag"]:
			clean = clean and not text.contains(token)
		var cards: Array = ConfigLoader.load_dict(path).cards
		var expected := 3 if i in [21, 24] else (4 if sea else 5)
		_check(rel, clean and cards.size() == expected)
		for card: Dictionary in cards:
			var key: String = card.illustration_key
			_check(key, not used.has(key) and reg.get_card(StringName(card.id)).get("illustration_key") == key)
			used[key] = true
			if sea:
				var id := key.trim_prefix("evt_recycled_").trim_suffix("_arrival")
				var ctx := {"crew": roster}
				roster.set("_captain_id", &"")
				var eligible := engine.evaluate_conditions(card.conditions, ctx)
				roster.set("_captain_id", StringName(id))
				_check("sea " + id, covered.has(id) and card.pool == "day_start" and card.options.size() == 3 and EventPoolBalancer.classify_day_start_bucket(card) == EventPoolBalancer.BUCKET_SEA_ENCOUNTER and eligible and not engine.evaluate_conditions(card.conditions, ctx))
			else:
				var img := "res://assets/sprites/events/dispatch_duo/v05/" + key + ".webp"
				_check("duo " + key, card.pool == "dispatch_duo" and card.conditions.is_empty() and card.dispatch_crew_ids == PAIRS.get(key) and art.get(key) == img and _check_tex_and_import(img, Vector2(800, 450)))
	_check("114 distinct additions", used.size() == 114 and PAIRS.size() == 103)
	# Reuse the 28B full production text scan and immutable file fingerprints.
	_test_fonts_and_redlines()
	for path in FOUR_FONTS:
		var font := FontFile.new()
		_check(path, font.load_dynamic_font(ProjectSettings.globalize_path(path)) == OK and font.get_supported_chars().length() == Baseline.cmap(path))
	print("Baton29A passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
