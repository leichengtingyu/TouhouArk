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
	## 第 19 棒：[M] 白昼建筑搬移（仅占位重排，零费、不入撤销快照、可 Ctrl+Z 逆向搬回）。
	MOVE = 10,
}

## 第 19 棒：搬移子状态机（IDLE ↔ MOVE_PICK → MOVE_PLACE → 提交后回 MOVE_PICK；中断统一走 cancel_move()）。
enum MoveState {
	IDLE = 0,
	## 已进入 [M]，等待左键点选要搬移的设施。
	MOVE_PICK = 1,
	## 已拿起目标，正带着落点预览找位置（左键放下 / 右键或 Esc 取消 / [Tab] 重选候选）。
	MOVE_PLACE = 2,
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
## 建造工具的快捷键（白昼专用；梯子改绑 L 与 W/A/S/D 移动键彻底解耦，互不冲突）。
const TOOL_KEYS: Array = [KEY_Q, KEY_L, KEY_E, KEY_R, KEY_T, KEY_Y, KEY_X, KEY_B, KEY_M]
const TOOL_MODES: Array = [
	BuildMode.EXPAND_DECK,
	BuildMode.BUILD_LADDER,
	BuildMode.BUILD_UPPER,
	BuildMode.TOGGLE_FLOOR,
	BuildMode.BUILD_PLATFORM,
	BuildMode.BUILD_PARTITION,
	BuildMode.REMOVE,
	BuildMode.CANTILEVER,
	BuildMode.MOVE,
]
const TOOL_KEY_LABELS: Array = ["Q", "L", "E", "R", "T", "Y", "X", "B", "M"]
## 角色移动键：白昼手动操控时绝不作为任何建造工具切换键（与梯子改绑 L 后的硬保险）。
const MOVEMENT_KEYS: Array = [KEY_W, KEY_A, KEY_S, KEY_D]
const OK: StringName = &"ok"
const REASON_NO_SCRAP: StringName = &"not_enough_scrap"
const REASON_NO_SPIRIT_JADE: StringName = &"not_enough_spirit_jade"
const REASON_MAX_PER_SHIP: StringName = &"max_per_ship_reached"
const REASON_FLAG_LOCKED: StringName = &"required_flag_locked"
const REASON_ACTOR_STANDING: StringName = &"actor_standing_here"
const REASON_COMPARTMENT_HAS_PUMP: StringName = &"compartment_has_pump"
## 耗电设施预览：船上无运行电源或悬停格未被供电覆盖时的直白提示。
const POWER_WARNING_NO_COVERAGE: String = "当前无供电覆盖，需先在附近建造配电箱"
## 第 19 棒：搬移目标非法时的原因码（HUD 会翻译成直白文案）。
const MOVE_REASON_NO_TARGET: StringName = &"move_no_target"
const MOVE_REASON_UNREACHABLE: StringName = &"move_device_uninteractable"
const MOVE_REASON_REF_GONE: StringName = &"move_target_gone"
## 第 19 棒：实体落定后角色在全船找不到任何安全可站立格时原子拒绝。
const MOVE_REASON_NO_SAFE_CELL: StringName = &"move_no_safe_cell"
## 第 19 棒：搬移态提示中「锁定对象」的显示上限，防止超长名撑爆单行状态栏。
const MOVE_HINT_NAME_MAX_CHARS: int = 16
const MOVE_HINT_PICK_IDLE: String = "搬移：左键点选要搬移的设施（[M]/右键退出）"

var _grid: GridModel = null
var _view: GridView = null
var _catalog: Dictionary = {}
var _selected_id: StringName = &""
var _enabled: bool = false

## M2 扩展（未接入时保持纯 M1 行为）。
var _ops: M2DeckOps = null
var _economy: ScrapEconomy = null
var _flood: FloodSystem = null
var _artworks: ArtworkSystem = null
var _event_system: EventSystem = null
var _portal_network: PortalNetwork = null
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

## —— 第 19 棒：[M] 白昼建筑搬移上下文（均只在白昼 MOVE 态非空）——
var _move_state: int = MoveState.IDLE
var _move_occupant_id: int = GridModel.NO_OCCUPANT
var _move_occupant_ref: GridModel.Occupant = null
var _move_card: BlockDefinition = null
var _move_from_origin: Vector2i = Vector2i(-1, -1)
var _move_from_row_step: int = 1
var _move_size: Vector2i = Vector2i.ONE
var _move_slot_layer: StringName = &""
## 抓取偏移（格坐标）：落点原点 = 悬停格 - 本偏移，保留点选时抓住的相对位置。
var _move_grab_offset: Vector2i = Vector2i.ZERO
## 最近一次悬停格（MOVE_PLACE 预判与传送门联动使用）。
var _move_hover_cell: Vector2i = Vector2i(-1, -1)
## 同格多对象时的候选队列（按拆除优先级排序：墙挂优先，其次地面实体/地垫）。
var _move_candidates: Array[int] = []
var _move_candidate_index: int = -1
## 上一次发出的搬移态提示文本（去重，避免每帧重复广播）。
var _last_move_hint: String = ""
## 最近一次 MOVE_PICK 悬停到的候选格（避免同一格反复重排候选）。
var _last_move_pick_cell: Vector2i = Vector2i(-1, -1)
## MOVE_PICK 态当前锁定候选所在格与用于 Tab 循环的同格去重标记。
var _move_pick_cell: Vector2i = Vector2i(-1, -1)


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


func bind_artwork_system(art: ArtworkSystem) -> void:
	_artworks = art


## 绑定白昼建造原子撤销栈。
func bind_undo_stack(stack: BuildUndoStack) -> void:
	_undo_stack = stack


func get_undo_stack() -> BuildUndoStack:
	return _undo_stack


## 统一撤销入口（HUD 可视化按钮与 Ctrl+Z 共用）。
func request_undo() -> bool:
	if _mode == BuildMode.MOVE and _move_state == MoveState.MOVE_PLACE:
		# 第 19 棒：拿起期间 Ctrl+Z 仅取消当前搬移预览，不消费旧撤销栈。
		cancel_move_preview()
		return false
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
	# 第 19 棒：切夜/读档/重试/退出统一先中断搬移上下文（幂等）。
	cancel_move()
	_enabled = new_phase == GameCycle.Phase.DAY
	if _undo_stack != null:
		_undo_stack.set_phase(new_phase)
	if not _enabled:
		_move_state = MoveState.IDLE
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
	elif _mode == BuildMode.MOVE:
		_move_state = MoveState.MOVE_PICK
		_emit_move_hint(MOVE_HINT_PICK_IDLE)


## 切换建造模式。工具栏通过 EventBus.build_mode_changed 也能触发。
func set_mode(mode: int) -> void:
	if _mode == BuildMode.MOVE or mode == BuildMode.MOVE:
		# 第 19 棒：任何切模式都先统一幂等收口搬移上下文。
		cancel_move()
		if mode != BuildMode.MOVE:
			_move_state = MoveState.IDLE
			_emit_move_hint("")
	_mode = mode
	if mode == BuildMode.NONE:
		_selected_id = &""
		EventBus.block_selection_changed.emit(&"")
		if _view != null:
			_view.hide_preview()
	elif mode == BuildMode.MOVE:
		# 进入 MOVE 清空选中暂存（不影响家具选中态记忆），准备点选搬移目标。
		if _selected_id != &"":
			_selected_id = &""
			EventBus.block_selection_changed.emit(&"")
		_last_move_pick_cell = Vector2i(-1, -1)
		_move_state = MoveState.MOVE_PICK if _enabled else MoveState.IDLE
		if _view != null:
			_view.set_highlight_cells([])
	EventBus.build_mode_changed.emit(mode)


## 取消当前选中的建造/删除工具，切回无工具态。
func cancel_tool() -> void:
	cancel_move()
	_move_state = MoveState.IDLE
	set_mode(BuildMode.NONE)
	_emit_preview(PreviewState.OK, Vector2i(-1, -1), OK, M2DeckOps.DETAIL_NONE)


func get_mode() -> int:
	return _mode


## 当前选中的方块 id。
func get_selected_id() -> StringName:
	return _selected_id


var stroke := preload("res://scenes/build_stroke.gd").new()


## 第 19 棒：搬移拾取态独占 [Tab]（同格多对象循环切换），在 _input 阶段消费避免镜头误切视角。
func _input(event: InputEvent) -> void:
	if not _enabled or _grid == null or _view == null:
		return
	if not is_processing_unhandled_input():
		return
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode != KEY_TAB:
		return
	if key_event.ctrl_pressed or key_event.meta_pressed or key_event.alt_pressed:
		return
	if _mode != BuildMode.MOVE or _move_state != MoveState.MOVE_PICK:
		return
	cycle_move_candidate()
	if is_inside_tree() and get_viewport() != null:
		get_viewport().set_input_as_handled()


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
		if _mode == BuildMode.MOVE:
			# 搬移不参与笔刷拖拽：只更新落点预览，拖拽不误提交。
			_update_preview_at_cell(hover, hover_edge)
			return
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
			if _mode == BuildMode.MOVE:
				# 搬移：点选 / 放下一律走独立入口，不进入笔刷、不误拆。
				_move_click_at(cell)
				return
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
					if _mode == BuildMode.MOVE:
						# 搬移态右键轻点：只取消拿起（退回 MOVE_PICK），不退出工具、不误拆。
						cancel_move_preview()
					elif _mode != BuildMode.NONE:
						cancel_tool()
					else:
						_try_context_remove_at_screen(mouse_event.position)


func _paint_cell(cell: Vector2i) -> void:
	if _mode == BuildMode.MOVE:
		return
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
		BuildMode.MOVE:
			_move_click_at(cell)
		_:
			place_at(cell)


func _handle_key(keycode: Key) -> void:
	if MOVEMENT_KEYS.has(keycode):
		return
	var index: int = SELECTION_KEYS.find(keycode)
	if index >= 0:
		_on_selection_requested(selection_ids[index])
		return
	if keycode == KEY_X:
		if _mode == BuildMode.REMOVE:
			cancel_tool()
		else:
			set_mode(BuildMode.REMOVE)
		return
	if keycode == KEY_M:
		# 第 19 棒：[M] 切换搬移工具；已在搬移态则退出工具。
		if _mode == BuildMode.MOVE:
			cancel_tool()
		else:
			set_mode(BuildMode.MOVE)
		return
	if keycode == KEY_TAB:
		# 仅在搬移拾取态消费 Tab（_input 已优先拦截；此处兜底直接调用 _handle_key 的单测）。
		if _mode == BuildMode.MOVE and _move_state == MoveState.MOVE_PICK:
			cycle_move_candidate()
		return
	var tool_index: int = TOOL_KEYS.find(keycode)
	if tool_index >= 0:
		set_mode(int(TOOL_MODES[tool_index]))


## 切换当前选中的方块。返回是否切换成功。
func select_block(block_id: StringName) -> bool:
	if not _catalog.has(block_id):
		push_warning("BuildController: 未知方块 %s" % block_id)
		return false
	if _grid != null and not _grid.is_tier_unlocked(_catalog[block_id]):
		EventBus.placement_rejected.emit(&"tier_locked", Vector2i.ZERO, Vector2i.ONE)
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
	if select_block(block_id):
		set_mode(BuildMode.FURNITURE)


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
	if _mode == BuildMode.MOVE:
		_update_move_preview_at_cell(cell)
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
			preview.get("access_unreachable_cells", []),
			preview.get("footprint_cells", [])
		)
		if _mode == BuildMode.FURNITURE:
			var ghost_card: BlockDefinition = _current_definition()
			var ghost_base: Vector2i = FurnitureSpace.placement_origin(_ops, cell, ghost_card) if (_ops != null and ghost_card != null) else cell
			_view.set_preview_ghost(ghost_card, ghost_base)
		else:
			_view.set_preview_ghost(null, Vector2i(-1, -1))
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
	var stability_warning: String = String(preview.get("stability_warning", ""))
	if not stability_warning.is_empty():
		warning_text = stability_warning if warning_text.is_empty() else "%s · %s" % [warning_text, stability_warning]
	var gallery_warning: String = String(preview.get("gallery_warning", ""))
	if not gallery_warning.is_empty():
		warning_text = gallery_warning if warning_text.is_empty() else "%s · %s" % [warning_text, gallery_warning]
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
	if _mode == BuildMode.MOVE:
		return _get_move_preview_state(cell)
	var shape: Dictionary = _preview_shape(cell, picked_edge)
	var result: Dictionary = {
		"state": PreviewState.BAD,
		"reason": OK,
		"detail": M2DeckOps.DETAIL_NONE,
		"cost": 0,
		"affordable": true,
		"origin": shape["origin"],
		"size": shape["size"],
		"footprint_cells": shape.get("footprint_cells", []),
		"power_warning": "",
		"stability_warning": "",
		"gallery_warning": "",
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
	result["stability_warning"] = get_stability_preview_warning(cell)
	result["power_warning"] = get_power_preview_warning(cell)
	result["gallery_warning"] = get_gallery_preview_warning(cell) if reason == OK else ""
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
			if StringName(info.get("type", &"")) != M2DeckOps.REMOVE_FURNITURE or StringName(info.get("reason", &"")) != OK:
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


## 独立稳性与船舷排水分流软预览：与 support_warning 完全分离，只预警绝不阻断建造/搬移/拆除。
func get_stability_preview_warning(cell: Vector2i) -> String:
	if _grid == null or _ops == null or _ops.physics == null or not _grid.is_in_bounds(cell):
		return ""
	var physics: ShipPhysics = _ops.physics
	var m_before := physics.compute_dry_metrics(physics.floor_masses, physics.get_dry_weight(), physics.get_reserve_buoyancy(), physics.flood_fraction)
	var parts: Array[String] = []
	var flood := _resolve_flood_system()
	var d_before: float = flood.get_pump_design_load() if flood != null else 0.0
	if _mode == BuildMode.MOVE:
		if _move_state != MoveState.MOVE_PLACE or _move_occupant_ref == null or _move_card == null:
			return ""
		var dest := _move_destination_origin(cell)
		var occ_m: GridModel.Occupant = _move_occupant_ref
		if dest == occ_m.origin:
			return ""
		var weight_m := physics.get_block_weight(_move_card, occ_m.block_type)
		var fm_m := physics.get_floor_masses()
		var src_sh := physics.get_occupant_floor_shares(occ_m.origin, occ_m.size, occ_m.row_step, _move_card, weight_m, _ops, occ_m.cell_offsets)
		var dst_sh := physics.get_occupant_floor_shares(dest, occ_m.size, occ_m.row_step, _move_card, weight_m, _ops, occ_m.cell_offsets)
		for k: Variant in src_sh.keys():
			var fn := int(k)
			fm_m[fn] = maxf(0.0, float(fm_m.get(fn, 0.0)) - float(src_sh[k]))
		for k2: Variant in dst_sh.keys():
			var fn2 := int(k2)
			fm_m[fn2] = float(fm_m.get(fn2, 0.0)) + float(dst_sh[k2])
		var m_after_m := physics.compute_dry_metrics(fm_m, physics.get_dry_weight(), physics.get_reserve_buoyancy(), physics.flood_fraction)
		var t_move := _preview_draft_delta_text(m_before, m_after_m)
		if not t_move.is_empty():
			parts.append(t_move)
		return " · ".join(parts)

	match _mode:
		BuildMode.FURNITURE:
			var definition := _current_definition()
			if definition == null:
				return ""
			var origin := FurnitureSpace.placement_origin(_ops, cell, definition)
			var row_step := _ops.furniture_step(definition)
			var size := definition.occupied_size()
			var weight := physics.get_block_weight(definition, definition.id)
			var shares := physics.get_occupant_floor_shares(origin, size, row_step, definition, weight, _ops)
			var fm := physics.get_floor_masses()
			for k: Variant in shares.keys():
				var fn := int(k)
				fm[fn] = float(fm.get(fn, 0.0)) + float(shares[k])
			var w_new := physics.get_dry_weight() + weight
			var b_new := physics.get_reserve_buoyancy() + float(definition.buoyancy_bonus)
			if definition.buoyancy_bonus > 0.0:
				parts.append("底层浮力 +%d" % roundi(definition.buoyancy_bonus))
			if definition.traits.has("powered_pump") and flood != null:
				var has_pump_already := flood.has_pump_in_compartment_at(origin)
				var draw_new := float(maxi(1, definition.power_draw))
				var d_after := d_before + (0.0 if has_pump_already else draw_new)
				var g_hp_b := flood.get_pump_diversion_multiplier_for_load(d_before, 1)
				var g_hp_a := flood.get_pump_diversion_multiplier_for_load(d_after, 1)
				if g_hp_a < g_hp_b - 0.0001:
					parts.append("船舷排水分流，高压夜效率预计由 %.0f%% 降至 %.0f%%（增设电源只解决供电不足，减少同时投入的水泵可提高单泵效率）" % [g_hp_b * 100.0, g_hp_a * 100.0])
				elif d_after > d_before and not has_pump_already and d_after <= _pump_free_draw_limit():
					parts.append("水泵总功率将增至 %d，未超高压夜免分流额度" % roundi(d_after))
			var m_after := physics.compute_dry_metrics(fm, w_new, b_new, physics.flood_fraction)
			var t_txt := _preview_draft_delta_text(m_before, m_after)
			if not t_txt.is_empty():
				parts.append(t_txt)
		BuildMode.EXPAND_DECK, BuildMode.BUILD_UPPER:
			var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
			if deck == null or _ops.get_built_columns(deck.index).has(cell.x):
				return ""
			var draft: Dictionary = physics.config.buoyancy_draft
			var col_w := float(draft.deck_column_weight)
			var b_add := float(draft.base_buoyancy_per_hull_cell) if deck.index == 0 else 0.0
			var fm_e := physics.get_floor_masses()
			var fnum := deck.index + 1
			fm_e[fnum] = float(fm_e.get(fnum, 0.0)) + col_w
			var cap_delta_e := _preview_water_capacity_delta(deck, cell.x, false, flood)
			var m_after_e := physics.compute_dry_metrics(fm_e, physics.get_dry_weight() + col_w, physics.get_reserve_buoyancy() + b_add, _preview_flood_fraction_after(cap_delta_e, flood, physics))
			if b_add > 0.0:
				parts.append("底层浮力 +%d" % roundi(b_add))
			var t_e := _preview_draft_delta_text(m_before, m_after_e)
			if not t_e.is_empty():
				parts.append(t_e)
		BuildMode.REMOVE:
			var info := _removal_info_at(cell)
			var rtype := StringName(info.get("type", &""))
			if rtype == M2DeckOps.REMOVE_FURNITURE:
				var ids: Array = info.get("occupant_ids", [])
				if ids.is_empty():
					return ""
				var occ: GridModel.Occupant = _grid.get_occupant(int(ids[0]))
				if occ == null:
					return ""
				var card: BlockDefinition = _catalog.get(occ.block_type)
				var weight_r := physics.get_block_weight(card, occ.block_type)
				var shares_r := physics.get_occupant_floor_shares(occ.origin, occ.size, occ.row_step, card, weight_r, _ops, occ.cell_offsets)
				var fm_r := physics.get_floor_masses()
				for k: Variant in shares_r.keys():
					var fn := int(k)
					fm_r[fn] = maxf(0.0, float(fm_r.get(fn, 0.0)) - float(shares_r[k]))
				var b_loss := float(card.buoyancy_bonus) if card != null else 0.0
				if card != null and card.buoyancy_bonus > 0.0:
					parts.append("底层浮力将减少 %d" % roundi(card.buoyancy_bonus))
				if card != null and card.span_stress_reduction > 0.0:
					var wave_after := _predict_wave_without_relief(card.span_stress_reduction)
					if wave_after > physics.wave + 0.0001:
						parts.append("外缘浪压将上升（%.2f 升至 %.2f）" % [physics.wave, wave_after])
				if card != null and card.traits.has("powered_pump") and flood != null:
					var d_after_r := d_before
					var pump_draw_r := float(maxi(1, card.power_draw))
					if flood.is_pump_cell_effective(occ.origin):
						d_after_r = maxf(0.0, d_before - pump_draw_r + _replacement_pump_draw_after_removal(occ, flood))
					var gr_b := flood.get_pump_diversion_multiplier_for_load(d_before, 1)
					var gr_a := flood.get_pump_diversion_multiplier_for_load(d_after_r, 1)
					if gr_a > gr_b + 0.0001:
						parts.append("减少同时投入的泵后，高压夜排水分流效率预计由 %.0f%% 升至 %.0f%%" % [gr_b * 100.0, gr_a * 100.0])
					elif gr_a < gr_b - 0.0001:
						parts.append("接替泵投入后，高压夜排水分流效率预计由 %.0f%% 降至 %.0f%%（水泵总功率预计由 %d 变为 %d）" % [gr_b * 100.0, gr_a * 100.0, roundi(d_before), roundi(d_after_r)])
				var m_after_r := physics.compute_dry_metrics(fm_r, physics.get_dry_weight() - weight_r, physics.get_reserve_buoyancy() - b_loss, physics.flood_fraction)
				var t_r := _preview_draft_delta_text(m_before, m_after_r)
				if not t_r.is_empty():
					parts.append(t_r)
			elif rtype == M2DeckOps.REMOVE_DECK:
				var deck_r: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
				if deck_r != null:
					var draft_r: Dictionary = physics.config.buoyancy_draft
					var cw_r := float(draft_r.deck_column_weight)
					var b_sub := float(draft_r.base_buoyancy_per_hull_cell) if deck_r.index == 0 else 0.0
					var fm_dr := physics.get_floor_masses()
					var fn_dr := deck_r.index + 1
					fm_dr[fn_dr] = maxf(0.0, float(fm_dr.get(fn_dr, 0.0)) - cw_r)
					var cap_delta_dr := _preview_water_capacity_delta(deck_r, cell.x, true, flood)
					var m_after_dr := physics.compute_dry_metrics(fm_dr, maxf(0.0, physics.get_dry_weight() - cw_r), maxf(0.0, physics.get_reserve_buoyancy() - b_sub), _preview_flood_fraction_after(cap_delta_dr, flood, physics))
					var t_dr := _preview_draft_delta_text(m_before, m_after_dr)
					if not t_dr.is_empty():
						parts.append(t_dr)
	return " · ".join(parts)


func _pump_free_draw_limit() -> float:
	if _ops != null and _ops.physics != null:
		return float(_ops.physics.config.get("pump_group_load", {}).get("free_power_draw", 4))
	return 4.0


## 展厅适配变化的非阻断软提示：与 support_warning / stability_warning / power_warning 完全分离。
## 覆盖建造放入电源/水泵、搬移([M])搬走电源/水泵或画框、拆除电源/水泵；仅提示，绝不阻断。
func get_gallery_preview_warning(cell: Vector2i) -> String:
	if _grid == null or _ops == null or not _grid.is_in_bounds(cell):
		return ""
	var art: ArtworkSystem = _resolve_artwork_system()
	var flood: FloodSystem = _resolve_flood_system()
	if art == null or flood == null or not art.is_spatial_enabled():
		return ""
	match _mode:
		BuildMode.FURNITURE:
			var def: BlockDefinition = _current_definition()
			if def == null or def.blocks_water:
				return ""
			var added_caps: Dictionary = _gallery_caps_for(def, null)
			if added_caps.is_empty():
				return ""
			var origin_f: Vector2i = FurnitureSpace.placement_origin(_ops, cell, def)
			var comp_f: int = flood.get_compartment_id_for_cell(origin_f)
			return art.get_facility_gallery_hint_for_comp(comp_f, added_caps, {}, false)
		BuildMode.REMOVE:
			var info: Dictionary = _removal_info_at(cell, _picked_removal_edge(cell))
			if StringName(info.get("type", &"")) != M2DeckOps.REMOVE_FURNITURE:
				return ""
			var excl_r: Dictionary = {}
			var comp_r: int = -1
			for id_v: Variant in (info.get("occupant_ids", []) as Array):
				var oid_r: int = int(id_v)
				var occ_r: GridModel.Occupant = _grid.get_occupant(oid_r)
				if occ_r == null:
					continue
				excl_r[oid_r] = true
				if comp_r < 0:
					comp_r = flood.get_compartment_id_for_cell(occ_r.origin)
			if excl_r.is_empty() or comp_r < 0:
				return ""
			return art.get_facility_gallery_hint_for_comp(comp_r, {}, excl_r, true)
		BuildMode.MOVE:
			if _move_state != MoveState.MOVE_PLACE or _move_occupant_ref == null or _move_card == null:
				return ""
			var dest: Vector2i = _move_destination_origin(cell)
			var src_origin: Vector2i = _move_from_origin if _move_from_origin.x >= 0 else _move_occupant_ref.origin
			if dest == src_origin or not _grid.is_in_bounds(dest):
				return ""
			var excl_m: Dictionary = {_move_occupant_ref.id: true}
			var comp_old: int = flood.get_compartment_id_for_cell(src_origin)
			var comp_new: int = flood.get_compartment_id_for_cell(dest)
			if _move_occupant_ref.has_trait("art_frame") or _move_card.traits.has("art_frame"):
				return art.get_frame_move_gallery_hint(_move_occupant_ref.id, dest)
			if def_blocks_water_gallery(_move_card):
				return ""
			var added_m: Dictionary = _gallery_caps_for(_move_card, _move_occupant_ref)
			if added_m.is_empty():
				return ""
			var parts_m: PackedStringArray = PackedStringArray()
			if comp_old != comp_new:
				var h_old: String = art.get_facility_gallery_hint_for_comp(comp_old, {}, excl_m, true)
				if h_old != "":
					parts_m.append(h_old)
			var h_new: String = art.get_facility_gallery_hint_for_comp(comp_new, added_m, excl_m, false)
			if h_new != "":
				parts_m.append(h_new)
			return " · ".join(parts_m)
	return ""


static func def_blocks_water_gallery(def: BlockDefinition) -> bool:
	return def == null or def.blocks_water


static func _gallery_caps_for(def: BlockDefinition, occ: GridModel.Occupant) -> Dictionary:
	var out: Dictionary = {}
	if def != null and (def.is_power_source or def.traits.has("main_breaker") or (occ != null and occ.has_trait("main_breaker"))):
		out["power_source"] = true
	if (def != null and def.traits.has("powered_pump")) or (occ != null and occ.has_trait("powered_pump")):
		out["powered_pump"] = true
	return out


func _preview_water_capacity_delta(deck: M2DeckOps.DeckInfo, col: int, removing: bool, flood: FloodSystem) -> float:
	if deck == null or flood == null or _grid == null:
		return 0.0
	var rows: Array[int] = [deck.window_row, deck.floor_row]
	var count := 0
	if removing:
		for comp: FloodSystem.Compartment in flood.get_compartments():
			for c: Vector2i in comp.cells:
				if c.x == col and rows.has(c.y):
					count += 1
		return -float(count)
	for y: int in rows:
		if not _grid.blocks_water_at(Vector2i(col, y)):
			count += 1
	return float(count)


func _preview_flood_fraction_after(cap_delta: float, flood: FloodSystem, physics: ShipPhysics) -> float:
	if flood == null or physics == null:
		return physics.flood_fraction if physics != null else 0.0
	var cap_after := maxf(0.001, flood.get_ship_water_capacity_vol() + cap_delta)
	var real_frac := clampf(flood.get_ship_water_volume() / cap_after, 0.0, 1.0)
	return clampf(real_frac * physics.sink_pressure_mult, 0.0, 1.0)


func _replacement_pump_draw_after_removal(removed_occ: GridModel.Occupant, flood: FloodSystem) -> float:
	if removed_occ == null or flood == null or _grid == null:
		return 0.0
	var comp := flood.get_compartment_at(removed_occ.origin)
	if comp == null:
		return 0.0
	var pump_origins: Array[Vector2i] = []
	for cc: Vector2i in comp.cells:
		for other: GridModel.Occupant in _grid.get_occupants_at(cc):
			if other.id == removed_occ.id or other.origin != cc or pump_origins.has(other.origin):
				continue
			var has_pump_trait := false
			for t: Variant in other.traits:
				if str(t) == "powered_pump":
					has_pump_trait = true
					break
			if has_pump_trait:
				pump_origins.append(other.origin)
	pump_origins.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y > b.y
		return a.x < b.x
	)
	if pump_origins.is_empty():
		return 0.0
	var repl_occ := _grid.get_occupant(_grid.get_occupant_id_at(pump_origins[0]))
	var repl_card: BlockDefinition = _catalog.get(repl_occ.block_type) if repl_occ != null else null
	return float(repl_card.power_draw) if repl_card != null and repl_card.power_draw >= 1 else 1.0


