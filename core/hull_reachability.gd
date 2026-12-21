class_name HullReachability
extends RefCounted
## 统一的船体可达性 / 修复站位判定。
##
## 规则：
## - 修复站位只取与目标格同层（deck_index 相同）的有效可站立格，并显式排除屋顶格，禁止隔屋顶维修；
## - 目标格自身若可站立（例如可通行家具脚下）也纳入站位；
## - 路径一律走 CrewNavigator（尊重梯子、平台、楼板开口、隔板/接缝状态），不做四邻近似；
## - 支持额外阻挡格集合，用于建造预览阶段纯查询、不改动真实网格。

## 单一真源：stand_cell 是否可作为 target_cell 的合法维修站位。
## 规则（所有危机类型一律适用：普通破洞 leak / 破窗 window_threat / 高危破窗 window_breach）：
## 1. 与目标格处于同一层（deck_index 严格相同，即同一组「上窗行 + 下地板行」）；
## 2. 站位本身绝不能是露天屋顶格（禁止站在屋顶护栏上隔着屋顶向下读条）；
## 3. 站位必须是 CrewNavigator 认可的真实可站立格；
## 4. 与目标格的切比雪夫距离不超过交互半径。
static func is_valid_repair_stand(
	grid: GridModel,
	ops: M2DeckOps,
	target_cell: Vector2i,
	stand_cell: Vector2i,
	reach_radius: int = 1,
	blocked_cells: Dictionary = {}
) -> bool:
	if grid == null or not grid.is_in_bounds(target_cell) or not grid.is_in_bounds(stand_cell):
		return false
	if blocked_cells.has(target_cell) or blocked_cells.has(stand_cell):
		return false
	if maxi(absi(stand_cell.x - target_cell.x), absi(stand_cell.y - target_cell.y)) > maxi(reach_radius, 0):
		return false
	if grid.deck_index(stand_cell.y) != grid.deck_index(target_cell.y):
		return false
	if ops != null and ops.is_roof_cell(stand_cell):
		return false
	if not CrewNavigator.can_stand(grid, ops, stand_cell, blocked_cells):
		return false
	return true


## 目标格周围（切比雪夫半径内）可用于维修的同层有效站位。
static func get_repair_stand_cells(
	grid: GridModel,
	ops: M2DeckOps,
	target_cell: Vector2i,
	reach_radius: int = 1,
	blocked_cells: Dictionary = {}
) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if grid == null or not grid.is_in_bounds(target_cell):
		return cells
	if blocked_cells.has(target_cell):
		return cells
	var target_deck: int = grid.deck_index(target_cell.y)
	var radius: int = maxi(reach_radius, 0)
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var probe: Vector2i = target_cell + Vector2i(dx, dy)
			if not grid.is_in_bounds(probe):
				continue
			if grid.deck_index(probe.y) != target_deck:
				continue
			if ops != null and ops.is_roof_cell(probe):
				continue
			if not is_valid_repair_stand(grid, ops, target_cell, probe, radius, blocked_cells):
				continue
			cells.append(probe)
	return cells


## 从给定格出发，经真实路径可到达的全部有效站位集合（Vector2i -> true）。
static func get_reachable_stand_cells(
	grid: GridModel,
	ops: M2DeckOps,
	anchor: Vector2i,
	blocked_cells: Dictionary = {}
) -> Dictionary:
	var reached: Dictionary = {}
	if grid == null or not grid.is_in_bounds(anchor):
		return reached
	if not CrewNavigator.can_stand(grid, ops, anchor, blocked_cells):
		return reached
	var queue: Array[Vector2i] = [anchor]
	reached[anchor] = true
	var head: int = 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for nxt: Vector2i in CrewNavigator.get_neighbors(grid, ops, current, blocked_cells):
			if reached.has(nxt):
				continue
			reached[nxt] = true
			queue.append(nxt)
	return reached


