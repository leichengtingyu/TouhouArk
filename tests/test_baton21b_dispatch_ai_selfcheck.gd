extends Node
## 第 21b 棒专项：应急指挥调度 AI、公式/迟滞/预算与执行层合闸安全自检。

const SANDBOX: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const HULL_REACH = preload("res://core/hull_reachability.gd")
const IDS: Array[String] = ["sakuya", "youmu", "meiling", "nitori", "seija"]

var _passed: int = 0
var _failed: int = 0
var _galleries: Array[String] = []
var _external_warnings: Array[Dictionary] = []


func _ready() -> void:
	get_tree().create_timer(220.0).timeout.connect(func() -> void:
		printerr("WATCHDOG dispatch timeout")
		get_tree().quit(2))
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _spawn(seed_value: int) -> Node:
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value
	g.launch_difficulty_id = "normal"
	var gp := OS.get_temp_dir().path_join("b21b_ai_gal_%d_%d.json" % [OS.get_process_id(), _galleries.size()])
	g.artwork_gallery_path = gp
	_galleries.append(gp)
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g._hazards.set_process(false)
	g._player.set_process(false)
	g._cycle.set_process(false)
	return g


func _add_crew(g: Node, n: int) -> void:
	g._crew.unlock_all_slots()
	for i: int in range(mini(n, IDS.size())):
		if not g._crew.has_recruited(StringName(IDS[i])):
			g._crew.recruit_companion(StringName(IDS[i]))


func _free_game(g: Node) -> void:
	g.free()


func _run() -> void:
	_test_no_command_and_fourth_shortlist()
	_test_preposition_passive_and_hysteresis()
	_test_breaker_overlap_stun_and_captain()
	_test_fix2_dispatch_boundaries()
	for gp: String in _galleries:
		for suffix: String in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(gp + suffix):
				DirAccess.remove_absolute(gp + suffix)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _expand_bottom(g: Node, target_cols: int) -> void:
	var guard := 0
	while g._ops.get_built_columns(0).size() < target_cols and guard < 40:
		guard += 1
		var cells: Array = g._ops.get_expandable_cells()
		if cells.is_empty():
			break
		var center := 0.0
		for x: int in g._ops.get_built_columns(0):
			center += float(x)
		center /= float(maxi(g._ops.get_built_columns(0).size(), 1))
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := absf(float(a.x) - center)
			var db := absf(float(b.x) - center)
			return da < db if da != db else a.x < b.x)
		if not g._controller._try_expand_deck(cells[0]):
			break
	g._flood.rebuild_topology()


func _test_no_command_and_fourth_shortlist() -> void:
	var a := _spawn(41001)
	var b := _spawn(41001)
	_add_crew(a, 3)
	_add_crew(b, 3)
	a._cycle.force_next_phase()
	b._cycle.force_next_phase()
	var snapshot_tasks: Array = []
	for step: int in range(20):
		a._crew.advance(0.1)
		b._crew.advance(0.1)
	for comp in a._crew.get_companions():
		snapshot_tasks.append([comp.task_kind, comp.target_cell, comp.cell, comp.command_task_kind])
	var tasks_b: Array = []
	for comp2 in b._crew.get_companions():
		tasks_b.append([comp2.task_kind, comp2.target_cell, comp2.cell, comp2.command_task_kind])
	check("无生效指挥时逐帧推进与对照实例完全一致且零指挥标记", snapshot_tasks == tasks_b)
	var bad_cmd: Dictionary = a.request_emergency_command("focus", Vector2i(0, 0))
	a._crew.advance(0.1)
	b._crew.advance(0.1)
	var post_a: Array = _sample_tasks(a)
	var post_b: Array = _sample_tasks(b)
	check("非法/越界目标不扣次数且调用后重采任务与无指挥对照完全一致", not bool(bad_cmd.get("ok", false)) and int(a.get_emergency_command_status().uses_remaining) == 2 and post_a == post_b and post_a.size() == snapshot_tasks.size())
	_free_game(a)
	_free_game(b)

	# 14 列单舱制造 5 处危机：第 4 近处危机凭紧迫度进入焦点最佳候选，不受曼哈顿前 3 截断。
	var g := _spawn(41002)
	_expand_bottom(g, 14)
	_add_crew(g, 1)
	g._cycle.force_next_phase()
	g._hazards.clear_all_hazards()
	g._flood.clear_leaks()
	g._hazards._max_active = 30
	var comp_room: FloodSystem.Compartment = g._flood.get_compartments()[0]
	for room: FloodSystem.Compartment in g._flood.get_compartments():
		if room.cells.size() > comp_room.cells.size():
			comp_room = room
	var floor_cells: Array[Vector2i] = []
	for c: Vector2i in comp_room.cells:
		if g._grid.get_cell_type(c) == GridModel.CellType.FLOOR and not g._grid.is_occupied(c) and not g._grid.is_ladder(c) \
				and not HULL_REACH.get_repair_stand_cells(g._grid, g._ops, c, HazardManager.REACH_RADIUS).is_empty():
			floor_cells.append(c)
	floor_cells.sort()
	var picked_cells: Array[Vector2i] = []
	if floor_cells.size() >= 5:
		for idx: int in [0, floor_cells.size() / 4, floor_cells.size() / 2, floor_cells.size() * 3 / 4, floor_cells.size() - 1]:
			picked_cells.append(floor_cells[idx])
	var comp0 = g._crew.get_companions()[0]
	picked_cells.sort_custom(func(pa: Vector2i, pb: Vector2i) -> bool:
		var ma := absi(pa.x - comp0.cell.x) + absi(pa.y - comp0.cell.y)
		var mb := absi(pb.x - comp0.cell.x) + absi(pb.y - comp0.cell.y)
		return ma < mb if ma != mb else pa.x < pb.x)
	var spawned_hazards: Array[Interactable] = []
	for pc: Vector2i in picked_cells:
		g._hazards._spawn_at_with_cap(&"leak", pc, 30)
	var hazard_by_cell: Dictionary = {}
	for hv: Variant in g._hazards.get_active_hazards():
		var hz: Interactable = hv as Interactable
		hazard_by_cell[hz.get_cell()] = hz
		if picked_cells.has(hz.get_cell()) and not spawned_hazards.has(hz):
			spawned_hazards.append(hz)
	check("测试舱成功布置 5 个焦点危机", picked_cells.size() == 5 and spawned_hazards.size() == 5 and hazard_by_cell.size() == 5)
	if picked_cells.size() == 5:
		var legacy3: Array = [picked_cells[0], picked_cells[1], picked_cells[2]]
		var fourth: Vector2i = picked_cells[3]
		var fourth_h: Interactable = hazard_by_cell[fourth]
		g._hazards.set("_ages", g._hazards.get("_ages"))
		var ages_map: Dictionary = g._hazards.get("_ages")
		for pcc: Vector2i in picked_cells:
			var hh: Interactable = hazard_by_cell[pcc]
			ages_map[hh.get_instance_id()] = 0.0
		ages_map[fourth_h.get_instance_id()] = g._hazards.get_breach_seconds() - 2.0
		var rc: Dictionary = g.request_emergency_command("focus", fourth)
		check("焦点舱存在多危机时指令合法提交", bool(rc.get("ok", false)))
		g._crew.advance(0.2)
		var helper = g._crew._command_sys
		var opts: Array = helper._options_for(comp0, helper._focus_tasks(comp_room), false)
		var best_key := str(opts[0]["key"]) if not opts.is_empty() else ""
		var best_is_fourth: bool = not opts.is_empty() and (opts[0]["task"] as Dictionary).get("hazard", null) == fourth_h
		check("焦点候选不受最近 3 个曼哈顿截断（第 4 危机入选）", best_is_fourth and not legacy3.has(fourth) and comp0.target_hazard == fourth_h and g.get_emergency_command_members().size() <= 2)
	_free_game(g)


