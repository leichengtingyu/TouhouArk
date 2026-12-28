class_name CrewNavigator
extends RefCounted
## 确定性网格寻路（常规 BFS，含快捷边时按等效步数求最短路径）。
##
## 相邻判定供玩家与船员共用。固定按左、右、上、下扩展。
## 船员的接缝规则与水路独立。


## 判断指定格是否允许角色站立。
## ignore_occupant_id（第 19 棒）：搬移落点校验时忽略正在搬移的自身实例（默认 NO_OCCUPANT 不忽略）。
static func can_stand(grid: GridModel, ops: M2DeckOps, cell: Vector2i, blocked_cells: Dictionary = {},
		ignore_occupant_id: int = GridModel.NO_OCCUPANT) -> bool:
	if grid == null or not grid.is_in_bounds(cell):
		return false
	if blocked_cells.has(cell):
		return false
	if ops != null:
		# 露天顶甲板、外部挑台与可站立平台都不占室内分舱格，但必须是合法结构面。
		if ops.is_roof_cell(cell) or grid.is_cantilever(cell) or ops.is_walkable_platform(cell):
			return not grid.has_blocking_occupant(cell, ignore_occupant_id)
	if grid.is_blocked(cell, ignore_occupant_id):
		return false
	if ops != null and not ops.is_built_column_at(cell):
		return false
	if grid.is_ladder(cell) or is_open_ladder_foot(grid, cell) or is_open_ladder_cap(grid, cell) or (grid.is_platform(cell) if ops == null else ops.is_walkable_platform(cell)):
		return true
	return grid.has_cabin(cell) and not grid.open_floors.has(cell)


static func is_ladder_cell(grid: GridModel, cell: Vector2i) -> bool:
	if grid == null or not grid.is_in_bounds(cell):
		return false
	return grid.is_ladder(cell)


## 开洞梯脚格：本层楼板已拆开（open_floors），但正上方 y-1 为本层竖梯头格，视为同把竖梯的脚段。
static func is_open_ladder_foot(grid: GridModel, cell: Vector2i) -> bool:
	if grid == null or not grid.is_in_bounds(cell):
		return false
	return grid.open_floors.has(cell) and grid.ladders.has(cell + Vector2i.UP)

## 开洞梯口格：本层楼板已拆开（open_floors），且正下方 y+1 紧贴下层竖梯头格，视为该竖梯的上端落脚格。
static func is_open_ladder_cap(grid: GridModel, cell: Vector2i) -> bool:
	if grid == null or not grid.is_in_bounds(cell):
		return false
	return grid.open_floors.has(cell) and grid.ladders.has(cell + Vector2i.DOWN)


## 白昼手动移动与寻路共用的脚底支撑面判定：
## 拆板位平台（open_floors 豁口平台）与挑高区平台（上方挑高开口平台）均为合法水平支撑面。
static func is_walkable_support(grid: GridModel, ops: M2DeckOps, cell: Vector2i) -> bool:
	return can_stand(grid, ops, cell)


## 判断指定格是否为梯井格（舱室上半格，其正上方 y-1 为过渡行梯子）。
static func is_well_cell(grid: GridModel, ops: M2DeckOps, cell: Vector2i) -> bool:
	return ops != null and grid.ladders.has(cell)


