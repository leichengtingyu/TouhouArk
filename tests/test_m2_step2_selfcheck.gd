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

	_test_power_network()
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
	_test_ladder_2b1_feel()
	_test_upper_over_ladder_flood_merge()
	_test_broken_window_sync_and_exterior_adjacency()
	_test_p0_power_water_atrium_hotfix()
	_test_n1_spatial_arbitration_trend_and_buffer()
	_test_n2_dawn_settlement_hud()
	_test_n3_pump_rebalance_and_compartment_limit()
	_test_build_partition_flood_and_pump_recovery()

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
	_player.bind_hazard_manager(_hazards)
	_view.bind_flood_system(_flood)

	_hud = SandboxHud.new()
	_track(_hud)
	_hud.setup(_catalog, _cycle)
	_hud.enable_m2(_config)
	_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap())

	_player.repair_held.connect(_on_player_repair_held)
	_flood.dawn_damage_requested.connect(_on_dawn_damage)


## 与 m2_sandbox 保持一致的长按 E 空间意图仲裁：离谁更近先响应谁；同格/等距停电优先合闸 > 修补危机 > 舀水。
func _on_player_repair_held(delta: float) -> void:
	_player.execute_prioritized_interact(delta, _hazards)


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

func _power_rate(cell: Vector2i) -> float:
	return _flood.get_compartment_effective_pump_drain_rate(_flood.get_compartment_at(cell).id)


func _test_power_network() -> void:
	_rebuild_world()
	_set_scrap(1000)
	_controller.bind_flood_system(_flood)
	var undo := BuildUndoStack.new()
	undo.setup(_grid, _ops, _economy, _flood, _view, _catalog, _controller)
	_controller.bind_undo_stack(undo)
	var old := Vector2i(7, 8)
	var main := Vector2i(7, 5)
	var left := Vector2i(4, 8)
	var right := Vector2i(10, 8)
	var upper := Vector2i(4, 2)
	var outer := Vector2i(11, 5)
	var high := Vector2i(7, -1)
	var source := _grid.get_occupant_at(old).block_type
	var overlay := preload("res://scenes/power_overlay_view.gd").new()
	_view.add_child(overlay)
	overlay.setup(_grid, _ops, _flood, _controller, _view)
	var base_source: BlockDefinition = _flood.get_sources()[old]
	var rect := overlay.coverage_bounds(old, base_source)
	_check("一层电源上下 1 层仅绘制 y=4..8", base_source.power_range_y == 1 and rect.position.y == 4 and rect.end.y == 9 and not rect.has_point(upper))
	for y: int in [2, 5]:
		_grid.set_cell_type(Vector2i(4, y + 1), GridModel.CellType.DECK_SLAB)
		_grid.set_cell_type(Vector2i(4, y), GridModel.CellType.FLOOR)
		_grid.set_cell_type(Vector2i(4, y - 1), GridModel.CellType.FLOOR)
	EventBus.grid_changed.emit()
	_check("三楼泵在一楼电源范围外", _place_block(FloodSystem.PUMP_BLOCK_ID, upper) and _power_rate(upper) == 0 and _flood.power_status(upper) == "无电")
	_check("撤回三楼泵", _controller.request_undo())
	var old_id := _grid.get_occupant_id_at(old)
	_controller._handle_key(KEY_X)
	_check("X 拆迁初始电源，退费并提醒", _controller.get_mode() == BuildController.BuildMode.REMOVE
		and _controller.remove_at(old) and _economy.get_scrap() == 1012 and _hud.get_status_text().contains("没有电源"))
	_check("拆空电源进入全停状态", not _flood.has_running_source() and _view._power_tripped)
	_check("旧位置无占格、贴图或电源", not _view.has_block_visual(old_id) and not _view.has_block_art(old_id)
		and _grid.get_occupant_at(old) == null and _flood.get_sources().is_empty())
	_controller.set_mode(BuildController.BuildMode.FURNITURE)
	# 隔离舱列，避免人为合舱改变单舱泵上限。
	for pos: Vector2i in [main, left, right, upper, outer, high, Vector2i(3, 8), Vector2i(6, 5)]:
		if pos.y < 8:
			_grid.set_cell_type(pos + Vector2i.DOWN, GridModel.CellType.DECK_SLAB)
		_grid.set_cell_type(pos, GridModel.CellType.FLOOR)
		_grid.set_cell_type(pos + Vector2i.UP, GridModel.CellType.FLOOR)
	EventBus.grid_changed.emit()
	_check("二层重建净成本为零", _place_block(source, main) and _economy.get_scrap() == 1000)
	for pos: Vector2i in [right, left, outer, high]:
		_check("安装测试负载 %s" % pos, _place_block(FloodSystem.PUMP_BLOCK_ID, pos))
	_check("±3 格和下一层满额，横向或纵向越界为零", _power_rate(left) == 2 and _power_rate(right) == 2
		and _power_rate(outer) == 0 and _power_rate(high) == 0)
	_flood.set_level_at(left, 65)
	_flood.set_level_at(right, 30)
	_flood.advance(0.1)
	_check("左舱单独短路，右舱继续排水", _flood.power_status(left) == "短路" and _power_rate(left) == 0
		and _power_rate(right) == 2 and _flood.get_level_at(right) < 30 and _flood.circuit_state(main) == 0)
	var saved := _flood.export_state()
	_player.set_active(true)
	_player._cell = left + Vector2i.RIGHT
	_player.position = _player._cell_to_position(_player._cell)
	_player.hold_interact(0.6)
	_check("短路泵 E 读条一半", is_equal_approx(_flood.get_breaker_reset_progress(), 0.5))
	_player.hold_interact(0.6)
	_check("短路泵复位仅本舱保护 15s", _flood.circuit_state(left) == 15 and _power_rate(left) == 2 and _flood.circuit_state(main) == 0)
	_flood.import_state(JSON.parse_string(JSON.stringify(saved)))
	_check("JSON 快照恢复局部短路", _flood.circuit_state(left) < 0 and _power_rate(right) == 2)
	_flood.hold_breaker_reset(left, 1.2)
	_flood.set_level_at(main, 65)
	_flood.advance(0.1)
	_check("电源进水停掉两舱", _flood.circuit_state(main) < 0 and _power_rate(left) == 0 and _power_rate(right) == 0)
	_check("进水停机不误报雷击", not _flood.is_compartment_surge_tripped(_flood.get_compartment_at(main).id))
	_player._cell = main
	_player.position = _player._cell_to_position(main)
	_player.hold_interact(1.2)
	_check("本机 E 合闸 15s 防雷", _flood.circuit_state(main) == 15 and not _flood.trip_source(main) and _power_rate(right) == 2)
	_flood.import_state({"is_power_tripped": true})
	_check("旧版全船跳闸快照迁移", _flood.circuit_state(main) < 0)
	_flood.import_state({"is_power_tripped": false})
	_check("加入上层同距负载后按 y、x 仲裁", _place_block(FloodSystem.PUMP_BLOCK_ID, upper)
		and _power_rate(upper) == 2 and _power_rate(left) == 2 and _power_rate(right) == 0 and _flood.power_status(right) == "超载")
	_check("撤销第三负载", _controller.request_undo() and _power_rate(right) == 2)
	_check("备用接管", _place_block(source, old) and _flood.trip_source(main) and _power_rate(left) == 2 and _power_rate(right) == 2)
	_view.set_phase(GameCycle.Phase.NIGHT)
	_check("单路跳闸无全船暗幕", _flood.has_running_source() and not _view.is_power_outage_shown())
	var weather := WeatherSystem.new()
	weather.setup(_flood, _hazards, null, 73)
	weather._execute_periodic_chip(WeatherCardRegistry.CHIP_PERIODIC_POWER_SURGE, {})
	_check("两路全停启用暗幕", not _flood.has_running_source() and _view.is_power_outage_shown())
	_check("雷击仅剩在运电源，两路断电", _flood.circuit_state(old) < 0 and _power_rate(left) == 0 and _power_rate(right) == 0)
	_flood.import_state(JSON.parse_string(JSON.stringify(_flood.export_state())))
	_check("快照保留雷击来源", _flood.is_compartment_surge_tripped(_flood.get_compartment_at(old).id))
	_flood.hold_breaker_reset(old, 1.2)
	_check("只合一台，另一台仍故障", _flood.circuit_state(old) == 15 and _flood.circuit_state(main) < 0 and _flood.is_power_tripped())
	weather.dispose()
	_controller.request_undo()
	var filter_id := StringName()
	for card: Dictionary in ConfigLoader.load_dict(ConfigLoader.BLOCKS_DATA_PATH)["milestone_blocks"]:
		for modifier: Dictionary in card.get("passive_modifiers", []):
			if modifier.stat_key == "power_trip_threshold_pct" and modifier.value == 20:
				filter_id = StringName(card.id)
	_grid.place_occupant(Vector2i(3, 8), Vector2i.ONE, true, 0.0, filter_id)
	_flood.rebuild_topology()
	_flood.set_level_at(left, 84)
	_flood.advance(0.1)
	_check("过滤器保护左泵至 85%", _power_rate(left) == 2 and _flood.get_compartment_effective_power_trip_threshold_pct(_flood.get_compartment_at(left).id) == 85)
	_flood.set_level_at(left, 85)
	_flood.advance(0.1)
	_check("到达过滤阈值仅左泵短路", _power_rate(left) == 0 and _power_rate(right) == 2)
	_controller.remove_at(main)
	_flood.import_state({"is_power_tripped": false})
	var arc := {"id":"test_arc_generator", "size":{"x":1,"y":1}, "cost":17, "is_power_source":true,
		"power_range_x":4, "power_range_y":2, "power_capacity":3, "power_trip_threshold_bonus_pct":15.0}
	_catalog.merge(BlockCatalog.load_all(BlockCatalog.DEFAULT_PATH, {}, [arc]))
	_controller.register_block_meta(arc)
	var before := _economy.get_scrap()
	_check("虚构卡建造与三路供电", _place_block(StringName(arc.id), main) and _economy.get_scrap() == before - 17
		and _power_rate(outer) == 2 and _power_rate(left) == 2 and _power_rate(right) == 2 and _flood.power_status(high) == "超载")
	_flood.set_level_at(main, 79)
	_flood.advance(0.1)
	_check("本机 +15% 阈值生效", _power_rate(outer) == 2)
	_check("移除近端泵后跨两层供电", _controller.remove_at(outer) and _power_rate(high) == 2)
	_check("撤销拆泵恢复确定性超载", _controller.request_undo() and _flood.power_status(high) == "超载")
	_flood.set_level_at(main, 80)
	_flood.advance(0.1)
	_check("虚构卡达到 80% 停机", _flood.circuit_state(main) < 0)
	_check("撤销虚构卡复原废料与电路", _controller.request_undo() and _economy.get_scrap() == before and _flood.get_sources().is_empty())
	undo.dispose()


