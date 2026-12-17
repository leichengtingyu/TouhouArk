extends Node2D
## 卡带化结构承重的轻量预警表现：楼层角标 + 悬停扩建预览提示。
## 只读取 ShipPhysics 的聚合结果与 BuildController 的预测，不阻断任何建造。

const FONT_SIZE := 11
const BADGE_PADDING := 5.0
const PREVIEW_OFFSET := Vector2(4.0, -18.0)
const WATER_LABEL_GAP := 6.0

var _grid: GridModel = null
var _ops: M2DeckOps = null
var _view: GridView = null
var _controller: BuildController = null
var _preview_cell: Vector2i = Vector2i(-9999, -9999)
var _preview_warning: String = ""


func setup(grid: GridModel, ops: M2DeckOps, view: GridView, controller: BuildController) -> void:
	_grid = grid
	_ops = ops
	_view = view
	_controller = controller
	z_index = Z_LAYER.UI_PREVIEW
	if not EventBus.build_preview_changed.is_connected(_on_build_preview_changed):
		EventBus.build_preview_changed.connect(_on_build_preview_changed)
	if not EventBus.grid_changed.is_connected(_on_topology_changed):
		EventBus.grid_changed.connect(_on_topology_changed)
	if not EventBus.flood_updated.is_connected(_on_flood_updated):
		EventBus.flood_updated.connect(_on_flood_updated)
	queue_redraw()


func _exit_tree() -> void:
	if EventBus.build_preview_changed.is_connected(_on_build_preview_changed):
		EventBus.build_preview_changed.disconnect(_on_build_preview_changed)
	if EventBus.grid_changed.is_connected(_on_topology_changed):
		EventBus.grid_changed.disconnect(_on_topology_changed)
	if EventBus.flood_updated.is_connected(_on_flood_updated):
		EventBus.flood_updated.disconnect(_on_flood_updated)


func _on_topology_changed() -> void:
	queue_redraw()


func _on_flood_updated(_max_level: float, _tripped: bool) -> void:
	queue_redraw()


func _on_build_preview_changed(state: int, cell: Vector2i, _reason: StringName, _detail: StringName) -> void:
	_preview_cell = cell
	_preview_warning = ""
	if state != BuildController.PreviewState.BAD and _controller != null and _grid != null and _grid.is_in_bounds(cell):
		_preview_warning = _controller.get_support_preview_warning(cell)
	queue_redraw()


func get_preview_warning() -> String:
	return _preview_warning


func get_undersupported_floors() -> Array[int]:
	if _ops == null or _ops.physics == null:
		return []
	return _ops.physics.get_structural_shortfall_floors()


func get_floor_badge_count() -> int:
	return get_undersupported_floors().size()


func _draw() -> void:
	if _grid == null or _ops == null or _ops.physics == null:
		return
	var physics: ShipPhysics = _ops.physics
	var rules: Dictionary = physics.get_support_config()
	if rules.is_empty():
		return
	for entry: Dictionary in _floor_badge_entries():
		_draw_badge_rect(str(entry["text"]), entry["rect"] as Rect2,
			Color(0.42, 0.12, 0.08, 0.86), Color(1.0, 0.72, 0.36, 0.92), Color(1.0, 0.92, 0.78, 1.0))
	if _preview_warning != "" and _grid.is_in_bounds(_preview_cell):
		var cell_size_px: float = float(_grid.cell_size)
		var pos := Vector2(float(_preview_cell.x) * cell_size_px, float(_preview_cell.y) * cell_size_px) + PREVIEW_OFFSET
		pos.x = clampf(pos.x, 4.0, float(_grid.width) * cell_size_px - 180.0)
		pos.y = clampf(pos.y, 4.0, float(_grid.height) * cell_size_px - 24.0)
		_draw_badge(_preview_warning, pos, Color(0.10, 0.20, 0.26, 0.88),
			Color(0.98, 0.82, 0.42, 0.95), Color(0.98, 0.96, 0.84, 1.0))


## 结构与承重角标绘制布局：最终位置统一由 GridView 唯一角标总线提供，本层只负责按矩形绘制。
func _floor_badge_entries() -> Array[Dictionary]:
	if _grid == null or _ops == null or _ops.physics == null or _view == null:
		return []
	var entries: Array[Dictionary] = []
	for entry: Dictionary in _view.get_support_badge_entries():
		var rect: Rect2 = entry.get("rect", Rect2()) as Rect2
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			entries.append(entry)
	return entries


## 某层结构欠支角标的绘制外框（视图局部坐标，与 GridView 实际绘制位置一致）；无欠支返回空 Rect2。
func get_floor_badge_rect(floor_index: int) -> Rect2:
	if _view == null:
		return Rect2()
	return _view.get_support_badge_rect(floor_index)


## 全部结构欠支角标的绘制条目（floor_index / text / rect）。
func get_floor_badge_entries() -> Array[Dictionary]:
	return _floor_badge_entries()


func _badge_rect(text: String, pos: Vector2) -> Rect2:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return Rect2(pos, Vector2(float(text.length()) * 8.0, 18.0))
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	return Rect2(pos, text_size + Vector2(BADGE_PADDING * 2.0, BADGE_PADDING * 1.4))


func _draw_badge(text: String, pos: Vector2, bg: Color, border: Color, fg: Color) -> void:
	_draw_badge_rect(text, _badge_rect(text, pos), bg, border, fg)


func _draw_badge_rect(text: String, box: Rect2, bg: Color, border: Color, fg: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	draw_rect(box, bg)
	draw_rect(box, border, false, 1.0)
	draw_string(font, box.position + Vector2(BADGE_PADDING, text_size.y + BADGE_PADDING * 0.2),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, fg)
