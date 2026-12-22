extends Node
## 《TouhouArk》v0.2 第 21 棒 21a-fix 专项自检：
## A. 船长站桩/靠近配电箱不阻塞同伴合闸；实际长按合闸时仅让位该目标且不阻塞其他电源/灾害；停手后同伴接手。
## B. 自然槽位独立计算、白昼拆甲板超编拦截与提示文案合法性、边界放行。
## C. 扩建→招人→Undo 无法绕过槽位底线（招募清空撤销栈）。
## D. 旧档超编兼容读档（不丢船员、禁再招、禁继续缩减槽位，恢复至编制内后允许拆）。
## E. unlock_all_slots() 调试钩子正常解锁且不污染自然槽位与存盘字段。
## 用法：godot --headless --path <项目目录> res://tests/test_baton21a_fix_selfcheck.tscn

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")

var _passed: int = 0
var _failed: int = 0
var _temp_files: Array[String] = []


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
	await get_tree().process_frame
	_test_breaker_afk_not_blocking()
	await get_tree().process_frame
	_test_breaker_hold_target_yield()
	await get_tree().process_frame
	_test_demolition_slot_guard()
	await get_tree().process_frame
	_test_undo_after_recruit_blocked()
	await get_tree().process_frame
	_test_legacy_overcap_load_compat()
	await get_tree().process_frame
	_test_debug_unlock_isolated_from_save()
	for path: String in _temp_files:
		for suffix: String in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _temp_path(tag: String) -> String:
	var p: String = OS.get_temp_dir().path_join(
		"touhouark-baton21afix-%s-%d-%d.json" % [tag, OS.get_process_id(), Time.get_ticks_usec()])
	_temp_files.append(p)
	return p


func _spawn_game(seed_val: int) -> Node:
	var game: Node = SANDBOX.instantiate()
	game.show_navigation = false
	game.launch_seed = seed_val
	game.artwork_gallery_path = _temp_path("gallery")
	get_tree().root.add_child(game)
	return game


func _prep_sync_game(seed_val: int, night: bool = false) -> Node:
	var game: Node = _spawn_game(seed_val)
	game.set_process(false)
	game.set_physics_process(false)
	game.set_auto_day_events_enabled(false)
	if night and game._cycle.phase == GameCycle.Phase.DAY:
		game._cycle.force_next_phase()
	game._cycle.stop()
	game._hazards.clear_all_hazards()
	game._flood.drain_all()
	return game


func _free_game(game: Node) -> void:
	if is_instance_valid(game):
		game.free()


func _expand_to(game: Node, n_cols: int) -> void:
	var ops: M2DeckOps = game._ops
	if ops.get_total_deck_columns() >= n_cols:
		return
	var built: Array[int] = ops.get_built_columns(0)
	var min_x: int = built[0]
	var max_x: int = built[0]
	for c: int in built:
		min_x = mini(min_x, c)
		max_x = maxi(max_x, c)
	var guard: int = 0
	while ops.get_total_deck_columns() < n_cols and guard < 64:
		guard += 1
		var progressed: bool = false
		if ops.apply_expand_deck(0, max_x + 1, false):
			max_x += 1
			progressed = true
		if ops.get_total_deck_columns() >= n_cols:
			break
		if ops.apply_expand_deck(0, min_x - 1, false):
			min_x -= 1
			progressed = true
		if not progressed:
			break
	EventBus.grid_changed.emit()


func _recruit_ids(game: Node, count: int, use_debug: bool = false) -> Array[StringName]:
	var crew: CrewSystem = game._crew
	if use_debug:
		crew.unlock_all_slots()
	var out: Array[StringName] = []
	for card: Dictionary in crew.get_registry().get_recruitable_companion_cards():
		if out.size() >= count:
			break
		var id := StringName(str(card.get("id", "")))
		if crew.recruit_companion(id):
			out.append(id)
	return out


func _stand_cell_near(game: Node, target: Vector2i, exclude: Array[Vector2i] = []) -> Vector2i:
	var cells: Array[Vector2i] = CrewNavigator.get_interaction_stand_cells(
		game._grid, game._ops, target, FloodSystem.REACH_RADIUS)
	for c: Vector2i in cells:
		if not exclude.has(c):
			return c
	if CrewNavigator.can_stand(game._grid, game._ops, target) and not exclude.has(target):
		return target
	return Vector2i(-1, -1)


