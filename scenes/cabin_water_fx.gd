extends Node2D
## 舱内「伪动态水体」表现层。
##
## 逻辑真源仍是 FloodSystem 的 BFS 分舱 + 重力逐行 fills()；本层只读取结果，
## 用一张每格 RGBA 小纹理驱动单个着色器：R=渲染填充、G=水位、B=暴露水面、A=蹚水。
## 表现层负责：暴露水面波纹、青海波暗纹、缓慢气泡、垂直渐变、0.5s 水位缓动，
## 以及拆板/拆墙合并分舱时的程序化倾泻水柱。全部按格裁切，不产生越格水体。

const SHADER_PATH := "res://scenes/cabin_water.gdshader"
const DEFAULT_INTERPOLATE_SECONDS := 0.5
const DEFAULT_POUR_SECONDS := 0.65

var _grid: GridModel = null
var _view: GridView = null
var _flood: FloodSystem = null
var _player: Node2D = null
var _crew_layer: Node2D = null
var _environment_source: Callable
var _wading_source: Callable

var _canvas: ColorRect = null
var _material: ShaderMaterial = null
var _fill_image: Image = null
var _fill_texture: ImageTexture = null
var _pour_layer: Node2D = null
var _tex_origin := Vector2i.ZERO
var _tex_size := Vector2i.ZERO
var _initialized: bool = false
var _elapsed: float = 0.0
var _interpolate_seconds: float = DEFAULT_INTERPOLATE_SECONDS
var _pour_seconds: float = DEFAULT_POUR_SECONDS
var _energy: float = 0.0
var _states: Dictionary = {}
## 连续水柱分组：每个分组的 render_volume 经 0.5s 缓动后统一按重力逐行反算 render_fill。
var _groups: Array[Dictionary] = []
var _prev_targets: Dictionary = {}
var _wading: Dictionary = {}
var _topology_dirty: bool = false
var _pours: Array[Dictionary] = []
var _had_pours: bool = false
var _pour_total: int = 0
## 上一次拓扑快照的隔墙（V-Edge）接缝，用于识别「本次被拆除的 V-Edge」。
var _known_bulkheads: Dictionary = {}


func setup(grid: GridModel, view: GridView, flood: FloodSystem, player: Node2D = null, crew_layer: Node2D = null) -> void:
	_grid = grid
	_view = view
	_flood = flood
	_player = player
	_crew_layer = crew_layer
	z_index = Z_LAYER.COMPARTMENT_WATER
	_canvas = ColorRect.new()
	_canvas.name = "CabinWaterShader"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.color = Color.WHITE
	add_child(_canvas)
	_material = ShaderMaterial.new()
	_material.shader = load(SHADER_PATH) as Shader
	_canvas.material = _material
	_material.set_shader_parameter("water_light", GridView.COLOR_WATER_LIGHT)
	_material.set_shader_parameter("water_warn", GridView.COLOR_WATER_WARN)
	_material.set_shader_parameter("water_danger", GridView.COLOR_WATER_DANGER)
	_material.set_shader_parameter("foam_color", GridView.COLOR_WATER_SURFACE)
	_material.set_shader_parameter("ink_color", Color("0c2940"))
	_material.set_shader_parameter("warn_threshold", _threshold("wading_threshold", 30.0) / 100.0)
	_material.set_shader_parameter("danger_threshold", _threshold("breaker_trip_threshold", 65.0) / 100.0)
	_pour_layer = Node2D.new()
	_pour_layer.name = "PourLayer"
	_pour_layer.z_as_relative = false
	_pour_layer.z_index = Z_LAYER.LEAK
	add_child(_pour_layer)
	_pour_layer.draw.connect(_draw_pours)
	if not EventBus.compartment_topology_changed.is_connected(_on_topology_changed):
		EventBus.compartment_topology_changed.connect(_on_topology_changed)
	_ensure_texture()
	sync_now()


func _exit_tree() -> void:
	if EventBus.compartment_topology_changed.is_connected(_on_topology_changed):
		EventBus.compartment_topology_changed.disconnect(_on_topology_changed)


func _threshold(key: String, fallback: float) -> float:
	return _flood.get_value(key) if _flood != null else fallback


