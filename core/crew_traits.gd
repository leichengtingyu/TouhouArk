class_name CrewTraits
extends RefCounted
## 通用参数化词条芯片执行引擎（零具体角色硬编码、零视图依赖、零随机数）。
##
## 职责边界：
## - 按数据卡 traits 数组中的 `type + 参数` 驱动差异化能力，任意角色卡与自机卡均可自由组合挂载；
## - 光环按舱迁移，打滑和连修按模拟秒推进，危急爆发与护电专精按实际作业求值。
##   1) `compartment_pump_aura`：同舱生效泵增效光环（严格仅作用于 FloodSystem.is_pump_cell_effective() 唯一生效泵，
##      离开分舱 / 跳闸停电 / 无生效泵时立即移除修饰器，绝不激活同舱超限待机泵）；
##   2) `wading_slip_timer`：100% 确定性深水无垫打滑计时器（零 RNG，仅在夜间移动、水位 >= min_water_pct
##      且脚下非防涉水免疫格时累加；离开深水 / 踩防滑垫或高架平台 / 停下工作时归零；达阈值进入硬直并衔接免疫冷却）。

const TRAIT_COMPARTMENT_PUMP_AURA: String = "compartment_pump_aura"
const TRAIT_WADING_SLIP_TIMER: String = "wading_slip_timer"
const TRAIT_COMPARTMENT_STAT_AURA: String = "compartment_stat_aura"
const TRAIT_FLOOD_WADE_IMMUNITY: String = "flood_wade_immunity"
const STREAK := "repair_streak_haste"
const SURGE := "crisis_surge"
const GUARDIAN := "power_guardian"
const TRAIT_DRY_WORK_BONUS: String = "dry_work_bonus"
const TRAIT_WATER_PHOBIA_SLOW: String = "water_phobia_slow"

const DEFAULT_PUMP_EFFICIENCY_BONUS: float = 0.25
const DEFAULT_SLIP_MIN_WATER_PCT: float = 30.0
const DEFAULT_SLIP_TRIGGER_SEC: float = 3.0
const DEFAULT_SLIP_STUN_SEC: float = 0.6
const DEFAULT_SLIP_COOLDOWN_SEC: float = 4.0

const TIME_EPSILON: float = 0.00001

## 第 24a 棒：工作与移速乘区封顶护栏（修/舀/移统一口径）。
const WORK_RATE_MIN: float = 0.25
const WORK_RATE_MAX: float = 1.85
const MOVE_SPEED_MIN: float = 0.25
const MOVE_SPEED_MAX: float = 1.85


## 单个角色实体的词条芯片纯数据运行态。
class RuntimeState:
	extends RefCounted

	var streaks: Array[Dictionary] = []
	var surges: Array[Dictionary] = []
	var work := ModifierStack.new()
	var owner_id: StringName = &""
	var pump_aura_chips: Array[Dictionary] = []
	var slip_chips: Array[Dictionary] = []
	var stat_aura_chips: Array[Dictionary] = []
	var dry_work_chips: Array[Dictionary] = []
	var water_phobia_chips: Array[Dictionary] = []
	var has_wade_immunity: bool = false
	var is_water_phobia_active: bool = false
	var active_pump_aura_compartment_id: int = -1
	var active_pump_aura_bonus: float = 0.0
	var active_stat_aura_compartment_id: int = -1
	var night_slip_count: int = 0
	## 寒潮确定性湿滑独立计时器（与角色自身深水打滑互不破坏）。
	var cold_slip_timer: float = 0.0
	var cold_stun_remaining: float = 0.0
	var cold_cooldown_remaining: float = 0.0
	var cold_cooldown_sec: float = 4.0
	var cold_slip_count: int = 0

	func is_pump_aura_active() -> bool:
		return active_pump_aura_compartment_id >= 0 and absf(active_pump_aura_bonus) > TIME_EPSILON

	func is_slip_stunned() -> bool:
		return get_slip_stun_remaining() > TIME_EPSILON or cold_stun_remaining > TIME_EPSILON

	func is_cold_slip_stunned() -> bool:
		return cold_stun_remaining > TIME_EPSILON

	func get_weather_slip_timer() -> float:
		return cold_slip_timer

	func get_cold_slip_cooldown_remaining() -> float:
		return cold_cooldown_remaining

	func get_slip_stun_remaining() -> float:
		var best: float = 0.0
		for chip: Dictionary in slip_chips:
			best = maxf(best, float(chip.get("stun_remaining", 0.0)))
		return best

	func get_slip_cooldown_remaining() -> float:
		var best: float = 0.0
		for chip: Dictionary in slip_chips:
			best = maxf(best, float(chip.get("cooldown_remaining", 0.0)))
		return best

	func get_wet_run_timer() -> float:
		var best: float = 0.0
		for chip: Dictionary in slip_chips:
			best = maxf(best, float(chip.get("wet_run_timer", 0.0)))
		return best