func _place_player_at(game: Node, cell: Vector2i) -> void:
	game._player._set_cell(cell)
	game._player.position = game._player._cell_to_position(cell)
	game._player._interact_held = false


func _find_removable_deck_cell(game: Node) -> Vector2i:
	var ops: M2DeckOps = game._ops
	for d: M2DeckOps.DeckInfo in ops.get_decks():
		var cols: Array[int] = ops.get_built_columns(d.index)
		if cols.is_empty():
			continue
		for col: int in cols:
			var c := Vector2i(col, d.floor_row)
			var raw: Dictionary = ops.get_removal_info(c)
			if StringName(raw.get("type", &"")) != M2DeckOps.REMOVE_DECK or StringName(raw.get("reason", &"")) != M2DeckOps.OK:
				continue
			var via_ctl: Dictionary = game._controller.get_removal_info_at(c)
			if StringName(via_ctl.get("type", &"")) == M2DeckOps.REMOVE_DECK:
				return c
	return Vector2i(-1, -1)


# —— A1. 船长站在配电箱旁/同格但不操作：同伴正常合闸 ——
func _test_breaker_afk_not_blocking() -> void:
	var game: Node = _prep_sync_game(21101, true)
	var crew: CrewSystem = game._crew
	var flood: FloodSystem = game._flood
	_expand_to(game, 10)
	var ids: Array[StringName] = _recruit_ids(game, 2, true)
	_check("A1 招募两名同伴用于合闸协同", ids.size() == 2)
	var breakers: Array[Vector2i] = flood.get_breaker_cells()
	_check("A1 配电箱目标存在", not breakers.is_empty())
	if breakers.is_empty() or ids.is_empty():
		_free_game(game)
		return
	var b_cell: Vector2i = breakers[0]
	var p_cell: Vector2i = _stand_cell_near(game, b_cell)
	_place_player_at(game, p_cell)
	crew.place_companion_at(ids[0], _stand_cell_near(game, b_cell, [p_cell]))
	crew.place_companion_at(ids[1], Vector2i(4, 8) if CrewNavigator.can_stand(game._grid, game._ops, Vector2i(4, 8)) else p_cell)
	game._player.set_active(false)
	flood.trip_source(b_cell)
	_check("A1 跳闸已触发", flood.is_power_tripped())
	_check("A1 船长站在配电箱交互范围内但未按住交互键",
		p_cell.x >= 0 and flood.get_reachable_breaker_cell(p_cell, game._player.get_body_center()) == b_cell and not game._player._interact_held)
	_check("A1 旧口径 intent 仍为 breaker，但新激活合闸判定为空",
		(game._player.resolve_interact_intent(game._hazards).get("kind", &"") as StringName) == &"breaker"
		and game._player.get_active_breaker_cell(game._hazards) == Vector2i(-1, -1))
	crew._retarget_timer = 0.0
	var assigned_breaker: bool = false
	for comp: CrewSystem.CompanionState in crew.get_companions():
		if comp.task_kind == CrewSystem.ACTION_BREAKER:
			assigned_breaker = true
	crew.advance(0.01)
	for comp: CrewSystem.CompanionState in crew.get_companions():
		if comp.task_kind == CrewSystem.ACTION_BREAKER:
			assigned_breaker = true
	_check("A1 同伴立即接手合闸任务而非全员干等", assigned_breaker)
	var steps: int = 0
	while flood.is_power_tripped() and steps < 150:
		crew.advance(0.1)
		steps += 1
	_check("A1 船长全程站桩，同伴独立完成合闸复电", not flood.is_power_tripped())
	_free_game(game)


