extends Node
## 第 24.5 棒专项自检：3F 开楼板梯子根治 × 立体高阁红利 × 前景浓雾/灵潮/灾难压强重塑。

const SANDBOX: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const WeatherAtmoScript = preload("res://scenes/weather_atmosphere_overlay.gd")
const UNTOUCHED_FROZEN_SHA: Dictionary = {
	# 25d 授权同步：同步 25b 解冻更新的 artwork_cards.json 与 art_gallery_store.gd SHA-256。
	"data/artworks/artwork_cards.json": "69eb2802f0f816151e6e7339788a0c8a4563addfd7fc366af32eaf8919300477",
	"data/artworks/artwork_spatial_rules.json": "b660109e48821b8d3d65ec5d51b7b640edd776040876af0a22848bf1e08ccc0b",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "9cb8696d85988a163b23353a2aef587dd7dc5651feec1e82e1809916783fe3c2",
	"core/artwork_spatial_rules.gd": "bd389f8aac36871b093292baa56de955855d65852a808f23f6563ed78033811b",
	"core/scrap_economy.gd": "3a7589ca318331ad90ee539a886975e065ef0017ead3aed8c1b166f5d7b99fd8",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}

var _passed: int = 0
var _failed: int = 0
var _tmp_files: Array[String] = []


func _ready() -> void:
	get_tree().create_timer(300.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton24_5 timeout")
		get_tree().quit(2))
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _tmp_path(tag: String) -> String:
	var p := OS.get_temp_dir().path_join("b24_5_%s_%d_%d.json" % [tag, OS.get_process_id(), _tmp_files.size()])
	for suffix: String in ["", ".bak", ".tmp"]:
		_tmp_files.append(p + suffix)
	return p


func _spawn(seed_value: int) -> Node:
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value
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
		g._economy.add_scrap(99999, ScrapEconomy.REASON_EVENT)
	return g


func _build_decks(g: Node, cols_count: int, deck_count: int) -> Array[int]:
	var base_cols: Array[int] = g._ops.get_built_columns(0).duplicate()
	base_cols.sort()
	while base_cols.size() < cols_count:
		var cells: Array = g._ops.get_expandable_cells()
		if cells.is_empty():
			break
		if not g._controller._try_expand_deck(cells[0]):
			break
		base_cols = g._ops.get_built_columns(0).duplicate()
		base_cols.sort()
	var use_cols: Array[int] = []
	for i: int in range(mini(cols_count, base_cols.size())):
		use_cols.append(base_cols[i])
	for deck_idx: int in range(1, deck_count):
		for x: int in use_cols:
			g._ops.apply_build_upper_deck(deck_idx, x, false)
	g._flood.rebuild_topology()
	return use_cols


func _build_three_decks(g: Node, cols_count: int = 6) -> Array[int]:
	return _build_decks(g, cols_count, 3)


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


func _compartment_on_deck(g: Node, deck_idx: int) -> FloodSystem.Compartment:
	var best: FloodSystem.Compartment = null
	for comp: FloodSystem.Compartment in g._flood.get_compartments():
		if comp.cells.is_empty():
			continue
		if g._flood.get_cell_deck_index(comp.cells[0]) != deck_idx:
			continue
		if _free_cabin_cells(g, comp).is_empty():
			continue
		if best == null or comp.cells.size() > best.cells.size():
			best = comp
	return best


func _place_pump_in_comp(g: Node, comp: FloodSystem.Compartment) -> Vector2i:
	if comp == null:
		return Vector2i(-1, -1)
	g._flood.refresh_power_distribution_if_dirty()
	for c: Vector2i in _free_cabin_cells(g, comp):
		if _place_card(g, &"pump_1x1", c):
			g._flood.rebuild_topology()
			g._flood.refresh_power_distribution_if_dirty()
			if g._flood.is_pump_cell_effective(c):
				return c
	return Vector2i(-1, -1)


func _advance_player_until(g: Node, target: Vector2i, max_steps: int = 200, step: float = 0.05) -> bool:
	for _i: int in range(max_steps):
		if g._player.get_grid_cell() == target and not g._player.is_moving():
			return true
		g._player.advance(step)
	return g._player.get_grid_cell() == target and not g._player.is_moving()


