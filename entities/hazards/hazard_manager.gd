
class_name HazardManager
extends Node2D

const HullReach = preload("res://core/hull_reachability.gd")
## 危机系统：NIGHT 阶段按配置间隔生成危机，驱动修复进度、爆发判定与夜间战报。
##
## 职责边界：
## - 参数全部来自 m1_config.json 的 "crisis" 段。
## - 生成位置必须合法：破洞漏水刷在可行走地面格（且玩家够得着），
##   撞窗威胁刷在左右最外圈的舷窗格；场上数量有上限，不与已有危机重叠。
## - 玩家只通过 repair_near() 参与救火，不直接接触危机节点内部。
## - 爆发判定对所有危机类型一视同仁：超时未修 → 扣 1 点船体 → 危机结算；
##   左右上下 4 扇舷窗与地面漏水走的是同一条超时分支。
## - 爆发判定对所有危机类型一视同仁：超时未修 → 扣 1 点船体 → 危机结算。
##   左右上下 4 扇舷窗与地面漏水走的是同一条超时分支。

const OUTCOME_REPAIRED: StringName = &"repaired"
const OUTCOME_BREACHED: StringName = &"breached"
## 第 6B 棒：船体受击管线的通用 stat_key（由共享修饰器栈求值，禁止硬编码角色/家具 ID）。
const STAT_HULL_EVADE_CHANCE: StringName = &"hull_damage_evade_chance"
const STAT_HULL_EVADE_SCRAP_BONUS: StringName = &"hull_damage_evade_scrap_bonus"
const STAT_HULL_DAILY_FIRST_MULT: StringName = &"hull_daily_first_damage_mult"
const STAT_HULL_DAMAGE_TAKEN_MULT: StringName = &"hull_damage_taken_mult"
## 欧皇闪避独立随机流默认种子（与危机生成 RNG 彻底隔离）。
const EVADE_RNG_SEED: int = 0x45564144
const EVADE_CHANCE_CAP: float = 0.60
const MITIGATION_EPSILON: float = 1e-6
## 交互半径（切比雪夫距离）：同格或相邻格。
const REACH_RADIUS: int = 1
## 动态压力曲线安全下限与默认参数（缺失 dynamic_difficulty 配置时使用）。
const MIN_EFFECTIVE_SPAWN_INTERVAL_SEC: float = 1.3
const DEFAULT_BASELINE_DECK_CELLS: int = 8
const DEFAULT_DAY_RATE_BONUS_PER_DAY: float = 0.06
const DEFAULT_DECK_RATE_BONUS_PER_EXTRA_CELL: float = 0.015
const DEFAULT_COMPANION_RATE_BONUSES: Array[float] = [0.0, 0.45, 0.65, 0.85, 1.00]
const DEFAULT_COMPANION_EXTRA_TAIL_BONUS: float = 0.15
const DEFAULT_COMPANION_CONCURRENT_STEP: int = 2
const DEFAULT_DECK_CONCURRENT_EXTRA_CELLS_STEP: int = 18
const DEFAULT_DAY_CONCURRENT_STEP: int = 4
const DEFAULT_MAX_RATE_MULTIPLIER: float = 2.6
const DEFAULT_MAX_CONCURRENT_CAP: int = 7
const FINALE_ENDLESS_MAX_CONCURRENT_CAP: int = 8

var _grid: GridModel = null
var _base_spawn_interval: float = 6.0
var _base_max_active: int = 4
var _base_repair_seconds: float = 3.0
var _base_breach_seconds: float = 25.0
var _spawn_interval: float = 6.0
var _max_active: int = 4
var _repair_seconds: float = 3.0
var _breach_seconds: float = 25.0
var _hull_max: int = 3
## 分域确定性 RNG（禁止裸调全局随机函数）与天气/系统修饰器栈。
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _stat_modifiers: ModifierStack = ModifierStack.new()
var _target_biases: Array[Dictionary] = []
var _compound_spawn_rate_mult: float = 1.0
## —— 第 6B 棒：跨系统共享修饰器栈 / 船体受击管线状态 ——
## 与 FloodSystem.get_stat_modifier_stack() 共享的同一引用（羁绊/家具通用修饰器），
## 与上方危机专用 _stat_modifiers 职责分离。
var _shared_modifiers: ModifierStack = null
## 闪避奖励入账目标（由沙盒/独立测试组装入口注入）。
var _economy: ScrapEconomy = null
## 减伤/易伤积蓄池（跨日保留；正数吸收伤害，负数追加伤害）。
var _mitigation_bank: float = 0.0
## 每日首次受击保护是否已消耗（仅在真实进入新 Phase.DAY 时清零，读档不得清零）。
var _daily_first_damage_used: bool = false
## 独立播种的欧皇闪避随机流（严禁复用危机生成 _rng）。
var _evade_rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 本次黎明是否已发生有效泡水实伤（供 _end_night 决定是否跳过过夜回血）。
var _dawn_flood_real_damage: bool = false

## —— M2 Step 4a 复合亚线性动态夜间压力配置 ——
var _dd_enabled: bool = true
var _dd_baseline_deck_cells: int = DEFAULT_BASELINE_DECK_CELLS
var _dd_day_rate_bonus_per_day: float = DEFAULT_DAY_RATE_BONUS_PER_DAY
var _dd_deck_rate_bonus_per_extra_cell: float = DEFAULT_DECK_RATE_BONUS_PER_EXTRA_CELL
var _dd_companion_rate_bonuses: Array[float] = DEFAULT_COMPANION_RATE_BONUSES.duplicate()
var _dd_companion_concurrent_step: int = DEFAULT_COMPANION_CONCURRENT_STEP
var _dd_deck_concurrent_extra_cells_step: int = DEFAULT_DECK_CONCURRENT_EXTRA_CELLS_STEP
var _dd_day_concurrent_step: int = DEFAULT_DAY_CONCURRENT_STEP
var _dd_max_rate_multiplier: float = DEFAULT_MAX_RATE_MULTIPLIER
var _dd_max_concurrent_cap: int = DEFAULT_MAX_CONCURRENT_CAP
var _night_day: int = 1
var _night_deck_cell_count: float = float(DEFAULT_BASELINE_DECK_CELLS)
var _night_companion_count: int = 0
var _current_pressure_profile: Dictionary = {}

var _active: Array[Interactable] = []
var _ages: Dictionary = {}
var _spawn_timer: float = 0.0
## 泄漏 / 撞窗的轮换计数（只由 spawn_once() 推进）。
var _spawn_index: int = 0
## 危机节点命名用的流水号（与轮换计数分开，避免互相打乱奇偶）。
var _hazard_serial: int = 0
var _running: bool = false
var _repairs: int = 0
var _hull: int = 3
var _survived: bool = true
var _ground_rows: Array[int] = []
var _window_cells: Array[Vector2i] = []
## 破洞漏水可刷新楼层（M2 严格限定底层甲板）。
var _leak_rows: Array[int] = []
## 旧版满铺挤毁家具配置（仅保留读取兼容，选点阶段严禁拆毁/挤掉家具）。
var _crush_furniture_when_full: bool = true
## 可选访问锚点提供者（场景注入玩家当前格；未注入时回退默认底层锚点）。
var _access_anchor_provider: Callable = Callable()
## —— 刷新诊断统计：无位跳过与满额跳过严格分开计数 ——
var _spawn_attempts: int = 0
var _spawn_success_count: int = 0
var _skip_no_slot_count: int = 0
var _skip_capacity_full_count: int = 0
var _skip_no_slot_reasons: Dictionary = {}
var _fallback_reasons: Dictionary = {}
var _last_skip_reason: String = ""
var _last_skip_detail: Dictionary = {}
var _last_leak_pool_diag: Dictionary = {}
var _last_window_candidate_count: int = 0
## 当前阶段（修船只允许在白昼）。
var _phase: int = GameCycle.Phase.DAY

## —— M2 动态船体上限 ——
var _ops: M2DeckOps = null
var lethal_flood := false
var voyage_frozen := false
var _dynamic_hull: bool = false
var _repair_cost: int = 0
## 第 9 夜终局夜 / 无尽模式并发上限（8）开关与过夜自动回血量（由难度配置驱动，缺省 1）。
var _finale_or_endless_cap_active: bool = false
var _dawn_auto_heal_hull: int = 1


## 读取危机配置并绑定网格。
## auto_phase = false 时不订阅 EventBus.phase_changed，由调用方手动驱动阶段（自检用）。
## window_cells 为空时沿用 M1 的甲板布局（M2 的舷窗随扩建变动，由外部用 set_window_cells 更新）。
func setup(config: Dictionary, grid: GridModel, auto_phase: bool = true, window_cells: Array[Vector2i] = [], leak_rows: Array[int] = []) -> void:
	_grid = grid
	var crisis: Dictionary = ConfigLoader.get_dict(config, "crisis")
	_base_spawn_interval = maxf(ConfigLoader.get_float(crisis, "spawn_interval_seconds", 6.0), 0.5)
	_base_max_active = maxi(ConfigLoader.get_int(crisis, "max_active", 4), 1)
	_base_repair_seconds = maxf(ConfigLoader.get_float(crisis, "repair_seconds", 3.0), 0.1)
	_base_breach_seconds = maxf(ConfigLoader.get_float(crisis, "breach_seconds", 25.0), 1.0)
	_spawn_interval = _base_spawn_interval
	_max_active = _base_max_active
	_repair_seconds = _base_repair_seconds
	_breach_seconds = _base_breach_seconds
	_hull_max = maxi(ConfigLoader.get_int(crisis, "hull_max", 3), 1)
	_hull = _hull_max
	_rng.seed = 0x48415A41
	_evade_rng.seed = EVADE_RNG_SEED
	_mitigation_bank = 0.0
	_daily_first_damage_used = false
	_dawn_flood_real_damage = false
	_stat_modifiers.clear()
	_target_biases.clear()
	_load_dynamic_difficulty_config(config)
	_night_day = 1
	_night_deck_cell_count = _dd_baseline_deck_cells
	_night_companion_count = 0
	_current_pressure_profile = compute_night_pressure_profile(1, _dd_baseline_deck_cells, 0)

	_ground_rows = DeckLayout.get_ground_rows(grid)
	if window_cells.is_empty():
		_window_cells = DeckLayout.get_window_cells(grid)
	else:
		_window_cells = window_cells.duplicate()
	if leak_rows.is_empty():
		_leak_rows = _ground_rows.duplicate()
	else:
		_leak_rows = leak_rows.duplicate()
	_crush_furniture_when_full = bool(crisis.get("crush_furniture_when_full", true))
	_access_anchor_provider = Callable()
	reset_spawn_diagnostics()
	_last_leak_pool_diag = {}
	_phase = GameCycle.Phase.DAY
	_validate_window_cells()
	if auto_phase:
		EventBus.phase_changed.connect(_on_phase_changed)


