extends Node
## 第 6B 棒专项无头自检：
## 耐久统一扣血（减伤池 / 每日首次保护 / 欧皇闪避 / 黎明单次事务）
## + 废料经济倍率、统一报价与全路径 paid_scrap 防刷
## + FULL_SAVE 与 BUILD_UNDO 分轨。
##
## 用法：godot --headless --path <项目目录> res://tests/test_baton6b_hull_econ_save_selfcheck.tscn

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const SaveManagerScript = preload("res://core/save_manager.gd")

var _passed: int = 0
var _failed: int = 0
var _tmp_paths: Array[String] = []
var _toasts: Array[String] = []


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return
	EventBus.event_toast.connect(_on_toast)

	_test_mitigation_bank()
	_test_first_shield_and_evade()
	_test_dawn_single_transaction()
	_test_scrap_economy_and_quotes()
	_test_baton9d_economy_limits_and_entries()
	_test_paid_scrap_full_paths()
	_test_full_save_vs_build_undo()

	_cleanup()
	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_baton9d_economy_limits_and_entries() -> void:
	var stack := ModifierStack.new()
	var econ := _new_economy(stack)
	_set_econ(econ, 0, 0, 5, 25, 10, 0)
	stack.set_modifier(&"price", &"scrap_cost_mult", ModifierStack.Op.OVERRIDE, -100.0)
	_check("9D construction cost floor", econ.quote_build_cost(20) == 10)
	stack.set_modifier(&"gain", &"scrap_gain_mult", ModifierStack.Op.OVERRIDE, -100.0)
	econ.add_scrap(10, ScrapEconomy.REASON_EVENT)
	_check("9D scrap gain floor", econ.get_scrap() == 0)
	stack.set_modifier(&"gain", &"scrap_gain_mult", ModifierStack.Op.OVERRIDE, 100.0)
	stack.set_modifier(&"daily", &"scrap_daily_bonus", ModifierStack.Op.OVERRIDE, -100.0)
	econ._on_night_report(0, true)
	_check("9D scrap gain ceiling and daily bonus floor", econ.get_scrap() == 20)
	stack.set_modifier(&"daily", &"scrap_daily_bonus", ModifierStack.Op.OVERRIDE, 20.0)
	var before_bonus := econ.get_scrap()
	econ._on_night_report(0, true)
	_check("9D daily bonus caps at 12 before the settlement multiplier",
		econ.get_scrap() - before_bonus == (10 + 12) * 2)
	econ.free()

	for upper: bool in [false, true]:
		var hull := _new_hazard(30)
		hull.bind_shared_modifier_stack(stack)
		stack.set_modifier(&"damage", &"hull_damage_taken_mult", ModifierStack.Op.OVERRIDE, 100.0 if upper else -100.0)
		var result := hull.modify_hull(-10, &"generic", {})
		_check("9D hull damage multiplier limit %s" % upper,
			result.actual_damage == (20 if upper else 2)
			and is_equal_approx(hull.get_mitigation_bank(), 0.0 if upper else 0.5))
		hull.free()

	var key := &"probe_key"
	stack.set_modifier(&"test", key, ModifierStack.Op.ADD, 4.0, 1.0, 13)
	stack.set_modifier(&"later", key, ModifierStack.Op.MULT, 0.25)
	var rows := stack.entries_for(key)
	_check("9D ledger returns both entries with exactly the declared fields",
		rows == [
			{"source_id": &"later", "op": ModifierStack.Op.MULT, "value": 0.25, "priority": 0},
			{"source_id": &"test", "op": ModifierStack.Op.ADD, "value": 4.0, "priority": 13},
		])
	if rows.size() == 2:
		rows[1]["value"] = 500.0
	_check("9D ledger result is a detached copy", is_equal_approx(stack.evaluate(0.0, key), 5.0))
	stack.tick(1.0)
	_check("9D ledger omits expired entries and returns an empty array for unknown keys",
		stack.entries_for(key).size() == 1 and stack.entries_for(&"unknown").is_empty())


func _on_toast(message: String, _event_id: StringName) -> void:
	_toasts.append(message)


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % label)


func _cleanup() -> void:
	for path: String in _tmp_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_tmp_paths.clear()


func _new_hazard(hull: int = 10) -> HazardManager:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m1_config.json")
	var grid: GridModel = GridModel.new()
	grid.set_cell_type(Vector2i(0, 0), GridModel.CellType.WINDOW)
	var h: HazardManager = HazardManager.new()
	add_child(h)
	h.setup(cfg, grid, false, [Vector2i(0, 0)], [0])
	h._hull_max = hull
	h._hull = hull
	return h


func _new_economy(stack: ModifierStack = null, cycle: GameCycle = null) -> ScrapEconomy:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var e: ScrapEconomy = ScrapEconomy.new()
	add_child(e)
	e.setup(cfg, true, cycle)
	if stack != null:
		e.bind_shared_modifier_stack(stack)
	return e


func _set_econ(
	e: ScrapEconomy,
	scrap: int,
	jade: int = 0,
	per_repair: int = 5,
	cap: int = 25,
	survive: int = 15,
	earned: int = 0
) -> void:
	e.deserialize({
		"scrap": scrap,
		"spirit_jade": jade,
		"enabled": true,
		"night_repair_scrap_cap": cap,
		"night_repair_scrap": earned,
		"per_repair": per_repair,
		"survive_night": survive,
	})


func _find_seed_below(threshold: float) -> int:
	for s: int in range(1, 500):
		var probe: RandomNumberGenerator = RandomNumberGenerator.new()
		probe.seed = s
		if probe.randf() < threshold:
			return s
	return 1


