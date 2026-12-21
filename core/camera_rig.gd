class_name CameraRig
extends Camera2D
## 视角控制器（M2 Step 3a）：安全区自动总览（OVERVIEW）与灵梦跟随（FOLLOW）双模式。
##
## 职责边界：
## - 只读取 GridModel 已建船体包络与 Player 只读位置，绝不改动任何逻辑或网格坐标。
## - 所有视野参数集中在 CAMERA_CONFIG，支持测试或外部通过 configure() 覆写。
## - HUD 位于独立 CanvasLayer，不受 Camera2D 缩放与平移影响。
## - 鼠标滚轮支持“指针锚点缩放（Zoom to Cursor）”；右键拖拽（>= 6px）用于平移视角，
##   右键轻点（< 6px）发 build_tool_cancel_requested 取消当前建造/删除工具，绝不执行删除；同时兼容中键拖拽。

enum Mode {
	OVERVIEW = 0,
	FOLLOW = 1,
}

const MODE_OVERVIEW: StringName = &"overview"
const MODE_FOLLOW: StringName = &"follow"
## 右键判定“拖拽平移”与“原地轻点取消”的屏幕位移阈值（像素）。
const RIGHT_DRAG_THRESHOLD_PX: float = 6.0

## 集中配置（可用 configure() 覆写测试参数）。
const CAMERA_CONFIG: Dictionary = {
	"min_zoom": 0.65,
	"auto_fit_min_zoom": 0.55,
	"max_zoom": 1.35,
	"overview_max_zoom": 1.0,
	"overview_padding_x": 0.0,
	## 外挂（船尾/船首）相对船体包围盒的左右外伸量与视口边缘最小留白；
	## 默认 0：未注入时两段式取景逐位退化为旧版单段公式。
	"ornament_overhang_left": 0.0,
	"ornament_overhang_right": 0.0,
	"viewport_edge_margin": 0.0,
	"follow_default_zoom": 1.10,
	"zoom_step": 0.10,
	"safe_margin_top": 80.0,
	"safe_margin_bottom": 80.0,
	"safe_margin_left": 16.0,
	"safe_margin_right": 16.0,
	"smooth_speed": 10.0,
	"pan_clamp_padding": 160.0,
	"follow_sea_margin": 192.0,
	## 深吃水底边安全留白：船体与龙骨整体下降时，镜头只下跟到船底仍高于该留白。
	"draft_bottom_reserve": 80.0,
	"draft_bottom_extent": 0.0,
}

var _config: Dictionary = CAMERA_CONFIG.duplicate(true)
var _grid: GridModel = null
var _player: Node2D = null
var _viewport_size_override: Vector2 = Vector2.ZERO

var _mode: int = Mode.OVERVIEW
var _pan_offset: Vector2 = Vector2.ZERO
var _has_manual_zoom: bool = false
var _manual_zoom: float = 1.0
var _is_panning: bool = false
var _right_pressed: bool = false
var _right_dragging: bool = false
var _right_press_pos: Vector2 = Vector2.ZERO
var _right_last_pos: Vector2 = Vector2.ZERO

var _target_position: Vector2 = Vector2.ZERO
var _target_zoom: float = 1.0
var _last_emitted_zoom: float = -1.0
var _signals_connected: bool = false
var _draft_dirty: bool = false


func _ready() -> void:
	enabled = true
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	position_smoothing_enabled = false
	if is_inside_tree():
		make_current()


func _exit_tree() -> void:
	_disconnect_signals()


## 绑定只读数据来源并对齐初始帧。
func setup(
	grid: GridModel,
	target_player: Node2D = null,
	viewport_size_override: Vector2 = Vector2.ZERO
) -> void:
	_grid = grid
	_player = target_player
	_viewport_size_override = viewport_size_override
	enabled = true
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	position_smoothing_enabled = false
	_connect_signals()
	if is_inside_tree():
		make_current()
	snap_to_target()
	EventBus.camera_mode_changed.emit(get_mode_name())
	_emit_zoom_if_needed(true)


## 覆写部分镜头参数（不污染默认常量 CAMERA_CONFIG）。
func configure(overrides: Dictionary) -> void:
	for key: Variant in overrides.keys():
		_config[key] = overrides[key]
	_recompute_target()


func get_config() -> Dictionary:
	return _config.duplicate(true)


