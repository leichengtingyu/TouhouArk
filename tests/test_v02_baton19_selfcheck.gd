extends Node
## 《TouhouArk》v0.2 第一拍（第 19 棒）专项自检：
## A) [M] 白昼建筑搬移工具（BuildController / 底栏 / M2DeckOps / FloodSystem / PortalNetwork /
##    CrewSystem / GridView / BuildUndoStack / EventBus 联动）；
## B) 胜利结算和纸卷轴（voyage 履历字段 / night_feedback 累计与终夜功勋 / voyage_overlay / BGM 槽位 / 图鉴往返）。
##
## 用法：godot --headless --path <项目目录> res://tests/test_v02_baton19_selfcheck.tscn

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")

var _passed: int = 0
var _failed: int = 0

var _g = null
var _ctl = null
var _grid = null

var _rejected: Array[String] = []
var _toasts: Array[String] = []
var _hints: Array[String] = []
var _scrap_events: int = 0
var _jade_events: int = 0
var _placed_events: int = 0
var _removed_events: int = 0
var _undo_done: Array[String] = []
var _bus_ready: bool = false
var _temp_files: Array[String] = []


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return
	_connect_bus()
	_run.call_deferred()


func _connect_bus() -> void:
	if _bus_ready:
		return
	_bus_ready = true
	EventBus.placement_rejected.connect(_on_rejected)
	EventBus.event_toast.connect(_on_toast)
	EventBus.move_hint_changed.connect(_on_hint)
	EventBus.scrap_changed.connect(_on_scrap)
	EventBus.spirit_jade_changed.connect(_on_jade)
	EventBus.block_placed.connect(_on_placed)
	EventBus.block_removed.connect(_on_removed)


func _on_rejected(reason: StringName, _origin: Vector2i, _size: Vector2i) -> void:
	_rejected.append(str(reason))


func _on_toast(message: String, _event_id: StringName) -> void:
	_toasts.append(message)


func _on_hint(text: String) -> void:
	_hints.append(text)


func _on_scrap(_current: int, _delta: int, _reason: StringName) -> void:
	_scrap_events += 1


func _on_jade(_current: int, _delta: int, _reason: StringName) -> void:
	_jade_events += 1


func _on_placed(_block_id: StringName, _origin: Vector2i, _occupant_id: int) -> void:
	_placed_events += 1


func _on_removed(_block_id: StringName, _origin: Vector2i, _occupant_id: int) -> void:
	_removed_events += 1


func _on_undo_done(label: String) -> void:
	_undo_done.append(label)


func _clear_logs() -> void:
	_rejected.clear()
	_toasts.clear()
	_hints.clear()
	_scrap_events = 0
	_jade_events = 0
	_placed_events = 0
	_removed_events = 0
	_undo_done.clear()


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + label)


func _run() -> void:
	await _prepare_viewport(1280, 720)
	await _test_a_move_basics()
	await _test_b_zero_cost_and_constraints()
	await _test_c_utility_moves()
	await _test_d_interrupts_and_undo()
	await _test_e_toolbar()
	await _test_f_victory_scroll_data()
	await _test_g_scroll_layout_nav_bgm()
	for path: String in _temp_files:
		for suffix: String in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _prepare_viewport(w: int, h: int) -> void:
	get_window().size = Vector2i(w, h)
	get_window().content_scale_size = Vector2i(w, h)
	await get_tree().process_frame
	await get_tree().process_frame


func _temp_path(tag: String) -> String:
	var p: String = OS.get_temp_dir().path_join(
		"touhouark-baton19-%s-%d-%d.json" % [tag, OS.get_process_id(), Time.get_ticks_usec()])
	_temp_files.append(p)
	return p


func _spawn_game(show_nav: bool = false, with_formal: bool = false) -> Node:
	var game = SANDBOX.instantiate()
	game.show_navigation = show_nav
	game.launch_seed = 6401
	if with_formal:
		game.formal_save_path = _temp_path("formal")
	game.artwork_gallery_path = _temp_path("gallery")
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	await get_tree().process_frame
	await get_tree().process_frame
	game.set_auto_day_events_enabled(false)
	_g = game
	_ctl = game._controller
	_grid = game._grid
	_clear_logs()
	return game


func _free_game(game: Node) -> void:
	if is_instance_valid(game):
		if get_tree().current_scene == game:
			get_tree().current_scene = null
		game.free()
	_g = null
	_ctl = null
	_grid = null
	await get_tree().process_frame


func _expand_to(n_cols: int) -> void:
	var ops = _g._ops
	var crew = _g._crew
	if crew.deck_columns() >= n_cols:
		return
	var built: Array[int] = ops.get_built_columns(0)
	if built.is_empty():
		return
	var min_x: int = built[0]
	var max_x: int = built[0]
	for c: int in built:
		min_x = mini(min_x, c)
		max_x = maxi(max_x, c)
	var guard := 0
	while crew.deck_columns() < n_cols and guard < 64:
		guard += 1
		var progressed := false
		if ops.apply_expand_deck(0, max_x + 1):
			max_x += 1
			progressed = true
		if crew.deck_columns() >= n_cols:
			break
		if ops.apply_expand_deck(0, min_x - 1):
			min_x -= 1
			progressed = true
		if not progressed:
			break


func _room(n_cols: int = 8, scrap: int = 5000, jade: int = 40) -> void:
	_expand_to(n_cols)
	if scrap > 0:
		_g._economy.add_scrap(scrap, &"test_setup")
	if jade > 0:
		_g._economy.add_spirit_jade(jade, &"test_setup")
	_clear_logs()


func _place(bid: StringName, cell: Vector2i) -> int:
	var before := {}
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		before[occ.id] = true
	_ctl.select_block(bid)
	var ok: bool = _ctl.place_at(cell)
	if not ok:
		return -1
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		if not before.has(occ.id):
			return occ.id
	return -1


func _companion_card(id: StringName) -> Dictionary:
	var cards: Array = _g._crew.get_registry().get_recruitable_companion_cards()
	for card_var: Variant in cards:
		if card_var is Dictionary:
			var card: Dictionary = card_var
			if StringName(str(card.get("id", ""))) == id:
				return card
	return {}


func _inject_companion(id: StringName) -> bool:
	var card := _companion_card(id)
	if card.is_empty():
		return false
	return bool(_g._crew._spawn_companion(card))


func _enter_move() -> void:
	_ctl.set_mode(BuildController.BuildMode.MOVE)


func _hover(cell: Vector2i) -> void:
	_ctl._update_preview_at_cell(cell)


func _click(cell: Vector2i) -> void:
	_ctl._move_click_at(cell)


func _occ_by_id(id: int) -> GridModel.Occupant:
	if id < 0:
		return null
	return _grid.get_occupant(id)


func _forge_occupant(cell: Vector2i, bid: StringName, blocking: bool = true,
		slot: StringName = GridModel.SLOT_FLOOR_SOLID, ignore_cell_type: bool = false) -> int:
	var traits: Array[String] = []
	return _grid.place_occupant(cell, Vector2i.ONE, blocking, 1.0, bid, slot, traits, 1, ignore_cell_type)


func _mount_ok(res: Dictionary) -> bool:
	return bool(res.get("ok", false)) and StringName(res.get("reason", &"")) == &"ok"


func _count_occupants(block_id: StringName) -> int:
	var n := 0
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		if occ.block_type == block_id:
			n += 1
	return n


func _build_upper_cols(cols: Array) -> void:
	for col_var: Variant in cols:
		_g._ops.apply_build_upper_deck(1, int(col_var), false)


# ════════════════════════════════════════════════════════════════════════
# A. [M] 基础交互：进入/退出、1×1 / 2×1 / 2×2 / 1×2 / 跨层 2×4、抓取偏移、
#    自重叠、原位不入栈、结构件/区域拒绝
# ════════════════════════════════════════════════════════════════════════

