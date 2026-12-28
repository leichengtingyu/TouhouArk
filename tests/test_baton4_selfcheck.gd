extends Node

const GAME := preload("res://scenes/m2_sandbox.tscn")
const SAVE := preload("res://core/save_manager.gd")
const MAST := &"lightning_vane_mast_1x1"
const PONTOON := &"outrigger_pontoon_1x1"
const CRATE := &"crate_1x1"
const SANDBOX_SCRIPT := preload("res://scenes/m2_sandbox.gd")

# Keep the first ship's loaded textures alive for ResourceLoader. Each ship still
# builds its own scene, crew, event state, UI and save bindings.
var _art_refs: Array[RefCounted] = []
var _crew_cards: CrewCardRegistry

var passed := 0
var failed := 0
var game: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	_test_difficulty_config_and_runtime()
	_test_solo_opening_ramp_marisa_and_captain_reset()
	await _test_captain_scale_and_multiplier()
	_test_platform_refactor()
	_test_daytime_movement_and_companions()
	_test_gap_platform_day_walk()
	_test_ladder_platform_exit_multiframe()
	_test_ladder_midline_platform_exit_height()
	_test_open_roof_and_far_midline_platform_support()
	_test_roof_and_external_mounts()
	_test_exterior_slot_highlight_and_zone_text()
	_test_cantilever()
	_test_baton9c_cantilever_hotfix_and_bridge()
	await _test_exterior_visual_polish()
	await _test_baton9c_hd_deck_art()
	_test_baton9c_wide_hull_overview_framing()
	_test_sea_props_scale()
	_test_placement_zone_schema_and_redlines()
	if game != null and is_instance_valid(game):
		game.free()
		game = null
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", message)


func _spawn_game(difficulty_id: String = "", seed_override: Variant = null) -> Node:
	if game != null and is_instance_valid(game):
		game.free()
		game = null
	game = GAME.instantiate()
	game.crew_registry_override = _crew_cards
	if difficulty_id != "":
		game.launch_difficulty_id = difficulty_id
	if seed_override != null:
		game.launch_seed = seed_override
	add_child(game)
	if _art_refs.is_empty():
		_crew_cards = game._crew.get_registry()
		_art_refs = [
			game._crew_art, ResourceLoader.get_cached_ref(GridView.ART_BACKDROP_PATH),
			game.sea.storm_sky.texture, game.hull.bow_texture, game.hull.stern_texture,
		]
		_art_refs.append_array(game.sea.props._pool)
		_art_refs.append_array(game.sea.landmarks._pool)
		_art_refs.append_array(game.sea.distant_wonders._pool)
	return game


## 独立测试实例（不占用/不释放主 game 槽位，用于多实例对照断言后手动 free）。
func _new_game(captain_id: StringName = &"", seed_override: int = 1234) -> Node:
	var inst: Node = GAME.instantiate()
	inst.crew_registry_override = _crew_cards
	inst.launch_seed = seed_override
	if captain_id != &"":
		inst.launch_captain_id = captain_id
	add_child(inst)
	return inst


func _texture_used_height(tex: Texture2D) -> float:
	if tex == null:
		return 0.0
	var img: Image = tex.get_image()
	if img != null:
		var used: Rect2i = img.get_used_rect()
		if used.size.y > 0:
			return float(used.size.y)
	return float(tex.get_size().y)


func _place_player(player: Player, cell: Vector2i) -> void:
	player.call("_set_cell", cell)
	player.position = player.call("_cell_to_position", cell)
	player._target_cell = cell
	player._is_moving = false
	player._is_climbing_move = false
	player._is_falling = false
	player._fall_velocity = Vector2.ZERO
	player._climb_hold_dir = 0


