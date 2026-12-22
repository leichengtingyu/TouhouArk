
class_name ScrapEconomy
extends Node
## 废料经济：M2 的建造货币。
##
## 职责边界：
## - 只管余额与收支，每次变化都通过 EventBus.scrap_changed 广播，界面自己订阅刷新。
## - 夜间奖励不直接找危机系统，而是订阅 EventBus 的既有信号（修好 / 过夜），
##   与危机系统保持解耦。

const SNAPSHOT_VERSION: int = 2
const DEFAULT_REPAIR_CAP: int = 25
const REASON_INITIAL: StringName = &"initial"
const REASON_BUILD: StringName = &"build"
const REASON_REFUND: StringName = &"refund"
const REASON_NIGHT_REPAIR: StringName = &"night_repair"
const REASON_NIGHT_SURVIVE: StringName = &"night_survive"
const REASON_HULL_REPAIR: StringName = &"hull_repair"
const REASON_EVENT: StringName = &"event"
## 第 6B 棒：日结算额外废料奖励（享受 scrap_gain_mult）。
const REASON_DAILY_BONUS: StringName = &"daily_bonus"
## 第 20 棒：白昼船员派遣收益（不进 scrap_gain_mult 白名单，独立结算）。
const REASON_DISPATCH: StringName = &"dispatch"

## 正向产出倍率白名单（仅这些正向收入享受 scrap_gain_mult）。
const GAIN_MULT_REASONS: Array[StringName] = [
	&"event", &"night_repair", &"night_survive", &"daily_bonus",
]

var _scrap: int = 0
var _spirit_jade: int = 0
var _enabled: bool = false
var _cycle: GameCycle
var _repair_cap: int = DEFAULT_REPAIR_CAP
var _repair_earned: int = 0
var _per_repair: int = 0
var _survive_night: int = 0
## 第 6B 棒：与 FloodSystem.get_stat_modifier_stack() 共享的同一修饰器栈引用。
## 严禁反向依赖 CrewSystem 或自行复制羁绊效果，只做纯求值。
var _shared_modifiers: ModifierStack = null


## 读取 M2 配置并接管夜间奖励。enabled = false 时只做记账不发奖励。
## starting_resource_mult 仅用于难度初始资源相对倍率；1.0 时与旧基线完全一致。
func setup(config: Dictionary, enabled: bool = true, cycle: GameCycle = null, starting_resource_mult: float = 1.0) -> void:
	var initial: Dictionary = ConfigLoader.get_dict(config, "initial")
	var resource_mult: float = maxf(starting_resource_mult, 0.0)
	var base_scrap: int = maxi(ConfigLoader.get_int(initial, "initial_scrap", 0), 0)
	_scrap = maxi(roundi(float(base_scrap) * resource_mult), 0) if not is_equal_approx(resource_mult, 1.0) else base_scrap
	if initial.has("initial_spirit_jade"):
		var base_jade: int = maxi(ConfigLoader.get_int(initial, "initial_spirit_jade", 0), 0)
		_spirit_jade = maxi(roundi(float(base_jade) * resource_mult), 0) if not is_equal_approx(resource_mult, 1.0) else base_jade
	else:
		_spirit_jade = 0

	var night_reward: Dictionary = ConfigLoader.get_dict(config, "night_reward")
	_cycle = cycle
	_repair_cap = maxi(int(night_reward.get("night_repair_scrap_cap", DEFAULT_REPAIR_CAP)), 0)
	_repair_earned = 0
	if not EventBus.night_started.is_connected(_on_night_started):
		EventBus.night_started.connect(_on_night_started)
	_per_repair = maxi(ConfigLoader.get_int(night_reward, "per_repair", 5), 0)
	_survive_night = maxi(ConfigLoader.get_int(night_reward, "survive_night", 15), 0)

	_enabled = enabled
	if not EventBus.hazard_resolved.is_connected(_on_hazard_resolved):
		EventBus.hazard_resolved.connect(_on_hazard_resolved)
	if not EventBus.night_report.is_connected(_on_night_report):
		EventBus.night_report.connect(_on_night_report)
	EventBus.scrap_changed.emit(_scrap, 0, REASON_INITIAL)
	EventBus.spirit_jade_changed.emit(_spirit_jade, 0, REASON_INITIAL)


