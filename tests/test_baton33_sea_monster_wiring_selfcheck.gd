extends Node

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const PREP := &"fixture_sea_prep"
const WATCH := &"fixture_power_watch"
const RAM := &"fixture_side_ram"
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		printerr("WATCHDOG: 33 timeout")
		get_tree().quit(1))
	_run.call_deferred()


func _card(id: String, actions: Array, rules: Array = [], side: String = "left") -> Dictionary:
	return {"id": id, "enabled": true, "min_day": 1, "weight": 1, "voyage_modes": ["standard", "endless"],
		"encounter_tags": ["risky", "endless_peak"], "phases": {"telegraph": 1, "strike": 0, "sustained": 3, "retreat": 1},
		"attack_side": side, "actions": actions, "counter_rules": rules, "visual_assets": {"body": "", "front": "", "badge": ""}}


func _pressure(id: String, anchor: bool = false) -> Dictionary:
	return {"id": id, "type": "apply_flood_modifier", "phase": "strike", "stat_key": "pump_efficiency", "op": 1, "value": -0.15, "duration_sec": 3, "ends_on_repair": anchor}


func _cards() -> Array[Dictionary]:
	return [
		_card("fixture_lantern", [{"id": "lure", "phase": "telegraph", "type": "emit_warning", "message": "海怪预警"}, _pressure("shock")], [
			{"action_id": "lure", "traits": ["fixture_watch"], "requires_power": true},
			{"action_id": "shock", "counter_tags": ["fixture_prep"], "prep_tag": "charge"}]),
		_card("fixture_octopus", [_pressure("tangle", true)]),
		_card("fixture_whale", [{"id": "slap", "phase": "strike", "type": "apply_target_bias", "zone": "bottom_deck", "weight_multiplier": 2.0, "duration_sec": 3, "requires_side_candidate": true}], [{"action_id": "slap", "counter_tags": ["fixture_ram"], "side": "attack"}]),
	]


func _spawn(facilities: bool = false) -> Node:
	var g := SANDBOX.instantiate()
	g.launch_seed = 33123
	g.artwork_gallery_path = "user://baton33_gallery.json"
	g.formal_save_path = "user://baton33_save.json"
	g.set_auto_day_events_enabled(false)
	if facilities:
		g.additional_block_cards.assign([
			{"id": str(PREP), "display_name": "备料设施", "size": [1, 1], "build_tab": "special", "daily_prep": {"tag": "charge", "scrap_cost": 10}, "counter_tags": ["fixture_prep"]},
			{"id": str(WATCH), "display_name": "望楼", "size": [1, 1], "build_tab": "special", "consumes_power": true, "power_draw": 1, "traits": ["fixture_watch"]},
			{"id": str(RAM), "display_name": "防护设施", "size": [1, 1], "build_tab": "special", "counter_tags": ["fixture_ram"]},
		])
	add_child(g)
	g.set_process(false)
	g._cycle.set_process(false)
	g._hazards.set_process(false)
	return g


func _day_two(g: Node) -> void:
	for i: int in 3:
		g._cycle.force_next_phase()
	if not g._route.is_offer_open():
		g._weather.override_forecast(g._weather.get_forecast_card_id())
		g._route.begin_day(g.run_seed, g._cycle.day_index, g._weather, "standard", g.voyage.target())


func _risk(g: Node) -> bool:
	return g.confirm_route_risky()


func _install(g: Node, id: StringName, x: int) -> int:
	var row: int = g._ops.get_decks()[0].floor_row
	var card: BlockDefinition = g._grid.block_rules[id]
	var occupant: int = g._grid.place_occupant(Vector2i(x, row), card.size, false, 1.0, id, card.slot_layer, card.traits)
	EventBus.grid_changed.emit()
	return occupant


