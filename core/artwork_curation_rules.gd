class_name ArtworkCurationRules
extends RefCounted
## 名作策展主题纯静态/纯数据规则模块：全表校验后一次性发布，零场景依赖、零数值修饰器。

const DEFAULT_PATH: String = "res://data/artworks/artwork_curation_themes.json"
const EXPECTED_THEME_COUNT: int = 5
const EXPECTED_GROUP_COUNT: int = 130
const FIXED_THEME_IDS: Array[String] = ["journey", "human_stage", "dream", "moment", "bonds"]
const FIXED_THEME_NAMES: Dictionary = {
	"journey": "山海远行",
	"human_stage": "人间百戏",
	"dream": "镜里梦外",
	"moment": "惊鸿一瞬",
	"bonds": "聚散有情",
}
const FIXED_THEME_ORDERS: Dictionary = {
	"journey": 1,
	"human_stage": 2,
	"dream": 3,
	"moment": 4,
	"bonds": 5,
}

var _enabled: bool = false
var _valid: bool = false
var _themes: Array[Dictionary] = []
var _theme_ids: Array[String] = []
var _theme_by_id: Dictionary = {}
var _thresholds: Dictionary = {}
var _groups: Dictionary = {}
var _errors: PackedStringArray = PackedStringArray()


func load_from_file(path: String = DEFAULT_PATH, registry: ArtworkCardRegistry = null) -> bool:
	if not FileAccess.file_exists(path):
		_reset_invalid(PackedStringArray(["curation: file not found: %s" % path]))
		return false
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_reset_invalid(PackedStringArray(["curation: invalid JSON object"]))
		return false
	return load_from_data(parsed as Dictionary, registry)


func load_from_data(data: Dictionary, registry: ArtworkCardRegistry = null) -> bool:
	var errs: PackedStringArray = validate_schema(data, registry)
	if not errs.is_empty():
		_reset_invalid(errs)
		return false

	var next_themes: Array[Dictionary] = []
	var next_theme_by_id: Dictionary = {}
	for t_var: Variant in (data.get("themes", []) as Array):
		var t: Dictionary = t_var as Dictionary
		var tid: String = str(t.get("id", ""))
		var entry: Dictionary = {
			"id": tid,
			"name": str(t.get("name", "")).strip_edges(),
			"order": int(t.get("order", 0)),
		}
		next_themes.append(entry)
		next_theme_by_id[tid] = entry
	next_themes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 0)) < int(b.get("order", 0)))
	var next_theme_ids: Array[String] = []
	for entry: Dictionary in next_themes:
		next_theme_ids.append(str(entry.get("id", "")))

	var next_groups: Dictionary = {}
	for g_var: Variant in (data.get("groups", []) as Array):
		var g: Dictionary = g_var as Dictionary
		var bid: String = str(g.get("base_id", "")).strip_edges()
		var themes_arr: Array[String] = []
		for th_var: Variant in (g.get("theme_ids", []) as Array):
			themes_arr.append(str(th_var))
		next_groups[bid] = themes_arr

	_themes = next_themes
	_theme_ids = next_theme_ids
	_theme_by_id = next_theme_by_id
	_thresholds = {
		"exhibition": int((data.get("thresholds", {}) as Dictionary).get("exhibition", 2)),
		"grand_exhibition": int((data.get("thresholds", {}) as Dictionary).get("grand_exhibition", 3)),
	}
	_groups = next_groups
	_enabled = bool(data.get("enabled", true))
	_valid = true
	_errors = PackedStringArray()
	return true


func _reset_invalid(errs: PackedStringArray) -> void:
	_enabled = false
	_valid = false
	_themes.clear()
	_theme_ids.clear()
	_theme_by_id.clear()
	_thresholds.clear()
	_groups.clear()
	_errors = errs.duplicate()


func is_loaded_valid() -> bool:
	return _valid


func is_enabled() -> bool:
	return _valid and _enabled


func get_validation_errors() -> PackedStringArray:
	return _errors.duplicate()


func get_themes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in _themes:
		out.append(t.duplicate(true))
	return out


func get_theme_ids() -> Array[String]:
	return _theme_ids.duplicate()


func has_theme(theme_id: String) -> bool:
	return _theme_by_id.has(theme_id.strip_edges())


