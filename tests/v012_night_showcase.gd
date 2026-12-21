extends Node
## v0.1.2 任务 E：华丽家具满配夜战对照截图（独立测试场景，不污染正式菜单与 Git 仓库）。
## 运行（需图形窗口，不能 --headless）：
##   Godot_v4.7.2-stable_win64_console.exe --path E:\TouhouArk res://tests/v012_night_showcase.tscn
## 导出目录：E:\TouhouArk_v012_shots\（仓库外）

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const SHOT_DIR: String = "E:/TouhouArk_v012_shots"
const MOUNT_ART: StringName = &"art_the_milkmaid"

var _game: Node
var _ctl: BuildController
var _crew: CrewSystem
var _ops: M2DeckOps
var _grid: GridModel
var _flood: FloodSystem
var _hazards: HazardManager
var _econ: ScrapEconomy
var _cycle: GameCycle
var _view: GridView
var _art: ArtworkSystem
var _placed: Dictionary = {}


func _ready() -> void:
	call_deferred("_run")


func _log(msg: String) -> void:
	print("[SHOWCASE] " + msg)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	for f: String in ["01_day_full.png", "02_night_full_mix_on.png", "03_night_full_mix_off.png", "04_night_flood_repair.png", "05_night_tripped.png"]:
		DirAccess.remove_absolute(SHOT_DIR + "/" + f)
	_game = SANDBOX.instantiate()
	var base: String = OS.get_temp_dir().path_join("touhouark_v012_showcase_%d" % OS.get_process_id())
	_game.formal_save_path = base + ".json"
	_game.artwork_gallery_path = base + "_gallery.json"
	_game.launch_seed = 12012
	_game.set_auto_day_events_enabled(false)
	add_child(_game)
	await get_tree().process_frame
	await get_tree().process_frame
	_ctl = _game.get("_controller") as BuildController
	_crew = _game.get("_crew") as CrewSystem
	_ops = _game.get("_ops") as M2DeckOps
	_grid = _game.get("_grid") as GridModel
	_flood = _game.get("_flood") as FloodSystem
	_hazards = _game.get("_hazards") as HazardManager
	_econ = _game.get("_economy") as ScrapEconomy
	_cycle = _game.get("_cycle") as GameCycle
	_view = _game.get("_view") as GridView
	_art = _game.get("_artworks") as ArtworkSystem
	if _game.get("debug_panel") != null:
		var dbg: Node = _game.get("debug_panel") as Node
		if dbg is CanvasItem:
			(dbg as CanvasItem).visible = false
	_econ.add_scrap(6000, ScrapEconomy.REASON_EVENT)
	_econ.add_spirit_jade(80, ScrapEconomy.REASON_EVENT)
	_crew.unlock_all_slots()
	for id: StringName in [&"cirno", &"flandre", &"patchouli", &"meiling", &"nitori"]:
		var ok: bool = _crew.recruit_companion(id)
		_log("recruit %s = %s" % [str(id), str(ok)])
	_dismiss_blueprints()
	# —— 船体：底部加宽 + 上层甲板（供 2x4 BAKA 制冷器跨层安放） ——
	for x: int in [3, 2, 1, 8, 9, 10, 11]:
		_ctl._try_expand_deck(Vector2i(x, 8))
	for x: int in [4, 5, 6, 7, 3, 8]:
		var up_ok: bool = _ctl._try_build_upper_deck(Vector2i(x, 5))
		_log("upper deck col %d = %s" % [x, str(up_ok)])
	var ladder_cells: Array[Vector2i] = _ops.get_buildable_ladder_cells()
	_log("ladder candidates = " + str(ladder_cells))
	var ladder_cell := Vector2i(-1, -1)
	for c: Vector2i in ladder_cells:
		if c.x == 8 or c.x == 3:
			ladder_cell = c
	if ladder_cell.x < 0 and not ladder_cells.is_empty():
		ladder_cell = ladder_cells[ladder_cells.size() / 2]
	if ladder_cell.x >= 0:
		_log("build ladder at %s = %s" % [str(ladder_cell), str(_ctl._try_build_ladder(ladder_cell))])
	EventBus.grid_changed.emit()
	await get_tree().process_frame
	# —— 普通水泵（可操作设备） ——
	_ctl.set_mode(BuildController.BuildMode.FURNITURE)
	var pump_cell := Vector2i(-1, -1)
	_ctl.select_block(&"pump_1x1")
	for c: Vector2i in [Vector2i(6, 8), Vector2i(2, 8), Vector2i(9, 8), Vector2i(3, 8)]:
		if _ctl.get_preview_state(c).state == BuildController.PreviewState.OK and _ctl.place_at(c):
			pump_cell = c
			break
	_log("pump at %s" % str(pump_cell))
	# —— 四件华丽家具 + 收藏画 ——
	for id: StringName in [&"flandre_crystal_cabinet_2x2", &"cirno_fumo_icemaker_2x4"]:
		var cell: Vector2i = _find_cell(id)
		var ok: bool = cell.x >= 0 and _ctl.place_at(cell)
		_placed[id] = cell
		_log("place %s at %s = %s" % [str(id), str(cell), str(ok)])
	# 浅色收藏画框（2x1）：优先选右侧空位，避免遮挡核心家具
	_ctl.select_block(&"art_frame_2x1")
	var frame_cell := Vector2i(-1, -1)
	for c: Vector2i in [Vector2i(10, 8), Vector2i(9, 8), Vector2i(2, 8), Vector2i(8, 8)]:
		if _ctl.get_preview_state(c).state == BuildController.PreviewState.OK and _ctl.place_at(c):
			frame_cell = c
			break
	if frame_cell.x < 0:
		frame_cell = _find_cell(&"art_frame_2x1")
		if frame_cell.x >= 0:
			_ctl.place_at(frame_cell)
	_placed[&"art_frame_2x1"] = frame_cell
	_log("place art_frame_2x1 at %s" % str(frame_cell))
	var frame_id: int = -1
	if frame_cell.x >= 0:
		frame_id = _grid.get_occupant_id_at(frame_cell)
		_art.import_state({"version": 1, "owned_ids": [String(MOUNT_ART)], "miss_streak": 0, "salvage_serial": 0, "mounts": {}}, int(_game.run_seed))
		var mount_res: Dictionary = _art.try_mount(frame_id, MOUNT_ART)
		_log("mount artwork = " + str(mount_res))
	for id: StringName in [&"patchouli_grimoire_altar_2x2", &"meiling_gate_bench_2x1"]:
		var cell2: Vector2i = _find_cell(id)
		var ok2: bool = cell2.x >= 0 and _ctl.place_at(cell2)
		_placed[id] = cell2
		_log("place %s at %s = %s" % [str(id), str(cell2), str(ok2)])
	_ctl.set_mode(BuildController.BuildMode.NONE)
	_dismiss_blueprints()
	# —— 角色站位：琪露诺站泵旁；其余同伴分布在舱内 ——
	var cirno_cell: Vector2i = _stand_near(pump_cell, [pump_cell + Vector2i(-1, 0), pump_cell + Vector2i(1, 0), pump_cell + Vector2i(0, 0), Vector2i(4, 8), Vector2i(2, 8)])
	_place_companion(&"cirno", cirno_cell)
	_place_companion(&"flandre", _first_stand_cell([Vector2i(2, 8), Vector2i(3, 8), Vector2i(9, 8), Vector2i(1, 8)]))
	_place_companion(&"patchouli", _first_stand_cell([Vector2i(9, 8), Vector2i(10, 8), Vector2i(1, 8), Vector2i(2, 8)]))
	_place_companion(&"meiling", _first_stand_cell([Vector2i(1, 8), Vector2i(10, 8), Vector2i(2, 8), Vector2i(3, 8)]))
	_place_companion(&"nitori", _first_stand_cell([Vector2i(10, 8), Vector2i(9, 8), Vector2i(1, 8), Vector2i(8, 8)]))
	_crew.set_stance(CrewSystem.CrewStance.REPAIR)
	_game.call("_sync_companion_actors")
	await _wait_frames(6)
	# ① 白昼满配
	_view.set_phase(GameCycle.Phase.DAY)
	_view.set_power_tripped(false)
	_view.set_night_mix_suppressed(false)
	await _wait_frames(6)
	await _park_cursor()
	await _capture(SHOT_DIR + "/01_day_full.png")
	# ② 常规夜满配（融色开）
	_cycle.force_next_phase() # DAY -> NIGHT
	await _wait_frames(8)
	_log("cycle phase after force = %d (NIGHT=%d)" % [_cycle.phase, GameCycle.Phase.NIGHT])
	_view.set_power_tripped(false)
	_view.set_night_mix_suppressed(false)
	_hazards.clear_all_hazards()
	await _wait_frames(6)
	await _park_cursor()
	await _capture(SHOT_DIR + "/02_night_full_mix_on.png")
	# ③ 常规夜满配（融色关，同帧对照）
	_view.set_night_mix_suppressed(true)
	await _wait_frames(3)
	await _capture(SHOT_DIR + "/03_night_full_mix_off.png")
	_view.set_night_mix_suppressed(false)
	# ④ 同布局常规夜淹水抢修
	var leak_cell := Vector2i(5, 8)
	var comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 8))
	if comp != null:
		for cell: Vector2i in comp.cells:
			_flood.set_level_at(cell, 46.0)
	_view.refresh_water()
	var leak_ok: bool = _hazards.spawn_at(&"leak", leak_cell)
	_log("leak spawned at %s = %s" % [str(leak_cell), str(leak_ok)])
	var nitori_cell: Vector2i = _first_stand_cell([Vector2i(5, 8), Vector2i(4, 8), Vector2i(9, 8), Vector2i(8, 8)])
	_place_companion(&"nitori", nitori_cell)
	var n_state: CrewSystem.CompanionState = _crew.get_companion(&"nitori")
	if n_state != null:
		n_state.action = CrewSystem.ACTION_REPAIR
		n_state.action_progress = 0.46
	_game.call("_sync_companion_actors")
	# 演示场景直接写入 ACTION_REPAIR 会立刻触发 NightFeedback 的通用修复气泡（“补好了”），
	# 正式状态机里该气泡只在行动瞬间播放 1.5s，并非已修完残留；此处清掉当前气泡并临时拉高全局冷却，避免与 [E] 堵漏同帧叠字（不暂停夜间模拟）。
	var feedback: Variant = _game.get("feedback")
	if feedback != null:
		var barks: Variant = feedback.get("barks")
		if barks != null and barks.has_method("reset"):
			barks.call("reset")
			barks.set("global_wait", 999.0)
	await _wait_frames(6)
	await _park_cursor()
	await _capture(SHOT_DIR + "/04_night_flood_repair.png")
	# ⑤ 同布局跳闸停电：走真实 FloodSystem 跳闸链路（trip_source -> breaker_tripped -> 视图/氛围同步），
	# 不能只调 _view.set_power_tripped(true)，否则下一帧会被 PowerOverlay._sync_outage 依据 has_running_source() 覆盖回 false。
	var breaker_cells: Array[Vector2i] = _flood.get_breaker_cells()
	var tripped_count: int = 0
	for b: Vector2i in breaker_cells:
		if _flood.trip_source(b):
			tripped_count += 1
	_log("trip breakers=%s count=%d flood_tripped=%s has_running=%s" % [str(breaker_cells), tripped_count, str(_flood.is_power_tripped()), str(_flood.has_running_source())])
	await _wait_frames(6)
	var breaker_frames: Array = _view.get("_breaker_frames") as Array
	_log("after frames view_power_tripped=%s outage_visible=%s rect_size=%s breaker_frames=%d" % [str(_view.get("_power_tripped")), str(_view.is_power_outage_shown()), str((_view.get("_outage_rect") as ColorRect).size), breaker_frames.size()])
	await _park_cursor()
	await _capture(SHOT_DIR + "/05_night_tripped.png")
	_log("DONE")
	_cleanup(base)
	get_tree().quit(0)


