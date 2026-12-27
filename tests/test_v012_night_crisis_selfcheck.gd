extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## v0.1.2「夜色归舱，危机出景」无头自检：
## A. 羁绊静态可达性（27 组）+ tag_youkai_mountain 档位清理；
## B. 建造可达性结构化预览 + 图形预警（OK 斜纹/! 角标、NO_SCRAP 保底色、unreachable 虚线数据）；
## C. 夜间分层融色 night_mix 状态机（白昼 0 / 通电夜各档准确 / 跳闸夜 0 / 复电恢复 / 排除名单 / keel_pillar contrast=0.88）；
## D. 分舱泵效正负光环（琪露诺进化前 -25% 暗青+琥珀橙、进化后 +5% 青色+浅金、离舱隐藏、荷取原表现无回归、多来源按净值）。

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const HullReach := preload("res://core/hull_reachability.gd")
const NightMix := preload("res://core/night_mix.gd")
const CompanionActorScript := preload("res://entities/crew/companion_actor.gd")

var _passed: int = 0
var _failed: int = 0
var _fails: Array[String] = []
var _serial: int = 0
var _tmp_paths: Array[String] = []
var _synthetic_next_id: int = 91000


func _ready() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		_fails.append(label)
		push_error("FAIL: " + label)


func _spawn_game(seed_value: int) -> Node:
	var game := SANDBOX.instantiate()
	var base: String = OS.get_temp_dir().path_join("touhouark_v012_%d_%d" % [OS.get_process_id(), _serial])
	_serial += 1
	_tmp_paths.append(base + ".json")
	_tmp_paths.append(base + "_gallery.json")
	game.formal_save_path = base + ".json"
	game.artwork_gallery_path = base + "_gallery.json"
	game.launch_seed = seed_value
	add_child(game)
	return game


func _cleanup_tmp() -> void:
	for path: String in _tmp_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _add_scrap(game: Node, amount: int) -> void:
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	if econ == null:
		return
	if econ.get_scrap() < amount:
		econ.add_scrap(amount - econ.get_scrap(), ScrapEconomy.REASON_EVENT)


func _expand_bottom(game: Node) -> void:
	var ctl: BuildController = game.get("_controller") as BuildController
	_add_scrap(game, 3000)
	for col: int in [3, 2, 8, 9]:
		ctl._try_expand_deck(Vector2i(col, 8))


func _run() -> void:
	_test_a_synergy_static_reachability()
	_test_b_reachability_preview_graphics()
	_test_c_night_mix_state_machine()
	_test_d_pump_efficiency_aura()
	_cleanup_tmp()
	print("")
	print("V012 SELFCHECK RESULT: %d passed, %d failed" % [_passed, _failed])
	for f: String in _fails:
		print("  - " + f)
	get_tree().quit(0 if _failed == 0 else 1)


# ============================================================
# A. 羁绊静态可达性自检（全部 27 组）
# ============================================================

func _test_a_synergy_static_reachability() -> void:
	print("[A] synergy static reachability")
	var syn_res: Dictionary = CardLoader.load_card_entries("res://data/synergies")
	var crew_res: Dictionary = CardLoader.load_card_entries("res://data/crew")
	var syn_cards: Array = syn_res.get("cards", []) as Array
	var crew_cards: Array = crew_res.get("cards", []) as Array
	_check((syn_res.get("errors", []) as Array).is_empty(), "A: 羁绊 JSON 加载零错误")
	_check((crew_res.get("errors", []) as Array).is_empty(), "A: 角色卡 JSON 加载零错误")
	_check(syn_cards.size() == Baseline.count("synergies"), "A: 羁绊总数 == 47（实际 %d）" % syn_cards.size())
	var crew_by_id: Dictionary = {}
	var tag_members: Dictionary = {}
	for card_var: Variant in crew_cards:
		var card: Dictionary = card_var as Dictionary
		var cid: String = str(card.get("id", ""))
		if cid == "":
			continue
		crew_by_id[cid] = card
		var tags: Array = card.get("tags", []) if card.get("tags", []) is Array else []
		for tag_var: Variant in tags:
			var tag: String = str(tag_var)
			if not tag_members.has(tag):
				tag_members[tag] = {}
			(tag_members[tag] as Dictionary)[cid] = true
	var tag_checked: int = 0
	var pair_checked: int = 0
	for syn_var: Variant in syn_cards:
		var syn: Dictionary = syn_var as Dictionary
		var syn_id: String = str(syn.get("id", ""))
		var match_type: String = str(syn.get("match_type", ""))
		var tiers: Array = syn.get("tiers", []) as Array
		var previous: int = 0
		var members: Array = []
		var member_count: int = 0
		if match_type == "tag":
			tag_checked += 1
			var tag: String = str(syn.get("tag", ""))
			var member_map: Dictionary = tag_members.get(tag, {}) as Dictionary
			members = member_map.keys()
			members.sort()
			member_count = members.size()
		elif match_type == "crew_pair":
			pair_checked += 1
			var required: Array = syn.get("required_crew_ids", []) as Array
			for rid_var: Variant in required:
				var rid: String = str(rid_var)
				if not crew_by_id.has(rid):
					_check(false, "A: 羁绊[%s] 引用不存在角色 ID=%s（成员列表=%s）" % [syn_id, rid, str(required)])
				else:
					_check(true, "A: 羁绊[%s] 引用角色 %s 存在" % [syn_id, rid])
				members.append(rid)
			member_count = required.size()
		for tier_var: Variant in tiers:
			var tier: Dictionary = tier_var as Dictionary
			var need: int = int(tier.get("count", 0))
			_check(need > previous, "A: 羁绊[%s] 档位 count 严格递增 prev=%d now=%d 成员列表=%s" % [syn_id, previous, need, str(members)])
			previous = need
			if match_type == "tag":
				_check(need <= member_count, "A: 羁绊[%s] 需求人数=%d 实际人数=%d 成员列表=%s" % [syn_id, need, member_count, str(members)])
	_check(tag_checked + pair_checked == Baseline.count("synergies"), "A: 47 组羁绊全部覆盖（tag=%d pair=%d）" % [tag_checked, pair_checked])
	var yk: Dictionary = {}
	for syn_var: Variant in syn_cards:
		var syn: Dictionary = syn_var as Dictionary
		if str(syn.get("id", "")) == "tag_youkai_mountain":
			yk = syn
	var yk_tiers: Array = yk.get("tiers", []) as Array
	_check(not yk.is_empty() and yk_tiers.size() == 1 and int((yk_tiers[0] as Dictionary).get("count", 0)) == 2,
		"A: tag_youkai_mountain 仅保留 count=2 档（−4%）且无不可达 count=3 档")
	if yk_tiers.size() == 1:
		var mods: Array = (yk_tiers[0] as Dictionary).get("modifiers", []) as Array
		_check(mods.size() == 1 and is_equal_approx(float((mods[0] as Dictionary).get("value", 0.0)), -0.04),
			"A: tag_youkai_mountain count=2 档 inflow MULT -0.04 完整保留")


