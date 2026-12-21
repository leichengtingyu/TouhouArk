extends Node2D
## 继承既有外挂高亮层的世界坐标。只有模拟步长推进穿越微光。

const FLASH_SEC := 0.32
const LILAC := Color("d7b3f0")
const GOLD := Color("ffe099")

var _grid: GridModel
var _view: GridView
var _controller: BuildController
var _portals: PortalNetwork
var _flashes: Dictionary = {}


func setup(grid: GridModel, view: GridView, controller: BuildController, portals: PortalNetwork) -> void:
	_grid = grid
	_view = view
	_controller = controller
	_portals = portals
	EventBus.portal_crossed.connect(_on_crossed)


func _on_crossed(grid: GridModel, entrance: Vector2i, exit: Vector2i) -> void:
	if grid != _grid:
		return
	_flashes[entrance] = FLASH_SEC
	_flashes[exit] = FLASH_SEC
	AudioManager.play("event_open")
	queue_redraw()


func advance(sim_dt: float) -> void:
	for cell: Vector2i in _flashes.keys():
		var remaining: float = _flashes[cell] - sim_dt
		if remaining <= 0.0:
			_flashes.erase(cell)
		else:
			_flashes[cell] = remaining


func clear_flashes() -> void:
	_flashes.clear()
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if _portals == null:
		return
	var hover := _view.screen_to_grid()
	if get_viewport().gui_get_hovered_control() == null:
		var partner := preview_or_hover_partner(hover)
		if partner != PortalNetwork.NO_CELL:
			_draw_link(hover, partner)
		elif _portals.has_endpoint(hover):
			_draw_unpaired_hint(hover)
	for cell: Vector2i in _flashes:
		_draw_flash(cell, float(_flashes[cell]) / FLASH_SEC)


func preview_or_hover_partner(cell: Vector2i) -> Vector2i:
	if _portals.has_endpoint(cell):
		return _portals.partner_at(cell)
	var card := _controller.preview_card()
	if _controller.is_processing_unhandled_input() and card != null and card.portal_link.enabled \
			and _controller.get_preview_state(cell).state != BuildController.PreviewState.BAD:
		return _portals.preview_partner(card.portal_link.group, cell)
	# 第 19 棒：[M] 搬移拿起态 — 排除搬移中的端点，按落点实时画出配对连线。
	if _controller.is_processing_unhandled_input() and _controller.is_move_previewing() \
			and _controller.get_preview_state(cell).state != BuildController.PreviewState.BAD:
		return _controller.get_move_preview_partner(cell)
	return PortalNetwork.NO_CELL


func _draw_link(entrance: Vector2i, exit: Vector2i) -> void:
	for cell: Vector2i in [entrance, exit]:
		var rect := _grid.cell_to_world_rect(cell).grow(-3)
		draw_rect(rect, Color(LILAC, 0.14))
		draw_rect(rect, Color(LILAC, 0.86), false, 2.0)
	var start := _grid.cell_to_world_center(entrance)
	var end := _grid.cell_to_world_center(exit)
	var distance := start.distance_to(end)
	var bend := minf(distance * 0.17, _grid.cell_size * 1.4)
	var segments := maxi(ceili(distance / 12.0), 2)
	for i: int in range(0, segments, 2):
		var a := float(i) / segments
		var b := float(i + 1) / segments
		draw_line(start.lerp(end, a) + Vector2.UP * sin(a * PI) * bend,
			start.lerp(end, b) + Vector2.UP * sin(b * PI) * bend, Color(LILAC, 0.74), 2.0, true)


const HINT_FONT: Font = preload("res://assets/fonts/touhouark_serif_regular.otf")


func _draw_unpaired_hint(cell: Vector2i) -> void:
	const FONT_SIZE := 15
	var font: Font = HINT_FONT if HINT_FONT != null else ThemeDB.fallback_font
	var hint := PortalNetwork.UNPAIRED_HINT
	var width := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var center := _grid.cell_to_world_center(cell)
	var box := Rect2(center + Vector2(-width * 0.5 - 8.0, -_grid.cell_size * 0.91), Vector2(width + 16.0, 24))
	draw_rect(box, Color("21182af2"))
	draw_string(font, box.position + Vector2(8, 17), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, LILAC)


func _draw_flash(cell: Vector2i, strength: float) -> void:
	var center := _grid.cell_to_world_center(cell)
	var radius := _grid.cell_size * lerpf(0.45, 0.18, strength)
	draw_circle(center, radius, Color(LILAC, strength * 0.20), true, -1.0, true)
	draw_circle(center, radius, Color(LILAC, strength * 0.66), false, 2.0, true)
	draw_circle(center, radius * 0.60, Color(GOLD, strength * 0.74), false, 1.5, true)