func get_theme_name(theme_id: String) -> String:
	if not _theme_by_id.has(theme_id):
		return ""
	return str((_theme_by_id[theme_id] as Dictionary).get("name", ""))


func get_thresholds() -> Dictionary:
	return _thresholds.duplicate(true)


func get_exhibition_threshold() -> int:
	return int(_thresholds.get("exhibition", 2))


func get_grand_threshold() -> int:
	return int(_thresholds.get("grand_exhibition", 3))


func get_themes_for_base(base_id: String) -> Array[String]:
	var raw: Variant = _groups.get(base_id.strip_edges(), [])
	var out: Array[String] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			out.append(str(item))
	return out


func get_base_ids() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in _groups.keys():
		out.append(str(key))
	out.sort()
	return out


func compute_theme_counts(base_ids: Array) -> Dictionary:
	var counts: Dictionary = {}
	for tid: String in _theme_ids:
		counts[tid] = 0
	var seen_groups: Dictionary = {}
	for bid_var: Variant in base_ids:
		var bid: String = str(bid_var)
		if bid == "" or seen_groups.has(bid):
			continue
		seen_groups[bid] = true
		if not _groups.has(bid):
			continue
		for tid_var: Variant in (_groups[bid] as Array):
			var tid: String = str(tid_var)
			counts[tid] = int(counts.get(tid, 0)) + 1
	return counts


static func format_progress(count: int, ex_threshold: int = 2, grand_threshold: int = 3) -> String:
	if count >= grand_threshold:
		return "%d/%d · 盛展" % [grand_threshold, grand_threshold]
	return "%d/%d" % [maxi(count, 0), ex_threshold]


static func format_progress_compact(count: int, ex_threshold: int = 2, grand_threshold: int = 3) -> String:
	if count >= grand_threshold:
		return "%d/%d" % [grand_threshold, grand_threshold]
	return "%d/%d" % [maxi(count, 0), ex_threshold]


