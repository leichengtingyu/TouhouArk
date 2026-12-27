extends Node
const Baseline = preload("res://tests/baseline_helper.gd")

const FloodSystemScript = preload("res://core/flood_system.gd")
const HazardManagerScript = preload("res://entities/hazards/hazard_manager.gd")
const VoyageScript = preload("res://core/voyage.gd")
const CrewSystemScript = preload("res://core/crew_system.gd")
const PlayerScript = preload("res://entities/player/player.gd")

var _failures: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("[BATON15 FAIL] %s" % msg)


func _ready() -> void:
	_test_no_midair_or_dry_upper_bail()
	_test_water_power_caps_and_hardware()
	_test_difficulty_curve_and_climax_jade()
	_test_event_cleanup_integrity()

	if _failures.is_empty():
		print("[BATON15 PASS] all balance/waterpower/bail/event checks passed.")
		get_tree().quit(0)
	else:
		print("[BATON15 FAIL] %d failures:" % _failures.size())
		for f: String in _failures:
			print("  - %s" % f)
		get_tree().quit(1)


func _build_two_deck_ship() -> Dictionary:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var grid: GridModel = GridModel.from_config(cfg)
	var ops := M2DeckOps.new()
	ops.setup(grid, cfg, true)
	ops.build_initial_world(cfg)
	var deck0: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var deck0_floor: int = deck0.floor_row
	# 在 Deck 0 上方建造 Deck 1（4 列宽），拆掉一格层间地板并建梯子使两层连通为同一分舱。
	var start_col: int = ops.get_built_columns(0)[0]
	for i: int in range(4):
		ops.apply_build_upper_deck(1, start_col + i)
	var deck1: M2DeckOps.DeckInfo = ops.get_decks()[1]
	var deck1_floor: int = deck1.floor_row
	var open_cell := Vector2i(start_col, deck1_floor)
	ops.toggle_floor(open_cell)
	ops.apply_build_ladder(Vector2i(start_col + 1, deck0_floor))
	var flood: FloodSystem = FloodSystemScript.new()
	flood.setup(grid, ops, cfg.get("flood", {}))
	return {
		"cfg": cfg,
		"grid": grid,
		"ops": ops,
		"flood": flood,
		"start_col": start_col,
		"deck0_floor": deck0_floor,
		"deck1_floor": deck1_floor,
		"open_cell": open_cell,
		"ladder_bottom": Vector2i(start_col + 1, deck0_floor),
		"ladder_head": Vector2i(start_col + 1, deck0_floor - 1),
		"dry_upper_cell": Vector2i(start_col + 2, deck1_floor),
		"bottom_floor_cell": Vector2i(start_col + 2, deck0_floor),
	}


