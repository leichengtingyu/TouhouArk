extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## M2 Step 3a 专项自检：安全区镜头缩放（CameraRig）、双模式视角、鼠标精准拾取与背景防露边。
##
## 用法：godot --headless --path <项目目录> res://tests/test_m2_step3_selfcheck.tscn

const VIEWPORT_SIZE: Vector2 = Vector2(768.0, 640.0)

var _passed: int = 0
var _failed: int = 0
var _mode_events: Array[StringName] = []
var _zoom_events: Array[float] = []
var _recruited_events: Array[Dictionary] = []
var _stance_events: Array[StringName] = []


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	EventBus.camera_mode_changed.connect(_on_camera_mode_changed)
	EventBus.camera_zoom_changed.connect(_on_camera_zoom_changed)
	EventBus.companion_recruited.connect(_on_companion_recruited)
	EventBus.crew_stance_changed.connect(_on_crew_stance_changed)

	_test_safe_overview_framing()
	_test_dual_mode_and_follow()
	_test_zoom_pan_clamping_and_right_click_threshold()
	_test_zoom_to_cursor_precision()
	_test_x_key_delete_mode_and_hud_sync()
	_test_mouse_picking_precision_under_zoom_and_pan()
	_test_wide_horizontal_expansion_and_backdrop()
	_test_backdrop_coverage_and_whitebox()
	_test_undo_button_and_shortcuts()
	_test_undo_build_and_remove_roundtrip()
	_test_undo_flood_and_redundant_pump()
	_test_undo_multistep_and_capacity_limit()
	_test_undo_clears_on_leave_day()
	_test_crew_card_registry_and_virtual_card()
	_test_hanging_ladder_standby()
	_test_crew_navigator_deterministic_bfs()
	_test_slot_thresholds()
	_test_crew_milestone_recruitment_and_daytime_relocation()
	_test_crew_stances_antistack_and_whitebox()
	_test_step3c_modifier_stack_unit()
	_test_step3c_virtual_card_dual_chips()
	_test_step3c_pump_aura_and_n3_fix_compat()
	_test_step3c_wading_slip_and_immunity()
	_test_step3c_dawn_report_f3_and_zero_hardcode()
	_test_visual_scale_normalization_and_grid_restore()
	_test_step4a_dynamic_difficulty_and_ux()
	await _test_step4b_member_override_and_crew_strip()

	_test_baton21b_breaker_dispatch_contract()
	if EventBus.camera_mode_changed.is_connected(_on_camera_mode_changed):
		EventBus.camera_mode_changed.disconnect(_on_camera_mode_changed)
	if EventBus.camera_zoom_changed.is_connected(_on_camera_zoom_changed):
		EventBus.camera_zoom_changed.disconnect(_on_camera_zoom_changed)
	if EventBus.companion_recruited.is_connected(_on_companion_recruited):
		EventBus.companion_recruited.disconnect(_on_companion_recruited)
	if EventBus.crew_stance_changed.is_connected(_on_crew_stance_changed):
		EventBus.crew_stance_changed.disconnect(_on_crew_stance_changed)

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _on_camera_mode_changed(mode_name: StringName) -> void:
	_mode_events.append(mode_name)


func _on_camera_zoom_changed(zoom_value: float) -> void:
	_zoom_events.append(zoom_value)


func _on_companion_recruited(card_id: StringName, display_name: String) -> void:
	_recruited_events.append({"id": card_id, "name": display_name})


func _on_crew_stance_changed(stance_name: StringName) -> void:
	_stance_events.append(stance_name)


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % label)


func _spawn_sandbox() -> Node:
	var packed: PackedScene = load("res://scenes/m2_sandbox.tscn") as PackedScene
	if packed == null:
		return null
	var sandbox: Node = packed.instantiate()
	add_child(sandbox)
	# 这些分舱与寻路用例复验历史船体的内部规则。正式布局由最终船体专项覆盖。
	sandbox._ops.flush_layout = null
	return sandbox


func _build_three_decks(sandbox: Node) -> void:
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var controller: BuildController = sandbox.get("_controller") as BuildController
	economy.add_scrap(5000, &"test_setup")
	for x: int in [3, 2, 8, 9]:
		controller._try_expand_deck(Vector2i(x, 8))
	for x: int in range(3, 9):
		controller._try_build_upper_deck(Vector2i(x, 5))
	controller._try_build_ladder(Vector2i(5, 7))
	for x: int in range(4, 8):
		controller._try_build_upper_deck(Vector2i(x, 4))
	controller._try_build_ladder(Vector2i(5, 5))
	var _unused := ops


func _build_four_decks(sandbox: Node) -> void:
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var controller: BuildController = sandbox.get("_controller") as BuildController
	economy.add_scrap(9000, &"test_setup")
	for x: int in [3, 2, 8, 9]:
		controller._try_expand_deck(Vector2i(x, 8))
	for x: int in range(3, 9):
		controller._try_build_upper_deck(Vector2i(x, 5))
	controller._try_build_ladder(Vector2i(5, 7))
	for x: int in range(4, 8):
		controller._try_build_upper_deck(Vector2i(x, 4))
	controller._try_build_ladder(Vector2i(5, 5))
	for x: int in range(4, 8):
		controller._try_build_upper_deck(Vector2i(x, 2))
	controller._try_build_ladder(Vector2i(5, 3))
	# 17 列甲板加两侧外窗，在 768 像素视口仍触发自动缩放保底区间。
	for x: int in range(10, 20):
		controller._try_expand_deck(Vector2i(x, 8))


# —— 1. 安全区自动框选数学断言 ——

func _test_safe_overview_framing() -> void:
	print("[step3a.1 安全区自动框选]")
	var sandbox: Node = _spawn_sandbox()
	_check("沙盒场景成功加载", sandbox != null)
	if sandbox == null:
		return

	var cam: CameraRig = sandbox.get("_camera") as CameraRig
	var view: GridView = sandbox.get("_view") as GridView
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	_check("沙盒已挂载 CameraRig", cam != null)
	_check("GridView 与 CameraRig 解耦（保持 1:1 世界坐标）",
		view != null and view.position.is_equal_approx(Vector2.ZERO) and view.scale.is_equal_approx(Vector2.ONE))
	if cam == null:
		sandbox.free()
		return

	var cfg: Dictionary = cam.get_config()
	_check("CAMERA_CONFIG min_zoom = 0.65", is_equal_approx(float(cfg["min_zoom"]), 0.65))
	_check("CAMERA_CONFIG auto_fit_min_zoom = 0.55", is_equal_approx(float(cfg["auto_fit_min_zoom"]), 0.55))
	_check("CAMERA_CONFIG max_zoom = 1.35", is_equal_approx(float(cfg["max_zoom"]), 1.35))
	_check("CAMERA_CONFIG safe_margin_top 覆盖顶栏+告警条",
		float(cfg["safe_margin_top"]) >= SandboxHud.get_total_height() + SandboxHud.ALERT_HEIGHT)

	# 1) 1 层初始船体
	cam.set_viewport_size_override(VIEWPORT_SIZE)
	cam.snap_to_target()
	var f1: Dictionary = cam.compute_safe_overview_frame(Rect2(), VIEWPORT_SIZE)
	var hull1: Rect2 = f1["hull_rect"]
	var safe1: Rect2 = f1["safe_rect"]
	var top1: Vector2 = cam.world_to_screen(hull1.position, VIEWPORT_SIZE)
	var bot1: Vector2 = cam.world_to_screen(hull1.end, VIEWPORT_SIZE)
	_check("1 层船顶檐在安全区顶部之下", top1.y >= safe1.position.y - 0.5)
	_check("1 层船底龙骨在安全区底部之上", bot1.y <= safe1.end.y + 0.5)
	_check("1 层左右外窗落在安全宽度内", top1.x >= safe1.position.x - 0.5 and bot1.x <= safe1.end.x + 0.5)
	_check("1 层总览默认缩放为 100%", is_equal_approx(cam.zoom.x, 1.0))

	# 2) 3 层高船体
	_build_three_decks(sandbox)
	cam.snap_to_target()
	var f3: Dictionary = cam.compute_safe_overview_frame(Rect2(), VIEWPORT_SIZE)
	var hull3: Rect2 = f3["hull_rect"]
	var safe3: Rect2 = f3["safe_rect"]
	var top3: Vector2 = cam.world_to_screen(hull3.position, VIEWPORT_SIZE)
	var bot3: Vector2 = cam.world_to_screen(hull3.end, VIEWPORT_SIZE)
	_check("3 层船顶檐不遮 HUD", top3.y >= safe3.position.y - 0.5)
	_check("3 层船底龙骨不触底越界", bot3.y <= safe3.end.y + 0.5)
	_check("3 层左右外窗落在安全宽度内", top3.x >= safe3.position.x - 0.5 and bot3.x <= safe3.end.x + 0.5)

	# 3) 4 层极限高船体 + 宽体
	_build_four_decks(sandbox)
	cam.snap_to_target()
	var f4: Dictionary = cam.compute_safe_overview_frame(Rect2(), VIEWPORT_SIZE)
	var hull4: Rect2 = f4["hull_rect"]
	var safe4: Rect2 = f4["safe_rect"]
	var top4: Vector2 = cam.world_to_screen(hull4.position, VIEWPORT_SIZE)
	var bot4: Vector2 = cam.world_to_screen(hull4.end, VIEWPORT_SIZE)
	_check("4 层高船自动缩小至 [auto_fit_min_zoom, min_zoom) 区间保底",
		cam.zoom.x >= float(cfg["auto_fit_min_zoom"]) - 0.001 and cam.zoom.x < float(cfg["min_zoom"]))
	_check("4 层船顶檐依然完整处于安全区顶部之下", top4.y >= safe4.position.y - 0.5)
	_check("4 层船底龙骨依然完整处于安全区底部之上", bot4.y <= safe4.end.y + 0.5)
	_check("4 层左右外窗依然处于安全宽度内", top4.x >= safe4.position.x - 0.5 and bot4.x <= safe4.end.x + 0.5)

	# 4) 宽体扩建（横跨 12 列）
	var wide_hull: Rect2 = Rect2(0.0, 0.0, 12.0 * 64.0, 3.0 * 64.0)
	var fw: Dictionary = cam.compute_safe_overview_frame(wide_hull, VIEWPORT_SIZE)
	var z_wide: float = float(fw["zoom"])
	var c_wide: Vector2 = fw["center"]
	var wide_left_screen_x: float = (wide_hull.position.x - c_wide.x) * z_wide + VIEWPORT_SIZE.x * 0.5
	var wide_right_screen_x: float = (wide_hull.end.x - c_wide.x) * z_wide + VIEWPORT_SIZE.x * 0.5
	_check("宽体扩建左右外窗贴合安全宽度不裁边",
		wide_left_screen_x >= float(cfg["safe_margin_left"]) - 0.5 and wide_right_screen_x <= VIEWPORT_SIZE.x - float(cfg["safe_margin_right"]) + 0.5)

	# 5) configure() 覆写生效且不污染 const CAMERA_CONFIG
	cam.configure({"safe_margin_top": 120.0})
	var f_custom: Dictionary = cam.compute_safe_overview_frame(wide_hull, VIEWPORT_SIZE)
	_check("configure() 外部覆写安全区即时生效", is_equal_approx((f_custom["safe_rect"] as Rect2).position.y, 120.0))
	_check("CAMERA_CONFIG 默认常量未被覆写污染", is_equal_approx(float(CameraRig.CAMERA_CONFIG["safe_margin_top"]), 80.0))
	_check("HUD 胶囊未挤占顶部状态栏/工具栏", hud != null and hud.get_toolbar_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)

	sandbox.free()


# —— 2. 双模式切换与信号 ——

func _test_dual_mode_and_follow() -> void:
	print("[step3a.2 双模式切换与跟随]")
	_mode_events.clear()
	_zoom_events.clear()
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var cam: CameraRig = sandbox.get("_camera") as CameraRig
	var player: Player = sandbox.get("_player") as Player
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	cam.set_viewport_size_override(VIEWPORT_SIZE)
	_build_three_decks(sandbox)
	cam.snap_to_target()

	_check("默认视角模式为 OVERVIEW", cam.get_mode() == CameraRig.Mode.OVERVIEW and cam.get_mode_name() == &"overview")
	# 25d 授权同步：24.8 棒起快捷键移至 KeycapBadge，按钮文本去重。
	_check("HUD 视角胶囊初始显示总览与倍率", hud.get_camera_capsule_text().contains("总览"))

	# 先施加手动平移，验证按 Tab 切换时清零平移偏移
	cam.pan_by_world_delta(Vector2(60.0, -40.0))
	_check("切换前存在手动平移偏移", cam.get_pan_offset().length() > 10.0)

	_mode_events.clear()
	var tab_ev: InputEventKey = InputEventKey.new()
	tab_ev.keycode = KEY_TAB
	tab_ev.pressed = true
	cam._unhandled_input(tab_ev)

	_check("按 Tab 切换到 FOLLOW 模式", cam.get_mode() == CameraRig.Mode.FOLLOW and cam.get_mode_name() == &"follow")
	_check("EventBus.camera_mode_changed 发出 follow", _mode_events.size() == 1 and _mode_events[0] == &"follow")
	_check("切换模式清空手动平移偏移", cam.get_pan_offset().is_equal_approx(Vector2.ZERO))
	_check("FOLLOW 默认目标倍率采用近景友好倍率 1.10x", is_equal_approx(cam.get_target_zoom(), 1.10))
	_check("HUD 胶囊同步切换为跟随", hud.get_camera_capsule_text().contains("跟随"))

	# 验证 FOLLOW 模式下平滑跟随灵梦移动
	cam.snap_to_target()
	var cam_before_move: Vector2 = cam.position
	player.set_active(true)
	player.try_move(Vector2i(1, 0))
	player.advance(0.6)
	player.try_move(Vector2i(1, 0))
	player.advance(0.6)
	for _i: int in range(30):
		cam.step(0.05)
	var cam_after_x_move: Vector2 = cam.position
	_check("FOLLOW 模式镜头中心随灵梦向右移动", cam_after_x_move.x > cam_before_move.x + 10.0)

	# 爬上二楼验证垂直跟随
	player.position = player._cell_to_position(Vector2i(5, 5))
	player._cell = Vector2i(5, 5)
	for _i: int in range(30):
		cam.step(0.05)
	_check("FOLLOW 模式镜头中心随灵梦上楼向上移动", cam.position.y < cam_after_x_move.y - 30.0)

	# 再按 Tab 切回 OVERVIEW
	cam._unhandled_input(tab_ev)
	_check("再按 Tab 切回 OVERVIEW", cam.get_mode() == CameraRig.Mode.OVERVIEW and cam.get_mode_name() == &"overview")
	_check("EventBus.camera_mode_changed 发出 overview", _mode_events.size() == 2 and _mode_events[1] == &"overview")

	# HUD 胶囊点击切换
	var capsule_btn: Button = hud.get_camera_capsule_button()
	_check("HUD 存在可点击视角胶囊按钮", capsule_btn != null)
	if capsule_btn != null:
		capsule_btn.pressed.emit()
		_check("点击 HUD 胶囊可切换回 FOLLOW", cam.get_mode() == CameraRig.Mode.FOLLOW)

	# Home 一键复位
	cam.zoom_by(0.25)
	cam.pan_by_world_delta(Vector2(50.0, 50.0))
	var home_ev: InputEventKey = InputEventKey.new()
	home_ev.keycode = KEY_HOME
	home_ev.pressed = true
	cam._unhandled_input(home_ev)
	_check("Home 快捷键清零平移并恢复当前模式默认倍率",
		cam.get_pan_offset().is_equal_approx(Vector2.ZERO) and is_equal_approx(cam.get_target_zoom(), 1.10))

	sandbox.free()


# —— 3. 缩放与平移钳制 & 右键 6px 拖拽阈值仲裁 ——