func _test_difficulty_config_and_runtime() -> void:
	var config: Dictionary = ConfigLoader.load_dict("res://data/difficulty_config.json")
	_check(Difficulty.order() == ["easy", "normal", "hard", "lunatic"], "four difficulty tiers load")
	var normal: Dictionary = config.get("normal", {})
	_check(is_equal_approx(float(normal.get("starting_resource_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("hazard_rate_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("leak_rate_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("sink_pressure_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("night_duration_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("endless_slope_mult", 0.0)), 1.0)
		and is_equal_approx(float(normal.get("endless_cap", 0.0)), 1.8)
		and is_equal_approx(float(normal.get("reward_mult", 0.0)), 1.0)
		and int(normal.get("day9_base_orbs", -1)) == 1
		and int(normal.get("day9_no_damage_bonus_orbs", -1)) == 1,
		"Normal difficulty stays the 1.00x identity baseline")
	var expected := {
		"easy": {"scrap": 27, "night": 51.0, "leak": 1.875, "sink": 0.80, "cap": 1.45, "base": 1, "bonus": 0, "climax_base": 1, "climax_bonus": 0},
		"normal": {"scrap": 20, "night": 60.0, "leak": 2.5, "sink": 1.00, "cap": 1.80, "base": 1, "bonus": 1, "climax_base": 1, "climax_bonus": 1},
		"hard": {"scrap": 18, "night": 66.0, "leak": 3.125, "sink": 1.15, "cap": 2.10, "base": 2, "bonus": 1, "climax_base": 2, "climax_bonus": 1},
		"lunatic": {"scrap": 16, "night": 72.0, "leak": 3.625, "sink": 1.30, "cap": 2.50, "base": 3, "bonus": 1, "climax_base": 2, "climax_bonus": 2},
	}
	for id: String in Difficulty.order():
		var want: Dictionary = expected[id]
		var g: Node = _spawn_game(id, 424242)
		var economy: ScrapEconomy = g._economy
		_check(economy.get_scrap() == int(want["scrap"]), "%s initial scrap %d matches config multiplier" % [id, int(want["scrap"])])
		_check(is_equal_approx(g._cycle.night_duration, float(want["night"])), "%s night duration scales by night_duration_mult" % id)
		_check(is_equal_approx(g._flood.get_effective_leak_inflow_rate(), float(want["leak"])), "%s leak inflow scales by leak_rate_mult" % id)
		_check(is_equal_approx(g._ops.physics.get_sink_pressure_mult(), float(want["sink"])), "%s sink pressure multiplier wired" % id)
		_check(g._hud.get_difficulty_text().contains(Difficulty.short_name(id)), "%s HUD shows difficulty label" % id)
		var normal_sink: float = g._ops.physics.get_max_sink_px()
		for room: FloodSystem.Compartment in g._flood.get_compartments():
			g._flood.set_level_at(room.cells[0], 50.0)
		var expected_fraction: float = clampf(0.5 * float(want["sink"]), 0.0, 1.0)
		_check(is_equal_approx(g._ops.physics.flood_fraction, expected_fraction) and normal_sink > 0.0,
			"%s sink pressure changes draft under identical flooding without touching the sink cap" % id)
		var reward: Dictionary = g.voyage.climax_reward(9, true)
		_check(int(reward.get("base", -1)) == int(want["base"]) and int(reward.get("bonus", -1)) == int(want["bonus"]),
			"%s day-9 offering reward matches day9_base_orbs / no-damage bonus" % id)
		var damaged: Dictionary = g.voyage.climax_reward(9, false)
		_check(int(damaged.get("bonus", -1)) == 0, "%s day-9 no-damage bonus withheld when damaged" % id)
		var ordinary: Dictionary = g.voyage.climax_reward(3, true)
		_check(int(ordinary.get("base", -1)) == int(want["climax_base"])
			and int(ordinary.get("bonus", -1)) == int(want["climax_bonus"]),
			"%s ordinary climax reward matches explicit difficulty table" % id)
		# 夜长倍率、危机刷新倍率与无尽曲线。
		g._cycle.force_next_phase()
		var interval: float = g._hazards.get_spawn_interval()
		var rate: float = g.get_effective_diff_spawn_mult(Difficulty.mult(id, "hazard_rate_mult"))
		_check(is_equal_approx(interval, 6.0 / rate), "%s solo D1 hazard spawn interval uses effective diff rate" % id)
		g.voyage.voyage_mode = "endless"
		_check(is_equal_approx(g.voyage.pressure(99999), float(want["cap"])), "%s endless pressure caps at configured value" % id)
		_check(g.voyage.pressure(10) > 1.0, "%s endless pressure grows after day 10" % id)
		# 存档字段与旧存档回退。
		var state: Dictionary = g.export_state()
		_check(str(state.get("difficulty_id", "")) == id, "%s difficulty_id exported in state" % id)
		g._flood.set_level_at(g._flood.get_compartments()[0].cells[0], 0.0)
		if id == "normal":
			_check(not g._flood.get_stat_modifier_stack().has_modifier(&"difficulty", FloodSystem.STAT_LEAK_INFLOW_RATE)
				and not g._hazards.get_stat_modifier_stack().has_modifier(&"difficulty", &"spawn_rate_mult"),
				"Normal registers no difficulty modifiers (zero offset)")
	# 旧存档缺少 difficulty_id 时安全回退 normal。
	var hard_game: Node = _spawn_game("hard", 777)
	var saved_state: Dictionary = hard_game.export_state()
	var save_path: String = OS.get_temp_dir().path_join(
		"touhouark-baton4-difficulty-%d.json" % OS.get_process_id())
	var save_manager := SAVE.new(save_path)
	_check(save_manager.write(saved_state) == OK, "difficulty-aware formal save writes")
	var saved_slot: Dictionary = save_manager.read()
	_check(saved_slot.get("error", ERR_FILE_CORRUPT) == OK
		and str((saved_slot.get("meta", {}) as Dictionary).get("difficulty_id", "")) == "hard",
		"formal save meta persists difficulty_id")
	DirAccess.remove_absolute(save_path)
	var legacy_state: Dictionary = saved_state.duplicate(true)
	legacy_state.erase("difficulty_id")
	if legacy_state.get("voyage") is Dictionary:
		(legacy_state.voyage as Dictionary).erase("difficulty_id")
	var restored: Node = _spawn_game("lunatic", 777)
	_check(restored.import_state(legacy_state), "legacy save without difficulty_id imports")
	_check(restored.get_difficulty_id() == "normal"
		and is_equal_approx(restored._flood.get_effective_leak_inflow_rate(), 2.5)
		and not restored._hazards.get_stat_modifier_stack().has_modifier(&"difficulty", &"spawn_rate_mult"),
		"legacy save safely falls back to Normal baseline")
	# 新航程启动流程可携带选择难度。
	var launched: Node = restored.session.make_new_voyage("standard", 777, &"reimu", "lunatic")
	add_child(launched)
	_check(launched.get_difficulty_id() == "lunatic" and launched._economy.get_scrap() == 16,
		"new voyage launch path carries selected difficulty")
	launched.free()
	# 开局界面的四档难度选择器默认 Normal，并可将选择交给启动链路。
	var title_game: Node = GAME.instantiate()
	title_game.crew_registry_override = _crew_cards
	title_game.show_navigation = true
	add_child(title_game)
	var nav = title_game.session._navigation
	_check(nav != null and nav._difficulty_picker != null and nav._difficulty_picker.item_count == 4,
		"title screen exposes a four-tier difficulty selector")
	if nav != null and nav._difficulty_picker != null:
		var selected_index: int = nav._difficulty_picker.selected
		_check(selected_index >= 0 and str(nav._difficulty_picker.get_item_metadata(selected_index)) == "normal",
			"difficulty selector defaults to Normal")
		nav._choose_difficulty("hard")
		_check(nav._picked_difficulty == "hard", "difficulty selector updates the pending choice")
	title_game.free()
	# 有正式存档时，开局确认页会携带所选难度但不提前启动。
	var confirm_path: String = OS.get_temp_dir().path_join(
		"touhouark-baton4-confirm-%d.json" % OS.get_process_id())
	var confirm_save := SAVE.new(confirm_path)
	_check(confirm_save.write(saved_state) == OK, "confirmation fixture formal save writes")
	var title_confirm: Node = GAME.instantiate()
	title_confirm.crew_registry_override = _crew_cards
	title_confirm.show_navigation = true
	title_confirm.formal_save_path = confirm_path
	add_child(title_confirm)
	var nav_confirm = title_confirm.session._navigation
	if nav_confirm != null:
		nav_confirm._choose_difficulty("hard")
		nav_confirm.request_new("standard", 321, &"reimu", "hard")
		_check(nav_confirm.is_confirm()
			and nav_confirm._confirmed_difficulty == "hard",
			"new-game confirmation carries the selected difficulty without launching prematurely")
	title_confirm.free()
	DirAccess.remove_absolute(confirm_path)
	if is_instance_valid(restored):
		restored.free()
	game = null


func _difficulty_spawn_entry_value(g: Node) -> float:
	for entry: Dictionary in g._hazards.get_stat_modifier_stack().entries_for(&"spawn_rate_mult"):
		if StringName(str(entry.get("source_id", ""))) == &"difficulty":
			return 1.0 + float(entry.get("value", 0.0))
	return 1.0


func _expected_interval_for_diff(g: Node, diff_mult: float) -> float:
	var day: int = int(g._cycle.day_index)
	var deck_cells: int = int(g._get_deck_cell_count())
	var comps: int = int(g._crew.get_companion_count())
	var base_profile: Dictionary = g._hazards.compute_night_pressure_profile(day, deck_cells, comps)
	var total_rate: float = float(base_profile.get("rate_multiplier", 1.0)) * diff_mult
	var base_iv: float = float(g._hazards._base_spawn_interval)
	return maxf(base_iv / total_rate, minf(base_iv, HazardManager.MIN_EFFECTIVE_SPAWN_INTERVAL_SEC))


func _advance_to_night_day(g: Node, day: int) -> void:
	for _i: int in range(16):
		if int(g._cycle.day_index) == day and int(g._cycle.phase) == GameCycle.Phase.NIGHT:
			return
		g._cycle.force_next_phase()


func _test_solo_opening_ramp_marisa_and_captain_reset() -> void:
	var m2_cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var ramp_cfg: Dictionary = m2_cfg.get("solo_opening_ramp", {})
	var scales: Dictionary = ramp_cfg.get("solo_opening_spawn_excess_scales", {})
	_check(is_equal_approx(float(scales.get("1", 0.0)), 0.35) and is_equal_approx(float(scales.get("2", 0.0)), 0.65),
		"solo opening ramp scales come from m2_config")
	_check(is_equal_approx(SANDBOX_SCRIPT.compute_solo_opening_spawn_mult(1.55, 1, 0, m2_cfg), 1.1925)
		and is_equal_approx(SANDBOX_SCRIPT.compute_solo_opening_spawn_mult(1.55, 2, 0, m2_cfg), 1.3575)
		and is_equal_approx(SANDBOX_SCRIPT.compute_solo_opening_spawn_mult(1.55, 3, 0, m2_cfg), 1.55)
		and is_equal_approx(SANDBOX_SCRIPT.compute_solo_opening_spawn_mult(1.55, 1, 1, m2_cfg), 1.55)
		and is_equal_approx(SANDBOX_SCRIPT.compute_solo_opening_spawn_mult(1.0, 1, 0, m2_cfg), 1.0)
		and is_equal_approx(SANDBOX_SCRIPT.compute_solo_opening_spawn_mult(0.70, 1, 0, m2_cfg), 0.70),
		"solo opening pure formula exact anchors and normal/easy untouched")
	var custom_cfg := {"solo_opening_ramp": {"solo_opening_spawn_excess_scales": {"1": 0.5, "4": 0.25}}}
	_check(is_equal_approx(SANDBOX_SCRIPT.compute_solo_opening_spawn_mult(1.5, 1, 0, custom_cfg), 1.25)
		and is_equal_approx(SANDBOX_SCRIPT.compute_solo_opening_spawn_mult(1.5, 4, 0, custom_cfg), 1.125)
		and is_equal_approx(SANDBOX_SCRIPT.compute_solo_opening_spawn_mult(1.5, 2, 0, custom_cfg), 1.5),
		"solo opening scales are config-driven with zero hardcoded day table")

	var g1: Node = GAME.instantiate()
	g1.crew_registry_override = _crew_cards
	g1.launch_seed = 81201
	g1.launch_captain_id = &"sanae"
	g1.launch_difficulty_id = "lunatic"
	g1.set_process(false)
	add_child(g1)
	_advance_to_night_day(g1, 1)
	_check(int(g1._crew.get_companion_count()) == 0
		and is_equal_approx(_difficulty_spawn_entry_value(g1), 1.1925)
		and g1.is_solo_opening_ramp_active()
		and is_equal_approx(g1._hazards.get_spawn_interval(), 6.0 / 1.1925)
		and absf(g1._hazards.get_spawn_interval() - 5.0314) < 0.0001,
		"lunatic D1 solo effective diff spawn = 1.1925 and base interval 5.03s")
	_check(is_equal_approx(g1._flood.get_effective_leak_inflow_rate(), 2.5 * 1.45)
		and is_equal_approx(g1._ops.physics.get_sink_pressure_mult(), 1.30)
		and is_equal_approx(g1._cycle.night_duration, 72.0),
		"lunatic leak/sink/night duration parameters unchanged by solo ramp")
	var ledger: Node = g1._hud.get_node_or_null("HudLedger")
	if ledger != null:
		ledger.call("refresh_now")
		var row15: Dictionary = {}
		for r: Dictionary in ledger.call("get_cached_rows"):
			if int(r.get("index", -1)) == 15:
				row15 = r
				break
		var detail15: String = str(row15.get("detail", ""))
		_check(str(row15.get("value", "")).begins_with("5.03 s")
			and detail15.contains("单人起坡") and detail15.contains("速率 ×1.1925")
			and not detail15.contains("solo_opening") and not detail15.contains("spawn_rate"),
			"ledger row 15 reports effective rate and Chinese solo ramp source")
	g1._crew.unlock_all_slots()
	var recruited_ok: bool = g1._crew.recruit_companion(&"nitori")
	_check(recruited_ok and int(g1._crew.get_companion_count()) == 1
		and is_equal_approx(_difficulty_spawn_entry_value(g1), 1.55)
		and not g1.is_solo_opening_ramp_active()
		and absf(g1._hazards.get_spawn_interval() - _expected_interval_for_diff(g1, 1.55)) < 0.0001,
		"D1 recruiting 1st companion restores 1.55 diff spawn immediately (final interval unchanged)")
	_check(g1._crew.dismiss_companion(&"nitori"), "dismiss test companion succeeds")
	g1.refresh_roster()
	_check(int(g1._crew.get_companion_count()) == 0 and is_equal_approx(_difficulty_spawn_entry_value(g1), 1.1925),
		"returning to 0 companions re-applies D1 solo ramp")

	var g2: Node = GAME.instantiate()
	g2.crew_registry_override = _crew_cards
	g2.launch_seed = 81202
	g2.launch_captain_id = &"cirno"
	g2.launch_difficulty_id = "lunatic"
	g2.set_process(false)
	add_child(g2)
	_advance_to_night_day(g2, 2)
	_check(is_equal_approx(_difficulty_spawn_entry_value(g2), 1.3575)
		and is_equal_approx(6.0 / _difficulty_spawn_entry_value(g2), 4.419924318)
		and absf(g2._hazards.get_spawn_interval() - _expected_interval_for_diff(g2, 1.3575)) < 0.0001,
		"lunatic D2 solo effective diff spawn = 1.3575 (diff base interval 4.42s)")
	var d2_snap: Dictionary = g2.export_state()
	var d2_iv: float = g2._hazards.get_spawn_interval()
	g2.apply_difficulty("normal")
	g2._crew.unlock_all_slots()
	g2._crew.recruit_companion(&"nitori")
	_check(g2.import_state(d2_snap) and is_equal_approx(_difficulty_spawn_entry_value(g2), 1.3575)
		and is_equal_approx(g2._hazards.get_spawn_interval(), d2_iv),
		"D2 solo snapshot load restores exact ramp state")
	var d2_snap2: Dictionary = g2.export_state()
	_check(g2.import_state(d2_snap2) and is_equal_approx(_difficulty_spawn_entry_value(g2), 1.3575)
		and is_equal_approx(g2._hazards.get_spawn_interval(), d2_iv),
		"repeated save/load of solo ramp is idempotent")
	_advance_to_night_day(g2, 3)
	_check(is_equal_approx(_difficulty_spawn_entry_value(g2), 1.55)
		and is_equal_approx(6.0 / _difficulty_spawn_entry_value(g2), 6.0 / 1.55)
		and absf(g2._hazards.get_spawn_interval() - _expected_interval_for_diff(g2, 1.55)) < 0.0001,
		"lunatic D3 solo restores full 1.55 diff spawn with zero change to prior D3 interval")
	g2.free()

	for diff_id: String in ["normal", "easy"]:
		var gn: Node = GAME.instantiate()
		gn.crew_registry_override = _crew_cards
		gn.launch_seed = 81300 + diff_id.length()
		gn.launch_difficulty_id = diff_id
		gn.set_process(false)
		add_child(gn)
		var raw_rate: float = Difficulty.mult(diff_id, "hazard_rate_mult")
		_advance_to_night_day(gn, 1)
		var ok_diff: bool = is_equal_approx(_difficulty_spawn_entry_value(gn), raw_rate) \
			and not gn.is_solo_opening_ramp_active() \
			and absf(gn._hazards.get_spawn_interval() - _expected_interval_for_diff(gn, raw_rate)) < 0.0001
		_advance_to_night_day(gn, 2)
		ok_diff = ok_diff and is_equal_approx(_difficulty_spawn_entry_value(gn), raw_rate) \
			and not gn.is_solo_opening_ramp_active() \
			and absf(gn._hazards.get_spawn_interval() - _expected_interval_for_diff(gn, raw_rate)) < 0.0001
		gn._crew.unlock_all_slots()
		gn._crew.recruit_companion(&"nitori")
		ok_diff = ok_diff and is_equal_approx(_difficulty_spawn_entry_value(gn), raw_rate)
		_advance_to_night_day(gn, 3)
		ok_diff = ok_diff and is_equal_approx(_difficulty_spawn_entry_value(gn), raw_rate) \
			and absf(gn._hazards.get_spawn_interval() - _expected_interval_for_diff(gn, raw_rate)) < 0.0001
		_check(ok_diff, "%s D1-D3 solo/with companion spawn rate stays 0%% changed" % diff_id)
		gn.free()

	var marisa_card: Dictionary = ConfigLoader.load_dict("res://data/crew/marisa.json")
	var cirno_card: Dictionary = ConfigLoader.load_dict("res://data/crew/cirno.json")
	var sanae_card: Dictionary = ConfigLoader.load_dict("res://data/crew/sanae.json")
	_check(is_equal_approx(float(marisa_card.stats.get("repair_rate_mult", 0.0)), 0.78)
		and is_equal_approx(float(marisa_card.stats.get("repair_rate_mult", 0.0)), float(cirno_card.stats.get("repair_rate_mult", -1.0)))
		and is_equal_approx(float(sanae_card.stats.get("repair_rate_mult", 0.0)), 0.96),
		"marisa repair_rate_mult == 0.78 (cirno parity), sanae stays 0.96")
	g1.free()

	var cap_ids: Array[StringName] = [&"sanae", &"marisa", &"reisen"]
	for idx: int in range(cap_ids.size()):
		var cid: StringName = cap_ids[idx]
		var gcap: Node = GAME.instantiate()
		gcap.crew_registry_override = _crew_cards
		gcap.launch_seed = 81500 + idx
		gcap.launch_captain_id = cid
		gcap.launch_difficulty_id = "lunatic"
		gcap.set_process(false)
		add_child(gcap)
		gcap._cycle.force_next_phase()
		var flood: FloodSystem = gcap._flood
		var p: Player = gcap._player
		p.set_process(false)
		var tripped: bool = false
		for src: Vector2i in flood.get_power_source_cells():
			if flood.trip_source(src):
				tripped = flood.is_power_tripped()
			if tripped:
				break
		var positioned := false
		var stand_cell := Vector2i(-1, -1)
		if tripped:
			var faults: Array[Vector2i] = flood.get_fault_cells()
			var center_cell: Vector2i = faults[0] if not faults.is_empty() else Vector2i(7, 8)
			for radius: int in range(0, 4):
				for dx: int in range(-radius, radius + 1):
					for dy: int in range(-radius, radius + 1):
						var cand := center_cell + Vector2i(dx, dy)
						if not p._can_stand(cand):
							continue
						_place_player(p, cand)
						if StringName(p.resolve_interact_intent(gcap._hazards).get("kind", &"")) == &"breaker":
							stand_cell = cand
							positioned = true
							break
					if positioned:
						break
				if positioned:
					break
		_check(positioned and tripped, "captain %s positioned for manual breaker reset" % String(cid))
		if positioned:
			var duration_expected: float = CrewTraits.reset_seconds(p.form_traits, p.get_grid_cell(), flood, float(flood.get_value("breaker_reset_hold_sec")))
			var target_dur: float = 1.2 / 1.12 if cid == &"reisen" else 1.2
			var card_reset_expected: float = 1.8 if cid == &"sanae" else 2.4
			var prog_before: float = float(flood._breaker_progress)
			var handled: bool = p.execute_prioritized_interact(0.12)
			var prog_after: float = float(flood._breaker_progress)
			_check(is_equal_approx(duration_expected, target_dur)
				and absf((prog_after - prog_before) - 0.12 / target_dur) < 0.0005
				and is_equal_approx(float(p._crew_stats.get("breaker_reset_sec", 0.0)), card_reset_expected)
				and (cid != &"marisa" or is_equal_approx(float(p._crew_stats.get("repair_rate_mult", 0.0)), 0.78)),
				"captain %s manual reset uses 1.20s base (duration %.4fs) while card breaker_reset_sec stays %.2f" % [String(cid), duration_expected, card_reset_expected])
			var faults_before: int = flood.get_fault_cells().size()
			p.execute_prioritized_interact(duration_expected)
			_check(flood.get_fault_cells().size() < faults_before, "captain %s completes manual reset" % String(cid))
		gcap.free()

	var gai: Node = GAME.instantiate()
	gai.crew_registry_override = _crew_cards
	gai.launch_seed = 81600
	gai.launch_captain_id = &"reimu"
	gai.set_process(false)
	add_child(gai)
	gai._crew.unlock_all_slots()
	var ai_bases_ok := true
	for aid: StringName in [&"sanae", &"marisa", &"reisen"]:
		if not gai._crew.recruit_companion(aid):
			ai_bases_ok = false
			continue
		var comp: CrewSystem.CompanionState = gai._crew.get_companion(aid)
		var ai_reset_expected: float = 1.8 if aid == &"sanae" else 2.4
		if comp == null or not is_equal_approx(comp.get_breaker_reset_sec(), ai_reset_expected):
			ai_bases_ok = false
		elif aid == &"reisen" and absf(CrewTraits.reset_seconds(comp.trait_runtime, comp.cell, gai._flood, comp.get_breaker_reset_sec()) - 2.4 / 1.12) > 0.0001:
			ai_bases_ok = false
	_check(ai_bases_ok, "same characters as AI companions keep card breaker_reset_sec base (sanae 1.80s / others 2.40s)")
	gai.free()


# —— 第 4.5B 棒（一）：船长默认身高 + 通用 visual_scale_mult 接口 ——

func _test_captain_scale_and_multiplier() -> void:
	var g: Node = _spawn_game("normal", 1234)
	await get_tree().process_frame
	await get_tree().process_frame
	var player: Player = g._player
	var card: Dictionary = g._crew.get_captain_card()
	var sprite: Sprite2D = g._view._art_player_sprite
	var cell_size: float = float(g._grid.cell_size)
	var base_expected: float = cell_size * CompanionActor.REFERENCE_VISUAL_HEIGHT_RATIO * float(card.get("visual_scale", 1.0))
	_check(sprite != null and sprite.visible and sprite.texture != null, "captain art sprite is available for default captain")
	_check(is_equal_approx(player.visual_scale_mult, 1.0) and is_equal_approx(player.visual_scale, float(card.get("visual_scale", 1.0))),
		"default captain visual_scale_mult is 1.0 and base scale comes from the card")
	var base_height: float = _texture_used_height(sprite.texture) * sprite.scale.y
	_check(is_equal_approx(base_height, base_expected),
		"captain default rendered height aligns with CompanionActor baseline (%f vs %f)" % [base_height, base_expected])
	_check(is_equal_approx(sprite.scale.y, g._crew_art.get_normalized_character_scale("reimu_idle", cell_size, "reimu", player.visual_scale, 1.0).y),
		"captain default sprite scale equals normalized CompanionActor formula")
	var feet: Vector2 = player.get_feet_center()
	var sprite_feet := Vector2(sprite.position.x + sprite.texture.get_size().x * sprite.scale.x * 0.5,
		sprite.position.y + sprite.texture.get_size().y * sprite.scale.y)
	_check(sprite_feet.is_equal_approx(feet), "captain sprite foot anchor sits exactly on the floor line")

	# 不同原始清单缩放的船长（例如清单 scale=1 的晚归船员）也必须归一化到同一身高，不再巨大化顶天花板。
	var remi: Node = _new_game(&"remilia", 1234)
	await get_tree().process_frame
	await get_tree().process_frame
	var remi_card: Dictionary = remi._crew.get_captain_card()
	var remi_sprite: Sprite2D = remi._view._art_player_sprite
	var remi_expected: float = cell_size * CompanionActor.REFERENCE_VISUAL_HEIGHT_RATIO * float(remi_card.get("visual_scale", 1.0))
	var remi_height: float = _texture_used_height(remi_sprite.texture) * remi_sprite.scale.y
	_check(is_equal_approx(remi_height, remi_expected) and remi_sprite.scale.y < 0.6,
		"captain with raw manifest scale 1.0 is height-normalized instead of giant (%f vs %f)" % [remi_height, remi_expected])
	_check(is_equal_approx(remi_sprite.position.y + remi_sprite.texture.get_size().y * remi_sprite.scale.y,
		remi._player.get_feet_center().y), "normalized captain still stands on the floor line")
	remi.free()

	# visual_scale_mult = 1.75：渲染缩放、脚底锚点、头顶气泡抬升。
	g = _spawn_game("normal", 1234)
	await get_tree().process_frame
	await get_tree().process_frame
	player = g._player
	sprite = g._view._art_player_sprite
	base_height = _texture_used_height(sprite.texture) * sprite.scale.y
	var base_scale: Vector2 = sprite.scale
	player.visual_scale_mult = 1.75
	await get_tree().process_frame
	await get_tree().process_frame
	_check(is_equal_approx(player.visual_scale_mult, 1.75), "visual_scale_mult accepts 1.75")
	_check(sprite.scale.is_equal_approx(base_scale * 1.75), "captain render scale follows visual_scale_mult = 1.75")
	_check(is_equal_approx(_texture_used_height(sprite.texture) * sprite.scale.y, base_height * 1.75),
		"captain rendered height scales 1.75x")
	feet = player.get_feet_center()
	sprite_feet = Vector2(sprite.position.x + sprite.texture.get_size().x * sprite.scale.x * 0.5,
		sprite.position.y + sprite.texture.get_size().y * sprite.scale.y)
	_check(sprite_feet.is_equal_approx(feet), "scaled captain keeps foot anchor on the floor without floating")
	_check(is_equal_approx(player.get_overhead_bubble_lift(), base_height * 0.75)
		and player._bail_label.position.y < Player.BUBBLE_BASE_OFFSET_Y - 30.0,
		"captain overhead bubble lifts with the scale multiplier")
	player.visual_scale_mult = 9.0
	_check(is_equal_approx(player.visual_scale_mult, Player.VISUAL_SCALE_MULT_MAX), "visual_scale_mult clamps to upper bound 2.0")
	player.visual_scale_mult = 0.1
	_check(is_equal_approx(player.visual_scale_mult, Player.VISUAL_SCALE_MULT_MIN), "visual_scale_mult clamps to lower bound 0.5")
	player.visual_scale_mult = 1.75
	await get_tree().process_frame
	await get_tree().process_frame

	# 同伴实体同样支持 visual_scale_mult 与气泡抬升。
	g._crew.unlock_all_slots()
	_check(g._crew.recruit_companion(&"nitori"), "fixture companion recruited for scale hook")
	var actor: CompanionActor = g.get_companion_actor(&"nitori")
	_check(actor != null, "companion actor exists for scale hook")
	if actor != null:
		var actor_h0: float = actor.get_rendered_character_height()
		var bubble_y0: float = actor.get_bubble_offset_y()
		actor.visual_scale_mult = 1.75
		_check(is_equal_approx(actor.get_rendered_character_height(), actor_h0 * 1.75),
			"companion visual_scale_mult scales rendered art 1.75x")
		_check(actor.get_bubble_offset_y() < bubble_y0 - 20.0 and actor.get_overhead_bubble_lift() > 0.0,
			"companion overhead bubble lifts with visual_scale_mult")
		actor.visual_scale_mult = 1.0

	# 存读档持久化。
	var exported: Dictionary = g.export_state()
	_check(is_equal_approx(float((exported.get("player", {}) as Dictionary).get("visual_scale_mult", -1.0)), 1.75),
		"visual_scale_mult exported in player state")
	var reloaded: Node = _new_game()
	await get_tree().process_frame
	var reload_ok: bool = reloaded.import_state(exported)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(reload_ok and is_equal_approx(reloaded._player.visual_scale_mult, 1.75),
		"visual_scale_mult survives export/import roundtrip")
	_check(reloaded._view._art_player_sprite.scale.y > 0.8 and is_equal_approx(
		reloaded._player._bail_label.position.y, Player.BUBBLE_BASE_OFFSET_Y - reloaded._player.get_overhead_bubble_lift()),
		"reloaded captain renders scaled with lifted bubble")
	var legacy: Dictionary = exported.duplicate(true)
	(legacy["player"] as Dictionary).erase("visual_scale_mult")
	reloaded._player.visual_scale_mult = 1.0
	_check(reloaded.import_state(legacy) and is_equal_approx(reloaded._player.visual_scale_mult, 1.0),
		"legacy save without visual_scale_mult falls back to 1.0")
	reloaded.free()

	# 通用事件效果接口：add_temp_modifier(target=captain, stat_key=captain_scale_mult, duration_days)。
	var registry := EventCardRegistry.new()
	var event_card := {
		"id": "fixture_captain_giant", "pool": "salvage", "priority": 1, "weight": 1,
		"title": "巨大化测试卡", "body": "仅用于验证通用缩放状态效果。",
		"options": [
			{"id": "accept", "label": "接受", "effects": [
				{"type": "add_temp_modifier", "params": {
					"target": "captain", "stat_key": "captain_scale_mult",
					"op": "OVERRIDE", "value": 1.6, "duration_days": 2}},
			]},
			{"id": "decline", "label": "婉拒", "effects": []},
		],
	}
	_check(registry.register_card_for_test(event_card), "event card schema accepts captain_scale_mult timed modifier")
	var effect_ok: bool = g._event_system.apply_status_effect("captain", "captain_scale_mult", "OVERRIDE", 1.6, 2, "fixture:giant")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(effect_ok and is_equal_approx(player.visual_scale_mult, 1.6), "generic status effect drives captain_scale_mult")
	_check(sprite.scale.is_equal_approx(base_scale * 1.6), "event-driven captain_scale_mult scales the rendered captain")
	var persisted: Dictionary = g.export_state()
	_check((persisted.get("events", {}) as Dictionary).get("timed_modifiers", []).size() == 1,
		"captain_scale_mult timed modifier persisted in event snapshot")
	g._event_system.on_day_started(2)
	_check(is_equal_approx(player.visual_scale_mult, 1.6), "captain_scale_mult stays active before its duration expires")
	g._event_system.on_day_started(3)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(is_equal_approx(player.visual_scale_mult, 1.0) and g._event_system.get_timed_modifiers().is_empty(),
		"captain_scale_mult expires back to 1.0 after its duration days")
	var fresh_effect: Node = _new_game()
	await get_tree().process_frame
	fresh_effect._event_system.apply_status_effect("captain", "captain_scale_mult", "OVERRIDE", 1.6, 2, "fixture:giant")
	var effect_state: Dictionary = fresh_effect.export_state()
	var effect_loaded: Node = _new_game()
	await get_tree().process_frame
	_check(effect_loaded.import_state(effect_state) and is_equal_approx(effect_loaded._player.visual_scale_mult, 1.6),
		"timed captain_scale_mult restored from saved snapshot")
	effect_loaded.free()
	fresh_effect.free()


func _test_platform_refactor() -> void:
	var g: Node = _spawn_game("normal", 1234)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	g._view.hull_tiers.unlocked_tier_index = 2
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "platform fixture builds 2F")
	var foot := Vector2i(4, 6)
	_check(ctl._try_toggle_floor(foot), "platform fixture opens an interdeck H-Edge")
	var before_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	var before_cells: int = before_comp.cells.size() if before_comp != null else -1
	_check(ctl._try_build_platform(foot) and grid.is_platform(foot), "T builds a platform directly on the opened H-Edge gap")
	_check(CrewNavigator.can_stand(grid, ops, foot) and not ops.has_floor_below(foot),
		"gap platform is standable while the interdeck opening stays open")
	_check(ctl._try_build_platform(foot) and not grid.is_platform(foot), "T toggles the gap platform off")
	_check(ctl._try_build_platform(foot), "gap platform can be rebuilt")
	var after_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	_check(after_comp != null and after_comp.cells.size() == before_cells,
		"gap platform stays fully water-permeable and does not change compartment cells")
	# 轻型 1×1 可放，重件仍拒绝。
	var crate: BlockDefinition = ctl.definition_for(CRATE)
	var heavy: BlockDefinition = ctl.definition_for(&"pump_1x1")
	_check(FurnitureSpace.check(grid, ops, foot, crate) == BuildController.OK, "light 1x1 furniture fits on gap platform")
	_check(FurnitureSpace.check(grid, ops, foot, heavy) == &"platform_capacity", "heavy furniture is rejected on platform")
	var wide_light := BlockCatalog._parse({
		"id": "fixture_wide_light", "display_name": "测试宽轻件",
		"size": [2, 1], "passable": true, "blocks_water": false, "weight_class": "light",
	})
	_check(wide_light != null and FurnitureSpace.check(grid, ops, foot, wide_light) == &"platform_capacity",
		"platform capacity is strictly limited to 1x1 light furniture")
	# 平台单向速降 + 禁止无梯向上。
	_check(CrewNavigator.get_neighbors(grid, ops, foot).has(Vector2i(4, 8)),
		"gap platform offers a one-way drop to the lower floor")
	_check(not CrewNavigator.get_neighbors(grid, ops, Vector2i(4, 8)).has(foot),
		"crew cannot climb up through an open gap platform without a ladder")
	# 统一平台规则：封顶层内中线平台同样是可站立的合法支撑面。
	_check(ctl._try_build_platform(Vector2i(5, 8)) and grid.is_platform(Vector2i(5, 7)),
		"T still builds the intra-deck midline platform")
	_check(ops.is_walkable_platform(Vector2i(5, 7))
		and CrewNavigator.can_stand(grid, ops, Vector2i(5, 7))
		and CrewNavigator.is_walkable_support(grid, ops, Vector2i(5, 7)),
		"closed intra-deck midline platform is always a walkable support surface")
	_check(ctl._try_build_platform(Vector2i(4, 7)) and grid.is_platform(Vector2i(4, 7)),
		"fixture builds a ladder-free platform for the coexistence-schema check")
	# 平台与竹梯互相允许共存，且无需梯子不能向上。
	_check(ctl._try_build_ladder(Vector2i(5, 8)), "ladder can be built through an existing platform")
	_check(grid.ladders.has(Vector2i(5, 7)) and grid.is_platform(Vector2i(5, 7)),
		"ladder and platform coexist on the same head cell")
	_check(ctl._try_build_platform(Vector2i(6, 8)) and grid.is_platform(Vector2i(6, 7)), "fixture second platform")
	_check(ctl._try_build_ladder(Vector2i(6, 8)), "ladder can still be built after a platform")
	# 卡带 allows_platform_pass 通用字段。
	var pass_card := BlockCatalog._parse({
		"id": "fixture_platform_ladder", "display_name": "测试穿台梯",
		"size": [1, 2], "passable": true, "blocks_water": false,
		"weight_class": "light", "allows_platform_pass": true,
	})
	var block_card := BlockCatalog._parse({
		"id": "fixture_platform_blocker", "display_name": "测试穿台大件",
		"size": [1, 2], "passable": true, "blocks_water": false,
		"weight_class": "light",
	})
	_check(pass_card != null and pass_card.allows_platform_pass and block_card != null and not block_card.allows_platform_pass,
		"allows_platform_pass defaults false and parses true")
	_check(FurnitureSpace.check(grid, ops, Vector2i(4, 7), pass_card) == BuildController.OK,
		"allow-platform card may pass through a platform")
	_check(FurnitureSpace.check(grid, ops, Vector2i(4, 7), block_card) == &"crossing_platform",
		"ordinary tall cards remain mutually exclusive with platforms")


func _test_daytime_movement_and_companions() -> void:
	var g: Node = _spawn_game("normal", 2026)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var player: Player = g._player
	var crew: CrewSystem = g._crew
	var cycle: GameCycle = g._cycle
	_check(cycle.phase == GameCycle.Phase.DAY and player.is_day_controllable() and not player.is_active(),
		"daytime player is controllable while night-active semantics stay intact")
	_check(player.try_move(Vector2i(-1, 0)), "player can walk during daytime")
	player.advance(2.0)
	_check(player.get_grid_cell() == Vector2i(4, 8), "daytime walk reaches the neighbouring cabin cell")
	# 点击目标格寻路（默认无工具态）。
	var target := Vector2i(6, 8)
	var point: Vector2 = g._view.get_global_transform_with_canvas() * (
		(Vector2(target) + Vector2(0.5, 0.5)) * float(grid.cell_size))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = point
	g._unhandled_input(click)
	_check(player.has_day_path(), "clicking a target cell starts daytime path movement")
	for _i: int in 60:
		player.advance(0.1)
	_check(player.get_grid_cell() == target, "daytime click-to-move arrives at the target cell")
	# 同伴白昼巡舱与残留积水协作。
	crew.unlock_all_slots()
	_check(crew.recruit_companion(&"nitori"), "fixture companion recruited")
	var comp: CrewSystem.CompanionState = crew.get_companion(&"nitori")
	g._hazards.clear_all_hazards()
	g._flood.drain_all()
	var floor_speed: float = float(crew.call("_compute_move_speed", comp, Vector2i(5, 8)))
	var roof_speed: float = float(crew.call("_compute_move_speed", comp, Vector2i(4, 6)))
	_check(is_equal_approx(roof_speed, floor_speed),
		"daytime companions keep full walking speed on open roof cells")
	_check(player._speed_multiplier(Vector2i(4, 6)) == 1.0,
		"daytime player keeps full walking speed on open roof cells")
	var start_cell: Vector2i = comp.cell
	for _i: int in 30:
		crew.advance(0.1)
	_check(comp.cell != start_cell or not comp.path.is_empty(),
		"idle daytime companion strolls lightly around reachable cabins")
	# 白天在同伴脚下放实心阻挡：自动迁到合法格。
	var blocker_id: int = grid.place_occupant(comp.cell, Vector2i.ONE, true, 1.0)
	EventBus.grid_changed.emit()
	_check(blocker_id != 0 and CrewNavigator.can_stand(grid, ops, comp.cell),
		"daytime solid placement under a companion relocates them safely")
	grid.remove_occupant(blocker_id)
	EventBus.grid_changed.emit()
	# 白天残留积水：自动协作排水。
	crew.place_companion_at(&"nitori", Vector2i(4, 8))
	crew.set_stance(CrewSystem.CrewStance.AUTO)
	g._flood.set_level_at(Vector2i(4, 8), 12.0)
	crew.advance(0.1)
	_check(comp.task_kind == CrewSystem.ACTION_BAIL,
		"daytime companion helps drain residual water")
	for _i: int in 20:
		crew.advance(0.1)
	_check(g._flood.get_level_at(Vector2i(4, 8)) < 12.0, "daytime companion actually lowers residual water")
	# 昼夜无线衔接：切换时保持真实站位，不做瞬移。
	var before_cell: Vector2i = comp.cell
	var player_cell: Vector2i = player.get_grid_cell()
	cycle.force_next_phase()
	_check(cycle.phase == GameCycle.Phase.NIGHT and player.is_active() and not player.is_day_controllable()
		and comp.cell == before_cell and player.get_grid_cell() == player_cell,
		"DAY -> NIGHT keeps real positions and switches control mode")
	cycle.force_next_phase()
	cycle.force_next_phase()
	_check(cycle.phase == GameCycle.Phase.DAY and player.is_day_controllable()
		and comp.cell == before_cell and player.get_grid_cell() == player_cell,
		"NIGHT -> SUMMARY -> DAY returns daytime control without teleport reset")


# —— 第 4.5B 棒（一）：拆板位平台 / 挑高区平台白昼手动横向通行 ——

func _test_gap_platform_day_walk() -> void:
	var g: Node = _spawn_game("normal", 4242)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var player: Player = g._player
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)) and ctl._try_build_upper_deck(Vector2i(5, 6)),
		"gap platform fixture builds 2F columns 4-5")
	_check(ctl._try_toggle_floor(Vector2i(4, 6)) and ctl._try_build_platform(Vector2i(4, 6))
		and grid.is_platform(Vector2i(4, 6)) and ops.is_walkable_platform(Vector2i(4, 6)),
		"gap platform fixture opens 2F floor and installs a walkable gap platform")
	_check(CrewNavigator.is_walkable_support(grid, ops, Vector2i(4, 6))
		and CrewNavigator.is_walkable_support(grid, ops, Vector2i(5, 6)),
		"manual support check recognizes both cabin floor and gap platform")
	player.set_day_controllable(true)
	_place_player(player, Vector2i(5, 6))
	# 1) 手动 A/D 从相邻舱室迈上拆板位平台：不踩空、不掉落。
	_check(player.try_move(Vector2i(-1, 0)), "player can manually step from 2F cabin onto the gap platform")
	for _i: int in 30:
		player.advance(0.05)
	_check(player.get_grid_cell() == Vector2i(4, 6) and not player.is_falling() and player.is_on_solid_cell(),
		"manual horizontal walk rests stably on the gap platform without falling through")
	_check(player.position.is_equal_approx(player.call("_cell_to_position", Vector2i(4, 6))),
		"player stays anchored on the platform cell instead of dropping to the lower deck")
	# 2) 从平台横向走回相邻舱室。
	_check(player.try_move(Vector2i(1, 0)), "player can walk back from gap platform to the neighbouring cabin")
	for _i: int in 30:
		player.advance(0.05)
	_check(player.get_grid_cell() == Vector2i(5, 6) and not player.is_falling(),
		"horizontal exit from gap platform stays supported")
	# 3) 平台上按 S 单向速降下层。
	_place_player(player, Vector2i(4, 6))
	_check(player.try_move(Vector2i(0, 1)), "S drops one-way from gap platform to the lower floor")
	for _i: int in 50:
		player.advance(0.05)
	_check(player.get_grid_cell() == Vector2i(4, 8) and not player.is_falling(),
		"one-way drop from gap platform lands on the lower cabin floor")
	# 4) 下层无梯严禁向上爬回平台。
	_check(not player.try_move(Vector2i(0, -1)) and player.get_grid_cell() == Vector2i(4, 8),
		"player cannot climb back up to the gap platform without a ladder")
	_check(not CrewNavigator.is_reachable(grid, ops, Vector2i(4, 8), Vector2i(4, 6)),
		"gap platform stays unreachable from below without a ladder")
	# 5) 点击下层目标：沿单向速降路径到达下层。
	_place_player(player, Vector2i(4, 6))
	var drop_path: Array[Vector2i] = CrewNavigator.find_path(grid, ops, Vector2i(4, 6), Vector2i(4, 8))
	_check(drop_path == [Vector2i(4, 6), Vector2i(4, 8)] and player.set_day_path(drop_path),
		"clicking the lower floor builds a one-way drop path from the platform")
	for _i: int in 60:
		player.advance(0.05)
	_check(player.get_grid_cell() == Vector2i(4, 8) and not player.is_falling(),
		"click-to-move one-way drop arrives on the lower floor")
	# 6) 挑高区平台：上方打开的可站平台同样是合法水平支撑面。
	_check(ctl._try_build_platform(Vector2i(4, 7)) and grid.is_platform(Vector2i(4, 7))
		and ops.is_walkable_platform(Vector2i(4, 7)) and CrewNavigator.can_stand(grid, ops, Vector2i(4, 7)),
		"elevated platform under an open ceiling is walkable support")
	_check(ctl._try_toggle_floor(Vector2i(5, 6)) and ctl._try_build_platform(Vector2i(5, 8))
		and grid.is_platform(Vector2i(5, 7)) and ops.is_walkable_platform(Vector2i(5, 7)),
		"second adjacent elevated platform fixture ready")
	_place_player(player, Vector2i(5, 7))
	_check(player.try_move(Vector2i(-1, 0)), "player can walk horizontally between adjacent elevated platforms")
	for _i: int in 30:
		player.advance(0.05)
	_check(player.get_grid_cell() == Vector2i(4, 7) and not player.is_falling() and player.is_on_solid_cell(),
		"player rests stably on the elevated platform after horizontal walk")


## 构造键盘事件供白昼手动输入入口测试。
func _key_event(code: Key, pressed: bool = true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	return ev


## 连续多帧模拟：按住指定水平键，直到到达 target 格或超时；返回是否到达。
func _hold_horizontal_until(player: Player, code: Key, target: Vector2i, max_frames: int = 240) -> bool:
	var dir_x: int = -1 if code == KEY_A else 1
	var press := _key_event(code)
	player._input(press)
	var arrived: bool = false
	for _i: int in max_frames:
		if not player.is_moving() and player.get_grid_cell() != target:
			player.try_move(Vector2i(dir_x, 0))
		player.advance(1.0 / 60.0)
		if player.get_grid_cell() == target and not player.is_moving():
			arrived = true
			break
		if player.is_falling():
			break
	var release := _key_event(code, false)
	player._input(release)
	for _i: int in 3:
		player.advance(1.0 / 60.0)
	return arrived


## 第 4.5B 热修：从梯子连续帧爬到 2F 拆板位平台并横向离梯，全程不得穿透平台坠落。
func _test_ladder_platform_exit_multiframe() -> void:
	var g: Node = _spawn_game("normal", 5151)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var player: Player = g._player
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 6)), "ladder-platform fixture builds 2F column %d" % x)
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_toggle_floor(Vector2i(x, 6)) and ctl._try_build_platform(Vector2i(x, 6))
			and ops.is_walkable_platform(Vector2i(x, 6)),
			"ladder-platform fixture lays gap platform at 2F column %d" % x)
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 4)), "ladder-platform fixture builds 3F column %d" % x)
	_check(ctl._try_build_ladder(Vector2i(5, 8)) and grid.ladders.has(Vector2i(5, 7)),
		"ladder-platform fixture builds 1F-2F ladder")
	_check(ctl._try_build_ladder(Vector2i(5, 6)) and grid.ladders.has(Vector2i(5, 5)),
		"ladder-platform fixture builds 2F-3F ladder")
	player.set_day_controllable(true)
	var dt: float = 1.0 / 60.0
	# 1) 1F 梯子格按住 W 连续帧爬到接近 2F 平台顶面（脚底略低于平台线数像素）。
	_place_player(player, Vector2i(5, 8))
	player.set_climb_hold(-1)
	var frames: int = 0
	while frames < 300:
		player.advance(dt)
		frames += 1
		if player._current_row_float() <= 6.12 and player.get_grid_cell() == Vector2i(5, 7):
			break
	player.set_climb_hold(0)
	# 立即按 A 横向离梯，连续多帧按住走到左侧拆板位平台格 (4,6)。
	var left_ok: bool = _hold_horizontal_until(player, KEY_A, Vector2i(4, 6))
	_check(left_ok and player.get_grid_cell() == Vector2i(4, 6) and not player.is_falling()
		and is_equal_approx(player._current_row_float(), 6.0),
		"holding A near 2F platform height lands on 2F gap platform without falling through")
	_check(player.position.is_equal_approx(player.call("_cell_to_position", Vector2i(4, 6))),
		"ladder exit snaps player feet exactly onto the 2F platform support surface")
	# 1b) 禁止跨整格向上吸附：仅有 2F 拆板位平台、没有同层夹层时，从梯井格 (5,7) 按 A 不得斜穿到 (4,6)。
	_place_player(player, Vector2i(5, 7))
	player._input(_key_event(KEY_A))
	for _i: int in 120:
		player.advance(dt)
	_check(player.get_grid_cell() == Vector2i(4, 8) and not player.is_falling(),
		"ladder-well horizontal exit without same-row support falls to 1F instead of climbing into upper-row platform")
	# 1c) 爬梯到 2F 平台格 (5,6) 完全停稳后松开 W，再按 A 横走。
	_place_player(player, Vector2i(5, 8))
	player.set_climb_hold(-1)
	frames = 0
	while frames < 300:
		if player._current_row_float() <= 6.25 and player.get_grid_cell() == Vector2i(5, 7):
			break
		player.advance(dt)
		frames += 1
	player.set_climb_hold(0)
	for _i: int in 60:
		player.advance(dt)
	var settled_left: bool = _hold_horizontal_until(player, KEY_A, Vector2i(4, 6))
	_check(settled_left and player.get_grid_cell() == Vector2i(4, 6) and not player.is_falling(),
		"walking A after settling exactly on 2F platform stays on the platform")
	# 2) 按住 D 连续帧走回梯子格 (5,6)，继续走过右侧拆板位平台格 (6,6)。
	var right_ok: bool = _hold_horizontal_until(player, KEY_D, Vector2i(6, 6), 360)
	_check(right_ok and player.get_grid_cell() == Vector2i(6, 6) and not player.is_falling()
		and is_equal_approx(player._current_row_float(), 6.0),
		"holding D walks back through the ladder cell and onto the right gap platform")
	# 3) 从 3F 梯子格按住 S 下梯停在 2F，松开后按 A 横走上平台。
	_place_player(player, Vector2i(5, 4))
	player.set_climb_hold(1)
	frames = 0
	while frames < 300:
		player.advance(dt)
		frames += 1
		if player._current_row_float() >= 5.88 and player.get_grid_cell() == Vector2i(5, 5):
			break
	player.set_climb_hold(0)
	var descend_left: bool = _hold_horizontal_until(player, KEY_A, Vector2i(4, 6))
	_check(descend_left and player.get_grid_cell() == Vector2i(4, 6) and not player.is_falling(),
		"descending from 3F by S and then holding A walks onto 2F platform without falling")
	# 4) 稳站 2F 平台格主动按 S：单向速降回 1F。
	_place_player(player, Vector2i(7, 6))
	var drop_started: bool = player.try_move(Vector2i(0, 1))
	for _i: int in 80:
		player.advance(dt)
	_check(drop_started and player.get_grid_cell() == Vector2i(7, 8) and not player.is_falling(),
		"one-way S drop from 2F platform lands on 1F floor")
	# 5) 1F 无梯严禁向上爬回平台。
	var no_ladder_climb: bool = player.try_move(Vector2i(0, -1))
	for _i: int in 20:
		player.advance(dt)
	_check(not no_ladder_climb and player.get_grid_cell() == Vector2i(7, 8),
		"1F floor without a ladder cannot climb upward through the gap platform")


