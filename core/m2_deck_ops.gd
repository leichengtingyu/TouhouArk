class_name M2DeckOps
extends RefCounted
## 每层只有脚格和头格。结构连通、通行、积水分别查询船舱与接缝。
## 独立调用在操作结束时通知分舱。建造和读档事务通过 grid_changed 统一提交。
signal compartments_changed

const KIND_CORE: StringName = &"core_platform"
const KIND_HORIZONTAL: StringName = &"expand_deck_horizontal"
const KIND_UPPER: StringName = &"build_upper_deck"
## 校验结果码。
const OK: StringName = &"ok"
const ERR_OUT_OF_BOUNDS: StringName = &"out_of_bounds"
const ERR_OCCUPIED: StringName = &"occupied"
const ERR_WRONG_ROW: StringName = &"wrong_row"
const ERR_NO_SUPPORT: StringName = &"no_support"
const ERR_NOT_ADJACENT: StringName = &"not_adjacent"
const ERR_CORE_PLATFORM: StringName = &"core_platform"
const ERR_NOT_OUTERMOST: StringName = &"not_outermost"
const ERR_LOAD_BEARING: StringName = &"load_bearing"
const ERR_NO_TARGET: StringName = &"no_target"
## 拆除后会让剩余结构与 Deck 0 断开（空中孤岛）。
const ERR_DISCONNECT: StringName = &"disconnect"
## 塞钱箱（总电闸）不可拆除。
const ERR_BREAKER_BOX: StringName = &"breaker_box"
## 最后一座电源等关键设施受保护，禁止拆除。
const ERR_KEY_FACILITY_PROTECTED: StringName = &"key_facility_protected"
## 拆除甲板后会令自然船员编制槽位低于当前在船总人数。
const ERR_CREW_CAPACITY: StringName = &"crew_capacity"
## 目标列不在已建成舱室内部。
const ERR_NOT_INTERIOR: StringName = &"not_interior"
## 目标列位于船体最外侧边界，不可砌隔墙。
const ERR_OUTER_BOUNDARY: StringName = &"outer_boundary"
## 目标列属于梯井列，禁止封堵。
const ERR_LADDER_WELL: StringName = &"ladder_well"
## 外部挑台校验。
const ERR_CANTILEVER_LIMIT: StringName = &"cantilever_limit"
const ERR_CANTILEVER_CHAIN: StringName = &"cantilever_chain"
const ERR_CANTILEVER_DEPENDENCY: StringName = &"cantilever_dependency"
const ERR_CANTILEVER_SUPPORT: StringName = &"cantilever_support"
const ERR_CANTILEVER_ABOVE_CABIN: StringName = &"cantilever_above_cabin"
const ERR_CANTILEVER_NO_ANCHOR: StringName = &"cantilever_no_anchor"
const ERR_CANTILEVER_BLOCKED_BY_EDGE_FACILITY: StringName = &"cantilever_blocked_by_edge_facility"
## 通用防重叠词条：家具摆放 / 建梯 / 架台 / 拆板双向校验共用，不绑定具体家具 ID。
const TRAIT_NO_LADDER_OVERLAP: String = "no_ladder_overlap"
const TRAIT_NO_PLATFORM_OVERLAP: String = "no_platform_overlap"
## 室内纯壁挂：免除脚底甲板/平台支撑，仍必须落在已建成室内舱室背景墙内，且不压在甲板承重上。
const TRAIT_NO_FLOOR_SUPPORT_REQUIRED: String = "no_floor_support_required"
## 严格独占：不得与任何其他家具（含壁挂件）同格重叠。
const TRAIT_NO_FURNITURE_OVERLAP: String = "no_furniture_overlap"
const ERR_NO_LADDER_OVERLAP: StringName = &"no_ladder_overlap"
const ERR_NO_PLATFORM_OVERLAP: StringName = &"no_platform_overlap"

static var BREAKER_BOX_BLOCK_ID: StringName:
	get:
		for card: Dictionary in ConfigLoader.load_dict("res://data/m2_config.json").blocks_extra:
			if card.get("traits", []).has(BREAKER_BOX_TRAIT):
				return StringName(card.id)
		return &""
const BREAKER_BOX_TRAIT: String = "main_breaker"

## 拆除信息里的类型标记。
const REMOVE_NONE: StringName = &"none"
const REMOVE_FURNITURE: StringName = &"furniture"
const REMOVE_LADDER: StringName = &"ladder"
const REMOVE_DECK: StringName = &"deck"
const REMOVE_FLOOR: StringName = &"interdeck_floor"
const REMOVE_PARTITION: StringName = &"partition"
const REMOVE_PLATFORM: StringName = &"platform"
const REMOVE_CANTILEVER: StringName = &"cantilever"

## 拆除被拒时的补充提示码（没有补充信息时为 DETAIL_NONE）。
const DETAIL_NONE: StringName = &""
## 拆掉之后会留下失去梯子水平连通的悬空高架平台。
const DETAIL_PLATFORM_CHAIN: StringName = &"platform_chain"

## 四邻域偏移。
const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
]

## 平台 / 楼板防重叠探测：自身格 + 紧邻四格（共享边的相邻格）。
const OVERLAP_PROBE_OFFSETS: Array[Vector2i] = [
	Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
]

## 一层甲板的行信息。
class DeckInfo:
	extends RefCounted

	var index: int = 0
	## 上半行（头顶净空 / 舷窗所在行）。
	var window_row: int = 0
	## 承重底行（玩家站立的一排）。
	var floor_row: int = 0


var physics: ShipPhysics
signal cantilever_refunded(amount: int)

var _grid: GridModel = null
var _registry: DeckRegistry = null
var _decks: Array[DeckInfo] = []
var _ladder_rows: Array[int] = []
var _cost_expand: int = 10
var _cost_ladder: int = 8
var _cost_upper: int = 12
var _cost_platform: int = 3
var _cost_cantilever: int = 4
var _cost_partition: int = 3
var _refund_deck_rate: float = 0.8
var _refund_ladder_rate: float = 0.8
var _refund_platform_rate: float = 0.8
var _refund_cantilever_rate: float = 0.8
var _leak_deck_index: int = 0
var _reserved_edge_columns: int = 1
## 动态船体上限参数。
var _base_hull_hp: int = 3
var _hull_hp_per_2_columns: int = 1
var _max_hull_hp_cap: int = 20
var _hull_repair_cost: int = 10
## 动态难度甲板格折算：3F 及以上（deck_index >= _dd_high_deck_min_index）按 _dd_high_deck_cell_weight 计权。
var _dd_high_deck_min_index: int = 2
var _dd_high_deck_cell_weight: float = 0.6
var _furniture_cost_cache: Dictionary = {}


## 绑定网格与 M2 配置。
var flush_layout: FlushHullLayout
var _edge_cards: Dictionary


func setup(grid: GridModel, config: Dictionary, flush_hull := false) -> bool:
	flush_layout = FlushHullLayout.new(grid) if flush_hull else null
	_grid = grid
	_grid.inset_window_check = has_inset_window if flush_hull else Callable()
	_edge_cards = BlockCatalog.load_edges()
	physics = ShipPhysics.new(config.ship_physics) if config.has("ship_physics") else null
	_registry = DeckRegistry.new()

	var decks_cfg: Dictionary = ConfigLoader.get_dict(config, "decks")
	_grid.base_y = ConfigLoader.get_int(decks_cfg, "base_floor_row", grid.height - 1)
	_decks.clear()
	_ladder_rows.clear()
	for i in ConfigLoader.get_int(decks_cfg, "max_decks", 1):
		_add_deck()
	# 额外保留顶棚上方两格，让最顶层封闭船舱的露天顶甲板可站立。
	_grid.set_top_extent(maxi(0, -_decks.back().window_row + 2))

	var build: Dictionary = ConfigLoader.get_dict(config, "build")
	_cost_expand = ConfigLoader.get_int(build, "expand_deck_horizontal", 10)
	_cost_ladder = ConfigLoader.get_int(build, "build_ladder", 8)
	_cost_upper = ConfigLoader.get_int(build, "build_upper_deck", 12)
	_cost_platform = ConfigLoader.get_int(build, "build_platform", 3)
	_cost_cantilever = ConfigLoader.get_int(build, "build_cantilever", 4)
	_cost_partition = ConfigLoader.get_int(build, "build_partition", 3)

	var furniture_costs: Dictionary = ConfigLoader.get_dict(build, "furniture")
	set_furniture_costs(furniture_costs)

	var refund: Dictionary = ConfigLoader.get_dict(config, "refund")
	_refund_deck_rate = clampf(ConfigLoader.get_float(refund, "deck", 0.8), 0.0, 1.0)
	_refund_ladder_rate = clampf(ConfigLoader.get_float(refund, "ladder", 0.8), 0.0, 1.0)
	_refund_platform_rate = clampf(ConfigLoader.get_float(refund, "platform", 0.8), 0.0, 1.0)
	_refund_cantilever_rate = clampf(ConfigLoader.get_float(refund, "cantilever", 0.8), 0.0, 1.0)

	var crisis: Dictionary = ConfigLoader.get_dict(config, "crisis")
	_leak_deck_index = ConfigLoader.get_int(crisis, "leak_deck_index", 0)

	var boundary: Dictionary = ConfigLoader.get_dict(config, "boundary")
	_reserved_edge_columns = maxi(ConfigLoader.get_int(boundary, "reserve_edge_columns", 1), 0)

	var hull: Dictionary = ConfigLoader.get_dict(config, "hull")
	_base_hull_hp = maxi(ConfigLoader.get_int(hull, "base_hull_hp", 3), 1)
	_hull_hp_per_2_columns = maxi(ConfigLoader.get_int(hull, "hull_hp_per_2_columns", 1), 0)
	_max_hull_hp_cap = maxi(ConfigLoader.get_int(hull, "max_hull_hp_cap", 20), _base_hull_hp)
	_hull_repair_cost = maxi(ConfigLoader.get_int(hull, "hull_repair_cost", 10), 0)
	var dd_cfg: Dictionary = ConfigLoader.get_dict(config, "dynamic_difficulty")
	_dd_high_deck_min_index = maxi(ConfigLoader.get_int(dd_cfg, "high_deck_min_index", 2), 0)
	_dd_high_deck_cell_weight = clampf(ConfigLoader.get_float(dd_cfg, "high_deck_cell_weight", 0.6), 0.0, 1.0)
	return true