func set_viewport_size_override(size: Vector2) -> void:
	_viewport_size_override = size
	_recompute_target()


func get_mode() -> int:
	return _mode


func get_mode_name() -> StringName:
	return MODE_FOLLOW if _mode == Mode.FOLLOW else MODE_OVERVIEW


## 切换视角模式（清空手动平移偏移与手动倍率并平滑过渡）。
func set_mode(new_mode: int) -> void:
	var clamped_mode: int = Mode.FOLLOW if new_mode == Mode.FOLLOW else Mode.OVERVIEW
	if _mode == clamped_mode:
		return
	_mode = clamped_mode
	_pan_offset = Vector2.ZERO
	_has_manual_zoom = false
	_is_panning = false
	_reset_right_drag_state()
	_recompute_target()
	EventBus.camera_mode_changed.emit(get_mode_name())
	EventBus.camera_zoom_changed.emit(_target_zoom)


func toggle_mode() -> void:
	set_mode(Mode.FOLLOW if _mode == Mode.OVERVIEW else Mode.OVERVIEW)


## 一键复位回当前模式的默认框选（清空平移与手动倍率）。
func reset_view() -> void:
	_pan_offset = Vector2.ZERO
	_has_manual_zoom = false
	_is_panning = false
	_reset_right_drag_state()
	_recompute_target()
	EventBus.camera_zoom_changed.emit(_target_zoom)


## 滚轮步进缩放（默认以视口中心为锚点，严格钳制在 [min_zoom, max_zoom]）。
func zoom_by(delta_zoom: float) -> void:
	var vp: Vector2 = _resolve_viewport_size()
	zoom_at_screen_delta(vp * 0.5, delta_zoom, vp)


## 以指定屏幕坐标为锚点按 zoom_step 步数缩放（Zoom to Cursor，无头可测纯接口）。
func zoom_at_screen_point(
	screen_pos: Vector2,
	delta_steps: int,
	viewport_size: Vector2 = Vector2.ZERO
) -> void:
	var step_val: float = float(_config["zoom_step"])
	zoom_at_screen_delta(screen_pos, float(delta_steps) * step_val, viewport_size)


## 以指定屏幕坐标为锚点按缩放增量缩放，补偿相机偏移使锚点世界坐标稳稳停留在光标下方。
func zoom_at_screen_delta(
	screen_pos: Vector2,
	delta_zoom: float,
	viewport_size: Vector2 = Vector2.ZERO
) -> void:
	var vp: Vector2 = _resolve_viewport_size(viewport_size)
	var min_z: float = float(_config["min_zoom"])
	var max_z: float = float(_config["max_zoom"])
	var base: float = _manual_zoom if _has_manual_zoom else _target_zoom
	var new_zoom: float = clampf(base + delta_zoom, min_z, max_z)
	if is_equal_approx(new_zoom, _target_zoom) and _has_manual_zoom:
		return

	var current_zoom: float = maxf(zoom.x, 0.01)
	var anchor_world: Vector2 = (screen_pos - vp * 0.5) / current_zoom + position

	_has_manual_zoom = true
	_manual_zoom = new_zoom
	_target_zoom = new_zoom

	var frame: Dictionary = compute_follow_frame(vp) if _mode == Mode.FOLLOW else compute_safe_overview_frame(Rect2(), vp)
	var base_center: Vector2 = frame["center"]
	var desired_center: Vector2 = anchor_world - (screen_pos - vp * 0.5) / maxf(new_zoom, 0.01)
	_pan_offset = desired_center - base_center
	_recompute_target(vp)
	EventBus.camera_zoom_changed.emit(_target_zoom)


## 设置手动缩放倍率（严格钳制在 [min_zoom, max_zoom]）。
func set_manual_zoom(zoom_value: float) -> void:
	var min_z: float = float(_config["min_zoom"])
	var max_z: float = float(_config["max_zoom"])
	_has_manual_zoom = true
	_manual_zoom = clampf(zoom_value, min_z, max_z)
	_recompute_target()
	EventBus.camera_zoom_changed.emit(_target_zoom)


## 按屏幕像素增量平移（鼠标中键拖拽），自动钳制在船体包围盒 + pan_clamp_padding 内。
func pan_by_screen_delta(screen_delta: Vector2) -> void:
	var active_zoom: float = maxf(zoom.x, 0.01)
	pan_by_world_delta(-screen_delta / active_zoom)


