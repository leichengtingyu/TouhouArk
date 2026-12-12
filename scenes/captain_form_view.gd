extends Node
## Resolve the optional form pose after GridView has selected the base action.
var _view: GridView
var _crew: CrewSystem
var _art: CrewArtLibrary


func setup(view: GridView, crew: CrewSystem, art: CrewArtLibrary) -> void:
	_view = view
	_crew = crew
	_art = art
	process_priority = view.process_priority + 1


func _process(_delta: float) -> void:
	var prefix := _crew.captain_form_prefix()
	if prefix.is_empty():
		return
	var sprite: Sprite2D = _view.get("_art_player_sprite")
	if sprite == null:
		return
	var key := _view.get_player_art_key()
	var pose := key.get_slice("_", key.count("_"))
	var alt := prefix + "_" + pose
	if not _art.has_entry(alt):
		alt = prefix + "_" + str({"run": "walk", "hammer": "work"}.get(pose, pose))
	if _art.has_entry(alt):
		sprite.texture = _art.get_texture(alt)
