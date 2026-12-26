extends Node
## 《TouhouArk》v0.2 第 21 棒 21a-2 稳性物理/垂直重心/排水分流/按露天列计雨专项自检（S01–S20）。

const TOL := 0.0005
const SANDBOX_PATH := "res://scenes/m2_sandbox.tscn"

var _passed := 0
var _failed := 0


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + label)


func _run() -> void:
	await get_tree().process_frame
	_s01_opening_dry_draft()
	_s02_standard_ship_old_curve()
	_s03_to_s05_vertical_and_pontoons()
	_s06_mirror_invariance()
	_s07_cross_deck_float_split()
	_s08_s12_pump_group_diversion()
	_s13_s14_rain_exposed_columns()
	_s15_wide_surcharge_quotes()
	_s16_keel_pillars_wave()
	_s17_legacy_pump_refund()
	await _s18_ledger_income_cap()
	_s19_move_with_water_conservation()
	await _s20_save_roundtrip_and_ui_text()
	await _s21_pump_facility_ledger()
	_s08_ai_diversion_choice_e2e()
	_s15_upper_lower_span_quote_live()
	_s07_roof_pontoon_mass_conservation()
	_s20_preview_bounds_and_replacement()
	await _s20_4f_soft_warning_nonblocking()
	await _s20_terminal_water_vs_load_text()
	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# ———————————————————— 通用夹具 ————————————————————

func _build_world(bottom_cols: int, deck_count: int = 1, widths: Array = [], with_breaker: bool = false) -> Dictionary:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m1_config.json")
	cfg.merge(ConfigLoader.load_dict("res://data/m2_config.json"), true)
	ShipPhysics.configure(cfg)
	var grid := GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops := M2DeckOps.new()
	ops.setup(grid, cfg, true)
	ops.build_initial_world(cfg)
	var guard := 0
	while ops.get_built_columns(0).size() < bottom_cols and guard < 120:
		guard += 1
		var progressed := false
		for x in range(1, grid.width - 1):
			if ops.check_expand_deck(0, x) == M2DeckOps.OK:
				ops.apply_expand_deck(0, x, false)
				progressed = true
				break
		if not progressed:
			break
	var bottom_list := ops.get_built_columns(0)
	for d in range(1, deck_count):
		var deck: M2DeckOps.DeckInfo = ops.get_decks()[d]
		var want: int = bottom_cols if widths.is_empty() else int(widths[d])
		var start := maxi(0, int(floor(float(bottom_list.size() - want) / 2.0)))
		var chosen: Array[int] = []
		for i in range(start, mini(bottom_list.size(), start + want)):
			chosen.append(bottom_list[i])
		for x in chosen:
			ops.apply_build_upper_deck(d, x, false)
		var lower: M2DeckOps.DeckInfo = ops.get_decks()[d - 1]
		for lx in chosen:
			if ops.apply_build_ladder(Vector2i(lx, lower.window_row)):
				break
	if with_breaker:
		ops.place_initial_breaker_box(cfg)
	var flood := FloodSystem.new()
	flood.setup(grid, ops)
	flood.set_phase(GameCycle.Phase.NIGHT)
	return {"grid": grid, "ops": ops, "flood": flood, "cfg": cfg}


static var _card_catalog_cache: Dictionary = {}


func _card_def(block_id: StringName) -> BlockDefinition:
	if _card_catalog_cache.is_empty():
		var m2c: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
		var extras: Array = (m2c.get("blocks_extra", []) as Array).duplicate(true)
		extras.append_array(BlockCatalog.furniture_data().get("milestone_blocks", []) as Array)
		_card_catalog_cache = BlockCatalog.load_all(BlockCatalog.DEFAULT_PATH, m2c.get("blocks", {}), extras)
	return BlockCatalog.get_definition(_card_catalog_cache, block_id)


func _close_world(w: Dictionary) -> void:
	var f: FloodSystem = w.get("flood") as FloodSystem
	if f != null:
		f.dispose()
	w.clear()


func _place_card_at(w: Dictionary, block_id: StringName, cell: Vector2i, ignore_type: bool = false) -> int:
	var grid: GridModel = w["grid"]
	var ops: M2DeckOps = w["ops"]
	var card: BlockDefinition = _card_def(block_id)
	if card == null:
		return GridModel.NO_OCCUPANT
	var step := ops.furniture_step(card)
	var origin := FurnitureSpace.placement_origin(ops, cell, card)
	var traits: Array[String] = []
	for t: Variant in card.traits:
		traits.append(str(t))
	return grid.place_occupant(origin, card.occupied_size(), card.blocking, card.speed_multiplier, block_id, card.slot_layer, traits, step, ignore_type)


func _find_place_on_deck(w: Dictionary, block_id: StringName, deck_index: int) -> Vector2i:
	var grid: GridModel = w["grid"]
	var ops: M2DeckOps = w["ops"]
	var card: BlockDefinition = _card_def(block_id)
	var deck: M2DeckOps.DeckInfo = ops.get_decks()[deck_index]
	for x in ops.get_built_columns(deck_index):
		var foot_cell := Vector2i(x, deck.floor_row)
		var origin := FurnitureSpace.placement_origin(ops, foot_cell, card)
		if FurnitureSpace.check(grid, ops, origin, card) == M2DeckOps.OK and grid.get_occupant_id_at(origin) == GridModel.NO_OCCUPANT:
			return foot_cell
	return Vector2i(-1, -1)


func _place_in_compartment(w: Dictionary, comp: FloodSystem.Compartment, block_id: StringName) -> Vector2i:
	var grid: GridModel = w["grid"]
	var ops: M2DeckOps = w["ops"]
	var card: BlockDefinition = _card_def(block_id)
	var size := card.occupied_size()
	var step := ops.furniture_step(card)
	var foots: Array[Vector2i] = []
	for c: Vector2i in comp.cells:
		var deck: M2DeckOps.DeckInfo = ops.get_deck_at_row(c.y)
		if deck != null and c.y == deck.floor_row and grid.floor_cell(c) == c and not foots.has(c):
			foots.append(c)
	foots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x if a.x != b.x else a.y < b.y)
	for fcell: Vector2i in foots:
		var origin := FurnitureSpace.placement_origin(ops, fcell, card)
		var ok_space := true
		for dx in range(size.x):
			for dy in range(size.y):
				var p := origin + Vector2i(dx, dy * step)
				if not comp.cells.has(p) or grid.get_occupant_id_at(p) != GridModel.NO_OCCUPANT:
					ok_space = false
		if not ok_space:
			continue
		if FurnitureSpace.check(grid, ops, origin, card) != M2DeckOps.OK:
			continue
		var traits: Array[String] = []
		for t: Variant in card.traits:
			traits.append(str(t))
		var id := grid.place_occupant(origin, size, card.blocking, card.speed_multiplier, block_id, card.slot_layer, traits, step)
		if id != GridModel.NO_OCCUPANT:
			return origin
	return Vector2i(-1, -1)


func _place_pump_in_comp(w: Dictionary, comp: FloodSystem.Compartment, twin: bool) -> Vector2i:
	return _place_in_compartment(w, comp, &"kappa_twin_turbopump_2x1" if twin else &"pump_1x1")


func _comp_vol_total(flood: FloodSystem) -> float:
	return flood.get_ship_water_volume()


func _ensure_powered(w: Dictionary) -> void:
	var grid: GridModel = w["grid"]
	var ops: M2DeckOps = w["ops"]
	var flood: FloodSystem = w["flood"]
	var card: BlockDefinition = _card_def(&"donation_box_1x1")
	for _iter in range(24):
		flood.rebuild_topology()
		flood.refresh_power_distribution_if_dirty()
		var bad: Array[Vector2i] = []
		for lc: Vector2i in flood.get_load_cells():
			if flood.is_pump_cell_redundant(lc):
				continue
			if flood.is_pump_cell_effective(lc) and flood.power_status(lc) != "":
				bad.append(lc)
		if bad.is_empty():
			return
		var placed_any := false
		for pc: Vector2i in bad:
			var cands: Array[Vector2i] = []
			for dx in range(-2, 3):
				for dy in range(-1, 2):
					cands.append(Vector2i(pc.x + dx, pc.y + dy))
			for c: Vector2i in cands:
				if not grid.is_in_bounds(c) or grid.get_occupant_id_at(c) != GridModel.NO_OCCUPANT:
					continue
				if not ops.is_built_column_at(c) or c.y != grid.floor_cell(c).y:
					continue
				if grid.ladders.has(c) or grid.ladders.has(Vector2i(c.x, c.y - 1)):
					continue
				var traits: Array[String] = []
				for t: Variant in card.traits:
					traits.append(str(t))
				var id := grid.place_occupant(c, Vector2i.ONE, false, 1.0, &"donation_box_1x1", GridModel.SLOT_FLOOR_SOLID, traits)
				if id != GridModel.NO_OCCUPANT:
					placed_any = true
					break
		if not placed_any:
			return


# ———————————————————— S01–S07 干重与垂直重心 ————————————————————

func _s01_opening_dry_draft() -> void:
	var g: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g)
	var p: ShipPhysics = g._ops.physics
	var pct := p.dry_draft_ratio * 100.0
	_check("S01 4x1 开局干吃水 28.436%%（正常，重心平稳）",
		absf(pct - 28.436) <= TOL and p.tier.id == "normal" and p.get_stability_label() == "重心平稳" and is_equal_approx(p.get_dry_weight(), 11.0) and is_equal_approx(p.get_reserve_buoyancy(), 28.0))
	g.free()


func _s02_standard_ship_old_curve() -> void:
	var w := _build_world(8, 2)
	var grid: GridModel = w["grid"]
	var ops: M2DeckOps = w["ops"]
	# 常规家具放在 1~2 层（力臂 0）
	_place_card_at(w, &"pump_1x1", Vector2i(ops.get_built_columns(0)[1], ops.get_decks()[0].floor_row))
	_place_card_at(w, &"mat_2x1", Vector2i(ops.get_built_columns(0)[4], ops.get_decks()[0].floor_row))
	_place_card_at(w, &"crate_1x1", Vector2i(ops.get_built_columns(1)[2], ops.get_decks()[1].floor_row))
	w["flood"].rebuild_topology()
	var p: ShipPhysics = ops.physics
	var q := p.get_dry_weight() / maxf(1.0, p.get_reserve_buoyancy())
	var old_dry := lerpf(float(p.config.buoyancy_draft.dry_ratio_min), float(p.config.buoyancy_draft.dry_ratio_limit), q / (1.0 + q))
	_check("S02 8x2 标准家具船干吃水/吃水比与旧公式逐值一致",
		p.get_dry_weight() > 0 and q <= 1.0 and p.get_high_load_ratio() <= 0.75 and absf(p.dry_draft_ratio - old_dry) <= 0.0000001 and is_equal_approx(p.load_ratio, lerpf(old_dry, 1.12, p.flood_fraction)) and p.get_stability_label() == "重心平稳")
	_close_world(w)


func _make_s03_tower() -> Dictionary:
	var w := _build_world(8, 4)
	# 每层 2 台双联泵 + 2 个配电箱（配电箱重 3）-> 每层 M_f = 16+18+6 = 40，W=160, J=40*(1+2)=120, B=56
	for d in range(4):
		var deck: M2DeckOps.DeckInfo = w["ops"].get_decks()[d]
		for _i in range(2):
			var cell := _find_place_on_deck(w, &"kappa_twin_turbopump_2x1", d)
			if cell.x >= 0:
				_place_card_at(w, &"kappa_twin_turbopump_2x1", cell)
		for _j in range(2):
			var bcell := _find_place_on_deck(w, &"donation_box_1x1", d)
			if bcell.x >= 0:
				_place_card_at(w, &"donation_box_1x1", bcell)
	w["flood"].rebuild_topology()
	return w