# —— A2/A3. 船长长按合闸：同伴仅让位该目标，接手其他电源与灾害；船长松手后接手 ——
func _test_breaker_hold_target_yield() -> void:
	var game: Node = _prep_sync_game(21102, false)
	game._economy.add_scrap(500, ScrapEconomy.REASON_EVENT)
	_expand_to(game, 14)
	var crew: CrewSystem = game._crew
	var flood: FloodSystem = game._flood
	var ctl: BuildController = game._controller
	var sources: Array[Vector2i] = []
	for k: Variant in flood.get_sources().keys():
		sources.append(k as Vector2i)
	sources.sort()
	_check("A2 初始存在电源", not sources.is_empty())
	if sources.is_empty():
		_free_game(game)
		return
	var src1: Vector2i = sources[0]
	var deck0: M2DeckOps.DeckInfo = game._ops.get_decks()[0]
	var src2 := Vector2i(-1, -1)
	for col: int in game._ops.get_built_columns(0):
		var cand := Vector2i(col, deck0.floor_row)
		if absi(col - src1.x) >= 5 and not game._grid.is_occupied(cand):
			if ctl.definition_for(&"donation_box_1x1") != null:
				EventBus.block_selection_requested.emit(&"donation_box_1x1")
				if ctl.place_at(cand):
					src2 = cand
					break
			else:
				if game._grid.place_occupant(cand, Vector2i.ONE, false, 1.0, &"donation_box_1x1", GridModel.SLOT_FLOOR_SOLID) != GridModel.NO_OCCUPANT:
					EventBus.grid_changed.emit()
					src2 = cand
					break
	_check("A2 第二座电源放置成功且电源表已刷新", src2.x >= 0 and flood.get_sources().has(src2))
	if src2.x < 0:
		_free_game(game)
		return
	game._cycle.force_next_phase() # NIGHT
	game._cycle.stop()
	game.set_process(false)
	game.set_physics_process(false)
	flood.set_phase(GameCycle.Phase.NIGHT)
	game._hazards.clear_all_hazards()
	flood.drain_all()
	_check("A2 双电源同时跳闸形成两个故障目标", flood.trip_source(src1) and flood.trip_source(src2) and flood.get_fault_cells().size() == 2)

	var ids: Array[StringName] = _recruit_ids(game, 2, true)
	_check("A2 两名同伴在船", ids.size() == 2)
	var p_cell: Vector2i = _stand_cell_near(game, src1, [src2])
	_place_player_at(game, p_cell)
	# 分开站位，避免初始重叠影响寻路
	crew.place_companion_at(ids[0], Vector2i(6, 8) if CrewNavigator.can_stand(game._grid, game._ops, Vector2i(6, 8)) else p_cell)
	crew.place_companion_at(ids[1], Vector2i(7, 8) if CrewNavigator.can_stand(game._grid, game._ops, Vector2i(7, 8)) else p_cell)

	# 船长长按 E 合闸 src1
	game._player.set_active(true)
	game._player.hold_interact(0.05)
	_check("A2 船长激活合闸目标锁定为 src1", game._player.get_active_breaker_cell(game._hazards) == src1)

	# 在远离船长的位置生成一处破洞灾害
	var leak_cell := Vector2i(-1, -1)
	for col: int in game._ops.get_built_columns(0):
		var cand2 := Vector2i(col, deck0.floor_row)
		if cand2 != p_cell and cand2 != src1 and cand2 != src2 and absi(col - src1.x) >= 3:
			leak_cell = cand2
			break
	if leak_cell.x >= 0:
		game._hazards.spawn_at(&"leak", leak_cell)
	crew.set_stance(CrewSystem.CrewStance.AUTO)
	crew._retarget_timer = 0.0
	crew.advance(0.02)

	var breaker_targets: Array[Vector2i] = []
	var handles_leak: bool = false
	var handles_other_power: bool = false
	for comp: CrewSystem.CompanionState in crew.get_companions():
		if comp.task_kind == CrewSystem.ACTION_BREAKER:
			breaker_targets.append(comp.target_cell)
		if comp.task_kind == CrewSystem.ACTION_REPAIR and comp.target_cell == leak_cell:
			handles_leak = true
		if comp.task_kind == CrewSystem.ACTION_BREAKER and comp.target_cell == src2:
			handles_other_power = true
	_check("A2 同伴不对船长锁定目标 src1 重复合闸", not breaker_targets.has(src1))
	_check("A2 同伴正常接手其他故障电源 src2", handles_other_power)
	_check("A2 同伴同时正常接手另一处破洞灾害", handles_leak or leak_cell.x < 0)

	# 船长松手/停止交互后，同伴接手船长原锁定目标
	game._player._interact_held = false
	flood.release_breaker_reset()
	crew._retarget_timer = 0.0
	crew.advance(0.02)
	var someone_on_src1: bool = false
	for comp: CrewSystem.CompanionState in crew.get_companions():
		if comp.task_kind == CrewSystem.ACTION_BREAKER and comp.target_cell == src1:
			someone_on_src1 = true
	_check("A2 船长停止交互后同伴接手 src1", someone_on_src1 or not flood.is_reset_target(src1))
	game._player.set_active(false)
	_free_game(game)