func _run() -> void:
	_test_l_open_ladder_foot()
	_test_v_high_deck_bonus()
	_test_f_atmosphere_and_fog()
	_test_f_fog_vision_and_command()
	_test_p_pressure_and_chips()
	_test_a_frozen_and_hygiene()
	for p: String in _tmp_files:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_l_open_ladder_foot() -> void:
	print("[L 3F 开楼板梯子根治]")
	var g: Node = _spawn(24501)
	var cols: Array[int] = _build_three_decks(g, 6)
	var decks: Array[M2DeckOps.DeckInfo] = g._ops.get_decks()
	check("L0 成功建成 3 层甲板", decks.size() >= 3 and cols.size() >= 4)
	var col: int = cols[2]
	var d0: M2DeckOps.DeckInfo = decks[0]
	var d1: M2DeckOps.DeckInfo = decks[1]
	var d2: M2DeckOps.DeckInfo = decks[2]
	var lad_1f := Vector2i(col, d0.window_row)
	var lad_2f := Vector2i(col, d1.window_row)
	var lad_3f := Vector2i(col, d2.window_row)
	var foot_3f := Vector2i(col, d2.floor_row)
	var bare_open := Vector2i(cols[3], d2.floor_row)
	# 精确复现：2F–3F 拆楼板（3F 整排楼板开洞）+ 3F 窗下横铺平台含穿梯平台。
	g._grid.ladders[lad_1f] = true
	g._grid.ladders[lad_2f] = true
	g._grid.ladders[lad_3f] = true
	for cx: int in cols:
		g._grid.open_floors[Vector2i(cx, d2.floor_row)] = true
	for cx: int in cols:
		g._grid.platform_edges[Vector2i(cx, d2.window_row)] = true

	check("L1 开洞梯脚判定为 true，无梯开洞格为 false", CrewNavigator.is_open_ladder_foot(g._grid, foot_3f) and not CrewNavigator.is_open_ladder_foot(g._grid, bare_open))
	check("L2 开洞梯脚可站立，无梯开洞格不可站立", CrewNavigator.can_stand(g._grid, g._ops, foot_3f) and not CrewNavigator.can_stand(g._grid, g._ops, bare_open))
	var path_up: Array[Vector2i] = CrewNavigator.find_path(g._grid, g._ops, lad_2f, Vector2i(col + 1, d2.window_row))
	check("L3 2F 梯头可经 3F 开洞梯脚直达 3F 梯头并横踏平台", not path_up.is_empty() and path_up.has(foot_3f) and path_up.has(lad_3f))
	g._player.relocate_to_cell(foot_3f)
	check("L4 玩家在开洞梯脚处于攀爬上下文且禁止舀水", g._player._is_on_ladder_context() and g._player._is_mid_ladder_climb())
	var snap: Dictionary = g._ops.export_snapshot()
	g._ops._ladder_rows.clear()
	check("L5 restore_snapshot 完整重建高层 _ladder_rows", g._ops.restore_snapshot(snap) and g._ops.get_ladder_rows().size() >= 2)

	# L6 玩家从 2F 底层连续长按上爬穿 2F–3F 开洞梯脚到 3F 穿梯平台，再横踏左右平台。
	var start_2f := Vector2i(col, d1.floor_row)
	var plateau := Vector2i(col, d2.window_row)
	g._player.set_day_controllable(true)
	var placed_2f: bool = g._player.relocate_to_cell(start_2f)
	g._player.set_climb_hold(-1)
	var reached_plateau := false
	for _ci: int in range(240):
		if g._player.get_grid_cell() == plateau:
			reached_plateau = true
			break
		g._player.advance(0.05)
	g._player.set_climb_hold(0)
	if reached_plateau and g._player.is_moving() and g._player._target_cell != plateau:
		g._player.try_move(Vector2i(0, 1))
		for _ri: int in range(40):
			if g._player.get_grid_cell() == plateau and not g._player.is_moving():
				break
			g._player.advance(0.05)
	check("L6 玩家 2F 连续爬梯经开洞梯脚登 3F 穿梯平台且未坠落",
		placed_2f and reached_plateau and g._player.get_grid_cell() == plateau
		and not g._player.is_moving() and not g._player.is_falling()
		and g._grid.is_platform(plateau))
	var left_ok: bool = false
	var left_cell := Vector2i(col - 1, d2.window_row)
	if g._player.try_move(Vector2i(-1, 0)):
		left_ok = _advance_player_until(g, left_cell, 60, 0.05)
	var back_ok: bool = false
	var right_ok: bool = false
	var right_cell := Vector2i(col + 1, d2.window_row)
	if left_ok and g._player.try_move(Vector2i(1, 0)):
		back_ok = _advance_player_until(g, plateau, 60, 0.05)
	if back_ok and g._player.try_move(Vector2i(1, 0)):
		right_ok = _advance_player_until(g, right_cell, 60, 0.05)
	check("L7 玩家横踏 3F 左右平台（左移→回梯台→右移）全部可走",
		left_ok and back_ok and right_ok
		and g._grid.platform_edges.has(left_cell) and g._grid.platform_edges.has(right_cell)
		and CrewNavigator.can_stand(g._grid, g._ops, left_cell)
		and CrewNavigator.can_stand(g._grid, g._ops, right_cell))

	# L8 CompanionActor 寻路修 3F 窗：3F 只有窗边平台可站，必须走 2F 梯头→开洞梯脚→穿梯平台→横向平台。
	var w3f := Vector2i(-1, -1)
	for w: Vector2i in g._ops.get_window_cells():
		if w.y == d2.window_row and w.x == cols[0] - 1:
			w3f = w
			break
	if w3f.x < 0:
		for w: Vector2i in g._ops.get_window_cells():
			if w.y == d2.window_row:
				w3f = w
				break
	var hazard_ok: bool = w3f.x >= 0 and g._hazards.spawn_at(&"window_threat", w3f)
	var stand_3f := Vector2i(cols[0], d2.window_row)
	g._crew.unlock_all_slots()
	if not g._crew.has_recruited(&"sakuya"):
		g._crew.recruit_companion(&"sakuya")
	var placed_comp: bool = g._crew.place_companion_at(&"sakuya", start_2f)
	g._crew.set_phase(GameCycle.Phase.NIGHT)
	var comp: CrewSystem.CompanionState = g._crew.get_companion(&"sakuya")
	g._crew._assign_tasks()
	var comp_path: Array[Vector2i] = comp.path.duplicate() if comp != null else []
	var stand_valid: bool = comp != null and HullReachability.is_valid_repair_stand(g._grid, g._ops, w3f, comp.target_stand_cell, HazardManager.REACH_RADIUS)
	check("L8 CompanionActor 经开洞梯脚与穿梯平台寻路至 3F 窗侧维修站位",
		hazard_ok and placed_comp and comp != null
		and comp.task_kind == CrewSystem.ACTION_REPAIR and comp.target_hazard != null
		and comp.target_hazard.get_cell() == w3f
		and stand_valid and g._grid.platform_edges.has(comp.target_stand_cell)
		and comp_path.has(foot_3f) and comp_path.has(plateau) and comp_path.has(comp.target_stand_cell)
		and absi(comp.target_stand_cell.x - w3f.x) + absi(comp.target_stand_cell.y - w3f.y) <= 2)
	var target_h: Interactable = comp.target_hazard if comp != null else null
	var walk_cell := comp.target_stand_cell if comp != null else Vector2i(-1, -1)
	for _t: int in range(700):
		if target_h == null or not is_instance_valid(target_h) or target_h.is_resolved():
			break
		g._crew.advance(0.05)
	var repaired: bool = target_h != null and (not is_instance_valid(target_h) or target_h.is_resolved())
	var repair_count: int = int(g._crew.get_night_contribution(&"sakuya").get("repairs_completed", 0))
	check("L9 CompanionActor 沿 3F 平台抵达窗侧并完成 3F 窗维修",
		hazard_ok and repaired and comp != null and comp.cell == walk_cell and repair_count >= 1)
	g.queue_free()


