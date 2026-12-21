class_name BuildController
extends Node

const HullReach = preload("res://core/hull_reachability.gd")
## 建造交互：M1 的家具放置/拆除 + M2 的动态扩建（横向扩建 / 架梯 / 楼板 / 薄墙 /
## 加盖上层 / 高架平台）与白昼无损拆除。
##
## 职责边界：
## - 只在 GameCycle.Phase.DAY 生效；黑夜禁止建造与拆除，也不扣废料。
## - 放置前一律走合法性校验；非法时不改数据，只广播 placement_rejected。
## - 废料扣付与返还都交给 ScrapEconomy，本类只做校验与编排。
## - 放置 / 拆除后广播 block_placed / block_removed 与 grid_changed，视觉层自己订阅刷新。

enum BuildMode {
	## 放置 1×1 / 2×1 / 2×2 家具（M1 行为）。
	FURNITURE = 0,
	## M2：同层横向扩建甲板 1×2。
	EXPAND_DECK = 1,
	## M2：架设梯子 1×1。
	BUILD_LADDER = 2,
	## M2：加盖上层甲板 1×2。
	BUILD_UPPER = 3,
	## M2：白昼拆除模式（家具 100% 返还，扩建甲板 80% 返还）。
	REMOVE = 4,
	## M2 Step 1.7：切换层间楼板。
	TOGGLE_FLOOR = 5,
	## M2 Step 1.7：铺设高架平台 1×1。
	BUILD_PLATFORM = 6,
	## M2：在两列之间安装整层水密隔墙。
	BUILD_PARTITION = 7,
	## 3a-fix：默认无工具态（右键轻点或再次按 X 退出工具）。
	NONE = 8,
	## M4：和风悬造挑台（船舷外侧水平外挑，完全排除在室内分舱之外）。
	CANTILEVER = 9,
}

## 悬停预览框的三种语义状态。
enum PreviewState {
	## 位置与结构合法，且当前废料 >= 建造成本。
	OK = 0,
	## 位置与结构完全合法，但当前废料不足。
	NO_SCRAP = 1,
	## 结构违规、越界或被占用。
	BAD = 2,
}

const SELECTION_KEYS: Array = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
static var selection_ids: Array = ConfigLoader.load_dict("res://data/m2_config.json")["build"]["normal_toolbar"].map(func(id: String) -> StringName: return StringName(id))
## 建造工具的快捷键（白昼专用；主角移动键只在黑夜生效，互不冲突）。
const TOOL_KEYS: Array = [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y, KEY_X, KEY_B]
const TOOL_MODES: Array = [
	BuildMode.EXPAND_DECK,
	BuildMode.BUILD_LADDER,
	BuildMode.BUILD_UPPER,
	BuildMode.TOGGLE_FLOOR,
	BuildMode.BUILD_PLATFORM,
	BuildMode.BUILD_PARTITION,
	BuildMode.REMOVE,
	BuildMode.CANTILEVER,
]
const TOOL_KEY_LABELS: Array = ["Q", "W", "E", "R", "T", "Y", "X", "B"]
const OK: StringName = &"ok"
const REASON_NO_SCRAP: StringName = &"not_enough_scrap"
const REASON_NO_SPIRIT_JADE: StringName = &"not_enough_spirit_jade"
const REASON_MAX_PER_SHIP: StringName = &"max_per_ship_reached"
const REASON_FLAG_LOCKED: StringName = &"required_flag_locked"
const REASON_ACTOR_STANDING: StringName = &"actor_standing_here"
const REASON_COMPARTMENT_HAS_PUMP: StringName = &"compartment_has_pump"
## 耗电设施预览：船上无运行电源或悬停格未被供电覆盖时的直白提示。
const POWER_WARNING_NO_COVERAGE: String = "当前无供电覆盖，需先在附近建造配电箱"

var _grid: GridModel = null
var _view: GridView = null
var _catalog: Dictionary = {}
var _selected_id: StringName = &""
var _enabled: bool = false

## M2 扩展（未接入时保持纯 M1 行为）。
var _ops: M2DeckOps = null
var _economy: ScrapEconomy = null
var _flood: FloodSystem = null
var _event_system: EventSystem = null
var _furniture_meta: Dictionary = {}
var _mode: int = BuildMode.FURNITURE
## 主角当前所在格（M2：禁止把地面实体盖在角色脚下）。
var _actor_cell: Vector2i = Vector2i(-1, -1)
## 已经退过款的甲板段 id：按列键严格只退一次，杜绝 1×2 上下两格各退一次。
var _refunded_segment_ids: Dictionary = {}
## 上一次广播出去的预览状态键：状态没变就不重复广播。
var _last_preview_key: String = ""
## 上一次广播出去的可达性预警文本。
var _last_access_warning: String = ""
## 是否已收到过鼠标移动（避免无头自检无鼠标悬停时因镜头信号触发多余预览广播）。
var _has_mouse_hover: bool = false
## 无 CameraRig 独立单测时的右键轻点回退判定状态。
var _fallback_right_pressed: bool = false
var _fallback_right_dragged: bool = false
var _fallback_right_press_pos: Vector2 = Vector2.ZERO
## 3a-undo 白昼原子撤销栈（未绑定时不启用撤销入栈，保持旧单测零干扰）。
var _undo_stack: BuildUndoStack = null


## 绑定网格、视图与方块目录。
func setup(grid: GridModel, view: GridView, catalog: Dictionary) -> void:
	_grid = grid
	_grid.block_rules = catalog
	_view = view
	_catalog = catalog

	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.grid_changed.connect(_on_grid_changed)
	EventBus.build_mode_changed.connect(_on_build_mode_changed)
	EventBus.block_selection_requested.connect(_on_selection_requested)
	EventBus.player_cell_changed.connect(_on_player_cell_changed)
	EventBus.furniture_crushed.connect(_on_furniture_crushed)
	EventBus.camera_mode_changed.connect(_on_camera_changed)
	EventBus.camera_zoom_changed.connect(_on_camera_changed)
	EventBus.build_tool_cancel_requested.connect(_on_build_tool_cancel_requested)
	EventBus.build_context_remove_requested.connect(_on_build_context_remove_requested)

	if _catalog.is_empty():
		push_error("BuildController: 方块目录为空，无法建造")
		return
	reload_furniture_meta()
	for id: StringName in selection_ids:
		var card: BlockDefinition = _catalog.get(id)
		if card != null and not card.hide_from_build_bar and card.build_tab == "normal":
			select_block(id)
			return
	set_mode(BuildMode.NONE)


## 绑定事件引擎主板（用于校验 required_flag 限定家具解锁门控）。
func bind_event_system(event_system: EventSystem) -> void:
	_event_system = event_system


func reload_furniture_meta(path: String = ConfigLoader.BLOCKS_DATA_PATH) -> void:
	_furniture_meta.clear()
	var data: Dictionary = BlockCatalog.furniture_data(path)
	for list_key: String in ["blocks", "milestone_blocks"]:
		var raw_blocks: Variant = data.get(list_key, [])
		if raw_blocks is Array:
			for entry_var: Variant in raw_blocks as Array:
				if entry_var is Dictionary:
					register_block_meta(entry_var as Dictionary)


var crew: CrewSystem
## 由沙盒显式绑定的主角实体（用于白昼实体放置后的防卡死移位；未绑定则回退 _actor_cell）。
var player: Player = null


func register_block_meta(entry: Dictionary) -> void:
	var id_str: String = str(entry.get("id", "")).strip_edges()
	if id_str == "":
		return
	var bid: StringName = StringName(id_str)
	if _ops != null:
		_ops.register_furniture_cost(bid, maxi(int(entry.get("cost", 0)), 0))
	_furniture_meta[bid] = {
		"owner": BlockCatalog.owner(entry),
		"limit_group": StringName(entry.get("limit_group", id_str)),
		"cost": maxi(int(entry.get("cost", 0)), 0),
		"spirit_jade_cost": maxi(int(entry.get("spirit_jade_cost", 0)), 0),
		"max_per_ship": maxi(int(entry.get("max_per_ship", entry.get("max_count", 0))), 0),
		"required_flag": str(entry.get("required_flag", "")).strip_edges(),
	}


func get_block_meta(block_id: StringName) -> Dictionary:
	return (_furniture_meta.get(block_id, {}) as Dictionary).duplicate(true)


func get_furniture_jade_cost(block_id: StringName) -> int:
	return int((_furniture_meta.get(block_id, {}) as Dictionary).get("spirit_jade_cost", 0))


func is_furniture_flag_unlocked(block_id: StringName) -> bool:
	var owner := StringName(_furniture_meta.get(block_id, {}).get("owner", ""))
	if owner != &"" and (crew == null or not crew.is_onboard(owner)):
		return false
	var req_flag: String = str((_furniture_meta.get(block_id, {}) as Dictionary).get("required_flag", "")).strip_edges()
	if req_flag == "":
		return true
	return _event_system != null and _event_system.has_flag(req_flag)


