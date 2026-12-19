extends Node
## 通宵长任务 · 全游数值无头沙盘（只读诊断脚本，不属于 35 项回归套件）。
##
## 目的：用工程真实核心逻辑（m2_sandbox + FloodSystem + HazardManager + CrewSystem + EventSystem
## + WeatherSystem + ScrapEconomy）跑固定种子的整段航程，输出逐日 / 逐夜量化曲线供数值体检。
## 不写任何生产文件；图鉴走临时隔离路径并在退出时清理；不触碰 user:// 正式存档。
##
## 用法（务必带超时保护，例如 timeout 180）：
##   Godot --headless --path . res://tests/diag_balance_sandbox.tscn -- --arch=all --diff=all --seeds=5 --days=18
## 参数：--arch=A|B|C|D|all  --diff=easy|normal|hard|lunatic|all  --seeds=N  --days=N  --dt=0.1
##       --cols=N     仅 A 生效：列数上限覆盖（对照实验用）
##       --crates=N   仅 A 生效：每个舷窗保持的防撞箱数覆盖（对照实验用）
##       --trace      逐秒追踪船长 Bot（水位 / 泵 / 跳闸 / 意图），输出 DIAG_TRACE / DIAG_CRATE 行
##       --profile    同伴 AI 微基准（带副作用，只用于一次性诊断）
##       --natural-slots  C / D 沿用原流派策略，禁用槽位注入。
##       --flex-signatures  专武在各层尝试选址，遇到放不下的卡继续尝试后续卡。
##       --seed-at=N  种子序号起点（单进程跑单段航程时用，种子 = SEED_BASE + 序号 × SEED_STRIDE）
##       --probe  只输出相机 / 外挂数值探针后退出
## 输出：每段航程一行 DIAG_VOYAGE<TAB>{json}；结束打印 DIAG_DONE<TAB>{json}。
##
## 代理决策（确定性 Bot，自身不含随机数）：
##  - 白昼：按流派愿望单招募（走真实里程碑事件 + 真实资格判定 min_day / min_deck_cells / 冷却，照常扣费）、
##    建造（走真实 BuildController，照常扣费）、祈愿 / 打捞、事件选项按流派策略选取。
##  - 沙盘注入仅一项：C / D 视作已解锁全部船员槽（引擎自然曲线 9/15/64/84/102/114 列才逐个开槽）。
##  - 夜间：同伴由真实 CrewSystem AI 调度；船长由 Bot 决定“去哪、何时按住 E”，
##    移动与交互全部调用真实函数（_begin_step_to / _advance_movement / hold_interact）。

const SANDBOX_PATH := "res://scenes/m2_sandbox.tscn"
const SEED_BASE := 20261219
const SEED_STRIDE := 7919
const ARCHS: Array[String] = ["A", "B", "C", "D"]
const DIFFS: Array[String] = ["easy", "normal", "hard", "lunatic"]
const MAX_NIGHT_TICKS := 20000
const WALL_CLOCK_LIMIT_MS := 150000
## 单段航程的墙钟软截止（毫秒）：到点后在本日结束收尾并标记 truncated，防止满编大船拖死进程。
## 22 分钟 + 最后一夜（重负载下 ≤ 5 分钟）< 外层 timeout 1800 s。
const VOYAGE_LIMIT_MS := 1320000
const MAX_BUILD_ROUNDS := 40

const CAPTAIN: Dictionary = {"A": "reimu", "B": "reimu", "C": "reimu", "D": "reimu"}

## 招募愿望单（按流派，顺序即优先级）。招募不绕过任何引擎门槛。
const WISHLIST: Dictionary = {
	"A": [],
	"B": ["marisa", "sanae"],
	"C": ["sakuya", "meiling", "koakuma", "utsuho", "alice", "patchouli", "tewi"],
	"D": ["reisen", "meiling", "seija", "koakuma", "tewi"],
}

## 船员 id → 专武卡 id（仅列出本沙盘会主动建造的）。
const SIGNATURE: Dictionary = {
	"reimu": "reimu_yinyang_altar_1x1", "sakuya": "sakuya_chrono_clock_1x2", "meiling": "meiling_gate_bench_2x1",
	"tewi": "tewi_lucky_chest_1x1", "koakuma": "koakuma_book_trolley_2x1", "alice": "alice_doll_rack_1x2",
	"patchouli": "patchouli_grimoire_altar_2x2", "utsuho": "utsuho_solar_furnace_2x2",
	"reisen": "reisen_medicine_cabinet_1x1", "koishi": "koishi_rose_hatstand_1x1", "seija": "seija_cheat_chest_1x1",
	"marisa": "marisa_broom_rack_1x1", "sanae": "sanae_moriya_shrine_1x1",
}
const SIGNATURE_PLAN: Dictionary = {
	"A": [],
	"B": ["reimu", "marisa", "sanae"],
	"C": ["sakuya", "meiling", "utsuho", "alice", "patchouli", "tewi", "koakuma", "reimu"],
	"D": ["tewi", "reisen", "seija", "meiling", "koakuma", "reimu"],
}
## 沙盘注入：C / D 视作已解锁全部船员槽（只改这一项输入，其余结算全部走引擎）。
const FULL_SLOTS: Dictionary = {"A": false, "B": false, "C": true, "D": true}
const SCRAP_RESERVE: Dictionary = {"A": 10, "B": 8, "C": 0, "D": 6}
const JADE_RESERVE: Dictionary = {"A": 0, "B": 1, "C": 0, "D": 1}
## 总列数目标（含上层）与“先铺满底层再起上层”的底层列数。
const TARGET_COLUMNS: Dictionary = {"A": 13, "B": 15, "C": 28, "D": 20}
const BASE_COLUMNS: Dictionary = {"A": 13, "B": 9, "C": 14, "D": 12}
const TARGET_UPPER: Dictionary = {"A": 0, "B": 99, "C": 99, "D": 99}
## 每个分舱的目标生效泵数（引擎单舱封顶 1 台生效）。
const PUMPS_PER_ROOM: Dictionary = {"A": 1, "B": 1, "C": 1, "D": 1}
## 同层双泵：底层铺到 SPLIT_COLUMNS 列后在中轴旁立一道隔墙，分成两个水密分舱各装 1 台生效泵
## （引擎规则：单分舱限装 1 台生效泵，第 2 台会被建造校验直接拒绝）。
const SPLIT_DECK0: Dictionary = {"A": false, "B": false, "C": true, "D": true}
const SPLIT_COLUMNS: Dictionary = {"A": 99, "B": 99, "C": 12, "D": 12}
const TARGET_FRAMES: Dictionary = {"A": 0, "B": 2, "C": 3, "D": 3}
## 防撞箱（crate_1x1，2 废料）：紧邻舷窗 1 格内可抵消一次破窗瞬时灌水，抵消后消耗。
## B / C / D 每个舷窗保持 1 只并逐日补货（实测每窗旁只有 1 格地板可放；多放会挤占供电箱的合法格，
## 逼出“无电死泵”）；A（萌新）不知道这件道具所以不造。--crates=N 可给 A 覆盖。
const CRATE_PER_WINDOW: Dictionary = {"A": 0, "B": 1, "C": 1, "D": 1}
## 奉纳玉低于此值时白昼先祈愿，否则打捞（A = 萌新：每天点祈愿）。
const JADE_FLOOR: Dictionary = {"A": 99, "B": 2, "C": 3, "D": 2}

## 名作词条评分（“越小越好”的 stat 取负值；权重按单位数值的收益粗估）。
const LOWER_BETTER: Array[String] = [
	"leak_inflow_rate", "scrap_cost_mult", "hull_damage_taken_mult", "crew.reset_seconds", "power_surge_trip_chance",
]
const STAT_WEIGHT: Dictionary = {
	"hull_damage_evade_chance": 30.0, "hull_damage_taken_mult": 20.0, "leak_inflow_rate": 8.0,
	"power_trip_threshold_pct": 0.08, "crew.repair_speed": 6.0, "pump_efficiency": 6.0, "crew.bail_speed": 4.0,
	"dawn_drain_ratio": 4.0, "power_auto_reset_per_day": 1.5, "power_trip_delay_seconds": 0.15,
	"scrap_gain_mult": 5.0, "scrap_daily_bonus": 0.5, "scrap_cost_mult": 4.0, "crew.move_speed": 3.0,
	"hull_daily_first_damage_mult": 1.5, "weather_thunderstorm_weight_mult": 2.0,
}
## 流派偏好倍率（乘在对应 stat 权重上）。
const ARCH_BIAS: Dictionary = {
	"A": {},
	"B": {"crew.repair_speed": 3.0, "pump_efficiency": 3.0},
	"C": {"crew.repair_speed": 3.0, "pump_efficiency": 3.0},
	"D": {"hull_damage_evade_chance": 10.0, "hull_damage_taken_mult": 4.0, "leak_inflow_rate": 3.0},
}

var _args: Dictionary = {}
var _rec: Dictionary = {}
var _ev_mark: Dictionary = {}
var _wall_start_ms: int = 0
var _partial := false
var _failures: Array[String] = []
var _voyage_count := 0
var _gallery_paths: Array[String] = []
var _prof: Dictionary = {}
## 船长 Bot 的当前目标（kind / hazard / cell / room / path / stuck / idle），每夜清空。
var _capt: Dictionary = {}


