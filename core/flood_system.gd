class_name FloodSystem
extends RefCounted
## 分层水密分舱、积水排水与分布式供电的纯逻辑核心（零渲染依赖）。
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
	"max_effective_dilution_cols": 6,
	"manual_bail_rate": 4.0,
	"pump_drain_rate": 2.0,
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

## 设备原子词条。
const PUMP_TRAIT: String = "powered_pump"
const BUFFER_TRAIT: String = "window_buffer"
const WALKWAY_TRAIT: String = "flood_walkway"
const BREAKER_TRAIT: String = "main_breaker"

## 塞钱箱合闸的可达半径（切比雪夫距离）：同格或相邻格。
const REACH_RADIUS: int = 1

## 黎明结算时仍有分舱泡水，额外扣 1 点船体耐久。
const DAWN_DAMAGE_AMOUNT: int = 1

## ModifierStack 通用属性键与安全夹紧范围（严禁篡改 FLOOD_CONFIG 基础常量）。
const STAT_POWER_TRIP_THRESHOLD_PCT: StringName = &"power_trip_threshold_pct"
const STAT_LEAK_INFLOW_RATE: StringName = &"leak_inflow_rate"
const MIN_POWER_TRIP_THRESHOLD_PCT: float = 20.0
const MAX_POWER_TRIP_THRESHOLD_PCT: float = 95.0
const MIN_LEAK_INFLOW_RATE: float = 0.5

## 重力下渗默认参数（与 FLOOD_CONFIG 保持独立以保持基础表契约）。
const DEFAULT_GRAVITY_SEEPAGE_ENABLED: bool = true
const DEFAULT_GRAVITY_SEEPAGE_THRESHOLD_PCT: float = 30.0
const DEFAULT_GRAVITY_SEEPAGE_RATE_PCT_PER_SEC: float = 1.0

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
	## 舱内抽水泵总数（合并后可能 >= 2，不强拆；仅封顶生效数量为 1）。
	var pump_count: int = 0
	## 舱内按确定性顺序（更深楼层 y 更大优先，同层 x 较小优先）排列的所有抽水泵占格起点。
	var pump_cells: Array[Vector2i] = []
	## 当前生效的抽水泵数量（强制上限 1 台）与唯一生效泵格。
	var effective_pump_count: int = 0
	var effective_pump_cell: Vector2i = Vector2i(-1, -1)
	## 梯井下溢目标分舱 id。
	var lower_ids: Array[int] = []
	var min_row: int = 0
	var max_row: int = 0


var _grid: GridModel = null
var _ops: M2DeckOps = null
var _surged_windows: Dictionary = {}
var _config: Dictionary = {}
var voyage_frozen := false
var _compartments: Array[Compartment] = []
## 舱内格 -> 分舱 id。
var _cell_index: Dictionary = {}
## 未修复的破洞漏水格。
var _leak_cells: Dictionary = {}
## 全部电源原点，按 y、x 升序。
var _breaker_cells: Array[Vector2i] = []
## 分舱生效抽水泵与超限冗余抽水泵索引（pump_origin -> true）。
var _effective_pump_cells: Dictionary = {}
var _redundant_pump_cells: Dictionary = {}
var capsize_crisis: Callable
var _interlocks: Array[Vector2i] = []
## 每分舱生效抽水泵效率修饰器栈（严格仅作用于唯一生效泵，不激活同舱超限冗余待机泵）。
var _pump_modifiers: ModifierStack = ModifierStack.new()
## 全局水电数值修饰器栈（如天气卡带注入的跳闸阈值 / 漏水速率修正，跨拓扑重建持久保留）。
var _stat_modifiers: ModifierStack = ModifierStack.new()

var _is_power_tripped: bool = false
var _overload_buffer_timer: float = 0.0
var _last_buffer_second: int = -1
var _breaker_progress: float = 0.0
var _breaker_held_since_advance: bool = false
var _crew_breaker_progress: float = 0.0
var _crew_breaker_held_since_advance: bool = false
var _power_restored_at_dawn: bool = false
## 当前正在被手动舀水的分舱 id 与宽限计时（仅供只读净速率查询，不改任何排水逻辑）。
var _manual_bail_compartment_id: int = -1
var _manual_bail_timer: float = 0.0
## 重新分舱时失去归属的残水（原始水量），下次分舱时并回最大的分舱。
var _pending_raw: float = 0.0
var _phase: int = GameCycle.Phase.DAY
## 露天顶棚暴雨渗漏来源：source_id (StringName) -> inflow_per_sec (float)
var _exposed_roof_inflow_sources: Dictionary = {}
## 上层超阈值沿梯井重力下渗配置。
var _gravity_seepage_enabled: bool = DEFAULT_GRAVITY_SEEPAGE_ENABLED
var _gravity_seepage_threshold_pct: float = DEFAULT_GRAVITY_SEEPAGE_THRESHOLD_PCT
var _gravity_seepage_rate_pct_per_sec: float = DEFAULT_GRAVITY_SEEPAGE_RATE_PCT_PER_SEC
## 已注册家具被动修饰器元数据（block_id -> Array[Dictionary]）与当前生效 source_id 跟踪。
var _furniture_specs: Dictionary = {}
var _furniture_stat_sources: Array[StringName] = []


# 旧占格快照可能没有 traits，按数据卡补查。保留旧视图与建造器的泵 ID 接口。
static var _legacy_traits: Dictionary = _load_device_traits()
static var PUMP_BLOCK_ID: StringName = _first_device_id(PUMP_TRAIT)


static func _load_device_traits() -> Dictionary:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var result: Dictionary = {}
	for id: String in cfg.get("blocks", {}):
		result[StringName(id)] = cfg["blocks"][id].get("traits", [])
	for entry: Dictionary in cfg.get("blocks_extra", []):
		result[StringName(entry["id"])] = entry.get("traits", [])
	return result


static func _first_device_id(device_trait: String) -> StringName:
	for id: StringName in _legacy_traits:
		if _legacy_traits[id].has(device_trait):
			return id
	return &""


static func _has_device_trait(occupant: GridModel.Occupant, device_trait: String) -> bool:
	return occupant.has_trait(device_trait) or _legacy_traits.get(occupant.block_type, []).has(device_trait)


## 绑定网格与甲板算法规，并按 overrides 覆盖默认水电数值。
func setup(grid: GridModel, ops: M2DeckOps, overrides: Dictionary = {}) -> bool:
	if grid == null:
		push_error("FloodSystem: setup 需要有效的 GridModel")
		return false
	_grid = grid
	_ops = ops
	var cfg := ConfigLoader.load_dict("res://data/m2_config.json")
	var extras: Array = cfg.get("blocks_extra", [])
	extras.append_array(BlockCatalog.furniture_data().get("milestone_blocks", []))
	_catalog = BlockCatalog.load_all(BlockCatalog.DEFAULT_PATH, cfg.get("blocks", {}), extras)

	_gravity_seepage_enabled = bool(overrides.get("gravity_seepage_enabled", DEFAULT_GRAVITY_SEEPAGE_ENABLED))
	_gravity_seepage_threshold_pct = clampf(
		float(overrides.get("gravity_seepage_threshold_pct", DEFAULT_GRAVITY_SEEPAGE_THRESHOLD_PCT)),
		0.0,
		100.0
	)
	_gravity_seepage_rate_pct_per_sec = maxf(
		float(overrides.get("gravity_seepage_rate_pct_per_sec", DEFAULT_GRAVITY_SEEPAGE_RATE_PCT_PER_SEC)),
		0.0
	)
	_exposed_roof_inflow_sources.clear()

	_config = FLOOD_CONFIG.duplicate()
	for key: Variant in overrides.keys():
		var key_str: String = str(key)
		if key_str == "gravity_seepage_enabled" \
			or key_str == "gravity_seepage_threshold_pct" \
			or key_str == "gravity_seepage_rate_pct_per_sec":
			continue
		if not _config.has(key):
			push_warning("FloodSystem: 未知配置项 %s，已忽略" % [key])
			continue
		_config[key] = float(overrides[key])

	_connect_bus()
	reload_furniture_specs()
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

