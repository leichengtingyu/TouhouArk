class_name M2DeckOps
extends RefCounted
## M2 甲板算法规：动态扩建、层间过渡行四态、舷窗外推/内缩、白昼无损拆除。
##
## 职责边界：
## - 只操作 GridModel 的格子类型、平台覆盖与占格数据，视觉层自己订阅 grid_changed 刷新。
## - 层坐标走严格的 3 行周期：对第 d 层（d = 0..max_decks-1）
##   y_bottom = base_floor_row - 3*d、y_top = y_bottom - 1、y_slab = y_bottom - 2。
##   y_slab 就是这一层与上一层之间的“层间过渡行”。
## - 层间过渡行（y_slab）统一抽象成 4 种互斥状态：
##   DECK_SLAB（默认楼板，承重 / 阻挡上下通行 / 垂直水密）、
##   LADDER（承重 / 可攀爬 / 上下贯通）、
##   HULL_WALL（承重 / 不可攀爬 / 垂直水密）、
##   ATRIUM_OPEN（拆楼板打通挑高，不承重 / 上下打通）。
## - 任何结构改动都要过一遍“与 Deck 0 连通”的广度优先遍历（BFS），
##   严禁出现与底层断开的空中孤岛。
## - 甲板列被锁定在 [reserve_edge_columns, width-1-reserve_edge_columns]，
##   最外侧那几列永久留给外缘舷窗，舷窗永远不会被挤出画布。
## - 两段独立甲板在中间接触合拢时，接缝列会生成舱内隔墙 PARTITION（不是舷窗）。
## - 这里的“甲板”是地板格；家具是占格记录，两者互不混淆。

const KIND_CORE: StringName = &"core_platform"
const KIND_HORIZONTAL: StringName = &"expand_deck_horizontal"
const KIND_UPPER: StringName = &"build_upper_deck"
const KIND_PARTITION: StringName = &"build_partition"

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
## 目标列不在已建成舱室内部。
const ERR_NOT_INTERIOR: StringName = &"not_interior"
## 目标列位于船体最外侧边界，不可砌隔墙。
const ERR_OUTER_BOUNDARY: StringName = &"outer_boundary"
## 目标列属于梯井列，禁止封堵。
const ERR_LADDER_WELL: StringName = &"ladder_well"

## 塞钱箱（总电闸）方块 id：固定放在初始 Deck 0 平台上。
const BREAKER_BOX_BLOCK_ID: StringName = &"donation_box_1x1"
const BREAKER_BOX_TRAIT: String = "main_breaker"

## 拆除信息里的类型标记。
const REMOVE_NONE: StringName = &"none"
const REMOVE_FURNITURE: StringName = &"furniture"
const REMOVE_LADDER: StringName = &"ladder"
const REMOVE_DECK: StringName = &"deck"
const REMOVE_PARTITION: StringName = &"partition"
const REMOVE_HULL_WALL: StringName = &"hull_wall"
const REMOVE_SLAB: StringName = &"slab"
const REMOVE_PLATFORM: StringName = &"platform"

## 拆除被拒时的补充提示码（没有补充信息时为 DETAIL_NONE）。
const DETAIL_NONE: StringName = &""
## 拆掉之后会留下失去梯子水平连通的悬空高架平台。
const DETAIL_PLATFORM_CHAIN: StringName = &"platform_chain"
## 隔墙正下方的楼板不能拆穿：否则隔墙会悬空挂在挑高大厅上方。
const DETAIL_PARTITION_ABOVE: StringName = &"partition_above"

## 四邻域偏移。
const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
]

## 一层甲板的行信息。
class DeckInfo:
	extends RefCounted

	var index: int = 0
	## 上半行（头顶净空 / 舷窗所在行）。
	var window_row: int = 0
	## 承重底行（玩家站立的一排）。
	var floor_row: int = 0
	## 层间过渡行：位于本层正上方，介于本层与上一层之间。
	var slab_row: int = 0


var physics: ShipPhysics
var _row_period: int
var _grid: GridModel = null
var _registry: DeckRegistry = null
var _decks: Array[DeckInfo] = []
var _slab_rows: Array[int] = []
var _cost_expand: int = 10
var _cost_ladder: int = 8
var _cost_upper: int = 12
var _cost_hull_wall: int = 5
var _cost_platform: int = 3
var _cost_partition: int = 3
var _refund_deck_rate: float = 0.8
var _refund_ladder_rate: float = 0.8
var _refund_hull_wall_rate: float = 0.8
var _refund_platform_rate: float = 0.8
var _leak_deck_index: int = 0
var _reserved_edge_columns: int = 1
## 动态船体上限参数。
var _base_hull_hp: int = 3
var _hull_hp_per_2_columns: int = 1
var _max_hull_hp_cap: int = 20
var _hull_repair_cost: int = 10
## 已经拆除过的隔墙接缝（key 见 _partition_key）：永久贯通，不会再自动长出隔墙。
var _removed_partitions: Dictionary = {}
var _furniture_cost_cache: Dictionary = {}


