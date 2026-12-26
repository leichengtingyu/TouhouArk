class_name SynergySystem
extends RefCounted
## 只保存卡表和派生状态。名单、阶段和分舱拓扑变化后按来源重建。

const PATH := "res://data/synergies"
const CAPS_PATH := "res://data/synergy_caps.json"
const CAP_EPSILON := 0.00001
var cards: Array[Dictionary] = []
var labels: Dictionary = {}
var badges: Array[Dictionary] = []
var _sources: Array[StringName] = []
var _stack: ModifierStack
var _caps: Dictionary = {}
var _caps_loaded: bool = false
var _capped_stats: Dictionary = {}


func load_caps(path := CAPS_PATH) -> void:
	_caps.clear()
	_caps_loaded = true
	if not FileAccess.file_exists(path):
		return
	var data: Dictionary = ConfigLoader.load_dict(path)
	var raw_caps: Variant = data.get("caps", {})
	if not (raw_caps is Dictionary):
		return
	for stat_key_var: Variant in (raw_caps as Dictionary).keys():
		var stat_key: String = str(stat_key_var).strip_edges()
		var rule_var: Variant = (raw_caps as Dictionary)[stat_key_var]
		if stat_key.is_empty() or not (rule_var is Dictionary):
			continue
		var rule: Dictionary = rule_var as Dictionary
		var op_str: String = str(rule.get("op", "ADD")).strip_edges().to_upper()
		var limit_v: Variant = rule.get("limit", null)
		if op_str in ModifierStack.Op and (limit_v is int or limit_v is float) and is_finite(float(limit_v)):
			_caps[stat_key] = {
				"op": op_str,
				"limit": float(limit_v),
				"per_scope": bool(rule.get("per_scope", false)),
			}


func get_capped_stats() -> Dictionary:
	return _capped_stats.duplicate(true)


func is_stat_capped(stat_key: String, scope: String = "") -> bool:
	return not get_stat_cap_info(stat_key, scope).is_empty()


func get_stat_cap_info(stat_key: String, scope: String = "") -> Dictionary:
	var key_clean: String = stat_key.strip_edges()
	if key_clean.is_empty():
		return {}
	if scope != "":
		var full_key: String = "%s:%s" % [scope, key_clean]
		return (_capped_stats.get(full_key, {}) as Dictionary).duplicate(true)
	for entry_var: Variant in _capped_stats.values():
		if entry_var is Dictionary and str((entry_var as Dictionary).get("stat_key", "")) == key_clean:
			return (entry_var as Dictionary).duplicate(true)
	return {}


func load_cards(path := PATH) -> bool:
	clear_effects()
	cards.clear()
	labels.clear()
	badges.clear()
	load_caps()
	var result := CardLoader.load_card_entries(path)
	for card: Dictionary in result.cards:
		if not _valid(card):
			push_warning("Invalid synergy: %s" % card.get("id", ""))
			continue
		cards.append(card)
		if card.match_type == "tag":
			labels[card.tag] = card.name
	return not cards.is_empty() and result.errors.is_empty()


func _valid(card: Dictionary) -> bool:
	if not card.has_all(["id", "name", "match_type", "tiers"]) or not card.tiers is Array or card.tiers.is_empty():
		return false
	if not card.id is String or card.id.strip_edges().is_empty() or not card.name is String or card.name.is_empty():
		return false
	if card.match_type == "tag":
		if not card.get("tag") is String or card.tag.is_empty():
			return false
	elif card.match_type == "crew_pair":
		if not card.get("required_crew_ids") is Array or card.required_crew_ids.size() < 2:
			return false
		var seen := {}
		for id in card.required_crew_ids:
			if not id is String or id.is_empty() or seen.has(id):
				return false
			seen[id] = true
	else:
		return false
	if card.get("scope", "ship") not in ["ship", "outer", "bottom"] or not card.get("night_only", false) is bool:
		return false
	var previous := 0
	for tier in card.tiers:
		if not tier is Dictionary or not tier.get("modifiers") is Array or tier.modifiers.is_empty():
			return false
		if not tier.get("summary") is String or typeof(tier.get("count")) not in [TYPE_INT, TYPE_FLOAT]:
			return false
		if int(tier.count) != tier.count or tier.count <= previous:
			return false
		previous = int(tier.count)
		if card.match_type == "crew_pair" and previous != card.required_crew_ids.size():
			return false
		var seen_stats := {}
		for effect in tier.modifiers:
			if not effect is Dictionary or not effect.get("stat_key") is String or effect.stat_key.is_empty():
				return false
			if seen_stats.has(effect.stat_key):
				push_warning("Invalid synergy: %s 档位 %d 重复 stat_key %s" % [str(card.get("id", "")), int(tier.count), effect.stat_key])
				return false
			seen_stats[effect.stat_key] = true
			if effect.get("op") not in ModifierStack.Op or typeof(effect.get("value")) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(effect.value):
				return false
			if effect.has("priority"):
				var pv: Variant = effect.get("priority")
				if typeof(pv) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(pv)) or float(pv) != floorf(float(pv)):
					return false
	return true


