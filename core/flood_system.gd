class_name FloodSystem
extends RefCounted
## 分舱内以格为体积单位。保留水电、泵和 UI 使用的满舱百分比接口。
const FLOOD_CONFIG: Dictionary = {
	"hole_leak_rate": 2.5,
	"window_surge_amount": 20.0,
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

## 4 列标准舱（8 格）标定：K = 8 / 100 = 0.08 vol/百分点；所有实体积结算边界统一乘此系数。
const STANDARD_COMPARTMENT_CELLS: float = 8.0
const VOL_PER_PCT: float = 0.08
const RESET_PUMP_GRACE_SECONDS := 4.0
const MIN_BAIL_MULT: float = 0.25
const MAX_BAIL_MULT: float = 3.0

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
const WATER_EPS: float = 0.00001

## ModifierStack 通用属性键与安全夹紧范围（严禁篡改 FLOOD_CONFIG 基础常量）。
const STAT_POWER_TRIP_THRESHOLD_PCT: StringName = &"power_trip_threshold_pct"
const STAT_LEAK_INFLOW_RATE: StringName = &"leak_inflow_rate"
const STAT_POWER_RANGE_X_BONUS: StringName = &"power_range_x_bonus"
const STAT_POWER_CAPACITY_BONUS: StringName = &"power_capacity_bonus"
const STAT_POWER_TRIP_DELAY_SECONDS: StringName = &"power_trip_delay_seconds"
const STAT_POWER_AUTO_RESET_PER_DAY: StringName = &"power_auto_reset_per_day"
const STAT_POWER_SURGE_TRIP_CHANCE: StringName = &"power_surge_trip_chance"
const MIN_POWER_TRIP_THRESHOLD_PCT: float = 20.0
const MAX_POWER_TRIP_THRESHOLD_PCT: float = 80.0
const MAX_THUNDERSTORM_POWER_TRIP_THRESHOLD_PCT: float = 60.0
const MAX_PUMP_EFFICIENCY_MULT: float = 1.55
const MIN_LEAK_INFLOW_RATE: float = 0.5
const MIN_LEAK_INFLOW_MULT: float = 0.55

signal dawn_damage_requested(amount: int)
signal flood_step_completed


## 液面连通水盆：仅包含在当前液面高度以下直接连通的格子（禁止跨高空干燥楼层合并）。
class WaterBasin:
	extends RefCounted

	var id: int = 0
	var compartment_id: int = 0
	var basin_index: int = 0
	## 本水盆包含的全部格子（含同层顶空与底层积水格）。
	var cells: Array[Vector2i] = []
	## 本水盆当前实际有水的格子（fills > WATER_EPS）。
	var wet_cells: Array[Vector2i] = []
	## 当前水盆总水量（格体积单位）。
	var volume: float = 0.0
	## 当前水盆水位百分比（0.0 ~ 100.0）。
	var level: float = 0.0
	var min_row: int = 0
	var max_row: int = 0
	var min_wet_row: int = 0
	var max_wet_row: int = 0
	var rows: Dictionary = {}
	var bottom_up: Array[int] = []


	func get_cell_fill(cell: Vector2i, fallback_map: Dictionary = {}) -> float:
		return float(fallback_map.get(cell, 0.0))


## 只读显示分组：仅用于 UI 百分比角标及附属状态徽章归属，不参与水体物理结算。
class WaterDisplayGroup:
	extends RefCounted

	var key: String = ""
	var compartment_id: int = 0
	var cells: Array[Vector2i] = []
	var wet_cells: Array[Vector2i] = []
	var floor_indices: Array[int] = []
	var volume: float = 0.0
	var capacity: float = 0.0
	var level: float = 0.0


## 一个水密分舱。
class Compartment:
	extends RefCounted

	var id: int = 0
	## 按真实舱格统计容量，接缝不占体积。
	var cells: Array[Vector2i] = []
	## 每列的纵向跨度：x -> Vector2i(min_row, max_row)。
	var column_spans: Dictionary = {}
	## 总列数（跨层合并时叠加）。
	var total_columns: int = 0
	var capacity_factor: float = 1.0
	## 当前分舱平均水位百分比（0.0 ~ 100.0，保持与总水量 volume() 严格一致）。
	var level: float = 0.0
	## 液面水盆结算后的每格真实填充（0.0 ~ 1.0）。
	var cell_fills: Dictionary = {}
	## 本分舱内按液面连通划分的独立水盆（有水水盆优先，其次各独立干燥舱室）。
	var basins: Array[WaterBasin] = []
	## 格 -> basins 索引。
	var cell_basin_index: Dictionary = {}
	## 本分舱内用于唯一角标总线的只读显示分组（湿盆优先，单归属垂直干扩展归并，干桥共享不合并）。
	var display_groups: Array[WaterDisplayGroup] = []
	## 舱内抽水泵总数（合并后可能 >= 2，不强拆；仅封顶生效数量为 1）。
	var pump_count: int = 0
	## 舱内按确定性顺序（更深楼层 y 更大优先，同层 x 较小优先）排列的所有抽水泵占格起点。
	var pump_cells: Array[Vector2i] = []
	## 当前生效的抽水泵数量（强制上限 1 台）与唯一生效泵格。
	var effective_pump_count: int = 0
	var effective_pump_cell: Vector2i = Vector2i(-1, -1)
	## 按画布 y 分组，先填充逻辑行号最小的一行。
	var rows := {}
	var bottom_up: Array[int] = []


	func volume() -> float:
		return level * cells.size() / 100.0


	## 唯一派生口径：百分比水位只由当前实际存储的 cell_fills 之和计算（1e-6 去二进制浮点毛刺），不从外部 level 覆写。
	func refresh_level_from_fills() -> void:
		var total := 0.0
		for v: Variant in cell_fills.values():
			total += float(v)
		var raw_level: float = 100.0 * total / float(maxi(cells.size(), 1))
		level = clampf(roundf(raw_level * 1000000.0) / 1000000.0, 0.0, 100.0)


	func fills() -> Dictionary:
		var result := {}
		for cell: Vector2i in cell_fills.keys():
			var f: float = float(cell_fills[cell])
			if f > 0.00001:
				result[cell] = f
		return result


	func get_basin_at(cell: Vector2i) -> WaterBasin:
		if not cell_basin_index.has(cell):
			return null
		var idx: int = int(cell_basin_index[cell])
		if idx < 0 or idx >= basins.size():
			return null
		return basins[idx]


	func get_cell_fill(cell: Vector2i) -> float:
		return float(cell_fills.get(cell, 0.0))

	var min_row: int = 0
	var max_row: int = 0


var _grid: GridModel = null
var _ops: M2DeckOps = null
var _surged_windows: Dictionary = {}
## 读档恢复活动破洞时只登记漏点，屏蔽"生成瞬时涌水"重放（避免读档凭空加水）。
var _leak_spawn_surge_suppressed: bool = false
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
## 当前正在被手动舀水的分舱 id、有效倍率与宽限计时（仅供只读净速率查询，不改任何排水逻辑）。
var _manual_bail_compartment_id: int = -1
var _manual_bail_mult: float = 1.0
var _manual_bail_timer: float = 0.0
var _last_manual_bail_vol: float = 0.0
var _last_crew_bail_vol: float = 0.0
var _last_dawn_drained_vol: float = 0.0
## 同伴实时舀水记录：comp_id -> {mult_sum, timer, step}（带真实倍率，仅供界面实时趋势，不进 AI 被动净速率）。
var _crew_bail_rates: Dictionary = {}
var _bail_step_serial: int = 0
## 固定拓扑实体积账目（vol）：requested = accepted + rejected；ΔV = accepted - pump - captain - crew - dawn。
var _water_ledger: Dictionary = {}
var _comp_ledgers: Dictionary = {}
## 重新分舱时失去归属的残水（原始水量），下次分舱时并回最大的分舱。
var _pending_raw: float = 0.0
## 高位溢流记录（兼容接口）：open H-Edge 上格脚位 -> 本次结算倾泻水量。
var _pending_overflow_pours: Dictionary = {}
## 真实跨层水体转移事件（按 foot + kind 聚合）：{foot, volume, kind (&"gravity" | &"overflow"), compartment_id}。
var _pending_water_transfers: Dictionary = {}
var _phase: int = GameCycle.Phase.DAY
## 露天顶棚暴雨渗漏来源：source_id (StringName) -> inflow_per_sec (float)
var _exposed_roof_inflow_sources: Dictionary = {}
## 天气水泵软故障（结霜/缠藻）：cell -> {kind,label,action_label,efficiency_penalty,remaining_sec,clear_hold_sec,clear_progress,compartment_id,source_id}
var _pump_impairments: Dictionary = {}
var _pump_clear_cell: Vector2i = Vector2i(-1, -1)
var _pump_clear_progress: float = 0.0
var _crew_pump_clear: Dictionary = {}
## 天气分区进水修饰来源（zone_inflow_modifier），离夜统一清理。
var _zone_inflow_sources: Array[StringName] = []
## 天气分区持续渗水来源（zone_passive_seepage）：source_id -> {deck_index, inflow_per_sec}
var _zone_passive_seepage_sources: Dictionary = {}
## 天气分区水泵效率修饰来源（zone_pump_efficiency_modifier），离夜统一清理。
var _zone_pump_eff_sources: Array[StringName] = []
## 寒潮湿滑/冻僵局部属性修正（cold_deck_slip 驱动，离夜统一清理，零改 crew_traits.gd）。
var _weather_deck_chill: Dictionary = {}
## 已注册家具被动修饰器元数据（block_id -> Array[Dictionary]）与当前生效 source_id 跟踪。
var _furniture_specs: Dictionary = {}
var _furniture_stat_sources: Array[StringName] = []
## 配电脏标记：电源相关修饰器/家具被动/羁绊/读档变化后置位，统一刷新点批量重算一次 _distribute()。
var _power_distribution_dirty: bool = false
## 跳闸延时缓冲计时（按电源格 -> 剩余等待秒数），独立于 _circuits，不参与过载缓冲。
var _trip_delay_timers: Dictionary = {}
var _trip_delay_decrement_step: Dictionary = {}
var _trip_step_id: int = 0
## 天气跳闸上限覆写（>0 时生效，如雷暴 60.0%）与难度基础漏水乘区（供破洞减漏下限护栏使用）。
var _weather_power_trip_cap_pct: float = 0.0
var _difficulty_leak_rate_mult: float = 1.0
## 全船水泵设计负载 D：每水密舱仅计 1 台生效泵的 power_draw 之和，拓扑重建时重算。
var _pump_design_load: float = 0.0
## 船舷排水分流上下文（由 m2_sandbox 注入难度/高潮/无尽；昼夜取系统自身 _phase）。
var _pg_difficulty_id: String = "normal"
var _pg_climax: bool = false
var _pg_endless: bool = false
static var _ship_physics_rules_cache: Dictionary = {}
var _trip_step_delta: float = 0.0
## 每日自动复位：全船共享已用额度与同模拟步已自动复位保护集合。
var _auto_reset_used_today: int = 0
var _auto_reset_step_guard: Dictionary = {}
## 最近一次 breaker_reset 是否为自动复位（供 night_feedback 区分，不计入船长复电贡献）。
var _last_reset_was_auto: bool = false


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
	dispose()
	clear_water_transfers()
	_grid = grid
	_ops = ops
	var cfg := ConfigLoader.load_dict("res://data/m2_config.json")
	var extras: Array = cfg.get("blocks_extra", [])
	extras.append_array(BlockCatalog.furniture_data().get("milestone_blocks", []))
	_catalog = BlockCatalog.load_all(BlockCatalog.DEFAULT_PATH, cfg.get("blocks", {}), extras)

	_exposed_roof_inflow_sources.clear()
	_zone_passive_seepage_sources.clear()
	_zone_pump_eff_sources.clear()
	_power_distribution_dirty = false
	_trip_delay_timers.clear()
	_trip_delay_decrement_step.clear()
	_trip_step_id = 0
	_trip_step_delta = 0.0
	_auto_reset_used_today = 0
	_auto_reset_step_guard.clear()
	_last_reset_was_auto = false

	_config = FLOOD_CONFIG.duplicate()
	for key: Variant in overrides.keys():
		var key_str: String = str(key)
		if key_str.begins_with("gravity_seepage_") or key_str == "max_effective_dilution_cols":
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
	if _ops != null and _ops.compartments_changed.is_connected(rebuild_topology):
		_ops.compartments_changed.disconnect(rebuild_topology)
	if EventBus.hazard_spawned.is_connected(_on_hazard_spawned):
		EventBus.hazard_spawned.disconnect(_on_hazard_spawned)
	if EventBus.hazard_resolved.is_connected(_on_hazard_resolved):
		EventBus.hazard_resolved.disconnect(_on_hazard_resolved)
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)
	if EventBus.hull_changed.is_connected(_on_hull_changed):
		EventBus.hull_changed.disconnect(_on_hull_changed)


func _connect_bus() -> void:
	if _ops != null and not _ops.compartments_changed.is_connected(rebuild_topology):
		_ops.compartments_changed.connect(rebuild_topology)
	if not EventBus.hazard_spawned.is_connected(_on_hazard_spawned):
		EventBus.hazard_spawned.connect(_on_hazard_spawned)
	if not EventBus.hazard_resolved.is_connected(_on_hazard_resolved):
		EventBus.hazard_resolved.connect(_on_hazard_resolved)
	if not EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.connect(_on_phase_changed)
	if not EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.connect(_on_grid_changed)
	if not EventBus.hull_changed.is_connected(_on_hull_changed):
		EventBus.hull_changed.connect(_on_hull_changed)


## 读取一项水电数值。
func get_value(key: String) -> float:
	return float(_config.get(key, FLOOD_CONFIG.get(key, 0.0)))


## 当前配置快照（自检与调试用）。
func get_config() -> Dictionary:
	return _config.duplicate()


# —— 拓扑划分 ——

func _publish_topology() -> void:
	flush_power_distribution_if_dirty()
	if _ops != null and _ops.physics != null:
		_ops.physics.rebuild(_grid, _ops, _compartments, _stat_modifiers, _catalog)
	EventBus.compartment_topology_changed.emit(_compartments.size())
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


func _publish_flood() -> void:
	flush_power_distribution_if_dirty()
	if _ops != null and _ops.physics != null:
		_ops.physics.update_water(_compartments, _stat_modifiers)
	EventBus.flood_updated.emit(get_max_level(), _is_power_tripped)


## 标记配电缓存失效（不立即重算，等待统一刷新点批量执行一次 _distribute）。
func mark_power_distribution_dirty() -> void:
	_power_distribution_dirty = true


func is_power_distribution_dirty() -> bool:
	return _power_distribution_dirty


## 统一刷新点：若配电脏标记有效则执行一次 _distribute()（绝不触发拓扑重建）。返回是否执行了重算。
func flush_power_distribution_if_dirty() -> bool:
	if not _power_distribution_dirty:
		return false
	if _grid == null or _ops == null:
		return false
	_power_distribution_dirty = false
	_distribute()
	return true


## 语义别名：刷新配电缓存。
func refresh_power_distribution_if_dirty() -> bool:
	return flush_power_distribution_if_dirty()


## 重新扫描全船已建舱室格，划分连通的水密分舱，并按液面水盆 + 高位溢流确定性守恒迁移已有水量。
func rebuild_topology() -> void:
	clear_water_transfers()
	var old_wet := {}
	var old_comp_of := {}
	var old_comp_cells := {}
	for room in _compartments:
		var cell_list: Array[Vector2i] = []
		for p in room.cells:
			cell_list.append(p)
			old_comp_of[p] = room.id
			var f: float = float(room.cell_fills.get(p, 0.0))
			if f > WATER_EPS:
				old_wet[p] = f
		old_comp_cells[room.id] = cell_list
	_build_compartments()
	# 若某湿格因新放置阻水方块退出分舱，将其水量就近归还同旧分舱的其余有效格，确保守恒。
	for p_var: Variant in old_wet.keys():
		var p: Vector2i = p_var as Vector2i
		if _cell_index.has(p):
			continue
		var old_id: int = int(old_comp_of.get(p, -1))
		var fallback_cell := Vector2i(-1, -1)
		for candidate: Vector2i in old_comp_cells.get(old_id, []):
			if _cell_index.has(candidate):
				fallback_cell = candidate
				break
		if fallback_cell.x >= 0:
			old_wet[fallback_cell] = float(old_wet.get(fallback_cell, 0.0)) + float(old_wet[p])
	for room in _compartments:
		var seed := {}
		for p in room.cells:
			var f: float = float(old_wet.get(p, 0.0))
			if f > WATER_EPS:
				seed[p] = f
		_settle_compartment(room, seed)
	var previous_timer := _overload_buffer_timer
	_refresh_breaker_cells()
	if previous_timer != _overload_buffer_timer:
		EventBus.overload_buffer_updated.emit(_overload_buffer_timer)
	_reset_water_ledger()
	_publish_topology()


func _build_compartments() -> void:
	_compartments.clear()
	_cell_index.clear()
	_effective_pump_cells.clear()
	_redundant_pump_cells.clear()
	_pump_modifiers.clear()
	if _grid == null or _ops == null:
		return

	for deck in _ops.get_decks():
		for x in _ops.get_built_columns(deck.index):
			var start := Vector2i(x, deck.floor_row)
			if _cell_index.has(start) or not _grid.has_cabin(start) or not _ops.is_built_column_at(start) or _grid.blocks_water_at(start):
				continue
			var room := Compartment.new()
			room.id = _compartments.size()
			_compartments.append(room)
			_append_cell(room, start)
			var head := 0
			while head < room.cells.size():
				var p := room.cells[head]
				head += 1
				for offset in M2DeckOps.NEIGHBOR_OFFSETS:
					var q := p + offset
					if not _cell_index.has(q) and _water_connected(p, q):
						_append_cell(room, q)
			room.bottom_up.assign(room.rows.keys())
			room.bottom_up.sort()
			room.bottom_up.reverse()
			for row_y: Variant in room.rows.keys():
				(room.rows[row_y] as Array).sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	for compartment in _compartments:
		compartment.total_columns = compartment.cells.size() >> 1
		compartment.capacity_factor = float(compartment.cells.size()) / STANDARD_COMPARTMENT_CELLS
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

	_recalc_pump_design_load()
	_reapply_pump_impairments_after_rebuild()
	_refresh_furniture_passive_modifiers()


static func _get_ship_physics_rules() -> Dictionary:
	if _ship_physics_rules_cache.is_empty():
		_ship_physics_rules_cache = ConfigLoader.load_dict("res://data/ship_physics_config.json")
	return _ship_physics_rules_cache


func _pump_power_draw_at(cell: Vector2i) -> float:
	if _grid != null:
		for occ: GridModel.Occupant in _grid.get_occupants_at(cell):
			if occ.origin == cell and _has_device_trait(occ, PUMP_TRAIT):
				var card: BlockDefinition = _catalog.get(occ.block_type)
				if card != null and card.power_draw >= 1:
					return float(card.power_draw)
				return 1.0
	var ld: BlockDefinition = _loads.get(cell)
	if ld != null and ld.power_draw >= 1:
		return float(ld.power_draw)
	return 1.0


func _recalc_pump_design_load() -> void:
	_pump_design_load = 0.0
	for compartment: Compartment in _compartments:
		if compartment.effective_pump_count <= 0 or compartment.effective_pump_cell.x < 0:
			continue
		_pump_design_load += _pump_power_draw_at(compartment.effective_pump_cell)


## 只读查询：全船水泵设计负载 D（与是否有水、跳闸、闲置电器无关）。
func get_pump_design_load() -> float:
	return _pump_design_load


## 注入排水分流上下文（难度、高潮夜、无尽模式）；昼夜状态由 FloodSystem._phase 实时判定。
func configure_pump_group_context(difficulty_id: String, is_climax: bool, is_endless: bool) -> void:
	if _pg_difficulty_id == difficulty_id and _pg_climax == is_climax and _pg_endless == is_endless:
		return
	_pg_difficulty_id = difficulty_id
	_pg_climax = is_climax
	_pg_endless = is_endless
	if _grid != null:
		_publish_flood()


func is_pump_group_diversion_active() -> bool:
	if _phase != GameCycle.Phase.NIGHT:
		return false
	var rules: Dictionary = _get_ship_physics_rules().get("pump_group_load", {})
	var exempt: Array = rules.get("exempt_difficulty_ids", ["easy"])
	if exempt.has(_pg_difficulty_id):
		return false
	var diff_list: Array = rules.get("difficulty_ids", ["lunatic"])
	if diff_list.has(_pg_difficulty_id):
		return true
	if _pg_climax and bool(rules.get("apply_on_climax", true)):
		return true
	if _pg_endless and bool(rules.get("apply_on_endless", true)):
		return true
	return false


## 排水分流倍率 G(D, A) = 1 / (1 + factor * A * max(0, D - free_power_draw))。
## force_active 传 1 可强制按高压夜口径估算（供白昼建造预览提示），-1 为当前实时上下文。
func get_pump_diversion_multiplier_for_load(design_load: float, force_active: int = -1) -> float:
	var rules: Dictionary = _get_ship_physics_rules().get("pump_group_load", {})
	var free_draw := float(rules.get("free_power_draw", 4))
	var factor := float(rules.get("excess_draw_factor", 0.125))
	var active := is_pump_group_diversion_active() if force_active < 0 else force_active == 1
	var a_val := 1.0 if active else 0.0
	return 1.0 / (1.0 + factor * a_val * maxf(0.0, design_load - free_draw))


func get_pump_group_diversion_multiplier() -> float:
	return get_pump_diversion_multiplier_for_load(_pump_design_load)