func _count_placed_block(block_id: StringName) -> int:
	if _grid == null:
		return 0
	var group: StringName = _furniture_meta.get(block_id, {}).get("limit_group", block_id)
	var total := 0
	for occupant: GridModel.Occupant in _grid.get_all_occupants():
		var other: StringName = _furniture_meta.get(occupant.block_type, {}).get("limit_group", occupant.block_type)
		if other == group:
			total += 1
	return total


## 接入 M2 的甲板算法规与废料经济。
func setup_m2(ops: M2DeckOps, economy: ScrapEconomy) -> void:
	_ops = ops
	_economy = economy
	for id: StringName in _furniture_meta:
		_ops.register_furniture_cost(id, _furniture_meta[id].cost)
	# 视图按列独立判定船体内部：两座独立塔楼之间不再渲染出幽灵密室。
	if _view != null:
		_view.bind_deck_ops(ops)


## 显式绑定水电核心（可选；未调用时从视图或父节点自动解析）。
func bind_flood_system(flood: FloodSystem) -> void:
	_flood = flood
	if flood != null:
		flood.bind_catalog(_catalog)


## 绑定白昼建造原子撤销栈。
func bind_undo_stack(stack: BuildUndoStack) -> void:
	_undo_stack = stack


func get_undo_stack() -> BuildUndoStack:
	return _undo_stack


## 统一撤销入口（HUD 可视化按钮与 Ctrl+Z 共用）。
func request_undo() -> bool:
	if not _enabled or _undo_stack == null:
		return false
	var had_power := _flood != null and not _flood.get_sources().is_empty()
	var restored := _undo_stack.undo()
	if restored and had_power and _flood.get_sources().is_empty():
		warn_if_no_power()
	return restored


func export_refunded_segment_ids() -> Dictionary:
	return _refunded_segment_ids.duplicate(true)


func restore_refunded_segment_ids(data: Dictionary) -> void:
	_refunded_segment_ids.clear()
	for key: Variant in data.keys():
		_refunded_segment_ids[int(key)] = true


## 撤销恢复后仅更新视图预览位置（不覆盖 HUD 轻提示）。
func refresh_preview_after_undo() -> void:
	if _view == null or _grid == null:
		return
	if _mode == BuildMode.NONE or not _has_mouse_hover:
		_view.hide_preview()
		return
	_update_preview_at_cell(_mouse_cell())


func _resolve_flood_system() -> FloodSystem:
	if _flood != null:
		return _flood
	if _view != null:
		var view_flood: Variant = _view.get("_flood")
		if view_flood is FloodSystem:
			_flood = view_flood as FloodSystem
			return _flood
	var parent: Node = get_parent()
	if parent != null:
		var parent_flood: Variant = parent.get("_flood")
		if parent_flood is FloodSystem:
			_flood = parent_flood as FloodSystem
			return _flood
	return null


## 由场景在启动时告知当前阶段；阶段切换时也会自动调用。
func set_phase(new_phase: int) -> void:
	_enabled = new_phase == GameCycle.Phase.DAY
	if _undo_stack != null:
		_undo_stack.set_phase(new_phase)
	if not _enabled:
		var had_tool: bool = _mode != BuildMode.NONE or _selected_id != &""
		_mode = BuildMode.NONE
		_selected_id = &""
		if had_tool:
			EventBus.block_selection_changed.emit(&"")
			EventBus.build_mode_changed.emit(BuildMode.NONE)
		if _view != null:
			_view.hide_preview()
			_view.set_highlight_cells([])
		_emit_preview(PreviewState.OK, Vector2i(-1, -1), OK, M2DeckOps.DETAIL_NONE)


## 切换建造模式。工具栏通过 EventBus.build_mode_changed 也能触发。
func set_mode(mode: int) -> void:
	_mode = mode
	if mode == BuildMode.NONE:
		_selected_id = &""
		EventBus.block_selection_changed.emit(&"")
		if _view != null:
			_view.hide_preview()
	EventBus.build_mode_changed.emit(mode)


## 取消当前选中的建造/删除工具，切回无工具态。
func cancel_tool() -> void:
	set_mode(BuildMode.NONE)
	_emit_preview(PreviewState.OK, Vector2i(-1, -1), OK, M2DeckOps.DETAIL_NONE)


func get_mode() -> int:
	return _mode


## 当前选中的方块 id。
func get_selected_id() -> StringName:
	return _selected_id


var stroke := preload("res://scenes/build_stroke.gd").new()


