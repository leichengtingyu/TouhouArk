class_name WeatherVfxLayer
extends Node2D
## 纯数据驱动的浮世绘灾难 / 海况 VFX 分层渲染器（零天气 ID 硬编码，零鼠标拦截）。
## 层级规划：
## - sky_back    (z=2)：船后天海层（落雷 / 主浓雾幕墙）
## - sea_mid     (z=2，节点位于 GridView 之前)：船后远海与水线中景层（巨浪墙 / 浅漏斗漩涡 / 暗礁 / 浮木），严格位于船头/船尾 HULL_BACK(2)、船舱 CABIN_WALL(4) 与前景海浪 SEA_FRONT(23) 之后
## - sea_surface (z=24)：保留兼容槽位
## - screen_fore (z=24)：船前轻薄边缘氛围层（顶部冰凌 / 侧翼狐火 / 侧翼轻雾），严格低于 UI_PREVIEW(30)/HAZARD(31)/WATER_LABEL(32)/HUD。

const CONFIG_PATH := "res://data/weather_vfx.json"
const DEFAULT_FADE_SEC := 0.65
const EDGE_FADE_SHADER_CODE := """
shader_type canvas_item;
uniform float edge_fade_x : hint_range(0.0, 0.5) = 0.0;
uniform float bottom_fade_y : hint_range(0.0, 0.5) = 0.0;

void fragment() {
	float fade = 1.0;
	if (edge_fade_x > 0.001) {
		fade *= smoothstep(0.0, edge_fade_x, UV.x) * smoothstep(0.0, edge_fade_x, 1.0 - UV.x);
	}
	if (bottom_fade_y > 0.001) {
		fade *= smoothstep(0.0, bottom_fade_y, 1.0 - UV.y);
	}
	COLOR.a *= fade;
}
"""
const EDGE_FADE_ADD_SHADER_CODE := """
shader_type canvas_item;
render_mode blend_add;
uniform float edge_fade_x : hint_range(0.0, 0.5) = 0.0;
uniform float bottom_fade_y : hint_range(0.0, 0.5) = 0.0;

void fragment() {
	float fade = 1.0;
	if (edge_fade_x > 0.001) {
		fade *= smoothstep(0.0, edge_fade_x, UV.x) * smoothstep(0.0, edge_fade_x, 1.0 - UV.x);
	}
	if (bottom_fade_y > 0.001) {
		fade *= smoothstep(0.0, bottom_fade_y, 1.0 - UV.y);
	}
	COLOR.a *= fade;
}
"""

static var _cached_config: Dictionary = {}
static var _cached_textures: Dictionary = {}
static var _edge_fade_shader: Shader = null
static var _edge_fade_add_shader: Shader = null

var _grid: GridModel = null
var _ops: M2DeckOps = null
var _weather: WeatherSystem = null
var _cycle: GameCycle = null