func set_environment_source(source: Callable) -> void:
	_environment_source = source


func set_wading_source(source: Callable) -> void:
	_wading_source = source


func set_interpolate_seconds(seconds: float) -> void:
	_interpolate_seconds = clampf(seconds, 0.05, 5.0)


func get_interpolate_seconds() -> float:
	return _interpolate_seconds


func set_pour_seconds(seconds: float) -> void:
	_pour_seconds = clampf(seconds, 0.1, 5.0)


func get_environment_energy() -> float:
	return _energy


func _on_topology_changed(_count: int) -> void:
	_topology_dirty = true
	_hide_base_water()
	if _pour_layer != null:
		_pour_layer.queue_redraw()


## 拆除合并分舱后立即对齐（读档/快照恢复用，不播放过渡）。
func sync_now() -> void:
	var targets := _compute_targets()
	_states.clear()
	_groups.clear()
	var by_basin := {}
	for cell: Vector2i in targets:
		var basin_id: int = int((targets[cell] as Dictionary).basin)
		if not by_basin.has(basin_id):
			by_basin[basin_id] = []
		by_basin[basin_id].append(cell)
	for basin_id: Variant in by_basin.keys():
		var cells: Array[Vector2i] = []
		var volume: float = 0.0
		for value: Variant in by_basin[basin_id]:
			var cell := value as Vector2i
			cells.append(cell)
			volume += float((targets[cell] as Dictionary).fill)
		_groups.append(_make_group(cells, volume, volume))
	_rebuild_states(targets)
	_prev_targets = _target_fill_map(targets)
	_initialized = true
	_topology_dirty = false
	_pours.clear()
	_wading.clear()
	_remember_bulkhead_snapshot()
	_ensure_texture()
	_refresh_fill_texture(targets)
	_hide_base_water()
	if _flood != null:
		_flood.clear_overflow_spills()
	if _pour_layer != null:
		_pour_layer.queue_redraw()


func _compute_targets() -> Dictionary:
	var result := {}
	if _grid == null or _flood == null:
		return result
	for compartment: FloodSystem.Compartment in _flood.get_compartments():
		var fills: Dictionary = compartment.fills()
		for cell: Vector2i in compartment.cells:
			var fill: float = float(fills.get(cell, 0.0))
			var basin: FloodSystem.WaterBasin = compartment.get_basin_at(cell)
			result[cell] = {
				"fill": fill,
				"level": compartment.level,
				"comp": compartment.id,
				"basin": basin.id if basin != null else compartment.id * 1000,
			}
	return result


func _target_fill_map(targets: Dictionary) -> Dictionary:
	var result := {}
	for cell: Vector2i in targets:
		result[cell] = float((targets[cell] as Dictionary).fill)
	return result


func _make_group(cells: Array[Vector2i], volume: float, target_volume: float) -> Dictionary:
	var rows := {}
	for cell: Vector2i in cells:
		if not rows.has(cell.y):
			rows[cell.y] = []
		(rows[cell.y] as Array).append(cell)
	var bottom_up: Array[int] = []
	for y: Variant in rows.keys():
		bottom_up.append(int(y))
	bottom_up.sort()
	bottom_up.reverse()
	return {
		"cells": cells,
		"rows": rows,
		"bottom_up": bottom_up,
		"volume": volume,
		"from": volume,
		"to": target_volume,
		"t": 1.0 if is_equal_approx(volume, target_volume) else 0.0,
	}


## 将分组的总水量按「重力优先、逐行平分」反算为每格渲染填充。
## 任何时刻只会存在唯一连续液面：下格未满时上格必为 0，上格有水时下格必已满。
func _group_fill_map(group: Dictionary) -> Dictionary:
	var result := {}
	var cells: Array = group["cells"]
	for value: Variant in cells:
		result[value as Vector2i] = 0.0
	var remaining: float = float(group["volume"])
	for y: int in group["bottom_up"]:
		if remaining <= 0.0:
			break
		var row: Array = group["rows"][y]
		var fill: float = clampf(remaining / float(maxi(row.size(), 1)), 0.0, 1.0)
		for value: Variant in row:
			result[value as Vector2i] = fill
		remaining -= float(row.size())
	return result


