class_name WeatherCardRegistry
extends RefCounted
## 夜间灾害天气卡带读卡器（主板组件，零具体天气/角色硬编码）。
##
## 职责边界：
## - 从 data/weather_cards.json 加载并校验标准天气卡 Schema；
## - 对 chips 行为芯片执行严格白名单与参数类型校验，自动剔除非法芯片与非法权重卡片；
## - 提供按天数过滤（min_day <= day）的只读查询与单测隔离动态注入接口（register_card / register_card_for_test）。

const DEFAULT_DATA_PATH: String = "res://data/weather_cards.json"
const DEFAULT_UI_COLOR: String = "#5C8FB8"

const CHIP_STAT_MODIFIER: String = "stat_modifier"
const CHIP_PERIODIC_HAZARD_BURST: String = "periodic_hazard_burst"
const CHIP_PERIODIC_POWER_SURGE: String = "periodic_power_surge"
const CHIP_HAZARD_TARGET_BIAS: String = "hazard_target_bias"
const CHIP_EXPOSED_ROOF_INFLOW: String = "exposed_roof_inflow"
const CHIP_CREW_VISION_LIMIT: String = "crew_vision_limit"
const CHIP_COLD_DECK_SLIP: String = "cold_deck_slip"
const CHIP_PERIODIC_PUMP_IMPAIRMENT: String = "periodic_pump_impairment"
const CHIP_TIDE_DRAFT_PRESSURE: String = "tide_draft_pressure"
const CHIP_ZONE_INFLOW_MODIFIER: String = "zone_inflow_modifier"
const CHIP_ZONE_PASSIVE_SEEPAGE: String = "zone_passive_seepage"
const CHIP_ZONE_PUMP_EFFICIENCY_MODIFIER: String = "zone_pump_efficiency_modifier"

const ALLOWED_CHIP_TYPES: Array[String] = [
	CHIP_STAT_MODIFIER,
	CHIP_PERIODIC_HAZARD_BURST,
	CHIP_PERIODIC_POWER_SURGE,
	CHIP_HAZARD_TARGET_BIAS,
	CHIP_EXPOSED_ROOF_INFLOW,
	CHIP_CREW_VISION_LIMIT,
	CHIP_COLD_DECK_SLIP,
	CHIP_PERIODIC_PUMP_IMPAIRMENT,
	CHIP_TIDE_DRAFT_PRESSURE,
	CHIP_ZONE_INFLOW_MODIFIER,
	CHIP_ZONE_PASSIVE_SEEPAGE,
	CHIP_ZONE_PUMP_EFFICIENCY_MODIFIER,
]

const ALLOWED_MODIFIER_TARGETS: Array[String] = ["flood", "hazard"]
const ALLOWED_MODIFIER_OPS: Array[String] = ["ADD", "MULT", "OVERRIDE"]
const ALLOWED_BURST_KINDS: Array[String] = ["window_breach", "hull_leak", "any"]
const ALLOWED_BIAS_ZONES: Array[String] = ["bottom_deck", "top_deck", "outer_wall"]
const ALLOWED_SURGE_ZONES: Array[String] = ["any", "top_deck", "bottom_deck"]

var _cards: Dictionary = {}
var _order: Array[StringName] = []
var _compound_policy: Dictionary = {}


static func default_compound_policy() -> Dictionary:
	return {
		"max_cards": 2,
		"peak_only": true,
		"min_day": 10,
		"cooldown_days": 2,
		"repeat_pair_cooldown": 1,
		"min_impact_gap_sec": 6.0,
		"warning_lead_sec": 5.0,
		"probability_curve": {"12": 0.5, "15": 0.75, "18": 1.0},
		"standard_finale_difficulty_ids": [],
		"standard_finale_chance": 0.0,
	}


static func normalize_compound_policy(raw: Variant) -> Dictionary:
	var out: Dictionary = default_compound_policy()
	if not (raw is Dictionary):
		return out
	var d: Dictionary = raw as Dictionary
	for key: String in ["max_cards", "min_day", "cooldown_days", "repeat_pair_cooldown"]:
		if d.has(key) and _is_finite_number(d[key]):
			out[key] = maxi(int(d[key]), 0)
	out["max_cards"] = clampi(int(out["max_cards"]), 1, 2)
	out["min_day"] = maxi(int(out["min_day"]), 1)
	if d.has("peak_only"):
		out["peak_only"] = bool(d["peak_only"])
	for key: String in ["min_impact_gap_sec", "warning_lead_sec"]:
		if d.has(key) and _is_finite_number(d[key]):
			out[key] = maxf(float(d[key]), 0.0)
	if d.has("probability_curve") and d["probability_curve"] is Dictionary:
		var curve: Dictionary = {}
		for k_var: Variant in (d["probability_curve"] as Dictionary).keys():
			var v: Variant = (d["probability_curve"] as Dictionary)[k_var]
			var day_key := maxi(int(str(k_var).to_int()), 1)
			if _is_finite_number(v):
				curve[str(day_key)] = clampf(float(v), 0.0, 1.0)
		out["probability_curve"] = curve
	out["standard_finale_difficulty_ids"] = _normalize_string_array(d.get("standard_finale_difficulty_ids", []))
	if d.has("standard_finale_chance") and _is_finite_number(d["standard_finale_chance"]):
		out["standard_finale_chance"] = clampf(float(d["standard_finale_chance"]), 0.0, 1.0)
	return out