func _test_v_high_deck_bonus() -> void:
	print("[V 3F 高阁红利与欠支提示]")
	var g: Node = _spawn(24502)
	var cols: Array[int] = _build_three_decks(g, 6)
	var decks: Array[M2DeckOps.DeckInfo] = g._ops.get_decks()
	var w_1f := Vector2i(cols[0] - 1, decks[0].window_row)
	var w_3f := Vector2i(cols[0] - 1, decks[2].window_row)
	check("V1 3F 舷窗抽选权重降至 0.35x（Deck0 维持 1.0x）",
		is_equal_approx(g._hazards.get_cell_bias_weight(w_1f, &"window_threat"), 1.0)
		and is_equal_approx(g._hazards.get_cell_bias_weight(w_3f, &"window_threat"), 0.35))
	g._flood.inject_window_surge(w_1f)
	var surge_1f: float = g._flood.get_last_window_surge_vol()
	g._flood.inject_window_surge(w_3f)
	var surge_3f: float = g._flood.get_last_window_surge_vol()
	check("V2 3F 破窗单窗浪涌量减半（< Deck0）", surge_3f > 0.0 and surge_3f < surge_1f)
	g._weather.override_forecast(&"dense_fog")
	g._weather.activate_night(5)
	g._crew.set_phase(GameCycle.Phase.NIGHT)
	g._player.relocate_to_cell(Vector2i(cols[1], decks[0].floor_row))
	var state_low: Dictionary = g._crew.get_effective_fog_vision_state()
	check("V3 无人上 3F 且无高阁露天设施时浓雾视野为 2", int(state_low.get("base_radius_cells", 0)) == 2 and int(state_low.get("effective_radius_cells", 0)) == 2 and not bool(state_low.get("lookout_active", true)))
	g._player.relocate_to_cell(Vector2i(cols[1], decks[2].floor_row))
	var state_high: Dictionary = g._crew.get_effective_fog_vision_state()
	check("V4 船长登上 3F 触发高阁瞭望（视野 2→4）", bool(state_high.get("lookout_active", false)) and int(state_high.get("lookout_bonus", 0)) == 2 and int(state_high.get("effective_radius_cells", 0)) == 4)
	g._player.relocate_to_cell(Vector2i(cols[1], decks[0].floor_row))
	var state_back: Dictionary = g._crew.get_effective_fog_vision_state()
	check("V5 撤离 3F 后视野回落至 2", not bool(state_back.get("lookout_active", true)) and int(state_back.get("effective_radius_cells", 0)) == 2)
	# V6 HUD 轻提示：仅在浓雾夜触发高阁瞭望时追加到海况 Tooltip，且不改动标签文本/布局。
	g._hud._refresh_weather_label()
	var tip_low: String = g._hud.get_weather_tooltip_text()
	g._player.relocate_to_cell(Vector2i(cols[1], decks[2].floor_row))
	g._hud._sync_weather_lookout_hint()
	var tip_high: String = g._hud.get_weather_tooltip_text()
	var label_text_high: String = g._hud.get_weather_label_text()
	var label_rect: Rect2 = g._hud.get_weather_label_rect()
	g._player.relocate_to_cell(Vector2i(cols[1], decks[0].floor_row))
	g._hud._sync_weather_lookout_hint()
	var tip_back: String = g._hud.get_weather_tooltip_text()
	check("V6 HUD 浓雾夜高阁瞭望轻提示仅追加于 Tooltip 并可随撤离清除",
		tip_low != "" and not tip_low.contains("高阁瞭望 · 雾中视野 +2")
		and tip_high.contains("高阁瞭望 · 雾中视野 +2")
		and not tip_back.contains("高阁瞭望 · 雾中视野 +2")
		and not label_text_high.contains("高阁瞭望")
		and label_rect.size.x > 0.0)
	var detail: String = g._support_overlay.get_support_detail_text() if g.get("_support_overlay") != null else ""
	if detail == "":
		var ov := preload("res://scenes/structural_support_overlay.gd").new()
		ov.setup(g._grid, g._ops, g._view, g._controller)
		detail = ov.get_support_detail_text()
		ov.queue_free()
	check("V7 结构欠支说明包含龙骨柱解法与 0.85 稳固红利", detail.contains("龙骨柱") and detail.contains("0.85"))
	g.queue_free()


