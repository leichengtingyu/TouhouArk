class_name WeatherSystem
extends RefCounted
## 夜间灾害天气卡带主板（零具体天气/角色硬编码、零视觉节点依赖、零裸随机数）。
## 支持单卡兼容模式与数据驱动无尽复合模式，结构化空间预警只走只读克隆预测。

const Endless := preload("res://core/endless_seas.gd")
var endless := Endless.new()
var _third_rng := RandomNumberGenerator.new()
var _forecast_third_id: StringName = &""
var _active_third_id: StringName = &""

const SNAPSHOT_VERSION: int = 1
const TIME_EPSILON: float = 0.00001
const DEFAULT_RUN_SEED: int = 20261211
const COMPOUND_STRUCTURAL_LEAD_SEC: float = 5.0
const LOCAL_RISK_WATER_PCT: float = 60.0

var _registry: WeatherCardRegistry = null
var _flood: FloodSystem = null
var _hazards: HazardManager = null

var _run_seed: int = DEFAULT_RUN_SEED
var _current_day: int = 1
var _forecast_card_id: StringName = &""
var _active_card_id: StringName = &""
var _is_active: bool = false

var _weather_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _compound_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _chip_runtimes: Array[Dictionary] = []
var _applied_flood_sources: Array[StringName] = []
var _applied_hazard_sources: Array[StringName] = []
var _applied_bias_sources: Array[StringName] = []
var _applied_roof_inflow_sources: Array[StringName] = []
var _applied_zone_inflow_sources: Array[StringName] = []
var _applied_zone_seepage_sources: Array[StringName] = []
var _applied_zone_pump_eff_sources: Array[StringName] = []

var _forecast_secondary_id: StringName = &""
var _active_secondary_id: StringName = &""
## 显式配对（override_forecast_pair）标记：配对由调用方明确指定时，入夜按配对完整激活副卡芯片，避免静默丢失。
var _forced_compound_pair: bool = false
var _voyage_mode: String = "standard"
var _target_day: int = 9
var _difficulty_id: String = ""
var _difficulty_explicitly_empty: bool = false
var _voyage_context_explicit: bool = false
var _compound_history: Array[Dictionary] = []
var _compound_serial: int = 0
var _last_history_day: int = -1
var _active_elapsed_sec: float = 0.0
var _last_impact_by_card: Dictionary = {}
var _warning_log: Array[Dictionary] = []
var _impact_log: Array[Dictionary] = []
var _last_surge_stats: Dictionary = {}
var _last_exec_stats: Dictionary = {}


func setup(
	flood: FloodSystem,
	hazards: HazardManager,
	registry: WeatherCardRegistry = null,
	run_seed: int = DEFAULT_RUN_SEED
) -> bool:
	_flood = flood
	_hazards = hazards
	if registry != null:
		_registry = registry
	else:
		_registry = WeatherCardRegistry.new()
		_registry.load_from_file()

	_run_seed = run_seed
	_current_day = 1
	_forecast_card_id = &""
	_active_card_id = &""
	_forecast_secondary_id = &""
	_forecast_third_id = &""
	_active_secondary_id = &""
	_active_third_id = &""
	_forced_compound_pair = false
	_is_active = false
	_chip_runtimes.clear()
	_applied_flood_sources.clear()
	_applied_hazard_sources.clear()
	_applied_bias_sources.clear()
	_applied_roof_inflow_sources.clear()
	_applied_zone_inflow_sources.clear()
	_applied_zone_seepage_sources.clear()
	_applied_zone_pump_eff_sources.clear()
	_compound_history.clear()
	_compound_serial = 0
	_last_history_day = -1
	_active_elapsed_sec = 0.0
	_last_impact_by_card.clear()
	_warning_log.clear()
	_impact_log.clear()
	_weather_rng = create_domain_rng(_run_seed, _current_day, "weather_night")
	_third_rng = create_domain_rng(_run_seed, _current_day, "weather_third_night")
	_compound_rng = create_domain_rng(_run_seed, _current_day, "weather_compound_night")
	return true


func dispose() -> void:
	deactivate_night()
	_forecast_card_id = &""
	_forecast_secondary_id = &""
	_forecast_third_id = &""
	_flood = null
	_hazards = null


static func create_domain_rng(run_seed: int, day: int, domain: String) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var h_hi: int = ("%d|%s" % [run_seed, domain]).hash()
	var h_lo: int = ("%d|%d|%s" % [day, run_seed, domain]).hash()
	rng.seed = (h_hi << 32) | (h_lo & 0xFFFFFFFF)
	return rng


func set_run_seed(run_seed: int) -> void:
	_run_seed = run_seed


func get_run_seed() -> int:
	return _run_seed


func get_current_day() -> int:
	return _current_day


func get_registry() -> WeatherCardRegistry:
	return _registry


func get_forecast_card_id() -> StringName:
	return _forecast_card_id


func get_forecast_card() -> Dictionary:
	if _registry == null or _forecast_card_id == &"":
		return {}
	return _registry.get_card(_forecast_card_id)


func get_active_card_id() -> StringName:
	return _active_card_id


func get_active_card() -> Dictionary:
	if not _is_active or _registry == null or _active_card_id == &"":
		return {}
	return _registry.get_card(_active_card_id)


func is_active() -> bool:
	return _is_active


func get_chip_runtimes() -> Array[Dictionary]:
	return _export_runtimes(true)


func get_weather_rng() -> RandomNumberGenerator:
	return _weather_rng


func get_compound_rng() -> RandomNumberGenerator:
	return _compound_rng


var _day_interval: int = 3
var _min_chips: int = 1


func configure_jade_reward(config: Dictionary) -> void:
	_day_interval = maxi(1, int(config.get("day_interval", 3)))
	_min_chips = maxi(1, int(config.get("min_weather_chips", 1)))


func is_peak_night(day: int) -> bool:
	return day > 0 and day % _day_interval == 0


func set_voyage_context(voyage_mode: String, target_day: int, interval_days: int = -1, difficulty_id: String = "", host_sync: bool = false) -> void:
	_voyage_mode = voyage_mode if voyage_mode == "endless" else "standard"
	_target_day = maxi(target_day, 1)
	var clean_diff := difficulty_id.strip_edges()
	if not host_sync:
		_difficulty_explicitly_empty = clean_diff.is_empty()
		_difficulty_id = clean_diff
	elif not _difficulty_explicitly_empty:
		_difficulty_id = clean_diff
	_voyage_context_explicit = true
	if interval_days > 0:
		_day_interval = interval_days


func get_voyage_mode() -> String:
	return _voyage_mode


func set_difficulty_id(difficulty_id: String) -> void:
	_difficulty_id = difficulty_id.strip_edges()
	_difficulty_explicitly_empty = _difficulty_id.is_empty()


func get_difficulty_id() -> String:
	return _difficulty_id


func is_compound_forecast() -> bool:
	return _forecast_secondary_id != &"" and _forecast_card_id != &""


func is_compound_active() -> bool:
	return _is_active and _active_secondary_id != &"" and _active_card_id != &""


func get_forecast_secondary_id() -> StringName:
	return _forecast_secondary_id


func get_active_secondary_id() -> StringName:
	return _active_secondary_id


func get_active_secondary_ids() -> Array[StringName]:
	if _active_secondary_id == &"":
		return []
	if _active_third_id != &"":
		return [_active_secondary_id, _active_third_id]
	return [_active_secondary_id]


## 通用只读查询：当前生效的同伴自主视野限制（由 crew_vision_limit 芯片驱动，零具体天气 ID）。
func get_crew_vision_limit() -> Dictionary:
	if not _is_active:
		return {"active": false, "radius_cells": 0, "same_compartment_always_visible": true, "hide_distant_indicators": false}
	var found := false
	var radius := 0
	var same_always := false
	var hide_ind := false
	var fog := 0.0
	for card: Dictionary in get_active_effective_cards():
		for chip_var: Variant in (card.get("chips", []) as Array):
			if not (chip_var is Dictionary):
				continue
			var chip: Dictionary = chip_var as Dictionary
			if str(chip.get("type", "")) != WeatherCardRegistry.CHIP_CREW_VISION_LIMIT:
				continue
			var p: Dictionary = chip.get("params", {}) as Dictionary
			var r := int(p.get("vision_radius_cells", 0))
			if r < 1:
				continue
			found = true
			radius = maxi(radius, r)
			same_always = same_always or bool(p.get("same_compartment_always_visible", true))
			hide_ind = hide_ind or bool(p.get("hide_distant_indicators", false))
			fog = maxf(fog, clampf(float(p.get("fog_visual_intensity", 0.0)), 0.0, 1.0))
	if not found:
		return {"active": false, "radius_cells": 0, "same_compartment_always_visible": true, "hide_distant_indicators": false}
	return {
		"active": true,
		"radius_cells": radius,
		"same_compartment_always_visible": same_always,
		"fog_visual_intensity": fog,
		"hide_distant_indicators": hide_ind,
	}


## 通用只读查询：当前生效的浓雾视觉强度（未激活或无雾芯片返回 0.0）。
func get_fog_visual_intensity() -> float:
	var limit: Dictionary = get_crew_vision_limit()
	if not bool(limit.get("active", false)):
		return 0.0
	return clampf(float(limit.get("fog_visual_intensity", 0.0)), 0.0, 1.0)


