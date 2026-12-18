class_name ArtworkFrameOverlay
extends Node2D
## 5.1B 装饰框与挂画渲染层。
## 独立挂载在 GridView（_view）子节点下，不修改 core/grid_view.gd；z_index 11 严格位于
## FURNITURE(10) 之上、CREW(15) / OUTAGE(17) / COMPARTMENT_WATER(18) 之下。

## 固定渲染层级：FURNITURE(10) + 1。
const OVERLAY_Z: int = 11

## 程序绘制和风深木画框配色（无专用贴图时的兜底）。
const OUTER_OUTLINE_COLOR := Color("281B20")
const WOOD_FRAME_COLOR := Color("79513B")
const METAL_TRIM_COLOR := Color("BE9256")
const TOP_HIGHLIGHT_COLOR := Color("E4C58A")
const EMPTY_LINING_COLOR := Color("302B35")
const DIAMOND_WATERMARK_COLOR := Color("766653")

## 预留的可选语义贴图键：缺文件时自动退回程序绘制。
const SEMANTIC_TEXTURE_PATHS: Dictionary = {
	&"furniture.art_frame.empty": "res://assets/sprites/blocks/general/art_frame_empty.png",
	&"furniture.art_frame.border": "res://assets/sprites/blocks/general/art_frame_border.png",
}

## 外框厚度（px）与金属压边内缩（px）。
const BORDER_WIDTH: float = 6.0
const TRIM_INSET: float = 2.0

var _grid: GridModel = null
var _artworks: ArtworkSystem = null
var _registry: ArtworkCardRegistry = null

## image 路径 -> Texture2D（缺图时为 null，避免重复同步加载）。
var _texture_cache: Dictionary = {}
var _texture_load_count: int = 0
var _semantic_cache: Dictionary = {}
var _frame_entries: Array[Dictionary] = []


func _init() -> void:
	z_as_relative = true
	z_index = OVERLAY_Z


func _ready() -> void:
	_connect_signals()
	refresh()


func _exit_tree() -> void:
	_disconnect_signals()


## 绑定数据源并刷新；可重复调用。
func setup(grid: GridModel, artworks: ArtworkSystem, registry: ArtworkCardRegistry) -> void:
	_disconnect_signals()
	_grid = grid
	_artworks = artworks
	_registry = registry
	if is_inside_tree():
		_connect_signals()
	refresh()


func _connect_signals() -> void:
	if not EventBus.grid_changed.is_connected(refresh):
		EventBus.grid_changed.connect(refresh)
	if _artworks != null and not _artworks.mounts_changed.is_connected(refresh):
		_artworks.mounts_changed.connect(refresh)


func _disconnect_signals() -> void:
	if EventBus.grid_changed.is_connected(refresh):
		EventBus.grid_changed.disconnect(refresh)
	if _artworks != null and is_instance_valid(_artworks) and _artworks.mounts_changed.is_connected(refresh):
		_artworks.mounts_changed.disconnect(refresh)


## 重建装饰框条目缓存：每座 art_frame 的 2×1 网格矩形、挂载作品与已加载贴图。
func refresh() -> void:
	_frame_entries.clear()
	if _grid != null:
		for occ: GridModel.Occupant in _grid.get_all_occupants():
			if occ == null or not _is_art_frame(occ):
				continue
			var rect: Rect2 = frame_rect_for(occ)
			var artwork_id: StringName = &""
			if _artworks != null:
				artwork_id = _artworks.get_mounted_artwork(occ.id)
			var card: Dictionary = {}
			if _registry != null and artwork_id != &"":
				card = _registry.get_card(artwork_id)
			var image_path: String = str(card.get("image", ""))
			var texture: Texture2D = _texture_for(image_path) if image_path != "" else null
			_frame_entries.append({
				"occupant_id": occ.id,
				"origin": occ.origin,
				"size": occ.size,
				"rect": rect,
				"artwork_id": artwork_id,
				"card": card,
				"image_path": image_path,
				"texture": texture,
				"has_art": artwork_id != &"" and texture != null,
			})
	queue_redraw()


func _is_art_frame(occ: GridModel.Occupant) -> bool:
	if occ == null:
		return false
	if _artworks != null:
		return _artworks.is_art_frame(occ.id)
	return occ.has_trait("art_frame")


## 严格按网格逻辑坐标与 cell_size、occupant.size 计算装饰框矩形（2×1 默认 128×64 px）。
func frame_rect_for(occ: GridModel.Occupant) -> Rect2:
	var cs: float = float(_grid.cell_size) if _grid != null else 64.0
	return Rect2(Vector2(float(occ.origin.x) * cs, float(occ.origin.y) * cs),
		Vector2(float(occ.size.x) * cs, float(occ.size.y) * cs))