func _predict_wave_without_relief(removal_relief: float) -> float:
	var physics: ShipPhysics = _ops.physics
	var stress: Dictionary = physics.config.span_stress
	var excess := maxi(physics.excess, 0)
	var raw_wave := 1.0
	if excess > 0:
		raw_wave = minf(float(stress.max_outer_wave_mult), float(stress.first_outer_wave_mult) + float(excess - 1) * float(stress.wave_step))
	var relief_total := 0.0
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		var c: BlockDefinition = _catalog.get(occ.block_type)
		if c != null:
			relief_total += c.span_stress_reduction
	return maxf(1.0, raw_wave - maxf(0.0, relief_total - removal_relief))


func _preview_draft_delta_text(m_before: Dictionary, m_after: Dictionary) -> String:
	var r_b := float(m_before["r_dry"]) * 100.0
	var r_a := float(m_after["r_dry"]) * 100.0
	var tier_b := str(m_before["tier_label"])
	var tier_a := str(m_after["tier_label"])
	var lbl_b := str(m_before["label"])
	var lbl_a := str(m_after["label"])
	var parts: Array[String] = []
	if lbl_a != lbl_b and lbl_a != "重心平稳":
		parts.append(lbl_a)
	if tier_a != tier_b:
		if r_a > r_b:
			parts.append("吃水将升至%s" % tier_a)
		else:
			parts.append("吃水将回落至%s" % tier_a)
	if absf(r_a - r_b) >= 0.05:
		var verb := "升至" if r_a > r_b else "降至"
		parts.append("干船吃水将由 %.2f%% %s %.2f%%" % [r_b, verb, r_a])
	if lbl_a != "重心平稳" and (lbl_a != lbl_b or r_a > r_b):
		parts.append("建议改放一/二层（下放重机、加宽底层或装浮筒）")
	return "，".join(parts)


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
	var blocked: Dictionary = {}
	for probe: Vector2i in definition.get_occupied_cells(origin, step):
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
	var footprint: Array[Vector2i] = []
	match _mode:
		BuildMode.FURNITURE:
			var definition: BlockDefinition = _current_definition()
			if definition != null:
				size = definition.size
				if not definition.cell_offsets.is_empty():
					footprint = definition.get_occupied_cells(FurnitureSpace.placement_origin(_ops, cell, definition))
				if _ops != null:
					var anchor := FurnitureSpace.placement_origin(_ops, cell, definition)
					var box := FurnitureSpace.visual_bounds(anchor, definition.occupied_size(), _ops.furniture_step(definition))
					origin = box.position
					size = box.size
		BuildMode.REMOVE:
			var ids: Array = _removal_info_at(cell, picked_edge).get("occupant_ids", [])
			if not ids.is_empty():
				var occ := _grid.get_occupant(ids[0])
				if not occ.cell_offsets.is_empty():
					footprint = occ.get_occupied_cells()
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
		BuildMode.MOVE:
			if _move_state == MoveState.MOVE_PLACE and _move_occupant_ref != null:
				var dest: Vector2i = _move_destination_origin(cell)
				var move_box: Rect2i = FurnitureSpace.visual_bounds(dest, _move_size, _move_from_row_step)
				origin = move_box.position
				size = move_box.size
			elif _move_state == MoveState.MOVE_PICK:
				var pick_id: int = _peek_move_candidate_for_cell(cell)
				var pick_occ: GridModel.Occupant = _grid.get_occupant(pick_id) if _grid != null else null
				if pick_occ != null:
					var pick_box: Rect2i = FurnitureSpace.visual_bounds(pick_occ.origin, pick_occ.size, pick_occ.row_step)
					origin = pick_box.position
					size = pick_box.size
	return {"origin": origin, "size": size, "footprint_cells": footprint}