## 第 4.5B 热修续：1F/2F 层内中线夹层（上方保留实心楼板）离梯必须同高度水平迈出。
func _test_ladder_midline_platform_exit_height() -> void:
	var g: Node = _spawn_game("normal", 5153)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var player: Player = g._player
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	for x: int in [4, 5, 6]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 6)), "midline fixture builds 2F column %d" % x)
	_check(ctl._try_toggle_floor(Vector2i(5, 6)), "midline fixture opens 2F ladder hatch")
	for x: int in [4, 5, 6]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 4)), "midline fixture builds 3F column %d" % x)
	_check(ctl._try_build_ladder(Vector2i(5, 8)) and grid.ladders.has(Vector2i(5, 7)),
		"midline fixture builds 1F-2F ladder at midline height")
	_check(ctl._try_build_ladder(Vector2i(5, 6)) and grid.ladders.has(Vector2i(5, 5)),
		"midline fixture builds 2F-3F ladder at midline height")
	_check(ctl._try_build_platform(Vector2i(4, 8)) and grid.is_platform(Vector2i(4, 7))
		and ctl._try_build_platform(Vector2i(6, 8)) and grid.is_platform(Vector2i(6, 7)),
		"midline fixture builds 1F midline platforms left and right of the ladder")
	_check(ctl._try_build_platform(Vector2i(4, 6)) and grid.is_platform(Vector2i(4, 5))
		and ctl._try_build_platform(Vector2i(6, 6)) and grid.is_platform(Vector2i(6, 5)),
		"midline fixture builds 2F midline platforms left and right of the ladder")
	var mid1 := Vector2i(4, 7)
	var upper1 := Vector2i(4, 6)
	_check(grid.is_platform(mid1), "1F midline platform exists")
	_check(ops.has_floor_below(upper1), "2F solid floor remains above the 1F midline platform")
	_check(grid.ladders.has(Vector2i(5, 7)), "1F ladder exists at midline height")
	_check(CrewNavigator.is_walkable_support(grid, ops, mid1) and CrewNavigator.can_stand(grid, ops, mid1),
		"1F midline platform under solid 2F floor provides valid foot support")
	var mid2 := Vector2i(4, 5)
	var upper2 := Vector2i(4, 4)
	_check(grid.is_platform(mid2), "2F midline platform exists")
	_check(ops.has_floor_below(upper2), "3F solid floor remains above the 2F midline platform")
	_check(grid.ladders.has(Vector2i(5, 5)), "2F ladder exists at midline height")
	_check(CrewNavigator.is_walkable_support(grid, ops, mid2) and CrewNavigator.can_stand(grid, ops, mid2),
		"2F midline platform under solid 3F floor provides valid foot support")
	player.set_day_controllable(true)
	_check_midline_exit_height(player, Vector2i(5, 7), Vector2i(4, 7), KEY_A)
	_check_midline_exit_height(player, Vector2i(5, 7), Vector2i(6, 7), KEY_D)
	_check_midline_exit_height(player, Vector2i(5, 5), Vector2i(4, 5), KEY_A)
	_check_midline_exit_after_climb(player, Vector2i(5, 8), -1, KEY_A, Vector2i(4, 7))
	_check_midline_exit_after_climb(player, Vector2i(5, 8), -1, KEY_D, Vector2i(6, 7))
	_check_midline_exit_after_climb(player, Vector2i(5, 4), 1, KEY_A, Vector2i(4, 5))
	_check_midline_exit_after_climb(player, Vector2i(5, 4), 1, KEY_D, Vector2i(6, 5))


