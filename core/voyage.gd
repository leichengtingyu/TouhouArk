extends RefCounted

var config := ConfigLoader.load_dict("res://data/voyage_config.json")
var voyage_mode := "standard"
var difficulty_id: String = "normal"
var has_won_standard := false
var capsize_timer := 0.0
var run_state := "running"
var end_reason := ""
var survived_days := 0
var jade_earned := 0
var night_damaged := false
var last_hull := -1
## v0.2 第一拍（第 19 棒）：可选累计履历（不入必填校验、不入建造撤销快照）。
## 旧档缺失这 3 个字段时 history_incomplete 置 true，结算卷轴据此附注「旧档履历自本次载入起统计」。
var leaks_repaired := 0
var windows_repaired := 0
var manual_breaker_resets := 0
var history_incomplete := false
var _difficulty_profile: Dictionary = {}


func set_difficulty(id: String) -> void:
	difficulty_id = Difficulty.normalize_id(id)
	_difficulty_profile = Difficulty.profile(difficulty_id)


func target() -> int:
	return int(config.modes.standard.target_victory_day)


func interval() -> int:
	return int(config.modes[voyage_mode].climax_interval_days)


func finale(day: int) -> bool:
	return config.modes[voyage_mode].enable_victory and day == target()


func climax(day: int) -> bool:
	return finale(day) or day % interval() == 0


func pressure(day: int) -> float:
	if finale(day):
		return config.endgame_night.spawn_rate_mult
	if voyage_mode != "endless" or day <= target():
		return 1.0
	var curve: Dictionary = config.endless_scaling
	var slope: float = 1.0
	var cap: float = float(curve.get("max_mult", 1.8))
	if not _difficulty_profile.is_empty() and difficulty_id != "normal":
		slope = Difficulty.mult(difficulty_id, "endless_slope_mult")
		var raw_cap: Variant = _difficulty_profile.get("endless_cap", null)
		if typeof(raw_cap) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(raw_cap)):
			cap = maxf(float(raw_cap), 1.0)
	var periods := ceili(float(day - target()) / interval())
	var rate := 1.0 + periods * float(curve.step_mult) * slope
	return minf(cap, rate * float(curve.climax_mult if climax(day) else 1.0))


## 终局加压夜：仅标准航程 D9 终局大异变夜，以及无尽 D12/15/18+ 复合高峰夜（超越通关目标后的高潮夜）。
func is_endgame_pressure_night(day: int) -> bool:
	if voyage_mode == "endless":
		return day > target() and climax(day)
	return finale(day)


## 终局夜额外刷洞倍率（读 voyage_config.endgame_pressure.spawn_rate_mult，默认 ×1.20）。
func endgame_spawn_mult() -> float:
	var ep: Variant = config.get("endgame_pressure", {})
	if ep is Dictionary:
		var raw: Variant = (ep as Dictionary).get("spawn_rate_mult", 1.2)
		if typeof(raw) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(raw)) and float(raw) > 0.0:
			return float(raw)
	return 1.2


## 终局夜有效并发危机上限临时加成（读 voyage_config.endgame_pressure.extra_max_concurrent，默认 +1）。
func endgame_extra_concurrent() -> int:
	var ep: Variant = config.get("endgame_pressure", {})
	if ep is Dictionary:
		var raw: Variant = (ep as Dictionary).get("extra_max_concurrent", 1)
		if typeof(raw) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(raw)):
			return maxi(int(raw), 0)
	return 1


