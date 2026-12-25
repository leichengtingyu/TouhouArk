extends Node2D
## 锚点取含外舷窗的网格包围盒下角。绘制层在所有格子之后，内侧一格承接窗下龙骨。

const UNIT := 64.0
## 总览取景留白与海面漂浮物间距（1× 逻辑像素）。贴图绘制宽度不再由它决定（改按自然宽高比）。
## 新版外挂实际外伸量更大（船尾 171 / 船头 193），超出此留白；为保持既定总览缩放不在此放大。
const REACH := 88.0
## 左侧船尾弧形木壳内侧边缘向主船舱中轴方向微移的像素（压进 1 楼最左深棕外墙竖边框背后，消除透光竖缝）。
const STERN_INNER_TUCK_PX := 4.0
## 外挂绘制高度：上沿 140 + 底龙骨厚，底缘与龙骨底缘（龙骨顶 + KEEL_HEIGHT）齐平，消除船尾 12px / 船头 4px 台阶。
const ORNAMENT_TOP := 140.0
const ORNAMENT_HEIGHT := 140.0 + CabinEdgesView.KEEL_HEIGHT
## 红白吃水刻度：整体略微上移并向船腹内收，逐段用船壳贴图 alpha 轮廓做边界约束。
## 间距按新版船壳收窄：船头红舷缘占局部 y -70.5 ~ -52.5，9 段须全部落在舷缘下方的木板上。
const DRAFT_MARK_COUNT := 9
const DRAFT_MARK_TOP_Y := -2.0
const DRAFT_MARK_STEP := 5.5
const DRAFT_MARK_BOW_X := 17.0
const DRAFT_MARK_STERN_X := -36.0
const DRAFT_MARK_SAMPLES := 5
const DRAFT_MARK_LONG_DEFAULT := 7.5
const DRAFT_MARK_SHORT_DEFAULT := 4.8
const DRAFT_MARK_OUTLINE_DEFAULT := 3.6
const DRAFT_MARK_COLOR_DEFAULT := 2.0
var bow: Vector2
var stern: Vector2
var bow_texture: Texture2D
var stern_texture: Texture2D
var _default_bow_texture: Texture2D
var _default_stern_texture: Texture2D
var _hull_tier_id: String = "t2_wood"
var _camera: CameraRig
var _grid: GridModel
var keel_span: Vector2
var _scale: float
var _wood := {}
var _view: GridView
var _hull_alpha_images: Dictionary = {}
var _draft_long: float = DRAFT_MARK_LONG_DEFAULT
var _draft_short: float = DRAFT_MARK_SHORT_DEFAULT
var _draft_outline: float = DRAFT_MARK_OUTLINE_DEFAULT
var _draft_color: float = DRAFT_MARK_COLOR_DEFAULT
var _draft_white: Color = Color("e3d0a6")
var _draft_red: Color = Color("b64a37")
var sill := Node2D.new()
var marks := Node2D.new()