func _unhandled_input(event: InputEvent) -> void:
	if not _enabled or _grid == null or _view == null:
		return

	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_Z and (key_event.ctrl_pressed or key_event.meta_pressed) and not key_event.alt_pressed:
				request_undo()
				if is_inside_tree() and get_viewport() != null:
					get_viewport().set_input_as_handled()
				return
			if not key_event.ctrl_pressed and not key_event.meta_pressed and not key_event.alt_pressed:
				_handle_key(key_event.keycode)
		return

	if event is InputEventMouseMotion:
		var motion_event: InputEventMouseMotion = event
		_has_mouse_hover = true
		if _fallback_right_pressed:
			if motion_event.position.distance_to(_fallback_right_press_pos) > CameraRig.RIGHT_DRAG_THRESHOLD_PX:
				_fallback_right_dragged = true
		var picked: Dictionary = _pick_target_explicit(motion_event.position)
		var hover: Vector2i = picked["cell"] as Vector2i
		var hover_edge: StringName = picked["edge"] as StringName
		if not (motion_event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			stroke.clear()
		if stroke.visited.is_empty() or stroke.visited.has(hover):
			_update_preview_at_cell(hover, hover_edge)
		stroke.extend_to(hover, _paint_cell)
		return

	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			stroke.clear()
			if not mouse_event.pressed:
				return
			var picked_click: Dictionary = _pick_target_explicit(mouse_event.position)
			var cell: Vector2i = picked_click["cell"] as Vector2i
			var click_edge: StringName = picked_click["edge"] as StringName
			_update_preview_at_cell(cell, click_edge)
			var card := preview_card()
			if (_mode in TOOL_MODES and _mode not in [BuildMode.REMOVE, BuildMode.TOGGLE_FLOOR, BuildMode.BUILD_PARTITION]) or (card != null and card.traits.has("passive_sponge")):
				stroke.begin(cell)
			_build_at(cell, click_edge)
			return
		# 鼠标右键彻底不再承担删除操作；无 CameraRig 时回退处理轻点取消工具。
		if mouse_event.button_index == MOUSE_BUTTON_RIGHT and not _has_active_camera_rig():
			if mouse_event.pressed:
				_fallback_right_pressed = true
				_fallback_right_dragged = false
				_fallback_right_press_pos = mouse_event.position
			elif _fallback_right_pressed:
				var was_dragged: bool = _fallback_right_dragged or mouse_event.position.distance_to(_fallback_right_press_pos) > CameraRig.RIGHT_DRAG_THRESHOLD_PX
				_fallback_right_pressed = false
				_fallback_right_dragged = false
				if not was_dragged:
					if _mode != BuildMode.NONE:
						cancel_tool()
					else:
						_try_context_remove_at_screen(mouse_event.position)


func _paint_cell(cell: Vector2i) -> void:
	if _mode == BuildMode.BUILD_PLATFORM and _grid.is_platform(_ops.platform_target(cell)):
		return
	var edge: StringName = _picked_removal_edge(cell) if _mode == BuildMode.REMOVE else &""
	_update_preview_at_cell(cell, edge)
	if get_preview_state(cell, edge).state == PreviewState.OK:
		_build_at(cell, edge)


func _has_active_camera_rig() -> bool:
	if not is_inside_tree():
		return false
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	return vp.get_camera_2d() is CameraRig


## 按当前模式在目标格执行建造（NONE 无工具态不执行任何放置或拆除）。
func _build_at(cell: Vector2i, picked_edge: StringName = &"") -> void:
	match _mode:
		BuildMode.NONE:
			return
		BuildMode.EXPAND_DECK:
			_try_expand_deck(cell)
		BuildMode.BUILD_LADDER:
			_try_build_ladder(cell)
		BuildMode.BUILD_UPPER:
			_try_build_upper_deck(cell)
		BuildMode.TOGGLE_FLOOR:
			_try_toggle_floor(cell)
		BuildMode.BUILD_PLATFORM:
			_try_build_platform(cell)
		BuildMode.CANTILEVER:
			_try_build_cantilever(cell)
		BuildMode.BUILD_PARTITION:
			_try_build_partition(cell)
		BuildMode.REMOVE:
			if _ops != null:
				_try_remove_m2(cell, picked_edge)
			else:
				remove_at(cell)
		_:
			place_at(cell)


func _handle_key(keycode: Key) -> void:
	var index: int = SELECTION_KEYS.find(keycode)
	if index >= 0:
		set_mode(BuildMode.FURNITURE)
		select_block(selection_ids[index])
		return
	if keycode == KEY_X:
		if _mode == BuildMode.REMOVE:
			cancel_tool()
		else:
			set_mode(BuildMode.REMOVE)
		return
	var tool_index: int = TOOL_KEYS.find(keycode)
	if tool_index >= 0:
		set_mode(int(TOOL_MODES[tool_index]))


## 切换当前选中的方块。返回是否切换成功。
func select_block(block_id: StringName) -> bool:
	if not _catalog.has(block_id):
		push_warning("BuildController: 未知方块 %s" % block_id)
		return false
	stroke.clear()
	_selected_id = block_id
	EventBus.block_selection_changed.emit(_selected_id)
	if _enabled:
		_update_preview()
	elif _view != null:
		_view.hide_preview()
	return true


func definition_for(id: StringName) -> BlockDefinition:
	return _catalog.get(id)


func _current_definition() -> BlockDefinition:
	if not _catalog.has(_selected_id):
		return null
	return _catalog[_selected_id] as BlockDefinition


## 鼠标所在格。统一走 GridView.screen_to_grid()，
## 交互层不持有任何窗口像素偏移，后续挂 Camera2D 平移 / 缩放零返工。
var _remove_edge_cell := Vector2i(-1, -1)
var _remove_edge_kind: StringName


func pick_target(point: Vector2) -> Vector2i:
	return _pick_target_explicit(point)["cell"] as Vector2i


## 统一拾取入口：显式返回 {cell, edge}。悬停、预览、点击共用同一份拾取语义，
## 内部薄墙命中后直接携带 REMOVE_PARTITION，禁止再降级为普通甲板拆除判定。
func _pick_target_explicit(point: Vector2) -> Dictionary:
	var local := _view.viewport_point_to_local(point)
	var cell := _grid.world_to_cell(local)
	_remove_edge_kind = &""
	if _ops == null:
		return {"cell": cell, "edge": &""}
	if _mode == BuildMode.BUILD_LADDER:
		return {"cell": _ops.ladder_head(cell), "edge": &""}
	if _mode == BuildMode.BUILD_PLATFORM:
		return {"cell": cell, "edge": &""}
	if _mode == BuildMode.TOGGLE_FLOOR:
		var floor_cursor: Vector2i = cell if cell == _grid.floor_cell(cell) else cell + Vector2i.UP
		return {"cell": floor_cursor, "edge": &""}
	if _mode == BuildMode.BUILD_PARTITION:
		var local_x_part := local.x / float(_grid.cell_size) - cell.x
		var seam_part := _grid.floor_cell(cell) + Vector2i(int(local_x_part >= 0.5), 0)
		return {"cell": seam_part, "edge": &""}
	if _mode == BuildMode.REMOVE:
		return _pick_removal_target(point)
	return {"cell": cell, "edge": &""}


## 拆除模式显式拾取：按鼠标到最近竖直接缝与水平接缝的距离判定，
## 距离优先、等距优先薄墙；薄墙命中使用 floor_cell 归一化上下两格并检查 has_v_edge/bulkheads。
func _pick_removal_target(point: Vector2) -> Dictionary:
	var local := _view.viewport_point_to_local(point)
	var cell := _grid.world_to_cell(local)
	_remove_edge_cell = Vector2i(-1, -1)
	_remove_edge_kind = &""
	if _ops == null or _grid == null:
		return {"cell": cell, "edge": &""}
	var cs: float = float(_grid.cell_size)
	var local_x_cells: float = local.x / cs
	var local_y_cells: float = local.y / cs
	var frac_x: float = local_x_cells - float(cell.x)
	var seam: Vector2i = _grid.floor_cell(cell) + Vector2i(int(frac_x >= 0.5), 0)
	var wall_tolerance: float = maxf(0.25, (CabinEdgesView.THICKNESS * 0.5 + 6.0) / maxf(cs, 1.0))
	var dx_wall: float = absf(local_x_cells - float(seam.x))
	var wall_hit: bool = dx_wall <= wall_tolerance and _grid.has_v_edge(seam) and _grid.bulkheads.has(seam)
	var line_y: int = roundi(local_y_cells)
	var horizontal := Vector2i(cell.x, line_y - 1)
	var dy_horiz: float = absf(local_y_cells - float(line_y))
	var horizontal_edge: StringName = &""
	if dy_horiz <= wall_tolerance:
		if _grid.is_platform(horizontal):
			horizontal_edge = M2DeckOps.REMOVE_PLATFORM
		elif _grid.has_h_edge(horizontal) and not _grid.open_floors.has(horizontal):
			horizontal_edge = M2DeckOps.REMOVE_FLOOR
	var horizontal_hit: bool = horizontal_edge != &""
	# 水平与竖直接缝交叉：距离优先；等距优先薄墙。
	if wall_hit and horizontal_hit:
		if dx_wall <= dy_horiz:
			_remove_edge_cell = seam
			_remove_edge_kind = M2DeckOps.REMOVE_PARTITION
			return {"cell": seam, "edge": M2DeckOps.REMOVE_PARTITION}
		_remove_edge_cell = horizontal
		_remove_edge_kind = horizontal_edge
		return {"cell": horizontal, "edge": horizontal_edge}
	if wall_hit:
		_remove_edge_cell = seam
		_remove_edge_kind = M2DeckOps.REMOVE_PARTITION
		return {"cell": seam, "edge": M2DeckOps.REMOVE_PARTITION}
	if horizontal_hit:
		_remove_edge_cell = horizontal
		_remove_edge_kind = horizontal_edge
		return {"cell": horizontal, "edge": horizontal_edge}
	return {"cell": cell, "edge": &""}


func _mouse_cell() -> Vector2i:
	return pick_target(get_viewport().get_mouse_position()) if is_inside_tree() else _view.screen_to_grid()


## HUD 工具栏请求切换家具。
func _on_selection_requested(block_id: StringName) -> void:
	if not _enabled or not _catalog.has(block_id):
		return
	set_mode(BuildMode.FURNITURE)
	select_block(block_id)


func _check_furniture(cell: Vector2i, card: BlockDefinition) -> StringName:
	if _grid.is_exclusive_locked(card):
		return &"permanent_exclusive_lock"
	if _ops != null:
		# 通用 traits 防重叠（梯子 / 平台）优先于常规摆放校验，预览与点击共用。
		var overlap: StringName = _ops.check_furniture_trait_overlap(cell, card)
		if overlap != OK:
			return overlap
	var reason := FurnitureSpace.check(_grid, _ops, cell, card)
	if reason == &"open_sky":
		return reason
	var limit := int(_furniture_meta.get(card.id, {}).get("max_per_ship", 0))
	if limit > 0 and _count_placed_block(card.id) >= limit:
		return REASON_MAX_PER_SHIP
	if reason != OK:
		return reason
	if card.portal_link.enabled and not CrewNavigator.can_stand(_grid, _ops, cell):
		return GridModel.REASON_BLOCKED_CELL
	# 白昼和平建造期不再因玩家/同伴站位阻挡放置：
	# 可通行地板家具与墙挂直接落位；实体阻挡方块放置成功后由 _relocate_displaced_player()
	# 与 CrewSystem.relocate_displaced_companions() 将重叠角色安全移位到最近可达站立格。
	return _check_furniture_constraints(cell, card)


## 悬停预览：算出语义状态、拦截原因与建造成本，再交给视图层上色。
func _update_preview() -> void:
	if _grid == null or _view == null:
		return
	_update_preview_at_cell(_mouse_cell())


func _update_preview_at_cell(cell: Vector2i, picked_edge: StringName = &"") -> void:
	if _grid == null or _view == null:
		return
	if _mode == BuildMode.REMOVE and picked_edge == &"":
		picked_edge = _picked_removal_edge(cell)
	if _mode == BuildMode.BUILD_PLATFORM and _ops != null:
		cell = _ops.platform_target(cell)
	if not _enabled or _mode == BuildMode.NONE:
		_view.hide_preview()
		_emit_preview(PreviewState.OK, cell, OK, M2DeckOps.DETAIL_NONE, picked_edge)
		_emit_access_warning("")
		return
	if not _grid.is_in_bounds(cell) and _mode != BuildMode.BUILD_PARTITION:
		_view.hide_preview()
		_emit_preview(PreviewState.BAD, cell, GridModel.REASON_OUT_OF_BOUNDS, M2DeckOps.DETAIL_NONE, picked_edge)
		_emit_access_warning("")
		return
	if _mode == BuildMode.FURNITURE and _current_definition() == null:
		_view.hide_preview()
		_emit_access_warning("")
		return

	var preview: Dictionary = get_preview_state(cell, picked_edge)
	var edge: StringName = picked_edge
	if edge != &"" or _mode in [BuildMode.TOGGLE_FLOOR, BuildMode.BUILD_PARTITION, BuildMode.BUILD_PLATFORM]:
		var vertical := edge == M2DeckOps.REMOVE_PARTITION or _mode == BuildMode.BUILD_PARTITION
		var removing := edge != &"" or (_mode == BuildMode.BUILD_PARTITION and _grid.bulkheads.has(cell)) \
			or (_mode == BuildMode.BUILD_PLATFORM and _grid.is_platform(cell)) \
			or (_mode == BuildMode.TOGGLE_FLOOR and _grid.has_h_edge(cell) and not _grid.open_floors.has(cell))
		_view.set_edge_preview(cell, vertical, preview.state, removing)
	else:
		_view.set_preview(
			preview["origin"],
			preview["size"],
			int(preview["state"]),
			not String(preview.get("access_warning", "")).is_empty(),
			preview.get("access_blocking_cells", []),
			preview.get("access_unreachable_cells", [])
		)
	_emit_preview(
		int(preview["state"]),
		cell,
		StringName(preview["reason"]),
		StringName(preview["detail"]),
		edge
	)
	var warning_text: String = String(preview.get("access_warning", ""))
	var power_warning: String = String(preview.get("power_warning", ""))
	if not power_warning.is_empty():
		warning_text = power_warning if warning_text.is_empty() else "%s · %s" % [warning_text, power_warning]
	_emit_access_warning(warning_text)


## 耗电设施（抽水泵等）预览供电提示：船上无运行电源或目标格未被供电覆盖时返回直白文案。
func get_power_preview_warning(cell: Vector2i) -> String:
	if _mode != BuildMode.FURNITURE or _grid == null or not _grid.is_in_bounds(cell):
		return ""
	var definition: BlockDefinition = _current_definition()
	if definition == null or not definition.consumes_power:
		return ""
	var flood: FloodSystem = _resolve_flood_system()
	if flood == null:
		return ""
	flood.refresh_power_distribution_if_dirty()
	var origin: Vector2i = FurnitureSpace.placement_origin(_ops, cell, definition) if _ops != null else cell
	if not flood.has_running_source() or not flood.is_cell_power_covered(origin):
		return POWER_WARNING_NO_COVERAGE
	return ""


## 目标格在当前模式下的预览语义：{state, reason, detail, cost, affordable, origin, size}。
func get_preview_state(cell: Vector2i, picked_edge: StringName = &"") -> Dictionary:
	if _mode == BuildMode.REMOVE and picked_edge == &"":
		picked_edge = _picked_removal_edge(cell)
	if _mode == BuildMode.BUILD_PLATFORM and _ops != null:
		cell = _ops.platform_target(cell)
	var shape: Dictionary = _preview_shape(cell, picked_edge)
	var result: Dictionary = {
		"state": PreviewState.BAD,
		"reason": OK,
		"detail": M2DeckOps.DETAIL_NONE,
		"cost": 0,
		"affordable": true,
		"origin": shape["origin"],
		"size": shape["size"],
		"power_warning": "",
	}
	if _grid == null or not _grid.is_in_bounds(cell):
		result["reason"] = GridModel.REASON_OUT_OF_BOUNDS
		return result

	var reason: StringName = OK
	if _mode == BuildMode.REMOVE:
		var info: Dictionary = _removal_info_at(cell, picked_edge)
		reason = StringName(info["reason"])
		result["detail"] = StringName(info.get("detail", M2DeckOps.DETAIL_NONE))
	else:
		reason = _check_current_mode(cell, picked_edge)
	result["reason"] = reason

	var cost: int = _mode_cost(cell)
	result["cost"] = cost
	var jade_cost: int = 0
	if _mode == BuildMode.FURNITURE:
		var def: BlockDefinition = _current_definition()
		if def != null:
			jade_cost = get_furniture_jade_cost(def.id)
	var scrap_ok: bool = cost <= 0 or _economy == null or _economy.can_afford(cost)
	var jade_ok: bool = jade_cost <= 0 or _economy == null or _economy.can_spend_spirit_jade(jade_cost)
	var affordable: bool = scrap_ok and jade_ok
	result["affordable"] = affordable

	if reason != OK:
		result["state"] = PreviewState.BAD
	elif not affordable:
		result["state"] = PreviewState.NO_SCRAP
		if not jade_ok and scrap_ok:
			result["reason"] = REASON_NO_SPIRIT_JADE
	else:
		result["state"] = PreviewState.OK
	result["support_warning"] = get_support_preview_warning(cell)
	result["power_warning"] = get_power_preview_warning(cell)
	var access_info: Dictionary = get_access_preview_info(cell, picked_edge) if reason == OK else {}
	result["access_warning"] = String(access_info.get("warning", ""))
	result["access_blocking_cells"] = access_info.get("blocking_cells", [])
	result["access_unreachable_cells"] = access_info.get("unreachable_cells", [])
	return result


## 扩建/拆除预览的温和结构承重预警（只预览，不阻断任何建造）。
func get_support_preview_warning(cell: Vector2i) -> String:
	if _grid == null or _ops == null or _ops.physics == null or not _grid.is_in_bounds(cell):
		return ""
	var physics: ShipPhysics = _ops.physics
	var rules: Dictionary = physics.get_support_config()
	if rules.is_empty():
		return ""
	match _mode:
		BuildMode.EXPAND_DECK, BuildMode.BUILD_UPPER:
			var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
			if deck == null or deck.index < physics.get_exempt_floor_count():
				return ""
			if _ops.get_built_columns(deck.index).has(cell.x):
				return ""
			var per_column: float = maxf(float(rules.get("required_per_column", 1.0)), 0.0)
			var predicted_required: float = physics.get_required_support(deck.index) + per_column
			if predicted_required > physics.get_provided_support(deck.index) + 0.0001:
				return physics.get_preview_shortfall_text()
		BuildMode.REMOVE:
			var info: Dictionary = _removal_info_at(cell)
			if StringName(info.get("type", &"")) != M2DeckOps.REMOVE_FURNITURE:
				return ""
			var ids: Array = info.get("occupant_ids", [])
			if ids.is_empty():
				return ""
			var occupant: GridModel.Occupant = _grid.get_occupant(int(ids[0]))
			if occupant == null:
				return ""
			var card: BlockDefinition = _catalog.get(occupant.block_type)
			if card == null or card.structural_support <= 0.0:
				return ""
			var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(occupant.origin.y)
			if deck == null:
				return ""
			var upper_floor: int = deck.index + 1
			if physics.is_floor_undersupported(upper_floor):
				return ""
			var predicted_provided: float = physics.get_provided_support(upper_floor) - card.structural_support
			if physics.get_required_support(upper_floor) > predicted_provided + 0.0001:
				return physics.get_removed_support_warning()
	return ""


## 建造预览的可达性预警（结构化）：一次寻路同时给出 warning / blocking_cells / unreachable_cells。
## 若放置会造出无法到达的封闭/无解布局则给出清晰提示与图形预警数据（只预警，不阻断）。
func get_access_preview_info(cell: Vector2i, _picked_edge: StringName = &"") -> Dictionary:
	if _grid == null or _mode != BuildMode.FURNITURE:
		return {"warning": "", "blocking_cells": [], "unreachable_cells": []}
	var definition: BlockDefinition = _current_definition()
	if definition == null or not definition.blocking:
		return {"warning": "", "blocking_cells": [], "unreachable_cells": []}
	var origin: Vector2i = cell
	var step: int = 1
	if _ops != null:
		origin = FurnitureSpace.placement_origin(_ops, cell, definition)
		step = _ops.furniture_step(definition)
	var size: Vector2i = definition.occupied_size()
	var blocked: Dictionary = {}
	for dy: int in range(size.y):
		for dx: int in range(size.x):
			var probe: Vector2i = origin + Vector2i(dx, dy * step)
			if _grid.is_in_bounds(probe):
				blocked[probe] = true
	return HullReach.get_blocking_access_preview(_grid, _ops, blocked)


## 建造预览的可达性预警（兼容文字入口）：若放置会造出无法到达的封闭/无解布局，返回清晰提示（只预警，不阻断）。
func get_access_preview_warning(cell: Vector2i, picked_edge: StringName = &"") -> String:
	return String(get_access_preview_info(cell, picked_edge).get("warning", ""))


## 当前模式下预览框的落点与尺寸。
func _preview_shape(cell: Vector2i, picked_edge: StringName = &"") -> Dictionary:
	var origin: Vector2i = cell
	var size: Vector2i = Vector2i(1, 1)
	match _mode:
		BuildMode.FURNITURE:
			var definition: BlockDefinition = _current_definition()
			if definition != null:
				size = definition.size
				if _ops != null:
					var anchor := FurnitureSpace.placement_origin(_ops, cell, definition)
					var box := FurnitureSpace.visual_bounds(anchor, definition.occupied_size(), _ops.furniture_step(definition))
					origin = box.position
					size = box.size
		BuildMode.REMOVE:
			var ids: Array = _removal_info_at(cell, picked_edge).get("occupant_ids", [])
			if not ids.is_empty():
				var occ := _grid.get_occupant(ids[0])
				var box := FurnitureSpace.visual_bounds(occ.origin, occ.size, occ.row_step)
				origin = box.position
				size = box.size
			elif _ops != null and _grid.ladders.has(_ops.ladder_head(cell)) and picked_edge == &"":
				origin = _ops.ladder_head(cell)
				size = Vector2i(1, 2)
		BuildMode.EXPAND_DECK, BuildMode.BUILD_UPPER, BuildMode.BUILD_PARTITION, BuildMode.BUILD_LADDER:
			if _ops != null:
				var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
				if deck != null:
					origin = Vector2i(cell.x, deck.window_row)
					size = Vector2i(1, 2)
	return {"origin": origin, "size": size}


## 统一建造报价：委托 ScrapEconomy.quote_build_cost（读取共享 scrap_cost_mult，正数最低 1）。
func _quote_build_cost(base_cost: int) -> int:
	if _economy != null:
		return _economy.quote_build_cost(base_cost)
	return 0 if base_cost <= 0 else base_cost


## 当前模式的建造成本（拆除模式不花钱；所有报价统一走 quote_build_cost）。
func _mode_cost(cell: Vector2i) -> int:
	if _ops == null:
		return 0
	match _mode:
		BuildMode.EXPAND_DECK:
			return _quote_build_cost(_ops.get_cost_expand(cell.x))
		BuildMode.BUILD_LADDER:
			return _quote_build_cost(_ops.get_cost_ladder())
		BuildMode.TOGGLE_FLOOR:
			return 0
		BuildMode.BUILD_PLATFORM:
			return 0 if _grid.is_platform(_ops.platform_target(cell)) else _quote_build_cost(_ops.get_cost_platform())
		BuildMode.CANTILEVER:
			return _quote_build_cost(_ops.get_cost_cantilever())
		BuildMode.BUILD_PARTITION:
			return _quote_build_cost(_ops.get_cost_partition())
		BuildMode.BUILD_UPPER:
			var deck := _ops.get_deck_at_row(cell.y)
			return _quote_build_cost(_ops.get_cost_upper(deck.index, cell.x)) if deck != null else _quote_build_cost(_ops.get_cost_upper())
		BuildMode.REMOVE, BuildMode.NONE:
			return 0
		_:
			var definition: BlockDefinition = _current_definition()
			if definition == null:
				return 0
			return _quote_build_cost(_furniture_cost(definition.id))


## 预览状态没变就不重复广播，避免每次鼠标移动都刷 HUD。
var deck_quote := 0


func _emit_access_warning(text: String) -> void:
	if text == _last_access_warning:
		return
	_last_access_warning = text
	EventBus.build_preview_warning_changed.emit(text)


func _emit_preview(state: int, cell: Vector2i, reason: StringName, detail: StringName, picked_edge_kind: StringName = &"") -> void:
	deck_quote = 0
	if state != PreviewState.BAD and cell.x >= 0 and _mode in [BuildMode.EXPAND_DECK, BuildMode.BUILD_UPPER]:
		deck_quote = _mode_cost(cell)
	# 缓存键显式包含工具模式与本次拾取的接缝类型：普通甲板↔薄墙、薄墙↔平台、切换 [X] 均立即刷新提示。
	var key := "%d|%d|%d,%d|%s|%s|%d|%s" % [state, _mode, cell.x, cell.y, reason, detail, deck_quote, str(picked_edge_kind)]
	if key == _last_preview_key:
		return
	_last_preview_key = key
	EventBus.build_preview_changed.emit(state, cell, reason, detail)


## 按当前模式做合法性校验。
func _check_current_mode(cell: Vector2i, picked_edge: StringName = &"") -> StringName:
	match _mode:
		BuildMode.EXPAND_DECK:
			if _ops == null:
				return REASON_NO_SCRAP
			var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
			if deck == null:
				return M2DeckOps.ERR_WRONG_ROW
			return _ops.check_expand_deck(deck.index, cell.x)
		BuildMode.BUILD_LADDER:
			if _ops == null:
				return M2DeckOps.ERR_WRONG_ROW
			return _ops.check_build_ladder(cell)
		BuildMode.TOGGLE_FLOOR:
			if _ops == null:
				return M2DeckOps.ERR_WRONG_ROW
			return _ops.check_floor_toggle(cell)
		BuildMode.BUILD_PLATFORM:
			if _ops == null:
				return M2DeckOps.ERR_WRONG_ROW
			var head := _ops.platform_target(cell)
			return _ops.platform_removal(head).reason if _grid.is_platform(head) else _ops.check_build_platform(head)
		BuildMode.CANTILEVER:
			if _ops == null:
				return M2DeckOps.ERR_WRONG_ROW
			return _ops.check_build_cantilever(cell)
		BuildMode.BUILD_PARTITION:
			if _ops == null:
				return M2DeckOps.ERR_WRONG_ROW
			return OK if _grid.bulkheads.has(cell) else _ops.check_build_partition(cell)
		BuildMode.BUILD_UPPER:
			if _ops == null:
				return M2DeckOps.ERR_WRONG_ROW
			var upper: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
			if upper == null or upper.index == 0:
				return M2DeckOps.ERR_WRONG_ROW
			return _ops.check_build_upper_deck(upper.index, cell.x)
		BuildMode.REMOVE:
			var removal: Dictionary = _removal_info_at(cell, picked_edge)
			return StringName(removal["reason"])
		_:
			var definition: BlockDefinition = _current_definition()
			if definition == null:
				return GridModel.REASON_INVALID_SIZE
			return _check_furniture(FurnitureSpace.placement_origin(_ops, cell, definition), definition)


func _is_exterior_placement(card: BlockDefinition, cell: Vector2i) -> bool:
	if card == null or _grid == null or _ops == null:
		return false
	if card.allows_zone("roof") and _ops.is_roof_cell(cell):
		return true
	if card.allows_zone("external_mount") and _ops.is_external_mount_cell(cell):
		return true
	if card.allows_zone("cantilever") and _grid.is_cantilever(cell):
		return true
	return false


## 卡带是否包含任一室外摆放域（external_mount / roof / cantilever）。
static func card_has_exterior_zone(card: BlockDefinition) -> bool:
	return card != null and (card.allows_zone("external_mount") or card.allows_zone("roof") or card.allows_zone("cantilever"))


## 当前卡带在室外摆放域的全部合法空槽位（持卡进入放置预览时用于轻量蓝图框高亮）。
func get_legal_exterior_slot_cells(card: BlockDefinition = null) -> Array[Vector2i]:
	var target: BlockDefinition = card if card != null else _current_definition()
	var cells: Array[Vector2i] = []
	if target == null or _grid == null or _ops == null or not card_has_exterior_zone(target):
		return cells
	var candidates: Array[Vector2i] = []
	if target.allows_zone("external_mount"):
		candidates.append_array(_ops.get_external_mount_slots())
	if target.allows_zone("roof"):
		candidates.append_array(_ops.get_roof_cells())
	if target.allows_zone("cantilever"):
		candidates.append_array(_grid.get_cantilever_cells())
	for cell: Vector2i in candidates:
		if cells.has(cell) or not _grid.is_in_bounds(cell) or _grid.is_occupied(cell):
			continue
		if FurnitureSpace.check(_grid, _ops, cell, target) == OK:
			cells.append(cell)
	return cells


func _check_furniture_constraints(cell: Vector2i, definition: BlockDefinition) -> StringName:
	if definition == null:
		return OK
	if not is_furniture_flag_unlocked(definition.id):
		return REASON_FLAG_LOCKED
	if definition.consumes_power and definition.traits.has(FloodSystem.PUMP_TRAIT):
		var flood: FloodSystem = _resolve_flood_system()
		if flood != null and flood.has_pump_in_compartment_at(cell):
			return REASON_COMPARTMENT_HAS_PUMP
	return OK


## —— M1：家具放置 ——

## 放置当前选中的方块。返回是否真的放下了。
func place_at(cell: Vector2i) -> bool:
	if not _enabled or _grid == null or _view == null:
		return false

	var definition: BlockDefinition = _current_definition()
	if definition == null:
		return false

	if _mode == BuildMode.REMOVE:
		return false
	cell = FurnitureSpace.placement_origin(_ops, cell, definition)
	var reason := _check_furniture(cell, definition)
	if reason != OK:
		EventBus.placement_rejected.emit(reason, cell, definition.size)
		return false

	var cost: int = _quote_build_cost(_furniture_cost(definition.id))
	if _economy != null and cost > 0 and not _economy.can_afford(cost):
		EventBus.placement_rejected.emit(REASON_NO_SCRAP, cell, definition.size)
		return false

	var jade_cost: int = get_furniture_jade_cost(definition.id)
	if _economy != null and jade_cost > 0 and not _economy.can_spend_spirit_jade(jade_cost):
		EventBus.placement_rejected.emit(REASON_NO_SPIRIT_JADE, cell, definition.size)
		return false

	var undo_snap: Dictionary = _capture_undo_snapshot("放置%s" % definition.display_name)
	var spent: bool = false
	if _economy != null and cost > 0:
		if not _economy.spend_scrap(cost, ScrapEconomy.REASON_BUILD):
			EventBus.placement_rejected.emit(REASON_NO_SCRAP, cell, definition.size)
			return false
		spent = true
	var spent_jade: bool = false
	if _economy != null and jade_cost > 0:
		if not _economy.spend_spirit_jade(jade_cost, ScrapEconomy.REASON_BUILD):
			if spent:
				_economy.add_scrap(cost, ScrapEconomy.REASON_REFUND)
			EventBus.placement_rejected.emit(REASON_NO_SPIRIT_JADE, cell, definition.size)
			return false
		spent_jade = true

	var occupant_id: int = _grid.place_occupant(
		cell,
		definition.occupied_size() if _ops != null else definition.size,
		definition.blocking,
		definition.speed_multiplier,
		definition.id,
		definition.slot_layer,
		definition.traits,
		_ops.furniture_step(definition) if _ops != null else 1,
		_is_exterior_placement(definition, cell)
	)
	if occupant_id == GridModel.NO_OCCUPANT:
		# 只有真的扣过钱才回滚：没有扣款就没有退款，绝不凭空加废料/奉纳玉。
		if spent:
			_economy.add_scrap(cost, ScrapEconomy.REASON_REFUND)
		if spent_jade:
			_economy.add_spirit_jade(jade_cost, ScrapEconomy.REASON_REFUND)
		EventBus.placement_rejected.emit(GridModel.REASON_OCCUPIED, cell, definition.size)
		return false

	if definition.exclusive_lock_mode == "permanent_run":
		_grid.permanent_run_exclusive_locks[definition.exclusive_group] = str(definition.id)
	_push_undo_snapshot(undo_snap)
	var occupant: GridModel.Occupant = _grid.get_occupant(occupant_id)
	if occupant != null:
		# 成功落位后、广播 block_placed / grid_changed 前写入实付值（0 也为合法实付）。
		occupant.paid_scrap = cost if spent else 0
		if _ops != null and definition.clears_internal_h_edges:
			_ops.clear_internal_edges(occupant, false)
		_view.add_block_visual(occupant, definition)

	EventBus.block_placed.emit(definition.id, cell, occupant_id)
	EventBus.grid_changed.emit()
	# 实体阻挡方块落在角色所在格时，确保主角不会卡在实心方块里（同伴由 CrewSystem 监听 grid_changed 迁移）。
	if definition.blocking:
		_relocate_displaced_player()
	return true


## —— M1 / M2 共用：拆除 ——

## 拆除指定格上的方块。返回是否真的拆掉了。
func remove_at(cell: Vector2i) -> bool:
	if not _enabled or _grid == null or _view == null:
		return false
	if not _grid.is_in_bounds(cell):
		return false

	# M2：先问甲板算法规，这格可能是家具，也可能是甲板段。
	if _ops != null:
		return _try_remove_m2(cell)

	var occupant_id: int = _grid.get_occupant_id_at(cell)
	if occupant_id == GridModel.NO_OCCUPANT:
		return false

	var origin: Vector2i = cell
	var block_id: StringName = &""
	var occupant: GridModel.Occupant = _grid.get_occupant(occupant_id)
	if occupant != null:
		origin = occupant.origin
		block_id = occupant.block_type

	var undo_snap: Dictionary = _capture_undo_snapshot("拆除家具")
	_grid.remove_occupant(occupant_id)
	_view.remove_block_visual(occupant_id)

	if _economy != null:
		# 退款按实例实付（-1 旧档哨兵回退卡表原价）；合法实付 0 退 0。
		var refund: int = _occupant_refund(occupant, block_id)
		if refund > 0:
			_economy.add_scrap(refund, ScrapEconomy.REASON_REFUND)
		var jade_refund: int = get_furniture_jade_cost(block_id)
		if jade_refund > 0:
			_economy.add_spirit_jade(jade_refund, ScrapEconomy.REASON_REFUND)

	_push_undo_snapshot(undo_snap)
	EventBus.block_removed.emit(block_id, origin, occupant_id)
	EventBus.grid_changed.emit()
	return true


## —— M2：动态扩建 ——

## 统一的“校验余款 → 采集快照 → 扣费 → 应用 → 失败回滚”管线。
func _pay_and_apply(
	cost: int,
	apply: Callable,
	cell: Vector2i,
	size: Vector2i,
	action_label: String = "建造结构"
) -> bool:
	if cost > 0 and not _economy.can_afford(cost):
		EventBus.placement_rejected.emit(REASON_NO_SCRAP, cell, size)
		return false
	var undo_snap: Dictionary = _capture_undo_snapshot(action_label)
	var spent: bool = false
	if cost > 0:
		if not _economy.spend_scrap(cost, ScrapEconomy.REASON_BUILD):
			EventBus.placement_rejected.emit(REASON_NO_SCRAP, cell, size)
			return false
		spent = true
	if not bool(apply.call()):
		# 只有真的扣过钱才回滚。
		if spent:
			_economy.add_scrap(cost, ScrapEconomy.REASON_REFUND)
		return false
	_push_undo_snapshot(undo_snap)
	EventBus.grid_changed.emit()
	EventBus.structure_built.emit()
	return true


func _try_expand_deck(cell: Vector2i) -> bool:
	if not _enabled or _ops == null or _economy == null:
		return false
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
	if deck == null:
		EventBus.placement_rejected.emit(M2DeckOps.ERR_WRONG_ROW, cell, Vector2i(1, 2))
		return false

	var reason: StringName = _ops.check_expand_deck(deck.index, cell.x)
	if reason != M2DeckOps.OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i(1, 2))
		return false
	var deck_index: int = deck.index
	var column: int = cell.x
	var paid_cost: int = _quote_build_cost(_ops.get_cost_expand(column))
	return _pay_and_apply(
		paid_cost,
		func() -> bool: return _ops.apply_expand_deck(deck_index, column, false, paid_cost),
		cell,
		Vector2i(1, 2),
		"扩建甲板"
	)