## 通用只读查询：前景天气氛围强度（纯按激活芯片类型推导，零天气 ID 硬编码）。
func get_atmosphere_intensities() -> Dictionary:
	var out: Dictionary = {
		"fog": 0.0,
		"tide": 0.0,
		"cold": 0.0,
		"algae": 0.0,
	}
	if not _is_active:
		return out
	out["fog"] = get_fog_visual_intensity()
	for card: Dictionary in get_active_effective_cards():
		for chip_var: Variant in (card.get("chips", []) as Array):
			if not (chip_var is Dictionary):
				continue
			var chip: Dictionary = chip_var as Dictionary
			var ctype: String = str(chip.get("type", ""))
			var p: Dictionary = chip.get("params", {}) as Dictionary
			if ctype == WeatherCardRegistry.CHIP_ZONE_PASSIVE_SEEPAGE or ctype == WeatherCardRegistry.CHIP_TIDE_DRAFT_PRESSURE:
				out["tide"] = maxf(float(out["tide"]), 0.85)
			elif ctype == WeatherCardRegistry.CHIP_COLD_DECK_SLIP:
				out["cold"] = maxf(float(out["cold"]), 0.75)
			elif ctype == WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT and bool(p.get("blocked_by_hull_guard", false)):
				out["algae"] = maxf(float(out["algae"]), 0.7)
	return out


## 通用只读查询：当前生效的寒潮确定性湿滑配置（由 cold_deck_slip 芯片驱动，零具体天气 ID）。
func get_cold_deck_slip_config() -> Dictionary:
	var out: Dictionary = {
		"active": false, "min_water_pct": 0.0, "outer_edge_always_wet": false,
		"trigger_sec": 0.0, "stun_sec": 0.0, "cooldown_sec": 0.0,
		"chill_move_mult_add": 0.0, "chill_repair_sec_mult_add": 0.0,
	}
	if not _is_active:
		return out
	for card: Dictionary in get_active_effective_cards():
		for chip_var: Variant in (card.get("chips", []) as Array):
			if not (chip_var is Dictionary):
				continue
			var chip: Dictionary = chip_var as Dictionary
			if str(chip.get("type", "")) != WeatherCardRegistry.CHIP_COLD_DECK_SLIP:
				continue
			var p: Dictionary = chip.get("params", {}) as Dictionary
			var trig := float(p.get("trigger_sec", 0.0))
			if trig <= 0.0:
				continue
			return {
				"active": true,
				"min_water_pct": clampf(float(p.get("min_water_pct", 0.0)), 0.0, 100.0),
				"outer_edge_always_wet": bool(p.get("outer_edge_always_wet", false)),
				"trigger_sec": trig,
				"stun_sec": maxf(float(p.get("stun_sec", 0.0)), 0.0),
				"cooldown_sec": maxf(float(p.get("cooldown_sec", 0.0)), 0.0),
				"chill_move_mult_add": clampf(float(p.get("chill_move_mult_add", 0.0)), -0.60, 0.0),
				"chill_repair_sec_mult_add": clampf(float(p.get("chill_repair_sec_mult_add", 0.0)), 0.0, 1.0),
			}
	return out


func get_forecast_card_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	if _forecast_card_id != &"":
		out.append(_forecast_card_id)
	if _forecast_secondary_id != &"" and not out.has(_forecast_secondary_id):
		out.append(_forecast_secondary_id)
	if _forecast_third_id != &"":
		out.append(_forecast_third_id)
	return out


func get_active_card_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	if not _is_active:
		return out
	if _active_card_id != &"":
		out.append(_active_card_id)
	if _active_secondary_id != &"" and not out.has(_active_secondary_id):
		out.append(_active_secondary_id)
	if _active_third_id != &"":
		out.append(_active_third_id)
	return out


func get_forecast_effective_cards() -> Array[Dictionary]:
	return _effective_cards_for(get_forecast_card_ids(), is_compound_forecast())


func get_active_effective_cards() -> Array[Dictionary]:
	return _effective_cards_for(get_active_card_ids(), is_compound_active())


func get_effective_card(id: StringName) -> Dictionary:
	if _registry == null or id == &"":
		return {}
	var raw := _registry.get_card(id)
	if raw.is_empty():
		return {}
	var use_compound := (is_compound_active() and id in get_active_card_ids()) \
		or (not _is_active and is_compound_forecast() and id in get_forecast_card_ids())
	return _effective_card(raw, use_compound)


func get_active_display_names() -> Array[String]:
	var out: Array[String] = []
	for card: Dictionary in get_active_effective_cards():
		out.append(str(card.get("name", "")))
	return out


func get_forecast_display_names() -> Array[String]:
	var out: Array[String] = []
	for card: Dictionary in get_forecast_effective_cards():
		out.append(str(card.get("name", "")))
	return out


func _tier(day: int) -> Dictionary:
	return Endless.profile(_voyage_mode, day, _target_day, _difficulty_id)


func _valid_third(id: StringName, a: StringName, b: StringName) -> bool:
	if id == &"" or b == &"" or Endless.triple_chance(_tier(_current_day), _current_day) <= 0.0:
		return false
	return Endless.compatible(_registry.get_card(id), [_registry.get_card(a), _registry.get_card(b)])


func is_compound_eligible_day(day: int) -> bool:
	if _registry == null or not _is_compound_day_basic(day):
		return false
	if not _tier(day).is_empty():
		return true
	var policy := _compound_policy()
	var last_day := _last_compound_history_day_before(day)
	if last_day >= 0 and day - last_day <= int(policy.get("cooldown_days", 2)):
		return false
	return true


func compound_probability_for_day(day: int) -> float:
	var tier := _tier(day)
	if not tier.is_empty():
		return tier.compound
	if _is_standard_finale_compound_day(day):
		return clampf(float(_compound_policy().get("standard_finale_chance", 0.0)), 0.0, 1.0)
	if _voyage_mode != "endless":
		return 0.0
	var curve: Dictionary = _compound_policy().get("probability_curve", {})
	var best_day := -1
	var best_val := 0.0
	for k_var: Variant in curve.keys():
		var d := int(str(k_var).to_int())
		if d <= day and d > best_day:
			best_day = d
			best_val = clampf(float(curve[k_var]), 0.0, 1.0)
	return best_val


func _compound_policy() -> Dictionary:
	if _registry == null:
		return WeatherCardRegistry.default_compound_policy()
	return _registry.get_compound_policy()


func _is_compound_day_basic(day: int) -> bool:
	if not _tier(day).is_empty():
		return true
	if _is_standard_finale_compound_day(day):
		return float(_compound_policy().get("standard_finale_chance", 0.0)) > 0.0
	var policy := _compound_policy()
	if _voyage_mode != "endless" or day <= _target_day:
		return false
	if day < int(policy.get("min_day", 10)):
		return false
	if bool(policy.get("peak_only", true)) and not is_peak_night(day):
		return false
	return true


## 标准航程终局复合海况：完全由 compound_policy.standard_finale_difficulty_ids 数据驱动。
func _is_standard_finale_compound_day(day: int) -> bool:
	if _voyage_mode != "standard" or _target_day <= 0 or day != _target_day:
		return false
	if _difficulty_id == "":
		return false
	var allowed: Array = _compound_policy().get("standard_finale_difficulty_ids", [])
	return allowed.has(_difficulty_id)


func _card_effective_weight(card: Dictionary, secondary: bool) -> float:
	var card_weight := maxf(float(card.get("weight", 0.0)), 0.0)
	var weight_key := str(card.get("weight_stat_key", "")).strip_edges()
	if weight_key != "" and _flood != null:
		var mult := _flood.get_stat_modifier_stack().evaluate(1.0, StringName(weight_key))
		if not is_finite(mult):
			mult = 0.0
		card_weight *= maxf(0.0, mult)
	if secondary:
		card_weight *= maxf(0.0, float(card.get("compound", {}).get("secondary_weight_mult", 1.0)))
	return card_weight if is_finite(card_weight) else 0.0


func _pair_key(a: StringName, b: StringName) -> String:
	var arr: Array[String] = [String(a), String(b)]
	arr.sort()
	return "%s+%s" % [arr[0], arr[1]]


func _last_compound_history_day_before(day: int) -> int:
	var latest := -1
	for entry: Dictionary in _compound_history:
		var d := int(entry.get("day", -1))
		if d < day and d > latest:
			latest = d
	return latest


func _pair_on_repeat_cooldown(a: StringName, b: StringName, day: int) -> bool:
	var cd := int(_compound_policy().get("repeat_pair_cooldown", 1))
	if cd <= 0:
		return false
	var key := _pair_key(a, b)
	for i: int in range(_compound_history.size() - 1, -1, -1):
		var h: Dictionary = _compound_history[i]
		var hd := int(h.get("day", -1))
		if hd == day:
			continue
		if str(h.get("pair", "")) == key or h.get("pairs", []).has(key):
			return day - hd <= cd
	return false


