class_name GameCycle
extends Node
## 昼夜循环状态机：DAY -> NIGHT -> SUMMARY -> DAY（day_index + 1）-> ...
##
## 职责：
## - 按配置时长倒计时，推进阶段并通过 EventBus 广播；
## - 不生成危机、不做结算内容，只回答“现在是什么阶段、还剩多久”。
##
## 用法：
##     var cycle: GameCycle = GameCycle.new()
##     add_child(cycle)
##     cycle.setup(ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH))
##     cycle.start()
##
## 倒计时只认 advance(delta) 累计的时间：阶段切换时多出来的零头会结转到下一阶段，
## 不会因为帧率波动丢时间，也不会卡死在某个阶段。

enum Phase {
	DAY = 0,
	NIGHT = 1,
	SUMMARY = 2,
}

const MIN_DURATION: float = 0.1
const MAX_DURATION: float = 3600.0
## 浮点容差：倒计时残差小于该值即视为阶段已结束（0.1 毫秒）。
## 没有它，45.0 - 44.9 - 0.1 这类累加会停在 +1.42e-15，阶段永远跨不过 0。
const TIME_EPSILON: float = 0.0001

var day_duration: float = MIN_DURATION
var night_duration: float = MIN_DURATION
var summary_duration: float = MIN_DURATION

var phase: Phase = Phase.DAY
var day_index: int = 1
var time_left: float = 0.0
var was_night_skipped: bool = false
var is_running: bool = false

var _last_tick_second: int = -1

## 白昼是否自动倒计时推进。M1 默认开启；M2 可关闭为“手动规划”。
var _day_timer_enabled: bool = true


func _ready() -> void:
	set_process(false)


## 从 m1_config.json 的 "cycle" 段读取各阶段时长。应在 start() 之前调用。
## night_scale 仅用于难度相对倍率；1.0 时严格沿用配置原值。
func setup(config: Dictionary, night_scale: float = 1.0) -> void:
	var cycle: Dictionary = ConfigLoader.get_dict(config, "cycle")
	day_duration = _sanitize_duration(ConfigLoader.get_float(cycle, "day_seconds", 0.0), "day_seconds")
	night_duration = _sanitize_duration(ConfigLoader.get_float(cycle, "night_seconds", 0.0), "night_seconds")
	summary_duration = _sanitize_duration(ConfigLoader.get_float(cycle, "summary_seconds", 0.0), "summary_seconds")
	if not is_equal_approx(night_scale, 1.0):
		night_duration = _sanitize_duration(night_duration * maxf(night_scale, MIN_DURATION), "night_seconds")


## 设置白昼是否自动倒计时推进。关闭后白昼不会自动进入黑夜（由外部手动切换）。
func set_day_timer_enabled(enabled: bool) -> void:
	_day_timer_enabled = enabled


## 白昼是否自动倒计时推进。
func is_day_timer_enabled() -> bool:
	return _day_timer_enabled


## 从第 1 天白昼开始计时。
func start() -> void:
	day_index = 1
	is_running = true
	set_process(true)
	_enter_phase(Phase.DAY, 0.0)


## 停止计时（不重置当前阶段）。
func stop() -> void:
	is_running = false
	set_process(false)


var simulation_clock: Callable


func _process(delta: float) -> void:
	if simulation_clock.is_valid():
		delta = simulation_clock.call(delta)
		if delta <= 0.0:
			return
	advance(delta)


## 推进倒计时。测试可直接调用它手动驱动时间。
func advance(delta: float) -> void:
	if not is_running or delta <= 0.0:
		return
	# 手动模式：白昼不自动推进，等玩家点“进入黑夜”。
	if phase == Phase.DAY and not _day_timer_enabled:
		return

	time_left -= delta
	if time_left <= TIME_EPSILON:
		_advance_phase(maxf(-time_left, 0.0))
		return

	var seconds_left: int = ceili(time_left)
	if seconds_left != _last_tick_second:
		_last_tick_second = seconds_left
		EventBus.countdown_tick.emit(phase, seconds_left)


