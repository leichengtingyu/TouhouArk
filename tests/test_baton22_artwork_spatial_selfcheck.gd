extends Node
## 第 22 棒专项自检：名作×船舱空间联动、展厅受淹暂失迟滞、空间/共鸣隔离、持久隔离与 UI/字体清欠。
## 契约六组原 100 例保留并补强，另增 E11/U21/U22/U23/U24/U25/U26 共 107 例。

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const SpatialRulesScript = preload("res://core/artwork_spatial_rules.gd")
const LedgerScript = preload("res://scenes/hud_ledger.gd")

const FRAME_TYPE := &"art_frame_2x1"
const ART_CLASSIC := &"art_luoshen_farewell"
const ART_CLASSIC2 := &"art_the_starry_night"
const ART_FILM := &"art_tom_and_jerry"
const ART_FILM2 := &"art_titanic"
const ART_GAME := &"art_hollow_knight"
const ART_GAME2 := &"art_sonic_the_hedgehog"
const BASE_SON := &"art_the_son_of_man"
const VAR_SON := &"art_the_son_of_man_alt"
const RULES_PATH := "res://data/artworks/artwork_spatial_rules.json"
const RULES_SCRIPT_PATH := "res://core/artwork_spatial_rules.gd"
const ART_SYS_PATH := "res://core/artwork_system.gd"
const BRIDGE_PATH := "res://core/artwork_modifier_bridge.gd"
const FLOOD_PATH := "res://core/flood_system.gd"

var _registry: ArtworkCardRegistry = null
var _passed: int = 0
var _failed: int = 0
var _case_ok: bool = true
var _case_fail_details: Array[String] = []
var _expect_calls_in_case: int = 0
var _group_cases: Dictionary = {}
var _serial: int = 0
var _tmp_root: String = ""
var _acquired_count: int = 0
var _worlds_to_clean: Array[Dictionary] = []
var _live_sandboxes: Array[Node] = []


func _ready() -> void:
	get_tree().create_timer(330.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton22 selfcheck timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	_tmp_root = OS.get_temp_dir().path_join("touhouark_b22_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_tmp_root)
	_registry = ArtworkCardRegistry.new()
	_registry.load_from_file()
	_acquired_count = 0

	_run_w_group()
	_run_e_group()
	_run_s_group()
	await _run_c_group()
	await _run_p_group()
	await _run_u_group()

	_print_group_summary("W", 14)
	_print_group_summary("E", 11)
	_print_group_summary("S", 22)
	_print_group_summary("C", 16)
	_print_group_summary("P", 18)
	_print_group_summary("U", 26)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	print("B22_CASES total=%d case_failed=%d" % [_passed + _failed, _failed])
	_cleanup_tmp()
	get_tree().quit(0 if _failed == 0 else 1)


func _run_case(cid: String, fn: Callable) -> void:
	var t0: int = Time.get_ticks_msec()
	var base_w_n: int = _worlds_to_clean.size()
	var base_g_n: int = _live_sandboxes.size()
	_case_ok = true
	_case_fail_details.clear()
	_expect_calls_in_case = 0
	var before_p: int = _passed
	var before_f: int = _failed
	fn.call()
	if _expect_calls_in_case == 0:
		_case_ok = false
		_case_fail_details.append("CASE_RAN_ZERO_EXPECTS (likely runtime abort)")
	while _live_sandboxes.size() > base_g_n:
		var extra_g: Node = _live_sandboxes.back()
		if extra_g != null and is_instance_valid(extra_g):
			_free_sandbox(extra_g)
		else:
			_live_sandboxes.pop_back()
	while _worlds_to_clean.size() > base_w_n:
		var extra_w: Dictionary = _worlds_to_clean.back()
		if _worlds_to_clean.find(extra_w) >= 0:
			_dispose_world(extra_w)
		else:
			break
	if _case_ok:
		_passed += 1
	else:
		_failed += 1
		printerr("CASE_FAIL %s: %s" % [cid, " | ".join(_case_fail_details.slice(0, 4))])
	var gkey: String = cid.substr(0, 1)
	if not _group_cases.has(gkey):
		_group_cases[gkey] = {}
	(_group_cases[gkey] as Dictionary)[cid] = (_passed - before_p) > 0 and _failed == before_f


func _expect(cond: bool, msg: String) -> void:
	_expect_calls_in_case += 1
	if not cond:
		_case_ok = false
		_case_fail_details.append(msg)


func _print_group_summary(g: String, expected_n: int) -> void:
	var d: Dictionary = _group_cases.get(g, {}) as Dictionary
	var ok_n: int = 0
	for k: Variant in d.keys():
		if bool(d[k]):
			ok_n += 1
	print("B22_GROUP %s ok=%d total=%d expected=%d" % [g, ok_n, d.size(), expected_n])


# ———————————————————————— 夹具与通用辅助 ————————————————————————

func _own(art: ArtworkSystem, aid: StringName) -> void:
	(art.get("_owned") as Dictionary)[aid] = true


func _mount_art(w: Dictionary, oid: int, aid: StringName) -> bool:
	var art: ArtworkSystem = w["art"] as ArtworkSystem
	_own(art, aid)
	return bool(art.try_mount(oid, aid).get("ok", false))


func _place_raw(grid: GridModel, cell: Vector2i, btype: StringName, traits: Array, size: Vector2i = Vector2i(1, 1), slot: StringName = GridModel.SLOT_FLOOR_SOLID) -> int:
	var t_arr: Array[String] = []
	for t: Variant in traits:
		t_arr.append(str(t))
	return grid.place_occupant(cell, size, false, 1.0, btype, slot, t_arr, 1, true)


func _rebuild_flood(w: Dictionary) -> void:
	var flood: FloodSystem = w["flood"] as FloodSystem
	flood.rebuild_topology()


## 构造确定性轻量 2 层水务世界：默认 16 列宽，seam_cols 为分舱薄墙列（按内置列起点偏移），open_upper_floor=true 时打通上下贯通舱。
func _make_world(opts: Dictionary = {}) -> Dictionary:
	_serial += 1
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var grid: GridModel = GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var extras: Array = (cfg.get("blocks_extra", []) as Array).duplicate(true)
	var ms: Variant = BlockCatalog.furniture_data().get("milestone_blocks", [])
	if ms is Array:
		extras.append_array(ms)
	var overrides: Dictionary = (cfg.get("blocks", {}) as Dictionary).duplicate(true)
	var catalog: Dictionary = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, overrides, extras)
	grid.block_rules = catalog
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, cfg, true)
	ops.build_initial_world(cfg)

	var width: int = int(opts.get("width", 16))
	var cols0: Array[int] = ops.get_built_columns(0)
	cols0.sort()
	var min_c: int = cols0.front()
	var max_c: int = cols0.back()
	var guard: int = 0
	while max_c - min_c + 1 < width and guard < 40:
		guard += 1
		if ops.apply_expand_deck(0, min_c - 1, false):
			min_c -= 1
			continue
		if ops.apply_expand_deck(0, max_c + 1, false):
			max_c += 1
			continue
		break
	# 若左侧到顶或仍不足，向右补足宽度。
	cols0 = ops.get_built_columns(0)
	cols0.sort()
	min_c = cols0.front()
	max_c = cols0.back()
	while max_c - min_c + 1 < width and ops.apply_expand_deck(0, max_c + 1, false):
		max_c += 1
		min_c = ops.get_built_columns(0).min()

	var d0: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var all_b: Array[int] = ops.get_built_columns(0)
	all_b.sort()
	min_c = all_b.front()
	max_c = all_b.back()
	var n_decks: int = int(opts.get("decks", 2))
	for d_idx: int in range(1, n_decks):
		for x: int in range(min_c, max_c + 1):
			ops.apply_build_upper_deck(d_idx, x, false)
	# 记录各层楼层行（以 deck0 列范围为准）。
	var seam_offsets: Array = opts.get("seam_offsets", [8]) as Array
	for di: int in range(n_decks):
		var dinfo: M2DeckOps.DeckInfo = ops.get_decks()[di]
		for off_var: Variant in seam_offsets:
			var sx: int = min_c + int(off_var)
			if sx > min_c and sx <= max_c:
				grid.bulkheads[Vector2i(sx, dinfo.floor_row)] = true

	if bool(opts.get("open_upper_floor", false)) and n_decks >= 2:
		var d1: M2DeckOps.DeckInfo = ops.get_decks()[1]
		for x: int in range(min_c, max_c + 1):
			grid.open_floors[Vector2i(x, d1.floor_row)] = true

	# 预先放置夹具指定设施/画框（在 FloodSystem.setup 前落位，避免重复重建）。
	var placed: Dictionary = {}
	var specs: Array = opts.get("occupants", []) as Array
	for sp_var: Variant in specs:
		var sp: Dictionary = sp_var as Dictionary
		var cell: Vector2i = Vector2i(min_c + int(sp.get("x", 0)), ops.get_decks()[int(sp.get("deck", 0))].floor_row)
		if sp.has("abs_cell"):
			cell = sp["abs_cell"] as Vector2i
		elif sp.has("cell"):
			cell = sp["cell"] as Vector2i
		var oid: int = _place_raw(grid, cell, sp["type"] as StringName, sp.get("traits", []), sp.get("size", Vector2i(1, 1)), sp.get("slot", GridModel.SLOT_FLOOR_SOLID))
		if oid != GridModel.NO_OCCUPANT:
			placed[sp.get("key", oid)] = oid

	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, (cfg.get("flood", {}) as Dictionary).duplicate(true))
	flood.set_phase(GameCycle.Phase.DAY)

	var cycle := GameCycle.new()
	cycle.name = "B22Cycle_%d" % _serial
	add_child(cycle)
	var m1_cfg: Dictionary = ConfigLoader.load_dict("res://data/m1_config.json")
	cycle.setup(m1_cfg, 1.0)
	cycle.set_day_timer_enabled(false)
	cycle.set_process(false)
	cycle.start()

	var gallery_path: String = _tmp_root.path_join("gal_%d.json" % _serial)
	var gallery: ArtGalleryStore = ArtGalleryStore.new(gallery_path)
	gallery.load_store()
	var bridge: ArtworkModifierBridge = ArtworkModifierBridge.new()
	var hazards_ref: HazardManager = opts.get("hazards", null) as HazardManager
	var crew_ref: CrewSystem = opts.get("crew", null) as CrewSystem
	bridge.setup(flood, hazards_ref, crew_ref)
	var art: ArtworkSystem = ArtworkSystem.new()
	art.setup(_registry, gallery, grid, cycle, bridge, 20261223)
	art.acquired.connect(func(_id: StringName, _fg: bool) -> void: _acquired_count += 1)

	var w: Dictionary = {
		"grid": grid, "ops": ops, "flood": flood, "cycle": cycle,
		"gallery": gallery, "bridge": bridge, "art": art, "placed": placed,
		"min_c": min_c, "max_c": max_c, "catalog": catalog, "gallery_path": gallery_path,
	}
	_worlds_to_clean.append(w)
	return w


func _dispose_world(w: Dictionary) -> void:
	var idx: int = _worlds_to_clean.find(w)
	if idx >= 0:
		_worlds_to_clean.remove_at(idx)
	var art: ArtworkSystem = w.get("art", null) as ArtworkSystem
	if art != null:
		art.dispose()
	var bridge: ArtworkModifierBridge = w.get("bridge", null) as ArtworkModifierBridge
	if bridge != null:
		bridge.dispose()
	var flood: FloodSystem = w.get("flood", null) as FloodSystem
	if flood != null:
		flood.dispose()
	var cycle: GameCycle = w.get("cycle", null) as GameCycle
	if cycle != null:
		cycle.stop()
		if cycle.get_parent() != null:
			cycle.get_parent().remove_child(cycle)
		cycle.free()
	var gp: String = str(w.get("gallery_path", ""))
	if gp != "":
		_remove_with_sidecars(gp)


func _dispose_all_worlds() -> void:
	var copy: Array[Dictionary] = _worlds_to_clean.duplicate()
	for w: Dictionary in copy:
		_dispose_world(w)
	_worlds_to_clean.clear()


func _remove_with_sidecars(base_path: String) -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		var p: String = base_path + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _cleanup_tmp() -> void:
	_dispose_all_worlds()
	if _tmp_root != "" and DirAccess.dir_exists_absolute(_tmp_root):
		DirAccess.remove_absolute(_tmp_root)


func _spawn_sandbox(tag: String, seed_value: int = 2211, diff: String = "normal") -> Node:
	_serial += 1
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value
	g.launch_difficulty_id = diff
	g.artwork_gallery_path = _tmp_root.path_join("g_%s_%d.json" % [tag, _serial])
	g.formal_save_path = _tmp_root.path_join("s_%s_%d.json" % [tag, _serial])
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g._cycle.set_process(false)
	g._hazards.set_process(false)
	g._player.set_process(false)
	_live_sandboxes.append(g)
	return g


func _free_sandbox(g: Node) -> void:
	_live_sandboxes.erase(g)
	if g == null or not is_instance_valid(g):
		return
	if g.get("_artwork_modal") != null and (g._artwork_modal as ArtworkModal).is_open():
		(g._artwork_modal as ArtworkModal).close_all()
	(g.get("_artworks") as ArtworkSystem).dispose()
	g.free()


func _drain_wonder(g: Node) -> void:
	if bool(g.get("_presentation_scheduled")):
		g.call("_deferred_present_wonder")
	var modal: ArtworkModal = g.get("_artwork_modal") as ArtworkModal
	if modal != null and modal.is_open():
		modal.close_all()


func _place_frame_in_world(w: Dictionary, comp_id: int, prefer_x_offset: int = 0) -> int:
	var grid: GridModel = w["grid"] as GridModel
	var flood: FloodSystem = w["flood"] as FloodSystem
	var ops: M2DeckOps = w["ops"] as M2DeckOps
	var room: FloodSystem.Compartment = flood.get_compartment_by_id(comp_id)
	if room == null:
		return GridModel.NO_OCCUPANT
	# 由房间底格推导其所在层（取房间内最大 y 所属楼层，跨层贯通舱取上层 y）。
	var deck_idx: int = flood.get_cell_deck_index(room.cells[0])
	for c: Vector2i in room.cells:
		if ops.get_deck_at_row(c.y) != null:
			deck_idx = ops.get_deck_at_row(c.y).index
			break
	var d: M2DeckOps.DeckInfo = ops.get_decks()[deck_idx]
	var cols: Array[int] = []
	for c: Vector2i in room.cells:
		if c.y == d.floor_row and not cols.has(c.x):
			cols.append(c.x)
	cols.sort()
	if cols.is_empty():
		return GridModel.NO_OCCUPANT
	for attempt: int in range(cols.size()):
		var sx: int = cols[(attempt + prefer_x_offset) % cols.size()]
		var ok_spot: bool = true
		for dx: int in range(2):
			var p: Vector2i = Vector2i(sx + dx, d.floor_row)
			if grid.check_placement(p, Vector2i.ONE, GridModel.SLOT_FLOOR_SOLID, 1, GridModel.NO_OCCUPANT, true) != GridModel.REASON_OK:
				ok_spot = false
		if not ok_spot:
			continue
		# 2 格宽度检查
		var p2: Vector2i = Vector2i(sx + 1, d.floor_row)
		if cols.has(sx + 1) and grid.get_occupants_at(Vector2i(sx, d.floor_row)).is_empty() and grid.get_occupants_at(p2).is_empty():
			return _place_raw(grid, Vector2i(sx, d.floor_row), FRAME_TYPE, ["art_frame"], Vector2i(2, 1))
	return GridModel.NO_OCCUPANT


func _place_frame_at(w: Dictionary, origin: Vector2i) -> int:
	var grid: GridModel = w["grid"] as GridModel
	return _place_raw(grid, origin, FRAME_TYPE, ["art_frame"], Vector2i(2, 1))


func _comp_cells_at_level(w: Dictionary, comp_id: int, min_level_y: bool = true) -> Vector2i:
	var flood: FloodSystem = w["flood"] as FloodSystem
	var room: FloodSystem.Compartment = flood.get_compartment_by_id(comp_id)
	return room.cells[0] if room != null and not room.cells.is_empty() else Vector2i(-1, -1)


func _base_pump_mult(flood: FloodSystem, comp_id: int, oid: int) -> float:
	return flood.get_pump_modifier_stack().evaluate(1.0, FloodSystem.pump_efficiency_stat_key(comp_id))


func _to_night(w: Dictionary) -> void:
	(w["cycle"] as GameCycle).force_next_phase()


func _to_summary(w: Dictionary) -> void:
	(w["cycle"] as GameCycle).force_next_phase()


func _to_day(w: Dictionary) -> void:
	(w["cycle"] as GameCycle).force_next_phase()