## 按世界像素增量平移，自动钳制在船体包围盒 + pan_clamp_padding 内。
func pan_by_world_delta(world_delta: Vector2) -> void:
	_pan_offset += world_delta
	_recompute_target()


func get_pan_offset() -> Vector2:
	return _pan_offset


func get_desired_position() -> Vector2:
	return _target_position


func get_target_zoom() -> float:
	return _target_zoom


## 船体吃水下降位移变化时由场景调用；下一帧重新计算安全框与底边约束。
func set_draft_offset(offset: float) -> void:
	if is_equal_approx(offset, draft_offset):
		return
	draft_offset = offset
	_draft_dirty = true


## 网格拓扑变化时刷新总览安全框（如果玩家没有手动锁定或处于总览模式）。
func on_hull_changed() -> void:
	if _mode == Mode.OVERVIEW:
		_has_manual_zoom = false
	_recompute_target()


## 扫描已建船体世界包围盒（覆盖所有已建甲板、龙骨、最外侧舷窗、顶檐、梯子、隔墙、平台与占格物体）。
var draft_offset := 0.0


func compute_hull_world_bounds() -> Rect2:
	if _grid == null:
		var vp: Vector2 = _resolve_viewport_size()
		return Rect2(Vector2.ZERO, vp)
	var min_x: int = _grid.width
	var max_x: int = -1
	var min_y: int = _grid.height
	var max_y: int = -_grid.top_extent - 1
	var found: bool = false
	for y: int in range(-_grid.top_extent, _grid.height):
		for x: int in range(_grid.width):
			var cell: Vector2i = Vector2i(x, y)
			if _grid.get_cell_type(cell) == GridModel.CellType.VOID \
					and not _grid.is_platform(cell) \
					and not _grid.is_cantilever(cell) \
					and not _grid.is_occupied(cell):
				continue
			found = true
			min_x = mini(min_x, x)
			max_x = maxi(max_x, x)
			min_y = mini(min_y, y)
			max_y = maxi(max_y, y)
	var cell_size: float = float(_grid.cell_size)
	if not found:
		return Rect2(
			Vector2.ZERO,
			Vector2(float(_grid.width) * cell_size, float(_grid.height) * cell_size)
		)
	return Rect2(
		Vector2(float(min_x) * cell_size, float(min_y) * cell_size),
		Vector2(float(max_x - min_x + 1) * cell_size, float(max_y - min_y + 1) * cell_size)
	)


## 扣除 HUD 安全区留白后的可用屏幕矩形。
func compute_safe_viewport_rect(viewport_size: Vector2 = Vector2.ZERO) -> Rect2:
	var vp: Vector2 = _resolve_viewport_size(viewport_size)
	var left: float = float(_config["safe_margin_left"])
	var top: float = float(_config["safe_margin_top"])
	var right: float = float(_config["safe_margin_right"])
	var bottom: float = float(_config["safe_margin_bottom"])
	return Rect2(
		Vector2(left, top),
		Vector2(maxf(vp.x - left - right, 1.0), maxf(vp.y - top - bottom, 1.0))
	)


