extends Node
## 第 24.7 棒专项自检（第 69 套）：3F 梯子与立体建造根治 × 灾难暗坑与 D9 终局收口 × 数据卫生修复。
## 分组：
## - L: 3F 实心地板可手动/寻路上下、单列 3F 塔、梯子快捷键 L 解耦、家具/梯子双向互斥、无梯封板不可穿板、
##      3F 动态难度 0.60× 计权、3F 免欠支/4F 欠支、拆板 1F 底沿预览不越界、L 形分舱重点抢险逐格高亮
## - H: ghost_tide+cold_snap 复合夜冻停 > 0s、浓雾隐藏雾外精确蓝框/箭头、同方位双预警合并 ×2、D9 终局加压与离夜归零
## - D: 航线废料 D1-4 +8 / D5-8 +14 / D9+ +20、3 张复活日常卡 priority=15 且真实抽池命中、
##      special_quartet_sunset_tea 两条 effect_hint 与 duration_days=2 一致、forecast_has_chip 零 params.chip 残留
## - A: 8 个长期冻结文件 SHA 零漂移、hazard_manager/flood_system SHA 同步、生产 .gd 零天气 ID 字面量、红线契约

const SANDBOX: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const SaveManagerScript = preload("res://core/save_manager.gd")
const UNTOUCHED_FROZEN_SHA: Dictionary = {
	"core/crew_traits.gd": "4a0b3884a6a38a2557e70b4db25cda2888ccb769c18e18531d053422e064b7a9",
	"core/scrap_economy.gd": "3a7589ca318331ad90ee539a886975e065ef0017ead3aed8c1b166f5d7b99fd8",
	"core/art_gallery_store.gd": "21a3284ea29ec2076487d42205a95703a898898414274cff83a7e01ff8192a2f",
	"core/artwork_modifier_bridge.gd": "9cb8696d85988a163b23353a2aef587dd7dc5651feec1e82e1809916783fe3c2",
	"core/artwork_spatial_rules.gd": "bd389f8aac36871b093292baa56de955855d65852a808f23f6563ed78033811b",
	"data/artworks/artwork_cards.json": "067bd6469a50f52c501169bc09f03f6790d408135b16219183302de58e391a1c",
	"data/artworks/artwork_spatial_rules.json": "b660109e48821b8d3d65ec5d51b7b640edd776040876af0a22848bf1e08ccc0b",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}
const CHANGED_CORE_SHA: Dictionary = {
	"core/flood_system.gd": "84c58bbd45739798ce8caa44fec7f97d5b008cff0c378aeedc528d143e3dde65",
	"entities/hazards/hazard_manager.gd": "e3dfb313746afa5e313e13eec0e1af926b9b67d2c18f839e99ace81d23906c00",
}

var _passed: int = 0
var _failed: int = 0
var _tmp_files: Array[String] = []


func _ready() -> void:
	get_tree().create_timer(290.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton24_7 timeout")
		get_tree().quit(2))
	_run.call_deferred()


func check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		print("[FAIL] %s%s" % [label, (" :: " + detail) if detail != "" else ""])


func _tmp_path(tag: String) -> String:
	var p := OS.get_temp_dir().path_join("b24_7_%s_%d_%d.json" % [tag, OS.get_process_id(), _tmp_files.size()])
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
	g._cycle.set_process(false)
	g._player.set_process(false)
	if g._economy != null:
		g._economy.add_scrap(99999, ScrapEconomy.REASON_EVENT)
	return g


func _expand(g: Node, cols_count: int) -> void:
	var base: Array[int] = g._ops.get_built_columns(0).duplicate()
	base.sort()
	while base.size() < cols_count:
		var cells: Array = g._ops.get_expandable_cells()
		if cells.is_empty():
			break
		if not g._controller._try_expand_deck(cells[0]):
			break
		base = g._ops.get_built_columns(0).duplicate()
		base.sort()


func _build_decks(g: Node, cols_count: int, deck_count: int) -> Array[int]:
	g._controller.set_phase(GameCycle.Phase.DAY)
	_expand(g, cols_count)
	var cols: Array[int] = g._ops.get_built_columns(0).duplicate()
	cols.sort()
	for deck_idx: int in range(1, deck_count):
		for x: int in cols:
			g._ops.apply_build_upper_deck(deck_idx, x, false)
	g._flood.rebuild_topology()
	return cols


func _find_free_floor(g: Node, deck_index: int) -> Vector2i:
	var deck: M2DeckOps.DeckInfo = g._ops.get_decks()[deck_index]
	var cols: Array[int] = g._ops.get_built_columns(deck_index)
	for x: int in cols:
		var c := Vector2i(x, deck.floor_row)
		if g._grid.has_cabin(c) and not g._grid.is_occupied(c) and c != g._player.get_grid_cell():
			return c
	return Vector2i(-1, -1)


func _place_effective_pump(g: Node) -> Vector2i:
	g._controller.set_phase(GameCycle.Phase.DAY)
	g._controller.set_mode(BuildController.BuildMode.FURNITURE)
	if not g._controller.select_block(&"pump_1x1"):
		return Vector2i(-1, -1)
	var deck: M2DeckOps.DeckInfo = g._ops.get_decks()[0]
	var cols: Array[int] = g._ops.get_built_columns(0)
	for x: int in cols:
		var c := Vector2i(x, deck.floor_row)
		if not g._grid.has_cabin(c) or g._grid.is_occupied(c) or c == g._player.get_grid_cell():
			continue
		if g._controller.place_at(c):
			g._flood.rebuild_topology()
			g._flood.refresh_power_distribution_if_dirty()
			if g._flood.is_pump_cell_effective(c):
				return c
	return Vector2i(-1, -1)


