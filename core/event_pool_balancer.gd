class_name EventPoolBalancer
extends RefCounted
## 事件池均衡与 3+ 人探查在船阶梯加权纯逻辑模块（零节点依赖、零硬编码具体 ID）。
##
## 职责：
## 1. 频道 A（day_start）双桶自动均衡：按卡级 conditions 自动归类为「船上日常桶」与「海上偶遇/通用桶」，
##    在两桶均非空时按 50%/50% 确定性抽桶，并在连续命中同一桶达上限后强制切桶防连抽；
## 2. 频道 D（dispatch_duo）2 人 / 3 人 / 4+ 人探查卡其余成员在船比例阶梯加权：
##    确保「全员在船最高权、缺人逐级衰减、仅派出者底档」。

const BUCKET_SHIP_DAILY: String = "ship_daily"
const BUCKET_SEA_ENCOUNTER: String = "sea_encounter"
const BUCKET_GENERAL: String = "general"
const DEFAULT_STREAK_LIMIT: int = 2


## 仅根据事件卡级 conditions 自动判定所属桶（零依赖新字段、零改动旧卡 JSON）。
static func classify_day_start_bucket(card: Dictionary) -> String:
	var has_onboard: bool = false
	var has_not_onboard: bool = false
	var raw_conds: Variant = card.get("conditions", [])
	if raw_conds is Array:
		for cond_var: Variant in (raw_conds as Array):
			if not (cond_var is Dictionary):
				continue
			var ctype: String = str((cond_var as Dictionary).get("type", "")).strip_edges()
			if ctype in [EventCardRegistry.COND_CREW_ONBOARD, EventCardRegistry.COND_MIN_CREW_ONBOARD_FROM]:
				has_onboard = true
			elif ctype == EventCardRegistry.COND_CREW_NOT_ONBOARD:
				has_not_onboard = true
	if has_onboard:
		return BUCKET_SHIP_DAILY
	if has_not_onboard:
		return BUCKET_SEA_ENCOUNTER
	return BUCKET_GENERAL


## 双桶均衡抽选：
## - 将 eligible 自动分为 ship_daily 与 sea_encounter/general 两侧；
## - 两侧均非空时 50/50 选桶，且连续 streak_limit 天命中同桶后强制切至另一桶；
## - 返回 {"card": Dictionary, "bucket": String, "streak": int}。
static func pick_balanced_day_start(
	eligible: Array[Dictionary],
	last_bucket: String,
	streak: int,
	rng: RandomNumberGenerator,
	streak_limit: int = DEFAULT_STREAK_LIMIT,
	onboard_lookup: Callable = Callable(),
	seen_day_start_ids: Array = []
) -> Dictionary:
	if eligible.is_empty():
		return {"card": {}, "bucket": last_bucket, "streak": streak}

	var ship_pool: Array[Dictionary] = []
	var sea_pool: Array[Dictionary] = []
	var general_pool: Array[Dictionary] = []
	for card: Dictionary in eligible:
		match classify_day_start_bucket(card):
			BUCKET_SHIP_DAILY:
				ship_pool.append(card)
			BUCKET_SEA_ENCOUNTER:
				sea_pool.append(card)
			_:
				general_pool.append(card)

	# 海上偶遇侧：若海上偶遇桶非空，通用卡亦并入非船上侧共同竞争，保证开局前几天与中后期都不单调。
	var other_pool: Array[Dictionary] = []
	other_pool.append_array(sea_pool)
	other_pool.append_array(general_pool)

	var chosen_pool: Array[Dictionary] = []
	var chosen_bucket: String = ""
	var limit: int = maxi(streak_limit, 1)

	if not ship_pool.is_empty() and not other_pool.is_empty():
		if last_bucket == BUCKET_SHIP_DAILY and streak >= limit:
			chosen_pool = other_pool
			chosen_bucket = BUCKET_SEA_ENCOUNTER
		elif last_bucket == BUCKET_SEA_ENCOUNTER and streak >= limit:
			chosen_pool = ship_pool
			chosen_bucket = BUCKET_SHIP_DAILY
		else:
			if rng != null and rng.randf() < 0.5:
				chosen_pool = ship_pool
				chosen_bucket = BUCKET_SHIP_DAILY
			else:
				chosen_pool = other_pool
				chosen_bucket = BUCKET_SEA_ENCOUNTER
	elif not ship_pool.is_empty():
		chosen_pool = ship_pool
		chosen_bucket = BUCKET_SHIP_DAILY
	else:
		chosen_pool = other_pool
		chosen_bucket = BUCKET_SEA_ENCOUNTER

	# Preserve bucket fairness; only replace the ship-side candidates.
	if chosen_bucket == BUCKET_SHIP_DAILY and onboard_lookup.is_valid():
		var premieres: Array[Dictionary] = []
		for card: Dictionary in chosen_pool:
			if is_unseen_full_crew_daily(card, onboard_lookup, seen_day_start_ids):
				premieres.append(card)
		if not premieres.is_empty():
			chosen_pool = premieres
	var picked: Dictionary = _weighted_pick(chosen_pool, rng)
	var next_streak: int = (streak + 1) if (chosen_bucket == last_bucket and chosen_bucket != "") else 1
	return {
		"card": picked,
		"bucket": chosen_bucket,
		"streak": next_streak,
	}