func format_curation_text_for_base(base_id: String, theme_counts: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var ex: int = get_exhibition_threshold()
	var grand: int = get_grand_threshold()
	for tid: String in get_themes_for_base(base_id):
		var c: int = int(theme_counts.get(tid, 0))
		parts.append("%s %s" % [get_theme_name(tid), format_progress(c, ex, grand)])
	return " · ".join(parts)


func format_tag_text_for_base(base_id: String, theme_counts: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var ex: int = get_exhibition_threshold()
	var grand: int = get_grand_threshold()
	for tid: String in get_themes_for_base(base_id):
		var c: int = int(theme_counts.get(tid, 0))
		if c <= 0:
			continue
		parts.append("[%s %s]" % [get_theme_name(tid), format_progress_compact(c, ex, grand)])
	return " ".join(parts)


static func validate_schema(data: Dictionary, registry: ArtworkCardRegistry = null) -> PackedStringArray:
	var errs: PackedStringArray = PackedStringArray()
	var version_raw: Variant = data.get("version", null)
	if typeof(version_raw) not in [TYPE_INT, TYPE_FLOAT] or int(version_raw) != 1 or float(version_raw) != 1.0:
		errs.append("curation: version must be 1")
	if typeof(data.get("enabled", null)) != TYPE_BOOL:
		errs.append("curation: enabled must be bool")

	var raw_themes: Variant = data.get("themes", null)
	var declared_theme_ids: Dictionary = {}
	if not (raw_themes is Array) or (raw_themes as Array).size() != EXPECTED_THEME_COUNT:
		errs.append("curation: themes must contain exactly 5 entries")
	else:
		var seen_names: Dictionary = {}
		var seen_orders: Dictionary = {}
		for t_var: Variant in (raw_themes as Array):
			if not (t_var is Dictionary):
				errs.append("curation: theme entry must be object")
				continue
			var t: Dictionary = t_var as Dictionary
			for k: Variant in t.keys():
				if not ["id", "name", "order"].has(str(k)):
					errs.append("curation: unexpected theme field '%s'" % str(k))
			var tid: String = str(t.get("id", "")).strip_edges() if (t.get("id", null) is String) else ""
			var tname: String = str(t.get("name", "")).strip_edges() if (t.get("name", null) is String) else ""
			if tid == "" or not FIXED_THEME_IDS.has(tid) or declared_theme_ids.has(tid):
				errs.append("curation: invalid or duplicate theme id '%s'" % tid)
			else:
				declared_theme_ids[tid] = true
			if tname == "" or tname != str(FIXED_THEME_NAMES.get(tid, tname)) or seen_names.has(tname):
				errs.append("curation: invalid or duplicate theme name '%s'" % tname)
			else:
				seen_names[tname] = true
			var order_raw: Variant = t.get("order", null)
			if not _is_strict_int(order_raw) or int(order_raw) < 1 or int(order_raw) > EXPECTED_THEME_COUNT \
					or seen_orders.has(int(order_raw)) or int(order_raw) != int(FIXED_THEME_ORDERS.get(tid, -1)):
				errs.append("curation: invalid theme order")
			else:
				seen_orders[int(order_raw)] = true
		if declared_theme_ids.size() != EXPECTED_THEME_COUNT:
			for fid: String in FIXED_THEME_IDS:
				if not declared_theme_ids.has(fid):
					errs.append("curation: missing declared theme '%s'" % fid)

	var th_raw: Variant = data.get("thresholds", null)
	if not (th_raw is Dictionary):
		errs.append("curation: thresholds must be object")
	else:
		var th: Dictionary = th_raw as Dictionary
		for k: Variant in th.keys():
			if not ["exhibition", "grand_exhibition"].has(str(k)):
				errs.append("curation: unexpected threshold field '%s'" % str(k))
		if not _is_strict_int(th.get("exhibition", null)) or int(th.get("exhibition", -1)) != 2:
			errs.append("curation: thresholds.exhibition must be integer 2")
		if not _is_strict_int(th.get("grand_exhibition", null)) or int(th.get("grand_exhibition", -1)) != 3:
			errs.append("curation: thresholds.grand_exhibition must be integer 3")

	var base_set: Dictionary = {}
	if registry != null:
		for bid_var: Variant in registry.get_base_cards():
			base_set[str(bid_var)] = true

	var raw_groups: Variant = data.get("groups", null)
	var group_ids: Dictionary = {}
	if not (raw_groups is Array) or (raw_groups as Array).size() != EXPECTED_GROUP_COUNT:
		errs.append("curation: groups must contain exactly 97 entries")
	else:
		for g_var: Variant in (raw_groups as Array):
			if not (g_var is Dictionary):
				errs.append("curation: group entry must be object")
				continue
			var g: Dictionary = g_var as Dictionary
			for k: Variant in g.keys():
				if not ["base_id", "theme_ids"].has(str(k)):
					errs.append("curation: forbidden group field '%s'" % str(k))
			var bid: String = str(g.get("base_id", "")).strip_edges() if (g.get("base_id", null) is String) else ""
			if bid == "" or group_ids.has(bid):
				errs.append("curation: empty or duplicate base_id '%s'" % bid)
			group_ids[bid] = true
			if registry != null:
				if registry.is_variant(StringName(bid)) or not base_set.has(bid):
					errs.append("curation: base_id '%s' is variant or not a registered base group" % bid)
			var raw_tids: Variant = g.get("theme_ids", null)
			if not (raw_tids is Array) or (raw_tids as Array).is_empty() or (raw_tids as Array).size() > 2:
				errs.append("curation: group '%s' theme_ids must have size 1..2" % bid)
				continue
			var local_tids: Dictionary = {}
			for tid_var: Variant in (raw_tids as Array):
				if not (tid_var is String) and not (tid_var is StringName):
					errs.append("curation: group '%s' theme_id must be string" % bid)
					continue
				var tid: String = str(tid_var)
				if tid == "" or (not declared_theme_ids.is_empty() and not declared_theme_ids.has(tid)) or local_tids.has(tid):
					errs.append("curation: group '%s' unknown or duplicate theme_id '%s'" % [bid, tid])
				local_tids[tid] = true

	if not base_set.is_empty():
		if group_ids.size() != base_set.size():
			errs.append("curation: groups size %d != base set %d" % [group_ids.size(), base_set.size()])
		for bid_key: Variant in base_set.keys():
			if not group_ids.has(str(bid_key)):
				errs.append("curation: missing base group '%s'" % str(bid_key))
				break
	return errs


static func _is_strict_int(v: Variant) -> bool:
	if v is bool:
		return false
	if v is int:
		return true
	if v is float:
		var f: float = float(v)
		return is_finite(f) and f == floorf(f)
	return false