func _ready() -> void:
	_wall_start_ms = Time.get_ticks_msec()
	_parse_args()
	EventBus.hazard_spawned.connect(_on_hazard_spawned)
	EventBus.hazard_resolved.connect(_on_hazard_resolved)
	EventBus.breaker_tripped.connect(_on_breaker_tripped)
	EventBus.scrap_changed.connect(_on_scrap_changed)
	EventBus.spirit_jade_changed.connect(_on_jade_changed)
	EventBus.event_option_resolved.connect(_on_option_resolved)
	EventBus.companion_recruited.connect(_on_companion_recruited)
	if bool(_args.get("probe", false)):
		_run_probe()
		for path: String in _gallery_paths:
			_remove_gallery(path)
		print("DIAG_DONE	" + JSON.stringify({"probe": true, "user_dir": OS.get_user_data_dir(),
			"elapsed_ms": Time.get_ticks_msec() - _wall_start_ms}))
		get_tree().quit(0)
		return
	var archs: Array = _list_arg("arch", ARCHS)
	var diffs: Array = _list_arg("diff", DIFFS)
	var seeds := maxi(int(str(_args.get("seeds", "5")).to_int()), 1)
	var days := maxi(int(str(_args.get("days", "18")).to_int()), 1)
	var seed_at := maxi(int(str(_args.get("seed-at", "0")).to_int()), 0)
	for arch_var: Variant in archs:
		for diff_var: Variant in diffs:
			for i: int in range(seed_at, seed_at + seeds):
				if Time.get_ticks_msec() - _wall_start_ms > WALL_CLOCK_LIMIT_MS:
					_partial = true
					break
				var rec: Dictionary = _run_voyage(String(arch_var), String(diff_var), SEED_BASE + i * SEED_STRIDE, days)
				print("DIAG_VOYAGE\t" + JSON.stringify(rec))
				_voyage_count += 1
	for path: String in _gallery_paths:
		_remove_gallery(path)
	print("DIAG_DONE\t" + JSON.stringify({
		"voyages": _voyage_count, "partial": _partial, "failures": _failures,
		"elapsed_ms": Time.get_ticks_msec() - _wall_start_ms, "user_dir": OS.get_user_data_dir(),
	}))
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _exit_tree() -> void:
	EventBus.hazard_spawned.disconnect(_on_hazard_spawned)
	EventBus.hazard_resolved.disconnect(_on_hazard_resolved)
	EventBus.breaker_tripped.disconnect(_on_breaker_tripped)
	EventBus.scrap_changed.disconnect(_on_scrap_changed)
	EventBus.spirit_jade_changed.disconnect(_on_jade_changed)
	EventBus.event_option_resolved.disconnect(_on_option_resolved)
	EventBus.companion_recruited.disconnect(_on_companion_recruited)


func _parse_args() -> void:
	for raw: String in OS.get_cmdline_user_args():
		if raw.begins_with("--"):
			var body := raw.substr(2)
			var eq := body.find("=")
			if eq >= 0:
				_args[body.substr(0, eq)] = body.substr(eq + 1)
			else:
				_args[body] = true


func _list_arg(key: String, allowed: Array) -> Array:
	var raw := str(_args.get(key, "all"))
	if raw == "all" or raw.is_empty():
		return allowed.duplicate()
	for item: Variant in allowed:
		if String(item) == raw:
			return [raw]
	_failures.append("unknown %s=%s" % [key, raw])
	return []


static func _r(value: float) -> float:
	return snappedf(value, 0.0001)


# —————————————————————— 探针：相机 / 外挂数值 ——————————————————————

func _run_probe() -> void:
	var g: Node = _spawn(String(CAPTAIN["A"]), "normal", SEED_BASE)
	var cam: CameraRig = g._camera
	var hull: Rect2 = cam.compute_hull_world_bounds()
	var stern: Rect2 = g.hull.call("get_hull_ornament_draw_rect", false)
	var bow: Rect2 = g.hull.call("get_hull_ornament_draw_rect", true)
	var over_l: float = hull.position.x - stern.position.x
	var over_r: float = bow.end.x - hull.end.x
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var out: Dictionary = {
		"user_dir": OS.get_user_data_dir(), "viewport": [vp_size.x, vp_size.y],
		"hull": [hull.position.x, hull.position.y, hull.size.x, hull.size.y],
		"over_l": over_l, "over_r": over_r, "keel_height": CabinEdgesView.KEEL_HEIGHT,
		"stern": [stern.position.x, stern.position.y, stern.size.x, stern.size.y],
		"bow": [bow.position.x, bow.position.y, bow.size.x, bow.size.y],
		"padding": float(cam.get_config().get("overview_padding_x", 0.0)),
		"start": {"scrap": g._economy.get_scrap(), "hull": g._hazards.get_hull(), "hull_max": g._hazards.get_hull_max(),
			"columns": g._ops.get_total_deck_columns(), "cells": g._get_deck_cell_count(),
			"compartments": g._flood.get_compartment_count(), "slots": g._crew.get_unlocked_crew_slots()},
		"frames": [],
	}
	for vp: Vector2 in [Vector2(768, 640), Vector2(1280, 720), Vector2(1920, 1080)]:
		for cells: int in [6, 10, 13, 14, 15, 16, 17, 18, 20, 24, 28, 32]:
			var w := float(cells) * 64.0
			var fr: Dictionary = cam.compute_safe_overview_frame(Rect2(0, 0, w, hull.size.y), vp)
			var z_hull: float = float(fr["zoom"])
			var vis := w + over_l + over_r
			var avail := vp.x - 16.0
			var z_new: float = z_hull if vis * z_hull <= avail else maxf(avail / vis, 0.55)
			(out.frames as Array).append({
				"vp": [vp.x, vp.y], "cells": cells, "z_now": _r(z_hull), "z_new": _r(z_new),
				"now_left": _r(vp.x * 0.5 - (w * 0.5 + over_l) * z_hull), "now_right": _r(vp.x * 0.5 + (w * 0.5 + over_r) * z_hull),
				"new_left": _r(vp.x * 0.5 - vis * 0.5 * z_new), "new_right": _r(vp.x * 0.5 + vis * 0.5 * z_new),
			})
	# 真实船体在默认视口下的实际取景
	cam.snap_to_target()
	out["default_zoom"] = _r(cam.zoom.x)
	out["default_position"] = [_r(cam.position.x), _r(cam.position.y)]
	print("DIAG_PROBE\t" + JSON.stringify(out))
	g.free()


# —————————————————————— 航程主循环 ——————————————————————

func _spawn(captain: String, diff: String, seed: int, full_slots := false) -> Node:
	var packed: PackedScene = load(SANDBOX_PATH)
	var g: Node = packed.instantiate()
	g.launch_seed = seed
	g.launch_captain_id = StringName(captain)
	g.launch_difficulty_id = diff
	g.artwork_gallery_path = _gallery_path(seed)
	add_child(g)
	g.set_auto_day_events_enabled(true)
	if full_slots:
		g._crew.unlock_all_slots()
	return g


func _gallery_path(seed: int) -> String:
	var path := OS.get_temp_dir().path_join("touhouark_diag_gallery_%d_%d.json" % [OS.get_process_id(), seed])
	if not _gallery_paths.has(path):
		_gallery_paths.append(path)
	return path


func _remove_gallery(path: String) -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _run_voyage(arch: String, diff: String, seed: int, days: int) -> Dictionary:
	var inject_slots := bool(FULL_SLOTS[arch]) and not _args.has("natural-slots")
	var g: Node = _spawn(String(CAPTAIN[arch]), diff, seed, inject_slots)
	var bailed := {"v": 0.0}
	g._player.water_bailed.connect(func(drop: float) -> void: bailed["v"] = float(bailed["v"]) + drop)
	_rec = {
		"arch": arch, "diff": diff, "seed": seed, "captain": CAPTAIN[arch],
		"slots_injected": inject_slots, "flex_signatures": _args.has("flex-signatures"), "partition_failed": false,
		"days": [], "recruits": [], "builds": [], "mounts": [], "events": [],
		"cur": {}, "phase": "day", "night": {}, "mods_min": {}, "mods_max": {},
	}
	var c: GameCycle = g._cycle
	var guard := 0
	var voyage_t0 := Time.get_ticks_msec()
	_drain_wonder(g)
	while g.voyage.run_state == "running" and c.day_index <= days and guard < days + 6 			and Time.get_ticks_msec() - voyage_t0 < VOYAGE_LIMIT_MS:
		guard += 1
		var t0 := Time.get_ticks_msec()
		_day_phase(g, arch)
		var ms_day := (Time.get_ticks_msec() - t0) / 1000
		if g.voyage.run_state != "running":
			break
		_night_phase(g, arch, bailed)
		bailed["v"] = 0.0
		if not _rec.days.is_empty():
			_rec.days[-1]["ms_day"] = ms_day
		if g.voyage.run_state == "victory":
			g.continue_endless()
	var rec: Dictionary = _rec
	rec.erase("cur")
	rec.erase("night")
	rec["end_day"] = c.day_index
	rec["end_phase"] = int(c.phase)
	rec["run_state"] = String(g.voyage.run_state)
	rec["end_reason"] = String(g.voyage.end_reason)
	rec["survived_days"] = int(g.voyage.survived_days)
	rec["truncated"] = Time.get_ticks_msec() - voyage_t0 >= VOYAGE_LIMIT_MS
	rec["wall_ms"] = Time.get_ticks_msec() - voyage_t0
	rec["final"] = _ship_snapshot(g)
	rec["final"]["scrap"] = g._economy.get_scrap()
	rec["final"]["jade"] = g._economy.get_spirit_jade()
	rec["final"]["hull"] = g._hazards.get_hull()
	rec["mods_min"] = _rec.mods_min
	rec["mods_max"] = _rec.mods_max
	rec["partition_failed"] = bool(_rec.get("partition_failed", false))
	if _rec.days.is_empty():
		_failures.append("no days recorded %s/%s/%d" % [arch, diff, seed])
	_rec = {}
	g.free()
	return rec