## 通用 Schema 校验与规范化单条词条配置（供 CrewCardRegistry 与运行态同源复用）。
## 非法条目返回空字典 {}。
static func normalize_trait_entry(raw_entry: Variant) -> Dictionary:
	if raw_entry is String or raw_entry is StringName:
		var raw_type: String = str(raw_entry).strip_edges()
		if raw_type == "":
			return {}
		return normalize_trait_entry({"type": raw_type})

	if not (raw_entry is Dictionary):
		return {}

	var dict: Dictionary = raw_entry as Dictionary
	var trait_type: String = str(dict.get("type", dict.get("id", ""))).strip_edges()
	if trait_type == "":
		return {}

	var merged_params: Dictionary = dict.duplicate(true)
	var nested_params: Variant = dict.get("params", null)
	if nested_params is Dictionary:
		for k: Variant in (nested_params as Dictionary).keys():
			if not merged_params.has(k):
				merged_params[k] = (nested_params as Dictionary)[k]

	var normalized: Dictionary = merged_params
	normalized["type"] = trait_type

	match trait_type:
		STREAK:
			if not _positive(merged_params, ["bonus_per_stack", "max_stacks", "decay_sec"]) or int(merged_params.max_stacks) != merged_params.max_stacks:
				return {}
		SURGE:
			if not _positive(merged_params, ["repair_speed_mult", "bail_speed_mult"]) or not merged_params.get("trigger_on_capsize_crisis") is bool:
				return {}
			if not _is_valid_number(merged_params.get("flood_ratio_threshold")) or merged_params.flood_ratio_threshold < 0 or merged_params.flood_ratio_threshold > 1:
				return {}
		GUARDIAN:
			if not _positive(merged_params, ["reset_speed_mult", "local_trip_threshold_bonus"]):
				return {}
		TRAIT_COMPARTMENT_PUMP_AURA:
			var bonus_val: Variant = merged_params.get("pump_efficiency_bonus", DEFAULT_PUMP_EFFICIENCY_BONUS)
			if not (bonus_val is int or bonus_val is float):
				return {}
			var bonus: float = float(bonus_val)
			if is_nan(bonus) or is_inf(bonus):
				return {}
			normalized["pump_efficiency_bonus"] = clampf(bonus, -0.95, 10.0)
		TRAIT_WADING_SLIP_TIMER:
			if not _is_valid_number(merged_params.get("min_water_pct", DEFAULT_SLIP_MIN_WATER_PCT)) \
				or not _is_valid_number(merged_params.get("trigger_sec", DEFAULT_SLIP_TRIGGER_SEC)) \
				or not _is_valid_number(merged_params.get("stun_sec", DEFAULT_SLIP_STUN_SEC)) \
				or not _is_valid_number(merged_params.get("cooldown_sec", DEFAULT_SLIP_COOLDOWN_SEC)):
				return {}
			normalized["min_water_pct"] = clampf(
				float(merged_params.get("min_water_pct", DEFAULT_SLIP_MIN_WATER_PCT)), 0.0, 100.0
			)
			normalized["trigger_sec"] = maxf(
				float(merged_params.get("trigger_sec", DEFAULT_SLIP_TRIGGER_SEC)), 0.05
			)
			normalized["stun_sec"] = maxf(
				float(merged_params.get("stun_sec", DEFAULT_SLIP_STUN_SEC)), 0.0
			)
			normalized["cooldown_sec"] = maxf(
				float(merged_params.get("cooldown_sec", DEFAULT_SLIP_COOLDOWN_SEC)), 0.0
			)
		TRAIT_COMPARTMENT_STAT_AURA:
			var target_str: String = str(merged_params.get("target", "flood")).strip_edges().to_lower()
			var stat_key_str: String = str(merged_params.get("stat_key", "")).strip_edges()
			var op_str: String = str(merged_params.get("op", "ADD")).strip_edges().to_upper()
			var val_v: Variant = merged_params.get("value", null)
			if target_str != "flood" or stat_key_str == "" or not ["ADD", "MULT", "OVERRIDE"].has(op_str) or not _is_valid_number(val_v):
				return {}
			normalized["target"] = target_str
			normalized["stat_key"] = stat_key_str
			normalized["op"] = op_str
			normalized["value"] = float(val_v)
		TRAIT_FLOOD_WADE_IMMUNITY:
			pass
		TRAIT_DRY_WORK_BONUS:
			var max_w_v: Variant = merged_params.get("max_water_pct", 20.0)
			var bonus_v: Variant = merged_params.get("repair_speed_bonus", 0.20)
			if not _is_valid_number(max_w_v) or not _is_valid_number(bonus_v):
				return {}
			normalized["max_water_pct"] = clampf(float(max_w_v), 0.0, 100.0)
			normalized["repair_speed_bonus"] = float(bonus_v)
		TRAIT_WATER_PHOBIA_SLOW:
			var min_w_v: Variant = merged_params.get("min_water_pct", 25.0)
			var mult_v: Variant = merged_params.get("speed_mult", 0.55)
			if not _is_valid_number(min_w_v) or not _is_valid_number(mult_v):
				return {}
			normalized["min_water_pct"] = clampf(float(min_w_v), 0.0, 100.0)
			normalized["speed_mult"] = clampf(float(mult_v), 0.05, 1.0)
			normalized["force_panic_pose"] = bool(merged_params.get("force_panic_pose", true))

	return normalized


static func _positive(params: Dictionary, keys: Array) -> bool:
	for key in keys:
		if not _is_valid_number(params.get(key)) or params[key] <= 0:
			return false
	return true


static func _is_valid_number(v: Variant) -> bool:
	if not (v is int or v is float):
		return false
	var f: float = float(v)
	return not is_nan(f) and not is_inf(f)