func _test_f_atmosphere_and_fog() -> void:
	print("[F 前景天气氛围层与浓雾]")
	var g: Node = _spawn(24503)
	var atmo = g._weather_atmosphere_overlay
	check("F1 WeatherAtmosphereOverlay 严格位于 z_index = 25", atmo != null and atmo.z_index == WeatherAtmoScript.OVERLAY_Z_INDEX and WeatherAtmoScript.OVERLAY_Z_INDEX == 25)
	atmo.set_weather_state(true, 0.85, 0.85, 0.0, 0.0)
	check("F2 夜间浓雾与灵潮强度生效且雾幕可见", is_equal_approx(atmo.get_fog_intensity(), 0.85) and is_equal_approx(atmo.get_tide_intensity(), 0.85) and atmo.is_fog_visible())
	atmo.set_weather_state(false, 0.85, 0.85, 0.75, 0.7)
	check("F3 白昼与结算瞬间清空全部氛围层", is_equal_approx(atmo.get_fog_intensity(), 0.0) and is_equal_approx(atmo.get_tide_intensity(), 0.0) and not atmo.is_fog_visible())
	g.queue_free()


func _test_f_fog_vision_and_command() -> void:
	print("[F2 浓雾同舱不可见与 21b 应急指挥穿透]")
	var g: Node = _spawn(24505)
	_build_decks(g, 6, 1)
	var decks: Array[M2DeckOps.DeckInfo] = g._ops.get_decks()
	var row: int = decks[0].floor_row
	var cands: Array[Vector2i] = []
	for cx: int in g._ops.get_built_columns(0):
		var c := Vector2i(cx, row)
		if CrewNavigator.can_stand(g._grid, g._ops, c) and not g._grid.is_occupied(c):
			cands.append(c)
	var near_cell := Vector2i(-1, -1)
	var far_cell := Vector2i(-1, -1)
	for a: Vector2i in cands:
		for b: Vector2i in cands:
			if a == b:
				continue
			if absi(a.x - b.x) + absi(a.y - b.y) < 3:
				continue
			var cid_a: int = g._flood.get_compartment_id_for_cell(a)
			var cid_b: int = g._flood.get_compartment_id_for_cell(b)
			if cid_a < 0 or cid_a != cid_b:
				continue
			if HullReachability.get_repair_stand_cells(g._grid, g._ops, b, HazardManager.REACH_RADIUS).is_empty():
				continue
			near_cell = a
			far_cell = b
			break
		if near_cell.x >= 0:
			break
	g._weather.override_forecast(&"dense_fog")
	g._cycle.force_next_phase()
	g._player.relocate_to_cell(near_cell if near_cell.x >= 0 else cands[0])
	g._crew.unlock_all_slots()
	if not g._crew.has_recruited(&"sakuya"):
		g._crew.recruit_companion(&"sakuya")
	g._crew.place_companion_at(&"sakuya", near_cell if near_cell.x >= 0 else cands[0])
	var comp: CrewSystem.CompanionState = g._crew.get_companion(&"sakuya")
	var state: Dictionary = g._crew.get_effective_fog_vision_state()
	var vision: Dictionary = g._crew._get_vision_limit()
	var dist: int = absi(near_cell.x - far_cell.x) + absi(near_cell.y - far_cell.y) if near_cell.x >= 0 else -1
	check("F4 浓雾半径 2 且关闭同舱常显、无高阁瞭望加成",
		near_cell.x >= 0 and far_cell.x >= 0 and dist >= 3
		and bool(state.get("active", false)) and int(state.get("base_radius_cells", 0)) == 2
		and int(state.get("effective_radius_cells", 0)) == 2
		and not bool(state.get("lookout_active", true))
		and not bool(state.get("same_compartment_always_visible", true)))
	var spawned: bool = g._hazards.spawn_at(&"leak", far_cell) if far_cell.x >= 0 else false
	var visible_far: bool = g._crew._is_cell_visible_to(comp, far_cell, vision) if comp != null else true
	check("F5 同舱距离 >=3 的危机会被浓雾视野遮蔽且自主分配拒绝",
		spawned and comp != null and not visible_far and not bool(g._crew._try_assign_hazard(comp, Vector2i(-1, -1), {}, false)))
	var cmd_res: Dictionary = g.request_emergency_command("focus", far_cell) if far_cell.x >= 0 else {}
	g._crew._assign_tasks()
	var assigned_far: bool = comp != null and comp.task_kind == CrewSystem.ACTION_REPAIR and comp.target_hazard != null and comp.target_hazard.get_cell() == far_cell
	check("F6 21b 应急指挥重点抢险完全穿透浓雾视野指派远端抢修",
		spawned and bool(cmd_res.get("ok", false)) and assigned_far
		and g.get_emergency_command_members().has("sakuya"))
	g.queue_free()


