extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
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
	await _test_frontend_render_and_click()
	_test_frontend_wonder_and_origins()
	await _test_frontend_freeze_and_input_lock()
	await _test_frontend_gallery_entries()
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


## 5.1B：首次获得名作会经 call_deferred 弹出奇观演出；同步测试里手动触发该延迟调用并关闭，
## 避免模态锁阻塞后续事件/建造断言。
func _drain_artwork_wonder(game: Node) -> void:
	var modal: ArtworkModal = game.get("_artwork_modal") as ArtworkModal
	if bool(game.get("_presentation_scheduled")):
		game.call("_deferred_present_wonder")
	if modal != null and modal.is_open():
		modal.close_all()


func _preview_reason(ctl: BuildController, cell: Vector2i) -> StringName:
	return StringName(ctl.get_preview_state(cell).get("reason", &""))


## 第 8 棒：图鉴分母按基础名作统计（差分不计入分母、未解锁不渲染）。
func _base_category_count(reg: ArtworkCardRegistry, category: String) -> int:
	var count: int = 0
	for bid_var: Variant in reg.get_base_cards():
		var bid: StringName = bid_var as StringName
		if reg.is_enabled(bid) and str(reg.get_card(bid).get("category", "")) == category:
			count += 1
	return count

# ———————————————————————— 1. 注册表与数据（A01–A09） ————————————————————————

func _test_registry_and_data() -> void:
	print("[Baton5 A01-A09 注册表与数据]")
	var reg: ArtworkCardRegistry = _new_registry_fixture()
	_check(reg.get_validation_errors().is_empty(), "A01 正式画作卡带无校验错误")
	# 25d 授权同步：合入 25b 后共 133 张启用卡（130 基础 + 2 隐藏差分 + 1 全收集典藏）。
	_check(reg.get_card_count() == Baseline.count("artworks") and reg.get_enabled_ids().size() == Baseline.count("artworks"), "A01 正式卡带加载 133 张真实启用卡（130 基础 + 2 隐藏差分 + 1 典藏）")
	_check(reg.get_reveal_sfx_id() == &"artwork_reveal", "A01 reveal_sfx 正确")
	var base_ids: Array = reg.get_base_cards()
	var base_classical: int = 0
	var base_film: int = 0
	var base_video: int = 0
	for bid_var: Variant in base_ids:
		var bid: StringName = bid_var as StringName
		match str(reg.get_card(bid).get("category", "")):
			"classical_art":
				base_classical += 1
			"film_tv":
				base_film += 1
			"video_game":
				base_video += 1
	var variant_count: int = 0
	for cid_var: StringName in reg.get_all_ids():
		if reg.is_variant(cid_var):
			variant_count += 1
	# 25d 授权同步：130 基础名作三类 50 / 47 / 33 + 2 隐藏差分。
	_check(base_ids.size() == Baseline.count("base_artworks") and base_classical == Baseline.count("classical_art") and base_film == Baseline.count("film_tv") and base_video == Baseline.count("video_game") \
		and variant_count == 2, "A02 130 基础名作三类 50 / 47 / 33 + 2 隐藏差分")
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
	_check(all_images_ok, "A03 99 张真实 .webp 资源全部存在")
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
	_check(str(reg.get_card(MARIO_ID).get("title", "")) == "1-1", "A05 get_card 返回副本隔离外部修改")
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
	# 25d 授权同步：130 基础卡，内存注入第 131 张卡后总计 134。
	_check(reg7.load_from_data(injected_data) and reg7.get_card_count() == reg.get_card_count() + 1 \
		and reg7.get_enabled_ids().has(&"art_injected_probe"), "A06 内存注入第 131 张基础卡进入注册表")
	var sys7: ArtworkSystem = _new_sys(reg7, null, null, null, null, 9001)
	var got_injected: bool = false
	for i: int in range(1200):
		var res: Dictionary = sys7.resolve_salvage(1 + i / 5)
		if not res.is_empty() and res.get("artwork_id", &"") == &"art_injected_probe":
			got_injected = true
		if sys7.get_remaining_ids().is_empty():
			break
	_check(got_injected and sys7.owns(&"art_injected_probe") \
		and sys7.get_owned_ids().size() == reg7.get_base_cards().size() \
		and sys7.get_remaining_ids().is_empty(),
		"A06 注入基础卡零代码进入局内掉落池并可被抽中，97 组基础全部捞完")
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
	# A17/A18 46 组基础抽完不重复，抽空后静默且不改 serial/miss_streak
	var base_total: int = reg.get_base_cards().size()
	var e: ArtworkSystem = _new_sys(reg, null, null, null, null, 1234)
	var acquired_ids: Array = []
	e.acquired.connect(func(id: StringName, _first: bool) -> void: acquired_ids.append(String(id)))
	var seen: Dictionary = {}
	var no_dup: bool = true
	var guard: int = 0
	while not e.get_remaining_ids().is_empty() and guard < 900:
		var res: Dictionary = e.resolve_salvage(1 + guard / 12)
		guard += 1
		if not res.is_empty():
			var got: String = str(res.get("artwork_id", ""))
			if seen.has(got):
				no_dup = false
			seen[got] = true
	_check(e.get_owned_ids().size() == base_total and seen.size() == base_total and no_dup \
		and acquired_ids.size() == base_total, "A17 单局 97 组基础抽完严格不重复且 acquired 仅 97 次")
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
	while not run1.get_remaining_ids().is_empty() and guard < 900:
		run1.resolve_salvage(1 + guard / 10)
		guard += 1
	_check(run1.get_owned_ids().size() == base_total and first_global_count[0] == base_total, "A21 首局 97 次均为全局首次解锁")
	var gallery2: ArtGalleryStore = ArtGalleryStore.new(gallery_path)
	gallery2.load_store()
	# 25d 授权同步：全部 130 张常规基础解锁后，自动解锁全收集隐藏典藏《闭馆之后》（130 + 1 = 131）。
	_check(gallery2.get_unlocked_ids().size() == base_total or gallery2.get_unlocked_ids().size() == base_total + 1, "A19 永久图鉴已保存 130 基础（+1 全收集典藏）")
	var run2: ArtworkSystem = _new_sys(reg, gallery2, null, null, null, 505)
	_check(run2.get_owned_ids().is_empty() and run2.get_remaining_ids().size() == base_total, "A19 跨局局内候选池仍为全部 97 组基础")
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
	while guard < 900 and not e2.get_remaining_ids().is_empty():
		e2.resolve_salvage(1)
		guard += 1
	_check(inv_changed[0] == base_total, "A20 inventory_changed 仅在真实获得时触发 97 次")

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
	_drain_artwork_wonder(game)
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
	_drain_artwork_wonder(game)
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
		and frame_entry.get("traits", []) == ["art_frame", "no_ladder_overlap", "no_floor_support_required", "no_furniture_overlap"] \
		and bool(frame_entry.get("allows_platform_pass", false)) \
		and (frame_entry.get("passive_modifiers", [1]) as Array).is_empty() \
		and int(frame_entry.get("cost", 0)) == 4,
		"A30 art_frame_2x1 数据 Schema：2×1/passable/light/indoor/max3/art_frame+no_ladder_overlap+no_floor_support_required+no_furniture_overlap+allows_platform_pass/无静态 Buff/cost4")
	var card_def: BlockDefinition = ctl.definition_for(FRAME_ID)
	_check(card_def != null and card_def.size == Vector2i(2, 1) and card_def.passable \
		and not card_def.blocking and card_def.weight_class == "light" \
		and card_def.placement_zone.size() == 1 and card_def.placement_zone[0] == "indoor" \
		and card_def.traits.has("art_frame") and card_def.traits.has("no_ladder_overlap") \
		and card_def.traits.has("no_floor_support_required") and card_def.traits.has("no_furniture_overlap") \
		and not card_def.traits.has("no_platform_overlap") and card_def.allows_platform_pass \
		and not card_def.wall_mounted and card_def.slot_layer == GridModel.SLOT_FLOOR_SOLID \
		and not card_def.traits.has("solid_body"),
		"A30 BlockDefinition 解析 2×1 正确、室内纯壁挂 traits 生效且保持 floor_solid 完整矩形（不套用 wall_mount 压缩渲染）")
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

# ———————————————————————— 5.1A/5.1B 补丁：梯子全段防重叠 + 室内纯壁挂（A55–A69） ————————————————————————