func _rebuild_states(targets: Dictionary) -> void:
	var next_states := {}
	for group: Dictionary in _groups:
		var fills: Dictionary = _group_fill_map(group)
		for value: Variant in group["cells"]:
			var cell := value as Vector2i
			var target: Dictionary = targets.get(cell, {})
			next_states[cell] = {
				"value": float(fills.get(cell, 0.0)),
				"level": float(target.get("level", 0.0)),
				"comp": int(target.get("comp", -1)),
			}
	_states = next_states


## 拓扑变化后按「当前液面水盆 × 旧连续水柱」切分分组，保留每段旧渲染水量，
## 使合并时上层连续排空、下层连续抬升，且新出现的干格从 0 开始。
## 分组键使用水盆 id 而非分舱 id：同一分舱内被干燥楼层隔开的多个水盆
## 各自保持唯一连续液面，绝不跨干桥共享同一渲染水柱。
func _rebuild_groups_after_topology(targets: Dictionary) -> void:
	var old_group_of := {}
	for group_index in _groups.size():
		for value: Variant in _groups[group_index]["cells"]:
			old_group_of[value as Vector2i] = group_index
	var buckets := {}
	for cell: Vector2i in targets:
		var basin_id: int = int((targets[cell] as Dictionary).basin)
		var old_id: int = int(old_group_of.get(cell, -1))
		var key := "%d|%d" % [basin_id, old_id]
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(cell)
	var rebuilt: Array[Dictionary] = []
	for key: Variant in buckets.keys():
		var cells: Array[Vector2i] = []
		var volume: float = 0.0
		var target_volume: float = 0.0
		for value: Variant in buckets[key]:
			var cell := value as Vector2i
			cells.append(cell)
			var old_state: Dictionary = _states.get(cell, {})
			volume += float(old_state.get("value", 0.0))
			target_volume += float((targets[cell] as Dictionary).fill)
		rebuilt.append(_make_group(cells, volume, target_volume))
	_groups = rebuilt


## 每帧推进：缓动渲染水位、环境能量、蹚水格、倾泻特效与着色器纹理。
func advance(delta: float) -> void:
	if _grid == null or _flood == null:
		return
	var dt: float = maxf(delta, 0.0)
	_elapsed += dt
	_update_energy(dt)
	var targets := _compute_targets()
	if _topology_dirty:
		_topology_dirty = false
		_spawn_pours_for(targets)
		_rebuild_groups_after_topology(targets)
	_consume_overflow_spill_pours()
	_update_wading(dt)
	if _groups.is_empty() and not targets.is_empty():
		_rebuild_groups_after_topology(targets)
	for group: Dictionary in _groups:
		var target_volume: float = 0.0
		for value: Variant in group["cells"]:
			target_volume += float((targets.get(value as Vector2i, {}) as Dictionary).get("fill", 0.0))
		if absf(float(group["to"]) - target_volume) > 0.00004:
			if float(group["t"]) >= 0.999:
				group["from"] = float(group["volume"])
				group["t"] = 0.0
			group["to"] = target_volume
		group["t"] = minf(float(group["t"]) + dt / maxf(_interpolate_seconds, 0.001), 1.0)
		var eased: float = float(group["t"]) * float(group["t"]) * (3.0 - 2.0 * float(group["t"]))
		group["volume"] = lerpf(float(group["from"]), float(group["to"]), eased)
	_rebuild_states(targets)
	_prev_targets = _target_fill_map(targets)
	_advance_pours(dt)
	_ensure_texture()
	_refresh_fill_texture(targets)
	_hide_base_water()


func _update_energy(dt: float) -> void:
	var target: float = 0.0
	if _environment_source.is_valid():
		target = clampf(float(_environment_source.call()), 0.0, 1.0)
	var weight: float = 1.0 - exp(-dt / 0.6) if dt > 0.0 else 0.0
	_energy = lerpf(_energy, target, weight)
	_material.set_shader_parameter("energy", _energy)


