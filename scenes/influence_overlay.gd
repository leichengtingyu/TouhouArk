extends Node2D
## 与 GridView 同源坐标。只描集合外缘，保留分舱凹角与断开的区域。
var _grid: GridModel
var _flood: FloodSystem
var _controller: BuildController
var _view: GridView


func setup(grid: GridModel, flood: FloodSystem, controller: BuildController, view: GridView) -> void:
	name = "InfluenceOverlay"
	_grid = grid
	_flood = flood
	_controller = controller
	_view = view
	show_behind_parent = true


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not _controller.is_processing_unhandled_input() and _flood.get_phase() == GameCycle.Phase.DAY:
		return
	var hover := _view.screen_to_grid()
	var cells := influence_cells(hover)
	if cells.is_empty():
		return
	var tint := Color("72e4ff")
	var power_rects: Array[Rect2] = []
	var power_layer := get_parent()
	if power_layer != null and power_layer.has_method("compute_drawn_power_rects"):
		power_rects = power_layer.call("compute_drawn_power_rects") as Array[Rect2]
	for cell: Vector2i in cells:
		var rect := Rect2(Vector2(cell) * _grid.cell_size, Vector2.ONE * _grid.cell_size)
		draw_rect(rect, Color(tint, 0.055))
		for side in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if cells.has(cell + side):
				continue
			var mid := rect.get_center() + Vector2(side) * rect.size * 0.5
			var span := Vector2(side).orthogonal() * (rect.size * 0.5 - Vector2(3, 3))
			var p0 := mid - span
			var p1 := mid + span
			if _segment_on_any_power_border(p0, p1, power_rects):
				continue
			_draw_weak_dash(p0, p1, Color(tint, 0.42))


func _draw_weak_dash(p0: Vector2, p1: Vector2, col: Color) -> void:
	for k: int in range(3):
		var t0: float = float(k) / 3.0 + 0.03
		var t1: float = float(k + 1) / 3.0 - 0.06
		draw_line(p0.lerp(p1, t0), p0.lerp(p1, t1), col, 1.0)


func _segment_on_any_power_border(p0: Vector2, p1: Vector2, power_rects: Array[Rect2]) -> bool:
	for pr: Rect2 in power_rects:
		if not pr.has_area():
			continue
		var r: Rect2 = pr.grow(-1.0)
		var on_h: bool = (absf(p0.y - r.position.y) <= 1.5 and absf(p1.y - r.position.y) <= 1.5) \
			or (absf(p0.y - r.end.y) <= 1.5 and absf(p1.y - r.end.y) <= 1.5)
		var on_v: bool = (absf(p0.x - r.position.x) <= 1.5 and absf(p1.x - r.position.x) <= 1.5) \
			or (absf(p0.x - r.end.x) <= 1.5 and absf(p1.x - r.end.x) <= 1.5)
		if on_h and p0.x >= r.position.x - 2.0 and p1.x <= r.end.x + 2.0:
			return true
		if on_v and p0.y >= r.position.y - 2.0 and p1.y <= r.end.y + 2.0:
			return true
	return false


func influence_cells(hover: Vector2i) -> Dictionary:
	if not _grid.is_in_bounds(hover):
		return {}
	for occupant in _grid.get_occupants_at(hover):
		var active := _coverage(occupant.origin, _controller.definition_for(occupant.block_type))
		if not active.is_empty():
			return active
	var card := _controller.preview_card()
	if card != null and _controller.get_preview_state(hover).state == BuildController.PreviewState.OK:
		return _coverage(hover, card)
	return {}


func _coverage(cell: Vector2i, card: BlockDefinition) -> Dictionary:
	var cells := {}
	if card == null:
		return cells
	if card.is_power_source:
		var bounds := _flood.power_bounds(cell, card)
		for x in range(bounds.position.x, bounds.end.x):
			for y in range(bounds.position.y, bounds.end.y):
				cells[Vector2i(x, y)] = true
	if card.traits.has("powered_pump") or _flood.has_compartment_effect(card):
		var room := _flood.get_compartment_at(cell)
		if room != null:
			for point in room.cells:
				cells[point] = true
	return cells
