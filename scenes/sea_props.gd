extends Node2D
## Each drift slot is stable across camera movement and uses its own seeded draw.

var _pool: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _rules: Dictionary
var _surface: Callable
var _world: Rect2
var _time := 0.0
var _seed := 0


func setup(rules: Dictionary, entries: Dictionary, surface: Callable) -> void:
	_rules = rules
	_surface = surface
	var keys := entries.keys()
	keys.sort()
	for key: String in keys:
		var entry: Dictionary = entries[key]
		var path := str(entry.get("texture", ""))
		if entry.get("anchor") != "bottom_center" or not ResourceLoader.exists(path, "Texture2D"):
			continue
		var image := load(path) as Texture2D
		var size := image.get_size()
		var scale_value: Array = entry.scale
		z_index = int(entry.z_index)
		_pool.append({
			"texture": image,
			"rect": Rect2(-size.x * 0.5, -float(entry.waterline_y), size.x, size.y),
			"scale": Vector2(scale_value[0], scale_value[1]),
		})


func update_sea(world: Rect2, seconds: float, run_seed: int) -> void:
	_world = world
	_time = seconds
	_seed = run_seed
	queue_redraw()


func _draw() -> void:
	if _pool.is_empty():
		return
	var spacing: float = _rules.spacing
	var start: float = _time * _rules.speed + spacing * _rules.offset - _world.position.x * _rules.parallax
	for slot in range(floori(-start / spacing) - 1, ceili((_world.size.x - start) / spacing) + 1):
		_rng.seed = hash([_seed, slot])
		var prop: Dictionary = _pool[_rng.randi_range(0, _pool.size() - 1)]
		var phase := _time * float(_rules.frequency) + _rng.randf_range(0.0, TAU)
		var size: Vector2 = prop.scale * _rng.randf_range(0.92, 1.08)
		var x := start + slot * spacing
		var y := float(_surface.call(x, int(_rules.band))) + float(_rules.immersion)
		y += float(_rules.bob) * sin(phase)
		draw_set_transform(Vector2(x, y), float(_rules.rock) * sin(phase + 0.7), size)
		draw_texture_rect(prop.texture, prop.rect, false)
	draw_set_transform(Vector2.ZERO)