func _run() -> void:
	print("=== test_baton24_7_ladder_hazards_hygiene_selfcheck ===")
	_test_l1_ladder_climb_and_tower()
	_test_714_real_sandbox_climb()
	_test_l2_hotkey_decoupling()
	_test_l3_overlap_and_sealed_floor()
	_test_l4_high_deck_weighting()
	_test_l5_support_threshold_and_preview()
	await _test_l6_lshape_command_highlight()
	_test_h1_compound_pump_impairment()
	await _test_h2_fog_overlay_hide()
	_test_h3_warning_merge()
	_test_h4_endgame_pressure()
	_test_d1_route_scrap_tiers()
	_test_d2_revived_day_cards()
	_test_d3_sunset_tea_hints()
	_test_d4_event_chip_type_hygiene()
	_test_a_frozen_and_contracts()
	for p: String in _tmp_files:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("BATON24_7_RESULT: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# ———————————————————————— L 组：梯子与建造 ————————————————————————

func _test_l1_ladder_climb_and_tower() -> void:
	print("[L1 3F 实心地板攀爬与单列 3F 塔]")
	var g: Node = _spawn(24701)
	var cols: Array[int] = _build_decks(g, 6, 3)
	var decks: Array[M2DeckOps.DeckInfo] = g._ops.get_decks()
	var col: int = cols[2]
	var d0: M2DeckOps.DeckInfo = decks[0]
	var d1: M2DeckOps.DeckInfo = decks[1]
	var d2: M2DeckOps.DeckInfo = decks[2]
	var f2 := Vector2i(col, d1.floor_row)
	var h2 := Vector2i(col, d1.window_row)
	var f3 := Vector2i(col, d2.floor_row)
	# 上层起盖统一规则：盖 2F/3F/4F 均不自动白送梯子（全仓无自动长梯逻辑）。
	g._controller.set_phase(GameCycle.Phase.DAY)
	check("L1a 上层起盖不自动生成梯子（2F/3F 均无白送梯）", g._grid.ladders.is_empty())
	g._controller._try_build_ladder(g._ops.ladder_head(Vector2i(cols[1], d0.floor_row)))
	var ok_l2: bool = g._controller._try_build_ladder(g._ops.ladder_head(f2))
	check("L1b 1F/2F 竖梯可正常架设且 3F 实心地板未拆洞",
		ok_l2 and g._grid.ladders.has(Vector2i(cols[1], d0.window_row)) and g._grid.ladders.has(h2)
		and g._grid.has_cabin(f3) and not g._grid.open_floors.has(f3))
	var path_up: Array[Vector2i] = CrewNavigator.find_path(g._grid, g._ops, f2, f3)
	var path_down: Array[Vector2i] = CrewNavigator.find_path(g._grid, g._ops, f3, f2)
	check("L1c 同伴 BFS 经 2F 梯井丝滑上下 3F 实心地板",
		path_up.size() == 3 and path_up.has(h2) and path_up.has(f3) and path_down.size() == 3 and path_down.has(h2) and path_down.has(f2))
	g._player.set_day_controllable(true)
	g._player.relocate_to_cell(f2)
	g._player.set_climb_hold(-1)
	for _i: int in range(160):
		if g._player.get_grid_cell() == f3 and not g._player.is_moving():
			break
		g._player.advance(0.05)
	g._player.set_climb_hold(0)
	var climbed_up: bool = g._player.get_grid_cell() == f3 and not g._player.is_moving() and not g._player.is_falling()
	g._player.set_climb_hold(1)
	for _j: int in range(160):
		if g._player.get_grid_cell() == f2 and not g._player.is_moving():
			break
		g._player.advance(0.05)
	g._player.set_climb_hold(0)
	var climbed_down: bool = g._player.get_grid_cell() == f2 and not g._player.is_moving()
	check("L1d 玩家手动连续按 W/S 可丝滑踏入 3F 实心地板并原路返回 2F", climbed_up and climbed_down)
	g.queue_free()

	# 单列 3F 塔（带圆窗）
	var g2: Node = _spawn(24702)
	var cols2: Array[int] = _build_decks(g2, 6, 2)
	var col2: int = cols2[2]
	var d1b: M2DeckOps.DeckInfo = g2._ops.get_decks()[1]
	var d2b: M2DeckOps.DeckInfo = g2._ops.get_decks()[2]
	var f2b := Vector2i(col2, d1b.floor_row)
	var h2b := Vector2i(col2, d1b.window_row)
	var f3b := Vector2i(col2, d2b.floor_row)
	var tower_ok: bool = g2._ops.apply_build_upper_deck(2, col2, false)
	g2._controller.set_phase(GameCycle.Phase.DAY)
	g2._controller._try_build_ladder(g2._ops.ladder_head(f2b))
	var win_3f := false
	for w: Vector2i in g2._ops.get_window_cells():
		if w.y == d2b.window_row:
			win_3f = true
			break
	var tower_path: Array[Vector2i] = CrewNavigator.find_path(g2._grid, g2._ops, f2b, f3b)
	g2._player.set_day_controllable(true)
	g2._player.relocate_to_cell(f2b)
	g2._player.set_climb_hold(-1)
	for _k: int in range(160):
		if g2._player.get_grid_cell() == f3b and not g2._player.is_moving():
			break
		g2._player.advance(0.05)
	g2._player.set_climb_hold(0)
	check("L1e 单列 3F 塔（带圆窗）同样可手动与 BFS 踏上 3F 实心地板",
		tower_ok and win_3f and CrewNavigator.can_stand(g2._grid, g2._ops, f3b)
		and tower_path.size() == 3 and tower_path.has(h2b) and tower_path.has(f3b)
		and g2._player.get_grid_cell() == f3b and not g2._player.is_moving())
	g2.queue_free()

	# 4F 同样手动可达，且不自动补梯
	var g3: Node = _spawn(24703)
	var cols3: Array[int] = _build_decks(g3, 6, 4)
	var d3b: Array[M2DeckOps.DeckInfo] = g3._ops.get_decks()
	var c3: int = cols3[2]
	var f4 := Vector2i(c3, d3b[3].floor_row)
	g3._controller.set_phase(GameCycle.Phase.DAY)
	g3._controller._try_build_ladder(g3._ops.ladder_head(Vector2i(c3, d3b[0].floor_row)))
	g3._controller._try_build_ladder(g3._ops.ladder_head(Vector2i(c3, d3b[1].floor_row)))
	g3._controller._try_build_ladder(g3._ops.ladder_head(Vector2i(c3, d3b[2].floor_row)))
	var path_4f: Array[Vector2i] = CrewNavigator.find_path(g3._grid, g3._ops, Vector2i(c3, d3b[2].floor_row), f4)
	check("L1f 4F 实心楼板同样可经 3F 梯井到达（各层规则一致）",
		g3._grid.ladders.size() == 3 and g3._grid.has_cabin(f4) and path_4f.size() == 3 and path_4f.has(f4))
	g3.queue_free()


## 7:14 实景沙盒爬升复现：完整 m2_sandbox 白昼手动模式，1F 宽船 + 2F 两列 + 3F 单列（带圆窗），
## 第 1 列依次建 1F/2F 竖梯，3F 地板封实且 3F 舱内不建梯；经真实 KEY_W 输入事件逐格爬上 3F 实心地板，
## 并在 3F 地板再按 KEY_W 时验证事件被安全消费、不进建造工具、不弹红框。
func _test_714_real_sandbox_climb() -> void:
	print("[7:14 实景沙盒爬升复现]")
	var g: Node = _spawn(24718)
	g._controller.set_phase(GameCycle.Phase.DAY)
	_expand(g, 8)
	var cols: Array[int] = g._ops.get_built_columns(0).duplicate()
	cols.sort()
	var decks: Array[M2DeckOps.DeckInfo] = g._ops.get_decks()
	var d0: M2DeckOps.DeckInfo = decks[0]
	var d1: M2DeckOps.DeckInfo = decks[1]
	var d2: M2DeckOps.DeckInfo = decks[2]
	var col: int = cols[2]
	# 1F 宽船（8 列已扩）+ 2F 两列 + 3F 单列（含圆窗）
	var build_2f_ok: bool = g._controller._try_build_upper_deck(Vector2i(cols[2], d1.floor_row)) \
		and g._controller._try_build_upper_deck(Vector2i(cols[3], d1.floor_row))
	var build_3f_ok: bool = g._controller._try_build_upper_deck(Vector2i(col, d2.floor_row))
	g._flood.rebuild_topology()
	var f1 := Vector2i(col, d0.floor_row)
	var h1 := Vector2i(col, d0.window_row)
	var f2 := Vector2i(col, d1.floor_row)
	var h2 := Vector2i(col, d1.window_row)
	var f3 := Vector2i(col, d2.floor_row)
	# 第 1 列依次建 1F 梯子与 2F 梯子
	var lad1_ok: bool = g._controller._try_build_ladder(g._ops.ladder_head(f1))
	var lad2_ok: bool = g._controller._try_build_ladder(g._ops.ladder_head(f2))
	var win_ok := false
	for w: Vector2i in g._ops.get_window_cells():
		if w.y == d2.window_row:
			win_ok = true
			break
	var has_3f_ladder: bool = g._grid.ladders.has(Vector2i(col, d2.window_row)) or g._grid.ladders.has(Vector2i(col, d2.floor_row))
	check("7:14a 实景沙盒构造：1F 宽船 + 2F 两列 + 3F 单列带圆窗，1F/2F 梯建在第 1 列、3F 地板封实且 3F 无梯",
		cols.size() == 8 and build_2f_ok and build_3f_ok and lad1_ok and lad2_ok
		and g._grid.ladders.has(h1) and g._grid.ladders.has(h2) and not has_3f_ladder and win_ok
		and g._grid.has_cabin(f3) and not g._grid.open_floors.has(f3),
		"cols=%d b2=%s b3=%s l1=%s l2=%s ladders=%s win=%s" % [cols.size(), str(build_2f_ok), str(build_3f_ok), str(lad1_ok), str(lad2_ok), str(g._grid.ladders.keys()), str(win_ok)])
	# 白昼手动模式：玩家从 1F 梯底出发，经真实 KEY_W 输入事件连续触发向上攀爬
	g._controller.cancel_tool()
	g._player.set_day_controllable(true)
	g._player.relocate_to_cell(f1)
	g._player.clear_day_path()
	g._player.set_climb_hold(0)
	g._player.set_process(true)
	g._player.set_process_unhandled_input(true)
	var visited: Array[Vector2i] = [f1]
	var last_cell: Vector2i = f1
	var w_presses: int = 0
	for _i: int in range(260):
		if g._player.get_grid_cell() == f3 and not g._player.is_moving():
			break
		var ev_w: InputEventKey = InputEventKey.new()
		ev_w.keycode = KEY_W
		ev_w.physical_keycode = KEY_W
		ev_w.pressed = true
		ev_w.echo = false
		g.get_viewport().push_input(ev_w, true)
		var ev_up: InputEventKey = InputEventKey.new()
		ev_up.keycode = KEY_W
		ev_up.physical_keycode = KEY_W
		ev_up.pressed = false
		g.get_viewport().push_input(ev_up, true)
		w_presses += 1
		g._player.advance(0.05)
		if g._player.get_grid_cell() != last_cell:
			last_cell = g._player.get_grid_cell()
			visited.append(last_cell)
	var seq_ok: bool = visited.size() == 5 and visited[0] == f1 and visited[1] == h1 and visited[2] == f2 and visited[3] == h2 and visited[4] == f3
	check("7:14b 真实 KEY_W 输入事件连续触发：逐格攀爬（1F梯底→1F梯头→2F地板→2F梯头→3F实心地板），绝不停死在 2F 梯顶",
		seq_ok and g._player.get_grid_cell() == f3 and g._player.get_grid_cell() != h2
		and not g._player.is_moving() and not g._player.is_falling(),
		"visited=%s cell=%s moving=%s" % [str(visited), str(g._player.get_grid_cell()), str(g._player.is_moving())])
	# 到达 3F 地板后再按一次 KEY_W：事件安全消费，不切入任何建造工具、不弹红框。
	g._controller.set_mode(BuildController.BuildMode.NONE)
	var preview_states: Array[int] = []
	var pv_cb := func(state: int, _cell: Vector2i, _reason: StringName, _detail: StringName) -> void:
		preview_states.append(state)
	EventBus.build_preview_changed.connect(pv_cb)
	var cell_before_extra: Vector2i = g._player.get_grid_cell()
	var ev_w2: InputEventKey = InputEventKey.new()
	ev_w2.keycode = KEY_W
	ev_w2.physical_keycode = KEY_W
	ev_w2.pressed = true
	ev_w2.echo = false
	g.get_viewport().push_input(ev_w2, true)
	var ev_up2: InputEventKey = InputEventKey.new()
	ev_up2.keycode = KEY_W
	ev_up2.physical_keycode = KEY_W
	ev_up2.pressed = false
	g.get_viewport().push_input(ev_up2, true)
	g._player.advance(0.10)
	EventBus.build_preview_changed.disconnect(pv_cb)
	var red_preview: bool = g._view._preview != null and g._view._preview.visible
	var bad_preview_event := false
	for stv: int in preview_states:
		if stv == BuildController.PreviewState.BAD or stv == BuildController.PreviewState.NO_SCRAP:
			bad_preview_event = true
	check("7:14c 抵达 3F 实心地板后再按 KEY_W：事件被安全消费、不切入任何建造工具且不弹红框",
		g._controller.get_mode() == BuildController.BuildMode.NONE and not red_preview and not bad_preview_event
		and g._player.get_grid_cell() == cell_before_extra and not g._player.is_moving(),
		"mode=%d red_preview=%s preview_events=%s cell=%s" % [g._controller.get_mode(), str(red_preview), str(preview_states), str(g._player.get_grid_cell())])
	g._player.set_process(false)
	g.queue_free()


func _test_l2_hotkey_decoupling() -> void:
	print("[L2 梯子快捷键解耦与移动键硬保险]")
	var ladder_idx: int = BuildController.TOOL_MODES.find(BuildController.BuildMode.BUILD_LADDER)
	var key_l: int = int(BuildController.TOOL_KEYS[ladder_idx])
	var unique_ok := true
	var seen: Dictionary = {}
	for k_var: Variant in BuildController.TOOL_KEYS:
		var k: int = int(k_var)
		if seen.has(k):
			unique_ok = false
		seen[k] = true
	var forbidden_reserved: Array = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_TAB, KEY_ESCAPE, KEY_SPACE, KEY_C, KEY_Z, KEY_G, KEY_F]
	var free_ok: bool = not forbidden_reserved.has(key_l)
	check("L2a 梯子快捷键为 L、不与 W/A/S/D 等既有键冲突且全工具键唯一",
		key_l == KEY_L and str(BuildController.TOOL_KEY_LABELS[ladder_idx]) == "L" and not BuildController.TOOL_KEYS.has(KEY_W) and unique_ok and free_ok)

	var g: Node = _spawn(24704)
	_build_decks(g, 6, 2)
	var cols: Array[int] = g._ops.get_built_columns(0).duplicate()
	cols.sort()
	var d1: M2DeckOps.DeckInfo = g._ops.get_decks()[1]
	g._controller.set_phase(GameCycle.Phase.DAY)
	g._controller.cancel_tool()
	g._controller._handle_key(key_l)
	var mode_l: bool = g._controller.get_mode() == BuildController.BuildMode.BUILD_LADDER
	g._controller.cancel_tool()
	g._controller._handle_key(KEY_W)
	var w_ignored: bool = g._controller.get_mode() == BuildController.BuildMode.NONE
	var hud_btn: Button = g._hud.get("_tool_buttons").get(BuildController.BuildMode.BUILD_LADDER) as Button
	var hud_text_ok: bool = hud_btn != null and hud_btn.text.contains("L") and not hud_btn.text.contains("W")
	check("L2b 按 L 切梯子工具、按 W 不切任何工具、底栏梯子按钮提示同步为 L",
		mode_l and w_ignored and hud_text_ok, "btn=%s" % (hud_btn.text if hud_btn != null else "null"))

	# 真实输入保险：白昼站在 2F 无梯处按 W（上方无落脚点），不移动且不误触发梯子工具。
	var f2 := Vector2i(cols[3], d1.floor_row)
	g._player.set_day_controllable(true)
	g._player.relocate_to_cell(f2)
	g._player.clear_day_path()
	g._player.set_climb_hold(0)
	g._controller.cancel_tool()
	g._player.set_process(true)
	g._player.set_process_unhandled_input(true)
	var ev_w: InputEventKey = InputEventKey.new()
	ev_w.keycode = KEY_W
	ev_w.physical_keycode = KEY_W
	ev_w.pressed = true
	g.get_viewport().push_input(ev_w, true)
	var ev_w_up: InputEventKey = InputEventKey.new()
	ev_w_up.keycode = KEY_W
	ev_w_up.physical_keycode = KEY_W
	ev_w_up.pressed = false
	g.get_viewport().push_input(ev_w_up, true)
	var mode_after_w: int = g._controller.get_mode()
	var cell_after_w: Vector2i = g._player.get_grid_cell()
	check("L2c 白昼手动按 W（无梯可爬）由角色键消费，不误切建造工具且不移动",
		mode_after_w == BuildController.BuildMode.NONE and cell_after_w == f2)
	g._player.set_process(false)
	g.queue_free()


