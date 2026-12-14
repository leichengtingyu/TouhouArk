class_name CabinEdgesView
extends Node2D

const SLIDE_TIME := 0.15
const RADIUS := 0.48
const THICKNESS := 8.0
const KEEL_HEIGHT := 21.0
var grid: GridModel
var texture: Texture2D
var keel: Texture2D
var openings := {}
var trim := Node2D.new()


func setup(model: GridModel, slots: Dictionary, entries: Dictionary) -> void:
	grid = model
	z_index = Z_LAYER.BULKHEAD_V
	trim.z_as_relative = false
	trim.z_index = Z_LAYER.HULL_FORE
	add_child(trim)
	trim.draw.connect(_draw_trim)
	var path: String = slots.get("thin_bulkhead_v", "")
	if ResourceLoader.exists(path, "Texture2D"):
		texture = load(path)
	elif FileAccess.file_exists(path):
		var source := Image.load_from_file(path)
		if source != null and not source.is_empty():
			texture = ImageTexture.create_from_image(source)
	keel = entries.get(slots.keel, {}).get("texture")


func refresh(show_art: bool) -> void:
	trim.visible = show_art
	trim.queue_redraw()
	for seam: Vector2i in openings.keys():
		if not grid.bulkheads.has(seam):
			openings.erase(seam)
	queue_redraw()


func advance(delta: float, centers: Array[Vector2]) -> void:
	for seam: Vector2i in grid.bulkheads:
		var near := false
		for center in centers:
			if grid.floor_cell(grid.world_to_cell(center)).y == seam.y \
					and absf(center.x / grid.cell_size - seam.x) <= RADIUS:
				near = true
				break
		var amount: float = openings.get(seam, 0.0)
		var next := move_toward(amount, float(near), delta / SLIDE_TIME)
		if next != amount:
			openings[seam] = next
			queue_redraw()


func _draw() -> void:
	var unit := float(grid.cell_size)
	for seam: Vector2i in grid.bulkheads:
		var progress: float = openings.get(seam, 0.0)
		var height := 2 * unit * (1.0 - smoothstep(0.0, 1.0, progress))
		if height < 1.0:
			continue
		var box := Rect2(seam.x * unit - THICKNESS * 0.5, (seam.y - 1) * unit, THICKNESS, height)
		if texture != null:
			var size := texture.get_size()
			var crop := size.y * height / (2 * unit)
			draw_texture_rect_region(texture, box, Rect2(0, size.y - crop, size.x, crop))
			continue
		var ink := Color("201b23")
		draw_rect(box, ink)
		if height < 5:
			continue
		draw_rect(box.grow(-1.5), Color("784535"))
		var x := box.get_center().x
		draw_line(Vector2(x, box.position.y), Vector2(x, box.end.y), ink, 1.0)
		for offset in [4.0, unit, 2 * unit - 4.0]:
			var y: float = box.end.y - offset
			if y - 3 < box.position.y:
				continue
			draw_rect(Rect2(x - 4, y - 3, 8, 6), ink)
			draw_rect(Rect2(x - 4, y - 1.5, 8, 3), Color("bc8241"))
			for dx in [-2, 2]:
				draw_circle(Vector2(x + dx, y), 0.9, Color("ffe19b"))


func keel_rect(x: int) -> Rect2:
	return Rect2(x * grid.cell_size, (grid.cell_y(0) + 1) * grid.cell_size, grid.cell_size, KEEL_HEIGHT)


func _draw_trim() -> void:
	for x in grid.width:
		if keel and grid.has_cabin(Vector2i(x, grid.cell_y(0))):
			trim.draw_texture_rect(keel, keel_rect(x), false)
		for y in range(-grid.top_extent, grid.height):
			var cell := Vector2i(x, y)
			if grid.get_cell_type(cell) != GridModel.CellType.FLOOR or not grid.is_air_cell(cell + Vector2i.UP):
				continue
			var edge := grid.cell_to_world_rect(cell)
			trim.draw_rect(Rect2(edge.position - Vector2(0, 3), Vector2(edge.size.x, 6)), Color("332330"))
			trim.draw_rect(Rect2(edge.position - Vector2(0, 1), Vector2(edge.size.x, 2)), Color("b67848"))