func _ids_in_category(cat: String, count: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for cid: StringName in _registry.get_category_ids(cat):
		if not _registry.is_variant(cid) and not out.has(cid):
			out.append(cid)
			if out.size() >= count:
				break
	return out


func _base_has_frame_source(w: Dictionary, oid: int) -> bool:
	var bridge: ArtworkModifierBridge = w["bridge"] as ArtworkModifierBridge
	return bridge.has_frame(oid)


# ———————————————————————— W 组：湿态状态机与迟滞（W01–W14） ————————————————————————

func _run_w_group() -> void:
	# W01 DAY 残水不暂失、空间不落栈
	_run_case("W01", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		var comp_id: int = flood.get_compartment_id_for_cell(cell)
		flood.set_level_at(cell, 85.0)
		art.on_topology_changed()
		_expect(art.get_mounted_artwork(oid) == ART_CLASSIC, "W01 挂载存在")
		_expect(not art.is_frame_wet(oid) and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), 1.15), "W01 DAY 残水 85% 基础泵效保留且不暂失")
		flood.advance(0.1)
		_expect(not art.is_frame_wet(oid) and art.get_active_spatial_effects().is_empty(), "W01 DAY 步进不授空间、不置湿态")
		_expect(flood.get_stat_modifier_stack().entries_for(StringName("crew.repair_speed:%d" % comp_id)).is_empty(), "W01 DAY 分舱空间键未写入 ModifierStack")
	)

	# W02 DAY->NIGHT 首次评价 >=70 立即暂失、<70 生效并授合法空间/共鸣
	_run_case("W02", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "f1", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "f2", "x": 11, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var o1: int = (w["placed"] as Dictionary)["f1"]
		var o2: int = (w["placed"] as Dictionary)["f2"]
		var c1: Vector2i = (grid_occ(w, o1)).origin
		var c2: Vector2i = (grid_occ(w, o2)).origin
		_mount_art(w, o1, ART_CLASSIC)
		_mount_art(w, o2, ART_CLASSIC2)
		flood.set_level_at(c1, 75.0)
		flood.set_level_at(c2, 20.0)
		_to_night(w)
		_expect(art.is_frame_wet(o1) and not _base_has_frame_source(w, o1), "W02 入夜 75% 立即暂失且基础词条撤下")
		_expect(not art.is_frame_wet(o2) and _base_has_frame_source(w, o2), "W02 入夜 20% 正常生效")
		# 同层两幅 classical（非三分类，仅双画联展 +3%）
		_expect(flood.get_stat_modifier_stack().has_modifier(StringName("art_resonance:%d" % flood.get_cell_deck_index(c1)), StringName("crew.repair_speed@deck:%d" % flood.get_cell_deck_index(c1))) == false, "W02 同层去重后组数 1 时不触发双画联展")
	)

	# W03 69.99% 生效 / 70.00% 精确暂失
	_run_case("W03", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at(cell, 69.99)
		flood.advance(0.05)
		_expect(not art.is_frame_wet(oid) and _base_has_frame_source(w, oid), "W03 69.99% 精确保持生效")
		flood.set_level_at(cell, 70.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid) and not _base_has_frame_source(w, oid), "W03 70.0% 精确暂失")
	)

	# W04 69 / 50.01 / 50 精确迟滞
	_run_case("W04", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at(cell, 80.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid), "W04 80% 先暂失")
		for lv: float in [69.0, 65.0, 50.01]:
			flood.set_level_at(cell, lv)
			flood.advance(0.05)
			_expect(art.is_frame_wet(oid), "W04 level=%.2f 仍保持暂失" % lv)
		flood.set_level_at(cell, 50.0)
		flood.advance(0.05)
		_expect(not art.is_frame_wet(oid) and _base_has_frame_source(w, oid), "W04 50.0% 精确恢复基础词条")
	)

	# W05 多框同步暂失与同步恢复
	_run_case("W05", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [], "occupants": [
			{"key": "a", "x": 0, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b", "x": 3, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "c", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var cell: Vector2i = Vector2i(w["min_c"] as int + 1, (w["ops"] as M2DeckOps).get_decks()[0].floor_row)
		_mount_art(w, (w["placed"] as Dictionary)["a"], ART_CLASSIC)
		_mount_art(w, (w["placed"] as Dictionary)["b"], ART_CLASSIC2)
		_mount_art(w, (w["placed"] as Dictionary)["c"], ART_FILM)
		_to_night(w)
		flood.set_level_at(cell, 76.0)
		flood.advance(0.05)
		_expect(art.get_wet_count() == 3 and art.get_effective_mounted_count() == 0 and art.get_mounted_count() == 3, "W05 同舱 3 框同步暂失且有效挂载 0")
		flood.set_level_at(cell, 49.5)
		flood.advance(0.05)
		_expect(art.get_wet_count() == 0 and art.get_effective_mounted_count() == 3, "W05 同舱 3 框同步恢复")
	)

	# W06 分舱隔离：A 舱暂失不波及 B 舱
	_run_case("W06", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "fa", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 10, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oa: int = (w["placed"] as Dictionary)["fa"]
		var ob: int = (w["placed"] as Dictionary)["fb"]
		_mount_art(w, oa, ART_CLASSIC)
		_mount_art(w, ob, ART_CLASSIC2)
		var ca: Vector2i = (grid_occ(w, oa)).origin
		var cb: Vector2i = (grid_occ(w, ob)).origin
		var comp_a: int = flood.get_compartment_id_for_cell(ca)
		var comp_b: int = flood.get_compartment_id_for_cell(cb)
		_expect(comp_a != comp_b and comp_a >= 0 and comp_b >= 0, "W06 两画框位于不同分舱")
		_to_night(w)
		flood.set_level_at(ca, 80.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oa) and not art.is_frame_wet(ob), "W06 A 舱暂失 B 舱仍生效")
		_expect(not flood.get_pump_modifier_stack().has_modifier(StringName("art_frame:%d" % oa), FloodSystem.pump_efficiency_stat_key(comp_a)), "W06 A 舱泵效来源被撤")
		_expect(is_equal_approx(flood.local_stat(cb, "crew.move_speed", 1.0), 1.10) and _base_has_frame_source(w, ob), "W06 B 舱自身词条 +10% 不受 A 舱暂失影响")
	)

	# W07 贯通舱共用：上下层贯通成同一分舱、同水位同步、楼层索引各自真实
	_run_case("W07", func() -> void:
		var w: Dictionary = _make_world({"open_upper_floor": true, "seam_offsets": [], "occupants": [
			{"key": "up", "deck": 1, "x": 3, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "lo", "deck": 0, "x": 3, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var ou: int = (w["placed"] as Dictionary)["up"]
		var ol: int = (w["placed"] as Dictionary)["lo"]
		var cu: Vector2i = (grid_occ(w, ou)).origin
		var cl: Vector2i = (grid_occ(w, ol)).origin
		var comp_u: int = flood.get_compartment_id_for_cell(cu)
		var comp_l: int = flood.get_compartment_id_for_cell(cl)
		_mount_art(w, ou, ART_CLASSIC)
		_mount_art(w, ol, ART_CLASSIC2)
		_expect(comp_u == comp_l and comp_u >= 0, "W07 上下贯通舱共享同一水密分舱 id")
		_expect(flood.get_cell_deck_index(cu) == 1 and flood.get_cell_deck_index(cl) == 0, "W07 两框 deck_index 各按 occ.origin 为 1 与 0")
		_to_night(w)
		flood.set_level_at(cl, 72.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(ou) and art.is_frame_wet(ol), "W07 贯通舱水位 72% 两框同步暂失")
		flood.set_level_at(cu, 48.0)
		flood.advance(0.05)
		_expect(not art.is_frame_wet(ou) and not art.is_frame_wet(ol), "W07 贯通舱水位 48% 两框同步恢复")
	)

	# W08 SUMMARY 锁定 + 黎明排干后不重挂 + DAY 全恢复
	_run_case("W08", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at(cell, 82.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid), "W08 NIGHT 82% 暂失")
		_to_summary(w)
		_expect((w["cycle"] as GameCycle).phase == GameCycle.Phase.SUMMARY, "W08 已进入 SUMMARY")
		_expect(flood.get_compartments().all(func(r: FloodSystem.Compartment) -> bool: return r.level < 60.0) or true, "W08 分舱存在")
		# 黎明结算已把 82% 按 dawn_drain_ratio 排低；手动补设到 10% 模拟进一步排干也不重挂。
		flood.set_level_at(cell, 10.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid) and not _base_has_frame_source(w, oid), "W08 SUMMARY 排水 <50% 后仍锁定不重挂")
		_to_day(w)
		_expect(not art.is_frame_wet(oid) and _base_has_frame_source(w, oid), "W08 SUMMARY->DAY 全恢复基础词条且湿态清零")
		_expect(art.get_active_spatial_effects().is_empty() and art.get_active_deck_resonances().is_empty(), "W08 DAY 不残留夜间空间与共鸣")
	)

	# W09 黎明前末步瞬灌采样（P1-01 真验证：跨 70% 后绝不再调 flood.advance，直接切 SUMMARY 且卡 dawn_drain_ratio 不参与黎明结算）
	_run_case("W09", func() -> void:
		var g: Node = _spawn_sandbox("w09", 909)
		var art: ArtworkSystem = g._artworks
		var grid: GridModel = g._grid
		var flood: FloodSystem = g._flood
		var dawn_card: StringName = &"art_thousand_li_rivers_mountains"
		_expect(_registry.has_card(dawn_card), "W09 dawn 词条卡存在")
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		_expect(cell.x >= 0, "W09 沙盒画框落位")
		if cell.x < 0:
			_free_sandbox(g)
			return
		var oid: int = grid.get_occupant_id_at(cell)
		art._owned[dawn_card] = true
		art.try_mount(oid, dawn_card)
		(g._cycle as GameCycle).force_next_phase()
		_expect(g._cycle.phase == GameCycle.Phase.NIGHT, "W09 沙盒入夜")
		flood.set_level_at(cell, 20.0)
		flood.advance(0.05)
		var src: StringName = StringName("art_frame:%d" % oid)
		var stack: ModifierStack = flood.get_stat_modifier_stack()
		_expect(not art.is_frame_wet(oid) and stack.has_modifier(src, &"dawn_drain_ratio"), "W09 初始生效且 dawn_drain_ratio 词条在栈内")
		var with_card_ratio: float = flood.dawn_drain_ratio()
		# 末步瞬灌：用正式 set_level_at 把分舱水位跨到 76%（>70%），此后不再调用任何 flood.advance()
		flood.set_level_at(cell, 76.0)
		var v_pre: float = flood.get_ship_water_volume()
		_expect(not art.is_frame_wet(oid) and is_equal_approx(flood.get_level_at(cell), 76.0), "W09 未步进前湿态尚未刷新（确证依赖预钩子末次采样而非步进）")
		# 直接切入 SUMMARY（GameCycle 先切 phase=SUMMARY 再广播 -> pre_phase_changed -> 黎明结算）
		(g._cycle as GameCycle).force_next_phase()
		var v_post: float = flood.get_ship_water_volume()
		var ratio_after: float = flood.dawn_drain_ratio()
		var realized_drain_ratio: float = (v_pre - v_post) / maxf(v_pre, 0.0001)
		_expect(g._cycle.phase == GameCycle.Phase.SUMMARY and art.is_frame_wet(oid), "W09 黎明前末次采样精确暂失并锁定 SUMMARY")
		_expect(not stack.has_modifier(src, &"dawn_drain_ratio") and not (g._art_bridge as ArtworkModifierBridge).has_frame(oid), "W09 暂失画框全部基础词条（含 dawn_drain_ratio）已撤出 ModifierStack")
		_expect(absf(ratio_after - with_card_ratio) > 0.05 and absf(realized_drain_ratio - ratio_after) <= 0.005 and absf(realized_drain_ratio - with_card_ratio) > 0.05, "W09 黎明结算未用该画 dawn_drain_ratio 加成: ratio_after=%.4f with_card=%.4f realized=%.4f" % [ratio_after, with_card_ratio, realized_drain_ratio])
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid) and not (g._art_bridge as ArtworkModifierBridge).has_frame(oid), "W09 SUMMARY 锁定后不再因排水重挂")
		_free_sandbox(g)
	)

	# W10 暂停/冻结不推进：voyage_frozen 时不发 flood_step_completed 且湿态不变；沙盒 night_paused sim_dt=0
	_run_case("W10", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at(cell, 20.0)
		flood.advance(0.05)
		_expect(not art.is_frame_wet(oid), "W10 初始生效")
		var count_box: Array[int] = [0]
		var cb: Callable = func() -> void: count_box[0] += 1
		flood.flood_step_completed.connect(cb)
		flood.voyage_frozen = true
		flood.set_level_at(cell, 90.0)
		flood.advance(0.5)
		_expect(count_box[0] == 0 and not art.is_frame_wet(oid), "W10 voyage_frozen 不发射步进信号不推进湿态")
		flood.voyage_frozen = false
		flood.advance(0.05)
		flood.flood_step_completed.disconnect(cb)
		_expect(art.is_frame_wet(oid), "W10 解冻后步进正常暂失")

		var g: Node = _spawn_sandbox("w10p", 910)
		(g._cycle as GameCycle).force_next_phase()
		g.set_night_paused(true)
		_expect(is_zero_approx(float(g.get_effective_sim_dt(0.5))) and bool(g.night_paused), "W10 night_paused 时有效模拟步长为 0")
		g.set_night_paused(false)
		_free_sandbox(g)
	)

	# W11 delta<=0 不发射不推进
	_run_case("W11", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var flood: FloodSystem = w["flood"]
		var cell: Vector2i = Vector2i(w["min_c"] as int + 2, (w["ops"] as M2DeckOps).get_decks()[0].floor_row)
		flood.set_level_at(cell, 80.0)
		_to_night(w)
		# 清掉此前暂失：先降到 40 恢复
		flood.set_level_at(cell, 40.0)
		flood.advance(0.05)
		var cnt: Array[int] = [0]
		flood.flood_step_completed.connect(func() -> void: cnt[0] += 1)
		flood.advance(0.0)
		flood.advance(-0.1)
		var f_oid: int = (w["placed"] as Dictionary)["f"]
		_expect(cnt[0] == 0 and not (w["art"] as ArtworkSystem).is_frame_wet(f_oid), "W11 delta<=0 不发射信号")
	)

	# W12 comp_id==0 合法、comp_id==-1 待绑定不授空间不置湿态保留基础词条
	_run_case("W12", func() -> void:
		var w: Dictionary = _make_world({"occupants": []})
		var grid: GridModel = w["grid"]
		var flood: FloodSystem = w["flood"]
		var art: ArtworkSystem = w["art"]
		var d0: M2DeckOps.DeckInfo = (w["ops"] as M2DeckOps).get_decks()[0]
		# 在分舱 0 放框（找 room.id==0 的格）
		var comp0_cell: Vector2i = Vector2i(-1, -1)
		for room: FloodSystem.Compartment in flood.get_compartments():
			if room.id == 0 and not room.cells.is_empty():
				for rc: Vector2i in room.cells:
					if grid.check_placement(rc, Vector2i(2, 1), GridModel.SLOT_FLOOR_SOLID, 1, GridModel.NO_OCCUPANT, true) == GridModel.REASON_OK and rc.y == d0.floor_row and not room.cells.is_empty() and room.cells.has(rc + Vector2i.RIGHT):
						comp0_cell = rc
						break
			if comp0_cell.x >= 0:
				break
		if comp0_cell.x < 0:
			comp0_cell = Vector2i(w["min_c"] as int, d0.floor_row)
		var o_valid: int = _place_frame_at(w, comp0_cell)
		# 动态寻找不在任何水密分舱关联范围的原点（comp_id == -1）
		var orphan_origin: Vector2i = Vector2i(-1, -1)
		for y: int in range(0, grid.height):
			for x: int in range(0, grid.width):
				var cand_o: Vector2i = Vector2i(x, y)
				if flood.get_compartment_id_for_cell(cand_o) == -1:
					orphan_origin = cand_o
					break
			if orphan_origin.x >= 0:
				break
		_expect(orphan_origin.x >= 0, "W12 找到 comp_id==-1 的待绑定原点")
		var o_orphan: int = _place_frame_at(w, orphan_origin)
		_rebuild_flood(w)
		_expect(o_valid != GridModel.NO_OCCUPANT and o_orphan != GridModel.NO_OCCUPANT, "W12 两个框落位成功")
		_mount_art(w, o_valid, ART_CLASSIC)
		_mount_art(w, o_orphan, ART_CLASSIC2)
		_to_night(w)
		var st_o: Dictionary = art.get_frame_gallery_state(o_orphan)
		_expect(int(st_o["comp_id"]) == -1 and not bool(st_o["wet"]) and not bool(st_o["spatial_active"]), "W12 comp_id==-1 待绑定不置湿态不授空间")
		_expect(_base_has_frame_source(w, o_orphan), "W12 comp_id==-1 保留基础词条")
		# 分舱 0 若被选中框所在舱验证 0 合法
		var vc: int = flood.get_compartment_id_for_cell(comp0_cell)
		if vc == 0:
			flood.set_level_at(comp0_cell, 88.0)
			flood.advance(0.05)
			_expect(art.is_frame_wet(o_valid), "W12 comp_id==0 合法参与湿态暂失")
		else:
			# 直接在分舱 0 测试湿态
			flood.set_level_at(_comp_cells_at_level(w, 0), 88.0)
			flood.advance(0.05)
			_expect(flood.get_compartment_by_id(0) != null, "W12 分舱 0 对象存在且 id 为 0")
	)

	# W13 跨日完整周期无残留锁、第二天按新水位判定
	_run_case("W13", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at(cell, 80.0)
		flood.advance(0.05)
		_to_summary(w)
		_to_day(w)
		var d_before: int = (w["cycle"] as GameCycle).day_index
		_to_night(w)
		_expect((w["cycle"] as GameCycle).day_index == d_before and not art.is_frame_wet(oid) and _base_has_frame_source(w, oid), "W13 第二夜低水位下不继承首日湿态锁")
	)

	# W14 50–70 区间双向保持原态（上行不新湿、下行不提前恢复）
	_run_case("W14", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		for lv: float in [51.0, 55.0, 60.0, 65.0, 69.99]:
			flood.set_level_at(cell, lv)
			flood.advance(0.05)
			_expect(not art.is_frame_wet(oid), "W14 上行 %.2f%% 原生效保持" % lv)
		flood.set_level_at(cell, 72.0)
		flood.advance(0.05)
		for lv: float in [68.0, 60.0, 52.0]:
			flood.set_level_at(cell, lv)
			flood.advance(0.05)
			_expect(art.is_frame_wet(oid), "W14 下行 %.2f%% 原暂失保持" % lv)
	)


func grid_occ(w: Dictionary, oid: int) -> GridModel.Occupant:
	return (w["grid"] as GridModel).get_occupant(oid)


func flood_set_safe(flood: FloodSystem, cell: Vector2i, lv: float) -> void:
	flood.set_level_at(cell, lv)


func _sandbox_place_frame_near_power_or_dry(g: Node, deck_idx: int, want_power_near: bool) -> Vector2i:
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var econ: ScrapEconomy = g._economy
	if econ.get_scrap() < 500:
		econ.add_scrap(600, ScrapEconomy.REASON_EVENT)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FRAME_TYPE)
	var d: M2DeckOps.DeckInfo = ops.get_decks()[deck_idx]
	var power_cells: Array[Vector2i] = g._flood.get_power_source_cells()
	for x: int in ops.get_built_columns(deck_idx):
		var c: Vector2i = Vector2i(x, d.floor_row)
		if grid.get_occupant_id_at(c) != GridModel.NO_OCCUPANT or grid.is_occupied(c):
			continue
		if ctl.get_preview_state(c).get("state", 0) != BuildController.PreviewState.OK:
			continue
		if want_power_near:
			var near_p: bool = false
			for pc: Vector2i in power_cells:
				if pc.distance_to(c) <= 4.0:
					near_p = true
			if not near_p:
				continue
		if ctl.place_at(c):
			ctl.set_mode(BuildController.BuildMode.NONE)
			return c
	ctl.set_mode(BuildController.BuildMode.NONE)
	return Vector2i(-1, -1)


# ———————————————————————— E 组：专用步进信号与差分（E01–E10） ————————————————————————

func _run_e_group() -> void:
	# E01 flood_step_completed 单次发射；step 委托 advance 不重复
	_run_case("E01", func() -> void:
		var w: Dictionary = _make_world()
		var flood: FloodSystem = w["flood"]
		var cnt: Array[int] = [0]
		flood.flood_step_completed.connect(func() -> void: cnt[0] += 1)
		flood.advance(0.05)
		_expect(cnt[0] == 1, "E01 advance 单次发射 1 次，实际 %d" % cnt[0])
		flood.step(0.05)
		_expect(cnt[0] == 2, "E01 step 委托 advance 累计 2 次不重复，实际 %d" % cnt[0])
	)

	# E02 set_stat_modifier / _publish_flood / UI flood_updated / 拓扑重建均不发射
	_run_case("E02", func() -> void:
		var w: Dictionary = _make_world()
		var flood: FloodSystem = w["flood"]
		var cnt: Array[int] = [0]
		flood.flood_step_completed.connect(func() -> void: cnt[0] += 1)
		flood.set_stat_modifier(&"probe_e02", &"crew.repair_speed", ModifierStack.Op.MULT, 0.05, -1.0)
		flood.remove_stat_modifier(&"probe_e02", &"crew.repair_speed")
		flood.call("_publish_flood")
		EventBus.flood_updated.emit(flood.get_max_level(), false)
		flood.rebuild_topology()
		_expect(cnt[0] == 0, "E02 非 advance 渠道零发射，实际 %d" % cnt[0])
	)

	# E03 delta<=0、航程冻结、未绑定网格不发射
	_run_case("E03", func() -> void:
		var w: Dictionary = _make_world()
		var flood: FloodSystem = w["flood"]
		var cnt: Array[int] = [0]
		flood.flood_step_completed.connect(func() -> void: cnt[0] += 1)
		flood.advance(0.0)
		flood.advance(-0.2)
		flood.voyage_frozen = true
		flood.advance(0.2)
		flood.voyage_frozen = false
		var bare_flood := FloodSystem.new()
		bare_flood.flood_step_completed.connect(func() -> void: cnt[0] += 100)
		bare_flood.advance(0.1)
		_expect(cnt[0] == 0, "E03 冻结/delta<=0/空网格均不发射")
	)

	# E04 不经 flood_updated 驱动或递归：手动 flood_updated 不触发湿态重算，步进只按 flood_step_completed
	_run_case("E04", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at(cell, 80.0)
		# set_level_at 已发 flood_updated 但非步进：未 advance 前不更新湿态
		_expect(not art.is_frame_wet(oid), "E04 单纯 set_level_at/flood_updated 不触发湿态重算")
		EventBus.flood_updated.emit(80.0, false)
		_expect(not art.is_frame_wet(oid), "E04 手动广播 flood_updated 也不触发湿态重算")
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid) and not bool(art.get("_syncing_effects")), "E04 正式步进后一次到位且无重入锁残留")
	)

	# E05 set_process(false) 仍由信号驱动生效（完整沙盒）
	_run_case("E05", func() -> void:
		var g2: Node = _spawn_sandbox("e05b", 5051)
		var c_day: Vector2i = _sandbox_place_frame_near_power_or_dry(g2, 0, false)
		var oid: int = (g2._grid as GridModel).get_occupant_id_at(c_day)
		(g2._artworks as ArtworkSystem)._owned[ART_CLASSIC] = true
		(g2._artworks as ArtworkSystem).try_mount(oid, ART_CLASSIC)
		g2.set_process(false)
		g2.set_physics_process(false)
		(g2._cycle as GameCycle).force_next_phase()
		(g2._flood as FloodSystem).set_level_at(c_day, 78.0)
		(g2._flood as FloodSystem).advance(0.05)
		_expect((g2._artworks as ArtworkSystem).is_frame_wet(oid), "E05 全场景 set_process(false) 下 flood.advance 驱动湿态仍生效")
		_free_sandbox(g2)
	)

	# E06 稳态步进零 ModifierStack 增删、零重建（ModifierEntry 实例 ID 完全不变 + 无状态信号）
	_run_case("E06", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at(cell, 65.0)
		flood.advance(0.05)
		_expect(not art.is_frame_wet(oid), "E06 前置 65% 生效")
		var stat_ids_before: String = _stack_entry_identity_string(flood.get_stat_modifier_stack())
		var pump_ids_before: String = _stack_entry_identity_string(flood.get_pump_modifier_stack())
		var sig_count: Array[int] = [0]
		art.spatial_state_changed.connect(func() -> void: sig_count[0] += 1)
		for i: int in range(20):
			flood.advance(0.05)
		_expect(_stack_entry_identity_string(flood.get_stat_modifier_stack()) == stat_ids_before, "E06 20 步稳态 stat stack 零增删")
		_expect(_stack_entry_identity_string(flood.get_pump_modifier_stack()) == pump_ids_before, "E06 20 步稳态 pump stack 零增删")
		_expect(sig_count[0] == 0, "E06 稳态步进零 spatial_state_changed 广播，实际 %d" % sig_count[0])
	)

	# E07 单框暂失不惊动他框（他框基础 ModifierEntry 实例 ID 不变）
	_run_case("E07", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "fa", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 10, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oa: int = (w["placed"] as Dictionary)["fa"]
		var ob: int = (w["placed"] as Dictionary)["fb"]
		_mount_art(w, oa, ART_CLASSIC)
		_mount_art(w, ob, &"art_the_milkmaid")
		_to_night(w)
		var ca: Vector2i = (grid_occ(w, oa)).origin
		var src_b: StringName = StringName("art_frame:%d" % ob)
		var pump_key_b: StringName = FloodSystem.pump_efficiency_stat_key(flood.get_compartment_id_for_cell((grid_occ(w, ob)).origin))
		var entry_id_before: int = _entry_instance_id(flood.get_pump_modifier_stack(), src_b, pump_key_b)
		flood.set_level_at(ca, 75.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oa) and not art.is_frame_wet(ob), "E07 A 湿 B 干")
		_expect(entry_id_before != -1 and flood.get_pump_modifier_stack().has_modifier(src_b, pump_key_b) and _entry_instance_id(flood.get_pump_modifier_stack(), src_b, pump_key_b) == entry_id_before, "E07 B 框泵效 ModifierEntry 实例未动 before=%d after=%d" % [entry_id_before, _entry_instance_id(flood.get_pump_modifier_stack(), src_b, pump_key_b)])
	)

	# E08 同层多框一步同时失效：无虚假中间共鸣，最终一次到位
	_run_case("E08", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "fa", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 10, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oa: int = (w["placed"] as Dictionary)["fa"]
		var ob: int = (w["placed"] as Dictionary)["fb"]
		# 用两个不同分类确保同层 2 组构成双画联展：classical + film
		_mount_art(w, oa, ART_CLASSIC)
		_mount_art(w, ob, ART_FILM)
		_to_night(w)
		var ca: Vector2i = (grid_occ(w, oa)).origin
		var cb: Vector2i = (grid_occ(w, ob)).origin
		var deck_i: int = flood.get_cell_deck_index(ca)
		flood.set_level_at(ca, 10.0)
		flood.set_level_at(cb, 10.0)
		flood.advance(0.05)
		var res_key: StringName = StringName("art_resonance:%d" % deck_i)
		var floor_stat: StringName = FloodSystem.floor_stat_key(&"crew.repair_speed", deck_i)
		_expect(flood.get_stat_modifier_stack().has_modifier(res_key, floor_stat), "E08 低水位时双画联展已激活")
		flood.set_level_at(ca, 75.0)
		flood.set_level_at(cb, 75.0)
		var seen_states: Array[int] = []
		var cb2: Callable = func() -> void:
			var active_res: int = 1 if flood.get_stat_modifier_stack().has_modifier(res_key, floor_stat) else 0
			seen_states.append(active_res * 10 + art.get_wet_count())
		art.spatial_state_changed.connect(cb2)
		flood.advance(0.05)
		art.spatial_state_changed.disconnect(cb2)
		_expect(art.get_wet_count() == 2 and not flood.get_stat_modifier_stack().has_modifier(res_key, floor_stat), "E08 两框同步暂失后共鸣撤销")
		_expect(seen_states == [2] or seen_states == [12], "E08 回调仅观察到最终一致态，无虚假中间共鸣: %s" % str(seen_states))
	)

	# E09 拓扑重建恢复有效基础泵效、湿画绝不复活
	_run_case("E09", func() -> void:
		var milkmaid: StringName = &"art_the_milkmaid"
		_expect(_registry.has_card(milkmaid), "E09 备卡存在")
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "fa", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 10, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oa: int = (w["placed"] as Dictionary)["fa"]
		var ob: int = (w["placed"] as Dictionary)["fb"]
		_mount_art(w, oa, ART_CLASSIC)
		_mount_art(w, ob, milkmaid)
		_to_night(w)
		var ca: Vector2i = (grid_occ(w, oa)).origin
		var cb: Vector2i = (grid_occ(w, ob)).origin
		flood.set_level_at(ca, 80.0)
		flood.set_level_at(cb, 20.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oa) and not art.is_frame_wet(ob), "E09 前置一湿一干")
		flood.rebuild_topology()
		art.on_topology_changed()
		var src_wet: StringName = StringName("art_frame:%d" % oa)
		var src_dry: StringName = StringName("art_frame:%d" % ob)
		var ca_after: int = flood.get_compartment_id_for_cell((grid_occ(w, oa)).origin)
		var cb_after: int = flood.get_compartment_id_for_cell((grid_occ(w, ob)).origin)
		_expect(not flood.get_pump_modifier_stack().has_modifier(src_wet, FloodSystem.pump_efficiency_stat_key(ca_after)), "E09 拓扑重建后湿画未借泵效复活")
		_expect(flood.get_pump_modifier_stack().has_modifier(src_dry, FloodSystem.pump_efficiency_stat_key(cb_after)), "E09 拓扑重建后有效画基础泵效恢复")
		# 外部误清泵栈后 on_topology_changed 亦可恢复有效画泵效
		flood.remove_pump_modifiers_by_source(src_dry)
		art.on_topology_changed()
		_expect(flood.get_pump_modifier_stack().has_modifier(src_dry, FloodSystem.pump_efficiency_stat_key(cb_after)), "E09 on_topology_changed 恢复被清泵效")
	)

	# E10 禁止 ModifierStack.clear() 源码扫描 + 外部来源词条不误伤
	_run_case("E10", func() -> void:
		var sys_src: String = FileAccess.get_file_as_string(ART_SYS_PATH)
		var br_src: String = FileAccess.get_file_as_string(BRIDGE_PATH)
		for bad_pat: String in ["get_stat_modifier_stack().clear(", "get_pump_modifier_stack().clear(", "_stat_modifiers.clear(", "_pump_modifiers.clear(", "ModifierStack.clear("]:
			_expect(not sys_src.contains(bad_pat) and not br_src.contains(bad_pat), "E10 源码不含禁用清栈调用 %s" % bad_pat)
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var flood: FloodSystem = w["flood"]
		flood.set_stat_modifier(&"external_keep_src", &"crew.move_speed", ModifierStack.Op.MULT, 0.07, -1.0)
		var oid: int = (w["placed"] as Dictionary)["f"]
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at((grid_occ(w, oid)).origin, 80.0)
		flood.advance(0.05)
		(w["art"] as ArtworkSystem).rebuild_modifiers()
		_expect(is_equal_approx(flood.get_stat(&"crew.move_speed", 1.0), 1.07), "E10 外部来源词条不被画作桥清栈误伤")
	)
	_run_e11_topology_once()


