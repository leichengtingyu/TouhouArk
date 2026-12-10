extends Node
## M2 Step 2 专项自检：分层水密分舱、积水排水与塞钱箱总电闸跳闸。
##
## 用法：godot --headless --path <项目目录> res://tests/test_m2_step2_selfcheck.tscn
##
## 约定：每个用例组都先 _rebuild_world() 重建一个干净世界，避免用例之间互相污染。

const M2_CONFIG_PATH: String = "res://data/m2_config.json"

var _passed: int = 0
var _failed: int = 0

var _config: Dictionary = {}
var _merged: Dictionary = {}
var _grid: GridModel = null
var _ops: M2DeckOps = null
var _economy: ScrapEconomy = null
var _controller: BuildController = null
var _view: GridView = null
var _cycle: GameCycle = null
var _player: Player = null
var _hazards: HazardManager = null
var _hud: SandboxHud = null
var _flood: FloodSystem = null
var _catalog: Dictionary = {}

var _world_nodes: Array[Node] = []

## 水电信号计数。
var _flood_updates: int = 0
var _topology_changes: int = 0
var _trip_count: int = 0
var _reset_count: int = 0
var _buffer_updates: int = 0


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	EventBus.flood_updated.connect(_on_flood_updated)
	EventBus.compartment_topology_changed.connect(_on_topology_changed)
	EventBus.breaker_tripped.connect(_on_breaker_tripped)
	EventBus.breaker_reset.connect(_on_breaker_reset)
	EventBus.overload_buffer_updated.connect(_on_overload_buffer_updated)

	_config = ConfigLoader.load_dict(M2_CONFIG_PATH)
	_merged = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	_merged.merge(_config, true)

	_test_config()
	_test_compartments()
	_test_capacity_clamp()
	_test_ladder_overflow()
	_test_water_conservation()
	_test_inflow()
	_test_window_buffer_crate()
	_test_drain()
	_test_wading()
	_test_flood_immunity()
	_test_breaker()
	_test_overload_buffer()
	_test_dawn_settlement()
	_test_view_layer()
	_test_ladder_feel()

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# —— 世界装配 ——

func _track(node: Node) -> void:
	add_child(node)
	_world_nodes.append(node)


func _dispose_world() -> void:
	if _flood != null:
		_flood.dispose()
		_flood = null
	for node: Node in _world_nodes:
		if is_instance_valid(node):
			node.free()
	_world_nodes.clear()
	_grid = null
	_ops = null
	_economy = null
	_controller = null
	_view = null
	_cycle = null
	_player = null
	_hazards = null
	_hud = null


func _rebuild_world() -> void:
	_dispose_world()
	_build_world()


func _build_world() -> void:
	_grid = GridModel.from_config(_config)
	_grid.allow_interior_windows = true
	_ops = M2DeckOps.new()
	_ops.setup(_grid, _config)
	_ops.build_initial_world(_config)

	_view = GridView.new()
	_track(_view)
	_view.setup(_grid)

	var overrides: Dictionary = _config.get("blocks", {}) as Dictionary
	var extras: Array = _config.get("blocks_extra", []) as Array
	_catalog = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, overrides, extras)

	# 塞钱箱（总电闸）：与 m2_sandbox 保持一致的落位与视觉。
	var box_id: int = _ops.place_initial_breaker_box(_config)
	if box_id != GridModel.NO_OCCUPANT:
		_view.add_block_visual(
			_grid.get_occupant(box_id),
			BlockCatalog.get_definition(_catalog, M2DeckOps.BREAKER_BOX_BLOCK_ID)
		)

	_economy = ScrapEconomy.new()
	_track(_economy)
	_economy.setup(_config, true)

	_controller = BuildController.new()
	_track(_controller)
	_controller.setup(_grid, _view, _catalog)
	_controller.setup_m2(_ops, _economy)
	_controller.set_phase(GameCycle.Phase.DAY)

	_cycle = GameCycle.new()
	_track(_cycle)
	_cycle.setup(_merged)
	_cycle.set_day_timer_enabled(false)

	_hazards = HazardManager.new()
	_track(_hazards)
	_hazards.setup(_merged, _grid, false, _ops.get_window_cells(), _ops.get_leak_rows())
	_hazards.bind_hull_ops(_ops)

	_player = Player.new()
	_track(_player)
	var ground_rows: Array[int] = _ops.get_ground_rows()
	var initial: Dictionary = ConfigLoader.get_dict(_config, "initial")
	var core: Dictionary = ConfigLoader.get_dict(initial, "core_platform")
	var spawn_cell: Vector2i = Vector2i(
		ConfigLoader.get_int(core, "x_from", 4) + 1,
		ConfigLoader.get_int(core, "y_to", 8)
	)
	_player.setup_with_layout(_grid, spawn_cell, ground_rows, _ops.get_ladder_rows())
	_player.bind_deck_ops(_ops)

	_flood = FloodSystem.new()
	_flood.setup(_grid, _ops, _config.get("flood", {}) as Dictionary)
	_player.bind_flood_system(_flood)
	_view.bind_flood_system(_flood)

	_hud = SandboxHud.new()
	_track(_hud)
	_hud.setup(_catalog, _cycle)
	_hud.enable_m2(_config)
	_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap())

	_player.repair_held.connect(_on_player_repair_held)
	_flood.dawn_damage_requested.connect(_on_dawn_damage)


