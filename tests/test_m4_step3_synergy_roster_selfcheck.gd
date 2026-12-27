extends Node
const Baseline = preload("res://tests/baseline_helper.gd")

const GAME := preload("res://scenes/m2_sandbox.tscn")
const PANEL := &"remote_power_interlock_1x1"
const START := Vector2i(5, 8)
const LEFT := Vector2i(7, 8)
const RIGHT := Vector2i(27, 8)
const SWITCH := Vector2i(15, 8)
var path := OS.get_temp_dir().path_join("ark-m43-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
var game: Node
var crew: CrewSystem
var flood: FloodSystem
var ops: M2DeckOps
var player: Player
var ctl: BuildController
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)


func _ready() -> void:
	_run.call_deferred()


func _boot() -> void:
	game = GAME.instantiate()
	game.launch_seed = 734
	game.show_navigation = true
	game.formal_save_path = path
	add_child(game)
	crew = game._crew
	player = game._player
	ctl = game._controller
	flood = game._flood
	ops = game._ops
	# 保留历史分舱夹具，用来校验局部电力效果。
	ops.flush_layout = null
	game._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	_boot()
	await get_tree().process_frame
	_draft()
	_cards()
	_matches()
	await _roster()
	_fiction()
	game.free()
	_boot()
	_traits()
	game.free()
	_boot()
	_interlock()
	game.free()
	DirAccess.remove_absolute(path)
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


func _draft() -> void:
	var p := ops.physics
	var label: Label = game._hud.get_node("ShipReadout")
	check(p.width == 4 and p.total_weight == 11 and p.total_buoyancy == 28 and p.tier.id == "normal", "dry")
	check(label.text.contains("吃水 正常 28% · 深度 1 · 跨度 4") and label.mouse_filter == Control.MOUSE_FILTER_STOP, "readout")
	check(label.tooltip_text.contains("11.0") and label.tooltip_text.contains("28.0") and label.tooltip_text.contains("58%") and label.tooltip_text.contains("79%") and label.tooltip_text.contains("100%"), "thresholds")
	for item in [[21, "normal"], [36, "heavy"], [60, "heavy"], [70, "deep"], [90, "critical"]]:
		flood.set_level_at(START, item[0])
		# 25d 授权同步：24.8 浮世绘换肤后 ShipReadout 使用字体色/可读标签渲染，校验 tier.id 与载荷百分比。
		check(p.tier.id == item[1] and label.text.contains("%d%%" % roundi(p.load_ratio * 100)), "draft " + str(item[0]))
	flood.drain_all()


