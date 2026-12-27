extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 8 棒专项自检：48 幅名作全量入卡、结构化隐藏原作折叠区、方案 A 隐藏彩蛋格、
## 46 基础池 + 差分掷骰 + 单局同组互斥、第 6 棒 11 条新通道挂框/卸框实机验真。
## 所有图鉴存储一律隔离在 OS.get_temp_dir() 子目录，绝不读写玩家的 user://art_gallery.json。
const GAME := preload("res://scenes/m2_sandbox.tscn")
const REGISTRY_PATH := "res://data/artworks/artwork_cards.json"
const FRAME_ID := &"art_frame_2x1"
const SON_BASE := &"art_the_son_of_man"
const SON_ALT := &"art_the_son_of_man_alt"
const SHINE_BASE := &"art_the_shining_laevateinn"
const SHINE_AXE := &"art_the_shining_axe"

var _passed: int = 0
var _failed: int = 0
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
	_tmp_root = OS.get_temp_dir().path_join("touhouark_baton8_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_tmp_root)
	_default_exists_before = FileAccess.file_exists("user://art_gallery.json")
	if _default_exists_before:
		_default_bytes_before = FileAccess.get_file_as_bytes("user://art_gallery.json")
	await get_tree().process_frame
	_test_registry_and_textures()
	_test_variant_pairs_and_validation()
	_test_salvage_probability_and_exclusion()
	await _test_gallery_plan_a_ui()
	_test_origin_section()
	_test_channels_mount_unmount()
	_test_buff_text_no_raw_keys()
	await get_tree().process_frame
	var default_exists_after: bool = FileAccess.file_exists("user://art_gallery.json")
	var default_same: bool = default_exists_after == _default_exists_before
	if default_same and _default_exists_before:
		default_same = FileAccess.get_file_as_bytes("user://art_gallery.json") == _default_bytes_before
	_check(default_same, "Z20 全程未触碰正式图鉴文件 user://art_gallery.json")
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


func _place_frame(game: Node, cell: Vector2i) -> int:
	var ctl: BuildController = game.get("_controller") as BuildController
	var grid: GridModel = game.get("_grid") as GridModel
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(FRAME_ID)
	if cell == Vector2i(-1, -1) or not ctl.place_at(cell):
		return GridModel.NO_OCCUPANT
	return grid.get_occupant_id_at(cell)


## 2×1 装饰框需要连续 2 格实心楼板；先横向扩出 2..9 列保证可实建。
func _expand_frame_zone(game: Node) -> void:
	var ctl: BuildController = game.get("_controller") as BuildController
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	if ctl == null or econ == null:
		return
	if econ.get_scrap() < 200:
		econ.add_scrap(200 - econ.get_scrap(), ScrapEconomy.REASON_EVENT)
	for column: int in [3, 2, 8, 9]:
		ctl._try_expand_deck(Vector2i(column, 8))


# ———————————————————————— A. 48 张名作加载与贴图 ————————————————————————

func _test_registry_and_textures() -> void:
	print("[Baton8 A 48 幅名作加载与贴图]")
	var reg: ArtworkCardRegistry = _new_registry_fixture()
	_check(reg.get_validation_errors().is_empty(), "A01 99 张名作卡带无校验错误")
	# 25d 授权同步：合入 25b 后共 133 张启用卡（130 基础：50 / 47 / 33，+ 2 隐藏差分 + 1 典藏）。
	_check(reg.get_card_count() == Baseline.count("artworks") and reg.get_enabled_ids().size() == Baseline.count("artworks"), "A01 133 张名作全部加载并启用")
	var ids: Array[StringName] = reg.get_all_ids()
	var seen: Dictionary = {}
	var dup_ok: bool = true
	for cid: StringName in ids:
		if seen.has(cid):
			dup_ok = false
		seen[cid] = true
	_check(ids.size() == Baseline.count("artworks") and dup_ok, "A02 133 个名作 ID 无重复")
	var bases: Array = reg.get_base_cards()
	var cat_counts: Dictionary = {"classical_art": 0, "film_tv": 0, "video_game": 0}
	for bid_var: Variant in bases:
		var bid: StringName = bid_var as StringName
		var cat: String = str(reg.get_card(bid).get("category", ""))
		if cat_counts.has(cat):
			cat_counts[cat] = int(cat_counts[cat]) + 1
	var variants: Array = []
	for cid: StringName in ids:
		if reg.is_variant(cid):
			variants.append(cid)
	_check(bases.size() == Baseline.count("base_artworks") and variants.size() == 2, "A03 130 张基础名作 + 2 张隐藏差分")
	_check(int(cat_counts["classical_art"]) == Baseline.count("classical_art") and int(cat_counts["film_tv"]) == Baseline.count("film_tv") \
		and int(cat_counts["video_game"]) == Baseline.count("video_game"), "A03 三类基础数精确 50 / 47 / 33")
	var textures_ok: bool = true
	var image_binding_ok: bool = true
	var fields_ok: bool = true
	var title_ok: bool = true
	for cid: StringName in ids:
		var card: Dictionary = reg.get_card(cid)
		var expected_image: String = "res://assets/artworks/%s.webp" % String(cid)
		if str(card.get("image", "")) != expected_image:
			image_binding_ok = false
		if not FileAccess.file_exists(expected_image) or not ResourceLoader.exists(expected_image):
			textures_ok = false
		else:
			var res: Resource = load(expected_image)
			if not (res is Texture2D):
				textures_ok = false
			else:
				var tex: Texture2D = res as Texture2D
				if tex.get_width() <= 0 or tex.get_height() <= 0:
					textures_ok = false
		for key: String in ["title", "epigraph", "origin_title", "origin_creator", "origin_year", "origin_country", "origin_note"]:
			if str(card.get(key, "")).strip_edges() == "":
				fields_ok = false
		if bool(card.get("enabled", false)) != true:
			fields_ok = false
		var title: String = str(card.get("title", ""))
		if title.begins_with("《") or title.ends_with("》"):
			title_ok = false
	_check(image_binding_ok, "A04 48 张 image 统一指向 res://assets/artworks/<id>.webp")
	_check(textures_ok, "A04 48 张 .webp 贴图均可真实载入且非空")
	_check(fields_ok, "A05 48 张卡 title/epigraph/origin_* 结构化字段齐全且 enabled=true")
	_check(title_ok, "A05 48 张卡 title 均无外层《》")


# ———————————————————————— B. 隐藏差分一致性与链路校验 ————————————————————————

func _test_variant_pairs_and_validation() -> void:
	print("[Baton8 B 隐藏差分一致性与链路校验]")
	var reg: ArtworkCardRegistry = _new_registry_fixture()
	_check(reg.is_variant(SON_ALT) and not reg.is_variant(SON_BASE) \
		and reg.is_variant(SHINE_AXE) and not reg.is_variant(SHINE_BASE), "B01 is_variant 正确识别 2 组差分与基础卡")
	_check(not reg.is_variant(&"art_not_exist") and reg.get_group_base_id(&"art_not_exist") == &"",
		"B01 未知卡不误判为差分且 group_base 为空")
	_check(reg.get_group_base_id(SON_ALT) == SON_BASE and reg.get_group_base_id(SON_BASE) == SON_BASE \
		and reg.get_group_base_id(SHINE_AXE) == SHINE_BASE and reg.get_group_base_id(SHINE_BASE) == SHINE_BASE,
		"B01 get_group_base_id 对差分返回基础卡、对基础卡返回自身")
	_check(reg.get_variants_of(SON_BASE) == [SON_ALT] and reg.get_variants_of(SHINE_BASE) == [SHINE_AXE] \
		and reg.get_variants_of(&"art_the_milkmaid").is_empty(),
		"B01 get_variants_of 精确返回同组差分（无差分返回空）")
	_check(not reg.get_base_cards().has(SON_ALT) and not reg.get_base_cards().has(SHINE_AXE) \
		and reg.get_base_cards().has(SON_BASE) and reg.get_base_cards().has(SHINE_BASE),
		"B01 get_base_cards 仅含基础名作")
	# 两对差分逐项一致（title / epigraph / 全部 origin_* / modifiers 逐字一致）
	var pairs: Array = [[SON_BASE, SON_ALT, 0.01], [SHINE_BASE, SHINE_AXE, 0.10]]
	for pair_var: Variant in pairs:
		var pair: Array = pair_var as Array
		var base_id: StringName = pair[0] as StringName
		var variant_id: StringName = pair[1] as StringName
		var base_card: Dictionary = reg.get_card(base_id)
		var variant_card: Dictionary = reg.get_card(variant_id)
		var same: bool = true
		for key: String in ["title", "epigraph", "origin_title", "origin_creator", "origin_year", "origin_country", "origin_note"]:
			if str(base_card.get(key, "")) != str(variant_card.get(key, "")):
				same = false
		var base_mods: Array = base_card.get("modifiers", []) as Array
		var variant_mods: Array = variant_card.get("modifiers", []) as Array
		if base_mods.size() != variant_mods.size() or JSON.stringify(base_mods) != JSON.stringify(variant_mods):
			same = false
		if str(variant_card.get("variant_of", "")) != String(base_id) \
			or not is_equal_approx(float(variant_card.get("variant_chance", 0.0)), float(pair[2])):
			same = false
		_check(same, "B02 差分对 %s ↔ %s：title/epigraph/origin_*/modifiers 逐项一致且 variant_of/chance 正确" \
			% [String(base_id), String(variant_id)])
	# 优先级字段解析（art_battlefield_1 的 OVERRIDE 带 priority: 100）
	var bf_card: Dictionary = reg.get_card(&"art_battlefield_1")
	var bf_priority_ok: bool = false
	for bf_mod_var: Variant in bf_card.get("modifiers", []) as Array:
		var bf_mod: Dictionary = bf_mod_var as Dictionary
		if str(bf_mod.get("stat_key", "")) == "hull_daily_first_damage_mult":
			bf_priority_ok = str(bf_mod.get("op", "")) == "OVERRIDE" \
				and is_equal_approx(float(bf_mod.get("value", -1.0)), 0.5) \
				and int(bf_mod.get("priority", -1)) == 100
	_check(bf_priority_ok, "B03 art_battlefield_1 的 hull_daily_first_damage_mult OVERRIDE 0.5 带 priority: 100")
	# 差分链路非法构造：自指 / 链式 / 缺目标 / 概率越界 / 同组概率和 > 1 全部隔离
	var base_probe: Dictionary = {
		"id": "art_base_probe", "title": "基础探针", "category": "film_tv",
		"image": "res://assets/artworks/art_titanic.webp",
		"epigraph": "x", "origin_note": "x", "enabled": true,
		"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1}],
	}
	var variant_ok: Dictionary = {
		"id": "art_var_probe", "title": "差分探针", "category": "film_tv",
		"image": "res://assets/artworks/art_titanic.webp",
		"epigraph": "x", "origin_note": "x", "enabled": true,
		"variant_of": "art_base_probe", "variant_chance": 0.25,
		"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1}],
	}
	var bad_variants: Array = [
		{"id": "bad_var_self", "variant_of": "bad_var_self", "variant_chance": 0.1},
		{"id": "bad_var_missing", "variant_of": "art_missing_base", "variant_chance": 0.1},
		{"id": "bad_var_chain", "variant_of": "art_var_probe", "variant_chance": 0.1},
		{"id": "bad_var_zero", "variant_of": "art_base_probe", "variant_chance": 0.0},
		{"id": "bad_var_over", "variant_of": "art_base_probe", "variant_chance": 1.1},
		{"id": "bad_var_sum", "variant_of": "art_base_probe", "variant_chance": 0.8},
	]
	var cards_bad: Array = [base_probe, variant_ok]
	for bad_var: Variant in bad_variants:
		var bad_dict: Dictionary = {
			"id": str((bad_var as Dictionary).get("id", "")),
			"title": "坏差分", "category": "film_tv",
			"image": "res://assets/artworks/art_titanic.webp",
			"epigraph": "x", "origin_note": "x", "enabled": true,
			"variant_of": str((bad_var as Dictionary).get("variant_of", "")),
			"variant_chance": float((bad_var as Dictionary).get("variant_chance", 0.0)),
			"modifiers": [{"target": "flood", "stat_key": "crew.bail_speed", "op": "MULT", "value": 0.1}],
		}
		cards_bad.append(bad_dict)
	var reg_bad: ArtworkCardRegistry = ArtworkCardRegistry.new()
	var loaded_bad: bool = reg_bad.load_from_data({"version": 1, "reveal_sfx": "artwork_reveal", "cards": cards_bad})
	var bad_isolated: bool = true
	for bad_var2: Variant in bad_variants:
		var bad_id: StringName = StringName(str((bad_var2 as Dictionary).get("id", "")))
		if reg_bad.has_card(bad_id) or reg_bad.is_variant(bad_id):
			bad_isolated = false
	_check(loaded_bad and reg_bad.has_card(&"art_base_probe") and reg_bad.has_card(&"art_var_probe") \
		and reg_bad.get_card_count() == 2 and bad_isolated \
		and reg_bad.get_variants_of(&"art_base_probe") == [&"art_var_probe"] \
		and not reg_bad.get_validation_errors().is_empty(),
		"B04 非法差分（自指/链式/缺目标/概率0/概率>1/同组和>1）全部隔离且不拖垮合法差分")
	_check(reg.get_variants_of(SON_BASE)[0] == SON_ALT \
		and is_equal_approx(float(reg.get_card(SON_ALT).get("variant_chance", 0.0)), 0.01) \
		and is_equal_approx(float(reg.get_card(SHINE_AXE).get("variant_chance", 0.0)), 0.10),
		"B05 正式数据差分概率：人之子 alt=1%、闪芙 axe=10%")


# ———————————————————————— C. 概率与互斥实测 ————————————————————————

func _test_salvage_probability_and_exclusion() -> void:
	print("[Baton8 C 46 基础池等权 / 差分掷骰 / 单局同组互斥]")
	var reg: ArtworkCardRegistry = _new_registry_fixture()
	var probe: ArtworkSystem = _new_sys(reg, null, null, null, null, 1)
	var remaining: Array[StringName] = probe.get_remaining_ids()
	var pool_base_only: bool = remaining.size() == Baseline.count("base_artworks")
	for cid: StringName in remaining:
		if reg.is_variant(cid) or not reg.is_enabled(cid):
			pool_base_only = false
	_check(pool_base_only, "C01 打捞候选池仅含 97 张启用的基础名作，不含任何差分")
	# C02 97 基础池等权：9700 次首抽样本，每组建模期望 100 次
	var sample_count: int = 9700
	var group_hits: Dictionary = {}
	for bid_var: Variant in reg.get_base_cards():
		group_hits[bid_var as StringName] = 0
	var sampled: int = 0
	for seed_value: int in range(sample_count):
		var sys: ArtworkSystem = _new_sys(reg, null, null, null, null, seed_value + 1000)
		var res: Dictionary = {}
		for _try: int in range(6):
			res = sys.resolve_salvage(1)
			if not res.is_empty():
				break
		if res.is_empty():
			continue
		var got_id: StringName = StringName(str(res.get("artwork_id", "")))
		var base_id: StringName = reg.get_group_base_id(got_id)
		if group_hits.has(base_id):
			group_hits[base_id] = int(group_hits[base_id]) + 1
			sampled += 1
	var min_hits: int = 999999
	var max_hits: int = 0
	var missing: int = 0
	var sum_hits: int = 0
	for bid_key: Variant in group_hits.keys():
		var hits: int = int(group_hits[bid_key])
		sum_hits += hits
		min_hits = mini(min_hits, hits)
		max_hits = maxi(max_hits, hits)
		if hits == 0:
			missing += 1
	_check(sampled == sample_count and sum_hits == sample_count and missing == 0 \
		and min_hits >= 50 and max_hits <= 155,
		"C02 46 基础池等权抽样 %d 次：每组命中 %d~%d 次（期望 100，无遗漏）" % [sampled, min_hits, max_hits])
	print("  [实测] C02 46 基础等权：样本 %d，组命中 min=%d max=%d（期望 100）" % [sampled, min_hits, max_hits])
	# C03 命中本体时 1% / 10% 差分掷骰实测（直接走系统内部 _roll_variant，独立语义域 RNG）
	var rng_sys: ArtworkSystem = _new_sys(reg, null, null, null, null, 424242)
	var roll_samples: int = 10000
	var son_alt_hits: int = 0
	var son_base_hits: int = 0
	for serial: int in range(1, roll_samples + 1):
		var rolled: StringName = StringName(str(rng_sys.call("_roll_variant", SON_BASE, 1, serial)))
		if rolled == SON_ALT:
			son_alt_hits += 1
		elif rolled == SON_BASE:
			son_base_hits += 1
	var axe_hits: int = 0
	var shine_base_hits: int = 0
	for serial2: int in range(1, roll_samples + 1):
		var rolled2: StringName = StringName(str(rng_sys.call("_roll_variant", SHINE_BASE, 1, serial2)))
		if rolled2 == SHINE_AXE:
			axe_hits += 1
		elif rolled2 == SHINE_BASE:
			shine_base_hits += 1
	var non_variant_roll: StringName = StringName(str(rng_sys.call("_roll_variant", &"art_the_milkmaid", 1, 1)))
	_check(son_alt_hits + son_base_hits == roll_samples and son_alt_hits >= 55 and son_alt_hits <= 155 \
		and axe_hits + shine_base_hits == roll_samples and axe_hits >= 850 and axe_hits <= 1150 \
		and non_variant_roll == &"art_the_milkmaid",
		"C03 差分掷骰 %d 次：人之子 alt 命中 %d 次（约 1%%）、闪芙 axe 命中 %d 次（约 10%%），普通卡恒返回本体" \
		% [roll_samples, son_alt_hits, axe_hits])
	print("  [实测] C03 差分掷骰 %d 次：alt=%d（%.2f%%），axe=%d（%.2f%%）" \
		% [roll_samples, son_alt_hits, float(son_alt_hits) * 100.0 / float(roll_samples), axe_hits, float(axe_hits) * 100.0 / float(roll_samples)])
	# C04 实机打捞端到端：用正式数据截取单组两卡做 3000 / 1000 局首抽，差分可真实产出
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
	var all_cards: Array = (parsed as Dictionary).get("cards", []) as Array
	var son_pair: Dictionary = _subset_registry(all_cards, [SON_BASE, SON_ALT])
	var son_reg: ArtworkCardRegistry = ArtworkCardRegistry.new()
	var son_loaded: bool = son_reg.load_from_data(son_pair)
	var son_pair_alt: int = 0
	var son_pair_draws: int = 3000
	for seed_i: int in range(son_pair_draws):
		var p_sys: ArtworkSystem = _new_sys(son_reg, null, null, null, null, seed_i + 5000)
		var p_res: Dictionary = {}
		for _t: int in range(6):
			p_res = p_sys.resolve_salvage(1)
			if not p_res.is_empty():
				break
		if StringName(str(p_res.get("artwork_id", ""))) == SON_ALT:
			son_pair_alt += 1
	_check(son_loaded and son_pair_alt >= 12 and son_pair_alt <= 70,
		"C04 实机打捞 %d 局命中人之子组：alt 差分真实触发 %d 次（约 1%%）" % [son_pair_draws, son_pair_alt])
	print("  [实测] C04 人之子组实机 %d 局：alt=%d（%.2f%%）" \
		% [son_pair_draws, son_pair_alt, float(son_pair_alt) * 100.0 / float(son_pair_draws)])
	var shine_pair: Dictionary = _subset_registry(all_cards, [SHINE_BASE, SHINE_AXE])
	var shine_reg: ArtworkCardRegistry = ArtworkCardRegistry.new()
	var shine_loaded: bool = shine_reg.load_from_data(shine_pair)
	var shine_pair_axe: int = 0
	var shine_pair_draws: int = 1000
	for seed_j: int in range(shine_pair_draws):
		var q_sys: ArtworkSystem = _new_sys(shine_reg, null, null, null, null, seed_j + 7000)
		var q_res: Dictionary = {}
		for _t2: int in range(6):
			q_res = q_sys.resolve_salvage(1)
			if not q_res.is_empty():
				break
		if StringName(str(q_res.get("artwork_id", ""))) == SHINE_AXE:
			shine_pair_axe += 1
	_check(shine_loaded and shine_pair_axe >= 58 and shine_pair_axe <= 152,
		"C04 实机打捞 %d 局命中闪芙组：axe 差分真实触发 %d 次（约 10%%）" % [shine_pair_draws, shine_pair_axe])
	print("  [实测] C04 闪芙组实机 %d 局：axe=%d（%.2f%%）" \
		% [shine_pair_draws, shine_pair_axe, float(shine_pair_axe) * 100.0 / float(shine_pair_draws)])
	# C05 单局同组互斥：已拥有差分后同组基卡从候选池剔除；整局抽空也绝不同时拥有本体与差分
	var state_sys: ArtworkSystem = _new_sys(reg, null, null, null, null, 777)
	state_sys.import_state({
		"version": 1, "owned_ids": [String(SHINE_AXE)],
		"miss_streak": 0, "salvage_serial": 0, "mounts": {},
	}, 777)
	var rem_after_variant: Array[StringName] = state_sys.get_remaining_ids()
	# 25d 授权同步：130 基础 + 2 隐藏差分（分类 50 / 47 / 33）。
	_check(rem_after_variant.size() == Baseline.count("base_artworks") - 1 and not rem_after_variant.has(SHINE_BASE) \
		and not rem_after_variant.has(SHINE_AXE),
		"C05 本局已拥有差分后，同组基础卡被排除出候选池（基础池 97 → 96）")
	var full_sys: ArtworkSystem = _new_sys(reg, null, null, null, null, 20260808)
	var guard: int = 0
	while not full_sys.get_remaining_ids().is_empty() and guard < 900:
		full_sys.resolve_salvage(1 + guard / 10)
		guard += 1
	var both_owned: bool = (full_sys.owns(SON_BASE) and full_sys.owns(SON_ALT)) \
		or (full_sys.owns(SHINE_BASE) and full_sys.owns(SHINE_AXE))
	_check(full_sys.get_remaining_ids().is_empty() and full_sys.get_owned_ids().size() == Baseline.count("base_artworks") and not both_owned,
		"C05 单局抽空 97 组基础：绝不同时产出本体与差分")


func _subset_registry(all_cards: Array, keep_ids: Array) -> Dictionary:
	var cards_out: Array = []
	for card_var: Variant in all_cards:
		var card: Dictionary = card_var as Dictionary
		if keep_ids.has(StringName(str(card.get("id", "")))):
			cards_out.append(card.duplicate(true))
	return {"version": 1, "reveal_sfx": "artwork_reveal", "cards": cards_out}


# ———————————————————————— D. 方案 A 隐藏彩蛋格图鉴 UI ————————————————————————

func _test_gallery_plan_a_ui() -> void:
	print("[Baton8 D 方案 A：隐藏彩蛋格图鉴 UI]")
	var reg: ArtworkCardRegistry = _new_registry_fixture()
	var store_path: String = _tmp_path("gallery_baton8.json")
	var store: ArtGalleryStore = ArtGalleryStore.new(store_path)
	var root: Control = Control.new()
	root.name = "GalleryTestRoot"
	root.size = Vector2(1280, 720)
	add_child(root)
	var view: ArtworkGalleryView = ArtworkGalleryView.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.setup(reg, store)
	view.open()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(view.is_open() and view.get_selected_category() == ArtworkGalleryView.CATEGORY_ALL \
		and view.get_category_button(ArtworkGalleryView.CATEGORY_ALL) != null \
		and view.get_category_button(ArtworkGalleryView.CATEGORY_ALL).text == "全部",
		"D01 图鉴打开默认停留在「全部」页签")
	_check(view.get_total_count() == Baseline.count("base_artworks") and view.get_unlocked_count() == 0 \
		and view.get_hidden_unlocked_count() == 0 and view.get_progress_text() == ("已解锁 0 / %d" % Baseline.count("base_artworks")),
		"D02 未解锁差分：分母 130、进度「已解锁 0 / 130」")
	var all_locked_base: bool = view.get_grid_item_count() == Baseline.count("base_artworks")
	for i: int in range(view.get_grid_item_count()):
		var item: Dictionary = view.get_grid_item_by_index(i)
		if str(item.get("status", "")) != "locked" or bool(item.get("is_variant", true)):
			all_locked_base = false
	_check(all_locked_base and view.get_grid_item(SON_ALT).is_empty() \
		and view.get_grid_item(SHINE_AXE).is_empty(),
		"D03 未解锁差分不渲染灰影：网格仅 97 格基础占位且无任何差分条目")
	view.select_category(ArtworkCardRegistry.CATEGORY_CLASSICAL)
	_check(view.get_total_count() == Baseline.count("classical_art") and view.get_grid_item_count() == Baseline.count("classical_art") \
		and view.get_progress_text() == ("已解锁 0 / %d" % Baseline.count("classical_art")),
		"D04 艺术名作分类：分母 50、进度「已解锁 0 / 50」、网格 50 格")
	view.select_category(ArtworkCardRegistry.CATEGORY_FILM_TV)
	_check(view.get_total_count() == Baseline.count("film_tv") and view.get_grid_item_count() == Baseline.count("film_tv") \
		and view.get_progress_text() == ("已解锁 0 / %d" % Baseline.count("film_tv")),
		"D04 影视漫画分类：分母 47、进度「已解锁 0 / 47」、网格 47 格")
	view.select_category(ArtworkCardRegistry.CATEGORY_VIDEO_GAME)
	_check(view.get_total_count() == Baseline.count("video_game") and view.get_grid_item_count() == Baseline.count("video_game") \
		and view.get_progress_text() == ("已解锁 0 / %d" % Baseline.count("video_game")),
		"D04 电子游戏分类：分母 33、进度「已解锁 0 / 33」、网格 33 格")
	# 解锁第一张隐藏差分（闪芙 axe）
	store.unlock(String(SHINE_AXE))
	await get_tree().process_frame
	view.select_category(ArtworkGalleryView.CATEGORY_ALL)
	_check(view.get_grid_item_count() == Baseline.count("base_artworks") + 1 and view.get_hidden_unlocked_count() == 1 \
		and view.get_unlocked_count() == 0 \
		and view.get_progress_text() == ("已解锁 0 / %d（含隐藏彩蛋 +1）" % Baseline.count("base_artworks")),
		"D05 解锁 1 张隐藏差分后「全部」：131 格、进度「已解锁 0 / 130（含隐藏彩蛋 +1）」")
	var axe_item: Dictionary = view.get_grid_item(SHINE_AXE)
	var axe_btn: Button = axe_item.get("button", null) as Button
	var axe_badge: Label = axe_item.get("variant_badge", null) as Label
	_check(not axe_item.is_empty() and str(axe_item.get("status", "")) == "unlocked" \
		and bool(axe_item.get("is_variant", false)) and axe_badge != null \
		and axe_badge.text == ArtworkGalleryView.VARIANT_BADGE_TEXT \
		and axe_badge.text == "彩蛋差分" and axe_badge.is_visible_in_tree() \
		and axe_badge.get_theme_color("font_color").is_equal_approx(ArtworkGalleryView.VARIANT_BADGE_COLOR) \
		and axe_badge.get_theme_color("font_color").is_equal_approx(Color("ffd76a")) \
		and axe_btn != null and not axe_btn.disabled,
		"D06 已解锁差分格：金色「彩蛋差分」角标、可点击")
	view.select_category(ArtworkCardRegistry.CATEGORY_FILM_TV)
	_check(view.get_grid_item_count() == Baseline.count("film_tv") + 1 \
		and view.get_progress_text() == ("已解锁 0 / %d（含隐藏彩蛋 +1）" % Baseline.count("film_tv")) \
		and not view.get_grid_item(SHINE_AXE).is_empty() and view.get_grid_item(SON_ALT).is_empty(),
		"D07 影视漫画分类：解锁差分后 25 格、进度「已解锁 0 / 24（含隐藏彩蛋 +1）」")
	view.select_category(ArtworkCardRegistry.CATEGORY_CLASSICAL)
	_check(view.get_grid_item_count() == Baseline.count("classical_art") and view.get_progress_text() == ("已解锁 0 / %d" % Baseline.count("classical_art")) \
		and view.get_grid_item(SON_ALT).is_empty(),
		"D07 艺术名作分类不受其他组差分影响：仍 50 格、进度「已解锁 0 / 50」")
	# 解锁第二张差分 + 两张基础卡，验证基础/差分计数分离
	store.unlock(String(SON_ALT))
	store.unlock(String(SON_BASE))
	store.unlock("art_the_milkmaid")
	await get_tree().process_frame
	view.select_category(ArtworkGalleryView.CATEGORY_ALL)
	_check(view.get_grid_item_count() == Baseline.count("base_artworks") + 2 and view.get_unlocked_count() == 2 \
		and view.get_hidden_unlocked_count() == 2 \
		and view.get_progress_text() == ("已解锁 2 / %d（含隐藏彩蛋 +2）" % Baseline.count("base_artworks")),
		"D08 解锁 2 基础 + 2 差分：「全部」132 格、进度「已解锁 2 / 130（含隐藏彩蛋 +2）」")
	view.select_category(ArtworkCardRegistry.CATEGORY_CLASSICAL)
	_check(view.get_unlocked_count() == 2 and view.get_hidden_unlocked_count() == 1 \
		and view.get_grid_item_count() == Baseline.count("classical_art") + 1 \
		and view.get_progress_text() == ("已解锁 2 / %d（含隐藏彩蛋 +1）" % Baseline.count("classical_art")),
		"D08 艺术名作分类：51 格、进度「已解锁 2 / 50（含隐藏彩蛋 +1）」")
	# 点击差分格进入详情
	view.select_category(ArtworkGalleryView.CATEGORY_ALL)
	await get_tree().process_frame
	var axe_btn2: Button = view.get_grid_item(SHINE_AXE).get("button", null) as Button
	if axe_btn2 != null:
		axe_btn2.pressed.emit()
	_check(view.get_stage() == ArtworkGalleryView.Stage.DETAIL \
		and view.get_detail_artwork_id() == SHINE_AXE \
		and view.get_detail_view().get_title_text() == str(reg.get_card(SHINE_AXE).get("title", "")),
		"D09 点击已解锁隐藏差分格可进入详情鉴赏")
	view.reset_to_list()
	await get_tree().process_frame
	await get_tree().process_frame
	# 1280×720 下 48 格布局：横向无越界、卡片不重叠、纵向可滚动
	var grid: GridContainer = view.get("_grid") as GridContainer
	var scroll: ScrollContainer = view.get("_grid_scroll") as ScrollContainer
	var grid_children: Array[Control] = []
	if grid != null:
		for child: Node in grid.get_children():
			if child is Control and not child.is_queued_for_deletion():
				grid_children.append(child as Control)
	var view_size: Vector2 = view.size
	var layout_ok: bool = grid_children.size() == Baseline.count("base_artworks") + 2 and view_size.x >= 1279.0 and view_size.y >= 719.0
	for i: int in range(grid_children.size()):
		var rect_i: Rect2 = grid_children[i].get_global_rect()
		if rect_i.size.x <= 0.0 or rect_i.size.y <= 0.0 \
			or rect_i.position.x < -1.0 or rect_i.position.x + rect_i.size.x > 1281.0:
			layout_ok = false
		for j: int in range(i + 1, grid_children.size()):
			var rect_j: Rect2 = grid_children[j].get_global_rect()
			if rect_i.intersects(rect_j) and rect_i.intersection(rect_j).get_area() > 1.0:
				layout_ok = false
	_check(layout_ok, "D10 1280×720 下全图鉴网格横向无越界、卡片互不重叠")
	var scroll_ok: bool = scroll != null and grid != null \
		and grid.size.x <= scroll.size.x + 1.0 \
		and grid.size.y > scroll.size.y \
		and scroll.get_v_scroll_bar().max_value > scroll.size.y
	_check(scroll_ok, "D11 全图鉴网格纵向可滚动（内容高度大于视口且滚动条生效）")
	root.queue_free()
	await get_tree().process_frame


# ———————————————————————— E. 隐藏原作结构化折叠区 ————————————————————————

func _test_origin_section() -> void:
	print("[Baton8 E 隐藏原作结构化折叠区]")
	var reg: ArtworkCardRegistry = _new_registry_fixture()
	var card: Dictionary = reg.get_card(&"art_the_milkmaid")
	var detail: ArtworkDetailView = ArtworkDetailView.new()
	detail.size = Vector2(640, 640)
	add_child(detail)
	detail.show_card(card)
	_check(not detail.is_origin_expanded() \
		and detail.get_origin_button_text() == ArtworkDetailView.ORIGIN_COLLAPSED_TEXT \
		and not detail.origin_label.visible and detail.get_visible_origin_text() == "",
		"E01 详情页「查看原作与致敬」默认折叠、不展示原文")
	detail.origin_button.pressed.emit()
	var expanded: String = detail.get_visible_origin_text()
	_check(detail.is_origin_expanded() and detail.origin_label.visible \
		and detail.get_origin_button_text() == ArtworkDetailView.ORIGIN_EXPANDED_TEXT \
		and expanded.contains("原作：%s" % str(card.get("origin_title", ""))) \
		and expanded.contains("创作者：%s" % str(card.get("origin_creator", ""))) \
		and expanded.contains("年代：%s" % str(card.get("origin_year", ""))) \
		and expanded.contains("国别：%s" % str(card.get("origin_country", ""))) \
		and expanded.contains("简介：%s" % str(card.get("origin_note", ""))) \
		and expanded == ArtworkDetailView.format_origin_text(card),
		"E02 展开后完整展示结构化 origin_title / origin_creator / origin_year / origin_country / origin_note")
	var all_ok: bool = true
	for cid: StringName in reg.get_all_ids():
		var c: Dictionary = reg.get_card(cid)
		var txt: String = ArtworkDetailView.format_origin_text(c)
		for key: String in ["origin_title", "origin_creator", "origin_year", "origin_country", "origin_note"]:
			if not txt.contains(str(c.get(key, ""))):
				all_ok = false
	_check(all_ok, "E03 48 张卡结构化原作文本均完整包含五项字段")
	var legacy_card: Dictionary = card.duplicate(true)
	for key2: String in ["origin_title", "origin_creator", "origin_year", "origin_country"]:
		legacy_card.erase(key2)
	detail.show_card(legacy_card)
	_check(not detail.is_origin_expanded() \
		and detail.get_origin_button_text() == ArtworkDetailView.ORIGIN_COLLAPSED_TEXT,
		"E04 切换作品后折叠区复位为折叠态")
	detail.origin_button.pressed.emit()
	_check(detail.get_visible_origin_text() == str(card.get("origin_note", "")) \
		and ArtworkDetailView.format_origin_text(legacy_card) == str(card.get("origin_note", "")),
		"E05 旧假卡缺结构化字段时平滑回退仅显示 origin_note")
	detail.queue_free()


# ———————————————————————— F. 第 6 棒 11 条新通道挂框/卸框实机验真 ————————————————————————

func _test_channels_mount_unmount() -> void:
	print("[Baton8 F 第 6 棒 11 条新通道挂框/卸框实机验真]")
	var gallery_path: String = _tmp_path("gallery_baton8_channels.json")
	var game: Node = _spawn_game(8128, gallery_path)
	var grid: GridModel = game.get("_grid") as GridModel
	var ctl: BuildController = game.get("_controller") as BuildController
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var hazards: HazardManager = game.get("_hazards") as HazardManager
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	var weather: WeatherSystem = game.get("_weather") as WeatherSystem
	econ.add_scrap(200, ScrapEconomy.REASON_EVENT)
	_expand_frame_zone(game)
	var frame_cell: Vector2i = _find_place_cell(game, FRAME_ID)
	var frame_id: int = _place_frame(game, frame_cell)
	ctl.set_mode(BuildController.BuildMode.NONE)
	_check(frame_id != GridModel.NO_OCCUPANT, "F00 前置：实建 1 座 2×1 装饰框")
	_grant_artworks(game, [
		&"art_the_kiss", &"art_persistence_of_memory", &"art_the_night_watch",
		&"art_the_birth_of_venus", &"art_sharknado", &"art_battlefield_1",
		&"art_sekiro_shadows_die_twice", &"art_the_son_of_man", &"art_yes_minister",
		&"art_yakuza_0", &"art_girl_before_a_mirror",
	])
	var scenarios: Array = [
		{"card": &"art_the_kiss", "checks": [
			[&"hull_damage_taken_mult", 1.0, 0.88],
			[&"power_trip_threshold_pct", 0.0, 6.0],
		]},
		{"card": &"art_persistence_of_memory", "checks": [
			[&"power_trip_delay_seconds", 0.0, 3.0],
			[&"power_surge_trip_chance", 0.0, -0.15],
		]},
		{"card": &"art_the_night_watch", "checks": [
			[&"power_auto_reset_per_day", 0.0, 1.0],
			[&"crew.reset_seconds", 1.0, 0.90],
		]},
		{"card": &"art_the_birth_of_venus", "checks": [
			[&"weather_thunderstorm_weight_mult", 1.0, 0.75],
			[&"leak_inflow_rate", 1.0, 0.86],
		]},
		{"card": &"art_sharknado", "checks": [
			[&"weather_thunderstorm_weight_mult", 1.0, 1.25],
			[&"scrap_gain_mult", 1.0, 1.25],
		]},
		{"card": &"art_battlefield_1", "checks": [
			[&"hull_daily_first_damage_mult", 1.0, 0.5],
			[&"hull_damage_taken_mult", 1.0, 0.90],
			[&"crew.move_speed", 1.0, 0.94],
		]},
		{"card": &"art_sekiro_shadows_die_twice", "checks": [
			[&"hull_damage_evade_chance", 0.0, 0.14],
			[&"hull_damage_evade_scrap_bonus", 0.0, 4.0],
		]},
		{"card": &"art_the_son_of_man", "checks": [
			[&"hull_damage_evade_chance", 0.0, 0.10],
			[&"hull_damage_evade_scrap_bonus", 0.0, 3.0],
		]},
		{"card": &"art_yes_minister", "checks": [
			[&"scrap_cost_mult", 1.0, 0.86],
			[&"scrap_daily_bonus", 0.0, 3.0],
		]},
		{"card": &"art_yakuza_0", "checks": [
			[&"scrap_daily_bonus", 0.0, 6.0],
			[&"scrap_gain_mult", 1.0, 1.10],
		]},
		{"card": &"art_girl_before_a_mirror", "checks": [
			[&"scrap_cost_mult", 1.0, 0.92],
			[&"scrap_gain_mult", 1.0, 1.10],
		]},
	]
	var covered_keys: Dictionary = {}
	var mount_ok: bool = true
	var unmount_ok: bool = true
	for scenario_var: Variant in scenarios:
		var scenario: Dictionary = scenario_var as Dictionary
		var cid: StringName = scenario["card"] as StringName
		var checks: Array = scenario["checks"] as Array
		var mount_res: Dictionary = art.try_mount(frame_id, cid)
		if not bool(mount_res.get("ok", false)):
			mount_ok = false
			printerr("  mount failed: ", String(cid))
			continue
		for chk_var: Variant in checks:
			var chk: Array = chk_var as Array
			var key: StringName = chk[0] as StringName
			var base_v: float = float(chk[1])
			var want: float = float(chk[2])
			covered_keys[key] = true
			var actual: float = flood.get_stat(key, base_v)
			if not is_equal_approx(actual, want):
				mount_ok = false
				printerr("  mount mismatch %s %s: got %f want %f" % [String(cid), String(key), actual, want])
		var unmount_res: Dictionary = art.try_unmount(frame_id)
		if not bool(unmount_res.get("ok", false)):
			unmount_ok = false
		for chk_var2: Variant in checks:
			var chk2: Array = chk_var2 as Array
			var key2: StringName = chk2[0] as StringName
			var base_v2: float = float(chk2[1])
			var after: float = flood.get_stat(key2, base_v2)
			if not is_equal_approx(after, base_v2):
				unmount_ok = false
				printerr("  unmount residue %s %s: got %f base %f" % [String(cid), String(key2), after, base_v2])
	_check(mount_ok and unmount_ok, "F01 11 张抽检名作挂框即生效、卸框即干净归零")
	var required_keys: Array[StringName] = [
		&"power_trip_delay_seconds", &"power_auto_reset_per_day", &"power_surge_trip_chance",
		&"weather_thunderstorm_weight_mult", &"hull_damage_taken_mult", &"hull_daily_first_damage_mult",
		&"hull_damage_evade_chance", &"hull_damage_evade_scrap_bonus",
		&"scrap_gain_mult", &"scrap_cost_mult", &"scrap_daily_bonus",
	]
	var all_covered: bool = true
	for rk: StringName in required_keys:
		if not covered_keys.has(rk):
			all_covered = false
			printerr("  missing channel coverage: ", String(rk))
	_check(all_covered and required_keys.size() == 11 and covered_keys.size() >= 11,
		"F02 11 条新开放第 6 棒通道全部被实机挂载验证覆盖")
	# F03 HazardManager 共享栈实机消费 + priority 透传
	_check(not hazards.is_daily_first_damage_used(), "F03 前置：每日首次受击保护尚未消耗")
	_check(bool(art.try_mount(frame_id, &"art_battlefield_1").get("ok", false)), "F03 挂入《機械巨獸》")
	flood.set_stat_modifier(&"priority_probe", &"hull_daily_first_damage_mult", ModifierStack.Op.OVERRIDE, 0.25, -1.0, 50)
	var prio_ok: bool = is_equal_approx(flood.get_stat(&"hull_daily_first_damage_mult", 1.0), 0.5)
	flood.remove_stat_modifiers_by_source(&"priority_probe")
	var hull_res: Dictionary = hazards.modify_hull(-10, &"battlefield_probe")
	_check(prio_ok and is_equal_approx(hazards.shared_eval(1.0, &"hull_daily_first_damage_mult"), 0.5) \
		and int(hull_res.get("actual_damage", -1)) == 5 and bool(hull_res.get("first_shield_used", false)) \
		and hazards.is_daily_first_damage_used(),
		"F03 hull_daily_first_damage_mult OVERRIDE 0.5 实机生效：每日首次船伤 -10 → 实扣 5，priority 100 透传胜过 50")
	var unmount_bf: Dictionary = art.try_unmount(frame_id)
	_check(bool(unmount_bf.get("ok", false)) \
		and is_equal_approx(hazards.shared_eval(1.0, &"hull_daily_first_damage_mult"), 1.0) \
		and is_equal_approx(flood.get_stat(&"hull_daily_first_damage_mult", 1.0), 1.0) \
		and is_equal_approx(flood.get_stat(&"hull_damage_taken_mult", 1.0), 1.0),
		"F03 卸框后 hull_daily_first_damage_mult / hull_damage_taken_mult 干净归零")
	# F04 HazardManager 闪避通道 + ScrapEconomy 经济通道实机消费
	_check(bool(art.try_mount(frame_id, &"art_sekiro_shadows_die_twice").get("ok", false)), "F04 挂入《只梦·人灵两半》")
	_check(is_equal_approx(hazards.get_evade_chance(), 0.14) \
		and is_equal_approx(hazards.shared_eval(0.0, &"hull_damage_evade_scrap_bonus"), 4.0),
		"F04 闪避通道实机生效：evade_chance 0.14 / 反捞废料 +4")
	art.try_unmount(frame_id)
	_check(is_equal_approx(hazards.get_evade_chance(), 0.0) \
		and is_equal_approx(hazards.shared_eval(0.0, &"hull_damage_evade_scrap_bonus"), 0.0),
		"F04 卸框后闪避通道归零")
	_check(bool(art.try_mount(frame_id, &"art_yakuza_0").get("ok", false)), "F04 挂入《如凤0·宗教的场所》")
	var scrap_before_mount: int = econ.get_scrap()
	econ.add_scrap(10, ScrapEconomy.REASON_EVENT)
	var gained_mount: int = econ.get_scrap() - scrap_before_mount
	art.try_unmount(frame_id)
	var scrap_before_plain: int = econ.get_scrap()
	econ.add_scrap(10, ScrapEconomy.REASON_EVENT)
	var gained_plain: int = econ.get_scrap() - scrap_before_plain
	_check(gained_mount == 11 and gained_plain == 10 \
		and is_equal_approx(econ.shared_eval(0.0, &"scrap_daily_bonus"), 0.0) \
		and is_equal_approx(econ.shared_eval(1.0, &"scrap_gain_mult"), 1.0),
		"F04 废料获取倍率实机生效：+10 → 实得 11（+10%），卸框后恢复 +10")
	_check(bool(art.try_mount(frame_id, &"art_yes_minister").get("ok", false)), "F04 挂入《是，贤者》")
	var quote_mounted: int = econ.quote_build_cost(10)
	art.try_unmount(frame_id)
	_check(quote_mounted == 9 and econ.quote_build_cost(10) == 10,
		"F04 建造废料消耗倍率实机生效：报价 10 → 9（-14%），卸框后恢复 10")
	# F05 WeatherSystem 共用共享栈 + 雷暴权重通道绑定
	_check(weather != null and weather.get("_flood") == flood \
		and FileAccess.get_file_as_string("res://data/weather_cards.json").contains("weather_thunderstorm_weight_mult"),
		"F05 WeatherSystem 共用 FloodSystem 共享栈且雷暴卡带 weight_stat_key 绑定雷暴权重通道")
	_free_game(game)


# ———————————————————————— G. 48 张卡中文 Buff 文案零裸英文 stat_key ————————————————————————

func _test_buff_text_no_raw_keys() -> void:
	print("[Baton8 G 48 张卡中文 Buff 文案零裸英文 stat_key]")
	var reg: ArtworkCardRegistry = _new_registry_fixture()
	var allowed_keys: Array = ArtworkCardRegistry.ALLOWED_TARGET_STATS["flood"] as Array
	var raw_leak: bool = false
	var missing_label: bool = false
	var seen_keys: Dictionary = {}
	for cid: StringName in reg.get_all_ids():
		var card: Dictionary = reg.get_card(cid)
		for mod_var: Variant in card.get("modifiers", []) as Array:
			var mod: Dictionary = mod_var as Dictionary
			var target: String = str(mod.get("target", ""))
			var stat_key: String = str(mod.get("stat_key", ""))
			var full_key: String = "%s.%s" % [target, stat_key]
			seen_keys[full_key] = true
			var text: String = ArtworkDetailView.describe_modifier_text(mod)
			if text == "" or text.contains(stat_key) or text.contains(full_key) \
				or text.contains("flood.") or text.contains("captain."):
				raw_leak = true
				printerr("  raw leak: %s -> %s" % [String(cid), text])
			if not ArtworkDetailView.STAT_LABELS.has(full_key):
				missing_label = true
				printerr("  missing label: %s" % full_key)
			var label: String = str(ArtworkDetailView.STAT_LABELS.get(full_key, ""))
			for i: int in range(label.length()):
				var code: int = label.unicode_at(i)
				if (code >= 65 and code <= 90) or (code >= 97 and code <= 122):
					raw_leak = true
	_check(not raw_leak and not missing_label, "G01 48 张卡全部词条格式化后 0 裸英文 stat_key、中文标签零英文")
	var required_full_keys: Array = []
	for k: Variant in allowed_keys:
		required_full_keys.append("flood.%s" % str(k))
	required_full_keys.append("captain.captain_scale_mult")
	var all_covered: bool = true
	for rk: Variant in required_full_keys:
		if not seen_keys.has(str(rk)) or not ArtworkDetailView.STAT_LABELS.has(str(rk)):
			all_covered = false
	_check(required_full_keys.size() == 20 and all_covered,
		"G02 全部 20 个开放 stat_key 均有中文标签并被 48 张卡覆盖")
	var text_checks: Array = [
		[{"target": "flood", "stat_key": "power_trip_delay_seconds", "op": "ADD", "value": 3.0}, "跳闸延时缓冲 +3s"],
		[{"target": "flood", "stat_key": "power_auto_reset_per_day", "op": "ADD", "value": 1}, "每日自动复电 +1 次"],
		[{"target": "flood", "stat_key": "power_surge_trip_chance", "op": "ADD", "value": -0.12}, "雷暴跳闸率 -12%"],
		[{"target": "flood", "stat_key": "weather_thunderstorm_weight_mult", "op": "MULT", "value": -0.25}, "雷暴天气权重 -25%"],
		[{"target": "flood", "stat_key": "hull_damage_taken_mult", "op": "MULT", "value": -0.12}, "船体耐久损耗 -12%"],
		[{"target": "flood", "stat_key": "hull_daily_first_damage_mult", "op": "OVERRIDE", "value": 0.5, "priority": 100}, "每日首次船伤减半"],
		[{"target": "flood", "stat_key": "hull_daily_first_damage_mult", "op": "OVERRIDE", "value": 0.0, "priority": 100}, "每日首次船伤免损"],
		[{"target": "flood", "stat_key": "hull_damage_evade_chance", "op": "ADD", "value": 0.10}, "闪避船体损伤 +10%"],
		[{"target": "flood", "stat_key": "hull_damage_evade_scrap_bonus", "op": "ADD", "value": 3}, "闪避成功反捞 +3 废料"],
		[{"target": "flood", "stat_key": "scrap_gain_mult", "op": "MULT", "value": 0.18}, "废料获取 +18%"],
		[{"target": "flood", "stat_key": "scrap_cost_mult", "op": "MULT", "value": -0.10}, "建造废料消耗 -10%"],
		[{"target": "flood", "stat_key": "scrap_daily_bonus", "op": "ADD", "value": 6}, "日结算额外回收 +6 废料"],
		[{"target": "flood", "stat_key": "dawn_drain_ratio", "op": "MULT", "value": 0.10}, "黎明排水比 +10%"],
	]
	var texts_ok: bool = true
	for tc_var: Variant in text_checks:
		var tc: Array = tc_var as Array
		var got: String = ArtworkDetailView.describe_modifier_text(tc[0] as Dictionary)
		if got != str(tc[1]):
			texts_ok = false
			printerr("  buff text mismatch: got '%s' want '%s'" % [got, str(tc[1])])
	_check(texts_ok, "G03 13 条指定新通道中文文案格式逐字一致（含 OVERRIDE 0.5 减半 / 0.0 免损）")
