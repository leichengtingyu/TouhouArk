extends Node

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const SaveManagerScript = preload("res://core/save_manager.gd")

const MONSTER_SPECS := {
	"lantern": {"limb": "lure.png", "telegraph": 8.0, "sustained": 10.0, "retreat": 4.0},
	"octopus": {"limb": "arm.png", "telegraph": 10.0, "sustained": 10.0, "retreat": 4.0},
	"whale": {"limb": "fluke.png", "telegraph": 12.0, "sustained": 8.0, "retreat": 5.0},
}

var _passed := 0
var _failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		printerr("WATCHDOG: baton35 timeout")
		get_tree().quit(1))
	_run.call_deferred()


func _spawn(seed_val: int) -> Node:
	var g := SANDBOX.instantiate()
	g.launch_seed = seed_val
	g.artwork_gallery_path = "user://baton35_gallery_%d.json" % seed_val
	g.guest_chronicle_path = "user://baton35_guest_%d.json" % seed_val
	g.formal_save_path = "user://baton35_save_%d.json" % seed_val
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g._cycle.set_process(false)
	g._hazards.set_process(false)
	return g


func _goto_day(g: Node, day: int) -> void:
	g._cycle.day_index = day
	g._cycle.phase = GameCycle.Phase.DAY
	g._weather.override_forecast(g._weather.get_forecast_card_id())
	g._route.begin_day(g.run_seed, day, g._weather, "standard", g.voyage.target())


func _install(g: Node, block_id: StringName, x: int) -> int:
	var row: int = g._ops.get_decks()[0].floor_row
	var card: BlockDefinition = g._grid.block_rules[block_id]
	g._view.hull_tiers.unlocked_tier_index = maxi(g._view.hull_tiers.unlocked_tier_index, card.required_hull_tier)
	var origin := Vector2i(x, row - (card.size.y - 1))
	var oid: int = g._grid.place_occupant(origin, card.size, false, 1.0, block_id, card.slot_layer, card.traits)
	EventBus.grid_changed.emit()
	return oid


func _sources(g: Node) -> Array:
	return g._flood.get_stat_modifier_stack().export_state().entries.filter(func(r: Dictionary) -> bool: return str(r.source_id).begins_with("sea_monster/"))


func _biases(g: Node) -> Array:
	return g._hazards.get_target_biases().filter(func(r: Dictionary) -> bool: return str(r.source_id).begins_with("sea_monster/"))


func _force_single_card(g: Node, monster_id: String) -> void:
	var reg: SeaMonsterCardRegistry = g.sea_monster_adapter.system.registry
	var card: Dictionary = reg.get_card(monster_id)
	reg.load_from_array([card])


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	get_window().content_scale_size = Vector2i(1280, 720)
	_test_cards_and_12_textures()
	_test_safe_route_and_default_on()
	_test_monster_cycle_and_layers("lantern")
	_test_monster_cycle_and_layers("octopus")
	_test_monster_cycle_and_layers("whale")
	_test_lantern_counters()
	_test_octopus_counters_and_repair()
	_test_whale_ram_counter_and_save()
	_test_compound_silhouette()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_cards_and_12_textures() -> void:
	var reg := SeaMonsterCardRegistry.new()
	_check(reg.load_from_file() and reg.get_last_load_errors().is_empty(), "load 3 official sea monster cards with 0 errors")
	var ids := reg.get_all_ids()
	ids.sort()
	_check(ids == ["lantern", "octopus", "whale"], "official IDs == lantern/octopus/whale")
	for mid: String in MONSTER_SPECS:
		var spec: Dictionary = MONSTER_SPECS[mid]
		var card := reg.get_card(mid)
		_check(not card.is_empty() and bool(card.enabled) and int(card.min_day) == 5, "card valid & min_day=5: " + mid)
		var base := "res://assets/sprites/sea_monsters/" + mid + "/"
		var body := ResourceLoader.load(base + "body.png") as Texture2D
		var limb := ResourceLoader.load(base + str(spec.limb)) as Texture2D
		var badge := ResourceLoader.load(base + "badge.png") as Texture2D
		var warn := ResourceLoader.load(base + "warning.webp") as Texture2D
		_check(body != null and body.get_width() == 1280 and body.get_height() == 640, "body 1280x640: " + mid)
		_check(limb != null and limb.get_width() == 768 and limb.get_height() == 512, "limb 768x512: " + mid)
		if limb != null:
			var img: Image = limb.get_image()
			if img != null:
				var c0 := img.get_pixel(0, 0).a
				var c1 := img.get_pixel(767, 0).a
				var c2 := img.get_pixel(0, 511).a
				var c3 := img.get_pixel(767, 511).a
				_check(c0 == 0.0 and c1 == 0.0 and c2 == 0.0 and c3 == 0.0, "limb 4 corners transparent: " + mid)
		_check(badge != null and badge.get_width() == 128 and badge.get_height() == 128, "badge 128x128: " + mid)
		_check(warn != null and warn.get_width() == 800 and warn.get_height() == 450, "warning 800x450: " + mid)


