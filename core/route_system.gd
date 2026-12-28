class_name RouteSystem
extends RefCounted
## 第 24a 棒：白昼航线抉择核心（数据驱动、零硬编码天气/航线 ID、零裸随机）。
##
## 职责边界：
## - 读取 data/route_cards.json 通用航线卡，校验赏格类型与权重；
## - 仅在白昼且满足开放条件时，以独立域 RNG day_route_offer 确定性抽取当日险道捷径报价；
## - 维护稳妥/险道选择态、锁定态、待兑现黎明赏格与次日 AP 奖励，并提供存档导出导入。

const DEFAULT_DATA_PATH: String = "res://data/route_cards.json"
const RNG_DOMAIN: String = "day_route_offer"
const STATE_VERSION: int = 1
const CHOICE_NONE: String = ""
const CHOICE_SAFE: String = "safe"
const CHOICE_RISKY: String = "risky"
const ALLOWED_REWARD_TYPES: Array[String] = [
	"add_scrap", "artwork_pity_boost", "repair_hull", "next_day_bonus_ap",
]

const DEFAULT_SCRAP_DAY_TIERS: Array[Dictionary] = [
	{"max_day": 4, "amount": 8},
	{"max_day": 8, "amount": 14},
	{"max_day": 0, "amount": 20},
]

var _cards: Array[Dictionary] = []
var _by_id: Dictionary = {}
var _loaded: bool = false
var _scrap_day_tiers: Array[Dictionary] = []
var _run_seed: int = 0
var _day: int = 0
var _offer: Dictionary = {}
var _offer_open: bool = false
var _choice: String = CHOICE_NONE
var _locked: bool = false
var _pending_dawn_reward: Dictionary = {}
var _pending_next_day_ap: int = 0
var _reward_granted_day: int = -1


func load_from_file(path: String = DEFAULT_DATA_PATH) -> bool:
	_cards.clear()
	_by_id.clear()
	_loaded = false
	var data: Dictionary = ConfigLoader.load_dict(path)
	if data.is_empty():
		return false
	if int(data.get("version", 0)) != 1:
		return false
	_load_scrap_day_tiers(data.get("scrap_day_tiers", null))
	var raw_cards: Variant = data.get("cards", null)
	if not (raw_cards is Array):
		return false
	for item: Variant in raw_cards as Array:
		if not (item is Dictionary):
			continue
		var card: Dictionary = _normalize_card(item as Dictionary)
		if card.is_empty():
			continue
		var cid: String = str(card.get("id", ""))
		if cid == "" or _by_id.has(cid):
			continue
		_cards.append(card)
		_by_id[cid] = card
	_loaded = not _cards.is_empty()
	return _loaded


## 读取航线废料险道天数阶梯（D1–D4 / D5–D8 / D9+ 绝对赏格额）；缺失或非法时回退内置默认。
func _load_scrap_day_tiers(raw: Variant) -> void:
	_scrap_day_tiers.clear()
	if raw is Array:
		for item: Variant in raw as Array:
			if not (item is Dictionary):
				continue
			var d: Dictionary = item as Dictionary
			var max_day_v: Variant = d.get("max_day", null)
			var amount_v: Variant = d.get("amount", null)
			if not _is_finite_number(max_day_v) or not _is_finite_number(amount_v):
				continue
			var md: int = int(max_day_v)
			var amt: int = int(amount_v)
			if md < 0 or amt < 1:
				continue
			_scrap_day_tiers.append({"max_day": md, "amount": amt})
	if _scrap_day_tiers.is_empty():
		for def: Dictionary in DEFAULT_SCRAP_DAY_TIERS:
			_scrap_day_tiers.append(def.duplicate(true))


## 航线废料险道按航程天数折算后的绝对赏格额：首条 max_day <= 0 或 day <= max_day 的阶梯生效。
func get_scrap_tier_amount(day: int) -> int:
	if _scrap_day_tiers.is_empty():
		_load_scrap_day_tiers(null)
	var safe_day: int = maxi(day, 1)
	for tier: Dictionary in _scrap_day_tiers:
		var md: int = int(tier.get("max_day", 0))
		if md <= 0 or safe_day <= md:
			return maxi(int(tier.get("amount", 0)), 0)
	return maxi(int((_scrap_day_tiers.back() as Dictionary).get("amount", 0)), 0)


