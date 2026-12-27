extends RefCounted
## 可暂停区域应急指挥调度器（由 CrewSystem 持有并薄封装）。
## 只改任务分配与目标承诺，不修改同伴属性/速度/工作效率，不消耗废料或奉纳玉，不掷随机数。

const HULL_REACH = preload("res://core/hull_reachability.gd")

const KIND_FOCUS := "focus"
const KIND_POWER := "power"
const TASK_REPAIR := "repair"
const TASK_BREAKER := "breaker"
const TASK_BAIL := "bail"
const TASK_PREPOSITION := "preposition"
const TASK_PUMP_CLEAR := "pump_clear"

var _crew_ref: WeakRef = null
var _crew:
	get:
		return _crew_ref.get_ref() if _crew_ref != null else null
	set(v):
		_crew_ref = weakref(v) if v != null else null
var _grid: GridModel = null
var _ops = null
var _flood: FloodSystem = null
var _hazards: HazardManager = null
var _player = null
var _weather = null
var _external_warnings_cb: Callable = Callable()
var _manual_compound := false

var _cfg: Dictionary = {}
var uses_max: int = 2
var uses_remaining: int = 2
var cooldown_remaining: float = 0.0
var active_remaining: float = 0.0
var active_kind: String = ""
var active_compartment_id: int = -1
var active_anchor_cell: Vector2i = Vector2i(-1, -1)
var active_power_source: Vector2i = Vector2i(-1, -1)
var _active_spec: Dictionary = {}
var _active_serial: int = 0
var _power_target_started_faulted: bool = false
var _command_serial_counter: int = 0
var draft: Dictionary = {}
var _commit: Dictionary = {}


func setup(crew, grid: GridModel, ops, flood: FloodSystem, hazards: HazardManager, player, config: Dictionary = {}) -> void:
	_crew = crew
	_grid = grid
	_ops = ops
	_flood = flood
	_hazards = hazards
	_player = player
	var cfg_src: Dictionary = config
	if cfg_src.is_empty():
		var root_cfg := ConfigLoader.load_dict("res://data/m2_config.json")
		cfg_src = root_cfg.get("emergency_command", {}) as Dictionary
	configure(cfg_src)
	start_night()


func configure(cfg: Dictionary) -> void:
	var defaults := {
		"uses_per_night": 2, "compound_bonus_uses": 1, "duration_sec": 12.0, "cooldown_sec": 18.0,
		"max_active_commands": 1, "focus_max_companions": 2, "breaker_max_companions": 1, "preposition_max_companions": 1,
		"min_commit_sec": 1.5, "switch_hysteresis_score": 25.0, "urgent_time_sec": 6.0,
		"utility_high_water_pct": 70.0, "breaker_high_water_pct": 60.0, "coop_water_pct": 80.0,
		"passive_pressure_min_rate_pct": 0.0, "duty_bonus": 15.0, "continuity_bonus": 20.0,
		"distance_penalty_per_cell": 3.0, "preposition_base_utility": 45.0, "protect_repair_progress": 0.75,
		"imminent_external_sec": 6.0, "power_warning_bonus": 100.0, "power_drain_bonus": 35.0,
		"power_level_weight": 0.5, "power_passive_weight": 10.0, "power_passive_cap": 3.0,
		"bail_base_utility": 60.0, "bail_level_weight": 0.6, "bail_passive_weight": 8.0, "bail_passive_cap": 3.0,
		"repair_base_utility": 100.0, "repair_urgent_bonus": 40.0, "repair_water_bonus": 20.0,
		"breaker_base_utility": 95.0, "breaker_water_bonus": 30.0, "breaker_passive_bonus": 20.0,
	}
	for k: Variant in defaults.keys():
		_cfg[k] = defaults[k]
	for k2: Variant in cfg.keys():
		_cfg[k2] = cfg[k2]


func bind_weather(weather) -> void:
	_weather = weather


func set_manual_compound(enabled: bool) -> void:
	_manual_compound = enabled
	if _crew.get("_phase") == GameCycle.Phase.NIGHT:
		uses_max = _compute_max_uses()
		uses_remaining = mini(uses_remaining, uses_max)


func set_external_warnings_provider(cb: Callable) -> void:
	_external_warnings_cb = cb


func _compute_max_uses() -> int:
	var bonus := int(_cfg.get("compound_bonus_uses", 1))
	var is_comp: bool = _manual_compound or (_weather != null and _weather.has_method("is_compound_active") and bool(_weather.call("is_compound_active")))
	return int(_cfg.get("uses_per_night", 2)) + (bonus if is_comp else 0)


func start_night() -> void:
	_clear_comp_markers()
	_commit.clear()
	draft.clear()
	active_kind = ""
	active_compartment_id = -1
	active_anchor_cell = Vector2i(-1, -1)
	active_power_source = Vector2i(-1, -1)
	_active_spec = {}
	_power_target_started_faulted = false
	cooldown_remaining = 0.0
	active_remaining = 0.0
	uses_max = _compute_max_uses()
	uses_remaining = uses_max


func reset_all() -> void:
	_clear_comp_markers()
	_commit.clear()
	draft.clear()
	active_kind = ""
	_active_spec = {}
	_active_compartment_reset()
	cooldown_remaining = 0.0
	active_remaining = 0.0
	uses_max = _compute_max_uses()
	uses_remaining = uses_max


func _active_compartment_reset() -> void:
	active_compartment_id = -1
	active_anchor_cell = Vector2i(-1, -1)
	active_power_source = Vector2i(-1, -1)
	_power_target_started_faulted = false


func is_active() -> bool:
	return active_kind != "" and active_remaining > 0.0


func _is_night() -> bool:
	if _crew == null or int(_crew.get("_phase")) != GameCycle.Phase.NIGHT:
		return false
	if _hazards != null and bool(_hazards.get("voyage_frozen")):
		return false
	return true


static func normalize_kind(kind: String) -> String:
	var k := kind.strip_edges().to_lower()
	if k in ["focus", "focus_rescue", "rescue", "focus_command"]:
		return KIND_FOCUS
	if k in ["power", "emergency_power", "power_guard", "power_command"]:
		return KIND_POWER
	return k


func get_status() -> Dictionary:
	return {
		"uses_remaining": uses_remaining,
		"uses_max": uses_max,
		"cooldown_remaining": cooldown_remaining,
		"active_remaining": active_remaining,
		"active_kind": active_kind,
		"active": is_active(),
		"compartment_id": active_compartment_id,
		"anchor_cell": active_anchor_cell,
		"power_source": active_power_source,
		"draft": _draft_to_json(draft),
		"command_member_count": _commit.size(),
	}


func get_command_members() -> Array[String]:
	var out: Array[String] = []
	if not is_active():
		return out
	for comp in _crew.get_companions():
		if comp.command_task_kind != &"":
			out.append(String(comp.card_id))
	return out


func tick(delta: float) -> bool:
	if delta <= 0.0:
		return false
	var need_retarget := false
	cooldown_remaining = maxf(cooldown_remaining - delta, 0.0)
	for cid_var: Variant in _commit.keys():
		var rec: Dictionary = _commit[cid_var]
		var before := float(rec.get("remaining", 0.0))
		var after := maxf(before - delta, 0.0)
		rec["remaining"] = after
		if before > 0.0 and after <= 0.0:
			need_retarget = true
	if not is_active():
		if active_kind != "":
			clear_active(true)
			need_retarget = true
		return need_retarget
	active_remaining = maxf(active_remaining - delta, 0.0)
	if active_remaining <= 0.0:
		clear_active(true)
		return true
	if active_kind == KIND_POWER and _flood != null and _flood.is_reset_target(active_power_source):
		_power_target_started_faulted = true
	if active_kind == KIND_POWER and _power_target_started_faulted and _flood != null:
		if not _flood.is_reset_target(active_power_source):
			clear_active(true)
			return true
	return need_retarget


func clear_active(request_retarget: bool = true) -> void:
	active_kind = ""
	_active_spec = {}
	_active_compartment_reset()
	_commit.clear()
	_clear_comp_markers()
	if request_retarget and _crew != null:
		_crew.set("_command_retarget_pending", true)
		_crew.set("_retarget_timer", 0.0)


func _clear_comp_markers() -> void:
	if _crew == null:
		return
	for comp in _crew.get_companions():
		comp.command_task_kind = &""
		comp.command_preposition = false
		comp.command_commit_key = ""


func clear_member_marker(comp) -> void:
	if comp != null:
		comp.command_task_kind = &""
		comp.command_preposition = false
		comp.command_commit_key = ""


func _normalize_cell(v: Variant) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Array and (v as Array).size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i(-1, -1)


