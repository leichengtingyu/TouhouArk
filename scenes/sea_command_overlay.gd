extends Node2D
## 海况空间预警与应急指挥纯矢量覆盖层：只画虚线框、折线、箭头与短标注，不遮挡水位/危机读数。

const Z_BASE: int = Z_LAYER.FOCUS

var _view: GridView = null
var _grid: GridModel = null
var _host: Node = null
var _last_stats: Dictionary = {}


func setup(view: GridView, grid: GridModel, host: Node) -> void:
	_view = view
	_grid = grid
	_host = host
	z_index = Z_BASE


func get_last_draw_stats() -> Dictionary:
	return _last_stats.duplicate(true)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	_last_stats = {"wave_boxes": 0, "wave_arrows": 0, "surge_bolts": 0, "reef_dashes": 0, "command_runs": 0, "fog_hidden_targets": 0, "fog_bearing_glows": 0, "command_rects": []}
	if _view == null or _grid == null or _host == null or not is_inside_tree():
		return
	if _host.get("_cycle") == null or int(_host.get("_cycle").phase) != GameCycle.Phase.NIGHT:
		return
	var cs := float(_grid.cell_size)
	var weather: WeatherSystem = _host.get("_weather") as WeatherSystem
	var fog_hide := false
	if weather != null:
		var limit: Dictionary = weather.get_crew_vision_limit()
		fog_hide = bool(limit.get("active", false)) and bool(limit.get("hide_distant_indicators", false))
	var crew: Variant = _host.get("_crew")
	var player: Variant = _host.get("_player")
	var captain_cell := Vector2i(-1, -1)
	if player != null and player.has_method("get_grid_cell"):
		captain_cell = player.call("get_grid_cell") as Vector2i
	if weather != null:
		for w: Dictionary in weather.get_structured_warnings():
			var visual := str(w.get("visual", ""))
			var cell: Vector2i = w.get("target_cell", Vector2i(-1, -1))
			if cell.x < 0:
				continue
			# 盲潮暗袭：浓雾隐藏远距精确落点时，只保留粗略方位泛光，绝不画出精确单格蓝框/箭头。
			if fog_hide and not _is_target_revealed_to_player(crew, cell, captain_cell):
				_draw_fog_bearing_glow(w, cell, cs)
				_last_stats["fog_hidden_targets"] = int(_last_stats["fog_hidden_targets"]) + 1
				continue
			match visual:
				"wave":
					_draw_wave_warning(w, cell, cs)
				"surge":
					_draw_surge_warning(cell, cs)
				"reef":
					_draw_reef_warning(w, cs)
	_draw_command_highlights(cs)


## 当前浓雾真实可见格集合判定：直接复用 CrewSystem 的玩家/同伴/高阁瞭望视野规则（缺失系统时按不可见处理）。
func _is_target_revealed_to_player(crew: Variant, cell: Vector2i, captain_cell: Vector2i) -> bool:
	if crew == null or not (crew is Object):
		return false
	if crew.has_method("is_cell_revealed_to_player"):
		return bool(crew.call("is_cell_revealed_to_player", cell, captain_cell))
	return false


## 浓雾外的粗略方位警示泛光：只落在对应船舷外缘/海面，不编码精确格坐标。
func _draw_fog_bearing_glow(w: Dictionary, cell: Vector2i, cs: float) -> void:
	var min_x := 0.0
	var max_x := float(_grid.width) * cs
	var ops: Variant = _host.get("_ops")
	if ops != null and ops is Object and ops.has_method("hull_edges"):
		var edges: Vector2i = ops.call("hull_edges") as Vector2i
		if edges.y >= edges.x:
			min_x = float(edges.x) * cs
			max_x = float(edges.y + 1) * cs
	var loc := str(w.get("location_label", "")) + str(w.get("side_label", "")) + str(w.get("deck_label", ""))
	var row_y := (float(cell.y) + 0.5) * cs
	var center := Vector2((min_x + max_x) * 0.5, row_y - cs * 0.5)
	if loc.contains("左"):
		center = Vector2(min_x - cs * 0.25, row_y)
	elif loc.contains("右"):
		center = Vector2(max_x + cs * 0.25, row_y)
	var glow := Color(0.42, 0.86, 1.0, 0.14)
	for radius_f: float in [1.15, 0.82, 0.52]:
		draw_circle(center, cs * radius_f, glow)
	draw_circle(center, cs * 0.22, Color(0.42, 0.86, 1.0, 0.26))
	_last_stats["fog_bearing_glows"] = int(_last_stats["fog_bearing_glows"]) + 1


func _cell_rect(cell: Vector2i, cs: float) -> Rect2:
	return Rect2(Vector2(float(cell.x) * cs, float(cell.y) * cs), Vector2(cs, cs))