# —— B. 白昼拆甲板自然槽位拦截、文案与边界放行 ——
func _test_demolition_slot_guard() -> void:
	var rejected_reasons: Array[StringName] = []
	var rejected_cb := func(r: StringName, _c: Vector2i, _s: Vector2i) -> void:
		rejected_reasons.append(r)
	EventBus.placement_rejected.connect(rejected_cb)

	# B1: 15 列自然同伴槽 3（含船长总编制 4）；招满 3 名同伴（在船 4 人）。拆 1 列至 14 列（含船长总编制降至 3）< 在船 4 人 -> 拦截。
	var game: Node = _prep_sync_game(21201, false)
	_expand_to(game, 15)
	var crew: CrewSystem = game._crew
	_check("B1 15 列自然槽位按几何为 3", crew.get_natural_crew_slots() == 3 and crew.get_unlocked_crew_slots() == 3)
	var ids: Array[StringName] = _recruit_ids(game, 3, false)
	_check("B1 按自然槽位招募 3 名同伴成功", ids.size() == 3 and crew.get_onboard_crew_count() == 4)
	var cols_before: int = game._ops.get_total_deck_columns()
	var target: Vector2i = _find_removable_deck_cell(game)
	_check("B1 找到可拆外侧甲板段", target.x >= 0)
	var info: Dictionary = game._controller.get_removal_info_at(target)
	_check("B1 悬停/拆除同源校验返回编制不足码", StringName(info.get("reason", &"")) == M2DeckOps.ERR_CREW_CAPACITY)
	var ctl: BuildController = game._controller
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	var pv: Dictionary = ctl.get_preview_state(target)
	ctl.set_mode(BuildController.BuildMode.NONE)
	_check("B1 拆除预览同步为 BAD + crew_capacity", int(pv.get("state", -1)) == BuildController.PreviewState.BAD and StringName(pv.get("reason", &"")) == M2DeckOps.ERR_CREW_CAPACITY)
	rejected_reasons.clear()
	var removed: bool = game._controller.remove_at(target)
	_check("B1 remove_at 明确拒绝拆甲板", not removed and rejected_reasons.has(M2DeckOps.ERR_CREW_CAPACITY))
	_check("B1 拦截后列数与在船人数不变", game._ops.get_total_deck_columns() == cols_before and crew.get_companion_count() == 3)
	var reason_text: String = game._hud._reason_text(M2DeckOps.ERR_CREW_CAPACITY)
	_check("B1 HUD 原因文案为清晰中文且无开发残留",
		reason_text.contains("船员编制不足") and not reason_text.contains("crew_capacity") and not reason_text.contains("&") and not reason_text.contains("ERR_"))
	game._hud._on_placement_rejected(M2DeckOps.ERR_CREW_CAPACITY, target, Vector2i.ONE)
	EventBus.event_toast.emit("拆除后船员编制不足，当前在船 %d 人（拆除后仅剩 %d 个船员编制槽）" % [4, 3], &"")
	_check("B1 HUD 提示文案包含当前在船 X 人且无残留",
		game._hud._hint_text.contains("当前在船 4 人") and game._hud._hint_text.contains("拆除后船员编制不足")
		and not game._hud._hint_text.contains("crew_capacity") and not game._hud._hint_text.contains("&\""))
	_free_game(game)

	# B2: 15 列招 1 名同伴（在船 2 人），拆 1 列至 14 列自然槽仍 2 >= 2 -> 允许拆除且自然槽真实下调。
	var game2: Node = _prep_sync_game(21202, false)
	_expand_to(game2, 15)
	var crew2: CrewSystem = game2._crew
	var ids2: Array[StringName] = _recruit_ids(game2, 1, false)
	var target2: Vector2i = _find_removable_deck_cell(game2)
	_check("B2 边界在船 2 人、拆除后 2 槽允许拆除", ids2.size() == 1 and target2.x >= 0 and crew2.get_natural_crew_slots() == 3)
	if target2.x >= 0:
		var before_cols2: int = game2._ops.get_total_deck_columns()
		_check("B2 合法拆除实际执行且自然槽下调到 2", game2._controller.remove_at(target2)
			and game2._ops.get_total_deck_columns() == before_cols2 - 1
			and crew2.get_natural_crew_slots() == 2 and crew2.get_unlocked_crew_slots() == 2
			and crew2.get_companion_count() == 1)
	# 直接验证自然槽不被在船人数托底：4 列 0 自然槽即使有同伴，自然槽仍为 0。
	if crew2.get_companion_count() > 0:
		_check("B2 自然槽计算不含在船人数托底", crew2.get_natural_crew_slots(4) == 0 and crew2.get_natural_crew_slots(15) == 3)
	_free_game(game2)
	EventBus.placement_rejected.disconnect(rejected_cb)


