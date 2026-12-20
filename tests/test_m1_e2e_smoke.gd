
extends Node
## M1 端到端闭环冒烟：连续 3 个昼夜周期跑通 DAY → NIGHT → SUMMARY → DAY。
##
## 覆盖：
## - DAY：建造交互放置方块，方块留在世界里；
## - NIGHT：玩家移动 / 爬梯 / 被自建阻挡挡住 / 修复漏水 / 撞窗超时爆发扣船体；
## - SUMMARY：战报送达并在 HUD 上持续显示，不被其它提示清空；
## - 次日 DAY：危机清场、天数 +1、玩家复位与冻结、白昼建造恢复；
## - 附加：左右上下 4 扇舷窗逐扇验证（在干净网格上：可生成 / 玩家够得到 / 超时爆发一致扣船体）。
##
## 用法：godot --headless --path <项目目录> res://tests/test_m1_e2e_smoke.tscn

const SPAWN_COLUMN: int = 2
const CYCLES: int = 3

var _passed: int = 0
var _failed: int = 0

var _config: Dictionary = {}
var _catalog: Dictionary = {}
var _grid: GridModel = null
var _view: GridView = null
var _cycle: GameCycle = null
var _controller: BuildController = null
var _player: Player = null
var _hazards: HazardManager = null
var _hud: SandboxHud = null

## 每夜的战报：{repairs, survived}
var _reports: Array[Dictionary] = []


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	EventBus.night_report.connect(_on_night_report)
	_build_world()

	for day: int in range(1, CYCLES + 1):
		_run_day(day)
		_run_night(day)
		_run_summary(day)

	_test_window_consistency()

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


## 按与 sandbox_mvp 相同的顺序装配整套世界，验证真实链路。
func _build_world() -> void:
	_config = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	_catalog = BlockCatalog.load_all()
	_grid = GridModel.from_config(_config)
	DeckLayout.build(_grid)

	_view = GridView.new()
	add_child(_view)
	_view.setup(_grid)

	_cycle = GameCycle.new()
	add_child(_cycle)
	_cycle.setup(_config)

	_hazards = HazardManager.new()
	add_child(_hazards)
	_hazards.setup(_config, _grid)

	_player = Player.new()
	add_child(_player)
	var ground_rows: Array[int] = DeckLayout.get_ground_rows(_grid)
	_player.setup(_grid, Vector2i(SPAWN_COLUMN, ground_rows[0]))

	_controller = BuildController.new()
	add_child(_controller)
	_controller.setup(_grid, _view, _catalog)
	_controller.select_block(&"crate_1x1")
	_controller.set_phase(_cycle.phase)

	_hud = SandboxHud.new()
	add_child(_hud)
	_hud.setup(_catalog, _cycle)
	_hud.set_selected_block(_controller.get_selected_id())

	_player.repair_held.connect(_on_player_repair_held)
	EventBus.phase_changed.connect(_on_phase_changed)

	_cycle.start()


func _run_day(day: int) -> void:
	print("[day %d]" % day)
	_check("处于白昼", _cycle.phase == GameCycle.Phase.DAY)
	_check("天数为 %d" % day, _cycle.day_index == day)
	_check("白昼倒计时已重置", _cycle.time_left > 0.0)
	_check("玩家冻结在出生点", _player.get_grid_cell() == Vector2i(SPAWN_COLUMN, 3) and not _player.is_active())
	# 第 1 天放 2×2 水密壁作为寻路阻断样本，之后放可通行的 1×1 防撞箱验证建造链路。
	var place_cell: Vector2i = Vector2i(1, 4) if day == 1 else Vector2i(7 + day, 5)
	var place_block: StringName = &"bulkhead_2x2" if day == 1 else &"crate_1x1"
	_controller.select_block(place_block)
	_check("白昼可以建造", _controller.place_at(place_cell))
	_check("方块占格已写入", _grid.is_occupied(place_cell))
	_check("方块视觉已同步", _view.has_block_visual(_grid.get_occupant_id_at(place_cell)))