func _publish_topology() -> void:
	if _ops != null and _ops.physics != null:
		_ops.physics.rebuild(_grid, _ops, _compartments, _stat_modifiers, _catalog)
	EventBus.compartment_topology_changed.emit(_compartments.size())
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


func _publish_flood() -> void:
	if _ops != null and _ops.physics != null:
		_ops.physics.update_water(_compartments, _stat_modifiers)
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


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
	var previous_timer := _overload_buffer_timer
	_refresh_breaker_cells()
	if previous_timer != _overload_buffer_timer:
		EventBus.overload_buffer_updated.emit(_overload_buffer_timer)
	_publish_topology()


func _build_compartments() -> void:
	_compartments.clear()
	_cell_index.clear()
	_effective_pump_cells.clear()
	_redundant_pump_cells.clear()
	_pump_modifiers.clear()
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
		var pump_cells: Array[Vector2i] = _collect_sorted_pump_cells(compartment)
		compartment.pump_cells = pump_cells
		compartment.pump_count = pump_cells.size()
		compartment.effective_pump_count = mini(pump_cells.size(), 1)
		compartment.effective_pump_cell = pump_cells[0] if not pump_cells.is_empty() else Vector2i(-1, -1)
		if not pump_cells.is_empty():
			_effective_pump_cells[pump_cells[0]] = true
			for pump_idx: int in range(1, pump_cells.size()):
				_redundant_pump_cells[pump_cells[pump_idx]] = true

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

	_refresh_furniture_passive_modifiers()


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


## 收集分舱内全部抽水泵占格起点并按确定性规则排序：
## 网格纵坐标 y 向下增大，故优先最底层/更深楼层（y 更大），同层按 x 较小者优先。
func _collect_sorted_pump_cells(compartment: Compartment) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in compartment.cells:
		for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
			if _has_device_trait(occupant, PUMP_TRAIT):
				if not cells.has(occupant.origin):
					cells.append(occupant.origin)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y > b.y
		return a.x < b.x
	)
	return cells


func _count_pumps(compartment: Compartment) -> int:
	return _collect_sorted_pump_cells(compartment).size()


var _catalog: Dictionary = {}
var _sources: Dictionary = {}
var _loads: Dictionary = {}
var _supply: Dictionary = {}
var _covered: Dictionary = {}
# 以设备原点为键，避免舱号随扩建重排。负值为故障，正值为剩余保护秒数。
const WATER_FAULT := -1.0
const SURGE_FAULT := -2.0
var _circuits: Dictionary = {}
var _target := Vector2i(-1, -1)
var _crew_target := Vector2i(-1, -1)


func bind_catalog(catalog: Dictionary) -> void:
	_catalog = catalog
	rebuild_topology()


func _refresh_breaker_cells() -> void:
	_interlocks.clear()
	_sources.clear()
	_loads.clear()
	_breaker_cells.clear()
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		var card: BlockDefinition = _catalog.get(occ.block_type)
		if card == null:
			continue
		if card.interlock_reset_scope == "ship":
			_interlocks.append(occ.origin)
		if card.is_power_source:
			_sources[occ.origin] = card
			_breaker_cells.append(occ.origin)
		if card.consumes_power:
			_loads[occ.origin] = card
	_breaker_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y if a.y != b.y else a.x < b.x)
	for cell: Vector2i in _circuits.keys():
		if not _sources.has(cell) and not _loads.has(cell):
			_circuits.erase(cell)
	# 合舱时把局部保护或短路迁到该舱唯一生效泵，故障优先。
	for comp: Compartment in _compartments:
		for pump: Vector2i in comp.pump_cells:
			if pump == comp.effective_pump_cell or not _circuits.has(pump):
				continue
			var state := circuit_state(comp.effective_pump_cell)
			_circuits[comp.effective_pump_cell] = WATER_FAULT if minf(state, circuit_state(pump)) < 0 else maxf(state, circuit_state(pump))
			_circuits.erase(pump)
	_distribute()


func get_sources() -> Dictionary:
	return _sources.duplicate()


func get_load_cells() -> Array:
	return _loads.keys()


func circuit_state(cell: Vector2i) -> float:
	return float(_circuits.get(cell, 0.0))


func get_fault_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _circuits:
		if circuit_state(cell) < 0:
			cells.append(cell)
	return cells


func reset_progress_at(cell: Vector2i) -> float:
	return maxf(_breaker_progress if _target == cell else 0.0, _crew_breaker_progress if _crew_target == cell else 0.0)


func power_status(cell: Vector2i) -> String:
	if _redundant_pump_cells.has(cell):
		return ""
	if circuit_state(cell) < 0:
		return "跳闸" if _sources.has(cell) else "短路"
	if _loads.has(cell) and not _supply.has(cell):
		return "超载" if _covered.has(cell) else "无电"
	return ""


func has_running_source() -> bool:
	for cell: Vector2i in _sources:
		if circuit_state(cell) >= 0:
			return true
	return false


func power_bounds(cell: Vector2i, card: BlockDefinition) -> Rect2i:
	var index := _deck_index_at_row(cell.y)
	if index < 0:
		return Rect2i()
	var decks := _ops.get_decks()
	var top: int = decks[mini(index + card.power_range_y, decks.size() - 1)].window_row
	var bottom: int = decks[maxi(index - card.power_range_y, 0)].floor_row
	return Rect2i(cell.x - card.power_range_x, top, 2 * card.power_range_x + 1, bottom - top + 1).intersection(_grid.get_full_bounds())


func drain_all() -> void:
	_pending_raw = 0.0
	for compartment: Compartment in _compartments:
		compartment.level = 0.0
	_publish_flood()


func _distribute() -> void:
	_supply.clear()
	_covered.clear()
	_is_power_tripped = not get_fault_cells().is_empty()
	if not is_reset_target(_target):
		release_breaker_reset()
	if not is_reset_target(_crew_target):
		release_crew_breaker_reset()
	_overload_buffer_timer = 0.0
	for timer: float in _circuits.values():
		_overload_buffer_timer = maxf(timer, _overload_buffer_timer)
	for p: Vector2i in _breaker_cells:
		if circuit_state(p) < 0:
			continue
		var card: BlockDefinition = _sources[p]
		var floor_id := _deck_index_at_row(p.y)
		var bounds := power_bounds(p, card)
		var candidates: Array[Vector2i] = []
		for b: Vector2i in _loads:
			if _supply.has(b) or circuit_state(b) < 0 or _redundant_pump_cells.has(b):
				continue
			if bounds.has_point(b) and _deck_index_at_row(b.y) >= 0:
				candidates.append(b)
				_covered[b] = true
		candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := absi(_deck_index_at_row(a.y) - floor_id)
			var db := absi(_deck_index_at_row(b.y) - floor_id)
			if da != db:
				return da < db
			if absi(a.x - p.x) != absi(b.x - p.x):
				return absi(a.x - p.x) < absi(b.x - p.x)
			return a.y < b.y if a.y != b.y else a.x < b.x)
		var remaining := card.power_capacity
		for cell in candidates:
			var load_card: BlockDefinition = _loads[cell]
			if load_card.power_draw <= remaining:
				_supply[cell] = p
				remaining -= load_card.power_draw


func get_surge_candidates() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for p: Vector2i in _breaker_cells:
		if circuit_state(p) == 0:
			cells.append(p)
	return cells