func _add_deck() -> void:
	var info := DeckInfo.new()
	info.index = _decks.size()
	info.floor_row = _grid.cell_y(info.index * GridModel.ROWS_PER_DECK)
	info.window_row = info.floor_row - 1
	if info.index > 0:
		_ladder_rows.append(info.floor_row + 1)
	_decks.append(info)


func get_registry() -> DeckRegistry:
	return _registry


func get_decks() -> Array[DeckInfo]:
	return _decks


## 某一层实际已建的列（升序）：两座独立塔楼之间的空隙不在其中。
func get_built_columns(deck_index: int) -> Array[int]:
	if _registry == null:
		return []
	return _registry.get_built_columns(deck_index)


## 某一层某一列是否真的建了甲板。
func has_built_column(deck_index: int, column: int) -> bool:
	if _registry == null:
		return false
	return _registry.has_column(deck_index, column)


## 这一格所在列是不是真的建了甲板（按列独立判定，不看 min_x / max_x 包络）。
func is_built_column_at(cell: Vector2i) -> bool:
	var foot := _grid.floor_cell(cell)
	return has_built_column(_grid.deck_index(cell.y), cell.x) and _grid.has_cabin(foot)


func get_ladder_rows() -> Array[int]:
	return _ladder_rows


func get_cost_expand(column: int = -1) -> int:
	return _cost_expand + _surcharge(0, column)


func _surcharge(deck_index: int, column: int) -> int:
	if physics == null or column < 0:
		return 0
	return physics.surcharge(get_built_columns(deck_index), column)


func get_cost_ladder() -> int:
	return _cost_ladder


func get_cost_upper(deck_index: int = -1, column: int = -1) -> int:
	return _cost_upper + _surcharge(deck_index, column)


func get_cost_platform() -> int:
	return _cost_platform


func get_cost_partition() -> int:
	return _cost_partition


func get_refund_deck_rate() -> float:
	return _refund_deck_rate


func furniture_step(card: BlockDefinition) -> int:
	if not card.cell_offsets.is_empty():
		return 1
	if card.size.y > 1 and (card.allows_zone("roof") or card.allows_zone("cantilever")):
		return -1
	return -1 if card.size.y > GridModel.ROWS_PER_DECK else 1


func hull_edges() -> Vector2i:
	var limits := Vector2i(_grid.width, -1)
	for deck in _decks:
		var columns := get_built_columns(deck.index)
		if not columns.is_empty():
			limits.x = mini(limits.x, columns.front())
			limits.y = maxi(limits.y, columns.back())
	return limits


func _covers_open_sky(cell: Vector2i) -> bool:
	for y in range(cell.y, _grid.height):
		if _grid.has_trait_at(Vector2i(cell.x, y), "open_sky_only"):
			return true
	return false


## 所有甲板的承重底行（玩家可行走的行）。
func get_ground_rows() -> Array[int]:
	var rows: Array[int] = []
	for deck: DeckInfo in _decks:
		rows.append(deck.floor_row)
	return rows


## 搭出开局世界：初始核心破板 + 初始外缘舷窗，其余是虚空。
func build_initial_world(config: Dictionary) -> bool:
	if _grid == null:
		return false
	var initial: Dictionary = ConfigLoader.get_dict(config, "initial")
	var core: Dictionary = ConfigLoader.get_dict(initial, "core_platform")

	var x_from: int = ConfigLoader.get_int(core, "x_from", 4)
	var x_to: int = ConfigLoader.get_int(core, "x_to", 7)
	var y_from: int = ConfigLoader.get_int(core, "y_from", 7)
	var y_to: int = ConfigLoader.get_int(core, "y_to", 8)

	_grid.fill(GridModel.CellType.VOID)

	var cells: Array[Vector2i] = []
	for y: int in range(y_from, y_to + 1):
		for x: int in range(x_from, x_to + 1):
			var cell: Vector2i = Vector2i(x, y)
			if not _grid.is_in_bounds(cell):
				push_warning("M2DeckOps: 核心破板越界 %s" % cell)
				continue
			_grid.set_cell_type(cell, GridModel.CellType.FLOOR)
			cells.append(cell)

	var core_deck: int = _deck_index_of_row(y_to)
	_registry.add_segment(KIND_CORE, cells, 0, core_deck, x_from, true)
	# 核心破板按列登记：已建列集合是逐列的真源，不靠 [min_x, max_x] 猜。
	for x: int in range(x_from, x_to + 1):
		_registry.add_built_column(core_deck, x)

	var windows_raw: Variant = initial.get("windows", null)
	if typeof(windows_raw) == TYPE_ARRAY:
		var windows: Array = windows_raw
		for entry: Variant in windows:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var window_dict: Dictionary = entry
			var window_cell: Vector2i = Vector2i(
				ConfigLoader.get_int(window_dict, "x", 0),
				ConfigLoader.get_int(window_dict, "y", 0)
			)
			_grid.set_cell_type(window_cell, GridModel.CellType.WINDOW)

	_refresh_windows()
	return true


## 在初始 Deck 0 平台上放塞钱箱（总电闸）。
## 坐标来自 m2_config 的 initial.breaker_box；未配置时落在核心破板最右列的承重底行。
## 塞钱箱不阻挡通行（主角可以站在同一格合闸）。返回占格 id（失败返回 0）。
func place_initial_breaker_box(config: Dictionary) -> int:
	if _grid == null:
		return GridModel.NO_OCCUPANT
	var initial: Dictionary = ConfigLoader.get_dict(config, "initial")
	var core: Dictionary = ConfigLoader.get_dict(initial, "core_platform")
	var x: int = ConfigLoader.get_int(core, "x_to", 7)
	var y: int = ConfigLoader.get_int(core, "y_to", 8)
	if initial.has("breaker_box"):
		var box: Dictionary = ConfigLoader.get_dict(initial, "breaker_box")
		x = ConfigLoader.get_int(box, "x", x)
		y = ConfigLoader.get_int(box, "y", y)

	var cell: Vector2i = Vector2i(x, y)
	if not _grid.is_in_bounds(cell) or _grid.get_cell_type(cell) != GridModel.CellType.FLOOR:
		push_warning("M2DeckOps: 塞钱箱落点 %s 不是地板格" % [cell])
		return GridModel.NO_OCCUPANT

	for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
		if occupant.block_type == BREAKER_BOX_BLOCK_ID:
			return occupant.id

	var traits: Array[String] = [BREAKER_BOX_TRAIT]
	return _grid.place_occupant(
		cell, Vector2i(1, 1), false, 1.0, BREAKER_BOX_BLOCK_ID, GridModel.SLOT_FLOOR_SOLID, traits
	)


# —— 层与行的归属 ——

## 按行号找到所属的甲板层（舷窗行或承重底行都算）；不属于任何层返回 null。
func get_deck_at_row(row: int) -> DeckInfo:
	return _deck_at(_grid.deck_index(row))


func _deck_at(deck_index: int) -> DeckInfo:
	for deck: DeckInfo in _decks:
		if deck.index == deck_index:
			return deck
	return null


func _deck_index_of_row(row: int) -> int:
	for deck: DeckInfo in _decks:
		if row == deck.floor_row:
			return deck.index
	return -1


func _column_in_range(column: int) -> bool:
	return column >= _reserved_edge_columns and column <= _grid.width - 1 - _reserved_edge_columns


func _is_deck_column(deck: DeckInfo, column: int) -> bool:
	return _grid.has_cabin(Vector2i(column, deck.floor_row))


func has_floor_below(cell: Vector2i) -> bool:
	# 悬挑舱的外壳也封底，只有两层之间的接缝能拆。
	return _grid.has_cabin(cell) and not _grid.open_floors.has(cell)


func has_stand_surface_below(cell: Vector2i) -> bool:
	return has_floor_below(cell) or is_walkable_platform(cell)


func is_walkable_platform(head: Vector2i) -> bool:
	if _grid == null or not _grid.is_platform(head):
		return false
	if not is_built_column_at(head):
		return false
	# 统一平台规则：无论层间拆板位平台、挑高平台还是封顶层内中线平台，
	# 无论正上方是露天屋顶还是已建成上层舱室，也无论是否紧邻梯井，均为可站立支撑面。
	return true


## 解析 T 工具的平台落点：命中 open 状态的层间 H-Edge 时落在该豁口格，
## 其余情况保持旧的层内中线（头格）平台语义。
func platform_target(cell: Vector2i) -> Vector2i:
	if _grid == null:
		return cell
	if _grid.has_h_edge(cell) and _grid.open_floors.has(cell):
		return cell
	return ladder_head(cell)


func edge_card_between(a: Vector2i, b: Vector2i) -> BlockDefinition:
	if a.y == b.y:
		var seam := _grid.floor_cell(Vector2i(maxi(a.x, b.x), a.y))
		return _edge_cards.get("vertical_bulkhead") if _grid.bulkheads.has(seam) else null
	var upper := Vector2i(a.x, mini(a.y, b.y))
	if _grid.deck_index(a.y) == _grid.deck_index(b.y):
		return _edge_cards.get("intradeck_platform") if _grid.is_platform(upper) else null
	return _edge_cards.get("interdeck_floor") if has_floor_below(upper) else null


