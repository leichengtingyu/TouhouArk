class_name WeatherAtmosphereOverlay
extends Node2D
## 独立前景天气氛围层（z_index = 25，零鼠标拦截，零具体天气 ID 硬编码）。
## 高于 CREW(15)/HULL_FORE(20)/BUBBLE(22)/SEA_FRONT(23)，低于 UI_PREVIEW(30)/HAZARD(31)/WATER_LABEL(32)/HUD。
## - 浓雾：半透明青灰雾幕 + 流动雾带 + 以船长实时世界坐标为中心的柔和暖色提灯清亮圈（3.2×cell_size）；
## - 鬼火灵潮：沿 1F 底舱水线漂浮的幽青灵火微光与高涨潮线；
## - 寒潮 / 浮木：轻量斜雪粒 / 外缘淡蓝霜边或藻绿暗涌提示；白昼与结算瞬间归零。

const OVERLAY_Z_INDEX: int = 25
const LANTERN_RADIUS_CELLS: float = 3.2

var _grid: GridModel = null
var _ops: M2DeckOps = null
var _player: Player = null
var _time: float = 0.0

var _is_night: bool = false
var _fog_intensity: float = 0.0
var _tide_intensity: float = 0.0
var _cold_intensity: float = 0.0
var _algae_intensity: float = 0.0
var _lookout_bonus: int = 0

var _lantern_shader_mat: ShaderMaterial = null
var _fog_rect: ColorRect = null


func setup(grid: GridModel, ops: M2DeckOps, player: Player) -> void:
	_grid = grid
	_ops = ops
	_player = player
	z_index = OVERLAY_Z_INDEX
	_ensure_fog_node()
	queue_redraw()


func _ensure_fog_node() -> void:
	if _fog_rect != null and is_instance_valid(_fog_rect):
		return
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec2 lantern_uv = vec2(0.5, 0.5);
uniform vec2 rect_size = vec2(1024.0, 640.0);
uniform float lantern_radius_px = 204.8;
uniform float anim_time = 0.0;