func trip_source(cell: Vector2i) -> bool:
	if _phase == GameCycle.Phase.SUMMARY or not get_surge_candidates().has(cell):
		return false
	_circuits[cell] = SURGE_FAULT
	_distribute()
	EventBus.breaker_tripped.emit()
	EventBus.flood_updated.emit(get_max_level(), true)
	return true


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
	return maxf(_breaker_progress, _crew_breaker_progress)


func was_power_restored_at_dawn() -> bool:
	return _power_restored_at_dawn


func active_interlocks() -> Array[Vector2i]:
	var panels: Array[Vector2i] = []
	for panel in _interlocks:
		if circuit_state(panel) >= 0:
			panels.append(panel)
	return panels


func is_reset_target(cell: Vector2i) -> bool:
	return _is_power_tripped and (circuit_state(cell) < 0 or _interlocks.has(cell))


func get_breaker_cells() -> Array[Vector2i]:
	if _is_power_tripped:
		var targets := get_fault_cells()
		targets.append_array(active_interlocks())
		return targets
	var cells: Array[Vector2i] = _breaker_cells.duplicate()
	if _overload_buffer_timer > 0:
		for p: Vector2i in _circuits:
			if circuit_state(p) == _overload_buffer_timer:
				cells.erase(p)
				cells.push_front(p)
				break
	return cells


## 查询目标格所在水密分舱当前已安装的抽水泵数量（实时扫描网格占格）。
func get_compartment_pump_count_at(cell: Vector2i) -> int:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null or _grid == null:
		return 0
	return _count_pumps(compartment)


## 目标格所在水密分舱是否已安装抽水泵（单分舱限装 1 台校验用）。
func has_pump_in_compartment_at(cell: Vector2i) -> bool:
	return get_compartment_pump_count_at(cell) >= 1


## 只读查询：某分舱当前实际生效的抽水泵数量（强制封顶 0 或 1）。
func get_compartment_effective_pump_count(compartment_id: int) -> int:
	var compartment: Compartment = get_compartment_by_id(compartment_id)
	if compartment == null:
		return 0
	return compartment.effective_pump_count


## 只读查询：某分舱当前唯一生效的抽水泵格；无泵返回 Vector2i(-1, -1)。
func get_compartment_effective_pump_cell(compartment_id: int) -> Vector2i:
	var compartment: Compartment = get_compartment_by_id(compartment_id)
	if compartment == null:
		return Vector2i(-1, -1)
	return compartment.effective_pump_cell


## 只读查询：指定抽水泵格是否为其所在分舱当前生效的那 1 台泵。
func is_pump_cell_effective(cell: Vector2i) -> bool:
	return _effective_pump_cells.has(cell)


## 只读查询：指定抽水泵格是否因同分舱超出 1 台上限而处于冗余待机态。
func is_pump_cell_redundant(cell: Vector2i) -> bool:
	return _redundant_pump_cells.has(cell)


## 生成指定分舱的生效泵效率修饰属性键。
static func pump_efficiency_stat_key(compartment_id: int) -> StringName:
	return StringName("comp_pump_eff_%d" % compartment_id)


## 生成指定分舱的跳闸阈值修饰属性键。
static func power_trip_threshold_stat_key(compartment_id: int) -> StringName:
	return StringName("comp_trip_threshold_%d" % compartment_id)


## 生成指定分舱的破洞进水速率修饰属性键。
static func leak_inflow_rate_stat_key(compartment_id: int) -> StringName:
	return StringName("comp_leak_inflow_%d" % compartment_id)


## 只读查询：获取抽水泵效率修饰器栈（单测与调试用）。
func get_pump_modifier_stack() -> ModifierStack:
	return _pump_modifiers


## 只读查询：获取水电全局数值修饰器栈（单测与调试用）。
func get_stat_modifier_stack() -> ModifierStack:
	return _stat_modifiers


## 注册或刷新水电全局数值修饰器（通过 ModifierStack 管线，绝不修改 FLOOD_CONFIG）。
func set_stat_modifier(
	source_id: StringName,
	stat_key: StringName,
	op: int,
	value: float,
	duration_sec: float = -1.0,
	priority: int = 0
) -> bool:
	var changed: bool = _stat_modifiers.set_modifier(source_id, stat_key, op, value, duration_sec, priority)
	if changed and _grid != null:
		_publish_flood()
	return changed


## 移除指定 (source_id, stat_key) 的水电数值修饰器。
func remove_stat_modifier(source_id: StringName, stat_key: StringName) -> bool:
	var removed: bool = _stat_modifiers.remove_modifier(source_id, stat_key)
	if removed and _grid != null:
		_publish_flood()
	return removed


## 移除指定 source_id 注册的全部水电数值修饰器。
func remove_stat_modifiers_by_source(source_id: StringName) -> int:
	var removed: int = _stat_modifiers.remove_source(source_id)
	if removed > 0 and _grid != null:
		_publish_flood()
	return removed


## 有效跳闸水位阈值（%）：基值来自 FLOOD_CONFIG/config，经 ModifierStack 计算并夹紧在 [20.0, 95.0]。
func get_effective_power_trip_threshold_pct() -> float:
	var base: float = get_value("breaker_trip_threshold")
	return clampf(
		_stat_modifiers.evaluate(base, STAT_POWER_TRIP_THRESHOLD_PCT),
		MIN_POWER_TRIP_THRESHOLD_PCT,
		MAX_POWER_TRIP_THRESHOLD_PCT
	)


## 指定分舱的有效跳闸水位阈值（%）：在全船有效阈值之上叠加分舱级修饰器并夹紧。
func get_compartment_effective_power_trip_threshold_pct(compartment_id: int) -> float:
	var ship_eff: float = get_effective_power_trip_threshold_pct()
	if compartment_id < 0:
		return ship_eff
	return clampf(
		_stat_modifiers.evaluate(ship_eff, power_trip_threshold_stat_key(compartment_id)),
		MIN_POWER_TRIP_THRESHOLD_PCT,
		MAX_POWER_TRIP_THRESHOLD_PCT
	)


func _any_compartment_over_trip_threshold() -> bool:
	if _compartments.is_empty():
		return get_max_level() >= get_effective_power_trip_threshold_pct()
	for compartment: Compartment in _compartments:
		if compartment.level >= get_compartment_effective_power_trip_threshold_pct(compartment.id):
			return true
	return false


## 从 blocks_data.json 加载全量家具被动修饰器配置（纯数据驱动，零具体 ID 硬编码）。
func reload_furniture_specs(path: String = ConfigLoader.BLOCKS_DATA_PATH) -> void:
	_furniture_specs.clear()
	var data: Dictionary = BlockCatalog.furniture_data(path)
	for list_key: String in ["blocks", "milestone_blocks"]:
		var raw_blocks: Variant = data.get(list_key, [])
		if raw_blocks is Array:
			for entry_var: Variant in raw_blocks as Array:
				if entry_var is Dictionary:
					register_furniture_spec(entry_var as Dictionary)


## 注册单张家具卡的被动修饰器元数据（供默认配置与动态虚构卡测试共用）。
func register_furniture_spec(entry: Dictionary) -> void:
	var id_str: String = str(entry.get("id", "")).strip_edges()
	if id_str == "":
		return
	var raw_mods: Variant = entry.get("passive_modifiers", [])
	if not (raw_mods is Array) or (raw_mods as Array).is_empty():
		return
	var mods: Array[Dictionary] = []
	for mod_var: Variant in raw_mods as Array:
		if mod_var is Dictionary:
			mods.append((mod_var as Dictionary).duplicate(true))
	if not mods.is_empty():
		_furniture_specs[StringName(id_str)] = mods


