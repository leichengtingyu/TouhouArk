class_name SeaMonsterSystem
extends RefCounted
## The caller supplies simulation time, route eligibility and the final layout.
## Context: run_seed, day, voyage_mode, encounter_tags, risky_selected,
## peak_night, compound_active, night_seconds, candidate_sides.
## Layout entries: counter_tags, traits, side, powered, prepared_chips,
## optional instance_key. Prepared chips have already been paid for in daylight.
## Commands are ordered, with independent source_id values for timed effects.
## On disabling, drain take_cleanup_commands() even while tick is bypassed.

enum Phase { IDLE, TELEGRAPH, STRIKE, SUSTAINED, RETREAT }
const SOURCE_PREFIX := "sea_monster/"

var enabled: bool = false:
	set(value):
		if enabled and not value:
			_finish(_pending_cleanup)
		enabled = value

var registry: SeaMonsterCardRegistry
var _last_day: int = 0
var _night: Dictionary = {}
var _card: Dictionary = {}
var _pending_cleanup: Array[Dictionary] = []


func _init(cards: SeaMonsterCardRegistry = null) -> void:
	registry = cards if cards != null else SeaMonsterCardRegistry.new()
	if cards == null:
		registry.load_from_file()


func get_phase() -> Phase:
	return int(_night.get("phase", Phase.IDLE)) as Phase


## Other daytime chips may consume the same paid marker during the night.
## Keep this narrow ledger field current without resampling the layout.
func refresh_prepared_chips(layout: Array) -> void:
	if not enabled or _night.is_empty():
		return
	var markers := {}
	for item: Dictionary in layout:
		markers[str(item.get("instance_key", ""))] = _strings(item.get("prepared_chips", []))
	for facility: Dictionary in _night.layout:
		if not facility.instance_key.is_empty():
			facility.prepared_chips = markers.get(facility.instance_key, []).duplicate()



func on_night_start(context: Dictionary, layout: Array = []) -> Array[Dictionary]:
	var commands: Array[Dictionary] = []
	if not enabled:
		return commands
	var day: Variant = context.get("day", 0)
	var duration: Variant = context.get("night_seconds", 0.0)
	if not SeaMonsterCardRegistry.nonnegative(day) or day != floor(day) or day <= _last_day:
		return commands
	_finish(commands)
	_last_day = int(day)
	if not SeaMonsterCardRegistry.nonnegative(duration) or duration <= 0.0:
		return commands
	var route_allowed: bool = context.get("risky_selected", false) == true
	var endless_peak: bool = context.get("voyage_mode") == "endless" and context.get("peak_night", false) == true
	if not route_allowed and not endless_peak:
		return commands
	var candidates := registry.get_eligible_cards(context)
	if candidates.is_empty():
		return commands
	var run_seed := int(context.get("run_seed", 0))
	var pick_rng := EventSystem.create_domain_rng(run_seed, _last_day, "sea_monster_pick")
	_card = _weighted_pick(candidates, pick_rng)
	var beat_rng := EventSystem.create_domain_rng(run_seed, _last_day, "sea_monster_beat")
	var side: String = _card.attack_side
	if side == "random":
		side = ["left", "right"][beat_rng.randi_range(0, 1)]
	var durations: Array[float] = []
	var jitter: float = _card.phase_jitter_sec
	for phase: String in SeaMonsterCardRegistry.PHASES:
		var seconds: float = _card.phases[phase]
		if jitter > 0.0 and seconds > 0.0:
			seconds = maxf(0.0, seconds + beat_rng.randf_range(-jitter, jitter))
		durations.append(seconds)
	_night = {
		"day": _last_day, "encounter_seed": str(beat_rng.seed), "card_id": _card.id,
		"phase": Phase.TELEGRAPH, "phase_remaining": durations[0], "durations": durations,
		"night_remaining": float(duration), "side": side,
		"silhouette_only": context.get("compound_active", false) == true,
		"layout": _normalize_layout(layout), "candidate_sides": _strings(context.get("candidate_sides", [])),
		"endless": context.get("voyage_mode") == "endless", "elapsed": 0.0,
		"preparation_used": false, "active": {},
	}
	_enter_phase(commands)
	commands.append_array(tick(0.0))
	return commands


