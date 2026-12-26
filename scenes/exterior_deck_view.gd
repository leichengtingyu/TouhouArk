extends Node2D
## 外部甲板表现：露天顶甲板高清栏杆与和风悬造挑台（缺图回退旧程序化绘制）。
## 只读取 GridModel / M2DeckOps 的纯数据；贴图路径登记在 data/art_manifest.json → exterior_deck。

const WOOD_DARK := Color("4a2d24")
const WOOD_MID := Color("7a4a32")
const WOOD_LIGHT := Color("a56b45")
const ROPE := Color("d9c39a")

## 顶甲板连续木板带高度（占格高比例）：底边严格坐在屋顶顶边线上，不悬空。
const ROOF_BAND_HEIGHT_RATIO: float = 0.22
## 顶甲板护栏高度与端柱内缩、线宽（占格高/像素）。
const ROOF_RAIL_HEIGHT_RATIO: float = 0.56
const ROOF_POST_INSET: float = 4.0
const ROOF_POST_WIDTH: float = 2.6
const ROOF_RAIL_WIDTH: float = 2.2

const ART_MANIFEST_PATH := "res://data/art_manifest.json"
const EXTERIOR_ART_BLOCK := "exterior_deck"
const ART_SLOT_RAILING_TILE := "deck_railing_tile"
const ART_SLOT_RAILING_POST := "deck_railing_post"
const ART_SLOT_CANTILEVER_1 := "cantilever_deck_1cell"
const ART_SLOT_CANTILEVER_2 := "cantilever_deck_2cell"
## 2× 源图：128 像素 = 1 逻辑格宽；159 像素总高，挑板底面下边界在第 80 行。
const ART_CELL_SPAN_PX: float = 128.0
const CANTILEVER_ART_HEIGHT_PX: float = 159.0
const CANTILEVER_BOARD_BOTTOM_PX: float = 80.0

var _grid: GridModel
var _ops: M2DeckOps
var _tex_railing_tile: Texture2D = null
var _tex_railing_post: Texture2D = null
var _default_tex_railing_tile: Texture2D = null
var _default_tex_railing_post: Texture2D = null
var _hull_tier_id: String = "t2_wood"
var _tex_cantilever_1: Texture2D = null
var _tex_cantilever_2: Texture2D = null


func setup(grid: GridModel, ops: M2DeckOps) -> void:
	_grid = grid
	_ops = ops
	z_index = Z_LAYER.SEAM
	_load_exterior_textures()
	if not EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.connect(_on_grid_changed)
	queue_redraw()


func _load_exterior_textures() -> void:
	var manifest: Dictionary = ConfigLoader.load_dict(ART_MANIFEST_PATH)
	var block: Dictionary = manifest.get(EXTERIOR_ART_BLOCK, {}) as Dictionary
	_tex_railing_tile = _load_texture(block.get(ART_SLOT_RAILING_TILE, ""))
	_tex_railing_post = _load_texture(block.get(ART_SLOT_RAILING_POST, ""))
	_default_tex_railing_tile = _tex_railing_tile
	_default_tex_railing_post = _tex_railing_post
	_tex_cantilever_1 = _load_texture(block.get(ART_SLOT_CANTILEVER_1, ""))
	_tex_cantilever_2 = _load_texture(block.get(ART_SLOT_CANTILEVER_2, ""))


## 按船体世代切换屋顶护栏贴图：t2_wood 严格恢复原版护栏瓦片与端柱。
func apply_hull_tier(tier_id: String, tier_system: HullTierSystem) -> void:
	_hull_tier_id = tier_id
	if tier_id == HullTierSystem.FALLBACK_TIER_ID or tier_system == null:
		_tex_railing_tile = _default_tex_railing_tile
		_tex_railing_post = _default_tex_railing_post
	else:
		var tier_tex: Texture2D = tier_system.get_texture(tier_id, "roof_railing")
		if tier_tex != null:
			_tex_railing_tile = tier_tex
			_tex_railing_post = null
		else:
			_tex_railing_tile = _default_tex_railing_tile
			_tex_railing_post = _default_tex_railing_post
	queue_redraw()