func has_compartment_effect(card: BlockDefinition) -> bool:
	if card.owner_crew_id != &"" and owner_present.is_valid() and not owner_present.call(card.owner_crew_id):
		return false
	for modifier: Dictionary in _furniture_specs.get(card.id, []):
		if str(modifier.get("scope", "ship")).to_lower() == "compartment":
			return true
	return false


func unregister_furniture_spec(block_id: StringName) -> void:
	_furniture_specs.erase(block_id)


func _clear_furniture_passive_modifiers() -> void:
	for src_id: StringName in _furniture_stat_sources:
		_stat_modifiers.remove_source(src_id)
		_pump_modifiers.remove_source(src_id)
	_furniture_stat_sources.clear()


var owner_present: Callable


func refresh_owner_passives() -> void:
	_refresh_furniture_passive_modifiers()


func local_stat(cell: Vector2i, stat: String, base: float) -> float:
	var value := _stat_modifiers.evaluate(base, StringName(stat))
	var room := get_compartment_at(cell)
	if room == null and _grid != null and _grid.get_cell_type(cell) == GridModel.CellType.WINDOW:
		room = _resolve_window_compartment(cell)
	if room == null:
		return value
	return _stat_modifiers.evaluate(value, StringName("%s:%d" % [stat, room.id]))


func _refresh_furniture_passive_modifiers() -> void:
	_clear_furniture_passive_modifiers()
	if _grid == null or _furniture_specs.is_empty():
		return
	var seen_occupants: Dictionary = {}
	var full: Rect2i = _grid.get_full_bounds()
	for y: int in range(full.position.y, full.position.y + full.size.y):
		for x: int in range(full.size.x):
			var cell: Vector2i = Vector2i(full.position.x + x, y)
			for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
				if seen_occupants.has(occupant.id):
					continue
				seen_occupants[occupant.id] = true
				if not _furniture_specs.has(occupant.block_type):
					continue
				var def: BlockDefinition = _catalog.get(occupant.block_type)
				if def != null and def.owner_crew_id != &"" and owner_present.is_valid() and not owner_present.call(def.owner_crew_id):
					continue
				var comp: Compartment = get_compartment_at(occupant.origin)
				var mods: Array = _furniture_specs[occupant.block_type] as Array
				for mod_idx: int in range(mods.size()):
					var mod: Dictionary = mods[mod_idx] as Dictionary
					var target := str(mod.get("target", "flood")).to_lower()
					var key := target + "." + str(mod.get("stat_key", ""))
					if target != "flood" and key not in ["crew.move_speed", "hazard.repair_seconds"]:
						continue
					var scope: String = str(mod.get("scope", "ship")).to_lower()
					var stat_key_str: String = str(mod.get("stat_key", "")).strip_edges()
					if stat_key_str == "":
						continue
					var op_str: String = str(mod.get("op", "ADD")).to_upper()
					var value: float = float(mod.get("value", 0.0))
					var src_id: StringName = StringName("furniture:%d:%s:%d" % [occupant.id, str(occupant.block_type), mod_idx])
					if not _furniture_stat_sources.has(src_id):
						_furniture_stat_sources.append(src_id)
					if stat_key_str == "pump_efficiency":
						if scope == "compartment":
							if comp != null:
								_pump_modifiers.set_modifier(src_id, pump_efficiency_stat_key(comp.id), ModifierStack.Op.MULT, value, -1.0)
						else:
							for ship_comp: Compartment in _compartments:
								_pump_modifiers.set_modifier(src_id, pump_efficiency_stat_key(ship_comp.id), ModifierStack.Op.MULT, value, -1.0)
					else:
						var op: int = ModifierStack.Op.MULT if op_str == "MULT" else (ModifierStack.Op.OVERRIDE if op_str == "OVERRIDE" else ModifierStack.Op.ADD)
						if target != "flood":
							if scope == "compartment":
								if comp == null:
									continue
								key += ":%d" % comp.id
							_stat_modifiers.set_modifier(src_id, StringName(key), op, value, -1.0)
						elif scope == "compartment" and stat_key_str == String(STAT_POWER_TRIP_THRESHOLD_PCT):
							if comp != null:
								_stat_modifiers.set_modifier(src_id, power_trip_threshold_stat_key(comp.id), op, value, -1.0)
						elif scope == "compartment" and stat_key_str == String(STAT_LEAK_INFLOW_RATE):
							if comp != null:
								_stat_modifiers.set_modifier(src_id, leak_inflow_rate_stat_key(comp.id), op, value, -1.0)
						else:
							_stat_modifiers.set_modifier(src_id, StringName(stat_key_str), op, value, -1.0)


## 有效破洞漏水进水速率（%/s 原始水量）：基值来自 FLOOD_CONFIG/config，经 ModifierStack 计算并夹紧 >= 0.5。
func get_effective_leak_inflow_rate() -> float:
	var base: float = get_value("hole_leak_rate")
	return maxf(_stat_modifiers.evaluate(base, STAT_LEAK_INFLOW_RATE), MIN_LEAK_INFLOW_RATE)


## 分舱有效破洞漏水进水速率（%/s 原始水量）：先求全船值再叠加分舱级修饰器，夹紧 >= 0.5。
func get_compartment_effective_leak_inflow_rate(compartment_id: int) -> float:
	var ship_eff: float = get_effective_leak_inflow_rate()
	if compartment_id < 0:
		return ship_eff
	return maxf(
		_stat_modifiers.evaluate(ship_eff, leak_inflow_rate_stat_key(compartment_id)),
		MIN_LEAK_INFLOW_RATE
	)


## 注册或刷新分舱级通用属性修饰器（供同伴 compartment_stat_aura 等芯片复用）。
func set_compartment_stat_modifier(
	compartment_id: int,
	source_id: StringName,
	stat_key: StringName,
	op: int,
	value: float,
	duration_sec: float = -1.0
) -> bool:
	if compartment_id < 0 or source_id == &"" or stat_key == &"":
		return false
	var changed: bool = false
	if stat_key == &"pump_efficiency":
		changed = _pump_modifiers.set_modifier(source_id, pump_efficiency_stat_key(compartment_id), op, value, duration_sec)
	elif stat_key == STAT_POWER_TRIP_THRESHOLD_PCT:
		changed = _stat_modifiers.set_modifier(source_id, power_trip_threshold_stat_key(compartment_id), op, value, duration_sec)
	elif stat_key == STAT_LEAK_INFLOW_RATE:
		changed = _stat_modifiers.set_modifier(source_id, leak_inflow_rate_stat_key(compartment_id), op, value, duration_sec)
	if changed and _grid != null:
		_publish_flood()
	return changed


## 移除指定 source_id 在所有分舱属性与泵修饰器上的条目。
func remove_compartment_stat_modifiers_by_source(source_id: StringName) -> int:
	if source_id == &"":
		return 0
	var removed: int = _stat_modifiers.remove_source(source_id) + _pump_modifiers.remove_source(source_id)
	if removed > 0 and _grid != null:
		_publish_flood()
	return removed


## 只读查询：指定分舱当前是否处于正常供电状态。
func is_compartment_powered(compartment_id: int) -> bool:
	var comp := get_compartment_by_id(compartment_id)
	if comp == null:
		return false
	if comp.effective_pump_count > 0:
		return _supply.has(comp.effective_pump_cell)
	for p: Vector2i in _breaker_cells:
		if get_compartment_at(p) == comp and circuit_state(p) >= 0:
			return true
	return false


## 只读查询：当前是否处于 15s 过载保护缓冲期内。
func is_in_overload_buffer() -> bool:
	return _overload_buffer_timer > 0.0