func _test_config() -> void:
	print("[step2 配置]")
	_rebuild_world()
	var expected: Dictionary = {
		"hole_leak_rate": 2.5,
		"window_surge_amount": 20.0,
		"max_effective_dilution_cols": 6,
		"manual_bail_rate": 4.0,
		"pump_drain_rate": 2.0,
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
	_check("FLOOD_CONFIG 覆盖全部预期数值", FloodSystem.FLOOD_CONFIG.size() == expected.size())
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
	_check("初始电源可拆除", _controller._removal_info_at(Vector2i(7, 8))["reason"] == M2DeckOps.OK)
	_check("抽水泵已进方块目录", BlockCatalog.get_definition(_catalog, &"pump_1x1") != null)
	_check("塞钱箱已进方块目录", BlockCatalog.get_definition(_catalog, &"donation_box_1x1") != null)
	_check("抽水泵成本来自配置", _ops.get_furniture_cost(&"pump_1x1") == 15)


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

	# 定向破窗在生成时即进水，超时不得重复注入。
	_rebuild_world()
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 47
	_check("定向破窗立即灌入四列内舱", _hazards.spawn_directed_burst(1, "window_breach", rng) == 1 and is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 20.0))
	_hazards.advance(30.0)
	_check("定向撞窗超时不二次灌水", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 20.0))

	# 宽舱外部进水仅按六列稀释。
	_rebuild_world()
	_set_scrap(4000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_hazards.spawn_at(&"leak", Vector2i(5, 8))
	_flood.advance(1.0)
	_check("8 列分舱进水按 6 列封顶", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 2.5 / 1.5))
	_rebuild_world()
	_set_scrap(4000)
	for x: int in [3, 2, 8, 9, 10, 11]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	var wide: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_check("十列舱仍按真实容量存水", wide.total_columns == 10 and is_equal_approx(wide.capacity_factor, 2.5))
	_hazards.spawn_at(&"leak", Vector2i(5, 8))
	_flood.advance(1.0)
	_check("十列舱漏水与预估速率一致", is_equal_approx(wide.level, 2.5 / 1.5) and is_equal_approx(_flood.get_compartment_net_rate(wide.id), wide.level))
	_flood.inject_window_surge(Vector2i(1, 7))
	_check("十列舱破窗同样按六列稀释", is_equal_approx(wide.level, 22.5 / 1.5))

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
	_check("通电抽水泵 1 秒排水 2.0%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 48.0))
	_flood.advance(2.0)
	_check("通电抽水泵 3 秒累计排水 6.0%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 44.0))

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
	_check("白昼抽水泵继续排水", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 48.0))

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
	_check("电源所在分舱 >= 65% 立即跳闸", _flood.is_power_tripped())
	_check("跳闸信号已广播", _trip_count > 0)
	_check("顶栏弹出跳闸警示", _hud.get_alert_text() == "电源跳闸或水泵短路！在故障设备旁按住 E 复位")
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
	_check("白昼抽水泵继续排干", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 18.0))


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


# —— M2 Step 2b-1：y_slab 连爬无卡顿、梯口楼层吸附、半空离梯自然下落 ——

