extends Node2D
## 卡带化结构承重的轻量预警表现：楼层角标 + 悬停扩建预览提示。
## 只读取 ShipPhysics 的聚合结果与 BuildController 的预测，不阻断任何建造。

const FONT_SIZE := 11
const BADGE_PADDING := 5.0
const BADGE_OFFSET := Vector2(4.0, 4.0)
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


## 结构与承重角标绘制布局（含与水位百分比标签的避让，纯计算，自检可直接查询）。
func _floor_badge_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if _grid == null or _ops == null or _ops.physics == null:
		return entries
	var physics: ShipPhysics = _ops.physics
	var rules: Dictionary = physics.get_support_config()
	if rules.is_empty():
		return entries
	var cell_size: float = float(_grid.cell_size)
	var badge_text: String = physics.get_support_badge()
	var multiplier: float = float(rules.get("undersupported_hole_weight", 1.45))
	var text: String = "%s ×%.2f" % [badge_text, multiplier]
	for floor_index: int in physics.get_structural_shortfall_floors():
		var decks: Array[M2DeckOps.DeckInfo] = _ops.get_decks()
		if floor_index < 0 or floor_index >= decks.size():
			continue
		var deck: M2DeckOps.DeckInfo = decks[floor_index]
		var columns: Array[int] = _ops.get_built_columns(floor_index)
		if columns.is_empty():
			continue
		var pos := Vector2(float(columns.front()) * cell_size, float(deck.window_row) * cell_size) + BADGE_OFFSET
		var box: Rect2 = _badge_rect(text, pos)
		box = _avoid_water_label_rects(box)
		entries.append({
			"floor_index": floor_index,
			"text": text,
			"rect": box,
		})
	return entries


## 若角标与任意可见水位百分比标签过近/重叠，则优先水平并排到标签右侧；
## 右侧空间不足时改为垂直错位到标签下方，保持 >= WATER_LABEL_GAP 的净间距。
func _avoid_water_label_rects(initial: Rect2) -> Rect2:
	if _view == null or _grid == null:
		return initial
	var labels: Array[Rect2] = _view.get_water_label_rects()
	if labels.is_empty():
		return initial
	var box := initial
	var max_width: float = float(_grid.width) * float(_grid.cell_size)
	for _pass in 8:
		var hit: Rect2 = Rect2()
		var found := false
		for label_rect: Rect2 in labels:
			if box.grow(3.0).intersects(label_rect):
				hit = label_rect
				found = true
				break
		if not found:
			break
		var shifted_right := Rect2(Vector2(maxf(box.position.x, hit.end.x + WATER_LABEL_GAP), box.position.y), box.size)
		if shifted_right.end.x <= max_width - 4.0:
			box = shifted_right
		else:
			box = Rect2(Vector2(box.position.x, maxf(box.position.y, hit.end.y + WATER_LABEL_GAP)), box.size)
	return box


## 某层结构欠支角标的绘制外框（视图局部坐标）；无欠支返回空 Rect2。
func get_floor_badge_rect(floor_index: int) -> Rect2:
	for entry: Dictionary in _floor_badge_entries():
		if int(entry["floor_index"]) == floor_index:
			return entry["rect"] as Rect2
	return Rect2()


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