func _cards() -> void:
	var data := crew.synergies
	check(data.cards.size() == Baseline.count("synergies") and data.labels.size() == Baseline.count("tag"), "47 cards")
	check(data.cards.filter(func(c): return c.match_type == "crew_pair").size() == Baseline.count("crew_pair"), "24 pairs")
	var original := {
		"reimu": [],
		"marisa": [{"type":"wading_slip_timer","min_water_pct":30,"trigger_sec":3,"stun_sec":0.6,"cooldown_sec":4}],
		# 24.6a 授权：早苗基础卡追加 compartment_pump_aura(+0.10)，夹具与 data/crew/sanae.json 同步。
		"sanae": [{"type":"compartment_stat_aura","target":"flood","stat_key":"power_trip_threshold_pct","op":"ADD","value":18},{"type":"compartment_pump_aura","pump_efficiency_bonus":0.1}],
		"nitori": [{"type":"compartment_pump_aura","pump_efficiency_bonus":0.25}],
		"murasa": [{"type":"flood_wade_immunity"},{"type":"compartment_stat_aura","target":"flood","stat_key":"power_trip_threshold_pct","op":"ADD","value":-8}],
		"cirno": [{"type":"compartment_stat_aura","target":"flood","stat_key":"leak_inflow_rate","op":"MULT","value":-0.35},{"type":"compartment_stat_aura","target":"flood","stat_key":"pump_efficiency","op":"MULT","value":-0.25}],
		"remilia": [{"type":"dry_work_bonus","max_water_pct":20,"repair_speed_bonus":0.2},{"type":"water_phobia_slow","min_water_pct":25,"speed_mult":0.55,"force_panic_pose":true}],
		"satori": [{"type":"compartment_stat_aura","target":"flood","stat_key":"power_trip_threshold_pct","op":"ADD","value":10},{"type":"wading_slip_timer","min_water_pct":25,"trigger_sec":2.5,"stun_sec":0.8,"cooldown_sec":4}]
	}
	for id in original:
		var raw := ConfigLoader.load_dict("res://data/crew/%s.json" % id)
		check(JSON.stringify(raw.traits) == JSON.stringify(JSON.parse_string(JSON.stringify(original[id]))), "original traits " + id)
		check(not data.tag_text(crew.get_registry().get_card(id)).is_empty(), "tags " + id)
	var renames := {
		"pair_reimari": "最初主角",
		"pair_reiremi": "红雾与巫女",
		"pair_youreisen": "刀与枪",
		"tag_mansion_sisters": "红地姊妹交流会",
		"tag_scarlet_mist": "东方红魔乡",
	}
	for card_id: String in renames:
		var renamed: Dictionary = data.cards.filter(func(c): return c.id == card_id).front()
		check(renamed.name == renames[card_id], "renamed " + card_id)
	check(data.tag_text(crew.get_registry().get_card(&"remilia")) == "红地姊妹交流会 · 东方红魔乡 · 红魔馆", "remilia tags text")
	var nav: Node = game.session._navigation
	nav.show_title()
	var reimu_btn: Button = nav._captain_options.get_node("Captain_reimu")
	var reimu_name := reimu_btn.find_child("NameLabel", true, false) as Label
	var reimu_portrait := reimu_btn.find_child("Portrait", true, false) as TextureRect
	nav._choose_captain(&"reimu")
	check(reimu_portrait != null and reimu_portrait.texture is AtlasTexture
		and reimu_name != null and reimu_name.text == "博丽灵梦"
		and reimu_btn.tooltip_text.contains("巫女组")
		and nav._preview_label.get_parsed_text().contains("巫女组"), "picker")
	nav.close_overlay()
	var modal: EventModal = game._hud.get_event_modal()
	modal.show_card(game._event_system.get_registry().get_card(&"milestone_recruit_marisa"))
	check(modal.get_body_text().contains("自机组 · 东方红魔乡 · 三魔女"), "recruit modal")
	modal.hide()


func _stat(key: StringName, base := 1.0) -> float:
	return flood.get_stat_modifier_stack().evaluate(base, key)


func _badge(prefix: String) -> Label:
	var strip: HudCrewStrip = game._hud.get_crew_strip()
	for label: Label in strip.badges.get_children():
		if label.text.begins_with(prefix):
			return label
	return null


func _synergy_badge(id: String) -> Dictionary:
	for item: Dictionary in crew.synergies.badges:
		if str(item.id) == id:
			return item
	return {}


func _hud_badge_count() -> int:
	return game._hud.get_crew_strip().badges.get_child_count()


func _matches() -> void:
	var preview := _synergy_badge("tag_playable_cast")
	check(not preview.is_empty() and not bool(preview.active) and int(preview.next.count) == 2, "internal preview 1/2")
	check(_stat(&"crew.repair_speed") == 1 and _badge("自机组") == null and _hud_badge_count() == 0, "preview hidden on HUD")
	var initial: Dictionary = game.export_state()
	crew.unlock_all_slots()
	check(crew.get_max_crew_slots() == 7 and crew.get_unlocked_crew_slots() == 7, "debug unlock")
	check(crew.recruit_companion(&"marisa") and is_equal_approx(_stat(&"crew.repair_speed"), 1.05), "pair + first tier")
	var badge := _badge("自机组 2/4")
	check(badge != null and badge.tooltip_text.contains("+3%") and badge.tooltip_text.contains("+5%") and badge.tooltip_text.contains("魔理沙") and badge.tooltip_text.contains("灵梦"), "details")
	check(_badge("最初主角 2/2") != null and _hud_badge_count() == 3, "renamed pair and active badges only")
	crew.set_phase(GameCycle.Phase.NIGHT)
	check(is_equal_approx(_stat(&"crew.repair_speed"), 1.08) and is_equal_approx(_stat(&"crew.move_speed"), 1.05), "night")
	check(bool(_synergy_badge("tag_scarlet_mist").get("active", false)) and bool(_synergy_badge("tag_scarlet_mist").get("effective", false)), "night badge effective")
	crew.set_phase(GameCycle.Phase.DAY)
	check(bool(_synergy_badge("tag_scarlet_mist").get("active", false)) and not bool(_synergy_badge("tag_scarlet_mist").get("effective", true)), "day dormant badge still active")
	check(crew.recruit_companion(&"sanae") and is_equal_approx(_stat(&"crew.repair_speed"), 1.07), "tier 3")
	check(is_equal_approx(_stat(&"dawn_drain_ratio", 0), 0.03) and is_equal_approx(_stat(&"leak_inflow_rate"), 0.95), "shrine")
	var before_dawn: Dictionary = game.export_state()
	game._cycle.force_next_phase()
	flood.set_level_at(START, 50)
	game._cycle.force_next_phase()
	check(is_equal_approx(flood.get_level_at(START), 18.5) and game._hud.get_dawn_summary_text().contains("63%"), "enhanced dawn")
	check(game.import_state(before_dawn), "restore pre dawn")
	check(crew.recruit_companion(&"reisen") and is_equal_approx(_stat(&"crew.repair_speed"), 1.10), "tier 4")
	check(is_equal_approx(_stat(&"leak_inflow_rate"), 0.93) and is_equal_approx(_stat(&"power_trip_delay_seconds", 0.0), 0.8), "reisanae pair")
	check(_badge("外来者的归乡 2/2") != null and _hud_badge_count() == 5, "reisanae badge and five active full display")
	var full: Dictionary = game.export_state()
	check(game.import_state(full) and game.import_state(full) and is_equal_approx(_stat(&"crew.repair_speed"), 1.10), "idempotent restore")
	check(crew.dismiss_companion(&"sanae") and is_equal_approx(_stat(&"crew.repair_speed"), 1.07) and _stat(&"leak_inflow_rate") == 1, "tier down")
	check(crew.dismiss_companion(&"marisa") and is_equal_approx(_stat(&"crew.repair_speed"), 1.03), "lose pair")
	check(game.import_state(initial) and _stat(&"crew.repair_speed") == 1 and not _synergy_badge("tag_playable_cast").is_empty() and _badge("自机组") == null and _hud_badge_count() == 0, "empty restore")