## 只读查询：指定分舱是否因电磁脉冲跳闸。
func is_compartment_surge_tripped(compartment_id: int) -> bool:
	for p: Vector2i in _breaker_cells:
		if circuit_state(p) == SURGE_FAULT and get_compartment_at(p) == get_compartment_by_id(compartment_id):
			return true
	return false


## 通用几何查询：分舱内是否至少存在 1 格甲板上方没有相邻室内甲板遮挡（露天顶棚）。
func is_compartment_roof_exposed(compartment_id: int) -> bool:
	if _grid == null:
		return false
	var compartment: Compartment = get_compartment_by_id(compartment_id)
	if compartment == null or compartment.column_spans.is_empty():
		return false
	for col_var: Variant in compartment.column_spans.keys():
		var col_x: int = int(col_var)
		var span: Vector2i = compartment.column_spans[col_var] as Vector2i
		if not _is_column_covered_above(col_x, span.x):
			return true
	return false


func _is_column_covered_above(col_x: int, top_row: int) -> bool:
	var upper_floor_row: int = top_row - 2
	var upper_window_row: int = top_row - 3
	if _ops != null:
		var decks: Array[M2DeckOps.DeckInfo] = _ops.get_decks()
		var matched_idx: int = -1
		for i: int in range(decks.size()):
			if decks[i].window_row == top_row or decks[i].slab_row == top_row:
				matched_idx = i
				break
		if matched_idx >= 0:
			if matched_idx + 1 >= decks.size():
				return false
			upper_floor_row = decks[matched_idx + 1].floor_row
			upper_window_row = decks[matched_idx + 1].window_row
	return _is_upper_cover_cell(Vector2i(col_x, upper_floor_row)) \
		and _is_upper_cover_cell(Vector2i(col_x, upper_window_row))


func _is_upper_cover_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	var ct: int = _grid.get_cell_type(cell)
	return ct == GridModel.CellType.FLOOR \
		or ct == GridModel.CellType.PARTITION \
		or ct == GridModel.CellType.LADDER \
		or ct == GridModel.CellType.ATRIUM_OPEN


## 注册/刷新露天顶棚暴雨渗漏来源。
func set_exposed_roof_inflow(source_id: StringName, inflow_per_sec: float) -> void:
	if source_id == &"":
		return
	if inflow_per_sec <= 0.0:
		remove_exposed_roof_inflow_by_source(source_id)
		return
	_exposed_roof_inflow_sources[source_id] = inflow_per_sec
	if _grid != null:
		_publish_flood()


## 按来源移除露天顶棚暴雨渗漏。
func remove_exposed_roof_inflow_by_source(source_id: StringName) -> bool:
	if source_id == &"" or not _exposed_roof_inflow_sources.has(source_id):
		return false
	_exposed_roof_inflow_sources.erase(source_id)
	if _grid != null:
		_publish_flood()
	return true


## 清空全部露天顶棚暴雨渗漏来源。
func clear_exposed_roof_inflows() -> void:
	if _exposed_roof_inflow_sources.is_empty():
		return
	_exposed_roof_inflow_sources.clear()
	if _grid != null:
		_publish_flood()


## 只读查询：指定分舱当前生效的露天顶棚暴雨进水速率（原始水量/秒）。
func get_exposed_roof_inflow_rate(compartment_id: int) -> float:
	if _phase != GameCycle.Phase.NIGHT or _exposed_roof_inflow_sources.is_empty():
		return 0.0
	if not is_compartment_roof_exposed(compartment_id):
		return 0.0
	var total: float = 0.0
	for val: Variant in _exposed_roof_inflow_sources.values():
		total += maxf(float(val), 0.0)
	return total


func is_gravity_seepage_enabled() -> bool:
	return _gravity_seepage_enabled


func get_gravity_seepage_threshold_pct() -> float:
	return _gravity_seepage_threshold_pct


func get_gravity_seepage_rate_pct_per_sec() -> float:
	return _gravity_seepage_rate_pct_per_sec


## 局部电磁脉冲跳闸接口：在指定有电分舱触发跳闸，严格尊重合闸后 15s 过载保护缓冲期。
func trigger_surge_trip(compartment_id: int) -> bool:
	if _grid == null or _phase == GameCycle.Phase.SUMMARY:
		return false
	for p: Vector2i in get_surge_candidates():
		if get_compartment_at(p) == get_compartment_by_id(compartment_id):
			return trip_source(p)
	return false


## 严格仅作用于该舱唯一生效泵（is_pump_cell_effective == true），绝不激活同舱超限待机泵。
func set_compartment_pump_modifier(
	compartment_id: int,
	source_id: StringName,
	bonus: float,
	duration_sec: float = -1.0
) -> void:
	if compartment_id < 0 or source_id == &"":
		return
	var stat_key: StringName = pump_efficiency_stat_key(compartment_id)
	var changed: bool = false
	if is_zero_approx(bonus):
		changed = _pump_modifiers.remove_modifier(source_id, stat_key)
	else:
		changed = _pump_modifiers.set_modifier(source_id, stat_key, ModifierStack.Op.MULT, bonus, duration_sec)
	if changed and _grid != null:
		_publish_flood()


## 便捷单源钩子：设置或清除某分舱生效抽水泵效率加成。
func set_compartment_pump_efficiency_bonus(
	compartment_id: int,
	bonus: float,
	source_id: StringName = &"external_pump_bonus"
) -> void:
	set_compartment_pump_modifier(compartment_id, source_id, bonus, -1.0)


## 移除指定分舱上来自某个 source_id 的抽水泵效率修饰。
func remove_compartment_pump_modifier(compartment_id: int, source_id: StringName) -> void:
	if compartment_id < 0 or source_id == &"":
		return
	if _pump_modifiers.remove_modifier(source_id, pump_efficiency_stat_key(compartment_id)) and _grid != null:
		_publish_flood()


## 移除某个 source_id 在所有分舱注册的全部抽水泵效率修饰。
func remove_pump_modifiers_by_source(source_id: StringName) -> void:
	if source_id == &"":
		return
	if _pump_modifiers.remove_source(source_id) > 0 and _grid != null:
		_publish_flood()


## 只读查询：指定分舱当前生效泵的效率倍率（基础 1.0，经 ModifierStack 确定性重算）。
func get_compartment_pump_efficiency_multiplier(compartment_id: int) -> float:
	if compartment_id < 0:
		return 1.0
	var base := _stat_modifiers.evaluate(1.0, &"pump_efficiency")
	return maxf(_pump_modifiers.evaluate(base, pump_efficiency_stat_key(compartment_id)), 0.0)


## 只读查询：指定分舱当前生效泵的实际原始排水速率（未除以 capacity_factor）。
## 停电、无生效泵、或唯一候选泵不满足 is_pump_cell_effective() 时严格返回 0.0，绝不激活超限待机泵。
func get_compartment_effective_pump_drain_rate(compartment_id: int) -> float:
	if not is_compartment_powered(compartment_id):
		return 0.0
	var compartment: Compartment = get_compartment_by_id(compartment_id)
	if compartment == null or compartment.effective_pump_count <= 0:
		return 0.0
	if compartment.effective_pump_cell.x < 0 or not is_pump_cell_effective(compartment.effective_pump_cell):
		return 0.0
	var eff_mult: float = get_compartment_pump_efficiency_multiplier(compartment_id)
	var pump: BlockDefinition = _loads.get(compartment.effective_pump_cell)
	var rate := pump.pump_rate_mult if pump != null else 1.0
	return get_value("pump_drain_rate") * rate * float(compartment.effective_pump_count) * eff_mult


func get_leak_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for key: Variant in _leak_cells.keys():
		cells.append(key as Vector2i)
	return cells


