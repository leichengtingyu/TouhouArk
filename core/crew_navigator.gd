class_name CrewNavigator
extends RefCounted
## 确定性网格寻路（常规 BFS，含快捷边时按等效步数求最短路径）。
##
## 拓扑规则与 Player（entities/player/player.gd）及 M2DeckOps 100% 对齐：
## - 水平通行：同层相邻可站立 FLOOR / PLATFORM 之间通行，严格受 PARTITION / HULL_WALL / WINDOW / VOID 阻挡；
## - 梯井跨层：沿 LADDER 与 y_slab 梯井垂直贯通移动，支持梯口平滑跨上邻侧上层甲板或高架平台；
## - 高架平台：支持经梯井/梯子踏上连续平台、沿平台栈道上行及单向落穿回下层可站立格；
## - 确定性：邻居扩展顺序固定（左 → 右 → 上 → 下），相同网格输入必得完全一致的路径；
## - 封闭密室容错：目标不可达时返回空数组 []，绝不死循环或穿墙。


## 判断指定格是否允许角色站立。
static func can_stand(grid: GridModel, ops: M2DeckOps, cell: Vector2i, preview_portal := false) -> bool:
	if grid == null or not grid.is_in_bounds(cell):
		return false
	if grid.is_platform(cell):
		return not grid.has_blocking_occupant(cell)
	var cell_type: int = grid.get_cell_type(cell)
	if cell_type != GridModel.CellType.FLOOR and cell_type != GridModel.CellType.LADDER:
		return false
	if grid.is_blocked(cell, preview_portal):
		return false
	if cell_type == GridModel.CellType.FLOOR:
		# 梯子只提供通行，不能把未建列的空气格变为楼面。
		if ops != null and not ops.is_built_column_at(cell) and not grid.is_platform(cell + Vector2i.DOWN):
			return false
		if is_well_cell(grid, ops, cell):
			return true
		if not _is_ground_row(grid, ops, cell.y):
			return false
		if ops != null and not ops.has_stand_surface_below(cell):
			return false
	return true


## 判断指定格是否为梯子格。
static func is_ladder_cell(grid: GridModel, cell: Vector2i) -> bool:
	if grid == null or not grid.is_in_bounds(cell):
		return false
	return grid.get_cell_type(cell) == GridModel.CellType.LADDER


## 判断指定格是否为梯井格（舱室上半格，其正上方 y-1 为过渡行梯子）。
static func is_well_cell(grid: GridModel, ops: M2DeckOps, cell: Vector2i) -> bool:
	if grid == null or ops == null:
		return false
	if not grid.is_in_bounds(cell):
		return false
	var ladder_rows: Array[int] = ops.get_ladder_rows()
	if not ladder_rows.has(cell.y - 1):
		return false
	return grid.get_cell_type(Vector2i(cell.x, cell.y - 1)) == GridModel.CellType.LADDER


## 获取从 cell 出发的所有合法相邻可达格（固定确定性顺序：左、右、上、下）。
static func get_neighbors(grid: GridModel, ops: M2DeckOps, cell: Vector2i) -> Array[Vector2i]:
	var neighbors: Array[Vector2i] = []
	if grid == null or not can_stand(grid, ops, cell):
		return neighbors

	# 1. 水平方向：左 (-1) → 右 (+1)
	for dx: int in [-1, 1]:
		var side: Vector2i = Vector2i(cell.x + dx, cell.y)
		if _can_step_sideways(grid, ops, cell, side) and can_stand(grid, ops, side):
			_append_unique(neighbors, side)
		else:
			var step_up: Vector2i = _ladder_step_up_target(grid, ops, cell, dx)
			if step_up != cell and can_stand(grid, ops, step_up):
				_append_unique(neighbors, step_up)

	# 2. 垂直向上 (-1)
	var up_targets: Array[Vector2i] = _vertical_targets(grid, ops, cell, -1)
	for target: Vector2i in up_targets:
		if target != cell and can_stand(grid, ops, target):
			_append_unique(neighbors, target)

	# 3. 垂直向下 (+1)
	var down_targets: Array[Vector2i] = _vertical_targets(grid, ops, cell, 1)
	for target: Vector2i in down_targets:
		if target != cell and can_stand(grid, ops, target):
			_append_unique(neighbors, target)

	return neighbors


