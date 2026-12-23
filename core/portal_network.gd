class_name PortalNetwork
extends RefCounted
## 从占格与卡片重建有向边。分组恰好有两个可用端点时才形成一对。

const NO_CELL := Vector2i(-1, -1)
const UNPAIRED_HINT := "需成对建造 2 座以连通"

var revision := 0
var _grid: GridModel
var _ops: M2DeckOps
var _catalog: Dictionary
var _groups: Dictionary
var _endpoints: Dictionary
var _edges: Dictionary


func setup(grid: GridModel, ops: M2DeckOps, catalog: Dictionary) -> void:
	_grid = grid
	_ops = ops
	_catalog = catalog
	EventBus.grid_changed.connect(refresh)
	EventBus.furniture_crushed.connect(_on_furniture_crushed)
	refresh()


func refresh() -> void:
	var next_edges := {}
	var states := {}
	var ambiguous_cells := {}
	var previous_origins := _endpoints.keys()
	_groups.clear()
	_endpoints.clear()
	for occupant: GridModel.Occupant in _grid.get_all_occupants():
		var card := BlockCatalog.get_definition(_catalog, occupant.block_type)
		if card == null or not card.portal_link.enabled:
			continue
		states[occupant] = false
		if _endpoints.has(occupant.origin):
			ambiguous_cells[occupant.origin] = true
		_endpoints[occupant.origin] = occupant
		var group := card.portal_link.group
		if not _groups.has(group):
			_groups[group] = []
		_groups[group].append(occupant)
	for group: Array in _groups.values():
		if group.size() != 2:
			continue
		var a: Vector2i = group[0].origin
		var b: Vector2i = group[1].origin
		if ambiguous_cells.has(a) or ambiguous_cells.has(b) \
				or not CrewNavigator.can_stand(_grid, _ops, a) or not CrewNavigator.can_stand(_grid, _ops, b):
			continue
		for index: int in group.size():
			var entrance: GridModel.Occupant = group[index]
			var exit: GridModel.Occupant = group[1 - index]
			var card := BlockCatalog.get_definition(_catalog, entrance.block_type)
			next_edges[entrance.origin] = {
				"exit": exit.origin,
				"cost": card.portal_link.path_cost_cells,
				"cooldown": card.portal_link.cooldown_sec,
			}
			states[entrance] = true
	if next_edges != _edges or previous_origins != _endpoints.keys():
		_edges = next_edges
		revision += 1
	if not states.is_empty():
		EventBus.portal_states_changed.emit(states)


func _on_furniture_crushed(_occupant_id: int, _cell: Vector2i) -> void:
	refresh()


func has_endpoint(cell: Vector2i) -> bool:
	var occupant: GridModel.Occupant = _endpoints.get(cell)
	return occupant != null and _grid.get_occupant(occupant.id) == occupant


func partner_at(cell: Vector2i) -> Vector2i:
	if not _edges.has(cell):
		return NO_CELL
	var exit: Vector2i = _edges[cell].exit
	if not has_endpoint(cell) or not has_endpoint(exit):
		return NO_CELL
	if not CrewNavigator.can_stand(_grid, _ops, cell) or not CrewNavigator.can_stand(_grid, _ops, exit):
		return NO_CELL
	return exit


func preview_partner(group: StringName, candidate: Vector2i) -> Vector2i:
	var members: Array = _groups.get(group, [])
	if members.size() != 1 or not CrewNavigator.can_stand(_grid, _ops, candidate):
		return NO_CELL
	var partner: Vector2i = members[0].origin
	if partner == candidate or not has_endpoint(partner) or not CrewNavigator.can_stand(_grid, _ops, partner):
		return NO_CELL
	return partner


## 第 19 棒：[M] 搬移预览专用配对查询 — 排除正在搬移的端点实例，其余组员恰好 1 个时给出配对格。
## 不能直接复用 preview_partner()（它只认「组内恰好只剩 1 个成员」的新建单端场景）。
func preview_partner_excluding(group: StringName, candidate: Vector2i, exclude_occupant_id: int) -> Vector2i:
	if _grid == null:
		return NO_CELL
	var members: Array = _groups.get(group, [])
	var others: Array = []
	for member_var: Variant in members:
		var member: GridModel.Occupant = member_var as GridModel.Occupant
		if member == null:
			continue
		if exclude_occupant_id != GridModel.NO_OCCUPANT and member.id == exclude_occupant_id:
			continue
		others.append(member)
	if others.size() != 1:
		return NO_CELL
	if not CrewNavigator.can_stand(_grid, _ops, candidate, {}, exclude_occupant_id):
		return NO_CELL
	var partner_occ: GridModel.Occupant = others[0] as GridModel.Occupant
	if _grid.get_occupant(partner_occ.id) != partner_occ:
		return NO_CELL
	var partner: Vector2i = partner_occ.origin
	if partner == candidate or not has_endpoint(partner) or not CrewNavigator.can_stand(_grid, _ops, partner):
		return NO_CELL
	return partner


func navigation_edges() -> Dictionary:
	return _edges


func cooldown_at(cell: Vector2i) -> float:
	return float(_edges.get(cell, {}).get("cooldown", 0.0))


func announce_crossing(entrance: Vector2i, exit: Vector2i) -> void:
	EventBus.portal_crossed.emit(_grid, entrance, exit)