func _roster() -> void:
	var built := true
	for x in range(3, 0, -1):
		built = ops.apply_expand_deck(0, x) and built
	for x in range(8, 31):
		built = ops.apply_expand_deck(0, x) and built
		var n := ops.get_total_deck_columns()
		if n == 23 or n == 24:
			check(crew.get_unlocked_crew_slots() == (3 if n == 23 else 4), "threshold %d" % n)
	var boundaries := {31:4, 32:5, 41:5, 42:6, 53:6, 54:7}
	for deck in range(1, 4):
		for x in range(1, 31):
			built = ops.apply_build_upper_deck(deck, x) and built
			if x == 1:
				built = ops.apply_build_ladder(Vector2i(x, ops.get_decks()[deck-1].window_row)) and built
			var n := ops.get_total_deck_columns()
			if boundaries.has(n):
				check(crew.get_unlocked_crew_slots() == boundaries[n], "threshold %d" % n)
	EventBus.grid_changed.emit()
	check(built and ops.get_total_deck_columns() == 120 and crew.get_free_crew_slots() == 7, "full hull")
	var ids := [&"reisen", &"marisa", &"murasa", &"nitori", &"remilia", &"sanae", &"satori"]
	for id: StringName in ids:
		check(crew.recruit_companion(id), "onboard " + str(id))
	check(not crew.has_free_crew_slot() and crew.get_companion_count() == 7, "full roster")
	check(game.session.save_formal() and game.session.formal_slot().meta.crew_count == 8, "save eight")
	check(crew.dismiss_companion(ids.front()) and game.session.load_formal(), "load eight")
	check(crew.get_companions().map(func(c): return c.card_id) == ids, "all companions ordered")
	check(is_equal_approx(_stat(&"crew.reset_seconds"), 0.95) and _stat(&"power_trip_threshold_pct", 0) == 4, "sisters and pair")
	check(is_equal_approx(_stat(&"crew.bail_speed"), 1.05) and is_equal_approx(_stat(&"pump_efficiency"), 1.05), "water tier 2")
	check(is_equal_approx(_stat(&"power_trip_delay_seconds", 0.0), 0.8), "reisanae delay")
	var room := flood.get_compartment_at(START)
	check(is_equal_approx(_stat(ShipPhysics.wave_key(room.id)), ops.physics.wave + ops.physics.tier.inflow - 1 - 0.04 - 0.05), "outer and bottom")
	var hud: SandboxHud = game._hud
	hud.set_build_tab("special")
	await get_tree().process_frame
	await get_tree().process_frame
	var strip := hud.get_crew_strip()
	var area := strip.get_global_rect()
	var badges := strip.badges.get_global_rect()
	check(get_viewport().get_visible_rect().size == Vector2(1280,720) and strip.get_card_count() == 7 and strip.badges.columns == 6 and strip.badges.get_child_count() == 6, "full UI")
	var active_hud := 0
	var overflow: Label = null
	for child in strip.badges.get_children():
		if child is Label and child.name == "SynergyOverflow":
			overflow = child
		elif child is Label:
			active_hud += 1
	check(active_hud == 5 and overflow != null and overflow.text == "+5"
		and overflow.tooltip_text.contains("自机组") and overflow.tooltip_text.contains("+8%")
		and overflow.tooltip_text.contains("东方红魔乡") and overflow.tooltip_text.contains("白昼休眠")
		and overflow.tooltip_text.contains("巫女组") and overflow.tooltip_text.contains("水与冰之灵")
		and overflow.tooltip_text.contains("妖怪之山"), "5 badges + +N capsule tooltip")
	var previews := 0
	for item: Dictionary in crew.synergies.badges:
		if not bool(item.get("active", false)):
			previews += 1
	check(crew.synergies.badges.size() == 26 and previews == 16, "internal previews retained")
	for id in ids:
		check(area.encloses(strip.get_card_button(id).get_global_rect()), "contained " + str(id))
	for region in [area, badges, strip._slots.get_global_rect()]:
		check(get_viewport().get_visible_rect().encloses(region) and not region.intersects(hud._toolbar_row.get_global_rect()) and not region.intersects(hud.drawer.get_global_rect()), "clearance " + str(region))
	check(not area.intersects(badges) and not strip._slots.get_global_rect().intersects(badges), "badge clearance")
	hud.set_build_tab("normal")
	_test_baton9d_full_roster_repairs()