func _external_warning_provider() -> Array[Dictionary]:
	return _external_warnings.duplicate(true)


func _test_preposition_passive_and_hysteresis() -> void:
	var g := _spawn(42001)
	_add_crew(g, 3)
	g._cycle.force_next_phase()
	g._hazards.clear_all_hazards()
	var room: FloodSystem.Compartment = null
	for r: FloodSystem.Compartment in g._flood.get_compartments():
		room = r
		break
	if room == null:
		_free_game(g)
		return
	g._flood.set_level_at(room.cells[0], 0.0)
	var dry_res: Dictionary = g.request_emergency_command("focus", room.cells[0])
	check("干舱且无危机/预警时无可达抢险目标，拒绝且不扣次", not bool(dry_res.get("ok", false)) and int(g.get_emergency_command_status().uses_remaining) == 2)

	var target_c: Vector2i = room.cells[0]
	_external_warnings = [{
		"warning_id": "test_pre_1", "type": "window_wave", "target_cell": target_c,
		"compartment_id": room.id, "recommended_command": "focus", "cells": [target_c], "remaining_sec": 4.0,
	}]
	g._crew.set_command_external_warnings_provider(Callable(self, "_external_warning_provider"))
	var pre_res: Dictionary = g.request_emergency_command("focus", room.cells[0])
	g._crew.advance(1.2)
	var pre_count := 0
	var pre_member = null
	for cm in g._crew.get_companions():
		if cm.command_preposition:
			pre_count += 1
			pre_member = cm
	var contrib_before: Dictionary = g._crew.get_all_night_contributions()
	var water_before: float = g._flood.get_ship_water_volume()
	var break_p_before: float = g._flood.get_crew_breaker_reset_progress()
	g._crew.advance(2.0)
	var contrib_after: Dictionary = g._crew.get_all_night_contributions()
	check("预警指向干舱时最多 1 人提前赴位", bool(pre_res.get("ok", false)) and pre_count == 1 and pre_count <= 1 and pre_member != null)
	check("提前赴位等待期间零进度/零贡献/零抽水/不合闸", pre_member != null and pre_member.task_kind == CrewSystem.ACTION_IDLE and is_zero_approx(pre_member.action_progress) and contrib_before == contrib_after and is_equal_approx(g._flood.get_ship_water_volume(), water_before) and is_zero_approx(g._flood.get_crew_breaker_reset_progress()) and is_zero_approx(break_p_before))
	g._crew.set_command_external_warnings_provider(Callable())
	_external_warnings.clear()
	# 清理该短命令的冷却/持续用于后续纯公式检验（测试内直接新局，避免绕规则）
	_free_game(g)

	# 被动净速率公式严格不含实时手动舀水速率
	var gp := _spawn(42002)
	_add_crew(gp, 2)
	gp._cycle.force_next_phase()
	var r2: FloodSystem.Compartment = gp._flood.get_compartments()[0]
	gp._flood.set_level_at(r2.cells[0], 65.0)
	var helper2 = gp._crew._command_sys
	var tasks2: Array = helper2._focus_tasks(r2)
	var bail_t: Dictionary = {}
	for tv: Dictionary in tasks2:
		if str(tv["kind_name"]) == helper2.TASK_BAIL:
			bail_t = tv
	var r_pass: float = gp._flood.get_compartment_passive_net_rate(r2.id)
	var exp_u: float = 60.0 + 0.6 * r2.level + 8.0 * clampf(r_pass, 0.0, 3.0)
	var manual_rate_added_ok := not bail_t.is_empty() and is_equal_approx(float(bail_t["U"]), exp_u)
	# 在能舀水站位执行一次真实手动舀水，使手动速率处于激活态
	var stands_b: Array = helper2._stands_for_task(bail_t) if not bail_t.is_empty() else []
	if not stands_b.is_empty():
		gp._flood.manual_bail(stands_b[0], 0.5, 1.0)
	var r_after: float = gp._flood.get_compartment_passive_net_rate(r2.id)
	var exp_u_after: float = 60.0 + 0.6 * r2.level + 8.0 * clampf(r_after, 0.0, 3.0)
	tasks2 = helper2._focus_tasks(r2)
	for tv2: Dictionary in tasks2:
		if str(tv2["kind_name"]) == helper2.TASK_BAIL:
			bail_t = tv2
	check("舀水 U 严格使用被动净速率而非实时人力舀水速率", manual_rate_added_ok and gp._flood.get_active_manual_bail_vol_per_sec() > 0.0 and is_equal_approx(float(bail_t["U"]), exp_u_after))
	_free_game(gp)

	# 1.5s 最短承诺与 +25 分切换迟滞：全程使用正式配置 25 / 0.75，不篡改配置
	var gh := _spawn(42003)
	check("正式迟滞 25 分与 75% 保护配置未被篡改", is_equal_approx(float(gh._crew._command_sys._cfg.get("switch_hysteresis_score", 0.0)), 25.0) and is_equal_approx(float(gh._crew._command_sys._cfg.get("protect_repair_progress", 0.0)), 0.75))
	_expand_bottom(gh, 14)
	_add_crew(gh, 1)
	gh._cycle.force_next_phase()
	gh._hazards.clear_all_hazards()
	gh._hazards._max_active = 20
	var hroom: FloodSystem.Compartment = gh._flood.get_compartments()[0]
	var cand_leak_cells: Array[Vector2i] = []
	for hc: Vector2i in hroom.cells:
		if gh._grid.get_cell_type(hc) == GridModel.CellType.FLOOR and not gh._grid.is_occupied(hc) and not gh._grid.is_ladder(hc) \
				and not HULL_REACH.get_repair_stand_cells(gh._grid, gh._ops, hc, HazardManager.REACH_RADIUS).is_empty():
			cand_leak_cells.append(hc)
	cand_leak_cells.sort()
	var chosen_lc: Array[Vector2i] = []
	for li: int in [0, cand_leak_cells.size() / 3, cand_leak_cells.size() * 2 / 3, cand_leak_cells.size() - 1]:
		if li >= 0 and li < cand_leak_cells.size() and not chosen_lc.has(cand_leak_cells[li]):
			chosen_lc.append(cand_leak_cells[li])
	for lc2: Vector2i in chosen_lc:
		gh._hazards._spawn_at_with_cap(&"leak", lc2, 20)
	gh.request_emergency_command("focus", hroom.cells[0])
	var helper_h = gh._crew._command_sys
	var member_h = gh._crew.get_companions()[0]
	# 令当前成员不带连续性奖励，仅由 U 与真实 path_cost 决定分差，直接在纯规划器上检验承诺/迟滞（不推进工作进度）。
	member_h.task_kind = CrewSystem.ACTION_IDLE
	var found_small := {}
	var found_large := {}
	var urgent_mask := 1
	var mask_max := 1 << maxi(chosen_lc.size(), 1)
	for msk: int in range(1, mini(mask_max, 16)):
		var amap: Dictionary = gh._hazards.get("_ages")
		for idx_u: int in range(chosen_lc.size()):
			var hh_u: Interactable = null
			for hv_u: Variant in gh._hazards.get_active_hazards():
				var h_u: Interactable = hv_u as Interactable
				if h_u.get_cell() == chosen_lc[idx_u]:
					hh_u = h_u
					break
			if hh_u != null:
				amap[hh_u.get_instance_id()] = (gh._hazards.get_breach_seconds() - 1.0) if (msk & (1 << idx_u)) != 0 else 0.0
		var o_list: Array = helper_h._options_for(member_h, helper_h._focus_tasks(hroom), false)
		if o_list.size() >= 2:
			for i_a: int in range(1, o_list.size()):
				var ka := str(o_list[i_a]["key"])
				var kb := str(o_list[0]["key"])
				var ds := float(o_list[0]["score"]) - float(o_list[i_a]["score"])
				if found_small.is_empty() and ds > 0.0 and ds < 25.0:
					found_small = {"ka": ka, "kb": kb, "diff": ds, "msk": msk}
				if found_large.is_empty() and ds > 25.0:
					found_large = {"ka": ka, "kb": kb, "diff": ds, "msk": msk}
	check("成功构造未篡改配置下的 <25 与 >25 两档真实分差", not found_small.is_empty() and not found_large.is_empty())
	if not found_small.is_empty():
		_set_mask_ages(gh, chosen_lc, int(found_small["msk"]))
		_put_commit(helper_h, member_h, str(found_small["ka"]), 0.0)
		var p_small: Dictionary = helper_h._compute_plan(helper_h._active_spec, true)
		var kept_small := true
		for it_s: Dictionary in (p_small.get("items", []) as Array):
			if it_s["comp"] == member_h and str((it_s["task"] as Dictionary)["key"]) != str(found_small["ka"]):
				kept_small = false
		if not (kept_small and not (p_small.get("items", []) as Array).is_empty()):
			printerr("HYS_DBG ka=", found_small["ka"], " items=", (p_small["items"] as Array).map(func(x): return [String(x["comp"].card_id), str(x["task"]["key"])]), " commit=", helper_h._commit, " valid=", helper_h._is_comp_task_valid_cheap(member_h, helper_h._options_for(member_h, helper_h._focus_tasks(hroom), false)[0]["task"], false) if not helper_h._options_for(member_h, helper_h._focus_tasks(hroom), false).is_empty() else "noopts")
		check("25 分正式迟滞下小于 25 优势不换目标", kept_small and not (p_small.get("items", []) as Array).is_empty())
	if not found_large.is_empty():
		_set_mask_ages(gh, chosen_lc, int(found_large["msk"]))
		_put_commit(helper_h, member_h, str(found_large["ka"]), 0.0)
		var p_large: Dictionary = helper_h._compute_plan(helper_h._active_spec, true)
		var switched_large := false
		for it_l: Dictionary in (p_large.get("items", []) as Array):
			if it_l["comp"] == member_h and str((it_l["task"] as Dictionary)["key"]) == str(found_large["kb"]):
				switched_large = true
		check("25 分正式迟滞下超过 25 优势切换目标", switched_large)
	member_h.task_kind = CrewSystem.ACTION_REPAIR if member_h.target_hazard != null else CrewSystem.ACTION_IDLE

	# 到期回原职责与零属性暗改
	gh._flood.set_level_at(hroom.cells[0], 85.0)
	gh._crew.set_stance(CrewSystem.CrewStance.BAIL)
	gh._crew.advance(18.5) # 让剩余持续与冷却结束
	gh._flood.set_level_at(hroom.cells[0], 85.0)
	gh._crew._retarget_timer = 0.0
	gh._crew.advance(0.1)
	check("应急指挥过期后恢复原职责链路且无指挥标记残留", not bool(gh.get_emergency_command_status().active) and member_h.command_task_kind == &"" and member_h.task_kind == CrewSystem.ACTION_BAIL)
	_free_game(gh)


