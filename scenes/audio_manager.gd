extends Node

var sounds: Dictionary = ConfigLoader.load_dict("res://data/sfx_manifest.json").sounds
var players := {}
var last_play := {}
var level := 3


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for id: String in sounds:
		var player := AudioStreamPlayer.new()
		player.stream = load(sounds[id].path)
		add_child(player)
		players[id] = player
	set_level(level)


func set_level(value: int) -> void:
	level = clampi(value, 0, 4)
	for id: String in players:
		if level == 0:
			players[id].stop()
		else:
			players[id].volume_db = float(sounds[id].volume_db) + linear_to_db(level / 4.0)


func play(id: String) -> bool:
	if level == 0 or not sounds.has(id):
		return false
	var now := Time.get_ticks_msec()
	if last_play.has(id) and now - int(last_play[id]) < int(sounds[id].min_interval_ms):
		return false
	last_play[id] = now
	if players.has(id):
		players[id].play()
	return true