func setup(camera: CameraRig, grid: GridModel, view: GridView, wood: Dictionary, draft_marks: Dictionary = {}) -> void:
	_camera = camera
	_grid = grid
	_view = view
	_scale = grid.cell_size / UNIT
	z_index = Z_LAYER.HULL_BACK
	add_child(sill)
	sill.z_index = GridView.ART_WALL_PILLAR_Z - z_index
	sill.draw.connect(_draw_sills)
	add_child(marks)
	marks.z_index = Z_LAYER.HULL_FORE - z_index
	marks.draw.connect(_draw_draft_marks)
	for tone: String in wood:
		_wood[tone] = Color.html(wood[tone])
	_draft_long = maxf(float(draft_marks.get("long", DRAFT_MARK_LONG_DEFAULT)), 1.0)
	_draft_short = maxf(float(draft_marks.get("short", DRAFT_MARK_SHORT_DEFAULT)), 1.0)
	_draft_outline = maxf(float(draft_marks.get("outline_width", DRAFT_MARK_OUTLINE_DEFAULT)), 0.5)
	_draft_color = maxf(float(draft_marks.get("color_width", DRAFT_MARK_COLOR_DEFAULT)), 0.5)
	var white_value: Variant = _wood.get("draft_white", _draft_white)
	if white_value is Color:
		_draft_white = white_value
	var red_value: Variant = _wood.get("draft_red", _draft_red)
	if red_value is Color:
		_draft_red = red_value
	var slots := ConfigLoader.load_dict("res://data/art_manifest.json").get("hull_ornaments", {}) as Dictionary
	bow_texture = _texture(slots.get("hull_bow_ornament", ""))
	stern_texture = _texture(slots.get("hull_stern_ornament", ""))
	_default_bow_texture = bow_texture
	_default_stern_texture = stern_texture
	_cache_hull_alpha(true, bow_texture)
	_cache_hull_alpha(false, stern_texture)
	EventBus.grid_changed.connect(refresh)
	if view._art_backdrop != null:
		view._art_backdrop.visibility_changed.connect(refresh)
	refresh()


## T1/T3 船头船尾源图朝向与原版 T2 相反（源图船头朝左、船尾朝右），绘制与轮廓采样均需水平镜像。
func should_flip_ornaments() -> bool:
	return _hull_tier_id != HullTierSystem.FALLBACK_TIER_ID


## 按船体世代切换船头/船尾贴图：t2_wood 严格恢复原版外饰贴图。
func apply_hull_tier(tier_id: String, tier_system: HullTierSystem) -> void:
	_hull_tier_id = tier_id
	if tier_id == HullTierSystem.FALLBACK_TIER_ID or tier_system == null:
		bow_texture = _default_bow_texture
		stern_texture = _default_stern_texture
	else:
		var new_bow: Texture2D = tier_system.get_texture(tier_id, "bow")
		var new_stern: Texture2D = tier_system.get_texture(tier_id, "stern")
		bow_texture = new_bow if new_bow != null else _default_bow_texture
		stern_texture = new_stern if new_stern != null else _default_stern_texture
	_hull_alpha_images.clear()
	_cache_hull_alpha(true, bow_texture)
	_cache_hull_alpha(false, stern_texture)
	refresh()


## 船首/船尾外挂相对船体包围盒的真实左右外伸量（世界像素）。
func get_ornament_overhang() -> Vector2:
	if _camera == null or _grid == null:
		return Vector2.ZERO
	var bounds: Rect2 = _camera.compute_hull_world_bounds()
	var stern_rect: Rect2 = get_hull_ornament_draw_rect(false)
	var bow_rect: Rect2 = get_hull_ornament_draw_rect(true)
	return Vector2(
		maxf(0.0, bounds.position.x - stern_rect.position.x),
		maxf(0.0, bow_rect.end.x - bounds.end.x)
	)


## 向相机同步两段式取景参数：基础留白 + 外挂外伸量 + 视口边缘最小留白 8px。
func _sync_camera_framing() -> void:
	if _camera == null:
		return
	var overhang: Vector2 = get_ornament_overhang()
	_camera.configure({
		"overview_padding_x": REACH * _scale,
		"ornament_overhang_left": overhang.x,
		"ornament_overhang_right": overhang.y,
		"viewport_edge_margin": 8.0,
	})


func _texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		return null
	return ResourceLoader.load(path, "Texture2D") as Texture2D


func _cache_hull_alpha(is_bow: bool, texture: Texture2D) -> void:
	if texture == null:
		return
	var image: Image = texture.get_image()
	if image != null and not image.is_empty():
		var cached: Image = image.duplicate() as Image
		if should_flip_ornaments():
			cached.flip_x()
		_hull_alpha_images[is_bow] = cached