func _normalize_spec(kind_in: String, target: Variant) -> Dictionary:
	var kind := normalize_kind(kind_in)
	if kind == KIND_FOCUS:
		var comp: FloodSystem.Compartment = null
		var point := Vector2i(-1, -1)
		var warn_id := ""
		if target is Dictionary:
			var d: Dictionary = target as Dictionary
			if d.has("compartment_id"):
				comp = _flood.get_compartment_by_id(int(d["compartment_id"])) if _flood != null else null
			point = _normalize_cell(d.get("cell", d.get("target_cell", Vector2i(-1, -1))))
			warn_id = str(d.get("warning_id", ""))
		elif target is int:
			comp = _flood.get_compartment_by_id(int(target)) if _flood != null else null
		else:
			point = _normalize_cell(target)
		if comp == null and _flood != null and point.x >= 0 and _grid.is_in_bounds(point):
			comp = _flood.resolve_compartment_for_cell(point)
		if comp == null or comp.cells.is_empty():
			return {"ok": false, "code": "invalid_cell", "message": "请选择船舱内的有效分舱格、舷窗或预警标记"}
		if point.x < 0 or _flood.resolve_compartment_for_cell(point) != comp:
			point = comp.cells[0]
		return {"ok": true, "spec": {"kind": KIND_FOCUS, "compartment_id": comp.id, "anchor_cell": point, "warning_id": warn_id}}
	if kind == KIND_POWER:
		var source_hint := Vector2i(-1, -1)
		var comp_hint := -1
		if target is Dictionary:
			var dp: Dictionary = target as Dictionary
			if dp.has("source_cell"):
				source_hint = _normalize_cell(dp["source_cell"])
			else:
				source_hint = _normalize_cell(dp.get("target_cell", dp.get("cell", Vector2i(-1, -1))))
			comp_hint = int(dp.get("compartment_id", -1))
		elif target != null:
			source_hint = _normalize_cell(target)
		if source_hint.x >= 0 and _flood != null and not _flood.is_power_device_cell(source_hint) and _grid.is_in_bounds(source_hint):
			if comp_hint < 0:
				comp_hint = _flood.get_compartment_id_for_cell(source_hint)
			source_hint = Vector2i(-1, -1)
		return {"ok": true, "spec": {"kind": KIND_POWER, "power_source": source_hint, "compartment_hint": comp_hint}}
	return {"ok": false, "code": "bad_kind", "message": "未知的应急指挥类型（请使用重点抢险或应急保电）"}


func submit(kind: String, target: Variant = null, stage_only: bool = false) -> Dictionary:
	if not _is_night():
		return _err("not_night", "应急指挥只能在夜间下达", 0)
	if _crew.get_companions().is_empty():
		return _err("no_companions", "船上没有同伴可执行应急指挥", 0)
	if uses_remaining <= 0:
		return _err("no_uses", "今夜应急指挥次数已用完", 0)
	if cooldown_remaining > 0.0001:
		return _err("cooldown", "应急指挥冷却中（剩余 %.1f 秒）" % cooldown_remaining, 0)
	if not stage_only and is_active():
		return _err("active_limit", "已有应急指挥正在执行，请等待当前指挥结束", 0)
	var ns := _normalize_spec(kind, target)
	if not bool(ns.get("ok", false)):
		return _err(str(ns.get("code", "invalid")), str(ns.get("message", "指挥目标无效")), 0)
	var spec: Dictionary = ns["spec"]
	var plan_res := _compute_plan(spec, true)
	if (plan_res.get("items", []) as Array).is_empty():
		return _err("no_reachable", "该目标当前没有可达且合法的同伴执行任务", 0)
	var est_count := (plan_res.get("items", []) as Array).size()
	if stage_only:
		var d_source: Vector2i = plan_res.get("resolved_power_source", spec.get("power_source", Vector2i(-1, -1)))
		var d_comp_id := int(spec.get("compartment_id", -1))
		if spec["kind"] == KIND_POWER and _flood != null and d_source.x >= 0:
			d_comp_id = _flood.get_compartment_id_for_cell(d_source)
		var d_anchor: Vector2i = spec.get("anchor_cell", Vector2i(-1, -1))
		if spec["kind"] == KIND_POWER and d_source.x >= 0:
			d_anchor = d_source
		draft = {
			"kind": spec["kind"],
			"compartment_id": d_comp_id,
			"anchor_cell": d_anchor,
			"power_source": d_source,
			"estimated_count": est_count,
		}
		var msg := "已暂存%s草案：预计调动 %d 人，恢复运行后正式生效" % [_kind_label(spec["kind"]), est_count]
		return {"ok": true, "staged": true, "committed": false, "message": msg, "estimated_count": est_count, "uses_remaining": uses_remaining}
	return _commit_spec(spec, plan_res)


func _commit_spec(spec: Dictionary, pre_plan: Dictionary = {}) -> Dictionary:
	if not _is_night():
		return _err("not_night", "应急指挥只能在夜间下达", 0)
	if uses_remaining <= 0:
		return _err("no_uses", "今夜应急指挥次数已用完", 0)
	if cooldown_remaining > 0.0001:
		return _err("cooldown", "应急指挥冷却中（剩余 %.1f 秒）" % cooldown_remaining, 0)
	if is_active():
		return _err("active_limit", "已有应急指挥正在执行，请等待当前指挥结束", 0)
	var plan_res: Dictionary = pre_plan if not pre_plan.is_empty() else _compute_plan(spec, true)
	var items: Array = plan_res.get("items", [])
	if items.is_empty():
		return _err("no_reachable", "该目标当前没有可达且合法的同伴执行任务", 0)

	_active_serial = _command_serial_counter + 1
	_command_serial_counter = _active_serial
	active_kind = str(spec["kind"])
	active_compartment_id = int(spec.get("compartment_id", -1))
	active_anchor_cell = spec.get("anchor_cell", Vector2i(-1, -1))
	active_power_source = plan_res.get("resolved_power_source", spec.get("power_source", Vector2i(-1, -1)))
	if active_kind == KIND_POWER and active_compartment_id < 0 and _flood != null:
		active_compartment_id = _flood.get_compartment_id_for_cell(active_power_source)
	_active_spec = spec.duplicate(true)
	_active_spec["power_source"] = active_power_source
	_power_target_started_faulted = _flood != null and active_kind == KIND_POWER and _flood.is_reset_target(active_power_source)
	uses_remaining = maxi(uses_remaining - 1, 0)
	cooldown_remaining = maxf(float(_cfg.get("cooldown_sec", 18.0)), 0.0)
	active_remaining = maxf(float(_cfg.get("duration_sec", 12.0)), 0.01)
	draft.clear()
	_commit.clear()
	_apply_plan_items(items)
	_request_retarget()
	var label := _kind_label(active_kind)
	return {
		"ok": true, "committed": true, "staged": false, "kind": active_kind,
		"message": "%s已生效：调动 %d 人（%d 秒）" % [label, items.size(), int(roundf(active_remaining))],
		"estimated_count": items.size(), "members": get_command_members(), "uses_remaining": uses_remaining,
	}


func _kind_label(kind: String) -> String:
	return "应急保电" if kind == KIND_POWER else "重点抢险"


func _request_retarget() -> void:
	if _crew != null:
		_crew.set("_command_retarget_pending", true)
		_crew.set("_retarget_timer", 0.0)


func commit_draft() -> Dictionary:
	if draft.is_empty():
		return _err("no_draft", "当前没有待提交的应急指挥草案", uses_remaining)
	var target_arg: Variant = {}
	if str(draft.get("kind", "")) == KIND_POWER:
		target_arg = {"source_cell": draft.get("power_source", Vector2i(-1, -1))}
	else:
		target_arg = {"compartment_id": int(draft.get("compartment_id", -1)), "cell": draft.get("anchor_cell", Vector2i(-1, -1)), "warning_id": ""}
	var kind := str(draft.get("kind", KIND_FOCUS))
	return submit(kind, target_arg, false)


func cancel_draft() -> void:
	draft.clear()


func preview(kind: String, target: Variant = null) -> Dictionary:
	var ns := _normalize_spec(kind, target)
	if not bool(ns.get("ok", false)):
		return ns
	var pr := _compute_plan(ns["spec"], true)
	var count := (pr.get("items", []) as Array).size()
	return {"ok": count > 0, "estimated_count": count, "members": _ids_from_items(pr["items"]), "power_source": pr.get("resolved_power_source", Vector2i(-1, -1))}


func _ids_from_items(items: Array) -> Array[String]:
	var out: Array[String] = []
	for it: Dictionary in items:
		out.append(String(it["comp"].card_id))
	return out


