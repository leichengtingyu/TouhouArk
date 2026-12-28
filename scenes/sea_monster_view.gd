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
var _effects := preload("res://scenes/sea_monster_spray.gd").new()
var _shake := Vector2.ZERO
var water_y := 0.0
var _wave := Vector4.ZERO
var _travel := 0.0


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
	_effects.z_as_relative = false
	_effects.z_index = Z_LAYER.LEAK_DECAL - 1
	add_child(_effects)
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
	mat.set_shader_parameter("surface_wave", _wave)
	mat.set_shader_parameter("travel", _travel)


func _set_shake(value: Vector2) -> void:
	if is_instance_valid(_game._camera):
		_game._camera.offset += value - _shake
	_shake = value


func _sample_water() -> void:
	var sea: Node2D = _game.sea
	var band: Dictionary = sea.rules.layers.back()
	water_y = to_local(Vector2(0, _game.hull.bow.y - float(band.above_keel))).y
	_wave = Vector4(sea.position.x * (float(band.parallax) - 1.0), to_global(Vector2(0, water_y)).y,
		band.wavelength, band.amplitude * sea.amplitude)
	_travel = sea._phase.w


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
	_sample_water()
	var battle: Dictionary = state.get("battle", {})
	var time := float(state.get("elapsed", 0.0))
	var since := time - float(battle.get("impact_time", -100.0))
	var counter_age := time - float(state.get("counter_time", -100.0))
	var counter: bool = counter_age < 2.5 and not state.silhouette_only
	var recoil := sin(minf(counter_age * 4.0, PI)) if counter else 0.0
	var rising: bool = state.phase == SeaMonsterSystem.Phase.TELEGRAPH
	var attacking: bool = state.phase == SeaMonsterSystem.Phase.SUSTAINED and not state.silhouette_only
	var immersion := 1.0 - smoothstep(0.0, 3.0, time)
	if state.phase == SeaMonsterSystem.Phase.RETREAT:
		immersion = 1.0 - smoothstep(0.0, 1.0, alpha)
	var motion := str(card.get("motion", ""))
	var to_hit := float(state.phase_remaining) if rising else INF
	if attacking and state.has("repeat_at"):
		to_hit = state.phase_remaining - state.repeat_at
	var windup := 1.0 - smoothstep(0.16, 1.1, to_hit)
	var drop := 1.0 - smoothstep(0.0, 0.16, to_hit) if motion == "slam" else 0.0
	var slam: bool = attacking and motion == "slam"
	var force := maxf(0.0, 1.0 - since / 0.42) if slam else 0.0
	_set_shake(Vector2(cos(since * 86.0), sin(since * 62.0)) * force * 6.0)
	var sway := sin(time * 1.6) * 5.0 + recoil * 55.0 + windup * 22.0
	var body_center := Vector2(edge_x + direction * (body_size.x * 0.30 + sway),
		water_y + body_height * (-0.30 + immersion * 0.86) + sin(time * 2.3) * 4.0)
	sea_mid.rotation = direction * (0.014 * sin(time * 1.7) + recoil * 0.09)
	_position_sprite(sea_mid, body_center, body_size, hull, alpha)
	var reach := 0.0
	var lift := 0.0
	if motion == "slam":
		lift = (windup - drop) * 0.13 - (force + drop) * 0.16
		reach = (force + drop) * 0.20
	elif motion == "tangle" and attacking and not counter:
		reach = 0.22 + 0.05 * sin(time * 9.0)
	var limb_dive := immersion
	if rising and motion != "power_disrupt":
		limb_dive = maxf(immersion, smoothstep(0.0, 1.8, state.phase_remaining))
	var front_center := Vector2(edge_x + direction * (front_size.x * (0.36 - reach) + recoil * 45.0),
		water_y + front_height * (-0.28 + limb_dive * 0.9 - lift) + sin(time * 3.0) * 3.0)
	front.rotation = direction * ((windup - drop) * 0.16 - (force + drop) * 0.32 + 0.03 * sin(time * 5.0))
	_position_sprite(front, front_center, front_size, hull, alpha)
	show()
	sea_mid.show()
	front.visible = not state.silhouette_only
	_badge_allowed = not state.silhouette_only
	var side_text := "左舷" if direction < 0.0 else "右舷"
	var warning := _warning if not _warning.is_empty() else "海怪预警"
	if counter:
		warning = state.banner
	elif state.get("repaired", false):
		warning = "抢修成功！"
	badge.scale = Vector2.ONE * (1.0 + 0.24 * maxf(0.0, 1.0 - counter_age / 0.5)) if counter else Vector2.ONE
	badge.pivot_offset = Vector2(badge.size.x, 0.0)
	_badge_text.text = side_text + " · " + warning
	_badge_text.add_theme_color_override("font_color", Color("ffcd64") if counter else FOAM)
	var cell: Array = battle.get("target", [-1, -1])
	var target := Vector2(edge_x, water_y - cell_size * 0.6)
	if cell[0] >= 0:
		target = (Vector2(cell[0], cell[1]) + Vector2.ONE * 0.5) * cell_size
	if anchor is Vector2i:
		target = (Vector2(anchor) + Vector2.ONE * 0.5) * cell_size
	_effects.visible = not state.silhouette_only
	var effect := ""
	if attacking and not state.get("repaired", false) and not state.has("repel_after"):
		effect = motion
	elif rising and motion == "power_disrupt" and not state.has("counter_time"):
		effect = "lure"
	_effects.render(time, Vector2(front_center.x, water_y), front_center, target, alpha,
		effect,
		since, counter_age, direction)
	set_modal_open(modal_open)


func set_modal_open(open: bool) -> void:
	badge.visible = visible and _badge_allowed and not open


func hide_all() -> void:
	_set_shake(Vector2.ZERO)
	_effects.hide()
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
