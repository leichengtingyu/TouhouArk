class_name FloodSystem
extends RefCounted
## 分层水密分舱、积水排水与总电闸跳闸的纯逻辑核心（零渲染依赖）。
##
## 职责边界：
## - 只读 GridModel（格子类型 / 平台覆盖 / 占格数据）与 M2DeckOps（层行几何），
##   绝不修改网格数据；渲染全部由 GridView / HUD 订阅信号完成。
## - 全部水电数值收敛在常量字典 FLOOD_CONFIG，setup() 支持外部覆盖（调参用）。
## - 跨模块通信一律走 EventBus 信号；船体耐久扣减通过 dawn_damage_requested 交给 HazardManager。
##
## 水密分舱规则：
## - 水平：PARTITION（隔）把同一层左右两侧彻底隔断；
## - 垂直：DECK_SLAB（板）与 HULL_WALL（壁）隔离上下两层；
## - 挑高：ATRIUM_OPEN（拆楼板后的开口）让上下两层合并成同一个大水密舱，总列数叠加；
## - 梯井：LADDER（梯）平时上下分舱独立，上层水位 >= deep_water_threshold 时
##   继续涌入的水量向正下方相邻分舱溢流；
## - 高架平台 PLATFORM 不隔断水体，只给站在上面的角色提供防淹免疫。
##
## 容量归一化：以 4 列宽船舱为 1.0 容量单位，
## capacity_factor = clamp(total_columns / 4.0, 0.75, 2.5)；
## 实际水位百分比变化量 = 原始水量变化 / capacity_factor。

## 全部水电数值（默认值）。setup() 的 overrides 可按 key 覆盖。
const FLOOD_CONFIG: Dictionary = {
	"hole_leak_rate": 2.5,
	"window_surge_amount": 20.0,
	"manual_bail_rate": 4.0,
	"pump_drain_rate": 5.0,
	"wading_threshold": 30.0,
	"wading_speed_mult": 0.65,
	"deep_water_threshold": 85.0,
	"deep_water_speed_mult": 0.50,
	"breaker_trip_threshold": 65.0,
	"breaker_reset_hold_sec": 1.2,
	"overload_buffer_sec": 15.0,
	"dawn_drain_ratio": 0.60,
	"dawn_damage_threshold": 80.0,
}

## 容量归一化的基准列数与钳制范围。
const CAPACITY_BASE_COLUMNS: float = 4.0
const CAPACITY_MIN: float = 0.75
const CAPACITY_MAX: float = 2.5

## 危机类型与结果码（与 HazardManager 保持一致）。
const LEAK_KIND: StringName = &"leak"
const WINDOW_KIND: StringName = &"window_threat"
const OUTCOME_BREACHED: StringName = &"breached"

## 设备方块 id 与原子词条。
const PUMP_BLOCK_ID: StringName = &"pump_1x1"
const PUMP_TRAIT: String = "powered_pump"
const CRATE_BLOCK_ID: StringName = &"crate_1x1"
const BUFFER_TRAIT: String = "window_buffer"
const MAT_BLOCK_ID: StringName = &"mat_2x1"
const WALKWAY_TRAIT: String = "flood_walkway"
const BREAKER_BLOCK_ID: StringName = &"donation_box_1x1"
const BREAKER_TRAIT: String = "main_breaker"

## 塞钱箱合闸的可达半径（切比雪夫距离）：同格或相邻格。
const REACH_RADIUS: int = 1

## 黎明结算时仍有分舱泡水，额外扣 1 点船体耐久。
const DAWN_DAMAGE_AMOUNT: int = 1

## 黎明结算请求扣减船体耐久（由场景接到 HazardManager.apply_flood_damage）。
signal dawn_damage_requested(amount: int)


## 一个水密分舱。
class Compartment:
	extends RefCounted

	var id: int = 0
	## 舱内格（各层上半行 + 承重底行 + 挑高开口格）。
	var cells: Array[Vector2i] = []
	## 每列的纵向跨度：x -> Vector2i(min_row, max_row)。
	var column_spans: Dictionary = {}
	## 总列数（跨层合并时叠加）。
	var total_columns: int = 0
	var capacity_factor: float = 1.0
	## 当前水位百分比（0.0 ~ 100.0）。
	var level: float = 0.0
	## 舱内通电抽水泵数量。
	var pump_count: int = 0
	## 梯井下溢目标分舱 id。
	var lower_ids: Array[int] = []
	var min_row: int = 0
	var max_row: int = 0