func _test_trait_overlap_blocking() -> void:
	print("[Baton5 A55-A69 装饰框双向防重叠 + 室内纯壁挂（traits 驱动）]")
	EventBus.placement_rejected.connect(_on_placement_rejected)
	# —— 场景 A：1F 实心甲板 · 梯子头/脚全段防重叠 / 平台允许 / 反向补梯 / 通行 ——
	var game_a: Node = _spawn_game(9101, _tmp_path("gallery_overlap_a.json"))
	var ctl_a: BuildController = game_a.get("_controller") as BuildController
	var grid_a: GridModel = game_a.get("_grid") as GridModel
	var ops_a: M2DeckOps = game_a.get("_ops") as M2DeckOps
	var econ_a: ScrapEconomy = game_a.get("_economy") as ScrapEconomy
	var player_a: Player = game_a.get("_player") as Player
	econ_a.add_scrap(500, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(game_a)
	_check(ops_a.get_built_columns(0).has(2) and ops_a.get_built_columns(0).has(9), "A55 测区 1F 已扩出 2..9 列")
	# A55 正向：一把 1F 竖梯占 (2,7) 头格 + (2,8) 脚格，装饰框 2 格覆盖任一段都拒绝
	_check(ctl_a._try_build_ladder(Vector2i(2, 8)) and grid_a.ladders.has(Vector2i(2, 7)), "A55 前置：2 列建梯成功")
	ctl_a.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_a.select_block(FRAME_ID)
	var pr_ladder_head: StringName = _preview_reason(ctl_a, Vector2i(2, 7))
	_last_reject_reason = &""
	var placed_ladder_head: bool = ctl_a.place_at(Vector2i(2, 7))
	_check(not placed_ladder_head and pr_ladder_head == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and _last_reject_reason == pr_ladder_head \
		and grid_a.get_occupant_id_at(Vector2i(2, 7)) == GridModel.NO_OCCUPANT,
		"A55 梯子头段（梯钩格）在装饰框自身 2 格内时禁放（预览/建造同因拒绝）")
	var pr_ladder_foot: StringName = _preview_reason(ctl_a, Vector2i(2, 8))
	_last_reject_reason = &""
	var placed_ladder_foot: bool = ctl_a.place_at(Vector2i(2, 8))
	_check(not placed_ladder_foot and pr_ladder_foot == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and _last_reject_reason == pr_ladder_foot \
		and grid_a.get_occupant_id_at(Vector2i(2, 8)) == GridModel.NO_OCCUPANT,
		"A55 梯子下半段（梯脚格）在装饰框自身 2 格内时同样禁放（修复梯子下半段漏检回归）")
	ctl_a.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_a.remove_at(Vector2i(2, 8)) and not grid_a.ladders.has(Vector2i(2, 7)), "A55 前置：拆 2 列梯子")
	_check(ctl_a._try_build_ladder(Vector2i(3, 8)) and grid_a.ladders.has(Vector2i(3, 7)), "A55 前置：3 列建梯成功")
	ctl_a.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_a.select_block(FRAME_ID)
	var pr_ladder_foot_second: StringName = _preview_reason(ctl_a, Vector2i(2, 8))
	_last_reject_reason = &""
	var placed_ladder_foot_second: bool = ctl_a.place_at(Vector2i(2, 8))
	_check(not placed_ladder_foot_second and pr_ladder_foot_second == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and _last_reject_reason == pr_ladder_foot_second \
		and grid_a.get_occupant_id_at(Vector2i(2, 8)) == GridModel.NO_OCCUPANT,
		"A55 梯子下半段落在装饰框第 2 格时同样禁放")
	ctl_a.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_a.remove_at(Vector2i(3, 8)) and not grid_a.ladders.has(Vector2i(3, 7)), "A55 前置：拆 3 列梯子")
	# A56 平台允许：装饰框带 allows_platform_pass 且免除脚底支撑，层内中线平台压覆任一格顶边时仍允许放置
	_check(ctl_a._try_build_platform(Vector2i(2, 8)) and grid_a.is_platform(Vector2i(2, 7)), "A56 前置：2 列层内中线平台建成")
	ctl_a.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_a.select_block(FRAME_ID)
	var pr_mid_first: StringName = _preview_reason(ctl_a, Vector2i(2, 8))
	var placed_mid_first: bool = ctl_a.place_at(Vector2i(2, 8))
	_check(pr_mid_first == &"ok" and placed_mid_first \
		and grid_a.get_occupant_id_at(Vector2i(2, 8)) > 0 \
		and grid_a.get_occupant_id_at(Vector2i(2, 8)) == grid_a.get_occupant_id_at(Vector2i(3, 8)),
		"A56 平台允许：中线平台压第 1 格顶边仍可放置 2×1 装饰框（预览与实际建造一致）")
	ctl_a.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_a.remove_at(Vector2i(2, 8)) and grid_a.get_occupant_id_at(Vector2i(2, 8)) == GridModel.NO_OCCUPANT
		and grid_a.get_occupant_id_at(Vector2i(3, 8)) == GridModel.NO_OCCUPANT,
		"A56 清理：拆掉中线平台上的装饰框")
	_check(ctl_a._try_build_platform(Vector2i(4, 8)) and grid_a.is_platform(Vector2i(4, 7)), "A56 前置：4 列层内中线平台建成")
	ctl_a.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_a.select_block(FRAME_ID)
	var pr_mid_second: StringName = _preview_reason(ctl_a, Vector2i(3, 8))
	var placed_mid_second: bool = ctl_a.place_at(Vector2i(3, 8))
	_check(pr_mid_second == &"ok" and placed_mid_second \
		and grid_a.get_occupant_id_at(Vector2i(3, 8)) > 0 \
		and grid_a.get_occupant_id_at(Vector2i(3, 8)) == grid_a.get_occupant_id_at(Vector2i(4, 8)),
		"A56 平台允许：中线平台压第 2 格顶边仍可放置 2×1 装饰框（预览与实际建造一致）")
	ctl_a.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_a.remove_at(Vector2i(3, 8)) and grid_a.get_occupant_id_at(Vector2i(4, 8)) == GridModel.NO_OCCUPANT,
		"A56 清理：拆掉第二处中线平台上的装饰框")
	_check(ctl_a._try_remove_m2(Vector2i(2, 7), M2DeckOps.REMOVE_PLATFORM) and not grid_a.is_platform(Vector2i(2, 7)), "A56 前置：拆 2 列平台")
	_check(ctl_a._try_remove_m2(Vector2i(4, 7), M2DeckOps.REMOVE_PLATFORM) and not grid_a.is_platform(Vector2i(4, 7)), "A56 前置：拆 4 列平台")
	# A57 反向：实心 2 格放好装饰框后，在装饰框自身 2 格内补梯被拒（含仅梯脚格落入装饰框的反向漏检回归）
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
		"A57 已放装饰框禁补梯子（含梯子脚格落入装饰框的退化情形，预览/建造一致）")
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
	# —— 场景 B：2F 拆板位平台 / 拆板空洞纯壁挂 / 已放装饰框反向拦截拆板架台 ——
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
	var placed_gap_first: bool = ctl_b.place_at(Vector2i(3, 6))
	_check(pr_gap_first == &"ok" and placed_gap_first \
		and grid_b.get_occupant_id_at(Vector2i(3, 6)) > 0 \
		and grid_b.get_occupant_id_at(Vector2i(3, 6)) == grid_b.get_occupant_id_at(Vector2i(4, 6)),
		"A56 平台允许：拆板位平台占 2×1 第 1 格时仍可放置装饰框")
	ctl_b.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_b.remove_at(Vector2i(3, 6)) and grid_b.get_occupant_id_at(Vector2i(3, 6)) == GridModel.NO_OCCUPANT,
		"A56 清理：拆掉拆板位平台上的装饰框")
	ctl_b.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_b.select_block(FRAME_ID)
	var pr_gap_second: StringName = _preview_reason(ctl_b, Vector2i(2, 6))
	var placed_gap_second: bool = ctl_b.place_at(Vector2i(2, 6))
	_check(pr_gap_second == &"ok" and placed_gap_second \
		and grid_b.get_occupant_id_at(Vector2i(2, 6)) > 0 \
		and grid_b.get_occupant_id_at(Vector2i(2, 6)) == grid_b.get_occupant_id_at(Vector2i(3, 6)),
		"A56 平台允许：拆板位平台占 2×1 第 2 格时仍可放置装饰框")
	ctl_b.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_b.remove_at(Vector2i(2, 6)) and grid_b.get_occupant_id_at(Vector2i(3, 6)) == GridModel.NO_OCCUPANT,
		"A56 清理：拆掉第二处拆板位平台上的装饰框")
	_check(ctl_b._try_toggle_floor(Vector2i(4, 6)) and grid_b.open_floors.has(Vector2i(4, 6)), "A56 前置：2F 4 列拆板留洞")
	ctl_b.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_b.select_block(FRAME_ID)
	var pr_open_floor: StringName = _preview_reason(ctl_b, Vector2i(4, 6))
	var placed_open_floor: bool = ctl_b.place_at(Vector2i(4, 6))
	_check(pr_open_floor == &"ok" and placed_open_floor \
		and grid_b.get_occupant_id_at(Vector2i(4, 6)) > 0 \
		and grid_b.get_occupant_id_at(Vector2i(4, 6)) == grid_b.get_occupant_id_at(Vector2i(5, 6)),
		"A56 纯壁挂免脚底支撑：2F 拆板留洞（无实心楼板、无平台）仍在已建成室内舱壁范围内，可挂装饰框")
	ctl_b.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_b.remove_at(Vector2i(4, 6)) and grid_b.get_occupant_id_at(Vector2i(4, 6)) == GridModel.NO_OCCUPANT \
		and grid_b.get_occupant_id_at(Vector2i(5, 6)) == GridModel.NO_OCCUPANT,
		"A56 清理：拆掉拆板空洞上方的装饰框")
	# 2F 5..6 实心甲板放框，反向验证拆板 / 架台 / 紧邻边平台
	ctl_b.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_b.select_block(FRAME_ID)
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
		and pr_toggle_5 == &"move_furniture" \
		and pr_toggle_6 == &"move_furniture" \
		and _last_reject_reason == pr_toggle_6 \
		and not grid_b.open_floors.has(Vector2i(5, 6)) and not grid_b.open_floors.has(Vector2i(6, 6)),
		"A58 已放装饰框禁拆脚底实心楼板（改洞需先移走家具：原因 move_furniture，预览/建造一致）")
	ctl_b.set_mode(BuildController.BuildMode.BUILD_PLATFORM)
	var pr_plat_5: StringName = _preview_reason(ctl_b, Vector2i(5, 6))
	var plat_5: bool = ctl_b._try_build_platform(Vector2i(5, 6))
	var pr_plat_6: StringName = _preview_reason(ctl_b, Vector2i(6, 6))
	var plat_6: bool = ctl_b._try_build_platform(Vector2i(6, 6))
	_check(pr_plat_5 == &"ok" and pr_plat_6 == &"ok" and plat_5 and plat_6 \
		and grid_b.is_platform(Vector2i(5, 5)) and grid_b.is_platform(Vector2i(6, 5)),
		"A58 框架台允许：已放装饰框的 2 格中线上方仍可架设平台（allows_platform_pass，预览/建造一致）")
	var pr_plat_adj: StringName = _preview_reason(ctl_b, Vector2i(4, 6))
	var plat_adj: bool = ctl_b._try_build_platform(Vector2i(4, 6))
	_check(pr_plat_adj == &"ok" and plat_adj and grid_b.is_platform(Vector2i(4, 6)),
		"A58 紧邻装饰框的拆板位平台架设允许（装饰框不再带 no_platform_overlap 邻近拦截）")
	_free_game(game_b)
	# —— 场景 C：2F 完整竖梯全段防重叠 + 室内纯壁挂（免支撑/禁叠家具/拆框撤销/拆舱清理） ——
	var game_c: Node = _spawn_game(9103, _tmp_path("gallery_pure_wall_c.json"))
	var ctl_c: BuildController = game_c.get("_controller") as BuildController
	var grid_c: GridModel = game_c.get("_grid") as GridModel
	var ops_c: M2DeckOps = game_c.get("_ops") as M2DeckOps
	var econ_c: ScrapEconomy = game_c.get("_economy") as ScrapEconomy
	var flood_c: FloodSystem = game_c.get("_flood") as FloodSystem
	var art_c: ArtworkSystem = game_c.get("_artworks") as ArtworkSystem
	var overlay_c: ArtworkFrameOverlay = game_c.get("_artwork_overlay") as ArtworkFrameOverlay
	var view_c: GridView = game_c.get("_view") as GridView
	var player_c: Player = game_c.get("_player") as Player
	var cs_c: float = float(grid_c.cell_size)
	econ_c.add_scrap(1000, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(game_c)
	var upper_c_ok: bool = true
	for column: int in [4, 3, 2, 5, 6]:
		if not ctl_c._try_build_upper_deck(Vector2i(column, 6)):
			upper_c_ok = false
	_check(upper_c_ok and ops_c.get_built_columns(1).has(2) and ops_c.get_built_columns(1).has(6),
		"A62 前置：2F 2..6 列加盖成功")
	_check(ctl_c._try_build_ladder(Vector2i(2, 6)) and grid_c.ladders.has(Vector2i(2, 5)),
		"A62 前置：2F 2 列完整竖梯建成（头格 (2,5) + 脚格 (2,6)）")
	# A62 全段防重叠：2F 装饰框 2 格覆盖梯脚格/梯钩格都拒绝
	ctl_c.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_c.select_block(FRAME_ID)
	var pr_2f_foot: StringName = _preview_reason(ctl_c, Vector2i(2, 6))
	_last_reject_reason = &""
	var placed_2f_foot: bool = ctl_c.place_at(Vector2i(2, 6))
	_check(not placed_2f_foot and pr_2f_foot == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and _last_reject_reason == pr_2f_foot and grid_c.get_occupant_id_at(Vector2i(2, 6)) == GridModel.NO_OCCUPANT,
		"A62 2F 下半格（梯脚所在格 (2,6)）禁放装饰框：预览/建造同因拒绝，梯子全段防重叠")
	var pr_2f_head: StringName = _preview_reason(ctl_c, Vector2i(2, 5))
	_last_reject_reason = &""
	var placed_2f_head: bool = ctl_c.place_at(Vector2i(2, 5))
	_check(not placed_2f_head and pr_2f_head == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and _last_reject_reason == pr_2f_head and grid_c.get_occupant_id_at(Vector2i(2, 5)) == GridModel.NO_OCCUPANT,
		"A62 2F 上半格（梯钩所在格 (2,5)）禁放装饰框")
	# A63 纯壁挂：1F 上半格 (2,7)-(3,7) 脚下无平台、正上方 2F 有梯子（不穿过自身），仍可挂墙
	_check(not grid_c.is_platform(Vector2i(2, 7)) and not grid_c.is_platform(Vector2i(3, 7)) \
		and ops_c.get_built_columns(1).has(2) and grid_c.ladders.has(Vector2i(2, 5)),
		"A63 前置：1F 上半格脚下无平台，正上方 2F 2 列存在完整竖梯")
	ctl_c.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_c.select_block(FRAME_ID)
	var pv_under_frame: Dictionary = ctl_c.get_preview_state(Vector2i(2, 7))
	var pr_under_frame: StringName = StringName(pv_under_frame.get("reason", &""))
	_last_reject_reason = &""
	var placed_under_frame: bool = ctl_c.place_at(Vector2i(2, 7))
	var frame_under_id: int = grid_c.get_occupant_id_at(Vector2i(2, 7))
	_check(pr_under_frame == &"ok" and placed_under_frame and _last_reject_reason == &"" \
		and frame_under_id > 0 and frame_under_id == grid_c.get_occupant_id_at(Vector2i(3, 7)) \
		and grid_c.ladders.has(Vector2i(2, 5)) and not grid_c.ladders.has(Vector2i(2, 7)),
		"A63 1F 上半格（无平台、正上方 2F 有梯且自身无梯段穿过）成功挂墙放置 art_frame_2x1")
	var pv_origin: Vector2i = pv_under_frame.get("origin", Vector2i.ZERO) as Vector2i
	var pv_size: Vector2i = pv_under_frame.get("size", Vector2i.ZERO) as Vector2i
	var pv_rect: Rect2 = Rect2(Vector2(pv_origin) * cs_c, Vector2(pv_size) * cs_c)
	var under_entry: Dictionary = overlay_c.get_frame_entry(frame_under_id)
	var under_occ: GridModel.Occupant = grid_c.get_occupant(frame_under_id)
	var under_rect: Rect2 = under_entry.get("rect", Rect2()) as Rect2
	_check(pv_origin == Vector2i(2, 7) and pv_size == Vector2i(2, 1) and under_occ != null \
		and under_occ.origin == Vector2i(2, 7) and under_occ.size == Vector2i(2, 1) \
		and under_rect == pv_rect and overlay_c.get_effective_z() == 11 \
		and view_c.has_block_visual(frame_under_id),
		"A63 纯壁挂悬空位置：ArtworkFrameOverlay（Z=11）2×1 实底矩形与建造预览框完全重合，BlockVisual 同格挂载")
	# 挂画生效 Buff
	_grant_artworks(game_c, [STARLIGHT_ID, LUOSHEN_ID])
	flood_c.rebuild_topology()
	var mount_under: Dictionary = art_c.try_mount(frame_under_id, STARLIGHT_ID)
	_check(bool(mount_under.get("ok", false)) and art_c.get_artwork_holder(STARLIGHT_ID) == frame_under_id \
		and is_equal_approx(flood_c.local_stat(Vector2i(2, 7), "crew.move_speed", 1.0), 1.10),
		"A63 1F 纯壁挂装饰框挂入《星月夜》成功且船员移速 +10% 生效")
	# A64 反向建梯：已有纯壁挂装饰框 (2,7)-(3,7)，1F 2/3 列建梯被拒；2F 正上方 3 列跨实心楼板补梯成功
	ctl_c.set_mode(BuildController.BuildMode.BUILD_LADDER)
	var pr_rev_c_2: StringName = _preview_reason(ctl_c, Vector2i(2, 8))
	_last_reject_reason = &""
	var ladder_rev_c_2: bool = ctl_c._try_build_ladder(Vector2i(2, 8))
	_check(not ladder_rev_c_2 and pr_rev_c_2 == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and _last_reject_reason == pr_rev_c_2 and not grid_c.ladders.has(Vector2i(2, 7)),
		"A64 已挂于 1F 上半格的装饰框所在格尝试穿过建梯 → 拒绝（预览/建造同因）")
	var pr_rev_c_3: StringName = _preview_reason(ctl_c, Vector2i(3, 8))
	_last_reject_reason = &""
	var ladder_rev_c_3: bool = ctl_c._try_build_ladder(Vector2i(3, 8))
	_check(not ladder_rev_c_3 and pr_rev_c_3 == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and _last_reject_reason == pr_rev_c_3 and not grid_c.ladders.has(Vector2i(3, 7)),
		"A64 装饰框第 2 格所在 1F 3 列建梯同样拒绝")
	var pr_ladder_above: StringName = _preview_reason(ctl_c, Vector2i(3, 6))
	_last_reject_reason = &""
	var ladder_above_ok: bool = ctl_c._try_build_ladder(Vector2i(3, 6))
	_check(pr_ladder_above == &"ok" and ladder_above_ok and _last_reject_reason == &"" \
		and grid_c.ladders.has(Vector2i(3, 5)) \
		and grid_c.get_occupant_id_at(Vector2i(2, 7)) == frame_under_id \
		and grid_c.get_occupant_id_at(Vector2i(3, 7)) == frame_under_id,
		"A64 在装饰框正上方 2 楼（跨实心楼板、不触及 1F 格子）补建梯子 → 成功且不扰动画框")
	# A65 2F 上半格空白墙面（两窗之间、无平台）纯壁挂成功
	ctl_c.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_c.select_block(FRAME_ID)
	_check(not grid_c.is_platform(Vector2i(4, 5)) and not grid_c.is_platform(Vector2i(5, 5)) \
		and ops_c.get_built_columns(1).has(4) and ops_c.get_built_columns(1).has(5),
		"A65 前置：2F 4/5 列为空白背景墙且未铺平台")
	var pv_blank: Dictionary = ctl_c.get_preview_state(Vector2i(4, 5))
	var pr_blank: StringName = StringName(pv_blank.get("reason", &""))
	var placed_blank: bool = ctl_c.place_at(Vector2i(4, 5))
	var frame_blank_id: int = grid_c.get_occupant_id_at(Vector2i(4, 5))
	var blank_entry: Dictionary = overlay_c.get_frame_entry(frame_blank_id)
	_check(pr_blank == &"ok" and placed_blank \
		and frame_blank_id > 0 and frame_blank_id == grid_c.get_occupant_id_at(Vector2i(5, 5)) \
		and blank_entry.get("rect", Rect2()) == Rect2(Vector2(4, 5) * cs_c, Vector2(2, 1) * cs_c),
		"A65 2F 上半格空白墙面（脚下不铺平台）纯壁挂成功且渲染矩形与 2×1 网格对齐")
	ctl_c.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_c.remove_at(Vector2i(4, 5)) and grid_c.get_occupant_id_at(Vector2i(4, 5)) == GridModel.NO_OCCUPANT \
		and grid_c.get_occupant_id_at(Vector2i(5, 5)) == GridModel.NO_OCCUPANT \
		and overlay_c.get_frame_entry(frame_blank_id).is_empty(),
		"A65 清理：拆掉 2F 空白墙装饰框并同步清理渲染层条目")
	# A66 禁止出舱/露天悬空：船外空气与露天屋顶格拒绝
	ctl_c.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_c.select_block(FRAME_ID)
	var pr_air: StringName = _preview_reason(ctl_c, Vector2i(1, 8))
	_last_reject_reason = &""
	var placed_air: bool = ctl_c.place_at(Vector2i(1, 8))
	_check(pr_air == GridModel.REASON_BLOCKED_CELL and not placed_air \
		and _last_reject_reason == pr_air and grid_c.get_occupant_id_at(Vector2i(1, 8)) == GridModel.NO_OCCUPANT,
		"A66 船外空气格（无舱壁）禁放装饰框：原因 blocked_cell")
	_check(ops_c.is_roof_cell(Vector2i(4, 4)), "A66 前置：(4,4) 为 2F 露天屋顶格")
	var pr_roof: StringName = _preview_reason(ctl_c, Vector2i(4, 4))
	_last_reject_reason = &""
	var placed_roof: bool = ctl_c.place_at(Vector2i(4, 4))
	_check(pr_roof == &"wrong_zone" and not placed_roof \
		and _last_reject_reason == pr_roof and grid_c.get_occupant_id_at(Vector2i(4, 4)) == GridModel.NO_OCCUPANT,
		"A66 露天屋顶无舱壁格禁放装饰框：原因 wrong_zone（仅限室内）")
	# A67 严禁与任何其他家具叠格（重型/轻型/壁挂），反向同样拒绝
	_check(grid_c.is_occupied(Vector2i(7, 8)) \
		and grid_c.get_occupant_at(Vector2i(7, 8)).block_type == &"donation_box_1x1" \
		and grid_c.get_occupant_at(Vector2i(7, 8)).has_trait("main_breaker"),
		"A67 前置：1F (7,8) 有重型地面家具（基础配电箱）")
	var pr_over_heavy_first: StringName = _preview_reason(ctl_c, Vector2i(7, 8))
	_last_reject_reason = &""
	var placed_over_heavy_first: bool = ctl_c.place_at(Vector2i(7, 8))
	_check(pr_over_heavy_first == GridModel.REASON_OCCUPIED and not placed_over_heavy_first \
		and _last_reject_reason == pr_over_heavy_first \
		and grid_c.get_occupant_id_at(Vector2i(7, 8)) > 0,
		"A67 已有重型家具格（第 1 格）叠放装饰框 → 拒绝（occupied）")
	var pr_over_heavy_second: StringName = _preview_reason(ctl_c, Vector2i(6, 8))
	_last_reject_reason = &""
	var placed_over_heavy_second: bool = ctl_c.place_at(Vector2i(6, 8))
	_check(pr_over_heavy_second == GridModel.REASON_OCCUPIED and not placed_over_heavy_second \
		and _last_reject_reason == pr_over_heavy_second \
		and grid_c.get_occupant_id_at(Vector2i(6, 8)) == GridModel.NO_OCCUPANT,
		"A67 已有重型家具落在装饰框第 2 格时同样拒绝（occupied）")
	var crate_cell := Vector2i(-1, -1)
	for column: int in ops_c.get_built_columns(0):
		if column + 1 <= 9 and ops_c.has_built_column(0, column + 1) \
			and not grid_c.is_occupied(Vector2i(column, 8)) and not grid_c.is_occupied(Vector2i(column + 1, 8)) \
			and not grid_c.is_platform(Vector2i(column, 8)) and not grid_c.ladders.has(Vector2i(column, 7)):
			crate_cell = Vector2i(column, 8)
			break
	_check(crate_cell != Vector2i(-1, -1), "A67 前置：找到 1F 连续 2 格空实心甲板用于轻型家具")
	ctl_c.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_c.select_block(&"crate_1x1")
	var placed_crate: bool = ctl_c.place_at(crate_cell)
	_check(placed_crate and grid_c.get_occupant_id_at(crate_cell) > 0, "A67 前置：轻型地面家具（防撞箱）放置成功")
	ctl_c.select_block(FRAME_ID)
	var pr_over_light: StringName = _preview_reason(ctl_c, crate_cell)
	_last_reject_reason = &""
	var placed_over_light: bool = ctl_c.place_at(crate_cell)
	_check(pr_over_light == GridModel.REASON_OCCUPIED and not placed_over_light \
		and _last_reject_reason == pr_over_light \
		and grid_c.get_occupant_id_at(crate_cell + Vector2i(1, 0)) == GridModel.NO_OCCUPANT,
		"A67 已有轻型家具格叠放装饰框 → 拒绝（occupied）")
	ctl_c.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_c.remove_at(crate_cell), "A67 清理：拆掉轻型测试家具")
	# 壁挂家具同格同样严禁叠放（正向 + 反向）
	var interlock_id: StringName = &"remote_power_interlock_1x1"
	var wall_cell: Vector2i = _find_place_cell(game_c, interlock_id)
	_check(wall_cell != Vector2i(-1, -1) and ctl_c.place_at(wall_cell) \
		and grid_c.get_occupant_id_at(wall_cell) > 0,
		"A67 前置：已有壁挂家具（远程配电联锁盘）放在 1F 自由甲板格")
	ctl_c.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_c.select_block(FRAME_ID)
	var pr_over_wall: StringName = _preview_reason(ctl_c, wall_cell)
	_last_reject_reason = &""
	var placed_over_wall: bool = ctl_c.place_at(wall_cell)
	_check(pr_over_wall == GridModel.REASON_OCCUPIED and not placed_over_wall \
		and _last_reject_reason == pr_over_wall,
		"A67 已有壁挂家具格叠放装饰框 → 拒绝（floor_solid 槽位不放过 wall_mount 占位）")
	ctl_c.select_block(interlock_id)
	var pr_wall_on_frame: StringName = _preview_reason(ctl_c, Vector2i(2, 7))
	_last_reject_reason = &""
	var placed_wall_on_frame: bool = ctl_c.place_at(Vector2i(2, 7))
	_check(pr_wall_on_frame == GridModel.REASON_OCCUPIED and not placed_wall_on_frame \
		and _last_reject_reason == pr_wall_on_frame,
		"A67 反向：壁挂家具尝试叠放到已挂装饰框格 → 拒绝（occupied）")
	ctl_c.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_c.remove_at(wall_cell) and grid_c.get_occupant_id_at(wall_cell) == GridModel.NO_OCCUPANT,
		"A67 清理：拆掉壁挂测试家具")
	# A68 拆框 + Ctrl+Z 撤销：渲染条目 / Buff 清理与恢复
	var frame_under_before: int = grid_c.get_occupant_id_at(Vector2i(2, 7))
	_check(frame_under_before == frame_under_id and art_c.get_mounted_artwork(frame_under_before) == STARLIGHT_ID \
		and is_equal_approx(flood_c.local_stat(Vector2i(2, 7), "crew.move_speed", 1.0), 1.10),
		"A68 前置：1F 纯壁挂装饰框仍挂《星月夜》且 Buff 生效")
	ctl_c.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_c.remove_at(Vector2i(2, 7)) \
		and grid_c.get_occupant_id_at(Vector2i(2, 7)) == GridModel.NO_OCCUPANT \
		and grid_c.get_occupant_id_at(Vector2i(3, 7)) == GridModel.NO_OCCUPANT \
		and overlay_c.get_frame_count() == 0 and overlay_c.get_frame_entry(frame_under_id).is_empty() \
		and art_c.get_artwork_holder(STARLIGHT_ID) == GridModel.NO_OCCUPANT \
		and is_equal_approx(flood_c.local_stat(Vector2i(2, 7), "crew.move_speed", 1.0), 1.0),
		"A68 拆框后网格占用 / ArtworkFrameOverlay 条目 / 挂画与 Buff 同步清理")
	_check(ctl_c.request_undo(), "A68 Ctrl+Z 撤销拆框")
	var restored_under: int = grid_c.get_occupant_id_at(Vector2i(2, 7))
	_check(restored_under == frame_under_before \
		and grid_c.get_occupant_id_at(Vector2i(3, 7)) == frame_under_before \
		and overlay_c.get_frame_count() == 1 \
		and overlay_c.get_frame_entry(restored_under).get("rect", Rect2()) == pv_rect \
		and art_c.get_mounted_artwork(restored_under) == STARLIGHT_ID \
		and art_c.get_artwork_holder(STARLIGHT_ID) == restored_under \
		and is_equal_approx(flood_c.local_stat(Vector2i(2, 7), "crew.move_speed", 1.0), 1.10),
		"A68 撤销后恢复原装饰框 ID、渲染矩形、挂画归属与 +10% 移速 Buff")
	# A69 拆舱清理：1F 外侧无内嵌舷窗墙面 (8,7)-(9,7) 壁挂框随最外侧 9 列舱壁拆除同步清理画框与 Buff，撤销可恢复
	ctl_c.set_mode(BuildController.BuildMode.FURNITURE)
	ctl_c.select_block(FRAME_ID)
	_check(ctl_c.place_at(Vector2i(8, 7)) and grid_c.get_occupant_id_at(Vector2i(8, 7)) > 0 \
		and grid_c.get_occupant_id_at(Vector2i(8, 7)) == grid_c.get_occupant_id_at(Vector2i(9, 7)),
		"A69 前置：1F 8..9 列空白墙面挂第 2 座装饰框（覆盖最外侧 9 列）")
	var frame_side_id: int = grid_c.get_occupant_id_at(Vector2i(8, 7))
	flood_c.rebuild_topology()
	var comp_side: FloodSystem.Compartment = flood_c.get_compartment_at(Vector2i(8, 7))
	var side_baseline: float = flood_c.get_compartment_pump_efficiency_multiplier(comp_side.id)
	var mount_side: Dictionary = art_c.try_mount(frame_side_id, LUOSHEN_ID)
	_check(bool(mount_side.get("ok", false)) \
		and is_equal_approx(flood_c.get_compartment_pump_efficiency_multiplier(comp_side.id), side_baseline * 1.15) \
		and overlay_c.get_frame_count() == 2,
		"A69 前置：1F 壁挂框挂入《洛神赋图》，泵效倍率 +15% 且渲染层收录 2 座")
	ctl_c.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl_c.remove_at(Vector2i(9, 8)) \
		and not ops_c.get_built_columns(0).has(9) \
		and grid_c.get_occupant_id_at(Vector2i(8, 7)) == GridModel.NO_OCCUPANT \
		and grid_c.get_occupant_id_at(Vector2i(9, 7)) == GridModel.NO_OCCUPANT \
		and overlay_c.get_frame_count() == 1 and overlay_c.get_frame_entry(frame_side_id).is_empty() \
		and art_c.get_mounted_artwork(frame_side_id) == &"" \
		and art_c.get_artwork_holder(LUOSHEN_ID) == GridModel.NO_OCCUPANT,
		"A69 拆除 1F 最外侧 9 列舱壁时同步清理整座跨列装饰框与渲染条目/挂画归属")
	var comp_side_after: FloodSystem.Compartment = flood_c.get_compartment_at(Vector2i(8, 7))
	_check(comp_side_after != null \
		and is_equal_approx(flood_c.get_compartment_pump_efficiency_multiplier(comp_side_after.id), side_baseline) \
		and is_equal_approx(flood_c.local_stat(Vector2i(2, 7), "crew.move_speed", 1.0), 1.10),
		"A69 拆舱同步清理挂画 Buff：泵效 +15% 消失且另一座框的移速 Buff 不受影响")
	_check(ctl_c.request_undo(), "A69 Ctrl+Z 撤销拆舱")
	var restored_side: int = grid_c.get_occupant_id_at(Vector2i(8, 7))
	var comp_side_restored: FloodSystem.Compartment = flood_c.get_compartment_at(Vector2i(8, 7))
	_check(ops_c.get_built_columns(0).has(9) and restored_side == frame_side_id \
		and grid_c.get_occupant_id_at(Vector2i(9, 7)) == frame_side_id \
		and overlay_c.get_frame_count() == 2 \
		and art_c.get_mounted_artwork(restored_side) == LUOSHEN_ID \
		and comp_side_restored != null \
		and is_equal_approx(flood_c.get_compartment_pump_efficiency_multiplier(comp_side_restored.id), side_baseline * 1.15),
		"A69 撤销拆舱后恢复 9 列舱壁、原装饰框 ID、渲染条目、挂画归属与 +15% 泵效 Buff")
	# A69 通行：船长与船员仍可穿过 1F 纯壁挂装饰框所在 2 格下方甲板
	var path_c: Array[Vector2i] = CrewNavigator.find_path(grid_c, ops_c, Vector2i(5, 8), Vector2i(2, 8))
	_check(path_c == [Vector2i(5, 8), Vector2i(4, 8), Vector2i(3, 8), Vector2i(2, 8)] \
		and CrewNavigator.can_stand(grid_c, ops_c, Vector2i(2, 8)) \
		and CrewNavigator.can_stand(grid_c, ops_c, Vector2i(3, 8)),
		"A69 船员寻路可正常穿过纯壁挂装饰框所在 2 格")
	var player_c_start: Vector2i = player_c.get_grid_cell()
	var walked_c: bool = player_c_start == Vector2i(5, 8)
	for _step_c: int in range(3):
		if not walked_c or not player_c.try_move(Vector2i(-1, 0)):
			walked_c = false
			break
		player_c.advance(2.0)
	_check(walked_c and player_c.get_grid_cell() == Vector2i(2, 8),
		"A69 船长可正常航行穿过纯壁挂装饰框下方 2 格")
	_check(FurnitureSpace.MESSAGES.get(M2DeckOps.ERR_NO_LADDER_OVERLAP, "") == "不能与梯子重叠" \
		and FurnitureSpace.MESSAGES.get(M2DeckOps.ERR_NO_PLATFORM_OVERLAP, "") == "不能与平台重叠，需完整实心甲板",
		"A59 防重叠拒绝原因仍保留清晰中文提示（梯子拦截沿用；平台提示常量兼容保留）")
	_free_game(game_c)
	EventBus.placement_rejected.disconnect(_on_placement_rejected)


