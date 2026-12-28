class_name SeaMonsterView
extends Node2D
## Only visual state. Both sprites draw in world space at absolute z levels.
## Missing assets use in-memory silhouettes; no resource files are generated.

const FEATHER := preload("res://scenes/sea_monster_feather.gdshader")
const INK := Color(0.085, 0.105, 0.17, 0.86)
const ACCENT := Color(0.46, 0.32, 0.68, 0.86)
const FOAM := Color(0.88, 0.83, 0.67, 0.78)

var sea_mid := Sprite2D.new()
var front := Sprite2D.new()
var badge := PanelContainer.new()
var _badge_icon := TextureRect.new()
var _badge_text := Label.new()
var _game: Node
var _card_id := ""
var _warning := ""
var _badge_allowed := false


func setup(game: Node) -> void:
	_game = game
	name = "SeaMonsterView"
	z_as_relative = false
	z_index = Z_LAYER.SCENERY
	game.add_child(self)
	sea_mid.name = "sea_mid"
	front.name = "SeaMonsterFront"
	_setup_sprite(sea_mid, Z_LAYER.SCENERY)
	_setup_sprite(front, Z_LAYER.LEAK_DECAL - 1)
	_setup_badge(game._hud)
	hide_all()


func _setup_sprite(sprite: Sprite2D, layer: int) -> void:
	sprite.z_as_relative = false
	sprite.z_index = layer
	var material_instance := ShaderMaterial.new()
	material_instance.shader = FEATHER
	material_instance.set_shader_parameter("feather_px", 8.0)
	material_instance.set_shader_parameter("clip_interior", true)
	sprite.material = material_instance
	add_child(sprite)


func _setup_badge(hud: CanvasLayer) -> void:
	badge.name = "SeaMonsterBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.z_as_relative = false
	badge.z_index = 10
	hud.add_child(badge)
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -250.0
	badge.offset_right = -12.0
	badge.offset_top = 112.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.18, 0.9)
	style.border_color = Color(0.8, 0.63, 0.25)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	badge.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(row)
	_badge_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_icon.custom_minimum_size = Vector2(44, 44)
	_badge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_badge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_badge_icon)
	_badge_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_badge_text.custom_minimum_size.x = 154.0
	_badge_text.add_theme_color_override("font_color", FOAM)
	row.add_child(_badge_text)


static func _texture(path: Variant) -> Texture2D:
	if path is String and not path.is_empty() and ResourceLoader.exists(path, "Texture2D"):
		return ResourceLoader.load(path, "Texture2D") as Texture2D
	return null


static func _silhouette(kind: int) -> Texture2D:
	var extent := Vector2i(160, 80) if kind == 0 else (Vector2i(120, 80) if kind == 1 else Vector2i(64, 64))
	var image := Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	for y: int in extent.y:
		for x: int in extent.x:
			var uv := Vector2(float(x) / extent.x, float(y) / extent.y)
			var color := Color.TRANSPARENT
			if kind == 0 or kind == 2:
				var q := (uv - Vector2(0.5, 0.54)) / Vector2(0.45, 0.36)
				if q.length_squared() < 1.0:
					color = INK
				if (uv - Vector2(0.7, 0.4)).length() < 0.055:
					color = ACCENT
				if uv.y > 0.76 and uv.y < 0.80 + 0.035 * sin(uv.x * 28.0) and absf(uv.x - 0.5) < 0.4:
					color = FOAM
			else:
				var axis := 0.22 + 0.40 * sin(uv.x * 2.3)
				if absf(uv.y - axis) < 0.16 * (1.0 - uv.x * 0.55) and uv.x > 0.04 and uv.x < 0.96:
					color = ACCENT if uv.y < axis else INK
				if uv.y > 0.82 and uv.y < 0.86 + 0.03 * sin(uv.x * 36.0):
					color = FOAM
			image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


func _load_card(card: Dictionary) -> void:
	_card_id = str(card.id)
	var assets: Dictionary = card.get("visual_assets", {})
	sea_mid.texture = _texture(assets.get("body"))
	front.texture = _texture(assets.get("front"))
	if front.texture == null:
		var keys := assets.keys()
		keys.sort()
		for key: String in keys:
			if key not in ["body", "badge", "warning"]:
				front.texture = _texture(assets[key])
				if front.texture != null:
					break
	_badge_icon.texture = _texture(assets.get("badge"))
	if sea_mid.texture == null:
		sea_mid.texture = _silhouette(0)
	if front.texture == null:
		front.texture = _silhouette(1)
	if _badge_icon.texture == null:
		_badge_icon.texture = _silhouette(2)