## 接入 M2 的动态船体上限（甲板列数 → 船体上限）。
## ops 为 null 时保持 M1 的固定上限与每夜复位行为。
func bind_hull_ops(ops: M2DeckOps) -> void:
	_ops = ops
	_dynamic_hull = ops != null
	if not _dynamic_hull:
		return
	_repair_cost = ops.get_hull_repair_cost()
	_hull_max = ops.compute_max_hull_hp()
	_hull = _hull_max
	EventBus.hull_changed.emit(_hull, _hull_max)
	if not EventBus.grid_changed.is_connected(_on_grid_changed_for_hull):
		EventBus.grid_changed.connect(_on_grid_changed_for_hull)


## 船体上限是否随扩建动态增长。
func is_dynamic_hull() -> bool:
	return _dynamic_hull


## 白昼主动修船一次的废料成本。
func get_hull_repair_cost() -> int:
	return _repair_cost


## 白昼能否主动修船：必须在白昼、船体未满、且废料够。
func can_repair_hull(economy: ScrapEconomy) -> bool:
	if not _dynamic_hull or economy == null:
		return false
	if _phase != GameCycle.Phase.DAY:
		return false
	if _hull >= _hull_max:
		return false
	return economy.can_afford(_repair_cost)


## 白昼主动修船：花废料恢复 1 点船体血量（不超过上限）。
func repair_hull(economy: ScrapEconomy) -> bool:
	if not can_repair_hull(economy):
		return false
	if not economy.spend_scrap(_repair_cost, ScrapEconomy.REASON_HULL_REPAIR):
		return false
	_hull = mini(_hull + 1, _hull_max)
	EventBus.hull_changed.emit(_hull, _hull_max)
	return true


## 注入共享修饰器栈（与 FloodSystem.get_stat_modifier_stack() 同一引用）。
## 仅用于羁绊/家具通用 stat_key（船体受击管线等）；危机专用修正仍留在 _stat_modifiers。
func bind_shared_modifier_stack(stack: ModifierStack) -> void:
	_shared_modifiers = stack


## set_shared_modifier_stack 语义别名（独立测试组装入口/外部接线用）。
func set_shared_modifier_stack(stack: ModifierStack) -> void:
	_shared_modifiers = stack


## 当前注入的共享修饰器栈（未注入返回 null）。
func get_shared_modifier_stack() -> ModifierStack:
	return _shared_modifiers


## 注入闪避奖励入账的废料经济引用（可选；未注入时闪避照常生效但不发奖励）。
func bind_economy(economy: ScrapEconomy) -> void:
	_economy = economy


## 注入闪避奖励入账的废料经济引用（set 语义别名）。
func set_economy(economy: ScrapEconomy) -> void:
	_economy = economy


## 共享修饰器栈求值（未注入时返回 base，保证独立旧测试行为不变）。
func shared_eval(base_value: float, stat_key: StringName) -> float:
	if _shared_modifiers == null:
		return base_value
	return _shared_modifiers.evaluate(base_value, stat_key)


## 当前受击生效的欧皇闪避概率（已夹紧到 [0, 0.60]，供调试/自检）。
func get_evade_chance() -> float:
	var raw: float = shared_eval(0.0, STAT_HULL_EVADE_CHANCE)
	if not is_finite(raw):
		return 0.0
	return clampf(raw, 0.0, EVADE_CHANCE_CAP)


## 当前减伤/易伤积蓄池数值（自检只读）。
func get_mitigation_bank() -> float:
	return _mitigation_bank


## 每日首次受击保护是否已消耗（自检只读）。
func is_daily_first_damage_used() -> bool:
	return _daily_first_damage_used


func _hull_result(
	raw_damage: int,
	actual_damage: int,
	evaded: bool,
	first_shield_used: bool,
	scrap_gained: int,
	hull: int
) -> Dictionary:
	return {
		"raw_damage": raw_damage,
		"actual_damage": actual_damage,
		"evaded": evaded,
		"first_shield_used": first_shield_used,
		"scrap_gained": scrap_gained,
		"lethal": hull <= 0,
		"hull": hull,
	}


## 泡水损伤（M2 Step 2）：兼容旧调用者与测试的公开包装，内部统一转发 modify_hull。
## 独立旧场景保留最低耐久，航程启用致命泡水时允许扣至零。
func apply_flood_damage(amount: int) -> Dictionary:
	if amount <= 0:
		return _hull_result(0, 0, false, false, 0, _hull)
	return modify_hull(-amount, &"flood", {})


## 第 6B 棒：船体耐久统一通道。正负耐久变更全部经此入口。
## - delta > 0：直接恢复（不超过上限），不经过闪避、首次保护与减伤池；
## - delta < 0：按「欧皇闪避 → 每日首次免损/减半 → 常驻损耗倍率积蓄池」顺序严格结算；
## - 致命边界：先提交 _hull 与 _survived，再广播 hull_changed。
func modify_hull(delta: int, source: StringName = &"generic", meta: Dictionary = {}) -> Dictionary:
	if delta == 0 or voyage_frozen:
		return _hull_result(0, 0, false, false, 0, _hull)
	if delta > 0:
		_hull = clampi(_hull + delta, 1, _hull_max)
		EventBus.hull_changed.emit(_hull, _hull_max)
		return _hull_result(0, 0, false, false, 0, _hull)

	var raw: int = -delta

	# Step 1：欧皇概率反制（无每日次数锁；仅 chance > 0 时对本次受击掷骰 1 次）。
	var chance: float = get_evade_chance()
	if chance > 0.0 and _evade_rng.randf_range(0.0, 1.0) < chance:
		var bonus: int = maxi(0, roundi(shared_eval(0.0, STAT_HULL_EVADE_SCRAP_BONUS)))
		var gained: int = 0
		if bonus > 0:
			if _economy != null:
				var before_scrap: int = _economy.get_scrap()
				_economy.add_scrap(bonus, ScrapEconomy.REASON_EVENT)
				gained = maxi(0, _economy.get_scrap() - before_scrap)
			EventBus.event_toast.emit("船体闪避了本次损伤，回收废料 +%d" % (gained if gained > 0 else bonus), &"")
		return _hull_result(raw, 0, true, false, gained, _hull)

	# Step 2：每日首次免损 / 减半（走 OVERRIDE 优先级，免损 priority > 减半 priority）。
	var damage: int = raw
	var first_shield_used: bool = false
	if not _daily_first_damage_used:
		var raw_first: float = shared_eval(1.0, STAT_HULL_DAILY_FIRST_MULT)
		var first_mult: float = clampf(raw_first, 0.0, 1.0) if is_finite(raw_first) else 1.0
		if first_mult < 1.0:
			damage = floori(float(raw) * first_mult)
			_daily_first_damage_used = true
			first_shield_used = true
			if damage <= 0:
				EventBus.event_toast.emit("今日首次受击保护生效：本次船体损伤完全免损", &"")
				return _hull_result(raw, 0, false, true, 0, _hull)
			EventBus.event_toast.emit("今日首次受击保护生效：伤害 %d → %d" % [raw, damage], &"")

	# Step 3：常驻损耗倍率（减伤积蓄池跨日保留）。
	var raw_mult: float = shared_eval(1.0, STAT_HULL_DAMAGE_TAKEN_MULT)
	var taken_mult: float = clampf(raw_mult, 0.15, 2.0) if is_finite(raw_mult) else 1.0
	_mitigation_bank += float(damage) * (1.0 - taken_mult)
	var actual: int = damage
	if _mitigation_bank >= 1.0 - MITIGATION_EPSILON:
		var settled: int = int(floor(_mitigation_bank + MITIGATION_EPSILON))
		actual = maxi(0, damage - settled)
		_mitigation_bank -= float(settled)
	elif _mitigation_bank <= -1.0 + MITIGATION_EPSILON:
		var settled_neg: int = int(floor(-_mitigation_bank + MITIGATION_EPSILON))
		actual = damage + settled_neg
		_mitigation_bank += float(settled_neg)
	if absf(_mitigation_bank) < 1e-9:
		_mitigation_bank = 0.0

	# 致命边界：破窗允许扣至 0；其余来源遵守 lethal_flood / 最低存活钳制。
	var floor_hull: int = 0 if (source == &"breach" or lethal_flood) else 1
	var hull_before: int = _hull
	_hull = maxi(_hull - actual, floor_hull)
	if _hull <= 0:
		_hull = 0
		_survived = false
	if bool(meta.get("dawn", false)):
		_dawn_flood_real_damage = actual > 0
	if _hull != hull_before or actual > 0:
		EventBus.hull_changed.emit(_hull, _hull_max)
	return _hull_result(raw, actual, false, first_shield_used, 0, _hull)


