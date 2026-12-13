
extends Node
## M2 Step 1 / 1.5 / 1.6 / 1.7 专项自检：
## 废料经济 + 4×2 破板开局 + 动态扩建 + 舷窗外推 + 白昼无损拆建 +
## 状态机与数值漏洞修缮 + 舱内隔墙 PARTITION + 动态高上限船体 + 双轨修船 + 序列化接口 +
## 图连通性拆除校验 + 层间四态（楼板 / 梯子 / 承重舱壁 / 挑高开口）+
## 无跳跃高架平台 + 5 层动态加盖与视图自适应。
##
## 用法：godot --headless --path <项目目录> res://tests/test_m2_step1_selfcheck.tscn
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
var _catalog: Dictionary = {}

var _world_nodes: Array[Node] = []
var _scrap_events: int = 0
var _crushed_count: int = 0


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	EventBus.scrap_changed.connect(func(_s: int, _d: int, _r: StringName) -> void: _scrap_events += 1)
	EventBus.furniture_crushed.connect(_on_furniture_crushed)
	EventBus.grid_changed.connect(_on_grid_changed_sync)

	_config = ConfigLoader.load_dict(M2_CONFIG_PATH)
	_merged = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	_merged.merge(_config, true)

	_test_config()
	_test_initial_world()
	_test_economy()
	_test_expansion()
	_test_ladder_and_upper()
	_test_removal()
	_test_night_rewards()
	_test_night_lockdown()
	_test_spawn_point()
	_test_visual_cleanup()
	_test_removal_consistency()
	_test_ladder_removal()
	_test_day_timer()
	_test_leak_deck_scope()
	_test_no_build_on_actor()
	_test_leak_avoid_furniture()
	_test_slots_and_traits()

	# —— M2 Step 1.6 ——
	_test_hazard_clear_on_settlement()
	_test_no_ghost_refund()
	_test_no_teleport_on_new_day()
	_test_column_lock_and_windows()
	_test_partition_merge()
	_test_ground_furniture_rules()
	_test_leak_under_mat()
	_test_wall_mount_coexist()
	_test_dynamic_hull()
	_test_hull_repair_and_overnight()
	_test_serialize_roundtrip()
	_test_sandbox_scene()

	# —— M2 Step 1.7 ——
	_test_free_widening_and_five_decks()
	_test_disconnect_guard()
	_test_transition_states()
	_test_atrium_open()
	_test_platform()
	_test_platform_walk()
	_test_single_refund_upper_deck()
	_test_single_column_edge_windows()
	_test_bulkhead_2x2()
	_test_hud_layout()

	# —— M2 Step 1.7b ——
	_test_platform_chain_anchor()
	_test_stepped_windows()
	_test_preview_states()
	_test_ladder_top_clamp()
	await _test_hud_768_layout()

	# —— M2 Step 1.7c ——
	_test_atrium_lateral_support()
	_test_cabin_upper_platform()
	_test_no_airborne_transition()
	_test_window_impact_outermost_only()

	# —— M2 Step 1.7d ——
	_test_partition_single_column_seam()
	_test_partition_slab_guard()
	_test_remove_reason_text()

	# —— M2 Step 1.7e ——
	_test_per_column_built_columns()
	_test_platform_one_way()

	# —— M2 Step 1.7f ——
	_test_merge_partition_e2e()
	_test_platform_stack_e2e()

	# —— M2 Step 2b-2 ——
	_test_upper_over_existing_ladder_and_partition()

	# —— M2 Build Partition ——
	_test_build_partition()

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# —— 世界装配 ——

func _track(node: Node) -> void:
	add_child(node)
	_world_nodes.append(node)


func _dispose_world() -> void:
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

	_economy = ScrapEconomy.new()
	_track(_economy)
	_economy.setup(_config, true)

	var overrides: Dictionary = _config.get("blocks", {}) as Dictionary
	var extras: Array = _config.get("blocks_extra", []) as Array
	_catalog = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, overrides, extras)

	_controller = BuildController.new()
	_track(_controller)
	_controller.setup(_grid, _view, _catalog)
	_controller.setup_m2(_ops, _economy)
	_controller.set_phase(GameCycle.Phase.DAY)

	_cycle = GameCycle.new()
	_track(_cycle)
	_cycle.setup(_merged)
	_cycle.set_day_timer_enabled(bool(_config.get("day_timer_enabled", false)))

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

	_hud = SandboxHud.new()
	_track(_hud)
	_hud.setup(_catalog, _cycle)
	_hud.enable_m2(_config)
	_hud.set_selected_block(_controller.get_selected_id())
	_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap())


## 与 m2_sandbox 保持一致：网格变化时把最新的外缘舷窗同步给危机系统。
func _on_grid_changed_sync() -> void:
	if _hazards != null and is_instance_valid(_hazards) and _ops != null:
		_hazards.set_window_cells(_ops.get_window_cells())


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


## 某一行的舱内隔墙列（自检用）。
func _partition_columns(row: int) -> Array[int]:
	var columns: Array[int] = []
	for x: int in range(_grid.width):
		if _grid.get_cell_type(Vector2i(x, row)) == GridModel.CellType.PARTITION:
			columns.append(x)
	return columns


func _clear_cell(cell: Vector2i) -> void:
	for occupant: GridModel.Occupant in _grid.get_occupants_at(cell):
		_view.remove_block_visual(occupant.id)
		_grid.remove_occupant(occupant.id)


func _count_hazard_nodes() -> int:
	var total: int = 0
	for child: Node in _hazards.get_children():
		if child is Interactable:
			total += 1
	return total


func _on_furniture_crushed(_occupant_id: int, _cell: Vector2i) -> void:
	_crushed_count += 1


# —— 配置 ——

func _test_config() -> void:
	print("[config]")
	_check("m2_config 加载成功", not _config.is_empty())
	var grid_cfg: Dictionary = ConfigLoader.get_dict(_config, "grid")
	_check("画布 16×9", ConfigLoader.get_int(grid_cfg, "width", 0) == 16 and ConfigLoader.get_int(grid_cfg, "height", 0) == 9)
	var initial: Dictionary = ConfigLoader.get_dict(_config, "initial")
	_check("初始废料 20", ConfigLoader.get_int(initial, "initial_scrap", 0) == 20)
	var build: Dictionary = ConfigLoader.get_dict(_config, "build")
	_check("横向扩建 10 废料", ConfigLoader.get_int(build, "expand_deck_horizontal", 0) == 10)
	_check("梯子 8 废料", ConfigLoader.get_int(build, "build_ladder", 0) == 8)
	_check("上层甲板 12 废料", ConfigLoader.get_int(build, "build_upper_deck", 0) == 12)
	var furniture: Dictionary = ConfigLoader.get_dict(build, "furniture")
	_check("墙挂件成本 2", ConfigLoader.get_int(furniture, "wall_gear_1x1", 0) == 2)
	var refund: Dictionary = ConfigLoader.get_dict(_config, "refund")
	_check("家具 100% 返还", ConfigLoader.get_float(refund, "furniture", 0.0) == 1.0)
	_check("甲板 80% 返还", ConfigLoader.get_float(refund, "deck", 0.0) == 0.8)
	var night_reward: Dictionary = ConfigLoader.get_dict(_config, "night_reward")
	_check("夜修 +5", ConfigLoader.get_int(night_reward, "per_repair", 0) == 5)
	_check("过夜 +15", ConfigLoader.get_int(night_reward, "survive_night", 0) == 15)
	var decks_cfg: Dictionary = ConfigLoader.get_dict(_config, "decks")
	_check("底层承重底行 y=8", ConfigLoader.get_int(decks_cfg, "base_floor_row", 0) == 8)
	_check("层周期 3 行", ConfigLoader.get_int(decks_cfg, "row_period", 0) == 3)
	_check("最多 5 层", ConfigLoader.get_int(decks_cfg, "max_decks", 0) == 5)
	_check("承重舱壁成本 5", ConfigLoader.get_int(build, "build_hull_wall", 0) == 5)
	_check("高架平台成本 3", ConfigLoader.get_int(build, "build_platform", 0) == 3)
	_check("平台 80% 返还", ConfigLoader.get_float(refund, "platform", 0.0) == 0.8)
	_check("画布上方留白 6 行", ConfigLoader.get_int(grid_cfg, "top_extent", 0) == 6)
	var boundary: Dictionary = ConfigLoader.get_dict(_config, "boundary")
	_check("外缘保留 1 列", ConfigLoader.get_int(boundary, "reserve_edge_columns", 0) == 1)
	_check("已移除单梯悬挑上限", not boundary.has("max_ladder_cantilever"))
	var hull: Dictionary = ConfigLoader.get_dict(_config, "hull")
	_check("基础船体 3", ConfigLoader.get_int(hull, "base_hull_hp", 0) == 3)
	_check("每 2 列 +1", ConfigLoader.get_int(hull, "hull_hp_per_2_columns", 0) == 1)
	_check("船体硬上限 20", ConfigLoader.get_int(hull, "max_hull_hp_cap", 0) == 20)
	_check("修船成本 10", ConfigLoader.get_int(hull, "hull_repair_cost", 0) == 10)


# —— 开局世界 ——

func _test_initial_world() -> void:
	print("[initial]")
	_rebuild_world()
	_check("画布 16×9", _grid.width == 16 and _grid.height == 9)
	var core_ok: bool = true
	for y: int in range(7, 9):
		for x: int in range(4, 8):
			if _grid.get_cell_type(Vector2i(x, y)) != GridModel.CellType.FLOOR:
				core_ok = false
	_check("核心破板 4×2 全是地板", core_ok)
	_check("核心破板标记为不可拆", _ops.get_registry().is_core_cell(Vector2i(4, 8)) and _ops.get_registry().is_core_cell(Vector2i(7, 7)))
	_check("初始舷窗 (3,7)", _grid.get_cell_type(Vector2i(3, 7)) == GridModel.CellType.WINDOW)
	_check("初始舷窗 (8,7)", _grid.get_cell_type(Vector2i(8, 7)) == GridModel.CellType.WINDOW)
	_check("其余是虚空", _grid.get_cell_type(Vector2i(1, 1)) == GridModel.CellType.VOID and _grid.get_cell_type(Vector2i(14, 8)) == GridModel.CellType.VOID)
	_check("甲板列范围放宽为 x = 1..14", _ops.get_deck_column_range() == Vector2i(1, 14))
	_check("初始甲板列数 4", _ops.get_total_deck_columns() == 4)
	_check("开局 HUD 首帧显示船体 3/3", _hud.get_hull_text() == "船体 3/3")
	_check("开局 HUD 首帧显示废料 20", _hud.get_scrap_text() == "废料 20")


# —— 废料经济 ——

func _test_economy() -> void:
	print("[economy]")
	_rebuild_world()
	_check("初始余额 20", _economy.get_scrap() == 20)
	_check("可以负担 10", _economy.can_afford(10))
	_check("不能负担 21", not _economy.can_afford(21))
	_check("扣 10 成功", _economy.spend_scrap(10, ScrapEconomy.REASON_BUILD) and _economy.get_scrap() == 10)
	var before: int = _economy.get_scrap()
	_check("余额不足时扣款失败", not _economy.spend_scrap(11, ScrapEconomy.REASON_BUILD))
	_check("失败后余额不变", _economy.get_scrap() == before)
	_economy.add_scrap(5, ScrapEconomy.REASON_REFUND)
	_check("加 5 成功", _economy.get_scrap() == before + 5)
	_check("scrap_changed 有广播", _scrap_events > 0)


# —— 横向扩建 ——

func _test_expansion() -> void:
	print("[expand]")
	_rebuild_world()
	_set_scrap(40)
	var before: int = _economy.get_scrap()
	_check("初始废料够扩建", before >= 10)
	_check("右侧扩建 (8,8) 合法", _ops.check_expand_deck(0, 8) == M2DeckOps.OK)
	_check("左侧扩建 (3,8) 合法", _ops.check_expand_deck(0, 3) == M2DeckOps.OK)
	_check("越界列 0 被拒", _ops.check_expand_deck(0, 0) == M2DeckOps.ERR_OUT_OF_BOUNDS)
	_check("放宽后列 1 脱离越界限制（仅未相邻）", _ops.check_expand_deck(0, 1) == M2DeckOps.ERR_NOT_ADJACENT)
	_check("放宽后列 14 脱离越界限制（仅未相邻）", _ops.check_expand_deck(0, 14) == M2DeckOps.ERR_NOT_ADJACENT)
	_check("越界列 15 被拒", _ops.check_expand_deck(0, 15) == M2DeckOps.ERR_OUT_OF_BOUNDS)
	_check("远离甲板被拒", _ops.check_expand_deck(0, 9) == M2DeckOps.ERR_NOT_ADJACENT)

	_check("右侧扩建成功", _controller._try_expand_deck(Vector2i(8, 8)))
	_check("扩建扣费 10", _economy.get_scrap() == before - 10)
	_check("新甲板 1×2", _grid.get_cell_type(Vector2i(8, 7)) == GridModel.CellType.FLOOR and _grid.get_cell_type(Vector2i(8, 8)) == GridModel.CellType.FLOOR)
	_check("右舷窗外推到 (9,7)", _grid.get_cell_type(Vector2i(9, 7)) == GridModel.CellType.WINDOW)
	_check("原舷窗位置变地板", _grid.get_cell_type(Vector2i(8, 7)) == GridModel.CellType.FLOOR)

	var before_left: int = _economy.get_scrap()
	_check("左侧扩建成功", _controller._try_expand_deck(Vector2i(3, 8)))
	_check("左侧扩建扣费 10", _economy.get_scrap() == before_left - 10)
	_check("左舷窗外推到 (2,7)", _grid.get_cell_type(Vector2i(2, 7)) == GridModel.CellType.WINDOW)
	_check("左侧新甲板", _grid.get_cell_type(Vector2i(3, 7)) == GridModel.CellType.FLOOR and _grid.get_cell_type(Vector2i(3, 8)) == GridModel.CellType.FLOOR)

	_set_scrap(5)
	var before_fail: int = _economy.get_scrap()
	_check("废料不足时扩建被拒", not _controller._try_expand_deck(Vector2i(9, 8)))
	_check("被拒后余额不变", _economy.get_scrap() == before_fail)
	_check("被拒后没有新甲板", _grid.get_cell_type(Vector2i(9, 8)) == GridModel.CellType.VOID)


# —— 梯子与上层加盖 ——

