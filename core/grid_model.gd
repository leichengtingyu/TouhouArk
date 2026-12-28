class_name GridModel
extends RefCounted
## 二维离散网格 —— 全项目唯一的空间真源。
##
## 坐标约定：原点在左上角，x 向右、y 向下（与 Godot 2D 一致），单位是“格”。
##
## 格子类型语义：
## - VOID   ：船体之外 / 未铺设，不可进入、不可占格。
## - FLOOR  ：地板，可站立、可占格。
## - LADDER ：梯子，可攀爬、可占格。
## - WINDOW ：舷窗边界，只允许出现在网格最外圈，不可进入、不可占格。
## M2 用从船底向上的逻辑 Row。Godot cell.y 保持向下，边以所在层的接缝格为键。

enum CellType {
	VOID = 0,
	FLOOR = 1,
	LADDER = 2,
	WINDOW = 3,
}

## 空占位标记。占格 id 从 1 开始递增，0 表示“这一格没有方块”。
const NO_OCCUPANT: int = 0

const MIN_DIMENSION: int = 1
const MAX_DIMENSION: int = 256
const MIN_CELL_SIZE: int = 1
const MAX_CELL_SIZE: int = 512
const MAX_TOP_EXTENT: int = 64

## check_placement() 的返回值。
const REASON_OK: StringName = &"ok"
const REASON_INVALID_SIZE: StringName = &"invalid_size"
const REASON_OUT_OF_BOUNDS: StringName = &"out_of_bounds"
const REASON_OCCUPIED: StringName = &"occupied"
const REASON_BLOCKED_CELL: StringName = &"blocked_cell"

## 同格正交槽位层（M2 起）。同一格可以同时存在不同槽位的实体。
## - floor_solid ：地面实体层，阻挡通行，同格互斥。
## - floor_mat   ：地面铺设层，不阻挡通行，可与 wall_mount 共存。
## - wall_mount  ：墙面背景挂件层，不阻挡通行也不与地面物体互斥。
const SLOT_FLOOR_SOLID: StringName = &"floor_solid"
const SLOT_FLOOR_MAT: StringName = &"floor_mat"
const SLOT_WALL_MOUNT: StringName = &"wall_mount"

## 槽位互斥表：同格哪些槽位不能共存。
const SLOT_CONFLICTS: Dictionary = {
	&"floor_solid": [&"floor_solid", &"floor_mat"],
	&"floor_mat": [&"floor_solid", &"floor_mat"],
	&"wall_mount": [&"wall_mount"],
}


## 一条占格记录：一个方块实例占住哪几格、挡不挡路、走多快。
class Occupant:
	extends RefCounted

	var id: int = 0
	var block_type: StringName = &""
	var origin: Vector2i = Vector2i.ZERO
	var size: Vector2i = Vector2i(1, 1)
	var cell_offsets: Array[Vector2i] = []
	var row_step := 1 # 旧卡逐行向下，贯通家具按实际甲板行距向上。
	var passable := true
	var blocking: bool:
		get: return not passable
		set(value): passable = not value
	var speed_multiplier: float = 1.0
	## 占格槽位层（M2 起支持同格正交槽位）。
	var slot_layer: StringName = &"floor_solid"
	## 原子词条（M2 起），如 "solid_body" / "flood_walkway" / "water_barrier"。
	var traits: Array[String] = []
	## 第 6B 棒：建造时实付废料（-1 = 旧档缺失哨兵；合法实付 0 必须保留）。
	var paid_scrap: int = -1

	## 是否带有某个词条。
	func has_trait(trait_name: String) -> bool:
		return traits.has(trait_name)

	func get_occupied_cells() -> Array[Vector2i]:
		return CellFootprint.cells(origin, size, row_step, cell_offsets)

	func get_space_cells() -> Array[Vector2i]:
		return CellFootprint.space_cells(origin, size, row_step, cell_offsets)


const ROWS_PER_DECK := 2
var base_y: int
# 层间 H 边键为上层脚格，V 边键为右侧脚格，层内 H 边与梯子键为本层头格。
var open_floors := {}
var bulkheads := {}
var ladders := {}
var platform_edges := {}
## 船体外延的和风悬造挑台（非室内水密格，不进入分舱 BFS）。
var hull_tier_system: HullTierSystem
var inset_window_check: Callable
var cantilever_cells := {}
## 第 6B 棒：梯子 / 平台 / 挑台各自实付废料记录（Cell -> int；缺失表示旧档，回退原价）。
var ladder_paid_scrap := {}
var platform_paid_scrap := {}
var cantilever_paid_scrap := {}
var permanent_run_exclusive_locks: Dictionary = {}
var block_rules: Dictionary = {}


func cell_y(row: int) -> int:
	return base_y - row


func logical_row(y: int) -> int:
	return base_y - y


func deck_index(y: int) -> int:
	return floori(float(logical_row(y)) / ROWS_PER_DECK)


