extends Node
## 第 24b 棒专项自检：三张新天气卡（寒潮冻舱/浮木缠藻/鬼火灵潮）× 水泵软故障维护 × 复合夜互斥保护。

const SANDBOX: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const RouteSystemScript = preload("res://core/route_system.gd")
const WEATHER_IDS: Array[String] = [
	"calm_swell", "rogue_wave", "thunderstorm", "reef_scrape", "dense_fog", "vortex_surge",
	"cold_snap", "driftwood_algae", "ghost_tide",
]
const HAZARD_IDS: Array[String] = [
	"rogue_wave", "thunderstorm", "reef_scrape", "dense_fog", "vortex_surge",
	"cold_snap", "driftwood_algae", "ghost_tide",
]
const FONT_NAMES: Array[String] = [
	"touhouark_kai_medium.ttf", "touhouark_serif_regular.otf",
	"touhouark_serif_semibold.otf", "touhouark_serif_bold.otf",
]
const FROZEN_SHA: Dictionary = {
	"data/artworks/artwork_cards.json": "e84bca3eb7fb31899d1f8e7af5b5c32c8c7be33af9d521a1bedcf19181059fcb",
	"data/artworks/artwork_spatial_rules.json": "c45d1470ab72719677dac6c07f6be7841d53a069400f915828084baabc9c4d6f",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "04b431aad36c1bc7956e0d23f4935df4de8eecf619583769c9cc6c7bb5df1e98",
	"core/artwork_spatial_rules.gd": "24494f16de7abcf6d50c398d01ab2ec5ffab6690eeae62c691cf6b400f39875c",
	"core/scrap_economy.gd": "9952209c321aef44259e843243ef220bf67a757bc1c20322d4631103376df97a",
	"entities/hazards/hazard_manager.gd": "4dafa6b38bd7483f44b63cb366418f131189ac39220349134d7e82b770b623da",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}

var _passed: int = 0
var _failed: int = 0
var _tmp_files: Array[String] = []
var _warns: Array[String] = []


func _ready() -> void:
	get_tree().create_timer(320.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton24b timeout")
		get_tree().quit(2))
	EventBus.weather_warning.connect(_on_weather_warning)
	_run.call_deferred()


func _exit_tree() -> void:
	if EventBus.weather_warning.is_connected(_on_weather_warning):
		EventBus.weather_warning.disconnect(_on_weather_warning)


func _on_weather_warning(text: String, _cid: StringName, _dur: float) -> void:
	_warns.append(text)


func check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _tmp_path(tag: String) -> String:
	var p := OS.get_temp_dir().path_join("b24b_%s_%d_%d.json" % [tag, OS.get_process_id(), _tmp_files.size()])
	for suffix: String in ["", ".bak", ".tmp"]:
		_tmp_files.append(p + suffix)
	return p


func _spawn(seed_value: int, diff: String = "normal") -> Node:
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value
	g.launch_difficulty_id = diff
	g.artwork_gallery_path = _tmp_path("gal")
	g.formal_save_path = _tmp_path("save")
	g.guest_chronicle_path = _tmp_path("gc")
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g._hazards.set_process(false)
	g._player.set_process(false)
	g._cycle.set_process(false)
	if g._economy != null:
		g._economy.add_scrap(9999, ScrapEconomy.REASON_EVENT)
	return g


func _clean_registry() -> WeatherCardRegistry:
	var r := WeatherCardRegistry.new()
	r.load_from_file()
	return r


func _run() -> void:
	_test_w_group()
	_test_c_group()
	_test_d_group()
	_test_g_group()
	_test_a_group()
	for p: String in _tmp_files:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# ———————————————————————— 通用夹具 ————————————————————————

func _free_cabin_cells(g: Node, comp: FloodSystem.Compartment) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if comp == null:
		return out
	for c: Vector2i in comp.cells:
		if g._grid.has_cabin(c) and not g._grid.is_occupied(c):
			out.append(c)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y if a.y != b.y else a.x < b.x)
	return out


func _place_card(g: Node, card_id: StringName, cell: Vector2i) -> bool:
	g._controller.set_phase(GameCycle.Phase.DAY)
	g._controller.set_mode(BuildController.BuildMode.FURNITURE)
	if not bool(g._controller.select_block(card_id)):
		return false
	return bool(g._controller.place_at(cell))


func _dist_to_nearest_breaker(g: Node, cell: Vector2i) -> int:
	var best := 99999
	for b: Vector2i in g._flood.get_breaker_cells():
		best = mini(best, maxi(absi(b.x - cell.x), absi(b.y - cell.y)))
	return best


func _place_pump_in_comp(g: Node, comp: FloodSystem.Compartment, need_power_cover: bool = false) -> Vector2i:
	g._flood.refresh_power_distribution_if_dirty()
	var cands: Array[Vector2i] = _free_cabin_cells(g, comp)
	cands.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := _dist_to_nearest_breaker(g, a)
		var db := _dist_to_nearest_breaker(g, b)
		if da != db:
			return da > db
		return a.y < b.y if a.y != b.y else a.x < b.x)
	for c: Vector2i in cands:
		if need_power_cover and not g._flood.is_cell_power_covered(c):
			continue
		if _place_card(g, &"pump_1x1", c):
			g._flood.rebuild_topology()
			g._flood.refresh_power_distribution_if_dirty()
			if not g._flood.is_pump_cell_effective(c):
				continue
			if need_power_cover and not g._flood.is_cell_power_covered(c):
				continue
			return c
	return Vector2i(-1, -1)


func _pick_outer_comp(g: Node) -> FloodSystem.Compartment:
	var best: FloodSystem.Compartment = null
	for comp: FloodSystem.Compartment in g._flood.get_compartments():
		if not g._flood.is_outer_edge_compartment(comp.id):
			continue
		if _free_cabin_cells(g, comp).is_empty():
			continue
		if best == null or comp.cells.size() > best.cells.size():
			best = comp
	return best


func _pick_any_comp_with_free(g: Node, prefer_power: bool = false) -> FloodSystem.Compartment:
	var best: FloodSystem.Compartment = null
	for comp: FloodSystem.Compartment in g._flood.get_compartments():
		var cells: Array[Vector2i] = _free_cabin_cells(g, comp)
		if cells.is_empty():
			continue
		if prefer_power:
			var any_cov := false
			for c: Vector2i in cells:
				if g._flood.is_cell_power_covered(c):
					any_cov = true
					break
			if not any_cov:
				continue
		if best == null or comp.cells.size() > best.cells.size():
			best = comp
	return best


func _find_adjacent_stand(g: Node, pump_cell: Vector2i) -> Vector2i:
	for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var c: Vector2i = pump_cell + off
		if g._grid.has_cabin(c) and not g._grid.is_occupied(c) and g._flood.get_compartment_id_for_cell(c) == g._flood.get_compartment_id_for_cell(pump_cell):
			return c
	return Vector2i(-1, -1)


func _find_free_slip_cell(g: Node, prefer_outer: bool) -> Vector2i:
	for comp: FloodSystem.Compartment in g._flood.get_compartments():
		if prefer_outer and not g._flood.is_outer_edge_compartment(comp.id):
			continue
		for c: Vector2i in _free_cabin_cells(g, comp):
			if not g._flood.is_flood_immune(c):
				return c
	return Vector2i(-1, -1)


func _place_card_in_free(g: Node, card_id: StringName) -> Vector2i:
	for comp: FloodSystem.Compartment in g._flood.get_compartments():
		for c: Vector2i in _free_cabin_cells(g, comp):
			if _place_card(g, card_id, c):
				g._flood.rebuild_topology()
				g._flood.refresh_power_distribution_if_dirty()
				return c
	return Vector2i(-1, -1)