func _spawn_sandbox() -> Node:
	var sb: Node = SANDBOX.instantiate()
	var base: String = OS.get_temp_dir().path_join("touhouark_6b_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var gallery_path: String = base + "_gallery.json"
	var save_path: String = base + "_save.json"
	_tmp_paths.append(gallery_path)
	_tmp_paths.append(save_path)
	sb.artwork_gallery_path = gallery_path
	sb.formal_save_path = save_path
	sb.launch_seed = 20261218
	sb.set_auto_day_events_enabled(false)
	add_child(sb)
	return sb


# —— 1. 减伤积蓄池固定用例 ——

func _test_mitigation_bank() -> void:
	print("[6B.1 减伤积蓄池固定用例]")

	# ① 常驻减伤 20% 连受 5 次 1 伤 → 1, 1, 1, 1, 0
	var h1: HazardManager = _new_hazard(10)
	var stack1: ModifierStack = ModifierStack.new()
	h1.bind_shared_modifier_stack(stack1)
	stack1.set_modifier(&"t_reduce", &"hull_damage_taken_mult", ModifierStack.Op.MULT, -0.2)
	var seq1: Array[int] = []
	for i: int in range(5):
		seq1.append(int(h1.modify_hull(-1, &"generic", {}).get("actual_damage", -1)))
	_check("① 常驻减伤20%连受5次1伤 → 1,1,1,1,0", seq1 == [1, 1, 1, 1, 0])
	_check("① 减伤池结算后无残留且船体扣4点", absf(h1.get_mitigation_bank()) < 1e-6 and h1.get_hull() == 6)
	h1.free()

	# ② 常驻易伤 20% 连受 5 次 1 伤 → 1, 1, 1, 1, 2
	var h2: HazardManager = _new_hazard(10)
	var stack2: ModifierStack = ModifierStack.new()
	h2.bind_shared_modifier_stack(stack2)
	stack2.set_modifier(&"t_vuln", &"hull_damage_taken_mult", ModifierStack.Op.MULT, 0.2)
	var seq2: Array[int] = []
	for i: int in range(5):
		seq2.append(int(h2.modify_hull(-1, &"generic", {}).get("actual_damage", -1)))
	_check("② 常驻易伤20%连受5次1伤 → 1,1,1,1,2", seq2 == [1, 1, 1, 1, 2])
	_check("② 易伤积蓄池结算后无残留且船体扣6点", absf(h2.get_mitigation_bank()) < 1e-6 and h2.get_hull() == 4)
	h2.free()

	# ③ 10 次 10% 减伤无浮点误差丢失
	var h3: HazardManager = _new_hazard(20)
	var stack3: ModifierStack = ModifierStack.new()
	h3.bind_shared_modifier_stack(stack3)
	stack3.set_modifier(&"t_reduce10", &"hull_damage_taken_mult", ModifierStack.Op.MULT, -0.1)
	var seq3: Array[int] = []
	for i: int in range(10):
		seq3.append(int(h3.modify_hull(-1, &"generic", {}).get("actual_damage", -1)))
	var delayed_hits: int = 0
	for i: int in range(9):
		if seq3[i] == 1:
			delayed_hits += 1
	_check("③ 10次10%减伤：前9次各1伤、第10次结算为0（无浮点丢失）",
		delayed_hits == 9 and seq3[9] == 0 and h3.get_hull() == 11)
	h3.free()


# —— 2. 首次保护与欧皇闪避固定用例 ——

func _test_first_shield_and_evade() -> void:
	print("[6B.2 首次保护与欧皇闪避固定用例]")

	# ① 首次减半受 1 伤 → 实伤 0 且消耗保护；D<=0 不推进减伤池
	var h1: HazardManager = _new_hazard(10)
	var stack1: ModifierStack = ModifierStack.new()
	h1.bind_shared_modifier_stack(stack1)
	stack1.set_modifier(&"first_half", &"hull_daily_first_damage_mult", ModifierStack.Op.OVERRIDE, 0.5, -1.0, 100)
	stack1.set_modifier(&"taken_half", &"hull_damage_taken_mult", ModifierStack.Op.MULT, -0.5)
	var r1: Dictionary = h1.modify_hull(-1, &"generic", {})
	_check("① 首次减半受1伤 → 实伤0、保护已消耗",
		int(r1.get("actual_damage", -1)) == 0 and bool(r1.get("first_shield_used", false)) \
		and h1.is_daily_first_damage_used() and h1.get_hull() == 10)
	_check("① 首次减半至0不推进减伤池", is_equal_approx(h1.get_mitigation_bank(), 0.0))
	var r1b: Dictionary = h1.modify_hull(-1, &"generic", {})
	_check("① 保护仅生效一次，第二次正常受击",
		not bool(r1b.get("first_shield_used", true)) and int(r1b.get("actual_damage", -1)) == 1 and h1.get_hull() == 9)
	h1.free()

	# ② 免损(priority 200) 覆盖减半(priority 100)
	var h2: HazardManager = _new_hazard(10)
	var stack2: ModifierStack = ModifierStack.new()
	h2.bind_shared_modifier_stack(stack2)
	stack2.set_modifier(&"first_half_low", &"hull_daily_first_damage_mult", ModifierStack.Op.OVERRIDE, 0.5, -1.0, 100)
	stack2.set_modifier(&"first_free_high", &"hull_daily_first_damage_mult", ModifierStack.Op.OVERRIDE, 0.0, -1.0, 200)
	_check("② 共享栈 OVERRIDE 取高 priority 免损(0.0)",
		is_equal_approx(h2.shared_eval(1.0, &"hull_daily_first_damage_mult"), 0.0))
	var r2: Dictionary = h2.modify_hull(-2, &"generic", {})
	_check("② 免损 priority 200 覆盖减半 priority 100：实伤0且保护消耗",
		int(r2.get("actual_damage", -1)) == 0 and bool(r2.get("first_shield_used", false)) \
		and h2.get_hull() == 10 and h2.is_daily_first_damage_used())
	h2.free()

	# ③ 闪避成功不消耗首次保护且不推进减伤池
	var h3: HazardManager = _new_hazard(10)
	var stack3: ModifierStack = ModifierStack.new()
	h3.bind_shared_modifier_stack(stack3)
	stack3.set_modifier(&"evade_max", &"hull_damage_evade_chance", ModifierStack.Op.OVERRIDE, 0.6)
	stack3.set_modifier(&"first_half", &"hull_daily_first_damage_mult", ModifierStack.Op.OVERRIDE, 0.5, -1.0, 100)
	stack3.set_modifier(&"taken_half", &"hull_damage_taken_mult", ModifierStack.Op.MULT, -0.5)
	h3._evade_rng.seed = _find_seed_below(0.6)
	var crisis_state_before: int = h3._rng.state
	var evade_state_before: int = h3._evade_rng.state
	var r3: Dictionary = h3.modify_hull(-1, &"generic", {})
	_check("③ 闪避成功：实伤0且不消耗每日首次保护",
		bool(r3.get("evaded", false)) and int(r3.get("actual_damage", -1)) == 0 \
		and not bool(r3.get("first_shield_used", true)) and not h3.is_daily_first_damage_used())
	_check("③ 闪避成功不推进减伤池且不损船体",
		is_equal_approx(h3.get_mitigation_bank(), 0.0) and h3.get_hull() == 10)
	_check("③ 闪避独立随机流消耗1次且危机生成 RNG 完全不受扰动",
		h3._rng.state == crisis_state_before and h3._evade_rng.state != evade_state_before)
	h3.free()

	# ④ 闪避上限 0.60 与可选废料奖励 + 独立随机流不扰动危机
	var stack4: ModifierStack = ModifierStack.new()
	var econ4: ScrapEconomy = _new_economy(stack4)
	_set_econ(econ4, 50)
	var h4: HazardManager = _new_hazard(10)
	h4.bind_shared_modifier_stack(stack4)
	h4.bind_economy(econ4)
	stack4.set_modifier(&"evade_over", &"hull_damage_evade_chance", ModifierStack.Op.OVERRIDE, 5.0)
	_check("④ 闪避概率上限夹紧到 0.60", is_equal_approx(h4.get_evade_chance(), 0.60))
	stack4.set_modifier(&"evade_bonus", &"hull_damage_evade_scrap_bonus", ModifierStack.Op.ADD, 7.0)
	h4._evade_rng.seed = _find_seed_below(0.60)
	var crisis_before4: int = h4._rng.state
	var scrap_before4: int = econ4.get_scrap()
	_toasts.clear()
	var r4: Dictionary = h4.modify_hull(-1, &"generic", {})
	_check("④ 闪避成功发放可选废料奖励并按 REASON_EVENT 入账",
		bool(r4.get("evaded", false)) and int(r4.get("scrap_gained", 0)) == 7 \
		and econ4.get_scrap() == scrap_before4 + 7)
	_check("④ 闪避奖励轻提示 toast 已发出", not _toasts.is_empty())
	_check("④ 闪避奖励结算不扰动危机生成 RNG", h4._rng.state == crisis_before4)
	stack4.set_modifier(&"evade_over", &"hull_damage_evade_chance", ModifierStack.Op.OVERRIDE, 0.0)
	var evade_state_idle: int = h4._evade_rng.state
	h4.modify_hull(-1, &"generic", {})
	_check("④ chance = 0 时不为本次受击掷骰（独立随机流状态不变）", h4._evade_rng.state == evade_state_idle)
	h4.free()
	econ4.free()


# —— 3. 黎明单次事务 ——

func _prepare_dawn_sandbox(initial_hull: int, mods: Array = []) -> Node:
	var sb: Node = _spawn_sandbox()
	var hazards: HazardManager = sb.get("_hazards") as HazardManager
	var stack: ModifierStack = (sb.get("_flood") as FloodSystem).get_stat_modifier_stack()
	hazards._hull = initial_hull
	EventBus.hull_changed.emit(hazards.get_hull(), hazards.get_hull_max())
	for raw: Variant in mods:
		var m: Dictionary = raw as Dictionary
		stack.set_modifier(
			StringName(str(m.get("src", "test"))),
			StringName(str(m.get("key", ""))),
			int(m.get("op", ModifierStack.Op.MULT)),
			float(m.get("value", 0.0)),
			-1.0,
			int(m.get("priority", 0))
		)
	return sb


func _test_dawn_single_transaction() -> void:
	print("[6B.3 黎明单次事务 / 过夜回血 / night_damaged]")

	# 高水位首次免损：仅判定 1 次、实伤 0、正常过夜回血 2→3、不标记夜损
	var sb_free: Node = _prepare_dawn_sandbox(2, [{
		"src": "test_dawn_first", "key": "hull_daily_first_damage_mult",
		"op": ModifierStack.Op.OVERRIDE, "value": 0.0, "priority": 100,
	}])
	var cycle1: GameCycle = sb_free.get("_cycle") as GameCycle
	var flood1: FloodSystem = sb_free.get("_flood") as FloodSystem
	var hazards1: HazardManager = sb_free.get("_hazards") as HazardManager
	var hud1: SandboxHud = sb_free.get("_hud") as SandboxHud
	cycle1.force_next_phase()
	_check("黎明免损夹具进入黑夜且残血2/3", cycle1.phase == GameCycle.Phase.NIGHT and hazards1.get_hull() == 2)
	flood1.set_level_at(Vector2i(5, 8), 85.0)
	cycle1.force_next_phase()
	_check("高水位首次免损：实伤0、仅判定一次、正常过夜回血 2→3",
		cycle1.phase == GameCycle.Phase.SUMMARY and hazards1.get_hull() == 3 \
		and int(sb_free.call("get_dawn_flood_actual_damage")) == 0 and bool(sb_free.get("_dawn_flood_damaged")))
	_check("高水位首次免损：voyage.night_damaged 不因触发泡水误标", not bool(sb_free.get("voyage").night_damaged))
	_check("高水位首次免损：每日首次保护已消耗且 HUD 区分免损文案",
		hazards1.is_daily_first_damage_used() \
		and hud1.get_dawn_summary_text().contains("已完全减免") \
		and hud1.get_dawn_summary_text().contains("实扣 0 船体耐久"))
	sb_free.free()

	# 真实扣血跳过过夜回血：残血 2→1、满血 3→2；night_damaged 随实伤更新
	for case_var: Variant in [{"start": 2, "expect": 1}, {"start": 3, "expect": 2}]:
		var case: Dictionary = case_var as Dictionary
		var start_hull: int = int(case["start"])
		var expect_hull: int = int(case["expect"])
		var sb: Node = _prepare_dawn_sandbox(start_hull)
		var cycle: GameCycle = sb.get("_cycle") as GameCycle
		var flood: FloodSystem = sb.get("_flood") as FloodSystem
		var hazards: HazardManager = sb.get("_hazards") as HazardManager
		var hud: SandboxHud = sb.get("_hud") as SandboxHud
		var voyage: Variant = sb.get("voyage")
		cycle.force_next_phase()
		var before_dawn: int = hazards.get_hull()
		flood.set_level_at(Vector2i(5, 8), 85.0)
		cycle.force_next_phase()
		_check("真实扣血跳过过夜回血 %d→%d" % [start_hull, expect_hull],
			before_dawn == start_hull and hazards.get_hull() == expect_hull)
		_check("真实扣血记录实伤1且 voyage.night_damaged=true",
			int(sb.call("get_dawn_flood_actual_damage")) == 1 and bool(voyage.night_damaged))
		_check("真实扣血 HUD 按 actual_damage 显示扣1",
			hud.get_dawn_summary_text().contains("高水位 >=80% 触发泡水扣 1 船体耐久"))
		sb.free()


# —— 4. 废料经济倍率、统一报价与奖励封顶 ——

func _test_scrap_economy_and_quotes() -> void:
	print("[6B.4 废料经济倍率 / 报价下限 / 抢修封顶 / 日结算额外废料]")
	var stack: ModifierStack = ModifierStack.new()
	var econ: ScrapEconomy = _new_economy(stack)
	_set_econ(econ, 100)

	_check("报价：原价0免费、原价正数1:1", econ.quote_build_cost(0) == 0 and econ.quote_build_cost(7) == 7)
	stack.set_modifier(&"cost", &"scrap_cost_mult", ModifierStack.Op.MULT, -0.6) # ×0.4
	_check("scrap_cost_mult=0.4 触发半价护栏：10→5、5→3、3→2",
		econ.quote_build_cost(10) == 5 and econ.quote_build_cost(5) == 3 and econ.quote_build_cost(3) == 2)
	stack.set_modifier(&"cost", &"scrap_cost_mult", ModifierStack.Op.OVERRIDE, 0.0)
	_check("报价下限：原价正数最低实付1、原价0仍免费",
		econ.quote_build_cost(10) == 5 and econ.quote_build_cost(1) == 1 and econ.quote_build_cost(0) == 0)
	stack.remove_modifier(&"cost", &"scrap_cost_mult")

	# 正向产出倍率白名单
	stack.set_modifier(&"gain", &"scrap_gain_mult", ModifierStack.Op.MULT, 0.5) # ×1.5
	var before: int = econ.get_scrap()
	econ.add_scrap(10, ScrapEconomy.REASON_EVENT)
	_check("scrap_gain_mult 作用于白名单 REASON_EVENT", econ.get_scrap() - before == 15)
	before = econ.get_scrap()
	econ.add_scrap(10, ScrapEconomy.REASON_REFUND)
	econ.add_scrap(10, ScrapEconomy.REASON_INITIAL)
	_check("scrap_gain_mult 不作用于 REASON_REFUND / REASON_INITIAL", econ.get_scrap() - before == 20)
	before = econ.get_scrap()
	econ.add_scrap(10, ScrapEconomy.REASON_DAILY_BONUS)
	_check("scrap_gain_mult 作用于白名单 REASON_DAILY_BONUS", econ.get_scrap() - before == 15)
	econ.free()

	# 日结算额外废料：存活且未跳夜；享受 gain_mult；跳夜/沉没不发
	var stack2: ModifierStack = ModifierStack.new()
	stack2.set_modifier(&"gain", &"scrap_gain_mult", ModifierStack.Op.MULT, 0.5)
	stack2.set_modifier(&"daily", &"scrap_daily_bonus", ModifierStack.Op.ADD, 4.0)
	var cycle2: GameCycle = GameCycle.new()
	var econ2: ScrapEconomy = _new_economy(stack2, cycle2)
	_set_econ(econ2, 0, 0, 5, 25, 10, 0)
	econ2._on_night_report(0, true)
	_check("夜间存活且未跳夜：过夜10 + 日结算额外4 均享 ×1.5 → +21",
		econ2.get_scrap() == 21)
	var after_normal: int = econ2.get_scrap()
	cycle2.was_night_skipped = true
	econ2._on_night_report(0, true)
	_check("调试跳过黑夜：不发过夜与 scrap_daily_bonus", econ2.get_scrap() == after_normal)
	cycle2.was_night_skipped = false
	econ2._on_night_report(0, false)
	_check("船体沉没：不发过夜与 scrap_daily_bonus", econ2.get_scrap() == after_normal)
	econ2.free()
	cycle2.free()

	# 抢修奖励封顶：先乘倍率再按剩余额度截断，_repair_earned 与真实入账对齐
	var stack3: ModifierStack = ModifierStack.new()
	stack3.set_modifier(&"gain", &"scrap_gain_mult", ModifierStack.Op.MULT, 0.2) # ×1.2 → 5*1.2=6
	var econ3: ScrapEconomy = _new_economy(stack3)
	_set_econ(econ3, 0, 0, 5, 15, 0, 0)
	for i: int in range(4):
		econ3._on_hazard_resolved(&"leak", Vector2i.ZERO, &"repaired")
	_check("抢修奖励 cap=15 精确对齐：6+6+3+0，钱包与 _repair_earned 一致",
		econ3.get_scrap() == 15 and econ3.get_night_repair_scrap() == 15 \
		and int(econ3.get("_repair_earned")) == 15)
	econ3.free()


# —— 5. 全路径 paid_scrap 防刷 ——

func _test_paid_scrap_full_paths() -> void:
	print("[6B.5 全路径 paid_scrap / 折扣建造按实付退款 / HUD 标价]")
	var sb: Node = _spawn_sandbox()
	var econ: ScrapEconomy = sb.get("_economy") as ScrapEconomy
	var controller: BuildController = sb.get("_controller") as BuildController
	var hud: SandboxHud = sb.get("_hud") as SandboxHud
	var grid: GridModel = sb.get("_grid") as GridModel
	var ops: M2DeckOps = sb.get("_ops") as M2DeckOps
	var flood: FloodSystem = sb.get("_flood") as FloodSystem
	var stack: ModifierStack = flood.get_stat_modifier_stack()

	_set_econ(econ, 500)
	stack.set_modifier(&"test_cost", &"scrap_cost_mult", ModifierStack.Op.MULT, -0.6) # 钳制为 ×0.5
	stack.set_modifier(&"test_gain", &"scrap_gain_mult", ModifierStack.Op.MULT, 0.5) # ×1.5
	hud.refresh_build_quotes()
	var mat_btn: Button = hud._furniture_buttons.get(&"mat_2x1", null) as Button
	var expand_btn: Button = hud._tool_buttons.get(BuildController.BuildMode.EXPAND_DECK, null) as Button
	# 25d 授权同步：24.8 棒起快捷键 Q 移至 KeycapBadge，按钮文本含「扩建5起」。
	_check("HUD 标价走 quote_build_cost：减速垫(原价3)·2、扩建(原价10)5起·Q",
		mat_btn != null and mat_btn.text.contains("2") \
		and expand_btn != null and expand_btn.text.contains("5"))

	# 普通家具：原价2 → 报价1；拆后退1（不乘 gain_mult）
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"crate_1x1")
	var pv_crate: Dictionary = controller.get_preview_state(Vector2i(4, 8))
	_check("悬停预览报价与余额校验同为折后1",
		int(pv_crate.get("cost", -1)) == 1 and int(pv_crate.get("state", -1)) == BuildController.PreviewState.OK)
	var before: int = econ.get_scrap()
	_check("折扣建造普通家具扣实付1", controller.place_at(Vector2i(4, 8)) and econ.get_scrap() == before - 1)
	var occ_crate: GridModel.Occupant = grid.get_occupant_at(Vector2i(4, 8))
	_check("普通家具写入 paid_scrap=1", occ_crate != null and occ_crate.paid_scrap == 1)
	before = econ.get_scrap()
	_check("拆除普通家具按实付退1且不乘 scrap_gain_mult",
		controller.remove_at(Vector2i(4, 8)) and econ.get_scrap() == before + 1)

	# 电源（应急蓄电柜）：原价18 → 报价9；拆后退9
	controller.select_block(&"emergency_capacitor_1x1")
	var pv_power: Dictionary = controller.get_preview_state(Vector2i(4, 8))
	_check("电源家具悬停预览报价9", int(pv_power.get("cost", -1)) == 9)
	before = econ.get_scrap()
	_check("折扣建造电源扣实付9", controller.place_at(Vector2i(4, 8)) and econ.get_scrap() == before - 9)
	var occ_power: GridModel.Occupant = grid.get_occupant_at(Vector2i(4, 8))
	_check("电源家具写入 paid_scrap=9", occ_power != null and occ_power.paid_scrap == 9)
	var remove_power: Dictionary = controller._removal_info_at(Vector2i(4, 8))
	_check("电源拆除预览按实付显示退款9", int(remove_power.get("refund", -1)) == 9)
	before = econ.get_scrap()
	_check("拆除电源按实付退9且不乘 scrap_gain_mult",
		controller.remove_at(Vector2i(4, 8)) and econ.get_scrap() == before + 9)

	# 甲板横向扩建：Segment.cost 保存实付；拆按实付×0.8
	var base_expand: int = ops.get_cost_expand(3)
	var quote_expand: int = econ.quote_build_cost(base_expand)
	before = econ.get_scrap()
	_check("折扣扩建甲板扣实付", controller._try_expand_deck(Vector2i(3, 8)) and econ.get_scrap() == before - quote_expand)
	var seg: DeckRegistry.Segment = ops.get_registry().find_segment_at(Vector2i(3, 8))
	_check("DeckRegistry.Segment.cost 保存折后实付", seg != null and seg.cost == quote_expand)
	before = econ.get_scrap()
	_check("拆除甲板按实付×0.8退款",
		controller.remove_at(Vector2i(3, 8)) and econ.get_scrap() == before + int(floor(float(quote_expand) * 0.8)))

	# 上层甲板（为贯通家具提供跨层空间）+ 贯通家具（模拟 1×3 跨层卡）
	var quote_upper: int = econ.quote_build_cost(ops.get_cost_upper(1, 4))
	before = econ.get_scrap()
	_check("折扣加盖上层扣实付", controller._try_build_upper_deck(Vector2i(4, 6)) and econ.get_scrap() == before - quote_upper)
	var synthetic: BlockDefinition = BlockCatalog._parse({
		"id": "test_span_1x3", "display_name": "测试贯通家具", "short_name": "测试贯通",
		"size": {"x": 1, "y": 3}, "passable": true, "weight_class": "heavy", "cost": 10, "color": "#ffffff",
	})
	controller._catalog[synthetic.id] = synthetic
	controller.register_block_meta({"id": "test_span_1x3", "cost": 10})
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(synthetic.id)
	var quote_span: int = econ.quote_build_cost(10)
	before = econ.get_scrap()
	_check("折扣建造贯通家具扣实付", controller.place_at(Vector2i(4, 8)) and econ.get_scrap() == before - quote_span)
	var occ_span: GridModel.Occupant = grid.get_occupant_at(Vector2i(4, 8))
	_check("贯通家具 row_step<0 且写入 paid_scrap",
		occ_span != null and occ_span.row_step < 0 and occ_span.paid_scrap == quote_span)
	before = econ.get_scrap()
	_check("拆除贯通家具按实付退款",
		controller.remove_at(Vector2i(4, 8)) and econ.get_scrap() == before + quote_span)
	before = econ.get_scrap()
	_check("拆除上层甲板按实付×0.8退款",
		controller.remove_at(Vector2i(4, 6)) and econ.get_scrap() == before + int(floor(float(quote_upper) * 0.8)))

	# 梯子：原价8 → 报价4；拆退 floor(4×0.8)=3
	controller.set_mode(BuildController.BuildMode.NONE)
	var quote_ladder: int = econ.quote_build_cost(8)
	before = econ.get_scrap()
	_check("折扣架设梯子扣实付", controller._try_build_ladder(Vector2i(4, 8)) and econ.get_scrap() == before - quote_ladder)
	_check("梯子头格登记实付", grid.get_ladder_paid_scrap(Vector2i(4, 7)) == quote_ladder)
	before = econ.get_scrap()
	_check("拆除梯子按实付×0.8退款",
		controller.remove_at(Vector2i(4, 8)) and not grid.ladders.has(Vector2i(4, 7)) \
		and econ.get_scrap() == before + int(floor(float(quote_ladder) * 0.8)))

	# 平台：原价3 → 报价2；拆退 floor(2×0.8)=1（若按原价会退2，证明走实付）
	var quote_platform: int = econ.quote_build_cost(3)
	before = econ.get_scrap()
	_check("折扣铺设平台扣实付", controller._try_build_platform(Vector2i(4, 7)) and econ.get_scrap() == before - quote_platform)
	_check("平台头格登记实付", grid.is_platform(Vector2i(4, 7)) and grid.get_platform_paid_scrap(Vector2i(4, 7)) == quote_platform)
	before = econ.get_scrap()
	_check("拆除平台按实付×0.8退款为1（不按原价退2）",
		controller._try_build_platform(Vector2i(4, 7)) and econ.get_scrap() == before + 1 \
		and not grid.is_platform(Vector2i(4, 7)))

	# 旧档缺 paid_scrap 哨兵 -1：拆除回退卡表原价
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"crate_1x1")
	_check("回退用例放置木箱", controller.place_at(Vector2i(4, 8)))
	var legacy_occ: GridModel.Occupant = grid.get_occupant_at(Vector2i(4, 8))
	legacy_occ.paid_scrap = -1
	before = econ.get_scrap()
	_check("旧档缺 paid_scrap(-1) 拆除回退卡表原价2",
		controller.remove_at(Vector2i(4, 8)) and econ.get_scrap() == before + 2)

	sb.free()