func floor_cell(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x, cell_y(deck_index(cell.y) * ROWS_PER_DECK))


func has_cabin(foot: Vector2i) -> bool:
	return foot == floor_cell(foot) and get_cell_type(foot) == CellType.FLOOR \
		and get_cell_type(foot + Vector2i.UP) == CellType.FLOOR


func has_h_edge(foot: Vector2i) -> bool:
	return has_cabin(foot) and has_cabin(foot + Vector2i.DOWN * ROWS_PER_DECK)


func has_v_edge(seam: Vector2i) -> bool:
	return has_cabin(seam) and has_cabin(seam + Vector2i.LEFT)


func prune_edges() -> void:
	for foot: Vector2i in open_floors.keys():
		if not has_h_edge(foot):
			open_floors.erase(foot)
	for seam: Vector2i in bulkheads.keys():
		if not has_v_edge(seam):
			bulkheads.erase(seam)
	for head: Vector2i in ladders.keys():
		if not has_cabin(head + Vector2i.DOWN):
			ladders.erase(head)
			ladder_paid_scrap.erase(head)
	for head: Vector2i in platform_edges.keys():
		if head != floor_cell(head) + Vector2i.UP or not has_cabin(head + Vector2i.DOWN):
			platform_edges.erase(head)
			platform_paid_scrap.erase(head)


var width: int = 0
var height: int = 0
var cell_size: int = 0
## 画布上方额外允许的负行数（向上加盖用）。0 表示只有 y >= 0 的画布行。
var top_extent: int = 0

## 是否允许把 WINDOW 放在网格内部。
## M1 默认 false（舷窗只能开在最外圈）；M2 的甲板舷窗在画布内部，由外部显式开启。
var allow_interior_windows: bool = false

var _cell_types: Dictionary = {}
var _cell_occupants: Dictionary = {}
## 每格的槽位占用：Vector2i -> {slot_layer: occupant_id}
var _slot_occupants: Dictionary = {}
## 高架平台覆盖层：Vector2i -> true
var _occupants: Dictionary = {}
var _next_occupant_id: int = 1


## 建一张 width × height 的空网格（全部 VOID）。非法尺寸会被钳制并报错。
## 不传参数时保持 M1 默认（12×6、64 像素），确保 M1 回归行为不变。
func _init(p_width: int = 12, p_height: int = 6, p_cell_size: int = 64) -> void:
	base_y = p_height - 1
	width = clampi(p_width, MIN_DIMENSION, MAX_DIMENSION)
	height = clampi(p_height, MIN_DIMENSION, MAX_DIMENSION)
	cell_size = clampi(p_cell_size, MIN_CELL_SIZE, MAX_CELL_SIZE)
	if width != p_width or height != p_height:
		push_error("GridModel: 网格尺寸 %d×%d 超出允许范围，已钳制为 %d×%d" % [
			p_width, p_height, width, height
		])
	if cell_size != p_cell_size:
		push_error("GridModel: 格子像素 %d 超出允许范围，已钳制为 %d" % [p_cell_size, cell_size])


## 按 m1_config.json 的 "grid" 段建网格。
## 可选的 grid.top_extent（M2 起）声明画布上方允许的负行数。
static func from_config(config: Dictionary) -> GridModel:
	var grid: Dictionary = ConfigLoader.get_dict(config, "grid")
	var config_width: int = ConfigLoader.get_int(grid, "width", 0)
	var config_height: int = ConfigLoader.get_int(grid, "height", 0)
	var config_cell_size: int = ConfigLoader.get_int(grid, "cell_size", 0)
	var model: GridModel = GridModel.new(config_width, config_height, config_cell_size)
	# top_extent 是 M2 的可选字段：M1 配置里没有它，不能用 get_int（会报缺字段）。
	if grid.has("top_extent"):
		model.top_extent = clampi(int(grid["top_extent"]), 0, MAX_TOP_EXTENT)
	return model


## 调整上方负行数。缩小后落在范围外的数据会被丢弃。
func set_top_extent(value: int) -> void:
	top_extent = clampi(value, 0, MAX_TOP_EXTENT)
	for key: Variant in _cell_types.keys():
		if not is_in_bounds(key as Vector2i):
			_cell_types.erase(key)
	for key: Variant in platform_edges.keys():
		if not is_in_bounds(key as Vector2i):
			platform_edges.erase(key)


## —— 范围查询 ——

## 坐标是否落在网格内（含上方负行）。
func is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < width and pos.y >= -top_extent and pos.y < height


## 是否位于网格最外圈（舷窗只能开在这里）。
func is_boundary(pos: Vector2i) -> bool:
	if not is_in_bounds(pos):
		return false
	return pos.x == 0 or pos.y == -top_extent or pos.x == width - 1 or pos.y == height - 1


## 画布范围（单位：格），不含上方负行。
func get_bounds() -> Rect2i:
	return Rect2i(0, 0, width, height)


