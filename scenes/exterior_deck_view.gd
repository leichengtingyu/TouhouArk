extends Node2D
## 程序化外部甲板表现：露天顶甲板与和风悬造挑台。
## 零外部 PNG 依赖，只读取 GridModel / M2DeckOps 的纯数据。

const WOOD_DARK := Color("4a2d24")
const WOOD_MID := Color("7a4a32")
const WOOD_LIGHT := Color("a56b45")
const ROPE := Color("d9c39a")

## 顶甲板连续木板带高度（占格高比例）：底边严格坐在屋顶顶边线上，不悬空。
const ROOF_BAND_HEIGHT_RATIO: float = 0.22
## 顶甲板护栏高度与端柱内缩、线宽（占格高/像素）。
const ROOF_RAIL_HEIGHT_RATIO: float = 0.56
const ROOF_POST_INSET: float = 4.0
const ROOF_POST_WIDTH: float = 2.6
const ROOF_RAIL_WIDTH: float = 2.2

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
	for run: Dictionary in get_roof_railing_runs():
		_draw_roof_run(run)
	for cell: Vector2i in _grid.get_cantilever_cells():
		_draw_cantilever(cell, _grid.cell_to_world_rect(cell))


## 将顶甲板格按「同行且横向连续」归并为连续屋顶段（每段仅左右两端收立柱、扶手连续一体）。
func get_roof_railing_runs() -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	if _grid == null or _ops == null:
		return runs
	var roof_cells: Array[Vector2i] = _ops.get_roof_cells()
	roof_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	var cs: float = float(_grid.cell_size)
	var index: int = 0
	while index < roof_cells.size():
		var start_cell: Vector2i = roof_cells[index]
		var end_x: int = start_cell.x
		var probe: int = index + 1
		while probe < roof_cells.size() and roof_cells[probe].y == start_cell.y and roof_cells[probe].x == end_x + 1:
			end_x = roof_cells[probe].x
			probe += 1
		var surface_y: float = float(start_cell.y + 1) * cs
		var left_x: float = float(start_cell.x) * cs
		var right_x: float = float(end_x + 1) * cs
		var rail_h: float = cs * ROOF_RAIL_HEIGHT_RATIO
		var rail_y: float = surface_y - rail_h
		var post_left_x: float = left_x + ROOF_POST_INSET
		var post_right_x: float = right_x - ROOF_POST_INSET
		var band_h: float = cs * ROOF_BAND_HEIGHT_RATIO
		runs.append({
			"row": start_cell.y,
			"start_x": start_cell.x,
			"end_x": end_x,
			"cell_count": end_x - start_cell.x + 1,
			"surface_y": surface_y,
			"left_x": left_x,
			"right_x": right_x,
			"post_xs": [post_left_x, post_right_x],
			"post_foot_y": surface_y,
			"rail_y": rail_y,
			"rail_span": Vector2(post_left_x, post_right_x),
			"plank_rect": Rect2(left_x + 1.0, surface_y - band_h, (right_x - left_x) - 2.0, band_h),
		})
		index = probe
	return runs


func _draw_roof_run(run: Dictionary) -> void:
	var cs: float = float(_grid.cell_size)
	var left_x: float = float(run["left_x"])
	var right_x: float = float(run["right_x"])
	var surface_y: float = float(run["surface_y"])
	var rail_y: float = float(run["rail_y"])
	var post_xs: Array = run["post_xs"] as Array
	var post_left_x: float = float(post_xs[0])
	var post_right_x: float = float(post_xs[1])
	# 1) 连续木板带：底边坐实屋顶顶边线，只在整段外缘描边，格间仅留细缝，消除“断块巧克力”。
	var plank: Rect2 = run["plank_rect"] as Rect2
	draw_rect(plank, WOOD_MID)
	draw_rect(plank, WOOD_DARK, false, 1.2)
	for x: int in range(int(run["start_x"]) + 1, int(run["end_x"]) + 1):
		var seam_x: float = float(x) * cs
		draw_line(Vector2(seam_x, plank.position.y + 1.0), Vector2(seam_x, plank.end.y - 1.0),
			Color(0.16, 0.09, 0.07, 0.45), 1.0)
	draw_line(Vector2(plank.position.x, plank.position.y + plank.size.y * 0.5),
		Vector2(plank.end.x, plank.position.y + plank.size.y * 0.5), Color(0.95, 0.82, 0.62, 0.20), 1.0)
	# 2) 护栏横扶手：整段连续一体，跨过所有相邻顶甲板格。
	draw_line(Vector2(post_left_x, rail_y), Vector2(post_right_x, rail_y), WOOD_DARK, ROOF_RAIL_WIDTH + 0.8, true)
	draw_line(Vector2(post_left_x, rail_y), Vector2(post_right_x, rail_y), WOOD_LIGHT, ROOF_RAIL_WIDTH * 0.55, true)
	var mid_rail_y: float = lerpf(rail_y, surface_y, 0.55)
	draw_line(Vector2(post_left_x, mid_rail_y), Vector2(post_right_x, mid_rail_y), WOOD_DARK, 1.4, true)
	# 3) 立柱：仅在连续屋顶左右两端收柱，柱脚坐实踩死在屋顶顶边线上（surface_y）。
	for post_x: float in [post_left_x, post_right_x]:
		draw_line(Vector2(post_x, surface_y), Vector2(post_x, rail_y - 2.0), WOOD_DARK, ROOF_POST_WIDTH + 0.8, true)
		draw_line(Vector2(post_x, surface_y), Vector2(post_x, rail_y - 2.0), WOOD_LIGHT, ROOF_POST_WIDTH * 0.45, true)
		draw_circle(Vector2(post_x, rail_y - 2.0), 2.2, WOOD_DARK)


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