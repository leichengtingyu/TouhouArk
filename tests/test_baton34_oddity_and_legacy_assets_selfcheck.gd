extends Node

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const SaveManagerScript = preload("res://core/save_manager.gd")

const ODDITY_SPECS := {
	"iku_oarfish_generator": {"art": "01_iku_oarfish_generator", "dim": 128, "offsets": 1, "min_day": 4},
	"mokou_fuji_boiler": {"art": "02_mokou_fuji_boiler", "dim": 128, "offsets": 1, "min_day": 4},
	"suwako_frog_bellows": {"art": "03_suwako_frog_bellows", "dim": 128, "offsets": 1, "min_day": 4},
	"yuyuko_agitator_tub": {"art": "04_yuyuko_agitator_tub", "dim": 128, "offsets": 1, "min_day": 5},
	"yukari_gap_beauty_machine": {"art": "05_yukari_gap_beauty_machine", "dim": 128, "offsets": 1, "min_day": 5},
	"taisui_catfish_generator_L": {"art": "06_taisui_catfish_generator_L", "dim": 256, "offsets": 3, "min_day": 6},
	"hina_misfortune_spindryer": {"art": "08_hina_misfortune_spindryer", "dim": 128, "offsets": 1, "min_day": 5},
	"eirin_hourai_ricecooker": {"art": "09_eirin_hourai_ricecooker", "dim": 128, "offsets": 1, "min_day": 6},
	"miko_ten_ear_pipenetwork_L": {"art": "10_miko_ten_ear_pipenetwork_L", "dim": 256, "offsets": 3, "min_day": 6},
	"byakuren_cyber_arcade_revL": {"art": "11_byakuren_cyber_arcade_revL", "dim": 256, "offsets": 3, "min_day": 7},
}

const LEGACY_IDS := [
	"weather_abyss_phantom_compass",
	"milestone_day12_sunken_torii",
	"milestone_day16_clockwork_maelstrom",
	"milestone_day20_blood_moon_tide",
	"milestone_day25_gensokyo_dawn",
]

var _passed := 0
var _failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		printerr("WATCHDOG: baton34 timeout")
		get_tree().quit(1))
	_run.call_deferred()


func _spawn(seed_val: int) -> Node:
	var g := SANDBOX.instantiate()
	g.launch_seed = seed_val
	g.artwork_gallery_path = "user://baton34_gallery_%d.json" % seed_val
	g.guest_chronicle_path = "user://baton34_guest_%d.json" % seed_val
	g.formal_save_path = "user://baton34_save_%d.json" % seed_val
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g._artworks.acquired.disconnect(g._on_artwork_acquired)
	g.blueprints.enabled = true
	return g


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	get_window().content_scale_size = Vector2i(1280, 720)
	_test_oddity_catalog_and_textures()
	_test_l_shapes_in_sandbox("taisui_catfish_generator_L", true)
	_test_l_shapes_in_sandbox("miko_ten_ear_pipenetwork_L", true)
	_test_l_shapes_in_sandbox("byakuren_cyber_arcade_revL", false)
	_test_oddity_salvage_guarantee_and_cooldown()
	_test_legacy_cards_and_persistence()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_oddity_catalog_and_textures() -> void:
	var raw_blocks := BlockCatalog.furniture_data()
	var extras: Array = (raw_blocks.get("milestone_blocks", []) as Array).duplicate(true)
	var m2_cfg := ConfigLoader.load_dict("res://data/m2_config.json")
	for ex: Variant in (m2_cfg.get("blocks_extra", []) as Array):
		if ex is Dictionary:
			extras.append((ex as Dictionary).duplicate(true))
	var catalog := BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, m2_cfg.get("blocks", {}) as Dictionary, extras)
	var art_lib := CrewArtLibrary.new()
	art_lib.load_from_manifest()
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	var sprites: Dictionary = manifest.get("sprites", {}) as Dictionary
	var illus: Dictionary = manifest.get("event_illustrations", {}) as Dictionary

	for id: String in ODDITY_SPECS:
		var spec: Dictionary = ODDITY_SPECS[id]
		var bid := StringName(id)
		var def: BlockDefinition = catalog.get(bid)
		_check(def != null, "catalog loads " + id)
		if def == null:
			continue
		_check(def.required_hull_tier == 2, "hull tier 2 for " + id)
		_check(def.build_tab == "special", "special build_tab for " + id)
		_check(def.art_key == spec.art, "art_key matches " + id)
		_check(def.get_occupied_offsets().size() == int(spec.offsets), "footprint count " + id)
		_check(sprites.has(spec.art), "manifest sprites has " + str(spec.art))
		var tex := art_lib.get_texture(spec.art)
		_check(tex != null, "texture loadable for " + id)
		if tex != null:
			_check(int(tex.get_width()) == int(spec.dim) and int(tex.get_height()) == int(spec.dim),
				"texture size %dx%d for %s (got %dx%d)" % [spec.dim, spec.dim, id, tex.get_width(), tex.get_height()])
		var ill_key := "evt_salvage_oddity_" + id
		_check(illus.has(ill_key), "manifest event_illustrations has " + ill_key)
		var ill_path: String = str(illus.get(ill_key, ""))
		var ill_tex := ResourceLoader.load(ill_path) as Texture2D
		_check(ill_tex != null and int(ill_tex.get_width()) == 800 and int(ill_tex.get_height()) == 450,
			"oddity salvage webp 800x450: " + ill_key)
		_check(not def.daily_prep.is_empty() and not def.counter_tags.is_empty(), "daily_prep & counter_tags present: " + id)