func _baseline(injected: bool) -> Dictionary:
	seed(33123)
	var g := _spawn()
	var adapter: SeaMonsterAdapter = g.sea_monster_adapter
	check(adapter.system.enabled, "main scene sea monster switch enabled by default")
	adapter.set_enabled(false)
	if injected:
		adapter.system.registry.load_from_array(_cards())
	else:
		adapter.system.registry.clear()
	check(not adapter.system.enabled and adapter.view == null, "default disabled no view")
	_day_two(g)
	var route: Dictionary = g._route.export_state()
	var forecast: Dictionary = g._weather.export_state()
	check(_risk(g), "baseline route selected")
	g._cycle.force_next_phase()
	var steps := 0
	while g._cycle.phase == GameCycle.Phase.NIGHT and g.voyage.run_state == "running" and steps < 1000:
		g._process(0.2)
		g._hazards.advance(0.2)
		g._cycle.advance(0.2)
		steps += 1
	var data := {"route": route, "forecast": forecast, "hull": g._hazards.get_hull(), "water": g.water_ratio(), "weather_rng": g._weather.get_weather_rng().state, "compound_rng": g._weather.get_compound_rng().state, "hazards": g._hazards.export_state(), "global_rng": randi()}
	check(adapter.view == null and not g.export_state().has("sea_monster"), "disabled does not produce saved encounter")
	g.free()
	return data


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	get_window().content_scale_size = Vector2i(1280, 720)
	check(_baseline(false) == _baseline(true), "same seed empty vs populated disabled identical")
	_check_prep_and_view()
	_check_anchor_and_save()
	_check_bias()
	_check_compound_and_endless()
	var safe := _spawn()
	_day_two(safe)
	safe.sea_monster_adapter.system.registry.load_from_array([_cards()[0]])
	safe.sea_monster_adapter.set_enabled(true)
	safe._route.choose_safe()
	safe._cycle.force_next_phase()
	check(safe.sea_monster_adapter.system.get_phase() == SeaMonsterSystem.Phase.IDLE and safe.sea_monster_adapter.view == null, "enabled safe route has no encounter")
	safe.free()
	for path: String in ["res://core/sea_monster_adapter.gd", "res://scenes/sea_monster_view.gd"]:
		var src := FileAccess.get_file_as_string(path)
		for literal: String in ["lantern", "octopus", "whale", str(PREP), str(WATCH), str(RAM), "pump_1x1", "fortress_ironclad_ram_1x1"]:
			check(not src.contains('"%s"' % literal), "no content ID " + literal)
		check(not src.contains("spawn_at("), "no debug hazard spawning")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