func get_railing_texture() -> Texture2D:
	return _tex_railing_tile


func _load_texture(path_value: Variant) -> Texture2D:
	var path := str(path_value)
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		return null
	return ResourceLoader.load(path, "Texture2D") as Texture2D


func _exit_tree() -> void:
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)


func _on_grid_changed() -> void:
	queue_redraw()


func _draw() -> void:
	if _grid == null or _ops == null:
		return
	for run: Dictionary in get_roof_railing_runs():
		_draw_roof_run(run)
	if _tex_cantilever_1 != null and _tex_cantilever_2 != null:
		for segment: Dictionary in get_cantilever_segments():
			_draw_cantilever_segment(segment)
	else:
		for cell: Vector2i in _grid.get_cantilever_cells():
			_draw_cantilever(cell, _grid.cell_to_world_rect(cell))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _tex_cantilever_1 != null and _tex_cantilever_2 != null:
		for segment: Dictionary in get_cantilever_segments():
			if str(segment.get("support_mode", "")) == "cable":
				_draw_cantilever_cable(segment)


## 将顶甲板格按「同行且横向连续」归并为连续屋顶段（每段仅左右两端收立柱、扶手连续一体）。
## 字段契约（post_foot_y / surface_y / post_xs / rail_span / plank_rect）由 test_baton4 锁定。
func get_roof_railing_runs() -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	if _grid == null or _ops == null:
		return runs
	var roof_cells: Array[Vector2i] = _ops.get_roof_cells()
	roof_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	var cs: float = float(_grid.cell_size)
	var index: int = 0
	while index < roof_cells.size():
		var start_cell: Vector2i = roof_cells[index]
		var end_x: int = start_cell.x
		var probe: int = index + 1
		while probe < roof_cells.size() and roof_cells[probe].y == start_cell.y and roof_cells[probe].x == end_x + 1:
			end_x = roof_cells[probe].x
			probe += 1
		var surface_y: float = float(start_cell.y + 1) * cs
		var left_x: float = float(start_cell.x) * cs
		var right_x: float = float(end_x + 1) * cs
		var rail_h: float = cs * ROOF_RAIL_HEIGHT_RATIO
		var rail_y: float = surface_y - rail_h
		var post_left_x: float = left_x + ROOF_POST_INSET
		var post_right_x: float = right_x - ROOF_POST_INSET
		var band_h: float = cs * ROOF_BAND_HEIGHT_RATIO
		runs.append({
			"row": start_cell.y,
			"start_x": start_cell.x,
			"end_x": end_x,
			"cell_count": end_x - start_cell.x + 1,
			"surface_y": surface_y,
			"left_x": left_x,
			"right_x": right_x,
			"post_xs": [post_left_x, post_right_x],
			"post_foot_y": surface_y,
			"rail_y": rail_y,
			"rail_span": Vector2(post_left_x, post_right_x),
			"plank_rect": Rect2(left_x + 1.0, surface_y - band_h, (right_x - left_x) - 2.0, band_h),
		})
		index = probe
	return runs


