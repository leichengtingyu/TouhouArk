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

const POOL_DAY_START: String = "day_start"
const POOL_SALVAGE: String = "salvage"
const POOL_MILESTONE: String = "milestone"

const ALLOWED_POOLS: Array[String] = [
	POOL_DAY_START,
	POOL_SALVAGE,
	POOL_MILESTONE,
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
const COND_FLAG_IS: String = "flag_is"
const COND_FLAG_NOT_SET: String = "flag_not_set"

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
	COND_FLAG_IS,
	COND_FLAG_NOT_SET,
]

const EFF_ADD_SCRAP: String = "add_scrap"
const EFF_ADD_SPIRIT_JADE: String = "add_spirit_jade"
const EFF_MODIFY_HULL: String = "modify_hull"
const EFF_ADD_TEMP_MODIFIER: String = "add_temp_modifier"
const EFF_SET_FLAG: String = "set_flag"
const EFF_RECRUIT: String = "recruit_crew"
const EFF_EMIT_TOAST: String = "emit_toast"

const ALLOWED_EFFECT_TYPES: Array[String] = [
	EFF_ADD_SCRAP,
	EFF_ADD_SPIRIT_JADE,
	EFF_MODIFY_HULL,
	EFF_ADD_TEMP_MODIFIER,
	EFF_SET_FLAG,
	EFF_RECRUIT,
	EFF_EMIT_TOAST,
]

const ALLOWED_MODIFIER_TARGETS: Array[String] = ["flood", "hazard", "captain"]
const ALLOWED_MODIFIER_OPS: Array[String] = ["ADD", "MULT", "OVERRIDE"]

const MIN_OPTIONS_PER_CARD: int = 2
const MAX_OPTIONS_PER_CARD: int = 4

var _cards: Dictionary = {}
var _order: Array[StringName] = []
var _loaded_files: Array[String] = []
var _last_load_errors: Array[String] = []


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

	var conditions: Array[Dictionary] = _normalize_conditions(raw_id, raw.get("conditions", []))
	var options: Array[Dictionary] = _normalize_options(raw_id, raw.get("options", []))
	if options.size() < MIN_OPTIONS_PER_CARD or options.size() > MAX_OPTIONS_PER_CARD:
		push_warning("EventCardRegistry: 事件卡 %s 的合法选项数量必须为 %d~%d（当前 %d）" % [
			raw_id, MIN_OPTIONS_PER_CARD, MAX_OPTIONS_PER_CARD, options.size()
		])
		return {}

	return {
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
		"conditions": conditions,
		"options": options,
	}


static func _normalize_options(card_id: String, raw_options: Variant) -> Array[Dictionary]:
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
		seen_ids[opt_id] = true
		var opt_conds: Array[Dictionary] = _normalize_conditions("%s.%s" % [card_id, opt_id], dict.get("conditions", []))
		var opt_effects: Array[Dictionary] = _normalize_effects("%s.%s" % [card_id, opt_id], dict.get("effects", []))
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

	return {
		"type": cond_type,
		"params": norm_params,
	}


static func _normalize_effects(owner_tag: String, raw_effects: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if raw_effects == null:
		return result
	if not (raw_effects is Array):
		push_warning("EventCardRegistry: %s 的 effects 应为数组，已忽略" % owner_tag)
		return result
	for entry: Variant in raw_effects as Array:
		var norm: Dictionary = _normalize_effect_entry(owner_tag, entry)
		if not norm.is_empty():
			result.append(norm)
	return result


static func _normalize_effect_entry(owner_tag: String, entry: Variant) -> Dictionary:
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
		EFF_ADD_SCRAP, EFF_ADD_SPIRIT_JADE:
			var amt_v: Variant = p.get("amount", p.get("value", null))
			if not _is_int_value(amt_v) or int(amt_v) == 0:
				push_warning("EventCardRegistry: %s 的 %s 缺少非零整数 amount" % [owner_tag, eff_type])
				return {}
			norm_params = {"amount": int(amt_v)}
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

	return {
		"type": eff_type,
		"params": norm_params,
	}


static func _is_finite_number(v: Variant) -> bool:
	if not (v is int or v is float):
		return false
	var f: float = float(v)
	return not is_nan(f) and not is_inf(f)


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


## 只读查询：按确定性顺序返回指定池中的全部事件卡副本。
func get_cards_by_pool(pool: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for card_id: StringName in _order:
		var card: Dictionary = _cards[card_id] as Dictionary
		if str(card.get("pool", "")) == pool:
			result.append(card.duplicate(true))
	return result