func _test_no_midair_or_dry_upper_bail() -> void:
	var env := _build_two_deck_ship()
	var grid: GridModel = env.grid
	var ops: M2DeckOps = env.ops
	var flood: FloodSystem = env.flood
	var bottom_cell: Vector2i = env.bottom_floor_cell
	var upper_cell: Vector2i = env.dry_upper_cell
	var ladder_bottom: Vector2i = env.ladder_bottom
	var ladder_head: Vector2i = env.ladder_head
	var open_cell: Vector2i = env.open_cell

	# 1. 注入低水位（仅浸湿底舱 Deck 0，二层 Deck 1 干燥）。
	flood.add_cell_volume(bottom_cell, 1.5)
	var comp := flood.get_compartment_at(bottom_cell)
	_check(comp != null and comp.level > 0.0, "T1: compartment should be wet")
	_check(flood.get_compartment_at(upper_cell) == comp, "T1: deck 1 and deck 0 should share compartment via open floor")
	_check(flood.can_bail_at(bottom_cell), "T1: bottom wet floor should allow bailing")
	_check(flood.can_bail_at(ladder_bottom), "T1: ladder bottom standing on solid floor should allow bailing")
	_check(not flood.can_bail_at(ladder_head), "T1: mid-air ladder head cell must reject bailing")
	_check(not flood.can_bail_at(open_cell), "T1: open floor gap must reject bailing")
	_check(not flood.can_bail_at(upper_cell), "T1: dry upper floor must reject bailing")

	var lv_before: float = comp.level
	_check(not flood.manual_bail(upper_cell, 0.5), "T1: manual_bail on dry upper floor must return false")
	_check(not flood.crew_bail(upper_cell, 0.5, 1.0), "T1: crew_bail on dry upper floor must return false")
	_check(is_equal_approx(comp.level, lv_before), "T1: rejected bail must not reduce water level")

	# 2. 玩家在干燥二层按 E 键：拒绝舀水 + 隐藏 [E] 舀水 意图 + 触发提示 toast。
	var player: Node2D = PlayerScript.new()
	add_child(player)
	var ground_rows: Array[int] = [int(env.deck0_floor), int(env.deck1_floor)]
	var ladder_rows: Array[int] = []
	player.setup_with_layout(grid, upper_cell, ground_rows, ladder_rows)
	player.bind_flood_system(flood)
	player.set_active(true)
	var intent: Dictionary = player.resolve_interact_intent(null)
	_check(intent.get("kind", &"none") != &"bail", "T1: player on dry upper floor must not get bail intent")

	var toasts: Array[String] = []
	var toast_cb := func(msg: String, _id: StringName) -> void:
		toasts.append(msg)
	EventBus.event_toast.connect(toast_cb)
	player.hold_interact(0.2)
	EventBus.event_toast.disconnect(toast_cb)
	_check(not player.is_bailing(), "T1: player must not be bailing on dry upper floor")
	_check(toasts.has("需下到积水层舀水"), "T1: dry upper floor bail attempt should emit toast")
	player.queue_free()

	# 3. 极浅残水（约 2%）站底舱仍可彻底舀干。
	var shallow_env := _build_two_deck_ship()
	var s_flood: FloodSystem = shallow_env.flood
	s_flood.add_cell_volume(shallow_env.bottom_floor_cell, 0.2)
	_check(s_flood.can_bail_at(shallow_env.bottom_floor_cell), "T1: shallow residual water on bottom floor must allow bailing")
	_check(s_flood.manual_bail(shallow_env.bottom_floor_cell, 1.0), "T1: shallow residual water should be bailable")

	# 4. 水面淹没二层后，二层地板转为合法舀水位。
	flood.add_cell_volume(upper_cell, 12.0)
	_check(float(comp.cell_fills.get(upper_cell, 0.0)) > FloodSystem.WATER_EPS, "T1: upper floor should now be submerged")
	_check(flood.can_bail_at(upper_cell), "T1: submerged upper floor must allow bailing")

	# 5. 同伴 AI 选格仅包含合法积水层格（不会选干燥二层）。
	var ai_env := _build_two_deck_ship()
	var ai_flood: FloodSystem = ai_env.flood
	ai_flood.add_cell_volume(ai_env.bottom_floor_cell, 1.5)
	var crew := CrewSystemScript.new()
	crew.setup(ai_env.grid, ai_env.ops, ai_flood, null, null)
	var ai_comp := ai_flood.get_compartment_at(ai_env.bottom_floor_cell)
	var valid_cells: Array[Vector2i] = crew._collect_compartment_stand_cells(ai_comp)
	_check(not valid_cells.is_empty(), "T1: AI should find valid wet bottom floor cells")
	_check(not valid_cells.has(ai_env.dry_upper_cell), "T1: AI bail stand cells must exclude dry upper floor")
	_check(valid_cells.has(ai_env.bottom_floor_cell), "T1: AI bail stand cells must include wet bottom floor")


