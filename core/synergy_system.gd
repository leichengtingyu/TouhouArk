class_name SynergySystem
extends RefCounted
## 只保存卡表和派生状态。名单、阶段和分舱拓扑变化后按来源重建。

const PATH := "res://data/synergies"
var cards: Array[Dictionary] = []
var labels: Dictionary = {}
var badges: Array[Dictionary] = []
var _sources: Array[StringName] = []
var _stack: ModifierStack


func load_cards(path := PATH) -> bool:
	clear_effects()
	cards.clear()
	labels.clear()
	badges.clear()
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
			if card.get("scope", "ship") != "ship" and effect.stat_key != "inflow":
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
	for source in _sources:
		_stack.remove_source(source)
	_sources.clear()


func rebuild(registry: CrewCardRegistry, ids: Array, flood: FloodSystem, physics: ShipPhysics, night: bool) -> void:
	clear_effects()
	_stack = flood.get_stat_modifier_stack() if flood != null else null
	var aboard := {}
	for id in ids:
		if registry.has_card(id):
			aboard[String(id)] = registry.get_card(id)
	var previews: Array[Dictionary] = []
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
			"top": top_count, "tier_index": tier_index, "tier_count": tier_count, "tier_counts": tier_counts}
		if active:
			badges.append(badge)
			if effective:
				_apply(card, current, physics)
		else:
			previews.append(badge)
	badges.append_array(previews)
	if flood != null:
		flood.mark_power_distribution_dirty()
		flood.flush_power_distribution_if_dirty()


func _apply(card: Dictionary, tier: Dictionary, physics: ShipPhysics) -> void:
	var source := StringName("synergy:" + str(card.id))
	_sources.append(source)
	var scope: String = card.get("scope", "ship")
	for effect: Dictionary in tier.modifiers:
		var op: int = ModifierStack.Op[effect.op]
		var priority: int = int(effect.get("priority", 0))
		if scope == "ship":
			_stack.set_modifier(source, effect.stat_key, op, effect.value, -1.0, priority)
		elif physics != null:
			var rooms := physics.bottom if scope == "bottom" else physics.outer_edge_compartments
			for room in rooms:
				_stack.set_modifier(source, FloodSystem.leak_inflow_rate_stat_key(room), op, effect.value, -1.0, priority)
				_stack.set_modifier(source, ShipPhysics.wave_key(room), op, effect.value, -1.0, priority)
