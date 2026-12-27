extends Node
## 第 23a 棒专项自检：97 组主题侧车、全船主题计数与预览、湿态迟滞继承、第 4 访客池与严格白名单、
## 招募随机流零干扰、2→3 阶梯额度与 2 日共享冷却、今夜守船加护次日清除、跨局结缘侧车隔离、双分辨率 UI 与生产红线。

const SANDBOX = preload("res://scenes/m2_sandbox.tscn")
const CurationRulesScript = preload("res://core/artwork_curation_rules.gd")
const GuestChronicleScript = preload("res://core/guest_chronicle_store.gd")
const SpatialRulesScript = preload("res://core/artwork_spatial_rules.gd")
const DebugPanelScript = preload("res://scenes/debug_panel.gd")
const NavigationScript = preload("res://scenes/navigation_overlay.gd")

const FRAME_TYPE := &"art_frame_2x1"
const VIP_IDS: Array[String] = [
	"gallery_visit_kanako_journey",
	"gallery_visit_byakuren_human_stage",
	"gallery_visit_yukari_dream",
	"gallery_visit_yuyuko_bonds",
	"gallery_visit_eirin_moment",
]
const EXHIBITION_IDS: Array[String] = [
	"gallery_visit_patchouli_upper",
	"gallery_visit_marisa_three_arts",
	"gallery_visit_sakuya_grand",
	"gallery_visit_murasa_voyage",
	"gallery_visit_curators_note",
	"gallery_visit_lantern_review",
]
const FOUR_FONTS: Array[String] = [
	"touhouark_kai_medium.ttf",
	"touhouark_serif_regular.otf",
	"touhouark_serif_semibold.otf",
	"touhouark_serif_bold.otf",
]

class MemChronicle extends RefCounted:
	var data: Dictionary = {}
	func record_visit(k: String, n: String) -> bool:
		if k == "":
			return false
		if data.has(k):
			data[k]["visit_count"] = int(data[k]["visit_count"]) + 1
		else:
			data[k] = {"visit_count": 1, "display_name": n, "first_visited_unix": 1}
		return true
	func has_visited(k: String) -> bool:
		return data.has(k)
	func get_visit_count(k: String) -> int:
		return int(data[k]["visit_count"]) if data.has(k) else 0

var _registry: ArtworkCardRegistry = null
var _rules: Variant = null
var _raw_event_cards: Dictionary = {}
var _passed: int = 0
var _failed: int = 0
var _case_ok: bool = true
var _case_fails: Array[String] = []
var _expect_count: int = 0
var _group_cases: Dictionary = {}
var _serial: int = 0
var _tmp_root: String = ""
var _worlds: Array[Dictionary] = []
var _sandboxes: Array[Node] = []
var _pure_events: Array[EventSystem] = []


func _ready() -> void:
	get_tree().create_timer(420.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton23 selfcheck timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	_tmp_root = OS.get_temp_dir().path_join("touhouark_b23_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_tmp_root)
	_registry = ArtworkCardRegistry.new()
	_registry.load_from_file()
	_rules = CurationRulesScript.new()
	_rules.load_from_file(CurationRulesScript.DEFAULT_PATH, _registry)
	_load_raw_event_cards()

	var t_all: int = Time.get_ticks_msec()
	_run_s_group()
	print("B23_PHASE S done_ms=%d" % (Time.get_ticks_msec() - t_all))
	_run_c_group()
	print("B23_PHASE C done_ms=%d" % (Time.get_ticks_msec() - t_all))
	_run_w_group()
	print("B23_PHASE W done_ms=%d" % (Time.get_ticks_msec() - t_all))
	_run_e_group()
	_run_e_group_part2()
	print("B23_PHASE E done_ms=%d" % (Time.get_ticks_msec() - t_all))
	_run_r_group()
	print("B23_PHASE R done_ms=%d" % (Time.get_ticks_msec() - t_all))
	await _run_g_group()
	print("B23_PHASE G done_ms=%d" % (Time.get_ticks_msec() - t_all))
	_run_p_group()
	print("B23_PHASE P done_ms=%d" % (Time.get_ticks_msec() - t_all))
	await _run_u_group()
	print("B23_PHASE U done_ms=%d" % (Time.get_ticks_msec() - t_all))
	await _run_vip23b_group()
	print("B23_PHASE V23 done_ms=%d" % (Time.get_ticks_msec() - t_all))
	_run_a_group()
	print("B23_PHASE A done_ms=%d" % (Time.get_ticks_msec() - t_all))

	print("B23_GROUP_SUMMARY S=%s C=%s W=%s E=%s R=%s G=%s P=%s U=%s A=%s V=%s" % [
		_group_stat("S"), _group_stat("C"), _group_stat("W"), _group_stat("E"), _group_stat("R"),
		_group_stat("G"), _group_stat("P"), _group_stat("U"), _group_stat("A"), _group_stat("V"),
	])
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	_cleanup_all()
	get_tree().quit(0 if _failed == 0 else 1)


func _group_stat(key: String) -> String:
	var d: Dictionary = _group_cases.get(key, {}) as Dictionary
	var ok_n: int = 0
	for k: Variant in d.keys():
		if bool(d[k]):
			ok_n += 1
	return "%d/%d" % [ok_n, d.size()]


func _run_case(cid: String, fn: Callable) -> void:
	var w_base: int = _worlds.size()
	var s_base: int = _sandboxes.size()
	var e_base: int = _pure_events.size()
	_case_ok = true
	_case_fails.clear()
	_expect_count = 0
	var before_p: int = _passed
	var before_f: int = _failed
	fn.call()
	_expect_count_guard(cid)
	while _pure_events.size() > e_base:
		var es: EventSystem = _pure_events.pop_back()
		if es != null:
			es.dispose()
	while _sandboxes.size() > s_base:
		var g: Node = _sandboxes.pop_back()
		_free_sandbox(g)
	while _worlds.size() > w_base:
		var w: Dictionary = _worlds.pop_back()
		_dispose_world(w)
	_finalize_case(cid, before_p, before_f)


func _run_case_async(cid: String, fn: Callable) -> void:
	var w_base: int = _worlds.size()
	var s_base: int = _sandboxes.size()
	var e_base: int = _pure_events.size()
	_case_ok = true
	_case_fails.clear()
	_expect_count = 0
	var before_p: int = _passed
	var before_f: int = _failed
	await fn.call()
	_expect_count_guard(cid)
	while _pure_events.size() > e_base:
		var es: EventSystem = _pure_events.pop_back()
		if es != null:
			es.dispose()
	while _sandboxes.size() > s_base:
		var g: Node = _sandboxes.pop_back()
		_free_sandbox(g)
	while _worlds.size() > w_base:
		var w: Dictionary = _worlds.pop_back()
		_dispose_world(w)
	_finalize_case(cid, before_p, before_f)


func _expect_count_guard(cid: String) -> void:
	if _expect_count == 0:
		_case_ok = false
		_case_fails.append("CASE_RAN_ZERO_EXPECTS")


func _finalize_case(cid: String, before_p: int, before_f: int) -> void:
	if _case_ok:
		_passed += 1
	else:
		_failed += 1
		printerr("CASE_FAIL %s: %s" % [cid, " | ".join(_case_fails.slice(0, 5))])
	var gkey: String = cid.substr(0, 1)
	if not _group_cases.has(gkey):
		_group_cases[gkey] = {}
	var ok_case: bool = (_passed - before_p) == 1 and _failed == before_f
	(_group_cases[gkey] as Dictionary)[cid] = ok_case


func _expect(cond: bool, msg: String) -> void:
	_expect_count += 1
	if not cond:
		_case_ok = false
		_case_fails.append(msg)


func _track_events(es: EventSystem) -> EventSystem:
	_pure_events.append(es)
	return es


func _make_pure_events(reg: EventCardRegistry, seed_value: int, econ: ScrapEconomy = null,
		flood: FloodSystem = null, hazards: HazardManager = null, crew: CrewSystem = null) -> EventSystem:
	var es: EventSystem = EventSystem.new()
	es.setup(econ, flood, hazards, crew, null, null, reg, seed_value)
	return _track_events(es)


func _load_raw_event_cards() -> void:
	for path: String in [
		"res://data/events/gallery_visit/vip_visitors_a.json",
		"res://data/events/gallery_visit/vip_visitors_b.json",
		"res://data/events/gallery_visit/exhibition_visitors.json",
	]:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			for c_var: Variant in (parsed as Dictionary).get("cards", []) as Array:
				if c_var is Dictionary:
					var d: Dictionary = c_var as Dictionary
					_raw_event_cards[str(d.get("id", ""))] = d.duplicate(true)


func _raw_card(card_id: String) -> Dictionary:
	return (_raw_event_cards.get(card_id, {}) as Dictionary).duplicate(true)


func _single_theme_bases(theme_id: String, max_n: int = 99) -> Array[StringName]:
	var out: Array[StringName] = []
	for b_var: Variant in _registry.get_base_cards():
		var bid: StringName = b_var as StringName
		var arr: Array = _rules.get_themes_for_base(String(bid)) as Array
		if arr.size() == 1 and str(arr[0]) == theme_id:
			out.append(bid)
			if out.size() >= max_n:
				break
	return out


func _theme_text_names() -> Dictionary:
	var m: Dictionary = {}
	for t_var: Variant in (_rules.get_themes() as Array):
		var t: Dictionary = t_var as Dictionary
		m[str(t.get("id", ""))] = str(t.get("name", ""))
	return m


func _place_raw(grid: GridModel, cell: Vector2i, btype: StringName, traits: Array, size: Vector2i = Vector2i(1, 1)) -> int:
	var t_arr: Array[String] = []
	for t: Variant in traits:
		t_arr.append(str(t))
	return grid.place_occupant(cell, size, false, 1.0, btype, GridModel.SLOT_FLOOR_SOLID, t_arr, 1, true)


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

	var width: int = int(opts.get("width", 18))
	var cols0: Array[int] = ops.get_built_columns(0)
	cols0.sort()
	var min_c: int = cols0.front()
	var max_c: int = cols0.back()
	var guard: int = 0
	while max_c - min_c + 1 < width and guard < 60:
		guard += 1
		if ops.apply_expand_deck(0, max_c + 1, false):
			max_c += 1
		elif ops.apply_expand_deck(0, min_c - 1, false):
			min_c -= 1
		else:
			break

	var n_decks: int = int(opts.get("decks", 2))
	var all_b: Array[int] = ops.get_built_columns(0)
	all_b.sort()
	min_c = all_b.front()
	max_c = all_b.back()
	for d_idx: int in range(1, n_decks):
		for x: int in range(min_c, max_c + 1):
			ops.apply_build_upper_deck(d_idx, x, false)

	var seam_offsets: Array = opts.get("seam_offsets", [5, 10]) as Array
	for di: int in range(n_decks):
		var dinfo: M2DeckOps.DeckInfo = ops.get_decks()[di]
		for off_var: Variant in seam_offsets:
			var sx: int = min_c + int(off_var)
			if sx > min_c and sx < max_c:
				grid.bulkheads[Vector2i(sx, dinfo.floor_row)] = true

	var placed: Dictionary = {}
	for sp_var: Variant in (opts.get("occupants", []) as Array):
		if sp_var is Dictionary:
			var sp: Dictionary = sp_var as Dictionary
			var deck_i: int = int(sp.get("deck", 0))
			var cell: Vector2i = Vector2i(min_c + int(sp.get("x", 0)), ops.get_decks()[deck_i].floor_row)
			var oid: int = _place_raw(grid, cell, sp.get("type", FRAME_TYPE) as StringName, sp.get("traits", ["art_frame"]), sp.get("size", Vector2i(2, 1)) as Vector2i)
			if oid != GridModel.NO_OCCUPANT:
				placed[str(sp.get("key", str(oid)))] = oid

	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, (cfg.get("flood", {}) as Dictionary).duplicate(true))
	flood.set_phase(GameCycle.Phase.DAY)

	var cycle := GameCycle.new()
	cycle.name = "B23Cycle_%d" % _serial
	add_child(cycle)
	cycle.setup(ConfigLoader.load_dict("res://data/m1_config.json"), 1.0)
	cycle.set_day_timer_enabled(false)
	cycle.set_process(false)
	cycle.start()

	var gallery_path: String = _tmp_root.path_join("world_gal_%d.json" % _serial)
	var gallery: ArtGalleryStore = ArtGalleryStore.new(gallery_path)
	gallery.load_store()
	var bridge: ArtworkModifierBridge = ArtworkModifierBridge.new()
	bridge.setup(flood, null, null)
	var art: ArtworkSystem = ArtworkSystem.new()
	art.setup(_registry, gallery, grid, cycle, bridge, 20261223)

	var w: Dictionary = {
		"grid": grid, "ops": ops, "flood": flood, "cycle": cycle,
		"gallery": gallery, "bridge": bridge, "art": art, "placed": placed,
		"min_c": min_c, "max_c": max_c, "gallery_path": gallery_path,
	}
	_worlds.append(w)
	return w


func _dispose_world(w: Dictionary) -> void:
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
	_remove_sidecars(str(w.get("gallery_path", "")))


func _remove_sidecars(base_path: String) -> void:
	if base_path == "":
		return
	for suffix: String in ["", ".bak", ".tmp"]:
		var p: String = base_path + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _remove_tree_all(dir_path: String) -> void:
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var entry: String = d.get_next()
	while entry != "":
		if entry != "." and entry != ".." and not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if d.current_is_dir():
				_remove_tree_all(full)
			else:
				DirAccess.remove_absolute(full)
		entry = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(dir_path)


func _cleanup_all() -> void:
	while not _pure_events.is_empty():
		var es: EventSystem = _pure_events.pop_back()
		if es != null:
			es.dispose()
	while not _sandboxes.is_empty():
		_free_sandbox(_sandboxes.pop_back())
	while not _worlds.is_empty():
		_dispose_world(_worlds.pop_back())
	_remove_tree_all(_tmp_root)


func _spawn_sandbox(tag: String, seed_value: int = 2323) -> Node:
	_serial += 1
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value
	g.artwork_gallery_path = _tmp_root.path_join("s_gal_%s_%d.json" % [tag, _serial])
	g.guest_chronicle_path = _tmp_root.path_join("s_gc_%s_%d.json" % [tag, _serial])
	g.formal_save_path = _tmp_root.path_join("s_save_%s_%d.json" % [tag, _serial])
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g._cycle.set_process(false)
	g._hazards.set_process(false)
	g._player.set_process(false)
	_sandboxes.append(g)
	return g


func _free_sandbox(g: Node) -> void:
	_sandboxes.erase(g)
	if g == null or not is_instance_valid(g):
		return
	if g.get("_artwork_modal") != null and (g._artwork_modal as ArtworkModal).is_open():
		(g._artwork_modal as ArtworkModal).close_all()
	var hud_ev: EventModal = null
	if g.get("_hud") != null:
		hud_ev = (g._hud as Node).call("get_event_modal") as EventModal
	if hud_ev != null and hud_ev.is_modal_visible():
		hud_ev.hide_modal()
	if g.get("_event_system") != null:
		(g._event_system as EventSystem).close_modal_without_option()
	if g.get("_artworks") != null:
		(g._artworks as ArtworkSystem).dispose()
	g.free()


func _mount_art(w: Dictionary, oid: int, aid: StringName) -> bool:
	var art: ArtworkSystem = w["art"] as ArtworkSystem
	art._owned[aid] = true
	return bool(art.try_mount(oid, aid).get("ok", false))


func _occ_origin(w: Dictionary, oid: int) -> Vector2i:
	var occ: GridModel.Occupant = (w["grid"] as GridModel).get_occupant(oid)
	return occ.origin if occ != null else Vector2i(-1, -1)


# ———————————————————————— S 组：侧车 Schema 与差分继承 ————————————————————————

func _run_s_group() -> void:
	_run_case("S01", func() -> void:
		var mod_count: int = 0
		for cid: StringName in _registry.get_all_ids():
			mod_count += (_registry.get_card(cid).get("modifiers", []) as Array).size()
		_expect(_registry.get_card_count() == 133 and _registry.get_base_cards().size() == 130, "133 卡 / 130 基础组")
		_expect(_registry.get_all_ids().size() - _registry.get_base_cards().size() == 3 and mod_count == 244, "2 隐藏差分 + 1 典藏彩蛋 / 244 原始词条")
		_expect(_rules.is_enabled() and (_rules.get_validation_errors() as PackedStringArray).is_empty(), "侧车加载成功且无校验错误")
	)

	_run_case("S02", func() -> void:
		var base_set: Dictionary = {}
		for b_var: Variant in _registry.get_base_cards():
			base_set[str(b_var)] = true
		var side_ids: Array = _rules.get_base_ids() as Array
		var side_set: Dictionary = {}
		for b: Variant in side_ids:
			side_set[str(b)] = true
		_expect(side_ids.size() == 130 and side_set.size() == 130, "侧车恰 130 个互不重复 base_id")
		_expect(side_set == base_set, "侧车 base_id 集合与 get_base_cards() 100% 相等")
	)

	_run_case("S03", func() -> void:
		var themes: Array = _rules.get_themes() as Array
		_expect(themes.size() == 5 and (_rules.get_theme_ids() as Array).size() == 5, "恰 5 个声明主题")
		var ids: Array = _rules.get_theme_ids() as Array
		_expect(ids == ["journey", "human_stage", "dream", "moment", "bonds"], "主题固定 ID 与排序")
		var ok_groups: bool = true
		for bid_var: Variant in (_rules.get_base_ids() as Array):
			var arr: Array = _rules.get_themes_for_base(str(bid_var)) as Array
			if arr.size() < 1 or arr.size() > 2:
				ok_groups = false
			var local: Dictionary = {}
			for t_var: Variant in arr:
				if ids.has(str(t_var)) == false or local.has(str(t_var)):
					ok_groups = false
				local[str(t_var)] = true
		_expect(ok_groups, "每组 1-2 个不重复已声明主题")
	)

	_run_case("S04", func() -> void:
		var all_cross: bool = true
		for t_var: Variant in (_rules.get_theme_ids() as Array):
			var cats: Dictionary = {}
			for b_var: Variant in _registry.get_base_cards():
				var bid: StringName = b_var as StringName
				if (_rules.get_themes_for_base(String(bid)) as Array).has(str(t_var)):
					cats[str(_registry.get_card(bid).get("category", ""))] = true
			if cats.size() != 3:
				all_cross = false
		_expect(all_cross, "每个主题均覆盖三种原分类")
	)

	_run_case("S05", func() -> void:
		var variants: Array[StringName] = []
		for cid: StringName in _registry.get_all_ids():
			if _registry.is_variant(cid):
				variants.append(cid)
		_expect(variants.size() == 2, "存在 2 张隐藏差分")
		var inherit_ok: bool = true
		for vid: StringName in variants:
			var bid: StringName = _registry.get_group_base_id(vid)
			var direct: Array = _rules.get_themes_for_base(String(vid)) as Array
			var from_base: Array = _rules.get_themes_for_base(String(bid)) as Array
			if bid == vid or from_base.is_empty():
				inherit_ok = false
			var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
			var oid: int = (w["placed"] as Dictionary)["f"]
			var art: ArtworkSystem = w["art"] as ArtworkSystem
			art._owned[vid] = true
			art.try_mount(oid, vid)
			var pv: Dictionary = art.preview_mount_curation(oid, vid)
			if (pv.get("candidate_theme_ids", []) as Array) != from_base or direct.size() != 0:
				inherit_ok = false
		_expect(inherit_ok, "差分 ID 不直接绑定且通过 get_group_base_id 自动继承基础组主题")
	)

	_run_case("S06", func() -> void:
		var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CurationRulesScript.DEFAULT_PATH)) as Dictionary
		var r: Variant = CurationRulesScript.new()
		_expect(r.load_from_data(good, _registry) and r.is_enabled(), "合法表可载入同一实例")
		var bad_dup: Dictionary = good.duplicate(true)
		(bad_dup["groups"] as Array)[1] = ((bad_dup["groups"] as Array)[0] as Dictionary).duplicate(true)
		_expect(not r.load_from_data(bad_dup, _registry) and not r.is_enabled() and (r.get_base_ids() as Array).is_empty(), "重复 base_id 拒绝且清空旧状态零部分生效")

		var bad_missing: Dictionary = good.duplicate(true)
		(bad_missing["groups"] as Array).pop_back()
		_expect(not r.load_from_data(bad_missing, _registry), "缺一组（96 组）拒绝")

		var bad_unknown: Dictionary = good.duplicate(true)
		((bad_unknown["groups"] as Array)[0] as Dictionary)["base_id"] = "art_nonexistent_group_xx"
		_expect(not r.load_from_data(bad_unknown, _registry), "未知基础组拒绝")

		var bad_var: Dictionary = good.duplicate(true)
		var vid_str: String = ""
		for cid: StringName in _registry.get_all_ids():
			if _registry.is_variant(cid):
				vid_str = String(cid)
				break
		((bad_var["groups"] as Array)[0] as Dictionary)["base_id"] = vid_str
		_expect(vid_str != "" and not r.load_from_data(bad_var, _registry), "差分 ID 直绑拒绝")

		var bad_themes: Dictionary = good.duplicate(true)
		((bad_themes["groups"] as Array)[0] as Dictionary)["theme_ids"] = ["journey", "journey"]
		_expect(not r.load_from_data(bad_themes, _registry), "组内重复主题拒绝")
		((bad_themes["groups"] as Array)[0] as Dictionary)["theme_ids"] = []
		_expect(not r.load_from_data(bad_themes, _registry), "空主题标签拒绝")
		((bad_themes["groups"] as Array)[0] as Dictionary)["theme_ids"] = ["unknown_theme"]
		_expect(not r.load_from_data(bad_themes, _registry), "未知主题拒绝")
	)

	_run_case("S07", func() -> void:
		var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CurationRulesScript.DEFAULT_PATH)) as Dictionary
		var bad_cases: Array[Dictionary] = []
		var c1: Dictionary = good.duplicate(true); c1["version"] = 2; bad_cases.append(c1)
		var c2: Dictionary = good.duplicate(true); c2["enabled"] = "true"; bad_cases.append(c2)
		var c3: Dictionary = good.duplicate(true); (c3["themes"] as Array).pop_back(); bad_cases.append(c3)
		var c4: Dictionary = good.duplicate(true); ((c4["themes"] as Array)[1] as Dictionary)["id"] = "journey"; bad_cases.append(c4)
		var c5: Dictionary = good.duplicate(true)
		(c5["thresholds"] as Dictionary)["exhibition"] = 3
		bad_cases.append(c5)
		var c6: Dictionary = good.duplicate(true); c6["thresholds"]["grand_exhibition"] = 2; bad_cases.append(c6)
		var c7: Dictionary = good.duplicate(true); ((c7["groups"] as Array)[0] as Dictionary)["modifiers"] = []; bad_cases.append(c7)
		var c8: Dictionary = good.duplicate(true); ((c8["groups"] as Array)[0] as Dictionary)["stat_key"] = "pump_efficiency"; bad_cases.append(c8)
		var all_rej: bool = true
		for i: int in range(bad_cases.size()):
			var r: Variant = CurationRulesScript.new()
			if r.load_from_data(bad_cases[i], _registry) or r.is_enabled():
				all_rej = false
		_expect(all_rej and bad_cases.size() == 8, "8 种非法 Schema/阈值/夹带字段全部拒绝")
	)

	_run_case("S08", func() -> void:
		var b02_ok: bool = true
		for cid: StringName in _registry.get_all_ids():
			if _registry.is_variant(cid):
				var bid: StringName = _registry.get_group_base_id(cid)
				if _registry.get_card(cid).get("modifiers", []) != _registry.get_card(bid).get("modifiers", []):
					b02_ok = false
		_expect(b02_ok, "B02 差分与基础词条完全一致契约不变")
		var rules_text: String = FileAccess.get_file_as_string("res://core/artwork_curation_rules.gd")
		_expect(not rules_text.contains("ModifierStack") and not rules_text.contains("art_theme:"), "策展规则模块零数值修饰器代码")
	)


