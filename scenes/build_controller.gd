class_name BuildController
extends Node
## 建造交互：M1 的家具放置/拆除 + M2 的动态扩建（横向扩建 / 架梯 / 承重舱壁 /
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
	## M2 Step 1.7：架设承重舱壁 1×1。
	BUILD_HULL_WALL = 5,
	## M2 Step 1.7：铺设高架平台 1×1。
	BUILD_PLATFORM = 6,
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

const SELECTION_KEYS: Array = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
const SELECTION_IDS: Array = [&"crate_1x1", &"mat_2x1", &"bulkhead_2x2", &"wall_gear_1x1", &"pump_1x1"]
## 建造工具的快捷键（白昼专用；主角移动键只在黑夜生效，互不冲突）。
const TOOL_KEYS: Array = [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_X]
const TOOL_MODES: Array = [
	BuildMode.EXPAND_DECK,
	BuildMode.BUILD_LADDER,
	BuildMode.BUILD_UPPER,
	BuildMode.BUILD_HULL_WALL,
	BuildMode.BUILD_PLATFORM,
	BuildMode.REMOVE,
]
const TOOL_KEY_LABELS: Array = ["Q", "W", "E", "R", "T", "X"]
const OK: StringName = &"ok"
const REASON_NO_SCRAP: StringName = &"not_enough_scrap"
const REASON_ACTOR_STANDING: StringName = &"actor_standing_here"

var _grid: GridModel = null
var _view: GridView = null
var _catalog: Dictionary = {}
var _selected_id: StringName = &""
var _enabled: bool = false

## M2 扩展（未接入时保持纯 M1 行为）。
var _ops: M2DeckOps = null
var _economy: ScrapEconomy = null
var _mode: int = BuildMode.FURNITURE
## 主角当前所在格（M2：禁止把地面实体盖在角色脚下）。
var _actor_cell: Vector2i = Vector2i(-1, -1)
## 已经退过款的甲板段 id：按列键严格只退一次，杜绝 1×2 上下两格各退一次。
var _refunded_segment_ids: Dictionary = {}
## 上一次广播出去的预览状态键：状态没变就不重复广播。
var _last_preview_key: String = ""


## 绑定网格、视图与方块目录。
func setup(grid: GridModel, view: GridView, catalog: Dictionary) -> void:
	_grid = grid
	_view = view
	_catalog = catalog

	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.grid_changed.connect(_on_grid_changed)
	EventBus.build_mode_changed.connect(_on_build_mode_changed)
	EventBus.block_selection_requested.connect(_on_selection_requested)
	EventBus.player_cell_changed.connect(_on_player_cell_changed)
	EventBus.furniture_crushed.connect(_on_furniture_crushed)

	if _catalog.is_empty():
		push_error("BuildController: 方块目录为空，无法建造")
		return
	select_block(SELECTION_IDS[0])


## 接入 M2 的甲板算法规与废料经济。
func setup_m2(ops: M2DeckOps, economy: ScrapEconomy) -> void:
	_ops = ops
	_economy = economy
	# 视图按列独立判定船体内部：两座独立塔楼之间不再渲染出幽灵密室。
	if _view != null:
		_view.bind_deck_ops(ops)


## 由场景在启动时告知当前阶段；阶段切换时也会自动调用。
func set_phase(new_phase: int) -> void:
	_enabled = new_phase == GameCycle.Phase.DAY
	if not _enabled and _view != null:
		_view.hide_preview()


## 切换建造模式。工具栏通过 EventBus.build_mode_changed 也能触发。
func set_mode(mode: int) -> void:
	_mode = mode
	EventBus.build_mode_changed.emit(mode)


func get_mode() -> int:
	return _mode


## 当前选中的方块 id。
func get_selected_id() -> StringName:
	return _selected_id


func _unhandled_input(event: InputEvent) -> void:
	if not _enabled or _grid == null or _view == null:
		return

	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo:
			_handle_key(key_event.keycode)
		return

	if event is InputEventMouseMotion:
		_update_preview()
		return

	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if not mouse_event.pressed:
			return
		var cell: Vector2i = _mouse_cell()
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			_build_at(cell)
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			remove_at(cell)