## 纯数学计算 OVERVIEW 模式下使整艘船居中落入安全区所需的镜头中心与缩放倍率。
func compute_safe_overview_frame(
	hull_rect: Rect2 = Rect2(),
	viewport_size: Vector2 = Vector2.ZERO
) -> Dictionary:
	var hull: Rect2 = hull_rect
	if hull.size.x <= 0.0 or hull.size.y <= 0.0:
		hull = compute_hull_world_bounds()
	var vp: Vector2 = _resolve_viewport_size(viewport_size)
	var safe_rect: Rect2 = compute_safe_viewport_rect(vp)

	var raw_zoom: float = minf(
		safe_rect.size.x / maxf(hull.size.x + 2.0 * float(_config.overview_padding_x), 1.0),
		safe_rect.size.y / maxf(hull.size.y, 1.0)
	)
	var auto_min: float = float(_config["auto_fit_min_zoom"])
	var overview_max: float = float(_config["overview_max_zoom"])
	var target_zoom: float = clampf(raw_zoom, auto_min, overview_max)

	var safe_center_screen: Vector2 = safe_rect.position + safe_rect.size * 0.5
	var delta_screen: Vector2 = safe_center_screen - vp * 0.5
	var hull_center: Vector2 = hull.position + hull.size * 0.5
	# 第二段：外挂包络。船首/船尾贴图超出 hull 包围盒时，按“船体 + 左右外伸”总宽
	# 复核可用视口宽度并居中；外伸量不对称时同步平移中心。结果不低于 auto_min（0.55）。
	var overhang_left: float = float(_config.get("ornament_overhang_left", 0.0))
	var overhang_right: float = float(_config.get("ornament_overhang_right", 0.0))
	var overhang_total: float = overhang_left + overhang_right
	if overhang_total > 0.0:
		var vis_w: float = hull.size.x + overhang_total
		var edge_margin: float = maxf(float(_config.get("viewport_edge_margin", 0.0)), 0.0)
		var avail: float = maxf(vp.x - 2.0 * edge_margin, 1.0)
		if vis_w * target_zoom > avail:
			target_zoom = clampf(avail / maxf(vis_w, 1.0), auto_min, overview_max)
		hull_center.x += (overhang_right - overhang_left) * 0.5
	var target_center: Vector2 = hull_center - delta_screen / maxf(target_zoom, 0.01)
	target_center = _clamp_bottom_safety(target_center, target_zoom, hull, vp)

	return {
		"center": target_center,
		"zoom": target_zoom,
		"hull_rect": hull,
		"safe_rect": safe_rect,
		"viewport_size": vp,
	}


## 计算 FOLLOW 模式下的目标镜头中心与缩放倍率（带软边界防大块空海）。
func compute_follow_frame(viewport_size: Vector2 = Vector2.ZERO) -> Dictionary:
	var hull: Rect2 = compute_hull_world_bounds()
	var vp: Vector2 = _resolve_viewport_size(viewport_size)
	var safe_rect: Rect2 = compute_safe_viewport_rect(vp)

	var min_z: float = float(_config["min_zoom"])
	var max_z: float = float(_config["max_zoom"])
	var default_follow_z: float = clampf(float(_config["follow_default_zoom"]), min_z, max_z)
	var target_zoom: float = clampf(_manual_zoom, min_z, max_z) if _has_manual_zoom else default_follow_z

	var focus_world: Vector2 = hull.position + hull.size * 0.5
	if _player != null and is_instance_valid(_player):
		var half_body: Vector2 = Vector2.ZERO
		if _grid != null:
			half_body = Vector2(
				float(_grid.cell_size) * Player.BODY_RATIO.x * 0.5,
				float(_grid.cell_size) * Player.BODY_RATIO.y * 0.5
			)
		var player_pos: Vector2 = _player.global_position - Vector2(0, draft_offset) if _player.is_inside_tree() else _player.position
		focus_world = player_pos + half_body

	var safe_center_screen: Vector2 = safe_rect.position + safe_rect.size * 0.5
	var delta_screen: Vector2 = safe_center_screen - vp * 0.5
	var desired_center: Vector2 = focus_world - delta_screen / maxf(target_zoom, 0.01)

	var sea_margin: float = float(_config["follow_sea_margin"])
	var sea_rect: Rect2 = hull.grow(sea_margin)
	var half_view_w: float = (vp.x * 0.5) / maxf(target_zoom, 0.01)
	var half_view_h: float = (vp.y * 0.5) / maxf(target_zoom, 0.01)

	var min_cx: float = sea_rect.position.x + half_view_w
	var max_cx: float = sea_rect.end.x - half_view_w
	if min_cx <= max_cx:
		desired_center.x = clampf(desired_center.x, min_cx, max_cx)
	else:
		desired_center.x = (sea_rect.position.x + sea_rect.end.x) * 0.5 - delta_screen.x / maxf(target_zoom, 0.01)

	var min_cy: float = sea_rect.position.y + half_view_h
	var max_cy: float = sea_rect.end.y - half_view_h
	if min_cy <= max_cy:
		desired_center.y = clampf(desired_center.y, min_cy, max_cy)
	else:
		desired_center.y = (sea_rect.position.y + sea_rect.end.y) * 0.5 - delta_screen.y / maxf(target_zoom, 0.01)
	desired_center = _clamp_bottom_safety(desired_center, target_zoom, hull, vp)

	return {
		"center": desired_center,
		"zoom": target_zoom,
		"hull_rect": hull,
		"safe_rect": safe_rect,
		"viewport_size": vp,
	}