static func get_neighbors(grid: GridModel, ops: M2DeckOps, cell: Vector2i, blocked_cells: Dictionary = {},
		ignore_occupant_id: int = GridModel.NO_OCCUPANT) -> Array[Vector2i]:
	var neighbors: Array[Vector2i] = []
	if grid == null or not can_stand(grid, ops, cell, blocked_cells, ignore_occupant_id):
		return neighbors

	# 1. 水平方向：左 (-1) → 右 (+1)
	for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var next: Vector2i = cell + offset
		if not can_stand(grid, ops, next, blocked_cells, ignore_occupant_id):
			continue
		if not can_cross_edge(ops, cell, next):
			continue
		if next.y == cell.y or grid.is_ladder(cell) or grid.is_ladder(next) or is_open_ladder_foot(grid, cell) or is_open_ladder_foot(grid, next) or is_open_ladder_cap(grid, cell) or is_open_ladder_cap(grid, next):
			neighbors.append(next)
	if ops != null:
		# 一格高低差的栈桥进出为侧向跨步。落脚较高一侧需要完整净空。
		for dx in [-1, 1]:
			for dy in [1]:
				var next := cell + Vector2i(dx, dy)
				if not can_stand(grid, ops, next, blocked_cells, ignore_occupant_id) or not (ops.is_walkable_platform(cell) or ops.is_walkable_platform(next)):
					continue
				var high := cell if cell.y < next.y else next
				var low := next if cell.y < next.y else cell
				var clearance := low + Vector2i.UP
				if not ops.is_built_column_at(clearance) or grid.is_blocked(clearance, ignore_occupant_id) or ops.has_floor_below(clearance):
					continue
				if can_cross_edge(ops, high, clearance):
					neighbors.append(next)
		# 单向速降：仅从可站立的平台向下穿透到第一个可站立格（绝不反向爬升）。
		if grid.is_platform(cell) and ops.is_walkable_platform(cell):
			var drop: Vector2i = cell + Vector2i.DOWN
			while grid.is_in_bounds(drop):
				if blocked_cells.has(drop):
					break
				if can_stand(grid, ops, drop, blocked_cells, ignore_occupant_id):
					if not neighbors.has(drop):
						neighbors.append(drop)
					break
				if grid.is_blocked(drop, ignore_occupant_id):
					break
				drop += Vector2i.DOWN
	return neighbors


static func can_cross_edge(ops: M2DeckOps, from: Vector2i, to: Vector2i) -> bool:
	var card := ops.edge_card_between(from, to) if ops != null else null
	return card == null or card.passable


static func find_path(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	to: Vector2i,
	portal_edges: Dictionary = {},
	blocked_cells: Dictionary = {},
	ignore_occupant_id: int = GridModel.NO_OCCUPANT
) -> Array[Vector2i]:
	if grid == null:
		return []
	if not can_stand(grid, ops, from, blocked_cells, ignore_occupant_id) or not can_stand(grid, ops, to, blocked_cells, ignore_occupant_id):
		return []
	if from == to:
		return [from]
	return find_path_to_any(grid, ops, from, [to], portal_edges, blocked_cells, ignore_occupant_id)


## 确定性网格 BFS：查找从 from 到 targets 集合中任意合法格的最短路径；均不可达返回 []。
static func find_path_to_any(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	targets: Array[Vector2i],
	portal_edges: Dictionary = {},
	blocked_cells: Dictionary = {},
	ignore_occupant_id: int = GridModel.NO_OCCUPANT
) -> Array[Vector2i]:
	if grid == null or targets.is_empty():
		return []
	if not can_stand(grid, ops, from, blocked_cells, ignore_occupant_id):
		return []

	var target_set: Dictionary = {}
	for target: Vector2i in targets:
		if can_stand(grid, ops, target, blocked_cells, ignore_occupant_id):
			target_set[target] = true
	if target_set.is_empty():
		return []
	if target_set.has(from):
		return [from]
	if not portal_edges.is_empty():
		return _find_weighted_path(grid, ops, from, target_set, portal_edges, blocked_cells, ignore_occupant_id)

	var queue: Array[Vector2i] = [from]
	var head: int = 0
	var visited: Dictionary = {from: true}
	var parent: Dictionary = {}
	var full: Rect2i = grid.get_full_bounds()
	var max_nodes: int = maxi(full.size.x * full.size.y * 2, 64)

	while head < queue.size() and head < max_nodes:
		var current: Vector2i = queue[head]
		head += 1
		var next_cells: Array[Vector2i] = get_neighbors(grid, ops, current, blocked_cells, ignore_occupant_id)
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
	grid: GridModel, ops: M2DeckOps, from: Vector2i, targets: Dictionary, edges: Dictionary,
	blocked_cells: Dictionary = {},
	ignore_occupant_id: int = GridModel.NO_OCCUPANT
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
		var neighbors := get_neighbors(grid, ops, current, blocked_cells, ignore_occupant_id)
		var walking_count := neighbors.size()
		var portal: Dictionary = edges.get(current, {})
		if not portal.is_empty() and can_stand(grid, ops, portal.exit, blocked_cells, ignore_occupant_id):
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