## 确定性「液面连通水盆 + 高位溢流」结算：
## 1) 按高程自底向上逐行结算，严禁跨高空干燥楼层把水瞬移进隔墙另一侧的低洼干盆；
## 2) 仅当某一低洼水盆完全填满至溢流口高度后，多余水量才经上层水平漫过隔墙顶部，
##    并沿敞开的 H-Edge 豁口按重力倾泻落入下方未满水盆（同步记录单格溢流口）。
func _settle_compartment(room: Compartment, seed: Dictionary) -> void:
	var avail: Dictionary = {}
	var total_input: float = 0.0
	for c in room.cells:
		var v: float = maxf(float(seed.get(c, 0.0)), 0.0)
		if v > WATER_EPS:
			avail[c] = v
			total_input += v
	if total_input <= WATER_EPS or room.cells.is_empty():
		room.cell_fills = {}
		room.level = 0.0
		_rebuild_basins(room)
		return

	var settled: Dictionary = {}
	for c in room.cells:
		settled[c] = 0.0

	for y: int in room.bottom_up:
		var row_cells: Array = room.rows[y]
		var components: Array = _find_row_components(row_cells)
		if components.is_empty():
			continue

		# 阶段 1：检查高程严格高于 y 的上方积水，优先沿正下方直落路径灌入最近的单个目标水盆。
		# 严禁跨越中间干燥中转层向被 V-Edge 隔开的另一侧低洼水盆按容量比例均分瞬移；
		# 整股水只交给单一主承接盆，超出其容量的部分由阶段 2/3 经上层漫溢与既有溢流逻辑进入其他水盆。
		var comp_sets: Array[Dictionary] = []
		var comp_pull: Array[float] = []
		for comp_var: Variant in components:
			var comp_cells: Array = comp_var as Array
			var cset: Dictionary = {}
			for c_var: Variant in comp_cells:
				var c: Vector2i = c_var as Vector2i
				cset[c] = true
			comp_sets.append(cset)
			comp_pull.append(0.0)

		var upper_sources: Array[Vector2i] = []
		for u_var: Variant in avail.keys():
			var u: Vector2i = u_var as Vector2i
			if u.y < y and float(avail[u]) > WATER_EPS:
				upper_sources.append(u)
		if not upper_sources.is_empty():
			upper_sources.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				return a.y > b.y if a.y != b.y else a.x < b.x)
			for u: Vector2i in upper_sources:
				var u_avail: float = float(avail.get(u, 0.0))
				if u_avail <= WATER_EPS:
					continue
				var primary: Dictionary = _choose_primary_gravity_target(room, u, comp_sets, y)
				if primary.is_empty():
					continue
				var primary_idx: int = int(primary.get("index", -1))
				if primary_idx < 0 or primary_idx >= comp_pull.size():
					continue
				var primary_path: Array[Vector2i] = primary.get("path", []) as Array[Vector2i]
				comp_pull[primary_idx] = comp_pull[primary_idx] + u_avail
				avail[u] = 0.0
				_record_gravity_path_events(room, primary_path, u_avail)

		# 阶段 2：本行各水平连通水盆分别平摊，超出本行容量的水量进入溢流队列。
		var row_overflows: Array[Dictionary] = []
		for ci: int in range(components.size()):
			var comp_cells: Array = components[ci] as Array
			var comp_vol: float = comp_pull[ci]
			for c_var: Variant in comp_cells:
				var c: Vector2i = c_var as Vector2i
				comp_vol += float(avail.get(c, 0.0))
			if comp_vol <= WATER_EPS:
				continue
			var cap: float = float(comp_cells.size())
			var keep: float = minf(comp_vol, cap)
			var excess: float = maxf(comp_vol - keep, 0.0)
			var fill: float = clampf(keep / cap, 0.0, 1.0)
			for c_var: Variant in comp_cells:
				var c: Vector2i = c_var as Vector2i
				settled[c] = fill
				avail[c] = 0.0
			if excess > WATER_EPS:
				row_overflows.append({
					"cells": comp_cells,
					"excess": excess,
				})

		# 阶段 3：处理本行溢流。仅当本盆满至顶沿后，多余水量才漫入上层并经敞开豁口落入下方低洼水盆。
		for ov: Dictionary in row_overflows:
			var src_cells: Array = ov["cells"] as Array
			var excess: float = float(ov["excess"])
			var above_cells: Array[Vector2i] = []
			for c_var: Variant in src_cells:
				var up: Vector2i = (c_var as Vector2i) + Vector2i.UP
				if _cell_index.get(up, -1) == room.id and _water_connected(c_var as Vector2i, up):
					if not above_cells.has(up):
						above_cells.append(up)
			if above_cells.is_empty():
				# 顶层已满无处可溢：钳制在满容积（与旧版 min(100%) 一致）。
				continue
			above_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
			var bridge_y: int = above_cells[0].y
			var lower_by_row: Dictionary = _collect_spillway_targets_below(room, above_cells, bridge_y, settled)
			var lower_rows: Array[int] = []
			for ry_var: Variant in lower_by_row.keys():
				lower_rows.append(int(ry_var))
			lower_rows.sort()
			lower_rows.reverse()
			for ry: int in lower_rows:
				if excess <= WATER_EPS:
					break
				var r_components: Array = _find_row_components(lower_by_row[ry] as Array)
				# 同一行的多个承接水盆按剩余容量比例同层均分（水位趋同），并逐盆记录溢流豁口。
				var free_list: Array[float] = []
				var total_free := 0.0
				for r_comp_var: Variant in r_components:
					var r_comp: Array = r_comp_var as Array
					var r_free := 0.0
					for rc_var: Variant in r_comp:
						var rc: Vector2i = rc_var as Vector2i
						r_free += maxf(1.0 - float(settled.get(rc, 0.0)), 0.0)
					free_list.append(r_free)
					total_free += r_free
				if total_free <= WATER_EPS:
					continue
				var pour_total: float = minf(excess, total_free)
				for ci: int in range(r_components.size()):
					if free_list[ci] <= WATER_EPS:
						continue
					var r_comp2: Array = r_components[ci] as Array
					var pour: float = pour_total * (free_list[ci] / total_free)
					_distribute_water_fill(r_comp2, settled, pour)
					_record_spillway_path_events(room, above_cells, r_comp2, ry, pour)
				excess -= pour_total
			if excess > WATER_EPS:
				var share: float = excess / float(above_cells.size())
				for up: Vector2i in above_cells:
					avail[up] = float(avail.get(up, 0.0)) + share

	# 稳定性复核：确定性有限轮扫描。任何仍可沿合法下泄路径进入未满承接区的残留水量继续下放，
	# 无进展立即退出，绝不无限循环；复核轮只走重力路径，不重复生成高位溢流事件。
	var stability_passes := 0
	while stability_passes < 4 and _settle_residual_pass(room, avail, settled):
		stability_passes += 1

	# 浮点守恒校正：只允许就地修正极小浮点残差，删除旧版大范围全舱比例放大（会掩盖真实守恒问题）。
	# 真实超容量注水的溢出损失（顶层已满无处可溢）不在此列，按满容积钳制口径保留。
	var settled_sum: float = 0.0
	for c in room.cells:
		settled_sum += float(settled.get(c, 0.0))
	var residual: float = total_input - settled_sum
	if absf(residual) > WATER_EPS and absf(residual) <= 0.0005:
		for c in room.cells:
			var f: float = float(settled.get(c, 0.0))
			if f > WATER_EPS and f < 1.0 - WATER_EPS:
				settled[c] = clampf(f + residual, 0.0, 1.0)
				break

	settled_sum = 0.0
	for c in room.cells:
		settled_sum += float(settled.get(c, 0.0))
	room.cell_fills = {}
	for c in room.cells:
		var f: float = clampf(float(settled.get(c, 0.0)), 0.0, 1.0)
		if f > WATER_EPS:
			room.cell_fills[c] = f
	room.refresh_level_from_fills()
	_rebuild_basins(room)


## 稳定性复核单轮：自底向上扫描，仍可沿合法下泄路径进入单一下方承接水盆的残留水量继续下放。
## 与阶段 1 同源：每个上方水源只认正下方最近单个主盆；主盆已满时绝不直接切换或均分到另一侧水盆。
## 返回本轮是否发生真实转移（无进展即退出，杜绝无限循环）；只记重力事件，不重复记溢流。
func _settle_residual_pass(room: Compartment, avail: Dictionary, settled: Dictionary) -> bool:
	var moved_any := false
	for y: int in room.bottom_up:
		var row_cells: Array = room.rows.get(y, [])
		if row_cells.is_empty():
			continue
		var components: Array = _find_row_components(row_cells)
		if components.is_empty():
			continue
		var comp_sets: Array[Dictionary] = []
		var comp_free: Array[float] = []
		for comp_var: Variant in components:
			var comp_cells: Array = comp_var as Array
			var cset := {}
			var free_cap: float = 0.0
			for c_var: Variant in comp_cells:
				var c: Vector2i = c_var as Vector2i
				cset[c] = true
				free_cap += maxf(1.0 - float(settled.get(c, 0.0)), 0.0)
			comp_sets.append(cset)
			comp_free.append(free_cap)
		var upper_sources: Array[Vector2i] = []
		for u_var: Variant in avail.keys():
			var u: Vector2i = u_var as Vector2i
			if u.y < y and float(avail.get(u, 0.0)) > WATER_EPS:
				upper_sources.append(u)
		if upper_sources.is_empty():
			continue
		upper_sources.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.y > b.y if a.y != b.y else a.x < b.x)
		for u: Vector2i in upper_sources:
			var u_avail: float = float(avail.get(u, 0.0))
			if u_avail <= WATER_EPS:
				continue
			var primary: Dictionary = _choose_primary_gravity_target(room, u, comp_sets, y)
			if primary.is_empty():
				continue
			var ci: int = int(primary.get("index", -1))
			if ci < 0 or ci >= components.size() or comp_free[ci] <= WATER_EPS:
				continue
			var take: float = minf(u_avail, comp_free[ci])
			if take <= WATER_EPS:
				continue
			var path: Array[Vector2i] = primary.get("path", []) as Array[Vector2i]
			avail[u] = u_avail - take
			comp_free[ci] = maxf(comp_free[ci] - take, 0.0)
			_record_gravity_path_events(room, path, take)
			_distribute_water_fill(components[ci] as Array, settled, take)
			moved_any = true
	return moved_any


## 从上方水源 src 在目标行各水平连通水盆中选出单一主承接盆：
## 优先水平横移步数最少（正下方直落）的合法重力路径，其次路径最短并保持确定顺序。
## 返回 {index, path}；无可达水盆返回空字典。选择时无视目标盆是否已满，避免满盆时把水改派到隔墙另一侧。
func _choose_primary_gravity_target(
	room: Compartment,
	src: Vector2i,
	comp_sets: Array[Dictionary],
	target_y: int
) -> Dictionary:
	var best_index: int = -1
	var best_path: Array[Vector2i] = []
	var best_drift: int = 1 << 30
	var best_len: int = 1 << 30
	for ci: int in range(comp_sets.size()):
		var drop_path := _find_gravity_path(room, src, comp_sets[ci], target_y)
		if drop_path.is_empty():
			continue
		var drift: int = _gravity_path_horizontal_steps(drop_path)
		var path_len: int = drop_path.size()
		if best_index < 0 or drift < best_drift \
				or (drift == best_drift and (path_len < best_len or (path_len == best_len and ci < best_index))):
			best_index = ci
			best_path = drop_path
			best_drift = drift
			best_len = path_len
	if best_index < 0:
		return {}
	return {"index": best_index, "path": best_path}


## 统计一条下泄路径中同层水平移动的步数（0 表示纯正下方直落）。
func _gravity_path_horizontal_steps(path: Array[Vector2i]) -> int:
	var steps: int = 0
	for i: int in range(maxi(path.size() - 1, 0)):
		if path[i].y == path[i + 1].y and path[i] != path[i + 1]:
			steps += 1
	return steps


func _find_row_components(row_cells: Array) -> Array:
	var sorted: Array[Vector2i] = []
	for v: Variant in row_cells:
		sorted.append(v as Vector2i)
	if sorted.is_empty():
		return []
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	var components: Array = []
	var current: Array[Vector2i] = [sorted[0]]
	for i: int in range(1, sorted.size()):
		var prev: Vector2i = sorted[i - 1]
		var cur: Vector2i = sorted[i]
		if cur.x == prev.x + 1 and _water_connected(prev, cur):
			current.append(cur)
		else:
			components.append(current)
			current = [cur]
	components.append(current)
	return components


## 判定上方格 src 是否能仅经水平或向下 open 水路（重力路径）落入本行目标水盆 target_set。
## 兼容包装：真实下泄路径非空即可达。
func _can_gravity_reach(
	room: Compartment,
	src: Vector2i,
	target_set: Dictionary,
	target_y: int,
	_settled: Dictionary = {}
) -> bool:
	return not _find_gravity_path(room, src, target_set, target_y).is_empty()


## 合法下泄边：open 状态的层间 H-Edge，且脚位与正下方格属于同一有效水密分舱并实际透水。
## 透水平台保持可下泄：角色可站立与水体可通过是两套判定，这里绝不检查 is_platform()。
func _is_open_water_drop(foot: Vector2i) -> bool:
	if _grid == null or not _grid.has_h_edge(foot) or not _grid.open_floors.has(foot):
		return false
	var below: Vector2i = foot + Vector2i.DOWN
	var upper_room: int = int(_cell_index.get(foot, -1))
	if upper_room < 0 or upper_room != int(_cell_index.get(below, -1)):
		return false
	return _water_connected(foot, below)


## 从 src 出发仅沿 DOWN / LEFT / RIGHT 合法水路搜索抵达 target_set 的真实下泄路径（含起点）。
## 规则：禁止 UP；每一步必须 _water_connected；跨楼层向下必须经过合法 open H-Edge；
## 遍历顺序固定为 DOWN → LEFT → RIGHT，多洞口场景水柱稳定不逐帧随机切换。
## 返回空数组表示不可达。
func _find_gravity_path(
	room: Compartment,
	src: Vector2i,
	target_set: Dictionary,
	target_y: int
) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if _grid == null:
		return path
	if target_set.has(src):
		path.append(src)
		return path
	var queue: Array[Vector2i] = [src]
	var visited: Dictionary = {src: true}
	var parent: Dictionary = {}
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for offset: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var nxt: Vector2i = cur + offset
			if visited.has(nxt) or nxt.y > target_y:
				continue
			if _cell_index.get(nxt, -1) != room.id or not _water_connected(cur, nxt):
				continue
			if offset == Vector2i.DOWN and _grid.deck_index(cur.y) != _grid.deck_index(nxt.y) \
					and not _is_open_water_drop(cur):
				continue
			parent[nxt] = cur
			if target_set.has(nxt):
				var node: Vector2i = nxt
				while node != src:
					path.push_front(node)
					node = parent[node] as Vector2i
				path.push_front(src)
				return path
			if nxt.y == target_y:
				continue
			visited[nxt] = true
			queue.append(nxt)
	return path


## 提取路径中实际跨楼层的 H-Edge 脚位（同一份水经过多层洞口会逐段记录流动事件）。
func _gravity_path_feet(path: Array[Vector2i]) -> Array[Vector2i]:
	var feet: Array[Vector2i] = []
	if _grid == null:
		return feet
	for i: int in range(maxi(path.size() - 1, 0)):
		var cur: Vector2i = path[i]
		var nxt: Vector2i = path[i + 1]
		if nxt == cur + Vector2i.DOWN and _grid.deck_index(cur.y) != _grid.deck_index(nxt.y):
			feet.append(cur)
	return feet


## 按真实洞口聚合一条跨层水体流动事件（仅供表现层消费，绝不再次计入船内水量）。
func _record_water_transfer(foot: Vector2i, volume: float, kind: StringName, compartment_id: int) -> void:
	if foot.x < 0 or volume <= WATER_EPS:
		return
	var entry: Dictionary = _pending_water_transfers.get(foot, {}) as Dictionary
	if entry.is_empty():
		_pending_water_transfers[foot] = {
			"foot": foot,
			"volume": volume,
			"kind": kind,
			"compartment_id": compartment_id,
		}
	else:
		entry["volume"] = float(entry["volume"]) + volume


## 沿一次真实重力转移的路径逐洞口记录流动事件。
func _record_gravity_path_events(room: Compartment, path: Array[Vector2i], volume: float) -> void:
	if volume <= WATER_EPS:
		return
	for foot: Vector2i in _gravity_path_feet(path):
		_record_water_transfer(foot, volume, &"gravity", room.id)


## 记录一次高位溢流在真实洞口路径上的倾泻事件（同时保留旧 _pending_overflow_pours 兼容接口）。
func _record_spillway_path_events(
	room: Compartment,
	above_cells: Array[Vector2i],
	r_comp: Array,
	recv_y: int,
	pour: float
) -> void:
	if pour <= WATER_EPS:
		return
	var target_set := {}
	for value: Variant in r_comp:
		target_set[value as Vector2i] = true
	for start: Vector2i in above_cells:
		var path := _find_gravity_path(room, start, target_set, recv_y)
		if path.is_empty():
			continue
		for foot: Vector2i in _gravity_path_feet(path):
			_record_water_transfer(foot, pour, &"overflow", room.id)
			_record_overflow_pour(foot, pour)
		return
	# 兜底：真实路径法未命中时退回按承接列扫描敞开豁口，绝不静默丢失水柱。
	var bridge_y: int = above_cells[0].y if not above_cells.is_empty() else recv_y
	var foot: Vector2i = _find_spillway_h_edge(r_comp, bridge_y, recv_y)
	if foot.x >= 0:
		_record_water_transfer(foot, pour, &"overflow", room.id)
		_record_overflow_pour(foot, pour)


## 消费并清空本次结算产生的真实跨层水体流动事件（H-Edge 脚位 -> 事件字典）。
func consume_water_transfers() -> Dictionary:
	var result := _pending_water_transfers.duplicate(true)
	_pending_water_transfers.clear()
	return result


func clear_water_transfers() -> void:
	_pending_water_transfers.clear()


## 从溢流桥 above_cells 出发，仅走水平或向下 open 水路，收集下方所有尚未满的承接格（按行 y 分组）。
func _collect_spillway_targets_below(
	room: Compartment,
	above_cells: Array[Vector2i],
	bridge_y: int,
	settled: Dictionary
) -> Dictionary:
	var queue: Array[Vector2i] = []
	var visited: Dictionary = {}
	for start: Vector2i in above_cells:
		visited[start] = true
		queue.append(start)
	var by_row: Dictionary = {}
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
			var nxt: Vector2i = cur + offset
			if visited.has(nxt):
				continue
			if _cell_index.get(nxt, -1) != room.id or not _water_connected(cur, nxt):
				continue
			visited[nxt] = true
			queue.append(nxt)
			if nxt.y > bridge_y and float(settled.get(nxt, 0.0)) < 1.0 - WATER_EPS:
				if not by_row.has(nxt.y):
					by_row[nxt.y] = []
				(by_row[nxt.y] as Array).append(nxt)
	return by_row


## 按注水平权（water-filling）把 pour 体积均匀注入承接行 r_comp，严格不超过 1.0。
func _distribute_water_fill(r_comp: Array, settled: Dictionary, pour: float) -> void:
	if r_comp.is_empty() or pour <= WATER_EPS:
		return
	var remaining: float = pour
	var active: Array[Vector2i] = []
	for v: Variant in r_comp:
		active.append(v as Vector2i)
	while remaining > WATER_EPS and not active.is_empty():
		var step: float = remaining / float(active.size())
		var capped := false
		var next_active: Array[Vector2i] = []
		for c: Vector2i in active:
			var space: float = maxf(1.0 - float(settled.get(c, 0.0)), 0.0)
			if space <= step + WATER_EPS:
				settled[c] = 1.0
				remaining -= space
				capped = true
			else:
				next_active.append(c)
		if not capped:
			for c: Vector2i in next_active:
				settled[c] = minf(float(settled.get(c, 0.0)) + step, 1.0)
			remaining = 0.0
			break
		active = next_active


## 查找承接行 r_comp 对应的实际敞开层间 H-Edge 豁口（用于单格倾泻水柱定位）。
## 自溢流桥行 bridge_y 向下扫描至承接行 recv_y，返回最高处的敞开豁口。
func _find_spillway_h_edge(r_comp: Array, bridge_y: int, recv_y: int) -> Vector2i:
	var cols: Array[int] = []
	for v: Variant in r_comp:
		var c: Vector2i = v as Vector2i
		if not cols.has(c.x):
			cols.append(c.x)
	cols.sort()
	var scan_from: int = mini(bridge_y, recv_y)
	var scan_to: int = maxi(bridge_y, recv_y)
	for col: int in cols:
		for y_probe: int in range(scan_from, scan_to + 1):
			var foot := Vector2i(col, y_probe)
			if _grid.has_h_edge(foot) and _grid.open_floors.has(foot):
				return foot
	return Vector2i(-1, -1)


func _record_overflow_pour(foot: Vector2i, volume: float) -> void:
	if foot.x < 0 or volume <= WATER_EPS:
		return
	_pending_overflow_pours[foot] = float(_pending_overflow_pours.get(foot, 0.0)) + volume


## 消费并清空本次结算产生的高位溢流倾泻记录（H-Edge 脚格 -> 溢流格体积）。
func consume_overflow_spills() -> Dictionary:
	var result := _pending_overflow_pours.duplicate()
	_pending_overflow_pours.clear()
	return result


func clear_overflow_spills() -> void:
	_pending_overflow_pours.clear()


## 将分舱按液面连通关系划分为独立水盆：
## - 有水格经水平 open V-Edge、同层顶空（intra-deck）及双向有水的层间 open H-Edge 连通为一个有水水盆；
## - 未被淹没的干燥楼层/隔墙分舱按同层水平+层内上下独立成干燥水盆，绝不跨层合并为飘出视野的干舱标签。
func _rebuild_basins(room: Compartment) -> void:
	room.basins.clear()
	room.cell_basin_index.clear()
	if room.cells.is_empty():
		return

	var wet_set: Dictionary = {}
	for c in room.cells:
		if float(room.cell_fills.get(c, 0.0)) > WATER_EPS:
			wet_set[c] = true

	var visited: Dictionary = {}
	var raw_basins: Array[WaterBasin] = []

	# 1) 先构建全部有水水盆（仅走液面连通路径，不跨干桥）。
	for start: Vector2i in room.cells:
		if not wet_set.has(start) or visited.has(start):
			continue
		var basin := WaterBasin.new()
		basin.compartment_id = room.id
		var queue: Array[Vector2i] = [start]
		visited[start] = true
		var head := 0
		while head < queue.size():
			var cur: Vector2i = queue[head]
			head += 1
			basin.cells.append(cur)
			if wet_set.has(cur):
				basin.wet_cells.append(cur)
			var cur_deck: int = _grid.deck_index(cur.y)
			var cur_wet: bool = wet_set.has(cur)
			for offset: Vector2i in M2DeckOps.NEIGHBOR_OFFSETS:
				var nxt: Vector2i = cur + offset
				if visited.has(nxt) or _cell_index.get(nxt, -1) != room.id or not _water_connected(cur, nxt):
					continue
				var nxt_wet: bool = wet_set.has(nxt)
				var same_deck: bool = _grid.deck_index(nxt.y) == cur_deck
				var connected: bool = false
				if cur.y == nxt.y:
					connected = cur_wet or nxt_wet
				elif same_deck:
					connected = cur_wet or nxt_wet
				else:
					# 层间 open H-Edge：仅当上下两格均实际有水时才属于同一液面连通水体。
					connected = cur_wet and nxt_wet
				if connected:
					visited[nxt] = true
					queue.append(nxt)
		_finalize_basin_geometry(basin, room.cell_fills, true)
		raw_basins.append(basin)

	# 2) 其余干燥格按同层（水平 open V-Edge + 层内上下）划分为独立的干舱房间标注。
	for start: Vector2i in room.cells:
		if visited.has(start):
			continue
		var dry_basin := WaterBasin.new()
		dry_basin.compartment_id = room.id
		var start_deck: int = _grid.deck_index(start.y)
		var queue: Array[Vector2i] = [start]
		visited[start] = true
		var head := 0
		while head < queue.size():
			var cur: Vector2i = queue[head]
			head += 1
			dry_basin.cells.append(cur)
			for offset: Vector2i in M2DeckOps.NEIGHBOR_OFFSETS:
				var nxt: Vector2i = cur + offset
				if visited.has(nxt) or _cell_index.get(nxt, -1) != room.id or not _water_connected(cur, nxt):
					continue
				if _grid.deck_index(nxt.y) != start_deck:
					continue
				visited[nxt] = true
				queue.append(nxt)
		_finalize_basin_geometry(dry_basin, room.cell_fills, false)
		raw_basins.append(dry_basin)

	# 确定性排序：有水水盆在前（低楼层优先、左侧优先），干舱在后（低楼层优先、左侧优先）。
	raw_basins.sort_custom(func(a: WaterBasin, b: WaterBasin) -> bool:
		var a_wet: bool = not a.wet_cells.is_empty()
		var b_wet: bool = not b.wet_cells.is_empty()
		if a_wet != b_wet:
			return a_wet
		if a.max_row != b.max_row:
			return a.max_row > b.max_row
		var a_min_x: int = a.cells[0].x if not a.cells.is_empty() else 0
		var b_min_x: int = b.cells[0].x if not b.cells.is_empty() else 0
		if a_min_x != b_min_x:
			return a_min_x < b_min_x
		return a.min_row > b.min_row
	)

	for i: int in range(raw_basins.size()):
		var b: WaterBasin = raw_basins[i]
		b.basin_index = i
		b.id = room.id * 1000 + i
		room.basins.append(b)
		for c: Vector2i in b.cells:
			room.cell_basin_index[c] = i

	# 物理水盆与显示分组职责分离：角标归属单独构建，绝不反向影响水体结算。
	_build_water_display_groups(room)