## 底边安全：深吃水时船体父节点整体向下位移，镜头同步下跟，
## 保证 1 楼地板、底层船员与龙骨仍停留在底部工具栏之上。
func _clamp_bottom_safety(center: Vector2, zoom_value: float, hull: Rect2, vp: Vector2) -> Vector2:
	if draft_offset <= 0.001:
		return center
	var reserve: float = maxf(float(_config.get("draft_bottom_reserve", 80.0)), 0.0)
	var extent: float = maxf(float(_config.get("draft_bottom_extent", 0.0)), 0.0)
	var safe_zoom: float = maxf(zoom_value, 0.01)
	var required_y: float = hull.end.y + draft_offset + extent - vp.y * 0.5 / safe_zoom + reserve / safe_zoom
	if center.y < required_y:
		center.y = required_y
	return center


## 立即瞬移对齐目标中心与缩放（用于首帧初始化与无头自检）。
func snap_to_target() -> void:
	_recompute_target()
	_draft_dirty = false
	position = _target_position
	zoom = Vector2(_target_zoom, _target_zoom)
	if is_inside_tree():
		force_update_scroll()
	_emit_zoom_if_needed()


## 推进平滑插值（由 _process 驱动，也可在无头自检里手动步进）。
## 使用倒数缩放 1/z 与位置同权线性插值，确保指针锚点缩放过渡全程零抖动。
func step(delta: float) -> void:
	if _mode == Mode.FOLLOW or _draft_dirty:
		_recompute_target()
		_draft_dirty = false
	var smooth: float = maxf(float(_config["smooth_speed"]), 0.01)
	var weight: float = 1.0 - exp(-smooth * maxf(delta, 0.0))
	position = position.lerp(_target_position, weight)
	var inv_cur: float = 1.0 / maxf(zoom.x, 0.01)
	var inv_dst: float = 1.0 / maxf(_target_zoom, 0.01)
	var inv_next: float = lerpf(inv_cur, inv_dst, weight)
	var next_zoom: float = 1.0 / maxf(inv_next, 0.001)
	zoom = Vector2(next_zoom, next_zoom)
	_emit_zoom_if_needed()


## 世界坐标 → 当前镜头下的屏幕（视口）坐标。
func world_to_screen(world_point: Vector2, viewport_size: Vector2 = Vector2.ZERO) -> Vector2:
	var vp: Vector2 = _resolve_viewport_size(viewport_size)
	return (world_point - position) * zoom.x + vp * 0.5


## 屏幕（视口）坐标 → 当前镜头逆变换后的世界坐标。
func screen_to_world(screen_point: Vector2, viewport_size: Vector2 = Vector2.ZERO) -> Vector2:
	var vp: Vector2 = _resolve_viewport_size(viewport_size)
	return (screen_point - vp * 0.5) / maxf(zoom.x, 0.01) + position


## 当前镜头可见的世界矩形（供背景浮世绘海面铺满校验与自检）。
func get_visible_world_rect(viewport_size: Vector2 = Vector2.ZERO) -> Rect2:
	var vp: Vector2 = _resolve_viewport_size(viewport_size)
	var size_world: Vector2 = vp / maxf(zoom.x, 0.01)
	return Rect2(position - size_world * 0.5, size_world)


