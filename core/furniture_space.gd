class_name FurnitureSpace
extends RefCounted

const MESSAGES := {
	&"spans_wall": "家具不能穿过水密隔墙",
	&"move_furniture": "请先搬移或拆除楼板或平台上的家具",
	&"crossing_floor": "有跨层家具穿过，无法补回楼板",
	&"crossing_platform": "家具不能穿过层内平台",
	&"platform_capacity": "平台仅支持轻型 1×1 设施",
	&"permanent_exclusive_lock": "本局已建造同系列专武，已锁定",
	&"no_seam": "请选上下船舱之间的楼板",
	&"flat_support": "需 2 格平整支撑",
	&"shared_deck": "上下层落脚格已有家具，不能重叠",
	&"two_decks": "需上下两层同列甲板，从下层放置",
	&"open_sky": "需顶部露天（上方有遮挡）",
	&"outer_edge": "仅限船体两侧外缘",
	&"bottom_only": "仅限底舱放置",
	&"cannot_cover": "下方有露天设施，不可加盖",
	&"wrong_zone": "仅限指定区域",
	&"cantilever_capacity": "挑台仅支持单格底座",
	&"occupied_cantilever": "请先拆除上方挑台设施",
	&"porthole": "此处有舷窗，请移至内侧舱位",
	&"tier_locked": "船体世代未解锁",
	&"outermost_sea_edge": "仅限建造在每层最外侧临海格（挑台或最外露台）",
	&"mount_floor": "仅限底层外缘挂载",
	&"cantilever_bridge": "廊桥仅限通行，不可放置家具",
	&"no_ladder_overlap": "不能与梯子重叠",
	&"no_platform_overlap": "不能与平台重叠，需完整实心甲板",
}

## 摆放域中文名（与 BlockDefinition 允许的 placement_zone 取值一一对应）。
const ZONE_LABELS: Dictionary = {
	"indoor": "室内",
	"roof": "顶部露天",
	"external_mount": "舷侧外挂槽",
	"cantilever": "外部挑台",
}


## 按当前选中卡带的 placement_zone 动态生成摆放域拦截文案（不再笼统列出全部 4 种区域）。
static func wrong_zone_text(card: BlockDefinition) -> String:
	if card == null or card.placement_zone.is_empty():
		return "该设施仅限指定区域"
	if card.is_cantilever_only():
		return "该设施仅限建造在外部挑台上"
	if card.outermost_sea_edge_only:
		return "仅限建造在每层最外侧临海格（挑台或最外露台）"
	var labels: PackedStringArray = PackedStringArray()
	for zone: String in card.placement_zone:
		labels.append(str(ZONE_LABELS.get(zone, zone)))
	return "该设施仅限：%s" % " / ".join(labels)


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
	if ignore_id == GridModel.NO_OCCUPANT and not grid.is_tier_unlocked(card):
		return &"tier_locked"
	if ops == null:
		return grid.check_placement(cell, card.size, card.slot_layer, 1, ignore_id, false, card.cell_offsets)
	var step := ops.furniture_step(card)
	var size := card.occupied_size()
	var box := bounds(cell, size, step)
	var bottom := box.end.y - 1
	var space := CellFootprint.space_cells(cell, size, step, card.cell_offsets)
	var occupied := {}
	for p: Vector2i in space:
		occupied[p] = true
	# —— 外部摆放域：露天顶甲板 / 舷侧外挂槽 / 和风悬造挑台 ——
	for p: Vector2i in space:
		if grid.is_inset_window(p):
			return &"porthole"
		if ops.is_cantilever_bridge(p):
			return &"cantilever_bridge"
	var exterior_zone: String = _exterior_zone_at(grid, ops, cell, bottom)
	if exterior_zone != "":
		if not card.allows_zone(exterior_zone):
			return &"wrong_zone"
		if card.outermost_sea_edge_only and not ops.is_outermost_sea_edge_cell(Vector2i(cell.x, bottom)):
			return &"outermost_sea_edge"
		if exterior_zone == "external_mount":
			if size != Vector2i.ONE:
				return &"wrong_zone"
			if card.external_mount_floor >= 0 and grid.deck_index(bottom) != card.external_mount_floor:
				return &"mount_floor"
		if exterior_zone == "cantilever" and (size.x != 1 or (size.y == 1 and card.weight_class != "light")):
			return &"cantilever_capacity"
		var allow_cable_ceiling: bool = exterior_zone == "cantilever" and card.outermost_sea_edge_only \
			and ops.cantilever_support_mode(Vector2i(cell.x, bottom)) == "cable"
		for dx: int in range(size.x):
			var base := Vector2i(cell.x + dx, bottom)
			if not occupied.has(base):
				continue
			if _exterior_zone_at(grid, ops, base, bottom) != exterior_zone:
				return &"wrong_zone"
			for dy: int in range(1, size.y):
				var sky := base + Vector2i.UP * dy
				if not occupied.has(sky):
					continue
				if not grid.is_in_bounds(sky):
					return GridModel.REASON_OUT_OF_BOUNDS
				if not allow_cable_ceiling:
					if not grid.is_air_cell(sky) or grid.is_platform(sky) or grid.is_cantilever(sky) or grid.ladders.has(sky):
						return &"open_sky"
				for other: GridModel.Occupant in grid.get_occupants_at(sky):
					if other.id != ignore_id:
						return GridModel.REASON_OCCUPIED
		var exterior_reason := grid.check_placement(cell, size, card.slot_layer, step, ignore_id, true, card.cell_offsets)
		return &"shared_deck" if step < 0 and exterior_reason == GridModel.REASON_OCCUPIED else exterior_reason
	if not card.allows_zone("indoor"):
		return &"wrong_zone"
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
			if not space.any(func(p: Vector2i) -> bool: return p.x == x):
				continue
			for y in range(-grid.top_extent, box.position.y):
				var p := Vector2i(x, y)
				# 头顶本层的背景行与外推舷窗不算屋盖。
				if grid.is_platform(p) or (y < deck.window_row and not grid.is_air_cell(p) and grid.get_cell_type(p) != GridModel.CellType.WINDOW):
					return &"open_sky"
	if card.slot_layer != GridModel.SLOT_WALL_MOUNT or size.y > 1:
		# 室内纯壁挂（no_floor_support_required）：免除脚底甲板/平台支撑要求；
		# 下方逐格 is_built_column_at 仍强制两格都位于已建成室内舱室背景墙内（拒绝船外空气/露天屋顶）。
		if not card.traits.has(M2DeckOps.TRAIT_NO_FLOOR_SUPPORT_REQUIRED):
			for x in range(cell.x, box.end.x):
				var support := Vector2i(x, bottom)
				if not occupied.has(support):
					continue
				if size == Vector2i.ONE and _has_mask_support(grid, support, ignore_id):
					continue
				if grid.is_platform(support):
					if card.allows_platform_pass:
						continue
					if card.weight_class != "light" or size != Vector2i.ONE:
						return &"platform_capacity"
					continue
				if bottom != deck.floor_row:
					return M2DeckOps.ERR_WRONG_ROW
				if not ops.has_floor_below(support):
					return &"flat_support" if size.x == 2 else M2DeckOps.ERR_NO_SUPPORT
	for p: Vector2i in space:
		if not ops.is_built_column_at(p):
			return &"two_decks" if step < 0 else GridModel.REASON_BLOCKED_CELL
		if occupied.has(p + Vector2i.LEFT) and grid.bulkheads.has(grid.floor_cell(p)):
			return &"spans_wall"
		if p.y < bottom and grid.is_platform(p) and not card.allows_platform_pass:
			return &"crossing_platform"
		if grid.ladders.has(p) and (not card.passable or size.y > 1):
			return M2DeckOps.ERR_LADDER_WELL
	var strict_overlap := _strict_furniture_overlap(grid, space, card, ignore_id)
	if not strict_overlap.is_empty():
		return strict_overlap
	var reason := grid.check_placement(cell, size, card.slot_layer, step, ignore_id, false, card.cell_offsets)
	return &"shared_deck" if step < 0 and reason == GridModel.REASON_OCCUPIED else reason


