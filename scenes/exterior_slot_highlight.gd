extends Node2D
## 选中含外部摆放域（external_mount / roof / cantilever）的卡带进入放置预览时，
## 以轻量半透明浮世绘蓝图框高亮当前全部可放置的合法空槽位。纯表现层，零逻辑状态。

const FILL_COLOR: Color = Color(0.16, 0.30, 0.56, 0.16)
const LINE_COLOR: Color = Color(0.24, 0.47, 0.78, 0.82)
const INNER_COLOR: Color = Color(0.95, 0.89, 0.72, 0.62)
const INSET: float = 4.0
const INNER_GAP: float = 3.0
const CORNER_LEN: float = 9.0

var _grid: GridModel = null
var _cells: Array[Vector2i] = []


func setup(grid: GridModel) -> void:
	_grid = grid
	z_index = Z_LAYER.UI_PREVIEW
	z_as_relative = false
	visible = false
	set_process(false)


## 更新高亮槽位（传空数组即熄灭）。
func set_cells(cells: Array[Vector2i]) -> void:
	_cells.clear()
	for cell: Vector2i in cells:
		if not _cells.has(cell):
			_cells.append(cell)
	visible = not _cells.is_empty()
	queue_redraw()


func get_cells() -> Array[Vector2i]:
	return _cells.duplicate()


func is_highlight_active() -> bool:
	return visible and not _cells.is_empty()


func _draw() -> void:
	if _grid == null:
		return
	var cs: float = float(_grid.cell_size)
	for cell: Vector2i in _cells:
		var rect := Rect2(
			float(cell.x) * cs + INSET,
			float(cell.y) * cs + INSET,
			cs - INSET * 2.0,
			cs - INSET * 2.0
		)
		draw_rect(rect, FILL_COLOR, true)
		draw_rect(rect, LINE_COLOR, false, 2.0)
		draw_rect(rect.grow(-INNER_GAP), INNER_COLOR, false, 1.0)
		# 四角折角：浮世绘尺规/蓝图框感，轻量不喧宾夺主。
		var x0: float = rect.position.x
		var y0: float = rect.position.y
		var x1: float = rect.end.x
		var y1: float = rect.end.y
		for corner: Array in [[x0, y0, 1.0, 1.0], [x1, y0, -1.0, 1.0], [x0, y1, 1.0, -1.0], [x1, y1, -1.0, -1.0]]:
			var cx: float = float(corner[0])
			var cy: float = float(corner[1])
			var dx: float = float(corner[2])
			var dy: float = float(corner[3])
			draw_line(Vector2(cx, cy), Vector2(cx + dx * CORNER_LEN, cy), LINE_COLOR, 2.6, true)
			draw_line(Vector2(cx, cy), Vector2(cx, cy + dy * CORNER_LEN), LINE_COLOR, 2.6, true)