## 确定性网格 BFS：查找从 from 到 to 的最短路径（包含起终点）；不可达返回空数组 []。
static func find_path(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	to: Vector2i,
	portal_edges: Dictionary = {}
) -> Array[Vector2i]:
	if grid == null:
		return []
	if not can_stand(grid, ops, from) or not can_stand(grid, ops, to):
		return []
	if from == to:
		return [from]
	return find_path_to_any(grid, ops, from, [to], portal_edges)


## 确定性网格 BFS：查找从 from 到 targets 集合中任意合法格的最短路径；均不可达返回 []。
static func find_path_to_any(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	targets: Array[Vector2i],
	portal_edges: Dictionary = {}
) -> Array[Vector2i]:
	if grid == null or targets.is_empty():
		return []
	if not can_stand(grid, ops, from):
		return []

	var target_set: Dictionary = {}
	for target: Vector2i in targets:
		if can_stand(grid, ops, target):
			target_set[target] = true
	if target_set.is_empty():
		return []
	if target_set.has(from):
		return [from]
	if not portal_edges.is_empty():
		return _find_weighted_path(grid, ops, from, target_set, portal_edges)

	var queue: Array[Vector2i] = [from]
	var head: int = 0
	var visited: Dictionary = {from: true}
	var parent: Dictionary = {}
	var full: Rect2i = grid.get_full_bounds()
	var max_nodes: int = maxi(full.size.x * full.size.y * 2, 64)

	while head < queue.size() and head < max_nodes:
		var current: Vector2i = queue[head]
		head += 1
		var next_cells: Array[Vector2i] = get_neighbors(grid, ops, current)
		for nxt: Vector2i in next_cells:
			if visited.has(nxt):
				continue
			visited[nxt] = true
			parent[nxt] = current
			if target_set.has(nxt):
				return _reconstruct_path(parent, from, nxt)
			queue.append(nxt)

	return []


static func _find_weighted_path(
	grid: GridModel, ops: M2DeckOps, from: Vector2i, targets: Dictionary, edges: Dictionary
) -> Array[Vector2i]:
	var pending: Array[Vector2i] = [from]
	var costs := {from: 0.0}
	var parent := {}
	while not pending.is_empty():
		var best := 0
		for i: int in range(1, pending.size()):
			if costs[pending[i]] < costs[pending[best]]:
				best = i
		var current := pending[best]
		pending.remove_at(best)
		if targets.has(current):
			return _reconstruct_path(parent, from, current)
		var neighbors := get_neighbors(grid, ops, current)
		var walking_count := neighbors.size()
		var portal: Dictionary = edges.get(current, {})
		if not portal.is_empty() and can_stand(grid, ops, portal.exit):
			neighbors.append(portal.exit)
		for i: int in neighbors.size():
			var next := neighbors[i]
			var cost: float = costs[current] + (1.0 if i < walking_count else float(portal.cost))
			if cost >= float(costs.get(next, INF)):
				continue
			if not costs.has(next):
				pending.append(next)
			costs[next] = cost
			parent[next] = current
	return []


static func path_cost(grid: GridModel, ops: M2DeckOps, path: Array[Vector2i], edges: Dictionary) -> float:
	var cost := float(path.size() - 1)
	if edges.is_empty():
		return cost
	for i: int in range(1, path.size()):
		var from := path[i - 1]
		var portal: Dictionary = edges.get(from, {})
		if portal.get("exit") != path[i]:
			continue
		var walking := get_neighbors(grid, ops, from).has(path[i])
		cost += (minf(1.0, portal.cost) if walking else float(portal.cost)) - 1.0
	return cost


## 判断从 from 能否经合法拓扑到达 to。
static func is_reachable(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	to: Vector2i
) -> bool:
	return not find_path(grid, ops, from, to).is_empty()


## 判断从 from 能否到达 targets 集合中的至少一个格。
static func is_any_reachable(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	targets: Array[Vector2i]
) -> bool:
	return not find_path_to_any(grid, ops, from, targets).is_empty()