func _draw_roof_run(run: Dictionary) -> void:
	var use_tier_railing: bool = _hull_tier_id != HullTierSystem.FALLBACK_TIER_ID and _tex_railing_tile != null
	if _tex_railing_tile == null or (not use_tier_railing and _tex_railing_post == null):
		_draw_roof_run_programmatic(run)
		return
	var cs: float = float(_grid.cell_size)
	var left_x: float = float(run["left_x"])
	var right_x: float = float(run["right_x"])
	var surface_y: float = float(run["surface_y"])
	var art_scale: float = cs / ART_CELL_SPAN_PX
	var tile_h: float = 0.0
	var tile_w: float = 0.0
	if use_tier_railing:
		# T1/T3 护栏高度对齐既有 T2 逻辑高度（68 × art_scale），宽度按自然比例换算。
		tile_h = 68.0 * art_scale
		tile_w = tile_h * float(_tex_railing_tile.get_width()) / maxf(float(_tex_railing_tile.get_height()), 1.0)
	else:
		tile_w = float(_tex_railing_tile.get_width()) * art_scale
		tile_h = float(_tex_railing_tile.get_height()) * art_scale
	if tile_w <= 0.0:
		_draw_roof_run_programmatic(run)
		return
	var tier_sink_px: float = 2.5 if use_tier_railing else 0.0
	var tile_top: float = surface_y - tile_h + tier_sink_px
	# 1) 高清栏板：按水平无缝平铺，底行精准落在 surface_y。
	var x: float = left_x
	while x < right_x - 0.01:
		var remain: float = right_x - x
		if remain >= tile_w - 0.01:
			draw_texture_rect(_tex_railing_tile, Rect2(x, tile_top, tile_w, tile_h), false)
			x += tile_w
		else:
			var src_w: float = float(_tex_railing_tile.get_width()) * (remain / tile_w)
			draw_texture_rect_region(_tex_railing_tile, Rect2(x, tile_top, remain, tile_h),
				Rect2(0.0, 0.0, src_w, float(_tex_railing_tile.get_height())))
			break
	# 2) T2 端柱：10×68 → 5 逻辑宽，柱脚与栏板底缘一起坐实 surface_y。
	if _tex_railing_post != null:
		var post_w: float = float(_tex_railing_post.get_width()) * art_scale
		var post_h: float = float(_tex_railing_post.get_height()) * art_scale
		var post_top: float = surface_y - post_h
		var post_xs: Array = run["post_xs"] as Array
		for post_x_var: Variant in post_xs:
			var post_x: float = float(post_x_var)
			draw_texture_rect(_tex_railing_post,
				Rect2(post_x - post_w * 0.5, post_top, post_w, post_h), false)


func _draw_roof_run_programmatic(run: Dictionary) -> void:
	var cs: float = float(_grid.cell_size)
	var left_x: float = float(run["left_x"])
	var right_x: float = float(run["right_x"])
	var surface_y: float = float(run["surface_y"])
	var rail_y: float = float(run["rail_y"])
	var post_xs: Array = run["post_xs"] as Array
	var post_left_x: float = float(post_xs[0])
	var post_right_x: float = float(post_xs[1])
	# 1) 连续木板带：底边坐实屋顶顶边线，只在整段外缘描边，格间仅留细缝，消除“断块巧克力”。
	var plank: Rect2 = run["plank_rect"] as Rect2
	draw_rect(plank, WOOD_MID)
	draw_rect(plank, WOOD_DARK, false, 1.2)
	for x: int in range(int(run["start_x"]) + 1, int(run["end_x"]) + 1):
		var seam_x: float = float(x) * cs
		draw_line(Vector2(seam_x, plank.position.y + 1.0), Vector2(seam_x, plank.end.y - 1.0),
			Color(0.16, 0.09, 0.07, 0.45), 1.0)
	draw_line(Vector2(plank.position.x, plank.position.y + plank.size.y * 0.5),
		Vector2(plank.end.x, plank.position.y + plank.size.y * 0.5), Color(0.95, 0.82, 0.62, 0.20), 1.0)
	# 2) 护栏横扶手：整段连续一体，跨过所有相邻顶甲板格。
	draw_line(Vector2(post_left_x, rail_y), Vector2(post_right_x, rail_y), WOOD_DARK, ROOF_RAIL_WIDTH + 0.8, true)
	draw_line(Vector2(post_left_x, rail_y), Vector2(post_right_x, rail_y), WOOD_LIGHT, ROOF_RAIL_WIDTH * 0.55, true)
	var mid_rail_y: float = lerpf(rail_y, surface_y, 0.55)
	draw_line(Vector2(post_left_x, mid_rail_y), Vector2(post_right_x, mid_rail_y), WOOD_DARK, 1.4, true)
	# 3) 立柱：仅在连续屋顶左右两端收柱，柱脚坐实踩死在屋顶顶边线上（surface_y）。
	for post_x: float in [post_left_x, post_right_x]:
		draw_line(Vector2(post_x, surface_y), Vector2(post_x, rail_y - 2.0), WOOD_DARK, ROOF_POST_WIDTH + 0.8, true)
		draw_line(Vector2(post_x, surface_y), Vector2(post_x, rail_y - 2.0), WOOD_LIGHT, ROOF_POST_WIDTH * 0.45, true)
		draw_circle(Vector2(post_x, rail_y - 2.0), 2.2, WOOD_DARK)