func _update_wading(dt: float) -> void:
	var wanted := {}
	if _wading_source.is_valid():
		var cells: Variant = _wading_source.call()
		if cells is Array:
			for value: Variant in cells as Array:
				if value is Vector2i:
					wanted[value] = true
	for cell: Vector2i in wanted.keys():
		if not _wading.has(cell):
			_wading[cell] = 0.0
	var weight: float = 1.0 - exp(-dt / 0.22) if dt > 0.0 else 0.0
	for cell: Vector2i in _wading.keys():
		var target: float = 1.0 if wanted.has(cell) else 0.0
		_wading[cell] = lerpf(float(_wading[cell]), target, weight)
		if _wading[cell] < 0.002 and target <= 0.0:
			_wading.erase(cell)


## 按真实接缝生成倾泻水柱：只扫描当前 open 的 H-Edge 与本次被拆掉的 V-Edge，
## 不再按「目标水位上升的格」整层铺开，避免完好楼板下方与未连通邻舱误触发。
func _spawn_pours_for(targets: Dictionary) -> void:
	if not _initialized or _prev_targets.is_empty():
		_remember_bulkhead_snapshot()
		return
	_spawn_h_edge_pours(targets)
	_spawn_v_edge_pours(targets)
	_remember_bulkhead_snapshot()


## 记录当前隔墙接缝快照；下次拓扑变化时用差集识别本次被拆除的 V-Edge。
func _remember_bulkhead_snapshot() -> void:
	_known_bulkheads.clear()
	if _grid == null:
		return
	for key: Variant in _grid.bulkheads.keys():
		_known_bulkheads[key] = true


## 高位溢流：消费 FloodSystem 液面结算记录的敞开豁口溢流，
## 在豁口正下方单格生成重力倾泻水柱（与既有 H-Edge 倾泻同款表现，不越格）。
func _consume_overflow_spill_pours() -> void:
	if _flood == null:
		return
	var spills: Dictionary = _flood.consume_overflow_spills()
	if spills.is_empty():
		return
	var active := {}
	for cell: Vector2i in get_active_pour_cells():
		active[cell] = true
	var feet: Array = spills.keys()
	feet.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y)
	for foot_var: Variant in feet:
		var foot: Vector2i = foot_var as Vector2i
		var lower_cell: Vector2i = foot + Vector2i.DOWN
		if active.has(lower_cell):
			continue
		var comp_id: int = -1
		var compartment: FloodSystem.Compartment = _flood.get_compartment_at(lower_cell)
		if compartment != null:
			comp_id = compartment.id
		_append_pour(lower_cell, Vector2i.DOWN, comp_id)
		active[lower_cell] = true


## H-Edge 倾泻：仅对 open 豁口、上下格同舱、上格排水且下格承接/空域的列生成。
## 每个豁口只产出该单格 (col) 内的 1 条水柱，列号严格等于被拆开的楼板列。
func _spawn_h_edge_pours(targets: Dictionary) -> void:
	if _grid == null:
		return
	var feet: Array[Vector2i] = []
	for key: Variant in _grid.open_floors.keys():
		feet.append(key as Vector2i)
	feet.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y)
	for foot: Vector2i in feet:
		if not _grid.has_h_edge(foot) or not _grid.open_floors.has(foot):
			continue
		var upper_cell: Vector2i = foot
		var lower_cell: Vector2i = foot + Vector2i.DOWN
		var upper_target: Dictionary = targets.get(upper_cell, {})
		if upper_target.is_empty():
			continue
		var upper_old: float = float((_states.get(upper_cell, {}) as Dictionary).get("value", 0.0))
		var upper_new: float = float(upper_target.get("fill", 0.0))
		# 上方旧水柱必须正在排水：旧渲染水位明显高于新目标水位。
		if upper_old <= 0.01 or upper_old <= upper_new + 0.0001:
			continue
		var comp_id: int = int(upper_target.get("comp", -1))
		var lower_target: Dictionary = targets.get(lower_cell, {})
		if not lower_target.is_empty():
			# 正下方必须与上方同属合并后的当前分舱，杜绝未漏水邻舱下方误触发。
			if int(lower_target.get("comp", -2)) != comp_id:
				continue
			var lower_old: float = float((_states.get(lower_cell, {}) as Dictionary).get("value", 0.0))
			var lower_new: float = float(lower_target.get("fill", 0.0))
			var lower_receiving: bool = lower_new > lower_old + 0.0001
			# 下方为空域待落水（当前无水、目标也为空，水柱继续沿该列落到实时水面）。
			var lower_empty: bool = lower_old <= 0.0001 and lower_new <= 0.0001
			if not lower_receiving and not lower_empty:
				continue
		_append_pour(lower_cell, Vector2i.DOWN, comp_id)