## 按航程天数缩放单张航线卡的赏格：仅 add_scrap 按天数阶梯换算，其余赏格保持原值。
func scale_reward_for_day(card: Dictionary, day: int) -> Dictionary:
	var reward: Dictionary = card.get("reward", {}) as Dictionary
	var rtype: String = str(reward.get("type", ""))
	var amount: int = int(reward.get("amount", 0))
	if rtype == "add_scrap":
		amount = get_scrap_tier_amount(day)
	return {"type": rtype, "amount": amount}


## 航线抉择面板/提示使用的折算后赏格文案：add_scrap 显示当天天数阶梯的准确数值。
func build_reward_text_for_day(card: Dictionary, day: int) -> String:
	var reward: Dictionary = card.get("reward", {}) as Dictionary
	if str(reward.get("type", "")) == "add_scrap":
		return "黎明存活：固定 +%d 废料（不受产出倍率影响）" % get_scrap_tier_amount(day)
	return str(card.get("reward_text", ""))


func is_loaded() -> bool:
	return _loaded


static func _is_finite_number(v: Variant) -> bool:
	if not (v is int or v is float):
		return false
	var f: float = float(v)
	return not is_nan(f) and not is_inf(f)


static func _normalize_card(raw: Dictionary) -> Dictionary:
	var cid: String = str(raw.get("id", "")).strip_edges()
	var cname: String = str(raw.get("name", "")).strip_edges()
	if cid == "" or cname == "":
		return {}
	var weight_v: Variant = raw.get("weight", null)
	if not _is_finite_number(weight_v) or float(weight_v) <= 0.0:
		return {}
	var reward_raw: Variant = raw.get("reward", null)
	if not (reward_raw is Dictionary):
		return {}
	var rd: Dictionary = reward_raw as Dictionary
	var reward_type: String = str(rd.get("type", "")).strip_edges()
	var amount_v: Variant = rd.get("amount", null)
	if not ALLOWED_REWARD_TYPES.has(reward_type):
		return {}
	if not _is_finite_number(amount_v) or float(amount_v) < 1.0 or float(amount_v) != floorf(float(amount_v)):
		return {}
	var card := {
		"id": cid,
		"name": cname,
		"subtitle": str(raw.get("subtitle", "")).strip_edges(),
		"reward_text": str(raw.get("reward_text", "")).strip_edges(),
		"weight": float(weight_v),
		"reward": {"type": reward_type, "amount": int(amount_v)},
	}
	if raw.has("sea_monster_tags"):
		card["sea_monster_tags"] = raw.sea_monster_tags.duplicate() if SeaMonsterCardRegistry.string_array(raw.sea_monster_tags) else []
	return card


func get_cards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for card: Dictionary in _cards:
		out.append(card.duplicate(true))
	return out


func get_card(id: String) -> Dictionary:
	if not _by_id.has(id):
		return {}
	return (_by_id[id] as Dictionary).duplicate(true)


func get_card_count() -> int:
	return _cards.size()


## 开放条件评估：返回 {open, reason, candidates}；candidates 为可提前挑战的灾害天气卡 id 列表。
func evaluate_open(day: int, weather: WeatherSystem, voyage_mode: String, target_day: int) -> Dictionary:
	var out: Dictionary = {"open": false, "reason": "", "candidates": []}
	if day < 2:
		out["reason"] = "day1"
		return out
	if voyage_mode == "standard" and day == target_day:
		out["reason"] = "finale"
		return out
	if weather == null:
		out["reason"] = "no_weather"
		return out
	if weather.get_forecast_secondary_id() != &"":
		out["reason"] = "compound"
		return out
	var registry: WeatherCardRegistry = weather.get_registry()
	if registry == null:
		out["reason"] = "no_registry"
		return out
	var primary_id: StringName = weather.get_forecast_card_id()
	var candidates: Array[String] = []
	for card: Dictionary in registry.get_all_cards():
		var chips: Array = card.get("chips", []) as Array
		if chips.is_empty():
			continue
		var cid: StringName = card.get("id", &"")
		if cid == primary_id:
			continue
		candidates.append(String(cid))
	out["candidates"] = candidates
	if _cards.is_empty():
		if not _loaded:
			load_from_file()
		if _cards.is_empty():
			out["reason"] = "no_route_cards"
			return out
	if candidates.is_empty():
		out["reason"] = "no_hazard_cards"
		return out
	out["open"] = true
	return out