func _test_baton9d_full_roster_repairs() -> void:
	var hazards: HazardManager = game._hazards
	hazards.set_phase(GameCycle.Phase.NIGHT)
	crew.set_phase(GameCycle.Phase.NIGHT)
	crew.advance(0.01)
	hazards._max_active = 7
	var cells: Array[Vector2i] = []
	for x in range(9, 16):
		var cell := Vector2i(x, 8)
		check(hazards.spawn_at(FloodSystem.LEAK_KIND, cell), "9D full roster spawns leak at " + str(cell))
		cells.append(cell)
	crew.advance(0.01)
	var assigned: Dictionary = {}
	for companion: CrewSystem.CompanionState in crew.get_companions():
		if companion.task_kind == CrewSystem.ACTION_REPAIR:
			assigned[companion.target_cell] = true
	check(assigned.size() == cells.size() and cells.all(func(cell): return assigned.has(cell)),
		"9D first tick assigns all seven reachable hazards with an eight-person roster")
	for tick in 200:
		if hazards.get_active_count() == 0:
			break
		crew.advance(0.1)
	check(hazards.get_active_count() == 0 and hazards.get_repairs() == cells.size(),
		"9D all seven hazards are repaired by companions")
	hazards.clear_all_hazards()
	hazards.set_phase(GameCycle.Phase.DAY)
	crew.set_phase(GameCycle.Phase.DAY)


func _fiction() -> void:
	var registry := crew.get_registry()
	for id in ["probe_a", "probe_b"]:
		check(registry.register_card_override({"id":id, "name":id, "tags":["iceberg", "iceberg"]}), "virtual tags")
	var tier := {"count":2, "summary":"虚构提速", "modifiers":[{"stat_key":"crew.move_speed","op":"MULT","value":0.25}]}
	var cards := [
		{"id":"test_group","match_type":"tag","name":"浮冰","tag":"iceberg","tiers":[tier]},
		{"id":"test_future","match_type":"crew_pair","name":"休眠","required_crew_ids":["probe_a","missing_guest"],"tiers":[tier]}
	]
	var file := FileAccess.open(path + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"version":1, "cards":cards}))
	file.close()
	check(crew.synergies.load_cards(path + ".json"), "fiction JSON")
	DirAccess.remove_absolute(path + ".json")
	crew.import_state({"captain_id":"probe_a"})
	check(crew.synergies.badges.size() == 1 and _stat(&"crew.move_speed") == 1, "unknown asleep and tag dedup")
	# 第 28A 棒同步：data/synergy_caps.json 对 crew.move_speed (MULT) 羁绊层封顶 +0.10（+0.25 钳位至 1.10）。
	check(crew.recruit_companion(&"probe_b") and is_equal_approx(_stat(&"crew.move_speed"), 1.10) and crew.synergies.is_stat_capped("crew.move_speed"), "fiction buff")
	check(_badge("浮冰 2/2") != null and _badge("休眠") == null, "fiction badge")
	check(crew.dismiss_companion(&"probe_b") and _stat(&"crew.move_speed") == 1, "fiction cleanup")


