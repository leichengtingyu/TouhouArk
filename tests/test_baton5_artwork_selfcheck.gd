extends Node
## 第 5.1A 棒后端自检：收藏画作数据卡带、图鉴 Store、词条桥、掉落保底、挂载/撤销、存读档。
## 所有测试图鉴路径一律隔离在 OS.get_temp_dir() 子目录，绝不读写玩家的 user://art_gallery.json。
const GAME := preload("res://scenes/m2_sandbox.tscn")
const REGISTRY_PATH := "res://data/artworks/artwork_cards.json"
const FRAME_ID := &"art_frame_2x1"
const TITANIC_ID := &"art_titanic"
const MATRIX_ID := &"art_the_matrix"
const STARLIGHT_ID := &"art_the_starry_night"
const LUOSHEN_ID := &"art_luoshen_farewell"
const MARIO_ID := &"art_super_mario"
const HOLLOW_ID := &"art_hollow_knight"
var _passed: int = 0
var _failed: int = 0
var _last_reject_reason: StringName = &""
var _tmp_root: String = ""
var _default_exists_before: bool = false
var _default_bytes_before: PackedByteArray = PackedByteArray()

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)

func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	_tmp_root = OS.get_temp_dir().path_join("touhouark_baton5_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_tmp_root)
	_default_exists_before = FileAccess.file_exists("user://art_gallery.json")
	if _default_exists_before:
		_default_bytes_before = FileAccess.get_file_as_bytes("user://art_gallery.json")
	await get_tree().process_frame
	_test_registry_and_data()
	_test_probability_and_pity()
	_test_event_compatibility()
	_test_furniture_and_mounting()
	_test_bridge_and_undo()
	_test_trait_overlap_blocking()
	_test_save_load_and_gallery()
	await get_tree().process_frame
	# S19/S20 路径隔离总核验：全程未触碰正式图鉴文件。
	var default_exists_after: bool = FileAccess.file_exists("user://art_gallery.json")
	var default_same: bool = default_exists_after == _default_exists_before
	if default_same and _default_exists_before:
		default_same = FileAccess.get_file_as_bytes("user://art_gallery.json") == _default_bytes_before
	_check(default_same, "S20 未触碰正式图鉴文件 user://art_gallery.json")
	_cleanup_tmp()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

# ———————————————————————— 通用辅助 ————————————————————————

func _tmp_path(file_name: String) -> String:
	return _tmp_root.path_join(file_name)

func _cleanup_tmp() -> void:
	var dir: DirAccess = DirAccess.open(_tmp_root)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	var dirs: Array[String] = []
	while entry != "":
		if entry != "." and entry != "..":
			var full: String = _tmp_root.path_join(entry)
			if dir.current_is_dir():
				dirs.append(full)
			else:
				dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	for sub: String in dirs:
		var sub_dir: DirAccess = DirAccess.open(sub)
		if sub_dir != null:
			sub_dir.list_dir_begin()
			var n: String = sub_dir.get_next()
			while n != "":
				if n != "." and n != "..":
					sub_dir.remove(n)
				n = sub_dir.get_next()
			sub_dir.list_dir_end()
		DirAccess.remove_absolute(sub)
	DirAccess.remove_absolute(_tmp_root)

func _new_registry_fixture() -> ArtworkCardRegistry:
	var reg: ArtworkCardRegistry = ArtworkCardRegistry.new()
	reg.load_from_file(REGISTRY_PATH)
	return reg

func _new_sys(
	registry: ArtworkCardRegistry,
	gallery: ArtGalleryStore,
	grid: GridModel,
	cycle: GameCycle,
	bridge: ArtworkModifierBridge,
	seed_value: int) -> ArtworkSystem:
	var sys: ArtworkSystem = ArtworkSystem.new()
	sys.setup(registry, gallery, grid, cycle, bridge, seed_value)
	return sys

func _spawn_game(seed_value: int, gallery_path: String) -> Node:
	var inst: Node = GAME.instantiate()
	inst.launch_seed = seed_value
	inst.artwork_gallery_path = gallery_path
	inst.set_auto_day_events_enabled(false)
	add_child(inst)
	return inst

func _free_game(game: Node) -> void:
	if game != null and is_instance_valid(game):
		game.free()

func _grant_artworks(game: Node, ids: Array) -> void:
	var owned: Array = []
	for id: Variant in ids:
		owned.append(String(id))
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	art.import_state({
		"version": 1,
		"owned_ids": owned,
		"miss_streak": 0,
		"salvage_serial": 0,
		"mounts": {},
	}, int(game.get("run_seed")))

func _same_art_state(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("salvage_serial", -1)) == int(b.get("salvage_serial", -2)) \
		and int(a.get("miss_streak", -1)) == int(b.get("miss_streak", -2)) \
		and a.get("owned_ids", []) == b.get("owned_ids", [])

func _find_place_cell(game: Node, block_id: StringName) -> Vector2i:
	var ctl: BuildController = game.get("_controller") as BuildController
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	var grid: GridModel = game.get("_grid") as GridModel
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(block_id)
	for deck: M2DeckOps.DeckInfo in ops.get_decks():
		for x: int in ops.get_built_columns(deck.index):
			var cell: Vector2i = Vector2i(x, deck.floor_row)
			if grid.is_occupied(cell):
				continue
			if ctl.get_preview_state(cell).state == BuildController.PreviewState.OK:
				return cell
	return Vector2i(-1, -1)

func _first_free_floor_cell(game: Node) -> Vector2i:
	var ctl: BuildController = game.get("_controller") as BuildController
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	var grid: GridModel = game.get("_grid") as GridModel
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FRAME_ID)
	for deck: M2DeckOps.DeckInfo in ops.get_decks():
		for x: int in ops.get_built_columns(deck.index):
			var cell: Vector2i = Vector2i(x, deck.floor_row)
			if not grid.is_occupied(cell):
				return cell
	return Vector2i(-1, -1)

func _find_limit_rejected_cell(game: Node, fallback: Vector2i) -> Vector2i:
	var ctl: BuildController = game.get("_controller") as BuildController
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	var grid: GridModel = game.get("_grid") as GridModel
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FRAME_ID)
	for deck: M2DeckOps.DeckInfo in ops.get_decks():
		for x: int in ops.get_built_columns(deck.index):
			var cell: Vector2i = Vector2i(x, deck.floor_row)
			if StringName(ctl.get_preview_state(cell).get("reason", &"")) == BuildController.REASON_MAX_PER_SHIP:
				return cell
	return fallback

func _place_frame(game: Node, cell: Vector2i) -> int:
	var ctl: BuildController = game.get("_controller") as BuildController
	var grid: GridModel = game.get("_grid") as GridModel
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FRAME_ID)
	if cell == Vector2i(-1, -1) or not ctl.place_at(cell):
		return GridModel.NO_OCCUPANT
	return grid.get_occupant_id_at(cell)


## 2×1 装饰框需要连续 2 格实心楼板；先横向扩出 2..9 列保证 3 座可实建。
func _expand_frame_zone(game: Node) -> void:
	var ctl: BuildController = game.get("_controller") as BuildController
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	if ctl == null or econ == null:
		return
	if econ.get_scrap() < 200:
		econ.add_scrap(200 - econ.get_scrap(), ScrapEconomy.REASON_EVENT)
	for column: int in [3, 2, 8, 9]:
		ctl._try_expand_deck(Vector2i(column, 8))


func _on_placement_rejected(reason: StringName, _cell: Vector2i, _size: Vector2i) -> void:
	_last_reject_reason = reason


func _preview_reason(ctl: BuildController, cell: Vector2i) -> StringName:
	return StringName(ctl.get_preview_state(cell).get("reason", &""))

# ———————————————————————— 1. 注册表与数据（A01–A09） ————————————————————————