## 主角是否够得着塞钱箱（同格或相邻格）。
func is_at_breaker(cell: Vector2i) -> bool:
	for breaker: Vector2i in get_breaker_cells():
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
	for breaker: Vector2i in get_breaker_cells():
		var breaker_center: Vector2 = Vector2(
			(float(breaker.x) + 0.5) * cell_size,
			(float(breaker.y) + 0.5) * cell_size
		)
		if absf(body_center.x - breaker_center.x) <= max_dist and absf(body_center.y - breaker_center.y) <= max_dist:
			return true
	return false


## 只读查询：故障期间返回离主角最近且可达的故障设备格；未跳闸或够不着返回 Vector2i(-1, -1)。
func get_reachable_breaker_cell(cell: Vector2i, body_center: Vector2) -> Vector2i:
	if not _is_power_tripped or _grid == null:
		return Vector2i(-1, -1)
	var cell_size: float = float(_grid.cell_size)
	var max_dist: float = cell_size * 1.5 + 0.5
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_dx: float = INF
	var best_dist2: float = INF
	for breaker: Vector2i in get_breaker_cells():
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
		if _has_device_trait(occupant, WALKWAY_TRAIT):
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

	var compartment: Compartment = _resolve_window_compartment(window_cell)
	if compartment == null and _ops != null:
		rebuild_topology()
		compartment = _resolve_window_compartment(window_cell)
	if compartment == null:
		return false
	_add_inflow(compartment, _stat_modifiers.evaluate(get_value("window_surge_amount"), ShipPhysics.wave_key(compartment.id)))
	_publish_flood()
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
				if _has_device_trait(occupant, BUFFER_TRAIT):
					return cell
	return Vector2i(-1, -1)


## 消耗防撞箱耐久：抵消一次破窗灌水后耐久耗尽，箱子被移除并广播给视觉层。
func _consume_buffer_crate(cell: Vector2i) -> void:
	for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
		if _has_device_trait(occupant, BUFFER_TRAIT):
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


## 解析任意楼层舷窗破损后对应的同层室内水密分舱（兼容邻接梯井/隔墙/刚扩建尚未刷新的上层甲板）。
func _resolve_window_compartment(window_cell: Vector2i) -> Compartment:
	if _cell_index.has(window_cell):
		return get_compartment_at(window_cell)
	var direct: Vector2i = _adjacent_cabin_cell(window_cell)
	if direct.x >= 0:
		return get_compartment_at(direct)
	if _grid == null:
		return null
	for dir_x: int in [-1, 1]:
		var x: int = window_cell.x + dir_x
		while x >= 0 and x < _grid.width:
			var probe: Vector2i = Vector2i(x, window_cell.y)
			if _cell_index.has(probe):
				return get_compartment_at(probe)
			var below: Vector2i = Vector2i(x, window_cell.y + 1)
			if _cell_index.has(below):
				return get_compartment_at(below)
			if not _is_window_contiguous_hull_cell(probe):
				break
			x += dir_x
	return null


func _is_window_contiguous_hull_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	var ct: int = _grid.get_cell_type(cell)
	return ct == GridModel.CellType.FLOOR \
		or ct == GridModel.CellType.PARTITION \
		or ct == GridModel.CellType.LADDER \
		or ct == GridModel.CellType.DECK_SLAB \
		or ct == GridModel.CellType.HULL_WALL \
		or ct == GridModel.CellType.ATRIUM_OPEN \
		or ct == GridModel.CellType.WINDOW


## 只限制外部进水稀释。排水、存量守恒及舱间转移仍使用真实容量。
func _inflow_factor(compartment: Compartment) -> float:
	var limit: float = maxf(get_value("max_effective_dilution_cols"), 1.0)
	return clampf(minf(compartment.total_columns, limit) / CAPACITY_BASE_COLUMNS, CAPACITY_MIN, CAPACITY_MAX)


func _scaled_inflow(compartment: Compartment, raw: float) -> float:
	return raw * compartment.capacity_factor / _inflow_factor(compartment)


func _add_inflow(compartment: Compartment, raw: float) -> void:
	_add_raw(compartment, _scaled_inflow(compartment, raw))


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
	_publish_flood()
	return true


## 停止手动舀水时清除当前手动舀水分舱标记（供净变化速率查询）。
func clear_manual_bail() -> void:
	var was_bailing: bool = _manual_bail_compartment_id != -1
	_manual_bail_compartment_id = -1
	_manual_bail_timer = 0.0
	if was_bailing and _grid != null:
		_publish_flood()


## 通用船员协同舀水：按 manual_bail_rate * rate_mult * delta / capacity_factor 排水，
## 不干扰主角原有 manual_bail 交互状态。返回是否真的舀到了水（分舱水位 > 0）。
func crew_bail(cell: Vector2i, delta: float, rate_mult: float = 1.0) -> bool:
	if delta <= 0.0 or rate_mult <= 0.0:
		return false
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null or compartment.level <= 0.0:
		return false
	var raw: float = get_value("manual_bail_rate") * rate_mult * delta
	compartment.level = maxf(compartment.level - raw / compartment.capacity_factor, 0.0)
	_publish_flood()
	return true


## 只读查询：计算某个分舱当前的净水位变化速率（%/秒，正 = 净上涨，负 = 净下降）。
func get_compartment_net_rate(compartment_id: int) -> float:
	var compartment: Compartment = get_compartment_by_id(compartment_id)
	if compartment == null:
		return 0.0
	var inflows: Dictionary = _compute_compartment_inflow_raw_rates()
	var raw_in: float = float(inflows.get(compartment.id, 0.0))
	var raw_out: float = get_compartment_effective_pump_drain_rate(compartment.id)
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
	for key: Variant in _leak_cells.keys():
		var compartment: Compartment = get_compartment_at(key as Vector2i)
		if compartment == null:
			continue
		var leak_rate: float = get_compartment_effective_leak_inflow_rate(compartment.id)
		raw_inflows[compartment.id] = float(raw_inflows.get(compartment.id, 0.0)) + _scaled_inflow(compartment, leak_rate)
	if not _exposed_roof_inflow_sources.is_empty():
		for compartment: Compartment in _compartments:
			var roof_rate: float = get_exposed_roof_inflow_rate(compartment.id)
			if roof_rate > 0.0:
				raw_inflows[compartment.id] = float(raw_inflows.get(compartment.id, 0.0)) + _scaled_inflow(compartment, roof_rate)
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
	return _advance_breaker_reset(get_reachable_breaker_cell(cell, get_cell_center(cell)), delta)


## 带贴近像素容差的塞钱箱合闸：涉水缓步接近边界时同样顺滑响应。
func hold_breaker_reset_near(cell: Vector2i, body_center: Vector2, delta: float, duration: float = 0.0) -> bool:
	return _advance_breaker_reset(get_reachable_breaker_cell(cell, body_center), delta, duration)


func _advance_breaker_reset(target: Vector2i, delta: float, duration: float = 0.0) -> bool:
	if not _is_power_tripped or _phase == GameCycle.Phase.SUMMARY:
		_breaker_progress = 0.0
		_breaker_held_since_advance = false
		return false
	if target != _target:
		_target = target
		_breaker_progress = 0.0
	if target.x < 0:
		_breaker_progress = 0.0
		_breaker_held_since_advance = false
		return false
	_breaker_held_since_advance = true
	if delta <= 0.0:
		return true

	var hold_sec: float = maxf(duration if duration > 0.0 else get_value("breaker_reset_hold_sec"), 0.01)
	_breaker_progress = clampf(_breaker_progress + delta / hold_sec, 0.0, 1.0)
	if _breaker_progress >= 1.0 - 0.0001:
		_reset_breaker(_target)
	return true


## 松开 E：合闸进度清零。
func release_breaker_reset() -> void:
	_breaker_progress = 0.0
	_breaker_held_since_advance = false


