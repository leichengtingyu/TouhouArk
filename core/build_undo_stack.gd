class_name BuildUndoStack
extends RefCounted
## 白昼建造/拆除原子撤销栈（M2 3a-undo）。
##
## 职责边界：
## - 保存每步合法白昼建造/拆除前的全量状态快照（GridModel / M2DeckOps / ScrapEconomy / FloodSystem / 已退款甲板段）。
## - 上限 MAX_UNDO_STEPS = 20，超限自动丢弃最旧条目；非法或被拦截操作绝不压栈。
## - 离开 DAY 阶段（进入 NIGHT 或 SUMMARY）立即清空撤销栈，严禁跨夜回滚。

const MAX_UNDO_STEPS: int = 20

signal stack_changed(count: int, latest_label: String)
signal undo_executed(label: String)
signal undo_completed(label: String)

var _grid: GridModel = null
var _ops: M2DeckOps = null
var _economy: ScrapEconomy = null
var _flood: FloodSystem = null
var _view: GridView = null
var _catalog: Dictionary = {}
var _controller: Node = null
var _camera: Node = null

var _entries: Array[Dictionary] = []
var _phase: int = GameCycle.Phase.DAY
var _bus_connected: bool = false
var _undo_in_progress: bool = false


func setup(
	grid: GridModel,
	ops: M2DeckOps,
	economy: ScrapEconomy,
	flood: FloodSystem,
	view: GridView,
	catalog: Dictionary,
	controller: Node = null,
	camera: Node = null,
	initial_phase: int = GameCycle.Phase.DAY
) -> void:
	_grid = grid
	_ops = ops
	_economy = economy
	_flood = flood
	_view = view
	_catalog = catalog
	_controller = controller
	_camera = camera
	_phase = initial_phase
	_connect_bus()
	stack_changed.emit(get_count(), get_latest_label())


func bind_flood_system(flood: FloodSystem) -> void:
	_flood = flood


func bind_camera_rig(camera: Node) -> void:
	_camera = camera


func dispose() -> void:
	if _bus_connected and EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	_bus_connected = false


func _connect_bus() -> void:
	if _bus_connected:
		return
	_bus_connected = true
	if not EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.connect(_on_phase_changed)


func get_count() -> int:
	return _entries.size()


func is_empty() -> bool:
	return _entries.is_empty()


func get_latest_label() -> String:
	if _entries.is_empty():
		return ""
	return str(_entries[_entries.size() - 1].get("label", ""))


func can_undo() -> bool:
	return _phase == GameCycle.Phase.DAY and not _entries.is_empty()


func set_phase(new_phase: int) -> void:
	_phase = new_phase
	if new_phase != GameCycle.Phase.DAY:
		clear()


func clear() -> void:
	if _entries.is_empty():
		stack_changed.emit(0, "")
		return
	_entries.clear()
	stack_changed.emit(0, "")


## 采集当前各状态源的深拷贝快照（在确认操作合法、尚未落地修改前调用）。
func capture_snapshot(label: String) -> Dictionary:
	if _grid == null:
		return {}
	var refunded: Dictionary = {}
	if _controller != null and _controller.has_method("export_refunded_segment_ids"):
		refunded = _controller.call("export_refunded_segment_ids") as Dictionary
	return {
		"label": label,
		"grid": _grid.export_snapshot(),
		"deck_ops": _ops.export_snapshot() if _ops != null else {},
		"economy": _economy.export_snapshot() if _economy != null else {},
		"flood": _flood.export_snapshot() if _flood != null else {},
		"refunded_segment_ids": refunded,
	}


## 将已采集的快照压栈（非白昼拒绝入栈，超出 MAX_UNDO_STEPS 丢弃最旧条目）。
func push_snapshot(entry: Dictionary) -> void:
	if _phase != GameCycle.Phase.DAY or entry.is_empty():
		return
	_entries.append(entry)
	while _entries.size() > MAX_UNDO_STEPS:
		_entries.pop_front()
	stack_changed.emit(get_count(), get_latest_label())


## 当前是否处于撤销快照还原过程中（供画作系统识别真实撤销还原）。
func is_undo_in_progress() -> bool:
	return _undo_in_progress


