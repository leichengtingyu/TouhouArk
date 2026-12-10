
extends Node
## 黑夜危机与玩家操作自检（headless 运行）。
## 用法：godot --headless --path <项目目录> res://tests/test_night_selfcheck.tscn
##
## 覆盖：玩家行走/阻挡/减速/爬梯、危机生成合法性、修复与爆发、夜间战报与清场。

var _passed: int = 0
var _failed: int = 0
var _spawned: int = 0
var _resolved: int = 0
var _reports: int = 0
var _last_repairs: int = -1
var _last_alive: bool = true
var _last_hull: int = -1

var _grid: GridModel = null
var _ground_rows: Array[int] = []


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	EventBus.hazard_spawned.connect(func(_kind: StringName, _cell: Vector2i) -> void: _spawned += 1)
	EventBus.hazard_resolved.connect(func(_kind: StringName, _cell: Vector2i, _outcome: StringName) -> void: _resolved += 1)
	EventBus.night_report.connect(_on_night_report)
	EventBus.hull_changed.connect(func(_hull: int, _hull_max: int) -> void: _last_hull = _hull)

	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	_grid = GridModel.from_config(config)
	DeckLayout.build(_grid)
	_ground_rows = DeckLayout.get_ground_rows(_grid)
	_check("地面行是 2 与 5", _ground_rows[0] == 2 and _ground_rows[1] == 5)
	_check("梯子列是 6", DeckLayout.get_ladder_column(_grid) == 6)
	_check("梯子行是 3", DeckLayout.get_ladder_row(_grid) == 3)
	_check("舷窗有 4 格", DeckLayout.get_window_cells(_grid).size() == 4)

	_test_player()
	_test_hazards(config)

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_player() -> void:
	print("[player]")
	var player: Player = Player.new()
	add_child(player)
	player.setup(_grid, Vector2i(2, _ground_rows[0]))
	_check("出生在上层地面", player.get_grid_cell() == Vector2i(2, 2))

	player.set_active(true)
	_check("右移成功", player.try_move(Vector2i(1, 0)))
	player.advance(2.0)
	_check("右移后落在 (3,2)", player.get_grid_cell() == Vector2i(3, 2))

	# 减速方块：移动速度按 get_speed_multiplier 缩放
	_grid.place_occupant(Vector2i(4, 2), Vector2i(1, 1), false, 0.5, &"mat_2x1")
	_check("能踩上减速方块", player.try_move(Vector2i(1, 0)))
	_check("减速后速度减半", is_equal_approx(player.get_move_speed(), 110.0))
	player.advance(4.0)
	_check("减速方块上可以停留", player.get_grid_cell() == Vector2i(4, 2))
	_grid.remove_occupant(_grid.get_occupant_id_at(Vector2i(4, 2)))

	# 阻挡方块：夜里真的会挡路
	_grid.place_occupant(Vector2i(5, 2), Vector2i(1, 1), true, 0.0, &"crate_1x1")
	_check("阻挡方块挡路", not player.try_move(Vector2i(1, 0)))
	_check("被挡住时留在原地", player.get_grid_cell() == Vector2i(4, 2))
	_grid.remove_occupant(_grid.get_occupant_id_at(Vector2i(5, 2)))

	# 梯子：在梯子列上下切换两层地面
	player.reset_to_spawn()
	player.set_active(true)
	_check("不在梯子列不能上下", not player.try_move(Vector2i(0, 1)))
	var guard: int = 0
	while player.get_grid_cell().x != 6 and guard < 20:
		player.try_move(Vector2i(1, 0))
		player.advance(2.0)
		guard += 1
	_check("走到梯子列", player.get_grid_cell() == Vector2i(6, 2))
	_check("按下进入梯子格", player.try_move(Vector2i(0, 1)))
	player.advance(2.0)
	_check("在梯子格 (6,3)", player.get_grid_cell() == Vector2i(6, 3))
	_check("按下换到下层地面", player.try_move(Vector2i(0, 1)))
	player.advance(4.0)
	_check("到达下层地面 (6,5)", player.get_grid_cell() == Vector2i(6, 5))
	_check("上爬回到梯子格", player.try_move(Vector2i(0, -1)))
	player.advance(2.0)
	_check("回到梯子格 (6,3)", player.get_grid_cell() == Vector2i(6, 3))
	_check("上爬回到上层地面", player.try_move(Vector2i(0, -1)))
	player.advance(4.0)
	_check("回到上层地面 (6,2)", player.get_grid_cell() == Vector2i(6, 2))

	# 非黑夜阶段冻结
	player.set_active(false)
	_check("非白昼阶段不能移动", not player.try_move(Vector2i(1, 0)))


func _test_hazards(config: Dictionary) -> void:
	print("[hazards]")
	var manager: HazardManager = HazardManager.new()
	add_child(manager)
	manager.setup(config, _grid)

	manager.set_phase(GameCycle.Phase.NIGHT)
	_check("进入黑夜开始刷危机", manager.spawn_once())
	_check("危机数量为 1", manager.get_active_count() == 1)
	_check("hazard_spawned 已广播", _spawned == 1)

	var hazard: Interactable = manager.get_active_hazards()[0]
	var hazard_cell: Vector2i = hazard.get_cell()
	var is_leak: bool = hazard.get_kind() == &"leak"
	var is_window: bool = hazard.get_kind() == &"window_threat"
	_check("刷出的是两类危机之一", is_leak or is_window)
	if is_leak:
		_check("漏水刷在地面行", hazard_cell.y == _ground_rows[0] or hazard_cell.y == _ground_rows[1])
	if is_window:
		_check("撞窗刷在舷窗格", DeckLayout.get_window_cells(_grid).has(hazard_cell))

	# 远处修不到
	var far_cell: Vector2i = Vector2i(0, 0) if hazard_cell.x > 5 else Vector2i(11, 5)
	_check("远处无法修复", not manager.repair_near(far_cell, 1.0))

	# 旁边长按推进进度
	_check("旁边可以修复", manager.repair_near(hazard_cell, 1.0))
	_check("修复进度推进", hazard.get_progress() > 0.0)
	_check("修满后危机清除", manager.repair_near(hazard_cell, 3.0))
	_check("危机已结算", manager.get_active_count() == 0)
	_check("修复计数 +1", manager.get_repairs() == 1)
	_check("hazard_resolved 已广播", _resolved == 1)

	# 定时生成
	manager.advance(6.0)
	_check("按间隔定时生成", manager.get_active_count() >= 1)

	# 爆发：长时间不修会扣船体
	var resolved_before: int = _resolved
	manager.advance(60.0)
	_check("超时危机爆发被结算", _resolved > resolved_before)
	_check("船体受损", manager.get_hull() == manager.get_hull_max() - 1)
	_check("hull_changed 已广播", _last_hull == manager.get_hull())
	_check("爆发不计入修复", manager.get_repairs() == 1)

	# 战报与清场
	manager.set_phase(GameCycle.Phase.SUMMARY)
	_check("夜间战报已广播", _reports == 1)
	_check("战报带修复数量", _last_repairs == 1)
	_check("战报带存活状态", _last_alive)

	manager.set_phase(GameCycle.Phase.DAY)
	_check("进入白昼清空残留危机", manager.get_active_count() == 0)


func _on_night_report(repairs: int, survived: bool) -> void:
	_reports += 1
	_last_repairs = repairs
	_last_alive = survived


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  " + label)