## 立刻跳到下一阶段（调试 / 测试用）。未启动时忽略。
func force_next_phase() -> void:
	if not is_running:
		push_warning("GameCycle: 尚未 start()，忽略 force_next_phase()")
		return
	was_night_skipped = phase == Phase.NIGHT
	_advance_phase(0.0)


## 当前阶段总时长。
func get_phase_duration() -> float:
	return _get_duration(phase)


## 当前阶段已经过去的比例（0.0 ~ 1.0）。
func get_progress() -> float:
	var duration: float = _get_duration(phase)
	if duration <= 0.0:
		return 0.0
	return clampf(1.0 - time_left / duration, 0.0, 1.0)


static func get_phase_name(value: Phase) -> StringName:
	match value:
		Phase.DAY:
			return &"DAY"
		Phase.NIGHT:
			return &"NIGHT"
		Phase.SUMMARY:
			return &"SUMMARY"
	return &"UNKNOWN"


func _advance_phase(overflow: float) -> void:
	match phase:
		Phase.DAY:
			_enter_phase(Phase.NIGHT, overflow)
		Phase.NIGHT:
			_enter_phase(Phase.SUMMARY, overflow)
		Phase.SUMMARY:
			day_index += 1
			_enter_phase(Phase.DAY, overflow)


func _enter_phase(next_phase: Phase, overflow: float) -> void:
	var previous_phase: Phase = phase
	if next_phase != Phase.SUMMARY:
		was_night_skipped = false
	phase = next_phase
	time_left = maxf(_get_duration(next_phase) - overflow, 0.0)
	_last_tick_second = -1

	EventBus.phase_changed.emit(phase, previous_phase)
	match phase:
		Phase.DAY:
			EventBus.day_started.emit(day_index)
		Phase.NIGHT:
			EventBus.night_started.emit(day_index)
		Phase.SUMMARY:
			EventBus.summary_started.emit(day_index)


func _get_duration(target_phase: Phase) -> float:
	match target_phase:
		Phase.DAY:
			return day_duration
		Phase.NIGHT:
			return night_duration
		Phase.SUMMARY:
			return summary_duration
	return MIN_DURATION


## —— 纯数据序列化（为长局巨舰存档预留）——

## 导出当前阶段、天数与各阶段时长。
func serialize() -> Dictionary:
	return {
		"day_duration": day_duration,
		"night_duration": night_duration,
		"summary_duration": summary_duration,
		"phase": int(phase),
		"day_index": day_index,
		"time_left": time_left,
		"was_night_skipped": was_night_skipped,
		"is_running": is_running,
		"day_timer_enabled": _day_timer_enabled,
	}


## 从 serialize() 的数据还原阶段机状态。返回是否还原成功。
func deserialize(data: Dictionary) -> bool:
	if not data.has("phase") or not data.has("day_index"):
		push_error("GameCycle: deserialize 缺少 phase / day_index")
		return false
	day_duration = _sanitize_duration(float(data.get("day_duration", day_duration)), "day_seconds")
	night_duration = _sanitize_duration(float(data.get("night_duration", night_duration)), "night_seconds")
	summary_duration = _sanitize_duration(float(data.get("summary_duration", summary_duration)), "summary_seconds")
	phase = clampi(int(data.get("phase", Phase.DAY)), Phase.DAY, Phase.SUMMARY) as Phase
	day_index = maxi(int(data.get("day_index", 1)), 1)
	time_left = maxf(float(data.get("time_left", 0.0)), 0.0)
	_day_timer_enabled = bool(data.get("day_timer_enabled", _day_timer_enabled))
	was_night_skipped = phase == Phase.SUMMARY and bool(data.get("was_night_skipped", false))
	is_running = bool(data.get("is_running", false))
	_last_tick_second = -1
	set_process(is_running)
	return true


func _sanitize_duration(value: float, key: String) -> float:
	if value < MIN_DURATION or value > MAX_DURATION:
		push_error("GameCycle: 时长 %s=%s 超出范围，已钳制为 %s" % [
			key, value, clampf(value, MIN_DURATION, MAX_DURATION)
		])
		return clampf(value, MIN_DURATION, MAX_DURATION)
	return value