func _traits() -> void:
	var registry := crew.get_registry()
	var streak := {"type":"repair_streak_haste", "bonus_per_stack":0.1, "max_stacks":2, "decay_sec":4}
	var surge := {"type":"crisis_surge", "flood_ratio_threshold":0.9, "repair_speed_mult":1.5, "bail_speed_mult":2, "trigger_on_capsize_crisis":true}
	var guardian := {"type":"power_guardian", "reset_speed_mult":2, "local_trip_threshold_bonus":8}
	for chip in [streak, surge, guardian]:
		check(registry.register_card_override({"id":chip.type, "name":chip.type, "traits":[chip]}), "register " + chip.type)
	crew.import_state({"captain_id":streak.type})
	game._cycle.force_next_phase()
	var cell := player.get_grid_cell()
	for i in range(3):
		check(game._hazards.spawn_at(FloodSystem.LEAK_KIND, cell) and player.execute_prioritized_interact(10), "complete repair")
		check(player.form_traits.streaks[0].stacks == mini(2, i+1), "stack cap")
	check(is_equal_approx(CrewTraits.work_rate(player.form_traits, cell, flood, &"repair", 1), 1.2), "streak rate")
	game.set_night_paused(true)
	player._process(8)
	check(player.form_traits.streaks[0].remaining == 4, "pause")
	game.set_night_paused(false)
	game.night_speed_mult = 2
	player._process(1.5)
	check(player.form_traits.streaks[0].remaining == 1, "double")
	var state: Dictionary = game.export_state()
	player._process(0.6)
	check(player.form_traits.streaks[0].stacks == 0 and CrewTraits.work_rate(player.form_traits, cell, flood, &"repair", 1) == 1, "expired")
	check(game.import_state(state) and player.form_traits.streaks[0].remaining == 1, "restore timer")
	game._cycle.force_next_phase()
	check(player.form_traits.streaks[0].stacks == 0, "dawn")
	crew.import_state({"captain_id":surge.type})
	crew.set_phase(GameCycle.Phase.NIGHT)
	flood.set_level_at(START, 90)
	check(CrewTraits.work_rate(player.form_traits, START, flood, &"repair", 1) == 1.5 and is_equal_approx(CrewTraits.work_rate(player.form_traits, START, flood, &"bail", 1), 1.85), "local inclusive")
	flood.set_level_at(START, 80)
	check(CrewTraits.work_rate(player.form_traits, START, flood, &"repair", 1) == 1, "below and summary")
	game._cycle.phase = GameCycle.Phase.NIGHT
	check(game.is_capsize_crisis() and is_equal_approx(CrewTraits.work_rate(player.form_traits, START, flood, &"bail", 1), 1.85), "capsize only")
	flood.drain_all()
	check(CrewTraits.work_rate(player.form_traits, START, flood, &"bail", 1) == 1, "crisis ended")
	flood.set_phase(GameCycle.Phase.NIGHT)
	for x in range(8, 13):
		ops.apply_expand_deck(0, x)
	check(ops.apply_build_partition(Vector2i(9,8)), "partition")
	EventBus.grid_changed.emit()
	crew.unlock_all_slots()
	check(crew.recruit_companion(&"power_guardian") and crew.place_companion_at(&"power_guardian", LEFT), "guardian onboard")
	var a := flood.get_compartment_at(LEFT).id
	var other := Vector2i(11,8)
	var b := flood.get_compartment_at(other).id
	var base := flood.get_effective_power_trip_threshold_pct()
	check(a != b and flood.get_compartment_effective_power_trip_threshold_pct(a) == base+8 and flood.get_compartment_effective_power_trip_threshold_pct(b) == base, "local threshold")
	check(crew.place_companion_at(&"power_guardian", other) and flood.get_compartment_effective_power_trip_threshold_pct(a) == base and flood.get_compartment_effective_power_trip_threshold_pct(b) == base+8, "migrate")
	check(crew.place_companion_at(&"power_guardian", LEFT) and flood.trip_source(LEFT), "breaker")
	crew.set_stance(CrewSystem.CrewStance.REPAIR)
	crew.advance(1.1)
	check(flood.is_power_tripped() and flood.get_crew_breaker_reset_progress() > 0.9, "guardian in progress")
	crew.advance(0.11)
	check(not flood.is_power_tripped() and crew.get_night_contribution(&"power_guardian").breakers_reset == 1, "half duration")
	check(crew.dismiss_companion(&"power_guardian") and flood.get_compartment_effective_power_trip_threshold_pct(a) == base, "remove guardian")