## 扩建 / 拆除甲板后重算船体上限：
## 上限 +1 时当前血量同步 +1；上限下降时当前血量向下钳制到新上限（最低保留 1），
## 反复建拆因此刷不出额外血量。
func _on_grid_changed_for_hull() -> void:
	if not _dynamic_hull or _ops == null:
		return
	_window_cells = _ops.get_window_cells()
	var new_max: int = _ops.compute_max_hull_hp()
	if new_max == _hull_max:
		return
	# 第 16 棒：扩列只提升 max_hull，绝不白送 current_hull；仅拆除降上限时向下钳制。
	if new_max < _hull_max:
		_hull = mini(_hull, new_max)
	_hull = clampi(_hull, 1, new_max)
	_hull_max = new_max
	EventBus.hull_changed.emit(_hull, _hull_max)


## 切换阶段：NIGHT 开始生成；进入结算与新白昼都必须立即清场。
func set_phase(new_phase: int) -> void:
	if voyage_frozen:
		return
	var entering_new_day: bool = new_phase == GameCycle.Phase.DAY and _phase != GameCycle.Phase.DAY
	_phase = new_phase
	if entering_new_day:
		# 仅在真实进入新 Phase.DAY 时清零；读档走 import_state，绝不经此清零。
		_daily_first_damage_used = false
	if new_phase == GameCycle.Phase.NIGHT:
		_begin_night()
		return
	if _running:
		_end_night()
	# 结算与白昼一律立即清场：严禁黑夜漏水点 / 撞窗危机残留到结算与白昼甲板上。
	clear_all_hazards()


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	set_phase(new_phase)


var simulation_clock: Callable


func _process(delta: float) -> void:
	if simulation_clock.is_valid():
		delta = simulation_clock.call(delta)
		if delta <= 0.0:
			return
	advance(delta)


## 推进危机计时与生成。测试可直接调用它来手动驱动时间。
func advance(delta: float) -> void:
	if voyage_frozen or not _running:
		return

	if _stat_modifiers.tick(delta) > 0:
		_apply_night_pressure_profile()

	_tick_hazards(delta)
	if voyage_frozen:
		return

	_spawn_timer -= delta * _compound_spawn_rate_mult
	if _spawn_timer <= 0.0:
		_spawn_timer = _spawn_interval
		spawn_once()


## 立刻生成一个危机。返回是否成功生成。
##
## 默认按 1:1 轮换破洞漏水与撞窗威胁；当存在区域权重偏置（hazard_target_bias）时，
## 按全部候选格的权重乘数进行确定性加权抽选；某一类无候选格时自动回退另一类。
func spawn_once() -> bool:
	_spawn_attempts += 1
	if _grid == null:
		_record_no_slot_skip(&"", "no_grid", {})
		return false
	if _active.size() >= _max_active:
		_skip_capacity_full_count += 1
		_last_skip_reason = "capacity_full"
		_last_skip_detail = {"active": _active.size(), "max_active": _max_active}
		return false

	if not _target_biases.is_empty():
		return _spawn_once_weighted()

	var want_leak: bool = _spawn_index % 2 == 0
	_spawn_index += 1

	var kind: StringName = &"leak" if want_leak else &"window_threat"
	var cell: Vector2i = _pick_leak_cell(_rng) if want_leak else _pick_window_cell(_rng)
	if cell.x < 0:
		var first_kind: StringName = kind
		var first_reason: String = "leak_pool_empty" if want_leak else "window_pool_empty"
		kind = &"window_threat" if want_leak else &"leak"
		cell = _pick_window_cell(_rng) if want_leak else _pick_leak_cell(_rng)
		if cell.x < 0:
			var reason: String = "leak_and_window_pool_empty" if want_leak else "window_and_leak_pool_empty"
			_record_no_slot_skip(first_kind, reason, {
				"first_empty_kind": String(first_kind),
				"first_empty_reason": first_reason,
				"leak_pool": _last_leak_pool_diag.duplicate(true),
				"window_candidates": _last_window_candidate_count,
			})
			return false
		var fallback_key: String = "%s_empty_to_%s" % [String(first_kind), String(kind)]
		_fallback_reasons[fallback_key] = int(_fallback_reasons.get(fallback_key, 0)) + 1
	if spawn_at(kind, cell):
		_spawn_success_count += 1
		return true
	if _active.size() >= _max_active:
		_skip_capacity_full_count += 1
		_last_skip_reason = "capacity_full"
		_last_skip_detail = {"active": _active.size(), "max_active": _max_active}
	else:
		_record_no_slot_skip(kind, "spawn_at_rejected", {"cell": [cell.x, cell.y]})
	return false


func _spawn_once_weighted() -> bool:
	var leak_pool: Dictionary = _gather_leak_pool()
	_last_leak_pool_diag = (leak_pool.get("diagnostics", {}) as Dictionary).duplicate(true)
	var leak_cells: Array[Vector2i] = leak_pool["cells"] as Array[Vector2i]
	var window_cells: Array[Vector2i] = _gather_window_candidates()
	_last_window_candidate_count = window_cells.size()
	if leak_cells.is_empty() and window_cells.is_empty():
		_record_no_slot_skip(&"", "weighted_leak_and_window_pool_empty", {
			"leak_pool": _last_leak_pool_diag.duplicate(true),
			"window_candidates": 0,
		})
		return false

	var leak_weight: float = _sum_candidate_weights(leak_cells, &"leak")
	var window_weight: float = _sum_candidate_weights(window_cells, &"window_threat")
	var total_weight: float = leak_weight + window_weight

	var choose_leak: bool = false
	if leak_cells.is_empty():
		choose_leak = false
	elif window_cells.is_empty():
		choose_leak = true
	elif total_weight <= 0.0:
		choose_leak = _rng.randi_range(0, 1) == 0
	else:
		choose_leak = _rng.randf_range(0.0, total_weight) < leak_weight

	if choose_leak:
		var cell: Vector2i = _pick_weighted_cell(leak_cells, &"leak", _rng)
		if cell.x >= 0 and spawn_at(&"leak", cell):
			_spawn_success_count += 1
			return true
		var fallback_win: Vector2i = _pick_weighted_cell(window_cells, &"window_threat", _rng)
		if fallback_win.x >= 0 and spawn_at(&"window_threat", fallback_win):
			_fallback_reasons["leak_to_window"] = int(_fallback_reasons.get("leak_to_window", 0)) + 1
			_spawn_success_count += 1
			return true
		if _active.size() >= _max_active:
			_skip_capacity_full_count += 1
			_last_skip_reason = "capacity_full"
			_last_skip_detail = {"active": _active.size(), "max_active": _max_active}
		else:
			_record_no_slot_skip(&"leak", "weighted_no_valid_cell", {
				"leak_pool": _last_leak_pool_diag.duplicate(true),
				"window_candidates": window_cells.size(),
			})
		return false
	else:
		var cell: Vector2i = _pick_weighted_cell(window_cells, &"window_threat", _rng)
		if cell.x >= 0 and spawn_at(&"window_threat", cell):
			_spawn_success_count += 1
			return true
		var fallback_leak: Vector2i = _pick_weighted_cell(leak_cells, &"leak", _rng)
		if fallback_leak.x >= 0 and spawn_at(&"leak", fallback_leak):
			_fallback_reasons["window_to_leak"] = int(_fallback_reasons.get("window_to_leak", 0)) + 1
			_spawn_success_count += 1
			return true
		if _active.size() >= _max_active:
			_skip_capacity_full_count += 1
			_last_skip_reason = "capacity_full"
			_last_skip_detail = {"active": _active.size(), "max_active": _max_active}
		else:
			_record_no_slot_skip(&"window_threat", "weighted_no_valid_cell", {
				"leak_pool": _last_leak_pool_diag.duplicate(true),
				"window_candidates": window_cells.size(),
			})
		return false


## 定向危机爆发（供天气周期芯片调用）：
## prefer_kind 支持 "window_breach" / "hull_leak" / "any"；
## 在并发数接近上限时允许爆发至少 1 处，且严格不超过安全硬上限。
func spawn_directed_burst(
	burst_count: int,
	prefer_kind: String = "any",
	rng: RandomNumberGenerator = null,
	strict_prefer_kind: bool = false,
	active_cap: int = -1,
	spread_targets: bool = false
) -> int:
	_spawn_attempts += 1
	if _grid == null or burst_count <= 0:
		return 0
	var use_rng: RandomNumberGenerator = rng if rng != null else _rng
	var hard_cap: int = maxi(maxi(_dd_max_concurrent_cap, FINALE_ENDLESS_MAX_CONCURRENT_CAP), _max_active)
	var effective_limit: int = mini(maxi(_max_active, _active.size() + 1), hard_cap)
	if active_cap >= 0:
		effective_limit = clampi(active_cap, 0, hard_cap)
	if _active.size() >= effective_limit:
		_skip_capacity_full_count += 1
		_last_skip_reason = "capacity_full"
		_last_skip_detail = {"active": _active.size(), "effective_limit": effective_limit, "source": "directed_burst"}
		return 0

	var spawned: int = 0
	var selected: Array[Vector2i] = []
	for i: int in range(burst_count):
		if _active.size() >= effective_limit:
			break
		var want_window: bool = false
		if prefer_kind == "window_breach" or prefer_kind == "window_threat":
			want_window = true
		elif prefer_kind == "hull_leak" or prefer_kind == "leak":
			want_window = false
		else:
			want_window = (use_rng.randi_range(0, 1) == 0)

		var chosen_kind: StringName = &"window_threat" if want_window else &"leak"
		var cell: Vector2i = _pick_directed_cell(want_window, use_rng, selected, spread_targets)
		if cell.x < 0:
			if strict_prefer_kind:
				break
			chosen_kind = &"leak" if want_window else &"window_threat"
			cell = _pick_directed_cell(not want_window, use_rng, selected, spread_targets)
		if cell.x < 0:
			_record_no_slot_skip(chosen_kind, "directed_pool_empty", {
				"prefer_kind": prefer_kind,
				"leak_pool": _last_leak_pool_diag.duplicate(true),
				"window_candidates": _last_window_candidate_count,
			})
			break
		if _spawn_at_with_cap(chosen_kind, cell, effective_limit, prefer_kind == "window_breach"):
			spawned += 1
			selected.append(cell)
			_spawn_success_count += 1
		elif strict_prefer_kind:
			break
	return spawned


