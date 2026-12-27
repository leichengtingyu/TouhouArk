class_name EventCardRegistry
extends RefCounted
## 事件卡带读卡器（主板组件，零具体事件/天气/角色 ID 硬编码）。
##
## 职责边界：
## - 从 res://data/events（经 CardLoader 多文件分层加载）或单文件加载并校验标准事件卡 Schema；
## - 对 pool、conditions 条件芯片、options 选项与 effects 原子效果芯片执行严格白名单校验，
##   自动剔除非法条件/效果项并拒绝越界或不完整卡带；
## - 提供按 pool 查询、跨文件重复 id 错误透传与单测动态注入接口（register_card / register_card_for_test）。

const DEFAULT_DATA_PATH: String = "res://data/events"

const CurationRulesScript = preload("res://core/artwork_curation_rules.gd")
const SpatialRulesScript = preload("res://core/artwork_spatial_rules.gd")

const POOL_DAY_START: String = "day_start"
const POOL_SALVAGE: String = "salvage"
const POOL_MILESTONE: String = "milestone"
const POOL_GALLERY_VISIT: String = "gallery_visit"
const POOL_DISPATCH_DUO: String = "dispatch_duo"

const ALLOWED_POOLS: Array[String] = [
	POOL_DAY_START,
	POOL_SALVAGE,
	POOL_MILESTONE,
	POOL_GALLERY_VISIT,
	POOL_DISPATCH_DUO,
]

const COND_MIN_DAY: String = "min_day"
const COND_MAX_DAY: String = "max_day"
const COND_MIN_SCRAP: String = "min_scrap"
const COND_MIN_SPIRIT_JADE: String = "min_spirit_jade"
const COND_MIN_DECK_CELLS: String = "min_deck_cells"
const COND_FORECAST_HAS_CHIP: String = "forecast_has_chip"
const COND_HAS_CREW_TRAIT: String = "has_crew_trait"
const COND_FREE_SLOT: String = "has_free_crew_slot"
const COND_BLOCK_COUNT: String = "min_block_count"
const COND_CREW_ONBOARD: String = "crew_onboard"
const COND_CREW_NOT_ONBOARD: String = "crew_not_onboard"
const COND_MIN_CREW_ONBOARD_FROM: String = "min_crew_onboard_from"
const COND_FLAG_IS: String = "flag_is"
const COND_FLAG_NOT_SET: String = "flag_not_set"
const COND_MIN_MOUNTED_ARTWORKS: String = "min_mounted_artworks"
const COND_MIN_THEME_COUNT: String = "min_theme_count"
const COND_HAS_GALLERY_ENV: String = "has_gallery_env"
const COND_HAS_EXHIBITION_RESONANCE: String = "has_exhibition_resonance"
const COND_MIN_HULL_TIER: String = "min_hull_tier"
const COND_MAX_HULL_TIER: String = "max_hull_tier"
const COND_VOYAGE_MODE: String = "voyage_mode"
const COND_HAS_WORKSHOP: String = "has_workshop"
const COND_MIN_EMERGENCY_ITEM: String = "min_emergency_item"

const GALLERY_ONLY_CONDITIONS: Array[String] = [
	COND_MIN_MOUNTED_ARTWORKS,
	COND_MIN_THEME_COUNT,
	COND_HAS_GALLERY_ENV,
	COND_HAS_EXHIBITION_RESONANCE,
]

const ALLOWED_CONDITION_TYPES: Array[String] = [
	COND_MIN_DAY,
	COND_MAX_DAY,
	COND_MIN_SCRAP,
	COND_MIN_SPIRIT_JADE,
	COND_MIN_DECK_CELLS,
	COND_FORECAST_HAS_CHIP,
	COND_HAS_CREW_TRAIT,
	COND_FREE_SLOT,
	COND_BLOCK_COUNT,
	COND_CREW_ONBOARD,
	COND_CREW_NOT_ONBOARD,
	COND_MIN_CREW_ONBOARD_FROM,
	COND_FLAG_IS,
	COND_FLAG_NOT_SET,
	COND_MIN_MOUNTED_ARTWORKS,
	COND_MIN_THEME_COUNT,
	COND_HAS_GALLERY_ENV,
	COND_HAS_EXHIBITION_RESONANCE,
	COND_MIN_HULL_TIER,
	COND_MAX_HULL_TIER,
	COND_VOYAGE_MODE,
	COND_HAS_WORKSHOP,
	COND_MIN_EMERGENCY_ITEM,
]

const ALLOWED_VOYAGE_MODES: Array[String] = ["standard", "endless"]

const EFF_ADD_SCRAP: String = "add_scrap"
const EFF_ADD_SPIRIT_JADE: String = "add_spirit_jade"
const EFF_MODIFY_HULL: String = "modify_hull"
const EFF_ADD_TEMP_MODIFIER: String = "add_temp_modifier"
const EFF_SET_FLAG: String = "set_flag"
const EFF_RECRUIT: String = "recruit_crew"
const EFF_EMIT_TOAST: String = "emit_toast"
const EFF_RECORD_GUEST_VISIT: String = "record_guest_visit"
const EFF_ADD_EMERGENCY_ITEM: String = "add_emergency_item"

const ALLOWED_EFFECT_TYPES: Array[String] = [
	EFF_ADD_SCRAP,
	EFF_ADD_SPIRIT_JADE,
	EFF_MODIFY_HULL,
	EFF_ADD_TEMP_MODIFIER,
	EFF_SET_FLAG,
	EFF_RECRUIT,
	EFF_EMIT_TOAST,
	EFF_RECORD_GUEST_VISIT,
	EFF_ADD_EMERGENCY_ITEM,
]

