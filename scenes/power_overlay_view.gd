extends Node2D
## 与 GridView 共用局部坐标，绘制操作不会参与 GUI 命中。
var decks: M2DeckOps
var _grid: GridModel
var _flood: FloodSystem
var _controller: BuildController
var _view: GridView


func setup(grid: GridModel, _ops: M2DeckOps, flood: FloodSystem, controller: BuildController, view: GridView) -> void:
	decks = _ops
	_grid = grid
	_flood = flood
	_controller = controller
	_view = view
	name = "PowerOverlay"
	var influence := preload("res://scenes/influence_overlay.gd").new()
	add_child(influence)
	influence.setup(grid, flood, controller, view)
	z_index = Z_LAYER.POWER
	EventBus.flood_updated.connect(_sync_outage)
	EventBus.breaker_tripped.connect(_sync_outage)
	EventBus.breaker_reset.connect(_sync_outage)
	_sync_outage()


func _sync_outage(_water := 0.0, _tripped := false) -> void:
	var outage := not _flood.has_running_source()
	# 无电源时没有警示框，不能用框的存在推断暗幕状态。
	if _view.get("_power_tripped") != outage:
		_view.set_power_tripped(outage)


func _process(_delta: float) -> void:
	_sync_outage()
	# 4.5A：角标行位置统一由 GridView 唯一角标总线计算，本层不再修改任何水电/过载徽章坐标。
	queue_redraw()


func _draw() -> void:
	if _flood == null:
		return
	if decks != null and _flood.get_phase() == GameCycle.Phase.DAY and _controller.get_mode() != BuildController.BuildMode.NONE and _controller.is_processing_unhandled_input():
		for deck in decks.get_decks():
			for x in decks.get_built_columns(deck.index):
				for y in [deck.window_row, deck.floor_row]:
					var rect := _grid.cell_to_world_rect(Vector2i(x,y))
					draw_rect(rect, Color(1,0.95,0.76,0.12), false, 1)
	for rect: Rect2 in compute_drawn_power_rects():
		_draw_range_rect(rect)

	var sources := _flood.get_sources()
	for cell: Vector2i in sources:
		_draw_status(cell)
	for cell: Vector2i in _flood.get_load_cells():
		_draw_status(cell)
	if _flood.is_power_tripped():
		for panel in _flood.active_interlocks():
			var progress := _flood.reset_progress_at(panel)
			if progress > 0:
				var origin := Vector2(panel) * _grid.cell_size
				draw_rect(Rect2(origin, Vector2(_grid.cell_size * progress, 4)), Color("64ffb3"))


## 青色供电范围框的唯一开关：仅白昼且处于建造选中态时允许绘制，夜间/无工具态彻底关闭。
func is_range_overlay_active() -> bool:
	if _flood == null or _controller == null:
		return false
	return _flood.get_phase() == GameCycle.Phase.DAY and _controller.get_mode() != BuildController.BuildMode.NONE


func coverage_bounds(cell: Vector2i, card: BlockDefinition) -> Rect2i:
	return _flood.power_bounds(cell, card)


func compute_drawn_power_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not is_range_overlay_active() or _grid == null:
		return out
	var hover := _view.screen_to_grid()
	var card := _controller.preview_card()
	var sources := _flood.get_sources()
	if sources.has(hover):
		var r_self: Rect2 = _bounds_to_rect(hover, sources[hover])
		if r_self.has_area():
			out.append(r_self)
	elif card != null and card.consumes_power:
		for cell: Vector2i in sources:
			var r: Rect2 = _bounds_to_rect(cell, sources[cell])
			if r.has_area():
				out.append(r)
	return out


func _bounds_to_rect(cell: Vector2i, card: BlockDefinition) -> Rect2:
	var bounds := coverage_bounds(cell, card)
	if not bounds.has_area():
		return Rect2()
	return Rect2(Vector2(bounds.position) * _grid.cell_size, Vector2(bounds.size) * _grid.cell_size)


func _draw_range(cell: Vector2i, card: BlockDefinition) -> void:
	var rect := _bounds_to_rect(cell, card)
	_draw_range_rect(rect)


func _draw_range_rect(rect: Rect2) -> void:
	if not rect.has_area():
		return
	var tint := Color("48ffd9")
	draw_rect(rect, Color(tint, 0.12))
	draw_rect(rect.grow(-1), Color(tint, 0.96), false, 2.0)


func _draw_status(cell: Vector2i) -> void:
	var label := _flood.power_status(cell)
	if label.is_empty():
		return
	var pos := Vector2(cell) * _grid.cell_size + Vector2(2, 2)
	var width := float(_grid.cell_size) - 4.0
	if _flood.is_pump_cell_effective(cell):
		draw_rect(Rect2(pos, Vector2.ONE * width), Color(0.03, 0.05, 0.1, 0.52))
	draw_rect(Rect2(pos, Vector2(width, 21)), Color("172031ed"))
	var ink := Color("ff997d") if _flood.circuit_state(cell) < 0 else Color("ffda78")
	var progress := _flood.reset_progress_at(cell)
	if progress > 0:
		draw_rect(Rect2(pos + Vector2(0, 21), Vector2(width * progress, 4)), Color("64ffb3"))
	var font: Font = preload("res://assets/fonts/touhouark_serif_regular.otf")
	draw_string(font if font != null else ThemeDB.fallback_font, pos + Vector2(0, 16), label, HORIZONTAL_ALIGNMENT_CENTER, width, 14, ink)