func _try_build_ladder(cell: Vector2i) -> bool:
	if not _enabled or _ops == null or _economy == null:
		return false
	var reason: StringName = _ops.check_build_ladder(cell)
	if reason != M2DeckOps.OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i(1, 1))
		return false
	var target: Vector2i = cell
	var paid_cost: int = _quote_build_cost(_ops.get_cost_ladder())
	return _pay_and_apply(
		paid_cost,
		func() -> bool: return _ops.apply_build_ladder(target, paid_cost),
		cell,
		Vector2i(1, 1),
		"架设梯子"
	)


func _try_toggle_floor(cell: Vector2i) -> bool:
	if not _enabled or _ops == null:
		return false
	var reason := _ops.check_floor_toggle(cell)
	if reason != OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i.ONE)
		return false
	return _pay_and_apply(0, func() -> bool: return _ops.toggle_floor(cell, false),
		cell, Vector2i.ONE, "补回楼板" if _grid.open_floors.has(cell) else "拆开楼板")


func _try_build_platform(cell: Vector2i) -> bool:
	if not _enabled or _ops == null or _economy == null:
		return false
	var head := _ops.platform_target(cell)
	if _grid.is_platform(head):
		return _try_remove_m2(head, M2DeckOps.REMOVE_PLATFORM)
	var reason: StringName = _ops.check_build_platform(head)
	if reason != M2DeckOps.OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i(1, 1))
		return false
	var target: Vector2i = cell
	var paid_cost: int = _quote_build_cost(_ops.get_cost_platform())
	return _pay_and_apply(
		paid_cost,
		func() -> bool: return _ops.apply_build_platform(target, paid_cost),
		cell,
		Vector2i(1, 1),
		"铺设平台"
	)