## 按角色卡 traits 数组构建运行时芯片容器。
static func create_runtime(owner_id: StringName, raw_traits: Array) -> RuntimeState:
	var state: RuntimeState = RuntimeState.new()
	state.owner_id = owner_id
	var chip_index: int = 0
	for item_var: Variant in raw_traits:
		var norm: Dictionary = normalize_trait_entry(item_var)
		if norm.is_empty():
			continue
		var trait_type: String = str(norm.get("type", ""))
		var source := StringName("work:%s:%d" % [owner_id, chip_index])
		match trait_type:
			STREAK:
				norm.merge({"source": source, "stacks": 0, "remaining": 0.0}, true)
				state.streaks.append(norm)
			SURGE:
				norm.source = source
				state.surges.append(norm)
			GUARDIAN:
				state.work.set_modifier(source, &"reset", ModifierStack.Op.MULT, norm.reset_speed_mult - 1.0, -1)
				state.stat_aura_chips.append({"source_id": source, "stat_key": FloodSystem.STAT_POWER_TRIP_THRESHOLD_PCT,
					"op": "ADD", "value": norm.local_trip_threshold_bonus})
			TRAIT_COMPARTMENT_PUMP_AURA:
				var src_id: StringName = StringName("crew_pump_aura:%s:%d" % [String(owner_id), chip_index])
				state.pump_aura_chips.append({
					"source_id": src_id,
					"pump_efficiency_bonus": float(norm.get("pump_efficiency_bonus", DEFAULT_PUMP_EFFICIENCY_BONUS)),
				})
			TRAIT_WADING_SLIP_TIMER:
				state.slip_chips.append({
					"min_water_pct": float(norm.get("min_water_pct", DEFAULT_SLIP_MIN_WATER_PCT)),
					"trigger_sec": float(norm.get("trigger_sec", DEFAULT_SLIP_TRIGGER_SEC)),
					"stun_sec": float(norm.get("stun_sec", DEFAULT_SLIP_STUN_SEC)),
					"cooldown_sec": float(norm.get("cooldown_sec", DEFAULT_SLIP_COOLDOWN_SEC)),
					"wet_run_timer": 0.0,
					"stun_remaining": 0.0,
					"cooldown_remaining": 0.0,
				})
			TRAIT_COMPARTMENT_STAT_AURA:
				var stat_src_id: StringName = StringName("crew_stat_aura:%s:%d" % [String(owner_id), chip_index])
				state.stat_aura_chips.append({
					"source_id": stat_src_id,
					"target": str(norm.get("target", "flood")),
					"stat_key": StringName(str(norm.get("stat_key", ""))),
					"op": str(norm.get("op", "ADD")),
					"value": float(norm.get("value", 0.0)),
				})
			TRAIT_FLOOD_WADE_IMMUNITY:
				state.has_wade_immunity = true
			TRAIT_DRY_WORK_BONUS:
				state.dry_work_chips.append({
					"max_water_pct": float(norm.get("max_water_pct", 20.0)),
					"repair_speed_bonus": float(norm.get("repair_speed_bonus", 0.20)),
				})
			TRAIT_WATER_PHOBIA_SLOW:
				state.water_phobia_chips.append({
					"min_water_pct": float(norm.get("min_water_pct", 25.0)),
					"speed_mult": float(norm.get("speed_mult", 0.55)),
					"force_panic_pose": bool(norm.get("force_panic_pose", true)),
				})
		chip_index += 1
	return state


## 同步 `compartment_pump_aura` 光环修饰器：
## 仅当角色处于有效水密分舱、未跳闸停电、且该舱存在唯一生效抽水泵（is_pump_cell_effective == true）时生效；
## 离开分舱、停电或无生效泵时立即移除修饰器，绝不残留或激活冗余待机泵。
static func sync_pump_aura(runtime: RuntimeState, cell: Vector2i, flood: FloodSystem) -> void:
	if runtime == null or runtime.pump_aura_chips.is_empty():
		if runtime != null:
			runtime.active_pump_aura_compartment_id = -1
			runtime.active_pump_aura_bonus = 0.0
		return
	if flood == null:
		runtime.active_pump_aura_compartment_id = -1
		runtime.active_pump_aura_bonus = 0.0
		return

	var comp: FloodSystem.Compartment = flood.get_compartment_at(cell)
	var qualified: bool = false
	if comp != null and not flood.is_power_tripped() and flood.get_compartment_effective_pump_count(comp.id) > 0:
		var eff_cell: Vector2i = flood.get_compartment_effective_pump_cell(comp.id)
		if eff_cell.x >= 0 and flood.is_pump_cell_effective(eff_cell):
			qualified = true

	if not qualified:
		clear_pump_aura(runtime, flood)
		return

	var target_comp_id: int = comp.id
	if runtime.active_pump_aura_compartment_id >= 0 and runtime.active_pump_aura_compartment_id != target_comp_id:
		for chip: Dictionary in runtime.pump_aura_chips:
			flood.remove_compartment_pump_modifier(
				runtime.active_pump_aura_compartment_id,
				chip["source_id"] as StringName
			)

	var total_bonus: float = 0.0
	for chip: Dictionary in runtime.pump_aura_chips:
		var src_id: StringName = chip["source_id"] as StringName
		var bonus: float = float(chip["pump_efficiency_bonus"])
		flood.set_compartment_pump_modifier(target_comp_id, src_id, bonus, -1.0)
		total_bonus += bonus

	runtime.active_pump_aura_compartment_id = target_comp_id
	runtime.active_pump_aura_bonus = total_bonus


## 立即撤销该角色在 FloodSystem 上注册的所有泵增效光环。
static func clear_pump_aura(runtime: RuntimeState, flood: FloodSystem) -> void:
	if runtime == null:
		return
	if flood != null:
		for chip: Dictionary in runtime.pump_aura_chips:
			flood.remove_pump_modifiers_by_source(chip["source_id"] as StringName)
	runtime.active_pump_aura_compartment_id = -1
	runtime.active_pump_aura_bonus = 0.0