## 收集某目标格交互半径（切比雪夫距离 <= reach_radius）内的全部可站立格（按 y, x 升序确定性排列）。
static func get_interaction_stand_cells(
	grid: GridModel,
	ops: M2DeckOps,
	target_cell: Vector2i,
	reach_radius: int = 1
) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if grid == null:
		return cells
	var radius: int = maxi(reach_radius, 0)
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var probe: Vector2i = target_cell + Vector2i(dx, dy)
			if can_stand(grid, ops, probe):
				cells.append(probe)
	return cells


## 查找离 origin 最近的可站立格；若提供有效 anchor，则优先返回与 anchor 连通的最近格。
## 用于白昼砌隔墙/拆改覆盖同伴站立格时的安全迁移。
static func find_nearest_standable_cell(
	grid: GridModel,
	ops: M2DeckOps,
	origin: Vector2i,
	anchor: Vector2i = Vector2i(-1, -1)
) -> Vector2i:
	if grid == null:
		return Vector2i(-1, -1)
	var use_anchor: bool = anchor.x >= 0 and can_stand(grid, ops, anchor)
	var full: Rect2i = grid.get_full_bounds()
	var best_reachable: Vector2i = Vector2i(-1, -1)
	var best_reachable_dist: int = 999999
	var best_any: Vector2i = Vector2i(-1, -1)
	var best_any_dist: int = 999999

	for y: int in range(full.position.y, full.position.y + full.size.y):
		for x: int in range(full.position.x, full.position.x + full.size.x):
			var probe: Vector2i = Vector2i(x, y)
			if not can_stand(grid, ops, probe):
				continue
			var dist: int = absi(probe.x - origin.x) + absi(probe.y - origin.y)
			if dist < best_any_dist:
				best_any_dist = dist
				best_any = probe
			if use_anchor and dist < best_reachable_dist:
				if is_reachable(grid, ops, anchor, probe):
					best_reachable_dist = dist
					best_reachable = probe

	if best_reachable.x >= 0:
		return best_reachable
	return best_any


# —— 内部辅助（与 Player 通行判定保持同源）——

static func _get_ground_rows(grid: GridModel, ops: M2DeckOps) -> Array[int]:
	if ops != null:
		return ops.get_ground_rows()
	return DeckLayout.get_ground_rows(grid)


static func _get_ladder_rows(grid: GridModel, ops: M2DeckOps) -> Array[int]:
	if ops != null:
		return ops.get_ladder_rows()
	var rows: Array[int] = []
	rows.append(DeckLayout.get_ladder_row(grid))
	return rows


static func _is_ground_row(grid: GridModel, ops: M2DeckOps, row: int) -> bool:
	return _get_ground_rows(grid, ops).has(row)


static func _is_ladder_column(grid: GridModel, ops: M2DeckOps, column: int) -> bool:
	for row: int in _get_ladder_rows(grid, ops):
		if grid.is_in_bounds(Vector2i(column, row)) and grid.get_cell_type(Vector2i(column, row)) == GridModel.CellType.LADDER:
			return true
	return false


static func _blocks_upward_platform(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	target: Vector2i
) -> bool:
	if not grid.is_platform(target):
		return false
	return not _is_ladder_column(grid, ops, from.x)


static func _can_step_sideways(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	to: Vector2i
) -> bool:
	if not grid.is_in_bounds(to):
		return false
	if grid.is_platform(from):
		return grid.is_platform(to) or is_ladder_cell(grid, to) or is_well_cell(grid, ops, to)
	if is_ladder_cell(grid, from):
		return grid.is_platform(to) or is_ladder_cell(grid, to)
	if is_well_cell(grid, ops, from):
		return grid.is_platform(to)
	return _is_ground_row(grid, ops, from.y)