func draw_forecast(day: int) -> Dictionary:
	_current_day = maxi(day, 1)
	_forecast_card_id = &""
	_forecast_secondary_id = &""
	_forecast_third_id = &""
	_forced_compound_pair = false
	if _registry == null:
		EventBus.weather_forecast_changed.emit(&"", {})
		return {}

	var eligible: Array[Dictionary] = _registry.get_eligible_cards(_current_day)
	if eligible.is_empty():
		EventBus.weather_forecast_changed.emit(&"", {})
		return {}

	if is_peak_night(_current_day):
		var hazards: Array[Dictionary] = []
		for card: Dictionary in eligible:
			if (card.get("chips", []) as Array).size() >= _min_chips:
				hazards.append(card)
		if not hazards.is_empty():
			eligible = hazards

	var stack: ModifierStack = _flood.get_stat_modifier_stack() if _flood != null else null
	var weighted_cards: Array[Dictionary] = []
	var total_weight: float = 0.0
	for card: Dictionary in eligible:
		var card_weight: float = maxf(float(card.get("weight", 0.0)), 0.0)
		var weight_key: String = str(card.get("weight_stat_key", "")).strip_edges()
		if weight_key != "" and stack != null:
			var mult: float = stack.evaluate(1.0, StringName(weight_key))
			if not is_finite(mult):
				mult = 0.0
			card_weight *= maxf(0.0, mult)
		if card_weight <= 0.0:
			continue
		weighted_cards.append({"card": card, "weight": card_weight})
		total_weight += card_weight
	if weighted_cards.is_empty():
		_forecast_card_id = &""
		EventBus.weather_forecast_changed.emit(&"", {})
		return {}

	var selected: Dictionary = weighted_cards[0]["card"] as Dictionary
	if weighted_cards.size() > 1 and total_weight > 0.0:
		var draw_rng: RandomNumberGenerator = create_domain_rng(_run_seed, _current_day, "weather")
		var roll: float = draw_rng.randf_range(0.0, total_weight)
		var acc: float = 0.0
		for item: Dictionary in weighted_cards:
			acc += float(item.get("weight", 0.0))
			if acc >= roll:
				selected = item.get("card", {}) as Dictionary
				break

	_forecast_card_id = selected.get("id", &"") as StringName
	var tier := _tier(_current_day)
	if tier.is_empty():
		_draw_secondary_forecast()
	else:
		var roll := create_domain_rng(_run_seed, _current_day, "weather_compound_roll").randf_range(0.0, 1.0)
		if roll < tier.compound:
			var count := 3 if roll < Endless.triple_chance(tier, _current_day) else 2
			var rng := create_domain_rng(_run_seed, _current_day, "weather_endless_group")
			var group := Endless.draw(eligible, [], count, rng, _card_effective_weight, _pair_on_repeat_cooldown.bind(_current_day))
			if group.is_empty() and count == 3:
				group = Endless.draw(eligible, [], 2, rng, _card_effective_weight, _pair_on_repeat_cooldown.bind(_current_day))
			if group.size() >= 2:
				selected = group[0]
				_forecast_card_id = selected.id
				_forecast_secondary_id = group[1].id
				if group.size() == 3:
					_forecast_third_id = group[2].id
	_record_forecast_history_once()
	var copy: Dictionary = selected.duplicate(true)
	copy["secondary_card_id"] = String(_forecast_secondary_id)
	copy["third_card_id"] = String(_forecast_third_id)
	EventBus.weather_forecast_changed.emit(_forecast_card_id, copy)
	return _forecast_card_dict()


func _draw_secondary_forecast() -> void:
	if not is_compound_eligible_day(_current_day):
		return
	var prob := compound_probability_for_day(_current_day)
	if prob <= 0.0:
		return
	if prob < 1.0:
		var roll_rng := create_domain_rng(_run_seed, _current_day, "weather_compound_roll")
		if roll_rng.randf_range(0.0, 1.0) >= prob:
			return
	var primary := _registry.get_card(_forecast_card_id)
	var sec_weighted: Array[Dictionary] = []
	var total := 0.0
	for card: Dictionary in _registry.get_eligible_cards(_current_day):
		var cid: StringName = card.get("id", &"")
		if cid == _forecast_card_id or not WeatherCardRegistry.are_compound_pair_compatible(primary, card):
			continue
		if _pair_on_repeat_cooldown(_forecast_card_id, cid, _current_day):
			continue
		var w := _card_effective_weight(card, true)
		if w <= 0.0:
			continue
		sec_weighted.append({"card": card, "weight": w})
		total += w
	if sec_weighted.is_empty() or total <= 0.0:
		return
	var sec_rng := create_domain_rng(_run_seed, _current_day, "weather_compound_secondary")
	var roll_s := sec_rng.randf_range(0.0, total)
	var acc_s := 0.0
	var picked: Dictionary = sec_weighted[0]["card"]
	for item: Dictionary in sec_weighted:
		acc_s += float(item["weight"])
		if acc_s >= roll_s:
			picked = item["card"]
			break
	_forecast_secondary_id = picked.get("id", &"") as StringName


func _record_forecast_history_once() -> void:
	if _forecast_secondary_id == &"" or _last_history_day == _current_day:
		return
	_last_history_day = _current_day
	_compound_history.append({
		"day": _current_day,
		"pair": _pair_key(_forecast_card_id, _forecast_secondary_id),
		"serial": _compound_serial,
	})
	if _forecast_third_id != &"":
		_compound_history.back()["pairs"] = [_pair_key(_forecast_card_id, _forecast_third_id),
			_pair_key(_forecast_secondary_id, _forecast_third_id)]
	_compound_serial += 1


func _forecast_card_dict() -> Dictionary:
	if _registry == null or _forecast_card_id == &"":
		return {}
	return _registry.get_card(_forecast_card_id)


func override_forecast(id: StringName) -> void:
	if id == &"":
		draw_forecast(_current_day)
	elif _registry != null and _registry.has_card(id):
		_forecast_card_id = id
		_forecast_secondary_id = &""
		_forecast_third_id = &""
		_forced_compound_pair = false
		_remove_today_compound_history()
		EventBus.weather_forecast_changed.emit(id, _registry.get_card(id))


func override_forecast_pair(primary_id: StringName, secondary_id: StringName) -> bool:
	if _registry == null or not _registry.has_card(primary_id) or not _registry.has_card(secondary_id):
		return false
	var pa := _registry.get_card(primary_id)
	var pb := _registry.get_card(secondary_id)
	if not WeatherCardRegistry.are_compound_pair_compatible(pa, pb):
		return false
	_forecast_card_id = primary_id
	_forecast_secondary_id = secondary_id
	_forecast_third_id = &""
	_forced_compound_pair = true
	_record_forecast_history_once()
	var copy := pa.duplicate(true)
	copy["secondary_card_id"] = String(secondary_id)
	EventBus.weather_forecast_changed.emit(primary_id, copy)
	return true


func _remove_today_compound_history() -> void:
	for i: int in range(_compound_history.size() - 1, -1, -1):
		if int(_compound_history[i].get("day", -1)) == _current_day:
			_compound_history.remove_at(i)
	_last_history_day = -1
	for h: Dictionary in _compound_history:
		_last_history_day = maxi(_last_history_day, int(h.get("day", -1)))


func _effective_card(raw: Dictionary, compound_mode: bool) -> Dictionary:
	var copy := raw.duplicate(true)
	if not compound_mode:
		return copy
	var meta: Dictionary = raw.get("compound", {})
	var chip_over: Dictionary = meta.get("chip_param_overrides", {})
	var stat_over: Dictionary = meta.get("stat_param_overrides", {})
	var chips_out: Array[Dictionary] = []
	for chip_var: Variant in (copy.get("chips", []) as Array):
		if not (chip_var is Dictionary):
			continue
		var chip: Dictionary = (chip_var as Dictionary).duplicate(true)
		var ctype := str(chip.get("type", ""))
		if chip_over.has(ctype) and chip_over[ctype] is Dictionary:
			var params: Dictionary = chip.get("params", {})
			params.merge((chip_over[ctype] as Dictionary).duplicate(true), true)
			chip["params"] = params
		if ctype == WeatherCardRegistry.CHIP_STAT_MODIFIER:
			var params2: Dictionary = chip.get("params", {})
			var sk := str(params2.get("stat_key", ""))
			if stat_over.has(sk):
				params2["value"] = float(stat_over[sk])
		chips_out.append(chip)
	copy["chips"] = chips_out
	return copy