## 与 m2_sandbox 保持一致的长按 E 优先级：修补危机 > 塞钱箱合闸 > 手动舀水。
func _on_player_repair_held(delta: float) -> void:
	var cell: Vector2i = _player.get_grid_cell()
	if _hazards.repair_near(cell, delta):
		_player.set_interaction_consumed(true)
		return
	if _flood.hold_breaker_reset(cell, delta):
		_player.set_interaction_consumed(true)


func _on_dawn_damage(amount: int) -> void:
	_hazards.apply_flood_damage(amount)


func _on_flood_updated(_max_level: float, _tripped: bool) -> void:
	_flood_updates += 1


func _on_topology_changed(_count: int) -> void:
	_topology_changes += 1


func _on_breaker_tripped() -> void:
	_trip_count += 1


func _on_breaker_reset() -> void:
	_reset_count += 1


func _on_overload_buffer_updated(_seconds_left: float) -> void:
	_buffer_updates += 1


# —— 工具 ——

func _set_scrap(target: int) -> void:
	var current: int = _economy.get_scrap()
	if current < target:
		_economy.add_scrap(target - current, ScrapEconomy.REASON_REFUND)
	elif current > target:
		_economy.spend_scrap(current - target, ScrapEconomy.REASON_BUILD)


func _floor_columns(row: int) -> Array[int]:
	var columns: Array[int] = []
	for x: int in range(_grid.width):
		var cell_type: int = _grid.get_cell_type(Vector2i(x, row))
		if cell_type == GridModel.CellType.FLOOR or cell_type == GridModel.CellType.PARTITION:
			columns.append(x)
	return columns


func _frame_visible(cell: Vector2i) -> bool:
	var index: int = _view._cell_positions.find(cell)
	if index < 0:
		return false
	return _view._cell_frames[index].visible


func _cell_color(cell: Vector2i) -> Color:
	var index: int = _view._cell_positions.find(cell)
	if index < 0:
		return Color(0.0, 0.0, 0.0, 0.0)
	return _view._cell_rects[index].color


func _place_block(block_id: StringName, cell: Vector2i) -> bool:
	_controller.set_phase(GameCycle.Phase.DAY)
	EventBus.player_cell_changed.emit(Vector2i(1, 1))
	_controller.select_block(block_id)
	return _controller.place_at(cell)


# —— 配置 ——

func _test_config() -> void:
	print("[step2 配置]")
	_rebuild_world()
	var expected: Dictionary = {
		"hole_leak_rate": 2.5,
		"window_surge_amount": 20.0,
		"manual_bail_rate": 4.0,
		"pump_drain_rate": 5.0,
		"wading_threshold": 30.0,
		"wading_speed_mult": 0.65,
		"deep_water_threshold": 85.0,
		"deep_water_speed_mult": 0.50,
		"breaker_trip_threshold": 65.0,
		"breaker_reset_hold_sec": 1.2,
		"overload_buffer_sec": 15.0,
		"dawn_drain_ratio": 0.60,
		"dawn_damage_threshold": 80.0,
	}
	_check("FLOOD_CONFIG 恰好 13 项水电数值", FloodSystem.FLOOD_CONFIG.size() == 13)
	for key: String in expected.keys():
		_check("默认值 %s = %s" % [key, expected[key]], is_equal_approx(FloodSystem.FLOOD_CONFIG[key], expected[key]))
		_check("运行期读取 %s" % key, is_equal_approx(_flood.get_value(key), expected[key]))

	# 外部覆盖调参。
	var tuned: FloodSystem = FloodSystem.new()
	tuned.setup(_grid, _ops, {"pump_drain_rate": 9.0})
	_check("支持外部覆盖配置", is_equal_approx(tuned.get_value("pump_drain_rate"), 9.0))
	_check("未覆盖项保持默认", is_equal_approx(tuned.get_value("hole_leak_rate"), 2.5))
	tuned.dispose()

	_check("塞钱箱落在初始 Deck 0 平台",
		_flood.get_breaker_cells().size() == 1 and _flood.get_breaker_cells().has(Vector2i(7, 8)))
	_check("塞钱箱不可拆除", StringName(_ops.get_removal_info(Vector2i(7, 8))["reason"]) == M2DeckOps.ERR_BREAKER_BOX)
	_check("抽水泵已进方块目录", BlockCatalog.get_definition(_catalog, &"pump_1x1") != null)
	_check("塞钱箱已进方块目录", BlockCatalog.get_definition(_catalog, &"donation_box_1x1") != null)
	_check("抽水泵成本来自配置", _ops.get_furniture_cost(&"pump_1x1") == 8)


# —— 水密分舱与容量归一化 ——