var _grid: GridModel = null
var _ops: M2DeckOps = null
var _config: Dictionary = {}
var _compartments: Array[Compartment] = []
## 舱内格 -> 分舱 id。
var _cell_index: Dictionary = {}
## 未修复的破洞漏水格。
var _leak_cells: Dictionary = {}
## 塞钱箱（总电闸）所在格。
var _breaker_cells: Array[Vector2i] = []
var _is_power_tripped: bool = false
var _overload_buffer_timer: float = 0.0
var _last_buffer_second: int = -1
var _breaker_progress: float = 0.0
var _breaker_held_since_advance: bool = false
var _power_restored_at_dawn: bool = false
## 当前正在被手动舀水的分舱 id 与宽限计时（仅供只读净速率查询，不改任何排水逻辑）。
var _manual_bail_compartment_id: int = -1
var _manual_bail_timer: float = 0.0
## 重新分舱时失去归属的残水（原始水量），下次分舱时并回最大的分舱。
var _pending_raw: float = 0.0
var _phase: int = GameCycle.Phase.DAY


## 绑定网格与甲板算法规，并按 overrides 覆盖默认水电数值。
func setup(grid: GridModel, ops: M2DeckOps, overrides: Dictionary = {}) -> bool:
	if grid == null:
		push_error("FloodSystem: setup 需要有效的 GridModel")
		return false
	_grid = grid
	_ops = ops

	_config = FLOOD_CONFIG.duplicate()
	for key: Variant in overrides.keys():
		if not _config.has(key):
			push_warning("FloodSystem: 未知配置项 %s，已忽略" % [key])
			continue
		_config[key] = float(overrides[key])

	_connect_bus()
	rebuild_topology()
	return true


## 断开所有 EventBus 订阅（RefCounted 不会自动清理，销毁前必须显式调用）。
func dispose() -> void:
	if EventBus.hazard_spawned.is_connected(_on_hazard_spawned):
		EventBus.hazard_spawned.disconnect(_on_hazard_spawned)
	if EventBus.hazard_resolved.is_connected(_on_hazard_resolved):
		EventBus.hazard_resolved.disconnect(_on_hazard_resolved)
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)


func _connect_bus() -> void:
	if not EventBus.hazard_spawned.is_connected(_on_hazard_spawned):
		EventBus.hazard_spawned.connect(_on_hazard_spawned)
	if not EventBus.hazard_resolved.is_connected(_on_hazard_resolved):
		EventBus.hazard_resolved.connect(_on_hazard_resolved)
	if not EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.connect(_on_phase_changed)
	if not EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.connect(_on_grid_changed)


## 读取一项水电数值。
func get_value(key: String) -> float:
	return float(_config.get(key, FLOOD_CONFIG.get(key, 0.0)))


## 当前配置快照（自检与调试用）。
func get_config() -> Dictionary:
	return _config.duplicate()


# —— 拓扑划分 ——

## 重新扫描全船已建舱室格，划分连通的水密分舱，并按原格子比例守恒迁移已有水量。
func rebuild_topology() -> void:
	var snapshot: Array[Dictionary] = []
	for compartment: Compartment in _compartments:
		snapshot.append({
			"raw": compartment.level * compartment.capacity_factor,
			"cells": compartment.cells.duplicate(),
		})

	_build_compartments()
	_restore_water(snapshot)
	_refresh_breaker_cells()
	EventBus.compartment_topology_changed.emit(_compartments.size())
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


