extends Node2D
const NightMix = preload("res://core/night_mix.gd")
## 按卡片的图案名绘制。所有坐标以局部图案画布为准，跨舱图案拉到真实层距。
const INK := Color("241e29")
const PAPER := Color("ffedbb")
const GOLD := Color("edb954")
var paint: Color
var motif: String
var extent: Vector2
var texture: Texture2D
var _card: BlockDefinition = null
var _default_texture: Texture2D = null
var _flip_h: bool = false
var _stretch_center := false
var _art_contrast: float = 1.0
var _night_mix: float = 0.0
var _portal: GridModel.Occupant
var _portal_open := false
var glow: Dictionary
var phase := 0.0
var contours: Array[PackedVector2Array] = []
static var slots := ConfigLoader.load_dict("res://data/art_manifest.json").get("general_furniture", {}) as Dictionary


func setup(card: BlockDefinition, box: Rect2, crosses_decks: bool) -> void:
	_card = card
	motif = card.motif
	paint = card.color
	var path: String = slots.get(card.art_key, "")
	if path != "" and ResourceLoader.exists(path, "Texture2D"):
		texture = load(path)
	elif card.art_key != "":
		texture = BlockVisual._get_art_library().get_texture(card.art_key)
	_default_texture = texture
	# 挂件留在格子上沿，不遮挡贴底的机械与行走区域。
	glow = card.outline_glow
	set_process(glow.get("pulse", false))
	if card.wall_mounted and not card.full_cell_art:
		if texture != null:
			var tex_size := texture.get_size()
			if tex_size.x > 0.0 and tex_size.y > 0.0:
				var max_box := box.size * Vector2(0.88, 0.88)
				var fit := minf(max_box.x / tex_size.x, max_box.y / tex_size.y)
				var fitted := tex_size * fit
				box.position += Vector2((box.size.x - fitted.x) * 0.5, box.size.y * 0.04)
				box.size = fitted
		else:
			box.position += box.size * Vector2(0.13, 0.08)
			box.size *= Vector2(0.74, 0.38)
	box.position.x += box.size.x * (1.0 - card.art_width_ratio) * 0.5
	box.size.x *= card.art_width_ratio
	if card.structure_back and card.art_width_ratio < 1.0:
		box.position.y -= CabinEdgesView.FLOOR_SURFACE_INSET
	_art_contrast = card.art_contrast
	# 保留原有 art_contrast（如 keel_pillar_1x2 的 0.88），夜间融色由 NightMix 共享材质在同材质上叠加。
	set_night_mix(0.0)
	_stretch_center = crosses_decks and texture != null and not is_equal_approx(
		texture.get_size().aspect(), box.size.aspect())
	z_index = Z_LAYER.STRUCTURE_BACK if card.structure_back else Z_LAYER.FURNITURE
	position = box.position
	extent = box.size
	if texture and not glow.is_empty():
		# 只在实例初始化时提取可见轮廓。呼吸帧复用路径，不逐帧读取贴图。
		var mask := BitMap.new()
		mask.create_from_image_alpha(texture.get_image(), 0.3)
		var ratio := extent / Vector2(mask.get_size())
		for polygon in mask.opaque_to_polygons(Rect2i(Vector2i.ZERO, mask.get_size()), 1.0):
			if polygon.size() < 3:
				continue
			var outline := PackedVector2Array()
			for p in polygon:
				outline.append(p * ratio)
			outline.append(outline[0])
			contours.append(outline)


## 夜间分层融色：在同材质上保留 contrast 并叠加 night_mix（0.0 = 旁路，仅保留 contrast 效果）。
func set_night_mix(mix_level: float) -> void:
	_night_mix = clampf(mix_level, 0.0, 1.0)
	material = NightMix.get_material(_art_contrast, _night_mix)


func get_art_contrast() -> float:
	return _art_contrast


func get_night_mix() -> float:
	return _night_mix


func get_applied_contrast() -> float:
	var mat: Material = material
	if mat is ShaderMaterial:
		var v: Variant = (mat as ShaderMaterial).get_shader_parameter("contrast")
		if v is float or v is int:
			return float(v)
	return 1.0


## 按当前船体展示外观切换设施世代贴图（未配置该世代映射时回退原贴图）。
func apply_visual_tier(visual_tier_id: String) -> void:
	var next_tex: Texture2D = _default_texture
	if _card != null:
		var override_path: String = _card.resolve_tier_texture_path(visual_tier_id)
		if not override_path.is_empty() and ResourceLoader.exists(override_path, "Texture2D"):
			var loaded: Texture2D = ResourceLoader.load(override_path, "Texture2D") as Texture2D
			if loaded != null:
				next_tex = loaded
	if texture != next_tex:
		texture = next_tex
		queue_redraw()


