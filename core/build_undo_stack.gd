class_name BuildUndoStack
extends RefCounted
## 白昼建造/拆除原子撤销栈（M2 3a-undo）。
##
## 职责边界：
## - 保存每步合法白昼建造/拆除前的全量状态快照（GridModel / M2DeckOps / ScrapEconomy / FloodSystem / 已退款甲板段）。
## - 上限 MAX_UNDO_STEPS = 20，超限自动丢弃最旧条目；非法或被拦截操作绝不压栈。
## - 离开 DAY 阶段（进入 NIGHT 或 SUMMARY）立即清空撤销栈，严禁跨夜回滚。
## - 新同伴招募登船成功后立即清空撤销栈，禁止用招募前的扩建快照把船体缩回导致船员超编。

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
	if EventBus.companion_recruited.is_connected(_on_companion_recruited_clear_undo):
		EventBus.companion_recruited.disconnect(_on_companion_recruited_clear_undo)
	_bus_connected = false


func _connect_bus() -> void:
	if not EventBus.companion_recruited.is_connected(_on_companion_recruited_clear_undo):
		EventBus.companion_recruited.connect(_on_companion_recruited_clear_undo)
	if _bus_connected:
		return
	_bus_connected = true
	if not EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.connect(_on_phase_changed)


func _on_companion_recruited_clear_undo(_card_id: StringName, _display_name: String) -> void:
	clear()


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
	# BUILD_UNDO 货币逆向增量：记录本次建造/拆除动作的实际废料与奉纳玉收支变化量。
	# 正式存档仍保留完整 economy 快照（capture_snapshot 中的 economy 字段）。
	if _economy != null and entry.has("economy"):
		var econ_before: Dictionary = entry.get("economy", {}) as Dictionary
		if not econ_before.is_empty():
			entry["scrap_delta"] = _economy.get_scrap() - int(econ_before.get("scrap", _economy.get_scrap()))
			entry["jade_delta"] = _economy.get_spirit_jade() - int(econ_before.get("spirit_jade", _economy.get_spirit_jade()))
	_entries.append(entry)
	while _entries.size() > MAX_UNDO_STEPS:
		_entries.pop_front()
	stack_changed.emit(get_count(), get_latest_label())


## 第 19 棒：[M] 搬移轻量撤销记录压栈（kind = "move"）。
## 搬移不写全量快照，仅存逆向搬回所需元数据：occupant_id / block_type / from_origin / from_row_step /
## size / slot_layer / to_origin / to_row_step / opened_floor_delta / label。
func push_move_entry(entry: Dictionary) -> bool:
	if _phase != GameCycle.Phase.DAY or entry.is_empty():
		return false
	if str(entry.get("kind", "")) != "move":
		return false
	if int(entry.get("occupant_id", GridModel.NO_OCCUPANT)) == GridModel.NO_OCCUPANT:
		return false
	# 统一补齐第 19 棒约定的只读元数据字段（零货币变动，不写全量快照）。
	var record: Dictionary = entry.duplicate(true)
	record["kind"] = "move"
	record["scrap_delta"] = 0
	record["jade_delta"] = 0
	record["paid_scrap"] = int(record.get("paid_scrap", 0))
	record["from_row_step"] = int(record.get("from_row_step", 1))
	record["to_row_step"] = int(record.get("to_row_step", record.get("from_row_step", 1)))
	record["device_state_before"] = float(record.get("device_state_before", 0.0))
	record["mounted_artwork_id"] = StringName(str(record.get("mounted_artwork_id", "")))
	if not record.has("opened_floor_delta") or not (record.get("opened_floor_delta") is Array):
		record["opened_floor_delta"] = []
	_entries.append(record)
	while _entries.size() > MAX_UNDO_STEPS:
		_entries.pop_front()
	stack_changed.emit(get_count(), get_latest_label())
	return true


## 只读查询：当前栈顶搬移记录的字段快照（供自检核对 kind="move" 的完整元数据）。
func peek_entry() -> Dictionary:
	if _entries.is_empty():
		return {}
	return _entries[_entries.size() - 1]


## 当前栈顶是否为第 19 棒搬移记录（供测试与调试只读查询）。
func peek_is_move() -> bool:
	if _entries.is_empty():
		return false
	return str(_entries[_entries.size() - 1].get("kind", "")) == "move"


