class_name FurnitureSpace
extends RefCounted

const MESSAGES := {
	&"spans_wall": "家具不能穿过水密隔墙",
	&"expand_above": "请先扩建同列上层船舱",
	&"move_furniture": "请先搬移或拆除楼板上的家具",
	&"crossing_floor": "有跨层家具穿过，无法补回楼板",
	&"no_seam": "请选上下船舱之间的楼板",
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


static func visual_bounds(cell: Vector2i, size: Vector2i, step: int) -> Rect2i:
	return bounds(cell, size, step)


static func placement_origin(ops: M2DeckOps, cell: Vector2i, card: BlockDefinition) -> Vector2i:
	if ops == null or (card.size.y == 1 and not card.open_sky_only):
		return cell
	var deck := ops.get_deck_at_row(cell.y)
	if deck == null:
		return cell
	# 单层矩形自左上角向下占格，跨层家具自左下落脚格向上占格。
	var height_above_floor := card.size.y - 1 if ops.furniture_step(card) > 0 else 0
	return Vector2i(cell.x, deck.floor_row - height_above_floor)


static func check(grid: GridModel, ops: M2DeckOps, cell: Vector2i, card: BlockDefinition,
		ignore_id := GridModel.NO_OCCUPANT) -> StringName:
	if ops == null:
		return grid.check_placement(cell, card.size, card.slot_layer, 1, ignore_id)
	var step := ops.furniture_step(card)
	var size := card.occupied_size()
	var box := bounds(cell, size, step)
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
	if card.slot_layer != GridModel.SLOT_WALL_MOUNT or size.y > 1:
		if bottom != deck.floor_row:
			return M2DeckOps.ERR_WRONG_ROW
		for x in range(cell.x, box.end.x):
			if not ops.has_floor_below(Vector2i(x, bottom)):
				return &"flat_support" if size.x == 2 else M2DeckOps.ERR_NO_SUPPORT
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := Vector2i(x, y)
			if not ops.is_built_column_at(p):
				return &"two_decks" if step < 0 else GridModel.REASON_BLOCKED_CELL
			if x > cell.x and grid.bulkheads.has(grid.floor_cell(p)):
				return &"spans_wall"
			if grid.ladders.has(p) and (card.blocking or size.y > 1):
				return M2DeckOps.ERR_LADDER_WELL
	var reason := grid.check_placement(cell, size, card.slot_layer, step, ignore_id)
	return &"shared_deck" if step < 0 and reason == GridModel.REASON_OCCUPIED else reason
