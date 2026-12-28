extends Node2D
## 两张覆盖视口的画布。波相只积分模拟秒，镜头变换在暂停期间仍更新。

const SHADER := preload("res://scenes/ukiyoe_sea.gdshader")
const PATH := "res://data/sea_visual_config.json"
const TONES := ["zenith", "paper", "cloud", "disc", "mist", "shoal", "ocean", "abyss", "ink", "foam"]
const BANDS := ["far_wave", "mid_wave", "near_wave", "front_wave"]

const ECOLOGY := preload("res://scenes/sea_ecology.gd")
const STORM_SKY_SHADER_CODE := """
shader_type canvas_item;
uniform float alpha_mult : hint_range(0.0, 1.0) = 0.0;
uniform float horizon_uv : hint_range(0.0, 1.0) = 0.56;
void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float sky_mask = 1.0 - smoothstep(horizon_uv - 0.18, horizon_uv + 0.02, UV.y);
	COLOR = vec4(tex.rgb, tex.a * alpha_mult * sky_mask);
}
"""
var scenery := ECOLOGY.new()
var distant_wonders := preload("res://scenes/sea_landmarks.gd").new()
var landmarks := preload("res://scenes/sea_landmarks.gd").new()
var storm_sky := TextureRect.new()
var _storm_sky_mat: ShaderMaterial = null
var _storm_sky_alpha := 0.0
var depths := ECOLOGY.new()
var props := preload("res://scenes/sea_props.gd").new()
var glass := ColorRect.new()
var _mask := preload("res://scenes/cabin_sea_mask.gd").new()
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


static func valid_rules(data: Dictionary) -> bool:
	if data.get("version") != 1 or not data.get("layers") is Array or data.layers.size() != BANDS.size():
		return false
	if not _numbers(data, ["transition_seconds", "cloud_speed", "grain", "foreground_opacity"]) or data.transition_seconds <= 0:
		return false
	for layer in data.layers:
		if not _numbers(layer, ["wavelength", "amplitude", "speed", "above_keel", "parallax"]) or layer.wavelength <= 0:
			return false
	for key in ["palettes", "chip_motion", "wood", "default_motion"]:
		if not data.get(key) is Dictionary:
			return false
	var draft_marks_cfg: Variant = data.get("draft_marks", {})
	if not draft_marks_cfg is Dictionary:
		return false
	if not draft_marks_cfg.is_empty() and not _numbers(draft_marks_cfg, ["long", "short", "outline_width", "color_width"]):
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
	var debris: Variant = eco.get("debris")
	if not debris is Array or debris.size() != BANDS.size():
		return false
	for lane in debris:
		if not _numbers(lane, ["spacing", "speed", "scale", "opacity"]) or lane.spacing <= 0 or lane.scale <= 0:
			return false
	var props_cfg: Variant = data.get("props", {})
	if not props_cfg is Dictionary:
		return false
	if not _numbers(props_cfg, ["max_concurrent", "min_gap"]) or props_cfg.max_concurrent < 0 or props_cfg.min_gap < 0:
		return false
	if props_cfg.has("roof_margin") and (not _numbers(props_cfg, ["roof_margin"]) or props_cfg.roof_margin < 0):
		return false
	if int(props_cfg.max_concurrent) != props_cfg.max_concurrent:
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
	add_child(glass)
	if not valid_rules(rules):
		push_error("Invalid sea visual config: " + PATH)
		hide()
		set_process(false)
		return
	_game = game
	game.hull.setup(game._camera, game._grid, game._view, rules.wood, rules.get("draft_marks", {}))
	if game._view.edges != null:
		game._view.edges.set_keel_tint(Color.html(str(rules.wood.get("keel_tint", "e0c9a6"))))
	for key: String in rules.palettes:
		var tones := {}
		for tone: String in TONES:
			tones[tone] = Color.html(rules.palettes[key][tone])
		_palettes[key] = tones
	for rect in [back, front, glass]:
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("foreground", rect == front)
		mat.set_shader_parameter("portholes", rect == glass)
		mat.set_shader_parameter("opacity", rules.foreground_opacity)
		mat.set_shader_parameter("grain", rules.grain)
		rect.material = mat
	back.z_index = Z_LAYER.SEA_BACK
	front.z_index = Z_LAYER.SEA_FRONT
	glass.z_index = Z_LAYER.HULL_BACK
	_setup_storm_sky()
	add_child(scenery)
	scenery.setup(rules.ecology, false)
	var wonders_cfg: Dictionary = {}
	if rules.get("distant_wonders") is Dictionary:
		wonders_cfg = rules.distant_wonders
	distant_wonders.name = "DistantWonders"
	add_child(distant_wonders)
	distant_wonders.setup(wonders_cfg, scenery.surface)
	var ink_cfg: Dictionary = {}
	if rules.get("ink_landmarks") is Dictionary:
		ink_cfg = rules.ink_landmarks
	add_child(landmarks)
	landmarks.setup(ink_cfg, scenery.surface)
	add_child(depths)
	depths.setup(rules.ecology, true)
	scenery.z_index = Z_LAYER.SCENERY
	distant_wonders.z_as_relative = false
	distant_wonders.z_index = Z_LAYER.SEA_BACK
	landmarks.z_as_relative = false
	landmarks.z_index = Z_LAYER.SEA_BACK
	depths.z_as_relative = false
	depths.z_index = Z_LAYER.SEA_BACK
	add_child(props)
	props.setup(rules.ecology.debris, scenery.surface, preload("res://scenes/sea_props.gd").DIRECTORY, rules.get("props", {}))
	EventBus.grid_changed.connect(_refresh_mask)
	_refresh_mask()
	# 保留冻结视图的白盒开关和包围盒契约，静态图不再上屏。
	var old: Sprite2D = game._view._art_backdrop
	if old != null:
		old.self_modulate.a = 0.0
		old.visibility_changed.connect(_sync_visibility)
	_sync_visibility()
	sync_state()