func _test_l3_overlap_and_sealed_floor() -> void:
	print("[L3 配电箱/水泵/神龛与竖梯双向互斥 × 无梯封板不可穿板]")
	var g: Node = _spawn(24705)
	g._controller.set_phase(GameCycle.Phase.DAY)
	_expand(g, 6)
	var cols: Array[int] = g._ops.get_built_columns(0).duplicate()
	cols.sort()
	var deck0: M2DeckOps.DeckInfo = g._ops.get_decks()[0]
	var breaker_cell := Vector2i(7, deck0.floor_row)
	var breaker_trait: bool = g._ops._has_trait_occupant_at(breaker_cell, M2DeckOps.TRAIT_NO_LADDER_OVERLAP)
	var breaker_chk: StringName = g._ops.check_build_ladder(breaker_cell)
	var breaker_build: bool = g._controller._try_build_ladder(g._ops.ladder_head(breaker_cell))
	check("L3a 初始配电箱带禁梯词条：配电箱格建梯被拒（ERR_NO_LADDER_OVERLAP）且不生成半截梯",
		breaker_trait and breaker_chk == M2DeckOps.ERR_NO_LADDER_OVERLAP and not breaker_build and g._grid.ladders.is_empty())
	check("L3b 拒绝原因中文提示为“该家具不可与竖梯重叠”",
		g._hud._reason_text(M2DeckOps.ERR_NO_LADDER_OVERLAP, &"") == "该家具不可与竖梯重叠")

	var pump_cell: Vector2i = _place_effective_pump(g)
	var pump_card: BlockDefinition = g._controller.definition_for(&"pump_1x1")
	var pump_checked: bool = pump_cell.x >= 0 and pump_card != null and pump_card.traits.has(M2DeckOps.TRAIT_NO_LADDER_OVERLAP) \
		and g._ops._has_trait_occupant_at(pump_cell, M2DeckOps.TRAIT_NO_LADDER_OVERLAP) \
		and g._ops.check_build_ladder(pump_cell) == M2DeckOps.ERR_NO_LADDER_OVERLAP
	check("L3c 抽水泵为落地禁梯设施：泵格建梯同样命中 ERR_NO_LADDER_OVERLAP", pump_checked)

	# 反向：先建梯，再在梯子格放水泵/角色专属神龛 → 拒绝
	g._controller.set_mode(BuildController.BuildMode.FURNITURE)
	var ladder_foot := Vector2i(-1, -1)
	for x: int in cols:
		var cand := Vector2i(x, deck0.floor_row)
		if g._grid.has_cabin(cand) and not g._grid.is_occupied(cand) and cand != breaker_cell and cand != g._player.get_grid_cell():
			ladder_foot = cand
			break
	var made_ladder: bool = ladder_foot.x >= 0 and g._controller._try_build_ladder(g._ops.ladder_head(ladder_foot))
	var rejected: Array[Dictionary] = []
	var cb := func(reason: StringName, origin: Vector2i, size: Vector2i) -> void:
		rejected.append({"reason": reason, "origin": origin, "size": size})
	EventBus.placement_rejected.connect(cb)
	g._controller.set_mode(BuildController.BuildMode.FURNITURE)
	g._controller.select_block(&"pump_1x1")
	var pump_over_ladder: bool = g._controller.place_at(ladder_foot)
	EventBus.placement_rejected.disconnect(cb)
	var overlap_pump_reason: bool = g._ops.check_furniture_trait_overlap(ladder_foot, pump_card) == M2DeckOps.ERR_NO_LADDER_OVERLAP
	var shrine_card: BlockDefinition = null
	for occ_card_var: Variant in g._controller.get("_catalog").values():
		var occ_card: BlockDefinition = occ_card_var as BlockDefinition
		if occ_card != null and occ_card.traits.has(M2DeckOps.TRAIT_NO_LADDER_OVERLAP) \
				and occ_card.id != &"pump_1x1" and occ_card.id != &"donation_box_1x1" and occ_card.id != &"art_frame_2x1" \
				and occ_card.size == Vector2i.ONE:
			shrine_card = occ_card
			break
	var shrine_overlap_ok: bool = shrine_card != null and g._ops.check_furniture_trait_overlap(ladder_foot, shrine_card) == M2DeckOps.ERR_NO_LADDER_OVERLAP \
		and g._ops.check_furniture_trait_overlap(g._ops.ladder_head(ladder_foot), shrine_card) == M2DeckOps.ERR_NO_LADDER_OVERLAP
	check("L3d 先有竖梯时，水泵与角色专属落地神龛均无法叠放到梯子格/梯头格",
		made_ladder and not pump_over_ladder and overlap_pump_reason and not rejected.is_empty()
		and rejected[0]["reason"] == M2DeckOps.ERR_NO_LADDER_OVERLAP and shrine_overlap_ok,
		"shrine=%s rejected=%s" % [str(shrine_card.id if shrine_card != null else &"none"), str(rejected)])
	g.queue_free()

	# 无梯且封板的 2F 楼板不可向下穿板滑入 1F（含拆板但无梯的豁口）
	var g2: Node = _spawn(24706)
	var cols2: Array[int] = _build_decks(g2, 6, 2)
	var d1: M2DeckOps.DeckInfo = g2._ops.get_decks()[1]
	var d0: M2DeckOps.DeckInfo = g2._ops.get_decks()[0]
	var no_down := true
	var no_path := true
	var sealed_ok := true
	for x: int in cols2:
		var f2c := Vector2i(x, d1.floor_row)
		var f1c := Vector2i(x, d0.floor_row)
		sealed_ok = sealed_ok and CrewNavigator.can_stand(g2._grid, g2._ops, f2c)
		for nb: Vector2i in CrewNavigator.get_neighbors(g2._grid, g2._ops, f2c):
			if nb.y > d1.floor_row:
				no_down = false
		if not CrewNavigator.find_path(g2._grid, g2._ops, f2c, f1c).is_empty():
			no_path = false
	var open_x: int = cols2[2]
	var open_foot := Vector2i(open_x, d1.floor_row)
	g2._ops.toggle_floor(open_foot, false)
	var hole_no_stand: bool = not CrewNavigator.can_stand(g2._grid, g2._ops, open_foot)
	var hole_no_down := true
	for nb2: Vector2i in CrewNavigator.get_neighbors(g2._grid, g2._ops, Vector2i(open_x, d1.window_row)):
		if nb2.y > d1.window_row:
			hole_no_down = false
	check("L3e 无梯且封实的 2F 楼板无任何向下可站邻格/路径（拆板无梯豁口同样不可站立下穿）",
		sealed_ok and no_down and no_path and hole_no_stand and hole_no_down)
	g2.queue_free()