func _drain_wonder(g: Node) -> void:
	if g.get("_presentation_scheduled"):
		g.call("_deferred_present_wonder")
	var modal: Node = g.get("_artwork_modal")
	if modal != null and modal.is_open():
		modal.close_all()
	var ev: EventSystem = g._event_system
	if ev != null and ev.is_modal_open():
		ev.close_modal_without_option()


# —————————————————————— 白昼 ——————————————————————

func _day_phase(g: Node, arch: String) -> void:
	var econ: ScrapEconomy = g._economy
	var hz: HazardManager = g._hazards
	var day: Dictionary = {
		"day": g._cycle.day_index, "scrap0": econ.get_scrap(), "jade0": econ.get_spirit_jade(),
		"hull0": hz.get_hull(), "hull_max": hz.get_hull_max(), "ap_max": g.get_day_ap_max(),
		"scrap_flow": {}, "jade_flow": {}, "builds_today": 0, "events_today": 0, "prayers": 0, "salvages": 0,
	}
	_rec.days.append(day)
	_rec.cur = day
	_rec.phase = "day"
	_rec.night = {"spawned": 0, "breached": 0, "trips": 0}
	_drain_wonder(g)
	_resolve_open_event(g, arch)
	var index: int = g._cycle.day_index
	for _i: int in range(g.get_day_ap_max()):
		if g.voyage.run_state != "running" or g.get_day_ap_remaining() <= 0:
			break
		if _wants_pray(g, arch, index):
			if g.perform_day_prayer():
				day["prayers"] = int(day["prayers"]) + 1
				continue
		if g.perform_day_salvage():
			day["salvages"] = int(day["salvages"]) + 1
			_resolve_open_event(g, arch)
			_drain_wonder(g)
		elif g.perform_day_prayer():
			day["prayers"] = int(day["prayers"]) + 1
	_build(g, arch, day)
	# 白昼修船：留出储备后补满
	var reserve := int(SCRAP_RESERVE[arch])
	while hz.can_repair_hull(econ) and econ.get_scrap() - hz.get_hull_repair_cost() >= reserve:
		if not hz.repair_hull(econ):
			break
	_drain_wonder(g)
	day["scrap_mid"] = econ.get_scrap()
	day["jade_mid"] = econ.get_spirit_jade()
	day.merge(_ship_snapshot(g))


func _wants_pray(g: Node, arch: String, _day_index: int) -> bool:
	return g._economy.get_spirit_jade() < int(JADE_FLOOR[arch])


func _ship_snapshot(g: Node) -> Dictionary:
	var flood: FloodSystem = g._flood
	var decks := 0
	for deck in g._ops.get_decks():
		if not g._ops.get_built_columns(deck.index).is_empty():
			decks += 1
	return {
		"columns": g._ops.get_total_deck_columns(), "cells": g._get_deck_cell_count(), "decks": decks,
		"rooms": flood.get_compartment_count(), "pumps": flood.get_load_cells().size(),
		"sources": flood.get_sources().size(), "crew": 1 + g._crew.get_companion_count(),
		"slots": g._crew.get_unlocked_crew_slots(), "hull_max": g._hazards.get_hull_max(),
		"shortfall": (g._ops.physics.support_shortfall_floors as Array).size(),
	}


## 可选逐秒追踪（--trace）：输出水位 / 泵状态 / 跳闸 / 灾害数 / 船长位置与交互意图，用于核对船长 Bot 行为。
func _captain_trace(g: Node, hz: HazardManager, ticks: int) -> void:
	var p: Player = g._player
	var intent: Dictionary = p.resolve_interact_intent(hz)
	print("DIAG_TRACE	%d	%.1f	%.3f	%.1f	%s	%d	%d	%d	%s	%s	%s	%s	%s" % [
		int((_rec.cur as Dictionary).get("day", 0)), ticks / 10.0, g.water_ratio(), g._flood.get_max_level(),
		JSON.stringify(_pump_status(g)), 1 if g._flood.is_power_tripped() else 0, g._flood.get_fault_cells().size(),
		hz.get_active_count(), p.get_grid_cell(), str(intent.get("kind", &"none")), "M" if p._is_moving else "-",
		"B" if p._bailing else "-", "H" if p._interact_held else "-"])


## 可选微基准（--profile）：每 50 帧对同伴 AI 的几个子调用单独计时（微秒累计），定位每帧开销来源。
func _crew_profile(g: Node, dt: float) -> void:
	var crew: CrewSystem = g._crew
	var flood: FloodSystem = g._flood
	var t := Time.get_ticks_usec()
	crew._sync_all_pump_auras()
	_prof["sync_all_pump_auras"] = int(_prof.get("sync_all_pump_auras", 0)) + Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	crew.refresh_same_cell_slots()
	_prof["refresh_same_cell_slots"] = int(_prof.get("refresh_same_cell_slots", 0)) + Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	g._player.sync_crew_auras()
	_prof["player_sync_crew_auras"] = int(_prof.get("player_sync_crew_auras", 0)) + Time.get_ticks_usec() - t
	# 下面三项带副作用（多推一次移动 / 多派一次任务），只在 --profile 的一次性跑里用。
	t = Time.get_ticks_usec()
	crew._assign_tasks(false)
	_prof["assign_tasks"] = int(_prof.get("assign_tasks", 0)) + Time.get_ticks_usec() - t
	for comp: CrewSystem.CompanionState in crew.get_companions():
		t = Time.get_ticks_usec()
		crew._execute_companion(comp, dt)
		_prof["execute_companion"] = int(_prof.get("execute_companion", 0)) + Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		crew._sync_companion_pump_aura(comp)
		_prof["sync_companion_pump_aura"] = int(_prof.get("sync_companion_pump_aura", 0)) + Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		crew._is_task_invalid(comp)
		_prof["is_task_invalid"] = int(_prof.get("is_task_invalid", 0)) + Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		CrewTraits.work_rate(comp.trait_runtime, comp.cell, flood, &"repair", 1.0)
		_prof["work_rate"] = int(_prof.get("work_rate", 0)) + Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		CrewTraits.tick_streak(comp.trait_runtime, dt)
		_prof["tick_streak"] = int(_prof.get("tick_streak", 0)) + Time.get_ticks_usec() - t
	_prof["samples"] = int(_prof.get("samples", 0)) + 1


## 当前激活的羁绊 id（夜间口径）。
func _synergy_ids(g: Node) -> Array:
	var out: Array = []
	for badge: Dictionary in g._crew.synergies.badges:
		if bool(badge.get("active", false)):
			out.append(String(badge.get("id", "")))
	return out


## 抽水泵状态盘点（按已建成方块计，待机泵单列）。
func _pump_status(g: Node) -> Dictionary:
	var out := {"effective": 0, "standby": 0, "unpowered": 0, "overloaded": 0, "tripped": 0, "ok": 0}
	var flood: FloodSystem = g._flood
	for occupant: GridModel.Occupant in g._grid.get_all_occupants():
		if occupant.block_type != &"pump_1x1":
			continue
		var cell := occupant.origin
		if flood.is_pump_cell_redundant(cell):
			out["standby"] = int(out["standby"]) + 1
			continue
		if flood.is_pump_cell_effective(cell):
			out["effective"] = int(out["effective"]) + 1
		match flood.power_status(cell):
			"无电":
				out["unpowered"] = int(out["unpowered"]) + 1
			"超载":
				out["overloaded"] = int(out["overloaded"]) + 1
			"跳闸", "短路":
				out["tripped"] = int(out["tripped"]) + 1
			_:
				out["ok"] = int(out["ok"]) + 1
	return out