func _test_compartments() -> void:
	print("[step2 水密分舱]")
	_rebuild_world()
	_check("开局只有 1 个水密分舱", _flood.get_compartment_count() == 1)
	var core: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_check("核心破板属于同一个分舱", core != null)
	_check("4 列 → 容量倍率 1.0", is_equal_approx(core.capacity_factor, 1.0))
	_check("分舱总列数 4", core.total_columns == 4)
	_check("分舱格数 8（4 列 × 2 行）", core.cells.size() == 8)
	_check("未建区域不属于任何分舱", _flood.get_compartment_at(Vector2i(1, 1)) == null)
	_check("拓扑信号已广播", _topology_changes > 0)

	_set_scrap(4000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	var wide: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_check("扩建到 8 列仍是 1 个分舱", _flood.get_compartment_count() == 1)
	_check("8 列 → 容量倍率 2.0", is_equal_approx(wide.capacity_factor, 2.0))

	# 舱内隔墙把同一层左右两侧彻底隔断。
	_grid.set_cell_type(Vector2i(5, 7), GridModel.CellType.PARTITION)
	_grid.set_cell_type(Vector2i(5, 8), GridModel.CellType.PARTITION)
	EventBus.grid_changed.emit()
	_check("隔墙把底层分成 2 个水密舱", _flood.get_compartment_count() == 2)
	var left: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 8))
	var right: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(6, 8))
	_check("隔墙左右分属不同分舱", left != null and right != null and left.id != right.id)
	_check("隔墙格本身不属于任何分舱", _flood.get_compartment_at(Vector2i(5, 8)) == null)
	_check("左舱 3 列 → 倍率 0.75", is_equal_approx(left.capacity_factor, 0.75))
	_check("右舱 4 列 → 倍率 1.0", is_equal_approx(right.capacity_factor, 1.0))

	# 真实合拢入口生成的隔墙同样隔断（走 M2DeckOps 正式建造入口）。
	_rebuild_world()
	_set_scrap(4000)
	_ops.apply_build_ladder(Vector2i(4, 6))
	_ops.apply_build_upper_deck(1, 4)
	_ops.apply_build_ladder(Vector2i(7, 6))
	_ops.apply_build_upper_deck(1, 7)
	_ops.apply_build_upper_deck(1, 5)
	EventBus.grid_changed.emit()
	_check("合拢前全船 3 个分舱（底层 1 + 二层 2）", _flood.get_compartment_count() == 3)
	_ops.apply_build_upper_deck(1, 6)
	EventBus.grid_changed.emit()
	_check("合拢列长出舱内隔墙", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.PARTITION)
	_check("合拢后全船仍是 3 个分舱（二层被隔墙一分为二）", _flood.get_compartment_count() == 3)
	_check("隔墙两侧分属不同分舱",
		_flood.get_compartment_at(Vector2i(5, 5)).id != _flood.get_compartment_at(Vector2i(7, 5)).id)

	# 垂直水密：楼板 / 舱壁隔离上下两层。
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	var lower: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 8))
	var upper: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 5))
	_check("楼板隔离上下两层", lower != null and upper != null and lower.id != upper.id)
	_check("二层 2 列 → 倍率 0.75", is_equal_approx(upper.capacity_factor, 0.75))
	_check("梯井建立下溢链接", upper.lower_ids.has(lower.id))
	_check("楼板格不属于任何分舱", _flood.get_compartment_at(Vector2i(5, 6)) == null)

	_controller._try_build_hull_wall(Vector2i(6, 6))
	_check("承重舱壁同样垂直水密", _flood.get_compartment_at(Vector2i(6, 6)) == null)
	_check("舱壁不合并上下层", _flood.get_compartment_count() == 2)

	# 挑高开口把上下两层合并成同一个大水密舱，总列数叠加。
	_check("拆楼板打通挑高", _controller._try_remove_m2(Vector2i(5, 6)))
	_check("挑高开口格生效", _grid.get_cell_type(Vector2i(5, 6)) == GridModel.CellType.ATRIUM_OPEN)
	_check("挑高合并后只剩 1 个分舱", _flood.get_compartment_count() == 1)
	var merged: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_check("合并后总列数叠加（4 + 2 = 6）", merged.total_columns == 6)
	_check("6 列 → 容量倍率 1.5", is_equal_approx(merged.capacity_factor, 1.5))
	_check("开口格属于合并后的分舱", _flood.get_compartment_at(Vector2i(5, 6)) != null)
	_check("合并后梯井链接失效", merged.lower_ids.is_empty())


func _test_capacity_clamp() -> void:
	print("[step2 容量倍率钳制]")
	_rebuild_world()
	_set_scrap(9000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_controller._try_build_ladder(Vector2i(2, 6))
	for x: int in [2, 3, 4, 5, 6, 7, 8, 9]:
		_controller._try_build_upper_deck(Vector2i(x, 5))
	_check("底层 8 列", _floor_columns(8).size() == 8)
	_check("二层 8 列", _floor_columns(5).size() == 8)
	_check("拆楼板合并上下两层", _controller._try_remove_m2(Vector2i(3, 6)))
	var merged: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_check("合并后总列数 16", merged.total_columns == 16)
	_check("16 列 → 容量倍率钳制到上限 2.5", is_equal_approx(merged.capacity_factor, 2.5))

	# 下限钳制：1 列分舱原始倍率 0.25，必须钳到 0.75。
	_rebuild_world()
	_set_scrap(4000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_grid.set_cell_type(Vector2i(4, 7), GridModel.CellType.PARTITION)
	_grid.set_cell_type(Vector2i(4, 8), GridModel.CellType.PARTITION)
	_grid.set_cell_type(Vector2i(6, 7), GridModel.CellType.PARTITION)
	_grid.set_cell_type(Vector2i(6, 8), GridModel.CellType.PARTITION)
	EventBus.grid_changed.emit()
	var single: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_check("隔墙夹出 1 列分舱", single != null and single.total_columns == 1)
	_check("1 列 → 容量倍率钳制到下限 0.75", is_equal_approx(single.capacity_factor, 0.75))


func _test_ladder_overflow() -> void:
	print("[step2 梯井下溢]")
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	var upper: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 5))
	var lower: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 8))

	_flood.set_level_at(Vector2i(4, 5), 50.0)
	_flood.add_raw_water(Vector2i(4, 5), 3.0)
	_check("水位 < 85% 时梯井保持上下分舱独立", is_equal_approx(lower.level, 0.0))
	_check("上层正常蓄水", upper.level > 50.0)

	_flood.set_level_at(Vector2i(4, 5), 85.0)
	_flood.add_raw_water(Vector2i(4, 5), 4.0)
	_check("上层 >= 85% 时不再上涨", is_equal_approx(upper.level, 85.0))
	_check("多余水量经梯井下溢到正下方分舱", is_equal_approx(lower.level, 4.0))