## 通用船员协同合闸：按角色卡 breaker_reset_sec 推进独立合闸进度，避免与主角未按 E 冲突。
func advance_crew_breaker_reset(cell: Vector2i, delta: float, reset_duration_sec: float) -> bool:
	if not _is_power_tripped or _phase == GameCycle.Phase.SUMMARY:
		_crew_breaker_progress = 0.0
		_crew_breaker_held_since_advance = false
		return false
	var target := get_reachable_breaker_cell(cell, get_cell_center(cell))
	if target != _crew_target:
		_crew_target = target
		_crew_breaker_progress = 0.0
	if target.x < 0:
		return false
	_crew_breaker_held_since_advance = true
	if delta <= 0.0:
		return true
	var hold_sec: float = maxf(reset_duration_sec, 0.01)
	_crew_breaker_progress = clampf(_crew_breaker_progress + delta / hold_sec, 0.0, 1.0)
	if _crew_breaker_progress >= 1.0 - 0.0001:
		_reset_breaker(_crew_target)
	return true


## 通用船员中断合闸时清零独立合闸进度。
func release_crew_breaker_reset() -> void:
	_crew_breaker_progress = 0.0
	_crew_breaker_held_since_advance = false


func get_crew_breaker_reset_progress() -> float:
	return _crew_breaker_progress


func _reset_breaker(cell: Vector2i) -> void:
	if _target == cell:
		release_breaker_reset()
	if _crew_target == cell:
		release_crew_breaker_reset()
	# 联锁仅由盘或故障电源发起。只给本次复位的设备加保护，整批只广播一次。
	var panels := active_interlocks()
	var linked := not panels.is_empty() and (panels.has(cell) or _sources.has(cell))
	var protection := maxf(get_value("overload_buffer_sec"), 0.0)
	for fault in get_fault_cells():
		if linked or fault == cell:
			_circuits[fault] = protection
	_distribute()
	EventBus.breaker_reset.emit()
	EventBus.overload_buffer_updated.emit(_overload_buffer_timer)
	_publish_flood()


func _check_breaker_trip() -> bool:
	var changed := false
	for p: Vector2i in get_surge_candidates():
		var comp := get_compartment_at(p)
		var source: BlockDefinition = _sources[p]
		if comp != null and comp.level >= get_compartment_effective_power_trip_threshold_pct(comp.id) + source.power_trip_threshold_bonus_pct:
			_circuits[p] = WATER_FAULT
			changed = true
	if changed:
		_distribute()
	# 短路释放配额后，继续核查刚接通的下一台泵。
	while true:
		var local := false
		for b: Vector2i in _supply:
			var comp := get_compartment_at(b)
			if comp != null and comp.effective_pump_cell == b and circuit_state(b) == 0 and comp.level >= get_compartment_effective_power_trip_threshold_pct(comp.id):
				_circuits[b] = WATER_FAULT
				local = true
		if not local:
			break
		changed = true
		_distribute()
	if changed:
		EventBus.breaker_tripped.emit()
	return changed


# —— 逐帧推进 ——

## advance(delta) 的语义别名。
func step(delta: float) -> void:
	advance(delta)


## 推进破洞漏水、抽水泵排水、过载缓冲倒计时与跳闸判定。
func advance(delta: float) -> void:
	if voyage_frozen or _grid == null or delta <= 0.0:
		return
	var changed: bool = _pump_modifiers.tick(delta) > 0 or _stat_modifiers.tick(delta) > 0

	if _phase == GameCycle.Phase.NIGHT:
		for key: Variant in _leak_cells.keys():
			var compartment: Compartment = get_compartment_at(key as Vector2i)
			if compartment == null:
				continue
			var leak_rate: float = get_compartment_effective_leak_inflow_rate(compartment.id)
			_add_inflow(compartment, leak_rate * delta)
			changed = true
		if not _exposed_roof_inflow_sources.is_empty():
			for compartment: Compartment in _compartments:
				var roof_rate: float = get_exposed_roof_inflow_rate(compartment.id)
				if roof_rate > 0.0:
					_add_inflow(compartment, roof_rate * delta)
					changed = true

	if _check_breaker_trip():
		changed = true
	for compartment: Compartment in _compartments:
		if compartment.effective_pump_count <= 0 or compartment.level <= 0.0:
			continue
		var drain_rate: float = get_compartment_effective_pump_drain_rate(compartment.id)
		if drain_rate <= 0.0:
			continue
		var raw: float = drain_rate * delta
		compartment.level = maxf(compartment.level - raw / compartment.capacity_factor, 0.0)
		changed = true

	if _phase == GameCycle.Phase.NIGHT and _apply_gravity_seepage(delta):
		changed = true

	if _manual_bail_timer > 0.0:
		_manual_bail_timer = maxf(_manual_bail_timer - delta, 0.0)
		if _manual_bail_timer <= 0.0:
			_manual_bail_compartment_id = -1

	if _overload_buffer_timer > 0.0:
		_overload_buffer_timer = 0.0
		for cell: Vector2i in _circuits:
			if circuit_state(cell) > 0:
				_circuits[cell] = maxf(circuit_state(cell) - delta, 0.0)
				_overload_buffer_timer = maxf(_overload_buffer_timer, circuit_state(cell))
		var tenth: int = ceili(_overload_buffer_timer * 10.0)
		if tenth != _last_buffer_second:
			_last_buffer_second = tenth
			EventBus.overload_buffer_updated.emit(_overload_buffer_timer)

	if _check_breaker_trip():
		changed = true

	if not _is_power_tripped:
		release_breaker_reset()
		release_crew_breaker_reset()
	else:
		if _breaker_progress > 0.0:
			if _breaker_held_since_advance:
				_breaker_held_since_advance = false
			else:
				release_breaker_reset()
		if _crew_breaker_progress > 0.0:
			if _crew_breaker_held_since_advance:
				_crew_breaker_held_since_advance = false
			else:
				release_crew_breaker_reset()

	if changed:
		_publish_flood()


func _apply_gravity_seepage(delta: float) -> bool:
	if not _gravity_seepage_enabled or _gravity_seepage_rate_pct_per_sec <= 0.0 or delta <= 0.0:
		return false
	if _compartments.size() <= 1:
		return false

	var sorted_comps: Array[Compartment] = _compartments.duplicate()
	sorted_comps.sort_custom(func(a: Compartment, b: Compartment) -> bool:
		if a.min_row != b.min_row:
			return a.min_row < b.min_row
		return a.id < b.id
	)

	var moved_any: bool = false
	for upper: Compartment in sorted_comps:
		if upper.lower_ids.is_empty():
			continue
		if upper.level <= _gravity_seepage_threshold_pct + 0.00001:
			continue
		if get_compartment_effective_pump_drain_rate(upper.id) > 0.0:
			continue

		var targets: Array[Compartment] = []
		for lower_id: int in upper.lower_ids:
			var target: Compartment = get_compartment_by_id(lower_id)
			if target != null and target.level < 100.0 - 0.00001:
				targets.append(target)
		if targets.is_empty():
			continue

		var drop_pct: float = minf(
			_gravity_seepage_rate_pct_per_sec * delta,
			upper.level - _gravity_seepage_threshold_pct
		)
		var raw_wanted: float = drop_pct * upper.capacity_factor
		if raw_wanted <= 0.00001:
			continue

		var raw_absorbed_total: float = 0.0
		var share_raw: float = raw_wanted / float(targets.size())
		for target: Compartment in targets:
			var room_raw: float = maxf((100.0 - target.level) * target.capacity_factor, 0.0)
			var transfer_raw: float = minf(share_raw, room_raw)
			if transfer_raw <= 0.00001:
				continue
			target.level = clampf(target.level + transfer_raw / target.capacity_factor, 0.0, 100.0)
			raw_absorbed_total += transfer_raw

		if raw_absorbed_total > 0.00001:
			upper.level = maxf(
				upper.level - raw_absorbed_total / upper.capacity_factor,
				_gravity_seepage_threshold_pct
			)
			moved_any = true
	return moved_any