## 只读克隆预测定向爆发目标：克隆传入 RNG 状态，按真实候选过滤与权重推算，不消耗主随机流、不改候选缓存。
func preview_directed_burst(
	burst_count: int,
	prefer_kind: String = "any",
	rng_state: int = 0,
	strict_prefer_kind: bool = false,
	active_cap: int = -1,
	spread_targets: bool = false
) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if _grid == null or burst_count <= 0:
		return out
	var local_rng := RandomNumberGenerator.new()
	local_rng.state = rng_state
	var limit: int = _max_active if active_cap < 0 else maxi(active_cap, 0)
	var sim_active: int = _active.size()
	var diag_backup: Dictionary = _last_leak_pool_diag
	for _i: int in range(burst_count):
		if sim_active >= limit:
			break
		var want_window := false
		if prefer_kind == "window_breach" or prefer_kind == "window_threat":
			want_window = true
		elif prefer_kind == "hull_leak" or prefer_kind == "leak":
			want_window = false
		else:
			want_window = local_rng.randi_range(0, 1) == 0
		var cell := _preview_pick_cell(want_window, local_rng, out, spread_targets)
		if cell.x < 0 and not strict_prefer_kind:
			cell = _preview_pick_cell(not want_window, local_rng, out, spread_targets)
		if cell.x < 0:
			break
		out.append(cell)
		sim_active += 1
	_last_leak_pool_diag = diag_backup
	return out


func _pick_directed_cell(want_window: bool, rng: RandomNumberGenerator, excluded: Array[Vector2i], spread_targets: bool) -> Vector2i:
	if not spread_targets or excluded.is_empty():
		return _pick_window_cell(rng) if want_window else _pick_leak_cell(rng)
	return _preview_pick_cell(want_window, rng, excluded, true)


func _preview_pick_cell(want_window: bool, rng: RandomNumberGenerator, excluded: Array[Vector2i], spread_targets: bool = false) -> Vector2i:
	if want_window:
		var wins: Array[Vector2i] = []
		for w: Vector2i in _gather_window_candidates():
			if not excluded.has(w):
				wins.append(w)
		if wins.is_empty():
			return Vector2i(-1, -1)
		if spread_targets and not excluded.is_empty():
			return _pick_spread_cell(wins, &"window_threat", rng, excluded)
		return _pick_weighted_cell(wins, &"window_threat", rng)
	var pool: Dictionary = _gather_leak_pool()
	var cells: Array[Vector2i] = []
	for c: Vector2i in (pool["cells"] as Array[Vector2i]):
		if not excluded.has(c):
			cells.append(c)
	if cells.is_empty():
		return Vector2i(-1, -1)
	if spread_targets and not excluded.is_empty():
		return _pick_spread_cell(cells, &"leak", rng, excluded)
	return _pick_weighted_cell(cells, &"leak", rng)


## 跨端分散选取：优先选择与已选集合最小曼哈顿距离最大化的候选格，平局用传入 RNG 确定性裁决。
func _pick_spread_cell(candidates: Array[Vector2i], kind: StringName, rng: RandomNumberGenerator, selected: Array[Vector2i]) -> Vector2i:
	var best_dist: int = -1
	var best_pool: Array[Vector2i] = []
	for cand: Vector2i in candidates:
		var min_d: int = 999999
		for s: Vector2i in selected:
			var d: int = absi(cand.x - s.x) + absi(cand.y - s.y)
			if d < min_d:
				min_d = d
		if min_d > best_dist:
			best_dist = min_d
			best_pool = [cand]
		elif min_d == best_dist:
			best_pool.append(cand)
	return _pick_weighted_cell(best_pool, kind, rng)


func has_hazard_at_cell_public(cell: Vector2i) -> bool:
	return _has_hazard_at(cell)


func is_valid_directed_candidate(cell: Vector2i, prefer_kind: String = "any") -> bool:
	if _grid == null or not _grid.is_in_bounds(cell) or _has_hazard_at(cell):
		return false
	if prefer_kind == "window_breach" or prefer_kind == "window_threat":
		return _is_outermost_window(cell)
	if prefer_kind == "hull_leak" or prefer_kind == "leak":
		return _gather_leak_pool()["cells"].has(cell)
	return true


## 只读区域候选查询（预警底舱承压区用），不污染刷洞诊断缓存。
func get_zone_candidate_cells(zone: String, kind: String = "leak") -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var diag_backup: Dictionary = _last_leak_pool_diag
	var base: Array[Vector2i] = []
	if kind == "window":
		base = _gather_window_candidates()
	else:
		var pool: Dictionary = _gather_leak_pool()
		base = pool["cells"] as Array[Vector2i]
	_last_leak_pool_diag = diag_backup
	for c: Vector2i in base:
		if _cell_matches_zone(c, &"leak" if kind != "window" else &"window_threat", zone):
			out.append(c)
	return out


## 在指定格生成指定类型的危机（调试与自检用）。返回是否成功生成。
func spawn_at(kind: StringName, cell: Vector2i) -> bool:
	return _spawn_at_with_cap(kind, cell, _max_active)


func _spawn_at_with_cap(kind: StringName, cell: Vector2i, cap: int, immediate_breach: bool = false) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		push_warning("HazardManager: spawn_at 目标格非法 %s" % cell)
		return false
	if _active.size() >= cap:
		return false
	if _has_hazard_at(cell):
		return false

	# 而且必须是船体最外缘的舷窗：内侧凹陷处的残余舷窗一律不刷。
	if kind == &"window_threat" and not _is_outermost_window(cell):
		push_warning("HazardManager: %s 不是船体最外缘舷窗，拒绝刷撞窗威胁" % cell)
		return false
	if kind == &"leak" and _grid.get_cell_type(cell) != GridModel.CellType.FLOOR:
		push_warning("HazardManager: %s 不是地板格，拒绝刷破洞漏水" % cell)
		return false

	var hazard: Interactable = null
	if kind == &"leak":
		hazard = HazardLeak.new()
	elif kind == &"window_threat":
		hazard = HazardWindow.new()
	else:
		push_warning("HazardManager: 未知危机类型 %s" % kind)
		return false

	hazard.name = "Hazard%d" % _hazard_serial
	_hazard_serial += 1
	add_child(hazard)
	hazard.setup(cell, _grid.cell_size)
	_configure_hazard_bar(hazard)

	_active.append(hazard)
	_ages[hazard.get_instance_id()] = 0.0
	# 定向破窗先灌水，危机实体仍可按常规撞窗威胁修补。
	var spawn_kind: StringName = hazard.get_kind()
	if immediate_breach and spawn_kind == &"window_threat":
		spawn_kind = &"window_breach"
	EventBus.hazard_spawned.emit(spawn_kind, cell)
	return true


## 在 cell 附近（同心或相邻格）推进修复进度。返回是否找到并推进了危机。
var repair_domain: FloodSystem


func repair_seconds_at(cell: Vector2i) -> float:
	if repair_domain == null:
		return _repair_seconds
	return maxf(0.5, repair_domain.local_stat(cell, "hazard.repair_seconds", _repair_seconds))


func repair_near(cell: Vector2i, delta: float) -> bool:
	var hazard: Interactable = find_near(cell)
	if hazard == null:
		return false
	return _advance_repair(hazard, delta)


## 主角定点修补：严格校验 stand_cell 是该目标格的合法同层非屋顶站位。
func repair_hazard_at(hazard_cell: Vector2i, stand_cell: Vector2i, delta: float) -> bool:
	if _grid != null and not HullReach.is_valid_repair_stand(_grid, _ops, hazard_cell, stand_cell, REACH_RADIUS):
		return false
	for item: Interactable in _active:
		if item != null and is_instance_valid(item) and not item.is_resolved() and item.get_cell() == hazard_cell:
			return _advance_repair(item, delta)
	return false


func _advance_repair(hazard: Interactable, delta: float) -> bool:
	if hazard == null or not is_instance_valid(hazard) or hazard.is_resolved():
		return false
	var finished: bool = hazard.repair(delta / repair_seconds_at(hazard.get_cell()))
	_sync_hazard_bar_visibility(hazard)
	EventBus.hazard_repair_progress.emit(hazard.get_kind(), hazard.get_cell(), hazard.get_progress())
	if finished:
		_resolve(hazard, OUTCOME_REPAIRED)
	return true


## 通用船员协同修补指定危机（按角色卡 repair_rate_mult 推进进度），不干扰主角原有 repair_near。
func repair_target(hazard: Interactable, delta: float, rate_mult: float = 1.0) -> bool:
	if hazard == null or not is_instance_valid(hazard) or hazard.is_resolved():
		return false
	if not _active.has(hazard) or delta <= 0.0 or rate_mult <= 0.0:
		return false
	var finished: bool = hazard.repair((delta * rate_mult) / repair_seconds_at(hazard.get_cell()))
	_sync_hazard_bar_visibility(hazard)
	EventBus.hazard_repair_progress.emit(hazard.get_kind(), hazard.get_cell(), hazard.get_progress())
	if finished:
		_resolve(hazard, OUTCOME_REPAIRED)
	return true


## 找离 cell 最近且够得着的危机（同格或相邻格，且必须满足同层维修站位规则）。
func find_near(cell: Vector2i) -> Interactable:
	var best: Interactable = null
	var best_distance: int = 99
	for item in _active:
		var hazard: Interactable = item
		if not is_instance_valid(hazard) or hazard.is_resolved():
			continue
		var h_cell: Vector2i = hazard.get_cell()
		if _grid != null:
			if not HullReach.is_valid_repair_stand(_grid, _ops, h_cell, cell, REACH_RADIUS):
				continue
		elif _chebyshev(cell, h_cell) > REACH_RADIUS:
			continue
		var distance: int = _chebyshev(cell, h_cell)
		if distance < best_distance:
			best_distance = distance
			best = hazard
	return best