func check_floor_toggle(foot: Vector2i) -> StringName:
	if not _grid.has_h_edge(foot):
		return &"no_seam"
	var closing := _grid.open_floors.has(foot)
	if not closing:
		# 拆实心楼板（改洞/后续铺平台）前，拦截受影响格及紧邻边上的禁平台家具。
		for offset: Vector2i in OVERLAP_PROBE_OFFSETS:
			if _has_trait_occupant_at(foot + offset, TRAIT_NO_PLATFORM_OVERLAP):
				return ERR_NO_PLATFORM_OVERLAP
	for item in _grid.get_occupants_at(foot):
		var crosses := item.get_space_cells().has(foot + Vector2i.DOWN)
		if closing and crosses:
			return &"crossing_floor"
		if not closing and item.slot_layer != GridModel.SLOT_WALL_MOUNT and not crosses:
			return &"move_furniture"
	return OK


func toggle_floor(foot: Vector2i, notify := true) -> bool:
	if check_floor_toggle(foot) != OK:
		return false
	if not _grid.open_floors.erase(foot):
		_grid.open_floors[foot] = true
	if notify:
		compartments_changed.emit()
	return true


func clear_internal_edges(item: GridModel.Occupant, notify := true) -> void:
	var changed := false
	for foot: Vector2i in get_clearable_furniture_edges(item):
		changed = true
		_grid.open_floors[foot] = true
	if notify and changed:
		compartments_changed.emit()


func get_clearable_furniture_edges(item: GridModel.Occupant) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var space := item.get_space_cells()
	for foot: Vector2i in space:
		if space.has(foot + Vector2i.DOWN) and _grid.has_h_edge(foot) and not _grid.open_floors.has(foot):
			result.append(foot)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	return result


## 连通性按完整舱段判断，允许侧向悬挑，不依赖可拆的楼板或梯子。
func find_airborne_cells(exclude := Vector2i(-1, -1)) -> Array[Vector2i]:
	var pending := {}
	var queue: Array[Vector2i] = []
	for deck in _decks:
		for x in get_built_columns(deck.index):
			var node := Vector2i(x, deck.index)
			if node == exclude:
				continue
			if deck.index == 0:
				queue.append(node)
			else:
				pending[node] = true
	var head := 0
	while head < queue.size():
		var node := queue[head]
		head += 1
		for offset in NEIGHBOR_OFFSETS:
			if pending.erase(node + offset):
				queue.append(node + offset)
	var result: Array[Vector2i] = []
	for node: Vector2i in pending:
		var foot := Vector2i(node.x, _decks[node.y].floor_row)
		result.append_array([foot, foot + Vector2i.UP])
	return result


