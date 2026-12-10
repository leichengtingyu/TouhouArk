
class_name GridView
extends Node2D
## 网格的可视化层：把 GridModel 的格子类型与占格数据画成纯色块。
##
## 职责边界：
## - 只读 GridModel，绝不修改格子数据；一切修改由建造交互层发起。
## - 方块视觉按 occupant_id 索引管理实例（_visuals），与占格记录一一对应。
## - 换美术只改这里与 BlockVisual，不影响 GridModel 的判定逻辑。

const COLOR_VOID: Color = Color(0.05, 0.06, 0.09, 1.0)
const COLOR_FLOOR: Color = Color(0.23, 0.27, 0.34, 1.0)
const COLOR_FLOOR_OCCUPIED: Color = Color(0.17, 0.20, 0.26, 1.0)
const COLOR_LADDER: Color = Color(0.46, 0.30, 0.12, 1.0)
const COLOR_WINDOW: Color = Color(0.13, 0.38, 0.55, 1.0)
const PREVIEW_OK: Color = Color(0.25, 0.90, 0.35, 0.35)
const PREVIEW_BAD: Color = Color(0.95, 0.25, 0.25, 0.35)
const CELL_INSET: int = 1

var _grid: GridModel = null
var _cell_layer: Node2D = null
var _block_layer: Node2D = null
var _preview: ColorRect = null
var _cell_positions: Array[Vector2i] = []
var _cell_rects: Array[ColorRect] = []
var _visuals: Dictionary = {}


## 绑定网格并搭出格子底板。
func setup(grid: GridModel) -> void:
	if grid == null:
		push_error("GridView: setup 需要有效的 GridModel")
		return
	_grid = grid

	_cell_layer = Node2D.new()
	_cell_layer.name = "CellLayer"
	add_child(_cell_layer)

	_block_layer = Node2D.new()
	_block_layer.name = "BlockLayer"
	add_child(_block_layer)

	_build_cells()
	_build_preview()
	refresh_cells()


## 按当前格子类型与占格情况刷新底色。
func refresh_cells() -> void:
	if _grid == null:
		return
	for index: int in range(_cell_rects.size()):
		var cell: Vector2i = _cell_positions[index]
		var rect: ColorRect = _cell_rects[index]
		var cell_type: int = _grid.get_cell_type(cell)
		var color: Color = COLOR_VOID
		match cell_type:
			GridModel.CellType.FLOOR:
				color = COLOR_FLOOR
			GridModel.CellType.LADDER:
				color = COLOR_LADDER
			GridModel.CellType.WINDOW:
				color = COLOR_WINDOW
			_:
				color = COLOR_VOID
		if cell_type == GridModel.CellType.FLOOR and _grid.is_occupied(cell):
			color = COLOR_FLOOR_OCCUPIED
		rect.color = color


## 生成一个方块的视觉实例，并按 occupant_id 登记。
func add_block_visual(occupant: GridModel.Occupant, definition: BlockDefinition) -> bool:
	if occupant == null or definition == null:
		push_error("GridView: add_block_visual 参数无效")
		return false
	if _visuals.has(occupant.id):
		push_warning("GridView: occupant_id %d 已有视觉实例" % occupant.id)
		return false

	var visual: BlockVisual = BlockVisual.new()
	_block_layer.add_child(visual)
	visual.setup(occupant, definition, _grid.cell_size)
	_visuals[occupant.id] = visual
	return true


## 销毁某个 occupant_id 对应的视觉实例。
func remove_block_visual(occupant_id: int) -> bool:
	if not _visuals.has(occupant_id):
		return false
	var visual: BlockVisual = _visuals[occupant_id]
	_visuals.erase(occupant_id)
	if is_instance_valid(visual):
		visual.queue_free()
	return true


## 显示半透明预览框：绿色可放，红色不可放。
func set_preview(cell: Vector2i, size: Vector2i, valid: bool) -> void:
	if _preview == null or _grid == null:
		return
	if not _grid.is_in_bounds(cell):
		hide_preview()
		return
	_preview.position = Vector2(
		float(cell.x * _grid.cell_size),
		float(cell.y * _grid.cell_size)
	)
	_preview.size = Vector2(
		float(size.x * _grid.cell_size),
		float(size.y * _grid.cell_size)
	)
	_preview.color = PREVIEW_OK if valid else PREVIEW_BAD
	_preview.visible = true


func hide_preview() -> void:
	if _preview != null:
		_preview.visible = false


## 某个 occupant_id 是否已有视觉实例。
func has_block_visual(occupant_id: int) -> bool:
	return _visuals.has(occupant_id)


func _build_cells() -> void:
	var pixel_size: Vector2i = _grid.get_pixel_size()

	var background: ColorRect = ColorRect.new()
	background.color = COLOR_VOID
	background.position = Vector2.ZERO
	background.size = Vector2(float(pixel_size.x), float(pixel_size.y))
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_layer.add_child(background)

	for y: int in range(_grid.height):
		for x: int in range(_grid.width):
			var rect: ColorRect = ColorRect.new()
			rect.position = Vector2(
				float(x * _grid.cell_size + CELL_INSET),
				float(y * _grid.cell_size + CELL_INSET)
			)
			rect.size = Vector2(
				float(_grid.cell_size - CELL_INSET * 2),
				float(_grid.cell_size - CELL_INSET * 2)
			)
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_cell_layer.add_child(rect)
			_cell_positions.append(Vector2i(x, y))
			_cell_rects.append(rect)


func _build_preview() -> void:
	_preview = ColorRect.new()
	_preview.color = PREVIEW_OK
	_preview.visible = false
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_layer.add_child(_preview)
