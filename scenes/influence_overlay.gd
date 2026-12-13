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
	if not cells.is_empty():
		var tint := Color("72e4ff")
		for cell: Vector2i in cells:
			var rect := Rect2(Vector2(cell) * _grid.cell_size, Vector2.ONE * _grid.cell_size)
			draw_rect(rect, Color(tint, 0.14))
			for side in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if not cells.has(cell + side):
					var mid := rect.get_center() + Vector2(side) * rect.size * 0.5
					var span := Vector2(side).orthogonal() * rect.size * 0.5
					draw_line(mid - span, mid + span, tint, 2.0)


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