const GALLERY_EFFECT_WHITELIST: Array[String] = [
	EFF_EMIT_TOAST,
	EFF_ADD_SCRAP,
	EFF_ADD_TEMP_MODIFIER,
	EFF_RECORD_GUEST_VISIT,
]

const GALLERY_GUARDIAN_MODIFIER_STATS: Dictionary = {
	"flood": ["leak_inflow_rate", "power_trip_threshold_pct", "pump_efficiency", "dawn_drain_ratio"],
	"hazard": ["repair_seconds"],
}
const GALLERY_MAX_ADD_SCRAP: int = 6

const ALLOWED_MODIFIER_TARGETS: Array[String] = ["flood", "hazard", "captain"]
const ALLOWED_MODIFIER_OPS: Array[String] = ["ADD", "MULT", "OVERRIDE"]

const MIN_OPTIONS_PER_CARD: int = 2
const MAX_OPTIONS_PER_CARD: int = 4

var _cards: Dictionary = {}
var _order: Array[StringName] = []
var _loaded_files: Array[String] = []
var _last_load_errors: Array[String] = []

static var _theme_ids_cache_loaded: bool = false
static var _theme_ids_cache: Dictionary = {}
static var _env_rule_ids_cache_loaded: bool = false
static var _env_rule_ids_cache: Dictionary = {}
static var _res_rule_ids_cache_loaded: bool = false
static var _res_rule_ids_cache: Dictionary = {}


## 从指定目录或 JSON 文件加载事件卡带集合。返回是否至少成功加载 1 张合法事件卡。
func load_from_file(path: String = DEFAULT_DATA_PATH) -> bool:
	clear()
	var load_res: Dictionary = CardLoader.load_card_entries(path)
	for f: Variant in load_res.get("files_loaded", []) as Array:
		_loaded_files.append(str(f))
	for err: Variant in load_res.get("errors", []) as Array:
		_last_load_errors.append(str(err))
	var raw_cards: Array = load_res.get("cards", []) as Array
	if raw_cards.is_empty():
		return false
	return _append_cards_from_array(raw_cards) > 0


## 清空当前读卡器并从内存数组加载（单测隔离用）。
func load_from_array(cards: Array) -> bool:
	clear()
	return _append_cards_from_array(cards) > 0


func _append_cards_from_array(cards: Array) -> int:
	var loaded: int = 0
	for item: Variant in cards:
		if not (item is Dictionary):
			push_warning("EventCardRegistry: 跳过非字典事件卡条目")
			continue
		var dict: Dictionary = item as Dictionary
		if dict.is_empty():
			push_warning("EventCardRegistry: 跳过空或非字典事件卡条目")
			continue
		if register_card(dict):
			loaded += 1
	return loaded


## 清空全部已注册事件卡与加载记录。
func clear() -> void:
	_cards.clear()
	_order.clear()
	_loaded_files.clear()
	_last_load_errors.clear()


## 只读查询：最近一次目录/文件加载实际读取的文件路径列表（按确定性加载顺序）。
func get_loaded_files() -> Array[String]:
	return _loaded_files.duplicate()


## 只读查询：最近一次加载收集到的错误信息（含跨文件重复 id 冲突告警）。
func get_last_load_errors() -> Array[String]:
	return _last_load_errors.duplicate()


## 注册或覆写单张事件卡（通过 Schema 校验后入库）。
func register_card(card_dict: Dictionary) -> bool:
	var normalized: Dictionary = validate_and_normalize_card(card_dict)
	if normalized.is_empty():
		return false
	var card_id: StringName = normalized["id"] as StringName
	if not _cards.has(card_id):
		_order.append(card_id)
	_cards[card_id] = normalized
	return true


## 单测运行时动态注入事件卡的语义别名。
func register_card_for_test(card_dict: Dictionary) -> bool:
	return register_card(card_dict)


static func is_allowed_pool(pool: String) -> bool:
	return ALLOWED_POOLS.has(pool)


static func is_allowed_condition_type(cond_type: String) -> bool:
	return ALLOWED_CONDITION_TYPES.has(cond_type)


static func is_allowed_effect_type(eff_type: String) -> bool:
	return ALLOWED_EFFECT_TYPES.has(eff_type)


