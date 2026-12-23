extends RefCounted
## 名作 × 船舱空间联动纯逻辑规则模块（无场景依赖，显式 preload 引用）。
## 配置真源：res://data/artworks/artwork_spatial_rules.json；Schema 非法时安全降级关闭空间/湿态规则。

const DEFAULT_PATH: String = "res://data/artworks/artwork_spatial_rules.json"
const SCHEMA_VERSION: int = 1

const CAP_POWER_SOURCE: String = "power_source"
const CAP_POWERED_PUMP: String = "powered_pump"
const KNOWN_CAPABILITIES: Array[String] = [CAP_POWER_SOURCE, CAP_POWERED_PUMP]
const CAPABILITY_LABELS: Dictionary = {
	"power_source": "电源设施",
	"powered_pump": "抽水泵",
}

const ALLOWED_STAT_KEYS: Array[String] = ["crew.repair_speed", "crew.move_speed", "crew.bail_speed"]
const STAT_LABELS: Dictionary = {
	"crew.repair_speed": "抢修效率",
	"crew.move_speed": "移动速度",
	"crew.bail_speed": "舀水效率",
}
const ALLOWED_CATEGORIES: Array[String] = ["classical_art", "film_tv", "video_game"]
const FORBIDDEN_SELECTOR_KEYS: Array[String] = [
	"artwork_id", "artwork_ids", "card_id", "card_ids", "painting_id", "painting_ids",
	"title", "titles", "card_title", "block_id", "block_ids", "facility_id", "facility_ids",
	"occupant_id", "occupant_ids", "selector", "card_filter",
]

var _enabled: bool = false
var _loaded_ok: bool = false
var _wet_policy: Dictionary = {}
var _env_rules: Array[Dictionary] = []
var _res_rules: Array[Dictionary] = []
var _validation_errors: PackedStringArray = PackedStringArray()


func load_from_file(path: String = DEFAULT_PATH, registry: ArtworkCardRegistry = null) -> bool:
	if not FileAccess.file_exists(path):
		_reset_error("file not found: %s" % path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		_reset_error("top-level JSON must be an object")
		return false
	return load_from_data(parsed as Dictionary, registry)


func load_from_data(data: Dictionary, registry: ArtworkCardRegistry = null) -> bool:
	_validation_errors = validate_schema(data, registry)
	_loaded_ok = _validation_errors.is_empty()
	_enabled = _loaded_ok and bool(data.get("enabled", false))
	if _loaded_ok:
		_wet_policy = (data.get("wet_policy", {}) as Dictionary).duplicate(true)
		_env_rules.clear()
		for item: Variant in (data.get("environment_rules", []) as Array):
			_env_rules.append((item as Dictionary).duplicate(true))
		_res_rules.clear()
		for item: Variant in (data.get("resonance_rules", []) as Array):
			_res_rules.append((item as Dictionary).duplicate(true))
	else:
		_wet_policy.clear()
		_env_rules.clear()
		_res_rules.clear()
	return is_enabled()


func _reset_error(message: String) -> void:
	_loaded_ok = false
	_enabled = false
	_wet_policy.clear()
	_env_rules.clear()
	_res_rules.clear()
	_validation_errors = PackedStringArray([message])


func is_enabled() -> bool:
	return _loaded_ok and _enabled


func get_validation_errors() -> PackedStringArray:
	return _validation_errors.duplicate()


func wet_policy() -> Dictionary:
	return _wet_policy.duplicate(true)


func warning_pct() -> float:
	return float(_wet_policy.get("warning_pct", 60.0))


func disable_pct() -> float:
	return float(_wet_policy.get("disable_pct", 70.0))


func recover_pct() -> float:
	return float(_wet_policy.get("recover_pct", 50.0))


func get_environment_rules() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rule: Dictionary in _env_rules:
		out.append(rule.duplicate(true))
	return out


func get_resonance_rules() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rule: Dictionary in _res_rules:
		out.append(rule.duplicate(true))
	return out


func get_environment_rule_by_id(rule_id: String) -> Dictionary:
	for rule: Dictionary in _env_rules:
		if str(rule.get("id", "")) == rule_id:
			return rule.duplicate(true)
	return {}


func get_resonance_rule_by_id(rule_id: String) -> Dictionary:
	for rule: Dictionary in _res_rules:
		if str(rule.get("id", "")) == rule_id:
			return rule.duplicate(true)
	return {}


## 单画分舱环境适配：分类一致、楼层达标、必备能力齐备且排斥能力均不存在。同舱同类只取首条匹配规则。
func match_environment_rule(category: String, deck_index: int, cap_present: Dictionary) -> Dictionary:
	if deck_index < 0:
		return {}
	for rule: Dictionary in _env_rules:
		if str(rule.get("category", "")) != category:
			continue
		if deck_index < int(rule.get("min_deck_index", 0)):
			continue
		var ok: bool = true
		for cap_var: Variant in (rule.get("required_capabilities", []) as Array):
			if not bool(cap_present.get(str(cap_var), false)):
				ok = false
				break
		if not ok:
			continue
		for cap_var: Variant in (rule.get("excluded_capabilities", []) as Array):
			if bool(cap_present.get(str(cap_var), false)):
				ok = false
				break
		if ok:
			return rule.duplicate(true)
	return {}


## 同层策展共鸣：最高档替代低档（按 value 降序、min_groups 降序、id 升序确定性择一）。
func pick_resonance_rule(group_count: int, category_count: int) -> Dictionary:
	var candidates: Array[Dictionary] = []
	for rule: Dictionary in _res_rules:
		if group_count < int(rule.get("min_groups", 2)):
			continue
		if category_count < int(rule.get("min_categories", 1)):
			continue
		candidates.append(rule)
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: float = float(a.get("value", 0.0))
		var vb: float = float(b.get("value", 0.0))
		if not is_equal_approx(va, vb):
			return va > vb
		var ga: int = int(a.get("min_groups", 0))
		var gb: int = int(b.get("min_groups", 0))
		if ga != gb:
			return ga > gb
		return str(a.get("id", "")) < str(b.get("id", "")))
	return candidates[0].duplicate(true)


