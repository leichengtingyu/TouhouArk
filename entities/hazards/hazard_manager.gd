
class_name HazardManager
extends Node2D
## 危机系统：NIGHT 阶段按配置间隔生成危机，驱动修复进度、爆发判定与夜间战报。
##
## 职责边界：
## - 参数全部来自 m1_config.json 的 "crisis" 段。
## - 生成位置必须合法：破洞漏水刷在可行走地面格（且玩家够得着），
##   撞窗威胁刷在左右最外圈的舷窗格；场上数量有上限，不与已有危机重叠。
## - 玩家只通过 repair_near() 参与救火，不直接接触危机节点内部。
## - 爆发判定对所有危机类型一视同仁：超时未修 → 扣 1 点船体 → 危机结算；
##   左右上下 4 扇舷窗与地面漏水走的是同一条超时分支。
## - 爆发判定对所有危机类型一视同仁：超时未修 → 扣 1 点船体 → 危机结算。
##   左右上下 4 扇舷窗与地面漏水走的是同一条超时分支。

const OUTCOME_REPAIRED: StringName = &"repaired"
const OUTCOME_BREACHED: StringName = &"breached"
## 交互半径（切比雪夫距离）：同格或相邻格。
const REACH_RADIUS: int = 1

var _grid: GridModel = null
var _spawn_interval: float = 6.0
var _max_active: int = 4
var _repair_seconds: float = 3.0
var _breach_seconds: float = 25.0
var _hull_max: int = 3

var _active: Array[Interactable] = []
var _ages: Dictionary = {}
var _spawn_timer: float = 0.0
var _spawn_index: int = 0
var _running: bool = false
var _repairs: int = 0
var _hull: int = 3
var _survived: bool = true
var _ground_rows: Array[int] = []
var _window_cells: Array[Vector2i] = []


## 读取危机配置并绑定网格。
## auto_phase = false 时不订阅 EventBus.phase_changed，由调用方手动驱动阶段（自检用）。
func setup(config: Dictionary, grid: GridModel, auto_phase: bool = true) -> void:
	_grid = grid
	var crisis: Dictionary = ConfigLoader.get_dict(config, "crisis")
	_spawn_interval = maxf(ConfigLoader.get_float(crisis, "spawn_interval_seconds", 6.0), 0.5)
	_max_active = maxi(ConfigLoader.get_int(crisis, "max_active", 4), 1)
	_repair_seconds = maxf(ConfigLoader.get_float(crisis, "repair_seconds", 3.0), 0.1)
	_breach_seconds = maxf(ConfigLoader.get_float(crisis, "breach_seconds", 25.0), 1.0)
	_hull_max = maxi(ConfigLoader.get_int(crisis, "hull_max", 3), 1)
	_hull = _hull_max

	_ground_rows = DeckLayout.get_ground_rows(grid)
	_window_cells = DeckLayout.get_window_cells(grid)
	_validate_window_cells()
	if auto_phase:
		EventBus.phase_changed.connect(_on_phase_changed)


## 切换阶段：NIGHT 开始生成，离开 NIGHT 出战报，进入 DAY 清场。
func set_phase(new_phase: int) -> void:
	if new_phase == GameCycle.Phase.NIGHT:
		_begin_night()
	else:
		if _running:
			_end_night()
		if new_phase == GameCycle.Phase.DAY:
			_clear_all()


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)


func _process(delta: float) -> void:
	advance(delta)


## 推进危机计时与生成。测试可直接调用它来手动驱动时间。
func advance(delta: float) -> void:
	if not _running:
		return

	_tick_hazards(delta)

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = _spawn_interval
		spawn_once()


## 立刻生成一个危机。返回是否成功生成。
func spawn_once() -> bool:
	if _grid == null or _active.size() >= _max_active:
		return false

	var want_leak: bool = _spawn_index % 2 == 0
	_spawn_index += 1

	var cell: Vector2i = _pick_leak_cell() if want_leak else _pick_window_cell()
	if cell.x < 0:
		return false
	return spawn_at(&"leak" if want_leak else &"window_threat", cell)