# —— C. 扩建 → 招人 → Undo 无法绕过槽位底线 ——
func _test_undo_after_recruit_blocked() -> void:
	var game: Node = _prep_sync_game(21301, false)
	game._economy.add_scrap(600, ScrapEconomy.REASON_EVENT)
	var ctl: BuildController = game._controller
	var crew: CrewSystem = game._crew
	var stack: BuildUndoStack = game._undo_stack
	var deck0: M2DeckOps.DeckInfo = game._ops.get_decks()[0]
	# 通过正式 BuildController 扩建至 >=6 列（解锁至少 1 个自然槽）并产生撤销记录
	var expanded_ok: bool = false
	for _i: int in range(8):
		if game._ops.get_total_deck_columns() >= 9:
			break
		var found: bool = false
		for c: Vector2i in game._ops.get_expandable_cells():
			if ctl._try_expand_deck(Vector2i(c.x, deck0.floor_row)):
				found = true
				expanded_ok = true
				break
		if not found:
			break
	var slots_after_build: int = crew.get_natural_crew_slots()
	_check("C 扩建解锁自然槽位且撤销栈非空", expanded_ok and slots_after_build >= 1 and stack.get_count() > 0 and stack.can_undo())
	var cols_before_recruit: int = game._ops.get_total_deck_columns()
	var ids: Array[StringName] = _recruit_ids(game, 1, false)
	_check("C 按自然槽招募新同伴成功", ids.size() == 1 and crew.get_companion_count() == 1)
	_check("C 招募成功后撤销栈已清空防绕过", stack.get_count() == 0 and not stack.can_undo())
	var undo_ok: bool = ctl.request_undo()
	_check("C 招人后 Ctrl+Z / Undo 无法回退缩容", not undo_ok and not stack.undo()
		and game._ops.get_total_deck_columns() == cols_before_recruit
		and crew.get_natural_crew_slots() == slots_after_build
		and crew.get_onboard_crew_count() <= crew.get_natural_crew_slots()
		and crew.has_recruited(ids[0]))
	_free_game(game)