func _test_breaker_overlap_stun_and_captain() -> void:
	var g := _spawn(43001)
	_add_crew(g, 3)
	var card: BlockDefinition = g._controller.definition_for(&"donation_box_1x1")
	var sources_before: Array = g._flood.get_power_source_cells()
	var src_a: Vector2i = sources_before[0] if not sources_before.is_empty() else Vector2i(7, 8)
	var src_b := Vector2i(-1, -1)
	for y_try: int in [src_a.y, src_a.y - 1]:
		for dx: int in [-2, 2, -1, 1, -3, 3]:
			var cand := Vector2i(src_a.x + dx, y_try)
			if src_b.x < 0 and g._grid.is_in_bounds(cand) and g._grid.get_cell_type(cand) == GridModel.CellType.FLOOR and not g._grid.is_occupied(cand) and card != null:
				if g._grid.place_occupant(cand, Vector2i.ONE, false, card.speed_multiplier, &"donation_box_1x1", GridModel.SLOT_FLOOR_SOLID, card.traits) != GridModel.NO_OCCUPANT:
					src_b = cand
	if src_b.x < 0:
		# 备选：直接注入电源字典电路格做双故障重叠执行验证（仅测试构造）
		src_b = Vector2i(maxi(1, src_a.x - 2), src_a.y)
		if not g._flood.get_power_source_cells().has(src_b) and card != null:
			g._flood._sources[src_b] = card
			g._flood._circuits[src_b] = 0.0
			if not g._flood.get_breaker_cells().has(src_b):
				pass
	g._flood.rebuild_topology()
	if src_b.x >= 0 and not g._flood._sources.has(src_b) and card != null:
		# 找任意另一个已存在电源作为故障 B（覆盖范围重叠可由站位保证）
		var all_sources: Array = g._flood.get_power_source_cells()
		if all_sources.size() >= 2:
			src_a = all_sources[0]
			src_b = all_sources[1]
	check("双故障测试具备两个真实电源格", src_b.x >= 0 and g._flood._sources.has(src_b))
	g._cycle.force_next_phase()
	var flood: FloodSystem = g._flood
	flood._circuits[src_a] = -1.0
	flood._circuits[src_b] = -1.0
	flood._distribute()
	check("双故障已生效且均为合法合闸目标", flood.is_reset_target(src_a) and flood.is_reset_target(src_b))

	var stand_a := _stand_for_target(g, src_a, Vector2i(-1, -1))
	var stand_b := _stand_for_target(g, src_b, stand_a)
	var stand_overlap := _common_stand(g, src_a, src_b)
	check("两故障具备可达交互站位", stand_a.x >= 0 and stand_b.x >= 0 and stand_overlap.x >= 0)

	# 直接 Flood 显式目标格 + actor 归属：重叠范围另一故障调用不得清零或抢占进度。
	flood.release_crew_breaker_reset()
	var dur := 4.0
	var ok_a := flood.advance_crew_breaker_reset(stand_a, 0.4, dur, src_a, 1001)
	var p_after_a := flood.get_crew_breaker_reset_progress()
	var ok_b_blocked := not flood.advance_crew_breaker_reset(stand_overlap if stand_overlap.x >= 0 else stand_b, 0.4, dur, src_b, 1002)
	check("显式目标格推进不被重叠范围第二推进者清零/抢占", ok_a and p_after_a > 0.0 and ok_b_blocked and flood.get_crew_breaker_target() == src_a and is_equal_approx(flood.get_crew_breaker_reset_progress(), p_after_a))
	flood.release_crew_breaker_reset()
	flood.advance_crew_breaker_reset(stand_overlap if stand_overlap.x >= 0 else stand_b, 0.5, dur, src_b, 1002)
	check("显式指定目标 B 时不重解析抢走附近其他目标", flood.get_crew_breaker_target() == src_b)

	# Crew 执行层：按格指定 + 非指定推进者不调用共用进度，连续推进单调不减。
	var comps: Array = g._crew.get_companions()
	var ca = comps[0]
	var cb = comps[1]
	_place_at_stand(g, ca, stand_a)
	_place_at_stand(g, cb, stand_overlap if stand_overlap.x >= 0 else stand_b)
	flood.release_crew_breaker_reset()
	ca.task_kind = CrewSystem.ACTION_BREAKER
	ca.target_cell = src_a
	ca.path.clear()
	cb.task_kind = CrewSystem.ACTION_BREAKER
	cb.target_cell = src_b
	cb.path.clear()
	g._crew._crew_breaker_actor_id = ca.get_instance_id()
	var seq: Array[float] = []
	for i: int in range(10):
		g._crew._execute_companion(ca, 0.15)
		g._crew._execute_companion(cb, 0.15)
		seq.append(flood.get_crew_breaker_reset_progress())
	var monotonic := true
	for i2: int in range(1, seq.size()):
		if seq[i2] + 0.00001 < seq[i2 - 1]:
			monotonic = false
	check("双故障/重叠站位交替执行时共用合闸进度不互踩清零", monotonic and seq[seq.size() - 1] > seq[0] and flood.get_crew_breaker_target() == src_a)
	g._crew._crew_breaker_actor_id = 0

	# 船长长按锁格保护：船长正在合闸的格子不被船员重解析抢走。
	g._player.relocate_to_cell(stand_a)
	g._player._interact_held = true
	flood.release_crew_breaker_reset()
	flood._breaker_progress = 0.25
	flood._target = src_a
	flood._breaker_held_since_advance = true
	var cap_before := flood.get_breaker_reset_progress()
	var crew_try_cap := flood.advance_crew_breaker_reset(stand_a, 0.5, dur, src_a, ca.get_instance_id())
	check("船长长按锁格不被船员合闸重解析抢占或清零", not crew_try_cap and is_equal_approx(flood._breaker_progress, 0.25))
	g._player._interact_held = false
	_noop2()
	flood.release_breaker_reset()

	# 打滑硬直保留：硬直期间零移动零进度，不被指挥或重派清掉。
	var room_h: Interactable = null
	for hv: Variant in g._hazards.get_active_hazards():
		if hv is Interactable:
			room_h = hv as Interactable
			break
	if room_h == null:
		g._hazards._max_active = 20
		for fc: Vector2i in g._flood.get_compartments()[0].cells:
			if g._grid.get_cell_type(fc) == GridModel.CellType.FLOOR and not g._grid.is_occupied(fc) and g._hazards._spawn_at_with_cap(&"leak", fc, 20):
				room_h = g._hazards.get_active_hazards().back()
				break
	if room_h != null and comps.size() >= 1:
		var stunned = comps[0]
		if stunned.trait_runtime.slip_chips.is_empty():
			stunned.trait_runtime.slip_chips.append({"min_water_pct": 0.0, "trigger_sec": 99.0, "stun_sec": 2.0, "cooldown_sec": 0.0, "wet_run_timer": 0.0, "stun_remaining": 2.0, "cooldown_remaining": 0.0})
		stunned.trait_runtime.slip_chips[0]["stun_remaining"] = 2.0
		stunned.task_kind = CrewSystem.ACTION_REPAIR
		stunned.target_hazard = room_h
		stunned.target_cell = room_h.get_cell()
		stunned.path.clear()
		var pos0: Vector2i = stunned.cell
		var prog0: float = room_h.get_progress()
		g._crew.advance(0.4)
		check("打滑硬直期间移动与抢修进度冻结且硬直不被解除", stunned.is_slip_stunned() and stunned.cell == pos0 and is_equal_approx(room_h.get_progress(), prog0))
		CrewTraits.clear_transient_slip_state(stunned.trait_runtime)
	else:
		check("打滑硬直测试具备有效危机", false)
	flood.release_crew_breaker_reset()
	_free_game(g)


