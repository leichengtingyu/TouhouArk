class_name WeatherSystem
extends RefCounted
## 夜间灾害天气卡带主板（零具体天气/角色硬编码、零视觉节点依赖、零裸随机数）。
##
## 职责边界：
## - 读取 WeatherCardRegistry 标准天气卡带，使用按 (run_seed, day, "weather") 播种的分域 RNG 抽取预告；
## - 入夜激活当夜天气卡的全部合法芯片（stat_modifier / periodic_hazard_burst / periodic_power_surge / hazard_target_bias）；
## - 仅在夜间由中枢 sim_dt 驱动推进周期芯片计时与提前预警，黎明结算/退出黑夜时彻底清零全部修饰器与偏置；
## - 完整支持纯数据状态 export_state() / import_state() 版本化快照。

const SNAPSHOT_VERSION: int = 1
const TIME_EPSILON: float = 0.00001
const DEFAULT_RUN_SEED: int = 20261211

var _registry: WeatherCardRegistry = null
var _flood: FloodSystem = null
var _hazards: HazardManager = null

var _run_seed: int = DEFAULT_RUN_SEED
var _current_day: int = 1
var _forecast_card_id: StringName = &""
var _active_card_id: StringName = &""
var _is_active: bool = false

var _weather_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _chip_runtimes: Array[Dictionary] = []
var _applied_flood_sources: Array[StringName] = []
var _applied_hazard_sources: Array[StringName] = []
var _applied_bias_sources: Array[StringName] = []
var _applied_roof_inflow_sources: Array[StringName] = []


## 构造并初始化天气主板；若不传 registry，默认加载 res://data/weather_cards.json。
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
	_is_active = false
	_chip_runtimes.clear()
	_applied_flood_sources.clear()
	_applied_hazard_sources.clear()
	_applied_bias_sources.clear()
	_applied_roof_inflow_sources.clear()
	_weather_rng = create_domain_rng(_run_seed, _current_day, "weather_night")
	return true


## 清理天气效果与引用（退出场景前调用）。
func dispose() -> void:
	deactivate_night()
	_forecast_card_id = &""
	_flood = null
	_hazards = null


## 创建分域确定性随机数生成器（基于 run_seed + day + domain 哈希）。
static func create_domain_rng(run_seed: int, day: int, domain: String) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var h_hi: int = ("%d|%s" % [run_seed, domain]).hash()
	var h_lo: int = ("%d|%d|%s" % [day, run_seed, domain]).hash()
	rng.seed = (h_hi << 32) | (h_lo & 0xFFFFFFFF)
	return rng


## 设定本局随机种子。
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
	return _chip_runtimes.duplicate(true)


func get_weather_rng() -> RandomNumberGenerator:
	return _weather_rng


var _day_interval: int = 3
var _min_chips: int = 1


func configure_jade_reward(config: Dictionary) -> void:
	_day_interval = maxi(1, int(config.get("day_interval", 3)))
	_min_chips = maxi(1, int(config.get("min_weather_chips", 1)))


func is_peak_night(day: int) -> bool:
	return day > 0 and day % _day_interval == 0


## 白昼抽取当夜天气预告卡（严格按 min_day <= day 过滤并按 weight 确定性加权抽取）。
func draw_forecast(day: int) -> Dictionary:
	_current_day = maxi(day, 1)
	_forecast_card_id = &""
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

	var selected: Dictionary = eligible[0]
	if eligible.size() > 1:
		var total_weight: float = 0.0
		for card: Dictionary in eligible:
			total_weight += maxf(float(card.get("weight", 0.0)), 0.0)
		if total_weight > 0.0:
			var draw_rng: RandomNumberGenerator = create_domain_rng(_run_seed, _current_day, "weather")
			var roll: float = draw_rng.randf_range(0.0, total_weight)
			var acc: float = 0.0
			for card: Dictionary in eligible:
				acc += maxf(float(card.get("weight", 0.0)), 0.0)
				if acc >= roll:
					selected = card
					break

	_forecast_card_id = selected.get("id", &"") as StringName
	var copy: Dictionary = selected.duplicate(true)
	EventBus.weather_forecast_changed.emit(_forecast_card_id, copy)
	return copy


## 入夜激活当夜天气卡带与全部芯片效果。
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
		EventBus.weather_state_changed.emit(false, &"", {})
		return false

	var card: Dictionary = _registry.get_card(_forecast_card_id)
	if card.is_empty():
		_is_active = false
		_active_card_id = &""
		EventBus.weather_state_changed.emit(false, &"", {})
		return false

	_active_card_id = _forecast_card_id
	_is_active = true
	_weather_rng = create_domain_rng(_run_seed, _current_day, "weather_night")
	if _hazards != null:
		var hazard_rng: RandomNumberGenerator = create_domain_rng(_run_seed, _current_day, "hazards_night")
		_hazards.set_rng_seed(hazard_rng.seed)

	var chips: Array = card.get("chips", []) as Array
	for chip_index: int in range(chips.size()):
		var chip_var: Variant = chips[chip_index]
		if not (chip_var is Dictionary):
			continue
		var chip: Dictionary = chip_var as Dictionary
		_activate_chip(_active_card_id, chip_index, chip, true)

	EventBus.weather_state_changed.emit(true, _active_card_id, card.duplicate(true))
	return true