## 外挂贴图按绘制高度等比换算的 1× 逻辑宽度；缺图回退到程序化木壳时沿用旧占位宽度。
func _ornament_width(is_bow: bool) -> float:
	var texture: Texture2D = bow_texture if is_bow else stern_texture
	if texture == null or texture.get_height() <= 0:
		return UNIT + REACH
	return ORNAMENT_HEIGHT * float(texture.get_width()) / float(texture.get_height())


## 船首/船尾外饰贴图的 64px 局部绘制矩形：高度恒为上沿 140 + 龙骨厚，宽度随贴图自然宽高比。
## 接缝侧固定不动（船尾右缘恒在锚点 +UNIT、船头左缘恒在锚点 -UNIT），多出的宽度向船外延伸，不压扁贴图。
func _ornament_local_rect(is_bow: bool) -> Rect2:
	var width := _ornament_width(is_bow)
	return Rect2(-UNIT if is_bow else UNIT - width, -ORNAMENT_TOP, width, ORNAMENT_HEIGHT)


## 外饰贴图绘制原点相对刻度锚点的局部偏移（船尾向右内收数像素）。
func _ornament_local_offset(is_bow: bool) -> Vector2:
	return Vector2(0.0 if is_bow else STERN_INNER_TUCK_PX, 0.0)


## 将吃水刻度的 64px 局部坐标（相对 base_anchor）映射为船壳贴图归一化 UV。
## 同一逻辑世界坐标在 1×/2× 贴图下得到相同 UV，再乘以实际贴图尺寸即得采样像素。
func get_draft_mark_uv(is_bow: bool, local_point: Vector2) -> Vector2:
	var rect := _ornament_local_rect(is_bow)
	var hull_local := local_point - _ornament_local_offset(is_bow)
	return (hull_local - rect.position) / rect.size


## 将吃水刻度局部坐标映射为实际贴图像素坐标。
func get_draft_mark_source_pixel(is_bow: bool, local_point: Vector2, texture_size: Vector2) -> Vector2:
	return get_draft_mark_uv(is_bow, local_point) * texture_size


## 将 64px 局部坐标映射到船首/船尾贴图并采样 alpha；缺图时不做硬裁切。
func is_draft_mark_inside_hull(is_bow: bool, local_point: Vector2) -> bool:
	var image: Image = _hull_alpha_images.get(is_bow, null) as Image
	if image == null:
		return true
	var source := get_draft_mark_source_pixel(
		is_bow, local_point, Vector2(image.get_width(), image.get_height()))
	var px: int = int(floor(source.x))
	var py: int = int(floor(source.y))
	if px < 0 or py < 0 or px >= image.get_width() or py >= image.get_height():
		return false
	return image.get_pixel(px, py).a > 0.10


func _mark_segment_inside_hull(is_bow: bool, a: Vector2, b: Vector2) -> bool:
	for i: int in DRAFT_MARK_SAMPLES:
		var t: float = float(i) / float(maxi(DRAFT_MARK_SAMPLES - 1, 1))
		if not is_draft_mark_inside_hull(is_bow, a.lerp(b, t)):
			return false
	return true


## 当前吃水刻度的长度、线宽与红白色值（自检用）。
func get_draft_mark_metrics() -> Dictionary:
	return {
		"long": _draft_long, "short": _draft_short,
		"outline_width": _draft_outline, "color_width": _draft_color,
		"white": _draft_white, "red": _draft_red,
	}


## 当前两侧吃水刻度的每条候选线段（自检用），含是否完整落于船壳轮廓内。
func get_draft_mark_segments() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for is_bow: bool in [true, false]:
		var x: float = DRAFT_MARK_BOW_X if is_bow else DRAFT_MARK_STERN_X
		var side: float = 1.0 if is_bow else -1.0
		for i: int in DRAFT_MARK_COUNT:
			var y: float = DRAFT_MARK_TOP_Y - float(i) * DRAFT_MARK_STEP
			var a := Vector2(x + side * (float(i) - 4.0) * 1.2, y)
			var b := a + Vector2(_draft_long if i % 2 == 0 else _draft_short, -0.8)
			result.append({
				"bow": is_bow, "index": i, "a": a, "b": b,
				"inside": _mark_segment_inside_hull(is_bow, a, b),
			})
	return result