# ============================================================
# B. 建造可达性图形预警
# ============================================================

func _test_b_reachability_preview_graphics() -> void:
	print("[B] reachability preview graphics")
	var game: Node = _spawn_game(5301)
	_expand_bottom(game)
	var ctl: BuildController = game.get("_controller") as BuildController
	var view: GridView = game.get("_view") as GridView
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var grid: GridModel = game.get("_grid") as GridModel
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	ctl.set_phase(GameCycle.Phase.DAY)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"bulkhead_2x2")
	var target := Vector2i(3, 8)
	var state: Dictionary = ctl.get_preview_state(target)
	_check(int(state.get("state", -1)) == BuildController.PreviewState.OK, "B: bulkhead_2x2 可放置（OK）")
	var warning: String = str(state.get("access_warning", ""))
	var blocking: Array = state.get("access_blocking_cells", []) as Array
	var unreachable: Array = state.get("access_unreachable_cells", []) as Array
	_check(warning.contains("封闭") and warning.contains("警告"), "B: 结构化预览返回封路警告文案: " + warning)
	_check(not blocking.is_empty(), "B: blocking_cells 非空（关键阻断占格）")
	_check(not unreachable.is_empty(), "B: unreachable_cells 非空（%d 格）" % unreachable.size())
	# 直接验证 HullReach 单次计算：与旧文字入口同源一致。
	var blocked_dict: Dictionary = {}
	for cell_var: Variant in blocking:
		blocked_dict[cell_var as Vector2i] = true
	for y: int in range(target.y, target.y + 2):
		for x: int in range(target.x, target.x + 2):
			blocked_dict[Vector2i(x, y)] = true
	var info: Dictionary = HullReach.get_blocking_access_preview(grid, ops, blocked_dict)
	_check(String(info.get("warning", "")) == String(HullReach.get_blocking_access_warning(grid, ops, blocked_dict)),
		"B: 新结构化入口与旧文字入口 warning 完全一致")
	_check((info.get("unreachable_cells", []) as Array).size() == unreachable.size(),
		"B: BuildController 透传的 unreachable_cells 与 HullReach 单次计算结果一致")
	# 预览图形：合法底色 + 斜纹 + ! 角标 + 受影响格数据。
	ctl._update_preview_at_cell(target)
	_check(view.get_preview_state() == GridView.PREVIEW_STATE_OK, "B: 预览状态保持 OK")
	_check(view.get_preview_color() == GridView.PREVIEW_OK, "B: 合法预览仍用原绿色底色")
	_check(view.get_preview_warning_mode() == "blocking", "B: 预览预警模式 == blocking")
	_check(view.has_preview_warning_stripes() and view.has_preview_warning_badge(),
		"B: 可放但会封路 → 叠加琥珀黄斜纹 + ! 角标")
	_check(view.get_preview_unreachable_cells().size() == unreachable.size(),
		"B: 预览层收到同样的将失去可达性格子集合")
	var stripe: Color = GridView.PREVIEW_WARN_STRIPE
	var bad: Color = GridView.PREVIEW_BAD
	_check(stripe != bad and stripe.r > 0.9 and stripe.g > 0.6 and not (stripe.g < 0.4),
		"B: 封路预警为琥珀黄而非红色（红色仅保留给非法放置）")
	# NO_SCRAP + 封路：保持 NO_SCRAP 主底色，仅附加受影响格轮廓，不误导为可放。
	var scrap_now: int = econ.get_scrap()
	if scrap_now > 0:
		econ.spend_scrap(scrap_now, ScrapEconomy.REASON_EVENT)
	var poor_state: Dictionary = ctl.get_preview_state(target)
	_check(int(poor_state.get("state", -1)) == BuildController.PreviewState.NO_SCRAP, "B: 缺废料时状态为 NO_SCRAP")
	_check(str(poor_state.get("access_warning", "")).contains("封闭") \
		and not (poor_state.get("access_unreachable_cells", []) as Array).is_empty(),
		"B: NO_SCRAP 状态下仍透传封路警告与受影响格")
	ctl._update_preview_at_cell(target)
	_check(view.get_preview_color() == GridView.PREVIEW_NO_SCRAP, "B: NO_SCRAP+封路 保持 NO_SCRAP 纯平琥珀主底色")
	_check(view.get_preview_warning_mode() == "no_scrap_blocking", "B: NO_SCRAP+封路 预警模式 == no_scrap_blocking")
	_check(not view.has_preview_warning_stripes() and not view.has_preview_warning_badge(),
		"B: NO_SCRAP+封路 不叠加可放斜纹/! 角标（不误导为可放）")
	_check(view.get_preview_unreachable_cells().size() > 0, "B: NO_SCRAP+封路 仍带受影响格轮廓数据")
	# warning 但 unreachable_cells 为空：至少在预览占格上画斜纹 + ! 角标。
	view.set_preview(Vector2i(3, 8), Vector2i(2, 2), GridView.PREVIEW_STATE_OK, true, [Vector2i(3, 8)], [])
	_check(view.get_preview_warning_mode() == "blocking" and view.has_preview_warning_stripes() and view.has_preview_warning_badge(),
		"B: warning 但 unreachable 为空时仍画斜纹 + ! 角标")
	_check(view.get_preview_unreachable_cells().is_empty(), "B: unreachable 为空时集合为空（回退标注阻断占格）")
	view.hide_preview()
	_check(not view.is_preview_access_warning_active() and view.get_preview_warning_mode() == "none",
		"B: hide_preview 清理图形预警状态")
	game.free()