func _modifier_snapshot(g: Node) -> Dictionary:
	var f: FloodSystem = g._flood
	var hz: HazardManager = g._hazards
	var econ: ScrapEconomy = g._economy
	return {
		"leak": _r(f.get_effective_leak_inflow_rate()), "pump": _r(f.get_stat(&"pump_efficiency", 1.0)),
		"trip": _r(f.get_effective_power_trip_threshold_pct()), "evade": _r(hz.get_evade_chance()),
		"dmg": _r(hz.shared_eval(1.0, &"hull_damage_taken_mult")), "repair_s": _r(hz.get_repair_seconds()),
		"spawn_iv": _r(hz.get_spawn_interval()), "max_active": hz.get_max_active(),
		"dawn_drain": _r(f.dawn_drain_ratio()), "move": _r(f.get_stat(&"crew.move_speed", 1.0)),
		"repair_spd": _r(f.get_stat(&"crew.repair_speed", 1.0)), "bail_spd": _r(f.get_stat(&"crew.bail_speed", 1.0)),
		"reset_s": _r(f.get_stat(&"crew.reset_seconds", 1.0)), "scrap_gain": _r(econ.shared_eval(1.0, &"scrap_gain_mult")),
		"first_dmg": _r(hz.shared_eval(1.0, &"hull_daily_first_damage_mult")),
		"evade_bonus": _r(hz.shared_eval(0.0, &"hull_damage_evade_scrap_bonus")),
		"power_cap": _r(f.get_stat(&"power_capacity_bonus", 0.0)), "power_range": _r(f.get_stat(&"power_range_x_bonus", 0.0)),
		"scrap_cost": _r(econ.shared_eval(1.0, &"scrap_cost_mult")), "daily_bonus": _r(econ.shared_eval(0.0, &"scrap_daily_bonus")),
		"trip_delay": _r(f.get_stat(&"power_trip_delay_seconds", 0.0)), "auto_reset": _r(f.get_stat(&"power_auto_reset_per_day", 0.0)),
		"surge": _r(f.get_stat(&"power_surge_trip_chance", 0.0)),
	}


func _track_mods(mods: Dictionary) -> void:
	for key: Variant in mods.keys():
		var value := float(mods[key])
		var k := String(key)
		if not (_rec.mods_min as Dictionary).has(k) or value < float(_rec.mods_min[k]):
			_rec.mods_min[k] = value
		if not (_rec.mods_max as Dictionary).has(k) or value > float(_rec.mods_max[k]):
			_rec.mods_max[k] = value


# —————————————————————— 事件策略 ——————————————————————

func _resolve_open_event(g: Node, arch: String) -> void:
	var ev: EventSystem = g._event_system
	if not ev.is_modal_open():
		return
	var card: Dictionary = ev.get_active_card()
	var options: Array = card.get("options", []) as Array
	var chosen: StringName = &""
	var best := -INF
	for opt_var: Variant in options:
		if not (opt_var is Dictionary):
			continue
		var opt: Dictionary = opt_var as Dictionary
		if not bool(opt.get("unlocked", true)) or not bool(opt.get("visible", true)):
			continue
		var oid: StringName = StringName(str(opt.get("id", "")))
		if arch == "A":
			# 萌新白板：永远点第一个可选项，但不点带招募效果的选项。
			if not _has_effect(opt, "recruit_crew"):
				chosen = oid
				break
		var score := _option_score(g, arch, opt)
		if score > best:
			best = score
			chosen = oid
	if chosen == &"":
		ev.close_modal_without_option()
		return
	_ev_mark = {"g": g, "scrap": g._economy.get_scrap(), "jade": g._economy.get_spirit_jade(), "hull": g._hazards.get_hull()}
	var ok := ev.resolve_option(chosen)
	_ev_mark = {}
	if ok and not _rec.cur.is_empty():
		_rec.cur["events_today"] = int(_rec.cur.get("events_today", 0)) + 1
	if ev.is_modal_open():
		ev.close_modal_without_option()


func _option_score(g: Node, arch: String, opt: Dictionary) -> float:
	var s := 0.0
	var hull: int = g._hazards.get_hull()
	var wish: Array = WISHLIST[arch] as Array
	for eff_var: Variant in (opt.get("effects", []) as Array):
		if not (eff_var is Dictionary):
			continue
		var eff: Dictionary = eff_var as Dictionary
		var params: Dictionary = eff.get("params", {}) as Dictionary
		match str(eff.get("type", "")):
			"add_scrap":
				s += float(params.get("amount", 0))
			"add_spirit_jade":
				s += float(params.get("amount", 0)) * 6.0
			"modify_hull":
				var d := float(params.get("delta", 0))
				s += d * 10.0 if d > 0.0 else d * (12.0 if hull > 1 else 36.0)
			"recruit_crew":
				s += 25.0 if wish.has(str(params.get("card_id", ""))) else 2.0
			"add_temp_modifier":
				s += _modifier_score(String(params.get("stat_key", "")), String(params.get("op", "ADD")),
					float(params.get("value", 0.0)), float(params.get("duration_days", 1)))
			_:
				pass
	return s


func _modifier_score(stat_key: String, op: String, value: float, duration: float) -> float:
	var short := stat_key
	if short.begins_with("hazard."):
		short = short.substr(7)
	var benefit := -value if LOWER_BETTER.has(short) else value
	if op == "OVERRIDE":
		benefit = 0.0
	var weight: float = float(STAT_WEIGHT.get(short, 0.3))
	weight *= float((ARCH_BIAS.get(_rec.get("arch", "A"), {}) as Dictionary).get(short, 1.0))
	# leak_inflow_rate / pump_efficiency 以比例计，阈值类以百分点计
	if short == "leak_inflow_rate":
		weight = 40.0 * float((ARCH_BIAS.get(_rec.get("arch", "A"), {}) as Dictionary).get(short, 1.0))
	elif short == "pump_efficiency":
		weight = 25.0
	elif short == "repair_seconds":
		weight = -3.0
		benefit = value
	return benefit * weight * maxf(duration, 1.0)


# —————————————————————— 建造 Bot ——————————————————————

func _center_column(g: Node) -> float:
	var cols: Array[int] = g._ops.get_built_columns(0)
	if cols.is_empty():
		return 7.0
	return float(cols.front() + cols.back()) * 0.5