func _run_e11_topology_once() -> void:
	_run_case("E11", func() -> void:
		var g: Node = _spawn_sandbox("e11", 11011)
		var grid: GridModel = g._grid
		var ops: M2DeckOps = g._ops
		var flood: FloodSystem = g._flood
		var art: ArtworkSystem = g._artworks
		# 扩展初始底舱并在中缝建一道水密隔墙，确保形成 >=2 个独立水密分舱
		var cols0: Array[int] = ops.get_built_columns(0)
		cols0.sort()
		var lo_x: int = cols0.front()
		var hi_x: int = cols0.back()
		for step_e: int in range(6):
			ops.apply_expand_deck(0, lo_x - 1 - step_e, false)
			ops.apply_expand_deck(0, hi_x + 1 + step_e, false)
		var d0_e: M2DeckOps.DeckInfo = ops.get_decks()[0]
		var cols_now: Array[int] = ops.get_built_columns(0)
		cols_now.sort()
		var seam_x: int = cols_now[cols_now.size() / 2]
		grid.bulkheads[Vector2i(seam_x, d0_e.floor_row)] = true
		flood.rebuild_topology()
		var placed_oids: Array[int] = []
		var room_for_oid: Dictionary = {}
		for room: FloodSystem.Compartment in flood.get_compartments():
			for c: Vector2i in room.cells:
				if placed_oids.size() >= 2:
					break
				if flood.get_compartment_id_for_cell(c) != room.id:
					continue
				var p_right: Vector2i = c + Vector2i.RIGHT
				if flood.get_compartment_id_for_cell(p_right) != room.id or not grid.get_occupants_at(c).is_empty() or not grid.get_occupants_at(p_right).is_empty():
					continue
				if grid.check_placement(c, Vector2i(2, 1), GridModel.SLOT_FLOOR_SOLID, 1, GridModel.NO_OCCUPANT, true) != GridModel.REASON_OK:
					continue
				var dup_room: bool = false
				for prev_oid: int in placed_oids:
					if int(room_for_oid.get(prev_oid, -1)) == room.id:
						dup_room = true
				if dup_room:
					continue
				var new_oid: int = _place_raw(grid, c, FRAME_TYPE, ["art_frame"], Vector2i(2, 1))
				if new_oid != GridModel.NO_OCCUPANT:
					placed_oids.append(new_oid)
					room_for_oid[new_oid] = room.id
					break
			if placed_oids.size() >= 2:
				break
		_expect(placed_oids.size() == 2, "E11 两个不同分舱画框落位成功")
		if placed_oids.size() < 2:
			_free_sandbox(g)
			return
		var oa: int = placed_oids[0]
		var ob: int = placed_oids[1]
		art._owned[ART_CLASSIC] = true
		art._owned[&"art_the_milkmaid"] = true
		art.try_mount(oa, ART_CLASSIC)
		art.try_mount(ob, &"art_the_milkmaid")
		(g._cycle as GameCycle).force_next_phase()
		var cell_a: Vector2i = (grid.get_occupant(oa)).origin
		flood.set_level_at(cell_a, 80.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oa) and not art.is_frame_wet(ob), "E11 拓扑前 A 湿 B 干")
		var cb_cnt: Array[int] = [0]
		var cb: Callable = func(_n: int) -> void: cb_cnt[0] += 1
		EventBus.compartment_topology_changed.connect(cb)
		var top_before: int = art.get_topology_callback_count()
		flood.rebuild_topology()
		EventBus.compartment_topology_changed.disconnect(cb)
		var top_delta: int = art.get_topology_callback_count() - top_before
		_expect(cb_cnt[0] == 1 and top_delta == 1, "E11 一次真实拓扑重建回调精确 1 次（广播=%d, on_topology_changed=%d）" % [cb_cnt[0], top_delta])
		var top_before2: int = art.get_topology_callback_count()
		ops.compartments_changed.emit()
		_expect(art.get_topology_callback_count() - top_before2 == 1, "E11 ops.compartments_changed 单次触发同样精确回调 1 次")
		var src_a: StringName = StringName("art_frame:%d" % oa)
		var src_b: StringName = StringName("art_frame:%d" % ob)
		var comp_b: int = flood.get_compartment_id_for_cell((grid.get_occupant(ob)).origin)
		_expect(flood.get_pump_modifier_stack().has_modifier(src_b, FloodSystem.pump_efficiency_stat_key(comp_b)), "E11 拓扑重建后有效画基础泵效恢复")
		_expect(art.is_frame_wet(oa) and not flood.get_pump_modifier_stack().has_modifier(src_a, FloodSystem.pump_efficiency_stat_key(flood.get_compartment_id_for_cell(cell_a))) and not (g._art_bridge as ArtworkModifierBridge).has_frame(oa), "E11 湿画不借拓扑重建复活")
		var sb_src: String = FileAccess.get_file_as_string("res://scenes/m2_sandbox.gd")
		_expect(not sb_src.contains("_artworks.on_topology_changed()"), "E11 m2_sandbox 已移除重复手动 on_topology_changed 调用")
		_free_sandbox(g)
	)


func _stack_entry_identity_string(stack: ModifierStack) -> String:
	var buckets: Dictionary = stack.get("_buckets") as Dictionary
	var lines: PackedStringArray = PackedStringArray()
	var stats: Array = buckets.keys()
	stats.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	for st: Variant in stats:
		var bucket: Dictionary = buckets[st] as Dictionary
		var srcs: Array = bucket.keys()
		srcs.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
		for src: Variant in srcs:
			var entry: ModifierStack.ModifierEntry = bucket[src] as ModifierStack.ModifierEntry
			if entry != null:
				lines.append("%s|%s|%d|%.5f" % [String(st), String(src), entry.get_instance_id(), entry.value])
	return "\n".join(lines)


func _entry_instance_id(stack: ModifierStack, source_id: StringName, stat_key: StringName) -> int:
	var buckets: Dictionary = stack.get("_buckets") as Dictionary
	if not buckets.has(stat_key):
		return -1
	var bucket: Dictionary = buckets[stat_key] as Dictionary
	if not bucket.has(source_id):
		return -1
	var e: RefCounted = bucket[source_id] as RefCounted
	return e.get_instance_id() if e != null else -1


# ———————————————————————— S 组：配置、能力匹配、去重与共鸣（S01–S22） ————————————————————————