static func occupant_has_capability(cap: String, occ: GridModel.Occupant, def: BlockDefinition) -> bool:
	if occ == null or cap.strip_edges() == "":
		return false
	match cap:
		CAP_POWER_SOURCE:
			if def != null and def.is_power_source:
				return true
			if occ.has_trait("main_breaker"):
				return true
			return def != null and def.traits.has("main_breaker")
		CAP_POWERED_PUMP:
			if occ.has_trait(CAP_POWERED_PUMP):
				return true
			return def != null and def.traits.has(CAP_POWERED_PUMP)
		_:
			return false


## 环境设施归属按各设施 occ.origin 所在分舱判定，每实例只计一次；存在即满足，不随断电/跳闸/待机变化。
static func compartment_capabilities(flood: FloodSystem, grid: GridModel, comp_id: int, caps_to_check: Array, catalog: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {}
	for cap_var: Variant in caps_to_check:
		result[str(cap_var)] = false
	if flood == null or grid == null or comp_id < 0:
		return result
	var cap_list: Array[String] = []
	for cap_var: Variant in caps_to_check:
		cap_list.append(str(cap_var))
	var seen_occ: Dictionary = {}
	var occs: Array = grid.get_all_occupants()
	for occ_var: Variant in occs:
		var occ: GridModel.Occupant = occ_var as GridModel.Occupant
		if occ == null or seen_occ.has(occ.id):
			continue
		if flood.get_compartment_id_for_cell(occ.origin) != comp_id:
			continue
		seen_occ[occ.id] = true
		var def: BlockDefinition = null
		if catalog.has(occ.block_type):
			def = catalog.get(occ.block_type) as BlockDefinition
		elif grid.block_rules.has(occ.block_type):
			def = grid.block_rules.get(occ.block_type) as BlockDefinition
		for cap: String in cap_list:
			if not bool(result.get(cap, false)) and occupant_has_capability(cap, occ, def):
				result[cap] = true
	return result


static func all_rule_capabilities(rules: Array) -> Array:
	var caps: Array = []
	for rule_var: Variant in rules:
		if not (rule_var is Dictionary):
			continue
		var rule: Dictionary = rule_var as Dictionary
		for list_key: String in ["required_capabilities", "excluded_capabilities"]:
			for c_var: Variant in (rule.get(list_key, []) as Array):
				var c_str: String = str(c_var)
				if not caps.has(c_str):
					caps.append(c_str)
	return caps


static func capability_hint(rule: Dictionary) -> String:
	var req: PackedStringArray = PackedStringArray()
	var exc: PackedStringArray = PackedStringArray()
	for c_var: Variant in (rule.get("required_capabilities", []) as Array):
		var c: String = str(c_var)
		req.append(str(CAPABILITY_LABELS.get(c, c)))
	for c_var: Variant in (rule.get("excluded_capabilities", []) as Array):
		var c2: String = str(c_var)
		exc.append(str(CAPABILITY_LABELS.get(c2, c2)))
	var parts: PackedStringArray = PackedStringArray()
	if not req.is_empty():
		parts.append("需" + "、".join(req))
	if not exc.is_empty():
		parts.append("避开" + "、".join(exc))
	return "且".join(parts)


static func stat_display_name(stat_key: String) -> String:
	return str(STAT_LABELS.get(stat_key, "展厅效果"))


static func format_bonus_pct(value: float) -> String:
	var pct: float = value * 100.0
	if absf(pct - roundf(pct)) <= 0.01:
		return "+%d%%" % roundi(pct)
	return ("+%.1f%%" % pct)


## 严格 Schema 校验：任何一项非法都返回非空错误列表，由调用方整体降级关闭。
static func validate_schema(data: Dictionary, registry: ArtworkCardRegistry = null) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var version_raw: Variant = data.get("version", null)
	if typeof(version_raw) not in [TYPE_INT, TYPE_FLOAT] or float(version_raw) != float(SCHEMA_VERSION):
		errors.append("version must be 1")
	if typeof(data.get("enabled", null)) != TYPE_BOOL:
		errors.append("enabled must be bool")

	var wp_raw: Variant = data.get("wet_policy", null)
	if not (wp_raw is Dictionary):
		errors.append("wet_policy must be object")
	else:
		var wp: Dictionary = wp_raw as Dictionary
		var w: Variant = wp.get("warning_pct", null)
		var d: Variant = wp.get("disable_pct", null)
		var r: Variant = wp.get("recover_pct", null)
		if typeof(w) not in [TYPE_INT, TYPE_FLOAT] or typeof(d) not in [TYPE_INT, TYPE_FLOAT] or typeof(r) not in [TYPE_INT, TYPE_FLOAT]:
			errors.append("wet_policy fields must be numeric")
		else:
			var wf: float = float(w)
			var df: float = float(d)
			var rf: float = float(r)
			if not (is_finite(wf) and is_finite(df) and is_finite(rf)):
				errors.append("wet_policy fields must be finite")
			elif not (rf >= 0.0 and rf < wf and wf < df and df <= 100.0):
				errors.append("wet_policy requires 0 <= recover < warning < disable <= 100")

	var env_raw: Variant = data.get("environment_rules", null)
	if not (env_raw is Array):
		errors.append("environment_rules must be array")
	else:
		_validate_rule_array(env_raw as Array, "environment", errors, registry)

	var res_raw: Variant = data.get("resonance_rules", null)
	if not (res_raw is Array):
		errors.append("resonance_rules must be array")
	else:
		_validate_rule_array(res_raw as Array, "resonance", errors, registry)
	return errors


static func _validate_rule_array(arr: Array, kind: String, errors: PackedStringArray, registry: ArtworkCardRegistry) -> void:
	var seen_ids: Dictionary = {}
	for i: int in range(arr.size()):
		var entry_var: Variant = arr[i]
		var prefix: String = "%s[%d]" % [kind, i]
		if not (entry_var is Dictionary):
			errors.append("%s must be object" % prefix)
			continue
		var rule: Dictionary = entry_var as Dictionary
		var id_text: String = ""
		var id_raw: Variant = rule.get("id", null)
		if typeof(id_raw) == TYPE_STRING or typeof(id_raw) == TYPE_STRING_NAME:
			id_text = str(id_raw).strip_edges()
		if id_text == "":
			errors.append("%s.id missing" % prefix)
		elif seen_ids.has(id_text):
			errors.append("%s duplicate id '%s'" % [prefix, id_text])
		else:
			seen_ids[id_text] = true
		var name_raw: Variant = rule.get("name", null)
		if typeof(name_raw) not in [TYPE_STRING, TYPE_STRING_NAME] or str(name_raw).strip_edges() == "":
			errors.append("%s.name missing" % prefix)

		for key_var: Variant in rule.keys():
			var key_s: String = str(key_var)
			if FORBIDDEN_SELECTOR_KEYS.has(key_s):
				errors.append("%s forbidden selector key '%s'" % [prefix, key_s])
		if registry != null:
			_check_no_card_id_value(rule, prefix, registry, errors)

		if kind == "environment":
			var cat_raw: Variant = rule.get("category", null)
			if typeof(cat_raw) not in [TYPE_STRING, TYPE_STRING_NAME] or not ALLOWED_CATEGORIES.has(str(cat_raw).strip_edges()):
				errors.append("%s invalid category" % prefix)
			var min_deck_raw: Variant = rule.get("min_deck_index", null)
			if typeof(min_deck_raw) not in [TYPE_INT, TYPE_FLOAT] or float(min_deck_raw) != floorf(float(min_deck_raw)) or int(min_deck_raw) < 0:
				errors.append("%s invalid min_deck_index" % prefix)
			_validate_cap_list(rule.get("required_capabilities", null), prefix + ".required_capabilities", errors)
			_validate_cap_list(rule.get("excluded_capabilities", null), prefix + ".excluded_capabilities", errors)
			if str(rule.get("scope", "")) != "compartment":
				errors.append("%s scope must be compartment" % prefix)
		else:
			var mg: Variant = rule.get("min_groups", null)
			if typeof(mg) not in [TYPE_INT, TYPE_FLOAT] or float(mg) != floorf(float(mg)) or not (int(mg) in [2, 3]):
				errors.append("%s min_groups must be 2 or 3" % prefix)
			var mc: Variant = rule.get("min_categories", null)
			if typeof(mc) not in [TYPE_INT, TYPE_FLOAT] or float(mc) != floorf(float(mc)) or int(mc) < 1 or (typeof(mg) in [TYPE_INT, TYPE_FLOAT] and int(mc) > int(mg)):
				errors.append("%s invalid min_categories" % prefix)
			if str(rule.get("scope", "")) != "deck":
				errors.append("%s scope must be deck" % prefix)

		if str(rule.get("op", "")) != "MULT":
			errors.append("%s op must be MULT" % prefix)
		var sk_raw: Variant = rule.get("stat_key", null)
		if typeof(sk_raw) not in [TYPE_STRING, TYPE_STRING_NAME] or not ALLOWED_STAT_KEYS.has(str(sk_raw).strip_edges()):
			errors.append("%s invalid stat_key" % prefix)
		var val_raw: Variant = rule.get("value", null)
		if typeof(val_raw) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(val_raw)) or float(val_raw) <= 0.0 or float(val_raw) > 0.05 + 0.0000001:
			errors.append("%s value must be in (0, 0.05]" % prefix)