## 严格独占（no_furniture_overlap）防叠格：
## 带词条的家具不得与任何其他家具（地面/地垫/壁挂等所有槽位）同格；
## 反向同样成立：其他家具也不得叠放到已带该词条的家具所占格内。
static func _strict_furniture_overlap(grid: GridModel, space: Array[Vector2i], card: BlockDefinition,
		ignore_id: int) -> StringName:
	var strict_new: bool = card.traits.has(M2DeckOps.TRAIT_NO_FURNITURE_OVERLAP)
	for p: Vector2i in space:
		for occupant: GridModel.Occupant in grid.get_occupants_at(p):
			if occupant == null or occupant.id == ignore_id:
				continue
			if strict_new or occupant.has_trait(M2DeckOps.TRAIT_NO_FURNITURE_OVERLAP):
				return GridModel.REASON_OCCUPIED
			var occ_card: BlockDefinition = grid.block_rules.get(occupant.block_type) as BlockDefinition
			if occ_card != null and occ_card.traits.has(M2DeckOps.TRAIT_NO_FURNITURE_OVERLAP):
				return GridModel.REASON_OCCUPIED
	return &""


## A one-cell device may rest in a recess above a solid occupied mask cell.
## The recess itself remains independently indexed and selectable.
static func _has_mask_support(grid: GridModel, cell: Vector2i, ignore_id: int) -> bool:
	for occupant: GridModel.Occupant in grid.get_occupants_at(cell + Vector2i.DOWN):
		if occupant.id != ignore_id and not occupant.cell_offsets.is_empty() and occupant.slot_layer == GridModel.SLOT_FLOOR_SOLID:
			if bounds(occupant.origin, occupant.size, occupant.row_step).has_point(cell) and not occupant.get_occupied_cells().has(cell):
				return true
	return false


static func _exterior_zone_at(grid: GridModel, ops: M2DeckOps, cell: Vector2i, bottom: int) -> String:
	if ops == null:
		return ""
	var probe := Vector2i(cell.x, bottom)
	if ops.is_external_mount_cell(cell) or ops.is_external_mount_cell(probe):
		return "external_mount"
	if grid.is_cantilever(cell) or grid.is_cantilever(probe):
		return "cantilever"
	if ops.is_roof_cell(cell) or ops.is_roof_cell(probe):
		return "roof"
	return ""