func _build_compartments() -> void:
	_compartments.clear()
	_cell_index.clear()
	if _grid == null or _ops == null:
		return

	var decks: Array[M2DeckOps.DeckInfo] = _ops.get_decks()
	if decks.is_empty():
		return

	# 1) 每层按连续舱室列切段：隔墙列与未建缺口都会断开连续性。
	var node_cells: Array = []
	var node_columns: Array = []
	var node_at: Dictionary = {}
	var parents: Array[int] = []

	for deck: M2DeckOps.DeckInfo in decks:
		var columns: Array[int] = _cabin_columns(deck)
		var run: Array[int] = []
		for column: int in columns:
			if not run.is_empty() and column != run[run.size() - 1] + 1:
				_append_node(deck, run, node_cells, node_columns, node_at, parents)
				run = []
			run.append(column)
		if not run.is_empty():
			_append_node(deck, run, node_cells, node_columns, node_at, parents)

	if node_cells.is_empty():
		return

	# 2) 垂直方向：挑高开口合并上下分舱，梯井记录下溢链接。
	var atrium_cells: Array[Vector2i] = []
	var ladder_links: Array = []
	for index: int in range(decks.size() - 1):
		var lower: M2DeckOps.DeckInfo = decks[index]
		var upper: M2DeckOps.DeckInfo = decks[index + 1]
		for x: int in range(_grid.width):
			var lower_node: int = int(node_at.get(Vector2i(x, lower.index), -1))
			var upper_node: int = int(node_at.get(Vector2i(x, upper.index), -1))
			if lower_node < 0 or upper_node < 0:
				continue
			var slab_type: int = _grid.get_cell_type(Vector2i(x, lower.slab_row))
			if slab_type == GridModel.CellType.ATRIUM_OPEN:
				var root_a: int = _find_root(parents, lower_node)
				var root_b: int = _find_root(parents, upper_node)
				if root_a != root_b:
					parents[root_b] = root_a
				atrium_cells.append(Vector2i(x, lower.slab_row))
			elif slab_type == GridModel.CellType.LADDER:
				ladder_links.append([upper_node, lower_node])

	# 3) 合并成最终分舱。
	var root_to_compartment: Dictionary = {}
	for index: int in range(node_cells.size()):
		var root: int = _find_root(parents, index)
		if not root_to_compartment.has(root):
			var created: Compartment = Compartment.new()
			created.id = _compartments.size()
			_compartments.append(created)
			root_to_compartment[root] = created
		var compartment: Compartment = root_to_compartment[root]
		var cells: Array = node_cells[index]
		for value: Variant in cells:
			_append_cell(compartment, value as Vector2i)
		var columns: Array = node_columns[index]
		compartment.total_columns += columns.size()

	for cell: Vector2i in atrium_cells:
		var root: int = _find_root(parents, int(node_at.get(Vector2i(cell.x, _deck_index_at_row(cell.y + 1)), -1)))
		if root < 0 or not root_to_compartment.has(root):
			continue
		_append_cell(root_to_compartment[root] as Compartment, cell)

	# 4) 派生属性：列跨度、容量倍率、抽水泵数量。
	for compartment: Compartment in _compartments:
		compartment.capacity_factor = clampf(
			float(compartment.total_columns) / CAPACITY_BASE_COLUMNS, CAPACITY_MIN, CAPACITY_MAX
		)
		compartment.min_row = 999999
		compartment.max_row = -999999
		for cell: Vector2i in compartment.cells:
			compartment.min_row = mini(compartment.min_row, cell.y)
			compartment.max_row = maxi(compartment.max_row, cell.y)
			var span: Vector2i = compartment.column_spans.get(cell.x, Vector2i(cell.y, cell.y))
			span.x = mini(span.x, cell.y)
			span.y = maxi(span.y, cell.y)
			compartment.column_spans[cell.x] = span
		compartment.pump_count = _count_pumps(compartment)

	# 5) 梯井下溢链接（上层分舱 -> 正下方相邻分舱）。
	for link: Variant in ladder_links:
		var pair: Array = link as Array
		var upper_root: int = _find_root(parents, int(pair[0]))
		var lower_root: int = _find_root(parents, int(pair[1]))
		if upper_root == lower_root:
			continue
		if not root_to_compartment.has(upper_root) or not root_to_compartment.has(lower_root):
			continue
		var upper_compartment: Compartment = root_to_compartment[upper_root]
		var lower_compartment: Compartment = root_to_compartment[lower_root]
		if not upper_compartment.lower_ids.has(lower_compartment.id):
			upper_compartment.lower_ids.append(lower_compartment.id)


## 某一层实际属于舱室的列：上半行与承重底行都必须是地板（隔墙列不算）。
func _cabin_columns(deck: M2DeckOps.DeckInfo) -> Array[int]:
	var columns: Array[int] = []
	for x: int in range(_grid.width):
		var top: int = _grid.get_cell_type(Vector2i(x, deck.window_row))
		var bottom: int = _grid.get_cell_type(Vector2i(x, deck.floor_row))
		if top == GridModel.CellType.FLOOR and bottom == GridModel.CellType.FLOOR:
			columns.append(x)
	return columns


func _append_node(
	deck: M2DeckOps.DeckInfo,
	run: Array[int],
	node_cells: Array,
	node_columns: Array,
	node_at: Dictionary,
	parents: Array[int]
) -> void:
	var index: int = node_cells.size()
	var cells: Array[Vector2i] = []
	var columns: Array[Vector2i] = []
	for column: int in run:
		cells.append(Vector2i(column, deck.window_row))
		cells.append(Vector2i(column, deck.floor_row))
		columns.append(Vector2i(column, deck.index))
		node_at[Vector2i(column, deck.index)] = index
	node_cells.append(cells)
	node_columns.append(columns)
	parents.append(index)