func refresh() -> void:
	if _view == null or _camera == null or _grid == null:
		return
	visible = not _view.is_art_whitebox_mode()
	var bounds := _camera.compute_hull_world_bounds()
	bow = bounds.end
	stern = Vector2(bounds.position.x, bounds.end.y)
	# 上层可横向悬挑，底层并不一定一直延伸至最远的舷窗。
	var row := roundi(bow.y / _grid.cell_size) - 1
	keel_span = Vector2(bow.x, stern.x)
	for x in _grid.width:
		if _grid.get_cell_type(Vector2i(x, row)) != GridModel.CellType.VOID:
			keel_span.x = minf(keel_span.x, x * _grid.cell_size)
			keel_span.y = maxf(keel_span.y, (x + 1) * _grid.cell_size)
	queue_redraw()
	sill.queue_redraw()
	marks.queue_redraw()
	_sync_camera_framing()


func _draw_draft_marks() -> void:
	for is_bow in [true, false]:
		var anchor := base_anchor(is_bow)
		marks.draw_set_transform(anchor, 0.0, Vector2.ONE * _scale)
		var x := DRAFT_MARK_BOW_X if is_bow else DRAFT_MARK_STERN_X
		var side := 1.0 if is_bow else -1.0
		for i in DRAFT_MARK_COUNT:
			var y := DRAFT_MARK_TOP_Y - float(i) * DRAFT_MARK_STEP
			var a := Vector2(x + side * (i - 4) * 1.2, y)
			var b := a + Vector2(_draft_long if i % 2 == 0 else _draft_short, -0.8)
			if not _mark_segment_inside_hull(is_bow, a, b):
				continue
			marks.draw_line(a, b, _wood.outline, _draft_outline, true)
			marks.draw_line(a, b, _draft_white if i % 2 == 0 else _draft_red, _draft_color, true)

	marks.draw_set_transform(Vector2.ZERO)


# 木框前沿包住窗下角，压在舷窗之上、前浪之下。悬挑时按实际窗格收口。
func base_anchor(is_bow: bool) -> Vector2:
	# bow / stern 保留整船取景边界，实际外饰随底层舷窗移动。
	var x := keel_span.y + _grid.cell_size if is_bow else keel_span.x - _grid.cell_size
	return Vector2(x, bow.y)


## 1F 外凸侧窗下方斜角托架分世代配色（T2 严格保持原版 _wood 配色一像素不变）。
func get_sill_palette(tier_id: String = "") -> Dictionary:
	var target: String = tier_id if not tier_id.is_empty() else _hull_tier_id
	match target:
		"t1_raft":
			return {
				"outline": Color("#2B1D14"),
				"main": Color("#6D543C"),
				"highlight": Color("#997A58"),
				"under": Color("#4E3A28"),
				"nail": Color("#997A58"),
			}
		"t3_ironclad":
			return {
				"outline": Color("#1A1D21"),
				"main": Color("#3F454C"),
				"highlight": Color("#7C848E"),
				"under": Color("#2B3036"),
				"nail": Color("#7C848E"),
			}
		_:
			var base_outline: Color = _wood.get("outline", Color("1c120d")) as Color
			var base_shadow: Color = _wood.get("shadow", Color("3e2618")) as Color
			var base_grain: Color = _wood.get("grain", Color("7a4f31")) as Color
			var base_brass: Color = _wood.get("brass", Color("c99642")) as Color
			return {
				"outline": base_outline,
				"main": base_shadow,
				"highlight": base_grain,
				"under": base_shadow,
				"nail": base_brass.darkened(0.45),
			}


const T3_BOW_PEDESTAL_RECT := Rect2(-UNIT, -UNIT, UNIT, 36.0)
const T3_BOW_STRUT_POINTS := [Vector2(-1, -96), Vector2(10, -76), Vector2(26, -54)]