## 校验并规范化单张事件卡字典；非法返回空字典。
static func validate_and_normalize_card(raw: Dictionary) -> Dictionary:
	var raw_id: String = str(raw.get("id", "")).strip_edges()
	var title: String = str(raw.get("title", "")).strip_edges()
	if raw_id == "" or title == "":
		push_warning("EventCardRegistry: 事件卡缺少必需字段 id 或 title")
		return {}

	var pool: String = str(raw.get("pool", "")).strip_edges()
	if not is_allowed_pool(pool):
		push_warning("EventCardRegistry: 事件卡 %s 的 pool '%s' 不在白名单" % [raw_id, pool])
		return {}

	var priority_val: Variant = raw.get("priority", 0)
	if not _is_int_value(priority_val):
		push_warning("EventCardRegistry: 事件卡 %s 的 priority 必须为整数" % raw_id)
		return {}
	var priority: int = int(priority_val)

	var weight_val: Variant = raw.get("weight", null)
	if not _is_int_value(weight_val) or int(weight_val) <= 0:
		push_warning("EventCardRegistry: 事件卡 %s 的 weight 必须为 > 0 的整数" % raw_id)
		return {}
	var weight: int = int(weight_val)

	var cooldown_val: Variant = raw.get("cooldown_days", 0)
	if not _is_int_value(cooldown_val) or int(cooldown_val) < 0:
		push_warning("EventCardRegistry: 事件卡 %s 的 cooldown_days 必须为 >= 0 的整数" % raw_id)
		return {}
	var cooldown_days: int = int(cooldown_val)

	var unique_per_run: bool = bool(raw.get("unique_per_run", false))
	var body: String = str(raw.get("body", "")).strip_edges()
	var illustration_key: String = str(raw.get("illustration_key", "")).strip_edges()
	var speaker_card_id: String = str(raw.get("speaker_card_id", "")).strip_edges()
	var dispatch_crew_ids: Array[String] = []
	var raw_dci: Variant = raw.get("dispatch_crew_ids", null)
	if raw_dci is Array:
		for dci_var: Variant in (raw_dci as Array):
			var dci_str: String = str(dci_var).strip_edges()
			if dci_str != "" and not dispatch_crew_ids.has(dci_str):
				dispatch_crew_ids.append(dci_str)
	var speaker_name: String = str(raw.get("speaker_name", "")).strip_edges()
	var speaker_portrait_key: String = str(raw.get("speaker_portrait_key", "")).strip_edges()
	var variant_guest_key: String = str(raw.get("variant_guest_key", "")).strip_edges()
	var illustration_variants: Array[String] = []
	var variants_valid: bool = true
	if raw.has("illustration_variants"):
		var raw_iv: Variant = raw.get("illustration_variants")
		if not (raw_iv is Array):
			variants_valid = false
		else:
			for item_v: Variant in (raw_iv as Array):
				if not (item_v is String) or String(item_v).strip_edges() == "":
					variants_valid = false
					break
				illustration_variants.append(String(item_v).strip_edges())
	if not variants_valid:
		push_warning("EventCardRegistry: 事件卡 %s 的 illustration_variants 必须全部为非空字符串" % raw_id)
		return {}
	var is_gallery: bool = pool == POOL_GALLERY_VISIT
	if is_gallery and raw.has("illustration_variants") and variant_guest_key == "":
		push_warning("EventCardRegistry: 访客卡 %s 声明了 illustration_variants 却缺少 variant_guest_key" % raw_id)
		return {}

	if not is_gallery and _raw_contains_gallery_condition(raw):
		push_warning("EventCardRegistry: 非访客事件卡 %s 使用了画廊专属条件，已拒绝" % raw_id)
		return {}

	if is_gallery:
		if raw.has("conditions") and not (raw.get("conditions") is Array):
			return {}
		var raw_conds: Array = raw.get("conditions", []) as Array
		var raw_opts: Variant = raw.get("options", null)
		if not (raw_opts is Array):
			return {}
		var gallery_options: Array[Dictionary] = _normalize_options(raw_id, raw_opts, true)
		if raw_conds.size() != _normalize_conditions(raw_id, raw_conds).size():
			push_warning("EventCardRegistry: 访客卡 %s 存在被剔除的条件，严格拒绝" % raw_id)
			return {}
		if gallery_options.size() != (raw_opts as Array).size() \
				or gallery_options.size() < MIN_OPTIONS_PER_CARD or gallery_options.size() > MAX_OPTIONS_PER_CARD:
			push_warning("EventCardRegistry: 访客卡 %s 存在被剔除/非法的选项，严格拒绝" % raw_id)
			return {}
		for idx: int in range(gallery_options.size()):
			var raw_opt: Dictionary = (raw_opts as Array)[idx] as Dictionary
			var raw_oc: Variant = raw_opt.get("conditions", [])
			var raw_oe: Variant = raw_opt.get("effects", null)
			if not (raw_oc is Array) or not (raw_oe is Array):
				return {}
			if (gallery_options[idx].get("conditions", []) as Array).size() != (raw_oc as Array).size():
				return {}
			if (gallery_options[idx].get("effects", []) as Array).size() != (raw_oe as Array).size():
				return {}
			if not _gallery_effects_allowed(gallery_options[idx].get("effects", []) as Array):
				push_warning("EventCardRegistry: 访客卡 %s 效果超出访客白名单，严格拒绝" % raw_id)
				return {}
		var stage_variants: Variant = _normalize_stage_variants(raw, _option_ids_of(gallery_options), illustration_variants.size())
		if not (stage_variants is Array):
			push_warning("EventCardRegistry: 访客卡 %s 的 stage_variants 结构非法，严格拒绝" % raw_id)
			return {}
		var gallery_conditions: Array[Dictionary] = _normalize_conditions(raw_id, raw_conds)
		var gallery_out: Dictionary = {
			"id": StringName(raw_id),
			"pool": pool,
			"priority": priority,
			"weight": weight,
			"unique_per_run": unique_per_run,
			"cooldown_days": cooldown_days,
			"title": title,
			"body": body,
			"illustration_key": illustration_key,
			"speaker_card_id": speaker_card_id,
		"dispatch_crew_ids": dispatch_crew_ids,
			"speaker_name": speaker_name,
			"speaker_portrait_key": speaker_portrait_key,
			"variant_guest_key": variant_guest_key,
			"illustration_variants": illustration_variants,
			"conditions": gallery_conditions,
			"options": gallery_options,
		}
		if not (stage_variants as Array).is_empty():
			gallery_out["stage_variants"] = stage_variants
		return gallery_out

	if _has_invalid_group_condition(raw.get("conditions", [])):
		push_warning("EventCardRegistry: %s invalid min_crew_onboard_from" % raw_id)
		return {}
	var conditions: Array[Dictionary] = _normalize_conditions(raw_id, raw.get("conditions", []))
	var options: Array[Dictionary] = _normalize_options(raw_id, raw.get("options", []))
	if options.size() < MIN_OPTIONS_PER_CARD or options.size() > MAX_OPTIONS_PER_CARD:
		push_warning("EventCardRegistry: 事件卡 %s 的合法选项数量必须为 %d~%d（当前 %d）" % [
			raw_id, MIN_OPTIONS_PER_CARD, MAX_OPTIONS_PER_CARD, options.size()
		])
		return {}
	var stage_variants_normal: Variant = _normalize_stage_variants(raw, _option_ids_of(options), illustration_variants.size())
	if not (stage_variants_normal is Array):
		push_warning("EventCardRegistry: 事件卡 %s 的 stage_variants 结构非法，严格拒绝" % raw_id)
		return {}

	var normal_out: Dictionary = {
		"id": StringName(raw_id),
		"pool": pool,
		"priority": priority,
		"weight": weight,
		"unique_per_run": unique_per_run,
		"cooldown_days": cooldown_days,
		"title": title,
		"body": body,
		"illustration_key": illustration_key,
		"speaker_card_id": speaker_card_id,
		"dispatch_crew_ids": dispatch_crew_ids,
		"speaker_name": speaker_name,
		"speaker_portrait_key": speaker_portrait_key,
		"variant_guest_key": variant_guest_key,
		"illustration_variants": illustration_variants,
		"conditions": conditions,
		"options": options,
	}
	if not (stage_variants_normal as Array).is_empty():
		normal_out["stage_variants"] = stage_variants_normal
	return normal_out


