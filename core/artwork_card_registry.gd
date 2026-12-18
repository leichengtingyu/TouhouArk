class_name ArtworkCardRegistry
extends RefCounted
## 收藏画作数据卡带注册表：只做数据校验与查询，不加载高清纹理、不写死任何画作 ID。

const DEFAULT_PATH: String = "res://data/artworks/artwork_cards.json"
const CATEGORY_CLASSICAL: String = "classical_art"
const CATEGORY_FILM_TV: String = "film_tv"
const CATEGORY_VIDEO_GAME: String = "video_game"
const ALLOWED_CATEGORIES: Array[String] = [CATEGORY_CLASSICAL, CATEGORY_FILM_TV, CATEGORY_VIDEO_GAME]
const ALLOWED_OPS: Array[String] = ["ADD", "MULT", "OVERRIDE"]
const DEFAULT_REVEAL_SFX: StringName = &"artwork_reveal"
const ALLOWED_TARGET_STATS: Dictionary = {
	"flood": [
		"pump_efficiency",
		"power_trip_threshold_pct",
		"leak_inflow_rate",
		"dawn_drain_ratio",
		"crew.move_speed",
		"crew.repair_speed",
		"crew.bail_speed",
		"crew.reset_seconds",
	],
	"hazard": [
		"spawn_rate_mult",
		"spawn_rate_multiplier",
		"max_concurrent_hazards",
		"breach_seconds",
		"repair_seconds",
	],
	"captain": [
		"captain_scale_mult",
	],
}

var _cards: Dictionary = {}
var _sorted_ids: Array[StringName] = []
var _validation_errors: PackedStringArray = PackedStringArray()
var _reveal_sfx: StringName = DEFAULT_REVEAL_SFX
var _last_parse_error: String = ""


func load_from_file(path: String = DEFAULT_PATH) -> bool:
	_clear()
	if not FileAccess.file_exists(path):
		_validation_errors.append("registry: file not found: %s" % path)
		return false
	var text: String = FileAccess.get_file_as_string(path)
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		_validation_errors.append("registry: invalid JSON in %s: %s" % [path, json.get_error_message()])
		return false
	if not (json.data is Dictionary):
		_validation_errors.append("registry: top-level JSON must be an object")
		return false
	return load_from_data(json.data as Dictionary)


func load_from_data(data: Dictionary) -> bool:
	_clear()
	var version_raw: Variant = data.get("version", null)
	if typeof(version_raw) not in [TYPE_INT, TYPE_FLOAT] or int(version_raw) != 1:
		_validation_errors.append("registry: unsupported version")
		return false
	var sfx_raw: Variant = data.get("reveal_sfx", "")
	var sfx_text: String = ""
	if typeof(sfx_raw) == TYPE_STRING or typeof(sfx_raw) == TYPE_STRING_NAME:
		sfx_text = str(sfx_raw).strip_edges()
	_reveal_sfx = StringName(sfx_text) if sfx_text != "" else DEFAULT_REVEAL_SFX
	var raw_cards: Variant = data.get("cards", null)
	if not (raw_cards is Array):
		_validation_errors.append("registry: cards must be an array")
		return false
	var seen_ids: Dictionary = {}
	var index: int = 0
	for entry: Variant in raw_cards as Array:
		var card: Dictionary = _parse_card(entry, seen_ids)
		if card.is_empty():
			_validation_errors.append("card[%d]: %s" % [index, _last_parse_error])
		else:
			var cid: StringName = card["id"] as StringName
			seen_ids[cid] = true
			_cards[cid] = card
		index += 1
	_rebuild_sorted_ids()
	return not _cards.is_empty()


func get_card_count() -> int:
	return _cards.size()


func has_card(id: StringName) -> bool:
	return _cards.has(StringName(str(id)))


func get_card(id: StringName) -> Dictionary:
	var key: StringName = StringName(str(id))
	if not _cards.has(key):
		return {}
	return (_cards[key] as Dictionary).duplicate(true)


func is_enabled(id: StringName) -> bool:
	var key: StringName = StringName(str(id))
	if not _cards.has(key):
		return false
	return bool((_cards[key] as Dictionary).get("enabled", false))


func is_category(category: String) -> bool:
	return ALLOWED_CATEGORIES.has(category.strip_edges())


func get_all_ids() -> Array[StringName]:
	return _sorted_ids.duplicate()


func get_enabled_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for cid: StringName in _sorted_ids:
		if bool((_cards[cid] as Dictionary).get("enabled", false)):
			result.append(cid)
	return result


func get_category_ids(category: String) -> Array[StringName]:
	var result: Array[StringName] = []
	var wanted: String = category.strip_edges()
	for cid: StringName in _sorted_ids:
		if str((_cards[cid] as Dictionary).get("category", "")) == wanted:
			result.append(cid)
	return result