# ============================================================
# C. 夜间分层融色 night_mix 状态机
# ============================================================

func _add_synthetic_visual(game: Node, block_id: StringName, origin: Vector2i, size: Vector2i) -> BlockVisual:
	var ctl: BuildController = game.get("_controller") as BuildController
	var view: GridView = game.get("_view") as GridView
	var def: BlockDefinition = ctl.definition_for(block_id)
	if def == null:
		return null
	_synthetic_next_id += 1
	var occ := GridModel.Occupant.new()
	occ.id = _synthetic_next_id
	occ.block_type = block_id
	occ.origin = origin
	occ.size = size
	occ.row_step = 1
	occ.slot_layer = def.slot_layer
	occ.passable = def.passable
	occ.traits = def.traits.duplicate()
	if not view.add_block_visual(occ, def):
		return null
	return view.get_block_visual_for_occupant(_synthetic_next_id)


func _collect_all_night_mix_visuals(view: GridView) -> Array[float]:
	var vals: Array[float] = []
	for key: Variant in (view.get("_visuals") as Dictionary).keys():
		var v: BlockVisual = (view.get("_visuals") as Dictionary)[key] as BlockVisual
		if v != null and is_instance_valid(v):
			vals.append(v.get_applied_night_mix())
	return vals


func _test_c_night_mix_state_machine() -> void:
	print("[C] night_mix state machine")
	var game: Node = _spawn_game(5302)
	var view: GridView = game.get("_view") as GridView
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	ops.flush_layout = null
	_expand_bottom(game)
	var ctl: BuildController = game.get("_controller") as BuildController
	for x: int in range(3, 9):
		ctl._try_build_upper_deck(Vector2i(x, 5))
	ctl._try_build_ladder(Vector2i(5, 7))
	# 集中映射表档位数值断言。
	_check(is_equal_approx(NightMix.LEVEL_STRUCTURE, 0.15), "C: 结构/木质底板档位 = 0.15")
	_check(is_equal_approx(NightMix.LEVEL_FURNITURE, 0.10), "C: 普通静态家具档位 = 0.10")
	_check(is_equal_approx(NightMix.LEVEL_ARTWORK, 0.20), "C: 收藏画档位 = 0.20")
	_check(is_equal_approx(NightMix.LEVEL_HIGHLIGHT_BIG, 0.22), "C: 高亮大件档位 = 0.22")
	_check(is_equal_approx(NightMix.LEVEL_DEVICE_OR_LADDER, 0.04), "C: 梯子/设备本体档位 = 0.04")
	_check(is_equal_approx(NightMix.level_for_cell_art_key("ladder_mid"), 0.04), "C: 梯子贴图键 -> 0.04")
	_check(is_equal_approx(NightMix.level_for_cell_art_key("deck_floor"), 0.15), "C: 舱内木质底板贴图键 -> 0.15")
	_check(is_equal_approx(NightMix.level_for_meta({"portal": true}), 0.0), "C: 传送门（portal_link）绝对排除 = 0.0")
	_check(is_equal_approx(NightMix.level_for_meta({"traits": ["art_frame"]}), 0.20), "C: 收藏画（art_frame 词条）映射 = 0.20")
	_check(is_equal_approx(NightMix.level_for_meta({"span_decks": true}), 0.22), "C: 跨层大件（span_decks）映射 = 0.22")
	_check(is_equal_approx(NightMix.level_for_meta({"traits": ["main_breaker"], "is_power_source": true}), 0.04), "C: 配电箱元数据映射 = 0.04")
	_check(is_equal_approx(NightMix.level_for_meta({"interlock": "ship"}), 0.04), "C: 联锁盘元数据映射 = 0.04")
	_check(is_equal_approx(NightMix.level_for_meta({"structure_back": true}), 0.15), "C: 背景结构元数据映射 = 0.15")
	# 放置各类代表视觉（合成占格，仅渲染验证）。
	var vis_furniture: BlockVisual = _add_synthetic_visual(game, &"reimu_yinyang_altar_1x1", Vector2i(1, 8), Vector2i(1, 1))
	var vis_furniture2: BlockVisual = _add_synthetic_visual(game, &"youmu_sword_rack_1x1", Vector2i(2, 8), Vector2i(1, 1))
	var vis_art: BlockVisual = _add_synthetic_visual(game, &"art_frame_2x1", Vector2i(2, 8), Vector2i(2, 1))
	var vis_big: BlockVisual = _add_synthetic_visual(game, &"cirno_fumo_icemaker_2x4", Vector2i(8, 5), Vector2i(2, 4))
	var vis_pillar: BlockVisual = _add_synthetic_visual(game, &"keel_pillar_1x2", Vector2i(4, 7), Vector2i(1, 2))
	var vis_device: BlockVisual = _add_synthetic_visual(game, &"remote_power_interlock_1x1", Vector2i(5, 7), Vector2i(1, 1))
	var vis_pump: BlockVisual = _add_synthetic_visual(game, &"pump_1x1", Vector2i(6, 8), Vector2i(1, 1))
	var vis_portal: BlockVisual = _add_synthetic_visual(game, &"gap_portal_1x1", Vector2i(3, 8), Vector2i(1, 1))
	_check(vis_furniture != null and vis_furniture2 != null and vis_art != null and vis_big != null \
		and vis_pillar != null and vis_device != null and vis_pump != null and vis_portal != null,
		"C: 全部代表视觉创建成功")
	if vis_furniture == null or vis_art == null or vis_big == null or vis_pillar == null or vis_device == null or vis_pump == null or vis_portal == null:
		game.free()
		return
	var pump_sprite: Sprite2D = view.get_art_block_sprite(_synthetic_next_id - 1) # vis_portal created last; pump is -2
	var pump_visual_id: int = _find_visual_id(view, vis_pump)
	pump_sprite = view.get_art_block_sprite(pump_visual_id)
	var overlay: ArtworkFrameOverlay = game.get("_artwork_overlay") as ArtworkFrameOverlay
	var backdrop: Sprite2D = view.get("_art_backdrop") as Sprite2D
	var player_sprite: Sprite2D = view.get("_art_player_sprite") as Sprite2D
	var preview_rect: ColorRect = view.get("_preview") as ColorRect
	var feedback_layer: Node2D = view.get("_feedback_layer") as Node2D
	var atmosphere_layer: Node2D = view.get("_atmosphere_layer") as Node2D
	var emergency_layer: Node2D = view.get("_emergency_glow_layer") as Node2D
	var portal_overlay_node: Node = game.get("_portal_overlay") as Node
	var hazards: HazardManager = game.get("_hazards") as HazardManager
	var hull_node: CanvasItem = game.get("hull") as CanvasItem
	var exterior_node: CanvasItem = view.get_node_or_null("ExteriorDeckView") as CanvasItem
	# —— 白昼：全档 0.0 完全旁路 ——
	view.set_phase(GameCycle.Phase.DAY)
	_check(not view.is_night_mix_active(), "C: 白昼 night_mix 旁路（inactive）")
	_check(is_zero_approx(vis_furniture.get_applied_night_mix()), "C: 白昼普通家具 night_mix = 0")
	_check(is_zero_approx(vis_art.get_applied_night_mix()), "C: 白昼收藏画 night_mix = 0")
	_check(is_zero_approx(vis_big.get_applied_night_mix()), "C: 白昼高亮大件 night_mix = 0")
	_check(is_zero_approx(vis_pillar.get_applied_night_mix()), "C: 白昼龙骨柱 night_mix = 0")
	_check(is_zero_approx(vis_device.get_applied_night_mix()), "C: 白昼设备 night_mix = 0")
	_check(is_zero_approx(overlay.get_applied_night_mix()), "C: 白昼挂画覆盖层 night_mix = 0")
	_check(hull_node == null or is_zero_approx(NightMix.read_night_mix(hull_node)), "C: 白昼船体木壳 night_mix = 0")
	_check(exterior_node == null or is_zero_approx(NightMix.read_night_mix(exterior_node)), "C: 白昼外廊栏杆 night_mix = 0")
	_check(is_equal_approx(vis_pillar.get_applied_art_contrast(), 0.88), "C: 白昼 keel_pillar 原 contrast=0.88 保留")
	# —— 常规通电夜：各档准确 ——
	view.set_power_tripped(false)
	view.set_phase(GameCycle.Phase.NIGHT)
	_check(view.is_night_mix_active(), "C: 常规通电夜 night_mix 启用")
	_check(is_equal_approx(vis_furniture.get_applied_night_mix(), 0.10), "C: 通电夜普通家具 = 0.10（实际 %.3f）" % vis_furniture.get_applied_night_mix())
	_check(is_equal_approx(vis_art.get_applied_night_mix(), 0.20), "C: 通电夜收藏画 BlockVisual = 0.20")
	_check(is_equal_approx(overlay.get_applied_night_mix(), 0.20), "C: 通电夜 artwork_frame_overlay = 0.20")
	_check(hull_node != null and is_equal_approx(NightMix.read_night_mix(hull_node), 0.15), "C: 通电夜船体木壳（背景结构）= 0.15")
	_check(exterior_node != null and is_equal_approx(NightMix.read_night_mix(exterior_node), 0.15), "C: 通电夜外廊栏杆（背景结构）= 0.15")
	_check(is_equal_approx(vis_big.get_applied_night_mix(), 0.22), "C: 通电夜 cirno_fumo_icemaker_2x4 = 0.22")
	_check(is_equal_approx(vis_pillar.get_applied_night_mix(), 0.15), "C: 通电夜龙骨柱（背景结构）= 0.15")
	_check(is_equal_approx(vis_pillar.get_applied_art_contrast(), 0.88), "C: 通电夜 keel_pillar 原 contrast=0.88 保留")
	_check(is_equal_approx(vis_device.get_applied_night_mix(), 0.04), "C: 通电夜联锁盘（可操作设备本体）= 0.04")
	_check(is_equal_approx(NightMix.level_for_meta({"traits": ["powered_pump"]}), 0.04), "C: 泵外壳映射档位 = 0.04")
	_check(pump_sprite != null and is_equal_approx(NightMix.read_night_mix(pump_sprite), 0.04),
		"C: 通电夜水泵状态贴图 water_pump_on = 0.04")
	# 结构格 / 梯子 / 舱内木质背景实际节点。
	var structure_hits: int = 0
	var ladder_hits: int = 0
	var max_structure: float = 0.0
	for key: Variant in (view.get("_art_cell_sprites") as Dictionary).keys():
		var sp: Sprite2D = (view.get("_art_cell_sprites") as Dictionary)[key] as Sprite2D
		if sp == null or not is_instance_valid(sp):
			continue
		var key_str: String = view.get_cell_art_key(key as Vector2i)
		var applied: float = NightMix.read_night_mix(sp)
		var expect: float = NightMix.level_for_cell_art_key(key_str)
		if not is_equal_approx(applied, expect):
			_check(false, "C: 格子贴图 %s night_mix 期望 %.3f 实际 %.3f" % [key_str, expect, applied])
		if is_equal_approx(applied, 0.15):
			structure_hits += 1
			max_structure = maxf(max_structure, applied)
		if is_equal_approx(applied, 0.04) and key_str.begins_with("ladder_"):
			ladder_hits += 1
	for key: Variant in (view.get("_art_cabin_sprites") as Dictionary).keys():
		var csp: Sprite2D = (view.get("_art_cabin_sprites") as Dictionary)[key] as Sprite2D
		if csp != null and is_instance_valid(csp):
			if is_equal_approx(NightMix.read_night_mix(csp), 0.15):
				structure_hits += 1
	var ladder_sprites: Dictionary = view.get("_art_ladder_sprites") as Dictionary
	for key: Variant in ladder_sprites.keys():
		var lsp: Sprite2D = ladder_sprites[key] as Sprite2D
		if lsp != null and is_instance_valid(lsp) and is_equal_approx(NightMix.read_night_mix(lsp), 0.04):
			ladder_hits += 1
	_check(structure_hits > 0 and is_equal_approx(max_structure, 0.15) or structure_hits > 0,
		"C: 结构格/舱内木质底板实际节点 night_mix = 0.15（命中 %d 个）" % structure_hits)
	_check(ladder_hits > 0, "C: 梯子实际贴图节点 night_mix = 0.04（命中 %d 个）" % ladder_hits)
	# 材质缓存共享有限份：同档普通家具共享同一 ShaderMaterial 实例。
	var m1: Material = vis_furniture.get_art_sprite().material if vis_furniture.get_art_sprite() != null else vis_furniture.get_ornament().material
	var m2: Material = vis_furniture2.get_art_sprite().material if vis_furniture2.get_art_sprite() != null else vis_furniture2.get_ornament().material
	_check(m1 != null and m1 == m2, "C: 同档位节点共享缓存 ShaderMaterial（不是每节点新建）")
	_check(NightMix.get_cached_material_count() <= 12, "C: 共享材质缓存为有限份（%d 份）" % NightMix.get_cached_material_count())
	# 绝对排除名单：不得挂载 night_mix > 0。
	var leak_spawned: bool = hazards.spawn_at(&"leak", Vector2i(6, 8))
	var leak_sprites: Dictionary = view.get("_art_leak_sprites") as Dictionary
	var leak_ok: bool = true
	for key: Variant in leak_sprites.keys():
		var lsp: Sprite2D = leak_sprites[key] as Sprite2D
		if lsp != null and (NightMix.read_night_mix(lsp) > 0.0 or lsp.material != null):
			leak_ok = false
	_check(leak_ok and (not leak_spawned or leak_sprites.is_empty() or leak_sprites.size() > 0), "C: 破洞贴花（Z=14）未挂载 night_mix > 0")
	_check(player_sprite == null or (is_zero_approx(NightMix.read_night_mix(player_sprite)) and player_sprite.material == null),
		"C: 玩家立绘未挂载 night_mix")
	_check(is_zero_approx(vis_portal.get_applied_night_mix()) and (vis_portal.get_ornament() == null or vis_portal.get_ornament().material == null),
		"C: gap_portal_1x1 传送门未挂载 night_mix > 0")
	_check(portal_overlay_node == null or not (portal_overlay_node is CanvasItem) or (portal_overlay_node as CanvasItem).material == null,
		"C: PortalOverlay 虚线弧提示层未挂载 night_mix")
	_check(preview_rect == null or preview_rect.material == null, "C: 建造预览框未挂载 night_mix")
	_check(feedback_layer == null or feedback_layer.material == null, "C: 反馈层（水泵水柱/脉动/冗余徽章）未挂载 night_mix")
	_check(atmosphere_layer == null or atmosphere_layer.material == null, "C: 夜间暖光晕层（Z=16）未挂载 night_mix")
	_check(emergency_layer == null or emergency_layer.material == null, "C: 应急光效层未挂载 night_mix")
	_check(backdrop == null or (is_zero_approx(NightMix.read_night_mix(backdrop)) and backdrop.material == null),
		"C: 背景海面仅保留既有 modulate，不挂 night_mix")
	# —— 跳闸夜：各档归 0.0，沿用 _outage_rect ——
	view.set_power_tripped(true)
	var outage_rect: ColorRect = view.get("_outage_rect") as ColorRect
	_check(not view.is_night_mix_active(), "C: 跳闸夜 night_mix 归 0.0（inactive）")
	_check(outage_rect != null and outage_rect.visible, "C: 跳闸夜沿用现有 _outage_rect 遮罩")
	var all_zero: bool = true
	for v: float in _collect_all_night_mix_visuals(view):
		if not is_zero_approx(v):
			all_zero = false
	_check(all_zero, "C: 跳闸夜所有 BlockVisual night_mix = 0.0")
	_check(is_zero_approx(overlay.get_applied_night_mix()), "C: 跳闸夜挂画覆盖层 night_mix = 0.0")
	_check(hull_node == null or is_zero_approx(NightMix.read_night_mix(hull_node)), "C: 跳闸夜船体木壳 night_mix = 0.0")
	_check(exterior_node == null or is_zero_approx(NightMix.read_night_mix(exterior_node)), "C: 跳闸夜外廊栏杆 night_mix = 0.0")
	_check(pump_sprite != null and is_zero_approx(NightMix.read_night_mix(pump_sprite)), "C: 跳闸夜水泵状态贴图 night_mix = 0.0")
	_check(is_equal_approx(vis_pillar.get_applied_art_contrast(), 0.88), "C: 跳闸夜 keel_pillar 原 contrast=0.88 仍保留")
	# —— 恢复供电：恢复常规夜各档 ——
	view.set_power_tripped(false)
	_check(view.is_night_mix_active(), "C: 复电后 night_mix 恢复启用")
	_check(is_equal_approx(vis_furniture.get_applied_night_mix(), 0.10) and is_equal_approx(vis_art.get_applied_night_mix(), 0.20) \
		and is_equal_approx(overlay.get_applied_night_mix(), 0.20) and is_equal_approx(vis_big.get_applied_night_mix(), 0.22) \
		and is_equal_approx(vis_pillar.get_applied_night_mix(), 0.15) and is_equal_approx(vis_device.get_applied_night_mix(), 0.04) \
		and pump_sprite != null and is_equal_approx(NightMix.read_night_mix(pump_sprite), 0.04),
		"C: 复电后各档恢复（0.10/0.20/0.22/0.15/0.04）")
	# 回到白昼再次旁路（验证状态机可往返）。
	view.set_phase(GameCycle.Phase.DAY)
	_check(not view.is_night_mix_active() and is_zero_approx(vis_furniture.get_applied_night_mix()) \
		and is_zero_approx(overlay.get_applied_night_mix()) \
		and (hull_node == null or is_zero_approx(NightMix.read_night_mix(hull_node))),
		"C: 回到白昼再次全档 0.0 旁路")
	game.free()