func _test_safe_route_and_default_on() -> void:
	var g := _spawn(35001)
	_check(g.sea_monster_adapter.system.enabled, "main scene sea_monster_adapter enabled by default")
	_goto_day(g, 5)
	g._route.choose_safe()
	g._cycle.force_next_phase()
	_check(g.sea_monster_adapter.system.get_phase() == SeaMonsterSystem.Phase.IDLE and g.sea_monster_adapter.view == null,
		"D5 safe route triggers 0 sea monsters")
	g.free()


func _test_monster_cycle_and_layers(mid: String) -> void:
	var spec: Dictionary = MONSTER_SPECS[mid]
	var g := _spawn(35100 + mid.hash() % 100)
	_force_single_card(g, mid)
	_goto_day(g, 5)
	_check(g.confirm_route_risky(), "risky route locked for " + mid)
	g._cycle.force_next_phase()
	var adapter: SeaMonsterAdapter = g.sea_monster_adapter
	_check(adapter.system.get_phase() == SeaMonsterSystem.Phase.TELEGRAPH and adapter.view != null and adapter.view.visible,
		"telegraph active and view visible: " + mid)
	if adapter.view == null:
		g.free()
		return
	var v: SeaMonsterView = adapter.view
	_check(v.sea_mid.z_index == 1 and v.front.z_index == 13 and not v.sea_mid.z_as_relative and not v.front.z_as_relative and not v.z_as_relative,
		"absolute Z layers 1/13: " + mid)
	_check(v.sea_mid.texture != null and v.sea_mid.texture.get_width() == 1280 and v.front.texture != null and v.front.texture.get_width() == 768,
		"real textures mounted on sprites: " + mid)
	var mat_mid := v.sea_mid.material as ShaderMaterial
	var mat_front := v.front.material as ShaderMaterial
	_check(mat_mid != null and mat_front != null and mat_mid.get_shader_parameter("feather_px") == 8.0 and mat_front.get_shader_parameter("clip_interior") == true,
		"8px feather shader and clip_interior active: " + mid)
	_check(v.badge.mouse_filter == Control.MOUSE_FILTER_IGNORE and v.badge.visible, "badge ignores mouse and visible: " + mid)
	var evt_id := &"fixture_b35_modal"
	g._event_system.get_registry().register_card_for_test({"id": str(evt_id), "title": "海况", "pool": "salvage", "weight": 1, "options": [{"id": "a", "label": "好", "effects": []}, {"id": "b", "label": "关闭", "effects": []}]})
	_check(not g._event_system.trigger_card(evt_id, g.build_event_context()).is_empty() and not v.badge.visible, "modal hides badge: " + mid)
	g._event_system.close_modal_without_option()
	_check(v.badge.visible, "closing modal restores badge: " + mid)

	adapter.tick_night(float(spec.telegraph))
	_check(adapter.system.get_phase() == SeaMonsterSystem.Phase.SUSTAINED and v.front.visible,
		"sustained phase shows front limb: " + mid)
	adapter.tick_night(float(spec.sustained) + float(spec.retreat))
	_check(adapter.system.get_phase() == SeaMonsterSystem.Phase.IDLE and not v.visible and _sources(g).is_empty() and _biases(g).is_empty(),
		"retreat cleans all sources and hides view: " + mid)
	g.free()


