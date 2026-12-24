class_name CrewArtLibrary
extends RefCounted
## 同伴立绘解析器（纯表现层，零角色硬编码、零运行态）。
##
## 职责边界：
## - 只读读取美术清单 sprites 段并缓存可用贴图，供 CompanionActor 按 `<角色卡 art_key>_<姿势后缀>` 约定取图；
## - 清单缺条目 / 贴图缺失或加载失败一律不缓存，由调用方自动回退白盒；
## - 不持有任何游戏运行态，不引用任何具体角色 ID，也不触碰任何逻辑与碰撞判定。

const ART_MANIFEST_PATH: String = "res://data/art_manifest.json"
const DOMAIN_SPRITE_DIRS: Array[String] = [
	"res://assets/sprites/blocks",
	"res://assets/sprites/crew",
]
const ALLOWED_IMAGE_EXTS: Array[String] = ["png", "webp", "jpg", "jpeg"]
## 角色立绘归一化基准身高（与 CompanionActor / Player 严格一致）。
const REFERENCE_VISUAL_HEIGHT_RATIO: float = 50.0 / 64.0
const BODY_HEIGHT_RATIO_MIN: float = 0.88
const BODY_COMP_TARGET_RATIO: float = 0.94
const BODY_COMP_MAX: float = 1.20

var _entries: Dictionary = {}
var _domain_entries: Dictionary = {}
var _duplicate_warnings: Array[String] = []
var _used_height_cache: Dictionary = {}
var _pose_metrics_cache: Dictionary = {}


## 读取美术清单并缓存可用贴图（返回清单条目数以保持 51 条基线兼容），同时递归索引域级贴图目录。
func load_from_manifest(path: String = ART_MANIFEST_PATH) -> int:
	_entries.clear()
	_domain_entries.clear()
	_duplicate_warnings.clear()
	_used_height_cache.clear()
	_pose_metrics_cache.clear()
	var manifest: Dictionary = ConfigLoader.load_dict(path)
	var loaded: int = 0
	if not manifest.is_empty():
		var sprites: Dictionary = ConfigLoader.get_dict(manifest, "sprites")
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
				"path": texture_path,
			}
			loaded += 1

	load_domain_sprites()
	return loaded


## 确定性递归扫描域级美术目录（blocks/ 与 crew/），以去扩展名文件名注册新键（绝不覆盖既有清单条目）。
func load_domain_sprites(dirs: Array[String] = DOMAIN_SPRITE_DIRS) -> int:
	_domain_entries.clear()
	var added: int = 0
	for raw_root: String in dirs:
		var clean_root: String = raw_root.strip_edges().trim_suffix("/")
		if clean_root == "":
			continue
		var rel_files: Array[String] = []
		_collect_image_files_recursive(clean_root, "", rel_files)
		rel_files.sort_custom(func(a: String, b: String) -> bool:
			var la: String = a.to_lower()
			var lb: String = b.to_lower()
			return (a < b) if la == lb else (la < lb)
		)
		for rel: String in rel_files:
			var full_path: String = "%s/%s" % [clean_root, rel]
			var key: String = rel.get_file().get_basename().strip_edges()
			if key == "":
				continue
			if rel.begins_with("signature_v1/"):
				key += "_v1"
			if _entries.has(key) and _entries[key].path == full_path:
				continue
			if _entries.has(key) or _domain_entries.has(key):
				var warn_msg: String = "CrewArtLibrary: 检测到重名域级贴图 key '%s'（保留既有条目，忽略 %s）" % [key, full_path]
				_duplicate_warnings.append(warn_msg)
				push_warning(warn_msg)
				continue
			if not ResourceLoader.exists(full_path):
				continue
			var tex: Texture2D = ResourceLoader.load(full_path) as Texture2D
			if tex == null:
				continue
			_domain_entries[key] = {
				"texture": tex,
				"scale": Vector2.ONE,
				"anchor": "bottom_center",
				"z_index": 0,
				"path": full_path,
				"is_domain": true,
			}
			added += 1
	return added


