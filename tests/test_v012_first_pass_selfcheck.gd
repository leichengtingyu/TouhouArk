extends Node
## v0.1.2 第一拍施工无头回归自检：
## 1. 夜间跳闸遮罩/尺寸/告警框；2. 白昼空手态右键拆除（含持工具/拖拽/夜晚边界）；
## 3. 蓝图抽屉材料不足状态字与实时刷新；4. 白昼角色站位不再阻挡建造 + 实体放置自动移位；
## 5. 默认白昼手动模式顶栏无倒计时 + 切自动恢复计时；6. 第 1 夜轻引导文案不含红色危机。

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")

var _passed: int = 0
var _failed: int = 0
var _fails: Array[String] = []
var _serial: int = 0
var _tmp_paths: Array[String] = []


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
	var base: String = OS.get_temp_dir().path_join("touhouark_v012p1_%d_%d" % [OS.get_process_id(), _serial])
	_serial += 1
	_tmp_paths.append(base + ".json")
	_tmp_paths.append(base + "_gallery.json")
	game.formal_save_path = base + ".json"
	game.artwork_gallery_path = base + "_gallery.json"
	game.launch_seed = seed_value
	game.set_auto_day_events_enabled(false)
	add_child(game)
	return game


func _cleanup_tmp() -> void:
	for path: String in _tmp_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _dismiss_blueprints(game: Node) -> void:
	var guard: int = 0
	var bp: Variant = game.get("blueprints")
	if bp == null:
		return
	while bool(bp.get("visible")) and guard < 8:
		guard += 1
		var confirm_btn: Variant = bp.get("confirm")
		if confirm_btn != null:
			confirm_btn.pressed.emit()


func _add_scrap(game: Node, amount: int) -> void:
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	if econ == null:
		return
	if econ.get_scrap() < amount:
		econ.add_scrap(amount - econ.get_scrap(), ScrapEconomy.REASON_EVENT)


func _find_preview_cell(ctl: BuildController, grid: GridModel, wanted_state: int) -> Vector2i:
	var full: Rect2i = grid.get_full_bounds()
	for y: int in range(full.end.y - 1, full.position.y - 1, -1):
		for x: int in range(full.position.x, full.end.x):
			var cell := Vector2i(x, y)
			if grid.is_occupied(cell):
				continue
			if int(ctl.get_preview_state(cell).get("state", -1)) == wanted_state:
				return cell
	return Vector2i(-1, -1)


func _find_standable_empty_cabin(grid: GridModel, ops: M2DeckOps, skip: Dictionary = {}) -> Vector2i:
	var full: Rect2i = grid.get_full_bounds()
	for y: int in range(full.end.y - 1, full.position.y - 1, -1):
		for x: int in range(full.position.x, full.end.x):
			var cell := Vector2i(x, y)
			if skip.has(cell) or not grid.has_cabin(cell) or not grid.get_occupants_at(cell).is_empty():
				continue
			if CrewNavigator.can_stand(grid, ops, cell):
				return cell
	return Vector2i(-1, -1)


func _cell_screen(cam: CameraRig, grid: GridModel, cell: Vector2i) -> Vector2:
	var live_size: Vector2 = get_viewport().get_visible_rect().size
	cam.set_viewport_size_override(live_size)
	cam.snap_to_target()
	var world: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * float(grid.cell_size)
	return cam.world_to_screen(world, live_size)


func _right_tap(cam: CameraRig, pos: Vector2, drag: Vector2 = Vector2.ZERO) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	press.position = pos
	cam._unhandled_input(press)
	if not drag.is_zero_approx():
		var motion := InputEventMouseMotion.new()
		motion.position = pos + drag
		motion.relative = drag
		motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
		cam._unhandled_input(motion)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_RIGHT
	release.pressed = false
	release.position = pos + drag
	cam._unhandled_input(release)