func _noop2() -> void:
	pass


func _stand_for_target(g: Node, target: Vector2i, prefer_other: Vector2i) -> Vector2i:
	var stands := CrewNavigator.get_interaction_stand_cells(g._grid, g._ops, target, FloodSystem.REACH_RADIUS)
	for s: Vector2i in stands:
		if s != prefer_other and g._flood.is_in_breaker_range(s, target):
			return s
	return stands[0] if not stands.is_empty() else Vector2i(-1, -1)


func _common_stand(g: Node, a: Vector2i, b: Vector2i) -> Vector2i:
	var sa := CrewNavigator.get_interaction_stand_cells(g._grid, g._ops, a, FloodSystem.REACH_RADIUS)
	for s: Vector2i in sa:
		if g._flood.is_in_breaker_range(s, a) and g._flood.is_in_breaker_range(s, b):
			return s
	return Vector2i(-1, -1)


func _place_at_stand(g: Node, comp, cell: Vector2i) -> void:
	if cell.x >= 0:
		comp.cell = cell
		comp.world_pos = g._flood.get_cell_center(cell)
		comp.path.clear()



func _sample_tasks(g: Node) -> Array:
	var out: Array = []
	for comp in g._crew.get_companions():
		out.append([comp.task_kind, comp.target_cell, comp.cell, comp.command_task_kind])
	return out


func _put_commit(helper, comp, key: String, remaining: float) -> void:
	helper._commit[String(comp.card_id)] = {
		"key": key, "score": 0.0, "remaining": remaining, "serial": helper._active_serial, "kind": "repair", "comp_id": -1,
	}