func _test_l_shapes_in_sandbox(block_id: String, is_pos_l: bool) -> void:
	var g := _spawn(34100 + block_id.hash() % 100)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	g._view.hull_tiers.unlocked_tier_index = 2
	g._event_system._flags["bp_" + block_id] = true
	g._economy.add_scrap(1000, ScrapEconomy.REASON_EVENT)
	g._economy.add_spirit_jade(10, ScrapEconomy.REASON_EVENT)

	var row: int = ops.get_decks()[0].floor_row
	var foot := Vector2i(4, row)
	var anchor := foot + Vector2i.UP
	var gap := anchor + Vector2i.RIGHT if is_pos_l else anchor
	var bid := StringName(block_id)
	ctl.select_block(bid)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	var preview := ctl.get_preview_state(foot)
	_check(preview.get("footprint_cells", []).size() == 3 and not preview.footprint_cells.has(gap),
		"preview exact 3-cell mask for " + block_id)
	if not ctl.place_at(foot):
		_check(false, "place formal L-shape %s: %s" % [block_id, preview])
		g.free()
		return
	var oid := grid.get_occupant_id_at(foot)
	_check(oid > 0 and grid.get_occupant(oid).origin == anchor and not grid.is_occupied(gap),
		"placed origin and empty gap for " + block_id)

	ctl.select_block(&"pump_1x1")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.place_at(gap), "pump_1x1 fits inside gap of " + block_id)
	var pump_id := grid.get_occupant_id_at(gap)
	_check(pump_id > 0 and pump_id != oid, "pump occupies gap independently for " + block_id)

	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl.remove_at(gap) and grid.get_occupant(oid) != null, "remove pump only: " + block_id)
	_check(ctl.request_undo() and grid.get_occupant_id_at(gap) == pump_id, "undo pump removal: " + block_id)
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl.remove_at(foot) and grid.get_occupant_id_at(gap) == pump_id, "remove L-shape preserves pump: " + block_id)
	_check(ctl.request_undo() and grid.get_occupant(oid).get_occupied_cells().size() == 3 and grid.get_occupant_id_at(gap) == pump_id,
		"undo L-shape preserves pump: " + block_id)

	if is_pos_l:
		ctl._try_expand_deck(Vector2i(3, row))
	var dest := anchor + (Vector2i(-1, 0) if is_pos_l else Vector2i(1, 0))
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl.remove_at(gap), "clear plug before move: " + block_id)
	ctl.set_mode(BuildController.BuildMode.MOVE)
	_check(ctl._enter_move_place(oid, foot) and ctl._commit_move(dest), "move formal L-shape: " + block_id)
	_check(grid.get_occupant(oid).origin == dest and grid.get_occupant(oid).get_occupied_cells().size() == 3,
		"moved L-shape keeps 3 cells: " + block_id)
	_check(ctl.request_undo() and grid.get_occupant(oid).origin == anchor, "undo move: " + block_id)
	_check(ctl.request_undo() and grid.get_occupant_id_at(gap) == pump_id, "undo plug clear: " + block_id)

	var snap: Dictionary = g.export_state()
	var mgr := SaveManagerScript.new(g.formal_save_path)
	_check(mgr.write(snap) == OK, "save write " + block_id)
	var loaded := mgr.read()
	_check(loaded.get("error") == OK and g.import_state(loaded.get("state", {})), "save load " + block_id)
	_check(grid.get_occupant(oid).get_occupied_cells().size() == 3 and grid.get_occupant_id_at(gap) == pump_id,
		"save roundtrip preserves L-shape and pump: " + block_id)
	g.free()