func _s03_to_s05_vertical_and_pontoons() -> void:
	# S03
	var w := _make_s03_tower()
	var p: ShipPhysics = w["ops"].physics
	_check("S03 夹具重量与力矩精确（实测 W=%.2f B=%.2f J=%.2f）" % [p.get_dry_weight(), p.get_reserve_buoyancy(), p.get_high_load_moment()],
		is_equal_approx(p.get_dry_weight(), 160.0) and is_equal_approx(p.get_reserve_buoyancy(), 56.0) and is_equal_approx(p.get_high_load_moment(), 120.0))
	_check("S03 8x4 八双联塔干吃水 80.693%（深吃水，高层过重）",
		absf(p.dry_draft_ratio * 100.0 - 80.693) <= TOL and p.tier.label == "深吃水" and p.get_stability_label() == "高层过重")
	_close_world(w)

	# S04：同一塔型 + 2 底层浮筒
	w = _make_s03_tower()
	var ops: M2DeckOps = w["ops"]
	var d0: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var slots: Array[Vector2i] = []
	for s: Vector2i in ops.get_external_mount_slots():
		if s.y == d0.window_row:
			slots.append(s)
	var placed_pontoon := 0
	for scell: Vector2i in slots:
		if placed_pontoon >= 2:
			break
		if grid_place_exterior(w, &"outrigger_pontoon_1x1", scell):
			placed_pontoon += 1
	if placed_pontoon < 2:
		var grid_s04: GridModel = w["grid"]
		for x in range(1, grid_s04.width - 1):
			if placed_pontoon >= 2:
				break
			var cand_s := Vector2i(x, d0.window_row)
			if grid_s04.get_occupant_id_at(cand_s) != GridModel.NO_OCCUPANT:
				continue
			if grid_place_exterior(w, &"outrigger_pontoon_1x1", cand_s):
				placed_pontoon += 1
	w["flood"].rebuild_topology()
	p = ops.physics
	_check("S04 浮筒夹具成立（slots=%d placed=%d B=%.2f W=%.2f J=%.2f）" % [slots.size(), placed_pontoon, p.get_reserve_buoyancy(), p.get_dry_weight(), p.get_high_load_moment()],
		placed_pontoon == 2 and is_equal_approx(p.get_reserve_buoyancy(), 84.0) and is_equal_approx(p.get_dry_weight(), 162.0) and is_equal_approx(p.get_high_load_moment(), 120.0))
	_check("S04 8x4 八双联塔+2 底层浮筒干吃水 59.794%（重载）",
		absf(p.dry_draft_ratio * 100.0 - 59.794) <= TOL and p.tier.label == "重载")
	_close_world(w)

	# S05：4F 一台双联泵下放至 1F（总干重不变，J 降 18，干吃水降至 76.836%）
	w = _make_s03_tower()
	var grid: GridModel = w["grid"]
	ops = w["ops"]
	flood_ref(w)
	var d4: M2DeckOps.DeckInfo = ops.get_decks()[3]
	var d1: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var pump_on_4f: GridModel.Occupant = null
	for occ: GridModel.Occupant in grid.get_all_occupants():
		if occ.block_type == &"kappa_twin_turbopump_2x1" and ops.get_deck_at_row(occ.origin.y) == d4:
			pump_on_4f = occ
			break
	# 找 1F 可放置双联泵的落脚原点（尝试各列 floor_row）
	var dest := Vector2i(-1, -1)
	if pump_on_4f != null:
		for x in ops.get_built_columns(0):
			var cand := Vector2i(x, d1.floor_row)
			if cand == pump_on_4f.origin:
				continue
			# 先临时移走再判定不可行；直接检查目标 2 格无其他占位
			var clear_ok := true
			for dx in range(2):
				var tc := Vector2i(cand.x + dx, cand.y)
				if grid.get_occupant_id_at(tc) != GridModel.NO_OCCUPANT and (grid.get_occupant(grid.get_occupant_id_at(tc)) != pump_on_4f):
					clear_ok = false
			if clear_ok and grid.check_placement(cand, pump_on_4f.size, pump_on_4f.slot_layer, 1, pump_on_4f.id) == GridModel.REASON_OK:
				dest = cand
				break
	var j_before: float = p_moment(w)
	var w_before: float = w_dry(w)
	var moved_ok: bool = pump_on_4f != null and dest.x >= 0 and grid.relayout_occupant(pump_on_4f, dest, 1)
	w["flood"].rebuild_topology()
	p = ops.physics
	_check("S05 4F 双联泵成功下放 1F 且总干重不变、力矩降 18",
		moved_ok and is_equal_approx(p.get_dry_weight(), w_before) and is_equal_approx(j_before - p.get_high_load_moment(), 18.0))
	_check("S05 下放后干吃水降至 76.836%", absf(p.dry_draft_ratio * 100.0 - 76.836) <= TOL)
	_close_world(w)


func grid_place_exterior(w: Dictionary, block_id: StringName, cell: Vector2i) -> bool:
	var grid: GridModel = w["grid"]
	var card: BlockDefinition = _card_def(block_id)
	if card == null:
		return false
	var traits: Array[String] = []
	for t: Variant in card.traits:
		traits.append(str(t))
	return grid.place_occupant(cell, card.occupied_size(), card.blocking, card.speed_multiplier, block_id, card.slot_layer, traits, 1, true) != GridModel.NO_OCCUPANT


func flood_ref(w: Dictionary) -> FloodSystem:
	return w["flood"]


func p_moment(w: Dictionary) -> float:
	return (w["ops"] as M2DeckOps).physics.get_high_load_moment()


func w_dry(w: Dictionary) -> float:
	return (w["ops"] as M2DeckOps).physics.get_dry_weight()


func _s06_mirror_invariance() -> void:
	var w := _build_world(10, 3)
	var grid: GridModel = w["grid"]
	var ops: M2DeckOps = w["ops"]
	# 非对称靠左摆放重型物与泵
	_place_card_at(w, &"utsuho_solar_furnace_2x2", Vector2i(ops.get_built_columns(0)[0], ops.get_decks()[0].floor_row))
	_place_card_at(w, &"palanquin_anchor_2x1", Vector2i(ops.get_built_columns(1)[1], ops.get_decks()[1].floor_row))
	_place_card_at(w, &"kappa_twin_turbopump_2x1", Vector2i(ops.get_built_columns(2)[0], ops.get_decks()[2].floor_row))
	_place_card_at(w, &"donation_box_1x1", Vector2i(ops.get_built_columns(1)[4], ops.get_decks()[1].floor_row))
	w["flood"].rebuild_topology()
	var p: ShipPhysics = ops.physics
	var cols0 := ops.get_built_columns(0)
	var min_x: int = int(cols0.front())
	var max_x: int = int(cols0.back())
	var before: Array = [p.get_dry_weight(), p.get_reserve_buoyancy(), p.get_center_of_gravity(), p.get_high_load_moment(), p.get_high_load_ratio(), p.dry_draft_ratio]
	# 先记录所有占位的镜像目标再统一重排（两阶段经临时安全区或直接 remove/place 避免互撞）
	var snapshots: Array[Dictionary] = []
	for occ: GridModel.Occupant in grid.get_all_occupants():
		if occ.block_type == M2DeckOps.BREAKER_BOX_BLOCK_ID:
			continue
		var traits: Array[String] = []
		for t: Variant in occ.traits:
			traits.append(str(t))
		var mirror_origin_x: int = min_x + max_x - (occ.origin.x + occ.size.x - 1)
		snapshots.append({"block": occ.block_type, "size": occ.size, "step": occ.row_step, "slot": occ.slot_layer, "traits": traits, "origin": Vector2i(mirror_origin_x, occ.origin.y), "id": occ.id})
	for snap: Dictionary in snapshots:
		grid.remove_occupant(int(snap["id"]))
	for snap2: Dictionary in snapshots:
		grid.place_occupant(snap2["origin"], snap2["size"], false, 1.0, snap2["block"], snap2["slot"], snap2["traits"], int(snap2["step"]))
	w["flood"].rebuild_topology()
	var after: Array = [p.get_dry_weight(), p.get_reserve_buoyancy(), p.get_center_of_gravity(), p.get_high_load_moment(), p.get_high_load_ratio(), p.dry_draft_ratio]
	_check("S06 左右镜像后 W/B/Z/J/H/干吃水逐位不变", before == after and float(before[3]) > 0.0)
	_close_world(w)


func _s07_cross_deck_float_split() -> void:
	var w := _build_world(8, 2)
	var ops: M2DeckOps = w["ops"]
	var p: ShipPhysics = ops.physics
	w["flood"].rebuild_topology()
	var fm_before := p.get_floor_masses()
	var w_before := p.get_dry_weight()
	var d0: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var placed := Vector2i(-1, -1)
	for x in ops.get_built_columns(0):
		var probe := Vector2i(x, d0.floor_row)
		var card := _card_def(&"cirno_fumo_icemaker_2x4")
		if FurnitureSpace.check(w["grid"], ops, probe, card) == M2DeckOps.OK:
			var id := _place_card_at(w, &"cirno_fumo_icemaker_2x4", probe)
			if id != GridModel.NO_OCCUPANT:
				placed = probe
				break
	w["flood"].rebuild_topology()
	p = ops.physics
	var fm_after := p.get_floor_masses()
	var sum_m := 0.0
	for k: Variant in fm_after.keys():
		sum_m += float(fm_after[k])
	_check("S07 跨层制冷器实例放置成功且实例总重只计 7（卡带未写 weight 走配置表 7）",
		placed.x >= 0 and is_equal_approx(p.get_dry_weight() - w_before, 7.0))
	_check("S07 跨 1F/2F 浮点均摊 3.5+3.5 且 ΣM_f == W_dry",
		absf(float(fm_after.get(1, 0.0)) - (float(fm_before.get(1, 0.0)) + 3.5)) <= 0.000001 and absf(float(fm_after.get(2, 0.0)) - (float(fm_before.get(2, 0.0)) + 3.5)) <= 0.000001 and absf(sum_m - p.get_dry_weight()) <= 0.000001)
	_close_world(w)


# ———————————————————— S08–S12 船舷排水分流 ————————————————————

func _make_twin_rooms_world(total_w: int, decks: int, seam_offsets: Array, twin_flags: Array) -> Dictionary:
	var w := _build_world(total_w, decks)
	var ops: M2DeckOps = w["ops"]
	for d in range(decks):
		var cols: Array[int] = ops.get_built_columns(d)
		cols.sort()
		var deck: M2DeckOps.DeckInfo = ops.get_decks()[d]
		for off_var: Variant in seam_offsets:
			ops.apply_build_partition(Vector2i(cols.front() + int(off_var), deck.floor_row), true)
	w["flood"].rebuild_topology()
	var comps: Array = w["flood"].get_compartments().duplicate()
	comps.sort_custom(func(a: FloodSystem.Compartment, b: FloodSystem.Compartment) -> bool:
		var ax := 999999
		var bx := 999999
		for c: Vector2i in a.cells:
			ax = mini(ax, c.x)
		for c2: Vector2i in b.cells:
			bx = mini(bx, c2.x)
		return ax < bx if ax != bx else a.min_row > b.min_row
	)
	for i in range(mini(comps.size(), twin_flags.size())):
		if bool(twin_flags[i]):
			_place_pump_in_comp(w, comps[i], true)
		else:
			_place_pump_in_comp(w, comps[i], false)
	w["flood"].rebuild_topology()
	return w


func _sum_effective_pump_rate(flood: FloodSystem) -> float:
	var s := 0.0
	for c: FloodSystem.Compartment in flood.get_compartments():
		s += flood.get_compartment_effective_pump_drain_rate(c.id)
	return s