## 统一建造报价：委托 ScrapEconomy.quote_build_cost（读取共享 scrap_cost_mult，正数最低 1）。
func _quote_build_cost(base_cost: int) -> int:
	if _economy != null:
		return _economy.quote_build_cost(base_cost)
	return 0 if base_cost <= 0 else base_cost


func get_mode_cost_quote(cell: Vector2i) -> int:
	return _mode_cost(cell)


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
		BuildMode.REMOVE, BuildMode.NONE, BuildMode.MOVE:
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
		_is_exterior_placement(definition, cell),
		definition.cell_offsets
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
	var info: Dictionary = _ops.get_removal_info(cell)
	if StringName(info.get("reason", M2DeckOps.OK)) == M2DeckOps.OK and StringName(info.get("type", &"")) == M2DeckOps.REMOVE_DECK:
		var cap: Dictionary = _check_deck_removal_crew_capacity(info, cell)
		if not bool(cap.get("ok", true)):
			info["reason"] = M2DeckOps.ERR_CREW_CAPACITY
	return info


## 白昼拆甲板编制校验：模拟拆除后含船长位的自然编制总槽位不得低于在船总人数（等价于自然同伴槽 >= 当前同伴数）。
func _check_deck_removal_crew_capacity(info: Dictionary, cell: Vector2i) -> Dictionary:
	var crew_sys: CrewSystem = _resolve_crew_system()
	if crew_sys == null or _ops == null:
		return {"ok": true, "onboard": 0, "after_slots": 0}
	var after_columns: int = _ops.count_deck_columns_after_removal(info, cell)
	var after_total_slots: int = crew_sys.get_natural_crew_slots(after_columns) + 1
	var onboard: int = crew_sys.get_onboard_crew_count()
	return {"ok": after_total_slots >= onboard, "onboard": onboard, "after_slots": after_total_slots}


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
			if occ.cell_offsets.is_empty() and occ.row_step < 0 and card != null \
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
		if reject_reason == M2DeckOps.ERR_CREW_CAPACITY:
			var cap: Dictionary = _check_deck_removal_crew_capacity(info, cell)
			EventBus.event_toast.emit("拆除后船员编制不足，当前在船 %d 人（拆除后仅剩 %d 个船员编制槽）" % [
				int(cap.get("onboard", 0)), int(cap.get("after_slots", 0))], &"")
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