func _try_build_cantilever(cell: Vector2i) -> bool:
	if not _enabled or _ops == null or _economy == null:
		return false
	var reason: StringName = _ops.check_build_cantilever(cell)
	if reason != M2DeckOps.OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i(1, 1))
		return false
	var paid_cost: int = _quote_build_cost(_ops.get_cost_cantilever())
	return _pay_and_apply(
		paid_cost,
		func() -> bool: return _ops.apply_build_cantilever(cell, paid_cost),
		cell,
		Vector2i(1, 1),
		"挑出外部挑台"
	)


func _try_build_partition(cell: Vector2i) -> bool:
	if not _enabled or _ops == null or _economy == null:
		return false
	if _grid.bulkheads.has(_ops.normalize_cell(cell)):
		return remove_partition(_ops.normalize_cell(cell))
	var reason: StringName = _ops.check_build_partition(cell)
	if reason != M2DeckOps.OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i(1, 2))
		return false
	var target: Vector2i = cell
	var paid_cost: int = _quote_build_cost(_ops.get_cost_partition())
	return _pay_and_apply(
		paid_cost,
		func() -> bool: return _ops.apply_build_partition(target, false),
		cell,
		Vector2i(1, 2),
		"建造隔墙"
	)


func _try_build_upper_deck(cell: Vector2i) -> bool:
	if not _enabled or _ops == null or _economy == null:
		return false
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
	if deck == null or deck.index == 0:
		EventBus.placement_rejected.emit(M2DeckOps.ERR_WRONG_ROW, cell, Vector2i(1, 2))
		return false

	var reason: StringName = _ops.check_build_upper_deck(deck.index, cell.x)
	if reason != M2DeckOps.OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i(1, 2))
		return false
	var deck_index: int = deck.index
	var column: int = cell.x
	var paid_cost: int = _quote_build_cost(_ops.get_cost_upper(deck_index, column))
	return _pay_and_apply(
		paid_cost,
		func() -> bool: return _ops.apply_build_upper_deck(deck_index, column, false, paid_cost),
		cell,
		Vector2i(1, 2),
		"加盖上层"
	)