func _append_cell(compartment: Compartment, cell: Vector2i) -> void:
	if _cell_index.has(cell):
		return
	_cell_index[cell] = compartment.id
	compartment.cells.append(cell)


func _find_root(parents: Array[int], index: int) -> int:
	var current: int = index
	while parents[current] != current:
		parents[current] = parents[parents[current]]
		current = parents[current]
	return current


func _deck_index_at_row(row: int) -> int:
	if _ops == null:
		return -1
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(row)
	if deck == null:
		return -1
	return deck.index


func _count_pumps(compartment: Compartment) -> int:
	var total: int = 0
	for cell: Vector2i in compartment.cells:
		for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
			if occupant.block_type == PUMP_BLOCK_ID or occupant.has_trait(PUMP_TRAIT):
				total += 1
	return total


func _refresh_breaker_cells() -> void:
	_breaker_cells.clear()
	if _grid == null:
		return
	var full: Rect2i = _grid.get_full_bounds()
	for y: int in range(full.position.y, full.position.y + full.size.y):
		for x: int in range(full.size.x):
			var cell: Vector2i = Vector2i(full.position.x + x, y)
			for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
				if occupant.block_type == BREAKER_BLOCK_ID or occupant.has_trait(BREAKER_TRAIT):
					if not _breaker_cells.has(cell):
						_breaker_cells.append(cell)


## 按原格子比例把旧分舱的水量迁到新分舱：水量既不凭空消失也不翻倍。
func _restore_water(snapshot: Array[Dictionary]) -> void:
	var raw_by_id: Dictionary = {}
	for entry: Dictionary in snapshot:
		var raw: float = float(entry["raw"])
		if raw <= 0.0:
			continue
		var surviving: Array[Vector2i] = []
		var cells: Array = entry["cells"]
		for value: Variant in cells:
			var cell: Vector2i = value as Vector2i
			if _cell_index.has(cell):
				surviving.append(cell)
		if surviving.is_empty():
			_pending_raw += raw
			continue
		var share: float = raw / float(surviving.size())
		for cell: Vector2i in surviving:
			var id: int = int(_cell_index[cell])
			raw_by_id[id] = float(raw_by_id.get(id, 0.0)) + share

	if _pending_raw > 0.0 and not _compartments.is_empty():
		var largest: Compartment = _compartments[0]
		for compartment: Compartment in _compartments:
			if compartment.total_columns > largest.total_columns:
				largest = compartment
		raw_by_id[largest.id] = float(raw_by_id.get(largest.id, 0.0)) + _pending_raw
		_pending_raw = 0.0

	for compartment: Compartment in _compartments:
		var raw: float = float(raw_by_id.get(compartment.id, 0.0))
		compartment.level = clampf(raw / compartment.capacity_factor, 0.0, 100.0)


# —— 查询 ——

func get_compartments() -> Array[Compartment]:
	return _compartments


func get_compartment_count() -> int:
	return _compartments.size()


func get_compartment_by_id(id: int) -> Compartment:
	for compartment: Compartment in _compartments:
		if compartment.id == id:
			return compartment
	return null


## 某一格所属的水密分舱；不属于任何分舱返回 null。
func get_compartment_at(cell: Vector2i) -> Compartment:
	if not _cell_index.has(cell):
		return null
	return get_compartment_by_id(int(_cell_index[cell]))


## 某一格所在分舱的水位百分比；不属于任何分舱返回 0.0。
func get_level_at(cell: Vector2i) -> float:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return 0.0
	return compartment.level


## 全船最高分舱水位（%）。
func get_max_level() -> float:
	var best: float = 0.0
	for compartment: Compartment in _compartments:
		best = maxf(best, compartment.level)
	return best


func is_power_tripped() -> bool:
	return _is_power_tripped


func get_overload_buffer_timer() -> float:
	return _overload_buffer_timer


func get_breaker_reset_progress() -> float:
	return _breaker_progress


func was_power_restored_at_dawn() -> bool:
	return _power_restored_at_dawn


func get_breaker_cells() -> Array[Vector2i]:
	return _breaker_cells


func get_leak_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for key: Variant in _leak_cells.keys():
		cells.append(key as Vector2i)
	return cells


## 主角是否够得着塞钱箱（同格或相邻格）。
func is_at_breaker(cell: Vector2i) -> bool:
	for breaker: Vector2i in _breaker_cells:
		if maxi(absi(breaker.x - cell.x), absi(breaker.y - cell.y)) <= REACH_RADIUS:
			return true
	return false