## 归并连续悬挑段：按母墙侧合并为长度 1 或 2 的段，并记录外挑方向 dir（+1 向右 / -1 向左）。
## 每段额外给出贴图绘制矩形、挑板地面线、母墙外缘与外挂包络（供绘制与自检共享同一口径）。
func get_cantilever_segments() -> Array[Dictionary]:
	var segments: Array[Dictionary] = []
	if _grid == null or _ops == null:
		return segments
	var cells: Array[Vector2i] = _grid.get_cantilever_cells()
	if cells.is_empty():
		return segments
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	var cs: float = float(_grid.cell_size)
	var art_scale: float = cs / ART_CELL_SPAN_PX
	var art_height: float = CANTILEVER_ART_HEIGHT_PX * art_scale
	var board_offset: float = CANTILEVER_BOARD_BOTTOM_PX * art_scale
	var hull_bottom_y: float = float(_grid.cell_y(0) + 1) * cs
	var index: int = 0
	while index < cells.size():
		var first: Vector2i = cells[index]
		var row: int = first.y
		var min_x: int = first.x
		var max_x: int = first.x
		var probe: int = index + 1
		while probe < cells.size() and cells[probe].y == row and cells[probe].x == max_x + 1:
			max_x = cells[probe].x
			probe += 1
		var dir: int = _cantilever_run_dir(min_x, max_x, row)
		var is_bridge: bool = _ops.is_cantilever_bridge(Vector2i(min_x, row))
		# 从母墙一侧向外每 2 格切一段（配置上限 2，正常不会切出更碎段）。
		var chunk_min: int = min_x
		if dir < 0:
			# 母墙在右：内端 = max_x，向外递减切块；生成后按 x 升序输出。
			var chunks: Array = []
			var inner: int = max_x
			while inner >= min_x:
				var outer: int = maxi(inner - 1, min_x)
				chunks.append(Vector2i(outer, inner))
				inner = outer - 1
			chunks.reverse()
			for chunk_var: Variant in chunks:
				var chunk: Vector2i = chunk_var
				segments.append(_build_cantilever_segment(row, chunk.x, chunk.y, dir, cs, art_scale,
					art_height, board_offset, hull_bottom_y, is_bridge))
		else:
			var inner_x: int = min_x
			while inner_x <= max_x:
				var end_x: int = mini(inner_x + 1, max_x)
				segments.append(_build_cantilever_segment(row, inner_x, end_x, dir, cs, art_scale,
					art_height, board_offset, hull_bottom_y, is_bridge))
				inner_x = end_x + 1
		index = probe
	return segments


func _build_cantilever_segment(
	row: int, seg_min_x: int, seg_max_x: int, dir: int,
	cs: float, art_scale: float, art_height: float, board_offset: float, hull_bottom_y: float,
	is_bridge: bool = false
) -> Dictionary:
	var length: int = seg_max_x - seg_min_x + 1
	var surface_y: float = float(row + 1) * cs
	var left_x: float = float(seg_min_x) * cs
	var right_x: float = float(seg_max_x + 1) * cs
	var top_y: float = surface_y - board_offset
	var full_brace_bottom_y: float = top_y + art_height
	var support_mode: String = "bridge" if is_bridge else _ops.cantilever_support_mode(Vector2i(seg_min_x if dir > 0 else seg_max_x, row))
	var clipped: bool = is_bridge \
		or support_mode == "cable" \
		or _segment_overlaps_lower_window(seg_min_x, seg_max_x, row) \
		or full_brace_bottom_y > hull_bottom_y + 0.001
	var wall_edge_x: float = right_x if dir < 0 else left_x
	return {
		"row": row,
		"min_x": seg_min_x,
		"max_x": seg_max_x,
		"length": length,
		"dir": dir,
		"cell_count": length,
		"surface_y": surface_y,
		"board_bottom_y": surface_y,
		"origin_y": top_y,
		"left_x": left_x,
		"right_x": right_x,
		"wall_edge_x": wall_edge_x,
		"draw_rect": Rect2(left_x, top_y, float(length) * cs, art_height),
		"full_brace_bottom_y": full_brace_bottom_y,
		"brace_bottom_y": surface_y if clipped else full_brace_bottom_y,
		"brace_clipped": clipped,
		"is_bridge": is_bridge,
		"support_mode": support_mode,
		"cable_drawn": support_mode == "cable",
		"art_key": ART_SLOT_CANTILEVER_2 if length >= 2 else ART_SLOT_CANTILEVER_1,
	}