func _draw_wave_warning(w: Dictionary, cell: Vector2i, cs: float) -> void:
	var col := Color(0.42, 0.86, 1.0, 0.95)
	_view._draw_dashed_rect(self, _cell_rect(cell, cs).grow(-3.0), col, 2.5, 8.0, 5.0)
	_last_stats["wave_boxes"] = int(_last_stats["wave_boxes"]) + 1
	var dir_x := 1.0 if str(w.get("side_label", "左舷")) == "左舷" else -1.0
	var flood: FloodSystem = _host.get("_flood") as FloodSystem
	if flood != null:
		var comp := flood.get_compartment_by_id(int(w.get("compartment_id", -1)))
		if comp != null and not comp.cells.is_empty():
			var sum_x := 0.0
			for cc: Vector2i in comp.cells:
				sum_x += float(cc.x)
			var center_x := (sum_x / float(comp.cells.size()) + 0.5) * cs
			var cell_center_x := (float(cell.x) + 0.5) * cs
			if absf(center_x - cell_center_x) > 4.0:
				dir_x = 1.0 if center_x > cell_center_x else -1.0
	var y_mid := (float(cell.y) + 0.5) * cs
	var start := Vector2((float(cell.x) + 0.5) * cs - dir_x * 8.0, y_mid)
	var tip := start + Vector2(dir_x * 30.0, 0.0)
	draw_line(start, tip, col, 3.0, true)
	draw_line(tip, tip + Vector2(-dir_x * 9.0, -7.0), col, 3.0, true)
	draw_line(tip, tip + Vector2(-dir_x * 9.0, 7.0), col, 3.0, true)
	_last_stats["wave_arrows"] = int(_last_stats["wave_arrows"]) + 1


func _draw_surge_warning(cell: Vector2i, cs: float) -> void:
	var col := Color(0.86, 0.62, 1.0, 0.96)
	_view._draw_dashed_rect(self, _cell_rect(cell, cs).grow(-2.0), col, 2.0, 6.0, 4.0)
	var scale_f := cs / 64.0
	var base := Vector2(float(cell.x) * cs, float(cell.y) * cs)
	var pts := PackedVector2Array([
		base + Vector2(15.0, 8.0) * scale_f,
		base + Vector2(28.0, 20.0) * scale_f,
		base + Vector2(20.0, 25.0) * scale_f,
		base + Vector2(34.0, 42.0) * scale_f,
	])
	draw_polyline(pts, col, 3.0, true)
	_last_stats["surge_bolts"] = int(_last_stats["surge_bolts"]) + 1


func _draw_reef_warning(w: Dictionary, cs: float) -> void:
	var col := Color(0.95, 0.74, 0.46, 0.68)
	var raw_cells: Array = w.get("cells", []) as Array
	var lowest_y := -999999
	for cv: Variant in raw_cells:
		if cv is Vector2i:
			lowest_y = maxi(lowest_y, (cv as Vector2i).y)
	for cv2: Variant in raw_cells:
		if not (cv2 is Vector2i):
			continue
		var c: Vector2i = cv2 as Vector2i
		if c.y != lowest_y:
			continue
		var a := Vector2(float(c.x) * cs + 5.0, float(c.y + 1) * cs - 5.0)
		var b := Vector2(float(c.x + 1) * cs - 5.0, float(c.y + 1) * cs - 5.0)
		_view._draw_dashed_line(self, a, b, col, 2.0, 7.0, 4.0)
		_last_stats["reef_dashes"] = int(_last_stats["reef_dashes"]) + 1


func _draw_command_highlights(cs: float) -> void:
	if not _host.has_method("get_command_highlight_info"):
		return
	var info: Dictionary = _host.call("get_command_highlight_info")
	if info.is_empty() or not bool(info.get("visible", false)):
		return
	var comp_id := int(info.get("compartment_id", -1))
	var flood: FloodSystem = _host.get("_flood") as FloodSystem
	if flood == null or comp_id < 0:
		return
	var comp := flood.get_compartment_by_id(comp_id)
	if comp == null or comp.cells.is_empty():
		return
	var draft := bool(info.get("draft", false))
	var is_power := str(info.get("kind", "")) == "power"
	var col := (Color(0.64, 0.78, 1.0, 0.94) if is_power else Color(1.0, 0.82, 0.28, 0.92)) if draft else (Color(0.56, 0.72, 1.0, 0.92) if is_power else Color(0.36, 0.96, 0.72, 0.92))
	var by_row: Dictionary = {}
	for c: Vector2i in comp.cells:
		if not by_row.has(c.y):
			by_row[c.y] = []
		(by_row[c.y] as Array).append(c.x)
	var rows := by_row.keys()
	rows.sort()
	var topmost_run_rect := Rect2()
	var drawn_rects: Array = []
	for r_var: Variant in rows:
		var y := int(r_var)
		var xs: Array = by_row[y]
		xs.sort()
		var start_x := int(xs[0])
		var prev_x := start_x
		for i: int in range(1, xs.size() + 1):
			var cur_x := int(xs[i]) if i < xs.size() else -999999
			if cur_x != prev_x + 1:
				var r := Rect2(Vector2(float(start_x) * cs + 3.0, float(y) * cs + 3.0), Vector2(float(prev_x - start_x + 1) * cs - 6.0, cs - 6.0))
				_view._draw_dashed_rect(self, r, col, 2.5, 9.0, 5.0)
				drawn_rects.append(r)
				_last_stats["command_runs"] = int(_last_stats["command_runs"]) + 1
				if topmost_run_rect.size.x <= 0.0:
					topmost_run_rect = r
				start_x = cur_x
			prev_x = cur_x
	_last_stats["command_rects"] = drawn_rects
	if topmost_run_rect.size.x > 0.0:
		var label_text := str(info.get("label", ""))
		var font: Font = ThemeDB.fallback_font
		if font != null and label_text != "":
			var pos := Vector2(topmost_run_rect.position.x + 4.0, maxf(14.0, topmost_run_rect.position.y - 4.0))
			draw_string_outline(font, pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, 3, Color(0.02, 0.03, 0.05, 0.95))
			draw_string(font, pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, col)