func _test_ladder_2b1_feel() -> void:
	print("[step2b-1 y_slab 跨层与梯口吸附/离梯闭环]")

	# 1. 经过 y_slab 夹层 + 旁侧挑高开口/承重舱壁时，W/S 连续跨越多层匀速无卡顿。
	_rebuild_world()
	_set_scrap(4000)
	_check("架设一层梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("加盖二层 (4,5)", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("加盖二层 (5,5)", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("加盖二层 (6,5)", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("拆 (5,6) 打通挑高开口", _controller._try_remove_m2(Vector2i(5, 6)))
	_check("架设二层梯子 (4,3)", _controller._try_build_ladder(Vector2i(4, 3)))
	_check("加盖三层 (4,2)", _controller._try_build_upper_deck(Vector2i(4, 2)))
	_check("加盖三层 (5,2)", _controller._try_build_upper_deck(Vector2i(5, 2)))
	_check("加盖三层 (6,2)", _controller._try_build_upper_deck(Vector2i(6, 2)))
	_check("(6,3) 改建为承重舱壁 HULL_WALL", _controller._try_build_hull_wall(Vector2i(6, 3)))
	_check("(5,6) 确认为 ATRIUM_OPEN", _grid.get_cell_type(Vector2i(5, 6)) == GridModel.CellType.ATRIUM_OPEN)
	_check("(6,3) 确认为 HULL_WALL", _grid.get_cell_type(Vector2i(6, 3)) == GridModel.CellType.HULL_WALL)

	_player.set_active(true)
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_check("位于底层梯列 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))

	_player.set_climb_hold(-1)
	var up_stalls: int = 0
	for _frame: int in range(200):
		var prev_y: float = _player.position.y
		_player.advance(0.016)
		if _player.get_grid_cell() == Vector2i(4, 2) and not _player.is_moving():
			break
		if _player.position.y >= prev_y - 0.01:
			up_stalls += 1
	_check("旁侧有挑高与舱壁时 W 连续跨层直达三层 (4,2)", _player.get_grid_cell() == Vector2i(4, 2))
	_check("连续上爬经过 y_slab 无任何卡顿帧", up_stalls == 0)

	_player.set_climb_hold(1)
	var down_stalls: int = 0
	for _frame: int in range(200):
		var prev_y: float = _player.position.y
		_player.advance(0.016)
		if _player.get_grid_cell() == Vector2i(4, 8) and not _player.is_moving():
			break
		if _player.position.y <= prev_y + 0.01:
			down_stalls += 1
	_player.set_climb_hold(0)
	_check("按住 S 连续跨层下梯直达一层 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))
	_check("连续下爬经过 y_slab 无任何卡顿帧", down_stalls == 0)

	# 2. 梯口楼层吸附容错（偏移约 0.3–0.4 格时按 A/D 自动吸附到目标地板平面并横向迈出）。
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_controller._try_build_upper_deck(Vector2i(6, 5))
	_player.set_active(true)
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_check("停在过渡行梯子 (4,6)", _player.get_grid_cell() == Vector2i(4, 6))

	# 2a. 向二层上爬中途距 (4,5) 约 0.35 格时按右键（D）：触发楼层吸附并走到 (5,5)。
	_check("开始向上爬往二层 (4,5)", _player.try_move(Vector2i(0, -1)))
	_player.advance(0.19)
	var offset_to_deck1: float = (_player.position.y - _player._cell_to_position(Vector2i(4, 5)).y) / float(_grid.cell_size)
	_check("偏移处于 0.3~0.4 格容差区间", offset_to_deck1 >= 0.30 and offset_to_deck1 <= 0.40)
	_check("偏移 0.35 格时按右键触发楼层吸附", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("吸附并走出到达二层地板 (5,5)", _player.get_grid_cell() == Vector2i(5, 5) and not _player.is_moving())
	_check("吸附后脚部准确对齐二层地板平面", is_equal_approx(_player.position.y, _player._cell_to_position(Vector2i(5, 5)).y))
	_check("切回行走状态后可继续右行到 (6,5)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("顺利走到 (6,5)", _player.get_grid_cell() == Vector2i(6, 5))

	# 2b. 向一层下爬中途距 (4,8) 约 0.35 格时按右键：吸附落回一层地板 (5,8)。
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, 1))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, 1))
	_player.advance(2.0)
	_check("位于一层梯井 (4,7)", _player.get_grid_cell() == Vector2i(4, 7))
	_check("开始向下爬往一层 (4,8)", _player.try_move(Vector2i(0, 1)))
	_player.advance(0.19)
	var offset_to_deck0: float = (_player._cell_to_position(Vector2i(4, 8)).y - _player.position.y) / float(_grid.cell_size)
	_check("距一层地板偏移处于 0.3~0.4 格区间", offset_to_deck0 >= 0.30 and offset_to_deck0 <= 0.40)
	_check("距一层 0.35 格时按右键触发楼层吸附", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("吸附并走出到达一层地板 (5,8)", _player.get_grid_cell() == Vector2i(5, 8) and not _player.is_moving())
	_check("吸附后脚部准确对齐一层地板平面", is_equal_approx(_player.position.y, _player._cell_to_position(Vector2i(5, 8)).y))

	# 2c. 吸附方向正对隔墙 PARTITION 时拒绝穿墙且保持继续爬梯响应。
	_controller.set_phase(GameCycle.Phase.DAY)
	_grid.set_cell_type(Vector2i(5, 5), GridModel.CellType.PARTITION)
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_check("开始上爬靠近隔墙行", _player.try_move(Vector2i(0, -1)))
	_player.advance(0.19)
	_check("吸附方向正对隔墙 PARTITION 时拒绝穿墙", not _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("被隔墙拒绝后仍继续爬达 (4,5)", _player.get_grid_cell() == Vector2i(4, 5))

	# 3. 半空/非楼层格（挑高梯井格与 y_slab 旁邻挑高开口）按 A/D 脱离下落，不再僵死。
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_controller._try_remove_m2(Vector2i(5, 6))
	_player.set_active(true)
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_check("停在挑高梯井半空 (4,7)", _player.get_grid_cell() == Vector2i(4, 7))

	# 3a. 左侧 (3,7) 是船体最外缘舷窗 WINDOW 且 (3,8) 是 VOID：拒绝穿窗且不掉进海里，仍可继续爬梯。
	_check("半空左侧正对实心舷窗 WINDOW 时拒绝穿墙", not _player.try_move(Vector2i(-1, 0)))
	_check("被舷窗阻挡后仍停在梯井 (4,7)", _player.get_grid_cell() == Vector2i(4, 7))
	_check("被阻挡后仍可即时向上爬到 (4,6)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("到达 y_slab 梯格 (4,6)", _player.get_grid_cell() == Vector2i(4, 6))

	# 3b. 在 y_slab 梯格 (4,6) 旁邻挑高开口 (5,6) 按右键：主动松梯脱离并自然落回底层地板 (5,8)。
	_check("y_slab 旁邻挑高开口按右键主动松梯脱离", _player.try_move(Vector2i(1, 0)))
	_check("进入离梯重力下落状态", _player.is_falling() and _player.is_moving())
	var fall_frames: int = 0
	var moved_right_while_falling: bool = false
	var moved_down_while_falling: bool = false
	var init_pos: Vector2 = _player.position
	for _frame: int in range(180):
		_player.advance(0.016)
		fall_frames += 1
		if _player.position.x > init_pos.x + 1.0:
			moved_right_while_falling = true
		if _player.position.y > init_pos.y + 1.0:
			moved_down_while_falling = true
		if not _player.is_falling() and not _player.is_moving():
			break
	_check("下落过程中先产生轻度横向位移并受重力下坠", moved_right_while_falling and moved_down_while_falling)
	_check("从 y_slab 脱离后自然落回底层地板 (5,8)", _player.get_grid_cell() == Vector2i(5, 8) and fall_frames < 180)
	_check("落地后站稳且位置精确对齐地板", _player.is_on_solid_cell() and is_equal_approx(_player.position.y, _player._cell_to_position(Vector2i(5, 8)).y))
	_check("落地后可立即向左走回梯底 (4,8)", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("回到梯底 (4,8) 并可重新起爬", _player.get_grid_cell() == Vector2i(4, 8) and _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("重新爬回梯井 (4,7)", _player.get_grid_cell() == Vector2i(4, 7))

	# 3c. 在挑高半空梯井 (4,7) 按右键：直接松梯落回下方地板 (5,8)，绝不僵停在半空。
	_check("在挑高半空梯井 (4,7) 按右键脱离梯子", _player.try_move(Vector2i(1, 0)))
	_check("进入重力下落状态", _player.is_falling())
	_player.advance(2.0)
	_check("半空梯井脱离后顺利落回地板 (5,8)", _player.get_grid_cell() == Vector2i(5, 8) and not _player.is_falling())

	# 3d. y_slab 旁邻为承重舱壁 HULL_WALL 时拒绝横穿，但上下爬梯保持即时响应。
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_check("在 (5,6) 改建承重舱壁 HULL_WALL", _controller._try_build_hull_wall(Vector2i(5, 6)))
	_player.set_active(true)
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_player.try_move(Vector2i(0, -1))
	_player.advance(2.0)
	_check("停在 y_slab 梯格 (4,6)", _player.get_grid_cell() == Vector2i(4, 6))
	_check("旁邻为承重舱壁 HULL_WALL 时拒绝穿墙", not _player.try_move(Vector2i(1, 0)))
	_check("被 HULL_WALL 拒绝后仍可即时上爬二层 (4,5)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("顺利上达二层 (4,5)", _player.get_grid_cell() == Vector2i(4, 5))
	_player.set_active(false)


## M2 Step 2b-2 —— 覆盖室外梯子建上层后的分舱合并与水位守恒验证。
func _test_upper_over_ladder_flood_merge() -> void:
	print("[step2b-2 覆盖梯子建上层后的分舱合并与水位迁移]")
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_ladder(Vector2i(6, 6))
	_controller._try_build_upper_deck(Vector2i(6, 5))
	_flood.set_level_at(Vector2i(4, 5), 40.0)
	var before_comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 5))
	var before_raw: float = before_comp.level * before_comp.capacity_factor
	_check("扩建前 (4,5) 与 (6,5) 属于不同分舱", before_comp.id != _flood.get_compartment_at(Vector2i(6, 5)).id)

	# 在中间列 (5,6) 先有梯子（并模拟室外梯占位 (5,4..5)），再扩建上层 (5,5)。
	_controller._try_build_ladder(Vector2i(5, 6))
	_grid.set_cell_type(Vector2i(5, 4), GridModel.CellType.LADDER)
	_grid.set_cell_type(Vector2i(5, 5), GridModel.CellType.LADDER)
	_check("中间列允许上层扩建覆盖已有梯子", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("新建列仍保留过渡梯 (5,6)", _grid.is_ladder(Vector2i(5, 6)))
	# 因为 (5,4..5) 原本有梯子，未生成隔墙，三列直接合拢为同一二层分舱且总水量守恒。
	var comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 5))
	_check("覆盖梯子后 (4,5)(5,5)(6,5) 合并进同一分舱", comp != null and comp.total_columns == 3)
	_check("合并后各列水位一致且总水量守恒",
		is_equal_approx(_flood.get_level_at(Vector2i(4, 5)), _flood.get_level_at(Vector2i(6, 5))) \
		and is_equal_approx(comp.level * comp.capacity_factor, before_raw))


## M2 Step 2b-3 —— 破窗贴图修复/黎明复原同步 + 凹字形外舷窗与内化墙逻辑一致校验。
func _test_broken_window_sync_and_exterior_adjacency() -> void:
	print("[step2b-3 破窗复原与外舷窗邻接判定]")
	_rebuild_world()
	_set_scrap(4000)

	# 1. 修好撞窗危机瞬间，GridView 破窗贴图立即复原为 porthole_window。
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("外缘舷窗 (3,7) 刷出撞窗危机", _hazards.spawn_at(&"window_threat", Vector2i(3, 7)))
	_check("危机触发后视图进入破损态", _view.is_cell_broken_window(Vector2i(3, 7)) and _view.get_cell_art_key(Vector2i(3, 7)) == "porthole_window_broken")
	_check("玩家修好破窗危机", _hazards.repair_near(Vector2i(4, 7), 10.0))
	_check("修好瞬间破窗标记清零", not _view.is_cell_broken_window(Vector2i(3, 7)))
	_check("修好瞬间贴图恢复 porthole_window", _view.get_cell_art_key(Vector2i(3, 7)) == "porthole_window")

	# 2. 夜间结束进入黎明结算/白昼时，残留破窗与漏水一律同步清理，绝不在白昼留假破窗。
	_check("右外缘舷窗 (8,7) 刷出撞窗危机", _hazards.spawn_at(&"window_threat", Vector2i(8, 7)))
	_check("底层甲板 (5,8) 刷出漏水危机", _hazards.spawn_at(&"leak", Vector2i(5, 8)))
	_check("夜间破窗态与漏水贴图已激活", _view.is_cell_broken_window(Vector2i(8, 7)) and _view.has_leak_art(Vector2i(5, 8)))
	_hazards.set_phase(GameCycle.Phase.SUMMARY)
	EventBus.phase_changed.emit(GameCycle.Phase.SUMMARY, GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.DAY)
	EventBus.phase_changed.emit(GameCycle.Phase.DAY, GameCycle.Phase.SUMMARY)
	_check("黎明后危机队列清空", _hazards.get_active_count() == 0)
	_check("黎明后破窗标记同步清零", not _view.is_cell_broken_window(Vector2i(8, 7)))
	_check("黎明后贴图恢复完好 porthole_window", _view.get_cell_art_key(Vector2i(8, 7)) == "porthole_window")
	_check("黎明后破洞漏水贴图同步撤除", not _view.has_leak_art(Vector2i(5, 8)))

	# 3. 凹字形双翼甲板与扩建包夹内化：视觉有窗 = 逻辑可破窗，包夹后禁止爆破窗。
	_controller.set_phase(GameCycle.Phase.DAY)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(3, 5))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_ladder(Vector2i(8, 6))
	_controller._try_build_upper_deck(Vector2i(7, 5))
	_controller._try_build_upper_deck(Vector2i(8, 5))
	# 模拟凹字形内侧临海墙窗口 (5,4)：左邻实体 (4,4)，右邻空天 VOID (6,4)。
	_grid.set_cell_type(Vector2i(5, 4), GridModel.CellType.WINDOW)
	_view.refresh_cells()
	_check("凹字形内侧临海墙 (5,4) 保持 porthole_window", _view.get_cell_art_key(Vector2i(5, 4)) == "porthole_window")
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("凹字形内侧临海窗 (5,4) 逻辑可刷撞窗", _hazards.spawn_at(&"window_threat", Vector2i(5, 4)))
	_hazards.clear_all_hazards()
	_check("clear_all_hazards 后 (5,4) 立即复原完好窗", not _view.is_cell_broken_window(Vector2i(5, 4)))

	# 右翼合拢包夹 (6,4..5) 后，原本的 (5,4) 若仍是 WINDOW 标记，视觉退化为 hull_wall 且逻辑拒绝破窗。
	_grid.set_cell_type(Vector2i(6, 4), GridModel.CellType.FLOOR)
	_grid.set_cell_type(Vector2i(6, 5), GridModel.CellType.FLOOR)
	_view.refresh_cells()
	_check("左右被实体船舱包夹后 (5,4) 视觉转为 hull_wall", _view.get_cell_art_key(Vector2i(5, 4)) == "hull_wall")
	_check("左右被包夹的内化窗 (5,4) 逻辑拒绝刷撞窗", not _hazards.spawn_at(&"window_threat", Vector2i(5, 4)))

	# 正式扩建吞并旧外窗 (3,7)：旧窗变 FLOOR，不再允许刷撞窗。
	_rebuild_world()
	_set_scrap(4000)
	_check("初始左外缘舷窗为 (3,7)", _grid.get_cell_type(Vector2i(3, 7)) == GridModel.CellType.WINDOW)
	_check("横向扩建 (3,8)", _controller._try_expand_deck(Vector2i(3, 8)))
	_check("扩建包入后 (3,7) 转为 FLOOR", _grid.get_cell_type(Vector2i(3, 7)) == GridModel.CellType.FLOOR)
	_check("外缘舷窗外推到 (2,7)", _grid.get_cell_type(Vector2i(2, 7)) == GridModel.CellType.WINDOW)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("扩建包入的旧外窗 (3,7) 不再允许刷撞窗", not _hazards.spawn_at(&"window_threat", Vector2i(3, 7)))


## P0 热修 —— 跳闸按住 E 连续合闸（修后不松手/边界容错/防舀水抢占）+ >=65% 积水可见 + ATRIUM_OPEN 左上角标签定位。
func _test_p0_power_water_atrium_hotfix() -> void:
	print("[p0 水电闭环热修]")
	_rebuild_world()
	_set_scrap(4000)

	# 1. 修完塞钱箱旁破洞后不松手，无缝切入 1.2s 合闸（不被高水位舀水抢占 E）。
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_player.set_active(true)
	_check("走到塞钱箱左侧 (6,8)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("主角停在 (6,8)", _player.get_grid_cell() == Vector2i(6, 8))
	_check("在 (6,8) 刷出破洞漏水", _hazards.spawn_at(&"leak", Vector2i(6, 8)))
	_flood.set_level_at(Vector2i(6, 8), 70.0)
	_flood.advance(0.1)
	_check("水位 >= 65% 触发跳闸", _flood.is_power_tripped())

	# 先按住 E 修好破洞（3.0s），期间合闸不得抢跑，且不得触发舀水。
	_player.hold_interact(1.5)
	_check("修破洞期间合闸进度保持 0", is_equal_approx(_flood.get_breaker_reset_progress(), 0.0))
	_check("修破洞期间不触发舀水", not _player.is_bailing())
	_player.hold_interact(1.6)
	_check("破洞修好清除", _hazards.get_active_count() == 0)

	# 模拟全程未松开 E：直接继续 hold_interact，应当立即切入合闸而非舀水。
	var level_before_reset: float = _flood.get_level_at(Vector2i(6, 8))
	_player.hold_interact(0.6)
	_check("修完不松 E 立刻启动合闸读条（50%）", is_equal_approx(_flood.get_breaker_reset_progress(), 0.5))
	_check("合闸优先于高水位手动舀水（不抢 E）", not _player.is_bailing() and is_equal_approx(_flood.get_level_at(Vector2i(6, 8)), level_before_reset))
	_view.refresh_breaker_progress()
	_check("合闸读条 UI 比例同步为 50%", is_equal_approx(_view.get_breaker_progress_ratio(), 0.5))
	_player.hold_interact(0.6)
	_check("按满 1.2s 成功合闸恢复供电", not _flood.is_power_tripped())

	# 2. 涉水缓步边界容错：从 (5,8) 涉水向 (6,8) 移动且身体中心刚进入 (6,8) 边缘时即可合闸；离远 (4,8) 不触发。
	_flood.advance(16.0)
	_check("缓冲耗尽再次跳闸", _flood.is_power_tripped())
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_check("回到 (5,8)", _player.get_grid_cell() == Vector2i(5, 8))
	_player.position.x = float(6 * _grid.cell_size) - float(_player._body_size.x) * 0.25
	_check("涉水跨格边缘触发贴近合闸容错", _flood.hold_breaker_reset_near(_player.get_grid_cell(), _player.get_body_center(), 0.6))
	_check("边缘位置累计合闸进度 50%", is_equal_approx(_flood.get_breaker_reset_progress(), 0.5))
	_player.position = _player._cell_to_position(Vector2i(4, 8))
	_player._cell = Vector2i(4, 8)
	_check("退回远处 (4,8) 中断合闸并归零", not _flood.hold_breaker_reset_near(_player.get_grid_cell(), _player.get_body_center(), 0.2))
	_check("离开范围后合闸进度清零不卡死", is_equal_approx(_flood.get_breaker_reset_progress(), 0.0))

	# 3. 停电期间（>=65% ~ 80%）底层蓝色积水与水面线清晰可见且层级高于停电遮罩。
	var comp_id: int = _flood.get_compartment_at(Vector2i(5, 8)).id
	_check("停电遮罩已激活", _view.is_power_outage_shown())
	_check("停电瞬间积水层 Z-index 高于停电遮罩", _view.get_water_layer_z() > _view.get_outage_layer_z())
	_check("合闸警示与读条层 Z-index 高于水位与遮罩", _view.get_breaker_layer_z() > _view.get_water_layer_z() and _view.get_breaker_layer_z() > _view.get_outage_layer_z())
	_check("白盒玩家 Z-index 高于水位与停电遮罩", _player.z_index > _view.get_water_layer_z())
	_check("停电瞬间底层积水矩形依然可见", _view.has_visible_water_rect(comp_id))
	_check("停电瞬间水面高光线依然可见", _view.has_visible_water_surface_line(comp_id))
	var h_70: float = (_view._water_rects[comp_id][0] as ColorRect).size.y
	_flood.set_level_at(Vector2i(5, 8), 80.0)
	var h_80: float = (_view._water_rects[comp_id][0] as ColorRect).size.y
	_check("水位从 70% 涨向 80% 时水面高度持续上升", h_80 > h_70)

	# 4. 左上角改建为 ATRIUM_OPEN 挑高合并后（含上层遮盖），水位 % 标签仍可见且锚定在真实舱室左上角。
	_controller.set_phase(GameCycle.Phase.DAY)
	_hazards.set_phase(GameCycle.Phase.DAY)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_controller._try_build_ladder(Vector2i(7, 6))
	for x: int in [4, 5, 6, 7]:
		_controller._try_build_upper_deck(Vector2i(x, 5))
	_controller._try_build_ladder(Vector2i(7, 3))
	for x: int in [4, 5, 6, 7]:
		_controller._try_build_upper_deck(Vector2i(x, 2))
	_check("把分舱左上角 (4,6) 改建为 ATRIUM_OPEN 挑高", _controller._try_remove_m2(Vector2i(4, 6)))
	_check("(4,6) 确认为 ATRIUM_OPEN", _grid.get_cell_type(Vector2i(4, 6)) == GridModel.CellType.ATRIUM_OPEN)

	var merged_comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 6))
	_check("挑高合并后分舱包含 (4,6)", merged_comp != null)
	_flood.set_level_at(Vector2i(4, 6), 45.0)
	var badge: Label = _view._water_labels.get(merged_comp.id, null) as Label
	_check("挑高合并后水位百分比标签仍然存在且可见", badge != null and is_instance_valid(badge) and badge.visible)
	_check("水位百分比文案准确显示 45%", _view.get_water_label_text(merged_comp.id) == "45%")
	_check("水位标签层 Z-index 高于结构贴图与水体", _view.get_water_label_layer_z() > 20 and _view.get_water_label_layer_z() > _view.get_water_layer_z())
	var label_pos: Vector2 = _view.get_water_label_position(merged_comp.id)
	var expected_min_x: float = float(4 * _grid.cell_size)
	_check("异形挑高分舱百分比标签锚定在二层真实左上列 x=4（不漂到外侧 VOID x=2）",
		label_pos.x >= expected_min_x and label_pos.x < expected_min_x + float(_grid.cell_size))


## N1 夜间水电决策信息与交互意图打磨：空间距离优先 E 键仲裁 + 同格等距合闸破平 + 净速率趋势 + 15s 缓冲读数。
func _test_n1_spatial_arbitration_trend_and_buffer() -> void:
	print("[n1 空间意图仲裁 / 净趋势 / 过载缓冲]")

	# 1. 停电时塞钱箱 (7,8) 与破洞 (6,8) 分处相邻格：离谁更近先响应谁。
	_rebuild_world()
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_player.set_active(true)
	_check("在 (6,8) 刷出破洞", _hazards.spawn_at(&"leak", Vector2i(6, 8)))
	_flood.set_level_at(Vector2i(6, 8), 72.0)
	_flood.advance(0.1)
	_check("触发跳闸停电", _flood.is_power_tripped())

	# 1a. 灵梦站在塞钱箱同格 (7,8)：离塞钱箱更近 -> 优先合闸，破洞进度保持 0。
	_player.position = _player._cell_to_position(Vector2i(7, 8))
	_player._cell = Vector2i(7, 8)
	var intent_near_breaker: Dictionary = _player.resolve_interact_intent(_hazards)
	_check("靠近塞钱箱时意图为合闸", StringName(intent_near_breaker.get("kind", &"")) == &"breaker" and str(intent_near_breaker.get("label", "")) == "[E] 合闸")
	_player.hold_interact(0.6)
	_check("靠近塞钱箱时优先累计合闸进度 50%", is_equal_approx(_flood.get_breaker_reset_progress(), 0.5))
	_check("优先合闸期间破洞进度仍为 0", is_equal_approx((_hazards.get_active_hazards()[0] as Interactable).get_progress(), 0.0))

	# 1b. 灵梦移动到破洞同格 (6,8)：离破洞更近 -> 优先补洞，合闸进度清零不抢占。
	_player.position = _player._cell_to_position(Vector2i(6, 8))
	_player._cell = Vector2i(6, 8)
	var intent_near_leak: Dictionary = _player.resolve_interact_intent(_hazards)
	_check("靠近破洞时意图为堵漏", StringName(intent_near_leak.get("kind", &"")) == &"hazard" and str(intent_near_leak.get("label", "")) == "[E] 堵漏")
	_player.hold_interact(1.5)
	_check("靠近破洞时优先修洞（50%）", is_equal_approx((_hazards.get_active_hazards()[0] as Interactable).get_progress(), 0.5))
	_check("优先修洞期间合闸进度保持 0 且不舀水", is_equal_approx(_flood.get_breaker_reset_progress(), 0.0) and not _player.is_bailing())

	# 2. 同格/等距重叠：塞钱箱 (7,8) 与破洞同格 (7,8) 重叠且停电时严格优先合闸，合闸完成不松 E 自动衔接补洞。
	_rebuild_world()
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_player.set_active(true)
	_check("在塞钱箱同格 (7,8) 刷出破洞", _hazards.spawn_at(&"leak", Vector2i(7, 8)))
	_flood.set_level_at(Vector2i(7, 8), 72.0)
	_flood.advance(0.1)
	_player.position = _player._cell_to_position(Vector2i(7, 8))
	_player._cell = Vector2i(7, 8)
	_check("同格重叠停电时优先意图为合闸", StringName(_player.resolve_interact_intent(_hazards).get("kind", &"")) == &"breaker")

	var leak_same: Interactable = _hazards.get_active_hazards()[0]
	_player.hold_interact(0.6)
	_check("同格重叠先推进合闸（50%），破洞保持 0", is_equal_approx(_flood.get_breaker_reset_progress(), 0.5) and is_equal_approx(leak_same.get_progress(), 0.0))
	_player.hold_interact(0.6)
	_check("按满 1.2s 先完成合闸恢复供电", not _flood.is_power_tripped())
	_check("合闸阶段未修完破洞且未被舀水抢占", _hazards.get_active_count() == 1 and not _player.is_bailing())

	# 不松 E 继续按住：立刻自动衔接补洞，同样不被高水位舀水抢占。
	var level_before_chain: float = _flood.get_level_at(Vector2i(7, 8))
	_player.hold_interact(1.5)
	_check("合闸后不松 E 自动衔接修洞（50%）", is_equal_approx(leak_same.get_progress(), 0.5))
	_check("衔接修洞期间不被高水位舀水抢占", not _player.is_bailing() and is_equal_approx(_flood.get_level_at(Vector2i(7, 8)), level_before_chain))
	_player.hold_interact(1.6)
	_check("继续按住 E 修好同格破洞", _hazards.get_active_count() == 0)

	# 3. 相邻格等距（差值 <= 0.15 * cell_size）且停电时优先合闸。
	_rebuild_world()
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_player.set_active(true)
	_check("在 (5,8) 刷出破洞", _hazards.spawn_at(&"leak", Vector2i(5, 8)))
	_flood.set_level_at(Vector2i(6, 8), 72.0)
	_flood.advance(0.1)
	# 灵梦站在 (6,8) 正中心，到 (5,8) 中心与 (7,8) 中心水平距离均为 64px（差值为 0 <= 0.15 * 64）。
	_player.position = _player._cell_to_position(Vector2i(6, 8))
	_player._cell = Vector2i(6, 8)
	_check("等距位置且停电时优先合闸", StringName(_player.resolve_interact_intent(_hazards).get("kind", &"")) == &"breaker")

	# 4. 分舱净水位趋势查询 + 15s 过载缓冲倒计时随 dt 准确递减与显示。
	_rebuild_world()
	_set_scrap(500)
	var comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("无进水无排水时净速率为 0 且趋势持平", is_equal_approx(_flood.get_compartment_net_rate(comp.id), 0.0) and _flood.get_compartment_trend(comp.id) == 0)

	_check("刷出 1 个破洞", _hazards.spawn_at(&"leak", Vector2i(5, 8)))
	_check("纯进水时净速率为 +2.5%/s 且趋势为上升 ▲ (1)",
		is_equal_approx(_flood.get_compartment_net_rate(comp.id), 2.5) and _flood.get_compartment_trend(comp.id) == 1)
	_view.refresh_water()
	_check("纯进水时视图显示 ▲", _view.get_water_trend_text(comp.id) == "▲")

	_check("放置 1 台抽水泵对抗进水", _place_block(&"pump_1x1", Vector2i(6, 8)))
	comp = _flood.get_compartment_at(Vector2i(5, 8))
	_flood.set_level_at(Vector2i(5, 8), 40.0)
	_check("1 破洞(2.5) + 1 台泵(2.0)：净速率 +0.5%/s 且趋势仍为上升 ▲ (1)",
		is_equal_approx(_flood.get_compartment_net_rate(comp.id), 0.5) and _flood.get_compartment_trend(comp.id) == 1)
	_view.refresh_water()
	_check("1 破洞 + 1 台泵时视图显示 ▲", _view.get_water_trend_text(comp.id) == "▲")

	_flood.manual_bail(Vector2i(5, 8), 0.1)
	_check("1 台泵(2.0) + 手动舀水(4.0) 对抗 1 破洞(2.5)：净速率 -3.5%/s 且趋势为下降 ▼ (-1)",
		is_equal_approx(_flood.get_compartment_net_rate(comp.id), -3.5) and _flood.get_compartment_trend(comp.id) == -1)
	_view.refresh_water()
	_check("1 泵 + 手动舀水压过进水时视图显示 ▼", _view.get_water_trend_text(comp.id) == "▼")
	_flood.clear_manual_bail()
	_hazards.clear_all_hazards()
	_check("0 破洞 + 1 台泵：净速率 -2.0%/s 且趋势为下降 ▼ (-1)",
		is_equal_approx(_flood.get_compartment_net_rate(comp.id), -2.0) and _flood.get_compartment_trend(comp.id) == -1)

	# 15s 过载缓冲倒计时读数随 dt 精确递减（HUD + 塞钱箱上方胶囊）。
	_flood.set_level_at(Vector2i(5, 8), 72.0)
	_flood.advance(0.1)
	_check("高水位跳闸", _flood.is_power_tripped())
	_player.set_active(true)
	_player.position = _player._cell_to_position(Vector2i(7, 8))
	_player._cell = Vector2i(7, 8)
	_player.hold_interact(1.2)
	_check("合闸后激活 15.0s 过载缓冲", not _flood.is_power_tripped() and is_equal_approx(_flood.get_overload_buffer_timer(), 15.0))
	_flood.set_level_at(Vector2i(5, 8), 60.0)
	_flood.advance(2.6)
	_check("推进 2.6s 后缓冲精确剩 12.4s", is_equal_approx(_flood.get_overload_buffer_timer(), 12.4))
	_check("HUD 清晰显示 12.4s 过载缓冲倒计时", _hud.get_alert_text().contains("12.4s"))
	_check("塞钱箱上方同步显示过载缓冲 12.4s", _view.is_breaker_buffer_visible() and _view.get_breaker_buffer_text().contains("12.4s"))


## N2 黎明水电结算明确化：无高危 vs 触发 >=80% 扣船体耐久的结算横幅与残余水位展示。
func _test_n2_dawn_settlement_hud() -> void:
	print("[n2 黎明水电结算反馈]")
	var packed: PackedScene = load("res://scenes/m2_sandbox.tscn") as PackedScene
	_check("N2 m2_sandbox 场景可加载", packed != null)
	if packed == null:
		return

	# 1. 安全过夜（水位 50% < 80%）：进入结算排去 60% 剩 20%，不扣耐久，HUD 明确提示。
	var sandbox_safe: Node = packed.instantiate()
	add_child(sandbox_safe)
	var cycle1: GameCycle = sandbox_safe.get_node("GameCycle") as GameCycle
	var flood1: FloodSystem = sandbox_safe.get("_flood") as FloodSystem
	var hud1: SandboxHud = sandbox_safe.get_node("Hud") as SandboxHud
	var hazards1: HazardManager = sandbox_safe.get_node("HazardManager") as HazardManager
	cycle1.force_next_phase()
	flood1.set_level_at(Vector2i(5, 8), 50.0)
	var hull_before1: int = hazards1.get_hull()
	cycle1.force_next_phase()
	_check("N2 安全水位进入 SUMMARY 阶段", cycle1.phase == GameCycle.Phase.SUMMARY)
	_check("N2 安全水位不触发泡水扣耐久", hazards1.get_hull() == hull_before1)
	_check("N2 HUD 黎明结算显示未达 80% 红线且排 60% 后余 20%",
		hud1.is_alert_visible() \
		and hud1.get_dawn_summary_text().contains("未达 80% 泡水红线") \
		and hud1.get_dawn_summary_text().contains("20%") \
		and hud1.get_dawn_summary_text().contains("供电正常"))
	sandbox_safe.free()

	# 2. 高危水位（85% >= 80%，残血 2/3）：进入结算真实扣 1 耐久（2 -> 1，HUD 同步显示 1/3），排 60% 剩 34% 且供电随黎明恢复。
	var sandbox_danger: Node = packed.instantiate()
	add_child(sandbox_danger)
	var cycle2: GameCycle = sandbox_danger.get_node("GameCycle") as GameCycle
	var flood2: FloodSystem = sandbox_danger.get("_flood") as FloodSystem
	var hud2: SandboxHud = sandbox_danger.get_node("Hud") as SandboxHud
	var hazards2: HazardManager = sandbox_danger.get_node("HazardManager") as HazardManager
	var view2: GridView = sandbox_danger.get_node("GridView") as GridView
	cycle2.force_next_phase()
	hazards2._hull = 2
	EventBus.hull_changed.emit(hazards2.get_hull(), hazards2.get_hull_max())
	flood2.set_level_at(Vector2i(5, 8), 85.0)
	flood2.advance(0.1)
	_check("N2-fix 夜间高水位已触发跳闸且停电遮罩激活", flood2.is_power_tripped() and view2.is_power_outage_shown())
	cycle2.force_next_phase()
	_check("N2-fix 残血 2/3 遇 >=80% 黎明真实扣 1 船体耐久至 1/3",
		bool(sandbox_danger.get("_dawn_flood_damaged")) and hazards2.get_hull() == 1)
	_check("N2-fix HUD 船体数字实时同步为 船体 1/3", hud2.get_hull_text() == "船体 1/3")
	_check("N2-fix 黎明排至 34% (<65%) 自动恢复供电且撤除停电遮罩",
		not flood2.is_power_tripped() and not view2.is_power_outage_shown())
	_check("N2 HUD 黎明结算明确警告 >=80% 扣 1 耐久、残余 34% 与供电已随黎明恢复",
		hud2.is_alert_visible() \
		and hud2.get_dawn_summary_text().contains("高水位 >=80% 触发泡水扣 1 船体耐久") \
		and hud2.get_dawn_summary_text().contains("34%") \
		and hud2.get_dawn_summary_text().contains("供电已随黎明恢复"))
	# 进入新白昼后清空黎明结算横幅。
	cycle2.force_next_phase()
	_check("N2 切入新白昼后清除黎明结算横幅", hud2.get_dawn_summary_text() == "")
	sandbox_danger.free()

	# 3. 满血 3/3 遇 >=80% 高水位进入黎明结算：同样真实扣 1 耐久至 2/3，不被过夜回血抵消。
	var sandbox_full: Node = packed.instantiate()
	add_child(sandbox_full)
	var cycle3: GameCycle = sandbox_full.get_node("GameCycle") as GameCycle
	var flood3: FloodSystem = sandbox_full.get("_flood") as FloodSystem
	var hud3: SandboxHud = sandbox_full.get_node("Hud") as SandboxHud
	var hazards3: HazardManager = sandbox_full.get_node("HazardManager") as HazardManager
	cycle3.force_next_phase()
	flood3.set_level_at(Vector2i(5, 8), 85.0)
	flood3.advance(0.1)
	cycle3.force_next_phase()
	_check("N2-fix 满血 3/3 遇 >=80% 黎明真实扣 1 耐久至 2/3",
		hazards3.get_hull() == 2 and hud3.get_hull_text() == "船体 2/3")
	sandbox_full.free()

	# 4. 二次跳闸后按住 E 推进 0.4s（未满 1.2s）随后松开：进度条与底层进度立即归零不僵死。
	_rebuild_world()
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_player.set_active(true)
	_player.position = _player._cell_to_position(Vector2i(7, 8))
	_player._cell = Vector2i(7, 8)
	_flood.set_level_at(Vector2i(5, 8), 72.0)
	_flood.advance(0.1)
	_player.hold_interact(1.2)
	_flood.advance(15.1)
	_check("N2-fix 15s 缓冲耗尽后触发二次跳闸", _flood.is_power_tripped())
	_player.hold_interact(0.4)
	_view.refresh_breaker_progress()
	_check("N2-fix 二次跳闸后按住 E 0.4s 进度条正常推进且可见",
		_flood.get_breaker_reset_progress() > 0.30 and _flood.get_breaker_reset_progress() < 0.40 and _view.is_breaker_progress_visible())
	# 松开 E 后（不再触发 hold_interact），推进 1-2 帧立即清零并隐藏进度条。
	_player.advance(0.016)
	_flood.advance(0.016)
	_view.refresh_breaker_progress()
	_check("N2-fix 松开 E 后合闸进度立即归零且隐藏读条",
		is_equal_approx(_flood.get_breaker_reset_progress(), 0.0) \
		and is_equal_approx(_view.get_breaker_progress_ratio(), 0.0) \
		and not _view.is_breaker_progress_visible())
	# 即使未调用 player.advance（无 repair_held 帧），仅推进 FloodSystem 2 帧也自动清零防僵死。
	_player.hold_interact(0.4)
	_flood.advance(0.016)
	_flood.advance(0.016)
	_view.refresh_breaker_progress()
	_check("N2-fix 无 repair_held 调用帧时 FloodSystem 下一帧自动清零防僵死",
		is_equal_approx(_flood.get_breaker_reset_progress(), 0.0) and not _view.is_breaker_progress_visible())


## N3 抽水泵数值重定位与单分舱限装 1 台约束（含多独立分舱与拆墙合并兼容）。
func _test_n3_pump_rebalance_and_compartment_limit() -> void:
	print("[n3 抽水泵重定位 / 单分舱限装]")
	_rebuild_world()
	_set_scrap(400)

	# 1. 新数值数学账：造价 15；1 洞+1 泵 = +0.5%/s；0 洞+1 泵 = -2.0%/s；1 泵+手动舀水 = -6.0%/s。
	_check("N3 抽水泵造价上调为 15 废料", _ops.get_furniture_cost(&"pump_1x1") == 15)
	var scrap_before_pump: int = _economy.get_scrap()
	_check("N3 核心分舱放置第 1 台抽水泵 (6,8) 成功", _place_block(&"pump_1x1", Vector2i(6, 8)))
	_check("N3 放置抽水泵准确扣除 15 废料", _economy.get_scrap() == scrap_before_pump - 15)

	var core_comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 8))
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_flood.set_level_at(Vector2i(5, 8), 40.0)
	_check("N3 在 (4,8) 刷出 1 个破洞", _hazards.spawn_at(&"leak", Vector2i(4, 8)))
	_check("N3 1 破洞(+2.5) + 1 泵(-2.0) 净速率 = +0.5%/s",
		is_equal_approx(_flood.get_compartment_net_rate(core_comp.id), 0.5))
	_flood.advance(2.0)
	_check("N3 推进 2.0s 水位按 +0.5%/s 上涨至 41.0%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 41.0))

	_hazards.clear_all_hazards()
	_check("N3 0 破洞 + 1 泵净速率 = -2.0%/s",
		is_equal_approx(_flood.get_compartment_net_rate(core_comp.id), -2.0))
	_flood.advance(2.0)
	_check("N3 推进 2.0s 水位按 -2.0%/s 下降至 37.0%", is_equal_approx(_flood.get_level_at(Vector2i(5, 8)), 37.0))

	_flood.manual_bail(Vector2i(5, 8), 0.5)
	_check("N3 1 泵(-2.0) + 手动舀水(-4.0) 合力净速率 = -6.0%/s",
		is_equal_approx(_flood.get_compartment_net_rate(core_comp.id), -6.0))
	_flood.clear_manual_bail()

	# 2. 同一分舱放置第 2 台抽水泵被拦截并返回中文提示（白昼模式）。
	_controller.set_phase(GameCycle.Phase.DAY)
	_hazards.set_phase(GameCycle.Phase.DAY)
	EventBus.phase_changed.emit(GameCycle.Phase.DAY, GameCycle.Phase.SUMMARY)
	_controller.set_mode(BuildController.BuildMode.FURNITURE)
	_controller.select_block(&"pump_1x1")
	var preview_dup: Dictionary = _controller.get_preview_state(Vector2i(4, 8))
	_check("N3 同分舱预览第 2 台抽水泵标红拦截",
		int(preview_dup["state"]) == BuildController.PreviewState.BAD \
		and StringName(preview_dup["reason"]) == BuildController.REASON_COMPARTMENT_HAS_PUMP)
	var scrap_before_reject: int = _economy.get_scrap()
	_check("N3 同分舱放置第 2 台抽水泵被拒绝", not _controller.place_at(Vector2i(4, 8)))
	_check("N3 被拒后不扣废料且 HUD 显示单舱限装文案",
		_economy.get_scrap() == scrap_before_reject and _hud.get_status_text().contains("该分舱已安装抽水泵"))

	# 3. 独立分舱互不影响，各自可装 1 台；合并含双泵的分舱不崩不删泵，但禁止再新增泵。
	_set_scrap(4000)
	_check("N3 架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("N3 建二层左舱 (4,5)(5,5)",
		_controller._try_build_upper_deck(Vector2i(4, 5)) and _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("N3 架右侧梯子 (7,6)", _controller._try_build_ladder(Vector2i(7, 6)))
	_check("N3 建二层右舱 (7,5) 并由 (6,5) 合拢生成隔墙",
		_controller._try_build_upper_deck(Vector2i(7, 5)) and _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("N3 二层合拢列 (6,5) 为隔墙 PARTITION", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.PARTITION)

	_check("N3 独立二层左舱 (5,5) 可安装 1 台抽水泵", _place_block(&"pump_1x1", Vector2i(5, 5)))
	_check("N3 独立二层左舱禁止再装第 2 台 (4,5)", not _place_block(&"pump_1x1", Vector2i(4, 5)))
	_check("N3 隔墙另一侧独立二层右舱 (7,5) 可各自安装 1 台抽水泵", _place_block(&"pump_1x1", Vector2i(7, 5)))

	_flood.set_level_at(Vector2i(5, 5), 30.0)
	_flood.set_level_at(Vector2i(7, 5), 30.0)
	var left_comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(5, 5))
	var right_comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(7, 5))
	var raw_total_before: float = left_comp.level * left_comp.capacity_factor + right_comp.level * right_comp.capacity_factor

	# 打通隔墙 (6,5) 合并两个含泵分舱：不崩溃、不强拆已建泵，水位守恒，且合并后禁止新增泵。
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("N3-fix 合并前左右独立分舱各自 1 台泵均生效",
		_flood.is_pump_cell_effective(Vector2i(5, 5)) \
		and _flood.is_pump_cell_effective(Vector2i(7, 5)) \
		and not _flood.is_pump_cell_redundant(Vector2i(5, 5)) \
		and not _flood.is_pump_cell_redundant(Vector2i(7, 5)))
	_check("三泵超载优先同层与正上方，左泵待机", _flood.power_status(Vector2i(5, 5)) == "超载" and _flood.get_compartment_net_rate(left_comp.id) == 0)
	_check("补建电源消除超载", _place_block(M2DeckOps.BREAKER_BOX_BLOCK_ID, Vector2i(4, 5)))
	var left_rate_before: float = _flood.get_compartment_net_rate(left_comp.id)
	var right_rate_before: float = _flood.get_compartment_net_rate(right_comp.id)
	_check("N3-fix 合并前左右两舱均按各自单泵 -2.0/capacity 独立抽水",
		is_equal_approx(left_rate_before, -2.0 / left_comp.capacity_factor) \
		and is_equal_approx(right_rate_before, -2.0 / right_comp.capacity_factor))

	_controller.set_phase(GameCycle.Phase.DAY)
	_hazards.set_phase(GameCycle.Phase.DAY)
	_check("N3 拆除隔墙 (6,5) 合并两分舱", _controller._try_remove_m2(Vector2i(6, 5)))
	var merged: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(6, 5))
	_check("N3 合并含双泵分舱保留全部 2 台已建泵且不崩溃", merged != null and merged.pump_count == 2)
	_check("N3 合并后水量守恒", is_equal_approx(merged.level * merged.capacity_factor, raw_total_before))
	_check("N3 合并后的双泵分舱禁止继续新增抽水泵 (6,5)", not _place_block(&"pump_1x1", Vector2i(6, 5)))

	# N3-fix：合并后生效泵数严格封顶 1 台（同层 x 较小者 (5,5) 生效，(7,5) 冗余待机）。
	_check("N3-fix 合并后生效泵数严格封顶为 1 台", _flood.get_compartment_effective_pump_count(merged.id) == 1)
	_check("N3-fix 合并后恰好只有 1 台生效（同层 x 较小者 (5,5) 生效，(7,5) 冗余待机）",
		_flood.is_pump_cell_effective(Vector2i(5, 5)) \
		and not _flood.is_pump_cell_effective(Vector2i(7, 5)) \
		and _flood.is_pump_cell_redundant(Vector2i(7, 5)) \
		and _flood.get_compartment_effective_pump_cell(merged.id) == Vector2i(5, 5))

	_flood.set_phase(GameCycle.Phase.NIGHT)
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_flood.set_level_at(Vector2i(5, 5), 40.0)
	var expected_cap_drain: float = -2.0 / merged.capacity_factor
	_check("N3-fix 合并舱净排水速率封顶为单泵 -2.0/capacity（而非双泵 -4.0）",
		is_equal_approx(_flood.get_compartment_net_rate(merged.id), expected_cap_drain))
	_flood.advance(2.0)
	_check("N3-fix 合并舱推进 2.0s 仅按单泵速率排水",
		is_equal_approx(_flood.get_level_at(Vector2i(5, 5)), 40.0 + expected_cap_drain * 2.0))

	_check("N3-fix 合并舱刷出 1 个破洞 (4,5)", _hazards.spawn_at(&"leak", Vector2i(4, 5)))
	var expected_net_with_leak: float = 0.5 / merged.capacity_factor
	_check("N3-fix 合并双泵舱遇 1 破洞仍按 +0.5/capacity 净上涨（不会被双泵压死在 0%）",
		is_equal_approx(_flood.get_compartment_net_rate(merged.id), expected_net_with_leak))
	var lv_before_leak_step: float = _flood.get_level_at(Vector2i(5, 5))
	_flood.advance(2.0)
	_check("N3-fix 推进 2.0s 水位按 +0.5/capacity 真实上涨",
		is_equal_approx(_flood.get_level_at(Vector2i(5, 5)), lv_before_leak_step + expected_net_with_leak * 2.0))

	# 补建隔墙重新隔回两分舱后，两台泵全部自动恢复生效。
	_hazards.clear_all_hazards()
	_grid.set_cell_type(Vector2i(6, 4), GridModel.CellType.PARTITION)
	_grid.set_cell_type(Vector2i(6, 5), GridModel.CellType.PARTITION)
	EventBus.grid_changed.emit()
	_check("N3-fix 重新补建隔墙后两台泵全部自动恢复生效",
		_flood.is_pump_cell_effective(Vector2i(5, 5)) \
		and _flood.is_pump_cell_effective(Vector2i(7, 5)) \
		and not _flood.is_pump_cell_redundant(Vector2i(5, 5)) \
		and not _flood.is_pump_cell_redundant(Vector2i(7, 5)))

	# 跨层挑高合并确定性优先级验证：底层 y=8 既有泵 (6,8) 优先于二层 y=5 泵 (5,5) 成为唯一生效泵。
	_controller.set_phase(GameCycle.Phase.DAY)
	_hazards.set_phase(GameCycle.Phase.DAY)
	_check("N3-fix 拆楼板 (5,6) 合并底层与二层左舱", _controller._try_remove_m2(Vector2i(5, 6)))
	var atrium_comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(6, 8))
	_check("N3-fix 跨层挑高合并优先选择更深楼层 y=8 的泵 (6,8) 生效，二层 (5,5) 待机",
		atrium_comp != null \
		and atrium_comp.pump_count == 2 \
		and atrium_comp.effective_pump_count == 1 \
		and _flood.is_pump_cell_effective(Vector2i(6, 8)) \
		and not _flood.is_pump_cell_effective(Vector2i(5, 5)))


