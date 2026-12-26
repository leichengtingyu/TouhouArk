class_name WeatherVfxLayer
extends Node2D
## 纯数据驱动的浮世绘灾难 / 海况 VFX 分层渲染器（零天气 ID 硬编码，零鼠标拦截）。
## 层级规划：
## - sky_back (z=2)：船后天海层（雷云/落雷/浮世云雾）
## - sea_mid  (z=3)：海面浪涌层（巨浪/暗礁/涡流/浮木）
## - screen_fore (z=24)：船前轻薄氛围层（寒潮冰凌/幽青狐火），严格低于 UI_PREVIEW(30)/HAZARD(31)/WATER_LABEL(32)/HUD。

const CONFIG_PATH := "res://data/weather_vfx.json"
const DEFAULT_FADE_SEC := 0.65

static var _cached_config: Dictionary = {}
static var _cached_textures: Dictionary = {}

var _grid: GridModel = null
var _ops: M2DeckOps = null
var _weather: WeatherSystem = null
var _cycle: GameCycle = null

var _fade_duration: float = DEFAULT_FADE_SEC
var _layer_z: Dictionary = {
	"sky_back": 2,
	"sea_mid": 3,
	"screen_fore": 24,
}
var _layer_nodes: Dictionary = {}
var _profiles: Array[Dictionary] = []
var _profiles_by_id: Dictionary = {}
var _weather_bindings: Dictionary = {}
var _textures: Dictionary = {}
var _runtimes: Dictionary = {}

var _preview_profile_id: String = ""
var _preview_force_night: bool = true
var _time: float = 0.0
var _crisis_pulse: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(grid: GridModel, ops: M2DeckOps, weather: WeatherSystem = null, cycle: GameCycle = null) -> void:
	_grid = grid
	_ops = ops
	_weather = weather
	_cycle = cycle
	_rng.seed = 26003
	z_index = 0
	_load_config()
	_build_layer_nodes()
	_build_profile_runtimes()
	_connect_signals()
	_update_visuals(0.0)


func bind_weather_system(weather: WeatherSystem) -> void:
	_weather = weather


func bind_cycle(cycle: GameCycle) -> void:
	_cycle = cycle


func _load_config() -> void:
	_profiles.clear()
	_profiles_by_id.clear()
	_weather_bindings.clear()
	if _cached_config.is_empty():
		_cached_config = ConfigLoader.load_dict(CONFIG_PATH)
	var data: Dictionary = _cached_config
	if data.is_empty():
		push_warning("WeatherVfxLayer: 配置读取失败 -> %s" % CONFIG_PATH)
		return
	_fade_duration = maxf(float(data.get("fade_duration_sec", DEFAULT_FADE_SEC)), 0.05)
	var lz: Variant = data.get("layer_z", {})
	if lz is Dictionary:
		for k: Variant in (lz as Dictionary).keys():
			_layer_z[str(k)] = int((lz as Dictionary)[k])
	var raw_profiles: Variant = data.get("profiles", [])
	if raw_profiles is Array:
		for item: Variant in raw_profiles as Array:
			if not (item is Dictionary):
				continue
			var p: Dictionary = (item as Dictionary).duplicate(true)
			var pid: String = str(p.get("id", "")).strip_edges()
			if pid.is_empty():
				continue
			_profiles.append(p)
			_profiles_by_id[pid] = p
			if _cached_textures.has(pid):
				_textures[pid] = _cached_textures[pid]
			else:
				var tex_path: String = str(p.get("texture_path", "")).strip_edges()
				if not tex_path.is_empty() and ResourceLoader.exists(tex_path, "Texture2D"):
					var tex: Texture2D = ResourceLoader.load(tex_path, "Texture2D") as Texture2D
					if tex != null:
						_cached_textures[pid] = tex
						_textures[pid] = tex
	var raw_bindings: Variant = data.get("weather_bindings", {})
	if raw_bindings is Dictionary:
		for wk: Variant in (raw_bindings as Dictionary).keys():
			var wkey: String = str(wk).strip_edges()
			var list_var: Variant = (raw_bindings as Dictionary)[wk]
			var list: Array[String] = []
			if list_var is Array:
				for p_var: Variant in list_var as Array:
					var pstr: String = str(p_var).strip_edges()
					if not pstr.is_empty():
						list.append(pstr)
			_weather_bindings[wkey] = list


