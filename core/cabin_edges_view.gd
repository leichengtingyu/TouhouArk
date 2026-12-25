class_name CabinEdgesView
extends Node2D

const SLIDE_TIME := 0.15
const RADIUS := 0.48
const THICKNESS := 8.0
const KEEL_HEIGHT := 24.0
## 2× 高清底龙骨（高度 48 = 2 × KEEL_HEIGHT，横向无缝平铺段）：整张贴图按 KEEL_HEIGHT 绘制，
## 不再裁切放大 batch1/hull_keel.png 的 38×14.25 局部。登记于 art_manifest.json 的 hull_ornaments.hull_keel_hd。
const KEEL_HD_TEXTURE := "res://assets/sprites/hull/hull_keel_hd.png"
const FLOOR_SURFACE_INSET := 6.0
const KEEL_TINT_DEFAULT := Color("e0c9a6")
var grid: GridModel
var texture: Texture2D
var _default_texture: Texture2D
var _hull_tier_id: String = "t2_wood"
var keel: Texture2D
var openings := {}
var trim := Node2D.new()
var _keel_tint: Color = KEEL_TINT_DEFAULT


func setup(model: GridModel, slots: Dictionary, entries: Dictionary) -> void:
	grid = model
	z_index = Z_LAYER.BULKHEAD_V
	trim.z_as_relative = false
	trim.z_index = Z_LAYER.HULL_FORE
	add_child(trim)
	trim.draw.connect(_draw_trim)
	var path: String = slots.get("thin_bulkhead_v", "")
	if ResourceLoader.exists(path, "Texture2D"):
		texture = load(path)
	elif FileAccess.file_exists(path):
		var source := Image.load_from_file(path)
		if source != null and not source.is_empty():
			texture = ImageTexture.create_from_image(source)
	_default_texture = texture
	keel = _load_keel_texture()


## 按船体世代切换隔墙贴图：t2_wood 严格保持原版默认贴图/程序化隔墙不变。
func apply_hull_tier(tier_id: String, tier_system: HullTierSystem) -> void:
	_hull_tier_id = tier_id
	if tier_id == HullTierSystem.FALLBACK_TIER_ID or tier_system == null:
		texture = _default_texture
	else:
		var tier_tex: Texture2D = tier_system.get_texture(tier_id, "bulkhead")
		texture = tier_tex if tier_tex != null else _default_texture
	queue_redraw()


## 底龙骨固定使用高清平铺段（与船首/船尾外挂同批登记）；不再读取 sprites.hull_keel 指向的 batch1 旧图。
func _load_keel_texture() -> Texture2D:
	var ornaments: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json").get("hull_ornaments", {}) as Dictionary
	var path: String = str(ornaments.get("hull_keel_hd", KEEL_HD_TEXTURE))
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		return null
	return ResourceLoader.load(path, "Texture2D") as Texture2D


## 由海面配置传入的暗暖木色调制，使底龙骨与船首/船尾暗木船壳融合。
func set_keel_tint(color: Color) -> void:
	_keel_tint = color
	trim.queue_redraw()


func get_keel_tint() -> Color:
	return _keel_tint


func refresh(show_art: bool) -> void:
	trim.visible = show_art
	trim.queue_redraw()
	for seam: Vector2i in openings.keys():
		if not grid.bulkheads.has(seam):
			openings.erase(seam)
	queue_redraw()


func advance(delta: float, centers: Array[Vector2]) -> void:
	for seam: Vector2i in grid.bulkheads:
		var near := false
		for center in centers:
			if grid.floor_cell(grid.world_to_cell(center)).y == seam.y \
					and absf(center.x / grid.cell_size - seam.x) <= RADIUS:
				near = true
				break
		var amount: float = openings.get(seam, 0.0)
		var next := move_toward(amount, float(near), delta / SLIDE_TIME)
		if next != amount:
			openings[seam] = next
			queue_redraw()


func _draw() -> void:
	var unit := float(grid.cell_size)
	for seam: Vector2i in grid.bulkheads:
		var progress: float = openings.get(seam, 0.0)
		var height := 2 * unit * (1.0 - smoothstep(0.0, 1.0, progress))
		if height < 1.0:
			continue
		var box := Rect2(seam.x * unit - THICKNESS * 0.5, (seam.y - 1) * unit, THICKNESS, height)
		if texture != null:
			var size := texture.get_size()
			var crop := size.y * height / (2 * unit)
			draw_texture_rect_region(texture, box, Rect2(0, size.y - crop, size.x, crop))
			continue
		var ink := Color("201b23")
		draw_rect(box, ink)
		if height < 5:
			continue
		draw_rect(box.grow(-1.5), Color("784535"))
		var x := box.get_center().x
		draw_line(Vector2(x, box.position.y), Vector2(x, box.end.y), ink, 1.0)
		for offset in [4.0, unit, 2 * unit - 4.0]:
			var y: float = box.end.y - offset
			if y - 3 < box.position.y:
				continue
			draw_rect(Rect2(x - 4, y - 3, 8, 6), ink)
			draw_rect(Rect2(x - 4, y - 1.5, 8, 3), Color("bc8241"))
			for dx in [-2, 2]:
				draw_circle(Vector2(x + dx, y), 0.9, Color("ffe19b"))


func keel_rect(x: int) -> Rect2:
	return Rect2(x * grid.cell_size, (grid.cell_y(0) + 1) * grid.cell_size, grid.cell_size, KEEL_HEIGHT)


## 当前底龙骨贴图取样段（自检与调参用）：高清图整张绘制，取样段即整张贴图。
func keel_crop_rect() -> Rect2:
	if keel == null:
		return Rect2()
	return Rect2(Vector2.ZERO, keel.get_size())


func _draw_trim() -> void:
	for x in grid.width:
		if keel and grid.has_cabin(Vector2i(x, grid.cell_y(0))):
			trim.draw_texture_rect_region(keel, keel_rect(x), keel_crop_rect(), _keel_tint)
		for y in range(-grid.top_extent, grid.height):
			var cell := Vector2i(x, y)
			if grid.get_cell_type(cell) != GridModel.CellType.FLOOR or not grid.is_air_cell(cell + Vector2i.UP):
				continue
			var edge := grid.cell_to_world_rect(cell)
			trim.draw_rect(Rect2(edge.position - Vector2(0, 3), Vector2(edge.size.x, 6)), Color("332330"))
			trim.draw_rect(Rect2(edge.position - Vector2(0, 1), Vector2(edge.size.x, 2)), Color("b67848"))