func tag_text(card: Dictionary) -> String:
	var names := PackedStringArray()
	for tag in card.get("tags", []):
		if labels.has(tag):
			names.append(labels[tag])
	return " · ".join(names)


## 单一数据源：推导某张船员卡所属的全部羁绊中文名（含 tag 与 crew_pair）。
func synergy_names_for_card(card: Dictionary) -> PackedStringArray:
	var names := PackedStringArray()
	if card.is_empty():
		return names
	var crew_id: String = str(card.get("id", ""))
	var tags: Array = card.get("tags", []) if card.get("tags", []) is Array else []
	for syn_card: Dictionary in cards:
		var match_type: String = str(syn_card.get("match_type", ""))
		var matched: bool = false
		if match_type == "crew_pair":
			var req: Array = syn_card.get("required_crew_ids", [])
			matched = not crew_id.is_empty() and req.has(crew_id)
		elif match_type == "tag":
			var tag: String = str(syn_card.get("tag", ""))
			matched = not tag.is_empty() and tags.has(tag)
		if matched:
			var syn_name: String = str(syn_card.get("name", ""))
			if not syn_name.is_empty() and not names.has(syn_name):
				names.append(syn_name)
	return names


func all_synergy_text(card: Dictionary) -> String:
	return " · ".join(synergy_names_for_card(card))


func clear_effects() -> void:
	if _stack != null:
		for source in _sources:
			_stack.remove_source(source)
	_sources.clear()
	_capped_stats.clear()


func rebuild(registry: CrewCardRegistry, ids: Array, flood: FloodSystem, physics: ShipPhysics, night: bool) -> void:
	clear_effects()
	if not _caps_loaded:
		load_caps()
	_stack = flood.get_stat_modifier_stack() if flood != null else null
	var aboard := {}
	for id in ids:
		if registry.has_card(id):
			aboard[String(id)] = registry.get_card(id)
	var previews: Array[Dictionary] = []
	var accum: Dictionary = {}
	badges.clear()
	for card in cards:
		var pair: bool = card.match_type == "crew_pair"
		if pair and not card.required_crew_ids.all(func(id: String) -> bool: return registry.has_card(id)):
			continue
		var members := PackedStringArray()
		for id: String in aboard:
			if (card.required_crew_ids.has(id) if pair else aboard[id].tags.has(card.tag)):
				members.append(aboard[id].name)
		var current := {}
		var upcoming := {}
		for tier: Dictionary in card.tiers:
			if tier.count > members.size():
				upcoming = tier
				break
			current = tier
		var active := not current.is_empty()
		if not active and upcoming.count > members.size() + 1:
			continue
		# active：人数达标；effective：人数达标且当前阶段实际写入修饰器（night_only 白昼休眠为 false）。
		var effective: bool = active and _stack != null and (night or not bool(card.get("night_only", false)))
		var top_count: int = int(card.tiers.back().count) if not card.tiers.is_empty() else 0
		var tier_index: int = card.tiers.find(current) if active else -1
		var tier_count: int = card.tiers.size()
		var tier_counts: Array[int] = []
		for t: Dictionary in card.tiers:
			tier_counts.append(int(t.get("count", 0)))
		var badge := {"id": card.id, "name": card.name, "members": members,
			"current": current, "next": upcoming, "active": active, "effective": effective,
			"scope": str(card.get("scope", "ship")),
			"top": top_count, "tier_index": tier_index, "tier_count": tier_count, "tier_counts": tier_counts,
			"capped_stats": []}
		if active:
			badges.append(badge)
			if effective:
				_apply(card, current, physics, accum)
		else:
			previews.append(badge)
	_apply_synergy_caps(accum, physics)
	for b_dict: Dictionary in badges:
		if not bool(b_dict.get("active", false)) or not bool(b_dict.get("effective", false)):
			continue
		var b_scope: String = str(b_dict.get("scope", "ship"))
		var b_cur: Dictionary = b_dict.get("current", {}) as Dictionary
		var hit_caps: Array[Dictionary] = []
		var seen_cap_keys: Dictionary = {}
		for eff_v: Variant in (b_cur.get("modifiers", []) as Array):
			if not (eff_v is Dictionary):
				continue
			var sk: String = str((eff_v as Dictionary).get("stat_key", ""))
			var cap_scope: String = b_scope if sk == "inflow" else "ship"
			var cap_key: String = "%s:%s" % [cap_scope, sk]
			if _capped_stats.has(cap_key) and not seen_cap_keys.has(cap_key):
				seen_cap_keys[cap_key] = true
				hit_caps.append((_capped_stats[cap_key] as Dictionary).duplicate(true))
		b_dict["capped_stats"] = hit_caps
	badges.append_array(previews)
	if flood != null:
		flood.mark_power_distribution_dirty()
		flood.flush_power_distribution_if_dirty()