## 当夜高潮/终局奉纳玉奖励：四档难度（含 normal）统一读取 difficulty_config.json 显式整数表，
## 缺省时回退到 voyage_config.climax_rewards 安全默认值。
func climax_reward(day: int, no_damage: bool) -> Dictionary:
	var rewards: Dictionary = config.climax_rewards
	var base_cfg: int = maxi(int(rewards.get("survive_spirit_jade", 0)), 0)
	var bonus_cfg: int = maxi(int(rewards.get("no_damage_bonus_spirit_jade", 0)), 0)
	if _difficulty_profile.is_empty():
		return {"base": base_cfg, "bonus": bonus_cfg if no_damage else 0}
	if difficulty_id == "normal" and (base_cfg != 1 or bonus_cfg != 1):
		return {"base": base_cfg, "bonus": bonus_cfg if no_damage else 0}
	var base: int = base_cfg
	var bonus: int = bonus_cfg if no_damage else 0
	if day == 9 and voyage_mode == "standard":
		var legacy_base: int = Difficulty.orbs(difficulty_id, "day9_base_orbs", base_cfg)
		var legacy_bonus: int = Difficulty.orbs(difficulty_id, "day9_no_damage_bonus_orbs", bonus_cfg)
		base = Difficulty.orbs(difficulty_id, "day9_base_jade", legacy_base)
		bonus = Difficulty.orbs(difficulty_id, "day9_flawless_jade", legacy_bonus) if no_damage else 0
	else:
		base = Difficulty.orbs(difficulty_id, "climax_base_jade", base_cfg)
		bonus = Difficulty.orbs(difficulty_id, "climax_flawless_jade", bonus_cfg) if no_damage else 0
	return {"base": base, "bonus": bonus}


static func _scale_reward(value: int, reward_mult: float) -> int:
	if value <= 0:
		return 0
	if is_equal_approx(reward_mult, 1.0):
		return value
	var raw: float = float(value) * maxf(reward_mult, 0.0)
	if reward_mult < 1.0:
		return maxi(floori(raw), 0)
	return maxi(ceili(raw), 0)


static func weighted(compartments: Array) -> float:
	var cells := 0
	var water := 0.0
	for room: FloodSystem.Compartment in compartments:
		cells += room.cells.size()
		water += room.volume()
	return water / float(cells) if cells else 0.0


func remaining() -> float:
	return maxf(0.0, config.sinking.flood_capsize_duration_sec - capsize_timer)


func tick(ratio: float, dt: float) -> bool:
	if run_state != "running":
		return false
	var rules: Dictionary = config.sinking
	if ratio < rules.flood_capsize_threshold:
		capsize_timer = maxf(0.0, capsize_timer - dt * rules.flood_capsize_decay_rate)
		return false
	capsize_timer = minf(capsize_timer + dt, rules.flood_capsize_duration_sec)
	return remaining() <= 0.0


func export_state() -> Dictionary:
	return {"voyage_mode": voyage_mode, "difficulty_id": difficulty_id, "has_won_standard": has_won_standard,
		"capsize_timer": capsize_timer, "run_state": run_state, "end_reason": end_reason,
		"survived_days": survived_days, "jade_earned": jade_earned, "night_damaged": night_damaged,
		"leaks_repaired": leaks_repaired, "windows_repaired": windows_repaired,
		"manual_breaker_resets": manual_breaker_resets, "history_incomplete": history_incomplete}


## 可选履历计数的安全解析：非数字 / 非有限 / 负数 / 缺失一律回退 0。
static func _safe_history_count(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 0
	var value: float = float(raw)
	if not is_finite(value) or value < 0.0:
		return 0
	return int(value)


func import_state(data: Dictionary) -> void:
	voyage_mode = data.get("voyage_mode", "standard")
	set_difficulty(str(data.get("difficulty_id", "normal")))
	has_won_standard = data.get("has_won_standard", false)
	capsize_timer = data.get("capsize_timer", 0.0)
	run_state = data.get("run_state", "running")
	end_reason = data.get("end_reason", "")
	survived_days = int(data.get("survived_days", 0))
	jade_earned = int(data.get("jade_earned", 0))
	night_damaged = data.get("night_damaged", false)
	leaks_repaired = _safe_history_count(data.get("leaks_repaired", null))
	windows_repaired = _safe_history_count(data.get("windows_repaired", null))
	manual_breaker_resets = _safe_history_count(data.get("manual_breaker_resets", null))
	var missing_history := false
	for key: String in ["leaks_repaired", "windows_repaired", "manual_breaker_resets"]:
		if not data.has(key):
			missing_history = true
			continue
		var raw: Variant = data[key]
		if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
			missing_history = true
		elif not is_finite(float(raw)) or float(raw) < 0.0:
			missing_history = true
	var raw_incomplete: Variant = data.get("history_incomplete", false)
	history_incomplete = (raw_incomplete is bool and bool(raw_incomplete)) or missing_history
