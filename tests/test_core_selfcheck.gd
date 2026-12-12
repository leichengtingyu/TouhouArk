
extends Node
## 核心底座自检脚本（headless 运行）。
## 用法：godot --headless --path <项目目录> res://tests/test_core_selfcheck.tscn
##
## 覆盖范围：ConfigLoader 读取、GridModel 的格子类型/占格校验/阻挡与速度倍率、GameCycle 的阶段流转与倒计时。
## 必须以“运行场景”的方式启动：--script 模式不会注册 Autoload 标识符，EventBus 会解析失败。

var _passed: int = 0
var _failed: int = 0
var _signal_counts: Dictionary = {}


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	EventBus.day_started.connect(func(_day: int) -> void: _count("day_started"))
	EventBus.night_started.connect(func(_day: int) -> void: _count("night_started"))
	EventBus.summary_started.connect(func(_day: int) -> void: _count("summary_started"))
	EventBus.phase_changed.connect(func(_new: int, _old: int) -> void: _count("phase_changed"))
	EventBus.countdown_tick.connect(func(_p: int, _s: int) -> void: _count("countdown_tick"))

	_test_config()
	_test_grid()
	_test_cycle()

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _count(sig_name: String) -> void:
	_signal_counts[sig_name] = int(_signal_counts.get(sig_name, 0)) + 1


func _signal_count(sig_name: String) -> int:
	return int(_signal_counts.get(sig_name, 0))


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  " + label)


func _test_config() -> void:
	print("[config]")
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	_check("m1_config.json 加载成功且非空", not config.is_empty())
	var grid_cfg: Dictionary = ConfigLoader.get_dict(config, "grid")
	_check("grid.width == 12", ConfigLoader.get_int(grid_cfg, "width", 0) == 12)
	_check("grid.height == 6", ConfigLoader.get_int(grid_cfg, "height", 0) == 6)
	_check("grid.cell_size == 64", ConfigLoader.get_int(grid_cfg, "cell_size", 0) == 64)
	var cycle_cfg: Dictionary = ConfigLoader.get_dict(config, "cycle")
	_check("cycle.day_seconds == 45", ConfigLoader.get_float(cycle_cfg, "day_seconds", 0.0) == 45.0)
	_check("cycle.night_seconds == 60", ConfigLoader.get_float(cycle_cfg, "night_seconds", 0.0) == 60.0)
	_check("cycle.summary_seconds == 8", ConfigLoader.get_float(cycle_cfg, "summary_seconds", 0.0) == 8.0)
	var crisis_cfg: Dictionary = ConfigLoader.get_dict(config, "crisis")
	_check("crisis.spawn_interval_seconds == 6", ConfigLoader.get_float(crisis_cfg, "spawn_interval_seconds", 0.0) == 6.0)
	# 仅在同步负例调用内关闭预期的 push_error，恢复后再断言。
	var previous: bool = Engine.print_error_messages
	Engine.print_error_messages = false
	var missing: Dictionary = ConfigLoader.load_dict("res://data/__missing__.json")
	var fallback: int = ConfigLoader.get_int(grid_cfg, "no_such_key", 7)
	Engine.print_error_messages = previous
	_check("缺失文件返回空字典", missing.is_empty())
	_check("缺失字段返回 fallback", fallback == 7)