func get_active_count() -> int:
	return _active.size()


func get_active_hazards() -> Array[Interactable]:
	return _active


func get_repairs() -> int:
	return _repairs


func get_hull() -> int:
	return _hull


func get_hull_max() -> int:
	return _hull_max


func is_alive() -> bool:
	return _survived


## 超时爆发阈值（秒）。
func get_breach_seconds() -> float:
	return _breach_seconds


## 修满一个危机需要的秒数。
func get_repair_seconds() -> float:
	return _repair_seconds


## 舷窗格列表（自检与调试用）。
func get_window_cells() -> Array[Vector2i]:
	return _window_cells


## 更新当前可布设舷窗危机的格子（M2 的舷窗会随扩建外推/内缩）。
func set_window_cells(cells: Array[Vector2i]) -> void:
	_window_cells = cells.duplicate()


## 读取 dynamic_difficulty 配置段；缺失时静默保留内置安全默认值，不污染 M1 报错日志。
func _load_dynamic_difficulty_config(config: Dictionary) -> void:
	_dd_enabled = true
	_dd_baseline_deck_cells = DEFAULT_BASELINE_DECK_CELLS
	_dd_day_rate_bonus_per_day = DEFAULT_DAY_RATE_BONUS_PER_DAY
	_dd_deck_rate_bonus_per_extra_cell = DEFAULT_DECK_RATE_BONUS_PER_EXTRA_CELL
	_dd_companion_rate_bonuses = DEFAULT_COMPANION_RATE_BONUSES.duplicate()
	_dd_companion_concurrent_step = DEFAULT_COMPANION_CONCURRENT_STEP
	_dd_deck_concurrent_extra_cells_step = DEFAULT_DECK_CONCURRENT_EXTRA_CELLS_STEP
	_dd_day_concurrent_step = DEFAULT_DAY_CONCURRENT_STEP
	_dd_max_rate_multiplier = DEFAULT_MAX_RATE_MULTIPLIER
	_dd_max_concurrent_cap = maxi(DEFAULT_MAX_CONCURRENT_CAP, _base_max_active)

	var raw_dd: Variant = config.get("dynamic_difficulty", null)
	if not (raw_dd is Dictionary):
		return
	var dd: Dictionary = raw_dd as Dictionary
	if dd.has("enabled"):
		_dd_enabled = bool(dd.get("enabled", true))
	if dd.has("baseline_deck_cells"):
		_dd_baseline_deck_cells = maxi(ConfigLoader.get_int(dd, "baseline_deck_cells", DEFAULT_BASELINE_DECK_CELLS), 0)
	if dd.has("day_rate_bonus_per_day"):
		_dd_day_rate_bonus_per_day = maxf(ConfigLoader.get_float(dd, "day_rate_bonus_per_day", DEFAULT_DAY_RATE_BONUS_PER_DAY), 0.0)
	if dd.has("deck_rate_bonus_per_extra_cell"):
		_dd_deck_rate_bonus_per_extra_cell = maxf(ConfigLoader.get_float(dd, "deck_rate_bonus_per_extra_cell", DEFAULT_DECK_RATE_BONUS_PER_EXTRA_CELL), 0.0)
	var raw_bonuses: Variant = dd.get("companion_rate_bonuses", null)
	if raw_bonuses is Array and not (raw_bonuses as Array).is_empty():
		var parsed: Array[float] = []
		for item: Variant in raw_bonuses as Array:
			parsed.append(maxf(float(item), 0.0))
		_dd_companion_rate_bonuses = parsed
	if dd.has("companion_concurrent_step"):
		_dd_companion_concurrent_step = maxi(ConfigLoader.get_int(dd, "companion_concurrent_step", DEFAULT_COMPANION_CONCURRENT_STEP), 0)
	if dd.has("deck_concurrent_extra_cells_step"):
		_dd_deck_concurrent_extra_cells_step = maxi(ConfigLoader.get_int(dd, "deck_concurrent_extra_cells_step", DEFAULT_DECK_CONCURRENT_EXTRA_CELLS_STEP), 0)
	if dd.has("day_concurrent_step"):
		_dd_day_concurrent_step = maxi(ConfigLoader.get_int(dd, "day_concurrent_step", DEFAULT_DAY_CONCURRENT_STEP), 0)
	if dd.has("max_rate_multiplier"):
		_dd_max_rate_multiplier = maxf(ConfigLoader.get_float(dd, "max_rate_multiplier", DEFAULT_MAX_RATE_MULTIPLIER), 1.0)
	if dd.has("max_concurrent_hazards_cap"):
		_dd_max_concurrent_cap = maxi(ConfigLoader.get_int(dd, "max_concurrent_hazards_cap", DEFAULT_MAX_CONCURRENT_CAP), _base_max_active)


## 纯函数：计算「复合亚线性」夜间难度压力曲线参数（不修改内部状态）。
## deck_cell_count 支持小数：3F 及以上甲板格按 ~0.60× 折算计权后传入。
func compute_night_pressure_profile(day: int, deck_cell_count: float, companion_count: int) -> Dictionary:
	var safe_day: int = maxi(day, 1)
	var safe_cells: float = maxf(float(deck_cell_count), 0.0)
	var safe_companions: int = maxi(companion_count, 0)
	var min_interval: float = minf(_base_spawn_interval, MIN_EFFECTIVE_SPAWN_INTERVAL_SEC)

	if not _dd_enabled:
		return {
			"rate_multiplier": 1.0,
			"effective_spawn_interval_sec": _base_spawn_interval,
			"effective_max_concurrent": _base_max_active,
			"concurrent_bonus": 0,
			"active_companion_count": safe_companions,
			"deck_cell_count": safe_cells,
			"day": safe_day,
		}

	var day_steps: int = maxi(safe_day - 1, 0)
	var day_bonus: float = float(day_steps) * _dd_day_rate_bonus_per_day
	var extra_cells: float = maxf(safe_cells - float(_dd_baseline_deck_cells), 0.0)
	var deck_bonus: float = extra_cells * _dd_deck_rate_bonus_per_extra_cell
	var companion_bonus: float = _lookup_companion_rate_bonus(safe_companions)

	var raw_mult: float = 1.0 + day_bonus + deck_bonus + companion_bonus
	var rate_multiplier: float = clampf(raw_mult, 1.0, _dd_max_rate_multiplier)
	var effective_interval: float = maxf(_base_spawn_interval / rate_multiplier, min_interval)

	var comp_conc: int = int(ceil(float(safe_companions) / float(_dd_companion_concurrent_step))) if _dd_companion_concurrent_step > 0 else 0
	var deck_conc: int = int(extra_cells / float(_dd_deck_concurrent_extra_cells_step)) if _dd_deck_concurrent_extra_cells_step > 0 else 0
	var day_conc: int = (day_steps / _dd_day_concurrent_step) if _dd_day_concurrent_step > 0 else 0
	var concurrent_bonus: int = comp_conc + deck_conc + day_conc
	var active_cap: int = maxi(_dd_max_concurrent_cap, FINALE_ENDLESS_MAX_CONCURRENT_CAP) if _finale_or_endless_cap_active else _dd_max_concurrent_cap
	var cap: int = maxi(active_cap, _base_max_active)
	var effective_max_concurrent: int = clampi(_base_max_active + concurrent_bonus, _base_max_active, cap)
	var clamped_bonus: int = effective_max_concurrent - _base_max_active

	return {
		"rate_multiplier": rate_multiplier,
		"effective_spawn_interval_sec": effective_interval,
		"effective_max_concurrent": effective_max_concurrent,
		"concurrent_bonus": clamped_bonus,
		"active_companion_count": safe_companions,
		"deck_cell_count": safe_cells,
		"day": safe_day,
	}


func _lookup_companion_rate_bonus(companion_count: int) -> float:
	if companion_count <= 0:
		return 0.0
	var table: Array[float] = _dd_companion_rate_bonuses
	if table.is_empty():
		table = DEFAULT_COMPANION_RATE_BONUSES
	if companion_count < table.size():
		return table[companion_count]
	var last_idx: int = table.size() - 1
	return table[last_idx] + float(companion_count - last_idx) * DEFAULT_COMPANION_EXTRA_TAIL_BONUS


## 注入入夜上下文（当前天数、船体甲板格数、在船同伴数）并应用有效刷怪间隔与并发上限。
func configure_night_context(day: int, deck_cell_count: float, companion_count: int) -> Dictionary:
	_night_day = maxi(day, 1)
	_night_deck_cell_count = maxf(float(deck_cell_count), 0.0)
	_night_companion_count = maxi(companion_count, 0)
	_apply_night_pressure_profile()
	if _running:
		_spawn_timer = minf(_spawn_timer, _spawn_interval)
	return get_current_pressure_profile()


## 设置分域确定性随机数种子（供天气/全局种子系统调用）。
func set_rng_seed(seed_value: int) -> void:
	_rng.seed = seed_value


## 获取危机系统属性修饰器栈（单测与调试用）。
func get_stat_modifier_stack() -> ModifierStack:
	return _stat_modifiers


## 注册或刷新危机系统属性修饰器（通过 ModifierStack 管线，绝不篡改基础配置常量）。
func set_stat_modifier(
	source_id: StringName,
	stat_key: StringName,
	op: int,
	value: float,
	duration_sec: float = -1.0,
	priority: int = 0
) -> bool:
	var changed: bool = _stat_modifiers.set_modifier(source_id, stat_key, op, value, duration_sec, priority)
	if changed:
		_apply_night_pressure_profile()
		if _running:
			_spawn_timer = minf(_spawn_timer, _spawn_interval)
	return changed


## 移除指定 (source_id, stat_key) 危机属性修饰器。
func remove_stat_modifier(source_id: StringName, stat_key: StringName) -> bool:
	var removed: bool = _stat_modifiers.remove_modifier(source_id, stat_key)
	if removed:
		_apply_night_pressure_profile()
	return removed