## 含上方负行的完整范围（单位：格）。
func get_full_bounds() -> Rect2i:
	return Rect2i(0, -top_extent, width, height + top_extent)


## 画布的像素尺寸（M1 语义，不含上方负行）。
func get_pixel_size() -> Vector2i:
	return Vector2i(width * cell_size, height * cell_size)


## —— 格子类型 ——

## 读格子类型；越界按 VOID 处理。
func get_cell_type(pos: Vector2i) -> CellType:
	if not is_in_bounds(pos):
		return CellType.VOID
	return int(_cell_types.get(pos, CellType.VOID)) as CellType


## 改格子类型。越界、或把舷窗放到非最外圈时返回 false。
func set_cell_type(pos: Vector2i, type: CellType) -> bool:
	if not is_in_bounds(pos):
		push_warning("GridModel: set_cell_type 越界 %s" % [pos])
		return false
	if type == CellType.WINDOW and not allow_interior_windows and not is_boundary(pos):
		push_warning("GridModel: 舷窗只能开在网格最外圈，拒绝 %s" % [pos])
		return false
	if type == CellType.VOID:
		_cell_types.erase(pos)
	else:
		_cell_types[pos] = type
	return true


## 把整张网格刷成同一种格子类型（舷窗除外，它必须逐格放置）。
func fill(type: CellType) -> void:
	if type == CellType.WINDOW:
		push_error("GridModel: fill() 不接受 WINDOW，舷窗请用 set_cell_type() 逐格放置")
		return
	platform_edges.clear()
	platform_paid_scrap.clear()
	cantilever_cells.clear()
	cantilever_paid_scrap.clear()
	ladders.clear()
	ladder_paid_scrap.clear()
	open_floors.clear()
	bulkheads.clear()
	if type == CellType.VOID:
		_cell_types.clear()
		return
	for y: int in range(-top_extent, height):
		for x: int in range(width):
			_cell_types[Vector2i(x, y)] = type


func is_ladder(pos: Vector2i) -> bool:
	return ladders.has(pos) or get_cell_type(pos) == CellType.LADDER


func is_air_cell(pos: Vector2i) -> bool:
	return get_cell_type(pos) == CellType.VOID


func count_cells_of_type(type: CellType) -> int:
	var total: int = 0
	for value: Variant in _cell_types.values():
		if int(value) == type:
			total += 1
	return total


## —— 层内水平边。键为承托物品的上半格。——

## 这一格上是否盖着高架平台。
func is_platform(pos: Vector2i) -> bool:
	return platform_edges.has(pos)


## 盖上 / 撤掉高架平台。越界返回 false。
func set_platform(pos: Vector2i, enabled: bool) -> bool:
	if not is_in_bounds(pos):
		push_warning("GridModel: set_platform 越界 %s" % [pos])
		return false
	if enabled:
		platform_edges[pos] = true
	else:
		platform_edges.erase(pos)
		platform_paid_scrap.erase(pos)
	return true


## 平台实付废料记录（-1 表示旧档缺失，拆除时回退原价）。
func set_platform_paid_scrap(pos: Vector2i, paid: int) -> void:
	if paid < 0:
		platform_paid_scrap.erase(pos)
	else:
		platform_paid_scrap[pos] = paid


func get_platform_paid_scrap(pos: Vector2i) -> int:
	return int(platform_paid_scrap.get(pos, -1))


## 当前所有高架平台格（按 y、x 排序，保证序列化往返稳定）。
func get_platform_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for key: Variant in platform_edges.keys():
		cells.append(key as Vector2i)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	return cells


## —— 和风悬造挑台（外部可站立/可放轻型设施，完全排除在室内分舱外）——

func is_cantilever(pos: Vector2i) -> bool:
	return cantilever_cells.has(pos)


func set_cantilever(pos: Vector2i, enabled: bool) -> bool:
	if not is_in_bounds(pos):
		return false
	if enabled:
		cantilever_cells[pos] = true
	else:
		cantilever_cells.erase(pos)
		cantilever_paid_scrap.erase(pos)
	return true


## 挑台实付废料记录（-1 表示旧档缺失，拆除时回退原价）。
func set_cantilever_paid_scrap(pos: Vector2i, paid: int) -> void:
	if paid < 0:
		cantilever_paid_scrap.erase(pos)
	else:
		cantilever_paid_scrap[pos] = paid


func get_cantilever_paid_scrap(pos: Vector2i) -> int:
	return int(cantilever_paid_scrap.get(pos, -1))


## 梯子实付废料记录（按头格键登记；-1 表示旧档缺失，拆除时回退原价）。
func set_ladder_paid_scrap(head: Vector2i, paid: int) -> void:
	if paid < 0:
		ladder_paid_scrap.erase(head)
	else:
		ladder_paid_scrap[head] = paid


func get_ladder_paid_scrap(head: Vector2i) -> int:
	return int(ladder_paid_scrap.get(head, -1))