func _test_grid() -> void:
	print("[grid]")
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	var grid: GridModel = GridModel.from_config(config)
	_check("from_config 得到 12x6 / cell 64", grid.width == 12 and grid.height == 6 and grid.cell_size == 64)
	_check("像素尺寸 == 768x384", grid.get_pixel_size() == Vector2i(768, 384))
	_check("初始格子为 VOID", grid.get_cell_type(Vector2i(0, 0)) == GridModel.CellType.VOID)
	_check("越界读取返回 VOID", grid.get_cell_type(Vector2i(-1, 0)) == GridModel.CellType.VOID)
	_check("越界视为阻挡", grid.is_blocked(Vector2i(99, 99)))
	_check("越界速度倍率为 0", grid.get_speed_multiplier(Vector2i(99, 99)) == 0.0)
	_check("越界写入被拒", not grid.set_cell_type(Vector2i(12, 0), GridModel.CellType.FLOOR))

	grid.fill(GridModel.CellType.FLOOR)
	_check("fill(FLOOR) 生效", grid.get_cell_type(Vector2i(3, 4)) == GridModel.CellType.FLOOR)
	_check("地板可通行且倍率为 1", not grid.is_blocked(Vector2i(3, 4)) and grid.get_speed_multiplier(Vector2i(3, 4)) == 1.0)
	_check("内部格不能开舷窗", not grid.set_cell_type(Vector2i(5, 3), GridModel.CellType.WINDOW))
	_check("边界格可以开舷窗", grid.set_cell_type(Vector2i(0, 3), GridModel.CellType.WINDOW))
	_check("舷窗格不可通行", grid.is_blocked(Vector2i(0, 3)) and grid.get_speed_multiplier(Vector2i(0, 3)) == 0.0)
	_check("梯子标记生效", grid.set_cell_type(Vector2i(4, 2), GridModel.CellType.LADDER) and grid.is_ladder(Vector2i(4, 2)))

	_check("地板上可以放 1x1", grid.check_placement(Vector2i(2, 2), Vector2i(1, 1)) == GridModel.REASON_OK)
	_check("舷窗格不可占格", grid.check_placement(Vector2i(0, 3), Vector2i(1, 1)) == GridModel.REASON_BLOCKED_CELL)
	_check("越界占格被拒", grid.check_placement(Vector2i(11, 5), Vector2i(2, 2)) == GridModel.REASON_OUT_OF_BOUNDS)
	_check("非法尺寸被拒", grid.check_placement(Vector2i(0, 0), Vector2i(0, 1)) == GridModel.REASON_INVALID_SIZE)

	var crate_id: int = grid.place_occupant(Vector2i(2, 2), Vector2i(1, 1), true, 0.0, &"crate_1x1")
	_check("放置阻挡箱返回有效 id", crate_id > 0)
	_check("放置后该格被占用", grid.is_occupied(Vector2i(2, 2)))
	_check("重复放置被判定为 occupied", grid.check_placement(Vector2i(2, 2), Vector2i(1, 1)) == GridModel.REASON_OCCUPIED)
	_check("阻挡箱阻挡通行", grid.is_blocked(Vector2i(2, 2)) and grid.get_speed_multiplier(Vector2i(2, 2)) == 0.0)
	var occupant: GridModel.Occupant = grid.get_occupant(crate_id)
	_check("占格记录内容正确", occupant != null and occupant.block_type == &"crate_1x1" and occupant.size == Vector2i(1, 1))

	var mat_id: int = grid.place_occupant(Vector2i(4, 4), Vector2i(2, 1), false, 0.5, &"mat_2x1")
	_check("放置减速垫返回有效 id", mat_id > 0)
	_check("减速垫不阻挡通行", not grid.is_blocked(Vector2i(4, 4)) and not grid.is_blocked(Vector2i(5, 4)))
	_check("减速垫速度倍率为 0.5", grid.get_speed_multiplier(Vector2i(4, 4)) == 0.5 and grid.get_speed_multiplier(Vector2i(5, 4)) == 0.5)

	var wall_id: int = grid.place_occupant(Vector2i(8, 1), Vector2i(2, 2), true, 0.0, &"bulkhead_2x2")
	_check("放置 2x2 阻挡墙返回有效 id", wall_id > 0)
	_check("2x2 阻挡墙占满四格", grid.is_occupied(Vector2i(8, 1)) and grid.is_occupied(Vector2i(9, 2)))
	_check("2x2 阻挡墙阻挡通行", grid.is_blocked(Vector2i(9, 2)))

	_check("移除占格成功", grid.remove_occupant(crate_id))
	_check("移除后格子释放", not grid.is_occupied(Vector2i(2, 2)) and grid.get_speed_multiplier(Vector2i(2, 2)) == 1.0)
	_check("移除不存在的 id 返回 false", not grid.remove_occupant(999999))
	_check("移除减速垫后倍率恢复", grid.remove_occupant(mat_id) and grid.get_speed_multiplier(Vector2i(4, 4)) == 1.0)

	_check("格子中心换算正确", grid.cell_to_world_center(Vector2i(0, 0)) == Vector2(32, 32))
	_check("像素坐标反查格子正确", grid.world_to_cell(Vector2(100, 100)) == Vector2i(1, 1))


func _test_cycle() -> void:
	print("[cycle]")
	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	var cycle: GameCycle = GameCycle.new()
	add_child(cycle)
	cycle.setup(config)
	_check("读取到三个阶段时长", cycle.day_duration == 45.0 and cycle.night_duration == 60.0 and cycle.summary_duration == 8.0)
	cycle.advance(10.0)
	_check("未启动时 advance 不生效", cycle.time_left == 0.0)

	cycle.start()
	_check("启动后处于 DAY", cycle.phase == GameCycle.Phase.DAY and cycle.day_index == 1 and cycle.is_running)
	_check("day_started 已广播", _signal_count("day_started") == 1)

	cycle.advance(44.9)
	_check("倒计时未耗尽仍是 DAY", cycle.phase == GameCycle.Phase.DAY and cycle.time_left > 0.0)
	cycle.advance(0.1)
	_check("白昼结束转入 NIGHT", cycle.phase == GameCycle.Phase.NIGHT)
	_check("night_started 已广播", _signal_count("night_started") == 1)
	_check("countdown_tick 有广播", _signal_count("countdown_tick") > 0)

	cycle.advance(60.0)
	_check("黑夜结束转入 SUMMARY", cycle.phase == GameCycle.Phase.SUMMARY)
	_check("summary_started 已广播", _signal_count("summary_started") == 1)

	cycle.advance(8.0)
	_check("结算结束回到 DAY 且天数 +1", cycle.phase == GameCycle.Phase.DAY and cycle.day_index == 2)
	_check("第二天 day_started 已广播", _signal_count("day_started") == 2)
	_check("阶段切换共广播 4 次", _signal_count("phase_changed") == 4)

	cycle.force_next_phase()
	_check("force_next_phase 生效", cycle.phase == GameCycle.Phase.NIGHT)
	_check("阶段进度在 0~1 之间", cycle.get_progress() >= 0.0 and cycle.get_progress() <= 1.0)
	_check("阶段名可读", cycle.get_phase_name(GameCycle.Phase.NIGHT) == &"NIGHT")
	cycle.stop()
	_check("stop 后停止计时", not cycle.is_running)
