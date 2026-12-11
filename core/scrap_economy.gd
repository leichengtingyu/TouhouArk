
class_name ScrapEconomy
extends Node
## 废料经济：M2 的建造货币。
##
## 职责边界：
## - 只管余额与收支，每次变化都通过 EventBus.scrap_changed 广播，界面自己订阅刷新。
## - 夜间奖励不直接找危机系统，而是订阅 EventBus 的既有信号（修好 / 过夜），
##   与危机系统保持解耦。

const REASON_INITIAL: StringName = &"initial"
const REASON_BUILD: StringName = &"build"
const REASON_REFUND: StringName = &"refund"
const REASON_NIGHT_REPAIR: StringName = &"night_repair"
const REASON_NIGHT_SURVIVE: StringName = &"night_survive"
const REASON_HULL_REPAIR: StringName = &"hull_repair"

var _scrap: int = 0
var _enabled: bool = false
var _per_repair: int = 0
var _survive_night: int = 0


## 读取 M2 配置并接管夜间奖励。enabled = false 时只做记账不发奖励。
func setup(config: Dictionary, enabled: bool = true) -> void:
	var initial: Dictionary = ConfigLoader.get_dict(config, "initial")
	_scrap = maxi(ConfigLoader.get_int(initial, "initial_scrap", 0), 0)

	var night_reward: Dictionary = ConfigLoader.get_dict(config, "night_reward")
	_per_repair = maxi(ConfigLoader.get_int(night_reward, "per_repair", 5), 0)
	_survive_night = maxi(ConfigLoader.get_int(night_reward, "survive_night", 15), 0)

	_enabled = enabled
	EventBus.hazard_resolved.connect(_on_hazard_resolved)
	EventBus.night_report.connect(_on_night_report)
	EventBus.scrap_changed.emit(_scrap, 0, REASON_INITIAL)


func get_scrap() -> int:
	return _scrap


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


## 加废料。
func add_scrap(amount: int, reason: StringName) -> void:
	if amount <= 0:
		return
	_scrap += amount
	EventBus.scrap_changed.emit(_scrap, amount, reason)


func _on_hazard_resolved(_kind: StringName, _cell: Vector2i, outcome: StringName) -> void:
	if not _enabled:
		return
	if outcome == &"repaired":
		add_scrap(_per_repair, REASON_NIGHT_REPAIR)


func _on_night_report(_repairs: int, survived: bool) -> void:
	if not _enabled:
		return
	if survived:
		add_scrap(_survive_night, REASON_NIGHT_SURVIVE)


## —— 纯数据序列化（为长局巨舰存档预留）——

## 导出余额与奖励参数。
func serialize() -> Dictionary:
	return {
		"scrap": _scrap,
		"enabled": _enabled,
		"per_repair": _per_repair,
		"survive_night": _survive_night,
	}


## 从 serialize() 的数据还原余额与奖励参数。返回是否还原成功。
func deserialize(data: Dictionary) -> bool:
	if not data.has("scrap"):
		push_error("ScrapEconomy: deserialize 缺少 scrap 字段")
		return false
	_scrap = maxi(int(data.get("scrap", 0)), 0)
	_enabled = bool(data.get("enabled", _enabled))
	_per_repair = maxi(int(data.get("per_repair", _per_repair)), 0)
	_survive_night = maxi(int(data.get("survive_night", _survive_night)), 0)
	EventBus.scrap_changed.emit(_scrap, 0, REASON_INITIAL)
	return true


## 导出废料余额快照。
func export_snapshot() -> Dictionary:
	return serialize()


## 从快照原子还原废料余额。
func restore_snapshot(data: Dictionary) -> bool:
	return deserialize(data)