## 像素级验收：从梯井格横向离梯必须保持同一行高度，逐帧与停稳后均不越界、不坠落。
func _check_midline_exit_height(player: Player, start: Vector2i, target: Vector2i, code: Key) -> void:
	_place_player(player, start)
	var h: float = player.get_cell_size()
	var dt: float = 1.0 / 60.0
	var epsilon_px: float = 1.0
	var expected_feet_y: float = (float(start.y) + (1.0 + Player.BODY_RATIO.y) * 0.5) * h
	var min_y: float = expected_feet_y - epsilon_px
	var max_y: float = expected_feet_y + epsilon_px
	_check(absf(player.get_feet_center().y - expected_feet_y) <= epsilon_px,
		"Captain starts at the expected midline height")
	player._input(_key_event(code))
	_check(player.is_moving() and not player.is_falling(),
		"Horizontal ladder exit starts without falling")
	_check(player._target_cell == target,
		"Exit target must remain on the same midline row")
	var arrived := false
	for frame: int in range(120):
		player.advance(dt)
		var feet_y: float = player.get_feet_center().y
		_check(feet_y >= min_y and feet_y <= max_y,
			"Midline frame %d: feet Y %.3f outside [%.3f, %.3f]" % [frame, feet_y, min_y, max_y])
		_check(not player.is_falling(), "Midline frame %d: captain fell through platform" % frame)
		if player.get_grid_cell() == target and not player.is_moving():
			arrived = true
			break
	player._input(_key_event(code, false))
	_check(arrived, "Captain reaches adjacent midline platform at same height")
	for frame: int in range(60):
		player.advance(dt)
		_check(absf(player.get_feet_center().y - expected_feet_y) <= epsilon_px
			and player.get_grid_cell() == target
			and not player.is_falling()
			and not player.is_moving()
			and player.is_on_solid_cell(),
			"Captain remains stable on midline frame %d" % frame)