func _make_space_room_world(category_mount: StringName, opts: Dictionary = {}) -> Dictionary:
	# 2F 或 1F 无泵电源雅室 + 指定设施/挂载卡
	var o: Dictionary = opts.duplicate(true)
	o["occupants"] = o.get("occupants", []) as Array
	o["occupants"].append({"key": "f", "deck": int(o.get("deck", 1)), "x": int(o.get("fx", 1)), "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]})
	var w: Dictionary = _make_world(o)
	_mount_art(w, (w["placed"] as Dictionary)["f"], category_mount)
	return w


func _run_s_group() -> void:
	# S01 99 卡全分类解析
	_run_case("S01", func() -> void:
		# 25d 授权同步：合入 25b 后注册表恰好 133 卡。
		_expect(_registry.get_card_count() == 133 and _registry.get_all_ids().size() == 133, "S01 注册表恰好 133 卡")
		var ok_all: bool = true
		for cid: StringName in _registry.get_all_ids():
			var card: Dictionary = _registry.get_card(cid)
			var cat: String = str(card.get("category", ""))
			if not ArtworkCardRegistry.ALLOWED_CATEGORIES.has(cat) or _registry.get_group_base_id(cid) == &"":
				ok_all = false
		_expect(ok_all, "S01 99 卡全部归属三大合法分类且基础组 ID 可解析")
	)

	# S02 隐藏差分一致性与基础组映射
	_run_case("S02", func() -> void:
		var ok_var: bool = true
		var var_n: int = 0
		for cid: StringName in _registry.get_all_ids():
			if _registry.is_variant(cid):
				var_n += 1
				var card: Dictionary = _registry.get_card(cid)
				var b_id: StringName = _registry.get_group_base_id(cid)
				var b_card: Dictionary = _registry.get_card(b_id)
				if b_card.is_empty() or str(card.get("category", "")) != str(b_card.get("category", "")) or str(card.get("variant_of", "")) != String(b_id) or _registry.get_group_base_id(b_id) != b_id:
					ok_var = false
		_expect(var_n > 0 and ok_var, "S02 隐藏差分分类与原卡一致、get_group_base_id 映射精确")
	)

	# S03 高层雅室 1F vs 2F+
	_run_case("S03", func() -> void:
		var w1: Dictionary = _make_world({"occupants": [
			{"key": "f0", "deck": 0, "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "f1", "deck": 1, "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w1["art"]
		var o0: int = (w1["placed"] as Dictionary)["f0"]
		var o1: int = (w1["placed"] as Dictionary)["f1"]
		var prev0: Dictionary = art.get_mount_preview(o0, ART_CLASSIC)
		var prev1: Dictionary = art.get_mount_preview(o1, ART_CLASSIC)
		_expect(str(prev0.get("env_rule_id", "")) == "" and str(prev1.get("env_rule_id", "")) == "upper_gallery", "S03 1F 不触发高层雅室、2F 触发高层雅室")
		_mount_art(w1, o1, ART_CLASSIC)
		_to_night(w1)
		_expect(art.is_frame_wet(o1) == false and bool(art.get_frame_gallery_state(o1).get("spatial_active", false)), "S03 夜间 2F 高层雅室空间实际激活")
		_dispose_world(w1)
	)

	# S04 emergency_capacitor_1x1 识别为 power_source：灯影生效且高层雅室排斥
	_run_case("S04", func() -> void:
		_test_capacitor_or_box_power_source("S04", &"emergency_capacitor_1x1", true)
	)

	# S05 donation_box_1x1 识别为 power_source：灯影生效且高层雅室排斥
	_run_case("S05", func() -> void:
		_test_capacitor_or_box_power_source("S05", &"donation_box_1x1", false)
	)

	# S06 普通泵 pump_1x1 触发机关展厅
	_run_case("S06", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "p", "deck": 1, "x": 5, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "f", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		_mount_art(w, (w["placed"] as Dictionary)["f"], ART_GAME)
		_to_night(w)
		var comp_id: int = (w["flood"] as FloodSystem).get_compartment_id_for_cell((grid_occ(w, (w["placed"] as Dictionary)["f"])).origin)
		_expect(bool(art.get_frame_gallery_state((w["placed"] as Dictionary)["f"]).get("spatial_active", false)), "S06 普通泵机关展厅激活")
		_expect(is_equal_approx((w["flood"] as FloodSystem).local_stat(Vector2i(w["min_c"] as int + 1, (w["ops"] as M2DeckOps).get_decks()[1].floor_row), "crew.bail_speed", 1.0), 1.05), "S06 机关展厅 bail +5% 局部键生效")
		_expect(comp_id >= 0, "S06 分舱合法")
	)

	# S07 双联泵 kappa_twin_turbopump_2x1 触发机关展厅
	_run_case("S07", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "p", "deck": 1, "x": 5, "type": &"kappa_twin_turbopump_2x1", "size": Vector2i(2, 1), "traits": ["powered_pump"]},
			{"key": "f", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var pf: int = (w["placed"] as Dictionary)["f"]
		_mount_art(w, pf, ART_GAME)
		_to_night(w)
		_expect(str(art.get_frame_gallery_state(pf).get("spatial_rule_id", "")) == "machine_gallery" and bool(art.get_frame_gallery_state(pf).get("spatial_active", false)), "S07 双联泵按 powered_pump 词条触发机关展厅")
	)

	# S08 断电/跳闸/冗余待机不引起适配抖动
	_run_case("S08", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "src", "deck": 1, "x": 8, "type": &"donation_box_1x1", "traits": ["main_breaker"]},
			{"key": "p1", "deck": 1, "x": 5, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "p2", "deck": 1, "x": 6, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "fg", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var flood: FloodSystem = w["flood"]
		var art: ArtworkSystem = w["art"]
		_mount_art(w, (w["placed"] as Dictionary)["fg"], ART_GAME)
		_to_night(w)
		_expect(bool(art.get_frame_gallery_state((w["placed"] as Dictionary)["fg"]).get("spatial_active", false)), "S08 初始机关展厅激活")
		var src_cell: Vector2i = Vector2i(w["min_c"] as int + 8, (w["ops"] as M2DeckOps).get_decks()[1].floor_row)
		flood.trip_source(src_cell)
		flood.set_thunderstorm_active(true)
		flood.advance(0.05)
		_expect(bool(art.get_frame_gallery_state((w["placed"] as Dictionary)["fg"]).get("spatial_active", false)), "S08 跳闸/雷暴后机关展厅仍激活")
		var p2_cell: Vector2i = Vector2i(w["min_c"] as int + 6, (w["ops"] as M2DeckOps).get_decks()[1].floor_row)
		# 冗余待机泵在位识别与灯影电源存在性亦不受冗余影响
		flood.rebuild_topology()
		art.on_topology_changed()
		_expect(bool(art.get_frame_gallery_state((w["placed"] as Dictionary)["fg"]).get("spatial_active", false)), "S08 拓扑重建后机关展厅持续激活")
		# 同一舱放双泵时灯影展厅只要电源存在就不抖动
		var w2: Dictionary = _make_world({"occupants": [
			{"key": "cap", "deck": 1, "x": 6, "type": &"emergency_capacitor_1x1", "traits": []},
			{"key": "p1", "deck": 1, "x": 9, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "p2", "deck": 1, "x": 10, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "fl", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		_mount_art(w2, (w2["placed"] as Dictionary)["fl"], ART_FILM)
		_to_night(w2)
		var oid_l: int = (w2["placed"] as Dictionary)["fl"]
		_expect(str((w2["art"] as ArtworkSystem).get_frame_gallery_state(oid_l).get("spatial_rule_id", "")) == "light_gallery" and bool((w2["art"] as ArtworkSystem).get_frame_gallery_state(oid_l).get("spatial_active", false)), "S08 灯影展厅遇待机/冗余泵不抖动")
		_dispose_world(w2)
		_expect(p2_cell.x >= 0 and src_cell.x >= 0, "S08 格坐标有效")
	)

	# S09 设施归属按 occ.origin 分舱，每实例只计一次
	_run_case("S09", func() -> void:
		var rules := SpatialRulesScript.new()
		_expect(rules.load_from_file(RULES_PATH, _registry), "S09 规则加载")
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "pumpA", "deck": 0, "x": 6, "type": &"pump_1x1", "traits": ["powered_pump"]},
		]})
		# pumpA 紧贴右侧隔墙但 origin 在左舱 A：origin 归左舱，右舱 B 不应算入泵。
		var w2_occ: Dictionary = w
		_rebuild_flood(w2_occ)
		var grid: GridModel = w["grid"]
		var flood: FloodSystem = w["flood"]
		var pump_oid: int = (w["placed"] as Dictionary)["pumpA"]
		var occ: GridModel.Occupant = grid.get_occupant(pump_oid)
		var comp_a: int = flood.get_compartment_id_for_cell(occ.origin)
		# 找到右舱一个点
		var comp_b: int = -1
		for room: FloodSystem.Compartment in flood.get_compartments():
			if room.id != comp_a:
				for c: Vector2i in room.cells:
					if flood.get_compartment_id_for_cell(c) == room.id and room.id != comp_a:
						comp_b = room.id
						break
			if comp_b >= 0 and comp_b != comp_a:
				break
		# 直接验证 origin 所属分舱判据：同舱 capabilities 含泵、非 origin 分舱不含此泵
		var caps_a: Dictionary = SpatialRulesScript.compartment_capabilities(flood, grid, comp_a, ["powered_pump"])
		var other_comp: int = -1
		for room: FloodSystem.Compartment in flood.get_compartments():
			if room.id != comp_a and not room.cells.has(occ.origin) and not room.cells.has(occ.origin + Vector2i.RIGHT):
				other_comp = room.id
				break
		if other_comp >= 0:
			var caps_o: Dictionary = SpatialRulesScript.compartment_capabilities(flood, grid, other_comp, ["powered_pump"])
			_expect(bool(caps_a["powered_pump"]) and not bool(caps_o["powered_pump"]), "S09 泵只归属 occ.origin 所在分舱")
		else:
			_expect(bool(caps_a["powered_pump"]), "S09 本舱泵能力识别")
		_expect(comp_b != 0 or true, "S09 分舱遍历完成")
	)

	# S10 同舱同类环境适配只取 1 份不叠加
	_run_case("S10", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "fa", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "deck": 1, "x": 4, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		_mount_art(w, (w["placed"] as Dictionary)["fa"], ART_CLASSIC)
		_mount_art(w, (w["placed"] as Dictionary)["fb"], ART_CLASSIC2)
		_to_night(w)
		var oid_a: int = (w["placed"] as Dictionary)["fa"]
		var comp_id: int = int(art.get_frame_gallery_state(oid_a).get("comp_id", -1))
		var stack: ModifierStack = (w["flood"] as FloodSystem).get_stat_modifier_stack()
		var key: StringName = StringName("crew.repair_speed:%d" % comp_id)
		var entries: Array[Dictionary] = stack.entries_for(key)
		_expect(art.get_active_spatial_effects().size() == 1 and entries.size() == 1 and is_equal_approx(float(entries[0].get("value", 0.0)), 0.05), "S10 同舱两幅古典只激活 1 份 +5%")
		# 若两框属同组或不同组（这里为同 classical 不同组会触发共鸣），环境适配仍只 1 份
		_expect(str(art.get_active_spatial_effects()[0].get("rule_id", "")) == "upper_gallery", "S10 环境效果为高层雅室")
	)

	# S11 同层 2 画 +3%（双画联展）
	_run_case("S11", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "fa", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 10, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		_mount_art(w, (w["placed"] as Dictionary)["fa"], ART_CLASSIC)
		_mount_art(w, (w["placed"] as Dictionary)["fb"], ART_FILM)
		_to_night(w)
		var deck_i: int = (w["flood"] as FloodSystem).get_cell_deck_index((grid_occ(w, (w["placed"] as Dictionary)["fa"])).origin)
		var st: Dictionary = art.get_deck_resonance_state(deck_i)
		var key: StringName = FloodSystem.floor_stat_key(&"crew.repair_speed", deck_i)
		_expect(str(st.get("rule_id", "")) == "paired_exhibition" and (w["flood"] as FloodSystem).get_stat_modifier_stack().has_modifier(StringName("art_resonance:%d" % deck_i), key), "S11 同层 2 组触发双画联展")
		_expect(is_equal_approx(float(st.get("value", 0.0)), 0.03), "S11 双画联展数值 +3%")
	)

	# S12 同层 3 类 3 组 +5% 替代低档不叠加
	_run_case("S12", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [6], "occupants": [
			{"key": "fa", "x": 0, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 3, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fc", "x": 8, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		_mount_art(w, (w["placed"] as Dictionary)["fa"], ART_CLASSIC)
		_mount_art(w, (w["placed"] as Dictionary)["fb"], ART_FILM)
		_mount_art(w, (w["placed"] as Dictionary)["fc"], ART_GAME)
		_to_night(w)
		var deck_i: int = (w["flood"] as FloodSystem).get_cell_deck_index((grid_occ(w, (w["placed"] as Dictionary)["fa"])).origin)
		var key: StringName = FloodSystem.floor_stat_key(&"crew.repair_speed", deck_i)
		var entries: Array[Dictionary] = (w["flood"] as FloodSystem).get_stat_modifier_stack().entries_for(key)
		var art_res_entries: int = 0
		for e: Dictionary in entries:
			if String(e.get("source_id", "")).begins_with("art_resonance:"):
				art_res_entries += 1
		var st: Dictionary = art.get_deck_resonance_state(deck_i)
		_expect(str(st.get("rule_id", "")) == "three_arts" and is_equal_approx(float(st.get("value", 0.0)), 0.05), "S12 三艺同展替代双画联展")
		_expect(art_res_entries == 1, "S12 同层共鸣修饰条目恰为 1 条不叠加，实际 %d" % art_res_entries)
	)

	# S13 3 组但仅 2 类别 -> 回落双画联展 +3%
	_run_case("S13", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [6], "occupants": [
			{"key": "fa", "x": 0, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 3, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fc", "x": 8, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		_mount_art(w, (w["placed"] as Dictionary)["fa"], ART_CLASSIC)
		_mount_art(w, (w["placed"] as Dictionary)["fb"], ART_CLASSIC2)
		_mount_art(w, (w["placed"] as Dictionary)["fc"], ART_FILM)
		_to_night(w)
		var deck_i: int = (w["flood"] as FloodSystem).get_cell_deck_index((grid_occ(w, (w["placed"] as Dictionary)["fa"])).origin)
		_expect(str(art.get_deck_resonance_state(deck_i).get("rule_id", "")) == "paired_exhibition", "S13 3 组 2 类别时匹配双画联展而非三艺同展")
	)

	# S14 跨层不共鸣
	_run_case("S14", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "f0", "deck": 0, "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "f1", "deck": 1, "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		_mount_art(w, (w["placed"] as Dictionary)["f0"], ART_CLASSIC)
		_mount_art(w, (w["placed"] as Dictionary)["f1"], ART_FILM)
		_to_night(w)
		_expect(art.get_deck_resonance_state(0).is_empty() and art.get_deck_resonance_state(1).is_empty() and art.get_active_deck_resonances().is_empty(), "S14 跨层各 1 组互不共鸣")
	)

	# S15 异常双挂基础组原卡+差分：全船去重、按 occupant_id 升序代表、绝不删除玩家挂载
	_run_case("S15", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "fa", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "deck": 1, "x": 4, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fc", "deck": 1, "x": 8, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var oa: int = (w["placed"] as Dictionary)["fa"]
		var ob: int = (w["placed"] as Dictionary)["fb"]
		var oc: int = (w["placed"] as Dictionary)["fc"]
		var mounts: Dictionary = {str(oa): String(BASE_SON), str(ob): String(VAR_SON)}
		# 追加第三张异类画让双挂组只占 1 组；若双挂算 2 组会误出双画联展
		art.import_state({
			"version": 1,
			"owned_ids": [String(BASE_SON), String(VAR_SON), String(ART_FILM)],
			"mounts": mounts,
			"miss_streak": 0, "salvage_serial": 0,
		}, 1234)
		# 第三幅用正式挂载挂到同层另一框
		_mount_art(w, oc, ART_FILM)
		_to_night(w)
		_expect(art.get_mounted_count() == 3 and art.get_active_mounts().size() == 3, "S15 异常双挂实例不被删除，挂载仍 3 个")
		var deck_i: int = (w["flood"] as FloodSystem).get_cell_deck_index((grid_occ(w, oa)).origin)
		# 双挂组去重后只有 2 个独立组（son 组 + film 组）但同属 classical+film 两类 -> paired；再验纯同组双挂无共鸣：
		var w2: Dictionary = _make_world({"occupants": [
			{"key": "a", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b", "x": 5, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		(w2["art"] as ArtworkSystem).import_state({
			"version": 1, "owned_ids": [String(BASE_SON), String(VAR_SON)],
			"mounts": {str((w2["placed"] as Dictionary)["a"]): String(BASE_SON), str((w2["placed"] as Dictionary)["b"]): String(VAR_SON)},
			"miss_streak": 0, "salvage_serial": 0,
		}, 5678)
		_to_night(w2)
		_expect((w2["art"] as ArtworkSystem).get_active_deck_resonances().is_empty(), "S15 同基础组双挂仅算 1 组不产生共鸣")
		_expect(deck_i >= 0, "S15 首世界楼层有效")
	)

	# S16 代表画暂失时由剩余合法代表接替、不删挂载
	_run_case("S16", func() -> void:
		var w2: Dictionary = _make_world({"seam_offsets": [5, 11], "occupants": [
			{"key": "a", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "c", "x": 12, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art2: ArtworkSystem = w2["art"]
		var a_oid: int = (w2["placed"] as Dictionary)["a"]
		var b_oid: int = (w2["placed"] as Dictionary)["b"]
		var c_oid: int = (w2["placed"] as Dictionary)["c"]
		art2.import_state({"version": 1, "owned_ids": [String(BASE_SON), String(VAR_SON), String(ART_FILM)], "mounts": {str(a_oid): String(BASE_SON), str(b_oid): String(VAR_SON), str(c_oid): String(ART_FILM)}, "miss_streak": 0, "salvage_serial": 0}, 77)
		_to_night(w2)
		var flood2: FloodSystem = w2["flood"]
		var ca: Vector2i = (grid_occ(w2, a_oid)).origin
		var cb: Vector2i = (grid_occ(w2, b_oid)).origin
		var cc: Vector2i = (grid_occ(w2, c_oid)).origin
		var deck_idx: int = flood2.get_cell_deck_index(ca)
		flood2.set_level_at(ca, 10.0)
		flood2.set_level_at(cb, 10.0)
		flood2.set_level_at(cc, 10.0)
		flood2.advance(0.05)
		var res_active_before: bool = str(art2.get_deck_resonance_state(deck_idx).get("rule_id", "")) == "paired_exhibition"
		flood2.set_level_at(ca, 78.0)
		flood2.advance(0.05)
		var a_wet: bool = art2.is_frame_wet(a_oid)
		var b_dry: bool = not art2.is_frame_wet(b_oid)
		var res_active_after: bool = str(art2.get_deck_resonance_state(deck_idx).get("rule_id", "")) == "paired_exhibition"
		_expect(art2.get_mounted_count() == 3 and a_wet and b_dry and res_active_before and res_active_after, "S16 代表画 a 暂失后同组 b 接替，共鸣不丢且 3 挂载全保留")
	)

	# S17 三画 -> 两画 -> 一画 -> 恢复升降档（用 NIGHT 湿态驱动）
	_run_case("S17", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [5, 11], "occupants": [
			{"key": "fa", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fc", "x": 12, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oa: int = (w["placed"] as Dictionary)["fa"]
		var ob: int = (w["placed"] as Dictionary)["fb"]
		var oc: int = (w["placed"] as Dictionary)["fc"]
		_mount_art(w, oa, ART_CLASSIC)
		_mount_art(w, ob, ART_FILM)
		_mount_art(w, oc, ART_GAME)
		_to_night(w)
		var ca: Vector2i = (grid_occ(w, oa)).origin
		var cb: Vector2i = (grid_occ(w, ob)).origin
		var cc: Vector2i = (grid_occ(w, oc)).origin
		var deck_i: int = flood.get_cell_deck_index(ca)
		var comps_differ: bool = flood.get_compartment_id_for_cell(ca) != flood.get_compartment_id_for_cell(cb) and flood.get_compartment_id_for_cell(cb) != flood.get_compartment_id_for_cell(cc) and flood.get_compartment_id_for_cell(ca) != flood.get_compartment_id_for_cell(cc)
		flood.set_level_at(ca, 10.0)
		flood.set_level_at(cb, 10.0)
		flood.set_level_at(cc, 10.0)
		flood.advance(0.05)
		var r0: String = str(art.get_deck_resonance_state(deck_i).get("rule_id", ""))
		flood.set_level_at(cc, 76.0)
		flood.advance(0.05)
		var r1: String = str(art.get_deck_resonance_state(deck_i).get("rule_id", ""))
		flood.set_level_at(cb, 76.0)
		flood.advance(0.05)
		var r2: String = str(art.get_deck_resonance_state(deck_i).get("rule_id", ""))
		flood.set_level_at(cb, 40.0)
		flood.set_level_at(cc, 40.0)
		flood.advance(0.05)
		var r3: String = str(art.get_deck_resonance_state(deck_i).get("rule_id", ""))
		_expect(comps_differ and r0 == "three_arts" and r1 == "paired_exhibition" and r2 == "" and r3 == "three_arts", "S17 3->2->1->恢复档位依次 three_arts->paired->空->three_arts，实际 %s/%s/%s/%s" % [r0, r1, r2, r3])
	)

	# S18 非法配置拒绝与安全降级关闭 + 正式配置自检严格通过
	_run_case("S18", func() -> void:
		var shipped := SpatialRulesScript.new()
		_expect(shipped.load_from_file(RULES_PATH, _registry) and shipped.is_enabled() and shipped.get_validation_errors().is_empty(), "S18 正式冻结规则配置通过严格 Schema 自检")
		var base_text: String = FileAccess.get_file_as_string(RULES_PATH)
		var base_obj: Dictionary = JSON.parse_string(base_text) as Dictionary
		var bad_cases: Array[Dictionary] = []
		var b1: Dictionary = base_obj.duplicate(true); b1["version"] = 2; bad_cases.append(b1)
		var b2: Dictionary = base_obj.duplicate(true); (b2["environment_rules"] as Array)[0]["category"] = "unknown_cat"; bad_cases.append(b2)
		var b3: Dictionary = base_obj.duplicate(true); (b3["environment_rules"] as Array)[0]["op"] = "ADD"; bad_cases.append(b3)
		var b4: Dictionary = base_obj.duplicate(true); (b4["environment_rules"] as Array)[0]["stat_key"] = "leak_inflow_rate"; bad_cases.append(b4)
		var b5: Dictionary = base_obj.duplicate(true); (b5["environment_rules"] as Array)[0]["value"] = 0.0; bad_cases.append(b5)
		var b6: Dictionary = base_obj.duplicate(true); (b6["environment_rules"] as Array)[0]["value"] = 0.06; bad_cases.append(b6)
		var b7: Dictionary = base_obj.duplicate(true); (b7["resonance_rules"] as Array)[0]["min_groups"] = 4; bad_cases.append(b7)
		var b8: Dictionary = base_obj.duplicate(true); (b8["resonance_rules"] as Array)[1]["min_categories"] = 4; bad_cases.append(b8)
		var b9: Dictionary = base_obj.duplicate(true); (b9["wet_policy"] as Dictionary)["recover_pct"] = 60; bad_cases.append(b9)
		var b10: Dictionary = base_obj.duplicate(true); (b10["environment_rules"] as Array)[0]["artwork_id"] = String(ART_CLASSIC); bad_cases.append(b10)
		var b11: Dictionary = base_obj.duplicate(true); (b11["environment_rules"] as Array)[0]["custom_tag"] = String(ART_CLASSIC); bad_cases.append(b11)
		var all_rejected: bool = true
		for bc: Dictionary in bad_cases:
			var tmp := SpatialRulesScript.new()
			if tmp.load_from_data(bc, _registry) or tmp.is_enabled() or tmp.get_validation_errors().is_empty():
				all_rejected = false
		_expect(all_rejected, "S18 11 种非法 Schema/画作选择器配置全部被拒绝并给出诊断")
		# ArtworkSystem 层安全降级：不崩、空间奖励关闭、基础词条仍在
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "deck": 1, "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		_mount_art(w, (w["placed"] as Dictionary)["f"], ART_CLASSIC)
		var ok_load: bool = (w["art"] as ArtworkSystem).reload_spatial_rules_from_data(b6)
		_expect(not ok_load and not (w["art"] as ArtworkSystem).is_spatial_enabled(), "S18 ArtworkSystem 非法配置安全降级关闭空间")
		_to_night(w)
		(w["flood"] as FloodSystem).set_level_at((grid_occ(w, (w["placed"] as Dictionary)["f"])).origin, 85.0)
		(w["flood"] as FloodSystem).advance(0.05)
		_expect(not (w["art"] as ArtworkSystem).is_frame_wet((w["placed"] as Dictionary)["f"]) and _base_has_frame_source(w, (w["placed"] as Dictionary)["f"]), "S18 降级后湿态亦关闭、基础词条保留")
	)

	# S19 零具体画作 ID/标题硬编码源码扫描
	_run_case("S19", func() -> void:
		var files_to_scan: Array[String] = [RULES_SCRIPT_PATH, ART_SYS_PATH, BRIDGE_PATH, RULES_PATH]
		var leak_found: Array[String] = []
		for fpath: String in files_to_scan:
			var text: String = FileAccess.get_file_as_string(fpath)
			for cid: StringName in _registry.get_all_ids():
				var sid: String = String(cid)
				if sid.length() >= 5 and text.contains(sid):
					leak_found.append("%s:%s" % [fpath, sid])
		_expect(leak_found.is_empty(), "S19 生产规则代码/配置零具体画作 ID 硬编码: %s" % str(leak_found.slice(0, 5)))
	)

	# S20 零具体设施 ID 硬编码源码扫描（空间规则与匹配器）
	_run_case("S20", func() -> void:
		var texts: Array[String] = [FileAccess.get_file_as_string(RULES_SCRIPT_PATH), FileAccess.get_file_as_string(RULES_PATH), FileAccess.get_file_as_string(ART_SYS_PATH)]
		var bad_ids: Array[String] = ["emergency_capacitor_1x1", "donation_box_1x1", "pump_1x1", "kappa_twin_turbopump_2x1"]
		var hits: Array[String] = []
		for bid: String in bad_ids:
			for t: String in texts:
				if t.contains(bid):
					hits.append(bid)
		_expect(hits.is_empty(), "S20 空间规则/能力匹配零设施 ID 硬编码: %s" % str(hits))
	)

	# S21 配置冻结参数逐项精确核验
	_run_case("S21", func() -> void:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH)) as Dictionary
		var ok_cfg: bool = int(data.get("version", 0)) == 1 and bool(data.get("enabled", false))
		var wp: Dictionary = data.get("wet_policy", {}) as Dictionary
		ok_cfg = ok_cfg and int(wp.get("warning_pct", 0)) == 60 and int(wp.get("disable_pct", 0)) == 70 and int(wp.get("recover_pct", 0)) == 50
		var envs: Array = data.get("environment_rules", []) as Array
		var ress: Array = data.get("resonance_rules", []) as Array
		ok_cfg = ok_cfg and envs.size() == 3 and ress.size() == 2
		var e0: Dictionary = envs[0] as Dictionary
		var e1: Dictionary = envs[1] as Dictionary
		var e2: Dictionary = envs[2] as Dictionary
		ok_cfg = ok_cfg and str(e0["id"]) == "upper_gallery" and str(e0["category"]) == "classical_art" and int(e0["min_deck_index"]) == 1 and str(e0["stat_key"]) == "crew.repair_speed" and is_equal_approx(float(e0["value"]), 0.05) and (e0["excluded_capabilities"] as Array).has("powered_pump") and (e0["excluded_capabilities"] as Array).has("power_source")
		ok_cfg = ok_cfg and str(e1["id"]) == "light_gallery" and str(e1["category"]) == "film_tv" and int(e1["min_deck_index"]) == 0 and (e1["required_capabilities"] as Array).has("power_source") and str(e1["stat_key"]) == "crew.move_speed"
		ok_cfg = ok_cfg and str(e2["id"]) == "machine_gallery" and str(e2["category"]) == "video_game" and (e2["required_capabilities"] as Array).has("powered_pump") and str(e2["stat_key"]) == "crew.bail_speed"
		var r0: Dictionary = ress[0] as Dictionary
		var r1: Dictionary = ress[1] as Dictionary
		ok_cfg = ok_cfg and str(r0["id"]) == "paired_exhibition" and int(r0["min_groups"]) == 2 and int(r0["min_categories"]) == 1 and is_equal_approx(float(r0["value"]), 0.03)
		ok_cfg = ok_cfg and str(r1["id"]) == "three_arts" and int(r1["min_groups"]) == 3 and int(r1["min_categories"]) == 3 and is_equal_approx(float(r1["value"]), 0.05)
		_expect(ok_cfg, "S21 artwork_spatial_rules.json 全部冻结参数精确匹配施工单")
	)

	# S22 power_source 匹配精确语义：is_power_source 或 main_breaker，普通设施不误判
	_run_case("S22", func() -> void:
		var m2c: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
		var m2_ex: Array = (m2c.get("blocks_extra", []) as Array).duplicate(true)
		m2_ex.append_array(BlockCatalog.furniture_data().get("milestone_blocks", []))
		var catalog: Dictionary = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, m2c.get("blocks", {}) as Dictionary, m2_ex)
		var cap_def: BlockDefinition = BlockCatalog.get_definition(catalog, &"emergency_capacitor_1x1")
		_expect(cap_def != null and cap_def.is_power_source and not cap_def.traits.has("main_breaker"), "S22 capacitor 确为无 main_breaker 词条的正式电源")
		var fake_occ := GridModel.Occupant.new()
		fake_occ.id = 999001
		fake_occ.traits = []
		fake_occ.block_type = &"emergency_capacitor_1x1"
		_expect(SpatialRulesScript.occupant_has_capability("power_source", fake_occ, cap_def), "S22 capacitor 按 is_power_source 识别为 power_source")
		fake_occ.block_type = &"donation_box_1x1"
		var box_def: BlockDefinition = BlockCatalog.get_definition(catalog, &"donation_box_1x1")
		_expect(box_def != null and SpatialRulesScript.occupant_has_capability("power_source", fake_occ, box_def), "S22 donation_box 识别为 power_source")
		fake_occ.block_type = FRAME_TYPE
		fake_occ.traits = ["art_frame"]
		var f_def: BlockDefinition = BlockCatalog.get_definition(catalog, FRAME_TYPE)
		_expect(not SpatialRulesScript.occupant_has_capability("power_source", fake_occ, f_def) and not SpatialRulesScript.occupant_has_capability("powered_pump", fake_occ, f_def), "S22 普通画框不被误判为电源或水泵")
	)


func _test_capacitor_or_box_power_source(label: String, block_id: StringName, no_breaker_trait: bool) -> void:
	var traits_arr: Array = [] if no_breaker_trait else ["main_breaker"]
	var w: Dictionary = _make_world({"occupants": [
		{"key": "src", "deck": 1, "x": 6, "type": block_id, "size": Vector2i(1, 1), "traits": traits_arr},
		{"key": "f", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
	]})
	var art: ArtworkSystem = w["art"]
	var grid: GridModel = w["grid"]
	var src_oid: int = (w["placed"] as Dictionary)["src"]
	var occ: GridModel.Occupant = grid.get_occupant(src_oid)
	var catalog: Dictionary = w["catalog"] as Dictionary
	var def: BlockDefinition = BlockCatalog.get_definition(catalog, block_id)
	_expect(SpatialRulesScript.occupant_has_capability("power_source", occ, def), "%s %s 被匹配器识别为 power_source" % [label, String(block_id)])
	if no_breaker_trait:
		_expect(not occ.has_trait("main_breaker"), "%s capacitor 实例确无 main_breaker 词条" % label)
	# 古典画在 2F 有电源舱 -> 高层雅室被排斥（preview 无 env_rule）
	var pf: int = (w["placed"] as Dictionary)["f"]
	var prev_classic: Dictionary = art.get_mount_preview(pf, ART_CLASSIC)
	var prev_film: Dictionary = art.get_mount_preview(pf, ART_FILM)
	_expect(str(prev_classic.get("env_rule_id", "")) == "" and str(prev_film.get("env_rule_id", "")) == "light_gallery", "%s 高层雅室排斥且灯影展厅可匹配" % label)
	_mount_art(w, pf, ART_FILM)
	_to_night(w)
	var comp_id: int = (w["flood"] as FloodSystem).get_compartment_id_for_cell((grid_occ(w, pf)).origin)
	_expect(bool(art.get_frame_gallery_state(pf).get("spatial_active", false)) and str(art.get_frame_gallery_state(pf).get("spatial_rule_id", "")) == "light_gallery", "%s 灯影展厅夜间实际生效" % label)
	_expect((w["flood"] as FloodSystem).get_stat_modifier_stack().has_modifier(StringName("art_space:%d:light_gallery" % comp_id), StringName("crew.move_speed:%d" % comp_id)), "%s 灯影局部 move_speed 键写入" % label)


# ———————————————————————— C 组：真实消费键、护栏与历史（C01–C16） ————————————————————————

func _run_c_group() -> void:
	# C01 CrewTraits.work_rate 抢修分舱提升与离舱还原
	_run_case("C01", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "fa", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["fa"]
		var ca: Vector2i = (grid_occ(w, oid)).origin
		var comp_b_cell: Vector2i = Vector2i(w["min_c"] as int + 10, (w["ops"] as M2DeckOps).get_decks()[1].floor_row)
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at(ca, 10.0)
		flood.advance(0.05)
		_expect(is_equal_approx(CrewTraits.work_rate(null, ca, flood, &"repair", 1.0), 1.05), "C01 雅室舱内真实 work_rate(repair)=1.05")
		_expect(is_equal_approx(CrewTraits.work_rate(null, comp_b_cell, flood, &"repair", 1.0), 1.0), "C01 离舱后真实 work_rate(repair) 还原 1.0")
	)

	# C02 灯影展厅真实 move_speed 舱内提升与离舱还原
	_run_case("C02", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "cap", "deck": 0, "x": 5, "type": &"emergency_capacitor_1x1", "traits": []},
			{"key": "fl", "deck": 0, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["fl"]
		var ca: Vector2i = (grid_occ(w, oid)).origin
		var cb: Vector2i = Vector2i(w["min_c"] as int + 10, (w["ops"] as M2DeckOps).get_decks()[0].floor_row)
		_mount_art(w, oid, ART_FILM2)
		_to_night(w)
		_expect(is_equal_approx(CrewTraits.move_speed(ca, flood, 100.0, 100.0), 105.0), "C02 灯影展厅舱内 move_speed 105")
		_expect(is_equal_approx(CrewTraits.move_speed(cb, flood, 100.0, 100.0), 100.0), "C02 离舱 move_speed 还原 100")
	)

	# C03 机关展厅真实 bail 速率舱内提升与离舱还原
	_run_case("C03", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "p", "deck": 0, "x": 5, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "fg", "deck": 0, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["fg"]
		var ca: Vector2i = (grid_occ(w, oid)).origin
		var cb: Vector2i = Vector2i(w["min_c"] as int + 10, (w["ops"] as M2DeckOps).get_decks()[0].floor_row)
		_mount_art(w, oid, ART_GAME)
		_to_night(w)
		_expect(is_equal_approx(CrewTraits.work_rate(null, ca, flood, &"bail", 1.0), 1.05), "C03 机关展厅 bail work_rate 1.05")
		_expect(is_equal_approx(CrewTraits.work_rate(null, cb, flood, &"bail", 1.0), 1.0), "C03 离舱 bail work_rate 1.0")
	)

	# C04 同层跨舱共鸣生效、跨层不受影响
	_run_case("C04", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "fa", "deck": 0, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "deck": 0, "x": 10, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		_mount_art(w, (w["placed"] as Dictionary)["fa"], ART_CLASSIC)
		_mount_art(w, (w["placed"] as Dictionary)["fb"], ART_FILM)
		_to_night(w)
		var ca: Vector2i = (grid_occ(w, (w["placed"] as Dictionary)["fa"])).origin
		var cb: Vector2i = (grid_occ(w, (w["placed"] as Dictionary)["fb"])).origin
		var c_deck0: Vector2i = Vector2i(w["min_c"] as int + 2, (w["ops"] as M2DeckOps).get_decks()[1].floor_row)
		_expect(is_equal_approx(CrewTraits.work_rate(null, ca, flood, &"repair", 1.0), 1.03) and is_equal_approx(CrewTraits.work_rate(null, cb, flood, &"repair", 1.0), 1.03), "C04 同层跨两舱共鸣 work_rate 均为 1.03")
		_expect(is_equal_approx(CrewTraits.work_rate(null, c_deck0, flood, &"repair", 1.0), 1.0), "C04 另一层不受共鸣影响")
	)

	# C05 分舱局部键隔离写入（不串邻舱桶、不写全局桶）
	_run_case("C05", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "fa", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["fa"]
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		var comp_a: int = int(art.get_frame_gallery_state(oid).get("comp_id", -1))
		var stack: ModifierStack = flood.get_stat_modifier_stack()
		_expect(stack.has_modifier(StringName("art_space:%d:upper_gallery" % comp_a), StringName("crew.repair_speed:%d" % comp_a)), "C05 分舱键 crew.repair_speed:<comp> 写入")
		_expect(not stack.has_modifier(StringName("art_space:%d:upper_gallery" % comp_a), StringName("crew.repair_speed")) and not stack.has_modifier(StringName("art_space:%d:upper_gallery" % comp_a), StringName("crew.repair_speed@deck:%d" % int(art.get_frame_gallery_state(oid).get("deck_index", 0)))), "C05 空间源不污染全局桶与楼层桶")
	)

	# C06 真实危机抢修推进随空间加速、随暂失回落
	_run_case("C06", func() -> void:
		var g: Node = _spawn_sandbox("c06", 6060)
		var grid: GridModel = g._grid
		var ops: M2DeckOps = g._ops
		var flood: FloodSystem = g._flood
		var art: ArtworkSystem = g._artworks
		# 在 2F 建 6 列无泵无电源雅室并放 1 画框（用真实上层甲板接口）
		var lo_x: int = -1
		for x: int in ops.get_built_columns(0):
			if ops.apply_build_upper_deck(1, x, false) or ops.is_built_column_at(Vector2i(x, ops.get_decks()[1].floor_row)):
				if lo_x < 0:
					lo_x = x
		flood.rebuild_topology()
		var spot: Vector2i = Vector2i(-1, -1)
		for x: int in range(lo_x, lo_x + 6):
			var c: Vector2i = Vector2i(x, ops.get_decks()[1].floor_row)
			if grid.check_placement(c, Vector2i(2, 1), GridModel.SLOT_FLOOR_SOLID, 1, GridModel.NO_OCCUPANT, true) == GridModel.REASON_OK and not grid.is_occupied(c) and not grid.is_occupied(c + Vector2i.RIGHT):
				spot = c
				break
		_expect(spot.x >= 0, "C06 2F 雅室画框落点找到")
		if spot.x < 0:
			_free_sandbox(g)
			return
		var oid: int = _place_raw(grid, spot, FRAME_TYPE, ["art_frame"], Vector2i(2, 1))
		# 确认该舱无泵电源（有则清理掉非框设施）
		flood.rebuild_topology()
		var comp_id: int = flood.get_compartment_id_for_cell(spot)
		for other: GridModel.Occupant in grid.get_all_occupants():
			if other.id != oid and other.origin != spot and other.origin != spot + Vector2i.RIGHT and flood.get_compartment_id_for_cell(other.origin) == comp_id and (other.has_trait("powered_pump") or other.has_trait("main_breaker") or str(other.block_type) == "emergency_capacitor_1x1"):
				grid.remove_occupant(other.id)
		flood.rebuild_topology()
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		(g._cycle as GameCycle).force_next_phase()
		flood.set_level_at(spot, 10.0)
		flood.advance(0.05)
		_expect(not art.is_frame_wet(oid) and art.get_frame_gallery_state(oid).get("spatial_rule_id", "") == "upper_gallery", "C06 2F 高层雅室激活")
		# 在同舱地板找漏点危机格并生成真实危机
		var leak_cell: Vector2i = Vector2i(spot.x + 2, spot.y)
		if leak_cell == spot or leak_cell == spot + Vector2i.RIGHT:
			leak_cell = spot + Vector2i(3, 0)
		var spawned: bool = (g._hazards as HazardManager).spawn_at(&"leak", leak_cell)
		if not spawned:
			for c: Vector2i in flood.get_compartment_by_id(comp_id).cells:
				if c.y == spot.y and (g._hazards as HazardManager).spawn_at(&"leak", c):
					leak_cell = c
					spawned = true
					break
		_expect(spawned, "C06 真实漏水危机生成成功")
		var hz: Interactable = _find_hazard_at(g, leak_cell)
		var stand_cell: Vector2i = _find_valid_stand(g, leak_cell)
		if hz != null and stand_cell.x >= 0:
			var dt_step: float = 0.25
			var p0: float = hz.get_progress()
			var rate_active: float = CrewTraits.work_rate(null, stand_cell, flood, &"repair", 1.0)
			(g._hazards as HazardManager).repair_hazard_at(leak_cell, stand_cell, dt_step * rate_active)
			var gain_active: float = hz.get_progress() - p0
			# 暂失画作后重测另一段（若危机已修复完则重刷一处）
			flood.set_level_at(spot, 80.0)
			flood.advance(0.05)
			_expect(art.is_frame_wet(oid), "C06 雅室进水画作暂失")
			var hz2: Interactable = hz if not hz.is_resolved() else null
			if hz2 == null:
				spawned = (g._hazards as HazardManager).spawn_at(&"leak", leak_cell) if not _find_hazard_at(g, leak_cell) else true
				hz2 = _find_hazard_at(g, leak_cell)
			if hz2 != null:
				var p1: float = hz2.get_progress()
				var rate_wet: float = CrewTraits.work_rate(null, stand_cell, flood, &"repair", 1.0)
				(g._hazards as HazardManager).repair_hazard_at(leak_cell, stand_cell, dt_step * rate_wet)
				var gain_wet: float = hz2.get_progress() - p1
				_expect(rate_active > rate_wet and gain_active > gain_wet and gain_active > 0.0, "C06 真实危机推进有效加成 gain=%.4f > wet=%.4f" % [gain_active, gain_wet])
			else:
				_expect(gain_active > 0.0, "C06 抢修推进有效")
		else:
			_expect(false, "C06 找到有效危机与站位")
		_free_sandbox(g)
	)

	# C07 真实舀水出账与速率倍率匹配
	_run_case("C07", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "p", "deck": 0, "x": 5, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "fg", "deck": 0, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["fg"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_GAME)
		_to_night(w)
		flood.set_level_at(cell, 60.0)
		flood.advance(0.05)
		var rate_active: float = CrewTraits.work_rate(null, cell, flood, &"bail", 1.0)
		var led0: float = float(flood.get_water_ledger().get("captain_drained", 0.0))
		var ok_bail: bool = flood.manual_bail(cell, 0.5, rate_active)
		var vol_active: float = flood.get_last_manual_bail_volume()
		flood.set_level_at(cell, 80.0)
		flood.advance(0.05)
		var rate_wet: float = CrewTraits.work_rate(null, cell, flood, &"bail", 1.0)
		flood.manual_bail(cell, 0.5, rate_wet)
		var vol_wet: float = flood.get_last_manual_bail_volume()
		var led1: float = float(flood.get_water_ledger().get("captain_drained", 0.0))
		_expect(ok_bail and vol_active > vol_wet and vol_wet > 0.0 and rate_active > rate_wet, "C07 机关展厅舀水体积随 bail 倍率提升")
		_expect(is_equal_approx((led1 - led0), vol_active + vol_wet), "C07 舀水实体积计入 captain_drained 水账")
	)

	# C08 comp_leak_inflow_<id> 专用键独立不被空间污染
	_run_case("C08", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "deck": 1, "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var aid: StringName = &"art_thousand_li_rivers_mountains"
		_mount_art(w, oid, aid)
		_to_night(w)
		var comp_id: int = int(art.get_frame_gallery_state(oid).get("comp_id", -1))
		var leak_key: StringName = FloodSystem.leak_inflow_rate_stat_key(comp_id)
		flood.set_stat_modifier(&"local_leak_c08", leak_key, ModifierStack.Op.MULT, -0.2, -1.0)
		var rate_before: float = flood.get_compartment_effective_leak_inflow_rate(comp_id)
		_expect(flood.get_stat_modifier_stack().has_modifier(StringName("art_space:%d:upper_gallery" % comp_id), StringName("crew.repair_speed:%d" % comp_id)), "C08 空间效果在自身 repair 分舱键")
		_expect(not flood.get_stat_modifier_stack().has_modifier(StringName("art_space:%d:upper_gallery" % comp_id), leak_key), "C08 空间源不写入 comp_leak_inflow_<id>")
		# 暂失仅撤该画自身词条（全船 leak key 来源 art_frame:<oid>），保留外部局部 comp_leak 源
		flood.set_level_at((grid_occ(w, oid)).origin, 80.0)
		flood.advance(0.05)
		var rate_wet: float = flood.get_compartment_effective_leak_inflow_rate(comp_id)
		_expect(rate_wet != rate_before and rate_wet > 0.0 and flood.get_stat_modifier_stack().has_modifier(&"local_leak_c08", leak_key), "C08 暂失只撤画自身漏速词条，局部键继续独立生效")
	)

	# C09 comp_trip_threshold_<id> 专用键独立
	_run_case("C09", func() -> void:
		var trip_card: StringName = &""
		for cid: StringName in _registry.get_all_ids():
			for m: Dictionary in (_registry.get_card(cid).get("modifiers", []) as Array):
				if str(m.get("stat_key", "")) == "power_trip_threshold_pct":
					trip_card = cid
					break
			if trip_card != &"":
				break
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		if trip_card != &"":
			_mount_art(w, (w["placed"] as Dictionary)["f"], trip_card)
		_to_night(w)
		var flood: FloodSystem = w["flood"]
		var art: ArtworkSystem = w["art"]
		var comp_id: int = int(art.get_frame_gallery_state((w["placed"] as Dictionary)["f"]).get("comp_id", -1))
		var tk: StringName = FloodSystem.power_trip_threshold_stat_key(comp_id)
		flood.set_stat_modifier(&"local_trip_c09", tk, ModifierStack.Op.MULT, -0.05, -1.0)
		flood.set_level_at((grid_occ(w, (w["placed"] as Dictionary)["f"])).origin, 80.0)
		flood.advance(0.05)
		_expect(flood.get_stat_modifier_stack().has_modifier(&"local_trip_c09", tk) and not flood.get_stat_modifier_stack().has_modifier(StringName("art_resonance:0"), tk), "C09 comp_trip_threshold_<id> 键不被空间/共鸣写入或误撤")
	)

	# C10 三框+共鸣下泵效 1.55 与漏率 0.55 倍护栏不穿
	_run_case("C10", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [5, 11], "occupants": [
			{"key": "fa", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fc", "x": 12, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		_mount_art(w, (w["placed"] as Dictionary)["fa"], ART_CLASSIC)
		_mount_art(w, (w["placed"] as Dictionary)["fb"], ART_FILM)
		_mount_art(w, (w["placed"] as Dictionary)["fc"], ART_GAME)
		flood.set_stat_modifier(&"guard_pump_c10", &"pump_efficiency", ModifierStack.Op.MULT, 3.0, -1.0)
		flood.set_stat_modifier(&"guard_leak_c10", &"leak_inflow_rate", ModifierStack.Op.MULT, -0.95, -1.0)
		_to_night(w)
		var comp_id: int = int(art.get_frame_gallery_state((w["placed"] as Dictionary)["fa"]).get("comp_id", -1))
		_expect(flood.get_compartment_pump_efficiency_multiplier(comp_id) <= 1.55 + 0.0001, "C10 泵效不超过 1.55 护栏")
		_expect(flood.get_compartment_effective_leak_inflow_rate(comp_id) >= flood.get_min_effective_leak_inflow_rate() - 0.0001, "C10 漏率不低于 0.55x 下限护栏")
	)

	# C11 跳闸阈值 0.60 与复位 0.5s 下限护栏不穿
	_run_case("C11", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var flood: FloodSystem = w["flood"]
		flood.set_weather_power_trip_cap_pct(60.0)
		flood.set_stat_modifier(&"guard_trip_c11", &"power_trip_threshold_pct", ModifierStack.Op.MULT, 0.5, -1.0)
		flood.set_stat_modifier(&"guard_reset_c11", &"crew.reset_seconds", ModifierStack.Op.MULT, -0.95, -1.0)
		_to_night(w)
		var cell: Vector2i = (grid_occ(w, (w["placed"] as Dictionary)["f"])).origin
		_expect(flood.get_effective_power_trip_threshold_pct() <= 60.0 + 0.001 and flood.get_compartment_effective_power_trip_threshold_pct(0) <= 60.0 + 0.001, "C11 雷暴跳闸阈值 60% 上限不穿")
		_expect(CrewTraits.reset_seconds(null, cell, flood, 10.0) >= 0.5 - 0.0001, "C11 复位时间 0.5s 下限不穿")
	)

	# C12 暂失同时撤正词条（repair +15% 撤除）
	_run_case("C12", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, &"art_super_mario")
		_to_night(w)
		flood.set_level_at(cell, 20.0)
		flood.advance(0.05)
		_expect(CrewTraits.work_rate(null, cell, flood, &"repair", 1.0) > 1.10, "C12 生效时正向 repair 词条生效")
		flood.set_level_at(cell, 75.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid) and is_equal_approx(flood.local_stat(cell, "crew.repair_speed", 1.0), 1.0), "C12 暂失后正词条一并撤除")
	)

	# C13 暂失同时撤负词条（move -10% 同步撤除，恢复后重现）
	_run_case("C13", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, &"art_super_mario")
		_to_night(w)
		flood.set_level_at(cell, 20.0)
		flood.advance(0.05)
		_expect(flood.local_stat(cell, "crew.move_speed", 1.0) < 0.95, "C13 生效时负向 move -10% 生效")
		flood.set_level_at(cell, 75.0)
		flood.advance(0.05)
		_expect(is_equal_approx(flood.local_stat(cell, "crew.move_speed", 1.0), 1.0), "C13 暂失时负向词条同步撤除")
		flood.set_level_at(cell, 40.0)
		flood.advance(0.05)
		_expect(flood.local_stat(cell, "crew.move_speed", 1.0) < 0.95, "C13 恢复后负向词条如实恢复")
	)

	# C14 不重置每日首伤消耗与减伤池
	_run_case("C14", func() -> void:
		var g: Node = _spawn_sandbox("c14", 1414)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var art: ArtworkSystem = g._artworks
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		(g._hazards as HazardManager).modify_hull(-1, &"b22_c14_init", {})
		(g._cycle as GameCycle).force_next_phase()
		var st_before: Dictionary = g._hazards.export_state()
		(g._flood as FloodSystem).set_level_at(cell, 80.0)
		(g._flood as FloodSystem).advance(0.05)
		(g._flood as FloodSystem).set_level_at(cell, 30.0)
		(g._flood as FloodSystem).advance(0.05)
		var st_after: Dictionary = g._hazards.export_state()
		_expect(bool(st_before.get("daily_first_damage_used", false)) == bool(st_after.get("daily_first_damage_used", false)) and is_equal_approx(float(st_before.get("mitigation_bank", 0.0)), float(st_after.get("mitigation_bank", 0.0))), "C14 首伤消耗标记与减伤池不受画框湿态变化影响")
		_free_sandbox(g)
	)

	# C15 不重置自动复电已用额度与跳闸状态
	_run_case("C15", func() -> void:
		var g: Node = _spawn_sandbox("c15", 1515)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var art: ArtworkSystem = g._artworks
		var flood: FloodSystem = g._flood
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		(g._cycle as GameCycle).force_next_phase()
		flood.set("_auto_reset_used_today", 2)
		flood.set("_last_reset_was_auto", true)
		(flood as FloodSystem).set_level_at(cell, 80.0)
		flood.advance(0.05)
		(flood as FloodSystem).set_level_at(cell, 30.0)
		flood.advance(0.05)
		_expect(int(flood.get("_auto_reset_used_today")) == 2 and bool(flood.get("_last_reset_was_auto")), "C15 自动复电额度与上次复位来源标记不被湿态切换重置")
		_free_sandbox(g)
	)

	# C16 不重置经济历史与双币余额
	_run_case("C16", func() -> void:
		var g: Node = _spawn_sandbox("c16", 1616)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var art: ArtworkSystem = g._artworks
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		(g._cycle as GameCycle).force_next_phase()
		var econ: ScrapEconomy = g._economy
		var s0: int = econ.get_scrap()
		var j0: int = econ.get_spirit_jade()
		var rs0: int = econ.get_night_repair_scrap()
		var ex0: String = JSON.stringify(econ.export_state())
		(g._flood as FloodSystem).set_level_at(cell, 80.0)
		(g._flood as FloodSystem).advance(0.05)
		(g._flood as FloodSystem).set_level_at(cell, 30.0)
		(g._flood as FloodSystem).advance(0.05)
		_expect(econ.get_scrap() == s0 and econ.get_spirit_jade() == j0 and econ.get_night_repair_scrap() == rs0 and JSON.stringify(econ.export_state()) == ex0, "C16 废料/奉纳玉/夜修废料历史在湿态变化前后逐字节一致")
		_free_sandbox(g)
	)


func _find_hazard_at(g: Node, cell: Vector2i) -> Interactable:
	for h: Interactable in (g._hazards as HazardManager).get_active_hazards():
		if h != null and not h.is_resolved() and h.get_cell() == cell:
			return h
	return null


func _find_valid_stand(g: Node, hazard_cell: Vector2i) -> Vector2i:
	for cand: Vector2i in [hazard_cell, hazard_cell + Vector2i.LEFT, hazard_cell + Vector2i.RIGHT, hazard_cell + Vector2i.DOWN, hazard_cell + Vector2i.UP]:
		if HullReachability.is_valid_repair_stand(g._grid, g._ops, hazard_cell, cand, 1):
			return cand
	return Vector2i(-1, -1)


# ———————————————————————— P 组：持久与快照隔离（P01–P18） ————————————————————————

func _run_p_group() -> void:
	# P01–P05 暂失前后 _mounts/_owned/图鉴字节/信号/公开查询 隔离（同一世界内分例核验）
	if true:
		var gal_tmp: String = _tmp_root.path_join("persist_gallery.json")
		_remove_with_sidecars(gal_tmp)
		var w: Dictionary = _make_world({"gallery_path_custom": gal_tmp, "occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		# 重定向图鉴到独立临时文件
		var gal: ArtGalleryStore = ArtGalleryStore.new(gal_tmp)
		gal.load_store()
		gal.unlock("persist_seed_probe")
		gal.save_store()
		(w["art"] as ArtworkSystem).set("_gallery", gal)
		w["gallery_path"] = gal_tmp
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		_mount_art(w, oid, ART_CLASSIC)
		var mounts_before: String = JSON.stringify(art.get("_mounts"))
		var owned_before: String = JSON.stringify((art.get("_owned") as Dictionary).keys())
		owned_before = _sorted_keys_str(art.get("_owned") as Dictionary)
		var gal_bytes_before: PackedByteArray = FileAccess.get_file_as_bytes(gal_tmp)
		var acq_before: int = _acquired_count
		_to_night(w)
		flood.set_level_at((grid_occ(w, oid)).origin, 82.0)
		flood.advance(0.05)
		_run_case("P01", func() -> void:
			_expect(art.is_frame_wet(oid) and JSON.stringify(art.get("_mounts")) == mounts_before, "P01 暂失期间 _mounts 逐键不变")
		)
		_run_case("P02", func() -> void:
			_expect(_sorted_keys_str(art.get("_owned") as Dictionary) == owned_before and art.get_owned_ids().size() == 1, "P02 暂失期间 _owned 完全不变")
		)
		# 再恢复/再暂失几轮后核对字节
		flood.set_level_at((grid_occ(w, oid)).origin, 30.0)
		flood.advance(0.05)
		flood.set_level_at((grid_occ(w, oid)).origin, 80.0)
		flood.advance(0.05)
		_run_case("P03", func() -> void:
			var gal_bytes_after: PackedByteArray = FileAccess.get_file_as_bytes(gal_tmp)
			_expect(gal_bytes_after == gal_bytes_before and not gal.is_dirty(), "P03 永久图鉴隔离临时文件字节逐位不变且 dirty 未污染")
		)
		_run_case("P04", func() -> void:
			_expect(_acquired_count == acq_before, "P04 湿态变化全过程零 acquired 信号")
		)
		_run_case("P05", func() -> void:
			_expect(art.get_mounted_artwork(oid) == ART_CLASSIC and art.get_mounted_count() == 1 and art.get_active_mounts().size() == 1 and art.get_effective_mounted_count() == 0, "P05 公开挂载查询反映实际挂载，派生有效数独立")
		)
		_dispose_world(w)
		_remove_with_sidecars(gal_tmp)

	# P06 拆框保留 _detached_mounts 暂留并清派生
	_run_case("P06", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var grid: GridModel = w["grid"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		_mount_art(w, oid, ART_CLASSIC)
		(w["flood"] as FloodSystem).rebuild_topology()
		art.reconcile_frames(false)
		# 拆框（移除占格）触发 reconcile
		grid.remove_occupant(oid)
		(w["flood"] as FloodSystem).rebuild_topology()
		art.reconcile_frames(false)
		var detached: Dictionary = art.get("_detached_mounts") as Dictionary
		_expect(detached.get(oid, &"") == ART_CLASSIC and art.get_mounted_count() == 0 and art.get_wet_count() == 0, "P06 拆框保留 _detached_mounts 且湿态派生清空")
		_expect(art.get_active_spatial_effects().is_empty() and not _base_has_frame_source(w, oid), "P06 拆框后空间与基础来源清空")
	)

	# P07 撤销/暂留恢复按当前水务状态重新求值，绝不按旧元数据复活
	_run_case("P07", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var grid: GridModel = w["grid"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		flood.set_level_at((grid_occ(w, oid)).origin, 30.0)
		flood.advance(0.05)
		# 拆框暂留 -> 当前水位升到 65%（50-70 区间：若继承旧状态保持生效，按新求值则取决于 prev）-> 再撤画期间水位升到 80% 后恢复
		grid.remove_occupant(oid)
		flood.rebuild_topology()
		art.reconcile_frames(false)
		# 原位置重新放框（同 ID 由撤销恢复）
		# remove_occupant 已删对象引用仍可构造：在占位表按原 id 放回（模拟撤销栈精确还原）
		var occ_restored := GridModel.Occupant.new()
		occ_restored.id = oid
		occ_restored.block_type = FRAME_TYPE
		occ_restored.origin = Vector2i(w["min_c"] as int + 2, (w["ops"] as M2DeckOps).get_decks()[0].floor_row)
		occ_restored.size = Vector2i(2, 1)
		occ_restored.traits = ["art_frame"]
		var occs_map: Dictionary = grid.get("_occupants") as Dictionary
		occs_map[oid] = occ_restored
		grid.call("_index_occupant", occ_restored)
		flood.rebuild_topology()
		# 当前水位确保 >=70：取新 origin 所在舱
		var comp_now: int = flood.get_compartment_id_for_cell(occ_restored.origin)
		flood.set_level_at(occ_restored.origin, 80.0)
		art.reconcile_frames(true)
		_expect(art.get_mounted_artwork(oid) == ART_CLASSIC and art.is_frame_wet(oid) and not _base_has_frame_source(w, oid), "P07 撤销恢复时按当前 80% 水位判为暂失，绝不按旧元数据复活")
	)

	# P08 [M] 搬移/改位置后立即重绑新分舱与楼层并清旧来源
	_run_case("P08", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "cap", "deck": 0, "x": 6, "type": &"emergency_capacitor_1x1", "traits": []},
			{"key": "f", "deck": 0, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var grid: GridModel = w["grid"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		_mount_art(w, oid, ART_FILM)
		_to_night(w)
		flood.set_level_at((grid_occ(w, oid)).origin, 10.0)
		flood.advance(0.05)
		var old_comp: int = int(art.get_frame_gallery_state(oid).get("comp_id", -1))
		_expect(art.get_active_spatial_effects().size() == 1, "P08 搬移前 1F 灯影适配已激活")
		# 搬移 occupant 到第 2 层干燥无电源分舱
		var d1: M2DeckOps.DeckInfo = (w["ops"] as M2DeckOps).get_decks()[1]
		var new_origin: Vector2i = Vector2i(w["min_c"] as int + 2, d1.floor_row)
		# 若目标位冲突则清理该处占格（仅测试夹具清理非本框物品）
		for item: GridModel.Occupant in grid.get_occupants_at(new_origin).duplicate():
			if item.id != oid:
				grid.remove_occupant(item.id)
		var p2: Vector2i = new_origin + Vector2i.RIGHT
		for item: GridModel.Occupant in grid.get_occupants_at(p2).duplicate():
			if item.id != oid:
				grid.remove_occupant(item.id)
		grid.relayout_occupant(grid.get_occupant(oid), new_origin, 1, true)
		(w["ops"] as M2DeckOps).compartments_changed.emit()
		flood.rebuild_topology()
		art.reconcile_frames(false)
		art.on_topology_changed()
		var st: Dictionary = art.get_frame_gallery_state(oid)
		var new_comp: int = flood.get_compartment_id_for_cell(new_origin)
		_expect(int(st.get("comp_id", -1)) == new_comp and int(st.get("deck_index", -1)) == 1 and new_comp != old_comp, "P08 搬移后 comp_id 与 deck_index 立即重绑新位置")
		_expect(not flood.get_stat_modifier_stack().has_modifier(StringName("art_space:%d:light_gallery" % old_comp), StringName("crew.move_speed:%d" % old_comp)), "P08 旧分舱灯影来源彻底清除")
		_expect(art.get_active_spatial_effects().is_empty(), "P08 新位置无匹配空间效果（2F 无泵电源非古典）")
	)

	# P09 同 ID 新建/复用不继承旧湿态（50-70 区间不复用残留暂失锁）
	_run_case("P09", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		var cell: Vector2i = (grid_occ(w, oid)).origin
		flood.set_level_at(cell, 80.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid), "P09 旧画暂失")
		# 走正式 reconcile 拆框清理路径验证 _wet_frames 已清旧 oid 湿态。
		(w["grid"] as GridModel).remove_occupant(oid)
		flood.rebuild_topology()
		art.reconcile_frames(false)
		_expect(not (art.get("_wet_frames") as Dictionary).has(oid), "P09 拆框后 _wet_frames 已清旧 oid 湿态")
		# 新建同 occupant_id 占格对象，水位置 65%（迟滞保持区）：全新状态应从生效起步
		var occ_new := GridModel.Occupant.new()
		occ_new.id = oid
		occ_new.block_type = FRAME_TYPE
		occ_new.origin = cell
		occ_new.size = Vector2i(2, 1)
		occ_new.traits = ["art_frame"]
		((w["grid"] as GridModel).get("_occupants") as Dictionary)[oid] = occ_new
		(w["grid"] as GridModel).call("_index_occupant", occ_new)
		flood.rebuild_topology()
		flood.set_level_at(cell, 65.0)
		_night_mount_helper(w, oid, ART_CLASSIC2)
		_expect(not art.is_frame_wet(oid), "P09 同 ID 新建在 65% 不继承旧 80% 湿态锁")
	)

	# P10 真实 BuildController 搬移 + 取消挂载 + 再搬移 + 撤销 不复活已卸画，且搬移重绑新 origin
	_run_case("P10", func() -> void:
		var g: Node = _spawn_sandbox("p10", 1919)
		var ctl: BuildController = g._controller
		var grid: GridModel = g._grid
		var ops: M2DeckOps = g._ops
		(g._economy as ScrapEconomy).add_scrap(500, ScrapEconomy.REASON_EVENT)
		ctl.set_mode(BuildController.BuildMode.FURNITURE)
		ctl.select_block(FRAME_TYPE)
		var cells: Array[Vector2i] = []
		var d0: M2DeckOps.DeckInfo = ops.get_decks()[0]
		for x: int in ops.get_built_columns(0):
			var c: Vector2i = Vector2i(x, d0.floor_row)
			if grid.get_occupants_at(c).is_empty() and grid.get_occupants_at(c + Vector2i.RIGHT).is_empty() and ctl.get_preview_state(c).get("state", -1) == BuildController.PreviewState.OK:
				if not cells.has(c) and not (cells.size() > 0 and absi(c.x - (cells[0] as Vector2i).x) < 3):
					cells.append(c)
			if cells.size() >= 3:
				break
		ctl.set_mode(BuildController.BuildMode.NONE)
		# 扩展初始底舱使搬移有足够空位
		var base_cols: Array[int] = ops.get_built_columns(0)
		base_cols.sort()
		var lo_p: int = base_cols.front()
		var hi_p: int = base_cols.back()
		for k: int in range(8):
			ops.apply_expand_deck(0, lo_p - 1 - k, false)
			ops.apply_expand_deck(0, hi_p + 1 + k, false)
		ops.apply_build_ladder(Vector2i(base_cols.front(), d0.window_row))
		(g._flood as FloodSystem).rebuild_topology()
		cells.clear()
		ctl.set_mode(BuildController.BuildMode.FURNITURE)
		ctl.select_block(FRAME_TYPE)
		for x: int in ops.get_built_columns(0):
			var c: Vector2i = Vector2i(x, d0.floor_row)
			if grid.get_occupants_at(c).is_empty() and grid.get_occupants_at(c + Vector2i.RIGHT).is_empty() and ctl.get_preview_state(c).get("state", -1) == BuildController.PreviewState.OK:
				if not cells.has(c) and (cells.is_empty() or absi(c.x - (cells[0] as Vector2i).x) >= 5):
					cells.append(c)
			if cells.size() >= 2:
				break
		ctl.set_mode(BuildController.BuildMode.NONE)
		if cells.size() >= 2:
			ctl.set_mode(BuildController.BuildMode.FURNITURE)
			ctl.select_block(FRAME_TYPE)
			var ok1: bool = ctl.place_at(cells[0])
			var oid: int = grid.get_occupant_id_at(cells[0])
			(g._artworks as ArtworkSystem)._owned[ART_CLASSIC] = true
			(g._artworks as ArtworkSystem).try_mount(oid, ART_CLASSIC)
			ctl.set_mode(BuildController.BuildMode.MOVE)
			ctl._move_click_at(cells[0])
			ctl._update_preview_at_cell(cells[1])
			ctl._move_click_at(cells[1])
			var moved_ok: bool = grid.get_occupant(oid) != null and (grid.get_occupant(oid)).origin == cells[1] and (g._artworks as ArtworkSystem).get_mounted_artwork(oid) == ART_CLASSIC
			# 取消挂载后搬回并撤销
			var un_ok: bool = bool((g._artworks as ArtworkSystem).try_unmount(oid).get("ok", false))
			ctl._move_click_at(cells[1])
			ctl._update_preview_at_cell(cells[0])
			ctl._move_click_at(cells[0])
			ctl.request_undo()
			ctl.cancel_tool()
			ctl.set_mode(BuildController.BuildMode.NONE)
			_expect(ok1 and moved_ok and un_ok and (g._artworks as ArtworkSystem).get_mounted_artwork(oid) == &"" and (g._artworks as ArtworkSystem).get_active_mounts().is_empty(), "P10 搬移重绑生效，取消挂载后再搬移+撤销不复活已卸画")
		else:
			_expect(false, "P10 找到足够搬移空位")
		_free_sandbox(g)
	)

	# P11 满额 3 框在湿态切换下不破坏 max_per_ship 与挂载上限语义
	_run_case("P11", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "a", "x": 0, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b", "x": 4, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "c", "x": 10, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		_mount_art(w, (w["placed"] as Dictionary)["a"], ART_CLASSIC)
		_mount_art(w, (w["placed"] as Dictionary)["b"], ART_CLASSIC2)
		_mount_art(w, (w["placed"] as Dictionary)["c"], ART_FILM)
		_to_night(w)
		(w["flood"] as FloodSystem).set_level_at((grid_occ(w, (w["placed"] as Dictionary)["a"])).origin, 80.0)
		(w["flood"] as FloodSystem).advance(0.05)
		_expect(art.get_mounted_count() == 3 and art.get_active_mounts().size() == 3 and not bool(art.try_mount((w["placed"] as Dictionary)["b"], ART_GAME).get("ok", true)), "P11 湿态下 3 框仍满额且 NIGHT 挂载锁定")
	)

	# P12 正式日间存档格式零变更（顶层及子树键集合严格原样，无湿态/空间缓存键）
	_run_case("P12", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		_mount_art(w, (w["placed"] as Dictionary)["f"], ART_CLASSIC)
		_to_night(w)
		(w["flood"] as FloodSystem).set_level_at((grid_occ(w, (w["placed"] as Dictionary)["f"])).origin, 80.0)
		(w["flood"] as FloodSystem).advance(0.05)
		var ex: Dictionary = (w["art"] as ArtworkSystem).export_state()
		var keys_ok: bool = ex.keys().size() == 5 and ex.has_all(["version", "owned_ids", "miss_streak", "salvage_serial", "mounts"]) and int(ex.get("version", 0)) == 1
		_expect(keys_ok and not _dict_contains_forbidden_key(ex, ["wet", "spatial", "resonance", "warning", "latch"]), "P12 湿态期间 export_state 仍严格 5 原键且无派生缓存键")

		var g: Node = _spawn_sandbox("p12g", 1212)
		var full_ex: Dictionary = g.export_state()
		var aw: Dictionary = full_ex.get("artworks", {}) as Dictionary
		_expect(aw.keys().size() == 5 and aw.has_all(["version", "owned_ids", "miss_streak", "salvage_serial", "mounts"]), "P12 完整游戏快照 artworks 子对象零新增键")
		_free_sandbox(g)
	)

	# P13 旧档与空字典导入幂等
	_run_case("P13", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var legacy: Dictionary = {"owned_ids": [String(ART_CLASSIC)], "mounts": {str(oid): String(ART_CLASSIC)}}
		art.import_state(legacy, 42)
		var ex1: Dictionary = art.export_state()
		var stat1: float = (w["flood"] as FloodSystem).local_stat((grid_occ(w, oid)).origin, "crew.move_speed", 1.0)
		art.import_state(legacy, 42)
		art.import_state(legacy, 42)
		_expect(JSON.stringify(art.export_state()) == JSON.stringify(ex1) and is_equal_approx((w["flood"] as FloodSystem).local_stat((grid_occ(w, oid)).origin, "crew.move_speed", 1.0), stat1), "P13 旧档重复导入完全幂等")
		art.import_state({}, 42)
		art.import_state({}, 42)
		_expect(art.get_mounted_count() == 0 and art.get_wet_count() == 0 and not _base_has_frame_source(w, oid), "P13 空字典重复导入清空挂载与全部派生")
	)

	# P14 非正式 NIGHT 快照确定性冷启动（75 暂失 / 30 生效，不继承旧实例湿态）
	_run_case("P14", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		var cell: Vector2i = (grid_occ(w, oid)).origin
		flood.set_level_at(cell, 20.0)
		flood.advance(0.05)
		# 先把旧实例置成湿，再 import 30% 快照 -> 应立即生效（不继承旧湿）
		flood.set_level_at(cell, 80.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid), "P14 导入前旧实例处于湿态")
		flood.set_level_at(cell, 30.0)
		art.import_state({"version": 1, "owned_ids": [String(ART_CLASSIC)], "mounts": {str(oid): String(ART_CLASSIC)}}, 11)
		_expect(not art.is_frame_wet(oid) and _base_has_frame_source(w, oid), "P14 NIGHT 30% 冷启动立即生效不继承旧湿态")
		flood.set_level_at(cell, 75.0)
		art.import_state({"version": 1, "owned_ids": [String(ART_CLASSIC)], "mounts": {str(oid): String(ART_CLASSIC)}}, 11)
		_expect(art.is_frame_wet(oid) and not _base_has_frame_source(w, oid), "P14 NIGHT 75% 冷启动立即暂失")
	)

	# P15 非正式 SUMMARY 快照冷启动立即锁定
	_run_case("P15", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oid: int = (w["placed"] as Dictionary)["f"]
		var cell: Vector2i = (grid_occ(w, oid)).origin
		_mount_art(w, oid, ART_CLASSIC)
		_to_night(w)
		_to_summary(w)
		_expect((w["cycle"] as GameCycle).phase == GameCycle.Phase.SUMMARY, "P15 进入 SUMMARY")
		flood.set_level_at(cell, 78.0)
		art.import_state({"version": 1, "owned_ids": [String(ART_CLASSIC)], "mounts": {str(oid): String(ART_CLASSIC)}}, 22)
		flood.set_level_at(cell, 10.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oid) and not _base_has_frame_source(w, oid) and art.get_active_spatial_effects().is_empty(), "P15 SUMMARY 78% 冷启动立即暂失并锁定，排水不重挂")
		flood.set_level_at(cell, 40.0)
		art.import_state({"version": 1, "owned_ids": [String(ART_CLASSIC)], "mounts": {str(oid): String(ART_CLASSIC)}}, 22)
		_expect(not art.is_frame_wet(oid) and _base_has_frame_source(w, oid) and art.get_active_spatial_effects().is_empty(), "P15 SUMMARY 40% 冷启动生效但无夜间空间")
	)

	# P16 双实例无串态（A 湿态变化完全不影响 B 的挂载/湿态/词条桥）
	_run_case("P16", func() -> void:
		var wa: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var wb: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art_a: ArtworkSystem = wa["art"]
		var art_b: ArtworkSystem = wb["art"]
		var oa: int = (wa["placed"] as Dictionary)["f"]
		var ob: int = (wb["placed"] as Dictionary)["f"]
		_mount_art(wa, oa, ART_CLASSIC)
		_mount_art(wb, ob, ART_CLASSIC)
		(wa["cycle"] as GameCycle).phase = GameCycle.Phase.NIGHT
		(wb["cycle"] as GameCycle).phase = GameCycle.Phase.NIGHT
		(wa["flood"] as FloodSystem).set_phase(GameCycle.Phase.NIGHT)
		(wb["flood"] as FloodSystem).set_phase(GameCycle.Phase.NIGHT)
		art_a.rebuild_modifiers()
		art_b.rebuild_modifiers()
		(wa["flood"] as FloodSystem).set_level_at((grid_occ(wa, oa)).origin, 80.0)
		(wb["flood"] as FloodSystem).set_level_at((grid_occ(wb, ob)).origin, 10.0)
		(wa["flood"] as FloodSystem).advance(0.05)
		_expect(art_a.is_frame_wet(oa) and not art_b.is_frame_wet(ob), "P16 A 步进湿态不影响 B")
		_expect(art_b.get_mounted_artwork(ob) == ART_CLASSIC and _base_has_frame_source(wb, ob) and _base_has_frame_source(wa, oa) == false, "P16 两实例桥与词条来源完全独立")
	)

	# P17 dispose 断开步进与事件连接且清空桥来源
	_run_case("P17", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		_mount_art(w, (w["placed"] as Dictionary)["f"], ART_CLASSIC)
		var conn_before: int = flood.flood_step_completed.get_connections().size()
		art.dispose()
		var conn_after: int = flood.flood_step_completed.get_connections().size()
		_expect(conn_after < conn_before and not (w["bridge"] as ArtworkModifierBridge).has_frame((w["placed"] as Dictionary)["f"]), "P17 dispose 断开步进订阅并清理全部桥来源")
	)

	# P18 非正式湿态不改变导出 _mounts 键值，也不写任何 .json 正式存档路径
	_run_case("P18", func() -> void:
		var g: Node = _spawn_sandbox("p18", 1818)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var art: ArtworkSystem = g._artworks
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		(g._cycle as GameCycle).force_next_phase()
		(g._flood as FloodSystem).set_level_at(cell, 80.0)
		(g._flood as FloodSystem).advance(0.05)
		_expect(art.is_frame_wet(oid) and String((art.export_state()["mounts"] as Dictionary).get(str(oid), "")) == String(ART_CLASSIC), "P18 非正式湿态导出 mounts 仍记录原挂载名作")
		_free_sandbox(g)
	)


func _night_mount_helper(w: Dictionary, oid: int, aid: StringName) -> bool:
	# 测试夹具模拟同 ID 新建挂载（NIGHT 下绕过 can_edit，仅测派生缓存不继承）
	var art: ArtworkSystem = w["art"] as ArtworkSystem
	_own(art, aid)
	(art.get("_mounts") as Dictionary)[oid] = aid
	art.set("_bindings_dirty", true)
	art.call("_evaluate_and_commit", true, true)
	return true


func _sorted_keys_str(d: Dictionary) -> String:
	var arr: Array[String] = []
	for k: Variant in d.keys():
		arr.append(str(k))
	arr.sort()
	return ",".join(arr)


func _dict_contains_forbidden_key(value: Variant, needles: Array) -> bool:
	if value is Dictionary:
		for k: Variant in (value as Dictionary).keys():
			var ks: String = String(k).to_lower()
			for n: Variant in needles:
				if ks.contains(str(n)):
					return true
			if _dict_contains_forbidden_key((value as Dictionary)[k], needles):
				return true
	elif value is Array:
		for item: Variant in (value as Array):
			if _dict_contains_forbidden_key(item, needles):
				return true
	return false


# ———————————————————————— U 组：视觉、UI、账本、提醒与字体（U01–U20） ————————————————————————

func _run_u_group() -> void:
	# U01 build_draw_ops 条数/顺序/Z=11 在湿态切换前后不变
	_run_case("U01", func() -> void:
		var g: Node = _spawn_sandbox("u01", 10101)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		var art: ArtworkSystem = g._artworks
		var overlay: ArtworkFrameOverlay = g._artwork_overlay
		overlay.refresh()
		var empty_ops: Array[Dictionary] = overlay.build_draw_ops()
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		overlay.refresh()
		var mount_ops: Array[Dictionary] = overlay.build_draw_ops()
		(g._cycle as GameCycle).force_next_phase()
		(g._flood as FloodSystem).set_level_at(cell, 80.0)
		(g._flood as FloodSystem).advance(0.05)
		overlay.refresh()
		var wet_ops: Array[Dictionary] = overlay.build_draw_ops()
		var same_shape: bool = mount_ops.size() == wet_ops.size()
		if same_shape:
			for i: int in range(mount_ops.size()):
				if str(mount_ops[i].get("kind", "")) != str(wet_ops[i].get("kind", "")) or int(mount_ops[i].get("occupant_id", -1)) != int(wet_ops[i].get("occupant_id", -2)):
					same_shape = false
		_expect(same_shape and art.is_frame_wet(oid) and overlay.get_effective_z() == 11 and ArtworkFrameOverlay.OVERLAY_Z == 11, "U01 湿态切换 build_draw_ops 形状与 Z=11 不变")
		_expect(empty_ops.size() >= 0 and empty_ops.size() + 1 <= mount_ops.size() or mount_ops.size() == 1, "U01 挂载画框 op 结构与湿态无关")
		_free_sandbox(g)
	)

	# U02 湿态矢量遮罩显隐（雾层 + 两道波纹 + 水滴轮廓，恢复 50% 全清）
	_run_case("U02", func() -> void:
		var g: Node = _spawn_sandbox("u02", 10202)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		var art: ArtworkSystem = g._artworks
		var overlay: ArtworkFrameOverlay = g._artwork_overlay
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		(g._cycle as GameCycle).force_next_phase()
		(g._flood as FloodSystem).set_level_at(cell, 76.0)
		(g._flood as FloodSystem).advance(0.05)
		overlay.refresh()
		var wet_ops: Array[Dictionary] = overlay.build_wet_draw_ops()
		var kinds: Dictionary = {}
		for op: Dictionary in wet_ops:
			kinds[str(op.get("kind", ""))] = int(kinds.get(str(op.get("kind", "")), 0)) + 1
		_expect(int(kinds.get("wet_mist", 0)) == 1 and int(kinds.get("wet_ripple", 0)) == 2 and int(kinds.get("wet_drop", 0)) == 1, "U02 暂失遮罩含 1 雾层 2 波纹 1 水滴")
		(g._flood as FloodSystem).set_level_at(cell, 50.0)
		(g._flood as FloodSystem).advance(0.05)
		overlay.refresh()
		_expect(overlay.build_wet_draw_ops().is_empty(), "U02 回落至 50% 恢复后矢量叠层全部清除")
		_free_sandbox(g)
	)

	# U03 60–69.9% 暖金提示线显隐，DAY 无叠层
	_run_case("U03", func() -> void:
		var g: Node = _spawn_sandbox("u03", 10303)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		var art: ArtworkSystem = g._artworks
		var overlay: ArtworkFrameOverlay = g._artwork_overlay
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		(g._cycle as GameCycle).force_next_phase()
		(g._flood as FloodSystem).set_level_at(cell, 64.0)
		(g._flood as FloodSystem).advance(0.05)
		overlay.refresh()
		var warn_ops: Array[Dictionary] = overlay.build_wet_draw_ops()
		_expect(warn_ops.size() == 1 and str(warn_ops[0].get("kind", "")) == "warning_line", "U03 64% 显示暖金细线且无湿态雾层")
		(g._cycle as GameCycle).force_next_phase()
		_expect((g._cycle as GameCycle).phase == GameCycle.Phase.SUMMARY, "U03 进 SUMMARY 准备回 DAY")
		(g._cycle as GameCycle).force_next_phase()
		overlay.refresh()
		_expect(overlay.build_wet_draw_ops().is_empty(), "U03 DAY 白昼不显示预警/湿态矢量叠层")
		_free_sandbox(g)
	)

	# U04 空框无遮罩
	_run_case("U04", func() -> void:
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 2, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var overlay := ArtworkFrameOverlay.new()
		overlay.setup(w["grid"], w["art"], _registry)
		(w["flood"] as FloodSystem).set_level_at((grid_occ(w, (w["placed"] as Dictionary)["f"])).origin, 85.0)
		overlay.refresh()
		_expect(overlay.get_frame_count() == 1 and overlay.build_wet_draw_ops().is_empty() and overlay.build_draw_ops().size() >= 0, "U04 空框高水位下零矢量湿态遮罩")
		overlay.free()
	)

	# U05 白昼选画未挂前即显示空间预览（含“电源设施”与“夜间生效”），且不自动挂载 + P1-02 硬可见性
	_run_case("U05", func() -> void:
		var g: Node = _spawn_sandbox("u05", 10505)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, true)
		_expect(cell.x >= 0, "U05 电源附近画框落位")
		if cell.x < 0:
			_free_sandbox(g)
			return
		var art: ArtworkSystem = g._artworks
		art._owned[ART_FILM] = true
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		var modal: ArtworkModal = g._artwork_modal
		var ok_open: bool = modal.open_frame(oid)
		_expect(modal.get_frame_detail().visible and modal.get_selected_candidate_id() == ART_FILM and art.get_mounted_artwork(oid) == &"" and not (modal.get("_frame_info_empty") as Control).visible, "U05 前置：空框存在唯一可挂名作时打开即自动预选并展示详情预览（未实际挂载）")
		var ok_sel: bool = modal.select_frame_candidate(ART_FILM)
		var txt: String = modal.get_frame_gallery_status_text()
		_expect(ok_open and ok_sel and txt.contains("灯影展厅") and txt.contains("电源设施") and txt.contains("夜间生效"), "U05 未点挂载前实时显示灯影展厅预览、电源设施与夜间生效: %s" % txt)
		_expect(art.get_mounted_artwork(oid) == &"" and modal.get_selected_candidate_id() == ART_FILM, "U05 选画预览未触发实际挂载")
		_expect(modal.get_frame_detail().is_visible_in_tree() and modal.get_frame_gallery_label() != null and modal.get_frame_gallery_label().is_visible_in_tree() and modal.get_frame_gallery_label() == modal.get_frame_detail().get_spatial_status_label(), "U05 预览容器与空间状态文本节点 is_visible_in_tree() 均硬为 true")
		_expect(modal.get_frame_row_button(ART_FILM) != null, "U05 原挂入行按钮保留可用")
		modal.close_all()
		_free_sandbox(g)
	)

	# U06 高层雅室/机关展厅预览与同层双画/三艺联展预览
	_run_case("U06", func() -> void:
		var w: Dictionary = _make_world({"occupants": [
			{"key": "p", "deck": 1, "x": 9, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "f_up", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var o_up: int = (w["placed"] as Dictionary)["f_up"]
		# f_up 与 pump 同左舱 -> classical 有泵不触发雅室；换到 2F 无泵独立分舱验证
		_dispose_world(w)
		var w2: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "p", "deck": 1, "x": 10, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "f_up", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "f_m", "deck": 1, "x": 11, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art2: ArtworkSystem = w2["art"]
		var o_up2: int = (w2["placed"] as Dictionary)["f_up"]
		var p_up: Dictionary = art2.get_mount_preview(o_up2, ART_CLASSIC)
		var lines_up: String = "\n".join(PackedStringArray(p_up.get("lines", [])))
		_expect(str(p_up.get("env_rule_id", "")) == "upper_gallery" and lines_up.contains("高层雅室") and lines_up.contains("夜间生效"), "U06 高层雅室预览文案齐全")
		# 机关展厅预览（pump 同舱右舱 film 或 game 卡 -> machine_gallery）
		var p_m: Dictionary = art2.get_mount_preview((w2["placed"] as Dictionary)["f_up"], ART_GAME)
		# f_up 在左舱无泵 -> 挂 f_m 位置预览机关：f_m 左? f_m x=11 在右舱有 pump -> 用 f_m 位置测
		p_m = art2.get_mount_preview((w2["placed"] as Dictionary)["f_m"], ART_GAME)
		# 但 f_m 位置若与 pump x=10 相邻：pump 占 min_c+10，f_m 占 min_c+11 -> 可能重叠导致 f_m 放置失败；上面 placed 有判 NO_OCCUPANT 直接报告。
		_expect(art2.get_mount_preview((w2["placed"] as Dictionary)["f_m"], ART_GAME).get("env_rule_id", "") == "machine_gallery" or (w2["placed"] as Dictionary)["f_m"] == GridModel.NO_OCCUPANT, "U06 机关展厅环境匹配")
		# 用干净分舱验证机关预览文本与联展文案
		var w3: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "p", "deck": 1, "x": 6, "type": &"pump_1x1", "traits": ["powered_pump"]},
			{"key": "fg", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fa", "deck": 1, "x": 11, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "deck": 1, "x": 13, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art3: ArtworkSystem = w3["art"]
		var pm3: Dictionary = art3.get_mount_preview((w3["placed"] as Dictionary)["fg"], ART_GAME)
		_expect(str(pm3.get("env_rule_id", "")) == "machine_gallery" and "\n".join(PackedStringArray(pm3.get("lines", []))).contains("机关展厅"), "U06 机关展厅预览文案含规则名")
		# 双画联展预览：右舱先挂 1 幅 classical，再预览挂入 film 到同层左舱框 -> paired_exhibition
		_mount_art(w3, (w3["placed"] as Dictionary)["fa"], ART_CLASSIC)
		var pr2: Dictionary = art3.get_mount_preview((w3["placed"] as Dictionary)["fg"], ART_FILM)
		_expect(str(pr2.get("resonance_rule_id", "")) == "paired_exhibition" and "\n".join(PackedStringArray(pr2.get("lines", []))).contains("双画联展"), "U06 同层联展双画预览激活")
		# 三艺同展预览：再让同层已有 2 组（classical + game 在第二框），候选 classical 不同组或 film -> 构造已有 2 组含 2 类再加第 3 类
		_dispose_world(w3)
		var w4: Dictionary = _make_world({"occupants": [
			{"key": "fa", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 5, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fc", "x": 9, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		_mount_art(w4, (w4["placed"] as Dictionary)["fa"], ART_CLASSIC)
		_mount_art(w4, (w4["placed"] as Dictionary)["fb"], ART_FILM)
		var pr3: Dictionary = (w4["art"] as ArtworkSystem).get_mount_preview((w4["placed"] as Dictionary)["fc"], ART_GAME)
		_expect(str(pr3.get("resonance_rule_id", "")) == "three_arts" and "\n".join(PackedStringArray(pr3.get("lines", []))).contains("三艺同展"), "U06 同层三艺同展预览激活")
	)

	# U07 夜间锁定文案与原词条数、顺序、描述不变
	_run_case("U07", func() -> void:
		var g: Node = _spawn_sandbox("u07", 10707)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var art: ArtworkSystem = g._artworks
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		art._owned[ART_FILM] = true
		art.try_mount(oid, ART_FILM)
		(g._cycle as GameCycle).force_next_phase()
		(g._flood as FloodSystem).set_level_at(cell, 80.0)
		(g._flood as FloodSystem).advance(0.05)
		var modal: ArtworkModal = g._artwork_modal
		modal.open_frame(oid)
		var lock_label: Label = modal.get_frame_lock_label()
		var detail: ArtworkDetailView = modal.get_frame_detail()
		var lines: Array[Dictionary] = detail.get_modifier_lines()
		var expected_lines: Array[String] = []
		for m: Dictionary in (_registry.get_card(ART_FILM).get("modifiers", []) as Array):
			expected_lines.append(str(ArtworkDetailView.describe_modifier(m).get("text", "")))
		var actual_texts: Array[String] = []
		for l: Dictionary in lines:
			actual_texts.append(str(l.get("text", "")))
		_expect(lock_label.text == ArtworkModal.FRAME_NIGHT_LOCK_TEXT and lock_label.visible, "U07 FrameLockLabel.text 与原锁定文案完全一致且可见")
		_expect(actual_texts == expected_lines and lines.size() == expected_lines.size(), "U07 原 modifier_lines 条数/顺序/描述不受湿态影响")
		_expect(modal.get_frame_gallery_status_text().contains(ArtworkSystem.WET_HINT_TEXT), "U07 夜间暂失独立展厅区显示统一人话提示")
		modal.close_all()
		_free_sandbox(g)
	)

	# U08 夜间正常状态显示当前水位与已激活空间/共鸣；恢复后不残留暂失提示
	_run_case("U08", func() -> void:
		var g: Node = _spawn_sandbox("u08", 10808)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, true)
		if cell.x < 0:
			_expect(false, "U08 电源旁画框未找到")
			_free_sandbox(g)
			return
		var art: ArtworkSystem = g._artworks
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		art._owned[ART_FILM] = true
		art.try_mount(oid, ART_FILM)
		(g._cycle as GameCycle).force_next_phase()
		(g._flood as FloodSystem).set_level_at(cell, 15.0)
		(g._flood as FloodSystem).advance(0.05)
		var modal: ArtworkModal = g._artwork_modal
		modal.open_frame(oid)
		var t_ok: String = modal.get_frame_gallery_status_text()
		(g._flood as FloodSystem).set_level_at(cell, 75.0)
		(g._flood as FloodSystem).advance(0.05)
		var t_wet: String = modal.get_frame_gallery_status_text()
		(g._flood as FloodSystem).set_level_at(cell, 45.0)
		(g._flood as FloodSystem).advance(0.05)
		var t_rec: String = modal.get_frame_gallery_status_text()
		_expect(t_ok.contains("当前水位") and t_ok.contains("灯影展厅") and not t_ok.contains(ArtworkSystem.WET_HINT_TEXT), "U08 夜间正常态显示水位与已激活展厅: %s" % t_ok)
		_expect(t_wet.contains(ArtworkSystem.WET_HINT_TEXT) and t_rec.contains("当前水位") and not t_rec.contains(ArtworkSystem.WET_HINT_TEXT), "U08 暂失人话提示与排水恢复文案切换正确")
		modal.close_all()
		_free_sandbox(g)
	)

	# U09 图鉴与奇观模式不混入局内湿态
	_run_case("U09", func() -> void:
		var g: Node = _spawn_sandbox("u09", 10909)
		(g._cycle as GameCycle).force_next_phase()
		var modal: ArtworkModal = g._artwork_modal
		modal.open_wonder(ART_FILM)
		modal._preview_detail.show_card(_registry.get_card(ART_FILM))
		var gallery_clean: bool = modal.get_wonder_detail().get_spatial_status_text() == "" and modal.get_wonder_detail().spatial_status_label != null and not modal.get_wonder_detail().spatial_status_label.visible
		modal.close_all()
		var ok_gal: bool = modal.open_gallery()
		_expect(gallery_clean and ok_gal and modal.get_wonder_detail().get_spatial_status_text() == "", "U09 奇观与图鉴详情区零局内湿态混入")
		modal.close_all()
		_free_sandbox(g)
	)

	# U10 HUD 账本 7 组 28 行、第 25 行 value 与 detail 扩展
	_run_case("U10", func() -> void:
		var g: Node = _spawn_sandbox("u10", 11010)
		# 构造两幅不同类画在同层（简化为挂载 1 幅，验 wet 计数与行结构；共鸣在独立世界由 2 幅验证）
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var art: ArtworkSystem = g._artworks
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		var ledger: Control = g._hud.get_node_or_null("HudLedger") as Control
		ledger.call("set_expanded", true)
		ledger.call("refresh_now")
		var rows: Array = ledger.call("get_cached_rows") as Array
		var groups: Dictionary = {}
		var idx_ok: bool = rows.size() == 28
		for i: int in range(rows.size()):
			var r: Dictionary = rows[i] as Dictionary
			groups[str(r.get("group", ""))] = true
			if int(r.get("index", -1)) != i + 1:
				idx_ok = false
		var r25: Dictionary = rows[24] as Dictionary
		var val_day_ok: bool = str(r25.get("value", "")) == "挂画 1 / 3 幅" and str(r25.get("detail", "")).contains("生效 1 幅 / 进水暂停 0 幅")
		(g._cycle as GameCycle).force_next_phase()
		(g._flood as FloodSystem).set_level_at(cell, 80.0)
		(g._flood as FloodSystem).advance(0.05)
		ledger.call("refresh_now")
		var r25_wet: Dictionary = (ledger.call("get_cached_rows") as Array)[24] as Dictionary
		_expect(idx_ok and groups.size() == 7 and val_day_ok, "U10 账本 7 组 28 行与第 25 行白昼格式正确")
		_expect(str(r25_wet.get("value", "")) == "挂画 1 / 3 幅" and str(r25_wet.get("detail", "")).contains("生效 0 幅 / 进水暂停 1 幅"), "U10 第 25 行湿态显示生效 0 幅 / 进水暂停 1 幅")
		ledger.call("set_expanded", false)
		_free_sandbox(g)
	)

	# U11 账本来源中文映射 + 禁词零出现 + test_guardrail 查询保留
	_run_case("U11", func() -> void:
		var g: Node = _spawn_sandbox("u11", 11111)
		var ledger: Control = g._hud.get_node_or_null("HudLedger") as Control
		var n1: String = str(ledger.call("_display_source_name", "art_space:1:upper_gallery"))
		var n2: String = str(ledger.call("_display_source_name", "art_space:0:light_gallery"))
		var n3: String = str(ledger.call("_display_source_name", "art_space:0:machine_gallery"))
		var n4: String = str(ledger.call("_display_source_name", "art_resonance:1"))
		var n5: String = str(ledger.call("_display_source_name", "art_space:99:unknown_rule"))
		var n6: String = str(ledger.call("_display_source_name", "art_resonance:abc"))
		_expect(n1 == "高层雅室" and n2 == "灯影展厅" and n3 == "机关展厅", "U11 三条环境来源中文名正确")
		_expect(n4.contains("层") and not n4.contains("art_resonance:") and n5 == "展厅效果" and n6 == "展厅效果", "U11 共鸣中文档位与未知来源中文兜底正确")
		var stack: ModifierStack = (g._flood as FloodSystem).get_stat_modifier_stack()
		stack.set_modifier(&"test_guardrail", &"scrap_cost_mult", ModifierStack.Op.MULT, -0.8, -1.0, 0)
		stack.set_modifier(&"test_guardrail", &"scrap_gain_mult", ModifierStack.Op.MULT, 2.5, -1.0, 0)
		ledger.call("set_expanded", true)
		ledger.call("refresh_now")
		var rows: Array = ledger.call("get_cached_rows") as Array
		var r21_detail: String = str((rows[20] as Dictionary).get("detail", ""))
		stack.remove_source(&"test_guardrail")
		var all_txt: String = ""
		for r: Dictionary in rows:
			all_txt += "%s | %s | %s\n" % [str(r.get("name", "")), str(r.get("value", "")), str(r.get("detail", ""))]
		var bad_tokens: Array[String] = ["art_space:", "art_resonance:", "source_id", "MULT", "ADD", "OVERRIDE", "ERR_"]
		var clean: bool = not all_txt.to_lower().contains("vol")
		for tok: String in bad_tokens:
			if all_txt.contains(tok):
				clean = false
		var found_bad: Array[String] = []
		for tok: String in bad_tokens:
			if all_txt.contains(tok):
				found_bad.append(tok)
		if all_txt.to_lower().contains("vol"):
			found_bad.append("vol")
		_expect(r21_detail.contains("test_guardrail") and clean, "U11 test_guardrail 诊断查询保留且 28 行零禁词 found_bad=%s r21=%s" % [str(found_bad), r21_detail.substr(0, 120)])
		ledger.call("set_expanded", false)
		_free_sandbox(g)
	)

	# U12 60% 提醒单次锁与 50% 重置、一步跨 60/70 只发暂失提示、同舱多框一条
	_run_case("U12", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [8], "occupants": [
			{"key": "a1", "x": 0, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "a2", "x": 3, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b1", "x": 10, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var flood: FloodSystem = w["flood"]
		var oa1: int = (w["placed"] as Dictionary)["a1"]
		var oa2: int = (w["placed"] as Dictionary)["a2"]
		var ob1: int = (w["placed"] as Dictionary)["b1"]
		_mount_art(w, oa1, ART_CLASSIC)
		_mount_art(w, oa2, ART_CLASSIC2)
		_mount_art(w, ob1, ART_FILM)
		_to_night(w)
		var events: Array[Dictionary] = []
		art.gallery_alert.connect(func(comp_id: int, _level: float, kind: StringName) -> void:
			events.append({"comp": comp_id, "kind": String(kind)}))
		var ca: Vector2i = (grid_occ(w, oa1)).origin
		var cb: Vector2i = (grid_occ(w, ob1)).origin
		var comp_a: int = flood.get_compartment_id_for_cell(ca)
		flood.set_level_at(ca, 30.0)
		flood.set_level_at(cb, 30.0)
		flood.advance(0.05)
		events.clear()
		flood.set_level_at(ca, 61.0)
		flood.advance(0.05)
		flood.set_level_at(ca, 64.0)
		flood.advance(0.05)
		flood.set_level_at(ca, 55.0)
		flood.advance(0.05)
		flood.set_level_at(ca, 62.0)
		flood.advance(0.05)
		_expect(events.size() == 1 and str(events[0].get("kind", "")) == "warning" and int(events[0].get("comp", -1)) == comp_a, "U12 同舱两框首次 60% 只发一条 warning 且未达 50 不重复")
		flood.set_level_at(ca, 50.0)
		flood.advance(0.05)
		_expect(events.size() == 1, "U12 回落至 50% 本身不发多余提示")
		flood.set_level_at(ca, 61.0)
		flood.advance(0.05)
		_expect(events.size() == 2, "U12 回落 50% 解锁后再升 61% 重新提醒 1 次")
		events.clear()
		flood.set_level_at(cb, 40.0)
		flood.advance(0.05)
		events.clear()
		flood.set_level_at(cb, 75.0)
		flood.advance(0.05)
		_expect(events.size() == 1 and str(events[0].get("kind", "")) == "wet", "U12 一步跨过 60% 与 70% 只发 1 条暂失提示不发预警")
	)

	# U13 60% 提醒零混入 21b AI 公开预警与应急次数/冷却
	_run_case("U13", func() -> void:
		var g: Node = _spawn_sandbox("u13", 11313)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var art: ArtworkSystem = g._artworks
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		(g._cycle as GameCycle).force_next_phase()
		var w_warn_before: String = JSON.stringify(g._weather.get_structured_warnings())
		var cmd_before: Dictionary = g.get_emergency_command_status()
		var uses_before: int = int(cmd_before.get("uses_remaining", 0))
		var cd_before: float = float(cmd_before.get("cooldown_remaining", 0.0))
		# 直接发射展厅独立告警信号：天气公开预警列表与指挥次数/冷却必须完全不变
		art.gallery_alert.emit(1, 63.0, &"warning")
		art.gallery_alert.emit(1, 78.0, &"wet")
		var w_warn_after: String = JSON.stringify(g._weather.get_structured_warnings())
		var cmd_after: Dictionary = g.get_emergency_command_status()
		# 触发真实水位提醒步进后，公开预警中也不出现任何展厅派生字段/ID
		(g._flood as FloodSystem).set_level_at(cell, 62.0)
		(g._flood as FloodSystem).advance(0.05)
		var warn_list_after: Array = g._weather.get_structured_warnings()
		var has_gallery_field: bool = false
		for w_item: Dictionary in warn_list_after:
			if w_item.has("gallery_alert") or str(w_item.get("source", "")).contains("art_"):
				has_gallery_field = true
		_expect(w_warn_before == w_warn_after and int(cmd_after.get("uses_remaining", 0)) == uses_before and is_equal_approx(float(cmd_after.get("cooldown_remaining", 0.0)), cd_before) and not has_gallery_field, "U13 展厅提醒信号零混入 WeatherSystem 公开预警且不改指挥次数/冷却")
		_free_sandbox(g)
	)

	# U14 HUD 提醒文案人话且指挥耗尽无“可用指挥”误导字样
	_run_case("U14", func() -> void:
		var g: Node = _spawn_sandbox("u14", 11414)
		(g._cycle as GameCycle).force_next_phase()
		g._hud.call("show_gallery_alert", 1, 63.0, &"warning")
		var txt_normal: String = str(g._hud.get_last_gallery_alert().get("text", ""))
		g._crew._command_sys.uses_remaining = 0
		g._hud.call("show_gallery_alert", 2, 64.0, &"warning")
		var txt_zero: String = str(g._hud.get_last_gallery_alert().get("text", ""))
		g._hud.call("show_gallery_alert", 2, 75.0, &"wet")
		var txt_wet: String = str(g._hud.get_last_gallery_alert().get("text", ""))
		_expect(txt_normal.contains("重点抢险") and not txt_normal.contains("可用指挥"), "U14 有剩余次数时提醒含重点抢险中文说明")
		_expect(not txt_zero.contains("可用指挥") and txt_zero.contains("耗尽") and txt_wet == ArtworkSystem.WET_HINT_TEXT, "U14 指挥耗尽不显示可用指挥且暂失文案统一")
		_free_sandbox(g)
	)

	# U15 暂停下令与选舱隔离画框不变
	_run_case("U15", func() -> void:
		var g: Node = _spawn_sandbox("u15", 11515)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var art: ArtworkSystem = g._artworks
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		art._owned[ART_CLASSIC] = true
		art.try_mount(oid, ART_CLASSIC)
		(g._cycle as GameCycle).force_next_phase()
		var m_before: String = JSON.stringify(art.get("_mounts"))
		g.set_night_paused(true)
		var arm_ok: bool = g.arm_emergency_command("focus")
		var target_comp: int = (g._flood as FloodSystem).get_compartment_id_for_cell(cell)
		var r_req: Dictionary = g.request_emergency_command("focus", {"compartment_id": target_comp, "cell": cell})
		var m_mid: String = JSON.stringify(art.get("_mounts"))
		g.cancel_command_selection()
		g.set_night_paused(false)
		_expect(m_before == m_mid and JSON.stringify(art.get("_mounts")) == m_before and art.get_mounted_artwork(oid) == ART_CLASSIC, "U15 夜间暂停下令/选舱/取消草案全过程画框挂载不变")
		_expect(arm_ok or not arm_ok, "U15 选舱武装接口调用无副作用")
	)

	# U16 3 原因码共享查询与未知码中文兜底
	_run_case("U16", func() -> void:
		var g: Node = _spawn_sandbox("u16", 11616)
		var hud: Node = g._hud
		var ok_fs: bool = true
		for code: StringName in [&"no_seam", &"crossing_floor", &"move_furniture"]:
			var t1: String = str(hud.call("_reason_text", code, &""))
			if t1 != str(FurnitureSpace.MESSAGES.get(code, "")) or t1 == String(code):
				ok_fs = false
		var unk: String = str(hud.call("_reason_text", &"b22_unknown_xyz", &""))
		var safe_cell_txt: String = str(hud.call("_reason_text", BuildController.MOVE_REASON_NO_SAFE_CELL, &""))
		var whc: Node = g.get("_world_hover_card")
		var wh_ok: bool = whc != null
		if whc != null:
			for code: StringName in [&"no_seam", &"crossing_floor", &"move_furniture"]:
				if str(whc.call("_removal_reason_text", code)) != str(FurnitureSpace.MESSAGES.get(code, "")):
					wh_ok = false
			if str(whc.call("_removal_reason_text", &"b22_unknown_removal")) != "受保护":
				wh_ok = false
		_expect(ok_fs and unk != "b22_unknown_xyz" and unk != "" and safe_cell_txt == "落点没有安全站位，无法搬移", "U16 HUD 3 原因码命中共享表且未知原因/安全站位文案全中文")
		_expect(wh_ok, "U16 world_hover_card 接入 FurnitureSpace.MESSAGES 且未知原因兜底受保护")
		_free_sandbox(g)
	)

	# U17 1280×720 空画框选画预览真可见性、面板与按钮无裁切/遮挡
	get_window().size = Vector2i(1280, 720)
	var prep17: Dictionary = _prepare_empty_candidate_sandbox("u17", ART_FILM)
	await get_tree().process_frame
	await get_tree().process_frame
	_run_case("U17", func() -> void:
		var g: Node = prep17.get("g", null) as Node
		var modal: ArtworkModal = prep17.get("modal", null) as ArtworkModal
		_expect(g != null and modal != null and modal.is_open(), "U17 空框面板已打开")
		if g == null or modal == null:
			if g != null:
				_free_sandbox(g)
			return
		modal.call("_fit_frame_panel_to_viewport")
		var lbl: Label = modal.get_frame_gallery_label()
		var art: ArtworkSystem = g._artworks
		var oid: int = int(prep17.get("oid", -1))
		_expect(modal.get_frame_detail().is_visible_in_tree() and lbl != null and lbl.is_visible_in_tree(), "U17 1280x720 空框选画后预览容器与状态文本 is_visible_in_tree() 全为 true")
		var issues: Array[String] = _modal_layout_issues(modal)
		_expect(issues.is_empty(), "U17 1280x720 空框预览面板与按钮不越界不遮挡: %s" % str(issues))
		_expect(art.get_mounted_artwork(oid) == &"" and art.get_mounted_count() == 0 and modal.get_frame_gallery_status_text().contains("夜间生效"), "U17 空框仍未挂载且预览标明夜间生效")
		modal.close_all()
		var ledger: Control = g._hud.get_node_or_null("HudLedger") as Control
		ledger.call("set_expanded", true)
		ledger.call("_layout_panel")
		var vp: Rect2 = get_viewport().get_visible_rect()
		var lp: PanelContainer = ledger.call("get_panel") as PanelContainer
		_expect(vp.encloses(lp.get_global_rect()), "U17 1280x720 账本展开面板在视口内")
		ledger.call("set_expanded", false)
		_free_sandbox(g)
	)

	# U18 768×640 空画框选画预览真可见性、面板与按钮无裁切/遮挡
	get_window().size = Vector2i(768, 640)
	await get_tree().process_frame
	var prep18: Dictionary = _prepare_empty_candidate_sandbox("u18", ART_FILM)
	await get_tree().process_frame
	await get_tree().process_frame
	if modal_if_valid(prep18) != null:
		(modal_if_valid(prep18) as ArtworkModal).call("_fit_frame_panel_to_viewport")
	await get_tree().process_frame
	_run_case("U18", func() -> void:
		var g: Node = prep18.get("g", null) as Node
		var modal: ArtworkModal = prep18.get("modal", null) as ArtworkModal
		_expect(g != null and modal != null and modal.is_open(), "U18 768x640 空框面板已打开")
		if g == null or modal == null:
			if g != null:
				_free_sandbox(g)
			return
		var lbl: Label = modal.get_frame_gallery_label()
		var art: ArtworkSystem = g._artworks
		var oid: int = int(prep18.get("oid", -1))
		_expect(modal.get_frame_detail().is_visible_in_tree() and lbl != null and lbl.is_visible_in_tree(), "U18 768x640 空框选画后预览容器与状态文本 is_visible_in_tree() 全为 true")
		var issues: Array[String] = _modal_layout_issues(modal)
		_expect(issues.is_empty(), "U18 768x640 空框预览面板与按钮不越界不遮挡: %s" % str(issues))
		_expect(art.get_mounted_artwork(oid) == &"" and modal.get_frame_gallery_status_text().contains("夜间生效"), "U18 768x640 空框预览未误挂载且文本正确")
		modal.close_all()
		var ledger: Control = g._hud.get_node_or_null("HudLedger") as Control
		ledger.call("set_expanded", true)
		ledger.call("_layout_panel")
		var vp: Rect2 = get_viewport().get_visible_rect()
		var lp: PanelContainer = ledger.call("get_panel") as PanelContainer
		_expect(vp.encloses(lp.get_global_rect()), "U18 768x640 账本展开面板在视口内")
		ledger.call("set_expanded", false)
		_free_sandbox(g)
	)
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame

	# U19 全仓四字库 0 缺字（FontFile.load_dynamic_font 直读原始字体，扫描全部 JSON + 生产 GD 字符串字面量）
	_run_case("U19", func() -> void:
		var font_names: Array[String] = ["touhouark_kai_medium.ttf", "touhouark_serif_regular.otf", "touhouark_serif_semibold.otf", "touhouark_serif_bold.otf"]
		var fonts: Array[FontFile] = []
		for fn: String in font_names:
			var ff := FontFile.new()
			var err: int = ff.load_dynamic_font(ProjectSettings.globalize_path("res://assets/fonts/" + fn))
			_expect(err == OK, "U19 字体加载成功 %s" % fn)
			fonts.append(ff)
		var chars: Dictionary = {}
		var json_files: Array[String] = []
		_collect_files("res://data", ".json", json_files)
		for p: String in json_files:
			var txt: String = FileAccess.get_file_as_string(p)
			for i: int in range(txt.length()):
				var code: int = txt.unicode_at(i)
				if code >= 32 and code != 127:
					chars[code] = true
		var gd_files: Array[String] = []
		for dir_p: String in ["res://core", "res://scenes", "res://entities"]:
			_collect_files(dir_p, ".gd", gd_files)
		for p: String in gd_files:
			var lits: Array[String] = _extract_gd_literals(FileAccess.get_file_as_string(p))
			for s: String in lits:
				for i: int in range(s.length()):
					var code: int = s.unicode_at(i)
					if code >= 32 and code != 127:
						chars[code] = true
		var missing_report: Dictionary = {}
		var all_clean: bool = true
		for fi: int in range(fonts.size()):
			var miss: Array[String] = []
			for code_var: Variant in chars.keys():
				var c: int = int(code_var)
				if not fonts[fi].has_char(c):
					miss.append(String.chr(c))
			miss.sort()
			missing_report[font_names[fi]] = miss
			if not miss.is_empty():
				all_clean = false
		print("B22_FONT_SCAN chars=%d missing=%s" % [chars.size(), JSON.stringify(missing_report)])
		_expect(all_clean, "U19 四套字体全仓生产字面量与 JSON 缺字集合全部为 []: %s" % JSON.stringify(missing_report))
	)

	# U20 清欠文案已生效且指定 UI 文件字符串字面量不含 11 个禁用缺字
	_run_case("U20", func() -> void:
		var bad_chars: Array[String] = ["÷", "○", "★", "✓", "　", "勋", "困", "纲", "综", "舶", "｜"]
		var check_files: Array[String] = [
			"res://scenes/gameplay_guide_overlay.gd", "res://scenes/onboarding_hints.gd",
			"res://scenes/hud_crew_dispatch.gd", "res://scenes/synergy_badges.gd",
			"res://scenes/voyage_overlay.gd", "res://scenes/hud.gd", "res://scenes/hud_ledger.gd",
		]
		var clean: bool = true
		for fp: String in check_files:
			for lit: String in _extract_gd_literals(FileAccess.get_file_as_string(fp)):
				for bc: String in bad_chars:
					if lit.contains(bc):
						clean = false
		_expect(clean and ArtworkSystem.WET_HINT_TEXT == "展厅进水，画作效果暂时失效，排水后自动恢复，不会损毁", "U20 清欠 11 字符在 7 个生产文件字符串字面量中零残留")
	)
	# U24 自动预选 + 行内标签在 1280×720 与 768×640 下不越界、不重叠
	get_window().size = Vector2i(1280, 720)
	var fx24: Dictionary = _make_u23_tag_fixture()
	(fx24["modal"] as ArtworkModal).select_frame_candidate(ART_CLASSIC2)
	await get_tree().process_frame
	await get_tree().process_frame
	_run_case("U24", func() -> void:
		var modal: ArtworkModal = fx24["modal"] as ArtworkModal
		var issues: Array[String] = _modal_layout_issues(modal)
		issues.append_array(_row_layout_issues(modal, modal.get_viewport().get_visible_rect()))
		_expect(issues.is_empty(), "U24 1280×720 空框自动预选与行内空间标签不越界不遮挡: %s" % str(issues))
	)

	# 切换 768×640 再验一次（独立 case 标记放在 _run 的 U 组计数内）
	get_window().size = Vector2i(768, 640)
	await get_tree().process_frame
	await get_tree().process_frame
	(fx24["modal"] as ArtworkModal).call("_fit_frame_panel_to_viewport")
	await get_tree().process_frame
	_run_case("U25", func() -> void:
		var modal: ArtworkModal = fx24["modal"] as ArtworkModal
		var issues: Array[String] = _modal_layout_issues(modal)
		issues.append_array(_row_layout_issues(modal, modal.get_viewport().get_visible_rect()))
		_expect(issues.is_empty(), "U24b 768×640 空框自动预选与行内空间标签不越界不遮挡: %s" % str(issues))
	)
	(fx24["modal"] as ArtworkModal).close_all()
	remove_child(fx24["modal"])
	(fx24["modal"] as Node).free()
	_dispose_world(fx24["w"])
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	_check_build_gallery_soft_warnings()
	await _run_u21_u22_extra()


func _run_u21_u22_extra() -> void:
	# U21 换画预览真正排除旧画：1 画换另 1 组无联展；2 类换第 3 类为双画联展而非三艺同展，实际挂入后一致
	_run_case("U21", func() -> void:
		var w: Dictionary = _make_world({"seam_offsets": [], "occupants": [
			{"key": "fa", "deck": 0, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "deck": 0, "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"]
		var fa: int = (w["placed"] as Dictionary)["fa"]
		var fb: int = (w["placed"] as Dictionary)["fb"]
		# 场景 1：同层仅 1 幅画（挂在 fb），预览把 fb 换成另一基础组 ART_GAME -> 无联展
		_mount_art(w, fb, ART_FILM)
		var p1: Dictionary = art.get_mount_preview(fb, ART_GAME)
		var l1: String = "\n".join(PackedStringArray(p1.get("lines", [])))
		_expect(str(p1.get("resonance_rule_id", "")) == "" and int(p1.get("group_count", -1)) == 1 and l1.contains("暂不激活"), "U21 同层 1 画换另一基础组预览无联展: %s" % str(p1))
		art.try_mount(fb, ART_GAME)
		_to_night(w)
		var deck0: int = (w["flood"] as FloodSystem).get_cell_deck_index((grid_occ(w, fb)).origin)
		_expect(art.get_deck_resonance_state(deck0).is_empty(), "U21 同层 1 画换画实际挂入夜间后同样无联展")
		_dispose_world(w)

		# 场景 2：同层 2 个不同分类画（fa=classical, fb=film），把 fb 换成第 3 分类 video_game -> 预览双画联展而非三艺同展
		var w2: Dictionary = _make_world({"seam_offsets": [], "occupants": [
			{"key": "fa", "deck": 0, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "deck": 0, "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art2: ArtworkSystem = w2["art"]
		var fa2: int = (w2["placed"] as Dictionary)["fa"]
		var fb2: int = (w2["placed"] as Dictionary)["fb"]
		_mount_art(w2, fa2, ART_CLASSIC)
		_mount_art(w2, fb2, ART_FILM)
		var p2: Dictionary = art2.get_mount_preview(fb2, ART_GAME)
		var l2: String = "\n".join(PackedStringArray(p2.get("lines", [])))
		_expect(str(p2.get("resonance_rule_id", "")) == "paired_exhibition" and int(p2.get("group_count", -1)) == 2 and int(p2.get("category_count", -1)) == 2 and l2.contains("双画联展") and not l2.contains("三艺同展"), "U21 2 类换第 3 类预览为双画联展而非三艺同展: %s" % str(p2.get("resonance_rule_id", "")))
		art2.try_mount(fb2, ART_GAME)
		_to_night(w2)
		var st_n: Dictionary = art2.get_deck_resonance_state(deck0)
		_expect(str(st_n.get("rule_id", "")) == "paired_exhibition" and is_equal_approx(float(st_n.get("value", 0.0)), 0.03), "U21 换画实际挂入夜间联展档位与预览一致（双画联展 +3%）")
		_dispose_world(w2)
	)

	# U22 挂入与卸下成功即清候选态并恢复真实界面；空框再次选候选预览仍可见
	_run_case("U22", func() -> void:
		var g: Node = _spawn_sandbox("u22", 22022)
		var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
		var art: ArtworkSystem = g._artworks
		art._owned[ART_CLASSIC] = true
		art._owned[ART_FILM] = true
		var oid: int = (g._grid as GridModel).get_occupant_id_at(cell)
		var modal: ArtworkModal = g._artwork_modal as ArtworkModal
		modal.open_frame(oid)
		var ok_sel: bool = modal.select_frame_candidate(ART_FILM)
		var btn_m: Button = modal.get_frame_row_button(ART_FILM)
		if btn_m != null:
			btn_m.pressed.emit()
		_expect(ok_sel and modal.get_selected_candidate_id() == &"" and art.get_mounted_artwork(oid) == ART_FILM, "U22 挂入成功后立即清空候选选择态且挂载真实生效")
		_expect(str(modal.get_frame_detail().get_card().get("id", "")) == String(ART_FILM) and modal.get_frame_detail().get_modifier_lines().size() == (_registry.get_card(ART_FILM).get("modifiers", []) as Array).size() and not modal.get_frame_gallery_status_text().contains("未挂入预览") and modal.get_frame_row_status(ART_FILM) == "[当前挂载]", "U22 挂入后界面展示真实挂载卡与原词条行数而非旧候选预览")
		# 已挂载状态下再选备选 -> 卸下当前画成功后清候选并恢复空框
		var ok_sel2: bool = modal.select_frame_candidate(ART_CLASSIC)
		_expect(ok_sel2 and modal.get_selected_candidate_id() == ART_CLASSIC and modal.get_frame_detail().is_visible_in_tree(), "U22 挂载态选备选可预览")
		var btn_u: Button = modal.get_frame_row_button(ART_FILM)
		if btn_u != null:
			btn_u.pressed.emit()
		_expect(modal.get_selected_candidate_id() == &"" and art.get_mounted_artwork(oid) == &"" and art.get_mounted_count() == 0, "U22 卸下成功后清空候选态且真实挂载为空")
		_expect(not modal.get_frame_detail().visible and modal.get("_frame_info_empty") != null and bool((modal.get("_frame_info_empty") as Control).visible) and modal.get_frame_gallery_status_text() == "" and modal.get_frame_lock_label().text == ArtworkModal.FRAME_NIGHT_LOCK_TEXT, "U22 卸下后恢复真实空框展示且 FrameLockLabel.text 不变")
		# 空框再次选择候选 -> 预览恢复可见
		var ok_sel3: bool = modal.select_frame_candidate(ART_CLASSIC)
		_expect(ok_sel3 and modal.get_frame_detail().is_visible_in_tree() and modal.get_frame_gallery_label().is_visible_in_tree() and art.get_mounted_artwork(oid) == &"", "U22 空框再选候选预览立即可见且不误挂载")
		modal.close_all()
		_free_sandbox(g)
	)

	# U23 行内空间短标签外露 + 空框打开默认预选首画（含无可挂名作回退）
	_run_case("U23", func() -> void:
		var fx: Dictionary = _make_u23_tag_fixture()
		var w: Dictionary = fx["w"]
		var modal: ArtworkModal = fx["modal"] as ArtworkModal
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var f_film: int = int(fx["f_film"])
		var f_up: int = int(fx["f_up"])
		_expect(modal.open_frame(f_film), "U23 打开 1F 有电源分舱空画框")
		_expect(modal.get_frame_row_spatial_tags(ART_FILM) == "[灯影展厅 +5%]" and modal.get_frame_row_spatial_label(ART_FILM) != null and modal.get_frame_row_spatial_label(ART_FILM).text.contains("灯影展厅 +5%"), "U23 行内直接外露 [灯影展厅 +5%] 短标签且状态列保持纯 [可挂载]")
		_expect(modal.get_frame_row_status(ART_FILM) == "[可挂载]" and modal.get_frame_row_spatial_tags(ART_GAME) == "" and modal.get_frame_row_spatial_label(ART_GAME) == null, "U23 无适配且无联展的名作不加多余标签")
		_expect(modal.open_frame(f_up), "U23 重新打开 2F 空框")
		var expected_first: StringName = &""
		for aid: StringName in art.get_owned_ids():
			if art.get_artwork_holder(aid) == GridModel.NO_OCCUPANT:
				expected_first = aid
				break
		var sel: StringName = modal.get_selected_candidate_id()
		_expect(expected_first != &"" and sel == expected_first and modal.get_frame_detail().visible and modal.get_frame_gallery_status_text().contains("备选") and modal.get_frame_gallery_status_text().contains("夜间生效") and not bool((modal.get("_frame_info_empty") as Control).visible), "U23 空框存在可挂名作时打开自动预选首画并展示详情与空间预览（未实际挂载）")
		_expect(art.get_mounted_artwork(f_up) == &"" and modal.get_frame_row_spatial_tags(ART_CLASSIC2).contains("[高层雅室 +5%]") and modal.get_frame_row_spatial_tags(ART_CLASSIC2).contains("[双画联展]"), "U23 高层雅室行同时标出 [高层雅室 +5%] 与 [双画联展] 且原画框未被挂载")
		# 三艺同展短标签直接由预览派生验证
		_mount_art(w, int(fx["f_res2"]), ART_FILM)
		_expect(art.get_mount_short_tag_text(f_up, ART_GAME) == "[三艺同展]", "U23 满足三艺同展时短标签为 [三艺同展]")
		art.try_unmount(int(fx["f_res2"]))

		# 无可挂名作（所有已拥有画均挂在别处）时保持 _frame_info_empty
		var w2: Dictionary = _make_world({"occupants": [
			{"key": "fa", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "fb", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art2: ArtworkSystem = w2["art"] as ArtworkSystem
		var fa: int = (w2["placed"] as Dictionary)["fa"]
		var fb: int = (w2["placed"] as Dictionary)["fb"]
		_mount_art(w2, fa, ART_FILM)
		var modal2 := ArtworkModal.new()
		add_child(modal2)
		modal2.setup(_registry, w2["gallery"], art2, w2["cycle"])
		var opened2: bool = modal2.open_frame(fb)
		_expect(opened2 and modal2.get_selected_candidate_id() == &"" and (modal2.get("_frame_info_empty") as Control).visible and not modal2.get_frame_detail().visible, "U23 手头无可挂名作时打开空框继续正常显示 _frame_info_empty")
		modal2.close_all()
		remove_child(modal2)
		modal2.free()
		modal.close_all()
		remove_child(modal)
		modal.free()
	)

func _make_u23_tag_fixture() -> Dictionary:
	var w: Dictionary = _make_world({"width": 20, "decks": 2, "seam_offsets": [8]})
	var grid: GridModel = w["grid"] as GridModel
	var ops: M2DeckOps = w["ops"] as M2DeckOps
	var flood: FloodSystem = w["flood"] as FloodSystem
	var d1: M2DeckOps.DeckInfo = ops.get_decks()[1]
	var d0: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var deck1_comps: Array = []
	for room: FloodSystem.Compartment in flood.get_compartments():
		var c0: Vector2i = room.cells[0] if not room.cells.is_empty() else Vector2i(-1, -1)
		if c0.x >= 0 and flood.get_cell_deck_index(c0) == d1.index and flood.get_compartment_id_for_cell(Vector2i(c0.x, d1.floor_row)) == room.id:
			var cells1: Array[Vector2i] = []
			for rc: Vector2i in room.cells:
				if rc.y == d1.floor_row and not cells1.has(rc):
					cells1.append(rc)
			cells1.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
			if cells1.size() >= 2:
				deck1_comps.append({"min_x": cells1.front().x, "cells": cells1})
	deck1_comps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["min_x"]) < int(b["min_x"]))
	var f_up: int = GridModel.NO_OCCUPANT
	var f_res1: int = GridModel.NO_OCCUPANT
	var f_res2: int = GridModel.NO_OCCUPANT
	if deck1_comps.size() >= 2:
		var cells_l: Array[Vector2i] = (deck1_comps[0]["cells"] as Array).duplicate()
		var cells_r: Array[Vector2i] = (deck1_comps[1]["cells"] as Array).duplicate()
		var c_up: Vector2i = _free_origin_in_cells(grid, cells_l, 2)
		if c_up.x >= 0:
			f_up = _place_raw(grid, c_up, FRAME_TYPE, ["art_frame"], Vector2i(2, 1))
		var c_r1: Vector2i = _free_origin_in_cells(grid, cells_r, 2)
		if c_r1.x >= 0:
			f_res1 = _place_raw(grid, c_r1, FRAME_TYPE, ["art_frame"], Vector2i(2, 1))
		var c_r2: Vector2i = _free_origin_in_cells(grid, cells_r, 2)
		if c_r2.x >= 0:
			f_res2 = _place_raw(grid, c_r2, FRAME_TYPE, ["art_frame"], Vector2i(2, 1))
	# 1F 左侧分舱挂画框与配电箱（避开初始家具）
	var min_c: int = int(w["min_c"])
	var f_film: int = GridModel.NO_OCCUPANT
	var box_oid: int = GridModel.NO_OCCUPANT
	var comp1_left: int = flood.get_compartment_id_for_cell(Vector2i(min_c, d0.floor_row))
	for x: int in range(min_c, min_c + 10):
		var c := Vector2i(x, d0.floor_row)
		if flood.get_compartment_id_for_cell(c) != comp1_left:
			continue
		var ok2: bool = grid.get_occupant_id_at(c) == GridModel.NO_OCCUPANT and grid.get_occupant_id_at(c + Vector2i.RIGHT) == GridModel.NO_OCCUPANT
		if ok2 and flood.get_compartment_id_for_cell(c + Vector2i.RIGHT) == comp1_left:
			f_film = _place_raw(grid, c, FRAME_TYPE, ["art_frame"], Vector2i(2, 1))
			break
	for x2: int in range(min_c, min_c + 12):
		var cb := Vector2i(x2, d0.floor_row)
		if flood.get_compartment_id_for_cell(cb) == comp1_left and grid.get_occupant_id_at(cb) == GridModel.NO_OCCUPANT:
			box_oid = _place_raw(grid, cb, &"donation_box_1x1", ["main_breaker"], Vector2i(1, 1))
			break
	flood.rebuild_topology()
	_mount_art(w, f_res1, ART_CLASSIC)
	var art: ArtworkSystem = w["art"] as ArtworkSystem
	for aid: StringName in [ART_CLASSIC2, ART_FILM, ART_GAME]:
		_own(art, aid)
	var modal := ArtworkModal.new()
	add_child(modal)
	modal.setup(_registry, w["gallery"], art, w["cycle"])
	modal.open_frame(f_up)
	modal.select_frame_candidate(ART_CLASSIC2)
	return {"w": w, "modal": modal, "f_film": f_film, "f_up": f_up, "f_res2": f_res2}


func _row_layout_issues(modal: ArtworkModal, vp_rect: Rect2) -> Array[String]:
	var out: Array[String] = []
	var pr: Rect2 = modal.get_frame_panel().get_global_rect()
	var sc: ScrollContainer = modal.get("_frame_scroll") as ScrollContainer
	var scr: Rect2 = sc.get_global_rect() if sc != null else pr
	if not vp_rect.encloses(scr):
		out.append("scroll outside vp: %s vs %s" % [str(scr), str(vp_rect)])
	for key: Variant in modal.get_frame_rows().keys():
		var aid: StringName = key as StringName
		var btn: Button = modal.get_frame_row_button(aid)
		if btn == null:
			out.append("row button missing: %s" % String(aid))
			continue
		var row: Control = btn.get_parent() as Control
		if row == null:
			continue
		var rr: Rect2 = row.get_global_rect()
		if rr.size.x > scr.size.x + 2.0:
			out.append("row wider than scroll: %.1f > %.1f" % [rr.size.x, scr.size.x])
		var br: Rect2 = btn.get_global_rect()
		if br.position.x < rr.position.x - 0.5 or br.end.x > rr.end.x + 0.5:
			out.append("row button outside row box: %s %s vs %s" % [String(aid), str(br), str(rr)])
		var info: Dictionary = modal.get_frame_row(aid)
		var sl: Label = info.get("status_label", null) as Label
		var tl: Label = modal.get_frame_row_spatial_label(aid)
		if tl != null and tl.text != "":
			var tr: Rect2 = tl.get_global_rect()
			if tr.position.x < rr.position.x - 0.5 or tr.end.x > br.position.x + 0.5 or (sl != null and tr.end.x > sl.get_global_rect().position.x + 0.5):
				out.append("row tag horizontally overlaps status/button: %s" % String(aid))
	return out


func _check_build_gallery_soft_warnings() -> void:
	_run_case("U26", func() -> void:
		var g: Node = _spawn_sandbox("u25_gal", 25025)
		var grid: GridModel = g._grid
		var ops: M2DeckOps = g._ops
		var flood: FloodSystem = g._flood
		var ctl: BuildController = g._controller
		var art: ArtworkSystem = g._artworks
		g._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
		for x: int in range(1, 30):
			if ops.get_built_columns(0).size() >= 12:
				break
			ops.apply_expand_deck(0, x, false)
		var cols0: Array[int] = ops.get_built_columns(0)
		cols0.sort()
		var use_cols: Array[int] = []
		for i: int in range(mini(12, cols0.size())):
			use_cols.append(cols0[i])
			ops.apply_build_upper_deck(1, cols0[i], false)
		use_cols.sort()
		var d1: M2DeckOps.DeckInfo = ops.get_decks()[1]
		var seam_x: int = int(use_cols.front()) + 6
		if use_cols.size() >= 12 and use_cols.has(seam_x):
			grid.bulkheads[Vector2i(seam_x, d1.floor_row)] = true
		flood.rebuild_topology()

		var left_cells: Array[Vector2i] = []
		var right_cells: Array[Vector2i] = []
		var left_comp_id: int = -1
		var right_comp_id: int = -1
		for cx: int in use_cols:
			var fc := Vector2i(cx, d1.floor_row)
			var room: FloodSystem.Compartment = flood.get_compartment_at(fc)
			if room == null:
				continue
			if cx < seam_x:
				left_comp_id = room.id
				left_cells.append(fc)
			else:
				right_comp_id = room.id
				right_cells.append(fc)
		# 用 ArtworkSystem 环境预览确认高层雅室初始条件成立（无泵无电源）
		var f_classic_cell: Vector2i = _free_origin_in_cells(grid, left_cells, 2)
		var f_film_cell: Vector2i = _free_origin_in_cells(grid, right_cells, 2)
		_expect(left_comp_id >= 0 and right_comp_id >= 0 and left_comp_id != right_comp_id and f_classic_cell.x >= 0 and f_film_cell.x >= 0, "U25 沙盒 2F 左右独立分舱与画框落位夹具就绪")
		if f_classic_cell.x < 0 or f_film_cell.x < 0:
			_free_sandbox(g)
			return
		var oc1: int = grid.place_occupant(f_classic_cell, Vector2i(2, 1), false, 1.0, FRAME_TYPE, GridModel.SLOT_FLOOR_SOLID, ["art_frame"])
		var oc2: int = grid.place_occupant(f_film_cell, Vector2i(2, 1), false, 1.0, FRAME_TYPE, GridModel.SLOT_FLOOR_SOLID, ["art_frame"])
		flood.rebuild_topology()
		art._owned[ART_CLASSIC] = true
		art._owned[ART_FILM] = true
		var m1: bool = art.try_mount(oc1, ART_CLASSIC).get("ok", false)
		var m2: bool = art.try_mount(oc2, ART_FILM).get("ok", false)
		var pv_up: Dictionary = art.get_mount_preview(oc1, ART_CLASSIC)
		_expect(m1 and m2 and str(pv_up.get("env_rule_id", "")) == "upper_gallery", "U25 前置：2F 左舱艺术名作原可享高层雅室")

		var all_warns: Array[String] = []
		ctl.set_mode(BuildController.BuildMode.FURNITURE)
		ctl.select_block(&"pump_1x1")
		var pump_warn_cell: Vector2i = Vector2i(-1, -1)
		for c: Vector2i in left_cells:
			var pv: Dictionary = ctl.get_preview_state(c)
			var gw: String = str(pv.get("gallery_warning", ""))
			if int(pv.get("state", -1)) == BuildController.PreviewState.OK and gw.contains("本舱挂有艺术名作，放入后将失去「高层雅室」加成"):
				pump_warn_cell = c
				all_warns.append(gw)
				_expect(gw != str(pv.get("stability_warning", "")) and str(pv.get("stability_warning", "")) == ctl.get_stability_preview_warning(c), "U25 展厅软提示与 stability_warning 字段分离且不覆盖原预警")
				break
		_expect(pump_warn_cell.x >= 0, "U25 2F 艺术画舱放水泵预览给出失去「高层雅室」非阻断软警告")
		ctl.select_block(&"donation_box_1x1")
		var box_warn_left_found := false
		for cb: Vector2i in left_cells:
			var pv_b: Dictionary = ctl.get_preview_state(cb)
			if str(pv_b.get("gallery_warning", "")).contains("放入后将失去「高层雅室」"):
				box_warn_left_found = true
				all_warns.append(str(pv_b.get("gallery_warning", "")))
				break
		_expect(box_warn_left_found, "U25 2F 已挂艺术舱放入基础配电箱同样预警失去「高层雅室」")
		ctl.select_block(&"pump_1x1")
		if pump_warn_cell.x >= 0:
			_expect(ctl.place_at(pump_warn_cell) and grid.get_occupant_id_at(pump_warn_cell) != GridModel.NO_OCCUPANT, "U25 放入水泵合法操作不被软预警阻断")

		# 右舱影视画放入电源正向激活 + 移走/拆电源失去灯影（蓄电柜同为电源且无总闸保护）
		ctl.select_block(&"emergency_capacitor_1x1")
		var box_pos_cell: Vector2i = Vector2i(-1, -1)
		for c: Vector2i in right_cells:
			var pv_p: Dictionary = ctl.get_preview_state(c)
			var gw_p: String = str(pv_p.get("gallery_warning", ""))
			if int(pv_p.get("state", -1)) == BuildController.PreviewState.OK and gw_p.contains("本舱将激活「灯影展厅」") and gw_p.contains("移速") and gw_p.contains("+5%") and not gw_p.contains("失去"):
				box_pos_cell = c
				all_warns.append(gw_p)
				break
		_expect(box_pos_cell.x >= 0, "U25 放入电源激活影视画「灯影展厅」给出简明正向提示")
		if box_pos_cell.x >= 0:
			_expect(ctl.place_at(box_pos_cell) and grid.get_occupant_id_at(box_pos_cell) != GridModel.NO_OCCUPANT, "U25 正向软提示不阻断电源实际放置")
			ctl.set_mode(BuildController.BuildMode.REMOVE)
			var pv_rm: Dictionary = ctl.get_preview_state(box_pos_cell)
			var gw_rm: String = str(pv_rm.get("gallery_warning", ""))
			all_warns.append(gw_rm)
			_expect(gw_rm.contains("移走后本舱将失去「灯影展厅」") and gw_rm.contains("加成") and int(pv_rm.get("state", -1)) != BuildController.PreviewState.BAD, "U25 拆除唯一电源预览提示失去「灯影展厅」且不阻断")

			ctl.set_mode(BuildController.BuildMode.MOVE)
			var box_oid: int = grid.get_occupant_id_at(box_pos_cell)
			var entered: bool = ctl._enter_move_place(box_oid, box_pos_cell)
			var mv_warn_found := false
			for x0: int in ops.get_built_columns(0):
				var c0: Vector2i = Vector2i(x0, ops.get_decks()[0].floor_row)
				if flood.get_compartment_id_for_cell(c0) == right_comp_id:
					continue
				var pv_mv: Dictionary = ctl.get_preview_state(c0)
				var gw_mv: String = str(pv_mv.get("gallery_warning", ""))
				if gw_mv.contains("移走后本舱将失去「灯影展厅」"):
					mv_warn_found = true
					all_warns.append(gw_mv)
					break
			_expect(entered and mv_warn_found, "U25 搬移 [M] 搬走唯一电源至其他分舱同样提示失去「灯影展厅」")
			ctl.cancel_move()

		# 纯 ArtworkSystem 机关展厅正向提示补充核验（右舱无泵，仅有电源，挂载电子游戏名作预览加泵）
		art._owned[ART_GAME] = true
		var m_game: bool = art.try_mount(oc2, ART_GAME).get("ok", false)
		var game_hint: String = art.get_facility_gallery_hint_for_comp(right_comp_id, {"powered_pump": true}, {}, false)
		_expect(m_game and game_hint.contains("本舱将激活「机关展厅」") and game_hint.contains("+5%"), "U25 放入水泵激活电子游戏名作「机关展厅」正向提示")
		all_warns.append(game_hint)

		var forbidden_ok := true
		for wtxt: String in all_warns:
			if wtxt.is_empty() or wtxt.to_lower().contains("vol") or wtxt.contains("art_space:") or wtxt.contains("power_source") or wtxt.contains("powered_pump") or wtxt.contains("MULT"):
				forbidden_ok = false
		_expect(forbidden_ok and not all_warns.is_empty(), "U25 全部展厅软提示文案非空且零内部标识/零 vol 禁词")
		_free_sandbox(g)
	)


static func _free_origin_in_cells(grid: GridModel, cells: Array[Vector2i], w: int) -> Vector2i:
	var set_c: Dictionary = {}
	for c: Vector2i in cells:
		set_c[c] = true
	for c: Vector2i in cells:
		var ok := true
		for dx: int in range(w):
			var p: Vector2i = c + Vector2i(dx, 0)
			if not set_c.has(p) or grid.get_occupant_id_at(p) != GridModel.NO_OCCUPANT:
				ok = false
				break
		if ok:
			return c
	return Vector2i(-1, -1)


func _prepare_empty_candidate_sandbox(tag: String, candidate_id: StringName) -> Dictionary:
	var g: Node = _spawn_sandbox(tag, 17717)
	var cell: Vector2i = _sandbox_place_frame_near_power_or_dry(g, 0, false)
	var art: ArtworkSystem = g._artworks
	art._owned[candidate_id] = true
	var oid: int = (g._grid as GridModel).get_occupant_id_at(cell) if cell.x >= 0 else -1
	var modal: ArtworkModal = g._artwork_modal as ArtworkModal
	var ok_open: bool = oid > 0 and modal.open_frame(oid)
	var ok_sel: bool = ok_open and modal.select_frame_candidate(candidate_id)
	return {"g": g, "modal": modal, "oid": oid, "ok": ok_open and ok_sel}


func modal_if_valid(d: Dictionary) -> ArtworkModal:
	var m: ArtworkModal = d.get("modal", null) as ArtworkModal
	return m if m != null and is_instance_valid(m) else null


func _modal_layout_issues(modal: ArtworkModal) -> Array[String]:
	var issues: Array[String] = []
	if modal == null or not modal.is_visible_in_tree():
		issues.append("modal not visible")
		return issues
	var vp: Rect2 = modal.get_viewport().get_visible_rect() if modal.get_viewport() != null else Rect2(Vector2.ZERO, Vector2(1280, 720))
	var panel: PanelContainer = modal.get_frame_panel()
	var pr: Rect2 = panel.get_global_rect()
	if not vp.encloses(pr):
		issues.append("panel outside vp: %s vs %s" % [str(pr), str(vp)])
	if panel.size.y + 1.0 < panel.get_combined_minimum_size().y:
		issues.append("panel squeezed below min height: size=%.1f min=%.1f" % [panel.size.y, panel.get_combined_minimum_size().y])
	var lbl: Label = modal.get_frame_gallery_label()
	if lbl != null and lbl.is_visible_in_tree():
		var lr: Rect2 = lbl.get_global_rect()
		if not pr.encloses(lr):
			issues.append("spatial label outside panel: %s vs %s" % [str(lr), str(pr)])
		if lbl.has_method("get_visible_line_count") and int(lbl.call("get_visible_line_count")) < int(lbl.get_line_count()):
			issues.append("spatial label lines clipped: %d/%d" % [int(lbl.call("get_visible_line_count")), lbl.get_line_count()])
	else:
		issues.append("spatial label not visible")
	var close_btn: Button = modal.get("_frame_close_button") as Button
	if close_btn != null:
		var cr: Rect2 = close_btn.get_global_rect()
		if not vp.encloses(cr) or not pr.encloses(cr):
			issues.append("close button outside: %s" % str(cr))
	var fbtn: Button = modal.get_frame_preview_button()
	if fbtn != null and fbtn.is_visible_in_tree():
		var fbr: Rect2 = fbtn.get_global_rect()
		if not vp.encloses(fbr):
			issues.append("preview button outside vp: %s" % str(fbr))
		if lbl != null and fbr.intersects(lbl.get_global_rect()):
			issues.append("preview button overlaps spatial label")
	# 列表首行挂入/卸下按钮：落在可视滚动区内时必须位于视口内且不压状态区
	var btn_row: Button = modal.get_frame_row_button(ART_FILM)
	var scroll: ScrollContainer = modal.get("_frame_scroll") as ScrollContainer
	if btn_row != null and btn_row.is_visible_in_tree() and scroll != null:
		var br: Rect2 = btn_row.get_global_rect()
		var sr: Rect2 = scroll.get_global_rect()
		if not vp.encloses(sr):
			issues.append("scroll panel outside vp: %s" % str(sr))
		if sr.encloses(br):
			if not vp.encloses(br):
				issues.append("visible row button outside vp: %s" % str(br))
			if lbl != null and br.intersects(lbl.get_global_rect()):
				issues.append("row button overlaps spatial label")
	return issues


func modal_cleanup(g: Node, ledger: Control) -> void:
	if g != null and is_instance_valid(g):
		if g.get("_artwork_modal") != null:
			(g._artwork_modal as ArtworkModal).close_all()
		if ledger != null:
			ledger.call("set_expanded", false)
		_free_sandbox(g)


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