# —— 唯一百分比角标的只读显示分组 ——
## 三个层次职责分离：Compartment（水密拓扑/供电/数值）、WaterBasin（物理液面/重力/溢流）、
## WaterDisplayGroup（UI 角标归属，只读，绝不参与物理结算）。
## 归并规则：同层房间按真实水密边划分（家具/承重柱/平台/龙骨柱一律不切分显示房间）；
## 湿盆优先吸收所属房间干格；上下打通且仅有一个低盆归属的干燥扩展层归入该盆；
## 多层全干竖井只保留一个 0%；倒 U 干桥作为共享连接空间，绝不借此合并左右独立水盆。

func get_water_display_groups() -> Array[WaterDisplayGroup]:
	var result: Array[WaterDisplayGroup] = []
	for room in _compartments:
		for group in room.display_groups:
			result.append(group)
	return result


func _build_water_display_groups(room: Compartment) -> void:
	room.display_groups.clear()
	if _grid == null or room.cells.is_empty():
		return
	var same_floor_rooms := _collect_same_floor_display_rooms(room)
	# 房间 -> 覆盖它的湿盆集合（含湿格的同层房间必然整体属于唯一湿盆）。
	var absorbed_by: Dictionary = {}
	var dry_room_indices: Array[int] = []
	for ri: int in range(same_floor_rooms.size()):
		var cells: Array = same_floor_rooms[ri]
		var owning_basin: WaterBasin = null
		for c_var: Variant in cells:
			var c: Vector2i = c_var as Vector2i
			if float(room.cell_fills.get(c, 0.0)) > WATER_EPS:
				var wet_basin: WaterBasin = room.get_basin_at(c)
				if wet_basin != null:
					owning_basin = wet_basin
					break
		if owning_basin == null:
			# 规则三：上层全干且仅有一个可重力到达的下方归属水盆时，干燥扩展层归入该盆，不额外生成 0%；
			# 可达低盆 >= 2 的倒 U 干桥与完全无低盆的纯干竖井保持独立干燥显示组。
			var reachable := _reachable_wet_basins_from_room(room, cells)
			if reachable.size() == 1:
				owning_basin = reachable[0]
		if owning_basin != null:
			absorbed_by[ri] = owning_basin
		else:
			dry_room_indices.append(ri)

	# 有水显示组：湿盆本体 + 唯一归属它的干燥扩展层。
	var wet_groups: Array[WaterDisplayGroup] = []
	var basin_groups: Dictionary = {}
	for basin: WaterBasin in room.basins:
		if basin.wet_cells.is_empty():
			continue
		var group := WaterDisplayGroup.new()
		group.compartment_id = room.id
		for c: Vector2i in basin.cells:
			group.cells.append(c)
		basin_groups[basin] = group
		wet_groups.append(group)
	for ri: int in range(same_floor_rooms.size()):
		if not absorbed_by.has(ri):
			continue
		var owner: WaterBasin = absorbed_by[ri]
		var target_group: WaterDisplayGroup = basin_groups.get(owner, null) as WaterDisplayGroup
		if target_group == null:
			continue
		for c_var: Variant in same_floor_rooms[ri]:
			var c: Vector2i = c_var as Vector2i
			if not target_group.cells.has(c):
				target_group.cells.append(c)

	# 干燥显示组：无湿盆归属的同层房间。按真实 open H-Edge 竖向合并为同一竖向空间（只保留一个 0%）。
	var dry_rooms: Array[Array] = []
	for ri: int in dry_room_indices:
		if absorbed_by.has(ri):
			continue
		dry_rooms.append(same_floor_rooms[ri])
	var dry_merged := _merge_dry_rooms_into_groups(room, dry_rooms)

	var final_groups: Array[WaterDisplayGroup] = []
	final_groups.append_array(wet_groups)
	final_groups.append_array(dry_merged)
	for group: WaterDisplayGroup in final_groups:
		_finalize_display_group(group, room)
	final_groups.sort_custom(func(a: WaterDisplayGroup, b: WaterDisplayGroup) -> bool:
		var a_wet: bool = not a.wet_cells.is_empty()
		var b_wet: bool = not b.wet_cells.is_empty()
		if a_wet != b_wet:
			return a_wet
		var a_max_y: int = a.cells[0].y if not a.cells.is_empty() else 0
		var b_max_y: int = b.cells[0].y if not b.cells.is_empty() else 0
		if a_max_y != b_max_y:
			return a_max_y > b_max_y
		var a_min_x: int = a.cells[0].x if not a.cells.is_empty() else 0
		var b_min_x: int = b.cells[0].x if not b.cells.is_empty() else 0
		return a_min_x < b_min_x)
	room.display_groups = final_groups


## 同层显示房间：仅按真实水密 V-Edge / 阻水方块切分；家具占格、通行阻挡、承重属性、
## 视觉龙骨柱与透水平台一律不切分显示房间，也绝不按具体家具 ID 判定例外。
func _collect_same_floor_display_rooms(room: Compartment) -> Array[Array]:
	var rooms: Array[Array] = []
	if _grid == null:
		return rooms
	var deck_set: Dictionary = {}
	for c: Vector2i in room.cells:
		deck_set[_grid.deck_index(c.y)] = true
	var deck_keys: Array[int] = []
	for d_var: Variant in deck_set.keys():
		deck_keys.append(int(d_var))
	deck_keys.sort()
	var visited: Dictionary = {}
	for deck: int in deck_keys:
		for y_var: Variant in room.rows.keys():
			var row_y: int = int(y_var)
			if _grid.deck_index(row_y) != deck:
				continue
			for start_var: Variant in (room.rows[y_var] as Array):
				var start := start_var as Vector2i
				if visited.has(start):
					continue
				var cells: Array[Vector2i] = []
				var queue: Array[Vector2i] = [start]
				visited[start] = true
				var head := 0
				while head < queue.size():
					var cur: Vector2i = queue[head]
					head += 1
					cells.append(cur)
					for offset: Vector2i in M2DeckOps.NEIGHBOR_OFFSETS:
						var nxt: Vector2i = cur + offset
						if visited.has(nxt) or int(_cell_index.get(nxt, -1)) != room.id:
							continue
						if _grid.deck_index(nxt.y) != deck:
							continue
						if not _water_connected(cur, nxt):
							continue
						visited[nxt] = true
						queue.append(nxt)
				cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
					return a.y > b.y if a.y != b.y else a.x < b.x)
				rooms.append(cells)
	return rooms


## 干燥同层房间归并：仅当上下房间经真实 open H-Edge 相连时合并为一个竖向显示空间。
func _merge_dry_rooms_into_groups(room: Compartment, dry_rooms: Array[Array]) -> Array[WaterDisplayGroup]:
	var groups: Array[WaterDisplayGroup] = []
	var remaining: Array[Array] = []
	for cells: Array in dry_rooms:
		remaining.append(cells)
	while not remaining.is_empty():
		var merged: Array[Vector2i] = []
		for c_var: Variant in remaining[0]:
			var c: Vector2i = c_var as Vector2i
			merged.append(c)
		remaining.remove_at(0)
		var grew := true
		while grew:
			grew = false
			for idx: int in range(remaining.size()):
				if _dry_rooms_vertically_linked(room, merged, remaining[idx]):
					for c_var: Variant in remaining[idx]:
						var c: Vector2i = c_var as Vector2i
						if not merged.has(c):
							merged.append(c)
					remaining.remove_at(idx)
					grew = true
					break
		var group := WaterDisplayGroup.new()
		group.compartment_id = room.id
		group.cells = merged
		groups.append(group)
	return groups


## 两个干燥区域之间是否存在直接相连的真实 open H-Edge（方向无关：merged 在上或在下均可合并）。
func _dry_rooms_vertically_linked(room: Compartment, merged: Array[Vector2i], other: Array) -> bool:
	for upper_var: Variant in merged:
		var upper: Vector2i = upper_var as Vector2i
		for lower_var: Variant in other:
			var lower: Vector2i = lower_var as Vector2i
			if lower == upper + Vector2i.DOWN and _is_open_water_drop(upper):
				return true
			if upper == lower + Vector2i.DOWN and _is_open_water_drop(lower):
				return true
	return false


## 从一个干燥同层房间出发，仅沿 DOWN / LEFT / RIGHT 合法水路（跨层必须经合法 open H-Edge）
## 收集可重力到达的独立有水水盆集合（确定性升序去重）。
## 存在多个不同低盆时该房间视为共享连接空间，绝不归并任何一方的显示组。
func _reachable_wet_basins_from_room(room: Compartment, cells: Array) -> Array[WaterBasin]:
	var found: Array[WaterBasin] = []
	var seen: Dictionary = {}
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = []
	for v: Variant in cells:
		var c: Vector2i = v as Vector2i
		visited[c] = true
		queue.append(c)
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for offset: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var nxt: Vector2i = cur + offset
			if visited.has(nxt) or int(_cell_index.get(nxt, -1)) != room.id:
				continue
			if not _water_connected(cur, nxt):
				continue
			if offset == Vector2i.DOWN and _grid.deck_index(cur.y) != _grid.deck_index(nxt.y) \
					and not _is_open_water_drop(cur):
				continue
			visited[nxt] = true
			var basin: WaterBasin = room.get_basin_at(nxt)
			if basin != null and not basin.wet_cells.is_empty():
				if not seen.has(basin.id):
					seen[basin.id] = true
					found.append(basin)
				continue
			queue.append(nxt)
	found.sort_custom(func(a: WaterBasin, b: WaterBasin) -> bool: return a.id < b.id)
	return found


## 汇总显示组几何、容量与百分比：volume 为组内真实填充量之和，capacity 为唯一归属的有效舱格容量。
func _finalize_display_group(group: WaterDisplayGroup, room: Compartment) -> void:
	group.cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y > b.y if a.y != b.y else a.x < b.x)
	group.wet_cells.clear()
	group.floor_indices.clear()
	group.volume = 0.0
	group.capacity = float(group.cells.size())
	for c: Vector2i in group.cells:
		var f: float = float(room.cell_fills.get(c, 0.0))
		if f > WATER_EPS:
			group.wet_cells.append(c)
			group.volume += f
		var deck: int = _grid.deck_index(c.y) if _grid != null else -1
		if deck >= 0 and not group.floor_indices.has(deck):
			group.floor_indices.append(deck)
	group.floor_indices.sort()
	group.wet_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y > b.y if a.y != b.y else a.x < b.x)
	if group.capacity <= 0.0:
		group.level = 0.0
	else:
		group.level = clampf(100.0 * group.volume / group.capacity, 0.0, 100.0)
	group.key = _display_group_key(room, group.cells)


## 显示身份使用确定性的成员格签名 + 稳定代表格构造；合法合并或拆分导致成员变化时旧身份直接失效。
func _display_group_key(room: Compartment, cells: Array[Vector2i]) -> String:
	if cells.is_empty():
		return "%d|empty" % room.id
	var first: Vector2i = cells[0]
	var last: Vector2i = cells[cells.size() - 1]
	var sig: int = 0
	for c: Vector2i in cells:
		sig = (sig * 31 + c.y * 131 + c.x * 17 + room.id) % 2147483647
	return "%d|%s|%s|%d|%d" % [room.id, str(first), str(last), cells.size(), sig]


func _finalize_basin_geometry(basin: WaterBasin, cell_fills: Dictionary, is_wet: bool) -> void:
	basin.cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y > b.y if a.y != b.y else a.x < b.x)
	basin.wet_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y > b.y if a.y != b.y else a.x < b.x)
	basin.rows.clear()
	basin.min_row = 999999
	basin.max_row = -999999
	basin.volume = 0.0
	basin.min_wet_row = 999999
	basin.max_wet_row = -999999
	for c: Vector2i in basin.cells:
		if not basin.rows.has(c.y):
			basin.rows[c.y] = []
		(basin.rows[c.y] as Array).append(c)
		basin.min_row = mini(basin.min_row, c.y)
		basin.max_row = maxi(basin.max_row, c.y)
		var f: float = float(cell_fills.get(c, 0.0))
		if f > WATER_EPS:
			basin.volume += f
			basin.min_wet_row = mini(basin.min_wet_row, c.y)
			basin.max_wet_row = maxi(basin.max_wet_row, c.y)
	var row_keys: Array[int] = []
	for y_var: Variant in basin.rows.keys():
		row_keys.append(int(y_var))
	row_keys.sort()
	row_keys.reverse()
	basin.bottom_up = row_keys
	if is_wet and not basin.cells.is_empty():
		basin.level = clampf(100.0 * basin.volume / float(basin.cells.size()), 0.0, 100.0)
	else:
		basin.level = 0.0


func _water_connected(a: Vector2i, b: Vector2i) -> bool:
	if not _ops.is_built_column_at(a) or not _ops.is_built_column_at(b) or _grid.blocks_water_at(a) or _grid.blocks_water_at(b):
		return false
	var edge := _ops.edge_card_between(a, b)
	return edge == null or not edge.blocks_water


func _append_cell(room: Compartment, cell: Vector2i) -> void:
	_cell_index[cell] = room.id
	room.cells.append(cell)
	if not room.rows.has(cell.y):
		room.rows[cell.y] = []
	room.rows[cell.y].append(cell)


func add_cell_volume(cell: Vector2i, volume: float) -> void:
	var room := get_compartment_at(cell)
	if room != null and volume > 0.0:
		_add_settled_volume(room, volume, cell)
		_publish_flood()


func _deck_index_at_row(row: int) -> int:
	if _ops == null:
		return -1
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(row)
	if deck == null:
		return -1
	return deck.index


## 收集分舱内全部抽水泵占格起点并按确定性规则排序：
## 网格纵坐标 y 向下增大，故优先最底层/更深楼层（y 更大），同层按 x 较小者优先。
func _collect_sorted_pump_cells(compartment: Compartment, ignore_occupant_id: int = -1) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in compartment.cells:
		for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
			if occupant.id == ignore_occupant_id:
				continue
			if _has_device_trait(occupant, PUMP_TRAIT):
				if not cells.has(occupant.origin):
					cells.append(occupant.origin)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y > b.y
		return a.x < b.x
	)
	return cells


func _count_pumps(compartment: Compartment, ignore_occupant_id: int = -1) -> int:
	return _collect_sorted_pump_cells(compartment, ignore_occupant_id).size()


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
var _crew_breaker_owner_id: int = 0
var _crew_breaker_owner_key: String = ""
var _crew_breaker_owner_cell: Vector2i = Vector2i(-1, -1)
var _crew_step_id: int = 0
var _crew_step_lock_key: String = ""
var _crew_step_explicit: bool = false
## 第 19 棒：原位搬移的电路/跳闸状态迁移暂存（capture_move_migration → _refresh_breaker_cells 落位）。
var _pending_move_migration: Dictionary = {}


## 第 19 棒：把旧坐标上的电路状态与跳闸延时/复位进度迁到新坐标。
## 在 grid.relayout_occupant() 之后、grid_changed.emit() 之前调用；随后重建拓扑时在 _refresh_breaker_cells() 内落位。
func capture_move_migration(from_origin: Vector2i, to_origin: Vector2i) -> void:
	if from_origin == to_origin or _grid == null:
		return
	refresh_power_distribution_if_dirty()
	var had_from: bool = _circuits.has(from_origin)
	var state: float = circuit_state(from_origin) if had_from else 0.0
	_pending_move_migration = {
		"from": from_origin,
		"to": to_origin,
		"had_from": had_from,
		"fault": state if (had_from and state < 0.0) else 0.0,
		"protection": state if (had_from and state > 0.0) else 0.0,
		"timer": float(_trip_delay_timers.get(from_origin, 0.0)),
		"step": int(_trip_delay_decrement_step.get(from_origin, 0)),
		"was_target": _target == from_origin,
		"was_crew_target": _crew_target == from_origin,
	}


## 第 19 棒：丢弃尚未落位的搬移迁移暂存（搬移失败回滚 / 取消时调用）。
func clear_move_migration() -> void:
	_pending_move_migration = {}


## 第 19 棒：把暂存的电路/跳闸状态落到搬移后的新坐标（仅对新坐标仍是电源/负载时生效，不覆盖其他实例）。
func _apply_pending_move_migration() -> void:
	if _pending_move_migration.is_empty():
		return
	var data: Dictionary = _pending_move_migration
	_pending_move_migration = {}
	var from_cell: Vector2i = data.get("from", Vector2i(-1, -1))
	var to_cell: Vector2i = data.get("to", Vector2i(-1, -1))
	if _grid == null or (_grid.get_occupant_id_at(to_cell) == GridModel.NO_OCCUPANT):
		return
	if not _sources.has(to_cell) and not _loads.has(to_cell):
		return
	_circuits.erase(from_cell)
	var fault: float = float(data.get("fault", 0.0))
	var protection: float = float(data.get("protection", 0.0))
	if fault < 0.0:
		_circuits[to_cell] = fault
	elif protection > 0.0:
		_circuits[to_cell] = protection
		_trip_delay_timers[to_cell] = float(data.get("timer", 0.0))
		_trip_delay_decrement_step[to_cell] = int(data.get("step", 0))
	if bool(data.get("was_target", false)):
		_target = to_cell
	if bool(data.get("was_crew_target", false)):
		_crew_target = to_cell


func bind_catalog(catalog: Dictionary) -> void:
	_catalog = catalog
	rebuild_topology()


func _refresh_breaker_cells() -> void:
	# 设备/拓扑变化时彻底清空跳闸延时记录，避免已移除或失去供电设备的残留计时。
	_trip_delay_timers.clear()
	_trip_delay_decrement_step.clear()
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
	_apply_pending_move_migration()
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


## 只读查询：指定格当前是否落入任一台运行中电源的供电范围矩形内（按需刷新配电缓存；含空放置格的几何覆盖）。
func is_cell_power_covered(cell: Vector2i) -> bool:
	refresh_power_distribution_if_dirty()
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	if _deck_index_at_row(cell.y) < 0:
		return false
	for p: Vector2i in _breaker_cells:
		if circuit_state(p) < 0:
			continue
		var card: BlockDefinition = _sources.get(p, null) as BlockDefinition
		if card == null:
			continue
		if power_bounds(p, card).has_point(cell):
			return true
	return false


func power_bounds(cell: Vector2i, card: BlockDefinition) -> Rect2i:
	var index := _deck_index_at_row(cell.y)
	if index < 0 or _grid == null:
		return Rect2i()
	var bonus: float = local_stat(cell, String(STAT_POWER_RANGE_X_BONUS), 0.0)
	if not is_finite(bonus):
		bonus = 0.0
	var range_x: int = clampi(card.power_range_x + roundi(bonus), 0, _grid.width)
	var decks := _ops.get_decks()
	var top: int = decks[mini(index + card.power_range_y, decks.size() - 1)].window_row
	var bottom: int = decks[maxi(index - card.power_range_y, 0)].floor_row
	return Rect2i(cell.x - range_x, top, 2 * range_x + 1, bottom - top + 1).intersection(_grid.get_full_bounds())


## 只读查询：某格所属甲板楼层索引；不在合法楼层返回 -1。
func get_cell_deck_index(cell: Vector2i) -> int:
	return _deck_index_at_row(cell.y)


## 楼层作用域修饰器键：stat@deck:<idx>（与全船 stat、分舱 stat:<id> 严格分层互不复制）。
static func floor_stat_key(stat_key: StringName, deck_index: int) -> StringName:
	return StringName("%s@deck:%d" % [String(stat_key), deck_index])


func drain_all() -> void:
	_pending_raw = 0.0
	clear_overflow_spills()
	clear_water_transfers()
	for compartment: Compartment in _compartments:
		compartment.cell_fills = {}
		compartment.level = 0.0
		_rebuild_basins(compartment)
	_reset_water_ledger()
	_publish_flood()


func _distribute() -> void:
	_power_distribution_dirty = false
	_supply.clear()
	_covered.clear()
	_is_power_tripped = not get_fault_cells().is_empty()
	_prune_trip_delay_timers()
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
		var capacity_bonus: float = local_stat(p, String(STAT_POWER_CAPACITY_BONUS), 0.0)
		if not is_finite(capacity_bonus):
			capacity_bonus = 0.0
		var remaining: int = maxi(1, card.power_capacity + roundi(capacity_bonus))
		for cell in candidates:
			var load_card: BlockDefinition = _loads[cell]
			if load_card.power_draw <= remaining:
				_supply[cell] = p
				remaining -= load_card.power_draw