## 判定连续悬挑段挂在哪一侧母墙：+1 = 船体右侧外挑（母墙在左），-1 = 船体左侧外挑（母墙在右）。
func _cantilever_run_dir(min_x: int, max_x: int, row: int) -> int:
	var dir: int = 1
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(row)
	if deck != null:
		var columns: Array[int] = _ops.get_built_columns(deck.index)
		if not columns.is_empty():
			if max_x < columns.front():
				return -1
			if min_x > columns.back():
				return 1
	# 回退：沿连续段向外探，看哪一端紧邻母墙支撑。
	var left_support: bool = _supports(Vector2i(min_x - 1, row)) or _grid.is_cantilever(Vector2i(min_x - 1, row))
	var right_support: bool = _supports(Vector2i(max_x + 1, row)) or _grid.is_cantilever(Vector2i(max_x + 1, row))
	if left_support and not right_support:
		dir = 1
	elif right_support and not left_support:
		dir = -1
	return dir


## 若悬挑段正下方是同列舷窗格，斜撑下摆会压住下层圆舷窗，绘制时裁去挑板底缘以下部分。
func _segment_overlaps_lower_window(min_x: int, max_x: int, row: int) -> bool:
	for x: int in range(min_x, max_x + 1):
		var below := Vector2i(x, row + 1)
		if _grid.is_in_bounds(below) and _grid.get_cell_type(below) == GridModel.CellType.WINDOW:
			return true
	return false


func _draw_cantilever_segment(segment: Dictionary) -> void:
	var length: int = int(segment["length"])
	var dir: int = int(segment["dir"])
	var texture: Texture2D = _tex_cantilever_2 if length >= 2 else _tex_cantilever_1
	if texture == null:
		return
	var cs: float = float(_grid.cell_size)
	var art_scale: float = cs / ART_CELL_SPAN_PX
	var wall_edge_x: float = float(segment["wall_edge_x"])
	var top_y: float = float(segment["origin_y"])
	var draw_w: float = float(length) * cs
	var art_height: float = CANTILEVER_ART_HEIGHT_PX * art_scale
	var clipped: bool = bool(segment.get("brace_clipped", false))
	# 以母墙外缘为原点；朝左外挑时水平镜像，让壁挂铁件始终紧贴母墙外缘。
	draw_set_transform(Vector2(wall_edge_x, top_y), 0.0, Vector2(float(dir), 1.0))
	if clipped:
		var board_h: float = CANTILEVER_BOARD_BOTTOM_PX * art_scale
		draw_texture_rect_region(texture, Rect2(0.0, 0.0, draw_w, board_h),
			Rect2(0.0, 0.0, float(texture.get_width()), CANTILEVER_BOARD_BOTTOM_PX))
	else:
		draw_texture_rect(texture, Rect2(0.0, 0.0, draw_w, art_height), false)