# ———————————————————————— 5.1B 前端展示层（B01–B44）辅助 ————————————————————————

func _spawn_nav_game(gallery_path: String) -> Node:
	var inst: Node = GAME.instantiate()
	inst.show_navigation = true
	inst.artwork_gallery_path = gallery_path
	inst.set_auto_day_events_enabled(false)
	add_child(inst)
	return inst

func _nav_of(game: Node) -> Variant:
	var session: Node = game.get("session") as Node
	return session.get("_navigation") if session != null else null

func _find_named_button(root: Node, node_name: String) -> Button:
	if root == null:
		return null
	return root.find_child(node_name, true, false) as Button

func _stack_matches(actual: Array[String], expected: Array) -> bool:
	if actual.size() != expected.size():
		return false
	for i: int in range(expected.size()):
		if String(actual[i]) != String(expected[i]):
			return false
	return true

func _push_key(vp: Viewport, keycode: Key, ctrl: bool = false) -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.ctrl_pressed = ctrl
	ev.pressed = true
	vp.push_input(ev, true)

func _push_left_click(vp: Viewport, point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	vp.push_input(motion, true)
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	press.position = point
	press.global_position = point
	vp.push_input(press, true)
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.button_mask = 0
	release.pressed = false
	release.position = point
	release.global_position = point
	vp.push_input(release, true)

func _cell_screen_point(game: Node, cell: Vector2i) -> Vector2:
	var view: GridView = game.get("_view") as GridView
	var cam: CameraRig = game.get("_camera") as CameraRig
	var grid: GridModel = game.get("_grid") as GridModel
	var cs: float = float(grid.cell_size)
	var local: Vector2 = Vector2(cell) * cs + Vector2(cs, cs) * 0.5
	var world: Vector2 = view.to_global(local)
	return cam.world_to_screen(world, game.get_viewport().get_visible_rect().size)

func _find_day_path_target(game: Node) -> Vector2i:
	var grid: GridModel = game.get("_grid") as GridModel
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	var player: Player = game.get("_player") as Player
	var from: Vector2i = player.get_grid_cell()
	for deck: M2DeckOps.DeckInfo in ops.get_decks():
		if deck.index != 0:
			continue
		for x: int in ops.get_built_columns(deck.index):
			var cell: Vector2i = Vector2i(x, deck.floor_row)
			if cell == from or grid.is_occupied(cell):
				continue
			var path: Array[Vector2i] = CrewNavigator.find_path(grid, ops, from, cell)
			if path.size() > 1:
				return cell
	return Vector2i(-1, -1)

func _collect_descendant_texts(node: Node, out: Array[String], out_names: Array[String]) -> void:
	for child: Node in node.get_children():
		out_names.append(String(child.name))
		if child is Label:
			out.append((child as Label).text)
		elif child is Button:
			out.append((child as Button).text)
			out.append((child as Button).tooltip_text)
		_collect_descendant_texts(child, out, out_names)

# ———————————————————————— 5.1B B01–B12 渲染、点击与面板 ————————————————————————

func _test_frontend_render_and_click() -> void:
	print("[Baton5 B01-B12 挂画渲染层、舱内点击与面板]")
	var game: Node = _spawn_game(9501, _tmp_path("frontend_render.json"))
	var view: GridView = game.get("_view") as GridView
	var grid: GridModel = game.get("_grid") as GridModel
	var ctl: BuildController = game.get("_controller") as BuildController
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	var player: Player = game.get("_player") as Player
	var overlay: ArtworkFrameOverlay = game.get("_artwork_overlay") as ArtworkFrameOverlay
	var interaction: ArtworkInteraction = game.get("_artwork_interaction") as ArtworkInteraction
	var modal: ArtworkModal = game.get("_artwork_modal") as ArtworkModal
	var reg: ArtworkCardRegistry = game.call("get_artwork_registry") as ArtworkCardRegistry
	var vp: Viewport = game.get_viewport()
	# —— B01 挂载归属 ——
	_check(overlay != null and interaction != null and modal != null \
		and overlay == game.call("get_artwork_overlay") and interaction == game.call("get_artwork_interaction") \
		and modal == game.call("get_artwork_modal"), "B01 沙盒 getter 返回三类前端对象")
	_check(overlay != null and overlay.get_parent() == view, "B01 挂画渲染层挂在 GridView（_view）子节点下")
	_check(interaction != null and interaction.get_parent() == game, "B01 舱内点击交互挂在 M2Sandbox 子节点")
	_check(modal != null and modal.get_parent() == game.get("_hud"), "B01 统一弹窗宿主挂在 HUD 下")
	# —— B02 Z 序 ——
	var composed_z: int = int(view.z_index if overlay.z_as_relative else 0) + overlay.get_effective_z()
	_check(overlay.get_effective_z() == 11 and composed_z == 11 and ArtworkFrameOverlay.OVERLAY_Z == Z_LAYER.FURNITURE + 1 \
		and composed_z > Z_LAYER.FURNITURE and composed_z < Z_LAYER.CREW \
		and composed_z < Z_LAYER.OUTAGE and composed_z < Z_LAYER.COMPARTMENT_WATER,
		"B02 挂画渲染层 Z=11（FURNITURE(10)+1），严格低于 CREW(15)/OUTAGE(17)/COMPARTMENT_WATER(18)")
	# —— B03 空框条目 ——
	_expand_frame_zone(game)
	var frame_cell: Vector2i = _find_place_cell(game, FRAME_ID)
	var frame_id: int = _place_frame(game, frame_cell)
	ctl.set_mode(BuildController.BuildMode.NONE)
	_check(frame_id != GridModel.NO_OCCUPANT and frame_cell != Vector2i(-1, -1) and overlay.get_frame_count() == 1 \
		and not overlay.get_frame_entry(frame_id).is_empty(),
		"B03 前置：实建 1 座 2×1 装饰框并被渲染层收录")
	var cs: float = float(grid.cell_size)
	var entry: Dictionary = overlay.get_frame_entry(frame_id)
	var e_origin: Vector2i = entry.get("origin", Vector2i.ZERO)
	var e_size: Vector2i = entry.get("size", Vector2i.ZERO)
	var e_rect: Rect2 = entry.get("rect", Rect2())
	var expected_rect: Rect2 = Rect2(Vector2(frame_cell) * cs, Vector2(2.0 * cs, 1.0 * cs))
	_check(e_origin == frame_cell and e_size == Vector2i(2, 1) and e_rect == expected_rect,
		"B03 装饰框矩形严格按 cell_size 计算（2×1 → 128×64 默认网格）")
	_check(not overlay.has_semantic_texture(&"furniture.art_frame.empty") \
		and not overlay.has_semantic_texture(&"furniture.art_frame.border") \
		and overlay.get_semantic_texture_keys().has(&"furniture.art_frame.empty") \
		and overlay.get_semantic_texture_keys().has(&"furniture.art_frame.border") \
		and not ResourceLoader.exists("res://assets/sprites/blocks/general/art_frame_empty.png"),
		"B03 无专用语义贴图时退回程序绘制（语义键保留、缺文件不报错）")
	_check(entry.get("artwork_id", &"x") == &"" and str(entry.get("image_path", "x")) == "" \
		and bool(entry.get("has_art", true)) == false and entry.get("texture", "x") == null \
		and overlay.get_texture_load_count() == 0 and overlay.get_texture_cache().is_empty(),
		"B03 空框条目：无作品/无贴图/无图片缓存加载")
	await get_tree().process_frame
	# —— B04 挂画与贴图缓存 ——
	var luoshen_card: Dictionary = reg.get_card(LUOSHEN_ID)
	var luoshen_image: String = str(luoshen_card.get("image", ""))
	_grant_artworks(game, [LUOSHEN_ID])
	var mount_res: Dictionary = art.try_mount(frame_id, LUOSHEN_ID)
	_check(bool(mount_res.get("ok", false)), "B04 前置：白昼挂入《洛神赋图·洛水辞别》成功")
	await get_tree().process_frame
	entry = overlay.get_frame_entry(frame_id)
	var tex: Texture2D = entry.get("texture", null) as Texture2D
	var cache: Dictionary = overlay.get_texture_cache()
	_check(bool(entry.get("has_art", false)) and entry.get("artwork_id", &"") == LUOSHEN_ID \
		and str(entry.get("image_path", "")) == luoshen_image and luoshen_image != "" \
		and tex != null and tex.get_size().x > 0.0 and tex.get_size().y > 0.0,
		"B04 挂画后条目含作品 id / image 路径 / 有效 Texture2D")
	_check(overlay.get_texture_load_count() == 1 and cache.has(luoshen_image) and cache[luoshen_image] == tex,
		"B04 按 image 路径缓存贴图：仅加载 1 次且缓存复用同一 Texture2D")
	var cavity: Rect2 = e_rect.grow(-ArtworkFrameOverlay.BORDER_WIDTH)
	var fit: Rect2 = ArtworkFrameOverlay.fit_rect(tex.get_size(), cavity)
	_check(cavity.size.x > 0.0 and cavity.size.y > 0.0 and fit.size.x <= cavity.size.x + 0.01 and fit.size.y <= cavity.size.y + 0.01 \
		and is_equal_approx(fit.size.x / fit.size.y, tex.get_size().x / tex.get_size().y) \
		and (cavity.position + cavity.size * 0.5).is_equal_approx(fit.position + fit.size * 0.5),
		"B04 挂画等比完整适配在画框内框中（保持长宽比、居中、不拉伸）")
	# —— B05 卸下回收 ——
	var unmount_res: Dictionary = art.try_unmount(frame_id)
	entry = overlay.get_frame_entry(frame_id)
	cache = overlay.get_texture_cache()
	_check(bool(unmount_res.get("ok", false)) and overlay.get_frame_count() == 1 \
		and entry.get("artwork_id", &"x") == &"" and str(entry.get("image_path", "x")) == "" \
		and bool(entry.get("has_art", true)) == false and entry.get("texture", "x") == null \
		and (entry.get("card", {}) as Dictionary).is_empty(),
		"B05 卸下后渲染层回收为程序绘制空框")
	_check(cache.has(luoshen_image) and overlay.get_texture_load_count() == 1,
		"B05 卸下后贴图缓存保留且不重复加载（load_count 仍为 1）")
	# —— B06 拆除清条目 ——
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_check(ctl.remove_at(frame_cell), "B06 前置：REMOVE 模式拆除装饰框")
	_check(overlay.get_frame_count() == 0 and overlay.get_frame_entry(frame_id).is_empty() \
		and overlay.get_frame_entries().is_empty() and grid.get_occupant_id_at(frame_cell) == GridModel.NO_OCCUPANT,
		"B06 拆除装饰框后渲染层条目与网格占用同步清空")
	# —— B07 撤销重建 ——
	var frame2: int = _place_frame(game, frame_cell)
	ctl.set_mode(BuildController.BuildMode.NONE)
	_check(frame2 != GridModel.NO_OCCUPANT and overlay.get_frame_count() == 1, "B07 前置：原地重建装饰框")
	var undo_ok: bool = ctl.request_undo()
	_check(undo_ok and overlay.get_frame_count() == 0 and grid.get_occupant_id_at(frame_cell) == GridModel.NO_OCCUPANT \
		and overlay.get_frame_entry(frame2).is_empty(),
		"B07 撤销重建后渲染层刷新：装饰框条目清空、无残留绘制")
	# —— B08 白昼点击装饰框 ——
	var frame3: int = _place_frame(game, frame_cell)
	ctl.set_mode(BuildController.BuildMode.NONE)
	var click_pt: Vector2 = _cell_screen_point(game, frame_cell)
	_check(frame3 != GridModel.NO_OCCUPANT and ctl.pick_target(click_pt) == frame_cell \
		and interaction.probe_frame_at(click_pt) == frame3,
		"B08 前置：屏幕坐标反解命中装饰框格与 occupant id")
	_push_left_click(vp, click_pt)
	_check(modal.is_open() and modal.get_mode() == ArtworkModal.Mode.FRAME and modal.get_frame_id() == frame3 \
		and not player.has_day_path(),
		"B08 白昼无工具点击装饰框：打开挂画面板且不产生寻路")
	_check(bool(game.call("is_event_modal_open")) and is_zero_approx(float(game.call("get_effective_sim_dt", 1.0))),
		"B08 面板打开期间纳入统一模态（sim_dt == 0）")
	# —— B09 关闭后恢复点击寻路 ——
	modal.close_all()
	_check(not modal.is_open() and not bool(game.call("is_event_modal_open")), "B09 前置：关闭挂画面板恢复模拟")
	var walk_cell: Vector2i = _find_day_path_target(game)
	var walk_pt: Vector2 = _cell_screen_point(game, walk_cell)
	_push_left_click(vp, walk_pt)
	_check(walk_cell != Vector2i(-1, -1) and not modal.is_open() and player.has_day_path(),
		"B09 关闭面板后点击空甲板格：恢复白昼点击寻路且不再弹面板")
	if player.has_day_path():
		player.clear_day_path()
	# —— B10 建造模式不抢点击 ——
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FRAME_ID)
	_push_left_click(vp, click_pt)
	_check(not modal.is_open() and ctl.get_mode() == BuildController.BuildMode.FURNITURE \
		and overlay.get_frame_count() == 1 and grid.get_occupant_id_at(frame_cell) == frame3,
		"B10 建造模式（FURNITURE 选中）点击装饰框：不弹面板、模式不变")
	# —— B11 REMOVE 模式走拆除分支 ——
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_push_left_click(vp, click_pt)
	_check(not modal.is_open() and ctl.get_mode() == BuildController.BuildMode.REMOVE \
		and overlay.get_frame_count() == 0 and grid.get_occupant_id_at(frame_cell) == GridModel.NO_OCCUPANT \
		and not player.has_day_path(),
		"B11 X 拆除模式点击装饰框：走拆除分支删除占用、不弹面板")
	# —— B12 夜间点击与锁定面板 ——
	var frame4: int = _place_frame(game, frame_cell)
	ctl.set_mode(BuildController.BuildMode.NONE)
	_grant_artworks(game, [STARLIGHT_ID])
	var star_card: Dictionary = reg.get_card(STARLIGHT_ID)
	var night_mount: Dictionary = art.try_mount(frame4, STARLIGHT_ID)
	_check(frame4 != GridModel.NO_OCCUPANT and bool(night_mount.get("ok", false)), "B12 前置：重新放框并挂入《星月夜》")
	cycle.force_next_phase()
	_check(cycle.phase == GameCycle.Phase.NIGHT and not art.can_edit(), "B12 前置：切入 NIGHT 阶段")
	var night_pt: Vector2 = _cell_screen_point(game, frame_cell)
	_push_left_click(vp, night_pt)
	var detail: ArtworkDetailView = modal.get_frame_detail()
	var lock_label: Label = modal.get_frame_lock_label()
	_check(modal.is_open() and modal.get_mode() == ArtworkModal.Mode.FRAME and modal.get_frame_id() == frame4 \
		and not player.has_day_path(),
		"B12 夜间点击装饰框：仍打开 FRAME 面板（仅鉴赏，不寻路）")
	_check(lock_label != null and lock_label.visible and lock_label.text == ArtworkModal.FRAME_NIGHT_LOCK_TEXT,
		"B12 夜间面板显示锁定提示文案（白昼后可免费更换）")
	_check(modal.get_frame_row_status(STARLIGHT_ID) == "[当前挂载]" \
		and modal.get_frame_row_button(STARLIGHT_ID) != null and modal.get_frame_row_button(STARLIGHT_ID).disabled \
		and not modal.get_frame_preview_button().disabled and modal.get_frame_rows().size() == 1,
		"B12 夜间挂载行 [当前挂载] 且操作按钮禁用；全屏鉴赏按钮仍可用")
	_check(detail != null and detail.get_title_text() == str(star_card.get("title", "")) \
		and detail.is_origin_expanded() == false and detail.get_origin_button_text() == ArtworkDetailView.ORIGIN_COLLAPSED_TEXT \
		and detail.image_frame.visible == false,
		"B12 夜间面板详情展示当前作品标题、出处默认折叠、面板内不重复显示原图")
	modal.close_all()
	_free_game(game)