## 贴近容差判定：覆盖塞钱箱所在格、左右 ±1 格及涉水缓步跨格边界（同一层可触达）。
func is_near_breaker_position(cell: Vector2i, body_center: Vector2) -> bool:
	if is_at_breaker(cell):
		return true
	if _grid == null:
		return false
	var cell_size: float = float(_grid.cell_size)
	var max_dist: float = cell_size * 1.5 + 0.5
	for breaker: Vector2i in _breaker_cells:
		var breaker_center: Vector2 = Vector2(
			(float(breaker.x) + 0.5) * cell_size,
			(float(breaker.y) + 0.5) * cell_size
		)
		if absf(body_center.x - breaker_center.x) <= max_dist and absf(body_center.y - breaker_center.y) <= max_dist:
			return true
	return false


## 只读查询：跳闸期间返回离主角最近且可达的塞钱箱格；未跳闸或够不着返回 Vector2i(-1, -1)。
func get_reachable_breaker_cell(cell: Vector2i, body_center: Vector2) -> Vector2i:
	if not _is_power_tripped or _grid == null:
		return Vector2i(-1, -1)
	var cell_size: float = float(_grid.cell_size)
	var max_dist: float = cell_size * 1.5 + 0.5
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_dx: float = INF
	var best_dist2: float = INF
	for breaker: Vector2i in _breaker_cells:
		var in_grid_reach: bool = maxi(absi(breaker.x - cell.x), absi(breaker.y - cell.y)) <= REACH_RADIUS
		var breaker_center: Vector2 = get_cell_center(breaker)
		var in_pixel_reach: bool = absf(body_center.x - breaker_center.x) <= max_dist and absf(body_center.y - breaker_center.y) <= max_dist
		if not in_grid_reach and not in_pixel_reach:
			continue
		var dx: float = absf(body_center.x - breaker_center.x)
		var dist2: float = body_center.distance_squared_to(breaker_center)
		if best_cell.x < 0 or dx < best_dx - 0.01 or (absf(dx - best_dx) <= 0.01 and dist2 < best_dist2):
			best_cell = breaker
			best_dx = dx
			best_dist2 = dist2
	return best_cell


## 只读查询：格子中心世界像素坐标。
func get_cell_center(cell: Vector2i) -> Vector2:
	if _grid == null:
		return Vector2.ZERO
	var cell_size: float = float(_grid.cell_size)
	return Vector2((float(cell.x) + 0.5) * cell_size, (float(cell.y) + 0.5) * cell_size)


## 涉水移动速度倍率：>= 30% 乘 0.65，>= 85% 乘 0.50；平台与防滑垫完全免疫。
func get_wading_speed_multiplier(cell: Vector2i) -> float:
	if is_flood_immune(cell):
		return 1.0
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return 1.0
	if compartment.level >= get_value("deep_water_threshold"):
		return get_value("deep_water_speed_mult")
	if compartment.level >= get_value("wading_threshold"):
		return get_value("wading_speed_mult")
	return 1.0


## 这一格是否免疫涉水减速：站在高架平台上，或脚下踩着防滑垫。
func is_flood_immune(cell: Vector2i) -> bool:
	if _grid == null:
		return false
	if _grid.is_platform(cell):
		return true
	for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
		if occupant.block_type == MAT_BLOCK_ID or occupant.has_trait(WALKWAY_TRAIT):
			return true
	return false


# —— 进水来源 ——

## 登记一个未修复的破洞（黑夜中每帧持续漏水）。
func add_leak(cell: Vector2i) -> void:
	_leak_cells[cell] = true


func remove_leak(cell: Vector2i) -> void:
	_leak_cells.erase(cell)


func clear_leaks() -> void:
	_leak_cells.clear()


## 舷窗破窗瞬时灌水。返回 true 表示被紧邻的防撞箱抵消（并消耗防撞箱耐久）。
func inject_window_surge(window_cell: Vector2i) -> bool:
	if _grid == null:
		return false
	var crate_cell: Vector2i = _find_buffer_crate(window_cell)
	if crate_cell.x >= 0:
		_consume_buffer_crate(crate_cell)
		return true

	var target: Vector2i = _adjacent_cabin_cell(window_cell)
	var compartment: Compartment = get_compartment_at(target)
	if compartment == null:
		return false
	_add_raw(compartment, get_value("window_surge_amount"))
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)
	return false


