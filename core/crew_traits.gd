class_name CrewTraits
extends RefCounted
## 通用参数化词条芯片执行引擎（零具体角色硬编码、零视图依赖、零随机数）。
##
## 职责边界：
## - 按数据卡 traits 数组中的 `type + 参数` 驱动差异化能力，任意角色卡与自机卡均可自由组合挂载；
## - 本轮支持两类通用可复用参数化芯片：
##   1) `compartment_pump_aura`：同舱生效泵增效光环（严格仅作用于 FloodSystem.is_pump_cell_effective() 唯一生效泵，
##      离开分舱 / 跳闸停电 / 无生效泵时立即移除修饰器，绝不激活同舱超限待机泵）；
##   2) `wading_slip_timer`：100% 确定性深水无垫打滑计时器（零 RNG，仅在夜间移动、水位 >= min_water_pct
##      且脚下非防涉水免疫格时累加；离开深水 / 踩防滑垫或高架平台 / 停下工作时归零；达阈值进入硬直并衔接免疫冷却）。

const TRAIT_COMPARTMENT_PUMP_AURA: String = "compartment_pump_aura"
const TRAIT_WADING_SLIP_TIMER: String = "wading_slip_timer"

const DEFAULT_PUMP_EFFICIENCY_BONUS: float = 0.25
const DEFAULT_SLIP_MIN_WATER_PCT: float = 30.0
const DEFAULT_SLIP_TRIGGER_SEC: float = 3.0
const DEFAULT_SLIP_STUN_SEC: float = 0.6
const DEFAULT_SLIP_COOLDOWN_SEC: float = 4.0

const TIME_EPSILON: float = 0.00001


## 单个角色实体的词条芯片纯数据运行态。
class RuntimeState:
	extends RefCounted

	var owner_id: StringName = &""
	var pump_aura_chips: Array[Dictionary] = []
	var slip_chips: Array[Dictionary] = []
	var active_pump_aura_compartment_id: int = -1
	var active_pump_aura_bonus: float = 0.0
	var night_slip_count: int = 0

	func is_pump_aura_active() -> bool:
		return active_pump_aura_compartment_id >= 0 and absf(active_pump_aura_bonus) > TIME_EPSILON

	func is_slip_stunned() -> bool:
		return get_slip_stun_remaining() > TIME_EPSILON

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

	return normalized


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
		match trait_type:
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
	if runtime == null or runtime.slip_chips.is_empty() or dt <= 0.0:
		return maxf(dt, 0.0)
	var max_stun: float = runtime.get_slip_stun_remaining()
	if max_stun <= TIME_EPSILON:
		return dt

	var stun_used: float = minf(dt, max_stun)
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

	return maxf(dt - stun_used, 0.0)


## 角色处于静止/作业态（待命、修补、舀水、合闸）时：深水奔跑计时器安全归零，免疫冷却照常流逝。
static func step_stationary_time(runtime: RuntimeState, dt: float) -> void:
	if runtime == null or runtime.slip_chips.is_empty():
		return
	for chip: Dictionary in runtime.slip_chips:
		chip["wet_run_timer"] = 0.0
		if dt > 0.0:
			var cur_cd: float = float(chip.get("cooldown_remaining", 0.0))
			if cur_cd > 0.0:
				var next_cd: float = cur_cd - dt
				chip["cooldown_remaining"] = 0.0 if next_cd <= TIME_EPSILON else next_cd


## 角色跨格踏入新格瞬间：若新格具备防涉水免疫或水位低于阈值，立即清零深水奔跑计时器。
static func reset_wet_run_if_safe(runtime: RuntimeState, cell: Vector2i, flood: FloodSystem) -> void:
	if runtime == null or runtime.slip_chips.is_empty() or flood == null:
		return
	var immune: bool = flood.is_flood_immune(cell)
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
static func step_moving_segment(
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