func _setup_storm_sky() -> void:
	storm_sky.name = "StormCrimsonMoonSky"
	storm_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	storm_sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	storm_sky.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	storm_sky.z_index = Z_LAYER.SEA_BACK
	var sky_cfg: Dictionary = rules.get("storm_sky", {}) if rules.get("storm_sky") is Dictionary else {}
	var sky_path := str(sky_cfg.get("texture", ""))
	if sky_path != "" and ResourceLoader.exists(sky_path):
		storm_sky.texture = ResourceLoader.load(sky_path, "Texture2D") as Texture2D
	var sky_shader := Shader.new()
	sky_shader.code = STORM_SKY_SHADER_CODE
	_storm_sky_mat = ShaderMaterial.new()
	_storm_sky_mat.shader = sky_shader
	_storm_sky_mat.set_shader_parameter("alpha_mult", 0.0)
	_storm_sky_mat.set_shader_parameter("horizon_uv", 0.56)
	storm_sky.material = _storm_sky_mat
	storm_sky.visible = false
	add_child(storm_sky)


func _is_storm_sky_target() -> bool:
	if _game == null or _game._cycle == null:
		return false
	var cycle: GameCycle = _game._cycle
	if cycle.phase != GameCycle.Phase.NIGHT:
		return false
	if _game.voyage != null and _game.voyage.finale(cycle.day_index):
		return true
	if _game._weather != null:
		if _game._weather.has_method("is_compound_active") and bool(_game._weather.call("is_compound_active")):
			return true
		for chip: Dictionary in _game._weather.get_active_card().get("chips", []):
			if chip.type in rules.ecology.storm.chips:
				return true
	return false


func get_storm_sky_alpha() -> float:
	return _storm_sky_alpha


func _refresh_mask() -> void:
	_mask.rebuild(_game._grid, _game._ops)
	for rect in [front, glass]:
		rect.material.set_shader_parameter("cabin_mask", _mask.texture)
		rect.material.set_shader_parameter("cabin_mask_size", _mask.texture.get_size())
		rect.material.set_shader_parameter("cabin_cell_size", float(_game._grid.cell_size))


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
	var target: float = physics.get_max_sink_px() * physics.flood_fraction
	lift = lerpf(lift, target, weight)
	amplitude = lerpf(amplitude, _motion.amplitude, weight)
	speed = lerpf(speed, _motion.speed, weight)
	for key: String in TONES:
		var tone: Color = _palettes[palette][key]
		var current: Color = _colors.get(key, tone)
		_colors[key] = current.lerp(tone, weight)
		back.material.set_shader_parameter(key, _colors[key])
		front.material.set_shader_parameter(key, _colors[key])
		glass.material.set_shader_parameter(key, _colors[key])


	var target_storm_alpha: float = 0.0
	if _is_storm_sky_target():
		var sky_cfg: Dictionary = rules.get("storm_sky", {}) if rules.get("storm_sky") is Dictionary else {}
		target_storm_alpha = clampf(float(sky_cfg.get("max_opacity", 0.62)), 0.0, 1.0)
	_storm_sky_alpha = lerpf(_storm_sky_alpha, target_storm_alpha, weight)
	if _storm_sky_mat != null:
		_storm_sky_mat.set_shader_parameter("alpha_mult", _storm_sky_alpha)
	storm_sky.visible = storm_sky.texture != null and _storm_sky_alpha > 0.005