## 清除失效电源/已恢复通路对应的跳闸延时记录（不触碰 _circuits）。
func _prune_trip_delay_timers() -> void:
	if _trip_delay_timers.is_empty():
		return
	for key_var: Variant in _trip_delay_timers.keys():
		var key: Vector2i = key_var as Vector2i
		if not _sources.has(key) or circuit_state(key) != 0:
			_clear_trip_delay(key)


func get_surge_candidates() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for p: Vector2i in _breaker_cells:
		if circuit_state(p) == 0:
			cells.append(p)
	return cells


func trip_source(cell: Vector2i) -> bool:
	if _phase == GameCycle.Phase.SUMMARY or not get_surge_candidates().has(cell):
		return false
	# 雷暴浪涌绕过跳闸延时缓冲，直接走统一故障提交入口（可被每日自动复位接住）。
	_clear_trip_delay(cell)
	var cells: Array[Vector2i] = [cell]
	var result: Dictionary = _commit_fault_batch(cells, SURGE_FAULT)
	if not bool(result.get("committed", false)):
		return false
	if bool(result.get("auto_reset", false)):
		return true
	_distribute()
	EventBus.breaker_tripped.emit()
	EventBus.flood_updated.emit(get_max_level(), true)
	return true


## 按原格子比例把旧分舱的水量迁到新分舱：水量既不凭空消失也不翻倍。
## 只读查询：网格模型引用（供天气等只读系统做方位判断，不暴露写接口）。
func get_grid() -> GridModel:
	return _grid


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


## 公共只读分舱映射：室内格与舷窗格统一复用真实水务分舱解析（跨层贯通舱为同一对象）。
func resolve_compartment_for_cell(cell: Vector2i) -> Compartment:
	return _resolve_window_compartment(cell)


func get_compartment_id_for_cell(cell: Vector2i) -> int:
	var comp := resolve_compartment_for_cell(cell)
	return comp.id if comp != null else -1


## 按真实供电范围与容量规则预览负载供电归属（纯局部字典，不改运行态 _supply/_circuits）。
func _preview_supply_map(source_circuit_override: Dictionary = {}) -> Dictionary:
	var supply: Dictionary = {}
	var covered: Dictionary = {}
	for p: Vector2i in _breaker_cells:
		var state := float(source_circuit_override.get(p, circuit_state(p)))
		if state < 0.0:
			continue
		var card: BlockDefinition = _sources.get(p, null)
		if card == null:
			continue
		var floor_id := _deck_index_at_row(p.y)
		var bounds := power_bounds(p, card)
		var candidates: Array[Vector2i] = []
		for b: Vector2i in _loads:
			if supply.has(b) or float(source_circuit_override.get(b, circuit_state(b))) < 0.0 or _redundant_pump_cells.has(b):
				continue
			if bounds.has_point(b) and _deck_index_at_row(b.y) >= 0:
				candidates.append(b)
				covered[b] = true
		candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := absi(_deck_index_at_row(a.y) - floor_id)
			var db := absi(_deck_index_at_row(b.y) - floor_id)
			if da != db:
				return da < db
			if absi(a.x - p.x) != absi(b.x - p.x):
				return absi(a.x - p.x) < absi(b.x - p.x)
			return a.y < b.y if a.y != b.y else a.x < b.x)
		var capacity_bonus := local_stat(p, String(STAT_POWER_CAPACITY_BONUS), 0.0)
		if not is_finite(capacity_bonus):
			capacity_bonus = 0.0
		var remaining: int = maxi(1, card.power_capacity + roundi(capacity_bonus))
		for cell: Vector2i in candidates:
			var load_card: BlockDefinition = _loads[cell]
			if load_card.power_draw <= remaining:
				supply[cell] = p
				remaining -= load_card.power_draw
	return supply


## 真实供电故障影响查询：基于配电容量/覆盖模拟差分，绝不按距离猜测电源归属。
## 真实供电故障影响查询：区分“已有备电仅切换供电来源”与“原本断电、恢复后真实新增有效泵排水”。
func get_power_fault_impact(source_cell: Vector2i) -> Dictionary:
	refresh_power_distribution_if_dirty()
	var out := {
		"source_cell": source_cell, "loads": [], "pumps": [], "has_affected_drain": false,
		"newly_powered_pumps": [], "already_powered_switch_pumps": [], "drain_delta_pct_s": 0.0,
		"compartment_ids": [], "level": 0.0, "passive_rate": 0.0,
	}
	if not _sources.has(source_cell):
		return out
	var cur_map := _supply.duplicate()
	var affected: Array[Vector2i] = []
	var delta_map: Dictionary = {}
	var restoring := circuit_state(source_cell) < 0.0
	if restoring:
		delta_map = _preview_supply_map({source_cell: 0.0})
		for l_var: Variant in delta_map.keys():
			var l: Vector2i = l_var as Vector2i
			if delta_map.get(l) != cur_map.get(l) and cur_map.get(l) != source_cell:
				affected.append(l)
	else:
		delta_map = _preview_supply_map({source_cell: -1.0})
		for l_var2: Variant in cur_map.keys():
			var l2: Vector2i = l_var2 as Vector2i
			if cur_map.get(l2) == source_cell and delta_map.get(l2) != source_cell:
				affected.append(l2)
	affected.sort()
	var pump_cells: Array[Vector2i] = []
	var switched_pumps: Array[Vector2i] = []
	var comp_ids: Array[int] = []
	var max_l := 0.0
	var max_r := 0.0
	var drain_delta := 0.0
	for load_c: Vector2i in affected:
		var card: BlockDefinition = _loads.get(load_c, null)
		var is_pump: bool = card != null and card.traits.has(PUMP_TRAIT) and not _redundant_pump_cells.has(load_c)
		if is_pump:
			var powered_now: bool = cur_map.has(load_c) and float(_circuits.get(load_c, 0.0)) >= 0.0
			var powered_after: bool = delta_map.has(load_c) and float(_circuits.get(load_c, 0.0)) >= 0.0
			if restoring and powered_after and not powered_now:
				pump_cells.append(load_c)
				drain_delta += maxf(get_value("pump_drain_rate"), 0.0) * (card.pump_rate_mult if card != null else 1.0)
			elif restoring and powered_after and powered_now and cur_map.get(load_c) != source_cell:
				switched_pumps.append(load_c)
			elif not restoring and powered_now and not powered_after:
				pump_cells.append(load_c)
				drain_delta -= maxf(get_value("pump_drain_rate"), 0.0) * (card.pump_rate_mult if card != null else 1.0)
		var comp := get_compartment_at(load_c)
		if comp != null and not comp_ids.has(comp.id):
			comp_ids.append(comp.id)
	if pump_cells.is_empty() and switched_pumps.is_empty() and affected.is_empty():
		var src_comp := get_compartment_at(source_cell)
		if src_comp != null and not comp_ids.has(src_comp.id):
			comp_ids.append(src_comp.id)
	var metric_comps: Array[int] = []
	for pc: Vector2i in pump_cells:
		var pc_room := get_compartment_at(pc)
		if pc_room != null and not metric_comps.has(pc_room.id):
			metric_comps.append(pc_room.id)
	for mcid: int in metric_comps:
		if not comp_ids.has(mcid):
			comp_ids.append(mcid)
	var rate_room_ids: Array = metric_comps if not metric_comps.is_empty() else comp_ids
	for room_id: int in rate_room_ids:
		var r_room := get_compartment_by_id(int(room_id))
		if r_room != null:
			max_l = maxf(max_l, r_room.level)
			max_r = maxf(max_r, get_compartment_passive_net_rate(r_room.id))
	comp_ids.sort()
	pump_cells.sort()
	switched_pumps.sort()
	out["loads"] = affected
	out["pumps"] = pump_cells
	out["newly_powered_pumps"] = pump_cells if restoring else []
	out["already_powered_switch_pumps"] = switched_pumps
	out["drain_delta_pct_s"] = drain_delta
	out["has_affected_drain"] = not pump_cells.is_empty() and absf(drain_delta) > 0.00001
	out["compartment_ids"] = comp_ids
	out["level"] = max_l
	out["passive_rate"] = max_r
	return out

## 分舱原始进水与生效泵排水的未截断压力对照（用于满舱时被净速率截零掩盖的持续高压）。
func get_compartment_raw_pressure_info(compartment_id: int) -> Dictionary:
	var room := get_compartment_by_id(compartment_id)
	if room == null:
		return {"level": 0.0, "raw_inflow_vol_s": 0.0, "pump_drain_vol_s": 0.0, "full_pressure": false, "passive_net_pct_s": 0.0}
	var pr := _passive_vol_rates(room)
	var in_vol_s := float(pr.get("in_vol", 0.0))
	var pump_vol_s := float(pr.get("pump_vol", 0.0))
	return {
		"level": room.level,
		"raw_inflow_vol_s": in_vol_s,
		"pump_drain_vol_s": pump_vol_s,
		"full_pressure": room.level >= 99.9 and in_vol_s > pump_vol_s + 0.00001,
		"passive_net_pct_s": get_compartment_passive_net_rate(compartment_id),
	}