func _s08_s12_pump_group_diversion() -> void:
	# S08：D=16（8 舱各 1 双联泵）与 D=8（4 舱各 1 双联泵）
	var w16 := _make_twin_rooms_world(16, 1, [4, 8, 12], [true, true, true, true])
	# 16 列 1 层 4 舱 -> 4 台双联 D=8，用于 S08 的 D=8 分支
	var f16: FloodSystem = w16["flood"]
	_check("S08a 4 舱 4 双联设计负载 D=8（实测 %.2f，舱数 %d）" % [f16.get_pump_design_load(), f16.get_compartments().size()], is_equal_approx(f16.get_pump_design_load(), 8.0))
	_ensure_powered(w16)
	for c: FloodSystem.Compartment in f16.get_compartments():
		f16.set_level_at(c.cells[0], 50.0)
	f16.set_phase(GameCycle.Phase.NIGHT)
	f16.configure_pump_group_context("lunatic", false, false)
	var g8 := f16.get_pump_group_diversion_multiplier()
	var rate8_hp := _sum_effective_pump_rate(f16)
	f16.configure_pump_group_context("normal", false, false)
	var rate8_calm := _sum_effective_pump_rate(f16)
	_check("S08 D=8 高压夜分流倍率 = 1/(1+0.125×4) = 2/3 ≈ 0.66667 且实际排水同源缩放",
		is_equal_approx(g8, 2.0 / 3.0) and absf(g8 - 0.66667) < 0.00001 and rate8_calm > 0.0 and absf(rate8_hp / rate8_calm - g8) <= 0.00001)
	_close_world(w16)

	# D=16：8 舱各 1 双联（8x4 每层 4+4 双舱 -> 8 舱）
	var wd16 := _make_twin_rooms_world(8, 4, [4], [true, true, true, true, true, true, true, true])
	var fd16: FloodSystem = wd16["flood"]
	var design_d16 := fd16.get_pump_design_load()
	_ensure_powered(wd16)
	for c2: FloodSystem.Compartment in fd16.get_compartments():
		fd16.set_level_at(c2.cells[0], 50.0)
	fd16.set_phase(GameCycle.Phase.NIGHT)
	fd16.configure_pump_group_context("lunatic", false, false)
	var g16 := fd16.get_pump_group_diversion_multiplier()
	var r16_hp := _sum_effective_pump_rate(fd16)
	var flow16_hp: Dictionary = fd16.get_ship_water_flows_vol_per_sec()
	var passive_ok_hp := true
	for c3: FloodSystem.Compartment in fd16.get_compartments():
		var pr: float = fd16.get_compartment_passive_net_vol_rate(c3.id)
		# 被动净速率（无破洞无雨时）= -实际有效泵体积流量
		var pump_vol_now: float = fd16.VOL_PER_PCT * fd16.get_compartment_effective_pump_drain_rate(c3.id)
		if c3.level > 0.0 and absf(pr - (-pump_vol_now)) > 0.0005:
			passive_ok_hp = false
	fd16.configure_pump_group_context("normal", false, false)
	var r16_calm := _sum_effective_pump_rate(fd16)
	_check("S08 8 双联宽船 D=16 高压夜倍率精确 0.40（与旧值逐位一致）且实际排水/水账/AI被动净速率同源",
		design_d16 == 16.0 and is_equal_approx(g16, 1.0 / 2.5) and is_equal_approx(g16, 0.40) and r16_calm > 0.0 and absf(r16_hp / r16_calm - 0.40) <= 0.00001 and passive_ok_hp and absf(float(flow16_hp.get("rated_pump_vol", 0.0)) - 0.08 * r16_hp) <= 0.0005)
	_close_world(wd16)

	# S09：新免罚线 F=4（2 双联 或 4 普通，D<=4 恒 1.00）；D=5 为 1/(1+0.125)=0.88889；D=6（3 双联）为 1/1.25=0.80
	var w4a := _make_twin_rooms_world(8, 1, [2, 4, 6], [false, false, false, false])
	var f4a: FloodSystem = w4a["flood"]
	f4a.set_phase(GameCycle.Phase.NIGHT)
	f4a.configure_pump_group_context("lunatic", false, false)
	var d4a := f4a.get_pump_design_load()
	var g4a := f4a.get_pump_group_diversion_multiplier()
	_close_world(w4a)
	var w4b := _make_twin_rooms_world(6, 1, [2, 4], [true, true])
	var f4b: FloodSystem = w4b["flood"]
	f4b.set_phase(GameCycle.Phase.NIGHT)
	f4b.configure_pump_group_context("lunatic", false, false)
	var d4b := f4b.get_pump_design_load()
	var g4b := f4b.get_pump_group_diversion_multiplier()
	_close_world(w4b)
	var w5 := _make_twin_rooms_world(6, 1, [2, 4], [true, true, false])
	var f5: FloodSystem = w5["flood"]
	f5.set_phase(GameCycle.Phase.NIGHT)
	f5.configure_pump_group_context("lunatic", false, false)
	var d5 := f5.get_pump_design_load()
	var g5 := f5.get_pump_group_diversion_multiplier()
	_close_world(w5)
	var w6b := _make_twin_rooms_world(8, 1, [2, 4, 6], [true, true, true])
	var f6b: FloodSystem = w6b["flood"]
	f6b.set_phase(GameCycle.Phase.NIGHT)
	f6b.configure_pump_group_context("lunatic", false, false)
	var d6b := f6b.get_pump_design_load()
	var g6b := f6b.get_pump_group_diversion_multiplier()
	_close_world(w6b)
	_check("S09 D=4（2 双联或 4 普通）免分流倍率恒 1.00",
		is_equal_approx(d4a, 4.0) and is_equal_approx(d4b, 4.0) and is_equal_approx(g4a, 1.0) and is_equal_approx(g4b, 1.0))
	_check("S09 D=5（2 双联+1 普通）分流倍率 1/1.125 ≈ 0.88889",
		is_equal_approx(d5, 5.0) and is_equal_approx(g5, 1.0 / 1.125) and absf(g5 - 0.88889) <= 0.00001)
	_check("S09 D=6（3 双联一层一双泵）分流倍率精确 0.80",
		is_equal_approx(d6b, 6.0) and is_equal_approx(g6b, 0.80))

	# S10：同舱第 2 台冗余泵不增加 D 与有效排水
	var w10 := _build_world(4, 1, [], true)
	var f10: FloodSystem = w10["flood"]
	var comp10: FloodSystem.Compartment = f10.get_compartments()[0]
	var p10_a := _place_pump_in_comp(w10, comp10, false)
	_ensure_powered(w10)
	comp10 = f10.get_compartment_by_id(comp10.id)
	var d10_before := f10.get_pump_design_load()
	var r10_before := f10.get_compartment_effective_pump_drain_rate(comp10.id)
	# 在更右侧放第 2 台双联冗余泵，确保首台仍是唯一生效泵
	var placed_second := Vector2i(-1, -1)
	var cell_for_second := Vector2i(-1, -1)
	for c: Vector2i in comp10.cells:
		var deck: M2DeckOps.DeckInfo = (w10["ops"] as M2DeckOps).get_deck_at_row(c.y)
		if deck != null and c.y == deck.floor_row and c.x > p10_a.x and c.x + 1 < 100:
			var ok_c := true
			for dx in range(2):
				if not comp10.cells.has(Vector2i(c.x + dx, c.y)) or (w10["grid"] as GridModel).get_occupant_id_at(Vector2i(c.x + dx, c.y)) != GridModel.NO_OCCUPANT:
					ok_c = false
			if ok_c:
				cell_for_second = c
				break
	if cell_for_second.x >= 0:
		placed_second = _place_pump_in_comp(w10, comp10, true)
	f10.rebuild_topology()
	comp10 = f10.get_compartment_by_id(comp10.id)
	_check("S10 同舱第 2 台冗余泵不增加设计负载 D 与有效排水",
		placed_second.x >= 0 and f10.get_compartment_pump_count_at(p10_a) == 2 and comp10.effective_pump_count == 1 and f10.is_pump_cell_effective(p10_a) and is_equal_approx(f10.get_pump_design_load(), d10_before) and is_equal_approx(f10.get_compartment_effective_pump_drain_rate(comp10.id), r10_before))
	_close_world(w10)

	# S11：跳闸/复电改变实际排水，不改变 D
	var w11 := _build_world(4, 1, [], true)
	var f11: FloodSystem = w11["flood"]
	var comp11: FloodSystem.Compartment = f11.get_compartments()[0]
	_place_pump_in_comp(w11, comp11, true)
	_ensure_powered(w11)
	comp11 = f11.get_compartment_by_id(comp11.id)
	f11.set_level_at(comp11.cells[0], 50.0)
	f11.set_phase(GameCycle.Phase.NIGHT)
	f11.configure_pump_group_context("normal", false, false)
	var d11_before := f11.get_pump_design_load()
	var r11_powered := f11.get_compartment_effective_pump_drain_rate(comp11.id)
	var breakers := f11.get_breaker_cells()
	var target_breaker := Vector2i(-1, -1)
	for b: Vector2i in breakers:
		if f11.circuit_state(b) == 0.0 or target_breaker.x < 0:
			target_breaker = b
	var tripped := f11.trip_source(target_breaker) if target_breaker.x >= 0 else false
	f11.refresh_power_distribution_if_dirty()
	var r11_tripped := f11.get_compartment_effective_pump_drain_rate(comp11.id)
	var d11_tripped := f11.get_pump_design_load()
	if target_breaker.x >= 0:
		f11._reset_breaker(target_breaker)
	f11.refresh_power_distribution_if_dirty()
	var r11_restored := f11.get_compartment_effective_pump_drain_rate(comp11.id)
	_check("S11 跳闸/复电改变实际排水（有电>0→跳闸 0→复电恢复）且不改变设计负载 D",
		r11_powered > 0.0 and tripped and is_zero_approx(r11_tripped) and r11_restored > 0.0 and is_equal_approx(r11_restored, r11_powered) and is_equal_approx(d11_before, d11_tripped) and is_equal_approx(d11_before, f11.get_pump_design_load()))
	_close_world(w11)

	# S12：常世/巨涛普通夜、安澜（含高潮/无尽/高压日）与白昼恒 1.00；常世高潮夜与无尽作为正向对照
	var ws := _make_twin_rooms_world(8, 1, [2, 4, 6], [true, true, true, true]) # D=8 > 4
	var fs: FloodSystem = ws["flood"]
	fs.set_phase(GameCycle.Phase.NIGHT)
	fs.configure_pump_group_context("normal", false, false)
	var g_norm_night := fs.get_pump_group_diversion_multiplier()
	fs.configure_pump_group_context("hard", false, false)
	var g_hard_night := fs.get_pump_group_diversion_multiplier()
	fs.configure_pump_group_context("easy", true, true)
	var g_easy_climax_endless := fs.get_pump_group_diversion_multiplier()
	fs.configure_pump_group_context("easy", false, false)
	var g_easy_night := fs.get_pump_group_diversion_multiplier()
	fs.set_phase(GameCycle.Phase.DAY)
	fs.configure_pump_group_context("easy", true, true)
	var g_easy_day := fs.get_pump_group_diversion_multiplier()
	fs.configure_pump_group_context("lunatic", true, true)
	var g_lunatic_day := fs.get_pump_group_diversion_multiplier()
	# 正向对照：常世高潮夜与无尽普通夜激活 A=1
	fs.set_phase(GameCycle.Phase.NIGHT)
	fs.configure_pump_group_context("normal", true, false)
	var g_norm_climax := fs.get_pump_group_diversion_multiplier()
	fs.configure_pump_group_context("normal", false, true)
	var g_norm_endless := fs.get_pump_group_diversion_multiplier()
	_check("S12 常世/巨涛普通夜、安澜（含高压日）与白昼倍率恒 1.00；高潮夜/无尽正向激活",
		is_equal_approx(g_norm_night, 1.0) and is_equal_approx(g_hard_night, 1.0) and is_equal_approx(g_easy_climax_endless, 1.0) and is_equal_approx(g_easy_night, 1.0) and is_equal_approx(g_easy_day, 1.0) and is_equal_approx(g_lunatic_day, 1.0) and g_norm_climax < 1.0 and g_norm_endless < 1.0)
	_close_world(ws)


# ———————————————————— S13–S14 按露天列计雨 ————————————————————

func _s13_s14_rain_exposed_columns() -> void:
	var r4 := 0.0
	var r8 := 0.0
	var r16 := 0.0
	var rate16_comp := 0.0
	for n: int in [4, 8, 16]:
		var w := _build_world(n, 1)
		var f: FloodSystem = w["flood"]
		var comp: FloodSystem.Compartment = f.get_compartments()[0]
		f.set_exposed_roof_inflow(&"rain_case", 1.0)
		f.set_phase(GameCycle.Phase.NIGHT)
		var u := f.get_compartment_exposed_columns(comp.id)
		var v0 := f.get_ship_water_volume()
		f.advance(1.0)
		var dv := f.get_ship_water_volume() - v0
		var q_vol := f.get_exposed_roof_rain_vol_per_sec()
		var expected := 0.02 * float(n)
		if n == 4:
			r4 = q_vol
			_check("S13 4 露天列雨量 0.08 格/秒（ΔV 闭合、列数精确）", u == 4 and absf(q_vol - expected) <= 0.00001 and absf(dv - expected) <= TOL)
		elif n == 8:
			r8 = q_vol
			_check("S13 8 露天列雨量 0.16 格/秒（ΔV 闭合、列数精确）", u == 8 and absf(q_vol - expected) <= 0.00001 and absf(dv - expected) <= TOL)
		else:
			r16 = q_vol
			rate16_comp = f.get_exposed_roof_inflow_rate(comp.id) * f.VOL_PER_PCT
			_check("S13 16 露天列雨量 0.32 格/秒（u=%d q=%.5f dv=%.5f rc=%.5f）" % [u, q_vol, dv, rate16_comp], u == 16 and absf(q_vol - expected) <= 0.00001 and absf(dv - expected) <= TOL and absf(rate16_comp - expected) <= 0.00001)
		f.clear_exposed_roof_inflows()
		f.set_phase(GameCycle.Phase.DAY)
		f.advance(1.0)
		_close_world(w)
	_check("S13 汇总 4/8/16 比例 1:2:4", is_equal_approx(r4 * 2.0, r8) and is_equal_approx(r8 * 2.0, r16))

	# S14a：16 列顶舱加薄墙切成 4x4 四舱，总雨量恒 0.32 格/秒
	var ws := _build_world(16, 1)
	var fs: FloodSystem = ws["flood"]
	fs.set_exposed_roof_inflow(&"rain_split", 1.0)
	fs.set_phase(GameCycle.Phase.NIGHT)
	var q_before_split := fs.get_exposed_roof_rain_vol_per_sec()
	var cols_s: Array[int] = (ws["ops"] as M2DeckOps).get_built_columns(0)
	var deck_s: M2DeckOps.DeckInfo = (ws["ops"] as M2DeckOps).get_decks()[0]
	for off: int in [4, 8, 12]:
		(ws["ops"] as M2DeckOps).apply_build_partition(Vector2i(cols_s.front() + off, deck_s.floor_row), true)
	fs.rebuild_topology()
	var comp_count := fs.get_compartments().size()
	var each_ok := true
	for c: FloodSystem.Compartment in fs.get_compartments():
		var q_c := fs.get_exposed_roof_inflow_rate(c.id) * fs.VOL_PER_PCT
		if fs.get_compartment_exposed_columns(c.id) != 4 or absf(q_c - 0.08) > 0.00001:
			each_ok = false
	var q_after_split := fs.get_exposed_roof_rain_vol_per_sec()
	var v0s := fs.get_ship_water_volume()
	fs.advance(1.0)
	var dvs := fs.get_ship_water_volume() - v0s
	_check("S14 16 列切分 4x4 四舱后总雨量仍恒 0.32 格/秒（薄墙不重复也不缩水）",
		comp_count == 4 and each_ok and is_equal_approx(q_before_split, 0.32) and is_equal_approx(q_after_split, 0.32) and absf(dvs - 0.32) <= TOL)
	_close_world(ws)

	# S14b：多层贯通分舱同一水平列 x 只按顶层计一次
	var wm := _build_world(4, 2)
	var ops_m: M2DeckOps = wm["ops"]
	var grid_m: GridModel = wm["grid"]
	var d1m: M2DeckOps.DeckInfo = ops_m.get_decks()[1]
	# 打开二层地板洞使上下两层连通为同一水密分舱（无家具阻挡）
	for x in ops_m.get_built_columns(1):
		var foot := Vector2i(x, d1m.floor_row)
		if grid_m.is_occupied(foot):
			continue
		ops_m.toggle_floor(foot, false)
	wm["flood"].rebuild_topology()
	var fm: FloodSystem = wm["flood"]
	fm.set_exposed_roof_inflow(&"rain_atrium", 1.0)
	fm.set_phase(GameCycle.Phase.NIGHT)
	var probe_floor := Vector2i(ops_m.get_built_columns(0)[0], (ops_m.get_decks()[0] as M2DeckOps.DeckInfo).floor_row)
	var comp_m: FloodSystem.Compartment = fm.get_compartment_at(probe_floor)
	var deck_set := {}
	if comp_m != null:
		for cc: Vector2i in comp_m.cells:
			deck_set[(wm["ops"] as M2DeckOps).get_deck_at_row(cc.y).index] = true
	var u_m := fm.get_compartment_exposed_columns(comp_m.id) if comp_m != null else -1
	var q_m := (fm.get_exposed_roof_inflow_rate(comp_m.id) * fm.VOL_PER_PCT) if comp_m != null else -1.0
	# 独立复核：按 column_spans 键手工统计露天列数应等于 u_m（绝不按格子数或层数翻倍）
	var manual_u := 0
	if comp_m != null:
		for xk: Variant in comp_m.column_spans.keys():
			var span: Vector2i = comp_m.column_spans[xk]
			if not grid_m.has_cabin(Vector2i(int(xk), span.x - 1)):
				manual_u += 1
	_check("S14 多层贯通分舱跨两层且同一水平列 x 只计一次（u_j=独立列数，不按层翻倍收雨）",
		comp_m != null and deck_set.size() >= 2 and u_m == manual_u and u_m == 4 and absf(q_m - 0.08) <= 0.00001)
	_close_world(wm)


