
extends Node
## 白昼建造交互自检（headless 运行）。
## 用法：godot --headless --path <项目目录> res://tests/test_build_selfcheck.tscn
##
## 覆盖：方块目录、网格可视化、放置/拆除合法性、信号广播、非白昼阶段门禁。

var _passed: int = 0
var _failed: int = 0
var _placed_count: int = 0
var _removed_count: int = 0
var _rejected_count: int = 0
var _grid_changed_count: int = 0


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	EventBus.block_placed.connect(func(_id: StringName, _o: Vector2i, _i: int) -> void: _placed_count += 1)
	EventBus.block_removed.connect(func(_id: StringName, _o: Vector2i, _i: int) -> void: _removed_count += 1)
	EventBus.placement_rejected.connect(func(_r: StringName, _o: Vector2i, _s: Vector2i) -> void: _rejected_count += 1)
	EventBus.grid_changed.connect(_on_grid_changed)

	var config: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	var catalog: Dictionary = BlockCatalog.load_all()
	_check("方块目录读到 3 种定义", catalog.size() == 3)

	var grid: GridModel = GridModel.from_config(config)
	_check("船舱结构搭建成功", DeckLayout.build(grid))
	var upper_row: int = DeckLayout.get_upper_deck_row(grid)
	var lower_row: int = DeckLayout.get_lower_deck_row(grid)
	var ladder_column: int = DeckLayout.get_ladder_column(grid)
	_check("上层地板是 FLOOR", grid.get_cell_type(Vector2i(3, upper_row)) == GridModel.CellType.FLOOR)
	_check("甲板厚 2 行", grid.get_cell_type(Vector2i(3, upper_row + 1)) == GridModel.CellType.FLOOR)
	_check("下层地板是 FLOOR", grid.get_cell_type(Vector2i(3, lower_row)) == GridModel.CellType.FLOOR)
	_check("左右最外圈是 WINDOW", grid.get_cell_type(Vector2i(0, upper_row)) == GridModel.CellType.WINDOW)
	_check("中间是 LADDER", grid.is_ladder(Vector2i(ladder_column, upper_row + 2)))
	_check("天花板是 VOID", grid.get_cell_type(Vector2i(1, 0)) == GridModel.CellType.VOID)

	var view: GridView = GridView.new()
	add_child(view)
	view.setup(grid)

	var controller: BuildController = BuildController.new()
	add_child(controller)
	controller.setup(grid, view, catalog)
	controller.set_phase(GameCycle.Phase.DAY)

	_check("选择 1x1 成功", controller.select_block(&"crate_1x1"))
	_check("放置 1x1 成功", controller.place_at(Vector2i(2, upper_row)))
	_check("占格数据已写入", grid.is_occupied(Vector2i(2, upper_row)))
	var crate_id: int = grid.get_occupant_id_at(Vector2i(2, upper_row))
	_check("视觉实例已生成", view.has_block_visual(crate_id))
	_check("防撞箱可通行但仍占格", not grid.is_blocked(Vector2i(2, upper_row)) and grid.is_occupied(Vector2i(2, upper_row)))
	_check("block_placed 已广播", _placed_count == 1)
	_check("重叠放置被拒绝", not controller.place_at(Vector2i(2, upper_row)))
	_check("placement_rejected 已广播", _rejected_count == 1)

	_check("选择 2x1 成功", controller.select_block(&"mat_2x1"))
	_check("放置 2x1 成功", controller.place_at(Vector2i(4, upper_row)))
	_check("2x1 占两格", grid.is_occupied(Vector2i(4, upper_row)) and grid.is_occupied(Vector2i(5, upper_row)))
	_check("减速垫速度倍率 0.5", grid.get_speed_multiplier(Vector2i(4, upper_row)) == 0.5)
	_check("减速垫不阻挡通行", not grid.is_blocked(Vector2i(4, upper_row)))

	_check("选择 2x2 成功", controller.select_block(&"bulkhead_2x2"))
	_check("放置 2x2 成功", controller.place_at(Vector2i(8, upper_row)))
	_check("2x2 占四格", grid.is_occupied(Vector2i(8, upper_row + 1)) and grid.is_occupied(Vector2i(9, upper_row + 1)))
	_check("2x2 阻挡通行", grid.is_blocked(Vector2i(9, upper_row + 1)))

	_check("舷窗格不可放置", not controller.place_at(Vector2i(0, upper_row)))
	_check("虚空格不可放置", not controller.place_at(Vector2i(1, 0)))
	_check("越界不可放置", not controller.place_at(Vector2i(grid.width - 1, grid.height - 2)))
	_check("非法放置累计广播 4 次", _rejected_count == 4)

	_check("拆除成功", controller.remove_at(Vector2i(2, upper_row)))
	_check("占格已释放", not grid.is_occupied(Vector2i(2, upper_row)))
	_check("视觉实例已销毁", not view.has_block_visual(crate_id))
	_check("block_removed 已广播", _removed_count == 1)
	_check("空格子拆除无效果", not controller.remove_at(Vector2i(2, upper_row)))

	controller.set_phase(GameCycle.Phase.NIGHT)
	_check("黑夜禁止放置", not controller.place_at(Vector2i(3, upper_row)))
	_check("黑夜禁止拆除", not controller.remove_at(Vector2i(4, upper_row)))

	controller.set_phase(GameCycle.Phase.DAY)
	controller.select_block(&"crate_1x1")
	_check("回到白昼可以放置", controller.place_at(Vector2i(3, upper_row)))
	_check("grid_changed 有广播", _grid_changed_count > 0)

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _on_grid_changed() -> void:
	_grid_changed_count += 1


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  " + label)
