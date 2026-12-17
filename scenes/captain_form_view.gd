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
	if _view == null or _crew == null or _player == null or _art == null:
		return
	var sprite := _view.get("_art_player_sprite") as Sprite2D
	if sprite == null:
		return
	var card := _crew.get_captain_card()
	var action: String = _view.get_player_art_key()
	var pose: String = action.get_slice("_", action.count("_"))
	if _player.is_crew_slip_stunned() or (_player.form_traits != null and _player.form_traits.is_water_phobia_active):
		pose = "panic"
	var key: String = _resolve_pose(card, pose)
	var texture: Texture2D = _art.get_texture(key)
	var art_shown: bool = texture != null and not _view.is_art_whitebox_mode()
	sprite.visible = art_shown
	for property: StringName in [&"_art_player_body", &"_art_player_tag"]:
		var whitebox := _view.get(property) as CanvasItem
		if whitebox != null:
			whitebox.visible = not art_shown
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