# ———————————————————————— 5.1B B13–B23 奇观、出处折叠与面板 ————————————————————————

func _test_frontend_wonder_and_origins() -> void:
	print("[Baton5 B13-B23 奇观演出、Toast、出处折叠与装饰框面板]")
	var game: Node = _spawn_game(9502, _tmp_path("frontend_wonder.json"))
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	var modal: ArtworkModal = game.get("_artwork_modal") as ArtworkModal
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var reg: ArtworkCardRegistry = game.call("get_artwork_registry") as ArtworkCardRegistry
	var store: ArtGalleryStore = game.get("_art_gallery") as ArtGalleryStore
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var ev: EventSystem = game.call("get_event_system") as EventSystem
	var bp: BlueprintUnlockModal = game.get("blueprints") as BlueprintUnlockModal
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var ctl: BuildController = game.get("_controller") as BuildController
	var grid: GridModel = game.get("_grid") as GridModel
	var vp: Viewport = game.get_viewport()
	var luoshen_card: Dictionary = reg.get_card(LUOSHEN_ID)
	# —— B13 首次获得 → 奇观演出 ——
	var hit: Dictionary = {}
	var guard: int = 0
	while hit.is_empty() and guard < 80:
		hit = art.resolve_salvage(1 + guard / 20)
		guard += 1
	var first_id: StringName = StringName(str(hit.get("artwork_id", "")))
	_check(not hit.is_empty() and first_id != &"" and StringName(str(hit.get("id", ""))) == first_id \
		and str(hit.get("title", "")) != "" and hit.get("card", null) is Dictionary \
		and bool(hit.get("first_global", false)) and art.get_owned_ids().has(first_id) \
		and store.is_unlocked(String(first_id)),
		"B13 前置：首次打捞命中名作（返回 artwork_id/first_global/card 且永久图鉴解锁）")
	_check(bool(game.get("_presentation_transition")) and not modal.is_open() \
		and bool(game.call("is_event_modal_open")) and is_zero_approx(float(game.call("get_effective_sim_dt", 0.5))),
		"B13 首次获得先进入奇观交接过渡态：推迟到下一帧、期间 sim_dt == 0 且输入被阻塞")
	game.call("_deferred_present_wonder")
	var heading: Label = modal.find_child("WonderHeading", true, false) as Label
	_check(modal.is_open() and modal.get_mode() == ArtworkModal.Mode.WONDER \
		and modal.get_wonder_artwork_id() == first_id and modal.is_wonder_tween_active() \
		and heading != null and heading.text == ArtworkModal.WONDER_HEADING_TEXT \
		and modal.get_wonder_detail().get_title_text() == str(hit.get("title", "")),
		"B13 延迟帧打开 WONDER 奇观：id/标题正确、标题「名作重现」、入场 Tween 激活")
	_push_key(vp, KEY_ESCAPE)
	_check(not modal.is_open() and not bool(game.call("is_event_modal_open")) \
		and is_equal_approx(float(game.call("get_effective_sim_dt", 0.5)), 0.5) \
		and (game.get("_artwork_pause_snapshot") as Dictionary).is_empty(),
		"B13 Esc 跳过奇观：关闭模态、清空暂停快照、白昼 sim_dt 恢复")
	# —— B14 非首获 Toast ——
	var previous_showcase_mode: String = AudioManager.artwork_showcase_mode
	AudioManager.set_artwork_showcase_mode("new_only", false)
	art.acquired.emit(TITANIC_ID, false)
	AudioManager.set_artwork_showcase_mode(previous_showcase_mode, false)
	_check(hud.is_artwork_toast_visible() \
		and hud.get_artwork_toast_text() == "打捞到名作《%s》，可在白昼挂入舱内装饰框" % str(reg.get_card(TITANIC_ID).get("title", "")) \
		and not modal.is_open() and not bool(game.call("is_event_modal_open")),
		"B14 非首获 Toast：文案正确、非模态不打断且不开奇观")
	hud.call("_tick_artwork_toast", 5.0)
	_check(not hud.is_artwork_toast_visible() and hud.get_artwork_toast_text() == "",
		"B14 Toast 超时自动隐藏并清空文本")
	# —— B15 事件弹窗阻塞奇观 ——
	var fixture: Dictionary = {
		"id": "b15_probe_event", "title": "名作展示层探针", "body": "仅用于验证奇观排队。",
		"pool": "salvage", "weight": 1, "conditions": [],
		"options": [{"id": "ack", "label": "知道了"}, {"id": "later", "label": "稍后再说"}],
	}
	_check(ev.get_registry().load_from_array([fixture]), "B15 前置：注册探针事件卡")
	var ctx: Dictionary = game.call("build_event_context") as Dictionary
	var opened_event: Dictionary = ev.trigger_card(&"b15_probe_event", ctx)
	_check(not opened_event.is_empty() and ev.is_modal_open() and bool(game.call("is_event_modal_open")),
		"B15 前置：探针事件弹窗打开")
	art.acquired.emit(HOLLOW_ID, true)
	var queue: Array = game.get("_artwork_presentations")
	_check(not modal.is_open() and not bool(game.get("_presentation_transition")) and not bool(game.get("_presentation_scheduled")) \
		and queue.size() == 1 and str((queue[0] as Dictionary).get("kind", "")) == "wonder" \
		and StringName(str((queue[0] as Dictionary).get("id", ""))) == HOLLOW_ID,
		"B15 事件弹窗打开时获得首获名作：不弹奇观、不入过渡态，仅入队 1 条")
	ev.close_modal_without_option()
	_check(not ev.is_modal_open() and not modal.is_open() \
		and bool(game.get("_presentation_transition")) and bool(game.get("_presentation_scheduled")) \
		and bool(game.call("is_event_modal_open")) and is_zero_approx(float(game.call("get_effective_sim_dt", 0.5))),
		"B15 事件弹窗关闭后仍不立即开奇观（过渡态 + 延迟帧），sim_dt 继续为 0")
	game.call("_deferred_present_wonder")
	_check(modal.is_open() and modal.get_mode() == ArtworkModal.Mode.WONDER and modal.get_wonder_artwork_id() == HOLLOW_ID \
		and not bool(game.get("_presentation_transition")),
		"B15 延迟帧后 WONDER 打开且过渡态解除")
	modal.close_top()
	# —— B16 蓝图解锁模态阻塞奇观 ——
	bp.show()
	_check(bp.visible and bool(game.call("is_event_modal_open")), "B16 前置：蓝图解锁模态显示")
	art.acquired.emit(MATRIX_ID, true)
	queue = game.get("_artwork_presentations")
	_check(not modal.is_open() and not bool(game.get("_presentation_transition")) and queue.size() == 1 \
		and StringName(str((queue[0] as Dictionary).get("id", ""))) == MATRIX_ID,
		"B16 蓝图模态显示时首获名作先入队等待（不弹、不入过渡态）")
	bp.hide()
	bp.changed.emit()
	_check(not modal.is_open() and bool(game.get("_presentation_transition")) and bool(game.get("_presentation_scheduled")),
		"B16 蓝图模态隐藏（changed）后进入过渡态并延迟排帧")
	game.call("_deferred_present_wonder")
	_check(modal.is_open() and modal.get_mode() == ArtworkModal.Mode.WONDER and modal.get_wonder_artwork_id() == MATRIX_ID,
		"B16 延迟帧后 WONDER 打开对应名作")
	modal.close_all()
	# —— B17 同一记 Esc 只关蓝图，不误关下一帧奇观 ——
	bp.show()
	bp._queue.clear()
	art.acquired.emit(STARLIGHT_ID, true)
	_check(bp.visible and not modal.is_open() and not bool(game.get("_presentation_transition")) \
		and (game.get("_artwork_presentations") as Array).size() == 1,
		"B17 前置：蓝图模态显示中入队 1 条待演出")
	_push_key(vp, KEY_ESCAPE)
	_check(not bp.visible and not modal.is_open() \
		and bool(game.get("_presentation_transition")) and bool(game.get("_presentation_scheduled")),
		"B17 同一记 Esc 仅关闭蓝图模态：奇观进入过渡态但同帧不打开（不被同一 Esc 误关）")
	game.call("_deferred_present_wonder")
	_check(modal.is_open() and modal.get_mode() == ArtworkModal.Mode.WONDER and modal.get_wonder_artwork_id() == STARLIGHT_ID \
		and not bool(game.get("_presentation_scheduled")),
		"B17 延迟帧后 WONDER 正常打开且未被上一记 Esc 关闭")
	modal.close_top()
	# —— B18 立即跳过与点击跳过 ——
	_check(modal.open_wonder(MARIO_ID) and modal.is_open() and modal.get_mode() == ArtworkModal.Mode.WONDER \
		and modal.is_wonder_tween_active(), "B18 open_wonder 打开：Tween 激活")
	var wd: ArtworkDetailView = modal.get_wonder_detail()
	_check(wd.is_origin_expanded() == false and wd.get_origin_button_text() == ArtworkDetailView.ORIGIN_COLLAPSED_TEXT \
		and wd.get_visible_origin_text() == "" and wd.is_preview_mode() == false,
		"B18 奇观详情默认折叠出处、非预览模式")
	modal.close_top()
	_check(not modal.is_open() and modal.get_wonder_tween() == null and modal.get_wonder_artwork_id() == &"" \
		and wd.image_frame.scale == Vector2.ONE and wd.image_frame.modulate.a == 1.0 \
		and modal.get_backdrop().modulate.a == 1.0 and wd.origin_button.modulate.a == 1.0 \
		and wd.is_origin_expanded() == false and wd.is_preview_mode() == false,
		"B18 立即跳过奇观（close_top）：Tween 终止、视觉复位、状态清空")
	_check(modal.open_wonder(MARIO_ID) and modal.is_open(), "B18 重新打开奇观用于点击跳过")
	_push_left_click(vp, Vector2(24.0, 360.0))
	_check(not modal.is_open() and modal.get_mode() == ArtworkModal.Mode.CLOSED and modal.get_wonder_tween() == null,
		"B18 点击奇观幕布任意位置即跳过并关闭")
	# —— B19 连续三次打开/关闭无残留 ——
	var tween_refs: Array[Tween] = []
	var cycle_ok: bool = true
	for i: int in range(3):
		if not modal.open_wonder(LUOSHEN_ID):
			cycle_ok = false
		var t: Tween = modal.get_wonder_tween()
		if t == null or not modal.is_wonder_tween_active():
			cycle_ok = false
		else:
			tween_refs.append(t)
		modal.close_top()
		if modal.is_open() or modal.get_wonder_tween() != null or modal.get_wonder_artwork_id() != &"":
			cycle_ok = false
		var wd2: ArtworkDetailView = modal.get_wonder_detail()
		if wd2.image_frame.scale != Vector2.ONE or wd2.image_frame.modulate.a != 1.0 \
				or wd2.title_label.modulate.a != 1.0 or wd2.origin_button.modulate.a != 1.0 \
				or modal.get_backdrop().modulate.a != 1.0:
			cycle_ok = false
	_check(cycle_ok and tween_refs.size() == 3 and tween_refs[0] != tween_refs[1] \
		and tween_refs[1] != tween_refs[2] and tween_refs[0] != tween_refs[2],
		"B19 奇观打开/跳过连续 3 次：每次使用新 Tween 且关闭后彻底复位（无残留 Tween/缩放/透明度）")
	# —— B20 缺失揭示音效静默降级 ——
	var original_sfx: Variant = reg.get("_reveal_sfx")
	reg.set("_reveal_sfx", &"b20_missing_sfx_probe")
	_check(reg.get_reveal_sfx_id() == "b20_missing_sfx_probe", "B20 前置：将揭示音效替换为不存在的 id")
	_check(modal.open_wonder(HOLLOW_ID) and modal.is_wonder_tween_active(), "B20 前置：打开奇观 Tween 激活")
	modal.call("_play_reveal_sfx", int(modal.get("_wonder_serial")))
	_check(modal.has_wonder_sfx_played() and not modal.get_wonder_sfx_play_result() and modal.is_wonder_tween_active(),
		"B20 缺失揭示音效静默跳过：记录已尝试、播放结果 false，奇观时间线/Tween 不受影响")
	_check(AudioManager.play("b20_missing_sfx_probe") == false, "B20 AudioManager 对未知音效 id 返回 false")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sfx_manifest.json")) as Dictionary
	var reveal_sfx: Dictionary = ((manifest.get("sounds", {}) as Dictionary).get("artwork_reveal", {})) as Dictionary
	_check(str(reveal_sfx.get("path", "")) == "res://assets/audio/sfx/dawn_bell.wav" \
		and ResourceLoader.exists("res://assets/audio/sfx/dawn_bell.wav") \
		and int(reveal_sfx.get("min_interval_ms", 0)) > 0,
		"B20 sfx_manifest 已登记 artwork_reveal → dawn_bell.wav（带节流且资源存在）")
	modal.close_top()
	reg.set("_reveal_sfx", original_sfx)
	_check(reg.get_reveal_sfx_id() == "artwork_reveal", "B20 恢复默认揭示音效 id")
	# —— B21 奇观出处折叠与被动点击穿透 ——
	_check(modal.open_wonder(LUOSHEN_ID) and modal.is_open(), "B21 前置：打开奇观")
	wd = modal.get_wonder_detail()
	var ob: Button = wd.origin_button
	_check(wd.is_origin_expanded() == false and ob.text == ArtworkDetailView.ORIGIN_COLLAPSED_TEXT \
		and wd.origin_label.visible == false, "B21 奇观详情默认折叠出处（按钮文案与隐藏态一致）")
	ob.pressed.emit()
	_check(wd.is_origin_expanded() and wd.get_origin_button_text() == ArtworkDetailView.ORIGIN_EXPANDED_TEXT \
		and wd.origin_label.visible and wd.get_visible_origin_text() == ArtworkDetailView.format_origin_text(luoshen_card) \
		and modal.is_open() and modal.get_mode() == ArtworkModal.Mode.WONDER,
		"B21 点击 [查看原作与致敬] 展开出处原文且不关闭奇观")
	_check(ob.mouse_filter == Control.MOUSE_FILTER_STOP \
		and wd.image_frame.mouse_filter == Control.MOUSE_FILTER_IGNORE \
		and wd.info_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE \
		and wd.modifier_box.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"B21 奇观被动模式下仅出处按钮响应鼠标（其余区域穿透供点击跳过）")
	_check(modal.open_wonder(STARLIGHT_ID) and modal.get_wonder_detail().is_origin_expanded() == false \
		and modal.get_wonder_detail().get_origin_button_text() == ArtworkDetailView.ORIGIN_COLLAPSED_TEXT \
		and modal.get_wonder_detail().origin_label.visible == false,
		"B21 切换/重开奇观时出处折叠复位")
	modal.close_top()
	# —— B22 装饰框面板换画与全屏鉴赏 ——
	_expand_frame_zone(game)
	var frame_cell: Vector2i = _find_place_cell(game, FRAME_ID)
	var frame_id: int = _place_frame(game, frame_cell)
	ctl.set_mode(BuildController.BuildMode.NONE)
	_grant_artworks(game, [LUOSHEN_ID, TITANIC_ID])
	var titanic_card: Dictionary = reg.get_card(TITANIC_ID)
	var mounted: Dictionary = art.try_mount(frame_id, LUOSHEN_ID)
	_check(frame_id != GridModel.NO_OCCUPANT and bool(mounted.get("ok", false)) \
		and modal.open_frame(frame_id) and modal.get_mode() == ArtworkModal.Mode.FRAME,
		"B22 前置：建框并挂入《洛神赋图》，打开 FRAME 面板")
	var fd: ArtworkDetailView = modal.get_frame_detail()
	_check(fd.is_origin_expanded() == false and fd.get_title_text() == str(luoshen_card.get("title", "")) \
		and fd.image_frame.visible == false and fd.get_origin_button_text() == ArtworkDetailView.ORIGIN_COLLAPSED_TEXT \
		and modal.get_frame_lock_label().visible == false,
		"B22 装饰框面板详情：标题正确、出处折叠、不重复显示原图、白昼无锁定提示")
	fd.origin_button.pressed.emit()
	_check(fd.is_origin_expanded() and fd.get_visible_origin_text() == ArtworkDetailView.format_origin_text(luoshen_card),
		"B22 面板内可展开出处原文")
	var titanic_btn: Button = modal.get_frame_row_button(TITANIC_ID)
	var luoshen_btn: Button = modal.get_frame_row_button(LUOSHEN_ID)
	_check(luoshen_btn != null and titanic_btn != null and not titanic_btn.disabled \
		and modal.get_frame_row_status(LUOSHEN_ID) == "[当前挂载]" \
		and modal.get_frame_row_status(TITANIC_ID) == "[可挂载]" \
		and luoshen_btn.text == "卸下" and titanic_btn.text == "挂入",
		"B22 前置：挂载行状态与按钮文案正确（[当前挂载]/[可挂载]）")
	if titanic_btn != null:
		titanic_btn.pressed.emit()
	_check(art.get_mounted_artwork(frame_id) == TITANIC_ID \
		and modal.get_frame_detail().get_title_text() == str(titanic_card.get("title", "")) \
		and modal.get_frame_detail().is_origin_expanded() == false \
		and modal.get_frame_row_status(TITANIC_ID) == "[当前挂载]" \
		and modal.get_frame_row_status(LUOSHEN_ID) == "[可挂载]" \
		and modal.get_frame_message().contains(str(titanic_card.get("title", ""))) \
		and modal.is_open() and modal.get_mode() == ArtworkModal.Mode.FRAME,
		"B22 点击另一幅作品行完成换画：详情刷新且出处折叠复位、行状态互换、给出中文确认消息")
	var preview_btn: Button = modal.get_frame_preview_button()
	_check(not preview_btn.disabled, "B22 有挂画时全屏鉴赏按钮可用")
	preview_btn.pressed.emit()
	_check(modal.get_mode() == ArtworkModal.Mode.PREVIEW and modal.get_preview_artwork_id() == TITANIC_ID \
		and modal.is_preview_from_frame() and _stack_matches(modal.get_screen_stack(), ["frame", "preview"]) \
		and modal.is_open(), "B22 装饰框→全屏鉴赏：PREVIEW 压入返回栈且标记来源为装饰框")
	modal.close_top()
	_check(modal.is_open() and modal.get_mode() == ArtworkModal.Mode.FRAME and modal.get_frame_id() == frame_id \
		and _stack_matches(modal.get_screen_stack(), ["frame"]),
		"B22 全屏鉴赏 Esc 只退回装饰框面板（不直接关闭）")
	modal.close_all()
	_check(not modal.is_open(), "B22 close_all 关闭装饰框面板")
	# —— B23 统一宿主内的图鉴层与出处复位 ——
	_check(modal.open_gallery() and modal.get_mode() == ArtworkModal.Mode.GALLERY and modal.is_open(),
		"B23 前置：打开 GALLERY 模态")
	var gv: ArtworkGalleryView = modal.get_gallery_view()
	_check(gv != null and gv.is_open() and _stack_matches(modal.get_screen_stack(), ["gallery"]) \
		and _stack_matches(gv.get_screen_stack(), ["gallery"]), "B23 图鉴初始停留在列表层")
	var got_ok: bool = gv.show_detail(first_id)
	var got_card: Dictionary = reg.get_card(first_id)
	var gd: ArtworkDetailView = gv.get_detail_view()
	_check(got_ok and gv.get_stage() == ArtworkGalleryView.Stage.DETAIL \
		and _stack_matches(modal.get_screen_stack(), ["gallery", "gallery_detail"]) \
		and gd.is_origin_expanded() == false and gd.get_title_text() == str(got_card.get("title", "")),
		"B23 图鉴详情：进入 DETAIL 层、标题正确、出处默认折叠")
	gd.origin_button.pressed.emit()
	_check(gd.is_origin_expanded() and gd.get_visible_origin_text() == ArtworkDetailView.format_origin_text(got_card),
		"B23 图鉴详情可展开出处原文")
	var switch_id: StringName = TITANIC_ID if first_id != TITANIC_ID else LUOSHEN_ID
	var switch_unlock: bool = store.unlock(String(switch_id))
	var switch_ok: bool = gv.show_detail(switch_id)
	var switch_card: Dictionary = reg.get_card(switch_id)
	_check(switch_unlock and switch_ok and gd.is_origin_expanded() == false \
		and gd.get_title_text() == str(switch_card.get("title", "")) \
		and gd.get_origin_button_text() == ArtworkDetailView.ORIGIN_COLLAPSED_TEXT,
		"B23 切换另一幅已解锁作品：详情刷新且出处折叠复位")
	var gback_ok: bool = gv.handle_escape()
	_check(gback_ok and gv.get_stage() == ArtworkGalleryView.Stage.LIST \
		and _stack_matches(modal.get_screen_stack(), ["gallery"]) and modal.is_open(),
		"B23 详情层 Esc/返回仅退回图鉴列表，模态仍开")
	modal.close_all()
	_check(not modal.is_open() and not gv.is_open() and gv.get_stage() == ArtworkGalleryView.Stage.LIST \
		and not bool(game.call("is_event_modal_open")), "B23 close_all 关闭图鉴：复位到列表并释放模态")
	_free_game(game)

