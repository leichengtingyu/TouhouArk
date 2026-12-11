class_name CrewArtLibrary
extends RefCounted
## 同伴立绘解析器（纯表现层，零角色硬编码、零运行态）。
##
## 职责边界：
## - 只读读取美术清单 sprites 段并缓存可用贴图，供 CompanionActor 按 `<角色卡 art_key>_<姿势后缀>` 约定取图；
## - 清单缺条目 / 贴图缺失或加载失败一律不缓存，由调用方自动回退白盒；
## - 不持有任何游戏运行态，不引用任何具体角色 ID，也不触碰任何逻辑与碰撞判定。

const ART_MANIFEST_PATH: String = "res://data/art_manifest.json"

var _entries: Dictionary = {}


## 读取美术清单并缓存可用贴图；返回成功缓存的条目数。
func load_from_manifest(path: String = ART_MANIFEST_PATH) -> int:
	_entries.clear()
	var manifest: Dictionary = ConfigLoader.load_dict(path)
	if manifest.is_empty():
		return 0
	var sprites: Dictionary = ConfigLoader.get_dict(manifest, "sprites")
	var loaded: int = 0
	for raw_key: Variant in sprites.keys():
		var key: String = str(raw_key)
		var raw_entry: Variant = sprites[raw_key]
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var texture_path: String = str(entry.get("texture", ""))
		if texture_path.is_empty():
			continue
		if not ResourceLoader.exists(texture_path):
			push_warning("CrewArtLibrary: 贴图不存在，回退白盒 -> %s" % texture_path)
			continue
		var texture: Texture2D = ResourceLoader.load(texture_path) as Texture2D
		if texture == null:
			push_warning("CrewArtLibrary: 贴图加载失败，回退白盒 -> %s" % texture_path)
			continue
		var art_scale: Vector2 = Vector2.ONE
		var scale_value: Variant = entry.get("scale", [1.0, 1.0])
		if scale_value is Array and (scale_value as Array).size() >= 2:
			var scale_array: Array = scale_value as Array
			art_scale = Vector2(float(scale_array[0]), float(scale_array[1]))
		_entries[key] = {
			"texture": texture,
			"scale": art_scale,
			"anchor": str(entry.get("anchor", "bottom_center")),
			"z_index": int(entry.get("z_index", 0)),
		}
		loaded += 1
	return loaded


## 清单里是否有这条贴图条目。
func has_entry(key: String) -> bool:
	return _entries.has(key)


## 取贴图；缺条目返回 null（调用方回退白盒）。
func get_texture(key: String) -> Texture2D:
	if not _entries.has(key):
		return null
	return _entries[key]["texture"] as Texture2D


## 取清单声明的显示缩放；缺条目返回 1:1。
func get_scale(key: String) -> Vector2:
	if not _entries.has(key):
		return Vector2.ONE
	return _entries[key]["scale"] as Vector2


## 取清单声明的锚点；缺条目返回底边中心。
func get_anchor(key: String) -> String:
	if not _entries.has(key):
		return "bottom_center"
	return str(_entries[key]["anchor"])


## 取清单声明的渲染层级；缺条目返回 0。
func get_z_index(key: String) -> int:
	if not _entries.has(key):
		return 0
	return int(_entries[key].get("z_index", 0))


## 当前成功缓存的条目数（自检与调试用）。
func get_entry_count() -> int:
	return _entries.size()