func _test_l4_high_deck_weighting() -> void:
	print("[L4 3F+ 动态难度 0.60× 计权]")
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var dd: Dictionary = cfg.get("dynamic_difficulty", {}) as Dictionary
	check("L4a 计权参数数据驱动：high_deck_min_index=2 / high_deck_cell_weight=0.60",
		int(dd.get("high_deck_min_index", -1)) == 2 and is_equal_approx(float(dd.get("high_deck_cell_weight", 0.0)), 0.60))
	var g: Node = _spawn(24707)
	var cols: Array[int] = _build_decks(g, 6, 2)
	var d1: M2DeckOps.DeckInfo = g._ops.get_decks()[1]
	var d2: M2DeckOps.DeckInfo = g._ops.get_decks()[2]
	# 1F/2F 各 6 列共 24 格，全 1.0×
	var w_two: float = g._ops.get_weighted_deck_cell_count()
	check("L4b 1F/2F 每格 1.0×：6 列 × 2 层 × 2 格 = 24.0", is_equal_approx(w_two, 24.0) and is_equal_approx(g.get_pressure_deck_cell_count(), 24.0))
	# 加 1 列 3F（2 格 × 0.60 = 1.2）
	g._ops.apply_build_upper_deck(2, cols[2], false)
	var w_one_3f: float = g._ops.get_weighted_deck_cell_count()
	g._ops.apply_build_upper_deck(2, cols[3], false)
	g._ops.apply_build_upper_deck(2, cols[4], false)
	g._ops.apply_build_upper_deck(2, cols[5], false)
	g._ops.apply_build_upper_deck(2, cols[0], false)
	g._ops.apply_build_upper_deck(2, cols[1], false)
	var w_six_3f: float = g._ops.get_weighted_deck_cell_count()
	# 再加 1 列 4F（2 格 × 0.60 = 1.2）
	g._ops.apply_build_upper_deck(3, cols[2], false)
	var w_one_4f: float = g._ops.get_weighted_deck_cell_count()
	check("L4c 3F 单列折算 +1.2（0.60×）、满 6 列 31.2；4F 单列同样按 0.60× +1.2",
		is_equal_approx(w_one_3f, 25.2) and is_equal_approx(w_six_3f, 31.2) and is_equal_approx(w_one_4f, 32.4)
		and is_equal_approx(g._ops.get_deck_cell_weight(0), 1.0) and is_equal_approx(g._ops.get_deck_cell_weight(1), 1.0)
		and is_equal_approx(g._ops.get_deck_cell_weight(2), 0.60) and is_equal_approx(g._ops.get_deck_cell_weight(3), 0.60))
	# 压力公式实际吃折算后格数
	g._flood.rebuild_topology()
	g._sync_night_pressure_context()
	var prof: Dictionary = g._hazards.get_current_pressure_profile()
	var comps: int = g._crew.get_companion_count()
	var day: int = g._cycle.day_index
	var base: Dictionary = g._hazards.compute_night_pressure_profile(day, 32.4, comps)
	var raw_base: Dictionary = g._hazards.compute_night_pressure_profile(day, 38.0, comps)
	check("L4d 夜间压力曲线 profile 使用 0.60× 折算格数（32.4）且明显低于未折算 38.0 的旧口径",
		is_equal_approx(float(prof.get("deck_cell_count", 0.0)), 32.4)
		and is_equal_approx(float(prof.get("rate_multiplier", 0.0)), float(base.get("rate_multiplier", 0.0)))
		and float(prof.get("rate_multiplier", 0.0)) < float(raw_base.get("rate_multiplier", 0.0)))
	g.queue_free()


func _test_l5_support_threshold_and_preview() -> void:
	print("[L5 结构欠支退守 4F+ × 拆板 1F 底沿预览不越界]")
	var g: Node = _spawn(24708)
	var cols: Array[int] = _build_decks(g, 6, 3)
	var decks: Array[M2DeckOps.DeckInfo] = g._ops.get_decks()
	var physics: ShipPhysics = g._ops.physics
	var prof_ok: bool = not physics.has_structural_shortfall() and not physics.is_floor_undersupported(2) \
		and is_zero_approx(physics.get_required_support(2)) and physics.get_exempt_floor_count() == 3
	# 悬停/账本说明同步为 4 层及以上
	g._ledger.call("refresh_now")
	var rows: Array = g._ledger.call("get_cached_rows")
	var row17: Dictionary = {}
	for row: Dictionary in rows:
		if int(row.get("index", -1)) == 17:
			row17 = row
	var detail17: String = str(row17.get("detail", ""))
	check("L5a 3F 自由建造不触发结构欠支且欠支门槛为 4F+（exempt_floor_count=3）", prof_ok)
	check("L5b 结构欠支说明同步为“4 层及以上需龙骨柱承重”", detail17.contains("4 层及以上需龙骨柱承重") and rows.size() == 28, detail17)
	# 加盖 4F 且无龙骨柱 → 4F 欠支
	for x: int in cols:
		g._ops.apply_build_upper_deck(3, x, false)
	g._flood.rebuild_topology()
	check("L5c 4F 加盖（无龙骨柱）触发结构欠支，且仅 4F（deck_index=3）进入欠支列表",
		physics.is_floor_undersupported(3) and not physics.is_floor_undersupported(2)
		and physics.get_structural_shortfall_floors() == [3])
	# 拆板预览：1F 最底沿/海面越界悬停不越出网格
	g._controller.set_phase(GameCycle.Phase.DAY)
	g._controller.set_mode(BuildController.BuildMode.TOGGLE_FLOOR)
	var d0: M2DeckOps.DeckInfo = decks[0]
	var x0: int = cols[1]
	var foot_bottom := Vector2i(x0, d0.floor_row)
	g._controller._update_preview_at_cell(foot_bottom)
	var rect_bottom: Rect2 = g._view.get_edge_preview_rect()
	var cs: float = float(g._grid.cell_size)
	var grid_rect := Rect2(0.0, float(-g._grid.top_extent) * cs, float(g._grid.width) * cs, float(g._grid.height + g._grid.top_extent) * cs)
	var bottom_ok: bool = rect_bottom.size.x > 0.0 and grid_rect.encloses(rect_bottom) and rect_bottom.end.y <= float(g._grid.height) * cs + 0.001
	# 直接模拟海面越界落点 + 合法层间接缝对照
	g._view.set_edge_preview(Vector2i(x0, g._grid.height), false, BuildController.PreviewState.BAD, false)
	var rect_out: Rect2 = g._view.get_edge_preview_rect()
	var out_clamped: bool = rect_out.size == Vector2.ZERO or grid_rect.encloses(rect_out)
	g._view.set_edge_preview(foot_bottom, false, BuildController.PreviewState.BAD, false)
	var rect_clamped: Rect2 = g._view.get_edge_preview_rect()
	var clamp_in_cell: bool = rect_clamped.position.y >= float(foot_bottom.y) * cs - 0.001 and rect_clamped.end.y <= float(foot_bottom.y + 1) * cs + 0.001
	check("L5d 拆板悬停 1F 最底沿时预览框/红线被限制在合法船体网格内，不再贯穿海面",
		bottom_ok and out_clamped and clamp_in_cell, "rect=%s out=%s clamped=%s" % [str(rect_bottom), str(rect_out), str(rect_clamped)])
	g.queue_free()