## 按当前模式在目标格执行建造。
func _build_at(cell: Vector2i) -> void:
	match _mode:
		BuildMode.EXPAND_DECK:
			_try_expand_deck(cell)
		BuildMode.BUILD_LADDER:
			_try_build_ladder(cell)
		BuildMode.BUILD_UPPER:
			_try_build_upper_deck(cell)
		BuildMode.BUILD_HULL_WALL:
			_try_build_hull_wall(cell)
		BuildMode.BUILD_PLATFORM:
			_try_build_platform(cell)
		BuildMode.REMOVE:
			_try_remove_m2(cell)
		_:
			place_at(cell)


func _handle_key(keycode: Key) -> void:
	var index: int = SELECTION_KEYS.find(keycode)
	if index >= 0:
		set_mode(BuildMode.FURNITURE)
		select_block(SELECTION_IDS[index])
		return
	var tool_index: int = TOOL_KEYS.find(keycode)
	if tool_index >= 0:
		set_mode(int(TOOL_MODES[tool_index]))


## 切换当前选中的方块。返回是否切换成功。
func select_block(block_id: StringName) -> bool:
	if not _catalog.has(block_id):
		push_warning("BuildController: 未知方块 %s" % block_id)
		return false
	_selected_id = block_id
	EventBus.block_selection_changed.emit(_selected_id)
	_update_preview()
	return true


func _current_definition() -> BlockDefinition:
	if not _catalog.has(_selected_id):
		return null
	return _catalog[_selected_id] as BlockDefinition


## 鼠标所在格。统一走 GridView.screen_to_grid()，
## 交互层不持有任何窗口像素偏移，后续挂 Camera2D 平移 / 缩放零返工。
func _mouse_cell() -> Vector2i:
	return _view.screen_to_grid()


## HUD 工具栏请求切换家具。
func _on_selection_requested(block_id: StringName) -> void:
	if not _catalog.has(block_id):
		return
	set_mode(BuildMode.FURNITURE)
	select_block(block_id)


## 地面家具（floor_solid / floor_mat）的落位校验。
##
## - 多格家具只要求**最底行**（y_max）落在合法踩踏底行 y_bottom，且脚下有实体地板；
## - 上半部分占用格只需是同层合法内部空间（舷窗 / 隔墙 / 梯子 / 楼板 / 舱壁由
##   GridModel.check_placement 统一拒绝）。
## - 墙面挂件（wall_mount）挂在背景墙上，不受此约束。
func _check_ground_row(cell: Vector2i, definition: BlockDefinition) -> StringName:
	if _ops == null:
		return OK
	if definition.slot_layer != GridModel.SLOT_FLOOR_SOLID and definition.slot_layer != GridModel.SLOT_FLOOR_MAT:
		return OK
	var bottom_row: int = cell.y + definition.size.y - 1
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(bottom_row)
	if deck == null or bottom_row != deck.floor_row:
		return M2DeckOps.ERR_WRONG_ROW
	for dy: int in range(definition.size.y):
		var row_deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y + dy)
		if row_deck == null or row_deck.index != deck.index:
			return M2DeckOps.ERR_WRONG_ROW
	if not _ops.has_floor_below(Vector2i(cell.x, bottom_row)):
		return M2DeckOps.ERR_NO_SUPPORT
	return OK


## 悬停预览：算出语义状态、拦截原因与建造成本，再交给视图层上色。
func _update_preview() -> void:
	if _grid == null or _view == null:
		return
	var cell: Vector2i = _mouse_cell()
	if not _grid.is_in_bounds(cell):
		_view.hide_preview()
		_emit_preview(PreviewState.BAD, cell, GridModel.REASON_OUT_OF_BOUNDS, M2DeckOps.DETAIL_NONE)
		return
	if _mode == BuildMode.FURNITURE and _current_definition() == null:
		_view.hide_preview()
		return

	var preview: Dictionary = get_preview_state(cell)
	_view.set_preview(preview["origin"], preview["size"], int(preview["state"]))
	_emit_preview(
		int(preview["state"]),
		cell,
		StringName(preview["reason"]),
		StringName(preview["detail"])
	)