func _find_buffer_crate(window_cell: Vector2i) -> Vector2i:
	for dy: int in range(-REACH_RADIUS, REACH_RADIUS + 1):
		for dx: int in range(-REACH_RADIUS, REACH_RADIUS + 1):
			if dx == 0 and dy == 0:
				continue
			var cell: Vector2i = window_cell + Vector2i(dx, dy)
			if not _grid.is_in_bounds(cell):
				continue
			for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
				if occupant.block_type == CRATE_BLOCK_ID or occupant.has_trait(BUFFER_TRAIT):
					return cell
	return Vector2i(-1, -1)


## 消耗防撞箱耐久：抵消一次破窗灌水后耐久耗尽，箱子被移除并广播给视觉层。
func _consume_buffer_crate(cell: Vector2i) -> void:
	for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
		if occupant.block_type == CRATE_BLOCK_ID or occupant.has_trait(BUFFER_TRAIT):
			var occupant_id: int = occupant.id
			_grid.remove_occupant(occupant_id)
			EventBus.furniture_crushed.emit(occupant_id, cell)
			return


## 紧邻舷窗的船舱格（优先左右，其次上下与斜向）。
func _adjacent_cabin_cell(window_cell: Vector2i) -> Vector2i:
	var offsets: Array[Vector2i] = [
		Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(-1, 1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1),
	]
	for offset: Vector2i in offsets:
		var cell: Vector2i = window_cell + offset
		if _cell_index.has(cell):
			return cell
	return Vector2i(-1, -1)


## 向分舱注入原始水量：水位变化量 = 原始水量 / capacity_factor。
## 上层水位已达深水阈值（或已满）时，多余水量经梯井向正下方分舱溢流。
func _add_raw(compartment: Compartment, raw: float) -> void:
	if compartment == null or raw <= 0.0:
		return
	var deep_threshold: float = get_value("deep_water_threshold")
	if compartment.level >= deep_threshold and not compartment.lower_ids.is_empty():
		_overflow_down(compartment, raw)
		return

	var room: float = (100.0 - compartment.level) * compartment.capacity_factor
	if raw <= room:
		compartment.level = clampf(compartment.level + raw / compartment.capacity_factor, 0.0, 100.0)
		return

	compartment.level = 100.0
	var excess: float = raw - room
	if excess > 0.0 and not compartment.lower_ids.is_empty():
		_overflow_down(compartment, excess)


func _overflow_down(compartment: Compartment, raw: float) -> void:
	var share: float = raw / float(compartment.lower_ids.size())
	for id: int in compartment.lower_ids:
		_add_raw(get_compartment_by_id(id), share)


# —— 排水 ——

## 主角手动舀水：按 manual_bail_rate * delta / capacity_factor 降低所在分舱水位。
## 返回是否真的舀到了水（分舱水位 > 0）。
func manual_bail(cell: Vector2i, delta: float) -> bool:
	if delta <= 0.0:
		return false
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null or compartment.level <= 0.0:
		return false
	var raw: float = get_value("manual_bail_rate") * delta
	compartment.level = maxf(compartment.level - raw / compartment.capacity_factor, 0.0)
	_manual_bail_compartment_id = compartment.id
	_manual_bail_timer = 0.15
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)
	return true


## 停止手动舀水时清除当前手动舀水分舱标记（供净变化速率查询）。
func clear_manual_bail() -> void:
	var was_bailing: bool = _manual_bail_compartment_id != -1
	_manual_bail_compartment_id = -1
	_manual_bail_timer = 0.0
	if was_bailing and _grid != null:
		EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


## 只读查询：计算某个分舱当前的净水位变化速率（%/秒，正 = 净上涨，负 = 净下降）。
func get_compartment_net_rate(compartment_id: int) -> float:
	var compartment: Compartment = get_compartment_by_id(compartment_id)
	if compartment == null:
		return 0.0
	var inflows: Dictionary = _compute_compartment_inflow_raw_rates()
	var raw_in: float = float(inflows.get(compartment.id, 0.0))
	var raw_out: float = 0.0
	if not _is_power_tripped and compartment.pump_count > 0:
		raw_out += get_value("pump_drain_rate") * float(compartment.pump_count)
	if _manual_bail_compartment_id == compartment.id and _manual_bail_timer > 0.0:
		raw_out += get_value("manual_bail_rate")
	var net_raw: float = raw_in - raw_out
	if compartment.level <= 0.0 and net_raw < 0.0:
		return 0.0
	if compartment.level >= 100.0 and net_raw > 0.0:
		return 0.0
	return net_raw / compartment.capacity_factor


## 只读查询：某一格所在分舱的净水位变化速率（%/秒）。
func get_level_net_rate_at(cell: Vector2i) -> float:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return 0.0
	return get_compartment_net_rate(compartment.id)