## 开始新的一天：清空当日报价与选择，保留待消费的次日 AP 奖励；满足条件时确定性生成当日报价。
func begin_day(run_seed: int, day: int, weather: WeatherSystem, voyage_mode: String = "standard", target_day: int = 9) -> Dictionary:
	_run_seed = run_seed
	_day = day
	_offer = {}
	_offer_open = false
	_choice = CHOICE_NONE
	_locked = false
	_pending_dawn_reward = {}
	_reward_granted_day = -1
	var ev: Dictionary = evaluate_open(day, weather, voyage_mode, target_day)
	if not bool(ev.get("open", false)):
		return {}
	var candidates: Array = ev.get("candidates", []) as Array
	var rng: RandomNumberGenerator = WeatherSystem.create_domain_rng(run_seed, day, RNG_DOMAIN)
	var route_card: Dictionary = _weighted_pick_cards(_cards, rng)
	if route_card.is_empty():
		return {}
	var reg: WeatherCardRegistry = weather.get_registry()
	var weather_candidates: Array[Dictionary] = []
	for cid_var: Variant in candidates:
		var wcard: Dictionary = reg.get_card(StringName(str(cid_var)))
		if not wcard.is_empty():
			weather_candidates.append(wcard)
	var picked_weather: Dictionary = _weighted_pick_weather(weather_candidates, rng)
	if picked_weather.is_empty():
		return {}
	_offer = {
		"day": day,
		"route_card_id": str(route_card.get("id", "")),
		"target_weather_id": String(picked_weather.get("id", &"")),
		"reward": scale_reward_for_day(route_card, day),
		"reward_text": build_reward_text_for_day(route_card, day),
	}
	_offer_open = true
	return _offer.duplicate(true)