func _test_registry_and_data() -> void:
	print("[Baton5 A01-A09 注册表与数据]")
	var reg: ArtworkCardRegistry = _new_registry_fixture()
	_check(reg.get_validation_errors().is_empty(), "A01 正式画作卡带无校验错误")
	_check(reg.get_card_count() == 6 and reg.get_enabled_ids().size() == 6, "A01 正式卡带加载 6 张真实启用卡")
	_check(reg.get_reveal_sfx_id() == &"artwork_reveal", "A01 reveal_sfx 正确")
	_check(reg.get_category_ids("classical_art").size() == 2 \
		and reg.get_category_ids("film_tv").size() == 2 \
		and reg.get_category_ids("video_game").size() == 2, "A02 三类各 2 张")
	var raw_text: String = FileAccess.get_file_as_string(REGISTRY_PATH)
	_check(not raw_text.contains("__BIND_") and not raw_text.contains("TODO") \
		and not raw_text.contains("placeholder"), "A04 零占位标记残留")
	var ids: Array[StringName] = reg.get_all_ids()
	var sorted_copy: Array[StringName] = ids.duplicate()
	sorted_copy.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	_check(ids == sorted_copy, "A08 注册表输出 ID 稳定排序")
	var manifest_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/artworks/artworks_manifest.json"))
	var manifest_by_id: Dictionary = {}
	if manifest_raw is Array:
		for item: Variant in manifest_raw as Array:
			if item is Dictionary:
				manifest_by_id[str((item as Dictionary).get("id", ""))] = item as Dictionary
	var all_images_ok: bool = true
	var all_manifest_bound: bool = true
	for cid: StringName in ids:
		var card: Dictionary = reg.get_card(cid)
		var image: String = str(card.get("image", ""))
		if not image.begins_with("res://assets/artworks/") or not image.ends_with(".webp") \
			or not (FileAccess.file_exists(image) or ResourceLoader.exists(image)):
			all_images_ok = false
		if not manifest_by_id.has(String(cid)) \
			or str((manifest_by_id[String(cid)] as Dictionary).get("target_res_path", "")) != image:
			all_manifest_bound = false
	_check(all_images_ok, "A03 六张真实 .webp 资源全部存在")
	_check(all_manifest_bound, "A03 image 严格绑定 artworks_manifest 真实 target_res_path")
	var mario: Dictionary = reg.get_card(MARIO_ID)
	var has_captain: bool = false
	var has_neg: bool = false
	for mod_var: Variant in mario.get("modifiers", []) as Array:
		var mod: Dictionary = mod_var as Dictionary
		if str(mod.get("target", "")) == "captain" and str(mod.get("stat_key", "")) == "captain_scale_mult" \
			and is_equal_approx(float(mod.get("value", 0.0)), 0.50):
			has_captain = true
		if str(mod.get("stat_key", "")) == "crew.move_speed" and float(mod.get("value", 0.0)) < 0.0:
			has_neg = true
	_check(has_captain and has_neg, "A05 超级马力欧含 captain_scale_mult 双刃剑（+0.50 船长缩放 / -0.10 移速）")
	var copy_card: Dictionary = reg.get_card(MARIO_ID)
	copy_card["title"] = "被篡改"
	_check(str(reg.get_card(MARIO_ID).get("title", "")) == "超级马力欧", "A05 get_card 返回副本隔离外部修改")
	# A06 内存注入第 7 张卡零代码进池
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
	var injected_data: Dictionary = (parsed as Dictionary).duplicate(true)
	(injected_data["cards"] as Array).append({
		"id": "art_injected_probe",
		"title": "内存注入测试卡",
		"category": "classical_art",
		"image": "res://assets/artworks/art_luoshen_farewell.webp",
		"epigraph": "零代码进池测试。",
		"origin_note": "仅用于自动化测试的内存注入画作。",
		"modifiers": [{"target": "flood", "stat_key": "crew.move_speed", "op": "MULT", "value": 0.05}],
		"enabled": true,
	})
	var reg7: ArtworkCardRegistry = ArtworkCardRegistry.new()
	_check(reg7.load_from_data(injected_data) and reg7.get_card_count() == 7 \
		and reg7.get_enabled_ids().has(&"art_injected_probe"), "A06 内存注入第 7 张卡进入注册表")
	var sys7: ArtworkSystem = _new_sys(reg7, null, null, null, null, 9001)
	var got_injected: bool = false
	for i: int in range(120):
		var res: Dictionary = sys7.resolve_salvage(1 + i / 5)
		if not res.is_empty() and res.get("artwork_id", &"") == &"art_injected_probe":
			got_injected = true
		if sys7.get_remaining_ids().is_empty():
			break
	_check(got_injected and sys7.owns(&"art_injected_probe") and sys7.get_owned_ids().size() == 7,
		"A06 第 7 张卡零代码进入局内掉落池并可被抽中")
	# A07 坏卡隔离
	var good_card: Dictionary = {
		"id": "art_good_probe", "title": "好卡", "category": "film_tv",
		"image": "res://assets/artworks/art_titanic.webp",
		"epigraph": "好", "origin_note": "好", "enabled": true,
		"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1}],
	}
	var bad_cards: Array = [
		{"id": "art_good_probe", "title": "重复", "category": "film_tv", "image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1}]},
		{"id": "bad_empty_title", "title": "", "category": "film_tv", "image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1}]},
		{"id": "bad_category", "title": "x", "category": "anime", "image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1}]},
		{"id": "bad_image", "title": "x", "category": "film_tv", "image": "res://assets/artworks/not_exist.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1}]},
		{"id": "bad_target", "title": "x", "category": "film_tv", "image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [{"target": "weather", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1}]},
		{"id": "bad_stat", "title": "x", "category": "film_tv", "image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [{"target": "flood", "stat_key": "nope_key", "op": "MULT", "value": 0.1}]},
		{"id": "bad_op", "title": "x", "category": "film_tv", "image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "DIV", "value": 0.1}]},
		{"id": "bad_nan", "title": "x", "category": "film_tv", "image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": NAN}]},
		{"id": "bad_inf", "title": "x", "category": "film_tv", "image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": INF}]},
		{"id": "bad_dup_pair", "title": "x", "category": "film_tv", "image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"modifiers": [
				{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1},
				{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.2},
			]},
	]
	var bad_data: Dictionary = {
		"version": 1, "reveal_sfx": "artwork_reveal",
		"cards": [good_card] + bad_cards,
	}
	var reg_bad: ArtworkCardRegistry = ArtworkCardRegistry.new()
	_check(reg_bad.load_from_data(bad_data) and reg_bad.get_card_count() == 1 \
		and reg_bad.has_card(&"art_good_probe") and reg_bad.get_validation_errors().size() == bad_cards.size(),
		"A07 坏卡（重复ID/空字段/非法分类/缺图/未知target/stat/op/NaN/Inf/重复词条）全部隔离且不拖垮好卡")
	_check(not reg_bad.has_card(&"bad_nan") and not reg_bad.has_card(&"bad_dup_pair"), "A07 坏卡未进入注册表")
	# A09 禁用卡注册但不启用
	var disabled_data: Dictionary = {
		"version": 1, "reveal_sfx": "artwork_reveal",
		"cards": [{
			"id": "art_disabled_probe", "title": "禁用测试卡", "category": "classical_art",
			"image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": false,
			"modifiers": [{"target": "flood", "stat_key": "crew.move_speed", "op": "MULT", "value": 0.05}],
		}, good_card],
	}
	var reg_dis: ArtworkCardRegistry = ArtworkCardRegistry.new()
	_check(reg_dis.load_from_data(disabled_data) and reg_dis.has_card(&"art_disabled_probe") \
		and not reg_dis.is_enabled(&"art_disabled_probe") \
		and not reg_dis.get_enabled_ids().has(&"art_disabled_probe") \
		and not reg_dis.get_enabled_ids().is_empty(), "A09 禁用卡可查询但不进入启用池")

# ———————————————————————— 2. 概率与保底（A10–A21） ————————————————————————

func _test_probability_and_pity() -> void:
	print("[Baton5 A10-A21 概率与保底]")
	var hits: int = 0
	for roll: int in range(100):
		if ArtworkSystem.roll_succeeds(roll, 0):
			hits += 1
	_check(hits == 15, "A10 roll_succeeds 0..99 在 miss_streak=0 时恰 15 个命中")
	_check(ArtworkSystem.roll_succeeds(99, 4), "A11 连续 4 次未出后第 5 次 roll=99 必出")
	_check(ArtworkSystem.roll_succeeds(14, 3) and not ArtworkSystem.roll_succeeds(15, 3), "A11 非保底态严格 roll < 15")
	var reg: ArtworkCardRegistry = _new_registry_fixture()
	# A12/A13 实战保底：寻找一个前 4 抽全空、第 5 抽必出的种子
	var pity_seed: int = -1
	for seed_candidate: int in range(1, 2000):
		var probe: ArtworkSystem = _new_sys(reg, null, null, null, null, seed_candidate)
		var all_miss: bool = true
		for i: int in range(4):
			if not probe.resolve_salvage(1).is_empty():
				all_miss = false
				break
		if not all_miss:
			continue
		var state_before_fifth: Dictionary = probe.export_state()
		var fifth: Dictionary = probe.resolve_salvage(1)
		if not fifth.is_empty():
			var state_after: Dictionary = probe.export_state()
			pity_seed = seed_candidate
			_check(int(state_before_fifth.get("miss_streak", -1)) == 4 \
				and int(state_before_fifth.get("salvage_serial", -1)) == 4,
				"A12 前 4 次未出累计 miss_streak=4 且 serial=4")
			_check(not fifth.is_empty() and int(state_after.get("salvage_serial", -1)) == 5 \
				and probe.get_owned_ids().size() == 1, "A12 第 5 次 roll=99 仍按保底出货且 serial=5")
			_check(int(state_after.get("miss_streak", -1)) == 0, "A13 出货后 miss_streak 归零")
			break
	_check(pity_seed > 0, "A12 找到可复现连续 4 空后保底出货的种子")
	# A14 同 seed 确定性
	var a: ArtworkSystem = _new_sys(reg, null, null, null, null, 4242)
	var b: ArtworkSystem = _new_sys(reg, null, null, null, null, 4242)
	var seq_a: Array = []
	var seq_b: Array = []
	for i: int in range(18):
		var ra: Dictionary = a.resolve_salvage(1 + i / 3)
		var rb: Dictionary = b.resolve_salvage(1 + i / 3)
		seq_a.append(str(ra.get("artwork_id", "")))
		seq_b.append(str(rb.get("artwork_id", "")))
	var ea: Dictionary = a.export_state()
	var eb: Dictionary = b.export_state()
	_check(seq_a == seq_b and ea.get("owned_ids", []) == eb.get("owned_ids", []) \
		and int(ea.get("miss_streak", -1)) == int(eb.get("miss_streak", -2)) \
		and int(ea.get("salvage_serial", -1)) == int(eb.get("salvage_serial", -2)),
		"A14 同 run_seed 同日序抽卡序列与导出状态完全确定")
	# A15 同日多抽 Serial 独立递增
	var c: ArtworkSystem = _new_sys(reg, null, null, null, null, 777)
	c.resolve_salvage(2)
	c.resolve_salvage(2)
	var ec: Dictionary = c.export_state()
	_check(int(ec.get("salvage_serial", 0)) == 2, "A15 同日多抽独立 serial 每次递增")
	# A16 存档续抽一致
	var d1: ArtworkSystem = _new_sys(reg, null, null, null, null, 31337)
	for i: int in range(3):
		d1.resolve_salvage(1)
	var mid_state: Dictionary = d1.export_state()
	var d2: ArtworkSystem = _new_sys(reg, null, null, null, null, 999)
	d2.import_state(mid_state, 31337)
	var cont_a: Array = []
	var cont_b: Array = []
	for i: int in range(14):
		cont_a.append(str(d1.resolve_salvage(2 + i / 4).get("artwork_id", "")))
		cont_b.append(str(d2.resolve_salvage(2 + i / 4).get("artwork_id", "")))
	var d1_end: Dictionary = d1.export_state()
	var d2_end: Dictionary = d2.export_state()
	_check(cont_a == cont_b and d1_end.get("owned_ids", []) == d2_end.get("owned_ids", []) \
		and int(d1_end.get("salvage_serial", -1)) == int(d2_end.get("salvage_serial", -2)) \
		and int(d1_end.get("miss_streak", -1)) == int(d2_end.get("miss_streak", -2)),
		"A16 存档导出再导入后续抽序列与状态完全一致")
	# A17/A18 6 张抽完不重复，抽空后静默且不改 serial/miss_streak
	var e: ArtworkSystem = _new_sys(reg, null, null, null, null, 1234)
	var acquired_ids: Array = []
	e.acquired.connect(func(id: StringName, _first: bool) -> void: acquired_ids.append(String(id)))
	var seen: Dictionary = {}
	var no_dup: bool = true
	var guard: int = 0
	while not e.get_remaining_ids().is_empty() and guard < 300:
		var res: Dictionary = e.resolve_salvage(1 + guard / 12)
		guard += 1
		if not res.is_empty():
			var got: String = str(res.get("artwork_id", ""))
			if seen.has(got):
				no_dup = false
			seen[got] = true
	_check(e.get_owned_ids().size() == 6 and seen.size() == 6 and no_dup \
		and acquired_ids.size() == 6, "A17 单局 6 张抽完严格不重复且 acquired 仅 6 次")
	var exhausted: Dictionary = e.export_state()
	var empty_res: Dictionary = e.resolve_salvage(9)
	var exhausted_after: Dictionary = e.export_state()
	_check(empty_res.is_empty() and int(exhausted_after.get("salvage_serial", -1)) == int(exhausted.get("salvage_serial", -2)) \
		and int(exhausted_after.get("miss_streak", -1)) == int(exhausted.get("miss_streak", -2)),
		"A18 候选池抽空后静默返回 {} 且不再递增 serial/miss_streak")
	# A19/A21 永久图鉴只决定 first_global，不影响局内候选池；跨局可重抽
	var gallery_path: String = _tmp_path("gallery_prob.json")
	var gallery: ArtGalleryStore = ArtGalleryStore.new(gallery_path)
	var run1: ArtworkSystem = _new_sys(reg, gallery, null, null, null, 505)
	var first_global_count: Array = [0]
	run1.acquired.connect(func(_id: StringName, first_global: bool) -> void:
		if first_global:
			first_global_count[0] += 1)
	guard = 0
	while not run1.get_remaining_ids().is_empty() and guard < 300:
		run1.resolve_salvage(1 + guard / 10)
		guard += 1
	_check(run1.get_owned_ids().size() == 6 and first_global_count[0] == 6, "A21 首局 6 次均为全局首次解锁")
	var gallery2: ArtGalleryStore = ArtGalleryStore.new(gallery_path)
	gallery2.load_store()
	_check(gallery2.get_unlocked_ids().size() == 6, "A19 永久图鉴已保存 6 张")
	var run2: ArtworkSystem = _new_sys(reg, gallery2, null, null, null, 505)
	_check(run2.get_owned_ids().is_empty() and run2.get_remaining_ids().size() == 6, "A19 跨局局内候选池仍为全部 6 张")
	var second_global_count: Array = [0]
	run2.acquired.connect(func(_id: StringName, first_global: bool) -> void:
		if first_global:
			second_global_count[0] += 1)
	guard = 0
	while run2.get_owned_ids().is_empty() and guard < 50:
		run2.resolve_salvage(1)
		guard += 1
	_check(not run2.get_owned_ids().is_empty() and second_global_count[0] == 0 \
		and gallery2.is_unlocked(String(run2.get_owned_ids()[0])), "A19 第二局可重抽且 first_global 为 false")
	# A20 抽空期间不缺返回信号（额外稳定性）
	var inv_changed: Array = [0]
	var e2: ArtworkSystem = _new_sys(reg, null, null, null, null, 8)
	e2.inventory_changed.connect(func() -> void: inv_changed[0] += 1)
	guard = 0
	while guard < 200 and not e2.get_remaining_ids().is_empty():
		e2.resolve_salvage(1)
		guard += 1
	_check(inv_changed[0] == 6, "A20 inventory_changed 仅在真实获得时触发 6 次")

# ———————————————————————— 3. 原事件兼容（A22–A29） ————————————————————————

func _test_event_compatibility() -> void:
	print("[Baton5 A22-A29 原事件兼容]")
	var gallery_path: String = _tmp_path("gallery_events.json")
	var game: Node = _spawn_game(20261218, gallery_path)
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var ev: EventSystem = game.get("_event_system") as EventSystem
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	var orig_ap_max: int = int(game.call("get_day_ap_max"))
	var fixture: Dictionary = {
		"id": "salvage_baton5_probe",
		"pool": "salvage",
		"weight": 1,
		"unique_per_run": false,
		"cooldown_days": 0,
		"title": "打捞探针",
		"body": "测试用打捞事件。",
		"conditions": [],
		"options": [
			{"id": "opt_scrap", "label": "收废料", "conditions": [],
				"effects": [{"type": "add_scrap", "params": {"amount": 5}}]},
			{"id": "opt_jade", "label": "取奉纳玉", "conditions": [],
				"effects": [{"type": "add_spirit_jade", "params": {"amount": 1}}]},
			{"id": "opt_locked", "label": "条件不足", "conditions": [{"type": "min_scrap", "params": {"amount": 999999}}],
				"effects": [{"type": "add_scrap", "params": {"amount": 1}}]},
		],
		"effect_hint": "",
	}
	_check(ev.get_registry().load_from_array([fixture]), "A22 测试打捞事件注册成功")
	game.call("refill_ap")
	var ap_before: int = int(game.call("get_day_ap_remaining"))
	var scrap_before: int = econ.get_scrap()
	var art_before: Dictionary = art.export_state()
	var opened: bool = bool(game.call("perform_day_salvage"))
	_check(opened and ev.is_modal_open() and int(game.call("get_day_ap_remaining")) == ap_before - 1 \
		and ap_before == mini(orig_ap_max, ap_before), "A22 白昼打捞弹窗开启且仅扣 1 AP")
	_check(str(ev.get_active_card().get("pool", "")) == "salvage",
		"A22 活动事件属于 salvage 池")
	var resolved: bool = ev.resolve_option(&"opt_scrap")
	var art_after: Dictionary = art.export_state()
	_check(resolved and not ev.is_modal_open() and econ.get_scrap() == scrap_before + 5,
		"A23 原事件废料 +5 奖励零偏差")
	_check(int(art_after.get("salvage_serial", 0)) == int(art_before.get("salvage_serial", 0)) + 1 \
		and int(game.call("get_day_ap_remaining")) == ap_before - 1,
		"A23 画作掉落仅触发一次且不额外扣 AP")
	# 奉纳玉奖励
	game.call("refill_ap")
	var ap2: int = int(game.call("get_day_ap_remaining"))
	var jade_before: int = econ.get_spirit_jade()
	var serial_before_jade: int = int(art.export_state().get("salvage_serial", 0))
	_check(bool(game.call("perform_day_salvage")) and ev.is_modal_open(), "A23 第二次打捞可开启")
	_check(ev.resolve_option(&"opt_jade") and econ.get_spirit_jade() == jade_before + 1 \
		and int(game.call("get_day_ap_remaining")) == ap2 - 1 \
		and int(art.export_state().get("salvage_serial", 0)) == serial_before_jade + 1,
		"A23 原事件奉纳玉 +1 奖励与 AP 消耗零偏差")
	# 关闭弹窗不选择选项
	game.call("refill_ap")
	var state_close: Dictionary = art.export_state()
	_check(bool(game.call("perform_day_salvage")) and ev.is_modal_open(), "A24 关闭测试打捞弹窗已开启")
	ev.close_modal_without_option()
	_check(_same_art_state(art.export_state(), state_close), "A24 close_modal_without_option 不触发画作掉落")
	# 条件失败
	game.call("refill_ap")
	var state_fail: Dictionary = art.export_state()
	_check(bool(game.call("perform_day_salvage")) and ev.is_modal_open(), "A25 条件失败测试打捞弹窗已开启")
	var failed_locked: bool = ev.resolve_option(&"opt_locked")
	_check(not failed_locked and ev.is_modal_open() and _same_art_state(art.export_state(), state_fail),
		"A25 条件失败 resolve_option 被拒且不触发画作掉落")
	ev.close_modal_without_option()
	# 非打捞池
	var day_fixture: Dictionary = fixture.duplicate(true)
	day_fixture["id"] = "event_baton5_day_probe"
	day_fixture["pool"] = "day_start"
	ev.get_registry().load_from_array([day_fixture])
	var state_pool: Dictionary = art.export_state()
	var day_card: Dictionary = ev.trigger_pool(EventCardRegistry.POOL_DAY_START, game.call("build_event_context"))
	game.set("_salvage_context_event_id", StringName(str(day_card.get("id", ""))))
	var day_resolved: bool = ev.resolve_option(&"opt_scrap")
	_check(not day_card.is_empty() and day_resolved and _same_art_state(art.export_state(), state_pool),
		"A26 非打捞池（day_start）即使命中上下文也不触发画作掉落")
	# 读档/恢复态不触发
	var state_restore: Dictionary = art.export_state()
	game.set("restoring", true)
	game.set("_salvage_context_event_id", &"salvage_baton5_probe")
	EventBus.event_option_resolved.emit(&"salvage_baton5_probe", &"opt_scrap", {"pool": "salvage"})
	game.set("restoring", false)
	game.call("_clear_salvage_context")
	_check(_same_art_state(art.export_state(), state_restore), "A27 restoring/读档态收到结算信号不触发画作掉落")
	var state_night: Dictionary = art.export_state()
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	cycle.phase = GameCycle.Phase.NIGHT
	game.set("_salvage_context_event_id", &"salvage_baton5_probe")
	EventBus.event_option_resolved.emit(&"salvage_baton5_probe", &"opt_scrap", {"pool": "salvage"})
	cycle.phase = GameCycle.Phase.DAY
	game.call("_clear_salvage_context")
	_check(_same_art_state(art.export_state(), state_night), "A27 非 DAY 阶段不触发画作掉落")
	# 空 event_id / option_id 防御
	var state_empty_ids: Dictionary = art.export_state()
	game.set("_salvage_context_event_id", &"salvage_baton5_probe")
	EventBus.event_option_resolved.emit(&"", &"opt_scrap", {"pool": "salvage"})
	EventBus.event_option_resolved.emit(&"salvage_baton5_probe", &"", {"pool": "salvage"})
	game.call("_clear_salvage_context")
	_check(_same_art_state(art.export_state(), state_empty_ids), "A28 空 event_id/option_id 不触发画作掉落")
	# A29 不污染原有事件 RNG / 状态
	var ev_state_before: String = JSON.stringify(ev.export_state())
	art.resolve_salvage(1)
	art.resolve_salvage(1)
	art.resolve_salvage(1)
	_check(JSON.stringify(ev.export_state()) == ev_state_before,
		"A29 画作掉落使用独立语义域 RNG，不污染原事件系统状态/RNG")
	_free_game(game)

# ———————————————————————— 4. 家具、挂载与阶段锁（A30–A41） ————————————————————————

func _test_furniture_and_mounting() -> void:
	print("[Baton5 A30-A41 家具、挂载与阶段锁]")
	var gallery_path: String = _tmp_path("gallery_mount.json")
	var game: Node = _spawn_game(777, gallery_path)
	var grid: GridModel = game.get("_grid") as GridModel
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var ctl: BuildController = game.get("_controller") as BuildController
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	var bridge: ArtworkModifierBridge = game.get("_art_bridge") as ArtworkModifierBridge
	var raw_blocks: Dictionary = BlockCatalog.furniture_data()
	var frame_entry: Dictionary = {}
	for item: Variant in raw_blocks.get("milestone_blocks", []) as Array:
		if str((item as Dictionary).get("id", "")) == String(FRAME_ID):
			frame_entry = item as Dictionary
			break
	var frame_size: Variant = frame_entry.get("size", null)
	_check(not frame_entry.is_empty() and frame_size is Dictionary \
		and int((frame_size as Dictionary).get("x", 0)) == 2 and int((frame_size as Dictionary).get("y", 0)) == 1 \
		and bool(frame_entry.get("passable", false)) \
		and str(frame_entry.get("weight_class", "")) == "light" \
		and frame_entry.get("placement_zone", []) == ["indoor"] \
		and int(frame_entry.get("max_per_ship", 0)) == 3 \
		and (frame_entry.get("traits", []) as Array) == ["art_frame", "no_ladder_overlap", "no_platform_overlap"] \
		and (frame_entry.get("passive_modifiers", [1]) as Array).is_empty() \
		and int(frame_entry.get("cost", 0)) == 4,
		"A30 art_frame_2x1 数据 Schema：2×1/passable/light/indoor/max3/art_frame+防重叠 traits/无静态 Buff/cost4")
	var card_def: BlockDefinition = ctl.definition_for(FRAME_ID)
	_check(card_def != null and card_def.size == Vector2i(2, 1) and card_def.passable \
		and not card_def.blocking and card_def.weight_class == "light" \
		and card_def.placement_zone.size() == 1 and card_def.placement_zone[0] == "indoor" \
		and card_def.traits.has("art_frame") and card_def.traits.has("no_ladder_overlap") \
		and card_def.traits.has("no_platform_overlap") and not card_def.traits.has("solid_body"),
		"A30 BlockDefinition 解析 2×1 正确且不阻挡通行")
	econ.add_scrap(100, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(game)
	var cells: Array[Vector2i] = []
	var ids: Array[int] = []
	for i: int in range(3):
		var cell: Vector2i = _find_place_cell(game, FRAME_ID)
		var oid: int = _place_frame(game, cell)
		cells.append(cell)
		ids.append(oid)
		_check(oid != GridModel.NO_OCCUPANT and art.is_art_frame(oid), "A31 实建第 %d 座装饰框成功" % (i + 1))
	var free_cell: Vector2i = _first_free_floor_cell(game)
	var scrap_before_4: int = econ.get_scrap()
	var limit_cell: Vector2i = _find_limit_rejected_cell(game, cells[0])
	var placed4: bool = _place_frame(game, limit_cell)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FRAME_ID)
	var preview4: Dictionary = ctl.get_preview_state(limit_cell)
	_check(limit_cell != Vector2i(-1, -1) and not placed4 \
		and StringName(preview4.get("reason", &"")) == BuildController.REASON_MAX_PER_SHIP \
		and econ.get_scrap() == scrap_before_4, "A32 第 4 座被真实建造路径按 max_per_ship 拒绝且不扣废料")
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl.remove_at(cells[2]), "A33 拆除 1 座装饰框成功")
	cells[2] = _find_place_cell(game, FRAME_ID)
	var oid_replacement: int = _place_frame(game, cells[2])
	_check(oid_replacement != GridModel.NO_OCCUPANT, "A33 拆 1 座后恢复可建第 4 次摆放（当前仍 3 座）")
	var frame1: int = grid.get_occupant_id_at(cells[0])
	var frame2: int = grid.get_occupant_id_at(cells[1])
	var frame3: int = grid.get_occupant_id_at(cells[2])
	_check(frame1 > 0 and frame2 > 0 and frame3 > 0 and frame1 != frame2 and frame2 != frame3,
		"A41 三座现存活体装饰框 ID 有效")
	# 找到非装饰框 occupant（初始配电箱等）
	var non_frame_id: int = GridModel.NO_OCCUPANT
	for occ: GridModel.Occupant in grid.get_all_occupants():
		if not occ.has_trait("art_frame"):
			non_frame_id = occ.id
			break
	_check(non_frame_id != GridModel.NO_OCCUPANT and not art.is_art_frame(non_frame_id), "A40 非装饰框 occupant 不被识别为 art_frame")
	# A34 白昼免费挂载/卸载/换画
	_grant_artworks(game, [LUOSHEN_ID, STARLIGHT_ID, TITANIC_ID, MATRIX_ID, MARIO_ID, HOLLOW_ID])
	flood.rebuild_topology()
	var comps: Array = flood.get_compartments()
	_check(not comps.is_empty(), "A34 测区存在有效分舱")
	var comp_id: int = (comps[0] as FloodSystem.Compartment).id
	var base_pump: float = flood.get_compartment_pump_efficiency_multiplier(comp_id)
	var scrap_mount_before: int = econ.get_scrap()
	var ap_mount_before: int = int(game.call("get_day_ap_remaining"))
	var r_mount: Dictionary = art.try_mount(frame1, LUOSHEN_ID)
	_check(bool(r_mount.get("ok", false)) and StringName(r_mount.get("reason", &"")) == &"ok" \
		and int(r_mount.get("holder_id", 0)) == frame1 \
		and art.get_mounted_artwork(frame1) == LUOSHEN_ID \
		and art.get_artwork_holder(LUOSHEN_ID) == frame1,
		"A34 白昼挂载《洛神赋图》成功")
	_check(is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), base_pump * 1.15),
		"A34 挂载后泵效倍率 +15% 生效")
	_check(econ.get_scrap() == scrap_mount_before and int(game.call("get_day_ap_remaining")) == ap_mount_before,
		"A34 挂载零废料/零 AP 消耗")
	var r_swap: Dictionary = art.try_mount(frame1, STARLIGHT_ID)
	_check(bool(r_swap.get("ok", false)) and art.get_mounted_artwork(frame1) == STARLIGHT_ID \
		and art.get_artwork_holder(LUOSHEN_ID) == GridModel.NO_OCCUPANT \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), base_pump),
		"A34 同框换画成功且旧画词条完全清除")
	_check(is_equal_approx(flood.local_stat(cells[0], "crew.move_speed", 1.0), 1.10),
		"A34 换画后《星月夜》船员移速 +10% 生效")
	var r_unmount: Dictionary = art.try_unmount(frame1)
	_check(bool(r_unmount.get("ok", false)) and art.get_mounted_artwork(frame1) == &"" \
		and is_equal_approx(flood.local_stat(cells[0], "crew.move_speed", 1.0), 1.0),
		"A34 免费卸载成功且词条清零")
	# A35 各类非法挂载返回码
	var r_non_frame: Dictionary = art.try_mount(non_frame_id, LUOSHEN_ID)
	_check(not bool(r_non_frame.get("ok", true)) and StringName(r_non_frame.get("reason", &"")) == &"invalid_frame",
		"A35 非装饰框挂载返回 invalid_frame")
	var r_unknown_id: Dictionary = art.try_mount(frame1, &"art_not_exist")
	_check(not bool(r_unknown_id.get("ok", true)) and StringName(r_unknown_id.get("reason", &"")) == &"unknown_artwork",
		"A35 未知画作返回 unknown_artwork")
	# 禁用画作挂载
	var disabled_data: Dictionary = {
		"version": 1, "reveal_sfx": "artwork_reveal",
		"cards": [{
			"id": "art_disabled_probe", "title": "禁用卡", "category": "classical_art",
			"image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": false,
			"modifiers": [{"target": "flood", "stat_key": "crew.move_speed", "op": "MULT", "value": 0.05}],
		}],
	}
	var reg_dis: ArtworkCardRegistry = ArtworkCardRegistry.new()
	reg_dis.load_from_data(disabled_data)
	var tmp_sys: ArtworkSystem = _new_sys(reg_dis, null, grid, cycle, null, 777)
	tmp_sys.import_state({"version": 1, "owned_ids": ["art_disabled_probe"], "mounts": {}}, 777)
	var r_disabled: Dictionary = tmp_sys.try_mount(frame1, &"art_disabled_probe")
	_check(not bool(r_disabled.get("ok", true)) and StringName(r_disabled.get("reason", &"")) == &"disabled_artwork",
		"A35 禁用画作返回 disabled_artwork")
	# A36/A37/A38 未拥有/重复同画/异框同画不摘原画
	_check(bool(art.try_mount(frame1, LUOSHEN_ID).get("ok", false)), "A36 先挂回《洛神赋图》作为原画基线")
	var pump_mounted: float = flood.get_compartment_pump_efficiency_multiplier(comp_id)
	_check(is_equal_approx(pump_mounted, base_pump * 1.15), "A36 原画 Buff 已生效")
	# 未拥有（用 7 卡注册表里注册但本局未拥有的卡）
	var reg6: ArtworkCardRegistry = _new_registry_fixture()
	var parsed_cards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
	var seven_data: Dictionary = (parsed_cards as Dictionary).duplicate(true)
	(seven_data["cards"] as Array).append({
		"id": "art_unowned_probe", "title": "未拥有测试", "category": "classical_art",
		"image": "res://assets/artworks/art_titanic.webp", "epigraph": "x", "origin_note": "x", "enabled": true,
		"modifiers": [{"target": "flood", "stat_key": "crew.move_speed", "op": "MULT", "value": 0.2}],
	})
	reg6.load_from_data(seven_data)
	var orig_registry: ArtworkCardRegistry = art.get("_registry") as ArtworkCardRegistry
	art.set("_registry", reg6)
	var r_not_owned: Dictionary = art.try_mount(frame1, &"art_unowned_probe")
	art.set("_registry", orig_registry)
	_check(not bool(r_not_owned.get("ok", true)) and StringName(r_not_owned.get("reason", &"")) == &"not_owned" \
		and art.get_mounted_artwork(frame1) == LUOSHEN_ID \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), base_pump * 1.15),
		"A36 未拥有画作被拒且失败不摘除原画与 Buff")
	var r_same_again: Dictionary = art.try_mount(frame1, LUOSHEN_ID)
	_check(bool(r_same_again.get("ok", false)) and art.get_active_mounts().size() == 1 \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), base_pump * 1.15),
		"A37 重复挂同一画幂等返回 ok 且 Buff 不叠加")
	var r_dup_frame: Dictionary = art.try_mount(frame2, LUOSHEN_ID)
	_check(not bool(r_dup_frame.get("ok", true)) and StringName(r_dup_frame.get("reason", &"")) == &"already_mounted" \
		and int(r_dup_frame.get("holder_id", 0)) == frame1 and art.get_mounted_artwork(frame2) == &"",
		"A38 同一画作不可同时挂两框，返回 already_mounted 与原 holder_id")
	_check(is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), base_pump * 1.15),
		"A38 另一框挂载失败不影响原框 Buff")
	# A39 夜间后端拒绝编辑
	var mount_before_night: StringName = art.get_mounted_artwork(frame1)
	var pump_before_night: float = flood.get_compartment_pump_efficiency_multiplier(comp_id)
	cycle.phase = GameCycle.Phase.NIGHT
	var r_night_mount: Dictionary = art.try_mount(frame2, TITANIC_ID)
	var r_night_unmount: Dictionary = art.try_unmount(frame1)
	_check(not bool(r_night_mount.get("ok", true)) and StringName(r_night_mount.get("reason", &"")) == &"phase_locked" \
		and not bool(r_night_unmount.get("ok", true)) and StringName(r_night_unmount.get("reason", &"")) == &"phase_locked" \
		and art.get_mounted_artwork(frame1) == mount_before_night and art.get_mounted_artwork(frame2) == &"" \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), pump_before_night),
		"A39 夜间后端拒绝挂载/卸载且原挂载与 Buff 不变")
	cycle.phase = GameCycle.Phase.DAY
	# A40 哑 occupant ID
	_check(not art.is_art_frame(GridModel.NO_OCCUPANT) and not art.is_art_frame(999999), "A40 无效 occupant_id 不被识别为装饰框")
	# A41 挂载不影响占格与碰撞
	var occ_obj: GridModel.Occupant = grid.get_occupant(frame1)
	_check(occ_obj != null and occ_obj.passable and occ_obj.size == Vector2i(2, 1) \
		and grid.get_occupant_id_at(cells[0]) == frame1 \
		and grid.get_occupant_id_at(cells[0] + Vector2i.RIGHT) == frame1 \
		and bool(art.try_unmount(frame1).get("ok", false)),
		"A41 挂载/卸载不改变 2×1 可通行占格")
	if bridge != null:
		bridge.clear_all()
	_free_game(game)