## 移除指定 source_id 注册的全部危机属性修饰器。
func remove_stat_modifiers_by_source(source_id: StringName) -> int:
	var removed: int = _stat_modifiers.remove_source(source_id)
	if removed > 0:
		_apply_night_pressure_profile()
	return removed


## 注入区域刷新权重偏置（zone 支持 "bottom_deck" / "top_deck" / "outer_wall"）。
func set_target_bias(source_id: StringName, zone: String, weight_multiplier: float) -> void:
	if source_id == &"" or zone == "" or weight_multiplier <= 0.0:
		return
	remove_target_biases_by_source(source_id)
	_target_biases.append({
		"source_id": source_id,
		"zone": zone,
		"weight_multiplier": weight_multiplier,
	})


## 按 source_id 移除区域权重偏置。返回移除条数。
func remove_target_biases_by_source(source_id: StringName) -> int:
	if source_id == &"" or _target_biases.is_empty():
		return 0
	var kept: Array[Dictionary] = []
	var removed: int = 0
	for item: Dictionary in _target_biases:
		if (item.get("source_id", &"") as StringName) == source_id:
			removed += 1
		else:
			kept.append(item)
	_target_biases = kept
	return removed


## 清空全部区域权重偏置。
func clear_target_biases() -> void:
	_target_biases.clear()


## 只读查询当前激活的区域权重偏置列表。
func get_target_biases() -> Array[Dictionary]:
	return _target_biases.duplicate(true)


const HIGH_DECK_WINDOW_MIN_INDEX: int = 2
const HIGH_DECK_WINDOW_WEIGHT_MULT: float = 0.35


## 计算指定候选格与危机类型在当前区域偏置下的生效权重。
func get_cell_bias_weight(cell: Vector2i, kind: StringName) -> float:
	var weight: float = 1.0
	for bias: Dictionary in _target_biases:
		var zone: String = str(bias.get("zone", ""))
		if _cell_matches_zone(cell, kind, zone):
			weight *= float(bias.get("weight_multiplier", 1.0))
	if kind == &"leak":
		weight *= _structural_leak_multiplier(cell)
	elif kind == &"window_threat" or kind == &"window_breach":
		weight *= _window_high_deck_multiplier(cell)
	return maxf(weight, 0.0)


## 3F+ 高阁避浪：高层舷窗仍可刷出撞窗危机，但抽选权重降低至 0.35×。
func _window_high_deck_multiplier(cell: Vector2i) -> float:
	if _ops == null:
		return 1.0
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
	if deck != null and deck.index >= HIGH_DECK_WINDOW_MIN_INDEX:
		return HIGH_DECK_WINDOW_WEIGHT_MULT
	return 1.0


## 高层结构承重对破洞抽取的倍率：仅读卡带聚合结果，不判断具体方块 ID。
func _structural_leak_multiplier(cell: Vector2i) -> float:
	if _ops == null or _ops.physics == null:
		return 1.0
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(cell.y)
	if deck == null:
		return 1.0
	return maxf(_ops.physics.get_support_hole_weight_multiplier(deck.index), 0.0)


## 破洞候选行：底层甲板 + 配置开放的高层甲板（默认第 3 层及以上；与结构欠支门槛解耦）。
func _candidate_leak_rows() -> Array[int]:
	var rows: Array[int] = _leak_rows.duplicate()
	if _ops == null or _ops.physics == null:
		return rows
	var rules: Dictionary = _ops.physics.get_support_config()
	if not bool(rules.get("upper_floor_leak_candidates", true)):
		return rows
	var min_deck: int = maxi(int(rules.get("upper_floor_leak_min_index", 2)), 0)
	for deck: M2DeckOps.DeckInfo in _ops.get_decks():
		if deck.index < min_deck or _ops.get_built_columns(deck.index).is_empty():
			continue
		if not rows.has(deck.floor_row):
			rows.append(deck.floor_row)
	return rows


func _cell_matches_zone(cell: Vector2i, kind: StringName, zone: String) -> bool:
	match zone:
		"bottom_deck":
			if _ops != null:
				var decks: Array[M2DeckOps.DeckInfo] = _ops.get_decks()
				if not decks.is_empty():
					var bottom: M2DeckOps.DeckInfo = decks[0]
					return cell.y == bottom.floor_row or cell.y == bottom.window_row
			var max_row: int = _get_extreme_ground_row(true)
			return max_row >= -99999 and (cell.y == max_row or cell.y == max_row - 1)
		"top_deck":
			if _ops != null:
				var decks: Array[M2DeckOps.DeckInfo] = _ops.get_decks()
				if not decks.is_empty():
					var top: M2DeckOps.DeckInfo = decks[decks.size() - 1]
					return cell.y == top.floor_row or cell.y == top.window_row
			var min_row: int = _get_extreme_ground_row(false)
			return min_row <= 99999 and (cell.y == min_row or cell.y == min_row - 1)
		"outer_wall":
			return kind == &"window_threat" or _is_outermost_window(cell)
	return false


func _get_extreme_ground_row(pick_max: bool) -> int:
	var rows: Array[int] = _ground_rows if not _ground_rows.is_empty() else _leak_rows
	if rows.is_empty():
		return -100000 if pick_max else 100000
	var best: int = rows[0]
	for r: int in rows:
		best = maxi(best, r) if pick_max else mini(best, r)
	return best


func _apply_night_pressure_profile() -> void:
	_current_pressure_profile = compute_night_pressure_profile(
		_night_day, _night_deck_cell_count, _night_companion_count
	)
	var base_rate_mult: float = float(_current_pressure_profile.get("rate_multiplier", 1.0))
	var mod_rate_mult: float = clampf(
		_stat_modifiers.evaluate(base_rate_mult, &"spawn_rate_mult"),
		0.25,
		maxf(_dd_max_rate_multiplier * 2.0, 4.0)
	)
	var event_rate_mult: float = clampf(
		_stat_modifiers.evaluate(1.0, &"spawn_rate_multiplier"),
		0.5,
		2.5
	)
	mod_rate_mult = clampf(
		mod_rate_mult * event_rate_mult,
		0.25,
		maxf(_dd_max_rate_multiplier * 2.0, 4.0)
	)
	var min_interval: float = minf(_base_spawn_interval, MIN_EFFECTIVE_SPAWN_INTERVAL_SEC)
	_spawn_interval = maxf(_base_spawn_interval / mod_rate_mult, min_interval)

	var base_conc: float = float(_current_pressure_profile.get("effective_max_concurrent", _base_max_active))
	var active_cap: int = maxi(_dd_max_concurrent_cap, FINALE_ENDLESS_MAX_CONCURRENT_CAP) if _finale_or_endless_cap_active else _dd_max_concurrent_cap
	var max_hard: int = maxi(active_cap, _base_max_active) + 4
	_max_active = clampi(roundi(_stat_modifiers.evaluate(base_conc, &"max_concurrent_hazards")), 1, max_hard)

	_breach_seconds = maxf(_stat_modifiers.evaluate(_base_breach_seconds, &"breach_seconds"), 5.0)
	_repair_seconds = maxf(_stat_modifiers.evaluate(_base_repair_seconds, &"repair_seconds"), 0.5)

	_current_pressure_profile["rate_multiplier"] = mod_rate_mult
	_current_pressure_profile["effective_spawn_interval_sec"] = _spawn_interval
	_current_pressure_profile["effective_max_concurrent"] = _max_active


## 返回当前已应用压力曲线快照（供 HUD 与自检读取）。
func get_current_pressure_profile() -> Dictionary:
	if _current_pressure_profile.is_empty():
		return compute_night_pressure_profile(_night_day, _night_deck_cell_count, _night_companion_count)
	return _current_pressure_profile.duplicate(true)


func get_max_active() -> int:
	return _max_active


func get_spawn_interval() -> float:
	return _spawn_interval


func _begin_night() -> void:
	_apply_night_pressure_profile()
	reset_spawn_diagnostics()
	_repairs = 0
	_dawn_flood_real_damage = false
	if _dynamic_hull:
		# 动态船体：血量跨昼夜延续，只做上下限保护。
		_hull = clampi(_hull, 1, _hull_max)
	else:
		_hull = _hull_max
	_survived = true
	_spawn_timer = _spawn_interval * 0.5
	_running = true
	EventBus.hull_changed.emit(_hull, _hull_max)


func set_finale_or_endless_cap_active(active: bool) -> void:
	_finale_or_endless_cap_active = active
	_apply_night_pressure_profile()


func is_finale_or_endless_cap_active() -> bool:
	return _finale_or_endless_cap_active


## 复合灾夜常规危机刷新倍率（默认 1.0，钳制 [0.5, 2.0]；不影响并发上限与 6 秒错峰）。
func set_compound_spawn_rate_mult(mult: float) -> void:
	_compound_spawn_rate_mult = clampf(mult, 0.5, 2.0)


func get_compound_spawn_rate_mult() -> float:
	return _compound_spawn_rate_mult


## 浓雾纯视觉遮蔽：隐藏雾外精确危机图标/标签/进度条，绝不影响逻辑计数与计时。
func apply_fog_visibility(revealed_cells: Dictionary, active: bool) -> void:
	for item in _active:
		var hazard: Interactable = item
		if hazard == null or not is_instance_valid(hazard):
			continue
		if not active:
			hazard.set_fog_masked(false)
		else:
			hazard.set_fog_masked(not revealed_cells.has(hazard.get_cell()))


func set_dawn_auto_heal_hull(amount: int) -> void:
	_dawn_auto_heal_hull = maxi(amount, 0)


func get_dawn_auto_heal_hull() -> int:
	return _dawn_auto_heal_hull


func _end_night() -> void:
	_running = false
	EventBus.night_report.emit(_repairs, _survived)
	# 过夜自动回血：仅当难度允许 dawn_auto_heal_hull > 0 且黎明未发生有效泡水实伤时回血。
	var real_dawn_damage: bool = _dawn_flood_real_damage
	if _dynamic_hull and not voyage_frozen and _dawn_auto_heal_hull > 0 and _hull < _hull_max and not real_dawn_damage:
		_hull = mini(_hull + _dawn_auto_heal_hull, _hull_max)
		EventBus.hull_changed.emit(_hull, _hull_max)