## 连续爬梯逼近夹层高度（误差 <=0.05H）时立即按 A/D，全程禁止坠入下层，最终稳定在夹层顶面。
func _check_midline_exit_after_climb(
	player: Player, start: Vector2i, climb_dir: int, code: Key, target: Vector2i
) -> void:
	_place_player(player, start)
	player.set_climb_hold(climb_dir)
	var h: float = player.get_cell_size()
	var dt: float = 1.0 / 60.0
	var expected_feet_y: float = (float(target.y) + (1.0 + Player.BODY_RATIO.y) * 0.5) * h
	var transition_tol: float = 0.05 * h + 1.0
	var stable_tol: float = 1.0
	var frames: int = 0
	while frames < 240:
		player.advance(dt)
		frames += 1
		var row_f: float = player._current_row_float()
		if climb_dir < 0 and row_f <= float(target.y) + 0.04 and player.get_grid_cell() == start:
			break
		if climb_dir > 0 and row_f >= float(target.y) - 0.04 and player.get_grid_cell() == start:
			break
	player.set_climb_hold(0)
	_check(player.get_grid_cell() == start and player.is_moving() and not player.is_falling(),
		"climb approach captured while still moving toward the midline ladder height")
	player._input(_key_event(code))
	_check(player._target_cell == target and not player.is_falling(),
		"climbing sideways exit targets the same-row midline platform")
	var arrived := false
	for frame: int in range(120):
		player.advance(dt)
		var feet_y: float = player.get_feet_center().y
		_check(feet_y >= expected_feet_y - transition_tol and feet_y <= expected_feet_y + transition_tol,
			"Climb exit frame %d: feet Y %.3f outside transition bounds" % [frame, feet_y])
		_check(not player.is_falling(),
			"Climb exit frame %d: captain fell instead of holding midline" % frame)
		if player.get_grid_cell() == target and not player.is_moving():
			arrived = true
			break
	player._input(_key_event(code, false))
	_check(arrived, "Climb exit reaches adjacent midline platform")
	for frame: int in range(60):
		player.advance(dt)
		_check(absf(player.get_feet_center().y - expected_feet_y) <= stable_tol
			and player.get_grid_cell() == target
			and not player.is_falling()
			and not player.is_moving()
			and player.is_on_solid_cell(),
			"Captain remains stable after climb exit on midline frame %d" % frame)


## 平台规则统一：仅 1F + 露天屋顶时可站、远离梯井 2 格以上的连续中线平台可横走。
func _test_open_roof_and_far_midline_platform_support() -> void:
	var g: Node = _spawn_game("normal", 5154)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var player: Player = g._player
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	_check(not grid.has_cabin(Vector2i(4, 6)) and not grid.has_cabin(Vector2i(6, 6))
		and not grid.has_cabin(Vector2i(7, 6))
		and ops.is_roof_cell(Vector2i(4, 6)) and ops.is_roof_cell(Vector2i(6, 6)),
		"open-roof fixture has only 1F cabins with exposed roof above")
	_check(ctl._try_build_ladder(Vector2i(5, 8)) and grid.ladders.has(Vector2i(5, 7)),
		"open-roof fixture builds 1F ladder at midline height")
	if not grid.has_cabin(Vector2i(7, 8)):
		ctl._try_expand_deck(Vector2i(8, 8))
	_check(grid.has_cabin(Vector2i(7, 8)), "open-roof fixture has 1F far-right column")
	_check(ctl._try_build_platform(Vector2i(4, 8)) and grid.is_platform(Vector2i(4, 7))
		and ctl._try_build_platform(Vector2i(6, 8)) and grid.is_platform(Vector2i(6, 7))
		and ctl._try_build_platform(Vector2i(7, 8)) and grid.is_platform(Vector2i(7, 7)),
		"open-roof fixture builds midline platforms near and far from the ladder")
	_check(CrewNavigator.is_walkable_support(grid, ops, Vector2i(4, 7))
		and CrewNavigator.is_walkable_support(grid, ops, Vector2i(6, 7))
		and CrewNavigator.is_walkable_support(grid, ops, Vector2i(7, 7)),
		"midline platforms under open roof are all valid walkable supports")
	player.set_day_controllable(true)
	_check_midline_exit_height(player, Vector2i(5, 7), Vector2i(4, 7), KEY_A)
	_check_midline_exit_height(player, Vector2i(5, 7), Vector2i(6, 7), KEY_D)
	# 连续横向走过远离梯井 2 格（x=7，距梯井 x=5 两格）的中线平台。
	_place_player(player, Vector2i(5, 7))
	var far_ok: bool = _hold_horizontal_until(player, KEY_D, Vector2i(7, 7), 400)
	var dt: float = 1.0 / 60.0
	for _i: int in 60:
		player.advance(dt)
	var h: float = player.get_cell_size()
	var expected_feet_y: float = (float(7) + (1.0 + Player.BODY_RATIO.y) * 0.5) * h
	_check(far_ok and player.get_grid_cell() == Vector2i(7, 7)
		and not player.is_falling() and not player.is_moving() and player.is_on_solid_cell()
		and absf(player.get_feet_center().y - expected_feet_y) <= 1.0,
		"continuous horizontal walk two cells away from ladder stays stable on midline platform")


func _test_roof_and_external_mounts() -> void:
	var g: Node = _spawn_game("normal", 3141)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var cell_size: float = float(grid.cell_size)
	g._view.hull_tiers.unlocked_tier_index = 2
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	_check(ops.is_roof_cell(Vector2i(4, 6)) and ops.is_roof_cell(Vector2i(7, 6)),
		"topmost closed cabins expose a walkable roof surface above their ceiling row")
	_check(CrewNavigator.can_stand(grid, ops, Vector2i(4, 6)), "roof surface is standable")
	_check(not CrewNavigator.is_reachable(grid, ops, Vector2i(5, 8), Vector2i(4, 6)),
		"roof is unreachable before a top-edge ladder exists")
	_check(ctl._try_build_ladder(Vector2i(4, 7)), "top-edge ladder built to the roof")
	_check(CrewNavigator.is_reachable(grid, ops, Vector2i(5, 8), Vector2i(4, 6)),
		"top-edge ladder unlocks the roof deck")
	_check(not CrewNavigator.can_stand(grid, ops, Vector2i(8, 6)),
		"roof horizontal bounds stop at the hull edge")
	var compartments_before: int = flood.get_compartment_count()
	var mast: BlockDefinition = ctl.definition_for(MAST)
	_check(mast != null and mast.weight_class == "light" and mast.allows_zone("roof") and mast.allows_zone("cantilever"),
		"lightning vane card uses light weight class consistent with roof/cantilever zones")
	_check(mast != null and mast.placement_zone == ["roof", "cantilever"], "lightning vane placement_zone parsed")
	_check(mast != null and FurnitureSpace.check(grid, ops, Vector2i(4, 6), mast) == BuildController.OK,
		"lightning vane fits on open roof deck after weight_class=light")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(MAST)
	_check(not ctl.place_at(Vector2i(5, 8)) and g.feedback.error.text.contains("顶部露天")
		and g.feedback.error.text.contains("外部挑台") and not g.feedback.error.text.contains("舷侧外挂槽")
		and not g.feedback.error.text.contains("室内"),
		"roof-only facility rejected indoors with dynamic placement-zone message")
	_check(ctl.place_at(Vector2i(4, 6)), "roof facility can be built on the roof deck")
	_check(flood.get_compartment_count() == compartments_before and flood.get_compartment_at(Vector2i(4, 6)) == null,
		"roof facilities never enter the indoor compartment BFS")
	# 外挂槽随 Q 扩建自动外移，且完全避开左右圆舷窗绘制 Rect。
	var pontoon: BlockDefinition = ctl.definition_for(PONTOON)
	_check(pontoon != null and pontoon.placement_zone == ["external_mount"], "pontoon placement_zone is external_mount")
	_check(ops.is_external_mount_cell(Vector2i(2, 7)) and ops.is_external_mount_cell(Vector2i(9, 7)),
		"external mount slots hug the outside of both portholes")
	_check(not ops.is_external_mount_cell(Vector2i(3, 7)) and not ops.is_external_mount_cell(Vector2i(8, 7)),
		"porthole cells themselves are no longer external mount slots")
	var portholes: Array[Rect2] = ops.get_porthole_draw_rects()
	var zero_overlap: bool = not portholes.is_empty()
	for slot: Vector2i in ops.get_external_mount_slots():
		var slot_rect: Rect2 = grid.cell_to_world_rect(slot)
		for hole: Rect2 in portholes:
			if slot_rect.intersects(hole):
				zero_overlap = false
	_check(zero_overlap, "external mount slot rects have zero overlap with porthole draw rects")
	var buoyancy_before: float = ops.physics.total_buoyancy
	ctl.select_block(PONTOON)
	_check(ctl.place_at(Vector2i(2, 7)) and grid.is_occupied(Vector2i(2, 7)),
		"outrigger pontoon mounts on an external hull-side slot")
	_check(not grid.is_occupied(Vector2i(3, 7)) and grid.get_cell_type(Vector2i(3, 7)) == GridModel.CellType.WINDOW,
		"both round porthole glass cells stay occupied-free and visible after mounting pontoon")
	var mounted_rect: Rect2 = Rect2(
		Vector2(2.0 * cell_size, 7.0 * cell_size), Vector2(cell_size, cell_size))
	var glass_visible: bool = true
	for hole: Rect2 in portholes:
		if mounted_rect.intersects(hole):
			glass_visible = false
	_check(glass_visible, "mounted pontoon rect does not cover any porthole draw rect")
	_check(ops.physics.total_buoyancy > buoyancy_before, "external pontoon keeps its buoyancy bonus")
	var mount_occ: GridModel.Occupant = grid.get_occupant_at(Vector2i(2, 7))
	var mount_id: int = mount_occ.id if mount_occ != null else 0
	_check(ctl._try_expand_deck(Vector2i(3, 8)), "Q expansion succeeds with an external mount attached")
	_check(grid.get_occupant_id_at(Vector2i(1, 7)) == mount_id and not grid.is_occupied(Vector2i(2, 7)),
		"external mount auto-shifts outward to the new hull-side slot after Q expansion")
	_check(ops.is_external_mount_cell(Vector2i(1, 7)) and ops.is_external_mount_cell(Vector2i(9, 7)),
		"external mount slot follows the expanded hull and new porthole position")
	var visual: Node2D = g._view._visuals.get(mount_id) as Node2D
	_check(visual != null and visual.position.is_equal_approx(Vector2(1, 7) * float(grid.cell_size)),
		"relocated external mount visual follows the new slot")
	# 扩建后新圆舷窗格 (2,7) 不得再被外挂槽/浮筒覆盖。
	_check(grid.get_cell_type(Vector2i(2, 7)) == GridModel.CellType.WINDOW and not grid.is_occupied(Vector2i(2, 7)),
		"expanded left porthole cell stays clear and visible")
	_check(not ctl._try_build_upper_deck(Vector2i(4, 6)) or not grid.is_occupied(Vector2i(4, 6)),
		"roof mast blocks covering the roof cell with a new deck")


