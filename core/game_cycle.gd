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
var is_running: bool = false

var _last_tick_second: int = -1


func _ready() -> void:
	set_process(false)


## 从 m1_config.json 的 "cycle" 段读取各阶段时长。应在 start() 之前调用。
func setup(config: Dictionary) -> void:
	var cycle: Dictionary = ConfigLoader.get_dict(config, "cycle")
	day_duration = _sanitize_duration(ConfigLoader.get_float(cycle, "day_seconds", 0.0), "day_seconds")
	night_duration = _sanitize_duration(ConfigLoader.get_float(cycle, "night_seconds", 0.0), "night_seconds")
	summary_duration = _sanitize_duration(ConfigLoader.get_float(cycle, "summary_seconds", 0.0), "summary_seconds")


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


func _process(delta: float) -> void:
	advance(delta)


## 推进倒计时。测试可直接调用它手动驱动时间。
func advance(delta: float) -> void:
	if not is_running or delta <= 0.0:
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


func _sanitize_duration(value: float, key: String) -> float:
	if value < MIN_DURATION or value > MAX_DURATION:
		push_error("GameCycle: 时长 %s=%s 超出范围，已钳制为 %s" % [
			key, value, clampf(value, MIN_DURATION, MAX_DURATION)
		])
		return clampf(value, MIN_DURATION, MAX_DURATION)
	return value