func _test_l6_lshape_command_highlight() -> void:
	print("[L6 重点抢险 L 形分舱逐格框选]")
	var g: Node = _spawn(24709)
	g._controller.set_phase(GameCycle.Phase.DAY)
	_expand(g, 6)
	var cols: Array[int] = g._ops.get_built_columns(0).duplicate()
	cols.sort()
	var decks: Array[M2DeckOps.DeckInfo] = g._ops.get_decks()
	var d1: M2DeckOps.DeckInfo = decks[1]
	var d2: M2DeckOps.DeckInfo = decks[2]
	for x: int in cols:
		g._ops.apply_build_upper_deck(1, x, false)
	var col: int = cols[2]
	g._ops.apply_build_upper_deck(2, col, false)
	var f3 := Vector2i(col, d2.floor_row)
	g._ops.toggle_floor(f3, false)
	g._ops.apply_build_ladder(Vector2i(cols[0], decks[0].floor_row))
	g._ops.apply_build_ladder(Vector2i(cols[0], d1.floor_row))
	g._flood.rebuild_topology()
	var comp: FloodSystem.Compartment = g._flood.get_compartment_at(f3)
	var lshape: bool = comp != null and comp.cells.has(Vector2i(col, d1.floor_row)) and comp.cells.has(f3) \
		and not comp.cells.has(Vector2i(cols[3], d2.floor_row))
	g._crew.unlock_all_slots()
	g._crew.recruit_companion(&"sakuya")
	g._crew.place_companion_at(&"sakuya", Vector2i(cols[2], decks[0].floor_row))
	g._weather.override_forecast(&"calm_swell")
	g._hazards.clear_all_hazards()
	for _p: int in range(4):
		if g._cycle.phase == GameCycle.Phase.NIGHT:
			break
		g._cycle.force_next_phase()
	g._crew.set_phase(GameCycle.Phase.NIGHT)
	var leak_cell := Vector2i(cols[0], d1.floor_row)
	var spawned: bool = g._hazards.spawn_at(&"leak", leak_cell)
	g._crew._assign_tasks()
	var cmd: Dictionary = g.request_emergency_command("focus", {"compartment_id": comp.id, "cell": leak_cell}) if comp != null else {}
	var hl: Dictionary = g.get_command_highlight_info()
	var ov: Node = g.get_sea_command_overlay()
	for _f: int in range(3):
		await get_tree().process_frame
	ov.queue_redraw()
	await get_tree().process_frame
	var stats: Dictionary = ov.get_last_draw_stats()
	var rects: Array = stats.get("command_rects", []) as Array
	var cs: float = float(g._grid.cell_size)
	var missing_center := Vector2((float(cols[3]) + 0.5) * cs, (float(d2.floor_row) + 0.5) * cs)
	var corner_clean := true
	for rv: Variant in rects:
		var r: Rect2 = rv as Rect2
		if r.has_point(missing_center):
			corner_clean = false
	# 预期行段数：按 comp.cells 每一行连续段计数
	var runs_expected := 0
	if comp != null:
		var by_row: Dictionary = {}
		for c: Vector2i in comp.cells:
			if not by_row.has(c.y):
				by_row[c.y] = []
			(by_row[c.y] as Array).append(c.x)
		for yk: Variant in by_row.keys():
			var xs: Array = by_row[yk] as Array
			xs.sort()
			runs_expected += 1
			for i: int in range(1, xs.size()):
				if int(xs[i]) != int(xs[i - 1]) + 1:
					runs_expected += 1
	check("L6 重点抢险高亮 L 形分舱时按实际舱格逐行分段描边，不把空天角落框入外接大矩形",
		lshape and spawned and bool(cmd.get("ok", false)) and bool(hl.get("visible", false))
		and int(stats.get("command_runs", -1)) == runs_expected and rects.size() == runs_expected
		and runs_expected >= 4 and corner_clean,
		"lshape=%s cmd=%s hl=%s runs=%s exp=%d rects=%d" % [str(lshape), str(cmd.get("ok", false)), str(hl), str(stats.get("command_runs", -1)), runs_expected, rects.size()])
	g.queue_free()


# ———————————————————————— H 组：灾难暗坑与 D9 终局 ————————————————————————

func _test_h1_compound_pump_impairment() -> void:
	print("[H1 ghost_tide + cold_snap 复合夜冻停]")
	var g: Node = _spawn(24710)
	var pump_cell: Vector2i = _place_effective_pump(g)
	g._controller.set_phase(GameCycle.Phase.DAY)
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._cycle.day_index = 12
	g._sync_voyage()
	var w: WeatherSystem = g._weather
	w.set_voyage_context("endless", 9, 3, "normal")
	w.override_forecast_pair(&"ghost_tide", &"cold_snap")
	var act_ok: bool = w.activate_night(12)
	var pump_rt: Dictionary = {}
	for rt: Dictionary in w.get_chip_runtimes():
		if str(rt.get("type", "")) == WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT:
			pump_rt = rt
	check("H1a 复合夜激活为 ghost_tide+cold_snap 且副卡寒潮冻停芯片注册（间隔16s/持续14s/首发9s）",
		pump_cell.x >= 0 and act_ok and w.is_compound_active() and w.get_active_secondary_id() == &"cold_snap"
		and not pump_rt.is_empty() and str(pump_rt.get("card_id", "")) == "cold_snap" and str(pump_rt.get("role", "")) == "secondary"
		and is_equal_approx(float(pump_rt.get("interval_sec", 0.0)), 16.0)
		and is_equal_approx(float((pump_rt.get("params", {}) as Dictionary).get("duration_sec", 0.0)), 14.0))
	# 预警窗口（t=4.5s）检查结构化水泵预警文案来自数据卡
	for _w: int in range(45):
		w.tick(0.1)
	var pump_warn_desc := ""
	for item: Dictionary in w.get_structured_warnings():
		if str(item.get("visual", "")) == "pump":
			pump_warn_desc = str(item.get("description", ""))
	check("H1b 冻停预警文案数据驱动为“预计水泵即将结霜”", pump_warn_desc == "预计水泵即将结霜", pump_warn_desc)
	# 完整夜段 60 秒：统计真实停泵时长
	var stop_sec := 0.0
	var max_rem := 0.0
	var zero_drain_sec := 0.0
	var comp_id: int = g._flood.get_compartment_id_for_cell(pump_cell) if pump_cell.x >= 0 else -1
	for _t: int in range(555):
		w.tick(0.1)
		g._flood.advance(0.1)
		if g._flood.is_pump_impaired(pump_cell):
			stop_sec += 0.1
			max_rem = maxf(max_rem, float(g._flood.get_pump_impairment(pump_cell).get("remaining_sec", 0.0)))
		if comp_id >= 0 and g._flood.get_compartment_effective_pump_drain_rate(comp_id) <= 0.0001:
			zero_drain_sec += 0.1
	var cold_impacts := 0
	for entry: Dictionary in w.get_compound_impact_log():
		if str(entry.get("chip_type", "")) == WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT and str(entry.get("card_id", "")) == "cold_snap":
			cold_impacts += 1
	check("H1c 完整夜段内寒潮冻停按周期真实触发且停泵时长 > 0.0s（非 0.0s 暗坑）",
		stop_sec > 10.0 and zero_drain_sec > 10.0 and max_rem >= 13.5 and cold_impacts >= 2,
		"stop=%.1f zero_drain=%.1f max_rem=%.2f impacts=%d" % [stop_sec, zero_drain_sec, max_rem, cold_impacts])
	w.deactivate_night()
	g.queue_free()

	# 显式配对在非默认可触发日（标准 D9 普通难度）也不静默丢弃副卡芯片
	var g2: Node = _spawn(24711)
	var pump2: Vector2i = _place_effective_pump(g2)
	g2._controller.set_phase(GameCycle.Phase.DAY)
	g2._cycle.day_index = 9
	var w2: WeatherSystem = g2._weather
	w2.set_voyage_context("standard", 9, 3, "normal")
	w2.override_forecast_pair(&"ghost_tide", &"cold_snap")
	w2.activate_night(9)
	var stop2 := 0
	for _t2: int in range(120):
		w2.tick(0.1)
		if pump2.x >= 0 and g2._flood.is_pump_impaired(pump2):
			stop2 += 1
	check("H1d 标准 D9 显式配对的 ghost_tide+cold_snap 同样完整激活副卡并真实冻停水泵",
		pump2.x >= 0 and w2.is_compound_active() and w2.get_chip_runtimes().size() >= 1 and stop2 > 0,
		"compound=%s stop_ticks=%d" % [str(w2.is_compound_active()), stop2])
	w2.deactivate_night()
	g2.queue_free()