## deck_index 层内一块 w×h 的空地原点候选（自该层承重行向上 h 行），按离船中轴由近到远排序。
func _free_area_cells(g: Node, deck_index: int, w: int, h: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var deck: M2DeckOps.DeckInfo = null
	for d in g._ops.get_decks():
		if d.index == deck_index:
			deck = d
			break
	if deck == null:
		return out
	var center := _center_column(g)
	var scored: Array = []
	var player_cell: Vector2i = g._player.get_grid_cell()
	for x: int in range(1, g._grid.width - w):
		var ok := true
		for dy: int in range(h):
			for dx: int in range(w):
				var cell := Vector2i(x + dx, deck.floor_row - dy)
				if g._grid.get_cell_type(cell) != GridModel.CellType.FLOOR or g._grid.is_occupied(cell) or cell == player_cell:
					ok = false
		if ok:
			scored.append([absf(float(x) + float(w - 1) * 0.5 - center), x])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for entry: Array in scored:
		out.append(Vector2i(int(entry[1]), deck.floor_row))
		if h > 1:
			out.append(Vector2i(int(entry[1]), deck.window_row))
	return out


func _can_pay(g: Node, arch: String, cost: int, jade: int) -> bool:
	if g._economy.get_scrap() - cost < int(SCRAP_RESERVE[arch]):
		return false
	return jade <= 0 or g._economy.get_spirit_jade() - jade >= int(JADE_RESERVE[arch])


func _place(g: Node, block_id: String, cells: Array[Vector2i]) -> bool:
	var ctl: BuildController = g._controller
	var id := StringName(block_id)
	if not ctl.is_furniture_flag_unlocked(id) or not ctl.select_block(id):
		return false
	for cell: Vector2i in cells:
		if ctl.place_at(cell):
			(_rec.get("builds", []) as Array).append(block_id)
			if not _rec.cur.is_empty():
				_rec.cur["builds_today"] = int(_rec.cur.get("builds_today", 0)) + 1
			return true
	return false


func _step_recruit(g: Node, arch: String) -> bool:
	# 每次网格变更引擎会把恢复槽位清零，这里按流派假设重新解锁。
	if bool(_rec.get("slots_injected", false)):
		g._crew.unlock_all_slots()
	for id_var: Variant in (WISHLIST[arch] as Array):
		var id := String(id_var)
		if g._crew.has_recruited(id) or not g._crew.can_recruit_companion(StringName(id)):
			continue
		var cid := StringName("milestone_recruit_" + id)
		var ev: EventSystem = g._event_system
		if not ev.get_registry().has_card(cid):
			continue
		# 真实资格判定（min_day / min_deck_cells / 事件冷却），不绕过招募门槛。
		var today := int(ev._current_day)
		if not ev._is_card_eligible(ev.get_registry().get_card(cid), today, ev._build_eval_context(today, g.build_event_context())):
			continue
		var price := _recruit_price(ev, cid, id)
		if not _can_pay(g, arch, int(price["scrap"]), int(price["jade"])):
			continue
		var before: int = g._crew.get_companion_count()
		if not ev.is_modal_open():
			ev.trigger_card(cid, g.build_event_context())
		if not ev.is_modal_open():
			continue
		var chosen := &""
		for opt_var: Variant in (ev.get_active_card().get("options", []) as Array):
			var opt: Dictionary = opt_var as Dictionary
			if bool(opt.get("unlocked", true)) and _has_recruit_effect(opt, id):
				chosen = StringName(str(opt.get("id", "")))
				break
		if chosen == &"":
			ev.close_modal_without_option()
			continue
		_ev_mark = {"g": g, "scrap": g._economy.get_scrap(), "jade": g._economy.get_spirit_jade(), "hull": g._hazards.get_hull()}
		var ok := ev.resolve_option(chosen)
		_ev_mark = {}
		_drain_wonder(g)
		return ok and g._crew.get_companion_count() == before + 1
	return false


func _has_effect(opt: Dictionary, eff_type: String) -> bool:
	for eff_var: Variant in (opt.get("effects", []) as Array):
		if eff_var is Dictionary and str((eff_var as Dictionary).get("type", "")) == eff_type:
			return true
	return false


func _has_recruit_effect(opt: Dictionary, id: String) -> bool:
	for eff_var: Variant in (opt.get("effects", []) as Array):
		if eff_var is Dictionary and str((eff_var as Dictionary).get("type", "")) == "recruit_crew" \
				and str(((eff_var as Dictionary).get("params", {}) as Dictionary).get("card_id", "")) == id:
			return true
	return false


func _recruit_price(ev: EventSystem, cid: StringName, id: String) -> Dictionary:
	var price := {"scrap": 0, "jade": 0}
	for opt_var: Variant in (ev.get_registry().get_card(cid).get("options", []) as Array):
		var opt: Dictionary = opt_var as Dictionary
		if not _has_recruit_effect(opt, id):
			continue
		for eff_var: Variant in (opt.get("effects", []) as Array):
			var eff: Dictionary = eff_var as Dictionary
			var params: Dictionary = eff.get("params", {}) as Dictionary
			match str(eff.get("type", "")):
				"add_scrap":
					price["scrap"] = int(price["scrap"]) - mini(int(params.get("amount", 0)), 0)
				"add_spirit_jade":
					price["jade"] = int(price["jade"]) - mini(int(params.get("amount", 0)), 0)
		return price
	return price


func _step_signature(g: Node, arch: String) -> bool:
	for id_var: Variant in (SIGNATURE_PLAN[arch] as Array):
		var crew_id := String(id_var)
		if not g._crew.is_onboard(StringName(crew_id)):
			continue
		var block_id := String(SIGNATURE[crew_id])
		if g._crew.count_built_blocks(StringName(block_id)) > 0:
			continue
		var def: BlockDefinition = g._controller.definition_for(StringName(block_id))
		if def == null:
			continue
		var cost: int = g._economy.quote_build_cost(g._ops.get_furniture_cost(StringName(block_id)))
		var jade: int = g._controller.get_furniture_jade_cost(StringName(block_id))
		if not _can_pay(g, arch, cost, jade):
			continue
		if not _args.has("flex-signatures"):
			return _place(g, block_id, _free_area_cells(g, 0, def.size.x, def.size.y))
		for deck: M2DeckOps.DeckInfo in g._ops.get_decks():
			if _place(g, block_id, _free_area_cells(g, deck.index, def.size.x, def.size.y)):
				return true
	return false


## 泵格 (±3 列, ±1 行) 内是否已有电源（donation_box power_range_x=3 / power_range_y=1，data/m2_config.json）。
func _has_source_near(g: Node, cell: Vector2i) -> bool:
	for src: Variant in g._flood.get_sources().keys():
		var c: Vector2i = src
		if absi(c.x - cell.x) <= 3 and absi(c.y - cell.y) <= 1:
			return true
	return false


## 同层可放 donation_box 的空格：与 cell 切比雪夫距离 ≤3 列 ≤1 行（保证供电半径覆盖），近的优先。
func _power_box_cells(g: Node, cell: Vector2i) -> Array[Vector2i]:
	var deck: M2DeckOps.DeckInfo = g._ops.get_deck_at_row(cell.y)
	if deck == null:
		return []
	var player_cell: Vector2i = g._player.get_grid_cell()
	var scored: Array = []
	for y: int in [deck.floor_row, deck.window_row]:
		for x: int in range(cell.x - 3, cell.x + 4):
			var c := Vector2i(x, y)
			if c == cell or c == player_cell or not g._grid.is_in_bounds(c):
				continue
			if g._grid.is_occupied(c) or not g._ops.is_built_column_at(c):
				continue
			scored.append([absi(c.x - cell.x) + absi(c.y - cell.y), c.x, c.y])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a < b)
	var out: Array[Vector2i] = []
	for e: Array in scored:
		out.append(Vector2i(int(e[1]), int(e[2])))
	return out


## cell (±3 列, ±1 行) 内占用着防撞箱的格：供电箱急需位置时先拆箱腾位（退款 80%，次日可再补）。
func _crate_cells_near(g: Node, cell: Vector2i) -> Array[Vector2i]:
	var deck: M2DeckOps.DeckInfo = g._ops.get_deck_at_row(cell.y)
	if deck == null:
		return []
	var out: Array[Vector2i] = []
	for y: int in [deck.floor_row, deck.window_row]:
		for x: int in range(cell.x - 3, cell.x + 4):
			var c := Vector2i(x, y)
			if c == cell or not g._grid.is_in_bounds(c):
				continue
			for occupant: GridModel.Occupant in g._grid.get_occupants_at(c):
				if occupant.block_type == &"crate_1x1":
					out.append(c)
	return out


func _step_pump(g: Node, arch: String) -> bool:
	var flood: FloodSystem = g._flood
	var per_room := int(PUMPS_PER_ROOM[arch])
	var rooms: Array = flood.get_compartments()
	rooms.sort_custom(func(a: FloodSystem.Compartment, b: FloodSystem.Compartment) -> bool:
		return a.cells.size() > b.cells.size() if a.cells.size() != b.cells.size() else a.id < b.id)
	var pump_cost: int = g._economy.quote_build_cost(g._ops.get_furniture_cost(&"pump_1x1"))
	if not _can_pay(g, arch, pump_cost, 0):
		return false
	for room: FloodSystem.Compartment in rooms:
		if room.effective_pump_count >= per_room:
			continue
		var cells := _pump_cells_in(g, room)
		if cells.is_empty():
			continue
		# 先电后泵：选中格供电半径内没有电源时，先在同层近旁放赛钱箱，下一轮再放泵，
		# 避免造出永远“无电”的死泵占用该舱唯一的泵位。
		var fallback: Array[Vector2i] = []
		for cell: Vector2i in cells:
			if _has_source_near(g, cell):
				if _args.has("trace"):
					print("DIAG_PUMP	room %d cell %s has source" % [room.id, cell])
				return _place(g, "pump_1x1", [cell])
			if fallback.is_empty():
				fallback.append(cell)
			var box_cost: int = g._economy.quote_build_cost(g._ops.get_furniture_cost(&"donation_box_1x1"))
			if not _can_pay(g, arch, pump_cost + box_cost, 0):
				continue
			var box_cells := _power_box_cells(g, cell)
			if _args.has("trace"):
				print("DIAG_PUMP	room %d cell %s no source, box cells %s scrap %d canpay %s" % [room.id, cell, box_cells, g._economy.get_scrap(), _can_pay(g, arch, pump_cost + box_cost, 0)])
			if not box_cells.is_empty() and _place(g, "donation_box_1x1", box_cells):
				return true
			# 没有合法空格：多半是防撞箱占了地板，拆最近的一只腾位（下一轮再放箱 + 泵）。
			var crate_cells := _crate_cells_near(g, cell)
			if not crate_cells.is_empty() and g._controller._try_remove_m2(crate_cells[0]):
				if _args.has("trace"):
					print("DIAG_PUMP	removed crate at %s for power box" % crate_cells[0])
				return true
		return _place(g, "pump_1x1", fallback)
	return false


## 同层双泵：底层铺够列数后在中轴旁立一道隔墙，把底层分成两个水密分舱（隔墙不挡同伴通行）。
func _step_partition(g: Node, arch: String) -> bool:
	if not bool(SPLIT_DECK0[arch]) or bool(_rec.get("partition_done", false)):
		return false
	if g._ops.get_built_columns(0).size() < int(SPLIT_COLUMNS[arch]):
		return false
	var on_floor := 0
	for room: FloodSystem.Compartment in g._flood.get_compartments():
		var deck: M2DeckOps.DeckInfo = g._ops.get_deck_at_row(room.cells[0].y) if not room.cells.is_empty() else null
		if deck != null and deck.index == 0:
			on_floor += 1
	if on_floor != 1:
		_rec["partition_done"] = true
		return false
	var cost: int = g._economy.quote_build_cost(g._ops.get_cost_partition())
	if not _can_pay(g, arch, cost, 0):
		return false
	var deck0: M2DeckOps.DeckInfo = g._ops.get_decks()[0]
	var center := int(round(_center_column(g)))
	# 先试离中轴 3 列的缝（中轴附近通常已被专武 / 画架占用）。
	for offset: int in [3, -3, 4, -4, 2, -2, 5, -5, 1, -1, 0, 6, -6]:
		if g._controller._try_build_partition(Vector2i(center + offset, deck0.floor_row)):
			_rec["partition_done"] = true
			(_rec.get("builds", []) as Array).append("partition")
			if not _rec.cur.is_empty():
				_rec.cur["builds_today"] = int(_rec.cur.get("builds_today", 0)) + 1
			return true
	_rec["partition_done"] = true
	_rec["partition_failed"] = true
	return false