# ———————————————————————— 5. 词条桥与撤销（A42–A54） ————————————————————————

func _test_bridge_and_undo() -> void:
	print("[Baton5 A42-A54 词条桥与撤销]")
	var gallery_path: String = _tmp_path("gallery_bridge.json")
	var game: Node = _spawn_game(8888, gallery_path)
	var grid: GridModel = game.get("_grid") as GridModel
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var hazards: HazardManager = game.get("_hazards") as HazardManager
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var player: Player = game.get("_player") as Player
	var ctl: BuildController = game.get("_controller") as BuildController
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	var bridge: ArtworkModifierBridge = game.get("_art_bridge") as ArtworkModifierBridge
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	econ.add_scrap(200, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(game)
	var cells: Array[Vector2i] = []
	var frames: Array[int] = []
	for i: int in range(3):
		var cell: Vector2i = _find_place_cell(game, FRAME_ID)
		var oid: int = _place_frame(game, cell)
		cells.append(cell)
		frames.append(oid)
	_check(frames[0] > 0 and frames[1] > 0 and frames[2] > 0, "A42 测试三座装饰框就绪")
	_grant_artworks(game, [LUOSHEN_ID, STARLIGHT_ID, TITANIC_ID, MATRIX_ID, MARIO_ID, HOLLOW_ID])
	flood.rebuild_topology()
	var comps: Array = flood.get_compartments()
	_check(not comps.is_empty(), "A42 分舱就绪")
	var comp_id: int = (comps[0] as FloodSystem.Compartment).id
	var stat_cell: Vector2i = cells[0]
	var base_captain_mult: float = player.visual_scale_mult
	var base_cell: Vector2i = player._cell
	var base_cell_size: float = player.get_cell_size()
	# A42 正负词条真实消费：超级马力欧
	_check(bool(art.try_mount(frames[0], MARIO_ID).get("ok", false)), "A42 挂载《超级马力欧》成功")
	_check(is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), 0.90), "A42 负向词条 crew.move_speed -10% 真实生效")
	_check(is_equal_approx(CrewTraits.work_rate(null, stat_cell, flood, &"repair", 1.0), 1.15), "A42 crew.repair_speed +15% 真实生效")
	_check(is_equal_approx(player.visual_scale_mult, base_captain_mult + 0.50), "A42 captain_scale_mult +0.50 施加到主控视觉缩放")
	_check(player._cell == base_cell and is_equal_approx(player.get_cell_size(), base_cell_size),
		"A42 船长缩放不改动碰撞格/占格位置")
	var r_unmount_cap: Dictionary = art.try_unmount(frames[0])
	_check(bool(r_unmount_cap.get("ok", false)) and is_equal_approx(player.visual_scale_mult, base_captain_mult),
		"A46 卸画后船长缩放恢复基线")
	var base_pump: float = flood.get_compartment_pump_efficiency_multiplier(comp_id)
	# A44 多框多词条并存
	_check(bool(art.try_mount(frames[0], LUOSHEN_ID).get("ok", false)), "A44 框1 挂《洛神赋图》")
	_check(bool(art.try_mount(frames[1], TITANIC_ID).get("ok", false)), "A44 框2 挂《泰坦尼克号》")
	_check(bool(art.try_mount(frames[2], HOLLOW_ID).get("ok", false)), "A44 框3 挂《空洞骑士》")
	_check(is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), base_pump * 1.15), "A42 pump_efficiency +15% 真实生效")
	_check(is_equal_approx(CrewTraits.work_rate(null, stat_cell, flood, &"bail", 1.0), 1.25), "A42 crew.bail_speed +25% 真实生效")
	_check(is_equal_approx(flood.local_stat(stat_cell, "leak_inflow_rate", 1.0), 1.10), "A43 leak_inflow_rate +10% 真实生效")
	_check(is_equal_approx(CrewTraits.reset_seconds(null, stat_cell, flood, 10.0), 8.0), "A43 crew.reset_seconds -20% 真实生效")
	_check(art.get_active_mounts().size() == 3, "A44 三框三画同时并存")
	# 黑客帝国：repair_speed +20% 与 move_speed -8%
	var r_swap_matrix: Dictionary = art.try_mount(frames[0], MATRIX_ID)
	_check(bool(r_swap_matrix.get("ok", false)) and is_equal_approx(CrewTraits.work_rate(null, stat_cell, flood, &"repair", 1.0), 1.20) \
		and is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), 0.92) \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), base_pump) \
		and art.get_artwork_holder(LUOSHEN_ID) == GridModel.NO_OCCUPANT,
		"A43 换画清除旧画 pump 词条并生效《黑客帝国》repair +20% / move -8%")
	# 星月夜移速
	var r_swap_star: Dictionary = art.try_mount(frames[0], STARLIGHT_ID)
	_check(bool(r_swap_star.get("ok", false)) and is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), 1.10) \
		and is_equal_approx(CrewTraits.work_rate(null, stat_cell, flood, &"repair", 1.0), 1.0) \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), base_pump) \
		and art.get_artwork_holder(MATRIX_ID) == GridModel.NO_OCCUPANT,
		"A45 换画彻底清除旧画词条并生效《星月夜》move_speed +10%")
	_check(bool(art.try_unmount(frames[0]).get("ok", false)) and is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), 1.0),
		"A45 卸画后 move_speed 清零")
	# A44 hazard 通道 + 多来源共存
	bridge.apply_frame(frames[0], [{"target": "hazard", "stat_key": "spawn_rate_mult", "op": "MULT", "value": 0.2}])
	_check(is_equal_approx(hazards.get_stat_modifier_stack().evaluate(1.0, &"spawn_rate_mult"), 1.2),
		"A44 词条桥 hazard 通道 spawn_rate_mult 生效")
	bridge.clear_frame(frames[0])
	_check(is_equal_approx(hazards.get_stat_modifier_stack().evaluate(1.0, &"spawn_rate_mult"), 1.0),
		"A45 clear_frame 清理 hazard 通道")
	# A52 清除单框不误伤其他框/难度/祈愿/航程修饰器
	flood.set_stat_modifier(&"difficulty_probe", &"crew.move_speed", ModifierStack.Op.MULT, 0.05, -1.0)
	flood.set_stat_modifier(&"prayer_probe", &"crew.repair_speed", ModifierStack.Op.MULT, 0.05, -1.0)
	hazards.set_stat_modifier(&"voyage_probe", &"spawn_rate_mult", ModifierStack.Op.MULT, 0.10, -1.0)
	_check(bool(art.try_mount(frames[0], STARLIGHT_ID).get("ok", false)), "A52 框1 挂《星月夜》")
	_check(is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), 1.15), "A52 挂载词条与难度探针共存")
	var pump_other_before: float = flood.get_compartment_pump_efficiency_multiplier(comp_id)
	_check(bool(art.try_unmount(frames[0]).get("ok", false)), "A52 清除框1 挂载")
	_check(is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), 1.05) \
		and is_equal_approx(CrewTraits.work_rate(null, stat_cell, flood, &"repair", 1.0), 1.05) \
		and is_equal_approx(CrewTraits.work_rate(null, stat_cell, flood, &"bail", 1.0), 1.25) \
		and is_equal_approx(CrewTraits.reset_seconds(null, stat_cell, flood, 10.0), 8.0) \
		and is_equal_approx(hazards.get_stat_modifier_stack().evaluate(1.0, &"spawn_rate_mult"), 1.10),
		"A52 清除单框不误伤其他框（泰坦尼克/空洞骑士）与难度/祈愿/航程修饰器")
	_check(is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_id), pump_other_before),
		"A52 清除单框后剩余水泵词条不变")
	flood.remove_stat_modifiers_by_source(&"difficulty_probe")
	flood.remove_stat_modifiers_by_source(&"prayer_probe")
	hazards.remove_stat_modifiers_by_source(&"voyage_probe")
	# 重新挂星月夜供后续撤销测试
	_check(bool(art.try_mount(frames[0], STARLIGHT_ID).get("ok", false)), "A47 撤销测试前重新挂载《星月夜》")
	_check(art.get_mounted_artwork(frames[1]) == TITANIC_ID and art.get_mounted_artwork(frames[2]) == HOLLOW_ID,
		"A47 框2/框3 挂载保持《泰坦尼克号》/《空洞骑士》")
	var move_before_remove: float = flood.local_stat(stat_cell, "crew.move_speed", 1.0)
	# A47 拆框立即清 Buff 并释放唯一占用
	var frame1_cell: Vector2i = cells[0]
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl.remove_at(frame1_cell), "A47 真实拆除框1 成功")
	_check(art.get_mounted_artwork(frames[0]) == &"" and art.get_artwork_holder(STARLIGHT_ID) == GridModel.NO_OCCUPANT \
		and is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), 1.0) \
		and is_equal_approx(CrewTraits.work_rate(null, stat_cell, flood, &"bail", 1.0), 1.25),
		"A47 拆框立刻清空该框 Buff、释放画作占用且不误伤框2")
	_check(art.owns(STARLIGHT_ID), "A47 拆框不丢失画作所有权")
	# A48 真实撤销（Ctrl+Z/HUD 同一通道）恢复挂载与 Buff
	_check(ctl.request_undo(), "A48 真实撤销恢复被拆框1")
	var restored_frame1: int = grid.get_occupant_id_at(frame1_cell)
	_check(restored_frame1 == frames[0] and art.get_mounted_artwork(restored_frame1) == STARLIGHT_ID \
		and art.get_artwork_holder(STARLIGHT_ID) == restored_frame1 \
		and is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), move_before_remove),
		"A48 画作未改挂时 Ctrl+Z/撤销恢复原挂载与原 Buff")
	# A49 已改挂时撤销仅恢复空框
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl.remove_at(frame1_cell), "A49 再次拆除挂有《星月夜》的框1")
	_check(bool(art.try_mount(frames[2], STARLIGHT_ID).get("ok", false)), "A49 在撤销前把《星月夜》改挂到框3")
	var move_after_remount: float = flood.local_stat(stat_cell, "crew.move_speed", 1.0)
	_check(ctl.request_undo(), "A49 撤销恢复被拆框1")
	var restored_frame1_b: int = grid.get_occupant_id_at(frame1_cell)
	_check(restored_frame1_b == frames[0] and art.get_mounted_artwork(restored_frame1_b) == &"" \
		and art.get_mounted_artwork(frames[2]) == STARLIGHT_ID \
		and art.get_artwork_holder(STARLIGHT_ID) == frames[2] \
		and is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), move_after_remount) \
		and is_equal_approx(flood.local_stat(stat_cell, "crew.move_speed", 1.0), 1.10),
		"A49 画作已改挂时撤销仅恢复空框，不重复挂载也不叠 Buff")
	# A50 新建复用 ID 不继承旧暂留画
	var new_game: Node = _spawn_game(8889, _tmp_path("gallery_reuse.json"))
	var n_grid: GridModel = new_game.get("_grid") as GridModel
	var n_ctl: BuildController = new_game.get("_controller") as BuildController
	var n_flood: FloodSystem = new_game.get("_flood") as FloodSystem
	var n_econ: ScrapEconomy = new_game.get("_economy") as ScrapEconomy
	var n_art: ArtworkSystem = new_game.get("_artworks") as ArtworkSystem
	n_econ.add_scrap(100, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(new_game)
	var n_cell: Vector2i = _find_place_cell(new_game, FRAME_ID)
	var n_frame: int = _place_frame(new_game, n_cell)
	_grant_artworks(new_game, [STARLIGHT_ID])
	_check(bool(n_art.try_mount(n_frame, STARLIGHT_ID).get("ok", false)), "A50 新沙盒框挂《星月夜》")
	n_flood.rebuild_topology()
	var n_comps: Array = n_flood.get_compartments()
	var n_comp_id: int = (n_comps[0] as FloodSystem.Compartment).id
	_check(is_equal_approx(n_flood.get_compartment_pump_efficiency_multiplier(n_comp_id), 1.0), "A50 初始泵效为基线")
	_check(n_ctl.request_undo(), "A50 撤销装饰框放置（此时画作被释放且 occupant id 可被复用）")
	var reused_cell: Vector2i = _find_place_cell(new_game, FRAME_ID)
	var reused_id: int = _place_frame(new_game, reused_cell)
	_check(reused_id == n_frame, "A50 新框复用同一 occupant id 以验证防误继承")
	n_art.reconcile_frames(true)
	_check(n_art.get_mounted_artwork(reused_id) == &"" and n_art.get_artwork_holder(STARLIGHT_ID) == GridModel.NO_OCCUPANT \
		and is_equal_approx(n_flood.local_stat(reused_cell, "crew.move_speed", 1.0), 1.0),
		"A50 新建复用 ID 不继承旧画作与旧 Buff")
	# 变体：拆框暂留后新建不同 ID 框也不继承，随后连续撤销恢复原框与画
	var n_cell2: Vector2i = _find_place_cell(new_game, FRAME_ID)
	var n_frame2: int = _place_frame(new_game, n_cell2)
	_grant_artworks(new_game, [STARLIGHT_ID])
	_check(bool(n_art.try_mount(n_frame2, STARLIGHT_ID).get("ok", false)), "A51 框2 挂《星月夜》供连续撤销测试")
	n_ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(n_ctl.remove_at(n_cell2), "A51 拆除框2 进入暂留")
	var n_cell3: Vector2i = _find_place_cell(new_game, FRAME_ID)
	var n_frame3: int = _place_frame(new_game, n_cell3)
	_check(n_frame3 > 0 and n_frame3 != n_frame2 and n_art.get_mounted_artwork(n_frame3) == &"",
		"A51 暂留期间新建框（不同 ID）不继承暂留画")
	_check(n_ctl.request_undo(), "A51 撤销新建框")
	_check(n_grid.get_occupant(n_frame3) == null, "A51 新建框已移除")
	_check(n_ctl.request_undo(), "A51 再撤销拆除恢复原框")
	var restored_n2: int = n_grid.get_occupant_id_at(n_cell2)
	_check(restored_n2 == n_frame2 and n_art.get_mounted_artwork(restored_n2) == STARLIGHT_ID \
		and n_flood.get_compartments().size() > 0 \
		and is_equal_approx(n_flood.local_stat(n_cell2, "crew.move_speed", 1.0), 1.10),
		"A51 连续撤销恢复原框并正确还原暂留画与 Buff")
	# A53/A54 分舱拓扑变化后水泵 Buff 重建且不叠加
	n_art.on_topology_changed()
	n_art.rebuild_modifiers()
	# 用泵效画验证拓扑变化后所有分舱均有且只有一份 +15%
	_grant_artworks(new_game, [LUOSHEN_ID])
	# 先拆回原框2挂画，改挂洛神
	_check(bool(n_art.try_unmount(restored_n2).get("ok", false)), "A53 卸下星月夜")
	_check(bool(n_art.try_mount(restored_n2, LUOSHEN_ID).get("ok", false)), "A53 挂载洛神赋图")
	n_flood.rebuild_topology()
	n_art.on_topology_changed()
	var topology_ok: bool = true
	for comp: FloodSystem.Compartment in n_flood.get_compartments():
		if not is_equal_approx(n_flood.get_compartment_pump_efficiency_multiplier(comp.id), 1.15):
			topology_ok = false
	_check(topology_ok and n_flood.get_compartments().size() > 0, "A53 分舱变化后所有分舱水泵词条正确重建为 +15%")
	n_art.rebuild_modifiers()
	n_art.rebuild_modifiers()
	topology_ok = true
	for comp: FloodSystem.Compartment in n_flood.get_compartments():
		if not is_equal_approx(n_flood.get_compartment_pump_efficiency_multiplier(comp.id), 1.15):
			topology_ok = false
	_check(topology_ok, "A54 重复 rebuild_modifiers/on_topology_changed 不叠加 Buff")
	_free_game(new_game)
	_free_game(game)

# ———————————————————————— 5.1A 补丁：双向防重叠（A55–A59） ————————————————————————

func _test_trait_overlap_blocking() -> void:
	print("[Baton5 A55-A59 装饰框双向防重叠（traits 驱动）]")
	EventBus.placement_rejected.connect(_on_placement_rejected)
	# —— 场景 A：1F 实心甲板 · 梯子 / 层内中线平台 / 通行 / 反向补梯 ——
	var game_a: Node = _spawn_game(9101, _tmp_path("gallery_overlap_a.json"))
	var ctl_a: BuildController = game_a.get("_controller") as BuildController
	var grid_a: GridModel = game_a.get("_grid") as GridModel
	var ops_a: M2DeckOps = game_a.get("_ops") as M2DeckOps
	var econ_a: ScrapEconomy = game_a.get("_economy") as ScrapEconomy
	var player_a: Player = game_a.get("_player") as Player
	econ_a.add_scrap(500, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(game_a)
	_check(ops_a.get_built_columns(0).has(2) and ops_a.get_built_columns(0).has(9), "A55 测区 1F 已扩出 2..9 列")
	# A55 正向：任一格已有梯子时，2×1 装饰框被实际建造路径拒绝（预览/点击同因）
	_check(ctl_a._try_build_ladder(Vector2i(2, 8)) and grid_a.ladders.has(Vector2i(2, 7)), "A55 前置：2 列建梯成功")
	ctl_a.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_a.select_block(FRAME_ID)
	var pr_ladder_first: StringName = _preview_reason(ctl_a, Vector2i(2, 8))
	_last_reject_reason = &""
	var placed_ladder_first: bool = ctl_a.place_at(Vector2i(2, 8))
	_check(not placed_ladder_first and pr_ladder_first == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and _last_reject_reason == pr_ladder_first \
		and grid_a.get_occupant_id_at(Vector2i(2, 8)) == GridModel.NO_OCCUPANT,
		"A55 有梯格禁放装饰框（梯占第 1 格）：预览与实际建造同因拒绝")
	ctl_a.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_a.remove_at(Vector2i(2, 8)) and not grid_a.ladders.has(Vector2i(2, 7)), "A55 前置：拆 2 列梯子")
	_check(ctl_a._try_build_ladder(Vector2i(3, 8)) and grid_a.ladders.has(Vector2i(3, 7)), "A55 前置：3 列建梯成功")
	ctl_a.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_a.select_block(FRAME_ID)
	var pr_ladder_second: StringName = _preview_reason(ctl_a, Vector2i(2, 8))
	_last_reject_reason = &""
	var placed_ladder_second: bool = ctl_a.place_at(Vector2i(2, 8))
	_check(not placed_ladder_second and pr_ladder_second == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and _last_reject_reason == pr_ladder_second \
		and grid_a.get_occupant_id_at(Vector2i(2, 8)) == GridModel.NO_OCCUPANT,
		"A55 有梯格禁放装饰框（梯占第 2 格）：预览与实际建造同因拒绝")
	ctl_a.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_a.remove_at(Vector2i(3, 8)) and not grid_a.ladders.has(Vector2i(3, 7)), "A55 前置：拆 3 列梯子")
	# A56 正向：层内中线平台压覆任一格顶边 → 装饰框被拒
	_check(ctl_a._try_build_platform(Vector2i(2, 8)) and grid_a.is_platform(Vector2i(2, 7)), "A56 前置：2 列层内中线平台建成")
	ctl_a.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_a.select_block(FRAME_ID)
	var pr_mid_first: StringName = _preview_reason(ctl_a, Vector2i(2, 8))
	_last_reject_reason = &""
	var placed_mid_first: bool = ctl_a.place_at(Vector2i(2, 8))
	_check(not placed_mid_first and pr_mid_first == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and _last_reject_reason == pr_mid_first, "A56 平台位禁放装饰框（中线平台压第 1 格顶边）")
	_check(ctl_a._try_build_platform(Vector2i(4, 8)) and grid_a.is_platform(Vector2i(4, 7)), "A56 前置：4 列层内中线平台建成")
	var pr_mid_second: StringName = _preview_reason(ctl_a, Vector2i(3, 8))
	_last_reject_reason = &""
	var placed_mid_second: bool = ctl_a.place_at(Vector2i(3, 8))
	_check(not placed_mid_second and pr_mid_second == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and _last_reject_reason == pr_mid_second, "A56 平台位禁放装饰框（中线平台压第 2 格顶边）")
	_check(ctl_a._try_remove_m2(Vector2i(2, 7), M2DeckOps.REMOVE_PLATFORM) and not grid_a.is_platform(Vector2i(2, 7)), "A56 前置：拆 2 列平台")
	_check(ctl_a._try_remove_m2(Vector2i(4, 7), M2DeckOps.REMOVE_PLATFORM) and not grid_a.is_platform(Vector2i(4, 7)), "A56 前置：拆 4 列平台")
	# A57 反向：实心 2 格放好装饰框后，任一格补梯被拒；框外列仍可建梯
	ctl_a.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_a.select_block(FRAME_ID)
	_check(ctl_a.place_at(Vector2i(3, 8)) and grid_a.get_occupant_id_at(Vector2i(3, 8)) > 0 \
		and grid_a.get_occupant_id_at(Vector2i(4, 8)) == grid_a.get_occupant_id_at(Vector2i(3, 8)),
		"A57 前置：完整 2 格实心甲板建好 2×1 装饰框")
	ctl_a.set_mode(BuildController.BuildMode.BUILD_LADDER)
	var pr_ladder_rev_a: StringName = _preview_reason(ctl_a, Vector2i(3, 8))
	_last_reject_reason = &""
	var ladder_rev_a: bool = ctl_a._try_build_ladder(Vector2i(3, 8))
	var pr_ladder_rev_b: StringName = _preview_reason(ctl_a, Vector2i(4, 8))
	_last_reject_reason = &""
	var ladder_rev_b: bool = ctl_a._try_build_ladder(Vector2i(4, 8))
	_check(not ladder_rev_a and not ladder_rev_b and pr_ladder_rev_a == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and pr_ladder_rev_b == M2DeckOps.ERR_NO_LADDER_OVERLAP and _last_reject_reason == pr_ladder_rev_b \
		and not grid_a.ladders.has(Vector2i(3, 7)) and not grid_a.ladders.has(Vector2i(4, 7)),
		"A57 已放装饰框禁补梯子（框占任意 1 格均拒绝且预览/建造一致）")
	_check(ctl_a._try_build_ladder(Vector2i(5, 8)) and grid_a.ladders.has(Vector2i(5, 7)),
		"A57 框外普通列仍可正常建梯（验证仅由 trait 局部拦截）")
	ctl_a.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_a.remove_at(Vector2i(5, 8)) and not grid_a.ladders.has(Vector2i(5, 7)), "A57 清理框外测试梯")
	# A58 通行：船长与船员仍可横向走过装饰框占用的 2 格
	var path: Array[Vector2i] = CrewNavigator.find_path(grid_a, ops_a, Vector2i(5, 8), Vector2i(2, 8))
	_check(path == [Vector2i(5, 8), Vector2i(4, 8), Vector2i(3, 8), Vector2i(2, 8)] \
		and CrewNavigator.can_stand(grid_a, ops_a, Vector2i(3, 8)) \
		and CrewNavigator.can_stand(grid_a, ops_a, Vector2i(4, 8)),
		"A58 船员寻路可沿装饰框所在 2 格横向直行")
	var player_walk_start: Vector2i = player_a.get_grid_cell()
	var walked: bool = player_walk_start == Vector2i(5, 8)
	for _step: int in range(3):
		if not walked or not player_a.try_move(Vector2i(-1, 0)):
			walked = false
			break
		player_a.advance(2.0)
	_check(walked and player_a.get_grid_cell() == Vector2i(2, 8),
		"A58 船长可正常横向走过装饰框所在 2 格")
	_free_game(game_a)
	# —— 场景 B：2F 拆板位平台 / 拆板空洞 / 已放装饰框反向拦截拆板架台 ——
	var game_b: Node = _spawn_game(9102, _tmp_path("gallery_overlap_b.json"))
	var ctl_b: BuildController = game_b.get("_controller") as BuildController
	var grid_b: GridModel = game_b.get("_grid") as GridModel
	var ops_b: M2DeckOps = game_b.get("_ops") as M2DeckOps
	var econ_b: ScrapEconomy = game_b.get("_economy") as ScrapEconomy
	econ_b.add_scrap(600, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(game_b)
	var upper_ok: bool = true
	for column: int in [4, 3, 2, 5, 6]:
		if not ctl_b._try_build_upper_deck(Vector2i(column, 6)):
			upper_ok = false
	_check(upper_ok and ops_b.get_built_columns(1).has(2) and ops_b.get_built_columns(1).has(6), "A56 前置：2F 2..6 列加盖成功")
	_check(ctl_b._try_toggle_floor(Vector2i(3, 6)) and ctl_b._try_build_platform(Vector2i(3, 6)) \
		and grid_b.is_platform(Vector2i(3, 6)), "A56 前置：2F 3 列拆板位平台建成")
	ctl_b.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_b.select_block(FRAME_ID)
	var pr_gap_first: StringName = _preview_reason(ctl_b, Vector2i(3, 6))
	_last_reject_reason = &""
	var placed_gap_first: bool = ctl_b.place_at(Vector2i(3, 6))
	var pr_gap_second: StringName = _preview_reason(ctl_b, Vector2i(2, 6))
	_last_reject_reason = &""
	var placed_gap_second: bool = ctl_b.place_at(Vector2i(2, 6))
	_check(not placed_gap_first and not placed_gap_second \
		and pr_gap_first == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and pr_gap_second == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and _last_reject_reason == pr_gap_second,
		"A56 平台位禁放装饰框（拆板位平台占 2 格任一侧均拒绝）")
	_check(ctl_b._try_toggle_floor(Vector2i(4, 6)) and grid_b.open_floors.has(Vector2i(4, 6)), "A56 前置：2F 4 列拆板留洞")
	ctl_b.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_b.select_block(FRAME_ID)
	var pr_open_floor: StringName = _preview_reason(ctl_b, Vector2i(4, 6))
	_last_reject_reason = &""
	var placed_open_floor: bool = ctl_b.place_at(Vector2i(4, 6))
	_check(not placed_open_floor and pr_open_floor == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and _last_reject_reason == pr_open_floor,
		"A56 脚底非完整实心楼板（拆板留洞）禁放装饰框")
	# 2F 5..6 实心甲板放框，反向验证拆板 / 架台 / 紧邻边平台全被拒
	_check(ctl_b.place_at(Vector2i(5, 6)) and grid_b.get_occupant_id_at(Vector2i(5, 6)) > 0,
		"A58 前置：2F 5..6 实心甲板建好装饰框")
	ctl_b.set_mode(BuildController.BuildMode.TOGGLE_FLOOR)
	var pr_toggle_5: StringName = _preview_reason(ctl_b, Vector2i(5, 6))
	_last_reject_reason = &""
	var toggle_5: bool = ctl_b._try_toggle_floor(Vector2i(5, 6))
	var pr_toggle_6: StringName = _preview_reason(ctl_b, Vector2i(6, 6))
	_last_reject_reason = &""
	var toggle_6: bool = ctl_b._try_toggle_floor(Vector2i(6, 6))
	_check(not toggle_5 and not toggle_6 \
		and pr_toggle_5 == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and pr_toggle_6 == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and _last_reject_reason == pr_toggle_6 \
		and not grid_b.open_floors.has(Vector2i(5, 6)) and not grid_b.open_floors.has(Vector2i(6, 6)),
		"A58 已放装饰框禁拆脚底实心楼板（框占 2 格均拒绝且预览/建造一致）")
	ctl_b.set_mode(BuildController.BuildMode.BUILD_PLATFORM)
	var pr_plat_5: StringName = _preview_reason(ctl_b, Vector2i(5, 6))
	_last_reject_reason = &""
	var plat_5: bool = ctl_b._try_build_platform(Vector2i(5, 6))
	var pr_plat_6: StringName = _preview_reason(ctl_b, Vector2i(6, 6))
	_last_reject_reason = &""
	var plat_6: bool = ctl_b._try_build_platform(Vector2i(6, 6))
	_check(not plat_5 and not plat_6 \
		and pr_plat_5 == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and pr_plat_6 == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and _last_reject_reason == pr_plat_6 \
		and not grid_b.is_platform(Vector2i(5, 5)) and not grid_b.is_platform(Vector2i(6, 5)),
		"A58 已放装饰框禁架重叠平台（中线上方与框占 2 格均拒绝）")
	var pr_plat_adj: StringName = _preview_reason(ctl_b, Vector2i(4, 6))
	_last_reject_reason = &""
	var plat_adj: bool = ctl_b._try_build_platform(Vector2i(4, 6))
	_check(not plat_adj and pr_plat_adj == M2DeckOps.ERR_NO_PLATFORM_OVERLAP \
		and _last_reject_reason == pr_plat_adj and not grid_b.is_platform(Vector2i(4, 6)),
		"A58 紧邻装饰框的拆板位平台架设被拒绝（紧邻边拦截）")
	_check(FurnitureSpace.MESSAGES.get(M2DeckOps.ERR_NO_LADDER_OVERLAP, "") == "不能与梯子重叠" \
		and FurnitureSpace.MESSAGES.get(M2DeckOps.ERR_NO_PLATFORM_OVERLAP, "") == "不能与平台重叠，需完整实心甲板",
		"A59 两种防重叠拒绝均提供清晰中文提示")
	_free_game(game_b)
	EventBus.placement_rejected.disconnect(_on_placement_rejected)


# ———————————————————————— 6. 存读档与永久图鉴（S01–S20） ————————————————————————

func _test_save_load_and_gallery() -> void:
	print("[Baton5 S01-S20 存读档与永久图鉴]")
	# S08 Store 首次/重复 unlock、dirty、排序
	var store_path: String = _tmp_path("gallery_store_basic.json")
	var store: ArtGalleryStore = ArtGalleryStore.new(store_path)
	_check(store.get_path() == store_path, "S15 Store 支持注入隔离路径")
	var changed_count: Array = [0]
	store.changed.connect(func() -> void: changed_count[0] += 1)
	_check(store.unlock("art_b") == true, "S08 首次 unlock 返回 true")
	_check(store.unlock("art_b") == false and store.unlock("art_a") == true, "S08 重复 unlock 返回 false，新 ID 返回 true")
	_check(store.is_unlocked("art_b") and store.get_unlocked_ids() == [&"art_a", &"art_b"] \
		and store.is_dirty() and changed_count[0] == 2, "S08 内存解锁/排序/dirty/changed 正确")
	_check(store.save_store() and not store.is_dirty() and store.get_last_error() == OK, "S09 save_store 成功并清 dirty")
	var store_reload: ArtGalleryStore = ArtGalleryStore.new(store_path)
	_check(store_reload.load_store() and store_reload.is_unlocked("art_a") and store_reload.is_unlocked("art_b") \
		and not store_reload.is_dirty(), "S09 Store 存读档往返一致")
	# S09 未知字符串 ID 保留
	var unknown_store_path: String = _tmp_path("gallery_store_unknown.json")
	_write_text_file(unknown_store_path, JSON.stringify({"version": 1, "unlocked_ids": ["future_unknown_art_x"]}))
	var unknown_store: ArtGalleryStore = ArtGalleryStore.new(unknown_store_path)
	_check(unknown_store.load_store() and unknown_store.is_unlocked("future_unknown_art_x"), "S09 保留未知字符串 ID")
	unknown_store.unlock("art_new_known")
	_check(unknown_store.save_store(), "S09 未知 ID 合并写盘成功")
	var unknown_store2: ArtGalleryStore = ArtGalleryStore.new(unknown_store_path)
	_check(unknown_store2.load_store() and unknown_store2.is_unlocked("future_unknown_art_x") \
		and unknown_store2.is_unlocked("art_new_known"), "S09 未知字符串 ID 写盘后仍保留")
	# S10 写盘失败置 dirty 且不丢内存解锁（以已存在目录作为存储路径，触发写盘保护失败）
	var bad_dir_path: String = _tmp_path("bad_gallery_dir")
	DirAccess.make_dir_recursive_absolute(bad_dir_path)
	var bad_store: ArtGalleryStore = ArtGalleryStore.new(bad_dir_path)
	_check(bad_store.unlock("art_keep_memory") == true and bad_store.is_dirty(), "S10 解锁进入内存并标 dirty")
	var save_bad: bool = bad_store.save_store()
	_check(not save_bad and bad_store.is_dirty() and bad_store.get_last_error() != OK \
		and bad_store.is_unlocked("art_keep_memory"), "S10 写盘失败保持 dirty 且不丢失内存解锁")
	# S11 保存前合并磁盘已有有效集合
	var merge_path: String = _tmp_path("gallery_store_merge.json")
	_write_text_file(merge_path, JSON.stringify({"version": 1, "unlocked_ids": ["disk_a", "disk_b"]}))
	var merge_store: ArtGalleryStore = ArtGalleryStore.new(merge_path)
	merge_store.unlock("memory_c")
	_check(merge_store.save_store(), "S11 未先读取的 Store 保存成功")
	var merge_check: ArtGalleryStore = ArtGalleryStore.new(merge_path)
	_check(merge_check.load_store() and merge_check.is_unlocked("disk_a") and merge_check.is_unlocked("disk_b") \
		and merge_check.is_unlocked("memory_c"), "S11 保存前合并磁盘已有有效集合")
	# S12 备份恢复：先造出 .bak
	var bak_path: String = _tmp_path("gallery_store_bak.json")
	_write_text_file(bak_path, JSON.stringify({"version": 1, "unlocked_ids": ["old_a"]}))
	var bak_store: ArtGalleryStore = ArtGalleryStore.new(bak_path)
	bak_store.unlock("old_b")
	_check(bak_store.save_store(), "S12 首次写盘生成正式文件")
	# 第二次写盘前让正式文件有效，从而生成 .bak
	bak_store.unlock("old_c")
	_check(bak_store.save_store() and FileAccess.file_exists(bak_path + ".bak"), "S12 第二次写盘生成 .bak 备份")
	_write_text_file(bak_path, "{ broken json")
	var bak_recover: ArtGalleryStore = ArtGalleryStore.new(bak_path)
	var bak_loaded: bool = bak_recover.load_store()
	_check(bak_loaded and bak_recover.get_last_error() == OK \
		and bak_recover.is_unlocked("old_a") and bak_recover.is_unlocked("old_b") \
		and not bak_recover.is_unlocked("old_c"),
		"S12 正式文件损坏时从 .bak 恢复有效集合")
	# S13 正式与备份都损坏时从完整 .tmp 恢复
	var tmp_path_file: String = _tmp_path("gallery_store_tmp.json")
	_write_text_file(tmp_path_file, "{ broken primary")
	_write_text_file(tmp_path_file + ".bak", "{ broken backup")
	_write_text_file(tmp_path_file + ".tmp", JSON.stringify({"version": 1, "unlocked_ids": ["tmp_art"]}))
	var tmp_store: ArtGalleryStore = ArtGalleryStore.new(tmp_path_file)
	_check(tmp_store.load_store() and tmp_store.is_unlocked("tmp_art"), "S13 正式与备份损坏时从完整 .tmp 恢复")
	# S14 双毁且无完整 tmp 时降级为空集合
	var dead_path: String = _tmp_path("gallery_store_dead.json")
	_write_text_file(dead_path, "{ broken primary")
	_write_text_file(dead_path + ".bak", "{ broken backup")
	_write_text_file(dead_path + ".tmp", "{ broken tmp")
	var dead_store: ArtGalleryStore = ArtGalleryStore.new(dead_path)
	_check(not dead_store.load_store() and dead_store.get_unlocked_ids().is_empty() \
		and dead_store.get_last_error() != OK and not dead_store.is_dirty(),
		"S14 正式/备份/临时全毁时降级为空集合")
	# ---- 沙盒存读档 ----
	# S01 缺 artworks 键旧档兼容
	var g1_gallery: String = _tmp_path("gallery_save_g1.json")
	var game1: Node = _spawn_game(13579, g1_gallery)
	var grid1: GridModel = game1.get("_grid") as GridModel
	var econ1: ScrapEconomy = game1.get("_economy") as ScrapEconomy
	var ctl1: BuildController = game1.get("_controller") as BuildController
	var art1: ArtworkSystem = game1.get("_artworks") as ArtworkSystem
	var flood1: FloodSystem = game1.get("_flood") as FloodSystem
	econ1.add_scrap(200, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(game1)
	var save_cells: Array[Vector2i] = []
	var save_frames: Array[int] = []
	for i: int in range(3):
		var c: Vector2i = _find_place_cell(game1, FRAME_ID)
		var o: int = _place_frame(game1, c)
		save_cells.append(c)
		save_frames.append(o)
	_grant_artworks(game1, [LUOSHEN_ID, TITANIC_ID, STARLIGHT_ID])
	flood1.rebuild_topology()
	_check(bool(art1.try_mount(save_frames[0], LUOSHEN_ID).get("ok", false)), "S02 框1 挂《洛神赋图》")
	_check(bool(art1.try_mount(save_frames[1], TITANIC_ID).get("ok", false)), "S02 框2 挂《泰坦尼克号》")
	# 写入 miss_streak/salvage_serial 快照字段
	art1.set("_miss_streak", 2)
	art1.set("_salvage_serial", 7)
	var full_snapshot: Dictionary = game1.call("export_state") as Dictionary
	_check(full_snapshot.has("artworks"), "S18 export_state 顶层追加 artworks")
	var exported_art: Dictionary = full_snapshot.get("artworks", {}) as Dictionary
	_check(int(exported_art.get("version", 0)) == 1 and exported_art.has("owned_ids") \
		and exported_art.has("miss_streak") and exported_art.has("salvage_serial") and exported_art.has("mounts") \
		and not exported_art.has("detached_mounts"), "S18 导出结构字段齐全且不含暂留")
	var mounts_exported: Dictionary = exported_art.get("mounts", {}) as Dictionary
	_check(mounts_exported.size() == 2 and mounts_exported.has(str(save_frames[0])) \
		and typeof(mounts_exported.keys()[0]) == TYPE_STRING \
		and str(mounts_exported[str(save_frames[0])]) == String(LUOSHEN_ID),
		"S18 mounts 键值均转字符串并仅含现存合法装饰框")
	# S02 完整导出恢复
	var g2_gallery: String = _tmp_path("gallery_save_g2.json")
	var game2: Node = _spawn_game(24680, g2_gallery)
	var art2: ArtworkSystem = game2.get("_artworks") as ArtworkSystem
	var flood2: FloodSystem = game2.get("_flood") as FloodSystem
	var grid2: GridModel = game2.get("_grid") as GridModel
	_check(bool(game2.call("import_state", full_snapshot)), "S02 完整快照导入成功")
	var imported_art: Dictionary = art2.export_state()
	_check(imported_art.get("owned_ids", []) == exported_art.get("owned_ids", []) \
		and int(imported_art.get("miss_streak", -1)) == 2 and int(imported_art.get("salvage_serial", -1)) == 7 \
		and art2.get_mounted_artwork(save_frames[0]) == LUOSHEN_ID \
		and art2.get_mounted_artwork(save_frames[1]) == TITANIC_ID,
		"S02 导出恢复 owned/miss_streak/serial/mounts 完全一致")
	var comps2: Array = flood2.get_compartments()
	_check(not comps2.is_empty() \
		and is_equal_approx(flood2.get_compartment_pump_efficiency_multiplier((comps2[0] as FloodSystem.Compartment).id), 1.15) \
		and is_equal_approx(CrewTraits.work_rate(null, save_cells[0], flood2, &"bail", 1.0), 1.25) \
		and is_equal_approx(flood2.local_stat(save_cells[0], "leak_inflow_rate", 1.0), 1.10),
		"S02 读档后有效 Buff 统一重挂生效")
	# S05 连续导入不叠 Buff
	_check(bool(game2.call("import_state", full_snapshot)) and bool(game2.call("import_state", full_snapshot)),
		"S05 连续重复导入成功")
	comps2 = flood2.get_compartments()
	_check(is_equal_approx(flood2.get_compartment_pump_efficiency_multiplier((comps2[0] as FloodSystem.Compartment).id), 1.15) \
		and is_equal_approx(CrewTraits.work_rate(null, save_cells[0], flood2, &"bail", 1.0), 1.25) \
		and art2.get_active_mounts().size() == 2,
		"S05 连续导入不叠加 Buff 也不增加挂载数")
	# S06 导入不触发 acquired / gallery.unlock
	var acq_count: Array = [0]
	var gallery_changed: Array = [0]
	art2.acquired.connect(func(_id: StringName, _first: bool) -> void: acq_count[0] += 1)
	var gallery2: ArtGalleryStore = game2.get("_art_gallery") as ArtGalleryStore
	gallery2.changed.connect(func() -> void: gallery_changed[0] += 1)
	_check(bool(game2.call("import_state", full_snapshot)), "S06 再次导入用于信号隔离检查")
	_check(acq_count[0] == 0 and gallery_changed[0] == 0 and not gallery2.is_unlocked(String(LUOSHEN_ID)) \
		and art2.owns(LUOSHEN_ID), "S06 import_state 禁止触发 acquired 与 gallery.unlock")
	# S19 artworks 空字典导入
	var empty_art_save: Dictionary = game2.call("export_state") as Dictionary
	empty_art_save["artworks"] = {}
	_check(bool(game2.call("import_state", empty_art_save)) and art2.get_owned_ids().is_empty() \
		and art2.get_active_mounts().is_empty(), "S19 artworks 为空字典时安全清空导入")
	_free_game(game2)
	# S03 暂留不入档
	ctl1.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl1.remove_at(save_cells[0]), "S03 拆除框1 形成暂留")
	var detached_snapshot: Dictionary = game1.call("export_state") as Dictionary
	var det_art: Dictionary = detached_snapshot.get("artworks", {}) as Dictionary
	var det_mounts: Dictionary = det_art.get("mounts", {}) as Dictionary
	_check(not det_mounts.has(str(save_frames[0])) and det_mounts.size() == 1 \
		and art1.owns(LUOSHEN_ID), "S03 拆除暂留不入导出 mounts 但所有权保留")
	var game3: Node = _spawn_game(11223, _tmp_path("gallery_save_g3.json"))
	var art3: ArtworkSystem = game3.get("_artworks") as ArtworkSystem
	_check(bool(game3.call("import_state", detached_snapshot)), "S03 暂留快照导入成功")
	_check(art3.get_active_mounts().size() == 1 and art3.get_artwork_holder(LUOSHEN_ID) == GridModel.NO_OCCUPANT \
		and art3.owns(LUOSHEN_ID), "S03 导入后暂留画不恢复也不丢失")
	_free_game(game3)
	_free_game(game1)
	# S04 伪造/重复坏档过滤
	var filter_game: Node = _spawn_game(5566, _tmp_path("gallery_save_filter.json"))
	var f_econ: ScrapEconomy = filter_game.get("_economy") as ScrapEconomy
	var f_grid: GridModel = filter_game.get("_grid") as GridModel
	var f_art: ArtworkSystem = filter_game.get("_artworks") as ArtworkSystem
	var f_flood: FloodSystem = filter_game.get("_flood") as FloodSystem
	f_econ.add_scrap(200, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(filter_game)
	var f_cells: Array[Vector2i] = []
	var f_frames: Array[int] = []
	for i: int in range(2):
		var fc: Vector2i = _find_place_cell(filter_game, FRAME_ID)
		var fo: int = _place_frame(filter_game, fc)
		f_cells.append(fc)
		f_frames.append(fo)
	f_flood.rebuild_topology()
	var non_frame_id: int = GridModel.NO_OCCUPANT
	for occ: GridModel.Occupant in f_grid.get_all_occupants():
		if not occ.has_trait("art_frame"):
			non_frame_id = occ.id
			break
	var forged_mounts: Dictionary = {}
	forged_mounts["bad"] = "art_luoshen_farewell"
	forged_mounts["999999"] = "art_luoshen_farewell"
	forged_mounts[str(non_frame_id)] = "art_the_starry_night"
	forged_mounts[str(f_frames[0])] = "art_luoshen_farewell"
	forged_mounts[str(f_frames[1])] = "art_luoshen_farewell"
	# 故意把重复画作放在两个合法框上：按 occupant_id 升序保留首条
	var forged_state: Dictionary = {
		"version": 1,
		"owned_ids": ["art_luoshen_farewell", "art_luoshen_farewell", "fake_art_id", "art_the_starry_night", 123, "", "art_titanic"],
		"miss_streak": -5,
		"salvage_serial": "bad",
		"mounts": forged_mounts,
	}
	f_art.import_state(forged_state, 5566)
	var f_export: Dictionary = f_art.export_state()
	var f_owned: Array = f_export.get("owned_ids", []) as Array
	var f_mounts: Dictionary = f_export.get("mounts", {}) as Dictionary
	var low_frame: int = mini(f_frames[0], f_frames[1])
	var high_frame: int = maxi(f_frames[0], f_frames[1])
	_check(f_owned.size() == 3 and f_owned.has(String(LUOSHEN_ID)) and f_owned.has(String(STARLIGHT_ID)) \
		and f_owned.has(String(TITANIC_ID)) and not f_owned.has("fake_art_id"),
		"S04 伪造 owned_ids 去重并过滤无效 ID")
	_check(int(f_export.get("miss_streak", -1)) == 0 and int(f_export.get("salvage_serial", -1)) == 0,
		"S04 非法负数/字符串进度字段回退为 0")
	_check(f_mounts.size() == 1 and f_mounts.has(str(low_frame)) \
		and str(f_mounts[str(low_frame)]) == String(LUOSHEN_ID) \
		and not f_mounts.has(str(non_frame_id)) and not f_mounts.has("999999") and not f_mounts.has("bad"),
		"S04 坏 occupant/非装饰框/重复画作按 occupant_id 升序保留首条")
	# 挂载引用未拥有画作被过滤
	f_art.import_state({
		"version": 1, "owned_ids": ["art_the_starry_night"],
		"mounts": {str(f_frames[0]): "art_luoshen_farewell", str(f_frames[1]): "art_the_starry_night"},
	}, 5566)
	_check(f_art.get_active_mounts().size() == 1 and f_art.get_mounted_artwork(f_frames[1]) == STARLIGHT_ID \
		and f_art.get_mounted_artwork(f_frames[0]) == &"",
		"S04 挂载引用未拥有画作被过滤，合法挂载保留")
	# S01 缺 artworks 键旧档兼容：清空当前画作状态并成功导入
	var old_save: Dictionary = filter_game.call("export_state") as Dictionary
	old_save.erase("artworks")
	_check(bool(filter_game.call("import_state", old_save)) \
		and f_art.get_owned_ids().is_empty() and f_art.get_active_mounts().is_empty(),
		"S01 缺 artworks 键旧档兼容导入并清空本局画作状态")
	_free_game(filter_game)
	# S07/S16 新开局清本局但保留永久图鉴；注入图鉴路径被实际写盘
	var run_gallery_path: String = _tmp_path("gallery_cross_run.json")
	var first_run: Node = _spawn_game(31415, run_gallery_path)
	var first_art: ArtworkSystem = first_run.get("_artworks") as ArtworkSystem
	var guard: int = 0
	while first_art.get_owned_ids().is_empty() and guard < 60:
		first_art.resolve_salvage(1 + guard / 8)
		guard += 1
	var first_owned: Array = first_art.get_owned_ids()
	_check(not first_owned.is_empty() and FileAccess.file_exists(run_gallery_path),
		"S16 注入图鉴路径在真实掉落时被原子写盘")
	var first_id: String = String(first_owned[0])
	var first_gallery: ArtGalleryStore = first_run.get("_art_gallery") as ArtGalleryStore
	_check(first_gallery.is_unlocked(first_id), "S07 永久图鉴记录首次解锁画作")
	_free_game(first_run)
	var second_run: Node = _spawn_game(27182, run_gallery_path)
	var second_art: ArtworkSystem = second_run.get("_artworks") as ArtworkSystem
	var second_gallery: ArtGalleryStore = second_run.get("_art_gallery") as ArtGalleryStore
	_check(second_art.get_owned_ids().is_empty(), "S07 新开局清空本局已拥有画作")
	_check(second_gallery.is_unlocked(first_id), "S07 新开局保留永久图鉴解锁记录")
	# S17 续抽一致性（沙盒层）
	var g2_snapshot: Dictionary = second_run.call("export_state") as Dictionary
	var resume_game: Node = _spawn_game(27182, _tmp_path("gallery_resume.json"))
	var resume_art: ArtworkSystem = resume_game.get("_artworks") as ArtworkSystem
	_check(bool(resume_game.call("import_state", g2_snapshot)), "S17 空画作沙盒快照导入成功")
	var resume_results_1: Array = []
	var resume_results_2: Array = []
	for i: int in range(8):
		resume_results_1.append(str(second_art.resolve_salvage(2 + i / 4).get("artwork_id", "")))
		resume_results_2.append(str(resume_art.resolve_salvage(2 + i / 4).get("artwork_id", "")))
	_check(resume_results_1 == resume_results_2, "S17 沙盒导入前后续抽序列一致")
	_free_game(resume_game)
	_free_game(second_run)

func _write_text_file(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(text)
	file.close()