## 递归扫描图片（.pck 导出兼容）：优先 ResourceLoader.list_directory，并剥离 PCK 中的
## ".remap" / ".import" 后缀再按去重后的相对路径输出；目录不可用时回退 DirAccess。
static func _normalize_scan_entry(entry_name: String) -> String:
	var normalized: String = entry_name
	if normalized.ends_with(".remap"):
		normalized = normalized.trim_suffix(".remap")
	elif normalized.ends_with(".import"):
		normalized = normalized.trim_suffix(".import")
	return normalized


static func _collect_image_files_recursive(base_dir: String, rel_prefix: String, out_rel_paths: Array[String]) -> void:
	var full_dir: String = base_dir if rel_prefix == "" else "%s/%s" % [base_dir, rel_prefix]
	var seen: Dictionary = {}
	var used_resource_list := false
	if full_dir.begins_with("res://"):
		var entries: PackedStringArray = ResourceLoader.list_directory(full_dir)
		if not entries.is_empty():
			used_resource_list = true
			for raw_entry: String in entries:
				if raw_entry == "" or raw_entry.begins_with("."):
					continue
				if raw_entry.ends_with("/"):
					var sub_name: String = raw_entry.trim_suffix("/")
					var next_dir_rel: String = sub_name if rel_prefix == "" else "%s/%s" % [rel_prefix, sub_name]
					_collect_image_files_recursive(base_dir, next_dir_rel, out_rel_paths)
				else:
					var normalized: String = _normalize_scan_entry(raw_entry)
					if ALLOWED_IMAGE_EXTS.has(normalized.get_extension().to_lower()) and not seen.has(normalized):
						seen[normalized] = true
						var next_rel: String = normalized if rel_prefix == "" else "%s/%s" % [rel_prefix, normalized]
						out_rel_paths.append(next_rel)
	if used_resource_list:
		return
	var dir: DirAccess = DirAccess.open(full_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry_name: String = dir.get_next()
	while entry_name != "":
		if not entry_name.begins_with("."):
			if dir.current_is_dir():
				var next_dir_rel: String = entry_name if rel_prefix == "" else "%s/%s" % [rel_prefix, entry_name]
				_collect_image_files_recursive(base_dir, next_dir_rel, out_rel_paths)
			else:
				var normalized: String = _normalize_scan_entry(entry_name)
				if ALLOWED_IMAGE_EXTS.has(normalized.get_extension().to_lower()) and not seen.has(normalized):
					seen[normalized] = true
					var next_rel: String = normalized if rel_prefix == "" else "%s/%s" % [rel_prefix, normalized]
					out_rel_paths.append(next_rel)
		entry_name = dir.get_next()
	dir.list_dir_end()


func _get_entry_dict(key: String) -> Dictionary:
	if _entries.has(key):
		return _entries[key] as Dictionary
	if _domain_entries.has(key):
		return _domain_entries[key] as Dictionary
	return {}


## 清单或域级索引里是否有这条贴图条目。
func has_entry(key: String) -> bool:
	if key.begins_with("res://"):
		return ResourceLoader.exists(key)
	return _entries.has(key) or _domain_entries.has(key)


## 取贴图；缺条目返回 null（调用方回退白盒）。
func get_texture(key: String) -> Texture2D:
	if key.begins_with("res://"):
		return load(key) as Texture2D if ResourceLoader.exists(key) else null
	var entry: Dictionary = _get_entry_dict(key)
	if entry.is_empty():
		return null
	return entry.get("texture", null) as Texture2D


## 数据卡声明的默认朝向是否需要与「左行翻左 / 右行不翻」的常规镜像逻辑取反。
## 约定：sprite_default_facing 为 "left"（或兼容 invert_flip_h=true）表示原始帧图朝左，需反转 flip_h。
static func card_needs_inverted_flip(card: Dictionary) -> bool:
	if bool(card.get("invert_flip_h", false)):
		return true
	return str(card.get("sprite_default_facing", "right")).strip_edges().to_lower() == "left"


## 取清单声明的显示缩放；缺条目返回 1:1。
func get_scale(key: String) -> Vector2:
	var entry: Dictionary = _get_entry_dict(key)
	if entry.is_empty():
		return Vector2.ONE
	return entry.get("scale", Vector2.ONE) as Vector2


## 取清单声明的锚点；缺条目返回底边中心。
func get_anchor(key: String) -> String:
	var entry: Dictionary = _get_entry_dict(key)
	if entry.is_empty():
		return "bottom_center"
	return str(entry.get("anchor", "bottom_center"))


## 取清单声明的渲染层级；缺条目返回 0。
func get_z_index(key: String) -> int:
	var entry: Dictionary = _get_entry_dict(key)
	if entry.is_empty():
		return 0
	return int(entry.get("z_index", 0))


## 是否为域级递归索引条目（用于自动按目标矩形适配尺寸）。
func is_domain_entry(key: String) -> bool:
	if key.begins_with("res://"):
		return true
	var entry: Dictionary = _get_entry_dict(key)
	return bool(entry.get("is_domain", false))


## 当前成功缓存的清单条目数（自检与调试用）。
func get_entry_count() -> int:
	return _entries.size()


## 贴图有效非透明高度（按实例缓存，避免逐帧读取像素）。
func measure_used_height(texture: Texture2D) -> float:
	if texture == null:
		return 0.0
	var cache_key: Variant = texture.resource_path if not texture.resource_path.is_empty() else texture.get_instance_id()
	if _used_height_cache.has(cache_key):
		return float(_used_height_cache[cache_key])
	var used_h: float = float(texture.get_size().y)
	var img: Image = texture.get_image()
	if img != null:
		var used_rect: Rect2i = img.get_used_rect()
		if used_rect.size.y > 0:
			used_h = float(used_rect.size.y)
	_used_height_cache[cache_key] = used_h
	return used_h


## 角色立绘归一化缩放：与 CompanionActor 同口径（按 idle 基准图有效身高归一化到 50/64 格，再乘卡片 visual_scale 与通用倍率），
## 并对有效非透明身高明显缩水的姿势附加受限视觉补偿（idle 补偿严格为 1.0）。
func get_normalized_character_scale(
	key: String,
	cell_size: float,
	art_key: String = "",
	visual_scale: float = 1.0,
	visual_scale_mult: float = 1.0
) -> Vector2:
	var texture: Texture2D = get_texture(key)
	if texture == null:
		return Vector2.ONE
	var base_scale: Vector2 = get_scale(key)
	var ref_key: String = key
	if art_key != "" and has_entry(art_key + "_idle"):
		ref_key = art_key + "_idle"
	var ref_texture: Texture2D = get_texture(ref_key) if has_entry(ref_key) else texture
	var ref_scale_y: float = get_scale(ref_key).y if has_entry(ref_key) else base_scale.y
	var ref_height: float = measure_used_height(ref_texture) * maxf(ref_scale_y, 0.0001)
	var target_height: float = maxf(cell_size, 1.0) * REFERENCE_VISUAL_HEIGHT_RATIO
	var norm: float = target_height / ref_height if ref_height > 0.0 else 1.0
	var comp: float = get_pose_body_compensation(key, art_key)
	return base_scale * (comp * norm * maxf(visual_scale, 0.01) * maxf(visual_scale_mult, 0.01))


## 共享纯测量：非透明 used_rect、有效像素高、脚底留白与人体核心柱高（中央 30%~70% 列纵向跨度中位数）。
func measure_pose_metrics(texture: Texture2D) -> Dictionary:
	if texture == null:
		return {"used_rect": Rect2i(), "used_h": 0.0, "core_h": 0.0, "bottom_pad": 0.0, "tex_size": Vector2.ZERO}
	var cache_key: Variant = texture.resource_path if not texture.resource_path.is_empty() else texture.get_instance_id()
	if _pose_metrics_cache.has(cache_key):
		return (_pose_metrics_cache[cache_key] as Dictionary).duplicate(true)
	var img: Image = texture.get_image()
	var tex_size: Vector2 = texture.get_size()
	var used: Rect2i = Rect2i(Vector2i.ZERO, Vector2i(int(tex_size.x), int(tex_size.y)))
	var core_h: float = used.size.y
	if img != null:
		used = img.get_used_rect()
		if used.size.x <= 0 or used.size.y <= 0:
			used = Rect2i(Vector2i.ZERO, Vector2i(int(tex_size.x), int(tex_size.y)))
		core_h = float(used.size.y)
		var spans: Array[float] = []
		var x_from: int = used.position.x + int(float(used.size.x) * 0.3)
		var x_to: int = used.position.x + int(float(used.size.x) * 0.7)
		for x: int in range(x_from, x_to + 1):
			var first_y: int = -1
			var last_y: int = -1
			for y: int in range(used.position.y, used.end.y):
				if img.get_pixel(x, y).a > 0.125:
					if first_y < 0:
						first_y = y
					last_y = y
			if first_y >= 0:
				spans.append(float(last_y - first_y + 1))
		if not spans.is_empty():
			spans.sort()
			core_h = spans[int(spans.size() / 2)]
	var bottom_pad: float = maxf(0.0, float(int(tex_size.y) - used.end.y))
	var out: Dictionary = {
		"used_rect": used,
		"used_h": float(used.size.y),
		"core_h": core_h,
		"bottom_pad": bottom_pad,
		"tex_size": tex_size,
	}
	_pose_metrics_cache[cache_key] = out.duplicate(true)
	return out


## 受限主体缩小补偿倍率：比较当前帧与 idle 帧「有效非透明高 × 清单 scale.y」，
## h_ratio >= 0.88 不干预；低于 0.88 时以 0.94 为目标补偿并封顶 1.20，确保补偿帧绝不反超站立身高。
func get_pose_body_compensation(key: String, art_key: String = "") -> float:
	if key == "" or not has_entry(key):
		return 1.0
	var ref_key: String = key
	if art_key != "" and has_entry(art_key + "_idle"):
		ref_key = art_key + "_idle"
	if key == ref_key or not has_entry(ref_key):
		return 1.0
	var tex: Texture2D = get_texture(key)
	var ref_tex: Texture2D = get_texture(ref_key)
	if tex == null or ref_tex == null:
		return 1.0
	var pose_h_scaled: float = float(measure_pose_metrics(tex).get("used_h", 0.0)) * absf(get_scale(key).y)
	var ref_h_scaled: float = float(measure_pose_metrics(ref_tex).get("used_h", 0.0)) * absf(get_scale(ref_key).y)
	if ref_h_scaled <= 0.0:
		return 1.0
	var h_ratio: float = pose_h_scaled / ref_h_scaled
	if h_ratio >= BODY_HEIGHT_RATIO_MIN:
		return 1.0
	return clampf(BODY_COMP_TARGET_RATIO / maxf(h_ratio, 0.0001), 1.0, BODY_COMP_MAX)


static func bottom_centered_sprite_position(tex_size: Vector2, scale_vec: Vector2, feet_center: Vector2) -> Vector2:
	var size: Vector2 = tex_size * scale_vec
	return feet_center - Vector2(size.x * 0.5, size.y)


## 当前域级递归索引条目数。
func get_domain_entry_count() -> int:
	return _domain_entries.size()


## 最近一次扫描的重名键告警。
func get_duplicate_warnings() -> Array[String]:
	return _duplicate_warnings.duplicate()