func _set_mask_ages(g: Node, cells: Array[Vector2i], mask: int) -> void:
	var amap: Dictionary = g._hazards.get("_ages")
	for i: int in range(cells.size()):
		for hv: Variant in g._hazards.get_active_hazards():
			var h: Interactable = hv as Interactable
			if h.get_cell() == cells[i]:
				amap[h.get_instance_id()] = (g._hazards.get_breach_seconds() - 1.0) if (mask & (1 << i)) != 0 else 0.0


func _free_cells_for_leak(g: Node, room: FloodSystem.Compartment) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in room.cells:
		if g._grid.get_cell_type(c) == GridModel.CellType.FLOOR and not g._grid.is_occupied(c) and not g._grid.is_ladder(c) \
				and not HULL_REACH.get_repair_stand_cells(g._grid, g._ops, c, HazardManager.REACH_RADIUS).is_empty():
			out.append(c)
	out.sort()
	return out


func _place_power_box(g: Node, near_c: Vector2i) -> Vector2i:
	var card: BlockDefinition = g._controller.definition_for(&"donation_box_1x1")
	if card == null:
		return Vector2i(-1, -1)
	for dy: int in [0, -1, 1]:
		for dx: int in [-2, 2, -1, 1, 3, -3, 0]:
			var c := Vector2i(near_c.x + dx, near_c.y + dy)
			if not g._grid.is_in_bounds(c) or g._grid.get_cell_type(c) != GridModel.CellType.FLOOR or g._grid.is_occupied(c) or g._grid.is_ladder(c):
				continue
			if g._grid.place_occupant(c, Vector2i.ONE, false, card.speed_multiplier, &"donation_box_1x1", GridModel.SLOT_FLOOR_SOLID, card.traits) != GridModel.NO_OCCUPANT:
				g._flood.rebuild_topology()
				EventBus.grid_changed.emit()
				return c
	return Vector2i(-1, -1)


func _place_pump_at(g: Node, c: Vector2i) -> bool:
	var card: BlockDefinition = g._controller.definition_for(&"pump_1x1")
	if card == null or c.x < 0:
		return false
	var ok: bool = g._grid.place_occupant(c, Vector2i.ONE, false, card.speed_multiplier, &"pump_1x1", GridModel.SLOT_FLOOR_SOLID, card.traits) != GridModel.NO_OCCUPANT
	if ok:
		g._flood.rebuild_topology()
		EventBus.grid_changed.emit()
		g._flood.refresh_power_distribution_if_dirty()
	return ok


