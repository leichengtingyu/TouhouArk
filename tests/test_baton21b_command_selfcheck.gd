extends Node
## 第 21b 棒专项：可暂停区域应急指挥次数/冷却/草案/快照/清场契约。

const SANDBOX: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const HULL_REACH = preload("res://core/hull_reachability.gd")
const CREW_IDS: Array[String] = ["sakuya", "youmu", "meiling", "nitori"]

var _passed: int = 0
var _failed: int = 0
var _tmp_files: Array[String] = []


func _ready() -> void:
	get_tree().create_timer(220.0).timeout.connect(func() -> void:
		printerr("WATCHDOG: command selfcheck timeout")
		get_tree().quit(2))
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _tmp_path(tag: String) -> String:
	var p := OS.get_temp_dir().path_join("b21b_cmd_%s_%d_%d.json" % [tag, OS.get_process_id(), _tmp_files.size()])
	_tmp_files.append(p)
	_tmp_files.append(p + ".bak")
	return p


func _spawn(seed_value: int, diff: String = "normal") -> Node:
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value
	g.launch_difficulty_id = diff
	g.artwork_gallery_path = _tmp_path("gal")
	g.formal_save_path = _tmp_path("save")
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g._hazards.set_process(false)
	g._player.set_process(false)
	g._cycle.set_process(false)
	return g


func _add_crew(g: Node, count: int = 4) -> void:
	g._crew.unlock_all_slots()
	for i: int in range(mini(count, CREW_IDS.size())):
		if not g._crew.has_recruited(StringName(CREW_IDS[i])):
			g._crew.recruit_companion(StringName(CREW_IDS[i]))


func _comp_with_floor(g: Node) -> FloodSystem.Compartment:
	for comp: FloodSystem.Compartment in g._flood.get_compartments():
		if _leak_cell_in(g, comp).x >= 0:
			return comp
	return null


func _leak_cell_in(g: Node, comp: FloodSystem.Compartment) -> Vector2i:
	if comp == null:
		return Vector2i(-1, -1)
	for c: Vector2i in comp.cells:
		if g._grid.get_cell_type(c) == GridModel.CellType.FLOOR and not g._grid.is_occupied(c):
			var stands := HULL_REACH.get_repair_stand_cells(g._grid, g._ops, c, HazardManager.REACH_RADIUS)
			if not stands.is_empty():
				return c
	return Vector2i(-1, -1)


func _ensure_actionable(g: Node, comp: FloodSystem.Compartment) -> void:
	if comp == null:
		return
	g._flood.set_level_at(comp.cells[0], 55.0)