func get_cantilever_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for key: Variant in cantilever_cells.keys():
		cells.append(key as Vector2i)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	return cells


## —— 占格校验与增删 ——

## 这一格能不能放方块：只有地板与梯子可以。
func _is_placeable_type(type: int) -> bool:
	return type == CellType.FLOOR or type == CellType.LADDER


func is_tier_unlocked(card: BlockDefinition) -> bool:
	return hull_tier_system == null or card == null or hull_tier_system.unlocked_tier_index >= card.required_hull_tier


func is_inset_window(cell: Vector2i) -> bool:
	return inset_window_check.is_valid() and bool(inset_window_check.call(cell))


## 校验一块 size 大小的占位能否放在 origin，返回 REASON_* 常量。
func check_placement(origin: Vector2i, size: Vector2i, slot_layer: StringName = SLOT_FLOOR_SOLID,
		row_step := 1, ignore_id := NO_OCCUPANT, ignore_cell_type := false, cell_offsets: Array[Vector2i] = []) -> StringName:
	if size.x < 1 or size.y < 1 or row_step == 0:
		return REASON_INVALID_SIZE
	if not cell_offsets.is_empty():
		if row_step != 1 or CellFootprint.parse(cell_offsets, size).is_empty():
			return REASON_INVALID_SIZE
		for pos: Vector2i in CellFootprint.cells(origin, size, row_step, cell_offsets):
			if not is_in_bounds(pos):
				return REASON_OUT_OF_BOUNDS
			if is_inset_window(pos):
				return &"porthole"
			if _has_conflicting_slot(pos, slot_layer, false, ignore_id):
				return REASON_OCCUPIED
			if not ignore_cell_type and not _is_placeable_type(get_cell_type(pos)):
				return REASON_BLOCKED_CELL
		return REASON_OK
	# 先整体判越界，避免异常大的 size 把循环拖成长跑。
	if origin.x < 0 or origin.y < -top_extent:
		return REASON_OUT_OF_BOUNDS
	var last_row := origin.y + (size.y - 1) * row_step
	if origin.x + size.x > width or origin.y >= height or last_row < -top_extent or last_row >= height:
		return REASON_OUT_OF_BOUNDS

	for dy: int in range(size.y):
		for dx: int in range(size.x):
			var pos: Vector2i = origin + Vector2i(dx, dy * row_step)
			if is_inset_window(pos):
				return &"porthole"
			if _has_conflicting_slot(pos, slot_layer, size.x > 1 and row_step < 0, ignore_id):
				return REASON_OCCUPIED
			if not ignore_cell_type and not _is_placeable_type(get_cell_type(pos)):
				return REASON_BLOCKED_CELL
	return REASON_OK


func can_place(origin: Vector2i, size: Vector2i, slot_layer: StringName = SLOT_FLOOR_SOLID, cell_offsets: Array[Vector2i] = []) -> bool:
	return check_placement(origin, size, slot_layer, 1, NO_OCCUPANT, false, cell_offsets) == REASON_OK


## 这一格上是否已经有与 slot_layer 互斥的占位。
func _has_conflicting_slot(pos: Vector2i, slot_layer: StringName, exclusive: bool, ignore_id: int) -> bool:
	if not is_in_bounds(pos):
		return true
	var conflicts: Array = SLOT_CONFLICTS.get(slot_layer, [slot_layer])
	var slots: Dictionary = _slot_occupants.get(pos, {})
	for key: Variant in slots:
		var id := int(slots[key])
		if id == ignore_id:
			continue
		if exclusive or conflicts.has(StringName(key)):
			return true
		var occupant := get_occupant(id)
		if occupant != null and occupant.size.x > 1 and occupant.row_step < 0:
			return true
	return false


## 占格。成功返回占格 id（> 0），失败返回 NO_OCCUPANT。
func place_occupant(
	origin: Vector2i,
	size: Vector2i,
	blocking: bool,
	speed_multiplier: float,
	block_type: StringName = &"",
	slot_layer: StringName = SLOT_FLOOR_SOLID,
	traits: Array[String] = [],
	row_step := 1,
	ignore_cell_type := false,
	cell_offsets: Array[Vector2i] = []
) -> int:
	var card: BlockDefinition = block_rules.get(block_type)
	if not is_tier_unlocked(card):
		return NO_OCCUPANT
	var mask := card.cell_offsets if card != null and cell_offsets.is_empty() else cell_offsets
	if check_placement(origin, size, slot_layer, row_step, NO_OCCUPANT, ignore_cell_type, mask) != REASON_OK:
		return NO_OCCUPANT

	var occupant: Occupant = Occupant.new()
	occupant.id = _next_occupant_id
	_next_occupant_id += 1
	occupant.block_type = block_type
	occupant.origin = origin
	occupant.size = size
	if not mask.is_empty():
		occupant.cell_offsets = CellFootprint.parse(mask, size)
	occupant.row_step = row_step
	occupant.blocking = blocking
	occupant.speed_multiplier = maxf(speed_multiplier, 0.0)
	occupant.slot_layer = slot_layer
	occupant.traits = traits.duplicate()
	_occupants[occupant.id] = occupant
	_index_occupant(occupant)
	return occupant.id