## 从指定 JSON 文件加载天气卡带集合。返回是否至少成功加载 1 张合法卡带。
func load_from_file(path: String = DEFAULT_DATA_PATH) -> bool:
	var data: Dictionary = ConfigLoader.load_dict(path)
	if data.is_empty():
		return false
	var raw_cards: Variant = data.get("cards", null)
	if not (raw_cards is Array):
		push_error("WeatherCardRegistry: %s 缺少有效的 cards 数组" % path)
		return false
	var ok := load_from_array(raw_cards as Array)
	_compound_policy = normalize_compound_policy(data.get("compound_policy", {}))
	return ok


## 清空当前读卡器并从内存数组加载（单测隔离用）。
func load_from_array(cards: Array) -> bool:
	clear()
	var loaded: int = 0
	for item: Variant in cards:
		if not (item is Dictionary):
			push_warning("WeatherCardRegistry: 跳过非字典天气卡条目")
			continue
		if register_card(item as Dictionary):
			loaded += 1
	return loaded > 0


## 清空全部已注册卡带。
func clear() -> void:
	_cards.clear()
	_order.clear()
	_compound_policy = default_compound_policy()


## 注册或覆写单张天气卡带（通过 Schema 校验后入库）。
func register_card(card_dict: Dictionary) -> bool:
	var normalized: Dictionary = validate_and_normalize_card(card_dict)
	if normalized.is_empty():
		return false
	var card_id: StringName = normalized["id"] as StringName
	if not _cards.has(card_id):
		_order.append(card_id)
	_cards[card_id] = normalized
	return true


## 单测运行时动态注入天气卡带的语义别名。
func register_card_for_test(card_dict: Dictionary) -> bool:
	return register_card(card_dict)


## 是否属于芯片白名单类型。
static func is_allowed_chip_type(chip_type: String) -> bool:
	return ALLOWED_CHIP_TYPES.has(chip_type)


## 校验并规范化单张天气卡字典；非法返回空字典。
static func validate_and_normalize_card(raw: Dictionary) -> Dictionary:
	var raw_id: String = str(raw.get("id", "")).strip_edges()
	var display_name: String = str(raw.get("name", "")).strip_edges()
	if raw_id == "" or display_name == "":
		push_warning("WeatherCardRegistry: 天气卡缺少必需字段 id 或 name")
		return {}

	var min_day_val: Variant = raw.get("min_day", 1)
	if not _is_finite_number(min_day_val):
		push_warning("WeatherCardRegistry: 天气卡 %s 的 min_day 非数字" % raw_id)
		return {}
	var min_day_f: float = float(min_day_val)
	if min_day_f != floorf(min_day_f) or int(min_day_f) < 1:
		push_warning("WeatherCardRegistry: 天气卡 %s 的 min_day 必须为 >= 1 的整数" % raw_id)
		return {}
	var min_day: int = int(min_day_f)

	var weight_val: Variant = raw.get("weight", null)
	if not _is_finite_number(weight_val):
		push_warning("WeatherCardRegistry: 天气卡 %s 缺少有效数字 weight" % raw_id)
		return {}
	var weight: float = float(weight_val)
	if weight <= 0.0:
		push_warning("WeatherCardRegistry: 天气卡 %s 的 weight 必须 > 0（当前 %.3f）" % [raw_id, weight])
		return {}

	var short_tag: String = str(raw.get("short_tag", "")).strip_edges()
	if short_tag == "":
		short_tag = display_name.substr(0, 4)

	var description: String = str(raw.get("description", "")).strip_edges()
	var ui_color: String = str(raw.get("ui_color", DEFAULT_UI_COLOR)).strip_edges()
	if ui_color == "" or not Color.html_is_valid(ui_color):
		ui_color = DEFAULT_UI_COLOR

	var weight_stat_key: String = ""
	if raw.has("weight_stat_key"):
		var wkey_var: Variant = raw.get("weight_stat_key")
		if wkey_var is String:
			weight_stat_key = (wkey_var as String).strip_edges()
		elif wkey_var != null:
			push_warning("WeatherCardRegistry: 天气卡 %s 的 weight_stat_key 非字符串，已忽略" % raw_id)

	var chips: Array[Dictionary] = _normalize_chips(raw_id, raw.get("chips", []))
	var trip_cap := 0.0
	if raw.has("power_trip_threshold_cap_pct") and _is_finite_number(raw.get("power_trip_threshold_cap_pct")):
		trip_cap = maxf(float(raw.get("power_trip_threshold_cap_pct", 0.0)), 0.0)

	return {
		"id": StringName(raw_id),
		"name": display_name,
		"short_tag": short_tag,
		"description": description,
		"min_day": min_day,
		"weight": weight,
		"weight_stat_key": weight_stat_key,
		"ui_color": ui_color,
		"power_trip_threshold_cap_pct": trip_cap,
		"compound": _normalize_compound_meta(raw.get("compound", {})),
		"chips": chips,
	}