func set_warning(text: String) -> void:
	_warning = text
	_badge_text.text = text


func _hull_bounds() -> Rect2:
	var grid: GridModel = _game._grid
	var ops: M2DeckOps = _game._ops
	var edges := ops.hull_edges()
	var top: int = ops.get_decks()[0].window_row
	for deck: M2DeckOps.DeckInfo in ops.get_decks():
		if not ops.get_built_columns(deck.index).is_empty():
			top = mini(top, deck.window_row)
	var bottom: int = ops.get_decks()[0].floor_row + 1
	return Rect2(Vector2(edges.x, top) * grid.cell_size, Vector2(maxi(1, edges.y - edges.x + 1), bottom - top) * grid.cell_size)


func _position_sprite(sprite: Sprite2D, center: Vector2, size_px: Vector2, hull: Rect2, alpha: float) -> void:
	sprite.position = center
	sprite.scale = size_px / sprite.texture.get_size()
	var mat: ShaderMaterial = sprite.material
	mat.set_shader_parameter("sprite_extent_px", size_px)
	var start := to_global(hull.position)
	var finish := to_global(hull.end)
	mat.set_shader_parameter("hull_rect", Vector4(start.x, start.y, finish.x, finish.y))
	mat.set_shader_parameter("opacity", alpha)


func present(state: Dictionary, card: Dictionary, anchor: Variant, modal_open: bool) -> void:
	if state.is_empty() or card.is_empty():
		hide_all()
		return
	if _card_id != str(card.id):
		_load_card(card)
	var hull := _hull_bounds()
	var cell_size: float = _game._grid.cell_size
	var direction := -1.0 if state.side == "left" else 1.0
	var edge_x := hull.position.x if direction < 0.0 else hull.end.x
	var body_tex_size: Vector2 = sea_mid.texture.get_size()
	var body_aspect: float = body_tex_size.x / maxf(1.0, body_tex_size.y)
	var body_height: float = clampf(maxf(hull.size.y * 1.35, hull.size.x * 0.42), cell_size * 4.8, cell_size * 7.5)
	var body_size := Vector2(body_height * body_aspect, body_height)
	var front_tex_size: Vector2 = front.texture.get_size()
	var front_aspect: float = front_tex_size.x / maxf(1.0, front_tex_size.y)
	var front_height: float = clampf(body_height * 0.56, cell_size * 2.8, cell_size * 4.2)
	var front_size := Vector2(front_height * front_aspect, front_height)
	var alpha := 1.0
	if state.phase == SeaMonsterSystem.Phase.RETREAT:
		alpha = clampf(state.phase_remaining / maxf(0.01, state.durations[3]), 0.0, 1.0)
	if state.silhouette_only:
		alpha *= 0.42
	var face_inward: bool = direction > 0.0
	sea_mid.flip_h = face_inward
	front.flip_h = face_inward
	var body_center := Vector2(edge_x + direction * body_size.x * 0.30, hull.end.y - body_size.y * 0.44)
	_position_sprite(sea_mid, body_center, body_size, hull, alpha)
	var anchor_y := hull.end.y - front_size.y * 0.36
	if anchor is Vector2i:
		anchor_y = clampf((anchor.y + 0.5) * cell_size, hull.position.y + cell_size * 0.4, hull.end.y - front_size.y * 0.25)
	var front_center := Vector2(edge_x + direction * front_size.x * 0.36, anchor_y)
	_position_sprite(front, front_center, front_size, hull, alpha)
	show()
	sea_mid.show()
	front.visible = state.phase >= SeaMonsterSystem.Phase.STRIKE and not state.silhouette_only
	_badge_allowed = not state.silhouette_only
	_badge_text.text = _warning if not _warning.is_empty() else "海怪预警"
	set_modal_open(modal_open)


func set_modal_open(open: bool) -> void:
	badge.visible = visible and _badge_allowed and not open


func hide_all() -> void:
	hide()
	sea_mid.hide()
	front.hide()
	badge.hide()
	_badge_allowed = false
	_warning = ""
	_card_id = ""


func dispose() -> void:
	hide_all()
	if is_instance_valid(badge):
		badge.queue_free()
	queue_free()
