extends RefCounted

var config := ConfigLoader.load_dict("res://data/voyage_config.json")
var voyage_mode := "standard"
var has_won_standard := false
var capsize_timer := 0.0
var run_state := "running"
var end_reason := ""
var survived_days := 0
var jade_earned := 0
var night_damaged := false
var last_hull := -1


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
	var periods := ceili(float(day - target()) / interval())
	var rate := 1.0 + periods * float(curve.step_mult)
	return minf(curve.max_mult, rate * float(curve.climax_mult if climax(day) else 1.0))


static func weighted(compartments: Array) -> float:
	var cells := 0
	var water := 0.0
	for room: FloodSystem.Compartment in compartments:
		cells += room.cells.size()
		water += room.cells.size() * room.level
	return water / cells / 100.0 if cells else 0.0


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
	return {"voyage_mode": voyage_mode, "has_won_standard": has_won_standard,
		"capsize_timer": capsize_timer, "run_state": run_state, "end_reason": end_reason,
		"survived_days": survived_days, "jade_earned": jade_earned, "night_damaged": night_damaged}


func import_state(data: Dictionary) -> void:
	voyage_mode = data.get("voyage_mode", "standard")
	has_won_standard = data.get("has_won_standard", false)
	capsize_timer = data.get("capsize_timer", 0.0)
	run_state = data.get("run_state", "running")
	end_reason = data.get("end_reason", "")
	survived_days = int(data.get("survived_days", 0))
	jade_earned = int(data.get("jade_earned", 0))
	night_damaged = data.get("night_damaged", false)
