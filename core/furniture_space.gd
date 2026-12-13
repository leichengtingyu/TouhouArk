class_name FurnitureSpace
extends RefCounted

const MESSAGES := {
	&"flat_support": "需 2 格平整支撑",
	&"shared_deck": "上下层落脚格已有家具，不能重叠",
	&"two_decks": "需上下两层同列甲板，从下层放置",
	&"open_sky": "需顶部露天（上方有遮挡）",
	&"outer_edge": "仅限船体两侧外缘",
	&"bottom_only": "仅限底舱放置",
	&"cannot_cover": "下方有露天设施，不可加盖",
}


static func bounds(cell: Vector2i, size: Vector2i, step: int) -> Rect2i:
	var dy := (size.y - 1) * step
	return Rect2i(cell.x, cell.y + mini(0, dy), size.x, 1 + absi(dy))


static func check(grid: GridModel, ops: M2DeckOps, cell: Vector2i, card: BlockDefinition) -> StringName:
	if ops == null:
		return grid.check_placement(cell, card.size, card.slot_layer)
	var step := ops.furniture_step(card)
	var box := bounds(cell, card.size, step)
	var bottom := box.end.y - 1
	var deck := ops.get_deck_at_row(bottom)
	if deck == null:
		return M2DeckOps.ERR_WRONG_ROW
	if card.bottom_deck_only and deck.index != 0:
		return &"bottom_only"
	if card.outer_edge_only:
		var edges := ops.hull_edges()
		if cell.x != edges.x and box.end.x - 1 != edges.y:
			return &"outer_edge"
	if card.open_sky_only:
		for x in range(cell.x, box.end.x):
			for y in range(-grid.top_extent, box.position.y):
				var p := Vector2i(x, y)
				# 头顶本层的背景行与外推舷窗不算屋盖。
				if grid.is_platform(p) or (y < deck.window_row and not grid.is_air_cell(p) and grid.get_cell_type(p) != GridModel.CellType.WINDOW):
					return &"open_sky"
	if card.slot_layer != GridModel.SLOT_WALL_MOUNT:
		if bottom != deck.floor_row or (step > 0 and ops.get_deck_at_row(cell.y) != deck):
			return M2DeckOps.ERR_WRONG_ROW
		for x in range(cell.x, box.end.x):
			for i in (card.size.y if step < 0 else 1):
				var p := Vector2i(x, bottom + step * i)
				if not ops.has_floor_below(p) or grid.get_cell_type(p) != GridModel.CellType.FLOOR or grid.is_platform(p):
					if step < 0:
						return &"two_decks"
					if card.size.x == 2:
						return &"flat_support"
					if not ops.has_floor_below(p):
						return M2DeckOps.ERR_NO_SUPPORT
	if step < 0:
		for i in card.size.y:
			var foot := cell + Vector2i(0, step * i)
			var reason := grid.check_placement(foot, Vector2i.ONE, card.slot_layer)
			if reason != GridModel.REASON_OK:
				return &"shared_deck" if reason == GridModel.REASON_OCCUPIED else reason
		return GridModel.REASON_OK
	return grid.check_placement(cell, card.size, card.slot_layer, step)