func _test_ladder_and_upper() -> void:
	print("[ladder/upper]")
	_rebuild_world()
	_set_scrap(60)
	_check("梯子行 (4,6) 合法", _ops.check_build_ladder(Vector2i(4, 6)) == M2DeckOps.OK)
	_check("保留列的梯子 (0,6) 被拒", _ops.check_build_ladder(Vector2i(0, 6)) == M2DeckOps.ERR_OUT_OF_BOUNDS)
	_check("无支撑的梯子 (2,6) 被拒", _ops.check_build_ladder(Vector2i(2, 6)) == M2DeckOps.ERR_NO_SUPPORT)
	_check("非梯子行 (4,5) 被拒", _ops.check_build_ladder(Vector2i(4, 5)) == M2DeckOps.ERR_WRONG_ROW)

	var before: int = _economy.get_scrap()
	_check("架梯子成功", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("架梯子扣费 8", _economy.get_scrap() == before - 8)
	_check("梯子格生效", _grid.get_cell_type(Vector2i(4, 6)) == GridModel.CellType.LADDER)

	_check("孤立上层甲板 (9,4) 被拒", _ops.check_build_upper_deck(1, 9) == M2DeckOps.ERR_NO_SUPPORT)
	_check("最底层不能加盖", _ops.check_build_upper_deck(0, 4) == M2DeckOps.ERR_WRONG_ROW)

	var before_upper: int = _economy.get_scrap()
	_check("梯子上方加盖成功", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("加盖扣费 12", _economy.get_scrap() == before_upper - 12)
	_check("上层甲板 1×2 生效", _grid.get_cell_type(Vector2i(4, 4)) == GridModel.CellType.FLOOR and _grid.get_cell_type(Vector2i(4, 5)) == GridModel.CellType.FLOOR)
	_check("上层甲板生成外缘舷窗", _grid.get_cell_type(Vector2i(3, 4)) == GridModel.CellType.WINDOW and _grid.get_cell_type(Vector2i(5, 4)) == GridModel.CellType.WINDOW)

	_check("紧邻已有甲板可连通加盖", _ops.check_build_upper_deck(1, 5) == M2DeckOps.OK)
	var before_link: int = _economy.get_scrap()
	_check("连通加盖成功", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("连通加盖扣费 12", _economy.get_scrap() == before_link - 12)
	_check("连通后甲板连续", _grid.get_cell_type(Vector2i(5, 4)) == GridModel.CellType.FLOOR)
	_check("连通后接缝不长隔墙", _grid.get_cell_type(Vector2i(5, 4)) == GridModel.CellType.FLOOR and _grid.get_cell_type(Vector2i(5, 5)) == GridModel.CellType.FLOOR)


# —— 拆除与返还 ——

func _test_removal() -> void:
	print("[removal]")
	_rebuild_world()
	_set_scrap(60)
	_check("扩到 x=8", _controller._try_expand_deck(Vector2i(8, 8)))
	_check("扩到 x=9", _controller._try_expand_deck(Vector2i(9, 8)))
	_check("最右舷窗外推到 (10,7)", _grid.get_cell_type(Vector2i(10, 7)) == GridModel.CellType.WINDOW)

	var before_furniture: int = _economy.get_scrap()
	_controller.select_block(&"crate_1x1")
	_check("放置家具成功", _controller.place_at(Vector2i(6, 8)))
	var cost: int = _ops.get_furniture_cost(&"crate_1x1")
	_check("放置家具扣费", _economy.get_scrap() == before_furniture - cost)
	_check("拆除家具成功", _controller.remove_at(Vector2i(6, 8)))
	_check("家具 100% 返还", _economy.get_scrap() == before_furniture)
	_check("家具格已释放", not _grid.is_occupied(Vector2i(6, 8)))

	var core_info: Dictionary = _ops.get_removal_info(Vector2i(4, 8))
	_check("核心破板禁止拆除", StringName(core_info["reason"]) == M2DeckOps.ERR_CORE_PLATFORM)

	var before_deck: int = _economy.get_scrap()
	var deck_info: Dictionary = _ops.get_removal_info(Vector2i(9, 8))
	_check("最外侧甲板可拆", StringName(deck_info["reason"]) == M2DeckOps.OK)
	_check("返还 80%（10→8）", int(deck_info["refund"]) == 8)
	_check("最外侧甲板拆除成功", _controller._try_remove_m2(Vector2i(9, 8)))
	_check("甲板返还 8 废料", _economy.get_scrap() == before_deck + 8)
	_check("甲板格已清空", _grid.get_cell_type(Vector2i(9, 8)) == GridModel.CellType.VOID)
	_check("右舷窗内缩回 (9,7)", _grid.get_cell_type(Vector2i(9, 7)) == GridModel.CellType.WINDOW)
	_check("外推位 (10,7) 已清空", _grid.get_cell_type(Vector2i(10, 7)) == GridModel.CellType.VOID)

	_check("再扩一格让 x=8 变中间段", _controller._try_expand_deck(Vector2i(9, 8)))
	var middle_info: Dictionary = _ops.get_removal_info(Vector2i(8, 8))
	_check("中间甲板禁止拆除", StringName(middle_info["reason"]) == M2DeckOps.ERR_NOT_OUTERMOST)

	_check("在最外段上架梯子", _controller._try_build_ladder(Vector2i(9, 6)))
	var loaded_info: Dictionary = _ops.get_removal_info(Vector2i(9, 8))
	_check("唯一支撑梯子的甲板禁止拆除", StringName(loaded_info["reason"]) == M2DeckOps.ERR_DISCONNECT)


# —— 夜间奖励 ——

func _test_night_rewards() -> void:
	print("[night rewards]")
	_rebuild_world()
	var before: int = _economy.get_scrap()
	EventBus.hazard_resolved.emit(&"leak", Vector2i(5, 5), &"repaired")
	_check("夜间修好 +5", _economy.get_scrap() == before + 5)
	var after_repair: int = _economy.get_scrap()
	EventBus.hazard_resolved.emit(&"leak", Vector2i(5, 5), &"breached")
	_check("爆发不发奖励", _economy.get_scrap() == after_repair)
	EventBus.night_report.emit(1, true)
	_check("熬过整夜 +15", _economy.get_scrap() == after_repair + 15)
	var after_night: int = _economy.get_scrap()
	EventBus.night_report.emit(0, false)
	_check("沉没不发奖励", _economy.get_scrap() == after_night)
	EventBus.night_started.emit(2)
	for i: int in range(8):
		EventBus.hazard_resolved.emit(&"leak", Vector2i.ZERO, &"repaired")
		_check("连续抢修第 %d 次按剩余额度入账" % (i + 1), _economy.get_scrap() == after_night + mini(25, 5 * (i + 1)))
	var snapshot: Dictionary = _economy.export_state()
	EventBus.night_started.emit(3)
	_check("次夜重置抢修额度", _economy.get_night_repair_scrap() == 0)
	_economy.import_state(snapshot)
	EventBus.hazard_resolved.emit(&"leak", Vector2i.ZERO, &"repaired")
	_check("读档不能重复领取已满额度", _economy.get_scrap() == after_night + 25 and _economy.get_night_repair_scrap() == 25)
	snapshot["version"] = 1
	snapshot.erase("night_repair_scrap")
	snapshot.erase("night_repair_scrap_cap")
	_check("旧快照兼容", _economy.import_state(snapshot) and _economy.get_night_repair_scrap() == 0 and _economy.get_night_repair_cap() == 25)
	snapshot["version"] = 2
	snapshot["night_repair_scrap"] = 23
	_economy.import_state(snapshot)
	EventBus.hazard_resolved.emit(&"leak", Vector2i.ZERO, &"repaired")
	_check("最后一笔只补剩余 2 废料", _economy.get_scrap() == after_night + 27)


# —— 黑夜封锁 ——

func _test_night_lockdown() -> void:
	print("[night lockdown]")
	_rebuild_world()
	_set_scrap(20)
	_controller.set_phase(GameCycle.Phase.NIGHT)
	var before: int = _economy.get_scrap()
	_check("黑夜禁止放家具", not _controller.place_at(Vector2i(6, 8)))
	_check("黑夜禁止拆除", not _controller.remove_at(Vector2i(8, 8)))
	_check("黑夜禁止扩建", not _controller._try_expand_deck(Vector2i(8, 8)))
	_check("黑夜不扣废料", _economy.get_scrap() == before)
	_controller.set_phase(GameCycle.Phase.DAY)
	_check("回到白昼可以扩建", _controller._try_expand_deck(Vector2i(8, 8)))


# —— Step 1.5 回归 ——

func _test_spawn_point() -> void:
	print("[spawn]")
	_rebuild_world()
	_check("主角出生点精确为 (5,8)", _player.get_grid_cell() == Vector2i(5, 8))
	_check("出生点底层甲板存在", _grid.get_cell_type(Vector2i(5, 8)) == GridModel.CellType.FLOOR)


func _test_visual_cleanup() -> void:
	print("[visual]")
	_rebuild_world()
	_set_scrap(20)
	var cell: Vector2i = Vector2i(6, 8)
	_clear_cell(cell)
	_check("放置家具", _controller.place_at(cell))
	var occupant_id: int = _grid.get_occupant_id_at(cell)
	_check("视觉节点已生成", _view.has_block_visual(occupant_id))
	_check("拆除家具成功", _controller.remove_at(cell))
	_check("视觉节点已销毁（无残影）", not _view.has_block_visual(occupant_id))
	_check("占格已释放", not _grid.is_occupied(cell))


func _test_removal_consistency() -> void:
	print("[removal consistency]")
	_rebuild_world()
	_set_scrap(60)
	_check("扩到 x=8", _controller._try_expand_deck(Vector2i(8, 8)))
	_check("扩到 x=9", _controller._try_expand_deck(Vector2i(9, 8)))
	var columns: Array[int] = _floor_columns(8)
	_check("底层甲板有可拆的最外段", columns.size() >= 2)
	var outer_column: int = columns[columns.size() - 1]

	_controller.set_mode(BuildController.BuildMode.REMOVE)
	var preview_reason: StringName = _controller._check_current_mode(Vector2i(outer_column, 8))
	var info: Dictionary = _ops.get_removal_info(Vector2i(outer_column, 8))
	_check("悬停判定与拆除判定一致", preview_reason == StringName(info["reason"]))
	_controller.set_mode(BuildController.BuildMode.FURNITURE)

	var before_top: int = _economy.get_scrap()
	var top_info: Dictionary = _ops.get_removal_info(Vector2i(outer_column, 7))
	_check("甲板上半格可拆", StringName(top_info["reason"]) == M2DeckOps.OK)
	_check("上半格返还 80%（10→8）", int(top_info["refund"]) == 8)
	_check("上半格拆除成功", _controller._try_remove_m2(Vector2i(outer_column, 7)))
	_check("上半格只退 8 废料", _economy.get_scrap() == before_top + 8)
	_check("拆后舷窗内缩回最外段", _grid.get_cell_type(Vector2i(outer_column, 7)) == GridModel.CellType.WINDOW)

	_check("再补一段最外甲板", _controller._try_expand_deck(Vector2i(outer_column, 8)))
	var before_bottom: int = _economy.get_scrap()
	var bottom_info: Dictionary = _ops.get_removal_info(Vector2i(outer_column, 8))
	_check("甲板下半格可拆", StringName(bottom_info["reason"]) == M2DeckOps.OK)
	_check("下半格拆除成功", _controller._try_remove_m2(Vector2i(outer_column, 8)))
	_check("下半格只退 8 废料", _economy.get_scrap() == before_bottom + 8)


func _test_ladder_removal() -> void:
	print("[ladder removal]")
	_rebuild_world()
	_set_scrap(60)
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("加盖 Deck1 x=4", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("加盖 Deck1 x=5", _controller._try_build_upper_deck(Vector2i(5, 5)))
	var info: Dictionary = _ops.get_removal_info(Vector2i(4, 6))
	_check("未承重梯子可拆", StringName(info["reason"]) == M2DeckOps.OK)
	_check("梯子返还 80%（8→6）", int(info["refund"]) == 6)
	var before: int = _economy.get_scrap()
	_check("拆梯子成功", _controller._try_remove_m2(Vector2i(4, 6)))
	_check("梯子只退 6 废料", _economy.get_scrap() == before + 6)
	_check("梯子格已清空", _grid.get_cell_type(Vector2i(4, 6)) == GridModel.CellType.VOID)

	# 二层梯子必须架在正下方楼层支撑完整的列上：(4,6) 已经拆成虚空，
	# 只有 x=5 列的 (5,6) 还压着自动生成的默认楼板。
	_check("(4,5) 脚下已无实体地板", not _ops.has_floor_below(Vector2i(4, 5)))
	_check("凌空架二层梯子被拒", _ops.check_build_ladder(Vector2i(4, 3)) == M2DeckOps.ERR_NO_SUPPORT)
	_check("架二层梯子 (5,3)", _controller._try_build_ladder(Vector2i(5, 3)))
	_check("梯子上方加盖 Deck 2", _controller._try_build_upper_deck(Vector2i(5, 2)))
	var loaded: Dictionary = _ops.get_removal_info(Vector2i(5, 3))
	_check("唯一支撑梯子禁止拆除", StringName(loaded["reason"]) == M2DeckOps.ERR_DISCONNECT)


func _test_day_timer() -> void:
	print("[day timer]")
	_rebuild_world()
	_cycle.set_day_timer_enabled(false)
	_cycle.start()
	_cycle.advance(60.0)
	_check("手动模式推进 60s 仍在白昼", _cycle.phase == GameCycle.Phase.DAY)

	_cycle.set_day_timer_enabled(true)
	_cycle.advance(45.0)
	_check("切回限时后进入黑夜", _cycle.phase == GameCycle.Phase.NIGHT)

	_cycle.advance(60.0)
	_check("进入结算", _cycle.phase == GameCycle.Phase.SUMMARY)
	_check("结算阶段主按钮显示完整文字", _hud.get_main_button_text() == "下一天")
	_hud._on_force_phase()
	_check("结算点按钮立即进入下一天白昼", _cycle.phase == GameCycle.Phase.DAY and _cycle.day_index == 2)


func _test_leak_deck_scope() -> void:
	print("[leak scope]")
	_rebuild_world()
	_set_scrap(200)
	var leak_row: int = _ops.get_leak_rows()[0]
	_check("漏水层是底层 y=8", leak_row == 8)

	# 搭出 Deck 1 / Deck 2，让二、三层也有外缘舷窗。
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("加盖 Deck1", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("架梯子 (4,3)", _controller._try_build_ladder(Vector2i(4, 3)))
	_check("加盖 Deck2", _controller._try_build_upper_deck(Vector2i(4, 2)))

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	var leak_seen: int = 0
	var upper_window_seen: int = 0
	for i: int in range(24):
		_hazards.spawn_once()
		var snapshot: Array = _hazards.get_active_hazards().duplicate()
		for item: Variant in snapshot:
			var hazard: Interactable = item
			if hazard.get_kind() == &"leak":
				leak_seen += 1
				_check("漏水只出现在底层 y=8", hazard.get_cell().y == 8)
			else:
				_check("撞窗威胁在外缘舷窗格", _ops.get_window_cells().has(hazard.get_cell()))
				if hazard.get_cell().y == 4 or hazard.get_cell().y == 1:
					upper_window_seen += 1
			_hazards.repair_near(hazard.get_cell(), 10.0)
	_check("确实刷出过漏水", leak_seen > 0)
	_check("二、三层外缘舷窗能刷出撞窗危机", upper_window_seen > 0)


func _test_no_build_on_actor() -> void:
	print("[no build on actor]")
	_rebuild_world()
	_set_scrap(40)
	EventBus.player_cell_changed.emit(Vector2i(5, 8))
	_clear_cell(Vector2i(5, 8))
	var before: int = _economy.get_scrap()
	_controller.select_block(&"crate_1x1")
	_check("禁止在角色脚下建地面实体", not _controller.place_at(Vector2i(5, 8)))
	_check("被拒不扣废料", _economy.get_scrap() == before)


func _test_leak_avoid_furniture() -> void:
	print("[leak avoid furniture]")
	_rebuild_world()
	_set_scrap(200)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	EventBus.player_cell_changed.emit(Vector2i(1, 1))
	var columns: Array[int] = _floor_columns(8)
	for x: int in columns:
		_clear_cell(Vector2i(x, 8))
		_grid.place_occupant(Vector2i(x, 8), Vector2i(1, 1), true, 0.0, &"crate_1x1", GridModel.SLOT_FLOOR_SOLID, ["solid_body"])
	var occupied_before: int = 0
	for x: int in columns:
		if _grid.is_occupied(Vector2i(x, 8)):
			occupied_before += 1
	_check("底层被家具铺满", occupied_before == columns.size() and columns.size() >= 6)

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	var crushed_before: int = _crushed_count
	for i: int in range(6):
		_hazards.spawn_once()
		var snapshot: Array = _hazards.get_active_hazards().duplicate()
		for item: Variant in snapshot:
			var hazard: Interactable = item
			if hazard.get_kind() == &"leak":
				_check("满格时漏水仍落在底层", hazard.get_cell().y == 8)
			_hazards.repair_near(hazard.get_cell(), 10.0)
	_check("满格时挤毁了一个 1×1 家具", _crushed_count > crushed_before)
	EventBus.player_cell_changed.emit(Vector2i(5, 8))


func _test_slots_and_traits() -> void:
	print("[slots/traits]")
	_rebuild_world()
	var cell: Vector2i = Vector2i(5, 8)
	_clear_cell(cell)
	var mat_id: int = _grid.place_occupant(
		cell, Vector2i(1, 1), false, 0.5, &"mat_2x1",
		GridModel.SLOT_FLOOR_MAT, ["flood_walkway", "passive_sponge"]
	)
	_check("垫子进入 floor_mat 槽", mat_id > 0)
	var mount_id: int = _grid.place_occupant(
		cell, Vector2i(1, 1), false, 1.0, &"wall_gear_1x1",
		GridModel.SLOT_WALL_MOUNT, ["wall_mounted"]
	)
	_check("挂件可与垫子共存", mount_id > 0)
	_check("同格有两个占位", _grid.get_occupants_at(cell).size() == 2)
	_check("has_trait_at 命中 flood_walkway", _grid.has_trait_at(cell, "flood_walkway"))
	_check("has_trait_at 命中 wall_mounted", _grid.has_trait_at(cell, "wall_mounted"))
	_check("has_trait_at 未命中 solid_body", not _grid.has_trait_at(cell, "solid_body"))
	var solid_id: int = _grid.place_occupant(
		cell, Vector2i(1, 1), true, 0.0, &"crate_1x1",
		GridModel.SLOT_FLOOR_SOLID, ["solid_body"]
	)
	_check("地面实体与地面铺设互斥", solid_id == GridModel.NO_OCCUPANT)

	var mat_definition: BlockDefinition = _catalog["mat_2x1"] as BlockDefinition
	_check("M2 垫子槽位是 floor_mat", mat_definition.slot_layer == GridModel.SLOT_FLOOR_MAT)
	_check("M2 垫子带 flood_walkway 词条", mat_definition.traits.has("flood_walkway"))
	_check("M2 垫子显示名是吸水垫", mat_definition.display_name == "吸水垫")
	var crate_definition: BlockDefinition = _catalog["crate_1x1"] as BlockDefinition
	_check("M2 破纸箱槽位是 floor_solid", crate_definition.slot_layer == GridModel.SLOT_FLOOR_SOLID)
	_check("M2 破纸箱带 solid_body 词条", crate_definition.traits.has("solid_body"))
	_check("M2 破纸箱显示名是防撞箱", crate_definition.display_name == "防撞箱")
	var bulkhead_definition: BlockDefinition = _catalog["bulkhead_2x2"] as BlockDefinition
	_check("M2 舱壁显示名是水密壁", bulkhead_definition.display_name == "水密壁")
	var wall_definition: BlockDefinition = _catalog["wall_gear_1x1"] as BlockDefinition
	_check("墙挂件槽位是 wall_mount", wall_definition.slot_layer == GridModel.SLOT_WALL_MOUNT)
	_check("墙挂件带 wall_mounted 词条", wall_definition.traits.has("wall_mounted"))
	_check("墙挂件显示名是墙挂件", wall_definition.display_name == "墙挂件")
	_check("白盒家具显示名都在 3~4 字", _display_names_are_short())


func _display_names_are_short() -> bool:
	for key: Variant in _catalog:
		var definition: BlockDefinition = _catalog[key] as BlockDefinition
		var length: int = definition.display_name.length() if definition.short_name.is_empty() else definition.short_name.length()
		if length < 3 or length > 4:
			return false
	return true


# —— M2 Step 1.6 ——

func _test_hazard_clear_on_settlement() -> void:
	print("[step1.6 清场]")
	_rebuild_world()
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("指定格刷漏水", _hazards.spawn_at(&"leak", Vector2i(5, 8)))
	_check("指定格刷撞窗", _hazards.spawn_at(&"window_threat", Vector2i(3, 7)))
	_check("黑夜确有残余危机", _hazards.get_active_count() == 2 and _count_hazard_nodes() == 2)

	_hazards.set_phase(GameCycle.Phase.SUMMARY)
	_check("进入结算立即清零", _hazards.get_active_count() == 0)
	_check("结算后危机视觉节点全部销毁", _count_hazard_nodes() == 0)

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("再刷一个漏水", _hazards.spawn_at(&"leak", Vector2i(6, 8)))
	_hazards.set_phase(GameCycle.Phase.DAY)
	_check("新白昼立即清零", _hazards.get_active_count() == 0)
	_check("白昼甲板上没有漏水节点", _count_hazard_nodes() == 0)


func _test_no_ghost_refund() -> void:
	print("[step1.6 幽灵退款]")
	_rebuild_world()
	_controller.set_phase(GameCycle.Phase.DAY)
	_controller.set_mode(BuildController.BuildMode.REMOVE)
	_set_scrap(20)

	var window_cell: Vector2i = Vector2i(3, 7)
	var void_cell: Vector2i = Vector2i(1, 1)
	var before: int = _economy.get_scrap()

	_check("外缘舷窗确实是舷窗", _grid.get_cell_type(window_cell) == GridModel.CellType.WINDOW)
	var window_info: Dictionary = _ops.get_removal_info(window_cell)
	_check("外缘舷窗没有可拆目标", StringName(window_info["type"]) == M2DeckOps.REMOVE_NONE and int(window_info["refund"]) == 0)

	_check("悬停外缘舷窗被拒", _controller._check_current_mode(window_cell) != M2DeckOps.OK)
	_check("悬停外缘舷窗不加废料", _economy.get_scrap() == before)
	_check("点击外缘舷窗不拆除", not _controller._try_remove_m2(window_cell))
	_check("点击外缘舷窗不加废料", _economy.get_scrap() == before)

	_check("悬停空格被拒", _controller._check_current_mode(void_cell) != M2DeckOps.OK)
	_check("点击空格不拆除", not _controller._try_remove_m2(void_cell))
	_check("点击空格不加废料", _economy.get_scrap() == before)

	_check("点击核心破板不拆除", not _controller._try_remove_m2(Vector2i(4, 8)))
	_check("点击核心破板不加废料", _economy.get_scrap() == before)

	_check("右键外缘舷窗不拆除", not _controller.remove_at(window_cell))
	_check("右键空格不拆除", not _controller.remove_at(void_cell))
	_check("右键不加废料", _economy.get_scrap() == before)

	_check("点击越界格不拆除", not _controller._try_remove_m2(Vector2i(99, 99)))
	_check("越界不加废料", _economy.get_scrap() == before)

	_controller.set_mode(BuildController.BuildMode.FURNITURE)
	_controller.select_block(&"crate_1x1")
	_check("合法放置家具", _controller.place_at(Vector2i(6, 8)))
	var after_place: int = _economy.get_scrap()
	_check("合法拆除家具成功", _controller._try_remove_m2(Vector2i(6, 8)))
	_check("只有真的拆掉东西才退款", _economy.get_scrap() == after_place + 2)


func _test_no_teleport_on_new_day() -> void:
	print("[step1.6 不瞬移]")
	_rebuild_world()
	_check("首次开局出生在 (5,8)", _player.get_grid_cell() == Vector2i(5, 8))
	_player.set_active(true)
	_check("夜里能走", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("走到 (6,8)", _player.get_grid_cell() == Vector2i(6, 8))
	_player.set_active(false)

	_check("新白昼保持原地不动", not _player.settle_for_new_day())
	_check("坐标没有瞬移", _player.get_grid_cell() == Vector2i(6, 8))

	_grid.set_cell_type(Vector2i(6, 8), GridModel.CellType.VOID)
	_check("掉进虚空格时兜底复位", _player.settle_for_new_day())
	_check("兜底复位回出生点", _player.get_grid_cell() == Vector2i(5, 8))


func _test_column_lock_and_windows() -> void:
	print("[step1.6 列边界]")
	_rebuild_world()
	_set_scrap(8000)
	var range: Vector2i = _ops.get_deck_column_range()
	_check("甲板列放宽在 x = 1..14", range == Vector2i(1, 14))
	_check("x=0 被拒", _ops.check_expand_deck(0, 0) == M2DeckOps.ERR_OUT_OF_BOUNDS)
	_check("x=15 被拒", _ops.check_expand_deck(0, 15) == M2DeckOps.ERR_OUT_OF_BOUNDS)

	for x: int in [3, 2, 1, 8, 9, 10, 11, 12, 13, 14]:
		_check("底层扩建 x=%d" % x, _controller._try_expand_deck(Vector2i(x, 8)))
	var deck0_columns: Array[int] = _floor_columns(8)
	_check("底层铺满 x=1..14", deck0_columns == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14])
	_check("铺满后 x=0 仍不可扩建", _ops.check_expand_deck(0, 0) == M2DeckOps.ERR_OUT_OF_BOUNDS)
	_check("铺满后 x=15 仍不可扩建", _ops.check_expand_deck(0, 15) == M2DeckOps.ERR_OUT_OF_BOUNDS)
	_check("底层左外缘舷窗在 (0,7)", _grid.get_cell_type(Vector2i(0, 7)) == GridModel.CellType.WINDOW)
	_check("底层右外缘舷窗在 (15,7)", _grid.get_cell_type(Vector2i(15, 7)) == GridModel.CellType.WINDOW)

	for x: int in [1, 4, 9, 14]:
		_check("Deck1 支撑梯 x=%d" % x, _controller._try_build_ladder(Vector2i(x, 6)))
	for x: int in range(1, 15):
		_check("Deck1 加盖 x=%d" % x, _controller._try_build_upper_deck(Vector2i(x, 5)))
	_check("Deck1 左外缘舷窗在 (0,4)", _grid.get_cell_type(Vector2i(0, 4)) == GridModel.CellType.WINDOW)
	_check("Deck1 右外缘舷窗在 (15,4)", _grid.get_cell_type(Vector2i(15, 4)) == GridModel.CellType.WINDOW)

	for x: int in [1, 4, 9, 14]:
		_check("Deck2 支撑梯 x=%d" % x, _controller._try_build_ladder(Vector2i(x, 3)))
	for x: int in range(1, 15):
		_check("Deck2 加盖 x=%d" % x, _controller._try_build_upper_deck(Vector2i(x, 2)))
	_check("Deck2 左外缘舷窗在 (0,1)", _grid.get_cell_type(Vector2i(0, 1)) == GridModel.CellType.WINDOW)
	_check("Deck2 右外缘舷窗在 (15,1)", _grid.get_cell_type(Vector2i(15, 1)) == GridModel.CellType.WINDOW)

	var windows: Array[Vector2i] = _ops.get_window_cells()
	_check("三层左右外缘舷窗共 6 扇", windows.size() == 6)
	var all_in_bounds: bool = true
	var all_window_type: bool = true
	for cell: Vector2i in windows:
		if not _grid.is_in_bounds(cell):
			all_in_bounds = false
		if _grid.get_cell_type(cell) != GridModel.CellType.WINDOW:
			all_window_type = false
	_check("舷窗没有掉出画布", all_in_bounds)
	_check("舷窗全部是 WINDOW 类型", all_window_type)



func _test_partition_merge() -> void:
	print("[step1.6 隔墙]")
	_rebuild_world()
	_set_scrap(800)
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("Deck1 独立段 x=4", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("架梯子 (7,6)", _controller._try_build_ladder(Vector2i(7, 6)))
	_check("Deck1 独立段 x=7", _controller._try_build_upper_deck(Vector2i(7, 5)))

	# 每行只取最左 / 最右外侧：两段之间的内侧凹陷处绝不长舷窗。
	_check("两段之间不生成内侧舷窗", _grid.get_cell_type(Vector2i(5, 4)) != GridModel.CellType.WINDOW and _grid.get_cell_type(Vector2i(6, 4)) != GridModel.CellType.WINDOW)
	_check("外缘舷窗在 (3,4) 与 (8,4)", _grid.get_cell_type(Vector2i(3, 4)) == GridModel.CellType.WINDOW and _grid.get_cell_type(Vector2i(8, 4)) == GridModel.CellType.WINDOW)
	_check("Deck1 x=5 合拢", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("合拢后内侧仍无舷窗", _grid.get_cell_type(Vector2i(6, 4)) != GridModel.CellType.WINDOW)

	_check("Deck1 x=6 接触合拢", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("接缝生成 1 列宽 2 格高隔墙（上半格）", _grid.get_cell_type(Vector2i(6, 4)) == GridModel.CellType.PARTITION)
	_check("接缝生成 1 列宽 2 格高隔墙（下半格）", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.PARTITION)
	_check("隔墙不属于外缘舷窗", not _ops.get_window_cells().has(Vector2i(6, 4)) and not _ops.get_window_cells().has(Vector2i(6, 5)))
	_check("隔墙阻挡通行", _grid.is_blocked(Vector2i(6, 5)))
	_check("隔墙上不可占格", _grid.check_placement(Vector2i(6, 5), Vector2i(1, 1)) == GridModel.REASON_BLOCKED_CELL)

	_hazards.set_window_cells(_ops.get_window_cells())
	_check("隔墙上拒绝刷撞窗危机", not _hazards.spawn_at(&"window_threat", Vector2i(6, 4)))
	_check("隔墙上拒绝刷漏水", not _hazards.spawn_at(&"leak", Vector2i(6, 5)))

	var partition_info: Dictionary = _ops.get_removal_info(Vector2i(6, 5))
	_check("隔墙白昼可拆", StringName(partition_info["type"]) == M2DeckOps.REMOVE_PARTITION and StringName(partition_info["reason"]) == M2DeckOps.OK)
	_check("隔墙拆除返还 0 废料", int(partition_info["refund"]) == 0)

	_controller.set_phase(GameCycle.Phase.DAY)
	var before: int = _economy.get_scrap()
	_check("拆除隔墙成功", _controller._try_remove_m2(Vector2i(6, 5)))
	_check("拆除隔墙不退任何废料", _economy.get_scrap() == before)
	_check("接缝永久贯通（上半格）", _grid.get_cell_type(Vector2i(6, 4)) == GridModel.CellType.FLOOR)
	_check("接缝永久贯通（下半格）", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.FLOOR)
	_check("贯通后可以通行", not _grid.is_blocked(Vector2i(6, 5)))
	_check("接缝已登记为拆过", _ops.is_partition_seam_removed(1, 6))


func _test_ground_furniture_rules() -> void:
	print("[step1.6 地面家具约束]")
	_rebuild_world()
	_set_scrap(800)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	# 先造一段 Deck1 隔墙，用来验证隔墙格不可放置。
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_ladder(Vector2i(7, 6))
	_controller._try_build_upper_deck(Vector2i(7, 5))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_controller._try_build_upper_deck(Vector2i(6, 5))
	_check("接缝生成隔墙", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.PARTITION)

	_controller.select_block(&"crate_1x1")
	var before: int = _economy.get_scrap()
	_check("上半格 y=7 禁止放地面实体", not _controller.place_at(Vector2i(8, 7)))
	_check("被拒不扣废料", _economy.get_scrap() == before)
	_check("悬停判定同样拒绝上半格", _controller._check_current_mode(Vector2i(8, 7)) == M2DeckOps.ERR_WRONG_ROW)
	_check("底行 y=8 可以放", _controller.place_at(Vector2i(8, 8)))
	_check("舷窗格禁止放", not _controller.place_at(Vector2i(1, 7)))
	_check("隔墙上半格禁止放", not _controller.place_at(Vector2i(6, 4)))
	_check("隔墙底行禁止放", not _controller.place_at(Vector2i(6, 5)))

	_controller.select_block(&"mat_2x1")
	_check("垫子禁止放上半格", not _controller.place_at(Vector2i(5, 7)))
	_check("垫子可以放底行", _controller.place_at(Vector2i(5, 8)))

	# 梯口不设禁建限制：由玩家自行承担布阵后果。
	_controller.select_block(&"crate_1x1")
	_check("梯口正下方允许自由放置实体家具", _controller.place_at(Vector2i(4, 8)))
	_check("梯口旁允许自由放置实体家具", _controller.place_at(Vector2i(7, 8)))

	# 墙面挂件不受底行约束。
	_controller.select_block(&"wall_gear_1x1")
	_check("墙挂件可挂在任意合法甲板格背景墙", _controller.place_at(Vector2i(8, 7)))
	_check("墙挂件不能挂在舷窗上", not _controller.place_at(Vector2i(1, 7)))
	_check("墙挂件不能挂在隔墙上", not _controller.place_at(Vector2i(6, 5)))


func _test_leak_under_mat() -> void:
	print("[step1.6 垫子不挡漏水]")
	_rebuild_world()
	_set_scrap(200)
	EventBus.player_cell_changed.emit(Vector2i(1, 1))
	var columns: Array[int] = _floor_columns(8)
	for x: int in columns:
		_clear_cell(Vector2i(x, 8))
		_grid.place_occupant(Vector2i(x, 8), Vector2i(1, 1), false, 0.5, &"mat_2x1", GridModel.SLOT_FLOOR_MAT, ["flood_walkway", "passive_sponge"])
	var mat_ok: bool = true
	for x: int in columns:
		if _grid.get_occupant_id_in_slot(Vector2i(x, 8), GridModel.SLOT_FLOOR_MAT) == GridModel.NO_OCCUPANT:
			mat_ok = false
	_check("底层铺满吸水垫", mat_ok)

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	var crushed_before: int = _crushed_count
	var leak_on_mat: int = 0
	for i: int in range(24):
		_hazards.spawn_once()
		var snapshot: Array = _hazards.get_active_hazards().duplicate()
		for item: Variant in snapshot:
			var hazard: Interactable = item
			if hazard.get_kind() == &"leak" and _grid.has_trait_at(hazard.get_cell(), "flood_walkway"):
				leak_on_mat += 1
			_hazards.repair_near(hazard.get_cell(), 10.0)
	_check("铺了吸水垫的地板格仍刷出破洞漏水", leak_on_mat > 0)
	_check("垫子不会被当成实体家具挤毁", _crushed_count == crushed_before)
	EventBus.player_cell_changed.emit(Vector2i(5, 8))


func _test_wall_mount_coexist() -> void:
	print("[step1.6 墙挂件共存]")
	_rebuild_world()
	_set_scrap(200)
	_controller.select_block(&"mat_2x1")
	_check("垫子放在底行", _controller.place_at(Vector2i(4, 8)))
	EventBus.block_selection_requested.emit(&"wall_gear_1x1")
	_check("工具栏请求选中墙挂件", _controller.get_selected_id() == &"wall_gear_1x1")
	_check("墙挂件与垫子同格共存", _controller.place_at(Vector2i(5, 8)))
	_check("同格有两个占位", _grid.get_occupants_at(Vector2i(5, 8)).size() == 2)
	_check("墙挂件进入 wall_mount 槽", _grid.get_occupant_id_in_slot(Vector2i(5, 8), GridModel.SLOT_WALL_MOUNT) != GridModel.NO_OCCUPANT)
	_check("垫子仍在 floor_mat 槽", _grid.get_occupant_id_in_slot(Vector2i(5, 8), GridModel.SLOT_FLOOR_MAT) != GridModel.NO_OCCUPANT)
	_check("同格命中 wall_mounted 词条", _grid.has_trait_at(Vector2i(5, 8), "wall_mounted"))
	_check("同格命中 flood_walkway 词条", _grid.has_trait_at(Vector2i(5, 8), "flood_walkway"))
	_check("墙挂件成本 2", _ops.get_furniture_cost(&"wall_gear_1x1") == 2)
	_check("墙挂件可挂在 y_top 背景墙", _controller.place_at(Vector2i(6, 7)))


func _test_dynamic_hull() -> void:
	print("[step1.6 动态船体]")
	_rebuild_world()
	_check("基础船体 3", _ops.get_base_hull_hp() == 3)
	_check("船体硬上限 20", _ops.get_max_hull_hp_cap() == 20)
	_check("初始 4 列 → 上限 3", _ops.get_total_deck_columns() == 4 and _ops.compute_max_hull_hp() == 3)
	_check("开局船体 3/3", _hazards.get_hull() == 3 and _hazards.get_hull_max() == 3)

	_set_scrap(800)
	_check("扩建到 5 列", _controller._try_expand_deck(Vector2i(8, 8)))
	_check("5 列仍为上限 3", _ops.compute_max_hull_hp() == 3)
	_check("扩建到 6 列", _controller._try_expand_deck(Vector2i(3, 8)))
	_check("6 列 → 上限 4", _ops.get_total_deck_columns() == 6 and _ops.compute_max_hull_hp() == 4)
	_check("上限 +1 时当前血量同步 +1", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 4)
	_check("扩建到 7 列", _controller._try_expand_deck(Vector2i(9, 8)))
	_check("7 列仍为上限 4", _ops.compute_max_hull_hp() == 4)
	_check("扩建到 8 列", _controller._try_expand_deck(Vector2i(2, 8)))
	_check("8 列 → 上限 5", _ops.compute_max_hull_hp() == 5)
	_check("当前血量同步到 5", _hazards.get_hull() == 5 and _hazards.get_hull_max() == 5)

	_check("拆除 x=2", _controller._try_remove_m2(Vector2i(2, 8)))
	_check("拆除 x=9", _controller._try_remove_m2(Vector2i(9, 8)))
	_check("6 列 → 上限回落到 4", _ops.compute_max_hull_hp() == 4)
	_check("回落时当前血量被向下钳制", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 4)

	_check("重新扩建 x=2", _controller._try_expand_deck(Vector2i(2, 8)))
	_check("重新扩建 x=9", _controller._try_expand_deck(Vector2i(9, 8)))
	_check("重新扩建回到 5", _hazards.get_hull() == 5 and _hazards.get_hull_max() == 5)
	_check("再次拆除 x=2", _controller._try_remove_m2(Vector2i(2, 8)))
	_check("再次拆除 x=9", _controller._try_remove_m2(Vector2i(9, 8)))
	_check("反复建拆刷不出额外血量", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 4)


func _test_hull_repair_and_overnight() -> void:
	print("[step1.6 双轨修船]")
	_rebuild_world()
	_check("修船成本 10", _hazards.get_hull_repair_cost() == 10)
	_set_scrap(100)
	_check("满血时不能修船", not _hazards.can_repair_hull(_economy))
	_check("满血时修船被拒", not _hazards.repair_hull(_economy))
	_check("满血不扣废料", _economy.get_scrap() == 100)

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("刷两处漏水", _hazards.spawn_at(&"leak", Vector2i(6, 8)) and _hazards.spawn_at(&"leak", Vector2i(7, 8)))
	_hazards.advance(_hazards.get_breach_seconds() + 1.0)
	_check("两处爆发扣到 1", _hazards.get_hull() == 1)
	_check("黑夜不能修船", not _hazards.can_repair_hull(_economy))

	_hazards.set_phase(GameCycle.Phase.SUMMARY)
	_check("过夜自动 +1（1 → 2）", _hazards.get_hull() == 2)

	_hazards.set_phase(GameCycle.Phase.DAY)
	var before: int = _economy.get_scrap()
	_check("白昼可以修船", _hazards.can_repair_hull(_economy))
	_check("白昼花废料修船成功", _hazards.repair_hull(_economy))
	_check("修船 +1 船体", _hazards.get_hull() == 3)
	_check("修船扣 10 废料", _economy.get_scrap() == before - 10)
	_check("满血后不能再修", not _hazards.can_repair_hull(_economy))

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("再刷两处漏水", _hazards.spawn_at(&"leak", Vector2i(6, 8)) and _hazards.spawn_at(&"leak", Vector2i(7, 8)))
	_hazards.advance(_hazards.get_breach_seconds() + 1.0)
	_check("再次扣到 1", _hazards.get_hull() == 1)
	_hazards.set_phase(GameCycle.Phase.SUMMARY)
	_check("过夜回血到 2", _hazards.get_hull() == 2)
	_hazards.set_phase(GameCycle.Phase.DAY)
	_set_scrap(5)
	_check("废料不足时不能修船", not _hazards.can_repair_hull(_economy))
	_check("废料不足时修船被拒", not _hazards.repair_hull(_economy))
	_check("被拒不扣废料", _economy.get_scrap() == 5)
	_check("被拒船体不变", _hazards.get_hull() == 2)

	_hud.refresh_now(3, 3, 100)
	_check("满血时修船按钮禁用", not _hud.is_repair_enabled())
	_hud.refresh_now(2, 3, 5)
	_check("废料不足时修船按钮禁用", not _hud.is_repair_enabled())
	_hud.refresh_now(2, 3, 100)
	_check("可修时修船按钮启用", _hud.is_repair_enabled())


func _test_serialize_roundtrip() -> void:
	print("[step1.6 序列化]")
	_rebuild_world()
	_set_scrap(300)
	_controller._try_expand_deck(Vector2i(8, 8))
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller.select_block(&"crate_1x1")
	_controller.place_at(Vector2i(6, 8))

	var grid_data: Dictionary = _grid.serialize()
	var grid_copy: GridModel = GridModel.new(_grid.width, _grid.height, _grid.cell_size)
	_check("GridModel 反序列化成功", grid_copy.deserialize(grid_data))
	_check("GridModel 尺寸一致", grid_copy.width == _grid.width and grid_copy.height == _grid.height)
	var same_types: bool = true
	for y: int in range(_grid.height):
		for x: int in range(_grid.width):
			if grid_copy.get_cell_type(Vector2i(x, y)) != _grid.get_cell_type(Vector2i(x, y)):
				same_types = false
	_check("GridModel 格子类型往返一致", same_types)
	var restored_occupant: GridModel.Occupant = grid_copy.get_occupant_at(Vector2i(6, 8))
	_check("GridModel 占格往返一致", restored_occupant != null and restored_occupant.block_type == &"crate_1x1")
	_check("GridModel 槽位往返一致", grid_copy.get_occupant_id_in_slot(Vector2i(6, 8), GridModel.SLOT_FLOOR_SOLID) != GridModel.NO_OCCUPANT)
	_check("GridModel 二次序列化一致", JSON.stringify(grid_copy.serialize()) == JSON.stringify(grid_data))

	var registry_data: Dictionary = _ops.get_registry().serialize()
	var registry_copy: DeckRegistry = DeckRegistry.new()
	_check("DeckRegistry 反序列化成功", registry_copy.deserialize(registry_data))
	_check("DeckRegistry 段数一致", registry_copy.get_segments().size() == _ops.get_registry().get_segments().size())
	_check("DeckRegistry 核心破板标记一致", registry_copy.is_core_cell(Vector2i(4, 8)))
	_check("DeckRegistry 二次序列化一致", JSON.stringify(registry_copy.serialize()) == JSON.stringify(registry_data))

	var economy_data: Dictionary = _economy.serialize()
	var economy_copy: ScrapEconomy = ScrapEconomy.new()
	_track(economy_copy)
	_check("ScrapEconomy 反序列化成功", economy_copy.deserialize(economy_data))
	_check("ScrapEconomy 余额一致", economy_copy.get_scrap() == _economy.get_scrap())
	_check("ScrapEconomy 二次序列化一致", JSON.stringify(economy_copy.serialize()) == JSON.stringify(economy_data))

	var cycle_data: Dictionary = _cycle.serialize()
	var cycle_copy: GameCycle = GameCycle.new()
	_track(cycle_copy)
	_check("GameCycle 反序列化成功", cycle_copy.deserialize(cycle_data))
	_check("GameCycle 阶段与天数一致", cycle_copy.phase == _cycle.phase and cycle_copy.day_index == _cycle.day_index)
	_check("GameCycle 时长一致", cycle_copy.day_duration == _cycle.day_duration and cycle_copy.night_duration == _cycle.night_duration)
	_check("GameCycle 二次序列化一致", JSON.stringify(cycle_copy.serialize()) == JSON.stringify(cycle_data))


func _test_sandbox_scene() -> void:
	print("[step1.6 场景端到端]")
	_dispose_world()
	var packed: PackedScene = load("res://scenes/m2_sandbox.tscn") as PackedScene
	_check("M2 沙盒场景可加载", packed != null)
	if packed == null:
		return
	var sandbox: Node = packed.instantiate()
	add_child(sandbox)

	var hud: SandboxHud = sandbox.get_node_or_null("Hud") as SandboxHud
	var player: Player = sandbox.get_node_or_null("Player") as Player
	var hazards: HazardManager = sandbox.get_node_or_null("HazardManager") as HazardManager
	var cycle: GameCycle = sandbox.get_node_or_null("GameCycle") as GameCycle
	_check("场景节点齐全", hud != null and player != null and hazards != null and cycle != null)
	if hud == null or player == null or hazards == null or cycle == null:
		sandbox.free()
		return

	_check("开局首帧 HUD 显示船体 3/3", hud.get_hull_text() == "船体 3/3")
	_check("开局首帧 HUD 显示废料 20", hud.get_scrap_text() == "废料 20")
	_check("主角开局出生在 (5,8)", player.get_grid_cell() == Vector2i(5, 8))

	player.set_active(true)
	_check("夜里能走", player.try_move(Vector2i(1, 0)))
	player.advance(2.0)
	_check("走到 (6,8)", player.get_grid_cell() == Vector2i(6, 8))

	cycle.force_next_phase()
	_check("进入黑夜", cycle.phase == GameCycle.Phase.NIGHT)
	_check("黑夜刷出漏水", hazards.spawn_at(&"leak", Vector2i(7, 8)))
	_check("黑夜确有残余危机", hazards.get_active_count() == 1)

	cycle.force_next_phase()
	_check("进入结算", cycle.phase == GameCycle.Phase.SUMMARY)
	_check("结算立即清场", hazards.get_active_count() == 0)

	cycle.force_next_phase()
	_check("进入新白昼", cycle.phase == GameCycle.Phase.DAY and cycle.day_index == 2)
	_check("结算切入新白昼后主角保持原地不瞬移", player.get_grid_cell() == Vector2i(6, 8))
	_check("新白昼没有残余危机", hazards.get_active_count() == 0)

	sandbox.free()


# —— M2 Step 1.7 ——

func _test_free_widening_and_five_decks() -> void:
	print("[step1.7 解除悬挑 + 5 层加盖]")
	_rebuild_world()
	_set_scrap(9000)
	_check("悬挑上限已从配置移除", not (_config.get("boundary", {}) as Dictionary).has("max_ladder_cantilever"))
	_check("网格上方留白 6 行", _grid.top_extent == 6)
	_check("共推演出 5 层", _ops.get_decks().size() == 5)
	_check("Deck 0 行 7/8", _ops.get_decks()[0].window_row == 7 and _ops.get_decks()[0].floor_row == 8)
	_check("Deck 1 行 4/5", _ops.get_decks()[1].window_row == 4 and _ops.get_decks()[1].floor_row == 5)
	_check("Deck 2 行 1/2", _ops.get_decks()[2].window_row == 1 and _ops.get_decks()[2].floor_row == 2)
	_check("Deck 3 行 -2/-1", _ops.get_decks()[3].window_row == -2 and _ops.get_decks()[3].floor_row == -1)
	_check("Deck 4 行 -5/-4", _ops.get_decks()[4].window_row == -5 and _ops.get_decks()[4].floor_row == -4)
	_check("层间过渡行 6/3/0/-3", _ops.get_ladder_rows() == [6, 3, 0, -3])

	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("底层铺满 x=2..9", _floor_columns(8) == [2, 3, 4, 5, 6, 7, 8, 9])

	# 单梯连通后即可横向扩满 x = 2..9，不再受悬挑跨度上限约束。
	_check("架唯一支撑梯 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("梯子上方加盖 x=5", _controller._try_build_upper_deck(Vector2i(5, 5)))
	for x: int in [6, 7, 8, 9, 4, 3, 2]:
		_check("单梯横向扩宽 Deck1 x=%d" % x, _controller._try_build_upper_deck(Vector2i(x, 5)))
	_check("Deck1 铺满 x=2..9", _floor_columns(5) == [2, 3, 4, 5, 6, 7, 8, 9])
	_check("Deck1 左外缘舷窗在 (1,4)", _grid.get_cell_type(Vector2i(1, 4)) == GridModel.CellType.WINDOW)
	_check("Deck1 右外缘舷窗在 (10,4)", _grid.get_cell_type(Vector2i(10, 4)) == GridModel.CellType.WINDOW)

	# 向上周期性加盖至 5 层（Deck 2 ~ Deck 4）。
	for level: int in range(2, 5):
		var deck: M2DeckOps.DeckInfo = _ops.get_decks()[level]
		var slab_row: int = deck.floor_row + 1
		_check("Deck%d 架支撑梯 (5,%d)" % [level, slab_row], _controller._try_build_ladder(Vector2i(5, slab_row)))
		for x: int in range(2, 10):
			_controller._try_build_upper_deck(Vector2i(x, deck.floor_row))
		_check("Deck%d 铺满 x=2..9" % level, _floor_columns(deck.floor_row) == [2, 3, 4, 5, 6, 7, 8, 9])
		_check("Deck%d 左外缘舷窗完整" % level, _grid.get_cell_type(Vector2i(1, deck.window_row)) == GridModel.CellType.WINDOW)
		_check("Deck%d 右外缘舷窗完整" % level, _grid.get_cell_type(Vector2i(10, deck.window_row)) == GridModel.CellType.WINDOW)

	_check("Deck 4 落在负行", _grid.get_cell_type(Vector2i(5, -4)) == GridModel.CellType.FLOOR and _grid.get_cell_type(Vector2i(5, -5)) == GridModel.CellType.FLOOR)
	_check("五层全部与 Deck 0 连通", _ops.find_airborne_cells().is_empty())

	var windows: Array[Vector2i] = _ops.get_window_cells()
	var all_in_bounds: bool = true
	var all_window_type: bool = true
	for cell: Vector2i in windows:
		if not _grid.is_in_bounds(cell):
			all_in_bounds = false
		if _grid.get_cell_type(cell) != GridModel.CellType.WINDOW:
			all_window_type = false
	_check("五层外缘舷窗共 10 扇", windows.size() == 10)
	_check("舷窗没有掉出画布", all_in_bounds)
	_check("舷窗全部是 WINDOW 类型", all_window_type)

	# 视图自适应：加盖到 5 层后整个包络框必须完整落在视口内。
	_view.fit_to_viewport(SandboxHud.get_total_height(), Vector2(768, 640))
	var envelope: Rect2i = _view.get_active_envelope()
	var pixel: float = float(_grid.cell_size) * _view.get_fit_scale()
	var hull_top: float = _view.position.y + float(envelope.position.y) * pixel
	var hull_bottom: float = _view.position.y + float(envelope.position.y + envelope.size.y) * pixel
	_check("加盖到 5 层后船体顶端仍在 HUD 之下", hull_top >= SandboxHud.get_total_height() - 0.5)
	_check("加盖到 5 层后船体底端仍在视口内", hull_bottom <= 640.5)
	_check("视图缩放系数不超过 1", _view.get_fit_scale() <= 1.0)


func _test_disconnect_guard() -> void:
	print("[step1.7 连通性拆除校验]")
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))

	# —— 场景 A：唯一支撑梯子 ——
	_check("架唯一支撑梯 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("梯子上方加盖 Deck1 x=5", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("无空中孤岛", _ops.find_airborne_cells().is_empty())

	var before: int = _economy.get_scrap()
	var info: Dictionary = _ops.get_removal_info(Vector2i(5, 6))
	_check("拆除唯一支撑梯子被拦截", StringName(info["reason"]) == M2DeckOps.ERR_DISCONNECT)
	_check("拦截后梯子还在", _grid.get_cell_type(Vector2i(5, 6)) == GridModel.CellType.LADDER)
	_check("拦截不拆", not _controller._try_remove_m2(Vector2i(5, 6)))
	_check("拦截不产生废料", _economy.get_scrap() == before)
	_check("拦截提示是需先拆除上方悬挑部分", _hud.get_status_text().contains("需先拆除上方悬挑部分"))

	# —— 场景 B：补上替代支撑后放行 ——
	_check("架第二根梯子 (7,6)", _controller._try_build_ladder(Vector2i(7, 6)))
	_check("第二根梯子上方加盖 x=7", _controller._try_build_upper_deck(Vector2i(7, 5)))
	_check("连通加盖 x=6", _controller._try_build_upper_deck(Vector2i(6, 5)))
	var ladder_info: Dictionary = _ops.get_removal_info(Vector2i(5, 6))
	_check("有替代支撑后梯子可拆", StringName(ladder_info["reason"]) == M2DeckOps.OK)
	_check("梯子返还 80%（8→6）", int(ladder_info["refund"]) == 6)
	_check("拆掉后没有空中孤岛", _controller._try_remove_m2(Vector2i(5, 6)) and _ops.find_airborne_cells().is_empty())

	# —— 场景 C：唯一支撑承重舱壁 ——
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("架承重舱壁 (5,6)", _controller._try_build_hull_wall(Vector2i(5, 6)))
	_check("无梯子也能撑起上层", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("承重舱壁不可攀爬", _grid.is_blocked(Vector2i(5, 6)))
	var wall_info: Dictionary = _ops.get_removal_info(Vector2i(5, 6))
	_check("拆除唯一支撑舱壁被拦截", StringName(wall_info["reason"]) == M2DeckOps.ERR_DISCONNECT)
	_check("舱壁拆除返还 80%（5→4）", int(wall_info["refund"]) == 4)


func _test_transition_states() -> void:
	print("[step1.7 层间四态]")
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("架梯子 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("加盖 Deck1 x=5", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("梯子保留在过渡行", _grid.get_cell_type(Vector2i(5, 6)) == GridModel.CellType.LADDER)
	_check("连通加盖 x=6", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("自动生成默认楼板", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.DECK_SLAB)
	_check("默认楼板承重", _ops.has_floor_below(Vector2i(6, 5)))
	_check("默认楼板阻挡上下通行", _grid.is_blocked(Vector2i(6, 6)))

	_check("梯子可替换默认楼板", _controller._try_build_ladder(Vector2i(6, 6)))
	_check("替换后变成梯子", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.LADDER)
	_check("梯子可攀爬", not _grid.is_blocked(Vector2i(6, 6)))

	_check("连通加盖 x=7", _controller._try_build_upper_deck(Vector2i(7, 5)))
	_check("x=7 自动生成默认楼板", _grid.get_cell_type(Vector2i(7, 6)) == GridModel.CellType.DECK_SLAB)
	_check("承重舱壁可替换默认楼板", _controller._try_build_hull_wall(Vector2i(7, 6)))
	_check("替换后变成承重舱壁", _grid.get_cell_type(Vector2i(7, 6)) == GridModel.CellType.HULL_WALL)
	_check("承重舱壁不可攀爬", _grid.is_blocked(Vector2i(7, 6)))
	_check("舱壁上方仍然有实体地板", _ops.has_floor_below(Vector2i(7, 5)))
	_check("四态改动后没有空中孤岛", _ops.find_airborne_cells().is_empty())


func _test_atrium_open() -> void:
	print("[step1.7 打通挑高大厅]")
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("架梯子 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("加盖 Deck1 x=4", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("加盖 Deck1 x=5", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("加盖 Deck1 x=6", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("x=6 自动生成默认楼板", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.DECK_SLAB)
	_check("挑高大厅 5 格高", _ops.get_decks()[0].floor_row - _ops.get_decks()[1].window_row + 1 == 5)

	var before: int = _economy.get_scrap()
	var info: Dictionary = _ops.get_removal_info(Vector2i(6, 6))
	_check("拆楼板属于挑高打通", StringName(info["type"]) == M2DeckOps.REMOVE_SLAB)
	_check("拆楼板返还 0 废料", int(info["refund"]) == 0)
	_check("拆楼板成功", _controller._try_remove_m2(Vector2i(6, 6)))
	_check("拆楼板不产生废料", _economy.get_scrap() == before)
	_check("过渡行变成挑高开口", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.ATRIUM_OPEN)
	_check("开口上方失去实体地板", not _ops.has_floor_below(Vector2i(6, 5)))
	_check("开口上方不能放地面家具", not _controller.place_at(Vector2i(6, 5)))
	_check("挑高后仍与 Deck 0 连通", _ops.find_airborne_cells().is_empty())

	# 挑高外墙自动封口：拆掉最左端楼板时，外侧相邻格必须长出外缘舷窗。
	_check("加盖 Deck1 最左端 x=2", _controller._try_build_upper_deck(Vector2i(2, 5)))
	_check("加盖 Deck1 x=3", _controller._try_build_upper_deck(Vector2i(3, 5)))
	_check("x=2 自动生成默认楼板", _grid.get_cell_type(Vector2i(2, 6)) == GridModel.CellType.DECK_SLAB)
	_check("拆最左端楼板成功", _controller._try_remove_m2(Vector2i(2, 6)))
	_check("最左端变成挑高开口", _grid.get_cell_type(Vector2i(2, 6)) == GridModel.CellType.ATRIUM_OPEN)
	_check("挑高外墙自动封口", _grid.get_cell_type(Vector2i(1, 6)) == GridModel.CellType.WINDOW)


func _test_platform() -> void:
	print("[step1.7 高架平台]")
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("架梯子 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))

	_check("凭空飘浮的平台被拒", _ops.check_build_platform(Vector2i(9, 6)) == M2DeckOps.ERR_NO_SUPPORT)
	_check("舷窗上不能铺平台", _ops.check_build_platform(Vector2i(1, 7)) != M2DeckOps.OK)
	var before: int = _economy.get_scrap()
	_check("被拒的平台不扣废料", not _controller._try_build_platform(Vector2i(9, 6)) and _economy.get_scrap() == before)

	_check("紧邻梯子的平台合法", _ops.check_build_platform(Vector2i(6, 6)) == M2DeckOps.OK)
	_check("铺平台成功", _controller._try_build_platform(Vector2i(6, 6)))
	_check("平台扣费 3", _economy.get_scrap() == before - 3)
	_check("平台格生效", _grid.is_platform(Vector2i(6, 6)))
	_check("平台不改变底下的格子语义", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.VOID)
	_check("连续平台可延伸", _controller._try_build_platform(Vector2i(7, 6)))
	_check("再延伸一块", _controller._try_build_platform(Vector2i(8, 6)))
	_check("平台不可放地面实体家具", _grid.check_placement(Vector2i(6, 6), Vector2i(1, 1)) == GridModel.REASON_BLOCKED_CELL)
	_check("平台上仍与 Deck 0 连通", _ops.find_airborne_cells().is_empty())

	_check("拆中间平台会留下悬空平台", StringName(_ops.get_removal_info(Vector2i(6, 6))["reason"]) == M2DeckOps.ERR_DISCONNECT)
	_check("拆中间平台被拦截", not _controller._try_remove_m2(Vector2i(6, 6)))
	var before_remove: int = _economy.get_scrap()
	_check("拆最外侧平台成功", _controller._try_remove_m2(Vector2i(8, 6)))
	_check("平台返还 2 废料", _economy.get_scrap() == before_remove + 2)
	_check("拆后没有悬空平台", _ops.find_airborne_cells().is_empty())


func _test_platform_walk() -> void:
	print("[step1.7 零跳跃平台通行]")
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("架梯子 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("铺平台 (6,6)", _controller._try_build_platform(Vector2i(6, 6)))
	_check("铺平台 (7,6)", _controller._try_build_platform(Vector2i(7, 6)))

	_player.set_active(true)
	_check("从地面先进梯井", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("到达梯井格 (5,7)", _player.get_grid_cell() == Vector2i(5, 7))
	# 2b-1：梯井半空向非平台可落脚列按左右键不再僵死，而是松梯落回下方地板，绝不悬停在半空 (4,7)。
	_check("梯井格向可落脚列按左键主动松梯脱离", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("松梯后自然落回下方地板 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))
	_check("落回地板后立即恢复横移", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("回到梯子列 (5,8)", _player.get_grid_cell() == Vector2i(5, 8))
	_check("重回梯井格 (5,7)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("从梯井爬上梯子", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("到达梯子格 (5,6)", _player.get_grid_cell() == Vector2i(5, 6))
	_check("从梯子水平走上平台", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("站上平台 (6,6)", _player.get_grid_cell() == Vector2i(6, 6))
	_check("沿连续平台通行", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("走到平台 (7,6)", _player.get_grid_cell() == Vector2i(7, 6))
	_check("从平台水平走回", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("回到平台 (6,6)", _player.get_grid_cell() == Vector2i(6, 6))
	_check("继续走回梯子", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("回到梯子格 (5,6)", _player.get_grid_cell() == Vector2i(5, 6))
	_check("梯子上向非平台可落脚列按左键松梯脱离", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("不悬停在非平台格，落回下方地板 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))
	_player.set_active(false)

	# —— 挑高大厅半空通行 ——
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_controller._try_build_ladder(Vector2i(5, 6))
	_controller._try_build_ladder(Vector2i(7, 6))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_controller._try_build_upper_deck(Vector2i(6, 5))
	_controller._try_build_upper_deck(Vector2i(7, 5))
	_check("拆掉 x=6 的楼板打通挑高", _controller._try_remove_m2(Vector2i(6, 6)))
	_check("开口上方无实体地板", not _ops.has_floor_below(Vector2i(6, 5)))
	_check("在挑高中部铺平台", _controller._try_build_platform(Vector2i(6, 6)))

	_player.set_active(true)
	_check("先进梯井 (5,7)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于梯井 (5,7)", _player.get_grid_cell() == Vector2i(5, 7))
	_check("从梯井爬到梯子", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于梯子 (5,6)", _player.get_grid_cell() == Vector2i(5, 6))
	_check("走进挑高大厅半空", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("站在挑高半空平台 (6,6)", _player.get_grid_cell() == Vector2i(6, 6))
	_check("继续走向另一侧梯子", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("到达另一侧梯子 (7,6)", _player.get_grid_cell() == Vector2i(7, 6))
	_player.set_active(false)


func _test_single_refund_upper_deck() -> void:
	print("[step1.7 单次退款]")
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("架梯子 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("加盖 Deck1 x=5", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("加盖 Deck1 x=6", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("加盖 Deck1 x=7", _controller._try_build_upper_deck(Vector2i(7, 5)))

	var before: int = _economy.get_scrap()
	var top_info: Dictionary = _ops.get_removal_info(Vector2i(7, 4))
	_check("上层甲板可拆", StringName(top_info["reason"]) == M2DeckOps.OK)
	_check("上层甲板退款 9", int(top_info["refund"]) == 9)
	_check("拆上层甲板上半格成功", _controller._try_remove_m2(Vector2i(7, 4)))
	_check("1×2 上层甲板严格只退 9 废料", _economy.get_scrap() == before + 9)
	_check("甲板段已登记移除", _ops.get_registry().find_segment_at(Vector2i(7, 5)) == null)
	_check("再点同一列不再退款", not _controller._try_remove_m2(Vector2i(7, 5)) and _economy.get_scrap() == before + 9)
	_check("甲板列已清空", _grid.get_cell_type(Vector2i(7, 5)) == GridModel.CellType.VOID)
	_check("原位置恢复为外缘舷窗", _grid.get_cell_type(Vector2i(7, 4)) == GridModel.CellType.WINDOW)
	_check("脚下默认楼板一并拆除", _grid.get_cell_type(Vector2i(7, 6)) == GridModel.CellType.VOID)


func _test_single_column_edge_windows() -> void:
	print("[step1.7 单列缩边恢复舷窗]")
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("架梯子 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("架梯子 (7,6)", _controller._try_build_ladder(Vector2i(7, 6)))
	_check("Deck1 独立段 x=5", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("Deck1 独立段 x=7", _controller._try_build_upper_deck(Vector2i(7, 5)))
	_check("Deck1 x=6 合拢", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("接缝生成隔墙", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.PARTITION)

	_check("拆掉 x=7", _controller._try_remove_m2(Vector2i(7, 5)))
	_check("接缝隔墙降级为普通甲板", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.FLOOR)
	_check("x=7 恢复为外缘舷窗", _grid.get_cell_type(Vector2i(7, 4)) == GridModel.CellType.WINDOW)
	_check("x=7 不再是紫色隔墙", _grid.get_cell_type(Vector2i(7, 4)) != GridModel.CellType.PARTITION)

	# 缩到只剩 1 列：左右外侧必须恢复为外缘舷窗。
	_check("拆掉 x=6", _controller._try_remove_m2(Vector2i(6, 5)))
	_check("Deck1 只剩 1 列", _floor_columns(5) == [5])
	_check("左外侧恢复为舷窗", _grid.get_cell_type(Vector2i(4, 4)) == GridModel.CellType.WINDOW)
	_check("右外侧恢复为舷窗", _grid.get_cell_type(Vector2i(6, 4)) == GridModel.CellType.WINDOW)
	_check("外侧没有残留隔墙", _grid.get_cell_type(Vector2i(4, 4)) != GridModel.CellType.PARTITION and _grid.get_cell_type(Vector2i(6, 4)) != GridModel.CellType.PARTITION)
	_check("无空中孤岛", _ops.find_airborne_cells().is_empty())


func _test_bulkhead_2x2() -> void:
	print("[step1.7 2×2 水密壁]")
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_controller.select_block(&"bulkhead_2x2")
	var before: int = _economy.get_scrap()
	_check("2×2 水密壁在合法底行可放置", _controller.place_at(Vector2i(6, 7)))
	_check("水密壁扣费 5", _economy.get_scrap() == before - 5)
	_check("水密壁占满 2×2", _grid.is_occupied(Vector2i(6, 7)) and _grid.is_occupied(Vector2i(7, 7)) and _grid.is_occupied(Vector2i(6, 8)) and _grid.is_occupied(Vector2i(7, 8)))
	_check("水密壁底行落在踩踏行", _grid.get_occupant_at(Vector2i(6, 8)).origin == Vector2i(6, 7))
	_check("2×2 水密壁不能悬在上半格", not _controller.place_at(Vector2i(2, 6)))
	_check("2×2 水密壁不能放在没有楼板支撑的层", not _controller.place_at(Vector2i(6, 4)))
	_check("被拒不扣废料", _economy.get_scrap() == before - 5)


func _test_hud_layout() -> void:
	print("[step1.7 HUD 排版]")
	_rebuild_world()
	_check("工具栏有承重舱壁与高架平台按钮", _hud.has_structure_buttons())
	_check("修船按钮文案完整", _hud.get_repair_button_text() == "修补船体 (10)")
	_check("工具栏最小宽度不超过视口", _hud.get_toolbar_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)
	_check("顶部状态栏最小宽度不超过视口", _hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)


func _test_platform_chain_anchor() -> void:
	print("[step1.7b 平台水平链式锚定]")
	_rebuild_world()
	_set_scrap(900)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("架梯子 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	var before: int = _economy.get_scrap()

	# —— 垂直四邻域锚定已取消 ——
	_check("梯子正上方的甲板格不能铺平台", _ops.check_build_platform(Vector2i(5, 5)) == M2DeckOps.ERR_NO_SUPPORT)
	_check("梯子正下方的甲板格不能铺平台", _ops.check_build_platform(Vector2i(5, 7)) == M2DeckOps.ERR_NO_SUPPORT)
	_check("垂直悬空建造被拒", not _controller._try_build_platform(Vector2i(5, 5)))
	_check("垂直悬空被拒不扣废料", _economy.get_scrap() == before)
	_check("远离锚点的 (2,6) 被拒", _ops.check_build_platform(Vector2i(2, 6)) == M2DeckOps.ERR_NO_SUPPORT)

	# —— 水平链式锚定 ——
	_check("水平紧邻梯子的平台合法", _ops.check_build_platform(Vector2i(6, 6)) == M2DeckOps.OK)
	_check("铺平台 (6,6)", _controller._try_build_platform(Vector2i(6, 6)))
	_check("同高度连续平台可延伸 (7,6)", _controller._try_build_platform(Vector2i(7, 6)))
	_check("再延伸 (8,6)", _controller._try_build_platform(Vector2i(8, 6)))
	_check("平台左侧同样可锚定 (4,6)", _controller._try_build_platform(Vector2i(4, 6)))
	_check("平台上没有空中孤岛", _ops.find_airborne_cells().is_empty())

	# —— 拆除链式连通校验 ——
	var middle: Dictionary = _ops.get_removal_info(Vector2i(6, 6))
	_check("拆中间平台被拦截", StringName(middle["reason"]) == M2DeckOps.ERR_DISCONNECT)
	_check("拦截详情是平台失去水平连通", StringName(middle["detail"]) == M2DeckOps.DETAIL_PLATFORM_CHAIN)
	var scrap_before_block: int = _economy.get_scrap()
	_check("拆中间平台被拒", not _controller._try_remove_m2(Vector2i(6, 6)))
	_check("拦截不产生废料", _economy.get_scrap() == scrap_before_block)
	_check("拦截后平台还在", _grid.is_platform(Vector2i(6, 6)))
	_check("拦截提示是需先拆除相连的高架平台", _hud.get_status_text().contains("需先拆除相连的高架平台"))

	var ladder_info: Dictionary = _ops.get_removal_info(Vector2i(5, 6))
	_check("拆锚点梯子被拦截", StringName(ladder_info["reason"]) == M2DeckOps.ERR_DISCONNECT)
	_check("拆锚点梯子的详情是平台链", StringName(ladder_info["detail"]) == M2DeckOps.DETAIL_PLATFORM_CHAIN)
	_check("拆锚点梯子被拒", not _controller._try_remove_m2(Vector2i(5, 6)))
	_check("锚点梯子还在", _grid.get_cell_type(Vector2i(5, 6)) == GridModel.CellType.LADDER)

	# —— 从最外侧往回拆，链始终保持连通 ——
	_check("拆最外侧平台 (4,6)", _controller._try_remove_m2(Vector2i(4, 6)))
	_check("拆最外侧平台 (8,6)", _controller._try_remove_m2(Vector2i(8, 6)))
	_check("拆 (7,6)", _controller._try_remove_m2(Vector2i(7, 6)))
	_check("最后一块平台可拆", StringName(_ops.get_removal_info(Vector2i(6, 6))["reason"]) == M2DeckOps.OK)
	_check("拆最后一块平台", _controller._try_remove_m2(Vector2i(6, 6)))
	_check("平台全部拆完", _grid.get_platform_cells().is_empty())
	_check("没有平台后梯子可拆", StringName(_ops.get_removal_info(Vector2i(5, 6))["reason"]) == M2DeckOps.OK)


func _test_stepped_windows() -> void:
	print("[step1.7b 阶梯状内收舷窗]")
	_rebuild_world()
	_set_scrap(2000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("底层铺满 x=2..9", _floor_columns(8) == [2, 3, 4, 5, 6, 7, 8, 9])
	_check("底层左外缘舷窗在 (1,7)", _grid.get_cell_type(Vector2i(1, 7)) == GridModel.CellType.WINDOW)
	_check("底层右外缘舷窗在 (10,7)", _grid.get_cell_type(Vector2i(10, 7)) == GridModel.CellType.WINDOW)

	# 上层比下层窄：阶梯状内收。
	_check("架梯子 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	for x: int in [4, 5, 6, 7]:
		_controller._try_build_upper_deck(Vector2i(x, 5))
	_check("Deck1 只有 x=4..7", _floor_columns(5) == [4, 5, 6, 7])
	_check("Deck1 左外缘舷窗在 (3,4)", _grid.get_cell_type(Vector2i(3, 4)) == GridModel.CellType.WINDOW)
	_check("Deck1 右外缘舷窗在 (8,4)", _grid.get_cell_type(Vector2i(8, 4)) == GridModel.CellType.WINDOW)
	_check("内收阶梯处 (2,4) 不是舷窗", _grid.get_cell_type(Vector2i(2, 4)) != GridModel.CellType.WINDOW)
	_check("内收阶梯处 (9,4) 不是舷窗", _grid.get_cell_type(Vector2i(9, 4)) != GridModel.CellType.WINDOW)
	var row_windows: Array[Vector2i] = []
	for x: int in range(_grid.width):
		var probe: Vector2i = Vector2i(x, 4)
		if _grid.get_cell_type(probe) == GridModel.CellType.WINDOW:
			row_windows.append(probe)
	_check("第 4 行内侧凹陷处没有任何舷窗", row_windows.size() == 2 and row_windows.has(Vector2i(3, 4)) and row_windows.has(Vector2i(8, 4)))
	_check("舷窗列表只有最外缘两扇", _ops.get_window_cells().size() == 4)

	# 同一层出现两段独立甲板：中间凹陷处同样不长舷窗。
	_rebuild_world()
	_set_scrap(2000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_ladder(Vector2i(8, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_upper_deck(Vector2i(8, 5))
	_check("两段之间的 (5,4) 不是舷窗", _grid.get_cell_type(Vector2i(5, 4)) != GridModel.CellType.WINDOW)
	_check("两段之间的 (6,4) 不是舷窗", _grid.get_cell_type(Vector2i(6, 4)) != GridModel.CellType.WINDOW)
	_check("两段之间的 (7,4) 不是舷窗", _grid.get_cell_type(Vector2i(7, 4)) != GridModel.CellType.WINDOW)
	_check("外缘舷窗在 (3,4) 与 (9,4)", _grid.get_cell_type(Vector2i(3, 4)) == GridModel.CellType.WINDOW and _grid.get_cell_type(Vector2i(9, 4)) == GridModel.CellType.WINDOW)

	# 缩边后旧舷窗必须清干净，不能残留成内侧舷窗。
	_check("拆掉 x=8", _controller._try_remove_m2(Vector2i(8, 5)))
	_check("Deck1 只剩 x=4", _floor_columns(5) == [4])
	_check("右外缘舷窗内缩到 (5,4)", _grid.get_cell_type(Vector2i(5, 4)) == GridModel.CellType.WINDOW)
	_check("原外缘 (9,4) 已清空", _grid.get_cell_type(Vector2i(9, 4)) != GridModel.CellType.WINDOW)
	_check("中间 (8,4) 已清空", _grid.get_cell_type(Vector2i(8, 4)) != GridModel.CellType.WINDOW)

	# 危机系统只认船体最外缘的舷窗。
	_hazards.set_window_cells(_ops.get_window_cells())
	_grid.set_cell_type(Vector2i(7, 4), GridModel.CellType.WINDOW)
	_check("内侧残余舷窗被危机系统拒绝", not _hazards.spawn_at(&"window_threat", Vector2i(7, 4)))
	_check("最外缘舷窗可以刷撞窗", _hazards.spawn_at(&"window_threat", Vector2i(3, 4)))
	_hazards.clear_all_hazards()

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	var all_outermost: bool = true
	for i: int in range(40):
		_hazards.spawn_once()
		for item: Variant in _hazards.get_active_hazards():
			var hazard: Interactable = item
			if hazard.get_kind() != &"window_threat":
				continue
			if not _hazards._is_outermost_window(hazard.get_cell()):
				all_outermost = false
		_hazards.clear_all_hazards()
	_check("撞窗危机只刷在船体最外缘", all_outermost)
	_hazards.set_phase(GameCycle.Phase.DAY)


func _test_preview_states() -> void:
	print("[step1.7b 预览三态]")
	_rebuild_world()
	_set_scrap(100)
	_controller.set_mode(BuildController.BuildMode.EXPAND_DECK)

	var ok_state: Dictionary = _controller.get_preview_state(Vector2i(8, 8))
	_check("合法且够钱 → 绿色", int(ok_state["state"]) == BuildController.PreviewState.OK)
	_check("绿色状态成本 10", int(ok_state["cost"]) == 10)
	_check("绿色状态买得起", bool(ok_state["affordable"]))
	_check("绿色状态没有拦截原因", StringName(ok_state["reason"]) == M2DeckOps.OK)

	_set_scrap(5)
	var poor_state: Dictionary = _controller.get_preview_state(Vector2i(8, 8))
	_check("合法但缺废料 → 琥珀黄", int(poor_state["state"]) == BuildController.PreviewState.NO_SCRAP)
	_check("琥珀黄状态结构合法", StringName(poor_state["reason"]) == M2DeckOps.OK)
	_check("琥珀黄状态买不起", not bool(poor_state["affordable"]))
	_check("琥珀黄状态成本仍是 10", int(poor_state["cost"]) == 10)

	var bad_state: Dictionary = _controller.get_preview_state(Vector2i(0, 8))
	_check("越界 → 红色", int(bad_state["state"]) == BuildController.PreviewState.BAD)
	_check("红色状态带具体原因", StringName(bad_state["reason"]) == M2DeckOps.ERR_OUT_OF_BOUNDS)

	var far_state: Dictionary = _controller.get_preview_state(Vector2i(9, 8))
	_check("结构非法 → 红色", int(far_state["state"]) == BuildController.PreviewState.BAD)
	_check("红色原因是 not_adjacent", StringName(far_state["reason"]) == M2DeckOps.ERR_NOT_ADJACENT)

	# 视图层按状态上色。
	_view.set_preview(Vector2i(8, 7), Vector2i(1, 2), BuildController.PreviewState.OK)
	_check("绿色预览色", _view.get_preview_color() == GridView.PREVIEW_OK)
	_view.set_preview(Vector2i(8, 7), Vector2i(1, 2), BuildController.PreviewState.NO_SCRAP)
	_check("琥珀黄预览色", _view.get_preview_color() == GridView.PREVIEW_NO_SCRAP)
	_check("琥珀黄预览状态", _view.get_preview_state() == GridView.PREVIEW_STATE_NO_SCRAP)
	_view.set_preview(Vector2i(8, 7), Vector2i(1, 2), BuildController.PreviewState.BAD)
	_check("红色预览色", _view.get_preview_color() == GridView.PREVIEW_BAD)

	# HUD 提示。
	EventBus.build_preview_changed.emit(BuildController.PreviewState.NO_SCRAP, Vector2i(8, 8), M2DeckOps.OK, M2DeckOps.DETAIL_NONE)
	_check("琥珀黄提示缺废料", _hud.get_status_text() == "缺废料")
	EventBus.build_preview_changed.emit(BuildController.PreviewState.BAD, Vector2i(8, 8), M2DeckOps.ERR_NOT_ADJACENT, M2DeckOps.DETAIL_NONE)
	_check("红色提示具体拦截原因", _hud.get_status_text().contains("不与已有甲板相邻"))
	EventBus.build_preview_changed.emit(BuildController.PreviewState.OK, Vector2i(8, 8), M2DeckOps.OK, M2DeckOps.DETAIL_NONE)
	_check("绿色清空提示", _hud.get_status_text() == "")

	_controller.set_mode(BuildController.BuildMode.FURNITURE)


func _test_ladder_top_clamp() -> void:
	print("[step1.7b 梯子顶界钳制]")
	_rebuild_world()
	_set_scrap(2000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("架梯子 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("加盖 Deck1 x=5", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("架梯子 (5,3)", _controller._try_build_ladder(Vector2i(5, 3)))

	_player.set_active(true)
	_check("从 Deck0 先进梯井", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于梯井 (5,7)", _player.get_grid_cell() == Vector2i(5, 7))
	_check("从梯井爬上梯子", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于梯子 (5,6)", _player.get_grid_cell() == Vector2i(5, 6))
	_check("从梯子爬上 Deck1", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于 Deck1 (5,5)", _player.get_grid_cell() == Vector2i(5, 5))
	_check("从 Deck1 先进二层梯井", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于 Deck1 梯井 (5,4)", _player.get_grid_cell() == Vector2i(5, 4))
	_check("从梯井爬上二层梯子", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于梯子 (5,3)", _player.get_grid_cell() == Vector2i(5, 3))

	# Deck2 还没铺实体甲板：(5,2) 是露天顶棚，爬不上去。
	_check("Deck2 未建时爬不上露天顶棚", not _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("仍停在梯子 (5,3)", _player.get_grid_cell() == Vector2i(5, 3))

	# 铺上 Deck2 之后才放行。
	_check("加盖 Deck2 x=5", _controller._try_build_upper_deck(Vector2i(5, 2)))
	_check("有实体甲板后可以爬上去", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("到达 Deck2 (5,2)", _player.get_grid_cell() == Vector2i(5, 2))

	# 高架平台不可垂直穿越。
	_check("从 Deck2 走回梯子", _player.try_move(Vector2i(0, 1)))
	_player.advance(2.0)
	_check("回到梯子 (5,3)", _player.get_grid_cell() == Vector2i(5, 3))
	_check("在梯子行铺平台 (6,3)", _controller._try_build_platform(Vector2i(6, 3)))
	_check("从梯子水平走上平台", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("站在平台 (6,3)", _player.get_grid_cell() == Vector2i(6, 3))
	_check("平台上不能向上穿越", not _player.try_move(Vector2i(0, -1)))
	_check("平台上不能向下穿越", not _player.try_move(Vector2i(0, 1)))
	_player.advance(2.0)
	_check("仍停在平台 (6,3)", _player.get_grid_cell() == Vector2i(6, 3))
	_check("平台上不能走到非平台非梯子格", not _player.try_move(Vector2i(1, 0)))
	_player.set_active(false)


func _test_hud_768_layout() -> void:
	print("[step1.7b 768px 窗口]")
	var previous := get_window().size
	get_window().size = Vector2i(768, 640)
	_rebuild_world()
	_check("工具栏有承重舱壁与高架平台按钮", _hud.has_structure_buttons())
	_check("修船按钮文案完整", _hud.get_repair_button_text() == "修补船体 (10)")

	# 3 位数废料 + 2 位数船体血量。
	_hud.refresh_now(12, 12, 155)
	_check("废料显示 3 位数", _hud.get_scrap_text() == "废料 155")
	_check("船体显示 2 位数", _hud.get_hull_text() == "船体 12/12")
	_check("工具栏最小宽度不超过可用宽度", _hud.get_toolbar_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)
	_check("顶部状态栏最小宽度不超过可用宽度", _hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)

	await get_tree().process_frame
	await get_tree().process_frame
	var repair_right: float = _hud.get_repair_button_right_edge()
	var main_right: float = _hud.get_main_button_right_edge()
	_check("修补船体按钮完整露出（右边缘不超出视口）", repair_right > 0.0 and repair_right <= get_viewport().get_visible_rect().size.x)
	_check("状态栏主按钮完整露出（右边缘不超出视口）", main_right > 0.0 and main_right <= get_viewport().get_visible_rect().size.x)
	var repair_rect: Rect2 = _hud.get_repair_button_rect()
	_check("修补船体按钮完整可见（宽度正常且不出界）", repair_rect.size.x > 40.0 and repair_rect.position.x >= 0.0 and repair_rect.end.x <= get_viewport().get_visible_rect().size.x)
	get_window().size = previous


## M2 Step 1.7c —— 挑高大厅横向承重：同层甲板横向连通，拆楼板不再被误判成结构断开。
func _test_atrium_lateral_support() -> void:
	print("[step1.7c 挑高横向承重]")
	_rebuild_world()
	_set_scrap(2000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("底层架梯 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("建上层甲板 (5,4..5)", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("建上层甲板 (6,4..5)", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("建上层甲板 (7,4..5)", _controller._try_build_upper_deck(Vector2i(7, 5)))
	_check("上层甲板 x=5..7 全部落地", _floor_columns(5) == [5, 6, 7])
	_check("(6,6) 自动补了默认楼板", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.DECK_SLAB)

	# 关键断言：只要 x=5 一列由下方梯子垂直支撑，拆掉隔壁列的楼板就不算结构断开。
	var slab_info: Dictionary = _ops.get_removal_info(Vector2i(6, 6))
	_check("拆中间楼板不被 ERR_DISCONNECT 误拦截", StringName(slab_info["reason"]) == M2DeckOps.OK)
	_check("拆中间楼板成功", _controller._try_remove_m2(Vector2i(6, 6)))
	_check("(6,6) 转化为挑高开口", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.ATRIUM_OPEN)
	_check("上层甲板仍通过横向结构与 Deck 0 连通", _ops.find_airborne_cells().is_empty())
	_check("开口上方 (6,5) 失去实体地板", not _ops.has_floor_below(Vector2i(6, 5)))
	_check("隔壁列 (5,5) 仍有实体地板", _ops.has_floor_below(Vector2i(5, 5)))

	# 挑高缺口防浮空：正上方禁止放地面家具，但允许架 PLATFORM 当空中过桥。
	_controller.select_block(&"crate_1x1")
	var before: int = _economy.get_scrap()
	_check("开口上方禁止放地面实体", not _controller.place_at(Vector2i(6, 5)))
	_check("被拒不扣废料", _economy.get_scrap() == before)
	_check("拦截原因是失去支撑", _controller._check_current_mode(Vector2i(6, 5)) == M2DeckOps.ERR_NO_SUPPORT)
	_controller.select_block(&"mat_2x1")
	_check("开口上方禁止放防滑垫", not _controller.place_at(Vector2i(6, 5)))
	_controller.select_block(&"crate_1x1")
	_check("开口上方可以架设空中过桥平台", _ops.check_build_platform(Vector2i(6, 5)) == M2DeckOps.OK)
	_check("空中过桥平台建成", _controller._try_build_platform(Vector2i(6, 5)))
	_check("过桥平台没有造成悬空", _ops.find_airborne_cells().is_empty())


## M2 Step 1.7c —— 舱内二层（y_top = y_slab + 1）平台的梯井锚定、零跳跃通行与防悬空拆除。
func _test_cabin_upper_platform() -> void:
	print("[step1.7c 舱内二层平台]")
	_rebuild_world()
	_set_scrap(900)
	_check("底层初始甲板 x=4..7", _floor_columns(8) == [4, 5, 6, 7])
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))

	# y_top 行（y=7）：水平紧邻梯井列即可锚定；y_slab 行（y=6）：水平紧邻梯子本身即可锚定。
	_check("舱内二层 (5,7) 可建平台", _ops.check_build_platform(Vector2i(5, 7)) == M2DeckOps.OK)
	_check("建平台 (5,7)", _controller._try_build_platform(Vector2i(5, 7)))
	_check("连续平台 (6,7) 可延伸", _controller._try_build_platform(Vector2i(6, 7)))
	_check("过渡行 (5,6) 可建平台", _controller._try_build_platform(Vector2i(5, 6)))
	_check("没有悬空平台", _ops.find_airborne_cells().is_empty())
	_check("同行连续栈道可继续延伸 (7,7)", _ops.check_build_platform(Vector2i(7, 7)) == M2DeckOps.OK)
	_check("跨空缺口的 (7,6) 没有锚点仍被拒", _ops.check_build_platform(Vector2i(7, 6)) == M2DeckOps.ERR_NO_SUPPORT)

	# 零跳跃进入：角色在梯井列的 y_slab + 1 按右键直接水平踏上平台。
	_player.set_active(true)
	_check("走到梯井列 (4,8)", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("位于 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))
	_check("上到梯井格 (4,7)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于梯井格 (4,7)", _player.get_grid_cell() == Vector2i(4, 7))
	_check("从梯井格按右键零跳跃踏上平台", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("站在舱内二层平台 (5,7)", _player.get_grid_cell() == Vector2i(5, 7))
	_check("沿连续平台行走", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("走到平台 (6,7)", _player.get_grid_cell() == Vector2i(6, 7))
	_player.set_active(false)

	# 拆除校验：y_slab 与 y_slab + 1 两行同步校验链式连通性。
	var ladder_info: Dictionary = _ops.get_removal_info(Vector2i(4, 6))
	_check("拆梯井梯子被拦截", StringName(ladder_info["reason"]) == M2DeckOps.ERR_DISCONNECT)
	_check("拦截详情是平台链断开", StringName(ladder_info["detail"]) == M2DeckOps.DETAIL_PLATFORM_CHAIN)
	var scrap_before: int = _economy.get_scrap()
	_check("拆梯井梯子被拒", not _controller._try_remove_m2(Vector2i(4, 6)))
	_check("拦截不产生废料", _economy.get_scrap() == scrap_before)
	_check("梯子还在", _grid.get_cell_type(Vector2i(4, 6)) == GridModel.CellType.LADDER)

	var middle_info: Dictionary = _ops.get_removal_info(Vector2i(5, 7))
	_check("拆中间平台被拦截", StringName(middle_info["reason"]) == M2DeckOps.ERR_DISCONNECT)
	_check("拆中间平台详情是平台链", StringName(middle_info["detail"]) == M2DeckOps.DETAIL_PLATFORM_CHAIN)

	_check("拆 y_slab 行平台不影响 y_top 行", StringName(_ops.get_removal_info(Vector2i(5, 6))["reason"]) == M2DeckOps.OK)
	_check("拆 y_slab 行平台成功", _controller._try_remove_m2(Vector2i(5, 6)))
	_check("y_top 行平台仍在", _grid.is_platform(Vector2i(5, 7)) and _grid.is_platform(Vector2i(6, 7)))
	_check("拆完后梯井梯子依然拆不掉", StringName(_ops.get_removal_info(Vector2i(4, 6))["reason"]) == M2DeckOps.ERR_DISCONNECT)


## M2 Step 1.7c —— 禁止在下方空气虚空之上凌空架梯 / 架承重舱壁。
func _test_no_airborne_transition() -> void:
	print("[step1.7c 禁止凌空架梯]")
	_rebuild_world()
	_set_scrap(2000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_check("底层架梯 (5,6)", _controller._try_build_ladder(Vector2i(5, 6)))
	_check("上层只建 x=5 一列", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("(7,4) 是未建空域", _grid.get_cell_type(Vector2i(7, 4)) == GridModel.CellType.VOID)
	_check("(7,5) 是未建空域", _grid.get_cell_type(Vector2i(7, 5)) == GridModel.CellType.VOID)

	_check("(7,3) 架梯被 ERR_NO_SUPPORT 拦截", _ops.check_build_ladder(Vector2i(7, 3)) == M2DeckOps.ERR_NO_SUPPORT)
	_check("(7,3) 架承重舱壁同样被拦截", _ops.check_build_hull_wall(Vector2i(7, 3)) == M2DeckOps.ERR_NO_SUPPORT)
	var before: int = _economy.get_scrap()
	_check("凌空架梯被拒", not _controller._try_build_ladder(Vector2i(7, 3)))
	_check("凌空架舱壁被拒", not _controller._try_build_hull_wall(Vector2i(7, 3)))
	_check("被拒不扣废料", _economy.get_scrap() == before)
	_check("(7,3) 仍是虚空", _grid.get_cell_type(Vector2i(7, 3)) == GridModel.CellType.VOID)
	_check("对照：正下方支撑完整的 (5,3) 可以架梯", _ops.check_build_ladder(Vector2i(5, 3)) == M2DeckOps.OK)

	# 甲板在、但脚下是挑高缺口：同样禁止凌空架梯。
	_rebuild_world()
	_set_scrap(2000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_controller._try_build_ladder(Vector2i(5, 6))
	for x: int in [5, 6, 7]:
		_controller._try_build_upper_deck(Vector2i(x, 5))
	_check("拆掉 (7,6) 楼板打通挑高", _controller._try_remove_m2(Vector2i(7, 6)))
	_check("(7,5) 甲板在但脚下是挑高缺口", _grid.get_cell_type(Vector2i(7, 5)) == GridModel.CellType.FLOOR and not _ops.has_floor_below(Vector2i(7, 5)))
	_check("挑高缺口上方禁止架梯", _ops.check_build_ladder(Vector2i(7, 3)) == M2DeckOps.ERR_NO_SUPPORT)
	_check("挑高缺口上方禁止架承重舱壁", _ops.check_build_hull_wall(Vector2i(7, 3)) == M2DeckOps.ERR_NO_SUPPORT)
	_check("对照：隔壁 (6,3) 支撑完整仍可架梯", _ops.check_build_ladder(Vector2i(6, 3)) == M2DeckOps.OK)


## M2 Step 1.7c —— 舷窗撞击只刷在船体最外缘的 WINDOW 格。
func _test_window_impact_outermost_only() -> void:
	print("[step1.7c 撞窗只刷最外缘]")
	_rebuild_world()
	_set_scrap(2000)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_controller._try_build_ladder(Vector2i(5, 6))
	for x: int in [5, 6]:
		_controller._try_build_upper_deck(Vector2i(x, 5))
	# 阶梯状船体：Deck 0 是 x=2..9，Deck 1 只有 x=5..6。
	_hazards.set_window_cells(_ops.get_window_cells())
	_check("阶梯船体外缘舷窗共 4 扇", _ops.get_window_cells().size() == 4)

	# —— spawn_at 必须拒绝一切非最外缘 WINDOW 格 ——
	_check("室内甲板格拒绝刷撞窗", not _hazards.spawn_at(&"window_threat", Vector2i(5, 7)))
	_check("虚空格拒绝刷撞窗", not _hazards.spawn_at(&"window_threat", Vector2i(1, 5)))
	_grid.set_cell_type(Vector2i(1, 5), GridModel.CellType.ATRIUM_OPEN)
	_check("挑高开口格拒绝刷撞窗", not _hazards.spawn_at(&"window_threat", Vector2i(1, 5)))
	_grid.set_cell_type(Vector2i(1, 5), GridModel.CellType.VOID)
	_grid.set_cell_type(Vector2i(6, 7), GridModel.CellType.WINDOW)
	_check("伪造室内舷窗拒绝刷撞窗", not _hazards.spawn_at(&"window_threat", Vector2i(6, 7)))
	_grid.set_cell_type(Vector2i(6, 7), GridModel.CellType.FLOOR)
	_check("最外缘舷窗可以刷撞窗", _hazards.spawn_at(&"window_threat", Vector2i(1, 7)))
	_hazards.clear_all_hazards()

	# —— 120 次黑夜刷新：撞窗 100% 落在最外缘 WINDOW 格 ——
	_hazards.set_phase(GameCycle.Phase.NIGHT)
	var window_hits: int = 0
	var all_window_type: bool = true
	var all_outermost: bool = true
	for i: int in range(120):
		_hazards.spawn_once()
		for item: Variant in _hazards.get_active_hazards():
			var hazard: Interactable = item
			if hazard.get_kind() != &"window_threat":
				continue
			window_hits += 1
			var cell: Vector2i = hazard.get_cell()
			if _grid.get_cell_type(cell) != GridModel.CellType.WINDOW:
				all_window_type = false
			if not _hazards._is_outermost_window(cell):
				all_outermost = false
		_hazards.clear_all_hazards()
	_check("120 次刷新确实刷出了撞窗危机", window_hits > 0)
	_check("撞窗 100% 落在 CellType.WINDOW 格", all_window_type)
	_check("撞窗 100% 落在船体最外缘", all_outermost)
	_hazards.set_phase(GameCycle.Phase.DAY)


## M2 Step 1.7d —— 合拢两段独立甲板只留一列舱内隔墙（单列真正接缝）。
func _test_partition_single_column_seam() -> void:
	print("[step1.7d 单列真正接缝]")
	_rebuild_world()
	_set_scrap(2000)
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("Deck1 独立段 x=4", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("架梯子 (7,6)", _controller._try_build_ladder(Vector2i(7, 6)))
	_check("Deck1 独立段 x=7", _controller._try_build_upper_deck(Vector2i(7, 5)))
	_check("两段独立甲板之间隔 2 列", _floor_columns(5) == [4, 7])

	# 先填第 1 列：只是把空隙补上一半，必须保持普通甲板。
	_check("填补第 1 列 (5,5)", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("填补第 1 列保持普通甲板", _grid.get_cell_type(Vector2i(5, 4)) == GridModel.CellType.FLOOR and _grid.get_cell_type(Vector2i(5, 5)) == GridModel.CellType.FLOOR)
	_check("此时还没有隔墙", _partition_columns(5).is_empty())

	# 再填第 2 列：真正合拢，只生成 1 列隔墙。
	_check("填补第 2 列 (6,5)", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("合拢列长出隔墙", _grid.get_cell_type(Vector2i(6, 4)) == GridModel.CellType.PARTITION and _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.PARTITION)
	_check("合拢后只有 1 列隔墙", _partition_columns(5) == [6])
	_check("填补的第 1 列仍是普通甲板", _grid.get_cell_type(Vector2i(5, 5)) == GridModel.CellType.FLOOR)

	# 3 列空隙先填中间列：也不能并排长出两列隔墙。
	_rebuild_world()
	_set_scrap(2000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_ladder(Vector2i(8, 6))
	_controller._try_build_upper_deck(Vector2i(8, 5))
	_check("先填中间列 (6,5)", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("中间列保持普通甲板", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.FLOOR)
	_check("再填左侧 (5,5)", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("再填右侧 (7,5)", _controller._try_build_upper_deck(Vector2i(7, 5)))
	_check("整段空隙填完仍只有 1 列隔墙", _partition_columns(5).size() == 1)


## M2 Step 1.7d —— 禁止拆穿舱内隔墙正下方的楼板。
func _test_partition_slab_guard() -> void:
	print("[step1.7d 隔墙下方楼板]")
	_rebuild_world()
	_set_scrap(2000)
	_controller._try_build_ladder(Vector2i(4, 6))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_ladder(Vector2i(7, 6))
	_controller._try_build_upper_deck(Vector2i(7, 5))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_controller._try_build_upper_deck(Vector2i(6, 5))
	_check("合拢列长出舱内隔墙", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.PARTITION)
	_check("隔墙正下方是默认楼板", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.DECK_SLAB)

	var slab_info: Dictionary = _ops.get_removal_info(Vector2i(6, 6))
	_check("拆隔墙下方楼板被拦截", StringName(slab_info["reason"]) == M2DeckOps.ERR_DISCONNECT)
	_check("拦截详情是上方隔墙", StringName(slab_info["detail"]) == M2DeckOps.DETAIL_PARTITION_ABOVE)
	var before: int = _economy.get_scrap()
	_check("实际拆除被拒", not _controller._try_remove_m2(Vector2i(6, 6)))
	_check("被拒不扣废料", _economy.get_scrap() == before)
	_check("楼板还在", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.DECK_SLAB)
	_check("提示是需先拆除上方的舱内隔墙", _hud.get_status_text().contains("需先拆除上方的舱内隔墙"))

	# 先拆掉隔墙，才能拆穿楼板打通挑高。
	_check("隔墙白昼可拆", _controller._try_remove_m2(Vector2i(6, 5)))
	_check("隔墙已清空", _grid.get_cell_type(Vector2i(6, 4)) != GridModel.CellType.PARTITION and _grid.get_cell_type(Vector2i(6, 5)) != GridModel.CellType.PARTITION)
	_check("拆掉隔墙后楼板可拆", StringName(_ops.get_removal_info(Vector2i(6, 6))["reason"]) == M2DeckOps.OK)
	_check("拆穿楼板成功", _controller._try_remove_m2(Vector2i(6, 6)))
	_check("(6,6) 转化为挑高开口", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.ATRIUM_OPEN)


## M2 Step 1.7d —— 拆除空白格的错误提示中文化。
func _test_remove_reason_text() -> void:
	print("[step1.7d 拆除提示文案]")
	_rebuild_world()
	_controller.set_phase(GameCycle.Phase.DAY)
	_check("空白格没有可拆目标", StringName(_ops.get_removal_info(Vector2i(1, 6))["reason"]) == M2DeckOps.ERR_NO_TARGET)
	_check("拆除空白格被拒", not _controller._try_remove_m2(Vector2i(1, 6)))
	var status: String = _hud.get_status_text()
	_check("提示是中文化文案", status.contains("无可拆除目标"))
	_check("提示不再包含原始英文 no_target", not status.contains("no_target"))


## M2 Step 1.7e —— 按列独立建舱：两座塔楼之间的空隙保持真实未建状态。
func _test_per_column_built_columns() -> void:
	print("[step1.7e 按列独立建舱]")
	_rebuild_world()
	_set_scrap(2000)
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("二层建 x=4", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("架梯子 (7,6)", _controller._try_build_ladder(Vector2i(7, 6)))
	_check("二层建 x=7", _controller._try_build_upper_deck(Vector2i(7, 5)))
	_check("二层已建列只有 4 与 7", _ops.get_built_columns(1) == [4, 7])
	_check("登记簿记着同一份列集合", _ops.get_registry().get_built_columns(1) == [4, 7])
	_check("空隙列 5 未建", not _ops.has_built_column(1, 5))
	_check("空隙列 6 未建", not _ops.has_built_column(1, 6))
	_check("登记簿里空隙列同样未建", not _ops.get_registry().has_column(1, 5) and not _ops.get_registry().has_column(1, 6))
	_check("空隙格保持 VOID 未建", _grid.get_cell_type(Vector2i(5, 4)) == GridModel.CellType.VOID and _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.VOID)
	_check("空隙列不生成层间楼板", _grid.get_cell_type(Vector2i(5, 6)) == GridModel.CellType.VOID and _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.VOID)
	_check("空隙列不渲染室内底色", not _view.is_interior_cell(Vector2i(5, 4)) and not _view.is_interior_cell(Vector2i(6, 5)))
	_check("空隙列不渲染层间舱壁底色", not _view.is_interior_cell(Vector2i(5, 6)) and not _view.is_interior_cell(Vector2i(6, 6)))
	_check("底层连续甲板内部仍是船体内部", _view.is_interior_cell(Vector2i(5, 7)))

	# 逐列扩建：填第 1 列保持普通甲板，最后 1 列合拢才长隔墙。
	_check("逐列扩建 x=5", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("已建列变成 4/5/7", _ops.get_built_columns(1) == [4, 5, 7])
	_check("填补的第 1 列是普通甲板", _grid.get_cell_type(Vector2i(5, 5)) == GridModel.CellType.FLOOR)
	_check("填补的第 1 列不生成隔墙", _partition_columns(5).is_empty())
	_check("最后 1 列合拢 x=6", _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("合拢后只生成 1 列隔墙", _partition_columns(5) == [6])
	_check("已建列变成 4..7", _ops.get_built_columns(1) == [4, 5, 6, 7])
	_check("合拢后整段连续甲板重新算作船体内部", _view.is_interior_cell(Vector2i(5, 5)))
	_check("连续甲板内部仍是船体内部", _view.is_interior_cell(Vector2i(5, 7)))

	# 拆掉一列：登记簿同步注销。
	_check("拆掉二层 x=7", _controller._try_remove_m2(Vector2i(7, 5)))
	_check("拆后已建列变成 4/5/6", _ops.get_built_columns(1) == [4, 5, 6])
	_check("拆后 x=7 不再算已建", not _ops.has_built_column(1, 7))


## M2 Step 1.7e —— 高架平台是单向半透栈道：上不去，但能按 S 落穿下层。
func _test_platform_one_way() -> void:
	print("[step1.7e 单向半透平台]")
	_rebuild_world()
	_set_scrap(900)
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 6)))
	_check("舱内二层平台 (5,7) 合法", _ops.check_build_platform(Vector2i(5, 7)) == M2DeckOps.OK)
	_check("铺平台 (5,7)", _controller._try_build_platform(Vector2i(5, 7)))
	_check("平台格生效", _grid.is_platform(Vector2i(5, 7)))
	_check("平台只是覆盖层不改格子语义", _grid.get_cell_type(Vector2i(5, 7)) == GridModel.CellType.FLOOR)

	_player.set_active(true)
	# 开局就站在平台正下方 (5,8)，这一列没有梯子：按上键不许向上穿过平台。
	_check("开局位于平台正下方 (5,8)", _player.get_grid_cell() == Vector2i(5, 8))
	_check("平台正下方按上键不能向上穿越", not _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("仍停在 (5,8)", _player.get_grid_cell() == Vector2i(5, 8))

	# 从梯井格水平踏上平台，再按 S 单向落穿。
	_check("走到梯子列 (4,8)", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("位于 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))
	_check("上到梯井格 (4,7)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于梯井格 (4,7)", _player.get_grid_cell() == Vector2i(4, 7))
	_check("从梯井格水平踏上平台", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("站在平台 (5,7)", _player.get_grid_cell() == Vector2i(5, 7))
	_check("平台上按上键不能上穿", not _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("仍停在平台 (5,7)", _player.get_grid_cell() == Vector2i(5, 7))
	_check("平台可以向下单向落穿", _player.try_move(Vector2i(0, 1)))
	_player.advance(2.0)
	_check("落回下层可行走格 (5,8)", _player.get_grid_cell() == Vector2i(5, 8))
	_check("落穿后按上键也不能重新上穿平台", not _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("仍停在 (5,8)", _player.get_grid_cell() == Vector2i(5, 8))
	_player.set_active(false)


## M2 Step 1.7f —— 端到端：真实建造入口合拢两段甲板必须长出 1 列 PARTITION。
func _test_merge_partition_e2e() -> void:
	print("[step1.7f 合拢端到端]")
	_rebuild_world()
	_set_scrap(4000)
	# 全部走 M2DeckOps 的正式建造入口，不碰任何辅助判定函数。
	_check("架梯子 (4,6)", _ops.apply_build_ladder(Vector2i(4, 6)))
	_check("Deck1 建 x=4", _ops.apply_build_upper_deck(1, 4))
	_check("架梯子 (7,6)", _ops.apply_build_ladder(Vector2i(7, 6)))
	_check("Deck1 建 x=7", _ops.apply_build_upper_deck(1, 7))
	_check("两段之间还没有隔墙", _partition_columns(5).is_empty())
	_check("Deck1 建 x=5", _ops.apply_build_upper_deck(1, 5))
	_check("填补第 1 列是普通甲板", _grid.get_cell_type(Vector2i(5, 4)) == GridModel.CellType.FLOOR and _grid.get_cell_type(Vector2i(5, 5)) == GridModel.CellType.FLOOR)
	_check("填补第 1 列没有长出隔墙", _partition_columns(5).is_empty())
	_check("Deck1 建 x=6 合拢", _ops.apply_build_upper_deck(1, 6))
	_check("合拢列上半格是舱内隔墙", _grid.get_cell_type(Vector2i(6, 4)) == GridModel.CellType.PARTITION)
	_check("合拢列下半格是舱内隔墙", _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.PARTITION)
	_check("整层只长出 1 列隔墙", _partition_columns(5) == [6])
	_check("已建列同步登记", _ops.get_built_columns(1) == [4, 5, 6, 7])


## 搭出“拆板架台”的实机场景：Deck 1 的 x=6 楼板被拆成挑高开口，
## 并在层间开口与底舱铺出半透平台栈道。全部走正式建造 / 拆除入口。
func _build_platform_stack_world() -> void:
	_rebuild_world()
	_set_scrap(4000)
	_ops.apply_build_ladder(Vector2i(4, 6))
	_ops.apply_build_upper_deck(1, 4)
	_ops.apply_build_upper_deck(1, 6)
	_ops.apply_build_upper_deck(1, 7)
	_ops.apply_remove_at(Vector2i(6, 6))
	_ops.apply_build_platform(Vector2i(5, 7))
	_ops.apply_build_platform(Vector2i(6, 7))
	_ops.apply_build_platform(Vector2i(5, 6))
	_ops.apply_build_platform(Vector2i(6, 6))


## M2 Step 1.7f —— 端到端：拆板架台后角色能沿平台栈道上下穿梭。
func _test_platform_stack_e2e() -> void:
	print("[step1.7f 拆板架台上下穿越]")
	_build_platform_stack_world()
	_check("(6,6) 楼板已拆成挑高开口", _grid.get_cell_type(Vector2i(6, 6)) == GridModel.CellType.ATRIUM_OPEN)
	_check("层间开口铺上平台", _grid.is_platform(Vector2i(6, 6)))
	_check("底舱 (6,7) 铺上平台", _grid.is_platform(Vector2i(6, 7)))
	_check("(5,6) 是半透平台", _grid.is_platform(Vector2i(5, 6)))
	_check("平台不改格子主类型", _grid.get_cell_type(Vector2i(6, 7)) == GridModel.CellType.FLOOR)

	# —— 向上穿梭：底舱平台 → 层间平台 → 二层甲板 ——
	_player.set_active(true)
	_check("走到梯子列 (4,8)", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("位于 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))
	_check("上到梯井格 (4,7)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于梯井格 (4,7)", _player.get_grid_cell() == Vector2i(4, 7))
	_check("右移踏上底舱平台 (5,7)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("位于平台 (5,7)", _player.get_grid_cell() == Vector2i(5, 7))
	_check("再右移到平台 (6,7)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("位于平台 (6,7)", _player.get_grid_cell() == Vector2i(6, 7))
	_check("按 W 沿平台栈道踏上层间平台", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于层间平台 (6,6)", _player.get_grid_cell() == Vector2i(6, 6))
	_check("按 W 踏上二层甲板", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于二层甲板 (6,5)", _player.get_grid_cell() == Vector2i(6, 5))
	_check("二层之上没有三层地板时按 W 被屋顶钳制", not _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("仍停在二层甲板 (6,5)", _player.get_grid_cell() == Vector2i(6, 5))
	_player.set_active(false)

	# —— 向下落穿：层间平台 → 底舱平台 → 底舱地板 ——
	_build_platform_stack_world()
	_player.set_active(true)
	_check("走到梯子列 (4,8)", _player.try_move(Vector2i(-1, 0)))
	_player.advance(2.0)
	_check("上到梯井格 (4,7)", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("右移踏上底舱平台 (5,7)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("再右移到平台 (6,7)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("位于平台 (6,7)", _player.get_grid_cell() == Vector2i(6, 7))
	_check("按 W 踏上层间平台", _player.try_move(Vector2i(0, -1)))
	_player.advance(2.0)
	_check("位于层间平台 (6,6)", _player.get_grid_cell() == Vector2i(6, 6))
	_check("在层间平台按 S 落穿到底舱平台", _player.try_move(Vector2i(0, 1)))
	_player.advance(2.0)
	_check("落到底舱平台 (6,7)", _player.get_grid_cell() == Vector2i(6, 7))
	_check("再按 S 落穿到底舱地板", _player.try_move(Vector2i(0, 1)))
	_player.advance(2.0)
	_check("落回底舱地板 (6,8)", _player.get_grid_cell() == Vector2i(6, 8))
	_check("落回地板后仍站得住", _player.is_on_solid_cell())
	_player.set_active(false)


## M2 Step 2b-2 —— 先搭梯子（含覆盖层格的室外连续梯）后再建上层舱室，与毗邻梯井隔墙打通。
func _test_upper_over_existing_ladder_and_partition() -> void:
	print("[step2b-2 上层扩建覆盖已有梯子与隔墙打通]")
	# 1. 先在 x=4 搭过渡行梯子 (4,6)，再在目标区域放置室外竖梯格 (4,5)/(4,4)，上层扩建不得被 ERR_OCCUPIED 拦截。
	_rebuild_world()
	_set_scrap(4000)
	_check("先在 (4,6) 架设梯子", _controller._try_build_ladder(Vector2i(4, 6)))
	_grid.set_cell_type(Vector2i(4, 5), GridModel.CellType.LADDER)
	_grid.set_cell_type(Vector2i(4, 4), GridModel.CellType.LADDER)
	_check("校验允许上层扩建覆盖已有室外梯子", _ops.check_build_upper_deck(1, 4) == M2DeckOps.OK)
	var before_scrap: int = _economy.get_scrap()
	_check("执行上层扩建 (4,5) 成功", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("上层扩建正常扣除 12 废料", _economy.get_scrap() == before_scrap - 12)
	_check("新建列已登记到 Deck 1", _ops.has_built_column(1, 4))
	_check("原有过渡梯 (4,6) 完整保留", _grid.is_ladder(Vector2i(4, 6)))
	_check("新舱室已形成室内梯井 (4,4..5)", _grid.get_cell_type(Vector2i(4, 5)) == GridModel.CellType.FLOOR and _grid.get_cell_type(Vector2i(4, 4)) == GridModel.CellType.FLOOR)
	_check("无空中孤岛", _ops.find_airborne_cells().is_empty())

	# 2. 继续向右侧扩建 (5,5)，并保留旁侧相邻独立舱室 x=7 合拢形成隔墙 x=6，再验证打通舱壁。
	_check("向右侧扩建上层 (5,5)", _controller._try_build_upper_deck(Vector2i(5, 5)))
	_check("另起一侧梯子 (7,6)", _controller._try_build_ladder(Vector2i(7, 6)))
	_check("另起独立上层舱室 (7,5)", _controller._try_build_upper_deck(Vector2i(7, 5)))
	_check("在 (6,6) 先架梯子再扩建 (6,5) 合拢", _controller._try_build_ladder(Vector2i(6, 6)) and _controller._try_build_upper_deck(Vector2i(6, 5)))
	_check("合拢列 (6,4..5) 生成未打通隔墙", _grid.get_cell_type(Vector2i(6, 4)) == GridModel.CellType.PARTITION and _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.PARTITION)
	_check("毗邻梯井的舱内隔墙允许拆除打通", StringName(_ops.get_removal_info(Vector2i(6, 5))["reason"]) == M2DeckOps.OK)
	_check("执行打通舱壁 (6,5) 成功", _controller._try_remove_m2(Vector2i(6, 5)))
	_check("打通后 (6,4..5) 变为可通行 FLOOR", _grid.get_cell_type(Vector2i(6, 4)) == GridModel.CellType.FLOOR and _grid.get_cell_type(Vector2i(6, 5)) == GridModel.CellType.FLOOR)
	_check("过渡梯 (6,6) 与 (4,6) 均保持连通", _grid.is_ladder(Vector2i(6, 6)) and _grid.is_ladder(Vector2i(4, 6)))

	# 3. 角色从底层沿原有梯子爬上新扩建二层，并横向穿行整个打通后的二层舱室。
	_player.set_active(true)
	_player.try_move(Vector2i(-1, 0))
	_player.advance(2.0)
	_check("走到梯列 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))
	_player.set_climb_hold(-1)
	_player.advance(2.0)
	_player.set_climb_hold(0)
	_check("沿原有梯子顺滑爬进新建二层 (4,5)", _player.get_grid_cell() == Vector2i(4, 5))
	_check("横向走进相邻二层舱室 (5,5)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("穿过已打通隔墙 (6,5)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("到达 (6,5)", _player.get_grid_cell() == Vector2i(6, 5))
	_check("继续走入另一侧二层舱室 (7,5)", _player.try_move(Vector2i(1, 0)))
	_player.advance(2.0)
	_check("顺利到达另一侧二层舱室 (7,5)", _player.get_grid_cell() == Vector2i(7, 5))
	_player.set_active(false)


## 可建造水密隔墙（BUILD_PARTITION）校验、防误埋拦截、扣费与可逆闭环。
func _test_build_partition() -> void:
	print("[step1 build_partition 隔墙建造与防误埋]")
	_rebuild_world()
	_set_scrap(500)

	# 1. 建造栏入口、快捷键 Y 与 1×2 预览状态。
	_check("建造工具栏已挂上「隔墙」按钮", _hud.has_partition_button())
	_check("隔墙造价读取为 3 废料", _ops.get_cost_partition() == 3)
	_controller.set_mode(BuildController.BuildMode.FURNITURE)
	_controller._handle_key(KEY_Y)
	_check("按 Y 键切到 BUILD_PARTITION 模式", _controller.get_mode() == BuildController.BuildMode.BUILD_PARTITION)

	var ok_preview_floor: Dictionary = _controller.get_preview_state(Vector2i(5, 8))
	var ok_preview_win: Dictionary = _controller.get_preview_state(Vector2i(5, 7))
	_check("悬停合法室内空列底行预览为绿色且覆盖 1×2 双格",
		int(ok_preview_floor["state"]) == BuildController.PreviewState.OK \
		and ok_preview_floor["origin"] == Vector2i(5, 7) \
		and ok_preview_floor["size"] == Vector2i(1, 2) \
		and int(ok_preview_floor["cost"]) == 3)
	_check("悬停合法室内空列顶行同样覆盖 1×2 双格",
		int(ok_preview_win["state"]) == BuildController.PreviewState.OK \
		and ok_preview_win["origin"] == Vector2i(5, 7) \
		and ok_preview_win["size"] == Vector2i(1, 2))

	# 缺废料与黑夜权限拦截。
	_set_scrap(2)
	var poor_preview: Dictionary = _controller.get_preview_state(Vector2i(5, 8))
	_check("废料不足时预览切为琥珀黄", int(poor_preview["state"]) == BuildController.PreviewState.NO_SCRAP)
	_check("废料不足时执行建造隔墙被拒且不扣费", not _controller._try_build_partition(Vector2i(5, 8)) and _economy.get_scrap() == 2)
	_set_scrap(500)
	_controller.set_phase(GameCycle.Phase.NIGHT)
	_check("黑夜阶段禁止使用 BUILD_PARTITION", not _controller._try_build_partition(Vector2i(5, 8)) and _economy.get_scrap() == 500)
	_controller.set_phase(GameCycle.Phase.DAY)

	# 2. 合法空室内 FLOOR 列建造成功、扣费准确、双行变 PARTITION、玩家不可横向穿越。
	var scrap_before: int = _economy.get_scrap()
	_check("在合法室内空列 (5,8) 建造隔墙成功", _controller._try_build_partition(Vector2i(5, 8)))
	_check("建造隔墙准确扣除 3 废料", _economy.get_scrap() == scrap_before - 3)
	_check("window_row (5,7) 写入 PARTITION", _grid.get_cell_type(Vector2i(5, 7)) == GridModel.CellType.PARTITION)
	_check("floor_row (5,8) 写入 PARTITION", _grid.get_cell_type(Vector2i(5, 8)) == GridModel.CellType.PARTITION)
	_check("隔墙双格均阻挡通行", _grid.is_blocked(Vector2i(5, 7)) and _grid.is_blocked(Vector2i(5, 8)))

	_player.set_active(true)
	_player.position = _player._cell_to_position(Vector2i(4, 8))
	_player._cell = Vector2i(4, 8)
	_check("玩家不可横向穿越新建隔墙", not _player.try_move(Vector2i(1, 0)))
	_player.advance(0.5)
	_check("玩家仍停在隔墙左侧 (4,8)", _player.get_grid_cell() == Vector2i(4, 8))
	_player.set_active(false)

	# 3. 已有隔墙再次建造被拒；可逆闭环：建 -> 拆 -> 再建 -> 再拆。
	var before_dup: int = _economy.get_scrap()
	_check("已有隔墙列 (5,8) 禁止重复覆盖且不扣费",
		not _controller._try_build_partition(Vector2i(5, 8)) \
		and _ops.check_build_partition(Vector2i(5, 8)) == M2DeckOps.ERR_OCCUPIED \
		and _economy.get_scrap() == before_dup)

	_check("REMOVE_PARTITION 拆除新建隔墙 (5,8) 成功", _controller._try_remove_m2(Vector2i(5, 8)))
	_check("拆除后双行恢复 FLOOR",
		_grid.get_cell_type(Vector2i(5, 7)) == GridModel.CellType.FLOOR \
		and _grid.get_cell_type(Vector2i(5, 8)) == GridModel.CellType.FLOOR)
	_check("拆除后已登记永久贯通标记", _ops.is_partition_seam_removed(0, 5))

	var scrap_rebuilt: int = _economy.get_scrap()
	_check("曾打通列 (5,7) 允许再次手动砌回隔墙", _controller._try_build_partition(Vector2i(5, 7)))
	_check("再次砌回正确扣费 3 并重置贯通标记",
		_economy.get_scrap() == scrap_rebuilt - 3 \
		and _grid.get_cell_type(Vector2i(5, 7)) == GridModel.CellType.PARTITION \
		and _grid.get_cell_type(Vector2i(5, 8)) == GridModel.CellType.PARTITION \
		and not _ops.is_partition_seam_removed(0, 5))
	_check("再次砌回的隔墙依然可被 REMOVE_PARTITION 再次拆除", _controller._try_remove_m2(Vector2i(5, 7)))
	_check("二次拆除后双行恢复 FLOOR 且无残留",
		_grid.get_cell_type(Vector2i(5, 7)) == GridModel.CellType.FLOOR \
		and _grid.get_cell_type(Vector2i(5, 8)) == GridModel.CellType.FLOOR \
		and _ops.is_partition_seam_removed(0, 5))

	# 4. 拦截用例全覆盖（塞钱箱、抽水泵、梯井列、高架平台、mat_2x1、ATRIUM_OPEN、外舷窗/边界/VOID）。
	_set_scrap(2000)
	_check("放置初始塞钱箱 (7,8)", _ops.place_initial_breaker_box(_config) != GridModel.NO_OCCUPANT)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	_controller._try_build_ladder(Vector2i(4, 6))
	for x: int in [4, 3, 5, 6, 7]:
		_controller._try_build_upper_deck(Vector2i(x, 5))
	_controller._try_build_hull_wall(Vector2i(6, 6))
	_controller._try_remove_m2(Vector2i(5, 6)) # (5,6) 变为 ATRIUM_OPEN
	_controller._try_build_platform(Vector2i(5, 5)) # (5,5) 铺高架平台

	# 在底层摆好各类家具：塞钱箱在 (7,8)、抽水泵在 (8,8)、防撞箱在 (3,8)、mat_2x1 在 (5,8)-(6,8)。
	_controller.set_mode(BuildController.BuildMode.FURNITURE)
	_controller.select_block(&"pump_1x1")
	_check("在 (8,8) 放置抽水泵", _controller.place_at(Vector2i(8, 8)))
	_controller.select_block(&"crate_1x1")
	_check("在 (3,8) 放置防撞箱", _controller.place_at(Vector2i(3, 8)))
	_controller.select_block(&"mat_2x1")
	_check("在 (5,8) 放置 mat_2x1 防滑垫（占 (5,8) 与 (6,8)）", _controller.place_at(Vector2i(5, 8)))

	_controller.set_mode(BuildController.BuildMode.BUILD_PARTITION)
	var reject_cases: Array[Array] = [
		["船外保留外舷窗列 (0,8)", Vector2i(0, 8), M2DeckOps.ERR_OUT_OF_BOUNDS],
		["未建二层外舷窗列 (1,7)", Vector2i(1, 7), M2DeckOps.ERR_NOT_INTERIOR],
		["未建二层外舷窗列 (2,4)", Vector2i(2, 4), M2DeckOps.ERR_NOT_INTERIOR],
		["船体最外侧边界列 (2,8)", Vector2i(2, 8), M2DeckOps.ERR_OUTER_BOUNDARY],
		["船体最外侧边界列 (9,8)", Vector2i(9, 8), M2DeckOps.ERR_OUTER_BOUNDARY],
		["夹层承重舱壁 HULL_WALL (6,6)", Vector2i(6, 6), M2DeckOps.ERR_WRONG_ROW],
		["塞钱箱所在列 (7,8)", Vector2i(7, 8), M2DeckOps.ERR_OCCUPIED],
		["抽水泵所在列 (8,8)", Vector2i(8, 8), M2DeckOps.ERR_OCCUPIED],
		["防撞箱所在列 (3,8)", Vector2i(3, 8), M2DeckOps.ERR_OCCUPIED],
		["mat_2x1 首格所在列 (5,8)", Vector2i(5, 8), M2DeckOps.ERR_OCCUPIED],
		["mat_2x1 次格所在列 (6,8)", Vector2i(6, 8), M2DeckOps.ERR_OCCUPIED],
		["梯井下方列 (4,8)", Vector2i(4, 8), M2DeckOps.ERR_LADDER_WELL],
		["梯井上方列 (4,5)", Vector2i(4, 5), M2DeckOps.ERR_LADDER_WELL],
		["高架平台所在列 (5,5)", Vector2i(5, 5), M2DeckOps.ERR_OCCUPIED],
		["ATRIUM_OPEN 挑高格自身 (5,6)", Vector2i(5, 6), M2DeckOps.ERR_WRONG_ROW],
		["ATRIUM_OPEN 正下方列 (5,8)", Vector2i(5, 8), M2DeckOps.ERR_OCCUPIED],
	]
	for entry: Array in reject_cases:
		var desc: String = str(entry[0])
		var pos: Vector2i = entry[1] as Vector2i
		var expected_err: StringName = entry[2] as StringName
		var s_before: int = _economy.get_scrap()
		var check_code: StringName = _ops.check_build_partition(pos)
		var built: bool = _controller._try_build_partition(pos)
		_check("拦截 %s（不扣费）" % desc, not built and check_code == expected_err and _economy.get_scrap() == s_before)

	# 单独测一列下方是 ATRIUM_OPEN 但无高架平台覆盖的二层列 (6,5)（先拆掉 (6,6) 舱壁变为 ATRIUM_OPEN）。
	_check("拆 (6,6) 变为 ATRIUM_OPEN", _controller._try_remove_m2(Vector2i(6, 6)))
	var s_atrium: int = _economy.get_scrap()
	_check("拦截悬空在 ATRIUM_OPEN 上方的列 (6,5)（无实体底板支撑且不扣费）",
		not _controller._try_build_partition(Vector2i(6, 5)) \
		and _ops.check_build_partition(Vector2i(6, 5)) == M2DeckOps.ERR_NO_SUPPORT \
		and _economy.get_scrap() == s_atrium)


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  " + label)