func _run_cold_segments(g: Node, cell: Vector2i, fl: FloodSystem, cfg: Dictionary, segments: int, traits: Array = []) -> Dictionary:
	var rt: CrewTraits.RuntimeState = CrewTraits.create_runtime(&"test_cold", traits)
	var slips := 0
	var cold_slips := 0
	for _i: int in range(segments):
		var res: Dictionary = CrewTraits.step_moving_segment(rt, 0.5, cell, fl, cfg)
		if bool(res.get("slipped", false)):
			slips += 1
		if bool(res.get("cold_slipped", false)):
			cold_slips += 1
	return {"slips": slips, "cold_slips": cold_slips, "timer": rt.get_weather_slip_timer(), "runtime": rt}


func _expand_bottom_for_fog(g: Node, target_cols: int) -> void:
	var guard := 0
	while g._ops.get_built_columns(0).size() < target_cols and guard < 40:
		guard += 1
		var cells: Array = g._ops.get_expandable_cells()
		if cells.is_empty():
			break
		var center := 0.0
		for x: int in g._ops.get_built_columns(0):
			center += float(x)
		center /= float(maxi(g._ops.get_built_columns(0).size(), 1))
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := absf(float(a.x) - center)
			var db := absf(float(b.x) - center)
			return da < db if da != db else a.x < b.x)
		if not g._controller._try_expand_deck(cells[0]):
			break
	g._flood.rebuild_topology()


func _ensure_two_compartments(g: Node) -> bool:
	_expand_bottom_for_fog(g, 14)
	if g._flood.get_compartments().size() >= 2:
		return true
	var edge_card: BlockDefinition = g._ops._edge_cards.get("vertical_bulkhead")
	if edge_card == null:
		return false
	g._grid.block_rules[edge_card.id] = edge_card
	var main: FloodSystem.Compartment = null
	for cc: FloodSystem.Compartment in g._flood.get_compartments():
		if main == null or cc.cells.size() > main.cells.size():
			main = cc
	if main == null:
		return false
	var by_x: Dictionary = {}
	for c: Vector2i in main.cells:
		var arr: Array = by_x.get(c.x, [])
		arr.append(c)
		by_x[c.x] = arr
	var xs: Array = by_x.keys()
	xs.sort()
	var mid: int = xs.size() / 2
	var order: Array = []
	for off: int in range(1, xs.size()):
		for sign_i: int in [1, -1]:
			var idx: int = mid + off * sign_i
			if idx >= 0 and idx < xs.size() and not order.has(xs[idx]):
				order.append(xs[idx])
	for xv: Variant in order:
		var col_cells: Array = by_x[xv]
		var ok_any := true
		for c2: Vector2i in col_cells:
			if g._grid.is_occupied(c2):
				ok_any = false
				break
		if not ok_any:
			continue
		for c3: Vector2i in col_cells:
			g._grid.place_occupant(c3, Vector2i.ONE, false, 1.0, edge_card.id, GridModel.SLOT_FLOOR_SOLID, edge_card.traits)
		g._flood.rebuild_topology()
		if g._flood.get_compartments().size() >= 2:
			return true
	return false


func _ensure_upper_compartment(g: Node) -> FloodSystem.Compartment:
	for comp: FloodSystem.Compartment in g._flood.get_compartments():
		if not comp.cells.is_empty() and g._flood.get_cell_deck_index(comp.cells[0]) >= 1:
			return comp
	var cols: Array[int] = g._ops.get_built_columns(0).duplicate()
	cols.sort()
	for x: int in cols:
		if g._ops.apply_build_upper_deck(1, x, false):
			g._flood.rebuild_topology()
			for comp2: FloodSystem.Compartment in g._flood.get_compartments():
				if not comp2.cells.is_empty() and g._flood.get_cell_deck_index(comp2.cells[0]) >= 1:
					return comp2
	return null


# ———————————————————————— W 组：9 卡与互斥 ————————————————————————