# ———————————————————— S15–S16 超宽报价与龙骨柱浪压 ————————————————————

func _s15_wide_surcharge_quotes() -> void:
	var w := _build_world(8, 2)
	var ops: M2DeckOps = w["ops"]
	var expand_ok := true
	# 从 8 列逐列向右扩到 30 列，记录每次扩后跨度报价
	var quotes_by_span := {}
	for target_span in range(9, 31):
		# 当前底层列为连续 8..(8+span-1)，找紧邻右侧可扩列
		var cols_now: Array[int] = ops.get_built_columns(0)
		cols_now.sort()
		var next_col: int = int(cols_now.back()) + 1
		if ops.check_expand_deck(0, next_col) != M2DeckOps.OK:
			expand_ok = false
			break
		# 报价：扩建列 next_col 使底层跨度达到 target_span（cols_now 首列可能非 4，按实际首列推算跨度）
		var q_bottom := ops.get_cost_expand(next_col)
		# 上层 1 层同步扩至相同列数后验证上层报价
		var up_cols: Array[int] = ops.get_built_columns(1)
		up_cols.sort()
		var next_up: int = (int(up_cols.back()) + 1) if not up_cols.is_empty() else next_col
		var q_upper := ops.get_cost_upper(1, next_up)
		var cur_span: int = int(cols_now.back()) - int(cols_now.front()) + 1
		var cur_up_span: int = (int(up_cols.back()) - int(up_cols.front()) + 1) if not up_cols.is_empty() else 0
		quotes_by_span["%d_bottom" % (cur_span + 1)] = q_bottom if cur_span + 1 == target_span else -1
		quotes_by_span["%d_upper" % (cur_up_span + 1)] = q_upper
		if not ops.apply_expand_deck(0, next_col, false):
			expand_ok = false
			break
		if ops.check_build_upper_deck(1, next_up) == M2DeckOps.OK:
			ops.apply_build_upper_deck(1, next_up, false)
	# 直接以确定性跨度列数组核验附加费与底/上价（不受前序间隙影响）
	var p: ShipPhysics = ops.physics
	var expected_ok := true
	for case_v: Array in [[4, 10, 12], [5, 10, 12], [8, 10, 12], [9, 12, 14], [10, 14, 16], [11, 15, 17], [16, 20, 22], [30, 34, 36]]:
		var sp := int(case_v[0])
		var built: Array[int] = []
		var cnt: int = mini(8, sp - 1)
		for i in range(cnt):
			built.append(4 + i)
		var col_at := 4 + sp - 1
		var bottom_q := 10 + p.surcharge(built, col_at)
		var upper_q := 12 + p.surcharge(built, col_at)
		if bottom_q != int(case_v[1]) or upper_q != int(case_v[2]):
			expected_ok = false
	_check("S15 超宽报价 4-8/9/10/11/16/30 全档位准确（16 列底 20/上 22）", expand_ok and expected_ok and int(quotes_by_span.get("9_bottom", -1)) == 12 and int(quotes_by_span.get("16_bottom", -1)) == 20)
	_close_world(w)


func _s16_keel_pillars_wave() -> void:
	var w := _build_world(16, 1)
	var p: ShipPhysics = w["ops"].physics
	var wave0 := p.wave
	var placed_p := 0
	for _k in range(3):
		var cell := _find_place_on_deck(w, &"keel_pillar_1x2", 0)
		if cell.x >= 0:
			_place_card_at(w, &"keel_pillar_1x2", cell)
			placed_p += 1
			w["flood"].rebuild_topology()
	# _find_place_on_deck 每次从同列找，已被龙骨柱占据后自动找下一空列
	var p_after: ShipPhysics = w["ops"].physics
	_check("S16 3 根龙骨柱使 16 列超宽浪压回到 1.00", wave0 > 1.3 and placed_p == 3 and is_equal_approx(p_after.wave, 1.0))
	_close_world(w)


# ———————————————————— S17–S20 退款、账本、守恒、存读档与 UI ————————————————————

func _erase_paid_scrap_in_dicts(node_var: Variant, block_id: String) -> bool:
	var hit := false
	if node_var is Dictionary:
		var d: Dictionary = node_var
		if str(d.get("block_type", "")) == block_id and d.has("paid_scrap"):
			d.erase("paid_scrap")
			hit = true
		for k: Variant in d.keys():
			if _erase_paid_scrap_in_dicts(d[k], block_id):
				hit = true
	elif node_var is Array:
		for item: Variant in (node_var as Array):
			if _erase_paid_scrap_in_dicts(item, block_id):
				hit = true
	return hit


func _find_twin_occ(grid: GridModel) -> GridModel.Occupant:
	for occ: GridModel.Occupant in grid.get_all_occupants():
		if occ.block_type == &"kappa_twin_turbopump_2x1":
			return occ
	return null


func _place_twin_via_controller(g: Node, avoid_origin: Vector2i = Vector2i(-1, -1)) -> GridModel.Occupant:
	var ctl: BuildController = g._controller
	ctl.select_block(&"kappa_twin_turbopump_2x1")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	var card: BlockDefinition = ctl.definition_for(&"kappa_twin_turbopump_2x1")
	var ops: M2DeckOps = g._ops
	for deck: M2DeckOps.DeckInfo in ops.get_decks():
		if ops.get_built_columns(deck.index).is_empty():
			continue
		for x in ops.get_built_columns(deck.index):
			var c := Vector2i(x, deck.floor_row)
			if c == avoid_origin:
				continue
			if ctl.get_preview_state(c).get("state", -1) == BuildController.PreviewState.OK:
				if ctl.place_at(c):
					return g._grid.get_occupant(g._grid.get_occupant_id_at(c))
	return null


func _s17_legacy_pump_refund() -> void:
	var g: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g)
	g._view.hull_tiers.unlocked_tier_index = 2
	g._economy.add_scrap(5000, &"test_s17_grant")
	var twin_occ := _place_twin_via_controller(g)
	var paid_new := int(twin_occ.paid_scrap) if twin_occ != null else -99
	var s0: int = g._economy.get_scrap()
	var removed_new: bool = twin_occ != null and bool(g._controller._try_remove_m2(twin_occ.origin))
	var delta_new: int = int(g._economy.get_scrap()) - s0

	# 旧档显式 paid_scrap=26
	g._economy.add_scrap(5000, &"test_s17_grant2")
	var twin_26 := _place_twin_via_controller(g)
	if twin_26 != null:
		twin_26.paid_scrap = 26
	var s1: int = g._economy.get_scrap()
	var removed_26: bool = twin_26 != null and bool(g._controller._try_remove_m2(twin_26.origin))
	var delta_26: int = int(g._economy.get_scrap()) - s1

	# 实付 paid_scrap=0 专项：免费/全折后实付 0 实例拆除精确退 0
	g._economy.add_scrap(5000, &"test_s17_grant_zero")
	var twin_zero := _place_twin_via_controller(g)
	if twin_zero != null:
		twin_zero.paid_scrap = 0
	var s_zero: int = g._economy.get_scrap()
	var removed_zero: bool = twin_zero != null and bool(g._controller._try_remove_m2(twin_zero.origin))
	var delta_zero: int = int(g._economy.get_scrap()) - s_zero

	# 极旧哨兵：真实存档导出后抹掉 paid_scrap 键再读档 -> 哨兵 -1 -> 退款仍 26
	g._economy.add_scrap(5000, &"test_s17_grant3")
	var twin_legacy := _place_twin_via_controller(g)
	var state: Dictionary = g.export_state()
	var erased := _erase_paid_scrap_in_dicts(state, "kappa_twin_turbopump_2x1")
	var imported: bool = g.import_state(state)
	var twin_restored := _find_twin_occ(g._grid)
	var scrap_pre_refund: int = g._economy.get_scrap()
	var removed_legacy: bool = twin_restored != null and bool(g._controller._try_remove_m2(twin_restored.origin))
	var delta_legacy: int = int(g._economy.get_scrap()) - scrap_pre_refund

	# 其他旧家具（普通泵 paid_scrap=-1）退款口径不变
	g._economy.add_scrap(500, &"test_s17_grant4")
	g._controller.select_block(&"pump_1x1")
	g._controller.set_mode(BuildController.BuildMode.FURNITURE)
	var normal_placed := false
	for x in g._ops.get_built_columns(0):
		var probe := Vector2i(x, g._ops.get_decks()[0].floor_row)
		if g._controller.get_preview_state(probe).state == BuildController.PreviewState.OK and g._controller.place_at(probe):
			normal_placed = true
			var n_occ: GridModel.Occupant = g._grid.get_occupant(g._grid.get_occupant_id_at(probe))
			n_occ.paid_scrap = -1
			var sn: int = g._economy.get_scrap()
			g._controller._try_remove_m2(probe)
			_check("S17 非双联泵旧家具退款口径不受影响", g._economy.get_scrap() - sn == g._ops.get_furniture_refund(&"pump_1x1"))
			break

	_check("S17 双联泵新购退 36、paid_scrap=26 退 26、极旧无 paid_scrap 读档退 26（零套利）",
		twin_occ != null and paid_new == 36 and removed_new and delta_new == 36 and removed_26 and delta_26 == 26 and erased and imported and removed_legacy and delta_legacy == 26)
	_check("S17 双联泵实付 paid_scrap=0 实例拆除精确退款 0（不误退 26/36）",
		twin_zero != null and removed_zero and delta_zero == 0)
	g.free()


func _s18_ledger_income_cap() -> void:
	var g: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g)
	await get_tree().process_frame
	var stack: ModifierStack = g._flood.get_stat_modifier_stack()
	stack.set_modifier(&"s18_test", &"scrap_gain_mult", ModifierStack.Op.MULT, 0.5)
	stack.set_modifier(&"s18_test", &"scrap_daily_bonus", ModifierStack.Op.OVERRIDE, 0.0)
	var ledger: Node = g._hud.get_node_or_null("HudLedger")
	ledger.set_expanded(true)
	ledger.call("refresh_now")
	var rows: Array = ledger.call("get_cached_rows")
	var row20: Dictionary = {}
	var groups := {}
	for r: Dictionary in rows:
		groups[str(r.get("group", ""))] = true
		if int(r.get("index", 0)) == 20:
			row20 = r
	var val20 := str(row20.get("value", "")) + " " + str(row20.get("detail", ""))
	_check("S18 账本第 20 行在产出 1.5、日结 0 时收入上限显示 48（非 60），且保持 7 组 28 行",
		rows.size() == 28 and groups.size() == 7 and int(row20.get("index", 0)) == 20 and val20.contains("48") and not val20.contains("60"))
	# 低产出倍率 g=0.5：单笔 5×0.5=2.5 取整为 3（>0），修满仍可触及封顶 25；宿 15×0.5=7.5 取整为 8 -> 合计 33
	stack.set_modifier(&"s18_test", &"scrap_gain_mult", ModifierStack.Op.MULT, -0.5)
	ledger.call("refresh_now")
	var rows_low: Array = ledger.call("get_cached_rows")
	var row20_low: Dictionary = {}
	for r2: Dictionary in rows_low:
		if int(r2.get("index", 0)) == 20:
			row20_low = r2
	var val20_low: String = str(row20_low.get("value", "")) + " " + str(row20_low.get("detail", ""))
	g._economy._on_night_started(1)
	for _i in range(40):
		g._economy._on_hazard_resolved(&"leak", Vector2i.ZERO, &"repaired")
	var actual_repair_low: int = g._economy.get_night_repair_scrap()
	_check("S18 低产出 g=0.5 第 20 行维修仍按真实逐笔累计显示封顶 25（总上限 33），且真实经济 40 次维修实收 25",
		val20_low.contains("收入上限 33 废料") and not val20_low.contains("收入上限 21") and actual_repair_low == 25)
	stack.remove_source(&"s18_test")
	g.free()