## 本次黎明是否发生了有效泡水实伤（自检只读）。
func had_real_dawn_flood_damage() -> bool:
	return _dawn_flood_real_damage


## 立即清空并销毁所有残余危机及其视觉节点（结算 / 白昼清场用）。
## 节点会立刻从场景树摘掉，残影不会拖到下一帧，并广播 &"cleared" 通知视图同步复原贴图。
func clear_all_hazards() -> void:
	var cleared_entries: Array[Dictionary] = []
	for item in _active:
		var hazard: Interactable = item
		if not is_instance_valid(hazard):
			continue
		if not hazard.is_resolved():
			cleared_entries.append({
				"kind": hazard.get_kind(),
				"cell": hazard.get_cell(),
			})
		hazard.mark_resolved()
		hazard.visible = false
		var parent: Node = hazard.get_parent()
		if parent != null:
			parent.remove_child(hazard)
		hazard.queue_free()
	_active.clear()
	_ages.clear()
	for entry: Dictionary in cleared_entries:
		EventBus.hazard_resolved.emit(
			entry["kind"] as StringName,
			entry["cell"] as Vector2i,
			&"cleared"
		)


func _tick_hazards(delta: float) -> void:
	# 结算会把危机从 _active 里移除，这里遍历副本，避免同帧漏计后续危机的超时。
	var snapshot: Array = _active.duplicate()
	for item in snapshot:
		if voyage_frozen:
			return
		var hazard: Interactable = item
		if not is_instance_valid(hazard) or hazard.is_resolved():
			continue
		hazard.tick(delta)
		_sync_hazard_bar_visibility(hazard)
		var key: int = hazard.get_instance_id()
		var age: float = float(_ages.get(key, 0.0)) + delta
		_ages[key] = age
		if age >= _breach_seconds:
			_breach(hazard)


func _breach(hazard: Interactable) -> void:
	# 统一走受击管线（破窗允许扣至 0）；即使免伤也必须结算危机，防止反复触发。
	modify_hull(-1, &"breach", {"hazard": hazard.get_kind() if hazard != null else &""})
	_resolve(hazard, OUTCOME_BREACHED)


func _resolve(hazard: Interactable, outcome: StringName) -> void:
	if not _active.has(hazard):
		return
	_active.erase(hazard)
	_ages.erase(hazard.get_instance_id())
	hazard.mark_resolved()

	if outcome == OUTCOME_REPAIRED:
		_repairs += 1

	var kind: StringName = hazard.get_kind()
	var cell: Vector2i = hazard.get_cell()
	if is_instance_valid(hazard):
		hazard.queue_free()
	EventBus.hazard_resolved.emit(kind, cell, outcome)


## 破洞漏水的候选格：可修的船体地板选点。
##
## - 取消对可通行 floor_solid 占格的排除：空地板与可通行家具脚下（含多格家具每个实际网格坐标）
##   同权进入候选池；多槽位叠放（墙挂等）按实际网格坐标去重；
## - 与已有危机互斥；阻水墙（water_barrier / blocks_water 地面实体）与真正不可达的封闭格不进池；
## - 可达性走同层有效站位 + 真实路径（含破洞本格站位），禁止隔屋顶维修；
## - 只决定危机生成位置，绝不拆毁/挤掉家具、改电或动专武锁定。
func _gather_leak_pool() -> Dictionary:
	var cells: Array[Vector2i] = []
	var diagnostics: Dictionary = {
		"rows": [],
		"anchor": [-1, -1],
		"scanned": 0,
		"deduped": 0,
		"excluded_cell_type": 0,
		"excluded_hazard": 0,
		"excluded_water_barrier": 0,
		"excluded_unreachable": 0,
		"candidate_count": 0,
		"reason": "ok",
	}
	if _grid == null:
		diagnostics["reason"] = "no_grid"
		_last_leak_pool_diag = diagnostics.duplicate(true)
		return {"cells": cells, "is_crushable": false, "diagnostics": diagnostics}
	var rows: Array[int] = _candidate_leak_rows()
	diagnostics["rows"] = rows.duplicate()
	var anchor: Vector2i = _resolve_access_anchor()
	diagnostics["anchor"] = [anchor.x, anchor.y]
	var reached: Dictionary = {}
	if anchor.x >= 0:
		reached = HullReach.get_reachable_stand_cells(_grid, _ops, anchor)
	var seen: Dictionary = {}
	for row: int in rows:
		for x: int in range(1, _grid.width - 1):
			var cell: Vector2i = Vector2i(x, row)
			if seen.has(cell):
				diagnostics["deduped"] = int(diagnostics["deduped"]) + 1
				continue
			seen[cell] = true
			diagnostics["scanned"] = int(diagnostics["scanned"]) + 1
			if _grid.get_cell_type(cell) != GridModel.CellType.FLOOR:
				diagnostics["excluded_cell_type"] = int(diagnostics["excluded_cell_type"]) + 1
				continue
			if _has_hazard_at(cell):
				diagnostics["excluded_hazard"] = int(diagnostics["excluded_hazard"]) + 1
				continue
			if _is_water_barrier_cell(cell):
				diagnostics["excluded_water_barrier"] = int(diagnostics["excluded_water_barrier"]) + 1
				continue
			var stands: Array[Vector2i] = HullReach.get_repair_stand_cells(_grid, _ops, cell, REACH_RADIUS)
			if stands.is_empty():
				diagnostics["excluded_unreachable"] = int(diagnostics["excluded_unreachable"]) + 1
				continue
			var reachable: bool = false
			for stand: Vector2i in stands:
				if reached.has(stand):
					reachable = true
					break
			if not reachable:
				diagnostics["excluded_unreachable"] = int(diagnostics["excluded_unreachable"]) + 1
				continue
			cells.append(cell)
	diagnostics["candidate_count"] = cells.size()
	if cells.is_empty():
		if anchor.x < 0:
			diagnostics["reason"] = "no_access_anchor"
		elif int(diagnostics["excluded_water_barrier"]) > 0 and int(diagnostics["excluded_unreachable"]) == 0 and int(diagnostics["excluded_hazard"]) == 0:
			diagnostics["reason"] = "all_candidates_water_barrier"
		elif int(diagnostics["excluded_unreachable"]) > 0 and int(diagnostics["excluded_hazard"]) == 0:
			diagnostics["reason"] = "all_candidates_unreachable"
		elif int(diagnostics["excluded_hazard"]) > 0:
			diagnostics["reason"] = "all_candidates_occupied_by_hazard"
		else:
			diagnostics["reason"] = "no_valid_leak_cell"
	_last_leak_pool_diag = diagnostics.duplicate(true)
	return {"cells": cells, "is_crushable": false, "diagnostics": diagnostics}


## 只读查询当前破洞候选池（自检 / 诊断接口）。
func get_leak_candidate_cells() -> Array[Vector2i]:
	var pool: Dictionary = _gather_leak_pool()
	return (pool["cells"] as Array[Vector2i]).duplicate()


## 上一次破洞候选池排障统计。
func get_leak_pool_diagnostics() -> Dictionary:
	return _last_leak_pool_diag.duplicate(true)


## 注入访问锚点提供者（返回 Vector2i；场景优先传玩家当前格）。
func set_access_anchor_provider(provider: Callable) -> void:
	_access_anchor_provider = provider


func _resolve_access_anchor() -> Vector2i:
	if _grid == null:
		return Vector2i(-1, -1)
	if _access_anchor_provider.is_valid():
		var raw: Variant = _access_anchor_provider.call()
		if raw is Vector2i:
			var provided: Vector2i = raw as Vector2i
			if provided.x >= 0 and CrewNavigator.can_stand(_grid, _ops, provided):
				return provided
	return HullReach.default_access_anchor(_grid, _ops)


## 阻水墙格：water_barrier 词条或 blocks_water 的地面实体（不含仅挂墙装饰）。
func _is_water_barrier_cell(cell: Vector2i) -> bool:
	if _grid == null:
		return false
	for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
		if occupant == null:
			continue
		if occupant.has_trait("water_barrier"):
			return true
		var card: BlockDefinition = _grid.block_rules.get(occupant.block_type) as BlockDefinition
		if card != null and card.blocks_water and occupant.slot_layer == GridModel.SLOT_FLOOR_SOLID:
			return true
	return false


func _pick_leak_cell(rng: RandomNumberGenerator = null) -> Vector2i:
	var use_rng: RandomNumberGenerator = rng if rng != null else _rng
	var pool: Dictionary = _gather_leak_pool()
	var cells: Array[Vector2i] = pool["cells"] as Array[Vector2i]
	if cells.is_empty():
		return Vector2i(-1, -1)
	return _pick_weighted_cell(cells, &"leak", use_rng)


## —— 刷新诊断统计 ——

func reset_spawn_diagnostics() -> void:
	_spawn_attempts = 0
	_spawn_success_count = 0
	_skip_no_slot_count = 0
	_skip_capacity_full_count = 0
	_skip_no_slot_reasons.clear()
	_fallback_reasons.clear()
	_last_skip_reason = ""
	_last_skip_detail = {}
	_last_window_candidate_count = 0


func _record_no_slot_skip(kind: StringName, reason: String, detail: Dictionary) -> void:
	_skip_no_slot_count += 1
	var key: String = reason if kind == &"" else "%s:%s" % [String(kind), reason]
	_skip_no_slot_reasons[key] = int(_skip_no_slot_reasons.get(key, 0)) + 1
	_last_skip_reason = key
	var merged: Dictionary = detail.duplicate(true)
	merged["kind"] = String(kind)
	merged["reason"] = reason
	_last_skip_detail = merged
	push_warning("HazardManager: 无可刷格，跳过生成（%s）" % key)