static func _option_ids_of(options: Array) -> Array[String]:
	var out: Array[String] = []
	for opt_var: Variant in options:
		if opt_var is Dictionary:
			out.append(str((opt_var as Dictionary).get("id", "")))
	return out


static func _normalize_stage_variants(raw: Dictionary, option_ids: Array[String], ill_count: int) -> Variant:
	if not raw.has("stage_variants"):
		return []
	var raw_sv: Variant = raw.get("stage_variants")
	if not (raw_sv is Array):
		return null
	var sv_arr: Array = raw_sv as Array
	if sv_arr.is_empty() or sv_arr.size() != ill_count:
		return null
	var expected_opts: Dictionary = {}
	for oid: String in option_ids:
		expected_opts[oid] = true
	var out: Array = []
	for item_v: Variant in sv_arr:
		if not (item_v is Dictionary):
			return null
		var d: Dictionary = item_v as Dictionary
		if d.size() != 4 or not d.has("stage_label") or not d.has("title") or not d.has("body") or not d.has("option_toasts"):
			return null
		if not (d["stage_label"] is String) or String(d["stage_label"]).strip_edges() == "":
			return null
		if not (d["title"] is String) or String(d["title"]).strip_edges() == "":
			return null
		if not (d["body"] is String) or String(d["body"]).strip_edges() == "":
			return null
		var toasts_v: Variant = d["option_toasts"]
		if not (toasts_v is Dictionary):
			return null
		var toasts: Dictionary = toasts_v as Dictionary
		if toasts.size() != expected_opts.size():
			return null
		var norm_toasts: Dictionary = {}
		for k_var: Variant in toasts.keys():
			if not (k_var is String or k_var is StringName):
				return null
			var ks: String = str(k_var)
			if not expected_opts.has(ks) or norm_toasts.has(ks):
				return null
			if not (toasts[k_var] is String) or String(toasts[k_var]).strip_edges() == "":
				return null
			norm_toasts[ks] = String(toasts[k_var]).strip_edges()
		out.append({
			"stage_label": String(d["stage_label"]).strip_edges(),
			"title": String(d["title"]).strip_edges(),
			"body": String(d["body"]).strip_edges(),
			"option_toasts": norm_toasts,
		})
	return out


static func _raw_contains_gallery_condition(raw: Dictionary) -> bool:
	var check_arrays: Array = [raw.get("conditions", [])]
	var raw_opts: Variant = raw.get("options", [])
	if raw_opts is Array:
		for opt_var: Variant in (raw_opts as Array):
			if opt_var is Dictionary:
				check_arrays.append((opt_var as Dictionary).get("conditions", []))
	for arr_var: Variant in check_arrays:
		if arr_var is Array:
			for c_var: Variant in (arr_var as Array):
				if c_var is Dictionary and GALLERY_ONLY_CONDITIONS.has(str((c_var as Dictionary).get("type", ""))):
					return true
	return false


static func _gallery_effects_allowed(effects: Array) -> bool:
	for eff_var: Variant in effects:
		if not (eff_var is Dictionary):
			return false
		var eff: Dictionary = eff_var as Dictionary
		var et: String = str(eff.get("type", ""))
		if not GALLERY_EFFECT_WHITELIST.has(et):
			return false
		var p: Dictionary = eff.get("params", {}) as Dictionary
		match et:
			EFF_ADD_SCRAP:
				if not _is_int_value(p.get("amount", null)) or int(p.get("amount", -1)) < 0 or int(p.get("amount", -1)) > GALLERY_MAX_ADD_SCRAP:
					return false
			EFF_ADD_TEMP_MODIFIER:
				var target: String = str(p.get("target", ""))
				var stat_key: String = str(p.get("stat_key", ""))
				if not GALLERY_GUARDIAN_MODIFIER_STATS.has(target):
					return false
				if not (GALLERY_GUARDIAN_MODIFIER_STATS[target] as Array).has(stat_key):
					return false
				if int(p.get("duration_days", 0)) != 1:
					return false
			EFF_RECORD_GUEST_VISIT:
				if str(p.get("guest_key", "")).strip_edges() == "" or str(p.get("display_name", "")).strip_edges() == "":
					return false
	return true