# —— 第 4.5B 棒（一）：合法空槽高亮 + 动态拦截文案 ——

func _test_exterior_slot_highlight_and_zone_text() -> void:
	var g: Node = _spawn_game("normal", 5150)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	g._view.hull_tiers.unlocked_tier_index = 2
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	var highlight: Node2D = g._exterior_slots as Node2D
	_check(highlight != null and highlight.is_inside_tree(), "exterior slot highlight overlay is mounted")
	_check(g.get_exterior_slot_highlight_cells().is_empty() and not bool(highlight.call("is_highlight_active")),
		"no exterior slot highlight before a zone card is selected")
	# 选中外挂槽卡带：高亮全部合法空槽。
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(PONTOON)
	var pontoon_slots: Array[Vector2i] = g.get_exterior_slot_highlight_cells()
	var expected_pontoon: Array[Vector2i] = ops.get_external_mount_slots()
	_check(pontoon_slots.size() == expected_pontoon.size() and pontoon_slots.has(Vector2i(2, 7))
		and pontoon_slots.has(Vector2i(9, 7)) and bool(highlight.call("is_highlight_active")),
		"holding external-mount card highlights all legal empty external slots")
	_check(highlight.visible and highlight.z_index == Z_LAYER.UI_PREVIEW,
		"blueprint slot highlight is visible above the deck")
	_check(not pontoon_slots.has(Vector2i(3, 7)) and not pontoon_slots.has(Vector2i(8, 7)),
		"porthole cells are not highlighted as legal mount slots")
	# 选中 roof / cantilever 卡带：高亮屋顶合法空槽。
	ctl.select_block(MAST)
	var roof_highlight: Array[Vector2i] = g.get_exterior_slot_highlight_cells()
	var expected_roof: Array[Vector2i] = ops.get_roof_cells()
	_check(roof_highlight == expected_roof and roof_highlight.size() == 4 and bool(highlight.call("is_highlight_active")),
		"holding roof-zone card highlights every legal empty roof cell")
	# 室内卡带不高亮室外槽。
	ctl.select_block(CRATE)
	_check(g.get_exterior_slot_highlight_cells().is_empty() and not bool(highlight.call("is_highlight_active")),
		"indoor card clears exterior slot highlights")
	# 放置后占用槽位从高亮中剔除。
	ctl.select_block(PONTOON)
	_check(ctl.place_at(Vector2i(2, 7)), "pontoon placed on left external slot for highlight refresh")
	var after_place: Array[Vector2i] = g.get_exterior_slot_highlight_cells()
	_check(after_place.size() == 1 and after_place.has(Vector2i(9, 7)) and not after_place.has(Vector2i(2, 7)),
		"placed external slot is removed from the highlight while empty slots remain highlighted")
	# 动态精准拦截文案：按当前卡带 placement_zone 生成。
	_check(FurnitureSpace.wrong_zone_text(ctl.definition_for(PONTOON)) == "该设施仅限：舷侧外挂槽",
		"external mount wrong-zone text names only its own zone")
	_check(FurnitureSpace.wrong_zone_text(ctl.definition_for(MAST)) == "该设施仅限：顶部露天 / 外部挑台",
		"roof/cantilever wrong-zone text lists only its configured zones")
	ctl.select_block(PONTOON)
	var rejected_ok: bool = not ctl.place_at(Vector2i(5, 8))
	_check(rejected_ok and g.feedback.error.text == "该设施仅限：舷侧外挂槽"
		and g._hud._hint_text == "无法放置：该设施仅限：舷侧外挂槽"
		and not g.feedback.error.text.contains("室内") and not g.feedback.error.text.contains("外部挑台"),
		"external-mount rejection text dynamically matches the held card placement_zone")
	ctl.select_block(MAST)
	_check(not ctl.place_at(Vector2i(6, 8)) and g.feedback.error.text.contains("顶部露天")
		and g.feedback.error.text.contains("外部挑台") and not g.feedback.error.text.contains("舷侧外挂槽"),
		"roof-zone rejection text dynamically matches the held card placement_zone")


func _test_cantilever() -> void:
	var g: Node = _spawn_game("normal", 2718)
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	g._view.hull_tiers.unlocked_tier_index = 2
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	var compartment_before: int = 0
	var cells_before: int = 0
	_check(ops.get_max_cantilever_cells() == 2, "cantilever max length comes from ship_physics_config")
	# 1 楼（floor == 0）两侧一律禁止挑台。
	_check(ops.check_build_cantilever(Vector2i(3, 8)) != M2DeckOps.OK
		and ops.check_build_cantilever(Vector2i(8, 8)) != M2DeckOps.OK
		and not ctl._try_build_cantilever(Vector2i(3, 8)) and not ctl._try_build_cantilever(Vector2i(8, 8)),
		"cantilever is rejected on both 1F sides (floor == 0)")
	# 二楼及以上：先建 2F。
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 6)), "cantilever fixture builds 2F column %d" % x)
	compartment_before = flood.get_compartment_count()
	for room: FloodSystem.Compartment in flood.get_compartments():
		cells_before += room.cells.size()
	# 屋顶栏杆正上方 / 未建 3F 的屋顶层不可挑台。
	_check(ops.check_build_cantilever(Vector2i(3, 4)) != M2DeckOps.OK
		and ops.check_build_cantilever(Vector2i(4, 4)) != M2DeckOps.OK,
		"cantilever is rejected above roof cells (roof railing level)")
	# 2 楼最外侧船舱墙向外挑至真正悬空空域（v0.4 禁止套娃：单侧最多悬挑 1 格）。
	_check(ops.check_build_cantilever(Vector2i(3, 6)) == M2DeckOps.OK, "2F left-side cantilever starts on truly open air")
	_check(ctl._try_build_cantilever(Vector2i(3, 6)) and grid.is_cantilever(Vector2i(3, 6)),
		"first 2F cantilever cell builds")
	_check(ops.check_build_cantilever(Vector2i(2, 6)) == M2DeckOps.ERR_CANTILEVER_LIMIT
		and not ctl._try_build_cantilever(Vector2i(2, 6)),
		"second contiguous 2F cantilever cell is rejected (no cantilever chaining in v0.4)")
	_check(ctl._try_build_cantilever(Vector2i(8, 6)), "2F right-side cantilever also builds over open air")
	_check(flood.get_compartment_at(Vector2i(3, 6)) == null
		and flood.get_compartment_count() == compartment_before and cells_before > 0,
		"cantilever cells never enter indoor compartment BFS")
	_check(CrewNavigator.can_stand(grid, ops, Vector2i(3, 6))
		and CrewNavigator.is_reachable(grid, ops, Vector2i(4, 6), Vector2i(3, 6)),
		"crew can walk out onto the 2F cantilever from the outer cabin")
	_check(g._player._speed_multiplier(Vector2i(3, 6)) == 1.0,
		"player keeps full walking speed on cantilever cells")
	g._crew.unlock_all_slots()
	_check(g._crew.recruit_companion(&"nitori"), "cantilever fixture companion recruited")
	var cantilever_comp: CrewSystem.CompanionState = g._crew.get_companion(&"nitori")
	var cantilever_floor_speed: float = float(g._crew.call("_compute_move_speed", cantilever_comp, Vector2i(4, 6)))
	var cantilever_speed: float = float(g._crew.call("_compute_move_speed", cantilever_comp, Vector2i(3, 6)))
	_check(is_equal_approx(cantilever_speed, cantilever_floor_speed),
		"companions keep full walking speed on cantilever cells")
	# 避雷风向桅（light）可正常建于挑台。
	var mast: BlockDefinition = ctl.definition_for(MAST)
	_check(mast != null and mast.weight_class == "light"
		and FurnitureSpace.check(grid, ops, Vector2i(3, 6), mast) == BuildController.OK,
		"lightning vane mast fits on an external cantilever cell")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(MAST)
	_check(ctl.place_at(Vector2i(3, 6)) and grid.is_occupied(Vector2i(3, 6)),
		"lightning vane mast actually builds on cantilever")
	_check(ctl.remove_at(Vector2i(3, 6)) and not grid.is_occupied(Vector2i(3, 6)),
		"lightning vane mast removes cleanly from cantilever")
	# 仅在 light 1×1 且 placement_zone 含 cantilever 时允许放置家具。
	var lamp := BlockCatalog._parse({
		"id": "fixture_cantilever_lamp", "display_name": "测试挑台灯", "size": [1, 1],
		"passable": true, "blocks_water": false, "weight_class": "light",
		"placement_zone": ["cantilever"], "cost": 1,
	})
	var heavy := BlockCatalog._parse({
		"id": "fixture_cantilever_heavy", "display_name": "测试挑台重物", "size": [1, 1],
		"passable": true, "blocks_water": false, "weight_class": "heavy",
		"placement_zone": ["cantilever"], "cost": 1,
	})
	var indoor := BlockCatalog._parse({
		"id": "fixture_cantilever_indoor", "display_name": "测试室内灯", "size": [1, 1],
		"passable": true, "blocks_water": false, "weight_class": "light", "cost": 1,
	})
	_check(lamp != null and heavy != null and indoor != null, "fixture cantilever cards parse")
	_check(FurnitureSpace.check(grid, ops, Vector2i(3, 6), lamp) == BuildController.OK,
		"light 1x1 cantilever-zone facility fits")
	_check(FurnitureSpace.check(grid, ops, Vector2i(3, 6), heavy) == &"cantilever_capacity",
		"heavy facility is rejected on cantilever")
	_check(FurnitureSpace.check(grid, ops, Vector2i(3, 6), indoor) == &"wrong_zone",
		"indoor-only facility is rejected on cantilever")
	# 安全拆除：拆除挑台并退还部分成本。
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	var scrap_before: int = g._economy.get_scrap()
	_check(ctl._try_remove_m2(Vector2i(3, 6)), "outermost cantilever cell removes successfully")
	_check(g._economy.get_scrap() > scrap_before, "cantilever removal refunds part of its cost")
	_check(not grid.is_cantilever(Vector2i(3, 6)), "all left 2F cantilever cells removed")
	# 家具放置与 X 统一拆除（用虚构卡，零 ID 硬编码）。
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl._catalog[lamp.id] = lamp
	g._flood._catalog[lamp.id] = lamp
	grid.block_rules[lamp.id] = lamp
	ctl.register_block_meta({"id": String(lamp.id), "cost": 1, "display_name": lamp.display_name})
	ctl.select_block(lamp.id)
	_check(ctl._try_build_cantilever(Vector2i(3, 6)), "cantilever rebuilt for furniture fixture")
	_check(ctl.place_at(Vector2i(3, 6)) and grid.is_occupied(Vector2i(3, 6)),
		"light cantilever fixture can be placed through the controller")
	_check(ctl.remove_at(Vector2i(3, 6)) and not grid.is_occupied(Vector2i(3, 6)),
		"furniture on cantilever can be removed safely")

	# 低层屋顶正上方拦截：2F 仅盖 4~5 列时，1F 第 6 列屋顶正上方 (6,6) 禁止挑台。
	var g2: Node = _new_game(&"", 2719)
	var grid2: GridModel = g2._grid
	var ops2: M2DeckOps = g2._ops
	var ctl2: BuildController = g2._controller
	g2._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	_check(ctl2._try_build_upper_deck(Vector2i(4, 6)) and ctl2._try_build_upper_deck(Vector2i(5, 6)),
		"low-roof fixture builds 2F columns 4-5 only")
	_check(ops2.check_build_cantilever(Vector2i(6, 6)) != M2DeckOps.OK
		and not ctl2._try_build_cantilever(Vector2i(6, 6)),
		"cantilever directly above a lower-deck roof/cabin is rejected")
	_check(ops2.check_build_cantilever(Vector2i(3, 6)) == M2DeckOps.OK
		and ctl2._try_build_cantilever(Vector2i(3, 6)),
		"2F cantilever over truly empty outside air still builds")
	# 3F 屋檐/屋顶正上方不可挑台，但 3F 外墙外空域可挑台。
	for x: int in [4, 5]:
		_check(ops2.apply_build_upper_deck(2, x), "low-roof fixture builds 3F column %d" % x)
	_check(ops2.check_build_cantilever(Vector2i(3, 2)) != M2DeckOps.OK,
		"cantilever above the top roof railing level is rejected")
	_check(ops2.check_build_cantilever(Vector2i(3, 4)) == M2DeckOps.OK,
		"3F outer wall over empty outside air may build a cantilever")
	g2.free()