## 绑定网格与 M2 配置。
func setup(grid: GridModel, config: Dictionary) -> bool:
	_grid = grid
	physics = ShipPhysics.new(config.ship_physics) if config.has("ship_physics") else null
	_registry = DeckRegistry.new()

	var decks_cfg: Dictionary = ConfigLoader.get_dict(config, "decks")
	var base_floor_row: int = ConfigLoader.get_int(decks_cfg, "base_floor_row", 8)
	_row_period = maxi(ConfigLoader.get_int(decks_cfg, "row_period", 3), 3)
	var max_decks := ConfigLoader.get_int(decks_cfg, "max_decks", 1)

	_decks.clear()
	for index: int in range(max_decks):
		var info: DeckInfo = DeckInfo.new()
		info.index = index
		info.floor_row = base_floor_row - _row_period * index
		info.window_row = info.floor_row - 1
		info.slab_row = info.floor_row - 2
		_decks.append(info)

	# 过渡行只存在于“还有上一层”的位置：最顶那层头顶没有东西可撑。
	_slab_rows.clear()
	for index: int in range(max_decks - 1):
		_slab_rows.append(_decks[index].slab_row)

	# 向上加盖需要负行：按推演出的最顶行给网格补足顶部留白。
	var needed_extent: int = 0
	for deck: DeckInfo in _decks:
		needed_extent = maxi(needed_extent, -deck.window_row)
		needed_extent = maxi(needed_extent, -deck.slab_row)
	if _grid.top_extent < needed_extent:
		_grid.set_top_extent(needed_extent)

	var build: Dictionary = ConfigLoader.get_dict(config, "build")
	_cost_expand = ConfigLoader.get_int(build, "expand_deck_horizontal", 10)
	_cost_ladder = ConfigLoader.get_int(build, "build_ladder", 8)
	_cost_upper = ConfigLoader.get_int(build, "build_upper_deck", 12)
	_cost_hull_wall = ConfigLoader.get_int(build, "build_hull_wall", 5)
	_cost_platform = ConfigLoader.get_int(build, "build_platform", 3)
	_cost_partition = ConfigLoader.get_int(build, "build_partition", 3)

	var furniture_costs: Dictionary = ConfigLoader.get_dict(build, "furniture")
	set_furniture_costs(furniture_costs)

	var refund: Dictionary = ConfigLoader.get_dict(config, "refund")
	_refund_deck_rate = clampf(ConfigLoader.get_float(refund, "deck", 0.8), 0.0, 1.0)
	_refund_ladder_rate = clampf(ConfigLoader.get_float(refund, "ladder", 0.8), 0.0, 1.0)
	_refund_hull_wall_rate = clampf(ConfigLoader.get_float(refund, "hull_wall", 0.8), 0.0, 1.0)
	_refund_platform_rate = clampf(ConfigLoader.get_float(refund, "platform", 0.8), 0.0, 1.0)

	var crisis: Dictionary = ConfigLoader.get_dict(config, "crisis")
	_leak_deck_index = ConfigLoader.get_int(crisis, "leak_deck_index", 0)

	var boundary: Dictionary = ConfigLoader.get_dict(config, "boundary")
	_reserved_edge_columns = maxi(ConfigLoader.get_int(boundary, "reserve_edge_columns", 1), 0)

	var hull: Dictionary = ConfigLoader.get_dict(config, "hull")
	_base_hull_hp = maxi(ConfigLoader.get_int(hull, "base_hull_hp", 3), 1)
	_hull_hp_per_2_columns = maxi(ConfigLoader.get_int(hull, "hull_hp_per_2_columns", 1), 0)
	_max_hull_hp_cap = maxi(ConfigLoader.get_int(hull, "max_hull_hp_cap", 20), _base_hull_hp)
	_hull_repair_cost = maxi(ConfigLoader.get_int(hull, "hull_repair_cost", 10), 0)
	return true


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
## 层间过渡行归属它上方那层：默认楼板就挂在那一列上。
func is_built_column_at(cell: Vector2i) -> bool:
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck != null:
		return has_built_column(deck.index, cell.x)
	for other: DeckInfo in _decks:
		if other.floor_row + 1 == cell.y:
			return has_built_column(other.index, cell.x)
	return false


## 层间过渡行（可架梯子 / 承重舱壁 / 拆楼板打通挑高）。
func get_ladder_rows() -> Array[int]:
	return _slab_rows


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


func get_cost_hull_wall() -> int:
	return _cost_hull_wall


func get_cost_platform() -> int:
	return _cost_platform


func get_cost_partition() -> int:
	return _cost_partition


func get_refund_deck_rate() -> float:
	return _refund_deck_rate


func furniture_step(card: BlockDefinition) -> int:
	# 旧 2×2 舱壁在单层内占满两行，单列纵向卡按相邻甲板计。
	return -_row_period if card.size.x == 1 and card.size.y > 1 else 1


func hull_edges() -> Vector2i:
	var limits := Vector2i(_grid.width, -1)
	for deck in _decks:
		var columns := get_built_columns(deck.index)
		if not columns.is_empty():
			limits.x = mini(limits.x, columns.front())
			limits.y = maxi(limits.y, columns.back())
	return limits


func _covers_open_sky(cell: Vector2i) -> bool:
	for y in range(cell.y + 1, _grid.height):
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
	for deck: DeckInfo in _decks:
		if row == deck.window_row or row == deck.floor_row:
			return deck
	return null


## 这一行是不是层间过渡行。
func is_slab_row(row: int) -> bool:
	return _slab_rows.has(row)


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