## 该同伴当前同时生效的泵效来源里，是否包含 compartment_stat_aura 的 pump_efficiency 条目。
## 严格限定 stat_key == pump_efficiency：leak_inflow_rate / power_trip_threshold_pct 等其他分舱光环一律不参与泵效显示。
static func has_active_stat_pump_efficiency_aura(runtime: RuntimeState) -> bool:
	if runtime == null or runtime.active_stat_aura_compartment_id < 0:
		return false
	for chip: Dictionary in runtime.stat_aura_chips:
		if StringName(str(chip.get("stat_key", ""))) == &"pump_efficiency":
			return true
	return false


## 该同伴当前实际生效的净泵效（仅 pump_efficiency 属性），返回相对基线的净值（如 +0.25 / -0.25 / +0.05）。
## 组合口径与 FloodSystem 分舱泵栈一致：优先 OVERRIDE，否则 ((1 + sum_ADD) * (1 + sum_MULT)) - 1。
## 生效边界严格沿用既有判定：
## - compartment_pump_aura 仅在 sync_pump_aura 判定合格（有效分舱 + 未跳闸 + 有效泵）时 active_pump_aura_bonus 非零；
## - compartment_stat_aura 仅在 sync_stat_aura 已把光环注册到当前分舱（active_stat_aura_compartment_id >= 0）时计入。
## 多条泵效来源同时生效时按净值合并；净值落在 TIME_EPSILON 内视为 0（不显示光环）。
static func get_net_pump_efficiency_delta(runtime: RuntimeState) -> float:
	if runtime == null:
		return 0.0
	var has_source: bool = false
	var sum_add: float = 0.0
	var sum_mult: float = 0.0
	var has_override: bool = false
	var override_value: float = 1.0
	if runtime.is_pump_aura_active():
		has_source = true
		sum_mult += runtime.active_pump_aura_bonus
	if runtime.active_stat_aura_compartment_id >= 0:
		for chip: Dictionary in runtime.stat_aura_chips:
			if StringName(str(chip.get("stat_key", ""))) != &"pump_efficiency":
				continue
			var op_str: String = str(chip.get("op", "ADD")).to_upper()
			var value: float = float(chip.get("value", 0.0))
			if op_str == "OVERRIDE":
				has_override = true
				override_value = value
			elif op_str == "MULT":
				sum_mult += value
			else:
				sum_add += value
			has_source = true
	if not has_source:
		return 0.0
	var multiplier: float = override_value if has_override else ((1.0 + sum_add) * (1.0 + sum_mult))
	var delta: float = multiplier - 1.0
	return 0.0 if absf(delta) <= TIME_EPSILON else delta


## 当前泵效光环的展示样式：none / legacy_positive（仅原 compartment_pump_aura 正增益，完全保留荷取青色反馈）/
## positive_gold（含 pump_efficiency 分舱光环的净正泵效：青色底边 + 浅金点缀）/ negative（净负泵效：暗青底 + 琥珀橙边）。
static func get_pump_efficiency_aura_style(runtime: RuntimeState) -> StringName:
	var delta: float = get_net_pump_efficiency_delta(runtime)
	if absf(delta) <= TIME_EPSILON:
		return &"none"
	if delta < 0.0:
		return &"negative"
	if has_active_stat_pump_efficiency_aura(runtime):
		return &"positive_gold"
	return &"legacy_positive"


## 进入新夜晚（或新白昼清场）时清零打滑计数与计时器。
static func reset_for_new_night(runtime: RuntimeState) -> void:
	if runtime == null:
		return
	runtime.night_slip_count = 0
	clear_transient_slip_state(runtime)


## 离开夜晚时清空瞬态计时/硬直/冷却（保留当夜 night_slip_count 供 SUMMARY 战报读取）。
static func clear_transient_slip_state(runtime: RuntimeState) -> void:
	if runtime == null:
		return
	for chip: Dictionary in runtime.slip_chips:
		chip["wet_run_timer"] = 0.0
		chip["stun_remaining"] = 0.0
		chip["cooldown_remaining"] = 0.0


## 若角色当前处于打滑硬直中，先消耗硬直时长（硬直期间暂停移动与一切交互推进），
## 硬直归零瞬间自动转入 cooldown_sec 免疫冷却；返回本帧扣除硬直后剩余的可用时间（>= 0）。
static func consume_stun_time(runtime: RuntimeState, dt: float) -> float:
	if runtime == null or dt <= 0.0:
		return maxf(dt, 0.0)
	var remaining: float = dt
	if runtime.cold_stun_remaining > TIME_EPSILON:
		var cold_used: float = minf(remaining, runtime.cold_stun_remaining)
		runtime.cold_stun_remaining -= cold_used
		remaining -= cold_used
		if runtime.cold_stun_remaining <= TIME_EPSILON:
			runtime.cold_stun_remaining = 0.0
			runtime.cold_slip_timer = 0.0
			runtime.cold_cooldown_remaining = runtime.cold_cooldown_sec
	if remaining <= TIME_EPSILON or runtime.slip_chips.is_empty():
		return maxf(remaining, 0.0)
	var max_stun: float = runtime.get_slip_stun_remaining()
	if max_stun <= TIME_EPSILON:
		return remaining

	var stun_used: float = minf(remaining, max_stun)
	for chip: Dictionary in runtime.slip_chips:
		var cur_stun: float = float(chip.get("stun_remaining", 0.0))
		if cur_stun <= 0.0:
			continue
		chip["wet_run_timer"] = 0.0
		var next_stun: float = cur_stun - stun_used
		if next_stun <= TIME_EPSILON:
			chip["stun_remaining"] = 0.0
			chip["cooldown_remaining"] = float(chip.get("cooldown_sec", DEFAULT_SLIP_COOLDOWN_SEC))
		else:
			chip["stun_remaining"] = next_stun

	return maxf(remaining - stun_used, 0.0)