## 仅新航行和恢复现场时立即定位；正常天气、阶段、吃水变化走连续插值。
func sync_state() -> void:
	if _game == null:
		return
	_motion = {}
	_blend(1.0)
	_update_canvas()


func _process(delta: float) -> void:
	var sim_dt: float = _game.get_effective_sim_dt(delta)
	var dt: float = sim_dt
	var cover_mode := false
	if sim_dt <= 0.0 and bool(_game.get("_navigation_blocked")):
		var cover_speed := float(rules.get("cover_speed", 0.65))
		dt = minf(delta, 1.0 / 30.0) * maxf(cover_speed, 0.0)
		cover_mode = true
	if dt > 0.0:
		if not cover_mode:
			_blend(1.0 - exp(-dt / float(rules.transition_seconds)))
			elapsed += dt
		_drift += dt * float(rules.cloud_speed)
		for i in BANDS.size():
			var layer: Dictionary = rules.layers[i]
			_phase[i] = fposmod(_phase[i] + dt * speed * layer.speed / layer.wavelength, 1.0)
	_update_canvas()


func _update_canvas() -> void:
	_game.apply_draft_offset(lift)
	var screen := get_viewport_rect()
	var world := get_canvas_transform().affine_inverse() * screen
	position = world.position
	back.size = world.size
	front.size = world.size
	glass.size = world.size
	var model: GridModel = _game._grid
	var cabin_origin: Vector2 = _game._view.global_position - world.position - Vector2(0, model.top_extent * model.cell_size)
	for rect in [front, glass]:
		rect.material.set_shader_parameter("cabin_origin", cabin_origin)
	var keel: float = _game.hull.bow.y - world.position.y
	for rect in [back, front, glass]:
		rect.material.set_shader_parameter("extent", world.size)
		rect.material.set_shader_parameter("phase", _phase)
	for i in BANDS.size():
		var layer: Dictionary = rules.layers[i]
		var rect := front if i == BANDS.size() - 1 else back
		var baseline := keel - float(layer.above_keel)
		var offset := world.position.x * float(layer.parallax)
		var wave := Vector4(offset, baseline, layer.wavelength, layer.amplitude * amplitude)
		rect.material.set_shader_parameter(BANDS[i], wave)
		glass.material.set_shader_parameter(BANDS[i], wave)
	# 圆舷窗背海严格使用第 4 前浪水线，不再被 1~3 号背景远浪穿透。
	glass.material.set_shader_parameter("porthole_wave", glass.material.get_shader_parameter("front_wave"))
	back.material.set_shader_parameter("drift", _drift)
	glass.material.set_shader_parameter("drift", _drift)
	var storm := false
	var cycle: GameCycle = _game._cycle
	if cycle.phase == GameCycle.Phase.NIGHT:
		storm = rules.ecology.storm.climax and _game.voyage.climax(cycle.day_index)
		for chip: Dictionary in _game._weather.get_active_card().get("chips", []):
			if chip.type in rules.ecology.storm.chips:
				storm = true
	var fog_intensity: float = 0.0
	if cycle.phase == GameCycle.Phase.NIGHT and _game._weather != null and _game._weather.has_method("get_fog_visual_intensity"):
		fog_intensity = clampf(float(_game._weather.call("get_fog_visual_intensity")), 0.0, 1.0)
	scenery.set_fog_intensity(fog_intensity)
	depths.set_fog_intensity(0.0)
	var hull: Rect2 = _game._camera.compute_hull_world_bounds()
	var margin: float = _game.hull.REACH * model.cell_size / 64.0
	for layer in [scenery, depths]:
		layer.update_sea(world, keel, elapsed, storm, self)
	distant_wonders.update_sea(world, elapsed)
	landmarks.update_sea(world, elapsed)
	storm_sky.size = world.size
	if _storm_sky_mat != null and world.size.y > 1.0:
		_storm_sky_mat.set_shader_parameter("horizon_uv", clampf(keel / world.size.y, 0.25, 0.85))
	var roof_margin: float = float(rules.props.get("roof_margin", 4.0))
	var roof_limit_local: float = hull.position.y + lift - world.position.y + roof_margin
	props.update_sea(world, elapsed, _game.run_seed,
		Vector2(hull.position.x - margin, hull.end.x + margin), roof_limit_local)