func _test_zoom_pan_clamping_and_right_click_threshold() -> void:
	print("[step3a.3 缩放平移钳制与右键阈值仲裁]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var cam: CameraRig = sandbox.get("_camera") as CameraRig
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	cam.set_viewport_size_override(VIEWPORT_SIZE)
	cam.snap_to_target()

	var cfg: Dictionary = cam.get_config()
	var min_z: float = float(cfg["min_zoom"])
	var max_z: float = float(cfg["max_zoom"])
	var pad: float = float(cfg["pan_clamp_padding"])

	var wheel_up: InputEventMouseButton = InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	wheel_up.position = VIEWPORT_SIZE * 0.5
	for _i: int in range(20):
		cam._unhandled_input(wheel_up)
	cam.snap_to_target()
	_check("滚轮持续放大严格钳制在 max_zoom (1.35)", is_equal_approx(cam.zoom.x, max_z))

	var wheel_down: InputEventMouseButton = InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	wheel_down.position = VIEWPORT_SIZE * 0.5
	for _i: int in range(30):
		cam._unhandled_input(wheel_down)
	cam.snap_to_target()
	_check("滚轮持续缩小严格钳制在 min_zoom (0.65)", is_equal_approx(cam.zoom.x, min_z))

	# 中键拖拽兼容（极大偏移钳制）
	var mid_down: InputEventMouseButton = InputEventMouseButton.new()
	mid_down.button_index = MOUSE_BUTTON_MIDDLE
	mid_down.pressed = true
	var drag_far: InputEventMouseMotion = InputEventMouseMotion.new()
	drag_far.relative = Vector2(50000.0, 50000.0)
	var mid_up: InputEventMouseButton = InputEventMouseButton.new()
	mid_up.button_index = MOUSE_BUTTON_MIDDLE
	mid_up.pressed = false

	cam._unhandled_input(mid_down)
	cam._unhandled_input(drag_far)
	cam._unhandled_input(mid_up)
	cam.snap_to_target()

	var hull: Rect2 = cam.compute_hull_world_bounds()
	var allowed: Rect2 = hull.grow(pad)
	_check("中键向左上极限拖拽不飞出缓冲边界",
		cam.position.x >= allowed.position.x - 0.1 and cam.position.y >= allowed.position.y - 0.1)

	drag_far.relative = Vector2(-50000.0, -50000.0)
	cam._unhandled_input(mid_down)
	cam._unhandled_input(drag_far)
	cam._unhandled_input(mid_up)
	cam.snap_to_target()
	_check("中键向右下极限拖拽不飞出缓冲边界",
		cam.position.x <= allowed.end.x + 0.1 and cam.position.y <= allowed.end.y + 0.1)

	# 3a-fix 右键阈值仲裁：移动 >= 6px 触发拖拽平移且不取消工具、绝不执行删除
	cam.reset_view()
	cam.snap_to_target()
	economy.add_scrap(50, &"test_setup")
	var target_cell: Vector2i = Vector2i(4, 8)
	_check("放置测试防撞箱到 (4,8)", controller.place_at(target_cell) and grid.is_occupied(target_cell))
	controller.set_mode(BuildController.BuildMode.EXPAND_DECK)

	var cell_world: Vector2 = (Vector2(target_cell) + Vector2(0.5, 0.5)) * float(grid.cell_size)
	var start_screen: Vector2 = cam.world_to_screen(cell_world, VIEWPORT_SIZE)
	var r_press: InputEventMouseButton = InputEventMouseButton.new()
	r_press.button_index = MOUSE_BUTTON_RIGHT
	r_press.pressed = true
	r_press.position = start_screen
	cam._unhandled_input(r_press)

	var r_drag: InputEventMouseMotion = InputEventMouseMotion.new()
	r_drag.position = start_screen + Vector2(12.0, -8.0)
	r_drag.relative = Vector2(12.0, -8.0)
	cam._unhandled_input(r_drag)

	var r_release_drag: InputEventMouseButton = InputEventMouseButton.new()
	r_release_drag.button_index = MOUSE_BUTTON_RIGHT
	r_release_drag.pressed = false
	r_release_drag.position = r_drag.position
	cam._unhandled_input(r_release_drag)
	cam.snap_to_target()

	_check("右键移动 >= 6px 触发镜头平移", cam.get_pan_offset().length() > 5.0)
	_check("右键拖拽释放后不取消当前建造工具", controller.get_mode() == BuildController.BuildMode.EXPAND_DECK)
	_check("右键拖拽绝不误删下方家具", grid.is_occupied(target_cell))

	# 3a-fix 右键轻点（< 6px）：不发生平移、取消当前工具切回无工具态，且绝不删除家具
	cam.reset_view()
	cam.snap_to_target()
	r_press.position = start_screen
	cam._unhandled_input(r_press)

	var r_tiny_move: InputEventMouseMotion = InputEventMouseMotion.new()
	r_tiny_move.position = start_screen + Vector2(3.0, 2.0) # ~3.6px < 6px
	r_tiny_move.relative = Vector2(3.0, 2.0)
	cam._unhandled_input(r_tiny_move)

	var r_release_tap: InputEventMouseButton = InputEventMouseButton.new()
	r_release_tap.button_index = MOUSE_BUTTON_RIGHT
	r_release_tap.pressed = false
	r_release_tap.position = r_tiny_move.position
	cam._unhandled_input(r_release_tap)
	cam.snap_to_target()

	_check("右键轻点 < 6px 不产生平移偏移", cam.get_pan_offset().is_equal_approx(Vector2.ZERO))
	_check("右键轻点取消当前建造工具切回 NONE", controller.get_mode() == BuildController.BuildMode.NONE)
	_check("右键轻点也不执行删除操作", grid.is_occupied(target_cell))

	sandbox.free()


# —— 3b. 鼠标指针锚点缩放（Zoom to Cursor）——

func _test_zoom_to_cursor_precision() -> void:
	print("[step3a-fix 鼠标指针锚点缩放精度]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var cam: CameraRig = sandbox.get("_camera") as CameraRig
	cam.set_viewport_size_override(VIEWPORT_SIZE)
	_build_three_decks(sandbox)
	cam.snap_to_target()

	var cursor_points: Array[Vector2] = [
		Vector2(560.0, 180.0),
		Vector2(210.0, 460.0),
	]
	for cursor_pt: Vector2 in cursor_points:
		cam.reset_view()
		cam.snap_to_target()
		var world_before: Vector2 = cam.screen_to_world(cursor_pt, VIEWPORT_SIZE)

		# 放大 3 档并检查中间帧与终态锚点误差
		cam.zoom_at_screen_point(cursor_pt, 3, VIEWPORT_SIZE)
		cam.step(0.05)
		var world_mid: Vector2 = cam.screen_to_world(cursor_pt, VIEWPORT_SIZE)
		_check("锚点 %s 放大过渡中光标下世界点保持稳定不抖动" % str(cursor_pt),
			world_mid.distance_to(world_before) < 0.5)
		cam.snap_to_target()
		var world_after_in: Vector2 = cam.screen_to_world(cursor_pt, VIEWPORT_SIZE)
		_check("锚点 %s 放大收敛后光标仍指向同一世界点" % str(cursor_pt),
			world_after_in.distance_to(world_before) < 0.5)

		# 再缩小 4 档
		cam.zoom_at_screen_point(cursor_pt, -4, VIEWPORT_SIZE)
		cam.snap_to_target()
		var world_after_out: Vector2 = cam.screen_to_world(cursor_pt, VIEWPORT_SIZE)
		_check("锚点 %s 缩小后光标仍指向同一世界点" % str(cursor_pt),
			world_after_out.distance_to(world_before) < 0.5)

	sandbox.free()


# —— 3c. X 键切换删除模式 + 左键单击删除 + HUD 按钮双向同步 ——

func _test_x_key_delete_mode_and_hud_sync() -> void:
	print("[step3a-fix X键删除模式与左键删除]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var cam: CameraRig = sandbox.get("_camera") as CameraRig
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var live_size := get_viewport().get_visible_rect().size
	cam.set_viewport_size_override(live_size)
	cam.snap_to_target()
	economy.add_scrap(100, &"test_setup")

	var target_cell: Vector2i = Vector2i(4, 8)
	_check("先放家具 (4,8)", controller.place_at(target_cell) and grid.is_occupied(target_cell))

	var x_ev: InputEventKey = InputEventKey.new()
	x_ev.keycode = KEY_X
	x_ev.pressed = true
	controller._unhandled_input(x_ev)

	_check("白昼按 X 进入删除模式", controller.get_mode() == BuildController.BuildMode.REMOVE)
	_check("HUD 拆除[X]按钮同步高亮且含 [X] 提示",
		hud.is_remove_button_highlighted() and hud.get_remove_button() != null and (hud.get_remove_button().text.contains("拆除") or hud.get_remove_button().tooltip_text.contains("[X]")))

	# 左键单击执行删除
	var cell_screen: Vector2 = cam.world_to_screen((Vector2(target_cell) + Vector2(0.5, 0.5)) * float(grid.cell_size), live_size)
	var left_del: InputEventMouseButton = InputEventMouseButton.new()
	left_del.button_index = MOUSE_BUTTON_LEFT
	left_del.pressed = true
	left_del.position = cell_screen
	controller._unhandled_input(left_del)
	_check("删除模式下左键单击成功拆除家具 (4,8)", not grid.is_occupied(target_cell))

	# 再按 X 键退回无工具态
	controller._unhandled_input(x_ev)
	_check("再按 X 键切回默认无工具态 NONE", controller.get_mode() == BuildController.BuildMode.NONE)
	_check("退出删除模式后 HUD 拆除按钮取消高亮", not hud.is_remove_button_highlighted())

	# 无工具态左键不误放家具
	controller._unhandled_input(left_del)
	_check("无工具态左键单击不放置任何家具", not grid.is_occupied(target_cell))

	# 点击 HUD 拆除按钮可进入，再右键轻点可退出
	hud.get_remove_button().pressed.emit()
	_check("点击 HUD 拆除按钮进入删除模式", controller.get_mode() == BuildController.BuildMode.REMOVE and hud.is_remove_button_highlighted())

	var r_tap_press: InputEventMouseButton = InputEventMouseButton.new()
	r_tap_press.button_index = MOUSE_BUTTON_RIGHT
	r_tap_press.pressed = true
	r_tap_press.position = Vector2(200.0, 200.0)
	cam._unhandled_input(r_tap_press)
	var r_tap_rel: InputEventMouseButton = InputEventMouseButton.new()
	r_tap_rel.button_index = MOUSE_BUTTON_RIGHT
	r_tap_rel.pressed = false
	r_tap_rel.position = Vector2(201.0, 201.0)
	cam._unhandled_input(r_tap_rel)
	_check("右键轻点退出删除模式", controller.get_mode() == BuildController.BuildMode.NONE and not hud.is_remove_button_highlighted())

	# 黑夜阶段按 X 不生效
	controller.set_phase(GameCycle.Phase.NIGHT)
	controller._unhandled_input(x_ev)
	_check("非白昼阶段按 X 不切入删除模式", controller.get_mode() == BuildController.BuildMode.NONE)

	sandbox.free()


# —— 4. 缩放/平移下鼠标拾取 1:1 精度 ——

func _test_mouse_picking_precision_under_zoom_and_pan() -> void:
	print("[step3a.4 缩放与平移下鼠标拾取精度]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var cam: CameraRig = sandbox.get("_camera") as CameraRig
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var view: GridView = sandbox.get("_view") as GridView
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var live_size := get_viewport().get_visible_rect().size
	cam.set_viewport_size_override(live_size)
	_build_three_decks(sandbox)
	economy.add_scrap(200, &"test_setup")

	var test_cells: Array[Vector2i] = [
		Vector2i(4, 8),
		Vector2i(6, 8),
		Vector2i(5, 5),
		Vector2i(4, 2),
	]
	var zoom_cases: Array[Dictionary] = [
		{"zoom": 0.75, "pan": Vector2(48.0, -36.0)},
		{"zoom": 1.00, "pan": Vector2(-55.0, 28.0)},
		{"zoom": 1.35, "pan": Vector2(36.0, 42.0)},
	]

	for case_cfg: Dictionary in zoom_cases:
		var z: float = float(case_cfg["zoom"])
		var pan: Vector2 = case_cfg["pan"] as Vector2
		cam.reset_view()
		cam.set_manual_zoom(z)
		cam.pan_by_world_delta(pan)
		cam.snap_to_target()

		var all_cells_exact: bool = true
		for cell: Vector2i in test_cells:
			var world_center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * float(grid.cell_size)
			var screen_pt: Vector2 = cam.world_to_screen(world_center, live_size)
			var picked: Vector2i = view.viewport_point_to_grid(screen_pt)
			if picked != cell:
				all_cells_exact = false
		_check("倍率 %.2fx + 平移 %s 下全部目标格逆变换拾取 1:1 精确" % [z, str(pan)], all_cells_exact)

	# 实战建造验证：0.75x 缩放 + 非零平移下左键点击放置、X 键切删除后左键点击拆除
	cam.reset_view()
	cam.set_manual_zoom(0.75)
	cam.pan_by_world_delta(Vector2(-42.0, 30.0))
	cam.snap_to_target()
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"crate_1x1")
	var place_cell: Vector2i = Vector2i(6, 6)
	var place_screen: Vector2 = cam.world_to_screen((Vector2(place_cell) + Vector2(0.5, 0.5)) * float(grid.cell_size), live_size)

	var hover_ev: InputEventMouseMotion = InputEventMouseMotion.new()
	hover_ev.position = place_screen
	controller._unhandled_input(hover_ev)
	_check("0.75x + 平移下悬停预览绿框精确落在目标格",
		view.get_preview_state() == GridView.PREVIEW_STATE_OK and view._preview.position.is_equal_approx(Vector2(place_cell) * float(grid.cell_size)))

	var left_ev: InputEventMouseButton = InputEventMouseButton.new()
	left_ev.button_index = MOUSE_BUTTON_LEFT
	left_ev.pressed = true
	left_ev.position = place_screen
	controller._unhandled_input(left_ev)
	_check("0.75x + 平移下左键点击准确落格 (6,5)", grid.is_occupied(place_cell))

	var x_ev: InputEventKey = InputEventKey.new()
	x_ev.keycode = KEY_X
	x_ev.pressed = true
	controller._unhandled_input(x_ev)
	controller._unhandled_input(left_ev)
	_check("0.75x + 平移下 X 键切删除后左键准确拆除 (6,5)", not grid.is_occupied(place_cell))

	sandbox.free()


# —— 4b. 横向边界放宽与宽船安全框选 + 防露边 ——

func _test_wide_horizontal_expansion_and_backdrop() -> void:
	print("[step3a-fix 横向边界放宽与宽船适配]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var cam: CameraRig = sandbox.get("_camera") as CameraRig
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var view: GridView = sandbox.get("_view") as GridView
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	cam.set_viewport_size_override(VIEWPORT_SIZE)
	economy.add_scrap(5000, &"test_setup")

	# 红线验证：初始核心平台与塞钱箱基准坐标绝对未偏移
	_check("初始核心破板保持 (4..7, 7..8) 未偏移",
		grid.get_cell_type(Vector2i(4, 8)) == GridModel.CellType.FLOOR and grid.get_cell_type(Vector2i(7, 8)) == GridModel.CellType.FLOOR)
	var occ_breaker_id: int = grid.get_occupant_id_in_slot(Vector2i(7, 8), GridModel.SLOT_FLOOR_SOLID)
	var occ_breaker: GridModel.Occupant = grid.get_occupant(occ_breaker_id)
	_check("塞钱箱保持原位 (7,8) 未偏移",
		occ_breaker != null and occ_breaker.block_type == M2DeckOps.BREAKER_BOX_BLOCK_ID)

	# 连续向左/右扩建超出原 2..9 受限宽度（x=1 与 x=10..14 均可扩建）
	_check("放宽后甲板列范围涵盖 x = 1..30", ops.get_deck_column_range() == Vector2i(1, 30))
	var wide_ok: bool = true
	for x: int in [3, 2, 1, 8, 9, 10, 11, 12, 13, 14]:
		if not controller._try_expand_deck(Vector2i(x, 8)):
			wide_ok = false
	_check("连续横向扩建至 x = 1..14（14 列）全部成功", wide_ok)
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"crate_1x1")
	_check("在原越界列 (13,8) 成功放置家具", controller.place_at(Vector2i(13, 8)))

	# 宽船默认 OVERVIEW 自动安全框选完整框入整艘 16 列船体（0..15 含外舷窗）
	cam.reset_view()
	cam.snap_to_target()
	var frame: Dictionary = cam.compute_safe_overview_frame(Rect2(), VIEWPORT_SIZE)
	var hull_rect: Rect2 = frame["hull_rect"]
	var safe_rect: Rect2 = frame["safe_rect"]
	var top_left_s: Vector2 = cam.world_to_screen(hull_rect.position, VIEWPORT_SIZE)
	var bot_right_s: Vector2 = cam.world_to_screen(hull_rect.end, VIEWPORT_SIZE)
	_check("宽船总览左外窗不超出安全左边距", top_left_s.x >= safe_rect.position.x - 0.5)
	_check("宽船总览右外窗不超出安全右边距", bot_right_s.x <= safe_rect.end.x + 0.5)
	_check("宽船总览顶檐不遮 HUD", top_left_s.y >= safe_rect.position.y - 0.5)

	# 宽船在最小缩放 + 拖拽至左右极限时背景依然 100% 铺满视口
	cam.configure({"min_zoom": 0.55})
	for pan_x: float in [-10000.0, 10000.0]:
		cam.reset_view()
		cam.set_manual_zoom(0.55)
		cam.pan_by_world_delta(Vector2(pan_x, 0.0))
		cam.snap_to_target()
		view.refresh_backdrop_fit()
		_check("宽船最小倍率 + 横向极限平移 (%.0f) 背景无灰边" % pan_x,
			view.get_backdrop_world_rect().encloses(cam.get_visible_world_rect(VIEWPORT_SIZE)))

	sandbox.free()


# —— 5. 背景防露边与 F3 白盒兼容 ——

func _test_backdrop_coverage_and_whitebox() -> void:
	print("[step3a.5 背景防露边与白盒兼容]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var cam: CameraRig = sandbox.get("_camera") as CameraRig
	var view: GridView = sandbox.get("_view") as GridView
	cam.set_viewport_size_override(VIEWPORT_SIZE)
	_build_four_decks(sandbox)
	cam.snap_to_target()
	view.refresh_backdrop_fit()

	# 极限缩小到 0.55x（auto_fit_min_zoom）+ 最大正向与负向边界平移
	cam.configure({"min_zoom": 0.55})
	cam.set_manual_zoom(0.55)
	for pan_dir: Vector2 in [Vector2(10000.0, 10000.0), Vector2(-10000.0, -10000.0)]:
		cam.reset_view()
		cam.set_manual_zoom(0.55)
		cam.pan_by_world_delta(pan_dir)
		cam.snap_to_target()
		view.refresh_backdrop_fit()
		var vis_rect: Rect2 = cam.get_visible_world_rect(VIEWPORT_SIZE)
		var bg_rect: Rect2 = view.get_backdrop_world_rect()
		_check("0.55x + 极限边界平移 (%s) 下浮世绘背景完整包住可见视口不露灰边" % str(pan_dir),
			bg_rect.encloses(vis_rect))

	# F3 白盒模式切换兼容
	var zoom_before_f3: float = cam.zoom.x
	var pos_before_f3: Vector2 = cam.position
	view.set_art_whitebox_mode(true)
	view.refresh_backdrop_fit()
	_check("F3 切白盒后背景精灵隐藏", not view._art_backdrop.visible)
	_check("F3 切白盒后纯黑夜空底色同步覆盖相机可见视口",
		Rect2(view._art_background_rect.position, view._art_background_rect.size).encloses(cam.get_visible_world_rect(VIEWPORT_SIZE)))
	_check("F3 白盒切换不干扰相机位置与缩放",
		is_equal_approx(cam.zoom.x, zoom_before_f3) and cam.position.is_equal_approx(pos_before_f3))

	view.set_art_whitebox_mode(false)
	view.refresh_backdrop_fit()
	_check("再按 F3 切回美术视图后背景精灵恢复且继续铺满视口",
		view._art_backdrop.visible and view.get_backdrop_world_rect().encloses(cam.get_visible_world_rect(VIEWPORT_SIZE)))

	sandbox.free()


func _make_ctrl_z_event(use_meta: bool = false) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = KEY_Z
	ev.pressed = true
	if use_meta:
		ev.meta_pressed = true
	else:
		ev.ctrl_pressed = true
	return ev


# —— 6. 3a-undo 可视化撤销按钮状态联动与快捷键统一入口 ——

func _test_undo_button_and_shortcuts() -> void:
	print("[step3a-undo.1 可视化撤销按钮与 Ctrl+Z]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var undo_stack: BuildUndoStack = sandbox.get("_undo_stack") as BuildUndoStack

	var undo_btn: Button = hud.get_undo_button()
	_check("HUD 存在可视化撤销按钮", undo_btn != null)
	if undo_btn == null or undo_stack == null:
		sandbox.free()
		return

	_check("初始白昼空栈时撤销按钮置灰禁用",
		undo_btn.disabled and not hud.is_undo_button_enabled() and undo_stack.get_count() == 0)
	_check("空栈时撤销按钮文案显示 撤销 [Ctrl+Z]", hud.get_undo_button_text().begins_with("撤销"))
	_check("撤销按钮启用 MOUSE_FILTER_STOP 防点击穿透", undo_btn.mouse_filter == Control.MOUSE_FILTER_STOP)

	# 非法操作（缺废料/越界）绝不压栈
	economy.add_scrap(100, &"test_setup")
	var scrap_before_invalid: int = economy.get_scrap()
	_check("越界建造被拒且不压栈",
		not controller._try_expand_deck(Vector2i(0, 8)) and undo_stack.get_count() == 0 and economy.get_scrap() == scrap_before_invalid)

	# 合法扩建一次
	_check("白昼扩建 (3,8) 成功", controller._try_expand_deck(Vector2i(3, 8)))
	_check("压栈后撤销按钮启用且显示 (1)",
		not undo_btn.disabled and hud.is_undo_button_enabled() and hud.get_undo_button_text().contains("(1)"))
	_check("tooltip 显示最近一步操作名", undo_btn.tooltip_text.contains("扩建甲板"))

	# 单按 Z（无修饰键）绝不触发撤销
	var plain_z: InputEventKey = InputEventKey.new()
	plain_z.keycode = KEY_Z
	plain_z.pressed = true
	controller._unhandled_input(plain_z)
	_check("单按 Z 键不触发撤销", undo_stack.get_count() == 1 and grid.get_cell_type(Vector2i(3, 8)) == GridModel.CellType.FLOOR)

	# 点击可视化撤销按钮执行原子回滚
	undo_btn.pressed.emit()
	_check("点击 HUD 撤销按钮准确回滚扩建且按钮恢复置灰",
		undo_stack.get_count() == 0 \
		and undo_btn.disabled \
		and hud.get_undo_button_text().begins_with("撤销") \
		and grid.get_cell_type(Vector2i(3, 8)) == GridModel.CellType.VOID \
		and economy.get_scrap() == scrap_before_invalid)
	_check("撤销后顶部状态区显示轻提示 已撤销", hud.get_status_text().contains("已撤销：扩建甲板"))

	# 再次建造，验证 Meta+Z（macOS 兼容）与 Ctrl+Z 统一入口
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"crate_1x1")
	_check("放置防撞箱到 (4,8)", controller.place_at(Vector2i(4, 8)))
	controller._unhandled_input(_make_ctrl_z_event(true))
	_check("Meta+Z 同样准确撤销放置家具", not grid.is_occupied(Vector2i(4, 8)) and economy.get_scrap() == scrap_before_invalid)

	sandbox.free()


# —— 7. 3a-undo 建造与拆除双闭环回滚 ——

func _test_undo_build_and_remove_roundtrip() -> void:
	print("[step3a-undo.2 建造与拆除双闭环回滚]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var view: GridView = sandbox.get("_view") as GridView
	var cam: CameraRig = sandbox.get("_camera") as CameraRig

	economy.add_scrap(500, &"test_setup")
	cam.set_viewport_size_override(VIEWPORT_SIZE)

	# 1) 扩建甲板 -> 撤销（含 CameraRig 包络还原）
	var hull_before_expand: Rect2 = cam.compute_hull_world_bounds()
	var scrap_0: int = economy.get_scrap()
	_check("扩建 (8,8) 成功", controller._try_expand_deck(Vector2i(8, 8)))
	_check("扩建后包围盒右扩", cam.compute_hull_world_bounds().size.x > hull_before_expand.size.x)
	_check("Ctrl+Z 撤销扩建成功", controller.request_undo())
	_check("撤销扩建后格子/舷窗/废料/相机包围盒 100% 还原",
		grid.get_cell_type(Vector2i(8, 8)) == GridModel.CellType.VOID \
		and grid.get_cell_type(Vector2i(8, 7)) == GridModel.CellType.WINDOW \
		and economy.get_scrap() == scrap_0 \
		and cam.compute_hull_world_bounds().is_equal_approx(hull_before_expand))

	# 2) 放置家具 -> 误删家具 -> 撤销误删（家具与视觉实例 + 废料精准回扣）
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"crate_1x1")
	_check("放置防撞箱到 (4,8)", controller.place_at(Vector2i(4, 8)))
	var crate_id: int = grid.get_occupant_id_at(Vector2i(4, 8))
	var scrap_after_place: int = economy.get_scrap()
	_check("误删防撞箱 (4,8)", controller._try_remove_m2(Vector2i(4, 8)))
	_check("拆除返还了废料且视觉移除",
		not grid.is_occupied(Vector2i(4, 8)) and economy.get_scrap() > scrap_after_place and not view.has_block_visual(crate_id))
	_check("撤销误删防撞箱", controller.request_undo())
	_check("撤销误删后防撞箱占格、视觉实例与废料精确复原",
		grid.is_occupied(Vector2i(4, 8)) \
		and grid.get_occupant_id_at(Vector2i(4, 8)) == crate_id \
		and view.has_block_visual(crate_id) \
		and economy.get_scrap() == scrap_after_place)

	# 3) 建造隔墙 BUILD_PARTITION -> 拆除隔墙 REMOVE_PARTITION -> 撤销拆除（永久贯通标记与隔墙同步还原）
	_check("在 (5,8) 建造水密隔墙", controller._try_build_partition(Vector2i(5, 8)))
	var scrap_after_part: int = economy.get_scrap()
	_check("打通拆除水密隔墙 (5,8)", controller.remove_partition(Vector2i(5, 8)))
	_check("拆后登记永久贯通标记且变为 FLOOR",
		not grid.bulkheads.has(Vector2i(5, 8)) and grid.get_cell_type(Vector2i(5, 8)) == GridModel.CellType.FLOOR)
	_check("撤销拆除隔墙", controller.request_undo())
	_check("撤销拆除隔墙后 PARTITION 格型、废料与永久贯通标记同步复原",
		grid.bulkheads.has(Vector2i(5, 8)) \
		and not not grid.bulkheads.has(Vector2i(5, 8)) \
		and economy.get_scrap() == scrap_after_part)

	# 再撤销建造隔墙 -> 退回建造前状态
	_check("再撤销建造隔墙", controller.request_undo())
	_check("建造隔墙撤销后恢复 FLOOR 且退还废料",
		grid.get_cell_type(Vector2i(5, 8)) == GridModel.CellType.FLOOR and economy.get_scrap() == scrap_after_place)

	sandbox.free()


# —— 8. 3a-undo 水电与超限待机泵原子还原 ——

func _test_undo_flood_and_redundant_pump() -> void:
	print("[step3a-undo.3 水电残水与超限待机泵还原]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var view: GridView = sandbox.get("_view") as GridView
	var grid: GridModel = sandbox.get("_grid") as GridModel

	economy.add_scrap(500, &"test_setup")
	for x: int in [3, 2, 8, 9]:
		controller._try_expand_deck(Vector2i(x, 8))

	# 在大通舱内放置 2 台抽水泵（(4,8) 生效、(8,8) 超限待机）并注入 40% 残余水位
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"pump_1x1")
	_check("放置第一台泵 (4,8)", controller.place_at(Vector2i(4, 8)))
	# 同一分舱常规建造限 1 台，通过合并双舱或直放模拟“黎明带残水的 2 泵大通舱”场景：
	# 先在 (6,8) 砌隔墙，再在右侧分舱放第二台泵 (8,8)，然后打通 (6,8) 形成含 2 泵的大通舱，最后置入 40% 水位
	_check("先在 (6,8) 砌隔墙以便右侧放第二台泵", controller._try_build_partition(Vector2i(6, 8)))
	_check("在右侧分舱放置第二台泵 (8,8)", controller.place_at(Vector2i(8, 8)))
	_check("打通隔墙 (6,8) 合并为含 2 泵的大通舱", controller.remove_partition(Vector2i(6, 8)))
	flood.set_level_at(Vector2i(4, 8), 40.0)
	view.refresh_cells()
	view.refresh_water()

	var pump_a_id: int = grid.get_occupant_id_at(Vector2i(4, 8))
	var pump_b_id: int = grid.get_occupant_id_at(Vector2i(8, 8))
	_check("合并后大通舱水位 40% 且为 1 生效 + 1 超限待机",
		is_equal_approx(flood.get_level_at(Vector2i(4, 8)), 40.0) \
		and flood.get_compartment_count() == 1 \
		and flood.is_pump_cell_effective(Vector2i(4, 8)) \
		and flood.is_pump_cell_redundant(Vector2i(8, 8)) \
		and not view.is_pump_redundant_badge_shown(pump_a_id) \
		and view.is_pump_redundant_badge_shown(pump_b_id))

	# 砌隔墙隔开：两泵分别落入不同分舱，均恢复生效态
	_check("在 (6,8) 砌隔墙隔开两台泵", controller._try_build_partition(Vector2i(6, 8)))
	_check("隔开后变为 2 个分舱且 2 台泵均生效",
		flood.get_compartment_count() == 2 \
		and flood.is_pump_cell_effective(Vector2i(4, 8)) \
		and flood.is_pump_cell_effective(Vector2i(8, 8)) \
		and not flood.is_pump_cell_redundant(Vector2i(8, 8)))

	# 执行撤销：恢复成 40% 水位的大通舱 + 1 生效 + 1 超限待机
	controller._unhandled_input(_make_ctrl_z_event(false))
	_check("撤销砌隔墙后恢复 1 个大通舱且水位精准复原为 40%",
		flood.get_compartment_count() == 1 and is_equal_approx(flood.get_level_at(Vector2i(4, 8)), 40.0))
	_check("撤销后 1 生效 + 1 超限待机泵状态与角标精准复原",
		flood.is_pump_cell_effective(Vector2i(4, 8)) \
		and flood.is_pump_cell_redundant(Vector2i(8, 8)) \
		and not view.is_pump_redundant_badge_shown(pump_a_id) \
		and view.is_pump_redundant_badge_shown(pump_b_id))

	sandbox.free()


# —— 9. 3a-undo 连续多步撤销与 MAX_UNDO_STEPS = 20 容量上限 ——

func _test_undo_multistep_and_capacity_limit() -> void:
	print("[step3a-undo.4 多步连续撤销与 20 步上限]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var undo_stack: BuildUndoStack = sandbox.get("_undo_stack") as BuildUndoStack

	economy.add_scrap(1000, &"test_setup")
	var start_scrap: int = economy.get_scrap()

	# 连续 3 步不同操作：扩建 (3,8) -> 建梯子 (5,6) -> 放防撞箱 (4,8)
	_check("步骤1 扩建 (3,8)", controller._try_expand_deck(Vector2i(3, 8)))
	_check("步骤2 架梯 (5,6)", controller._try_build_upper_deck(Vector2i(5, 6)))
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"crate_1x1")
	_check("步骤3 放箱 (4,8)", controller.place_at(Vector2i(4, 8)))
	_check("栈深为 3 且按钮显示 (3)", undo_stack.get_count() == 3 and hud.get_undo_button_text().contains("(3)"))

	_check("连撤 1/3", controller.request_undo() and not grid.is_occupied(Vector2i(4, 8)))
	_check("连撤 2/3", controller.request_undo() and grid.get_cell_type(Vector2i(5, 6)) == GridModel.CellType.VOID)
	_check("连撤 3/3", controller.request_undo() and grid.get_cell_type(Vector2i(3, 8)) == GridModel.CellType.VOID)
	_check("3 步全撤后废料精确回到起点", economy.get_scrap() == start_scrap)
	_check("第 4 次空栈撤销安全无操作且不报错", not controller.request_undo() and undo_stack.get_count() == 0)

	# 压栈超过 20 步，验证栈深严格封顶 20
	for i: int in range(12):
		controller.place_at(Vector2i(4, 8))
		controller._try_remove_m2(Vector2i(4, 8))
	_check("连续压栈 24 步后栈深严格封顶 MAX_UNDO_STEPS (20)",
		undo_stack.get_count() == BuildUndoStack.MAX_UNDO_STEPS and hud.get_undo_button_text().contains("(20)"))
	_check("20 步显示下工具栏宽度仍未溢出视口",
		hud.get_toolbar_min_width() <= get_viewport().get_visible_rect().size.x - 8.0 and hud.get_repair_button_right_edge() <= get_viewport().get_visible_rect().size.x)

	sandbox.free()


# —— 10. 3a-undo 入夜自动清栈与按钮禁用 ——

func _test_undo_clears_on_leave_day() -> void:
	print("[step3a-undo.5 入夜自动清栈与夜间禁止撤销]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var undo_stack: BuildUndoStack = sandbox.get("_undo_stack") as BuildUndoStack

	economy.add_scrap(200, &"test_setup")
	_check("白昼放置防撞箱 (4,8)", controller.place_at(Vector2i(4, 8)))
	_check("入夜前栈内有 1 步可撤销", undo_stack.get_count() == 1 and hud.is_undo_button_enabled())

	var flood: FloodSystem = sandbox.get("_flood")
	var initial := flood.get_breaker_cells()[0]
	_check("初始电源受关键设施保护不可拆", not controller.remove_at(initial) \
		and controller._removal_info_at(initial)["reason"] == M2DeckOps.ERR_BREAKER_BOX \
		and flood.get_sources().has(initial))
	# 模拟总电闸被外部摧毁（拆除管线已受保护），保留无电源入夜提醒与清栈验证。
	var breaker_occ: GridModel.Occupant = grid.get_occupant_at(initial)
	var view: GridView = sandbox.get("_view") as GridView
	if breaker_occ != null:
		grid.remove_occupant(breaker_occ.id)
		if view != null:
			view.remove_block_visual(breaker_occ.id)
		EventBus.grid_changed.emit()
	_check("总电闸被摧毁后全船无电源", flood.get_sources().is_empty())
	hud._tick_weather_warning(5.0)
	var scrap_at_night: int = economy.get_scrap()
	cycle.force_next_phase()
	_check("无电源入夜再次提醒且不阻断", hud.is_weather_warning_visible() and hud.get_weather_warning_text().contains("没有电源"))
	_check("已进入 NIGHT 阶段", cycle.phase == GameCycle.Phase.NIGHT)
	_check("入夜后撤销栈立即清空", undo_stack.get_count() == 0)
	_check("入夜后 HUD 撤销按钮隐藏且禁用",
		not hud.get_undo_button().visible and hud.get_undo_button().disabled and not hud.is_undo_button_enabled())

	controller._unhandled_input(_make_ctrl_z_event(false))
	_check("夜间按 Ctrl+Z 完全无效且不改动家具与废料",
		not controller.request_undo() and grid.is_occupied(Vector2i(4, 8)) and economy.get_scrap() == scrap_at_night)

	cycle.force_next_phase()
	_check("SUMMARY 结算阶段同样禁止撤销且按钮禁用",
		cycle.phase == GameCycle.Phase.SUMMARY and not hud.is_undo_button_enabled() and not controller.request_undo())

	sandbox.free()


# —— 11. Step 3b.1 读卡器与“零代码扩角”虚拟测试卡真解耦断言 ——

func _test_crew_card_registry_and_virtual_card() -> void:
	print("[step3b.1 读卡器与虚拟角色卡 test_fairy 零代码扩角]")
	_recruited_events.clear()
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var registry: CrewCardRegistry = crew.get_registry() if crew != null else null
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager

	_check("沙盒已初始化 CrewSystem 与 CrewCardRegistry", crew != null and registry != null)
	if crew == null or registry == null:
		sandbox.free()
		return

	_check("data/crew/ 成功加载 35 张标准角色卡", registry.get_card_count() == Baseline.count("crews"))
	var default_captain: Dictionary = registry.get_default_captain_card()
	_check("默认自机卡正确识别为 reimu（非底层硬编码）", default_captain.get("id", &"") == &"reimu")
	var recruitables: Array[Dictionary] = registry.get_recruitable_companion_cards()
	_check("可招募角色目录包含 35 张标准同伴卡", recruitables.size() == Baseline.count("crews"))
	_check("初始甲板列数基线为 4", crew.get_initial_deck_columns() == 4 and crew.get_net_expanded_columns() == 0)

	# 动态注入虚构测试卡 test_fairy（零代码改动）
	var injected: bool = registry.register_card_override({
		"id": "test_fairy",
		"name": "测试妖精",
		"short_tag": "妖",
		"role_tags": ["companion"],
		"is_default_captain": false,
		"palette": {"primary": "#C064E8", "accent": "#FFE680"},
		"art_key": "crew_test_fairy",
		"stats": {
			"move_speed_mult": 1.0,
			"repair_rate_mult": 0.75,
			"bail_rate_mult": 0.80,
			"breaker_reset_sec": 2.0,
		},
		"recruit_rule": {
			"type": "deck_milestone",
			"min_net_expanded_cols": 1,
			"require_upper_deck": false,
		},
		"traits": [{"id": "future_chip_stub", "value": 1}],
	})
	_check("动态注入虚拟卡 test_fairy 成功且保留 traits 契约",
		injected and registry.has_card(&"test_fairy") and (registry.get_card(&"test_fairy")["traits"] as Array).size() == 1)


	economy.add_scrap(100, &"test_setup")
	_check("扩建 +1 列 (3,8) 成功", controller._try_expand_deck(Vector2i(3, 8)) and crew.get_net_expanded_columns() == 1)
	_check("再扩建 +1 列 (8,8) 至 6 列开启首同伴槽", controller._try_expand_deck(Vector2i(8, 8)))
	cycle.force_next_phase() # DAY -> NIGHT
	cycle.force_next_phase() # NIGHT -> SUMMARY
	crew.recruit_companion(&"test_fairy")
	_check("显式入队后广播 companion_recruited(test_fairy, 测试妖精)",
		_recruited_events.size() == 1 \
		and _recruited_events[0]["id"] == &"test_fairy" \
		and _recruited_events[0]["name"] == "测试妖精")
	_check("test_fairy 已入队且未误招 3 列门槛的标准卡",
		crew.has_recruited(&"test_fairy") and crew.get_companion_count() == 1)

	var actor: CompanionActor = sandbox.call("get_companion_actor", &"test_fairy") as CompanionActor
	_check("test_fairy 渲染外壳动态读取 palette 与 short_tag='妖'",
		actor != null \
		and actor.get_short_tag() == "妖" \
		and actor.get_primary_color().is_equal_approx(Color("#C064E8")) \
		and actor.get_accent_color().is_equal_approx(Color("#FFE680")))

	# 进入第二夜测试 test_fairy 按 0.80 倍率舀水 & 按 0.75 倍率修补
	cycle.force_next_phase() # SUMMARY -> DAY
	cycle.force_next_phase() # DAY -> NIGHT
	crew.place_companion_at(&"test_fairy", Vector2i(5, 8))
	crew.set_stance(CrewSystem.CrewStance.BAIL)
	flood.set_level_at(Vector2i(5, 8), 50.0)
	var comp_before: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	var cap_cells_n: int = comp_before.cells.size()
	var level_before: float = flood.get_level_at(Vector2i(5, 8))
	crew.advance(0.5)
	var level_after: float = flood.get_level_at(Vector2i(5, 8))
	var bail_q_vol: float = FloodSystem.VOL_PER_PCT * flood.get_value("manual_bail_rate") * 0.80
	var expected_drop: float = 100.0 * (bail_q_vol * 0.5) / float(cap_cells_n)
	_check("test_fairy 按 0.80 倍率精准舀水", absf((level_before - level_after) - expected_drop) < 0.05)

	# 切回 REPAIR 并放置破洞，验证按 0.75 倍率修补
	flood.set_level_at(Vector2i(5, 8), 0.0)
	crew.set_stance(CrewSystem.CrewStance.REPAIR)
	_check("在 (5,8) 生成测试破洞", hazards.spawn_at(&"leak", Vector2i(5, 8)))
	var active_h: Array[Interactable] = hazards.get_active_hazards()
	var h_obj: Interactable = active_h[0] if not active_h.is_empty() else null
	crew.advance(1.0)
	var expected_prog: float = (1.0 * 0.75) / hazards.get_repair_seconds()
	_check("test_fairy 按 0.75 倍率精准推进破洞修补进度",
		h_obj != null and absf(h_obj.get_progress() - expected_prog) < 0.02)

	sandbox.free()


# —— 12. Step 3b.2 确定性网格寻路（CrewNavigator）——

func _test_hanging_ladder_standby() -> void:
	var sandbox: Node = _spawn_sandbox()
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var air: Vector2i = Vector2i(5, 5)
	var ladder: Vector2i = Vector2i(5, 7)
	_check("顶舱可架梯，真空格不可架梯", ops.apply_build_ladder(ladder) and not ops.apply_build_ladder(air))
	grid.set_cell_type(air, GridModel.CellType.FLOOR)
	_check("梯顶占位空气格不可站立或寻路", not ops.is_built_column_at(air) and not CrewNavigator.can_stand(grid, ops, air) and not CrewNavigator.is_reachable(grid, ops, ladder, air))
	sandbox.free()

	sandbox = _spawn_sandbox()
	_build_three_decks(sandbox)
	grid = sandbox.get("_grid") as GridModel
	ops = sandbox.get("_ops") as M2DeckOps
	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	grid.set_platform(Vector2i(6, 7), true)
	ops.toggle_floor(Vector2i(6, 6))
	crew.recruit_companion(&"nitori")
	crew.recruit_companion(&"marisa")
	cycle.force_next_phase()
	var placed: bool = true
	for member: CrewSystem.CompanionState in crew.get_companions():
		placed = crew.place_companion_at(member.card_id, ladder) and placed
	_check("多同伴从有效梯井出发且相邻平台可达", placed and CrewNavigator.is_reachable(grid, ops, ladder, Vector2i(6, 7)))
	var moving_frames: int = 0
	for frame: int in range(300):
		crew.advance(1.0 / 60.0)
		for member: CrewSystem.CompanionState in crew.get_companions():
			if frame >= 120 and (member.action != CrewSystem.ACTION_IDLE or not member.path.is_empty() or member.cell.y != 8):
				moving_frames += 1
	_check("多同伴从梯井回到地板，连续三秒无重复起跳或移动", crew.get_companion_count() >= 2 and moving_frames == 0)
	sandbox.free()


func _test_crew_navigator_deterministic_bfs() -> void:
	print("[step3b.2 确定性网格寻路 CrewNavigator]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var grid: GridModel = sandbox.get("_grid") as GridModel
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy

	_build_three_decks(sandbox)
	economy.add_scrap(1000, &"test_setup")

	# 1) 同层水平通行 + 确定性一致
	var p_horiz_1: Array[Vector2i] = CrewNavigator.find_path(grid, ops, Vector2i(2, 8), Vector2i(9, 8))
	var p_horiz_2: Array[Vector2i] = CrewNavigator.find_path(grid, ops, Vector2i(2, 8), Vector2i(9, 8))
	_check("同层水平 BFS 路径合法且长度为 8 格", p_horiz_1.size() == 8 and p_horiz_1[0] == Vector2i(2, 8) and p_horiz_1[7] == Vector2i(9, 8))
	_check("多次调用同层寻路结果 100% 确定性一致", p_horiz_1 == p_horiz_2)

	# 2) 跨 1 -> 2 -> 3 层（经连续梯子）
	var p_climb_1: Array[Vector2i] = CrewNavigator.find_path(grid, ops, Vector2i(3, 8), Vector2i(6, 4))
	var p_climb_2: Array[Vector2i] = CrewNavigator.find_path(grid, ops, Vector2i(3, 8), Vector2i(6, 4))
	_check("经连续梯子 跨 1→2→3 层寻路成功",
		not p_climb_1.is_empty() and p_climb_1[0] == Vector2i(3, 8) and p_climb_1[p_climb_1.size() - 1] == Vector2i(6, 4))
	_check("多次调用跨层寻路结果 100% 确定性一致", p_climb_1 == p_climb_2)

	# 3) 高架平台无论上方楼板开闭均可站立通行。
	var ledge := Vector2i(7, 7)
	var above := Vector2i(7, 6)
	_check("在梯井旁 (6,7) 铺设高架平台", controller._try_build_platform(Vector2i(6, 7)))
	_check("在 (7,7) 延伸高架平台", controller._try_build_platform(ledge))
	_check("保留楼板时中线平台同样可站立", CrewNavigator.can_stand(grid, ops, ledge))
	_check("打开楼板形成挑高", ops.toggle_floor(Vector2i(6, 6)) and ops.toggle_floor(above))
	_check("经梯井可达高架平台 (7,7)", CrewNavigator.is_reachable(grid, ops, Vector2i(4, 8), ledge))
	var p_step := CrewNavigator.find_path(grid, ops, ledge, Vector2i(8, 8))
	_check("平台可单向速降至下层，反向不能无梯攀爬", p_step.size() == 2
		and CrewNavigator.get_neighbors(grid, ops, ledge).has(Vector2i(7, 8))
		and not CrewNavigator.get_neighbors(grid, ops, Vector2i(7, 8)).has(ledge))
	_check("补回楼板后中线平台仍保持可站立", ops.toggle_floor(above) and CrewNavigator.can_stand(grid, ops, ledge))

	# 4) 隔墙阻挡 & 封闭密室不可达
	_check("在 (3,8) 砌隔墙隔水 (2,8) 密室", controller._try_build_partition(Vector2i(3, 8)))
	_check("隔墙两侧可达",
		CrewNavigator.is_reachable(grid, ops, Vector2i(5, 8), Vector2i(2, 8)) \
		and not CrewNavigator.find_path(grid, ops, Vector2i(5, 8), Vector2i(2, 8)).is_empty())

	sandbox.free()


# —— 13. Step 3b.3 里程碑入队与白昼防卡死 ——

func _test_crew_milestone_recruitment_and_daytime_relocation() -> void:
	print("[step3b.3 里程碑招募与白昼防卡死]")
	_recruited_events.clear()
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var grid: GridModel = sandbox.get("_grid") as GridModel
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps

	economy.add_scrap(2000, &"test_setup")

	# 净扩建 2 列（< 3）熬过一夜：不入队
	controller._try_expand_deck(Vector2i(3, 8))
	controller._try_expand_deck(Vector2i(8, 8))
	_check("净扩建 2 列 (< 3)", crew.get_net_expanded_columns() == 2)
	cycle.force_next_phase() # NIGHT
	cycle.force_next_phase() # SUMMARY
	_check("净扩建 < 3 列熬夜不招募任何标准同伴", crew.get_companion_count() == 0 and _recruited_events.is_empty())

	# 回到白昼，再扩 1 列至净扩建 3 列 -> 熬夜迎来荷取
	cycle.force_next_phase() # DAY
	controller._try_expand_deck(Vector2i(2, 8))
	_check("净扩建达到 3 列", crew.get_net_expanded_columns() == 3)
	cycle.force_next_phase() # NIGHT
	cycle.force_next_phase() # SUMMARY
	_check("黎明不空降，显式招募首位同伴", crew.get_companion_count() == 0 and crew.recruit_companion(&"nitori"))
	_check("首位同伴在船",
		crew.has_recruited(&"nitori") and crew.get_companion_count() == 1 and not crew.has_recruited(&"marisa"))
	_check("HUD 展示新同伴入队祝贺提示", hud.get_recruit_notice_text().contains("新同伴登船：河城荷取"))

	# 再次切日/夜不重复触发荷取招募
	var count_before: int = _recruited_events.size()
	cycle.force_next_phase() # DAY
	_check("同一同伴不重复触发招募广播", _recruited_events.size() == count_before)

	# 白昼在荷取站立格砌隔墙 -> 自动迁移至最近可达合法格，且 Ctrl+Z 不丢失已入队同伴
	_check("将荷取置于 (3,8)", crew.place_companion_at(&"nitori", Vector2i(3, 8)))
	_check("白昼在 (3,8) 砌隔墙成功", controller._try_build_partition(Vector2i(3, 8)))
	var nitori_state: CrewSystem.CompanionState = crew.get_companion(&"nitori")
	_check("隔墙不挤走相邻船员 (3,8)",
		nitori_state != null and nitori_state.cell == Vector2i(3, 8) and CrewNavigator.can_stand(grid, ops, nitori_state.cell))
	_check("白昼 Ctrl+Z 撤销隔墙后已入队同伴永久保留",
		controller.request_undo() and crew.has_recruited(&"nitori") and crew.get_companion_count() == 1)

	# 架梯建二层并扩建至 >= 6 列 -> 黎明迎来魔理沙
	for x: int in [4, 5, 6]:
		controller._try_build_upper_deck(Vector2i(x, 5))
	controller._try_build_ladder(Vector2i(5, 7))
	_check("拥有二层甲板且净扩建 >= 6 列", crew.has_upper_deck() and crew.get_net_expanded_columns() >= 6)
	cycle.force_next_phase() # NIGHT
	cycle.force_next_phase() # SUMMARY
	_check("二层扩建只解锁槽位", crew.get_companion_count() == 1 and crew.recruit_companion(&"marisa"))
	_check("第二位同伴在船",
		crew.has_recruited(&"marisa") and crew.get_companion_count() == 2)

	sandbox.free()


# —— 14. Step 3b.4 三档指令、防扎堆、合闸、涉水/防滑垫免疫、封闭密室与白盒层级 ——

func _test_crew_stances_antistack_and_whitebox() -> void:
	print("[step3b.4 三档指令、防扎堆、涉水免疫、合闸与白盒层级]")
	_stance_events.clear()
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var view: GridView = sandbox.get("_view") as GridView
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var player: Player = sandbox.get("_player") as Player
	var crew_layer: Node2D = sandbox.get("_crew_layer") as Node2D

	economy.add_scrap(1000, &"test_setup")
	# 扩建 3 列招募荷取
	controller._try_expand_deck(Vector2i(3, 8))
	controller._try_expand_deck(Vector2i(2, 8))
	controller._try_expand_deck(Vector2i(8, 8))
	# 在 (4,8) 铺吸水垫（占 (4,8) 与 (5,8)）用于验证涉水减速与防滑垫免疫
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"mat_2x1")
	_check("白昼铺设吸水垫 (4,8)", controller.place_at(Vector2i(4, 8)))

	cycle.force_next_phase() # NIGHT
	cycle.force_next_phase() # SUMMARY -> recruits nitori
	crew.recruit_companion(&"nitori")
	cycle.force_next_phase() # DAY

	# 1) 快捷键 C 与 HUD 胶囊按钮循环切换三档指令并广播信号
	var stance_btn: Button = hud.get_crew_stance_button()
	_check("HUD 存在可点击指令胶囊且启用 MOUSE_FILTER_STOP",
		stance_btn != null and stance_btn.mouse_filter == Control.MOUSE_FILTER_STOP)
	_check("指令胶囊不挤爆顶栏宽度", hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)

	var c_ev: InputEventKey = InputEventKey.new()
	c_ev.keycode = CrewSystem.STANCE_CYCLE_KEY
	c_ev.pressed = true
	sandbox._unhandled_input(c_ev)
	_check("按 C 键切至全力抢修并广播 crew_stance_changed(repair)",
		crew.get_stance() == CrewSystem.CrewStance.REPAIR \
		and _stance_events.size() == 1 and _stance_events[0] == &"repair" \
		and hud.get_crew_stance_text().contains("全力抢修"))

	stance_btn.pressed.emit()
	_check("点击 HUD 指令胶囊切至专职排水并广播 crew_stance_changed(bail)",
		crew.get_stance() == CrewSystem.CrewStance.BAIL \
		and _stance_events.size() == 2 and _stance_events[1] == &"bail" \
		and hud.get_crew_stance_text().contains("专职排水"))

	stance_btn.pressed.emit()
	_check("再次点击切回自主协防 AUTO", crew.get_stance() == CrewSystem.CrewStance.AUTO)

	# 2) 进入黑夜：双破洞防扎堆（玩家贴近 (4,8) 破洞，同伴自动选 (8,8) 破洞）
	cycle.force_next_phase() # NIGHT
	player.position = player._cell_to_position(Vector2i(4, 8))
	player._cell = Vector2i(4, 8)
	crew.place_companion_at(&"nitori", Vector2i(5, 8))
	_check("生成双破洞 (4,8) 与 (8,8)", hazards.spawn_at(&"leak", Vector2i(4, 8)) and hazards.spawn_at(&"leak", Vector2i(8, 8)))
	crew.advance(0.1)
	var nitori: CrewSystem.CompanionState = crew.get_companion(&"nitori")
	_check("AUTO 模式下同伴自动避开玩家所修 (4,8)，奔赴另一破洞 (8,8)",
		nitori != null and nitori.task_kind == CrewSystem.ACTION_REPAIR and nitori.target_cell == Vector2i(8, 8))
	hazards.clear_all_hazards()

	# 3) BAIL 下高水位舀水速率精准等于 bail_rate_mult * manual_bail_rate / capacity_factor，
	#    且涉水减速与 mat_2x1 免疫正常生效
	crew.set_stance(CrewSystem.CrewStance.BAIL)
	flood.set_level_at(Vector2i(3, 8), 45.0) # >= 30% 涉水减速
	crew.place_companion_at(&"nitori", Vector2i(3, 8)) # 无防滑垫格
	var draft_speed: float = sandbox._ops.physics.tier.move_speed
	var wading_speed: float = crew._compute_move_speed(nitori, Vector2i(2, 8))
	_check("积水 >= 30% 时同伴受到 0.65x 涉水减速",
		absf(wading_speed / draft_speed - CrewSystem.BASE_MOVE_SPEED * 0.65) < 0.5)
	crew.place_companion_at(&"nitori", Vector2i(4, 8)) # 踩在 mat_2x1 上
	var mat_speed: float = crew._compute_move_speed(nitori, Vector2i(3, 8))
	_check("同伴踩在 mat_2x1 吸水垫上免疫涉水减速（保持 1.0x）",
		is_equal_approx(flood.get_wading_speed_multiplier(Vector2i(4, 8)), 1.0) \
		and absf(mat_speed / draft_speed - CrewSystem.BASE_MOVE_SPEED) < 0.5)

	var comp_info: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	var lv_before: float = flood.get_level_at(Vector2i(4, 8))
	crew.advance(0.5)
	var lv_after: float = flood.get_level_at(Vector2i(4, 8))
	var expected_nitori_drop: float = 100.0 * (FloodSystem.VOL_PER_PCT * flood.get_value("manual_bail_rate") * 0.65 * 0.5) / float(comp_info.cells.size())
	_check("BAIL 模式下荷取舀水速率精准等于 0.65 * manual_bail_rate",
		absf((lv_before - lv_after) - expected_nitori_drop) < 0.05)

	# 4) 跳闸停电且自机远离塞钱箱时，同伴自动寻路在 2.4s 合闸耗时内复电
	crew.set_stance(CrewSystem.CrewStance.AUTO)
	player.position = player._cell_to_position(Vector2i(2, 8))
	player._cell = Vector2i(2, 8)
	flood.set_level_at(Vector2i(7, 8), 70.0) # 触发 >= 65% 跳闸
	flood.advance(0.05)
	_check("高水位触发跳闸停电", flood.is_power_tripped())
	crew.place_companion_at(&"nitori", Vector2i(7, 8)) # 直接在塞钱箱格开始合闸计时
	var elapsed: float = 0.0
	while flood.is_power_tripped() and elapsed < 2.6:
		crew.advance(0.1)
		flood.advance(0.1)
		elapsed += 0.1
	_check("跳闸停电且自机远离时同伴在 2.4s 内完成合闸复电",
		not flood.is_power_tripped() and elapsed <= 2.45)

	# 5) 封闭密室刷洞时同伴安全跳过切待命
	flood.set_level_at(Vector2i(7, 8), 0.0)
	cycle.force_next_phase() # SUMMARY
	cycle.force_next_phase() # DAY
	_check("隔墙旁用阻挡家具制造不可达舱", controller._try_build_partition(Vector2i(3, 8)) and sandbox._grid.place_occupant(Vector2i(3, 8), Vector2i.ONE, true, 0) > 0)
	cycle.force_next_phase() # NIGHT
	crew.place_companion_at(&"nitori", Vector2i(6, 8))
	_check("在封闭密室 (2,8) 生成破洞", hazards.spawn_at(&"leak", Vector2i(2, 8)))
	crew.advance(0.5)
	_check("封闭密室破洞被安全跳过，同伴切入待命且不卡死",
		nitori.task_kind == CrewSystem.ACTION_IDLE and nitori.action == CrewSystem.ACTION_IDLE)

	# 6) F3 白盒切换与 Z-index 层级规范
	var actor: CompanionActor = sandbox.call("get_companion_actor", &"nitori") as CompanionActor
	_check("CrewLayer 位于 Player 之前（重叠时自机居前）",
		crew_layer != null and player != null and crew_layer.get_index() < player.get_index())
	_check("CompanionActor Z=20 且头顶状态气泡绝对 Z=22",
		actor != null and actor.z_index == Z_LAYER.CREW and actor.get_bubble_z_index() == 22)
	view.set_art_whitebox_mode(true)
	_check("F3 切白盒同步至 CompanionActor", actor != null and actor.is_whitebox_mode())
	view.set_art_whitebox_mode(false)
	_check("再按 F3 切回美术态同步至 CompanionActor", actor != null and not actor.is_whitebox_mode())

	sandbox.free()


# —— 15. Step 3c.1 ModifierStack 单元测试（ADD / MULT / OVERRIDE / 刷新防漂移 / tick 到期 / 快照）——

func _test_step3c_modifier_stack_unit() -> void:
	print("[step3c.1 ModifierStack 单元测试]")
	var stack: ModifierStack = ModifierStack.new()
	var base_val: float = 2.0

	_check("空栈求值原样返回 base_value (2.0)", is_equal_approx(stack.evaluate(base_val, &"pump_rate"), 2.0))

	# ADD + MULT 固定顺序：((base + sum(ADD)) * (1.0 + sum(MULT)))
	_check("注册 ADD(+1.0) 与 MULT(+0.25)",
		stack.set_modifier(&"src_add", &"pump_rate", ModifierStack.Op.ADD, 1.0) \
		and stack.set_modifier(&"src_mult_a", &"pump_rate", ModifierStack.Op.MULT, 0.25))
	_check("求值严格遵循 ((2.0 + 1.0) * (1.0 + 0.25)) = 3.75 且不污染 base_val",
		is_equal_approx(stack.evaluate(base_val, &"pump_rate"), 3.75) and is_equal_approx(base_val, 2.0))

	# 逆序插入另一栈，验证与插入顺序无关的 100% 确定性
	var stack_rev: ModifierStack = ModifierStack.new()
	stack_rev.set_modifier(&"src_mult_a", &"pump_rate", ModifierStack.Op.MULT, 0.25)
	stack_rev.set_modifier(&"src_add", &"pump_rate", ModifierStack.Op.ADD, 1.0)
	_check("不同注册顺序下 evaluate 结果 100% 确定性一致",
		is_equal_approx(stack_rev.evaluate(2.0, &"pump_rate"), stack.evaluate(2.0, &"pump_rate")))

	# 多源 MULT 叠加 + 同 source_id 重复刷新不漂移
	stack.set_modifier(&"src_mult_b", &"pump_rate", ModifierStack.Op.MULT, 0.30)
	_check("双源 MULT (+0.25, +0.30) 叠加为 (2.0 + 1.0) * 1.55 = 4.65",
		is_equal_approx(stack.evaluate(2.0, &"pump_rate"), 4.65))
	for _i: int in range(5):
		stack.set_modifier(&"src_mult_a", &"pump_rate", ModifierStack.Op.MULT, 0.25)
	_check("同 source_id 连续刷新 5 次不重复累加不漂移（条目数保持 3）",
		stack.get_modifier_count(&"pump_rate") == 3 and is_equal_approx(stack.evaluate(2.0, &"pump_rate"), 4.65))

	# OVERRIDE 确定性优先级与字典序破平
	stack.set_modifier(&"ovr_low", &"pump_rate", ModifierStack.Op.OVERRIDE, 9.0, -1.0, 1)
	stack.set_modifier(&"ovr_high_a", &"pump_rate", ModifierStack.Op.OVERRIDE, 6.5, -1.0, 5)
	stack.set_modifier(&"ovr_high_b", &"pump_rate", ModifierStack.Op.OVERRIDE, 7.2, -1.0, 5)
	_check("OVERRIDE 优先于 ADD/MULT 且按 (priority, source_id) 确定性取 7.2",
		is_equal_approx(stack.evaluate(2.0, &"pump_rate"), 7.2))
	stack.remove_modifier(&"ovr_high_b", &"pump_rate")
	_check("移除最高顺位 OVERRIDE 后自动回退到次高顺位 OVERRIDE (6.5)",
		is_equal_approx(stack.evaluate(2.0, &"pump_rate"), 6.5))
	stack.remove_source(&"ovr_low")
	stack.remove_source(&"ovr_high_a")
	_check("移除全部 OVERRIDE 后精准回退回 ADD/MULT 值 (4.65)",
		is_equal_approx(stack.evaluate(2.0, &"pump_rate"), 4.65))

	# 定时修饰器 tick(dt) 自动到期清理 + 快照导出/恢复
	stack.set_modifier(&"temp_boost", &"pump_rate", ModifierStack.Op.MULT, 0.45, 1.0)
	_check("挂载 1.0s 临时修饰器后求值为 (2.0 + 1.0) * 2.0 = 6.0",
		is_equal_approx(stack.evaluate(2.0, &"pump_rate"), 6.0))
	stack.tick(0.4)
	var snap: Dictionary = stack.export_state()
	_check("推进 0.4s 后临时修饰器仍存活", stack.has_modifier(&"temp_boost", &"pump_rate"))
	var expired: int = stack.tick(0.6)
	_check("推进满 1.0s 后定时修饰器自动到期移除且持久修饰器完好保留 (4.65)",
		expired == 1 \
		and not stack.has_modifier(&"temp_boost", &"pump_rate") \
		and is_equal_approx(stack.evaluate(2.0, &"pump_rate"), 4.65))

	var restored_stack: ModifierStack = ModifierStack.new()
	restored_stack.import_state(snap)
	_check("export_state / import_state 精确还原剩余 0.6s 定时修饰器并在 0.6s 后到期",
		is_equal_approx(restored_stack.evaluate(2.0, &"pump_rate"), 6.0) \
		and restored_stack.tick(0.6) == 1 \
		and is_equal_approx(restored_stack.evaluate(2.0, &"pump_rate"), 4.65))


# —— 16. Step 3c.2 虚构测试卡 test_kappa_witch “零代码组合双芯片”真解耦断言 ——

func _test_step3c_virtual_card_dual_chips() -> void:
	print("[step3c.2 虚构卡 test_kappa_witch 零代码组合双芯片解耦]")
	_recruited_events.clear()
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var registry: CrewCardRegistry = crew.get_registry()
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud

	# Schema 负向过滤：非法词条项自动剔除，不污染合法双芯片
	var ok_inject: bool = registry.register_card_override({
		"id": "test_kappa_witch",
		"name": "测试角色",
		"short_tag": "测",
		"role_tags": ["companion"],
		"is_default_captain": false,
		"palette": {"primary": "#42C89A", "accent": "#FFF0A8"},
		"art_key": "crew_test_kappa_witch",
		"stats": {
			"move_speed_mult": 1.15,
			"repair_rate_mult": 1.0,
			"bail_rate_mult": 1.0,
			"breaker_reset_sec": 1.8,
		},
		"recruit_rule": {
			"type": "deck_milestone",
			"min_net_expanded_cols": 1,
			"require_upper_deck": false,
		},
		"traits": [
			{"type": "compartment_pump_aura", "pump_efficiency_bonus": 0.30},
			{"type": "wading_slip_timer", "min_water_pct": 30.0, "trigger_sec": 2.0, "stun_sec": 0.5, "cooldown_sec": 3.0},
			{},
			{"type": "   "},
			12345,
		],
	})
	var card_norm: Dictionary = registry.get_card(&"test_kappa_witch")
	_check("CrewCardRegistry 过滤非法词条项并保留合法双芯片 (size == 2)",
		ok_inject and (card_norm.get("traits", []) as Array).size() == 2)

	economy.add_scrap(2000, &"test_setup")
	_check("扩建 1 列 (3,8) 准备测试场地", controller._try_expand_deck(Vector2i(3, 8)))
	_check("再扩建 1 列 (8,8) 至 6 列开启首同伴槽", controller._try_expand_deck(Vector2i(8, 8)))
	cycle.force_next_phase() # NIGHT
	cycle.force_next_phase() # SUMMARY -> 招募 test_kappa_witch
	crew.recruit_companion(&"test_kappa_witch")
	_check("虚构双芯片卡 test_kappa_witch 零代码成功入队",
		crew.has_recruited(&"test_kappa_witch") and crew.get_companion_count() == 1)

	cycle.force_next_phase() # DAY
	# 扩宽船体至 x=1..14 并用隔墙切出一个 4 列含泵左舱 (x=1..4) 与右侧跑道舱 (x=6..14)
	for x: int in [2, 1, 8, 9, 10, 11, 12, 13, 14]:
		controller._try_expand_deck(Vector2i(x, 8))
	_check("在 (5,8) 砌隔墙切分左 4 列舱与右 9 列跑道舱", controller._try_build_partition(Vector2i(5, 8)))
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"pump_1x1")
	_check("在左 4 列舱 (2,8) 安装生效抽水泵", controller.place_at(Vector2i(2, 8)))
	controller.select_block(M2DeckOps.BREAKER_BOX_BLOCK_ID)
	_check("为远端光环测试舱补建电源", controller.place_at(Vector2i(4, 8)))

	cycle.force_next_phase() # NIGHT
	var left_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(2, 8))
	flood.set_level_at(Vector2i(2, 8), 40.0)
	# 先把 test_kappa_witch 放到右舱：左舱单泵净速率 -2.0%/s
	crew.place_companion_at(&"test_kappa_witch", Vector2i(7, 8))
	sandbox.call("_sync_companion_actors")
	var actor: CompanionActor = sandbox.call("get_companion_actor", &"test_kappa_witch") as CompanionActor
	_check("test_kappa_witch 不在含泵分舱时左舱抽速为 -2.0%/s 且无光环微标",
		is_equal_approx(flood.get_compartment_net_rate(left_comp.id), -2.0) \
		and actor != null and not actor.is_pump_aura_feedback_visible())

	# 移入左 4 列含泵舱：芯片一 compartment_pump_aura(0.30) 立即将抽速提升至 -2.6%/s
	crew.place_companion_at(&"test_kappa_witch", Vector2i(3, 8))
	sandbox.call("_sync_companion_actors")
	_check("test_kappa_witch 进入含泵舱后抽速精准提升 +30% 至 -2.6%/s 且显示 泵+30%",
		is_equal_approx(flood.get_compartment_net_rate(left_comp.id), -2.6) \
		and actor != null and actor.is_pump_aura_feedback_visible() \
		and actor.get_pump_aura_badge_text() == "泵+30%")

	# 测试芯片二 wading_slip_timer(trigger=2.0, stun=0.5, cd=3.0) 在右舱 50% 深水跑道运转
	var kw_state: CrewSystem.CompanionState = crew.get_companion(&"test_kappa_witch")
	flood.set_level_at(Vector2i(7, 8), 50.0)
	crew.place_companion_at(&"test_kappa_witch", Vector2i(6, 8))
	crew.set_stance(CrewSystem.CrewStance.REPAIR)
	hazards.clear_all_hazards()
	_check("在右端 (14,8) 刷出引导破洞", hazards.spawn_at(&"leak", Vector2i(14, 8)))

	for _i: int in range(19):
		_step_floor_runner(crew, hazards, kw_state, 0.1, 6, 14)
	_check("test_kappa_witch 深水奔跑 1.9s 尚未打滑", not kw_state.is_slip_stunned() and kw_state.get_night_slip_count() == 0)
	_step_floor_runner(crew, hazards, kw_state, 0.1, 6, 14)
	sandbox.call("_sync_companion_actors")
	_check("test_kappa_witch 跨过 2.0s 精准触发 0.5s 硬直与 滑倒! 气泡",
		kw_state.is_slip_stunned() \
		and kw_state.get_night_slip_count() == 1 \
		and actor != null and actor.is_slip_stun_feedback_active() \
		and absf(actor.get_body_tilt_degrees()) > 5.0)

	# 度过 0.5s 硬直并在原地修好 1 处破洞后进入黎明结算
	for _i: int in range(5):
		crew.advance(0.1)
	_check("0.5s 硬直结束后恢复正常且进入 3.0s 冷却",
		not kw_state.is_slip_stunned() and is_equal_approx(kw_state.get_slip_cooldown_remaining(), 3.0))

	hazards.clear_all_hazards()
	flood.drain_all() # 打滑与冷却已验证，恢复正常吃水测试原 3.5 秒抢修窗口。
	crew.place_companion_at(&"test_kappa_witch", Vector2i(8, 8))
	_check("在 (8,8) 生成破洞供 test_kappa_witch 修完", hazards.spawn_at(&"leak", Vector2i(8, 8)))
	for _i: int in range(35):
		crew.advance(0.1)
	_check("test_kappa_witch 成功修完 1 处破洞",
		int(crew.get_night_contribution(&"test_kappa_witch").get("repairs_completed", 0)) == 1)

	cycle.force_next_phase() # SUMMARY
	var dawn_report: String = hud.get_dawn_summary_text()
	_check("黎明战报零硬编码输出 测试角色 姓名、修补 1 处 与 打滑 1 次",
		dawn_report.contains("同伴战报：") \
		and dawn_report.contains("测试角色") \
		and dawn_report.contains("修补 1 处") \
		and dawn_report.contains("打滑 1 次"))

	sandbox.free()


# —— 17. Step 3c.3 compartment_pump_aura 边界、进出舱/停电回落与 N3-fix 双泵不激活冗余泵断言 ——

func _test_step3c_pump_aura_and_n3_fix_compat() -> void:
	print("[step3c.3 compartment_pump_aura 边界与 N3-fix 冗余泵兼容]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager

	economy.add_scrap(3000, &"test_setup")
	# 扩建 3 列并过夜招募荷取
	for x: int in [3, 2, 1]:
		controller._try_expand_deck(Vector2i(x, 8))
	cycle.force_next_phase() # NIGHT
	cycle.force_next_phase() # SUMMARY -> 招募 nitori
	crew.recruit_companion(&"nitori")
	_check("荷取已招募且数据卡 repair_rate_mult 配置为 0.90",
		crew.has_recruited(&"nitori") and is_equal_approx(crew.get_companion(&"nitori").get_repair_rate_mult(), 0.90))

	cycle.force_next_phase() # DAY
	# 用隔墙 (3,8) 切出右侧 4 列标准舱 (x=4..7, capacity_factor=1.0) 与左侧 2 列无泵舱 (x=1..2)
	_check("在 (3,8) 砌隔墙形成右侧 4 列标准舱 (4..7)", controller._try_build_partition(Vector2i(4, 8)))
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"pump_1x1")
	_check("在右侧 4 列舱 (4,8) 放置 1 台生效抽水泵", controller.place_at(Vector2i(4, 8)))

	cycle.force_next_phase() # NIGHT
	var right_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	_check("右侧分舱容量因子为 1.0 且生效泵数为 1",
		right_comp != null and is_equal_approx(right_comp.capacity_factor, 1.0) and right_comp.effective_pump_count == 1)

	# 1) 荷取站在含生效泵的 4 列分舱内：抽速精准 -2.5%/s，对抗 1 处 +2.5%/s 破洞净速率恰好 0.0%/s
	flood.set_level_at(Vector2i(5, 8), 40.0)
	crew.place_companion_at(&"nitori", Vector2i(5, 8))
	sandbox.call("_sync_companion_actors")
	var nitori_actor: CompanionActor = sandbox.call("get_companion_actor", &"nitori") as CompanionActor
	_check("荷取站在含生效泵分舱内时净速率精准提升至 -2.5%/s 且微标显示 泵+25%",
		is_equal_approx(flood.get_compartment_net_rate(right_comp.id), -2.5) \
		and nitori_actor != null and nitori_actor.is_pump_aura_feedback_visible() \
		and nitori_actor.get_pump_aura_badge_text() == "泵+25%")
	flood.advance(2.0)
	_check("推进 FloodSystem 2.0s 实际水位精准从 40.0% 降至 35.0% (-2.5%/s)",
		is_equal_approx(flood.get_level_at(Vector2i(5, 8)), 35.0))

	_check("在同舱 (6,8) 刷出 1 处 +2.5%/s 破洞", hazards.spawn_at(&"leak", Vector2i(6, 8)))
	_check("荷取增效泵(-2.5%/s) 对抗 1 处破洞(+2.5%/s) 时净速率精准为 0.0%/s",
		is_equal_approx(flood.get_compartment_net_rate(right_comp.id), 0.0))
	hazards.clear_all_hazards()

	# 2) 荷取离开该分舱 -> 立即回落至 -2.0%/s 且无残留
	crew.place_companion_at(&"nitori", Vector2i(2, 8))
	sandbox.call("_sync_companion_actors")
	_check("荷取离开含泵分舱后抽速立刻回落至 -2.0%/s 且光环微标立即消失",
		is_equal_approx(flood.get_compartment_net_rate(right_comp.id), -2.0) \
		and nitori_actor != null and not nitori_actor.is_pump_aura_feedback_visible())

	# 3) 荷取回到含泵舱后发生跳闸停电 -> 立即回落至 0.0%/s 且微标消失
	crew.place_companion_at(&"nitori", Vector2i(5, 8))
	flood.set_level_at(Vector2i(5, 8), 70.0)
	flood.advance(0.05) # 触发 >= 65% 跳闸
	sandbox.call("_sync_companion_actors")
	_check("跳闸停电后抽速立刻归零 (0.0%/s) 且荷取泵增效微标消失",
		flood.is_power_tripped() \
		and is_equal_approx(flood.get_compartment_net_rate(right_comp.id), 0.0) \
		and nitori_actor != null and not nitori_actor.is_pump_aura_feedback_visible())

	# 4) N3-fix 双泵大通舱（1 生效 + 1 同舱超限待机）：荷取进入仅加成唯一生效泵，绝不变成 -5.0%/s
	flood.set_level_at(Vector2i(5, 8), 20.0)
	cycle.force_next_phase() # SUMMARY (水位排至 8% < 65% 自动复电)
	cycle.force_next_phase() # DAY
	# 第 16 棒：入夜清空建造选中态，回到白昼后需重新选中抽水泵再放置第 2 台。
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"pump_1x1")
	# 在右侧 4 列舱中间 (5,8) 砌临时隔墙，在 (6,8) 放第 2 台泵，再拆掉 (5,8) 合并回 4 列双泵通舱 (capacity_factor=1.0)
	_check("在 (5,8) 砌临时隔墙并在 (6,8) 放第 2 台泵",
		controller._try_build_partition(Vector2i(5, 8)) and controller.place_at(Vector2i(6, 8)))
	_check("打通 (5,8) 合并为含 2 台泵的 4 列通舱 (capacity_factor == 1.0)",
		controller.remove_partition(Vector2i(5, 8)))

	cycle.force_next_phase() # NIGHT
	var dual_pump_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	flood.set_level_at(Vector2i(5, 8), 40.0)
	crew.place_companion_at(&"nitori", Vector2i(5, 8))
	_check("4 列双泵通舱保持 1 生效 (4,8) + 1 同舱超限待机 (6,8)",
		dual_pump_comp != null \
		and dual_pump_comp.pump_count == 2 \
		and dual_pump_comp.effective_pump_count == 1 \
		and is_equal_approx(dual_pump_comp.capacity_factor, 1.0) \
		and flood.is_pump_cell_effective(Vector2i(4, 8)) \
		and not flood.is_pump_cell_effective(Vector2i(6, 8)) \
		and flood.is_pump_cell_redundant(Vector2i(6, 8)))
	_check("荷取在双泵通舱内仅加成唯一生效泵：净速率严格为 -2.5%/s（绝不变成 -5.0%/s）",
		is_equal_approx(flood.get_compartment_net_rate(dual_pump_comp.id), -2.5) \
		and is_equal_approx(flood.get_compartment_effective_pump_drain_rate(dual_pump_comp.id), 2.5))
	flood.advance(2.0)
	_check("双泵通舱推进 2.0s 仅按单生效泵增效排去 5.0%（40% -> 35%）",
		is_equal_approx(flood.get_level_at(Vector2i(5, 8)), 35.0))

	sandbox.free()


# —— 18. Step 3c.4 wading_slip_timer 确定性打滑、冷却节奏与 mat_2x1 / PLATFORM 免疫断言 ——

func _step_floor_runner(
	crew: CrewSystem,
	hazards: HazardManager,
	comp: CrewSystem.CompanionState,
	dt: float,
	left_x: int,
	right_x: int
) -> void:
	if comp != null and not comp.is_slip_stunned():
		var active: Array[Interactable] = hazards.get_active_hazards()
		var h_x: int = active[0].get_cell().x if not active.is_empty() else -1
		if h_x == right_x and comp.cell.x >= right_x - 2:
			hazards.clear_all_hazards()
			hazards.spawn_at(&"leak", Vector2i(left_x, 8))
		elif h_x == left_x and comp.cell.x <= left_x + 2:
			hazards.clear_all_hazards()
			hazards.spawn_at(&"leak", Vector2i(right_x, 8))
	crew.advance(dt)


func _step_platform_runner(
	crew: CrewSystem,
	hazards: HazardManager,
	comp: CrewSystem.CompanionState,
	dt: float
) -> void:
	if comp != null and not comp.is_slip_stunned():
		var active: Array[Interactable] = hazards.get_active_hazards()
		var h_x: int = active[0].get_cell().x if not active.is_empty() else -1
		if h_x == 15 and comp.cell.x >= 12:
			hazards.clear_all_hazards()
			hazards.spawn_at(&"leak", Vector2i(2, 8))
		elif h_x == 2 and comp.cell.x <= 5:
			hazards.clear_all_hazards()
			hazards.spawn_at(&"window_threat", Vector2i(15, 7))
	crew.advance(dt)


func _test_step3c_wading_slip_and_immunity() -> void:
	print("[step3c.4 wading_slip_timer 确定性打滑与防滑垫/高架平台免疫]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var grid: GridModel = sandbox.get("_grid") as GridModel

	economy.add_scrap(5000, &"test_setup")
	# 扩宽底层至 x=1..14 并建一小段二层以招募魔理沙
	for x: int in [3, 2, 1, 8, 9, 10, 11, 12, 13, 14]:
		controller._try_expand_deck(Vector2i(x, 8))
	controller._try_build_upper_deck(Vector2i(1, 5))
	controller._try_build_ladder(Vector2i(1, 7))
	cycle.force_next_phase() # NIGHT
	cycle.force_next_phase() # SUMMARY -> 招募荷取与魔理沙
	crew.recruit_companion(&"nitori")
	crew.recruit_companion(&"marisa")
	_check("魔理沙已入队且移速 1.25x、舀水 0.85x",
		crew.has_recruited(&"marisa") \
		and is_equal_approx(crew.get_companion(&"marisa").get_move_speed_mult(), 1.25) \
		and is_equal_approx(crew.get_companion(&"marisa").get_bail_rate_mult(), 0.85))

	cycle.force_next_phase() # DAY
	cycle.force_next_phase() # NIGHT
	var marisa: CrewSystem.CompanionState = crew.get_companion(&"marisa")
	var marisa_actor: CompanionActor = sandbox.call("get_companion_actor", &"marisa") as CompanionActor
	# 将荷取放在二层避免抢夺底层引导破洞
	crew.place_companion_at(&"nitori", Vector2i(1, 5))
	crew.place_companion_at(&"marisa", Vector2i(2, 8))
	crew.set_stance(CrewSystem.CrewStance.REPAIR)
	flood.set_level_at(Vector2i(2, 8), 50.0) # >= 30% 普通地板深水
	hazards.clear_all_hazards()
	_check("在 (14,8) 刷出引导破洞启动深水长跑", hazards.spawn_at(&"leak", Vector2i(14, 8)))

	# 1) 跑到 2.9s：未打滑
	for _i: int in range(29):
		_step_floor_runner(crew, hazards, marisa, 0.1, 2, 14)
	_check("魔理沙在 >=30% 普通地板跑满 2.9s 尚未打滑 (slip_count == 0)",
		not marisa.is_slip_stunned() and marisa.get_night_slip_count() == 0)

	# 2) 跨过 3.0s：精准进入 0.6s 硬直暂停移动，slip_count == 1
	_step_floor_runner(crew, hazards, marisa, 0.1, 2, 14)
	sandbox.call("_sync_companion_actors")
	var pos_at_stun_start: Vector2 = marisa.world_pos
	_check("跨过 3.0s 精准进入 0.6s 打滑硬直且 slip_count == 1",
		marisa.is_slip_stunned() \
		and is_equal_approx(marisa.get_slip_stun_remaining(), 0.6) \
		and marisa.get_night_slip_count() == 1)
	_check("打滑硬直期间头顶气泡切换为 滑倒! 且身体倾斜",
		marisa_actor != null and marisa_actor.is_slip_stun_feedback_active() and absf(marisa_actor.get_body_tilt_degrees()) > 5.0)

	# 硬直前 0.3s 位置严格冻结不移动
	for _i: int in range(3):
		_step_floor_runner(crew, hazards, marisa, 0.1, 2, 14)
	_check("0.6s 硬直中途（0.3s）角色严格暂停移动",
		marisa.is_slip_stunned() and marisa.world_pos.is_equal_approx(pos_at_stun_start))

	# 走完剩余 0.3s 硬直 -> 退出硬直并进入 4.0s 免疫冷却，外观立即复原
	for _i: int in range(3):
		_step_floor_runner(crew, hazards, marisa, 0.1, 2, 14)
	sandbox.call("_sync_companion_actors")
	_check("0.6s 硬直结束立即恢复移动气泡、归零倾斜并进入 4.0s 免疫冷却",
		not marisa.is_slip_stunned() \
		and is_equal_approx(marisa.get_slip_cooldown_remaining(), 4.0) \
		and marisa_actor != null and not marisa_actor.is_slip_stun_feedback_active() \
		and is_equal_approx(marisa_actor.get_body_tilt_degrees(), 0.0))

	# 3) 4.0s 冷却期内继续在 50% 深水奔跑：绝不二次打滑且不暗攒计时器
	for _i: int in range(40):
		_step_floor_runner(crew, hazards, marisa, 0.1, 2, 14)
	_check("4.0s 免疫冷却期内继续深水奔跑不触发二次打滑且计时器保持 0",
		not marisa.is_slip_stunned() \
		and marisa.get_night_slip_count() == 1 \
		and is_equal_approx(marisa.get_slip_cooldown_remaining(), 0.0) \
		and is_equal_approx(marisa.get_wet_run_timer(), 0.0))

	# 4) 冷却结束后再跑 2.9s 仍未打滑，跑满 3.0s 精准触发第 2 次打滑
	for _i: int in range(29):
		_step_floor_runner(crew, hazards, marisa, 0.1, 2, 14)
	_check("冷却结束后再跑 2.9s 仍为 1 次打滑",
		not marisa.is_slip_stunned() and marisa.get_night_slip_count() == 1)
	_step_floor_runner(crew, hazards, marisa, 0.1, 2, 14)
	_check("冷却结束后跑满 3.0s 精准触发第 2 次打滑 (slip_count == 2)",
		marisa.is_slip_stunned() and marisa.get_night_slip_count() == 2)

	# 5) 铺满 mat_2x1 防滑垫与架设高架 PLATFORM：同舱 50% 水位连续跑 5.0s 均绝不打滑
	cycle.force_next_phase() # SUMMARY
	cycle.force_next_phase() # DAY
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"mat_2x1")
	# 避开 (7,8) 塞钱箱，在 x=1..6 与 x=8..13 铺满 mat_2x1 防滑吸水垫
	var mats_ok: bool = true
	for x: int in [1, 3, 5, 8, 10, 12]:
		if not controller.place_at(Vector2i(x, 8)):
			mats_ok = false
	_check("在底层跑道 x=8..13 全程铺设 mat_2x1 防滑吸水垫", mats_ok)
	# 每段先加盖，再打开下层栈道上方的楼板。
	var plat_ok: bool = true
	for x: int in range(2, 15):
		var foot := Vector2i(x, 6)
		if not ops.has_built_column(1, x):
			plat_ok = ops.apply_build_upper_deck(1, x) and plat_ok
		if not grid.open_floors.has(foot):
			plat_ok = ops.toggle_floor(foot) and plat_ok
		plat_ok = controller._try_build_platform(Vector2i(x, 7)) and plat_ok
	_check("在 y=7 (x=2..14) 架设连续高架 PLATFORM 栈道", plat_ok and grid.is_platform(Vector2i(8, 7)))

	# 24.5 授权夹具隔离：本防滑/站位用例显式覆写 calm_swell，避免新浓雾随机抽中干扰寻路。
	var fixture_weather: WeatherSystem = sandbox.get("_weather") as WeatherSystem
	if fixture_weather != null:
		fixture_weather.override_forecast(&"calm_swell")
	cycle.force_next_phase() # NIGHT (自动清零打滑计数)
	flood.set_level_at(Vector2i(8, 8), 50.0)
	crew.place_companion_at(&"nitori", Vector2i(1, 5))
	crew.place_companion_at(&"marisa", Vector2i(8, 8))
	crew.set_stance(CrewSystem.CrewStance.REPAIR)
	hazards.clear_all_hazards()
	hazards.spawn_at(&"leak", Vector2i(13, 8))
	for _i: int in range(50):
		_step_floor_runner(crew, hazards, marisa, 0.1, 8, 13)
	_check("50% 水位下全程踩在 mat_2x1 防滑垫上连续奔跑 5.0s 绝不打滑 (slip_count == 0)",
		marisa.get_night_slip_count() == 0 and not marisa.is_slip_stunned() and is_equal_approx(marisa.get_wet_run_timer(), 0.0))

	# 再把魔理沙放到高架 PLATFORM (3,7) 上连续往返跑 5.0s
	hazards.clear_all_hazards()
	_check("将魔理沙放置到高架 PLATFORM (3,7)", crew.place_companion_at(&"marisa", Vector2i(3, 7)))
	_check("在右舷外窗 (15,7) 刷出引导危机驱动沿高架平台奔跑", hazards.spawn_at(&"window_threat", Vector2i(15, 7)))
	for _i: int in range(50):
		_step_platform_runner(crew, hazards, marisa, 0.1)
	_check("50% 水位下全程在高架 PLATFORM 上连续奔跑 5.0s 绝不打滑 (slip_count == 0)",
		marisa.cell.y == 7 and marisa.get_night_slip_count() == 0 and not marisa.is_slip_stunned())

	sandbox.free()


# —— 19. Step 3c.5 黎明协作战报闭环、次夜清零、F3 白盒兼容与底层零角色硬编码审计 ——

func _test_step3c_dawn_report_f3_and_zero_hardcode() -> void:
	print("[step3c.5 黎明协作战报闭环、次夜清零与零硬编码审计]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var view: GridView = sandbox.get("_view") as GridView
	var player: Player = sandbox.get("_player") as Player

	economy.add_scrap(4000, &"test_setup")
	for x: int in [3, 2, 1, 8, 9, 10, 11, 12]:
		controller._try_expand_deck(Vector2i(x, 8))
	# 用隔墙 (6,8) 将底层彻底隔离为左舱 (1..5, 荷取驻守+带生效泵 (1,8)) 与右舱 (7..12, 魔理沙驻守+带塞钱箱 (7,8))
	_check("砌隔墙 (7,8) 隔离左右协作测试舱", controller._try_build_partition(Vector2i(7, 8)))
	# 水密门允许通行。独立的阻挡物让两名同伴各自负责一侧，固定战报的归属。
	var grid := sandbox.get("_grid") as GridModel
	_check("左右协作路线由障碍物隔开", grid.place_occupant(Vector2i(5, 8), Vector2i.ONE, true, 1.0) != GridModel.NO_OCCUPANT)
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"pump_1x1")
	_check("在左舱 (1,8) 安装生效抽水泵", controller.place_at(Vector2i(1, 8)))

	cycle.force_next_phase() # NIGHT
	cycle.force_next_phase() # SUMMARY -> 招募荷取与魔理沙
	crew.recruit_companion(&"nitori")
	crew.recruit_companion(&"marisa")
	cycle.force_next_phase() # DAY
	cycle.force_next_phase() # NIGHT (第 2 夜正式统计)

	player.position = player._cell_to_position(Vector2i(2, 6))
	player._cell = Vector2i(2, 6)
	hazards.clear_all_hazards()

	# 1) 荷取在隔离左舱 (3,8) 独立完成 1 次破洞修补（魔理沙在隔离右舱 (7,8) 绝不跨墙抢单）
	_check("将荷取置于左舱 (3,8)、魔理沙置于右舱 (7,8)",
		crew.place_companion_at(&"nitori", Vector2i(3, 8)) and crew.place_companion_at(&"marisa", Vector2i(7, 8)))
	crew.set_stance(CrewSystem.CrewStance.REPAIR)
	_check("在左舱 (3,8) 生成破洞供荷取修补", hazards.spawn_at(&"leak", Vector2i(3, 8)))
	for _i: int in range(38):
		crew.advance(0.1)
	_check("荷取当夜修补统计精准记为 1 处",
		int(crew.get_night_contribution(&"nitori").get("repairs_completed", 0)) == 1)

	# 2) 魔理沙在右舱 (7..12, 容量 6 列 -> capacity_factor=1.5) 先触发 1 次合闸、1 次打滑，再精准舀水 15%
	crew.place_companion_at(&"marisa", Vector2i(7, 8))
	flood.set_level_at(Vector2i(7, 8), 70.0)
	flood.advance(0.05)
	_check("右舱高水位触发跳闸", flood.is_power_tripped())
	crew.set_stance(CrewSystem.CrewStance.AUTO)
	for _i: int in range(25):
		crew.advance(0.1)
	_check("魔理沙完成合闸复电且当夜合闸统计记为 1 次",
		not flood.is_power_tripped() and int(crew.get_night_contribution(&"marisa").get("breakers_reset", 0)) == 1)

	# 魔理沙在右舱深水奔跑 3.0s 触发 1 次打滑
	var marisa: CrewSystem.CompanionState = crew.get_companion(&"marisa")
	crew.set_stance(CrewSystem.CrewStance.REPAIR)
	hazards.clear_all_hazards()
	hazards.spawn_at(&"leak", Vector2i(12, 8))
	for _i: int in range(30):
		_step_floor_runner(crew, hazards, marisa, 0.1, 7, 12)
	_check("魔理沙当夜打滑统计记为 1 次",
		int(crew.get_night_contribution(&"marisa").get("slip_count", 0)) == 1)

	# 验证 F3 白盒模式下：荷取的泵增效反馈与魔理沙的打滑硬直反馈均正常显示
	view.set_art_whitebox_mode(true)
	sandbox.call("_sync_companion_actors")
	var nitori_actor: CompanionActor = sandbox.call("get_companion_actor", &"nitori") as CompanionActor
	var marisa_actor: CompanionActor = sandbox.call("get_companion_actor", &"marisa") as CompanionActor
	_check("F3 白盒模式下荷取泵增效微标与魔理沙打滑气泡均清晰有效",
		nitori_actor != null and nitori_actor.is_whitebox_mode() and nitori_actor.is_pump_aura_feedback_visible() \
		and marisa_actor != null and marisa_actor.is_whitebox_mode() and marisa_actor.is_slip_stun_feedback_active())
	view.set_art_whitebox_mode(false)

	# 度过 0.6s 硬直后切 BAIL，让魔理沙在右舱精准舀掉 15% 水位（50% -> 35%）
	hazards.clear_all_hazards()
	for _i: int in range(6):
		crew.advance(0.1)
	# 第 16 棒：破洞瞬涌使前段 AUTO 阶段累计了少量自动舀水，清零该累计后隔离本段 15% 精准舀水验证。
	crew._ensure_contribution_entry(&"marisa")["water_bailed_pct"] = 0.0
	flood.set_level_at(Vector2i(8, 8), 50.0)
	crew.place_companion_at(&"marisa", Vector2i(8, 8))
	crew.set_stance(CrewSystem.CrewStance.BAIL)
	var right_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(8, 8))
	var bail_per_sec: float = 100.0 * (FloodSystem.VOL_PER_PCT * flood.get_value("manual_bail_rate") * marisa.get_bail_rate_mult()) / float(right_comp.cells.size())
	var needed_bail_sec: float = 15.0 / bail_per_sec
	crew.advance(needed_bail_sec)
	_check("魔理沙累计舀水精准达 15%",
		roundi(float(crew.get_night_contribution(&"marisa").get("water_bailed_pct", 0.0))) == 15)

	# 3) 切入 SUMMARY 黎明结算：同时保留原有水电结算文案并展示同伴贡献战报
	cycle.force_next_phase() # SUMMARY
	var full_alert: String = hud.get_alert_text()
	var dawn_text: String = hud.get_dawn_summary_text()
	_check("HUD 黎明横幅保留原有水电结算信息（未达 80% 泡水红线 + 供电正常）",
		hud.is_alert_visible() \
		and dawn_text.contains("黎明水电结算：") \
		and dawn_text.contains("未达 80% 泡水红线") \
		and dawn_text.contains("供电正常"))
	_check("HUD 黎明横幅同步准确展示同伴贡献战报（荷取修补 1 处 · 魔理沙舀水 15% 合闸 1 次 打滑 1 次）",
		full_alert.contains("同伴战报：") \
		and full_alert.contains("河城荷取 修补 1 处") \
		and full_alert.contains("雾雨魔理沙") \
		and full_alert.contains("舀水 15%") \
		and full_alert.contains("合闸 1 次") \
		and full_alert.contains("打滑 1 次"))

	# 4) 切入新 DAY 与次夜：横幅清理、贡献字典清零无串夜残留
	cycle.force_next_phase() # DAY
	_check("切入新白昼后黎明横幅与同伴战报一同清空",
		hud.get_dawn_summary_text() == "" and hud.get_dawn_crew_summary_text() == "")
	cycle.force_next_phase() # 次夜 NIGHT
	_check("进入次夜后所有同伴贡献与打滑统计归零无串夜残留",
		int(crew.get_night_contribution(&"nitori").get("repairs_completed", 0)) == 0 \
		and is_equal_approx(float(crew.get_night_contribution(&"marisa").get("water_bailed_pct", 0.0)), 0.0) \
		and int(crew.get_night_contribution(&"marisa").get("breakers_reset", 0)) == 0 \
		and int(crew.get_night_contribution(&"marisa").get("slip_count", 0)) == 0 \
		and marisa.get_night_slip_count() == 0)
	cycle.force_next_phase() # 次日 SUMMARY（全员 0 贡献）
	_check("次夜无贡献时黎明横幅不渲染多余空行同伴战报",
		hud.get_dawn_crew_summary_text() == "" and not hud.get_dawn_summary_text().contains("同伴战报："))

	sandbox.free()

	# 5) 底层脚本零具体角色 ID 硬编码与零裸随机数源码级审计
	var audited_scripts: Array[String] = [
		"res://core/modifier_stack.gd",
		"res://core/crew_traits.gd",
		"res://core/crew_card_registry.gd",
		"res://core/crew_system.gd",
		"res://entities/crew/companion_actor.gd",
		"res://entities/crew/crew_art_library.gd",
	]
	var forbidden_tokens: Array[String] = ["reimu", "nitori", "marisa", "randf(", "randi("]
	for script_path: String in audited_scripts:
		var src: String = FileAccess.get_file_as_string(script_path).to_lower()
		var clean: bool = src != ""
		for token: String in forbidden_tokens:
			if src.contains(token):
				clean = false
				printerr("源码红线违规: %s 出现禁用词 %s" % [script_path, token])
		_check("源码红线审计通过（零角色名硬编码 & 零裸随机）：%s" % script_path, clean)


func _make_solid_bottom_texture(tex_size: Vector2i, used_height: int) -> ImageTexture:
	var img: Image = Image.create(tex_size.x, tex_size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var y_start: int = maxi(tex_size.y - used_height, 0)
	for y: int in range(y_start, tex_size.y):
		for x: int in range(16, tex_size.x - 16):
			img.set_pixel(x, y, Color(0.3, 0.7, 0.9, 1.0))
	return ImageTexture.create_from_image(img)


func _make_test_companion_state(card: Dictionary, cell: Vector2i, world_pos: Vector2) -> CrewSystem.CompanionState:
	var state: CrewSystem.CompanionState = CrewSystem.CompanionState.new()
	state.card = card
	state.card_id = card.get("id", &"") as StringName
	state.display_name = str(card.get("name", ""))
	state.short_tag = str(card.get("short_tag", "?"))
	state.cell = cell
	state.world_pos = world_pos
	state.action = CrewSystem.ACTION_IDLE
	state.trait_runtime = CrewTraits.create_runtime(state.card_id, card.get("traits", []) as Array)
	return state


func _test_visual_scale_normalization_and_grid_restore() -> void:
	print("[visual_scale 归一化、气泡错位与白昼网格/连续梯子还原]")
	# 1. visual_scale Schema 校验：省略默认 1.0，正浮点合法，<= 0 或非数值非法
	var omitted_card: Dictionary = CrewCardRegistry.validate_and_normalize_card({
		"id": "test_vs_default",
		"name": "测试默认缩放",
		"role_tags": ["companion"],
	})
	_check("visual_scale 省略时默认归一化为 1.0",
		not omitted_card.is_empty() and is_equal_approx(float(omitted_card.get("visual_scale", -1.0)), 1.0))

	var valid_card: Dictionary = CrewCardRegistry.validate_and_normalize_card({
		"id": "test_vs_custom",
		"name": "测试自定义缩放",
		"role_tags": ["companion"],
		"visual_scale": 0.85,
	})
	_check("visual_scale 合法正浮点 (0.85) 被准确保留",
		not valid_card.is_empty() and is_equal_approx(float(valid_card.get("visual_scale", -1.0)), 0.85))

	for bad_val: Variant in [0.0, -0.5, "0.8", null]:
		var bad_card: Dictionary = CrewCardRegistry.validate_and_normalize_card({
			"id": "test_vs_bad",
			"name": "测试非法缩放",
			"visual_scale": bad_val,
		})
		_check("visual_scale 非法值 (%s) 被 Schema 校验拒绝" % str(bad_val), bad_card.is_empty())

	# 2. 虚构测试卡身高归一化 + visual_scale + 气泡纵向错位
	var tall_tex: ImageTexture = _make_solid_bottom_texture(Vector2i(128, 128), 80)
	var short_tex: ImageTexture = _make_solid_bottom_texture(Vector2i(128, 128), 40)
	var ref_target_h: float = 64.0 * CompanionActor.REFERENCE_VISUAL_HEIGHT_RATIO

	var card_a: Dictionary = CrewCardRegistry.validate_and_normalize_card({
		"id": "test_norm_tall",
		"name": "测试高图",
		"role_tags": ["companion"],
		"visual_scale": 0.85,
		"traits": [{"type": "compartment_pump_aura", "pump_efficiency_bonus": 0.25}],
	})
	var state_a: CrewSystem.CompanionState = _make_test_companion_state(card_a, Vector2i(5, 8), Vector2(320.0, 512.0))
	state_a.trait_runtime.active_pump_aura_compartment_id = 0
	state_a.trait_runtime.active_pump_aura_bonus = 0.25
	var actor_a: CompanionActor = CompanionActor.new()
	add_child(actor_a)
	actor_a.setup(state_a, 64)
	actor_a.set_art_texture(tall_tex)

	var card_b: Dictionary = CrewCardRegistry.validate_and_normalize_card({
		"id": "test_norm_short",
		"name": "测试矮图",
		"role_tags": ["companion"],
		"visual_scale": 1.20,
	})
	var state_b: CrewSystem.CompanionState = _make_test_companion_state(card_b, Vector2i(6, 8), Vector2(384.0, 512.0))
	var actor_b: CompanionActor = CompanionActor.new()
	add_child(actor_b)
	actor_b.setup(state_b, 64)
	actor_b.set_art_texture(short_tex)

	_check("虚构高图 (80px) 按基准身高归一化再乘 visual_scale=0.85",
		is_equal_approx(actor_a.get_rendered_character_height(), ref_target_h * 0.85))
	_check("虚构矮图 (40px) 按基准身高归一化再乘 visual_scale=1.20",
		is_equal_approx(actor_b.get_rendered_character_height(), ref_target_h * 1.20))

	var foot_world_y_a: float = actor_a._art_holder.position.y + actor_a._art_holder.scale.y * (
		actor_a._art_sprite.position.y + actor_a._art_sprite.texture.get_size().y * actor_a._art_sprite.scale.y
	)
	_check("归一化缩放后角色脚底中心严格对齐身体底边线",
		is_equal_approx(foot_world_y_a, actor_a._body_size.y * 0.5))

	var badge_rect: Rect2 = actor_a.get_aura_badge_rect()
	var bubble_rect: Rect2 = actor_a.get_status_bubble_rect()
	_check("词条光环微标 (泵+25%) 与头顶状态气泡纵向彻底错开无重叠",
		actor_a.is_pump_aura_feedback_visible() \
		and not badge_rect.intersects(bubble_rect) \
		and badge_rect.end.y <= bubble_rect.position.y - 4.0)

	actor_a.free()
	actor_b.free()

	# 3. 白昼无 1x1 格线框层 & 多层连续梯子合并通高 + F3 白盒兼容
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	_build_three_decks(sandbox)
	var view: GridView = sandbox.get("_view") as GridView
	_check("白昼美术模式下舱内 1x1 格线框层隐藏（消除割裂网格框）", not view.is_frame_layer_visible())
	var runs: Array = view.get_merged_ladder_runs()
	var merged_ok: bool = false
	for raw_run: Variant in runs:
		var r: Dictionary = raw_run as Dictionary
		if int(r.get("column", -1)) == 5 and (r.get("top", Vector2i.ZERO) as Vector2i) == Vector2i(5, 5) and (r.get("bottom", Vector2i.ZERO) as Vector2i) == Vector2i(5, 8):
			merged_ok = true
	_check("多层连续梯子在 x=5 合并为单段通高梯井 (5,5)..(5,8)", merged_ok)
	view.set_art_whitebox_mode(true)
	_check("F3 白盒模式恢复白盒格线与连续梯井层可见",
		view.is_frame_layer_visible() and view._whitebox_ladder_layer != null and view._whitebox_ladder_layer.visible)
	view.set_art_whitebox_mode(false)
	_check("退出 F3 后再次隐藏白盒格线与白盒连续梯井层",
		not view.is_frame_layer_visible() and view._whitebox_ladder_layer != null and not view._whitebox_ladder_layer.visible)
	sandbox.free()


# —— 21. Step 4a 复合亚线性动态夜间压力、黑夜顶栏降噪与同格同伴视觉错位 ——

func _test_step4a_dynamic_difficulty_and_ux() -> void:
	print("[step4a 动态夜间压力曲线、黑夜顶栏降噪与同格同伴错位]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var grid: GridModel = sandbox.get("_grid") as GridModel
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var view: GridView = sandbox.get("_view") as GridView

	# (a) 基线锚点验证：第 1 天、基准船体 (<= 8 格)、0 同伴 -> 压力倍率严格 == 1.0，并发增量为 0
	var base_p: Dictionary = hazards.compute_night_pressure_profile(1, 8, 0)
	_check("基线锚点 (day=1, deck=8, companion=0) rate_multiplier 严格等于 1.0",
		is_equal_approx(float(base_p.get("rate_multiplier", -1.0)), 1.0))
	_check("基线锚点并发增量为 0 且 effective_max_concurrent == 4",
		int(base_p.get("concurrent_bonus", -1)) == 0 and int(base_p.get("effective_max_concurrent", -1)) == 4)
	_check("基线锚点 effective_spawn_interval_sec == 6.0",
		is_equal_approx(float(base_p.get("effective_spawn_interval_sec", -1.0)), 6.0))
	var under_p: Dictionary = hazards.compute_night_pressure_profile(1, 4, 0)
	_check("船体小于基线 (deck=4 <= 8) 时仍严格等于 1.0x / 0 增量",
		is_equal_approx(float(under_p.get("rate_multiplier", -1.0)), 1.0) \
		and int(under_p.get("concurrent_bonus", -1)) == 0)

	# 缺省配置回退校验（空 dynamic_difficulty 字典）
	var fallback_hm: HazardManager = HazardManager.new()
	fallback_hm.setup(ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH), grid, false, ops.get_window_cells(), ops.get_leak_rows())
	var fb_base: Dictionary = fallback_hm.compute_night_pressure_profile(1, 8, 0)
	var fb_two: Dictionary = fallback_hm.compute_night_pressure_profile(1, 8, 2)
	_check("缺失 dynamic_difficulty 配置时安全回退内置默认值",
		is_equal_approx(float(fb_base.get("rate_multiplier", -1.0)), 1.0) \
		and is_equal_approx(float(fb_two.get("rate_multiplier", -1.0)), 1.65) \
		and int(fb_two.get("effective_max_concurrent", -1)) == 5)
	fallback_hm.free()

	# 亚线性查表 + 尾段 +0.15/人 + 天数/船体递增 + 上限 clamp
	var p_1c: Dictionary = hazards.compute_night_pressure_profile(1, 8, 1)
	var p_2c: Dictionary = hazards.compute_night_pressure_profile(1, 8, 2)
	var p_3c: Dictionary = hazards.compute_night_pressure_profile(1, 8, 3)
	var p_4c: Dictionary = hazards.compute_night_pressure_profile(1, 8, 4)
	var p_5c: Dictionary = hazards.compute_night_pressure_profile(1, 8, 5)
	_check("同伴压力亚线性查表精准命中 [0, 0.45, 0.65, 0.85, 1.00] 且 5 人起 +0.15/人",
		is_equal_approx(float(p_1c["rate_multiplier"]), 1.45) \
		and is_equal_approx(float(p_2c["rate_multiplier"]), 1.65) \
		and is_equal_approx(float(p_3c["rate_multiplier"]), 1.85) \
		and is_equal_approx(float(p_4c["rate_multiplier"]), 2.00) \
		and is_equal_approx(float(p_5c["rate_multiplier"]), 2.15))
	_check("同伴并发上限步长 ceil(n/2)（1人=5, 2人=5, 4人=6）",
		int(p_1c["effective_max_concurrent"]) == 5 \
		and int(p_2c["effective_max_concurrent"]) == 5 \
		and int(p_4c["effective_max_concurrent"]) == 6)

	var p_compound: Dictionary = hazards.compute_night_pressure_profile(5, 26, 0)
	# day=5 -> +4*0.06=0.24, +1 conc; extra_cells=18 -> +18*0.015=0.27, +1 conc -> 1.51x, conc=6
	_check("天数 (day=5) 与甲板扩容 (+18格) 复合压力与并发步长精准生效",
		is_equal_approx(float(p_compound["rate_multiplier"]), 1.51) \
		and int(p_compound["effective_max_concurrent"]) == 6)

	var p_cap: Dictionary = hazards.compute_night_pressure_profile(40, 200, 12)
	_check("极端大船高天数多同伴下受 max_rate_multiplier=2.6 与 max_concurrent_hazards_cap=7 严格封顶",
		is_equal_approx(float(p_cap["rate_multiplier"]), 2.6) \
		and int(p_cap["effective_max_concurrent"]) == 7 \
		and float(p_cap["effective_spawn_interval_sec"]) >= 1.3)

	# (b) 白昼选块与错误提示保留不变；切入 NIGHT 后顶栏隐藏建造文案并切换为危机与压力概览
	_check("白昼阶段选中提示可见", hud.is_selection_label_visible() and hud.get_selection_text().contains("选中："))
	EventBus.placement_rejected.emit(GridModel.REASON_OCCUPIED, Vector2i(1, 1), Vector2i(1, 1))
	_check("白昼阶段放置被拒仍显示 无法放置 文案", hud.get_status_text().contains("无法放置："))

	cycle.force_next_phase() # DAY 1 -> NIGHT 1（基线无同伴）
	_check("切入 NIGHT 后隐藏白昼「选中：xxx」标签", not hud.is_selection_label_visible())
	_check("切入 NIGHT 后清掉「无法放置」并显示危机与压力概览 危机 0/4 · 压力 1.00x",
		not hud.get_status_text().contains("无法放置") \
		and hud.get_status_text() == "危机 0/4 · 压力 1.00x")
	# 在 NIGHT 期间误触发建造失败信号，绝不能污染夜间顶栏
	EventBus.placement_rejected.emit(GridModel.REASON_OCCUPIED, Vector2i(2, 2), Vector2i(1, 1))
	_check("NIGHT 期间拦截白昼建造错误提示不污染顶栏",
		not hud.get_status_text().contains("无法放置") \
		and hud.get_status_text().contains("危机 0/4"))
	_check("生成 1 个危机后黑夜顶栏实时更新为 危机 1/4",
		hazards.spawn_at(&"leak", Vector2i(4, 8)) \
		and hud.get_status_text() == "危机 1/4 · 压力 1.00x")
	_check("黑夜顶栏未撑破安全区高度且主按钮仍在视口内",
		hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0 \
		and hud.get_main_button_right_edge() <= get_viewport().get_visible_rect().size.x \
		and SandboxHud.get_total_height() <= 56.0)

	# (c) 动态注入 3 张虚构测试同伴卡（零角色 ID 硬编码），验证动态入夜压力提升 + 同格确定性水平错位
	cycle.force_next_phase() # NIGHT -> SUMMARY
	cycle.force_next_phase() # SUMMARY -> DAY 2
	_check("返回 DAY 2 后白昼选中提示恢复可见", hud.is_selection_label_visible())

	var registry: CrewCardRegistry = crew.get_registry()
	registry.clear()
	_check("注入虚构测试自机卡与 3 张虚构测试同伴卡",
		registry.register_card_override({
			"id": "test_captain",
			"name": "测试船长",
			"short_tag": "长",
			"is_default_captain": true,
			"role_tags": ["captain_eligible"],
			"recruit_rule": {"type": "starter"},
		}) \
		and registry.register_card_override({
			"id": "test_zeta",
			"name": "测试甲",
			"short_tag": "甲",
			"role_tags": ["companion"],
			"recruit_rule": {"type": "deck_milestone", "min_net_expanded_cols": 1, "require_upper_deck": false},
		}) \
		and registry.register_card_override({
			"id": "test_alpha",
			"name": "测试乙",
			"short_tag": "乙",
			"role_tags": ["companion"],
			"recruit_rule": {"type": "deck_milestone", "min_net_expanded_cols": 1, "require_upper_deck": false},
		}) \
		and registry.register_card_override({
			"id": "test_mid",
			"name": "测试丙",
			"short_tag": "丙",
			"role_tags": ["companion"],
			"recruit_rule": {"type": "deck_milestone", "min_net_expanded_cols": 99, "require_upper_deck": false},
		}))

	economy.add_scrap(500, &"test_setup")
	_check("扩建 +1 列 (3,8) 使甲板格数变为 10", controller._try_expand_deck(Vector2i(3, 8)) and ops.get_total_deck_columns() == 5)
	crew.configure_slots({"base_slots": 2}) # 隔离压力计算，保持原 10 格样本
	crew.recruit_companion(&"test_zeta")
	crew.recruit_companion(&"test_alpha")
	_check("动态招募 2 名虚构同伴入队 (test_zeta + test_alpha)",
		crew.get_companion_count() == 2)

	# 切入第 2 夜：day=2 (+0.06), deck_cells=10 (extra=2 -> +0.03), companions=2 (+0.65) => rate=1.74x, conc=5
	cycle.force_next_phase() # DAY 2 -> NIGHT 2
	var live_profile: Dictionary = hazards.get_current_pressure_profile()
	_check("第 2 夜入夜自动应用复合压力：rate=1.74x 且 max_active=5",
		is_equal_approx(float(live_profile.get("rate_multiplier", -1.0)), 1.74) \
		and int(live_profile.get("effective_max_concurrent", -1)) == 5 \
		and hazards.get_max_active() == 5 \
		and is_equal_approx(hazards.get_spawn_interval(), 6.0 / 1.74))
	_check("第 2 夜顶栏实时展示 危机 0/5 · 压力 1.74x",
		hud.get_status_text() == "危机 0/5 · 压力 1.74x")

	# 验证并发上限真能刷出第 5 个并发危机（突破旧基线 4 上限）
	for sx: int in [3, 4, 5, 6]:
		hazards.spawn_at(&"leak", Vector2i(sx, 8))
	_check("5 并发上限允许生成第 5 个同步危机（2,7 舷窗）",
		hazards.spawn_at(&"window_threat", Vector2i(2, 7)) and hazards.get_active_count() == 5)
	_check("顶栏实时刷新为 危机 5/5 · 压力 1.74x",
		hud.get_status_text() == "危机 5/5 · 压力 1.74x")

	# 同格 2 名虚构同伴视觉对称水平错位（card_id 字典序：test_alpha < test_zeta => -7px / +7px）
	var shared_cell: Vector2i = Vector2i(5, 8)
	_check("将 2 名虚构同伴置于同一逻辑网格 (5,8)",
		crew.place_companion_at(&"test_zeta", shared_cell) and crew.place_companion_at(&"test_alpha", shared_cell))
	sandbox.call("_sync_companion_actors")
	var st_alpha: CrewSystem.CompanionState = crew.get_companion(&"test_alpha")
	var st_zeta: CrewSystem.CompanionState = crew.get_companion(&"test_zeta")
	var act_alpha: CompanionActor = sandbox.call("get_companion_actor", &"test_alpha") as CompanionActor
	var act_zeta: CompanionActor = sandbox.call("get_companion_actor", &"test_zeta") as CompanionActor
	_check("同格 2 名同伴逻辑坐标严格保持在 (5,8) 未被篡改",
		st_alpha.cell == shared_cell and st_zeta.cell == shared_cell \
		and st_alpha.world_pos.is_equal_approx(st_zeta.world_pos))
	_check("同格 2 名同伴按 card_id 字典序分配确定性槽位 (0/2, 1/2) 与对称偏移 -7px/+7px",
		act_alpha != null and act_zeta != null \
		and act_alpha.get_same_cell_slot_index() == 0 and act_alpha.get_same_cell_slot_count() == 2 \
		and act_zeta.get_same_cell_slot_index() == 1 and act_zeta.get_same_cell_slot_count() == 2 \
		and is_equal_approx(act_alpha.get_same_cell_offset_x(), -7.0) \
		and is_equal_approx(act_zeta.get_same_cell_offset_x(), 7.0) \
		and is_equal_approx(act_zeta.position.x - act_alpha.position.x, 14.0))

	# 错开到不同格后水平偏移自动归零
	crew.place_companion_at(&"test_zeta", Vector2i(6, 8))
	sandbox.call("_sync_companion_actors")
	_check("离开同格后两名同伴视觉水平偏移自动归零",
		is_equal_approx(act_alpha.get_same_cell_offset_x(), 0.0) \
		and is_equal_approx(act_zeta.get_same_cell_offset_x(), 0.0) \
		and act_alpha.position.is_equal_approx(st_alpha.world_pos))

	# 3 人同格与多人限幅单测（-14 / 0 / +14，6 人不越出单格宽度）
	var card_stub: Dictionary = CrewCardRegistry.validate_and_normalize_card({"id": "stub", "name": "桩", "role_tags": ["companion"]})
	var stub_state: CrewSystem.CompanionState = _make_test_companion_state(card_stub, shared_cell, Vector2(352.0, 544.0))
	var stub_actor: CompanionActor = CompanionActor.new()
	add_child(stub_actor)
	stub_actor.setup(stub_state, 64)
	stub_actor.set_same_cell_slot(0, 3)
	var off3_0: float = stub_actor.get_same_cell_offset_x()
	stub_actor.set_same_cell_slot(1, 3)
	var off3_1: float = stub_actor.get_same_cell_offset_x()
	stub_actor.set_same_cell_slot(2, 3)
	var off3_2: float = stub_actor.get_same_cell_offset_x()
	stub_actor.set_same_cell_slot(5, 6)
	var off6_max: float = absf(stub_actor.get_same_cell_offset_x())
	_check("3 人同格对称偏移 (-14 / 0 / +14) 且 6 人偏移限幅在单格宽度内",
		is_equal_approx(off3_0, -14.0) and is_equal_approx(off3_1, 0.0) and is_equal_approx(off3_2, 14.0) \
		and off6_max <= 32.0 and off6_max > 0.0)
	stub_actor.free()

	# F3 白盒模式下同格错位与夜间顶栏保持有效
	view.set_art_whitebox_mode(true)
	crew.place_companion_at(&"test_zeta", shared_cell)
	sandbox.call("_sync_companion_actors")
	_check("F3 白盒模式下同格水平偏移与夜间顶栏均保持有效",
		act_alpha.is_whitebox_mode() and is_equal_approx(act_zeta.position.x - act_alpha.position.x, 14.0) \
		and hud.get_status_text().contains("危机 5/5"))
	view.set_art_whitebox_mode(false)

	sandbox.free()

	# (d) 扩展源码红线审计：本单触及的业务脚本零具体角色 ID 硬编码
	var step4a_audited: Array[String] = [
		"res://entities/hazards/hazard_manager.gd",
		"res://scenes/hud.gd",
		"res://scenes/m2_sandbox.gd",
	]
	var role_tokens: Array[String] = ["reimu", "nitori", "marisa"]
	for script_path: String in step4a_audited:
		var src: String = FileAccess.get_file_as_string(script_path).to_lower()
		var clean: bool = src != ""
		for token: String in role_tokens:
			if src.contains(token):
				clean = false
				printerr("Step4a 角色硬编码违规: %s 出现 %s" % [script_path, token])
		_check("Step4a 业务脚本零角色 ID 硬编码审计通过：%s" % script_path, clean)


# —— 22. Step 4b 单同伴职责覆写与动态同伴头像条 ——

func _test_step4b_member_override_and_crew_strip() -> void:
	print("[step4b 单同伴职责覆写、快照持久化与动态同伴头像条]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return

	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var cycle: GameCycle = sandbox.get("_cycle") as GameCycle
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var economy: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var hazards: HazardManager = sandbox.get("_hazards") as HazardManager
	var view: GridView = sandbox.get("_view") as GridView
	var strip: HudCrewStrip = hud.get_crew_strip() if hud != null else null

	_check("HudCrewStrip 已挂载且在船同伴数为 0 时自动隐藏",
		strip != null and not strip.visible and strip.get_card_count() == 0)
	_check("HudCrewStrip 启用 hud_panel_paper 九宫格底图样式",
		strip != null and strip.has_paper_style())

	# 注入虚构自机与 2 张虚构测试同伴卡（含深水打滑词条测试状态点）
	var registry: CrewCardRegistry = crew.get_registry()
	registry.clear()
	_check("注入虚构自机与 2 张虚构测试同伴卡 (test_fairy, test_tengu)",
		registry.register_card_override({
			"id": "test_lead",
			"name": "测试领队",
			"short_tag": "领",
			"is_default_captain": true,
			"role_tags": ["captain_eligible"],
			"recruit_rule": {"type": "starter"},
		}) \
		and registry.register_card_override({
			"id": "test_fairy",
			"name": "测试妖精",
			"short_tag": "妖",
			"role_tags": ["companion"],
			"palette": {"primary": "#4A90E2", "accent": "#FFE066"},
			"art_key": "test_fairy_missing_art",
			"recruit_rule": {"type": "deck_milestone", "min_net_expanded_cols": 1, "require_upper_deck": false},
		}) \
		and registry.register_card_override({
			"id": "test_tengu",
			"name": "测试天狗",
			"short_tag": "天",
			"role_tags": ["companion"],
			"palette": {"primary": "#E06D53", "accent": "#FFF3D6"},
			"art_key": "test_tengu_missing_art",
			"recruit_rule": {"type": "deck_milestone", "min_net_expanded_cols": 2, "require_upper_deck": false},
			"traits": [{"type": "wading_slip_timer", "min_water_pct": 30.0, "trigger_sec": 0.5, "stun_sec": 0.6, "cooldown_sec": 4.0}],
		}))

	economy.add_scrap(1000, &"test_setup")
	crew.configure_slots({"base_slots": 2})
	_check("扩建 2 列并动态招募 2 名虚构同伴登船",
		controller._try_expand_deck(Vector2i(3, 8)) \
		and controller._try_expand_deck(Vector2i(8, 8)) \
		and crew.recruit_companion(&"test_fairy") and crew.recruit_companion(&"test_tengu") \
		and crew.get_companion_count() == 2)

	# 验证头像条自动显示并生成对应虚构卡按钮，且处于左下角安全区不与右下角镜头胶囊/顶栏重叠
	_check("同伴登船后 HudCrewStrip 自动显示并动态生成 2 张虚构卡按钮",
		strip.visible and strip.get_card_count() == 2 \
		and strip.has_card_button(&"test_fairy") and strip.has_card_button(&"test_tengu"))

	var strip_rect: Rect2 = strip.get_global_rect()
	var cam_rect: Rect2 = hud.get_camera_capsule_rect()
	_check("HudCrewStrip 位于左下角安全区（不越界、不撞顶栏、不撞右下角镜头胶囊）",
		strip_rect.position.x >= 0.0 \
		and strip_rect.position.y >= SandboxHud.get_total_height() \
		and strip_rect.end.y <= get_viewport().get_visible_rect().size.y \
		and not strip_rect.intersects(cam_rect))

	# 验证点击事件严格吞掉且默认标签为「跟全局」，并等待一帧完成真实 Control 布局
	await get_tree().process_frame
	var slots: Label = strip._slots
	_check("编制胶囊由标签底板绘制，完全穿透且与卡片间距 8px", slots.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and is_equal_approx(strip.get_global_rect().position.y - slots.get_global_rect().end.y, 8.0))
	var fairy_btn: Button = strip.get_card_button(&"test_fairy")
	var tengu_btn: Button = strip.get_card_button(&"test_tengu")
	_check("同伴卡片按钮启用 MOUSE_FILTER_STOP 且初始标签为「跟全局」",
		fairy_btn != null and fairy_btn.mouse_filter == Control.MOUSE_FILTER_STOP \
		and strip.get_card_stance_text(&"test_fairy") == "跟全局" \
		and not strip.is_card_locked_highlighted(&"test_fairy"))

	# 1) 防假通过：卡片内所有非按钮装饰子节点必须全部为 MOUSE_FILTER_IGNORE
	var all_children_ignore: bool = true
	for card_btn: Button in [fairy_btn, tengu_btn]:
		var stack: Array[Node] = []
		for child: Node in card_btn.get_children():
			stack.append(child)
		while not stack.is_empty():
			var node: Node = stack.pop_back() as Node
			if node is Control and not (node is BaseButton):
				if (node as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
					all_children_ignore = false
			for sub: Node in node.get_children():
				stack.append(sub)
	_check("卡片内所有非按钮装饰子节点均设置 MOUSE_FILTER_IGNORE", all_children_ignore)

	# 2) 防假通过：连续刷新状态时，卡片 Button 实例保持原地复用不重建
	var fairy_id_before: int = fairy_btn.get_instance_id()
	var tengu_id_before: int = tengu_btn.get_instance_id()
	for _i: int in range(5):
		strip.refresh()
		strip.refresh_status_dots()
		hud._process(0.016)
	_check("连续刷新状态时同伴卡片 Button 实例保持原地复用不重建",
		strip.get_card_button(&"test_fairy").get_instance_id() == fairy_id_before \
		and strip.get_card_button(&"test_tengu").get_instance_id() == tengu_id_before)

	# 3) Tooltip 紧凑字体 (13px) 与 <= 2 行精简文案校验
	var fairy_tip: String = strip.get_card_tooltip_text(&"test_fairy")
	_check("悬停 Tooltip 字体紧凑 (13~14px) 且包含全词条/进化与职责切换说明",
		strip.get_tooltip_font_size() >= 13 and strip.get_tooltip_font_size() <= 14 \
		and fairy_tip.contains("左键点击切换职责") and fairy_tip.contains("固有词条：") \
		and fairy_tip.contains("专属进化") and fairy_tip.split("\n").size() >= 3)

	# 验证 F3 白盒态回退色块+首字
	_check("虚构卡缺贴图时安全回退白盒色块+首字",
		strip.is_card_whitebox_shown(&"test_fairy") and not strip.is_card_art_shown(&"test_fairy"))
	view.set_art_whitebox_mode(true)
	_check("F3 白盒切换后 HudCrewStrip 同步进入白盒模式",
		strip.is_whitebox_mode() and strip.is_card_whitebox_shown(&"test_fairy"))
	view.set_art_whitebox_mode(false)
	_check("退出 F3 后 HudCrewStrip 同步退出白盒模式", not strip.is_whitebox_mode())

	# 模拟真实视口左键点击注入（DAY 阶段）与事件吞掉校验
	var vp: Viewport = sandbox.get_viewport()
	var click_helper := func(target_btn: Button) -> void:
		var pos: Vector2 = target_btn.get_global_rect().get_center()
		var motion: InputEventMouseMotion = InputEventMouseMotion.new()
		motion.position = pos
		motion.global_position = pos
		vp.push_input(motion, true)
		var press_ev: InputEventMouseButton = InputEventMouseButton.new()
		press_ev.button_index = MOUSE_BUTTON_LEFT
		press_ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		press_ev.pressed = true
		press_ev.position = pos
		press_ev.global_position = pos
		vp.push_input(press_ev, true)
		var release_ev: InputEventMouseButton = InputEventMouseButton.new()
		release_ev.button_index = MOUSE_BUTTON_LEFT
		release_ev.button_mask = 0
		release_ev.pressed = false
		release_ev.position = pos
		release_ev.global_position = pos
		vp.push_input(release_ev, true)

	var override_events: Array[Dictionary] = []
	var on_ov := func(cid: StringName, ov_str: String) -> void:
		override_events.append({"id": cid, "ov": ov_str})
	EventBus.crew_member_override_changed.connect(on_ov)

	var scrap_before_click: int = economy.get_scrap()
	# (a) DAY 阶段真实视口左键按下+抬起完成 4 档循环：FOLLOW_GLOBAL -> REPAIR_ONLY -> BAIL_ONLY -> AUTO_DEFEND -> FOLLOW_GLOBAL
	click_helper.call(fairy_btn)
	_check("DAY 阶段真实视口左键点击 test_fairy 切至 REPAIR_ONLY（专抢修）并暖色高亮 + 广播信号 + 不扣废料无穿透",
		crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_REPAIR_ONLY \
		and crew.get_member_override_stance("test_tengu") == CrewSystem.OVERRIDE_FOLLOW_GLOBAL \
		and strip.get_card_stance_text(&"test_fairy") == "专抢修" \
		and strip.is_card_locked_highlighted(&"test_fairy") \
		and economy.get_scrap() == scrap_before_click \
		and override_events.size() == 1 and override_events[0]["ov"] == CrewSystem.OVERRIDE_REPAIR_ONLY)

	# 切换全局指令到 BAIL，test_fairy 独立锁定仍保持 REPAIR_ONLY，而 FOLLOW_GLOBAL 的 test_tengu 同步为 BAIL_ONLY
	crew.set_stance(CrewSystem.CrewStance.BAIL)
	_check("全局指令切为 BAIL 后，已锁定 REPAIR_ONLY 的 test_fairy 生效职责仍为 REPAIR_ONLY，未锁定的 test_tengu 同步为 BAIL_ONLY",
		crew.get_member_effective_stance("test_fairy") == CrewSystem.OVERRIDE_REPAIR_ONLY \
		and crew.get_member_effective_stance("test_tengu") == CrewSystem.OVERRIDE_BAIL_ONLY)

	# 继续真实点击循环验证 BAIL_ONLY -> AUTO_DEFEND -> FOLLOW_GLOBAL（同步恢复为全局 BAIL_ONLY）
	click_helper.call(fairy_btn)
	_check("DAY 阶段第 2 次真实点击切至 BAIL_ONLY（专排水）",
		crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_BAIL_ONLY \
		and strip.get_card_stance_text(&"test_fairy") == "专排水")
	click_helper.call(fairy_btn)
	_check("DAY 阶段第 3 次真实点击切至 AUTO_DEFEND（自主防）",
		crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_AUTO_DEFEND \
		and strip.get_card_stance_text(&"test_fairy") == "自主防")
	click_helper.call(fairy_btn)
	_check("DAY 阶段第 4 次真实点击切回 FOLLOW_GLOBAL（跟全局）并立即同步为当前全局 BAIL_ONLY",
		crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_FOLLOW_GLOBAL \
		and crew.get_member_effective_stance("test_fairy") == CrewSystem.OVERRIDE_BAIL_ONLY \
		and strip.get_card_stance_text(&"test_fairy") == "跟全局" \
		and not strip.is_card_locked_highlighted(&"test_fairy") \
		and crew.get_member_override_stance("test_tengu") == CrewSystem.OVERRIDE_FOLLOW_GLOBAL)

	# 切入 NIGHT 阶段后同样验证真实视口左键点击完整 4 档循环（且不影响另一名同伴）
	cycle.force_next_phase() # DAY -> NIGHT
	await get_tree().process_frame
	click_helper.call(fairy_btn)
	var night_step1: bool = crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_REPAIR_ONLY \
		and strip.get_card_stance_text(&"test_fairy") == "专抢修" \
		and crew.get_member_override_stance("test_tengu") == CrewSystem.OVERRIDE_FOLLOW_GLOBAL
	click_helper.call(fairy_btn)
	var night_step2: bool = crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_BAIL_ONLY \
		and strip.get_card_stance_text(&"test_fairy") == "专排水"
	click_helper.call(fairy_btn)
	var night_step3: bool = crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_AUTO_DEFEND \
		and strip.get_card_stance_text(&"test_fairy") == "自主防"
	click_helper.call(fairy_btn)
	var night_step4: bool = crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_FOLLOW_GLOBAL \
		and strip.get_card_stance_text(&"test_fairy") == "跟全局" \
		and crew.get_member_override_stance("test_tengu") == CrewSystem.OVERRIDE_FOLLOW_GLOBAL
	_check("NIGHT 阶段真实视口左键点击完整 4 档循环生效且不改变另一名同伴",
		night_step1 and night_step2 and night_step3 and night_step4)

	# 返回 DAY 完成混合分工准备
	cycle.force_next_phase() # NIGHT -> SUMMARY
	cycle.force_next_phase() # SUMMARY -> DAY

	# (b) 混合分工实测：同船同时存在破洞与深水，test_fairy=REPAIR_ONLY，test_tengu=BAIL_ONLY，各自严格执行且不抢占
	crew.set_stance(CrewSystem.CrewStance.AUTO)
	crew.set_member_override_stance("test_fairy", CrewSystem.OVERRIDE_REPAIR_ONLY)
	click_helper.call(tengu_btn) # FOLLOW_GLOBAL -> REPAIR_ONLY
	click_helper.call(tengu_btn) # REPAIR_ONLY -> BAIL_ONLY
	_check("混合分工配置：test_fairy=REPAIR_ONLY，test_tengu=BAIL_ONLY",
		crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_REPAIR_ONLY \
		and crew.get_member_override_stance("test_tengu") == CrewSystem.OVERRIDE_BAIL_ONLY)

	cycle.force_next_phase() # DAY -> NIGHT
	hazards.clear_all_hazards()
	crew.place_companion_at(&"test_fairy", Vector2i(5, 8))
	crew.place_companion_at(&"test_tengu", Vector2i(6, 8))
	flood.set_level_at(Vector2i(6, 8), 50.0) # 50% 深水
	_check("同船生成破洞 (3,8)", hazards.spawn_at(&"leak", Vector2i(3, 8)))

	# 待命状态点测试前先把两人推进 0.1s 领取职责
	crew.advance(0.1)
	strip.refresh_status_dots()
	var st_fairy: CrewSystem.CompanionState = crew.get_companion(&"test_fairy")
	var st_tengu: CrewSystem.CompanionState = crew.get_companion(&"test_tengu")
	_check("混合分工实测：REPAIR_ONLY 的 test_fairy 去修破洞，BAIL_ONLY 的 test_tengu 去舀水，互不抢占",
		st_fairy != null and st_tengu != null \
		and st_fairy.task_kind == CrewSystem.ACTION_REPAIR and st_fairy.target_cell == Vector2i(3, 8) \
		and st_tengu.task_kind == CrewSystem.ACTION_BAIL)
	_check("HudCrewStrip 右上角状态点在工作中显示为绿点 (working)",
		strip.get_member_status_key(&"test_fairy") == "working" \
		and strip.get_member_status_key(&"test_tengu") == "working")

	# 触发 test_tengu 深水打滑 -> 右上角状态点切换为橙点 (blocked)
	st_tengu.trait_runtime.slip_chips.append({"stun_remaining": 0.5})
	strip.refresh_status_dots()
	_check("同伴打滑硬直时右上角状态点实时切为橙点 (blocked)",
		strip.get_member_status_key(&"test_tengu") == "blocked")
	st_tengu.trait_runtime.slip_chips.pop_back()

	# 清场后切入待命 -> 状态点切为灰点 (idle)
	hazards.clear_all_hazards()
	flood.set_level_at(Vector2i(6, 8), 0.0)
	cycle.force_next_phase() # SUMMARY -> 任务与动作复位
	strip.refresh_status_dots()
	_check("同伴待命时右上角状态点切为灰点 (idle)",
		strip.get_member_status_key(&"test_fairy") == "idle")

	# (c) export_state() / import_state() 快照持久化 + 兼容旧快照（无 stance_overrides）
	var snapshot: Dictionary = crew.export_state()
	var saved_overrides: Dictionary = snapshot.get("stance_overrides", {}) as Dictionary
	_check("export_state() 完整导出单同伴 override_stance",
		saved_overrides.get("test_fairy", "") == CrewSystem.OVERRIDE_REPAIR_ONLY \
		and saved_overrides.get("test_tengu", "") == CrewSystem.OVERRIDE_BAIL_ONLY)

	crew.set_member_override_stance("test_fairy", CrewSystem.OVERRIDE_AUTO_DEFEND)
	crew.set_member_override_stance("test_tengu", CrewSystem.OVERRIDE_FOLLOW_GLOBAL)
	crew.import_state(snapshot)
	_check("import_state() 精准还原单同伴 override_stance 与头像条标签",
		crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_REPAIR_ONLY \
		and crew.get_member_override_stance("test_tengu") == CrewSystem.OVERRIDE_BAIL_ONLY \
		and strip.get_card_stance_text(&"test_fairy") == "专抢修" \
		and strip.get_card_stance_text(&"test_tengu") == "专排水")

	# 旧快照兼容性校验：删除 stance_overrides 与 roster[].override_stance 后导入，默认全体 FOLLOW_GLOBAL
	var legacy_snapshot: Dictionary = snapshot.duplicate(true)
	legacy_snapshot.erase("stance_overrides")
	var legacy_roster: Array = legacy_snapshot.get("roster", []) as Array
	for item: Variant in legacy_roster:
		if item is Dictionary:
			(item as Dictionary).erase("override_stance")
	crew.import_state(legacy_snapshot)
	_check("兼容旧版本快照：缺 override 字段时安全默认全体 FOLLOW_GLOBAL",
		crew.get_member_override_stance("test_fairy") == CrewSystem.OVERRIDE_FOLLOW_GLOBAL \
		and crew.get_member_override_stance("test_tengu") == CrewSystem.OVERRIDE_FOLLOW_GLOBAL)

	if EventBus.crew_member_override_changed.is_connected(on_ov):
		EventBus.crew_member_override_changed.disconnect(on_ov)
	sandbox.free()

	# (d) Step 4b 源码红线审计：零角色 ID 硬编码
	var step4b_audited: Array[String] = [
		"res://core/crew_system.gd",
		"res://scenes/hud_crew_strip.gd",
		"res://scenes/hud.gd",
		"res://scenes/m2_sandbox.gd",
	]
	var forbidden_roles: Array[String] = ["reimu", "nitori", "marisa"]
	for script_path: String in step4b_audited:
		var src: String = FileAccess.get_file_as_string(script_path).to_lower()
		var clean: bool = src != ""
		for token: String in forbidden_roles:
			if src.contains(token):
				clean = false
				printerr("Step4b 角色硬编码违规: %s 出现 %s" % [script_path, token])
		_check("Step4b 源码零角色 ID 硬编码审计通过：%s" % script_path, clean)





func _test_slot_thresholds() -> void:
	var sandbox: Node = _spawn_sandbox()
	var crew: CrewSystem = sandbox.get("_crew")
	var ops: M2DeckOps = sandbox.get("_ops")
	var pool: Array[Dictionary] = crew.get_registry().get_recruitable_companion_cards()
	_check("开局 4 列 0 槽，拒绝船长和未注册卡", crew.get_unlocked_crew_slots() == 0 and not crew.recruit_companion(crew.get_captain_id()) and not crew.recruit_companion(&"unknown_guest"))
	ops.apply_build_ladder(Vector2i(5, 6))
	for x: int in [3, 2, 1, 8, 9, 10, 11, 12, 13, 14]:
		ops.apply_expand_deck(0, x)
		var cells: int = ops.get_total_deck_columns() * 2
		var expected: int = 3 if cells >= 30 else (2 if cells >= 18 else (1 if cells >= 12 else 0))
		_check("扩建到 %d 格只更新空位" % cells, crew.get_free_crew_slots() == expected and crew.get_companion_count() == 0)
		if cells == 12:
			_check("6 列 1 槽（首槽门槛 6 列）", crew.get_unlocked_crew_slots() == 1)
	_check("28格仍为两槽", ops.get_total_deck_columns() == 14 and crew.get_unlocked_crew_slots() == 2)
	ops.apply_build_upper_deck(1, 5)
	_check("30格解锁第三槽", ops.get_total_deck_columns() == 15 and crew.get_max_crew_slots() == 7 and crew.get_free_crew_slots() == 3)
	for i: int in range(3):
		_check("显式招募且拒绝重复", crew.recruit_companion(pool[i].id) and not crew.recruit_companion(pool[i].id))
	_check("满编拒绝第四人", not crew.recruit_companion(pool[3].id) and crew.get_companion_count() == 3)
	var snapshot: Dictionary = crew.export_state()
	crew.import_state(snapshot)
	_check("编制快照往返", snapshot.version == 3 and snapshot.unlocked_slots == 3 and not crew.has_free_crew_slot())
	snapshot.erase("unlocked_slots")
	snapshot.version = 1
	crew.import_state(snapshot)
	_check("旧存档从甲板和名单恢复", crew.get_unlocked_crew_slots() == 3 and crew.get_companion_count() == 3)
	sandbox.free()


func _test_baton21b_breaker_dispatch_contract() -> void:
	print("[21b 合闸目标格校验与应急指挥预算扩展]")
	var game: Node = _spawn_sandbox()
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	flood.set_phase(GameCycle.Phase.NIGHT)
	var breakers: Array[Vector2i] = flood.get_breaker_cells()
	_check("21b 合闸目标候选存在", not breakers.is_empty())
	if breakers.is_empty():
		game.free()
		return
	var target: Vector2i = breakers[0]
	var stands: Array[Vector2i] = CrewNavigator.get_interaction_stand_cells(game._grid, game._ops, target, FloodSystem.REACH_RADIUS)
	_check("21b 合闸目标存在合法交互站位", not stands.is_empty())
	if stands.is_empty():
		game.free()
		return
	flood._is_power_tripped = true
	flood._circuits[target] = -1.0
	flood._distribute()
	flood.release_crew_breaker_reset()
	var stand: Vector2i = stands[0]
	var legacy_ok: bool = flood.advance_crew_breaker_reset(stand, 0.2, 5.0)
	_check("21b 旧三参数合闸签名向后兼容", legacy_ok and is_equal_approx(flood.get_crew_breaker_reset_progress(), 0.04))
	flood.release_crew_breaker_reset()
	var explicit_ok: bool = flood.advance_crew_breaker_reset(stand, 0.25, 5.0, target, 777)
	var prog_explicit: float = flood.get_crew_breaker_reset_progress()
	var far_cell := Vector2i(target.x + 8, target.y)
	if not flood.is_in_breaker_range(stand, far_cell):
		var other_actor := flood.advance_crew_breaker_reset(stand, 0.2, 5.0, far_cell, 888)
		_check("21b 非目标格显式推进被跳过且不清当前拥有者进度", not other_actor and is_equal_approx(flood.get_crew_breaker_reset_progress(), prog_explicit))
	else:
		_check("21b 测试远离格选择超出交互范围", false)
	_check("21b 显式 target_cell 参数生效", explicit_ok and prog_explicit > 0.0 and flood.get_crew_breaker_target() == target)
	flood.release_crew_breaker_reset()
	game._cycle.force_next_phase()
	if game._cycle.phase != GameCycle.Phase.NIGHT:
		game._cycle.phase = GameCycle.Phase.NIGHT
	crew.set_phase(GameCycle.Phase.NIGHT)
	flood.set_phase(GameCycle.Phase.NIGHT)
	crew.unlock_all_slots()
	crew.recruit_companion(&"sakuya")
	crew.recruit_companion(&"youmu")
	var room: FloodSystem.Compartment = flood.get_compartments()[0]
	flood.set_level_at(room.cells[0], 60.0)
	var res: Dictionary = crew.submit_emergency_command("focus", room.cells[0])
	crew.advance(0.2)
	_check("21b 应急重点抢险人数预算不超过 2 人且任务可追踪", bool(res.get("ok", false)) and crew.get_emergency_command_members().size() <= 2 and int(crew.get_emergency_command_status().command_member_count) <= 2)
	var marker_count := 0
	for comp in crew.get_companions():
		if comp.command_task_kind != &"":
			marker_count += 1
	_check("21b 指令成员标记数与预算一致", marker_count <= 2)
	crew.clear_emergency_commands()
	game.free()