## 角色处于静止/作业态（待命、修补、舀水、合闸）时：深水奔跑计时器安全归零，免疫冷却照常流逝。
static func step_stationary_time(runtime: RuntimeState, dt: float) -> void:
	if runtime == null:
		return
	for chip: Dictionary in runtime.slip_chips:
		chip["wet_run_timer"] = 0.0
		if dt > 0.0:
			var cur_cd: float = float(chip.get("cooldown_remaining", 0.0))
			if cur_cd > 0.0:
				var next_cd: float = cur_cd - dt
				chip["cooldown_remaining"] = 0.0 if next_cd <= TIME_EPSILON else next_cd
	runtime.cold_slip_timer = 0.0
	if dt > 0.0 and runtime.cold_cooldown_remaining > 0.0:
		var next_cold_cd: float = runtime.cold_cooldown_remaining - dt
		runtime.cold_cooldown_remaining = 0.0 if next_cold_cd <= TIME_EPSILON else next_cold_cd


## 角色跨格踏入新格瞬间：若新格具备防涉水免疫或水位低于阈值，立即清零深水奔跑计时器。
static func reset_wet_run_if_safe(runtime: RuntimeState, cell: Vector2i, flood: FloodSystem) -> void:
	if runtime == null or runtime.slip_chips.is_empty() or flood == null:
		return
	var immune: bool = flood.is_flood_immune(cell)
	if immune:
		runtime.cold_slip_timer = 0.0
	var water_pct: float = flood.get_level_at(cell)
	for chip: Dictionary in runtime.slip_chips:
		var min_water: float = float(chip.get("min_water_pct", DEFAULT_SLIP_MIN_WATER_PCT))
		if immune or water_pct + TIME_EPSILON < min_water:
			chip["wet_run_timer"] = 0.0


## 角色在夜间沿 cell 移动一段时长 seg_dt 时推进确定性深水打滑判定：
## - 若脚下具备防涉水免疫（FloodSystem.is_flood_immune：防滑垫 mat_2x1 或高架 PLATFORM）或水位 < min_water_pct，
##   计时器立即安全归零；
## - 若在免疫冷却期内，冷却正常递减且不暗中累加 wet_run_timer；
## - 若在本段移动中途达到 trigger_sec，精准切分出滑倒前的真实移动时长 move_dt 并立刻进入硬直，
##   剩余 leftover_dt 交由调用方计入硬直消耗。
## 寒潮确定性湿滑（可选的 weather_slip_cfg 由 WeatherSystem.get_cold_deck_slip_config() 提供）：
## - 免疫角色或踩防滑垫/高架平台/涉水免疫格：完全免疫且寒潮计时清零；
## - 否则水位 >= min_water_pct 或（outer_edge_always_wet 且外缘舱格）时累计移动时长，达 trigger_sec 短滑步并进冷却；
## - 与角色自身深水打滑互不破坏；缺省空参数时行为与原版逐位一致。
static func step_moving_segment(
	runtime: RuntimeState,
	seg_dt: float,
	cell: Vector2i,
	flood: FloodSystem,
	weather_slip_cfg: Dictionary = {}
) -> Dictionary:
	if runtime == null or flood == null or seg_dt <= 0.0:
		return {
			"move_dt": maxf(seg_dt, 0.0), "slipped": false, "slips_added": 0,
			"leftover_dt": 0.0, "cold_slipped": false, "cold_slips_added": 0,
		}
	var cold_active: bool = bool(weather_slip_cfg.get("active", false)) and float(weather_slip_cfg.get("trigger_sec", 0.0)) > 0.0
	if not cold_active:
		return _step_own_slip(runtime, seg_dt, cell, flood)

	var immune: bool = flood.is_flood_immune(cell)
	var water_pct: float = flood.get_level_at(cell)
	var min_water: float = float(weather_slip_cfg.get("min_water_pct", 20.0))
	var outer_always: bool = bool(weather_slip_cfg.get("outer_edge_always_wet", false))
	var cold_immune: bool = immune or runtime.has_wade_immunity
	var cold_wet: bool = (not cold_immune) and (water_pct + TIME_EPSILON >= min_water or (outer_always and flood.is_outer_edge_cell(cell)))
	if not cold_wet:
		runtime.cold_slip_timer = 0.0
	var cold_trigger_time: float = -1.0
	if cold_wet and runtime.cold_stun_remaining <= TIME_EPSILON:
		var trig: float = maxf(float(weather_slip_cfg.get("trigger_sec", 3.0)), TIME_EPSILON)
		var cd: float = runtime.cold_cooldown_remaining
		if cd > TIME_EPSILON:
			var post_cd: float = maxf(seg_dt - cd, 0.0)
			if post_cd + TIME_EPSILON >= trig:
				cold_trigger_time = clampf(cd + trig, 0.0, seg_dt)
		else:
			var needed: float = maxf(trig - runtime.cold_slip_timer, 0.0)
			if seg_dt + TIME_EPSILON >= needed:
				cold_trigger_time = clampf(needed, 0.0, seg_dt)

	var own_t: float = -1.0
	if not runtime.slip_chips.is_empty():
		own_t = _preview_own_slip_time(runtime, seg_dt, cell, flood)

	if cold_trigger_time >= 0.0 and (own_t < 0.0 or cold_trigger_time < own_t - TIME_EPSILON):
		var move_dt: float = cold_trigger_time
		if not runtime.slip_chips.is_empty():
			_step_own_slip(runtime, move_dt, cell, flood)
		_advance_cold_timer(runtime, move_dt, cold_wet, weather_slip_cfg)
		var stun: float = maxf(float(weather_slip_cfg.get("stun_sec", 0.5)), 0.0)
		runtime.cold_stun_remaining = stun
		runtime.cold_slip_timer = 0.0
		runtime.cold_cooldown_sec = maxf(float(weather_slip_cfg.get("cooldown_sec", 4.0)), 0.0)
		runtime.cold_slip_count += 1
		if stun <= TIME_EPSILON:
			runtime.cold_cooldown_remaining = runtime.cold_cooldown_sec
		return {
			"move_dt": move_dt, "slipped": true, "slips_added": 1,
			"leftover_dt": maxf(seg_dt - move_dt, 0.0),
			"cold_slipped": true, "cold_slips_added": 1,
		}

	var own_res: Dictionary = _step_own_slip(runtime, seg_dt, cell, flood)
	var moved_dt: float = seg_dt
	if bool(own_res.get("slipped", false)):
		moved_dt = float(own_res.get("move_dt", seg_dt))
	_advance_cold_timer(runtime, moved_dt, cold_wet, weather_slip_cfg)
	own_res["cold_slipped"] = false
	own_res["cold_slips_added"] = 0
	return own_res