# —— 6. FULL_SAVE vs BUILD_UNDO 分轨 ——

func _test_full_save_vs_build_undo() -> void:
	print("[6B.6 FULL_SAVE 与 BUILD_UNDO 分轨 / 货币逆向增量 / 读档兼容]")

	# ① 建造扣 10 → 白昼事件赚 30 → Ctrl+Z 后事件 30 保留、仅退建造 10
	var sb1: Node = _spawn_sandbox()
	var econ1: ScrapEconomy = sb1.get("_economy") as ScrapEconomy
	var ctl1: BuildController = sb1.get("_controller") as BuildController
	var grid1: GridModel = sb1.get("_grid") as GridModel
	_set_econ(econ1, 100, 0)
	var base1: int = (sb1.get("_ops") as M2DeckOps).get_cost_expand(3)
	var paid1: int = econ1.quote_build_cost(base1)
	_check("建造用例：扩建 (3,8) 扣 10", paid1 == 10 and ctl1._try_expand_deck(Vector2i(3, 8)) and econ1.get_scrap() == 90)
	econ1.add_scrap(30, ScrapEconomy.REASON_EVENT)
	econ1.add_spirit_jade(5, ScrapEconomy.REASON_EVENT)
	_check("建造后白昼事件收益入账（废料+30、奉纳玉+5）",
		econ1.get_scrap() == 120 and econ1.get_spirit_jade() == 5)
	_check("Ctrl+Z 撤销建造成功", ctl1.request_undo())
	_check("撤销后事件30保留、仅退建造10（废料120→130）",
		econ1.get_scrap() == 130 and econ1.get_spirit_jade() == 5 \
		and grid1.get_cell_type(Vector2i(3, 8)) == GridModel.CellType.VOID)
	sb1.free()

	# ② 拆除退款花掉后 Ctrl+Z 被安全拦截
	var sb2: Node = _spawn_sandbox()
	var econ2: ScrapEconomy = sb2.get("_economy") as ScrapEconomy
	var ctl2: BuildController = sb2.get("_controller") as BuildController
	var grid2: GridModel = sb2.get("_grid") as GridModel
	var undo2: BuildUndoStack = sb2.get("_undo_stack") as BuildUndoStack
	_set_econ(econ2, 100, 0)
	ctl2.set_mode(BuildController.BuildMode.FURNITURE)
	ctl2.select_block(&"crate_1x1")
	_check("拆除拦截用例：建造木箱扣2", ctl2.place_at(Vector2i(4, 8)) and econ2.get_scrap() == 98)
	_check("拆除木箱退2", ctl2.remove_at(Vector2i(4, 8)) and econ2.get_scrap() == 100)
	_check("玩家花光全部废料", econ2.spend_scrap(econ2.get_scrap(), ScrapEconomy.REASON_BUILD) and econ2.get_scrap() == 0)
	var stack_count_before: int = undo2.get_count()
	_toasts.clear()
	_check("余额不足以逆向扣回退款时 Ctrl+Z 被安全拦截",
		not ctl2.request_undo() and econ2.get_scrap() == 0 and not grid2.is_occupied(Vector2i(4, 8)) \
		and undo2.get_count() == stack_count_before)
	_check("撤销被拦截返回失败提示 toast", not _toasts.is_empty() and _toasts[0].contains("废料不足"))
	sb2.free()

	# ③ Ctrl+Z 不回滚 auto_reset_used_today / daily_first_damage_used / 减伤池 / 闪避流 / 存续计时
	var sb3: Node = _spawn_sandbox()
	var econ3: ScrapEconomy = sb3.get("_economy") as ScrapEconomy
	var ctl3: BuildController = sb3.get("_controller") as BuildController
	var hazards3: HazardManager = sb3.get("_hazards") as HazardManager
	var flood3: FloodSystem = sb3.get("_flood") as FloodSystem
	_set_econ(econ3, 100, 0)
	ctl3.set_mode(BuildController.BuildMode.FURNITURE)
	ctl3.select_block(&"crate_1x1")
	_check("撤销分轨用例：建造木箱", ctl3.place_at(Vector2i(4, 8)))
	hazards3._daily_first_damage_used = true
	hazards3._mitigation_bank = 0.75
	hazards3._evade_rng.seed = 4242
	hazards3._evade_rng.randf()
	var evade_before: int = hazards3._evade_rng.state
	flood3._auto_reset_used_today = 2
	var sources3: Dictionary = flood3.get_sources()
	var source_cell: Vector2i = Vector2i(-1, -1)
	for key: Variant in sources3.keys():
		source_cell = key as Vector2i
		break
	if source_cell.x >= 0:
		flood3._trip_delay_timers[source_cell] = 1.5
	_check("撤销成功", ctl3.request_undo())
	_check("Ctrl+Z 不回滚 auto_reset_used_today 与 daily_first_damage_used",
		flood3._auto_reset_used_today == 2 and hazards3.is_daily_first_damage_used())
	_check("Ctrl+Z 不回滚减伤池与独立闪避随机流状态",
		is_equal_approx(hazards3.get_mitigation_bank(), 0.75) and hazards3._evade_rng.state == evade_before)
	if source_cell.x >= 0:
		_check("Ctrl+Z 保留存续且仍满足条件设备的当前跳闸延时计时",
			is_equal_approx(float(flood3._trip_delay_timers.get(source_cell, 0.0)), 1.5))
	sb3.free()

	# ④ 正式读档完整保留每日已用次数与减伤池；旧档缺字段平滑兼容
	var sb4: Node = _spawn_sandbox()
	var econ4: ScrapEconomy = sb4.get("_economy") as ScrapEconomy
	var ctl4: BuildController = sb4.get("_controller") as BuildController
	var grid4: GridModel = sb4.get("_grid") as GridModel
	var hazards4: HazardManager = sb4.get("_hazards") as HazardManager
	var flood4: FloodSystem = sb4.get("_flood") as FloodSystem
	_set_econ(econ4, 77, 3)
	ctl4.set_mode(BuildController.BuildMode.FURNITURE)
	ctl4.select_block(&"crate_1x1")
	_check("读档用例：放置带 paid_scrap 的木箱", ctl4.place_at(Vector2i(4, 8)))
	hazards4._mitigation_bank = 0.37
	hazards4._daily_first_damage_used = true
	hazards4._evade_rng.seed = 987654321
	hazards4._evade_rng.randf()
	hazards4._evade_rng.randf()
	var evade_str: String = str(hazards4._evade_rng.state)
	flood4._auto_reset_used_today = 2
	var source4: Vector2i = Vector2i(-1, -1)
	for key: Variant in flood4.get_sources().keys():
		source4 = key as Vector2i
		break
	if source4.x >= 0:
		flood4._trip_delay_timers[source4] = 1.5
	var exported: Dictionary = sb4.export_state()
	_check("正式存档导出包含 hazards 新字段与 flood 新字段",
		exported.hazards.has("mitigation_bank") and exported.hazards.has("daily_first_damage_used") \
		and exported.hazards.has("evade_rng_state") \
		and exported.ship.flood.has("auto_reset_used_today") and exported.ship.flood.has("trip_delay_timers"))

	var save_path1: String = _tmp_paths[0] + ".formal1.json"
	_tmp_paths.append(save_path1)
	var sm1: RefCounted = SaveManagerScript.new(save_path1)
	_check("正式存档写入成功", sm1.call("write", exported) == OK)
	var read1: Dictionary = sm1.call("read")
	_check("正式存档读取校验通过（含 6B 可选字段）", int(read1.get("error", -1)) == OK)
	# 打乱运行时状态后再读档
	_set_econ(econ4, 0, 0)
	hazards4._mitigation_bank = 0.0
	hazards4._daily_first_damage_used = false
	hazards4._evade_rng.seed = 1
	flood4._auto_reset_used_today = 0
	flood4._trip_delay_timers.clear()
	_check("正式读档成功", bool(sb4.import_state(read1.get("state", {}) as Dictionary)))
	_check("正式读档保留每日已用次数、减伤池与闪避流状态",
		hazards4.is_daily_first_damage_used() and is_equal_approx(hazards4.get_mitigation_bank(), 0.37) \
		and str(hazards4._evade_rng.state) == evade_str)
	_check("正式读档保留 auto_reset_used_today 与 trip_delay_timers",
		flood4._auto_reset_used_today == 2 \
		and (source4.x < 0 or is_equal_approx(float(flood4._trip_delay_timers.get(source4, 0.0)), 1.5)))
	var reloaded_occ: GridModel.Occupant = grid4.get_occupant_at(Vector2i(4, 8))
	_check("正式读档保留 paid_scrap 与双货币余额",
		reloaded_occ != null and reloaded_occ.paid_scrap == 2 and econ4.get_scrap() == 75 and econ4.get_spirit_jade() == 3)
	# 读档还原后再次 set_phase(DAY)（同阶段）不得清零 daily_first_damage_used
	hazards4.set_phase(GameCycle.Phase.DAY)
	_check("读档还原后未经新 Phase.DAY 不清零 daily_first_damage_used", hazards4.is_daily_first_damage_used())

	# 旧档缺字段平滑兼容（JSON 往返模拟旧磁盘存档）
	var old_state: Dictionary = JSON.parse_string(JSON.stringify(exported)) as Dictionary
	(old_state["hazards"] as Dictionary).erase("mitigation_bank")
	(old_state["hazards"] as Dictionary).erase("daily_first_damage_used")
	(old_state["hazards"] as Dictionary).erase("evade_rng_state")
	var old_flood: Dictionary = (old_state["ship"] as Dictionary)["flood"] as Dictionary
	old_flood.erase("auto_reset_used_today")
	old_flood.erase("trip_delay_timers")
	var old_grid: Dictionary = (old_state["ship"] as Dictionary)["grid"] as Dictionary
	old_grid.erase("structure_paid")
	for occ_var: Variant in old_grid.get("occupants", []) as Array:
		if occ_var is Dictionary:
			(occ_var as Dictionary).erase("paid_scrap")
	var save_path2: String = _tmp_paths[0] + ".formal_old.json"
	_tmp_paths.append(save_path2)
	var sm2: RefCounted = SaveManagerScript.new(save_path2)
	_check("旧档写入成功", sm2.call("write", old_state) == OK)
	var read2: Dictionary = sm2.call("read")
	_check("旧档缺 6B 字段仍通过校验读取", int(read2.get("error", -1)) == OK)
	_check("旧档导入成功", bool(sb4.import_state(read2.get("state", {}) as Dictionary)))
	var old_occ: GridModel.Occupant = grid4.get_occupant_at(Vector2i(4, 8))
	_check("旧档缺省：减伤池0/每日未用/auto_reset 0/空计时/paid_scrap=-1",
		is_equal_approx(hazards4.get_mitigation_bank(), 0.0) and not hazards4.is_daily_first_damage_used() \
		and flood4._auto_reset_used_today == 0 and flood4._trip_delay_timers.is_empty() \
		and old_occ != null and old_occ.paid_scrap == -1)

	# 新版存档校验：类型/范围/结构非法一律拒绝
	for bad_case: Dictionary in [
		{"label": "mitigation_bank 非数值", "apply": func(s: Dictionary) -> void: (s["hazards"] as Dictionary)["mitigation_bank"] = "oops"},
		{"label": "daily_first_damage_used 非布尔", "apply": func(s: Dictionary) -> void: (s["hazards"] as Dictionary)["daily_first_damage_used"] = "yes"},
		{"label": "auto_reset_used_today 负数", "apply": func(s: Dictionary) -> void: ((s["ship"] as Dictionary)["flood"] as Dictionary)["auto_reset_used_today"] = -1},
		{"label": "trip_delay_timers 条目结构非法", "apply": func(s: Dictionary) -> void: ((s["ship"] as Dictionary)["flood"] as Dictionary)["trip_delay_timers"] = [{"x": 1}]},
	]:
		var bad_state: Dictionary = JSON.parse_string(JSON.stringify(exported)) as Dictionary
		var apply_fn: Callable = bad_case["apply"]
		apply_fn.call(bad_state)
		var bad_path: String = _tmp_paths[0] + ".bad_%d.json" % _tmp_paths.size()
		_tmp_paths.append(bad_path)
		var smb: RefCounted = SaveManagerScript.new(bad_path)
		smb.call("write", bad_state)
		_check("非法存档被拒绝：" + str(bad_case["label"]), int((smb.call("read") as Dictionary).get("error", -1)) == ERR_FILE_CORRUPT)
	sb4.free()