func _err(code: String, msg: String, rem: int) -> Dictionary:
	return {"ok": false, "committed": false, "staged": false, "code": code, "message": msg, "uses_remaining": rem if rem > 0 else uses_remaining}


# —————————————————————— 保护规则 ——————————————————————

func _is_captain_actively_repairing(h_cell: Vector2i) -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	if not bool(_player.get("_interact_held")):
		return false
	var intent: Dictionary = _player.resolve_interact_intent(_hazards)
	return (intent.get("kind", &"none") as StringName) == &"hazard" and (intent.get("cell", Vector2i(-1, -1)) as Vector2i) == h_cell


func _is_imminent_external_hazard(h: Interactable) -> bool:
	if h == null or not is_instance_valid(h) or h.is_resolved():
		return false
	var hcell: Vector2i = h.get_cell()
	var is_external := h.get_kind() == &"window_threat" or (_grid != null and _grid.get_cell_type(hcell) == GridModel.CellType.WINDOW)
	return is_external and _hazard_time_left(h) <= float(_cfg.get("imminent_external_sec", 6.0))


func _repair_key(h: Interactable) -> String:
	var c: Vector2i = h.get_cell()
	return "repair:%d,%d:%s" % [c.x, c.y, String(h.get_kind())]


func _compute_protected_info() -> Dictionary:
	var info := {"ids": {}, "hazards": {}, "compartments": {}, "breakers": {}, "handler_counts": {}}
	if _crew == null:
		return info
	var player_breaker: Vector2i = _crew._player_active_breaker_cell()
	var hazard_list: Array = _hazards.get_active_hazards() if _hazards != null else []
	var handler_counts: Dictionary = {}
	for hv: Variant in hazard_list:
		if hv is Interactable and is_instance_valid(hv) and not (hv as Interactable).is_resolved():
			handler_counts[(hv as Interactable).get_instance_id()] = 0
	for comp in _crew.get_companions():
		if comp.task_kind == CrewSystem.ACTION_REPAIR and comp.target_hazard != null and is_instance_valid(comp.target_hazard) and not comp.target_hazard.is_resolved():
			var hid: int = comp.target_hazard.get_instance_id()
			handler_counts[hid] = int(handler_counts.get(hid, 0)) + 1
	for h2v: Variant in hazard_list:
		if not (h2v is Interactable) or not is_instance_valid(h2v):
			continue
		var h2: Interactable = h2v as Interactable
		if h2.is_resolved():
			continue
		# 船长必须正在实际长按维修该危机才计为处理者，站桩不误计。
		if _is_captain_actively_repairing(h2.get_cell()):
			handler_counts[h2.get_instance_id()] = int(handler_counts.get(h2.get_instance_id(), 0)) + 1
	info["handler_counts"] = handler_counts

	for comp2 in _crew.get_companions():
		var protect: bool = comp2.is_slip_stunned()
		if comp2.task_kind == CrewSystem.ACTION_REPAIR and comp2.target_hazard != null and is_instance_valid(comp2.target_hazard) and not comp2.target_hazard.is_resolved():
			if comp2.target_hazard.get_progress() >= float(_cfg.get("protect_repair_progress", 0.75)):
				protect = true
			# 外部临近决堤（T<=6s）危机的所有现有同伴处理者均锁定原任务，确保最终绝不抽空收尾人力。
			if _is_imminent_external_hazard(comp2.target_hazard):
				protect = true
		if comp2.task_kind == CrewSystem.ACTION_BREAKER and not comp2.command_preposition and _flood != null:
			if _flood.is_reset_target(comp2.target_cell) and comp2.path.is_empty() \
					and _flood.is_in_breaker_range(comp2.cell, comp2.target_cell) and comp2.target_cell != player_breaker \
					and ((_flood.get_crew_breaker_target() == comp2.target_cell and _flood.get_crew_breaker_reset_progress() > 0.0) or comp2.action == CrewSystem.ACTION_BREAKER):
				protect = true
		if protect:
			_mark_comp_claim(info, comp2)
	return info
func _mark_comp_claim(info: Dictionary, comp) -> void:
	(info["ids"] as Dictionary)[String(comp.card_id)] = true
	if comp.task_kind == CrewSystem.ACTION_REPAIR and comp.target_cell.x >= 0:
		(info["hazards"] as Dictionary)[comp.target_cell] = true
	elif comp.task_kind == CrewSystem.ACTION_BREAKER and comp.target_cell.x >= 0:
		(info["breakers"] as Dictionary)[comp.target_cell] = true
	elif comp.task_kind == CrewSystem.ACTION_BAIL and comp.target_compartment_id >= 0:
		(info["compartments"] as Dictionary)[comp.target_compartment_id] = true


func _player_hazard_intent_cell() -> Vector2i:
	if _player != null and is_instance_valid(_player) and bool(_player.get("_interact_held")):
		var intent: Dictionary = _player.resolve_interact_intent(_hazards)
		if (intent.get("kind", &"none") as StringName) == &"hazard":
			return intent.get("cell", Vector2i(-1, -1)) as Vector2i
	return Vector2i(-1, -1)

func _hazard_time_left(h: Interactable) -> float:
	if h == null or _hazards == null:
		return 999.0
	var age := float(_hazards.get("_ages").get(h.get_instance_id(), 0.0))
	return maxf(_hazards.get_breach_seconds() - age, 0.0)


# —————————————————————— 公共预警读取 ——————————————————————

func _all_public_warnings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _weather != null and _weather.has_method("get_structured_warnings"):
		for wv: Variant in _weather.call("get_structured_warnings"):
			if wv is Dictionary:
				out.append((wv as Dictionary).duplicate(true))
	if _external_warnings_cb.is_valid():
		var ext: Variant = _external_warnings_cb.call()
		if ext is Array:
			for ev: Variant in ext as Array:
				if ev is Dictionary:
					out.append((ev as Dictionary).duplicate(true))
	return out


func _power_warnings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w: Dictionary in _all_public_warnings():
		if str(w.get("recommended_command", "")) == "power" or str(w.get("type", "")) == "power_surge":
			out.append(w)
	return out


func _power_warning_assoc(source: Vector2i) -> bool:
	if _flood == null:
		return false
	var comp_id := _flood.get_compartment_id_for_cell(source)
	for w: Dictionary in _power_warnings():
		if _normalize_cell(w.get("target_cell", Vector2i(-1, -1))) == source:
			return true
		if int(w.get("compartment_id", -1)) >= 0 and int(w.get("compartment_id", -1)) == comp_id:
			return true
	return false


# —————————————————————— 候选构建与评分 ——————————————————————