static func _ladder_step_up_target(
	grid: GridModel,
	ops: M2DeckOps,
	origin: Vector2i,
	step_x: int
) -> Vector2i:
	var ladder_rows: Array[int] = _get_ladder_rows(grid, ops)
	if step_x == 0 or not ladder_rows.has(origin.y) or not is_ladder_cell(grid, origin):
		return origin
	var side: Vector2i = Vector2i(origin.x + step_x, origin.y)
	if not grid.is_in_bounds(side):
		return origin
	var side_type: int = grid.get_cell_type(side)
	if side_type != GridModel.CellType.DECK_SLAB and side_type != GridModel.CellType.ATRIUM_OPEN:
		return origin
	var upper: Vector2i = Vector2i(side.x, side.y - 1)
	if not can_stand(grid, ops, upper):
		return origin
	if grid.is_platform(upper):
		return upper
	if side_type == GridModel.CellType.DECK_SLAB \
		and grid.get_cell_type(upper) == GridModel.CellType.FLOOR \
		and _is_ground_row(grid, ops, upper.y):
		return upper
	return origin


static func _vertical_targets(
	grid: GridModel,
	ops: M2DeckOps,
	cell: Vector2i,
	dir_y: int
) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	var ladder_rows: Array[int] = _get_ladder_rows(grid, ops)

	if grid.is_platform(cell):
		if dir_y > 0:
			var fall: Vector2i = _fall_through_target(grid, ops, cell)
			if fall != cell:
				_append_unique(targets, fall)
		if not _is_ladder_column(grid, ops, cell.x):
			return targets

	if is_ladder_cell(grid, cell):
		if dir_y < 0:
			var up: Vector2i = Vector2i(cell.x, cell.y - 1)
			if _is_ground_row(grid, ops, up.y) and can_stand(grid, ops, up) and not _blocks_upward_platform(grid, ops, cell, up):
				_append_unique(targets, up)
		else:
			var well: Vector2i = Vector2i(cell.x, cell.y + 1)
			if is_well_cell(grid, ops, well) and can_stand(grid, ops, well):
				_append_unique(targets, well)
			else:
				var down: Vector2i = Vector2i(cell.x, cell.y + 2)
				if _is_ground_row(grid, ops, down.y) and can_stand(grid, ops, down):
					_append_unique(targets, down)
		return targets

	if is_well_cell(grid, ops, cell):
		var nxt: Vector2i = Vector2i(cell.x, cell.y + dir_y)
		if is_ladder_cell(grid, nxt) or _is_ground_row(grid, ops, nxt.y):
			if can_stand(grid, ops, nxt) and (dir_y > 0 or not _blocks_upward_platform(grid, ops, cell, nxt)):
				_append_unique(targets, nxt)
		return targets

	if dir_y < 0:
		var well_up: Vector2i = Vector2i(cell.x, cell.y - 1)
		if is_well_cell(grid, ops, well_up) and can_stand(grid, ops, well_up) and not _blocks_upward_platform(grid, ops, cell, well_up):
			_append_unique(targets, well_up)
		else:
			var ladder_up: Vector2i = Vector2i(cell.x, cell.y - 2)
			if ladder_rows.has(ladder_up.y) and is_ladder_cell(grid, ladder_up):
				_append_unique(targets, ladder_up)
	else:
		var ladder_down: Vector2i = Vector2i(cell.x, cell.y + 1)
		if ladder_rows.has(ladder_down.y) and is_ladder_cell(grid, ladder_down):
			_append_unique(targets, ladder_down)
	return targets


static func _fall_through_target(
	grid: GridModel,
	ops: M2DeckOps,
	cell: Vector2i
) -> Vector2i:
	for dy: int in range(1, 3):
		var probe: Vector2i = Vector2i(cell.x, cell.y + dy)
		if not grid.is_in_bounds(probe) or (ops != null and ops.is_slab_row(probe.y)):
			return cell
		if can_stand(grid, ops, probe):
			return probe
	return cell


static func _append_unique(arr: Array[Vector2i], value: Vector2i) -> void:
	if not arr.has(value):
		arr.append(value)


static func _reconstruct_path(
	parent: Dictionary,
	from: Vector2i,
	to: Vector2i
) -> Array[Vector2i]:
	var rev: Array[Vector2i] = []
	var cur: Vector2i = to
	while cur != from:
		rev.append(cur)
		if not parent.has(cur):
			return []
		cur = parent[cur] as Vector2i
	rev.append(from)
	rev.reverse()
	return rev