## 水平镜像（用于挑台外海朝向等非位移镜像，保持外框占格坐标不变）。
func set_flip_h(flipped: bool) -> void:
	if _flip_h == flipped:
		return
	_flip_h = flipped
	queue_redraw()


func is_flipped_h() -> bool:
	return _flip_h


func bind_portal(occupant: GridModel.Occupant) -> void:
	if _portal == null:
		EventBus.portal_states_changed.connect(_sync_portal)
	_portal = occupant


func _sync_portal(states: Dictionary) -> void:
	if states.has(_portal) and _portal_open != states[_portal]:
		_portal_open = states[_portal]
		queue_redraw()


func _line(points: PackedVector2Array, color := INK, width := 3.0) -> void:
	draw_polyline(points, color, width, true)


func _box(rect: Rect2, color: Color) -> void:
	draw_rect(rect, color)
	draw_rect(rect, INK, false, 2.5)


func _disc(p: Vector2, r: float, color: Color) -> void:
	draw_circle(p, r + 2, INK)
	draw_circle(p, r, color)


func _draw_stretched_center(tint: Color) -> void:
	# Preserve the top and base at the width scale. The middle takes the extra deck height.
	var source := texture.get_size()
	var cap := floorf(source.y * 0.25)
	if cap < 1.0:
		draw_texture_rect(texture, Rect2(Vector2.ZERO, extent), false, tint)
		return
	var height := minf(cap * extent.x / source.x, extent.y * 0.25)
	draw_texture_rect_region(texture, Rect2(0, 0, extent.x, height), Rect2(0, 0, source.x, cap), tint)
	draw_texture_rect_region(texture, Rect2(0, height, extent.x, extent.y - 2 * height),
		Rect2(0, cap, source.x, source.y - 2 * cap), tint)
	draw_texture_rect_region(texture, Rect2(0, extent.y - height, extent.x, height),
		Rect2(0, source.y - cap, source.x, cap), tint)


func _process(delta: float) -> void:
	phase = fmod(phase + delta * PI, TAU)
	queue_redraw()