## 只读查询：分舱水位趋势（1 = 上涨 > +0.05%/s，-1 = 下降 < -0.05%/s，0 = 持平）。
func get_compartment_trend(compartment_id: int) -> int:
	var rate: float = get_compartment_net_rate(compartment_id)
	if rate > 0.05:
		return 1
	if rate < -0.05:
		return -1
	return 0


func _compute_compartment_inflow_raw_rates() -> Dictionary:
	var raw_inflows: Dictionary = {}
	if _phase != GameCycle.Phase.NIGHT:
		return raw_inflows
	var leak_rate: float = get_value("hole_leak_rate")
	for key: Variant in _leak_cells.keys():
		var compartment: Compartment = get_compartment_at(key as Vector2i)
		if compartment == null:
			continue
		raw_inflows[compartment.id] = float(raw_inflows.get(compartment.id, 0.0)) + leak_rate
	# 考虑上层分舱 >= deep_water_threshold 时经梯井向正下方分舱溢流的原始进水速率。
	var deep_threshold: float = get_value("deep_water_threshold")
	var sorted_comps: Array[Compartment] = _compartments.duplicate()
	sorted_comps.sort_custom(func(a: Compartment, b: Compartment) -> bool: return a.min_row < b.min_row)
	for compartment: Compartment in sorted_comps:
		var incoming: float = float(raw_inflows.get(compartment.id, 0.0))
		if incoming <= 0.0:
			continue
		if compartment.level >= deep_threshold and not compartment.lower_ids.is_empty():
			raw_inflows[compartment.id] = 0.0
			var share: float = incoming / float(compartment.lower_ids.size())
			for lower_id: int in compartment.lower_ids:
				raw_inflows[lower_id] = float(raw_inflows.get(lower_id, 0.0)) + share
	return raw_inflows


# —— 总电闸 ——

## 塞钱箱长按 E 合闸。返回 true 表示这次长按被合闸交互接管（优先于舀水）。
func hold_breaker_reset(cell: Vector2i, delta: float) -> bool:
	return _advance_breaker_reset(is_at_breaker(cell), delta)


## 带贴近像素容差的塞钱箱合闸：涉水缓步接近边界时同样顺滑响应。
func hold_breaker_reset_near(cell: Vector2i, body_center: Vector2, delta: float) -> bool:
	return _advance_breaker_reset(is_near_breaker_position(cell, body_center), delta)


func _advance_breaker_reset(in_reach: bool, delta: float) -> bool:
	if not _is_power_tripped or _phase == GameCycle.Phase.SUMMARY:
		_breaker_progress = 0.0
		_breaker_held_since_advance = false
		return false
	if not in_reach:
		_breaker_progress = 0.0
		_breaker_held_since_advance = false
		return false
	_breaker_held_since_advance = true
	if delta <= 0.0:
		return true

	var hold_sec: float = maxf(get_value("breaker_reset_hold_sec"), 0.01)
	_breaker_progress = clampf(_breaker_progress + delta / hold_sec, 0.0, 1.0)
	if _breaker_progress >= 1.0:
		_reset_breaker()
	return true


## 松开 E：合闸进度清零。
func release_breaker_reset() -> void:
	_breaker_progress = 0.0
	_breaker_held_since_advance = false


func _reset_breaker() -> void:
	_breaker_progress = 0.0
	_breaker_held_since_advance = false
	_is_power_tripped = false
	_overload_buffer_timer = maxf(get_value("overload_buffer_sec"), 0.0)
	_last_buffer_second = ceili(_overload_buffer_timer * 10.0)
	EventBus.breaker_reset.emit()
	EventBus.overload_buffer_updated.emit(_overload_buffer_timer)
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


func _trip_breaker() -> void:
	_is_power_tripped = true
	_breaker_progress = 0.0
	_breaker_held_since_advance = false
	EventBus.breaker_tripped.emit()
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


func _check_breaker_trip() -> bool:
	if _is_power_tripped or _overload_buffer_timer > 0.0:
		return false
	if get_max_level() < get_value("breaker_trip_threshold"):
		return false
	_trip_breaker()
	return true


# —— 逐帧推进 ——