## 1F 侧窗托架绘制模式：t1_raft / t2_wood / t3_ironclad 均使用 L 形框 + 斜撑（T3 右舷加长斜撑并配背后承重基座）。
func get_sill_mode(tier_id: String = "") -> String:
	var target: String = tier_id if not tier_id.is_empty() else _hull_tier_id
	return "t3_bow_pedestal_strut" if target == "t3_ironclad" else "l_frame_strut"


func get_t3_bow_pedestal_rect() -> Rect2:
	return T3_BOW_PEDESTAL_RECT


func get_t3_strut_end_y(is_bow: bool) -> float:
	if is_bow:
		return (T3_BOW_STRUT_POINTS[2] as Vector2).y
	return -71.0


func _draw_t3_bow_pedestal(anchor: Vector2) -> void:
	if _hull_tier_id != "t3_ironclad" or _grid == null:
		return
	var row := roundi(bow.y / _grid.cell_size) - 2
	var cell_x := roundi(anchor.x / _grid.cell_size) - 1
	if _grid.get_cell_type(Vector2i(cell_x, row)) != GridModel.CellType.WINDOW:
		return
	var pal: Dictionary = get_sill_palette("t3_ironclad")
	var col_outline: Color = pal["outline"] as Color
	var col_main: Color = pal["main"] as Color
	var col_highlight: Color = pal["highlight"] as Color
	var col_nail: Color = pal["nail"] as Color
	var ped: Rect2 = T3_BOW_PEDESTAL_RECT
	draw_set_transform(anchor, 0.0, Vector2.ONE * _scale)
	# 焦墨外框 + 暗枪灰重甲主体，底端插入右舷船壳贴图背后以 100% 消除悬空缝。
	draw_rect(ped, col_outline)
	draw_rect(Rect2(ped.position.x + 2.0, ped.position.y, ped.size.x - 4.0, ped.size.y), col_main)
	# 顶部接缝细高光线
	draw_line(
		Vector2(ped.position.x + 2.0, ped.position.y + 1.5),
		Vector2(ped.end.x - 2.0, ped.position.y + 1.5),
		col_highlight, 1.0, true
	)
	# 竖向加强筋
	for rib_x: float in [-48.0, -32.0, -16.0]:
		draw_line(Vector2(rib_x, ped.position.y + 2.0), Vector2(rib_x, ped.end.y), col_outline, 2.0, true)
		draw_line(Vector2(rib_x + 1.2, ped.position.y + 2.0), Vector2(rib_x + 1.2, ped.end.y), col_highlight, 0.9, true)
	# 顶部铆钉
	for rx: float in [-56.0, -40.0, -24.0, -8.0]:
		var rp := Vector2(rx, ped.position.y + 6.0)
		draw_circle(rp, 1.8, col_outline)
		draw_circle(rp, 0.9, col_nail)
	draw_set_transform(Vector2.ZERO)