func _test_oddity_salvage_guarantee_and_cooldown() -> void:
	var g := _spawn(34222)
	var es: EventSystem = g._event_system
	var reg: EventCardRegistry = es.get_registry()
	var adapter: OddityContraptionAdapter = g.oddity_adapter
	_check(adapter != null, "formal oddity adapter active")

	for id: String in ODDITY_SPECS:
		var ev_id := StringName("salvage_oddity_" + id)
		var card := reg.get_card(ev_id)
		_check(not card.is_empty(), "salvage card loaded: " + str(ev_id))
		if card.is_empty():
			continue
		_check(int(card.get("priority", -1)) == 0 and int(card.get("cooldown_days", -1)) == 3 and not bool(card.get("unique_per_run", true)),
			"salvage metadata ok: " + str(ev_id))

	# Move to Day 7 so all 10 oddity salvage cards meet min_day.
	g._cycle.day_index = 7
	es.on_day_started(7)
	g._day_ap_remaining = 10
	for _i: int in 2:
		_check(g.perform_day_salvage(), "salvage seat %d opens" % (_i + 1))
		var first_opt := StringName(str(es.get_active_card().options[0].id))
		es.resolve_option(first_opt, g.build_event_context())
	_check(g.perform_day_salvage(), "3rd salvage seat opens")
	var third_id := str(es.get_active_event_id())
	_check(third_id.begins_with("salvage_oddity_"), "3rd salvage guarantee picks oddity card (got %s)" % third_id)
	var slug := third_id.trim_prefix("salvage_oddity_")
	var scrap_before: int = g._economy.get_scrap()
	var jade_before: int = g._economy.get_spirit_jade()
	_check(es.resolve_option(&"salvage_parts", g.build_event_context()), "option B resolves")
	_check(not es.has_flag("bp_" + slug), "option B does not unlock blueprint")
	_check(g._economy.get_scrap() > scrap_before or g._economy.get_spirit_jade() > jade_before, "option B gives reward")
	_check(g._economy.get_spirit_jade() - jade_before <= 1, "option B net jade <= 1")

	# On same day (cooldown active), eligibility must reject this card.
	var ctx_d7: Dictionary = es._build_eval_context(7, g.build_event_context())
	_check(not es._is_card_eligible(reg.get_card(StringName(third_id)), 7, ctx_d7), "cooldown blocks immediate re-entry")

	# Advance 3 days (Day 10): cooldown cleared and card re-enters; choosing Option A sets flag and opens BlueprintUnlockModal.
	g._cycle.day_index = 10
	es.on_day_started(10)
	var ctx_d10: Dictionary = es._build_eval_context(10, g.build_event_context())
	_check(es._is_card_eligible(reg.get_card(StringName(third_id)), 10, ctx_d10), "card eligible after 3-day cooldown")
	_check(not es.trigger_card(StringName(third_id), g.build_event_context()).is_empty(), "card re-enters after 3-day cooldown")
	_check(es.resolve_option(&"take_blueprint", g.build_event_context()), "option A resolves")
	_check(es.has_flag("bp_" + slug), "option A sets bp flag")
	_check(g.blueprints.visible, "BlueprintUnlockModal shown after option A")
	g.blueprints._advance()
	ctx_d10 = es._build_eval_context(10, g.build_event_context())
	_check(not es._is_card_eligible(reg.get_card(StringName(third_id)), 10, ctx_d10), "unlocked card permanently leaves pool")
	g.free()