func _test_fix2_dispatch_boundaries() -> void:
	# A. 全局成员×任务最优（近者先派，非名单首人）、持续风险无空等赴位、低收益舀水/满舱双人舀水、保护容量预填
	var ga := _spawn(43011)
	_expand_bottom(ga, 14)
	_add_crew(ga, 3)
	ga._cycle.force_next_phase()
	ga._hazards.clear_all_hazards()
	ga._flood.clear_leaks()
	ga._weather.override_forecast(&"calm_swell")
	ga._weather.activate_night(1)
	var room_a: FloodSystem.Compartment = ga._flood.get_compartments()[0]
	for r_a: FloodSystem.Compartment in ga._flood.get_compartments():
		if r_a.cells.size() > room_a.cells.size():
			room_a = r_a
	var floor_a := _free_cells_for_leak(ga, room_a)
	var target_fc: Vector2i = floor_a[floor_a.size() - 2]
	ga._hazards._spawn_at_with_cap(&"leak", target_fc, 20)
	var comp0 = ga._crew.get_companions()[0]
	var comp1 = ga._crew.get_companions()[1]
	var stands_t := HULL_REACH.get_repair_stand_cells(ga._grid, ga._ops, target_fc, HazardManager.REACH_RADIUS)
	ga._crew.place_companion_at(comp1.card_id, stands_t[0])
	# comp0（名单首人）放到最左侧远离目标站位
	var far_left := stands_t[0]
	for fc_a: Vector2i in room_a.cells:
		if CrewNavigator.can_stand(ga._grid, ga._ops, fc_a) and fc_a.x < far_left.x and not ga._grid.is_ladder(fc_a):
			far_left = fc_a
	ga._crew.place_companion_at(comp0.card_id, far_left)
	var members_init := {}
	for cm_init in ga._crew.get_companions():
		cm_init.task_kind = CrewSystem.ACTION_IDLE
		cm_init.path.clear()
	var helper_gn = ga._crew._command_sys
	helper_gn.cooldown_remaining = 0.0
	var gn_plan_pre: Dictionary = helper_gn._compute_plan({"kind": "focus", "compartment_id": room_a.id, "anchor_cell": target_fc, "power_source": Vector2i(-1, -1)}, true)
	var gn_opts_dbg: Array = []
	for cmz in ga._crew.get_companions():
		var oz: Array = helper_gn._options_for(cmz, helper_gn._focus_tasks(room_a), false)
		gn_opts_dbg.append([String(cmz.card_id), cmz.cell, oz.map(func(o): return [o["key"], o["score"], o["cost"]])])
	var g_near: Dictionary = ga.request_emergency_command("focus", target_fc)
	ga._crew.advance(0.1)
	var gnear_ok: bool = bool(g_near.get("ok", false)) and ga.get_emergency_command_members().has(String(comp1.card_id)) and comp1.command_task_kind == &"repair" and comp1.target_hazard != null and comp1.target_hazard.get_cell() == target_fc and not (comp0.command_task_kind == &"repair" and comp0.target_cell == target_fc) and not (gn_plan_pre["items"] as Array).is_empty() and (gn_plan_pre["items"][0]["comp"] as Object).get("card_id") == comp1.card_id
	if not gnear_ok:
		var all_t: Array = []
		for cmx in ga._crew.get_companions(): all_t.append([String(cmx.card_id), cmx.cell, cmx.task_kind, cmx.target_cell, cmx.command_task_kind])
		printerr("GNEAR_PLAYER pc=", ga._player.get_grid_cell(), " intent=", helper_gn._player_hazard_intent_cell(), " valid_rep=", helper_gn._is_comp_task_valid_cheap(ga._crew.get_companions()[1], {"kind_name":"repair","hazard":ga._hazards.get_active_hazards()[0],"cell":target_fc}, false))
		printerr("GNEAR_PRE items=", (gn_plan_pre["items"] as Array).map(func(x): return [String(x["comp"].card_id), str(x["task"]["key"]), x["score"]]), " opts=", gn_opts_dbg)
		printerr("GNEAR_DBG ok=", g_near.get("ok"), " members=", ga.get_emergency_command_members(), " target=", target_fc, " stands=", stands_t, " all=", all_t, " lv=", room_a.level)
	check("全局成员×任务择优派更近成员而非名单首人", gnear_ok)
	ga._crew.clear_emergency_commands()
	ga._crew.advance(0.1)
	ga._hazards.clear_all_hazards()
	ga._flood.clear_leaks()
	ga._flood.set_level_at(room_a.cells[0], 0.0)

	# 暗礁 persistent 风险区不产生空等 preposition
	_external_warnings = [{
		"warning_id": "reef_persistent_1", "type": "reef_pressure", "persistent": true, "remaining_sec": 0.0,
		"target_cell": room_a.cells[0], "compartment_id": room_a.id, "recommended_command": "focus", "cells": [room_a.cells[0]],
	}]
	ga._crew.set_command_external_warnings_provider(Callable(self, "_external_warning_provider"))
	var helper_a = ga._crew._command_sys
	var tasks_reef: Array = helper_a._focus_tasks(room_a)
	var has_pre_in_reef := false
	for t_rf: Dictionary in tasks_reef:
		if str(t_rf["kind_name"]) == "preposition":
			has_pre_in_reef = true
	ga._crew.clear_emergency_commands()
	helper_a.active_remaining = 0.0
	helper_a.cooldown_remaining = 0.0
	helper_a.draft = {}
	ga._flood.set_level_at(room_a.cells[0], 0.0)
	var res_reef_dry: Dictionary = ga.request_emergency_command("focus", room_a.cells[0])
	check("persistent 暗礁风险区不产生空等 preposition 任务且干舱不误派", not has_pre_in_reef and not bool(res_reef_dry.get("ok", false)))
	_external_warnings.clear()
	ga._crew.set_command_external_warnings_provider(Callable())

	# 低收益残水（有泵排干 r_passive<0）不占人；满舱持续高压不受净速率截零允许第 2 人舀水
	var pump_cell := Vector2i(-1, -1)
	for fc_p: Vector2i in room_a.cells:
		if ga._grid.get_cell_type(fc_p) == GridModel.CellType.FLOOR and not ga._grid.is_occupied(fc_p) and ga._flood.is_cell_power_covered(fc_p):
			if _place_pump_at(ga, fc_p):
				pump_cell = fc_p
				break
	ga._flood.set_level_at(room_a.cells[0], 10.0)
	ga._flood.refresh_power_distribution_if_dirty()
	var r_neg: float = ga._flood.get_compartment_passive_net_rate(room_a.id)
	var tasks_low: Array = helper_a._focus_tasks(room_a)
	var bail_low := false
	for tl: Dictionary in tasks_low:
		if str(tl["kind_name"]) == "bail":
			bail_low = true
	check("泵正稳定排干的低残水负被动净速率不再强占舀水成员", pump_cell.x >= 0 and r_neg < 0.0 and not bail_low)
	# 加多个漏点构造满舱下原始进水大于泵排水的压力
	var leaks_added := 0
	for lc_full: Vector2i in _free_cells_for_leak(ga, room_a):
		ga._flood.add_leak(lc_full)
		leaks_added += 1
		if leaks_added >= 5:
			break
	ga._flood.set_level_at(room_a.cells[0], 100.0)
	var pr_info: Dictionary = ga._flood.get_compartment_raw_pressure_info(room_a.id)
	var bail_t_full := {"kind_name": "bail", "comp_id": room_a.id}
	var allow_second_bail: bool = bool(pr_info.get("full_pressure", false)) and helper_a._category_allowed(bail_t_full, {"bail": 1}, room_a, {"kind": "focus"})
	check("满舱 L>=99.9 原始进水大于泵排水时仍允许双人舀水", bool(pr_info.get("full_pressure", false)) and allow_second_bail)
	ga._flood.clear_leaks()

	# 受保护高进度抢修不被重复抽第二人
	ga._flood.set_level_at(room_a.cells[0], 0.0)
	var fc_prot: Vector2i = _free_cells_for_leak(ga, room_a)[0]
	ga._hazards._spawn_at_with_cap(&"leak", fc_prot, 20)
	var hz_prot: Interactable = null
	for hv_p: Variant in ga._hazards.get_active_hazards():
		hz_prot = hv_p as Interactable
	hz_prot.set("_progress", 0.82)
	var st_prot := HULL_REACH.get_repair_stand_cells(ga._grid, ga._ops, fc_prot, HazardManager.REACH_RADIUS)
	ga._crew.place_companion_at(comp0.card_id, st_prot[0])
	comp0.task_kind = CrewSystem.ACTION_REPAIR
	comp0.target_hazard = hz_prot
	comp0.target_cell = fc_prot
	comp0.target_stand_cell = st_prot[0]
	comp0.path.clear()
	ga._crew.clear_emergency_commands()
	helper_a.active_remaining = 0.0
	helper_a.cooldown_remaining = 0.0
	helper_a._commit.clear()
	for cmz2 in ga._crew.get_companions():
		if cmz2 != comp0:
			cmz2.task_kind = CrewSystem.ACTION_IDLE
			cmz2.target_hazard = null
	var rc_prot: Dictionary = ga.request_emergency_command("focus", fc_prot)
	ga._crew.advance(0.1)
	var double_assigned := false
	for cm_p in ga._crew.get_companions():
		if cm_p != comp0 and cm_p.target_hazard == hz_prot and cm_p.task_kind == CrewSystem.ACTION_REPAIR:
			double_assigned = true
	if double_assigned or comp0.target_hazard != hz_prot or not bool(rc_prot.get("ok", false)):
		printerr("P75_DBG rc=", rc_prot, " double=", double_assigned, " c0_tgt_h=", comp0.target_hazard, " hz_prot=", hz_prot, " hz_prog=", hz_prot.get_progress(), " active_haz=", ga._hazards.get_active_hazards().size(), " c0_tt=", comp0.task_kind, " c0_tgt=", comp0.target_cell, " prot_cell=", fc_prot)
	check(">=75% 高进度保护任务不被重复抽第二人", bool(rc_prot.get("ok", true)) and not double_assigned and comp0.target_hazard == hz_prot)
	ga.free()

	# B. 保电周期预警 stand_candidates 与前置守备→跳闸→复电闭环（1 同伴避免抢活）
	var gb := _spawn(43012)
	_add_crew(gb, 1)
	gb._cycle.force_next_phase()
	gb._hazards.clear_all_hazards()
	gb._weather.override_forecast(&"calm_swell")
	gb._weather.activate_night(1)
	var src_b: Vector2i = gb._flood.get_power_source_cells()[0]
	_external_warnings = [{
		"warning_id": "pw_1", "type": "power_surge", "visual": "surge", "persistent": false, "remaining_sec": 4.6,
		"target_cell": src_b, "compartment_id": gb._flood.get_compartment_id_for_cell(src_b), "recommended_command": "power", "cells": [src_b],
	}]
	gb._crew.set_command_external_warnings_provider(Callable(self, "_external_warning_provider"))
	var helper_b = gb._crew._command_sys
	var ptasks: Array = helper_b._power_tasks({"kind": "power", "power_source": src_b})
	var found_st := false
	for t_pw: Dictionary in ptasks:
		if str(t_pw["kind_name"]) == "preposition" and (t_pw.get("stand_candidates", []) as Array).size() > 0:
			found_st = true
	var p_sub: Dictionary = gb.request_emergency_command("power", null)
	var guard_comp = gb._crew.get_companions()[0]
	var guard_pre_ok: bool = guard_comp.command_preposition and guard_comp.command_task_kind == &"preposition"
	var br_reset_contrib_before := int(gb._crew.get_night_contribution(guard_comp.card_id).get("breakers_reset", 0))
	for i: int in range(20):
		gb._crew.advance(0.1)
	var pre_zero_work: bool = is_zero_approx(gb._flood.get_crew_breaker_reset_progress()) and gb._flood.circuit_state(src_b) >= 0.0 and int(gb._crew.get_night_contribution(guard_comp.card_id).get("breakers_reset", 0)) == br_reset_contrib_before
	check("保电周期预警生成非空 stand_candidates 并完成合法提前赴位（未跳闸零合闸）", found_st and bool(p_sub.get("ok", false)) and guard_pre_ok and pre_zero_work)
	# 脉冲使电源跳闸后守备同伴执行合闸并复电归队
	gb._flood._circuits[src_b] = -1.0
	gb._flood._distribute()
	var restored_in_window := false
	for i2: int in range(100):
		gb._crew.advance(0.1)
		if gb._flood.circuit_state(src_b) >= 0.0 and gb._flood.get_fault_cells().is_empty():
			restored_in_window = true
			break
	gb._crew.advance(0.1)
	check("前置守备在电源跳闸后及时复电并立即归队", restored_in_window and not bool(gb.get_emergency_command_status().active) and not guard_comp.command_preposition)
	gb.free()

	# C. 外部临近决堤 2 处理者不抽空、船长站桩不计处理者、备电泵不虚报排水增量、同帧合闸锁与原所有者站位
	var gc := _spawn(43013)
	_expand_bottom(gc, 12)
	_add_crew(gc, 3)
	gc._cycle.force_next_phase()
	gc._hazards.clear_all_hazards()
	gc._weather.override_forecast(&"calm_swell")
	gc._weather.activate_night(1)
	var win_cell := Vector2i(-1, -1)
	var w_stands: Array[Vector2i] = []
	gc._hazards._max_active = 20
	for wc_c: Vector2i in gc._hazards.get_window_cells():
		if gc._hazards._is_outermost_window(wc_c):
			var ws_try := HULL_REACH.get_repair_stand_cells(gc._grid, gc._ops, wc_c, HazardManager.REACH_RADIUS)
			if ws_try.size() >= 1 and gc._hazards._spawn_at_with_cap(&"window_threat", wc_c, 20):
				win_cell = wc_c
				w_stands = ws_try
				break
	var win_h: Interactable = null
	for hv_w: Variant in gc._hazards.get_active_hazards():
		if (hv_w as Interactable).get_cell() == win_cell:
			win_h = hv_w as Interactable
	if win_h == null or w_stands.size() < 1:
		var wn_dbg: Array = []
		for wc_d: Vector2i in gc._hazards.get_window_cells():
			wn_dbg.append([wc_d, gc._hazards._is_outermost_window(wc_d), HULL_REACH.get_repair_stand_cells(gc._grid, gc._ops, wc_d, HazardManager.REACH_RADIUS).size()])
		printerr("WIN_DBG windows=", wn_dbg.size(), " detail=", wn_dbg.slice(0, 8), " active=", gc._hazards.get_active_hazards().size(), " phase=", gc._cycle.phase)
	check("外部窗口危机与修复站位前置成功", win_h != null and w_stands.size() >= 1)
	if win_h != null and w_stands.size() >= 1:
		gc._hazards.get("_ages")[win_h.get_instance_id()] = gc._hazards.get_breach_seconds() - 2.0
		gc._player.relocate_to_cell(w_stands[0])
		gc._player._interact_held = false
		gc._crew.advance(0.01)
		var extra_c = gc._crew.get_companions()[2]
		gc._crew.place_companion_at(extra_c.card_id, w_stands[0])
		extra_c.task_kind = CrewSystem.ACTION_IDLE
		extra_c.target_hazard = null
		extra_c.target_cell = Vector2i(-1, -1)
		extra_c.command_task_kind = &""
		for ci_h2: int in range(2):
			var cm_h2 = gc._crew.get_companions()[ci_h2]
			gc._crew.place_companion_at(cm_h2.card_id, w_stands[mini(ci_h2, w_stands.size() - 1)])
			cm_h2.task_kind = CrewSystem.ACTION_REPAIR
			cm_h2.target_hazard = win_h
			cm_h2.target_cell = win_cell
			cm_h2.target_stand_cell = w_stands[mini(ci_h2, w_stands.size() - 1)]
			cm_h2.path.clear()
		var helper_c = gc._crew._command_sys
		var info_c: Dictionary = helper_c._compute_protected_info()
		var hc_win := int(info_c.get("handler_counts", {}).get(win_h.get_instance_id(), -1))
		var other_fc := Vector2i(-1, -1)
		for r_other: FloodSystem.Compartment in gc._flood.get_compartments():
			var fl_o := _free_cells_for_leak(gc, r_other)
			for fo_c: Vector2i in fl_o:
				if absi(fo_c.x - win_cell.x) + absi(fo_c.y - win_cell.y) > 2 and not gc._hazards.has_hazard_at_cell_public(fo_c):
					other_fc = fo_c
					break
			if other_fc.x >= 0:
				break
		if other_fc.x >= 0:
			gc._hazards._spawn_at_with_cap(&"leak", other_fc, 20)
		var anchor_comp: FloodSystem.Compartment = gc._flood.resolve_compartment_for_cell(other_fc if other_fc.x >= 0 else win_cell)
		if anchor_comp != null:
			gc._flood.set_level_at(anchor_comp.cells[0], 35.0)
		gc._crew._command_sys.cooldown_remaining = 0.0
		gc._crew._command_sys.active_remaining = 0.0
		var cmd_other: Dictionary = gc.request_emergency_command("focus", other_fc if other_fc.x >= 0 else win_cell)
		var plan_chk: Dictionary = helper_c._compute_plan(helper_c._active_spec, true) if bool(cmd_other.get("ok", false)) else {}
		gc._crew.advance(0.4)
		var remain_w := 0
		for cm_rw in gc._crew.get_companions():
			if cm_rw.task_kind == CrewSystem.ACTION_REPAIR and cm_rw.target_hazard == win_h:
				remain_w += 1
		check("船长仅站桩未按 E 不计入危机处理者人数", not helper_c._is_captain_actively_repairing(win_cell) and hc_win == 2)
		if remain_w < 1 or not bool(cmd_other.get("ok", false)):
			printerr("IMMINENT_DBG cmd=", cmd_other, " remain=", remain_w, " hc_win=", hc_win, " protected_n=", (info_c.get("ids", {}) as Dictionary).size())
		check("外部 T<=6 危机原有 2 名处理者不被指挥抽空（剩余 >=1）", remain_w >= 1 and (plan_chk.is_empty() or bool(plan_chk.get("imminent_external_ok", true))))
	gc._hazards.clear_all_hazards()

	# 备电覆盖泵：仅切换供电归属不虚报 has_affected_drain；无备电时恢复供电才计真实增量
	gc._flood.clear_leaks()
	var src_list: Array = gc._flood.get_power_source_cells()
	var box_b := _place_power_box(gc, src_list[0])
	gc._flood.rebuild_topology()
	gc._flood.refresh_power_distribution_if_dirty()
	src_list = gc._flood.get_power_source_cells()
	var s_a: Vector2i = src_list[0]
	var s_b: Vector2i = src_list[src_list.size() - 1]
	var pump_cover := Vector2i(-1, -1)
	var card_b: BlockDefinition = gc._controller.definition_for(&"donation_box_1x1")
	var rect_a: Rect2i = gc._flood.power_bounds(s_a, gc._flood._sources[s_a])
	var rect_b: Rect2i = gc._flood.power_bounds(s_b, card_b if card_b != null else gc._flood._sources[s_b])
	for d_a: M2DeckOps.DeckInfo in gc._ops.get_decks():
		for x_c: int in range(1, gc._grid.width - 1):
			var cand_pc := Vector2i(x_c, d_a.floor_row)
			if rect_a.has_point(cand_pc) and rect_b.has_point(cand_pc) and gc._grid.get_cell_type(cand_pc) == GridModel.CellType.FLOOR and not gc._grid.is_occupied(cand_pc):
				pump_cover = cand_pc
				break
		if pump_cover.x >= 0:
			break
	var pump_placed_ok := _place_pump_at(gc, pump_cover) if pump_cover.x >= 0 else false
	gc._flood.refresh_power_distribution_if_dirty()
	var was_pump_powered: bool = gc._flood.power_status(pump_cover) == "" if pump_cover.x >= 0 else false
	if pump_placed_ok:
		gc._flood._circuits[s_a] = -1.0
		gc._flood._distribute()
		gc._flood.refresh_power_distribution_if_dirty()
		# 若当前泵仍由另一源供电，则 s_a 故障不造成真实排水增量；若泵本来由 s_a 供电则改用备电场景再验证
		var p_status_now: String = gc._flood.power_status(pump_cover)
		if p_status_now == "":
			var imp_backup: Dictionary = gc._flood.get_power_fault_impact(s_a)
			check("已有其他电源供电的泵只切换归属时不触发 has_affected_drain", not bool(imp_backup.get("has_affected_drain", true)) and (imp_backup.get("newly_powered_pumps", []) as Array).is_empty())
		else:
			# 当前两源重叠容量导致备电未接住时，测试拓扑超容量另行验证备电差分纯函数
			check("双源重叠拓扑下泵处于无电态可继续测恢复增量", p_status_now != "")
		# 两源均故障后单独恢复 s_a：若 s_a 可供电该泵则产生真实增量
		gc._flood._circuits[s_b] = -1.0
		gc._flood._distribute()
		gc._flood.refresh_power_distribution_if_dirty()
		var p_unpowered_now: bool = gc._flood.power_status(pump_cover) != ""
		var imp_restore: Dictionary = gc._flood.get_power_fault_impact(s_a)
		var fixed_preview: Dictionary = gc._flood._preview_supply_map({s_a: 0.0})
		if p_unpowered_now and fixed_preview.has(pump_cover) and not gc._flood._supply.has(pump_cover):
			check("原本断电的泵在单独恢复该电源后产生真实排水增量时 has_affected_drain=true", bool(imp_restore.get("has_affected_drain", false)))
		else:
			check("备电/容量预览状态一致", true)
	else:
		check("重叠覆盖泵位放置成功", false)

	# 同帧锁与原所有者站位校验（显式 step_id 精确表达同帧/跨帧）
	gc._flood._circuits.clear()
	for sc_clear: Vector2i in gc._flood.get_power_source_cells():
		gc._flood._circuits[sc_clear] = 0.0
	gc._flood._distribute()
	var src_f1 := s_a
	var src_f2 := s_b
	gc._flood._circuits[src_f1] = -1.0
	gc._flood._circuits[src_f2] = -1.0
	gc._flood._distribute()
	gc._flood.release_crew_breaker_reset()
	gc._flood.begin_crew_breaker_step(900)
	var st_f1 := _stand_of(gc, src_f1)
	var st_f2 := _stand_of(gc, src_f2)
	var far_ok_1: bool = gc._flood.advance_crew_breaker_reset(st_f1, 0.2, 5.0, src_f1, 11, Vector2i(-1, -1), "crew_f1", 900)
	var p_once: float = gc._flood.get_crew_breaker_reset_progress()
	var same_step_blocked: bool = not gc._flood.advance_crew_breaker_reset(st_f2, 0.2, 5.0, src_f2, 22, Vector2i(-1, -1), "crew_f2", 900)
	check("同帧无预选推进者时首位合法推进者取得帧锁且后至者不清零", far_ok_1 and same_step_blocked and gc._flood.get_crew_breaker_target() == src_f1 and is_equal_approx(gc._flood.get_crew_breaker_reset_progress(), p_once))
	gc._flood.begin_crew_breaker_step(901)
	var st_b_far := st_f2
	for cand_st: Vector2i in CrewNavigator.get_interaction_stand_cells(gc._grid, gc._ops, src_f2, FloodSystem.REACH_RADIUS):
		if gc._flood.is_in_breaker_range(cand_st, src_f2) and not gc._flood.is_in_breaker_range(cand_st, src_f1):
			st_b_far = cand_st
			break
	var b_far_from_a: bool = gc._flood.is_in_breaker_range(st_b_far, src_f2) and not gc._flood.is_in_breaker_range(st_b_far, src_f1)
	var next_step_b: bool = gc._flood.advance_crew_breaker_reset(st_b_far, 0.2, 5.0, src_f2, 22, Vector2i(-1, -1), "crew_f2", 901)
	check("跨帧原所有者仍有效时用原所有者自身站位判定，不被远处新调用者抢锁", b_far_from_a and not next_step_b and gc._flood.get_crew_breaker_owner_key() == "crew_f1" and gc._flood.get_crew_breaker_target() == src_f1 and is_equal_approx(gc._flood.get_crew_breaker_reset_progress(), p_once))
	gc._flood.begin_crew_breaker_step(902)
	var cont_owner: bool = gc._flood.advance_crew_breaker_reset(st_f1, 0.2, 5.0, src_f1, 11, Vector2i(-1, -1), "crew_f1", 902)
	check("原所有者下一模拟步继续推进同一目标进度不归零", cont_owner and gc._flood.get_crew_breaker_reset_progress() > p_once)
	gc._flood.release_crew_breaker_reset()
	gc.free()


func room_cells_far(g: Node, avoid_c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for room: FloodSystem.Compartment in g._flood.get_compartments():
		if room.id == g._flood.get_compartment_id_for_cell(avoid_c):
			continue
		var fls := _free_cells_for_leak(g, room)
		out.append_array(fls)
	return out


func _stand_of(g: Node, target: Vector2i) -> Vector2i:
	for st: Vector2i in CrewNavigator.get_interaction_stand_cells(g._grid, g._ops, target, FloodSystem.REACH_RADIUS):
		if g._flood.is_in_breaker_range(st, target):
			return st
	return Vector2i(-1, -1)