func _test_water_power_caps_and_hardware() -> void:
	# 1. 两件硬件数值收口核验。
	var blocks_data: Dictionary = ConfigLoader.load_dict(ConfigLoader.BLOCKS_DATA_PATH)
	var cap_entry: Dictionary = {}
	for list_key: String in ["blocks", "milestone_blocks"]:
		for b: Variant in (blocks_data.get(list_key, []) as Array):
			if b is Dictionary and str((b as Dictionary).get("id", "")) == "emergency_capacitor_1x1":
				cap_entry = b as Dictionary
				break
	_check(not cap_entry.is_empty(), "T2: emergency_capacitor_1x1 must exist")
	_check(int(cap_entry.get("cost", 0)) == 18, "T2: emergency_capacitor_1x1 cost must be 18")
	_check(is_equal_approx(float(cap_entry.get("power_trip_threshold_bonus_pct", 0.0)), 12.0), "T2: emergency_capacitor_1x1 trip bonus must be 12.0")
	_check(int(cap_entry.get("power_capacity", 0)) == 3, "T2: emergency_capacitor_1x1 power_capacity must remain 3")
	_check(int(cap_entry.get("max_per_ship", 0)) == 2, "T2: emergency_capacitor_1x1 max_per_ship must remain 2")
	_check(int(cap_entry.get("spirit_jade_cost", -1)) == 0, "T2: emergency_capacitor_1x1 spirit_jade_cost must remain 0")

	var pump_data: Dictionary = ConfigLoader.load_dict("res://data/blocks/general/kappa_twin_turbopump_2x1.json")
	_check(is_equal_approx(float(pump_data.get("pump_rate_mult", 0.0)), 2.0), "T2: kappa_twin_turbopump_2x1 pump_rate_mult must be 2.0")
	_check(int(pump_data.get("cost", 0)) == 36, "T2: kappa_twin_turbopump_2x1 cost must be 36")
	_check(int(pump_data.get("power_draw", 0)) == 2, "T2: kappa_twin_turbopump_2x1 power_draw must remain 2")
	_check(str(pump_data.get("description", "")).find("×2.0") >= 0, "T2: kappa_twin_turbopump_2x1 description must say ×2.0")

	# 2. 三道硬封顶核验。
	var env := _build_two_deck_ship()
	var flood: FloodSystem = env.flood
	var comp := flood.get_compartment_at(env.bottom_floor_cell)

	# 2a. 跳闸阈值：常规上限 80.0%，雷暴上限 60.0%。
	flood.set_stat_modifier(&"test_trip_up", FloodSystem.STAT_POWER_TRIP_THRESHOLD_PCT, ModifierStack.Op.ADD, 40.0)
	_check(is_equal_approx(flood.get_effective_power_trip_threshold_pct(), 80.0), "T2: normal weather trip threshold must cap at 80.0%")
	flood.set_thunderstorm_active(true)
	_check(is_equal_approx(flood.get_effective_power_trip_threshold_pct(), 60.0), "T2: thunderstorm trip threshold must cap at 60.0%")
	flood.set_thunderstorm_active(false)
	flood.remove_stat_modifiers_by_source(&"test_trip_up")

	# 2b. 分舱总泵效封顶 1.55×。
	flood.set_stat_modifier(&"test_pump_up", &"pump_efficiency", ModifierStack.Op.ADD, 1.0)
	_check(is_equal_approx(flood.get_effective_pump_efficiency_multiplier(), 1.55), "T2: ship pump efficiency must cap at 1.55x")
	_check(is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp.id), 1.55), "T2: compartment pump efficiency must cap at 1.55x")
	flood.remove_stat_modifiers_by_source(&"test_pump_up")

	# 2c. 破洞减漏下限 0.55×（相对当前难度基值）。
	flood.set_stat_modifier(&"test_leak_down", FloodSystem.STAT_LEAK_INFLOW_RATE, ModifierStack.Op.MULT, -0.8)
	var base_leak: float = flood.get_value("hole_leak_rate")
	_check(is_equal_approx(flood.get_effective_leak_inflow_rate(), base_leak * 0.55), "T2: normal leak rate floor must be 0.55x baseline")
	# 切换到 lunatic (1.45x) 时下限同步按难度基值 0.55x 计算。
	flood.set_stat_modifier(&"difficulty", FloodSystem.STAT_LEAK_INFLOW_RATE, ModifierStack.Op.MULT, 0.45)
	_check(is_equal_approx(flood.get_effective_leak_inflow_rate(), base_leak * 1.45 * 0.55), "T2: lunatic leak rate floor must be 0.55x lunatic baseline")
	flood.remove_stat_modifiers_by_source(&"test_leak_down")
	flood.remove_stat_modifiers_by_source(&"difficulty")


