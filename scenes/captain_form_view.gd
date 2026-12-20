extends Node
## Select the active captain pose without changing GridView's action detection.
## 船长立绘统一在此按 CompanionActor 同口径归一化身高（含卡片 visual_scale 与通用 visual_scale_mult），
## 并以脚底中心为锚点贴地放置，缩放时绝不浮空。
var _view: GridView
var _crew: CrewSystem
var _art: CrewArtLibrary
var _player: Player


func setup(view: GridView, crew: CrewSystem, art: CrewArtLibrary, player: Player) -> void:
	_view = view
	_crew = crew
	_art = art
	_player = player
	process_priority = view.process_priority + 1


func _process(_delta: float) -> void:
	refresh_now()


## 立即同步船长立绘；封面冻结态可传入 display_override（如存档船长）预览，不改动任何模拟状态。
func refresh_now(card_override: Dictionary = {}) -> void:
	if _view == null or _crew == null or _player == null or _art == null:
		return
	var sprite := _view.get("_art_player_sprite") as Sprite2D
	if sprite == null or not is_instance_valid(sprite):
		_view._update_player_art()
		sprite = _view.get("_art_player_sprite") as Sprite2D
	if sprite == null or not is_instance_valid(sprite):
		return
	var card: Dictionary = card_override if not card_override.is_empty() else _crew.get_captain_card()
	var action: String = _view.get_player_art_key()
	var pose: String = "idle" if not card_override.is_empty() else action.get_slice("_", action.count("_"))
	if card_override.is_empty() and (_player.is_crew_slip_stunned() or (_player.form_traits != null and _player.form_traits.is_water_phobia_active)):
		pose = "panic"
	var key: String = _resolve_pose(card, pose)
	var texture: Texture2D = _art.get_texture(key)
	var art_shown: bool = texture != null and not _view.is_art_whitebox_mode()
	sprite.visible = art_shown
	var body_node := _view.get("_art_player_body") as CanvasItem
	if body_node == null:
		body_node = _player.get("_rect") as CanvasItem
	if body_node != null:
		body_node.visible = not art_shown
	var tag_node := _view.get("_art_player_tag") as CanvasItem
	if tag_node == null:
		tag_node = _player.get("_label") as CanvasItem
	if tag_node != null:
		tag_node.visible = not art_shown
	if not art_shown:
		return
	sprite.texture = texture
	sprite.centered = false
	var art_key: String = str(card.get("art_key", ""))
	var scale_vec: Vector2 = _art.get_normalized_character_scale(
		key,
		_player.get_cell_size(),
		art_key,
		_player.visual_scale,
		_player.visual_scale_mult
	)
	sprite.scale = scale_vec
	var size: Vector2 = texture.get_size() * scale_vec
	sprite.position = _player.get_feet_center() - Vector2(size.x * 0.5, size.y)
	# 与同伴同一套默认朝向字段：原始帧图朝左的船长（如蕾米莉亚）取反翻转。
	var invert_flip: bool = CrewArtLibrary.card_needs_inverted_flip(card)
	sprite.flip_h = _view.is_player_facing_left() != invert_flip


func _resolve_pose(card: Dictionary, pose: String) -> String:
	var alternate: String = {"run": "walk", "hammer": "work", "panic": "slip"}.get(pose, pose)
	for prefix: String in [card.get("form_art_key", ""), card.get("art_key", "")]:
		if prefix.is_empty():
			continue
		for suffix: String in [pose, alternate, "idle"]:
			var key := prefix + "_" + suffix
			if _art.has_entry(key):
				return key
	return ""