func _test_lantern_counters() -> void:
	# 1) Uncountered shock applies -0.15 pump_efficiency
	var raw := _spawn(35201)
	_force_single_card(raw, "lantern")
	_goto_day(raw, 5)
	var before: float = raw._flood.get_effective_pump_efficiency_multiplier()
	raw.confirm_route_risky()
	raw._cycle.force_next_phase()
	raw.sea_monster_adapter.tick_night(8.0)
	_check(_sources(raw).size() == 1 and is_equal_approx(raw._flood.get_effective_pump_efficiency_multiplier(), before - 0.15),
		"lantern uncountered shock applies -0.15 MULT")
	raw.free()

	# 2) iku_oarfish_generator (discharge_coil prep) counters lantern shock after handoff
	var g := _spawn(35202)
	_force_single_card(g, "lantern")
	_goto_day(g, 5)
	g._economy.add_scrap(200, ScrapEconomy.REASON_EVENT)
	var iku_id := _install(g, &"iku_oarfish_generator", 4)
	_check(iku_id > 0 and g.oddity_adapter.try_prepare(iku_id), "prepare iku_oarfish_generator (id=%d)" % iku_id)
	g.confirm_route_risky()
	g._cycle.force_next_phase()
	_check(not bool(g.oddity_adapter.runtime.export_state().prep.get("used", true)), "prep reserved across oddity night_start for lantern strike")
	g.sea_monster_adapter.tick_night(8.0)
	_check(_sources(g).is_empty() and bool(g.oddity_adapter.runtime.export_state().prep.get("used", false)),
		"iku_oarfish_generator discharge_coil blocks lantern shock")
	g.free()

	# 3) miko_ten_ear_pipenetwork_L (echo_listen prep) blocks lantern lure immediately
	var gm := _spawn(35203)
	_force_single_card(gm, "lantern")
	_goto_day(gm, 5)
	gm._economy.add_scrap(200, ScrapEconomy.REASON_EVENT)
	var miko_id := _install(gm, &"miko_ten_ear_pipenetwork_L", 4)
	_check(miko_id > 0 and gm.oddity_adapter.try_prepare(miko_id), "prepare miko_ten_ear_pipenetwork_L (id=%d)" % miko_id)
	gm.confirm_route_risky()
	gm._cycle.force_next_phase()
	_check(bool(gm.oddity_adapter.runtime.export_state().prep.get("used", false)), "miko echo_listen consumed to block lantern lure")
	gm.free()


func _test_octopus_counters_and_repair() -> void:
	# 1) suwako_frog_bellows (bellows_surge prep) replaces tangle with +0.20 boost
	var g := _spawn(35301)
	_force_single_card(g, "octopus")
	_goto_day(g, 5)
	g._economy.add_scrap(200, ScrapEconomy.REASON_EVENT)
	var frog_id := _install(g, &"suwako_frog_bellows", 4)
	_check(frog_id > 0 and g.oddity_adapter.try_prepare(frog_id), "prepare suwako_frog_bellows (id=%d)" % frog_id)
	var base_pump: float = g._flood.get_effective_pump_efficiency_multiplier()
	g.confirm_route_risky()
	g._cycle.force_next_phase()
	_check(not bool(g.oddity_adapter.runtime.export_state().prep.get("used", true)), "frog bellows_surge reserved for octopus strike")
	g.sea_monster_adapter.tick_night(10.0)
	_check(bool(g.oddity_adapter.runtime.export_state().prep.get("used", false)) and is_equal_approx(g._flood.get_effective_pump_efficiency_multiplier(), base_pump + 0.20),
		"suwako_frog_bellows replaces octopus tangle with +0.20 boost")
	g.free()

	# 2) hina_misfortune_spindryer (spin_ward prep) shortens tangle to 4.0s
	var gh := _spawn(35302)
	_force_single_card(gh, "octopus")
	_goto_day(gh, 5)
	gh._economy.add_scrap(200, ScrapEconomy.REASON_EVENT)
	var hina_id := _install(gh, &"hina_misfortune_spindryer", 4)
	_check(hina_id > 0 and gh.oddity_adapter.try_prepare(hina_id), "prepare hina_misfortune_spindryer (id=%d)" % hina_id)
	gh.confirm_route_risky()
	gh._cycle.force_next_phase()
	gh.sea_monster_adapter.tick_night(10.0)
	_check(_sources(gh).size() == 1, "shortened tangle active at strike")
	gh.sea_monster_adapter.tick_night(4.0)
	_check(_sources(gh).is_empty(), "hina spin_ward shortens octopus tangle to 4.0s")
	gh.free()

	# 3) Repairing anchored bottom hazard releases tangle early
	var gr := _spawn(35303)
	_force_single_card(gr, "octopus")
	_goto_day(gr, 5)
	gr.confirm_route_risky()
	gr._cycle.force_next_phase()
	var atk_side: String = str(gr.sea_monster_adapter.system.export_state().encounter.side)
	var anchor: Interactable = null
	for cell: Vector2i in gr._hazards.get_zone_candidate_cells("bottom_deck", "leak"):
		if gr.sea_monster_adapter._side(cell) == atk_side and gr._hazards.spawn_at(&"leak", cell):
			anchor = gr._hazards.get_active_hazards().back()
			break
	gr.sea_monster_adapter.tick_night(10.0)
	_check(_sources(gr).size() == 1 and anchor != null, "anchored octopus tangle active")
	if anchor != null:
		gr._hazards._resolve(anchor, HazardManager.OUTCOME_REPAIRED)
		gr.sea_monster_adapter.tick_night(0.1)
		_check(_sources(gr).is_empty(), "repairing anchor clears octopus tangle early")
	gr.free()