static func _normalize_string_array(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for item: Variant in v as Array:
			var s := str(item).strip_edges()
			if s != "" and not out.has(s):
				out.append(s)
	return out


static func _normalize_compound_meta(raw: Variant) -> Dictionary:
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return {}
	var d: Dictionary = raw as Dictionary
	var mult := 1.0
	if d.has("secondary_weight_mult") and _is_finite_number(d["secondary_weight_mult"]):
		mult = maxf(float(d["secondary_weight_mult"]), 0.0)
	var chip_overrides: Dictionary = {}
	if d.get("chip_param_overrides", null) is Dictionary:
		for ctype_var: Variant in (d["chip_param_overrides"] as Dictionary).keys():
			var pv: Variant = (d["chip_param_overrides"] as Dictionary)[ctype_var]
			if is_allowed_chip_type(str(ctype_var)) and pv is Dictionary:
				var override_clean: Dictionary = _sanitize_chip_override_params(str(ctype_var), pv as Dictionary)
				if not override_clean.is_empty():
					chip_overrides[str(ctype_var)] = override_clean
	var stat_overrides: Dictionary = {}
	if d.get("stat_param_overrides", null) is Dictionary:
		for skey_var: Variant in (d["stat_param_overrides"] as Dictionary).keys():
			var sv: Variant = (d["stat_param_overrides"] as Dictionary)[skey_var]
			if _is_finite_number(sv):
				stat_overrides[str(skey_var)] = float(sv)
	return {
		"enabled": bool(d.get("enabled", false)),
		"secondary_weight_mult": mult,
		"exclusive_tags": _normalize_string_array(d.get("exclusive_tags", [])),
		"conflict_tags": _normalize_string_array(d.get("conflict_tags", [])),
		"chip_param_overrides": chip_overrides,
		"stat_param_overrides": stat_overrides,
	}


## 复合芯片参数覆写按芯片类型强校验：非法字段直接丢弃，避免绕过注册期校验。
static func _is_string_array(v: Variant) -> bool:
	if not (v is Array):
		return false
	for item: Variant in v as Array:
		if not (item is String):
			return false
	return true


static func _sanitize_chip_override_params(chip_type: String, raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	match chip_type:
		CHIP_CREW_VISION_LIMIT:
			if raw.has("vision_radius_cells"):
				var radius_v: Variant = raw["vision_radius_cells"]
				if _is_finite_number(radius_v) and float(radius_v) >= 1.0 and float(radius_v) == floorf(float(radius_v)):
					out["vision_radius_cells"] = int(radius_v)
			if raw.has("fog_visual_intensity"):
				var fog_v: Variant = raw["fog_visual_intensity"]
				if _is_finite_number(fog_v) and float(fog_v) >= 0.0 and float(fog_v) <= 1.0:
					out["fog_visual_intensity"] = float(fog_v)
			if raw.has("same_compartment_always_visible") and raw["same_compartment_always_visible"] is bool:
				out["same_compartment_always_visible"] = bool(raw["same_compartment_always_visible"])
			if raw.has("hide_distant_indicators") and raw["hide_distant_indicators"] is bool:
				out["hide_distant_indicators"] = bool(raw["hide_distant_indicators"])
		CHIP_COLD_DECK_SLIP:
			if raw.has("min_water_pct") and _is_finite_number(raw["min_water_pct"]):
				var mw := float(raw["min_water_pct"])
				if mw >= 0.0 and mw <= 100.0:
					out["min_water_pct"] = mw
			if raw.has("outer_edge_always_wet") and raw["outer_edge_always_wet"] is bool:
				out["outer_edge_always_wet"] = bool(raw["outer_edge_always_wet"])
			if raw.has("trigger_sec") and _is_finite_number(raw["trigger_sec"]) and float(raw["trigger_sec"]) > 0.0:
				out["trigger_sec"] = float(raw["trigger_sec"])
			if raw.has("stun_sec") and _is_finite_number(raw["stun_sec"]) and float(raw["stun_sec"]) > 0.0:
				out["stun_sec"] = float(raw["stun_sec"])
			if raw.has("cooldown_sec") and _is_finite_number(raw["cooldown_sec"]) and float(raw["cooldown_sec"]) >= 0.0:
				out["cooldown_sec"] = float(raw["cooldown_sec"])
			if raw.has("chill_move_mult_add") and _is_finite_number(raw["chill_move_mult_add"]):
				var cm := float(raw["chill_move_mult_add"])
				if cm >= -0.60 and cm <= 0.0:
					out["chill_move_mult_add"] = cm
			if raw.has("chill_repair_sec_mult_add") and _is_finite_number(raw["chill_repair_sec_mult_add"]):
				var cr := float(raw["chill_repair_sec_mult_add"])
				if cr >= 0.0 and cr <= 1.0:
					out["chill_repair_sec_mult_add"] = cr
		CHIP_PERIODIC_PUMP_IMPAIRMENT:
			for key_str: String in ["kind", "label", "action_label"]:
				if raw.has(key_str) and raw[key_str] is String and str(raw[key_str]).strip_edges() != "":
					out[key_str] = str(raw[key_str]).strip_edges()
			if raw.has("first_delay_sec") and _is_finite_number(raw["first_delay_sec"]) and float(raw["first_delay_sec"]) > 0.0:
				out["first_delay_sec"] = float(raw["first_delay_sec"])
			if raw.has("interval_sec") and _is_finite_number(raw["interval_sec"]) and float(raw["interval_sec"]) > 0.0:
				out["interval_sec"] = float(raw["interval_sec"])
			if raw.has("target_count") and _is_finite_number(raw["target_count"]):
				var tc := float(raw["target_count"])
				if tc >= 1.0 and tc == floorf(tc):
					out["target_count"] = int(tc)
			if raw.has("prefer_outer_edge") and raw["prefer_outer_edge"] is bool:
				out["prefer_outer_edge"] = bool(raw["prefer_outer_edge"])
			if raw.has("efficiency_penalty") and _is_finite_number(raw["efficiency_penalty"]):
				var ep := float(raw["efficiency_penalty"])
				if ep > 0.0 and ep <= 1.0:
					out["efficiency_penalty"] = ep
			if raw.has("duration_sec") and _is_finite_number(raw["duration_sec"]) and float(raw["duration_sec"]) > 0.0:
				out["duration_sec"] = float(raw["duration_sec"])
			if raw.has("clear_hold_sec") and _is_finite_number(raw["clear_hold_sec"]) and float(raw["clear_hold_sec"]) > 0.0:
				out["clear_hold_sec"] = float(raw["clear_hold_sec"])
			if raw.has("impact_surge_pct") and _is_finite_number(raw["impact_surge_pct"]):
				var isp := float(raw["impact_surge_pct"])
				if isp >= 0.0 and isp <= 30.0:
					out["impact_surge_pct"] = isp
			if raw.has("bail_rate_penalty") and _is_finite_number(raw["bail_rate_penalty"]):
				var brp := float(raw["bail_rate_penalty"])
				if brp >= 0.0 and brp <= 0.80:
					out["bail_rate_penalty"] = brp
			if raw.has("blocked_by_hull_guard") and raw["blocked_by_hull_guard"] is bool:
				out["blocked_by_hull_guard"] = bool(raw["blocked_by_hull_guard"])
			if raw.has("guard_traits") and _is_string_array(raw["guard_traits"]):
				out["guard_traits"] = _normalize_string_array(raw["guard_traits"])
			if raw.has("guard_zones") and _is_string_array(raw["guard_zones"]):
				out["guard_zones"] = _normalize_string_array(raw["guard_zones"])
			if raw.has("warning_lead_sec") and _is_finite_number(raw["warning_lead_sec"]) and float(raw["warning_lead_sec"]) >= 0.0:
				out["warning_lead_sec"] = float(raw["warning_lead_sec"])
			if raw.has("warning_text") and raw["warning_text"] is String:
				out["warning_text"] = str(raw["warning_text"]).strip_edges()
		CHIP_TIDE_DRAFT_PRESSURE:
			if raw.has("sink_pressure_mult") and _is_finite_number(raw["sink_pressure_mult"]):
				var sp := float(raw["sink_pressure_mult"])
				if sp > 0.5 and sp <= 2.5:
					out["sink_pressure_mult"] = sp
		CHIP_ZONE_INFLOW_MODIFIER:
			if raw.has("deck_index") and _is_finite_number(raw["deck_index"]):
				var di := float(raw["deck_index"])
				if di >= 0.0 and di == floorf(di):
					out["deck_index"] = int(di)
			if raw.has("leak_inflow_mult_add") and _is_finite_number(raw["leak_inflow_mult_add"]):
				var la := float(raw["leak_inflow_mult_add"])
				if la >= -0.5 and la <= 2.0:
					out["leak_inflow_mult_add"] = la
		CHIP_ZONE_PASSIVE_SEEPAGE:
			if raw.has("deck_index") and _is_finite_number(raw["deck_index"]):
				var di_s := float(raw["deck_index"])
				if di_s >= 0.0 and di_s == floorf(di_s):
					out["deck_index"] = int(di_s)
			if raw.has("inflow_per_sec") and _is_finite_number(raw["inflow_per_sec"]):
				var ips := float(raw["inflow_per_sec"])
				if ips > 0.0 and ips <= 5.0:
					out["inflow_per_sec"] = ips
		CHIP_ZONE_PUMP_EFFICIENCY_MODIFIER:
			if raw.has("deck_index") and _is_finite_number(raw["deck_index"]):
				var di_p := float(raw["deck_index"])
				if di_p >= 0.0 and di_p == floorf(di_p):
					out["deck_index"] = int(di_p)
			if raw.has("pump_eff_mult_add") and _is_finite_number(raw["pump_eff_mult_add"]):
				var pa := float(raw["pump_eff_mult_add"])
				if pa >= -0.80 and pa <= 0.50:
					out["pump_eff_mult_add"] = pa
		_:
			return raw.duplicate(true)
	return out


static func _normalize_chips(card_id: String, raw_chips: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if raw_chips == null:
		return result
	if not (raw_chips is Array):
		push_warning("WeatherCardRegistry: 天气卡 %s 的 chips 应为数组，已忽略" % card_id)
		return result
	for entry: Variant in raw_chips as Array:
		var norm: Dictionary = _normalize_chip_entry(card_id, entry)
		if norm.is_empty():
			continue
		result.append(norm)
	return result


static func _normalize_chip_entry(card_id: String, entry: Variant) -> Dictionary:
	if not (entry is Dictionary):
		push_warning("WeatherCardRegistry: 天气卡 %s 跳过非字典芯片条目" % card_id)
		return {}
	var dict: Dictionary = entry as Dictionary
	var chip_type: String = str(dict.get("type", "")).strip_edges()
	if not is_allowed_chip_type(chip_type):
		push_warning("WeatherCardRegistry: 天气卡 %s 剔除未知/非法芯片类型 '%s'" % [card_id, chip_type])
		return {}

	var raw_params: Variant = dict.get("params", {})
	if not (raw_params is Dictionary):
		push_warning("WeatherCardRegistry: 天气卡 %s 的芯片 '%s' 缺少有效 params 字典" % [card_id, chip_type])
		return {}
	var p: Dictionary = raw_params as Dictionary
	var norm_params: Dictionary = {}

	match chip_type:
		CHIP_STAT_MODIFIER:
			var target: String = str(p.get("target", "")).strip_edges().to_lower()
			var stat_key: String = str(p.get("stat_key", "")).strip_edges()
			var op_str: String = str(p.get("op", "")).strip_edges().to_upper()
			var val: Variant = p.get("value", null)
			if not ALLOWED_MODIFIER_TARGETS.has(target) or stat_key == "" \
				or not ALLOWED_MODIFIER_OPS.has(op_str) or not _is_finite_number(val):
				push_warning("WeatherCardRegistry: 天气卡 %s 的 stat_modifier 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"target": target,
				"stat_key": stat_key,
				"op": op_str,
				"value": float(val),
			}
		CHIP_PERIODIC_HAZARD_BURST:
			var first_delay_v: Variant = p.get("first_delay_sec", 10.0)
			var interval_v: Variant = p.get("interval_sec", 18.0)
			var count_v: Variant = p.get("burst_count", 1)
			var lead_v: Variant = p.get("warning_lead_sec", 3.0)
			var prefer_kind: String = str(p.get("prefer_kind", "any")).strip_edges()
			if not _is_finite_number(first_delay_v) or float(first_delay_v) <= 0.0 \
				or not _is_finite_number(interval_v) or float(interval_v) <= 0.0 \
				or not _is_finite_number(count_v) or int(count_v) < 1 \
				or not _is_finite_number(lead_v) or float(lead_v) < 0.0 \
				or not ALLOWED_BURST_KINDS.has(prefer_kind):
				push_warning("WeatherCardRegistry: 天气卡 %s 的 periodic_hazard_burst 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"first_delay_sec": float(first_delay_v),
				"interval_sec": float(interval_v),
				"burst_count": maxi(int(count_v), 1),
				"prefer_kind": prefer_kind,
				"warning_lead_sec": float(lead_v),
				"warning_text": str(p.get("warning_text", "")).strip_edges(),
				"strict_prefer_kind": bool(p.get("strict_prefer_kind", false)),
				"spread_targets": bool(p.get("spread_targets", false)),
			}
		CHIP_PERIODIC_POWER_SURGE:
			var first_delay_v: Variant = p.get("first_delay_sec", 14.0)
			var interval_v: Variant = p.get("interval_sec", 22.0)
			var target_count_v: Variant = p.get("target_count", 1)
			var min_water_v: Variant = p.get("min_water_pct", 10.0)
			var target_zone: String = str(p.get("target_zone", "any")).strip_edges().to_lower()
			var lead_v: Variant = p.get("warning_lead_sec", 3.0)
			if not _is_finite_number(first_delay_v) or float(first_delay_v) <= 0.0 \
				or not _is_finite_number(interval_v) or float(interval_v) <= 0.0 \
				or not _is_finite_number(target_count_v) or int(target_count_v) < 1 \
				or not _is_finite_number(min_water_v) or float(min_water_v) < 0.0 or float(min_water_v) > 100.0 \
				or not ALLOWED_SURGE_ZONES.has(target_zone) \
				or not _is_finite_number(lead_v) or float(lead_v) < 0.0:
				push_warning("WeatherCardRegistry: 天气卡 %s 的 periodic_power_surge 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"first_delay_sec": float(first_delay_v),
				"interval_sec": float(interval_v),
				"target_count": maxi(int(target_count_v), 1),
				"min_water_pct": clampf(float(min_water_v), 0.0, 100.0),
				"target_zone": target_zone,
				"warning_lead_sec": float(lead_v),
				"warning_text": str(p.get("warning_text", "")).strip_edges(),
			}
		CHIP_HAZARD_TARGET_BIAS:
			var zone: String = str(p.get("zone", "")).strip_edges()
			var mult_v: Variant = p.get("weight_multiplier", 1.0)
			if not ALLOWED_BIAS_ZONES.has(zone) or not _is_finite_number(mult_v) or float(mult_v) <= 0.0:
				push_warning("WeatherCardRegistry: 天气卡 %s 的 hazard_target_bias 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"zone": zone,
				"weight_multiplier": float(mult_v),
			}
		CHIP_EXPOSED_ROOF_INFLOW:
			var inflow_v: Variant = p.get("inflow_per_sec", null)
			if not _is_finite_number(inflow_v) or float(inflow_v) <= 0.0:
				push_warning("WeatherCardRegistry: 天气卡 %s 的 exposed_roof_inflow 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"inflow_per_sec": float(inflow_v),
			}
		CHIP_CREW_VISION_LIMIT:
			var radius_v: Variant = p.get("vision_radius_cells", null)
			var fog_v: Variant = p.get("fog_visual_intensity", null)
			var same_v: Variant = p.get("same_compartment_always_visible", true)
			var hide_ind_v: Variant = p.get("hide_distant_indicators", false)
			if not _is_finite_number(radius_v) or float(radius_v) < 1.0 \
					or float(radius_v) != floorf(float(radius_v)) \
					or not _is_finite_number(fog_v) or float(fog_v) < 0.0 or float(fog_v) > 1.0 \
					or not (same_v is bool) \
					or not (hide_ind_v is bool):
				push_warning("WeatherCardRegistry: 天气卡 %s 的 crew_vision_limit 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"vision_radius_cells": int(radius_v),
				"same_compartment_always_visible": bool(same_v),
				"fog_visual_intensity": float(fog_v),
				"hide_distant_indicators": bool(hide_ind_v),
			}
		CHIP_COLD_DECK_SLIP:
			var mw_v: Variant = p.get("min_water_pct", null)
			var oe_v: Variant = p.get("outer_edge_always_wet", null)
			var tr_v: Variant = p.get("trigger_sec", null)
			var st_v: Variant = p.get("stun_sec", null)
			var cd_v: Variant = p.get("cooldown_sec", null)
			var cm_v: Variant = p.get("chill_move_mult_add", 0.0)
			var cr_v: Variant = p.get("chill_repair_sec_mult_add", 0.0)
			if not _is_finite_number(mw_v) or float(mw_v) < 0.0 or float(mw_v) > 100.0 \
					or not (oe_v is bool) \
					or not _is_finite_number(tr_v) or float(tr_v) <= 0.0 \
					or not _is_finite_number(st_v) or float(st_v) <= 0.0 \
					or not _is_finite_number(cd_v) or float(cd_v) < 0.0 \
					or not _is_finite_number(cm_v) or float(cm_v) < -0.60 or float(cm_v) > 0.0 \
					or not _is_finite_number(cr_v) or float(cr_v) < 0.0 or float(cr_v) > 1.0:
				push_warning("WeatherCardRegistry: 天气卡 %s 的 cold_deck_slip 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"min_water_pct": float(mw_v),
				"outer_edge_always_wet": bool(oe_v),
				"trigger_sec": float(tr_v),
				"stun_sec": float(st_v),
				"cooldown_sec": float(cd_v),
				"chill_move_mult_add": float(cm_v),
				"chill_repair_sec_mult_add": float(cr_v),
			}
		CHIP_PERIODIC_PUMP_IMPAIRMENT:
			var kind_s: String = str(p.get("kind", "")).strip_edges()
			var label_s: String = str(p.get("label", "")).strip_edges()
			var action_s: String = str(p.get("action_label", "")).strip_edges()
			var first_d_v: Variant = p.get("first_delay_sec", null)
			var interval_v2: Variant = p.get("interval_sec", null)
			var count_v2: Variant = p.get("target_count", null)
			var prefer_v: Variant = p.get("prefer_outer_edge", true)
			var pen_v: Variant = p.get("efficiency_penalty", null)
			var dur_v: Variant = p.get("duration_sec", null)
			var clear_v: Variant = p.get("clear_hold_sec", null)
			var isp_v: Variant = p.get("impact_surge_pct", 0.0)
			var brp_v: Variant = p.get("bail_rate_penalty", 0.0)
			var blocked_v: Variant = p.get("blocked_by_hull_guard", false)
			var gt_v: Variant = p.get("guard_traits", [])
			var gz_v: Variant = p.get("guard_zones", [])
			var lead_p_v: Variant = p.get("warning_lead_sec", 0.0)
			var valid_count: bool = _is_finite_number(count_v2) and float(count_v2) >= 1.0 and float(count_v2) == floorf(float(count_v2))
			var valid_pen: bool = _is_finite_number(pen_v) and float(pen_v) > 0.0 and float(pen_v) <= 1.0
			var valid_isp: bool = _is_finite_number(isp_v) and float(isp_v) >= 0.0 and float(isp_v) <= 30.0
			var valid_brp: bool = _is_finite_number(brp_v) and float(brp_v) >= 0.0 and float(brp_v) <= 0.80
			if kind_s == "" or label_s == "" or action_s == "" \
					or not _is_finite_number(first_d_v) or float(first_d_v) <= 0.0 \
					or not _is_finite_number(interval_v2) or float(interval_v2) <= 0.0 \
					or not valid_count or not (prefer_v is bool) \
					or not valid_pen or not valid_isp or not valid_brp \
					or not _is_finite_number(dur_v) or float(dur_v) <= 0.0 \
					or not _is_finite_number(clear_v) or float(clear_v) <= 0.0 \
					or not (blocked_v is bool) \
					or not _is_string_array(gt_v) or not _is_string_array(gz_v) \
					or not _is_finite_number(lead_p_v) or float(lead_p_v) < 0.0:
				push_warning("WeatherCardRegistry: 天气卡 %s 的 periodic_pump_impairment 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"kind": kind_s,
				"label": label_s,
				"action_label": action_s,
				"first_delay_sec": float(first_d_v),
				"interval_sec": float(interval_v2),
				"target_count": int(count_v2),
				"scale_target_with_pumps": bool(p.get("scale_target_with_pumps", false)),
				"prefer_outer_edge": bool(prefer_v),
				"efficiency_penalty": float(pen_v),
				"duration_sec": float(dur_v),
				"clear_hold_sec": float(clear_v),
				"impact_surge_pct": float(isp_v),
				"bail_rate_penalty": float(brp_v),
				"blocked_by_hull_guard": bool(blocked_v),
				"guard_traits": _normalize_string_array(gt_v),
				"guard_zones": _normalize_string_array(gz_v),
				"warning_lead_sec": float(lead_p_v),
				"warning_text": str(p.get("warning_text", "")).strip_edges(),
				"warning_desc": str(p.get("warning_desc", "")).strip_edges(),
			}
		CHIP_TIDE_DRAFT_PRESSURE:
			var sp_v: Variant = p.get("sink_pressure_mult", null)
			if not _is_finite_number(sp_v) or float(sp_v) <= 0.5 or float(sp_v) > 2.5:
				push_warning("WeatherCardRegistry: 天气卡 %s 的 tide_draft_pressure 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"sink_pressure_mult": float(sp_v),
			}
		CHIP_ZONE_INFLOW_MODIFIER:
			var deck_v: Variant = p.get("deck_index", null)
			var add_v: Variant = p.get("leak_inflow_mult_add", null)
			if not _is_finite_number(deck_v) or float(deck_v) < 0.0 or float(deck_v) != floorf(float(deck_v)) \
					or not _is_finite_number(add_v) or float(add_v) < -0.5 or float(add_v) > 2.0:
				push_warning("WeatherCardRegistry: 天气卡 %s 的 zone_inflow_modifier 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"deck_index": int(deck_v),
				"leak_inflow_mult_add": float(add_v),
			}
		CHIP_ZONE_PASSIVE_SEEPAGE:
			var deck_s_v: Variant = p.get("deck_index", null)
			var ips_v: Variant = p.get("inflow_per_sec", null)
			if not _is_finite_number(deck_s_v) or float(deck_s_v) < 0.0 or float(deck_s_v) != floorf(float(deck_s_v)) \
					or not _is_finite_number(ips_v) or float(ips_v) <= 0.0 or float(ips_v) > 5.0:
				push_warning("WeatherCardRegistry: 天气卡 %s 的 zone_passive_seepage 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"deck_index": int(deck_s_v),
				"inflow_per_sec": float(ips_v),
			}
		CHIP_ZONE_PUMP_EFFICIENCY_MODIFIER:
			var deck_p_v: Variant = p.get("deck_index", null)
			var pa_v: Variant = p.get("pump_eff_mult_add", null)
			if not _is_finite_number(deck_p_v) or float(deck_p_v) < 0.0 or float(deck_p_v) != floorf(float(deck_p_v)) \
					or not _is_finite_number(pa_v) or float(pa_v) < -0.80 or float(pa_v) > 0.50:
				push_warning("WeatherCardRegistry: 天气卡 %s 的 zone_pump_efficiency_modifier 参数非法，已剔除" % card_id)
				return {}
			norm_params = {
				"deck_index": int(deck_p_v),
				"pump_eff_mult_add": float(pa_v),
			}

	return {
		"type": chip_type,
		"params": norm_params,
	}


static func _is_finite_number(v: Variant) -> bool:
	if not (v is int or v is float):
		return false
	var f: float = float(v)
	return not is_nan(f) and not is_inf(f)


## 只读查询：按 id 获取天气卡副本；不存在返回空字典。
func get_card(id: StringName) -> Dictionary:
	if not _cards.has(id):
		return {}
	return (_cards[id] as Dictionary).duplicate(true)


## 只读查询：是否存在指定 id 的天气卡。
func has_card(id: StringName) -> bool:
	return _cards.has(id)


## 只读查询：已注册天气卡总数。
func get_card_count() -> int:
	return _order.size()


## 只读查询：按确定性顺序返回全部天气卡副本。
func get_all_cards() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for card_id: StringName in _order:
		result.append((_cards[card_id] as Dictionary).duplicate(true))
	return result


func get_compound_policy() -> Dictionary:
	return _compound_policy.duplicate(true)


func set_compound_policy_for_test(policy: Dictionary) -> void:
	_compound_policy = normalize_compound_policy(policy)


func is_card_compound_enabled(id: StringName) -> bool:
	if not _cards.has(id):
		return false
	return bool((_cards[id] as Dictionary).get("compound", {}).get("enabled", false))


static func are_compound_pair_compatible(card_a: Dictionary, card_b: Dictionary) -> bool:
	if card_a.is_empty() or card_b.is_empty():
		return false
	if not bool(card_a.get("compound", {}).get("enabled", false)) or not bool(card_b.get("compound", {}).get("enabled", false)):
		return false
	if card_a.get("id") == card_b.get("id"):
		return false
	var a_ex: Array = card_a.get("compound", {}).get("exclusive_tags", []) as Array
	var a_cf: Array = card_a.get("compound", {}).get("conflict_tags", []) as Array
	var b_ex: Array = card_b.get("compound", {}).get("exclusive_tags", []) as Array
	var b_cf: Array = card_b.get("compound", {}).get("conflict_tags", []) as Array
	for tag_var: Variant in a_ex:
		if b_cf.has(tag_var) or b_ex.has(tag_var):
			return false
	for tag_var2: Variant in b_ex:
		if a_cf.has(tag_var2):
			return false
	return true


## 只读查询：按确定性顺序返回所有满足 min_day <= day 的合法天气卡副本。
func get_eligible_cards(day: int) -> Array[Dictionary]:
	var safe_day: int = maxi(day, 1)
	var result: Array[Dictionary] = []
	for card_id: StringName in _order:
		var card: Dictionary = _cards[card_id] as Dictionary
		if int(card.get("min_day", 1)) <= safe_day:
			result.append(card.duplicate(true))
	return result