func _draw_sills() -> void:
	var row := roundi(bow.y / _grid.cell_size) - 2
	var pal: Dictionary = get_sill_palette()
	var col_outline: Color = pal["outline"] as Color
	var col_main: Color = pal["main"] as Color
	var col_highlight: Color = pal["highlight"] as Color
	var col_under: Color = pal["under"] as Color
	var col_nail: Color = pal["nail"] as Color
	for is_bow: bool in [true, false]:
		var anchor := base_anchor(is_bow)
		var side := 1 if is_bow else -1
		sill.draw_set_transform(anchor, 0, Vector2(side, 1) * _scale)
		var x := roundi(anchor.x / _grid.cell_size) - int(is_bow)
		if _grid.get_cell_type(Vector2i(x,row)) != GridModel.CellType.WINDOW:
			continue
		var frame := PackedVector2Array([Vector2(-65,-65),Vector2(-8,-65),Vector2(0,-70),Vector2(0,-122)])
		var extend_t3_bow: bool = _hull_tier_id == "t3_ironclad" and is_bow
		var strut := PackedVector2Array(T3_BOW_STRUT_POINTS) if extend_t3_bow else PackedVector2Array([Vector2(-1,-96),Vector2(8,-81),Vector2(26,-71)])
		for edge in [frame, strut]:
			sill.draw_polyline(edge, col_outline, 6, true)
			sill.draw_polyline(edge, col_main, 4, true)
			sill.draw_polyline(edge, col_highlight, 1, true)
		# 暗木/铁板细线替代原橙红漆线，避免与高清朱红舷缘形成双重红条。
		var under_end_y: float = -52.0 if extend_t3_bow else -68.0
		sill.draw_polyline([Vector2(-64,-61),Vector2(-8,-61),Vector2(25, under_end_y)], col_under, 1.4, true)
		for p in [Vector2(-53,-65),Vector2(-7,-66),Vector2(0,-92),Vector2(0,-116)]:
			sill.draw_circle(p, 2.4, col_outline)
			sill.draw_circle(p, 1.2, col_nail)


func _stroke(points: PackedVector2Array, color: Color, width: float) -> void:
	draw_polyline(points, color, width, true)


func _plank(points: PackedVector2Array, fill: Color, width := 3.0) -> void:
	draw_colored_polygon(points, fill)
	points.append(points[0])
	_stroke(points, _wood.outline, width)


func _pin(p: Vector2) -> void:
	draw_circle(p, 3.5, _wood.outline)
	draw_circle(p, 2.1, _wood.brass)


func _side(is_bow: bool) -> void:
	# 内侧压进龙骨两像素，避免缩放后露出背景。
	draw_rect(Rect2(-UNIT-2,-UNIT,5,UNIT), _wood.plank)
	var tip := Vector2(83, -106) if is_bow else Vector2(44, -91)
	var shoulder := Vector2(54, -48) if is_bow else Vector2(35, -48)
	_plank([Vector2(-19,-121),Vector2(0,-125),Vector2(6,-98),Vector2(15,-81),
		Vector2(32,-70),Vector2(2,-51),Vector2(-22,-53)], _wood.shadow)
	var rail := PackedVector2Array([Vector2(-64,-64), Vector2(0,-64), Vector2(25,-70), tip])
	_plank([Vector2(-64,0), Vector2(-64,-64), Vector2(0,-64), Vector2(25,-70), tip,
		shoulder, Vector2(26,-17), Vector2(-9,-3), Vector2(-35,0)], _wood.plank)
	_plank([Vector2(-64,0), Vector2(-64,-12), Vector2(-12,-16), Vector2(20,-28), shoulder,
		Vector2(26,-17), Vector2(-9,-3), Vector2(-35,0)], _wood.shadow, 2.0)
	for i in 3:
		var y := -49.0 + i * 13.0
		var seam := PackedVector2Array([Vector2(-64,y), Vector2(-29,y-1),
			Vector2(2,y-5), Vector2(25-i*4,y-13)])
		_stroke(seam, _wood.shadow, 2.0)
		_stroke([Vector2(-60,y-4), Vector2(-49,y-3), Vector2(-16+i*7,y-6)], _wood.grain, 1.5)
		_pin(Vector2(-10,y-9))
	_stroke(rail, _wood.outline, 9.0)
	_stroke(rail, _wood.lacquer, 5.0)
	_stroke(rail, _wood.brass, 1.5)
	if is_bow:
		_stroke([Vector2(-5,-11), Vector2(23,-23), Vector2(49,-50), Vector2(78,-100)], _wood.grain, 3.0)
		_stroke([Vector2(53,-87), Vector2(65,-80)], _wood.outline, 9.0)
		_stroke([Vector2(53,-87), Vector2(65,-80)], _wood.brass, 5.0)
		_pin(Vector2(36,-62))
	else:
		# 斜插木舵，舵杆上端有两道箍，叶片末端入水。
		_plank([Vector2(46,-49), Vector2(70,-54), Vector2(83,12), Vector2(62,19)], _wood.shadow)
		_stroke([Vector2(60,-44), Vector2(72,6)], _wood.grain, 2.0)
		_stroke([Vector2(24,-128), Vector2(59,10)], _wood.outline, 14.0)
		_stroke([Vector2(24,-128), Vector2(59,10)], _wood.plank, 8.0)
		_stroke([Vector2(22,-126), Vector2(54,2)], _wood.grain, 2.0)
		for p: Vector2 in [Vector2(27,-115), Vector2(30,-105), Vector2(45,-46)]:
			_stroke([p + Vector2(-8,2), p + Vector2(8,-2)], _wood.brass, 4.0)
		_plank([Vector2(12,-48), Vector2(51,-53), Vector2(53,-43), Vector2(12,-37)], _wood.lacquer)
		_pin(Vector2(20,-43))
		_pin(Vector2(45,-47))


