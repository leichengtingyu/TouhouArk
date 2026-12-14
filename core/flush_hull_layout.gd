class_name FlushHullLayout
extends RefCounted
## Upper portholes dress structural cells without changing their furniture slots.

const VERSION := 2

var _grid: GridModel


func _init(grid: GridModel) -> void:
	_grid = grid


func inset_windows(window_row: int, floor_row: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var left := 0
	var right := _grid.width - 1
	while left <= right and _grid.get_cell_type(Vector2i(left, floor_row)) != GridModel.CellType.FLOOR:
		left += 1
	while right > left and _grid.get_cell_type(Vector2i(right, floor_row)) != GridModel.CellType.FLOOR:
		right -= 1
	if left > right:
		return cells
	for x in range(left, right + 1, maxi(right - left, 1)):
		var cell := Vector2i(x, window_row)
		if _grid.get_cell_type(cell) == GridModel.CellType.FLOOR and not _grid.is_platform(cell):
			cells.append(cell)
	return cells