# —— 阶段与黎明结算 ——

## 阶段切换：进入黑夜重新分舱；进入结算执行黎明排水与泡水损伤。
func set_phase(new_phase: int) -> void:
	_phase = new_phase
	_surged_windows.clear()
	_leak_cells.clear()
	clear_manual_bail()
	if new_phase != GameCycle.Phase.NIGHT:
		release_breaker_reset()
		release_crew_breaker_reset()
	if new_phase == GameCycle.Phase.NIGHT:
		_power_restored_at_dawn = false
		rebuild_topology()
	elif new_phase == GameCycle.Phase.SUMMARY:
		apply_dawn_settlement()


func get_phase() -> int:
	return _phase


func dawn_drain_ratio() -> float:
	return clampf(_stat_modifiers.evaluate(get_value("dawn_drain_ratio"), &"dawn_drain_ratio"), 0.0, 1.0)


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
		if voyage_frozen:
			return {"damaged": true, "drained": 0.0, "power_restored": false}

	var ratio := dawn_drain_ratio()
	var drained: float = 0.0
	for compartment: Compartment in _compartments:
		var before: float = compartment.level
		compartment.level = clampf(before * (1.0 - ratio), 0.0, 100.0)
		drained += before - compartment.level

	_power_restored_at_dawn = false
	if not _any_compartment_over_trip_threshold():
		var had_buffer: bool = _overload_buffer_timer > 0.0
		_overload_buffer_timer = 0.0
		_last_buffer_second = -1
		_circuits.clear()
		var was_tripped := _is_power_tripped
		_distribute()
		if was_tripped:
			_breaker_progress = 0.0
			_breaker_held_since_advance = false
			_power_restored_at_dawn = true
			EventBus.breaker_reset.emit()
			EventBus.overload_buffer_updated.emit(0.0)
		elif had_buffer:
			EventBus.overload_buffer_updated.emit(0.0)

	_publish_flood()
	return {"damaged": damaged, "drained": drained, "power_restored": _power_restored_at_dawn}


# —— 自检与调试 ——

## 直接设定某一格所在分舱的水位（自检与调试用）。
func set_level_at(cell: Vector2i, level: float) -> void:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return
	compartment.level = clampf(level, 0.0, 100.0)
	_publish_flood()


## 向某一格所在分舱注入原始水量（自检与调试用）。
func add_raw_water(cell: Vector2i, raw: float) -> void:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return
	_add_raw(compartment, raw)
	_publish_flood()


# —— EventBus 订阅 ——

func _on_hazard_spawned(kind: StringName, cell: Vector2i) -> void:
	if kind == LEAK_KIND:
		add_leak(cell)
	elif kind == &"window_breach":
		_surged_windows[cell] = true
		inject_window_surge(cell)


func _on_hazard_resolved(kind: StringName, cell: Vector2i, outcome: StringName) -> void:
	_leak_cells.erase(cell)
	if _surged_windows.erase(cell):
		return
	if kind == WINDOW_KIND and outcome == OUTCOME_BREACHED:
		inject_window_surge(cell)


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)


func _on_grid_changed() -> void:
	rebuild_topology()


# —— 3a-undo 状态快照导出与恢复（零数值改动）——

## 导出当前分舱水位、待归并残水与跳闸/缓冲状态快照。
func export_state() -> Dictionary:
	return export_snapshot()


func import_state(data: Dictionary) -> void:
	restore_snapshot(data)


func export_snapshot() -> Dictionary:
	var comp_list: Array[Dictionary] = []
	for compartment: Compartment in _compartments:
		var cells_data: Array = []
		for cell: Vector2i in compartment.cells:
			cells_data.append([cell.x, cell.y])
		comp_list.append({
			"level": compartment.level,
			"capacity_factor": compartment.capacity_factor,
			"cells": cells_data,
		})
	return {
		"version": 2,
		"circuits": _circuits.keys().map(func(p: Vector2i) -> Array: return [p.x, p.y, circuit_state(p)]),
		"target": [_target.x, _target.y],
		"crew_target": [_crew_target.x, _crew_target.y],
		"crew_progress": _crew_breaker_progress,
		"compartments": comp_list,
		"pending_raw": _pending_raw,
		"is_power_tripped": _is_power_tripped,
		"overload_buffer_timer": _overload_buffer_timer,
		"last_buffer_second": _last_buffer_second,
		"breaker_progress": _breaker_progress,
		"power_restored_at_dawn": _power_restored_at_dawn,
	}


## 从快照原子恢复水密分舱拓扑、残余水位与抽水泵生效/超限状态。
func restore_snapshot(data: Dictionary) -> void:
	if data.is_empty():
		return
	_pending_raw = float(data.get("pending_raw", 0.0))
	_is_power_tripped = bool(data.get("is_power_tripped", false))
	_overload_buffer_timer = float(data.get("overload_buffer_timer", 0.0))
	_last_buffer_second = int(data.get("last_buffer_second", -1))
	release_breaker_reset()
	_power_restored_at_dawn = bool(data.get("power_restored_at_dawn", false))

	_build_compartments()
	_circuits.clear()
	release_crew_breaker_reset()
	var old_state := WATER_FAULT if _is_power_tripped else _overload_buffer_timer
	_refresh_breaker_cells()
	if int(data.get("version", 1)) >= 2:
		for row: Array in data.get("circuits", []):
			var p := Vector2i(row[0], row[1])
			if _sources.has(p) or _loads.has(p):
				_circuits[p] = float(row[2])
		var pos: Array = data.get("target", [-1, -1])
		_target = Vector2i(pos[0], pos[1])
		_breaker_progress = float(data.get("breaker_progress", 0.0))
		var crew_pos: Array = data.get("crew_target", [-1, -1])
		_crew_target = Vector2i(crew_pos[0], crew_pos[1])
		_crew_breaker_progress = float(data.get("crew_progress", 0.0))
	else:
		for p: Vector2i in _breaker_cells:
			_circuits[p] = old_state
	_distribute()
	EventBus.overload_buffer_updated.emit(_overload_buffer_timer)

	var raw_comps: Variant = data.get("compartments", [])
	if raw_comps is Array:
		var level_by_id: Dictionary = {}
		for entry_var: Variant in raw_comps as Array:
			if not (entry_var is Dictionary):
				continue
			var entry: Dictionary = entry_var as Dictionary
			var saved_level: float = clampf(float(entry.get("level", 0.0)), 0.0, 100.0)
			var raw_cells: Variant = entry.get("cells", [])
			if not (raw_cells is Array):
				continue
			for pair_var: Variant in raw_cells as Array:
				if pair_var is Array and (pair_var as Array).size() >= 2:
					var pair: Array = pair_var as Array
					var cell: Vector2i = Vector2i(int(pair[0]), int(pair[1]))
					if _cell_index.has(cell):
						var comp_id: int = int(_cell_index[cell])
						level_by_id[comp_id] = saved_level
						break
		for compartment: Compartment in _compartments:
			compartment.level = float(level_by_id.get(compartment.id, 0.0))

	_publish_topology()


func restore_phase(phase: int, surged: Array) -> void:
	_phase = phase
	clear_leaks()
	clear_manual_bail()
	_surged_windows.clear()
	for pair: Array in surged:
		_surged_windows[Vector2i(pair[0], pair[1])] = true


func export_surged_windows() -> Array:
	return _surged_windows.keys().map(func(p: Vector2i) -> Array: return [p.x, p.y])