## 目标格在当前模式下的预览语义：{state, reason, detail, cost, affordable, origin, size}。
## - 绿色（PreviewState.OK）：位置与结构合法，且当前废料 >= 建造成本；
## - 琥珀黄（PreviewState.NO_SCRAP）：位置与结构完全合法，但当前废料不足；
## - 红色（PreviewState.BAD）：结构违规、越界或被占用。
func get_preview_state(cell: Vector2i) -> Dictionary:
	var shape: Dictionary = _preview_shape(cell)
	var result: Dictionary = {
		"state": PreviewState.BAD,
		"reason": OK,
		"detail": M2DeckOps.DETAIL_NONE,
		"cost": 0,
		"affordable": true,
		"origin": shape["origin"],
		"size": shape["size"],
	}
	if _grid == null or not _grid.is_in_bounds(cell):
		result["reason"] = GridModel.REASON_OUT_OF_BOUNDS
		return result

	var reason: StringName = OK
	if _mode == BuildMode.REMOVE:
		var info: Dictionary = _removal_info_at(cell)
		reason = StringName(info["reason"])
		result["detail"] = StringName(info.get("detail", M2DeckOps.DETAIL_NONE))
	else:
		reason = _check_current_mode(cell)
	result["reason"] = reason

	var cost: int = _mode_cost()
	result["cost"] = cost
	var affordable: bool = cost <= 0 or _economy == null or _economy.can_afford(cost)
	result["affordable"] = affordable

	if reason != OK:
		result["state"] = PreviewState.BAD
	elif not affordable:
		result["state"] = PreviewState.NO_SCRAP
	else:
		result["state"] = PreviewState.OK
	return result


## 当前模式下预览框的落点与尺寸。
func _preview_shape(cell: Vector2i) -> Dictionary:
	var origin: Vector2i = cell
	var size: Vector2i = Vector2i(1, 1)
	match _mode:
		BuildMode.FURNITURE:
			var definition: BlockDefinition = _current_definition()
			if definition != null:
				size = definition.size
		BuildMode.EXPAND_DECK, BuildMode.BUILD_UPPER:
			if _ops != null:
				var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
				if deck != null:
					origin = Vector2i(cell.x, deck.window_row)
					size = Vector2i(1, 2)
	return {"origin": origin, "size": size}


## 当前模式的建造成本（拆除模式不花钱）。
func _mode_cost() -> int:
	if _ops == null:
		return 0
	match _mode:
		BuildMode.EXPAND_DECK:
			return _ops.get_cost_expand()
		BuildMode.BUILD_LADDER:
			return _ops.get_cost_ladder()
		BuildMode.BUILD_HULL_WALL:
			return _ops.get_cost_hull_wall()
		BuildMode.BUILD_PLATFORM:
			return _ops.get_cost_platform()
		BuildMode.BUILD_UPPER:
			return _ops.get_cost_upper()
		BuildMode.REMOVE:
			return 0
		_:
			var definition: BlockDefinition = _current_definition()
			if definition == null:
				return 0
			return _furniture_cost(definition.id)


## 预览状态没变就不重复广播，避免每次鼠标移动都刷 HUD。
func _emit_preview(state: int, cell: Vector2i, reason: StringName, detail: StringName) -> void:
	var key: String = "%d|%d,%d|%s|%s" % [state, cell.x, cell.y, reason, detail]
	if key == _last_preview_key:
		return
	_last_preview_key = key
	EventBus.build_preview_changed.emit(state, cell, reason, detail)


## 按当前模式做合法性校验。
func _check_current_mode(cell: Vector2i) -> StringName:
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
		BuildMode.BUILD_HULL_WALL:
			if _ops == null:
				return M2DeckOps.ERR_WRONG_ROW
			return _ops.check_build_hull_wall(cell)
		BuildMode.BUILD_PLATFORM:
			if _ops == null:
				return M2DeckOps.ERR_WRONG_ROW
			return _ops.check_build_platform(cell)
		BuildMode.BUILD_UPPER:
			if _ops == null:
				return M2DeckOps.ERR_WRONG_ROW
			var upper: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
			if upper == null or upper.index == 0:
				return M2DeckOps.ERR_WRONG_ROW
			return _ops.check_build_upper_deck(upper.index, cell.x)
		BuildMode.REMOVE:
			var removal: Dictionary = _removal_info_at(cell)
			return StringName(removal["reason"])
		_:
			var definition: BlockDefinition = _current_definition()
			if definition == null:
				return GridModel.REASON_INVALID_SIZE
			var row_reason: StringName = _check_ground_row(cell, definition)
			if row_reason != OK:
				return row_reason
			return _grid.check_placement(cell, definition.size, definition.slot_layer)