## 按 image 路径缓存已加载的 Texture2D；缺文件时缓存 null 并优雅退为空框。
func _texture_for(image_path: String) -> Texture2D:
	if _texture_cache.has(image_path):
		return _texture_cache[image_path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(image_path):
		var res: Resource = load(image_path)
		if res is Texture2D:
			tex = res as Texture2D
	_texture_load_count += 1
	_texture_cache[image_path] = tex
	return tex


func _semantic_texture(key: StringName) -> Texture2D:
	if _semantic_cache.has(key):
		return _semantic_cache[key] as Texture2D
	var tex: Texture2D = null
	var path: String = str(SEMANTIC_TEXTURE_PATHS.get(key, ""))
	if path != "" and ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			tex = res as Texture2D
	_semantic_cache[key] = tex
	return tex


func has_semantic_texture(key: StringName) -> bool:
	return _semantic_texture(key) != null


## 可选语义贴图键清单（测试/检查用）。
func get_semantic_texture_keys() -> Array:
	return SEMANTIC_TEXTURE_PATHS.keys()


func get_frame_count() -> int:
	return _frame_entries.size()


func get_frame_entries() -> Array[Dictionary]:
	return _frame_entries.duplicate(true)


func get_frame_entry(occupant_id: int) -> Dictionary:
	for entry: Dictionary in _frame_entries:
		if int(entry.get("occupant_id", GridModel.NO_OCCUPANT)) == occupant_id:
			return entry
	return {}


func get_texture_cache() -> Dictionary:
	return _texture_cache


func get_texture_load_count() -> int:
	return _texture_load_count


func get_effective_z() -> int:
	return z_index


func _draw() -> void:
	if _grid == null:
		return
	for entry: Dictionary in _frame_entries:
		_draw_frame(entry)


func _draw_frame(entry: Dictionary) -> void:
	var rect: Rect2 = entry.get("rect", Rect2()) as Rect2
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	# 整块 2×1 严密实底：盖住 Z=10 上 5.1A 临时挂载的 plaque fallback，绝不露边。
	draw_rect(rect, WOOD_FRAME_COLOR, true)
	draw_rect(rect, OUTER_OUTLINE_COLOR, false, 2.0)
	var border_sem: Texture2D = _semantic_texture(&"furniture.art_frame.border")
	if border_sem != null:
		draw_texture_rect(border_sem, rect, false)
	else:
		# 金属压边（内缩 2px）+ 顶部高光。
		var trim: Rect2 = rect.grow(-TRIM_INSET)
		draw_rect(trim, METAL_TRIM_COLOR, false, 1.5)
		var hl_y: float = rect.position.y + 2.5
		draw_line(Vector2(rect.position.x + BORDER_WIDTH, hl_y),
			Vector2(rect.end.x - BORDER_WIDTH, hl_y), TOP_HIGHLIGHT_COLOR, 1.5)
		# 木框暗纹：内框斜角压线与四角钉点。
		var inner_line: Rect2 = rect.grow(-TRIM_INSET - 1.5)
		draw_rect(inner_line, Color(OUTER_OUTLINE_COLOR, 0.55), false, 1.0)
		for corner: Vector2 in [rect.position + Vector2(9.0, 9.0), Vector2(rect.end.x - 9.0, rect.position.y + 9.0),
				Vector2(rect.position.x + 9.0, rect.end.y - 9.0), rect.end - Vector2(9.0, 9.0)]:
			draw_circle(corner, 1.4, TOP_HIGHLIGHT_COLOR)

	var cavity: Rect2 = rect.grow(-BORDER_WIDTH)
	if cavity.size.x <= 4.0 or cavity.size.y <= 4.0:
		return
	var empty_sem: Texture2D = _semantic_texture(&"furniture.art_frame.empty")
	if bool(entry.get("has_art", false)):
		# 空框衬底先铺满，再按原比例拟合画心（不拉伸变形）。
		draw_rect(cavity, EMPTY_LINING_COLOR, true)
		draw_rect(cavity, OUTER_OUTLINE_COLOR, false, 1.0)
		var tex: Texture2D = entry.get("texture", null) as Texture2D
		if tex != null:
			var fitted: Rect2 = fit_rect(tex.get_size(), cavity)
			draw_texture_rect(tex, fitted, false)
	elif empty_sem != null:
		draw_texture_rect(empty_sem, cavity, false)
	else:
		draw_rect(cavity, EMPTY_LINING_COLOR, true)
		draw_rect(cavity, OUTER_OUTLINE_COLOR, false, 1.0)
		_draw_empty_diamond(cavity.grow(-2.0))


## 等比完整适配到 area 中央的矩形。
static func fit_rect(tex_size: Vector2, area: Rect2) -> Rect2:
	if tex_size.x <= 0.0 or tex_size.y <= 0.0 or area.size.x <= 0.0 or area.size.y <= 0.0:
		return area
	var scale_factor: float = minf(area.size.x / tex_size.x, area.size.y / tex_size.y)
	var drawn: Vector2 = tex_size * scale_factor
	return Rect2(area.position + (area.size - drawn) * 0.5, drawn)


func _draw_empty_diamond(area: Rect2) -> void:
	var center: Vector2 = area.position + area.size * 0.5
	var rx: float = minf(area.size.x * 0.16, area.size.y * 0.30)
	var ry: float = minf(area.size.y * 0.26, area.size.x * 0.16)
	if rx <= 1.0 or ry <= 1.0:
		return
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -ry), center + Vector2(rx, 0.0),
		center + Vector2(0.0, ry), center + Vector2(-rx, 0.0),
	])
	draw_colored_polygon(pts, Color(DIAMOND_WATERMARK_COLOR, 0.28))
	var outline: PackedVector2Array = pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, DIAMOND_WATERMARK_COLOR, 1.4, true)
	var inner: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -ry * 0.42), center + Vector2(rx * 0.42, 0.0),
		center + Vector2(0.0, ry * 0.42), center + Vector2(-rx * 0.42, 0.0),
	])
	draw_colored_polygon(inner, DIAMOND_WATERMARK_COLOR)