func _build_layer_nodes() -> void:
	for slot: String in ["sky_back", "sea_mid", "screen_fore"]:
		if _layer_nodes.has(slot) and is_instance_valid(_layer_nodes[slot]):
			continue
		var node := Node2D.new()
		node.name = "VfxSlot_" + slot
		node.z_index = int(_layer_z.get(slot, 2))
		add_child(node)
		_layer_nodes[slot] = node


func _build_profile_runtimes() -> void:
	for pid: Variant in _runtimes.keys():
		var rt: Dictionary = _runtimes[pid] as Dictionary
		for sp: Sprite2D in rt.get("sprites", []) as Array:
			if is_instance_valid(sp):
				sp.queue_free()
	_runtimes.clear()

	for p: Dictionary in _profiles:
		var pid: String = str(p.get("id", ""))
		var tex: Texture2D = _textures.get(pid, null) as Texture2D
		if tex == null:
			continue
		var slot: String = str(p.get("layer_slot", "sky_back"))
		var parent_node: Node2D = _layer_nodes.get(slot, _layer_nodes.get("sky_back")) as Node2D
		if parent_node == null:
			continue
		var motion: Dictionary = p.get("motion", {}) as Dictionary
		var count: int = maxi(int(motion.get("instance_count", 1)), 1)
		var is_add: bool = str(p.get("blend_mode", "mix")) == "add"
		var mat: CanvasItemMaterial = null
		if is_add:
			mat = CanvasItemMaterial.new()
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		var sprites: Array[Sprite2D] = []
		var phases: Array[float] = []
		for i: int in range(count):
			var sp := Sprite2D.new()
			sp.name = "Vfx_%s_%d" % [pid, i]
			sp.texture = tex
			sp.centered = true
			sp.visible = false
			if mat != null:
				sp.material = mat
			parent_node.add_child(sp)
			sprites.append(sp)
			phases.append(float(i) * (TAU / maxf(float(count), 1.0)) + _rng.randf_range(0.0, 0.7))
		_runtimes[pid] = {
			"profile": p,
			"sprites": sprites,
			"phases": phases,
			"alpha": 0.0,
			"flash_timer": _rng.randf_range(0.4, 1.2),
			"flash_env": 0.0,
			"flash_x_offsets": _make_initial_offsets(count),
		}


func _make_initial_offsets(count: int) -> Array[float]:
	var out: Array[float] = []
	for i: int in range(count):
		out.append(-0.4 + 0.8 * (float(i) / maxf(float(count - 1), 1.0)))
	return out


func _connect_signals() -> void:
	if not EventBus.hazard_spawned.is_connected(_on_crisis_event):
		EventBus.hazard_spawned.connect(_on_crisis_event)
	if not EventBus.breaker_tripped.is_connected(_on_breaker_tripped):
		EventBus.breaker_tripped.connect(_on_breaker_tripped)


func _exit_tree() -> void:
	if EventBus.hazard_spawned.is_connected(_on_crisis_event):
		EventBus.hazard_spawned.disconnect(_on_crisis_event)
	if EventBus.breaker_tripped.is_connected(_on_breaker_tripped):
		EventBus.breaker_tripped.disconnect(_on_breaker_tripped)


func _on_crisis_event(_kind: StringName, _cell: Vector2i) -> void:
	trigger_crisis_pulse(0.85)


func _on_breaker_tripped() -> void:
	trigger_crisis_pulse(1.0)


func trigger_crisis_pulse(strength: float = 0.9) -> void:
	_crisis_pulse = clampf(maxf(_crisis_pulse, strength), 0.0, 1.0)
	for pid: Variant in _runtimes.keys():
		var rt: Dictionary = _runtimes[pid] as Dictionary
		if float(rt.get("alpha", 0.0)) > 0.02:
			var p: Dictionary = rt["profile"] as Dictionary
			if str(p.get("render_mode", "")) == "surge_flash":
				rt["flash_env"] = 1.0


