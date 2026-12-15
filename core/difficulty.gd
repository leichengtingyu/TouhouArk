class_name Difficulty
extends RefCounted
## 四档难度配置读取器。所有数值只来自 data/difficulty_config.json；
## 本类只做校验、归一化与相对倍率查询，绝不保存局内状态。

const PATH: String = "res://data/difficulty_config.json"
const DEFAULT_ID: StringName = &"normal"

static var _config_cache: Dictionary = {}
static var _loaded: bool = false


static func config() -> Dictionary:
	if not _loaded:
		_config_cache = ConfigLoader.load_dict(PATH)
		_loaded = true
	return _config_cache


static func reload() -> void:
	_loaded = false
	_config_cache = {}


static func order() -> Array[String]:
	var cfg: Dictionary = config()
	var result: Array[String] = []
	var raw: Variant = cfg.get("order", [])
	if raw is Array:
		for value: Variant in raw as Array:
			var key: String = str(value).strip_edges().to_lower()
			if not key.is_empty() and not result.has(key) and cfg.get(key) is Dictionary:
				result.append(key)
	if result.is_empty():
		for key: Variant in cfg.keys():
			var key_text: String = str(key)
			if cfg[key] is Dictionary and key_text not in ["version", "default", "order"]:
				result.append(key_text)
	if result.is_empty():
		result.append(String(DEFAULT_ID))
	return result


static func default_id() -> String:
	return normalize_id(str(config().get("default", String(DEFAULT_ID))))


static func normalize_id(id: String) -> String:
	var clean: String = id.strip_edges().to_lower()
	var cfg: Dictionary = config()
	if cfg.get(clean) is Dictionary:
		return clean
	var fallback: String = str(cfg.get("default", String(DEFAULT_ID))).strip_edges().to_lower()
	if cfg.get(fallback) is Dictionary:
		return fallback
	var ids: Array[String] = order()
	return ids.front() if not ids.is_empty() else String(DEFAULT_ID)


static func profile(id: String) -> Dictionary:
	var cfg: Dictionary = config()
	var key: String = normalize_id(id)
	var result: Dictionary = {}
	var normal: Variant = cfg.get("normal", {})
	if normal is Dictionary:
		result = (normal as Dictionary).duplicate(true)
	if key != "normal":
		var tier: Variant = cfg.get(key, {})
		if tier is Dictionary:
			result.merge(tier as Dictionary, true)
	return result


static func display_name(id: String) -> String:
	var info: Dictionary = profile(id)
	var title: String = str(info.get("display_name", "")).strip_edges()
	return title if not title.is_empty() else normalize_id(id)


static func short_name(id: String) -> String:
	var info: Dictionary = profile(id)
	var title: String = str(info.get("short_name", "")).strip_edges()
	return title if not title.is_empty() else display_name(id)


static func mult(id: String, key: String) -> float:
	var value: Variant = profile(id).get(key, 1.0)
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
		return 1.0
	return maxf(float(value), 0.0)


static func orbs(id: String, key: String, fallback: int) -> int:
	var value: Variant = profile(id).get(key, null)
	if typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)):
		return maxi(int(value), 0)
	return maxi(fallback, 0)


static func summary(id: String) -> String:
	if id == "normal" or normalize_id(id) == "normal":
		return "基准 1.00×"
	return "资源 %.2f× · 灾害 %.2f× · 进水 %.2f×" % [
		mult(id, "starting_resource_mult"),
		mult(id, "hazard_rate_mult"),
		mult(id, "leak_rate_mult"),
	]