func _effective_cards_for(ids: Array[StringName], compound_mode: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _registry == null:
		return out
	for cid: StringName in ids:
		var c := _registry.get_card(cid)
		if not c.is_empty():
			out.append(_effective_card(c, compound_mode))
	return out


func _sync_power_trip_cap() -> void:
	if _flood == null:
		return
	var cap := 0.0
	for card: Dictionary in get_active_effective_cards():
		cap = maxf(cap, float(card.get("power_trip_threshold_cap_pct", 0.0)))
	_flood.set_weather_power_trip_cap_pct(cap)


func activate_night(day: int = -1) -> bool:
	_clear_applied_effects()
	_chip_runtimes.clear()

	if day > 0:
		_current_day = day
	if _forecast_card_id == &"" or _registry == null or not _registry.has_card(_forecast_card_id):
		draw_forecast(_current_day)
	if _registry == null or _forecast_card_id == &"":
		_is_active = false
		_active_card_id = &""
		_active_secondary_id = &""
		_active_third_id = &""
		EventBus.weather_state_changed.emit(false, &"", {})
		return false

	var primary_card := _registry.get_card(_forecast_card_id)
	if primary_card.is_empty():
		_is_active = false
		_active_card_id = &""
		_active_secondary_id = &""
		_active_third_id = &""
		EventBus.weather_state_changed.emit(false, &"", {})
		return false

	_active_card_id = _forecast_card_id
	_active_secondary_id = &""
	_active_third_id = &""
	if _forecast_secondary_id != &"" and _forecast_secondary_id != _active_card_id \
			and (_is_compound_day_basic(_current_day) or _forced_compound_pair) and _registry.has_card(_forecast_secondary_id):
		var sec_c := _registry.get_card(_forecast_secondary_id)
		if WeatherCardRegistry.are_compound_pair_compatible(primary_card, sec_c):
			_active_secondary_id = _forecast_secondary_id
	if _valid_third(_forecast_third_id, _active_card_id, _active_secondary_id):
		_active_third_id = _forecast_third_id
	_is_active = true
	_weather_rng = create_domain_rng(_run_seed, _current_day, "weather_night")
	_third_rng = create_domain_rng(_run_seed, _current_day, "weather_third_night")
	_compound_rng = create_domain_rng(_run_seed, _current_day, "weather_compound_night")
	_active_elapsed_sec = 0.0
	_last_impact_by_card.clear()
	_warning_log.clear()
	_impact_log.clear()
	if _hazards != null:
		var hazard_rng: RandomNumberGenerator = create_domain_rng(_run_seed, _current_day, "hazards_night")
		_hazards.set_rng_seed(hazard_rng.seed)

	var primary_eff := _effective_card(primary_card, is_compound_active())
	_sync_power_trip_cap()

	# 复合下雨源仅一份：跨卡取最大雨强并沿用真实归属卡 source_id，保证名称映射与顺序无关。
	if is_compound_active():
		_activate_shared_roof_rain()

	var chips: Array = primary_eff.get("chips", []) as Array
	for chip_index: int in range(chips.size()):
		var chip_var: Variant = chips[chip_index]
		if chip_var is Dictionary:
			_activate_chip(_active_card_id, chip_index, chip_var as Dictionary, true, "primary", not is_compound_active())

	if is_compound_active():
		for cid: StringName in get_active_secondary_ids():
			var schips: Array = _effective_card(_registry.get_card(cid), true).chips
			for sidx in schips.size():
				_activate_chip(cid, sidx, schips[sidx], true, _role(cid), false)
		_refresh_all_predictions()

	if _flood != null:
		_flood.set_weather_deck_chill(get_cold_deck_slip_config())
	if _hazards != null and _hazards.has_method("set_compound_spawn_rate_mult"):
		_hazards.call("set_compound_spawn_rate_mult", 1.15 if is_compound_active() else 1.0)

	endless.start(_tier(_current_day), _current_day, is_peak_night(_current_day), _hazards, _flood)
	EventBus.weather_state_changed.emit(true, _active_card_id, primary_eff.duplicate(true))
	return true


func _activate_shared_roof_rain() -> void:
	if _flood == null:
		return
	var best_rate := -1.0
	var best_owner: StringName = &""
	var best_idx := -1
	for card: Dictionary in get_active_effective_cards():
		var cid: StringName = card.get("id", &"")
		var chips: Array = card.get("chips", [])
		for idx: int in range(chips.size()):
			var ch: Dictionary = chips[idx]
			if str(ch.get("type", "")) == WeatherCardRegistry.CHIP_EXPOSED_ROOF_INFLOW:
				var r := float(ch.get("params", {}).get("inflow_per_sec", 0.0))
				if r > best_rate:
					best_rate = r
					best_owner = cid
					best_idx = idx
	if best_owner != &"" and best_rate > 0.0:
		_activate_chip(best_owner, best_idx, {
			"type": WeatherCardRegistry.CHIP_EXPOSED_ROOF_INFLOW,
			"params": {"inflow_per_sec": best_rate},
		}, false)


func deactivate_night() -> void:
	var was_active: bool = _is_active or not _applied_flood_sources.is_empty() \
		or not _applied_hazard_sources.is_empty() or not _applied_bias_sources.is_empty() \
		or not _applied_roof_inflow_sources.is_empty()
	_clear_applied_effects()
	if _flood != null:
		_flood.set_weather_power_trip_cap_pct(0.0)
		_flood.clear_weather_deck_chill()
	if _hazards != null and _hazards.has_method("set_compound_spawn_rate_mult"):
		_hazards.call("set_compound_spawn_rate_mult", 1.0)
	_chip_runtimes.clear()
	_is_active = false
	_active_card_id = &""
	_active_secondary_id = &""
	_active_third_id = &""
	_last_impact_by_card.clear()
	if was_active:
		EventBus.weather_state_changed.emit(false, &"", {})


func _activate_chip(
	card_id: StringName,
	chip_index: int,
	chip: Dictionary,
	register_periodic: bool,
	role: String = "primary",
	allow_roof: bool = true
) -> void:
	var chip_type: String = str(chip.get("type", ""))
	var params: Dictionary = chip.get("params", {}) as Dictionary
	var source_id: StringName = StringName("weather:%s:%d" % [String(card_id), chip_index])

	match chip_type:
		WeatherCardRegistry.CHIP_STAT_MODIFIER:
			var target: String = str(params.get("target", "")).to_lower()
			var stat_key: StringName = StringName(str(params.get("stat_key", "")))
			var op_enum: int = _parse_modifier_op(str(params.get("op", "ADD")))
			var value: float = float(params.get("value", 0.0))
			if target == "flood" and _flood != null:
				_flood.set_stat_modifier(source_id, stat_key, op_enum, value, -1.0)
				if not _applied_flood_sources.has(source_id):
					_applied_flood_sources.append(source_id)
			elif target == "hazard" and _hazards != null:
				_hazards.set_stat_modifier(source_id, stat_key, op_enum, value, -1.0)
				if not _applied_hazard_sources.has(source_id):
					_applied_hazard_sources.append(source_id)
		WeatherCardRegistry.CHIP_HAZARD_TARGET_BIAS:
			var zone: String = str(params.get("zone", ""))
			var mult: float = float(params.get("weight_multiplier", 1.0))
			if _hazards != null and zone != "" and mult > 0.0:
				_hazards.set_target_bias(source_id, zone, mult)
				if not _applied_bias_sources.has(source_id):
					_applied_bias_sources.append(source_id)
		WeatherCardRegistry.CHIP_CREW_VISION_LIMIT, WeatherCardRegistry.CHIP_COLD_DECK_SLIP:
			pass
		WeatherCardRegistry.CHIP_TIDE_DRAFT_PRESSURE:
			if _flood != null:
				var phys: ShipPhysics = _flood.get_ship_physics()
				if phys != null:
					phys.set_weather_sink_pressure_mult(float(params.get("sink_pressure_mult", 1.0)))
					phys.update_water(_flood.get_compartments(), _flood.get_stat_modifier_stack())
		WeatherCardRegistry.CHIP_ZONE_INFLOW_MODIFIER:
			if _flood != null:
				var deck_idx := int(params.get("deck_index", 0))
				var mult_add := float(params.get("leak_inflow_mult_add", 0.0))
				_flood.apply_zone_inflow_modifier(source_id, deck_idx, mult_add)
				if not _applied_zone_inflow_sources.has(source_id):
					_applied_zone_inflow_sources.append(source_id)
		WeatherCardRegistry.CHIP_ZONE_PASSIVE_SEEPAGE:
			if _flood != null:
				var deck_idx_s := int(params.get("deck_index", 0))
				var inflow_s := float(params.get("inflow_per_sec", 0.0))
				_flood.set_zone_passive_seepage(source_id, deck_idx_s, inflow_s)
				if not _applied_zone_seepage_sources.has(source_id):
					_applied_zone_seepage_sources.append(source_id)
		WeatherCardRegistry.CHIP_ZONE_PUMP_EFFICIENCY_MODIFIER:
			if _flood != null:
				var deck_idx_p := int(params.get("deck_index", 0))
				var mult_add_p := float(params.get("pump_eff_mult_add", 0.0))
				_flood.apply_zone_pump_efficiency_modifier(source_id, deck_idx_p, mult_add_p)
				if not _applied_zone_pump_eff_sources.has(source_id):
					_applied_zone_pump_eff_sources.append(source_id)
		WeatherCardRegistry.CHIP_EXPOSED_ROOF_INFLOW:
			var inflow_per_sec: float = float(params.get("inflow_per_sec", 0.0))
			if allow_roof and _flood != null and inflow_per_sec > 0.0:
				_flood.set_exposed_roof_inflow(source_id, inflow_per_sec)
				if not _applied_roof_inflow_sources.has(source_id):
					_applied_roof_inflow_sources.append(source_id)
		WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST, WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE, WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT:
			if register_periodic:
				var first_default := 10.0 if chip_type == WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST else (12.0 if chip_type == WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT else 14.0)
				var interval_default := 18.0 if chip_type == WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST else (20.0 if chip_type == WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT else 22.0)
				var interval := maxf(float(params.get("interval_sec", interval_default)), 0.1)
				var first_d := maxf(float(params.get("first_delay_sec", first_default)), 0.1)
				_chip_runtimes.append({
					"type": chip_type,
					"index": chip_index,
					"card_id": String(card_id),
					"role": role,
					"params": params.duplicate(true),
					"remaining_sec": first_d,
					"interval_sec": interval,
					"warning_lead_sec": float(params.get("warning_lead_sec", 3.0)),
					"warning_sent": false,
					"structured_warning_sent": false,
					"trigger_count": 0,
					"predicted_cells": [],
					"compound": is_compound_active(),
				})


func tick(sim_dt: float) -> void:
	if _is_active and sim_dt > 0.0:
		endless.tick(sim_dt, _hazards)
	if not _is_active or sim_dt <= 0.0 or _chip_runtimes.is_empty():
		return
	_active_elapsed_sec += sim_dt
	var compound_mode := is_compound_active()
	for rt: Dictionary in _chip_runtimes:
		rt["remaining_sec"] = float(rt.get("remaining_sec", 0.0)) - sim_dt
		var rem := float(rt.get("remaining_sec", 0.0))
		var params: Dictionary = rt.get("params", {}) as Dictionary
		var lead_sec: float = maxf(float(rt.get("warning_lead_sec", 0.0)), 0.0)
		if not bool(rt.get("warning_sent", false)) and rem <= lead_sec + TIME_EPSILON:
			_emit_chip_warning(params, lead_sec, str(rt.get("role", "primary")))
			rt["warning_sent"] = true

		var struct_lead := _compound_structural_lead()
		if not bool(rt.get("structured_warning_sent", false)) and rem <= struct_lead + TIME_EPSILON:
			_refresh_runtime_prediction(rt)
			rt["structured_warning_sent"] = true
			_log_current_runtime_warnings(rt)

		var interval_sec: float = maxf(float(rt.get("interval_sec", 18.0)), 0.1)
		if compound_mode or bool(rt.get("compound", false)):
			if rem <= TIME_EPSILON:
				var card_key := str(rt.get("card_id", ""))
				var last_other := -INF
				for k_var: Variant in _last_impact_by_card.keys():
					if str(k_var) != card_key:
						last_other = maxf(last_other, float(_last_impact_by_card[k_var]))
				var min_gap := float(_compound_policy().get("min_impact_gap_sec", 6.0))
				if is_finite(last_other) and (_active_elapsed_sec - last_other) < min_gap - TIME_EPSILON:
					rt["remaining_sec"] = maxf((last_other + min_gap) - _active_elapsed_sec, TIME_EPSILON * 10.0)
					continue
				if not bool(rt.get("structured_warning_sent", false)):
					_refresh_runtime_prediction(rt)
					rt["structured_warning_sent"] = true
					_log_current_runtime_warnings(rt)
				var executed_count := _execute_periodic_chip(str(rt.get("type", "")), params, str(rt.get("role", "primary")))
				rt["trigger_count"] = int(rt.get("trigger_count", 0)) + 1
				rt["remaining_sec"] = maxf(rem + interval_sec, interval_sec)
				rt["warning_sent"] = false
				rt["structured_warning_sent"] = false
				var count_as_impact := str(rt.get("type", "")) == WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE or executed_count > 0
				if count_as_impact:
					_last_impact_by_card[card_key] = _active_elapsed_sec
					var log_entry: Dictionary = {
						"time_sec": snappedf(_active_elapsed_sec, 0.001),
						"card_id": card_key,
						"chip_type": str(rt.get("type", "")),
						"executed": executed_count,
						"chip_trigger_index": int(rt.get("trigger_count", 0)),
					}
					for sk_var: Variant in _last_exec_stats.keys():
						log_entry[sk_var] = _last_exec_stats[sk_var]
					if str(rt.get("type", "")) == WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE:
						log_entry["executed"] = 1
					_impact_log.append(log_entry)
				if _impact_log.size() > 128:
					_impact_log.pop_front()
				_refresh_runtime_prediction(rt)
			continue

		while float(rt.get("remaining_sec", 0.0)) <= TIME_EPSILON:
			if not bool(rt.get("warning_sent", false)):
				_emit_chip_warning(params, lead_sec, str(rt.get("role", "primary")))
				rt["warning_sent"] = true
			_execute_periodic_chip(str(rt.get("type", "")), params, str(rt.get("role", "primary")))
			rt["trigger_count"] = int(rt.get("trigger_count", 0)) + 1
			rt["remaining_sec"] = float(rt.get("remaining_sec", 0.0)) + interval_sec
			rt["warning_sent"] = false
			rt["structured_warning_sent"] = false
			_refresh_runtime_prediction(rt)


func _compound_structural_lead() -> float:
	if _registry == null:
		return COMPOUND_STRUCTURAL_LEAD_SEC
	return maxf(COMPOUND_STRUCTURAL_LEAD_SEC, float(_compound_policy().get("warning_lead_sec", COMPOUND_STRUCTURAL_LEAD_SEC)))


func _role(cid: StringName) -> String:
	if cid == _active_card_id:
		return "primary"
	return "tertiary" if cid == _active_third_id else "secondary"


func _role_rng(role: String) -> RandomNumberGenerator:
	if role == "tertiary":
		return _third_rng
	return _weather_rng if role != "secondary" else _compound_rng


func _emit_chip_warning(params: Dictionary, lead_sec: float, role: String = "primary") -> void:
	var warning_text: String = str(params.get("warning_text", "")).strip_edges()
	if warning_text == "":
		return
	var banner_duration: float = maxf(lead_sec, 3.0)
	EventBus.weather_warning.emit(warning_text, _active_card_id, banner_duration)


func _select_pump_targets_for_params(params: Dictionary, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if _flood == null:
		return out
	var all_cells: Array[Vector2i] = _flood.get_effective_pump_cells()
	if all_cells.is_empty():
		return out
	var pool: Array[Vector2i] = []
	if bool(params.get("prefer_outer_edge", true)):
		for c: Vector2i in all_cells:
			var cid: int = _flood.get_compartment_id_for_cell(c)
			if _flood.is_outer_edge_compartment(cid):
				pool.append(c)
		if pool.is_empty():
			pool = all_cells.duplicate()
	else:
		pool = all_cells.duplicate()
	pool.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	_shuffle_with_rng(pool, rng)
	var base_take: int = maxi(int(params.get("target_count", 1)), 1)
	if bool(params.get("scale_target_with_pumps", false)) and all_cells.size() >= 3:
		base_take = maxi(base_take, 2)
	var take: int = mini(base_take, pool.size())
	for i: int in range(take):
		out.append(pool[i])
	return out


func _execute_periodic_chip(chip_type: String, params: Dictionary, role: String = "primary") -> int:
	_last_exec_stats = {}
	match chip_type:
		WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST:
			if _hazards == null:
				return 0
			var burst_count: int = maxi(int(params.get("burst_count", 1)), 1)
			var prefer_kind: String = str(params.get("prefer_kind", "any"))
			var spread_targets: bool = bool(params.get("spread_targets", false))
			var rng := _role_rng(role)
			if is_compound_active():
				var budget := maxi(0, _hazards.get_max_active() - _hazards.get_active_count())
				burst_count = mini(burst_count, budget)
				if burst_count <= 0:
					_last_exec_stats = {"executed": 0, "spawned": 0}
					return 0
				var b_spawned := _hazards.spawn_directed_burst(
					burst_count, prefer_kind, rng,
					bool(params.get("strict_prefer_kind", false)), _hazards.get_max_active(), spread_targets)
				_last_exec_stats = {"executed": b_spawned, "spawned": b_spawned}
				return b_spawned
			var s_spawned := _hazards.spawn_directed_burst(burst_count, prefer_kind, rng, false, -1, spread_targets)
			_last_exec_stats = {"executed": s_spawned, "spawned": s_spawned}
			return s_spawned
		WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT:
			if _flood == null:
				return 0
			var targets: Array[Vector2i] = _select_pump_targets_for_params(params, _role_rng(role))
			var applied_n := 0
			var blocked_n := 0
			var target_arr: Array = []
			for cell: Vector2i in targets:
				var res: Dictionary = _flood.apply_pump_impairment(
					cell,
					str(params.get("kind", "")),
					str(params.get("label", "")),
					str(params.get("action_label", "")),
					float(params.get("efficiency_penalty", 0.0)),
					float(params.get("duration_sec", 0.0)),
					float(params.get("clear_hold_sec", 1.5)),
					bool(params.get("blocked_by_hull_guard", false)),
					params.get("guard_traits", []) as Array,
					params.get("guard_zones", []) as Array,
					float(params.get("impact_surge_pct", 0.0)),
					float(params.get("bail_rate_penalty", 0.0))
				)
				if bool(res.get("applied", false)):
					applied_n += 1
					target_arr.append([cell.x, cell.y])
				elif bool(res.get("blocked", false)):
					blocked_n += 1
					var gname: String = str(res.get("guard_name", "")).strip_edges()
					if gname == "":
						gname = "防护设施"
					EventBus.event_toast.emit("%s挡下袭来残骸" % gname, &"weather_pump_guard_block")
			_last_exec_stats = {"executed": applied_n, "spawned": applied_n, "blocked": blocked_n, "targets": target_arr}
			return applied_n
		WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE:
			var surge_count: int = maxi(int(params.get("target_count", 1)), 1)
			var surge_zone: String = str(params.get("target_zone", "any"))
			var surge_min_water: float = maxf(float(params.get("min_water_pct", 0.0)), 0.0)
			trigger_power_surge(surge_count, surge_zone, surge_min_water, _role_rng(role))
			_last_exec_stats = _last_surge_stats.duplicate(true)
			_last_exec_stats["executed"] = 1
			return 1
	return 0
func trigger_power_surge(
	target_count: int = 1,
	target_zone: String = "any",
	min_water_pct: float = 0.0,
	rng: RandomNumberGenerator = null
) -> bool:
	_last_surge_stats = {"trigger_count": 0, "candidate_count": 0, "target_count": 0, "hit_count": 0, "trip_count": 0}
	if _flood == null or target_count <= 0:
		return false
	var use_rng: RandomNumberGenerator = rng if rng != null else _weather_rng
	var zone: String = target_zone.strip_edges().to_lower()
	var min_level: float = maxf(min_water_pct, 0.0)
	var raw_candidate_n := _flood.get_surge_candidates().size()
	var candidates: Array[Vector2i] = []
	for p: Vector2i in _flood.get_surge_candidates():
		var comp := _flood.get_compartment_at(p)
		if comp == null or comp.level < min_level:
			continue
		candidates.append(p)
	_last_surge_stats = {
		"trigger_count": 1, "candidate_count": candidates.size(), "raw_candidate_count": raw_candidate_n,
		"target_count": 0, "hit_count": 0, "trip_count": 0,
	}
	if candidates.is_empty():
		return false
	var ordered: Array[Vector2i] = _order_surge_candidates_by_zone(candidates, zone, use_rng)
	if ordered.is_empty():
		ordered = _order_surge_candidates_by_zone(candidates, "any", use_rng)
	var take: int = mini(target_count, ordered.size())
	_last_surge_stats["target_count"] = take
	var any_hit: bool = false
	var hit_n := 0
	var trip_n := 0
	for i: int in range(take):
		var cell: Vector2i = ordered[i]
		var chance: float = _flood.local_stat(cell, "power_surge_trip_chance", 1.0)
		if not is_finite(chance):
			chance = 1.0
		chance = clampf(chance, 0.0, 1.0)
		if chance <= 0.0:
			continue
		var hit: bool = chance >= 1.0 or use_rng.randf_range(0.0, 1.0) < chance
		if hit:
			hit_n += 1
			if _flood.trip_source(cell):
				trip_n += 1
				any_hit = true
	_last_surge_stats["hit_count"] = hit_n
	_last_surge_stats["trip_count"] = trip_n
	return any_hit

func _order_surge_candidates_by_zone(candidates: Array[Vector2i], zone: String, rng: RandomNumberGenerator = null) -> Array[Vector2i]:
	var use_rng: RandomNumberGenerator = rng if rng != null else _weather_rng
	if zone != "top_deck" and zone != "bottom_deck":
		var shuffled: Array[Vector2i] = candidates.duplicate()
		_shuffle_with_rng(shuffled, use_rng)
		return shuffled
	var groups: Dictionary = {}
	for cell: Vector2i in candidates:
		var deck_idx: int = _flood.get_cell_deck_index(cell)
		if not groups.has(deck_idx):
			groups[deck_idx] = []
		(groups[deck_idx] as Array).append(cell)
	var deck_keys: Array[int] = []
	for key_var: Variant in groups.keys():
		deck_keys.append(int(key_var))
	deck_keys.sort()
	if zone == "top_deck":
		deck_keys.reverse()
	var ordered: Array[Vector2i] = []
	for deck_idx: int in deck_keys:
		var layer: Array[Vector2i] = []
		for cell_var: Variant in groups[deck_idx] as Array:
			layer.append(cell_var as Vector2i)
		_shuffle_with_rng(layer, use_rng)
		ordered.append_array(layer)
	return ordered


func _shuffle_with_rng(cells: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i: int in range(cells.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp


func _shuffle_with_weather_rng(cells: Array[Vector2i]) -> void:
	_shuffle_with_rng(cells, _weather_rng)


func _clone_role_rng(role: String) -> RandomNumberGenerator:
	var local := RandomNumberGenerator.new()
	local.state = _role_rng(role).state
	return local


func _refresh_all_predictions() -> void:
	for rt: Dictionary in _chip_runtimes:
		_refresh_runtime_prediction(rt)


func _refresh_runtime_prediction(rt: Dictionary) -> void:
	rt["predicted_cells"] = _predict_runtime_cells(rt)


func _predict_runtime_cells(rt: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var params: Dictionary = rt.get("params", {})
	var role := str(rt.get("role", "primary"))
	var chip_type := str(rt.get("type", ""))
	if chip_type == WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST and _hazards != null:
		var local_rng := _clone_role_rng(role)
		var strict_prefer := bool(params.get("strict_prefer_kind", false))
		var count := maxi(int(params.get("burst_count", 1)), 1)
		var cap := -1
		if is_compound_active() or bool(rt.get("compound", false)):
			cap = _hazards.get_max_active()
			count = mini(count, maxi(0, _hazards.get_max_active() - _hazards.get_active_count()))
		var spread_targets := bool(params.get("spread_targets", false))
		out = _hazards.preview_directed_burst(count, str(params.get("prefer_kind", "any")), local_rng.state, strict_prefer, cap, spread_targets)
	elif chip_type == WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT and _flood != null:
		var local_rng_p := _clone_role_rng(role)
		out = _select_pump_targets_for_params(params, local_rng_p)
	elif chip_type == WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE and _flood != null:
		var candidates: Array[Vector2i] = []
		var min_level := maxf(float(params.get("min_water_pct", 0.0)), 0.0)
		for p: Vector2i in _flood.get_surge_candidates():
			var comp := _flood.get_compartment_at(p)
			if comp == null or comp.level < min_level:
				continue
			candidates.append(p)
		var zone := str(params.get("target_zone", "any")).strip_edges().to_lower()
		var local_rng2 := _clone_role_rng(role)
		var ordered := _order_surge_candidates_by_zone(candidates, zone, local_rng2)
		if ordered.is_empty():
			ordered = _order_surge_candidates_by_zone(candidates, "any", local_rng2)
		var take := mini(maxi(int(params.get("target_count", 1)), 1), ordered.size())
		for i: int in range(take):
			out.append(ordered[i])
	return out


func _clear_applied_effects() -> void:
	endless.clear(_hazards, _flood)
	if _flood != null:
		for src_id: StringName in _applied_flood_sources:
			_flood.remove_stat_modifiers_by_source(src_id)
		for src_id: StringName in _applied_roof_inflow_sources:
			_flood.remove_exposed_roof_inflow_by_source(src_id)
		for src_id: StringName in _applied_zone_inflow_sources:
			_flood.remove_zone_inflow_modifiers_by_source(src_id)
		for src_id: StringName in _applied_zone_seepage_sources:
			_flood.remove_zone_passive_seepage_by_source(src_id)
		for src_id: StringName in _applied_zone_pump_eff_sources:
			_flood.remove_zone_pump_efficiency_modifier_by_source(src_id)
		_flood.clear_all_pump_impairments()
		var phys: ShipPhysics = _flood.get_ship_physics()
		if phys != null:
			phys.set_weather_sink_pressure_mult(1.0)
			phys.update_water(_flood.get_compartments(), _flood.get_stat_modifier_stack())
	_applied_flood_sources.clear()
	_applied_roof_inflow_sources.clear()
	_applied_zone_inflow_sources.clear()
	_applied_zone_seepage_sources.clear()
	_applied_zone_pump_eff_sources.clear()

	if _hazards != null:
		for src_id: StringName in _applied_hazard_sources:
			_hazards.remove_stat_modifiers_by_source(src_id)
		for src_id: StringName in _applied_bias_sources:
			_hazards.remove_target_biases_by_source(src_id)
		_applied_hazard_sources.clear()
		_applied_bias_sources.clear()


static func _parse_modifier_op(op_str: String) -> int:
	match op_str.strip_edges().to_upper():
		"MULT":
			return ModifierStack.Op.MULT
		"OVERRIDE":
			return ModifierStack.Op.OVERRIDE
		_:
			return ModifierStack.Op.ADD


# —————————————————————— 只读结构化空间预警 ——————————————————————

func get_warning_log() -> Array[Dictionary]:
	return _warning_log.duplicate(true)


func get_compound_impact_log() -> Array[Dictionary]:
	return _impact_log.duplicate(true)


func _log_current_runtime_warnings(rt: Dictionary) -> void:
	for w: Dictionary in _warnings_for_runtime(rt, true):
		_warning_log.append({"warning_id": w.get("warning_id", ""), "type": w.get("type", ""), "remaining_sec": 0.0 if bool(w.get("persistent", false)) else w.get("remaining_sec", 0.0)})
	if _warning_log.size() > 64:
		_warning_log = _warning_log.slice(_warning_log.size() - 64)


func get_structured_warnings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _is_active or _flood == null:
		return out
	var compound_mode := is_compound_active()
	for rt: Dictionary in _chip_runtimes:
		if not bool(rt.get("structured_warning_sent", false)):
			continue
		var items := _warnings_for_runtime(rt, false)
		if items.is_empty() and compound_mode:
			_refresh_runtime_prediction(rt)
			items = _warnings_for_runtime(rt, false)
		out.append_array(items)

	# 带底层偏置的海况：入夜即高亮真实底层承压候选区，不新增独立刷洞计时器。
	var reef_emitted := false
	for card: Dictionary in get_active_effective_cards():
		var chips: Array = card.get("chips", [])
		for chip_var: Variant in chips:
			var ch: Dictionary = chip_var as Dictionary
			if str(ch.get("type", "")) == WeatherCardRegistry.CHIP_HAZARD_TARGET_BIAS:
				var zone := str(ch.get("params", {}).get("zone", ""))
				if zone == "bottom_deck" and not reef_emitted and _hazards != null:
					var cand := _hazards.get_zone_candidate_cells(zone, "leak")
					if not cand.is_empty():
						cand.sort()
						var tcell: Vector2i = cand[0]
						var w := _make_warning_base("reef_pressure", tcell, "focus")
						w["kind"] = "reef"
						w["visual"] = "reef"
						w["persistent"] = true
						w["remaining_sec"] = 0.0
						w["certainty"] = "风险区"
						w["cells"] = cand
						w["location_label"] = "底层甲板承压区"
						w["description"] = "底层甲板漏水风险与进水压力偏高，优先守住底舱通道"
						out.append(w)
						reef_emitted = true

	# 无周期与无区域偏置的海况（如平稳卡）只暴露真实局部险情，绝不伪造未来事件。
	for card: Dictionary in get_active_effective_cards():
		if _card_has_timed_or_bias_chip(card):
			continue
		var seen_comp: Dictionary = {}
		for comp: FloodSystem.Compartment in _flood.get_compartments():
			if comp.level < LOCAL_RISK_WATER_PCT or seen_comp.has(comp.id):
				continue
			seen_comp[comp.id] = true
			var anchor: Vector2i = comp.cells[0]
			for c: Vector2i in comp.cells:
				if float(comp.cell_fills.get(c, 0.0)) > float(comp.cell_fills.get(anchor, 0.0)):
					anchor = c
			var wl := _make_warning_base("local_risk", anchor, "focus")
			wl["kind"] = "local"
			wl["visual"] = "local"
			wl["persistent"] = true
			wl["remaining_sec"] = 0.0
			wl["certainty"] = "实测"
			wl["cells"] = [anchor]
			wl["description"] = "该舱当前水位偏高（%.0f%%），存在真实局部险情" % comp.level
			out.append(wl)

	# 复合灾夜且浓雾隐藏远距指标时：隐藏精确格坐标，仅报粗略方位。
	var grid: GridModel = _flood.get_grid() if _flood != null else null
	if compound_mode and bool(get_crew_vision_limit().get("hide_distant_indicators", false)) and grid != null:
		var mid_x: float = float(grid.width) * 0.5
		for w_idx: int in range(out.size()):
			var wd: Dictionary = out[w_idx]
			var tc: Vector2i = wd.get("target_cell", Vector2i(-1, -1))
			var bearing := "左舷区域"
			if tc.y >= 0 and grid.deck_index(tc.y) >= 2:
				bearing = "高层甲板"
			elif tc.x >= int(mid_x):
				bearing = "右舷区域"
			wd["location_label"] = bearing
			wd["cells"] = []
			wd["fog_masked_bearing"] = true
			out[w_idx] = wd

	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ar := float(a.get("remaining_sec", 0.0))
		var br := float(b.get("remaining_sec", 0.0))
		var ap := bool(a.get("persistent", false))
		var bp := bool(b.get("persistent", false))
		if ap != bp:
			return not ap
		if absf(ar - br) > TIME_EPSILON:
			return ar < br
		var ac: Vector2i = a.get("target_cell", Vector2i.ZERO)
		var bc: Vector2i = b.get("target_cell", Vector2i.ZERO)
		return ac.x < bc.x if ac.x != bc.x else ac.y < bc.y)
	return out


func _card_has_timed_or_bias_chip(card: Dictionary) -> bool:
	for chip_var: Variant in (card.get("chips", []) as Array):
		if chip_var is Dictionary:
			var t := str((chip_var as Dictionary).get("type", ""))
			if t in [WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST, WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE, WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT, WeatherCardRegistry.CHIP_HAZARD_TARGET_BIAS]:
				return true
	return false


func _warnings_for_runtime(rt: Dictionary, from_trigger: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var params: Dictionary = rt.get("params", {})
	var chip_type := str(rt.get("type", ""))
	var raw_cells: Variant = rt.get("predicted_cells", [])
	var cells: Array[Vector2i] = []
	if raw_cells is Array:
		for c_var: Variant in raw_cells as Array:
			if c_var is Vector2i:
				cells.append(c_var as Vector2i)
			elif c_var is Array and (c_var as Array).size() >= 2:
				var a: Array = c_var as Array
				cells.append(Vector2i(int(a[0]), int(a[1])))
	var valid_cells: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if chip_type == WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST and _hazards != null:
			if _hazards.is_valid_directed_candidate(cell, str(params.get("prefer_kind", "any"))):
				valid_cells.append(cell)
		elif chip_type == WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE and _flood != null:
			if _flood.get_surge_candidates().has(cell):
				valid_cells.append(cell)
		elif chip_type == WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT and _flood != null:
			if _flood.is_pump_cell_effective(cell):
				valid_cells.append(cell)
		else:
			valid_cells.append(cell)
	# 候选失效时先尝试只读重算；仍无合法目标则撤销该项预警。
	if valid_cells.is_empty() and not from_trigger:
		var refreshed := _predict_runtime_cells(rt)
		for rc: Vector2i in refreshed:
			if chip_type == WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST and _hazards != null:
				if _hazards.is_valid_directed_candidate(rc, str(params.get("prefer_kind", "any"))):
					valid_cells.append(rc)
			elif chip_type == WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE and _flood != null:
				if _flood.get_surge_candidates().has(rc):
					valid_cells.append(rc)
			elif chip_type == WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT and _flood != null:
				if _flood.is_pump_cell_effective(rc):
					valid_cells.append(rc)
	if valid_cells.is_empty():
		return out
	rt["predicted_cells"] = valid_cells.duplicate()

	for cell: Vector2i in valid_cells:
		if chip_type == WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST:
			var w := _make_warning_base("window_wave", cell, "focus")
			w["kind"] = "wave"
			w["visual"] = "wave"
			w["persistent"] = false
			w["remaining_sec"] = maxf(float(rt.get("remaining_sec", 0.0)), 0.0)
			w["certainty"] = "预计"
			w["cells"] = [cell]
			w["description"] = "预计海浪冲击舷窗，建议提前调派同伴到关联舱抢修"
			out.append(w)
		elif chip_type == WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT:
			var wp := _make_warning_base("pump_impairment", cell, "focus")
			wp["kind"] = "pump"
			wp["visual"] = "pump"
			wp["persistent"] = false
			wp["remaining_sec"] = maxf(float(rt.get("remaining_sec", 0.0)), 0.0)
			wp["certainty"] = "预计"
			wp["cells"] = [cell]
			var pump_desc: String = str(params.get("warning_desc", "")).strip_edges()
			if pump_desc == "":
				pump_desc = "预计水泵即将受阻，建议提前派人守备"
			wp["description"] = pump_desc
			out.append(wp)
		elif chip_type == WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE:
			var ws := _make_warning_base("power_surge", cell, "power")
			ws["kind"] = "surge"
			ws["visual"] = "surge"
			ws["persistent"] = false
			ws["remaining_sec"] = maxf(float(rt.get("remaining_sec", 0.0)), 0.0)
			ws["certainty"] = "预计"
			ws["cells"] = [cell]
			ws["description"] = "预计电磁脉冲冲击电源区，建议派人前置守备以便及时复电"
			out.append(ws)
	return out


func _make_warning_base(wtype: String, cell: Vector2i, rec_command: String) -> Dictionary:
	var comp_id := _flood.get_compartment_id_for_cell(cell) if _flood != null else -1
	var deck_idx := _flood.get_cell_deck_index(cell) if _flood != null else 0
	var deck_label := "底层甲板" if deck_idx <= 0 else "第 %d 层甲板" % (deck_idx + 1)
	var side_label := ""
	if _flood != null and deck_idx >= 0:
		var gw := _flood.get_compartments()
		var min_x := 999999
		var max_x := -999999
		for room: FloodSystem.Compartment in gw:
			for rc: Vector2i in room.cells:
				min_x = mini(min_x, rc.x)
				max_x = maxi(max_x, rc.x)
		if max_x > min_x:
			side_label = "左舷" if cell.x < (min_x + max_x) / 2 else "右舷"
	return {
		"warning_id": "%d:%s:%d,%d" % [_current_day, wtype, cell.x, cell.y],
		"type": wtype,
		"remaining_sec": 0.0,
		"target_cell": cell,
		"compartment_id": comp_id,
		"deck_label": deck_label,
		"side_label": side_label,
		"location_label": (side_label + deck_label) if side_label != "" else deck_label,
		"certainty": "预计",
		"recommended_command": rec_command,
		"persistent": false,
	}


func get_compound_tooltip_text() -> String:
	var cards := get_active_effective_cards() if _is_active else get_forecast_effective_cards()
	if cards.is_empty():
		return ""
	var lines: Array[String] = []
	for card: Dictionary in cards:
		lines.append(str(card.get("name", "")))
		for chip_var: Variant in (card.get("chips", []) as Array):
			if not (chip_var is Dictionary):
				continue
			var ch: Dictionary = chip_var as Dictionary
			var ctype := str(ch.get("type", ""))
			var p: Dictionary = ch.get("params", {})
			match ctype:
				WeatherCardRegistry.CHIP_STAT_MODIFIER:
					var skey := str(p.get("stat_key", ""))
					if skey == "power_trip_threshold_pct":
						var cap_v := float(card.get("power_trip_threshold_cap_pct", 0.0))
						if cap_v <= 0.0 and _flood != null:
							cap_v = _flood.get_power_trip_threshold_cap_pct()
						lines.append("  跳闸线修正 %+d%%（跳闸线封顶 %d%%）" % [int(p.get("value", 0.0)), int(cap_v)])
					elif skey == "leak_inflow_rate":
						lines.append("  破洞进水速率 %+d%%" % int(roundf(float(p.get("value", 0.0)) * 100.0)))
				WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST:
					lines.append("  周期冲击舷窗 %d 处 · 间隔 %d 秒 · 首发 %.0f 秒" % [int(p.get("burst_count", 1)), int(p.get("interval_sec", 18)), float(p.get("first_delay_sec", 10.0))])
				WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE:
					lines.append("  电磁脉冲最多 %d 处 · 间隔 %d 秒 · 首发 %.0f 秒" % [int(p.get("target_count", 1)), int(p.get("interval_sec", 22)), float(p.get("first_delay_sec", 14.0))])
				WeatherCardRegistry.CHIP_HAZARD_TARGET_BIAS:
					lines.append("  底层候选权重倍率 ×%.1f" % float(p.get("weight_multiplier", 1.0)))
				WeatherCardRegistry.CHIP_CREW_VISION_LIMIT:
					lines.append("  同伴自主视野 %d 格%s" % [int(p.get("vision_radius_cells", 0)), "（同舱始终可见）" if bool(p.get("same_compartment_always_visible", true)) else ""])
				WeatherCardRegistry.CHIP_EXPOSED_ROOF_INFLOW:
					lines.append("  露天顶舱按露天列持续渗水（每露天列约 0.02 格/秒，雨源不叠加）")
				WeatherCardRegistry.CHIP_COLD_DECK_SLIP:
					lines.append("  寒潮湿滑：水位≥%d%%或外缘舱 · 移动 %.1f 秒滑步 %.1f 秒" % [int(p.get("min_water_pct", 0.0)), float(p.get("trigger_sec", 3.0)), float(p.get("stun_sec", 0.5))])
				WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT:
					lines.append("  周期水泵受阻 %d 处 · 间隔 %d 秒 · 首发 %.0f 秒" % [int(p.get("target_count", 1)), int(p.get("interval_sec", 20)), float(p.get("first_delay_sec", 12.0))])
				WeatherCardRegistry.CHIP_TIDE_DRAFT_PRESSURE:
					lines.append("  吃水压舱 ×%.2f" % float(p.get("sink_pressure_mult", 1.0)))
				WeatherCardRegistry.CHIP_ZONE_INFLOW_MODIFIER:
					lines.append("  第 %d 层破洞进水 %+d%%" % [int(p.get("deck_index", 0)) + 1, int(roundf(float(p.get("leak_inflow_mult_add", 0.0)) * 100.0))])
	if is_compound_active():
		lines.append("复合激化：危机刷新频率 +15%")
		if bool(get_crew_vision_limit().get("hide_distant_indicators", false)):
			lines.append("盲潮暗袭：空间预警仅报大致方位")
	lines.append("跨类冲击最小间隔 %d 秒；活动危机严格不超过当前并发上限。" % int(roundf(float(_compound_policy().get("min_impact_gap_sec", 6.0)))))
	return "\n".join(lines)


# —————————————————————— 快照 ——————————————————————

func _export_runtimes(as_arrays: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rt: Dictionary in _chip_runtimes:
		var d := rt.duplicate(true)
		var pcs: Array = []
		for c_var: Variant in (rt.get("predicted_cells", []) as Array):
			var c: Vector2i = c_var as Vector2i
			pcs.append([c.x, c.y] if as_arrays else c)
		d["predicted_cells"] = pcs
		out.append(d)
	return out


func export_state() -> Dictionary:
	return {
		"version": SNAPSHOT_VERSION,
		"run_seed": _run_seed,
		"current_day": _current_day,
		"forecast_card_id": String(_forecast_card_id),
		"active_card_id": String(_active_card_id),
		"is_active": _is_active,
		"rng_state": _weather_rng.state,
		"chip_runtimes": _export_runtimes(true),
		"forecast_secondary_id": String(_forecast_secondary_id),
		"forecast_third_id": String(_forecast_third_id),
		"active_secondary_id": String(_active_secondary_id),
		"active_third_id": String(_active_third_id),
		"third_rng_state": str(_third_rng.state),
		"endless_credit": endless.credit,
		"compound_rng_state": str(_compound_rng.state),
		"voyage_mode": _voyage_mode,
		"target_day": _target_day,
		"difficulty_id": _difficulty_id,
		"compound_history": _compound_history.duplicate(true),
		"compound_serial": _compound_serial,
		"last_history_day": _last_history_day,
		"active_elapsed_sec": _active_elapsed_sec,
		"last_impact_by_card": _last_impact_by_card.duplicate(true),
		"warning_log": _warning_log.duplicate(true),
		"impact_log": _impact_log.duplicate(true),
	}


## 读档完成合法活动卡集合裁定后，严格按合法卡 ID、芯片索引与类型过滤周期运行器，并补齐缺失的合法周期运行器。
func _reconcile_runtimes_after_import() -> void:
	if not _is_active:
		_chip_runtimes.clear()
		return
	var expected: Array[Dictionary] = []
	var allowed_keys: Dictionary = {}
	for card: Dictionary in get_active_effective_cards():
		var cid: String = str(card.get("id", ""))
		var role := _role(StringName(cid))
		var chips: Array = card.get("chips", [])
		for ci: int in range(chips.size()):
			var ch: Dictionary = chips[ci]
			var ctype := str(ch.get("type", ""))
			if ctype in [WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST, WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE, WeatherCardRegistry.CHIP_PERIODIC_PUMP_IMPAIRMENT]:
				var k := "%s|%d|%s" % [cid, ci, ctype]
				allowed_keys[k] = true
				expected.append({"cid": StringName(cid), "ci": ci, "role": role, "chip": ch})
	var kept: Array[Dictionary] = []
	for rt: Dictionary in _chip_runtimes:
		if str(rt.get("card_id", "")) == "" and _active_card_id != &"":
			rt["card_id"] = String(_active_card_id)
		var rk := "%s|%d|%s" % [str(rt.get("card_id", "")), int(rt.get("index", -1)), str(rt.get("type", ""))]
		if allowed_keys.has(rk):
			rt.role = _role(StringName(rt.card_id))
			kept.append(rt)
	_chip_runtimes = kept
	for exp: Dictionary in expected:
		var exp_cid := str(exp["cid"])
		var exp_ci := int(exp["ci"])
		var exp_type := str(exp["chip"].get("type", ""))
		var found := false
		for rt2: Dictionary in _chip_runtimes:
			if str(rt2.get("card_id", "")) == exp_cid and int(rt2.get("index", -1)) == exp_ci and str(rt2.get("type", "")) == exp_type:
				found = true
				break
		if not found:
			_activate_chip(exp["cid"], exp_ci, exp["chip"], true, str(exp["role"]), false)
	_refresh_all_predictions()


func import_state(data: Dictionary) -> void:
	_clear_applied_effects()
	_chip_runtimes.clear()
	_forecast_secondary_id = &""
	_forecast_third_id = &""
	_active_secondary_id = &""
	_active_third_id = &""
	_forced_compound_pair = false
	if _flood != null:
		_flood.set_weather_power_trip_cap_pct(0.0)
	if data.is_empty():
		_forecast_card_id = &""
		_active_card_id = &""
		_is_active = false
		return

	_run_seed = int(data.get("run_seed", _run_seed))
	_current_day = maxi(int(data.get("current_day", 1)), 1)
	if not _voyage_context_explicit:
		_voyage_mode = str(data.get("voyage_mode", _voyage_mode)) if str(data.get("voyage_mode", _voyage_mode)) in ["standard", "endless"] else "standard"
		_target_day = maxi(int(data.get("target_day", _target_day)), 1)
		_difficulty_id = str(data.get("difficulty_id", _difficulty_id)).strip_edges()
	_forecast_card_id = StringName(str(data.get("forecast_card_id", "")).strip_edges())
	_active_card_id = StringName(str(data.get("active_card_id", "")).strip_edges())
	_is_active = bool(data.get("is_active", false))

	# 副卡字段仅在当前航程模式 + 难度 + 终局（或无尽复合日）合法时保留；非法快照强制清洗并随后清理其运行器。
	var sec_forecast := String(str(data.get("forecast_secondary_id", ""))).strip_edges()
	var sec_active := String(str(data.get("active_secondary_id", ""))).strip_edges()
	if not _is_compound_day_basic(_current_day):
		sec_forecast = ""
		sec_active = ""

	_weather_rng = create_domain_rng(_run_seed, _current_day, "weather_night")
	if data.has("rng_state"):
		_weather_rng.state = int(data.get("rng_state", _weather_rng.state))
	_third_rng = create_domain_rng(_run_seed, _current_day, "weather_third_night")
	_compound_rng = create_domain_rng(_run_seed, _current_day, "weather_compound_night")
	if data.has("third_rng_state"):
		_third_rng.state = int(str(data.third_rng_state))
	if data.has("compound_rng_state"):
		_compound_rng.state = int(str(data.get("compound_rng_state")))

	_compound_history.clear()
	for hv: Variant in (data.get("compound_history", []) as Array):
		if hv is Dictionary:
			_compound_history.append((hv as Dictionary).duplicate(true))
	_compound_serial = maxi(int(data.get("compound_serial", 0)), 0)
	_last_history_day = int(data.get("last_history_day", -1))
	_active_elapsed_sec = maxf(float(data.get("active_elapsed_sec", 0.0)), 0.0)
	_last_impact_by_card = (data.get("last_impact_by_card", {}) as Dictionary).duplicate(true) if data.get("last_impact_by_card", {}) is Dictionary else {}
	_warning_log.clear()
	for wv: Variant in (data.get("warning_log", []) as Array):
		if wv is Dictionary:
			_warning_log.append((wv as Dictionary).duplicate(true))
	_impact_log.clear()
	for iv: Variant in (data.get("impact_log", []) as Array):
		if iv is Dictionary:
			_impact_log.append((iv as Dictionary).duplicate(true))

	var raw_runtimes: Variant = data.get("chip_runtimes", [])
	if raw_runtimes is Array:
		for item_var: Variant in raw_runtimes as Array:
			if item_var is Dictionary:
				var rd: Dictionary = (item_var as Dictionary).duplicate(true)
				var pcs: Array[Vector2i] = []
				for cv: Variant in (rd.get("predicted_cells", []) as Array):
					if cv is Vector2i:
						pcs.append(cv as Vector2i)
					elif cv is Array and (cv as Array).size() >= 2:
						pcs.append(Vector2i(int(cv[0]), int(cv[1])))
				rd["predicted_cells"] = pcs
				_chip_runtimes.append(rd)

	if _registry == null:
		_is_active = false
		_chip_runtimes.clear()
		return

	var primary_ok := _active_card_id != &"" and _registry.has_card(_active_card_id)
	if primary_ok and sec_active != "":
		var cand_sec := StringName(sec_active)
		if cand_sec != _active_card_id and _registry.has_card(cand_sec) \
				and _is_compound_day_basic(_current_day) \
				and WeatherCardRegistry.are_compound_pair_compatible(_registry.get_card(_active_card_id), _registry.get_card(cand_sec)):
			_active_secondary_id = cand_sec
	_is_active = _is_active and primary_ok
	_forecast_secondary_id = &""
	_forecast_third_id = &""
	if sec_forecast != "" and _registry.has_card(StringName(sec_forecast)) and _is_compound_day_basic(_current_day):
		var fsec := StringName(sec_forecast)
		if _forecast_card_id != &"" and fsec != _forecast_card_id and _registry.has_card(_forecast_card_id) \
				and WeatherCardRegistry.are_compound_pair_compatible(_registry.get_card(_forecast_card_id), _registry.get_card(fsec)):
			_forecast_secondary_id = fsec

	var third := StringName(str(data.get("forecast_third_id", "")))
	if _valid_third(third, _forecast_card_id, _forecast_secondary_id):
		_forecast_third_id = third
	third = StringName(str(data.get("active_third_id", "")))
	if _is_active and _valid_third(third, _active_card_id, _active_secondary_id):
		_active_third_id = third
	if _hazards != null:
		_hazards.set_compound_spawn_rate_mult(1.15 if is_compound_active() else 1.0)
	if _is_active:
		var cards := get_active_effective_cards()
		_sync_power_trip_cap()
		var comp_now := is_compound_active()
		if comp_now:
			_activate_shared_roof_rain()
		for card: Dictionary in cards:
			var cid: StringName = card.get("id", &"")
			var role := _role(cid)
			var chips: Array = card.get("chips", [])
			for ci: int in range(chips.size()):
				var ch: Dictionary = chips[ci]
				if str(ch.get("type", "")) == WeatherCardRegistry.CHIP_EXPOSED_ROOF_INFLOW and comp_now:
					continue
				_activate_chip(cid, ci, ch, false, role, true)
		endless.start(_tier(_current_day), _current_day, is_peak_night(_current_day), _hazards, _flood)
		endless.credit = clampf(float(data.get("endless_credit", 0.0)), 0.0, 1.0)
		if _flood != null:
			_flood.set_weather_deck_chill(get_cold_deck_slip_config())
		_reconcile_runtimes_after_import()
		EventBus.weather_state_changed.emit(true, _active_card_id, get_active_card())
	else:
		_is_active = false
		_active_card_id = &""
		_active_secondary_id = &""
		_active_third_id = &""
		_chip_runtimes.clear()
		EventBus.weather_state_changed.emit(false, &"", {})

	if _forecast_card_id != &"" and _registry.has_card(_forecast_card_id):
		var fc := _registry.get_card(_forecast_card_id)
		fc["third_card_id"] = String(_forecast_third_id)
		fc["secondary_card_id"] = String(_forecast_secondary_id)
		EventBus.weather_forecast_changed.emit(_forecast_card_id, fc)
	else:
		_forecast_card_id = &""
		_forecast_secondary_id = &""
		_forecast_third_id = &""
		EventBus.weather_forecast_changed.emit(&"", {})