## M2 拆除管线：家具 100%、扩建甲板 80%、梯子 / 高架平台 80%，
## 拆楼板打通挑高返还 0。
## 悬停预览与左键点击都走 _removal_info_at()，保证判定完全一致。
func _picked_removal_edge(cell: Vector2i) -> StringName:
	return _remove_edge_kind if _mode == BuildMode.REMOVE and cell == _remove_edge_cell else &""


func _removal_info_at(cell: Vector2i, edge: StringName = &"") -> Dictionary:
	if _ops == null:
		return {"type": &"none", "reason": M2DeckOps.ERR_NO_TARGET, "refund": 0, "cost": 0}
	if edge == &"":
		edge = _picked_removal_edge(cell)
	match edge:
		M2DeckOps.REMOVE_PARTITION:
			return {"type": edge, "reason": OK if _grid.bulkheads.has(cell) else M2DeckOps.ERR_NO_TARGET, "refund": 0, "cost": 0}
		M2DeckOps.REMOVE_FLOOR:
			var reason := M2DeckOps.ERR_NO_TARGET if _grid.open_floors.has(cell) else _ops.check_floor_toggle(cell)
			return {"type": edge, "reason": reason, "refund": 0, "cost": 0}
		M2DeckOps.REMOVE_PLATFORM:
			return _ops.platform_removal(cell)
	if _grid.get_occupant_id_in_slot(cell, GridModel.SLOT_WALL_MOUNT) != GridModel.NO_OCCUPANT:
		return _ops.get_removal_info(cell)
	for occ: GridModel.Occupant in _grid.get_occupants_at(cell):
		var definition: BlockDefinition = _catalog.get(occ.block_type)
		if definition != null and definition.is_power_source:
			# 关键设施保护：总电闸/初始配电箱始终受保护；其余电源仅在不是全船最后一座时可拆。
			if occ.block_type == M2DeckOps.BREAKER_BOX_BLOCK_ID or occ.has_trait(M2DeckOps.BREAKER_BOX_TRAIT):
				return {"type": M2DeckOps.REMOVE_FURNITURE, "reason": M2DeckOps.ERR_BREAKER_BOX,
					"occupant_ids": [occ.id], "refund": 0, "cost": 0, "detail": M2DeckOps.DETAIL_NONE}
			if not _has_other_power_source(occ.id):
				return {"type": M2DeckOps.REMOVE_FURNITURE, "reason": M2DeckOps.ERR_KEY_FACILITY_PROTECTED,
					"occupant_ids": [occ.id], "refund": 0, "cost": 0, "detail": M2DeckOps.DETAIL_NONE}
			return {"type": M2DeckOps.REMOVE_FURNITURE, "reason": M2DeckOps.OK,
				"occupant_ids": [occ.id], "refund": _occupant_refund(occ, occ.block_type), "source": true}
	var target := _cross_deck_removal_target(cell)
	if target != null:
		return {"type": M2DeckOps.REMOVE_FURNITURE, "reason": M2DeckOps.OK,
			"occupant_ids": [target.id], "refund": _occupant_refund(target, target.block_type), "remove_by_id": true}
	return _ops.get_removal_info(cell)


