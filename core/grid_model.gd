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
##
## 设计约束：
## - 只存“格子类型 + 占格记录”，不持有任何节点，也不发信号；
##   视觉层只读这里的数据，换贴图不影响判定逻辑。
## - 越界保护：查询越界一律按“不可通行”处理，修改越界一律返回 false。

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

## check_placement() 的返回值。
const REASON_OK: StringName = &"ok"
const REASON_INVALID_SIZE: StringName = &"invalid_size"
const REASON_OUT_OF_BOUNDS: StringName = &"out_of_bounds"
const REASON_OCCUPIED: StringName = &"occupied"
const REASON_BLOCKED_CELL: StringName = &"blocked_cell"


## 一条占格记录：一个方块实例占住哪几格、挡不挡路、走多快。
class Occupant:
	extends RefCounted

	var id: int = 0
	var block_type: StringName = &""
	var origin: Vector2i = Vector2i.ZERO
	var size: Vector2i = Vector2i(1, 1)
	var blocking: bool = false
	var speed_multiplier: float = 1.0


var width: int = 0
var height: int = 0
var cell_size: int = 0

var _cell_types: PackedInt32Array = PackedInt32Array()
var _cell_occupants: PackedInt32Array = PackedInt32Array()
var _occupants: Dictionary = {}
var _next_occupant_id: int = 1


## 建一张 width × height 的空网格（全部 VOID）。非法尺寸会被钳制并报错。
func _init(p_width: int, p_height: int, p_cell_size: int) -> void:
	width = clampi(p_width, MIN_DIMENSION, MAX_DIMENSION)
	height = clampi(p_height, MIN_DIMENSION, MAX_DIMENSION)
	cell_size = clampi(p_cell_size, MIN_CELL_SIZE, MAX_CELL_SIZE)
	if width != p_width or height != p_height:
		push_error("GridModel: 网格尺寸 %d×%d 超出允许范围，已钳制为 %d×%d" % [
			p_width, p_height, width, height
		])
	if cell_size != p_cell_size:
		push_error("GridModel: 格子像素 %d 超出允许范围，已钳制为 %d" % [p_cell_size, cell_size])

	_cell_types.resize(width * height)
	_cell_types.fill(CellType.VOID)
	_cell_occupants.resize(width * height)
	_cell_occupants.fill(NO_OCCUPANT)


## 按 m1_config.json 的 "grid" 段建网格。
static func from_config(config: Dictionary) -> GridModel:
	var grid: Dictionary = ConfigLoader.get_dict(config, "grid")
	var config_width: int = ConfigLoader.get_int(grid, "width", 0)
	var config_height: int = ConfigLoader.get_int(grid, "height", 0)
	var config_cell_size: int = ConfigLoader.get_int(grid, "cell_size", 0)
	return GridModel.new(config_width, config_height, config_cell_size)


## —— 范围查询 ——

## 坐标是否落在网格内。
func is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.y >= 0 and pos.x < width and pos.y < height


## 是否位于网格最外圈（舷窗只能开在这里）。
func is_boundary(pos: Vector2i) -> bool:
	if not is_in_bounds(pos):
		return false
	return pos.x == 0 or pos.y == 0 or pos.x == width - 1 or pos.y == height - 1


## 网格范围（单位：格）。
func get_bounds() -> Rect2i:
	return Rect2i(0, 0, width, height)


## 整张网格的像素尺寸。
func get_pixel_size() -> Vector2i:
	return Vector2i(width * cell_size, height * cell_size)


## —— 格子类型 ——

## 读格子类型；越界按 VOID 处理。
func get_cell_type(pos: Vector2i) -> CellType:
	if not is_in_bounds(pos):
		return CellType.VOID
	return _cell_types[_index(pos)] as CellType


## 改格子类型。越界、或把舷窗放到非最外圈时返回 false。
func set_cell_type(pos: Vector2i, type: CellType) -> bool:
	if not is_in_bounds(pos):
		push_warning("GridModel: set_cell_type 越界 %s" % [pos])
		return false
	if type == CellType.WINDOW and not is_boundary(pos):
		push_warning("GridModel: 舷窗只能开在网格最外圈，拒绝 %s" % [pos])
		return false
	_cell_types[_index(pos)] = type
	return true


## 把整张网格刷成同一种格子类型（舷窗除外，它必须逐格放置）。
func fill(type: CellType) -> void:
	if type == CellType.WINDOW:
		push_error("GridModel: fill() 不接受 WINDOW，舷窗请用 set_cell_type() 逐格放置")
		return
	_cell_types.fill(type)