## V-Edge 倾泻：仅对本次被拆除的隔墙接缝的接收侧生成水平涌水，不扩散到整间舱室。
func _spawn_v_edge_pours(targets: Dictionary) -> void:
	if _grid == null:
		return
	var removed: Array[Vector2i] = []
	for key: Variant in _known_bulkheads.keys():
		var seam: Vector2i = key as Vector2i
		if not _grid.bulkheads.has(seam) and _grid.has_v_edge(seam):
			removed.append(seam)
	removed.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y)
	for seam: Vector2i in removed:
		# 隔墙占 1×2：承重底行与上一行都在同一条接缝上。
		for row: int in [seam.y, seam.y - 1]:
			_spawn_v_edge_row_pour(seam.x, row, targets)


func _spawn_v_edge_row_pour(seam_x: int, row: int, targets: Dictionary) -> void:
	var left_cell := Vector2i(seam_x - 1, row)
	var right_cell := Vector2i(seam_x, row)
	var left_target: Dictionary = targets.get(left_cell, {})
	var right_target: Dictionary = targets.get(right_cell, {})
	if left_target.is_empty() or right_target.is_empty():
		return
	var comp_id: int = int(left_target.get("comp", -1))
	if comp_id != int(right_target.get("comp", -2)):
		return
	var left_old: float = float((_states.get(left_cell, {}) as Dictionary).get("value", 0.0))
	var right_old: float = float((_states.get(right_cell, {}) as Dictionary).get("value", 0.0))
	var left_new: float = float(left_target.get("fill", 0.0))
	var right_new: float = float(right_target.get("fill", 0.0))
	# 高水位一侧供水、低水位一侧承接，只在接缝旁的接收格出 1 条水平水柱。
	if right_new > right_old + 0.0001 and left_old > 0.01:
		_append_pour(right_cell, Vector2i.RIGHT, comp_id)
	elif left_new > left_old + 0.0001 and right_old > 0.01:
		_append_pour(left_cell, Vector2i.LEFT, comp_id)


func _append_pour(cell: Vector2i, direction: Vector2i, comp_id: int) -> void:
	_pours.append({
		"cell": cell,
		"direction": direction,
		"t": 0.0,
		"duration": _pour_seconds,
		"phase": float(_pour_total) * 0.37,
		"comp": comp_id,
	})
	_pour_total += 1


func _advance_pours(dt: float) -> void:
	var alive: Array[Dictionary] = []
	for effect: Dictionary in _pours:
		effect.t = float(effect.t) + dt
		if float(effect.t) < float(effect.duration):
			alive.append(effect)
	_pours = alive
	if not _pours.is_empty() or _had_pours:
		_had_pours = not _pours.is_empty()
		if _pour_layer != null:
			_pour_layer.queue_redraw()


func _ensure_texture() -> void:
	if _grid == null:
		return
	var bounds: Rect2i = _grid.get_full_bounds()
	if bounds.size == _tex_size and bounds.position == _tex_origin and _fill_image != null:
		return
	_tex_origin = bounds.position
	_tex_size = bounds.size
	_fill_image = Image.create_empty(maxi(_tex_size.x, 1), maxi(_tex_size.y, 1), false, Image.FORMAT_RGBA8)
	_fill_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	_fill_texture = ImageTexture.create_from_image(_fill_image)
	if _canvas != null:
		_canvas.position = Vector2(_tex_origin) * float(_grid.cell_size)
		_canvas.size = Vector2(_tex_size) * float(_grid.cell_size)
		_canvas.material.set_shader_parameter("fill_tex", _fill_texture)
		_canvas.material.set_shader_parameter("tex_size", Vector2(_tex_size))
		_canvas.material.set_shader_parameter("cell_size", float(_grid.cell_size))


