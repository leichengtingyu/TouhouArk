extends Node2D

var data := ConfigLoader.load_dict("res://data/crew_barks.json")
var rng := RandomNumberGenerator.new()
var global_wait := 0.0
var cooldown := {}
var speaker: Node2D
var line: Label


func _ready() -> void:
	z_index = Z_LAYER.BARK
	_ensure_line()
	reset()


func _ensure_line() -> void:
	if line != null:
		return
	line = Label.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_color_override("font_color", Color("202737"))
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("fff3d9f5")
	paper.set_corner_radius_all(7)
	paper.set_content_margin_all(5)
	line.add_theme_stylebox_override("normal", paper)
	add_child(line)


func reset() -> void:
	global_wait = 0
	cooldown.clear()
	if line != null:
		line.hide()
	speaker = null


func choose(id: StringName, kind: String) -> String:
	var options: Array = data.crew.get(String(id), {}).get(kind, [])
	if options.is_empty():
		options = data.generic.get(kind, [])
	if options.is_empty():
		return ""
	var phrase := str(options[rng.randi_range(0, options.size() - 1)])
	return phrase if phrase.length() >= 2 and phrase.length() <= 8 else ""


func say(id: StringName, kind: String, actor: Node2D) -> bool:
	if global_wait > 0 or cooldown.get(id, 0.0) > 0 or not is_instance_valid(actor):
		return false
	_ensure_line()
	var phrase := choose(id, kind)
	if phrase.is_empty():
		return false
	global_wait = 2.5
	cooldown[id] = 7.0
	speaker = actor
	line.text = phrase
	line.reset_size()
	line.show()
	_process(0)
	return true


func _process(delta: float) -> void:
	if line == null:
		return
	global_wait = maxf(global_wait - delta, 0)
	for id in cooldown:
		cooldown[id] = maxf(cooldown[id] - delta, 0)
	if global_wait <= 1 or not is_instance_valid(speaker):
		line.hide()
	elif line.visible:
		var lift := 0.0
		if speaker.has_method("get_overhead_bubble_lift"):
			lift = float(speaker.call("get_overhead_bubble_lift"))
		line.position = to_local(speaker.global_position) - Vector2(line.size.x / 2, 68 + line.size.y + lift)