func _s19_move_with_water_conservation() -> void:
	var w := _build_world(8, 4)
	var grid: GridModel = w["grid"]
	var ops: M2DeckOps = w["ops"]
	# 在 4F 放两台双联泵使初始 H > 0.75，注入积水后搬移其中一台到 1F
	var d3: M2DeckOps.DeckInfo = ops.get_decks()[3]
	_place_card_at(w, &"kappa_twin_turbopump_2x1", Vector2i(ops.get_built_columns(3)[0], d3.floor_row))
	var pump_id := _place_card_at(w, &"kappa_twin_turbopump_2x1", Vector2i(ops.get_built_columns(3)[2], d3.floor_row))
	var f: FloodSystem = w["flood"]
	f.set_phase(GameCycle.Phase.NIGHT)
	f.set_level_at(Vector2i(ops.get_built_columns(0)[1], ops.get_decks()[0].floor_row), 45.0)
	f.set_level_at(Vector2i(ops.get_built_columns(3)[4], d3.floor_row), 30.0)
	f.rebuild_topology()
	var p: ShipPhysics = ops.physics
	var v_before := f.get_ship_water_volume()
	var wf_before := p.real_water_fraction
	var j_before := p.get_high_load_moment()
	var r_before := p.dry_draft_ratio
	# 搬移 3F 双联泵到 1F 空闲位
	var occ: GridModel.Occupant = null
	for o: GridModel.Occupant in grid.get_all_occupants():
		if o.id == pump_id:
			occ = o
	var dest := Vector2i(-1, -1)
	for x in ops.get_built_columns(0):
		var cand := Vector2i(x, ops.get_decks()[0].floor_row)
		var ok_c := true
		for dx in range(2):
			var tc := Vector2i(cand.x + dx, cand.y)
			if grid.get_occupant_id_at(tc) != GridModel.NO_OCCUPANT:
				ok_c = false
		if ok_c and grid.check_placement(cand, occ.size if occ != null else Vector2i(2, 1), GridModel.SLOT_FLOOR_SOLID, 1, pump_id) == GridModel.REASON_OK:
			dest = cand
			break
	var moved := occ != null and dest.x >= 0 and grid.relayout_occupant(occ, dest, 1)
	f.rebuild_topology()
	p = ops.physics
	var v_after := f.get_ship_water_volume()
	_check("S19 带积水船体搬移设备后真实总水量与积水占比不变、稳性重算且干吃水下降",
		moved and absf(v_after - v_before) <= 0.00001 and is_equal_approx(p.real_water_fraction, wf_before) and absf(p.get_high_load_moment() - j_before) > 1.0 and p.dry_draft_ratio < r_before)
	_close_world(w)


func _s20_save_roundtrip_and_ui_text() -> void:
	var g: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g)
	await get_tree().process_frame
	g._view.hull_tiers.unlocked_tier_index = 2
	# 搭 4 舱各 1 双联（D=8 > 6）-> 怒海夜激活分流
	var ops: M2DeckOps = g._ops
	var bottom_cols: Array[int] = ops.get_built_columns(0)
	# 扩展底层到 8 列并隔 4 列切两舱，再加一层切两舱 -> 4 舱 4 双联（每层 4+4）
	g._economy.add_scrap(5000, &"s20_grant")
	for x in range(1, 30):
		if ops.get_built_columns(0).size() >= 8:
			break
		if ops.check_expand_deck(0, x) == M2DeckOps.OK:
			g._controller.set_mode(BuildController.BuildMode.EXPAND_DECK)
			g._controller._try_expand_deck(Vector2i(x, ops.get_decks()[0].floor_row))
	var d0: M2DeckOps.DeckInfo = ops.get_decks()[0]
	g._controller.set_mode(BuildController.BuildMode.BUILD_UPPER)
	var cols0 := ops.get_built_columns(0)
	for x in cols0:
		g._controller._try_build_upper_deck(Vector2i(x, ops.get_decks()[1].floor_row))
	g._controller.set_mode(BuildController.BuildMode.NONE)
	g._ops.apply_build_partition(Vector2i(cols0.front() + 4, d0.floor_row), true)
	g._ops.apply_build_partition(Vector2i(cols0.front() + 4, ops.get_decks()[1].floor_row), true)
	g._ops.apply_build_ladder(Vector2i(cols0.front(), d0.window_row))
	g._flood.rebuild_topology()
	var twin_count := 0
	for c: FloodSystem.Compartment in g._flood.get_compartments():
		if twin_count >= 4:
			break
		var pos := _place_in_compartment({"grid": g._grid, "ops": ops, "flood": g._flood}, c, &"kappa_twin_turbopump_2x1")
		if pos.x >= 0:
			twin_count += 1
	_ensure_powered({"grid": g._grid, "ops": ops, "flood": g._flood})
	g.apply_difficulty("lunatic")
	g._cycle.day_index = 1
	if g._cycle.phase != GameCycle.Phase.NIGHT:
		g._cycle.force_next_phase()
	g._flood.set_phase(GameCycle.Phase.NIGHT)
	g._sync_pump_group_context()
	for c2: FloodSystem.Compartment in g._flood.get_compartments():
		g._flood.set_level_at(c2.cells[0], 55.0)
	g.set_process(false)
	var D_now: float = float(g._flood.get_pump_design_load())
	var G_now: float = float(g._flood.get_pump_group_diversion_multiplier())
	# 基线读数与 0.5s 推进结果（期间禁用沙盒 _process，避免主循环帧插入额外推进）
	var snap_state: Dictionary = g.export_state()
	var vol_before_save: float = g._flood.get_ship_water_volume()
	var before_immediate := _pump_metrics(g._flood)
	g._flood.advance(0.5)
	var after_orig_advance := _pump_metrics(g._flood)
	var vol_after_orig: float = g._flood.get_ship_water_volume()
	var restored: bool = g.import_state(snap_state)
	var vol_after_import: float = g._flood.get_ship_water_volume()
	var before_import_advance := _pump_metrics(g._flood)
	g._flood.advance(0.5)
	var vol_after_restored_adv: float = g._flood.get_ship_water_volume()
	var after_restored_advance := _pump_metrics(g._flood)
	_check("S20 高压夜夹具激活分流（D>4 且 G<1）",
		D_now > 4.0 and G_now < 1.0 and g._flood.get_phase() == GameCycle.Phase.NIGHT and g._flood.is_pump_group_diversion_active())
	_check("S20 高压夜存读档往返后额定排水、实时水账、AI 被动净速率完全一致且无重复乘算/瞬涌（res=%s vol0=%.6f imp=%.6f adv0=%.6f adv1=%.6f）" % [str(restored), vol_before_save, vol_after_import, vol_after_orig, vol_after_restored_adv],
		restored and is_equal_approx(D_now, float(before_import_advance[3])) and _metrics_equal(before_immediate, before_import_advance) and _metrics_equal(after_orig_advance, after_restored_advance) and absf(vol_after_import - vol_before_save) <= 0.0005 and absf(vol_after_restored_adv - vol_after_orig) <= 0.0005)

	# UI 文案透明检查：账本 28 行 + 顶栏 + 预览提示（含 4F 双联泵、跨 4 分流、浮筒、拆龙骨柱场景）
	var ledger: Node = g._hud.get_node("HudLedger")
	ledger.set_expanded(true)
	ledger.call("refresh_now")
	var texts := PackedStringArray()
	for r: Dictionary in ledger.call("get_cached_rows"):
		texts.append(str(r.get("name", "")) + " " + str(r.get("value", "")) + " " + str(r.get("detail", "")))
	var readout: Label = g._hud.get_node("ShipReadout")
	texts.append(readout.text + " " + readout.tooltip_text)
	# 预览：跨 D=6 水泵提示、4F 重型放置提示、浮筒提示、龙骨柱拆除提示
	var ctl: BuildController = g._controller
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"kappa_twin_turbopump_2x1")
	var top_deck: M2DeckOps.DeckInfo = ops.get_decks()[ops.get_decks().size() - 1]
	for x in ops.get_built_columns(top_deck.index):
		texts.append(ctl.get_stability_preview_warning(Vector2i(x, top_deck.floor_row)))
		texts.append(ctl.get_stability_preview_warning(Vector2i(ops.get_built_columns(0).front(), ops.get_decks()[0].floor_row)))
	ctl.select_block(&"outrigger_pontoon_1x1")
	for sc: Vector2i in ops.get_external_mount_slots():
		texts.append(ctl.get_stability_preview_warning(sc))
	# 账本与预览统一硬禁词：vol / 电网负担 / inflow_factor（所有文本追加完毕后统一扫描）
	# 定向预览场景验证：跨 4 分流提示与禁词零命中
	g.set_process(true)
	var g2: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g2)
	await get_tree().process_frame
	g2._view.hull_tiers.unlocked_tier_index = 2
	g2._economy.add_scrap(5000, &"s20_prev_grant")
	var ctl2: BuildController = g2._controller
	var ops2: M2DeckOps = g2._ops
	for x in range(1, 30):
		if ops2.get_built_columns(0).size() >= 14:
			break
		if ops2.check_expand_deck(0, x) == M2DeckOps.OK:
			ops2.apply_expand_deck(0, x, false)
	g2._flood.rebuild_topology()
	var cols2: Array[int] = ops2.get_built_columns(0)
	cols2.sort()
	var deck2_0: M2DeckOps.DeckInfo = ops2.get_decks()[0]
	for off: int in [2, 4, 6, 8, 10, 12]:
		g2._ops.apply_build_partition(Vector2i(cols2.front() + off, deck2_0.floor_row), true)
	g2._flood.rebuild_topology()
	# 前 6 个 2 列舱各放 1 普通泵（静态列坐标，避免遍历时触发拓扑重建），第 7 舱留空
	ctl2.select_block(&"pump_1x1")
	ctl2.set_mode(BuildController.BuildMode.FURNITURE)
	for k: int in range(6):
		var cabin_left: int = int(cols2.front()) + 2 * k
		for xx: Variant in [cabin_left, cabin_left + 1]:
			var target_cell := Vector2i(int(xx), deck2_0.floor_row)
			if g2._grid.get_occupant_id_at(target_cell) != GridModel.NO_OCCUPANT:
				continue
			if ctl2.place_at(target_cell):
				break
	g2._flood.rebuild_topology()
	var d_pre_prev: float = float(g2._flood.get_pump_design_load())
	var c7_left: int = int(cols2.front()) + 12
	var preview_d_text := ""
	for xx2: Variant in [c7_left, c7_left + 1]:
		var pv_c := Vector2i(int(xx2), deck2_0.floor_row)
		var pv_txt: String = ctl2.get_stability_preview_warning(pv_c)
		var pv_state: Dictionary = ctl2.get_preview_state(pv_c)
		if not pv_txt.is_empty() and pv_state.has("support_warning") and pv_state.has("stability_warning") and str(pv_state.get("support_warning", "")) == "":
			preview_d_text = pv_txt
			break
	texts.append(preview_d_text)
	# 4F 高层重型放置与浮筒、拆龙骨柱预览文本（用独立高层塔世界放到真实沙盒 hover 验证非阻断）
	ctl2.select_block(&"utsuho_solar_furnace_2x2")
	ctl2.set_mode(BuildController.BuildMode.FURNITURE)
	for deck_hi: M2DeckOps.DeckInfo in ops2.get_decks():
		if deck_hi.index < 2 or ops2.get_built_columns(deck_hi.index).is_empty():
			continue
		var c_hi := Vector2i(ops2.get_built_columns(deck_hi.index).front(), deck_hi.floor_row)
		texts.append(ctl2.get_stability_preview_warning(c_hi))
	var last_pump_probe_ok := false
	for t2: String in texts:
		if t2.contains("船舷排水分流，高压夜效率预计由"):
			last_pump_probe_ok = true
	# 浮筒预览底层浮力 +14 与干吃水下降；拆带浪压减免龙骨柱提示外缘浪压上升
	var pontoon_txt := ""
	ctl2.select_block(&"outrigger_pontoon_1x1")
	ctl2.set_mode(BuildController.BuildMode.FURNITURE)
	for sc2: Vector2i in ops2.get_external_mount_slots():
		var pt := ctl2.get_stability_preview_warning(sc2)
		if pt.contains("底层浮力 +14"):
			pontoon_txt = pt
			break
	var pillar_wave_txt := ""
	var p_placed_cell := Vector2i(-1, -1)
	for x_pw in cols2:
		var origin_pw := Vector2i(int(x_pw), deck2_0.window_row)
		if g2._grid.get_occupant_id_at(origin_pw) == GridModel.NO_OCCUPANT and g2._grid.get_occupant_id_at(Vector2i(int(x_pw), deck2_0.floor_row)) == GridModel.NO_OCCUPANT:
			var traits_pw: Array[String] = []
			for t_pw: Variant in _card_def(&"keel_pillar_1x2").traits:
				traits_pw.append(str(t_pw))
			if g2._grid.place_occupant(origin_pw, Vector2i(1, 2), false, 1.0, &"keel_pillar_1x2", GridModel.SLOT_FLOOR_SOLID, traits_pw) != GridModel.NO_OCCUPANT:
				p_placed_cell = origin_pw
				break
	g2._flood.rebuild_topology()
	if p_placed_cell.x >= 0:
		ctl2.set_mode(BuildController.BuildMode.REMOVE)
		pillar_wave_txt = ctl2.get_stability_preview_warning(p_placed_cell)
		texts.append(pillar_wave_txt)
	var clean_ok := true
	for t: String in texts:
		var low := t.to_lower()
		if low.contains("vol") or t.contains("电网负担") or low.contains("inflow_factor"):
			clean_ok = false
			printerr("UI_TEXT_FORBIDDEN: ", t)
	_check("S20 全 UI 文本零 vol、零「电网负担」，跨 4 分流/浮筒/拆柱预览文案全部命中",
		clean_ok and last_pump_probe_ok and is_equal_approx(d_pre_prev, 6.0) and not pontoon_txt.is_empty() and pillar_wave_txt.contains("外缘浪压"))
	g2.free()
	g.free()


func _pump_metrics(flood: FloodSystem) -> Array:
	var rated_sum := 0.0
	var passive_sum := 0.0
	for c: FloodSystem.Compartment in flood.get_compartments():
		rated_sum += flood.get_compartment_effective_pump_drain_rate(c.id)
		passive_sum += flood.get_compartment_passive_net_vol_rate(c.id)
	var flow: Dictionary = flood.get_ship_water_flows_vol_per_sec()
	var net_sum := 0.0
	for c2: FloodSystem.Compartment in flood.get_compartments():
		net_sum += flood.get_compartment_net_vol_rate(c2.id)
	return [rated_sum, passive_sum, net_sum, flood.get_pump_design_load(), float(flow.get("in_vol", 0.0)), float(flow.get("out_vol", 0.0)), float(flow.get("rated_pump_vol", 0.0)), flow.get("net_vol", 0.0)]


func _metrics_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if absf(float(a[i]) - float(b[i])) > 0.000001:
			return false
	return true