static func _weighted_pick(cards: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	# Scale before summing so even very large finite weights cannot overflow.
	var maximum := 0.0
	for card: Dictionary in cards:
		maximum = maxf(maximum, card.weight)
	var total := 0.0
	for card: Dictionary in cards:
		total += card.weight / maximum
	var roll := rng.randf() * total
	for card: Dictionary in cards:
		roll -= card.weight / maximum
		if roll < 0.0:
			return card
	return cards.back()


func tick(delta: float, paused: bool = false, compound_active: bool = false, anchor_resolved: bool = false) -> Array[Dictionary]:
	var commands: Array[Dictionary] = []
	if not enabled or _night.is_empty() or paused or not is_finite(delta) or delta < 0.0:
		return commands
	if compound_active and not _night.silhouette_only:
		_night.silhouette_only = true
		_clear_active(commands)
	if anchor_resolved:
		for source: String in _night.active.keys():
			if _night.active[source].get("ends_on_repair", false):
				_clear_source(source, commands)
	var remaining := delta
	while not _night.is_empty():
		var step := minf(remaining, minf(_night.phase_remaining, _night.night_remaining))
		for source: String in _night.active.keys():
			step = minf(step, _night.active[source].duration_sec)
		var repeat_at := float(_night.get("repeat_at", -1.0))
		if not _night.silhouette_only and repeat_at >= 0.0 and get_phase() == Phase.SUSTAINED:
			step = minf(step, maxf(0.0, _night.phase_remaining - repeat_at))
		_night.elapsed = float(_night.get("elapsed", 0.0)) + step
		remaining -= step
		_night.phase_remaining -= step
		_night.night_remaining -= step
		for source: String in _night.active.keys():
			_night.active[source].duration_sec -= step
			if _night.active[source].duration_sec <= 0.0:
				_clear_source(source, commands)
		if _night.night_remaining <= 0.0:
			_finish(commands)
		elif _night.phase_remaining <= 0.0:
			if get_phase() == Phase.RETREAT:
				_finish(commands)
			else:
				_night.phase += 1
				_night.phase_remaining = _night.durations[_night.phase - 1]
				_enter_phase(commands)
		elif get_phase() == Phase.SUSTAINED and _night.phase_remaining <= repeat_at and not _night.silhouette_only:
			for action: Dictionary in _card.actions:
				if action.id == _night.get("repeat_id") and action.has("impact"):
					commands.append({"type": "repeat_impact", "side": _night.side, "impact": action.impact})
			_night.erase("repeat_at")
			_night.erase("repeat_id")
		elif remaining <= 0.0:
			break
	return commands


func _enter_phase(commands: Array[Dictionary]) -> void:
	if get_phase() == Phase.RETREAT:
		_clear_active(commands)
	if get_phase() == Phase.SUSTAINED and _night.has("repel_after"):
		_night.phase_remaining = minf(_night.phase_remaining, _night.repel_after)
	if _night.silhouette_only:
		return
	var phase: String = SeaMonsterCardRegistry.PHASES[_night.phase - 1]
	for action: Dictionary in _card.actions:
		if action.phase != phase:
			continue
		if action.get("requires_side_candidate", false) and not _night.candidate_sides.has(_night.side):
			continue
		var resolved := _counter_action(action, commands)
		if resolved.is_empty():
			continue
		resolved["source_id"] = _source_prefix() + action.id
		resolved["side"] = _night.side
		if resolved.has("duration_sec"):
			var until_retreat: float = _night.phase_remaining
			for index: int in range(_night.phase, Phase.SUSTAINED):
				until_retreat += _night.durations[index]
			resolved.duration_sec = minf(resolved.duration_sec, minf(until_retreat, _night.night_remaining))
			if resolved.duration_sec <= 0.0:
				continue
			_night.active[resolved.source_id] = resolved.duplicate(true)
		var impact: Dictionary = resolved.get("impact", {})
		var delay := float(impact.get("endless_repeat_sec", 0.0))
		if _night.get("endless", false) and delay > 0 and delay < _night.durations[2]:
			_night.repeat_at = _night.durations[2] - delay
			_night.repeat_id = action.id
		commands.append(resolved)


## First matching permanent rule wins; a prep rule can consume only the
## single daily chip, and only for an action that survived permanent defense.
func _counter_action(action: Dictionary, commands: Array[Dictionary]) -> Dictionary:
	for rule: Dictionary in _card.counter_rules:
		if rule.action_id == action.id and rule.get("prep_tag", "") == "":
			if not _matching_facility(rule).is_empty():
				return _counter_result(action, rule, commands)
	if not _night.preparation_used:
		for rule: Dictionary in _card.counter_rules:
			var prep: String = rule.get("prep_tag", "")
			if rule.action_id != action.id or prep.is_empty():
				continue
			var facility := _matching_facility(rule)
			if facility.is_empty():
				continue
			_night.preparation_used = true
			commands.append({"type": "consume_preparation", "prep_tag": prep, "instance_key": facility.instance_key, "day": _night.day})
			return _counter_result(action, rule, commands)
	return action.duplicate(true)


func _matching_facility(rule: Dictionary) -> Dictionary:
	var side: String = rule.get("side", "any")
	if side == "attack":
		side = _night.side
		if side == "any":
			return {}
	for facility: Dictionary in _night.layout:
		if side != "any" and facility.side != side:
			continue
		if rule.get("requires_power", false) and not facility.powered:
			continue
		if not SeaMonsterCardRegistry.overlaps(rule.get("counter_tags", []), facility.counter_tags) and not SeaMonsterCardRegistry.overlaps(rule.get("traits", []), facility.traits):
			continue
		var prep: String = rule.get("prep_tag", "")
		if prep.is_empty() or facility.prepared_chips.has(prep):
			return facility
	return {}


func _counter_result(action: Dictionary, rule: Dictionary, commands: Array[Dictionary]) -> Dictionary:
	if rule.has("banner"):
		_night.counter_time = _night.elapsed
		_night.banner = rule.banner
		commands.append({"type": "counter", "message": rule.banner})
	if rule.has("repel_after"):
		_night.repel_after = float(rule.repel_after)
	return _apply_rule(action, rule)


static func _apply_rule(action: Dictionary, rule: Dictionary) -> Dictionary:
	match rule.get("effect", "block"):
		"shorten":
			var result := action.duplicate(true)
			if result.has("duration_sec"):
				result.duration_sec = minf(result.duration_sec, rule.duration_sec)
			return result
		"replace":
			return rule.replacement.duplicate(true)
	return {}


static func _strings(raw: Variant) -> Array:
	return raw.duplicate() if SeaMonsterCardRegistry.string_array(raw) else []


static func _normalize_layout(layout: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Variant in layout:
		if not item is Dictionary:
			continue
		var side: Variant = item.get("side", "any")
		result.append({
			"counter_tags": _strings(item.get("counter_tags", [])), "traits": _strings(item.get("traits", [])),
			"side": side if side in SeaMonsterCardRegistry.SIDES else "any",
			"powered": item.get("powered", false) == true, "prepared_chips": _strings(item.get("prepared_chips", [])),
			"instance_key": str(item.get("instance_key", "")),
		})
	return result


func _source_prefix() -> String:
	return "%s%d/%s/" % [SOURCE_PREFIX, _night.day, _night.encounter_seed]


func _clear_source(source: String, commands: Array[Dictionary]) -> void:
	commands.append({"type": "clear_source", "source_id": source})
	_night.active.erase(source)


func _clear_active(commands: Array[Dictionary]) -> void:
	for source: String in _night.active.keys():
		_clear_source(source, commands)


func _finish(commands: Array[Dictionary]) -> void:
	if not _night.is_empty():
		_clear_active(commands)
	_night = {}
	_card = {}


func on_night_end() -> Array[Dictionary]:
	var commands := take_cleanup_commands()
	_finish(commands)
	return commands


func take_cleanup_commands() -> Array[Dictionary]:
	var commands := _pending_cleanup
	_pending_cleanup = []
	return commands


## Adapter may reconcile the saved active sources by ID after restoring the
## other subsystems. No encounter action or preparation is executed again.
func get_active_instructions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if enabled and not _night.is_empty():
		for command: Dictionary in _night.active.values():
			result.append(command.duplicate(true))
	return result


func export_state() -> Dictionary:
	return {"last_day": _last_day, "encounter": _night.duplicate(true), "pending_cleanup": _pending_cleanup.duplicate(true)}


## Return only source cleanup commands. The enabled switch is runtime policy.
## An old or invalid record falls back to an empty encounter.
func import_state(data: Dictionary) -> Array[Dictionary]:
	var commands := take_cleanup_commands()
	var saved: Variant = data.get("encounter", {})
	var day: Variant = data.get("last_day", 0)
	var previous := get_active_instructions()
	_night = {}
	_card = {}
	_last_day = int(day) if SeaMonsterCardRegistry.nonnegative(day) and day == floor(day) else 0
	if enabled and saved is Dictionary and _valid_saved_night(saved):
		_night = saved.duplicate(true)
		_card = registry.get_card(saved.card_id)
		_night.day = int(_night.day)
		_night.phase = int(_night.phase)
		_night.phase_remaining = float(_night.phase_remaining)
		_night.night_remaining = float(_night.night_remaining)
		var durations: Array[float] = []
		for duration: Variant in _night.durations:
			durations.append(float(duration))
		_night.durations = durations
		_night.layout = _normalize_layout(_night.layout)
		for command: Dictionary in _night.active.values():
			SeaMonsterCardRegistry.normalize_action_numbers(command)
	for command: Dictionary in previous:
		if _night.is_empty() or not _night.active.has(command.source_id):
			_append_cleanup(command.source_id, commands)
	if saved is Dictionary and saved.get("active") is Dictionary:
		for source: Variant in saved.active:
			if _night.is_empty() or not _night.active.has(source):
				_append_cleanup(source, commands)
	var pending: Variant = data.get("pending_cleanup", [])
	if pending is Array:
		for command: Variant in pending:
			if command is Dictionary:
				_append_cleanup(command.get("source_id"), commands)
	return commands


static func _append_cleanup(source: Variant, commands: Array[Dictionary]) -> void:
	if source is String and source.begins_with(SOURCE_PREFIX):
		var command := {"type": "clear_source", "source_id": source}
		if not commands.has(command):
			commands.append(command)


func _valid_saved_night(saved: Dictionary) -> bool:
	if not saved.has_all(["day", "encounter_seed", "card_id", "phase", "phase_remaining", "durations", "night_remaining", "side", "silhouette_only", "layout", "candidate_sides", "preparation_used", "active"]):
		return false
	for key in ["elapsed", "repeat_at", "counter_time", "repel_after"]:
		if not SeaMonsterCardRegistry.nonnegative(saved.get(key, 0.0)):
			return false
	if saved.has("counter_time") and not SeaMonsterCardRegistry.text_value(saved.get("banner")):
		return false
	if saved.day != _last_day or not saved.encounter_seed is String or not saved.encounter_seed.is_valid_int() or not saved.card_id is String:
		return false
	var card := registry.get_card(saved.card_id)
	if card.is_empty() or not card.enabled or not SeaMonsterCardRegistry.is_number(saved.phase) or saved.phase != floor(saved.phase) or saved.phase < Phase.TELEGRAPH or saved.phase > Phase.RETREAT:
		return false
	if not saved.durations is Array or saved.durations.size() != SeaMonsterCardRegistry.PHASES.size():
		return false
	for duration: Variant in saved.durations:
		if not SeaMonsterCardRegistry.nonnegative(duration):
			return false
	if not SeaMonsterCardRegistry.nonnegative(saved.phase_remaining) or saved.phase_remaining > saved.durations[int(saved.phase) - 1]:
		return false
	if not SeaMonsterCardRegistry.nonnegative(saved.night_remaining) or saved.night_remaining <= 0.0:
		return false
	if not saved.side in SeaMonsterCardRegistry.SIDES or not saved.silhouette_only is bool or not saved.preparation_used is bool:
		return false
	if not saved.layout is Array or not SeaMonsterCardRegistry.string_array(saved.candidate_sides) or not saved.active is Dictionary:
		return false
	if saved.silhouette_only and not saved.active.is_empty():
		return false
	var prefix := "%s%d/%s/" % [SOURCE_PREFIX, _last_day, saved.encounter_seed]
	for source: Variant in saved.active:
		var command: Variant = saved.active[source]
		if not source is String or not source.begins_with(prefix) or not command is Dictionary:
			return false
		if command.get("source_id") != source or not SeaMonsterCardRegistry.valid_action(command):
			return false
		if not command.has("duration_sec") or command.duration_sec > saved.night_remaining:
			return false
	return true