## 改变占格并保留实例 ID。新外框非法时保留原占格。
func relayout_occupant(occupant: Occupant, origin: Vector2i, row_step: int, ignore_cell_type := false) -> bool:
	if occupant == null or get_occupant(occupant.id) != occupant:
		return false
	if check_placement(origin, occupant.size, occupant.slot_layer, row_step, occupant.id, ignore_cell_type, occupant.cell_offsets) != REASON_OK:
		return false
	_unindex_occupant(occupant)
	occupant.origin = origin
	occupant.row_step = row_step
	_index_occupant(occupant)
	return true


## 移除一条占格记录并释放它占的所有格子。id 不存在返回 false。
func remove_occupant(occupant_id: int) -> bool:
	if not _occupants.has(occupant_id):
		return false

	var occupant: Occupant = _occupants[occupant_id]
	_unindex_occupant(occupant)
	_occupants.erase(occupant_id)
	return true


func _unindex_occupant(occupant: Occupant) -> void:
	for pos: Vector2i in occupant.get_occupied_cells():
		if not is_in_bounds(pos):
			continue
		var slots: Dictionary = _slot_occupants.get(pos, {})
		if int(slots.get(occupant.slot_layer, NO_OCCUPANT)) == occupant.id:
			slots.erase(occupant.slot_layer)
		# 重建这一格的主占位（任意槽位的第一个）。
		var primary: int = NO_OCCUPANT
		for key: Variant in slots:
			primary = int(slots[key])
			break
		if primary == NO_OCCUPANT:
			_cell_occupants.erase(pos)
		else:
			_cell_occupants[pos] = primary
		if slots.is_empty():
			_slot_occupants.erase(pos)
		else:
			_slot_occupants[pos] = slots


## 这一格上的占格 id；越界或空格返回 NO_OCCUPANT。
func get_occupant_id_at(pos: Vector2i) -> int:
	if not is_in_bounds(pos):
		return NO_OCCUPANT
	return int(_cell_occupants.get(pos, NO_OCCUPANT))


## 按 id 取占格记录；不存在返回 null。
func get_occupant(occupant_id: int) -> Occupant:
	if not _occupants.has(occupant_id):
		return null
	return _occupants[occupant_id] as Occupant


func is_occupied(pos: Vector2i) -> bool:
	return get_occupant_id_at(pos) != NO_OCCUPANT


## 这一格上所有槽位的占格记录。
func get_occupants_at(pos: Vector2i) -> Array[Occupant]:
	var result: Array[Occupant] = []
	if not is_in_bounds(pos):
		return result
	var slots: Dictionary = _slot_occupants.get(pos, {})
	for key: Variant in slots:
		var occupant: Occupant = get_occupant(int(slots[key]))
		if occupant != null:
			result.append(occupant)
	return result


## 这一格上的占格记录（任意槽位取第一个）。
func get_occupant_at(pos: Vector2i) -> Occupant:
	var occupants: Array[Occupant] = get_occupants_at(pos)
	if occupants.is_empty():
		return null
	return occupants[0]


## 这一格上是否有带指定词条的占位。
func has_trait_at(cell: Vector2i, trait_name: String) -> bool:
	for occupant: Occupant in get_occupants_at(cell):
		if occupant.has_trait(trait_name):
			return true
	return false


## 这一格指定槽位上的占格 id；没有返回 NO_OCCUPANT。
func get_occupant_id_in_slot(pos: Vector2i, slot_layer: StringName) -> int:
	if not is_in_bounds(pos):
		return NO_OCCUPANT
	var slots: Dictionary = _slot_occupants.get(pos, {})
	return int(slots.get(slot_layer, NO_OCCUPANT))


## —— 阻挡与通行速度 ——

## 格型和家具的通行检查。楼板支撑由 CrewNavigator 判定，水密隔墙允许通行。
## ignore_occupant_id（第 19 棒）：搬移落点校验时可忽略正在搬移的自身实例（默认 NO_OCCUPANT 不忽略）。
func is_blocked(pos: Vector2i, ignore_occupant_id: int = NO_OCCUPANT) -> bool:
	if not is_in_bounds(pos):
		return true
	if not _is_placeable_type(get_cell_type(pos)):
		return true
	return has_blocking_occupant(pos, ignore_occupant_id)


## 这一格上是否有阻挡型方块（不看格子类型）。ignore_occupant_id 非 NO_OCCUPANT 时跳过该实例。
func has_blocking_occupant(pos: Vector2i, ignore_occupant_id: int = NO_OCCUPANT) -> bool:
	for occupant: Occupant in get_occupants_at(pos):
		if ignore_occupant_id != NO_OCCUPANT and occupant.id == ignore_occupant_id:
			continue
		if not occupant.passable:
			return true
	return false