static func _advance_cold_timer(runtime: RuntimeState, dt: float, cold_wet: bool, _cfg: Dictionary) -> void:
	if runtime == null or dt <= 0.0:
		return
	var cd: float = runtime.cold_cooldown_remaining
	if cd > TIME_EPSILON:
		if dt < cd - TIME_EPSILON:
			runtime.cold_cooldown_remaining = cd - dt
			if not cold_wet:
				runtime.cold_slip_timer = 0.0
			return
		var after_cd: float = maxf(dt - cd, 0.0)
		runtime.cold_cooldown_remaining = 0.0
		runtime.cold_slip_timer = after_cd if cold_wet else 0.0
	else:
		runtime.cold_cooldown_remaining = 0.0
		if cold_wet:
			runtime.cold_slip_timer += dt
		else:
			runtime.cold_slip_timer = 0.0


static func _preview_own_slip_time(runtime: RuntimeState, seg_dt: float, cell: Vector2i, flood: FloodSystem) -> float:
	if runtime == null or runtime.slip_chips.is_empty() or flood == null or seg_dt <= 0.0:
		return -1.0
	var immune: bool = flood.is_flood_immune(cell)
	var water_pct: float = flood.get_level_at(cell)
	var earliest: float = -1.0
	for chip: Dictionary in runtime.slip_chips:
		var min_water: float = float(chip.get("min_water_pct", DEFAULT_SLIP_MIN_WATER_PCT))
		if immune or water_pct + TIME_EPSILON < min_water:
			continue
		var cd: float = float(chip.get("cooldown_remaining", 0.0))
		if seg_dt <= cd + TIME_EPSILON and cd > TIME_EPSILON:
			continue
		var post_cd_dt: float = maxf(seg_dt - cd, 0.0)
		var base_timer: float = float(chip.get("wet_run_timer", 0.0)) if cd <= TIME_EPSILON else 0.0
		var trigger_sec: float = float(chip.get("trigger_sec", DEFAULT_SLIP_TRIGGER_SEC))
		var needed: float = maxf(trigger_sec - base_timer, 0.0)
		if post_cd_dt + TIME_EPSILON >= needed:
			var t_slip: float = clampf(cd + needed, 0.0, seg_dt)
			if earliest < 0.0 or t_slip < earliest:
				earliest = t_slip
	return earliest


