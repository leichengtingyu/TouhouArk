
class_name BuildController
extends Node
## 白昼建造交互：鼠标预览、数字键切换方块、左键放置、右键拆除。
##
## 职责边界：
## - 只在 GameCycle.Phase.DAY 生效；进入其它阶段自动禁用并隐藏预览框。
## - 放置前一律用 GridModel.check_placement() 校验；非法时不改数据，只广播 placement_rejected。
## - 放置 / 拆除后广播 block_placed / block_removed 与 grid_changed，视觉层自己订阅刷新。

const SELECTION_KEYS: Array = [KEY_1, KEY_2, KEY_3]
const SELECTION_IDS: Array = [&"crate_1x1", &"mat_2x1", &"bulkhead_2x2"]

var _grid: GridModel = null
var _view: GridView = null
var _catalog: Dictionary = {}
var _selected_id: StringName = &""
var _enabled: bool = false


## 绑定网格、视图与方块目录。
func setup(grid: GridModel, view: GridView, catalog: Dictionary) -> void:
	_grid = grid
	_view = view
	_catalog = catalog

	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.grid_changed.connect(_on_grid_changed)

	if _catalog.is_empty():
		push_error("BuildController: 方块目录为空，无法建造")
		return
	select_block(SELECTION_IDS[0])


## 由场景在启动时告知当前阶段；阶段切换时也会自动调用。
func set_phase(new_phase: int) -> void:
	_enabled = new_phase == GameCycle.Phase.DAY
	if not _enabled and _view != null:
		_view.hide_preview()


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
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			place_at(_mouse_cell())
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			remove_at(_mouse_cell())


func _handle_key(keycode: Key) -> void:
	var index: int = SELECTION_KEYS.find(keycode)
	if index < 0:
		return
	select_block(SELECTION_IDS[index])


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


func _mouse_cell() -> Vector2i:
	var local_pos: Vector2 = _view.to_local(_view.get_global_mouse_position())
	return _grid.world_to_cell(local_pos)


func _update_preview() -> void:
	var definition: BlockDefinition = _current_definition()
	if definition == null:
		_view.hide_preview()
		return

	var cell: Vector2i = _mouse_cell()
	if not _grid.is_in_bounds(cell):
		_view.hide_preview()
		return

	var reason: StringName = _grid.check_placement(cell, definition.size)
	_view.set_preview(cell, definition.size, reason == GridModel.REASON_OK)


## 在指定格子放置当前选中的方块（内部完成合法性校验）。
## 返回是否真的放下了；非法时只广播 placement_rejected，不改任何数据。
func place_at(cell: Vector2i) -> bool:
	if not _enabled or _grid == null or _view == null:
		return false

	var definition: BlockDefinition = _current_definition()
	if definition == null:
		return false

	var reason: StringName = _grid.check_placement(cell, definition.size)
	if reason != GridModel.REASON_OK:
		EventBus.placement_rejected.emit(reason, cell, definition.size)
		return false

	var occupant_id: int = _grid.place_occupant(
		cell,
		definition.size,
		definition.blocking,
		definition.speed_multiplier,
		definition.id
	)
	if occupant_id == GridModel.NO_OCCUPANT:
		EventBus.placement_rejected.emit(GridModel.REASON_OCCUPIED, cell, definition.size)
		return false

	var occupant: GridModel.Occupant = _grid.get_occupant(occupant_id)
	if occupant != null:
		_view.add_block_visual(occupant, definition)

	EventBus.block_placed.emit(definition.id, cell, occupant_id)
	EventBus.grid_changed.emit()
	return true


## 拆除指定格子上的方块。返回是否真的拆掉了。
func remove_at(cell: Vector2i) -> bool:
	if not _enabled or _grid == null or _view == null:
		return false
	if not _grid.is_in_bounds(cell):
		return false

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

	EventBus.block_removed.emit(block_id, origin, occupant_id)
	EventBus.grid_changed.emit()
	return true


func _on_grid_changed() -> void:
	if _view != null:
		_view.refresh_cells()


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)