func _run() -> void:
	await _test_1_night_trip_outage_overlay()
	await _test_2_day_right_click_removal()
	await _test_3_drawer_material_status()
	await _test_4_day_actor_unblocked_and_relocated()
	await _test_5_manual_day_timer_default()
	await _test_6_onboarding_hint_wording()
	_cleanup_tmp()
	print("")
	print("V012 PASS1 SELFCHECK RESULT: %d passed, %d failed" % [_passed, _failed])
	for f: String in _fails:
		print("  - " + f)
	get_tree().quit(0 if _failed == 0 else 1)


# 1. 夜间跳闸遮罩与告警框
func _test_1_night_trip_outage_overlay() -> void:
	print("[1] night trip outage overlay")
	var game: Node = _spawn_game(6201)
	await get_tree().process_frame
	await get_tree().process_frame
	var view: GridView = game.get("_view") as GridView
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var grid: GridModel = game.get("_grid") as GridModel
	cycle.force_next_phase()
	await get_tree().process_frame
	_check(cycle.phase == GameCycle.Phase.NIGHT, "1: 进入黑夜阶段")
	var breakers: Array[Vector2i] = flood.get_breaker_cells()
	_check(not breakers.is_empty(), "1: 存在可跳闸电源格")
	var tripped: int = 0
	for b: Vector2i in breakers:
		if flood.trip_source(b):
			tripped += 1
	_check(tripped > 0 and flood.is_power_tripped() and not flood.has_running_source(),
		"1: 真实跳闸链路生效（trip_source -> is_power_tripped）")
	await get_tree().process_frame
	await get_tree().process_frame
	var rect: ColorRect = view.get("_outage_rect") as ColorRect
	_check(rect != null and rect.visible, "1: 夜间跳闸态停电遮罩可见（不再被 PowerOverlay 回写关闭）")
	_check(bool(view.get("_power_tripped")) and view.is_power_outage_shown(), "1: GridView 断电状态与遮罩显隐一致")
	var full: Rect2i = grid.get_full_bounds()
	var need: Vector2 = Vector2(full.size.x * grid.cell_size, full.size.y * grid.cell_size)
	_check(rect.size.x >= need.x and rect.size.y >= need.y and rect.size.x > 0.0 and rect.size.y > 0.0,
		"1: 遮罩尺寸覆盖整船网格区域 (%s >= %s)" % [str(rect.size), str(need)])
	_check(absf(rect.color.r - 0.03) < 0.001 and absf(rect.color.g - 0.08) < 0.001
		and absf(rect.color.b - 0.24) < 0.001 and absf(rect.color.a - 0.54) < 0.001,
		"1: 遮罩颜色保持 Color(0.03, 0.08, 0.24, 0.54)")
	_check(view.has_breaker_alert_frame(), "1: 跳闸电源格挂出脉冲警示框")
	var alert_ok: bool = false
	var frames: Array = view.get("_breaker_frames") as Array
	for item: Variant in frames:
		var frame: ColorRect = item as ColorRect
		if frame != null and is_instance_valid(frame) and frame.visible and frame.size.x > 0.0 and frame.size.y > 0.0:
			alert_ok = true
	_check(alert_ok, "1: 告警框中至少一帧有效可见")
	var tripped_cells: Array[Vector2i] = flood.get_breaker_cells()
	_check(not tripped_cells.is_empty() and tripped_cells.has(breakers[0]), "1: 跳闸电源格存在于告警列表")
	game.free()