func _test_baton9c_cantilever_hotfix_and_bridge() -> void:
	# 1) 2F 偏右、左侧露 1F 屋顶的错位船型下，v0.4 禁止在 1F 屋顶上方叠建挑台，右侧单格挑台后第 2 格返回 ERR_CANTILEVER_LIMIT。
	var g1: Node = _new_game(&"", 9011)
	var ops1: M2DeckOps = g1._ops
	g1._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	# 1F 默认 4..7；2F 仅建 6..7，导致 (4,6) 与 (5,6) 露出 1F 屋顶。
	_check(ops1.apply_build_upper_deck(1, 6) and ops1.apply_build_upper_deck(1, 7),
		"9C offset fixture builds 2F columns 6-7 only")
	_check(ops1.check_build_cantilever(Vector2i(5, 6)) == M2DeckOps.ERR_CANTILEVER_ABOVE_CABIN,
		"9C offset fixture blocks cantilever above exposed 1F cabin roof")
	_check(ops1.check_build_cantilever(Vector2i(8, 6)) == M2DeckOps.OK
		and ops1.apply_build_cantilever(Vector2i(8, 6)),
		"9C offset fixture allows 1st right cantilever off 2F outer wall")
	_check(ops1.check_build_cantilever(Vector2i(9, 6)) == M2DeckOps.ERR_CANTILEVER_LIMIT,
		"9C offset fixture rejects 2nd chained cantilever with ERR_CANTILEVER_LIMIT")
	g1.free()

	# 2) 双塔简支廊桥：间距 1 格与 2 格可建、间距 3 格被拒、禁放家具、禁加盖、可寻路、可正常拆除。
	var g2: Node = _new_game(&"", 9012)
	var grid2: GridModel = g2._grid
	var ops2: M2DeckOps = g2._ops
	var ctl2: BuildController = g2._controller
	g2._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	var lamp := BlockDefinition.new()
	lamp.id = &"test_bridge_lamp_9c"
	lamp.display_name = "Test Bridge Lamp"
	lamp.size = Vector2i.ONE
	lamp.weight_class = "light"
	lamp.placement_zone = ["cantilever"]
	# 扩建 1F 到 4..10。
	for x: int in [8, 9, 10]:
		_check(ops2.apply_expand_deck(0, x), "9C bridge fixture expands 1F col %d" % x)
	# 双塔 1 格间距：2F/3F 建 4-5 与 7。
	for x: int in [4, 5, 7]:
		_check(ops2.apply_build_upper_deck(1, x) and ops2.apply_build_upper_deck(2, x),
			"9C 1-gap fixture builds 2F/3F col %d" % x)
	_check(ops2.check_build_cantilever(Vector2i(6, 4)) == M2DeckOps.OK
		and ops2.apply_build_cantilever(Vector2i(6, 4)),
		"9C 1-cell bridge builds between two towers")
	_check(ops2.is_cantilever_bridge(Vector2i(6, 4)),
		"9C 1-cell bridge is recognized by is_cantilever_bridge")
	_check(FurnitureSpace.check(grid2, ops2, Vector2i(6, 4), lamp) == &"cantilever_bridge",
		"9C 1-cell bridge rejects cantilever furniture placement")
	_check(ops2.check_build_upper_deck(2, 6) == M2DeckOps.OK,
		"9C 1-cell empty bridge permits building upper deck (auto-reclaims bridge in v0.4)")
	var path1: Array[Vector2i] = CrewNavigator.find_path(grid2, ops2, Vector2i(5, 4), Vector2i(7, 4))
	_check(not path1.is_empty() and path1.has(Vector2i(6, 4)),
		"9C crew navigator walks across 1-cell bridge between towers")
	var ext2: Node2D = g2._view.get_node_or_null("ExteriorDeckView") as Node2D
	if ext2 != null and ext2.has_method("get_cantilever_segments"):
		var segs: Array = ext2.call("get_cantilever_segments")
		var found_bridge := false
		for seg: Dictionary in segs:
			if int(seg.get("row", -99)) == 4 and int(seg.get("min_x", -99)) == 6:
				found_bridge = bool(seg.get("is_bridge", false)) and bool(seg.get("brace_clipped", false))
		_check(found_bridge, "9C 1-cell bridge renders as horizontal walkway without diagonal brace")
	_check(ops2.cantilever_removal_info(Vector2i(6, 4)).reason == M2DeckOps.OK
		and ops2.remove_cantilever(Vector2i(6, 4)),
		"9C 1-cell bridge removes cleanly without chain lock")
	g2.free()

	# 3) 2 格间距廊桥：可建、任意一格可先拆不卡锁、禁放家具。
	var g3: Node = _new_game(&"", 9013)
	var grid3: GridModel = g3._grid
	var ops3: M2DeckOps = g3._ops
	g3._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	for x: int in [8, 9, 10]:
		_check(ops3.apply_expand_deck(0, x), "9C 2-gap fixture expands 1F col %d" % x)
	for x: int in [4, 5, 8, 9]:
		_check(ops3.apply_build_upper_deck(1, x) and ops3.apply_build_upper_deck(2, x),
			"9C 2-gap fixture builds 2F/3F col %d" % x)
	_check(ops3.check_build_cantilever(Vector2i(6, 4)) == M2DeckOps.OK
		and ops3.apply_build_cantilever(Vector2i(6, 4)),
		"9C 2-cell bridge builds first cell")
	_check(ops3.check_build_cantilever(Vector2i(7, 4)) == M2DeckOps.OK
		and ops3.apply_build_cantilever(Vector2i(7, 4)),
		"9C 2-cell bridge builds second cell")
	_check(ops3.is_cantilever_bridge(Vector2i(6, 4)) and ops3.is_cantilever_bridge(Vector2i(7, 4)),
		"9C 2-cell bridge cells recognized by is_cantilever_bridge")
	_check(FurnitureSpace.check(grid3, ops3, Vector2i(6, 4), lamp) == &"cantilever_bridge"
		and FurnitureSpace.check(grid3, ops3, Vector2i(7, 4), lamp) == &"cantilever_bridge",
		"9C 2-cell bridge rejects furniture on both cells")
	var path2: Array[Vector2i] = CrewNavigator.find_path(grid3, ops3, Vector2i(5, 4), Vector2i(8, 4))
	_check(not path2.is_empty() and path2.has(Vector2i(6, 4)) and path2.has(Vector2i(7, 4)),
		"9C crew navigator walks across 2-cell bridge between towers")
	_check(ops3.cantilever_removal_info(Vector2i(6, 4)).reason == M2DeckOps.OK
		and ops3.remove_cantilever(Vector2i(6, 4)),
		"9C 2-cell bridge first cell removes without ERR_CANTILEVER_CHAIN")
	_check(ops3.cantilever_removal_info(Vector2i(7, 4)).reason == M2DeckOps.OK
		and ops3.remove_cantilever(Vector2i(7, 4)),
		"9C 2-cell bridge second cell removes cleanly")
	g3.free()

	# 4) 3 格间距空档：超跨度且下方有低层船舱时必须被拒。
	var g4: Node = _new_game(&"", 9014)
	var ops4: M2DeckOps = g4._ops
	g4._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	for x: int in [8, 9, 10]:
		_check(ops4.apply_expand_deck(0, x), "9C 3-gap fixture expands 1F col %d" % x)
	for x: int in [4, 5, 9, 10]:
		_check(ops4.apply_build_upper_deck(1, x) and ops4.apply_build_upper_deck(2, x),
			"9C 3-gap fixture builds 2F/3F col %d" % x)
	_check(ops4.check_build_cantilever(Vector2i(6, 4)) != M2DeckOps.OK,
		"9C 3-cell gap rejects bridge construction")
	_check(ops4.check_build_cantilever(Vector2i(8, 4)) != M2DeckOps.OK,
		"9C 3-cell gap rejects bridge construction from right tower")
	g4.free()


# —— 第 4.5B 棒（二）：3 处视觉细节抛光 ——

func _test_exterior_visual_polish() -> void:
	var g: Node = _spawn_game("normal", 6161)
	var grid: GridModel = g._grid
	var ctl: BuildController = g._controller
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	var ext: Node2D = g._view.get_node_or_null("ExteriorDeckView") as Node2D
	_check(ext != null and ext.has_method("get_roof_railing_runs"), "exterior deck view exposes roof runs")
	var runs: Array = ext.call("get_roof_railing_runs") if ext != null else []
	_check(runs.size() == 1, "contiguous 1F roof columns merge into a single roof run")
	if runs.size() == 1:
		var run: Dictionary = runs[0] as Dictionary
		var cs: float = float(grid.cell_size)
		_check(int(run.start_x) == 4 and int(run.end_x) == 7 and int(run.cell_count) == 4,
			"roof run spans all contiguous roof cells 4..7")
		_check(is_equal_approx(float(run.post_foot_y), float(run.surface_y))
			and is_equal_approx(float(run.surface_y), 7.0 * cs),
			"roof railing post feet rest exactly on the roof top edge line")
		var posts: Array = run.post_xs as Array
		_check(posts.size() == 2 and is_equal_approx(float(posts[0]), 4.0 * cs + 4.0)
			and is_equal_approx(float(posts[1]), 8.0 * cs - 4.0),
			"only the two ends of the contiguous roof run carry posts")
		var span: Vector2 = run.rail_span as Vector2
		_check(span.y - span.x >= 3.0 * cs and float(run.rail_y) < float(run.surface_y),
			"handrail spans continuously across adjacent roof cells above the deck line")
		var plank: Rect2 = run.plank_rect as Rect2
		_check(is_equal_approx(plank.end.y, float(run.surface_y)) and plank.size.x >= 4.0 * cs - 2.5,
			"roof plank band is continuous and sits flush on the roof top edge line")
	# 非连续屋顶：2F 单列加盖把该列屋顶抬高，形成 3 段连续屋顶，各自仅两端立柱。
	_check(ctl._try_build_upper_deck(Vector2i(5, 6)), "visual fixture raises one column's roof")
	ext.call("_on_grid_changed")
	var split_runs: Array = ext.call("get_roof_railing_runs")
	_check(split_runs.size() == 3, "non-contiguous roof cells split into three contiguous runs (%d)" % split_runs.size())
	var ragged_ok: bool = split_runs.size() == 3
	for r_var: Variant in split_runs:
		var r: Dictionary = r_var as Dictionary
		var rp: Array = r.post_xs as Array
		if rp.size() != 2 or not is_equal_approx(float(r.post_foot_y), float(r.surface_y)):
			ragged_ok = false
		var rp_rect: Rect2 = r.plank_rect as Rect2
		if not is_equal_approx(rp_rect.end.y, float(r.surface_y)):
			ragged_ok = false
	_check(ragged_ok, "every roof run keeps two end posts grounded on its own roof top edge line")
	# 左船尾弧形木壳内侧压进主船舱最左外墙竖边框背后，消除透光竖缝。
	var hull: Node2D = g.hull
	g._view.refresh_cells()
	await get_tree().process_frame
	var pillar_entries: Array = g._view.call("get_wall_pillar_entries_at", Vector2i(4, 7))
	var left_pillar := Rect2()
	for entry_var: Variant in pillar_entries:
		var entry: Dictionary = entry_var as Dictionary
		if str(entry.get("kind", "")) == "exterior_left":
			var rect_value: Rect2 = entry.get("rect", Rect2())
			left_pillar = rect_value
			break
	var stern_raw: Variant = hull.call("get_hull_ornament_draw_rect", false)
	var bow_raw: Variant = hull.call("get_hull_ornament_draw_rect", true)
	var stern_rect: Rect2 = stern_raw
	var bow_rect: Rect2 = bow_raw
	_check(left_pillar.size.x > 0.0 and stern_rect.end.x > left_pillar.position.x
		and stern_rect.end.x <= left_pillar.end.x,
		"left stern shell tucks positively behind the 1F leftmost wall pillar (no sky slit)")
	_check(stern_rect.end.x - left_pillar.position.x >= 2.0,
		"stern inner edge tucks a few pixels into the pillar, not merely touching")
	var right_entries: Array = g._view.call("get_wall_pillar_entries_at", Vector2i(7, 7))
	var right_pillar := Rect2()
	for entry_var: Variant in right_entries:
		var entry: Dictionary = entry_var as Dictionary
		if str(entry.get("kind", "")) == "exterior_right":
			var rect_value: Rect2 = entry.get("rect", Rect2())
			right_pillar = rect_value
			break
	_check(right_pillar.size.x > 0.0 and bow_rect.position.x <= right_pillar.end.x + 0.001,
		"bow side stays equally tight against the right wall pillar")
	# Q 扩建后同样保持搭接。
	_check(ctl._try_expand_deck(Vector2i(3, 8)), "expand for hull tuck regression")
	await get_tree().process_frame
	var pillar_entries2: Array = g._view.call("get_wall_pillar_entries_at", Vector2i(3, 7))
	var left_pillar2 := Rect2()
	for entry_var: Variant in pillar_entries2:
		var entry: Dictionary = entry_var as Dictionary
		if str(entry.get("kind", "")) == "exterior_left":
			var rect_value: Rect2 = entry.get("rect", Rect2())
			left_pillar2 = rect_value
			break
	var stern_raw2: Variant = hull.call("get_hull_ornament_draw_rect", false)
	var stern_rect2: Rect2 = stern_raw2
	_check(left_pillar2.size.x > 0.0 and stern_rect2.end.x > left_pillar2.position.x
		and stern_rect2.end.x <= left_pillar2.end.x,
		"expanded hull keeps the stern shell tucked behind the new leftmost pillar")