func _test_water_conservation() -> void:
	print("[step2 重新分舱水量守恒]")
	_rebuild_world()
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_flood.set_level_at(Vector2i(5, 8), 60.0)
	var before_raw: float = _flood.get_compartment_at(Vector2i(5, 8)).level * _flood.get_compartment_at(Vector2i(5, 8)).capacity_factor
	_check("分舱原始水量 60", is_equal_approx(before_raw, 60.0))

	# 黑夜中紧急加装隔墙，触发重新分舱。
	_grid.set_cell_type(Vector2i(5, 7), GridModel.CellType.PARTITION)
	_grid.set_cell_type(Vector2i(5, 8), GridModel.CellType.PARTITION)
	EventBus.grid_changed.emit()
	var left: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 8))
	var right: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(6, 8))
	var after_raw: float = left.level * left.capacity_factor + right.level * right.capacity_factor
	_check("重新分舱后水量守恒（不消失不翻倍）", is_equal_approx(after_raw, before_raw))
	_check("按原格子比例迁移（左 2 格 / 右 4 格）",
		is_equal_approx(left.level * left.capacity_factor, 20.0) and is_equal_approx(right.level * right.capacity_factor, 40.0))

	# 拆掉隔墙重新合并：水量同样守恒。
	_grid.set_cell_type(Vector2i(5, 7), GridModel.CellType.FLOOR)
	_grid.set_cell_type(Vector2i(5, 8), GridModel.CellType.FLOOR)
	EventBus.grid_changed.emit()
	var merged: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_check("合并后水量守恒", is_equal_approx(merged.level * merged.capacity_factor, before_raw))


# —— 进水与防撞联动 ——

func _test_inflow() -> void:
	print("[step2 进水来源]")
	_rebuild_world()
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)

	_check("破洞漏水生成成功", _hazards.spawn_at(&"leak", Vector2i(5, 8)))
	_check("FloodSystem 登记了破洞", _flood.get_leak_cells().has(Vector2i(5, 8)))
	_flood.advance(1.0)
	_check("破洞 1 秒涨水 2.5%（容量 1.0）", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 2.5))
	_flood.advance(2.0)
	_check("破洞 3 秒累计 7.5%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 7.5))

	_check("修好破洞", _hazards.repair_near(Vector2i(5, 8), 10.0))
	_check("修复后破洞注销", not _flood.get_leak_cells().has(Vector2i(5, 8)))
	_flood.advance(1.0)
	_check("修好后不再涨水", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 7.5))

	# 容量归一化：8 列分舱涨水减半。
	_rebuild_world()
	_set_scrap(4000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_hazards.spawn_at(&"leak", Vector2i(5, 8))
	_flood.advance(1.0)
	_check("8 列分舱破洞涨水按容量折半（1.25%）", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 1.25))

	# 舷窗撞击破窗：瞬时灌水 20%。
	_rebuild_world()
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("外缘舷窗刷出撞窗危机", _hazards.spawn_at(&"window_threat", Vector2i(3, 7)))
	_hazards.advance(30.0)
	_check("破窗瞬时灌水 20%", is_equal_approx(_flood.get_level_at(Vector2i(4, 8)), 20.0))

	# 及时修好撞窗危机：不灌水。
	_rebuild_world()
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_hazards.spawn_at(&"window_threat", Vector2i(3, 7))
	_hazards.repair_near(Vector2i(4, 7), 10.0)
	_hazards.advance(30.0)
	_check("修好撞窗危机不灌水", is_equal_approx(_flood.get_level_at(Vector2i(4, 8)), 0.0))