## 当前是否处于撤销快照还原过程中（供画作系统识别真实撤销还原）。
func is_undo_in_progress() -> bool:
	return _undo_in_progress


## 执行一步原子撤销回退，并全链路同步视图、水电、镜头与 HUD。
func undo() -> bool:
	if not can_undo() or _grid == null:
		return false
	var peek: Dictionary = _entries[_entries.size() - 1]
	if str(peek.get("kind", "")) == "move":
		# 第 19 棒：[M] 搬移逆向记录 — 走原位重排事务，不还原快照、不动货币与每日次数。
		return _undo_move_entry(peek)
	# 撤销拆除时若玩家已花光退款、余额不足以逆向扣回：撤销前拦截并返回失败提示。
	if not _can_apply_undo_currency(peek):
		return false
	var entry: Dictionary = _entries.pop_back()
	_undo_in_progress = true
	var restored := restore_snapshot(entry, true)
	_undo_in_progress = false
	stack_changed.emit(get_count(), get_latest_label())
	if restored:
		undo_executed.emit(str(entry.get("label", "")))
		undo_completed.emit(str(entry.get("label", "")))
	return restored


## 第 19 棒：校验失败的搬移撤销 — 保留栈顶记录并给出直白提示。
func _reject_move_undo(message: String) -> bool:
	EventBus.event_toast.emit(message, &"")
	return false


## 第 19 棒：[M] 搬移逆向事务 — 校验实例身份与当前位置后把同一实例重排回原位。
## 逆向复用原位重排：仅恢复 opened_floor_delta 新增开口、保留合法挂画绑定与每日次数/有效电路状态、零货币变动。
func _undo_move_entry(entry: Dictionary) -> bool:
	if _grid == null or _ops == null:
		return false
	var occupant_id: int = int(entry.get("occupant_id", GridModel.NO_OCCUPANT))
	var occ: GridModel.Occupant = _grid.get_occupant(occupant_id)
	if occ == null:
		return _reject_move_undo("原设施已不存在，无法撤销搬移")
	var block_type: StringName = StringName(str(entry.get("block_type", "")))
	if occ.block_type != block_type:
		return _reject_move_undo("原地已不是原来的设施，无法撤销搬移")
	var to_origin: Vector2i = entry.get("to_origin", Vector2i(-1, -1)) as Vector2i
	var to_row_step: int = int(entry.get("to_row_step", occ.row_step))
	if occ.origin != to_origin or occ.row_step != to_row_step:
		return _reject_move_undo("设施位置已变化，无法撤销那次搬移")
	var from_origin: Vector2i = entry.get("from_origin", Vector2i(-1, -1)) as Vector2i
	var from_row_step: int = int(entry.get("from_row_step", to_row_step))
	var card: BlockDefinition = BlockCatalog.get_definition(_catalog, occ.block_type)
	if card == null:
		return _reject_move_undo("缺少设施定义，无法撤销搬移")
	# 原位空间合法性（忽略自身）：被其他设施占用或不满足现行规则时保留栈顶并直白拒绝。
	var reason: StringName = _ops.check_furniture_trait_overlap(from_origin, card, occ.id)
	if reason == GridModel.REASON_OK:
		reason = FurnitureSpace.check(_grid, _ops, from_origin, card, occ.id)
	if reason == GridModel.REASON_OK:
		reason = _grid.check_placement(from_origin, occ.size, occ.slot_layer, from_row_step, occ.id, false, occ.cell_offsets)
	if reason != GridModel.REASON_OK:
		return _reject_move_undo("原位置已被占用或不再合法，无法撤销搬移，请先清理原位")
	if _flood != null:
		_flood.capture_move_migration(occ.origin, from_origin)
	if not _grid.relayout_occupant(occ, from_origin, from_row_step, _is_exterior_cell(card, from_origin)):
		if _flood != null:
			_flood.clear_move_migration()
		return _reject_move_undo("原位置已被占用或不再合法，无法撤销搬移，请先清理原位")
	# 仅还原本次搬移新增的楼板开口；旧位置开口保留不自动补板。
	for cell_var: Variant in entry.get("opened_floor_delta", []) as Array:
		if cell_var is Vector2i:
			_grid.open_floors.erase(cell_var as Vector2i)
	_entries.pop_back()
	_undo_in_progress = true
	# grid_changed 会触发视图重排、FloodSystem 重建拓扑并在 _refresh_breaker_cells() 内落位电路迁移。
	EventBus.grid_changed.emit()
	if _view != null:
		_view.refresh_cells()
		_view.refresh_water()
	if _camera != null and _camera.has_method("on_hull_changed"):
		_camera.call("on_hull_changed")
	if _controller != null and _controller.has_method("refresh_preview_after_undo"):
		_controller.call("refresh_preview_after_undo")
	_undo_in_progress = false
	stack_changed.emit(get_count(), get_latest_label())
	undo_executed.emit(str(entry.get("label", "")))
	undo_completed.emit(str(entry.get("label", "")))
	return true


