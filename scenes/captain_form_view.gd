extends Node
## Select the active captain pose without changing GridView's action detection.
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
	var sprite := _view.get("_art_player_sprite") as Sprite2D
	if sprite == null:
		return
	var card := _crew.get_captain_card()
	var action := _view.get_player_art_key()
	var pose := action.get_slice("_", action.count("_"))
	if _player.is_crew_slip_stunned() or (_player.form_traits != null and _player.form_traits.is_water_phobia_active):
		pose = "panic"
	var key := _resolve_pose(card, pose)
	var texture := _art.get_texture(key)
	var art_shown := texture != null and not _view.is_art_whitebox_mode()
	sprite.visible = art_shown
	for property: StringName in [&"_art_player_body", &"_art_player_tag"]:
		var whitebox := _view.get(property) as CanvasItem
		if whitebox != null:
			whitebox.visible = not art_shown
	if not art_shown or key == action:
		return
	sprite.texture = texture
	sprite.scale = _art.get_scale(key) * float(card.get("visual_scale", 1.0))
	if _art.is_domain_entry(key):
		sprite.scale *= 64.0 / maxf(texture.get_width(), texture.get_height())
	var body: ColorRect = _view.get("_art_player_body")
	var feet := _player.get_body_center() + Vector2(0, body.size.y * 0.5)
	var size := texture.get_size() * sprite.scale
	sprite.position = feet - Vector2(size.x * 0.5, size.y)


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