func _test_window_buffer_crate() -> void:
	print("[step2 防撞箱抵消破窗灌水]")
	_rebuild_world()
	_set_scrap(500)
	_check("紧邻舷窗放置防撞箱", _place_block(&"crate_1x1", Vector2i(4, 8)))
	_check("防撞箱已占格", _grid.is_occupied(Vector2i(4, 8)))

	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_hazards.spawn_at(&"window_threat", Vector2i(3, 7))
	_hazards.advance(30.0)
	_check("防撞箱抵消本次瞬时灌水", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 0.0))
	_check("防撞箱耐久被消耗（箱子已移除）", not _grid.is_occupied(Vector2i(4, 8)))

	# 耐久耗尽后再破窗：照常灌水。
	_hazards.clear_all_hazards()
	_flood.clear_leaks()
	_hazards.spawn_at(&"window_threat", Vector2i(3, 7))
	_hazards.advance(30.0)
	_check("没有防撞箱时照常灌水 20%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 20.0))


# —— 排水与涉水 ——

func _test_drain() -> void:
	print("[step2 排水]")
	_rebuild_world()
	_set_scrap(500)
	_check("放置抽水泵", _place_block(&"pump_1x1", Vector2i(6, 8)))
	var compartment: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_check("分舱识别到 1 台抽水泵", compartment.pump_count == 1)
	_flood.set_level_at(Vector2i(5, 8), 50.0)
	_flood.advance(1.0)
	_check("通电抽水泵 1 秒排水 5.0%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 45.0))
	_flood.advance(2.0)
	_check("通电抽水泵 3 秒累计排水 15.0%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 35.0))

	# 跳闸后所有抽水泵立即停摆。
	_flood.set_level_at(Vector2i(5, 8), 70.0)
	_flood.advance(0.1)
	_check("水位 >= 65% 触发跳闸", _flood.is_power_tripped())
	var tripped_level: float = _flood.get_level_at(Vector2i(5, 8))
	_flood.advance(1.0)
	_check("跳闸后抽水泵停摆", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), tripped_level))

	# 白昼期间通电抽水泵继续排干。
	_rebuild_world()
	_set_scrap(500)
	_place_block(&"pump_1x1", Vector2i(6, 8))
	_flood.set_level_at(Vector2i(5, 8), 50.0)
	_flood.set_phase(GameCycle.Phase.DAY)
	_flood.advance(1.0)
	_check("白昼抽水泵继续排水", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 45.0))

	# 主角按住 E 手动舀水。
	_rebuild_world()
	_player.set_active(true)
	_flood.set_level_at(Vector2i(5, 8), 40.0)
	_player.hold_interact(1.0)
	_check("手动舀水 1 秒排水 4.0%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 36.0))
	_check("舀水时角色旁显示「舀水中」", _player.is_bailing())
	_player.hold_interact(2.0)
	_check("手动舀水 3 秒累计排水 12.0%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 28.0))

	# 水位为 0 时不再舀水。
	_flood.set_level_at(Vector2i(5, 8), 0.0)
	_player.hold_interact(1.0)
	_check("水位为 0 时不舀水", not _player.is_bailing())

	# 更高优先级交互（修补危机）接管长按 E。
	_rebuild_world()
	_player.set_active(true)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_hazards.spawn_at(&"leak", Vector2i(5, 8))
	_flood.set_level_at(Vector2i(5, 8), 40.0)
	_player.hold_interact(0.5)
	_check("修补危机优先于舀水", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 40.0))
	_check("修补期间不显示舀水提示", not _player.is_bailing())


func _test_wading() -> void:
	print("[step2 涉水减速]")
	_rebuild_world()
	_player.set_active(true)
	_check("主角位于底层甲板", _player.get_grid_cell() == Vector2i(5, 8))

	_flood.set_level_at(Vector2i(5, 8), 29.9)
	_check("水位 < 30% 不减速", _player.try_move(Vector2i(1, 0)))
	_check("移速保持全速", is_equal_approx(_player.get_move_speed(), Player.BASE_SPEED))
	_player.advance(2.0)

	_flood.set_level_at(Vector2i(5, 8), 30.0)
	_check("水位 >= 30% 可以移动", _player.try_move(Vector2i(-1, 0)))
	_check("移速降到 65%", is_equal_approx(_player.get_move_speed(), Player.BASE_SPEED * 0.65))
	_player.advance(2.0)

	_flood.set_level_at(Vector2i(5, 8), 85.0)
	_check("水位 >= 85% 可以移动", _player.try_move(Vector2i(1, 0)))
	_check("移速降到 50%", is_equal_approx(_player.get_move_speed(), Player.BASE_SPEED * 0.50))
	_player.advance(2.0)

	_check("涉水倍率直接读取：30% 档", is_equal_approx(_flood.get_wading_speed_multiplier(Vector2i(5, 8)), 0.50))
	_flood.set_level_at(Vector2i(5, 8), 40.0)
	_check("涉水倍率直接读取：40% 档", is_equal_approx(_flood.get_wading_speed_multiplier(Vector2i(5, 8)), 0.65))


func _test_flood_immunity() -> void:
	print("[step2 涉水免疫]")
	# 防滑垫：脚下踩着就完全免疫涉水减速。
	_rebuild_world()
	_set_scrap(500)
	_check("铺设防滑垫", _place_block(&"mat_2x1", Vector2i(5, 8)))
	_player.set_active(true)
	_flood.set_level_at(Vector2i(5, 8), 50.0)
	_check("防滑垫免疫涉水", _flood.is_flood_immune(Vector2i(5, 8)))
	_check("站在垫上可以移动", _player.try_move(Vector2i(-1, 0)))
	_check("垫上保持全速（不叠加涉水减速）", is_equal_approx(_player.get_move_speed(), Player.BASE_SPEED))
	_player.advance(2.0)

	# 高架平台：站上去完全免疫。
	_rebuild_world()
	_set_scrap(900)
	_controller.set_phase(GameCycle.Phase.DAY)
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("舱内二层平台 (5,7)", _controller._try_build_platform(Vector2i(5, 7)))
	_check("连续平台 (6,7)", _controller._try_build_platform(Vector2i(6, 7)))
	_player.set_active(true)
	_check("走到梯子列 (4,8)", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("上到梯井格 (4,7)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("踏上平台 (5,7)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("主角站在高架平台", _player.get_grid_cell() == Vector2i(5, 7))
	_flood.set_level_at(Vector2i(5, 8), 50.0)
	_check("平台格免疫涉水", _flood.is_flood_immune(Vector2i(5, 7)))
	_check("平台上可以移动", _player.try_move(Vector2i(1, 0)))
	_check("平台上保持全速", is_equal_approx(_player.get_move_speed(), Player.BASE_SPEED))
	_player.advance(2.0)
	_check("平台不隔断水体（仍属同一分舱）", _flood.get_compartment_at(Vector2i(5, 7)) != null)


# —— 总电闸跳闸与过载缓冲 ——

func _test_breaker() -> void:
	print("[step2 总电闸跳闸]")
	_rebuild_world()
	_player.set_active(true)
	_check("开局未跳闸", not _flood.is_power_tripped())
	_check("主角够得着塞钱箱（相邻格）", _flood.is_at_breaker(Vector2i(6, 8)))
	_check("同格也算够得着", _flood.is_at_breaker(Vector2i(7, 8)))
	_check("离得远够不着", not _flood.is_at_breaker(Vector2i(4, 8)))

	_flood.set_level_at(Vector2i(5, 8), 64.9)
	_flood.advance(0.1)
	_check("水位 < 65% 不跳闸", not _flood.is_power_tripped())

	_flood.set_level_at(Vector2i(5, 8), 65.0)
	_flood.advance(0.1)
	_check("任意分舱 >= 65% 立即跳闸", _flood.is_power_tripped())
	_check("跳闸信号已广播", _trip_count > 0)
	_check("顶栏弹出跳闸警示", _hud.get_alert_text() == "总电闸跳闸！返回初始平台塞钱箱按住 E 合闸")
	_check("警示横幅可见", _hud.is_alert_visible())
	_check("视图显示停电遮罩", _view.is_power_outage_shown())
	_check("塞钱箱挂上闪烁警示框", _view.has_breaker_alert_frame())

	# 抽水泵断电样式。
	_rebuild_world()
	_set_scrap(500)
	_place_block(&"pump_1x1", Vector2i(6, 8))
	var pump_id: int = _grid.get_occupant_id_at(Vector2i(6, 8))
	var pump_visual: BlockVisual = _view._visuals[pump_id]
	_check("通电时抽水泵保持原色", pump_visual.is_powered())
	_flood.set_level_at(Vector2i(5, 8), 70.0)
	_flood.advance(0.1)
	_check("跳闸后抽水泵切到断电样式", not pump_visual.is_powered())

	# 回到塞钱箱长按 E 合闸。
	_rebuild_world()
	_player.set_active(true)
	_flood.set_level_at(Vector2i(5, 8), 70.0)
	_flood.advance(0.1)
	_check("已跳闸", _flood.is_power_tripped())
	_check("走到塞钱箱相邻格", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("主角位于 (6,8)", _player.get_grid_cell() == Vector2i(6, 8))
	_player.hold_interact(0.6)
	_check("按住 0.6s 未满 1.2s 不合闸", _flood.is_power_tripped())
	_check("合闸进度 50%", is_equal_approx(_flood.get_breaker_reset_progress(), 0.5))
	_view.refresh_breaker_progress()
	_check("合闸读条已显示", is_equal_approx(_view.get_breaker_progress_ratio(), 0.5))
	_player.hold_interact(0.6)
	_check("按住满 1.2s 恢复全船供电", not _flood.is_power_tripped())
	_check("合闸信号已广播", _reset_count > 0)
	_check("激活 15s 过载保护缓冲", is_equal_approx(_flood.get_overload_buffer_timer(), 15.0))
	_check("停电遮罩已撤下", not _view.is_power_outage_shown())
	_check("顶栏改显示缓冲倒计时", _hud.get_alert_text().contains("过载保护缓冲"))

	# 缓冲耗尽后再次跳闸；中途松开 E 则进度清零。
	_flood.advance(15.0)
	_check("缓冲耗尽后再次跳闸", _flood.is_power_tripped())
	_player.hold_interact(0.5)
	_check("重新按住开始累计进度", _flood.get_breaker_reset_progress() > 0.0)
	_flood.release_breaker_reset()
	_check("松开后进度清零", is_equal_approx(_flood.get_breaker_reset_progress(), 0.0))


func _test_overload_buffer() -> void:
	print("[step2 过载保护缓冲]")
	_rebuild_world()
	_player.set_active(true)
	_flood.set_level_at(Vector2i(5, 8), 70.0)
	_flood.advance(0.1)
	_check("先跳闸", _flood.is_power_tripped())
	_player.try_move(Vector2i(1, 0))
	_player.advance(2.0)
	_player.hold_interact(1.2)
	_check("合闸成功", not _flood.is_power_tripped())

	_flood.set_level_at(Vector2i(5, 8), 80.0)
	_flood.advance(5.0)
	_check("缓冲期内即使水位 >= 65% 也不二次跳闸", not _flood.is_power_tripped())
	_check("缓冲倒计时递减到 10s", is_equal_approx(_flood.get_overload_buffer_timer(), 10.0))
	_check("缓冲信号持续广播", _buffer_updates > 1)
	_flood.advance(9.9)
	_check("缓冲最后一秒仍不跳闸", not _flood.is_power_tripped())
	_flood.advance(0.2)
	_check("缓冲耗尽后再次跳闸", _flood.is_power_tripped())


# —— 黎明排水与泡水扣血 ——

func _test_dawn_settlement() -> void:
	print("[step2 黎明结算]")
	_rebuild_world()
	_flood.set_level_at(Vector2i(5, 8), 50.0)
	var hull_before: int = _hazards.get_hull()
	_flood.set_phase(GameCycle.Phase.SUMMARY)
	_check("黎明自动排走 60%（50% → 20%）", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 20.0))
	_check("未达 80% 不扣船体耐久", _hazards.get_hull() == hull_before)

	_rebuild_world()
	_flood.set_level_at(Vector2i(5, 8), 79.9)
	var hull_mid: int = _hazards.get_hull()
	_flood.set_phase(GameCycle.Phase.SUMMARY)
	_check("79.9% 不触发泡水扣血", _hazards.get_hull() == hull_mid)

	_rebuild_world()
	_flood.set_level_at(Vector2i(5, 8), 80.0)
	var hull_before_damage: int = _hazards.get_hull()
	_flood.set_phase(GameCycle.Phase.SUMMARY)
	_check("黎明结算瞬间 >= 80% 额外扣 1 点船体耐久", _hazards.get_hull() == hull_before_damage - 1)
	_check("同时排走 60%（80% → 32%）", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 32.0))

	# 最低存活钳制：不触发突然死局。
	_rebuild_world()
	for i: int in range(10):
		_hazards.apply_flood_damage(1)
	_check("泡水扣血保留最低存活钳制", _hazards.get_hull() >= 1)
	_check("泡水扣血不判定沉没", _hazards.is_alive())

	# 白昼保留 40% 积水，可继续排干。
	_rebuild_world()
	_set_scrap(500)
	_place_block(&"pump_1x1", Vector2i(6, 8))
	_flood.set_level_at(Vector2i(5, 8), 50.0)
	_flood.set_phase(GameCycle.Phase.SUMMARY)
	_check("结算后保留 40% 带入白昼", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 20.0))
	_flood.set_phase(GameCycle.Phase.DAY)
	_flood.advance(1.0)
	_check("白昼抽水泵继续排干", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 15.0))