## 某分舱所在层的空格中属于该分舱的 1×1 候选格。
func _pump_cells_in(g: Node, room: FloodSystem.Compartment) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if room.cells.is_empty():
		return out
	var deck: M2DeckOps.DeckInfo = g._ops.get_deck_at_row(room.cells[0].y)
	if deck == null:
		return out
	for cell: Vector2i in _free_area_cells(g, deck.index, 1, 1):
		var comp: FloodSystem.Compartment = g._flood.get_compartment_at(cell)
		if comp != null and comp.id == room.id:
			out.append(cell)
	return out


func _repair_hull(g: Node, arch: String) -> bool:
	var hz: HazardManager = g._hazards
	var econ: ScrapEconomy = g._economy
	if hz.can_repair_hull(econ) and econ.get_scrap() - hz.get_hull_repair_cost() >= int(SCRAP_RESERVE[arch]):
		return hz.repair_hull(econ)
	return false


func _step_power(g: Node, arch: String) -> bool:
	var flood: FloodSystem = g._flood
	for cell: Vector2i in flood.get_load_cells():
		if flood.is_pump_cell_redundant(cell):
			continue
		var status := flood.power_status(cell)
		if status != "无电" and status != "超载":
			continue
		var cost: int = g._economy.quote_build_cost(g._ops.get_furniture_cost(&"donation_box_1x1"))
		if not _can_pay(g, arch, cost, 0):
			return false
		var candidates: Array[Vector2i] = _power_box_cells(g, cell)
		if not candidates.is_empty():
			return _place(g, "donation_box_1x1", candidates)
		var crate_cells := _crate_cells_near(g, cell)
		if not crate_cells.is_empty() and g._controller._try_remove_m2(crate_cells[0]):
			return true
	return false


func _step_expand(g: Node, arch: String) -> bool:
	if g._ops.get_total_deck_columns() >= _a_column_cap(arch, int(TARGET_COLUMNS[arch])) \
			or g._ops.get_built_columns(0).size() >= _a_column_cap(arch, int(BASE_COLUMNS[arch])):
		return false
	var cells: Array[Vector2i] = g._ops.get_expandable_cells()
	if cells.is_empty():
		return false
	var center := _center_column(g)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return absf(a.x - center) < absf(b.x - center) if absf(a.x - center) != absf(b.x - center) else a.x < b.x)
	var cell := cells[0]
	var cost: int = g._economy.quote_build_cost(g._ops.get_cost_expand(cell.x))
	if not _can_pay(g, arch, cost + 6, 0):
		return false
	if g._controller._try_expand_deck(cell):
		(_rec.get("builds", []) as Array).append("expand")
		if not _rec.cur.is_empty():
			_rec.cur["builds_today"] = int(_rec.cur.get("builds_today", 0)) + 1
		return true
	return false


## 有上层却没有任何梯子时补一架（同伴与船长都靠它上下）。
func _step_ladder(g: Node, arch: String) -> bool:
	if _upper_count(g) <= 0 or not g._ops.get_ladder_rows().is_empty():
		return false
	var cells: Array[Vector2i] = g._ops.get_buildable_ladder_cells()
	if cells.is_empty():
		return false
	var cost: int = g._economy.quote_build_cost(g._ops.get_cost_ladder())
	if not _can_pay(g, arch, cost, 0):
		return false
	if g._controller._try_build_ladder(cells[0]):
		(_rec.get("builds", []) as Array).append("ladder")
		if not _rec.cur.is_empty():
			_rec.cur["builds_today"] = int(_rec.cur.get("builds_today", 0)) + 1
		return true
	return false


func _upper_count(g: Node) -> int:
	var total := 0
	for deck in g._ops.get_decks():
		if deck.index >= 1:
			total += g._ops.get_built_columns(deck.index).size()
	return total


func _step_upper(g: Node, arch: String) -> bool:
	if _upper_count(g) >= int(TARGET_UPPER[arch]) or g._ops.get_built_columns(0).size() < int(BASE_COLUMNS[arch]):
		return false
	var cells: Array[Vector2i] = g._ops.get_buildable_upper_cells()
	if cells.is_empty():
		return false
	var center := _center_column(g)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return absf(a.x - center) < absf(b.x - center) if absf(a.x - center) != absf(b.x - center) else (a.y < b.y if a.y != b.y else a.x < b.x))
	var cell := cells[0]
	var deck: M2DeckOps.DeckInfo = g._ops.get_deck_at_row(cell.y)
	var cost: int = g._economy.quote_build_cost(g._ops.get_cost_upper(deck.index, cell.x))
	if not _can_pay(g, arch, cost + 8, 0):
		return false
	if g._controller._try_build_upper_deck(cell):
		(_rec.get("builds", []) as Array).append("upper")
		if not _rec.cur.is_empty():
			_rec.cur["builds_today"] = int(_rec.cur.get("builds_today", 0)) + 1
		return true
	return false


## 第 3 层起需要承重柱；A（萌新）不看结构警告，其余流派见欠支即补柱。
## 第 3 层起需要承重柱；A（萌新）不看结构警告，其余流派见欠支即补柱。
## 欠支楼层 f 要求“正下方一层”的支撑总值 ≥ f 层列数，所以柱子必须落在 f-1 层。
func _step_pillar(g: Node, arch: String) -> bool:
	if arch == "A":
		return false
	var physics: ShipPhysics = g._ops.physics
	if physics == null or not physics.has_structural_shortfall():
		return false
	var cost: int = g._economy.quote_build_cost(g._ops.get_furniture_cost(&"keel_pillar_1x2"))
	if not _can_pay(g, arch, cost, 0):
		return false
	for floor_index: int in physics.get_structural_shortfall_floors():
		var cells := _free_area_cells(g, floor_index - 1, 1, 2)
		if not cells.is_empty() and _place(g, "keel_pillar_1x2", cells):
			return true
	return false


func _art_score(card: Dictionary, arch: String) -> float:
	var s := 0.0
	for mod_var: Variant in (card.get("modifiers", []) as Array):
		if not (mod_var is Dictionary):
			continue
		var mod: Dictionary = mod_var as Dictionary
		var stat := String(mod.get("stat_key", ""))
		if stat.begins_with("hazard."):
			stat = stat.substr(7)
		var value := float(mod.get("value", 0.0))
		var benefit := -value if LOWER_BETTER.has(stat) else value
		s += benefit * float(STAT_WEIGHT.get(stat, 0.3)) * float((ARCH_BIAS[arch] as Dictionary).get(stat, 1.0))
	return s


func _step_frames(g: Node, arch: String) -> bool:
	if int(TARGET_FRAMES[arch]) <= 0:
		return false
	var owned: Array[StringName] = g._artworks.get_owned_ids()
	if owned.is_empty():
		return false
	var frames := 0
	for occupant: GridModel.Occupant in g._grid.get_all_occupants():
		if g._artworks.is_art_frame(occupant.id):
			frames += 1
	if frames >= int(TARGET_FRAMES[arch]):
		return false
	var cost: int = g._economy.quote_build_cost(g._ops.get_furniture_cost(&"art_frame_2x1"))
	if not _can_pay(g, arch, cost, 0):
		return false
	return _place(g, "art_frame_2x1", _free_area_cells(g, 0, 2, 1))


func _step_mount(g: Node, arch: String) -> bool:
	var owned: Array[StringName] = g._artworks.get_owned_ids()
	if owned.is_empty():
		return false
	var cards: Array = []
	for id in owned:
		cards.append(g._art_registry.get_card(id))
	cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := _art_score(a, arch)
		var sb := _art_score(b, arch)
		return sa > sb if sa != sb else String(a.get("id", "")) < String(b.get("id", "")))
	var frame_ids: Array[int] = []
	for occupant: GridModel.Occupant in g._grid.get_all_occupants():
		if g._artworks.is_art_frame(occupant.id):
			frame_ids.append(occupant.id)
	frame_ids.sort()
	var did := false
	for i: int in range(mini(frame_ids.size(), cards.size())):
		var want: StringName = StringName(str(cards[i].get("id", "")))
		var frame: int = frame_ids[i]
		if g._artworks.get_mounted_artwork(frame) == want:
			continue
		var holder: int = g._artworks.get_artwork_holder(want)
		if holder != GridModel.NO_OCCUPANT:
			g._artworks.try_unmount(holder)
		var result: Dictionary = g._artworks.try_mount(frame, want)
		if bool(result.get("ok", false)):
			(_rec.get("mounts", []) as Array).append(String(want))
			did = true
	return did


## --cols=N：仅对 A 生效的列数上限覆盖（对照实验：“萌新不急着扩建”）。
func _a_column_cap(arch: String, default_value: int) -> int:
	if arch == "A" and _args.has("cols"):
		return maxi(int(str(_args["cols"]).to_int()), 1)
	return default_value


## 每个舷窗保持的防撞箱数（--crates=N 仅覆盖 A）。
func _crate_target(arch: String) -> int:
	if arch == "A" and _args.has("crates"):
		return maxi(int(str(_args["crates"]).to_int()), 0)
	return int(CRATE_PER_WINDOW[arch])