## —— M1：家具放置 ——

## 放置当前选中的方块。返回是否真的放下了。
func place_at(cell: Vector2i) -> bool:
	if not _enabled or _grid == null or _view == null:
		return false

	var definition: BlockDefinition = _current_definition()
	if definition == null:
		return false

	var row_reason: StringName = _check_ground_row(cell, definition)
	if row_reason != OK:
		EventBus.placement_rejected.emit(row_reason, cell, definition.size)
		return false

	var reason: StringName = _grid.check_placement(cell, definition.size, definition.slot_layer)
	if reason != GridModel.REASON_OK:
		EventBus.placement_rejected.emit(reason, cell, definition.size)
		return false

	# 拆除模式下只走拆除管线，绝不触发家具放置扣费。
	if _mode == BuildMode.REMOVE:
		return false

	# 地面实体不许盖在角色脚下。
	if _ops != null and definition.slot_layer == GridModel.SLOT_FLOOR_SOLID:
		if _actor_cell.x >= 0 and _cell_in_rect(cell, definition.size, _actor_cell):
			EventBus.placement_rejected.emit(REASON_ACTOR_STANDING, cell, definition.size)
			return false

	var cost: int = _furniture_cost(definition.id)
	var spent: bool = false
	if _economy != null and cost > 0:
		if not _economy.spend_scrap(cost, ScrapEconomy.REASON_BUILD):
			EventBus.placement_rejected.emit(REASON_NO_SCRAP, cell, definition.size)
			return false
		spent = true

	var occupant_id: int = _grid.place_occupant(
		cell,
		definition.size,
		definition.blocking,
		definition.speed_multiplier,
		definition.id,
		definition.slot_layer,
		definition.traits
	)
	if occupant_id == GridModel.NO_OCCUPANT:
		# 只有真的扣过钱才回滚：没有扣款就没有退款，绝不凭空加废料。
		if spent:
			_economy.add_scrap(cost, ScrapEconomy.REASON_REFUND)
		EventBus.placement_rejected.emit(GridModel.REASON_OCCUPIED, cell, definition.size)
		return false

	var occupant: GridModel.Occupant = _grid.get_occupant(occupant_id)
	if occupant != null:
		_view.add_block_visual(occupant, definition)

	EventBus.block_placed.emit(definition.id, cell, occupant_id)
	EventBus.grid_changed.emit()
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

	_grid.remove_occupant(occupant_id)
	_view.remove_block_visual(occupant_id)

	if _economy != null:
		var refund: int = _furniture_refund(block_id)
		if refund > 0:
			_economy.add_scrap(refund, ScrapEconomy.REASON_REFUND)

	EventBus.block_removed.emit(block_id, origin, occupant_id)
	EventBus.grid_changed.emit()
	return true


## —— M2：动态扩建 ——

## 统一的“扣费 → 应用 → 失败回滚”管线。
func _pay_and_apply(cost: int, apply: Callable, cell: Vector2i, size: Vector2i) -> bool:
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
	EventBus.grid_changed.emit()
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
	return _pay_and_apply(
		_ops.get_cost_expand(),
		func() -> bool: return _ops.apply_expand_deck(deck_index, column),
		cell,
		Vector2i(1, 2)
	)


func _try_build_ladder(cell: Vector2i) -> bool:
	if not _enabled or _ops == null or _economy == null:
		return false
	var reason: StringName = _ops.check_build_ladder(cell)
	if reason != M2DeckOps.OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i(1, 1))
		return false
	var target: Vector2i = cell
	return _pay_and_apply(
		_ops.get_cost_ladder(),
		func() -> bool: return _ops.apply_build_ladder(target),
		cell,
		Vector2i(1, 1)
	)