static func _step_own_slip(
	runtime: RuntimeState,
	seg_dt: float,
	cell: Vector2i,
	flood: FloodSystem
) -> Dictionary:
	if runtime == null or runtime.slip_chips.is_empty() or flood == null or seg_dt <= 0.0:
		return {
			"move_dt": maxf(seg_dt, 0.0),
			"slipped": false,
			"slips_added": 0,
			"leftover_dt": 0.0,
		}

	var immune: bool = flood.is_flood_immune(cell)
	var water_pct: float = flood.get_level_at(cell)

	var will_slip: bool = false
	var earliest_t_slip: float = seg_dt
	for chip: Dictionary in runtime.slip_chips:
		var min_water: float = float(chip.get("min_water_pct", DEFAULT_SLIP_MIN_WATER_PCT))
		var wet_unprotected: bool = (not immune) and (water_pct + TIME_EPSILON >= min_water)
		if not wet_unprotected:
			continue
		var cd: float = float(chip.get("cooldown_remaining", 0.0))
		if seg_dt <= cd + TIME_EPSILON and cd > TIME_EPSILON:
			continue
		var post_cd_dt: float = maxf(seg_dt - cd, 0.0)
		var base_timer: float = float(chip.get("wet_run_timer", 0.0)) if cd <= TIME_EPSILON else 0.0
		var trigger_sec: float = float(chip.get("trigger_sec", DEFAULT_SLIP_TRIGGER_SEC))
		var needed: float = maxf(trigger_sec - base_timer, 0.0)
		if post_cd_dt + TIME_EPSILON >= needed:
			var t_slip: float = clampf(cd + needed, 0.0, seg_dt)
			if not will_slip or t_slip < earliest_t_slip:
				will_slip = true
				earliest_t_slip = t_slip

	if not will_slip:
		for chip: Dictionary in runtime.slip_chips:
			var min_water: float = float(chip.get("min_water_pct", DEFAULT_SLIP_MIN_WATER_PCT))
			var wet_unprotected: bool = (not immune) and (water_pct + TIME_EPSILON >= min_water)
			var cd: float = float(chip.get("cooldown_remaining", 0.0))
			if cd > TIME_EPSILON:
				if seg_dt < cd - TIME_EPSILON:
					chip["cooldown_remaining"] = cd - seg_dt
					chip["wet_run_timer"] = 0.0
				else:
					var after_cd: float = maxf(seg_dt - cd, 0.0)
					chip["cooldown_remaining"] = 0.0
					chip["wet_run_timer"] = after_cd if wet_unprotected else 0.0
			else:
				chip["cooldown_remaining"] = 0.0
				chip["wet_run_timer"] = (float(chip.get("wet_run_timer", 0.0)) + seg_dt) if wet_unprotected else 0.0
		return {
			"move_dt": seg_dt,
			"slipped": false,
			"slips_added": 0,
			"leftover_dt": 0.0,
		}

	var move_dt: float = earliest_t_slip
	var slips_added: int = 0
	for chip: Dictionary in runtime.slip_chips:
		var min_water: float = float(chip.get("min_water_pct", DEFAULT_SLIP_MIN_WATER_PCT))
		var wet_unprotected: bool = (not immune) and (water_pct + TIME_EPSILON >= min_water)
		var cd: float = float(chip.get("cooldown_remaining", 0.0))
		var after_cd: float = maxf(move_dt - cd, 0.0)
		var next_cd: float = maxf(cd - move_dt, 0.0)
		if next_cd <= TIME_EPSILON:
			next_cd = 0.0
		chip["cooldown_remaining"] = next_cd

		if not wet_unprotected:
			chip["wet_run_timer"] = 0.0
		elif next_cd <= 0.0:
			var base_timer: float = float(chip.get("wet_run_timer", 0.0)) if cd <= TIME_EPSILON else 0.0
			var next_timer: float = base_timer + after_cd
			var trigger_sec: float = float(chip.get("trigger_sec", DEFAULT_SLIP_TRIGGER_SEC))
			if next_timer + TIME_EPSILON >= trigger_sec:
				chip["wet_run_timer"] = 0.0
				var stun_dur: float = float(chip.get("stun_sec", DEFAULT_SLIP_STUN_SEC))
				if stun_dur > TIME_EPSILON:
					chip["stun_remaining"] = stun_dur
				else:
					chip["stun_remaining"] = 0.0
					chip["cooldown_remaining"] = float(chip.get("cooldown_sec", DEFAULT_SLIP_COOLDOWN_SEC))
				slips_added += 1
			else:
				chip["wet_run_timer"] = next_timer
		else:
			chip["wet_run_timer"] = 0.0

	runtime.night_slip_count += slips_added
	return {
		"move_dt": move_dt,
		"slipped": slips_added > 0,
		"slips_added": slips_added,
		"leftover_dt": maxf(seg_dt - move_dt, 0.0),
	}


## 同步 `compartment_stat_aura` 通用分舱光环修饰器：随角色所在分舱迁移，离舱或离船立即清理。
static func sync_stat_aura(runtime: RuntimeState, cell: Vector2i, flood: FloodSystem) -> void:
	if runtime == null or runtime.stat_aura_chips.is_empty():
		if runtime != null:
			runtime.active_stat_aura_compartment_id = -1
		return
	if flood == null:
		clear_stat_aura(runtime, flood)
		return
	var comp: FloodSystem.Compartment = flood.get_compartment_at(cell)
	if comp == null:
		clear_stat_aura(runtime, flood)
		return
	var target_comp_id: int = comp.id
	if runtime.active_stat_aura_compartment_id >= 0 and runtime.active_stat_aura_compartment_id != target_comp_id:
		for chip: Dictionary in runtime.stat_aura_chips:
			flood.remove_compartment_stat_modifiers_by_source(chip["source_id"] as StringName)
	for chip: Dictionary in runtime.stat_aura_chips:
		var src_id: StringName = chip["source_id"] as StringName
		var stat_key: StringName = chip["stat_key"] as StringName
		var op_str: String = str(chip.get("op", "ADD")).to_upper()
		var op: int = ModifierStack.Op.MULT if op_str == "MULT" else (ModifierStack.Op.OVERRIDE if op_str == "OVERRIDE" else ModifierStack.Op.ADD)
		var value: float = float(chip.get("value", 0.0))
		flood.set_compartment_stat_modifier(target_comp_id, src_id, stat_key, op, value, -1.0)
	runtime.active_stat_aura_compartment_id = target_comp_id


## 立即撤销该角色在 FloodSystem 上注册的所有通用分舱属性光环。
static func clear_stat_aura(runtime: RuntimeState, flood: FloodSystem) -> void:
	if runtime == null:
		return
	if flood != null:
		for chip: Dictionary in runtime.stat_aura_chips:
			flood.remove_compartment_stat_modifiers_by_source(chip["source_id"] as StringName)
	runtime.active_stat_aura_compartment_id = -1


## 求值 `dry_work_bonus`：当所在分舱水位 < max_water_pct 时叠加修补速度加成。
static func get_dry_work_repair_bonus(runtime: RuntimeState, cell: Vector2i, flood: FloodSystem) -> float:
	if runtime == null or runtime.dry_work_chips.is_empty() or flood == null:
		return 0.0
	var water_pct: float = flood.get_level_at(cell)
	var bonus: float = 0.0
	for chip: Dictionary in runtime.dry_work_chips:
		if water_pct + TIME_EPSILON < float(chip.get("max_water_pct", 20.0)):
			bonus += float(chip.get("repair_speed_bonus", 0.0))
	return bonus