# ———————————————————— 21a-2b 第二轮补强 ————————————————————

func _ledger_row_by_index(g: Node, idx: int) -> Dictionary:
	var ledger: Node = g._hud.get_node("HudLedger")
	ledger.set_expanded(true)
	ledger.call("refresh_now")
	for r: Dictionary in ledger.call("get_cached_rows"):
		if int(r.get("index", 0)) == idx:
			return r
	return {}


func _expand_sandbox_hull(g: Node, bottom_target: int, extra_upper_decks: int) -> void:
	var ops: M2DeckOps = g._ops
	var guard := 0
	while ops.get_built_columns(0).size() < bottom_target and guard < 120:
		guard += 1
		var progressed := false
		for x in range(1, g._grid.width - 1):
			if ops.check_expand_deck(0, x) == M2DeckOps.OK:
				ops.apply_expand_deck(0, x, false)
				progressed = true
				break
		if not progressed:
			break
	var cols: Array[int] = ops.get_built_columns(0).duplicate()
	for d in range(1, mini(extra_upper_decks + 1, 4)):
		for x in cols:
			if ops.check_build_upper_deck(d, x) == M2DeckOps.OK:
				ops.apply_build_upper_deck(d, x, false)
	g._flood.rebuild_topology()


func _s21_pump_facility_ledger() -> void:
	# 1) 全船 +15% 写入 _pump_modifiers（_stat_modifiers 全局仍为 1.0），账本第 8 行显示 115%
	var g: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g)
	await get_tree().process_frame
	g.set_process(false)
	_expand_sandbox_hull(g, 12, 1)
	var w: Dictionary = {"grid": g._grid, "ops": g._ops, "flood": g._flood}
	var f: FloodSystem = g._flood
	f.owner_present = Callable()
	var cirno_ok := true
	var icemaker_ok := false
	var card_ice := _card_def(&"cirno_fumo_icemaker_2x4")
	for x: int in g._ops.get_built_columns(0):
		var probe := Vector2i(x, (g._ops.get_decks()[0] as M2DeckOps.DeckInfo).floor_row)
		var origin := FurnitureSpace.placement_origin(g._ops, probe, card_ice)
		if FurnitureSpace.check(g._grid, g._ops, origin, card_ice) == M2DeckOps.OK:
			if _place_card_at(w, &"cirno_fumo_icemaker_2x4", probe) != GridModel.NO_OCCUPANT:
				icemaker_ok = true
				break
	var comp0: FloodSystem.Compartment = f.get_compartments()[0]
	_place_pump_in_comp(w, comp0, false)
	_ensure_powered(w)
	f.rebuild_topology()
	f.refresh_power_distribution_if_dirty()
	var summary: Dictionary = f.get_effective_pump_facility_efficiency_summary()
	var row8: Dictionary = _ledger_row_by_index(g, 8)
	var val8: String = str(row8.get("value", ""))
	var all8: String = val8 + " " + str(row8.get("detail", ""))
	_check("P1-01 制冷器写入 _pump_modifiers 后汇总与账本第 8 行显示设施增益 115%（全局栈仍为 1.0）",
		cirno_ok and icemaker_ok and absf(f.get_effective_pump_efficiency_multiplier() - 1.0) <= TOL
		and absf(float(summary.get("min_mult", 0.0)) - 1.15) <= TOL and absf(float(summary.get("max_mult", 0.0)) - 1.15) <= TOL
		and int(summary.get("effective_pump_count", 0)) >= 1 and val8.contains("设施增益 115%")
		and val8.contains("船舷排水分流效率") and val8.contains("最终效率") and not all8.to_lower().contains("vol") and not all8.contains("电网负担"))
	g.free()

	# 2) 两舱不同泵效显示区间，船舷排水分流倍率 G 与最终效率独立展示
	var g2: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g2)
	await get_tree().process_frame
	g2.set_process(false)
	_expand_sandbox_hull(g2, 12, 0)
	var ops2: M2DeckOps = g2._ops
	var cols2: Array[int] = ops2.get_built_columns(0)
	cols2.sort()
	var d0_2: M2DeckOps.DeckInfo = ops2.get_decks()[0]
	ops2.apply_build_partition(Vector2i(int(cols2.front()) + 6, d0_2.floor_row), false)
	g2._flood.rebuild_topology()
	var f2: FloodSystem = g2._flood
	var w2: Dictionary = {"grid": g2._grid, "ops": ops2, "flood": f2}
	var comps2: Array = f2.get_compartments().duplicate()
	comps2.sort_custom(func(a: FloodSystem.Compartment, b: FloodSystem.Compartment) -> bool:
		return a.cells[0].x < b.cells[0].x if not a.cells.is_empty() and not b.cells.is_empty() else a.id < b.id
	)
	if comps2.size() == 2:
		_place_pump_in_comp(w2, comps2[0], false)
		_place_pump_in_comp(w2, comps2[1], false)
	_ensure_powered(w2)
	f2.rebuild_topology()
	f2.refresh_power_distribution_if_dirty()
	if f2.get_compartments().size() == 2:
		f2.set_compartment_pump_efficiency_bonus(f2.get_compartments()[0].id, 0.15, &"s21_local")
		f2.set_compartment_pump_efficiency_bonus(f2.get_compartments()[1].id, 0.0, &"s21_local2")
	var summary2: Dictionary = f2.get_effective_pump_facility_efficiency_summary()
	var row8b: Dictionary = _ledger_row_by_index(g2, 8)
	var val8b: String = str(row8b.get("value", ""))
	_check("P1-01 两舱泵效不同（100%/115%）账本第 8 行显示 100%–115% 区间并独立展示分流 G",
		comps2.size() == 2 and absf(float(summary2.get("min_mult", 0.0)) - 1.0) <= TOL
		and absf(float(summary2.get("max_mult", 0.0)) - 1.15) <= TOL and int(summary2.get("effective_pump_count", 0)) == 2
		and val8b.contains("设施增益 100%–115%") and val8b.contains("船舷排水分流效率") and val8b.contains("最终效率"))
	g2.free()


func _s08_ai_diversion_choice_e2e() -> void:
	var w := _build_world(12, 1, [], true)
	var grid: GridModel = w["grid"]
	var ops: M2DeckOps = w["ops"]
	var f: FloodSystem = w["flood"]
	var d0: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var cols: Array[int] = ops.get_built_columns(0)
	cols.sort()
	ops.apply_build_partition(Vector2i(int(cols.front()) + 6, d0.floor_row), true)
	f.rebuild_topology()
	var comps: Array = f.get_compartments().duplicate()
	comps.sort_custom(func(a: FloodSystem.Compartment, b: FloodSystem.Compartment) -> bool:
		var ax := 999999
		var bx := 999999
		for c: Vector2i in a.cells:
			ax = mini(ax, c.x)
		for c2: Vector2i in b.cells:
			bx = mini(bx, c2.x)
		return ax < bx
	)
	var comp_a: FloodSystem.Compartment = comps[0]
	var comp_b: FloodSystem.Compartment = comps[1]

	var heavy_card := BlockDefinition.new()
	heavy_card.id = &"test_s08_heavy_pump"
	heavy_card.display_name = "测试重载泵"
	heavy_card.size = Vector2i.ONE
	heavy_card.passable = true
	heavy_card.weight = 1.0
	heavy_card.consumes_power = true
	heavy_card.power_draw = 14
	heavy_card.pump_rate_mult = 2.5
	heavy_card.traits = ["powered_pump"]
	heavy_card.slot_layer = GridModel.SLOT_FLOOR_SOLID
	grid.block_rules[heavy_card.id] = heavy_card
	f._catalog[heavy_card.id] = heavy_card
	var pump_a_origin := Vector2i(int(cols.front()) + 1, d0.floor_row)
	var heavy_id: int = grid.place_occupant(pump_a_origin, Vector2i.ONE, false, 1.0, heavy_card.id, GridModel.SLOT_FLOOR_SOLID, ["powered_pump"], 1)
	var pump_b_origin := _place_pump_in_comp(w, comp_b, false)
	f.set_stat_modifier(&"s08_power_cap", FloodSystem.STAT_POWER_CAPACITY_BONUS, ModifierStack.Op.ADD, 64.0)
	_ensure_powered(w)
	f.rebuild_topology()
	f.refresh_power_distribution_if_dirty()
	comp_a = f.get_compartment_by_id(comp_a.id)
	comp_b = f.get_compartment_by_id(comp_b.id)

	var hz := HazardManager.new()
	hz.setup(w["cfg"], grid, false, ops.get_window_cells(), ops.get_leak_rows())
	var player := Player.new()
	add_child(player)
	player.setup(grid, Vector2i(int(cols.front()), d0.window_row))
	var crew := CrewSystem.new()
	crew.setup(grid, ops, f, hz, player)
	var recruited: bool = crew.recruit_companion(&"meiling")
	var mate: CrewSystem.CompanionState = crew.get_companion(&"meiling")
	var stands_a: Array[Vector2i] = []
	var stands_b: Array[Vector2i] = []
	var start_ok := false


	f.set_phase(GameCycle.Phase.NIGHT)
	f.configure_pump_group_context("normal", false, false)
	var leak_a := Vector2i(-1, -1)
	var leak_b := Vector2i(-1, -1)
	for c: Vector2i in comp_a.cells:
		if c.y == d0.floor_row and c != f.get_compartment_effective_pump_cell(comp_a.id):
			leak_a = c
			break
	for c2: Vector2i in comp_b.cells:
		if c2.y == d0.floor_row and c2 != f.get_compartment_effective_pump_cell(comp_b.id):
			leak_b = c2
			break
	f.add_leak(leak_a)
	f.add_leak(leak_b)
	var p_a_pct: float = f.get_compartment_effective_pump_drain_rate(comp_a.id)
	var p_b_pct: float = f.get_compartment_effective_pump_drain_rate(comp_b.id)
	var delta_p := maxf(0.1, p_a_pct - p_b_pct)
	var min_lk: float = f.get_min_effective_leak_inflow_rate()
	var b_rate: float = clampf(2.5, min_lk + 0.05, maxf(min_lk + 0.06, 4.9 - 0.7 * delta_p))
	var a_rate: float = b_rate + 0.7 * delta_p
	var mod_a_ok: bool = f.set_compartment_stat_modifier(comp_a.id, &"s08_leak_in", FloodSystem.STAT_LEAK_INFLOW_RATE, ModifierStack.Op.OVERRIDE, a_rate)
	var mod_b_ok: bool = f.set_compartment_stat_modifier(comp_b.id, &"s08_leak_in", FloodSystem.STAT_LEAK_INFLOW_RATE, ModifierStack.Op.OVERRIDE, b_rate)
	crew.set_phase(GameCycle.Phase.NIGHT)
	crew.set_stance(CrewSystem.CrewStance.BAIL)
	f.set_level_at(comp_a.cells[0], 30.0)
	f.set_level_at(comp_b.cells[0], 30.0)
	stands_a = crew._collect_compartment_stand_cells(comp_a)
	stands_b = crew._collect_compartment_stand_cells(comp_b)
	for cand: Vector2i in stands_a + stands_b:
		if not CrewNavigator.find_path_to_any(grid, ops, cand, stands_a, {}).is_empty() and not CrewNavigator.find_path_to_any(grid, ops, cand, stands_b, {}).is_empty():
			start_ok = crew.place_companion_at(&"meiling", cand)
			if start_ok:
				break

	var picks: Array[int] = []
	var orders: Array[bool] = []
	var gs: Array[float] = []
	var tasks_ok := true
	for cfg_pair: Array in [["normal", false], ["lunatic", true]]:
		f.configure_pump_group_context(String(cfg_pair[0]), false, false)
		f.set_level_at(comp_a.cells[0], 30.0)
		f.set_level_at(comp_b.cells[0], 30.0)
		f.refresh_power_distribution_if_dirty()
		if mate != null:
			mate.task_kind = CrewSystem.ACTION_IDLE
			mate.action = CrewSystem.ACTION_IDLE
			mate.target_compartment_id = -1
			mate.target_hazard = null
			mate.path.clear()
		crew._retarget_timer = 0.0
		var net_a: float = f.get_compartment_passive_net_rate(comp_a.id)
		var net_b: float = f.get_compartment_passive_net_rate(comp_b.id)
		orders.append(net_a < net_b if not bool(cfg_pair[1]) else net_a > net_b)
		gs.append(f.get_pump_group_diversion_multiplier())
		crew.advance(0.02)
		if mate != null:
			picks.append(mate.target_compartment_id)
			if mate.task_kind != CrewSystem.ACTION_BAIL:
				tasks_ok = false
		else:
			picks.append(-1)
			tasks_ok = false

	_check("S08 端到端 G 变化翻转双舱被动净速率顺序且实跑 CrewSystem 分配选舱同步翻转（G1=%.3f→G2=%.3f，选舱 %d→%d）" % [gs[0], gs[1], picks[0], picks[1]],
		recruited and start_ok and heavy_id != GridModel.NO_OCCUPANT and pump_b_origin.x >= 0
		and f.get_pump_design_load() > 6.0 and leak_a.x >= 0 and leak_b.x >= 0 and mod_a_ok and mod_b_ok
		and absf(gs[0] - 1.0) <= TOL and gs[1] < 0.5 and bool(orders[0]) and bool(orders[1])
		and tasks_ok and picks[0] == comp_b.id and picks[1] == comp_a.id and a_rate <= 5.0 and b_rate >= min_lk)

	crew.dispose()
	_close_world(w)
	hz.free()
	player.free()