## 舷窗 1 格（切比雪夫距离）内的防撞箱数量。
func _crate_count(g: Node, window: Vector2i) -> int:
	var total := 0
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			for occupant: GridModel.Occupant in g._grid.get_occupants_at(window + Vector2i(dx, dy)):
				if occupant.block_type == &"crate_1x1":
					total += 1
	return total


## 舷窗旁可放防撞箱的空格：只取已建列；先下层格（防撞箱是 floor_solid 层，只能落在承重格），
## 再按离舷窗近到远。实测每个舷窗旁只有端部一列能放，所以每个舷窗实际最多 1~2 只。
func _crate_cells(g: Node, window: Vector2i) -> Array[Vector2i]:
	var scored: Array = []
	var player_cell: Vector2i = g._player.get_grid_cell()
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var cell := window + Vector2i(dx, dy)
			if not g._grid.is_in_bounds(cell) or cell == player_cell:
				continue
			if g._grid.is_occupied(cell) or not g._ops.is_built_column_at(cell):
				continue
			var deck: M2DeckOps.DeckInfo = g._ops.get_deck_at_row(cell.y)
			if deck == null or cell.y < deck.window_row or cell.y > deck.floor_row:
				continue
			scored.append([0 if cell.y == deck.floor_row else 1, absi(dx) + absi(dy), cell.x, cell.y])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		return a < b)
	var out: Array[Vector2i] = []
	for entry: Array in scored:
		out.append(Vector2i(int(entry[2]), int(entry[3])))
	return out


## 防撞箱补货：某个舷窗旁的箱子数不足目标就补 1 只（被浪打掉后白昼再补）。
func _step_crates(g: Node, arch: String) -> bool:
	var want := _crate_target(arch)
	if want <= 0:
		return false
	var cost: int = g._economy.quote_build_cost(g._ops.get_furniture_cost(&"crate_1x1"))
	if not _can_pay(g, arch, cost, 0):
		return false
	for window: Vector2i in g._hazards.get_window_cells():
		if _crate_count(g, window) >= want:
			continue
		var cells := _crate_cells(g, window)
		if _args.has("trace"):
			print("DIAG_CRATE\twindow %s have %d want %d cells %s" % [window, _crate_count(g, window), want, cells])
		if cells.is_empty():
			continue
		if _place(g, "crate_1x1", cells):
			return true
	return false


func _build(g: Node, arch: String, _day: Dictionary) -> void:
	var ctl: BuildController = g._controller
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	# 第一轮：保命件（每舱一泵 + 供电）与补船体交替，修船优先于一切扩展类建造。
	for _round: int in range(MAX_BUILD_ROUNDS):
		var did := false
		for step: Callable in [
			func() -> bool: return _step_pump(g, arch),
			func() -> bool: return _step_power(g, arch),
			func() -> bool: return _repair_hull(g, arch),
		]:
			if step.call():
				did = true
		if not did:
			break
	# 第二轮：招募 → 专武 → 同层双泵 → 扩建 → 上层 → 梯子 → 承重柱 → 画架挂画。
	var steps: Array[Callable] = [
		func() -> bool: return _step_recruit(g, arch),
		func() -> bool: return _step_signature(g, arch),
		func() -> bool: return _step_partition(g, arch),
		func() -> bool: return _step_expand(g, arch),
		func() -> bool: return _step_upper(g, arch),
		func() -> bool: return _step_ladder(g, arch),
		func() -> bool: return _step_pillar(g, arch),
		func() -> bool: return _step_frames(g, arch),
		func() -> bool: return _step_mount(g, arch),
		# 防撞箱放最后：舷窗会随扩建外推，先扩完再贴着最终窗位摆箱。
		func() -> bool: return _step_crates(g, arch),
	]
	for _round: int in range(MAX_BUILD_ROUNDS):
		var did := false
		for step: Callable in steps:
			if step.call():
				did = true
		if not did:
			break


# —————————————————————— 夜间 ——————————————————————

func _night_phase(g: Node, arch: String, bailed: Dictionary) -> void:
	var day: Dictionary = _rec.cur
	var hz: HazardManager = g._hazards
	var c: GameCycle = g._cycle
	_rec.phase = "night"
	_capt = {}
	day["mods"] = _modifier_snapshot(g)
	_track_mods(day["mods"])
	if g.voyage.run_state != "running":
		return
	c.force_next_phase()
	if g.voyage.run_state != "running" or c.phase != GameCycle.Phase.NIGHT:
		return
	day["weather"] = String(g._weather.get_active_card_id())
	day["night_mods"] = _modifier_snapshot(g)
	day["synergies"] = _synergy_ids(g)
	day["pumps_night0"] = _pump_status(g)
	if _args.has("trace"):
		var crates: Array = []
		for occupant: GridModel.Occupant in g._grid.get_all_occupants():
			if occupant.block_type == &"crate_1x1":
				crates.append(str(occupant.origin))
		print("DIAG_NIGHT	day %d windows %s crates %s" % [int(day.get("day", 0)), str(g._hazards.get_window_cells()), str(crates)])
	var dt := maxf(float(str(_args.get("dt", "0.1")).to_float()), 0.02)
	var peak := 0.0
	var peak_level := 0.0
	var peak_cap := 0.0
	var cap_sec := 0.0
	var ticks := 0
	var prof := {"crew": 0, "flood": 0, "voyage": 0, "weather": 0, "cycle": 0, "hazards": 0, "captain": 0}
	while c.phase == GameCycle.Phase.NIGHT and g.voyage.run_state == "running" and ticks < MAX_NIGHT_TICKS:
		ticks += 1
		# 与 m2_sandbox._process 同序：船员 → 积水 → 倾覆计时 → 天气
		var t0 := Time.get_ticks_msec()
		g._crew.advance(dt)
		prof["crew"] += Time.get_ticks_msec() - t0
		t0 = Time.get_ticks_msec()
		var lvl_before: float = g._flood.get_max_level()
		g._flood.advance(dt)
		prof["flood"] += Time.get_ticks_msec() - t0
		if _args.has("trace") and g._flood.get_max_level() - lvl_before > 5.0:
			var cells: Array = []
			for hazard: Interactable in hz.get_active_hazards():
				if is_instance_valid(hazard):
					cells.append("%s@%s" % [hazard.get_kind(), hazard.get_cell()])
			print("DIAG_SURGE	t %.1f level %.1f -> %.1f hazards %s" % [ticks * dt, lvl_before, g._flood.get_max_level(), str(cells)])
		t0 = Time.get_ticks_msec()
		if g._cycle.phase != GameCycle.Phase.SUMMARY and g.voyage.tick(g.water_ratio(), dt):
			g._finish("game_over", "capsized")
			break
		if c.phase == GameCycle.Phase.NIGHT:
			g._weather.tick(dt)
		prof["voyage"] += Time.get_ticks_msec() - t0
		t0 = Time.get_ticks_msec()
		c.advance(dt)
		if c.phase != GameCycle.Phase.NIGHT or g.voyage.run_state != "running":
			break
		prof["cycle"] += Time.get_ticks_msec() - t0
		t0 = Time.get_ticks_msec()
		hz.advance(dt)
		if g.voyage.run_state != "running":
			break
		prof["hazards"] += Time.get_ticks_msec() - t0
		t0 = Time.get_ticks_msec()
		_captain_frame(g, dt)
		prof["captain"] += Time.get_ticks_msec() - t0
		if _args.has("profile") and ticks % 50 == 0:
			_crew_profile(g, dt)
		if _args.has("trace") and ticks % 10 == 0:
			_captain_trace(g, hz, ticks)
		peak = maxf(peak, g.water_ratio())
		peak_level = maxf(peak_level, g._flood.get_max_level())
		peak_cap = maxf(peak_cap, g.voyage.capsize_timer)
		if g.voyage.capsize_timer > 0.0:
			cap_sec += dt
	var comp_repairs := 0
	var comp_resets := 0
	for card_id: Variant in g._crew.get_all_night_contributions().keys():
		var entry: Dictionary = g._crew.get_night_contribution(StringName(str(card_id)))
		comp_repairs += int(entry.get("repairs_completed", 0))
		comp_resets += int(entry.get("breakers_reset", 0))
	var stats: Dictionary = g.feedback.export_stats()
	var night: Dictionary = _rec.night
	day.merge({
		"spawned": int(night.get("spawned", 0)), "breached": int(night.get("breached", 0)),
		"repairs": hz.get_repairs(), "companion_repairs": comp_repairs,
		"resets": int(stats.get("resets", 0)), "companion_resets": comp_resets,
		"trips": int(night.get("trips", 0)), "bailed": _r(float(stats.get("bailed", 0.0))), "captain_bail": _r(float(bailed["v"])),
		"peak_water": _r(peak), "peak_level": _r(peak_level), "peak_capsize": _r(peak_cap), "capsize_sec": _r(cap_sec),
		"night_ticks": ticks, "dawn_damage": g.get_dawn_flood_actual_damage(),
		"ms_night": prof,
		"active_hazards_end": hz.get_active_count(),
	})
	if c.phase == GameCycle.Phase.SUMMARY and c.is_running:
		c.force_next_phase()
	if _args.has("profile"):
		print("DIAG_PROFILE	" + JSON.stringify({"day": int(day.get("day", 0)), "crew": 1 + g._crew.get_companion_count(), "ms_night": prof, "sub": _prof}))
		_prof = {}
	day["pumps_end"] = _pump_status(g)
	day["scrap1"] = g._economy.get_scrap()
	day["jade1"] = g._economy.get_spirit_jade()
	day["hull1"] = hz.get_hull()
	day.merge(_ship_snapshot(g))