## 公开只读入口：供 WorldHoverCard 等表现层核对真实可拆状态（与拆除管线同一真源）。
func get_removal_info_at(cell: Vector2i, edge: StringName = &"") -> Dictionary:
	return _removal_info_at(cell, edge)


func _has_other_power_source(excluding_occupant_id: int) -> bool:
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		if occ.id == excluding_occupant_id:
			continue
		var card: BlockDefinition = _catalog.get(occ.block_type)
		if card != null and card.is_power_source:
			return true
	return false


func _cross_deck_removal_target(cell: Vector2i) -> GridModel.Occupant:
	if _grid.is_occupied(cell):
		return null
	for deck: M2DeckOps.DeckInfo in _ops.get_decks():
		var foot := Vector2i(cell.x, deck.floor_row)
		for occ: GridModel.Occupant in _grid.get_occupants_at(foot):
			var card: BlockDefinition = _catalog.get(occ.block_type)
			if occ.row_step < 0 and card != null \
					and FurnitureSpace.visual_bounds(occ.origin, occ.size, occ.row_step).has_point(cell):
				return occ
	return null


func remove_partition(seam: Vector2i) -> bool:
	if not _grid.bulkheads.has(seam):
		return false
	return _try_remove_m2(seam, M2DeckOps.REMOVE_PARTITION)


func _try_remove_m2(cell: Vector2i, edge: StringName = &"") -> bool:
	if not _enabled or _ops == null:
		return false
	var info: Dictionary = _removal_info_at(cell, edge)
	if StringName(info["reason"]) != M2DeckOps.OK:
		var reject_reason: StringName = StringName(info["reason"])
		EventBus.placement_rejected.emit(reject_reason, cell, Vector2i(1, 1))
		var reject_detail: StringName = StringName(info.get("detail", M2DeckOps.DETAIL_NONE))
		if reject_detail != M2DeckOps.DETAIL_NONE:
			EventBus.placement_rejected_detail.emit(reject_reason, cell, reject_detail)
		return false

	# 先记下占位 id：拆除会把家具从网格里摘掉，之后再查就查不到了（会留下视觉残影）。
	var removal_type: StringName = StringName(info["type"])
	var occupant_ids: Array[int] = []
	var block_id: StringName = &""
	var origin: Vector2i = cell
	if removal_type == M2DeckOps.REMOVE_FURNITURE:
		var raw_ids: Array = info.get("occupant_ids", [])
		for value: Variant in raw_ids:
			occupant_ids.append(int(value))
		if not occupant_ids.is_empty():
			var first: GridModel.Occupant = _grid.get_occupant(occupant_ids[0])
			if first != null:
				block_id = first.block_type
				origin = first.origin

	# 拆掉带结构支撑的卡带前记录旧欠支楼层，落地后若新增欠支则给非阻塞提示。
	var removed_support: float = 0.0
	var shortfall_before: Array[int] = []
	if removal_type == M2DeckOps.REMOVE_FURNITURE:
		for value: Variant in occupant_ids:
			var removed: GridModel.Occupant = _grid.get_occupant(int(value))
			if removed == null:
				continue
			var removed_card: BlockDefinition = _catalog.get(removed.block_type)
			if removed_card != null:
				removed_support = maxf(removed_support, removed_card.structural_support)
	if removed_support > 0.0 and _ops != null and _ops.physics != null:
		shortfall_before = _ops.physics.get_structural_shortfall_floors()

	var undo_snap: Dictionary = _capture_undo_snapshot(_removal_action_label(removal_type))
	var applied: Dictionary = info
	if removal_type == M2DeckOps.REMOVE_PARTITION:
		applied.removed = _ops.remove_partition(cell, false)
	elif removal_type == M2DeckOps.REMOVE_FLOOR:
		applied.removed = _ops.toggle_floor(cell, false)
	elif removal_type == M2DeckOps.REMOVE_PLATFORM:
		applied.removed = _ops.remove_platform(cell)
	elif removal_type == M2DeckOps.REMOVE_CANTILEVER:
		applied.removed = _ops.remove_cantilever(cell)
	elif info.get("source", false) or info.get("remove_by_id", false):
		applied["removed"] = _grid.remove_occupant(occupant_ids[0])
	else:
		applied = _ops.apply_remove_at(cell, false)
	if StringName(applied["reason"]) != M2DeckOps.OK:
		return false
	# 只有真的拆掉了东西才允许动账：
	# 悬停 / 点击外缘舷窗 / 点空格一律不产生任何废料。
	if not bool(applied.get("removed", false)):
		return false
	_remove_edge_kind = &""
	# 注意：撤销快照延后至本次退款入账之后压栈，确保记录的是本次拆除的完整实际收支变化量。

	# 拆舱时随舱壁同步移除的纯壁挂家具（如壁挂装饰框）：清理视觉节点并广播，撤销走快照恢复。
	for entry: Variant in applied.get("detached_occupants", []) as Array:
		var detached: Dictionary = entry as Dictionary
		var detached_id: int = int(detached.get("id", GridModel.NO_OCCUPANT))
		var detached_type: StringName = StringName(detached.get("block_type", &""))
		var raw_origin: Variant = detached.get("origin", origin)
		var detached_origin: Vector2i = (raw_origin as Vector2i) if raw_origin is Vector2i else origin
		if detached_id != GridModel.NO_OCCUPANT and _view != null:
			_view.remove_block_visual(detached_id)
		EventBus.block_removed.emit(detached_type, detached_origin, detached_id)

	if removal_type == M2DeckOps.REMOVE_FURNITURE:
		for occupant_id: int in occupant_ids:
			_view.remove_block_visual(occupant_id)
		EventBus.block_removed.emit(block_id, origin, occupant_ids[0] if not occupant_ids.is_empty() else 0)
	elif removal_type == M2DeckOps.REMOVE_LADDER:
		EventBus.block_removed.emit(&"ladder", origin, 0)
	elif removal_type == M2DeckOps.REMOVE_PLATFORM:
		EventBus.block_removed.emit(&"platform", origin, 0)
	elif removal_type == M2DeckOps.REMOVE_CANTILEVER:
		EventBus.block_removed.emit(&"cantilever", origin, 0)
	elif removal_type == M2DeckOps.REMOVE_PARTITION:
		EventBus.block_removed.emit(&"partition", origin, 0)
	else:
		EventBus.block_removed.emit(&"deck", origin, 0)

	var refund: int = int(applied["refund"])
	# 1×2 上层甲板按列键 (x, deck_idx) 严格只退一次款：
	# 同一段甲板（segment_id 唯一）只允许发一次退款，杜绝上下两格各退一次。
	var segment_id: int = int(applied.get("segment_id", 0))
	if segment_id > 0:
		if _refunded_segment_ids.has(segment_id):
			refund = 0
		else:
			_refunded_segment_ids[segment_id] = true
	if _economy != null and refund > 0:
		_economy.add_scrap(refund, ScrapEconomy.REASON_REFUND)
	if _economy != null and removal_type == M2DeckOps.REMOVE_FURNITURE and block_id != &"":
		var jade_refund: int = get_furniture_jade_cost(block_id)
		if jade_refund > 0:
			_economy.add_spirit_jade(jade_refund, ScrapEconomy.REASON_REFUND)
	# 退款入账后再压栈：撤销时按本次实际收支增量逆向应用，不覆盖期间事件/祈愿收益。
	_push_undo_snapshot(undo_snap)

	EventBus.grid_changed.emit()
	# 拆除成功立即重算同格预览并清除旧提示，不必等待下一次鼠标移动。
	if _mode == BuildMode.REMOVE and _enabled and _has_mouse_hover:
		_update_preview_at_cell(cell, &"")
	if removed_support > 0.0 and _ops != null and _ops.physics != null:
		var introduced_shortfall: bool = false
		for floor_index: int in _ops.physics.get_structural_shortfall_floors():
			if not shortfall_before.has(floor_index):
				introduced_shortfall = true
				break
		if introduced_shortfall:
			EventBus.event_toast.emit(_ops.physics.get_removed_support_warning(), &"")
	if info.get("source", false):
		warn_if_no_power()
	return true