func _test_difficulty_curve_and_climax_jade() -> void:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var grid: GridModel = GridModel.from_config(cfg)
	var ops := M2DeckOps.new()
	ops.setup(grid, cfg, true)
	ops.build_initial_world(cfg)
	var hazards: HazardManager = HazardManagerScript.new()
	add_child(hazards)
	hazards.setup(cfg, grid, false, ops.get_window_cells(), [ops.get_decks()[0].floor_row])
	hazards.bind_hull_ops(ops)

	# 1. 刷洞间隔下限与并发上限。
	_check(is_equal_approx(HazardManager.MIN_EFFECTIVE_SPAWN_INTERVAL_SEC, 1.3), "T3: MIN_EFFECTIVE_SPAWN_INTERVAL_SEC must be 1.3")
	# 第 1–3 夜 0 同伴零变动保护；第 16 棒新规则：1 同伴并发 4 -> 5（ceil(1/2) = +1）。
	var p_d1: Dictionary = hazards.compute_night_pressure_profile(1, 8, 0)
	var p_d3: Dictionary = hazards.compute_night_pressure_profile(3, 12, 1)
	var p_d3_zero: Dictionary = hazards.compute_night_pressure_profile(3, 12, 0)
	_check(int(p_d1.get("effective_max_concurrent", 0)) == 4, "T3: Day 1 concurrent must stay 4")
	_check(int(p_d3_zero.get("effective_max_concurrent", 0)) == 4, "T3: Day 3 0-companion concurrent must stay 4")
	_check(int(p_d3.get("effective_max_concurrent", 0)) == 5, "T3: Day 3 1-companion concurrent rises to 5")
	# 常规夜上限 7，终局/无尽上限 8。
	var p_late: Dictionary = hazards.compute_night_pressure_profile(12, 60, 4)
	_check(int(p_late.get("effective_max_concurrent", 0)) == 7, "T3: normal late night concurrent cap must be 7")
	hazards.set_finale_or_endless_cap_active(true)
	var p_finale: Dictionary = hazards.compute_night_pressure_profile(9, 60, 4)
	_check(int(p_finale.get("effective_max_concurrent", 0)) == 8, "T3: finale/endless concurrent cap must be 8")
	hazards.set_finale_or_endless_cap_active(false)

	# 2. 过夜自动回血按难度切分。
	_check(Difficulty.orbs("easy", "dawn_auto_heal_hull", -1) == 1, "T3: easy dawn_auto_heal_hull must be 1")
	_check(Difficulty.orbs("normal", "dawn_auto_heal_hull", -1) == 1, "T3: normal dawn_auto_heal_hull must be 1")
	_check(Difficulty.orbs("hard", "dawn_auto_heal_hull", -1) == 0, "T3: hard dawn_auto_heal_hull must be 0")
	_check(Difficulty.orbs("lunatic", "dawn_auto_heal_hull", -1) == 0, "T3: lunatic dawn_auto_heal_hull must be 0")

	hazards.modify_hull(-2, &"test")
	var h_before_hard: int = hazards.get_hull()
	hazards.set_dawn_auto_heal_hull(0)
	hazards._end_night()
	_check(hazards.get_hull() == h_before_hard, "T3: hard/lunatic dawn_auto_heal_hull=0 must not auto-heal")

	hazards.set_dawn_auto_heal_hull(1)
	hazards._end_night()
	_check(hazards.get_hull() == h_before_hard + 1, "T3: easy/normal dawn_auto_heal_hull=1 must auto-heal +1")
	hazards.queue_free()

	# 3. 高潮夜奉纳玉显式整数表。
	var expected := {
		"easy": {"c": [1, 0], "d9": [1, 0]},
		"normal": {"c": [1, 1], "d9": [1, 1]},
		"hard": {"c": [2, 1], "d9": [2, 1]},
		"lunatic": {"c": [2, 2], "d9": [3, 1]},
	}
	var voyage := VoyageScript.new()
	for diff_id: String in expected.keys():
		voyage.set_difficulty(diff_id)
		voyage.voyage_mode = "standard"
		var r3: Dictionary = voyage.climax_reward(3, true)
		var r9: Dictionary = voyage.climax_reward(9, true)
		var exp_c: Array = expected[diff_id]["c"]
		var exp_d9: Array = expected[diff_id]["d9"]
		_check(int(r3.base) == int(exp_c[0]) and int(r3.bonus) == int(exp_c[1]), "T3: %s climax reward mismatch: %s" % [diff_id, str(r3)])
		_check(int(r9.base) == int(exp_d9[0]) and int(r9.bonus) == int(exp_d9[1]), "T3: %s day9 reward mismatch: %s" % [diff_id, str(r9)])