func set_preview_profile(profile_id: String, force_night: bool = true) -> void:
	var clean: String = profile_id.strip_edges()
	if not clean.is_empty() and not _profiles_by_id.has(clean):
		push_warning("WeatherVfxLayer: 未知 VFX 档案 -> %s" % clean)
		return
	_preview_profile_id = clean
	_preview_force_night = force_night
	if not clean.is_empty() and _runtimes.has(clean):
		var rt: Dictionary = _runtimes[clean] as Dictionary
		var p: Dictionary = rt["profile"] as Dictionary
		if str(p.get("render_mode", "")) == "surge_flash":
			rt["flash_env"] = 1.0
			rt["flash_timer"] = 0.9
		# 预览态立刻拉起可见度，便于 F1 检阅。
		var target: float = float(p.get("opacity_night", 0.6))
		rt["alpha"] = target
	_update_visuals(0.0)


func get_preview_profile_id() -> String:
	return _preview_profile_id


func get_profiles() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in _profiles:
		out.append(p.duplicate(true))
	return out


func get_profile_ids() -> Array[String]:
	var out: Array[String] = []
	for p: Dictionary in _profiles:
		out.append(str(p.get("id", "")))
	return out


func get_weather_bindings() -> Dictionary:
	return _weather_bindings.duplicate(true)


func get_layer_z_index(slot: String) -> int:
	var node: Node2D = _layer_nodes.get(slot, null) as Node2D
	return node.z_index if node != null else int(_layer_z.get(slot, -1))


func get_crisis_pulse() -> float:
	return _crisis_pulse


func get_active_profile_ids() -> Array[String]:
	var active: Array[String] = []
	if not _preview_profile_id.is_empty():
		active.append(_preview_profile_id)
		return active
	if _weather == null:
		return active
	var ids: Array = []
	if _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT and _weather.is_active():
		ids = _weather.get_active_card_ids()
	else:
		ids = _weather.get_forecast_card_ids()
	for wid_var: Variant in ids:
		var wid: String = str(wid_var)
		var bound: Array = _weather_bindings.get(wid, []) as Array
		for p_var: Variant in bound:
			var pid: String = str(p_var)
			if not pid.is_empty() and _profiles_by_id.has(pid) and not active.has(pid):
				active.append(pid)
	return active


func get_profile_alpha(profile_id: String) -> float:
	if not _runtimes.has(profile_id):
		return 0.0
	return float((_runtimes[profile_id] as Dictionary).get("alpha", 0.0))