func _cleanup(base: String) -> void:
	for p: String in [base + ".json", base + "_gallery.json", base + "_gallery.json.bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().process_frame


func _park_cursor() -> void:
	# 把鼠标停到船体下方海面空白处，避免悬停提示卡与范围高亮混入对照截图。
	get_viewport().warp_mouse(Vector2(640.0, 610.0))
	await _wait_frames(4)


func _capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		_log("capture failed: null image " + path)
		return
	var err: int = img.save_png(path)
	_log("saved %s err=%d size=%s" % [path, err, str(img.get_size())])


func _dismiss_blueprints() -> void:
	var guard: int = 0
	var bp: Variant = _game.get("blueprints")
	if bp == null:
		return
	while bool(bp.get("visible")) and guard < 8:
		guard += 1
		var confirm_btn: Variant = bp.get("confirm")
		if confirm_btn != null:
			confirm_btn.pressed.emit()


func _find_cell(block_id: StringName) -> Vector2i:
	_ctl.select_block(block_id)
	for deck: M2DeckOps.DeckInfo in _ops.get_decks():
		for x: int in _ops.get_built_columns(deck.index):
			var cell := Vector2i(x, deck.floor_row)
			if _grid.is_occupied(cell):
				continue
			if _ctl.get_preview_state(cell).state == BuildController.PreviewState.OK:
				return cell
	return Vector2i(-1, -1)


func _stand_near(_anchor: Vector2i, candidates: Array) -> Vector2i:
	for c_var: Variant in candidates:
		var c: Vector2i = c_var as Vector2i
		if _grid.is_in_bounds(c) and CrewNavigator.can_stand(_grid, _ops, c):
			return c
	return _first_stand_cell([Vector2i(4, 8), Vector2i(2, 8), Vector2i(8, 8)])


func _first_stand_cell(candidates: Array) -> Vector2i:
	for c_var: Variant in candidates:
		var c: Vector2i = c_var as Vector2i
		if _grid.is_in_bounds(c) and CrewNavigator.can_stand(_grid, _ops, c):
			return c
	return Vector2i(4, 8)


func _place_companion(id: StringName, cell: Vector2i) -> void:
	var ok: bool = _crew.place_companion_at(id, cell)
	_log("place companion %s at %s = %s" % [str(id), str(cell), str(ok)])