## 家具实例退款：优先实付 paid_scrap（合法实付 0 退 0）；极旧缺失 paid_scrap 哨兵回退集中配置的历史退款基准，防涨价套利。
func _occupant_refund(occupant: GridModel.Occupant, fallback_block_id: StringName) -> int:
	if occupant != null and occupant.paid_scrap >= 0:
		return occupant.paid_scrap
	if _ops != null:
		return _ops.get_instance_furniture_refund(occupant, fallback_block_id)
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
	# 第 19 棒：搬移中的目标被外部删除/替换时统一中断搬移（幂等）。
	if _move_occupant_id != GridModel.NO_OCCUPANT and _move_occupant_ref != null and _grid != null:
		if _grid.get_occupant(_move_occupant_id) != _move_occupant_ref:
			cancel_move()
	if _view != null:
		_view.sync_block_visual_positions()
		_view.refresh_cells()


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)


func _on_build_mode_changed(mode: int) -> void:
	stroke.clear()
	if not _enabled:
		cancel_move()
		_move_state = MoveState.IDLE
		_mode = BuildMode.NONE
		if _view != null:
			_view.hide_preview()
			_view.set_highlight_cells([])
		return
	_mode = mode
	if mode == BuildMode.NONE:
		cancel_move()
		_move_state = MoveState.IDLE
		_selected_id = &""
		EventBus.block_selection_changed.emit(&"")
		if _view != null:
			_view.hide_preview()
		_emit_preview(PreviewState.OK, Vector2i(-1, -1), OK, M2DeckOps.DETAIL_NONE)
		return
	if mode == BuildMode.MOVE and _move_state == MoveState.IDLE:
		_move_state = MoveState.MOVE_PICK
	# 换工具后立刻刷新悬停预览：不必等鼠标移动。
	_update_preview()