func get_faults_affecting_compartment(compartment_id: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for f: Vector2i in get_fault_cells():
		var impact := get_power_fault_impact(f)
		if (impact.get("compartment_ids", []) as Array).has(compartment_id):
			out.append(f)
	out.sort()
	return out


## 某一格所在分舱的水位百分比；不属于任何分舱返回 0.0。
func get_level_at(cell: Vector2i) -> float:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return 0.0
	return compartment.level


## 全船最高分舱水位（%）。
func is_cell_wet(cell: Vector2i) -> bool:
	var room := get_compartment_at(cell)
	if room == null:
		return false
	return float(room.cell_fills.get(cell, 0.0)) > WATER_EPS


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
func get_compartment_pump_count_at(cell: Vector2i, ignore_occupant_id: int = -1) -> int:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null or _grid == null:
		return 0
	return _count_pumps(compartment, ignore_occupant_id)


## 目标格所在水密分舱是否已安装抽水泵（单分舱限装 1 台校验用）。
func has_pump_in_compartment_at(cell: Vector2i, ignore_occupant_id: int = -1) -> bool:
	return get_compartment_pump_count_at(cell, ignore_occupant_id) >= 1


## 第 19 棒：搬移预览用——忽略正在搬移的指定占位实例后，目标格所在分舱是否已装泵。
func has_pump_in_compartment_at_excluding(cell: Vector2i, ignore_occupant_id: int) -> bool:
	return get_compartment_pump_count_at(cell, ignore_occupant_id) >= 1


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
	if source_id == &"difficulty" and stat_key == STAT_LEAK_INFLOW_RATE and op == ModifierStack.Op.MULT:
		_difficulty_leak_rate_mult = maxf(1.0 + value, 0.01)
	if changed:
		mark_power_distribution_dirty()
	if changed and _grid != null:
		_publish_flood()
	return changed


## 移除指定 (source_id, stat_key) 的水电数值修饰器。
func remove_stat_modifier(source_id: StringName, stat_key: StringName) -> bool:
	var removed: bool = _stat_modifiers.remove_modifier(source_id, stat_key)
	if source_id == &"difficulty" and stat_key == STAT_LEAK_INFLOW_RATE:
		_difficulty_leak_rate_mult = 1.0
	if removed:
		mark_power_distribution_dirty()
	if removed and _grid != null:
		_publish_flood()
	return removed


## 移除指定 source_id 注册的全部水电数值修饰器。
func remove_stat_modifiers_by_source(source_id: StringName) -> int:
	var removed: int = _stat_modifiers.remove_source(source_id)
	if source_id == &"difficulty":
		_difficulty_leak_rate_mult = 1.0
	if removed > 0:
		mark_power_distribution_dirty()
	if removed > 0 and _grid != null:
		_publish_flood()
	return removed


## 设置当前天气卡带注入的跳闸阈值硬上限（<= 0.0 表示使用常规上限 80.0%）。
func set_weather_power_trip_cap_pct(cap_pct: float) -> void:
	var clamped: float = clampf(cap_pct, MIN_POWER_TRIP_THRESHOLD_PCT, MAX_POWER_TRIP_THRESHOLD_PCT) if cap_pct > 0.0 else 0.0
	if is_equal_approx(_weather_power_trip_cap_pct, clamped):
		return
	_weather_power_trip_cap_pct = clamped
	mark_power_distribution_dirty()
	if _grid != null:
		_publish_flood()


## 设置雷暴激活状态（兼容接口：雷暴期间跳闸阈值强制封顶 60.0%）。
func set_thunderstorm_active(active: bool) -> void:
	set_weather_power_trip_cap_pct(MAX_THUNDERSTORM_POWER_TRIP_THRESHOLD_PCT if active else 0.0)


func is_thunderstorm_active() -> bool:
	return (_weather_power_trip_cap_pct > 0.0 and _weather_power_trip_cap_pct <= MAX_THUNDERSTORM_POWER_TRIP_THRESHOLD_PCT) or _stat_modifiers.has_modifier(&"weather:thunderstorm:0", STAT_POWER_TRIP_THRESHOLD_PCT)


func get_power_trip_threshold_cap_pct() -> float:
	if _weather_power_trip_cap_pct > 0.0:
		return minf(MAX_POWER_TRIP_THRESHOLD_PCT, _weather_power_trip_cap_pct)
	if _stat_modifiers.has_modifier(&"weather:thunderstorm:0", STAT_POWER_TRIP_THRESHOLD_PCT):
		return MAX_THUNDERSTORM_POWER_TRIP_THRESHOLD_PCT
	return MAX_POWER_TRIP_THRESHOLD_PCT


## 只读查询：破洞漏水速率下限（%/s），相对当前难度基础漏水速率最多减漏 45%（下限 0.55×）。
func get_min_effective_leak_inflow_rate() -> float:
	return maxf(MIN_LEAK_INFLOW_RATE, get_value("hole_leak_rate") * _difficulty_leak_rate_mult * MIN_LEAK_INFLOW_MULT)


## 只读查询：全船级属性经 ModifierStack 求值（base 默认 0.0）。
func get_stat(stat_key: Variant, base: float = 0.0) -> float:
	var key_name: StringName = stat_key if stat_key is StringName else StringName(str(stat_key))
	return _stat_modifiers.evaluate(base, key_name)


## 有效跳闸水位阈值（%）：基值来自 FLOOD_CONFIG/config，经 ModifierStack 计算并夹紧在 [20.0, 常规 80.0 / 雷暴 60.0]。
func get_effective_power_trip_threshold_pct() -> float:
	var base: float = get_value("breaker_trip_threshold")
	return clampf(
		_stat_modifiers.evaluate(base, STAT_POWER_TRIP_THRESHOLD_PCT),
		MIN_POWER_TRIP_THRESHOLD_PCT,
		get_power_trip_threshold_cap_pct()
	)


## 指定分舱的有效跳闸水位阈值（%）：在全船有效阈值之上叠加楼层与分舱级修饰器并夹紧。
## device_cell 为电源/泵实际格坐标；提供时叠加对应楼层层 stat@deck:<idx>。
func get_compartment_effective_power_trip_threshold_pct(compartment_id: int, device_cell: Vector2i = Vector2i(-1, -1)) -> float:
	var ship_eff: float = get_effective_power_trip_threshold_pct()
	if compartment_id < 0:
		return ship_eff
	var value: float = ship_eff
	if device_cell.x >= 0:
		var deck_idx: int = _deck_index_at_row(device_cell.y)
		if deck_idx >= 0:
			value = _stat_modifiers.evaluate(value, floor_stat_key(STAT_POWER_TRIP_THRESHOLD_PCT, deck_idx))
	var source: BlockDefinition = _sources.get(device_cell)
	var device_bonus := source.power_trip_threshold_bonus_pct if source != null else 0.0
	return clampf(
		_stat_modifiers.evaluate(value, power_trip_threshold_stat_key(compartment_id)) + device_bonus,
		MIN_POWER_TRIP_THRESHOLD_PCT,
		get_power_trip_threshold_cap_pct()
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
	var had_any: bool = not _furniture_stat_sources.is_empty()
	for src_id: StringName in _furniture_stat_sources:
		_stat_modifiers.remove_source(src_id)
		_pump_modifiers.remove_source(src_id)
	_furniture_stat_sources.clear()
	if had_any:
		mark_power_distribution_dirty()


var owner_present: Callable


func refresh_owner_passives() -> void:
	_refresh_furniture_passive_modifiers()
	flush_power_distribution_if_dirty()


## 寒潮湿滑/冻僵局部属性修正（cold_deck_slip 驱动，离夜统一清理，零改 crew_traits.gd）。
func set_weather_deck_chill(cfg: Dictionary) -> void:
	if cfg.is_empty() or not bool(cfg.get("active", false)):
		clear_weather_deck_chill()
		return
	_weather_deck_chill = {
		"active": true,
		"min_water_pct": clampf(float(cfg.get("min_water_pct", 0.0)), 0.0, 100.0),
		"outer_edge_always_wet": bool(cfg.get("outer_edge_always_wet", false)),
		"chill_move_mult_add": clampf(float(cfg.get("chill_move_mult_add", 0.0)), -0.60, 0.0),
		"chill_repair_sec_mult_add": clampf(float(cfg.get("chill_repair_sec_mult_add", 0.0)), 0.0, 1.0),
	}


func clear_weather_deck_chill() -> void:
	_weather_deck_chill.clear()


func get_weather_deck_chill() -> Dictionary:
	return _weather_deck_chill.duplicate(true)


## 三层属性求值：全船 stat -> 楼层 stat@deck:<idx> -> 分舱 stat:<room_id>。
## 无有效楼层跳过楼层层；无分舱仍保留楼层层；WINDOW 分舱解析保持原逻辑；不同作用域不复制到同一 stat_key。
func local_stat(cell: Vector2i, stat: String, base: float) -> float:
	var stat_name := StringName(stat)
	var value := _stat_modifiers.evaluate(base, stat_name)
	var deck_idx: int = _deck_index_at_row(cell.y)
	if deck_idx >= 0:
		value = _stat_modifiers.evaluate(value, floor_stat_key(stat_name, deck_idx))
	var room := get_compartment_at(cell)
	if room == null and _grid != null and _grid.get_cell_type(cell) == GridModel.CellType.WINDOW:
		room = _resolve_window_compartment(cell)
	if room != null:
		value = _stat_modifiers.evaluate(value, StringName("%s:%d" % [stat, room.id]))
	if _phase == GameCycle.Phase.NIGHT and bool(_weather_deck_chill.get("active", false)) and not is_flood_immune(cell):
		var outer_hit: bool = bool(_weather_deck_chill.get("outer_edge_always_wet", false)) and (is_outer_edge_cell(cell) or (room != null and is_outer_edge_compartment(room.id)))
		var water_hit: bool = room != null and room.level >= float(_weather_deck_chill.get("min_water_pct", 0.0))
		if outer_hit or water_hit:
			if stat == "crew.move_speed":
				value *= (1.0 + float(_weather_deck_chill.get("chill_move_mult_add", 0.0)))
			elif stat == "hazard.repair_seconds":
				value *= (1.0 + float(_weather_deck_chill.get("chill_repair_sec_mult_add", 0.0)))
	return value


## 通用静态条件校验：仅支持 same_floor_trait_count_gte。
func _validate_furniture_condition(condition: Dictionary) -> bool:
	if str(condition.get("type", "")) != "same_floor_trait_count_gte":
		return false
	var trait_var: Variant = condition.get("trait", null)
	if not (trait_var is String) or str(trait_var).strip_edges() == "":
		return false
	var min_var: Variant = condition.get("min", null)
	if not (min_var is int or min_var is float):
		return false
	var min_f: float = float(min_var)
	if is_nan(min_f) or is_inf(min_f) or min_f != floorf(min_f) or int(min_f) < 0:
		return false
	return true


## 静态条件判定：仅用家具实际占用层计数，不允许用 floor_radius 半径内其他楼层拼凑。
## 仅统计已建成在位且带词条的实例（允许待机泵计数），不查询 _supply / 有效泵集合 / 通电状态。
func _furniture_condition_met(condition: Dictionary, actual_decks: Array[int]) -> bool:
	if actual_decks.is_empty():
		return false
	var trait_name: String = str(condition.get("trait", "")).strip_edges()
	var min_count: int = int(float(condition.get("min", 0)))
	var counts: Dictionary = _floor_trait_counts(trait_name)
	for deck_idx: int in actual_decks:
		if int(counts.get(deck_idx, 0)) < min_count:
			return false
	return true


func _floor_trait_counts(trait_name: String) -> Dictionary:
	var counts: Dictionary = {}
	if _grid == null or trait_name == "":
		return counts
	var seen_by_deck: Dictionary = {}
	for occupant: GridModel.Occupant in _grid.get_all_occupants():
		if not _has_device_trait(occupant, trait_name):
			continue
		var decks: Array[int] = _occupant_deck_indices(occupant)
		for deck_idx: int in decks:
			if not seen_by_deck.has(deck_idx):
				seen_by_deck[deck_idx] = {}
			var deck_seen: Dictionary = seen_by_deck[deck_idx] as Dictionary
			if deck_seen.has(occupant.id):
				continue
			deck_seen[occupant.id] = true
			counts[deck_idx] = int(counts.get(deck_idx, 0)) + 1
	return counts


func _deck_count() -> int:
	if _ops == null:
		return 0
	return _ops.get_decks().size()


## 枚举 occupant.origin.y + dy * occupant.row_step，经 GridModel.deck_index() 获取实际占用楼层并去重。
func _occupant_deck_indices(occupant: GridModel.Occupant) -> Array[int]:
	var decks: Array[int] = []
	if _grid == null:
		return decks
	var max_deck: int = _deck_count()
	if max_deck <= 0:
		return decks
	for dy: int in range(maxi(occupant.size.y, 1)):
		var row: int = occupant.origin.y + dy * occupant.row_step
		var deck_idx: int = _grid.deck_index(row)
		if deck_idx >= 0 and deck_idx < max_deck and not decks.has(deck_idx):
			decks.append(deck_idx)
	return decks


func _expand_floor_radius(base_decks: Array[int], floor_radius: int) -> Array[int]:
	var decks: Array[int] = []
	var max_deck: int = _deck_count()
	if max_deck <= 0:
		return decks
	for deck_idx: int in base_decks:
		for offset: int in range(-floor_radius, floor_radius + 1):
			var target: int = clampi(deck_idx + offset, 0, max_deck - 1)
			if not decks.has(target):
				decks.append(target)
	decks.sort()
	return decks


func _track_furniture_source(src_id: StringName) -> void:
	if not _furniture_stat_sources.has(src_id):
		_furniture_stat_sources.append(src_id)


func _refresh_furniture_passive_modifiers() -> void:
	_clear_furniture_passive_modifiers()
	if _grid == null or _furniture_specs.is_empty():
		mark_power_distribution_dirty()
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
					var stat_key_str: String = str(mod.get("stat_key", "")).strip_edges()
					var scope_raw: Variant = mod.get("scope", "ship")
					if not (scope_raw is String):
						push_warning("FloodSystem: 家具被动 (%s) 作用域必须为字符串，已拒绝" % str(occupant.block_type))
						continue
					var scope: String = (scope_raw as String).to_lower()
					if scope not in ["ship", "floor", "compartment"]:
						push_warning("FloodSystem: 家具被动 (%s) 未识别作用域 '%s'，已拒绝注册" % [str(occupant.block_type), scope])
						continue
					if stat_key_str == "":
						push_warning("FloodSystem: 家具被动 (%s) 缺少 stat_key，已拒绝注册" % str(occupant.block_type))
						continue
					var key := target + "." + stat_key_str
					if target == "flood":
						if scope == "compartment" and stat_key_str not in [
							"pump_efficiency",
							String(STAT_POWER_TRIP_THRESHOLD_PCT),
							String(STAT_LEAK_INFLOW_RATE),
						]:
							push_warning("FloodSystem: 家具被动 (%s) 不支持的键组合 %s/%s，已拒绝" % [str(occupant.block_type), scope, stat_key_str])
							continue
					elif key not in ["crew.move_speed", "hazard.repair_seconds", "crew.reset_seconds"]:
						push_warning("FloodSystem: 家具被动 (%s) 不支持的跨目标键 '%s'，已拒绝" % [str(occupant.block_type), key])
						continue
					var value_var: Variant = mod.get("value", 0.0)
					if not (value_var is int or value_var is float):
						push_warning("FloodSystem: 家具被动 (%s) 的 value 非数值，已拒绝" % str(occupant.block_type))
						continue
					var value: float = float(value_var)
					if is_nan(value) or is_inf(value):
						push_warning("FloodSystem: 家具被动 (%s) 的 value 非有限数值，已拒绝" % str(occupant.block_type))
						continue
					if mod.has("priority"):
						var prio_var: Variant = mod.get("priority")
						if not (prio_var is int or prio_var is float):
							push_warning("FloodSystem: 家具被动 (%s) 的 priority 必须为整数，已拒绝" % str(occupant.block_type))
							continue
						var prio_f: float = float(prio_var)
						if is_nan(prio_f) or is_inf(prio_f) or prio_f != floorf(prio_f):
							push_warning("FloodSystem: 家具被动 (%s) 的 priority 非有限整数，已拒绝" % str(occupant.block_type))
							continue
					var priority: int = int(mod.get("priority", 0))
					var op_str: String = str(mod.get("op", "ADD")).to_upper()
					var op: int = ModifierStack.Op.MULT if op_str == "MULT" else (ModifierStack.Op.OVERRIDE if op_str == "OVERRIDE" else ModifierStack.Op.ADD)
					var src_id: StringName = StringName("furniture:%d:%s:%d" % [occupant.id, str(occupant.block_type), mod_idx])

					if scope == "ship":
						_track_furniture_source(src_id)
						if target == "flood" and stat_key_str == "pump_efficiency":
							for ship_comp: Compartment in _compartments:
								_pump_modifiers.set_modifier(src_id, pump_efficiency_stat_key(ship_comp.id), ModifierStack.Op.MULT, value, -1.0, priority)
						elif target == "flood":
							var ship_key: StringName = STAT_POWER_TRIP_THRESHOLD_PCT if stat_key_str == String(STAT_POWER_TRIP_THRESHOLD_PCT) else (
								STAT_LEAK_INFLOW_RATE if stat_key_str == String(STAT_LEAK_INFLOW_RATE) else StringName(stat_key_str))
							_stat_modifiers.set_modifier(src_id, ship_key, op, value, -1.0, priority)
						else:
							_stat_modifiers.set_modifier(src_id, StringName(key), op, value, -1.0, priority)

					elif scope == "compartment":
						if comp == null:
							continue
						if target == "flood":
							if stat_key_str == "pump_efficiency":
								_track_furniture_source(src_id)
								_pump_modifiers.set_modifier(src_id, pump_efficiency_stat_key(comp.id), ModifierStack.Op.MULT, value, -1.0, priority)
							elif stat_key_str == String(STAT_POWER_TRIP_THRESHOLD_PCT):
								_track_furniture_source(src_id)
								_stat_modifiers.set_modifier(src_id, power_trip_threshold_stat_key(comp.id), op, value, -1.0, priority)
							elif stat_key_str == String(STAT_LEAK_INFLOW_RATE):
								_track_furniture_source(src_id)
								_stat_modifiers.set_modifier(src_id, leak_inflow_rate_stat_key(comp.id), op, value, -1.0, priority)
							else:
								push_warning("FloodSystem: 家具被动 (%s) 不支持的键组合 %s/%s，已拒绝" % [str(occupant.block_type), scope, stat_key_str])
						else:
							_track_furniture_source(src_id)
							_stat_modifiers.set_modifier(src_id, StringName("%s:%d" % [key, comp.id]), op, value, -1.0, priority)

					elif scope == "floor":
						var base_decks: Array[int] = _occupant_deck_indices(occupant)
						if base_decks.is_empty():
							push_warning("FloodSystem: 家具被动 (%s) 无法解析有效占用楼层，已拒绝" % str(occupant.block_type))
							continue
						var floor_radius: int = 0
						if mod.has("floor_radius"):
							var fr_var: Variant = mod.get("floor_radius")
							if not (fr_var is int or fr_var is float):
								push_warning("FloodSystem: 家具被动 (%s) 的 floor_radius 必须为非负整数，已拒绝" % str(occupant.block_type))
								continue
							var fr_f: float = float(fr_var)
							if is_nan(fr_f) or is_inf(fr_f) or fr_f != floorf(fr_f) or fr_f < 0.0:
								push_warning("FloodSystem: 家具被动 (%s) 的 floor_radius 必须为非负整数，已拒绝" % str(occupant.block_type))
								continue
							floor_radius = int(fr_f)
						if mod.has("condition"):
							var cond_var: Variant = mod.get("condition")
							if not (cond_var is Dictionary) or not _validate_furniture_condition(cond_var as Dictionary):
								push_warning("FloodSystem: 家具被动 (%s) 的 condition 非法/不受支持，已拒绝" % str(occupant.block_type))
								continue
							if not _furniture_condition_met(cond_var as Dictionary, base_decks):
								continue
						var target_decks: Array[int] = _expand_floor_radius(base_decks, floor_radius)
						if target_decks.is_empty():
							continue
						_track_furniture_source(src_id)
						if target == "flood" and stat_key_str == "pump_efficiency":
							for deck_idx: int in target_decks:
								_pump_modifiers.set_modifier(src_id, floor_stat_key(&"pump_efficiency", deck_idx), ModifierStack.Op.MULT, value, -1.0, priority)
						elif target == "flood":
							var floor_base_key: StringName = STAT_POWER_TRIP_THRESHOLD_PCT if stat_key_str == String(STAT_POWER_TRIP_THRESHOLD_PCT) else (
								STAT_LEAK_INFLOW_RATE if stat_key_str == String(STAT_LEAK_INFLOW_RATE) else StringName(stat_key_str))
							for deck_idx: int in target_decks:
								_stat_modifiers.set_modifier(src_id, floor_stat_key(floor_base_key, deck_idx), op, value, -1.0, priority)
						else:
							for deck_idx: int in target_decks:
								_stat_modifiers.set_modifier(src_id, floor_stat_key(StringName(key), deck_idx), op, value, -1.0, priority)
	mark_power_distribution_dirty()


## 有效破洞漏水进水速率（%/s 原始水量）：基值来自 FLOOD_CONFIG/config，经 ModifierStack 计算并夹紧在 [0.55× 难度基值, 5.0]。
func get_effective_leak_inflow_rate() -> float:
	var base: float = get_value("hole_leak_rate")
	return clampf(_stat_modifiers.evaluate(base, STAT_LEAK_INFLOW_RATE), get_min_effective_leak_inflow_rate(), 5.0)


## 分舱有效破洞漏水进水速率（%/s 原始水量）：全船 -> 漏点所在楼层 -> 分舱叠加，夹紧在 [0.55× 难度基值, 5.0]。
func get_compartment_effective_leak_inflow_rate(compartment_id: int, leak_cell: Vector2i = Vector2i(-1, -1)) -> float:
	var ship_eff: float = get_effective_leak_inflow_rate()
	if compartment_id < 0:
		return ship_eff
	var value: float = ship_eff
	if leak_cell.x >= 0:
		var deck_idx: int = _deck_index_at_row(leak_cell.y)
		if deck_idx >= 0:
			value = _stat_modifiers.evaluate(value, floor_stat_key(STAT_LEAK_INFLOW_RATE, deck_idx))
	return clampf(
		_stat_modifiers.evaluate(value, leak_inflow_rate_stat_key(compartment_id)),
		get_min_effective_leak_inflow_rate(),
		5.0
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
	if changed:
		mark_power_distribution_dirty()
	if changed and _grid != null:
		_publish_flood()
	return changed


## 移除指定 source_id 在所有分舱属性与泵修饰器上的条目。
func remove_compartment_stat_modifiers_by_source(source_id: StringName) -> int:
	if source_id == &"":
		return 0
	var removed: int = _stat_modifiers.remove_source(source_id) + _pump_modifiers.remove_source(source_id)
	if removed > 0:
		mark_power_distribution_dirty()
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


## 通用几何查询：分舱独立露天水平列数 u_j（按列 x 去重，贯通多层舱同一列只按顶层计一次）。
func get_compartment_exposed_columns(compartment_id: int) -> int:
	if _grid == null:
		return 0
	var compartment: Compartment = get_compartment_by_id(compartment_id)
	if compartment == null or compartment.column_spans.is_empty():
		return 0
	var count := 0
	for col_var: Variant in compartment.column_spans.keys():
		var col_x: int = int(col_var)
		var span: Vector2i = compartment.column_spans[col_var] as Vector2i
		if not _is_column_covered_above(col_x, span.x):
			count += 1
	return count


func get_total_exposed_roof_columns() -> int:
	var total := 0
	for compartment: Compartment in _compartments:
		total += get_compartment_exposed_columns(compartment.id)
	return total


## 通用几何查询：分舱内是否至少存在 1 个上方没有相邻室内甲板遮挡的露天水平列。
func is_compartment_roof_exposed(compartment_id: int) -> bool:
	return get_compartment_exposed_columns(compartment_id) > 0


func _is_column_covered_above(col_x: int, top_row: int) -> bool:
	return _grid.has_cabin(Vector2i(col_x, top_row - 1))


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


## 只读查询：指定分舱当前露天顶棚暴雨进水速率（4 列标定百分点/秒；乘 VOL_PER_PCT 得格/秒实体积流量）。
## Q_rain = 0.08 * (u_j / reference_exposed_columns) * sum(max(r_s, 0)) 格/秒。
func get_exposed_roof_inflow_rate(compartment_id: int) -> float:
	if _phase != GameCycle.Phase.NIGHT or _exposed_roof_inflow_sources.is_empty():
		return 0.0
	var exposed_cols := get_compartment_exposed_columns(compartment_id)
	if exposed_cols <= 0:
		return 0.0
	var total: float = 0.0
	for val: Variant in _exposed_roof_inflow_sources.values():
		total += maxf(float(val), 0.0)
	var rules: Dictionary = _get_ship_physics_rules().get("roof_rain", {})
	var ref_cols := maxf(1.0, float(rules.get("reference_exposed_columns", 4)))
	return total * (float(exposed_cols) / ref_cols)


## 全船当前露天雨水实体积进水速率（格/秒，与 advance 注入体积同源）。
func get_exposed_roof_rain_vol_per_sec() -> float:
	var raw_sum := 0.0
	for compartment: Compartment in _compartments:
		raw_sum += get_exposed_roof_inflow_rate(compartment.id)
	return VOL_PER_PCT * raw_sum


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


## 只读查询：全船级泵效最终乘区（夹紧在 [0.0, 1.55]）。
func get_effective_pump_efficiency_multiplier() -> float:
	return clampf(_stat_modifiers.evaluate(1.0, &"pump_efficiency"), 0.0, MAX_PUMP_EFFICIENCY_MULT)


## 只读汇总：全部拥有生效泵分舱的设施泵效范围（与实际排水同源，不含船舷排水分流 G）。
## 全船无生效泵时回退全船级基础倍率，effective_pump_count 为 0。
func get_effective_pump_facility_efficiency_summary() -> Dictionary:
	var base_mult := get_effective_pump_efficiency_multiplier()
	var min_mult := base_mult
	var max_mult := base_mult
	var effective_count := 0
	for comp: Compartment in _compartments:
		if comp.effective_pump_count <= 0 or comp.effective_pump_cell.x < 0 or not is_pump_cell_effective(comp.effective_pump_cell):
			continue
		var mult := get_compartment_pump_efficiency_multiplier(comp.id, comp.effective_pump_cell)
		if effective_count == 0:
			min_mult = mult
			max_mult = mult
		else:
			min_mult = minf(min_mult, mult)
			max_mult = maxf(max_mult, mult)
		effective_count += comp.effective_pump_count
	return {"min_mult": min_mult, "max_mult": max_mult, "effective_pump_count": effective_count}


## 只读查询：指定分舱当前生效泵的效率倍率（基础 1.0，按泵实际所在楼层叠加楼层泵栈后再叠分舱泵栈，上限 1.55×）。
func get_compartment_pump_efficiency_multiplier(compartment_id: int, pump_cell: Vector2i = Vector2i(-1, -1)) -> float:
	if compartment_id < 0:
		return 1.0
	var base := _stat_modifiers.evaluate(1.0, &"pump_efficiency")
	var actual_pump_cell: Vector2i = pump_cell
	if actual_pump_cell.x < 0:
		var compartment: Compartment = get_compartment_by_id(compartment_id)
		if compartment != null and compartment.effective_pump_cell.x >= 0 and is_pump_cell_effective(compartment.effective_pump_cell):
			actual_pump_cell = compartment.effective_pump_cell
	var value: float = base
	if actual_pump_cell.x >= 0:
		var deck_idx: int = _deck_index_at_row(actual_pump_cell.y)
		if deck_idx >= 0:
			value = _pump_modifiers.evaluate(value, floor_stat_key(&"pump_efficiency", deck_idx))
	return clampf(_pump_modifiers.evaluate(value, pump_efficiency_stat_key(compartment_id)), 0.0, MAX_PUMP_EFFICIENCY_MULT)


## 只读查询：指定分舱当前生效泵的标定排水速率（4 列标准舱百分点标定单位，乘 VOL_PER_PCT 得 vol/s）。
## 停电、无生效泵、或唯一候选泵不满足 is_pump_cell_effective() 时严格返回 0.0，绝不激活超限待机泵。
func get_compartment_effective_pump_drain_rate(compartment_id: int) -> float:
	if not is_compartment_powered(compartment_id):
		return 0.0
	var compartment: Compartment = get_compartment_by_id(compartment_id)
	if compartment == null or compartment.effective_pump_count <= 0:
		return 0.0
	if compartment.effective_pump_cell.x < 0 or not is_pump_cell_effective(compartment.effective_pump_cell):
		return 0.0
	var eff_mult: float = get_compartment_pump_efficiency_multiplier(compartment_id, compartment.effective_pump_cell)
	# 船舷排水分流为独立后乘区：在泵效钳制 [0, 1.55] 之后统一乘一次，绝不混入加法/MULT 泵效栈。
	eff_mult *= get_pump_group_diversion_multiplier()
	var pump: BlockDefinition = _loads.get(compartment.effective_pump_cell)
	var rate := pump.pump_rate_mult if pump != null else 1.0
	return get_value("pump_drain_rate") * rate * float(compartment.effective_pump_count) * eff_mult


## 只读查询：全船当前生效泵格（按 y、x 升序，确定性）。
func get_effective_pump_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key: Variant in _effective_pump_cells.keys():
		out.append(key as Vector2i)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	return out


## 只读查询：船体物理只读引用（取得外缘舱与外部挂载区事实）。
func get_ship_physics() -> ShipPhysics:
	if _ops != null:
		return _ops.physics
	return null


func is_outer_edge_compartment(compartment_id: int) -> bool:
	var phys: ShipPhysics = get_ship_physics()
	if phys == null:
		return false
	return phys.is_outer_edge_compartment(compartment_id)


func is_outer_edge_cell(cell: Vector2i) -> bool:
	var phys: ShipPhysics = get_ship_physics()
	if phys == null:
		return false
	return phys.is_outer_edge_cell(cell)


func _pump_impairment_source_id(cell: Vector2i) -> StringName:
	return StringName("weather_pump_impairment:%d,%d" % [cell.x, cell.y])


func _has_guard_trait_in_compartment(comp: Compartment, guard_traits: Array) -> bool:
	if comp == null or guard_traits.is_empty() or _grid == null:
		return false
	for c: Vector2i in comp.cells:
		for occ: GridModel.Occupant in _grid.get_occupants_at(c):
			for trait_var: Variant in guard_traits:
				var trait_name := str(trait_var)
				if trait_name != "" and _has_device_trait(occ, trait_name):
					return true
	return false


func _has_guard_zone_for_compartment(comp: Compartment, guard_zones: Array) -> bool:
	if comp == null or guard_zones.is_empty():
		return false
	var phys: ShipPhysics = get_ship_physics()
	if phys == null:
		return false
	var sides: Array = phys.get_compartment_outer_sides(comp.id)
	for zone_var: Variant in guard_zones:
		var zone := str(zone_var)
		if zone == "":
			continue
		if sides.is_empty():
			if phys.has_external_mount_with_zone(zone, ""):
				return true
		else:
			for side_var: Variant in sides:
				if phys.has_external_mount_with_zone(zone, str(side_var)):
					return true
	return false


func _clear_pump_impairment_at(cell: Vector2i, reset_clear_state: bool = true) -> bool:
	if not _pump_impairments.has(cell):
		return false
	var entry: Dictionary = _pump_impairments[cell] as Dictionary
	var comp_id := int(entry.get("compartment_id", -1))
	var src_id: StringName = entry.get("source_id", &"") as StringName
	_pump_impairments.erase(cell)
	if comp_id >= 0 and src_id != &"":
		remove_compartment_pump_modifier(comp_id, src_id)
	if reset_clear_state:
		if _pump_clear_cell == cell:
			_pump_clear_cell = Vector2i(-1, -1)
			_pump_clear_progress = 0.0
		for key_var: Variant in _crew_pump_clear.keys().duplicate():
			var ce: Dictionary = _crew_pump_clear[key_var] as Dictionary
			if ce.get("cell", Vector2i(-1, -1)) == cell:
				_crew_pump_clear.erase(key_var)
	return true


func _reapply_pump_impairments_after_rebuild() -> void:
	if _pump_impairments.is_empty():
		return
	for cell_var: Variant in _pump_impairments.keys().duplicate():
		var cell: Vector2i = cell_var as Vector2i
		var entry: Dictionary = _pump_impairments[cell] as Dictionary
		if not _effective_pump_cells.has(cell):
			_clear_pump_impairment_at(cell)
			continue
		var comp: Compartment = get_compartment_at(cell)
		if comp == null:
			_clear_pump_impairment_at(cell)
			continue
		entry["compartment_id"] = comp.id
		var src_id: StringName = entry.get("source_id", _pump_impairment_source_id(cell)) as StringName
		entry["source_id"] = src_id
		set_compartment_pump_modifier(comp.id, src_id, -float(entry.get("efficiency_penalty", 0.0)), -1.0)


func _resolve_guard_trait_name(comp: Compartment, guard_traits: Array) -> String:
	if comp == null or guard_traits.is_empty() or _grid == null:
		return ""
	for c: Vector2i in comp.cells:
		for occ: GridModel.Occupant in _grid.get_occupants_at(c):
			for trait_var: Variant in guard_traits:
				var trait_name := str(trait_var)
				if trait_name != "" and _has_device_trait(occ, trait_name):
					var def: BlockDefinition = _grid.block_rules.get(occ.block_type) as BlockDefinition
					if def != null:
						var sn: String = str(def.short_name).strip_edges()
						if sn != "":
							return sn
						var dn: String = str(def.display_name).strip_edges()
						if dn != "":
							return dn
					return "防护设施"
	return ""


func _resolve_guard_zone_name(comp: Compartment, guard_zones: Array) -> String:
	if comp == null or guard_zones.is_empty():
		return ""
	var phys: ShipPhysics = get_ship_physics()
	if phys == null or _grid == null:
		return ""
	var sides: Array = phys.get_compartment_outer_sides(comp.id)
	for zone_var: Variant in guard_zones:
		var zone := str(zone_var)
		if zone == "":
			continue
		var hit_zone: bool = false
		if sides.is_empty():
			hit_zone = phys.has_external_mount_with_zone(zone, "")
		else:
			for side_var: Variant in sides:
				if phys.has_external_mount_with_zone(zone, str(side_var)):
					hit_zone = true
					break
		if hit_zone:
			for occ: GridModel.Occupant in _grid.get_all_occupants():
				var def: BlockDefinition = _grid.block_rules.get(occ.block_type) as BlockDefinition
				if def != null and str(def.placement_zone) == zone:
					var sn: String = str(def.short_name).strip_edges()
					if sn != "":
						return sn
					var dn: String = str(def.display_name).strip_edges()
					if dn != "":
						return dn
			return "外挂防护"
	return ""


## 触发一次水泵软故障（结霜/缠藻）。返回 {applied, blocked, cell, guard_name, reason, label, action_label}。
func apply_pump_impairment(
	cell: Vector2i,
	kind: String = "",
	label: String = "",
	action_label: String = "",
	efficiency_penalty: float = 0.0,
	duration_sec: float = 0.0,
	clear_hold_sec: float = 1.5,
	blocked_by_hull_guard: bool = false,
	guard_traits: Array = [],
	guard_zones: Array = [],
	impact_surge_pct: float = 0.0,
	bail_rate_penalty: float = 0.0
) -> Dictionary:
	var out: Dictionary = {
		"applied": false, "blocked": false, "cell": cell, "compartment_id": -1,
		"guard_name": "", "reason": "", "label": label, "action_label": action_label,
	}
	if _grid == null or not _effective_pump_cells.has(cell):
		out["reason"] = "not_effective_pump"
		return out
	var comp: Compartment = get_compartment_at(cell)
	if comp == null:
		out["reason"] = "no_compartment"
		return out
	out["compartment_id"] = comp.id
	if blocked_by_hull_guard:
		var guard_name: String = _resolve_guard_trait_name(comp, guard_traits)
		if guard_name == "":
			guard_name = _resolve_guard_zone_name(comp, guard_zones)
		if guard_name != "":
			out["blocked"] = true
			out["guard_name"] = guard_name
			out["reason"] = "hull_guard"
			return out
	var penalty: float = clampf(efficiency_penalty, 0.0, 1.0)
	var bail_pen: float = clampf(bail_rate_penalty, 0.0, 0.80)
	var src_id: StringName = _pump_impairment_source_id(cell)
	var entry: Dictionary = {}
	if _pump_impairments.has(cell):
		entry = _pump_impairments[cell] as Dictionary
	else:
		entry = {"clear_progress": 0.0, "source_id": src_id}
	entry["kind"] = kind
	entry["label"] = label
	entry["action_label"] = action_label
	entry["efficiency_penalty"] = penalty
	entry["bail_rate_penalty"] = bail_pen
	entry["remaining_sec"] = maxf(duration_sec, 0.0)
	entry["clear_hold_sec"] = maxf(clear_hold_sec, 0.05)
	entry["compartment_id"] = comp.id
	entry["source_id"] = src_id
	if _pump_clear_cell != cell:
		entry["clear_progress"] = 0.0
	_pump_impairments[cell] = entry
	if penalty > 0.0:
		set_compartment_pump_modifier(comp.id, src_id, -penalty, -1.0)
	if impact_surge_pct > 0.0:
		var surge_vol: float = VOL_PER_PCT * clampf(impact_surge_pct, 0.0, 30.0) * clampf(float(comp.total_columns) / 4.0, 0.5, 2.0)
		_add_inflow(comp, surge_vol)
	out["applied"] = true
	out["reason"] = "applied"
	return out


func _get_compartment_bail_penalty_mult(compartment_id: int) -> float:
	if _pump_impairments.is_empty():
		return 1.0
	var max_pen: float = 0.0
	for entry_var: Variant in _pump_impairments.values():
		var entry: Dictionary = entry_var as Dictionary
		if int(entry.get("compartment_id", -1)) == compartment_id:
			max_pen = maxf(max_pen, clampf(float(entry.get("bail_rate_penalty", 0.0)), 0.0, 0.80))
	return clampf(1.0 - max_pen, 0.2, 1.0)


func has_impaired_pump() -> bool:
	return not _pump_impairments.is_empty()


func get_impaired_pump_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key: Variant in _pump_impairments.keys():
		out.append(key as Vector2i)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	return out


func is_pump_impaired(cell: Vector2i) -> bool:
	return _pump_impairments.has(cell)


func _get_pump_impairment_clear_progress(cell: Vector2i) -> float:
	var best := 0.0
	if not _pump_impairments.has(cell):
		return 0.0
	var hold := maxf(float((_pump_impairments[cell] as Dictionary).get("clear_hold_sec", 1.5)), 0.05)
	if _pump_clear_cell == cell:
		best = maxf(best, clampf(_pump_clear_progress / hold, 0.0, 1.0))
	for key_var: Variant in _crew_pump_clear.keys():
		var ce: Dictionary = _crew_pump_clear[key_var] as Dictionary
		if ce.get("cell", Vector2i(-1, -1)) == cell:
			best = maxf(best, clampf(float(ce.get("progress", 0.0)) / hold, 0.0, 1.0))
	return clampf(best, 0.0, 1.0)


func get_pump_impairment(cell: Vector2i) -> Dictionary:
	if not _pump_impairments.has(cell):
		return {}
	var out: Dictionary = (_pump_impairments[cell] as Dictionary).duplicate(true)
	out["cell"] = cell
	out["clear_progress"] = _get_pump_impairment_clear_progress(cell)
	return out


## 船长长按清理最近可达受阻水泵（交互距离复用 REACH_RADIUS）。
func hold_pump_clear_near(world_pos: Vector2, delta: float) -> Dictionary:
	var out: Dictionary = {"held": false, "cleared": false, "progress": 0.0, "cell": Vector2i(-1, -1)}
	if _grid == null or delta <= 0.0 or _pump_impairments.is_empty():
		release_pump_clear()
		return out
	var probe: Vector2i = _grid.world_to_cell(world_pos)
	var best_cell := Vector2i(-1, -1)
	var best_dist := 1 << 30
	for c: Vector2i in get_impaired_pump_cells():
		var d: int = maxi(absi(c.x - probe.x), absi(c.y - probe.y))
		if d > REACH_RADIUS:
			continue
		if d < best_dist:
			best_dist = d
			best_cell = c
	if best_cell.x < 0:
		release_pump_clear()
		return out
	if _pump_clear_cell != best_cell:
		if _pump_clear_cell.x >= 0 and _pump_impairments.has(_pump_clear_cell):
			(_pump_impairments[_pump_clear_cell] as Dictionary)["clear_progress"] = 0.0
		_pump_clear_cell = best_cell
		_pump_clear_progress = 0.0
	var entry: Dictionary = _pump_impairments[best_cell] as Dictionary
	var hold: float = maxf(float(entry.get("clear_hold_sec", 1.5)), 0.05)
	_pump_clear_progress += delta
	entry["clear_progress"] = clampf(_pump_clear_progress / hold, 0.0, 1.0)
	out["held"] = true
	out["cell"] = best_cell
	out["label"] = str(entry.get("label", ""))
	out["action_label"] = str(entry.get("action_label", ""))
	out["progress"] = float(entry["clear_progress"])
	if _pump_clear_progress + WATER_EPS >= hold:
		var lbl: String = str(entry.get("label", ""))
		_clear_pump_impairment_at(best_cell)
		_pump_clear_cell = Vector2i(-1, -1)
		_pump_clear_progress = 0.0
		out["cleared"] = true
		out["progress"] = 1.0
		out["label"] = lbl
	return out


func release_pump_clear() -> void:
	if _pump_clear_cell.x >= 0 and _pump_impairments.has(_pump_clear_cell):
		(_pump_impairments[_pump_clear_cell] as Dictionary)["clear_progress"] = 0.0
	_pump_clear_cell = Vector2i(-1, -1)
	_pump_clear_progress = 0.0


## 同伴清藻/敲冰推进：actor_id 站位于 cell（泵格或其相邻格）长按累计。
func advance_crew_pump_clear(actor_id: int, cell: Vector2i, delta: float) -> Dictionary:
	var out: Dictionary = {"cleared": false, "progress": 0.0, "cell": cell}
	if delta <= 0.0 or not _pump_impairments.has(cell):
		return out
	var key := str(actor_id)
	var ce: Dictionary = _crew_pump_clear.get(key, {}) as Dictionary
	if ce.is_empty() or ce.get("cell", Vector2i(-1, -1)) != cell:
		ce = {"cell": cell, "progress": 0.0}
	var entry: Dictionary = _pump_impairments[cell] as Dictionary
	var hold: float = maxf(float(entry.get("clear_hold_sec", 1.5)), 0.05)
	ce["progress"] = float(ce.get("progress", 0.0)) + delta
	_crew_pump_clear[key] = ce
	out["progress"] = clampf(float(ce["progress"]) / hold, 0.0, 1.0)
	if float(ce["progress"]) + WATER_EPS >= hold:
		_clear_pump_impairment_at(cell)
		out["cleared"] = true
		out["progress"] = 1.0
	return out


func clear_all_pump_impairments() -> void:
	var cells: Array[Vector2i] = get_impaired_pump_cells()
	for cell: Vector2i in cells:
		_clear_pump_impairment_at(cell, false)
	_pump_impairments.clear()
	_pump_clear_cell = Vector2i(-1, -1)
	_pump_clear_progress = 0.0
	_crew_pump_clear.clear()


## 天气分区进水修饰：按楼层索引筛选分舱并施加 MULT +leak_inflow_mult_add。
func apply_zone_inflow_modifier(source_id: StringName, deck_index: int, leak_inflow_mult_add: float) -> int:
	if source_id == &"" or _compartments.is_empty():
		return 0
	var count := 0
	for comp: Compartment in _compartments:
		if comp.cells.is_empty():
			continue
		var deck_idx: int = _deck_index_at_row(comp.cells[0].y)
		if deck_idx != deck_index:
			continue
		if set_compartment_stat_modifier(comp.id, source_id, STAT_LEAK_INFLOW_RATE, ModifierStack.Op.MULT, leak_inflow_mult_add, -1.0):
			count += 1
	if count > 0 and not _zone_inflow_sources.has(source_id):
		_zone_inflow_sources.append(source_id)
	return count


func remove_zone_inflow_modifiers_by_source(source_id: StringName) -> int:
	var removed: int = remove_compartment_stat_modifiers_by_source(source_id)
	_zone_inflow_sources.erase(source_id)
	return removed


func clear_zone_inflow_modifiers() -> void:
	for src: StringName in _zone_inflow_sources.duplicate():
		remove_compartment_stat_modifiers_by_source(src)
	_zone_inflow_sources.clear()


## 天气分区持续被动渗水（如鬼火灵潮底舱渗水）：仅在 NIGHT 期间向指定 deck_index 分舱注入 inflow_per_sec * delta。
func set_zone_passive_seepage(source_id: StringName, deck_index: int, inflow_per_sec: float) -> void:
	if source_id == &"":
		return
	if deck_index < 0 or inflow_per_sec <= 0.0:
		remove_zone_passive_seepage_by_source(source_id)
		return
	_zone_passive_seepage_sources[source_id] = {
		"deck_index": deck_index,
		"inflow_per_sec": inflow_per_sec,
	}
	if _grid != null:
		_publish_flood()


func remove_zone_passive_seepage_by_source(source_id: StringName) -> bool:
	if source_id == &"" or not _zone_passive_seepage_sources.has(source_id):
		return false
	_zone_passive_seepage_sources.erase(source_id)
	if _grid != null:
		_publish_flood()
	return true


func clear_zone_passive_seepage() -> void:
	if _zone_passive_seepage_sources.is_empty():
		return
	_zone_passive_seepage_sources.clear()
	if _grid != null:
		_publish_flood()


func get_zone_passive_seepage_rate(compartment_id: int) -> float:
	if _phase != GameCycle.Phase.NIGHT or _zone_passive_seepage_sources.is_empty():
		return 0.0
	var comp: Compartment = get_compartment_by_id(compartment_id)
	if comp == null or comp.cells.is_empty():
		return 0.0
	var deck_idx: int = _deck_index_at_row(comp.cells[0].y)
	var total: float = 0.0
	for entry_var: Variant in _zone_passive_seepage_sources.values():
		var entry: Dictionary = entry_var as Dictionary
		if int(entry.get("deck_index", -1)) == deck_idx:
			total += maxf(float(entry.get("inflow_per_sec", 0.0)), 0.0)
	return total


## 天气分区水泵效率修正（如鬼火灵潮底舱水压顶托）：仅作用于指定 deck_index 分舱生效水泵。
func apply_zone_pump_efficiency_modifier(source_id: StringName, deck_index: int, mult_add: float) -> int:
	if source_id == &"" or _compartments.is_empty():
		return 0
	remove_zone_pump_efficiency_modifier_by_source(source_id)
	var count := 0
	for comp: Compartment in _compartments:
		if comp.cells.is_empty():
			continue
		if _deck_index_at_row(comp.cells[0].y) != deck_index:
			continue
		set_compartment_pump_modifier(comp.id, source_id, mult_add, -1.0)
		count += 1
	if count > 0 and not _zone_pump_eff_sources.has(source_id):
		_zone_pump_eff_sources.append(source_id)
	return count


func remove_zone_pump_efficiency_modifier_by_source(source_id: StringName) -> int:
	if source_id == &"":
		return 0
	var had: bool = _zone_pump_eff_sources.has(source_id)
	remove_pump_modifiers_by_source(source_id)
	_zone_pump_eff_sources.erase(source_id)
	return 1 if had else 0


func clear_zone_pump_efficiency_modifiers() -> void:
	for src: StringName in _zone_pump_eff_sources.duplicate():
		remove_pump_modifiers_by_source(src)
	_zone_pump_eff_sources.clear()


func _advance_pump_impairments(delta: float) -> bool:
	if _pump_impairments.is_empty():
		return false
	var changed := false
	for cell_var: Variant in _pump_impairments.keys().duplicate():
		var cell: Vector2i = cell_var as Vector2i
		var entry: Dictionary = _pump_impairments.get(cell, {}) as Dictionary
		if entry.is_empty():
			continue
		if not _effective_pump_cells.has(cell):
			_clear_pump_impairment_at(cell)
			changed = true
			continue
		var rem: float = float(entry.get("remaining_sec", 0.0)) - delta
		entry["remaining_sec"] = rem
		if rem <= WATER_EPS:
			_clear_pump_impairment_at(cell)
			changed = true
	return changed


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
var _last_window_surge_vol: float = 0.0
var _window_surge_peak_vol: float = 0.0


func get_last_window_surge_vol() -> float:
	return _last_window_surge_vol


func get_window_surge_peak_vol() -> float:
	return _window_surge_peak_vol


func reset_window_surge_peak_vol() -> void:
	_window_surge_peak_vol = 0.0


func clear_last_window_surge_vol() -> void:
	_last_window_surge_vol = 0.0


func inject_window_surge(window_cell: Vector2i) -> bool:
	_last_window_surge_vol = 0.0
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
	var seed_cell := window_cell
	if int(_cell_index.get(window_cell, -1)) != compartment.id:
		var adjacent: Vector2i = _adjacent_cabin_cell(window_cell)
		if adjacent.x >= 0 and int(_cell_index.get(adjacent, -1)) == compartment.id:
			seed_cell = adjacent
	var base := _stat_modifiers.evaluate(get_value("window_surge_amount"), &"ship.window_surge")
	if _deck_index_at_row(window_cell.y) >= 2:
		base *= 0.5
	var surge := clampf(_stat_modifiers.evaluate(base, ShipPhysics.wave_key(compartment.id)), 5.0, 30.0)
	_last_window_surge_vol = _add_inflow(compartment, surge, seed_cell)
	_window_surge_peak_vol = maxf(_window_surge_peak_vol, _last_window_surge_vol)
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
		or ct == GridModel.CellType.LADDER \
		or ct == GridModel.CellType.WINDOW


## 向分舱注入 4 列标定原始百分点水量（实体积 ΔV = VOL_PER_PCT * raw），返回真实接收体积（vol）。
func _add_raw(compartment: Compartment, raw: float, seed_cell: Vector2i = Vector2i(-1, -1)) -> float:
	if compartment == null or raw <= 0.0:
		return 0.0
	return _add_settled_volume(compartment, VOL_PER_PCT * raw, seed_cell)


## 同上：连续/瞬时进水统一经 VOL_PER_PCT 标定转换，无任何额外宽舱稀释系数。
func _add_inflow(compartment: Compartment, raw: float, seed_cell: Vector2i = Vector2i(-1, -1)) -> float:
	if compartment == null or raw <= 0.0:
		return 0.0
	return _add_settled_volume(compartment, VOL_PER_PCT * raw, seed_cell)


## 按实体积（vol）向分舱注水并做液面水盆结算，返回实际接收体积 accepted（vol）；满舱拒收 = requested - accepted。
func _add_settled_volume(compartment: Compartment, volume: float, seed_cell: Vector2i) -> float:
	if compartment == null or compartment.cells.is_empty() or volume <= 0.0:
		return 0.0
	var v_before := _comp_fill_volume(compartment)
	var seed := compartment.cell_fills.duplicate()
	if seed_cell.x >= 0 and int(_cell_index.get(seed_cell, -1)) == compartment.id:
		seed[seed_cell] = float(seed.get(seed_cell, 0.0)) + volume
	else:
		var targets: Array[Vector2i] = []
		for key_var: Variant in seed.keys():
			if float(seed[key_var as Vector2i]) > WATER_EPS:
				targets.append(key_var as Vector2i)
		if targets.is_empty() and not compartment.bottom_up.is_empty():
			for value: Variant in (compartment.rows.get(compartment.bottom_up[0], []) as Array):
				targets.append(value as Vector2i)
		if targets.is_empty():
			targets.append(compartment.cells[0])
		var share: float = volume / float(targets.size())
		for cell: Vector2i in targets:
			seed[cell] = float(seed.get(cell, 0.0)) + share
	_settle_compartment(compartment, seed)
	var v_after := _comp_fill_volume(compartment)
	var accepted: float = maxf(0.0, v_after - v_before)
	_record_inflow_ledger(compartment.id, volume, accepted)
	return accepted


## 按体积从分舱排水并做液面水盆结算，返回实际排出量（格体积单位）。
## 局部模式（默认，manual_bail / crew_bail / advance 有效泵统一走此模式）：
## 只排锚点所在楼层的同层连通区域，排后立即结算让上方水体经合法洞口回填；
## 若本次请求尚未扣完且上方存在合法供水，则继续「局部排水 → 重力回填」直至扣完或无进展。
## 全舱模式：保留旧语义（先锚点水盆、再按水量从大到小排其余水盆），仅供 set_level_at 等调试接口显式使用。
func _remove_settled_volume(compartment: Compartment, volume: float, anchor_cell: Vector2i, local_only: bool = true) -> float:
	if compartment == null or volume <= 0.0:
		return 0.0
	var v_before_total := _comp_fill_volume(compartment)
	var remaining: float = volume
	var guard := 0
	while remaining > WATER_EPS and guard < 8:
		guard += 1
		var seed := compartment.cell_fills.duplicate()
		var drained: float = 0.0
		if local_only:
			drained = _drain_local_deck_seed(seed, compartment, remaining, anchor_cell)
		else:
			drained = _drain_seed_volumes(seed, compartment, remaining, anchor_cell)
		if drained <= WATER_EPS:
			break
		_settle_compartment(compartment, seed)
		remaining -= drained
	return maxf(0.0, v_before_total - _comp_fill_volume(compartment))


## 局部排水：只扣锚点所在楼层同层连通区域内真实存在的水，自最高有水行向下抽取保持液面平整。
## 绝不跨层扣水，也绝不越过水密隔墙扣其他独立区域的水。
func _drain_local_deck_seed(seed: Dictionary, compartment: Compartment, amount: float, anchor_cell: Vector2i) -> float:
	if seed.is_empty() or anchor_cell.x < 0 or int(_cell_index.get(anchor_cell, -1)) != compartment.id:
		return 0.0
	var region := _same_deck_connected_region(compartment, anchor_cell)
	if region.is_empty():
		return 0.0
	var wet_rows: Dictionary = {}
	for c: Vector2i in region:
		if float(seed.get(c, 0.0)) <= WATER_EPS:
			continue
		if not wet_rows.has(c.y):
			wet_rows[c.y] = []
		(wet_rows[c.y] as Array).append(c)
	var row_keys: Array[int] = []
	for y_var: Variant in wet_rows.keys():
		row_keys.append(int(y_var))
	row_keys.sort()
	var remaining: float = amount
	for y: int in row_keys:
		if remaining <= WATER_EPS:
			break
		var row: Array = wet_rows[y]
		row.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
		for value: Variant in row:
			if remaining <= WATER_EPS:
				break
			var cell: Vector2i = value as Vector2i
			var v: float = float(seed.get(cell, 0.0))
			if v <= WATER_EPS:
				continue
			var take: float = minf(v, remaining)
			remaining -= take
			var left: float = v - take
			if left > WATER_EPS:
				seed[cell] = left
			else:
				seed.erase(cell)
	return maxf(amount - remaining, 0.0)


## 锚点所在楼层的同层连通区域：仅沿同层水路（层内上下格 + 水平 open V-Edge）扩散。
func _same_deck_connected_region(compartment: Compartment, anchor_cell: Vector2i) -> Array[Vector2i]:
	var region: Array[Vector2i] = []
	if _grid == null or int(_cell_index.get(anchor_cell, -1)) != compartment.id:
		return region
	var anchor_deck: int = _grid.deck_index(anchor_cell.y)
	var visited: Dictionary = {anchor_cell: true}
	var queue: Array[Vector2i] = [anchor_cell]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		region.append(cur)
		for offset: Vector2i in M2DeckOps.NEIGHBOR_OFFSETS:
			var nxt: Vector2i = cur + offset
			if visited.has(nxt) or int(_cell_index.get(nxt, -1)) != compartment.id:
				continue
			if _grid.deck_index(nxt.y) != anchor_deck:
				continue
			if not _water_connected(cur, nxt):
				continue
			visited[nxt] = true
			queue.append(nxt)
	return region


## 全舱模式：从种子体积表排走 amount。先排锚点水盆（自最高有水行向下），不足再按水量从大到小排其余水盆。
## 返回实际排走的量。
func _drain_seed_volumes(seed: Dictionary, compartment: Compartment, amount: float, anchor_cell: Vector2i) -> float:
	if seed.is_empty():
		return 0.0
	var order: Array[WaterBasin] = []
	var anchor_basin: WaterBasin = compartment.get_basin_at(anchor_cell) if anchor_cell.x >= 0 else null
	if anchor_basin != null and _basin_seed_volume(seed, anchor_basin) > WATER_EPS:
		order.append(anchor_basin)
	var others: Array[WaterBasin] = []
	for basin: WaterBasin in compartment.basins:
		if basin != anchor_basin and _basin_seed_volume(seed, basin) > WATER_EPS:
			others.append(basin)
	others.sort_custom(func(a: WaterBasin, b: WaterBasin) -> bool:
		return _basin_seed_volume(seed, a) > _basin_seed_volume(seed, b))
	order.append_array(others)
	var remaining: float = amount
	for basin: WaterBasin in order:
		if remaining <= WATER_EPS:
			break
		remaining = _drain_basin_seed(seed, basin, remaining)
	return maxf(amount - remaining, 0.0)


func _basin_seed_volume(seed: Dictionary, basin: WaterBasin) -> float:
	var total := 0.0
	for cell: Vector2i in basin.cells:
		total += float(seed.get(cell, 0.0))
	return total


## 自水盆最高有水行向下排走 amount，返回剩余未排量。
func _drain_basin_seed(seed: Dictionary, basin: WaterBasin, amount: float) -> float:
	var rows_asc: Array[int] = basin.bottom_up.duplicate()
	rows_asc.reverse()
	var remaining: float = amount
	for y: int in rows_asc:
		if remaining <= WATER_EPS:
			break
		for value: Variant in (basin.rows.get(y, []) as Array):
			var cell: Vector2i = value as Vector2i
			var v: float = float(seed.get(cell, 0.0))
			if v <= WATER_EPS:
				continue
			var take: float = minf(v, remaining)
			remaining -= take
			var left: float = v - take
			if left > WATER_EPS:
				seed[cell] = left
			else:
				seed.erase(cell)
	return maxf(remaining, 0.0)


## 统一合法舀水站位判定（玩家与同伴 AI 共用单一真源）：
## 1. 所在分舱必须有积水（level > 0）；
## 2. 必须站在实心地板/甲板格上（禁止挂在梯子半空或拆板豁口，脚踩地板的梯底格除外）；
## 3. 所在格必须被当前水面覆盖，或位于该分舱最底层地板格（保障 1%–5% 浅水可彻底舀干，禁止干燥高层隔空舀水）。
func can_bail_at(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell) or _grid.is_blocked(cell):
		return false
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null or compartment.level <= 0.0:
		return false
	var has_solid_floor: bool = _ops.has_floor_below(cell) if _ops != null else (_grid.has_cabin(cell) and not _grid.open_floors.has(cell))
	if not has_solid_floor:
		return false
	if float(compartment.cell_fills.get(cell, 0.0)) > WATER_EPS:
		return true
	if not compartment.bottom_up.is_empty() and cell.y == compartment.bottom_up[0]:
		return true
	return false


## 主角手动舀水：实体积速率 Q = VOL_PER_PCT * manual_bail_rate * rate_mult（标准舱基础 0.32 vol/s）。
## delta 为纯时间秒数、rate_mult 为已合成有效倍率（倍率只在此乘一次）；按实际排出体积入账并返回是否处理。
func manual_bail(cell: Vector2i, delta: float, rate_mult: float = 1.0) -> bool:
	_last_manual_bail_vol = 0.0
	if delta <= 0.0 or rate_mult <= 0.0 or not can_bail_at(cell):
		return false
	var compartment: Compartment = get_compartment_at(cell)
	var mult := clampf(rate_mult * _get_compartment_bail_penalty_mult(compartment.id), MIN_BAIL_MULT, MAX_BAIL_MULT)
	var q_vol: float = VOL_PER_PCT * get_value("manual_bail_rate") * mult
	_last_manual_bail_vol = _remove_settled_volume(compartment, q_vol * delta, cell)
	_record_drain_ledger("captain_drained", compartment.id, _last_manual_bail_vol)
	_manual_bail_compartment_id = compartment.id
	_manual_bail_mult = mult
	_manual_bail_timer = 0.15
	_publish_flood()
	return true


## 停止手动舀水时清除当前手动舀水分舱标记（供净变化速率查询）。
func clear_manual_bail() -> void:
	var was_bailing: bool = _manual_bail_compartment_id != -1
	_manual_bail_compartment_id = -1
	_manual_bail_timer = 0.0
	_manual_bail_mult = 1.0
	if was_bailing and _grid != null:
		_publish_flood()


## 通用船员协同舀水：Q = VOL_PER_PCT * manual_bail_rate * rate_mult，倍率只乘一次并按实际排出体积入账。
func crew_bail(cell: Vector2i, delta: float, rate_mult: float = 1.0) -> bool:
	_last_crew_bail_vol = 0.0
	if delta <= 0.0 or rate_mult <= 0.0 or not can_bail_at(cell):
		return false
	var compartment: Compartment = get_compartment_at(cell)
	var mult := clampf(rate_mult * _get_compartment_bail_penalty_mult(compartment.id), MIN_BAIL_MULT, MAX_BAIL_MULT)
	var q_vol: float = VOL_PER_PCT * get_value("manual_bail_rate") * mult
	_last_crew_bail_vol = _remove_settled_volume(compartment, q_vol * delta, cell)
	_record_drain_ledger("crew_drained", compartment.id, _last_crew_bail_vol)
	var entry: Dictionary = _crew_bail_rates.get(compartment.id, {"mult_sum": 0.0, "timer": 0.0, "step": -1})
	if int(entry.get("step", -1)) != _bail_step_serial or float(entry.get("timer", 0.0)) <= 0.0:
		entry["mult_sum"] = mult
	else:
		entry["mult_sum"] = float(entry["mult_sum"]) + mult
	entry["timer"] = 0.15
	entry["step"] = _bail_step_serial
	_crew_bail_rates[compartment.id] = entry
	_publish_flood()
	return true


func get_last_manual_bail_volume() -> float:
	return _last_manual_bail_vol


func get_last_crew_bail_volume() -> float:
	return _last_crew_bail_vol


func get_last_dawn_drained_vol() -> float:
	return _last_dawn_drained_vol


func _passive_vol_rates(compartment: Compartment) -> Dictionary:
	var in_vol := 0.0
	if _phase == GameCycle.Phase.NIGHT:
		for key: Variant in _leak_cells.keys():
			var leak_cell: Vector2i = key as Vector2i
			if int(_cell_index.get(leak_cell, -1)) != compartment.id:
				continue
			var leak_rate: float = get_compartment_effective_leak_inflow_rate(compartment.id, leak_cell)
			in_vol += VOL_PER_PCT * leak_rate
		in_vol += VOL_PER_PCT * get_exposed_roof_inflow_rate(compartment.id)
	var pump_vol: float = VOL_PER_PCT * get_compartment_effective_pump_drain_rate(compartment.id)
	return {"in_vol": in_vol, "pump_vol": pump_vol}


func _human_bail_out_vol_rate(compartment_id: int) -> float:
	var q := 0.0
	if _manual_bail_compartment_id == compartment_id and _manual_bail_timer > 0.0:
		q += VOL_PER_PCT * get_value("manual_bail_rate") * _manual_bail_mult
	var entry: Variant = _crew_bail_rates.get(compartment_id, null)
	if entry is Dictionary and float((entry as Dictionary).get("timer", 0.0)) > 0.0:
		q += VOL_PER_PCT * get_value("manual_bail_rate") * float((entry as Dictionary).get("mult_sum", 0.0))
	return q


func _clamp_comp_net_vol(compartment: Compartment, net_vol: float) -> float:
	if compartment.level <= 0.0 and net_vol < 0.0:
		return 0.0
	if compartment.level >= 100.0 and net_vol > 0.0:
		return 0.0
	return net_vol


## 界面实时趋势实体积口径（vol/s，正 = 净流入）：含进水+雨水-生效泵-船长实时舀水-同伴实时舀水。
func get_compartment_net_vol_rate(compartment_id: int) -> float:
	var comp: Compartment = get_compartment_by_id(compartment_id)
	if comp == null or comp.cells.is_empty():
		return 0.0
	var pr: Dictionary = _passive_vol_rates(comp)
	var net_v: float = float(pr["in_vol"]) - float(pr["pump_vol"]) - _human_bail_out_vol_rate(comp.id)
	return _clamp_comp_net_vol(comp, net_v)


## 界面实时趋势百分比口径（%/秒，正 = 净上涨）：100 * net_vol / N，±0.05 趋势阈值沿用。
func get_compartment_net_rate(compartment_id: int) -> float:
	var comp: Compartment = get_compartment_by_id(compartment_id)
	if comp == null or comp.cells.is_empty():
		return 0.0
	return 100.0 * get_compartment_net_vol_rate(comp.id) / float(comp.cells.size())


## AI 决策底盘实体积净速率（vol/s）：仅进水 + 雨水 - 生效泵，不含船长/同伴瞬态人力舀水。
func get_compartment_passive_net_vol_rate(compartment_id: int) -> float:
	var comp: Compartment = get_compartment_by_id(compartment_id)
	if comp == null or comp.cells.is_empty():
		return 0.0
	var pr: Dictionary = _passive_vol_rates(comp)
	var net_v: float = float(pr["in_vol"]) - float(pr["pump_vol"])
	return _clamp_comp_net_vol(comp, net_v)


## AI 决策底盘净速率（%/秒）：仅进水 + 雨水 - 生效泵，彻底规避舀水自我撤销抖动。
func get_compartment_passive_net_rate(compartment_id: int) -> float:
	var comp: Compartment = get_compartment_by_id(compartment_id)
	if comp == null or comp.cells.is_empty():
		return 0.0
	return 100.0 * get_compartment_passive_net_vol_rate(comp.id) / float(comp.cells.size())


## 当前船长实时舀水速率（vol/s，带真实有效倍率）。
func get_active_manual_bail_vol_per_sec() -> float:
	if _manual_bail_compartment_id < 0 or _manual_bail_timer <= 0.0:
		return 0.0
	return VOL_PER_PCT * get_value("manual_bail_rate") * _manual_bail_mult


## 当前船长实时舀水在该舱真实舱容下的百分比速率（%/秒，供舀水徽标显示）。
func get_active_manual_bail_pct_per_sec() -> float:
	var comp: Compartment = get_compartment_by_id(_manual_bail_compartment_id)
	if comp == null or comp.cells.is_empty():
		return 0.0
	return 100.0 * get_active_manual_bail_vol_per_sec() / float(comp.cells.size())


## 全船当前水账流量（vol/s，数值亦等于格/秒）：逐分舱按干湿/满舱边界计算有效进出流量后求和。
## 干舱：Q_out_eff = min(Q_out_rated, Q_in)；满舱：Q_in_eff = Q_out_eff（超出部分计入 rejected_vol 拒收流速）。
func get_ship_water_flows_vol_per_sec() -> Dictionary:
	var in_eff_sum := 0.0
	var out_eff_sum := 0.0
	var rej_sum := 0.0
	var rated_in_sum := 0.0
	var rated_pump_sum := 0.0
	var bail_rated_sum := 0.0
	for comp: Compartment in _compartments:
		if comp.cells.is_empty():
			continue
		var pr: Dictionary = _passive_vol_rates(comp)
		var q_in: float = maxf(0.0, float(pr["in_vol"]))
		var q_pump: float = maxf(0.0, float(pr["pump_vol"]))
		var q_human: float = maxf(0.0, _human_bail_out_vol_rate(comp.id))
		var q_out_rated: float = q_pump + q_human
		rated_in_sum += q_in
		rated_pump_sum += q_pump
		bail_rated_sum += q_human

		var v_cur: float = _comp_fill_volume(comp)
		var v_max: float = float(comp.cells.size())
		var q_out_eff: float = q_out_rated
		if v_cur <= WATER_EPS:
			# 干舱截断：只能抵消同舱当帧进水；无进水的干舱泵实际排水为 0。
			q_out_eff = minf(q_out_rated, q_in)
		var q_in_eff: float = q_in
		var q_rej: float = 0.0
		if v_cur >= v_max - WATER_EPS and q_in > q_out_eff:
			# 满舱截断：超出有效排水的进水被拒收。
			q_in_eff = q_out_eff
			q_rej = q_in - q_out_eff
		in_eff_sum += q_in_eff
		out_eff_sum += q_out_eff
		rej_sum += q_rej
	return {
		"in_vol": in_eff_sum, "out_vol": out_eff_sum, "net_vol": in_eff_sum - out_eff_sum,
		"rejected_vol": rej_sum,
		"rated_in_vol": rated_in_sum, "rated_pump_vol": rated_pump_sum,
		"rated_out_vol": rated_pump_sum + bail_rated_sum, "pump_vol": rated_pump_sum, "bail_vol": bail_rated_sum,
	}


func get_ship_single_hole_base_vol_per_sec() -> float:
	return VOL_PER_PCT * get_value("hole_leak_rate")


func get_ship_single_hole_eff_vol_per_sec() -> float:
	return VOL_PER_PCT * get_effective_leak_inflow_rate()


func _comp_fill_volume(compartment: Compartment) -> float:
	if compartment == null:
		return 0.0
	var total := 0.0
	for v: Variant in compartment.cell_fills.values():
		total += float(v)
	return total


func get_ship_water_volume() -> float:
	var total := 0.0
	for comp: Compartment in _compartments:
		total += comp.volume()
	return total


func get_ship_water_capacity_vol() -> float:
	var total := 0
	for comp: Compartment in _compartments:
		total += comp.cells.size()
	return float(total)


func _empty_ledger_bucket() -> Dictionary:
	return {"in_requested": 0.0, "in_accepted": 0.0, "in_rejected": 0.0,
		"pump_drained": 0.0, "captain_drained": 0.0, "crew_drained": 0.0, "dawn_drained": 0.0}


func _reset_water_ledger() -> void:
	_water_ledger = _empty_ledger_bucket()
	_comp_ledgers.clear()


func reset_water_ledger() -> void:
	_reset_water_ledger()


func _ledger_bucket_for(comp_id: int) -> Dictionary:
	if not _comp_ledgers.has(comp_id):
		_comp_ledgers[comp_id] = _empty_ledger_bucket()
	return _comp_ledgers[comp_id] as Dictionary


func _record_inflow_ledger(comp_id: int, requested: float, accepted: float) -> void:
	var rej: float = maxf(0.0, requested - accepted)
	for bucket: Dictionary in [_water_ledger, _ledger_bucket_for(comp_id)]:
		bucket["in_requested"] = float(bucket["in_requested"]) + requested
		bucket["in_accepted"] = float(bucket["in_accepted"]) + accepted
		bucket["in_rejected"] = float(bucket["in_rejected"]) + rej


func _record_drain_ledger(field: String, comp_id: int, vol: float) -> void:
	if vol <= 0.0:
		return
	for bucket: Dictionary in [_water_ledger, _ledger_bucket_for(comp_id)]:
		bucket[field] = float(bucket[field]) + vol


func get_water_ledger() -> Dictionary:
	if _water_ledger.is_empty():
		_reset_water_ledger()
	return _water_ledger.duplicate(true)


func get_compartment_water_ledger(comp_id: int) -> Dictionary:
	if not _comp_ledgers.has(comp_id):
		return _empty_ledger_bucket()
	return (_comp_ledgers[comp_id] as Dictionary).duplicate(true)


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
func is_power_device_cell(cell: Vector2i) -> bool:
	return _sources.has(cell) or _interlocks.has(cell) or _breaker_cells.has(cell)


func get_power_source_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in _sources.keys():
		out.append(c)
	out.sort()
	return out


func get_crew_breaker_target() -> Vector2i:
	return _crew_target


func is_in_breaker_range(stand_cell: Vector2i, target_cell: Vector2i) -> bool:
	if stand_cell.x < 0 or target_cell.x < 0 or _grid == null:
		return false
	if not CrewNavigator.can_stand(_grid, _ops, stand_cell):
		return false
	if _grid.deck_index(stand_cell.y) != _grid.deck_index(target_cell.y):
		return false
	return maxi(absi(stand_cell.x - target_cell.x), absi(stand_cell.y - target_cell.y)) <= REACH_RADIUS


## 进入新的船员模拟步：清除上一帧的单步推进锁，但不清持久合闸进度与稳定所有者标识。
func begin_crew_breaker_step(step_id: int = -1) -> void:
	if step_id >= 0:
		_crew_step_id = step_id
	else:
		_crew_step_id += 1
	_crew_step_lock_key = ""


func get_crew_breaker_owner_key() -> String:
	return _crew_breaker_owner_key


func get_crew_breaker_owner_cell() -> Vector2i:
	return _crew_breaker_owner_cell


## 校验原所有者是否仍有效：只用原所有者上次推进时记录的自身站位与状态，绝不用新调用者站位。
func _crew_owner_state_valid(avoid_cell: Vector2i) -> bool:
	if _crew_breaker_owner_key == "" or _crew_breaker_owner_cell.x < 0:
		return false
	return is_reset_target(_crew_target) and _crew_target != avoid_cell \
		and not (_crew_target == _target and _breaker_held_since_advance) \
		and is_in_breaker_range(_crew_breaker_owner_cell, _crew_target)


func advance_crew_breaker_reset(
	cell: Vector2i,
	delta: float,
	reset_duration_sec: float,
	target_cell: Vector2i = Vector2i(-1, -1),
	actor_id: int = 0,
	avoid_cell: Vector2i = Vector2i(-1, -1),
	owner_key: String = "",
	step_id: int = -1
) -> bool:
	_crew_step_explicit = step_id >= 0
	if step_id >= 0 and step_id != _crew_step_id:
		_crew_step_id = step_id
		_crew_step_lock_key = ""
	var explicit_target := target_cell.x >= 0 and target_cell.y >= 0
	var keyed := owner_key != "" or actor_id != 0
	var ckey := owner_key if owner_key != "" else ("id:%d" % actor_id if actor_id != 0 else "")
	if keyed and _crew_step_lock_key != "" and _crew_step_lock_key != ckey:
		return false
	if keyed and step_id >= 0 and _crew_step_lock_key == ckey:
		return false
	var owner_valid := _crew_owner_state_valid(avoid_cell)
	if keyed and _crew_breaker_owner_key != "" and _crew_breaker_owner_key != ckey and owner_valid:
		return false

	if not _is_power_tripped or _phase == GameCycle.Phase.SUMMARY:
		if _crew_breaker_owner_key == "" or _crew_breaker_owner_key == ckey:
			release_crew_breaker_reset()
		return false
	var target: Vector2i = target_cell if explicit_target else get_reachable_breaker_cell(cell, get_cell_center(cell))
	var valid_target: bool = target.x >= 0 and is_reset_target(target) and target != avoid_cell \
		and not (target == _target and _breaker_held_since_advance) \
		and is_in_breaker_range(cell, target)
	if not valid_target:
		if _crew_breaker_owner_key == "" or _crew_breaker_owner_key == ckey or not owner_valid:
			release_crew_breaker_reset()
		return false

	if target != _crew_target and _crew_breaker_progress > 0.0:
		_crew_breaker_progress = 0.0
	_crew_target = target
	_crew_breaker_owner_cell = cell
	if keyed:
		_crew_breaker_owner_key = ckey
		_crew_breaker_owner_id = actor_id
		_crew_step_lock_key = ckey
	else:
		_crew_breaker_owner_key = ""
		_crew_breaker_owner_id = 0
	_crew_breaker_held_since_advance = true
	if delta <= 0.0:
		return true
	var hold_sec: float = maxf(reset_duration_sec, 0.01)
	_crew_breaker_progress = clampf(_crew_breaker_progress + delta / hold_sec, 0.0, 1.0)
	if _crew_breaker_progress >= 1.0 - 0.0001:
		_reset_breaker(_crew_target)
	return true

## 通用船员中断合闸时清零独立合闸进度。
func _release_crew_owner_state(preserve_step_lock: bool = false) -> void:
	_crew_breaker_progress = 0.0
	_crew_breaker_held_since_advance = false
	_crew_breaker_owner_id = 0
	_crew_breaker_owner_key = ""
	_crew_breaker_owner_cell = Vector2i(-1, -1)
	if not preserve_step_lock:
		_crew_step_lock_key = ""


func release_crew_breaker_reset() -> void:
	_release_crew_owner_state(false)
func get_crew_breaker_reset_progress() -> float:
	return _crew_breaker_progress


func _reset_breaker(cell: Vector2i, auto_reset: bool = false, extra_faults: Array[Vector2i] = []) -> void:
	if _target == cell:
		release_breaker_reset()
	if _crew_target == cell:
		_release_crew_owner_state(_crew_step_explicit)
	# 联锁仅由盘或故障电源发起。只给本次复位（或自动复位整批）的设备加保护，整批只广播一次。
	var panels := active_interlocks()
	var linked := not panels.is_empty() and (panels.has(cell) or _sources.has(cell))
	var protection := maxf(get_value("overload_buffer_sec"), 0.0)
	var restored_sources: Dictionary = {}
	for fault in get_fault_cells():
		if linked or fault == cell or extra_faults.has(fault):
			_circuits[fault] = protection
			if not auto_reset and _sources.has(fault):
				restored_sources[fault] = true
	_distribute()
	# 手动合闸时，让新供电的泵有时间降水位，防止电源仍受保护但泵立刻跳闸。
	if not restored_sources.is_empty():
		for load_cell: Vector2i in _supply:
			var room := get_compartment_at(load_cell)
			if restored_sources.has(_supply[load_cell]) and room != null and room.effective_pump_cell == load_cell:
				_circuits[load_cell] = maxf(circuit_state(load_cell), RESET_PUMP_GRACE_SECONDS)
				_overload_buffer_timer = maxf(_overload_buffer_timer, RESET_PUMP_GRACE_SECONDS)
	_last_reset_was_auto = auto_reset
	EventBus.breaker_reset.emit()
	EventBus.overload_buffer_updated.emit(_overload_buffer_timer)
	if auto_reset:
		var quota: int = _get_auto_reset_quota()
		var remaining: int = maxi(0, quota - _auto_reset_used_today)
		EventBus.event_toast.emit("电路自动复位（今日剩余 %d 次）" % remaining, &"")
	_publish_flood()


## 最近一次 breaker_reset 是否来自每日自动复位（不计入船长复电贡献）。
func was_last_breaker_reset_auto() -> bool:
	return _last_reset_was_auto


func _get_auto_reset_quota() -> int:
	var raw: float = get_stat(STAT_POWER_AUTO_RESET_PER_DAY, 0.0)
	if not is_finite(raw):
		return 0
	return roundi(clampf(raw, 0.0, 2.0))


## 统一故障提交入口：水位延时到期与雷暴浪涌共用。
## 同模拟步已自动复位保护集合命中则跳过同帧二次跳闸；有余次时先扣 1 次额度并整批自动复位。
func _commit_fault_batch(cells: Array[Vector2i], fault_state: float) -> Dictionary:
	var active: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if _auto_reset_step_guard.has(cell):
			continue
		active.append(cell)
	if active.is_empty():
		return {"committed": false, "auto_reset": false}
	if _get_auto_reset_quota() - _auto_reset_used_today > 0:
		_auto_reset_used_today += 1
		for cell: Vector2i in active:
			_auto_reset_step_guard[cell] = true
			_circuits[cell] = fault_state
			_clear_trip_delay(cell)
		_reset_breaker(active[0], true, active)
		return {"committed": true, "auto_reset": true}
	for cell: Vector2i in active:
		_circuits[cell] = fault_state
		_clear_trip_delay(cell)
	return {"committed": true, "auto_reset": false}


func _clear_trip_delay(cell: Vector2i) -> void:
	_trip_delay_timers.erase(cell)
	_trip_delay_decrement_step.erase(cell)


## 查询设备格跳闸延时秒数（>= 0，经三层 local_stat 求值）。
func _power_trip_delay_seconds_at(cell: Vector2i) -> float:
	var delay: float = local_stat(cell, String(STAT_POWER_TRIP_DELAY_SECONDS), 0.0)
	if not is_finite(delay) or delay <= 0.0:
		return 0.0
	return minf(delay, 8.0)


## 水位/涉水过载跳闸延时缓冲：返回 true 表示仍在等待（不跳闸），false 表示可提交故障。
## 同一模拟步内对同一设备最多扣减一次 delta（第二次 _check_breaker_trip 只判定取消/确认）。
func _trip_delay_blocks_commit(source_cell: Vector2i, delay_sec: float) -> bool:
	if delay_sec <= 0.0:
		_clear_trip_delay(source_cell)
		return false
	var timer: float = float(_trip_delay_timers.get(source_cell, delay_sec))
	var marked_step: int = int(_trip_delay_decrement_step.get(source_cell, -2147483648))
	if marked_step != _trip_step_id:
		timer = maxf(timer - maxf(_trip_step_delta, 0.0), 0.0)
		_trip_delay_decrement_step[source_cell] = _trip_step_id
	_trip_delay_timers[source_cell] = timer
	if timer <= 0.00001:
		return false
	return true


func _check_breaker_trip() -> bool:
	var changed := false
	var actual_fault := false
	var pending_keys: Dictionary = {}

	# 1) 电源水位阈值 / 涉水过载（受跳闸延时缓冲影响）。
	var due_sources: Array[Vector2i] = []
	for p: Vector2i in get_surge_candidates():
		var comp := get_compartment_at(p)
		var over: bool = comp != null \
			and (not _grid.is_platform(p) or is_cell_wet(p)) \
			and comp.level >= get_compartment_effective_power_trip_threshold_pct(comp.id, p)
		if not over:
			continue
		if _auto_reset_step_guard.has(p):
			_clear_trip_delay(p)
			continue
		var delay: float = _power_trip_delay_seconds_at(p)
		if delay > 0.0 and _trip_delay_blocks_commit(p, delay):
			pending_keys[p] = true
			continue
		_clear_trip_delay(p)
		due_sources.append(p)
	if not due_sources.is_empty():
		var result: Dictionary = _commit_fault_batch(due_sources, WATER_FAULT)
		if bool(result.get("committed", false)):
			changed = true
			if bool(result.get("auto_reset", false)):
				pass
			else:
				actual_fault = true
				_distribute()

	# 2) 短路释放配额后，继续核查刚接通的下一台泵（同受延时缓冲约束）。
	var pump_guard: int = 0
	while pump_guard < 64:
		pump_guard += 1
		var due_pumps: Array[Vector2i] = []
		for b: Vector2i in _supply.keys():
			var comp := get_compartment_at(b)
			if comp == null or comp.effective_pump_cell != b:
				continue
			if circuit_state(b) != 0:
				continue
			if _grid.is_platform(b) and not is_cell_wet(b):
				continue
			if comp.level < get_compartment_effective_power_trip_threshold_pct(comp.id, b):
				continue
			var supply_source: Vector2i = _supply.get(b, Vector2i(-1, -1)) as Vector2i
			var timer_cell: Vector2i = supply_source if supply_source.x >= 0 else b
			if _auto_reset_step_guard.has(b) or _auto_reset_step_guard.has(supply_source):
				_clear_trip_delay(timer_cell)
				continue
			var delay: float = _power_trip_delay_seconds_at(timer_cell)
			if delay > 0.0 and _trip_delay_blocks_commit(timer_cell, delay):
				pending_keys[timer_cell] = true
				continue
			_clear_trip_delay(timer_cell)
			due_pumps.append(b)
		if due_pumps.is_empty():
			break
		var pump_result: Dictionary = _commit_fault_batch(due_pumps, WATER_FAULT)
		if not bool(pump_result.get("committed", false)):
			break
		changed = true
		if bool(pump_result.get("auto_reset", false)):
			# 自动复位已由 _reset_breaker 内 _distribute 处理；继续检查其余泵，受保护集合防止同帧二次跳闸。
			continue
		actual_fault = true
		_distribute()

	# 3) 水位回落至阈值下 / 失去有效供电 / 被移除：立即清除对应延时记录（不消耗自动复位额度）。
	for key_var: Variant in _trip_delay_timers.keys():
		var key: Vector2i = key_var as Vector2i
		if not pending_keys.has(key) or not _sources.has(key) or circuit_state(key) != 0:
			_clear_trip_delay(key)

	if actual_fault:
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
	_trip_step_id += 1
	_bail_step_serial += 1
	_trip_step_delta = delta
	_auto_reset_step_guard.clear()
	# 两个修饰器栈必须各自独立 tick，禁止用 or 短路导致第二个栈漏计该帧。
	var pump_tick_changed: bool = _pump_modifiers.tick(delta) > 0
	var stat_tick_changed: bool = _stat_modifiers.tick(delta) > 0
	var changed: bool = pump_tick_changed or stat_tick_changed
	if _advance_pump_impairments(delta):
		changed = true
	if stat_tick_changed:
		mark_power_distribution_dirty()
	flush_power_distribution_if_dirty()

	if _phase == GameCycle.Phase.NIGHT:
		for key: Variant in _leak_cells.keys():
			var leak_cell: Vector2i = key as Vector2i
			var compartment: Compartment = get_compartment_at(leak_cell)
			if compartment == null:
				continue
			var leak_rate: float = get_compartment_effective_leak_inflow_rate(compartment.id, leak_cell)
			_add_inflow(compartment, leak_rate * delta, leak_cell)
			changed = true
		if not _exposed_roof_inflow_sources.is_empty():
			for compartment: Compartment in _compartments:
				var roof_rate: float = get_exposed_roof_inflow_rate(compartment.id)
				if roof_rate > 0.0:
					_add_inflow(compartment, roof_rate * delta)
					changed = true
		if not _zone_passive_seepage_sources.is_empty():
			for compartment: Compartment in _compartments:
				var seep_rate: float = get_zone_passive_seepage_rate(compartment.id)
				if seep_rate > 0.0:
					_add_inflow(compartment, seep_rate * (float(maxi(compartment.total_columns, 1)) / 4.0) * delta)
					changed = true

	if _check_breaker_trip():
		changed = true
	for compartment: Compartment in _compartments:
		if compartment.effective_pump_count <= 0 or compartment.level <= 0.0:
			continue
		var drain_rate: float = get_compartment_effective_pump_drain_rate(compartment.id)
		if drain_rate <= 0.0:
			continue
		var q_pump_vol: float = VOL_PER_PCT * drain_rate
		var pump_drained_v: float = _remove_settled_volume(
			compartment,
			q_pump_vol * delta,
			compartment.effective_pump_cell
		)
		_record_drain_ledger("pump_drained", compartment.id, pump_drained_v)
		changed = true


	if _manual_bail_timer > 0.0:
		_manual_bail_timer = maxf(_manual_bail_timer - delta, 0.0)
		if _manual_bail_timer <= 0.0:
			_manual_bail_compartment_id = -1
	for cb_key: Variant in _crew_bail_rates.keys():
		var entry: Dictionary = _crew_bail_rates[cb_key] as Dictionary
		entry["timer"] = maxf(float(entry.get("timer", 0.0)) - delta, 0.0)
		if float(entry["timer"]) <= 0.0:
			_crew_bail_rates.erase(cb_key)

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
	flood_step_completed.emit()


func set_phase(new_phase: int) -> void:
	var entering_new_day: bool = new_phase == GameCycle.Phase.DAY and _phase != GameCycle.Phase.DAY
	_phase = new_phase
	if new_phase != GameCycle.Phase.NIGHT:
		clear_all_pump_impairments()
		clear_zone_inflow_modifiers()
	_surged_windows.clear()
	_leak_cells.clear()
	clear_manual_bail()
	_crew_bail_rates.clear()
	_auto_reset_step_guard.clear()
	_trip_delay_timers.clear()
	_trip_delay_decrement_step.clear()
	if entering_new_day:
		# 仅在真实进入新 Phase.DAY 时清零；读档恢复走 restore_snapshot/restore_phase，绝不清零。
		_auto_reset_used_today = 0
	if new_phase != GameCycle.Phase.NIGHT:
		release_breaker_reset()
		release_crew_breaker_reset()
	if new_phase == GameCycle.Phase.NIGHT:
		_power_restored_at_dawn = false
		rebuild_topology()
	elif new_phase == GameCycle.Phase.SUMMARY:
		apply_dawn_settlement()
	else:
		_publish_flood()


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
			_last_dawn_drained_vol = 0.0
			return {"damaged": true, "drained": 0.0, "drained_vol": 0.0, "power_restored": false}

	var ratio := dawn_drain_ratio()
	var drained: float = 0.0
	var dawn_drained_vol_total := 0.0
	for compartment: Compartment in _compartments:
		var before: float = compartment.level
		var v_before := _comp_fill_volume(compartment)
		var seed := compartment.cell_fills.duplicate()
		var scale: float = clampf(1.0 - ratio, 0.0, 1.0)
		for cell_var: Variant in seed.keys():
			seed[cell_var as Vector2i] = float(seed[cell_var as Vector2i]) * scale
		_settle_compartment(compartment, seed)
		drained += before - compartment.level
		var d_vol: float = maxf(0.0, v_before - _comp_fill_volume(compartment))
		dawn_drained_vol_total += d_vol
		_record_drain_ledger("dawn_drained", compartment.id, d_vol)
	_last_dawn_drained_vol = dawn_drained_vol_total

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
			_last_reset_was_auto = false
			EventBus.breaker_reset.emit()
			EventBus.overload_buffer_updated.emit(0.0)
		elif had_buffer:
			EventBus.overload_buffer_updated.emit(0.0)

	_publish_flood()
	return {"damaged": damaged, "drained": drained, "drained_vol": dawn_drained_vol_total, "power_restored": _power_restored_at_dawn}


# —— 自检与调试 ——

## 直接设定某一格所在分舱的水位（自检与调试用）。水量按液面水盆结算。
func set_level_at(cell: Vector2i, level: float) -> void:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return
	var target_level: float = clampf(level, 0.0, 100.0)
	var target_volume: float = target_level * compartment.cells.size() / 100.0
	var current_volume: float = 0.0
	for value: Variant in compartment.cell_fills.values():
		current_volume += float(value)
	var seed := compartment.cell_fills.duplicate()
	var delta: float = target_volume - current_volume
	if delta > WATER_EPS:
		seed[cell] = float(seed.get(cell, 0.0)) + delta
	elif delta < -WATER_EPS:
		_drain_seed_volumes(seed, compartment, -delta, cell)
	_settle_compartment(compartment, seed)
	compartment.refresh_level_from_fills()
	_publish_flood()


## 向某一格所在分舱注入原始水量（自检与调试用）。
func add_raw_water(cell: Vector2i, raw: float) -> void:
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return
	_add_raw(compartment, raw, cell)
	_publish_flood()


# —— EventBus 订阅 ——

const LEAK_SPAWN_SURGE_BASE: float = 4.0
const HULL_DAMAGED_SOURCE_ID: StringName = &"hull_status:damaged"
const HULL_CRITICAL_SOURCE_ID: StringName = &"hull_status:critical"


## 读档恢复活动破洞时由沙盒调用：仅登记漏点，不重放生成瞬时涌水。
func set_leak_spawn_surge_suppressed(suppressed: bool) -> void:
	_leak_spawn_surge_suppressed = suppressed


## 普通破洞生成瞬涌：m_s = clamp(L_j / B, 0.55, 5/B)，ΔV = VOL_PER_PCT * 4.0 * m_s（常世 0.32 vol、怒海 0.464 vol）。
## 严格守卫：仅普通破洞（leak）允许注入；破窗/撞窗（window_threat / window_breach）等其他危机类型一律拒绝。
func inject_leak_spawn_surge(cell: Vector2i, kind: StringName = LEAK_KIND) -> bool:
	if kind != LEAK_KIND:
		return false
	var compartment: Compartment = get_compartment_at(cell)
	if compartment == null:
		return false
	var eff_leak_rate: float = get_compartment_effective_leak_inflow_rate(compartment.id, cell)
	var base_hole_rate: float = maxf(get_value("hole_leak_rate"), 0.01)
	var rate_ratio: float = clampf(eff_leak_rate / base_hole_rate, MIN_LEAK_INFLOW_MULT, 5.0 / base_hole_rate)
	var raw_surge: float = LEAK_SPAWN_SURGE_BASE * rate_ratio
	_add_raw(compartment, raw_surge, cell)
	_publish_flood()
	return true


## 低船体「船体受损 / 船体重损」增漏阈值同步（<=50% 为 +10%，<=25% 为 +20%，>50% 清除）。
func sync_hull_damage_inflow_penalty(hull: int, hull_max: int) -> void:
	if hull_max <= 0:
		return
	if hull <= int(floor(float(hull_max) * 0.25 + 1e-6)):
		remove_stat_modifier(HULL_DAMAGED_SOURCE_ID, STAT_LEAK_INFLOW_RATE)
		set_stat_modifier(HULL_CRITICAL_SOURCE_ID, STAT_LEAK_INFLOW_RATE, ModifierStack.Op.MULT, 0.20)
	elif hull <= int(floor(float(hull_max) * 0.50 + 1e-6)):
		remove_stat_modifier(HULL_CRITICAL_SOURCE_ID, STAT_LEAK_INFLOW_RATE)
		set_stat_modifier(HULL_DAMAGED_SOURCE_ID, STAT_LEAK_INFLOW_RATE, ModifierStack.Op.MULT, 0.10)
	else:
		remove_stat_modifier(HULL_DAMAGED_SOURCE_ID, STAT_LEAK_INFLOW_RATE)
		remove_stat_modifier(HULL_CRITICAL_SOURCE_ID, STAT_LEAK_INFLOW_RATE)


func _on_hull_changed(hull: int, hull_max: int) -> void:
	sync_hull_damage_inflow_penalty(hull, hull_max)


func _on_hazard_spawned(kind: StringName, cell: Vector2i) -> void:
	if kind == LEAK_KIND:
		add_leak(cell)
		if not _leak_spawn_surge_suppressed:
			inject_leak_spawn_surge(cell, kind)
	elif kind == &"window_breach":
		# 定向破窗只走舷窗瞬时涌水，绝不注入破洞 4% 拍浪涌水。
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
		var fills_data: Array = []
		for cell: Vector2i in compartment.cells:
			cells_data.append([cell.x, cell.y])
			var fill: float = float(compartment.cell_fills.get(cell, 0.0))
			if fill > WATER_EPS:
				fills_data.append([cell.x, cell.y, fill])
		comp_list.append({
			"level": compartment.level,
			"capacity_factor": compartment.capacity_factor,
			"cells": cells_data,
			"fills": fills_data,
		})
	return {
		"version": 3,
		"circuits": _circuits.keys().map(func(p: Vector2i) -> Array: return [p.x, p.y, circuit_state(p)]),
		# 瞬灌已触发标记（撞窗/破窗生成时登记）：随船况快照持久化，读档恢复后同一危机不重复触发瞬灌。
		"surged_windows": export_surged_windows(),
		"target": [_target.x, _target.y],
		"crew_target": [_crew_target.x, _crew_target.y],
		"crew_progress": _crew_breaker_progress,
		"crew_breaker_owner": _crew_breaker_owner_id,
		"crew_owner_key": _crew_breaker_owner_key,
		"crew_owner_cell": [_crew_breaker_owner_cell.x, _crew_breaker_owner_cell.y],
		"compartments": comp_list,
		"pending_raw": _pending_raw,
		"is_power_tripped": _is_power_tripped,
		"overload_buffer_timer": _overload_buffer_timer,
		"last_buffer_second": _last_buffer_second,
		"breaker_progress": _breaker_progress,
		"power_restored_at_dawn": _power_restored_at_dawn,
		"auto_reset_used_today": _auto_reset_used_today,
		"trip_delay_timers": _export_trip_delay_timers(),
	}


func _export_trip_delay_timers() -> Array:
	var result: Array = []
	var keys: Array[Vector2i] = []
	for key_var: Variant in _trip_delay_timers.keys():
		keys.append(key_var as Vector2i)
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y if a.y != b.y else a.x < b.x)
	for key: Vector2i in keys:
		var sec: float = float(_trip_delay_timers.get(key, 0.0))
		if is_finite(sec) and sec > 0.0:
			result.append({"x": key.x, "y": key.y, "sec": sec})
	return result


func _restore_trip_delay_timers(raw: Variant) -> void:
	_trip_delay_timers.clear()
	_trip_delay_decrement_step.clear()
	if not (raw is Array):
		return
	for item_var: Variant in raw as Array:
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var as Dictionary
		var x_var: Variant = item.get("x", null)
		var y_var: Variant = item.get("y", null)
		var sec_var: Variant = item.get("sec", null)
		if not (x_var is int or x_var is float) or not (y_var is int or y_var is float):
			continue
		if not (sec_var is int or sec_var is float):
			continue
		var sec_f: float = float(sec_var)
		if not is_finite(sec_f) or sec_f <= 0.0:
			continue
		var key := Vector2i(int(x_var), int(y_var))
		_trip_delay_timers[key] = sec_f


## 从快照原子恢复水密分舱拓扑、残余水位与抽水泵生效/超限状态。
func restore_snapshot(data: Dictionary) -> void:
	if data.is_empty():
		return
	clear_overflow_spills()
	clear_water_transfers()
	_pending_raw = float(data.get("pending_raw", 0.0))
	_is_power_tripped = bool(data.get("is_power_tripped", false))
	_overload_buffer_timer = float(data.get("overload_buffer_timer", 0.0))
	_last_buffer_second = int(data.get("last_buffer_second", -1))
	release_breaker_reset()
	_power_restored_at_dawn = bool(data.get("power_restored_at_dawn", false))
	# 读档恢复：可选字段缺省 0 / 空数组，兼容旧版 v1~v3 快照；绝不清零已保存的每日自动复位计数。
	_auto_reset_used_today = maxi(0, int(data.get("auto_reset_used_today", 0)))
	_auto_reset_step_guard.clear()
	_last_reset_was_auto = false
	if data.has("surged_windows"):
		_surged_windows.clear()
		var raw_surged: Variant = data.get("surged_windows", [])
		if raw_surged is Array:
			for pair_var: Variant in raw_surged as Array:
				if pair_var is Array and (pair_var as Array).size() >= 2:
					var pair: Array = pair_var as Array
					_surged_windows[Vector2i(int(pair[0]), int(pair[1]))] = true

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
		_crew_breaker_owner_id = int(data.get("crew_breaker_owner", 0))
		_crew_breaker_owner_key = str(data.get("crew_owner_key", ""))
		var ocell_raw: Variant = data.get("crew_owner_cell", [-1, -1])
		var ocell_arr: Array = ocell_raw as Array if ocell_raw is Array else [-1, -1]
		if ocell_arr.size() >= 2:
			_crew_breaker_owner_cell = Vector2i(int(ocell_arr[0]), int(ocell_arr[1]))
		_crew_step_lock_key = ""
		_crew_step_explicit = false
	else:
		for p: Vector2i in _breaker_cells:
			_circuits[p] = old_state
	_restore_trip_delay_timers(data.get("trip_delay_timers", []))
	_distribute()
	EventBus.overload_buffer_updated.emit(_overload_buffer_timer)

	var raw_comps: Variant = data.get("compartments", [])
	if raw_comps is Array:
		var version: int = int(data.get("version", 1))
		var fill_by_cell := {}
		for entry_var: Variant in raw_comps as Array:
			if not (entry_var is Dictionary):
				continue
			var entry: Dictionary = entry_var as Dictionary
			var saved_level: float = clampf(float(entry.get("level", 0.0)), 0.0, 100.0)
			var fill_map := {}
			if version >= 3:
				for triple_var: Variant in entry.get("fills", []) as Array:
					if triple_var is Array and (triple_var as Array).size() >= 3:
						var triple: Array = triple_var as Array
						fill_map[Vector2i(int(triple[0]), int(triple[1]))] = clampf(float(triple[2]), 0.0, 1.0)
			var raw_cells: Variant = entry.get("cells", [])
			if not (raw_cells is Array):
				continue
			# v3 快照带每格真实填充（保留水盆分布）；若快照来自直接改 level 或旧格式，
			# fills 为空时退回按舱均水位铺开，保证旧/调试态读档不丢水。
			var use_uniform_fill: bool = version < 3 or (fill_map.is_empty() and saved_level > 0.0)
			for pair_var: Variant in raw_cells as Array:
				if pair_var is Array and (pair_var as Array).size() >= 2:
					var pair: Array = pair_var as Array
					var cell: Vector2i = Vector2i(int(pair[0]), int(pair[1]))
					if _cell_index.has(cell):
						var saved_fill: float = saved_level / 100.0 if use_uniform_fill else float(fill_map.get(cell, 0.0))
						fill_by_cell[cell] = saved_fill
		# 旧墙消失时可能有多舱合并：按格种水量做液面水盆结算，水量严格守恒。
		for compartment: Compartment in _compartments:
			var seed := {}
			for p in compartment.cells:
				var f: float = float(fill_by_cell.get(p, 0.0))
				if f > WATER_EPS:
					seed[p] = f
			# level 仅由实际恢复的 cell_fills 经液面结算派生，不用快照外部 level 覆盖重算值。
			_settle_compartment(compartment, seed)
	for compartment: Compartment in _compartments:
		if compartment.basins.is_empty() and not compartment.cells.is_empty():
			_settle_compartment(compartment, compartment.cell_fills)
		compartment.refresh_level_from_fills()

	_reset_water_ledger()
	_publish_topology()
	# 读档完成后标记配电缓存失效，并在统一刷新点批量执行一次 _distribute()。
	mark_power_distribution_dirty()
	flush_power_distribution_if_dirty()


func restore_phase(phase: int, surged: Array) -> void:
	_phase = phase
	clear_leaks()
	clear_manual_bail()
	_surged_windows.clear()
	for pair: Array in surged:
		_surged_windows[Vector2i(pair[0], pair[1])] = true


func export_surged_windows() -> Array:
	return _surged_windows.keys().map(func(p: Vector2i) -> Array: return [p.x, p.y])


## 指定格是否已登记瞬灌标记（诊断 / 存读档幂等自检）。
func is_window_surge_marked(cell: Vector2i) -> bool:
	return _surged_windows.has(cell)


## 第 6B 棒 BUILD_UNDO：导出不随 Ctrl+Z 回滚的水电每日状态。
func export_undo_daily_state() -> Dictionary:
	return {
		"auto_reset_used_today": _auto_reset_used_today,
		"trip_delay_timers": _trip_delay_timers.duplicate(),
	}


## 第 6B 棒 BUILD_UNDO：撤销恢复网格/水位后，保留当前 auto_reset_used_today，
## 且 trip_delay_timers 仅保留存续（仍是电源设备）且仍满足延时条件的当前计时。
func restore_undo_daily_state(state: Dictionary) -> void:
	_auto_reset_used_today = maxi(0, int(state.get("auto_reset_used_today", _auto_reset_used_today)))
	_trip_delay_timers.clear()
	_trip_delay_decrement_step.clear()
	var kept: Variant = state.get("trip_delay_timers", null)
	if not (kept is Dictionary):
		return
	var kept_map: Dictionary = kept as Dictionary
	for key_var: Variant in kept_map.keys():
		if not (key_var is Vector2i):
			continue
		var key: Vector2i = key_var as Vector2i
		var sec_raw: Variant = kept_map[key_var]
		if not (sec_raw is int or sec_raw is float):
			continue
		var sec_f: float = float(sec_raw)
		if not is_finite(sec_f) or sec_f <= 0.0:
			continue
		if not _sources.has(key) or circuit_state(key) != 0:
			continue
		_trip_delay_timers[key] = sec_f