## 在指定格生成指定类型的危机（调试与自检用）。返回是否成功生成。
func spawn_at(kind: StringName, cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		push_warning("HazardManager: spawn_at 目标格非法 %s" % cell)
		return false
	if _active.size() >= _max_active:
		return false
	if _has_hazard_at(cell):
		return false

	var hazard: Interactable = null
	if kind == &"leak":
		hazard = HazardLeak.new()
	elif kind == &"window_threat":
		hazard = HazardWindow.new()
	else:
		push_warning("HazardManager: 未知危机类型 %s" % kind)
		return false

	hazard.name = "Hazard%d" % _spawn_index
	_spawn_index += 1
	add_child(hazard)
	hazard.setup(cell, _grid.cell_size)

	_active.append(hazard)
	_ages[hazard.get_instance_id()] = 0.0
	EventBus.hazard_spawned.emit(hazard.get_kind(), cell)
	return true


## 在 cell 附近（同心或相邻格）推进修复进度。返回是否找到并推进了危机。
func repair_near(cell: Vector2i, delta: float) -> bool:
	var hazard: Interactable = find_near(cell)
	if hazard == null:
		return false

	var finished: bool = hazard.repair(delta / _repair_seconds)
	EventBus.hazard_repair_progress.emit(hazard.get_kind(), hazard.get_cell(), hazard.get_progress())
	if finished:
		_resolve(hazard, OUTCOME_REPAIRED)
	return true


## 找离 cell 最近且够得着的危机（同格或相邻格）。
func find_near(cell: Vector2i) -> Interactable:
	var best: Interactable = null
	var best_distance: int = 99
	for item in _active:
		var hazard: Interactable = item
		if not is_instance_valid(hazard) or hazard.is_resolved():
			continue
		var distance: int = _chebyshev(cell, hazard.get_cell())
		if distance <= REACH_RADIUS and distance < best_distance:
			best_distance = distance
			best = hazard
	return best


func get_active_count() -> int:
	return _active.size()


func get_active_hazards() -> Array[Interactable]:
	return _active


func get_repairs() -> int:
	return _repairs


func get_hull() -> int:
	return _hull


func get_hull_max() -> int:
	return _hull_max


func is_alive() -> bool:
	return _survived


## 超时爆发阈值（秒）。
func get_breach_seconds() -> float:
	return _breach_seconds


## 修满一个危机需要的秒数。
func get_repair_seconds() -> float:
	return _repair_seconds


## 舷窗格列表（自检与调试用）。
func get_window_cells() -> Array[Vector2i]:
	return _window_cells


func _begin_night() -> void:
	_repairs = 0
	_hull = _hull_max
	_survived = true
	_spawn_timer = _spawn_interval * 0.5
	_running = true
	EventBus.hull_changed.emit(_hull, _hull_max)


func _end_night() -> void:
	_running = false
	EventBus.night_report.emit(_repairs, _survived)


func _clear_all() -> void:
	for item in _active:
		var hazard: Interactable = item
		if is_instance_valid(hazard):
			hazard.queue_free()
	_active.clear()
	_ages.clear()


func _tick_hazards(delta: float) -> void:
	# 结算会把危机从 _active 里移除，这里遍历副本，避免同帧漏计后续危机的超时。
	var snapshot: Array = _active.duplicate()
	for item in snapshot:
		var hazard: Interactable = item
		if not is_instance_valid(hazard) or hazard.is_resolved():
			continue
		hazard.tick(delta)
		var key: int = hazard.get_instance_id()
		var age: float = float(_ages.get(key, 0.0)) + delta
		_ages[key] = age
		if age >= _breach_seconds:
			_breach(hazard)


func _breach(hazard: Interactable) -> void:
	_hull -= 1
	if _hull <= 0:
		_hull = 0
		_survived = false
	EventBus.hull_changed.emit(_hull, _hull_max)
	_resolve(hazard, OUTCOME_BREACHED)


func _resolve(hazard: Interactable, outcome: StringName) -> void:
	if not _active.has(hazard):
		return
	_active.erase(hazard)
	_ages.erase(hazard.get_instance_id())
	hazard.mark_resolved()

	if outcome == OUTCOME_REPAIRED:
		_repairs += 1

	var kind: StringName = hazard.get_kind()
	var cell: Vector2i = hazard.get_cell()
	if is_instance_valid(hazard):
		hazard.queue_free()
	EventBus.hazard_resolved.emit(kind, cell, outcome)


## 破洞漏水的候选格：可行走地面格、未被阻挡、且玩家有相邻格可站。
func _pick_leak_cell() -> Vector2i:
	var candidates: Array[Vector2i] = []
	for row: int in _ground_rows:
		for x: int in range(1, _grid.width - 1):
			var cell: Vector2i = Vector2i(x, row)
			if not _is_cell_free(cell):
				continue
			if not _has_reachable_neighbor(cell):
				continue
			candidates.append(cell)
	if candidates.is_empty():
		return Vector2i(-1, -1)
	return candidates[randi() % candidates.size()]


## 撞窗威胁的候选格：左右最外圈的舷窗格。
func _pick_window_cell() -> Vector2i:
	var candidates: Array[Vector2i] = []
	for cell: Vector2i in _window_cells:
		if not _has_hazard_at(cell):
			candidates.append(cell)
	if candidates.is_empty():
		return Vector2i(-1, -1)
	return candidates[randi() % candidates.size()]


func _is_cell_free(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	if _grid.is_blocked(cell):
		return false
	return not _has_hazard_at(cell)


func _has_hazard_at(cell: Vector2i) -> bool:
	for item in _active:
		var hazard: Interactable = item
		if is_instance_valid(hazard) and hazard.get_cell() == cell:
			return true
	return false


func _has_reachable_neighbor(cell: Vector2i) -> bool:
	var offsets: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
	]
	for offset: Vector2i in offsets:
		var neighbor: Vector2i = cell + offset
		if not _grid.is_in_bounds(neighbor):
			continue
		var cell_type: int = _grid.get_cell_type(neighbor)
		if cell_type != GridModel.CellType.FLOOR and cell_type != GridModel.CellType.LADDER:
			continue
		if _grid.is_blocked(neighbor):
			continue
		return true
	return false


func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## 确认 4 扇舷窗在网格里确实是 WINDOW 类型，否则撞窗威胁的判定会走偏。
func _validate_window_cells() -> void:
	for cell: Vector2i in _window_cells:
		if _grid.get_cell_type(cell) != GridModel.CellType.WINDOW:
			push_warning("HazardManager: 舷窗格 %s 不是 WINDOW 类型" % cell)