func _refresh_fill_texture(targets: Dictionary) -> void:
	if _fill_image == null or _grid == null:
		return
	_fill_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for cell: Vector2i in _states:
		var state: Dictionary = _states[cell]
		var value: float = float(state.value)
		if value <= 0.00002:
			continue
		var local: Vector2i = cell - _tex_origin
		if local.x < 0 or local.y < 0 or local.x >= _tex_size.x or local.y >= _tex_size.y:
			continue
		var exposed: float = 0.0
		var above_cell: Vector2i = cell + Vector2i.UP
		var above_state: Dictionary = _states.get(above_cell, {})
		var above_target: Dictionary = targets.get(above_cell, {})
		if value < 0.9995:
			exposed = 1.0
		elif above_state.is_empty() or float(above_state.value) <= 0.0001:
			exposed = 1.0
		elif not above_target.is_empty() and int(above_target.comp) != int(state.comp):
			exposed = 1.0
		var wading_value: float = clampf(float(_wading.get(cell, 0.0)), 0.0, 1.0)
		_fill_image.set_pixel(local.x, local.y, Color(
			clampf(value, 0.0, 1.0), clampf(float(state.level) / 100.0, 0.0, 1.0), exposed, wading_value))
	_fill_texture.update(_fill_image)
	_material.set_shader_parameter("elapsed", _elapsed)


func _hide_base_water() -> void:
	if _view == null:
		return
	for key: Variant in _view._water_rects.keys():
		for value: Variant in _view._water_rects[key]:
			var rect: ColorRect = value as ColorRect
			if is_instance_valid(rect):
				rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	for key: Variant in _view._water_surface_lines.keys():
		for value: Variant in _view._water_surface_lines[key]:
			var line: ColorRect = value as ColorRect
			if is_instance_valid(line):
				line.modulate = Color(1.0, 1.0, 1.0, 0.0)


func _draw_pours() -> void:
	if _grid == null or _pour_layer == null:
		return
	for effect: Dictionary in _pours:
		var cell: Vector2i = effect.cell
		var rect: Rect2 = _grid.cell_to_world_rect(cell)
		var state: Dictionary = _states.get(cell, {})
		var fill: float = clampf(float(state.get("value", 0.0)), 0.0, 1.0)
		var surface_y: float = rect.position.y + rect.size.y * (1.0 - fill)
		var center: Vector2 = rect.get_center()
		var direction: Vector2i = effect.direction
		var start: Vector2
		var end: Vector2
		if direction.y > 0:
			# 起于 H-Edge 下沿（豁口正下方单格顶边），沿该列落到下层实时水面。
			start = Vector2(center.x, rect.position.y)
			var drop_y: float = _downward_surface_y(effect, start.y)
			end = Vector2(center.x, maxf(drop_y, start.y + 10.0))
		elif direction.y < 0:
			start = Vector2(center.x, rect.end.y)
			end = Vector2(center.x, minf(surface_y, start.y - 10.0))
		elif direction.x > 0:
			start = Vector2(rect.position.x, surface_y)
			end = Vector2(maxf(center.x, start.x + 10.0), surface_y)
		else:
			start = Vector2(rect.end.x, surface_y)
			end = Vector2(minf(center.x, start.x - 10.0), surface_y)
		var progress: float = clampf(float(effect.t) / maxf(float(effect.duration), 0.001), 0.0, 1.0)
		var alpha: float = sin(clampf(progress, 0.0, 1.0) * PI)
		alpha = clampf(alpha * 1.2, 0.0, 1.0)
		if alpha <= 0.01:
			continue
		var direction_f: Vector2 = Vector2(direction)
		var width: float = 5.0 - 1.6 * progress
		_pour_layer.draw_line(start, end, Color(0.05, 0.20, 0.34, 0.55 * alpha), width + 3.0, true)
		_pour_layer.draw_line(start, end, Color(0.56, 0.90, 1.0, 0.72 * alpha), width + 1.0, true)
		_pour_layer.draw_line(start, end, Color(1.0, 0.97, 0.88, 0.80 * alpha), maxf(width - 2.4, 1.0), true)
		# 沿水柱的断续白沫。
		var length: float = start.distance_to(end)
		var segments: int = maxi(int(length / 9.0), 1)
		for i: int in range(segments):
			var ratio: float = (float(i) + 0.5) / float(segments)
			var point: Vector2 = start.lerp(end, ratio)
			var lateral: Vector2 = Vector2(-direction_f.y, direction_f.x) * sin(
				ratio * 9.0 + float(effect.phase) + _elapsed * 8.0) * 2.0
			_pour_layer.draw_circle(point + lateral, 1.4 + 0.8 * sin(ratio * 5.0 + _elapsed * 6.0),
				Color(1.0, 0.98, 0.9, 0.55 * alpha))
		# 落点白沫飞溅。
		var splash: Vector2 = end
		for i: int in 4:
			var angle: float = -PI * 0.5 + (float(i) - 1.5) * 0.38 + sin(_elapsed * 7.0 + float(effect.phase)) * 0.12
			var spread: float = (6.0 + 6.0 * progress) * (0.5 + 0.5 * float(i % 2))
			var p: Vector2 = splash + Vector2(cos(angle), sin(angle)) * spread
			_pour_layer.draw_circle(p, 1.6, Color(0.92, 0.98, 1.0, 0.55 * alpha))