func get_validation_errors() -> PackedStringArray:
	return _validation_errors.duplicate()


func get_reveal_sfx_id() -> StringName:
	return _reveal_sfx


func _clear() -> void:
	_cards.clear()
	_sorted_ids.clear()
	_validation_errors = PackedStringArray()
	_reveal_sfx = DEFAULT_REVEAL_SFX
	_last_parse_error = ""


func _rebuild_sorted_ids() -> void:
	_sorted_ids.clear()
	for key: Variant in _cards.keys():
		_sorted_ids.append(key as StringName)
	_sorted_ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b))


func _parse_card(raw: Variant, seen_ids: Dictionary) -> Dictionary:
	_last_parse_error = ""
	if not (raw is Dictionary):
		_last_parse_error = "entry is not an object"
		return {}
	var src: Dictionary = raw as Dictionary
	var id_text: String = _read_text(src, "id")
	if id_text == "":
		_last_parse_error = "missing id"
		return {}
	var cid: StringName = StringName(id_text)
	if seen_ids.has(cid):
		_last_parse_error = "duplicate id '%s'" % id_text
		return {}
	var title: String = _read_text(src, "title")
	if title == "":
		_last_parse_error = "missing title (%s)" % id_text
		return {}
	var category: String = _read_text(src, "category")
	if not ALLOWED_CATEGORIES.has(category):
		_last_parse_error = "invalid category '%s' (%s)" % [category, id_text]
		return {}
	var image: String = _read_text(src, "image")
	if image == "":
		_last_parse_error = "missing image (%s)" % id_text
		return {}
	if not (FileAccess.file_exists(image) or ResourceLoader.exists(image)):
		_last_parse_error = "image resource missing (%s)" % id_text
		return {}
	var epigraph: String = _read_text(src, "epigraph")
	if epigraph == "":
		_last_parse_error = "missing epigraph (%s)" % id_text
		return {}
	var origin_note: String = _read_text(src, "origin_note")
	if origin_note == "":
		_last_parse_error = "missing origin_note (%s)" % id_text
		return {}
	var enabled_raw: Variant = src.get("enabled", null)
	if typeof(enabled_raw) != TYPE_BOOL:
		_last_parse_error = "enabled must be bool (%s)" % id_text
		return {}
	var raw_mods: Variant = src.get("modifiers", null)
	if not (raw_mods is Array) or (raw_mods as Array).is_empty():
		_last_parse_error = "modifiers must be a non-empty array (%s)" % id_text
		return {}
	var mods: Array[Dictionary] = []
	var seen_pairs: Dictionary = {}
	for mod_var: Variant in raw_mods as Array:
		if not (mod_var is Dictionary):
			_last_parse_error = "modifier is not an object (%s)" % id_text
			return {}
		var m: Dictionary = mod_var as Dictionary
		var target: String = _read_text(m, "target").to_lower()
		if not ALLOWED_TARGET_STATS.has(target):
			_last_parse_error = "unknown modifier target '%s' (%s)" % [target, id_text]
			return {}
		var stat_key: String = _read_text(m, "stat_key")
		var allowed_stats: Array = ALLOWED_TARGET_STATS[target] as Array
		if stat_key == "" or not allowed_stats.has(stat_key):
			_last_parse_error = "unknown stat_key '%s' for target '%s' (%s)" % [stat_key, target, id_text]
			return {}
		var op: String = _read_text(m, "op").to_upper()
		if not ALLOWED_OPS.has(op):
			_last_parse_error = "unknown op '%s' (%s)" % [op, id_text]
			return {}
		var value_raw: Variant = m.get("value", null)
		if typeof(value_raw) not in [TYPE_INT, TYPE_FLOAT]:
			_last_parse_error = "modifier value not numeric (%s)" % id_text
			return {}
		var value: float = float(value_raw)
		if not is_finite(value):
			_last_parse_error = "modifier value not finite (%s)" % id_text
			return {}
		var pair_key: String = "%s|%s" % [target, stat_key]
		if seen_pairs.has(pair_key):
			_last_parse_error = "duplicate target+stat_key '%s' (%s)" % [pair_key, id_text]
			return {}
		seen_pairs[pair_key] = true
		mods.append({"target": target, "stat_key": stat_key, "op": op, "value": value})
	return {
		"id": cid,
		"title": title,
		"category": category,
		"image": image,
		"epigraph": epigraph,
		"origin_note": origin_note,
		"enabled": bool(enabled_raw),
		"modifiers": mods,
	}


static func _read_text(source: Dictionary, key: String) -> String:
	var value: Variant = source.get(key, null)
	if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
		return str(value).strip_edges()
	return ""