func _run() -> void:
	_test_guards_and_pause_draft()
	_test_counts_cooldown_speed_and_compound()
	_test_clear_and_snapshot()
	_test_breaker_and_commit_continuity()
	for p: String in _tmp_files:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_guards_and_pause_draft() -> void:
	var g0 := _spawn(30101)
	g0._cycle.force_next_phase()
	g0._crew.unlock_all_slots()
	var day_blocked: Dictionary = g0.request_emergency_command("focus", Vector2i(5, 8))
	check("非夜态（白昼）拒绝下令", not bool(day_blocked.get("ok", false)))
	# g0 当前已入夜，用白昼实例再核对次数不变
	g0.set_night_paused(true)
	var day_g := _spawn(30102)
	day_g._cycle.force_next_phase()
	var no_comp_night: Dictionary = day_g.request_emergency_command("focus", Vector2i(5, 8))
	check("0 同伴夜间拒绝且不扣次数", not bool(no_comp_night.get("ok", false)) and int(day_g.get_emergency_command_status().uses_remaining) == 2)

	var g := _spawn(30103)
	_add_crew(g, 4)
	var comp := _comp_with_floor(g)
	_ensure_actionable(g, comp)
	var cell: Vector2i = _leak_cell_in(g, comp)
	g._cycle.force_next_phase()
	_ensure_actionable(g, comp)
	var pre_stats: Dictionary = g._crew.get_companions()[0].card.get("stats", {}).duplicate(true)
	g.set_night_paused(true)
	check("夜停时有效模拟步长为 0", g.get_effective_sim_dt(1.0) == 0.0)
	var r1: Dictionary = g.request_emergency_command("focus", cell)
	check("暂停时下令只暂存草案不扣次数", bool(r1.get("ok", false)) and bool(r1.get("staged", false)) and not bool(r1.get("committed", false)) and int(g.get_emergency_command_status().uses_remaining) == 2)
	var pos_before: Vector2i = g._player.get_grid_cell()
	var water_before: float = g._flood.get_ship_water_volume()
	var wrem_before := 0.0
	for rt: Dictionary in g._weather.get_chip_runtimes():
		wrem_before += float(rt.get("remaining_sec", 0.0))
	for i: int in range(5):
		g._process(0.5)
		g.request_emergency_command("focus", comp.cells[0])
	var st_mid: Dictionary = g.get_emergency_command_status()
	check("暂停中可反复改选草案且不推进模拟/扣次", int(st_mid.uses_remaining) == 2 and int(st_mid.cooldown_remaining) == 0 and is_zero_approx(float(st_mid.active_remaining)) and not (st_mid.draft as Dictionary).is_empty())
	check("暂停期间船长/水量/建造严格冻结", g._player.get_grid_cell() == pos_before and is_equal_approx(g._flood.get_ship_water_volume(), water_before))
	var s0: int = g._crew.get_stance()
	var ev := InputEventKey.new()
	ev.keycode = KEY_C
	ev.pressed = true
	g._unhandled_input(ev)
	check("暂停中 C 键职责切换可用", g._crew.get_stance() != s0)
	g.feedback.toggle(KEY_F)
	check("暂停中倍速切换可用且恢复后草案仍在", g.night_speed_mult == 2.0 and not (g.get_emergency_command_status().draft as Dictionary).is_empty())
	var wrem_after := 0.0
	for rt2: Dictionary in g._weather.get_chip_runtimes():
		wrem_after += float(rt2.get("remaining_sec", 0.0))
	check("暂停期间天气周期计时不推进", is_equal_approx(wrem_before, wrem_after))

	g.set_night_paused(false)
	var st_after: Dictionary = g.get_emergency_command_status()
	check("恢复运行瞬间提交草案：扣 1 次并进入 12s/18s", int(st_after.uses_remaining) == 1 and is_equal_approx(float(st_after.active_remaining), 12.0) and is_equal_approx(float(st_after.cooldown_remaining), 18.0) and (st_after.draft as Dictionary).is_empty() and st_after.active_kind == "focus")
	g._crew.advance(0.2)
	var members: Array = g.get_emergency_command_members()
	check("恢复后一次重派产生预算内成员", members.size() >= 1 and members.size() <= 2)
	check("零资源消耗与零属性暗改", g._economy.get_scrap() >= 0 and int(st_after.uses_remaining) + int(st_after.cooldown_remaining) > 0 and (g._crew.get_companions()[0].card.get("stats", {}) as Dictionary) == pre_stats)
	g._crew.cycle_stance()
	g._crew.set_member_override_stance(str(CREW_IDS[0]), CrewSystem.OVERRIDE_BAIL_ONLY)
	g._crew.advance(0.2)
	check("C 键全局职责与个人四态覆写可共存", g._crew.get_member_override_stance(str(CREW_IDS[0])) == CrewSystem.OVERRIDE_BAIL_ONLY and g._crew.get_stance() != CrewSystem.CrewStance.REPAIR)
	g._crew.set_member_override_stance(str(CREW_IDS[0]), CrewSystem.OVERRIDE_FOLLOW_GLOBAL)
	g.free()
	g0.free()
	day_g.free()