func _test_whale_ram_counter_and_save() -> void:
	# Install fortress_ironclad_ram_1x1 on both sides? Compute deterministic attack side via dry run first.
	var probe := _spawn(35401)
	_force_single_card(probe, "whale")
	_goto_day(probe, 5)
	probe.confirm_route_risky()
	probe._cycle.force_next_phase()
	var atk_side: String = str(probe.sea_monster_adapter.system.export_state().encounter.side)
	var saved_full: Dictionary = probe.export_state()
	_check(saved_full.has("sea_monster"), "formal save includes sea_monster when active")
	probe.sea_monster_adapter.tick_night(12.0)
	var loaded_ok: bool = probe.import_state(JSON.parse_string(JSON.stringify(saved_full)))
	_check(loaded_ok and probe.sea_monster_adapter.system.get_phase() == SeaMonsterSystem.Phase.TELEGRAPH,
		"formal save reload restores active whale without re-strike")
	var legacy_v05 := saved_full.duplicate(true)
	legacy_v05.erase("sea_monster")
	_check(probe.import_state(legacy_v05) and probe.sea_monster_adapter.system.get_phase() == SeaMonsterSystem.Phase.IDLE and _biases(probe).is_empty(),
		"v0.5 save without sea_monster key loads cleanly")
	probe.free()

	var defended := _spawn(35401)
	_force_single_card(defended, "whale")
	_goto_day(defended, 5)
	var edges: Vector2i = defended._ops.hull_edges()
	var ram_x: int = edges.x if atk_side == "left" else edges.y - 1
	var ram_id := _install(defended, &"fortress_ironclad_ram_1x1", ram_x)
	_check(ram_id > 0, "installed ironclad ram on side %s at x=%d" % [atk_side, ram_x])
	defended.confirm_route_risky()
	defended._cycle.force_next_phase()
	defended.sea_monster_adapter.tick_night(12.0)
	_check(_biases(defended).is_empty(), "same-side ironclad ram blocks whale slap")
	defended._cycle.force_next_phase()
	_check(_biases(defended).is_empty() and _sources(defended).is_empty(), "dawn leaves 0 sea_monster sources")
	defended.free()


func _test_compound_silhouette() -> void:
	var g := _spawn(35501)
	_force_single_card(g, "lantern")
	g.voyage.voyage_mode = "endless"
	g._cycle.day_index = g.voyage.interval() * 2
	var reg: WeatherCardRegistry = g._weather.get_registry()
	var wcards: Array = reg.get_all_cards()
	var found := false
	for a: Dictionary in wcards:
		for b: Dictionary in wcards:
			if g._weather.override_forecast_pair(a.id, b.id):
				found = true
				break
		if found:
			break
	_check(found, "compound pair active for silhouette test")
	g._cycle.force_next_phase()
	_check(g.sea_monster_adapter.system.export_state().encounter.get("silhouette_only", false),
		"compound weather sets silhouette_only")
	g.sea_monster_adapter.tick_night(8.0)
	_check(_sources(g).is_empty() and _biases(g).is_empty(), "silhouette-only deals 0 modifiers/biases")
	g.free()