var _fade_duration: float = DEFAULT_FADE_SEC
var _layer_z: Dictionary = {
	"sky_back": 2,
	"sea_mid": 2,
	"sea_surface": 24,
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
	for slot: String in ["sky_back", "sea_mid", "sea_surface", "screen_fore"]:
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
		for n_var: Variant in rt.get("pivots", []) as Array:
			if n_var is Node and is_instance_valid(n_var):
				(n_var as Node).queue_free()
		for sp_var: Variant in rt.get("sprites", []) as Array:
			if sp_var is Node and is_instance_valid(sp_var):
				(sp_var as Node).queue_free()
		for sp2_var: Variant in rt.get("secondary_sprites", []) as Array:
			if sp2_var is Node and is_instance_valid(sp2_var):
				(sp2_var as Node).queue_free()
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
		var mat: Material = _create_profile_material(p, motion)
		var use_pivot: bool = float(motion.get("perspective_squash_y", 0.0)) > 0.0
		var sprites: Array[Sprite2D] = []
		var pivots: Array[Node2D] = []
		var phases: Array[float] = []
		var size_mults: Array[float] = []
		var height_fracs: Array[float] = []
		for i: int in range(count):
			var sp := Sprite2D.new()
			sp.name = "Vfx_%s_%d" % [pid, i]
			sp.texture = tex
			sp.centered = true
			sp.visible = false
			if mat != null:
				sp.material = mat
			if use_pivot:
				var pivot := Node2D.new()
				pivot.name = "VfxPivot_%s_%d" % [pid, i]
				pivot.visible = false
				parent_node.add_child(pivot)
				pivot.add_child(sp)
				pivots.append(pivot)
			else:
				parent_node.add_child(sp)
			sprites.append(sp)
			phases.append(float(i) * (TAU / maxf(float(count), 1.0)) + _rng.randf_range(0.0, 0.85))
			size_mults.append(_rng.randf_range(0.76, 1.18))
			height_fracs.append(_rng.randf_range(-0.5, 0.5))

		# 可选第二层轻雾带（例如双层不同流速的浮世云雾）
		var sec_sprites: Array[Sprite2D] = []
		var sec_phases: Array[float] = []
		var sec_cfg_var: Variant = p.get("secondary_layer", null)
		if sec_cfg_var is Dictionary:
			var sec_cfg: Dictionary = sec_cfg_var as Dictionary
			var sec_slot: String = str(sec_cfg.get("layer_slot", "screen_fore"))
			var sec_parent: Node2D = _layer_nodes.get(sec_slot, parent_node) as Node2D
			var sec_count: int = maxi(int(sec_cfg.get("instance_count", 2)), 1)
			for j: int in range(sec_count):
				var sp2 := Sprite2D.new()
				sp2.name = "VfxSec_%s_%d" % [pid, j]
				sp2.texture = tex
				sp2.centered = true
				sp2.visible = false
				sec_parent.add_child(sp2)
				sec_sprites.append(sp2)
				sec_phases.append(float(j) * PI + _rng.randf_range(0.2, 0.9))

		_runtimes[pid] = {
			"profile": p,
			"sprites": sprites,
			"pivots": pivots,
			"phases": phases,
			"size_mults": size_mults,
			"height_fracs": height_fracs,
			"secondary_sprites": sec_sprites,
			"secondary_phases": sec_phases,
			"alpha": 0.0,
			"flash_timer": _rng.randf_range(0.4, 1.2),
			"flash_env": 0.0,
			"flash_x_offsets": _make_initial_offsets(count),
			"surge_active": false,
			"surge_progress": 0.0,
			"surge_cooldown": 0.4,
			"surge_side": -1,
		}


func _create_profile_material(p: Dictionary, motion: Dictionary) -> Material:
	var edge_x: float = clampf(float(p.get("edge_fade_x", motion.get("edge_fade_x", 0.0))), 0.0, 0.49)
	var bot_y: float = clampf(float(p.get("bottom_fade_y", motion.get("bottom_fade_y", 0.0))), 0.0, 0.49)
	var is_add: bool = str(p.get("blend_mode", "mix")) == "add"
	if edge_x > 0.001 or bot_y > 0.001:
		var shader: Shader = null
		if is_add:
			if _edge_fade_add_shader == null:
				_edge_fade_add_shader = Shader.new()
				_edge_fade_add_shader.code = EDGE_FADE_ADD_SHADER_CODE
			shader = _edge_fade_add_shader
		else:
			if _edge_fade_shader == null:
				_edge_fade_shader = Shader.new()
				_edge_fade_shader.code = EDGE_FADE_SHADER_CODE
			shader = _edge_fade_shader
		var smat := ShaderMaterial.new()
		smat.shader = shader
		smat.set_shader_parameter("edge_fade_x", edge_x)
		smat.set_shader_parameter("bottom_fade_y", bot_y)
		return smat
	if is_add:
		var cmat := CanvasItemMaterial.new()
		cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		return cmat
	return null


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
			var mode: String = str(p.get("render_mode", ""))
			if mode == "surge_flash":
				rt["flash_env"] = 1.0
			elif mode == "surge_wave" and not bool(rt.get("surge_active", false)):
				rt["surge_cooldown"] = 0.05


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
		var mode: String = str(p.get("render_mode", ""))
		# F1 预览体验增强：周期类 VFX 立即归零冷却（<= 0.15s 内演示首波），无需干等。
		if mode == "surge_flash":
			rt["flash_env"] = 1.0
			rt["flash_timer"] = 0.10
		elif mode == "surge_wave":
			rt["surge_active"] = true
			rt["surge_progress"] = 0.22
			rt["surge_cooldown"] = 0.0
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
	var rt: Dictionary = _runtimes[profile_id] as Dictionary
	var pivots: Array = rt.get("pivots", []) as Array
	if not pivots.is_empty():
		for pv: Node2D in pivots:
			if is_instance_valid(pv):
				out.append(pv.position)
		return out
	for sp: Sprite2D in rt.get("sprites", []) as Array:
		if is_instance_valid(sp):
			out.append(sp.position)
	return out


func get_profile_pivot_nodes(profile_id: String) -> Array[Node2D]:
	var out: Array[Node2D] = []
	if not _runtimes.has(profile_id):
		return out
	for pv: Node2D in (_runtimes[profile_id] as Dictionary).get("pivots", []) as Array:
		if is_instance_valid(pv):
			out.append(pv)
	return out


func get_profile_sprites(profile_id: String) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	if not _runtimes.has(profile_id):
		return out
	for sp: Sprite2D in (_runtimes[profile_id] as Dictionary).get("sprites", []) as Array:
		if is_instance_valid(sp):
			out.append(sp)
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


func _compute_visible_world_rect(fallback_hull: Rect2, cs: float) -> Rect2:
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var vp_sz: Vector2 = vp.get_visible_rect().size
			var cam: Camera2D = vp.get_camera_2d()
			if cam != null and vp_sz.x > 0.0 and vp_sz.y > 0.0:
				if cam.has_method("get_visible_world_rect"):
					return cam.call("get_visible_world_rect", vp_sz)
				var z: float = maxf(cam.zoom.x, 0.05)
				var world_sz: Vector2 = vp_sz / z
				return Rect2(cam.get_screen_center_position() - world_sz * 0.5, world_sz)
	return Rect2(
		fallback_hull.position.x - cs * 5.0,
		fallback_hull.position.y - cs * 3.5,
		fallback_hull.size.x + cs * 10.0,
		fallback_hull.size.y + cs * 6.0
	)


func _update_visuals(delta: float) -> void:
	var active_ids: Array[String] = get_active_profile_ids()
	var is_night: bool = (_cycle != null and _cycle.phase == GameCycle.Phase.NIGHT)
	if not _preview_profile_id.is_empty() and _preview_force_night:
		is_night = true
	var hull_rect: Rect2 = _compute_hull_span()
	var cs: float = float(_grid.cell_size) if _grid != null else 64.0
	var vis_rect: Rect2 = _compute_visible_world_rect(hull_rect, cs)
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
		var pivots: Array = rt["pivots"] as Array
		var sec_sprites: Array = rt["secondary_sprites"] as Array
		if cur_alpha <= 0.002:
			for sp_var: Variant in sprites:
				var sp: Sprite2D = sp_var as Sprite2D
				if is_instance_valid(sp):
					sp.visible = false
			for pv_var: Variant in pivots:
				var pv: Node2D = pv_var as Node2D
				if is_instance_valid(pv):
					pv.visible = false
			for sp2_var: Variant in sec_sprites:
				var sp2: Sprite2D = sp2_var as Sprite2D
				if is_instance_valid(sp2):
					sp2.visible = false
			continue
		_animate_profile(rt, p, hull_rect, vis_rect, cs, cur_alpha, delta)


func _animate_profile(
	rt: Dictionary, p: Dictionary, hull_rect: Rect2, vis_rect: Rect2, cs: float, alpha: float, delta: float
) -> void:
	var sprites: Array = rt["sprites"] as Array
	var pivots: Array = rt["pivots"] as Array
	var phases: Array = rt["phases"] as Array
	var size_mults: Array = rt["size_mults"] as Array
	var height_fracs: Array = rt["height_fracs"] as Array
	var motion: Dictionary = p.get("motion", {}) as Dictionary
	var mode: String = str(p.get("render_mode", "pulse_overlay"))
	var base_scale: float = float(motion.get("scale", 1.0))
	var tint_str: String = str(p.get("tint", "#ffffff"))
	var tint: Color = Color.html(tint_str) if Color.html_is_valid(tint_str) else Color.WHITE
	var y_offset: float = float(motion.get("y_offset_px", 0.0))
	var anchor: String = str(motion.get("vertical_anchor", "waterline"))
	var anchor_y: float = hull_rect.end.y + y_offset
	match anchor:
		"viewport_top":
			anchor_y = vis_rect.position.y + y_offset
		"top":
			anchor_y = hull_rect.position.y - cs * 1.4 + y_offset
		"upper":
			anchor_y = hull_rect.position.y - cs * 0.5 + y_offset
		"waist":
			anchor_y = hull_rect.end.y - cs * 1.15 + y_offset
		"sky":
			anchor_y = hull_rect.get_center().y - cs * 0.8 + y_offset

	var pulse_min: float = float(motion.get("pulse_min", 0.85))
	var pulse_max: float = float(motion.get("pulse_max", 1.0))
	var pulse_hz: float = float(motion.get("pulse_hz", 0.5))
	var sway_amp: float = float(motion.get("sway_amp", 8.0))
	var sway_hz: float = float(motion.get("sway_hz", 0.4))
	var tension: float = 1.0 + _crisis_pulse * 0.35

	match mode:
		"static_edge_frost":
			# 静态边缘凝结：完全停掉横向滚动，紧贴镜头最顶边与左右上角，交替 flip_h + 高度微差避开月亮。
			var count: int = sprites.size()
			var lift_px: float = float(motion.get("center_lift_px", 24.0))
			var tex_h: float = float((sprites[0] as Sprite2D).texture.get_height())
			var span: float = maxf(vis_rect.size.x, hull_rect.size.x + cs * 8.0)
			for i: int in range(count):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var t: float = (float(i) + 0.5) / float(count)
				var center_dist: float = absf(t - 0.5) * 2.0 # 0=正中, 1=左右上角
				var edge_scale: float = base_scale * lerpf(0.72, 1.06, center_dist)
				var px: float = vis_rect.position.x + t * span
				var py: float = anchor_y + (tex_h * edge_scale * 0.42) - (1.0 - center_dist) * lift_px
				var glint: float = lerpf(pulse_min, pulse_max, 0.5 + 0.5 * sin(_time * TAU * pulse_hz + ph))
				var mod_a: float = alpha * glint * lerpf(0.78, 1.0, center_dist)
				sp.position = Vector2(px, py)
				sp.scale = Vector2(edge_scale, edge_scale)
				sp.rotation = 0.0
				sp.flip_h = (i % 2 == 1)
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true

		"surge_wave":
			# 巨浪浪墙：宽幅大尺度从水面涌起 -> 沿浪峰方向缓慢推进 -> 顶点滞留 -> 沉落回海面，下波交替 flip_h 打破重复感。
			var duration: float = maxf(float(motion.get("surge_duration_sec", 4.8)), 0.8)
			var active: bool = bool(rt.get("surge_active", false))
			var prog: float = float(rt.get("surge_progress", 0.0))
			var cd: float = float(rt.get("surge_cooldown", 0.0))
			var side_sign: int = int(rt.get("surge_side", -1))
			if active:
				prog += delta / duration
				if prog >= 1.0:
					active = false
					prog = 0.0
					var fmin: float = maxf(float(motion.get("flash_interval_min", 1.0)), 0.2)
					var fmax: float = maxf(float(motion.get("flash_interval_max", 2.0)), fmin)
					cd = _rng.randf_range(fmin, fmax)
					side_sign = -side_sign
			else:
				cd -= delta
				if cd <= 0.0:
					active = true
					prog = 0.0
			rt["surge_active"] = active
			rt["surge_progress"] = prog
			rt["surge_cooldown"] = cd
			rt["surge_side"] = side_sign

			var rise_depth: float = float(motion.get("rise_depth_px", 135.0))
			var push_px: float = float(motion.get("inward_push_px", 64.0))
			var env: float = 0.0
			if active:
				if prog < 0.32:
					env = smoothstep(0.0, 0.32, prog)
				elif prog < 0.64:
					env = 1.0
				else:
					env = 1.0 - smoothstep(0.64, 1.0, prog)
			if sprites.size() == 1:
				var sp: Sprite2D = sprites[0] as Sprite2D
				if not active or env <= 0.005:
					sp.visible = false
				else:
					var ph: float = float(phases[0])
					var tex_w: float = maxf(float(sp.texture.get_width()), 1.0)
					var tex_h: float = maxf(float(sp.texture.get_height()), 1.0)
					var vp_ratio: float = float(motion.get("viewport_width_ratio", 0.0))
					var wall_scale: float = base_scale
					if vp_ratio > 0.0:
						wall_scale = maxf(base_scale, (vis_rect.size.x * vp_ratio) / tex_w)
					var sc: float = wall_scale * lerpf(0.95, 1.03, env)
					var bottom_below: float = float(motion.get("bottom_below_waterline_px", 125.0))
					var py_peak: float = anchor_y + bottom_below - (tex_h * sc * 0.5)
					var push_dir: float = 1.0 if side_sign < 0 else -1.0
					var px: float = vis_rect.get_center().x + push_dir * push_px * (prog - 0.5) + sin(_time * TAU * sway_hz + ph) * (sway_amp * 0.35)
					var py: float = py_peak + rise_depth * (1.0 - env) + cos(_time * TAU * sway_hz + ph) * (sway_amp * 0.35)
					var mod_a: float = alpha * env * tension
					sp.position = Vector2(px, py)
					sp.scale = Vector2(sc, sc)
					sp.rotation = 0.0
					sp.flip_h = side_sign > 0
					sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
					sp.visible = true
			else:
				var flank_px: float = float(motion.get("flank_offset_cells", 2.6)) * cs
				var active_idx: int = 0 if side_sign < 0 else 1
				for i: int in range(sprites.size()):
					var sp: Sprite2D = sprites[i] as Sprite2D
					if not active or i != active_idx or env <= 0.005:
						sp.visible = false
						continue
					var ph: float = float(phases[i])
					var s_f: float = -1.0 if i == 0 else 1.0
					var base_x: float = (hull_rect.position.x - flank_px) if s_f < 0.0 else (hull_rect.end.x + flank_px)
					var px: float = base_x - s_f * push_px * env + sin(_time * TAU * sway_hz + ph) * (sway_amp * 0.4)
					var py: float = anchor_y + rise_depth * (1.0 - env) + cos(_time * TAU * sway_hz + ph) * (sway_amp * 0.35)
					var sc: float = base_scale * lerpf(0.84, 1.06, env)
					var mod_a: float = alpha * env * tension
					sp.position = Vector2(px, py)
					sp.scale = Vector2(sc, sc)
					sp.rotation = -s_f * 0.04 * (1.0 - env)
					sp.flip_h = s_f > 0.0
					sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
					sp.visible = true

		"sea_suction_sway":
			# 侧视海面暗涌吸卷：置于船体左/右外侧开阔海面，微幅上下起伏 + 极缓水平伸缩呼吸模拟涡流下陷吸卷。
			var flank_cells: float = float(motion.get("flank_offset_cells", 4.6))
			var flank_side: float = float(motion.get("flank_side", 1.0))
			var suction_x_amp: float = float(motion.get("suction_amp_x", 0.055))
			var suction_y_amp: float = float(motion.get("suction_amp_y", 0.035))
			for i: int in range(sprites.size()):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var side_f: float = (1.0 if flank_side >= 0.0 else -1.0) if (i % 2 == 0) else (-1.0 if flank_side >= 0.0 else 1.0)
				var disp_w: float = float(sp.texture.get_width()) * base_scale
				var base_x: float = 0.0
				if side_f > 0.0:
					var raw_r: float = hull_rect.end.x + flank_cells * cs
					var max_r: float = maxf(hull_rect.end.x + cs * 3.2, vis_rect.end.x - disp_w * 0.32)
					base_x = minf(raw_r, max_r)
				else:
					var raw_l: float = hull_rect.position.x - flank_cells * cs
					var min_l: float = minf(hull_rect.position.x - cs * 3.2, vis_rect.position.x + disp_w * 0.32)
					base_x = maxf(raw_l, min_l)
				var px: float = base_x + sin(_time * TAU * sway_hz * 0.65 + ph) * (sway_amp * 0.65)
				var py: float = anchor_y + sin(_time * TAU * sway_hz + ph) * sway_amp
				var suction_wave: float = sin(_time * TAU * pulse_hz + ph)
				var sx: float = base_scale * (1.0 + suction_x_amp * suction_wave)
				var sy: float = base_scale * (1.0 - suction_y_amp * suction_wave)
				var mod_a: float = alpha * lerpf(pulse_min, pulse_max, 0.5 + 0.5 * sin(_time * TAU * pulse_hz * 0.8 + ph)) * tension
				sp.position = Vector2(px, py)
				sp.scale = Vector2(sx, sy)
				sp.rotation = 0.0
				sp.flip_h = side_f < 0.0
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true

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
				sp.rotation = 0.0
				sp.flip_h = (i % 2 == 1)
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true

		"drift_sway":
			var flank_px: float = float(motion.get("flank_offset_cells", 1.8)) * cs
			var glide_x: float = float(motion.get("glide_speed_x", 0.0))
			var extra_cells_g: float = float(motion.get("glide_span_extra_cells", 10.0))
			var span_g: float = maxf(vis_rect.size.x + cs * 4.0, hull_rect.size.x + cs * extra_cells_g)
			var start_g: float = hull_rect.get_center().x - span_g * 0.5
			var inst_scales_g: Array = motion.get("instance_scales", []) as Array
			var inst_fracs_g: Array = motion.get("instance_x_fracs", []) as Array
			var inst_y_offs_g: Array = motion.get("instance_y_offsets", []) as Array
			for i: int in range(sprites.size()):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var sm: float = float(size_mults[i])
				var px: float = 0.0
				if absf(glide_x) > 0.01:
					var x_frac: float = float(inst_fracs_g[i]) if i < inst_fracs_g.size() else (float(i) / maxf(float(sprites.size()), 1.0))
					var raw_g: float = x_frac * span_g + _time * glide_x
					px = start_g + fposmod(raw_g, span_g)
				else:
					var side: float = -1.0 if (i % 2 == 0) else 1.0
					var base_x: float = (hull_rect.position.x - flank_px) if side < 0.0 else (hull_rect.end.x + flank_px)
					px = base_x + sin(_time * TAU * sway_hz + ph) * sway_amp
				var y_extra: float = float(inst_y_offs_g[i]) if i < inst_y_offs_g.size() else 0.0
				var py: float = anchor_y + y_extra + cos(_time * TAU * sway_hz * 0.8 + ph) * sway_amp
				var sc_mult: float = float(inst_scales_g[i]) if i < inst_scales_g.size() else lerpf(0.88, 1.12, clampf((sm - 0.76) / 0.42, 0.0, 1.0))
				var sc: float = base_scale * sc_mult
				var mod_a: float = alpha * lerpf(pulse_min, pulse_max, 0.5 + 0.5 * sin(_time * TAU * pulse_hz + ph)) * tension
				sp.position = Vector2(px, py)
				sp.scale = Vector2(sc, sc)
				sp.rotation = 0.0
				sp.flip_h = (i % 2 == 1)
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true

		"ambient_particles":
			var scroll_x2: float = float(motion.get("scroll_speed_x", 14.0))
			var drift_amp_x: float = float(motion.get("drift_amp_x", 0.0))
			var avoid_center: bool = bool(motion.get("avoid_center_band", false))
			var y_spread: float = float(motion.get("y_spread_px", 0.0))
			var rock_rad: float = deg_to_rad(float(motion.get("rock_deg", 0.0)))
			var flank_px2: float = float(motion.get("flank_offset_cells", 1.4)) * cs
			var count2: int = sprites.size()
			var extra_cells2: float = float(motion.get("glide_span_extra_cells", 8.0))
			var span2: float = (hull_rect.size.x + cs * 8.0) if avoid_center else maxf(vis_rect.size.x + cs * 4.0, hull_rect.size.x + cs * extra_cells2)
			var start_x2: float = hull_rect.get_center().x - span2 * 0.5
			var inst_scales2: Array = motion.get("instance_scales", []) as Array
			var inst_fracs2: Array = motion.get("instance_x_fracs", []) as Array
			for i: int in range(count2):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var sm: float = float(size_mults[i])
				var hf: float = float(height_fracs[i])
				var px: float = 0.0
				if avoid_center:
					# 散落排布在船体左右两翼，极少直穿中央船舱
					var side: float = -1.0 if (i % 2 == 0) else 1.0
					var slot_idx: float = float(i / 2)
					var base_flank: float = (hull_rect.position.x - flank_px2 - slot_idx * cs * 0.9) if side < 0.0 \
						else (hull_rect.end.x + flank_px2 + slot_idx * cs * 0.9)
					px = base_flank + sin(_time * TAU * (sway_hz * 0.65) + ph) * maxf(drift_amp_x, 22.0)
				else:
					var x_frac2: float = float(inst_fracs2[i]) if i < inst_fracs2.size() else (float(i) / float(count2))
					var raw_x: float = x_frac2 * span2 + _time * scroll_x2 * (0.82 + 0.14 * float(i % 3))
					px = start_x2 + fposmod(raw_x, span2)
				var py: float = anchor_y + hf * y_spread + sin(_time * TAU * sway_hz + ph * 1.2) * sway_amp
				var base_mult: float = float(inst_scales2[i]) if (not avoid_center and i < inst_scales2.size()) else sm
				var s_mult: float = base_mult * (0.90 + 0.14 * sin(_time * TAU * pulse_hz + ph))
				var mod_a: float = alpha * lerpf(pulse_min, pulse_max, 0.5 + 0.5 * sin(_time * TAU * pulse_hz + ph * 1.35)) * tension
				sp.position = Vector2(px, py)
				sp.scale = Vector2(base_scale * s_mult, base_scale * s_mult)
				sp.rotation = sin(_time * TAU * (sway_hz * 0.9) + ph) * rock_rad
				sp.flip_h = (i % 2 == 1)
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true

		"surge_flash":
			# 雷暴落雷标杆逻辑：保持零改动。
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

		_: # "pulse_overlay" (支持 2.5D 透视压扁容器 + 内层子精灵自转)
			var squash_y: float = float(motion.get("perspective_squash_y", 0.0))
			var stretch_x: float = float(motion.get("stretch_x", 1.0))
			var spin_speed: float = float(motion.get("spin_speed", 0.0))
			for i: int in range(sprites.size()):
				var sp: Sprite2D = sprites[i] as Sprite2D
				var ph: float = float(phases[i])
				var px: float = hull_rect.get_center().x + sin(_time * TAU * sway_hz + ph) * sway_amp
				var py: float = anchor_y + cos(_time * TAU * sway_hz * 0.7 + ph) * (sway_amp * 0.35)
				var breath: float = 0.95 + 0.08 * sin(_time * TAU * pulse_hz + ph)
				var mod_a: float = alpha * lerpf(pulse_min, pulse_max, 0.5 + 0.5 * sin(_time * TAU * pulse_hz + ph)) * tension
				sp.modulate = Color(tint.r, tint.g, tint.b, clampf(mod_a, 0.0, 1.0))
				sp.visible = true
				if squash_y > 0.0 and i < pivots.size():
					var pv: Node2D = pivots[i] as Node2D
					pv.position = Vector2(px, py)
					pv.scale = Vector2(base_scale * stretch_x * breath, base_scale * squash_y * breath)
					pv.visible = true
					sp.position = Vector2.ZERO
					sp.scale = Vector2.ONE
					sp.rotation = fmod(_time * spin_speed + ph, TAU)
				else:
					var sc: float = base_scale * breath
					sp.position = Vector2(px, py)
					sp.scale = Vector2(sc, sc)
					sp.flip_h = false

	# 可选第二层（例如双层不同流速的轻雾带）
	var sec_cfg_var: Variant = p.get("secondary_layer", null)
	var sec_sprites: Array = rt["secondary_sprites"] as Array
	var sec_phases: Array = rt["secondary_phases"] as Array
	if sec_cfg_var is Dictionary and not sec_sprites.is_empty():
		var sec_cfg: Dictionary = sec_cfg_var as Dictionary
		var sec_op: float = float(sec_cfg.get("opacity_night", 0.16))
		var base_op: float = maxf(float(p.get("opacity_night", 0.5)), 0.01)
		var sec_alpha: float = alpha * (sec_op / base_op)
		var sec_scale: float = float(sec_cfg.get("scale", 1.2))
		var sec_scroll: float = float(sec_cfg.get("scroll_speed_x", -6.5))
		var sec_sway: float = float(sec_cfg.get("sway_amp", 5.0))
		var sec_hz: float = float(sec_cfg.get("sway_hz", 0.16))
		var sec_y_off: float = float(sec_cfg.get("y_offset_px", -16.0))
		var sec_avoid: bool = bool(sec_cfg.get("avoid_center_band", true))
		var sec_y: float = hull_rect.end.y + sec_y_off
		for j: int in range(sec_sprites.size()):
			var sp2: Sprite2D = sec_sprites[j] as Sprite2D
			var ph2: float = float(sec_phases[j])
			var side2: float = -1.0 if (j % 2 == 0) else 1.0
			var base_x2: float = (hull_rect.position.x - cs * 2.2) if side2 < 0.0 else (hull_rect.end.x + cs * 2.2)
			var px2: float = base_x2 + sin(_time * 0.25 + ph2) * cs * 1.1 if sec_avoid \
				else hull_rect.get_center().x + fposmod(_time * sec_scroll + float(j) * cs * 6.0, cs * 14.0) - cs * 7.0
			var py2: float = sec_y + sin(_time * TAU * sec_hz + ph2) * sec_sway
			sp2.position = Vector2(px2, py2)
			sp2.scale = Vector2(sec_scale, sec_scale)
			sp2.flip_h = side2 > 0.0
			sp2.modulate = Color(tint.r, tint.g, tint.b, clampf(sec_alpha, 0.0, 1.0))
			sp2.visible = sec_alpha > 0.005
