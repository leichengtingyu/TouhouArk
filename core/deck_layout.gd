
class_name DeckLayout
extends RefCounted
## M1 静态布局和扩建船共用自底向上的 Row 与梯子覆盖层。
const UPPER_DECK_ROWS := GridModel.ROWS_PER_DECK
const LOWER_DECK_ROWS := GridModel.ROWS_PER_DECK


## 在网格上搭出两层船舱。返回是否搭建成功。
static func build(grid: GridModel) -> bool:
	if grid == null:
		push_error("DeckLayout: build 需要有效的 GridModel")
		return false

	var upper_row: int = get_upper_deck_row(grid)
	var lower_row: int = get_lower_deck_row(grid)
	if upper_row < -grid.top_extent:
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

	grid.ladders.clear()
	grid.ladders[Vector2i(get_ladder_column(grid), get_ladder_row(grid))] = true
	return true


static func get_upper_deck_row(grid: GridModel = null) -> int:
	if grid == null:
		grid = GridModel.from_config(ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH))
	return grid.cell_y(LOWER_DECK_ROWS + UPPER_DECK_ROWS - 1)


## 下层甲板起始行（贴着网格底部往上排）。
static func get_lower_deck_row(grid: GridModel) -> int:
	return grid.cell_y(LOWER_DECK_ROWS - 1)


## 可行走地面行（甲板下排），自上而下。
static func get_ground_rows(grid: GridModel) -> Array[int]:
	var rows: Array[int] = []
	rows.append(get_upper_deck_row(grid) + UPPER_DECK_ROWS - 1)
	rows.append(get_lower_deck_row(grid) + LOWER_DECK_ROWS - 1)
	return rows


## 梯子所在列（横向居中）。
static func get_ladder_column(grid: GridModel) -> int:
	return floori(float(grid.width) / 2.0)


## 梯子所在行（下层头格）。
static func get_ladder_row(grid: GridModel) -> int:
	return get_lower_deck_row(grid)


## 左右最外圈的舷窗格。
static func get_window_cells(grid: GridModel) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var upper_row: int = get_upper_deck_row(grid)
	var lower_row: int = get_lower_deck_row(grid)
	cells.append(Vector2i(0, upper_row))
	cells.append(Vector2i(grid.width - 1, upper_row))
	cells.append(Vector2i(0, lower_row))
	cells.append(Vector2i(grid.width - 1, lower_row))
	return cells