func _try_build_hull_wall(cell: Vector2i) -> bool:
	if not _enabled or _ops == null or _economy == null:
		return false
	var reason: StringName = _ops.check_build_hull_wall(cell)
	if reason != M2DeckOps.OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i(1, 1))
		return false
	var target: Vector2i = cell
	return _pay_and_apply(
		_ops.get_cost_hull_wall(),
		func() -> bool: return _ops.apply_build_hull_wall(target),
		cell,
		Vector2i(1, 1)
	)


func _try_build_platform(cell: Vector2i) -> bool:
	if not _enabled or _ops == null or _economy == null:
		return false
	var reason: StringName = _ops.check_build_platform(cell)
	if reason != M2DeckOps.OK:
		EventBus.placement_rejected.emit(reason, cell, Vector2i(1, 1))
		return false
	var target: Vector2i = cell
	return _pay_and_apply(
		_ops.get_cost_platform(),
		func() -> bool: return _ops.apply_build_platform(target),
		cell,
		Vector2i(1, 1)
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
	return _pay_and_apply(
		_ops.get_cost_upper(),
		func() -> bool: return _ops.apply_build_upper_deck(deck_index, column),
		cell,
		Vector2i(1, 2)
	)


## M2 拆除管线：家具 100%、扩建甲板 80%、梯子 / 承重舱壁 / 高架平台 80%，
## 拆楼板打通挑高返还 0。
## 悬停预览与左键点击都走 _removal_info_at()，保证判定完全一致。
func _removal_info_at(cell: Vector2i) -> Dictionary:
	if _ops == null:
		return {"type": &"none", "reason": M2DeckOps.ERR_NO_TARGET, "refund": 0, "cost": 0}
	return _ops.get_removal_info(cell)


func _try_remove_m2(cell: Vector2i) -> bool:
	if not _enabled or _ops == null:
		return false
	var info: Dictionary = _removal_info_at(cell)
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

	var applied: Dictionary = _ops.apply_remove_at(cell)
	if StringName(applied["reason"]) != M2DeckOps.OK:
		return false
	# 只有真的拆掉了东西才允许动账：
	# 悬停 / 点击外缘舷窗 / 点空格一律不产生任何废料。
	if not bool(applied.get("removed", false)):
		return false

	if removal_type == M2DeckOps.REMOVE_FURNITURE:
		for occupant_id: int in occupant_ids:
			_view.remove_block_visual(occupant_id)
		EventBus.block_removed.emit(block_id, origin, occupant_ids[0] if not occupant_ids.is_empty() else 0)
	elif removal_type == M2DeckOps.REMOVE_LADDER:
		EventBus.block_removed.emit(&"ladder", origin, 0)
	elif removal_type == M2DeckOps.REMOVE_HULL_WALL:
		EventBus.block_removed.emit(&"hull_wall", origin, 0)
	elif removal_type == M2DeckOps.REMOVE_SLAB:
		EventBus.block_removed.emit(&"deck_slab", origin, 0)
	elif removal_type == M2DeckOps.REMOVE_PLATFORM:
		EventBus.block_removed.emit(&"platform", origin, 0)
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

	EventBus.grid_changed.emit()
	return true


## 角色所在格：建造时禁止压人。
func _on_player_cell_changed(cell: Vector2i) -> void:
	_actor_cell = cell


## 家具被危机挤毁：同步销毁视觉节点。
func _on_furniture_crushed(occupant_id: int, _cell: Vector2i) -> void:
	if _view != null:
		_view.remove_block_visual(occupant_id)


## 目标矩形里是否包含某一格。
func _cell_in_rect(origin: Vector2i, size: Vector2i, cell: Vector2i) -> bool:
	return cell.x >= origin.x and cell.x < origin.x + size.x and cell.y >= origin.y and cell.y < origin.y + size.y


func _furniture_cost(block_id: StringName) -> int:
	if _ops == null:
		return 0
	return _ops.get_furniture_cost(block_id)


func _furniture_refund(block_id: StringName) -> int:
	if _ops == null:
		return 0
	return _ops.get_furniture_refund(block_id)


func _on_grid_changed() -> void:
	if _view != null:
		_view.refresh_cells()


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)


func _on_build_mode_changed(mode: int) -> void:
	_mode = mode
	# 换工具后立刻刷新悬停预览：不必等鼠标移动。
	_update_preview()