class_name CrewCardRegistry
extends RefCounted
## 角色数据卡读卡器（主板组件，零具体角色硬编码）。
##
## 职责边界：
## - 从 res://data/crew（经 CardLoader 一角一卡加载）或单文件加载并校验标准角色卡 Schema；
## - 自机与同伴共享同一套数据结构，为未来多自机选角与 Step 3c 行为芯片预留契约；
## - 提供只读查询与测试隔离注入接口（register_card_override / load_from_array），
##   保证无需改动底层代码即可动态扩展虚拟角色卡。

const DEFAULT_DATA_PATH: String = "res://data/crew"

## 缺省属性回退表：卡片未填写某项属性时自动补齐。
const CREW_DEFAULT_STATS: Dictionary = {
	"move_speed_mult": 1.0,
	"repair_rate_mult": 0.65,
	"bail_rate_mult": 0.65,
	"breaker_reset_sec": 2.4,
}

## 缺省配色回退表（程序化外观与 F3 白盒通用）。
const DEFAULT_PALETTE: Dictionary = {
	"primary": "#64A8D8",
	"accent": "#E8F4FA",
}

const ROLE_CAPTAIN_ELIGIBLE: String = "captain_eligible"
const ROLE_COMPANION: String = "companion"
const RECRUIT_TYPE_STARTER: String = "starter"
const RECRUIT_TYPE_DECK_MILESTONE: String = "deck_milestone"

var _cards: Dictionary = {}
var _order: Array[StringName] = []
var _loaded_files: Array[String] = []
var _last_load_errors: Array[String] = []


## 从指定目录（一角一卡）或单 JSON 文件加载角色卡集合。返回是否至少成功加载 1 张合法卡片。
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


func _append_cards_from_array(cards: Array) -> int:
	var loaded: int = 0
	for item: Variant in cards:
		if not (item is Dictionary):
			push_warning("CrewCardRegistry: 跳过非字典角色卡条目")
			continue
		if register_card_override(item as Dictionary):
			loaded += 1
	return loaded


func get_loaded_files() -> Array[String]:
	return _loaded_files.duplicate()


func get_last_load_errors() -> Array[String]:
	return _last_load_errors.duplicate()


## 清空当前读卡器并从内存数组加载（单测隔离用）。
func load_from_array(cards: Array) -> bool:
	clear()
	var loaded: int = 0
	for item: Variant in cards:
		if not (item is Dictionary):
			push_warning("CrewCardRegistry: 跳过非字典角色卡条目")
			continue
		if register_card_override(item as Dictionary):
			loaded += 1
	return loaded > 0


## 清空所有已注册卡片。
func clear() -> void:
	_cards.clear()
	_order.clear()
	_loaded_files.clear()
	_last_load_errors.clear()


## 注册或覆写单张角色卡（支持单测零副作用动态注入虚拟测试卡）。
func register_card_override(card_dict: Dictionary) -> bool:
	var normalized: Dictionary = validate_and_normalize_card(card_dict)
	if normalized.is_empty():
		return false
	var card_id: StringName = normalized["id"] as StringName
	if not _cards.has(card_id):
		_order.append(card_id)
	_cards[card_id] = normalized
	return true