## 执行一步原子撤销回退，并全链路同步视图、水电、镜头与 HUD。
func undo() -> bool:
	if not can_undo() or _grid == null:
		return false
	var entry: Dictionary = _entries.pop_back()
	_undo_in_progress = true
	var restored := restore_snapshot(entry)
	_undo_in_progress = false
	stack_changed.emit(get_count(), get_latest_label())
	if restored:
		undo_executed.emit(str(entry.get("label", "")))
		undo_completed.emit(str(entry.get("label", "")))
	return restored


func restore_snapshot(entry: Dictionary) -> bool:

	if _ops != null and entry.has("grid") and entry.get("deck_ops", {}).has("registry"):
		entry = preload("res://core/legacy_cabin_layout.gd").migrate_ship(entry, _grid, _catalog)
	var grid_data: Dictionary = entry.get("grid", {}) as Dictionary
	if not _grid.restore_snapshot(grid_data):
		return false

	if _ops != null:
		if not grid_data.has("platform_edges"):
			for cell in _grid.get_platform_cells():
				var head := _ops.ladder_head(cell)
				if cell != head:
					_grid.set_platform(cell, false)
					_ops.apply_build_platform(head)
		var ops_data: Dictionary = entry.get("deck_ops", {}) as Dictionary
		if not _ops.restore_snapshot(ops_data):
			return false
		_restore_furniture_layouts()

	if _economy != null:
		var econ_data: Dictionary = entry.get("economy", {}) as Dictionary
		_economy.restore_snapshot(econ_data)

	if _controller != null and _controller.has_method("restore_refunded_segment_ids"):
		var refunded_data: Dictionary = entry.get("refunded_segment_ids", {}) as Dictionary
		_controller.call("restore_refunded_segment_ids", refunded_data)

	_sync_view_block_visuals()

	# 先通知网格变化（更新动态船体上限、舷窗列表、高亮层与相机包络），
	# 再由 FloodSystem 精确还原各分舱残余水位与泵状态。
	EventBus.grid_changed.emit()

	if _flood != null:
		var flood_data: Dictionary = entry.get("flood", {}) as Dictionary
		_flood.restore_snapshot(flood_data)

	if _view != null:
		_view.refresh_cells()
		_view.refresh_water()

	if _camera != null and _camera.has_method("on_hull_changed"):
		_camera.call("on_hull_changed")

	if _controller != null and _controller.has_method("refresh_preview_after_undo"):
		_controller.call("refresh_preview_after_undo")


	return true


func _restore_furniture_layouts() -> void:
	for occupant: GridModel.Occupant in _grid.get_all_occupants():
		if occupant.row_step >= 0:
			continue
		var card := BlockCatalog.get_definition(_catalog, occupant.block_type)
		if card != null and card.clears_internal_h_edges:
			_ops.clear_internal_edges(occupant, false)
			continue
		if card == null or card.span_decks or card.size != occupant.size or card.slot_layer != occupant.slot_layer:
			continue
		var origin := FurnitureSpace.placement_origin(_ops, occupant.origin, card)
		if FurnitureSpace.check(_grid, _ops, origin, card, occupant.id) == GridModel.REASON_OK:
			_grid.relayout_occupant(occupant, origin, 1)


func _sync_view_block_visuals() -> void:
	if _view == null or _grid == null:
		return
	var raw_visuals: Variant = _view.get("_visuals")
	if raw_visuals is Dictionary:
		var visuals_map: Dictionary = raw_visuals as Dictionary
		var cell_size: float = float(_grid.cell_size)
		for occ_key: Variant in visuals_map.keys():
			var occ_id: int = int(occ_key)
			var visual: Node2D = visuals_map[occ_key] as Node2D
			var occ: GridModel.Occupant = _grid.get_occupant(occ_id)
			var mismatch: bool = occ == null
			if not mismatch and visual != null:
				var expected_pos: Vector2 = Vector2(occ.origin) * cell_size
				var vis_block: Variant = visual.get("block_id")
				if not visual.position.is_equal_approx(expected_pos) or (vis_block is StringName and (vis_block as StringName) != occ.block_type):
					mismatch = true
			if mismatch:
				_view.remove_block_visual(occ_id)
			elif visual is BlockVisual:
				visual.rebind_occupant(occ)

	for occupant: GridModel.Occupant in _grid.get_all_occupants():
		if _view.has_block_visual(occupant.id):
			continue
		var definition: BlockDefinition = BlockCatalog.get_definition(_catalog, occupant.block_type)
		if definition != null:
			_view.add_block_visual(occupant, definition)


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)