static func _normalize_options(card_id: String, raw_options: Variant, allow_zero_scrap: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not (raw_options is Array):
		push_warning("EventCardRegistry: 事件卡 %s 的 options 应为数组" % card_id)
		return result
	var seen_ids: Dictionary = {}
	for entry: Variant in raw_options as Array:
		if not (entry is Dictionary):
			push_warning("EventCardRegistry: 事件卡 %s 跳过非字典选项条目" % card_id)
			continue
		var dict: Dictionary = entry as Dictionary
		var opt_id: String = str(dict.get("id", "")).strip_edges()
		var label: String = str(dict.get("label", "")).strip_edges()
		if opt_id == "" or label == "":
			push_warning("EventCardRegistry: 事件卡 %s 跳过缺少 id 或 label 的选项" % card_id)
			continue
		if seen_ids.has(opt_id):
			push_warning("EventCardRegistry: 事件卡 %s 存在重复选项 id '%s'，已跳过" % [card_id, opt_id])
			continue
		if _has_invalid_group_condition(dict.get("conditions", [])):
			push_warning("EventCardRegistry: %s.%s invalid min_crew_onboard_from" % [card_id, opt_id])
			continue
		seen_ids[opt_id] = true
		var opt_conds: Array[Dictionary] = _normalize_conditions("%s.%s" % [card_id, opt_id], dict.get("conditions", []))
		var opt_effects: Array[Dictionary] = _normalize_effects("%s.%s" % [card_id, opt_id], dict.get("effects", []), allow_zero_scrap)
		result.append({
			"id": StringName(opt_id),
			"label": label,
			"effect_hint": str(dict.get("effect_hint", "")).strip_edges(),
			"conditions": opt_conds,
			"hide_if_locked": bool(dict.get("hide_if_locked", false)),
			"effects": opt_effects,
		})
	return result


static func _normalize_conditions(owner_tag: String, raw_conds: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if raw_conds == null:
		return result
	if not (raw_conds is Array):
		push_warning("EventCardRegistry: %s 的 conditions 应为数组，已忽略" % owner_tag)
		return result
	for entry: Variant in raw_conds as Array:
		var norm: Dictionary = _normalize_condition_entry(owner_tag, entry)
		if not norm.is_empty():
			result.append(norm)
	return result


static func _normalize_condition_entry(owner_tag: String, entry: Variant) -> Dictionary:
	if not (entry is Dictionary):
		push_warning("EventCardRegistry: %s 跳过非字典条件条目" % owner_tag)
		return {}
	var dict: Dictionary = entry as Dictionary
	var cond_type: String = str(dict.get("type", "")).strip_edges()
	if not is_allowed_condition_type(cond_type):
		push_warning("EventCardRegistry: %s 剔除未知/非法条件类型 '%s'" % [owner_tag, cond_type])
		return {}
	var raw_params: Variant = dict.get("params", {})
	if not (raw_params is Dictionary):
		push_warning("EventCardRegistry: %s 的条件 '%s' 缺少有效 params 字典" % [owner_tag, cond_type])
		return {}
	var p: Dictionary = raw_params as Dictionary
	var norm_params: Dictionary = {}

	match cond_type:
		COND_MIN_DAY, COND_MAX_DAY:
			var day_v: Variant = p.get("day", p.get("value", null))
			if not _is_int_value(day_v) or int(day_v) < 1:
				push_warning("EventCardRegistry: %s 的 %s 缺少 >= 1 整数 day" % [owner_tag, cond_type])
				return {}
			norm_params = {"day": int(day_v)}
		COND_MIN_SCRAP, COND_MIN_SPIRIT_JADE:
			var amt_v: Variant = p.get("amount", p.get("value", null))
			if not _is_int_value(amt_v) or int(amt_v) < 0:
				push_warning("EventCardRegistry: %s 的 %s 缺少 >= 0 整数 amount" % [owner_tag, cond_type])
				return {}
			norm_params = {"amount": int(amt_v)}
		COND_MIN_DECK_CELLS:
			var cells_v: Variant = p.get("cells", p.get("amount", p.get("value", null)))
			if not _is_int_value(cells_v) or int(cells_v) < 0:
				push_warning("EventCardRegistry: %s 的 min_deck_cells 缺少 >= 0 整数 cells" % owner_tag)
				return {}
			norm_params = {"cells": int(cells_v)}
		COND_FORECAST_HAS_CHIP:
			var chip_type: String = str(p.get("chip_type", p.get("chip", p.get("type", "")))).strip_edges()
			if chip_type == "":
				push_warning("EventCardRegistry: %s 的 forecast_has_chip 缺少 chip_type" % owner_tag)
				return {}
			norm_params = {"chip_type": chip_type}
			var chip_kind: String = str(p.get("chip_kind", "")).strip_edges()
			if chip_kind != "":
				norm_params["chip_kind"] = chip_kind
		COND_HAS_CREW_TRAIT:
			var trait_type: String = str(p.get("trait_type", p.get("trait", p.get("type", "")))).strip_edges()
			if trait_type == "":
				push_warning("EventCardRegistry: %s 的 has_crew_trait 缺少 trait_type" % owner_tag)
				return {}
			norm_params = {"trait_type": trait_type}
		COND_FREE_SLOT:
			if not p.is_empty():
				push_warning("EventCardRegistry: %s 的 has_free_crew_slot 不接收参数" % owner_tag)
				return {}
		COND_BLOCK_COUNT:
			var block: Variant = p.get("block_id")
			var count: Variant = p.get("count")
			if not (block is String) or String(block).strip_edges().is_empty() \
				or not _is_int_value(count) or int(count) < 1:
				push_warning("EventCardRegistry: %s 的 min_block_count 需要 block_id 与正整数 count" % owner_tag)
				return {}
			norm_params = {"block_id": String(block).strip_edges(), "count": int(count)}
		COND_CREW_ONBOARD, COND_CREW_NOT_ONBOARD:
			var member: Variant = p.get("card_id")
			if not (member is String) or String(member).strip_edges().is_empty():
				push_warning("EventCardRegistry: %s 的 %s 需要非空字符串 card_id" % [owner_tag, cond_type])
				return {}
			norm_params = {"card_id": String(member).strip_edges()}
		COND_MIN_CREW_ONBOARD_FROM:
			norm_params = normalize_group_condition_params(p)
			if norm_params.is_empty():
				push_warning("EventCardRegistry: %s invalid min_crew_onboard_from" % owner_tag)
				return {}
		COND_FLAG_IS:
			var flag_name: String = str(p.get("flag", "")).strip_edges()
			if flag_name == "":
				push_warning("EventCardRegistry: %s 的 flag_is 缺少 flag" % owner_tag)
				return {}
			norm_params = {"flag": flag_name, "value": p.get("value", true)}
		COND_FLAG_NOT_SET:
			var flag_name: String = str(p.get("flag", "")).strip_edges()
			if flag_name == "":
				push_warning("EventCardRegistry: %s 的 flag_not_set 缺少 flag" % owner_tag)
				return {}
			norm_params = {"flag": flag_name}
		COND_MIN_MOUNTED_ARTWORKS:
			var m_cnt: Variant = p.get("count", p.get("value", null))
			if not _is_int_value(m_cnt) or int(m_cnt) < 1:
				push_warning("EventCardRegistry: %s 的 min_mounted_artworks 需要 >= 1 整数 count" % owner_tag)
				return {}
			norm_params = {"count": int(m_cnt)}
		COND_MIN_THEME_COUNT:
			var t_cnt: Variant = p.get("count", p.get("value", null))
			if not _is_int_value(t_cnt) or int(t_cnt) < 1:
				push_warning("EventCardRegistry: %s 的 min_theme_count 需要 >= 1 整数 count" % owner_tag)
				return {}
			norm_params = {"count": int(t_cnt)}
			if p.has("theme_id"):
				var t_id_v: Variant = p.get("theme_id")
				if not (t_id_v is String):
					push_warning("EventCardRegistry: %s 的 theme_id 必须为字符串" % owner_tag)
					return {}
				var t_id: String = String(t_id_v).strip_edges()
				if t_id == "" or not _is_known_theme_id(t_id):
					push_warning("EventCardRegistry: %s 的 theme_id '%s' 未声明" % [owner_tag, t_id])
					return {}
				norm_params["theme_id"] = t_id
		COND_HAS_GALLERY_ENV:
			var env_id_v: Variant = p.get("rule_id")
			if not (env_id_v is String) or String(env_id_v).strip_edges() == "" \
					or not _is_known_env_rule_id(String(env_id_v).strip_edges()):
				push_warning("EventCardRegistry: %s 的 has_gallery_env rule_id 未声明" % owner_tag)
				return {}
			norm_params = {"rule_id": String(env_id_v).strip_edges()}
		COND_HAS_EXHIBITION_RESONANCE:
			var res_id_v: Variant = p.get("rule_id")
			if not (res_id_v is String) or String(res_id_v).strip_edges() == "" \
					or not _is_known_res_rule_id(String(res_id_v).strip_edges()):
				push_warning("EventCardRegistry: %s 的 has_exhibition_resonance rule_id 未声明" % owner_tag)
				return {}
			norm_params = {"rule_id": String(res_id_v).strip_edges()}
		COND_MIN_HULL_TIER, COND_MAX_HULL_TIER:
			var tier_v: Variant = p.get("tier", p.get("value", null))
			if not _is_int_value(tier_v) or int(tier_v) < 1:
				push_warning("EventCardRegistry: %s 的 %s 缺少 >= 1 整数 tier" % [owner_tag, cond_type])
				return {}
			norm_params = {"tier": int(tier_v)}
		COND_VOYAGE_MODE:
			var mode_str: String = str(p.get("mode", p.get("value", ""))).strip_edges().to_lower()
			if not ALLOWED_VOYAGE_MODES.has(mode_str):
				push_warning("EventCardRegistry: %s 的 voyage_mode '%s' 非法" % [owner_tag, mode_str])
				return {}
			norm_params = {"mode": mode_str}
		COND_HAS_WORKSHOP:
			var want_ws: Variant = p.get("value", true)
			if not (want_ws is bool):
				push_warning("EventCardRegistry: %s 的 has_workshop 的 value 必须为布尔值" % owner_tag)
				return {}
			norm_params = {"value": bool(want_ws)}
		COND_MIN_EMERGENCY_ITEM:
			var min_v: Variant = p.get("min", p.get("amount", p.get("count", p.get("value", null))))
			if not _is_int_value(min_v) or int(min_v) < 1:
				push_warning("EventCardRegistry: %s 的 min_emergency_item 缺少 >= 1 整数 min" % owner_tag)
				return {}
			var item_id_str: String = str(p.get("item_id", "")).strip_edges()
			norm_params = {"item_id": item_id_str, "min": int(min_v)}

	return {
		"type": cond_type,
		"params": norm_params,
	}


static func _normalize_effects(owner_tag: String, raw_effects: Variant, allow_zero_scrap: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if raw_effects == null:
		return result
	if not (raw_effects is Array):
		push_warning("EventCardRegistry: %s 的 effects 应为数组，已忽略" % owner_tag)
		return result
	for entry: Variant in raw_effects as Array:
		var norm: Dictionary = _normalize_effect_entry(owner_tag, entry, allow_zero_scrap)
		if not norm.is_empty():
			result.append(norm)
	return result


static func _normalize_effect_entry(owner_tag: String, entry: Variant, allow_zero_scrap: bool = false) -> Dictionary:
	if not (entry is Dictionary):
		push_warning("EventCardRegistry: %s 跳过非字典效果条目" % owner_tag)
		return {}
	var dict: Dictionary = entry as Dictionary
	var eff_type: String = str(dict.get("type", "")).strip_edges()
	if not is_allowed_effect_type(eff_type):
		push_warning("EventCardRegistry: %s 剔除未知/非法效果类型 '%s'" % [owner_tag, eff_type])
		return {}
	var raw_params: Variant = dict.get("params", {})
	if not (raw_params is Dictionary):
		push_warning("EventCardRegistry: %s 的效果 '%s' 缺少有效 params 字典" % [owner_tag, eff_type])
		return {}
	var p: Dictionary = raw_params as Dictionary
	var norm_params: Dictionary = {}

	match eff_type:
		EFF_ADD_SCRAP:
			var amt_v: Variant = p.get("amount", p.get("value", null))
			if not _is_int_value(amt_v) or (int(amt_v) == 0 and not allow_zero_scrap):
				push_warning("EventCardRegistry: %s 的 %s 缺少非零整数 amount" % [owner_tag, eff_type])
				return {}
			norm_params = {"amount": int(amt_v)}
		EFF_ADD_SPIRIT_JADE:
			var jade_v: Variant = p.get("amount", p.get("value", null))
			if not _is_int_value(jade_v) or int(jade_v) == 0:
				push_warning("EventCardRegistry: %s 的 %s 缺少非零整数 amount" % [owner_tag, eff_type])
				return {}
			norm_params = {"amount": int(jade_v)}
		EFF_MODIFY_HULL:
			var delta_v: Variant = p.get("delta", p.get("amount", p.get("value", null)))
			if not _is_int_value(delta_v) or int(delta_v) == 0:
				push_warning("EventCardRegistry: %s 的 modify_hull 缺少非零整数 delta" % owner_tag)
				return {}
			norm_params = {"delta": int(delta_v)}
		EFF_ADD_TEMP_MODIFIER:
			var target: String = str(p.get("target", "")).strip_edges().to_lower()
			var stat_key: String = str(p.get("stat_key", "")).strip_edges()
			var op_str: String = str(p.get("op", "ADD")).strip_edges().to_upper()
			var val_v: Variant = p.get("value", null)
			var days_v: Variant = p.get("duration_days", 1)
			if not ALLOWED_MODIFIER_TARGETS.has(target) or stat_key == "" \
				or not ALLOWED_MODIFIER_OPS.has(op_str) or not _is_finite_number(val_v) \
				or not _is_int_value(days_v) or int(days_v) < 1:
				push_warning("EventCardRegistry: %s 的 add_temp_modifier 参数非法，已剔除" % owner_tag)
				return {}
			norm_params = {
				"target": target,
				"stat_key": stat_key,
				"op": op_str,
				"value": float(val_v),
				"duration_days": int(days_v),
			}
		EFF_SET_FLAG:
			var flag_name: String = str(p.get("flag", "")).strip_edges()
			if flag_name == "":
				push_warning("EventCardRegistry: %s 的 set_flag 缺少 flag" % owner_tag)
				return {}
			norm_params = {"flag": flag_name, "value": p.get("value", true)}
		EFF_RECRUIT:
			var member: Variant = p.get("card_id")
			if not (member is String) or String(member).strip_edges().is_empty():
				push_warning("EventCardRegistry: %s 的 recruit_crew 需要 card_id" % owner_tag)
				return {}
			norm_params = {"card_id": String(member).strip_edges()}
		EFF_EMIT_TOAST:
			var msg: String = str(p.get("message", p.get("text", ""))).strip_edges()
			if msg == "":
				push_warning("EventCardRegistry: %s 的 emit_toast 缺少 message" % owner_tag)
				return {}
			norm_params = {"message": msg}
		EFF_RECORD_GUEST_VISIT:
			var gk_v: Variant = p.get("guest_key")
			var dn_v: Variant = p.get("display_name")
			if not (gk_v is String) or String(gk_v).strip_edges() == "" or not (dn_v is String) or String(dn_v).strip_edges() == "":
				push_warning("EventCardRegistry: %s 的 record_guest_visit 需要非空 guest_key 与 display_name" % owner_tag)
				return {}
			norm_params = {"guest_key": String(gk_v).strip_edges(), "display_name": String(dn_v).strip_edges()}
		EFF_ADD_EMERGENCY_ITEM:
			var ei_id: String = str(p.get("item_id", "")).strip_edges()
			var ei_amt: Variant = p.get("amount", p.get("value", 1))
			if ei_id == "" or not _is_int_value(ei_amt) or int(ei_amt) < 1:
				push_warning("EventCardRegistry: %s 的 add_emergency_item 需要非空 item_id 与正整数 amount" % owner_tag)
				return {}
			norm_params = {"item_id": ei_id, "amount": int(ei_amt)}

	return {
		"type": eff_type,
		"params": norm_params,
	}


static func _ensure_theme_ids_cache() -> void:
	if _theme_ids_cache_loaded:
		return
	_theme_ids_cache_loaded = true
	_theme_ids_cache.clear()
	var rules: RefCounted = CurationRulesScript.new()
	if bool(rules.call("load_from_file", CurationRulesScript.DEFAULT_PATH, null)):
		for tid: String in (rules.call("get_theme_ids") as Array):
			_theme_ids_cache[tid] = true


static func _is_known_theme_id(theme_id: String) -> bool:
	_ensure_theme_ids_cache()
	return _theme_ids_cache.has(theme_id)


static func _ensure_env_rule_ids_cache() -> void:
	if _env_rule_ids_cache_loaded:
		return
	_env_rule_ids_cache_loaded = true
	_env_rule_ids_cache.clear()
	var rules: RefCounted = SpatialRulesScript.new()
	if bool(rules.call("load_from_file", SpatialRulesScript.DEFAULT_PATH, null)):
		for r: Dictionary in (rules.call("get_environment_rules") as Array):
			_env_rule_ids_cache[str(r.get("id", ""))] = true


static func _is_known_env_rule_id(rule_id: String) -> bool:
	_ensure_env_rule_ids_cache()
	return _env_rule_ids_cache.has(rule_id)


static func _ensure_res_rule_ids_cache() -> void:
	if _res_rule_ids_cache_loaded:
		return
	_res_rule_ids_cache_loaded = true
	_res_rule_ids_cache.clear()
	var rules: RefCounted = SpatialRulesScript.new()
	if bool(rules.call("load_from_file", SpatialRulesScript.DEFAULT_PATH, null)):
		for r: Dictionary in (rules.call("get_resonance_rules") as Array):
			_res_rule_ids_cache[str(r.get("id", ""))] = true


static func _is_known_res_rule_id(rule_id: String) -> bool:
	_ensure_res_rule_ids_cache()
	return _res_rule_ids_cache.has(rule_id)


static func _is_finite_number(v: Variant) -> bool:
	if not (v is int or v is float):
		return false
	var f: float = float(v)
	return not is_nan(f) and not is_inf(f)


## Validate once for both registry input and direct condition evaluation.
static func normalize_group_condition_params(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var raw_ids: Variant = raw.get("card_ids")
	var min_value: Variant = raw.get("min")
	if not (raw_ids is Array) or raw_ids.is_empty() or not _is_int_value(min_value):
		return {}
	var ids: Array[String] = []
	for item: Variant in raw_ids:
		if not (item is String):
			return {}
		var id: String = item.strip_edges()
		if id.is_empty() or ids.has(id):
			return {}
		ids.append(id)
	if int(min_value) < 1 or int(min_value) > ids.size():
		return {}
	return {"card_ids": ids, "min": int(min_value)}


## Invalid group gates must fail closed rather than becoming unconditional cards.
static func _has_invalid_group_condition(raw: Variant) -> bool:
	if not (raw is Array):
		return false
	for cond: Variant in raw:
		if cond is Dictionary and str(cond.get("type", "")).strip_edges() == COND_MIN_CREW_ONBOARD_FROM:
			if normalize_group_condition_params(cond.get("params")).is_empty():
				return true
	return false


static func _is_int_value(v: Variant) -> bool:
	if v is int:
		return true
	if v is float:
		var f: float = float(v)
		return not is_nan(f) and not is_inf(f) and f == floorf(f)
	return false


## 只读查询：按 id 获取事件卡副本；不存在返回空字典。
func get_card(id: StringName) -> Dictionary:
	if not _cards.has(id):
		return {}
	return (_cards[id] as Dictionary).duplicate(true)


## 只读查询：是否存在指定 id 的事件卡。
func has_card(id: StringName) -> bool:
	return _cards.has(id)


## 只读查询：已注册事件卡总数。
func get_card_count() -> int:
	return _order.size()


## 只读查询：按确定性顺序返回全部事件卡副本。
func get_all_cards() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for card_id: StringName in _order:
		result.append((_cards[card_id] as Dictionary).duplicate(true))
	return result


func get_all_referenced_illustration_keys() -> Array[String]:
	var key_set: Dictionary = {}
	for card_id: StringName in _order:
		var card: Dictionary = _cards[card_id] as Dictionary
		var main_key: String = str(card.get("illustration_key", "")).strip_edges()
		if main_key != "":
			key_set[main_key] = true
		var vars_v: Variant = card.get("illustration_variants", [])
		if vars_v is Array:
			for v_item: Variant in (vars_v as Array):
				var vk: String = str(v_item).strip_edges()
				if vk != "":
					key_set[vk] = true
	var out: Array[String] = []
	for key_var: Variant in key_set.keys():
		out.append(str(key_var))
	out.sort()
	return out


## 只读查询：按确定性顺序返回指定池中的全部事件卡副本。
func get_cards_by_pool(pool: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for card_id: StringName in _order:
		var card: Dictionary = _cards[card_id] as Dictionary
		if str(card.get("pool", "")) == pool:
			result.append(card.duplicate(true))
	return result