## 通行速度倍率：可通行为 1.0（减速方块给各自倍率），不可通行为 0.0。
func get_speed_multiplier(pos: Vector2i) -> float:
	if is_blocked(pos):
		return 0.0
	var multiplier: float = 1.0
	for occupant: Occupant in get_occupants_at(pos):
		multiplier = minf(multiplier, occupant.speed_multiplier)
	return multiplier


func blocks_water_at(pos: Vector2i) -> bool:
	for occupant in get_occupants_at(pos):
		var card: BlockDefinition = block_rules.get(occupant.block_type)
		if card != null and card.blocks_water:
			return true
	return false


func occludes_porthole_at(pos: Vector2i) -> bool:
	for occupant in get_occupants_at(pos):
		var card: BlockDefinition = block_rules.get(occupant.block_type)
		if card != null and card.occludes_porthole:
			return true
	return false


func is_exclusive_locked(card: BlockDefinition) -> bool:
	if card == null or card.exclusive_group.is_empty():
		return false
	var locked_id: String = str(permanent_run_exclusive_locks.get(card.exclusive_group, str(card.id)))
	if locked_id == str(card.id):
		return false
	var locked_card: Variant = block_rules.get(StringName(locked_id))
	if locked_card is BlockDefinition and (locked_card as BlockDefinition).hide_from_build_bar:
		return false
	return true


## —— 坐标换算（给视觉层用）——

## 格子对应的像素矩形（左上角为原点）。
func cell_to_world_rect(pos: Vector2i) -> Rect2:
	return Rect2(
		Vector2(float(pos.x * cell_size), float(pos.y * cell_size)),
		Vector2(float(cell_size), float(cell_size))
	)


## 格子中心的像素坐标。
func cell_to_world_center(pos: Vector2i) -> Vector2:
	return cell_to_world_rect(pos).get_center()


## 像素坐标落在哪一格。结果可能越界，调用方用 is_in_bounds() 判定。
func world_to_cell(world: Vector2) -> Vector2i:
	return Vector2i(
		floori(world.x / float(cell_size)),
		floori(world.y / float(cell_size))
	)


## —— 纯数据序列化（为长局巨舰存档预留，视图层零状态）——

## 把整张网格（尺寸 + 格子类型 + 平台覆盖 + 占格记录）导出成纯数据。
## cell_types 是按 y 从 -top_extent 到 height-1 逐行展开的扁平数组。
func serialize() -> Dictionary:
	var types: Array[int] = []
	for y: int in range(-top_extent, height):
		for x: int in range(width):
			types.append(get_cell_type(Vector2i(x, y)))

	var platform_list: Array = []
	for cell: Vector2i in get_platform_cells():
		platform_list.append([cell.x, cell.y])
	var cantilever_list: Array = []
	for cell: Vector2i in get_cantilever_cells():
		cantilever_list.append([cell.x, cell.y])

	var occupant_list: Array[Dictionary] = []
	for key: Variant in _occupants:
		var occupant: Occupant = _occupants[key] as Occupant
		occupant_list.append({
			"id": occupant.id,
			"block_type": str(occupant.block_type),
			"origin": [occupant.origin.x, occupant.origin.y],
			"size": [occupant.size.x, occupant.size.y],
			"row_step": occupant.row_step,
			"passable": occupant.passable,
			"speed_multiplier": occupant.speed_multiplier,
			"slot_layer": str(occupant.slot_layer),
			"traits": occupant.traits.duplicate(),
			"paid_scrap": occupant.paid_scrap,
		})
		if not occupant.cell_offsets.is_empty():
			occupant_list.back()["cell_offsets"] = occupant.cell_offsets.map(func(p: Vector2i) -> Array: return [p.x, p.y])

	return {
		"width": width,
		"height": height,
		"cell_size": cell_size,
		"top_extent": top_extent,
		"allow_interior_windows": allow_interior_windows,
		"cell_types": types,
		"base_y": base_y,
		"edges": [open_floors, bulkheads, ladders].map(func(edges: Dictionary) -> Array:
			return edges.keys().map(func(p: Vector2i) -> Array: return [p.x, p.y])),
		"platform_edges": platform_list,
		"cantilever_cells": cantilever_list,
		"structure_paid": {
			"ladders": _serialize_paid_map(ladder_paid_scrap),
			"platforms": _serialize_paid_map(platform_paid_scrap),
			"cantilevers": _serialize_paid_map(cantilever_paid_scrap),
		},
		"occupants": occupant_list,
		"next_occupant_id": _next_occupant_id,
	}


## 结构实付记录稳定序列化：按 y、x 排序的 [x, y, paid] 三元组。
func _serialize_paid_map(source: Dictionary) -> Array:
	var keys: Array[Vector2i] = []
	for key: Variant in source.keys():
		keys.append(key as Vector2i)
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	var result: Array = []
	for key: Vector2i in keys:
		result.append([key.x, key.y, int(source[key])])
	return result