## 这一格是不是甲板（FLOOR 或舱内隔墙 PARTITION）。
func _is_deck_cell(pos: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(pos):
		return false
	var cell_type: int = _grid.get_cell_type(pos)
	return cell_type == GridModel.CellType.FLOOR or cell_type == GridModel.CellType.PARTITION


## 这一列在该层是否属于甲板。
func _is_deck_column(deck: DeckInfo, column: int) -> bool:
	return _is_deck_cell(Vector2i(column, deck.floor_row))


## 楼板正上方同一列是不是舱内隔墙（隔墙悬空挂在挑高大厅上方是隐患）。
func _has_partition_above(cell: Vector2i) -> bool:
	for dy: int in [1, 2]:
		var probe: Vector2i = Vector2i(cell.x, cell.y - dy)
		if not _grid.is_in_bounds(probe):
			continue
		if _grid.get_cell_type(probe) == GridModel.CellType.PARTITION:
			return true
	return false


## 这一列是不是“接缝列”：左右两侧都已经是甲板列。
func _is_bridge_column(deck: DeckInfo, column: int) -> bool:
	return _is_deck_column(deck, column - 1) and _is_deck_column(deck, column + 1)


## 从 column 往 direction 方向扫，连续甲板段里有没有舱内隔墙。
func _run_has_partition(deck: DeckInfo, column: int, direction: int) -> bool:
	var x: int = column + direction
	while _grid.is_in_bounds(Vector2i(x, deck.floor_row)):
		var cell_type: int = _grid.get_cell_type(Vector2i(x, deck.floor_row))
		if cell_type != GridModel.CellType.FLOOR and cell_type != GridModel.CellType.PARTITION:
			return false
		if cell_type == GridModel.CellType.PARTITION:
			return true
		x += direction
	return false


## 这一列是不是“单列真正接缝”：左右两段独立甲板之间只差这一列。
## - 只看左右两列 x-1 / x+1：必须都是本层已建甲板列（合拢前两段互不相连）；
##   目标列自身是“还空着”还是“刚刚填进去”都不影响结论 ——
##   因此本函数在写入 GridModel / DeckRegistry 之前还是之后调用都成立，
##   杜绝“先写入再判定”把接缝恒判成 false 的执行顺序陷阱；
## - 左右两段甲板里都不能已经有舱内隔墙：一次合拢只留一列隔墙，
##   否则中途填补空隙（例如先填中间列）会并排长出两列隔墙。
func _is_single_column_seam(deck: DeckInfo, column: int) -> bool:
	if not _is_deck_column(deck, column - 1) or not _is_deck_column(deck, column + 1):
		return false
	return not _run_has_partition(deck, column, -1) and not _run_has_partition(deck, column, 1)


## 甲板底行这一格脚下有没有实体地板（楼板 / 梯子 / 承重舱壁）。
## 挑高开口上方是空的，除非玩家自己铺了高架平台，否则不能踩也不能放地面家具。
func has_floor_below(cell: Vector2i) -> bool:
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck == null or cell.y != deck.floor_row:
		return false
	if deck.index == 0:
		return true
	var below_type: int = _grid.get_cell_type(Vector2i(cell.x, deck.floor_row + 1))
	return below_type == GridModel.CellType.DECK_SLAB \
		or below_type == GridModel.CellType.LADDER \
		or below_type == GridModel.CellType.HULL_WALL


## 这一格脚下有没有可以站人的表面：实体地板（楼板 / 梯子 / 承重舱壁），
## 或者玩家自己铺的高架平台。
## 平台只提供“站得住”，绝不参与承重判定：撑不起上层甲板，也当不了默认楼板。
func has_stand_surface_below(cell: Vector2i) -> bool:
	if has_floor_below(cell):
		return true
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck == null or cell.y != deck.floor_row:
		return false
	return _grid.is_platform(Vector2i(cell.x, deck.floor_row + 1))


## 这一层是否已经通过至少一处有效垂直支撑（LADDER / HULL_WALL）与下层连通。
func _layer_has_vertical_support(deck_index: int) -> bool:
	var deck: DeckInfo = _deck_at(deck_index)
	if deck == null or deck.index == 0:
		return false
	var slab_row: int = deck.floor_row + 1
	for x: int in range(_reserved_edge_columns, _grid.width - _reserved_edge_columns):
		var slab_type: int = _grid.get_cell_type(Vector2i(x, slab_row))
		if slab_type == GridModel.CellType.LADDER or slab_type == GridModel.CellType.HULL_WALL:
			return true
	return false


# —— 结构连通性 BFS（防空中孤岛）——

## 造一个“假想视图”上下文：excluded 里的格子当作不存在，
## overrides 覆盖格子类型，platforms 追加假想平台。
func _make_context(
	excluded: Dictionary = {},
	overrides: Dictionary = {},
	platforms: Dictionary = {}
) -> Dictionary:
	return {"excluded": excluded, "overrides": overrides, "platforms": platforms}


func _view_type(ctx: Dictionary, pos: Vector2i) -> int:
	if (ctx["excluded"] as Dictionary).has(pos):
		return GridModel.CellType.VOID
	var overrides: Dictionary = ctx["overrides"]
	if overrides.has(pos):
		return int(overrides[pos])
	return _grid.get_cell_type(pos)


func _view_platform(ctx: Dictionary, pos: Vector2i) -> bool:
	if (ctx["excluded"] as Dictionary).has(pos):
		return false
	if (ctx["platforms"] as Dictionary).has(pos):
		return true
	return _grid.is_platform(pos)


func _is_deck_node(ctx: Dictionary, pos: Vector2i) -> bool:
	var cell_type: int = _view_type(ctx, pos)
	if cell_type != GridModel.CellType.FLOOR and cell_type != GridModel.CellType.PARTITION:
		return false
	return get_deck_at_row(pos.y) != null


func _is_transition_node(ctx: Dictionary, pos: Vector2i) -> bool:
	var cell_type: int = _view_type(ctx, pos)
	if cell_type != GridModel.CellType.LADDER \
			and cell_type != GridModel.CellType.DECK_SLAB \
			and cell_type != GridModel.CellType.HULL_WALL:
		return false
	return _slab_rows.has(pos.y)


func _is_ladder_node(ctx: Dictionary, pos: Vector2i) -> bool:
	return _view_type(ctx, pos) == GridModel.CellType.LADDER and _slab_rows.has(pos.y)


## 两格之间算不算结构连通。
## - 甲板 ↔ 甲板：同层左右相邻的**横向承重边（双向）** + 同列上下相邻（同一段 1×2 甲板）。
## - 过渡行 ↔ 过渡行：同行左右相邻。
## - 过渡行 ↔ 甲板：同列上下相邻。
## - 高架平台不承担任何垂直承重，也不进结构连通图（锚定单独判定）。
func _linked(ctx: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var horizontal: bool = a.y == b.y and absi(a.x - b.x) == 1
	var vertical: bool = a.x == b.x and absi(a.y - b.y) == 1
	if not horizontal and not vertical:
		return false

	var a_deck: bool = _is_deck_node(ctx, a)
	var b_deck: bool = _is_deck_node(ctx, b)
	var a_trans: bool = _is_transition_node(ctx, a)
	var b_trans: bool = _is_transition_node(ctx, b)

	if a_deck and b_deck:
		# 横向承重边：只要一段上层甲板有一列由下方的 LADDER / HULL_WALL 垂直支撑，
		# 隔壁列拆掉楼板打通挑高之后，整段甲板仍然通过横向结构与 Deck 0 连通。
		return horizontal or vertical
	if a_trans and b_trans:
		return horizontal
	if (a_deck and b_trans) or (a_trans and b_deck):
		return vertical
	return false


## 这一格是不是连通图的根：Deck 0 的甲板格。
func _is_root_node(ctx: Dictionary, pos: Vector2i) -> bool:
	if not _is_deck_node(ctx, pos):
		return false
	var deck: DeckInfo = get_deck_at_row(pos.y)
	return deck != null and deck.index == 0


func _collect_nodes(ctx: Dictionary) -> Array[Vector2i]:
	var nodes: Array[Vector2i] = []
	var excluded: Dictionary = ctx["excluded"]
	for y: int in range(-_grid.top_extent, _grid.height):
		for x: int in range(_grid.width):
			var pos: Vector2i = Vector2i(x, y)
			if excluded.has(pos):
				continue
			if _is_deck_node(ctx, pos) or _is_transition_node(ctx, pos):
				nodes.append(pos)
	return nodes


## 从 Deck 0 出发做 BFS，返回所有够不着的结构格（空中孤岛）。
func _find_disconnected(ctx: Dictionary) -> Array[Vector2i]:
	var nodes: Array[Vector2i] = _collect_nodes(ctx)
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = []
	for pos: Vector2i in nodes:
		if _is_root_node(ctx, pos):
			visited[pos] = true
			queue.append(pos)

	var head: int = 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for offset: Vector2i in NEIGHBOR_OFFSETS:
			var neighbor: Vector2i = current + offset
			if not _grid.is_in_bounds(neighbor):
				continue
			if visited.has(neighbor):
				continue
			if not _linked(ctx, current, neighbor):
				continue
			visited[neighbor] = true
			queue.append(neighbor)

	var result: Array[Vector2i] = []
	for pos: Vector2i in nodes:
		if not visited.has(pos):
			result.append(pos)
	return result


## 当前世界里所有与 Deck 0 断开的结构格 + 失去锚定的悬空平台（自检与调试用）。
func find_airborne_cells() -> Array[Vector2i]:
	var ctx: Dictionary = _make_context()
	var result: Array[Vector2i] = _find_disconnected(ctx)
	result.append_array(_find_orphan_platforms(ctx))
	return result


## 假想改动之后是否“坏掉”：结构与 Deck 0 断开，或有平台失去锚定。
func _is_disconnected(ctx: Dictionary) -> bool:
	if not _find_disconnected(ctx).is_empty():
		return true
	return not _find_orphan_platforms(ctx).is_empty()


## 假想改动之后如果出现悬空平台，返回 DETAIL_PLATFORM_CHAIN，否则返回 DETAIL_NONE。
func _disconnect_detail(ctx: Dictionary) -> StringName:
	if not _find_orphan_platforms(ctx).is_empty():
		return DETAIL_PLATFORM_CHAIN
	return DETAIL_NONE


# —— 高架平台锚定（严格水平链式）——

## 假想视图里这一格脚下有没有实体地板（楼板 / 梯子 / 承重舱壁）。
func _view_has_floor_below(ctx: Dictionary, cell: Vector2i) -> bool:
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck == null or cell.y != deck.floor_row:
		return false
	if deck.index == 0:
		return true
	var below: Vector2i = Vector2i(cell.x, deck.floor_row + 1)
	var below_type: int = _view_type(ctx, below)
	return below_type == GridModel.CellType.DECK_SLAB \
		or below_type == GridModel.CellType.LADDER \
		or below_type == GridModel.CellType.HULL_WALL


## 这一行是不是某一层的承重底行。
func _is_deck_floor_row(row: int) -> bool:
	for deck: DeckInfo in _decks:
		if deck.floor_row == row:
			return true
	return false


## 这一块平台是否直接贴着锚点：
## - y_slab 行：同一行水平紧邻的 LADDER；
## - y_slab + 1 行（舱室二层）：相邻列的梯井（对角一格的 y_slab 行 LADDER）；
## - y_slab - 1 行（挑高缺口上方的空中过桥）：同 y 行水平紧邻、且脚下有实体地板的甲板格。
func _is_platform_anchor(ctx: Dictionary, pos: Vector2i) -> bool:
	for side: int in [-1, 1]:
		var x: int = pos.x + side
		var neighbor: Vector2i = Vector2i(x, pos.y)
		var well_neighbor: Vector2i = Vector2i(x, pos.y - 1)
		if not _grid.is_in_bounds(neighbor):
			continue
		if _is_ladder_node(ctx, neighbor):
			return true
		if _grid.is_in_bounds(well_neighbor) and _is_ladder_node(ctx, well_neighbor):
			return true
		if _is_deck_floor_row(pos.y) and not _view_has_floor_below(ctx, pos):
			if _view_type(ctx, neighbor) == GridModel.CellType.FLOOR \
					and _view_has_floor_below(ctx, neighbor):
				return true
	return false


## 平台锚定检查：每块平台都必须能通过同 y 行的连续平台水平链到达某个锚点。
## 返回失去锚定的悬空平台格。
func _find_orphan_platforms(ctx: Dictionary) -> Array[Vector2i]:
	var platforms: Array[Vector2i] = []
	for y: int in range(-_grid.top_extent, _grid.height):
		for x: int in range(_grid.width):
			var pos: Vector2i = Vector2i(x, y)
			if _view_platform(ctx, pos):
				platforms.append(pos)
	if platforms.is_empty():
		return platforms

	var anchored: Dictionary = {}
	var queue: Array[Vector2i] = []
	for pos: Vector2i in platforms:
		if _is_platform_anchor(ctx, pos):
			anchored[pos] = true
			queue.append(pos)

	var head: int = 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for side: int in [-1, 1]:
			var neighbor: Vector2i = Vector2i(current.x + side, current.y)
			if anchored.has(neighbor):
				continue
			if not _view_platform(ctx, neighbor):
				continue
			anchored[neighbor] = true
			queue.append(neighbor)

	var orphans: Array[Vector2i] = []
	for pos: Vector2i in platforms:
		if not anchored.has(pos):
			orphans.append(pos)
	return orphans


# —— 横向扩建（仅限底层 Deck 0）——

## 同层横向扩建甲板（1×2）的校验。
func check_expand_deck(deck_index: int, column: int) -> StringName:
	var deck: DeckInfo = _deck_at(deck_index)
	if deck == null:
		return ERR_NO_TARGET
	if deck.index != 0:
		# 上层甲板一律走加盖管线（会自动补楼板）。
		return ERR_WRONG_ROW
	if not _column_in_range(column):
		return ERR_OUT_OF_BOUNDS

	var top_cell: Vector2i = Vector2i(column, deck.window_row)
	var bottom_cell: Vector2i = Vector2i(column, deck.floor_row)
	if _grid.is_occupied(top_cell) or _grid.is_occupied(bottom_cell):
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
func apply_expand_deck(deck_index: int, column: int) -> bool:
	if check_expand_deck(deck_index, column) != OK:
		return false
	var deck: DeckInfo = _deck_at(deck_index)
	# 接缝判定必须在写入 GridModel / DeckRegistry 之前完成：
	# 判定只看左右两列，与目标列自身状态无关，先后顺序都不会改变结论。
	var should_make_partition: bool = _is_single_column_seam(deck, column)
	var cells: Array[Vector2i] = [
		Vector2i(column, deck.window_row),
		Vector2i(column, deck.floor_row)
	]
	for cell: Vector2i in cells:
		_grid.set_cell_type(cell, GridModel.CellType.FLOOR)
	_registry.add_segment(KIND_HORIZONTAL, cells, get_cost_expand(column), deck_index, column)
	_registry.add_built_column(deck.index, column)
	_refresh_windows()
	if should_make_partition:
		_create_partition(deck, column)
	EventBus.hull_expanded.emit(cells, KIND_HORIZONTAL)
	return true


# —— 层间过渡行：梯子 / 承重舱壁 ——

## 过渡行结构的通用校验：必须落在过渡行、脚下有甲板支撑。
func _check_transition_cell(cell: Vector2i) -> StringName:
	if not _grid.is_in_bounds(cell):
		return ERR_OUT_OF_BOUNDS
	if not _column_in_range(cell.x):
		return ERR_OUT_OF_BOUNDS
	if not _slab_rows.has(cell.y):
		return ERR_WRONG_ROW
	if _covers_open_sky(cell):
		return &"cannot_cover"
	var cell_type: int = _grid.get_cell_type(cell)
	# 可以在空过渡行建造，也可以顶替已有的默认楼板。
	if cell_type != GridModel.CellType.VOID and cell_type != GridModel.CellType.DECK_SLAB:
		return ERR_OCCUPIED
	if _grid.is_occupied(cell) or _grid.is_platform(cell):
		return ERR_OCCUPIED
	var support: Vector2i = Vector2i(cell.x, cell.y + 1)
	if not _is_deck_cell(support):
		return ERR_NO_SUPPORT
	# 正下方楼层必须支撑完整：(x, y_slab + 2) 必须是甲板承重底行且脚下有实体地板。
	# 严禁在下方完全是外部空气的悬空位置架设上层梯子或承重舱壁。
	var floor_cell: Vector2i = Vector2i(cell.x, cell.y + 2)
	if not _is_deck_cell(floor_cell) or not has_floor_below(floor_cell):
		return ERR_NO_SUPPORT
	return OK


## 架设梯子（1×1）的校验。
func check_build_ladder(cell: Vector2i) -> StringName:
	return _check_transition_cell(cell)


## 执行架梯子。
func apply_build_ladder(cell: Vector2i) -> bool:
	if check_build_ladder(cell) != OK:
		return false
	_grid.set_cell_type(cell, GridModel.CellType.LADDER)
	return true


## 架设承重舱壁（1×1）的校验。
func check_build_hull_wall(cell: Vector2i) -> StringName:
	return _check_transition_cell(cell)


## 执行架设承重舱壁。
func apply_build_hull_wall(cell: Vector2i) -> bool:
	if check_build_hull_wall(cell) != OK:
		return false
	_grid.set_cell_type(cell, GridModel.CellType.HULL_WALL)
	return true


# —— 加盖上层甲板 ——

## 加盖上层甲板（1×2）的校验。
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
	if _grid.is_occupied(top_cell) or _grid.is_occupied(bottom_cell):
		return ERR_OCCUPIED
	if _grid.is_platform(top_cell) or _grid.is_platform(bottom_cell):
		return ERR_OCCUPIED

	var slab_cell: Vector2i = Vector2i(column, deck.floor_row + 1)
	var slab_type: int = _grid.get_cell_type(slab_cell)
	if slab_type == GridModel.CellType.ATRIUM_OPEN \
			or slab_type == GridModel.CellType.PARTITION:
		return ERR_OCCUPIED
	if _grid.is_platform(slab_cell):
		return ERR_OCCUPIED

	var had_column_ladder: bool = top_type == GridModel.CellType.LADDER or bottom_type == GridModel.CellType.LADDER
	# 这一层必须已经通过至少一处 LADDER / HULL_WALL 与下层连通；
	# 否则这一列本身必须直接建在梯子或承重舱壁上。
	if not _layer_has_vertical_support(deck_index) \
			and slab_type != GridModel.CellType.LADDER \
			and slab_type != GridModel.CellType.HULL_WALL \
			and not had_column_ladder:
		return ERR_NO_SUPPORT

	# 假想建好之后，整张结构图不能出现与 Deck 0 断开的孤岛。
	var overrides: Dictionary = {
		top_cell: GridModel.CellType.FLOOR,
		bottom_cell: GridModel.CellType.FLOOR,
	}
	if slab_type == GridModel.CellType.VOID or slab_type == GridModel.CellType.WINDOW:
		overrides[slab_cell] = GridModel.CellType.LADDER if had_column_ladder else GridModel.CellType.DECK_SLAB
	elif had_column_ladder and slab_type == GridModel.CellType.DECK_SLAB:
		overrides[slab_cell] = GridModel.CellType.LADDER
	if not _find_disconnected(_make_context({}, overrides)).is_empty():
		return ERR_NO_SUPPORT
	return OK


## 执行加盖上层甲板。
func apply_build_upper_deck(deck_index: int, column: int) -> bool:
	if check_build_upper_deck(deck_index, column) != OK:
		return false
	var deck: DeckInfo = _deck_at(deck_index)
	# 接缝判定必须在写入 GridModel / DeckRegistry 之前完成：
	# 判定只看左右两列，与目标列自身状态无关，先后顺序都不会改变结论。
	var top_cell: Vector2i = Vector2i(column, deck.window_row)
	var bottom_cell: Vector2i = Vector2i(column, deck.floor_row)
	var had_column_ladder: bool = _grid.get_cell_type(top_cell) == GridModel.CellType.LADDER \
		or _grid.get_cell_type(bottom_cell) == GridModel.CellType.LADDER
	var should_make_partition: bool = _is_single_column_seam(deck, column) and not had_column_ladder
	var cells: Array[Vector2i] = [top_cell, bottom_cell]
	for cell: Vector2i in cells:
		_grid.set_cell_type(cell, GridModel.CellType.FLOOR)
	# 默认楼板：上层甲板落成时自动补上；若原本是室外梯子或过渡行梯子则完整保留为室内梯井。
	var slab_cell: Vector2i = Vector2i(column, deck.floor_row + 1)
	var slab_type: int = _grid.get_cell_type(slab_cell)
	if had_column_ladder and (slab_type == GridModel.CellType.VOID or slab_type == GridModel.CellType.DECK_SLAB or slab_type == GridModel.CellType.WINDOW):
		_grid.set_cell_type(slab_cell, GridModel.CellType.LADDER)
	elif slab_type == GridModel.CellType.VOID or slab_type == GridModel.CellType.WINDOW:
		_grid.set_cell_type(slab_cell, GridModel.CellType.DECK_SLAB)
	_registry.add_segment(KIND_UPPER, cells, get_cost_upper(deck_index, column), deck_index, column)
	_registry.add_built_column(deck.index, column)
	_refresh_windows()
	if should_make_partition:
		_create_partition(deck, column)
	EventBus.hull_expanded.emit(cells, KIND_UPPER)
	return true


# —— 高架平台（零跳跃）——

## 这一格能不能铺高架平台：必须是船体内部的空气格，并且能被锚定——
## 要么直接贴着锚点（y_slab 行的梯子 / 舱室二层的梯井 / 挑高缺口旁的实体甲板），
## 要么接到同 y 行已有的平台链上。垂直贴着楼板 / 顶棚一律不算锚定：严禁凭空飘浮。
func check_build_platform(cell: Vector2i) -> StringName:
	if _grid.is_in_bounds(cell) and _covers_open_sky(cell):
		return &"cannot_cover"
	if not _grid.is_in_bounds(cell):
		return ERR_OUT_OF_BOUNDS
	if not _column_in_range(cell.x):
		return ERR_OUT_OF_BOUNDS
	if _grid.is_platform(cell):
		return ERR_OCCUPIED
	var cell_type: int = _grid.get_cell_type(cell)
	var is_air: bool = cell_type == GridModel.CellType.VOID or cell_type == GridModel.CellType.ATRIUM_OPEN
	# 甲板格也算“内部空气格”：上半行是头顶净空，底行则可能是被拆掉楼板后的悬空地板。
	var is_deck_air: bool = cell_type == GridModel.CellType.FLOOR and get_deck_at_row(cell.y) != null
	if not is_air and not is_deck_air:
		return ERR_OCCUPIED
	# 不与地面实体家具重叠。
	if _grid.get_occupant_id_in_slot(cell, GridModel.SLOT_FLOOR_SOLID) != GridModel.NO_OCCUPANT:
		return ERR_OCCUPIED

	# 严格水平链式锚定：假想铺上之后，整张平台链不允许出现失去锚定的悬空平台。
	var extra: Dictionary = {cell: true}
	if not _find_orphan_platforms(_make_context({}, {}, extra)).is_empty():
		return ERR_NO_SUPPORT
	return OK


## 执行铺设高架平台。
func apply_build_platform(cell: Vector2i) -> bool:
	if check_build_platform(cell) != OK:
		return false
	_grid.set_platform(cell, true)
	return true


# —— 舱内水密隔墙（BUILD_PARTITION）——

## 建造舱内水密隔墙（整层垂直双格落位）的校验。
func check_build_partition(cell: Vector2i) -> StringName:
	if _grid == null or not _grid.is_in_bounds(cell):
		return ERR_OUT_OF_BOUNDS
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck == null:
		return ERR_WRONG_ROW
	if not _column_in_range(cell.x):
		return ERR_OUT_OF_BOUNDS
	if not has_built_column(deck.index, cell.x) or not _is_deck_column(deck, cell.x):
		return ERR_NOT_INTERIOR
	if not _is_bridge_column(deck, cell.x):
		return ERR_OUTER_BOUNDARY

	var top_cell: Vector2i = Vector2i(cell.x, deck.window_row)
	var bottom_cell: Vector2i = Vector2i(cell.x, deck.floor_row)
	var top_type: int = _grid.get_cell_type(top_cell)
	var bottom_type: int = _grid.get_cell_type(bottom_cell)

	if top_type == GridModel.CellType.LADDER or bottom_type == GridModel.CellType.LADDER:
		return ERR_LADDER_WELL
	if _grid.is_platform(top_cell) or _grid.is_platform(bottom_cell):
		return ERR_OCCUPIED
	if _grid.is_occupied(top_cell) or _grid.is_occupied(bottom_cell):
		return ERR_OCCUPIED
	if top_type != GridModel.CellType.FLOOR or bottom_type != GridModel.CellType.FLOOR:
		return ERR_OCCUPIED

	if _slab_rows.has(deck.slab_row):
		var above_slab: Vector2i = Vector2i(cell.x, deck.slab_row)
		if _grid.is_in_bounds(above_slab):
			var above_type: int = _grid.get_cell_type(above_slab)
			if above_type == GridModel.CellType.LADDER:
				return ERR_LADDER_WELL
			if above_type == GridModel.CellType.ATRIUM_OPEN:
				return ERR_OCCUPIED
	if deck.index > 0:
		var below_slab: Vector2i = Vector2i(cell.x, deck.floor_row + 1)
		if _grid.is_in_bounds(below_slab):
			var below_type: int = _grid.get_cell_type(below_slab)
			if below_type == GridModel.CellType.LADDER:
				return ERR_LADDER_WELL
			if not has_floor_below(bottom_cell):
				return ERR_NO_SUPPORT
	return OK


## 执行建造舱内水密隔墙：同步写入 window_row 与 floor_row 为 PARTITION，
## 并同步清理“永久贯通”标记（不破坏自动合并规则，后续仍可被 REMOVE_PARTITION 拆除）。
func apply_build_partition(cell: Vector2i) -> bool:
	if check_build_partition(cell) != OK:
		return false
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck == null:
		return false
	for row: int in [deck.window_row, deck.floor_row]:
		_grid.set_cell_type(Vector2i(cell.x, row), GridModel.CellType.PARTITION)
	_removed_partitions.erase(_partition_key(deck.index, cell.x))
	_refresh_windows()
	return true


# —— 拆除 ——

## 查询某格的拆除信息：{type, reason, refund, cost, removed, occupant_ids, column_key, segment_id}。
## 注意：这里只做“能不能拆、拆了退多少”的判定，绝不产生任何废料。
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
	# 塞钱箱（总电闸）是开局固定设施：拆掉就再也合不了闸，一律拒绝。
	if not occupants.is_empty():
		# 先摘墙挂，再拆地面。一次操作对应一个实例、一次退款和一个撤销点。
		var target := occupants.front() as GridModel.Occupant
		for occupant in occupants:
			if occupant.slot_layer == GridModel.SLOT_WALL_MOUNT:
				target = occupant
		if target.block_type == BREAKER_BOX_BLOCK_ID or target.has_trait(BREAKER_BOX_TRAIT):
			info["reason"] = ERR_BREAKER_BOX
			return info
		info["type"] = REMOVE_FURNITURE
		info["reason"] = OK
		info["cost"] = _furniture_cost(target.block_type)
		info["refund"] = get_furniture_refund(target.block_type)
		info["occupant_ids"] = [target.id]
		return info

	# 高架平台：不承重，返还 80%；只要拆掉后没有悬空平台就放行。
	if _grid.is_platform(cell):
		info["type"] = REMOVE_PLATFORM
		info["cost"] = _cost_platform
		info["refund"] = int(floor(float(_cost_platform) * _refund_platform_rate))
		var platform_ctx: Dictionary = _make_context({cell: true})
		if _is_disconnected(platform_ctx):
			info["reason"] = ERR_DISCONNECT
			info["detail"] = _disconnect_detail(platform_ctx)
			return info
		info["reason"] = OK
		return info

	# 层间过渡行：梯子 / 承重舱壁 / 默认楼板。
	if _slab_rows.has(cell.y):
		var slab_type: int = _grid.get_cell_type(cell)
		for occ in _grid.get_occupants_at(cell + Vector2i.UP):
			if occ.slot_layer != GridModel.SLOT_WALL_MOUNT and (occ.size.x > 1 or occ.row_step < 0):
				info["reason"] = ERR_LOAD_BEARING
				return info
		if slab_type == GridModel.CellType.LADDER:
			info["type"] = REMOVE_LADDER
			info["cost"] = _cost_ladder
			info["refund"] = int(floor(float(_cost_ladder) * _refund_ladder_rate))
			var ladder_ctx: Dictionary = _make_context({cell: true})
			if _is_disconnected(ladder_ctx):
				info["reason"] = ERR_DISCONNECT
				info["detail"] = _disconnect_detail(ladder_ctx)
				return info
			info["reason"] = OK
			return info
		if slab_type == GridModel.CellType.HULL_WALL:
			info["type"] = REMOVE_HULL_WALL
			info["cost"] = _cost_hull_wall
			info["refund"] = int(floor(float(_cost_hull_wall) * _refund_hull_wall_rate))
			var wall_ctx: Dictionary = _make_context({cell: true})
			if _is_disconnected(wall_ctx):
				info["reason"] = ERR_DISCONNECT
				info["detail"] = _disconnect_detail(wall_ctx)
				return info
			info["reason"] = OK
			return info
		if slab_type == GridModel.CellType.DECK_SLAB:
			# 拆楼板 = 打通挑高大厅，返还 0 废料。
			info["type"] = REMOVE_SLAB
			info["cost"] = 0
			info["refund"] = 0
			# 隔墙正下方的楼板不许拆穿：否则隔墙会悬空挂在挑高大厅上方，
			# 在后续水密分舱里直接失效。
			if _has_partition_above(cell):
				info["reason"] = ERR_DISCONNECT
				info["detail"] = DETAIL_PARTITION_ABOVE
				return info
			var overrides: Dictionary = {cell: GridModel.CellType.ATRIUM_OPEN}
			var slab_ctx: Dictionary = _make_context({}, overrides)
			if _is_disconnected(slab_ctx):
				info["reason"] = ERR_DISCONNECT
				info["detail"] = _disconnect_detail(slab_ctx)
				return info
			info["reason"] = OK
			return info
		return info

	# 舱内隔墙：白昼可拆，返还 0 废料（杜绝反复建拆刷废料）。
	var partition_deck: DeckInfo = get_deck_at_row(cell.y)
	if partition_deck != null and _grid.get_cell_type(cell) == GridModel.CellType.PARTITION:
		info["type"] = REMOVE_PARTITION
		info["reason"] = OK
		info["cost"] = 0
		info["refund"] = 0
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

	# 承重校验：这一列不能压着家具。
	for occupied: Vector2i in segment.cells:
		if _grid.is_occupied(occupied):
			info["reason"] = ERR_LOAD_BEARING
			return info

	# 图连通性校验：假想移除这一列（连同它脚下的默认楼板）后，
	# 任何剩余的上层甲板 / 梯子 / 承重舱壁 / 高架平台都不许与 Deck 0 断开。
	var excluded: Dictionary = {}
	for occupied: Vector2i in segment.cells:
		excluded[occupied] = true
	var slab_cell: Vector2i = Vector2i(segment.column, deck.floor_row + 1)
	if deck.index > 0 and _grid.get_cell_type(slab_cell) == GridModel.CellType.DECK_SLAB:
		excluded[slab_cell] = true
	var deck_ctx: Dictionary = _make_context(excluded)
	if _is_disconnected(deck_ctx):
		info["reason"] = ERR_DISCONNECT
		info["detail"] = _disconnect_detail(deck_ctx)
		return info

	info["reason"] = OK
	return info


## 执行拆除。返回拆除信息，其中 removed 标记“是否真的拆掉了东西”。
## 调用方只能依据 removed == true 才允许发放退款。
func apply_remove_at(cell: Vector2i) -> Dictionary:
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

	if removal_type == REMOVE_PLATFORM:
		_grid.set_platform(cell, false)
		info["removed"] = true
		return info

	if removal_type == REMOVE_LADDER or removal_type == REMOVE_HULL_WALL:
		_grid.set_cell_type(cell, GridModel.CellType.VOID)
		info["removed"] = true
		return info

	if removal_type == REMOVE_SLAB:
		_grid.set_cell_type(cell, GridModel.CellType.ATRIUM_OPEN)
		# 挑高外墙自动封口与内侧残余清理统一走舷窗重算。
		_refresh_windows()
		info["removed"] = true
		return info

	if removal_type == REMOVE_PARTITION:
		var partition_deck: DeckInfo = get_deck_at_row(cell.y)
		if partition_deck == null:
			info["reason"] = ERR_NO_TARGET
			return info
		for row: int in [partition_deck.window_row, partition_deck.floor_row]:
			_grid.set_cell_type(Vector2i(cell.x, row), GridModel.CellType.FLOOR)
		# 记录这个接缝：以后再合拢也不会重新长出隔墙。
		_removed_partitions[_partition_key(partition_deck.index, cell.x)] = true
		_refresh_windows()
		info["removed"] = true
		return info

	var segment: DeckRegistry.Segment = _registry.find_segment_at(normalize_cell(cell))
	if segment == null:
		info["reason"] = ERR_NO_TARGET
		return info
	var deck: DeckInfo = _deck_at(segment.deck_index)
	for occupied: Vector2i in segment.cells:
		_grid.set_cell_type(occupied, GridModel.CellType.VOID)
		_grid.set_platform(occupied, false)
	if deck != null and deck.index > 0:
		var slab_cell: Vector2i = Vector2i(segment.column, deck.floor_row + 1)
		if _grid.get_cell_type(slab_cell) == GridModel.CellType.DECK_SLAB:
			_grid.set_cell_type(slab_cell, GridModel.CellType.VOID)
	_registry.remove_segment(segment)
	_registry.remove_built_column(segment.deck_index, segment.column)
	_refresh_windows()
	info["removed"] = true
	return info


## 家具拆除的返还额（100%）。
func get_furniture_refund(block_type: StringName) -> int:
	return int(floor(float(_furniture_cost(block_type))))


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
	return _collect_transition_cells(check_build_ladder)


## 当前可架承重舱壁的格子（用于视图高亮）。
func get_buildable_hull_wall_cells() -> Array[Vector2i]:
	return _collect_transition_cells(check_build_hull_wall)


func _collect_transition_cells(checker: Callable) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y: int in _slab_rows:
		for x: int in range(_reserved_edge_columns, _grid.width - _reserved_edge_columns):
			var cell: Vector2i = Vector2i(x, y)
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
	for y: int in range(-_grid.top_extent, _grid.height):
		for x: int in range(_reserved_edge_columns, _grid.width - _reserved_edge_columns):
			var cell: Vector2i = Vector2i(x, y)
			if check_build_platform(cell) == OK:
				cells.append(cell)
	return cells


## 当前可砌舱内水密隔墙的格子（用于视图高亮，每列包含 window_row 与 floor_row 双格）。
func get_buildable_partition_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for deck: DeckInfo in _decks:
		for x: int in range(_reserved_edge_columns, _grid.width - _reserved_edge_columns):
			if check_build_partition(Vector2i(x, deck.floor_row)) == OK:
				cells.append(Vector2i(x, deck.window_row))
				cells.append(Vector2i(x, deck.floor_row))
	return cells


# —— 家具成本 ——

## 家具建造成本。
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


# —— 隔墙与舷窗 ——

## 隔墙接缝的唯一键。
func _partition_key(deck_index: int, column: int) -> String:
	return "%d:%d" % [deck_index, column]


## 甲板列退款用的唯一键。
func _column_key(deck_index: int, column: int) -> String:
	return "%d:%d" % [deck_index, column]


## 这个接缝的隔墙是否已经被拆过（拆过就永久贯通，不再自动长出隔墙）。
func is_partition_seam_removed(deck_index: int, column: int) -> bool:
	return _removed_partitions.has(_partition_key(deck_index, column))


## 在接缝列生成 1 列宽、2 格高的舱内隔墙（占满该层 y_top 与 y_bottom）。
func _create_partition(deck: DeckInfo, column: int) -> void:
	if is_partition_seam_removed(deck.index, column):
		return
	for row: int in [deck.window_row, deck.floor_row]:
		var cell: Vector2i = Vector2i(column, row)
		if _grid.is_occupied(cell):
			continue
		_grid.set_cell_type(cell, GridModel.CellType.PARTITION)


## 把格坐标归一化到该层甲板的登记键（x, y_bottom）。
## 点甲板的上半格还是下半格，查到的都是同一段甲板。
func normalize_cell(cell: Vector2i) -> Vector2i:
	var deck: DeckInfo = get_deck_at_row(cell.y)
	if deck == null:
		return cell
	return Vector2i(cell.x, deck.floor_row)


## 当前所有甲板的外缘舷窗格（M2 的撞窗威胁刷在这里）。
func get_window_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for deck: DeckInfo in _decks:
		for cell: Vector2i in _deck_window_cells(deck):
			cells.append(cell)
	return cells


## 某层甲板的外缘舷窗格：只看这一行船体的最左 / 最右外侧各一扇。
## 上下层宽度不一致时，内收阶梯处绝不再长出“内侧舷窗”。
func _deck_window_cells(deck: DeckInfo) -> Array[Vector2i]:
	return _row_window_cells(deck.window_row)


## 某一行的“已建船体”列。
## - 甲板舷窗行：看该层实际的甲板列（舱内隔墙算甲板的一部分）；
## - 层间过渡行：看它上下两层甲板列的并集（挑高开口的外缘由上层甲板决定）。
func _row_hull_columns(row: int) -> Array[int]:
	var columns: Array[int] = []
	var deck: DeckInfo = get_deck_at_row(row)
	if deck != null:
		for x: int in range(_grid.width):
			if _is_deck_column(deck, x):
				columns.append(x)
		return columns
	if _slab_rows.has(row):
		for other: DeckInfo in _decks:
			if other.slab_row != row and other.floor_row + 1 != row:
				continue
			for x: int in range(_grid.width):
				if _is_deck_column(other, x) and not columns.has(x):
					columns.append(x)
		columns.sort()
	return columns


## 某一行的外缘舷窗格：只取该行船体最左外侧（row_min_x - 1）与最右外侧（row_max_x + 1）。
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
		if current_type == GridModel.CellType.FLOOR or current_type == GridModel.CellType.PARTITION:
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
## 甲板缩到只剩 1 列时，它的左右外侧必须恢复成外缘舷窗，绝不能留下紫色隔墙。
func _demote_invalid_partitions(deck: DeckInfo) -> void:
	for x: int in range(_grid.width):
		var top: Vector2i = Vector2i(x, deck.window_row)
		var bottom: Vector2i = Vector2i(x, deck.floor_row)
		if _grid.get_cell_type(top) != GridModel.CellType.PARTITION \
				and _grid.get_cell_type(bottom) != GridModel.CellType.PARTITION:
			continue
		if _is_bridge_column(deck, x):
			continue
		var keep: bool = _is_deck_column(deck, x)
		var replacement: int = GridModel.CellType.FLOOR if keep else GridModel.CellType.VOID
		_grid.set_cell_type(top, replacement as GridModel.CellType)
		_grid.set_cell_type(bottom, replacement as GridModel.CellType)


## 挑高外墙自动封口：只有当过渡行最外侧的过渡格被拆成挑高开口时，
## 才在它的外侧相邻格补一扇外缘舷窗；内侧凹陷处一律不长舷窗。
func _refresh_slab_windows() -> void:
	for row: int in _slab_rows:
		var desired: Array[Vector2i] = []
		var columns: Array[int] = _row_hull_columns(row)
		if not columns.is_empty():
			var left_column: int = columns[0]
			var right_column: int = columns[columns.size() - 1]
			if _grid.get_cell_type(Vector2i(left_column, row)) == GridModel.CellType.ATRIUM_OPEN:
				desired.append(Vector2i(left_column - 1, row))
			if _grid.get_cell_type(Vector2i(right_column, row)) == GridModel.CellType.ATRIUM_OPEN:
				desired.append(Vector2i(right_column + 1, row))
		_apply_window_cells(row, desired)


## 重算所有舷窗：每行只留该行船体最左 / 最右外侧各一扇，
## 其余（含上下层宽度不一致时内收阶梯处的残余）全部清掉。
func _refresh_windows() -> void:
	if _grid == null:
		return
	for deck: DeckInfo in _decks:
		_demote_invalid_partitions(deck)
	for deck: DeckInfo in _decks:
		_apply_window_cells(deck.window_row, _deck_window_cells(deck))
	_refresh_slab_windows()


# —— 动态船体上限（M2 Step 1.6）——

## 当前所有楼层的甲板列总数。
func get_total_deck_columns() -> int:
	var total: int = 0
	if _grid == null:
		return total
	for deck: DeckInfo in _decks:
		for x: int in range(_grid.width):
			if _is_deck_column(deck, x):
				total += 1
	return total


## 动态船体上限：clamp(base + int((总列数 - 4) / 2) × 每 2 列增量, base, cap)。
func compute_max_hull_hp() -> int:
	var columns: int = get_total_deck_columns()
	var steps: int = maxi(int(floor(float(columns - 4) / 2.0)), 0)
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


## 导出甲板算法规快照（DeckRegistry 段/已建列 + 永久贯通隔墙记录）。
func export_snapshot() -> Dictionary:
	return {
		"registry": _registry.serialize() if _registry != null else {},
		"removed_partitions": _removed_partitions.duplicate(true),
	}


## 从快照原子还原甲板登记与永久贯通隔墙记录。
func restore_snapshot(data: Dictionary) -> bool:
	if _registry != null and data.has("registry"):
		var reg_data: Variant = data.get("registry")
		if reg_data is Dictionary:
			if not _registry.deserialize(reg_data as Dictionary):
				return false
	if physics != null:
		# 旧存档的列坐标不变，右侧新列在稀疏网格中默认为 VOID。
		_grid.width = int(physics.config.canvas.max_width) + 2 * _reserved_edge_columns
		var limit := int(physics.config.canvas.max_height)
		_decks.resize(limit)
		_slab_rows.resize(limit - 1)
		if not get_built_columns(limit).is_empty():
			var legacy := DeckInfo.new()
			legacy.index = limit
			legacy.floor_row = _decks.back().floor_row - _row_period
			legacy.window_row = legacy.floor_row - 1
			legacy.slab_row = legacy.window_row - 1
			_slab_rows.append(_decks.back().slab_row)
			_decks.append(legacy)
	_removed_partitions.clear()
	var raw_removed: Variant = data.get("removed_partitions", {})
	if raw_removed is Dictionary:
		for key: Variant in (raw_removed as Dictionary).keys():
			_removed_partitions[key] = true
	return true