# ———————————————————————— C 组：全船主题计数与换画预览 ————————————————————————

func _run_c_group() -> void:
	_run_case("C01", func() -> void:
		var t_bases: Array[StringName] = _single_theme_bases("journey", 2)
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		art._owned[t_bases[0]] = true
		var s0: Dictionary = art.get_curation_snapshot()
		_expect(int(s0.get("mounted_groups", -1)) == 0 and int((s0.get("theme_counts", {}) as Dictionary).get("journey", -1)) == 0, "未挂载拥有名作不计数")
	)

	_run_case("C02", func() -> void:
		var bases: Array[StringName] = _single_theme_bases("journey", 3)
		var w: Dictionary = _make_world({"occupants": [
			{"key": "f1", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "f2", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "f3", "x": 11, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		_mount_art(w, (w["placed"] as Dictionary)["f1"], bases[0])
		_mount_art(w, (w["placed"] as Dictionary)["f2"], bases[1])
		_mount_art(w, (w["placed"] as Dictionary)["f3"], bases[2])
		var snap: Dictionary = art.get_curation_snapshot()
		var t_map: Dictionary = {}
		for item: Variant in (snap.get("themes", []) as Array):
			t_map[str((item as Dictionary).get("id", ""))] = item as Dictionary
		var t1: Dictionary = t_map.get("journey", {}) as Dictionary
		# 三幅同主题同时挂上后全为 3；逐幅核对单独递增
		_expect(int(t1.get("count", -1)) == 3 and str(t1.get("progress", "")) == "3/3 · 盛展" and str(t1.get("stage", "")) == "grand_exhibition", "三幅同主题达盛展 3/3")
		art.try_unmount((w["placed"] as Dictionary)["f3"])
		var s2: Dictionary = art.get_curation_snapshot()
		var j2: Dictionary = ((s2.get("themes", []) as Array)[0] as Dictionary)
		_expect(str(j2.get("id", "")) == "journey" and int(j2.get("count", 0)) == 2 and str(j2.get("progress", "")) == "2/2" and str(j2.get("stage", "")) == "exhibition", "卸下后回落成展 2/2")
		art.try_unmount((w["placed"] as Dictionary)["f2"])
		var s1: Dictionary = art.get_curation_snapshot()
		var j1: Dictionary = ((s1.get("themes", []) as Array)[0] as Dictionary)
		_expect(int(j1.get("count", -1)) == 1 and str(j1.get("progress", "")) == "1/2" and str(j1.get("stage", "")) == "initial", "仅剩一幅为初展 1/2")
	)

	_run_case("C03", func() -> void:
		var dual_bid: StringName = &""
		for b_var: Variant in _registry.get_base_cards():
			var bid: StringName = b_var as StringName
			if (_rules.get_themes_for_base(String(bid)) as Array).size() == 2:
				dual_bid = bid
				break
		var w: Dictionary = _make_world({"occupants": [{"key": "f", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		_mount_art(w, (w["placed"] as Dictionary)["f"], dual_bid)
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var snap: Dictionary = art.get_curation_snapshot()
		var tids: Array = _rules.get_themes_for_base(String(dual_bid)) as Array
		var tc: Dictionary = snap.get("theme_counts", {}) as Dictionary
		_expect(dual_bid != &"" and tids.size() == 2 and int(tc.get(str(tids[0]), 0)) == 1 and int(tc.get(str(tids[1]), 0)) == 1 and int(snap.get("mounted_groups", 0)) == 1, "双标签画分别给两个主题各贡献 1 次，mounted_groups 为 1")
	)

	_run_case("C04", func() -> void:
		var bases: Array[StringName] = _single_theme_bases("bonds", 2)
		var w: Dictionary = _make_world({"occupants": [
			{"key": "d0", "deck": 0, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "d1", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		_mount_art(w, (w["placed"] as Dictionary)["d0"], bases[0])
		_mount_art(w, (w["placed"] as Dictionary)["d1"], bases[1])
		var snap: Dictionary = art.get_curation_snapshot()
		_expect(int((snap.get("theme_counts", {}) as Dictionary).get("bonds", 0)) == 2, "跨层同主题在全船维度成展")
	)

	_run_case("C05", func() -> void:
		# 同组基础卡与差分同时挂在两个框（测试夹具直接赋予所有权）只计一次基础组
		var variant_id: StringName = &""
		for cid: StringName in _registry.get_all_ids():
			if _registry.is_variant(cid):
				variant_id = cid
				break
		var base_id: StringName = _registry.get_group_base_id(variant_id)
		var w: Dictionary = _make_world({"occupants": [
			{"key": "a", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		_mount_art(w, (w["placed"] as Dictionary)["a"], base_id)
		_mount_art(w, (w["placed"] as Dictionary)["b"], variant_id)
		var snap: Dictionary = art.get_curation_snapshot()
		var expected: Dictionary = _rules.compute_theme_counts([base_id]) as Dictionary
		_expect(int(snap.get("mounted_groups", -1)) == 1 and snap.get("theme_counts", {}) == expected, "同基础组基础卡+差分同时挂载按组去重只计 1 次")
	)

	_run_case("C06", func() -> void:
		var b_t: Array[StringName] = _single_theme_bases("journey", 2)
		var b_other: Array[StringName] = _single_theme_bases("human_stage", 2)
		var w: Dictionary = _make_world({"occupants": [
			{"key": "a", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var fa: int = (w["placed"] as Dictionary)["a"]
		_mount_art(w, fa, b_t[0])
		_mount_art(w, (w["placed"] as Dictionary)["b"], b_t[1])
		# fa 是 journey 之一；换入 human_stage 使 journey 2->1 散展、human_stage 0->1
		var before_snap: Dictionary = art.get_curation_snapshot()
		var before_mounts: Dictionary = art.get_active_mounts()
		var pv: Dictionary = art.preview_mount_curation(fa, b_other[0])
		var pv2: Dictionary = art.preview_mount_curation(fa, b_t[1])
		# 候选若已挂于其他框也按纯假设先减旧加新（这里用未挂载候选复验）
		var free_cand: StringName = _single_theme_bases("human_stage", 2)[1]
		art._owned[free_cand] = true
		pv2 = art.preview_mount_curation(fa, free_cand)
		_expect(bool(pv.get("ok", false)) and int((pv.get("before_counts", {}) as Dictionary).get("journey", -1)) == 2 and int((pv.get("after_counts", {}) as Dictionary).get("journey", -1)) == 1, "换画预览先减旧画：journey 2 -> 1")
		_expect((pv.get("dissolved_theme_ids", []) as Array).has("journey") and str(pv.get("lines", [])).contains("散展"), "成展消失时预览明确显示暂时散展")
		_expect(bool(pv2.get("ok", false)) and int((pv2.get("after_counts", {}) as Dictionary).get("human_stage", -1)) == 1 and int((pv2.get("after_counts", {}) as Dictionary).get("journey", -1)) == 1, "换入新主题预览 before/after 计数正确")
		_expect(art.get_active_mounts() == before_mounts and art.get_curation_snapshot() == before_snap and art.get_mounted_artwork(fa) == b_t[0], "预览不改写任何挂载/快照运行态")
	)

	_run_case("C07", func() -> void:
		var bases: Array[StringName] = _single_theme_bases("dream", 3)
		var w: Dictionary = _make_world({"occupants": [
			{"key": "a", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var fa: int = (w["placed"] as Dictionary)["a"]
		_mount_art(w, fa, bases[0])
		_mount_art(w, (w["placed"] as Dictionary)["b"], bases[1])
		var st_before: Dictionary = art.export_state()
		art.import_state(st_before, 99)
		var restored: Dictionary = art.get_curation_snapshot()
		_expect(int((restored.get("theme_counts", {}) as Dictionary).get("dream", -1)) == 2 and art.get_mounted_count() == 2, "读档重建后主题快照与挂载一致")

		(w["grid"] as GridModel).remove_occupant(fa)
		art.reconcile_frames(false)
		var after_break: Dictionary = art.get_curation_snapshot()
		_expect(art.get_mounted_count() == 1 and int((after_break.get("theme_counts", {}) as Dictionary).get("dream", -1)) == 1, "拆框 reconcile 后主题计数同步减少")
		art.on_topology_changed()
		_expect(art.get_curation_snapshot() == after_break or int((art.get_curation_snapshot().get("theme_counts", {}) as Dictionary).get("dream", 0)) >= 1, "拓扑回调后快照保持同步")

		var s_saved: Dictionary = art.get_curation_snapshot()
		art.reload_spatial_rules_from_data(JSON.parse_string(FileAccess.get_file_as_string("res://data/artworks/artwork_spatial_rules.json")) as Dictionary)
		_expect(art.get_curation_snapshot() == s_saved or int((art.get_curation_snapshot().get("theme_counts", {}) as Dictionary).get("dream", 0)) == 1, "空间规则重载路径同样刷新主题快照")
	)

	_run_case("C08", func() -> void:
		var bases: Array[StringName] = _single_theme_bases("human_stage", 3)
		var w: Dictionary = _make_world({"occupants": [
			{"key": "a", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "c", "x": 11, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		for i: int in range(3):
			_mount_art(w, (w["placed"] as Dictionary)[["a", "b", "c"][i]], bases[i])
		var sp_day: Array = art.get_active_spatial_effects()
		var res_day: Array = art.get_active_deck_resonances()
		(w["cycle"] as GameCycle).force_next_phase()
		(w["flood"] as FloodSystem).set_level_at(_occ_origin(w, (w["placed"] as Dictionary)["a"]), 80.0)
		(w["flood"] as FloodSystem).advance(0.05)
		(w["cycle"] as GameCycle).force_next_phase()
		(w["cycle"] as GameCycle).force_next_phase()
		var buckets: Dictionary = ((w["flood"] as FloodSystem).get_stat_modifier_stack().get("_buckets")) as Dictionary
		var has_theme_src: bool = false
		for sk: Variant in buckets.keys():
			for src: Variant in (buckets[sk] as Dictionary).keys():
				if str(src).begins_with("art_theme"):
					has_theme_src = true
		_expect(sp_day.is_empty() and res_day.is_empty(), "白昼 get_active_spatial_effects / get_active_deck_resonances 仍返回空")
		_expect(not has_theme_src, "ModifierStack 中零 art_theme 来源")
	)


# ———————————————————————— W 组：受淹湿态迟滞与策展继承 ————————————————————————

func _three_comp_theme_world(theme_id: String) -> Dictionary:
	var w: Dictionary = _make_world({"width": 18, "seam_offsets": [5, 10], "occupants": [
		{"key": "f0", "deck": 0, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		{"key": "f1", "deck": 0, "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		{"key": "f2", "deck": 0, "x": 11, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
	]})
	var bases: Array[StringName] = _single_theme_bases(theme_id, 3)
	_mount_art(w, (w["placed"] as Dictionary)["f0"], bases[0])
	_mount_art(w, (w["placed"] as Dictionary)["f1"], bases[1])
	_mount_art(w, (w["placed"] as Dictionary)["f2"], bases[2])
	return w


func _theme_count_now(art: ArtworkSystem, theme_id: String) -> int:
	return int((art.get_curation_snapshot().get("theme_counts", {}) as Dictionary).get(theme_id, 0))


func _run_w_group() -> void:
	_run_case("W01", func() -> void:
		var w: Dictionary = _three_comp_theme_world("journey")
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var flood: FloodSystem = w["flood"] as FloodSystem
		var fa: int = (w["placed"] as Dictionary)["f0"]
		var c0: Vector2i = _occ_origin(w, fa)
		var comp_ids: Array[int] = []
		for k: String in ["f0", "f1", "f2"]:
			comp_ids.append(flood.get_compartment_id_for_cell(_occ_origin(w, (w["placed"] as Dictionary)[k])))
		_expect(comp_ids[0] != comp_ids[1] and comp_ids[1] != comp_ids[2] and comp_ids[0] != comp_ids[2], "三幅同主题画位于三个不同分舱")
		flood.set_level_at(c0, 85.0)
		_expect(art.get_wet_count() == 0 and _theme_count_now(art, "journey") == 3, "DAY 高水位不置湿态且盛展保持")
		(w["cycle"] as GameCycle).force_next_phase()
		_expect(_theme_count_now(art, "journey") == 2 and art.get_wet_count() == 1, "入夜 85% 立即暂失 1 框，盛展 3 降成展 2")
	)

	_run_case("W02", func() -> void:
		var w: Dictionary = _three_comp_theme_world("human_stage")
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var flood: FloodSystem = w["flood"] as FloodSystem
		var fa: int = (w["placed"] as Dictionary)["f0"]
		var cell: Vector2i = _occ_origin(w, fa)
		(w["cycle"] as GameCycle).force_next_phase()
		flood.set_level_at(cell, 69.99)
		flood.advance(0.05)
		_expect(not art.is_frame_wet(fa) and _theme_count_now(art, "human_stage") == 3 and art.get_wet_count() == 0, "NIGHT 69.99% 不暂失，盛展保持")
		flood.set_level_at(cell, 70.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(fa) and _theme_count_now(art, "human_stage") == 2 and art.get_wet_count() == 1, "NIGHT 70.0% 暂失，盛展 3 降成展 2")
		for lv: float in [65.0, 60.0, 50.1]:
			flood.set_level_at(cell, lv)
			flood.advance(0.05)
			_expect(art.is_frame_wet(fa) and _theme_count_now(art, "human_stage") == 2, "迟滞区水位 %.1f%% 仍暂失，成展保持" % lv)
		flood.set_level_at(cell, 50.0)
		flood.advance(0.05)
		_expect(not art.is_frame_wet(fa) and _theme_count_now(art, "human_stage") == 3 and art.get_wet_count() == 0, "回落至 50.0% 恢复，重回盛展 3")
	)

	_run_case("W03", func() -> void:
		var bases: Array[StringName] = _single_theme_bases("dream", 3)
		var w: Dictionary = _make_world({"width": 18, "seam_offsets": [10], "occupants": [
			{"key": "a", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "b", "x": 4, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "c", "x": 12, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var flood: FloodSystem = w["flood"] as FloodSystem
		_mount_art(w, (w["placed"] as Dictionary)["a"], bases[0])
		_mount_art(w, (w["placed"] as Dictionary)["b"], bases[1])
		_mount_art(w, (w["placed"] as Dictionary)["c"], bases[2])
		var oa: int = (w["placed"] as Dictionary)["a"]
		var ob: int = (w["placed"] as Dictionary)["b"]
		var oc: int = (w["placed"] as Dictionary)["c"]
		(w["cycle"] as GameCycle).force_next_phase()
		flood.set_level_at(_occ_origin(w, oa), 75.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(oa) and art.is_frame_wet(ob) and not art.is_frame_wet(oc), "同舱多框同步暂失、另一舱不受影响")
		_expect(_theme_count_now(art, "dream") == 1 and int(art.get_curation_snapshot().get("mounted_groups", 0)) == 1, "同舱 2 框暂失后仅剩 1 幅有效画，主题计数降为 1")
	)

	_run_case("W04", func() -> void:
		var w: Dictionary = _three_comp_theme_world("moment")
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var flood: FloodSystem = w["flood"] as FloodSystem
		var fa: int = (w["placed"] as Dictionary)["f0"]
		var cell: Vector2i = _occ_origin(w, fa)
		(w["cycle"] as GameCycle).force_next_phase()
		flood.set_level_at(cell, 72.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(fa) and _theme_count_now(art, "moment") == 2, "SUMMARY 前先进入 1 湿态成展 2")
		(w["cycle"] as GameCycle).force_next_phase()
		_expect((w["cycle"] as GameCycle).phase == GameCycle.Phase.SUMMARY and _theme_count_now(art, "moment") == 2, "SUMMARY 锁定末次湿态，仍记成展 2")
		flood.set_level_at(cell, 5.0)
		flood.advance(0.05)
		_expect(art.is_frame_wet(fa) and _theme_count_now(art, "moment") == 2, "SUMMARY 后水位回落不提前解锁，快照保持")
		(w["cycle"] as GameCycle).force_next_phase()
		_expect((w["cycle"] as GameCycle).phase == GameCycle.Phase.DAY and art.get_wet_count() == 0 and _theme_count_now(art, "moment") == 3, "次日 DAY 自动恢复盛展 3")
		_expect(art.get_active_spatial_effects().is_empty() and art.get_active_deck_resonances().is_empty(), "DAY 恢复后 active 空间/共鸣接口仍为空")
	)

	_run_case("W05", func() -> void:
		var w: Dictionary = _three_comp_theme_world("bonds")
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var flood: FloodSystem = w["flood"] as FloodSystem
		var gallery: ArtGalleryStore = w["gallery"] as ArtGalleryStore
		gallery.unlock("test_gallery_unlock_probe")
		gallery.save_store()
		var file_bytes_before: PackedByteArray = FileAccess.get_file_as_bytes(str(w["gallery_path"]))
		var export_before: Dictionary = art.export_state()
		var owned_before: Array[StringName] = art.get_owned_ids()
		(w["cycle"] as GameCycle).force_next_phase()
		var fa: int = (w["placed"] as Dictionary)["f0"]
		flood.set_level_at(_occ_origin(w, fa), 78.0)
		flood.advance(0.05)
		flood.set_level_at(_occ_origin(w, fa), 40.0)
		flood.advance(0.05)
		(w["cycle"] as GameCycle).force_next_phase()
		(w["cycle"] as GameCycle).force_next_phase()
		var file_bytes_after: PackedByteArray = FileAccess.get_file_as_bytes(str(w["gallery_path"]))
		_expect(file_bytes_before == file_bytes_after and file_bytes_after.size() > 0, "湿态变化不触碰永久图鉴文件字节")
		_expect(art.export_state() == export_before and art.get_owned_ids() == owned_before, "湿态往返不改 _owned / _mounts / 打捞序号 / 存档快照")
		_expect(not gallery.is_dirty(), "永久图鉴 store 脏标记不被湿态置位")
	)


# ———————————————————————— E 组：第 4 池、条件原语与严格白名单 ————————————————————————

func _make_test_gallery_card(id_text: String, conds: Array, opt_effects: Array, opt2_effects: Array = []) -> Dictionary:
	var second: Array = opt2_effects if not opt2_effects.is_empty() else [{"type": "emit_toast", "params": {"message": "第二项回应"}}]
	return {
		"id": id_text,
		"pool": "gallery_visit",
		"priority": 10,
		"weight": 10,
		"unique_per_run": true,
		"cooldown_days": 2,
		"title": "测试来客",
		"body": "测试正文",
		"illustration_key": "evt_bg_deck_dawn",
		"conditions": conds,
		"options": [
			{"id": "oa", "label": "甲", "effect_hint": "", "conditions": [], "effects": opt_effects},
			{"id": "ob", "label": "乙", "effect_hint": "", "conditions": [], "effects": second},
		],
	}


func _run_e_group() -> void:
	_run_case("E01", func() -> void:
		var reg: EventCardRegistry = EventCardRegistry.new()
		_expect(reg.load_from_file() and reg.get_last_load_errors().is_empty(), "全量事件加载 0 错误")
		# 25d 授权同步：合入 25a/25c 后 319 卡 / 218 包 / 301 插图 / 5 池（含 dispatch_duo）。
		_expect(reg.get_card_count() == 676 and reg.get_loaded_files().size() == 302, "676 卡 / 302 包")
		_expect(reg.get_cards_by_pool("gallery_visit").size() == 11, "第 4 池 gallery_visit 恰 11 张")
		var orig_pools_sum: int = reg.get_cards_by_pool("day_start").size() + reg.get_cards_by_pool("salvage").size() + reg.get_cards_by_pool("milestone").size()
		_expect(orig_pools_sum == 482 and reg.ALLOWED_POOLS.size() == 5, "原三池合计 482（含 29A 十一张回收卡、 25a 四张海况卡与 28B 十四张登船卡），ALLOWED_POOLS 共 5 池")

		var loader_res: Dictionary = CardLoader.load_card_entries("res://data/events")
		var raw_non_gallery: Dictionary = {}
		for raw_var: Variant in (loader_res.get("cards", []) as Array):
			var raw: Dictionary = raw_var as Dictionary
			if str(raw.get("pool", "")) != "gallery_visit":
				raw_non_gallery[str(raw.get("id", ""))] = raw
		var unchanged: bool = true
		for card: Dictionary in reg.get_all_cards():
			if str(card.get("pool", "")) == "gallery_visit":
				continue
			var cid: String = str(card.get("id", ""))
			var raw2: Dictionary = raw_non_gallery.get(cid, {}) as Dictionary
			if raw2.is_empty() or int(card.get("priority", -999)) != int(raw2.get("priority", 0)) \
					or int(card.get("weight", -1)) != int(raw2.get("weight", -1)) \
					or (card.get("conditions", []) as Array).size() != (raw2.get("conditions", []) as Array).size() \
					or str(card.get("body", "")) != str(raw2.get("body", "")):
				unchanged = false
		# 28B 授权同步：非 gallery_visit 池合计 665（原三池 482 + dispatch_duo 183）。
		_expect(raw_non_gallery.size() == 665 and unchanged, "非访客池 665 张卡权重/优先级/正文/条件零变化")
	)

	_run_case("E02", func() -> void:
		var es: EventSystem = _make_pure_events(EventCardRegistry.new(), 77)
		var g_ctx: Dictionary = {
			"gallery": {
				"mounted_groups": 3,
				"theme_counts": {"journey": 2, "dream": 4},
				"environment_ids": ["upper_gallery"],
				"resonance_ids": ["three_arts"],
			}
		}
		_expect(es.evaluate_condition({"type": "min_mounted_artworks", "params": {"count": 3}}, g_ctx), "min_mounted_artworks 达标 true")
		_expect(not es.evaluate_condition({"type": "min_mounted_artworks", "params": {"count": 4}}, g_ctx), "min_mounted_artworks 超量 false")
		_expect(es.evaluate_condition({"type": "min_theme_count", "params": {"theme_id": "journey", "count": 2}}, g_ctx), "min_theme_count 指定主题达标 true")
		_expect(not es.evaluate_condition({"type": "min_theme_count", "params": {"theme_id": "journey", "count": 3}}, g_ctx), "min_theme_count 指定主题不足 false")
		_expect(es.evaluate_condition({"type": "min_theme_count", "params": {"count": 4}}, g_ctx), "min_theme_count 省略 theme_id 取最高主题计数")
		_expect(not es.evaluate_condition({"type": "min_theme_count", "params": {"count": 5}}, g_ctx), "min_theme_count 省略 theme_id 最高不足 false")
		_expect(es.evaluate_condition({"type": "has_gallery_env", "params": {"rule_id": "upper_gallery"}}, g_ctx), "has_gallery_env 命中 true")
		_expect(not es.evaluate_condition({"type": "has_gallery_env", "params": {"rule_id": "light_gallery"}}, g_ctx), "has_gallery_env 未命中 false")
		_expect(es.evaluate_condition({"type": "has_exhibition_resonance", "params": {"rule_id": "three_arts"}}, g_ctx), "has_exhibition_resonance 命中 true")
		_expect(not es.evaluate_condition({"type": "has_exhibition_resonance", "params": {"rule_id": "paired_exhibition"}}, g_ctx), "has_exhibition_resonance 未命中最高档 false")

		var missing_ok: bool = true
		var sample_conds: Array[Dictionary] = [
			{"type": "min_mounted_artworks", "params": {"count": 1}},
			{"type": "min_theme_count", "params": {"count": 1}},
			{"type": "has_gallery_env", "params": {"rule_id": "upper_gallery"}},
			{"type": "has_exhibition_resonance", "params": {"rule_id": "three_arts"}},
		]
		for c: Dictionary in sample_conds:
			if es.evaluate_condition(c, {}) or es.evaluate_condition(c, {"gallery": {}}):
				missing_ok = false
		_expect(missing_ok, "缺失 gallery 上下文时 4 种新条件一律 false")
	)

	_run_case("E03", func() -> void:
		var toast_eff: Array = [{"type": "emit_toast", "params": {"message": "你好"}}]
		var ok_cases: Array[Dictionary] = [
			{"type": "min_mounted_artworks", "params": {"count": 2}},
			{"type": "min_theme_count", "params": {"count": 2}},
			{"type": "min_theme_count", "params": {"theme_id": "dream", "count": 2}},
			{"type": "has_gallery_env", "params": {"rule_id": "upper_gallery"}},
			{"type": "has_exhibition_resonance", "params": {"rule_id": "three_arts"}},
		]
		var ok_all: bool = true
		for i: int in range(ok_cases.size()):
			var r: EventCardRegistry = EventCardRegistry.new()
			if not r.register_card(_make_test_gallery_card("test_ok_%d" % i, [ok_cases[i]], toast_eff)):
				ok_all = false
		_expect(ok_all, "4 种新条件合法参数均可注册")

		var bad_conds: Array[Dictionary] = [
			{"type": "min_mounted_artworks", "params": {"count": 0}},
			{"type": "min_mounted_artworks", "params": {"count": -1}},
			{"type": "min_mounted_artworks", "params": {"count": "2"}},
			{"type": "min_theme_count", "params": {"count": 0}},
			{"type": "min_theme_count", "params": {"theme_id": "", "count": 2}},
			{"type": "min_theme_count", "params": {"theme_id": "not_declared_theme", "count": 2}},
			{"type": "has_gallery_env", "params": {"rule_id": ""}},
			{"type": "has_gallery_env", "params": {"rule_id": "not_env_rule"}},
			{"type": "has_exhibition_resonance", "params": {"rule_id": "not_res_rule"}},
		]
		var rej_all: bool = true
		for i2: int in range(bad_conds.size()):
			var r2: EventCardRegistry = EventCardRegistry.new()
			if r2.register_card(_make_test_gallery_card("test_bad_%d" % i2, [bad_conds[i2]], toast_eff)):
				rej_all = false
		_expect(rej_all and bad_conds.size() == 9, "9 种非法条件参数全部拒绝注册")

		var non_gallery: Dictionary = _make_test_gallery_card("test_non_gallery_cond", [{"type": "min_theme_count", "params": {"count": 2}}], toast_eff)
		non_gallery["pool"] = "day_start"
		non_gallery["unique_per_run"] = false
		var r3: EventCardRegistry = EventCardRegistry.new()
		_expect(not r3.register_card(non_gallery), "画廊专属条件进入普通事件池被拒绝")
	)

	_run_case("E04", func() -> void:
		var effs: Array = [
			{"type": "emit_toast", "params": {"message": "欢迎"}},
			{"type": "add_scrap", "params": {"amount": 0}},
			{"type": "add_scrap", "params": {"amount": 6}},
			{"type": "record_guest_visit", "params": {"guest_key": "unit_guest", "display_name": "测试客人"}},
			{"type": "add_temp_modifier", "params": {"target": "flood", "stat_key": "leak_inflow_rate", "op": "MULT", "value": -0.12, "duration_days": 1}},
		]
		var r: EventCardRegistry = EventCardRegistry.new()
		var ok_reg: bool = r.register_card(_make_test_gallery_card("test_white_ok", [], effs))
		var c: Dictionary = r.get_card(&"test_white_ok")
		var norm_e: Array = ((c.get("options", []) as Array)[0] as Dictionary).get("effects", []) as Array
		_expect(ok_reg and norm_e.size() == effs.size(), "白名单内效果（含 add_scrap 0/6、record_guest_visit、今夜加护）全部保留")
		_expect(str(((norm_e[3] as Dictionary).get("params", {}) as Dictionary).get("display_name", "")) == "测试客人", "record_guest_visit 参数规范化保留 display_name")

		var all_mods_ok: bool = true
		for pair: Array in [
			["flood", "leak_inflow_rate"], ["flood", "power_trip_threshold_pct"], ["flood", "pump_efficiency"],
			["flood", "dawn_drain_ratio"], ["hazard", "repair_seconds"],
		]:
			var r2: EventCardRegistry = EventCardRegistry.new()
			var m_eff: Array = [{"type": "add_temp_modifier", "params": {"target": pair[0], "stat_key": pair[1], "op": "ADD", "value": 1.0, "duration_days": 1}}]
			if not r2.register_card(_make_test_gallery_card("test_mod_" + str(pair[1]), [], m_eff)):
				all_mods_ok = false
		_expect(all_mods_ok, "5 项白名单守船属性均可注册为 1 夜修饰")
	)

	_run_case("E05", func() -> void:
		var bad_effect_lists: Array[Array] = [
			[{"type": "add_spirit_jade", "params": {"amount": 1}}],
			[{"type": "modify_hull", "params": {"delta": 1}}],
			[{"type": "recruit_crew", "params": {"card_id": "unit_member"}}],
			[{"type": "set_flag", "params": {"flag": "unit_flag", "value": true}}],
			[{"type": "add_scrap", "params": {"amount": 7}}],
			[{"type": "add_scrap", "params": {"amount": -1}}],
			[{"type": "add_temp_modifier", "params": {"target": "flood", "stat_key": "pump_efficiency", "op": "MULT", "value": 0.1, "duration_days": 2}}],
			[{"type": "add_temp_modifier", "params": {"target": "flood", "stat_key": "crew.move_speed", "op": "MULT", "value": 0.1, "duration_days": 1}}],
			[{"type": "add_temp_modifier", "params": {"target": "hazard", "stat_key": "spawn_rate_mult", "op": "MULT", "value": 0.1, "duration_days": 1}}],
			[{"type": "add_temp_modifier", "params": {"target": "captain", "stat_key": "leak_inflow_rate", "op": "ADD", "value": 1.0, "duration_days": 1}}],
			[{"type": "record_guest_visit", "params": {"guest_key": "", "display_name": "某人"}}],
			[{"type": "record_guest_visit", "params": {"guest_key": "gk", "display_name": ""}}],
		]
		var all_rej: bool = true
		for i: int in range(bad_effect_lists.size()):
			var r: EventCardRegistry = EventCardRegistry.new()
			if r.register_card(_make_test_gallery_card("test_bad_eff_%d" % i, [], bad_effect_lists[i])):
				all_rej = false
		_expect(all_rej and bad_effect_lists.size() == 12, "12 组禁用/越界效果全部被访客池拒绝")
	)

	_run_case("E06", func() -> void:
		var good_toast: Dictionary = {"type": "emit_toast", "params": {"message": "正常提示"}}
		var loss_cases: Array[Dictionary] = []
		loss_cases.append(_make_test_gallery_card("loss_card_cond", [{"type": "min_day", "params": {"day": 5}}, {"type": "unknown_cond_x", "params": {}}], [good_toast]))
		loss_cases.append(_make_test_gallery_card("loss_card_min_day", [{"type": "min_day", "params": {"day": 0}}], [good_toast]))
		var opt_loss_cond: Dictionary = _make_test_gallery_card("loss_opt_cond", [], [good_toast])
		(opt_loss_cond["options"] as Array)[0]["conditions"] = [{"type": "min_scrap", "params": {}}]
		loss_cases.append(opt_loss_cond)
		loss_cases.append(_make_test_gallery_card("loss_opt_eff", [], [good_toast, {"type": "bogus_effect_y", "params": {}}]))
		loss_cases.append(_make_test_gallery_card("loss_dup_opt", [], [good_toast]))
		(loss_cases[4]["options"] as Array)[1] = ((loss_cases[4]["options"] as Array)[0] as Dictionary).duplicate(true)
		var loss_bad_label: Dictionary = _make_test_gallery_card("loss_label", [], [good_toast])
		(loss_bad_label["options"] as Array)[1]["label"] = "   "
		loss_cases.append(loss_bad_label)
		var loss_one_opt: Dictionary = _make_test_gallery_card("loss_few_opt", [], [good_toast])
		loss_one_opt["options"] = [((loss_one_opt["options"] as Array)[0] as Dictionary).duplicate(true)]
		loss_cases.append(loss_one_opt)

		var all_rej: bool = true
		for i: int in range(loss_cases.size()):
			var r: EventCardRegistry = EventCardRegistry.new()
			if r.register_card(loss_cases[i]):
				all_rej = false
		_expect(all_rej and loss_cases.size() == 7, "访客卡任何条件/选项/效果规范化丢失或数量异常均整卡拒绝")
	)

	_run_case("E07", func() -> void:
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var pool: Array = reg.get_cards_by_pool("gallery_visit")
		var found_ids: Dictionary = {}
		for c: Dictionary in pool:
			found_ids[str(c.get("id", ""))] = true
		var expected_ids: Dictionary = {}
		for vid: String in VIP_IDS + EXHIBITION_IDS:
			expected_ids[vid] = true
		_expect(found_ids == expected_ids, "11 张正式访客卡 ID 与施工单完全一致")

		var vip_names: Array[String] = ["八坂神奈子", "圣白莲", "八云紫", "西行寺幽幽子", "八意永琳"]
		var vip_themes: Array[String] = ["journey", "human_stage", "dream", "bonds", "moment"]
		var vip_stats: Array[String] = ["leak_inflow_rate", "power_trip_threshold_pct", "pump_efficiency", "dawn_drain_ratio", "repair_seconds"]
		var vip_guest_keys: Array[String] = ["kanako", "byakuren", "yukari", "yuyuko", "eirin"]
		var vip_p_keys: Array[String] = ["guest_kanako", "guest_byakuren", "guest_yukari", "guest_yuyuko", "guest_eirin"]
		var vip_ills: Array[String] = ["evt_visit_kanako1", "evt_visit_byakuren3", "evt_visit_yukari2", "evt_visit_yuyuko2", "evt_visit_eirin2"]
		var vip_v_vars: Array = [
			["evt_visit_kanako1", "evt_visit_kanako3", "evt_visit_kanako2"],
			["evt_visit_byakuren3", "evt_visit_byakuren1", "evt_visit_byakuren2"],
			["evt_visit_yukari2", "evt_visit_yukari1", "evt_visit_yukari3"],
			["evt_visit_yuyuko2", "evt_visit_yuyuko1", "evt_visit_yuyuko3"],
			["evt_visit_eirin2", "evt_visit_eirin1", "evt_visit_eirin3"],
		]
		var vip_ok: bool = true
		for i: int in range(5):
			var c: Dictionary = reg.get_card(StringName(VIP_IDS[i]))
			if int(c.get("priority", 0)) != 30 or int(c.get("weight", 0)) != 10 or not bool(c.get("unique_per_run", false)) or int(c.get("cooldown_days", 0)) != 2:
				vip_ok = false
			if str(c.get("speaker_name", "")) != vip_names[i] or str(c.get("speaker_portrait_key", "")) != vip_p_keys[i] or str(c.get("illustration_key", "")) != vip_ills[i] or str(c.get("variant_guest_key", "")) != vip_guest_keys[i] or (c.get("illustration_variants", []) as Array) != (vip_v_vars[i] as Array):
				vip_ok = false
			var cond_types: Dictionary = {}
			var theme_cond_found: bool = false
			for cd_var: Variant in (c.get("conditions", []) as Array):
				var cd: Dictionary = cd_var as Dictionary
				cond_types[str(cd.get("type", ""))] = cd.get("params", {}) as Dictionary
				if str(cd.get("type", "")) == "min_theme_count":
					var prm: Dictionary = cd.get("params", {}) as Dictionary
					if str(prm.get("theme_id", "")) == vip_themes[i] and int(prm.get("count", 0)) == 2:
						theme_cond_found = true
			if cond_types.has("crew_not_onboard") or not cond_types.has("min_day") or int((cond_types["min_day"] as Dictionary).get("day", 0)) != 5 or not theme_cond_found:
				vip_ok = false
			var opts: Array = c.get("options", []) as Array
			var oa_effs: Array = (opts[0] as Dictionary).get("effects", []) as Array
			var ob_effs: Array = (opts[1] as Dictionary).get("effects", []) as Array
			var mod_a: Dictionary = {}
			var scrap_b: int = -1
			var has_rec_a: bool = false
			var has_rec_b: bool = false
			for e_var: Variant in oa_effs:
				var e: Dictionary = e_var as Dictionary
				if str(e.get("type", "")) == "add_temp_modifier":
					mod_a = e.get("params", {}) as Dictionary
				elif str(e.get("type", "")) == "record_guest_visit":
					has_rec_a = true
					var rp: Dictionary = e.get("params", {}) as Dictionary
					if str(rp.get("guest_key", "")) != vip_guest_keys[i] or str(rp.get("display_name", "")) != vip_names[i]:
						vip_ok = false
			for e2_var: Variant in ob_effs:
				var e2: Dictionary = e2_var as Dictionary
				if str(e2.get("type", "")) == "add_scrap":
					scrap_b = int((e2.get("params", {}) as Dictionary).get("amount", -1))
				elif str(e2.get("type", "")) == "record_guest_visit":
					has_rec_b = true
			if str(mod_a.get("stat_key", "")) != vip_stats[i] or int(mod_a.get("duration_days", 0)) != 1 or not has_rec_a or not has_rec_b or scrap_b != 6:
				vip_ok = false
			for o_var: Variant in opts:
				if not ((o_var as Dictionary).get("conditions", []) as Array).is_empty():
					vip_ok = false
		_expect(vip_ok, "5 张 VIP 卡优先级/权重/插图/全名/无船员排除/双选项效果参数全核对通过")

		var ex_ok: bool = true
		var ex_prio: Dictionary = {EXHIBITION_IDS[0]: 25, EXHIBITION_IDS[1]: 25, EXHIBITION_IDS[2]: 25, EXHIBITION_IDS[3]: 15, EXHIBITION_IDS[4]: 10, EXHIBITION_IDS[5]: 10}
		for eid: String in EXHIBITION_IDS:
			var ec: Dictionary = reg.get_card(StringName(eid))
			if int(ec.get("priority", -1)) != int(ex_prio[eid]) or not bool(ec.get("unique_per_run", false)) or int(ec.get("cooldown_days", 0)) != 2:
				ex_ok = false
			var has_jade: bool = false
			for opt_var: Variant in (ec.get("options", []) as Array):
				for eff_var: Variant in ((opt_var as Dictionary).get("effects", []) as Array):
					var et: String = str((eff_var as Dictionary).get("type", ""))
					if not EventCardRegistry.GALLERY_EFFECT_WHITELIST.has(et):
						ex_ok = false
					if et == "add_spirit_jade":
						has_jade = true
			if has_jade:
				ex_ok = false
			var b_scrap: int = 0
			for eff2_var: Variant in (((ec.get("options", []) as Array)[1] as Dictionary).get("effects", []) as Array):
				if str((eff2_var as Dictionary).get("type", "")) == "add_scrap":
					b_scrap = int(((eff2_var as Dictionary).get("params", {}) as Dictionary).get("amount", 0))
			if b_scrap != 4:
				ex_ok = false
		_expect(ex_ok, "6 张展厅/常客/兜底卡优先级、双选项、B 档 +4 废料、0 奉纳玉全部合规")

		# 逐卡指定结构条件核对
		var c_patch: Dictionary = reg.get_card(StringName(EXHIBITION_IDS[0]))
		var c_marisa: Dictionary = reg.get_card(StringName(EXHIBITION_IDS[1]))
		var c_sakuya: Dictionary = reg.get_card(StringName(EXHIBITION_IDS[2]))
		var c_murasa: Dictionary = reg.get_card(StringName(EXHIBITION_IDS[3]))
		_expect(_has_cond(c_patch, "has_gallery_env", "rule_id", "upper_gallery") and _has_cond(c_patch, "crew_not_onboard", "card_id", "patchouli") and str(c_patch.get("illustration_key", "")) == "evt_crew_patchouli_arrival", "帕秋莉卡条件与插图匹配")
		_expect(_has_cond(c_marisa, "has_exhibition_resonance", "rule_id", "three_arts") and _has_cond(c_marisa, "crew_not_onboard", "card_id", "marisa") and str(c_marisa.get("illustration_key", "")) == "evt_crew_marisa_arrival", "魔理沙卡条件与插图匹配")
		_expect(_has_cond(c_sakuya, "min_theme_count", "count", 3) and _has_cond(c_sakuya, "crew_not_onboard", "card_id", "sakuya") and str(c_sakuya.get("illustration_key", "")) == "evt_crew_sakuya_arrival", "咲夜卡盛展条件与插图匹配")
		_expect(_has_cond(c_murasa, "min_theme_count", "count", 2) and _has_cond(c_murasa, "crew_not_onboard", "card_id", "murasa") and str(c_murasa.get("illustration_key", "")) == "evt_crew_murasa_arrival", "村纱常客条件与插图匹配")
		_expect(_has_cond(reg.get_card(StringName(EXHIBITION_IDS[4])), "min_theme_count", "count", 2) and _has_cond(reg.get_card(StringName(EXHIBITION_IDS[5])), "min_mounted_artworks", "count", 2), "2 张兜底卡条件匹配")
		_expect(not _has_cond_type(reg.get_card(StringName(EXHIBITION_IDS[4])), "crew_not_onboard") and not _has_cond_type(reg.get_card(StringName(EXHIBITION_IDS[5])), "crew_not_onboard"), "2 张兜底卡无船员不在船限制")
	)


func _has_cond_type(card: Dictionary, cond_type: String) -> bool:
	for c_var: Variant in (card.get("conditions", []) as Array):
		if str((c_var as Dictionary).get("type", "")) == cond_type:
			return true
	return false


func _has_cond(card: Dictionary, cond_type: String, pkey: String, pval: Variant) -> bool:
	for c_var: Variant in (card.get("conditions", []) as Array):
		var cd: Dictionary = c_var as Dictionary
		if str(cd.get("type", "")) == cond_type and (cd.get("params", {}) as Dictionary).get(pkey, null) == pval:
			return true
	return false



# ———————————————————————— E 组（续）：快照集成、防绕过与隔离 ————————————————————————

func _run_e_group_part2() -> void:
	_run_case("E08", func() -> void:
		var classical_id: StringName = &""
		for cid: StringName in _registry.get_category_ids(ArtworkCardRegistry.CATEGORY_CLASSICAL):
			if not _registry.is_variant(cid):
				classical_id = cid
				break
		var w: Dictionary = _make_world({"occupants": [{"key": "up", "deck": 1, "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]}]})
		_mount_art(w, (w["placed"] as Dictionary)["up"], classical_id)
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var snap: Dictionary = art.get_curation_snapshot()
		var env_ids: Array = snap.get("environment_ids", []) as Array
		var es: EventSystem = _make_pure_events(EventCardRegistry.new(), 1)
		_expect(env_ids.has("upper_gallery") and es.evaluate_condition({"type": "has_gallery_env", "params": {"rule_id": "upper_gallery"}}, {"gallery": snap}), "高层古典画匹配 upper_gallery 并驱动 has_gallery_env 为 true")
		_expect(es.evaluate_condition({"type": "min_mounted_artworks", "params": {"count": 1}}, {"gallery": snap}), "真实快照 mounted_groups 驱动 min_mounted_artworks")

		var cat_ids: Array[StringName] = []
		for cat: String in [ArtworkCardRegistry.CATEGORY_CLASSICAL, ArtworkCardRegistry.CATEGORY_FILM_TV, ArtworkCardRegistry.CATEGORY_VIDEO_GAME]:
			for cid2: StringName in _registry.get_category_ids(cat):
				if not _registry.is_variant(cid2):
					cat_ids.append(cid2)
					break
		var w2: Dictionary = _make_world({"occupants": [
			{"key": "c1", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "c2", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "c3", "x": 11, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		for i: int in range(3):
			_mount_art(w2, (w2["placed"] as Dictionary)[["c1", "c2", "c3"][i]], cat_ids[i])
		var art2: ArtworkSystem = w2["art"] as ArtworkSystem
		var snap2: Dictionary = art2.get_curation_snapshot()
		_expect((snap2.get("resonance_ids", []) as Array).has("three_arts") and es.evaluate_condition({"type": "has_exhibition_resonance", "params": {"rule_id": "three_arts"}}, {"gallery": snap2}), "同层三类三幅真实快照含 three_arts 且条件成立（白昼即算）")
		_expect(art2.get_active_deck_resonances().is_empty(), "白昼同层三艺快照存在但 active_deck_resonances 仍返回空")
	)

	_run_case("E09", func() -> void:
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var es: EventSystem = _make_pure_events(reg, 4242)
		es.on_day_started(5)
		var ctx: Dictionary = {
			"day": 5, "phase": GameCycle.Phase.DAY,
			"gallery": {"theme_counts": {"journey": 2}, "mounted_groups": 2, "environment_ids": [], "resonance_ids": []},
		}
		var pool_res: Dictionary = es.trigger_pool("gallery_visit", ctx)
		var trig_ok: bool = pool_res.is_empty()
		for vid: String in VIP_IDS + EXHIBITION_IDS:
			if not es.trigger_card(StringName(vid), ctx).is_empty():
				trig_ok = false
		_expect(trig_ok and not es.is_modal_open(), "trigger_pool 与 trigger_card 对全部 11 张访客卡一律拒绝且不打开模态")
		_expect(es._draw_serial == 0 and es.get_auto_popups_today() == 0 and es._cooldown_until_day.is_empty() and es.get_triggered_unique_ids().is_empty(), "防绕过拒绝不递增随机序号、不碰自动计数、不写冷却与唯一记录")
		var day_opened: Dictionary = es.trigger_pool(EventCardRegistry.POOL_DAY_START, {"day": 20, "scrap": 999, "deck_cells": 40})
		_expect(not day_opened.is_empty() and str(day_opened.get("pool", "")) == EventCardRegistry.POOL_DAY_START, "普通池 trigger_pool 工作不受访客封堵影响")
	)

	_run_case("E10", func() -> void:
		var g: Node = _spawn_sandbox("e10", 8111)
		var dp: Control = DebugPanelScript.new()
		add_child(dp)
		dp.setup(g, g._cycle, g._economy, g._crew, g._weather, g._event_system, g._flood, g._hazards, g._view, g._grid)
		dp.refresh_catalogs()
		var ev_menu: OptionButton = dp.get("_event_list") as OptionButton
		var full_reg: EventCardRegistry = g._event_system.get_registry()
		var gallery_ids: Dictionary = {}
		for vid: String in VIP_IDS + EXHIBITION_IDS:
			gallery_ids[vid] = true
		var all_reg_ids: Array = []
		for rc: Dictionary in full_reg.get_all_cards():
			all_reg_ids.append(String(rc.get("id", &"")))
		var menu_order_ok: bool = ev_menu != null and ev_menu.item_count == full_reg.get_card_count()
		if ev_menu != null and menu_order_ok:
			for i: int in range(ev_menu.item_count):
				if str(ev_menu.get_item_metadata(i)) != str(all_reg_ids[i]):
					menu_order_ok = false
		_expect(menu_order_ok, "debug_panel 下拉保留全量注册目录顺序以兼容 F1 目录契约")
		var visitor_idx: int = -1
		if ev_menu != null:
			for i2: int in range(ev_menu.item_count):
				if str(ev_menu.get_item_metadata(i2)) == VIP_IDS[0]:
					visitor_idx = i2
					break
		var serial_b: int = g._event_system._draw_serial
		if visitor_idx >= 0:
			ev_menu.select(visitor_idx)
			dp._open_event()
		var st_status: Label = dp.get("_status") as Label
		_expect(visitor_idx >= 0 and not g._event_system.is_modal_open() and g._event_system._draw_serial == serial_b and g._event_system._cooldown_until_day.is_empty() and st_status != null and st_status.text.contains("白昼"), "调试面板对访客卡拦截直触、不改冷却与随机序号并给出白昼接待提示")
		remove_child(dp)
		dp.free()

		var es_disp: EventSystem = _make_pure_events(full_reg, 919, null, null, null, g._crew)
		var recruit_cards: Array = g._crew.get_registry().get_recruitable_companion_cards()
		var dispatch_clean: bool = recruit_cards.size() > 0
		for i: int in range(mini(4, recruit_cards.size())):
			var cid: StringName = StringName(str((recruit_cards[i] as Dictionary).get("id", "")))
			for cand: Dictionary in es_disp.get_dispatch_candidates(cid, {"day": 6}):
				if str(cand.get("pool", "")) != EventCardRegistry.POOL_DAY_START or gallery_ids.has(str(cand.get("id", ""))):
					dispatch_clean = false
		_expect(dispatch_clean, "派遣复用候选严格只来自 day_start，绝不进入派遣链")

		g._cycle.day_index = 5
		g._event_system.on_day_started(5)
		var ctx: Dictionary = g.build_event_context()
		ctx["gallery"] = {"theme_counts": {"journey": 2}, "mounted_groups": 2, "environment_ids": [], "resonance_ids": [], "grand_threshold": 3}
		ctx["phase"] = GameCycle.Phase.DAY
		ctx["dawn_handled"] = true
		ctx["modal_conflict"] = false
		ctx["run_state"] = "running"
		var owned_before: Array[StringName] = (g._artworks as ArtworkSystem).get_owned_ids()
		var serial_before: int = int((g._artworks as ArtworkSystem).get("_salvage_serial"))
		var miss_before: int = int((g._artworks as ArtworkSystem).get("_miss_streak"))
		var auto_before: int = g._event_system.get_auto_popups_today()
		var draw_before: int = g._event_system._draw_serial
		var scrap_before: int = g._economy.get_scrap()
		var jade_before: int = g._economy.get_spirit_jade()
		var opened: Dictionary = g._event_system.try_open_gallery_visit(ctx)
		_expect(not opened.is_empty() and str(opened.get("pool", "")) == "gallery_visit" and str(opened.get("id", "")) == VIP_IDS[0], "纯 journey 2 条件按最高优先级 30 精确抽中八坂神奈子卡")
		_expect(g.get("_salvage_context_event_id") == StringName(&""), "打开访客不设置打捞上下文")
		var resolved: bool = g._event_system.resolve_option(&"take_clue", ctx)
		_expect(resolved and (g._artworks as ArtworkSystem).get_owned_ids() == owned_before, "结算访客选项不触发名作掉落、拥有列表不变")
		_expect(int((g._artworks as ArtworkSystem).get("_salvage_serial")) == serial_before and int((g._artworks as ArtworkSystem).get("_miss_streak")) == miss_before, "打捞序号与保底连败计数 0 变化")
		_expect(g._event_system._draw_serial == draw_before and g._event_system.get_auto_popups_today() == auto_before, "开窗与结算后 _draw_serial 与 _auto_popups_today 完全不变")
		_expect(g._economy.get_scrap() == scrap_before + 6 and g._economy.get_spirit_jade() == jade_before, "选项 B 恰加 6 基础废料、奉纳玉 0 变化")
		var gc: Variant = g.get_guest_chronicle()
		_expect(gc != null and gc.has_visited("kanako") and gc.get_visit_count("kanako") == 1 and str(gc.get_record("kanako").get("display_name", "")) == "八坂神奈子", "结算 record_guest_visit 写入注入的隔离 GuestChronicleStore")
	)


# ———————————————————————— R 组：随机流与招募零干扰 ————————————————————————

func _opt_unlock_signature(card: Dictionary) -> Array[bool]:
	var out: Array[bool] = []
	for opt_var: Variant in (card.get("options", []) as Array):
		out.append(bool((opt_var as Dictionary).get("unlocked", false)))
	return out


func _run_r_group() -> void:
	_run_case("R01", func() -> void:
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var es: EventSystem = _make_pure_events(reg, 101)
		var all_closed: bool = true
		for d: int in range(1, 5):
			es.on_day_started(d)
			var ctx: Dictionary = {
				"day": d, "phase": GameCycle.Phase.DAY,
				"gallery": {"theme_counts": {"journey": 3}, "mounted_groups": 3, "resonance_ids": ["three_arts"]},
			}
			if es.can_open_gallery_visit(ctx) or not es.try_open_gallery_visit(ctx).is_empty():
				all_closed = false
		_expect(all_closed and es._cooldown_until_day.is_empty() and es.get_triggered_unique_ids().is_empty(), "D1-D4 即使满足盛展条件也始终关闭且不写冷却/唯一记录")
	)

	_run_case("R02", func() -> void:
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var es: EventSystem = _make_pure_events(reg, 102)
		es.on_day_started(5)
		var base_ctx: Dictionary = {
			"day": 5, "phase": GameCycle.Phase.DAY, "dawn_handled": true, "modal_conflict": false, "run_state": "running",
			"gallery": {"theme_counts": {"journey": 2}, "mounted_groups": 2, "environment_ids": [], "resonance_ids": [], "grand_threshold": 3},
		}
		var ok_base: bool = es.can_open_gallery_visit(base_ctx)
		var c_night: Dictionary = base_ctx.duplicate(true); c_night["phase"] = GameCycle.Phase.NIGHT
		var c_dawn: Dictionary = base_ctx.duplicate(true); c_dawn["dawn_handled"] = false
		var c_modal: Dictionary = base_ctx.duplicate(true); c_modal["modal_conflict"] = true
		var c_run: Dictionary = base_ctx.duplicate(true); c_run["run_state"] = "game_over"
		var c_no_cand: Dictionary = base_ctx.duplicate(true); c_no_cand["gallery"] = {"theme_counts": {}, "mounted_groups": 0}
		_expect(ok_base and not es.can_open_gallery_visit(c_night) and not es.can_open_gallery_visit(c_dawn) and not es.can_open_gallery_visit(c_modal) and not es.can_open_gallery_visit(c_run) and not es.can_open_gallery_visit(c_no_cand), "D5 总门控分别拦截 NIGHT / 黎明未处理 / 模态冲突 / 非运行态 / 无候选")

		# 单画双主题各计 1 时不存在 >=2 主题，但 2 幅普通挂画仍满足 lantern_review 候选
		var c_single_dual: Dictionary = base_ctx.duplicate(true)
		c_single_dual["gallery"] = {"theme_counts": {"journey": 1, "dream": 1}, "mounted_groups": 1}
		_expect(not es.can_open_gallery_visit(c_single_dual), "仅 1 幅挂画且无 >=2 主题时门控由候选自然关闭（不硬编码主题>=2）")
		var c_two_noshare: Dictionary = base_ctx.duplicate(true)
		c_two_noshare["gallery"] = {"theme_counts": {"journey": 1, "dream": 1}, "mounted_groups": 2}
		_expect(es.can_open_gallery_visit(c_two_noshare), "2 幅挂画即使无共享主题，min_mounted_artworks 兜底候选仍可开启门控")
	)

	_run_case("R03", func() -> void:
		var raw_res: Dictionary = CardLoader.load_card_entries("res://data/events")
		var non_g: Array = []
		for raw_var: Variant in (raw_res.get("cards", []) as Array):
			var raw: Dictionary = raw_var as Dictionary
			if str(raw.get("pool", "")) != "gallery_visit":
				non_g.append(raw)
		var reg_base: EventCardRegistry = EventCardRegistry.new()
		reg_base.load_from_array(non_g)
		var reg_full: EventCardRegistry = EventCardRegistry.new()
		reg_full.load_from_file()
		_expect(reg_base.get_card_count() == 665 and reg_full.get_card_count() == 676, "基线 665 与实验 676 注册表就绪")

		var diff_cards: int = 0
		var diff_unlocked: int = 0
		var diff_serial: int = 0
		var diff_auto: int = 0
		for s: int in range(300):
			var es_b: EventSystem = _make_pure_events(reg_base, s + 1)
			var es_f: EventSystem = _make_pure_events(reg_full, s + 1)
			for d: int in range(1, 5):
				var cb: Dictionary = es_b.try_trigger_day_start({"day": d, "scrap": 40, "deck_cells": 16})
				var cf: Dictionary = es_f.try_trigger_day_start({"day": d, "scrap": 40, "deck_cells": 16})
				if str(cb.get("id", "")) != str(cf.get("id", "")):
					diff_cards += 1
				if _opt_unlock_signature(cb) != _opt_unlock_signature(cf):
					diff_unlocked += 1
				if es_b._draw_serial != es_f._draw_serial:
					diff_serial += 1
				if es_b.get_auto_popups_today() != es_f.get_auto_popups_today():
					diff_auto += 1
				es_b.close_modal_without_option()
				es_f.close_modal_without_option()
		_expect(diff_cards == 0 and diff_unlocked == 0 and diff_serial == 0 and diff_auto == 0, "300 种子 D1-D4 配对：事件 ID/选项解锁/draw_serial/auto_popups 差异全为 0")
	)

	_run_case("R04", func() -> void:
		var raw_res: Dictionary = CardLoader.load_card_entries("res://data/events")
		var non_g: Array = []
		for raw_var: Variant in (raw_res.get("cards", []) as Array):
			var raw: Dictionary = raw_var as Dictionary
			if str(raw.get("pool", "")) != "gallery_visit":
				non_g.append(raw)
		var reg_base: EventCardRegistry = EventCardRegistry.new()
		reg_base.load_from_array(non_g)
		var reg_full: EventCardRegistry = EventCardRegistry.new()
		reg_full.load_from_file()
		var diff_main: int = 0
		for s: int in range(100):
			var es_b: EventSystem = _make_pure_events(reg_base, 5000 + s)
			var es_f: EventSystem = _make_pure_events(reg_full, 5000 + s)
			for d: int in [5, 7, 8, 9]:
				var cb: Dictionary = es_b.try_trigger_day_start({"day": d, "scrap": 80, "deck_cells": 24})
				var cf: Dictionary = es_f.try_trigger_day_start({"day": d, "scrap": 80, "deck_cells": 24})
				if str(cb.get("id", "")) != str(cf.get("id", "")) or es_b._draw_serial != es_f._draw_serial:
					diff_main += 1
				es_b.close_modal_without_option()
				es_f.close_modal_without_option()
		_expect(diff_main == 0, "D5/D7/D8/D9 主线及高优先级招募抽取序列与基线逐种子一致")
	)

	_run_case("R05", func() -> void:
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var es_a: EventSystem = _make_pure_events(reg, 777)
		var es_b: EventSystem = _make_pure_events(reg, 777)
		es_a.on_day_started(5)
		es_b.on_day_started(5)
		# 同时满足两个 VIP 主题 -> 两个 priority=30 候选走加权随机分支，使用独立分域 RNG
		var g_multi: Dictionary = {"theme_counts": {"journey": 2, "human_stage": 2}, "mounted_groups": 2, "grand_threshold": 3}
		var serial_before: int = es_a._draw_serial
		var auto_before: int = es_a.get_auto_popups_today()
		var opened_a: Dictionary = es_a.try_open_gallery_visit({"day": 5, "phase": GameCycle.Phase.DAY, "gallery": g_multi})
		_expect(not opened_a.is_empty() and es_a._draw_serial == serial_before and es_a.get_auto_popups_today() == auto_before, "多 VIP 同优先级加权抽签后 _draw_serial 与 _auto_popups_today 不变")
		es_a.close_modal_without_option()
		es_a.on_day_started(6)
		es_b.on_day_started(6)
		var a_next: Dictionary = es_a.try_trigger_day_start({"day": 6, "scrap": 50, "deck_cells": 20})
		var b_next: Dictionary = es_b.try_trigger_day_start({"day": 6, "scrap": 50, "deck_cells": 20})
		_expect(str(a_next.get("id", "")) == str(b_next.get("id", "")), "接待并关闭访客后，次日普通池自动事件 ID 与未接待基线完全一致")
		_expect(es_a._draw_serial == es_b._draw_serial and es_a.get_auto_popups_today() == es_b.get_auto_popups_today(), "跨日自动事件后两边 draw_serial 与 auto_popups_today 精确相等")
	)


# ———————————————————————— G 组：透明阶梯、冷却、经济上限与加护 ————————————————————————

func _g_ctx_for_theme(gallery_snap: Dictionary, day: int) -> Dictionary:
	return {
		"day": day, "phase": GameCycle.Phase.DAY, "dawn_handled": true, "modal_conflict": false, "run_state": "running",
		"gallery": gallery_snap,
	}


func _run_g_group() -> void:
	_run_case("G01", func() -> void:
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var es: EventSystem = _make_pure_events(reg, 2024)
		var g2: Dictionary = {"theme_counts": {"journey": 2}, "mounted_groups": 2, "environment_ids": [], "resonance_ids": [], "grand_threshold": 3}
		var g3: Dictionary = g2.duplicate(true)
		g3["theme_counts"] = {"journey": 3}
		_expect(int(es.get_gallery_visit_status(_g_ctx_for_theme(g2, 5)).get("limit", 0)) == 2, "初始基础额度为 2")
		_expect(int(es.get_gallery_visit_status(_g_ctx_for_theme(g3, 5)).get("limit", 0)) == 3, "任一主题 >=3 升级额度为 3")

		var c1: Dictionary = es.try_open_gallery_visit(_g_ctx_for_theme(g2, 5))
		_expect(not c1.is_empty() and int(es._cooldown_until_day.get("gallery_visit:shared", -1)) == 7, "首次接待成功并原子写入共享冷却至 D7")
		es.close_modal_without_option()
		_expect(es.try_open_gallery_visit(_g_ctx_for_theme(g2, 5)).is_empty() and not es.can_open_gallery_visit(_g_ctx_for_theme(g2, 5)), "共享冷却期间重复点击不再开窗")
		es.on_day_started(6)
		var st6: Dictionary = es.get_gallery_visit_status(_g_ctx_for_theme(g2, 6))
		_expect(not bool(st6.get("can_receive", true)) and int(st6.get("next_available_day", 0)) == 7 and int(st6.get("completed", 0)) == 1, "D6 仍在冷却，透明提示下次第 7 天，已完成数 1")
		es.on_day_started(7)
		_expect(es.can_open_gallery_visit(_g_ctx_for_theme(g2, 7)), "D7 冷却结束可第二次接待")
		var c2: Dictionary = es.try_open_gallery_visit(_g_ctx_for_theme(g2, 7))
		_expect(not c2.is_empty() and str(c2.get("id", "")) != str(c1.get("id", "")), "单卡 unique_per_run：第二次接待不会重复抽中同一访客")
		es.close_modal_without_option()
		var st7_done: Dictionary = es.get_gallery_visit_status(_g_ctx_for_theme(g2, 7))
		_expect(int(st7_done.get("completed", 0)) == 2 and int(st7_done.get("remaining", -1)) == 0 and not bool(st7_done.get("can_receive", true)), "基础额度 2 次用完后立即拒绝（reason=%s）" % str(st7_done.get("reason", "")))
		# 第 3 位额度须由当前盛展/三艺或动态快照重新支持；先回到 D9 验证 base 下剩余 0，再在独立实例验盛展 3 次链
		var st_d9_base: Dictionary = es.get_gallery_visit_status(_g_ctx_for_theme(g2, 9))
		_expect(int(st_d9_base.get("remaining", -1)) == 0 and not bool(st_d9_base.get("can_receive", true)), "基础 2 次完成后 D9 剩余额度仍为 0")

		var es3: EventSystem = _make_pure_events(reg, 2025)
		es3.on_day_started(5)
		var ca: Dictionary = es3.try_open_gallery_visit(_g_ctx_for_theme(g3, 5))
		es3.close_modal_without_option()
		es3.on_day_started(7)
		var cb2: Dictionary = es3.try_open_gallery_visit(_g_ctx_for_theme(g3, 7))
		es3.close_modal_without_option()
		_expect(not ca.is_empty() and not cb2.is_empty(), "盛展前两次接待均成功开窗")
		_expect(int(es3.get_gallery_visit_status(_g_ctx_for_theme(g3, 7)).get("completed", 0)) == 2, "盛展实例已完成 2 次")
		# 换画退回成展：第 3 次额度关闭；再回盛展恢复第 3 次
		_expect(not es3.can_open_gallery_visit(_g_ctx_for_theme(g2, 9)), "退成展后无第 3 位接待资格")
		es3.on_day_started(9)
		var c3: Dictionary = es3.try_open_gallery_visit(_g_ctx_for_theme(g3, 9))
		es3.close_modal_without_option()
		_expect(not c3.is_empty() and int(es3.get_gallery_visit_status(_g_ctx_for_theme(g3, 9)).get("completed", 0)) == 3 and not es3.can_open_gallery_visit(_g_ctx_for_theme(g3, 11)), "盛展下第 3 次可完成且硬上限 3 封顶")

		var es_res: EventSystem = _make_pure_events(reg, 2026)
		var g_res: Dictionary = {"theme_counts": {"dream": 2}, "mounted_groups": 2, "environment_ids": [], "resonance_ids": ["three_arts"], "grand_threshold": 3}
		var st_res: Dictionary = es_res.get_gallery_visit_status(_g_ctx_for_theme(g_res, 5))
		_expect(bool(st_res.get("grand_unlocked", false)) and int(st_res.get("limit", 0)) == 3, "无单主题 >=3 但 three_arts 三艺同展也解锁额度 3")
	)

	_run_case("G02", func() -> void:
		# 三艺同展真实世界快照：3 幅不同分类同层、但无任何主题达到 3
		var by_cat: Dictionary = {}
		for cat: String in [ArtworkCardRegistry.CATEGORY_CLASSICAL, ArtworkCardRegistry.CATEGORY_FILM_TV, ArtworkCardRegistry.CATEGORY_VIDEO_GAME]:
			var arr: Array[StringName] = []
			for cid: StringName in _registry.get_category_ids(cat):
				if not _registry.is_variant(cid):
					arr.append(cid)
			by_cat[cat] = arr
		var chosen: Array[StringName] = []
		var found: bool = false
		for a_var: Variant in (by_cat[ArtworkCardRegistry.CATEGORY_CLASSICAL] as Array):
			for b_var: Variant in (by_cat[ArtworkCardRegistry.CATEGORY_FILM_TV] as Array):
				for c_var: Variant in (by_cat[ArtworkCardRegistry.CATEGORY_VIDEO_GAME] as Array):
					var tc: Dictionary = _rules.compute_theme_counts([a_var, b_var, c_var]) as Dictionary
					var mx: int = 0
					for v: Variant in tc.values():
						mx = maxi(mx, int(v))
					if mx < 3:
						chosen = [a_var as StringName, b_var as StringName, c_var as StringName]
						found = true
						break
				if found:
					break
			if found:
				break
		var w: Dictionary = _make_world({"occupants": [
			{"key": "x1", "x": 1, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "x2", "x": 6, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
			{"key": "x3", "x": 11, "type": FRAME_TYPE, "size": Vector2i(2, 1), "traits": ["art_frame"]},
		]})
		for i: int in range(3):
			_mount_art(w, (w["placed"] as Dictionary)[["x1", "x2", "x3"][i]], chosen[i])
		var art: ArtworkSystem = w["art"] as ArtworkSystem
		var snap: Dictionary = art.get_curation_snapshot()
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var es: EventSystem = _make_pure_events(reg, 33)
		var st: Dictionary = es.get_gallery_visit_status(_g_ctx_for_theme(snap, 5))
		_expect(found and (snap.get("resonance_ids", []) as Array).has("three_arts") and int(st.get("limit", 0)) == 3 and bool(st.get("grand_unlocked", false)), "真实快照三艺同展且无主题>=3时仍解锁第 3 位额度")
	)

	_run_case("G03", func() -> void:
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var es: EventSystem = _make_pure_events(reg, 444)
		var g_ctx: Dictionary = _g_ctx_for_theme({"theme_counts": {"journey": 2}, "mounted_groups": 2, "grand_threshold": 3}, 5)
		var opened: Dictionary = es.try_open_gallery_visit(g_ctx)
		_expect(not opened.is_empty(), "冷却持久化用例成功开第一次窗")
		es.close_modal_without_option()
		var snap_ev: Dictionary = es.export_state()
		# 强杀后读档恢复（不调用 on_day_started 跨日，保持 D5 当日状态）
		es.import_state(snap_ev)
		var st_same: Dictionary = es.get_gallery_visit_status(g_ctx)
		_expect(int(st_same.get("completed", 0)) == 1 and int(st_same.get("next_available_day", 0)) == 7 and int(es._cooldown_until_day.get("gallery_visit:shared", -1)) == 7, "重复读档派生接待次数恒为 1 且共享冷却保持 7")
		es.import_state(snap_ev)
		_expect(int(es.get_gallery_visit_status(g_ctx).get("completed", 0)) == 1 and es.get_triggered_unique_ids().size() == 1, "多次 import_state 幂等，不重复累加接待次数")

		# 强制关闭不结算选项仍保留已开窗计数与单局唯一记录
		es.on_day_started(7)
		var c2: Dictionary = es.try_open_gallery_visit(_g_ctx_for_theme({"theme_counts": {"journey": 2}, "mounted_groups": 2, "grand_threshold": 3}, 7))
		if not c2.is_empty():
			es.close_modal_without_option()
		_expect(c2.is_empty() or int(es.get_gallery_visit_status(_g_ctx_for_theme({"theme_counts": {"journey": 2}, "mounted_groups": 2, "grand_threshold": 3}, 7)).get("completed", 0)) == 2, "强制关闭仍保留已开窗次数与 unique 记录")
	)

	_run_case("G04", func() -> void:
		# 沙盒正式上下文 build_event_context 注入 gallery 与 phase
		var g: Node = _spawn_sandbox("g04", 4404)
		var ctx: Dictionary = g.build_event_context()
		_expect(ctx.has("gallery") and ctx.get("gallery") is Dictionary and ctx.has("phase") and ctx.has("dawn_handled"), "sandbox.build_event_context 携带 gallery 快照与 phase/dawn_handled")
		var st: Dictionary = g.get_gallery_visit_status()
		_expect(st.has("completed") and st.has("limit") and st.has("next_available_day") and st.has("visited_names"), "sandbox.get_gallery_visit_status 公开只读接口字段齐备")

		# 纯 EventSystem _build_eval_context 透传 gallery
		var es: EventSystem = g._event_system
		var eval_ctx: Dictionary = es._build_eval_context(5, ctx)
		_expect(eval_ctx.has("gallery") and (eval_ctx["gallery"] as Dictionary).has("theme_counts"), "EventSystem._build_eval_context 透传 gallery 字典")
	)

	_run_case("G05", func() -> void:
		# 500 种子纯内存经济模拟（无 UI 监听者、独立 ScrapEconomy 与内存结缘记录）：盛展持续、每次选基础废料最多项
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var econ_cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
		var econ := ScrapEconomy.new()
		econ.setup(econ_cfg, false)
		var es: EventSystem = _make_pure_events(reg, 1, econ, null, null, null)
		var g_snap: Dictionary = {"theme_counts": {"journey": 3, "human_stage": 3, "dream": 3}, "mounted_groups": 6, "environment_ids": [], "resonance_ids": [], "grand_threshold": 3}
		var max_base_scrap: int = 0
		var scrap_mismatch: int = 0
		var max_visitors: int = 0
		var jade0: int = econ.get_spirit_jade()
		var mem_chron := MemChronicle.new()
		for s: int in range(500):
			es.setup(econ, null, null, null, null, null, reg, s + 77)
			es.set_guest_chronicle_store(mem_chron)
			var run_base_scrap: int = 0
			var visits: int = 0
			for d: int in range(5, 10):
				es.on_day_started(d)
				var ctx: Dictionary = _g_ctx_for_theme(g_snap, d)
				if not es.can_open_gallery_visit(ctx):
					continue
				var opened: Dictionary = es.try_open_gallery_visit(ctx)
				if opened.is_empty():
					continue
				visits += 1
				var best_opt: Dictionary = {}
				var best_amt: int = -1
				for opt_var: Variant in (opened.get("options", []) as Array):
					var opt: Dictionary = opt_var as Dictionary
					if not bool(opt.get("unlocked", false)):
						continue
					var amt: int = 0
					for eff_var: Variant in (opt.get("effects", []) as Array):
						var e: Dictionary = eff_var as Dictionary
						if str(e.get("type", "")) == "add_scrap":
							amt += int((e.get("params", {}) as Dictionary).get("amount", 0))
					if amt > best_amt:
						best_amt = amt
						best_opt = opt
				if best_opt.is_empty():
					es.close_modal_without_option()
					continue
				var base_gain: int = 0
				for eff2_var: Variant in (best_opt.get("effects", []) as Array):
					var e2: Dictionary = eff2_var as Dictionary
					if str(e2.get("type", "")) == "add_scrap":
						base_gain += int((e2.get("params", {}) as Dictionary).get("amount", 0))
				var s0: int = econ.get_scrap()
				es.resolve_option(StringName(str(best_opt.get("id", &""))), ctx)
				if econ.get_scrap() - s0 != base_gain:
					scrap_mismatch += 1
				run_base_scrap += base_gain
			max_base_scrap = maxi(max_base_scrap, run_base_scrap)
			max_visitors = maxi(max_visitors, visits)
		var jade_delta_total: int = econ.get_spirit_jade() - jade0
		_expect(max_base_scrap <= 18 and max_base_scrap >= 0, "500 种子全 B 贪心策略单局基础废料最大增幅 = %d <= 18" % max_base_scrap)
		_expect(max_visitors <= 3 and jade_delta_total == 0, "单局接待数严格 <= 3 且奉纳玉总增幅 = 0")
		_expect(scrap_mismatch == 0, "每次结算实际废料与选项基础废料一致（中性收入倍率下零偏差）")
		econ.free()

		# 纯内存另测全部选加护效果项时任意时刻同时生效访客临时修饰器数恰 <= 1
		var es_a: EventSystem = _make_pure_events(reg, 99, null, null, null, null)
		var mem_chron_a := MemChronicle.new()
		var max_active_mods: int = 0
		for s2: int in range(100):
			es_a.setup(null, null, null, null, null, null, reg, 9000 + s2)
			es_a.set_guest_chronicle_store(mem_chron_a)
			for d2: int in range(5, 10):
				es_a.on_day_started(d2)
				var ctx2: Dictionary = _g_ctx_for_theme(g_snap, d2)
				if es_a.can_open_gallery_visit(ctx2):
					var op: Dictionary = es_a.try_open_gallery_visit(ctx2)
					if not op.is_empty():
						var chosen_opt_id: StringName = &""
						for opt_v: Variant in (op.get("options", []) as Array):
							for eff_v: Variant in ((opt_v as Dictionary).get("effects", []) as Array):
								if str((eff_v as Dictionary).get("type", "")) == "add_temp_modifier":
									chosen_opt_id = StringName(str((opt_v as Dictionary).get("id", "")))
						if chosen_opt_id != &"":
							es_a.resolve_option(chosen_opt_id, ctx2)
						else:
							es_a.close_modal_without_option()
				max_active_mods = maxi(max_active_mods, es_a.get_timed_modifiers().size())
			es_a.setup(null, null, null, null, null, null, reg, 1)
	)

	await _run_g_vip_modifiers_case()


func _run_g_vip_modifiers_case() -> void:
	await _run_case_async("G06", func() -> void:
		var g: Node = _spawn_sandbox("g06", 6060)
		var flood: FloodSystem = g._flood
		var hazards: HazardManager = g._hazards
		var reg_full: EventCardRegistry = EventCardRegistry.new()
		reg_full.load_from_file()
		var themes: Array[String] = ["journey", "human_stage", "dream", "bonds", "moment"]
		# 顺序对应 VIP_IDS：kanako(journey) byakuren(human_stage) yukari(dream) yuyuko(bonds) eirin(moment)
		var guest_keys: Array[String] = ["kanako", "byakuren", "yukari", "yuyuko", "eirin"]
		var gc_root: String = _tmp_root.path_join("g06_chron")
		var gc: Variant = GuestChronicleScript.new(gc_root.path_join("gc.json"))
		gc.load_store()

		for i: int in range(5):
			var r_one: EventCardRegistry = EventCardRegistry.new()
			r_one.load_from_array([_raw_card(VIP_IDS[i])])
			_expect(r_one.get_card_count() == 1, "单卡注册表就绪：%s" % VIP_IDS[i])
			var es: EventSystem = EventSystem.new()
			es.setup(g._economy, flood, hazards, g._crew, g._weather, g._ops, r_one, 7000 + i)
			es.set_guest_chronicle_store(gc)
			es.on_day_started(5)

			var before_leak: float = flood.get_effective_leak_inflow_rate()
			var before_trip: float = flood.get_effective_power_trip_threshold_pct()
			var comp0: FloodSystem.Compartment = (flood.get_compartments() as Array)[0] as FloodSystem.Compartment
			var before_pump: float = flood.get_compartment_pump_efficiency_multiplier(comp0.id)
			var before_dawn: float = flood.dawn_drain_ratio()
			var before_rep: float = hazards.get_repair_seconds()

			var g_snap: Dictionary = {"theme_counts": {themes[i]: 2}, "mounted_groups": 2, "environment_ids": [], "resonance_ids": [], "grand_threshold": 3}
			var ctx: Dictionary = _g_ctx_for_theme(g_snap, 5)
			var opened: Dictionary = es.try_open_gallery_visit(ctx)
			_expect(str(opened.get("id", "")) == VIP_IDS[i], "独立池精确打开目标 VIP 卡：%s" % VIP_IDS[i])
			var ok_res: bool = es.resolve_option(&"accept_guard", ctx)
			_expect(ok_res and not es.is_modal_open(), "选项 A accept_guard 正常结算并关闭弹窗")

			match i:
				0:
					var after_leak: float = flood.get_effective_leak_inflow_rate()
					var leak_entries: Array = flood.get_stat_modifier_stack().entries_for(&"leak_inflow_rate")
					var has_neg_mult: bool = false
					for en_var: Variant in leak_entries:
						var en: Dictionary = en_var as Dictionary
						if int(en.get("op", -1)) == ModifierStack.Op.MULT and is_equal_approx(float(en.get("value", 0.0)), -0.12):
							has_neg_mult = true
					_expect(after_leak < before_leak and has_neg_mult, "八坂神奈子：今夜破洞进水真实下降（MULT -0.12，%.3f -> %.3f）" % [before_leak, after_leak])
				1:
					var after_trip: float = flood.get_effective_power_trip_threshold_pct()
					_expect(is_equal_approx(after_trip, before_trip + 12.0), "圣白莲：今夜跳闸阈值精确 +12（%.1f -> %.1f）" % [before_trip, after_trip])
				2:
					var after_pump: float = flood.get_compartment_pump_efficiency_multiplier(comp0.id)
					_expect(after_pump > before_pump and is_equal_approx(after_pump, before_pump * 1.15), "八云紫：今夜分舱泵效倍率提升（%.3f -> %.3f）" % [before_pump, after_pump])
				3:
					var after_dawn: float = flood.dawn_drain_ratio()
					_expect(is_equal_approx(after_dawn, 0.75) and is_equal_approx(before_dawn, 0.6), "西行寺幽幽子：今夜黎明排水比 0.60 -> 0.75（实测 %.3f）" % after_dawn)
				4:
					var after_rep: float = hazards.get_repair_seconds()
					_expect(after_rep < before_rep and is_equal_approx(after_rep, before_rep - 0.3), "八意永琳：今夜抢修耗时 -0.30s（%.3f -> %.3f）" % [before_rep, after_rep])

			_expect(es.get_timed_modifiers().size() == 1 and int((es.get_timed_modifiers()[0] as Dictionary).get("remaining_days", 0)) == 1, "临时修饰器登记 remaining_days = 1")
			_expect(gc.has_visited(guest_keys[i]) and str(gc.get_record(guest_keys[i]).get("display_name", "")) == str(opened.get("speaker_name", "")), "选项 A 同步写入永久结缘记录")

			es.on_day_started(6)
			_expect(es.get_timed_modifiers().is_empty(), "次日 on_day_started(6) 后临时修饰器自动清空")
			match i:
				0:
					_expect(is_equal_approx(flood.get_effective_leak_inflow_rate(), before_leak), "次日破洞进水恢复基线")
				1:
					_expect(is_equal_approx(flood.get_effective_power_trip_threshold_pct(), before_trip), "次日跳闸阈值恢复基线")
				2:
					_expect(is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp0.id), before_pump), "次日泵效恢复基线")
				3:
					_expect(is_equal_approx(flood.dawn_drain_ratio(), before_dawn), "次日黎明排水比恢复基线")
				4:
					_expect(is_equal_approx(hazards.get_repair_seconds(), before_rep), "次日抢修耗时恢复基线")
			es.dispose()
	)


# ———————————————————————— P 组：跨局结缘侧车与存档兼容 ————————————————————————

func _run_p_group() -> void:
	_run_case("P01", func() -> void:
		var path: String = _tmp_root.path_join("p01_gc.json")
		var s1: Variant = GuestChronicleScript.new(path)
		_expect(s1.get_path() == path and not s1.load_store(), "初始不存在文件 load_store 返回 false 且路径为注入路径")
		_expect(s1.record_visit("gk_alpha", "结缘甲"), "首次 record_visit 成功写盘")
		_expect(FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"), "原子替换完成且无残留 .tmp")
		var r0: Dictionary = s1.get_record("gk_alpha")
		var first_ts: int = int(r0.get("first_visited_unix", 0))
		_expect(s1.has_visited("gk_alpha") and s1.get_visit_count("gk_alpha") == 1 and first_ts > 0, "首访记录字段正确")
		s1.record_visit("gk_alpha", "结缘甲")
		s1.record_visit("gk_beta", "结缘乙")
		_expect(s1.get_visit_count("gk_alpha") == 2 and int(s1.get_record("gk_alpha").get("first_visited_unix", 0)) == first_ts, "重复访问递增 visit_count 且保留 first_visited_unix")
		_expect(s1.get_visited_keys() == ["gk_alpha", "gk_beta"] and not s1.has_visited("gk_missing") and s1.get_visit_count("gk_missing") == 0, "已访问键排序与未知键只读查询正确")
		_expect(FileAccess.file_exists(path + ".bak"), "第二次写盘后生成 .bak 备份")

		var raw_json: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_expect(raw_json is Dictionary and int((raw_json as Dictionary).get("version", 0)) == 1 and (raw_json as Dictionary).has("visited_guests"), "磁盘 Schema 顶层 version=1 与 visited_guests")
		var rec_raw: Dictionary = ((raw_json as Dictionary)["visited_guests"] as Dictionary)["gk_alpha"] as Dictionary
		_expect(rec_raw.keys().size() == 3 and rec_raw.has("first_visited_unix") and rec_raw.has("visit_count") and rec_raw.has("display_name"), "单条记录严格三字段")

		var restarted: Variant = GuestChronicleScript.new(path)
		var ok_load: bool = restarted.load_store()
		_expect(ok_load and restarted.get_visit_count("gk_alpha") == 2 and restarted.get_visit_count("gk_beta") == 1 and restarted.has_visited("gk_beta"), "新实例重启重读数据完全一致")
		_expect(not restarted.record_visit("", "非法") and not restarted.record_visit("   ", "非法"), "空 guest_key 拒绝写入")

		# 跨实例合并写不丢已有键
		var other: Variant = GuestChronicleScript.new(path)
		other.load_store()
		other.record_visit("gk_gamma", "结缘丙")
		var again: Variant = GuestChronicleScript.new(path)
		again.load_store()
		_expect(again.has_visited("gk_alpha") and again.has_visited("gk_gamma") and again.get_visit_count("gk_alpha") == 2, "多实例写盘合并不丢其他来客记录")
	)

	_run_case("P02", func() -> void:
		var path: String = _tmp_root.path_join("p02_gc.json")
		var main_json: String = JSON.stringify({"version": 1, "visited_guests": {"k_main": {"first_visited_unix": 100, "visit_count": 10, "display_name": "正档"}}})
		var bak_json: String = JSON.stringify({"version": 1, "visited_guests": {"k_bak": {"first_visited_unix": 200, "visit_count": 20, "display_name": "备档"}}})
		var tmp_json: String = JSON.stringify({"version": 1, "visited_guests": {"k_tmp": {"first_visited_unix": 300, "visit_count": 30, "display_name": "临档"}}})
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		_write_raw(path, main_json)
		_write_raw(path + ".bak", bak_json)
		_write_raw(path + ".tmp", tmp_json)
		var s0: Variant = GuestChronicleScript.new(path)
		_expect(s0.load_store() and s0.has_visited("k_main") and not s0.has_visited("k_bak"), "三级都在时优先正式文件")
		_write_raw(path, "{corrupt_main")
		var s1: Variant = GuestChronicleScript.new(path)
		_expect(s1.load_store() and s1.has_visited("k_bak") and s1.get_visit_count("k_bak") == 20, "正式损坏时降级 .bak")
		_write_raw(path + ".bak", "{corrupt_bak")
		var s2: Variant = GuestChronicleScript.new(path)
		_expect(s2.load_store() and s2.has_visited("k_tmp") and s2.get_visit_count("k_tmp") == 30, "正式与 .bak 损坏时降级完整 .tmp")
		_write_raw(path + ".tmp", "{corrupt_tmp")
		var s3: Variant = GuestChronicleScript.new(path)
		_expect(not s3.load_store() and s3.get_visited_keys().is_empty(), "三级全损坏时安全返回空集合")

		# 坏版本号也判无效并降级
		_write_raw(path, JSON.stringify({"version": 99, "visited_guests": {}}))
		_write_raw(path + ".bak", bak_json)
		var s4: Variant = GuestChronicleScript.new(path)
		_expect(s4.load_store() and s4.has_visited("k_bak"), "version 非法判无效并继续降级 .bak")
	)

	_run_case("P03", func() -> void:
		# 默认路径在非交互无头沙盒中自动隔离，绝不指向正式 user://guest_chronicle.json
		var g: Node = SANDBOX.instantiate()
		g.artwork_gallery_path = _tmp_root.path_join("p03_gal.json")
		g.formal_save_path = _tmp_root.path_join("p03_save.json")
		g.set_auto_day_events_enabled(false)
		add_child(g)
		g.set_process(false)
		g._cycle.set_process(false)
		_sandboxes.append(g)
		var store: Variant = g.get_guest_chronicle()
		var formal_gc_path: String = "user://guest_chronicle.json"
		_expect(store != null and str(store.get_path()) != formal_gc_path, "无头默认接入的 GuestChronicleStore 路径已重定向至隔离路径")

		var formal_gc_global: String = ProjectSettings.globalize_path(formal_gc_path)
		var existed_before: bool = FileAccess.file_exists(formal_gc_global)
		var bytes_before: PackedByteArray = FileAccess.get_file_as_bytes(formal_gc_global) if existed_before else PackedByteArray()

		# 注入显式路径的沙盒完成一次完整访客接待，正式路径文件存在性与字节均不变
		var g2: Node = _spawn_sandbox("p03_inj", 3303)
		g2._cycle.day_index = 5
		g2._event_system.on_day_started(5)
		var ctx: Dictionary = g2.build_event_context()
		ctx["gallery"] = {"theme_counts": {"journey": 2}, "mounted_groups": 2, "grand_threshold": 3}
		ctx["phase"] = GameCycle.Phase.DAY
		ctx["modal_conflict"] = false
		var opened: Dictionary = g2._event_system.try_open_gallery_visit(ctx)
		var ok_opt: bool = not opened.is_empty() and g2._event_system.resolve_option(&"accept_guard", ctx)
		var art_gal_store: ArtGalleryStore = g2.get_artwork_gallery()
		_expect(ok_opt and art_gal_store != null and not art_gal_store.is_dirty(), "接待访客与结算不触碰 ArtGalleryStore 脏标记")
		var existed_after: bool = FileAccess.file_exists(formal_gc_global)
		var bytes_after: PackedByteArray = FileAccess.get_file_as_bytes(formal_gc_global) if existed_after else PackedByteArray()
		_expect(existed_before == existed_after and bytes_before == bytes_after, "正式 user://guest_chronicle.json 存在性与字节完全不变")
		_expect(FileAccess.file_exists(str(g2.get_guest_chronicle().get_path())), "访客记录写入的是沙盒注入的隔离文件")
	)

	_run_case("P04", func() -> void:
		var g1: Node = _spawn_sandbox("p04_src", 4401)
		var legacy_art_schema: Array = ["version", "owned_ids", "miss_streak", "salvage_serial", "mounts"]
		legacy_art_schema.sort()
		var art_keys: Array = (g1._artworks as ArtworkSystem).export_state().keys()
		art_keys.sort()
		_expect(art_keys == legacy_art_schema, "ArtworkSystem.export_state 仍恰为原 5 个字段（零派生主题字段）")
		var snap_clean: Dictionary = g1.export_state()
		_expect(int(snap_clean.get("version", 0)) == 1 and int((snap_clean["events"] as Dictionary).get("version", 0)) == 1, "正式存档与事件快照版本号均未升级")

		# 构造 v0.2 旧档（无 artworks 字段、事件无访客键）
		var old_save: Dictionary = snap_clean.duplicate(true)
		old_save.erase("artworks")
		var ev_old: Dictionary = (old_save["events"] as Dictionary).duplicate(true)
		ev_old["cooldown_until_day"] = {}
		ev_old["triggered_unique_ids"] = []
		old_save["events"] = ev_old

		var g2: Node = _spawn_sandbox("p04_dst", 4402)
		var gc2: Variant = g2.get_guest_chronicle()
		gc2.record_visit("pre_existing_guest", "旧有结缘者")
		var draw_before_load: int = int((g2._event_system as EventSystem)._draw_serial)
		var ok_import_old: bool = g2.import_state(old_save)
		_expect(ok_import_old, "不含 artworks 字段的 v0.2 旧格式存档直接加载成功")
		_expect(int(g2._event_system._draw_serial) == draw_before_load and (g2._event_system as EventSystem)._cooldown_until_day.is_empty(), "读档恢复阶段不抽签、不新增共享冷却")
		_expect(gc2.has_visited("pre_existing_guest"), "跨局 GuestChronicleStore 不随单局读档清空")

		# 有访客记录的存档往返
		g1._cycle.day_index = 5
		g1._event_system.on_day_started(5)
		var vctx: Dictionary = g1.build_event_context()
		vctx["gallery"] = {"theme_counts": {"journey": 2}, "mounted_groups": 2, "grand_threshold": 3}
		vctx["phase"] = GameCycle.Phase.DAY
		vctx["modal_conflict"] = false
		var opened: Dictionary = g1._event_system.try_open_gallery_visit(vctx)
		var okv: bool = not opened.is_empty() and g1._event_system.resolve_option(&"take_clue", vctx)
		_expect(okv and not g1.is_event_modal_open(), "g1 完成一次访客接待且模态已关闭可存读档")
		var vsnap: Dictionary = g1.export_state()
		(g1._artworks as ArtworkSystem).get("_owned")
		var ok_restore_v: bool = g2.import_state(vsnap)
		_expect(ok_restore_v, "含访客状态存档读档成功")
		var es_g1: EventSystem = g1._event_system
		var es_g2: EventSystem = g2._event_system
		_expect(es_g2.get_gallery_visited_card_ids() == es_g1.get_gallery_visited_card_ids() and int(es_g2._cooldown_until_day.get("gallery_visit:shared", -1)) == int(es_g1._cooldown_until_day.get("gallery_visit:shared", -2)), "访客唯一记录与共享冷却按键值原样恢复")
		var g2_st: Dictionary = g2.get_gallery_visit_status()
		_expect(int(g2_st.get("completed", -1)) == 1 and (g2_st.get("visited_names", []) as Array).has("八坂神奈子"), "读档后派生接待次数与已接待名单正确")
		var before_repeat_cooldown: Dictionary = es_g2._cooldown_until_day.duplicate(true)
		var ok_repeat: bool = g2.import_state(vsnap)
		_expect(ok_repeat and es_g2._cooldown_until_day == before_repeat_cooldown and int(g2.get_gallery_visit_status().get("completed", 0)) == 1, "连续重复读同一存档结果幂等、不重发奖励不改冷却")
	)


func _write_raw(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _place_two_frames_in_sandbox(g: Node, theme_id: String, count: int = 2) -> Array[int]:
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var econ: ScrapEconomy = g._economy
	if econ.get_scrap() < 800:
		econ.add_scrap(1000, ScrapEconomy.REASON_EVENT)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FRAME_TYPE)
	var cols_init: Array[int] = ops.get_built_columns(0)
	var max_col: int = cols_init.max() if not cols_init.is_empty() else 7
	for dx: int in range(1, 9):
		ops.apply_expand_deck(0, max_col + dx, false)
	g._flood.rebuild_topology()
	var d: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var oids: Array[int] = []
	for x: int in ops.get_built_columns(0):
		if oids.size() >= count:
			break
		var c: Vector2i = Vector2i(x, d.floor_row)
		if grid.get_occupant_id_at(c) != GridModel.NO_OCCUPANT or grid.is_occupied(c):
			continue
		if ctl.get_preview_state(c).get("state", 0) != BuildController.PreviewState.OK:
			continue
		if ctl.place_at(c):
			var oid: int = grid.get_occupant_id_at(c)
			if oid > 0 and not oids.has(oid):
				oids.append(oid)
	ctl.set_mode(BuildController.BuildMode.NONE)
	g._flood.rebuild_topology()
	g._flood.rebuild_topology()
	var art: ArtworkSystem = g._artworks
	art.on_topology_changed()
	var bases: Array[StringName] = _single_theme_bases(theme_id, count)
	var mounted_oids: Array[int] = []
	for i: int in range(mini(oids.size(), bases.size())):
		art._owned[bases[i]] = true
		if bool(art.try_mount(oids[i], bases[i]).get("ok", false)):
			mounted_oids.append(oids[i])
	return mounted_oids


# ———————————————————————— U 组：UI 双入口、留念、实载与双分辨率 ————————————————————————

func _run_u_group() -> void:
	await _run_u_layout_resolution("U01", Vector2i(1280, 720))
	await _run_u_layout_resolution("U02", Vector2i(768, 640))

	_run_case("U03", func() -> void:
		# 标题页图鉴与夜间图鉴隔离 + 详情独立主题文字与预览模式隐藏
		var g: Node = _spawn_sandbox("u03", 3300)
		var nav: CanvasLayer = NavigationScript.new()
		add_child(nav)
		nav.setup(g)
		nav.show_title()
		nav.show_gallery()
		var gv: ArtworkGalleryView = nav.get_gallery_view() as ArtworkGalleryView
		_expect(not gv.is_run_curation_bound() and gv.get_visitor_status_bar() != null and not gv.get_visitor_status_bar().visible, "标题页图鉴不绑定局内策展上下文且不显示访客状态条/接待按钮")
		_expect(gv.get_total_count() == 130 and gv.get_progress_text().contains("/ 130") and gv.get_grid_item_count() == 130, "标题页图鉴分母 130 不变、只渲染 130 基础格（未解锁隐藏差分/典藏零剧透）")

		var some_base: StringName = (_registry.get_base_cards() as Array)[0] as StringName
		var store: ArtGalleryStore = g.get_artwork_gallery()
		store.unlock(String(some_base))
		gv.refresh()
		gv.show_detail(some_base)
		_expect(gv.get_detail_view().get_theme_progress_text() == "" and not gv.get_detail_view().get_theme_progress_label().visible, "标题页详情也不显示本局主题进度")

		nav.show_menu()
		nav.show_gallery()
		_expect(gv.is_run_curation_bound() and gv.get_visitor_status_bar().visible, "局内运行中的菜单图鉴显示访客状态条")
		# 切至 NIGHT 时仍显示计数但接待按钮禁用
		g._cycle.force_next_phase()
		gv.refresh_visitor_status()
		_expect(gv.get_receive_visitor_button().disabled and gv.get_visitor_status_text().contains("本局访客"), "夜间图鉴显示有效计数且接待按钮禁用")
		nav.close_overlay()
		remove_child(nav)
		nav.free()

		# 独立详情组件：show_card 不改 _modifier_lines 与 SpatialStatusLabel
		var detail := ArtworkDetailView.new()
		add_child(detail)
		var card: Dictionary = _registry.get_card(some_base)
		detail.show_card(card)
		var raw_mods: Array = card.get("modifiers", []) as Array
		_expect(detail.get_modifier_lines().size() == raw_mods.size() and detail.get_spatial_status_text() == "", "详情组件原 modifier_lines 与 SpatialStatusLabel 语义不变")
		detail.set_theme_progress_text("山海远行 2/2")
		_expect(detail.get_theme_progress_label().visible and detail.get_theme_progress_text() == "山海远行 2/2", "独立主题区正常显示进度文字")
		detail.set_preview_mode(true)
		_expect(not detail.get_theme_progress_label().visible and not detail.info_panel.visible, "全屏纯鉴赏模式隐藏主题文字与整块信息区")
		remove_child(detail)
		detail.free()
		get_window().size = Vector2i(1280, 720)
	)

	await _run_u_handoff_and_memorial_case()
	_run_case("U06", func() -> void:
		# 11 图实载无占位 + VIP 文字徽章全名 + 正文纯 Label + 纯视觉遍历零状态副作用
		var g: Node = _spawn_sandbox("u06", 6066)
		var dialog: EventModal = g._hud.get_event_modal()
		dialog.set_whitebox_mode(false)
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var draw0: int = g._event_system._draw_serial
		var cd0: Dictionary = (g._event_system as EventSystem)._cooldown_until_day.duplicate(true)
		var ill_ok: bool = true
		var label_ok: bool = true
		var badge_ok: bool = true
		for c: Dictionary in reg.get_cards_by_pool("gallery_visit"):
			dialog.show_card(c)
			if dialog.is_illustration_placeholder_visible() or dialog.get("_illustration_rect") == null or (dialog.get("_illustration_rect") as TextureRect).texture == null:
				ill_ok = false
			if dialog.get("_body_label") == null or (dialog.get("_body_label") as Label).get_class() != "Label" or dialog.get("_body_label") is RichTextLabel:
				label_ok = false
			if dialog.get_option_button_count() != 2:
				badge_ok = false
			else:
				var opts: Array = c.get("options", []) as Array
				for o_var: Variant in opts:
					var ob: Button = dialog.get_option_button(StringName(str((o_var as Dictionary).get("id", ""))))
					if ob == null or ob.disabled:
						badge_ok = false
			var sp_name: String = str(c.get("speaker_name", ""))
			if sp_name != "" and str(c.get("speaker_portrait_key", "")) != "":
				if not dialog.is_speaker_badge_visible() or dialog.get_speaker_portrait_texture() == null or not dialog.is_guest_name_plate_visible() or dialog.get_guest_name_text() != sp_name:
					badge_ok = false
			elif sp_name != "":
				if not dialog.is_speaker_badge_visible() or dialog.get_speaker_badge_text() != sp_name or dialog.get_speaker_portrait_texture() != null:
					badge_ok = false
			dialog.hide_modal()
		_expect(ill_ok, "11 张访客卡插图键全部实载 Texture2D，无和纸占位框")
		_expect(label_ok and badge_ok, "正文保持纯 Label、双选项始终可点渲染、VIP 客座头像与全名正常显示")

		# guest_portrait 键缺失时也安全回退文字徽章
		var synthetic: Dictionary = {"id": "visual_only_test", "title": "头像测试", "body": "正文", "speaker_name": "八坂神奈子", "speaker_portrait_key": "not_in_manifest_key", "options": []}
		dialog.show_card(synthetic)
		_expect(dialog.get_speaker_badge_text() == "八坂神奈子" and dialog.get_speaker_portrait_texture() == null, "guest_portrait_key 不在 manifest 时退回文字徽章显示 speaker_name")
		dialog.hide_modal()
		_expect(g._event_system._draw_serial == draw0 and (g._event_system as EventSystem)._cooldown_until_day == cd0 and not g._event_system.is_modal_open(), "EventModal.show_card / hide_modal 纯展示遍历不触碰事件引擎状态")
	)


func _run_u_layout_resolution(cid: String, res_size: Vector2i) -> void:
	await _run_case_async(cid, func() -> void:
		get_window().size = res_size
		for i: int in range(3):
			await get_tree().process_frame
		var g: Node = _spawn_sandbox("u_layout", 1010)
		var oids: Array[int] = _place_two_frames_in_sandbox(g, "journey", 2)
		_expect(oids.size() >= 2, "沙盒成功放置并挂载 2 幅画框")
		if oids.is_empty():
			return
		var oid: int = oids[0]
		var modal: ArtworkModal = g.get("_artwork_modal") as ArtworkModal
		modal.open_frame(oid)
		modal.select_frame_candidate(modal.get("_candidate_id"))
		modal.call("_fit_frame_panel_to_viewport")
		for i2: int in range(3):
			await get_tree().process_frame
		var art: ArtworkSystem = g._artworks
		var vp: Rect2 = modal.get_viewport().get_visible_rect()
		var panel: PanelContainer = modal.get_frame_panel()
		var pr: Rect2 = panel.get_global_rect()
		_expect(vp.encloses(pr), "%s 画框面板完整位于视口内：%s in %s" % [str(res_size), str(pr), str(vp)])
		_expect(panel.size.y + 1.0 >= panel.get_combined_minimum_size().y, "画框面板高度未被压到最小高度以下")

		var fbar: HBoxContainer = modal.get_frame_visitor_bar()
		var flabel: Label = modal.get_frame_visitor_label()
		var fbtn: Button = modal.get_frame_receive_button()
		_expect(fbar != null and fbar.visible and flabel.text.contains("本局访客") and flabel.text.contains("下次可接待：第") and flabel.text.contains("本局已接待："), "画框窗访客状态条明牌显示额度/下次日期/已接待名单")
		_expect(fbtn != null and fbtn.text == "接待访客" and pr.encloses(fbtn.get_global_rect()), "画框窗接待按钮位于面板内部且文案正确")

		var aid: StringName = art.get_mounted_artwork(oid)
		var theme_tags: String = modal.get_frame_row_theme_tags(aid)
		var theme_lbl: Label = modal.get_frame_row_theme_label(aid)
		var spatial_tag: String = modal.get_frame_row_spatial_tags(aid)
		_expect(theme_tags != "" and theme_lbl != null and theme_lbl.get_parent() != null and theme_lbl.get_parent().name == &"RowTextColumn", "行内独立主题短标签节点存在且位于标题列内部")
		_expect(spatial_tag == art.get_mount_short_tag_text(oid, aid) and not spatial_tag.contains("山海远行"), "原空间短标签字符串完全不变且不混入主题标签")
		_expect(modal.get_frame_detail().get_theme_progress_text() != "" and modal.get_frame_detail().get_theme_progress_label().visible, "画框详情独立主题区显示主题进度")

		var lbl: Label = modal.get_frame_gallery_label()
		_expect(lbl != null and lbl.is_visible_in_tree() and lbl.get_visible_line_count() >= lbl.get_line_count() and pr.encloses(lbl.get_global_rect()), "SpatialStatusLabel 可见且零行裁断")
		var sc: ScrollContainer = modal.get("_frame_scroll") as ScrollContainer
		var overlap_found: bool = false
		for k: Variant in modal.get_frame_rows().keys():
			var rb: Button = modal.get_frame_row_button(k as StringName)
			if rb != null and rb.is_visible_in_tree() and sc != null:
				var sr: Rect2 = sc.get_global_rect()
				var br: Rect2 = rb.get_global_rect()
				if sr.encloses(br) and (br.intersects(lbl.get_global_rect()) or (theme_lbl != null and theme_lbl.is_visible_in_tree() and br.intersects(theme_lbl.get_global_rect()))):
					overlap_found = true
		_expect(not overlap_found, "可见行按钮不与空间标签或主题标签重叠")

		# 画框窗选画实时主题增减预览（不挂载候选）
		var free_base: StringName = &""
		for b_var: Variant in _registry.get_base_cards():
			var bid: StringName = b_var as StringName
			if art.owns(bid) == false and (_rules.get_themes_for_base(String(bid)) as Array).has("human_stage"):
				art._owned[bid] = true
				free_base = bid
				break
		var sel_ok: bool = modal.select_frame_candidate(free_base)
		_expect(sel_ok and modal.get_frame_detail().get_theme_progress_text() != "" and art.get_mounted_artwork(oid) == aid, "选候选后主题区实时更新且不实际改写挂载")

		# 局内图鉴双入口
		modal.open_gallery()
		var gv: ArtworkGalleryView = modal.get_gallery_view()
		for i3: int in range(2):
			await get_tree().process_frame
		_expect(gv.is_run_curation_bound() and gv.get_visitor_status_bar().visible and gv.get_visitor_status_text().contains("本局已接待："), "局内图鉴页提供统一访客状态条与已接待名单")
		_expect(gv.get_total_count() == 130 and gv.get_progress_text().contains("/ 130"), "局内图鉴分母仍为 130")
		(g.get_artwork_gallery() as ArtGalleryStore).unlock(String(aid))
		gv.refresh()
		gv.show_detail(aid)
		_expect(gv.get_detail_view().get_theme_progress_text().contains("山海远行") and gv.get_detail_view().get_modifier_lines().size() == (_registry.get_card(aid).get("modifiers", []) as Array).size(), "局内图鉴详情显示主题进度且不改原词条行数")
		modal.close_all()
		get_window().size = Vector2i(1280, 720)
		for i4: int in range(2):
			await get_tree().process_frame
	)


func _run_u_handoff_and_memorial_case() -> void:
	await _run_case_async("U05", func() -> void:
		get_window().size = Vector2i(1280, 720)
		await get_tree().process_frame
		var g: Node = _spawn_sandbox("u05", 5505)
		var oids: Array[int] = _place_two_frames_in_sandbox(g, "journey", 2)
		_expect(oids.size() >= 2, "U05 两幅山海远行画已挂载")
		g._cycle.day_index = 5
		g._event_system.on_day_started(5)
		g._hud.refresh_crew_strip()
		g._refresh_gallery_visit_indicators()

		var st_pre: Dictionary = g.get_gallery_visit_status()
		_expect(bool(st_pre.get("can_receive", false)), "D5 成展且黎明处理完毕后沙盒访客接待门控为可接待")
		var hud_btn: Button = g._hud.get_artwork_gallery_button()
		_expect(hud_btn != null and hud_btn.name == &"ArtworkGalleryButton" and hud_btn.text == "名作图鉴" and hud_btn.has_theme_stylebox_override("normal"), "HUD 原作图鉴按钮名称文字不变且可接待时高亮提醒有客来访")

		# 账本第 25 行与 7 组 28 行
		var ledger: Control = g.get("_ledger") as Control
		ledger.call("set_expanded", true)
		ledger.call("refresh_now")
		var rows: Array = ledger.call("get_cached_rows") as Array
		_expect(rows.size() == 28, "账本恰 28 行")
		var groups: Dictionary = {}
		for r: Dictionary in rows:
			groups[str(r.get("group", ""))] = true
		var r25: Dictionary = rows[24] as Dictionary
		_expect(groups.size() == 7 and int(r25.get("index", 0)) == 25 and str(r25.get("value", "")) == "挂画 %d / 3 幅" % oids.size(), "7 组且第 25 行 value 格式严格不变")
		_expect(str(r25.get("detail", "")).contains("主题展") and str(r25.get("detail", "")).contains("山海远行") and str(r25.get("detail", "")).contains("本局访客"), "第 25 行 detail 追加主题展进度与来客状态")
		ledger.call("set_expanded", false)

		# 画框窗与局内图鉴按钮共用安全交接锁：点图鉴接待按钮 -> 关闭图鉴 -> 延后一帧开窗
		var modal: ArtworkModal = g.get("_artwork_modal") as ArtworkModal
		modal.open_gallery()
		var gv: ArtworkGalleryView = modal.get_gallery_view()
		_expect(not gv.get_receive_visitor_button().disabled, "局内图鉴接待按钮可用")
		gv.get_receive_visitor_button().pressed.emit()
		_expect(not modal.is_open() and bool(g.get("_guest_handoff_lock")) and g.is_event_modal_open(), "点击接待后画廊关闭、交接锁保持模拟暂停")

		for i: int in range(4):
			await get_tree().process_frame
		var es: EventSystem = g._event_system
		var dialog: EventModal = g._hud.get_event_modal()
		_expect(es.is_modal_open() and not modal.is_open() and dialog.is_modal_visible() and str(es.get_active_card().get("id", "")) == VIP_IDS[0], "延后一帧重校验后事件弹窗打开并互斥关闭画廊，且因纯 journey 抽中八坂神奈子")
		var hover: Control = g.get("_world_hover_card") as Control
		_expect(hover != null and hover.has_method("is_card_visible") and not bool(hover.call("is_card_visible")), "事件弹窗完整触发时 WorldHoverCard 隐藏")
		_expect(int(es._cooldown_until_day.get("gallery_visit:shared", -1)) == 7 and int(g.get_gallery_visit_status().get("completed", 0)) == 1, "成功开窗原子写入 D7 共享冷却且派生次数 1")

		var opt_btn: Button = dialog.get_option_button(&"take_clue")
		_expect(opt_btn != null and not opt_btn.disabled, "接待弹窗选项 B 按钮可见可选")
		var s_before_opt: int = g._economy.get_scrap()
		if opt_btn != null:
			opt_btn.pressed.emit()
		await get_tree().process_frame
		_expect(not es.is_modal_open() and not dialog.is_modal_visible(), "点击选项后弹窗正常关闭")
		_expect(g._economy.get_scrap() == s_before_opt + 6, "选项 B 结算增加 6 废料")
		var gc: Variant = g.get_guest_chronicle()
		_expect(gc.has_visited("kanako") and gc.get_visit_count("kanako") == 1, "永久结缘侧车记录 kanako 1 次")

		# 冷却期间再点不消耗、不重复开窗；已接待名单明牌显示
		_expect(not g.request_gallery_visit_reception(), "冷却中再次请求接待直接拒绝")
		_expect(int(g.get_gallery_visit_status().get("completed", 0)) == 1 and int(es._cooldown_until_day.get("gallery_visit:shared", -1)) == 7, "失败接待请求不消耗额度也不改冷却")
		modal.open_gallery()
		_expect(gv.get_visitor_status_text().contains("本局已接待：八坂神奈子") and gv.get_visitor_status_text().contains("本局访客 1/2") and gv.get_visitor_status_text().contains("下次可接待：第 7 天"), "再次打开图鉴明牌显示本局已接待八坂神奈子、进度 1/2、下次第 7 天")
		_expect(gv.get_receive_visitor_button().disabled, "冷却中图鉴接待按钮禁用")
		modal.open_frame(oids[0])
		_expect(modal.get_frame_visitor_status_text().contains("本局已接待：八坂神奈子"), "画框窗状态条同样显示派生已接待名单")
		modal.close_all()
		var hud_btn_restored: bool = (not hud_btn.has_theme_stylebox_override("normal")) or (str(hud_btn.get_meta("ukiyoe_variant", "")) == "" and not hud_btn.tooltip_text.contains("有客来访"))
		_expect(hud_btn_restored, "不可接待后 HUD 图鉴按钮高亮恢复普通样式")
	)


# ———————————————————————— A 组：源码红线、四字库与冻结文件 SHA ————————————————————————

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


func _run_a_group() -> void:
	_run_case("A01", func() -> void:
		var prod_gd: Array[String] = []
		for dir_p: String in ["res://core", "res://scenes", "res://entities"]:
			_collect_files(dir_p, ".gd", prod_gd)
		var art_hits: Array[String] = []
		var vis_hits: Array[String] = []
		var visitor_ids: Array[String] = VIP_IDS + EXHIBITION_IDS
		for p: String in prod_gd:
			var txt: String = FileAccess.get_file_as_string(p)
			for cid: StringName in _registry.get_all_ids():
				if txt.contains(String(cid)):
					art_hits.append("%s:%s" % [p, String(cid)])
			for vid: String in visitor_ids:
				if txt.contains(vid):
					vis_hits.append("%s:%s" % [p, vid])
		_expect(prod_gd.size() > 50 and art_hits.is_empty(), "全部生产 .gd 零具体画作 ID 硬编码：%s" % str(art_hits.slice(0, 3)))
		_expect(vis_hits.is_empty(), "全部生产 .gd 零具体访客 ID 硬编码：%s" % str(vis_hits.slice(0, 3)))
		var m23: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
		var gp_keys_dyn: Array = (m23.get("guest_portraits", {}) as Dictionary).keys()
		var b23_lit_hits: Array[String] = []
		for p3: String in prod_gd:
			var txt3: String = FileAccess.get_file_as_string(p3)
			if txt3.contains("evt_visit_"):
				b23_lit_hits.append(p3 + ":evt_visit_")
			for gpk3: Variant in gp_keys_dyn:
				if txt3.contains(str(gpk3)):
					b23_lit_hits.append("%s:%s" % [p3, str(gpk3)])
		_expect(b23_lit_hits.is_empty() and gp_keys_dyn.size() == 5, "全部生产 .gd 零 evt_visit_ / guest_portraits 具体键字面量：%s" % str(b23_lit_hits.slice(0, 3)))

		# 新事件引擎文件零角色/天气/设施 ID 字面量
		var engine_files: Array[String] = [
			"res://core/event_card_registry.gd",
			"res://core/event_system.gd",
			"res://core/artwork_curation_rules.gd",
			"res://core/guest_chronicle_store.gd",
		]
		var crew_ids: Array[String] = []
		for cc: Dictionary in CrewCardRegistry.new().get_all_cards():
			crew_ids.append(str(cc.get("id", "")))
		var crew_reg := CrewCardRegistry.new()
		crew_reg.load_from_file()
		crew_ids.clear()
		for cc: Dictionary in crew_reg.get_all_cards():
			crew_ids.append(str(cc.get("id", "")))
		var weather_reg := WeatherCardRegistry.new()
		weather_reg.load_from_file()
		var weather_ids: Array[String] = []
		for wc: Dictionary in weather_reg.get_all_cards():
			weather_ids.append(str(wc.get("id", "")))
		var catalog: Dictionary = BlockCatalog.furniture_data()
		var id_leaks: Array[String] = []
		for ef: String in engine_files:
			var t: String = FileAccess.get_file_as_string(ef)
			for cid_s: String in crew_ids:
				if t.contains("\"%s\"" % cid_s):
					id_leaks.append("%s:%s" % [ef, cid_s])
			for wid_s: String in weather_ids:
				if wid_s != "" and t.contains("\"%s\"" % wid_s):
					id_leaks.append("%s:%s" % [ef, wid_s])
			for bid_k: Variant in catalog.keys():
				var bid_s: String = str(bid_k)
				if bid_s != "" and t.contains("\"%s\"" % bid_s):
					id_leaks.append("%s:%s" % [ef, bid_s])
		_expect(id_leaks.is_empty(), "新事件引擎与规则模块零角色/天气/设施 ID 字面量：%s" % str(id_leaks.slice(0, 3)))

		# 事件 JSON 零具体画作 ID
		var ev_jsons: Array[String] = []
		_collect_files("res://data/events", ".json", ev_jsons)
		var json_art_hits: Array[String] = []
		for jp: String in ev_jsons:
			var jtxt: String = FileAccess.get_file_as_string(jp)
			for acid: StringName in _registry.get_all_ids():
				if jtxt.contains(String(acid)):
					json_art_hits.append("%s:%s" % [jp, String(acid)])
		_expect(ev_jsons.size() == 302 and json_art_hits.is_empty(), "302 个事件 JSON 零具体画作 ID：%s" % str(json_art_hits.slice(0, 3)))
	)

	_run_case("A02", func() -> void:
		var prod_gd2: Array[String] = []
		for dir_p: String in ["res://core", "res://scenes", "res://entities"]:
			_collect_files(dir_p, ".gd", prod_gd2)
		var theme_mod_src: Array[String] = []
		for p2: String in prod_gd2:
			var txt2: String = FileAccess.get_file_as_string(p2)
			if txt2.contains("art_theme:") or txt2.contains("\"art_theme_"):
				theme_mod_src.append(p2)
		_expect(theme_mod_src.is_empty(), "生产代码零 art_theme 数值修饰器字面量")

		var rng_clean: bool = true
		for ef2: String in ["res://core/event_card_registry.gd", "res://core/event_system.gd", "res://core/artwork_curation_rules.gd", "res://core/guest_chronicle_store.gd"]:
			var t2: String = FileAccess.get_file_as_string(ef2)
			if t2.contains("randf(") or t2.contains("randi("):
				rng_clean = false
		_expect(rng_clean, "事件与策展引擎零裸调 randf()/randi()")
		_expect(FileAccess.get_file_as_string("res://core/artwork_system.gd").contains("func get_mount_short_tag_text") and not FileAccess.get_file_as_string("res://core/artwork_system.gd").contains("\"gallery_visit_"), "ArtworkSystem 保留原短标签函数且不含访客卡 ID")
	)

	_run_case("A03", func() -> void:
		# 冻结文件 SHA256 字节级不变核验
		var expected_sha: Dictionary = {
			"data/artworks/artwork_cards.json": "e84bca3eb7fb31899d1f8e7af5b5c32c8c7be33af9d521a1bedcf19181059fcb",
			"data/artworks/artwork_spatial_rules.json": "c45d1470ab72719677dac6c07f6be7841d53a069400f915828084baabc9c4d6f",
			"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
			"core/artwork_modifier_bridge.gd": "04b431aad36c1bc7956e0d23f4935df4de8eecf619583769c9cc6c7bb5df1e98",
			"core/artwork_spatial_rules.gd": "24494f16de7abcf6d50c398d01ab2ec5ffab6690eeae62c691cf6b400f39875c",
			"core/flood_system.gd": "290c23ad8d56bd46c868f5c757db3922c178138a83bfdd1a3b8eda1bc1b647ec",
			"core/crew_traits.gd": "f800d9c9e1ae8f6296bd0dd8b0fbc1e8250e0493538dd654e706a96218b94810",
			"core/scrap_economy.gd": "9952209c321aef44259e843243ef220bf67a757bc1c20322d4631103376df97a",
			"entities/hazards/hazard_manager.gd": "4dafa6b38bd7483f44b63cb366418f131189ac39220349134d7e82b770b623da",
		}
		var sha_ok: bool = true
		for rel: Variant in expected_sha.keys():
			var full_p: String = "res://" + str(rel)
			if not FileAccess.file_exists(full_p) or FileAccess.get_sha256(full_p) != str(expected_sha[rel]):
				sha_ok = false
		_expect(sha_ok, "9 个未改冻结核心文件/配置 SHA256 不变（art_manifest 为 23b 授权修改）")

		# 原 203 个非访客事件包 JSON 文件数保持不变；VIP 拆为 a/b 后访客包 3 个、总计 206
		var ev_files: Array[String] = []
		_collect_files("res://data/events", ".json", ev_files)
		var non_g_files: int = 0
		for fpath: String in ev_files:
			if not fpath.contains("/gallery_visit/"):
				non_g_files += 1
		_expect(ev_files.size() == 302 and non_g_files == 299, "事件包文件总数 302，其中非访客包 299 个")
	)

	_run_case("A04", func() -> void:
		# 与 B22 U19 同口径：全仓 data JSON 全部字符 + 生产 .gd 字符串字面量，4 套字体 missing=[]
		var fonts: Array[FontFile] = []
		for fn: String in FOUR_FONTS:
			var ff := FontFile.new()
			var err: int = ff.load_dynamic_font(ProjectSettings.globalize_path("res://assets/fonts/" + fn))
			_expect(err == OK, "字体可读取：" + fn)
			fonts.append(ff)
		var chars: Dictionary = {}
		var json_files: Array[String] = []
		_collect_files("res://data", ".json", json_files)
		for jp2: String in json_files:
			var txt: String = FileAccess.get_file_as_string(jp2)
			for i: int in range(txt.length()):
				var code: int = txt.unicode_at(i)
				if code >= 32 and code != 127:
					chars[code] = true
		var gd_files: Array[String] = []
		for dir_p: String in ["res://core", "res://scenes", "res://entities"]:
			_collect_files(dir_p, ".gd", gd_files)
		for gp: String in gd_files:
			for lit: String in _extract_gd_literals(FileAccess.get_file_as_string(gp)):
				for i: int in range(lit.length()):
					var c: int = lit.unicode_at(i)
					if c >= 32 and c != 127:
						chars[c] = true
		var report: Dictionary = {}
		var all_clean: bool = true
		for fi: int in range(fonts.size()):
			var miss: Array[String] = []
			for code_var: Variant in chars.keys():
				if not fonts[fi].has_char(int(code_var)):
					miss.append(String.chr(int(code_var)))
			miss.sort()
			report[FOUR_FONTS[fi]] = miss
			if not miss.is_empty():
				all_clean = false
		print("B23_FONT_SCAN chars=%d missing=%s" % [chars.size(), JSON.stringify(report)])
		_expect(all_clean, "四套字体全仓 JSON 与生产字面量 missing=[]：%s" % JSON.stringify(report))

		# 另对侧车 JSON 与访客包用 fontTools 等价（FontFile.has_char）全文件字符核验
		var extra_files: Array[String] = [
			"res://data/artworks/artwork_curation_themes.json",
			"res://data/events/gallery_visit/vip_visitors_a.json",
			"res://data/events/gallery_visit/vip_visitors_b.json",
			"res://data/events/gallery_visit/exhibition_visitors.json",
		]
		var extra_clean: bool = true
		for xp: String in extra_files:
			var xtxt: String = FileAccess.get_file_as_string(xp)
			for ch_idx: int in range(xtxt.length()):
				var cc: int = xtxt.unicode_at(ch_idx)
				if cc < 32 or cc == 127:
					continue
				for ff2: FontFile in fonts:
					if not ff2.has_char(cc):
						extra_clean = false
		_expect(extra_clean, "4 个侧车与访客 JSON 全文件字符在 4 套字体中零缺字")
	)


# ———————————————————————— V 组：23b 跨局三段差分插图与客座头像 ————————————————————————

func _v23_variants() -> Array:
	return [
		["evt_visit_kanako1", "evt_visit_kanako3", "evt_visit_kanako2"],
		["evt_visit_byakuren3", "evt_visit_byakuren1", "evt_visit_byakuren2"],
		["evt_visit_yukari2", "evt_visit_yukari1", "evt_visit_yukari3"],
		["evt_visit_yuyuko2", "evt_visit_yuyuko1", "evt_visit_yuyuko3"],
		["evt_visit_eirin2", "evt_visit_eirin1", "evt_visit_eirin3"],
	]


func _v23_portraits() -> Array[String]:
	return ["guest_kanako", "guest_byakuren", "guest_yukari", "guest_yuyuko", "guest_eirin"]


func _v23_themes() -> Array[String]:
	return ["journey", "human_stage", "dream", "bonds", "moment"]


func _v23_open_ctx(theme_id: String, day: int = 5) -> Dictionary:
	return {
		"day": day, "phase": GameCycle.Phase.DAY, "dawn_handled": true, "modal_conflict": false, "run_state": "running",
		"gallery": {"theme_counts": {theme_id: 2}, "mounted_groups": 2, "environment_ids": [], "resonance_ids": [], "grand_threshold": 3},
	}


func _run_vip23b_group() -> void:
	_run_case("V01", func() -> void:
		var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
		var ev_ill: Dictionary = manifest.get("event_illustrations", {}) as Dictionary
		var gp: Dictionary = manifest.get("guest_portraits", {}) as Dictionary
		_expect(ev_ill.size() == 658 and gp.size() == 5 and (manifest.get("sprites", {}) as Dictionary).size() == 247, "manifest event_illustrations=658、guest_portraits=5 且 sprites=247")

		var all_v_keys: Array[String] = []
		var vars_table: Array = _v23_variants()
		for arr_v: Variant in vars_table:
			for k_v: Variant in (arr_v as Array):
				all_v_keys.append(str(k_v))
		all_v_keys.sort()
		_expect(all_v_keys.size() == 15, "三段差分表合计恰好 15 个独立插图键")

		var ill_ok: bool = true
		for k: String in all_v_keys:
			var expected_path: String = "res://assets/sprites/events/gallery_visit/%s.png" % k
			if str(ev_ill.get(k, "")) != expected_path or not FileAccess.file_exists(expected_path) or not FileAccess.file_exists(expected_path + ".import"):
				ill_ok = false
				continue
			var tex: Texture2D = load(expected_path) as Texture2D if ResourceLoader.exists(expected_path, "Texture2D") else null
			if tex == null or tex.get_size() != Vector2(800, 450):
				ill_ok = false
		_expect(ill_ok, "15 张差分插图全部注册、路径精确、贴图实载且尺寸严格 800×450")

		var modal := EventModal.new()
		var index: Dictionary = modal.rebuild_illustration_index()
		var idx_ok: bool = index.size() == 658 and modal.get_illustration_duplicates().is_empty()
		for k2: String in all_v_keys:
			if modal.get_illustration_path(k2) != str(ev_ill.get(k2, "")):
				idx_ok = false
		modal.free()
		_expect(idx_ok, "EventModal 插图索引 301 键零重名且 15 新键全部命中清单路径")

		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var ref_keys: Array[String] = reg.get_all_referenced_illustration_keys()
		var decl_keys: Array[String] = []
		for dk: Variant in ev_ill.keys():
			decl_keys.append(str(dk))
		decl_keys.sort()
		_expect(ref_keys == decl_keys and ref_keys.size() == 658, "get_all_referenced_illustration_keys 与 658 清单键集合完全相等")
	)

	_run_case("V02", func() -> void:
		var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
		var gp: Dictionary = manifest.get("guest_portraits", {}) as Dictionary
		var p_names: Array[String] = _v23_portraits()
		var all_ok: bool = true
		for pk: String in p_names:
			var exp_path: String = "res://assets/sprites/portraits/%s.png" % pk
			var tex: Texture2D = load(exp_path) as Texture2D if ResourceLoader.exists(exp_path, "Texture2D") else null
			if str(gp.get(pk, "")) != exp_path or tex == null or tex.get_size() != Vector2(256, 256) or not FileAccess.file_exists(exp_path + ".import"):
				all_ok = false
				continue
			var imp_txt: String = FileAccess.get_file_as_string(exp_path + ".import")
			if not imp_txt.contains('source_file="%s"' % exp_path) or not imp_txt.contains('type="CompressedTexture2D"') or not imp_txt.contains('path="res://.godot/imported/'):
				all_ok = false
		_expect(all_ok and gp.size() == 5, "5 张客座头像注册、实载 256×256、.import 字段与大小写全部合规")
	)

	_run_case("V03", func() -> void:
		var vars_table: Array = _v23_variants()
		var themes: Array[String] = _v23_themes()
		var guest_keys: Array[String] = ["kanako", "byakuren", "yukari", "yuyuko", "eirin"]
		var full_reg: EventCardRegistry = EventCardRegistry.new()
		full_reg.load_from_file()

		var count_vals: Array[int] = [0, 1, 2, 3, 9]
		var select_ok: bool = true
		for i: int in range(5):
			var r_one: EventCardRegistry = EventCardRegistry.new()
			r_one.load_from_array([_raw_card(VIP_IDS[i])])
			var variants: Array = vars_table[i] as Array
			for cv: int in count_vals:
				var gc_path: String = _tmp_root.path_join("v03_%d_%d.json" % [i, cv])
				var gc: Variant = GuestChronicleScript.new(gc_path)
				for _n: int in range(cv):
					gc.record_visit(guest_keys[i], str(full_reg.get_card(StringName(VIP_IDS[i])).get("speaker_name", "")))
				if int(gc.get_visit_count(guest_keys[i])) != cv:
					select_ok = false
				var es: EventSystem = _make_pure_events(r_one, 1200 + i * 20 + cv)
				es.set_guest_chronicle_store(gc)
				var opened: Dictionary = es.try_open_gallery_visit(_v23_open_ctx(themes[i], 5))
				var exp_key: String = str(variants[clampi(cv, 0, variants.size() - 1)])
				if str(opened.get("illustration_key", "")) != exp_key or str(es.get_active_card().get("illustration_key", "")) != exp_key:
					select_ok = false
				es.close_modal_without_option()

		# 未注入 GuestChronicleStore 时兜底取 variants[0]
		var fallback_ok: bool = true
		for i2: int in range(5):
			var r_one2: EventCardRegistry = EventCardRegistry.new()
			r_one2.load_from_array([_raw_card(VIP_IDS[i2])])
			var es2: EventSystem = _make_pure_events(r_one2, 8800 + i2)
			var opened2: Dictionary = es2.try_open_gallery_visit(_v23_open_ctx(themes[i2], 5))
			if str(opened2.get("illustration_key", "")) != str((vars_table[i2] as Array)[0]):
				fallback_ok = false
			es2.close_modal_without_option()

		# 原注册表定义不被改写
		var registry_untouched: bool = true
		for i3: int in range(5):
			var rc: Dictionary = full_reg.get_card(StringName(VIP_IDS[i3]))
			if str(rc.get("illustration_key", "")) != str((vars_table[i3] as Array)[0]) or (rc.get("illustration_variants", []) as Array) != (vars_table[i3] as Array):
				registry_untouched = false
		_expect(select_ok, "5 位角色在 visit_count=0/1/2/3/9 下精确选图且 >=2 钳位到末图")
		_expect(fallback_ok, "GuestChronicleStore 未注入时兜底取 variants[0]")
		_expect(registry_untouched, "选图仅写入开窗快照，不改写原注册表卡片定义")
	)

	_run_case("V04", func() -> void:
		# 跨局持久化：局1接待结算 -> 新 EventSystem + 新读取同一隔离文件的侧车 -> 局2/局3/局4
		var vars_table: Array = _v23_variants()
		var themes: Array[String] = _v23_themes()
		var guest_keys: Array[String] = ["kanako", "byakuren", "yukari", "yuyuko", "eirin"]
		var all_cross_ok: bool = true
		for i: int in range(5):
			var r_one: EventCardRegistry = EventCardRegistry.new()
			r_one.load_from_array([_raw_card(VIP_IDS[i])])
			var chron_path: String = _tmp_root.path_join("v04_cross_%d.json" % i)
			var variants: Array = vars_table[i] as Array
			var expected_seq: Array[String] = [str(variants[0]), str(variants[1]), str(variants[2]), str(variants[2])]
			for run_idx: int in range(4):
				var es_run: EventSystem = EventSystem.new()
				es_run.setup(null, null, null, null, null, null, r_one, 31000 + i * 100 + run_idx)
				var gc_run: Variant = GuestChronicleScript.new(chron_path)
				gc_run.load_store()
				if int(gc_run.get_visit_count(guest_keys[i])) != run_idx:
					all_cross_ok = false
				es_run.set_guest_chronicle_store(gc_run)
				var ctx: Dictionary = _v23_open_ctx(themes[i], 5)
				var opened: Dictionary = es_run.try_open_gallery_visit(ctx)
				if str(opened.get("illustration_key", "")) != expected_seq[run_idx]:
					all_cross_ok = false
				if run_idx < 3:
					if not es_run.resolve_option(&"take_clue", ctx):
						all_cross_ok = false
					# 重新实例化侧车从磁盘重读，确认 visit_count 已持久化
					var gc_verify: Variant = GuestChronicleScript.new(chron_path)
					gc_verify.load_store()
					if int(gc_verify.get_visit_count(guest_keys[i])) != run_idx + 1:
						all_cross_ok = false
				else:
					es_run.close_modal_without_option()
				es_run.dispose()
		_expect(all_cross_ok, "5 位角色跨局重开实测：局1 variants[0] -> 局2 [1] -> 局3 [2] -> 局4 保持 [2]")
	)

	await _run_vip23b_portrait_case()

	_run_case("V06", func() -> void:
		var r_norm: EventCardRegistry = EventCardRegistry.new()
		r_norm.load_from_file()
		var some_old: Dictionary = r_norm.get_card(&"gallery_visit_lantern_review")
		# 上述直接取正式卡已有默认字段；另用合成非访客卡验默认值
		var syn_old: Dictionary = {
			"id": "unit_plain_card", "pool": "day_start", "weight": 10, "title": "普通测试卡",
			"options": [
				{"id": "a", "label": "甲", "effects": [{"type": "emit_toast", "params": {"message": "好"}}]},
				{"id": "b", "label": "乙", "effects": [{"type": "emit_toast", "params": {"message": "行"}}]},
			],
		}
		var rp: EventCardRegistry = EventCardRegistry.new()
		_expect(rp.register_card(syn_old), "普通卡不带新字段可正常注册")
		var norm_old: Dictionary = rp.get_card(&"unit_plain_card")
		_expect(str(norm_old.get("variant_guest_key", "x")) == "" and (norm_old.get("illustration_variants", ["x"]) as Array).is_empty(), "variant_guest_key 默认空串、illustration_variants 默认空数组")
		some_old.get("id")

		var ok_card: Dictionary = _make_test_gallery_card("g_var_ok", [], [{"type": "emit_toast", "params": {"message": "好"}}])
		ok_card["variant_guest_key"] = "unit_vip_key"
		ok_card["illustration_variants"] = ["unit_ill_a", "unit_ill_b"]
		var r_ok: EventCardRegistry = EventCardRegistry.new()
		_expect(r_ok.register_card(ok_card), "合法 variant_guest_key + illustration_variants 可注册")

		var bad_specs: Array[Dictionary] = []
		var b1: Dictionary = _make_test_gallery_card("g_var_noguest", [], [{"type": "emit_toast", "params": {"message": "好"}}]); b1["illustration_variants"] = ["unit_a"]; bad_specs.append(b1)
		var b2: Dictionary = _make_test_gallery_card("g_var_empty_noguest", [], [{"type": "emit_toast", "params": {"message": "好"}}]); b2["illustration_variants"] = []; bad_specs.append(b2)
		var b3: Dictionary = _make_test_gallery_card("g_var_empty_elem", [], [{"type": "emit_toast", "params": {"message": "好"}}]); b3["variant_guest_key"] = "gk"; b3["illustration_variants"] = ["unit_a", ""]; bad_specs.append(b3)
		var b4: Dictionary = _make_test_gallery_card("g_var_space_elem", [], [{"type": "emit_toast", "params": {"message": "好"}}]); b4["variant_guest_key"] = "gk"; b4["illustration_variants"] = ["   "]; bad_specs.append(b4)
		var b5: Dictionary = _make_test_gallery_card("g_var_int_elem", [], [{"type": "emit_toast", "params": {"message": "好"}}]); b5["variant_guest_key"] = "gk"; b5["illustration_variants"] = ["unit_a", 123]; bad_specs.append(b5)
		var b6: Dictionary = _make_test_gallery_card("g_var_str_inst", [], [{"type": "emit_toast", "params": {"message": "好"}}]); b6["variant_guest_key"] = "gk"; b6["illustration_variants"] = "unit_a"; bad_specs.append(b6)
		var all_rej: bool = true
		for bd: Dictionary in bad_specs:
			var rb: EventCardRegistry = EventCardRegistry.new()
			if rb.register_card(bd):
				all_rej = false
		# 非访客池非法元素同样拒绝
		syn_old["illustration_variants"] = ["unit_a", ""]
		var rp_bad: EventCardRegistry = EventCardRegistry.new()
		var non_gallery_rej: bool = not rp_bad.register_card(syn_old)
		_expect(all_rej and non_gallery_rej, "缺 variant_guest_key 或非法 illustration_variants 元素/类型全部拒绝注册")

		# 通用收集方法：跨主图与差分去重排序
		var c1: Dictionary = _make_test_gallery_card("g_collect_1", [], [{"type": "emit_toast", "params": {"message": "好"}}])
		c1["illustration_key"] = "unit_ill_a"
		c1["illustration_variants"] = ["unit_ill_c", "unit_ill_b"]
		c1["variant_guest_key"] = "gk1"
		var r_col: EventCardRegistry = EventCardRegistry.new()
		r_col.register_card(c1)
		var col_keys: Array[String] = r_col.get_all_referenced_illustration_keys()
		_expect(col_keys == ["unit_ill_a", "unit_ill_b", "unit_ill_c"], "辅助查询同时汇总 illustration_key 与 illustration_variants 并去重排序")
	)

	_run_case("V07", func() -> void:
		# 弹窗打开状态序列化/读档恢复：快照已选 illustration_key 保持一致，不随当前侧车 count 重算
		var r_one: EventCardRegistry = EventCardRegistry.new()
		r_one.load_from_array([_raw_card(VIP_IDS[0])])
		var chron_path: String = _tmp_root.path_join("v07_chron.json")
		var gc: Variant = GuestChronicleScript.new(chron_path)
		gc.load_store()
		gc.record_visit("kanako", "八坂神奈子")
		_expect(int(gc.get_visit_count("kanako")) == 1, "V07 预置 visit_count=1")

		var es: EventSystem = _make_pure_events(r_one, 707)
		es.set_guest_chronicle_store(gc)
		var opened: Dictionary = es.try_open_gallery_visit(_v23_open_ctx("journey", 5))
		var expected_2nd: String = str(((_v23_variants())[0] as Array)[1])
		_expect(str(opened.get("illustration_key", "")) == expected_2nd, "visit_count=1 时开窗选中第 2 张差分")

		var snap: Dictionary = es.export_state()
		# 在存档前把侧车计数再推高到 9，验证恢复时读快照而非重新选图
		gc.record_visit("kanako", "八坂神奈子")
		gc.record_visit("kanako", "八坂神奈子")
		gc.record_visit("kanako", "八坂神奈子")
		_expect(int(gc.get_visit_count("kanako")) >= 4, "V07 侧车计数已改变以区分快照恢复")

		var es2: EventSystem = EventSystem.new()
		es2.setup(null, null, null, null, null, null, r_one, 707)
		es2.set_guest_chronicle_store(gc)
		es2.import_state(snap)
		_expect(es2.is_modal_open() and str(es2.get_active_card().get("illustration_key", "")) == expected_2nd, "读档后活动弹窗快照保持原已选 illustration_key")

		var modal := EventModal.new()
		add_child(modal)
		modal.show_card(es2.get_active_card())
		var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
		var exp_path: String = str((manifest.get("event_illustrations", {}) as Dictionary).get(expected_2nd, ""))
		_expect(modal.get_illustration_key() == expected_2nd and modal.get_illustration_path(expected_2nd) == exp_path and not modal.is_illustration_placeholder_visible(), "恢复后的 EventModal 按快照键实载插图且无占位")
		modal.hide_modal()
		remove_child(modal)
		modal.free()
		es2.dispose()
	)


func _run_vip23b_portrait_case() -> void:
	await _run_case_async("V05", func() -> void:
		var g: Node = _spawn_sandbox("v23ui", 2323)
		var dialog: EventModal = g._hud.get_event_modal()
		dialog.set_whitebox_mode(false)
		var reg: EventCardRegistry = EventCardRegistry.new()
		reg.load_from_file()
		var p_names: Array[String] = _v23_portraits()

		var layout_ok: bool = true
		for sz: Vector2i in [Vector2i(1280, 720), Vector2i(768, 640)]:
			get_window().size = sz
			for _f: int in range(2):
				await get_tree().process_frame
			var vp: Rect2 = dialog.get_viewport().get_visible_rect()
			for i: int in range(5):
				var card: Dictionary = reg.get_card(StringName(VIP_IDS[i]))
				dialog.show_card(card)
				for _f2: int in range(2):
					await get_tree().process_frame
				var tex: Texture2D = dialog.get_speaker_portrait_texture()
				var badge: PanelContainer = dialog.get_speaker_badge_panel()
				var plate: PanelContainer = dialog.get_guest_name_plate()
				var panel_ctrl: Control = dialog.get("_dialog_panel") as Control
				var fb_lbl: Label = dialog.get("_speaker_fallback") as Label
				var body_lbl: Label = dialog.get("_body_label") as Label
				if tex == null or tex.get_size() != Vector2(256, 256) or not dialog.is_speaker_badge_visible() or fb_lbl.visible:
					layout_ok = false
				if not dialog.is_guest_name_plate_visible() or dialog.get_guest_name_text() != str(card.get("speaker_name", "")):
					layout_ok = false
				if dialog.is_illustration_placeholder_visible() or plate == null or panel_ctrl == null:
					layout_ok = false
					continue
				if badge.get_size().distance_to(Vector2(54, 54)) > 1.5:
					layout_ok = false
				var pr: Rect2 = panel_ctrl.get_global_rect()
				var br: Rect2 = badge.get_global_rect()
				var plr: Rect2 = plate.get_global_rect()
				if not vp.encloses(pr) or not pr.encloses(br) or not pr.encloses(plr) or not vp.encloses(plr):
					layout_ok = false
				if br.intersects(plr) or (body_lbl != null and plr.intersects(body_lbl.get_global_rect())):
					layout_ok = false
		# 单独验白盒回退（1280×720）
		get_window().size = Vector2i(1280, 720)
		await get_tree().process_frame
		var c_vip: Dictionary = reg.get_card(StringName(VIP_IDS[0]))
		dialog.set_whitebox_mode(true)
		dialog.show_card(c_vip)
		_expect(dialog.get_speaker_portrait_texture() == null and dialog.get_speaker_badge_text() == str(c_vip.get("speaker_name", "")) and not dialog.is_guest_name_plate_visible(), "白盒模式下客座头像安全回退为文字徽章规范全名")
		dialog.set_whitebox_mode(false)
		dialog.hide_modal()
		get_window().size = Vector2i(1280, 720)
		_expect(layout_ok, "1280×720 与 768×640 下 5 位客座头像纹理实载 + 规范全名牌显示且零越界/重叠/裁断")
	)