func _draw() -> void:
	if not glow.is_empty():
		var ink := Color.html(glow.color)
		ink.a *= 0.75 + 0.25 * sin(phase)
		var width := clampf(float(glow.get("width", 2.5)), 2.0, 3.0)
		if contours.is_empty():
			draw_rect(Rect2(Vector2.ZERO, extent).grow(width * 0.5), ink, false, width, true)
		for contour in contours:
			# 内半侧由随后绘制的贴图覆盖，露出的外沿宽度为 width。
			draw_polyline(contour, ink, 2.0 * width, true)
	if texture:
		var tint := Color.WHITE if _portal == null or _portal_open else Color("786981")
		if _flip_h:
			draw_set_transform(Vector2(extent.x, 0.0), 0.0, Vector2(-1.0, 1.0))
		if _stretch_center:
			_draw_stretched_center(tint)
		else:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, extent), false, tint)
		if _flip_h:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	if _portal != null:
		_draw_portal()
		return
	var canvas := Vector2(64, 64)
	if motif == "turbine":
		canvas.x = 128
	elif motif == "pillar":
		canvas.y = 256
	draw_set_transform(Vector2.ZERO, 0, extent / canvas)
	match motif:
		"copper_switch":
			draw_set_transform(Vector2.ZERO, 0, extent / Vector2(88, 46))
			_box(Rect2(2, 2, 84, 42), paint.darkened(0.32))
			_box(Rect2(6, 5, 76, 35), paint)
			for x in [12, 76]:
				for y in [11, 34]:
					_disc(Vector2(x, y), 2, GOLD)
			_box(Rect2(21, 9, 25, 27), INK)
			_line([Vector2(37, 31), Vector2(29, 15)], GOLD, 6)
			_box(Rect2(21, 11, 18, 7), PAPER)
			_line([Vector2(64, 8), Vector2(54, 23), Vector2(66, 21), Vector2(56, 36)], INK, 7)
			_line([Vector2(64, 8), Vector2(54, 23), Vector2(66, 21), Vector2(56, 36)], GOLD, 3)
		"turbine":
			var pipe := PackedVector2Array([Vector2(6,46), Vector2(6,20), Vector2(122,20), Vector2(122,45)])
			_line(pipe, INK, 11)
			_line(pipe, GOLD, 6)
			_box(Rect2(9,32,110,24), paint.darkened(0.35))
			_box(Rect2(5,55,118,6), GOLD)
			for x in [35,93]:
				var hub := Vector2(x,36)
				_disc(hub, 23, paint)
				_disc(hub, 18, INK)
				for i in 6:
					var a := Vector2.from_angle(i * TAU / 6)
					_line([hub + a * 4, hub + a.rotated(0.55) * 12, hub + a.rotated(0.32) * 16], PAPER, 3.5)
				_disc(hub, 4, GOLD)
		"pillar":
			_box(Rect2(20,2,24,252), paint)
			for x in [24,31,39]:
				_line([Vector2(x,12),Vector2(x+2,158),Vector2(x,240)], paint.lightened(0.38), 1.5)
			for y in [7,60,124,195,249]:
				_box(Rect2(9,y-5,46,10), GOLD)
				for x in [14,50]:
					draw_circle(Vector2(x,y), 2, INK)
			for y in [30,160,216]:
				_line([Vector2(20,y-9),Vector2(44,y+9)], INK, 5)
				_line([Vector2(20,y+9),Vector2(44,y-9)], GOLD)
		"vane":
			# 风向标伸出两行高的舱顶，配重座仍然贴底。
			_box(Rect2(29,-107,6,162), GOLD)
			_box(Rect2(15,53,34,7), paint)
			for y in [-64,0,42]:
				_box(Rect2(25,y,14,6), paint)
			draw_set_transform(Vector2(0,-1.75 * extent.y), 0, extent / canvas)
			_line([Vector2(10,21),Vector2(57,21)], INK, 5)
			draw_colored_polygon([Vector2(4,21),Vector2(21,12),Vector2(21,29)], INK)
			_box(Rect2(45,15,12,12), paint)
			_line([Vector2(40,32),Vector2(51,35),Vector2(48,39),Vector2(56,43)], PAPER, 4)
			_disc(Vector2(32,7), 4, PAPER)
			_line([Vector2(22,30),Vector2(13,40),Vector2(21,40),Vector2(11,50)], GOLD, 4)
		"float":
			_box(Rect2(5,20,54,14), paint.darkened(0.35))
			for x in [16,48]:
				_disc(Vector2(x,43), 13, paint)
			draw_rect(Rect2(16,30,32,26), paint)
			for y in [30,56]:
				_line([Vector2(16,y),Vector2(48,y)])
			_line([Vector2(9,39),Vector2(15,35),Vector2(50,35)], PAPER, 2)
			for x in [16,41]:
				_box(Rect2(x,26,7,32), GOLD)
		_:
			_box(Rect2(3,5,58,53), paint)
			_box(Rect2(10,12,44,39), PAPER)
			_line([Vector2(16,36),Vector2(32,20),Vector2(48,36)], INK, 5)


func _draw_portal() -> void:
	draw_set_transform(Vector2.ZERO, 0, extent / Vector2(88, 46))
	if _portal_open:
		draw_rect(Rect2(3, 8, 82, 31), Color("a983e236"))
	var fissure := PackedVector2Array([
		Vector2(2, 26), Vector2(16, 16), Vector2(31, 18), Vector2(43, 13 if _portal_open else 20),
		Vector2(61, 16), Vector2(85, 23), Vector2(64, 27), Vector2(43, 34 if _portal_open else 26),
		Vector2(28, 25), Vector2(15, 28),
	])
	draw_colored_polygon(fissure, Color("39204d") if _portal_open else Color("251b2a"))
	fissure.append(fissure[0])
	_line(fissure, Color("c19aed") if _portal_open else INK, 2.5)
	if _portal_open:
		for x in [24, 42, 62]:
			draw_line(Vector2(x - 4, 24), Vector2(x + 3, 21), GOLD, 1.3, true)
	var knot := Vector2(62, 15)
	for side in [-1, 1]:
		var loop := PackedVector2Array([knot, knot + Vector2(9 * side, -10), knot + Vector2(13 * side, -4), knot])
		_line(loop, INK, 6)
		_line(loop, Color("be424a"), 3.5)
		_line([knot, knot + Vector2(side * 6, 12), knot + Vector2(side * 9, 17)], PAPER, 2.2)
	_disc(knot, 2.5, PAPER)