func _on_build_tool_cancel_requested() -> void:
	if not _enabled:
		return
	if _mode == BuildMode.MOVE:
		# 第 19 棒：搬移态右键轻点只取消拿起（退回 MOVE_PICK），不退出工具、不误拆。
		cancel_move_preview()
		return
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
## 返回 false 表示主角被压且全船找不到任何安全可站立格（第 19 棒搬移据此原子拒绝提交）。
func _relocate_displaced_player() -> bool:
	if _grid == null:
		return true
	var current: Vector2i = Vector2i(-1, -1)
	if player != null and is_instance_valid(player):
		current = player.get_grid_cell()
	elif _actor_cell.x >= 0:
		current = _actor_cell
	if current.x < 0 or CrewNavigator.can_stand(_grid, _ops, current):
		return true
	var anchor: Vector2i = HullReach.default_access_anchor(_grid, _ops)
	var safe: Vector2i = CrewNavigator.find_nearest_standable_cell(_grid, _ops, current, anchor)
	if safe.x < 0:
		return false
	if player != null and is_instance_valid(player):
		player.relocate_to_cell(safe)
	else:
		_actor_cell = safe
	return true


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


# ============================================================================
# 第 19 棒：[M] 白昼建筑搬移工具
# ============================================================================

## 可选显式绑定传送门网络（未绑定时从父节点自动解析）。
func bind_portal_network(portals: PortalNetwork) -> void:
	_portal_network = portals


func _resolve_portal_network() -> PortalNetwork:
	if _portal_network != null:
		return _portal_network
	var parent: Node = get_parent()
	if parent != null:
		var raw: Variant = parent.get("_portals")
		if raw is PortalNetwork:
			_portal_network = raw as PortalNetwork
			return _portal_network
	return null


func _resolve_crew_system() -> CrewSystem:
	if crew != null:
		return crew
	var parent: Node = get_parent()
	if parent != null:
		var raw: Variant = parent.get("_crew")
		if raw is CrewSystem:
			crew = raw as CrewSystem
			return crew
	return null


## 解析宿主上的名作系统（用于搬移撤销留档与展厅适配软预览；只读派生提示，不直接改挂画绑定）。
func _resolve_artwork_system() -> ArtworkSystem:
	if _artworks != null and is_instance_valid(_artworks):
		return _artworks
	var host: Node = get_parent()
	while host != null:
		var raw: Variant = host.get("_artworks")
		if raw is ArtworkSystem:
			_artworks = raw as ArtworkSystem
			return _artworks
		host = host.get_parent()
	return null


## 搬移子状态只读查询（自检 / 表现层）。
func get_move_state() -> int:
	return _move_state


## 是否正拿着某个搬移目标（MOVE_PLACE）。
func is_move_placing() -> bool:
	return _enabled and _mode == BuildMode.MOVE and _move_state == MoveState.MOVE_PLACE and _move_occupant_ref != null


## 传送门联动用：搬移拿起态才提供落点配对预览。
func is_move_previewing() -> bool:
	return is_move_placing()


func get_move_locked_occupant_id() -> int:
	return _move_occupant_id


func get_move_locked_name() -> String:
	return _move_display_name(_move_occupant_ref) if _move_occupant_ref != null else ""


func get_move_hint_text() -> String:
	return _last_move_hint


## 第 19 棒：搬移拿到「目标格被模态/覆盖层/调试工具打断」时统一 cancel_move()。
## 在 _process 中轮询（低开销，只在 MOVE 态生效）：双抽屉/账本/玩法图解/事件/挂画/蓝图/导航菜单/
## 测试面板点选工具打开、结算冻结等都会命中。
func _process(_delta: float) -> void:
	if not _enabled or _mode != BuildMode.MOVE:
		return
	_maybe_cancel_move_on_interrupt()


func _maybe_cancel_move_on_interrupt() -> void:
	if _mode != BuildMode.MOVE or not _is_move_context_blocked():
		return
	var had_context: bool = _move_state == MoveState.MOVE_PLACE or _move_occupant_id != GridModel.NO_OCCUPANT
	cancel_move()
	if had_context and _view != null:
		_view.hide_preview()
		_emit_preview(PreviewState.OK, Vector2i(-1, -1), OK, M2DeckOps.DETAIL_NONE)


func _is_move_context_blocked() -> bool:
	if not _enabled or _grid == null:
		return true
	var host: Node = get_parent()
	if host == null:
		return false
	if host.has_method("is_world_hover_blocked") and bool(host.call("is_world_hover_blocked")):
		return true
	if host.has_method("is_event_modal_open") and bool(host.call("is_event_modal_open")):
		return true
	if host.has_method("_is_guide_open") and bool(host.call("_is_guide_open")):
		return true
	if host.has_method("is_navigation_blocked") and bool(host.call("is_navigation_blocked")):
		return true
	var nav_flag: Variant = host.get("is_navigation_blocked")
	if nav_flag is bool and bool(nav_flag):
		return true
	var debug_panel: Variant = host.get("debug_panel")
	if debug_panel != null and debug_panel.get("tool") != null and int(debug_panel.get("tool")) != 0:
		return true
	var voyage_obj: Variant = host.get("voyage")
	if voyage_obj != null and str(voyage_obj.get("run_state")) != "running":
		return true
	return false


## 该占格实例是否可被 [M] 搬移：必须是当前家具目录里有合法定义的占位（隐藏旧卡也可搬，但不得借此解锁新建）。
func _is_movable_occupant(occ: GridModel.Occupant) -> bool:
	if occ == null or _grid == null or _catalog.is_empty():
		return false
	if _grid.get_occupant(occ.id) != occ:
		return false
	if occ.slot_layer == &"":
		return false
	var card: BlockDefinition = _catalog.get(occ.block_type)
	return card != null


## 同格全部可搬移候选：按拆除优先级排序（墙挂 → 地面实体 → 地垫 → 其它），同槽按占位 id 升序确保 [Tab] 循环稳定。
func _collect_movable_candidates(cell: Vector2i) -> Array[int]:
	var out: Array[int] = []
	if _grid == null or _catalog.is_empty() or not _grid.is_in_bounds(cell):
		return out
	var slot_order: Array = [GridModel.SLOT_WALL_MOUNT, GridModel.SLOT_FLOOR_SOLID, GridModel.SLOT_FLOOR_MAT]
	var seen: Dictionary = {}
	var occupants: Array[GridModel.Occupant] = _grid.get_occupants_at(cell)
	for slot: StringName in slot_order:
		var ids: Array[int] = []
		for occ: GridModel.Occupant in occupants:
			if occ.slot_layer == slot and not seen.has(occ.id) and _is_movable_occupant(occ):
				ids.append(occ.id)
		ids.sort()
		for oid: int in ids:
			seen[oid] = true
			out.append(oid)
	for occ: GridModel.Occupant in occupants:
		if seen.has(occ.id) or slot_order.has(occ.slot_layer):
			continue
		if _is_movable_occupant(occ):
			out.append(occ.id)
	return out