func _restore_paid_map(raw: Variant, target: Dictionary, valid_cells: Dictionary) -> void:
	target.clear()
	if not (raw is Array):
		return
	for entry_var: Variant in raw as Array:
		if not (entry_var is Array) or (entry_var as Array).size() < 3:
			continue
		var entry: Array = entry_var as Array
		var cell: Vector2i = Vector2i(int(entry[0]), int(entry[1]))
		if not valid_cells.has(cell):
			continue
		var paid: int = int(entry[2])
		if paid >= 0:
			target[cell] = paid


## 从 serialize() 的数据还原整张网格。数据非法时返回 false 且不改动当前状态。
func deserialize(data: Dictionary) -> bool:
	var new_width: int = int(data.get("width", 0))
	var new_height: int = int(data.get("height", 0))
	var new_cell_size: int = int(data.get("cell_size", 0))
	var new_top_extent: int = clampi(int(data.get("top_extent", 0)), 0, MAX_TOP_EXTENT)
	if new_width < MIN_DIMENSION or new_width > MAX_DIMENSION:
		push_error("GridModel: deserialize 宽度 %d 非法" % new_width)
		return false
	if new_height < MIN_DIMENSION or new_height > MAX_DIMENSION:
		push_error("GridModel: deserialize 高度 %d 非法" % new_height)
		return false
	if new_cell_size < MIN_CELL_SIZE or new_cell_size > MAX_CELL_SIZE:
		push_error("GridModel: deserialize 格子像素 %d 非法" % new_cell_size)
		return false

	var raw_types: Variant = data.get("cell_types", null)
	var expected: int = new_width * (new_height + new_top_extent)
	if typeof(raw_types) != TYPE_ARRAY or (raw_types as Array).size() != expected:
		push_error("GridModel: deserialize 的 cell_types 长度与尺寸不符")
		return false
	for entry: Variant in data.get("occupants", []) if data.get("occupants", []) is Array else []:
		if entry is Dictionary and entry.has("cell_offsets"):
			var saved_size: Variant = entry.get("size")
			if not saved_size is Array or saved_size.size() != 2 or entry.get("row_step", 1) != 1:
				return false
			if not (saved_size[0] is int or saved_size[0] is float) or not (saved_size[1] is int or saved_size[1] is float):
				return false
			if not is_finite(float(saved_size[0])) or not is_finite(float(saved_size[1])) or saved_size[0] != floor(saved_size[0]) or saved_size[1] != floor(saved_size[1]) or saved_size[0] < 1 or saved_size[1] < 1 or saved_size[0] > MAX_DIMENSION or saved_size[1] > MAX_DIMENSION:
				return false
			if CellFootprint.parse(entry.cell_offsets, Vector2i(saved_size[0], saved_size[1])).is_empty():
				return false

	width = new_width
	height = new_height
	cell_size = new_cell_size
	top_extent = new_top_extent
	allow_interior_windows = bool(data.get("allow_interior_windows", false))

	_cell_types.clear()
	_cell_occupants.clear()
	_slot_occupants.clear()
	platform_edges.clear()
	platform_paid_scrap.clear()
	cantilever_cells.clear()
	cantilever_paid_scrap.clear()
	ladders.clear()
	ladder_paid_scrap.clear()
	open_floors.clear()
	bulkheads.clear()
	_occupants.clear()

	var type_list: Array = raw_types as Array
	var index: int = 0
	for y: int in range(-top_extent, height):
		for x: int in range(width):
			var value: int = int(type_list[index])
			index += 1
			if value in [CellType.FLOOR, CellType.LADDER, CellType.WINDOW]:
				_cell_types[Vector2i(x, y)] = value

	base_y = int(data.get("base_y", height - 1))
	var edge_sets := [open_floors, bulkheads, ladders]
	var raw_edges: Variant = data.get("edges", [])
	if raw_edges is Array:
		for i in mini(3, raw_edges.size()):
			if raw_edges[i] is Array:
				for pair: Variant in raw_edges[i]:
					if pair is Array and pair.size() == 2 and typeof(pair[0]) in [TYPE_FLOAT, TYPE_INT] and typeof(pair[1]) in [TYPE_FLOAT, TYPE_INT]:
						edge_sets[i][Vector2i(int(pair[0]), int(pair[1]))] = true
	prune_edges()
	var raw_platforms: Variant = data.get("platform_edges", data.get("platforms", []))
	if typeof(raw_platforms) == TYPE_ARRAY:
		for value: Variant in raw_platforms as Array:
			if typeof(value) == TYPE_ARRAY and (value as Array).size() >= 2:
				var pair: Array = value as Array
				var platform_cell: Vector2i = Vector2i(int(pair[0]), int(pair[1]))
				if is_in_bounds(platform_cell):
					platform_edges[platform_cell] = true
	var raw_cantilevers: Variant = data.get("cantilever_cells", [])
	if typeof(raw_cantilevers) == TYPE_ARRAY:
		for value: Variant in raw_cantilevers as Array:
			if typeof(value) == TYPE_ARRAY and (value as Array).size() >= 2:
				var pair: Array = value as Array
				var cantilever_cell: Vector2i = Vector2i(int(pair[0]), int(pair[1]))
				if is_in_bounds(cantilever_cell):
					cantilever_cells[cantilever_cell] = true

	# 第 6B 棒：结构实付可选字段（旧档缺失 → 全空，拆除回退原价）。
	ladder_paid_scrap.clear()
	platform_paid_scrap.clear()
	cantilever_paid_scrap.clear()
	var raw_paid: Variant = data.get("structure_paid", null)
	if raw_paid is Dictionary:
		var paid_map: Dictionary = raw_paid as Dictionary
		_restore_paid_map(paid_map.get("ladders", null), ladder_paid_scrap, ladders)
		_restore_paid_map(paid_map.get("platforms", null), platform_paid_scrap, platform_edges)
		_restore_paid_map(paid_map.get("cantilevers", null), cantilever_paid_scrap, cantilever_cells)

	var raw_occupants: Variant = data.get("occupants", [])
	if typeof(raw_occupants) == TYPE_ARRAY:
		var occupant_list: Array = raw_occupants as Array
		for entry: Variant in occupant_list:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			_restore_occupant(entry as Dictionary)

	_next_occupant_id = maxi(int(data.get("next_occupant_id", 1)), 1)
	return true