## 同列加盖或在斜撑下扩建，都必须先检查整列；只在提交成功时回收实付费用。
func _cantilevers_above(deck: DeckInfo, column: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _grid.get_cantilever_cells():
		if cell.x == column and cell.y <= deck.floor_row:
			cells.append(cell)
	return cells


func _occupied_cantilever(deck: DeckInfo, column: int) -> bool:
	for cell: Vector2i in _cantilevers_above(deck, column):
		if _grid.is_occupied(cell):
			return true
	return false


func _reclaim_cantilevers(deck: DeckInfo, column: int) -> void:
	var refund := 0
	for cell: Vector2i in _cantilevers_above(deck, column):
		var paid := _grid.get_cantilever_paid_scrap(cell)
		if _grid.set_cantilever(cell, false):
			refund += paid if paid >= 0 else get_cost_cantilever()
	if refund > 0:
		cantilever_refunded.emit(refund)


func check_expand_deck(deck_index: int, column: int) -> StringName:
	var deck: DeckInfo = _deck_at(deck_index)
	if deck == null:
		return ERR_NO_TARGET
	if deck.index != 0:
		# 上层甲板一律走加盖管线（会自动补楼板）。
		return ERR_WRONG_ROW
	if not _column_in_range(column):
		return ERR_OUT_OF_BOUNDS

	if _occupied_cantilever(deck, column):
		return &"occupied_cantilever"
	var top_cell: Vector2i = Vector2i(column, deck.window_row)
	var bottom_cell: Vector2i = Vector2i(column, deck.floor_row)
	if _has_non_external_occupant(top_cell) or _has_non_external_occupant(bottom_cell):
		return ERR_OCCUPIED
	if _grid.is_platform(top_cell) or _grid.is_platform(bottom_cell):
		return ERR_OCCUPIED

	# 这一列必须是空的，或者只有该侧的外缘舷窗。
	var top_type: int = _grid.get_cell_type(top_cell)
	var bottom_type: int = _grid.get_cell_type(bottom_cell)
	var top_empty: bool = top_type == GridModel.CellType.VOID or top_type == GridModel.CellType.WINDOW
	var bottom_empty: bool = bottom_type == GridModel.CellType.VOID or bottom_type == GridModel.CellType.WINDOW
	if not (top_empty and bottom_empty):
		return ERR_OCCUPIED

	# 必须紧贴同层已有甲板：左边或右边有甲板列。
	if not (_is_deck_column(deck, column - 1) or _is_deck_column(deck, column + 1)):
		return ERR_NOT_ADJACENT
	return OK


## 执行同层横向扩建：铺 1×2 甲板并让舷窗自动外推。
## paid_cost >= 0 时把实际付掉（折后）的废料写入 DeckRegistry.Segment.cost，拆除按实付退款。
func apply_expand_deck(deck_index: int, column: int, notify := true, paid_cost := -1) -> bool:
	if check_expand_deck(deck_index, column) != OK:
		return false
	var deck: DeckInfo = _deck_at(deck_index)

	# 判定只看左右两列，与目标列自身状态无关，先后顺序都不会改变结论。
	var cells: Array[Vector2i] = [
		Vector2i(column, deck.window_row),
		Vector2i(column, deck.floor_row)
	]
	for cell: Vector2i in cells:
		_grid.set_cell_type(cell, GridModel.CellType.FLOOR)
	_registry.add_segment(KIND_HORIZONTAL, cells, paid_cost if paid_cost >= 0 else get_cost_expand(column), deck_index, column)
	_registry.add_built_column(deck.index, column)
	_reclaim_cantilevers(deck, column)
	_refresh_windows()
	reconcile_external_mounts()
	EventBus.hull_expanded.emit(cells, KIND_HORIZONTAL)
	if notify:
		compartments_changed.emit()
	return true


func ladder_head(cell: Vector2i) -> Vector2i:
	return normalize_cell(cell) + Vector2i.UP


func check_build_ladder(cell: Vector2i) -> StringName:
	var head := ladder_head(cell)
	var foot := normalize_cell(cell)
	if not _column_in_range(cell.x):
		return ERR_OUT_OF_BOUNDS
	if not is_built_column_at(head):
		return ERR_NOT_INTERIOR
	# 反向拦截：一把完整竖梯在本层同时占据头格（window_row/梯钩）与脚格（floor_row/梯脚），
	# 梯子将占据的任意一格存在禁梯家具时拒绝（由 traits 驱动）。
	for probe: Vector2i in [head, foot]:
		if _has_trait_occupant_at(probe, TRAIT_NO_LADDER_OVERLAP):
			return ERR_NO_LADDER_OVERLAP
	# 竹梯允许穿过层内/层间平台（平台侧不再一刀切拦截）。
	if _grid.ladders.has(head) or _grid.is_occupied(head):
		return ERR_OCCUPIED
	return OK


func apply_build_ladder(cell: Vector2i, paid_cost := -1) -> bool:
	if check_build_ladder(cell) != OK:
		return false
	var head: Vector2i = ladder_head(cell)
	_grid.ladders[head] = true
	if paid_cost >= 0:
		_grid.set_ladder_paid_scrap(head, paid_cost)
	return true


func check_build_upper_deck(deck_index: int, column: int) -> StringName:
	if physics != null and deck_index >= physics.config.canvas.max_height:
		return ERR_OUT_OF_BOUNDS
	var deck: DeckInfo = _deck_at(deck_index)
	if deck == null:
		return ERR_NO_TARGET
	if deck.index == 0:
		# 最底层不能加盖，它本身就是最底。
		return ERR_WRONG_ROW
	if not _column_in_range(column):
		return ERR_OUT_OF_BOUNDS

	if _occupied_cantilever(deck, column):
		return &"occupied_cantilever"
	var top_cell: Vector2i = Vector2i(column, deck.window_row)
	var bottom_cell: Vector2i = Vector2i(column, deck.floor_row)
	if _covers_open_sky(bottom_cell):
		return &"cannot_cover"
	# 顶格允许是该层的外缘舷窗或已有室外梯子；底格允许是空的或已有室外梯子。
	var top_type: int = _grid.get_cell_type(top_cell)
	var bottom_type: int = _grid.get_cell_type(bottom_cell)
	if top_type != GridModel.CellType.VOID \
			and top_type != GridModel.CellType.WINDOW \
			and top_type != GridModel.CellType.LADDER:
		return ERR_OCCUPIED
	if bottom_type != GridModel.CellType.VOID and bottom_type != GridModel.CellType.LADDER:
		return ERR_OCCUPIED
	if _has_non_external_occupant(top_cell) or _has_non_external_occupant(bottom_cell):
		return ERR_OCCUPIED
	if _grid.is_platform(top_cell) or _grid.is_platform(bottom_cell):
		return ERR_OCCUPIED

	if not (has_built_column(deck_index - 1, column) or has_built_column(deck_index, column - 1) \
			or has_built_column(deck_index, column + 1)):
		return ERR_NO_SUPPORT
	return OK


func apply_build_upper_deck(deck_index: int, column: int, notify := true, paid_cost := -1) -> bool:
	if check_build_upper_deck(deck_index, column) != OK:
		return false
	var deck: DeckInfo = _deck_at(deck_index)

	# 判定只看左右两列，与目标列自身状态无关，先后顺序都不会改变结论。
	var cells: Array[Vector2i] = [Vector2i(column, deck.window_row), Vector2i(column, deck.floor_row)]
	for cell in cells:
		_grid.set_cell_type(cell, GridModel.CellType.FLOOR)
	_registry.add_segment(KIND_UPPER, cells, paid_cost if paid_cost >= 0 else get_cost_upper(deck_index, column), deck_index, column)
	_registry.add_built_column(deck_index, column)
	_reclaim_cantilevers(deck, column)
	_refresh_windows()
	reconcile_external_mounts()
	EventBus.hull_expanded.emit(cells, KIND_UPPER)
	if notify:
		compartments_changed.emit()
	return true


func check_build_platform(cell: Vector2i) -> StringName:
	var head := platform_target(cell)
	# 反向拦截：平台格自身及紧邻边上存在禁平台家具时，禁止架台 / 拆板改台。
	for offset: Vector2i in OVERLAP_PROBE_OFFSETS:
		if _has_trait_occupant_at(head + offset, TRAIT_NO_PLATFORM_OVERLAP):
			return ERR_NO_PLATFORM_OVERLAP
	if _grid.has_h_edge(head) and _grid.open_floors.has(head):
		# 已拆楼板位：平台直接架在开洞单格，依旧完全透水。
		if _grid.is_platform(head):
			return OK
		if _grid.is_occupied(head) and not _occupants_allow_platform(head):
			return ERR_OCCUPIED
		return OK
	if not is_built_column_at(head):
		return ERR_NOT_INTERIOR
	if _grid.is_platform(head):
		return OK
	if _grid.is_occupied(head) and not _occupants_allow_platform(head):
		return ERR_OCCUPIED
	for item in _grid.get_all_occupants():
		if absi(item.row_step) > 1 and FurnitureSpace.bounds(item.origin, item.size, item.row_step).has_point(head):
			return ERR_OCCUPIED
	return OK


func _occupants_allow_platform(cell: Vector2i) -> bool:
	for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
		var card: BlockDefinition = _grid.block_rules.get(occupant.block_type) as BlockDefinition
		if card == null or not card.allows_platform_pass:
			return false
	return true


func apply_build_platform(cell: Vector2i, paid_cost := -1) -> bool:
	if check_build_platform(cell) != OK:
		return false
	var head: Vector2i = platform_target(cell)
	if not _grid.set_platform(head, true):
		return false
	if paid_cost >= 0:
		_grid.set_platform_paid_scrap(head, paid_cost)
	return true


func platform_removal(head: Vector2i) -> Dictionary:
	var reason := ERR_NO_TARGET
	if _grid.is_platform(head):
		reason = &"move_furniture" if _grid.is_occupied(head) else OK
	var paid: int = _grid.get_platform_paid_scrap(head)
	var base_cost: int = paid if paid >= 0 else _cost_platform
	return {"type": REMOVE_PLATFORM, "reason": reason,
		"cost": _cost_platform, "refund": floori(float(base_cost) * _refund_platform_rate)}


func remove_platform(head: Vector2i) -> bool:
	return platform_removal(head).reason == OK and _grid.set_platform(head, false)


## 家具摆放前的通用 traits 防重叠校验（预览与真实建造共用同一结果）。
## ignore_occupant_id：第 19 棒原位搬移时忽略正在移动的自身占位，避免"自重叠"误判。
func check_furniture_trait_overlap(cell: Vector2i, card: BlockDefinition, ignore_occupant_id: int = -1) -> StringName:
	if _grid == null or card == null:
		return OK
	var forbid_ladder: bool = card.traits.has(TRAIT_NO_LADDER_OVERLAP)
	var forbid_platform: bool = card.traits.has(TRAIT_NO_PLATFORM_OVERLAP)
	if not forbid_ladder and not forbid_platform:
		return OK
	var box: Rect2i = FurnitureSpace.bounds(cell, card.occupied_size(), furniture_step(card))
	var space := CellFootprint.space_cells(cell, card.occupied_size(), furniture_step(card), card.cell_offsets)
	for p: Vector2i in space:
		if forbid_ladder and _is_ladder_overlapping(p) and not _is_ignored_move_cell(p, ignore_occupant_id):
			return ERR_NO_LADDER_OVERLAP
		if forbid_platform and (_grid.is_platform(p) or _grid.is_platform(p + Vector2i.UP)) \
				and not _is_ignored_move_cell(p, ignore_occupant_id) \
				and not _is_ignored_move_cell(p + Vector2i.UP, ignore_occupant_id):
			return ERR_NO_PLATFORM_OVERLAP
	if forbid_platform:
		for p: Vector2i in space:
			if p.y == box.end.y - 1 and not has_floor_below(p):
				return ERR_NO_PLATFORM_OVERLAP
	return OK


## 第 19 棒：格 p 是否正被需要忽略的搬移实例占着（仅该实例自己的旧占格才豁免）。
func _is_ignored_move_cell(p: Vector2i, ignore_occupant_id: int) -> bool:
	if ignore_occupant_id < 0 or _grid == null:
		return false
	return _grid.get_occupant_id_at(p) == ignore_occupant_id


## 格子 p 是否被任一梯子的一段占据：
## grid.ladders 只登记每层竖梯的头格键（window_row），脚格（floor_row）是同把梯子的下段，
## 因此 p 命中头格键 / 旧式 LADDER 格型，或 p + UP 是头格键时都算有梯子。
## 仅比较梯子自身占据的格子，跨楼板无接触的正上方格（如 2F 梯子与 1F 上半格）不会误判。
func _is_ladder_overlapping(p: Vector2i) -> bool:
	if _grid == null:
		return false
	if _grid.is_ladder(p) or _grid.ladders.has(p + Vector2i.UP):
		return true
	return false


## 指定占位是否带目标 trait（优先 occupant 词条，兼容按卡带表回查）。
func _occupant_has_trait(occupant: GridModel.Occupant, trait_name: String) -> bool:
	if occupant == null:
		return false
	if occupant.has_trait(trait_name):
		return true
	if _grid == null:
		return false
	var card: BlockDefinition = _grid.block_rules.get(occupant.block_type) as BlockDefinition
	return card != null and card.traits.has(trait_name)


## 指定格座上是否存在带目标 trait 的家具（优先 occupant 词条，兼容按卡带表回查）。
func _has_trait_occupant_at(cell: Vector2i, trait_name: String) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
		if _occupant_has_trait(occupant, trait_name):
			return true
	return false


func check_build_partition(cell: Vector2i) -> StringName:
	var seam := normalize_cell(cell)
	if not _grid.has_v_edge(seam):
		return ERR_OUTER_BOUNDARY
	if _grid.bulkheads.has(seam):
		return ERR_OCCUPIED
	for probe in [seam, seam + Vector2i.UP]:
		for item in _grid.get_occupants_at(probe):
			if item.origin.x < seam.x:
				return ERR_OCCUPIED
	return OK


func apply_build_partition(cell: Vector2i, notify := true) -> bool:
	if check_build_partition(cell) != OK:
		return false
	_grid.bulkheads[normalize_cell(cell)] = true
	if notify:
		compartments_changed.emit()
	return true


func remove_partition(seam: Vector2i, notify := true) -> bool:
	if not _grid.bulkheads.erase(seam):
		return false
	if notify:
		compartments_changed.emit()
	return true


func _has_other_power_source(excluding_id: int) -> bool:
	if _grid == null or _grid.block_rules.is_empty():
		return false
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		if occ.id == excluding_id:
			continue
		var card: BlockDefinition = _grid.block_rules.get(occ.block_type)
		if card != null and card.is_power_source:
			return true
	return false


func get_removal_info(cell: Vector2i) -> Dictionary:
	var info: Dictionary = {
		"type": REMOVE_NONE,
		"reason": ERR_NO_TARGET,
		"refund": 0,
		"cost": 0,
		"removed": false,
		"occupant_ids": [],
		"column_key": "",
		"segment_id": 0,
		"detail": DETAIL_NONE,
	}
	if _grid == null or not _grid.is_in_bounds(cell):
		return info

	# 家具优先：这一格压着东西，拆的就是家具（100% 返还）。
	var occupants: Array[GridModel.Occupant] = _grid.get_occupants_at(cell)
	# 塞钱箱（总电闸）仅在没有其他真实电源时受保护，防止全船断电软锁。
	if not occupants.is_empty():
		# 先摘墙挂，再拆地面。一次操作对应一个实例、一次退款和一个撤销点。
		var target := occupants.front() as GridModel.Occupant
		for occupant in occupants:
			if occupant.slot_layer == GridModel.SLOT_WALL_MOUNT:
				target = occupant
		if (target.block_type == BREAKER_BOX_BLOCK_ID or target.has_trait(BREAKER_BOX_TRAIT)) and not _has_other_power_source(target.id):
			info["reason"] = ERR_BREAKER_BOX
			return info
		info["type"] = REMOVE_FURNITURE
		info["reason"] = OK
		info["cost"] = _furniture_cost(target.block_type)
		# 实付优先（-1 旧档哨兵回退历史基准或卡表原价）；合法实付 0 按 0 退。
		info["refund"] = get_instance_furniture_refund(target, target.block_type)
		info["occupant_ids"] = [target.id]
		return info

	if _grid.ladders.has(ladder_head(cell)):
		info.head = ladder_head(cell)
		info.type = REMOVE_LADDER
		info.cost = _cost_ladder
		var ladder_paid: int = _grid.get_ladder_paid_scrap(info.head)
		var ladder_base: int = ladder_paid if ladder_paid >= 0 else _cost_ladder
		info.refund = floori(float(ladder_base) * _refund_ladder_rate)
		info.reason = OK
		return info
	if _grid.is_cantilever(cell):
		info["type"] = REMOVE_CANTILEVER
		info["cost"] = get_cost_cantilever()
		var cantilever_paid: int = _grid.get_cantilever_paid_scrap(cell)
		var cantilever_base: int = cantilever_paid if cantilever_paid >= 0 else get_cost_cantilever()
		info["refund"] = floori(float(cantilever_base) * _refund_cantilever_rate)
		info["reason"] = ERR_CANTILEVER_CHAIN if _has_outer_cantilever(cell) else OK
		return info
	# 归一化：点击甲板任意一格都映射到该层登记键 (x, y_bottom)。
	var normalized: Vector2i = normalize_cell(cell)
	var segment: DeckRegistry.Segment = _registry.find_segment_at(normalized)
	if segment == null:
		return info

	if segment.is_core:
		info["type"] = REMOVE_DECK
		info["reason"] = ERR_CORE_PLATFORM
		return info

	var deck: DeckInfo = _deck_at(segment.deck_index)
	if deck == null:
		info["type"] = REMOVE_DECK
		info["reason"] = ERR_NO_TARGET
		return info

	info["type"] = REMOVE_DECK
	info["cost"] = segment.cost
	info["refund"] = int(floor(float(segment.cost) * _refund_deck_rate))
	info["column_key"] = _column_key(deck.index, segment.column)
	info["segment_id"] = segment.id

	# 只能拆同层最外侧，且不能把同层甲板断成两截。
	if not _is_outermost_column(deck, segment.column):
		info["reason"] = ERR_NOT_OUTERMOST
		return info

	# 承重校验：这一列不能压着落地家具；纯壁挂（no_floor_support_required）不压在甲板上，可随舱壁同步清理。
	for occupied: Vector2i in segment.cells:
		for occupant: GridModel.Occupant in _grid.get_occupants_at(occupied):
			if occupant != null and not _occupant_has_trait(occupant, TRAIT_NO_FLOOR_SUPPORT_REQUIRED):
				info["reason"] = ERR_LOAD_BEARING
				return info
	# 拆除外舱会把内侧舷窗移到新的边列，不能让它落在现有家具背后。
	if flush_layout != null and deck.index > 0:
		var columns := get_built_columns(deck.index)
		columns.erase(segment.column)
		if not columns.is_empty():
			var new_edge: int = columns.front() if segment.column < columns.front() else columns.back()
			if _grid.is_occupied(Vector2i(new_edge, deck.window_row)):
				info.reason = &"porthole"
				return info
	if _segment_has_cantilever_dependency(deck, segment.column):
		info["reason"] = ERR_CANTILEVER_DEPENDENCY
		return info
	var roof_above := Vector2i(segment.column, deck.window_row - 1)
	if is_roof_cell(roof_above) and _grid.is_occupied(roof_above):
		info["reason"] = ERR_LOAD_BEARING
		return info
	if get_built_columns(deck.index).size() <= 1 and _deck_has_external_mount(deck):
		info["reason"] = ERR_CANTILEVER_DEPENDENCY
		return info

	if not find_airborne_cells(Vector2i(segment.column, deck.index)).is_empty():
		info.reason = ERR_DISCONNECT
		return info
	info["reason"] = OK
	return info


## 执行拆除。返回拆除信息，其中 removed 标记“是否真的拆掉了东西”。
## 调用方只能依据 removed == true 才允许发放退款。
func apply_remove_at(cell: Vector2i, notify := true) -> Dictionary:
	var info: Dictionary = get_removal_info(cell)
	info["removed"] = false
	if StringName(info["reason"]) != OK:
		return info

	var removal_type: StringName = StringName(info["type"])

	if removal_type == REMOVE_FURNITURE:
		var occupant_ids: Array = info.get("occupant_ids", [])
		if occupant_ids.is_empty():
			info["reason"] = ERR_NO_TARGET
			return info
		for value: Variant in occupant_ids:
			_grid.remove_occupant(int(value))
		info["removed"] = true
		return info

	if removal_type == REMOVE_LADDER:
		info.removed = _grid.ladders.erase(info.head)
		if info.removed:
			_grid.set_ladder_paid_scrap(info.head, -1)
		return info
	if removal_type == REMOVE_CANTILEVER:
		info.removed = _grid.set_cantilever(cell, false)
		return info

	var segment: DeckRegistry.Segment = _registry.find_segment_at(normalize_cell(cell))
	if segment == null:
		info["reason"] = ERR_NO_TARGET
		return info
	# 纯壁挂在甲板承重之外：随所在舱壁拆除同步清理（整件移除；撤销由快照恢复）。
	var detached: Array[Dictionary] = []
	for occupied: Vector2i in segment.cells:
		for occupant: GridModel.Occupant in _grid.get_occupants_at(occupied):
			if occupant == null or not _occupant_has_trait(occupant, TRAIT_NO_FLOOR_SUPPORT_REQUIRED):
				continue
			var seen: bool = false
			for entry: Dictionary in detached:
				if int(entry.get("id", GridModel.NO_OCCUPANT)) == occupant.id:
					seen = true
					break
			if seen:
				continue
			detached.append({"id": occupant.id, "block_type": occupant.block_type, "origin": occupant.origin})
	for entry: Dictionary in detached:
		_grid.remove_occupant(int(entry["id"]))
	info["detached_occupants"] = detached
	for occupied: Vector2i in segment.cells:
		_grid.set_cell_type(occupied, GridModel.CellType.VOID)
		_grid.set_platform(occupied, false)
	_grid.prune_edges()
	_registry.remove_segment(segment)
	_registry.remove_built_column(segment.deck_index, segment.column)
	_refresh_windows()
	reconcile_external_mounts()
	if notify:
		compartments_changed.emit()
	info["removed"] = true
	return info


## 家具拆除的返还额（100%）。
func get_furniture_refund(block_type: StringName) -> int:
	return int(floor(float(_furniture_cost(block_type))))


static var _legacy_refund_cache: Dictionary = {}


func _legacy_refund_baseline() -> Dictionary:
	if physics != null and physics.config.get("legacy_refund_baseline") is Dictionary:
		return physics.config["legacy_refund_baseline"]
	if _legacy_refund_cache.is_empty():
		var rules: Dictionary = ConfigLoader.load_dict("res://data/ship_physics_config.json")
		_legacy_refund_cache = rules.get("legacy_refund_baseline", {}) if rules.get("legacy_refund_baseline") is Dictionary else {}
	return _legacy_refund_cache


## 实例退款统一口径：有 paid_scrap（含 0）按实付退；极旧无 paid_scrap 哨兵回退集中配置的历史退款基准。
func get_instance_furniture_refund(occ: GridModel.Occupant, block_type: StringName) -> int:
	if occ != null and occ.paid_scrap >= 0:
		return occ.paid_scrap
	var baseline := _legacy_refund_baseline()
	var key := String(block_type)
	if baseline.has(key):
		return maxi(0, int(baseline[key]))
	return get_furniture_refund(block_type)


# —— 可建位置（视图高亮用）——

## 当前可横向扩建的格子（用于视图高亮）。
func get_expandable_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var deck: DeckInfo = _deck_at(0)
	if deck == null:
		return cells
	for x: int in range(_reserved_edge_columns, _grid.width - _reserved_edge_columns):
		if check_expand_deck(0, x) == OK:
			cells.append(Vector2i(x, deck.floor_row))
	return cells


## 当前可架梯子的格子（用于视图高亮）。
func get_buildable_ladder_cells() -> Array[Vector2i]:
	return _collect_cabin_heads(check_build_ladder)


func _collect_cabin_heads(checker: Callable) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for deck in _decks:
		for x: int in get_built_columns(deck.index):
			var cell := Vector2i(x, deck.window_row)
			if StringName(checker.call(cell)) == OK:
				cells.append(cell)
	return cells


## 当前可加盖上层甲板的格子（用于视图高亮）。
func get_buildable_upper_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for deck: DeckInfo in _decks:
		if deck.index == 0:
			continue
		for x: int in range(_reserved_edge_columns, _grid.width - _reserved_edge_columns):
			if check_build_upper_deck(deck.index, x) == OK:
				cells.append(Vector2i(x, deck.floor_row))
	return cells


## 当前可铺高架平台的格子（用于视图高亮）。
func get_buildable_platform_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _grid != null:
		for key: Variant in _grid.open_floors.keys():
			var foot: Vector2i = key as Vector2i
			if _grid.has_h_edge(foot) and check_build_platform(foot) == OK and not cells.has(foot):
				cells.append(foot)
	for head: Vector2i in _collect_cabin_heads(check_build_platform):
		if not cells.has(head):
			cells.append(head)
	return cells


# —— 外部拓展：露天顶甲板 / 舷侧外挂槽 / 和风悬造挑台 ——

## 某一列最高且仍封闭的已建甲板。
func get_top_built_deck(column: int) -> DeckInfo:
	if _grid == null:
		return null
	for i: int in range(_decks.size() - 1, -1, -1):
		var deck: DeckInfo = _decks[i]
		if has_built_column(deck.index, column) and _grid.has_cabin(Vector2i(column, deck.floor_row)):
			return deck
	return null


## 最顶层封闭船舱屋顶上方的可站立单格。
func roof_cell_for_column(column: int) -> Vector2i:
	if _grid == null or column < 0 or column >= _grid.width:
		return Vector2i(-1, -1)
	var top: DeckInfo = get_top_built_deck(column)
	if top == null:
		return Vector2i(-1, -1)
	var cell := Vector2i(column, top.window_row - 1)
	return cell if _grid.is_in_bounds(cell) else Vector2i(-1, -1)


func is_roof_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	return roof_cell_for_column(cell.x) == cell


func get_roof_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _grid == null:
		return cells
	for x: int in range(_grid.width):
		var cell: Vector2i = roof_cell_for_column(x)
		if cell.x >= 0:
			cells.append(cell)
	return cells


func _external_slot_anchor_columns(deck: DeckInfo) -> Vector2i:
	if _grid == null or deck == null:
		return Vector2i(-1000, -1000)
	var columns: Array[int] = get_built_columns(deck.index)
	if columns.is_empty():
		return Vector2i(-1000, -1000)
	# 槽位锚点 = 最外侧圆舷窗格再向外一格的独立挂载位，彻底避开圆舷窗（含木框）绘制区。
	var window_cells: Array[Vector2i] = _deck_window_cells(deck)
	if window_cells.is_empty():
		return Vector2i(columns.front() - 1, columns.back() + 1)
	var min_wx: int = window_cells[0].x
	var max_wx: int = window_cells[0].x
	for wc: Vector2i in window_cells:
		min_wx = mini(min_wx, wc.x)
		max_wx = maxi(max_wx, wc.x)
	return Vector2i(min_wx - 1, max_wx + 1)


func _external_slots_for_deck(deck: DeckInfo) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _grid == null or deck == null:
		return cells
	var anchors: Vector2i = _external_slot_anchor_columns(deck)
	if anchors.x <= -1000:
		return cells
	for x: int in [anchors.x, anchors.y]:
		var cell := Vector2i(x, deck.window_row)
		if _grid.is_in_bounds(cell) and not cells.has(cell):
			cells.append(cell)
	return cells


## 当前圆舷窗绘制区（世界像素矩形，按窗格卡通贴图中心锚定格）；外挂槽必须与其零重叠。
func get_porthole_draw_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if _grid == null:
		return rects
	for cell: Vector2i in get_window_cells():
		rects.append(_grid.cell_to_world_rect(cell))
	return rects


## 每层最外侧舷窗对应的标准化外挂槽（直接挂在船舷外沿，随扩建自动外移）。
func get_external_mount_slots() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for deck: DeckInfo in _decks:
		for cell: Vector2i in _external_slots_for_deck(deck):
			if not cells.has(cell):
				cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	return cells


func is_right_mount(cell: Vector2i) -> bool:
	var deck := get_deck_at_row(cell.y)
	return deck != null and cell.x == _external_slot_anchor_columns(deck).y


func is_external_mount_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	for deck: DeckInfo in _decks:
		if cell.y != deck.window_row:
			continue
		if _external_slots_for_deck(deck).has(cell):
			return true
	return false


func _card_allows_external(card: BlockDefinition) -> bool:
	return card != null and card.placement_zone.has("external_mount")


func _has_non_external_occupant(cell: Vector2i) -> bool:
	for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
		var card: BlockDefinition = _grid.block_rules.get(occupant.block_type) as BlockDefinition
		if not _card_allows_external(card):
			return true
	return false


func _deck_has_external_mount(deck: DeckInfo) -> bool:
	if _grid == null or deck == null:
		return false
	for occupant: GridModel.Occupant in _grid.get_all_occupants():
		if occupant.origin.y != deck.window_row:
			continue
		var card: BlockDefinition = _grid.block_rules.get(occupant.block_type) as BlockDefinition
		if _card_allows_external(card):
			return true
	return false


## 扩建/拆除后把外挂物件重新对齐到新的舷侧挂槽（保持实例 id）。
func reconcile_external_mounts() -> int:
	if _grid == null:
		return 0
	var moved: int = 0
	for occupant: GridModel.Occupant in _grid.get_all_occupants():
		var card: BlockDefinition = _grid.block_rules.get(occupant.block_type) as BlockDefinition
		if not _card_allows_external(card):
			continue
		var deck: DeckInfo = get_deck_at_row(occupant.origin.y)
		if deck == null or deck.window_row != occupant.origin.y:
			continue
		var right := is_right_mount(occupant.origin)
		var change_floor := card.external_mount_floor >= 0 and deck.index != card.external_mount_floor
		if change_floor:
			deck = _deck_at(card.external_mount_floor)
			if deck == null:
				continue
		elif is_external_mount_cell(occupant.origin):
			continue
		var columns: Array[int] = get_built_columns(deck.index)
		if columns.is_empty():
			continue
		var anchors: Vector2i = _external_slot_anchor_columns(deck)
		if not change_floor:
			right = occupant.origin.x > columns.front()
		var target := Vector2i(anchors.y if right else anchors.x, deck.window_row)
		if change_floor and (_grid.is_occupied(target) or not _grid.is_in_bounds(target)):
			target.x = anchors.x if right else anchors.y
		if target.x <= -1000 or not _grid.is_in_bounds(target) or target == occupant.origin:
			continue
		if _grid.relayout_occupant(occupant, target, occupant.row_step, true):
			moved += 1
	return moved


func get_cantilever_config() -> Dictionary:
	if physics != null:
		var raw: Variant = physics.config.get("cantilever", null)
		if raw is Dictionary:
			return raw as Dictionary
	return {"max_cells": 2}


func get_max_cantilever_cells() -> int:
	return maxi(int(get_cantilever_config().get("max_cells", 2)), 1)


func get_cost_cantilever() -> int:
	return maxi(_cost_cantilever, 0)


func _cantilever_row_bounds(row: int) -> Vector2i:
	var left: int = 999999
	var right: int = -1
	if _grid == null:
		return Vector2i(left, right)
	# 仅允许 2 楼及以上（floor >= 1）的最外侧船舱墙向外挑出；1 楼两侧与屋顶层均不再作为挑台母墙。
	var deck: DeckInfo = get_deck_at_row(row)
	if deck == null or deck.index < 1 or deck.floor_row != row:
		return Vector2i(left, right)
	var columns: Array[int] = get_built_columns(deck.index)
	if not columns.is_empty():
		left = mini(left, columns.front())
		right = maxi(right, columns.back())
	return Vector2i(left, right)


func _is_cantilever_support(cell: Vector2i) -> bool:
	if _grid == null:
		return false
	return is_roof_cell(cell) or (has_cabin_at(cell) and is_built_column_at(cell))


func has_cabin_at(cell: Vector2i) -> bool:
	return _grid != null and _grid.has_cabin(cell)


## 目标格下方是否存在低层屋顶或已建船舱（含同列任意更低楼层），存在则禁止在其正上方挑出。
func _has_lower_roof_or_cabin(cell: Vector2i, deck: DeckInfo) -> bool:
	if _grid == null or deck == null:
		return true
	if is_roof_cell(cell) or _grid.has_cabin(cell) or _grid.is_cantilever(cell):
		return true
	for d: DeckInfo in _decks:
		if d.index < deck.index and has_built_column(d.index, cell.x):
			return true
	for y: int in range(cell.y, _grid.height):
		if is_roof_cell(Vector2i(cell.x, y)):
			return true
	return false


## 判定某格是否处于同层两个实体支撑（舱室或屋顶）之间的简支空档，且总跨度 <= max_cells。
func _is_in_bridge_gap(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell) or _is_cantilever_support(cell):
		return false
	var max_cells: int = get_max_cantilever_cells()
	var left_support: bool = false
	var left_edge: int = cell.x
	for step: int in range(1, max_cells + 1):
		var lx: int = cell.x - step
		var p := Vector2i(lx, cell.y)
		if not _grid.is_in_bounds(p):
			break
		if _is_cantilever_support(p):
			left_support = true
			left_edge = lx + 1
			break
	if not left_support:
		return false
	var right_support: bool = false
	var right_edge: int = cell.x
	for step: int in range(1, max_cells + 1):
		var rx: int = cell.x + step
		var p := Vector2i(rx, cell.y)
		if not _grid.is_in_bounds(p):
			break
		if _is_cantilever_support(p):
			right_support = true
			right_edge = rx - 1
			break
	if not right_support:
		return false
	var span: int = right_edge - left_edge + 1
	return span >= 1 and span <= max_cells


## 只读判定：已建挑台格是否属于两端被同层实体支撑夹持且跨度 <= max_cells 的简支廊桥。
func is_cantilever_bridge(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell) or not _grid.is_cantilever(cell):
		return false
	var lx: int = cell.x
	while _grid.is_in_bounds(Vector2i(lx - 1, cell.y)) and _grid.is_cantilever(Vector2i(lx - 1, cell.y)):
		lx -= 1
	var rx: int = cell.x
	while _grid.is_in_bounds(Vector2i(rx + 1, cell.y)) and _grid.is_cantilever(Vector2i(rx + 1, cell.y)):
		rx += 1
	var span: int = rx - lx + 1
	if span < 1 or span > get_max_cantilever_cells():
		return false
	return _is_cantilever_support(Vector2i(lx - 1, cell.y)) and _is_cantilever_support(Vector2i(rx + 1, cell.y))


## 校验外部挑台：
## 1) 严禁在正下方已有实心船舱的格子建造外挑台（返回 ERR_CANTILEVER_ABOVE_CABIN）；
## 2) 严禁在内侧露台已建有 outermost_sea_edge_only 设施时紧贴外侧补建外挑台；
## 3) 仅允许 2 种力学合法形态：
##    - "strut"（常规下斜撑）：内侧下一层存在实心船舱壁；
##    - "cable"（倒金字塔上拉铁索）：正上方或更外侧的上一层存在实心船舱；
##    上下均无承托舱壁时返回 ERR_CANTILEVER_NO_ANCHOR。
## 例外：同层两实体支撑（舱室或屋顶）之间总跨 <= max_cells 的封闭空档允许作为简支廊桥建造。
func check_build_cantilever(cell: Vector2i) -> StringName:
	if _grid == null or not _grid.is_in_bounds(cell):
		return ERR_OUT_OF_BOUNDS
	if _grid.is_cantilever(cell):
		return ERR_OCCUPIED
	if _grid.is_occupied(cell):
		return ERR_OCCUPIED
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck == null or deck.index < 1 or deck.floor_row != cell.y:
		return ERR_CANTILEVER_SUPPORT
	# 正下方已有实心船舱 -> 此处已是屋顶露台，严禁叠建外挑台。
	if _has_cabin_directly_below(cell, deck):
		return ERR_CANTILEVER_ABOVE_CABIN
	# 反向建造顺序封死：若紧邻内侧露台格已建有 outermost_sea_edge_only 设施（如打捞起吊机），禁止再向外补建挑台。
	var bounds: Vector2i = _cantilever_row_bounds(cell.y)
	if bounds.y >= 0:
		var check_inward: Vector2i = cell + (Vector2i.RIGHT if cell.x < bounds.x else Vector2i.LEFT)
		if cell.x < bounds.x or cell.x > bounds.y:
			if _cell_has_outermost_edge_facility(check_inward):
				return ERR_CANTILEVER_BLOCKED_BY_EDGE_FACILITY
	# 也检查紧邻左右屋顶露台是否已放置 outermost_sea_edge_only 设施。
	for side_dir: int in [-1, 1]:
		var neighbor := Vector2i(cell.x + side_dir, cell.y)
		if is_roof_cell(neighbor) and _cell_has_outermost_edge_facility(neighbor):
			return ERR_CANTILEVER_BLOCKED_BY_EDGE_FACILITY
	# 双端廊桥仍可从任一端施工，每一格都要直接紧贴实体支撑。
	if _is_in_bridge_gap(cell):
		return OK if _is_cantilever_support(cell + Vector2i.LEFT) or _is_cantilever_support(cell + Vector2i.RIGHT) else ERR_CANTILEVER_SUPPORT
	if _has_lower_roof_or_cabin(cell, deck):
		return ERR_CANTILEVER_ABOVE_CABIN
	if bounds.y < 0:
		return ERR_CANTILEVER_SUPPORT
	var left_side: bool = cell.x < bounds.x
	var right_side: bool = cell.x > bounds.y
	if not left_side and not right_side:
		return ERR_CANTILEVER_SUPPORT
	var dir: int = -1 if left_side else 1
	var inward := cell - Vector2i(dir, 0)
	if _grid.is_cantilever(inward):
		return ERR_CANTILEVER_LIMIT
	if not (_grid.has_cabin(inward) and is_built_column_at(inward)):
		return ERR_CANTILEVER_SUPPORT
	if _eval_cantilever_support_mode(cell, deck, dir) == "":
		return ERR_CANTILEVER_NO_ANCHOR
	return OK


## 正下方（紧邻下一层）是否存在实心船舱。
func _has_cabin_directly_below(cell: Vector2i, deck: DeckInfo) -> bool:
	if _grid == null or deck == null or deck.index < 1:
		return false
	if is_roof_cell(cell):
		return true
	var lower_deck: DeckInfo = _decks[deck.index - 1]
	return has_built_column(lower_deck.index, cell.x)


## 判断单元格上是否已建有 outermost_sea_edge_only 标记的设施（纯数据驱动，禁止硬编码 ID）。
func _cell_has_outermost_edge_facility(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	for occ: GridModel.Occupant in _grid.get_occupants_at(cell):
		if occ == null:
			continue
		var card: BlockDefinition = _grid.block_rules.get(occ.block_type) as BlockDefinition
		if card != null and card.outermost_sea_edge_only:
			return true
	return false


## 内部计算外挑台力学支撑模式：返回 "strut"（下斜撑）/ "cable"（上拉铁索）/ ""（无有效承托）。
## ignore_column = Vector2i(col, deck_index) 用于拆除预演：模拟移除该舱室后是否仍满足任一支撑形态。
func _eval_cantilever_support_mode(
	cell: Vector2i, deck: DeckInfo, dir: int, ignore_column: Vector2i = Vector2i(-999, -999)
) -> String:
	if _grid == null or deck == null or deck.index < 1 or dir == 0:
		return ""
	# 情况 1：常规下斜撑 — 内侧下一层存在实心船舱壁。
	var lower_idx: int = deck.index - 1
	var inward_x: int = cell.x - dir
	if Vector2i(inward_x, lower_idx) != ignore_column and has_built_column(lower_idx, inward_x):
		return "strut"
	# 情况 2：倒金字塔上拉铁索 — 正上方或更外侧的上一层存在实心船舱。
	var upper_idx: int = deck.index + 1
	if upper_idx < _decks.size():
		for offset: int in [0, dir]:
			var cx: int = cell.x + offset
			if cx >= 0 and cx < _grid.width and Vector2i(cx, upper_idx) != ignore_column and has_built_column(upper_idx, cx):
				return "cable"
	return ""


## 查询外挑台的实时支撑模式："strut" / "cable" / "bridge" / ""。
func cantilever_support_mode(cell: Vector2i, ignore_column: Vector2i = Vector2i(-999, -999)) -> String:
	if _grid == null or not _grid.is_in_bounds(cell):
		return ""
	if _grid.is_cantilever(cell) and is_cantilever_bridge(cell):
		return "bridge"
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck == null or deck.index < 1 or deck.floor_row != cell.y:
		return ""
	var dir: int = cantilever_side(cell)
	if dir == 0:
		return ""
	return _eval_cantilever_support_mode(cell, deck, dir, ignore_column)


## 判断单元格在其所在层与舷侧是否为「最外侧临海格」（往外一格必须是纯海空：无船舱、无露台、无外挑台）。
func is_outermost_sea_edge_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	var is_cant: bool = _grid.is_cantilever(cell)
	var is_roof: bool = is_roof_cell(cell)
	if not is_cant and not is_roof:
		return false
	var side: int = _sea_edge_side(cell)
	if side == 0:
		return false
	var outer := Vector2i(cell.x + side, cell.y)
	if not _grid.is_in_bounds(outer):
		return true
	if _grid.is_cantilever(outer):
		return false
	if is_roof_cell(outer):
		return false
	if _grid.has_cabin(outer) or is_built_column_at(outer):
		return false
	return true


## 计算挑台或屋顶露台格所处的舷侧：左舷返回 -1，右舷返回 +1，非有效侧返回 0。
func _sea_edge_side(cell: Vector2i) -> int:
	if _grid.is_cantilever(cell):
		return cantilever_side(cell)
	if is_roof_cell(cell):
		var deck: DeckInfo = get_deck_at_row(cell.y)
		if deck != null:
			var upper_cols: Array[int] = get_built_columns(deck.index)
			if not upper_cols.is_empty():
				if cell.x < upper_cols.front():
					return -1
				if cell.x > upper_cols.back():
					return 1
		var edges: Vector2i = hull_edges()
		if edges.y >= edges.x:
			var mid: float = (float(edges.x) + float(edges.y)) * 0.5
			return -1 if float(cell.x) < mid else 1
	return 0


## 挑台所在舷侧：左侧返回 -1，右侧返回 +1，非外侧挑台返回 0（优先按同层甲板范围判定，回退船体中心线）。
func cantilever_side(cell: Vector2i) -> int:
	if _grid == null or not _grid.is_in_bounds(cell):
		return 0
	var bounds: Vector2i = _cantilever_row_bounds(cell.y)
	if bounds.y >= 0:
		if cell.x < bounds.x:
			return -1
		if cell.x > bounds.y:
			return 1
	var edges: Vector2i = hull_edges()
	if edges.y >= edges.x:
		var mid: float = (float(edges.x) + float(edges.y)) * 0.5
		return -1 if float(cell.x) < mid else 1
	return 0


func apply_build_cantilever(cell: Vector2i, paid_cost := -1) -> bool:
	if check_build_cantilever(cell) != OK:
		return false
	if not _grid.set_cantilever(cell, true):
		return false
	if paid_cost >= 0:
		_grid.set_cantilever_paid_scrap(cell, paid_cost)
	return true


func _has_outer_cantilever(cell: Vector2i) -> bool:
	if is_cantilever_bridge(cell):
		return false
	var bounds: Vector2i = _cantilever_row_bounds(cell.y)
	if bounds.y < 0:
		return false
	if cell.x < bounds.x:
		return _grid.is_cantilever(cell + Vector2i.LEFT)
	if cell.x > bounds.y:
		return _grid.is_cantilever(cell + Vector2i.RIGHT)
	return false


func cantilever_removal_info(cell: Vector2i) -> Dictionary:
	var reason: StringName = ERR_NO_TARGET
	if _grid != null and _grid.is_cantilever(cell):
		reason = ERR_CANTILEVER_CHAIN if _has_outer_cantilever(cell) else OK
	var paid: int = _grid.get_cantilever_paid_scrap(cell) if _grid != null else -1
	var base_cost: int = paid if paid >= 0 else get_cost_cantilever()
	return {"type": REMOVE_CANTILEVER, "reason": reason,
		"cost": get_cost_cantilever(),
		"refund": floori(float(base_cost) * _refund_cantilever_rate)}


func remove_cantilever(cell: Vector2i) -> bool:
	if cantilever_removal_info(cell).reason != OK:
		return false
	return _grid.set_cantilever(cell, false)


func get_buildable_cantilever_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _grid == null:
		return cells
	var full: Rect2i = _grid.get_full_bounds()
	for y: int in range(full.position.y, full.position.y + full.size.y):
		for x: int in range(full.position.x, full.position.x + full.size.x):
			var cell := Vector2i(x, y)
			if check_build_cantilever(cell) == OK:
				cells.append(cell)
	return cells


func _segment_has_cantilever_dependency(deck: DeckInfo, column: int) -> bool:
	if _grid == null or deck == null:
		return false
	# 1) 同层紧贴外侧的外挑台（依赖内侧母墙）。
	for x: int in [column - 1, column + 1]:
		if _grid.is_cantilever(Vector2i(x, deck.floor_row)):
			return true
	# 2) 上一层外挑台（若本舱室是其唯一“下斜撑”承托且上方无“上拉铁索”舱室）。
	var roof_cell := Vector2i(column, deck.window_row - 1)
	var ignore_col := Vector2i(column, deck.index)
	if deck.index + 1 < _decks.size():
		var upper_row: int = _decks[deck.index + 1].floor_row
		for x: int in [column - 1, column + 1]:
			var c_cell := Vector2i(x, upper_row)
			if _grid.is_cantilever(c_cell) and not is_cantilever_bridge(c_cell):
				if cantilever_support_mode(c_cell, ignore_col) == "":
					return true
	elif is_roof_cell(roof_cell):
		for x: int in [column - 1, column + 1]:
			if _grid.is_cantilever(Vector2i(x, roof_cell.y)):
				return true
	# 3) 下一层倒金字塔外挑台（若本舱室是其唯一“上拉铁索”锚点且下方无“下斜撑”舱室）。
	if deck.index - 1 >= 1:
		var lower_row: int = _decks[deck.index - 1].floor_row
		for dx: int in [-1, 0, 1]:
			var c_cell := Vector2i(column + dx, lower_row)
			if _grid.is_in_bounds(c_cell) and _grid.is_cantilever(c_cell) and not is_cantilever_bridge(c_cell):
				if cantilever_support_mode(c_cell, ignore_col) == "":
					return true
	return false


func get_furniture_cost(block_type: StringName) -> int:
	return _furniture_cost(block_type)


func _furniture_cost(block_type: StringName) -> int:
	# 成本来自 m2_config 的 build.furniture，由 set_furniture_costs() 注入。
	return int(_furniture_cost_cache.get(block_type, 0))


## 由 M2 配置注入家具成本表。
func register_furniture_cost(id: StringName, cost: int) -> void:
	if not _furniture_cost_cache.has(id):
		_furniture_cost_cache[id] = cost


func set_furniture_costs(costs: Dictionary) -> void:
	_furniture_cost_cache = costs.duplicate()


func _column_key(deck_index: int, column: int) -> String:
	return "%d:%d" % [deck_index, column]


func normalize_cell(cell: Vector2i) -> Vector2i:
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck == null:
		return cell
	return Vector2i(cell.x, deck.floor_row)


func has_inset_window(cell: Vector2i) -> bool:
	if flush_layout == null or _grid.occludes_porthole_at(cell):
		return false
	var deck := get_deck_at_row(cell.y)
	return deck != null and deck.index > 0 and cell.y == deck.window_row and _deck_window_cells(deck).has(cell)


## 当前所有甲板的外缘舷窗格（M2 的撞窗威胁刷在这里）。
func get_window_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for deck: DeckInfo in _decks:
		for cell: Vector2i in _deck_window_cells(deck):
			cells.append(cell)
	return cells.filter(func(cell: Vector2i) -> bool: return not _grid.occludes_porthole_at(cell))


## 某层甲板的外缘舷窗格：只看这一行船体的最左 / 最右外侧各一扇。
## 上下层宽度不一致时，内收阶梯处绝不再长出“内侧舷窗”。
func _deck_window_cells(deck: DeckInfo) -> Array[Vector2i]:
	if flush_layout != null and deck.index > 0:
		return flush_layout.inset_windows(deck.window_row, deck.floor_row)
	return _row_window_cells(deck.window_row)


## 某一行的“已建船体”列。


func _row_hull_columns(row: int) -> Array[int]:
	var columns: Array[int] = []
	var deck: DeckInfo = get_deck_at_row(row)
	if deck != null:
		for x: int in range(_grid.width):
			if _is_deck_column(deck, x):
				columns.append(x)
		return columns
	return columns


func _row_window_cells(row: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var columns: Array[int] = _row_hull_columns(row)
	if columns.is_empty():
		return cells
	cells.append(Vector2i(columns[0] - 1, row))
	cells.append(Vector2i(columns[columns.size() - 1] + 1, row))
	return cells


## 按给定目标格重算某一行的舷窗：不在目标列表里的残余舷窗（含内侧残余）一律清掉。
func _apply_window_cells(row: int, desired: Array[Vector2i]) -> void:
	for x: int in range(_grid.width):
		var cell: Vector2i = Vector2i(x, row)
		if _grid.get_cell_type(cell) != GridModel.CellType.WINDOW:
			continue
		if desired.has(cell):
			continue
		_grid.set_cell_type(cell, GridModel.CellType.VOID)

	for cell: Vector2i in desired:
		if not _grid.is_in_bounds(cell):
			continue
		var current_type: int = _grid.get_cell_type(cell)
		if current_type == GridModel.CellType.FLOOR:
			continue
		if _grid.is_platform(cell):
			continue
		_grid.set_cell_type(cell, GridModel.CellType.WINDOW)


## 这一列是否在同层甲板的最外端（拆它不会把甲板断成两截）。
func _is_outermost_column(deck: DeckInfo, column: int) -> bool:
	var has_left: bool = false
	var has_right: bool = false
	for x: int in range(_grid.width):
		if _is_deck_column(deck, x):
			if x < column:
				has_left = true
			elif x > column:
				has_right = true
	return not (has_left and has_right)


## 接缝列不再是接缝（左右不再都是甲板）时，把隔墙降级回普通甲板。


func _refresh_windows() -> void:
	for deck in _decks:
		if flush_layout == null or deck.index == 0:
			_apply_window_cells(deck.window_row, _deck_window_cells(deck))


func get_total_deck_columns() -> int:
	var total: int = 0
	if _grid == null:
		return total
	for deck: DeckInfo in _decks:
		for x: int in range(_grid.width):
			if _is_deck_column(deck, x):
				total += 1
	return total


## 某一层甲板格在动态难度压力公式中的折算权重：1F/2F（deck_index < 2）为 1.0，3F 及以上为配置值（默认 0.60）。
func get_deck_cell_weight(deck_index: int) -> float:
	return _dd_high_deck_cell_weight if deck_index >= _dd_high_deck_min_index else 1.0


## 全船甲板格数（每列每层 ROWS_PER_DECK 格）按楼层权重折算后的动态难度压力计权格数。
func get_weighted_deck_cell_count() -> float:
	var total: float = 0.0
	if _grid == null:
		return total
	for deck: DeckInfo in _decks:
		var cols: Array[int] = get_built_columns(deck.index)
		if cols.is_empty():
			continue
		var cells: int = 0
		for x: int in cols:
			if _grid.has_cabin(Vector2i(x, deck.floor_row)):
				cells += GridModel.ROWS_PER_DECK
		total += float(cells) * get_deck_cell_weight(deck.index)
	return total


## 只读模拟：若按 info 拆除指定格，拆除后的全船舱室甲板列数（供船员自然编制校验，不改动网格）。
func count_deck_columns_after_removal(info: Dictionary, cell: Vector2i) -> int:
	var current_total: int = get_total_deck_columns()
	if _grid == null or _registry == null or StringName(info.get("type", &"")) != REMOVE_DECK:
		return current_total
	var segment: DeckRegistry.Segment = _registry.find_segment_at(normalize_cell(cell))
	if segment == null:
		return current_total
	var removed_cells: Dictionary = {}
	for p: Vector2i in segment.cells:
		removed_cells[p] = true
	var total: int = 0
	for deck: DeckInfo in _decks:
		for x: int in range(_grid.width):
			var foot := Vector2i(x, deck.floor_row)
			if removed_cells.has(foot) or removed_cells.has(foot + Vector2i.UP):
				continue
			if _grid.has_cabin(foot):
				total += 1
	return total


## 动态船体上限：clamp(base + int((总列数 - 4) / 4) × 增量, base, cap)。
func compute_max_hull_hp() -> int:
	var columns: int = get_total_deck_columns()
	var steps: int = maxi(int(floor(float(columns - 4) / 4.0)), 0)
	var raw: int = _base_hull_hp + steps * _hull_hp_per_2_columns
	return clampi(raw, _base_hull_hp, _max_hull_hp_cap)


## 基础船体血量（未扩建时的下限）。
func get_base_hull_hp() -> int:
	return _base_hull_hp


## 船体血量硬上限（为后期巨舰扩建留足空间）。
func get_max_hull_hp_cap() -> int:
	return _max_hull_hp_cap


## 白昼主动修船一次要花的废料。
func get_hull_repair_cost() -> int:
	return _hull_repair_cost


## 破洞漏水的可刷新楼层（严格限定底层甲板）。
func get_leak_rows() -> Array[int]:
	var rows: Array[int] = []
	var deck: DeckInfo = _deck_at(_leak_deck_index)
	if deck != null:
		rows.append(deck.floor_row)
	return rows


## 甲板列允许的范围（最外侧几列永久留给外缘舷窗）。
func get_deck_column_range() -> Vector2i:
	return Vector2i(_reserved_edge_columns, _grid.width - 1 - _reserved_edge_columns)



func export_snapshot() -> Dictionary:
	return {
		"registry": _registry.serialize() if _registry != null else {},
		"flush_hull_version": FlushHullLayout.VERSION if flush_layout != null else 0,
	}



func restore_snapshot(data: Dictionary) -> bool:
	if _registry != null and data.has("registry"):
		var reg_data: Variant = data.get("registry")
		if reg_data is Dictionary and not _registry.deserialize(reg_data):
			return false
	if physics != null:
		_grid.width = int(physics.config.canvas.max_width) + 2 * _reserved_edge_columns
		var limit := int(physics.config.canvas.max_height)
		_decks.resize(limit)
		if not get_built_columns(limit).is_empty():
			_add_deck()
		_ladder_rows.clear()
		for deck: DeckInfo in _decks:
			if deck != null and deck.index > 0:
				_ladder_rows.append(deck.floor_row + 1)
	_refresh_windows()
	_grid.prune_edges()
	return true