static func _validate_cap_list(raw: Variant, label: String, errors: PackedStringArray) -> void:
	if not (raw is Array):
		errors.append("%s must be array" % label)
		return
	for item: Variant in (raw as Array):
		if typeof(item) not in [TYPE_STRING, TYPE_STRING_NAME] or str(item).strip_edges() == "":
			errors.append("%s item must be non-empty string" % label)
			continue
		if not KNOWN_CAPABILITIES.has(str(item).strip_edges()):
			errors.append("%s unknown capability '%s'" % [label, str(item)])


static func _check_no_card_id_value(value: Variant, path: String, registry: ArtworkCardRegistry, errors: PackedStringArray) -> void:
	if value is Dictionary:
		for k: Variant in (value as Dictionary).keys():
			_check_no_card_id_value((value as Dictionary)[k], "%s.%s" % [path, str(k)], registry, errors)
	elif value is Array:
		var idx: int = 0
		for item: Variant in (value as Array):
			_check_no_card_id_value(item, "%s[%d]" % [path, idx], registry, errors)
			idx += 1
	elif typeof(value) in [TYPE_STRING, TYPE_STRING_NAME]:
		var s: String = str(value).strip_edges()
		if s != "" and registry.has_card(StringName(s)):
			errors.append("%s contains concrete artwork id selector '%s'" % [path, s])