# —— 视图层 ——

func _test_view_layer() -> void:
	print("[step2 视图表现]")
	_rebuild_world()
	_flood.set_level_at(Vector2i(5, 8), 50.0)
	_check("水位层画出了水体矩形", _view.get_water_rect_count() > 0)
	_check("分舱角落显示水位百分比", _view.get_water_label_text(0) == "50%")
	_check("flood_updated 信号已广播", _flood_updates > 0)

	# 三档水色。
	_check("< 30% 浅蓝", _view._water_color(10.0) == GridView.COLOR_WATER_LIGHT)
	_check("30% ~ 64% 警示蓝", _view._water_color(30.0) == GridView.COLOR_WATER_WARN)
	_check(">= 65% 危险深青蓝", _view._water_color(65.0) == GridView.COLOR_WATER_DANGER)

	# 挑高开口不再套独立浅色内框线。
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_check("拆楼板打通挑高", _controller._try_remove_m2(Vector2i(5, 6)))
	_check("挑高开口格已生效", _grid.get_cell_type(Vector2i(5, 6)) == GridModel.CellType.ATRIUM_OPEN)
	_check("挑高开口不套独立内框线", not _frame_visible(Vector2i(5, 6)))
	_check("挑高开口底色与舱内背景一致", _cell_color(Vector2i(5, 6)) == GridView.COLOR_INTERIOR)
	_check("普通舱内格仍保留内框线", _frame_visible(Vector2i(5, 7)))


