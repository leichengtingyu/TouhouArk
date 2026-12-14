extends Node2D
## 两张覆盖视口的画布。波相只积分模拟秒，镜头变换在暂停期间仍更新。

const SHADER := preload("res://scenes/ukiyoe_sea.gdshader")
const PATH := "res://data/sea_visual_config.json"
const TONES := ["zenith", "paper", "cloud", "disc", "mist", "shoal", "ocean", "abyss", "ink", "foam"]
const BANDS := ["far_wave", "mid_wave", "near_wave", "front_wave"]

const ECOLOGY := preload("res://scenes/sea_ecology.gd")
var scenery := ECOLOGY.new()
var depths := ECOLOGY.new()
var props := preload("res://scenes/sea_props.gd").new()
var elapsed := 0.0
var back := ColorRect.new()
var front := ColorRect.new()
var rules := ConfigLoader.load_dict(PATH)
var palette: String
var amplitude: float
var speed: float
var lift: float
var _game: Node
var _colors: Dictionary = {}
var _palettes: Dictionary = {}
var _phase := Vector4.ZERO
var _drift := 0.0
var _weather_id: StringName
var _motion: Dictionary
var _base_lift: float


static func valid_rules(data: Dictionary) -> bool:
	if data.get("version") != 1 or not data.get("layers") is Array or data.layers.size() != BANDS.size():
		return false
	if not _numbers(data, ["transition_seconds", "cloud_speed", "grain", "foreground_opacity"]) or data.transition_seconds <= 0:
		return false
	for layer in data.layers:
		if not _numbers(layer, ["wavelength", "amplitude", "speed", "above_keel", "parallax"]) or layer.wavelength <= 0:
			return false
	for key in ["draft_lift_px", "palettes", "chip_motion", "wood", "default_motion"]:
		if not data.get(key) is Dictionary:
			return false
	if data.draft_lift_px.is_empty() or not _numbers(data.draft_lift_px, data.draft_lift_px.keys()):
		return false
	if not data.palettes.has_all(["day", "night", "finale"]):
		return false
	for colors in data.palettes.values():
		if not _tones_valid(colors, TONES):
			return false
	for motion in data.chip_motion.values() + [data.default_motion]:
		if not _numbers(motion, ["amplitude", "speed"]) or not data.palettes.has(motion.get("night_palette", "night")):
			return false
	var eco: Dictionary = data.get("ecology", {})
	if not _tones_valid(eco.get("colors"), ["ink","red","timber","light","paper","deep","silt","rain","flash","glow"]):
		return false
	for key in ["landmarks","fish","ruins"]:
		if not _numbers(eco.get(key), ["spacing","speed","parallax","scale","offset"]):
			return false
		var group: Dictionary = eco[key]
		if not group.get("shapes") is Array or group.spacing <= 0 or group.scale <= 0:
			return false
		if key in ["landmarks"]:
			if not _numbers(group, ["band","opacity"]) or group.band < 0 or group.band >= BANDS.size() or int(group.band) != group.band:
				return false
		elif not _numbers(group, ["depth"]):
			return false
	var drift: Variant = eco.get("debris")
	if not _numbers(drift, ["spacing", "speed", "parallax", "offset", "band", "bob", "frequency", "rock", "immersion"]):
		return false
	if drift.spacing <= 0 or int(drift.band) != drift.band or drift.band < 0 or drift.band >= BANDS.size():
		return false
	if not _numbers(eco.fish, ["sway","frequency"]):
		return false
	if not _numbers(eco.get("storm"), ["speed","streaks_per_mpx","slant","length","width","interval","duration","location"]):
		return false
	if not eco.storm.get("chips") is Array or not eco.storm.get("climax") is bool or eco.storm.duration <= 0 or eco.storm.interval <= eco.storm.duration:
		return false
	return _tones_valid(data.wood, ["outline", "shadow", "plank", "grain", "brass", "lacquer"])


static func _numbers(source: Variant, keys: Array) -> bool:
	if not source is Dictionary:
		return false
	for key in keys:
		var n: Variant = source.get(key)
		if not (n is float or n is int) or not is_finite(n):
			return false
	return true


static func _tones_valid(source: Variant, keys: Array) -> bool:
	if not source is Dictionary:
		return false
	for key in keys:
		if not source.get(key) is String or not Color.html_is_valid(source[key]):
			return false
	return true