func _test_w_group() -> void:
	print("[W 9卡与互斥]")
	var reg := _clean_registry()
	check("W1 正式天气卡加载 9 张", reg.load_from_file() and reg.get_card_count() == 9)
	var schema_ok := true
	for card: Dictionary in reg.get_all_cards():
		if str(card.get("id", "")) == "" or str(card.get("name", "")) == "" or int(card.get("min_day", 0)) < 1 or float(card.get("weight", 0.0)) <= 0.0:
			schema_ok = false
		for chip: Dictionary in (card.get("chips", []) as Array):
			if not WeatherCardRegistry.is_allowed_chip_type(str(chip.get("type", ""))):
				schema_ok = false
	check("W2 9 张卡 Schema 与芯片白名单全部合法", schema_ok)

	var cold: Dictionary = reg.get_card(&"cold_snap")
	var drift: Dictionary = reg.get_card(&"driftwood_algae")
	var ghost: Dictionary = reg.get_card(&"ghost_tide")
	var c0: Dictionary = (cold.get("chips", []) as Array)[0] as Dictionary
	var c1: Dictionary = (cold.get("chips", []) as Array)[1] as Dictionary
	var cold_over: Dictionary = cold.get("compound", {}).get("chip_param_overrides", {}) as Dictionary
	check("W3 寒潮冻舱基础字段与湿滑/水泵芯片参数精确",
		str(cold.get("name", "")) == "寒潮冻舱" and str(cold.get("short_tag", "")) == "湿滑结霜"
		and int(cold.get("min_day", 0)) == 4 and is_equal_approx(float(cold.get("weight", 0.0)), 25.0)
		and str(cold.get("ui_color", "")) == "#69B7E6"
		and str(c0.get("type", "")) == "cold_deck_slip" and is_equal_approx(float(c0.params.min_water_pct), 20.0)
		and bool(c0.params.outer_edge_always_wet) and is_equal_approx(float(c0.params.trigger_sec), 2.2)
		and is_equal_approx(float(c0.params.stun_sec), 0.6) and is_equal_approx(float(c0.params.cooldown_sec), 3.0)
		and is_equal_approx(float(c0.params.chill_move_mult_add), -0.25)
		and is_equal_approx(float(c0.params.chill_repair_sec_mult_add), 0.35)
		and str(c1.get("type", "")) == "periodic_pump_impairment" and str(c1.params.kind) == "frost"
		and str(c1.params.label) == "结霜冻停" and str(c1.params.action_label) == "敲冰"
		and is_equal_approx(float(c1.params.first_delay_sec), 9.0) and is_equal_approx(float(c1.params.interval_sec), 14.0)
		and int(c1.params.target_count) == 1 and bool(c1.params.scale_target_with_pumps) and bool(c1.params.prefer_outer_edge)
		and is_equal_approx(float(c1.params.efficiency_penalty), 1.0) and is_equal_approx(float(c1.params.duration_sec), 16.0)
		and is_equal_approx(float(c1.params.clear_hold_sec), 1.5) and not bool(c1.params.blocked_by_hull_guard)
		and (c1.params.guard_traits as Array).is_empty() and (c1.params.guard_zones as Array).is_empty()
		and is_equal_approx(float(c1.params.warning_lead_sec), 5.0) and str(c1.params.warning_text) == "寒潮冻浪逼近！外缘水泵即将冻停")
	check("W4 寒潮复合夜独享 pump_disruption 与参数覆写",
		bool(cold.get("compound", {}).get("enabled", false))
		and (cold.get("compound", {}).get("exclusive_tags", []) as Array).has("pump_disruption")
		and is_equal_approx(float((cold_over.get("periodic_pump_impairment", {}) as Dictionary).get("interval_sec", 0.0)), 16.0)
		and is_equal_approx(float((cold_over.get("periodic_pump_impairment", {}) as Dictionary).get("duration_sec", 0.0)), 14.0)
		and is_equal_approx(float((cold_over.get("cold_deck_slip", {}) as Dictionary).get("trigger_sec", 0.0)), 2.5)
		and is_equal_approx(float((cold_over.get("cold_deck_slip", {}) as Dictionary).get("chill_move_mult_add", 0.0)), -0.20)
		and is_equal_approx(float((cold_over.get("cold_deck_slip", {}) as Dictionary).get("chill_repair_sec_mult_add", 0.0)), 0.25))

	var d0: Dictionary = (drift.get("chips", []) as Array)[0] as Dictionary
	var drift_over: Dictionary = drift.get("compound", {}).get("chip_param_overrides", {}) as Dictionary
	check("W5 浮木缠藻基础字段与防撞/浮筒无损格挡参数精确",
		str(drift.get("name", "")) == "浮木缠藻" and str(drift.get("short_tag", "")) == "残骸堵转"
		and int(drift.get("min_day", 0)) == 5 and is_equal_approx(float(drift.get("weight", 0.0)), 25.0)
		and str(drift.get("ui_color", "")) == "#4F8F6B"
		and str(d0.get("type", "")) == "periodic_pump_impairment" and str(d0.params.kind) == "algae"
		and str(d0.params.label) == "缠藻堵转" and str(d0.params.action_label) == "清藻"
		and is_equal_approx(float(d0.params.first_delay_sec), 9.0) and is_equal_approx(float(d0.params.interval_sec), 14.0)
		and int(d0.params.target_count) == 1 and bool(d0.params.scale_target_with_pumps) and bool(d0.params.prefer_outer_edge)
		and is_equal_approx(float(d0.params.efficiency_penalty), 0.90) and is_equal_approx(float(d0.params.duration_sec), 18.0)
		and is_equal_approx(float(d0.params.impact_surge_pct), 12.0) and is_equal_approx(float(d0.params.bail_rate_penalty), 0.40)
		and is_equal_approx(float(d0.params.clear_hold_sec), 1.5) and bool(d0.params.blocked_by_hull_guard)
		and (d0.params.guard_traits as Array) == ["window_buffer"] and (d0.params.guard_zones as Array) == ["external_mount"]
		and is_equal_approx(float(d0.params.warning_lead_sec), 5.0) and str(d0.params.warning_text) == "残骸浮木涌来！外缘水泵面临缠藻")
	check("W6 浮木复合夜独享 pump_disruption 与参数覆写",
		bool(drift.get("compound", {}).get("enabled", false))
		and (drift.get("compound", {}).get("exclusive_tags", []) as Array).has("pump_disruption")
		and is_equal_approx(float((drift_over.get("periodic_pump_impairment", {}) as Dictionary).get("interval_sec", 0.0)), 16.0)
		and is_equal_approx(float((drift_over.get("periodic_pump_impairment", {}) as Dictionary).get("efficiency_penalty", 0.0)), 0.80)
		and is_equal_approx(float((drift_over.get("periodic_pump_impairment", {}) as Dictionary).get("impact_surge_pct", 0.0)), 8.0)
		and is_equal_approx(float((drift_over.get("periodic_pump_impairment", {}) as Dictionary).get("bail_rate_penalty", 0.0)), 0.30))

	var gh0: Dictionary = (ghost.get("chips", []) as Array)[0] as Dictionary
	var gh1: Dictionary = (ghost.get("chips", []) as Array)[1] as Dictionary
	var gh2: Dictionary = (ghost.get("chips", []) as Array)[2] as Dictionary
	var gh3: Dictionary = (ghost.get("chips", []) as Array)[3] as Dictionary
	var ghost_over: Dictionary = ghost.get("compound", {}).get("chip_param_overrides", {}) as Dictionary
	check("W7 鬼火灵潮基础字段与压舱/分区进水/渗水/降泵参数精确",
		str(ghost.get("name", "")) == "鬼火灵潮" and str(ghost.get("short_tag", "")) == "高潮压舱"
		and int(ghost.get("min_day", 0)) == 4 and is_equal_approx(float(ghost.get("weight", 0.0)), 25.0)
		and str(ghost.get("ui_color", "")) == "#52B8A8"
		and str(gh0.get("type", "")) == "tide_draft_pressure" and is_equal_approx(float(gh0.params.sink_pressure_mult), 1.35)
		and str(gh1.get("type", "")) == "zone_inflow_modifier" and int(gh1.params.deck_index) == 0
		and is_equal_approx(float(gh1.params.leak_inflow_mult_add), 0.35)
		and str(gh2.get("type", "")) == "zone_passive_seepage" and int(gh2.params.deck_index) == 0
		and is_equal_approx(float(gh2.params.inflow_per_sec), 0.80)
		and str(gh3.get("type", "")) == "zone_pump_efficiency_modifier" and int(gh3.params.deck_index) == 0
		and is_equal_approx(float(gh3.params.pump_eff_mult_add), -0.35)
		and is_equal_approx(float((ghost_over.get("tide_draft_pressure", {}) as Dictionary).get("sink_pressure_mult", 0.0)), 1.25)
		and is_equal_approx(float((ghost_over.get("zone_inflow_modifier", {}) as Dictionary).get("leak_inflow_mult_add", 0.0)), 0.25)
		and is_equal_approx(float((ghost_over.get("zone_passive_seepage", {}) as Dictionary).get("inflow_per_sec", 0.0)), 0.55)
		and is_equal_approx(float((ghost_over.get("zone_pump_efficiency_modifier", {}) as Dictionary).get("pump_eff_mult_add", 0.0)), -0.25))

	var bad_cold := WeatherCardRegistry.validate_and_normalize_card({"id": "bad_cold", "name": "坏寒潮", "weight": 10, "chips": [{"type": "cold_deck_slip", "params": {"min_water_pct": 120.0, "outer_edge_always_wet": true, "trigger_sec": 3.0, "stun_sec": 0.5, "cooldown_sec": 4.0}}]})
	var bad_pump1 := WeatherCardRegistry.validate_and_normalize_card({"id": "bad_pump1", "name": "坏泵甲", "weight": 10, "chips": [{"type": "periodic_pump_impairment", "params": {"kind": "frost", "label": "结霜", "action_label": "敲冰", "interval_sec": 20.0, "target_count": 1, "efficiency_penalty": 1.0, "duration_sec": 12.0, "clear_hold_sec": 1.5}}]})
	var bad_pump2 := WeatherCardRegistry.validate_and_normalize_card({"id": "bad_pump2", "name": "坏泵乙", "weight": 10, "chips": [{"type": "periodic_pump_impairment", "params": {"kind": "", "label": "结霜", "action_label": "敲冰", "interval_sec": 20.0, "target_count": 1, "efficiency_penalty": 0.4, "duration_sec": 12.0, "clear_hold_sec": 1.5}}]})
	var bad_tide := WeatherCardRegistry.validate_and_normalize_card({"id": "bad_tide", "name": "坏潮", "weight": 10, "chips": [{"type": "tide_draft_pressure", "params": {"sink_pressure_mult": 2.6}}]})
	var bad_zone := WeatherCardRegistry.validate_and_normalize_card({"id": "bad_zone", "name": "坏区", "weight": 10, "chips": [{"type": "zone_inflow_modifier", "params": {"deck_index": -1, "leak_inflow_mult_add": 0.25}}]})
	check("W8 注册器强校验拒绝 4 类新芯片非法参数",
		(bad_cold.get("chips", []) as Array).is_empty() and (bad_pump1.get("chips", []) as Array).is_empty()
		and (bad_pump2.get("chips", []) as Array).is_empty() and (bad_tide.get("chips", []) as Array).is_empty()
		and (bad_zone.get("chips", []) as Array).is_empty())

	var ws := WeatherSystem.new()
	ws.setup(null, null, reg, 1)
	ws.set_voyage_context("standard", 9, 3)
	var early_bad := false
	var seen_cold := false
	var seen_drift := false
	var seen_ghost := false
	for s: int in range(160):
		ws.set_run_seed(30000 + s)
		for d: int in range(1, 6):
			ws.draw_forecast(d)
			var id := ws.get_forecast_card_id()
			if d < 4 and (id == &"cold_snap" or id == &"ghost_tide"):
				early_bad = true
			if d < 5 and id == &"driftwood_algae":
				early_bad = true
			if d >= 4 and id == &"cold_snap":
				seen_cold = true
			if d >= 5 and id == &"driftwood_algae":
				seen_drift = true
			if d >= 4 and id == &"ghost_tide":
				seen_ghost = true
	ws.dispose()
	check("W9 新卡自然门控：寒潮 D4+、浮木 D5+、灵潮 D4+，D1-D3/D1-D4 不提前进入", not early_bad and seen_cold and seen_drift and seen_ghost)

	check("W10 are_compound_pair_compatible(cold_snap, driftwood_algae) == false", not WeatherCardRegistry.are_compound_pair_compatible(cold, drift))
	var ws2 := WeatherSystem.new()
	ws2.set_voyage_context("endless", 9, 3)
	var collision := false
	var compounds := 0
	var cold_comp := 0
	var drift_comp := 0
	for s2: int in range(1000):
		ws2.setup(null, null, reg, 50000 + s2)
		ws2.set_voyage_context("endless", 9, 3)
		ws2.draw_forecast(12)
		var ids: Array[StringName] = ws2.get_forecast_card_ids()
		if ids.size() == 2:
			compounds += 1
			if ids.has(&"cold_snap") and ids.has(&"driftwood_algae"):
				collision = true
			if ids.has(&"cold_snap"):
				cold_comp += 1
			if ids.has(&"driftwood_algae"):
				drift_comp += 1
	var pair_rejected: bool = not ws2.override_forecast_pair(&"cold_snap", &"driftwood_algae")
	ws2.dispose()
	check("W11 1000 次无尽 D12 复合抽取零 cold_snap+driftwood_algae 撞车且强行配对被拒", not collision and compounds > 0 and pair_rejected and cold_comp > 0 and drift_comp > 0)

	var clean_src := true
	for path: String in ["res://core/weather_system.gd", "res://core/weather_card_registry.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		for tok: String in WEATHER_IDS + ["randf(", "randi("]:
			if text.contains(tok):
				clean_src = false
	check("W12 WeatherSystem/注册器源码零正式天气 ID 硬编码、零裸随机函数", clean_src)

	var rs = RouteSystemScript.new()
	var rs_loaded: bool = rs.load_from_file()
	var wsr := WeatherSystem.new()
	wsr.setup(null, null, reg, 1)
	wsr.set_voyage_context("standard", 9, 3)
	wsr.override_forecast(&"calm_swell")
	var ev: Dictionary = rs.evaluate_open(2, wsr, "standard", 9)
	var cands: Array = ev.get("candidates", []) as Array
	var cand_ok: bool = cands.size() == 8
	for hid: String in HAZARD_IDS:
		if not cands.has(hid):
			cand_ok = false
	wsr.dispose()
	check("W13 RouteSystem 自动纳入全部 8 张灾害卡为险道候选", rs_loaded and bool(ev.get("open", false)) and cand_ok)


# ———————————————————————— C 组：寒潮冻舱 ————————————————————————

func _test_c_group() -> void:
	print("[C 寒潮冻舱]")
	var g: Node = _spawn(24101)
	var fl: FloodSystem = g._flood
	var w: WeatherSystem = g._weather
	w.override_forecast(&"cold_snap")
	w.activate_night(4)
	var cfg: Dictionary = w.get_cold_deck_slip_config()
	check("C1 寒潮配置只读查询暴露精确湿滑参数",
		bool(cfg.get("active", false)) and is_equal_approx(float(cfg.get("min_water_pct", 0.0)), 20.0)
		and bool(cfg.get("outer_edge_always_wet", false)) and is_equal_approx(float(cfg.get("trigger_sec", 0.0)), 2.2)
		and is_equal_approx(float(cfg.get("stun_sec", 0.0)), 0.6) and is_equal_approx(float(cfg.get("cooldown_sec", 0.0)), 3.0))

	var wet_cell: Vector2i = _find_free_slip_cell(g, true)
	fl.set_level_at(wet_cell, 25.0)
	var rt: CrewTraits.RuntimeState = CrewTraits.create_runtime(&"test_cold_runner", [])
	var slipped_early := false
	for _i: int in range(4):
		var r0: Dictionary = CrewTraits.step_moving_segment(rt, 0.5, wet_cell, fl, cfg)
		if bool(r0.get("slipped", false)):
			slipped_early = true
	var pre_timer: float = rt.get_weather_slip_timer()
	var r6: Dictionary = CrewTraits.step_moving_segment(rt, 0.5, wet_cell, fl, cfg)
	check("C2 湿舱≥20% 无防护连续移动 2.2s 精确触发 0.6s 寒潮短滑步",
		wet_cell.x >= 0 and not slipped_early and is_equal_approx(pre_timer, 2.0)
		and bool(r6.get("slipped", false)) and bool(r6.get("cold_slipped", false))
		and is_equal_approx(rt.cold_stun_remaining, 0.6) and rt.is_slip_stunned() and rt.cold_slip_count == 1)
	var avail_after_stun: float = CrewTraits.consume_stun_time(rt, 0.6)
	var cd_ok: bool = is_zero_approx(avail_after_stun) and is_equal_approx(rt.get_cold_slip_cooldown_remaining(), 3.0)
	var cooldown_slip := false
	for _j: int in range(6):
		var rc: Dictionary = CrewTraits.step_moving_segment(rt, 0.5, wet_cell, fl, cfg)
		if bool(rc.get("slipped", false)):
			cooldown_slip = true
	var after_cd_timer: float = rt.get_weather_slip_timer()
	var second_slip := false
	for _k: int in range(5):
		var rs2: Dictionary = CrewTraits.step_moving_segment(rt, 0.5, wet_cell, fl, cfg)
		if bool(rs2.get("slipped", false)) and bool(rs2.get("cold_slipped", false)):
			second_slip = true
	check("C3 寒潮滑步后进入 3.0s 冷却且冷却结束后重新累计 2.2s 才再次触发",
		cd_ok and not cooldown_slip and after_cd_timer < 0.01 and second_slip and rt.cold_slip_count == 2)

	var outer_cell: Vector2i = _find_free_slip_cell(g, true)
	fl.drain_all()
	var outer_res: Dictionary = _run_cold_segments(g, outer_cell, fl, cfg, 6)
	var dry_cfg: Dictionary = cfg.duplicate(true)
	dry_cfg["outer_edge_always_wet"] = false
	var dry_res: Dictionary = _run_cold_segments(g, outer_cell, fl, dry_cfg, 10)
	check("C4 外缘舱零水满足外缘常湿触发；关闭外缘常湿后干格 5.0s 零滑步",
		outer_cell.x >= 0 and fl.is_outer_edge_cell(outer_cell) and int(outer_res["cold_slips"]) == 1
		and int(dry_res["cold_slips"]) == 0 and float(dry_res["timer"]) < 0.01)

	var mat_cell: Vector2i = _place_card_in_free(g, &"mat_2x1")
	fl.set_level_at(mat_cell, 50.0)
	var mat_res: Dictionary = _run_cold_segments(g, mat_cell, fl, cfg, 12)
	var plat_cell: Vector2i = _find_free_slip_cell(g, false)
	g._grid.set_platform(plat_cell, true)
	var plat_immune: bool = plat_cell.x >= 0 and fl.is_flood_immune(plat_cell)
	var plat_res: Dictionary = _run_cold_segments(g, plat_cell, fl, cfg, 12)
	g._grid.set_platform(plat_cell, false)
	var trait_res: Dictionary = _run_cold_segments(g, wet_cell, fl, cfg, 12, [{"type": "flood_wade_immunity"}])
	var trait_rt: CrewTraits.RuntimeState = trait_res["runtime"]
	check("C5 防滑垫/高架平台/涉水免疫词条 5.0s 以上全程零寒潮滑步且计时清零",
		mat_cell.x >= 0 and fl.is_flood_immune(mat_cell) and int(mat_res["cold_slips"]) == 0 and float(mat_res["timer"]) < 0.01
		and plat_immune and int(plat_res["cold_slips"]) == 0 and float(plat_res["timer"]) < 0.01
		and trait_rt.has_wade_immunity and int(trait_res["cold_slips"]) == 0 and float(trait_res["timer"]) < 0.01)
	g.free()

	var g2: Node = _spawn(24102)
	var fl2: FloodSystem = g2._flood
	var w2: WeatherSystem = g2._weather
	w2.override_forecast(&"cold_snap")
	w2.activate_night(4)
	var outer_comp: FloodSystem.Compartment = _pick_outer_comp(g2)
	var pump_cell: Vector2i = _place_pump_in_comp(g2, outer_comp)
	var comp_id: int = fl2.get_compartment_id_for_cell(pump_cell)
	var eff_before: float = fl2.get_compartment_pump_efficiency_multiplier(comp_id, pump_cell)
	var drain_before: float = fl2.get_compartment_effective_pump_drain_rate(comp_id)
	check("C6 外缘舱唯一生效泵就绪且供电正常", pump_cell.x >= 0 and fl2.is_pump_cell_effective(pump_cell)
		and fl2.is_outer_edge_compartment(comp_id) and eff_before > 0.99 and drain_before > 0.0)
	_warns.clear()
	for _t1: int in range(71):
		w2.tick(0.1)
	var pump_warn: Dictionary = {}
	for item: Dictionary in w2.get_structured_warnings():
		if str(item.get("visual", "")) == "pump":
			pump_warn = item
	check("C7 寒潮水泵周期故障 5 秒空间预警（预警横幅 + 结构化预警指向生效泵）",
		_warns.has("寒潮冻浪逼近！外缘水泵即将冻停") and pump_warn.get("target_cell", Vector2i(-1, -1)) == pump_cell
		and float(pump_warn.get("remaining_sec", 0.0)) <= 5.01 and float(pump_warn.get("remaining_sec", 0.0)) > 0.0)
	for _t2: int in range(30):
		w2.tick(0.1)
		if fl2.has_impaired_pump():
			break
	var imp: Dictionary = fl2.get_pump_impairment(pump_cell)
	var eff_after: float = fl2.get_compartment_pump_efficiency_multiplier(comp_id, pump_cell)
	var drain_after: float = fl2.get_compartment_effective_pump_drain_rate(comp_id)
	check("C8 外缘生效泵结霜后冻停（-100%，16s 持续/1.5s 清理读条）",
		str(imp.get("kind", "")) == "frost" and str(imp.get("label", "")) == "结霜冻停"
		and str(imp.get("action_label", "")) == "敲冰" and is_equal_approx(float(imp.get("efficiency_penalty", 0.0)), 1.0)
		and is_equal_approx(float(imp.get("remaining_sec", 0.0)), 16.0) and is_equal_approx(float(imp.get("clear_hold_sec", 0.0)), 1.5)
		and is_equal_approx(eff_after, 0.0) and is_equal_approx(drain_after, 0.0))
	fl2.advance(15.0)
	var still_15: bool = fl2.is_pump_impaired(pump_cell)
	fl2.advance(1.0)
	var cleared_16: bool = not fl2.is_pump_impaired(pump_cell)
	var eff_rec: float = fl2.get_compartment_pump_efficiency_multiplier(comp_id, pump_cell)
	var drain_rec: float = fl2.get_compartment_effective_pump_drain_rate(comp_id)
	check("C9 结霜 16s 自动恢复满效", still_15 and cleared_16 and is_equal_approx(eff_rec, eff_before) and is_equal_approx(drain_rec, drain_before))

	fl2.apply_pump_impairment(pump_cell, "frost", "结霜降效", "敲冰", 0.40, 12.0, 1.5, false, [], [])
	var stand_cell: Vector2i = _find_adjacent_stand(g2, pump_cell)
	g2._player.relocate_to_cell(stand_cell)
	g2._player.set_active(true)
	var intent: Dictionary = g2._player.resolve_interact_intent(g2._hazards)
	g2._view._update_interact_prompt()
	g2._view._process(0.0)
	check("C10 受阻水泵状态徽标（结霜降效）与 [E] 敲冰提示可见",
		stand_cell.x >= 0 and str(intent.get("kind", "")) == "pump_clear" and intent.get("cell", Vector2i(-1, -1)) == pump_cell
		and str(intent.get("label", "")) == "[E] 敲冰"
		and g2._view.is_interact_prompt_visible() and g2._view.get_interact_prompt_text().contains("[E] 敲冰")
		and g2._view.get_pump_impairment_badge_count() >= 1
		and g2._view.get_pump_impairment_badge_text(pump_cell) == "结霜降效"
		and g2._view.is_pump_impairment_badge_visible(pump_cell))
	var h1: bool = g2._player.execute_prioritized_interact(0.75, g2._hazards)
	var mid_progress: float = float(fl2.get_pump_impairment(pump_cell).get("clear_progress", 0.0))
	var h2: bool = g2._player.execute_prioritized_interact(0.75, g2._hazards)
	var eff_hold: float = fl2.get_compartment_pump_efficiency_multiplier(comp_id, pump_cell)
	check("C11 长按 E 1.5s 立刻满效恢复且 0.75s 进度精确 50%",
		h1 and h2 and is_equal_approx(mid_progress, 0.5) and not fl2.is_pump_impaired(pump_cell)
		and is_equal_approx(eff_hold, eff_before) and is_equal_approx(fl2.get_compartment_effective_pump_drain_rate(comp_id), drain_before))
	g2.free()


# ———————————————————————— D 组：浮木缠藻与无损格挡 ————————————————————————

func _test_d_group() -> void:
	print("[D 浮木缠藻与无损格挡]")
	var guard_traits: Array = ["window_buffer"]
	var guard_zones: Array = ["external_mount"]

	var g: Node = _spawn(24111)
	var fl: FloodSystem = g._flood
	var comp: FloodSystem.Compartment = _pick_outer_comp(g)
	var pump_cell: Vector2i = _place_pump_in_comp(g, comp)
	var comp_id: int = fl.get_compartment_id_for_cell(pump_cell)
	var eff0: float = fl.get_compartment_pump_efficiency_multiplier(comp_id, pump_cell)
	var drain0: float = fl.get_compartment_effective_pump_drain_rate(comp_id)
	var res_algae: Dictionary = fl.apply_pump_impairment(pump_cell, "algae", "缠藻堵转", "清藻", 0.70, 16.0, 1.5, true, guard_traits, guard_zones)
	var eff_algae: float = fl.get_compartment_pump_efficiency_multiplier(comp_id, pump_cell)
	check("D1 无防护生效泵缠藻降效 -70%", pump_cell.x >= 0 and bool(res_algae.get("applied", false)) and not bool(res_algae.get("blocked", false))
		and is_equal_approx(eff_algae, eff0 * 0.30) and is_equal_approx(fl.get_compartment_effective_pump_drain_rate(comp_id), drain0 * 0.30))
	fl.clear_all_pump_impairments()

	var crate_cell: Vector2i = Vector2i(-1, -1)
	for c: Vector2i in _free_cabin_cells(g, comp):
		if g._flood.get_compartment_id_for_cell(c) == comp_id and _place_card(g, &"crate_1x1", c):
			crate_cell = c
			break
	if crate_cell.x >= 0:
		fl.rebuild_topology()
		fl.refresh_power_distribution_if_dirty()
	var crate_occ_id: int = g._grid.get_occupant_id_at(crate_cell) if crate_cell.x >= 0 else g._grid.NO_OCCUPANT
	var res_crate: Dictionary = fl.apply_pump_impairment(pump_cell, "algae", "缠藻堵转", "清藻", 0.70, 16.0, 1.5, true, guard_traits, guard_zones)
	check("D2 同舱防撞箱（window_buffer）格挡成功且不被消耗",
		crate_cell.x >= 0 and crate_occ_id != g._grid.NO_OCCUPANT and bool(res_crate.get("blocked", false))
		and not bool(res_crate.get("applied", false)) and not fl.has_impaired_pump()
		and g._grid.get_occupant_id_at(crate_cell) == crate_occ_id and g._grid.is_occupied(crate_cell)
		and is_equal_approx(fl.get_compartment_pump_efficiency_multiplier(comp_id, pump_cell), eff0))
	g.free()

	var g2: Node = _spawn(24112)
	# 本段验证浮筒防护，先满足建造世代。
	g2._view.hull_tiers.unlocked_tier_index = 2
	var fl2: FloodSystem = g2._flood
	var comp2: FloodSystem.Compartment = _pick_outer_comp(g2)
	var pump2: Vector2i = _place_pump_in_comp(g2, comp2)
	var cid2: int = fl2.get_compartment_id_for_cell(pump2)
	var eff2: float = fl2.get_compartment_pump_efficiency_multiplier(cid2, pump2)
	var pontoon_cell: Vector2i = Vector2i(-1, -1)
	for slot: Vector2i in g2._ops.get_external_mount_slots():
		if _place_card(g2, &"outrigger_pontoon_1x1", slot):
			pontoon_cell = slot
			break
	if pontoon_cell.x >= 0:
		fl2.rebuild_topology()
		fl2.refresh_power_distribution_if_dirty()
	var pont_occ_id: int = g2._grid.get_occupant_id_at(pontoon_cell) if pontoon_cell.x >= 0 else g2._grid.NO_OCCUPANT
	var phys2: ShipPhysics = g2._ops.physics
	var res_pont: Dictionary = fl2.apply_pump_impairment(pump2, "algae", "缠藻堵转", "清藻", 0.70, 16.0, 1.5, true, guard_traits, guard_zones)
	check("D3 外侧外挂防浪浮筒（external_mount）格挡成功且不被消耗",
		pump2.x >= 0 and pontoon_cell.x >= 0 and pont_occ_id != g2._grid.NO_OCCUPANT
		and phys2.has_external_mount_with_zone("external_mount", "")
		and bool(res_pont.get("blocked", false)) and not bool(res_pont.get("applied", false)) and not fl2.has_impaired_pump()
		and g2._grid.get_occupant_id_at(pontoon_cell) == pont_occ_id and g2._grid.is_occupied(pontoon_cell)
		and is_equal_approx(fl2.get_compartment_pump_efficiency_multiplier(cid2, pump2), eff2))
	g2.free()

	var g3: Node = _spawn(24113)
	var fl3: FloodSystem = g3._flood
	var comp3: FloodSystem.Compartment = _pick_outer_comp(g3)
	var pump3: Vector2i = _place_pump_in_comp(g3, comp3)
	var stand3: Vector2i = _find_adjacent_stand(g3, pump3)
	g3._player.relocate_to_cell(stand3)
	g3._player.set_active(true)
	fl3.set_level_at(stand3, 30.0)
	fl3.apply_pump_impairment(pump3, "algae", "缠藻堵转", "清藻", 0.70, 16.0, 1.5, false, [], [])
	g3._hazards.set_phase(GameCycle.Phase.NIGHT)
	var leak_ok: bool = g3._hazards.spawn_at(&"leak", stand3)
	var intent_hazard: Dictionary = g3._player.resolve_interact_intent(g3._hazards)
	var hazard_first: bool = bool(leak_ok) and str(intent_hazard.get("kind", "")) == "hazard"
	g3._hazards.clear_all_hazards()
	fl3.clear_leaks()
	var intent_pump: Dictionary = g3._player.resolve_interact_intent(g3._hazards)
	var pump_before_bail: bool = str(intent_pump.get("kind", "")) == "pump_clear" and str(intent_pump.get("label", "")) == "[E] 清藻"
	fl3.set_level_at(stand3, 70.0)
	fl3.advance(0.1)
	var tripped: bool = fl3.is_power_tripped()
	var breaker_states: Array[Vector2i] = fl3.get_breaker_cells()
	var breaker_cell: Vector2i = Vector2i(-1, -1)
	if not breaker_states.is_empty():
		for off: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 0)]:
			var bc: Vector2i = breaker_states[0] + off
			if g3._grid.has_cabin(bc):
				breaker_cell = bc
				break
	if breaker_cell.x >= 0:
		g3._player.relocate_to_cell(breaker_cell)
	var intent_breaker: Dictionary = g3._player.resolve_interact_intent(g3._hazards)
	var breaker_first: bool = tripped and str(intent_breaker.get("kind", "")) == "breaker"
	fl3.clear_all_pump_impairments()
	fl3.drain_all()
	fl3.set_level_at(stand3, 30.0)
	g3._player.relocate_to_cell(stand3)
	var intent_bail: Dictionary = g3._player.resolve_interact_intent(g3._hazards)
	check("D4 船长 E 严格优先：合闸 ≈ 危机 > 清藻 > 舀水",
		stand3.x >= 0 and hazard_first and pump_before_bail and breaker_first and str(intent_bail.get("kind", "")) == "bail")
	g3.free()

	var g4: Node = _spawn(24114)
	_ensure_two_compartments(g4)
	var fl4: FloodSystem = g4._flood
	var w4: WeatherSystem = g4._weather
	var crew4: CrewSystem = g4._crew
	crew4.unlock_all_slots()
	crew4.recruit_companion(&"sakuya")
	var comps4: Array = fl4.get_compartments()
	var target4: FloodSystem.Compartment = null
	var pump4: Vector2i = Vector2i(-1, -1)
	for cc: FloodSystem.Compartment in comps4:
		var ptest: Vector2i = _place_pump_in_comp(g4, cc)
		if ptest.x >= 0:
			target4 = cc
			pump4 = ptest
			break
	var far_cell4: Vector2i = Vector2i(-1, -1)
	var far_dist4 := -1
	for cc2: FloodSystem.Compartment in comps4:
		if target4 == null or cc2.id == target4.id:
			continue
		for c2: Vector2i in _free_cabin_cells(g4, cc2):
			var dd := 999999
			for tc: Vector2i in target4.cells:
				dd = mini(dd, absi(c2.x - tc.x) + absi(c2.y - tc.y))
			if dd > far_dist4:
				far_dist4 = dd
				far_cell4 = c2
	w4.override_forecast(&"dense_fog")
	g4._cycle.force_next_phase()
	fl4.apply_pump_impairment(pump4, "algae", "缠藻堵转", "清藻", 0.70, 16.0, 1.5, false, [], [])
	var cstate4: CrewSystem.CompanionState = crew4.get_companions()[0]
	cstate4.cell = far_cell4
	if far_cell4.x >= 0:
		cstate4.world_pos = crew4._cell_center(far_cell4)
	cstate4.path.clear()
	cstate4.task_kind = CrewSystem.ACTION_IDLE
	var fog_ignored: bool = not crew4._try_assign_pump_clear(cstate4, {})
	w4.deactivate_night()
	fl4.apply_pump_impairment(pump4, "algae", "缠藻堵转", "清藻", 0.70, 16.0, 1.5, false, [], [])
	cstate4.cell = far_cell4
	cstate4.path.clear()
	cstate4.task_kind = CrewSystem.ACTION_IDLE
	var clear_ok: bool = crew4._try_assign_pump_clear(cstate4, {})
	var assigned_clear: bool = clear_ok and cstate4.task_kind == CrewSystem.ACTION_CLEAR_PUMP and cstate4.target_cell == pump4
	check("D5 同伴自主清藻遵守浓雾视野限制、无雾时可自主分配", pump4.x >= 0 and far_cell4.x >= 0 and far_dist4 > 4 and fog_ignored and assigned_clear)
	g4.free()

	var g5: Node = _spawn(24115)
	_ensure_two_compartments(g5)
	var fl5: FloodSystem = g5._flood
	var w5: WeatherSystem = g5._weather
	var crew5: CrewSystem = g5._crew
	crew5.unlock_all_slots()
	crew5.recruit_companion(&"sakuya")
	var target5: FloodSystem.Compartment = null
	var pump5: Vector2i = Vector2i(-1, -1)
	for cc5: FloodSystem.Compartment in fl5.get_compartments():
		var pt5: Vector2i = _place_pump_in_comp(g5, cc5)
		if pt5.x >= 0:
			target5 = cc5
			pump5 = pt5
			break
	var far5: Vector2i = _pick_far_cell_other_comp(g5, target5)
	w5.override_forecast(&"dense_fog")
	g5._cycle.force_next_phase()
	fl5.apply_pump_impairment(pump5, "algae", "缠藻堵转", "清藻", 0.70, 16.0, 1.5, false, [], [])
	var cstate5: CrewSystem.CompanionState = crew5.get_companions()[0]
	cstate5.cell = far5
	if far5.x >= 0:
		cstate5.world_pos = crew5._cell_center(far5)
	cstate5.path.clear()
	cstate5.task_kind = CrewSystem.ACTION_IDLE
	var focus_ok: bool = false
	if target5 != null and not target5.cells.is_empty():
		focus_ok = bool(g5.request_emergency_command("focus", target5.cells[0]).get("ok", false))
	crew5._assign_tasks()
	var focus_assigned: bool = focus_ok and cstate5.task_kind == CrewSystem.ACTION_CLEAR_PUMP and cstate5.target_cell == pump5 and g5.get_emergency_command_members().has("sakuya")
	check("D6 21b 重点抢险收集受阻水泵并可穿透浓雾指派清藻", pump5.x >= 0 and far5.x >= 0 and focus_assigned)
	g5.free()

	var g6: Node = _spawn(24116)
	_ensure_two_compartments(g6)
	var fl6: FloodSystem = g6._flood
	var w6: WeatherSystem = g6._weather
	var crew6: CrewSystem = g6._crew
	crew6.unlock_all_slots()
	crew6.recruit_companion(&"sakuya")
	var target6: FloodSystem.Compartment = _pick_any_comp_with_free(g6, true)
	var pump6: Vector2i = _place_pump_in_comp(g6, target6, true)
	var covered6: bool = pump6.x >= 0 and fl6.is_cell_power_covered(pump6)
	var far6: Vector2i = _pick_far_cell_other_comp(g6, target6)
	w6.override_forecast(&"dense_fog")
	g6._cycle.force_next_phase()
	if pump6.x >= 0 and covered6:
		fl6.apply_pump_impairment(pump6, "frost", "结霜降效", "敲冰", 0.40, 12.0, 1.5, false, [], [])
	var cstate6: CrewSystem.CompanionState = crew6.get_companions()[0]
	cstate6.cell = far6
	if far6.x >= 0:
		cstate6.world_pos = crew6._cell_center(far6)
	cstate6.path.clear()
	cstate6.task_kind = CrewSystem.ACTION_IDLE
	var power_res: Dictionary = g6.request_emergency_command("power", null)
	crew6._assign_tasks()
	var power_assigned: bool = bool(power_res.get("ok", false)) and covered6 and cstate6.task_kind == CrewSystem.ACTION_CLEAR_PUMP and cstate6.target_cell == pump6 and g6.get_emergency_command_members().has("sakuya")
	check("D7 21b 应急保电收集供电保护范围内受阻水泵并可穿透浓雾指派清藻", pump6.x >= 0 and covered6 and far6.x >= 0 and power_assigned)
	g6.free()


func _pick_far_cell_other_comp(g: Node, target: FloodSystem.Compartment) -> Vector2i:
	if target == null:
		return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var best_d := -1
	for cc: FloodSystem.Compartment in g._flood.get_compartments():
		if cc.id == target.id:
			continue
		for c: Vector2i in _free_cabin_cells(g, cc):
			var dd := 999999
			for tc: Vector2i in target.cells:
				dd = mini(dd, absi(c.x - tc.x) + absi(c.y - tc.y))
			if dd > best_d:
				best_d = dd
				best = c
	return best


# ———————————————————————— G 组：鬼火灵潮 ————————————————————————

func _test_g_group() -> void:
	print("[G 鬼火灵潮]")
	var g: Node = _spawn(24121)
	var fl: FloodSystem = g._flood
	var phys: ShipPhysics = g._ops.physics
	var w: WeatherSystem = g._weather
	var orig_mult: float = phys.get_sink_pressure_mult()
	var up_comp: FloodSystem.Compartment = _ensure_upper_compartment(g)
	var comp0: FloodSystem.Compartment = null
	for cc: FloodSystem.Compartment in fl.get_compartments():
		if not cc.cells.is_empty() and fl.get_cell_deck_index(cc.cells[0]) == 0:
			comp0 = cc
			break
	var leak0: Vector2i = comp0.cells[0] if comp0 != null else Vector2i(-1, -1)
	var leak1: Vector2i = up_comp.cells[0] if up_comp != null and not up_comp.cells.is_empty() else Vector2i(-1, -1)
	# G1/G2：湿吃水抬升（50% 水）
	if comp0 != null:
		fl.set_level_at(leak0, 50.0)
	phys.update_water(fl.get_compartments(), fl.get_stat_modifier_stack())
	var base_ratio: float = phys.load_ratio
	var base_ff: float = phys.flood_fraction
	w.override_forecast(&"ghost_tide")
	w.activate_night(4)
	phys.update_water(fl.get_compartments(), fl.get_stat_modifier_stack())
	check("G1 鬼火灵潮激活后天气压舱 1.35 且原难度压舱系数保留",
		is_equal_approx(phys.get_weather_sink_pressure_mult(), 1.35) and is_equal_approx(phys.get_sink_pressure_mult(), orig_mult))
	check("G2 湿吃水与下沉占比显著抬升", phys.load_ratio > base_ratio + 0.05 and phys.flood_fraction > base_ff + 0.1)

	# 归零水位稳定在正常吃水档后，验证底舱 +25% / 二层不变
	w.deactivate_night()
	fl.drain_all()
	phys.update_water(fl.get_compartments(), fl.get_stat_modifier_stack())
	var base_rate0: float = fl.get_compartment_effective_leak_inflow_rate(comp0.id, leak0) if comp0 != null else -1.0
	var base_rate1: float = fl.get_compartment_effective_leak_inflow_rate(up_comp.id, leak1) if up_comp != null else -1.0
	w.activate_night(4)
	phys.update_water(fl.get_compartments(), fl.get_stat_modifier_stack())
	var rate0: float = fl.get_compartment_effective_leak_inflow_rate(comp0.id, leak0) if comp0 != null else -1.0
	check("G3 底舱（Deck 0）破口进水 +35%", comp0 != null and is_equal_approx(rate0, minf(base_rate0 * 1.35, 5.0)))
	var up_ok := false
	if up_comp != null:
		var rate1: float = fl.get_compartment_effective_leak_inflow_rate(up_comp.id, leak1)
		up_ok = is_equal_approx(rate1, base_rate1)
	check("G4 二层舱（Deck 1+）破口进水率保持原值", up_comp != null and up_ok)

	w.deactivate_night()
	w.set_voyage_context("endless", 9, 3)
	var pair_ok: bool = w.override_forecast_pair(&"ghost_tide", &"thunderstorm")
	w.activate_night(12)
	phys.update_water(fl.get_compartments(), fl.get_stat_modifier_stack())
	var rate0c: float = fl.get_compartment_effective_leak_inflow_rate(comp0.id, leak0) if comp0 != null else -1.0
	check("G5 复合夜自动降档为压舱 1.25 / 底舱进水 +25%",
		pair_ok and w.is_compound_active() and is_equal_approx(phys.get_weather_sink_pressure_mult(), 1.25)
		and is_equal_approx(rate0c, minf(base_rate0 * 1.25, 5.0)))
	w.deactivate_night()
	phys.update_water(fl.get_compartments(), fl.get_stat_modifier_stack())
	var rate0_end: float = fl.get_compartment_effective_leak_inflow_rate(comp0.id, leak0) if comp0 != null else -1.0
	check("G6 离夜后压舱乘数与底舱进水修饰 100% 归零",
		is_equal_approx(phys.get_weather_sink_pressure_mult(), 1.0) and is_equal_approx(phys.get_sink_pressure_mult(), orig_mult)
		and is_equal_approx(rate0_end, base_rate0))
	g.free()


# ———————————————————————— A 组：账本、冻结与字库 ————————————————————————

func _collect_files(dir_path: String, suffix: String, out: Array[String]) -> void:
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var entry: String = d.get_next()
	while entry != "":
		if entry != "." and entry != ".." and not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if d.current_is_dir():
				_collect_files(full, suffix, out)
			elif entry.ends_with(suffix):
				out.append(full)
		entry = d.get_next()
	d.list_dir_end()


func _extract_gd_literals(text: String) -> Array[String]:
	var out: Array[String] = []
	var i: int = 0
	var n: int = text.length()
	while i < n:
		var ch: String = text[i]
		if ch == "#":
			while i < n and text[i] != "\n":
				i += 1
		elif text.substr(i, 3) == "\"\"\"" or text.substr(i, 3) == "'''":
			var q3: String = text.substr(i, 3)
			var j3: int = text.find(q3, i + 3)
			if j3 < 0:
				break
			out.append(text.substr(i + 3, j3 - i - 3))
			i = j3 + 3
		elif ch == "\"" or ch == "'":
			var q1: String = ch
			i += 1
			var buf: String = ""
			while i < n and text[i] != q1:
				if text[i] == "\\" and i + 1 < n:
					var nx: String = text[i + 1]
					if nx == "n":
						buf += "\n"
					elif nx == "t":
						buf += "\t"
					else:
						buf += nx
					i += 2
				else:
					buf += text[i]
					i += 1
			out.append(buf)
			i += 1
		else:
			i += 1
	return out


func _test_a_group() -> void:
	print("[A 账本、冻结与字库]")
	var g: Node = _spawn(24131)
	g._ledger.call("refresh_now")
	var rows: Array = g._ledger.call("get_cached_rows")
	var groups: Dictionary = {}
	var row8: Dictionary = {}
	for row: Dictionary in rows:
		groups[str(row.get("group", ""))] = true
		if int(row.get("index", -1)) == 8:
			row8 = row
	var v8: String = str(row8.get("value", ""))
	var d8: String = str(row8.get("detail", ""))
	check("A1 账本保持 7 组 28 行且第 8 行保持设施增益/船舷排水分流效率/最终效率契约",
		rows.size() == 28 and groups.size() == 7
		and v8.contains("设施增益") and v8.contains("船舷排水分流效率") and v8.contains("最终效率")
		and not (v8 + d8).to_lower().contains("vol") and not (v8 + d8).contains("电网负担"))
	g.free()

	var sha_ok := true
	for rel: String in FROZEN_SHA.keys():
		if FileAccess.get_sha256("res://" + rel) != str(FROZEN_SHA[rel]):
			sha_ok = false
	check("A2 8 个未解冻历史冻结文件 SHA256 逐字节一致", sha_ok)

	var fonts: Array[FontFile] = []
	for fn: String in FONT_NAMES:
		var ff := FontFile.new()
		var err: int = ff.load_dynamic_font(ProjectSettings.globalize_path("res://assets/fonts/" + fn))
		if err == OK:
			fonts.append(ff)
	var chars: Dictionary = {}
	var json_files: Array[String] = []
	_collect_files("res://data", ".json", json_files)
	for jp: String in json_files:
		var txt: String = FileAccess.get_file_as_string(jp)
		for i: int in range(txt.length()):
			var code: int = txt.unicode_at(i)
			if code >= 32 and code != 127:
				chars[code] = true
	var gd_files: Array[String] = []
	for dir_p: String in ["res://core", "res://scenes", "res://entities"]:
		_collect_files(dir_p, ".gd", gd_files)
	for gp: String in gd_files:
		for lit: String in _extract_gd_literals(FileAccess.get_file_as_string(gp)):
			for i2: int in range(lit.length()):
				var code2: int = lit.unicode_at(i2)
				if code2 >= 32 and code2 != 127:
					chars[code2] = true
	var missing_report: Dictionary = {}
	var all_clean: bool = fonts.size() == 4
	for fi: int in range(fonts.size()):
		var miss: Array[String] = []
		for code_var: Variant in chars.keys():
			if not fonts[fi].has_char(int(code_var)):
				miss.append(String.chr(int(code_var)))
		miss.sort()
		missing_report[FONT_NAMES[fi]] = miss
		if not miss.is_empty():
			all_clean = false
	print("B24B_FONT_SCAN chars=%d missing=%s" % [chars.size(), JSON.stringify(missing_report)])
	check("A3 四字库 FontFile.has_char 全仓 JSON + 生产 GD 字面量 missing=[]", all_clean)

	var need_rx := RegEx.new()
	need_rx.compile("\\[需[^\\]]*\\]")
	var ev_jsons: Array[String] = []
	_collect_files("res://data/events", ".json", ev_jsons)
	var total_need: int = 0
	for jp2: String in ev_jsons:
		total_need += need_rx.search_all(FileAccess.get_file_as_string(jp2)).size()
	check("A4 全库 [需...] 提示严格维持 48 条（34 + 14 新登船卡）", total_need == 48)

	var leaks: Array[String] = []
	var prod_gd: Array[String] = []
	for dir_p2: String in ["res://core", "res://scenes", "res://entities"]:
		_collect_files(dir_p2, ".gd", prod_gd)
	var facility_ids: Array[String] = ["crate_1x1", "outrigger_pontoon_1x1", "mat_2x1", "pump_1x1"]
	var facility_scope: Array[String] = [
		"res://core/weather_system.gd", "res://core/weather_card_registry.gd", "res://core/flood_system.gd",
		"res://core/ship_physics.gd", "res://core/crew_traits.gd", "res://core/crew_system.gd",
		"res://core/emergency_command_system.gd", "res://core/grid_view.gd", "res://core/route_system.gd",
		"res://entities/player/player.gd", "res://scenes/m2_sandbox.gd", "res://scenes/sea_ecology.gd",
	]
	var new_weather_ids: Array[String] = ["cold_snap", "driftwood_algae", "ghost_tide"]
	for gp2: String in prod_gd:
		var raw_txt: String = FileAccess.get_file_as_string(gp2)
		var code_lines: Array[String] = []
		for ln: String in raw_txt.split("\n"):
			var trimmed: String = ln.strip_edges()
			if not trimmed.begins_with("#"):
				code_lines.append(ln)
		var code_txt: String = "\n".join(code_lines)
		for wid: String in new_weather_ids:
			if code_txt.contains(wid):
				leaks.append("%s:%s" % [gp2, wid])
		if facility_scope.has(gp2):
			for fid: String in facility_ids:
				if code_txt.contains(fid):
					leaks.append("%s:%s" % [gp2, fid])
		if gp2 in ["res://core/weather_system.gd", "res://core/weather_card_registry.gd", "res://core/route_system.gd"]:
			for wid2: String in WEATHER_IDS:
				if code_txt.contains(wid2):
					leaks.append("%s:%s" % [gp2, wid2])
	print("B24B_A5 leaks=%s" % str(leaks.slice(0, 12)))
	check("A5 生产 .gd 零新增天气 ID / 设施 ID 硬编码", leaks.is_empty())