static func _weighted_pick_cards(cards: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var total: float = 0.0
	for c: Dictionary in cards:
		total += maxf(float(c.get("weight", 0.0)), 0.0)
	if total <= 0.0:
		return {}
	var roll: float = rng.randf_range(0.0, total)
	var acc: float = 0.0
	for c2: Dictionary in cards:
		acc += maxf(float(c2.get("weight", 0.0)), 0.0)
		if acc >= roll:
			return c2
	return cards[cards.size() - 1]


static func _weighted_pick_weather(cards: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var total: float = 0.0
	for c: Dictionary in cards:
		total += maxf(float(c.get("weight", 0.0)), 0.0)
	if total <= 0.0:
		return {}
	var roll: float = rng.randf_range(0.0, total)
	var acc: float = 0.0
	for c2: Dictionary in cards:
		acc += maxf(float(c2.get("weight", 0.0)), 0.0)
		if acc >= roll:
			return c2
	return cards[cards.size() - 1]


func get_offer() -> Dictionary:
	return _offer.duplicate(true)


func get_offer_reward_text() -> String:
	if _offer.is_empty():
		return ""
	if _offer.has("reward_text"):
		return str(_offer.get("reward_text", ""))
	return build_reward_text_for_day(get_offer_route_card(), int(_offer.get("day", _day)))


func get_offer_route_card() -> Dictionary:
	if _offer.is_empty():
		return {}
	return get_card(str(_offer.get("route_card_id", "")))


## Optional encounter whitelist. Existing routes keep their quote and RNG.
## When the feature is enabled, unmarked routes can allow the generic risky tag.
func get_sea_monster_tags() -> Array:
	var card := get_offer_route_card()
	return card.get("sea_monster_tags", ["risky"]).duplicate() if not card.is_empty() else []


func get_offer_weather_card(weather: WeatherSystem) -> Dictionary:
	if _offer.is_empty() or weather == null:
		return {}
	var reg: WeatherCardRegistry = weather.get_registry()
	if reg == null:
		return {}
	return reg.get_card(StringName(str(_offer.get("target_weather_id", ""))))


func is_offer_open() -> bool:
	return _offer_open and not _offer.is_empty()


func get_offer_day() -> int:
	return _day


func get_choice() -> String:
	return _choice


func is_locked() -> bool:
	return _locked


func is_risky_selected() -> bool:
	return _locked and _choice == CHOICE_RISKY


func get_pending_dawn_reward() -> Dictionary:
	return _pending_dawn_reward.duplicate(true)


func get_pending_next_day_ap() -> int:
	return _pending_next_day_ap


func can_lock_risky() -> bool:
	return is_offer_open() and not _locked and str(_offer.get("route_card_id", "")) != "" and str(_offer.get("target_weather_id", "")) != ""


## 锁定险道并挂起黎明赏格；锁定后当日不可撤回或重随。
func lock_risky() -> bool:
	if not can_lock_risky():
		return false
	_choice = CHOICE_RISKY
	_locked = true
	_pending_dawn_reward = (_offer.get("reward", {}) as Dictionary).duplicate(true)
	return true


## 选择稳妥航道（不改海况、无赏格）；已锁定险道后不可反悔。
func choose_safe() -> bool:
	if _locked:
		return false
	_choice = CHOICE_SAFE
	return true


func add_pending_next_day_ap(amount: int) -> void:
	if amount > 0:
		_pending_next_day_ap += amount


## 次日进入 DAY 时取走并清零挂起 AP 奖励。
func consume_pending_next_day_ap() -> int:
	var n: int = _pending_next_day_ap
	_pending_next_day_ap = 0
	return n


## 黎明存活兑现：仅存活运行态且非跳夜时兑现一次；沉船/放弃/重复调用返回空。
func claim_dawn_reward(alive: bool, skipped_night: bool) -> Dictionary:
	if not alive or skipped_night:
		return {}
	if not _locked or _pending_dawn_reward.is_empty():
		return {}
	if _reward_granted_day == _day:
		return {}
	var reward: Dictionary = _pending_dawn_reward.duplicate(true)
	_pending_dawn_reward = {}
	_reward_granted_day = _day
	return reward


func reset_state() -> void:
	_offer = {}
	_offer_open = false
	_choice = CHOICE_NONE
	_locked = false
	_pending_dawn_reward = {}
	_pending_next_day_ap = 0
	_reward_granted_day = -1


func export_state() -> Dictionary:
	return {
		"version": STATE_VERSION,
		"day": _day,
		"offer": _offer.duplicate(true),
		"offer_open": _offer_open,
		"choice": _choice,
		"locked": _locked,
		"pending_dawn_reward": _pending_dawn_reward.duplicate(true),
		"pending_next_day_ap": _pending_next_day_ap,
		"reward_granted_day": _reward_granted_day,
	}


func import_state(data: Dictionary, run_seed: int = -1) -> void:
	reset_state()
	_day = 0
	if run_seed >= 0:
		_run_seed = run_seed
	if data.is_empty():
		return
	_day = maxi(int(data.get("day", 0)), 0)
	var raw_offer: Variant = data.get("offer", {})
	if raw_offer is Dictionary:
		var od: Dictionary = (raw_offer as Dictionary).duplicate(true)
		var rid: String = str(od.get("route_card_id", ""))
		var wid: String = str(od.get("target_weather_id", ""))
		if _by_id.has(rid) and wid != "":
			var offer_day: int = int(od.get("day", _day))
			var rcard_imp: Dictionary = get_card(rid)
			_offer = {
				"day": offer_day,
				"route_card_id": rid,
				"target_weather_id": wid,
				"reward": scale_reward_for_day(rcard_imp, offer_day),
				"reward_text": build_reward_text_for_day(rcard_imp, offer_day),
			}
			_offer_open = bool(data.get("offer_open", true))
	var choice_raw: String = str(data.get("choice", ""))
	_choice = choice_raw if choice_raw in [CHOICE_NONE, CHOICE_SAFE, CHOICE_RISKY] else CHOICE_NONE
	_locked = bool(data.get("locked", false))
	if _locked and (_offer.is_empty() or _choice != CHOICE_RISKY):
		_locked = false
	if _choice == CHOICE_RISKY and not _locked:
		_choice = CHOICE_NONE
	var raw_pending: Variant = data.get("pending_dawn_reward", {})
	if _locked and raw_pending is Dictionary and not (raw_pending as Dictionary).is_empty():
		var pending: Dictionary = (raw_pending as Dictionary).duplicate(true)
		var ptype: String = str(pending.get("type", ""))
		if ALLOWED_REWARD_TYPES.has(ptype) and int(pending.get("amount", 0)) >= 1:
			_pending_dawn_reward = {"type": ptype, "amount": int(pending.get("amount", 0))}
	_pending_next_day_ap = maxi(int(data.get("pending_next_day_ap", 0)), 0)
	_reward_granted_day = int(data.get("reward_granted_day", -1))