func _test_legacy_cards_and_persistence() -> void:
	var g := _spawn(34333)
	var es: EventSystem = g._event_system
	var reg: EventCardRegistry = es.get_registry()
	var illus: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json").get("event_illustrations", {}) as Dictionary

	for id: String in LEGACY_IDS:
		var card := reg.get_card(StringName(id))
		_check(not card.is_empty(), "legacy card loaded: " + id)
		var ill_key := "evt_" + id
		var ill_path: String = str(illus.get(ill_key, ""))
		var tex := ResourceLoader.load(ill_path) as Texture2D
		_check(tex != null and int(tex.get_width()) == 800 and int(tex.get_height()) == 450,
			"legacy webp 800x450: " + ill_key)

	# Compass calibration
	var compass := reg.get_card(&"weather_abyss_phantom_compass")
	_check(int(compass.priority) == 5 and int(compass.weight) == 12 and int(compass.cooldown_days) == 3,
		"compass calibrated priority=5 weight=12 cooldown=3")
	g._cycle.day_index = 6
	es.on_day_started(6)
	g._weather.override_forecast(&"rogue_wave")
	var s0: int = g._economy.get_scrap()
	var j0: int = g._economy.get_spirit_jade()
	_check(not es.trigger_card(&"weather_abyss_phantom_compass", g.build_event_context()).is_empty(), "compass triggers on D6")
	_check(es.resolve_option(&"follow_the_compass", g.build_event_context()), "compass opt 1 resolves")
	_check(g._economy.get_spirit_jade() == j0 + 2 and g._economy.get_scrap() == s0, "compass opt 1 pure +2 jade 0 scrap")

	# Day 12 Torii calibration: unique, threshold >= 3 jade without deduct/refund
	var d12 := reg.get_card(&"milestone_day12_sunken_torii")
	_check(bool(d12.unique_per_run), "day12 unique_per_run")
	g._cycle.day_index = 12
	es.on_day_started(12)
	g._economy.add_spirit_jade(3, ScrapEconomy.REASON_EVENT)
	var j12: int = g._economy.get_spirit_jade()
	_check(not es.trigger_card(&"milestone_day12_sunken_torii", g.build_event_context()).is_empty(), "day12 triggers")
	_check(es.resolve_option(&"offer_at_the_torii", g.build_event_context()), "day12 opt 1 resolves")
	_check(g._economy.get_spirit_jade() == j12, "day12 opt 1 threshold keeps jade with no deduct/refund")

	# Save/load across days must not re-grant day12 unique milestone
	var mgr := SaveManagerScript.new(g.formal_save_path)
	_check(mgr.write(g.export_state()) == OK, "save write after day12")
	var loaded := mgr.read()
	_check(loaded.get("error") == OK and g.import_state(loaded.state), "save load after day12")
	g._cycle.day_index = 13
	es.on_day_started(13)
	var ctx_d13: Dictionary = es._build_eval_context(13, g.build_event_context())
	_check(not es._is_card_eligible(d12, 13, ctx_d13), "day12 does not re-grant after reload")

	# Day 16 Maelstrom: +16 scrap / +2 jade
	var d16 := reg.get_card(&"milestone_day16_clockwork_maelstrom")
	_check(bool(d16.unique_per_run), "day16 unique_per_run")
	g._cycle.day_index = 16
	es.on_day_started(16)
	var j16: int = g._economy.get_spirit_jade()
	_check(not es.trigger_card(&"milestone_day16_clockwork_maelstrom", g.build_event_context()).is_empty(), "day16 triggers")
	_check(es.resolve_option(&"log_the_rhythm", g.build_event_context()) and g._economy.get_spirit_jade() == j16 + 2, "day16 opt 3 +2 jade")

	# Day 20 Blood Moon: real -8 scrap for +2 jade
	var d20 := reg.get_card(&"milestone_day20_blood_moon_tide")
	_check(bool(d20.unique_per_run), "day20 unique_per_run")
	g._cycle.day_index = 20
	es.on_day_started(20)
	g._economy.add_scrap(20, ScrapEconomy.REASON_EVENT)
	var s20: int = g._economy.get_scrap()
	var j20: int = g._economy.get_spirit_jade()
	_check(not es.trigger_card(&"milestone_day20_blood_moon_tide", g.build_event_context()).is_empty(), "day20 triggers")
	_check(es.resolve_option(&"forge_the_red_armor", g.build_event_context()), "day20 opt 3 resolves")
	_check(g._economy.get_scrap() == s20 - 8 and g._economy.get_spirit_jade() == j20 + 2, "day20 opt 3 real -8 scrap +2 jade")

	# Day 25 Dawn: +3 jade 0 scrap, single temp buff
	var d25 := reg.get_card(&"milestone_day25_gensokyo_dawn")
	_check(bool(d25.unique_per_run), "day25 unique_per_run")
	var d25_mods := 0
	for eff: Dictionary in d25.options[0].effects:
		if eff.type == "add_temp_modifier":
			d25_mods += 1
	_check(d25_mods == 1, "day25 opt 1 has single temp buff")
	g._cycle.day_index = 25
	es.on_day_started(25)
	var s25: int = g._economy.get_scrap()
	var j25: int = g._economy.get_spirit_jade()
	_check(not es.trigger_card(&"milestone_day25_gensokyo_dawn", g.build_event_context()).is_empty(), "day25 triggers")
	_check(es.resolve_option(&"sound_the_horn", g.build_event_context()), "day25 opt 1 resolves")
	_check(g._economy.get_spirit_jade() == j25 + 3 and g._economy.get_scrap() == s25, "day25 opt 1 pure +3 jade 0 scrap")

	# Day 3 short voyage must not trigger late milestones
	g.free()
	var short_g := _spawn(34444)
	short_g._cycle.day_index = 3
	short_g._event_system.on_day_started(3)
	var short_ctx: Dictionary = short_g._event_system._build_eval_context(3, short_g.build_event_context())
	for mid: String in ["milestone_day12_sunken_torii", "milestone_day16_clockwork_maelstrom", "milestone_day20_blood_moon_tide", "milestone_day25_gensokyo_dawn"]:
		_check(not short_g._event_system._is_card_eligible(short_g._event_system.get_registry().get_card(StringName(mid)), 3, short_ctx), "short voyage blocks " + mid)
	short_g.free()