func _find_visual_id(view: GridView, target: BlockVisual) -> int:
	var visuals: Dictionary = view.get("_visuals") as Dictionary
	for key: Variant in visuals.keys():
		if visuals[key] == target:
			return int(key)
	return -1


# ============================================================
# D. 分舱泵效正负光环（严格限定 pump_efficiency）
# ============================================================

func _test_d_pump_efficiency_aura() -> void:
	print("[D] pump efficiency aura")
	var game: Node = _spawn_game(5303)
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var ctl: BuildController = game.get("_controller") as BuildController
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	econ.add_scrap(3000, ScrapEconomy.REASON_EVENT)
	econ.add_spirit_jade(50, ScrapEconomy.REASON_EVENT)
	crew.unlock_all_slots()
	_check(crew.recruit_companion(&"cirno"), "D: 招募琪露诺成功")
	_check(crew.recruit_companion(&"nitori"), "D: 招募河城荷取成功")
	_expand_bottom(game)
	# —— 琪露诺进化前：有效分舱内泵 -25%（暗青底 + 琥珀橙边），且 leak_inflow_rate -0.35 不参与染色 ——
	crew.place_companion_at(&"cirno", Vector2i(8, 8))
	game.call("_sync_companion_actors")
	var cirno_state: CrewSystem.CompanionState = crew.get_companion(&"cirno")
	var cirno_actor: CompanionActor = game.call("get_companion_actor", &"cirno") as CompanionActor
	var comp_cirno: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(8, 8))
	_check(comp_cirno != null and cirno_state.trait_runtime.active_stat_aura_compartment_id >= 0,
		"D: 琪露诺在有效分舱内 stat_aura 生效")
	var delta_pre: float = CrewTraits.get_net_pump_efficiency_delta(cirno_state.trait_runtime)
	_check(is_equal_approx(delta_pre, -0.25), "D: 琪露诺进化前净泵效 = -0.25（仅 pump_efficiency，未混入 leak_inflow_rate -0.35；实际 %.3f）" % delta_pre)
	_check(cirno_actor != null and cirno_actor.is_pump_aura_feedback_visible(), "D: 进化前光环与微标可见（悬停/选中/工作态经 _bubble_root 显示策略）")
	_check(cirno_actor != null and cirno_actor.get_pump_aura_badge_text() == "泵-25%",
		"D: 进化前徽章文案 = 泵-25%%（实际 %s）" % (cirno_actor.get_pump_aura_badge_text() if cirno_actor != null else ""))
	_check(cirno_actor != null and cirno_actor.get_pump_aura_style() == &"negative", "D: 进化前样式 = negative")
	_check(cirno_actor != null and cirno_actor.get_pump_aura_ring_bg_color() == CompanionActorScript.PUMP_AURA_RING_BG_NEGATIVE,
		"D: 进化前光环暗青底")
	_check(cirno_actor != null and cirno_actor.get_pump_aura_ring_border_color() == CompanionActorScript.PUMP_AURA_RING_BORDER_NEGATIVE,
		"D: 进化前光环琥珀橙边")
	_check(cirno_actor != null and cirno_actor.get_pump_aura_badge_border_color() == CompanionActorScript.PUMP_AURA_BADGE_BORDER_NEGATIVE
		and cirno_actor.get_pump_aura_badge_border_color().g > 0.4 and cirno_actor.get_pump_aura_badge_border_color().b < 0.3,
		"D: 进化前配色为琥珀橙（非红色破洞/跳闸警报色）")
	_check(cirno_actor != null and cirno_actor.get_bubble_text() == "待命" and not cirno_actor.is_bubble_visible(),
		"D: 平时待命未悬停时按既有 _bubble_root 策略隐藏")
	# 悬停 / 选中 / 工作状态：气泡根可见 → 徽章清晰可见。
	cirno_actor.set_hovered(true)
	_check(cirno_actor.is_bubble_visible() and cirno_actor.is_pump_aura_feedback_visible() and cirno_actor.get_pump_aura_badge_text() == "泵-25%",
		"D: 悬停状态清晰可见 泵-25%")
	cirno_actor.set_hovered(false)
	cirno_actor.set_selected(true)
	_check(cirno_actor.is_bubble_visible() and cirno_actor.is_pump_aura_feedback_visible(), "D: 选中状态清晰可见 泵-25%")
	cirno_actor.set_selected(false)
	# —— 进化：建造 BAKA 制冷器触发霜融水暖，−25% 翻转为 +5% ——
	for column: int in [7, 6, 5, 4, 3]:
		ops.apply_build_upper_deck(1, column)
	EventBus.grid_changed.emit()
	ctl.set_phase(GameCycle.Phase.DAY)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"cirno_fumo_icemaker_2x4")
	var placed: bool = ctl.place_at(Vector2i(4, 8))
	_check(placed, "D: 放置 cirno_fumo_icemaker_2x4 成功")
	_check(crew.forms.available(crew, &"cirno"), "D: 建造 BAKA 制冷器后琪露诺进化条件满足")
	crew.refresh_forms()
	crew.place_companion_at(&"cirno", Vector2i(8, 8))
	game.call("_sync_companion_actors")
	cirno_state = crew.get_companion(&"cirno")
	cirno_actor = game.call("get_companion_actor", &"cirno") as CompanionActor
	var delta_post: float = CrewTraits.get_net_pump_efficiency_delta(cirno_state.trait_runtime)
	_check(is_equal_approx(delta_post, 0.05), "D: 进化后净泵效 = +0.05（实际 %.3f）" % delta_post)
	_check(cirno_actor != null and cirno_actor.is_pump_aura_feedback_visible() \
		and cirno_actor.get_pump_aura_badge_text() == "泵+5%",
		"D: 进化后徽章文案 = 泵+5%%（实际 %s）" % (cirno_actor.get_pump_aura_badge_text() if cirno_actor != null else ""))
	_check(cirno_actor != null and cirno_actor.get_pump_aura_style() == &"positive_gold", "D: 进化后样式 = positive_gold")
	_check(cirno_actor != null and cirno_actor.get_pump_aura_ring_border_color() == CompanionActorScript.PUMP_AURA_RING_BORDER_POSITIVE_GOLD \
		and cirno_actor.get_pump_aura_ring_border_color().b > 0.9,
		"D: 进化后青色底边")
	_check(cirno_actor != null and cirno_actor.get_pump_aura_badge_border_color() == CompanionActorScript.PUMP_AURA_BADGE_BORDER_GOLD,
		"D: 进化后浅金点缀")
	# —— 离开有效分舱：环与徽章隐藏 ——
	CrewTraits.sync_stat_aura(cirno_state.trait_runtime, Vector2i(-1, -1), flood)
	game.call("_sync_companion_actors")
	cirno_actor = game.call("get_companion_actor", &"cirno") as CompanionActor
	_check(is_zero_approx(CrewTraits.get_net_pump_efficiency_delta(cirno_state.trait_runtime)) \
		and cirno_state.trait_runtime.active_stat_aura_compartment_id < 0,
		"D: 离开有效分舱后 stat_aura 清理且净泵效归 0")
	_check(cirno_actor != null and not cirno_actor.is_pump_aura_feedback_visible() and cirno_actor.get_pump_aura_badge_text() == "",
		"D: 离开有效分舱后光环与徽章隐藏")
	# —— 荷取原有表现无回归：完全保留青色光环与 泵+25% ——
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"pump_1x1")
	var pump_ok: bool = ctl.place_at(Vector2i(6, 8))
	_check(pump_ok, "D: 在 (6,8) 放置抽水泵成功")
	crew.place_companion_at(&"nitori", Vector2i(9, 8))
	game.call("_sync_companion_actors")
	var nitori_state: CrewSystem.CompanionState = crew.get_companion(&"nitori")
	var nitori_actor: CompanionActor = game.call("get_companion_actor", &"nitori") as CompanionActor
	var nitori_delta: float = CrewTraits.get_net_pump_efficiency_delta(nitori_state.trait_runtime)
	_check(is_equal_approx(nitori_delta, 0.25), "D: 荷取净泵效仍为 +0.25（实际 %.3f）" % nitori_delta)
	_check(nitori_actor != null and nitori_actor.is_pump_aura_feedback_visible() \
		and nitori_actor.get_pump_aura_badge_text() == "泵+25%",
		"D: 荷取原徽章 泵+25%% 无回归（实际 %s）" % (nitori_actor.get_pump_aura_badge_text() if nitori_actor != null else ""))
	_check(nitori_actor != null and nitori_actor.get_pump_aura_style() == &"legacy_positive", "D: 荷取保持单来源 legacy_positive 样式")
	_check(nitori_actor != null and nitori_actor.get_pump_aura_ring_bg_color() == CompanionActorScript.PUMP_AURA_RING_BG_LEGACY \
		and nitori_actor.get_pump_aura_ring_border_color() == CompanionActorScript.PUMP_AURA_RING_BORDER_LEGACY \
		and nitori_actor.get_pump_aura_badge_bg_color() == CompanionActorScript.PUMP_AURA_BADGE_BG_LEGACY \
		and nitori_actor.get_pump_aura_badge_border_color() == CompanionActorScript.PUMP_AURA_BADGE_BORDER_LEGACY \
		and nitori_actor.get_pump_aura_badge_text_color() == CompanionActorScript.PUMP_AURA_BADGE_TEXT_LEGACY,
		"D: 荷取原有青色光环与徽章配色完全保留")
	# —— 多条泵效来源按实际净值决定显示（低层纯数据校验） ——
	var combo_zero: CrewTraits.RuntimeState = CrewTraits.create_runtime(&"combo_zero", [
		{"type": "compartment_pump_aura", "pump_efficiency_bonus": 0.25},
		{"type": "compartment_stat_aura", "target": "flood", "stat_key": "pump_efficiency", "op": "MULT", "value": -0.25},
	])
	combo_zero.active_pump_aura_compartment_id = 0
	combo_zero.active_pump_aura_bonus = 0.25
	combo_zero.active_stat_aura_compartment_id = 0
	_check(is_zero_approx(CrewTraits.get_net_pump_efficiency_delta(combo_zero)) \
		and CrewTraits.get_pump_efficiency_aura_style(combo_zero) == &"none",
		"D: 多来源 +25% 与 -25% 净值 0 → 不显示光环")
	var combo_pos: CrewTraits.RuntimeState = CrewTraits.create_runtime(&"combo_pos", [
		{"type": "compartment_pump_aura", "pump_efficiency_bonus": 0.25},
		{"type": "compartment_stat_aura", "target": "flood", "stat_key": "pump_efficiency", "op": "MULT", "value": 0.10},
	])
	combo_pos.active_pump_aura_compartment_id = 0
	combo_pos.active_pump_aura_bonus = 0.25
	combo_pos.active_stat_aura_compartment_id = 0
	_check(is_equal_approx(CrewTraits.get_net_pump_efficiency_delta(combo_pos), 0.35) \
		and CrewTraits.get_pump_efficiency_aura_style(combo_pos) == &"positive_gold",
		"D: 多来源 +25%% 与 +10%% 净值 +35%%（实际 %.3f）" % CrewTraits.get_net_pump_efficiency_delta(combo_pos))
	# 非 pump_efficiency 的负向 stat_aura 不得染成负泵效。
	var non_pump: CrewTraits.RuntimeState = CrewTraits.create_runtime(&"non_pump", [
		{"type": "compartment_stat_aura", "target": "flood", "stat_key": "leak_inflow_rate", "op": "MULT", "value": -0.35},
	])
	non_pump.active_stat_aura_compartment_id = 0
	_check(is_zero_approx(CrewTraits.get_net_pump_efficiency_delta(non_pump)) \
		and CrewTraits.get_pump_efficiency_aura_style(non_pump) == &"none",
		"D: 仅 leak_inflow_rate -0.35 的负向 stat_aura 不显示泵效负光环")
	game.free()