# 2. 白昼空手态右键拆除
func _test_2_day_right_click_removal() -> void:
	print("[2] day right-click removal")
	var game: Node = _spawn_game(6202)
	await get_tree().process_frame
	await get_tree().process_frame
	_dismiss_blueprints(game)
	await get_tree().process_frame
	var ctl: BuildController = game.get("_controller") as BuildController
	var grid: GridModel = game.get("_grid") as GridModel
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var cam: CameraRig = game.get("_camera") as CameraRig
	_add_scrap(game, 200)
	ctl.set_phase(GameCycle.Phase.DAY)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"crate_1x1")
	var cell: Vector2i = _find_preview_cell(ctl, grid, BuildController.PreviewState.OK)
	_check(cell.x >= 0, "2: 找到可放置防撞箱的空格")
	if cell.x < 0:
		game.free()
		return
	var scrap_before: int = econ.get_scrap()
	_check(ctl.place_at(cell) and grid.is_occupied(cell), "2: 前置放置防撞箱成功")
	var paid: int = scrap_before - econ.get_scrap()
	_check(paid > 0, "2: 放置实际扣除废料 %d" % paid)
	ctl.set_mode(BuildController.BuildMode.NONE)
	_check(ctl.get_mode() == BuildController.BuildMode.NONE, "2: 切回空手态")
	var pos: Vector2 = _cell_screen(cam, grid, cell)
	_right_tap(cam, pos)
	_check(not grid.is_occupied(cell), "2: 白昼空手态右键单击成功拆除设施")
	_check(econ.get_scrap() == scrap_before, "2: 右键拆除 100%% 返还废料（%d -> %d）" % [scrap_before, econ.get_scrap()])
	# 持工具态右键：仅取消工具，不拆除。
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"crate_1x1")
	_check(ctl.place_at(cell) and grid.is_occupied(cell), "2: 重新放置用于持工具态校验")
	var scrap_after_second: int = econ.get_scrap()
	pos = _cell_screen(cam, grid, cell)
	_right_tap(cam, pos)
	_check(ctl.get_mode() == BuildController.BuildMode.NONE, "2: 持工具态右键仅取消工具切回空手")
	_check(grid.is_occupied(cell) and econ.get_scrap() == scrap_after_second, "2: 持工具态右键不拆除、不动账")
	# 空手态右键拖拽（>= 6px）：平移镜头，不拆除。
	pos = _cell_screen(cam, grid, cell)
	var pan_before: Vector2 = cam.get_pan_offset()
	_right_tap(cam, pos, Vector2(12.0, -8.0))
	_check(cam.get_pan_offset().distance_to(pan_before) > 0.5, "2: 右键拖拽仍驱动镜头平移")
	_check(grid.is_occupied(cell) and econ.get_scrap() == scrap_after_second, "2: 右键拖拽不误拆设施")
	# 夜晚右键：严禁触发拆除。
	ctl.set_mode(BuildController.BuildMode.NONE)
	cycle.force_next_phase()
	await get_tree().process_frame
	_check(cycle.phase == GameCycle.Phase.NIGHT, "2: 已切至夜晚")
	pos = _cell_screen(cam, grid, cell)
	_right_tap(cam, pos)
	_check(grid.is_occupied(cell), "2: 夜晚右键严禁触发拆除")
	game.free()


