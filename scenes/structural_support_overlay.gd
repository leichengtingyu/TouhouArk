extends Node2D
## 卡带化结构承重的轻量预警表现：船体外侧按真实欠支楼层的角标 + 悬停扩建预览提示。
## 只读取 ShipPhysics 的聚合结果、GridModel 船体外沿与 BuildController 的预测，不阻断任何建造。
## 4.5A 热修：结构欠支徽章不再依附 GridView 室内水盆角标行，固定锚定在各自真实欠支楼层的船体主外墙右侧外沿 +8px。

const FONT_SIZE := 11
const BADGE_PADDING := 5.0
const PREVIEW_OFFSET := Vector2(4.0, -18.0)
const OUTER_EDGE_OFFSET_X := 8.0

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
	if _preview_warning == "" and _ops != null and _ops.physics != null and _ops.physics.has_structural_shortfall():
		_preview_warning = get_support_detail_text()
	queue_redraw()


func get_support_detail_text() -> String:
	if _ops == null or _ops.physics == null:
		return ""
	var physics: ShipPhysics = _ops.physics
	var rules: Dictionary = physics.get_support_config()
	if rules.is_empty():
		return ""
	var hw: float = float(rules.get("undersupported_hole_weight", 2.0))
	var ok_hw: float = float(rules.get("supported_hole_weight", 0.85))
	var lm_pct: int = roundi(physics.get_undersupported_leak_inflow_mult() * 100.0)
	return "结构欠支：破洞权重 ×%.1f · 破洞进水 +%d%%；下层补建龙骨柱可解除，稳固后高层破洞权重降至 ×%.2f" % [hw, lm_pct, ok_hw]


func get_preview_warning() -> String:
	return _preview_warning


func get_undersupported_floors() -> Array[int]:
	if _ops == null or _ops.physics == null:
		return []
	return _ops.physics.get_structural_shortfall_floors()


## 当前实际绘制的结构欠支徽章数量：每个真实欠支楼层最多 1 个。
func get_floor_badge_count() -> int:
	var seen: Dictionary = {}
	for floor_index: int in get_undersupported_floors():
		seen[floor_index] = true
	return seen.size()


func _draw() -> void:
	if _grid == null or _ops == null or _ops.physics == null:
		return
	for entry: Dictionary in _floor_badge_entries():
		_draw_badge_rect(str(entry["text"]), entry["rect"] as Rect2,
			Color(0.42, 0.12, 0.08, 0.86), Color(1.0, 0.72, 0.36, 0.92), Color(1.0, 0.92, 0.78, 1.0))
	if _preview_warning != "" and _grid.is_in_bounds(_preview_cell):
		var cell_size_px: float = float(_grid.cell_size)
		var pos := Vector2(float(_preview_cell.x) * cell_size_px, float(_preview_cell.y) * cell_size_px) + PREVIEW_OFFSET
		pos.x = clampf(pos.x, 4.0, maxf(4.0, float(_grid.width) * cell_size_px - _measure_badge_size(_preview_warning).x - 4.0))
		pos.y = clampf(pos.y, 4.0, float(_grid.height) * cell_size_px - 24.0)
		_draw_badge(_preview_warning, pos, Color(0.10, 0.20, 0.26, 0.88),
			Color(0.98, 0.82, 0.42, 0.95), Color(0.98, 0.96, 0.84, 1.0))


## 按真实欠支楼层独立计算徽章条目（floor_index / floor_indices / text / rect）。
## 每层最多 1 个，固定位于该层船体主外墙最右侧外沿向右 8px 处，纵向对齐该楼层竖向中心。
func _floor_badge_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var text: String = _support_badge_text()
	if _grid == null or _ops == null or _ops.physics == null or text == "":
		return entries
	var seen: Dictionary = {}
	for floor_index: int in get_undersupported_floors():
		if seen.has(floor_index):
			continue
		seen[floor_index] = true
		var rect: Rect2 = _floor_badge_rect_for_floor(floor_index, text)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		entries.append({
			"floor_index": floor_index,
			"floor_indices": [floor_index],
			"text": text,
			"rect": rect,
		})
	return entries


## 某层结构欠支角标的绘制外框（视图局部坐标）；该层不欠支或无船体时返回空 Rect2。
func get_floor_badge_rect(floor_index: int) -> Rect2:
	if _grid == null or _ops == null or _ops.physics == null:
		return Rect2()
	if not get_undersupported_floors().has(floor_index):
		return Rect2()
	var text: String = _support_badge_text()
	if text == "":
		return Rect2()
	return _floor_badge_rect_for_floor(floor_index, text)