## 默认主访问锚点：底层甲板承重行上离画布水平中心最近的有效可站立格。
## 仅作为未注入玩家锚点时的确定性回退；优先同层/底层主要生活区。
static func default_access_anchor(grid: GridModel, ops: M2DeckOps) -> Vector2i:
	if grid == null:
		return Vector2i(-1, -1)
	var ref_row: int = grid.height - 1
	if ops != null and not ops.get_decks().is_empty():
		ref_row = int(ops.get_decks()[0].floor_row)
	var ref_col: int = grid.width / 2
	var best: Vector2i = Vector2i(-1, -1)
	var best_score: int = 999999
	var full: Rect2i = grid.get_full_bounds()
	for y: int in range(full.position.y, full.position.y + full.size.y):
		for x: int in range(full.position.x, full.position.x + full.size.x):
			var probe: Vector2i = Vector2i(x, y)
			if not CrewNavigator.can_stand(grid, ops, probe):
				continue
			var score: int = absi(y - ref_row) * 1000 + absi(x - ref_col) * 10 + y
			if score < best_score:
				best_score = score
				best = probe
	return best


## 目标格是否可经同层有效站位 + 真实路径维修。
static func is_repair_cell_reachable(
	grid: GridModel,
	ops: M2DeckOps,
	target_cell: Vector2i,
	anchor: Vector2i,
	reach_radius: int = 1,
	blocked_cells: Dictionary = {}
) -> bool:
	var reached: Dictionary = get_reachable_stand_cells(grid, ops, anchor, blocked_cells)
	if reached.is_empty():
		return false
	var stands: Array[Vector2i] = get_repair_stand_cells(grid, ops, target_cell, reach_radius, blocked_cells)
	for stand: Vector2i in stands:
		if reached.has(stand):
			return true
	return false


## 建造预览（一次寻路同时返回文案与图形预警数据）：
## - warning：提示文案；未封路时为空串；
## - blocking_cells：导致封路的预览占格（原本可达、放置后被占用的关键阻断格，按 y 再 x 排序）；
## - unreachable_cells：放置后将失去可达性的可站立格集合（原本可达、未被占用、放置后不可达，按 y 再 x 排序）。
## 只做纯查询，不修改真实网格；预览阶段只需调用本函数一次。
static func get_blocking_access_preview(
	grid: GridModel,
	ops: M2DeckOps,
	blocked_cells: Dictionary,
	anchor: Vector2i = Vector2i(-1, -2)
) -> Dictionary:
	var result: Dictionary = {
		"warning": "",
		"blocking_cells": [],
		"unreachable_cells": [],
	}
	if grid == null or blocked_cells.is_empty():
		return result
	var use_anchor: Vector2i = anchor
	if use_anchor.x < 0 or not grid.is_in_bounds(use_anchor):
		use_anchor = default_access_anchor(grid, ops)
	if use_anchor.x < 0 or not CrewNavigator.can_stand(grid, ops, use_anchor):
		return result
	var before: Dictionary = get_reachable_stand_cells(grid, ops, use_anchor)
	if before.is_empty():
		return result
	var after: Dictionary = get_reachable_stand_cells(grid, ops, use_anchor, blocked_cells)
	var lost: Dictionary = {}
	var blockers: Dictionary = {}
	for cell_var: Variant in before.keys():
		var cell: Vector2i = cell_var as Vector2i
		if blocked_cells.has(cell):
			blockers[cell] = true
			continue
		if after.has(cell):
			continue
		lost[cell] = true
	if after.is_empty():
		result["warning"] = "警告：此放置会封闭全部可站立区域，形成无解布局"
		result["blocking_cells"] = _sorted_cells(blockers)
		result["unreachable_cells"] = _sorted_cells(lost)
		return result
	if lost.is_empty():
		return result
	result["warning"] = "警告：此放置会封闭 %d 个可站立格，被封闭区域将无法到达（可能无法抢修）" % lost.size()
	result["blocking_cells"] = _sorted_cells(blockers)
	result["unreachable_cells"] = _sorted_cells(lost)
	return result


## 兼容原有文字调用入口：只返回提示文案。
static func get_blocking_access_warning(
	grid: GridModel,
	ops: M2DeckOps,
	blocked_cells: Dictionary,
	anchor: Vector2i = Vector2i(-1, -2)
) -> String:
	return String(get_blocking_access_preview(grid, ops, blocked_cells, anchor).get("warning", ""))


## 把格集合键转为按 (y, x) 升序的确定性数组。
static func _sorted_cells(cell_set: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell_var: Variant in cell_set.keys():
		cells.append(cell_var as Vector2i)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	return cells
