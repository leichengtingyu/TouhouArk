extends RefCounted
## Red protects the cutaway cabin interior (Row >= 0), green marks glass.
## The keel strip is deliberately not masked: it must be covered by exterior sea water.

var texture: ImageTexture


func rebuild(grid: GridModel, ops: M2DeckOps) -> void:
	var image := Image.create_empty(grid.width, grid.height + grid.top_extent, false, Image.FORMAT_RGB8)
	var windows := ops.get_window_cells()
	for y in range(-grid.top_extent, grid.height):
		for x in grid.width:
			var cell := Vector2i(x, y)
			var cabin := ops.is_built_column_at(cell)
			var glass := windows.has(cell)
			image.set_pixel(x, y + grid.top_extent, Color(float(cabin), float(glass), 0.0))
	texture = ImageTexture.create_from_image(image)