func _focus_tasks(comp_room: FloodSystem.Compartment) -> Array[Dictionary]:
	var tasks: Array[Dictionary] = []
	if comp_room == null or _hazards == null or _flood == null:
		return tasks
	var comp_id := comp_room.id
	var level := comp_room.level
	var r_pass := _flood.get_compartment_passive_net_rate(comp_id)
	var order_idx := 0
	var persistent_risk := false
	for w0: Dictionary in _all_public_warnings():
		if bool(w0.get("persistent", false)) and int(w0.get("compartment_id", -1)) == comp_id:
			persistent_risk = true
			break

	for hv: Variant in _hazards.get_active_hazards():
		if not (hv is Interactable) or not is_instance_valid(hv):
			continue
		var h: Interactable = hv as Interactable
		if h.is_resolved() or _flood.get_compartment_id_for_cell(h.get_cell()) != comp_id:
			continue
		var t_rem := _hazard_time_left(h)
		var u_rep := float(_cfg.get("repair_base_utility", 100.0))
		if t_rem <= float(_cfg.get("urgent_time_sec", 6.0)):
			u_rep += float(_cfg.get("repair_urgent_bonus", 40.0))
		if level >= float(_cfg.get("utility_high_water_pct", 70.0)):
			u_rep += float(_cfg.get("repair_water_bonus", 20.0))
		tasks.append({
			"kind_name": TASK_REPAIR, "key": _repair_key(h), "cell": h.get_cell(),
			"hazard": h, "comp_id": comp_id, "level": level, "passive": r_pass, "time_left": t_rem,
			"U": u_rep, "urgency": -t_rem, "order": order_idx, "guard_only": false, "persistent_risk": persistent_risk,
		})
		order_idx += 1

	var breakers: Array[Vector2i] = []
	for b: Vector2i in _flood.get_breaker_cells():
		if not _flood.is_reset_target(b):
			continue
		if _flood.get_compartment_id_for_cell(b) == comp_id and not breakers.has(b):
			breakers.append(b)
	for fb: Vector2i in _flood.get_faults_affecting_compartment(comp_id):
		if not breakers.has(fb):
			breakers.append(fb)
	breakers.sort()
	for b2: Vector2i in breakers:
		if not _flood.is_reset_target(b2):
			continue
		var u_br := float(_cfg.get("breaker_base_utility", 95.0))
		if level >= float(_cfg.get("breaker_high_water_pct", 60.0)):
			u_br += float(_cfg.get("breaker_water_bonus", 30.0))
		if r_pass > 0.0:
			u_br += float(_cfg.get("breaker_passive_bonus", 20.0))
		tasks.append({
			"kind_name": TASK_BREAKER, "key": "breaker:%d,%d" % [b2.x, b2.y], "cell": b2,
			"hazard": null, "comp_id": comp_id, "level": level, "passive": r_pass, "time_left": 999.0,
			"U": u_br, "urgency": level, "order": order_idx, "guard_only": false, "persistent_risk": persistent_risk,
		})
		order_idx += 1

	# 受阻水泵：排在危机修补、故障电源之后，舀水之前。
	if _flood.has_impaired_pump():
		for pc: Vector2i in _flood.get_impaired_pump_cells():
			if not _flood.is_pump_cell_effective(pc):
				continue
			if _flood.get_compartment_id_for_cell(pc) != comp_id:
				continue
			var u_pump := float(_cfg.get("pump_clear_base_utility", 85.0)) + float(_cfg.get("pump_clear_level_weight", 0.3)) * level
			tasks.append({
				"kind_name": TASK_PUMP_CLEAR, "key": "pump_clear:%d,%d" % [pc.x, pc.y], "cell": pc,
				"hazard": null, "comp_id": comp_id, "level": level, "passive": r_pass, "time_left": 999.0,
				"U": u_pump, "urgency": level, "order": order_idx, "guard_only": false, "persistent_risk": persistent_risk,
			})
			order_idx += 1

	# 低收益舀水：少量残水且被动净速率为负（正由泵排干）不占人；正常积水仍允许。
	var low_value_drain := level < 20.0 and r_pass < 0.0
	if level > 0.0 and not low_value_drain:
		var u_bail := float(_cfg.get("bail_base_utility", 60.0)) + float(_cfg.get("bail_level_weight", 0.6)) * level \
			+ float(_cfg.get("bail_passive_weight", 8.0)) * clampf(r_pass, 0.0, float(_cfg.get("bail_passive_cap", 3.0)))
		tasks.append({
			"kind_name": TASK_BAIL, "key": "bail:%d" % comp_id, "cell": comp_room.cells[0],
			"hazard": null, "comp_id": comp_id, "level": level, "passive": r_pass, "time_left": 999.0,
			"U": u_bail, "urgency": level, "order": order_idx, "guard_only": false, "persistent_risk": persistent_risk,
		})
		order_idx += 1

	# 仅带倒计时的周期冲击预警允许最多 1 人提前赴位；persistent 持续风险区绝不生成纯空等任务。
	var pre_stand_cells: Array[Vector2i] = []
	var pre_anchor := Vector2i(-1, -1)
	var warned_for_focus := false
	for w: Dictionary in _all_public_warnings():
		if bool(w.get("persistent", false)) or float(w.get("remaining_sec", 0.0)) <= 0.0:
			continue
		if str(w.get("recommended_command", "focus")) != "focus":
			continue
		var wid_cell := _normalize_cell(w.get("target_cell", Vector2i(-1, -1)))
		var wcid := int(w.get("compartment_id", _flood.get_compartment_id_for_cell(wid_cell) if wid_cell.x >= 0 else -1))
		if wcid != comp_id:
			continue
		var already_spawned := _hazards.has_hazard_at_cell_public(wid_cell) if wid_cell.x >= 0 else false
		if already_spawned:
			continue
		warned_for_focus = true
		if pre_anchor.x < 0:
			pre_anchor = wid_cell
		for cv: Variant in (w.get("cells", [wid_cell]) as Array):
			var cc := _normalize_cell(cv)
			if cc.x >= 0 and not _hazards.has_hazard_at_cell_public(cc) and _flood.get_compartment_id_for_cell(cc) == comp_id:
				var st_near := CrewNavigator.get_interaction_stand_cells(_grid, _ops, cc, HazardManager.REACH_RADIUS)
				for sc: Vector2i in st_near:
					if _flood.get_compartment_id_for_cell(sc) == comp_id and CrewNavigator.can_stand(_grid, _ops, sc) and not pre_stand_cells.has(sc):
						pre_stand_cells.append(sc)
	if warned_for_focus and pre_stand_cells.is_empty():
		for sc2: Vector2i in comp_room.cells:
			if CrewNavigator.can_stand(_grid, _ops, sc2) and not CrewNavigator.is_ladder_cell(_grid, sc2):
				pre_stand_cells.append(sc2)
	if not pre_stand_cells.is_empty() and warned_for_focus:
		pre_stand_cells.sort()
		tasks.append({
			"kind_name": TASK_PREPOSITION, "key": "preposition:%d" % comp_id, "cell": pre_anchor,
			"hazard": null, "comp_id": comp_id, "level": level, "passive": r_pass, "time_left": 999.0,
			"U": float(_cfg.get("preposition_base_utility", 45.0)), "urgency": -999.0, "order": order_idx,
			"guard_only": true, "stand_candidates": pre_stand_cells, "persistent_risk": false,
		})
	return tasks