# ———————————————————————— 5.1B B24–B36 模态冻结与输入锁 ————————————————————————

func _test_frontend_freeze_and_input_lock() -> void:
	print("[Baton5 B24-B36 名作模态冻结与输入锁]")
	var game: Node = _spawn_game(9504, _tmp_path("frontend_freeze.json"))
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var hazards: HazardManager = game.get("_hazards") as HazardManager
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var player: Player = game.get("_player") as Player
	var ctl: BuildController = game.get("_controller") as BuildController
	var modal: ArtworkModal = game.get("_artwork_modal") as ArtworkModal
	var overlay: ArtworkFrameOverlay = game.get("_artwork_overlay") as ArtworkFrameOverlay
	var undo_stack: BuildUndoStack = game.get("_undo_stack") as BuildUndoStack
	var cam: CameraRig = game.get("_camera") as CameraRig
	var vp: Viewport = game.get_viewport()
	_expand_frame_zone(game)
	var frame_cell: Vector2i = _find_place_cell(game, FRAME_ID)
	var frame_id: int = _place_frame(game, frame_cell)
	ctl.set_mode(BuildController.BuildMode.NONE)
	_check(frame_id != GridModel.NO_OCCUPANT and overlay.get_frame_count() == 1, "B24 前置：白昼已建 1 座装饰框")
	cycle.force_next_phase()
	var leak_ok: bool = hazards.spawn_at(&"leak", Vector2i(6, 8))
	game.set("night_speed_mult", 2.0)
	var night_ready: bool = cycle.phase == GameCycle.Phase.NIGHT and leak_ok and hazards.get_active_count() >= 1
	_check(night_ready, "B24 前置：切入 NIGHT 并生成 1 处漏水危机、夜间倍速设为 2x")
	var opened_frame: bool = modal.open_frame(frame_id)
	var snap: Dictionary = game.get("_artwork_pause_snapshot") as Dictionary
	_check(opened_frame and modal.is_open() and modal.get_mode() == ArtworkModal.Mode.FRAME \
		and bool(game.call("is_event_modal_open")) and is_zero_approx(float(game.call("get_effective_sim_dt", 1.0))) \
		and bool(snap.get("valid", false)) and is_equal_approx(float(snap.get("night_speed_mult", 0.0)), 2.0) \
		and not bool(snap.get("night_paused", true)),
		"B24 夜间打开 FRAME 模态：纳入 is_event_modal_open、sim_dt==0，暂停快照记录 2x/未暂停")
	# —— 基线 ——
	var time_before: float = cycle.time_left
	var water_before: float = flood.get_max_level()
	var crew_before: String = JSON.stringify(crew.export_state())
	var player_cell_before: Vector2i = player.get_grid_cell()
	var hazards_before: String = JSON.stringify(hazards.export_state())
	var active_before: int = hazards.get_active_count()
	var undo_before: int = undo_stack.get_count()
	var cam_pos_before: Vector2 = cam.position
	var cam_zoom_before: float = cam.zoom.x
	var stance_before: int = crew.get_stance()
	for i: int in range(3):
		game.call("_process", 0.5)
		await get_tree().process_frame
	_check(is_equal_approx(flood.get_max_level(), water_before), "B25 模态打开期间多帧 + _process(0.5)：进水水位不推进")
	_check(JSON.stringify(crew.export_state()) == crew_before and player.get_grid_cell() == player_cell_before \
		and not player.is_moving(),
		"B26 模态打开期间船员状态与主角格位完全冻结")
	_check(is_equal_approx(cycle.time_left, time_before), "B27 模态打开期间夜间倒计时不流逝")
	_check(JSON.stringify(hazards.export_state()) == hazards_before and hazards.get_active_count() == active_before \
		and active_before >= 1,
		"B28 模态打开期间漏水危机进度/存活状态不推进")
	# —— B29 WASD ——
	_push_key(vp, KEY_W)
	_push_key(vp, KEY_A)
	_push_key(vp, KEY_S)
	_push_key(vp, KEY_D)
	_check(player.get_grid_cell() == player_cell_before and not player.has_day_path() and not player.is_moving(),
		"B29 模态打开期间 WASD 被吞：主角不移动、不生成寻路")
	# —— B30 X ——
	_push_key(vp, KEY_X)
	_check(ctl.get_mode() == BuildController.BuildMode.NONE, "B30 模态打开期间 X 键被吞：建造/拆除模式保持 NONE")
	# —— B31 Q / C / 滚轮 ——
	_push_key(vp, KEY_Q)
	_push_key(vp, CrewSystem.STANCE_CYCLE_KEY)
	var wheel_ev: InputEventMouseButton = InputEventMouseButton.new()
	wheel_ev.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_ev.pressed = true
	wheel_ev.position = Vector2(640.0, 360.0)
	wheel_ev.global_position = wheel_ev.position
	vp.push_input(wheel_ev, true)
	_check(ctl.get_mode() == BuildController.BuildMode.NONE and crew.get_stance() == stance_before \
		and cam.position.is_equal_approx(cam_pos_before) and is_equal_approx(cam.zoom.x, cam_zoom_before),
		"B31 模态打开期间 Q/C 快捷键与滚轮缩放被吞（模式/指令/相机均不变）")
	# —— B32 Ctrl+Z / E / Space / F ——
	_push_key(vp, KEY_Z, true)
	_push_key(vp, KEY_E)
	_push_key(vp, KEY_SPACE)
	_push_key(vp, KEY_F)
	_check(undo_stack.get_count() == undo_before and overlay.get_frame_count() == 1 \
		and grid_occupant_ok(game, frame_cell, frame_id),
		"B32 Ctrl+Z 被吞：撤销栈条数不变、装饰框仍在原位")
	_check(not bool(game.get("night_paused")) and is_equal_approx(float(game.get("night_speed_mult")), 2.0) \
		and ctl.get_mode() == BuildController.BuildMode.NONE,
		"B32 E/Space/F 被吞：不触发建造/暂停切换/夜间倍速切换")
	# —— B33 画面点击 ——
	var deck_cell: Vector2i = _find_day_path_target(game)
	var deck_pt: Vector2 = _cell_screen_point(game, deck_cell)
	_push_left_click(vp, deck_pt)
	_check(deck_cell != Vector2i(-1, -1) and not player.has_day_path() \
		and player.get_grid_cell() == player_cell_before and ctl.get_mode() == BuildController.BuildMode.NONE \
		and modal.is_open() and modal.get_mode() == ArtworkModal.Mode.FRAME and modal.get_frame_id() == frame_id,
		"B33 模态打开期间点击空甲板不产生寻路、不切换工具、面板保持打开")
	# —— B34 关闭后恢复推进 ——
	modal.close_all()
	_check(not modal.is_open() and not bool(game.call("is_event_modal_open")) \
		and float(game.call("get_effective_sim_dt", 1.0)) > 0.0,
		"B34 关闭模态：is_event_modal_open 复位、sim_dt 恢复正值")
	var water_after_close: float = flood.get_max_level()
	var time_after_close: float = cycle.time_left
	game.call("_process", 1.0)
	await get_tree().process_frame
	_check(flood.get_max_level() > water_after_close and cycle.time_left < time_after_close,
		"B34 关闭后模拟恢复推进：水位上升、倒计时递减")
	# —— B35 夜间 2x 倍速精确还原 ——
	var snap_after: Dictionary = game.get("_artwork_pause_snapshot") as Dictionary
	_check(is_equal_approx(float(game.get("night_speed_mult")), 2.0) \
		and is_equal_approx(float(game.call("get_effective_sim_dt", 1.0)), 2.0) and snap_after.is_empty(),
		"B35 关闭后夜间 2x 倍速精确还原（未被重置为 1x）且暂停快照清空")
	var reopen_ok: bool = modal.open_frame(frame_id)
	var reopen_mult: float = float(game.get("night_speed_mult"))
	var reopen_dt: float = float(game.call("get_effective_sim_dt", 1.0))
	modal.close_all()
	_check(reopen_ok and is_equal_approx(reopen_mult, 2.0) and is_zero_approx(reopen_dt) \
		and is_equal_approx(float(game.get("night_speed_mult")), 2.0) \
		and is_equal_approx(float(game.call("get_effective_sim_dt", 1.0)), 2.0),
		"B35 二次打开/关闭：打开时记录 2x 并冻结，关闭后仍还原 2x")
	# —— B36 手动暂停与模态共存 ——
	game.call("set_night_paused", true)
	_check(bool(game.get("night_paused")) and is_zero_approx(float(game.call("get_effective_sim_dt", 1.0))) \
		and not cycle.is_processing(), "B36 前置：手动暂停生效（sim_dt==0 且倒计时停表）")
	var paused_open: bool = modal.open_frame(frame_id)
	var paused_during: bool = bool(game.get("night_paused"))
	modal.close_all()
	_check(paused_open and paused_during and bool(game.get("night_paused")) \
		and is_equal_approx(float(game.get("night_speed_mult")), 2.0) \
		and is_zero_approx(float(game.call("get_effective_sim_dt", 1.0))) \
		and not cycle.is_processing(),
		"B36 手动暂停中打开/关闭模态：暂停状态与 2x 设置均保留（不被模态关闭误恢复为运行）")
	game.call("set_night_paused", false)
	_free_game(game)