func _check_prep_and_view() -> void:
	var g := _spawn(true)
	_day_two(g)
	var adapter: SeaMonsterAdapter = g.sea_monster_adapter
	check(adapter.system.registry.load_from_array(_cards()), "three card fixture accepted")
	adapter.system.registry.load_from_array([_cards()[0]])
	adapter.set_enabled(true)
	check(adapter.can_preview_risky() and "海怪预警" in g.build_route_modal_view().route_subtitle, "eligible route daytime notice")
	var watch_id := _install(g, WATCH, 6)
	var prep_id := _install(g, PREP, 4)
	check(watch_id > 0 and prep_id > 0, "installed facilities")
	g._economy.add_scrap(100, ScrapEconomy.REASON_EVENT)
	var cash: int = g._economy.get_scrap()
	check(g.oddity_adapter.try_prepare(prep_id) and g._economy.get_scrap() == cash - 10, "32 paid marker")
	var layout: Array = g.oddity_adapter.get_counter_snapshot()
	var watch: Array = layout.filter(func(item: Dictionary) -> bool: return item.instance_key == str(watch_id))
	check(not watch.is_empty() and watch[0].powered, "watch actual allocation")
	check(_risk(g), "selected risky route")
	g._cycle.force_next_phase()
	var phase := adapter.system.get_phase()
	check(phase == SeaMonsterSystem.Phase.TELEGRAPH and adapter.view != null and adapter.view.visible, "telegraph and geometry")
	if adapter.view == null:
		g.free()
		return
	var view: SeaMonsterView = adapter.view
	check(view.sea_mid.z_index == 1 and view.front.z_index == 13 and not view.sea_mid.z_as_relative and not view.front.z_as_relative and not view.z_as_relative, "absolute Z layers")
	check(view.sea_mid.material is ShaderMaterial and view.front.material is ShaderMaterial and view.sea_mid.material.shader != null and view.front.material.shader != null and view.sea_mid.material.get_shader_parameter("feather_px") == 8.0 and view.front.material.get_shader_parameter("clip_interior") == true, "local feather shader and cabin clip")
	print("SEA LAYERS ", view.sea_mid.z_index, " / ", view.front.z_index, " feather ", view.sea_mid.material.get_shader_parameter("feather_px"), " clip ", view.front.material.get_shader_parameter("clip_interior"))
	check(view.sea_mid.texture != null and view.front.texture != null and view.badge.mouse_filter == Control.MOUSE_FILTER_IGNORE, "fallback textures and noninteractive badge")
	check(view.badge.visible, "badge shown")
	var frozen := adapter.system.export_state()
	g.set_night_paused(true)
	adapter.tick_night(2)
	check(adapter.system.export_state() == frozen, "manual pause freezes")
	g.set_night_paused(false)
	var event_id := &"fixture_modal_33"
	g._event_system.get_registry().register_card_for_test({"id": str(event_id), "title": "提示", "pool": "salvage", "weight": 1, "options": [{"id": "a", "label": "好", "effects": []}, {"id": "b", "label": "关闭", "effects": []}]})
	check(not g._event_system.trigger_card(event_id, g.build_event_context()).is_empty() and not view.badge.visible, "modal hides badge")
	g._event_system.close_modal_without_option()
	check(view.badge.visible, "modal close restores badge")
	adapter.tick_night(1)
	check(adapter.system.get_phase() == SeaMonsterSystem.Phase.SUSTAINED and g.oddity_adapter.runtime.export_state().prep.used, "paid counter consumed during strike")
	check(_sources(g).is_empty() and g._economy.get_scrap() == cash - 10, "prep counter prevents modifier with no second charge")
	adapter.tick_night(4)
	check(not view.visible and not view.badge.visible and _sources(g).is_empty(), "natural retreat")
	check(adapter.system.get_phase() == SeaMonsterSystem.Phase.IDLE, "one complete encounter")
	g.free()


func _sources(g: Node) -> Array:
	return g._flood.get_stat_modifier_stack().export_state().entries.filter(func(row: Dictionary) -> bool: return str(row.source_id).begins_with("sea_monster/"))


func _biases(g: Node) -> Array:
	return g._hazards.get_target_biases().filter(func(row: Dictionary) -> bool: return str(row.source_id).begins_with("sea_monster/"))


func _active(index: int, with_facilities: bool = false, ram_side: int = -1) -> Node:
	var g := _spawn(with_facilities)
	_day_two(g)
	if ram_side >= 0:
		_install(g, RAM, ram_side)
	g.sea_monster_adapter.system.registry.load_from_array([_cards()[index]])
	g.sea_monster_adapter.set_enabled(true)
	check(_risk(g), "risky route selected")
	g._cycle.force_next_phase()
	return g