func _test_p_pressure_and_chips() -> void:
	print("[P 鬼火渗水/降泵、涡流分散与大船双泵]")
	var g: Node = _spawn(24504)
	_build_three_decks(g, 6)
	var decks: Array[M2DeckOps.DeckInfo] = g._ops.get_decks()
	g._flood.set_phase(GameCycle.Phase.NIGHT)
	g._weather.override_forecast(&"ghost_tide")
	g._weather.activate_night(5)
	var comp_0: FloodSystem.Compartment = g._flood.get_compartment_at(Vector2i(g._ops.get_built_columns(0)[0], decks[0].floor_row))
	var comp_1: FloodSystem.Compartment = g._flood.get_compartment_at(Vector2i(g._ops.get_built_columns(1)[0], decks[1].floor_row))
	var before_0: float = comp_0.level
	var before_1: float = comp_1.level
	g._flood.advance(5.0)
	check("P1 鬼火灵潮 Deck 0 被动渗水生效，Deck 1 豁免", comp_0.level > before_0 and is_equal_approx(comp_1.level, before_1))
	g._weather.deactivate_night()
	check("P2 离夜后分区渗水彻底清理", is_equal_approx(g._flood.get_zone_passive_seepage_rate(comp_0.id), 0.0))

	# P4 zone_pump_efficiency_modifier：Deck 0 泵效 -35%，Deck 1 不变，离夜清零。
	var pump_comp_0: FloodSystem.Compartment = _compartment_on_deck(g, 0)
	var pump_comp_1: FloodSystem.Compartment = _compartment_on_deck(g, 1)
	var pump_0: Vector2i = _place_pump_in_comp(g, pump_comp_0)
	var pump_1: Vector2i = _place_pump_in_comp(g, pump_comp_1)
	var eff0_before: float = g._flood.get_compartment_pump_efficiency_multiplier(pump_comp_0.id, pump_0) if pump_comp_0 != null else -1.0
	var eff1_before: float = g._flood.get_compartment_pump_efficiency_multiplier(pump_comp_1.id, pump_1) if pump_comp_1 != null else -1.0
	g._flood.set_phase(GameCycle.Phase.NIGHT)
	g._weather.override_forecast(&"ghost_tide")
	g._weather.activate_night(5)
	var eff0_night: float = g._flood.get_compartment_pump_efficiency_multiplier(pump_comp_0.id, pump_0) if pump_comp_0 != null else -1.0
	var eff1_night: float = g._flood.get_compartment_pump_efficiency_multiplier(pump_comp_1.id, pump_1) if pump_comp_1 != null else -1.0
	check("P4 鬼火灵潮 Deck 0 泵效 -35%，Deck 1+ 泵效不变",
		pump_0.x >= 0 and pump_1.x >= 0 and pump_comp_0 != null and pump_comp_1 != null
		and g._flood.get_cell_deck_index(pump_0) == 0 and g._flood.get_cell_deck_index(pump_1) == 1
		and is_equal_approx(eff0_night, eff0_before * 0.65)
		and is_equal_approx(eff0_night, 0.65)
		and is_equal_approx(eff1_night, eff1_before))
	g._weather.deactivate_night()
	var eff0_after: float = g._flood.get_compartment_pump_efficiency_multiplier(pump_comp_0.id, pump_0) if pump_comp_0 != null else -1.0
	var eff1_after: float = g._flood.get_compartment_pump_efficiency_multiplier(pump_comp_1.id, pump_1) if pump_comp_1 != null else -1.0
	check("P5 离夜后分区泵效修饰清零恢复基线",
		pump_comp_0 != null and pump_comp_1 != null
		and is_equal_approx(eff0_after, eff0_before) and is_equal_approx(eff1_after, eff1_before))

	var preview_cells: Array[Vector2i] = g._hazards.preview_directed_burst(3, "any", 12345, false, -1, true)
	var rng := RandomNumberGenerator.new()
	rng.state = 12345
	var spawned_n: int = g._hazards.spawn_directed_burst(3, "any", rng, false, -1, true)
	var actual_cells: Array[Vector2i] = []
	for h: Interactable in g._hazards.get_active_hazards():
		actual_cells.append(h.get_cell())
	var match_all: bool = spawned_n == preview_cells.size()
	for c: Vector2i in preview_cells:
		if not actual_cells.has(c):
			match_all = false
	check("P3 spread_targets 预测与实际爆发落点 100% 一致", match_all and spawned_n >= 2)
	g.queue_free()

	# P6/P7 scale_target_with_pumps：>=3 台生效泵单波锁 2 台；2 台仅锁 1 台。
	var pump_params: Dictionary = {
		"kind": "frost", "label": "结霜降效", "action_label": "敲冰",
		"target_count": 1, "scale_target_with_pumps": true, "prefer_outer_edge": false,
		"efficiency_penalty": 0.50, "duration_sec": 14.0, "clear_hold_sec": 1.5,
		"blocked_by_hull_guard": false, "guard_traits": [], "guard_zones": [],
	}
	var g3: Node = _spawn(24506)
	_build_decks(g3, 6, 3)
	var pumps3_ok := true
	for d_idx: int in range(3):
		var cc: FloodSystem.Compartment = _compartment_on_deck(g3, d_idx)
		var p: Vector2i = _place_pump_in_comp(g3, cc)
		if p.x < 0:
			pumps3_ok = false
	var active_pumps_3: int = g3._flood.get_effective_pump_cells().size()
	var sel3: Array[Vector2i] = g3._weather._select_pump_targets_for_params(pump_params, RandomNumberGenerator.new())
	var applied3: int = g3._weather._execute_periodic_chip(WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT, pump_params, "primary")
	var impaired3: int = g3._flood.get_impaired_pump_cells().size()
	check("P6 >=3 台生效泵时 scale_target_with_pumps 单波锁定 2 台",
		pumps3_ok and active_pumps_3 >= 3 and sel3.size() == 2 and applied3 == 2 and impaired3 == 2)
	g3.queue_free()

	var g2: Node = _spawn(24507)
	_build_decks(g2, 6, 2)
	var pumps2_ok := true
	for d_idx2: int in range(2):
		var cc2: FloodSystem.Compartment = _compartment_on_deck(g2, d_idx2)
		var p2: Vector2i = _place_pump_in_comp(g2, cc2)
		if p2.x < 0:
			pumps2_ok = false
	var active_pumps_2: int = g2._flood.get_effective_pump_cells().size()
	var sel2: Array[Vector2i] = g2._weather._select_pump_targets_for_params(pump_params, RandomNumberGenerator.new())
	var applied2: int = g2._weather._execute_periodic_chip(WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT, pump_params, "primary")
	var impaired2: int = g2._flood.get_impaired_pump_cells().size()
	check("P7 仅 2 台生效泵时 scale_target_with_pumps 单波仅锁定 1 台",
		pumps2_ok and active_pumps_2 == 2 and sel2.size() == 1 and applied2 == 1 and impaired2 == 1)
	g2.queue_free()