func grid_occupant_ok(game: Node, cell: Vector2i, occupant_id: int) -> bool:
	var grid: GridModel = game.get("_grid") as GridModel
	return grid != null and grid.get_occupant_id_at(cell) == occupant_id

# ———————————————————————— 5.1B B37–B44 永久图鉴双入口 ————————————————————————

func _test_frontend_gallery_entries() -> void:
	print("[Baton5 B37-B44 永久图鉴双入口、三分类与分层返回]")
	# ———— A. 标题页 / 系统菜单入口（导航阻塞沙盒） ————
	var nav_game: Node = _spawn_nav_game(_tmp_path("gallery_front_nav.json"))
	var nav = _nav_of(nav_game)
	var reg: ArtworkCardRegistry = nav_game.call("get_artwork_registry") as ArtworkCardRegistry
	var store: ArtGalleryStore = nav_game.call("get_art_gallery") as ArtGalleryStore
	var reg_total: int = reg.get_base_cards().size()
	var vp: Viewport = get_viewport()
	_check(nav != null and nav.is_title() and reg_total == Baseline.count("base_artworks"), "B37 前置：主界面以标题态打开（130 幅基础名作）")
	_check(nav != null and nav_game.process_mode == Node.PROCESS_MODE_DISABLED \
		and bool(nav_game.get("_navigation_blocked")) and nav.process_mode == Node.PROCESS_MODE_ALWAYS \
		and int(nav.layer) == 110,
		"B38 前置：导航阻塞沙盒进程（DISABLED）；导航覆盖层自身 PROCESS_MODE_ALWAYS / layer 110")
	# —— B37 标题页入口 ——
	var title_btn: Button = _find_named_button(nav, "TitleGallery") if nav != null else null
	_check(title_btn != null and title_btn.text == "名作图鉴" and not title_btn.disabled,
		"B37 标题页存在可点的「名作图鉴」按钮")
	if title_btn != null:
		title_btn.pressed.emit()
	var gv: ArtworkGalleryView = nav.get_gallery_view() if nav != null else null
	_check(nav.is_gallery() and gv != null and gv.is_open() and nav._curtain.visible == false \
		and gv.get_progress_text() == ("已解锁 0 / %d" % Baseline.count("base_artworks")) and gv.get_unlocked_count() == 0 \
		and gv.get_total_count() == reg_total,
		"B37 标题页点「名作图鉴」：进入 GALLERY 覆盖层、隐藏幕布、进度「已解锁 0 / 97」")
	_check(gv != null and gv.can_process() and gv.get("_store") == store and gv.get("_registry") == reg,
		"B37 宿主进程 DISABLED 时图鉴视图仍可处理（ALWAYS 继承）且复用宿主注册表与图鉴存储")
	if gv != null and gv.is_open():
		gv.get_close_button().pressed.emit()
	_check(nav.is_title() and gv != null and not gv.is_open() and nav._curtain.visible == true \
		and bool(nav_game.get("_navigation_blocked")),
		"B37 图鉴关闭按钮：退出图鉴返回标题页、幕布恢复、导航仍阻塞沙盒")
	# —— B38 系统菜单入口 ——
	nav.show_menu()
	var menu_btn: Button = _find_named_button(nav, "MenuGallery")
	_check(menu_btn != null and menu_btn.text == "名作图鉴" and not menu_btn.disabled \
		and not nav.is_title() and not nav.is_gallery() and nav._curtain.visible == true,
		"B38 系统菜单页存在「名作图鉴」按钮")
	if menu_btn != null:
		menu_btn.pressed.emit()
	var menu_gv: ArtworkGalleryView = nav.get_gallery_view()
	_check(nav.is_gallery() and menu_gv != null and menu_gv.is_open() and nav._curtain.visible == false,
		"B38 系统菜单点「名作图鉴」：进入同一图鉴覆盖层")
	var blocked_ok: bool = nav_game.process_mode == Node.PROCESS_MODE_DISABLED \
		and bool(nav_game.get("_navigation_blocked"))
	var film_tab: Button = menu_gv.get_category_button(ArtworkCardRegistry.CATEGORY_FILM_TV) if menu_gv != null else null
	if film_tab != null:
		film_tab.pressed.emit()
	_check(blocked_ok and menu_gv != null and menu_gv.can_process() and film_tab != null \
		and menu_gv.get_selected_category() == ArtworkCardRegistry.CATEGORY_FILM_TV \
		and menu_gv.get_grid_item_count() == _base_category_count(reg, ArtworkCardRegistry.CATEGORY_FILM_TV),
		"B38 菜单阻塞沙盒期间图鉴页签仍可交互（切换分类并重建网格）")
	if menu_gv != null and menu_gv.is_open():
		menu_gv.get_close_button().pressed.emit()
	_check(not nav.is_gallery() and nav._curtain.visible == true and menu_gv != null and not menu_gv.is_open() \
		and not nav.is_title() and bool(nav_game.get("_navigation_blocked")),
		"B38 菜单来源关闭图鉴：回到系统菜单页（不误关菜单、不恢复沙盒进程）")
	# —— B43/B44 菜单 → 图鉴 Esc 逐层退栈与返回来源页 ——
	var unlocked_a: bool = store.unlock(String(LUOSHEN_ID))
	var unlocked_b: bool = store.unlock(String(TITANIC_ID))
	nav.show_gallery()
	gv = nav.get_gallery_view()
	_check(unlocked_a and unlocked_b and nav.is_gallery() and gv.is_open() \
		and gv.get_progress_text() == ("已解锁 2 / %d" % Baseline.count("base_artworks")) and gv.get("_store") == store,
		"B43 前置：解锁 2 幅后从系统菜单打开图鉴（进度「已解锁 2 / 97」，与沙盒共用同一份存储）")
	var opened_detail: bool = gv.show_detail(LUOSHEN_ID)
	_check(opened_detail and gv.get_stage() == ArtworkGalleryView.Stage.DETAIL \
		and _stack_matches(gv.get_screen_stack(), ["gallery", "gallery_detail"]) \
		and gv.is_detail_visible() and not gv.is_list_visible(),
		"B43 图鉴列表 → 详情：返回栈压入一层（gallery, gallery_detail）")
	var opened_preview: bool = gv.show_preview()
	_check(opened_preview and gv.get_stage() == ArtworkGalleryView.Stage.PREVIEW \
		and _stack_matches(gv.get_screen_stack(), ["gallery", "gallery_detail", "preview"]) \
		and gv.get_preview_detail() != null and gv.get_preview_detail().is_preview_mode() \
		and gv.is_preview_visible() and not gv.is_detail_visible(),
		"B43 详情 → 全屏预览：返回栈压入第二层（gallery, gallery_detail, preview）")
	_push_key(vp, KEY_ESCAPE)
	_check(nav.is_gallery() and gv.is_open() and gv.get_stage() == ArtworkGalleryView.Stage.DETAIL \
		and _stack_matches(gv.get_screen_stack(), ["gallery", "gallery_detail"]) \
		and not gv.get_preview_detail().is_preview_mode() and nav._curtain.visible == false,
		"B43 第一次 Esc：PREVIEW → DETAIL，仅弹出栈顶一层、图鉴与导航页保持")
	_push_key(vp, KEY_ESCAPE)
	_check(nav.is_gallery() and gv.is_open() and gv.get_stage() == ArtworkGalleryView.Stage.LIST \
		and _stack_matches(gv.get_screen_stack(), ["gallery"]) \
		and gv.get_detail_artwork_id() == &"" and nav._curtain.visible == false,
		"B43 第二次 Esc：DETAIL → LIST，仅弹出栈顶一层、图鉴仍打开")
	_push_key(vp, KEY_ESCAPE)
	_check(not nav.is_gallery() and not gv.is_open() and not nav.is_title() \
		and nav._curtain.visible == true and bool(nav_game.get("_navigation_blocked")) \
		and nav_game.process_mode == Node.PROCESS_MODE_DISABLED \
		and _find_named_button(nav, "MenuGallery") != null,
		"B44 第三次 Esc（LIST 根部）：退出图鉴回到系统菜单页，不误关导航、沙盒仍阻塞")
	_push_key(vp, KEY_ESCAPE)
	_check(not nav.is_gallery() and not nav.is_title() and nav._curtain.visible == false \
		and not bool(nav_game.get("_navigation_blocked")),
		"B44 回到菜单页后再按 Esc 才关闭菜单（导航状态机恢复原语义）")
	nav.show_title()
	nav.show_gallery()
	gv = nav.get_gallery_view()
	_check(nav.is_gallery() and gv.is_open(), "B44 标题页 → 图鉴 打开（前置）")
	_push_key(vp, KEY_ESCAPE)
	_check(nav.is_title() and not nav.is_gallery() and not gv.is_open() \
		and nav._curtain.visible == true and bool(nav_game.get("_navigation_blocked")) \
		and nav_game.process_mode == Node.PROCESS_MODE_DISABLED,
		"B44 标题页图鉴按 Esc：只退出图鉴回到标题页（不误关标题/不解除沙盒阻塞）")
	_free_game(nav_game)
	# ———— B. HUD 顶栏入口（局内运行中 → 统一模态 GALLERY） ————
	var game: Node = _spawn_game(9505, _tmp_path("gallery_front_hud.json"))
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var modal: ArtworkModal = game.get("_artwork_modal") as ArtworkModal
	var reg2: ArtworkCardRegistry = game.call("get_artwork_registry") as ArtworkCardRegistry
	var store2: ArtGalleryStore = game.call("get_art_gallery") as ArtGalleryStore
	var total2: int = reg2.get_enabled_ids().size()
	var gallery_btn: Button = hud.get_artwork_gallery_button()
	var row: Node = hud.get("_row") as Node
	var main_btn: Button = hud.get("_main_button") as Button
	var timer_btn: Button = hud.get("_timer_toggle_button") as Button
	_check(gallery_btn != null and gallery_btn.name == &"ArtworkGalleryButton" and gallery_btn.text == "名作图鉴" \
		and not gallery_btn.disabled and row != null and main_btn != null and timer_btn != null \
		and gallery_btn.get_index() == timer_btn.get_index() + 1 and gallery_btn.get_index() == main_btn.get_index() - 1,
		"B39 HUD 顶栏「名作图鉴」按钮存在，位于计时按钮与主按钮之间")
	if gallery_btn != null:
		gallery_btn.pressed.emit()
	var hgv: ArtworkGalleryView = modal.get_gallery_view()
	_check(modal.is_open() and modal.get_mode() == ArtworkModal.Mode.GALLERY and hgv != null and hgv.is_open() \
		and _stack_matches(modal.get_screen_stack(), ["gallery"]) and bool(game.call("is_event_modal_open")) \
		and is_zero_approx(float(game.call("get_effective_sim_dt", 1.0))),
		"B39 局内点 HUD「名作图鉴」：统一模态宿主以 GALLERY 模式打开并冻结模拟")
	_check(hgv != null and hgv.get("_store") == store2 and hgv.get("_registry") == reg2 \
		and hgv.get_progress_text() == ("已解锁 0 / %d" % Baseline.count("base_artworks")),
		"B39 局内图鉴复用同一份永久图鉴存储（初始「已解锁 0 / 97」）")
	var hud_unlock: bool = store2.unlock(String(LUOSHEN_ID))
	_check(hud_unlock and hgv != null and hgv.get_progress_text() == ("已解锁 1 / %d" % Baseline.count("base_artworks")) and hgv.get_unlocked_count() == 1,
		"B39 图鉴解锁写入宿主同一存储后视图实时刷新（「已解锁 1 / 97」）")
	# —— B40 三分类 ——
	var expect_labels: Dictionary = {
		ArtworkCardRegistry.CATEGORY_CLASSICAL: "艺术名作",
		ArtworkCardRegistry.CATEGORY_FILM_TV: "影视漫画",
		ArtworkCardRegistry.CATEGORY_VIDEO_GAME: "电子游戏",
	}
	var tabs_text_ok: bool = true
	var tabs_count_ok: bool = true
	for cat_var: Variant in [ArtworkCardRegistry.CATEGORY_CLASSICAL, ArtworkCardRegistry.CATEGORY_FILM_TV, ArtworkCardRegistry.CATEGORY_VIDEO_GAME]:
		var cat: String = str(cat_var)
		var tab: Button = hgv.get_category_button(cat) if hgv != null else null
		if tab == null or tab.text != str(expect_labels.get(cat, "")):
			tabs_text_ok = false
			continue
		tab.pressed.emit()
		if hgv.get_selected_category() != cat or hgv.get_grid_item_count() != _base_category_count(reg2, cat):
			tabs_count_ok = false
	_check(tabs_text_ok, "B40 三分类页签文案：艺术名作 / 影视漫画 / 电子游戏")
	_check(tabs_count_ok, "B40 三分类页签点击切换：当前分类与网格条目数同注册表一致")
	# —— B41 未解锁占位不可泄露 ——
	hgv.select_category(ArtworkCardRegistry.CATEGORY_FILM_TV)
	var locked_ids: Array[StringName] = []
	for film_id_var: StringName in reg2.get_category_ids(ArtworkCardRegistry.CATEGORY_FILM_TV):
		if reg2.is_enabled(film_id_var) and not reg2.is_variant(film_id_var):
			locked_ids.append(film_id_var)
	# 25d 授权同步：合入 25b 后影视漫画基础名作 47 张。
	var locked_ok: bool = locked_ids.size() == Baseline.count("film_tv") and hgv.get_grid_item_count() == locked_ids.size()
	var forbidden: Array[String] = []
	for lid: StringName in locked_ids:
		var lcard: Dictionary = reg2.get_card(lid)
		forbidden.append(String(lid))
		forbidden.append(str(lcard.get("title", "")))
		forbidden.append(str(lcard.get("epigraph", "")))
		forbidden.append(str(lcard.get("origin_note", "")))
		forbidden.append(str(lcard.get("image", "")))
		forbidden.append(str(lcard.get("image", "")).get_file().get_basename())
	for i: int in range(hgv.get_grid_item_count()):
		var item: Dictionary = hgv.get_grid_item_by_index(i)
		var ibtn: Button = item.get("button", null) as Button
		var iname: Label = item.get("name_label", null) as Label
		var isub: Label = item.get("sub_label", null) as Label
		if str(item.get("status", "")) != "locked" or item.get("thumb", null) != null \
				or iname == null or iname.text != ArtworkGalleryView.LOCKED_PLACEHOLDER_TEXT \
				or isub == null or isub.text != ArtworkGalleryView.LOCKED_DETAIL_TEXT \
				or ibtn == null or not ibtn.disabled or ibtn.tooltip_text != "" \
				or String(ibtn.name) != "GalleryItem%d" % i or not ibtn.get_meta_list().is_empty():
			locked_ok = false
			continue
		var texts: Array[String] = []
		var names: Array[String] = []
		_collect_descendant_texts(ibtn, texts, names)
		names.append(String(ibtn.name))
		texts.append(ibtn.tooltip_text)
		for t: String in texts:
			for bad: String in forbidden:
				if bad != "" and t.contains(bad):
					locked_ok = false
		for nm: String in names:
			for lid2: StringName in locked_ids:
				if nm.contains(String(lid2)):
					locked_ok = false
	_check(locked_ok, "B41 未解锁项统一剪影占位（未发现/？）、不可点击、无 tooltip/metadata、不泄露标题或资源路径")
	var film_locked_id: StringName = locked_ids[0] if locked_ids.size() > 0 else TITANIC_ID
	var locked_detail_ok: bool = hgv.show_detail(film_locked_id)
	_check(not locked_detail_ok and hgv.get_stage() == ArtworkGalleryView.Stage.LIST \
		and _stack_matches(hgv.get_screen_stack(), ["gallery"]) and not hgv.is_detail_visible() \
		and hgv.get_detail_artwork_id() == &"" and hgv.get_detail_view().get_title_text() == "" \
		and hgv.get_detail_view().get_origin_button_text() == ArtworkDetailView.ORIGIN_COLLAPSED_TEXT,
		"B41 未解锁项 show_detail 被拒：不进入详情、不暴露原图/出处/词条")
	# —— B42 已解锁 → 详情 → 全屏鉴赏（缩放/平移/双击复位/逐层返回） ——
	hgv.select_category(ArtworkCardRegistry.CATEGORY_CLASSICAL)
	var luoshen_item: Dictionary = hgv.get_grid_item(LUOSHEN_ID)
	var luoshen_btn: Button = luoshen_item.get("button", null) as Button
	var luoshen_thumb: TextureRect = luoshen_item.get("thumb", null) as TextureRect
	var luoshen_lbl: Label = luoshen_item.get("name_label", null) as Label
	var luoshen_sub: Label = luoshen_item.get("sub_label", null) as Label
	var luoshen_card2: Dictionary = reg2.get_card(LUOSHEN_ID)
	_check(str(luoshen_item.get("status", "")) == "unlocked" and luoshen_btn != null and not luoshen_btn.disabled \
		and luoshen_thumb != null and luoshen_thumb.texture != null \
		and luoshen_lbl != null and luoshen_lbl.text == str(luoshen_card2.get("title", "")) \
		and luoshen_sub != null and luoshen_sub.text == ArtworkGalleryView.UNLOCKED_SUBTITLE,
		"B42 已解锁作品在网格中显示中文标题、副标题与缩略图且可点击")
	if luoshen_btn != null:
		luoshen_btn.pressed.emit()
	var detail: ArtworkDetailView = hgv.get_detail_view()
	var expected_mods: Array = luoshen_card2.get("modifiers", []) as Array
	var mod_parts: PackedStringArray = PackedStringArray()
	for mod_var: Variant in expected_mods:
		mod_parts.append(ArtworkDetailView.describe_modifier_text(mod_var as Dictionary))
	_check(hgv.get_stage() == ArtworkGalleryView.Stage.DETAIL and hgv.get_detail_artwork_id() == LUOSHEN_ID \
		and _stack_matches(modal.get_screen_stack(), ["gallery", "gallery_detail"]) \
		and modal.get_mode() == ArtworkModal.Mode.GALLERY \
		and detail.get_title_text() == str(luoshen_card2.get("title", "")) \
		and detail.get_category_text() == "艺术名作" \
		and detail.get_epigraph_text() == str(luoshen_card2.get("epigraph", "")) \
		and detail.get_modifier_lines().size() == expected_mods.size() \
		and detail.get_modifier_text() == " / ".join(mod_parts) \
		and detail.is_origin_expanded() == false,
		"B42 点击已解锁作品进入图鉴详情：标题/分类/题记/词条中文描述完整、出处默认折叠")
	detail.origin_button.pressed.emit()
	_check(detail.is_origin_expanded() and detail.get_visible_origin_text() == ArtworkDetailView.format_origin_text(luoshen_card2),
		"B42 图鉴详情展开出处原文")
	var pv_btn: Button = hgv.get_preview_button()
	pv_btn.pressed.emit()
	_check(hgv.get_stage() == ArtworkGalleryView.Stage.PREVIEW \
		and _stack_matches(modal.get_screen_stack(), ["gallery", "gallery_detail", "preview"]) \
		and hgv.is_preview_visible() and not hgv.is_detail_visible(),
		"B42 全屏鉴赏：进入 PREVIEW 层且返回栈为 gallery→detail→preview")
	await get_tree().process_frame
	await get_tree().process_frame
	var pvd: ArtworkDetailView = hgv.get_preview_detail()
	var frame_size: Vector2 = pvd.get_image_frame_size()
	var fitted: Rect2 = pvd.get_fitted_image_rect()
	var ptex: Texture2D = pvd.get_texture()
	var aspect_ok: bool = frame_size.x > 0.0 and frame_size.y > 0.0 and ptex != null \
		and fitted.size.x > 0.0 and fitted.size.y > 0.0 \
		and is_equal_approx(fitted.size.x / fitted.size.y, ptex.get_size().x / ptex.get_size().y)
	_check(pvd.is_preview_mode() and ptex != null \
		and pvd.get_displayed_image_path() == str(luoshen_card2.get("image", "")) \
		and aspect_ok and is_equal_approx(pvd.get_zoom_level(), 1.0) and pvd.get_pan_offset().is_zero_approx(),
		"B42 全屏预览加载原图、等比适配画心、初始 1.0× 居中")
	pvd.zoom_by(1.5)
	var z_mid: float = pvd.get_zoom_level()
	pvd.zoom_by(10.0)
	var z_max: float = pvd.get_zoom_level()
	pvd.zoom_by(0.001)
	var z_min: float = pvd.get_zoom_level()
	_check(is_equal_approx(z_mid, 1.5) and is_equal_approx(z_max, ArtworkDetailView.ZOOM_MAX) \
		and is_equal_approx(z_min, ArtworkDetailView.ZOOM_MIN) and pvd.get_pan_offset().is_zero_approx(),
		"B42 缩放范围钳位在 1.0×–4.0×（1.5 生效 / 超上限到 4.0 / 回 1.0 时平移归零）")
	pvd.set_zoom_level(2.5)
	var max_pan: Vector2 = pvd.get_max_pan_offset()
	var can_pan: bool = max_pan.x > 0.0 or max_pan.y > 0.0
	pvd.pan_by(Vector2(-99999.0, -99999.0))
	var pan_neg: Vector2 = pvd.get_pan_offset()
	pvd.pan_by(Vector2(99999.0, 99999.0))
	var pan_pos: Vector2 = pvd.get_pan_offset()
	var drawn: Rect2 = pvd.get_drawn_image_rect()
	var img_center: Vector2 = frame_size * 0.5
	_check(can_pan and pan_neg.x >= -max_pan.x - 0.001 and pan_neg.y >= -max_pan.y - 0.001 \
		and pan_pos.x <= max_pan.x + 0.001 and pan_pos.y <= max_pan.y + 0.001 \
		and is_equal_approx(pan_neg.x, -max_pan.x) and is_equal_approx(pan_neg.y, -max_pan.y) \
		and is_equal_approx(pan_pos.x, max_pan.x) and is_equal_approx(pan_pos.y, max_pan.y) \
		and drawn.position.is_equal_approx(img_center - drawn.size * 0.5 + pan_pos),
		"B42 放大后拖动平移被边界钳位在 ±max_pan（不拖出画心）")
	var dbl: InputEventMouseButton = InputEventMouseButton.new()
	dbl.button_index = MOUSE_BUTTON_LEFT
	dbl.pressed = true
	dbl.double_click = true
	dbl.position = frame_size * 0.5
	pvd._gui_input(dbl)
	_check(is_equal_approx(pvd.get_zoom_level(), ArtworkDetailView.ZOOM_MIN) and pvd.get_pan_offset().is_zero_approx() \
		and is_equal_approx(pvd.get_drawn_image_rect().size.x, fitted.size.x),
		"B42 全屏预览双击复位：回到 1.0× 居中适配")
	var pback: bool = hgv.handle_escape()
	_check(pback and hgv.get_stage() == ArtworkGalleryView.Stage.DETAIL \
		and _stack_matches(modal.get_screen_stack(), ["gallery", "gallery_detail"]) \
		and not pvd.is_preview_mode() and is_equal_approx(pvd.get_zoom_level(), ArtworkDetailView.ZOOM_MIN) \
		and detail.is_origin_expanded() == false,
		"B42 预览返回详情：收起预览、缩放复位、详情出处重新折叠")
	var dback: bool = hgv.handle_escape()
	_check(dback and hgv.get_stage() == ArtworkGalleryView.Stage.LIST \
		and _stack_matches(modal.get_screen_stack(), ["gallery"]) and modal.is_open() \
		and modal.get_mode() == ArtworkModal.Mode.GALLERY and not hgv.is_detail_visible() and hgv.is_list_visible(),
		"B42 详情返回列表：返回栈回到 gallery，模态保持打开")
	var root_back: bool = hgv.handle_escape()
	_check(root_back == false and hgv.get_stage() == ArtworkGalleryView.Stage.LIST \
		and modal.is_open() and modal.get_mode() == ArtworkModal.Mode.GALLERY,
		"B42 LIST 根部 handle_escape 返回 false（交由宿主关闭）")
	modal.close_all()
	_check(not modal.is_open() and not hgv.is_open() and not bool(game.call("is_event_modal_open")) \
		and is_equal_approx(float(game.call("get_effective_sim_dt", 1.0)), 1.0),
		"B42 关闭图鉴模态：恢复白昼模拟时钟（sim_dt 恢复为 1.0）")
	_free_game(game)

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