# 3. 蓝图抽屉材料不足状态字
func _test_3_drawer_material_status() -> void:
	print("[3] special drawer material status")
	var game: Node = _spawn_game(6203)
	await get_tree().process_frame
	await get_tree().process_frame
	_dismiss_blueprints(game)
	await get_tree().process_frame
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var ctl: BuildController = game.get("_controller") as BuildController
	var grid: GridModel = game.get("_grid") as GridModel
	var view: GridView = game.get("_view") as GridView
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var bell_id: StringName = &"shrine_bell_1x1"
	hud.set_build_tab("special")
	hud.refresh_special_furniture_buttons()
	var btn: Button = hud.get_special_furniture_button(bell_id)
	_check(btn != null, "3: 特殊设施按钮存在（镇浪风铃）")
	if btn == null:
		game.free()
		return
	var meta: Dictionary = (hud.get("_special_furniture_meta") as Dictionary).get(bell_id, {}) as Dictionary
	var jade_cost: int = int(meta.get("jade_cost", 0))
	var scrap_need: int = int(meta.get("scrap_cost", meta.get("scrap_base", 0)))
	_check(jade_cost > 0 and scrap_need > 0, "3: 夹具设施同时具有废料与奉纳玉成本")
	if econ.get_scrap() > 0:
		econ.spend_scrap(econ.get_scrap(), ScrapEconomy.REASON_EVENT)
	if econ.get_spirit_jade() > 0:
		econ.spend_spirit_jade(econ.get_spirit_jade(), ScrapEconomy.REASON_EVENT)
	hud.refresh_special_furniture_buttons()
	btn = hud.get_special_furniture_button(bell_id)
	_check(btn.text.contains("材料不足") and not btn.text.contains("可建"), "3: 两者皆缺显示材料不足且不含可建: " + btn.text)
	# 材料不足仍可点击进入 NO_SCRAP 琥珀预览。
	btn.pressed.emit()
	_check(ctl.get_selected_id() == bell_id and ctl.get_mode() == BuildController.BuildMode.FURNITURE, "3: 材料不足点击按钮仍选中设施进入预览")
	var preview_cell: Vector2i = _find_preview_cell(ctl, grid, BuildController.PreviewState.NO_SCRAP)
	_check(preview_cell.x >= 0, "3: 材料不足时存在 NO_SCRAP 预览格")
	if preview_cell.x >= 0:
		ctl._update_preview_at_cell(preview_cell)
		_check(view.get_preview_color() == GridView.PREVIEW_NO_SCRAP, "3: 预览保持 NO_SCRAP 琥珀色")
	hud.set_build_tab("special")
	hud.refresh_special_furniture_buttons()
	btn = hud.get_special_furniture_button(bell_id)
	# 只缺废料：补足奉纳玉但废料仍为 0。
	econ.add_spirit_jade(jade_cost + 2, ScrapEconomy.REASON_EVENT)
	btn = hud.get_special_furniture_button(bell_id)
	_check(btn.text.contains("材料不足") and not btn.text.contains("可建"), "3: 缺废料显示材料不足: " + btn.text)
	# 只缺奉纳玉：清空奉纳玉、补足废料。
	econ.spend_spirit_jade(econ.get_spirit_jade(), ScrapEconomy.REASON_EVENT)
	econ.add_scrap(scrap_need + 50, ScrapEconomy.REASON_EVENT)
	btn = hud.get_special_furniture_button(bell_id)
	_check(btn.text.contains("材料不足") and not btn.text.contains("可建"), "3: 缺奉纳玉显示材料不足: " + btn.text)
	# 两者皆缺再次校验。
	econ.spend_scrap(econ.get_scrap(), ScrapEconomy.REASON_EVENT)
	btn = hud.get_special_furniture_button(bell_id)
	_check(btn.text.contains("材料不足") and not btn.text.contains("可建"), "3: 资源清空仍显示材料不足: " + btn.text)
	# 补足两种资源后立刻切回可建（依赖信号实时刷新，不手动刷按钮）。
	econ.add_scrap(scrap_need + 50, ScrapEconomy.REASON_EVENT)
	econ.add_spirit_jade(jade_cost + 2, ScrapEconomy.REASON_EVENT)
	btn = hud.get_special_furniture_button(bell_id)
	_check(btn.text.contains("可建") and not btn.text.contains("材料不足") and not btn.disabled, "3: 补足资源后实时切回可建: " + btn.text)
	# 达上限仍显示已达上限（且优先级高于材料不足）。
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	var place_cell: Vector2i = _find_standable_empty_cabin(grid, ops)
	_check(place_cell.x >= 0, "3: 找到用于占满上限的空舱格")
	if place_cell.x >= 0:
		var placed_id: int = grid.place_occupant(place_cell, Vector2i.ONE, false, 1.0, bell_id, GridModel.SLOT_FLOOR_SOLID, [])
		_check(placed_id != GridModel.NO_OCCUPANT, "3: 预置 1 座镇浪风铃达到上限")
		if econ.get_scrap() > 0:
			econ.spend_scrap(econ.get_scrap(), ScrapEconomy.REASON_EVENT)
		if econ.get_spirit_jade() > 0:
			econ.spend_spirit_jade(econ.get_spirit_jade(), ScrapEconomy.REASON_EVENT)
		hud.refresh_special_furniture_buttons()
		btn = hud.get_special_furniture_button(bell_id)
		_check(btn.text.contains("已建 1 · 已达上限") and not btn.text.contains("可建") and not btn.text.contains("材料不足") and btn.disabled,
			"3: 达上限优先显示已达上限且禁用: " + btn.text)
	game.free()