func _move_pick_candidate_count(cell: Vector2i) -> int:
	if not _grid.is_in_bounds(cell) or _grid == null:
		return 0
	if cell == _move_pick_cell:
		return _move_candidates.size()
	return _collect_movable_candidates(cell).size()


## 只读取当前格默认候选（不修改候选队列）：优先当前 [Tab] 选中的候选，否则取排序首位。
func _peek_move_candidate_for_cell(cell: Vector2i) -> int:
	if _grid == null or not _grid.is_in_bounds(cell):
		return GridModel.NO_OCCUPANT
	if _move_state == MoveState.MOVE_PICK and cell == _move_pick_cell:
		if _move_candidate_index >= 0 and _move_candidate_index < _move_candidates.size():
			return _move_candidates[_move_candidate_index]
		return GridModel.NO_OCCUPANT
	var list: Array[int] = _collect_movable_candidates(cell)
	return list[0] if not list.is_empty() else GridModel.NO_OCCUPANT


func _refresh_move_pick_candidates(cell: Vector2i) -> void:
	if cell == _move_pick_cell:
		return
	_move_pick_cell = cell
	_move_candidates = _collect_movable_candidates(cell)
	_move_candidate_index = 0 if not _move_candidates.is_empty() else -1


## 第 19 棒：同格多对象时按 [Tab] 循环切换搬移候选（仅 MOVE_PICK 态有效，返回是否发生了切换）。
func cycle_move_candidate() -> bool:
	if not _enabled or _mode != BuildMode.MOVE or _move_state != MoveState.MOVE_PICK or _grid == null:
		return false
	var cell: Vector2i = _move_hover_cell
	if not _grid.is_in_bounds(cell):
		cell = _move_pick_cell
	if not _grid.is_in_bounds(cell):
		return false
	if cell != _move_pick_cell:
		_refresh_move_pick_candidates(cell)
	if _move_candidates.size() <= 1:
		return false
	_move_candidate_index = (_move_candidate_index + 1) % _move_candidates.size()
	if _view != null:
		_update_move_preview_at_cell(cell)
	return true


## 搬移态左键点击：MOVE_PICK 点选目标拿起；MOVE_PLACE 在悬停格落点提交。
func _move_click_at(cell: Vector2i) -> void:
	if not _enabled or _grid == null or _ops == null or _mode != BuildMode.MOVE:
		return
	if _move_state == MoveState.MOVE_PICK:
		var pick_id: int = _peek_move_candidate_for_cell(cell)
		if pick_id == GridModel.NO_OCCUPANT:
			EventBus.placement_rejected.emit(MOVE_REASON_NO_TARGET, cell, Vector2i.ONE)
			return
		_enter_move_place(pick_id, cell)
		return
	if _move_state == MoveState.MOVE_PLACE:
		_commit_move(_move_destination_origin(cell))


## 拿起一个可搬移目标，进入 MOVE_PLACE 并立刻刷新落点预览。
func _enter_move_place(occupant_id: int, clicked_cell: Vector2i) -> bool:
	if _grid == null:
		return false
	var occ: GridModel.Occupant = _grid.get_occupant(occupant_id)
	if occ == null or not _is_movable_occupant(occ):
		return false
	var card: BlockDefinition = _catalog.get(occ.block_type)
	if card == null:
		return false
	_move_occupant_id = occ.id
	_move_occupant_ref = occ
	_move_card = card
	_move_from_origin = occ.origin
	_move_from_row_step = occ.row_step
	_move_size = occ.size
	_move_slot_layer = occ.slot_layer
	_move_grab_offset = clicked_cell - occ.origin
	_move_hover_cell = clicked_cell
	_move_state = MoveState.MOVE_PLACE
	_move_candidates.clear()
	_move_candidate_index = -1
	_move_pick_cell = Vector2i(-1, -1)
	if _view != null:
		_update_move_preview_at_cell(clicked_cell)
	else:
		_emit_move_hint_for_state()
	return true


## 第 19 棒：统一幂等收口 — 清空搬移上下文，回到 MOVE_PICK（仍处于白昼 MOVE 工具时）或 IDLE。
func cancel_move() -> void:
	var had_context: bool = _move_state == MoveState.MOVE_PLACE or _move_occupant_id != GridModel.NO_OCCUPANT
	_move_occupant_id = GridModel.NO_OCCUPANT
	_move_occupant_ref = null
	_move_card = null
	_move_from_origin = Vector2i(-1, -1)
	_move_from_row_step = 1
	_move_size = Vector2i.ONE
	_move_slot_layer = &""
	_move_grab_offset = Vector2i.ZERO
	_move_hover_cell = Vector2i(-1, -1)
	_move_candidates.clear()
	_move_candidate_index = -1
	_move_pick_cell = Vector2i(-1, -1)
	_move_state = MoveState.MOVE_PICK if (_mode == BuildMode.MOVE and _enabled) else MoveState.IDLE
	if had_context:
		if _view != null:
			_view.set_highlight_cells([])
		_emit_move_hint(MOVE_HINT_PICK_IDLE if _move_state == MoveState.MOVE_PICK else "")
	elif _move_state == MoveState.IDLE and _last_move_hint != "":
		_emit_move_hint("")


## 搬移拿起态 → 拾取态（右键轻点 / Esc 第一次 / Ctrl+Z / 模态打断）。不退出搬移工具。
func cancel_move_preview() -> void:
	if _mode != BuildMode.MOVE or _move_state != MoveState.MOVE_PLACE:
		return
	cancel_move()
	if _view != null:
		_view.set_highlight_cells([])
	_emit_move_hint(MOVE_HINT_PICK_IDLE)
	if _enabled and _grid != null and _view != null:
		if _has_mouse_hover:
			_update_preview_at_cell(_mouse_cell())
		else:
			_view.hide_preview()
			_emit_preview(PreviewState.OK, Vector2i(-1, -1), OK, M2DeckOps.DETAIL_NONE)


## 悬停格 → 搬移落点原点（保留抓取偏移；跨层/大件按 deck 落脚行吸附新原点）。
func _move_destination_origin(hover_cell: Vector2i) -> Vector2i:
	var origin: Vector2i = hover_cell - _move_grab_offset
	if _ops == null or _move_card == null:
		return origin
	if _move_slot_layer == GridModel.SLOT_WALL_MOUNT:
		return origin
	if _move_size.y > 1 or _move_from_row_step < 0 or _move_card.open_sky_only:
		var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(hover_cell.y)
		if deck != null:
			var height_above: int = (_move_size.y - 1) if (_move_from_row_step > 0 and _move_size.y > 1) else 0
			origin = Vector2i(hover_cell.x - _move_grab_offset.x, deck.floor_row - height_above)
	return origin


## 预览与提交共用的唯一落点校验函数：返回 OK 或直白原因码。
func _check_move_destination(origin: Vector2i, occ: GridModel.Occupant, card: BlockDefinition) -> StringName:
	if _grid == null or _ops == null or occ == null or card == null:
		return GridModel.REASON_BLOCKED_CELL
	if _grid.get_occupant(occ.id) != occ:
		return MOVE_REASON_REF_GONE
	if not _grid.is_in_bounds(origin):
		return GridModel.REASON_OUT_OF_BOUNDS
	# 1) 通用 traits 防重叠（忽略自身：允许自重叠微调）。
	var overlap: StringName = _ops.check_furniture_trait_overlap(origin, card, occ.id)
	if overlap != OK:
		return overlap
	# 2) 现行空间规则（与新建共用 FurnitureSpace.check，ignore_id = 正在搬移的自身）。
	var reason: StringName = FurnitureSpace.check(_grid, _ops, origin, card, occ.id)
	if reason == &"open_sky":
		return reason
	if reason != OK:
		return reason
	# 3) 传送门端点落点必须可站立。
	if card.portal_link.enabled and not CrewNavigator.can_stand(_grid, _ops, origin, {}, occ.id):
		return GridModel.REASON_BLOCKED_CELL
	# 4) 限量 / 门控 / 进化永久锁 / 抽水泵分舱唯一（忽略自身）。
	var constraint: StringName = _check_move_constraints(origin, card, occ)
	if constraint != OK:
		return constraint
	# 5) 初始主电闸与最后一座电源等交互设备：目标格必须具备可达合闸交互站位。
	if _is_interactive_device(card) and not _has_interactable_stance(origin, occ):
		return MOVE_REASON_UNREACHABLE
	return OK