func _run_night(day: int) -> void:
	print("[night %d]" % day)
	_cycle.advance(_cycle.time_left + 0.01)
	_check("进入黑夜", _cycle.phase == GameCycle.Phase.NIGHT)
	_check("玩家可操作", _player.is_active())
	_check("船体已复位", _hazards.get_hull() == _hazards.get_hull_max())

	# 走到梯子列
	_walk_to_column(6)
	_check("走到梯子列", _player.get_grid_cell() == Vector2i(6, 3))

	# 下到下层甲板
	_check("下到梯子格", _player.try_move(Vector2i(0, 1)))
	_player.advance(2.0)
	_check("在梯子格 (6,4)", _player.get_grid_cell() == Vector2i(6, 4))
	_check("换到下层地面", _player.try_move(Vector2i(0, 1)))
	_player.advance(4.0)
	_check("在下层地面 (6,5)", _player.get_grid_cell() == Vector2i(6, 5))

	# 白昼自建的阻挡箱在夜里真的挡路
	var walk_guard: int = 0
	while walk_guard < 12:
		if not _player.try_move(Vector2i(-1, 0)):
			break
		_player.advance(2.0)
		walk_guard += 1
	_check("被自建阻挡墙挡住", not _player.try_move(Vector2i(-1, 0)))
	_check("阻挡来自占格数据", _grid.is_blocked(_player.get_grid_cell() + Vector2i(-1, 0)))

	# 走回梯子列再爬上去
	_walk_to_column(6)
	_check("回到梯子列", _player.get_grid_cell().x == 6)
	_check("爬回梯子格", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("回到梯子格", _player.get_grid_cell() == Vector2i(6, 4))
	_check("回到上层地面", _player.try_move(Vector2i(0, -1)))
	_player.advance(4.0)
	_check("在上层地面", _player.get_grid_cell() == Vector2i(6, 3))

	# 修复一个漏水
	_check("在玩家旁边生成漏水", _hazards.spawn_at(&"leak", Vector2i(7, 3)))
	_check("能修到漏水", _hazards.repair_near(_player.get_grid_cell(), 1.0))
	_check("修满后漏水清除", _hazards.repair_near(_player.get_grid_cell(), 3.0))
	_check("本夜修复计数为 1", _hazards.get_repairs() == 1)

	# 撞窗威胁超时爆发
	var hull_before: int = _hazards.get_hull()
	_check("生成撞窗威胁", _hazards.spawn_at(&"window_threat", Vector2i(0, 2)))
	_hazards.advance(_hazards.get_breach_seconds() + 1.0)
	_check("撞窗超时爆发扣船体", _hazards.get_hull() == hull_before - 1)


func _run_summary(day: int) -> void:
	print("[summary %d]" % day)
	_cycle.advance(_cycle.time_left + 0.01)
	_check("进入结算", _cycle.phase == GameCycle.Phase.SUMMARY)
	_check("战报已送达 %d 次" % day, _reports.size() == day)
	if _reports.size() >= day:
		var report: Dictionary = _reports[day - 1]
		_check("战报修复数量为 1", int(report["repairs"]) == 1)
		_check("战报含存活状态", bool(report["survived"]))
	_check("HUD 显示本夜战报", _hud.get_status_text().contains("本夜修复"))
	_check("HUD 战报含存活字样", _hud.get_status_text().contains("存活") or _hud.get_status_text().contains("沉没"))

	# 其它状态提示不得清空战报
	EventBus.placement_rejected.emit(GridModel.REASON_OCCUPIED, Vector2i(1, 1), Vector2i(1, 1))
	_check("其它提示不清空战报", _hud.get_status_text().contains("本夜修复"))

	# 进入下一天
	_cycle.advance(_cycle.time_left + 0.01)
	_check("进入下一天白昼", _cycle.phase == GameCycle.Phase.DAY)
	_check("天数递增到 %d" % (day + 1), _cycle.day_index == day + 1)
	_check("残留危机已清场", _hazards.get_active_count() == 0)
	_check("玩家已复位并冻结", _player.get_grid_cell() == Vector2i(SPAWN_COLUMN, 3) and not _player.is_active())
	# 新一天在上层甲板放一个方块（与下层甲板逐日错开，互不覆盖）。
	_controller.select_block(&"crate_1x1")
	_check("白昼建造恢复", _controller.place_at(Vector2i(7 + day, 3)))
	_check("新的一天战报已清除", not _hud.get_status_text().contains("本夜修复"))


## 4 扇舷窗逐扇验证：用干净网格，排除玩家自建方块的影响。
func _test_window_consistency() -> void:
	print("[windows]")
	var checker_config: Dictionary = _config.duplicate(true)
	var crisis: Dictionary = checker_config["crisis"]
	crisis["spawn_interval_seconds"] = 9999.0
	# 校验用更大的船体上限，避免第 4 扇舷窗爆发时撞到 0 的下限。
	crisis["hull_max"] = 8

	var clean_grid: GridModel = GridModel.from_config(_config)
	DeckLayout.build(clean_grid)

	var checker: HazardManager = HazardManager.new()
	add_child(checker)
	# 不订阅阶段信号，避免干扰上面的闭环。
	checker.setup(checker_config, clean_grid, false)
	checker.set_phase(GameCycle.Phase.NIGHT)

	var windows: Array[Vector2i] = DeckLayout.get_window_cells(clean_grid)
	_check("共有 4 扇舷窗", windows.size() == 4)
	for cell: Vector2i in windows:
		_check("舷窗 %s 是 WINDOW 格" % cell, clean_grid.get_cell_type(cell) == GridModel.CellType.WINDOW)
		var stand_cell: Vector2i = _find_standing_cell(clean_grid, cell)
		_check("%s 有可达站位 %s" % [cell, stand_cell], stand_cell.x >= 0)
		var hull_before: int = checker.get_hull()
		_check("在 %s 生成撞窗威胁" % cell, checker.spawn_at(&"window_threat", cell))
		_check("从 %s 能找到该危机" % stand_cell, checker.find_near(stand_cell) != null)
		checker.advance(checker.get_breach_seconds() + 1.0)
		_check("%s 超时爆发同样扣船体" % cell, checker.get_hull() == hull_before - 1)
		_check("%s 爆发后危机被结算" % cell, checker.find_near(cell) == null)


## 让玩家横向走到指定列（带步数上限，避免卡死）。
func _walk_to_column(target_column: int) -> void:
	var guard: int = 0
	while _player.get_grid_cell().x != target_column and guard < 24:
		var direction: Vector2i = Vector2i(1, 0)
		if _player.get_grid_cell().x > target_column:
			direction = Vector2i(-1, 0)
		if not _player.try_move(direction):
			break
		_player.advance(2.0)
		guard += 1


## 找危机旁边玩家能站的地面格。
func _find_standing_cell(grid: GridModel, cell: Vector2i) -> Vector2i:
	var ground_rows: Array[int] = DeckLayout.get_ground_rows(grid)
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var candidate: Vector2i = cell + Vector2i(dx, dy)
			if not grid.is_in_bounds(candidate):
				continue
			# 同层规则：不得隔层/从屋顶跨层站位够到舷窗。
			if grid.deck_index(candidate.y) != grid.deck_index(cell.y):
				continue
			var on_ground: bool = false
			for row: int in ground_rows:
				if row == candidate.y:
					on_ground = true
			if not on_ground:
				continue
			var cell_type: int = grid.get_cell_type(candidate)
			if cell_type != GridModel.CellType.FLOOR and cell_type != GridModel.CellType.LADDER:
				continue
			if grid.is_blocked(candidate):
				continue
			return candidate
	return Vector2i(-1, -1)


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	if _player == null:
		return
	_player.set_active(new_phase == GameCycle.Phase.NIGHT)
	if new_phase == GameCycle.Phase.DAY:
		_player.reset_to_spawn()


func _on_player_repair_held(delta: float) -> void:
	if _hazards == null or _player == null:
		return
	_hazards.repair_near(_player.get_grid_cell(), delta)


func _on_night_report(repairs: int, survived: bool) -> void:
	_reports.append({"repairs": repairs, "survived": survived})


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  " + label)