func is_ladder(pos: Vector2i) -> bool:
	return get_cell_type(pos) == CellType.LADDER


## —— 占格校验与增删 ——

## 校验一块 size 大小的占位能否放在 origin，返回 REASON_* 常量。
func check_placement(origin: Vector2i, size: Vector2i) -> StringName:
	if size.x < 1 or size.y < 1:
		return REASON_INVALID_SIZE
	# 先整体判越界，避免异常大的 size 把循环拖成长跑。
	if origin.x < 0 or origin.y < 0:
		return REASON_OUT_OF_BOUNDS
	if origin.x + size.x > width or origin.y + size.y > height:
		return REASON_OUT_OF_BOUNDS

	for dy: int in range(size.y):
		for dx: int in range(size.x):
			var pos: Vector2i = origin + Vector2i(dx, dy)
			if _cell_occupants[_index(pos)] != NO_OCCUPANT:
				return REASON_OCCUPIED
			var cell_type: CellType = get_cell_type(pos)
			if cell_type == CellType.VOID or cell_type == CellType.WINDOW:
				return REASON_BLOCKED_CELL
	return REASON_OK


func can_place(origin: Vector2i, size: Vector2i) -> bool:
	return check_placement(origin, size) == REASON_OK


## 占格。成功返回占格 id（> 0），失败返回 NO_OCCUPANT。
func place_occupant(
	origin: Vector2i,
	size: Vector2i,
	blocking: bool,
	speed_multiplier: float,
	block_type: StringName = &""
) -> int:
	if check_placement(origin, size) != REASON_OK:
		return NO_OCCUPANT

	var occupant: Occupant = Occupant.new()
	occupant.id = _next_occupant_id
	_next_occupant_id += 1
	occupant.block_type = block_type
	occupant.origin = origin
	occupant.size = size
	occupant.blocking = blocking
	occupant.speed_multiplier = maxf(speed_multiplier, 0.0)
	_occupants[occupant.id] = occupant

	for dy: int in range(size.y):
		for dx: int in range(size.x):
			_cell_occupants[_index(origin + Vector2i(dx, dy))] = occupant.id
	return occupant.id


## 移除一条占格记录并释放它占的所有格子。id 不存在返回 false。
func remove_occupant(occupant_id: int) -> bool:
	if not _occupants.has(occupant_id):
		return false

	var occupant: Occupant = _occupants[occupant_id]
	for dy: int in range(occupant.size.y):
		for dx: int in range(occupant.size.x):
			var pos: Vector2i = occupant.origin + Vector2i(dx, dy)
			if is_in_bounds(pos) and _cell_occupants[_index(pos)] == occupant_id:
				_cell_occupants[_index(pos)] = NO_OCCUPANT
	_occupants.erase(occupant_id)
	return true


## 这一格上的占格 id；越界或空格返回 NO_OCCUPANT。
func get_occupant_id_at(pos: Vector2i) -> int:
	if not is_in_bounds(pos):
		return NO_OCCUPANT
	return _cell_occupants[_index(pos)]


## 按 id 取占格记录；不存在返回 null。
func get_occupant(occupant_id: int) -> Occupant:
	if not _occupants.has(occupant_id):
		return null
	return _occupants[occupant_id] as Occupant


func is_occupied(pos: Vector2i) -> bool:
	return get_occupant_id_at(pos) != NO_OCCUPANT


## —— 阻挡与通行速度 ——

## 这一格能不能进：越界、VOID、舷窗、被阻挡型方块占住，都算阻挡。
func is_blocked(pos: Vector2i) -> bool:
	if not is_in_bounds(pos):
		return true
	var cell_type: CellType = get_cell_type(pos)
	if cell_type == CellType.VOID or cell_type == CellType.WINDOW:
		return true
	var occupant: Occupant = get_occupant(get_occupant_id_at(pos))
	return occupant != null and occupant.blocking


## 通行速度倍率：可通行为 1.0（减速方块给各自倍率），不可通行为 0.0。
func get_speed_multiplier(pos: Vector2i) -> float:
	if is_blocked(pos):
		return 0.0
	var occupant: Occupant = get_occupant(get_occupant_id_at(pos))
	if occupant == null:
		return 1.0
	return occupant.speed_multiplier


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


## 一维下标。只在已确认 is_in_bounds() 之后调用。
func _index(pos: Vector2i) -> int:
	return pos.y * width + pos.x