func _claimed_hazard(g: Node, hazard: Interactable) -> bool:
	for comp in g._crew.get_companions():
		if comp.task_kind == CrewSystem.ACTION_REPAIR and comp.target_hazard == hazard:
			return true
	return false


func _claimed_breaker(g: Node, _fault: Vector2i) -> bool:
	for comp: CrewSystem.CompanionState in g._crew.get_companions():
		if comp.task_kind == CrewSystem.ACTION_BREAKER:
			return true
	return false


## 船长 Bot 的单帧：只决定“去哪、何时按住 E”，执行全部走真实移动与交互函数。
## 目标一旦选定就坚持到完成（修完 / 合闸 / 目标消失 / 卡住 1.5 s），不在两个灾害之间来回抖动；
## 只在“意图与当前目标同类”或“没有目标”时按住 E，赶路途中不顺手舀水。
func _captain_frame(g: Node, dt: float) -> void:
	var p: Player = g._player
	if not p.is_active() or dt <= 0.0:
		return
	p.portal_cooldown = maxf(p.portal_cooldown - dt, 0.0)
	CrewTraits.tick_streak(p.form_traits, dt)
	if p._is_falling:
		p._advance_falling(dt)
	else:
		if not p._is_moving:
			_captain_follow(g, p, dt)
		p._advance_movement(dt)
	var intent: Dictionary = p.resolve_interact_intent(g._hazards)
	var kind := str(intent.get("kind", "none"))
	var want := str(_capt.get("kind", ""))
	var hold := false
	if kind == "breaker":
		hold = want != "hazard" or p._is_moving
	elif kind == "hazard":
		hold = want != "breaker"
	elif kind == "bail":
		hold = want == "" or want == "bail"
	if hold and not p.is_crew_slip_stunned():
		p.hold_interact(dt)
		_capt["idle"] = 0.0
	else:
		p._interact_held = false
		p._bailing = false
		g._flood.release_breaker_reset()
		if not _capt.is_empty() and not p._is_moving:
			_capt["idle"] = float(_capt.get("idle", 0.0)) + dt
			if float(_capt["idle"]) > 1.2:
				_capt = {}


## 船长停下时调用：校验并沿用当前目标，必要时重新选目标；沿路径走一步。
func _captain_follow(g: Node, p: Player, dt: float) -> void:
	var hz: HazardManager = g._hazards
	var flood: FloodSystem = g._flood
	var from: Vector2i = p.get_grid_cell()
	var want := str(_capt.get("kind", ""))
	# 跳闸且没有同伴在处理：无论当前在做什么，都优先去合闸。
	var breaker_first := flood.is_power_tripped() and not _claimed_breaker(g, from)
	var valid := false
	match want:
		"breaker":
			valid = breaker_first
		"hazard":
			var h: Interactable = _capt.get("hazard")
			valid = h != null and is_instance_valid(h) and not h.is_resolved() and not breaker_first
		"bail":
			# 舀水是最低优先级：一旦出现无人认领的灾害或跳闸就立刻放下水瓢。
			var room: FloodSystem.Compartment = flood.get_compartment_by_id(int(_capt.get("room", -1)))
			valid = room != null and room.level >= 12.0 and not breaker_first and not _has_unclaimed_hazard(g)
	if not valid:
		_captain_pick(g, p, from)
		if _capt.is_empty():
			return
	var path: Array = _capt.get("path", [])
	if path.size() < 2:
		return
	var next: Vector2i = path[1]
	p._begin_step_to(next, p._is_climb_step(from, next))
	path.pop_front()
	_capt["path"] = path
	if p._is_moving:
		_capt["stuck"] = 0.0
	else:
		_capt["stuck"] = float(_capt.get("stuck", 0.0)) + dt
		if float(_capt["stuck"]) > 1.5:
			_capt = {}


func _has_unclaimed_hazard(g: Node) -> bool:
	for hazard: Interactable in g._hazards.get_active_hazards():
		if is_instance_valid(hazard) and not hazard.is_resolved() and not _claimed_hazard(g, hazard):
			return true
	return false


## 选目标：跳闸（且没有同伴在处理）> 最紧迫的无人认领灾害 > 最湿舱舀水。
func _captain_pick(g: Node, p: Player, from: Vector2i) -> void:
	var hz: HazardManager = g._hazards
	var flood: FloodSystem = g._flood
	_capt = {}
	if flood.is_power_tripped():
		for fault: Vector2i in flood.get_fault_cells():
			if _claimed_breaker(g, fault):
				continue
			var path: Array[Vector2i] = CrewNavigator.find_path_to_any(g._grid, g._ops, from,
				CrewNavigator.get_interaction_stand_cells(g._grid, g._ops, fault))
			if path.size() >= 1:
				_capt = {"kind": "breaker", "cell": fault, "path": path, "stuck": 0.0, "idle": 0.0}
				return
	var breach := hz.get_breach_seconds()
	var best_key := INF
	var best_hazard: Interactable = null
	var best_path: Array[Vector2i] = []
	for hazard: Interactable in hz.get_active_hazards():
		if not is_instance_valid(hazard) or hazard.is_resolved() or _claimed_hazard(g, hazard):
			continue
		var path: Array[Vector2i] = CrewNavigator.find_path_to_any(g._grid, g._ops, from,
			CrewNavigator.get_interaction_stand_cells(g._grid, g._ops, hazard.get_cell()))
		if path.is_empty():
			continue
		var age: float = float(hz._ages.get(hazard.get_instance_id(), 0.0))
		var key := maxf(breach - age, 0.0) + float(path.size() - 1) * 0.3
		if key < best_key:
			best_key = key
			best_hazard = hazard
			best_path = path
	if best_hazard != null:
		_capt = {"kind": "hazard", "hazard": best_hazard, "path": best_path, "stuck": 0.0, "idle": 0.0}
		return
	var room: FloodSystem.Compartment = null
	for candidate: FloodSystem.Compartment in flood.get_compartments():
		if candidate.level >= 12.0 and (room == null or candidate.level > room.level):
			room = candidate
	if room != null:
		var cells: Array[Vector2i] = []
		for cell: Vector2i in room.cells:
			if CrewNavigator.can_stand(g._grid, g._ops, cell):
				cells.append(cell)
		var path: Array[Vector2i] = CrewNavigator.find_path_to_any(g._grid, g._ops, from, cells)
		if path.size() >= 1:
			_capt = {"kind": "bail", "room": room.id, "path": path, "stuck": 0.0, "idle": 0.0}


# —————————————————————— 信号累计 ——————————————————————

func _on_hazard_spawned(_kind: StringName, _cell: Vector2i) -> void:
	if _rec.has("night"):
		_rec.night["spawned"] = int(_rec.night.get("spawned", 0)) + 1


func _on_hazard_resolved(_kind: StringName, _cell: Vector2i, outcome: StringName) -> void:
	if _rec.has("night") and outcome == &"breached":
		_rec.night["breached"] = int(_rec.night.get("breached", 0)) + 1


func _on_breaker_tripped() -> void:
	if _rec.has("night"):
		_rec.night["trips"] = int(_rec.night.get("trips", 0)) + 1


func _on_scrap_changed(_current: int, delta: int, reason: StringName) -> void:
	if _rec.is_empty() or not _rec.has("cur"):
		return
	var flow: Dictionary = _rec.cur.get("scrap_flow", {}) as Dictionary
	flow[String(reason)] = int(flow.get(String(reason), 0)) + delta
	_rec.cur["scrap_flow"] = flow


func _on_jade_changed(_current: int, delta: int, reason: StringName) -> void:
	if _rec.is_empty() or not _rec.has("cur"):
		return
	var flow: Dictionary = _rec.cur.get("jade_flow", {}) as Dictionary
	flow[String(reason)] = int(flow.get(String(reason), 0)) + delta
	_rec.cur["jade_flow"] = flow


func _on_option_resolved(event_id: StringName, _option_id: StringName, card: Dictionary) -> void:
	if _rec.is_empty() or _ev_mark.is_empty():
		return
	var g: Node = _ev_mark.get("g")
	if g == null:
		return
	(_rec.get("events", []) as Array).append({
		"day": int(_rec.cur.get("day", 0)), "id": String(event_id), "pool": str(card.get("pool", "")),
		"scrap": g._economy.get_scrap() - int(_ev_mark.scrap), "jade": g._economy.get_spirit_jade() - int(_ev_mark.jade),
		"hull": g._hazards.get_hull() - int(_ev_mark.hull),
	})


func _on_companion_recruited(card_id: StringName, _display_name: String) -> void:
	if not _rec.is_empty():
		(_rec.get("recruits", []) as Array).append(String(card_id))