func _place(id: StringName, cell: Vector2i) -> bool:
	EventBus.block_selection_requested.emit(id)
	return ctl.place_at(cell)


func _interlock() -> void:
	game._view.hull_tiers.unlocked_tier_index = 2
	for x in range(8, 31):
		ops.apply_expand_deck(0, x)
	check(ops.apply_build_partition(Vector2i(20,8)), "remote rooms")
	EventBus.grid_changed.emit()
	check(_place(&"donation_box_1x1", RIGHT), "remote source")
	check(_place(FloodSystem.PUMP_BLOCK_ID, SWITCH) and _place(PANEL, SWITCH), "wall + pump")
	check(game._grid.get_occupants_at(SWITCH).size() == 2 and ctl.definition_for(PANEL).wall_mounted, "two layers")
	check(game._hud.get_special_furniture_button(PANEL) != null and ctl.get_block_meta(PANEL).cost == 18, "drawer + price")
	var spare := Vector2i(12,8)
	check(_place(PANEL, spare) and not _place(PANEL, Vector2i(13,8)) and ctl.remove_at(spare), "cap")
	var pump := RIGHT + Vector2i.LEFT
	check(_place(FloodSystem.PUMP_BLOCK_ID, pump), "remote pump")
	check(flood.trip_source(LEFT) and flood.trip_source(RIGHT) and flood.get_fault_cells().size() == 2, "simultaneous")
	check(game.session.save_formal() and ctl.remove_at(SWITCH) and flood.active_interlocks().is_empty(), "remove panel")
	check(flood.hold_breaker_reset(LEFT, 3) and flood.get_fault_cells() == [RIGHT], "single after remove")
	check(game.session.load_formal() and flood.active_interlocks() == [SWITCH] and flood.get_fault_cells().size() == 2 and game._grid.get_occupants_at(SWITCH).size() == 2, "formal restore")
	var snapshot: Dictionary = game.export_state()
	check(flood.hold_breaker_reset(RIGHT, 3) and not flood.is_power_tripped() and flood.circuit_state(LEFT) > 0, "reset from source")
	var mixed := snapshot.duplicate(true)
	mixed.ship.flood.circuits.append([pump.x, pump.y, FloodSystem.WATER_FAULT])
	check(game.import_state(mixed) and flood.get_fault_cells().size() == 3, "mixed faults")
	check(flood.hold_breaker_reset(LEFT, 3) and not flood.is_power_tripped() and flood.circuit_state(pump) > 0, "restore pump and sources")
	check(game.import_state(snapshot) and ctl.remove_at(SWITCH), "remove before override")
	var fixture := {"id":"probe_panel", "wall_mounted":true, "interlock_reset_scope":"ship", "display_name":"试验开关", "cost":1}
	ctl._catalog[&"probe_panel"] = BlockCatalog._parse(fixture)
	ctl.register_block_meta(fixture)
	check(_place(&"probe_panel", SWITCH) and flood.hold_breaker_reset(SWITCH, 3) and not flood.is_power_tripped(), "fictional interlock")
	check(game.import_state(snapshot), "reload faults")
	game._cycle.force_next_phase()
	player._set_cell(SWITCH + Vector2i.LEFT)
	player.position = player._cell_to_position(SWITCH + Vector2i.LEFT)
	AudioManager.last_play.clear()
	check(player.execute_prioritized_interact(0.6) and is_equal_approx(flood.reset_progress_at(SWITCH), 0.5), "panel progress")
	check(player.execute_prioritized_interact(0.61) and not flood.is_power_tripped(), "captain remote")
	check(game.feedback.resets == 1 and AudioManager.last_play.has("power_reset"), "one report and sound")
	check(game.import_state(snapshot) and crew.recruit_companion(&"marisa") and crew.place_companion_at(&"marisa", SWITCH + Vector2i.LEFT), "AI ready")
	game._cycle.force_next_phase()
	crew.set_stance(CrewSystem.CrewStance.REPAIR)
	crew.advance(0.4)
	check(flood.reset_progress_at(SWITCH) > 0 and flood.is_power_tripped(), "AI picks nearby panel")
	crew.advance(5)
	check(not flood.is_power_tripped() and crew.get_night_contribution(&"marisa").breakers_reset == 1, "AI remote")