## 求值 `water_phobia_slow`：水位 >= min_water_pct 且无防滑垫/高架平台时降速并置位惊恐姿势标记。
static func evaluate_water_phobia(runtime: RuntimeState, cell: Vector2i, flood: FloodSystem) -> float:
	if runtime == null:
		return 1.0
	if runtime.water_phobia_chips.is_empty() or flood == null:
		runtime.is_water_phobia_active = false
		return 1.0
	var immune: bool = flood.is_flood_immune(cell)
	if immune:
		runtime.is_water_phobia_active = false
		return 1.0
	var water_pct: float = flood.get_level_at(cell)
	var mult: float = 1.0
	var panic_pose: bool = false
	for chip: Dictionary in runtime.water_phobia_chips:
		if water_pct + TIME_EPSILON >= float(chip.get("min_water_pct", 25.0)):
			mult *= float(chip.get("speed_mult", 0.55))
			if bool(chip.get("force_panic_pose", true)):
				panic_pose = true
	runtime.is_water_phobia_active = panic_pose
	return mult


static func complete_work(runtime: RuntimeState) -> void:
	if runtime == null:
		return
	for chip in runtime.streaks:
		chip.stacks = mini(chip.stacks + 1, chip.max_stacks)
		chip.remaining = chip.decay_sec
		_sync_streak(runtime, chip)


static func tick_streak(runtime: RuntimeState, dt: float) -> void:
	if runtime == null or dt <= 0:
		return
	for chip in runtime.streaks:
		if chip.stacks > 0:
			chip.remaining = maxf(0, chip.remaining - dt)
			if chip.remaining <= TIME_EPSILON:
				chip.stacks = 0
				_sync_streak(runtime, chip)


static func _sync_streak(runtime: RuntimeState, chip: Dictionary) -> void:
	if chip.stacks > 0:
		runtime.work.set_modifier(chip.source, &"repair", ModifierStack.Op.MULT, chip.stacks * chip.bonus_per_stack, -1)
	else:
		runtime.work.remove_source(chip.source)


static func export_streaks(runtime: RuntimeState) -> Array:
	if runtime == null:
		return []
	return runtime.streaks.map(func(chip: Dictionary) -> Array: return [chip.stacks, chip.remaining])


static func restore_streaks(runtime: RuntimeState, saved: Array) -> void:
	if runtime == null:
		return
	for i in runtime.streaks.size():
		var chip := runtime.streaks[i]
		var row: Array = saved[i] if i < saved.size() and saved[i] is Array and saved[i].size() == 2 else [0, 0]
		chip.remaining = clampf(float(row[1]), 0, chip.decay_sec)
		chip.stacks = clampi(int(row[0]), 0, chip.max_stacks) if chip.remaining > 0 else 0
		_sync_streak(runtime, chip)


# 每次作业按当前水位和倾覆判定求值，不缓存跨舱、跨帧的危机状态。
static func work_rate(runtime: RuntimeState, cell: Vector2i, flood: FloodSystem, action: StringName, base: float) -> float:
	if runtime != null:
		for chip in runtime.surges:
			var active: bool = flood != null and flood.get_level_at(cell) / 100.0 >= chip.flood_ratio_threshold
			if not active and chip.trigger_on_capsize_crisis and flood != null and flood.capsize_crisis.is_valid():
				active = flood.capsize_crisis.call()
			if active:
				runtime.work.set_modifier(chip.source, &"repair", ModifierStack.Op.MULT, chip.repair_speed_mult - 1.0, -1)
				runtime.work.set_modifier(chip.source, &"bail", ModifierStack.Op.MULT, chip.bail_speed_mult - 1.0, -1)
			else:
				runtime.work.remove_source(chip.source)
		base = runtime.work.evaluate(base, action)
	var rate := flood.local_stat(cell, "crew.%s_speed" % action, base) if flood != null else base
	return clamp_work_rate(rate)


static func move_speed(cell: Vector2i, flood: FloodSystem, speed: float, base_speed: float) -> float:
	var raw := flood.local_stat(cell, "crew.move_speed", speed) if flood != null else speed
	if base_speed <= TIME_EPSILON:
		return 0.0
	return clamp_move_speed_mult(raw / base_speed) * base_speed


## 纯只读辅助：将任意工作倍率钳制到 [0.25, 1.85]（账本与运行共用口径）。
static func clamp_work_rate(v: float) -> float:
	if not is_finite(v):
		return 1.0
	return clampf(v, WORK_RATE_MIN, WORK_RATE_MAX)


## 纯只读辅助：将任意移速倍率钳制到 [0.25, 1.85]。
static func clamp_move_speed_mult(v: float) -> float:
	if not is_finite(v):
		return 1.0
	return clampf(v, MOVE_SPEED_MIN, MOVE_SPEED_MAX)


static func reset_seconds(runtime: RuntimeState, cell: Vector2i, flood: FloodSystem, base: float) -> float:
	var speed := runtime.work.evaluate(1.0, &"reset") if runtime != null else 1.0
	var raw: float = flood.local_stat(cell, "crew.reset_seconds", base) if flood != null else base
	# 把耗时修饰换算为相对基准的速度，并保留实际合闸操作的 0.5 秒下限。
	var effective_speed := speed * base / maxf(raw, TIME_EPSILON)
	return maxf(base / clampf(effective_speed, 0.25, 3.0), 0.5)