# —— 第 9C 棒：高清栏杆 / 悬挑贴图合流 + 两段式宽船相机取景 ——

func _test_baton9c_hd_deck_art() -> void:
	var g: Node = _spawn_game("normal", 9611)
	var grid: GridModel = g._grid
	var ctl: BuildController = g._controller
	g._view.hull_tiers.unlocked_tier_index = 2
	g._view.hull_tiers.set_visual_tier("t2_wood")
	g._view.refresh_hull_tier(false, true)
	g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	var ext: Node2D = g._view.get_node_or_null("ExteriorDeckView") as Node2D
	_check(ext != null and ext.name == "ExteriorDeckView" and ext.get_parent() == g._view
		and ext.z_index == Z_LAYER.SEAM,
		"ExteriorDeckView keeps node name / GridView parent / SEAM z layer")
	_check(ext != null and ext.has_method("get_roof_railing_runs") and ext.has_method("get_cantilever_segments"),
		"ExteriorDeckView keeps roof contract and exposes merged cantilever segments")
	if ext == null:
		return
	_check(ext.get("_tex_railing_tile") != null and ext.get("_tex_railing_post") != null
		and ext.get("_tex_cantilever_1") != null and ext.get("_tex_cantilever_2") != null,
		"four exterior deck PNGs load from art_manifest exterior_deck block")
	var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
	var block: Dictionary = manifest.get("exterior_deck", {}) as Dictionary
	var paths_ok: bool = block.size() == 4
	for key: String in ["deck_railing_tile", "deck_railing_post", "cantilever_deck_1cell", "cantilever_deck_2cell"]:
		var p: String = str(block.get(key, ""))
		if not p.begins_with("res://assets/sprites/hull/") or not ResourceLoader.exists(p, "Texture2D"):
			paths_ok = false
	_check(paths_ok, "art_manifest exterior_deck registers all four hull sprite paths")
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 6)), "HD deck fixture builds 2F column %d" % x)
	_check(ctl._try_build_cantilever(Vector2i(3, 6)) and ctl._try_build_cantilever(Vector2i(8, 6)),
		"HD deck fixture builds left 1-cell and right 1-cell cantilevers")
	ext.call("_on_grid_changed")
	ext.queue_redraw()
	await get_tree().process_frame
	var segs: Array = ext.call("get_cantilever_segments")
	_check(segs.size() == 2, "left and right cantilever cells form two segments (%d)" % segs.size())
	if segs.size() == 2:
		var left_seg: Dictionary = segs[0] as Dictionary
		var right_seg: Dictionary = segs[1] as Dictionary
		var cs: float = float(grid.cell_size)
		_check(int(left_seg["length"]) == 1 and int(left_seg["dir"]) == -1
			and int(left_seg["min_x"]) == 3 and int(left_seg["max_x"]) == 3
			and is_equal_approx(float(left_seg["wall_edge_x"]), 4.0 * cs),
			"left 1-cell cantilever stays a dir=-1 segment with wall plate on mother wall edge")
		_check(int(right_seg["length"]) == 1 and int(right_seg["dir"]) == 1
			and int(right_seg["min_x"]) == 8 and int(right_seg["max_x"]) == 8
			and is_equal_approx(float(right_seg["wall_edge_x"]), 8.0 * cs),
			"right 1-cell cantilever stays a dir=+1 segment with wall plate on mother wall edge")
		_check(is_equal_approx(float(left_seg["board_bottom_y"]), 7.0 * cs)
			and is_equal_approx(float(right_seg["board_bottom_y"]), 7.0 * cs),
			"cantilever deck board bottom sits on the 2F floor line surface_y")
		var hull_bottom: float = float(grid.cell_y(0) + 1) * cs
		_check(bool(left_seg["brace_clipped"])
			and float(left_seg["brace_bottom_y"]) <= float(left_seg["surface_y"]) + 0.001,
			"2F brace is trimmed above the lower porthole cell when a WINDOW sits directly below")
		_check(float(left_seg["full_brace_bottom_y"]) <= hull_bottom
			and float(right_seg["full_brace_bottom_y"]) <= hull_bottom,
			"even untrimmed cantilever brace bottom stays above the hull bottom")
		var roof_runs: Array = ext.call("get_roof_railing_runs")
		_check(not roof_runs.is_empty(), "HD roof railing runs remain available after cantilever build")


func _test_baton9c_wide_hull_overview_framing() -> void:
	var cfg: Dictionary = CameraRig.CAMERA_CONFIG
	_check(is_equal_approx(float(cfg.get("ornament_overhang_left", -1.0)), 0.0)
		and is_equal_approx(float(cfg.get("ornament_overhang_right", -1.0)), 0.0)
		and is_equal_approx(float(cfg.get("viewport_edge_margin", -1.0)), 0.0),
		"CAMERA_CONFIG adds zero-default overhang keys without changing legacy defaults")
	# 768×640 初始 4 列船体（二阶木船外饰）：外挂包络 748 <= 可用宽 752，总览缩放仍严格 1.0。
	var g0: Node = _spawn_game("normal", 9401)
	g0._view.hull_tiers.unlocked_tier_index = 2
	g0._view.hull_tiers.set_visual_tier("t2_wood")
	g0._view.refresh_hull_tier(false, true)
	var cam0: CameraRig = g0._camera
	cam0.set_viewport_size_override(Vector2(768.0, 640.0))
	cam0.snap_to_target()
	var c0: Dictionary = cam0.get_config()
	var o_l: float = float(c0.get("ornament_overhang_left", 0.0))
	var o_r: float = float(c0.get("ornament_overhang_right", 0.0))
	_check(is_equal_approx(o_l, 171.0) and is_equal_approx(o_r, 193.0)
		and is_equal_approx(float(c0.get("viewport_edge_margin", 0.0)), 8.0),
		"hull ornament injects actual overhang (%.1f / %.1f) and 8px edge margin" % [o_l, o_r])
	_check(is_equal_approx(cam0.get_target_zoom(), 1.0) and cam0.zoom.x == 1.0,
		"768x640 initial 4-column hull overview zoom stays strictly 1.0")
	# 1280×720 宽船：14 / 15 / 16 列（含 2 舷窗）外挂完整入屏且缩放不低于 0.55。
	var vp := Vector2(1280.0, 720.0)
	for total_cols: int in [14, 15, 16]:
		var g: Node = _spawn_game("normal", 9400 + total_cols)
		var cam: CameraRig = g._camera
		var grid: GridModel = g._grid
		var ctl: BuildController = g._controller
		g._economy.add_scrap(20000, ScrapEconomy.REASON_EVENT)
		var deck_cols: int = total_cols - 2
		var expanded_ok: bool = true
		for x: int in range(8, 4 + deck_cols):
			if not ctl._try_expand_deck(Vector2i(x, 8)):
				expanded_ok = false
		_check(expanded_ok, "%d-column hull expands to %d 1F deck columns" % [total_cols, deck_cols])
		g.hull.call("refresh")
		cam.set_viewport_size_override(vp)
		cam.snap_to_target()
		var bounds: Rect2 = cam.compute_hull_world_bounds()
		_check(is_equal_approx(bounds.size.x, float(total_cols) * float(grid.cell_size)),
			"%d-column hull bounds width = %d px" % [total_cols, total_cols * grid.cell_size])
		var z: float = cam.get_target_zoom()
		_check(z >= 0.55 - 0.0001 and cam.zoom.x >= 0.55 - 0.0001,
			"%d-column hull overview zoom %.4f stays >= 0.55" % [total_cols, z])
		var overhang_raw: Variant = g.hull.call("get_ornament_overhang")
		var overhang: Vector2 = overhang_raw
		var expected_center_x: float = bounds.position.x + bounds.size.x * 0.5 + (overhang.y - overhang.x) * 0.5
		_check(is_equal_approx(cam.get_desired_position().x, expected_center_x),
			"%d-column hull centers decorated envelope (center.x = hull_center + (O_R-O_L)/2)" % total_cols)
		var stern_raw: Variant = g.hull.call("get_hull_ornament_draw_rect", false)
		var bow_raw: Variant = g.hull.call("get_hull_ornament_draw_rect", true)
		var stern_rect: Rect2 = stern_raw
		var bow_rect: Rect2 = bow_raw
		var stern_tl: Vector2 = cam.world_to_screen(stern_rect.position, vp)
		var stern_br: Vector2 = cam.world_to_screen(stern_rect.end, vp)
		var bow_tl: Vector2 = cam.world_to_screen(bow_rect.position, vp)
		var bow_br: Vector2 = cam.world_to_screen(bow_rect.end, vp)
		var stern_inside: bool = stern_tl.x >= -0.01 and stern_tl.y >= -0.01 \
			and stern_br.x <= vp.x + 0.01 and stern_br.y <= vp.y + 0.01
		var bow_inside: bool = bow_tl.x >= -0.01 and bow_tl.y >= -0.01 \
			and bow_br.x <= vp.x + 0.01 and bow_br.y <= vp.y + 0.01
		_check(stern_inside and bow_inside,
			"%d-column hull stern rudder & bow outer end fully inside 1280x720 viewport" % total_cols)
		_check(stern_tl.x >= 8.0 - 0.75 and bow_br.x <= vp.x - 8.0 + 0.75,
			"%d-column hull ornaments respect 8px viewport edge margin (%.2f / %.2f)" % [total_cols, stern_tl.x, bow_br.x])


func _test_sea_props_scale() -> void:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/sea_visual_config.json")
	var old_scales: Array[float] = [0.26, 0.37, 0.49, 0.65]
	var debris: Array = (cfg.get("ecology", {}) as Dictionary).get("debris", []) as Array
	_check(debris.size() == 4, "sea debris config keeps four wave lines")
	_check(ukiyoe_sea_backdrop_rules_valid(cfg), "scaled sea prop config still validates")
	for i: int in debris.size():
		var lane: Dictionary = debris[i] as Dictionary
		var new_scale: float = float(lane.get("scale", 0.0))
		var ratio: float = new_scale / old_scales[i]
		_check(new_scale > 0.0 and new_scale < old_scales[i], "wave line %d sea prop scale lowered" % (i + 1))
		_check(ratio >= 0.55 and ratio <= 0.68, "wave line %d sea prop scale ratio ~0.58-0.65x (%f)" % [i + 1, ratio])
	var g: Node = _spawn_game("normal", 6262)
	var props: Node2D = g.sea.props
	var lanes: Array = props.get("_lanes") as Array
	_check(lanes.size() == 4 and is_equal_approx(float((lanes[0] as Dictionary).scale), float((debris[0] as Dictionary).scale)),
		"live sea props use the lowered debris scales")
	g.sea.props.call("update_sea", Rect2(0, 0, 1280, 720), 0.0, 6262, Vector2(-1000, 2000), -INF)
	var any_prop: bool = false
	var bounded: bool = true
	for band: int in 4:
		for item: Dictionary in props.call("visible_props", band):
			any_prop = true
			if float(item.scale) > float((lanes[band] as Dictionary).scale) * 1.081:
				bounded = false
	_check(any_prop and bounded, "rendered sea props respect the reduced scale coefficients")


func ukiyoe_sea_backdrop_rules_valid(data: Dictionary) -> bool:
	return bool(preload("res://scenes/ukiyoe_sea_backdrop.gd").valid_rules(data))


func _test_placement_zone_schema_and_redlines() -> void:
	var default_card := BlockCatalog._parse({"id": "fixture_zone_default"})
	_check(default_card != null and default_card.placement_zone == ["indoor"] and not default_card.allows_platform_pass,
		"placement_zone defaults to indoor and allows_platform_pass defaults to false")
	_check(BlockCatalog._parse({"id": "fixture_zone_bad", "placement_zone": ["basement"]}) == null,
		"unknown placement_zone is rejected")
	var combo := BlockCatalog._parse({"id": "fixture_zone_combo", "placement_zone": ["roof", "cantilever"]})
	_check(combo != null and combo.placement_zone == ["roof", "cantilever"], "placement_zone supports combinations")
	var staging_hits: Array[String] = []
	for directory: String in ["res://core", "res://entities", "res://scenes"]:
		for path: String in _gd_files(directory):
			if FileAccess.get_file_as_string(path).contains("TouhouArk_ArtStaging"):
				staging_hits.append(path)
	_check(staging_hits.is_empty(), "runtime code never references the forbidden art staging directory")
	var water_source: String = FileAccess.get_file_as_string("res://scenes/cabin_water_fx.gd")
	_check(water_source.contains("_spawn_h_edge_pours") and water_source.contains("_downward_surface_y"),
		"accepted seam-pour water effects remain intact")


func _gd_files(directory: String) -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(directory)
	if dir == null:
		return result
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if file_name.begins_with("."):
			file_name = dir.get_next()
			continue
		var path: String = directory.path_join(file_name)
		if dir.current_is_dir():
			result.append_array(_gd_files(path))
		elif file_name.get_extension() == "gd":
			result.append(path)
		file_name = dir.get_next()
	dir.list_dir_end()
	return result