func _test_a_frozen_and_hygiene() -> void:
	print("[A 冻结文件与硬编码核验]")
	var sha_ok := true
	for rel: String in UNTOUCHED_FROZEN_SHA.keys():
		var full := "res://" + rel
		var actual: String = FileAccess.get_sha256(full)
		if actual != str(UNTOUCHED_FROZEN_SHA[rel]):
			printerr("FROZEN SHA MISMATCH: ", rel, " got=", actual)
			sha_ok = false
	check("A1 7 个未解冻历史冻结文件逐字节不变", sha_ok)
	var reg := WeatherCardRegistry.new()
	reg.load_from_file()
	check("A2 compound_policy.cooldown_days == 1", int(reg.get_compound_policy().get("cooldown_days", -1)) == 1)
	var ws_src: String = FileAccess.get_file_as_string("res://core/weather_system.gd")
	var wr_src: String = FileAccess.get_file_as_string("res://core/weather_card_registry.gd")
	var forbidden: Array[String] = ["dense_fog", "vortex_surge", "cold_snap", "driftwood_algae", "ghost_tide", "calm_swell", "rogue_wave", "thunderstorm", "reef_scrape"]
	var leak_found := false
	for fid: String in forbidden:
		if ws_src.contains(fid) or wr_src.contains(fid):
			leak_found = true
	check("A3 WeatherSystem / WeatherCardRegistry 零正式天气 ID 字面量", not leak_found)