func _apply(card: Dictionary, tier: Dictionary, physics: ShipPhysics, accum: Dictionary = {}) -> void:
	var source := StringName("synergy:" + str(card.id))
	_sources.append(source)
	var scope: String = str(card.get("scope", "ship"))
	for effect: Dictionary in tier.modifiers:
		var stat_key_str: String = str(effect.stat_key)
		var eff_scope: String = scope if stat_key_str == "inflow" else "ship"
		var op_str: String = str(effect.op)
		var op: int = ModifierStack.Op[op_str]
		var priority: int = int(effect.get("priority", 0))
		var val: float = float(effect.value)
		var acc_key: String = "%s|%s|%s" % [eff_scope, stat_key_str, op_str]
		if not accum.has(acc_key):
			accum[acc_key] = {"scope": eff_scope, "stat_key": stat_key_str, "op": op_str, "raw_sum": 0.0}
		(accum[acc_key] as Dictionary)["raw_sum"] = float((accum[acc_key] as Dictionary)["raw_sum"]) + val
		if eff_scope == "ship":
			_stack.set_modifier(source, stat_key_str, op, val, -1.0, priority)
		elif physics != null:
			var rooms := physics.bottom if eff_scope == "bottom" else physics.outer_edge_compartments
			for room in rooms:
				_stack.set_modifier(source, FloodSystem.leak_inflow_rate_stat_key(room), op, val, -1.0, priority)
				_stack.set_modifier(source, ShipPhysics.wave_key(room), op, val, -1.0, priority)


func _apply_synergy_caps(accum: Dictionary, physics: ShipPhysics) -> void:
	if _stack == null or _caps.is_empty():
		return
	for acc_v: Variant in accum.values():
		if not (acc_v is Dictionary):
			continue
		var entry: Dictionary = acc_v as Dictionary
		var stat_key: String = str(entry.get("stat_key", ""))
		var op_str: String = str(entry.get("op", ""))
		var scope: String = str(entry.get("scope", "ship"))
		if not _caps.has(stat_key):
			continue
		var cap_rule: Dictionary = _caps[stat_key] as Dictionary
		if str(cap_rule.get("op", "")) != op_str:
			continue
		var limit: float = float(cap_rule.get("limit", 0.0))
		var raw_sum: float = float(entry.get("raw_sum", 0.0))
		var exceeded: bool = (limit > 0.0 and raw_sum > limit + CAP_EPSILON) or (limit < 0.0 and raw_sum < limit - CAP_EPSILON)
		if not exceeded:
			continue
		var compensation: float = limit - raw_sum
		var cap_source := StringName("synergy:__cap__:%s:%s" % [scope, stat_key])
		_sources.append(cap_source)
		var op_enum: int = ModifierStack.Op[op_str]
		if scope == "ship":
			_stack.set_modifier(cap_source, stat_key, op_enum, compensation, -1.0, 0)
		elif physics != null:
			var rooms := physics.bottom if scope == "bottom" else physics.outer_edge_compartments
			for room in rooms:
				_stack.set_modifier(cap_source, FloodSystem.leak_inflow_rate_stat_key(room), op_enum, compensation, -1.0, 0)
				_stack.set_modifier(cap_source, ShipPhysics.wave_key(room), op_enum, compensation, -1.0, 0)
		_capped_stats["%s:%s" % [scope, stat_key]] = {
			"scope": scope,
			"stat_key": stat_key,
			"op": op_str,
			"raw_sum": raw_sum,
			"cap": limit,
		}