## 校验并规范化单张角色卡字典；非法返回空字典。
static func validate_and_normalize_card(raw: Dictionary) -> Dictionary:
	var raw_id: String = str(raw.get("id", "")).strip_edges()
	var display_name: String = str(raw.get("name", "")).strip_edges()
	if raw_id == "" or display_name == "":
		push_warning("CrewCardRegistry: 角色卡缺少必需字段 id 或 name")
		return {}

	var short_tag: String = str(raw.get("short_tag", "")).strip_edges()
	if short_tag == "":
		short_tag = display_name.substr(0, 1)

	var role_tags: Array[String] = []
	var raw_roles: Variant = raw.get("role_tags", [])
	if raw_roles is Array:
		for tag_var: Variant in raw_roles as Array:
			var tag: String = str(tag_var).strip_edges()
			if tag != "" and not role_tags.has(tag):
				role_tags.append(tag)

	var tags: Array[String] = []
	if raw.get("tags") is Array:
		for item: Variant in raw.tags:
			if item is String and not item.strip_edges().is_empty() and not tags.has(item.strip_edges()):
				tags.append(item.strip_edges())

	var playable: Variant = raw.get("playable_captain", true)
	if not playable is bool:
		push_warning("CrewCardRegistry: playable_captain must be boolean for %s" % raw_id)
		return {}
	var bonus: Dictionary = {}
	var raw_bonus: Variant = raw.get("captain_start_bonus", {})
	if raw_bonus is Dictionary:
		for resource: String in ["scrap", "spirit_jade"]:
			var amount: Variant = raw_bonus.get(resource)
			if (amount is int or amount is float) and amount > 0 and amount == floor(amount) and float(amount) < float(9223372036854775807):
				bonus[resource] = int(amount)

	var palette: Dictionary = _normalize_palette(raw.get("palette", {}))
	var art_key: String = str(raw.get("art_key", "")).strip_edges()
	# 数据层默认朝向约定：原始帧图默认朝右；显式声明 "left" 的角色由翻转逻辑取反。
	var sprite_default_facing: String = str(raw.get("sprite_default_facing", "right")).strip_edges().to_lower()
	if not ["left", "right"].has(sprite_default_facing):
		sprite_default_facing = "right"
	var invert_flip_h: bool = bool(raw.get("invert_flip_h", false))
	var visual_scale: float = 1.0
	if raw.has("visual_scale"):
		var raw_scale: Variant = raw.get("visual_scale")
		var scale_type: int = typeof(raw_scale)
		if scale_type != TYPE_FLOAT and scale_type != TYPE_INT:
			push_warning("CrewCardRegistry: 角色卡 %s 的 visual_scale 必须为数值" % raw_id)
			return {}
		visual_scale = float(raw_scale)
		if is_nan(visual_scale) or is_inf(visual_scale) or visual_scale <= 0.0:
			push_warning("CrewCardRegistry: 角色卡 %s 的 visual_scale 必须 > 0.0" % raw_id)
			return {}
	var stats: Dictionary = _normalize_stats(raw.get("stats", {}))
	var recruit_rule: Dictionary = _normalize_recruit_rule(raw.get("recruit_rule", null))
	var traits: Array = _normalize_traits(raw.get("traits", []))

	return {
		"id": StringName(raw_id),
		"name": display_name,
		"short_tag": short_tag,
		"title": str(raw.get("title", "")).strip_edges(),
		"role_tags": role_tags,
		"tags": tags,
		"playable_captain": playable,
		"captain_start_bonus": bonus,
		"role_summary": str(raw.get("role_summary", "")).strip_edges(),
		"palette": palette,
		"art_key": art_key,
		"sprite_default_facing": sprite_default_facing,
		"invert_flip_h": invert_flip_h,
		"visual_scale": visual_scale,
		"stats": stats,
		"recruit_rule": recruit_rule,
		"traits": traits,
	}


static func _normalize_palette(raw: Variant) -> Dictionary:
	var primary: String = str(DEFAULT_PALETTE["primary"])
	var accent: String = str(DEFAULT_PALETTE["accent"])
	if raw is Dictionary:
		var dict: Dictionary = raw as Dictionary
		var p_str: String = str(dict.get("primary", "")).strip_edges()
		if p_str != "" and Color.html_is_valid(p_str):
			primary = p_str
		var a_str: String = str(dict.get("accent", "")).strip_edges()
		if a_str != "" and Color.html_is_valid(a_str):
			accent = a_str
	return {
		"primary": primary,
		"accent": accent,
	}