func _test_event_cleanup_integrity() -> void:
	var registry := EventCardRegistry.new()
	registry.load_from_file()
	var cards: Array = registry.get_all_cards()
	# 25d 授权同步：合入 25a/25c 后总卡数 319，卖血换玉共 13 条（含 25a 浓雾/鬼火 2 条）。
	_check(cards.size() == Baseline.count("events_cards"), "T4: expected 676 event cards, got %d" % cards.size())

	var old_hull_count: int = 0
	var leak_add_count: int = 0
	var sell_hull_jade_count: int = 0
	var bell_checked: bool = false
	var seen_sell_keys: Dictionary = {}
	var seen_debuff_kinds: Dictionary = {}

	# 第 15b 棒：11 条卖血换玉逐条硬断言表（船体 -1、奉纳玉 +1、无正向废料倒送、1 天差异化 Debuff）。
	var expected_sell: Dictionary = {
		"day_bunbunmaru_extra::swat_crow_camera": {"target": "hazard", "stat_key": "repair_seconds", "op": "ADD", "value": 0.30},
		"salvage_ghost_lantern_buoy::haul_copper_box": {"target": "flood", "stat_key": "leak_inflow_rate", "op": "MULT", "value": 0.15},
		"salvage_foggy_derelict_fishing_boat::dive_stern_locker": {"target": "hazard", "stat_key": "repair_seconds", "op": "ADD", "value": 0.35},
		"salvage_insulated_crate::force_open_offering": {"target": "flood", "stat_key": "power_trip_threshold_pct", "op": "ADD", "value": -10.0},
		"salvage_reef_crate::scrape_for_jade": {"target": "flood", "stat_key": "leak_inflow_rate", "op": "MULT", "value": 0.15},
		"salvage_red_white_taiko_float::pull_lightning_magatama": {"target": "flood", "stat_key": "power_trip_threshold_pct", "op": "ADD", "value": -12.0},
		"salvage_reef_sunken_ship_altar_box::grind_reef_for_altar_box": {"target": "flood", "stat_key": "pump_efficiency", "op": "MULT", "value": -0.15},
		"enc_duo_remilia_flandre::catch_the_crystal_case": {"target": "flood", "stat_key": "leak_inflow_rate", "op": "MULT", "value": 0.12},
		"enc_remilia_crimson_skiff::grab_ruby_case": {"target": "hazard", "stat_key": "spawn_rate_multiplier", "op": "MULT", "value": 0.15},
		"enc_sanae_parted_sea::rush_for_jade_in_the_gap": {"target": "flood", "stat_key": "pump_efficiency", "op": "MULT", "value": -0.15},
		"enc_swap_satori_flandre::catch_the_crimson_jade": {"target": "hazard", "stat_key": "repair_seconds", "op": "ADD", "value": 0.40},
		"salvage_dense_fog_buoy_lantern::pull_buoy_deep_bell": {"target": "hazard", "stat_key": "repair_seconds", "op": "ADD", "value": 0.35},
		"salvage_ghost_tide_torii_box::claim_ghost_tide_jade": {"target": "flood", "stat_key": "power_trip_threshold_pct", "op": "ADD", "value": -6.0},
	}

	for c_var: Variant in cards:
		var card: Dictionary = c_var as Dictionary
		var cid: String = str(card.get("id", ""))
		for o_var: Variant in (card.get("options", []) as Array):
			var opt: Dictionary = o_var as Dictionary
			var oid: String = str(opt.get("id", ""))
			var effs: Array = opt.get("effects", []) as Array
			var has_neg_hull := false
			var neg_hull_delta := 0
			var pos_jade_amount := 0
			var has_pos_scrap := false
			var temp_mod_count := 0
			var valid_debuff_count := 0
			var debuff_kind := ""
			var matched_mod: Dictionary = {}

			if cid == "salvage_myouren_bronze_bell" and oid == "ring_the_bell":
				bell_checked = true
				var jade_amounts: Array[int] = []
				for e_var: Variant in effs:
					var e: Dictionary = e_var as Dictionary
					if str(e.get("type", "")) == "add_spirit_jade":
						jade_amounts.append(int((e.get("params", {}) as Dictionary).get("amount", 0)))
				_check(jade_amounts.is_empty(), "T4: bronze bell ring_the_bell should have no contradictory jade effects, got %s" % str(jade_amounts))

			for e_var: Variant in effs:
				var e: Dictionary = e_var as Dictionary
				var t: String = str(e.get("type", ""))
				var p: Dictionary = e.get("params", {}) as Dictionary
				if t == "modify_hull":
					var d: int = int(p.get("delta", 0))
					if absi(d) >= 4:
						old_hull_count += 1
					if d < 0:
						has_neg_hull = true
						neg_hull_delta = d
				elif t == "add_spirit_jade":
					var amt: int = int(p.get("amount", 0))
					if amt > 0:
						pos_jade_amount = amt
				elif t == "add_scrap" and int(p.get("amount", 0)) > 0:
					has_pos_scrap = true
				elif t == "add_temp_modifier":
					temp_mod_count += 1
					matched_mod = p
					var sk: String = str(p.get("stat_key", ""))
					var op_s: String = str(p.get("op", "")).to_upper()
					var val: float = float(p.get("value", 0.0))
					var days: int = int(p.get("duration_days", 0))
					if sk == "leak_inflow_rate" and (op_s == "ADD" or op_s == "0"):
						leak_add_count += 1
					if op_s == "ADD" and sk == "repair_seconds" and val > 0.0:
						debuff_kind = "hazard.repair_seconds+"
					elif op_s == "MULT" and sk == "leak_inflow_rate" and val > 0.0:
						debuff_kind = "flood.leak_inflow_rate+"
					elif op_s == "ADD" and sk == "power_trip_threshold_pct" and val < 0.0:
						debuff_kind = "flood.power_trip_threshold_pct-"
					elif op_s == "MULT" and sk == "pump_efficiency" and val < 0.0:
						debuff_kind = "flood.pump_efficiency-"
					elif op_s == "MULT" and sk == "spawn_rate_multiplier" and val > 0.0:
						debuff_kind = "hazard.spawn_rate_multiplier+"
					if debuff_kind != "" and days == 1:
						valid_debuff_count += 1

			if has_neg_hull and pos_jade_amount > 0:
				sell_hull_jade_count += 1
				var opt_key: String = cid + "::" + oid
				seen_sell_keys[opt_key] = true
				_check(neg_hull_delta == -1, "T4: sell-hull-for-jade %s should cost -1 hull, got %d" % [opt_key, neg_hull_delta])
				_check(pos_jade_amount == 1, "T4: sell-hull-for-jade %s should grant +1 jade, got %d" % [opt_key, pos_jade_amount])
				_check(not has_pos_scrap, "T4: sell-hull-for-jade %s must not include positive add_scrap" % opt_key)
				_check(temp_mod_count == 1 and valid_debuff_count == 1 and debuff_kind != "",
					"T4: sell-hull-for-jade %s must include exactly one 1-day negative add_temp_modifier, got count=%d valid=%d kind=%s" % [opt_key, temp_mod_count, valid_debuff_count, debuff_kind])
				if debuff_kind != "":
					seen_debuff_kinds[debuff_kind] = true
				_check(expected_sell.has(opt_key), "T4: unexpected sell-hull-for-jade option: %s" % opt_key)
				if expected_sell.has(opt_key):
					var exp_mod: Dictionary = expected_sell[opt_key] as Dictionary
					var mod_ok: bool = str(matched_mod.get("target", "")) == str(exp_mod.get("target", "")) \
						and str(matched_mod.get("stat_key", "")) == str(exp_mod.get("stat_key", "")) \
						and str(matched_mod.get("op", "")).to_upper() == str(exp_mod.get("op", "")) \
						and is_equal_approx(float(matched_mod.get("value", 0.0)), float(exp_mod.get("value", 0.0))) \
						and int(matched_mod.get("duration_days", 0)) == 1
					_check(mod_ok,
						"T4: sell-hull-for-jade %s modifier mismatch: got %s expected %s" % [opt_key, str(matched_mod), str(exp_mod)])

	_check(old_hull_count == 0, "T4: 0 old 100-HP hull entries should remain, found %d" % old_hull_count)
	_check(leak_add_count == 0, "T4: 0 leak_inflow_rate ADD entries should remain, found %d" % leak_add_count)
	_check(sell_hull_jade_count == 13, "T4: expected 13 sell-hull-for-jade options, found %d" % sell_hull_jade_count)
	_check(seen_sell_keys.size() == 13, "T4: expected 13 unique sell-hull-for-jade option keys, found %d" % seen_sell_keys.size())
	for exp_key_var: Variant in expected_sell.keys():
		var exp_key: String = str(exp_key_var)
		_check(seen_sell_keys.has(exp_key), "T4: expected sell-hull-for-jade option missing: %s" % exp_key)
	_check(seen_debuff_kinds.size() == 5, "T4: 11 sell-hull-for-jade options must cover all 5 debuff categories, found %s" % str(seen_debuff_kinds.keys()))
	_check(bell_checked, "T4: salvage_myouren_bronze_bell::ring_the_bell must be checked")