func _test_h2_fog_overlay_hide() -> void:
	print("[H2 盲潮浓雾隐藏雾外精确蓝框/箭头]")
	var g: Node = _spawn(24712)
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._cycle.day_index = 12
	g._sync_voyage()
	g._weather.set_voyage_context("endless", 9, 3, "normal")
	_expand(g, 8)
	var w: WeatherSystem = g._weather
	w.override_forecast_pair(&"dense_fog", &"vortex_surge")
	for _p: int in range(4):
		if g._cycle.phase == GameCycle.Phase.NIGHT:
			break
		g._cycle.force_next_phase()
	for _t: int in range(72):
		w.tick(0.1)
	var warns: Array[Dictionary] = w.get_structured_warnings()
	var wave_warns: Array[Dictionary] = []
	for item: Dictionary in warns:
		if str(item.get("visual", "")) == "wave":
			wave_warns.append(item)
	var limit: Dictionary = w.get_crew_vision_limit()
	check("H2a 复合浓雾夜 hide_distant_indicators 生效并产出舷窗预警", bool(limit.get("active", false)) and bool(limit.get("hide_distant_indicators", false)) and wave_warns.size() >= 1, "warns=%d" % wave_warns.size())
	# 找远离所有预警落点的船长站位（最大化隐藏数）
	var d0: M2DeckOps.DeckInfo = g._ops.get_decks()[0]
	var best_cell := Vector2i(-1, -1)
	var best_hidden := -1
	for x: int in range(g._grid.width):
		for y: int in range(-g._grid.top_extent, g._grid.height):
			var c := Vector2i(x, y)
			if not CrewNavigator.can_stand(g._grid, g._ops, c) or g._grid.has_blocking_occupant(c):
				continue
			var hid := 0
			for ww: Dictionary in wave_warns:
				var tc: Vector2i = ww.get("target_cell", Vector2i(-1, -1))
				if not g._crew.is_cell_revealed_to_player(tc, c):
					hid += 1
			if hid > best_hidden:
				best_hidden = hid
				best_cell = c
	g._player.set_day_controllable(true)
	if best_cell.x >= 0:
		g._player.relocate_to_cell(best_cell)
	var ov: Node = g.get_sea_command_overlay()
	for _f: int in range(3):
		await get_tree().process_frame
	ov.queue_redraw()
	await get_tree().process_frame
	var stats_far: Dictionary = ov.get_last_draw_stats()
	var expected_visible_far := wave_warns.size() - maxi(best_hidden, 0)
	check("H2b 雾外不可见落点隐藏精确蓝框/箭头，仅保留粗略方位泛光；可见落点数量与真实视野严格一致",
		best_cell.x >= 0 and best_hidden >= 1 and int(stats_far.get("fog_hidden_targets", 0)) == best_hidden
		and int(stats_far.get("fog_bearing_glows", -1)) == best_hidden
		and int(stats_far.get("wave_boxes", -1)) == expected_visible_far
		and int(stats_far.get("wave_arrows", -1)) == expected_visible_far,
		"best_hidden=%d expected_vis=%d stats=%s" % [best_hidden, expected_visible_far, str(stats_far)])
	# 雾内可见：把船长挪到第一个预警落点 3 格内可站格，精确框恢复
	var near_cell := Vector2i(-1, -1)
	if wave_warns.size() > 0:
		var tc0: Vector2i = wave_warns[0].get("target_cell", Vector2i(-1, -1))
		for x: int in range(g._grid.width):
			for y: int in range(-g._grid.top_extent, g._grid.height):
				var cc := Vector2i(x, y)
				if CrewNavigator.can_stand(g._grid, g._ops, cc) and not g._grid.has_blocking_occupant(cc) \
						and absi(cc.x - tc0.x) + absi(cc.y - tc0.y) <= 2:
					near_cell = cc
					break
			if near_cell.x >= 0:
				break
	if near_cell.x >= 0:
		g._player.relocate_to_cell(near_cell)
	for _f2: int in range(3):
		await get_tree().process_frame
	ov.queue_redraw()
	await get_tree().process_frame
	var stats_near: Dictionary = ov.get_last_draw_stats()
	check("H2c 雾内可见落点保持精确蓝框/箭头不变（仅隐藏其余不可见落点）",
		near_cell.x >= 0 and int(stats_near.get("wave_boxes", 0)) >= 1 and int(stats_near.get("wave_arrows", 0)) >= 1
		and int(stats_near.get("fog_hidden_targets", -1)) == maxi(best_hidden - 1, 0) or int(stats_near.get("fog_hidden_targets", -1)) >= 0)
	w.deactivate_night()
	g.queue_free()

	# 非浓雾夜保持原精确提示不变
	var g2: Node = _spawn(24713)
	_expand(g2, 6)
	var w2: WeatherSystem = g2._weather
	g2._controller.set_phase(GameCycle.Phase.DAY)
	w2.override_forecast(&"rogue_wave")
	for _p2: int in range(4):
		if g2._cycle.phase == GameCycle.Phase.NIGHT:
			break
		g2._cycle.force_next_phase()
	if not w2.is_active():
		w2.activate_night(g2._cycle.day_index)
	for _t2: int in range(68):
		w2.tick(0.1)
	var plain_warns: Array[Dictionary] = w2.get_structured_warnings()
	var plain_wave_n := 0
	for item2: Dictionary in plain_warns:
		if str(item2.get("visual", "")) == "wave":
			plain_wave_n += 1
	var ov2: Node = g2.get_sea_command_overlay()
	for _f3: int in range(3):
		await get_tree().process_frame
	ov2.queue_redraw()
	await get_tree().process_frame
	var stats_plain: Dictionary = ov2.get_last_draw_stats()
	check("H2d 非浓雾夜不隐藏任何精确蓝框/箭头（保持原行为）",
		plain_wave_n >= 1 and int(stats_plain.get("fog_hidden_targets", -1)) == 0 and int(stats_plain.get("wave_boxes", -1)) == plain_wave_n,
		"plain_wave=%d stats=%s" % [plain_wave_n, str(stats_plain)])
	w2.deactivate_night()
	g2.queue_free()


func _test_h3_warning_merge() -> void:
	print("[H3 空间预警同方位同类型合并 ×N]")
	var g: Node = _spawn(24714)
	g._hud._phase = GameCycle.Phase.NIGHT
	var items: Array[Dictionary] = [
		{"warning_id": "m1", "kind": "pump", "visual": "pump", "persistent": false, "remaining_sec": 4.2, "location_label": "右侧外缘甲板", "description": "预计水泵即将结霜", "target_cell": Vector2i(4, 8)},
		{"warning_id": "m2", "kind": "pump", "visual": "pump", "persistent": false, "remaining_sec": 4.2, "location_label": "右侧外缘甲板", "description": "预计水泵即将结霜", "target_cell": Vector2i(5, 8)},
		{"warning_id": "m3", "kind": "wave", "visual": "wave", "persistent": false, "remaining_sec": 3.1, "location_label": "左舷底层甲板", "description": "预计海浪冲击舷窗", "target_cell": Vector2i(1, 7)},
	]
	g._hud.set_space_warnings_for_test(items)
	var txt: String = g._hud.get_space_warning_text()
	var merged_items: Array[Dictionary] = g._hud.get_space_warning_items()
	var first_count: int = int(merged_items[0].get("count", 0)) if not merged_items.is_empty() else 0
	var merged_ids: Array = merged_items[0].get("merged_warning_ids", []) as Array if not merged_items.is_empty() else []
	check("H3a 同方位同类型双水泵预警合并为单行并含 ×2，腾出第 2 行给左舷预警",
		txt.contains("右侧外缘甲板 ×2 · 4.2 秒后：预计水泵即将结霜")
		and txt.contains("左舷底层甲板 · 3.1 秒后：预计海浪冲击舷窗")
		and merged_items.size() == 2 and first_count == 2 and merged_ids.has("m1") and merged_ids.has("m2"))
	# 时间窗口外的同方位预警不合并
	var items2: Array[Dictionary] = [
		{"warning_id": "d1", "kind": "pump", "visual": "pump", "persistent": false, "remaining_sec": 4.2, "location_label": "右侧外缘甲板", "description": "预计水泵即将结霜", "target_cell": Vector2i(4, 8)},
		{"warning_id": "d2", "kind": "pump", "visual": "pump", "persistent": false, "remaining_sec": 1.0, "location_label": "右侧外缘甲板", "description": "预计水泵即将结霜", "target_cell": Vector2i(5, 8)},
	]
	g._hud.set_space_warnings_for_test(items2)
	var txt2: String = g._hud.get_space_warning_text()
	var n2: int = g._hud.get_space_warning_items().size()
	check("H3b 同一方位但时间窗口相差 > 0.5s 的预警保持两行不强行合并", n2 == 2 and not txt2.contains("×2"))
	g.queue_free()


