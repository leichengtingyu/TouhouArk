
class_name DeckRegistry
extends RefCounted
## 甲板段登记簿：记录每一段甲板（初始核心破板 / 横向扩建 / 上层加盖）的来源、成本与格子。
##
## 为什么需要它：GridModel 只知道“这一格是不是地板”，
## 但拆除时必须知道“这段甲板是怎么来的、值多少钱、能不能拆”，
## 核心破板还要额外禁止拆除 —— 这些属于建造元数据，不进空间真源。

## 一段甲板。
class Segment:
	extends RefCounted

	var id: int = 0
	## &"core_platform" / &"expand_deck_horizontal" / &"build_upper_deck"
	var kind: StringName = &""
	var cells: Array[Vector2i] = []
	## 建造时花掉的废料，用于拆除返还。
	var cost: int = 0
	## 所属甲板层序号（0 = 最底层）。
	var deck_index: int = -1
	## 所在列（横向扩建与上层加盖都是单列双格）。
	var column: int = -1
	## 初始核心破板：永久不可拆。
	var is_core: bool = false

var _segments: Array[Segment] = []
var _next_id: int = 1
## 每层甲板实际已建的列（按列独立记录）。
## 绝不假设 [min_x, max_x] 是连续区间：两座独立塔楼之间的空隙必须保持未建状态。
## min_x / max_x 只是派生外包络，仅供最外缘舷窗定位与船体血量计算使用。
var _built_columns: Dictionary = {}


## 登记一段甲板。
func add_segment(
	kind: StringName,
	cells: Array[Vector2i],
	cost: int,
	deck_index: int,
	column: int,
	is_core: bool = false
) -> Segment:
	var segment: Segment = Segment.new()
	segment.id = _next_id
	_next_id += 1
	segment.kind = kind
	segment.cells = cells
	segment.cost = cost
	segment.deck_index = deck_index
	segment.column = column
	segment.is_core = is_core
	_segments.append(segment)
	return segment


func get_segments() -> Array[Segment]:
	return _segments


## 找出覆盖某个格子的甲板段；没有返回 null。
func find_segment_at(cell: Vector2i) -> Segment:
	for segment: Segment in _segments:
		for occupied: Vector2i in segment.cells:
			if occupied == cell:
				return segment
	return null


## 移除一段甲板登记。
func remove_segment(segment: Segment) -> void:
	if segment == null:
		return
	_segments.erase(segment)


## 登记一层新建的甲板列。
func add_built_column(deck_index: int, column: int) -> void:
	var columns: Array[int] = get_built_columns(deck_index)
	if columns.has(column):
		return
	columns.append(column)
	columns.sort()
	_built_columns[deck_index] = columns


## 注销一层被拆掉的甲板列。
func remove_built_column(deck_index: int, column: int) -> void:
	var columns: Array[int] = get_built_columns(deck_index)
	columns.erase(column)
	_built_columns[deck_index] = columns


## 某一层实际已建的列（升序）。
func get_built_columns(deck_index: int) -> Array[int]:
	var raw: Variant = _built_columns.get(deck_index, null)
	var columns: Array[int] = []
	if raw is Array:
		for value: Variant in raw as Array:
			columns.append(int(value))
	return columns


## 某一层某一列是否真的建了甲板。
func has_column(deck_index: int, column: int) -> bool:
	return get_built_columns(deck_index).has(column)


## 某一层已建列的派生外包络（min_x, max_x）；没建过列时返回 (-1, -1)。
func get_built_column_bounds(deck_index: int) -> Vector2i:
	var columns: Array[int] = get_built_columns(deck_index)
	if columns.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(columns[0], columns[columns.size() - 1])


## 该格是否属于初始核心破板。
func is_core_cell(cell: Vector2i) -> bool:
	var segment: Segment = find_segment_at(cell)
	return segment != null and segment.is_core


## —— 纯数据序列化（为长局巨舰存档预留）——

## 导出全部甲板段登记。
func serialize() -> Dictionary:
	var segment_list: Array[Dictionary] = []
	for segment: Segment in _segments:
		var cells: Array = []
		for cell: Vector2i in segment.cells:
			cells.append([cell.x, cell.y])
		segment_list.append({
			"id": segment.id,
			"kind": str(segment.kind),
			"cells": cells,
			"cost": segment.cost,
			"deck_index": segment.deck_index,
			"column": segment.column,
			"is_core": segment.is_core,
		})
	var built: Dictionary = {}
	var deck_indices: Array[int] = []
	for key: Variant in _built_columns.keys():
		deck_indices.append(int(key))
	deck_indices.sort()
	for deck_index: int in deck_indices:
		built[str(deck_index)] = get_built_columns(deck_index)
	return {"next_id": _next_id, "segments": segment_list, "built_columns": built}


## 从 serialize() 的数据还原全部甲板段登记。返回是否还原成功。
func deserialize(data: Dictionary) -> bool:
	var raw_segments: Variant = data.get("segments", null)
	if typeof(raw_segments) != TYPE_ARRAY:
		push_error("DeckRegistry: deserialize 缺少 segments 数组")
		return false

	_segments.clear()
	var segment_list: Array = raw_segments as Array
	for entry: Variant in segment_list:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var source: Dictionary = entry as Dictionary
		var segment: Segment = Segment.new()
		segment.id = int(source.get("id", 0))
		segment.kind = StringName(str(source.get("kind", "")))
		segment.cost = int(source.get("cost", 0))
		segment.deck_index = int(source.get("deck_index", -1))
		segment.column = int(source.get("column", -1))
		segment.is_core = bool(source.get("is_core", false))
		var restored_cells: Array[Vector2i] = []
		var raw_cells: Variant = source.get("cells", [])
		if typeof(raw_cells) == TYPE_ARRAY:
			for value: Variant in raw_cells as Array:
				if typeof(value) == TYPE_ARRAY and (value as Array).size() >= 2:
					var pair: Array = value as Array
					restored_cells.append(Vector2i(int(pair[0]), int(pair[1])))
		segment.cells = restored_cells
		_segments.append(segment)

	var raw_built: Variant = data.get("built_columns", null)
	_built_columns.clear()
	if raw_built is Dictionary:
		var built_map: Dictionary = raw_built as Dictionary
		for key: Variant in built_map.keys():
			var deck_index: int = int(str(key))
			var list: Variant = built_map[key]
			if not (list is Array):
				continue
			for value: Variant in list as Array:
				add_built_column(deck_index, int(value))

	_next_id = maxi(int(data.get("next_id", _segments.size() + 1)), 1)
	return true