func _check_move_constraints(origin: Vector2i, card: BlockDefinition, occ: GridModel.Occupant) -> StringName:
	if _grid.is_exclusive_locked(card):
		return &"permanent_exclusive_lock"
	var limit: int = int(_furniture_meta.get(card.id, {}).get("max_per_ship", 0))
	if limit > 0 and _count_placed_block_excluding(card.id, occ.id) >= limit:
		return REASON_MAX_PER_SHIP
	if not card.hide_from_build_bar and not is_furniture_flag_unlocked(card.id):
		return REASON_FLAG_LOCKED
	if card.consumes_power and card.traits.has(FloodSystem.PUMP_TRAIT):
		var flood: FloodSystem = _resolve_flood_system()
		if flood != null and flood.has_pump_in_compartment_at(origin, occ.id):
			return REASON_COMPARTMENT_HAS_PUMP
	return OK


func _count_placed_block_excluding(block_id: StringName, exclude_occupant_id: int) -> int:
	if _grid == null:
		return 0
	var group: StringName = _furniture_meta.get(block_id, {}).get("limit_group", block_id)
	var total := 0
	for occupant: GridModel.Occupant in _grid.get_all_occupants():
		if occupant.id == exclude_occupant_id:
			continue
		var other: StringName = _furniture_meta.get(occupant.block_type, {}).get("limit_group", occupant.block_type)
		if other == group:
			total += 1
	return total


## 需要「可达合闸交互站位」的交互设备：全部电源/电闸类设施（含初始主电闸、最后一座电源）。
func _is_interactive_device(card: BlockDefinition) -> bool:
	return card != null and card.is_power_source


## 复用 CrewNavigator 站立/交互可达判定：交互半径内存在与默认登船锚点连通的站位（忽略搬移中的自身）。
func _has_interactable_stance(origin: Vector2i, occ: GridModel.Occupant) -> bool:
	if _grid == null or _ops == null:
		return false
	var ignore_id: int = occ.id if occ != null else GridModel.NO_OCCUPANT
	var space: Array[Vector2i] = [origin]
	if occ != null:
		space = CellFootprint.space_cells(origin, occ.size, occ.row_step, occ.cell_offsets)
	var stands: Array[Vector2i] = []
	for p: Vector2i in space:
		for stand: Vector2i in CrewNavigator.get_interaction_stand_cells(
				_grid, _ops, p, FloodSystem.REACH_RADIUS, {}, ignore_id):
			if not stands.has(stand):
				stands.append(stand)
	if stands.is_empty():
		return false
	var anchor: Vector2i = HullReach.default_access_anchor(_grid, _ops)
	if anchor.x < 0 or not CrewNavigator.can_stand(_grid, _ops, anchor, {}, ignore_id):
		# 锚点自身不可站立（极端布局）时退回「存在可站立交互位」的宽松判定。
		return true
	return CrewNavigator.is_any_reachable(_grid, _ops, anchor, stands, {}, ignore_id)


## 搬移提交：原位重排事务（校验 → 重排 → 楼板开口 → 电路迁移 → 角色脱困 → 广播 → 撤销记录）。
func _commit_move(dest_origin: Vector2i) -> bool:
	if not _enabled or _grid == null or _ops == null or _move_state != MoveState.MOVE_PLACE \
			or _move_occupant_ref == null or _move_card == null:
		return false
	var occ: GridModel.Occupant = _move_occupant_ref
	var card: BlockDefinition = _move_card
	if _grid.get_occupant(occ.id) != occ:
		cancel_move()
		EventBus.placement_rejected.emit(MOVE_REASON_REF_GONE, dest_origin, _move_size)
		return false
	var from_origin: Vector2i = occ.origin
	var from_row_step: int = occ.row_step
	var reason: StringName = _check_move_destination(dest_origin, occ, card)
	if reason != OK:
		EventBus.placement_rejected.emit(reason, dest_origin, _move_size)
		return false
	# 目标与源完全重合（自重叠原位微调）：不重排、不压撤销栈，只结束拿起。
	if dest_origin == from_origin:
		cancel_move_preview()
		EventBus.event_toast.emit("%s 未移动" % _move_display_name(occ), &"")
		return true
	var flood: FloodSystem = _resolve_flood_system()
	var device_state_before: float = flood.circuit_state(from_origin) if flood != null else 0.0
	if flood != null:
		flood.capture_move_migration(from_origin, dest_origin)
	# relayout 保持实例 ID / traits / paid_scrap（挂画绑定等按实例挂载全部保留）。
	if not _grid.relayout_occupant(occ, dest_origin, from_row_step, _is_exterior_placement(card, dest_origin)):
		if flood != null:
			flood.clear_move_migration()
		EventBus.placement_rejected.emit(GridModel.REASON_OCCUPIED, dest_origin, _move_size)
		return false
	# 实体落定后若主角被压且全船找不到任何安全可站立格：立即原子回滚重排并拒绝提交。
	if not _relocate_displaced_player():
		_grid.relayout_occupant(occ, from_origin, from_row_step, _is_exterior_placement(card, from_origin))
		if flood != null:
			flood.clear_move_migration()
		EventBus.placement_rejected.emit(MOVE_REASON_NO_SAFE_CELL, dest_origin, _move_size)
		return false
	var opened_delta: Array = []
	if card.clears_internal_h_edges:
		opened_delta = _collect_clearable_floor_cells(occ)
		_ops.clear_internal_edges(occ, false)
	if _view != null:
		_view.sync_block_visual_positions()
		if not _view.has_block_visual(occ.id):
			_view.add_block_visual(occ, card)
	# 同伴脱困与同伴路径清理：在广播 grid_changed 前完成（幂等）。
	var crew_sys: CrewSystem = _resolve_crew_system()
	if crew_sys != null:
		crew_sys.relocate_displaced_companions()
		crew_sys.invalidate_obstructed_paths()
	# 广播 grid_changed：视图刷新、FloodSystem 重建拓扑并在 _refresh_breaker_cells() 内落位电路迁移。
	EventBus.grid_changed.emit()
	if _undo_stack != null:
		var artworks: ArtworkSystem = _resolve_artwork_system()
		_undo_stack.push_move_entry({
			"kind": "move",
			"occupant_id": occ.id,
			"block_type": occ.block_type,
			"from_origin": from_origin,
			"from_row_step": from_row_step,
			"size": occ.size,
			"slot_layer": occ.slot_layer,
			"paid_scrap": occ.paid_scrap,
			"to_origin": dest_origin,
			"to_row_step": occ.row_step,
			"opened_floor_delta": opened_delta,
			"device_state_before": device_state_before,
			"mounted_artwork_id": artworks.get_mounted_artwork(occ.id) if artworks != null else &"",
			"scrap_delta": 0,
			"jade_delta": 0,
			"label": "搬移%s" % _move_display_name(occ),
		})
	# 回到 MOVE_PICK，可连续搬移下一件。
	_move_state = MoveState.MOVE_PICK
	_move_occupant_id = GridModel.NO_OCCUPANT
	_move_occupant_ref = null
	_move_card = null
	_move_from_origin = Vector2i(-1, -1)
	_move_from_row_step = 1
	_move_size = Vector2i.ONE
	_move_slot_layer = &""
	_move_grab_offset = Vector2i.ZERO
	_move_candidates.clear()
	_move_candidate_index = -1
	_move_pick_cell = Vector2i(-1, -1)
	_move_hover_cell = dest_origin
	if _view != null:
		_view.set_highlight_cells([])
	if _enabled and _view != null:
		if _has_mouse_hover:
			_update_preview_at_cell(_mouse_cell())
		else:
			_view.hide_preview()
			_emit_preview(PreviewState.OK, Vector2i(-1, -1), OK, M2DeckOps.DETAIL_NONE)
	_emit_move_hint("已搬移：%s" % _move_display_name(occ))
	return true


## clears_internal_h_edges 家具在新位置实际会新开的楼板开口集合（与 clear_internal_edges 的扫描范围逐格一致）。
func _collect_clearable_floor_cells(occ: GridModel.Occupant) -> Array:
	return _ops.get_clearable_furniture_edges(occ) if _ops != null and occ != null else []


## 源格轻量轮廓提示用：搬移目标的视觉占格。
func _move_source_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _move_occupant_ref == null or _grid == null:
		return cells
	for c: Vector2i in _move_occupant_ref.get_space_cells():
		if _grid.is_in_bounds(c):
			cells.append(c)
	return cells