func _check_anchor_and_save() -> void:
	var g := _active(1)
	var adapter: SeaMonsterAdapter = g.sea_monster_adapter
	var anchor: Interactable = null
	for cell: Vector2i in g._hazards.get_zone_candidate_cells("bottom_deck", "leak"):
		if cell.x < 6 and g._hazards.spawn_at(&"leak", cell):
			anchor = g._hazards.get_active_hazards().back()
			break
	check(anchor != null, "fixture existing bottom crisis")
	var before: float = g._flood.get_effective_pump_efficiency_multiplier()
	adapter.tick_night(1)
	check(_sources(g).size() == 1 and is_equal_approx(g._flood.get_effective_pump_efficiency_multiplier(), before - 0.15), "MULT additive pressure reaches real pump stack")
	var saved := adapter.export_state()
	var full: Dictionary = g.export_state()
	check(full.has("sea_monster"), "main scene saves optional encounter")
	adapter.import_state(JSON.parse_string(JSON.stringify(saved)))
	check(_sources(g).size() == 1 and adapter.system.export_state() == saved.system, "active state roundtrip no duplicate modifier")
	var anchor_cell := anchor.get_cell() if anchor != null else Vector2i(-1, -1)
	check(g.import_state(JSON.parse_string(JSON.stringify(full))) and _sources(g).size() == 1 and adapter.system.export_state() == saved.system, "main scene reload reconstructs active encounter")
	anchor = null
	for hazard: Interactable in g._hazards.get_active_hazards():
		if hazard.get_cell() == anchor_cell:
			anchor = hazard
			break
	if anchor != null:
		g._hazards._resolve(anchor, HazardManager.OUTCOME_REPAIRED)
		adapter.tick_night(0.1)
		check(_sources(g).is_empty(), "real repair clears anchored pressure")
	adapter.set_enabled(false)
	check(_sources(g).is_empty() and _biases(g).is_empty() and not adapter.view.visible and not adapter.view.badge.visible, "disabled clears and hides")
	adapter.import_state(saved)
	check(_sources(g).is_empty() and adapter.system.get_phase() == SeaMonsterSystem.Phase.IDLE, "disabled restore cleans saved record")
	adapter.import_state({})
	check(adapter.system.get_phase() == SeaMonsterSystem.Phase.IDLE, "legacy missing state")
	g._cycle.force_next_phase()
	g._cycle.force_next_phase()
	var old_day: Dictionary = g.export_state()
	check(not old_day.has("sea_monster") and g.import_state(old_day) and _sources(g).is_empty(), "disabled old-day scene save without key")
	g.free()


func _check_bias() -> void:
	var g := _active(2)
	var adapter: SeaMonsterAdapter = g.sea_monster_adapter
	var count: int = g._hazards.get_active_hazards().size()
	var sides: Array[String] = adapter._candidate_sides("bottom_deck")
	adapter.tick_night(1)
	check(_biases(g).size() == (1 if sides.has("left") else 0) and g._hazards.get_active_hazards().size() == count, "only eligible side receives bias, no spawn")
	if not _biases(g).is_empty():
		check(_biases(g)[0].weight_multiplier == 2.0, "bias public multiplier")
	g._cycle.force_next_phase()
	check(_biases(g).is_empty() and not adapter.view.visible, "dawn removes bias and visual")
	g.free()
	var defended := _active(2, true, 4)
	defended.sea_monster_adapter.tick_night(1)
	check(_biases(defended).is_empty(), "same-side ram counters")
	defended.free()
	var full := _active(2)
	var manager: HazardManager = full._hazards
	for cell: Vector2i in manager.get_leak_candidate_cells():
		if manager.get_active_hazards().size() >= manager.get_max_active():
			break
		manager.spawn_at(&"leak", cell)
	var full_count := manager.get_active_hazards().size()
	full.sea_monster_adapter.tick_night(1)
	check(full_count >= manager.get_max_active() and manager.get_active_hazards().size() == full_count and _biases(full).is_empty(), "full hazard capacity yields no forced bias or spawn")
	full.free()


func _check_compound_and_endless() -> void:
	var g := _spawn()
	g.voyage.voyage_mode = "endless"
	g._cycle.day_index = g.voyage.interval()
	var registry: WeatherCardRegistry = g._weather.get_registry()
	var weather_cards := registry.get_all_cards()
	var found := false
	for a: Dictionary in weather_cards:
		for b: Dictionary in weather_cards:
			if g._weather.override_forecast_pair(a.id, b.id):
				found = true
				break
		if found:
			break
	check(found, "compatible compound pair")
	var adapter: SeaMonsterAdapter = g.sea_monster_adapter
	adapter.system.registry.load_from_array([_cards()[0]])
	adapter.set_enabled(true)
	g._cycle.force_next_phase()
	check(g._weather.is_compound_active() and adapter.system.export_state().encounter.get("silhouette_only", false), "endless peak compound activates silhouette")
	if adapter.view != null:
		check(adapter.view.sea_mid.visible and not adapter.view.front.visible and not adapter.view.badge.visible, "silhouette-only visual")
	adapter.tick_night(1)
	check(_sources(g).is_empty() and _biases(g).is_empty(), "compound has no pressure")
	g.free()