## 仅在黑夜阶段由中枢 sim_dt 推进周期性天气芯片计时与预警。
func tick(sim_dt: float) -> void:
	if not _is_active or sim_dt <= 0.0 or _chip_runtimes.is_empty():
		return

	for rt: Dictionary in _chip_runtimes:
		var rem: float = float(rt.get("remaining_sec", 0.0)) - sim_dt
		rt["remaining_sec"] = rem

		var params: Dictionary = rt.get("params", {}) as Dictionary
		var lead_sec: float = maxf(float(rt.get("warning_lead_sec", 0.0)), 0.0)
		if not bool(rt.get("warning_sent", false)) and rem <= lead_sec + TIME_EPSILON:
			_emit_chip_warning(params, lead_sec)
			rt["warning_sent"] = true

		var interval_sec: float = maxf(float(rt.get("interval_sec", 18.0)), 0.1)
		while float(rt.get("remaining_sec", 0.0)) <= TIME_EPSILON:
			if not bool(rt.get("warning_sent", false)):
				_emit_chip_warning(params, lead_sec)
				rt["warning_sent"] = true
			_execute_periodic_chip(str(rt.get("type", "")), params)
			rt["trigger_count"] = int(rt.get("trigger_count", 0)) + 1
			rt["remaining_sec"] = float(rt.get("remaining_sec", 0.0)) + interval_sec
			rt["warning_sent"] = false


## 黎明/退出黑夜时停用天气，彻底移除所有 ModifierStack 修饰器与区域偏置。
func deactivate_night() -> void:
	var was_active: bool = _is_active or not _applied_flood_sources.is_empty() \
		or not _applied_hazard_sources.is_empty() or not _applied_bias_sources.is_empty() \
		or not _applied_roof_inflow_sources.is_empty()
	_clear_applied_effects()
	_chip_runtimes.clear()
	_is_active = false
	_active_card_id = &""
	if was_active:
		EventBus.weather_state_changed.emit(false, &"", {})


func _activate_chip(card_id: StringName, chip_index: int, chip: Dictionary, register_periodic: bool) -> void:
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
		WeatherCardRegistry.CHIP_EXPOSED_ROOF_INFLOW:
			var inflow_per_sec: float = float(params.get("inflow_per_sec", 0.0))
			if _flood != null and inflow_per_sec > 0.0:
				_flood.set_exposed_roof_inflow(source_id, inflow_per_sec)
				if not _applied_roof_inflow_sources.has(source_id):
					_applied_roof_inflow_sources.append(source_id)
		WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST:
			if register_periodic:
				_chip_runtimes.append({
					"type": chip_type,
					"index": chip_index,
					"params": params.duplicate(true),
					"remaining_sec": float(params.get("first_delay_sec", 10.0)),
					"interval_sec": float(params.get("interval_sec", 18.0)),
					"warning_lead_sec": float(params.get("warning_lead_sec", 3.0)),
					"warning_sent": false,
					"trigger_count": 0,
				})
		WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE:
			if register_periodic:
				_chip_runtimes.append({
					"type": chip_type,
					"index": chip_index,
					"params": params.duplicate(true),
					"remaining_sec": float(params.get("first_delay_sec", 14.0)),
					"interval_sec": float(params.get("interval_sec", 22.0)),
					"warning_lead_sec": float(params.get("warning_lead_sec", 3.0)),
					"warning_sent": false,
					"trigger_count": 0,
				})


func _emit_chip_warning(params: Dictionary, lead_sec: float) -> void:
	var warning_text: String = str(params.get("warning_text", "")).strip_edges()
	if warning_text == "":
		return
	var banner_duration: float = maxf(lead_sec, 3.0)
	EventBus.weather_warning.emit(warning_text, _active_card_id, banner_duration)


func _execute_periodic_chip(chip_type: String, params: Dictionary) -> void:
	match chip_type:
		WeatherCardRegistry.CHIP_PERIODIC_HAZARD_BURST:
			if _hazards == null:
				return
			var burst_count: int = maxi(int(params.get("burst_count", 1)), 1)
			var prefer_kind: String = str(params.get("prefer_kind", "any"))
			_hazards.spawn_directed_burst(burst_count, prefer_kind, _weather_rng)
		WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE:
			if _flood == null:
				return
			if _flood.is_in_overload_buffer() or _flood.is_power_tripped():
				return
			var target_count: int = maxi(int(params.get("target_count", 1)), 1)
			var min_water_pct: float = float(params.get("min_water_pct", 10.0))
			var target_zone: String = str(params.get("target_zone", "any")).strip_edges().to_lower()
			var candidates: Array[FloodSystem.Compartment] = []
			for comp: FloodSystem.Compartment in _flood.get_compartments():
				if comp.level >= min_water_pct and _flood.is_compartment_powered(comp.id):
					candidates.append(comp)
			if candidates.is_empty():
				return
			var picks: int = mini(target_count, candidates.size())
			for _i: int in range(picks):
				if candidates.is_empty():
					break
				var tier: Array[FloodSystem.Compartment] = _filter_surge_zone_tier(candidates, target_zone)
				if tier.is_empty():
					break
				tier.sort_custom(func(a: FloodSystem.Compartment, b: FloodSystem.Compartment) -> bool:
					return a.id < b.id
				)
				var pick_idx: int = _weather_rng.randi_range(0, tier.size() - 1)
				var chosen: FloodSystem.Compartment = tier[pick_idx]
				candidates.erase(chosen)
				_flood.trigger_surge_trip(chosen.id)