func setup(game: Node) -> void:
	add_child(back)
	add_child(front)
	if not valid_rules(rules):
		push_error("Invalid sea visual config: " + PATH)
		hide()
		set_process(false)
		return
	_game = game
	game.hull.setup(game._camera, game._grid, game._view, rules.wood)
	_base_lift = rules.draft_lift_px.values().front()
	for key: String in rules.palettes:
		var tones := {}
		for tone: String in TONES:
			tones[tone] = Color.html(rules.palettes[key][tone])
		_palettes[key] = tones
	for rect in [back, front]:
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("foreground", rect == front)
		mat.set_shader_parameter("opacity", rules.foreground_opacity)
		mat.set_shader_parameter("grain", rules.grain)
		rect.material = mat
	back.z_index = Z_LAYER.SEA_BACK
	front.z_index = Z_LAYER.SEA_FRONT
	for layer in [scenery, depths]:
		add_child(layer)
		layer.setup(rules.ecology, layer == depths)
	scenery.z_index = Z_LAYER.SCENERY
	depths.z_index = front.z_index
	add_child(props)
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	props.setup(rules.ecology.debris, ConfigLoader.get_dict(manifest, "sea_props"), scenery.surface)
	# 保留冻结视图的白盒开关和包围盒契约，静态图不再上屏。
	var old: Sprite2D = game._view._art_backdrop
	if old != null:
		old.self_modulate.a = 0.0
		old.visibility_changed.connect(_sync_visibility)
	_sync_visibility()
	sync_state()


func _sync_visibility() -> void:
	visible = not _game._view.is_art_whitebox_mode()


func _read_motion() -> void:
	var weather: WeatherSystem = _game._weather
	var id := weather.get_active_card_id() if weather.is_active() else weather.get_forecast_card_id()
	if not _motion.is_empty() and id == _weather_id:
		return
	_weather_id = id
	_motion = rules.default_motion
	var card := weather.get_active_card() if weather.is_active() else weather.get_forecast_card()
	# 同卡多芯片按配置表顺序匹配，首个命中者决定整组参数。
	for key: String in rules.chip_motion:
		for chip: Dictionary in card.get("chips", []):
			if chip.type == key:
				_motion = rules.chip_motion[key]
				return


func _blend(weight: float) -> void:
	_read_motion()
	var cycle: GameCycle = _game._cycle
	palette = "day"
	if cycle.phase == GameCycle.Phase.NIGHT:
		palette = "finale" if _game.voyage.finale(cycle.day_index) else _motion.get("night_palette", "night")
	var physics: ShipPhysics = _game._ops.physics
	var target: float = rules.draft_lift_px.get(physics.tier.id, _base_lift)
	lift = lerpf(lift, target, weight)
	amplitude = lerpf(amplitude, _motion.amplitude, weight)
	speed = lerpf(speed, _motion.speed, weight)
	for key: String in TONES:
		var tone: Color = _palettes[palette][key]
		var current: Color = _colors.get(key, tone)
		_colors[key] = current.lerp(tone, weight)
		back.material.set_shader_parameter(key, _colors[key])
		front.material.set_shader_parameter(key, _colors[key])


## 仅新航行和恢复现场时立即定位；正常天气、阶段、吃水变化走连续插值。
func sync_state() -> void:
	if _game == null:
		return
	_motion = {}
	_blend(1.0)
	_update_canvas()


func _process(delta: float) -> void:
	var dt: float = _game.get_effective_sim_dt(delta)
	if dt > 0.0:
		_blend(1.0 - exp(-dt / float(rules.transition_seconds)))
		elapsed += dt
		_drift += dt * float(rules.cloud_speed)
		for i in BANDS.size():
			var layer: Dictionary = rules.layers[i]
			_phase[i] = fposmod(_phase[i] + dt * speed * layer.speed / layer.wavelength, 1.0)
	_update_canvas()


func _update_canvas() -> void:
	var screen := get_viewport_rect()
	var world := get_canvas_transform().affine_inverse() * screen
	position = world.position
	back.size = world.size
	front.size = world.size
	var keel: float = _game.hull.bow.y - world.position.y
	for rect in [back, front]:
		rect.material.set_shader_parameter("extent", world.size)
		rect.material.set_shader_parameter("phase", _phase)
	for i in BANDS.size():
		var layer: Dictionary = rules.layers[i]
		var rect := front if i == BANDS.size() - 1 else back
		var baseline := keel - float(layer.above_keel)
		if rect == front:
			baseline -= lift
		var offset := world.position.x * float(layer.parallax)
		rect.material.set_shader_parameter(BANDS[i], Vector4(offset, baseline, layer.wavelength, layer.amplitude * amplitude))
	back.material.set_shader_parameter("drift", _drift)
	var storm := false
	var cycle: GameCycle = _game._cycle
	if cycle.phase == GameCycle.Phase.NIGHT:
		storm = rules.ecology.storm.climax and _game.voyage.climax(cycle.day_index)
		for chip: Dictionary in _game._weather.get_active_card().get("chips", []):
			if chip.type in rules.ecology.storm.chips:
				storm = true
	for layer in [scenery, depths]:
		layer.update_sea(world, keel, elapsed, storm, self)
	props.update_sea(world, elapsed, _game.run_seed)