## 推进破洞漏水、抽水泵排水、过载缓冲倒计时与跳闸判定。
func advance(delta: float) -> void:
	if _grid == null or delta <= 0.0:
		return
	var changed: bool = false

	if _phase == GameCycle.Phase.NIGHT:
		var leak_rate: float = get_value("hole_leak_rate")
		for key: Variant in _leak_cells.keys():
			var compartment: Compartment = get_compartment_at(key as Vector2i)
			if compartment == null:
				continue
			_add_raw(compartment, leak_rate * delta)
			changed = true

	if not _is_power_tripped:
		var pump_rate: float = get_value("pump_drain_rate")
		for compartment: Compartment in _compartments:
			if compartment.pump_count <= 0 or compartment.level <= 0.0:
				continue
			var raw: float = pump_rate * delta * float(compartment.pump_count)
			compartment.level = maxf(compartment.level - raw / compartment.capacity_factor, 0.0)
			changed = true

	if _manual_bail_timer > 0.0:
		_manual_bail_timer = maxf(_manual_bail_timer - delta, 0.0)
		if _manual_bail_timer <= 0.0:
			_manual_bail_compartment_id = -1

	if _overload_buffer_timer > 0.0:
		_overload_buffer_timer = maxf(_overload_buffer_timer - delta, 0.0)
		var tenth: int = ceili(_overload_buffer_timer * 10.0)
		if tenth != _last_buffer_second:
			_last_buffer_second = tenth
			EventBus.overload_buffer_updated.emit(_overload_buffer_timer)

	if _check_breaker_trip():
		changed = true

	if not _is_power_tripped:
		release_breaker_reset()
	elif _breaker_progress > 0.0:
		if _breaker_held_since_advance:
			_breaker_held_since_advance = false
		else:
			release_breaker_reset()

	if changed:
		EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


# —— 阶段与黎明结算 ——

## 阶段切换：进入黑夜重新分舱；进入结算执行黎明排水与泡水损伤。
func set_phase(new_phase: int) -> void:
	_phase = new_phase
	_leak_cells.clear()
	clear_manual_bail()
	if new_phase != GameCycle.Phase.NIGHT:
		release_breaker_reset()
	if new_phase == GameCycle.Phase.NIGHT:
		_power_restored_at_dawn = false
		rebuild_topology()
	elif new_phase == GameCycle.Phase.SUMMARY:
		apply_dawn_settlement()


func get_phase() -> int:
	return _phase


## 黎明结算：每个分舱排走 dawn_drain_ratio 比例的积水；
## 结算瞬间若仍有分舱水位 >= dawn_damage_threshold，额外扣 1 点船体耐久；
## 排水后若全船最高水位已降回 < 65%（总闸跳闸线以下），自动复位供电避免次日白昼死锁。
func apply_dawn_settlement() -> Dictionary:
	var threshold: float = get_value("dawn_damage_threshold")
	var damaged: bool = false
	for compartment: Compartment in _compartments:
		if compartment.level >= threshold:
			damaged = true
	if damaged:
		dawn_damage_requested.emit(DAWN_DAMAGE_AMOUNT)

	var ratio: float = clampf(get_value("dawn_drain_ratio"), 0.0, 1.0)
	var drained: float = 0.0
	for compartment: Compartment in _compartments:
		var before: float = compartment.level
		compartment.level = clampf(before * (1.0 - ratio), 0.0, 100.0)
		drained += before - compartment.level

	_power_restored_at_dawn = false
	var trip_threshold: float = get_value("breaker_trip_threshold")
	if get_max_level() < trip_threshold:
		var had_buffer: bool = _overload_buffer_timer > 0.0
		_overload_buffer_timer = 0.0
		_last_buffer_second = -1
		if _is_power_tripped:
			_is_power_tripped = false
			_breaker_progress = 0.0
			_breaker_held_since_advance = false
			_power_restored_at_dawn = true
			EventBus.breaker_reset.emit()
			EventBus.overload_buffer_updated.emit(0.0)
		elif had_buffer:
			EventBus.overload_buffer_updated.emit(0.0)

	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)
	return {"damaged": damaged, "drained": drained, "power_restored": _power_restored_at_dawn}


# —— 自检与调试 ——

## 直接设定某一格所在分舱的水位（自检与调试用）。
func set_level_at(cell: Vector2i, level: float) -> void:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return
	compartment.level = clampf(level, 0.0, 100.0)
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


## 向某一格所在分舱注入原始水量（自检与调试用）。
func add_raw_water(cell: Vector2i, raw: float) -> void:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return
	_add_raw(compartment, raw)
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


# —— EventBus 订阅 ——

func _on_hazard_spawned(kind: StringName, cell: Vector2i) -> void:
	if kind == LEAK_KIND:
		add_leak(cell)


func _on_hazard_resolved(kind: StringName, cell: Vector2i, outcome: StringName) -> void:
	_leak_cells.erase(cell)
	if kind == WINDOW_KIND and outcome == OUTCOME_BREACHED:
		inject_window_surge(cell)


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)


func _on_grid_changed() -> void:
	rebuild_topology()