func _power_tasks(spec: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _flood == null:
		return out
	var locked: Vector2i = spec.get("power_source", Vector2i(-1, -1))
	var candidates: Array[Vector2i] = []
	if locked.x >= 0:
		candidates = [locked]
	else:
		for b: Vector2i in _flood.get_breaker_cells():
			if _flood.is_reset_target(b) and _flood.is_power_device_cell(b) and not candidates.has(b):
				candidates.append(b)
		for pw: Dictionary in _power_warnings():
			var wc := _normalize_cell(pw.get("target_cell", Vector2i(-1, -1)))
			if wc.x >= 0 and _flood.is_power_device_cell(wc) and not candidates.has(wc):
				candidates.append(wc)
		candidates.sort()
	var order_i := 0
	for s: Vector2i in candidates:
		if not (_flood.is_reset_target(s) or _power_warning_assoc(s)):
			continue
		var is_reset := _flood.is_reset_target(s)
		var t := {
			"kind_name": TASK_BREAKER if is_reset else TASK_PREPOSITION,
			"key": "power:%d,%d" % [s.x, s.y], "cell": s, "source_cell": s,
			"hazard": null, "comp_id": _flood.get_compartment_id_for_cell(s),
			"guard_only": not is_reset, "order": order_i,
		}
		if not is_reset:
			# 未跳闸预警电源提前赴位：显式填充合法电源交互站位。
			var st_list: Array[Vector2i] = []
			for st: Vector2i in CrewNavigator.get_interaction_stand_cells(_grid, _ops, s, FloodSystem.REACH_RADIUS):
				if _flood.is_in_breaker_range(st, s):
					st_list.append(st)
			st_list.sort()
			t["stand_candidates"] = st_list
		out.append(t)
		order_i += 1
	# 应急保电同步收集当前供电保护范围内的受阻水泵（指挥路径完全穿透浓雾视野限制）。
	if _flood != null and _flood.has_impaired_pump():
		for pc: Vector2i in _flood.get_impaired_pump_cells():
			if not _flood.is_pump_cell_effective(pc) or not _flood.is_cell_power_covered(pc):
				continue
			var p_level := _flood.get_level_at(pc)
			out.append({
				"kind_name": TASK_PUMP_CLEAR, "key": "power_pump_clear:%d,%d" % [pc.x, pc.y], "cell": pc,
				"source_cell": pc, "hazard": null, "comp_id": _flood.get_compartment_id_for_cell(pc),
				"guard_only": false, "order": order_i, "U": float(_cfg.get("pump_clear_base_utility", 85.0)) + float(_cfg.get("pump_clear_level_weight", 0.3)) * p_level,
				"urgency": 50.0 + p_level, "level": p_level,
			})
			order_i += 1
	return out
func _stands_for_task(task: Dictionary) -> Array[Vector2i]:
	var kind_name := str(task["kind_name"])
	if task.has("stand_candidates"):
		return (task["stand_candidates"] as Array[Vector2i]).duplicate()
	var target: Vector2i = task.get("cell", Vector2i(-1, -1))
	if kind_name == TASK_REPAIR:
		return HULL_REACH.get_repair_stand_cells(_grid, _ops, target, HazardManager.REACH_RADIUS)
	if kind_name == TASK_BREAKER:
		var raw := CrewNavigator.get_interaction_stand_cells(_grid, _ops, target, FloodSystem.REACH_RADIUS)
		var out: Array[Vector2i] = []
		for st: Vector2i in raw:
			if _flood.is_in_breaker_range(st, target):
				out.append(st)
		return out
	if kind_name == TASK_BAIL:
		var room := _flood.get_compartment_by_id(int(task.get("comp_id", -1)))
		if room != null:
			return _crew._collect_compartment_stand_cells(room)
	if kind_name == TASK_PUMP_CLEAR:
		var raw_p := CrewNavigator.get_interaction_stand_cells(_grid, _ops, target, FloodSystem.REACH_RADIUS)
		var out_p: Array[Vector2i] = []
		for st_p: Vector2i in raw_p:
			if _flood != null and _flood.is_in_breaker_range(st_p, target):
				out_p.append(st_p)
		return out_p
	return []


func _options_for(comp, tasks: Array[Dictionary], is_power: bool, maps: Variant = null) -> Array[Dictionary]:
	var opts: Array[Dictionary] = []
	var edges: Dictionary = _crew._portal_edges(comp)
	var member_stance: String = _crew.get_member_effective_stance(String(comp.card_id))
	for task: Dictionary in tasks:
		var stands := _stands_for_task(task)
		if stands.is_empty():
			continue
		var path: Array[Vector2i] = _crew._assignment_path(comp.cell, stands, edges, maps)
		if path.is_empty():
			continue
		var stand_cell: Vector2i = path[path.size() - 1]
		var cost := CrewNavigator.path_cost(_grid, _ops, path, edges)
		var kind_name := str(task["kind_name"])
		if kind_name == TASK_REPAIR:
			if not HULL_REACH.is_valid_repair_stand(_grid, _ops, task["cell"], stand_cell, HazardManager.REACH_RADIUS):
				continue
		elif kind_name == TASK_BAIL and not _flood.can_bail_at(stand_cell):
			continue
		elif kind_name == TASK_PUMP_CLEAR:
			if _flood == null or not _flood.is_pump_impaired(task["cell"]) or not _flood.is_in_breaker_range(stand_cell, task["cell"]):
				continue
		elif (kind_name == TASK_BREAKER or bool(task.get("guard_only", false))) and not _flood.is_in_breaker_range(stand_cell, task["cell"]):
			continue

		var score := 0.0
		var urg := float(task.get("urgency", 0.0))
		if kind_name == TASK_PUMP_CLEAR:
			var p_cont := float(_cfg.get("continuity_bonus", 20.0)) if _is_continuous(comp, task) else 0.0
			score = float(task.get("U", 85.0)) + p_cont - float(_cfg.get("distance_penalty_per_cell", 3.0)) * cost
			urg = 50.0 + float(task.get("level", 0.0))
			opts.append({
				"task": task, "path": path, "stand_cell": stand_cell, "cost": cost,
				"score": score, "urgency": urg, "order": int(task.get("order", 0)), "key": str(task["key"]),
				"risk_priority": 1 if bool(task.get("persistent_risk", false)) else 0,
			})
			continue
		if is_power:
			var metrics := _flood.get_power_fault_impact(task["cell"])
			var i_warn := 1.0 if _power_warning_assoc(task["cell"]) else 0.0
			var i_drain := 1.0 if bool(metrics.get("has_affected_drain", false)) else 0.0
			var lv := float(metrics.get("level", 0.0))
			var rp := float(metrics.get("passive_rate", 0.0))
			score = float(_cfg.get("power_warning_bonus", 100.0)) * i_warn + float(_cfg.get("power_drain_bonus", 35.0)) * i_drain \
				+ float(_cfg.get("power_level_weight", 0.5)) * lv \
				+ float(_cfg.get("power_passive_weight", 10.0)) * clampf(rp, 0.0, float(_cfg.get("power_passive_cap", 3.0))) \
				- float(_cfg.get("distance_penalty_per_cell", 3.0)) * cost
			urg = 1000.0 * i_warn + 100.0 * i_drain + lv
		else:
			var p_duty := 0.0
			if kind_name == TASK_REPAIR or kind_name == TASK_BREAKER:
				p_duty = float(_cfg.get("duty_bonus", 15.0)) if member_stance == CrewSystem.OVERRIDE_REPAIR_ONLY else 0.0
			elif kind_name == TASK_BAIL:
				p_duty = float(_cfg.get("duty_bonus", 15.0)) if member_stance == CrewSystem.OVERRIDE_BAIL_ONLY else 0.0
			elif kind_name == TASK_PREPOSITION:
				p_duty = float(_cfg.get("duty_bonus", 15.0)) if member_stance == CrewSystem.OVERRIDE_AUTO_DEFEND else 0.0
			var p_cont := float(_cfg.get("continuity_bonus", 20.0)) if _is_continuous(comp, task) else 0.0
			score = float(task["U"]) + p_duty + p_cont - float(_cfg.get("distance_penalty_per_cell", 3.0)) * cost
		opts.append({
			"task": task, "path": path, "stand_cell": stand_cell, "cost": cost,
			"score": score, "urgency": urg, "order": int(task.get("order", 0)), "key": str(task["key"]),
			"risk_priority": 1 if bool(task.get("persistent_risk", false)) and kind_name != TASK_PREPOSITION else 0,
		})
	opts.sort_custom(_option_better)
	return opts


func _option_better(a: Dictionary, b: Dictionary) -> bool:
	if absf(float(a["score"]) - float(b["score"])) > 0.0001:
		return float(a["score"]) > float(b["score"])
	if int(a.get("risk_priority", 0)) != int(b.get("risk_priority", 0)):
		return int(a.get("risk_priority", 0)) > int(b.get("risk_priority", 0))
	if absf(float(a["urgency"]) - float(b["urgency"])) > 0.0001:
		return float(a["urgency"]) > float(b["urgency"])
	if absf(float(a["cost"]) - float(b["cost"])) > 0.0001:
		return float(a["cost"]) < float(b["cost"])
	if int(a["order"]) != int(b["order"]):
		return int(a["order"]) < int(b["order"])
	var ca: Vector2i = a["task"]["cell"]
	var cb: Vector2i = b["task"]["cell"]
	return ca.x < cb.x if ca.x != cb.x else ca.y < cb.y
func _is_continuous(comp, task: Dictionary) -> bool:
	var kind_name := str(task["kind_name"])
	match kind_name:
		TASK_REPAIR:
			return comp.task_kind == CrewSystem.ACTION_REPAIR and comp.target_hazard == task["hazard"]
		TASK_BREAKER:
			return not bool(task.get("guard_only", false)) and comp.task_kind == CrewSystem.ACTION_BREAKER and comp.target_cell == task["cell"]
		TASK_BAIL:
			return comp.task_kind == CrewSystem.ACTION_BAIL and comp.target_compartment_id == int(task["comp_id"])
		TASK_PUMP_CLEAR:
			return comp.task_kind == CrewSystem.ACTION_CLEAR_PUMP and comp.target_cell == task["cell"]
		TASK_PREPOSITION:
			return comp.command_preposition and comp.target_compartment_id == int(task["comp_id"])
	return false


func _category_allowed(task: Dictionary, counts: Dictionary, room: FloodSystem.Compartment, spec: Dictionary) -> bool:
	var kn := str(task["kind_name"])
	if kn == TASK_BREAKER:
		return int(counts.get(TASK_BREAKER, 0)) < int(_cfg.get("breaker_max_companions", 1))
	if kn == TASK_PREPOSITION:
		return int(counts.get(TASK_PREPOSITION, 0)) < int(_cfg.get("preposition_max_companions", 1))
	if kn == TASK_BAIL:
		var max_bail := 1
		if room != null:
			if room.level >= float(_cfg.get("coop_water_pct", 80.0)) \
					and float(_flood.get_compartment_passive_net_rate(room.id)) > float(_cfg.get("passive_pressure_min_rate_pct", 0.0)):
				max_bail = 2
			elif _flood != null and bool(_flood.get_compartment_raw_pressure_info(room.id).get("full_pressure", false)):
				max_bail = 2
		return int(counts.get(TASK_BAIL, 0)) < max_bail
	return true
func _is_comp_task_valid_cheap(comp, task: Dictionary, is_power: bool) -> bool:
	if task == null:
		return false
	var kn := str(task["kind_name"])
	if kn == TASK_REPAIR:
		var h: Interactable = task.get("hazard", null)
		if h == null or not is_instance_valid(h) or h.is_resolved():
			return false
		if h.get_cell() == _player_hazard_intent_cell():
			return false
	elif kn == TASK_BREAKER and not bool(task.get("guard_only", false)):
		if _flood == null or not _flood.is_reset_target(task["cell"]) or task["cell"] == _crew._player_active_breaker_cell():
			return false
	elif kn == TASK_BAIL:
		if _flood == null or int(task.get("comp_id", -1)) < 0:
			return false
		var room := _flood.get_compartment_by_id(int(task["comp_id"]))
		if room == null or room.level <= 0.0:
			return false
	elif kn == TASK_PUMP_CLEAR:
		if _flood == null or not _flood.is_pump_impaired(task.get("cell", Vector2i(-1, -1))):
			return false
	elif kn == TASK_PREPOSITION:
		if is_power:
			for pw: Dictionary in _power_warnings():
				if _normalize_cell(pw.get("target_cell", Vector2i(-1, -1))) == task["cell"] or (int(pw.get("compartment_id", -1)) >= 0 and int(pw.get("compartment_id", -1)) == int(task.get("comp_id", -1))):
					return true
			return false
		var still := false
		for w: Dictionary in _all_public_warnings():
			if bool(w.get("persistent", false)) or float(w.get("remaining_sec", 0.0)) <= 0.0:
				continue
			if int(w.get("compartment_id", -1)) == int(task.get("comp_id", -1)) and str(w.get("recommended_command", "focus")) == "focus":
				still = true
				break
		return still
	return true
# —————————————————————— 计划与承诺迟滞 ——————————————————————

func _is_protected_target(task: Dictionary, prot: Dictionary) -> bool:
	var kn := str(task.get("kind_name", ""))
	if kn == TASK_REPAIR:
		return (prot.get("hazards", {}) as Dictionary).has(task.get("cell", Vector2i(-1, -1)))
	if kn == TASK_BREAKER:
		return (prot.get("breakers", {}) as Dictionary).has(task.get("cell", Vector2i(-1, -1)))
	return false


func _pair_better(a: Dictionary, b: Dictionary) -> bool:
	var oa: Dictionary = a["opt"]
	var ob: Dictionary = b["opt"]
	if absf(float(oa["score"]) - float(ob["score"])) > 0.0001:
		return float(oa["score"]) > float(ob["score"])
	if int(oa.get("risk_priority", 0)) != int(ob.get("risk_priority", 0)):
		return int(oa.get("risk_priority", 0)) > int(ob.get("risk_priority", 0))
	if absf(float(oa["urgency"]) - float(ob["urgency"])) > 0.0001:
		return float(oa["urgency"]) > float(ob["urgency"])
	if absf(float(oa["cost"]) - float(ob["cost"])) > 0.0001:
		return float(oa["cost"]) < float(ob["cost"])
	if int(a["comp_index"]) != int(b["comp_index"]):
		return int(a["comp_index"]) < int(b["comp_index"])
	return _option_better(oa, ob)


func _validate_imminent_external_handlers(items: Array, prot: Dictionary) -> bool:
	if _hazards == null or _crew == null:
		return true
	var planned_by_comp: Dictionary = {}
	for it_v: Variant in items:
		var it: Dictionary = it_v as Dictionary
		planned_by_comp[String(it["comp"].card_id)] = it
	for hv: Variant in _hazards.get_active_hazards():
		if not (hv is Interactable):
			continue
		var h: Interactable = hv as Interactable
		if not _is_imminent_external_hazard(h):
			continue
		var initial_handlers := 0
		for comp: CrewSystem.CompanionState in _crew.get_companions():
			if comp.task_kind == CrewSystem.ACTION_REPAIR and comp.target_hazard == h:
				initial_handlers += 1
		if _is_captain_actively_repairing(h.get_cell()):
			initial_handlers += 1
		if initial_handlers <= 0:
			continue
		var final_handlers := 0
		for comp2: CrewSystem.CompanionState in _crew.get_companions():
			var cid := String(comp2.card_id)
			if planned_by_comp.has(cid):
				var task: Dictionary = (planned_by_comp[cid] as Dictionary)["task"]
				if str(task["kind_name"]) == TASK_REPAIR and task["hazard"] == h:
					final_handlers += 1
			elif (prot["ids"] as Dictionary).has(cid) or comp2.is_slip_stunned():
				if comp2.task_kind == CrewSystem.ACTION_REPAIR and comp2.target_hazard == h:
					final_handlers += 1
		if _is_captain_actively_repairing(h.get_cell()):
			final_handlers += 1
		if final_handlers <= 0:
			return false
	return true


func _compute_plan(spec: Dictionary, _preview: bool) -> Dictionary:
	var maps: Variant = {} if _preview else null
	var out := {"items": [], "resolved_power_source": spec.get("power_source", Vector2i(-1, -1)), "protected_info": {}, "imminent_external_ok": true}
	var prot := _compute_protected_info()
	out["protected_info"] = prot
	var is_power := str(spec.get("kind", "")) == KIND_POWER
	var tasks: Array[Dictionary] = []
	var room: FloodSystem.Compartment = null
	if is_power:
		tasks = _power_tasks(spec)
	else:
		room = _flood.get_compartment_by_id(int(spec.get("compartment_id", -1))) if _flood != null else null
		tasks = _focus_tasks(room) if room != null else []
	if tasks.is_empty():
		return out

	# 保护认领容量预填充：受保护成员占用的合闸/分舱先计入容量池。
	var used_keys: Dictionary = {}
	var counts: Dictionary = {}
	for t0: Dictionary in tasks:
		if _is_protected_target(t0, prot):
			used_keys[str(t0["key"])] = 1
			var kn0 := str(t0["kind_name"])
			counts[kn0] = int(counts.get(kn0, 0)) + 1
		elif str(t0["kind_name"]) == TASK_BAIL and (prot["compartments"] as Dictionary).has(int(t0["comp_id"])):
			counts[TASK_BAIL] = int(counts.get(TASK_BAIL, 0)) + 1

	var pool: Array = []
	var opts_by_cid: Dictionary = {}
	var roster_index_by_cid: Dictionary = {}
	var all_comps: Array = _crew.get_companions()
	for ri: int in range(all_comps.size()):
		roster_index_by_cid[String(all_comps[ri].card_id)] = ri
	for comp in all_comps:
		if (prot["ids"] as Dictionary).has(String(comp.card_id)):
			continue
		var raw_opts := _options_for(comp, tasks, is_power, maps)
		var opts: Array[Dictionary] = []
		for opt_v: Variant in raw_opts:
			var od: Dictionary = opt_v as Dictionary
			if _is_protected_target(od["task"], prot):
				continue
			opts.append(od)
		if opts.is_empty():
			continue
		pool.append(comp)
		opts_by_cid[String(comp.card_id)] = opts

	var k_max := mini(pool.size(), int(_cfg.get("breaker_max_companions", 1))) if is_power else mini(pool.size(), int(_cfg.get("focus_max_companions", 2)))
	if k_max <= 0:
		return out

	var items: Array[Dictionary] = []
	var assigned_ids: Dictionary = {}

	# 阶段 0：仍处有效承诺且未失效（或承诺到期但迟滞保持）的既有指派优先保留。
	for comp0 in pool:
		var cid := String(comp0.card_id)
		if not _commit.has(cid) or items.size() >= k_max:
			continue
		var rec: Dictionary = _commit[cid]
		if int(rec.get("serial", _active_serial)) != _active_serial:
			continue
		var opts_c: Array = opts_by_cid[cid]
		var cur_opt: Dictionary = {}
		for ov: Variant in opts_c:
			var od: Dictionary = ov as Dictionary
			if str(od["key"]) == str(rec.get("key", "")):
				cur_opt = od
				break
		if cur_opt.is_empty() or not _is_comp_task_valid_cheap(comp0, cur_opt["task"], is_power):
			continue
		var keep: bool = float(rec.get("remaining", 0.0)) > 0.0001
		if not keep:
			var best_alt: Dictionary = {}
			for alt_v: Variant in opts_c:
				var alt: Dictionary = alt_v as Dictionary
				if str(alt["key"]) == str(cur_opt["key"]):
					continue
				if _used_count(used_keys, str(alt["key"])) > 0 or not _category_allowed(alt["task"], counts, room, spec):
					continue
				best_alt = alt
				break
			if best_alt.is_empty() or float(best_alt["score"]) < float(cur_opt["score"]) + float(_cfg.get("switch_hysteresis_score", 25.0)):
				keep = true
		if keep and _category_allowed(cur_opt["task"], counts, room, spec):
			items.append(_make_plan_item(comp0, cur_opt, maxf(float(rec.get("remaining", 0.0)), 0.0), spec))
			assigned_ids[cid] = true
			used_keys[str(cur_opt["key"])] = _used_count(used_keys, str(cur_opt["key"])) + 1
			var kn := str(cur_opt["task"]["kind_name"])
			counts[kn] = int(counts.get(kn, 0)) + 1

	# 全局「成员 × 任务」组合统一排序（统一评分已含真实跨层 path_cost 惩罚、职责偏置与连续性），再择优匹配。
	var all_pairs: Array[Dictionary] = []
	for comp1 in pool:
		var cid1 := String(comp1.card_id)
		if assigned_ids.has(cid1):
			continue
		for opt_v: Variant in (opts_by_cid[cid1] as Array):
			all_pairs.append({
				"comp": comp1, "cid": cid1, "comp_index": int(roster_index_by_cid.get(cid1, 99999)),
				"opt": opt_v as Dictionary,
			})
	all_pairs.sort_custom(_pair_better)

	# 第一轮：不同任务键优先，全局最优组合先选（不再名单首人先到先得）。
	for p1: Dictionary in all_pairs:
		if items.size() >= k_max:
			break
		if assigned_ids.has(str(p1["cid"])):
			continue
		var opt1: Dictionary = p1["opt"]
		var key1 := str(opt1["key"])
		if _used_count(used_keys, key1) > 0 or not _category_allowed(opt1["task"], counts, room, spec):
			continue
		if not _is_comp_task_valid_cheap(p1["comp"], opt1["task"], is_power):
			continue
		items.append(_make_plan_item(p1["comp"], opt1, float(_cfg.get("min_commit_sec", 1.5)), spec))
		assigned_ids[str(p1["cid"])] = true
		used_keys[key1] = _used_count(used_keys, key1) + 1
		var kn1 := str(opt1["task"]["kind_name"])
		counts[kn1] = int(counts.get(kn1, 0)) + 1

	# 第二轮：仍按全局排序补齐剩余名额，满足阈值才允许协同抢修 / 第二人舀水。
	if not is_power and items.size() < k_max:
		for p2: Dictionary in all_pairs:
			if items.size() >= k_max:
				break
			if assigned_ids.has(str(p2["cid"])):
				continue
			var opt2: Dictionary = p2["opt"]
			var t2: Dictionary = opt2["task"]
			var kn2 := str(t2["kind_name"])
			if kn2 == TASK_REPAIR:
				var coop_ok := float(t2.get("time_left", 999.0)) <= float(_cfg.get("urgent_time_sec", 6.0)) \
					or room.level >= float(_cfg.get("coop_water_pct", 80.0)) \
					or not _has_unused_executable_task(tasks, used_keys)
				if not coop_ok:
					continue
			elif not _category_allowed(t2, counts, room, spec):
				continue
			if not _is_comp_task_valid_cheap(p2["comp"], t2, is_power):
				continue
			items.append(_make_plan_item(p2["comp"], opt2, float(_cfg.get("min_commit_sec", 1.5)), spec))
			assigned_ids[str(p2["cid"])] = true
			used_keys[str(opt2["key"])] = _used_count(used_keys, str(opt2["key"])) + 1
			counts[kn2] = int(counts.get(kn2, 0)) + 1

	out["items"] = items
	out["imminent_external_ok"] = _validate_imminent_external_handlers(items, prot)
	if is_power and items.size() > 0:
		out["resolved_power_source"] = (items[0]["task"] as Dictionary)["cell"]
	return out
func _used_count(d: Dictionary, key: String) -> int:
	return int(d.get(key, 0))


func _has_unused_executable_task(tasks: Array[Dictionary], used_keys: Dictionary) -> bool:
	for t: Dictionary in tasks:
		if str(t.get("kind_name", "")) == TASK_PREPOSITION:
			continue
		if _used_count(used_keys, str(t["key"])) == 0:
			return true
	return false


func _make_plan_item(comp, opt: Dictionary, commit_remaining: float, spec: Dictionary) -> Dictionary:
	return {
		"comp": comp, "task": opt["task"], "path": opt["path"], "stand_cell": opt["stand_cell"],
		"score": opt["score"], "commit_remaining": commit_remaining,
	}


func _apply_plan_items(items: Array) -> void:
	_commit.clear()
	var keep_cids: Dictionary = {}
	for it_v: Variant in items:
		var it: Dictionary = it_v as Dictionary
		var comp = it["comp"]
		var task: Dictionary = it["task"]
		_apply_task_to_comp(comp, task, it["path"], it["stand_cell"])
		keep_cids[String(comp.card_id)] = true
		_commit[String(comp.card_id)] = {
			"key": str(task["key"]), "score": float(it["score"]), "remaining": float(it["commit_remaining"]),
			"serial": _active_serial, "kind": str(task["kind_name"]), "comp_id": int(task.get("comp_id", -1)),
		}
	for comp2 in _crew.get_companions():
		if not keep_cids.has(String(comp2.card_id)):
			clear_member_marker(comp2)


func _apply_task_to_comp(comp, task: Dictionary, full_path: Array, stand_cell: Vector2i) -> void:
	var kn := str(task["kind_name"])
	comp.command_task_kind = StringName(kn)
	comp.command_preposition = kn == TASK_PREPOSITION
	comp.command_commit_key = str(task["key"])
	match kn:
		TASK_REPAIR:
			comp.task_kind = CrewSystem.ACTION_REPAIR
			comp.target_hazard = task["hazard"]
			comp.target_cell = task["cell"]
			comp.target_stand_cell = stand_cell
			comp.target_compartment_id = -1
		TASK_BREAKER:
			comp.task_kind = CrewSystem.ACTION_BREAKER
			comp.target_hazard = null
			comp.target_cell = task["cell"]
			comp.target_stand_cell = stand_cell
			comp.target_compartment_id = -1
		TASK_BAIL:
			comp.task_kind = CrewSystem.ACTION_BAIL
			comp.target_hazard = null
			comp.target_compartment_id = int(task["comp_id"])
			comp.target_stand_cell = stand_cell
			comp.target_cell = stand_cell
		TASK_PUMP_CLEAR:
			comp.task_kind = CrewSystem.ACTION_CLEAR_PUMP
			comp.target_hazard = null
			comp.target_cell = task["cell"]
			comp.target_stand_cell = stand_cell
			comp.target_compartment_id = -1
		TASK_PREPOSITION:
			comp.task_kind = CrewSystem.ACTION_IDLE
			comp.target_hazard = null
			comp.target_compartment_id = int(task["comp_id"])
			comp.target_cell = stand_cell
			comp.target_stand_cell = stand_cell
	_apply_reused_path(comp, full_path)


func _apply_reused_path(comp, full_path: Array) -> void:
	var tail: Array = []
	for i: int in range(1, full_path.size()):
		tail.append(full_path[i])
	var same: bool = comp.path.size() == tail.size()
	if same:
		for i2: int in range(tail.size()):
			if comp.path[i2] != tail[i2]:
				same = false
				break
	if same:
		return
	_crew._set_companion_path(comp, full_path)


func _claims_for_task(claims: Dictionary, task: Dictionary, comp) -> void:
	var kn := str(task["kind_name"])
	if kn == TASK_REPAIR:
		(claims["hazards"] as Dictionary)[task["cell"]] = true
	elif kn == TASK_BREAKER and not bool(task.get("guard_only", false)):
		(claims["breakers"] as Dictionary)[task["cell"]] = true
	elif kn == TASK_BAIL:
		(claims["compartments"] as Dictionary)[int(task["comp_id"])] = true
	elif kn == TASK_PUMP_CLEAR:
		if claims.has("pumps") and claims["pumps"] is Dictionary:
			(claims["pumps"] as Dictionary)[task["cell"]] = true


func _is_comp_task_still_valid_runtime(comp) -> bool:
	if not is_active() or comp.command_task_kind == &"":
		return false
	var kn := str(comp.command_task_kind)
	if kn == TASK_REPAIR:
		var h: Interactable = comp.target_hazard
		return h != null and is_instance_valid(h) and not h.is_resolved() and h.get_cell() != _player_hazard_intent_cell() \
			and HULL_REACH.is_valid_repair_stand(_grid, _ops, h.get_cell(), comp.cell if comp.path.is_empty() else comp.target_stand_cell, HazardManager.REACH_RADIUS)
	if kn == TASK_BREAKER and not comp.command_preposition:
		return _flood != null and _flood.is_reset_target(comp.target_cell) and comp.target_cell != _crew._player_active_breaker_cell()
	if kn == TASK_BAIL:
		var room: FloodSystem.Compartment = _flood.get_compartment_by_id(comp.target_compartment_id) if _flood != null else null
		return room != null and room.level > 0.0 and _flood.can_bail_at(comp.target_stand_cell)
	if kn == TASK_PUMP_CLEAR:
		return _flood != null and _flood.is_pump_impaired(comp.target_cell)
	if comp.command_preposition:
		if active_kind == KIND_POWER:
			for pw: Dictionary in _power_warnings():
				if _normalize_cell(pw.get("target_cell", Vector2i(-1, -1))) == active_power_source or (int(pw.get("compartment_id", -1)) >= 0 and int(pw.get("compartment_id", -1)) == _flood.get_compartment_id_for_cell(active_power_source)):
					return true
			return false
		for w: Dictionary in _all_public_warnings():
			if bool(w.get("persistent", false)) or float(w.get("remaining_sec", 0.0)) <= 0.0:
				continue
			if int(w.get("compartment_id", -1)) == comp.target_compartment_id and str(w.get("recommended_command", "focus")) == "focus":
				return true
		return false
	return false
func is_member_task_invalid(comp) -> bool:
	return not _is_comp_task_still_valid_runtime(comp)


## 玩家下达的重点抢险 / 应急保电指派必须完全穿透 crew_vision_limit 等自主视野限制：
## 本函数 _compute_plan / _apply_plan_items 路径不读取任何视野限制；
## 仅未被指挥占用的其余同伴回落到 CrewSystem._assign_tasks_fallback 时仍遵守视野限制。
func assign_tasks(portal_routes_changed: bool) -> void:
	if not is_active():
		return
	var plan_res := _compute_plan(_active_spec, false)
	var items: Array = plan_res.get("items", [])
	var prot: Dictionary = plan_res.get("protected_info", _compute_protected_info())
	_apply_plan_items(items)

	var skip_ids: Dictionary = (prot["ids"] as Dictionary).duplicate(true)
	for it2: Dictionary in items:
		skip_ids[String(it2["comp"].card_id)] = true
	var claims := {"hazards": (prot["hazards"] as Dictionary).duplicate(true), "compartments": (prot["compartments"] as Dictionary).duplicate(true), "breakers": (prot["breakers"] as Dictionary).duplicate(true), "pumps": {}, "standby": {}}
	for comp in _crew.get_companions():
		if (prot["ids"] as Dictionary).has(String(comp.card_id)) and not _commit.has(String(comp.card_id)):
			clear_member_marker(comp)
	for it3: Dictionary in items:
		_claims_for_task(claims, it3["task"], it3["comp"])
	_crew._assign_tasks_fallback(portal_routes_changed, skip_ids, claims)


func get_highlight_info() -> Dictionary:
	if not draft.is_empty():
		var is_power_draft := str(draft.get("kind", "")) == KIND_POWER
		return {
			"visible": true, "draft": true, "kind": str(draft.get("kind", KIND_FOCUS)),
			"compartment_id": int(draft.get("compartment_id", -1)),
			"label": ("保电草案 · 预计 %d 人" if is_power_draft else "草案 · 预计 %d 人") % int(draft.get("estimated_count", 0)),
		}
	if is_active():
		return {
			"visible": true, "draft": false, "kind": active_kind, "compartment_id": active_compartment_id,
			"label": "%s %d 人 · %.1f 秒" % [_kind_label(active_kind), _commit.size(), active_remaining],
		}
	return {}
# —————————————————————— 快照 ——————————————————————

func _vec_json(v: Vector2i) -> Array:
	return [v.x, v.y]


func _draft_to_json(d: Dictionary) -> Dictionary:
	if d.is_empty():
		return {}
	return {
		"kind": str(d.get("kind", KIND_FOCUS)),
		"compartment_id": int(d.get("compartment_id", -1)),
		"anchor_cell": _vec_json(d.get("anchor_cell", Vector2i(-1, -1))),
		"power_source": _vec_json(d.get("power_source", Vector2i(-1, -1))),
		"estimated_count": int(d.get("estimated_count", 0)),
	}


func export_state() -> Dictionary:
	var commits: Array[Dictionary] = []
	for cid: String in _commit.keys():
		var r: Dictionary = _commit[cid]
		commits.append({
			"card_id": cid, "key": str(r.get("key", "")), "score": float(r.get("score", 0.0)),
			"remaining": float(r.get("remaining", 0.0)), "kind": str(r.get("kind", "")),
			"comp_id": int(r.get("comp_id", -1)), "serial": int(r.get("serial", _active_serial)),
		})
	return {
		"version": 1, "uses_max": uses_max, "uses_remaining": uses_remaining,
		"cooldown_remaining": cooldown_remaining, "active_remaining": active_remaining,
		"active_kind": active_kind, "active_compartment_id": active_compartment_id,
		"active_anchor_cell": _vec_json(active_anchor_cell), "active_power_source": _vec_json(active_power_source),
		"active_spec": _export_spec(), "power_target_started_faulted": _power_target_started_faulted,
		"active_serial": _active_serial, "serial_counter": _command_serial_counter,
		"draft": _draft_to_json(draft), "commits": commits, "manual_compound": _manual_compound,
	}


func _export_spec() -> Dictionary:
	if _active_spec.is_empty():
		return {}
	return {
		"kind": str(_active_spec.get("kind", KIND_FOCUS)), "compartment_id": int(_active_spec.get("compartment_id", -1)),
		"anchor_cell": _vec_json(_active_spec.get("anchor_cell", Vector2i(-1, -1))),
		"power_source": _vec_json(_active_spec.get("power_source", Vector2i(-1, -1))),
	}


func import_state(data: Dictionary) -> void:
	reset_all()
	if data.is_empty():
		return
	_manual_compound = bool(data.get("manual_compound", false))
	uses_max = maxi(int(data.get("uses_max", _compute_max_uses())), 0)
	uses_remaining = clampi(int(data.get("uses_remaining", uses_max)), 0, uses_max)
	cooldown_remaining = maxf(float(data.get("cooldown_remaining", 0.0)), 0.0)
	active_remaining = maxf(float(data.get("active_remaining", 0.0)), 0.0)
	_command_serial_counter = maxi(int(data.get("serial_counter", 0)), 0)
	_active_serial = maxi(int(data.get("active_serial", 0)), 0)
	if int(_crew.get("_phase")) != GameCycle.Phase.NIGHT:
		uses_remaining = uses_max if cooldown_remaining <= 0.0 else uses_remaining
		cooldown_remaining = 0.0
		active_remaining = 0.0
		return

	var dj: Dictionary = data.get("draft", {}) if data.get("draft", {}) is Dictionary else {}
	if not dj.is_empty():
		draft = {
			"kind": normalize_kind(str(dj.get("kind", KIND_FOCUS))), "compartment_id": int(dj.get("compartment_id", -1)),
			"anchor_cell": _normalize_cell(dj.get("anchor_cell", [])), "power_source": _normalize_cell(dj.get("power_source", [])),
			"estimated_count": maxi(int(dj.get("estimated_count", 0)), 0),
		}
	if active_remaining <= 0.0 or str(data.get("active_kind", "")) == "":
		return
	var kind := normalize_kind(str(data.get("active_kind", "")))
	if kind not in [KIND_FOCUS, KIND_POWER]:
		return
	active_kind = kind
	active_compartment_id = int(data.get("active_compartment_id", -1))
	active_anchor_cell = _normalize_cell(data.get("active_anchor_cell", []))
	active_power_source = _normalize_cell(data.get("active_power_source", []))
	_power_target_started_faulted = bool(data.get("power_target_started_faulted", false))
	var sd: Dictionary = data.get("active_spec", {}) if data.get("active_spec", {}) is Dictionary else {}
	_active_spec = {
		"kind": kind, "compartment_id": active_compartment_id, "anchor_cell": active_anchor_cell,
		"power_source": _normalize_cell(sd.get("power_source", _vec_json(active_power_source))),
	}
	for rv: Variant in (data.get("commits", []) as Array):
		if rv is Dictionary:
			var rd: Dictionary = rv as Dictionary
			var cid := str(rd.get("card_id", ""))
			if _crew.get_companion(StringName(cid)) != null:
				_commit[cid] = {
					"key": str(rd.get("key", "")), "score": float(rd.get("score", 0.0)),
					"remaining": maxf(float(rd.get("remaining", 0.0)), 0.0), "serial": _active_serial,
					"kind": str(rd.get("kind", "")), "comp_id": int(rd.get("comp_id", -1)),
				}
	# 快照恢复承诺与生效状态；当次行程不重扣次数，由下次 advance 按承诺计时触发一次一致重派。
	_request_retarget()