## Walking only. Portal exits are always evaluated against live edges.
class StepCache:
	var epoch := 0
	var walking := {}
	var stands := {}

	func invalidate() -> void:
		epoch += 1
		walking.clear()
		stands.clear()

	func neighbors(grid: GridModel, ops: M2DeckOps, cell: Vector2i) -> Array[Vector2i]:
		if not walking.has(cell):
			walking[cell] = CrewNavigator.get_neighbors(grid, ops, cell)
		return walking[cell]

	func candidates(kind: StringName, target: Variant, collect: Callable) -> Array[Vector2i]:
		if not stands.has(kind):
			stands[kind] = {}
		var bucket: Dictionary = stands[kind]
		if not bucket.has(target):
			bucket[target] = collect.call()
		return bucket[target]


## Single-source query for one unchanged topology. Resume the frontier on demand;
## a complete map is also available for callers that need all reachable cells.
## Discovery order (BFS) / settlement order (weighted) is the original tie-break.
class DistanceMap:
	var step_cache: StepCache

	func _walking(cell: Vector2i) -> Array[Vector2i]:
		if step_cache != null and _blocked.is_empty() and _ignore == GridModel.NO_OCCUPANT:
			return step_cache.neighbors(_grid, _ops, cell)
		return CrewNavigator.get_neighbors(_grid, _ops, cell, _blocked, _ignore)

	var origin: Vector2i
	var costs: Dictionary = {}
	var parent: Dictionary = {}
	var rank: Dictionary = {}
	var _grid: GridModel
	var _ops: M2DeckOps
	var _edges: Dictionary
	var _blocked: Dictionary
	var _ignore: int
	var _pending: Array[Vector2i] = []
	var _head := 0
	var _max_nodes := 0

	func _init(grid: GridModel, ops: M2DeckOps, from: Vector2i, edges: Dictionary,
			blocked: Dictionary, ignore: int) -> void:
		_grid = grid
		_ops = ops
		origin = from
		_edges = edges
		_blocked = blocked
		_ignore = ignore
		if not CrewNavigator.can_stand(grid, ops, from, blocked, ignore):
			return
		_pending.append(from)
		costs[from] = 0.0
		if edges.is_empty():
			rank[from] = 0
			var full := grid.get_full_bounds()
			_max_nodes = maxi(full.size.x * full.size.y * 2, 64)

	func _advance(targets: Dictionary) -> void:
		if _edges.is_empty():
			while _head < _pending.size() and _head < _max_nodes:
				var current := _pending[_head]
				_head += 1
				var hit := false
				for nxt in _walking(current):
					if rank.has(nxt):
						continue
					rank[nxt] = rank.size()
					costs[nxt] = costs[current] + 1.0
					parent[nxt] = current
					_pending.append(nxt)
					hit = hit or targets.has(nxt)
				# Finish this neighbor list before pausing so later queries resume
				# at exactly the same frontier as an uninterrupted BFS.
				if hit:
					return
		else:
			while not _pending.is_empty():
				var best := 0
				for i in range(1, _pending.size()):
					if costs[_pending[i]] < costs[_pending[best]]:
						best = i
				var current := _pending[best]
				_pending.remove_at(best)
				rank[current] = rank.size()
				var neighbors := _walking(current)
				var walking_count := neighbors.size()
				var portal: Dictionary = _edges.get(current, {})
				if not portal.is_empty() and CrewNavigator.can_stand(_grid, _ops, portal.exit, _blocked, _ignore):
					neighbors = neighbors.duplicate()
					neighbors.append(portal.exit)
				for i in neighbors.size():
					var nxt := neighbors[i]
					var cost: float = costs[current] + (1.0 if i < walking_count else float(portal.cost))
					if cost >= float(costs.get(nxt, INF)):
						continue
					if not costs.has(nxt):
						_pending.append(nxt)
					costs[nxt] = cost
					parent[nxt] = current
				if targets.has(current):
					return

	func finish() -> void:
		_advance({})

	func reconstruct_path(target: Vector2i) -> Array[Vector2i]:
		if not rank.has(target):
			return []
		return CrewNavigator._reconstruct_path(parent, origin, target)

	func _first_ranked(targets: Dictionary) -> Array[Vector2i]:
		var best_rank := rank.size()
		var best := origin
		for target: Vector2i in targets:
			var order: int = rank.get(target, best_rank)
			if order < best_rank:
				best_rank = order
				best = target
		if best_rank < rank.size():
			return reconstruct_path(best)
		return []

	func path_to_any(targets: Array[Vector2i]) -> Array[Vector2i]:
		if costs.is_empty() or targets.is_empty():
			return []
		var target_set := {}
		for target in targets:
			if CrewNavigator.can_stand(_grid, _ops, target, _blocked, _ignore):
				target_set[target] = true
		if target_set.is_empty():
			return []
		if target_set.has(origin):
			return [origin]
		var path := _first_ranked(target_set)
		if not path.is_empty():
			return path
		_advance(target_set)
		return _first_ranked(target_set)