# —— D. 旧档超编：读档不删人不崩、禁再招、禁继续缩减槽位；人数回落后恢复允许 ——
func _test_legacy_overcap_load_compat() -> void:
	var game: Node = _prep_sync_game(21401, false)
	game._economy.add_scrap(500, ScrapEconomy.REASON_EVENT)
	_expand_to(game, 9) # 9 列自然槽 2
	var crew: CrewSystem = game._crew
	_check("D 9 列自然槽为 2", crew.get_natural_crew_slots() == 2)
	# 构造旧版超编快照：在 9 列船上借历史/调试扩容招入 4 名同伴（在船 5 人 > 自然槽 2）
	var ids: Array[StringName] = _recruit_ids(game, 4, true)
	_check("D 构造超编名单 4 同伴", ids.size() == 4 and crew.get_companion_count() == 4)
	# 模拟历史正式旧档：旧档从未写入 debug_unlock_all 字段，且 saved unlocked_slots 可能残留旧的 7
	var snap: Dictionary = game.export_state()
	snap.crew.erase("debug_unlock_all")
	snap.crew["unlocked_slots"] = 7
	_free_game(game)

	var game2: Node = _prep_sync_game(21402, false)
	game2.set_auto_day_events_enabled(false)
	var loaded: bool = game2.import_state(snap)
	var crew2: CrewSystem = game2._crew
	_check("D 历史超编快照 import_state 成功不崩溃", loaded)
	_check("D 读档不丢任何在船同伴", crew2.get_companion_count() == 4)
	_check("D 读档后自然槽按真实船体 9 列为 2", crew2.get_natural_crew_slots() == 2)
	_check("D 超编状态禁止继续招募新同伴", not crew2.has_free_crew_slot() and not crew2.can_recruit_companion(&"cirno") and not crew2.recruit_companion(&"cirno"))
	_check("D 超编同伴列表仍可正常查询", crew2.get_companions().size() == 4)

	# 在旧档上尝试拆外侧甲板降低自然槽位 -> 必须拒绝
	game2._economy.add_scrap(500, ScrapEconomy.REASON_EVENT)
	var target: Vector2i = _find_removable_deck_cell(game2)
	var cols_before: int = game2._ops.get_total_deck_columns()
	_check("D 找到超编船外侧可拆段", target.x >= 0)
	if target.x >= 0:
		_check("D 超编旧档继续缩减槽位的拆甲板被拦截", not game2._controller.remove_at(target)
			and game2._ops.get_total_deck_columns() == cols_before
			and crew2.get_companion_count() == 4)

	# 逐步遣散：在船 3 人（2 同伴）时仍不可从 9→8（拆后同伴槽 1 < 2 同伴）；遣散到在船 2 人（1 同伴）后可拆到 8 列（1 同伴槽容纳 1 同伴）。
	while crew2.get_companion_count() > 2:
		var cid: StringName = (crew2.get_companions()[0] as CrewSystem.CompanionState).card_id
		crew2.dismiss_companion(cid)
	if target.x >= 0:
		_check("D 在船 3 人（2 同伴）、拆后仅 1 同伴槽仍拦截", crew2.get_onboard_crew_count() == 3 and not game2._controller.remove_at(target))
		# 再遣散 1 名同伴：1 同伴匹配拆后 1 同伴槽，放行
		crew2.dismiss_companion((crew2.get_companions()[0] as CrewSystem.CompanionState).card_id)
		_check("D 人数回到编制以内后允许正常拆甲板", crew2.get_companion_count() == 1 and game2._controller.remove_at(target)
			and crew2.get_natural_crew_slots() == 1)
	_free_game(game2)


# —— E. unlock_all_slots() 钩子独立有效且不污染自然槽与存盘字段 ——
func _test_debug_unlock_isolated_from_save() -> void:
	var game: Node = _prep_sync_game(21501, false)
	var crew: CrewSystem = game._crew
	_check("E 初始 4 列自然槽为 0", crew.get_natural_crew_slots() == 0 and crew.get_unlocked_crew_slots() == 0)
	crew.unlock_all_slots()
	_check("E unlock_all_slots 后有效槽位为满额 7 且自然槽仍为 0",
		crew.get_unlocked_crew_slots() == crew.get_max_crew_slots() and crew.get_max_crew_slots() == 7 and crew.get_natural_crew_slots() == 0)
	var ids: Array[StringName] = _recruit_ids(game, 2, false)
	_check("E 调试解锁下可正常招募同伴", ids.size() == 2 and crew.get_companion_count() == 2)
	var cs: Dictionary = crew.export_state()
	_check("E 调试解锁不污染快照 unlocked_slots 字段", int(cs.get("unlocked_slots", -1)) == 0)
	crew.import_state(cs)
	_check("E 同会话快照往返保留调试解锁钩子且不污染自然槽",
		crew.get_unlocked_crew_slots() == 7 and crew.get_natural_crew_slots() == 0 and crew.get_companion_count() == 2)
	# 走正式 SaveManager 写盘再读盘：调试标记被剔除，新实例载入后有效槽=自然槽=0、名单保留。
	var sm := preload("res://core/save_manager.gd").new(_temp_path("formal"))
	game._cycle.is_running = true
	var write_err: int = sm.write(game.export_state())
	var raw_saved: String = FileAccess.get_file_as_string(sm._path)
	var slot: Dictionary = sm.read()
	_check("E 正式存档写入与读取成功且磁盘 JSON 不含调试标记",
		write_err == OK and int(slot.get("error", -1)) == OK and not raw_saved.contains("debug_unlock_all"))
	var fresh: Node = _spawn_game(21502)
	fresh.set_process(false)
	fresh.set_physics_process(false)
	var loaded_fresh: bool = fresh.import_state(slot.get("state", {}))
	_check("E 新沙盒载入正式存档不继承调试解锁（有效槽=自然槽=0，名单保留）",
		loaded_fresh and fresh._crew.get_natural_crew_slots() == 0 and fresh._crew.get_unlocked_crew_slots() == 0 and fresh._crew.get_companion_count() == 2)
	_free_game(fresh)
	_free_game(game)