## 倒金字塔上拉铁索绘制：浮世绘焦墨外描边 + 暗枪灰钢索 + 两端铆钉锚环。
func _draw_cantilever_cable(segment: Dictionary) -> void:
	if _grid == null or _ops == null:
		return
	var cs: float = float(_grid.cell_size)
	var row: int = int(segment["row"])
	var dir: int = int(segment["dir"])
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(row)
	if deck == null:
		return
	var outer_x: float = (float(segment["right_x"]) - cs * 0.14) if dir > 0 else (float(segment["left_x"]) + cs * 0.14)
	var beam_y: float = float(segment["surface_y"]) - cs * 0.10
	var upper_bottom_y: float = float(deck.floor_row - 1) * cs
	var cell_x: int = int(segment["min_x"]) if dir > 0 else int(segment["max_x"])
	var anchor_col: int = cell_x
	if deck.index + 1 < _ops.get_decks().size():
		if _ops.has_built_column(deck.index + 1, cell_x + dir):
			anchor_col = cell_x + dir
		elif _ops.has_built_column(deck.index + 1, cell_x):
			anchor_col = cell_x
	var anchor_x: float = (float(anchor_col) + (0.18 if dir > 0 else 0.82)) * cs
	var p_from := Vector2(outer_x, beam_y)
	var p_to := Vector2(anchor_x, upper_bottom_y)
	var ink := Color("#1c1714")
	var steel := Color("#5c656e")
	var hi := Color("#8e98a3")
	draw_line(p_from, p_to, ink, 4.0, true)
	draw_line(p_from, p_to, steel, 2.2, true)
	draw_line(p_from + Vector2(0.0, -0.5), p_to + Vector2(0.0, -0.5), hi, 0.8, true)
	for pt: Vector2 in [p_from, p_to]:
		draw_circle(pt, 3.4, ink)
		draw_circle(pt, 2.0, steel)
		draw_circle(pt, 0.9, hi)


func _draw_cantilever(cell: Vector2i, rect: Rect2) -> void:
	var base_y: float = rect.position.y + rect.size.y * 0.78
	var base_h: float = rect.size.y * 0.14
	var beam := Rect2(rect.position.x + 1.0, base_y, rect.size.x - 2.0, base_h)
	draw_rect(beam, WOOD_MID)
	draw_rect(beam, WOOD_DARK, false, 1.2)
	# 简支廊桥仅绘制水平栈桥与护栏，不向下伸出斜撑。
	if _ops.is_cantilever_bridge(cell):
		var rail_top: float = rect.position.y + rect.size.y * 0.36
		draw_line(Vector2(rect.position.x + 2.0, rail_top), Vector2(rect.end.x - 2.0, rail_top),
			WOOD_DARK, 2.0, true)
		draw_line(Vector2(rect.position.x + 2.0, rail_top), Vector2(rect.end.x - 2.0, rail_top),
			WOOD_LIGHT, 1.1, true)
		draw_line(Vector2(rect.position.x + 2.0, rail_top + rect.size.y * 0.16),
			Vector2(rect.end.x - 2.0, rail_top + rect.size.y * 0.16), ROPE, 1.0, true)
		return
	# 判断外侧方向，绘制斜撑与栏杆。
	var left_cell := cell + Vector2i.LEFT
	var right_cell := cell + Vector2i.RIGHT
	var inner_left: bool = _supports(left_cell) or _grid.is_cantilever(left_cell)
	var inner_right: bool = _supports(right_cell) or _grid.is_cantilever(right_cell)
	var outer_dir: int = 1 if (inner_left and not inner_right) else (-1 if (inner_right and not inner_left) else 1)
	var outer_x: float = rect.end.x - 4.0 if outer_dir > 0 else rect.position.x + 4.0
	var inner_x: float = rect.position.x + 4.0 if outer_dir > 0 else rect.end.x - 4.0
	draw_line(Vector2(inner_x, base_y), Vector2(outer_x, rect.position.y + rect.size.y * 0.42),
		WOOD_DARK, 2.0, true)
	draw_line(Vector2(inner_x, base_y - base_h * 0.2), Vector2(outer_x, rect.position.y + rect.size.y * 0.42),
		Color(0.86, 0.62, 0.40, 0.55), 1.0, true)
	# 外侧立柱与简洁木栏杆。
	var post_top: float = rect.position.y + rect.size.y * 0.30
	draw_line(Vector2(outer_x, base_y), Vector2(outer_x, post_top), WOOD_DARK, 2.0, true)
	draw_line(Vector2(inner_x, post_top + rect.size.y * 0.10), Vector2(outer_x, post_top),
		WOOD_LIGHT, 1.6, true)
	draw_line(Vector2(inner_x, post_top + rect.size.y * 0.20), Vector2(outer_x, post_top + rect.size.y * 0.10),
		ROPE, 1.0, true)


func _supports(cell: Vector2i) -> bool:
	if _ops.is_roof_cell(cell):
		return true
	if _grid.has_cabin(cell):
		return true
	return false