extends Node2D

const DIRECTORY := "res://assets/sprites/sea_props"
const WATERLINE_Y := 121.0
const ROCK := 0.09
const GAP := 12.0

var _pool: Array[Texture2D] = []
var _rng := RandomNumberGenerator.new()
var _lanes: Array
var _surface: Callable
var _world: Rect2
var _time := 0.0
var _seed := 0
var _hull_span := Vector2.ZERO
var _min_gap: float = GAP
var _max_concurrent: int = 0
var _roof_limit_local: float = -INF
var _front := Node2D.new()


func setup(lanes: Array, surface: Callable, directory := DIRECTORY, options := {}) -> void:
	_lanes = lanes
	_surface = surface
	_min_gap = maxf(float(options.get("min_gap", GAP)), 0.0)
	_max_concurrent = maxi(int(options.get("max_concurrent", 0)), 0)
	_pool.clear()
	var files := ResourceLoader.list_directory(directory)
	files.sort()
	var seen: Dictionary = {}
	for raw_file in files:
		if raw_file == "" or raw_file.ends_with("/"):
			continue
		var file: String = raw_file.trim_suffix(".remap").trim_suffix(".import")
		if seen.has(file):
			continue
		seen[file] = true
		if file.get_extension().to_lower() in ["png", "webp", "jpg", "jpeg"]:
			var texture := ResourceLoader.load(directory.path_join(file), "Texture2D") as Texture2D
			if texture != null:
				_pool.append(texture)
	z_index = Z_LAYER.SEA_BACK
	_front.z_as_relative = false
	_front.z_index = Z_LAYER.SEA_FRONT
	add_child(_front)
	_front.draw.connect(_draw_lane.bind(_front, _lanes.size() - 1))


func update_sea(world: Rect2, seconds: float, run_seed: int, hull_span: Vector2, roof_limit_local: float = -INF) -> void:
	_world = world
	_time = seconds
	_seed = run_seed
	_hull_span = hull_span
	_roof_limit_local = roof_limit_local
	queue_redraw()
	_front.queue_redraw()


## 漂浮物最高点（局部 y）：把绕水线支点的轻微摇摆也计入保守包围。
func prop_top_y(prop: Dictionary) -> float:
	var rect: Rect2 = prop.rect
	var scale_value: float = prop.scale
	var rise: float = (WATERLINE_Y * cos(ROCK) + rect.size.x * 0.5 * sin(ROCK)) * scale_value
	return float(prop.position.y) - rise


func _draw() -> void:
	for lane in range(_lanes.size() - 1):
		_draw_lane(self, lane)


func _draw_lane(canvas: Node2D, band: int) -> void:
	if _pool.is_empty():
		return
	for prop in visible_props(band):
		canvas.draw_set_transform(prop.position, prop.angle, Vector2.ONE * prop.scale)
		canvas.draw_texture_rect(prop.texture, prop.rect, false, Color(1, 1, 1, prop.alpha))
	canvas.draw_set_transform(Vector2.ZERO)


func visible_props(band: int) -> Array[Dictionary]:
	if _pool.is_empty() or not _surface.is_valid() or band < 0 or band >= _lanes.size():
		return []
	var all: Array[Dictionary] = []
	for lane_index in _lanes.size():
		for item: Dictionary in _build_band_props(lane_index):
			item["band"] = lane_index
			all.append(item)
	if _max_concurrent > 0 and all.size() > _max_concurrent:
		var center := _world.position + _world.size * 0.5
		all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var da: float = absf(float(a.position.x) + _world.position.x - center.x)
			var db: float = absf(float(b.position.x) + _world.position.x - center.x)
			if is_equal_approx(da, db):
				return int(a.band) < int(b.band)
			return da < db)
		all.resize(_max_concurrent)
	var result: Array[Dictionary] = []
	for item: Dictionary in all:
		if int(item.band) == band:
			result.append(item)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.position.x) < float(b.position.x))
	return result


func _build_band_props(band: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var lane: Dictionary = _lanes[band]
	var spacing: float = lane.spacing
	var start: float = _time * lane.speed - _world.position.x + spacing * band * 0.17
	var front := band == _lanes.size() - 1
	for slot in range(floori(-start / spacing) - 1, ceili((_world.size.x - start) / spacing) + 1):
		_rng.seed = hash([_seed, band, slot])
		var texture := _pool[_rng.randi_range(0, _pool.size() - 1)]
		var size := texture.get_size()
		var rect := Rect2(-size.x * 0.5, -WATERLINE_Y, size.x, size.y)
		var scale_value: float = lane.scale * _rng.randf_range(0.92, 1.08)
		# Reduce an oversized sprite to keep its rotated bounds within its own slot.
		var reach := size.x * 0.5 + maxf(WATERLINE_Y, absf(size.y - WATERLINE_Y)) * sin(ROCK)
		scale_value = minf(scale_value, maxf(1.0, spacing - _min_gap) / (2.0 * reach))
		var half_width := reach * scale_value
		var slack := maxf(0.0, (spacing - _min_gap) * 0.5 - half_width)
		var x := start + slot * spacing + _rng.randf_range(-slack, slack)
		var alpha: float = lane.opacity
		if front:
			var world_x := x + _world.position.x
			var distance := maxf(_hull_span.x - (world_x + half_width), world_x - half_width - _hull_span.y)
			if distance <= 0.0:
				continue
			alpha *= smoothstep(0.0, 36.0, distance)
		var phase := _time * 1.8 + _rng.randf_range(0.0, TAU)
		var y := float(_surface.call(x, band))
		var top_y: float = y - (WATERLINE_Y * cos(ROCK) + size.x * 0.5 * sin(ROCK)) * scale_value
		if top_y < _roof_limit_local:
			continue
		result.append({"texture": texture, "rect": rect, "position": Vector2(x, y),
			"angle": ROCK * sin(phase), "scale": scale_value, "alpha": alpha, "half_width": half_width})
	return result