# —— M2 Step 2b：梯井爬梯手感微调 ——

func _test_ladder_feel() -> void:
	print("[step2b 梯口跨层与顺滑连步爬梯]")
	# 1. 站在层间过渡行 LADDER 上按左右键：邻格为 DECK_SLAB 且其正上方有可站立地板时自动跨上。
	_rebuild_world()
	_set_scrap(4000)
	_check("架左侧梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("建二层甲板 (4,5)", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("建二层甲板 (5,5)", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("(5,6) 是默认楼板 DECK_SLAB", _grid.get_cell_type(Vector2i(5, 6)) == GridModel.CellType.DECK_SLAB)
	_check("(5,5) 是上层地板 FLOOR", _grid.get_cell_type(Vector2i(5, 5)) == GridModel.CellType.FLOOR)

	_player.set_active(true)
	_check("单步走到梯子列 (4,8)", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("单步进入梯井 (4,7)（兼容现有单步行为）", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("单步停在梯井 (4,7)", _player.get_grid_cell() == Vector2i(4, 7))
	_check("单步爬上过渡行梯子 (4,6)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于过渡行梯子 (4,6)", _player.get_grid_cell() == Vector2i(4, 6))

	# 负向：左侧 (3,6) 是 VOID，按左键不得跨出。
	_check("邻格为 VOID 时按左键拒绝", not _player.try_move(Vector2i(-1, 0)))
	_check("仍停在梯子 (4,6)", _player.get_grid_cell() == Vector2i(4, 6))

	# 正向（向右）：右侧 (5,6) 是 DECK_SLAB，上方 (5,5) 可站立 → 自动协助跨上 (5,5)。
	_check("梯子格按右键协助跨上邻侧 DECK_SLAB 上方地板", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("落点到达上层地板 (5,5)", _player.get_grid_cell() == Vector2i(5, 5))

	# 正向（向左）：在右侧梯子 (7,6) 按左键协助跨上左侧 (6,5)。
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(7, 6))
	_controller._try_build_upper_deck(Vector2i(7, 5))
	_controller._try_build_upper_deck(Vector2i(6, 5))
	_check("(6,6) 是 DECK_SLAB", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.DECK_SLAB)
	_player.set_active(true)
	_player.try_move(Vector2i(1, 0))
	_player.advance(2.0)
	_player.try_move(Vector2i(1, 0))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_check("位于右侧梯子 (7,6)", _player.get_grid_cell() == Vector2i(7, 6))
	_check("右侧梯子按左键协助跨上 (6,5)", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("落点到达上层地板 (6,5)", _player.get_grid_cell() == Vector2i(6, 5))

	# 2. 正上方为阻挡家具 / 隔墙 / 虚空，或邻格是 HULL_WALL 时拒绝；正上方为 PLATFORM 时允许。
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_check("在 (5,5) 放置阻挡防撞箱", _place_block(&"crate_1x1", Vector2i(5, 5)))
	_player.set_active(true)
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_check("位于 (4,6)", _player.get_grid_cell() == Vector2i(4, 6))
	_check("上层格被阻挡箱占住时拒绝跨上", not _player.try_move(Vector2i(1, 0)))

	# 拆除防撞箱后改放隔墙 PARTITION：同样拒绝。
	_controller.set_phase(GameCycle.Phase.DAY)
	_controller._try_remove_m2(Vector2i(5, 5))
	_grid.set_cell_type(Vector2i(5, 5), GridModel.CellType.PARTITION)
	_check("上层格是隔墙 PARTITION 时拒绝跨上", not _player.try_move(Vector2i(1, 0)))

	# 邻格是 HULL_WALL（非 DECK_SLAB）且上方是 FLOOR：拒绝跨上。
	_grid.set_cell_type(Vector2i(5, 5), GridModel.CellType.FLOOR)
	_grid.set_cell_type(Vector2i(5, 6), GridModel.CellType.HULL_WALL)
	_check("邻格是 HULL_WALL 而非 DECK_SLAB 时拒绝跨上", not _player.try_move(Vector2i(1, 0)))

	# 邻格是 DECK_SLAB，上方是 VOID（无上层地板也无 PLATFORM）：拒绝跨上。
	_grid.set_cell_type(Vector2i(5, 6), GridModel.CellType.DECK_SLAB)
	_grid.set_cell_type(Vector2i(5, 5), GridModel.CellType.VOID)
	_check("DECK_SLAB 上方为 VOID 时拒绝跨上", not _player.try_move(Vector2i(1, 0)))

	# 邻格是 DECK_SLAB，上方铺有 PLATFORM：允许跨上该 PLATFORM。
	_grid.set_platform(Vector2i(5, 5), true)
	_check("DECK_SLAB 上方有合法 PLATFORM 时协助跨上", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("落点到达上层 PLATFORM (5,5)", _player.get_grid_cell() == Vector2i(5, 5))

	# 3. 持续按住上下方向键顺滑连步爬梯（跨多层无停顿 + 顶底钳制 + 中途松开 + 平台不误连步）。
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_ladder(Vector2i(4, 3))
	_controller._try_build_upper_deck(Vector2i(4, 2))
	_player.set_active(true)
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_check("站在双层梯井底部 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))

	# 按住上键，以 60fps 小步推进：必须逐帧顺滑上升、依次经过各格直达 Deck 2 (4,2)。
	_player.set_climb_hold(-1)
	var visited_up: Array[Vector2i] = [_player.get_grid_cell()]
	var stalled_frames: int = 0
	for _frame: int in range(200):
		var before_y: float = _player.position.y
		_player.advance(0.016)
		var cell_now: Vector2i = _player.get_grid_cell()
		if visited_up[visited_up.size() - 1] != cell_now:
			visited_up.append(cell_now)
		if cell_now == Vector2i(4, 2) and not _player.is_moving():
			break
		if _player.position.y >= before_y - 0.01:
			stalled_frames += 1
	_check("按住上键连步直达 Deck 2 (4,2)", _player.get_grid_cell() == Vector2i(4, 2))
	_check("连步爬梯过程逐帧顺滑无卡顿帧", stalled_frames == 0)
	_check("依次经过梯井与梯子全路径",
		visited_up == [
			Vector2i(4, 8), Vector2i(4, 7), Vector2i(4, 6),
			Vector2i(4, 5), Vector2i(4, 4), Vector2i(4, 3), Vector2i(4, 2)
		])
	_player.advance(0.5)
	_check("到达顶层后继续按住上键保持钳制在 (4,2)", _player.get_grid_cell() == Vector2i(4, 2) and not _player.is_moving())

	# 按住下键连步下楼：从 Deck 2 直达 Deck 0 (4,8)。
	_player.set_climb_hold(1)
	_player.advance(3.0)
	_check("按住下键连步直达 Deck 0 (4,8)", _player.get_grid_cell() == Vector2i(4, 8) and not _player.is_moving())

	# 中途松开上键：完成当前步后停在该格，不再继续连步。
	_player.set_climb_hold(-1)
	_player.advance(0.1)
	_check("开始连步后处于移动中", _player.is_moving())
	_player.set_climb_hold(0)
	_player.advance(2.0)
	_check("中途松开上键后停在梯井 (4,7)", _player.get_grid_cell() == Vector2i(4, 7) and not _player.is_moving())

	# 站在舱内高架平台上按住下键：不把平台落穿当成自动连步爬梯。
	_controller.set_phase(GameCycle.Phase.DAY)
	_check("在 (5,7) 铺高架平台", _controller._try_build_platform(Vector2i(5, 7)))
	_check("从梯井 (4,7) 水平踏上平台 (5,7)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("站在平台 (5,7)", _player.get_grid_cell() == Vector2i(5, 7))
	_player.set_climb_hold(1)
	_player.advance(1.0)
	_check("高架平台上按住下键不自动连步落穿", _player.get_grid_cell() == Vector2i(5, 7))
	_player.set_climb_hold(0)
	_check("平台单步落穿仍兼容", _player.try_move(Vector2i(0, 1)))
	_player.advance(2.0)
	_check("单步落穿到 (5,8)", _player.get_grid_cell() == Vector2i(5, 8))

	# 冻结时自动清空持续爬梯状态。
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_player.set_climb_hold(-1)
	_player.set_active(false)
	_player.advance(1.0)
	_check("冻结状态下按住上键不移动", _player.get_grid_cell() == Vector2i(4, 8))


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  " + label)