func get_profile_sprite_positions(profile_id: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not _runtimes.has(profile_id):
		return out
	for sp: Sprite2D in (_runtimes[profile_id] as Dictionary).get("sprites", []) as Array:
		if is_instance_valid(sp):
			out.append(sp.position)
	return out


func _process(delta: float) -> void:
	_time += delta
	if _crisis_pulse > 0.0:
		_crisis_pulse = maxf(0.0, _crisis_pulse - delta * 0.9)
	if _preview_profile_id.is_empty() and (_cycle == null or _cycle.phase != GameCycle.Phase.NIGHT):
		var any_visible := false
		for rt_var: Variant in _runtimes.values():
			if float((rt_var as Dictionary).get("alpha", 0.0)) > 0.002:
				any_visible = true
				break
		if not any_visible:
			return
	_update_visuals(delta)


func _compute_hull_span() -> Rect2:
	if _grid == null:
		return Rect2(200.0, 200.0, 640.0, 320.0)
	var cs: float = float(_grid.cell_size)
	var min_x: int = 3
	var max_x: int = maxi(_grid.width - 4, min_x + 4)
	var top_y: float = float(_grid.cell_y(1)) * cs
	var bottom_y: float = float(_grid.cell_y(0) + 1) * cs
	if _ops != null:
		var edges: Vector2i = _ops.hull_edges()
		if edges.y >= edges.x:
			min_x = edges.x
			max_x = edges.y
		var decks: Array[M2DeckOps.DeckInfo] = _ops.get_decks()
		if not decks.is_empty():
			bottom_y = float(decks[0].floor_row + 1) * cs
			top_y = float(decks[0].window_row) * cs
			for d: M2DeckOps.DeckInfo in decks:
				if not _ops.get_built_columns(d.index).is_empty():
					top_y = minf(top_y, float(d.window_row) * cs)
	return Rect2(
		float(min_x) * cs,
		top_y,
		float(max_x - min_x + 1) * cs,
		maxf(bottom_y - top_y, cs * 2.0)
	)


func _update_visuals(delta: float) -> void:
	var active_ids: Array[String] = get_active_profile_ids()
	var is_night: bool = (_cycle != null and _cycle.phase == GameCycle.Phase.NIGHT)
	if not _preview_profile_id.is_empty() and _preview_force_night:
		is_night = true
	var hull_rect: Rect2 = _compute_hull_span()
	var cs: float = float(_grid.cell_size) if _grid != null else 64.0
	var fade_step: float = (delta / _fade_duration) if delta > 0.0 else 0.0

	for pid_var: Variant in _runtimes.keys():
		var pid: String = str(pid_var)
		var rt: Dictionary = _runtimes[pid] as Dictionary
		var p: Dictionary = rt["profile"] as Dictionary
		var want: bool = active_ids.has(pid)
		var target_alpha: float = 0.0
		if want:
			target_alpha = float(p.get("opacity_night", 0.6)) if is_night else float(p.get("opacity_day", 0.0))
		var cur_alpha: float = float(rt["alpha"])
		if delta > 0.0:
			cur_alpha = move_toward(cur_alpha, target_alpha, fade_step)
		rt["alpha"] = cur_alpha
		var sprites: Array = rt["sprites"] as Array
		if cur_alpha <= 0.002:
			for sp_var: Variant in sprites:
				var sp: Sprite2D = sp_var as Sprite2D
				if is_instance_valid(sp):
					sp.visible = false
			continue
		_animate_profile(rt, p, hull_rect, cs, cur_alpha, delta)


func _animate_profile(
	rt: Dictionary, p: Dictionary, hull_rect: Rect2, cs: float, alpha: float, delta: float
) -> void:
	var sprites: Array = rt["sprites"] as Array
	var phases: Array = rt["phases"] as Array
	var motion: Dictionary = p.get("motion", {}) as Dictionary
	var mode: String = str(p.get("render_mode", "pulse_overlay"))
	var base_scale: float = float(motion.get("scale", 1.0))
	var tint_str: String = str(p.get("tint", "#ffffff"))
	var tint: Color = Color.html(tint_str) if Color.html_is_valid(tint_str) else Color.WHITE
	var y_offset: float = float(motion.get("y_offset_px", 0.0))
	var anchor: String = str(motion.get("vertical_anchor", "waterline"))
	var anchor_y: float = hull_rect.end.y + y_offset
	match anchor:
		"top":
			anchor_y = hull_rect.position.y - cs * 1.4 + y_offset
		"upper":
			anchor_y = hull_rect.position.y - cs * 0.5 + y_offset
		"sky":
			anchor_y = hull_rect.get_center().y - cs * 0.8 + y_offset

	var pulse_min: float = float(motion.get("pulse_min", 0.85))
	var pulse_max: float = float(motion.get("pulse_max", 1.0))
	var pulse_hz: float = float(motion.get("pulse_hz", 0.5))
	var sway_amp: float = float(motion.get("sway_amp", 8.0))
	var sway_hz: float = float(motion.get("sway_hz", 0.4))
	var tension: float = 1.0 + _crisis_pulse * 0.35

	match mode:
		"tiled_scroll":
			var scroll_x: float = float(motion.get("scroll_speed_x", 16.0))
			var count: int = sprites.size()
			var tex_w: float = (sprites[0] as Sprite2D).texture.get_width() * base_scale
			var span: float = maxf(tex_w * float(count), hull_rect.size.x + cs * 8.0)
			var start_x: float = hull_rect.get_center().x - span * 0.5
			for i: int in range(count):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var raw_x: float = float(i) * (span / float(count)) + _time * scroll_x
				var px: float = start_x + fposmod(raw_x, span)
				var py: float = anchor_y + sin(_time * TAU * sway_hz + ph) * sway_amp
				var mod_a: float = alpha * lerpf(pulse_min, pulse_max, 0.5 + 0.5 * sin(_time * TAU * pulse_hz + ph)) * tension
				sp.position = Vector2(px, py)
				sp.scale = Vector2(base_scale, base_scale)
				sp.flip_h = false
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true

		"drift_sway":
			var flank_px: float = float(motion.get("flank_offset_cells", 1.6)) * cs
			for i: int in range(sprites.size()):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var base_x: float = (hull_rect.position.x - flank_px) if side < 0.0 else (hull_rect.end.x + flank_px)
				var px: float = base_x + sin(_time * TAU * sway_hz + ph) * sway_amp
				var py: float = anchor_y + cos(_time * TAU * sway_hz * 0.8 + ph) * (sway_amp * 0.55)
				var mod_a: float = alpha * lerpf(pulse_min, pulse_max, 0.5 + 0.5 * sin(_time * TAU * pulse_hz + ph)) * tension
				sp.position = Vector2(px, py)
				sp.scale = Vector2(base_scale, base_scale)
				sp.flip_h = side > 0.0
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true

		"ambient_particles":
			var scroll_x2: float = float(motion.get("scroll_speed_x", 14.0))
			var count2: int = sprites.size()
			var span2: float = hull_rect.size.x + cs * 8.0
			var start_x2: float = hull_rect.get_center().x - span2 * 0.5
			for i: int in range(count2):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var raw_x: float = float(i) * (span2 / float(count2)) + _time * scroll_x2 * (0.8 + 0.12 * float(i % 3))
				var px: float = start_x2 + fposmod(raw_x, span2)
				var py: float = anchor_y + sin(_time * TAU * sway_hz + ph) * sway_amp
				var s_mult: float = 0.86 + 0.18 * sin(_time * TAU * pulse_hz + ph)
				var mod_a: float = alpha * lerpf(pulse_min, pulse_max, 0.5 + 0.5 * sin(_time * TAU * pulse_hz + ph)) * tension
				sp.position = Vector2(px, py)
				sp.scale = Vector2(base_scale * s_mult, base_scale * s_mult)
				sp.flip_h = (i % 2 == 1)
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true

		"surge_flash":
			var timer: float = float(rt["flash_timer"]) - delta
			var env: float = float(rt["flash_env"])
			var offsets: Array = rt["flash_x_offsets"] as Array
			if timer <= 0.0:
				var fmin: float = maxf(float(motion.get("flash_interval_min", 2.4)), 0.5)
				var fmax: float = maxf(float(motion.get("flash_interval_max", 4.5)), fmin)
				timer = _rng.randf_range(fmin, fmax)
				env = 1.0
				for i: int in range(offsets.size()):
					offsets[i] = _rng.randf_range(-0.48, 0.48)
			elif delta > 0.0:
				env = maxf(0.0, env - delta * 1.45)
			rt["flash_timer"] = timer
			rt["flash_env"] = env
			var flank_opt: float = float(motion.get("flank_offset_cells", 0.0)) * cs
			for i: int in range(sprites.size()):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var px: float = hull_rect.get_center().x + float(offsets[i]) * hull_rect.size.x
				if flank_opt > 0.0:
					var side: float = -1.0 if (i % 2 == 0) else 1.0
					px = (hull_rect.position.x - flank_opt) if side < 0.0 else (hull_rect.end.x + flank_opt)
					sp.flip_h = side > 0.0
				else:
					px += sin(_time * TAU * 0.25 + ph) * (sway_amp * 0.08)
					sp.flip_h = (i % 2 == 1)
				var py: float = anchor_y + sin(_time * TAU * sway_hz + ph) * (sway_amp * 0.25 if flank_opt > 0.0 else 0.0)
				var flash_a: float = alpha * lerpf(pulse_min, pulse_max, env) * tension
				sp.position = Vector2(px, py)
				var sc: float = base_scale * (0.94 + 0.14 * env)
				sp.scale = Vector2(sc, sc)
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(flash_a, 0.0, 1.0))
				sp.visible = flash_a > 0.01

		_: # "pulse_overlay"
			for i: int in range(sprites.size()):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var px: float = hull_rect.get_center().x + sin(_time * TAU * sway_hz + ph) * sway_amp
				var py: float = anchor_y + cos(_time * TAU * sway_hz * 0.7 + ph) * (sway_amp * 0.35)
				var sc: float = base_scale * (0.95 + 0.08 * sin(_time * TAU * pulse_hz + ph))
				var mod_a: float = alpha * lerpf(pulse_min, pulse_max, 0.5 + 0.5 * sin(_time * TAU * pulse_hz + ph)) * tension
				sp.position = Vector2(px, py)
				sp.scale = Vector2(sc, sc)
				sp.flip_h = false
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true
