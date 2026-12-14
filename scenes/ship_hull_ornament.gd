extends Node2D
## 锚点取含外舷窗的网格包围盒下角。绘制层在所有格子之后，内侧一格承接窗下龙骨。

const UNIT := 64.0
const REACH := 88.0
var bow: Vector2
var stern: Vector2
var bow_texture: Texture2D
var stern_texture: Texture2D
var _camera: CameraRig
var _grid: GridModel
var keel_span: Vector2
var _scale: float
var _wood := {}
var _view: GridView
var sill := Node2D.new()


func setup(camera: CameraRig, grid: GridModel, view: GridView, wood: Dictionary) -> void:
	_camera = camera
	_grid = grid
	_view = view
	_scale = grid.cell_size / UNIT
	z_index = Z_LAYER.HULL_BACK
	add_child(sill)
	sill.z_index = GridView.ART_WALL_PILLAR_Z - z_index
	sill.draw.connect(_draw_sills)
	for tone: String in wood:
		_wood[tone] = Color.html(wood[tone])
	var slots := ConfigLoader.load_dict("res://data/art_manifest.json").get("hull_ornaments", {}) as Dictionary
	bow_texture = _texture(slots.get("hull_bow_ornament", ""))
	stern_texture = _texture(slots.get("hull_stern_ornament", ""))
	_camera.configure({"overview_padding_x": REACH * _scale})
	EventBus.grid_changed.connect(refresh)
	if view._art_backdrop != null:
		view._art_backdrop.visibility_changed.connect(refresh)
	refresh()


func _texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		return null
	return ResourceLoader.load(path, "Texture2D") as Texture2D


func refresh() -> void:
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


# 木框前沿包住窗下角，压在舷窗之上、前浪之下。悬挑时按实际窗格收口。
func base_anchor(is_bow: bool) -> Vector2:
	# bow / stern 保留整船取景边界，实际外饰随底层舷窗移动。
	var x := keel_span.y + _grid.cell_size if is_bow else keel_span.x - _grid.cell_size
	return Vector2(x, bow.y)


func _draw_sills() -> void:
	var row := roundi(bow.y / _grid.cell_size) - 2
	for is_bow: bool in [true, false]:
		var anchor := base_anchor(is_bow)
		var side := 1 if is_bow else -1
		var x := roundi(anchor.x / _grid.cell_size) - int(is_bow)
		if _grid.get_cell_type(Vector2i(x,row)) != GridModel.CellType.WINDOW:
			continue
		sill.draw_set_transform(anchor, 0, Vector2(side,1) * _scale)
		var frame := PackedVector2Array([Vector2(-65,-65),Vector2(-8,-65),Vector2(0,-70),Vector2(0,-122)])
		var strut := PackedVector2Array([Vector2(-1,-96),Vector2(8,-81),Vector2(26,-71)])
		for edge in [frame, strut]:
			sill.draw_polyline(edge, _wood.outline, 10, true)
			sill.draw_polyline(edge, _wood.plank, 7, true)
			sill.draw_polyline(edge, _wood.grain, 2, true)
		sill.draw_polyline([Vector2(-64,-61),Vector2(-8,-61),Vector2(25,-68)], _wood.lacquer, 4, true)
		for p in [Vector2(-53,-65),Vector2(-7,-66),Vector2(0,-92),Vector2(0,-116)]:
			sill.draw_circle(p, 3.4, _wood.outline)
			sill.draw_circle(p, 1.9, _wood.brass)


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


func _draw() -> void:
	if _grid == null:
		return
	for is_bow: bool in [true, false]:
		var anchor := base_anchor(is_bow)
		var texture := bow_texture if is_bow else stern_texture
		draw_set_transform(anchor, 0.0, Vector2(1 if is_bow else -1, 1) * _scale)
		if texture != null:
			# 两张 PNG 均按屏幕朝向绘制，底部预留 20/160 给入水部分。
			draw_set_transform(anchor, 0.0, Vector2.ONE * _scale)
			draw_texture_rect(texture, Rect2(-UNIT if is_bow else -REACH, -140, UNIT+REACH, 160), false)
		else:
			_side(is_bow)