func warn_if_no_power() -> void:
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		var card: BlockDefinition = _catalog.get(occ.block_type)
		if card != null and card.is_power_source:
			return
	EventBus.event_toast.emit("船上当前没有电源，抽水泵入夜将无法工作", &"")


func preview_card() -> BlockDefinition:
	return _current_definition() if _enabled and _mode == BuildMode.FURNITURE else null


## 角色所在格：建造时禁止压人。
func _on_player_cell_changed(cell: Vector2i) -> void:
	_actor_cell = cell


## 家具被危机挤毁：同步销毁视觉节点。
func _on_furniture_crushed(occupant_id: int, _cell: Vector2i) -> void:
	if _view != null:
		_view.remove_block_visual(occupant_id)


## 家具实例退款：优先实付 paid_scrap（-1 旧档哨兵回退卡表原价；合法实付 0 退 0）。
func _occupant_refund(occupant: GridModel.Occupant, fallback_block_id: StringName) -> int:
	if occupant != null and occupant.paid_scrap >= 0:
		return occupant.paid_scrap
	return _furniture_refund(fallback_block_id)


## 家具原价（未计折扣，供报价基准）。
func _furniture_cost(block_id: StringName) -> int:
	var ops_cost: int = _ops.get_furniture_cost(block_id) if _ops != null else 0
	if ops_cost > 0:
		return ops_cost
	return int((_furniture_meta.get(block_id, {}) as Dictionary).get("cost", 0))


func _furniture_refund(block_id: StringName) -> int:
	var ops_refund: int = _ops.get_furniture_refund(block_id) if _ops != null else 0
	if ops_refund > 0:
		return ops_refund
	return int((_furniture_meta.get(block_id, {}) as Dictionary).get("cost", 0))


func _on_grid_changed() -> void:
	# 拆除成功、撤销、网格变化后立即清除预览去重缓存，保证同一坐标重新计算提示。
	_last_preview_key = ""
	_remove_edge_kind = &""
	_remove_edge_cell = Vector2i(-1, -1)
	if _view != null:
		_view.sync_block_visual_positions()
		_view.refresh_cells()


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)


func _on_build_mode_changed(mode: int) -> void:
	stroke.clear()
	if not _enabled:
		_mode = BuildMode.NONE
		if _view != null:
			_view.hide_preview()
			_view.set_highlight_cells([])
		return
	_mode = mode
	if mode == BuildMode.NONE:
		_selected_id = &""
		EventBus.block_selection_changed.emit(&"")
		if _view != null:
			_view.hide_preview()
		_emit_preview(PreviewState.OK, Vector2i(-1, -1), OK, M2DeckOps.DETAIL_NONE)
		return
	# 换工具后立刻刷新悬停预览：不必等鼠标移动。
	_update_preview()


func _on_build_tool_cancel_requested() -> void:
	if _enabled:
		cancel_tool()


## 白昼空手态右键轻点：直接复用 [X] 拆除同一套拾取与合法拆除管线（100% 退料 + 不可拆保护 + 撤销栈）。
## 仅在白昼启用、无模态弹窗（process_unhandled_input 被关闭）且当前为空手态时生效。
func _on_build_context_remove_requested(screen_pos: Vector2) -> void:
	if not _enabled or _grid == null or _view == null:
		return
	if not is_inside_tree() or not is_processing_unhandled_input():
		return
	if _mode != BuildMode.NONE:
		return
	_try_context_remove_at_screen(screen_pos)


func _try_context_remove_at_screen(screen_pos: Vector2) -> bool:
	if not _enabled or _grid == null or _view == null or _mode != BuildMode.NONE:
		return false
	if _ops == null:
		return remove_at(pick_target(screen_pos))
	var picked: Dictionary = _pick_removal_target(screen_pos)
	var cell: Vector2i = picked["cell"] as Vector2i
	var edge: StringName = picked["edge"] as StringName
	# 光标格上压着家具/挂件时优先拆家具，避免点在家具边缘误触楼板/隔墙。
	if edge != &"" and not _grid.get_occupants_at(cell).is_empty():
		edge = &""
	var info: Dictionary = _removal_info_at(cell, edge)
	if StringName(info.get("reason", &"")) == M2DeckOps.ERR_NO_TARGET:
		return false
	return _try_remove_m2(cell, edge)


## 实体阻挡方块放置后：若主角所在格已不可站立，按 HullReachability 锚点优先迁移到最近可达站立格。
func _relocate_displaced_player() -> void:
	if _grid == null:
		return
	var current: Vector2i = Vector2i(-1, -1)
	if player != null and is_instance_valid(player):
		current = player.get_grid_cell()
	elif _actor_cell.x >= 0:
		current = _actor_cell
	if current.x < 0 or CrewNavigator.can_stand(_grid, _ops, current):
		return
	var anchor: Vector2i = HullReach.default_access_anchor(_grid, _ops)
	var safe: Vector2i = CrewNavigator.find_nearest_standable_cell(_grid, _ops, current, anchor)
	if safe.x < 0:
		return
	if player != null and is_instance_valid(player):
		player.relocate_to_cell(safe)
	else:
		_actor_cell = safe


func _on_camera_changed(_arg: Variant = null) -> void:
	if _enabled and _has_mouse_hover:
		_update_preview()


func _capture_undo_snapshot(label: String) -> Dictionary:
	if _undo_stack == null or not _enabled:
		return {}
	return _undo_stack.capture_snapshot(label)


func _push_undo_snapshot(snap: Dictionary) -> void:
	if _undo_stack != null and not snap.is_empty():
		_undo_stack.push_snapshot(snap)


func _removal_action_label(removal_type: StringName) -> String:
	match removal_type:
		M2DeckOps.REMOVE_FURNITURE:
			return "拆除家具"
		M2DeckOps.REMOVE_DECK:
			return "拆除甲板"
		M2DeckOps.REMOVE_LADDER:
			return "拆除梯子"
		M2DeckOps.REMOVE_PLATFORM:
			return "拆除平台"
		M2DeckOps.REMOVE_CANTILEVER:
			return "拆除外部挑台"
		M2DeckOps.REMOVE_PARTITION:
			return "拆除隔墙"
		M2DeckOps.REMOVE_FLOOR:
			return "拆开楼板"
	return "拆除结构"


func _exit_tree() -> void:
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)
	if EventBus.build_mode_changed.is_connected(_on_build_mode_changed):
		EventBus.build_mode_changed.disconnect(_on_build_mode_changed)
	if EventBus.block_selection_requested.is_connected(_on_selection_requested):
		EventBus.block_selection_requested.disconnect(_on_selection_requested)
	if EventBus.player_cell_changed.is_connected(_on_player_cell_changed):
		EventBus.player_cell_changed.disconnect(_on_player_cell_changed)
	if EventBus.furniture_crushed.is_connected(_on_furniture_crushed):
		EventBus.furniture_crushed.disconnect(_on_furniture_crushed)
	if EventBus.camera_mode_changed.is_connected(_on_camera_changed):
		EventBus.camera_mode_changed.disconnect(_on_camera_changed)
	if EventBus.camera_zoom_changed.is_connected(_on_camera_changed):
		EventBus.camera_zoom_changed.disconnect(_on_camera_changed)
	if EventBus.build_tool_cancel_requested.is_connected(_on_build_tool_cancel_requested):
		EventBus.build_tool_cancel_requested.disconnect(_on_build_tool_cancel_requested)
	if EventBus.build_context_remove_requested.is_connected(_on_build_context_remove_requested):
		EventBus.build_context_remove_requested.disconnect(_on_build_context_remove_requested)
