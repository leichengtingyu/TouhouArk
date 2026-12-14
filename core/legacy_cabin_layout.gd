extends RefCounted
## 旧版每三行有一行过渡格。只在读档时解码，避免把旧格型带入运行时。
const OLD_PERIOD := 3
const OLD_OPEN := 7


static func convert_y(y: int, base: int) -> int:
	var row := base - y
	return base - floori(float(row) / OLD_PERIOD) * GridModel.ROWS_PER_DECK - mini(posmod(row, OLD_PERIOD), 1)


static func migrate_ship(ship: Dictionary, grid: GridModel, cards: Dictionary) -> Dictionary:
	if ship.grid.has("edges"):
		return ship
	var result := ship.duplicate(true)
	var data: Dictionary = result.grid
	var base := grid.base_y
	var types: Array = data.get("cell_types", [])
	var width := int(data.get("width", 0))
	var top := int(data.get("top_extent", 0))
	var height := int(data.get("height", 0))
	if width < 1 or height < 1 or types.size() != width * (height + top):
		return ship
	var compact: Array[int] = []
	compact.resize(types.size())
	compact.fill(GridModel.CellType.VOID)
	var holes := []
	var ladders := []
	for i in types.size():
		var y := floori(float(i) / width) - top
		var row := base - y
		var target := convert_y(y, base)
		var x := i % width
		var kind := int(types[i])
		if posmod(row, OLD_PERIOD) == 2:
			if kind == OLD_OPEN:
				holes.append([x, target - 1])
			elif kind == GridModel.CellType.LADDER:
				ladders.append([x, target])
		elif kind in [GridModel.CellType.FLOOR, 4, 6] and target >= -top and target < height:
			compact[(target + top) * width + x] = GridModel.CellType.FLOOR
	data.cell_types = compact
	data.edges = [holes, [], ladders]
	data.base_y = base
	for segment: Dictionary in result.deck_ops.registry.segments:
		for pair: Array in segment.cells:
			pair[1] = convert_y(pair[1], base)
	var platforms := []
	for p: Array in data.get("platforms", []):
		var y := convert_y(p[1], base)
		if posmod(base - int(p[1]), OLD_PERIOD) != 2 and int(p[0]) >= 0 and int(p[0]) < width \
				and y >= -top and y < height and compact[(y + top) * width + int(p[0])] == GridModel.CellType.FLOOR:
			platforms.append([p[0], y])
	data.platforms = platforms
	var occupants := []
	for item: Dictionary in data.get("occupants", []):
		var card: BlockDefinition = cards.get(StringName(item.block_type))
		if card == null:
			continue
		item.origin[1] = convert_y(item.origin[1], base)
		if int(item.get("row_step", 1)) < 0:
			if card.size.y > GridModel.ROWS_PER_DECK:
				item.size = [card.size.x, card.size.y]
				item.row_step = -1
			else:
				item.row_step = -GridModel.ROWS_PER_DECK
		occupants.append(item)
	data.occupants = occupants
	var flood: Dictionary = result.get("flood", {})
	for room: Dictionary in flood.get("compartments", []):
		for p: Array in room.cells:
			p[1] = convert_y(p[1], base)
	for p: Array in flood.get("circuits", []):
		p[1] = convert_y(p[1], base)
	for key in ["target", "crew_target"]:
		if flood.has(key) and flood[key][0] >= 0:
			flood[key][1] = convert_y(flood[key][1], base)
	return result


static func migrate_actors(data: Dictionary, grid: GridModel, ops: M2DeckOps, player: Player) -> void:
	var actors: Array = data.crew.get("roster", []).duplicate()
	actors.append(data.player)
	for actor: Dictionary in actors:
		var p := Vector2i(actor.cell[0], convert_y(actor.cell[1], grid.base_y))
		var safe := CrewNavigator.find_nearest_standable_cell(grid, ops, p)
		actor.cell = [safe.x, safe.y]
		actor.erase("pos") # 旧路径可能经过已经不存在的梯子，交给 AI 重新寻路。
		if actor.has("position"):
			var pos := player._cell_to_position(safe)
			actor.position = [pos.x, pos.y]
			actor.target = actor.cell
			actor.landing = actor.cell
			actor.moving = false
			actor.climb = false
			actor.fall = false
	for item: Array in data.hazards.active:
		item[2] = convert_y(item[2], grid.base_y)
	for pair: Array in data.surged:
		pair[1] = convert_y(pair[1], grid.base_y)