## 沿 effect.cell 所在列向下扫描同一分舱的连续格，返回最上层实时水面 Y；
## 整列仍为空时返回该列连续舱格的底边，水柱不会越出被拆开的单格列。
func _downward_surface_y(effect: Dictionary, start_y: float) -> float:
	var probe: Vector2i = effect.cell
	var comp_id: int = int(effect.get("comp", -1))
	var deepest_bottom: float = start_y
	while true:
		var state: Dictionary = _states.get(probe, {})
		if state.is_empty():
			break
		if comp_id >= 0 and int(state.get("comp", -1)) != comp_id:
			break
		var rect: Rect2 = _grid.cell_to_world_rect(probe)
		deepest_bottom = rect.end.y
		var fill: float = clampf(float(state.get("value", 0.0)), 0.0, 1.0)
		if fill > 0.0001:
			return rect.position.y + rect.size.y * (1.0 - fill)
		probe += Vector2i.DOWN
	return deepest_bottom


func get_rendered_fill(cell: Vector2i) -> float:
	var state: Dictionary = _states.get(cell, {})
	return float(state.get("value", 0.0))


## 当前连续水柱分组（同一分组内只会出现唯一连续液面；自检用）。
func get_render_groups() -> Array:
	var result: Array = []
	for group: Dictionary in _groups:
		result.append({
			"cells": (group["cells"] as Array).duplicate(),
			"volume": float(group["volume"]),
			"target_volume": float(group["to"]),
			"t": float(group["t"]),
		})
	return result


func get_target_fill(cell: Vector2i) -> float:
	if _flood == null:
		return 0.0
	var compartment: FloodSystem.Compartment = _flood.get_compartment_at(cell)
	if compartment == null:
		return 0.0
	return float(compartment.fills().get(cell, 0.0))


func get_rendered_level(cell: Vector2i) -> float:
	var state: Dictionary = _states.get(cell, {})
	return float(state.get("level", 0.0))


func get_fill_pixel(cell: Vector2i) -> Color:
	var local: Vector2i = cell - _tex_origin
	if _fill_image == null or local.x < 0 or local.y < 0 or local.x >= _fill_image.get_width() or local.y >= _fill_image.get_height():
		return Color(0, 0, 0, 0)
	return _fill_image.get_pixel(local.x, local.y)


func get_active_pour_count() -> int:
	return _pours.size()


func get_total_pour_count() -> int:
	return _pour_total


func get_active_pour_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for effect: Dictionary in _pours:
		cells.append(effect.cell)
	return cells


func is_base_water_hidden() -> bool:
	if _view == null:
		return false
	for key: Variant in _view._water_rects.keys():
		for value: Variant in _view._water_rects[key]:
			var rect: ColorRect = value as ColorRect
			if is_instance_valid(rect) and rect.modulate.a > 0.001:
				return false
	for key: Variant in _view._water_surface_lines.keys():
		for value: Variant in _view._water_surface_lines[key]:
			var line: ColorRect = value as ColorRect
			if is_instance_valid(line) and line.modulate.a > 0.001:
				return false
	return true