func _s15_upper_lower_span_quote_live() -> void:
	var w := _build_world(16, 2, [16, 10])
	var ops: M2DeckOps = w["ops"]
	var p: ShipPhysics = ops.physics
	var up_cols: Array[int] = ops.get_built_columns(1)
	up_cols.sort()
	var next_up := int(up_cols.back()) + 1
	if ops.check_build_upper_deck(1, next_up) != M2DeckOps.OK:
		next_up = int(up_cols.front()) - 1
	var q11: int = ops.get_cost_upper(1, next_up)
	var expect_q11: int = 12 + p.surcharge(up_cols, next_up)
	var applied11: bool = ops.apply_build_upper_deck(1, next_up, false)
	var up_cols11: Array[int] = ops.get_built_columns(1)
	up_cols11.sort()
	var next_up2 := int(up_cols11.back()) + 1
	if ops.check_build_upper_deck(1, next_up2) != M2DeckOps.OK:
		next_up2 = int(up_cols11.front()) - 1
	var q12: int = ops.get_cost_upper(1, next_up2)
	var bcols: Array[int] = ops.get_built_columns(0)
	bcols.sort()
	var bnext := int(bcols.back()) + 1
	if ops.check_expand_deck(0, bnext) != M2DeckOps.OK:
		bnext = int(bcols.front()) - 1
	var qb17: int = ops.get_cost_expand(bnext)
	_check("S15 上下层异跨实测报价：底 16 列、二层 10→11 列 get_cost_upper(1,·)=17、11→12 为 18、底 16→17 为 21",
		ops.get_built_columns(0).size() == 16 and applied11 and up_cols11.size() == 11
		and q11 == 17 and q11 == expect_q11 and q12 == 18 and qb17 == 21
		and ops.get_cost_upper(1, int(up_cols11.back())) == 12)
	_close_world(w)


func _s07_roof_pontoon_mass_conservation() -> void:
	var w := _build_world(8, 2)
	var ops: M2DeckOps = w["ops"]
	var grid: GridModel = w["grid"]
	var f: FloodSystem = w["flood"]
	var p: ShipPhysics = ops.physics
	f.rebuild_topology()
	var w0: float = p.get_dry_weight()
	var b0: float = p.get_reserve_buoyancy()
	var fm0: Dictionary = p.get_floor_masses()
	var top_deck: M2DeckOps.DeckInfo = ops.get_decks()[1]
	var roof_x: int = int(ops.get_built_columns(1)[2])
	var roof_cell := ops.roof_cell_for_column(roof_x)
	var mast_ok := grid_place_exterior(w, &"lightning_vane_mast_1x1", roof_cell)
	var pcell := Vector2i(-1, -1)
	for s: Vector2i in ops.get_external_mount_slots():
		if s.y == (ops.get_decks()[0] as M2DeckOps.DeckInfo).window_row and grid.get_occupant_id_at(s) == GridModel.NO_OCCUPANT:
			if grid_place_exterior(w, &"outrigger_pontoon_1x1", s):
				pcell = s
				break
	f.rebuild_topology()
	p = ops.physics
	var mast_occ: GridModel.Occupant = null
	var pont_occ: GridModel.Occupant = null
	for occ: GridModel.Occupant in grid.get_all_occupants():
		if occ.block_type == &"lightning_vane_mast_1x1":
			mast_occ = occ
		elif occ.block_type == &"outrigger_pontoon_1x1":
			pont_occ = occ
	var mast_floor := top_deck.index + 2
	var mast_sh: Dictionary = p.get_occupant_floor_shares(mast_occ.origin, mast_occ.size, mast_occ.row_step, _card_def(&"lightning_vane_mast_1x1"), 2.0, ops) if mast_occ != null else {}
	var pont_sh: Dictionary = p.get_occupant_floor_shares(pont_occ.origin, pont_occ.size, pont_occ.row_step, _card_def(&"outrigger_pontoon_1x1"), 1.0, ops) if pont_occ != null else {}
	var fm: Dictionary = p.get_floor_masses()
	var sum_m := 0.0
	for mv: Variant in fm.values():
		sum_m += float(mv)
	var pont_floor := ops.get_deck_at_row(pont_occ.origin.y).index + 1 if pont_occ != null and ops.get_deck_at_row(pont_occ.origin.y) != null else -1
	_check("S07 真实屋顶避雷风向桅归属承托顶层之上（第 %d 层，2 重）且浮筒归属对应舱层（1 重、浮力 +14）" % mast_floor,
		mast_ok and mast_occ != null and pont_occ != null and ops.is_roof_cell(roof_cell) and mast_occ.origin == roof_cell
		and absf(float(mast_sh.get(mast_floor, 0.0)) - 2.0) <= 0.00001 and mast_sh.size() == 1
		and absf(float(fm.get(mast_floor, 0.0)) - float(fm0.get(mast_floor, 0.0)) - 2.0) <= 0.00001
		and pont_sh.size() == 1 and absf(float(pont_sh.get(pont_floor, 0.0)) - 1.0) <= 0.00001
		and absf(float(fm.get(pont_floor, 0.0)) - float(fm0.get(pont_floor, 0.0)) - 1.0) <= 0.00001)
	_check("S07 屋顶+外挂安装后总干重 +3、总浮力 +14 且 ΣM_f == W_dry 严格守恒",
		absf(p.get_dry_weight() - w0 - 3.0) <= 0.00001 and absf(p.get_reserve_buoyancy() - b0 - 14.0) <= 0.00001 and absf(sum_m - p.get_dry_weight()) <= 0.00001)
	_close_world(w)


func _preview_with_pure_controller(w: Dictionary, mode: int, selected: StringName = &"") -> BuildController:
	var ctl := BuildController.new()
	add_child(ctl)
	ctl.setup(w["grid"], null, (w["flood"] as FloodSystem)._catalog)
	ctl.setup_m2(w["ops"], null)
	ctl.bind_flood_system(w["flood"])
	ctl.set_phase(GameCycle.Phase.DAY)
	ctl.set_mode(mode)
	if selected != &"":
		ctl.select_block(selected)
		ctl.set_mode(mode)
	return ctl


func _s20_preview_bounds_and_replacement() -> void:
	# 1) [M] 搬移预览（4F 下放 1F / 1F 上移 4F），预览期不移动实例
	var w_move := _build_world(10, 4)
	var ops_m: M2DeckOps = w_move["ops"]
	var grid_m: GridModel = w_move["grid"]
	var d3: M2DeckOps.DeckInfo = ops_m.get_decks()[3]
	var d0: M2DeckOps.DeckInfo = ops_m.get_decks()[0]
	var cm0: Array[int] = ops_m.get_built_columns(0)
	var cm3: Array[int] = ops_m.get_built_columns(3)
	cm0.sort(); cm3.sort()
	ops_m.apply_build_partition(Vector2i(int(cm0.front()) + 5, d0.floor_row), false)
	ops_m.apply_build_partition(Vector2i(int(cm3.front()) + 5, d3.floor_row), false)
	var p4_origin := Vector2i(int(cm3[1]), d3.floor_row)
	_place_card_at(w_move, &"kappa_twin_turbopump_2x1", p4_origin)
	(w_move["flood"] as FloodSystem).rebuild_topology()
	var ctl_m := _preview_with_pure_controller(w_move, BuildController.BuildMode.MOVE)
	var occ_down: GridModel.Occupant = null
	var occ_up: GridModel.Occupant = null
	for o: GridModel.Occupant in grid_m.get_all_occupants():
		if o.block_type == &"kappa_twin_turbopump_2x1":
			if ops_m.get_deck_at_row(o.origin.y) == d3:
				occ_down = o
			elif ops_m.get_deck_at_row(o.origin.y) == d0:
				occ_up = o
	var down_warn := ""
	var down_ok := false
	var up_warn := ""
	var up_ok := false
	if occ_down != null and ctl_m._enter_move_place(occ_down.id, occ_down.origin):
		for x: int in ops_m.get_built_columns(0):
			var hc := Vector2i(x, d0.floor_row)
			var pv: Dictionary = ctl_m.get_preview_state(hc)
			if int(pv.get("state", -1)) == BuildController.PreviewState.OK and str(pv.get("stability_warning", "")).contains("降至"):
				down_warn = str(pv["stability_warning"])
				down_ok = pv.get("dest_origin") != occ_down.origin and occ_down.origin == p4_origin
				break
	ctl_m.cancel_move()
	# 先在 1F 右舱放一台泵用于上移预览
	var up_pump_pos := Vector2i(int(cm0[7]), d0.floor_row)
	_place_card_at(w_move, &"kappa_twin_turbopump_2x1", up_pump_pos)
	(w_move["flood"] as FloodSystem).rebuild_topology()
	occ_up = null
	for o2: GridModel.Occupant in grid_m.get_all_occupants():
		if o2.block_type == &"kappa_twin_turbopump_2x1" and o2.origin == up_pump_pos:
			occ_up = o2
	if occ_up != null and ctl_m._enter_move_place(occ_up.id, occ_up.origin):
		for x2: int in ops_m.get_built_columns(3):
			var hc2 := Vector2i(x2, d3.floor_row)
			var pv2: Dictionary = ctl_m.get_preview_state(hc2)
			var sw: String = str(pv2.get("stability_warning", ""))
			if int(pv2.get("state", -1)) == BuildController.PreviewState.OK and int(x2) >= int(cm3.front()) + 6 and (sw.contains("升至") or sw.contains("高层过重") or sw.contains("头重脚轻")):
				up_warn = sw
				up_ok = occ_up.origin.y == d0.floor_row
				break
	ctl_m.cancel_move()
	ctl_m.free()
	_check("S20 [M] 搬移软预览下放吃水下降、上移重心/吃水上升且预览期实例原位不动",
		down_ok and not down_warn.is_empty() and up_ok and not up_warn.is_empty())
	_close_world(w_move)

	# 2) 带水扩建/拆除湿吃水档预测：按当前真实总水量 / 变化后总格容重算（与旧占比预测结果可区分）
	var w_wet := _build_world(8, 1)
	var ops_w: M2DeckOps = w_wet["ops"]
	var f_w: FloodSystem = w_wet["flood"]
	var phys_w: ShipPhysics = ops_w.physics
	var cols_w: Array[int] = ops_w.get_built_columns(0)
	cols_w.sort()
	var expand_col := int(cols_w.back()) + 1
	if ops_w.check_expand_deck(0, expand_col) != M2DeckOps.OK:
		expand_col = int(cols_w.front()) - 1
	var remove_col := int(cols_w.front())
	# 找一个非核心可拆列用于带水拆除
	var remove_probe := Vector2i(-1, -1)
	var ctl_w_rm := _preview_with_pure_controller(w_wet, BuildController.BuildMode.REMOVE)
	for x_rm: int in cols_w:
		var info_rm: Dictionary = ctl_w_rm._removal_info_at(Vector2i(x_rm, (ops_w.get_decks()[0] as M2DeckOps.DeckInfo).floor_row))
		if StringName(info_rm.get("type", &"")) == M2DeckOps.REMOVE_DECK and StringName(info_rm.get("reason", &"")) == M2DeckOps.OK:
			remove_probe = Vector2i(x_rm, (ops_w.get_decks()[0] as M2DeckOps.DeckInfo).floor_row)
			remove_col = x_rm
			break
	ctl_w_rm.free()

	var cap0_w: float = f_w.get_ship_water_capacity_vol()
	var draft_cfg: Dictionary = phys_w.config.buoyancy_draft
	var col_wt: float = float(draft_cfg.deck_column_weight)
	var b_per_col: float = float(draft_cfg.base_buoyancy_per_hull_cell)
	var sink_m: float = phys_w.sink_pressure_mult
	var ctl_calc := _preview_with_pure_controller(w_wet, BuildController.BuildMode.NONE)

	var chosen_expand_wf := -1.0
	var m_b_sel: Dictionary = {}
	var m_new_e_sel: Dictionary = {}
	var m_old_e_sel: Dictionary = {}
	for step_i in range(10, 90):
		var wf := float(step_i) / 100.0
		var ff_now := clampf(wf * sink_m, 0.0, 1.0)
		var mb := phys_w.compute_dry_metrics(phys_w.floor_masses, phys_w.get_dry_weight(), phys_w.get_reserve_buoyancy(), ff_now)
		var fm_e := phys_w.get_floor_masses()
		fm_e[1] = float(fm_e.get(1, 0.0)) + col_wt
		var frac_e := clampf((wf * cap0_w) / (cap0_w + 2.0) * sink_m, 0.0, 1.0)
		var m_new_e := phys_w.compute_dry_metrics(fm_e, phys_w.get_dry_weight() + col_wt, phys_w.get_reserve_buoyancy() + b_per_col, frac_e)
		var m_old_e := phys_w.compute_dry_metrics(fm_e, phys_w.get_dry_weight() + col_wt, phys_w.get_reserve_buoyancy() + b_per_col, ff_now)
		var exp_e_txt: String = ctl_calc._preview_draft_delta_text(mb, m_new_e)
		var old_e_txt: String = ctl_calc._preview_draft_delta_text(mb, m_old_e)
		if not exp_e_txt.is_empty() and exp_e_txt != old_e_txt:
			chosen_expand_wf = wf
			m_b_sel = mb
			m_new_e_sel = m_new_e
			m_old_e_sel = m_old_e
			break

	var chosen_remove_wf := -1.0
	var m_b_r_sel: Dictionary = {}
	var m_new_r_sel: Dictionary = {}
	for step_i2 in range(10, 90):
		if remove_probe.x < 0 or chosen_expand_wf < 0.0:
			break
		var wf2 := float(step_i2) / 100.0
		var ff_now2 := clampf(wf2 * sink_m, 0.0, 1.0)
		var mb_r := phys_w.compute_dry_metrics(phys_w.floor_masses, phys_w.get_dry_weight(), phys_w.get_reserve_buoyancy(), ff_now2)
		var fm_r := phys_w.get_floor_masses()
		fm_r[1] = maxf(0.0, float(fm_r.get(1, 0.0)) - col_wt)
		var frac_r := clampf((wf2 * cap0_w) / maxf(0.001, cap0_w - 2.0) * sink_m, 0.0, 1.0)
		var m_new_r := phys_w.compute_dry_metrics(fm_r, phys_w.get_dry_weight() - col_wt, phys_w.get_reserve_buoyancy() - b_per_col, frac_r)
		var m_old_r := phys_w.compute_dry_metrics(fm_r, phys_w.get_dry_weight() - col_wt, phys_w.get_reserve_buoyancy() - b_per_col, ff_now2)
		var exp_r_txt: String = ctl_calc._preview_draft_delta_text(mb_r, m_new_r)
		var old_r_txt: String = ctl_calc._preview_draft_delta_text(mb_r, m_old_r)
		if not exp_r_txt.is_empty() and exp_r_txt != old_r_txt:
			chosen_remove_wf = wf2
			m_b_r_sel = mb_r
			m_new_r_sel = m_new_r
			break
	ctl_calc.free()

	var expand_text_ok := false
	if chosen_expand_wf > 0.0:
		for comp: FloodSystem.Compartment in f_w.get_compartments():
			f_w.set_level_at(comp.cells[0], chosen_expand_wf * 100.0)
		phys_w = ops_w.physics
		var ctl_e := _preview_with_pure_controller(w_wet, BuildController.BuildMode.EXPAND_DECK)
		var got_e: String = ctl_e.get_stability_preview_warning(Vector2i(expand_col, (ops_w.get_decks()[0] as M2DeckOps.DeckInfo).floor_row))
		var exp_e_now: String = ctl_e._preview_draft_delta_text(m_b_sel, m_new_e_sel)
		var old_e_now: String = ctl_e._preview_draft_delta_text(m_b_sel, m_old_e_sel)
		var expected_full_e := ("底层浮力 +%d · %s" % [roundi(b_per_col), exp_e_now]) if b_per_col > 0.0 else exp_e_now
		expand_text_ok = got_e == expected_full_e and exp_e_now != "" and exp_e_now != old_e_now
		ctl_e.free()

	var remove_text_ok := false
	if chosen_remove_wf > 0.0 and remove_probe.x >= 0:
		for comp2: FloodSystem.Compartment in f_w.get_compartments():
			f_w.set_level_at(comp2.cells[0], chosen_remove_wf * 100.0)
		phys_w = ops_w.physics
		var ctl_r := _preview_with_pure_controller(w_wet, BuildController.BuildMode.REMOVE)
		var got_r: String = ctl_r.get_stability_preview_warning(remove_probe)
		var exp_r_now: String = ctl_r._preview_draft_delta_text(m_b_r_sel, m_new_r_sel)
		remove_text_ok = got_r == exp_r_now and got_r != ""
		ctl_r.free()
	_close_world(w_wet)
	_check("S20 带水扩建/拆除湿吃水软预览按真实总水量÷新总格容重算占比与湿吃水档（非沿用旧占比）",
		expand_text_ok and remove_text_ok)

	# 3) 拆生效普通泵由同舱冗余双联泵接替 -> D 反升（1→2）且分流 G 预测与实际拆后拓扑一致
	var w_rep := _make_twin_rooms_world(16, 1, [4, 8, 12], [false, true, true, true])
	# _make_twin_rooms_world 每舱先放 1 台：第 0 舱改为左普通泵生效 + 右双联冗余
	var ops_r: M2DeckOps = w_rep["ops"]
	var grid_r: GridModel = w_rep["grid"]
	var f_r: FloodSystem = w_rep["flood"]
	var rooms_r: Array = f_r.get_compartments().duplicate()
	rooms_r.sort_custom(func(a: FloodSystem.Compartment, b: FloodSystem.Compartment) -> bool:
		return a.cells[0].x < b.cells[0].x if not a.cells.is_empty() and not b.cells.is_empty() else a.id < b.id
	)
	var r0: FloodSystem.Compartment = rooms_r[0]
	var r_cols: Array[int] = []
	for cc: Vector2i in r0.cells:
		if not r_cols.has(cc.x):
			r_cols.append(cc.x)
	r_cols.sort()
	var d0_r: M2DeckOps.DeckInfo = ops_r.get_decks()[0]
	for o: GridModel.Occupant in grid_r.get_all_occupants():
		if r0.cells.has(o.origin) and (o.block_type == &"pump_1x1" or o.block_type == &"kappa_twin_turbopump_2x1"):
			grid_r.remove_occupant(o.id)
	var norm_cell := Vector2i(int(r_cols[0]), d0_r.floor_row)
	var twin_cell := Vector2i(int(r_cols[2]), d0_r.floor_row)
	_place_card_at(w_rep, &"pump_1x1", norm_cell)
	_place_card_at(w_rep, &"kappa_twin_turbopump_2x1", twin_cell)
	_ensure_powered(w_rep)
	f_r.rebuild_topology()
	var eff_norm: bool = f_r.is_pump_cell_effective(norm_cell) and f_r.is_pump_cell_redundant(twin_cell)
	var d_before_rep: float = f_r.get_pump_design_load()
	var ctl_rep := _preview_with_pure_controller(w_rep, BuildController.BuildMode.REMOVE)
	var warn_rep: String = ctl_rep.get_stability_preview_warning(norm_cell)
	var g_before_hp: float = f_r.get_pump_diversion_multiplier_for_load(d_before_rep, 1)
	var expected_d_after_rep: float = d_before_rep - 1.0 + 2.0
	var g_after_exp: float = f_r.get_pump_diversion_multiplier_for_load(expected_d_after_rep, 1)
	var warn_expect_str := "接替泵投入后，高压夜排水分流效率预计由 %.0f%% 降至 %.0f%%" % [g_before_hp * 100.0, g_after_exp * 100.0]
	# 实拆验证真实选泵顺位（同层靠左已生效普通泵被拆后由冗余双联接替）与 D 变化
	grid_r.remove_occupant(grid_r.get_occupant_id_at(norm_cell))
	f_r.rebuild_topology()
	var real_d_after: float = f_r.get_pump_design_load()
	var real_repl_cell: Vector2i = Vector2i(-1, -1)
	for comp_after: FloodSystem.Compartment in f_r.get_compartments():
		if comp_after.effective_pump_cell == twin_cell:
			real_repl_cell = comp_after.effective_pump_cell
	ctl_rep.free()
	_check("S20 拆生效泵由冗余异功率泵接替：预览 D/G 与真实接替选泵顺位一致（普通 1→双联 2，D %.0f→%.0f）" % [d_before_rep, real_d_after],
		eff_norm and warn_rep.contains(warn_expect_str) and is_equal_approx(real_d_after, expected_d_after_rep) and real_repl_cell == twin_cell)
	_close_world(w_rep)