func _filter_surge_zone_tier(
	candidates: Array[FloodSystem.Compartment],
	target_zone: String
) -> Array[FloodSystem.Compartment]:
	if candidates.is_empty():
		return []
	if target_zone == "top_deck":
		var best_min_row: int = candidates[0].min_row
		for comp: FloodSystem.Compartment in candidates:
			best_min_row = mini(best_min_row, comp.min_row)
		var top_tier: Array[FloodSystem.Compartment] = []
		for comp: FloodSystem.Compartment in candidates:
			if comp.min_row == best_min_row:
				top_tier.append(comp)
		return top_tier
	if target_zone == "bottom_deck":
		var best_max_row: int = candidates[0].max_row
		for comp: FloodSystem.Compartment in candidates:
			best_max_row = maxi(best_max_row, comp.max_row)
		var bottom_tier: Array[FloodSystem.Compartment] = []
		for comp: FloodSystem.Compartment in candidates:
			if comp.max_row == best_max_row:
				bottom_tier.append(comp)
		return bottom_tier
	return candidates.duplicate()


func _clear_applied_effects() -> void:
	if _flood != null:
		for src_id: StringName in _applied_flood_sources:
			_flood.remove_stat_modifiers_by_source(src_id)
		for src_id: StringName in _applied_roof_inflow_sources:
			_flood.remove_exposed_roof_inflow_by_source(src_id)
	_applied_flood_sources.clear()
	_applied_roof_inflow_sources.clear()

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


## 导出版本化纯数据状态快照（只引用卡片 id 与计时数据，不硬拷贝静态表）。
func export_state() -> Dictionary:
	return {
		"version": SNAPSHOT_VERSION,
		"run_seed": _run_seed,
		"current_day": _current_day,
		"forecast_card_id": String(_forecast_card_id),
		"active_card_id": String(_active_card_id),
		"is_active": _is_active,
		"rng_state": _weather_rng.state,
		"chip_runtimes": _chip_runtimes.duplicate(true),
	}


## 从版本化纯数据快照恢复天气预告、生效状态、计时器进度与被动修饰器。
func import_state(data: Dictionary) -> void:
	_clear_applied_effects()
	_chip_runtimes.clear()
	if data.is_empty():
		_forecast_card_id = &""
		_active_card_id = &""
		_is_active = false
		return

	_run_seed = int(data.get("run_seed", _run_seed))
	_current_day = maxi(int(data.get("current_day", 1)), 1)
	var fc_str: String = str(data.get("forecast_card_id", "")).strip_edges()
	var ac_str: String = str(data.get("active_card_id", "")).strip_edges()
	_forecast_card_id = StringName(fc_str) if fc_str != "" else &""
	_active_card_id = StringName(ac_str) if ac_str != "" else &""
	_is_active = bool(data.get("is_active", false))

	_weather_rng = create_domain_rng(_run_seed, _current_day, "weather_night")
	if data.has("rng_state"):
		_weather_rng.state = int(data.get("rng_state", _weather_rng.state))

	var raw_runtimes: Variant = data.get("chip_runtimes", [])
	if raw_runtimes is Array:
		for item_var: Variant in raw_runtimes as Array:
			if item_var is Dictionary:
				_chip_runtimes.append((item_var as Dictionary).duplicate(true))

	if _is_active and _active_card_id != &"" and _registry != null and _registry.has_card(_active_card_id):
		var card: Dictionary = _registry.get_card(_active_card_id)
		var chips: Array = card.get("chips", []) as Array
		for chip_index: int in range(chips.size()):
			var chip_var: Variant = chips[chip_index]
			if chip_var is Dictionary:
				_activate_chip(_active_card_id, chip_index, chip_var as Dictionary, false)
		EventBus.weather_state_changed.emit(true, _active_card_id, card)
	else:
		_is_active = false
		_active_card_id = &""
		EventBus.weather_state_changed.emit(false, &"", {})

	if _forecast_card_id != &"" and _registry != null and _registry.has_card(_forecast_card_id):
		EventBus.weather_forecast_changed.emit(_forecast_card_id, _registry.get_card(_forecast_card_id))
	else:
		EventBus.weather_forecast_changed.emit(&"", {})