static func build_distance_map(grid: GridModel, ops: M2DeckOps, origin: Vector2i,
		portal_edges: Dictionary = {}, blocked_cells: Dictionary = {},
		ignore_occupant_id: int = GridModel.NO_OCCUPANT, complete := true) -> DistanceMap:
	var map := DistanceMap.new(grid, ops, origin, portal_edges, blocked_cells, ignore_occupant_id)
	if complete:
		map.finish()
	return map


## Caller owns the dictionary and must discard it before topology can change.
static func cached_distance_map(cache: Dictionary, grid: GridModel, ops: M2DeckOps,
		origin: Vector2i, edges: Dictionary = {}, step_cache: StepCache = null) -> DistanceMap:
	var key := [origin, edges]
	if not cache.has(key):
		cache[key] = build_distance_map(grid, ops, origin, edges, {}, GridModel.NO_OCCUPANT, false)
		cache[key].step_cache = step_cache
	return cache[key]


static func path_cost(grid: GridModel, ops: M2DeckOps, path: Array[Vector2i], edges: Dictionary, step_cache: StepCache = null) -> float:
	var cost := float(path.size() - 1)
	if edges.is_empty():
		return cost
	for i: int in range(1, path.size()):
		var from := path[i - 1]
		var portal: Dictionary = edges.get(from, {})
		if portal.get("exit") != path[i]:
			continue
		var walking := (step_cache.neighbors(grid, ops, from) if step_cache != null else get_neighbors(grid, ops, from)).has(path[i])
		cost += (minf(1.0, portal.cost) if walking else float(portal.cost)) - 1.0
	return cost


## 判断从 from 能否经合法拓扑到达 to。
static func is_reachable(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	to: Vector2i,
	blocked_cells: Dictionary = {},
	ignore_occupant_id: int = GridModel.NO_OCCUPANT
) -> bool:
	return not find_path(grid, ops, from, to, {}, blocked_cells, ignore_occupant_id).is_empty()


## 判断从 from 能否到达 targets 集合中的至少一个格。
static func is_any_reachable(
	grid: GridModel,
	ops: M2DeckOps,
	from: Vector2i,
	targets: Array[Vector2i],
	blocked_cells: Dictionary = {},
	ignore_occupant_id: int = GridModel.NO_OCCUPANT
) -> bool:
	return not find_path_to_any(grid, ops, from, targets, {}, blocked_cells, ignore_occupant_id).is_empty()


## 收集某目标格交互半径（切比雪夫距离 <= reach_radius）内的全部可站立格（按 y, x 升序确定性排列）。
static func get_interaction_stand_cells(
	grid: GridModel,
	ops: M2DeckOps,
	target_cell: Vector2i,
	reach_radius: int = 1,
	blocked_cells: Dictionary = {},
	ignore_occupant_id: int = GridModel.NO_OCCUPANT
) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if grid == null:
		return cells
	var radius: int = maxi(reach_radius, 0)
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var probe: Vector2i = target_cell + Vector2i(dx, dy)
			if can_stand(grid, ops, probe, blocked_cells, ignore_occupant_id):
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