## 还原一条占格记录并重建它的槽位索引。
func _restore_occupant(entry: Dictionary) -> void:
	var occupant: Occupant = Occupant.new()
	occupant.id = int(entry.get("id", 0))
	if occupant.id <= 0:
		return
	occupant.block_type = StringName(str(entry.get("block_type", "")))
	var raw_origin: Variant = entry.get("origin", [0, 0])
	var raw_size: Variant = entry.get("size", [1, 1])
	if typeof(raw_origin) == TYPE_ARRAY and (raw_origin as Array).size() >= 2:
		occupant.origin = Vector2i(int((raw_origin as Array)[0]), int((raw_origin as Array)[1]))
	if typeof(raw_size) == TYPE_ARRAY and (raw_size as Array).size() >= 2:
		occupant.size = Vector2i(int((raw_size as Array)[0]), int((raw_size as Array)[1]))
	occupant.row_step = int(entry.get("row_step", 1))
	if entry.has("cell_offsets"):
		occupant.cell_offsets = CellFootprint.parse(entry.cell_offsets, occupant.size)
	var card: BlockDefinition = block_rules.get(occupant.block_type)
	occupant.passable = bool(entry.get("passable", card.passable if card != null else not bool(entry.get("blocking", false))))
	occupant.speed_multiplier = card.speed_multiplier if card != null and not entry.has("passable") else maxf(float(entry.get("speed_multiplier", 1.0)), 0.0)
	occupant.slot_layer = StringName(str(entry.get("slot_layer", str(SLOT_FLOOR_SOLID))))
	var restored_traits: Array[String] = []
	var raw_traits: Variant = entry.get("traits", [])
	if typeof(raw_traits) == TYPE_ARRAY:
		for value: Variant in raw_traits as Array:
			restored_traits.append(str(value))
	occupant.traits = restored_traits
	# 第 6B 棒：旧档缺失哨兵 -1；合法实付 0 保留。
	var raw_paid_scrap: Variant = entry.get("paid_scrap", -1)
	var parsed_paid: int = int(raw_paid_scrap) if (raw_paid_scrap is int or raw_paid_scrap is float) else -1
	occupant.paid_scrap = parsed_paid if parsed_paid >= 0 else -1
	_occupants[occupant.id] = occupant
	_index_occupant(occupant)


func _index_occupant(occupant: Occupant) -> void:
	for pos: Vector2i in occupant.get_occupied_cells():
		if not is_in_bounds(pos):
			continue
		var slots: Dictionary = _slot_occupants.get(pos, {})
		slots[occupant.slot_layer] = occupant.id
		_slot_occupants[pos] = slots
		if not _cell_occupants.has(pos):
			_cell_occupants[pos] = occupant.id


## 返回当前所有占格实例的只读列表（供撤销还原后同步视觉实例）。
func get_all_occupants() -> Array[Occupant]:
	var result: Array[Occupant] = []
	for key: Variant in _occupants.keys():
		var occupant: Occupant = _occupants[key] as Occupant
		if occupant != null:
			result.append(occupant)
	return result


## 导出完整网格快照（格型、平台与全部占格元数据）。
func export_snapshot() -> Dictionary:
	return serialize()


## 从快照原子还原网格状态。
func restore_snapshot(data: Dictionary) -> bool:
	return deserialize(data)