func _expected_real_frac_after(volume: float, cap_after: float, sink_mult: float) -> float:
	return clampf((volume / maxf(0.001, cap_after)) * sink_mult, 0.0, 1.0)


func _s20_4f_soft_warning_nonblocking() -> void:
	var g: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g)
	await get_tree().process_frame
	g.set_process(false)
	g._view.hull_tiers.unlocked_tier_index = 2
	g._economy.add_scrap(20000, &"s20_4f_grant")
	_expand_sandbox_hull(g, 12, 3)
	var ops: M2DeckOps = g._ops
	var f: FloodSystem = g._flood
	var w: Dictionary = {"grid": g._grid, "ops": ops, "flood": f}
	for _i in range(20):
		if ops.physics.get_required_support(3) + 1.0 <= ops.physics.get_provided_support(3) + 0.0001:
			break
		var pcell := _find_place_on_deck(w, &"keel_pillar_1x2", 2)
		if pcell.x < 0:
			break
		_place_card_at(w, &"keel_pillar_1x2", pcell)
		f.rebuild_topology()

	var ctl: BuildController = g._controller
	ctl.select_block(&"kappa_twin_turbopump_2x1")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	var d3: M2DeckOps.DeckInfo = ops.get_decks()[3]
	var cols3: Array[int] = ops.get_built_columns(3)
	cols3.sort()
	var target_cell := Vector2i(int(cols3.front()), d3.floor_row)
	var card_twin := _card_def(&"kappa_twin_turbopump_2x1")
	# 预留最左候选位，左侧第 3 列起最多再放 5 台双联泵，纯数学扫描跨越深吃水/高层过重的精确水位
	for k_extra in range(6):
		f.rebuild_topology()
		# 补足到 k_extra 台额外泵（放在保留格右侧）
		var have_extra := 0
		for o: GridModel.Occupant in g._grid.get_all_occupants():
			if o.block_type == &"kappa_twin_turbopump_2x1" and o.origin.x > target_cell.x:
				have_extra += 1
		for _e in range(have_extra, k_extra):
			var put := false
			for xx: int in ops.get_built_columns(3):
				if xx <= target_cell.x + 1:
					continue
				var pc := Vector2i(xx, d3.floor_row)
				var porig := FurnitureSpace.placement_origin(ops, pc, card_twin)
				if FurnitureSpace.check(g._grid, ops, porig, card_twin) == M2DeckOps.OK:
					if _place_card_at(w, &"kappa_twin_turbopump_2x1", pc) != GridModel.NO_OCCUPANT:
						put = true
						break
			if not put:
				break
		f.rebuild_topology()
		var phys: ShipPhysics = ops.physics
		var wt: float = phys.get_block_weight(card_twin, card_twin.id)
		var origin_probe := FurnitureSpace.placement_origin(ops, target_cell, card_twin)
		var shares := phys.get_occupant_floor_shares(origin_probe, card_twin.occupied_size(), ops.furniture_step(card_twin), card_twin, wt, ops)
		for wf_i in range(5, 490):
			var wf := float(wf_i) * 0.002
			var ff_now := clampf(wf * phys.sink_pressure_mult, 0.0, 1.0)
			var m_b := phys.compute_dry_metrics(phys.floor_masses, phys.get_dry_weight(), phys.get_reserve_buoyancy(), ff_now)
			var fm_a := phys.get_floor_masses()
			for fk: Variant in shares.keys():
				fm_a[int(fk)] = float(fm_a.get(int(fk), 0.0)) + float(shares[fk])
			var m_a := phys.compute_dry_metrics(fm_a, phys.get_dry_weight() + wt, phys.get_reserve_buoyancy(), ff_now)
			var txt: String = ctl._preview_draft_delta_text(m_b, m_a)
			if txt.contains("高层过重") or txt.contains("深吃水"):
				for comp: FloodSystem.Compartment in f.get_compartments():
					f.set_level_at(comp.cells[0], wf * 100.0)
				f.rebuild_topology()
				break
		if not ctl.get_stability_preview_warning(target_cell).contains("高层过重") and not ctl.get_stability_preview_warning(target_cell).contains("深吃水"):
			continue
		break

	var pv_final: Dictionary = ctl.get_preview_state(target_cell)
	var found_warn: String = str(pv_final.get("stability_warning", ""))
	var placed_real := false
	if target_cell.x >= 0 and int(pv_final.get("state", -1)) == BuildController.PreviewState.OK:
		placed_real = bool(ctl.place_at(target_cell))
	_check("S20 4F 预览放置双联泵 stability_warning 命中重心/吃水（%s）、support_warning 独立且不阻断合法放置" % found_warn,
		target_cell.x >= 0 and found_warn != "" and (found_warn.contains("高层过重") or found_warn.contains("深吃水"))
		and str(pv_final.get("support_warning", "")) == "" and int(pv_final.get("state", -1)) == BuildController.PreviewState.OK
		and placed_real and g._grid.get_occupant_id_at(target_cell) != GridModel.NO_OCCUPANT)
	g.free()


func _s20_terminal_water_vs_load_text() -> void:
	var g: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(g)
	await get_tree().process_frame
	g.set_process(false)
	# 放置高层重物并设置中等真实积水，使吃水载荷与真实积水占比明显不同
	for _k in range(4):
		_place_card_at({"grid": g._grid, "ops": g._ops, "flood": g._flood}, &"utsuho_solar_furnace_2x2", Vector2i(int(g._ops.get_built_columns(0)[0]) + _k, (g._ops.get_decks()[0] as M2DeckOps.DeckInfo).floor_row))
	for comp: FloodSystem.Compartment in g._flood.get_compartments():
		g._flood.set_level_at(comp.cells[0], 15.0)
	g._flood.rebuild_topology()
	var phys: ShipPhysics = g._ops.physics
	phys.update_water(g._flood.get_compartments(), g._flood.get_stat_modifier_stack())
	var overlay_script: GDScript = preload("res://scenes/voyage_overlay.gd")
	var ov: CanvasLayer = overlay_script.new() as CanvasLayer
	add_child(ov)
	ov.setup(g)
	var col := VBoxContainer.new()
	ov.call("_build_right_column", col, g, g._crew, g.voyage)
	var texts := PackedStringArray()
	for child: Node in col.get_children():
		if child is Label:
			texts.append((child as Label).text)
	var joined := "\n".join(texts)
	var pct_load := roundi(float(phys.load_ratio) * 100.0)
	var pct_real := roundi(float(phys.real_water_fraction) * 100.0)
	_check("S20 终局「船舶终况」文案分离展示吃水档/吃水载荷与实际积水占比（载荷 %d%% ≠ 实水 %d%%）且数值同源" % [pct_load, pct_real],
		joined.contains("吃水档") and joined.contains("吃水载荷 %d%%" % pct_load) and joined.contains("实际积水占比 %d%%" % pct_real)
		and absf(phys.real_water_fraction - float(phys.load_ratio)) > 0.05 and joined.contains("加权水位"))
	ov.free()
	col.free()
	g.free()