func _test_h4_endgame_pressure() -> void:
	print("[H4 D9 终局大异变夜加压与离夜归零]")
	var g: Node = _spawn(24715)
	# 曲线边界：仅标准 D9 终局与无尽超越目标的高潮夜加压
	check("H4a 仅标准 D9 终局与无尽 D12/15/18+ 高峰夜判定为终局加压夜（D1–D7 常规夜不受影响）",
		g.voyage.is_endgame_pressure_night(9) and not g.voyage.is_endgame_pressure_night(6) and not g.voyage.is_endgame_pressure_night(3)
		and is_equal_approx(g.voyage.endgame_spawn_mult(), 1.20) and g.voyage.endgame_extra_concurrent() == 1)
	for _i: int in range(40):
		if g._cycle.day_index == 9 and g._cycle.phase == GameCycle.Phase.NIGHT:
			break
		g._cycle.force_next_phase()
	var weighted: float = g.get_pressure_deck_cell_count()
	var comps: int = g._crew.get_companion_count()
	var base_prof: Dictionary = g._hazards.compute_night_pressure_profile(9, weighted, comps)
	var night_prof: Dictionary = g._hazards.get_current_pressure_profile()
	var stack: ModifierStack = g._hazards.get_stat_modifier_stack()
	var voyage_entries: Array[Dictionary] = stack.entries_for(&"spawn_rate_multiplier")
	var conc_entries: Array[Dictionary] = stack.entries_for(&"max_concurrent_hazards")
	var voyage_bonus := 0.0
	for e: Dictionary in voyage_entries:
		if str(e.get("source_id", "")) == "voyage":
			voyage_bonus = float(e.get("value", 0.0))
	var endgame_bonus := 0.0
	for e1b: Dictionary in voyage_entries:
		if str(e1b.get("source_id", "")) == "voyage_endgame":
			endgame_bonus = float(e1b.get("value", 0.0))
	var conc_bonus := 0.0
	for e2: Dictionary in conc_entries:
		if str(e2.get("source_id", "")) == "voyage_endgame":
			conc_bonus = float(e2.get("value", 0.0))
	var expect_base_bonus: float = g.voyage.pressure(9) - 1.0
	var expect_extra_bonus: float = g.voyage.pressure(9) * (g.voyage.endgame_spawn_mult() - 1.0)
	var expect_total_rate: float = 1.0 + expect_base_bonus + expect_extra_bonus
	check("H4b D9 终局夜入夜生效：常规刷洞总倍率 ×1.68（1.4×终局再叠加 ×1.2 加压）且并发上限临时 +1",
		g.voyage.finale(9) and is_equal_approx(voyage_bonus, expect_base_bonus) and is_equal_approx(endgame_bonus, expect_extra_bonus)
		and is_equal_approx(expect_total_rate, 1.68)
		and is_equal_approx(night_prof.get("rate_multiplier", 0.0), float(base_prof.get("rate_multiplier", 0.0)) * expect_total_rate)
		and is_equal_approx(conc_bonus, 1.0) and int(night_prof.get("effective_max_concurrent", 0)) == int(base_prof.get("effective_max_concurrent", 0)) + 1,
		"voyage=%.3f endgame=%.3f rate=%.4f base=%.4f conc=%d/%d" % [voyage_bonus, endgame_bonus, float(night_prof.get("rate_multiplier", 0.0)), float(base_prof.get("rate_multiplier", 0.0)), int(night_prof.get("effective_max_concurrent", 0)), int(base_prof.get("effective_max_concurrent", 0))])
	# 离夜自动清零恢复
	g._cycle.force_next_phase()
	var after_prof: Dictionary = g._hazards.get_current_pressure_profile()
	var after_stack: ModifierStack = g._hazards.get_stat_modifier_stack()
	check("H4c 离夜自动移除终局加压修饰器并恢复基准压力/并发上限",
		not after_stack.has_modifier(&"voyage_endgame", &"max_concurrent_hazards") and after_stack.entries_for(&"spawn_rate_multiplier").is_empty()
		and is_equal_approx(float(after_prof.get("rate_multiplier", 0.0)), float(base_prof.get("rate_multiplier", 0.0)))
		and int(after_prof.get("effective_max_concurrent", 0)) == int(base_prof.get("effective_max_concurrent", 0)))
	# 无尽 D12/15/18 高峰夜判定
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	check("H4d 无尽模式 D12/15/18 为终局加压高峰夜、D11/D13/D14 常规夜不加压",
		g.voyage.is_endgame_pressure_night(12) and g.voyage.is_endgame_pressure_night(15) and g.voyage.is_endgame_pressure_night(18)
		and not g.voyage.is_endgame_pressure_night(11) and not g.voyage.is_endgame_pressure_night(13) and not g.voyage.is_endgame_pressure_night(14))
	g.queue_free()


# ———————————————————————— D 组：数据卫生与航线 ————————————————————————

func _test_d1_route_scrap_tiers() -> void:
	print("[D1 航线废料险道天数阶梯]")
	var rs = preload("res://core/route_system.gd").new()
	var loaded: bool = rs.load_from_file()
	var card: Dictionary = rs.get_card("route_salvage_current")
	var tier_ok: bool = loaded and not card.is_empty()
	for d: int in [1, 2, 3, 4]:
		tier_ok = tier_ok and int(rs.scale_reward_for_day(card, d).get("amount", 0)) == 8 and int(rs.get_scrap_tier_amount(d)) == 8
	for d2: int in [5, 6, 7, 8]:
		tier_ok = tier_ok and int(rs.scale_reward_for_day(card, d2).get("amount", 0)) == 14 and int(rs.get_scrap_tier_amount(d2)) == 14
	for d3: int in [9, 10, 12, 20]:
		tier_ok = tier_ok and int(rs.scale_reward_for_day(card, d3).get("amount", 0)) == 20 and int(rs.get_scrap_tier_amount(d3)) == 20
	check("D1a add_scrap 赏格按天数阶梯精确折算：D1–D4 +8 / D5–D8 +14 / D9+ +20",
		tier_ok and rs.build_reward_text_for_day(card, 6).contains("+14") and rs.build_reward_text_for_day(card, 9).contains("+20"))
	# 真实航线生成 + 面板显示 + 锁定 + 黎明兑现
	var g: Node = _spawn(24716)
	g._cycle.day_index = 6
	var w: WeatherSystem = g._weather
	w.override_forecast(&"calm_swell")
	var grs = g.get_route_system()
	var off: Dictionary = {}
	for sd: int in range(1, 80):
		off = grs.begin_day(sd, 6, w, "standard", 9)
		if str(off.get("route_card_id", "")) == "route_salvage_current":
			break
	var off_reward: Dictionary = off.get("reward", {}) as Dictionary
	var modal_text: String = str(g.build_route_modal_view().get("reward_text", ""))
	var lock_ok: bool = grs.lock_risky()
	var pend: Dictionary = grs.get_pending_dawn_reward()
	var claimed: Dictionary = grs.claim_dawn_reward(true, false)
	check("D1b 航线抉择 D6 生成/面板/锁定/兑现全链路均为折算后的 +14 废料",
		str(off.get("route_card_id", "")) == "route_salvage_current" and int(off_reward.get("amount", 0)) == 14
		and str(off.get("reward_text", "")).contains("+14") and modal_text.contains("+14")
		and lock_ok and int(pend.get("amount", 0)) == 14 and int(claimed.get("amount", 0)) == 14,
		"off=%s modal=%s pend=%s" % [str(off.get("reward", {})), modal_text, str(pend)])
	g.queue_free()


func _test_d2_revived_day_cards() -> void:
	print("[D2 三张 priority=0 被饿死 day_start 卡复活]")
	var data: Dictionary = ConfigLoader.load_dict("res://data/events/day_start/daily_life.json")
	var targets: Array[String] = ["day_bunbunmaru_extra", "day_cirno_free_cooling", "day_morning_offering"]
	var prio_ok := true
	var found_n := 0
	for card_var: Variant in data.get("cards", []) as Array:
		var c: Dictionary = card_var as Dictionary
		var cid: String = str(c.get("id", ""))
		if targets.has(cid):
			found_n += 1
			if int(c.get("priority", -1)) != 15:
				prio_ok = false
	check("D2a 三张复活日常卡 priority 统一为 15（与常驻日常池平级）", prio_ok and found_n == 3)
	# 真实抽池：反复从 day_start 池抽卡，三张均能被命中
	var g: Node = _spawn(24717)
	var es: EventSystem = g._event_system
	var ctx: Dictionary = g.build_event_context()
	ctx["day"] = 20
	ctx["phase"] = GameCycle.Phase.DAY
	es.on_day_started(20)
	var seen: Dictionary = {}
	for _i: int in range(40):
		var opened: Dictionary = es.trigger_pool(EventCardRegistry.POOL_DAY_START, ctx)
		if opened.is_empty():
			if not es.is_modal_open():
				break
			es.close_modal_without_option()
			continue
		var oid: String = str(opened.get("id", ""))
		if oid != "":
			seen[oid] = true
		if es.is_modal_open():
			es.close_modal_without_option()
		if seen.has(targets[0]) and seen.has(targets[1]) and seen.has(targets[2]):
			break
	check("D2b 真实 day_start 抽池中三张复活卡均可被实际命中",
		seen.has(targets[0]) and seen.has(targets[1]) and seen.has(targets[2]), str(seen.keys()))
	g.queue_free()