## 搬移态预览（MOVE_PICK 高亮可搬对象 / MOVE_PLACE 显示唯一落点预览 + 源格轮廓）。
func _update_move_preview_at_cell(cell: Vector2i) -> void:
	_move_hover_cell = cell
	if _view == null or _grid == null:
		return
	if _move_state == MoveState.MOVE_PICK:
		_view.set_highlight_cells([])
		if not _grid.is_in_bounds(cell):
			_view.hide_preview()
			_emit_preview(PreviewState.BAD, cell, GridModel.REASON_OUT_OF_BOUNDS, M2DeckOps.DETAIL_NONE)
			_emit_access_warning("")
			_emit_move_hint_for_state()
			return
		_refresh_move_pick_candidates(cell)
		var preview: Dictionary = _get_move_preview_state(cell)
		if int(preview["state"]) == PreviewState.OK:
			_view.set_preview(preview["origin"], preview["size"], PreviewState.OK, false, [], [], preview.get("footprint_cells", []))
		else:
			_view.hide_preview()
		_emit_preview(int(preview["state"]), cell, StringName(preview["reason"]), M2DeckOps.DETAIL_NONE)
		_emit_access_warning("")
		_emit_move_hint_for_state()
		return
	if _move_state == MoveState.MOVE_PLACE and _move_occupant_ref != null:
		var preview: Dictionary = _get_move_preview_state(cell)
		if int(preview["state"]) == PreviewState.OK:
			_view.set_preview(preview["origin"], preview["size"], PreviewState.OK, false, [], [], preview.get("footprint_cells", []))
		else:
			_view.set_preview(preview["origin"], preview["size"], PreviewState.BAD, false, [], [], preview.get("footprint_cells", []))
		_view.set_preview_ghost(_move_card, _move_destination_origin(cell))
		_view.set_highlight_cells(_move_source_cells())
		_emit_preview(int(preview["state"]), cell, StringName(preview["reason"]), M2DeckOps.DETAIL_NONE)
		var move_warns: PackedStringArray = PackedStringArray()
		for wkey: String in ["stability_warning", "gallery_warning"]:
			var wtxt: String = String(preview.get(wkey, ""))
			if wtxt != "" and not move_warns.has(wtxt):
				move_warns.append(wtxt)
		_emit_access_warning(" · ".join(move_warns))
		_emit_move_hint_for_state()
		return
	_view.hide_preview()
	_view.set_highlight_cells([])
	_emit_preview(PreviewState.OK, cell, OK, M2DeckOps.DETAIL_NONE)
	_emit_access_warning("")
	_emit_move_hint_for_state()


## MOVE 态预览语义：{state, reason, detail, cost=0, affordable=true, origin, size}。
func _get_move_preview_state(cell: Vector2i) -> Dictionary:
	var shape: Dictionary = _preview_shape(cell, &"")
	var result: Dictionary = {
		"state": PreviewState.BAD,
		"reason": OK,
		"detail": M2DeckOps.DETAIL_NONE,
		"cost": 0,
		"affordable": true,
		"origin": shape["origin"],
		"size": shape["size"],
		"power_warning": "",
		"stability_warning": "",
		"gallery_warning": "",
		"access_warning": "",
		"access_blocking_cells": [],
		"access_unreachable_cells": [],
	}
	if _grid == null:
		result["reason"] = GridModel.REASON_BLOCKED_CELL
		return result
	if _move_state == MoveState.MOVE_PICK:
		if not _grid.is_in_bounds(cell):
			result["reason"] = GridModel.REASON_OUT_OF_BOUNDS
			return result
		var pick_id: int = _peek_move_candidate_for_cell(cell)
		var pick_occ: GridModel.Occupant = _grid.get_occupant(pick_id)
		if pick_occ == null:
			result["reason"] = MOVE_REASON_NO_TARGET
			return result
		var pick_box: Rect2i = FurnitureSpace.visual_bounds(pick_occ.origin, pick_occ.size, pick_occ.row_step)
		result["origin"] = pick_box.position
		result["size"] = pick_box.size
		if not pick_occ.cell_offsets.is_empty():
			result["footprint_cells"] = pick_occ.get_occupied_cells()
		result["state"] = PreviewState.OK
		result["reason"] = OK
		result["occupant_id"] = pick_occ.id
		result["block_id"] = pick_occ.block_type
		return result
	if _move_state == MoveState.MOVE_PLACE and _move_occupant_ref != null:
		var dest: Vector2i = _move_destination_origin(cell)
		var move_box: Rect2i = FurnitureSpace.visual_bounds(dest, _move_occupant_ref.size, _move_occupant_ref.row_step)
		result["origin"] = move_box.position
		result["size"] = move_box.size
		if not _move_occupant_ref.cell_offsets.is_empty():
			result["footprint_cells"] = CellFootprint.cells(dest, _move_occupant_ref.size, _move_occupant_ref.row_step, _move_occupant_ref.cell_offsets)
		result["dest_origin"] = dest
		var reason: StringName = _check_move_destination(dest, _move_occupant_ref, _move_card)
		result["reason"] = reason
		result["state"] = PreviewState.OK if reason == OK else PreviewState.BAD
		result["stability_warning"] = get_stability_preview_warning(cell)
		result["gallery_warning"] = get_gallery_preview_warning(cell) if reason == OK else ""
		return result
	result["reason"] = MOVE_REASON_NO_TARGET
	return result


## 传送门联动：搬移落点实时配对格（排除搬移中的自身端点）；不适用返回 PortalNetwork.NO_CELL。
func get_move_preview_partner(cell: Vector2i) -> Vector2i:
	if not is_move_placing() or _move_card == null or not _move_card.portal_link.enabled:
		return PortalNetwork.NO_CELL
	var portals: PortalNetwork = _resolve_portal_network()
	if portals == null or _grid == null:
		return PortalNetwork.NO_CELL
	var dest: Vector2i = _move_destination_origin(cell)
	if not _grid.is_in_bounds(dest):
		return PortalNetwork.NO_CELL
	if _check_move_destination(dest, _move_occupant_ref, _move_card) != OK:
		return PortalNetwork.NO_CELL
	return portals.preview_partner_excluding(_move_card.portal_link.group, dest, _move_occupant_id)


func _move_display_name(occ: GridModel.Occupant) -> String:
	if occ == null:
		return "设施"
	var card: BlockDefinition = _catalog.get(occ.block_type)
	var raw: String = card.display_name if card != null and card.display_name != "" else str(occ.block_type)
	if raw.length() > MOVE_HINT_NAME_MAX_CHARS:
		raw = raw.substr(0, MOVE_HINT_NAME_MAX_CHARS - 1) + "…"
	return raw


func _emit_move_hint(text: String) -> void:
	if text == _last_move_hint:
		return
	_last_move_hint = text
	EventBus.move_hint_changed.emit(text)


func _emit_move_hint_for_state() -> void:
	if _mode != BuildMode.MOVE or _move_state == MoveState.IDLE:
		_emit_move_hint("")
		return
	if _move_state == MoveState.MOVE_PLACE and _move_occupant_ref != null:
		_emit_move_hint(_move_place_hint_text())
		return
	if _move_state == MoveState.MOVE_PICK:
		var id: int = GridModel.NO_OCCUPANT
		if _grid != null and _grid.is_in_bounds(_move_hover_cell):
			id = _peek_move_candidate_for_cell(_move_hover_cell)
		var occ: GridModel.Occupant = _grid.get_occupant(id) if _grid != null else null
		if occ == null:
			_emit_move_hint(MOVE_HINT_PICK_IDLE)
			return
		var name_text: String = _move_display_name(occ)
		var total: int = _move_pick_candidate_count(_move_hover_cell)
		if total > 1 and _move_candidate_index >= 0:
			_emit_move_hint("搬移：已锁定 %s（[Tab] 切换 %d/%d）· 左键拿起" % [name_text, _move_candidate_index + 1, total])
		else:
			_emit_move_hint("搬移：已锁定 %s · 左键拿起 / [Tab] 切换" % name_text if total > 1 else "搬移：已锁定 %s · 左键拿起" % name_text)
		return
	_emit_move_hint("")


func _move_place_hint_text() -> String:
	var base_txt := "搬移：%s · 左键放下 / 右键取消 / Esc 放弃" % _move_display_name(_move_occupant_ref)
	if _grid != null and _grid.is_in_bounds(_move_hover_cell):
		var sw := get_stability_preview_warning(_move_hover_cell)
		if not sw.is_empty():
			base_txt += " · " + sw
	return base_txt