func get_spawn_diagnostics() -> Dictionary:
	return {
		"spawn_attempts": _spawn_attempts,
		"spawned": _spawn_success_count,
		"no_slot_skips": _skip_no_slot_count,
		"capacity_full_skips": _skip_capacity_full_count,
		"skipped_no_slot": _skip_no_slot_count,
		"skipped_capacity_full": _skip_capacity_full_count,
		"no_slot_reasons": _skip_no_slot_reasons.duplicate(true),
		"fallback_reasons": _fallback_reasons.duplicate(true),
		"last_skip_reason": _last_skip_reason,
		"last_skip_detail": _last_skip_detail.duplicate(true),
		"last_leak_pool": _last_leak_pool_diag.duplicate(true),
		"last_window_candidate_count": _last_window_candidate_count,
	}


func get_spawn_stats() -> Dictionary:
	return get_spawn_diagnostics()


func get_no_slot_skip_count() -> int:
	return _skip_no_slot_count


func get_capacity_full_skip_count() -> int:
	return _skip_capacity_full_count


## 这一格算不算船体结构（舷窗是外缘装饰，不算船体）。
func _is_hull_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	var cell_type: int = _grid.get_cell_type(cell)
	return cell_type == GridModel.CellType.FLOOR \
		or cell_type == GridModel.CellType.LADDER


## 这一扇舷窗是不是有效外缘舷窗（左右邻接判定）：
## 必须一侧紧邻室外开放空天（VOID 或网格越界）、另一侧紧邻实体船舱/室内结构；
## 被左右包夹成内部墙体或孤立漂浮在虚空中的伪窗口一律不算。
func _is_outermost_window(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	if _ops != null and _ops.has_inset_window(cell):
		return true
	if _grid.get_cell_type(cell) != GridModel.CellType.WINDOW:
		return false
	var left: Vector2i = cell + Vector2i(-1, 0)
	var right: Vector2i = cell + Vector2i(1, 0)
	var left_open: bool = not _grid.is_in_bounds(left) or _grid.get_cell_type(left) == GridModel.CellType.VOID
	var right_open: bool = not _grid.is_in_bounds(right) or _grid.get_cell_type(right) == GridModel.CellType.VOID
	var left_hull: bool = _is_hull_cell(left)
	var right_hull: bool = _is_hull_cell(right)
	return (left_open and right_hull) or (right_open and left_hull)


func _gather_window_candidates() -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	for cell: Vector2i in _window_cells:
		if not _is_outermost_window(cell):
			continue
		if not _has_hazard_at(cell):
			candidates.append(cell)
	return candidates


## 撞窗威胁的候选格：船体最外缘的舷窗格（舱内隔墙与内侧残余舷窗永远不在候选里）。
func _pick_window_cell(rng: RandomNumberGenerator = null) -> Vector2i:
	var use_rng: RandomNumberGenerator = rng if rng != null else _rng
	var candidates: Array[Vector2i] = _gather_window_candidates()
	if candidates.is_empty():
		return Vector2i(-1, -1)
	return _pick_weighted_cell(candidates, &"window_threat", use_rng)


func _sum_candidate_weights(candidates: Array[Vector2i], kind: StringName) -> float:
	var total: float = 0.0
	for cell: Vector2i in candidates:
		total += get_cell_bias_weight(cell, kind)
	return total


func _pick_weighted_cell(candidates: Array[Vector2i], kind: StringName, rng: RandomNumberGenerator) -> Vector2i:
	if candidates.is_empty():
		return Vector2i(-1, -1)
	if not _uses_weighted_pick(candidates, kind):
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	var total: float = _sum_candidate_weights(candidates, kind)
	if total <= 0.0:
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	var roll: float = rng.randf_range(0.0, total)
	var acc: float = 0.0
	for cell: Vector2i in candidates:
		acc += get_cell_bias_weight(cell, kind)
		if acc >= roll:
			return cell
	return candidates[candidates.size() - 1]


## 没有任何区域/结构/高阁避浪倍率时维持旧的均匀抽选（不改变既有随机序列）。
func _uses_weighted_pick(candidates: Array[Vector2i], kind: StringName) -> bool:
	if not _target_biases.is_empty():
		return true
	if kind == &"window_threat" or kind == &"window_breach":
		for cell: Vector2i in candidates:
			if not is_equal_approx(_window_high_deck_multiplier(cell), 1.0):
				return true
		return false
	if kind != &"leak":
		return false
	for cell: Vector2i in candidates:
		if not is_equal_approx(_structural_leak_multiplier(cell), 1.0):
			return true
	return false


func _is_cell_free(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	if _grid.is_blocked(cell):
		return false
	return not _has_hazard_at(cell)


func _has_hazard_at(cell: Vector2i) -> bool:
	for item in _active:
		var hazard: Interactable = item
		if is_instance_valid(hazard) and hazard.get_cell() == cell:
			return true
	return false


## 指定格在当前位置拓扑下是否可通过同层有效站位 + 真实路径维修（诊断/自检只读）。
func is_leak_cell_repairable(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	if _is_water_barrier_cell(cell):
		return false
	if _grid.get_cell_type(cell) != GridModel.CellType.FLOOR:
		return false
	var anchor: Vector2i = _resolve_access_anchor()
	if anchor.x < 0:
		return false
	return HullReach.is_repair_cell_reachable(_grid, _ops, cell, anchor, REACH_RADIUS)


func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## 配置危机维修进度条：未开始维修（progress <= 0）时隐藏底框，破窗条收拢并居中对齐窗口内部不探出窗外。
func _configure_hazard_bar(hazard: Interactable) -> void:
	if hazard == null or _grid == null:
		return
	var bar_bg: ColorRect = hazard.get("_bar_bg") as ColorRect
	var bar_fill: ColorRect = hazard.get("_bar_fill") as ColorRect
	if bar_bg == null:
		return
	var cell_size: float = float(_grid.cell_size)
	if hazard.get_kind() == &"window_threat":
		var bar_width: float = clampf(cell_size * 0.625, 24.0, maxf(cell_size - 16.0, 24.0))
		var bar_height: float = Interactable.BAR_HEIGHT
		bar_bg.position = Vector2((cell_size - bar_width) * 0.5, cell_size - bar_height - 4.0)
		bar_bg.size = Vector2(bar_width, bar_height)
		hazard.set("_bar_width", bar_width)
		if bar_fill != null:
			bar_fill.size = Vector2(bar_width * hazard.get_progress(), bar_height)
	_sync_hazard_bar_visibility(hazard)


func _sync_hazard_bar_visibility(hazard: Interactable) -> void:
	if hazard == null or not is_instance_valid(hazard):
		return
	var bar_bg: ColorRect = hazard.get("_bar_bg") as ColorRect
	if bar_bg != null:
		bar_bg.visible = hazard.get_progress() > 0.0 and not hazard.is_resolved()


## 确认 4 扇舷窗在网格里确实是 WINDOW 类型，否则撞窗威胁的判定会走偏。
func _validate_window_cells() -> void:
	for cell: Vector2i in _window_cells:
		if _grid.get_cell_type(cell) != GridModel.CellType.WINDOW:
			push_warning("HazardManager: 舷窗格 %s 不是 WINDOW 类型" % cell)


func export_state() -> Dictionary:
	var entries: Array = []
	for hazard: Interactable in _active:
		var cell := hazard.get_cell()
		entries.append([String(hazard.get_kind()), cell.x, cell.y, hazard.get_progress(), _ages.get(hazard.get_instance_id(), 0.0)])
	return {"active": entries, "phase": _phase, "running": _running, "survived": _survived,
		"hull": _hull, "repairs": _repairs, "timer": _spawn_timer, "index": _spawn_index,
		"rng": str(_rng.state), "serial": _hazard_serial,
		"mitigation_bank": _mitigation_bank, "daily_first_damage_used": _daily_first_damage_used,
		"evade_rng_state": str(_evade_rng.state)}


func import_state(data: Dictionary, legacy_windows := false) -> void:
	clear_all_hazards()
	_phase = int(data.phase)
	_running = data.running
	_survived = data.survived
	var raw_hull: int = int(data.hull)
	_hull = clampi(raw_hull, 0 if not _survived else 1, _hull_max)
	_repairs = int(data.repairs)
	_spawn_timer = data.timer
	_spawn_index = int(data.index)
	_rng.state = int(data.rng)
	# 第 6B 棒新增字段：全部按可选字段读取，旧档缺省安全回退，读档绝不经 set_phase 清零。
	var raw_bank: Variant = data.get("mitigation_bank", 0.0)
	_mitigation_bank = float(raw_bank) if (raw_bank is int or raw_bank is float) and is_finite(float(raw_bank)) else 0.0
	var raw_first: Variant = data.get("daily_first_damage_used", false)
	_daily_first_damage_used = raw_first if raw_first is bool else false
	var raw_evade: Variant = data.get("evade_rng_state", null)
	if raw_evade is String and not (raw_evade as String).strip_edges().is_empty():
		_evade_rng.state = int(raw_evade as String)
	elif raw_evade is int or raw_evade is float:
		_evade_rng.state = int(raw_evade)
	else:
		_evade_rng.seed = EVADE_RNG_SEED
	_dawn_flood_real_damage = false
	_hazard_serial = maxi(0, int(data.serial) - data.active.size())
	for entry: Array in data.active:
		var kind := StringName(entry[0])
		var cell := Vector2i(entry[1], entry[2])
		if kind == &"window_threat" and legacy_windows and not _is_outermost_window(cell):
			for side in [Vector2i.LEFT, Vector2i.RIGHT]:
				if _ops != null and _ops.has_inset_window(cell + side):
					cell += side
					break
			if not _is_outermost_window(cell):
				continue
		if _spawn_at_with_cap(kind, cell, data.active.size()):
			var hazard: Interactable = _active.back()
			hazard.repair(entry[3])
			_ages[hazard.get_instance_id()] = entry[4]
	EventBus.hull_changed.emit(_hull, _hull_max)