func _process(delta: float) -> void:
	step(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_TAB:
				toggle_mode()
				_mark_input_handled()
				return
			if key_event.keycode == KEY_HOME:
				reset_view()
				_mark_input_handled()
				return
		return

	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP and mouse_event.pressed:
			zoom_at_screen_point(mouse_event.position, 1)
			_mark_input_handled()
			return
		if mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse_event.pressed:
			zoom_at_screen_point(mouse_event.position, -1)
			_mark_input_handled()
			return
		if mouse_event.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mouse_event.pressed
			_mark_input_handled()
			return
		if mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			if mouse_event.pressed:
				_right_pressed = true
				_right_dragging = false
				_right_press_pos = mouse_event.position
				_right_last_pos = mouse_event.position
				_mark_input_handled()
			elif _right_pressed:
				var was_dragging: bool = _right_dragging or mouse_event.position.distance_to(_right_press_pos) > RIGHT_DRAG_THRESHOLD_PX
				_reset_right_drag_state()
				_mark_input_handled()
				if not was_dragging:
					# 先发出空手态右键拆除请求，再发出取消工具请求：
					# 持工具时拆除处理器会因 mode!=NONE 自行忽略，随后取消工具；空手时直接拆除。
					EventBus.build_context_remove_requested.emit(mouse_event.position)
					EventBus.build_tool_cancel_requested.emit()
			return
		# 鼠标左键完整保留给建造 / 删除交互层。
		return

	if event is InputEventMouseMotion:
		var motion_event: InputEventMouseMotion = event
		if _is_panning:
			pan_by_screen_delta(motion_event.relative)
			_mark_input_handled()
			return
		if _right_pressed:
			var step_delta: Vector2 = motion_event.position - _right_last_pos
			if step_delta.is_zero_approx() and not motion_event.relative.is_zero_approx():
				step_delta = motion_event.relative
			_right_last_pos = motion_event.position
			var displacement: float = motion_event.position.distance_to(_right_press_pos)
			if not _right_dragging and displacement > RIGHT_DRAG_THRESHOLD_PX:
				_right_dragging = true
			if _right_dragging:
				pan_by_screen_delta(step_delta)
				_mark_input_handled()
			return


func _reset_right_drag_state() -> void:
	_right_pressed = false
	_right_dragging = false


func is_right_dragging() -> bool:
	return _right_dragging


func _mark_input_handled() -> void:
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _recompute_target(viewport_size: Vector2 = Vector2.ZERO) -> void:
	var vp: Vector2 = _resolve_viewport_size(viewport_size)
	var frame: Dictionary
	if _mode == Mode.FOLLOW:
		frame = compute_follow_frame(vp)
	else:
		frame = compute_safe_overview_frame(Rect2(), vp)
	var base_center: Vector2 = frame["center"]
	var base_zoom: float = float(frame["zoom"])
	if _has_manual_zoom:
		var min_z: float = float(_config["min_zoom"])
		var max_z: float = float(_config["max_zoom"])
		_target_zoom = clampf(_manual_zoom, min_z, max_z)
	else:
		_target_zoom = base_zoom

	var hull: Rect2 = frame["hull_rect"]
	var pad: float = float(_config["pan_clamp_padding"])
	var clamp_rect: Rect2 = hull.grow(pad)
	var desired: Vector2 = base_center + _pan_offset
	var clamped: Vector2 = Vector2(
		clampf(desired.x, clamp_rect.position.x, clamp_rect.end.x),
		clampf(desired.y, clamp_rect.position.y, clamp_rect.end.y)
	)
	_pan_offset = clamped - base_center
	_target_position = clamped


func _resolve_viewport_size(explicit_size: Vector2 = Vector2.ZERO) -> Vector2:
	if explicit_size.x > 0.0 and explicit_size.y > 0.0:
		return explicit_size
	if _viewport_size_override.x > 0.0 and _viewport_size_override.y > 0.0:
		return _viewport_size_override
	if is_inside_tree():
		var rect_size: Vector2 = get_viewport_rect().size
		if rect_size.x > 0.0 and rect_size.y > 0.0:
			return rect_size
	return Vector2(1280.0, 720.0)


func _emit_zoom_if_needed(force: bool = false) -> void:
	if force or absf(zoom.x - _last_emitted_zoom) >= 0.002:
		_last_emitted_zoom = zoom.x
		EventBus.camera_zoom_changed.emit(zoom.x)


func _on_grid_changed() -> void:
	on_hull_changed()


func _on_camera_mode_toggle_requested() -> void:
	toggle_mode()


func _connect_signals() -> void:
	if _signals_connected:
		return
	_signals_connected = true
	if not EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.connect(_on_grid_changed)
	if not EventBus.camera_mode_toggle_requested.is_connected(_on_camera_mode_toggle_requested):
		EventBus.camera_mode_toggle_requested.connect(_on_camera_mode_toggle_requested)


func _disconnect_signals() -> void:
	if not _signals_connected:
		return
	_signals_connected = false
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)
	if EventBus.camera_mode_toggle_requested.is_connected(_on_camera_mode_toggle_requested):
		EventBus.camera_mode_toggle_requested.disconnect(_on_camera_mode_toggle_requested)