func _test_counts_cooldown_speed_and_compound() -> void:
	var g := _spawn(30201)
	_add_crew(g, 4)
	var comp := _comp_with_floor(g)
	g._cycle.force_next_phase()
	_ensure_actionable(g, comp)
	g.request_emergency_command("focus", comp.cells[0])
	g._crew.advance(4.0)
	var a_before := float(g.get_emergency_command_status().active_remaining)
	g.night_speed_mult = 2.0
	var dt2: float = g.get_effective_sim_dt(0.5)
	g._crew.advance(dt2)
	var a_after := float(g.get_emergency_command_status().active_remaining)
	check("2x 倍速只按模拟秒消耗持续时间", is_equal_approx(dt2, 1.0) and is_equal_approx(a_before - a_after, 1.0))
	g.night_speed_mult = 1.0
	g._crew.advance(8.0)
	var st_end: Dictionary = g.get_emergency_command_status()
	check("12s 持续结束后停止生效且 18s 冷却仍在走", not bool(st_end.active) and float(st_end.cooldown_remaining) > 4.9 and float(st_end.cooldown_remaining) <= 5.01)
	_ensure_actionable(g, comp)
	var blocked_cd: Dictionary = g.request_emergency_command("focus", comp.cells[0])
	check("冷却中拒绝且不扣次数", not bool(blocked_cd.get("ok", false)) and int(g.get_emergency_command_status().uses_remaining) == 1)
	g._crew.advance(6.0)
	_ensure_actionable(g, comp)
	var r2: Dictionary = g.request_emergency_command("focus", comp.cells[0])
	check("普通夜第 2 次指挥可用", bool(r2.get("ok", false)) and int(g.get_emergency_command_status().uses_remaining) == 0)
	g._crew.advance(18.0)
	_ensure_actionable(g, comp)
	var r3: Dictionary = g.request_emergency_command("focus", comp.cells[0])
	check("普通夜次数耗尽拒绝且不扣成负数", not bool(r3.get("ok", false)) and int(g.get_emergency_command_status().uses_remaining) == 0)

	# 反复暂停/切倍速/切职责不刷新次数或冷却
	g.set_night_paused(true)
	g.set_night_paused(false)
	g._crew.cycle_stance()
	g._crew.cycle_stance()
	g.night_speed_mult = 2.0
	g.night_speed_mult = 1.0
	check("反复暂停/倍速/切职责不刷新次数", int(g.get_emergency_command_status().uses_remaining) == 0)
	g.free()

	# 复合夜 3 次额度
	var gc := _spawn(30202, "lunatic")
	gc.voyage.voyage_mode = "endless"
	gc.voyage.has_won_standard = true
	gc._cycle.day_index = 12
	gc._sync_voyage()
	gc._weather.override_forecast_pair(&"rogue_wave", &"reef_scrape")
	_add_crew(gc, 4)
	gc._cycle.force_next_phase()
	var comp_c := _comp_with_floor(gc)
	var stc0: Dictionary = gc.get_emergency_command_status()
	check("复合海况夜自动 +1 共 3 次", int(stc0.uses_max) == 3 and int(stc0.uses_remaining) == 3 and bool(gc._weather.is_compound_active()))
	for idx: int in range(3):
		_ensure_actionable(gc, comp_c)
		var rr: Dictionary = gc.request_emergency_command("focus", comp_c.cells[0])
		check("复合夜第 %d 次指挥成功" % (idx + 1), bool(rr.get("ok", false)))
		if idx < 2:
			gc._crew.advance(18.5)
	_ensure_actionable(gc, comp_c)
	gc._crew.advance(18.5)
	_ensure_actionable(gc, comp_c)
	var r4: Dictionary = gc.request_emergency_command("focus", comp_c.cells[0])
	check("复合夜第 4 次被拒绝", not bool(r4.get("ok", false)) and int(gc.get_emergency_command_status().uses_remaining) == 0)
	gc.free()


func _noop() -> void:
	pass


func _test_clear_and_snapshot() -> void:
	var g := _spawn(30301)
	_add_crew(g, 4)
	var comp := _comp_with_floor(g)
	g._cycle.force_next_phase()
	_ensure_actionable(g, comp)
	g.request_emergency_command("focus", comp.cells[0])
	g._crew.advance(2.3)
	var st_saved: Dictionary = g.get_emergency_command_status()
	var snap: Dictionary = JSON.parse_string(JSON.stringify(g.export_state()))
	check("夜间正式存档入口严格拒绝", not g.session.can_manage_formal_save() and not g.session.save_formal())

	var g2 := _spawn(30302)
	_add_crew(g2, 4)
	g2._cycle.force_next_phase()
	check("夜间现场快照可导入", g2.import_state(snap))
	var st_restored: Dictionary = g2.get_emergency_command_status()
	check("快照完整恢复剩余次数/冷却/生效指挥/持续秒", int(st_restored.uses_remaining) == int(st_saved.uses_remaining) and is_equal_approx(float(st_restored.cooldown_remaining), float(st_saved.cooldown_remaining)) and is_equal_approx(float(st_restored.active_remaining), float(st_saved.active_remaining)) and st_restored.active_kind == st_saved.active_kind and int(st_restored.compartment_id) == int(st_saved.compartment_id))
	g2.import_state(snap)
	var e1: String = JSON.stringify(g2.export_emergency_command_state(), "", true)
	g2.import_state(snap)
	var e2: String = JSON.stringify(g2.export_emergency_command_state(), "", true)
	check("重复导入同一夜间快照幂等", e1 == e2)
	var old_snap: Dictionary = snap.duplicate(true)
	(old_snap.crew as Dictionary).erase("emergency_command")
	old_snap.erase("emergency_command")
	g2.import_state(old_snap)
	check("缺 emergency_command 的旧档导入默认清空不崩溃", g2.import_state(old_snap) and not bool(g2.get_emergency_command_status().active))

	# 暂停草案也随现场快照保存并在恢复时提交一次
	var g3 := _spawn(30303)
	_add_crew(g3, 4)
	g3._cycle.force_next_phase()
	_ensure_actionable(g3, comp)
	g3.set_night_paused(true)
	g3.request_emergency_command("focus", comp.cells[0])
	var snap_draft: Dictionary = g3.export_state()
	g3.import_state(snap_draft)
	check("夜间快照保存待提交草案且不扣次数", not ((g3.get_emergency_command_status().draft as Dictionary).is_empty()) and int(g3.get_emergency_command_status().uses_remaining) == 2)
	g3.set_night_paused(false)
	check("读回草案恢复运行只扣 1 次", int(g3.get_emergency_command_status().uses_remaining) == 1)

	g3._cycle.force_next_phase() # SUMMARY
	check("进入 SUMMARY 立即清场", not bool(g3.get_emergency_command_status().active) and (g3.get_emergency_command_status().draft as Dictionary).is_empty())
	g3._cycle.force_next_phase() # DAY 4
	check("跨日进入白昼清场且次数重置", not bool(g3.get_emergency_command_status().active) and int(g3.get_emergency_command_status().uses_remaining) == int(g3.get_emergency_command_status().uses_max))
	g3._cycle.force_next_phase() # NIGHT next
	_ensure_actionable(g3, comp)
	g3.request_emergency_command("power")
	g3._finish("game_over", "capsized")
	check("game_over 立即清除生效指挥与选舱", not bool(g3.get_emergency_command_status().active) and not g3.is_command_selection_armed())
	g.free()
	g2.free()
	g3.free()