func get_scrap() -> int:
	return _scrap


## 获取奉纳玉余额（第二货币，下限 0）。
func get_spirit_jade() -> int:
	return _spirit_jade


## 奉纳玉余额是否足够支付指定数量。
func can_spend_spirit_jade(amount: int) -> bool:
	return amount >= 0 and amount <= _spirit_jade


## 增减奉纳玉（带下限 0 防负保护），并广播 spirit_jade_changed。
func add_spirit_jade(amount: int, reason: StringName = REASON_EVENT) -> void:
	if amount == 0:
		return
	var prev: int = _spirit_jade
	_spirit_jade = maxi(_spirit_jade + amount, 0)
	var actual_delta: int = _spirit_jade - prev
	if actual_delta != 0:
		EventBus.spirit_jade_changed.emit(_spirit_jade, actual_delta, reason)


## 扣除奉纳玉。非法负数或余额不足返回 false 且不动账。
func spend_spirit_jade(amount: int, reason: StringName = REASON_EVENT) -> bool:
	if amount < 0:
		return false
	if amount == 0:
		return true
	if not can_spend_spirit_jade(amount):
		return false
	_spirit_jade -= amount
	EventBus.spirit_jade_changed.emit(_spirit_jade, -amount, reason)
	return true


## 余额够不够。
func can_afford(cost: int) -> bool:
	return cost <= _scrap


## 扣废料。余额不足返回 false 且不动账。
func spend_scrap(cost: int, reason: StringName) -> bool:
	if cost <= 0:
		return true
	if not can_afford(cost):
		return false
	_scrap -= cost
	EventBus.scrap_changed.emit(_scrap, -cost, reason)
	return true


## 注入共享修饰器栈（与 FloodSystem.get_stat_modifier_stack() 同一引用）。
func bind_shared_modifier_stack(stack: ModifierStack) -> void:
	_shared_modifiers = stack


## set_shared_modifier_stack 语义别名（独立测试组装入口/外部接线用）。
func set_shared_modifier_stack(stack: ModifierStack) -> void:
	_shared_modifiers = stack


## 当前注入的共享修饰器栈（未注入返回 null）。
func get_shared_modifier_stack() -> ModifierStack:
	return _shared_modifiers


## 共享修饰器栈求值（未注入时返回 base）。
func shared_eval(base_value: float, stat_key: StringName) -> float:
	if _shared_modifiers == null:
		return base_value
	return _shared_modifiers.evaluate(base_value, stat_key)


## 统一建造报价：base_cost <= 0 免费；> 0 时按 scrap_cost_mult 求值并至少为 1。
## 仅作用于约定的建造支出，事件扣款与船体维修保持独立协议。
func quote_build_cost(base_cost: int) -> int:
	if base_cost <= 0:
		return 0
	var mult: float = shared_eval(1.0, &"scrap_cost_mult")
	if not is_finite(mult):
		mult = 1.0
	mult = maxf(mult, 0.5)
	return maxi(1, roundi(float(base_cost) * mult))


func _is_gain_mult_reason(reason: StringName) -> bool:
	return GAIN_MULT_REASONS.has(reason)


## 计算正向收入经 scrap_gain_mult 后的实际入账额（非白名单原样返回）。
func _compute_gain_amount(amount: int, reason: StringName) -> int:
	if amount <= 0:
		return 0
	if not _is_gain_mult_reason(reason):
		return amount
	var mult: float = shared_eval(1.0, &"scrap_gain_mult")
	if not is_finite(mult):
		mult = 1.0
	mult = clampf(mult, 0.0, 2.0)
	return maxi(0, roundi(float(amount) * mult))


func _credit_scrap(amount: int, reason: StringName) -> void:
	if amount <= 0:
		return
	_scrap += amount
	EventBus.scrap_changed.emit(_scrap, amount, reason)