## 外饰实际绘制原点（船尾向主船舱中轴方向微移数像素，压在深棕外墙竖边框背后）。
func _ornament_origin(is_bow: bool, anchor: Vector2) -> Vector2:
	return anchor + Vector2(0.0 if is_bow else STERN_INNER_TUCK_PX * _scale, 0.0)


## 船首/船尾外饰贴图当前世界绘制矩形（自检用；无论是否水平翻转，包围盒严格重合）。
func get_hull_ornament_draw_rect(is_bow: bool) -> Rect2:
	var origin: Vector2 = _ornament_origin(is_bow, base_anchor(is_bow))
	var local: Rect2 = _ornament_local_rect(is_bow)
	return Rect2(origin + local.position * _scale, local.size * _scale)


## 返回实际绘制变换后的世界包围盒（用于测试校验翻转不会导致贴图偏飞出船舱）。
func get_rendered_ornament_world_rect(is_bow: bool) -> Rect2:
	var origin: Vector2 = _ornament_origin(is_bow, base_anchor(is_bow))
	var local: Rect2 = _ornament_local_rect(is_bow)
	if should_flip_ornaments():
		var center: Vector2 = origin + (local.position + local.size * 0.5) * _scale
		var xform := Transform2D(0.0, Vector2(-_scale, _scale), 0.0, center)
		var r := Rect2(-local.size * 0.5, local.size)
		var p0: Vector2 = xform * r.position
		var p1: Vector2 = xform * r.end
		return Rect2(Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)), Vector2(absf(p1.x - p0.x), absf(p1.y - p0.y)))
	return get_hull_ornament_draw_rect(is_bow)


func _draw() -> void:
	if _grid == null:
		return
	for is_bow: bool in [true, false]:
		var anchor := _ornament_origin(is_bow, base_anchor(is_bow))
		if is_bow:
			_draw_t3_bow_pedestal(anchor)
		var texture := bow_texture if is_bow else stern_texture
		if texture != null:
			# 两张 PNG 均按屏幕朝向绘制，底缘落在龙骨底缘；船尾内侧贴进外墙立柱背后。
			# T1/T3 源图朝向与 T2 相反：以 rect 中心为枢轴原地水平镜像，包围盒与原 rect 100% 重合。
			var rect: Rect2 = _ornament_local_rect(is_bow)
			if should_flip_ornaments():
				var center: Vector2 = anchor + (rect.position + rect.size * 0.5) * _scale
				draw_set_transform(center, 0.0, Vector2(-_scale, _scale))
				draw_texture_rect(texture, Rect2(-rect.size * 0.5, rect.size), false)
			else:
				draw_set_transform(anchor, 0.0, Vector2.ONE * _scale)
				draw_texture_rect(texture, rect, false)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_set_transform(anchor, 0.0, Vector2(1 if is_bow else -1, 1) * _scale)
			_side(is_bow)
			draw_set_transform(Vector2.ZERO)