## 第 19 棒：与 BuildController._is_exterior_placement 同源的外域判定（undo 搬回外域时 relayout 需 ignore_cell_type）。
func _is_exterior_cell(card: BlockDefinition, cell: Vector2i) -> bool:
	if card == null or _grid == null or _ops == null:
		return false
	if card.allows_zone("roof") and _ops.is_roof_cell(cell):
		return true
	if card.allows_zone("external_mount") and _ops.is_external_mount_cell(cell):
		return true
	if card.allows_zone("cantilever") and _grid.is_cantilever(cell):
		return true
	return false


## 撤销前货币余额校验：撤销拆除需逆向扣回当时入账的退款，余额不足则拦截并提示。
func _can_apply_undo_currency(entry: Dictionary) -> bool:
	if _economy == null or not (entry.has("scrap_delta") and entry.has("jade_delta")):
		return true
	var scrap_delta: int = int(entry.get("scrap_delta", 0))
	var jade_delta: int = int(entry.get("jade_delta", 0))
	# 动作正向入账（拆除退款）→ 撤销需逆向扣回；余额不足则拦截。
	if scrap_delta > 0 and _economy.get_scrap() < scrap_delta:
		EventBus.event_toast.emit("废料不足，无法撤销拆除（需返还 %d 废料）" % scrap_delta, &"")
		return false
	if jade_delta > 0 and not _economy.can_spend_spirit_jade(jade_delta):
		EventBus.event_toast.emit("奉纳玉不足，无法撤销拆除（需返还 %d 奉纳玉）" % jade_delta, &"")
		return false
	return true


## 逆向应用本次动作的实际货币收支变化量（不覆盖期间事件/祈愿获得的收益）。
func _apply_undo_currency_delta(scrap_delta: int, jade_delta: int) -> void:
	if _economy == null:
		return
	var inverse_scrap: int = -scrap_delta
	if inverse_scrap > 0:
		_economy.add_scrap(inverse_scrap, ScrapEconomy.REASON_REFUND)
	elif inverse_scrap < 0:
		_economy.spend_scrap(-inverse_scrap, ScrapEconomy.REASON_BUILD)
	var inverse_jade: int = -jade_delta
	if inverse_jade > 0:
		_economy.add_spirit_jade(inverse_jade, ScrapEconomy.REASON_REFUND)
	elif inverse_jade < 0:
		_economy.spend_spirit_jade(-inverse_jade, ScrapEconomy.REASON_BUILD)


## undo_mode = true：白昼建造撤销语义（货币按增量逆向应用；水电每日计数不回滚）。
## undo_mode = false：正式读档语义（完整还原 economy / flood 快照）。
func restore_snapshot(entry: Dictionary, undo_mode: bool = false) -> bool:
	var flood_daily_before: Dictionary = {}
	if undo_mode and _flood != null:
		flood_daily_before = _flood.export_undo_daily_state()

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
		if undo_mode and entry.has("scrap_delta") and entry.has("jade_delta"):
			_apply_undo_currency_delta(int(entry.get("scrap_delta", 0)), int(entry.get("jade_delta", 0)))
		else:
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
		if undo_mode:
			# Ctrl+Z 不回滚 auto_reset_used_today；trip_delay_timers 仅保留存续且仍满足条件设备的当前计时。
			_flood.restore_undo_daily_state(flood_daily_before)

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
		if card == null or _ops.furniture_step(card) < 0 or card.span_decks or card.size != occupant.size or card.slot_layer != occupant.slot_layer:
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
