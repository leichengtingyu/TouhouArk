
class_name DeckLayout
extends RefCounted
## 两层船舱白盒结构：上下两层甲板 + 中间连通梯子 + 左右最外圈舷窗，其余虚空。
##
## 甲板做成 2 行厚，是为了让 2×2 大型方块有地方可放；
## 两层甲板之间留 1 排空隙，中间一列做梯子把上下连通。
## 只改格子类型，不放任何方块 —— 布局是网格的初始状态，不属于占格数据。
##
## 行走约定：
## - 可行走地面 = 每层甲板的下排（get_ground_rows()）；
## - 甲板上排是头顶净空，不作为地面。

const UPPER_DECK_ROW: int = 1
## 上层甲板厚度（行）。
const UPPER_DECK_ROWS: int = 2
## 下层甲板厚度（行）。
const LOWER_DECK_ROWS: int = 2


## 在网格上搭出两层船舱。返回是否搭建成功。
static func build(grid: GridModel) -> bool:
	if grid == null:
		push_error("DeckLayout: build 需要有效的 GridModel")
		return false

	var upper_row: int = get_upper_deck_row()
	var lower_row: int = get_lower_deck_row(grid)
	if lower_row <= upper_row + UPPER_DECK_ROWS:
		push_error("DeckLayout: 网格高度 %d 不足以搭建两层船舱" % grid.height)
		return false

	grid.fill(GridModel.CellType.VOID)

	for row: int in range(upper_row, upper_row + UPPER_DECK_ROWS):
		for x: int in range(1, grid.width - 1):
			grid.set_cell_type(Vector2i(x, row), GridModel.CellType.FLOOR)

	for row: int in range(lower_row, lower_row + LOWER_DECK_ROWS):
		for x: int in range(1, grid.width - 1):
			grid.set_cell_type(Vector2i(x, row), GridModel.CellType.FLOOR)

	for cell: Vector2i in get_window_cells(grid):
		grid.set_cell_type(cell, GridModel.CellType.WINDOW)

	var ladder_column: int = get_ladder_column(grid)
	for row: int in range(upper_row + UPPER_DECK_ROWS, lower_row):
		grid.set_cell_type(Vector2i(ladder_column, row), GridModel.CellType.LADDER)
	return true


## 上层甲板起始行。
static func get_upper_deck_row() -> int:
	return UPPER_DECK_ROW


## 下层甲板起始行（贴着网格底部往上排）。
static func get_lower_deck_row(grid: GridModel) -> int:
	return grid.height - LOWER_DECK_ROWS


## 可行走地面行（甲板下排），自上而下。
static func get_ground_rows(grid: GridModel) -> Array[int]:
	var rows: Array[int] = []
	rows.append(get_upper_deck_row() + UPPER_DECK_ROWS - 1)
	rows.append(get_lower_deck_row(grid) + LOWER_DECK_ROWS - 1)
	return rows


## 梯子所在列（横向居中）。
static func get_ladder_column(grid: GridModel) -> int:
	return floori(float(grid.width) / 2.0)


## 梯子所在行（两层甲板之间的空隙）。
static func get_ladder_row(grid: GridModel) -> int:
	return get_upper_deck_row() + UPPER_DECK_ROWS


## 左右最外圈的舷窗格。
static func get_window_cells(grid: GridModel) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var upper_row: int = get_upper_deck_row()
	var lower_row: int = get_lower_deck_row(grid)
	cells.append(Vector2i(0, upper_row))
	cells.append(Vector2i(grid.width - 1, upper_row))
	cells.append(Vector2i(0, lower_row))
	cells.append(Vector2i(grid.width - 1, lower_row))
	return cells