void fragment() {
	vec2 pos_px = UV * rect_size;
	float dist = length(pos_px - lantern_uv * rect_size);
	float inner_r = lantern_radius_px * 0.42;
	float outer_r = lantern_radius_px;
	float clear_mask = smoothstep(inner_r, outer_r, dist);
	float wave = 0.06 * sin(UV.y * 18.0 + anim_time * 0.55 + sin(UV.x * 9.0 - anim_time * 0.35));
	float drift = 0.05 * cos(UV.x * 14.0 - anim_time * 0.42 + UV.y * 6.0);
	float fog_alpha = clamp((0.68 + wave + drift) * intensity * clear_mask, 0.0, 0.86);
	vec3 fog_color = mix(vec3(0.06, 0.11, 0.15), vec3(0.10, 0.17, 0.22), 0.5 + 0.5 * sin(UV.y * 10.0 + anim_time * 0.3));
	float lantern_glow = (1.0 - smoothstep(0.0, outer_r * 0.98, dist)) * 0.20 * intensity;
	vec3 out_rgb = mix(fog_color, vec3(1.0, 0.88, 0.62), lantern_glow * 2.2);
	COLOR = vec4(out_rgb, max(fog_alpha, lantern_glow * 0.55));
}
"""
	_lantern_shader_mat = ShaderMaterial.new()
	_lantern_shader_mat.shader = shader
	_fog_rect = ColorRect.new()
	_fog_rect.name = "FogCurtain"
	_fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_rect.material = _lantern_shader_mat
	_fog_rect.color = Color(1, 1, 1, 1)
	_fog_rect.visible = false
	add_child(_fog_rect)


func clear_all() -> void:
	_is_night = false
	_fog_intensity = 0.0
	_tide_intensity = 0.0
	_cold_intensity = 0.0
	_algae_intensity = 0.0
	_lookout_bonus = 0
	if _fog_rect != null:
		_fog_rect.visible = false
	queue_redraw()


func set_weather_state(
	is_night: bool,
	fog_intensity: float,
	tide_intensity: float = 0.0,
	cold_intensity: float = 0.0,
	algae_intensity: float = 0.0,
	lookout_bonus: int = 0
) -> void:
	_is_night = is_night
	if not _is_night:
		clear_all()
		return
	_fog_intensity = clampf(fog_intensity, 0.0, 1.0)
	_tide_intensity = clampf(tide_intensity, 0.0, 1.0)
	_cold_intensity = clampf(cold_intensity, 0.0, 1.0)
	_algae_intensity = clampf(algae_intensity, 0.0, 1.0)
	_lookout_bonus = maxi(lookout_bonus, 0)
	_sync_fog_rect()
	queue_redraw()


func set_lookout_bonus(bonus: int) -> void:
	_lookout_bonus = maxi(bonus, 0)
	_sync_fog_rect()


func get_fog_intensity() -> float:
	return _fog_intensity if _is_night else 0.0


func get_tide_intensity() -> float:
	return _tide_intensity if _is_night else 0.0


func get_cold_intensity() -> float:
	return _cold_intensity if _is_night else 0.0


func get_algae_intensity() -> float:
	return _algae_intensity if _is_night else 0.0


func is_fog_visible() -> bool:
	return _fog_rect != null and _fog_rect.visible


func get_lantern_radius_px() -> float:
	var cs: float = float(_grid.cell_size) if _grid != null else 64.0
	return cs * (LANTERN_RADIUS_CELLS + float(_lookout_bonus) * 0.9)


func _process(delta: float) -> void:
	if not _is_night:
		return
	if _fog_intensity <= 0.001 and _tide_intensity <= 0.001 and _cold_intensity <= 0.001 and _algae_intensity <= 0.001:
		return
	_time += delta
	_sync_fog_rect()
	queue_redraw()


func _compute_world_rect() -> Rect2:
	if _grid == null:
		return Rect2(-256, -256, 1536, 1024)
	var cs: float = float(_grid.cell_size)
	var pad_x: float = cs * 4.0
	var pad_top: float = cs * 3.0
	var pad_bot: float = cs * 2.5
	var top_y: float = -float(_grid.top_extent) * cs - pad_top
	var bot_y: float = float(_grid.height) * cs + pad_bot
	return Rect2(-pad_x, top_y, float(_grid.width) * cs + pad_x * 2.0, bot_y - top_y)


func get_fog_coverage_rect() -> Rect2:
	var local_to_screen: Transform2D = get_global_transform_with_canvas()
	var visible_world: Rect2 = (local_to_screen.affine_inverse() * get_viewport_rect()).grow(4.0)
	return _compute_world_rect().merge(visible_world)


func _sync_fog_rect() -> void:
	_ensure_fog_node()
	if _fog_rect == null or _lantern_shader_mat == null:
		return
	if not _is_night or _fog_intensity <= 0.001:
		_fog_rect.visible = false
		return
	var r: Rect2 = get_fog_coverage_rect()
	_fog_rect.position = r.position
	_fog_rect.size = r.size
	_fog_rect.visible = true
	var lantern_world: Vector2 = _player.get_body_center() if (_player != null and is_instance_valid(_player)) else r.get_center()
	var uv := Vector2(
		clampf((lantern_world.x - r.position.x) / maxf(r.size.x, 1.0), 0.0, 1.0),
		clampf((lantern_world.y - r.position.y) / maxf(r.size.y, 1.0), 0.0, 1.0)
	)
	_lantern_shader_mat.set_shader_parameter("intensity", _fog_intensity)
	_lantern_shader_mat.set_shader_parameter("lantern_uv", uv)
	_lantern_shader_mat.set_shader_parameter("rect_size", r.size)
	_lantern_shader_mat.set_shader_parameter("lantern_radius_px", get_lantern_radius_px())
	_lantern_shader_mat.set_shader_parameter("anim_time", _time)


func _draw() -> void:
	if not _is_night or _grid == null:
		return
	var cs: float = float(_grid.cell_size)
	if _tide_intensity > 0.001:
		_draw_tide_glow(cs)
	if _cold_intensity > 0.001:
		_draw_frost_chill(cs)
	if _algae_intensity > 0.001:
		_draw_algae_drift(cs)


func _draw_tide_glow(cs: float) -> void:
	var deck_floor_y: float = float(_grid.height - 1) * cs
	if _ops != null and not _ops.get_decks().is_empty():
		var bottom: M2DeckOps.DeckInfo = _ops.get_decks()[0]
		deck_floor_y = float(bottom.floor_row + 1) * cs
	var left_x: float = cs * 0.5
	var right_x: float = float(_grid.width) * cs - cs * 0.5
	if _ops != null:
		var cols: Array[int] = _ops.get_built_columns(0)
		if not cols.is_empty():
			left_x = float(cols[0]) * cs
			right_x = float(cols[cols.size() - 1] + 1) * cs
	var tide_y: float = deck_floor_y - cs * (0.28 + 0.06 * sin(_time * 1.4))
	var glow_col := Color(0.24, 0.90, 0.78, 0.34 * _tide_intensity)
	var line_col := Color(0.46, 1.0, 0.90, 0.62 * _tide_intensity)
	draw_rect(Rect2(left_x - cs * 0.6, tide_y, (right_x - left_x) + cs * 1.2, cs * 0.85), glow_col)
	draw_line(Vector2(left_x - cs * 0.8, tide_y), Vector2(right_x + cs * 0.8, tide_y), line_col, 2.5, true)
	var orb_count: int = maxi(4, int((right_x - left_x) / (cs * 1.3)))
	for i: int in range(orb_count):
		var t: float = float(i) / maxf(float(orb_count - 1), 1.0)
		var ox: float = lerpf(left_x - cs * 0.2, right_x + cs * 0.2, t) + sin(_time * 0.9 + float(i) * 1.7) * (cs * 0.18)
		var oy: float = tide_y - cs * (0.14 + 0.18 * (0.5 + 0.5 * sin(_time * 1.8 + float(i) * 2.3)))
		var r: float = 3.5 + 1.8 * sin(_time * 2.4 + float(i))
		draw_circle(Vector2(ox, oy), r * 2.1, Color(0.22, 0.86, 0.74, 0.18 * _tide_intensity))
		draw_circle(Vector2(ox, oy), r, Color(0.68, 1.0, 0.94, 0.72 * _tide_intensity))


func _draw_frost_chill(cs: float) -> void:
	var r: Rect2 = _compute_world_rect()
	var flake_col := Color(0.84, 0.95, 1.0, 0.42 * _cold_intensity)
	var count: int = 28
	for i: int in range(count):
		var seed_x: float = fmod(float(i * 197 + 31), maxf(r.size.x, 1.0))
		var seed_y: float = fmod(float(i * 131 + 17), maxf(r.size.y, 1.0))
		var px: float = r.position.x + fposmod(seed_x - _time * (48.0 + float(i % 5) * 9.0), maxf(r.size.x, 1.0))
		var py: float = r.position.y + fposmod(seed_y + _time * (64.0 + float(i % 4) * 11.0), maxf(r.size.y, 1.0))
		draw_line(Vector2(px, py), Vector2(px - 6.0, py + 8.0), flake_col, 1.4, true)
	if _ops != null and not _ops.get_decks().is_empty():
		var frost_col := Color(0.58, 0.86, 1.0, 0.24 * _cold_intensity)
		for deck: M2DeckOps.DeckInfo in _ops.get_decks():
			var cols: Array[int] = _ops.get_built_columns(deck.index)
			if cols.is_empty():
				continue
			var y_top: float = float(deck.window_row) * cs
			var h: float = cs * 2.0
			draw_rect(Rect2(float(cols[0]) * cs, y_top, 6.0, h), frost_col)
			draw_rect(Rect2(float(cols[cols.size() - 1] + 1) * cs - 6.0, y_top, 6.0, h), frost_col)


func _draw_algae_drift(cs: float) -> void:
	var deck_floor_y: float = float(_grid.height - 1) * cs
	if _ops != null and not _ops.get_decks().is_empty():
		deck_floor_y = float(_ops.get_decks()[0].floor_row + 1) * cs
	var left_x: float = cs * 0.5
	var right_x: float = float(_grid.width) * cs - cs * 0.5
	var col := Color(0.24, 0.52, 0.36, 0.28 * _algae_intensity)
	for i: int in range(6):
		var sx: float = lerpf(left_x, right_x, fposmod(float(i) / 6.0 + _time * 0.03, 1.0))
		var sy: float = deck_floor_y + sin(_time * 1.1 + float(i) * 1.4) * (cs * 0.08)
		draw_rect(Rect2(sx - cs * 0.22, sy - 3.0, cs * 0.44, 6.0), col)