static func _normalize_stats(raw: Variant) -> Dictionary:
	var result: Dictionary = CREW_DEFAULT_STATS.duplicate()
	if not (raw is Dictionary):
		return result
	var dict: Dictionary = raw as Dictionary
	for key: String in CREW_DEFAULT_STATS.keys():
		if dict.has(key):
			var val: float = float(dict[key])
			if val > 0.0:
				result[key] = val
	return result


static func _normalize_recruit_rule(raw: Variant) -> Dictionary:
	if raw == null or not (raw is Dictionary):
		return {"type": RECRUIT_TYPE_STARTER}
	var dict: Dictionary = raw as Dictionary
	var rule_type: String = str(dict.get("type", RECRUIT_TYPE_STARTER)).strip_edges()
	if rule_type == "" or rule_type == RECRUIT_TYPE_STARTER:
		return {"type": RECRUIT_TYPE_STARTER}
	var normalized: Dictionary = dict.duplicate(true)
	normalized["type"] = rule_type
	if rule_type == RECRUIT_TYPE_DECK_MILESTONE:
		normalized["min_net_expanded_cols"] = maxi(int(dict.get("min_net_expanded_cols", 0)), 0)
		normalized["require_upper_deck"] = bool(dict.get("require_upper_deck", false))
	normalized["unlock_deck_cells"] = maxi(int(dict.get("unlock_deck_cells", 0)), 0)
	normalized["unlock_required_block"] = str(dict.get("unlock_required_block", "")).strip_edges()
	normalized["unlock_requires_any_milestone"] = bool(dict.get("unlock_requires_any_milestone", false))
	return normalized


static func _normalize_traits(raw: Variant) -> Array:
	var result: Array = []
	if not (raw is Array):
		push_warning("CrewCardRegistry: traits 字段应为数组，已忽略非法值")
		return result
	for entry: Variant in raw as Array:
		var normalized: Dictionary = CrewTraits.normalize_trait_entry(entry)
		if normalized.is_empty():
			push_warning("CrewCardRegistry: 跳过非法词条芯片配置条目")
			continue
		result.append(normalized)
	return result


## 只读查询：按 id 获取角色卡副本；不存在返回空字典。
func get_card(id: StringName) -> Dictionary:
	if not _cards.has(id):
		return {}
	return (_cards[id] as Dictionary).duplicate(true)


## 只读查询：是否存在指定 id 的角色卡。
func has_card(id: StringName) -> bool:
	return _cards.has(id)


## 只读查询：已注册卡片总数。
func get_card_count() -> int:
	return _order.size()


## 只读查询：返回默认自机角色卡（绝不硬编码任何具体角色 ID）。
func get_default_captain_card(configured_id: Variant = null) -> Dictionary:
	if configured_id == null:
		configured_id = ConfigLoader.load_dict("res://data/voyage_config.json").get("default_captain_id", "")
	var configured := get_card(StringName(str(configured_id)))
	if configured.get("playable_captain", false):
		return configured
	for card_id: StringName in _order:
		if _cards[card_id].playable_captain:
			return get_card(card_id)
	return {}


func get_playable_captain_cards() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for card_id: StringName in _order:
		if _cards[card_id].playable_captain:
			result.append(get_card(card_id))
	return result


## 只读查询：按确定性顺序返回所有可招募同伴卡（具备 companion 标签且非 starter 规则）。
func get_recruitable_companion_cards() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for card_id: StringName in _order:
		var card: Dictionary = _cards[card_id] as Dictionary
		var roles: Array = card.get("role_tags", []) as Array
		if not roles.has(ROLE_COMPANION):
			continue
		var rule: Dictionary = card.get("recruit_rule", {}) as Dictionary
		var rule_type: String = str(rule.get("type", RECRUIT_TYPE_STARTER))
		if rule_type == RECRUIT_TYPE_STARTER:
			continue
		result.append(card.duplicate(true))
	return result


## 只读查询：按确定性顺序返回全部角色卡副本。
func get_all_cards() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for card_id: StringName in _order:
		result.append((_cards[card_id] as Dictionary).duplicate(true))
	return result