## 全部结构欠支角标的绘制条目（每个欠支楼层最多 1 条）。
func get_floor_badge_entries() -> Array[Dictionary]:
	return _floor_badge_entries()


## 该欠支楼层的船体主外墙最右侧外沿（含外侧舷窗等外缘船体格）向右偏移 8px 作为角标左沿。
func _hull_outer_right_edge_x(floor_index: int) -> float:
	if _grid == null:
		return -1.0
	var rows: Vector2i = _floor_band_rows(floor_index)
	var cell_size: float = float(_grid.cell_size)
	var rightmost_x: int = -1
	for y: int in [rows.x, rows.y]:
		if not _grid.is_in_bounds(Vector2i(0, y)):
			continue
		for x: int in range(_grid.width - 1, -1, -1):
			var cell_type: int = _grid.get_cell_type(Vector2i(x, y))
			if cell_type == GridModel.CellType.FLOOR \
					or cell_type == GridModel.CellType.LADDER \
					or cell_type == GridModel.CellType.WINDOW:
				rightmost_x = maxi(rightmost_x, x)
				break
	if rightmost_x < 0:
		return -1.0
	return float(rightmost_x + 1) * cell_size


## 楼层占用的两行（window_row 上、floor_row 下）。
func _floor_band_rows(floor_index: int) -> Vector2i:
	if _ops != null:
		for deck: M2DeckOps.DeckInfo in _ops.get_decks():
			if deck.index == floor_index:
				return Vector2i(deck.window_row, deck.floor_row)
	if _grid == null:
		return Vector2i(0, 0)
	var floor_row: int = _grid.cell_y(floor_index * GridModel.ROWS_PER_DECK)
	return Vector2i(floor_row - 1, floor_row)


func _floor_badge_rect_for_floor(floor_index: int, text: String) -> Rect2:
	var edge_x: float = _hull_outer_right_edge_x(floor_index)
	if edge_x < 0.0:
		return Rect2()
	var rows: Vector2i = _floor_band_rows(floor_index)
	var cell_size: float = float(_grid.cell_size)
	var band_top: float = float(mini(rows.x, rows.y)) * cell_size
	var band_bottom: float = float(maxi(rows.x, rows.y) + 1) * cell_size
	var size: Vector2 = _measure_badge_size(text)
	var x: float = edge_x + OUTER_EDGE_OFFSET_X
	var y: float = (band_top + band_bottom) * 0.5 - size.y * 0.5
	return Rect2(Vector2(x, y), size)


func _support_badge_text() -> String:
	if _ops == null or _ops.physics == null:
		return ""
	var physics: ShipPhysics = _ops.physics
	var rules: Dictionary = physics.get_support_config()
	if rules.is_empty():
		return ""
	var badge_text: String = physics.get_support_badge()
	var multiplier: float = float(rules.get("undersupported_hole_weight", 1.45))
	return "%s ×%.2f" % [badge_text, multiplier]


const BADGE_FONT: Font = preload("res://assets/fonts/touhouark_serif_semibold.otf")


func _measure_badge_size(text: String) -> Vector2:
	if text == "":
		return Vector2.ZERO
	var font: Font = BADGE_FONT if BADGE_FONT != null else ThemeDB.fallback_font
	if font == null:
		return Vector2(float(text.length()) * 8.0, 18.0) + Vector2(BADGE_PADDING * 2.0, BADGE_PADDING * 1.4)
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	return text_size + Vector2(BADGE_PADDING * 2.0, BADGE_PADDING * 1.4)


func _badge_rect(text: String, pos: Vector2) -> Rect2:
	return Rect2(pos, _measure_badge_size(text))


func _draw_badge(text: String, pos: Vector2, bg: Color, border: Color, fg: Color) -> void:
	_draw_badge_rect(text, _badge_rect(text, pos), bg, border, fg)


func _draw_badge_rect(text: String, box: Rect2, bg: Color, border: Color, fg: Color) -> void:
	var font: Font = BADGE_FONT if BADGE_FONT != null else ThemeDB.fallback_font
	if font == null:
		return
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	draw_rect(box, bg)
	draw_rect(box, border, false, 1.0)
	draw_string(font, box.position + Vector2(BADGE_PADDING, text_size.y + BADGE_PADDING * 0.2),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, fg)