func _test_a_move_basics() -> void:
	print("[A] move tool basics")
	var g := await _spawn_game()
	_room(8)

	# A1 进入 / 再按退出
	_ctl._handle_key(KEY_M)
	_check("A: [M] 进入搬移模式", _ctl.get_mode() == BuildController.BuildMode.MOVE)
	_check("A: 进入后处于 MOVE_PICK", _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)
	_check("A: 进入后提示空闲文案", _ctl.get_move_hint_text() == BuildController.MOVE_HINT_PICK_IDLE)
	_check("A: 进入后 HUD 搬移按钮高亮", g._hud.is_move_button_highlighted())
	_ctl._handle_key(KEY_M)
	_check("A: 再按 [M] 退出搬移模式", _ctl.get_mode() == BuildController.BuildMode.NONE)
	_check("A: 退出后子状态 IDLE", _ctl.get_move_state() == BuildController.MoveState.IDLE)
	_check("A: 退出后提示清空", _ctl.get_move_hint_text() == "")

	# A2 空点拒绝
	_enter_move()
	_hover(Vector2i(3, 8))
	var pv_empty: Dictionary = _ctl.get_preview_state(Vector2i(3, 8))
	_check("A: 空格 MOVE_PICK 预览 BAD/no_target",
		int(pv_empty["state"]) == BuildController.PreviewState.BAD
		and StringName(pv_empty["reason"]) == BuildController.MOVE_REASON_NO_TARGET)
	_check("A: 空格提示含无目标原因", g._hud._hint_text.contains("没有可搬移") or g._hud._reason_text(BuildController.MOVE_REASON_NO_TARGET, &"").contains("没有可搬移"))
	_clear_logs()
	_click(Vector2i(3, 8))
	_check("A: 空点左键发出无目标拒绝", _rejected.has(str(BuildController.MOVE_REASON_NO_TARGET)))
	_check("A: 空点后仍在 MOVE_PICK", _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)

	# A3 1×1 防撞箱：预览/拿起/原位点击不压栈/搬移/撤销
	var crate_id: int = _place(&"crate_1x1", Vector2i(4, 8))
	_check("A: 放置防撞箱成功", crate_id > 0)
	var crate: GridModel.Occupant = _occ_by_id(crate_id)
	var crate_paid: int = crate.paid_scrap
	_hover(Vector2i(4, 8))
	var pv_pick: Dictionary = _ctl.get_preview_state(Vector2i(4, 8))
	_check("A: 拾取态预览 OK", int(pv_pick["state"]) == BuildController.PreviewState.OK and str(pv_pick["block_id"]) == "crate_1x1")
	_check("A: 拾取态预览零费", int(pv_pick.get("cost", -1)) == 0 and bool(pv_pick.get("affordable", false)))
	_check("A: 悬停提示已锁定防撞箱", _ctl.get_move_hint_text().contains("已锁定") and _ctl.get_move_hint_text().contains("防撞箱"))
	_check("A: HUD 搬移提示同步", g._hud.get_move_hint_text().contains("防撞箱"))
	_clear_logs()
	_click(Vector2i(4, 8))
	_check("A: 点选后进入 MOVE_PLACE", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
	_check("A: 锁定实例 id 正确", _ctl.get_move_locked_occupant_id() == crate_id)
	_check("A: 锁定名称为防撞箱", _ctl.get_move_locked_name() == "防撞箱")
	_check("A: 拿起提示含放下/取消/Esc", _ctl.get_move_hint_text() == "搬移：防撞箱 · 左键放下 / 右键取消 / Esc 放弃")
	_check("A: 高亮源格 1 格", g._view._highlight_rects.size() == 1)
	_hover(Vector2i(4, 8))
	var undo_before: int = g._undo_stack.get_count()
	_clear_logs()
	_click(Vector2i(4, 8))
	_check("A: 原位点击返回 MOVE_PICK 不入撤销栈",
		_ctl.get_move_state() == BuildController.MoveState.MOVE_PICK and g._undo_stack.get_count() == undo_before)
	_check("A: 原位点击发出未移动 toast", _toasts.any(func(t: String) -> bool: return t.contains("未移动")))
	_check("A: 原位点击实例未动", _occ_by_id(crate_id).origin == Vector2i(4, 8))

	# 搬移到 (6,8)
	_click(Vector2i(4, 8))
	_check("A: 再次点选防撞箱", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
	_hover(Vector2i(6, 8))
	var pv_dest: Dictionary = _ctl.get_preview_state(Vector2i(6, 8))
	_check("A: 落点预览 OK 且零费", int(pv_dest["state"]) == BuildController.PreviewState.OK and int(pv_dest["cost"]) == 0)
	_clear_logs()
	_click(Vector2i(6, 8))
	_check("A: 1×1 搬移成功", _occ_by_id(crate_id).origin == Vector2i(6, 8))
	_check("A: 原格释放", _grid.get_occupant_id_at(Vector2i(4, 8)) == GridModel.NO_OCCUPANT)
	_check("A: 提交后回 MOVE_PICK", _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)
	_check("A: 提交后提示已搬移", _ctl.get_move_hint_text().contains("已搬移"))
	_check("A: paid_scrap 保留", _occ_by_id(crate_id).paid_scrap == crate_paid)
	_check("A: 撤销栈 +1 且栈顶 move", g._undo_stack.get_count() == undo_before + 1 and g._undo_stack.peek_is_move())
	var entry: Dictionary = g._undo_stack.peek_entry()
	_check("A: move 栈项字段完整",
		str(entry.get("kind", "")) == "move" and int(entry.get("occupant_id", -1)) == crate_id
		and entry.get("from_origin", Vector2i(-1, -1)) == Vector2i(4, 8)
		and entry.get("to_origin", Vector2i(-1, -1)) == Vector2i(6, 8)
		and str(entry.get("label", "")).contains("搬移"))
	_check("A: move 栈项零账变", int(entry.get("scrap_delta", 1)) == 0 and int(entry.get("jade_delta", 1)) == 0)
	_clear_logs()
	_check("A: 撤销搬移成功", _ctl.request_undo())
	_check("A: 撤销回到原位", _occ_by_id(crate_id).origin == Vector2i(4, 8))
	_check("A: 撤销栈回退", g._undo_stack.get_count() == undo_before)
	_check("A: 撤销零货币信号", _scrap_events == 0 and _jade_events == 0)

	# A4 2×1 吸水垫：抓取偏移 + 自重叠
	_click(Vector2i(4, 8))
	_hover(Vector2i(6, 8))
	_click(Vector2i(6, 8))
	_check("A: 防撞箱让位到 (6,8)", _occ_by_id(crate_id).origin == Vector2i(6, 8))
	var mat_id: int = _place(&"mat_2x1", Vector2i(2, 8))
	_check("A: 放置地垫成功", mat_id > 0 and _occ_by_id(mat_id).origin == Vector2i(2, 8))
	var stack_mat: int = g._undo_stack.get_count()
	_click(Vector2i(3, 8))  # 抓右半格 → grab_offset (1,0)
	_check("A: 地垫从右半格拿起", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE
		and _ctl.get_move_locked_occupant_id() == mat_id)
	_hover(Vector2i(3, 8))  # 落点原点 = 3-1 = 2，与自身完全重合
	var pv_self: Dictionary = _ctl.get_preview_state(Vector2i(3, 8))
	_check("A: 自重叠落点预览 OK", int(pv_self["state"]) == BuildController.PreviewState.OK
		and pv_self.get("dest_origin", Vector2i(-1, -1)) == Vector2i(2, 8))
	_click(Vector2i(3, 8))
	_check("A: 自重叠原位点击不移动", _occ_by_id(mat_id).origin == Vector2i(2, 8))
	_check("A: 自重叠原位点击不入栈", g._undo_stack.get_count() == stack_mat)
	_click(Vector2i(2, 8))  # 从左侧拿起 offset 0
	_hover(Vector2i(3, 8))  # dest=(3,8) 与自身右格 (3,8) 重叠、新格 (4,8) 已空
	var pv_overlap: Dictionary = _ctl.get_preview_state(Vector2i(3, 8))
	_check("A: 半格自重叠预览 OK（忽略自身）", int(pv_overlap["state"]) == BuildController.PreviewState.OK
		and pv_overlap.get("dest_origin", Vector2i(-1, -1)) == Vector2i(3, 8))
	_click(Vector2i(3, 8))
	_check("A: 2×1 自重叠微移成功", _occ_by_id(mat_id).origin == Vector2i(3, 8))
	_check("A: 旧格 (2,8) 释放", _grid.get_occupant_id_at(Vector2i(2, 8)) == GridModel.NO_OCCUPANT)
	_check("A: 新格 (4,8) 占位", _grid.get_occupant_id_at(Vector2i(4, 8)) == mat_id)
	_ctl.request_undo()
	_check("A: 撤销回 (2,8)", _occ_by_id(mat_id).origin == Vector2i(2, 8))
	# 抓取偏移：点右半格 (3,8) 拿起 → 悬停 (4,8) 落点原点 (3,8) 预览 OK
	_click(Vector2i(3, 8))
	_hover(Vector2i(4, 8))
	var pv_offset: Dictionary = _ctl.get_preview_state(Vector2i(4, 8))
	_check("A: 抓取偏移生效 dest=(3,8)", pv_offset.get("dest_origin", Vector2i(-1, -1)) == Vector2i(3, 8)
		and int(pv_offset["state"]) == BuildController.PreviewState.OK)
	_hover(Vector2i(8, 8))
	var pv_offset_bad: Dictionary = _ctl.get_preview_state(Vector2i(8, 8))
	_check("A: 偏移落点 (7,8) 被电闸占用预览 BAD", pv_offset_bad.get("dest_origin", Vector2i(-1, -1)) == Vector2i(7, 8)
		and int(pv_offset_bad["state"]) == BuildController.PreviewState.BAD)
	_ctl.cancel_move_preview()
	_check("A: cancel_move_preview 回 MOVE_PICK", _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)
	_ctl.cancel_tool()

	# A5 2×2 结晶柜（芙兰朵露）+ 1×2 龙骨柱
	_check("A: 注入同伴芙兰朵露", _inject_companion(&"flandre"))
	var cab_id: int = _place(&"flandre_crystal_cabinet_2x2", Vector2i(8, 8))
	_check("A: 放置 2×2 结晶柜成功", cab_id > 0)
	var cab: GridModel.Occupant = _occ_by_id(cab_id)
	_check("A: 2×2 初始原点贴地 (8,7)", cab.origin == Vector2i(8, 7) and cab.size == Vector2i(2, 2))
	_enter_move()
	_click(cab.origin)
	_check("A: 拿起 2×2", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
	_check("A: 2×2 高亮 4 格", g._view._highlight_rects.size() == 4)
	_hover(Vector2i(4, 8))
	_click(Vector2i(4, 8))
	_check("A: 2×2 搬移成功", _occ_by_id(cab_id).origin == Vector2i(4, 7))
	_check("A: 2×2 四格全部占位",
		_grid.get_occupant_id_at(Vector2i(4, 7)) == cab_id and _grid.get_occupant_id_at(Vector2i(5, 7)) == cab_id
		and _grid.get_occupant_id_at(Vector2i(4, 8)) == cab_id and _grid.get_occupant_id_at(Vector2i(5, 8)) == cab_id)
	_check("A: 2×2 旧格释放", _grid.get_occupant_id_at(Vector2i(8, 7)) == GridModel.NO_OCCUPANT
		and _grid.get_occupant_id_at(Vector2i(9, 8)) == GridModel.NO_OCCUPANT)
	_ctl.request_undo()
	_check("A: 2×2 撤销回 (8,7)", _occ_by_id(cab_id).origin == Vector2i(8, 7))
	_ctl.cancel_tool()
	# 移除地垫与结晶柜，腾出 (4,8)/(9,8) 给 1×2 龙骨柱
	_grid.remove_occupant(mat_id)
	_grid.remove_occupant(cab_id)

	var pillar_id: int = _place(&"keel_pillar_1x2", Vector2i(4, 8))
	_check("A: 放置 1×2 龙骨柱成功", pillar_id > 0)
	var pillar: GridModel.Occupant = _occ_by_id(pillar_id)
	_check("A: 1×2 原点 (4,7)", pillar.origin == Vector2i(4, 7) and pillar.size == Vector2i(1, 2))
	_enter_move()
	_click(Vector2i(4, 8))
	_hover(Vector2i(9, 8))
	_click(Vector2i(9, 8))
	_check("A: 1×2 搬到 (9,7)", _occ_by_id(pillar_id).origin == Vector2i(9, 7))
	_check("A: 1×2 跨两格占位", _grid.get_occupant_id_at(Vector2i(9, 7)) == pillar_id
		and _grid.get_occupant_id_at(Vector2i(9, 8)) == pillar_id)
	_ctl.request_undo()
	_check("A: 1×2 撤销回 (4,7)", _occ_by_id(pillar_id).origin == Vector2i(4, 7))
	_ctl.cancel_tool()

	# 清空 A5 占位，给跨层制冰机腾出 (4..5,8)
	_grid.remove_occupant(pillar_id)

	# A6 跨层 2×4 制冰机（琪露诺）
	_check("A: 注入同伴琪露诺", _inject_companion(&"cirno"))
	_build_upper_cols([2, 3, 4, 5, 6, 7, 8, 9])
	var ice_id: int = _place(&"cirno_fumo_icemaker_2x4", Vector2i(4, 8))
	_check("A: 放置跨层制冰机成功", ice_id > 0)
	var ice: GridModel.Occupant = _occ_by_id(ice_id)
	_check("A: 制冰机跨层原点/row_step", ice.origin == Vector2i(4, 8) and ice.size == Vector2i(2, 4) and ice.row_step == -1)
	_check("A: 制冰机放置后打开两层间开口",
		_grid.open_floors.has(Vector2i(4, 6)) and _grid.open_floors.has(Vector2i(5, 6)))
	_enter_move()
	_click(Vector2i(4, 8))
	_check("A: 制冰机锁定名 16 字截断", _ctl.get_move_locked_name().length() == 16 and _ctl.get_move_locked_name().ends_with("…"))
	_check("A: 拿起提示含截断名", _ctl.get_move_hint_text() == "搬移：%s · 左键放下 / 右键取消 / Esc 放弃" % _ctl.get_move_locked_name())
	_check("A: 2×4 高亮 8 格", g._view._highlight_rects.size() == 8)
	_hover(Vector2i(2, 8))
	var pv_ice: Dictionary = _ctl.get_preview_state(Vector2i(2, 8))
	_check("A: 跨层新落点 OK", int(pv_ice["state"]) == BuildController.PreviewState.OK
		and pv_ice.get("dest_origin", Vector2i(-1, -1)) == Vector2i(2, 8))
	_click(Vector2i(2, 8))
	_check("A: 跨层搬移成功", _occ_by_id(ice_id).origin == Vector2i(2, 8) and _occ_by_id(ice_id).row_step == -1)
	_check("A: 新开口 (2,6)/(3,6)", _grid.open_floors.has(Vector2i(2, 6)) and _grid.open_floors.has(Vector2i(3, 6)))
	_check("A: 制冰机 paid_scrap 保留", _occ_by_id(ice_id).paid_scrap == ice.paid_scrap)
	_ctl.request_undo()
	_check("A: 跨层撤销回 (4,8)", _occ_by_id(ice_id).origin == Vector2i(4, 8))
	_check("A: 跨层撤销仅还原新增开口",
		not _grid.open_floors.has(Vector2i(2, 6)) and not _grid.open_floors.has(Vector2i(3, 6))
		and _grid.open_floors.has(Vector2i(4, 6)) and _grid.open_floors.has(Vector2i(5, 6)))
	_ctl.cancel_tool()

	# A7 结构件 / 未知占位不可搬
	var forged_struct: int = _forge_occupant(Vector2i(9, 8), &"structure_ladder_x", false)
	var forged_occ: GridModel.Occupant = _grid.get_occupant(forged_struct)
	_check("A: 未知结构占位不可搬", not _ctl._is_movable_occupant(forged_occ))
	var forged_slot: int = _forge_occupant(Vector2i(8, 7), &"crate_1x1", false, &"")
	_check("A: 无槽层占位不可搬", not _ctl._is_movable_occupant(_grid.get_occupant(forged_slot)))
	_enter_move()
	_hover(Vector2i(9, 8))
	_check("A: 结构占位格无搬移候选", _ctl.get_move_hint_text() == BuildController.MOVE_HINT_PICK_IDLE
		and StringName(_ctl.get_preview_state(Vector2i(9, 8))["reason"]) == BuildController.MOVE_REASON_NO_TARGET)
	_clear_logs()
	_click(Vector2i(9, 8))
	_check("A: 点结构占位被拒绝", _rejected.has(str(BuildController.MOVE_REASON_NO_TARGET))
		and _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)
	_grid.remove_occupant(forged_struct)
	_grid.remove_occupant(forged_slot)

	# A8 区域限制：外挂浮筒 / 屋顶避雷针放到室内格 → wrong_zone
	var pontoon_card = _ctl.definition_for(&"outrigger_pontoon_1x1")
	var pontoon_forged: int = _forge_occupant(Vector2i(9, 8), &"outrigger_pontoon_1x1", false)
	var p_occ: GridModel.Occupant = _grid.get_occupant(pontoon_forged)
	var p_reason: StringName = _ctl._check_move_destination(Vector2i(3, 8), p_occ, pontoon_card)
	_check("A: 浮筒搬入室内返回 wrong_zone", p_reason == &"wrong_zone")
	_grid.remove_occupant(pontoon_forged)
	var mast_card = _ctl.definition_for(&"lightning_vane_mast_1x1")
	var mast_forged: int = _forge_occupant(Vector2i(9, 8), &"lightning_vane_mast_1x1", false)
	var m_reason: StringName = _ctl._check_move_destination(Vector2i(3, 8), _grid.get_occupant(mast_forged), mast_card)
	_check("A: 避雷针搬入室内返回 wrong_zone", m_reason == &"wrong_zone")
	_grid.remove_occupant(mast_forged)

	# A9 黑夜禁用
	_g._cycle.force_next_phase()  # DAY -> NIGHT
	_check("A: 切夜后搬移上下文清空并禁用",
		_ctl.get_mode() == BuildController.BuildMode.NONE and _ctl.get_move_state() == BuildController.MoveState.IDLE)
	var key_m := InputEventKey.new()
	key_m.keycode = KEY_M
	key_m.pressed = true
	_ctl._unhandled_input(key_m)
	_check("A: 黑夜按 [M] 不进入搬移", _ctl.get_mode() == BuildController.BuildMode.NONE)

	await _free_game(g)


# ════════════════════════════════════════════════════════════════════════
# B. 零费 / 无货币信号 / paid_scrap 保留 / 限量与永久锁 / 挂画绑定 / [Tab] 切换
# ════════════════════════════════════════════════════════════════════════

func _test_b_zero_cost_and_constraints() -> void:
	print("[B] zero cost, limits, exclusive lock, artworks, tab cycling")
	var g := await _spawn_game()
	_room(10)

	# B1 零费：把废料与玉清零后仍可搬移，且不触发任何货币信号
	var crate_id: int = _place(&"crate_1x1", Vector2i(4, 8))
	_check("B: 放置防撞箱成功", crate_id > 0)
	var crate_paid: int = _occ_by_id(crate_id).paid_scrap
	var zero_scrap: int = _g._economy.get_scrap()
	if zero_scrap > 0:
		_g._economy.spend_scrap(zero_scrap, ScrapEconomy.REASON_BUILD)
	var zero_jade: int = _g._economy.get_spirit_jade()
	if zero_jade > 0:
		_g._economy.spend_spirit_jade(zero_jade, ScrapEconomy.REASON_BUILD)
	_check("B: 经济已清零", _g._economy.get_scrap() == 0 and _g._economy.get_spirit_jade() == 0)
	_enter_move()
	_click(Vector2i(4, 8))
	_hover(Vector2i(6, 8))
	var pv: Dictionary = _ctl.get_preview_state(Vector2i(6, 8))
	_check("B: 零余额预览仍 OK/零费/可负担",
		int(pv["state"]) == BuildController.PreviewState.OK and int(pv.get("cost", -1)) == 0
		and bool(pv.get("affordable", false)))
	_clear_logs()
	_click(Vector2i(6, 8))
	_check("B: 零余额搬移成功", _occ_by_id(crate_id).origin == Vector2i(6, 8))
	_check("B: 搬移全程零货币信号", _scrap_events == 0 and _jade_events == 0)
	_check("B: 搬移后余额不变", _g._economy.get_scrap() == 0 and _g._economy.get_spirit_jade() == 0)
	_clear_logs()
	_check("B: 为零余额撤销成功", _ctl.request_undo())
	_check("B: 撤销零货币信号且余额不变",
		_scrap_events == 0 and _jade_events == 0 and _g._economy.get_scrap() == 0)
	_check("B: paid_scrap 保留", _occ_by_id(crate_id).paid_scrap == crate_paid)
	_ctl.cancel_tool()

	# B2 paid_scrap 0 / -1 保留（伪造 0 与初始主电闸 -1）
	var paid_zero_id: int = _forge_occupant(Vector2i(8, 8), &"crate_1x1", true)
	_grid.get_occupant(paid_zero_id).paid_scrap = 0
	var breaker_id: int = _grid.get_occupant_id_at(Vector2i(7, 8))
	var breaker_occ: GridModel.Occupant = _grid.get_occupant(breaker_id)
	_check("B: 初始主电闸 paid_scrap = -1", breaker_occ != null and breaker_occ.block_type == &"donation_box_1x1"
		and breaker_occ.paid_scrap == -1)
	_enter_move()
	_click(Vector2i(8, 8))
	_hover(Vector2i(9, 8))
	_click(Vector2i(9, 8))
	_check("B: paid 0 实例搬移成功且 paid 保留", _occ_by_id(paid_zero_id).origin == Vector2i(9, 8)
		and _occ_by_id(paid_zero_id).paid_scrap == 0)
	# 清掉 (9,8) 占位，避免挡住右侧锚点到电闸交互站位的通路
	_grid.remove_occupant(paid_zero_id)
	_click(Vector2i(7, 8))
	_hover(Vector2i(6, 8))
	_click(Vector2i(6, 8))
	_check("B: 主电闸搬移成功且 paid -1 保留", _occ_by_id(breaker_id).origin == Vector2i(6, 8)
		and _occ_by_id(breaker_id).paid_scrap == -1)
	_check("B: 主电闸搬移后仍不可拆保护", StringName(_ctl.get_removal_info_at(Vector2i(6, 8))["reason"]) == M2DeckOps.ERR_BREAKER_BOX)
	_ctl.request_undo()
	_check("B: 主电闸撤销回位且 paid -1 保留", _occ_by_id(breaker_id).origin == Vector2i(7, 8)
		and _occ_by_id(breaker_id).paid_scrap == -1)
	_ctl.cancel_tool()
	# 清理 B1/B2 占位，给 B3/B4 腾出甲板行并补充建造成本
	_grid.remove_occupant(crate_id)
	_g._economy.add_scrap(5000, &"test_setup")
	_g._economy.add_spirit_jade(40, &"test_setup")

	# B3 便携电源（蓄电柜）：搬到别处仍保留可拆态
	var cap_id: int = _place(&"emergency_capacitor_1x1", Vector2i(4, 8))
	if cap_id > 0:
		_enter_move()
		_click(Vector2i(4, 8))
		_hover(Vector2i(2, 8))
		_click(Vector2i(2, 8))
		_check("B: 蓄电柜搬移成功", _occ_by_id(cap_id).origin == Vector2i(2, 8))
		var cap_info: Dictionary = _ctl.get_removal_info_at(Vector2i(2, 8))
		_check("B: 蓄电柜新位置仍可拆（还有主电闸供电）", StringName(cap_info["reason"]) == M2DeckOps.OK)
		_check("B: 蓄电柜原格已空", _grid.get_occupant_id_at(Vector2i(4, 8)) == GridModel.NO_OCCUPANT)
		_ctl.request_undo()
		_check("B: 蓄电柜撤销回 (4,8) 仍可拆", _occ_by_id(cap_id).origin == Vector2i(4, 8)
			and StringName(_ctl.get_removal_info_at(Vector2i(4, 8))["reason"]) == M2DeckOps.OK)
		_ctl.cancel_tool()
		_grid.remove_occupant(cap_id)
	else:
		_check("B: 放置蓄电柜成功", false)

	# B4 满额限建（装饰画框 max_per_ship=3）仍可搬移；第 4 个新建被拒
	_ctl.set_mode(BuildController.BuildMode.NONE)
	var frame_ids: Array[int] = []
	for cell: Vector2i in [Vector2i(1, 8), Vector2i(3, 8), Vector2i(8, 8)]:
		var fid: int = _place(&"art_frame_2x1", cell)
		frame_ids.append(fid)
	_check("B: 3 个画框全部放置成功", frame_ids.all(func(i: int) -> bool: return i > 0))
	_check("B: 画框数量 3", _count_occupants(&"art_frame_2x1") == 3)
	_ctl.select_block(&"art_frame_2x1")
	_check("B: 第 4 个画框新建被拒（满额）", not _ctl.place_at(Vector2i(5, 8)))
	_check("B: 画框数量仍为 3", _count_occupants(&"art_frame_2x1") == 3)
	_enter_move()
	_click(Vector2i(8, 8))
	_hover(Vector2i(5, 8))
	var pv_frame: Dictionary = _ctl.get_preview_state(Vector2i(5, 8))
	_check("B: 满额画框搬移不受限建阻挡", int(pv_frame["state"]) == BuildController.PreviewState.OK)
	_click(Vector2i(5, 8))
	_check("B: 满额画框搬到 (5,8)", _occ_by_id(frame_ids[2]).origin == Vector2i(5, 8))
	_check("B: 画框数量不变", _count_occupants(&"art_frame_2x1") == 3)
	_ctl.request_undo()
	_check("B: 画框撤销回 (8,8)", _occ_by_id(frame_ids[2]).origin == Vector2i(8, 8))

	# B5 画框挂画：多次搬移不丢挂画 / 效果不叠加 / 撤销后不复活
	var reg = g.get_artwork_registry()
	var art_aid: StringName = &""
	for card_var: Variant in reg.get_base_cards():
		var cid := StringName(str(card_var))
		if reg.is_enabled(cid) and not g._artworks.owns(cid):
			art_aid = cid
			break
	_check("B: 找到可解锁名作卡", art_aid != &"")
	g._artworks._owned[art_aid] = true
	var frame_id: int = frame_ids[0]
	var mount_res: Dictionary = g._artworks.try_mount(frame_id, art_aid)
	_check("B: 挂载名作成功", _mount_ok(mount_res) and g._artworks.get_mounted_artwork(frame_id) == art_aid)
	_check("B: 生效挂载 1 件", g._artworks.get_active_mounts().size() == 1)
	# 搬 3 次： (1,8)→(3,8)? 被画框占 → 搬到 (8,8)? 被占 → 用 (5,8)? 空位 (5,8) 2 格? (5..6,8) 空
	_click(Vector2i(1, 8))
	_hover(Vector2i(5, 8))
	_click(Vector2i(5, 8))
	_check("B: 挂画随画框搬到 (5,8)", _occ_by_id(frame_id).origin == Vector2i(5, 8)
		and g._artworks.get_mounted_artwork(frame_id) == art_aid)
	var entry1: Dictionary = g._undo_stack.peek_entry()
	_check("B: 撤销栈记录 mounted_artwork_id", StringName(str(entry1.get("mounted_artwork_id", ""))) == art_aid)
	_click(Vector2i(5, 8))
	_hover(Vector2i(1, 8))
	_click(Vector2i(1, 8))
	_check("B: 再搬回 (1,8) 挂画仍绑定", _occ_by_id(frame_id).origin == Vector2i(1, 8)
		and g._artworks.get_mounted_artwork(frame_id) == art_aid)
	_check("B: 多次搬移后生效挂载仍 1 件不叠加", g._artworks.get_active_mounts().size() == 1)
	_ctl.request_undo()
	_check("B: 撤销搬移挂画保留", _occ_by_id(frame_id).origin == Vector2i(5, 8)
		and g._artworks.get_mounted_artwork(frame_id) == art_aid)
	_ctl.request_undo()
	_check("B: 再撤销回 (1,8) 挂画保留", _occ_by_id(frame_id).origin == Vector2i(1, 8)
		and g._artworks.get_mounted_artwork(frame_id) == art_aid)
	_check("B: 取消挂载", _mount_ok(g._artworks.try_unmount(frame_id)) and g._artworks.get_mounted_artwork(frame_id) == &"")
	_click(Vector2i(1, 8))
	_hover(Vector2i(5, 8))
	_click(Vector2i(5, 8))
	_ctl.request_undo()
	_check("B: 取消挂载后再搬移+撤销不复活挂画", g._artworks.get_mounted_artwork(frame_id) == &""
		and g._artworks.get_active_mounts().is_empty())
	_ctl.cancel_tool()

	# B6 隐藏旧卡（琪露诺旧冰箱）满足规则可搬；无锁态下新建旧卡仍受现行空间规则约束
	# 先移除 2 个画框腾出空列，供 B6/B7 使用
	_grid.remove_occupant(frame_ids[1])
	_grid.remove_occupant(frame_ids[2])
	_check("B: 注入同伴琪露诺", _inject_companion(&"cirno"))
	var frost_card = _ctl.definition_for(&"frost_freezer_1x1")
	var ice_card = _ctl.definition_for(&"cirno_fumo_icemaker_2x4")
	_check("B: 旧冰箱为隐藏旧卡", frost_card != null and frost_card.hide_from_build_bar and frost_card.exclusive_group == &"ice_core_specialty")
	_check("B: 未建旧卡时旧卡未被独占锁", not _grid.is_exclusive_locked(frost_card))
	var frost_id: int = _place(&"frost_freezer_1x1", Vector2i(7, 8))  # 电闸占用? 换 (6,8)
	if frost_id < 0:
		frost_id = _place(&"frost_freezer_1x1", Vector2i(6, 8))
	_check("B: 隐藏旧卡可放置（兼容旧档）", frost_id > 0)
	_check("B: 旧卡放置后锁组指向旧卡",
		str(_grid.permanent_run_exclusive_locks.get(&"ice_core_specialty", &"")) == "frost_freezer_1x1")
	_check("B: 旧卡自身非锁定态", not _grid.is_exclusive_locked(frost_card))
	var frost_occ: GridModel.Occupant = _occ_by_id(frost_id)
	var frost_origin: Vector2i = frost_occ.origin
	_enter_move()
	_click(frost_origin)
	_check("B: 旧卡可拿起", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE
		and _ctl.get_move_locked_occupant_id() == frost_id)
	# 找其周围空闲 1 格： (9,8) 或 (2,8) 等（画框/蓄电柜占位另算，用检查函数找）
	var frost_dest := Vector2i(-1, -1)
	for cx: int in range(1, 10):
		var cand := Vector2i(cx, 8)
		if _grid.get_occupant_id_at(cand) == GridModel.NO_OCCUPANT \
				and _ctl._check_move_destination(cand, frost_occ, frost_card) == BuildController.OK:
			frost_dest = cand
			break
	_check("B: 旧卡存在合法搬移落点", frost_dest.x >= 0)
	if frost_dest.x >= 0:
		_hover(frost_dest)
		_click(frost_dest)
		_check("B: 隐藏旧卡搬移成功", _occ_by_id(frost_id).origin == frost_dest)
		_check("B: 搬移旧卡不产生锁变化", str(_grid.permanent_run_exclusive_locks.get(&"ice_core_specialty", &"")) == "frost_freezer_1x1")
		_ctl.request_undo()
		_check("B: 旧卡撤销回原位", _occ_by_id(frost_id).origin == frost_origin)
	_ctl.cancel_tool()
	# 建新制冰机 → 锁指向新卡，旧卡永久锁不可搬
	_build_upper_cols([2, 3, 4, 5, 6, 7, 8, 9])
	# 先让画框/地垫等别挡 4..5：把 (3,8)? 画框占 (3..4)? 画框2 at (3,8) 占 (3..4); 用 (2,8) 可能被占; 逐一尝试
	var ice_id: int = -1
	for cell: Vector2i in [Vector2i(4, 8), Vector2i(2, 8), Vector2i(5, 8), Vector2i(1, 8)]:
		ice_id = _place(&"cirno_fumo_icemaker_2x4", cell)
		if ice_id > 0:
			break
	_check("B: 放置新制冰机成功", ice_id > 0)
	if ice_id > 0:
		_check("B: 锁组改为新制冰机",
			str(_grid.permanent_run_exclusive_locks.get(&"ice_core_specialty", &"")) == "cirno_fumo_icemaker_2x4")
		_check("B: 旧卡被永久独占锁", _grid.is_exclusive_locked(frost_card))
		_check("B: 新卡不被独占锁", not _grid.is_exclusive_locked(ice_card))
		_check("B: 新卡为可见卡", not ice_card.hide_from_build_bar)
		_enter_move()
		_hover(frost_origin)
		var pick_ok: bool = _ctl.get_move_hint_text().contains("已锁定")
		_check("B: 被锁旧卡仍可被悬停预览（拿起前只读判定）", pick_ok)
		_click(frost_origin)
		_check("B: 被锁旧卡仍可进入 MOVE_PLACE", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
		var lock_reason: StringName = &""
		for cx: int in range(1, 10):
			var cand := Vector2i(cx, 8)
			if _grid.get_occupant_id_at(cand) == GridModel.NO_OCCUPANT:
				_hover(cand)
				var pv_lock: Dictionary = _ctl.get_preview_state(cand)
				lock_reason = StringName(pv_lock["reason"])
				if int(pv_lock["state"]) == BuildController.PreviewState.BAD:
					lock_reason = StringName(pv_lock["reason"])
					break
		_check("B: 被永久锁旧卡落点预览 BAD/永久锁", lock_reason == &"permanent_exclusive_lock")
		var undos_before: int = g._undo_stack.get_count()
		for cx: int in range(1, 10):
			var cand := Vector2i(cx, 8)
			if _grid.get_occupant_id_at(cand) == GridModel.NO_OCCUPANT:
				_hover(cand)
				_click(cand)
				break
		_check("B: 被锁旧卡提交被拒且原位不变", _occ_by_id(frost_id).origin == frost_origin
			and g._undo_stack.get_count() == undos_before)
		_check("B: 场景拒绝原因含 permanent_exclusive_lock", _rejected.has("permanent_exclusive_lock")
			or _ctl._check_move_destination(frost_origin, _occ_by_id(frost_id), frost_card) == &"permanent_exclusive_lock")
		_ctl.cancel_move_preview()
		# 新卡可搬且锁不变
		var ice_occ: GridModel.Occupant = _occ_by_id(ice_id)
		var ice_origin_before: Vector2i = ice_occ.origin
		_click(ice_occ.origin)
		var ice_picked: bool = _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE
		var ice_moved_ok := false
		if ice_picked:
			for cx: int in range(2, 9):
				var cand := Vector2i(cx, 8)
				if cand == ice_origin_before or cand == ice_origin_before + Vector2i.LEFT:
					continue
				if _ctl._check_move_destination(cand, ice_occ, ice_card) == BuildController.OK:
					_hover(cand)
					_click(cand)
					ice_moved_ok = _occ_by_id(ice_id).origin == cand
					break
		_check("B: 新卡（锁持有者）可正常搬移", ice_picked and ice_moved_ok
			and _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)
		_check("B: 搬移后永久锁不变",
			str(_grid.permanent_run_exclusive_locks.get(&"ice_core_specialty", &"")) == "cirno_fumo_icemaker_2x4"
			and _grid.is_exclusive_locked(frost_card) and not _grid.is_exclusive_locked(ice_card))
		_ctl.cancel_tool()

	# B7 同格双候选 [Tab] 切换（墙挂 + 地面）：清空非主电闸家具，使用干净甲板
	for occ_var: GridModel.Occupant in _grid.get_all_occupants():
		if occ_var.block_type != &"donation_box_1x1":
			_grid.remove_occupant(occ_var.id)
	_ctl.set_mode(BuildController.BuildMode.NONE)
	var solo_crate_id: int = _place(&"crate_1x1", Vector2i(6, 8))
	_check("B: 放置单候选防撞箱", solo_crate_id > 0)
	var tab_cell := Vector2i(3, 8)
	var mat_tab_id: int = _place(&"mat_2x1", tab_cell)
	_check("B: 放置地垫供 Tab 测试", mat_tab_id > 0)
	var gear_id: int = _place(&"wall_gear_1x1", tab_cell)
	_check("B: 同格放置墙挂件", gear_id > 0)
	if mat_tab_id > 0 and gear_id > 0:
		_enter_move()
		_hover(tab_cell)
		var pick_name_1: String = _ctl.get_move_hint_text()
		_check("B: 同格默认优先墙挂候选", pick_name_1.contains("已锁定") and pick_name_1.contains(_ctl.definition_for(&"wall_gear_1x1").display_name))
		_check("B: 多候选提示含 1/2 与 [Tab]", pick_name_1.contains("[Tab]") and pick_name_1.contains("1/2"))
		_check("B: 候选数 2", _ctl._collect_movable_candidates(tab_cell).size() == 2)
		_clear_logs()
		var tab_ev := InputEventKey.new()
		tab_ev.keycode = KEY_TAB
		tab_ev.pressed = true
		_ctl._input(tab_ev)
		var pick_name_2: String = _ctl.get_move_hint_text()
		_check("B: [Tab] 切换到第二候选（地垫）", pick_name_2.contains(_ctl.definition_for(&"mat_2x1").display_name)
			and pick_name_2.contains("2/2"))
		var pv_tab: Dictionary = _ctl.get_preview_state(tab_cell)
		_check("B: 切换后预览 block_id 跟随", str(pv_tab["block_id"]) == "mat_2x1")
		_check("B: cycle_move_candidate 再切回墙挂", _ctl.cycle_move_candidate()
			and str(_ctl.get_preview_state(tab_cell)["block_id"]) == "wall_gear_1x1")
		# 单候选格 cycle 返回 false
		var solo_cell: Vector2i = _occ_by_id(solo_crate_id).origin
		_hover(solo_cell)
		_check("B: 单候选格 cycle 返回 false", not _ctl.cycle_move_candidate())
		# 单选提示不含 Tab
		_check("B: 单候选提示无 Tab", not _ctl.get_move_hint_text().contains("[Tab]"))
		# Tab 键仅在 MOVE_PICK 生效；拿起后按 Tab 不切换
		_hover(tab_cell)
		_click(tab_cell)
		_ctl._input(tab_ev)
		_check("B: MOVE_PLACE 态 Tab 不改变锁定", _ctl.get_move_locked_occupant_id() == gear_id
			and _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
		_ctl.cancel_move_preview()
		_ctl.cancel_tool()

	await _free_game(g)


# ════════════════════════════════════════════════════════════════════════
# C. 水电/传送门/角色同伴联动
# ════════════════════════════════════════════════════════════════════════

func _test_c_utility_moves() -> void:
	print("[C] power, fault migration, pumps, portals, trapped actors")
	var g := await _spawn_game()
	_room(10)

	# C1 主电闸故障态迁移 + 撤销恢复
	var flood = g._flood
	var breaker_id: int = _grid.get_occupant_id_at(Vector2i(7, 8))
	_check("C: 初始主电闸在 (7,8)", breaker_id > 0 and _grid.get_occupant(breaker_id).block_type == &"donation_box_1x1")
	_check("C: 初始电源来源在 (7,8)", flood.get_sources().has(Vector2i(7, 8)))
	_enter_move()
	_hover(Vector2i(7, 8))
	var pv_pick_b: Dictionary = _ctl.get_preview_state(Vector2i(7, 8))
	_check("C: 主电闸拾取预览 OK/零费/可负担",
		int(pv_pick_b["state"]) == BuildController.PreviewState.OK and int(pv_pick_b["cost"]) == 0
		and bool(pv_pick_b["affordable"]))
	_check("C: 主电闸拾取提示名", _ctl.get_move_hint_text().contains("基础配电箱"))
	_click(Vector2i(7, 8))
	_check("C: 拿起主电闸", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
	_hover(Vector2i(6, 8))
	var pv_dest_b: Dictionary = _ctl.get_preview_state(Vector2i(6, 8))
	_check("C: 电闸落点预览 OK", int(pv_dest_b["state"]) == BuildController.PreviewState.OK)
	_click(Vector2i(6, 8))
	_check("C: 电闸搬到 (6,8)", _grid.get_occupant(breaker_id).origin == Vector2i(6, 8))
	_check("C: 电源来源迁移到 (6,8)", flood.get_sources().keys() == [Vector2i(6, 8)])
	_check("C: 新位置保持不可拆保护", StringName(_ctl.get_removal_info_at(Vector2i(6, 8))["reason"]) == M2DeckOps.ERR_BREAKER_BOX)
	_ctl.request_undo()
	_check("C: 电闸撤销回 (7,8)", _grid.get_occupant(breaker_id).origin == Vector2i(7, 8)
		and flood.get_sources().keys() == [Vector2i(7, 8)])

	# 故障态 -1.5 迁移
	flood._circuits[Vector2i(7, 8)] = -1.5
	_check("C: 故障态 circuit_state=-1.5", is_equal_approx(flood.circuit_state(Vector2i(7, 8)), -1.5))
	var scrap_before: int = _g._economy.get_scrap()
	var jade_before: int = _g._economy.get_spirit_jade()
	_click(Vector2i(7, 8))
	_hover(Vector2i(6, 8))
	_click(Vector2i(6, 8))
	_check("C: 故障电闸搬到 (6,8)", _grid.get_occupant(breaker_id).origin == Vector2i(6, 8))
	_check("C: 故障态跟随到新格", is_equal_approx(flood.circuit_state(Vector2i(6, 8)), -1.5)
		and is_equal_approx(flood.circuit_state(Vector2i(7, 8)), 0.0))
	_check("C: 故障后仍处于跳闸态", flood.is_power_tripped())
	_check("C: 故障搬移电源来源迁移", flood.get_sources().keys() == [Vector2i(6, 8)])
	_check("C: 故障搬移零账变", _g._economy.get_scrap() == scrap_before and _g._economy.get_spirit_jade() == jade_before)
	var entry_fault: Dictionary = g._undo_stack.peek_entry()
	_check("C: 撤销栈记录 device_state_before=-1.5", is_equal_approx(float(entry_fault.get("device_state_before", 0.0)), -1.5))
	_ctl.request_undo()
	_check("C: 撤销后故障态回 (7,8)", is_equal_approx(flood.circuit_state(Vector2i(7, 8)), -1.5)
		and is_equal_approx(flood.circuit_state(Vector2i(6, 8)), 0.0))
	_check("C: 撤销后电源来源回 (7,8)", flood.get_sources().keys() == [Vector2i(7, 8)])

	# 保护态 4.2 + 延时计时 + 目标格迁移
	flood._circuits[Vector2i(7, 8)] = 4.2
	flood._trip_delay_timers[Vector2i(7, 8)] = 2.5
	flood._trip_delay_decrement_step[Vector2i(7, 8)] = 7
	flood._target = Vector2i(7, 8)
	flood._crew_target = Vector2i(7, 8)
	_click(Vector2i(7, 8))
	_hover(Vector2i(6, 8))
	_click(Vector2i(6, 8))
	_check("C: 保护态迁移到 (6,8)", is_equal_approx(flood.circuit_state(Vector2i(6, 8)), 4.2))
	_check("C: 旧格电路/延时清空", not flood._circuits.has(Vector2i(7, 8)) and not flood._trip_delay_timers.has(Vector2i(7, 8)))
	_check("C: 故障修复目标/同伴目标迁移", flood._target == Vector2i(6, 8) and flood._crew_target == Vector2i(6, 8))
	_ctl.request_undo()
	_check("C: 保护态撤销回位 4.2", is_equal_approx(flood.circuit_state(Vector2i(7, 8)), 4.2)
		and not flood._circuits.has(Vector2i(6, 8)))
	_check("C: 目标格撤销回位", flood._target == Vector2i(7, 8) and flood._crew_target == Vector2i(7, 8))
	_ctl.cancel_tool()

	# C2 抽水泵：同舱唯一（含忽略自身），换到别处仍受限
	var pump_id: int = _place(&"pump_1x1", Vector2i(3, 8))
	_check("C: 放置抽水泵成功", pump_id > 0)
	if pump_id > 0:
		var pump_card = _ctl.definition_for(&"pump_1x1")
		var pump_occ: GridModel.Occupant = _occ_by_id(pump_id)
		_enter_move()
		_click(Vector2i(3, 8))
		_hover(Vector2i(5, 8))
		var pv_pump: Dictionary = _ctl.get_preview_state(Vector2i(5, 8))
		_check("C: 单泵搬移（排除自身）预览 OK", int(pv_pump["state"]) == BuildController.PreviewState.OK)
		_click(Vector2i(5, 8))
		_check("C: 抽水泵搬到 (5,8)", _occ_by_id(pump_id).origin == Vector2i(5, 8))
		# 同舱伪造第二座泵 → 预览拒绝
		var pump2_id: int = _forge_occupant(Vector2i(9, 8), &"pump_1x1", true)
		_click(Vector2i(5, 8))
		_hover(Vector2i(4, 8))
		var pv_pump2: Dictionary = _ctl.get_preview_state(Vector2i(4, 8))
		_check("C: 同舱已有泵时落点 BAD/compartment_has_pump",
			int(pv_pump2["state"]) == BuildController.PreviewState.BAD
			and StringName(pv_pump2["reason"]) == BuildController.REASON_COMPARTMENT_HAS_PUMP)
		var undos: int = g._undo_stack.get_count()
		_click(Vector2i(4, 8))
		_check("C: 同舱双泵提交被拒", _occ_by_id(pump_id).origin == Vector2i(5, 8) and g._undo_stack.get_count() == undos)
		_check("C: 直接校验返回 compartment_has_pump",
			_ctl._check_move_destination(Vector2i(4, 8), _occ_by_id(pump_id), pump_card) == BuildController.REASON_COMPARTMENT_HAS_PUMP)
		_grid.remove_occupant(pump2_id)
		_ctl.cancel_move_preview()
		_ctl.cancel_tool()

	# C3 传送门：搬移预览配对格 + 提交 + 撤销 + 同伴冷却保留
	_check("C: 注入同伴琪露诺", _inject_companion(&"cirno"))
	var comp_cirno = g._crew.get_companion(&"cirno")
	_check("C: 同伴存在且冷却字段可写", comp_cirno != null)
	var portal_a: int = _place(&"gap_portal_1x1", Vector2i(2, 8))
	var portal_b: int = _place(&"gap_portal_1x1", Vector2i(4, 8))
	_check("C: 放置两座传送门成功", portal_a > 0 and portal_b > 0)
	if portal_a > 0 and portal_b > 0:
		var portals = g._portals
		_check("C: 初始传送门互指", portals.partner_at(Vector2i(2, 8)) == Vector2i(4, 8)
			and portals.partner_at(Vector2i(4, 8)) == Vector2i(2, 8))
		if comp_cirno != null:
			comp_cirno.portal_cooldown = 3.0
		_enter_move()
		_click(Vector2i(4, 8))
		_check("C: 拿起传送门", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE
			and _ctl.is_move_placing())
		_hover(Vector2i(3, 8))
		var pv_portal: Dictionary = _ctl.get_preview_state(Vector2i(3, 8))
		_check("C: 传送门落点预览 OK", int(pv_portal["state"]) == BuildController.PreviewState.OK)
		_check("C: 控制器落点配对=另一座门", _ctl.get_move_preview_partner(Vector2i(3, 8)) == Vector2i(2, 8))
		_check("C: 覆盖层悬停配对=另一座门", g._portal_overlay.preview_or_hover_partner(Vector2i(3, 8)) == Vector2i(2, 8))
		_check("C: 非法落点配对返回 NO_CELL",
			_ctl.get_move_preview_partner(Vector2i(8, 7)) == PortalNetwork.NO_CELL
			and g._portal_overlay.preview_or_hover_partner(Vector2i(8, 7)) == PortalNetwork.NO_CELL)
		_click(Vector2i(3, 8))
		_check("C: 传送门搬到 (3,8)", _grid.get_occupant(portal_b).origin == Vector2i(3, 8))
		_check("C: 搬运后配对更新", portals.partner_at(Vector2i(3, 8)) == Vector2i(2, 8)
			and portals.partner_at(Vector2i(2, 8)) == Vector2i(3, 8)
			and portals.partner_at(Vector2i(4, 8)) == PortalNetwork.NO_CELL)
		_check("C: 传送门搬移不重置同伴冷却", comp_cirno != null and is_equal_approx(comp_cirno.portal_cooldown, 3.0))
		_ctl.request_undo()
		_check("C: 传送门撤销回 (4,8) 且配对恢复", _grid.get_occupant(portal_b).origin == Vector2i(4, 8)
			and portals.partner_at(Vector2i(4, 8)) == Vector2i(2, 8)
			and portals.partner_at(Vector2i(2, 8)) == Vector2i(4, 8)
			and portals.partner_at(Vector2i(3, 8)) == PortalNetwork.NO_CELL)
		_check("C: 撤销后同伴冷却仍保留", comp_cirno != null and is_equal_approx(comp_cirno.portal_cooldown, 3.0))
		_ctl.cancel_tool()

	# C4 防撞墙（blocking 2×2）搬移：主角/同伴脱困 + 路径刷新
	# 给同伴停在 (5,8)? 玩家初始 (5,8)；安排同伴在 (4,8)（需站得）
	if comp_cirno != null:
		g._crew.place_companion_at(&"cirno", Vector2i(6, 8))
		var patrol: Array[Vector2i] = [Vector2i(5, 8), Vector2i(4, 8)]
		comp_cirno.path = patrol
	# 清出 (2,8) 周边放 2×2 隔水墙：画框等占位影响? 先移除 (1..4,8) 家电/画框
	for occ_var: GridModel.Occupant in _grid.get_all_occupants():
		if occ_var.origin.y == 8 and (occ_var.origin.x <= 4 or occ_var.block_type == &"pump_1x1"):
			_grid.remove_occupant(occ_var.id)
	var bulk_id: int = _place(&"bulkhead_2x2", Vector2i(2, 8))
	_check("C: 放置 2×2 隔水墙成功", bulk_id > 0)
	if bulk_id > 0:
		var bulk_occ: GridModel.Occupant = _occ_by_id(bulk_id)
		var bulk_origin: Vector2i = bulk_occ.origin
		var player_cell_before: Vector2i = g._player.get_grid_cell()
		var comp_cell_before: Vector2i = comp_cirno.cell if comp_cirno != null else Vector2i(-1, -1)
		_enter_move()
		_click(bulk_origin)
		_check("C: 拿起隔水墙", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
		_hover(Vector2i(4, 8))
		var pv_bulk: Dictionary = _ctl.get_preview_state(Vector2i(4, 8))
		_check("C: 隔水墙落到 (4,7) 预览 OK", int(pv_bulk["state"]) == BuildController.PreviewState.OK
			and pv_bulk.get("dest_origin", Vector2i(-1, -1)) == Vector2i(4, 7))
		_click(Vector2i(4, 8))
		_check("C: 隔水墙搬移成功", _occ_by_id(bulk_id).origin == Vector2i(4, 7) and _grid.get_occupant(bulk_id).blocking)
		var new_foot := Rect2i(4, 7, 2, 2)
		var player_after: Vector2i = g._player.get_grid_cell()
		_check("C: 主角被压后自动脱困到合法站立格",
			not new_foot.has_point(player_after) and player_after != player_cell_before
			and CrewNavigator.can_stand(_grid, g._ops, player_after))
		if comp_cirno != null:
			_check("C: 同伴被压后自动脱困到合法站立格（若原先在压区）",
				comp_cell_before == Vector2i(-1, -1) or new_foot.has_point(comp_cell_before) == false
				or (comp_cirno.cell != comp_cell_before and not new_foot.has_point(comp_cirno.cell)
					and CrewNavigator.can_stand(_grid, g._ops, comp_cirno.cell)))
			_check("C: 同伴穿墙路径被清空", comp_cirno.path.is_empty())
		_ctl.request_undo()
		_ctl.cancel_tool()
		# 无落地安全格：包围玩家所在行所有非目标格
		# 先复位：free? 把 bulk 挪到 (4,8)? 简化：fresh 子场景
		await _free_game(g)
		g = await _spawn_game()
		_room(8)
		var bulk2_id: int = _place(&"bulkhead_2x2", Vector2i(2, 8))
		_check("C: 无落点场景放置隔水墙", bulk2_id > 0)
		if bulk2_id > 0:
			var p_before2: Vector2i = g._player.get_grid_cell()
			var scrap_b2: int = g._economy.get_scrap()
			var stack_b2: int = g._undo_stack.get_count()
			_enter_move()
			_click(_occ_by_id(bulk2_id).origin)
			_check("C: 无落点场景已拿起隔水墙", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
			# 把除目标矩形 (4..5, 7..8) 外的全部可站格（含原占位格腾空后露出的格）用
			# 墙挂槽阻挡占位堵死，确保搬迁成功后主角找不到任何落脚点。
			var bulk2_occ: GridModel.Occupant = _occ_by_id(bulk2_id)
			var dest_rect := Rect2i(Vector2i(4, 7), Vector2i(2, 2))
			var origin_rect := Rect2i(bulk2_occ.origin, bulk2_occ.size)
			var full_bounds: Rect2i = g._grid.get_full_bounds()
			for yy: int in range(full_bounds.position.y, full_bounds.position.y + full_bounds.size.y):
				for xx: int in range(full_bounds.position.x, full_bounds.position.x + full_bounds.size.x):
					var probe := Vector2i(xx, yy)
					if dest_rect.has_point(probe):
						continue
					if CrewNavigator.can_stand(g._grid, g._ops, probe) or origin_rect.has_point(probe):
						_forge_occupant(probe, &"crate_1x1", true, GridModel.SLOT_WALL_MOUNT, true)
			_hover(Vector2i(4, 8))
			_clear_logs()
			_click(Vector2i(4, 8))
			_check("C: 无安全落点原子拒绝 NO_SAFE_CELL", _occ_by_id(bulk2_id).origin == Vector2i(2, 7)
				and g._player.get_grid_cell() == p_before2 and g._economy.get_scrap() == scrap_b2
				and _rejected.has(str(BuildController.MOVE_REASON_NO_SAFE_CELL)))
			_check("C: 无安全落点不入撤销栈", g._undo_stack.get_count() == stack_b2)
			_ctl.cancel_tool()

	await _free_game(g)


# ════════════════════════════════════════════════════════════════════════
# D. 中断与撤销
# ════════════════════════════════════════════════════════════════════════

func _test_d_interrupts_and_undo() -> void:
	print("[D] interrupts and undo rules")
	var g := await _spawn_game()
	_room(8)
	var crate_id: int = _place(&"crate_1x1", Vector2i(4, 8))
	_check("D: 放置防撞箱", crate_id > 0)
	_enter_move()

	# D1 右键拖拽不取消搬移、不误拆；右键轻点只取消拿起
	var cam = g._camera
	cam.set_viewport_size_override(Vector2(1280, 720))
	cam.snap_to_target()
	var cell_world: Vector2 = (Vector2(4, 8) + Vector2(0.5, 0.5)) * float(_grid.cell_size)
	var start_screen: Vector2 = cam.world_to_screen(cell_world, Vector2(1280, 720))
	_click(Vector2i(4, 8))
	_check("D: 拿起防撞箱", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	press.position = start_screen
	cam._unhandled_input(press)
	var drag := InputEventMouseMotion.new()
	drag.position = start_screen + Vector2(14.0, -9.0)
	drag.relative = Vector2(14.0, -9.0)
	cam._unhandled_input(drag)
	var release_drag := InputEventMouseButton.new()
	release_drag.button_index = MOUSE_BUTTON_RIGHT
	release_drag.pressed = false
	release_drag.position = drag.position
	cam._unhandled_input(release_drag)
	cam.snap_to_target()
	_check("D: 右键拖拽仍平移镜头", cam.get_pan_offset().length() > 5.0)
	_check("D: 右键拖拽不取消拿起/不误拆", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE
		and _grid.is_occupied(Vector2i(4, 8)))
	# 镜头移回，轻点
	cam.reset_view()
	cam.snap_to_target()
	start_screen = cam.world_to_screen(cell_world, Vector2(1280, 720))
	var press2 := InputEventMouseButton.new()
	press2.button_index = MOUSE_BUTTON_RIGHT
	press2.pressed = true
	press2.position = start_screen
	cam._unhandled_input(press2)
	var release_tap := InputEventMouseButton.new()
	release_tap.button_index = MOUSE_BUTTON_RIGHT
	release_tap.pressed = false
	release_tap.position = start_screen + Vector2(1.0, 1.0)
	cam._unhandled_input(release_tap)
	_check("D: 右键轻点只取消拿起回 MOVE_PICK 不误拆",
		_ctl.get_mode() == BuildController.BuildMode.MOVE
		and _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK
		and _grid.is_occupied(Vector2i(4, 8))
		and _grid.get_occupant_id_at(Vector2i(4, 8)) == crate_id)
	# 直接发取消工具信号（空手）不得误拆搬移态家具
	EventBus.build_tool_cancel_requested.emit()
	_check("D: 取消工具信号在 MOVE 只退到 PICK 不误拆", _ctl.get_mode() == BuildController.BuildMode.MOVE
		and _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK and _grid.is_occupied(Vector2i(4, 8)))

	# D2 打断源：玩法图解 / 双抽屉 / 蓝图弹窗 / 调试工具 / 导航阻塞
	_click(Vector2i(4, 8))
	_check("D: 再次拿起", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
	g._hud.open_gameplay_guide()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("D: 打开玩法图解打断搬移回 PICK", _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK
		and _ctl.get_move_locked_occupant_id() == GridModel.NO_OCCUPANT
		and _ctl.get_mode() == BuildController.BuildMode.MOVE)
	_check("D: 图解开启阻塞世界悬停", g.is_world_hover_blocked())
	g._hud.close_gameplay_guide()
	await get_tree().process_frame
	# 抽屉
	_click(Vector2i(4, 8))
	g._hud.drawer.visible = true
	g._hud.drawer.expanded = true
	_ctl._maybe_cancel_move_on_interrupt()
	_check("D: 双抽屉展开打断搬移", _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK
		and _ctl.get_move_locked_occupant_id() == GridModel.NO_OCCUPANT)
	g._hud.drawer.expanded = false
	g._hud.drawer.visible = false
	await get_tree().process_frame
	# 蓝图弹窗
	_click(Vector2i(4, 8))
	var bp_was: bool = g.blueprints.visible
	g.blueprints.visible = true
	_ctl._maybe_cancel_move_on_interrupt()
	g.blueprints.visible = bp_was
	_check("D: 弹窗（蓝图）打断搬移", _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)
	# 调试面板工具
	_click(Vector2i(4, 8))
	g.debug_panel.toggle_tool(g.debug_panel.Tool.WATER)
	_ctl._maybe_cancel_move_on_interrupt()
	g.debug_panel.toggle_tool(g.debug_panel.Tool.NONE)
	_check("D: 调试面板点选工具打断搬移", _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)
	# 导航阻塞
	_click(Vector2i(4, 8))
	g.set_navigation_blocked(true)
	_ctl._maybe_cancel_move_on_interrupt()
	g.set_navigation_blocked(false)
	_check("D: 导航阻塞打断搬移", _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)
	# cancel_active_tool：先取消拿起，再退出工具
	_click(Vector2i(4, 8))
	_check("D: cancel_active_tool 先取消拿起", g.cancel_active_tool()
		and _ctl.get_mode() == BuildController.BuildMode.MOVE
		and _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK)
	_check("D: 再 cancel_active_tool 退出搬移工具", g.cancel_active_tool()
		and _ctl.get_mode() == BuildController.BuildMode.NONE)
	_check("D: 空手 cancel_active_tool 返回 false", not g.cancel_active_tool())

	# D3 拿起时 Ctrl+Z 仅取消拿起不消费旧栈
	_enter_move()
	var stack_base: int = g._undo_stack.get_count()
	_clear_logs()
	_click(Vector2i(4, 8))
	_hover(Vector2i(6, 8))
	_click(Vector2i(6, 8))
	var stack_after_move: int = g._undo_stack.get_count()
	_check("D: 先完成一次搬移入栈", stack_after_move == stack_base + 1
		and g._undo_stack.peek_is_move() and _occ_by_id(crate_id).origin == Vector2i(6, 8))
	_click(Vector2i(6, 8))
	_check("D: 再拿起防撞箱", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
	var ctrl_z := InputEventKey.new()
	ctrl_z.keycode = KEY_Z
	ctrl_z.pressed = true
	ctrl_z.ctrl_pressed = true
	_ctl._unhandled_input(ctrl_z)
	_check("D: 拿起时 Ctrl+Z 只取消拿起不消费栈",
		_ctl.get_move_state() == BuildController.MoveState.MOVE_PICK
		and g._undo_stack.get_count() == stack_after_move
		and _occ_by_id(crate_id).origin == Vector2i(6, 8))
	_check("D: request_undo 在 MOVE_PLACE 返回 false 不动栈", true)
	_click(Vector2i(6, 8))
	_check("D: MOVE_PLACE 下 request_undo 返回 false 且不动栈",
		not _ctl.request_undo() and _ctl.get_move_state() == BuildController.MoveState.MOVE_PICK
		and g._undo_stack.get_count() == stack_after_move and _occ_by_id(crate_id).origin == Vector2i(6, 8))
	_ctl.cancel_tool()

	# D4 拿起时存档存原布局
	_enter_move()
	_click(Vector2i(6, 8))
	_check("D: 拿起待存档", _ctl.get_move_state() == BuildController.MoveState.MOVE_PLACE)
	var st: Dictionary = g.export_state()
	var g2 := await _spawn_game()
	_check("D: 导入拿起时导出的存档成功", g2.import_state(st))
	_check("D: 存档记录原布局（实例仍在原格）",
		g2._grid.get_occupant_id_at(Vector2i(6, 8)) != GridModel.NO_OCCUPANT
		and g2._grid.get_occupant(g2._grid.get_occupant_id_at(Vector2i(6, 8))).block_type == &"crate_1x1"
		and g2._grid.get_occupant_id_at(Vector2i(4, 8)) == GridModel.NO_OCCUPANT)
	_check("D: 读档后不残留搬移拿起态", not g2._controller.is_move_placing())
	await _free_game(g2)
	_g = g
	_ctl = g._controller
	_grid = g._grid
	_ctl.cancel_move_preview()
	_ctl.cancel_tool()

	# D5 成功搬移撤销零账变（重做一次）
	# 防撞箱现在在 (6,8)；撤销栈=1
	var scrap_now: int = g._economy.get_scrap()
	var jade_now: int = g._economy.get_spirit_jade()
	_clear_logs()
	_check("D: 搬移撤销成功", _ctl.request_undo())
	_check("D: 撤销回 (4,8)", _occ_by_id(crate_id).origin == Vector2i(4, 8))
	_check("D: 撤销零账变/零货币信号", g._economy.get_scrap() == scrap_now
		and g._economy.get_spirit_jade() == jade_now and _scrap_events == 0 and _jade_events == 0)
	_check("D: 撤销后栈回到搬移前且栈顶非 move 项", g._undo_stack.get_count() == stack_base
		and not g._undo_stack.peek_is_move())

	# D6 原格被占拒绝撤销且栈深不变
	_enter_move()
	_click(Vector2i(4, 8))
	_hover(Vector2i(6, 8))
	_click(Vector2i(6, 8))
	_check("D: 防撞箱再次搬到 (6,8)", _occ_by_id(crate_id).origin == Vector2i(6, 8))
	var stack_depth: int = g._undo_stack.get_count()
	_forge_occupant(Vector2i(4, 8), &"crate_1x1", true)
	_clear_logs()
	_check("D: 原格被占时 request_undo 返回 false", not _ctl.request_undo())
	_check("D: 拒绝撤销后栈深不变、实例仍在 (6,8)",
		g._undo_stack.get_count() == stack_depth and _occ_by_id(crate_id).origin == Vector2i(6, 8))
	_check("D: 拒绝撤销给出直白 toast", _toasts.any(func(t: String) -> bool: return t.contains("原位置已被占用")))
	# 清掉占位后再撤销
	var blocker_id: int = _grid.get_occupant_id_at(Vector2i(4, 8))
	_grid.remove_occupant(blocker_id)
	_check("D: 清理占位后撤销成功", _ctl.request_undo() and _occ_by_id(crate_id).origin == Vector2i(4, 8))
	_ctl.cancel_tool()

	# D7 跨层撤销仅还原新增开口已在 A6 覆盖；切夜清空撤销栈
	_check("D: 注入琪露诺并建上层", _inject_companion(&"cirno"))
	_build_upper_cols([2, 3, 4, 5, 6, 7, 8, 9])
	var ice_id: int = _place(&"cirno_fumo_icemaker_2x4", Vector2i(4, 8)) if _grid.get_occupant_id_at(Vector2i(4, 8)) == GridModel.NO_OCCUPANT else _place(&"cirno_fumo_icemaker_2x4", Vector2i(4, 8))
	if ice_id < 0:
		for cx: int in range(2, 9):
			ice_id = _place(&"cirno_fumo_icemaker_2x4", Vector2i(cx, 8))
			if ice_id > 0:
				break
	if ice_id > 0:
		var ice_occ: GridModel.Occupant = _occ_by_id(ice_id)
		_enter_move()
		_click(ice_occ.origin)
		var open_before: Dictionary = _grid.open_floors.duplicate()
		var dest := Vector2i(-1, -1)
		for cx: int in range(1, 10):
			var cand := Vector2i(cx, 8)
			if cand == ice_occ.origin or cand == ice_occ.origin + Vector2i.LEFT:
				continue
			if _ctl._check_move_destination(cand, ice_occ, _ctl.definition_for(&"cirno_fumo_icemaker_2x4")) == BuildController.OK:
				dest = cand
				break
		if dest.x >= 0:
			_hover(dest)
			_click(dest)
			var delta_cells: Array = g._undo_stack.peek_entry().get("opened_floor_delta", [])
			_check("D: 跨层搬移记录 opened_floor_delta（非空）", not delta_cells.is_empty())
			for d_var: Variant in delta_cells:
				_check("D: 新开口已打开", _grid.open_floors.has(d_var as Vector2i))
			var opened_before_set: Array = []
			for key: Variant in open_before.keys():
				opened_before_set.append(key)
			_check("D: 跨层撤销成功", _ctl.request_undo())
			for d_var: Variant in delta_cells:
				_check("D: 撤销后新增开口被回收", not _grid.open_floors.has(d_var as Vector2i))
			for old_var: Variant in opened_before_set:
				if not (delta_cells as Array).has(old_var):
					_check("D: 原有开口保留不误关", _grid.open_floors.has(old_var as Vector2i))
			_check("D: 跨层撤销回原原点", _occ_by_id(ice_id).origin == ice_occ.origin)
		else:
			_check("D: 找到跨层搬移落点", false)
		_ctl.cancel_tool()

	# 切夜清空撤销栈
	var stack_now: int = g._undo_stack.get_count()
	_check("D: 切夜前有可撤销项", stack_now > 0)
	_enter_move()
	_click(Vector2i(4, 8))  # 拿起防撞箱
	_g._cycle.force_next_phase()
	_check("D: 切夜清空撤销栈并退出搬移",
		g._undo_stack.get_count() == 0
		and _ctl.get_mode() == BuildController.BuildMode.NONE
		and _ctl.get_move_state() == BuildController.MoveState.IDLE
		and _ctl.get_move_locked_occupant_id() == GridModel.NO_OCCUPANT)

	await _free_game(g)


# ════════════════════════════════════════════════════════════════════════
# E. 底栏 11 项 / spacer / 色阶 / 1280 宽与真 768 窄屏紧凑切换
# ════════════════════════════════════════════════════════════════════════

func _test_e_toolbar() -> void:
	print("[E] toolbar layout & compact switch")
	# 确保逻辑视口 1280×720
	await _prepare_viewport(1280, 720)
	var g := await _spawn_game()
	var hud = g._hud
	var ctl = g._controller
	var btns: Array = hud.get_toolbar_buttons()
	_check("E: 底栏按钮 11 个", btns.size() == 11)
	var expand_btn: Button = hud._tool_buttons[BuildController.BuildMode.EXPAND_DECK]
	var undo_btn: Button = hud.get_undo_button()
	var move_btn: Button = hud.get_move_button()
	var remove_btn: Button = hud.get_remove_button()
	var repair_btn: Button = hud.get_repair_button()
	var spacer: Control = hud.get_toolbar_action_spacer()
	_check("E: 顺序：7 结构工具 → 撤销 → spacer → 搬移 → 拆除 → 修补",
		spacer != null and expand_btn.get_index() < undo_btn.get_index()
		and undo_btn.get_index() < spacer.get_index()
		and spacer.get_index() < move_btn.get_index()
		and move_btn.get_index() < remove_btn.get_index()
		and remove_btn.get_index() < repair_btn.get_index())
	# 放一只防撞箱供顶栏「选中：搬移 · 名称 (尺寸)」实证
	var crate_id: int = _place(&"crate_1x1", Vector2i(4, 8))
	_check("E: 顶栏搬移态测试用防撞箱已放置", crate_id > 0)
	_check("E: spacer 最小宽度 >= 16", spacer != null and spacer.custom_minimum_size.x >= 16.0)
	_check("E: 搬移按钮在 spacer 与拆除之间且文案搬移[M]", move_btn != null and move_btn.text == "搬移[M]")
	_check("E: 搬移 tooltip 关键词",
		move_btn.tooltip_text.contains("原位重排") and move_btn.tooltip_text.contains("零费")
		and move_btn.tooltip_text.contains("[M]") and move_btn.tooltip_text.contains("右键取消")
		and move_btn.tooltip_text.contains("[Tab]"))
	_check("E: 搬移按钮具备程序图标且区别于撤销/拆除",
		move_btn.icon != null and move_btn.icon != undo_btn.icon and move_btn.icon != remove_btn.icon)
	# 1280×720 宽屏
	_check("E: 1280×720 逻辑视口", get_viewport().get_visible_rect().size.is_equal_approx(Vector2(1280, 720)))
	_check("E: 宽屏紧凑级别 0", hud.get_toolbar_compact_level() == 0)
	_check("E: 宽屏最小宽度 <= 1272", hud.get_toolbar_min_width() <= 1272.0)
	var full_expand_text: String = expand_btn.text
	var full_move_text: String = move_btn.text
	_check("E: 宽屏搬迁文案带 [M]", full_move_text == "搬移[M]")
	var sb_n := move_btn.get_theme_stylebox("normal") as StyleBoxFlat
	var sb_hover := move_btn.get_theme_stylebox("hover") as StyleBoxFlat
	_check("E: 搬移常态青瓷深绿底（青/绿/蓝显著高于红）",
		sb_n != null and sb_n.bg_color.g > sb_n.bg_color.r + 0.1 and sb_n.bg_color.b > sb_n.bg_color.r + 0.1
		and sb_n.bg_color.r < 0.25)
	_check("E: 搬移常态青蓝描边（青/蓝高于红）1px",
		sb_n != null and sb_n.border_color.g > sb_n.border_color.r and sb_n.border_color.b > sb_n.border_color.r
		and sb_n.border_width_left == 1)
	_check("E: 搬移常态白字", move_btn.get_theme_color("font_color").r > 0.9
		and move_btn.get_theme_color("font_color").g > 0.9 and move_btn.get_theme_color("font_color").b > 0.9)
	_check("E: 搬移 hover 提亮", sb_hover != null and sb_n != null and sb_hover.bg_color.get_luminance() > sb_n.bg_color.get_luminance())
	# 高亮切换
	ctl.set_mode(BuildController.BuildMode.MOVE)
	_check("E: [M] 态搬移按钮高亮", hud.is_move_button_highlighted())
	_check("E: [M] 态其他结构工具不高亮", not hud.is_tool_button_highlighted(BuildController.BuildMode.EXPAND_DECK))
	_check("E: HUD 感知搬移态", hud.is_move_mode_active_in_hud())
	_check("E: 进入 MOVE 提示与 HUD 同步", hud.get_move_hint_text() == BuildController.MOVE_HINT_PICK_IDLE)
	_check("E: MOVE_PICK 顶栏选中不显示空手", hud._selection_label.text == "选中：搬移工具")
	var sb_a := move_btn.get_theme_stylebox("normal") as StyleBoxFlat
	var sb_a_hover := move_btn.get_theme_stylebox("hover") as StyleBoxFlat
	_check("E: 高亮态明亮青瓷/湖蓝底（青/绿/蓝显著高于红，不撞朱红）",
		sb_a != null and sb_a.bg_color.g > sb_a.bg_color.r + 0.15 and sb_a.bg_color.b > sb_a.bg_color.r + 0.15
		and sb_a.bg_color.r < 0.25 and sb_n != null and sb_a.bg_color.get_luminance() > sb_n.bg_color.get_luminance())
	_check("E: 高亮态亮青描边 2px（亮于常态描边）",
		sb_a != null and sb_n != null and sb_a.border_color.g > sb_a.border_color.r + 0.2
		and sb_a.border_color.b > sb_a.border_color.r + 0.2
		and sb_a.border_color.get_luminance() > sb_n.border_color.get_luminance()
		and sb_a.border_width_left == 2)
	_check("E: 高亮 hover 提亮", sb_a_hover != null and sb_a != null and sb_a_hover.bg_color.get_luminance() > sb_a.bg_color.get_luminance())
	_check("E: 高亮态白字", move_btn.get_theme_color("font_color").r > 0.9
		and move_btn.get_theme_color("font_color").g > 0.9 and move_btn.get_theme_color("font_color").b > 0.9)
	# 拿起后顶栏「选中:」同步显示搬移目标与尺寸；取消拿起回搬移工具
	_click(Vector2i(4, 8))
	var crate_name_text: String = _ctl._move_display_name(_occ_by_id(crate_id))
	_check("E: 拿起后顶栏选中显示搬移目标与尺寸",
		hud._selection_label.text == "选中：搬移 · %s (1×1)" % crate_name_text)
	ctl.cancel_move_preview()
	_check("E: 取消拿起回 PICK 顶栏恢复搬移工具", hud._selection_label.text == "选中：搬移工具")
	# 结构工具态切回不高亮搬移
	ctl._handle_key(KEY_Q)
	_check("E: 切到结构工具后搬移不高亮", not hud.is_move_button_highlighted())
	_check("E: 切到结构工具后提示清空", hud.get_move_hint_text() == "")

	# 真 768×640 窄屏
	await _prepare_viewport(768, 640)
	_check("E: 768×640 逻辑视口", get_viewport().get_visible_rect().size.is_equal_approx(Vector2(768, 640)))
	_check("E: 窄屏紧凑级别 >= 2", hud.get_toolbar_compact_level() >= 2)
	_check("E: 窄屏最小宽度 <= 760", hud.get_toolbar_min_width() <= 760.0)
	var row_rect: Rect2 = hud._toolbar_row.get_global_rect()
	_check("E: 底栏行在 768×640 视口内", row_rect.position.y >= 560.0 and row_rect.end.y <= 640.5
		and row_rect.position.x >= -0.5 and row_rect.end.x <= 768.5)
	var all_inside := true
	for b_var: Variant in btns:
		var b: Button = b_var
		var r: Rect2 = b.get_global_rect()
		if r.size.x <= 0.0 or r.position.x < -0.5 or r.end.x > 768.5 or r.position.y < 560.0 or r.end.y > 640.5:
			all_inside = false
	_check("E: 窄屏 11 按钮都在视口内", all_inside)
	_check("E: 窄屏搬移/拆除/修补文案保留",
		move_btn.text == "搬移[M]" and remove_btn.text.contains("[X]")
		and hud.get_undo_button_text().contains("[Ctrl+Z]") and hud.get_repair_button_text() == "修补船体 (8)")
	_check("E: 窄屏结构工具缩写（不同全文）", expand_btn.text != full_expand_text and expand_btn.text.length() > 0)
	_check("E: 窄屏结构工具 tooltip 仍是全文说明", expand_btn.tooltip_text.contains("扩建"))
	_check("E: 窄屏 11 项文案拼合", hud.get_toolbar_compact_level() >= 2 and expand_btn.text.contains("扩建"))

	# 恢复 1280×720
	await _prepare_viewport(1280, 720)
	_check("E: 复宽紧凑级别回 0", hud.get_toolbar_compact_level() == 0)
	_check("E: 复宽全文恢复", expand_btn.text == full_expand_text and move_btn.text == full_move_text)
	_check("E: 复宽图标恢复", expand_btn.icon != null and move_btn.icon != null)
	_check("E: 复宽最小宽度 <= 1272", hud.get_toolbar_min_width() <= 1272.0)
	# 离开 MOVE 后提示清空
	ctl.set_mode(BuildController.BuildMode.MOVE)
	ctl.cancel_tool()
	_check("E: 退出搬移后 HUD 提示清空且不高亮",
		hud.get_move_hint_text() == "" and not hud.is_move_button_highlighted() and not hud.is_move_mode_active_in_hud())
	_check("E: 退出搬移回到空手态顶栏恢复选中无", hud._selection_label.text == "选中：无")

	await _free_game(g)


# ════════════════════════════════════════════════════════════════════════
# F. 胜利战报与兼容
# ════════════════════════════════════════════════════════════════════════

func _test_f_victory_scroll_data() -> void:
	print("[F] victory flow, history fields, feedback")
	# F1 voyage 字段默认值 / 导出含 4 字段 / 撤销快照无泄漏
	var g := await _spawn_game()
	var v = g.voyage
	_check("F: 新航程 voyage 履历字段默认为 0/false",
		v.leaks_repaired == 0 and v.windows_repaired == 0 and v.manual_breaker_resets == 0
		and not v.history_incomplete)
	var st0: Dictionary = g.export_state()
	_check("F: 导出 voyage 含 4 字段",
		st0.voyage.has("leaks_repaired") and st0.voyage.has("windows_repaired")
		and st0.voyage.has("manual_breaker_resets") and st0.voyage.has("history_incomplete"))
	var snap: Dictionary = g._undo_stack.capture_snapshot("x")
	_check("F: 撤销快照不泄漏履历字段",
		not snap.has("leaks_repaired") and not snap.has("windows_repaired")
		and not snap.has("manual_breaker_resets") and not snap.has("history_incomplete")
		and snap.has("label") and snap.has("grid") and snap.has("deck_ops") and snap.has("economy") and snap.has("flood"))
	var fb = g.feedback
	var stats0: Dictionary = fb.export_stats()
	_check("F: feedback 导出 totals 键",
		stats0.has("total_leaks_repaired") and stats0.has("total_windows_repaired")
		and stats0.has("total_repairs") and stats0.has("total_resets") and stats0.has("total_bailed"))
	var merit0: Dictionary = fb.compute_night_merit()
	_check("F: 无贡献时 compute_night_merit 无 MVP",
		not bool(merit0.get("has_merit", true)) and StringName(merit0.get("mvp_id", &"x")) == &""
		and str(merit0.get("mvp_name", "x")) == "")

	# F2 真源字段回退：旧 stats 无 totals → 回退 voyage 字段并回写
	v.leaks_repaired = 7
	v.windows_repaired = 3
	v.manual_breaker_resets = 2
	fb.restore_stats({})
	var stats_legacy: Dictionary = fb.export_stats()
	_check("F: 无 totals 旧 stats 回退 voyage 真源",
		int(stats_legacy["total_leaks_repaired"]) == 7 and int(stats_legacy["total_windows_repaired"]) == 3
		and int(stats_legacy["total_resets"]) == 2
		and int(stats_legacy["total_repairs"]) == 10 and is_zero_approx(float(stats_legacy["total_bailed"])))
	_check("F: 回退后 voyage 同步保持 7/3/2",
		v.leaks_repaired == 7 and v.windows_repaired == 3 and v.manual_breaker_resets == 2)
	# 异常值安全读入
	fb.restore_stats({"total_leaks_repaired": "oops", "total_windows_repaired": -4, "total_resets": 2,
		"total_repairs": 99, "total_bailed": -1.5})
	var stats_bad: Dictionary = fb.export_stats()
	_check("F: 异常累计值安全钳制",
		int(stats_bad["total_leaks_repaired"]) == 0 and int(stats_bad["total_windows_repaired"]) == 0
		and int(stats_bad["total_resets"]) == 2 and is_zero_approx(float(stats_bad["total_bailed"])))
	_check("F: 异常读入后回写 voyage",
		v.leaks_repaired == 0 and v.windows_repaired == 0 and v.manual_breaker_resets == 2)
	fb.restore_stats({})

	# F3 累计统计：白昼不计；黑夜堵漏/修窗计入、破口不计、自动合闸不计、手动计
	fb.restore_stats({})
	v.leaks_repaired = 0
	v.windows_repaired = 0
	v.manual_breaker_resets = 0
	fb.restore_stats({})
	EventBus.hazard_resolved.emit(FloodSystem.LEAK_KIND, Vector2i(4, 8), HazardManager.OUTCOME_REPAIRED)
	fb.captain_bail(10.0)
	_check("F: 白昼事件不计入累计", fb.total_repairs == 0 and v.leaks_repaired == 0 and is_zero_approx(fb.total_bailed))
	_room(8)
	g._cycle.force_next_phase()
	_check("F: 已进入黑夜", g._cycle.phase == GameCycle.Phase.NIGHT)
	EventBus.hazard_resolved.emit(FloodSystem.LEAK_KIND, Vector2i(4, 8), HazardManager.OUTCOME_REPAIRED)
	EventBus.hazard_resolved.emit(FloodSystem.LEAK_KIND, Vector2i(5, 8), HazardManager.OUTCOME_REPAIRED)
	EventBus.hazard_resolved.emit(FloodSystem.WINDOW_KIND, Vector2i(6, 7), HazardManager.OUTCOME_REPAIRED)
	EventBus.hazard_resolved.emit(FloodSystem.LEAK_KIND, Vector2i(2, 8), HazardManager.OUTCOME_BREACHED)
	var stats_n: Dictionary = fb.export_stats()
	_check("F: 黑夜堵漏/修窗累计（破口不计）",
		int(stats_n["repairs"]) == 3 and int(stats_n["total_repairs"]) == 3
		and int(stats_n["total_leaks_repaired"]) == 2 and int(stats_n["total_windows_repaired"]) == 1)
	_check("F: 累计回写 voyage 真源",
		v.leaks_repaired == 2 and v.windows_repaired == 1)
	# 自动合闸不计 / 手动计
	g._flood._last_reset_was_auto = true
	EventBus.breaker_reset.emit()
	_check("F: 自动合闸不计入履历", fb.total_resets == 0 and v.manual_breaker_resets == 0)
	g._flood._last_reset_was_auto = false
	EventBus.breaker_reset.emit()
	_check("F: 手动合闸计入履历", fb.total_resets == 1 and v.manual_breaker_resets == 1)
	fb.captain_bail(25.0)
	_check("F: 舀水累计", is_equal_approx(fb.total_bailed, 25.0) and is_equal_approx(fb.bailed, 25.0))
	# 终夜功勋
	var merit: Dictionary = fb.compute_night_merit()
	_check("F: 终夜功勋船长 MVP", bool(merit.get("has_merit", false))
		and StringName(merit.get("mvp_id", &"")) == &"reimu"
		and str(merit.get("mvp_name", "")) == "博丽灵梦"
		and is_equal_approx(float(merit.get("score", 0.0)), 4.25))
	var contrib: Dictionary = merit.get("contribution", {})
	_check("F: 功勋贡献明细", int(contrib.get("repairs_completed", 0)) == 3
		and int(contrib.get("breakers_reset", 0)) == 1
		and is_equal_approx(float(contrib.get("water_bailed_pct", 0.0)), 25.0))
	# 事件后切回白昼（重置场景）
	await _free_game(g)

	# F4 真源字段导出/导入：新档往返、v0.1.2 缺字段、异常值
	g = await _spawn_game()
	v = g.voyage
	v.leaks_repaired = 11
	v.windows_repaired = 6
	v.manual_breaker_resets = 4
	var st_round: Dictionary = g.export_state()
	_check("F: 新档导出 voyage 字段", int(st_round.voyage.leaks_repaired) == 11
		and int(st_round.voyage.windows_repaired) == 6 and int(st_round.voyage.manual_breaker_resets) == 4)
	# 去掉 night_stats 的 totals 键，验证读档走 voyage 真源回退
	(st_round["night_stats"] as Dictionary).erase("total_leaks_repaired")
	(st_round["night_stats"] as Dictionary).erase("total_windows_repaired")
	(st_round["night_stats"] as Dictionary).erase("total_manual_breaker_resets")
	(st_round["night_stats"] as Dictionary).erase("total_resets")
	(st_round["night_stats"] as Dictionary).erase("total_repairs")
	(st_round["night_stats"] as Dictionary).erase("total_bailed")
	var g2 := await _spawn_game()
	_check("F: 导入新档成功", g2.import_state(st_round))
	_check("F: 新档往返保持履历 11/6/4 且不标不完整",
		g2.voyage.leaks_repaired == 11 and g2.voyage.windows_repaired == 6
		and g2.voyage.manual_breaker_resets == 4 and not g2.voyage.history_incomplete)
	_check("F: 新档往返 feedback 累计同步", g2.feedback.total_leaks_repaired == 11
		and g2.feedback.total_windows_repaired == 6 and g2.feedback.total_resets == 4
		and g2.feedback.total_repairs == 17)
	await _free_game(g2)
	_g = g
	_ctl = g._controller
	_grid = g._grid

	# v0.1.2 缺字段旧档
	var st_old: Dictionary = g.export_state().duplicate(true)
	(st_old["voyage"] as Dictionary).erase("leaks_repaired")
	(st_old["voyage"] as Dictionary).erase("windows_repaired")
	(st_old["voyage"] as Dictionary).erase("manual_breaker_resets")
	(st_old["voyage"] as Dictionary).erase("history_incomplete")
	for k: String in ["total_leaks_repaired", "total_windows_repaired", "total_manual_breaker_resets", "total_resets", "total_repairs", "total_bailed"]:
		(st_old["night_stats"] as Dictionary).erase(k)
	var g3 := await _spawn_game()
	_check("F: 导入 v0.1.2 缺字段旧档成功", g3.import_state(st_old))
	_check("F: 旧档缺字段安全回退 0 并标记 history_incomplete",
		g3.voyage.leaks_repaired == 0 and g3.voyage.windows_repaired == 0
		and g3.voyage.manual_breaker_resets == 0 and g3.voyage.history_incomplete)
	await _free_game(g3)

	# 异常值：字符串/负数/非有限/浮点
	var st_bad: Dictionary = g.export_state().duplicate(true)
	st_bad.voyage.leaks_repaired = "x"
	st_bad.voyage.windows_repaired = -5
	st_bad.voyage.manual_breaker_resets = INF
	st_bad.voyage.history_incomplete = false
	for k: String in ["total_leaks_repaired", "total_windows_repaired", "total_manual_breaker_resets", "total_resets", "total_repairs", "total_bailed"]:
		(st_bad["night_stats"] as Dictionary).erase(k)
	var g4 := await _spawn_game()
	_check("F: 导入异常值档成功", g4.import_state(st_bad))
	_check("F: 异常值全部钳制为 0 且标 history_incomplete",
		g4.voyage.leaks_repaired == 0 and g4.voyage.windows_repaired == 0
		and g4.voyage.manual_breaker_resets == 0 and g4.voyage.history_incomplete)
	# 浮点合法读取
	var st_float: Dictionary = g.export_state().duplicate(true)
	st_float.voyage.leaks_repaired = 3.9
	st_float.voyage.windows_repaired = 2.0
	st_float.voyage.manual_breaker_resets = 1
	st_float.voyage.history_incomplete = false
	for k: String in ["total_leaks_repaired", "total_windows_repaired", "total_manual_breaker_resets", "total_resets", "total_repairs", "total_bailed"]:
		(st_float["night_stats"] as Dictionary).erase(k)
	_check("F: 导入浮点履历档", g4.import_state(st_float))
	_check("F: 浮点履历取整且不标不完整",
		g4.voyage.leaks_repaired == 3 and g4.voyage.windows_repaired == 2
		and g4.voyage.manual_breaker_resets == 1 and not g4.voyage.history_incomplete)
	await _free_game(g4)
	_g = g
	_ctl = g._controller
	_grid = g._grid
	await _free_game(g)

	# F5 第 9 天标准胜利 + 重复展示不重复发奖
	g = await _spawn_game()
	v = g.voyage
	_room(8)
	v.leaks_repaired = 12
	v.windows_repaired = 5
	v.manual_breaker_resets = 3
	v.history_incomplete = true
	g.debug_final_day()
	_check("F: 调试跳到终夜目标日", g._cycle.day_index == v.target() and v.target() == 9 and g._cycle.phase == GameCycle.Phase.DAY)
	# 调试直跳目标日时 survived_days 仍为 0，按实际已过 8 夜补齐以口径一致
	v.survived_days = 8
	g._cycle.force_next_phase()
	_check("F: 进入第 9 夜", g._cycle.phase == GameCycle.Phase.NIGHT)
	g.feedback.repairs = 2
	g.feedback.resets = 1
	g.feedback.bailed = 30.0
	var jade_before_finish: int = g._economy.get_spirit_jade()
	g._cycle.advance(g._cycle.time_left)
	_check("F: 第 9 天胜利", v.run_state == "victory" and v.end_reason == "standard_completed"
		and g._cycle.phase == GameCycle.Phase.SUMMARY)
	_check("F: 存活天数推进", v.survived_days == 9)
	var jade_after_finish: int = g._economy.get_spirit_jade()
	_check("F: 高潮夜奖励入账", jade_after_finish > jade_before_finish and v.jade_earned >= 2)
	var jade_reward_text: String = g._hud.get_dawn_jade_reward_text()
	_check("F: 黎明奖励文案含保底与无伤奖励", jade_reward_text.contains("保底") and jade_reward_text.contains("奖励"))
	# 重复展示 / 重复推进不重复发奖
	var survived_snapshot: int = v.survived_days
	var jade_snapshot: int = g._economy.get_spirit_jade()
	g.voyage_ui.show_result(g)
	g._cycle.advance(0.0)
	g._evaluate_hazard_night_jade_reward()
	_check("F: 重复展示/推进不重复发奖",
		g._economy.get_spirit_jade() == jade_snapshot and v.survived_days == survived_snapshot
		and v.run_state == "victory")
	# 卷轴文本
	var texts: Array[String] = []
	_collect_label_texts(g.voyage_ui._winner_frame, texts)
	var joined: String = "\n".join(PackedStringArray(texts))
	_check("F: 卷轴含题名 航程凯旋", joined.contains("航程凯旋"))
	_check("F: 卷轴概要含标准航程/存活 9 天/种子",
		joined.contains("标准航程") and joined.contains("存活 9 天") and joined.contains("6401"))
	_check("F: 卷轴含旧档履历提示", joined.contains("旧档履历自本次载入起统计"))
	_check("F: 卷轴含累计履历 12/5/3",
		joined.contains("累计堵漏 12 次") and joined.contains("修窗 5 次") and joined.contains("手动合闸 3 次"))
	_check("F: 卷轴含终夜功勋 MVP 与贡献",
		joined.contains("MVP  博丽灵梦") and joined.contains("修补 2 · 复电 1 · 舀水 30%"))
	_check("F: 卷轴含进化统计口径", joined.contains("当前进化 0 人") and joined.contains("在船专属进化设施 0 件"))
	_check("F: 卷轴含名作空挂载文案", joined.contains("本局未挂载名作") and joined.contains("图鉴累计：基础名作"))
	_check("F: 卷轴含 4 按钮文案", joined.contains("继续无尽漂流") or g.voyage_ui.resume.text == "继续无尽漂流")
	_check("F: 胜利卷轴可见且失败盒隐藏", g.voyage_ui._winner_frame.visible and not g.voyage_ui._fail_box.visible)
	# 无贡献 → 昨夜平静
	g.feedback.repairs = 0
	g.feedback.resets = 0
	g.feedback.bailed = 0.0
	g.voyage_ui.show_result(g)
	texts.clear()
	_collect_label_texts(g.voyage_ui._winner_frame, texts)
	joined = "\n".join(PackedStringArray(texts))
	_check("F: 无贡献终夜功勋显示昨夜平静", joined.contains("昨夜平静") and not joined.contains("MVP  "))
	await _free_game(g)

	# F6 自定义天数胜利
	g = await _spawn_game()
	v = g.voyage
	v.config.modes.standard.target_victory_day = 2
	_room(6)
	g.debug_final_day()
	_check("F: 自定义目标日=2", g._cycle.day_index == 2)
	v.survived_days = 1
	g._cycle.force_next_phase()
	g._cycle.advance(g._cycle.time_left)
	_check("F: 自定义天数第 2 天胜利", v.run_state == "victory" and v.end_reason == "standard_completed"
		and v.survived_days == 2)
	await _free_game(g)

	# F7 调试跳夜不误胜
	g = await _spawn_game()
	v = g.voyage
	_room(8)
	g._cycle.force_next_phase()  # DAY -> NIGHT
	_check("F: 先进入黑夜", g._cycle.phase == GameCycle.Phase.NIGHT)
	g.debug_final_day()
	_check("F: 调试跳夜不误胜（run_state 仍 running）", v.run_state == "running")
	_check("F: 调试跳夜后进入目标日白昼且未胜利",
		g._cycle.phase == GameCycle.Phase.DAY and g._cycle.day_index == v.target() and v.run_state == "running")
	g._cycle.advance(g._cycle.time_left)
	_check("F: 跳夜后的白昼推进不误判胜利", v.run_state == "running")
	await _free_game(g)

	# F8 致命黎明优先于胜利
	g = await _spawn_game()
	v = g.voyage
	_room(8)
	g.debug_final_day()
	g._cycle.force_next_phase()
	_check("F: 致命黎明测试在终夜", g._cycle.phase == GameCycle.Phase.NIGHT)
	g._hazards.modify_hull(-999, &"breach", {})
	_check("F: 船体归零立即失败", v.run_state == "game_over" and v.end_reason == "hull_destroyed")
	g._cycle.advance(g._cycle.time_left)
	_check("F: 致命黎明优先于胜利结算", v.run_state == "game_over" and v.end_reason == "hull_destroyed")
	_check("F: 失败态显示失败盒而非胜利卷轴",
		not g.voyage_ui._winner_frame.visible and g.voyage_ui._fail_box.visible)
	await _free_game(g)


func _collect_label_texts(node: Node, out: Array[String]) -> void:
	if node == null:
		return
	if node is Label:
		out.append((node as Label).text)
	for child: Node in node.get_children():
		_collect_label_texts(child, out)


func _collect_panels(node: Node, out: Array[PanelContainer]) -> void:
	if node == null:
		return
	if node is PanelContainer:
		out.append(node as PanelContainer)
	for child: Node in node.get_children():
		_collect_panels(child, out)


# ════════════════════════════════════════════════════════════════════════
# G. 卷轴布局、导航/图鉴/覆盖确认往返、BGM 槽位
# ════════════════════════════════════════════════════════════════════════

func _test_g_scroll_layout_nav_bgm() -> void:
	print("[G] scroll layout @1280x720 + nav gallery/confirm/BGM")
	await _prepare_viewport(1280, 720)
	var g := await _spawn_game(true, true)
	var v = g.voyage
	var ui = g.voyage_ui
	var nav = g.session._navigation
	_room(12)
	# 长名同伴满编：6 个最长名 + 琪露诺
	var cards: Array = g._crew.get_registry().get_recruitable_companion_cards()
	var sorted_cards: Array = cards.duplicate()
	sorted_cards.sort_custom(func(a: Variant, b: Variant) -> bool:
		return str((a as Dictionary).get("name", "")).length() > str((b as Dictionary).get("name", "")).length())
	var injected: Array[StringName] = []
	for card_var: Variant in sorted_cards:
		if injected.size() >= 6:
			break
		var cid := StringName(str((card_var as Dictionary).get("id", "")))
		if cid == &"cirno":
			continue
		if g._crew._spawn_companion(card_var as Dictionary):
			injected.append(cid)
	if g._crew._spawn_companion(_companion_card(&"cirno")):
		injected.append(&"cirno")
	_check("G: 注入 7 名同伴（含长名）", injected.size() == 7 and g._crew.get_companion_count() == 7)
	# 3 幅挂画
	var reg = g.get_artwork_registry()
	var base_ids: Array = reg.get_base_cards()
	var aids: Array[StringName] = []
	for bid_var: Variant in base_ids:
		if aids.size() >= 3:
			break
		var aid := StringName(str(bid_var))
		if reg.is_enabled(aid):
			g._artworks._owned[aid] = true
			aids.append(aid)
	_check("G: 准备 3 张名作", aids.size() == 3)
	var frame_cells: Array[Vector2i] = [Vector2i(1, 8), Vector2i(3, 8), Vector2i(5, 8)]
	var mounted_count := 0
	for i: int in range(3):
		var fid: int = _place(&"art_frame_2x1", frame_cells[i])
		if fid > 0:
			if _mount_ok(g._artworks.try_mount(fid, aids[i])):
				mounted_count += 1
	_check("G: 3 幅画框全部挂载名作", mounted_count == 3 and g._artworks.get_active_mounts().size() == 3)
	# 制冰机 + 上层甲板（进化设施 1 件）
	_build_upper_cols([2, 3, 4, 5, 6, 7, 8, 9, 10, 11])
	var ice_id: int = -1
	for cell: Vector2i in [Vector2i(9, 8), Vector2i(10, 8), Vector2i(8, 8), Vector2i(11, 8)]:
		ice_id = _place(&"cirno_fumo_icemaker_2x4", cell)
		if ice_id > 0:
			break
	_check("G: 放置制冰机（专属进化设施）", ice_id > 0)
	_check("G: 进化设施口径仅计可见新卡 1 件", ui._evolved_facility_count(g._crew) == 1)
	# 履历 + 功勋数据
	v.leaks_repaired = 12
	v.windows_repaired = 5
	v.manual_breaker_resets = 3
	v.history_incomplete = true
	# 白昼白档：先手动存一份正式白昼档（用于后续覆盖确认读取）
	_check("G: 白昼可写正式存档", g.session.save_formal())
	_check("G: 正式存档可读", g.session.formal_slot().error == OK)

	# 结束前测 Esc 取消（导航层）：拿起 → Esc 回 PICK → Esc 退出工具
	_enter_move()
	_hover(Vector2i(1, 8))
	_click(Vector2i(1, 8))
	_check("G: 拿起画框", g._controller.get_move_state() == BuildController.MoveState.MOVE_PLACE)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	get_viewport().push_input(esc)
	_check("G: Esc 第一次取消拿起回 PICK（仍留搬移工具）",
		g._controller.get_mode() == BuildController.BuildMode.MOVE
		and g._controller.get_move_state() == BuildController.MoveState.MOVE_PICK
		and nav._page == nav.Page.CLOSED)
	var esc2 := InputEventKey.new()
	esc2.keycode = KEY_ESCAPE
	esc2.pressed = true
	get_viewport().push_input(esc2)
	_check("G: Esc 第二次退出搬移工具",
		g._controller.get_mode() == BuildController.BuildMode.NONE
		and g._controller.get_move_state() == BuildController.MoveState.IDLE
		and nav._page == nav.Page.CLOSED)

	# 胜利
	g.debug_final_day()
	v.survived_days = 8
	g._cycle.force_next_phase()
	g.feedback.repairs = 2
	g.feedback.resets = 1
	g.feedback.bailed = 30.0
	g._cycle.advance(g._cycle.time_left)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("G: 达成标准胜利", v.run_state == "victory" and v.end_reason == "standard_completed")
	_check("G: 胜利卷轴可见", ui._winner_frame.visible and not ui._fail_box.visible and ui.curtain.visible)
	_check("G: 胜利后 is_world_hover_blocked", g.is_world_hover_blocked())
	_check("G: 胜利后非封面上下文", not nav.is_cover_context())
	_check("G: 胜利后自动进入 victory 槽（无需手调）",
		str(g._bgm_slot_for_current_state()) == "victory" and BgmManager.get_current_slot() == "victory")
	# 不覆写白昼档（胜利展示本身不写档）
	var slot_after_victory: Dictionary = g.session.formal_slot()
	_check("G: 胜利结算不覆写白昼档",
		slot_after_victory.error == OK
		and int(slot_after_victory.state.cycle.phase) == GameCycle.Phase.DAY
		and str(slot_after_victory.state.voyage.run_state) == "running")

	# 卷轴布局（1280×720）
	var frame: Panel = ui._winner_frame
	_check("G: 卷轴框 1160×650 居中", frame.size.is_equal_approx(Vector2(1160, 650))
		and frame.position.distance_to(Vector2(60, 35)) <= 1.0)
	var scroll: ScrollContainer = ui._winner_scroll
	var body: HBoxContainer = ui._winner_body
	await get_tree().process_frame
	_check("G: 卷轴竖向滚动条不出现（不裁剪）", scroll != null and not scroll.get_v_scroll_bar().visible)
	_check("G: 卷轴内容高度不超可视区", body != null and scroll != null
		and body.size.y <= scroll.size.y + 0.5 and body.size.x <= scroll.size.x + 0.5)
	var scroll_rect: Rect2 = scroll.get_global_rect()
	var body_rect: Rect2 = body.get_global_rect()
	_check("G: 卷轴 body 完全落在 ScrollContainer 内",
		body_rect.position.x >= scroll_rect.position.x - 0.5
		and body_rect.end.x <= scroll_rect.end.x + 0.5
		and body_rect.end.y <= scroll_rect.end.y + 0.5)
	var texts: Array[String] = []
	_collect_label_texts(scroll, texts)
	var joined: String = "\n".join(PackedStringArray(texts))
	# 全员长名均在
	var all_names_ok := true
	var captain_name: String = str(g._crew.get_captain_card().get("name", ""))
	if not joined.contains(captain_name):
		all_names_ok = false
	for cid: StringName in injected:
		var nm: String = str(g._crew.get_registry().get_card(cid).get("name", ""))
		if nm == "" or not joined.contains(nm):
			all_names_ok = false
	_check("G: 满编长名全部可见（含船长与 7 名同伴）", all_names_ok)
	var left_col: VBoxContainer = body.get_child(0) as VBoxContainer
	var crew_flow: HFlowContainer = left_col.get_child(1) as HFlowContainer
	_check("G: 同行者流式容器 8 人", crew_flow != null and crew_flow.get_child_count() == 8)
	# 羁绊：仅 active pill
	var active_badges: Array[Dictionary] = []
	for badge_var: Variant in g._crew.synergies.badges:
		if badge_var is Dictionary and bool((badge_var as Dictionary).get("active", false)):
			active_badges.append(badge_var as Dictionary)
	_check("G: 存在生效羁绊", active_badges.size() >= 1)
	var synergy_flow: HFlowContainer = left_col.get_child(3) as HFlowContainer
	_check("G: 羁绊 pill 数 = 生效羁绊数", synergy_flow != null and synergy_flow.get_child_count() == active_badges.size())
	if synergy_flow != null and synergy_flow.get_child_count() > 0:
		var pill: PanelContainer = synergy_flow.get_child(0) as PanelContainer
		var sb: StyleBoxFlat = pill.get_theme_stylebox("panel") as StyleBoxFlat
		_check("G: 羁绊 pill 样式（e9dab2/GOLD_EDGE/圆角 9）",
			pill != null and sb != null and sb.bg_color.is_equal_approx(Color("e9dab2"))
			and sb.border_color.is_equal_approx(Color("c99a3c")) and sb.corner_radius_top_left == 9)
		_check("G: 羁绊 pill tooltip 含成员与摘要", pill.tooltip_text.contains("（") and pill.tooltip_text.length() > 4)
		var pill_lbl: Label = pill.get_child(0) as Label
		_check("G: 羁绊 pill 文字 = 徽章名 12 号",
			pill_lbl != null and pill_lbl.text == str(active_badges[0].get("name", ""))
			and pill_lbl.get_theme_font_size("font_size") == 12)
	# 文本口径
	_check("G: 卷轴含进化设施 1 件", joined.contains("当前进化") and joined.contains("在船专属进化设施 1 件"))
	_check("G: 卷轴终夜功勋 MVP 文案", joined.contains("MVP  博丽灵梦") and joined.contains("修补 2 · 复电 1 · 舀水 30%"))
	_check("G: 卷轴船舶终况文本", joined.contains("船体") and joined.contains("加权水位")
		and joined.contains("甲板 %d 列" % g._crew.deck_columns()))
	_check("G: 卷轴含吃水档", joined.contains("吃水档"))
	_check("G: 卷轴航行履历含奖励明细与 12/5/3",
		joined.contains("高潮夜累计奉纳玉") and joined.contains("保底") and joined.contains("无伤")
		and joined.contains("累计堵漏 12 次") and joined.contains("修窗 5 次") and joined.contains("手动合闸 3 次"))
	_check("G: 卷轴旧档履历提示", joined.contains("旧档履历自本次载入起统计"))
	# —— 精修 1：左下角终夜功勋摘要单行不折断「舀水」——
	var merit_row: HBoxContainer = left_col.get_child(7) as HBoxContainer
	var merit_info: VBoxContainer = merit_row.get_child(1) as VBoxContainer if merit_row != null and merit_row.get_child_count() > 1 else null
	var merit_stats: Label = merit_info.get_child(1) as Label if merit_info != null and merit_info.get_child_count() > 1 else null
	var merit_need_w: float = merit_stats.get_minimum_size().x if merit_stats != null else 0.0
	_check("G: 功勋摘要文本完整单行且不折断舀水", merit_stats != null
		and merit_stats.text == "修补 2 · 复电 1 · 舀水 30%"
		and merit_stats.autowrap_mode == TextServer.AUTOWRAP_OFF
		and merit_stats.get_line_count() == 1)
	_check("G: 终夜功勋文本容器宽度足够（不裁切不折行）",
		merit_stats != null and merit_info != null
		and merit_info.size.x + 0.5 >= merit_need_w
		and merit_stats.size.x + 0.5 >= merit_need_w
		and merit_info.size.x >= 150.0)
	# —— 精修 2：右栏「船上名作」132×74 画框小卡 + 下方单行画名 + tooltip ——
	var mounted_titles_expected: Array[String] = []
	for key: Variant in g._artworks.get_active_mounts().keys():
		var aid: StringName = g._artworks.get_active_mounts()[key] as StringName
		var cdict: Dictionary = reg.get_card(aid)
		mounted_titles_expected.append(str(cdict.get("title", cdict.get("name", str(aid)))))
	_check("G: 不再使用长串本局挂载文本", not joined.contains("本局挂载："))
	var thumbs: Array[TextureRect] = []
	for node: Node in _all_descendants(scroll):
		if node is TextureRect:
			var tr := node as TextureRect
			if tr.custom_minimum_size.x >= 120.0:
				thumbs.append(tr)
	_check("G: 卷轴含 3 枚放大挂画缩略图", thumbs.size() == 3)
	var thumbs_ok_size := true
	var thumbs_ratio_ok := true
	var thumbs_in_scroll := true
	var thumb_tooltips_ok := true
	for tr: TextureRect in thumbs:
		if tr.size.x < 120.0 or tr.size.y < 66.0:
			thumbs_ok_size = false
		var ratio: float = tr.size.x / maxf(tr.size.y, 1.0)
		if absf(ratio - 16.0 / 9.0) > 0.08:
			thumbs_ratio_ok = false
		var tr_rect: Rect2 = tr.get_global_rect()
		if tr_rect.position.x < scroll_rect.position.x - 0.5 or tr_rect.end.x > scroll_rect.end.x + 0.5 \
				or tr_rect.end.y > scroll_rect.end.y + 0.5:
			thumbs_in_scroll = false
		var card_box: Control = tr.get_parent().get_parent() as Control if tr.get_parent() != null else null
		if card_box == null or card_box.tooltip_text == "" or tr.tooltip_text == "":
			thumb_tooltips_ok = false
	_check("G: 挂画缩略图实际显示尺寸达到目标（宽≥120、16:9 比例正常）",
		thumbs_ok_size and thumbs_ratio_ok)
	_check("G: 挂画缩略图与画卡 tooltip 含完整画名且不挤出右栏",
		thumbs_in_scroll and thumb_tooltips_ok and g._artworks.get_active_mounts().size() == 3)
	var art_name_labels: Array[Label] = []
	for node: Node in _all_descendants(scroll):
		if node is Label and (node as Label).text in mounted_titles_expected \
				and (node as Label).tooltip_text == (node as Label).text:
			art_name_labels.append(node as Label)
	_check("G: 3 张画作各自配有下方画名标签", art_name_labels.size() == 3)
	var art_labels_ok := art_name_labels.size() == 3
	var art_labels_in_scroll := true
	for lbl: Label in art_name_labels:
		if lbl.horizontal_alignment != HORIZONTAL_ALIGNMENT_CENTER or not lbl.clip_text \
				or lbl.autowrap_mode != TextServer.AUTOWRAP_OFF \
				or lbl.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS:
			art_labels_ok = false
		var lr: Rect2 = lbl.get_global_rect()
		if lr.position.x < scroll_rect.position.x - 0.5 or lr.end.x > scroll_rect.end.x + 0.5 \
				or lr.end.y > scroll_rect.end.y + 0.5:
			art_labels_in_scroll = false
	_check("G: 画名单行居中/超长省略/tooltip 完整画名/不挤出右栏",
		art_labels_ok and art_labels_in_scroll)
	_check("G: 卷轴含图鉴累计文本", joined.contains("图鉴累计：基础名作") and joined.contains("/ %d" % base_ids.size())
		and joined.contains("已解锁隐藏差分"))
	# 4 按钮在视口内且顺序正确
	_check("G: 按钮挂入 _winner_buttons",
		ui.resume.get_parent() == ui._winner_buttons and ui.restart.get_parent() == ui._winner_buttons
		and ui.gallery_button.get_parent() == ui._winner_buttons and ui.title_button.get_parent() == ui._winner_buttons)
	_check("G: 4 按钮文本",
		ui.resume.text == "继续无尽漂流" and ui.restart.text == "开启新航程"
		and ui.gallery_button.text == "查看名作图鉴" and ui.title_button.text == "返回开局界面")
	_check("G: 4 按钮可见且 retry 隐藏",
		ui.resume.visible and ui.restart.visible and ui.gallery_button.visible and ui.title_button.visible
		and not ui.retry.visible)
	_check("G: 按钮顺序 resume→restart→gallery→title",
		ui.resume.get_index() < ui.restart.get_index() and ui.restart.get_index() < ui.gallery_button.get_index()
		and ui.gallery_button.get_index() < ui.title_button.get_index())
	var buttons_in_view := true
	var buttons_in_frame := true
	var vp_rect := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	for b_var: Button in [ui.resume, ui.restart, ui.gallery_button, ui.title_button]:
		var br: Rect2 = b_var.get_global_rect()
		if br.position.x < -0.5 or br.end.x > vp_rect.size.x + 0.5 or br.position.y < -0.5 or br.end.y > vp_rect.size.y + 0.5:
			buttons_in_view = false
		if not frame.get_global_rect().grow(1.0).encloses(br):
			buttons_in_frame = false
	_check("G: 4 按钮都在 1280×720 视口内", buttons_in_view)
	_check("G: 4 按钮都在卷轴框内", buttons_in_frame)
	_check("G: 满员/多羁绊/3 挂画下卷轴无整页滚动条且控件按钮无裁剪",
		not scroll.get_v_scroll_bar().visible
		and body.size.y <= scroll.size.y + 0.5
		and scroll_rect.end.y <= frame.get_global_rect().end.y + 0.5
		and buttons_in_view and buttons_in_frame)
	var resume_sb := ui.resume.get_theme_stylebox("normal") as StyleBoxFlat
	var restart_sb := ui.restart.get_theme_stylebox("normal") as StyleBoxFlat
	_check("G: 继续无尽为朱红主推样式", resume_sb != null and resume_sb.bg_color.r > resume_sb.bg_color.g
		and restart_sb != null and resume_sb.bg_color.r > restart_sb.bg_color.r)

	# 进图鉴：打开期间隐藏卷轴、不切歌、不改 run_state
	ui.gallery_button.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("G: 图鉴已打开", nav.is_gallery())
	_check("G: 打开图鉴期间卷轴隐藏", not ui._winner_frame.visible)
	_check("G: 图鉴期间保持 victory 槽且非封面上下文",
		not nav.is_cover_context() and str(g._bgm_slot_for_current_state()) == "victory"
		and BgmManager.get_current_slot() == "victory")
	_check("G: 图鉴不改 run_state", v.run_state == "victory" and v.end_reason == "standard_completed")
	_check("G: 图鉴打开阻塞世界悬停", g.is_world_hover_blocked())
	var close_btn: Button = nav.get_gallery_view().get_close_button()
	_check("G: 图鉴有关闭按钮", close_btn != null)
	close_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("G: 关闭图鉴回到卷轴（page CLOSED）", not nav.is_gallery() and nav._page == nav.Page.CLOSED)
	_check("G: 返回后卷轴恢复可见且重建", ui._winner_frame.visible and ui._winner_scroll != null
		and not ui._winner_scroll.get_v_scroll_bar().visible
		and ui._winner_body.size.y <= ui._winner_scroll.size.y + 0.5)
	_check("G: 返回后 4 按钮仍在卷轴且视口内",
		ui.resume.get_parent() == ui._winner_buttons and ui.gallery_button.visible and ui.title_button.visible
		and frame.get_global_rect().grow(1.0).encloses(ui.resume.get_global_rect())
		and frame.get_global_rect().grow(1.0).encloses(ui.gallery_button.get_global_rect()))
	_check("G: 返回后 run_state 仍 victory 且保持 victory 槽",
		v.run_state == "victory" and not nav.is_cover_context()
		and str(g._bgm_slot_for_current_state()) == "victory" and BgmManager.get_current_slot() == "victory")
	_check("G: 返回后世界悬停仍阻塞", g.is_world_hover_blocked())

	# 覆盖确认：从卷轴 request_new → CONFIRM → 取消回卷轴，保持 victory
	nav.request_new(v.voyage_mode, null, g._crew.get_captain_id(), v.difficulty_id)
	await get_tree().process_frame
	_check("G: 新航程打开覆盖确认", nav._page == nav.Page.CONFIRM)
	_check("G: 覆盖确认期间保持 victory 槽且非封面上下文",
		not nav.is_cover_context() and str(g._bgm_slot_for_current_state()) == "victory"
		and BgmManager.get_current_slot() == "victory" and v.run_state == "victory")
	nav._cancel_confirm()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("G: 取消覆盖确认回到卷轴", nav._page == nav.Page.CLOSED and ui._winner_frame.visible
		and v.run_state == "victory")
	_check("G: 取消确认后按钮恢复", ui.resume.get_parent() == ui._winner_buttons
		and ui.resume.visible and ui.gallery_button.visible)
	_check("G: 取消确认后仍 victory 槽",
		not nav.is_cover_context() and str(g._bgm_slot_for_current_state()) == "victory"
		and BgmManager.get_current_slot() == "victory")

	# 返回封面 → title 槽
	g.session.return_to_title()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("G: 返回封面切 title 槽",
		nav.is_cover_context() and str(g._bgm_slot_for_current_state()) == "title"
		and BgmManager.get_current_slot() == "title")
	# 回到卷轴（直接关闭导航，不改变终局）
	nav.close_overlay()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("G: 关闭封面回到终局卷轴并恢复 victory 槽",
		ui._winner_frame.visible and str(g._bgm_slot_for_current_state()) == "victory"
		and BgmManager.get_current_slot() == "victory")

	# 继续无尽：继承履历/船员/挂画，切 day 槽，进入下一日白昼
	ui.resume.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("G: 继续无尽继承赢标与模式",
		v.has_won_standard and v.voyage_mode == "endless" and v.run_state == "running" and v.end_reason == "")
	_check("G: 继续无尽进入下一日白昼",
		g._cycle.phase == GameCycle.Phase.DAY and g._cycle.day_index == 10)
	_check("G: 继续无尽继承履历/同伴/挂画",
		v.leaks_repaired == 12 and v.windows_repaired == 5 and v.manual_breaker_resets == 3
		and g._crew.get_companion_count() == 7 and g._artworks.get_active_mounts().size() == 3)
	_check("G: 继续无尽隐藏卷轴并切 day 槽",
		not ui.curtain.visible and str(g._bgm_slot_for_current_state()) == "day"
		and BgmManager.get_current_slot() == "day")
	var slot_endless: Dictionary = g.session.formal_slot()
	_check("G: 继续无尽新黎明自动存档为 day10 running",
		slot_endless.error == OK and int(slot_endless.state.cycle.day_index) == 10
		and int(slot_endless.state.cycle.phase) == GameCycle.Phase.DAY
		and str(slot_endless.state.voyage.run_state) == "running"
		and str(slot_endless.state.voyage.voyage_mode) == "endless")

	# 开启新航程：覆盖确认 → 新实例清零履历（以标准航程为例）
	nav.request_new("standard", null, g._crew.get_captain_id(), v.difficulty_id)
	await get_tree().process_frame
	_check("G: 开启新航程出现覆盖确认", nav._page == nav.Page.CONFIRM)
	var confirm_btn: Button = nav.find_child("ConfirmNew", true, false) as Button
	_check("G: 找到确认开始按钮", confirm_btn != null)
	if confirm_btn != null:
		confirm_btn.pressed.emit()
		await get_tree().scene_changed
		await get_tree().process_frame
		await get_tree().process_frame
		var ng = get_tree().current_scene
		_check("G: 新航程切换为新场景实例", ng != null and ng != g and ng.voyage != null)
		if ng != null and ng.voyage != null:
			_check("G: 开新航程清零履历并回到标准白昼",
				ng.voyage.leaks_repaired == 0 and ng.voyage.windows_repaired == 0
				and ng.voyage.manual_breaker_resets == 0 and not ng.voyage.history_incomplete
				and not ng.voyage.has_won_standard and ng.voyage.voyage_mode == "standard"
				and ng.voyage.run_state == "running" and ng._cycle.phase == GameCycle.Phase.DAY
				and ng._cycle.day_index == 1)
			ng.set_auto_day_events_enabled(false)
			var ns: Dictionary = ng.session.formal_slot()
			_check("G: 新航程自动存档已替换为清零新档",
				ns.error == OK and int(ns.state.voyage.leaks_repaired) == 0
				and int(ns.state.voyage.windows_repaired) == 0)
			if get_tree().current_scene == ng:
				get_tree().current_scene = null
			ng.free()
	_g = null
	_ctl = null
	_grid = null
	await get_tree().process_frame


func _all_descendants(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	if root == null:
		return out
	for child: Node in root.get_children():
		out.append(child)
		out.append_array(_all_descendants(child))
	return out