## BUILD_PARTITION 分舱水位守恒与双泵分舱自动复工回归。
func _test_build_partition_flood_and_pump_recovery() -> void:
	print("[step2 build_partition 分舱水位守恒与冗余泵复工]")
	_rebuild_world()
	_set_scrap(4000)

	# 1. 含水大通舱（8 列 40% 水位）中间砌一堵 BUILD_PARTITION：切分为 2 个独立分舱，总水量守恒，左舱灌水不渗右舱。
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_flood.set_level_at(Vector2i(4, 8), 40.0)
	var wide_comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 8))
	var raw_before: float = wide_comp.level * wide_comp.capacity_factor
	_check("含水大通舱分舱前为 1 个分舱且水位 40%", _flood.get_compartment_count() == 1 and is_equal_approx(wide_comp.level, 40.0))

	_controller.set_phase(GameCycle.Phase.DAY)
	_check("白昼在大通舱中间 (5,8) 砌入 BUILD_PARTITION", _controller._try_build_partition(Vector2i(5, 8)))
	_check("隔墙落成后自动重算为 2 个水密分舱", _flood.get_compartment_count() == 2)
	var left_comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(4, 8))
	var right_comp: FloodSystem.Compartment = _flood.get_compartment_at(Vector2i(6, 8))
	_check("左右分舱各自独立且 id 不同", left_comp != null and right_comp != null and left_comp.id != right_comp.id)
	var raw_after: float = left_comp.level * left_comp.capacity_factor + right_comp.level * right_comp.capacity_factor
	_check("分舱后两侧保有原舱积水且总水量严格守恒（无清零无暴涨）",
		left_comp.level > 0.0 and left_comp.level < 100.0 \
		and right_comp.level > 0.0 and right_comp.level < 100.0 \
		and is_equal_approx(raw_after, raw_before))

	var right_level_before: float = right_comp.level
	var left_level_before: float = left_comp.level
	_flood.add_raw_water(Vector2i(4, 8), 10.0)
	_check("向左侧分舱灌水后仅左侧上涨，不渗入右侧分舱",
		left_comp.level > left_level_before and is_equal_approx(right_comp.level, right_level_before))

	# 2. 大通舱含 2 台泵（1 生效 + 1 超限待机），用 BUILD_PARTITION 隔开后两泵立刻全部复工。
	_rebuild_world()
	_set_scrap(4000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_controller._try_build_ladder(Vector2i(7, 6))
	_controller._try_build_upper_deck(Vector2i(7, 5))
	_controller._try_build_upper_deck(Vector2i(6, 5))
	_check("二层左泵 (5,5) 与右泵 (7,5) 放置成功",
		_place_block(&"pump_1x1", Vector2i(5, 5)) and _place_block(&"pump_1x1", Vector2i(7, 5)))
	_check("打通 (6,5) 合并为含 2 台泵的大通舱", _controller._try_remove_m2(Vector2i(6, 5)))
	_check("合并后左泵 (5,5) 生效、右泵 (7,5) 超限待机",
		_flood.is_pump_cell_effective(Vector2i(5, 5)) \
		and not _flood.is_pump_cell_effective(Vector2i(7, 5)) \
		and _flood.is_pump_cell_redundant(Vector2i(7, 5)))

	_check("在两泵之间 (6,5) 用 BUILD_PARTITION 砌墙隔开", _controller._try_build_partition(Vector2i(6, 5)))
	_check("砌墙隔开后两台泵立刻全部变为 is_pump_cell_effective() == true",
		_flood.is_pump_cell_effective(Vector2i(5, 5)) \
		and _flood.is_pump_cell_effective(Vector2i(7, 5)) \
		and not _flood.is_pump_cell_redundant(Vector2i(5, 5)) \
		and not _flood.is_pump_cell_redundant(Vector2i(7, 5)))


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  " + label)