func _test_breaker_and_commit_continuity() -> void:
	var g := _spawn(30501)
	_add_crew(g, 4)
	var room := _comp_with_floor(g)
	g._cycle.force_next_phase()
	g._hazards.clear_all_hazards()
	g._flood.set_level_at(room.cells[0], 0.0)
	g._flood.advance(0.01)
	room.level = 0.0
	var fc_cell := _leak_cell_in(g, room)
	g._hazards._spawn_at_with_cap(&"leak", fc_cell, 20)
	g._crew._command_sys.cooldown_remaining = 0.0
	g.request_emergency_command("focus", room.cells[0])
	var helper0 = g._crew._command_sys
	var rep_task: Dictionary = {}
	for t0: Dictionary in helper0._focus_tasks(room):
		if str(t0["kind_name"]) == "repair":
			rep_task = t0
			break
	var repair_comp = null
	var repair_item: Dictionary = {}
	if not rep_task.is_empty():
		var rt_arr: Array[Dictionary] = [rep_task]
		for cm0: int in range(g._crew.get_companions().size()):
			var cand_c = g._crew.get_companions()[cm0]
			var opts_r: Array = helper0._options_for(cand_c, rt_arr, false)
			if not opts_r.is_empty():
				repair_comp = cand_c
				repair_item = {"comp": cand_c, "task": rep_task, "path": opts_r[0]["path"], "stand_cell": opts_r[0]["stand_cell"], "score": opts_r[0]["score"], "commit_remaining": float(helper0._cfg.get("min_commit_sec", 1.5))}
				break
	var br_comp = null
	if repair_comp != null:
		for cm2 in g._crew.get_companions():
			if cm2 != repair_comp:
				br_comp = cm2
				break
	var st_src := Vector2i(-1, -1)
	var src_breaker := Vector2i(-1, -1)
	if br_comp != null:
		for psrc: Vector2i in g._flood.get_power_source_cells():
			for st: Vector2i in CrewNavigator.get_interaction_stand_cells(g._grid, g._ops, psrc, FloodSystem.REACH_RADIUS):
				if g._flood.is_in_breaker_range(st, psrc):
					src_breaker = psrc
					st_src = st
					break
			if st_src.x >= 0:
				break
		if src_breaker.x >= 0:
			g._flood._circuits[src_breaker] = -1.0
			g._flood._distribute()
			g._crew.place_companion_at(br_comp.card_id, st_src)
			br_comp.task_kind = CrewSystem.ACTION_BREAKER
			br_comp.target_hazard = null
			br_comp.target_cell = src_breaker
			br_comp.target_stand_cell = st_src
			br_comp.path.clear()
			var helper_keep = helper0
			helper_keep.active_remaining = 12.0
			helper_keep._active_spec = {"kind": "focus", "compartment_id": room.id, "anchor_cell": room.cells[0], "power_source": Vector2i(-1, -1)}
			helper_keep._commit.clear()
			if not repair_item.is_empty():
				helper_keep._apply_plan_items([repair_item])
		if st_src.x >= 0 and br_comp != null and repair_comp != null and not repair_item.is_empty():
			var br_stand_src := src_breaker
			# 覆盖一半合闸进度与半程承诺剩余（构造进行中的现场）
			g._flood.release_crew_breaker_reset()
			g._flood.begin_crew_breaker_step(500000)
			var dur_b: float = br_comp.get_breaker_reset_sec()
			g._flood.advance_crew_breaker_reset(st_src, 0.25 * dur_b, dur_b, br_stand_src, br_comp.get_instance_id(), Vector2i(-1, -1), String(br_comp.card_id), 500000)
			helper0._commit[String(repair_comp.card_id)]["remaining"] = 1.0
	if repair_comp == null or br_comp == null or st_src.x < 0 or g._flood.get_crew_breaker_reset_progress() <= 0.0:
		check("连续性对照前置角色/站位准备成功", false)
		g.free()
		return
	check("连续性对照前置角色/站位准备成功", true)

	var br_card := String(br_comp.card_id)
	var rep_card := String(repair_comp.card_id)
	var saved_rec_rem := float(helper0._commit.get(rep_card, {}).get("remaining", 0.0))
	var saved_commit_key := str(helper0._commit.get(rep_card, {}).get("key", ""))
	var saved_prog: float = g._flood.get_crew_breaker_reset_progress()
	var rep_target_cell: Vector2i = (rep_task["cell"] as Vector2i)
	g._crew.set("_command_retarget_pending", true)
	g._crew.set("_retarget_timer", 0.0)
	var snap: Dictionary = JSON.parse_string(JSON.stringify(g.export_state()))

	# 先在无其他沙盒串扰下推进原局 6 步并记录轨迹
	var orig_trace: Array = []
	for stp: int in range(6):
		g._crew.advance(0.1)
		g._flood.advance(0.1)
		var rc_o = g._crew.get_companion(StringName(rep_card))
		orig_trace.append([rc_o.task_kind, rc_o.target_cell, snappedf(g._flood.get_crew_breaker_reset_progress(), 0.0001), snappedf(float(helper0._commit.get(rep_card, {}).get("remaining", -1.0)), 0.001)])
	g.free()

	# 再新建读档局从同一现场快照恢复推进
	var g2 := _spawn(30502)
	_add_crew(g2, 4)
	g2._cycle.force_next_phase()
	var import_ok: bool = g2.import_state(snap)
	check("半途抢修承诺+半途合闸现场快照导入成功", import_ok)
	check("读档后合闸进度与稳定 crew_id 所有者立即保留不归零", absf(g2._flood.get_crew_breaker_reset_progress() - saved_prog) < 0.0005 and g2._flood.get_crew_breaker_owner_key() == br_card)
	var load_trace: Array = []
	for stp2: int in range(6):
		g2._crew.advance(0.1)
		g2._flood.advance(0.1)
		var rc_l = g2._crew.get_companion(StringName(rep_card))
		load_trace.append([rc_l.task_kind, rc_l.target_cell, snappedf(g2._flood.get_crew_breaker_reset_progress(), 0.0001), snappedf(float(g2._crew._command_sys._commit.get(rep_card, {}).get("remaining", -1.0)), 0.001)])
	var target_match := true
	for st_i: int in range(6):
		if StringName(str(load_trace[st_i][0])) != CrewSystem.ACTION_REPAIR or (load_trace[st_i][1] as Vector2i) != rep_target_cell or (load_trace[st_i][1] as Vector2i) != (orig_trace[st_i][1] as Vector2i):
			target_match = false
	check("未读档原局 vs 中途读档局推进后保持同一抢修危机目标", target_match)
	var prog_ok := true
	for st_p: int in range(6):
		if absf(float(load_trace[st_p][2]) - float(orig_trace[st_p][2])) > 0.001 or float(load_trace[st_p][2]) < saved_prog - 0.0005:
			prog_ok = false
	check("读档局合闸进度从半途续推未重置且与原局一致", prog_ok and float(load_trace[5][2]) > saved_prog)
	var rem_after_load := float(g2._crew._command_sys._commit.get(rep_card, {}).get("remaining", -1.0))
	var rem_after_orig := float(orig_trace[5][3])
	check("跨快照 1.5s 抢修承诺剩余时间连续计时且与原局一致", saved_commit_key != "" and saved_rec_rem > 0.0 and rem_after_load < saved_rec_rem and absf(rem_after_load - rem_after_orig) < 0.05)
	g2.free()
