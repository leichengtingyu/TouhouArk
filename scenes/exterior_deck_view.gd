extends Node2D
## 程序化外部甲板表现：露天顶甲板与和风悬造挑台。
## 零外部 PNG 依赖，只读取 GridModel / M2DeckOps 的纯数据。

const WOOD_DARK := Color("4a2d24")
const WOOD_MID := Color("7a4a32")
const WOOD_LIGHT := Color("a56b45")
const ROPE := Color("d9c39a")

var _grid: GridModel
var _ops: M2DeckOps


func setup(grid: GridModel, ops: M2DeckOps) -> void:
	_grid = grid
	_ops = ops
	z_index = Z_LAYER.SEAM
	if not EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.connect(_on_grid_changed)
	queue_redraw()


func _exit_tree() -> void:
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)


func _on_grid_changed() -> void:
	queue_redraw()


func _draw() -> void:
	if _grid == null or _ops == null:
		return
	for cell: Vector2i in _ops.get_roof_cells():
		_draw_roof_plank(_grid.cell_to_world_rect(cell))
	for cell: Vector2i in _grid.get_cantilever_cells():
		_draw_cantilever(cell, _grid.cell_to_world_rect(cell))


func _draw_roof_plank(rect: Rect2) -> void:
	var plank := Rect2(rect.position.x + 2.0, rect.position.y + rect.size.y * 0.64,
		rect.size.x - 4.0, rect.size.y * 0.22)
	draw_rect(plank, WOOD_MID)
	draw_rect(plank, WOOD_DARK, false, 1.2)
	for i: int in 3:
		var x: float = plank.position.x + plank.size.x * (float(i + 1) / 4.0)
		draw_line(Vector2(x, plank.position.y + 1.0), Vector2(x, plank.end.y - 1.0),
			Color(0.16, 0.09, 0.07, 0.45), 1.0)
	draw_line(Vector2(plank.position.x, plank.position.y + plank.size.y * 0.5),
		Vector2(plank.end.x, plank.position.y + plank.size.y * 0.5), Color(0.95, 0.82, 0.62, 0.20), 1.0)


func _draw_cantilever(cell: Vector2i, rect: Rect2) -> void:
	var base_y: float = rect.position.y + rect.size.y * 0.78
	var base_h: float = rect.size.y * 0.14
	var beam := Rect2(rect.position.x + 1.0, base_y, rect.size.x - 2.0, base_h)
	draw_rect(beam, WOOD_MID)
	draw_rect(beam, WOOD_DARK, false, 1.2)
	# 判断外侧方向，绘制斜撑与栏杆。
	var left_cell := cell + Vector2i.LEFT
	var right_cell := cell + Vector2i.RIGHT
	var inner_left: bool = _supports(left_cell) or _grid.is_cantilever(left_cell)
	var inner_right: bool = _supports(right_cell) or _grid.is_cantilever(right_cell)
	var outer_dir: int = 1 if (inner_left and not inner_right) else (-1 if (inner_right and not inner_left) else 1)
	var outer_x: float = rect.end.x - 4.0 if outer_dir > 0 else rect.position.x + 4.0
	var inner_x: float = rect.position.x + 4.0 if outer_dir > 0 else rect.end.x - 4.0
	draw_line(Vector2(inner_x, base_y), Vector2(outer_x, rect.position.y + rect.size.y * 0.42),
		WOOD_DARK, 2.0, true)
	draw_line(Vector2(inner_x, base_y - base_h * 0.2), Vector2(outer_x, rect.position.y + rect.size.y * 0.42),
		Color(0.86, 0.62, 0.40, 0.55), 1.0, true)
	# 外侧立柱与简洁木栏杆。
	var post_top: float = rect.position.y + rect.size.y * 0.30
	draw_line(Vector2(outer_x, base_y), Vector2(outer_x, post_top), WOOD_DARK, 2.0, true)
	draw_line(Vector2(inner_x, post_top + rect.size.y * 0.10), Vector2(outer_x, post_top),
		WOOD_LIGHT, 1.6, true)
	draw_line(Vector2(inner_x, post_top + rect.size.y * 0.20), Vector2(outer_x, post_top + rect.size.y * 0.10),
		ROPE, 1.0, true)


func _supports(cell: Vector2i) -> bool:
	if _ops.is_roof_cell(cell):
		return true
	if _grid.has_cabin(cell):
		return true
	return false