## 加废料。白名单来源（事件/抢修/过夜/日结算额外）享受正向产出倍率；
## REASON_REFUND / REASON_INITIAL / 建造失败回滚等绝不乘倍率。
func add_scrap(amount: int, reason: StringName) -> void:
	if amount <= 0:
		return
	_credit_scrap(_compute_gain_amount(amount, reason), reason)


func get_night_repair_scrap() -> int:
	return _repair_earned


func get_night_repair_cap() -> int:
	return _repair_cap


func _on_night_started(_day: int) -> void:
	_repair_earned = 0


func _on_hazard_resolved(_kind: StringName, _cell: Vector2i, outcome: StringName) -> void:
	if not _enabled:
		return
	if outcome == &"repaired":
		# 先按 scrap_gain_mult 算实际奖励，再按剩余额度截断；记入 _repair_earned 的必须是真实入账值。
		var computed: int = _compute_gain_amount(_per_repair, REASON_NIGHT_REPAIR)
		var headroom: int = maxi(_repair_cap - _repair_earned, 0)
		var credited: int = mini(computed, headroom)
		if credited <= 0:
			return
		_repair_earned += credited
		_credit_scrap(credited, REASON_NIGHT_REPAIR)


func _on_night_report(_repairs: int, survived: bool) -> void:
	if not _enabled:
		return
	# 战报仍表示船体存活，跳过只取消过夜奖励。
	if survived and (_cycle == null or not _cycle.was_night_skipped):
		add_scrap(_survive_night, REASON_NIGHT_SURVIVE)
		# 日结算额外废料：沿用存活且未跳夜的奖励条件，bonus > 0 才入账（享受 scrap_gain_mult）。
		var raw_bonus: float = shared_eval(0.0, &"scrap_daily_bonus")
		var bonus: int = roundi(clampf(raw_bonus, 0.0, 12.0)) if is_finite(raw_bonus) else 0
		if bonus > 0:
			add_scrap(bonus, REASON_DAILY_BONUS)


## —— 纯数据序列化（为长局巨舰存档预留）——

## 导出余额与奖励参数。
func serialize() -> Dictionary:
	return {
		"version": SNAPSHOT_VERSION,
		"scrap": _scrap,
		"spirit_jade": _spirit_jade,
		"enabled": _enabled,
		"night_repair_scrap_cap": _repair_cap,
		"night_repair_scrap": _repair_earned,
		"per_repair": _per_repair,
		"survive_night": _survive_night,
	}


## 从 serialize() 的数据还原余额与奖励参数（兼容旧快照默认 spirit_jade = 0）。返回是否还原成功。
func deserialize(data: Dictionary) -> bool:
	if not data.has("scrap"):
		push_error("ScrapEconomy: deserialize 缺少 scrap 字段")
		return false
	_scrap = maxi(int(data.get("scrap", 0)), 0)
	_spirit_jade = maxi(int(data.get("spirit_jade", 0)), 0)
	_enabled = bool(data.get("enabled", _enabled))
	_repair_cap = maxi(int(data.get("night_repair_scrap_cap", _repair_cap)), 0)
	_repair_earned = clampi(int(data.get("night_repair_scrap", 0)), 0, _repair_cap)
	_per_repair = maxi(int(data.get("per_repair", _per_repair)), 0)
	_survive_night = maxi(int(data.get("survive_night", _survive_night)), 0)
	EventBus.scrap_changed.emit(_scrap, 0, REASON_INITIAL)
	EventBus.spirit_jade_changed.emit(_spirit_jade, 0, REASON_INITIAL)
	return true


## 导出废料余额快照。
func export_snapshot() -> Dictionary:
	return serialize()


## 从快照原子还原废料余额。
func restore_snapshot(data: Dictionary) -> bool:
	return deserialize(data)


## 导出版本化局内双货币状态快照。
func export_state() -> Dictionary:
	return serialize()


## 从版本化快照还原双货币状态（兼容旧快照默认 spirit_jade = 0）。
func import_state(data: Dictionary) -> bool:
	return deserialize(data)