# 4. 白昼角色站位解除阻挡 + 实体放置自动移位
func _test_4_day_actor_unblocked_and_relocated() -> void:
	print("[4] day actor unblocked + auto relocate")
	var game: Node = _spawn_game(6204)
	await get_tree().process_frame
	await get_tree().process_frame
	_dismiss_blueprints(game)
	var ctl: BuildController = game.get("_controller") as BuildController
	var grid: GridModel = game.get("_grid") as GridModel
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	var player: Player = game.get("_player") as Player
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	_add_scrap(game, 300)
	crew.unlock_all_slots()
	_check(crew.recruit_companion(&"cirno"), "4: 招募同伴夹具成功")
	_dismiss_blueprints(game)
	await get_tree().process_frame
	var target: Vector2i = _find_standable_empty_cabin(grid, ops)
	_check(target.x >= 0, "4: 找到可站立空舱格 %s" % str(target))
	if target.x < 0:
		game.free()
		return
	_check(player.relocate_to_cell(target) and player.get_grid_cell() == target, "4: 主角站到目标格")
	_check(crew.place_companion_at(&"cirno", target), "4: 同伴站到同一目标格")
	var comp: CrewSystem.CompanionState = crew.get_companion(&"cirno")
	_check(comp != null and comp.cell == target, "4: 同伴附着目标格确认")
	var solid_id: StringName = &"test_actor_solid_1x1"
	var solid_def: BlockDefinition = BlockCatalog._parse({"id": "test_actor_solid_1x1", "passable": false, "size": {"x": 1, "y": 1}, "cost": 1, "display_name": "测试实体块"})
	ctl._catalog[solid_id] = solid_def
	ctl.register_block_meta({"id": "test_actor_solid_1x1", "cost": 1})
	ctl.set_phase(GameCycle.Phase.DAY)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(solid_id)
	var preview: Dictionary = ctl.get_preview_state(target)
	_check(int(preview.get("state", -1)) == BuildController.PreviewState.OK,
		"4: 白昼玩家/同伴站在目标格上仍可放置实体（不再返回 actor_standing_here）: reason=" + str(preview.get("reason", "")))
	_check(ctl.place_at(target) and grid.is_occupied(target), "4: 实体阻挡方块放置成功")
	_check(not CrewNavigator.can_stand(grid, ops, target), "4: 目标格已被实体方块阻挡")
	var player_after: Vector2i = player.get_grid_cell()
	_check(player_after != target and CrewNavigator.can_stand(grid, ops, player_after) and player.is_on_solid_cell(),
		"4: 主角自动脱困至最近有效可站立格 %s -> %s" % [str(target), str(player_after)])
	var comp_after: Vector2i = comp.cell if comp != null else Vector2i(-1, -1)
	_check(comp_after != target and CrewNavigator.can_stand(grid, ops, comp_after),
		"4: 同伴自动脱困至最近有效可站立格 %s -> %s" % [str(target), str(comp_after)])
	# 可通行地板家具：直接放置，不打扰角色。
	var skip: Dictionary = {target: true}
	var target2: Vector2i = _find_standable_empty_cabin(grid, ops, skip)
	_check(target2.x >= 0, "4: 找到第二处可站立空舱格 %s" % str(target2))
	if target2.x >= 0:
		_check(player.relocate_to_cell(target2) and crew.place_companion_at(&"cirno", target2), "4: 主角与同伴站到第二目标格")
		ctl.set_mode(BuildController.BuildMode.FURNITURE)
		ctl.select_block(&"crate_1x1")
		_check(int(ctl.get_preview_state(target2).get("state", -1)) == BuildController.PreviewState.OK, "4: 可通行家具在角色脚下仍为 OK")
		_check(ctl.place_at(target2), "4: 可通行地板家具直接放置成功")
		_check(player.get_grid_cell() == target2 and comp != null and comp.cell == target2,
			"4: 放置可通行家具不打扰角色（位置保持不变）")
		_check(CrewNavigator.can_stand(grid, ops, target2), "4: 可通行家具脚下仍可站立")
	await get_tree().process_frame
	game.free()