## An unseen premiere requires at least three distinct participants, all aboard.
static func is_unseen_full_crew_daily(card: Dictionary, onboard_lookup: Callable, seen_ids: Array) -> bool:
	var card_id: String = str(card.get("id", "")).strip_edges()
	if card_id.is_empty() or seen_ids.has(card_id) or not onboard_lookup.is_valid():
		return false
	if classify_day_start_bucket(card) != BUCKET_SHIP_DAILY:
		return false
	var members: Dictionary = {}
	var explicit_members: Dictionary = {}
	var large_group := false
	for cond: Variant in card.get("conditions", []):
		if not (cond is Dictionary):
			continue
		var params: Variant = cond.get("params", {})
		if not (params is Dictionary):
			continue
		match str(cond.get("type", "")):
			EventCardRegistry.COND_CREW_ONBOARD:
				var id := str(params.get("card_id", "")).strip_edges()
				if not id.is_empty():
					members[id] = true
					explicit_members[id] = true
			EventCardRegistry.COND_MIN_CREW_ONBOARD_FROM:
				var normalized := EventCardRegistry.normalize_group_condition_params(params)
				if normalized.is_empty():
					return false
				var ids: Array = normalized.card_ids
				large_group = large_group or ids.size() >= 3
				for id: String in ids:
					members[id] = true
	if explicit_members.size() < 3 and not large_group:
		return false
	for id: String in members:
		if not bool(onboard_lookup.call(StringName(id))):
			return false
	return true


## 计算 2 人 / 3 人 / 4+ 人探查卡其余成员在船比例阶梯倍率：
## - others_total == 0 或 others_onboard == 0 -> base_mult（默认 1.0）
## - others_onboard == others_total -> full_mult（配置最高倍率，默认 4.5）
## - 0 < others_onboard < others_total -> 按在船比例线性阶梯递增 lerpf(base_mult, full_mult, ratio)
static func compute_dispatch_onboard_mult(
	dispatch_crew_ids: Array,
	dispatched_id: StringName,
	onboard_lookup: Callable,
	base_mult: float = 1.0,
	full_mult: float = 4.5
) -> Dictionary:
	var safe_base: float = maxf(base_mult, 1.0)
	var safe_full: float = maxf(full_mult, safe_base)
	var seen: Dictionary = {}
	var dispatched_str: String = String(dispatched_id)
	var others_total: int = 0
	var others_onboard: int = 0
	for m_var: Variant in dispatch_crew_ids:
		var ms: String = str(m_var).strip_edges()
		if ms == "" or ms == dispatched_str or seen.has(ms):
			continue
		seen[ms] = true
		others_total += 1
		if onboard_lookup.is_valid() and bool(onboard_lookup.call(StringName(ms))):
			others_onboard += 1
	if others_total <= 0:
		return {
			"mult": safe_base,
			"ratio": 0.0,
			"others_onboard": 0,
			"others_total": 0,
			"all_onboard": false,
		}
	var ratio: float = float(others_onboard) / float(others_total)
	var mult: float = safe_base
	if others_onboard >= others_total:
		mult = safe_full
	elif others_onboard > 0:
		mult = lerpf(safe_base, safe_full, ratio)
	return {
		"mult": mult,
		"ratio": ratio,
		"others_onboard": others_onboard,
		"others_total": others_total,
		"all_onboard": others_onboard >= others_total,
	}


static func _weighted_pick(cards: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	if cards.is_empty():
		return {}
	if cards.size() == 1:
		return cards[0]
	var total_weight: int = 0
	for card: Dictionary in cards:
		total_weight += maxi(int(card.get("weight", 1)), 1)
	var roll: int = rng.randi_range(1, maxi(total_weight, 1)) if rng != null else 1
	var acc: int = 0
	for card2: Dictionary in cards:
		acc += maxi(int(card2.get("weight", 1)), 1)
		if acc >= roll:
			return card2
	return cards[cards.size() - 1]