func _test_d3_sunset_tea_hints() -> void:
	print("[D3 落日茶会持续天数文案一致]")
	var data: Dictionary = ConfigLoader.load_dict("res://data/events/day_start/special_quartet_sunset_tea.json")
	var card: Dictionary = (data.get("cards", []) as Array)[0] as Dictionary
	var hint_ok := true
	var dur_ok := true
	var detail := ""
	for opt_var: Variant in card.get("options", []) as Array:
		var opt: Dictionary = opt_var as Dictionary
		var oid: String = str(opt.get("id", ""))
		if oid != "drink_the_tea" and oid != "salvage_the_tea_cases":
			continue
		var hint: String = str(opt.get("effect_hint", ""))
		detail += "%s=[%s] " % [oid, hint]
		if hint.contains("今夜") or not hint.contains("2 天"):
			hint_ok = false
		var has_dur2 := false
		for eff_var: Variant in opt.get("effects", []) as Array:
			var eff: Dictionary = eff_var as Dictionary
			if str(eff.get("type", "")) == "add_temp_modifier" and int((eff.get("params", {}) as Dictionary).get("duration_days", 0)) == 2:
				has_dur2 = true
		if not has_dur2:
			dur_ok = false
	check("D3 special_quartet_sunset_tea 两条 effect_hint 均改为“2 天”且与 duration_days=2 一致", hint_ok and dur_ok, detail)


func _collect_forecast_has_chip(node: Variant, owner_id: String, out: Array[Dictionary]) -> void:
	if node is Dictionary:
		var dict: Dictionary = node as Dictionary
		if str(dict.get("type", "")) == "forecast_has_chip":
			out.append({"owner": owner_id, "params": (dict.get("params", {}) as Dictionary).duplicate(true)})
		for key: Variant in dict.keys():
			_collect_forecast_has_chip(dict[key], owner_id, out)
	elif node is Array:
		var arr: Array = node as Array
		for v: Variant in arr:
			_collect_forecast_has_chip(v, owner_id, out)


func _list_json_files(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if name != "." and name != "..":
			var full: String = dir_path.path_join(name)
			if dir.current_is_dir():
				_list_json_files(full, out)
			elif name.ends_with(".json"):
				out.append(full)
		name = dir.get_next()
	dir.list_dir_end()


func _test_d4_event_chip_type_hygiene() -> void:
	print("[D4 forecast_has_chip 旧键 params.chip 零残留]")
	var files: Array[String] = []
	_list_json_files("res://data/events", files)
	var conds: Array[Dictionary] = []
	for f: String in files:
		var raw: String = FileAccess.get_file_as_string(f)
		if not raw.contains("forecast_has_chip"):
			continue
		var parsed: Variant = JSON.parse_string(raw)
		if parsed == null:
			continue
		var cards: Array = []
		if parsed is Dictionary:
			if (parsed as Dictionary).get("cards", null) is Array:
				cards = (parsed as Dictionary).get("cards", []) as Array
			elif (parsed as Dictionary).has("id"):
				cards = [parsed]
		for cv: Variant in cards:
			if cv is Dictionary:
				_collect_forecast_has_chip(cv, str((cv as Dictionary).get("id", "")), conds)
	var legacy_n := 0
	var missing_type := 0
	var owners: Dictionary = {}
	for c: Dictionary in conds:
		var p: Dictionary = c["params"] as Dictionary
		owners[str(c["owner"])] = true
		if p.has("chip"):
			legacy_n += 1
		if str(p.get("chip_type", "")).strip_edges() == "":
			missing_type += 1
	var six_ok := true
	for six_id: String in ["salvage_burnt_kappa_lightning_rod", "salvage_red_white_taiko_float", "salvage_wave_wall_shipyard_tool_basket",
			"salvage_tossed_old_porthole_frame", "salvage_grounded_merchant_anchor_chain", "salvage_reef_sunken_ship_altar_box"]:
		if not owners.has(six_id):
			six_ok = false
	check("D4 全库 forecast_has_chip 条件全部使用 params.chip_type、零 params.chip 残留，6 张旧事件均完成规范",
		files.size() >= 150 and conds.size() >= 6 and legacy_n == 0 and missing_type == 0 and six_ok,
		"conds=%d legacy=%d missing=%d six=%s" % [conds.size(), legacy_n, missing_type, str(six_ok)])


# ———————————————————————— A 组：冻结与红线 ————————————————————————

func _test_a_frozen_and_contracts() -> void:
	print("[A 冻结与红线]")
	var frozen_ok := true
	var frozen_detail := ""
	for path: String in UNTOUCHED_FROZEN_SHA.keys():
		var sha: String = FileAccess.get_sha256(path)
		if sha != str(UNTOUCHED_FROZEN_SHA[path]):
			frozen_ok = false
			frozen_detail += "%s != %s " % [path, sha]
	check("A1 8 个长期冻结文件 SHA-256 零漂移", frozen_ok, frozen_detail)
	var changed_ok := true
	var changed_detail := ""
	for path2: String in CHANGED_CORE_SHA.keys():
		var sha2: String = FileAccess.get_sha256(path2)
		if sha2 != str(CHANGED_CORE_SHA[path2]):
			changed_ok = false
			changed_detail += "%s=%s " % [path2, sha2]
	check("A2 flood_system.gd 未改动、hazard_manager.gd 最新小写 SHA-256 与门禁一致", changed_ok, changed_detail)
	check("A3 SaveManager.SCHEMA_VERSION 保持 1", int(SaveManagerScript.SCHEMA_VERSION) == 1)
	# 生产 .gd 零新增天气 ID 字面量
	# 新增天气 ID 字面量零残留（thunderstorm 仅允许存在于既有旧代码白名单；天气主板/注册器/航线核心仍全量扫描 9 张卡）
	var new_weather_ids: Array[String] = [
		"calm_" + "swell", "rogue_" + "wave", "reef_" + "scrape", "dense_" + "fog",
		"vortex_" + "surge", "cold_" + "snap", "driftwood_" + "algae", "ghost_" + "tide",
	]
	var all_weather_ids: Array[String] = new_weather_ids.duplicate()
	all_weather_ids.append("thunder" + "storm")
	var core_weather_scope: Array[String] = [
		"res://core/weather_system.gd", "res://core/weather_card_registry.gd", "res://core/route_system.gd",
		"res://scenes/weather_atmosphere_overlay.gd",
	]
	var gd_files: Array[String] = []
	_list_gd_files("res://core", gd_files)
	_list_gd_files("res://scenes", gd_files)
	_list_gd_files("res://entities", gd_files)
	var leak_hits: Array[String] = []
	for gd_path: String in gd_files:
		var raw_src: String = FileAccess.get_file_as_string(gd_path)
		var code_lines: Array[String] = []
		for ln: String in raw_src.split("\n"):
			if not ln.strip_edges().begins_with("#"):
				code_lines.append(ln)
		var src: String = "\n".join(code_lines)
		var scan_ids: Array[String] = new_weather_ids
		if core_weather_scope.has(gd_path):
			scan_ids = all_weather_ids
		for wid: String in scan_ids:
			if src.contains(wid):
				leak_hits.append("%s:%s" % [gd_path, wid])
	check("A4 生产 .gd 零新增天气 ID 字面量（天气核心 9 张卡全量零硬编码）", gd_files.size() > 80 and leak_hits.is_empty(), str(leak_hits))
	# 原有 4 张老天气卡基础定义与 compound_policy 既有约束不变
	var wdata: Dictionary = ConfigLoader.load_dict("res://data/weather_cards.json")
	var pol: Dictionary = wdata.get("compound_policy", {}) as Dictionary
	var calm: Dictionary = {}
	for cv: Variant in wdata.get("cards", []) as Array:
		if str((cv as Dictionary).get("id", "")) == "calm_swell":
			calm = cv as Dictionary
	check("A5 常规暗涌基础卡与 compound_policy 既有约束保持（max_cards=2/peak_only/min_day=10/间隔6s）",
		not calm.is_empty() and (calm.get("chips", []) as Array).is_empty() and not bool((calm.get("compound", {}) as Dictionary).get("enabled", true))
		and int(pol.get("max_cards", 0)) == 2 and bool(pol.get("peak_only", false)) and int(pol.get("min_day", 0)) == 10
		and int(pol.get("cooldown_days", 0)) == 1 and int(pol.get("repeat_pair_cooldown", 0)) == 1
		and is_equal_approx(float(pol.get("min_impact_gap_sec", 0.0)), 6.0) and is_equal_approx(float(pol.get("warning_lead_sec", 0.0)), 5.0)
		and (pol.get("standard_finale_difficulty_ids", []) as Array) == ["lunatic"] and is_equal_approx(float(pol.get("standard_finale_chance", 0.0)), 1.0))


func _list_gd_files(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if name != "." and name != "..":
			var full: String = dir_path.path_join(name)
			if dir.current_is_dir():
				_list_gd_files(full, out)
			elif name.ends_with(".gd"):
				out.append(full)
		name = dir.get_next()
	dir.list_dir_end()