# 5. 默认白昼手动模式与顶栏文案
func _test_5_manual_day_timer_default() -> void:
	print("[5] manual day timer default")
	var game: Node = _spawn_game(6205)
	await get_tree().process_frame
	await get_tree().process_frame
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	_check(cycle.phase == GameCycle.Phase.DAY and not cycle.is_day_timer_enabled(), "5: 默认白昼为手动模式（不自动倒计时）")
	_check(hud.get_day_timer_toggle_text().contains("手动"), "5: 右上角开关显示白昼: 手动（实际 %s）" % hud.get_day_timer_toggle_text())
	var manual_label: String = hud.get_timer_label_text()
	_check(not manual_label.contains("倒计时") and manual_label.contains("不限时"), "5: 手动白昼顶栏时间文案不含倒计时: " + manual_label)
	var time_before: float = cycle.time_left
	cycle.advance(120.0)
	_check(cycle.phase == GameCycle.Phase.DAY and is_equal_approx(cycle.time_left, time_before),
		"5: 手动模式下白昼不自动切夜且不扣减时间")
	hud._on_toggle_day_timer()
	_check(cycle.is_day_timer_enabled(), "5: 点击开关切回自动限时模式")
	_check(hud.get_day_timer_toggle_text().contains("45s"), "5: 自动模式开关显示 45s（实际 %s）" % hud.get_day_timer_toggle_text())
	var auto_label: String = hud.get_timer_label_text()
	_check(auto_label.contains("倒计时") and not auto_label.contains("不限时"), "5: 自动模式恢复显示倒计时: " + auto_label)
	var t1: float = cycle.time_left
	cycle.advance(1.0)
	_check(cycle.time_left < t1 and cycle.phase == GameCycle.Phase.DAY, "5: 自动模式下倒计时正常递减")
	hud.call("_refresh_timer_label")
	_check(hud.get_timer_label_text().contains("倒计时"), "5: 自动模式刷新后仍显示倒计时")
	game.free()


# 6. 第 1 夜轻引导文案
func _test_6_onboarding_hint_wording() -> void:
	print("[6] onboarding hint wording")
	var game: Node = _spawn_game(6206)
	await get_tree().process_frame
	var oh: Control = game.get("_onboarding_hints") as Control
	_check(oh != null, "6: 轻引导节点存在")
	if oh != null:
		oh.call("force_show_step", "first_leak")
		var text: String = str(oh.call("get_current_hint_text"))
		_check(not text.contains("红色危机"), "6: 第 1 夜引导文案不含红色危机: " + text)
		_check(text.contains("破洞") and text.contains("[E] 堵漏") and text.contains("持续进水"), "6: 首次破洞引导文案直白: " + text)
		oh.call("force_show_step", "first_window")
		var win_text: String = str(oh.call("get_current_hint_text"))
		_check(win_text.contains("破窗危机") and win_text.contains("扣除 1 点船体") and win_text.contains("瞬间大灌水"), "6: 首次破窗引导文案直白: " + win_text)
		oh.call("force_show_step", "first_power")
		var pow_text: String = str(oh.call("get_current_hint_text"))
		_check(pow_text.contains("合闸复位") and pow_text.contains("[Tab]"), "6: 首次跳闸/同格切换引导文案直白: " + pow_text)
	var src: String = FileAccess.get_file_as_string("res://scenes/onboarding_hints.gd")
	_check(not src.contains("红色危机"), "6: onboarding_hints.gd 全文件不再包含红色危机")
	game.free()
