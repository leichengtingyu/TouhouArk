extends Node2D
## 三景远景地标（鸟居 / 宝塔 / 古社）：独立于漂流道具的墨绘远景层。
## 贴图清单由配置段 ink_landmarks.textures 显式给出，不扫描目录；缺图或配置缺失时安全跳过。

const BAND_COUNT := 4

var _pool: Array[Texture2D] = []
var _surface: Callable
var _spacing: float = 0.0
var _speed: float = 0.0
var _parallax: float = 0.0
var _scale: float = 1.0
var _waterline_ratio: float = 1.0
var _opacity: float = 1.0
var _band: int = 0
var _world: Rect2
var _time: float = 0.0


## 读取配置并逐条显式加载贴图；任何一条缺图或类型不对只跳过该条。
func setup(config: Dictionary, surface: Callable) -> void:
	_pool.clear()
	_surface = surface
	_spacing = maxf(float(config.get("spacing", 0.0)), 0.0)
	_speed = float(config.get("speed", 0.0))
	_parallax = float(config.get("parallax", 0.0))
	_scale = maxf(float(config.get("scale", 0.0)), 0.0)
	_waterline_ratio = clampf(float(config.get("waterline_ratio", 1.0)), 0.0, 1.0)
	_opacity = clampf(float(config.get("opacity", 1.0)), 0.0, 1.0)
	_band = clampi(int(config.get("band", 0)), 0, BAND_COUNT - 1)
	var paths: Variant = config.get("textures", [])
	if not paths is Array:
		return
	for path_var: Variant in paths as Array:
		var path := str(path_var)
		if path == "" or not ResourceLoader.exists(path):
			continue
		var texture := ResourceLoader.load(path, "Texture2D") as Texture2D
		if texture != null:
			_pool.append(texture)


func update_sea(world: Rect2, seconds: float) -> void:
	_world = world
	_time = seconds
	queue_redraw()


## 当前视口内可见的地标（本地坐标）：按槽位轮换贴图，相邻槽位不会重复同一张。
func visible_landmarks() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _pool.is_empty() or not _surface.is_valid() or _spacing <= 0.0 or _scale <= 0.0:
		return result
	var start: float = _time * _speed - _world.position.x * _parallax
	var first := floori(-start / _spacing) - 1
	var last := ceili((_world.size.x - start) / _spacing) + 1
	for i in range(first, last):
		var texture: Texture2D = _pool[posmod(i, _pool.size())]
		var size := texture.get_size()
		var rect := Rect2(-size.x * _scale * 0.5, -size.y * _scale * _waterline_ratio, size.x * _scale, size.y * _scale)
		var x := start + i * _spacing
		var y := float(_surface.call(x, _band))
		result.append({"texture": texture, "rect": rect, "position": Vector2(x, y)})
	return result


func _draw() -> void:
	if _pool.is_empty() or not _surface.is_valid() or _spacing <= 0.0 or _scale <= 0.0:
		return
	var tint := Color(1.0, 1.0, 1.0, _opacity)
	for item: Dictionary in visible_landmarks():
		draw_set_transform(item.position, 0.0, Vector2.ONE)
		draw_texture_rect(item.texture, item.rect, false, tint)
	draw_set_transform(Vector2.ZERO)