
extends Node
## M2 Step 1 / 1.5 / 1.6 / 1.7 专项自检：
## 废料经济 + 4×2 破板开局 + 动态扩建 + 舷窗外推 + 白昼无损拆建 +
## 状态机与数值漏洞修缮 + 零占格水密门 + 动态高上限船体 + 双轨修船 + 序列化接口 +
## 图连通性拆除校验 + 层间楼板开合与梯子前置校验 +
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
	_test_build_on_actor_allowed()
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
	_test_cabin_edges()
	_test_bulkhead_2x2()
	_test_hud_layout()
	_test_preview_states()
	await _test_hud_768_layout()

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
		if cell_type == GridModel.CellType.FLOOR:
			columns.append(x)
	return columns


## 某一行的舱内隔墙列（自检用）。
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
	_check("层周期 2 行", ConfigLoader.get_int(decks_cfg, "row_period", 0) == 2)
	_check("最多 5 层", ConfigLoader.get_int(decks_cfg, "max_decks", 0) == 5)
	_check("水密隔墙成本 3", ConfigLoader.get_int(build, "build_partition", 0) == 3)
	_check("高架平台成本 3", ConfigLoader.get_int(build, "build_platform", 0) == 3)
	_check("平台 80% 返还", ConfigLoader.get_float(refund, "platform", 0.0) == 0.8)
	_check("最高层头格", ConfigLoader.get_int(grid_cfg, "top_extent", 0) == 1)
	var boundary: Dictionary = ConfigLoader.get_dict(_config, "boundary")
	_check("外缘保留 1 列", ConfigLoader.get_int(boundary, "reserve_edge_columns", 0) == 1)
	_check("已移除单梯悬挑上限", not boundary.has("max_ladder_cantilever"))
	var hull: Dictionary = ConfigLoader.get_dict(_config, "hull")
	_check("基础船体 4", ConfigLoader.get_int(hull, "base_hull_hp", 0) == 4)
	_check("每 4 列 +1 上限", ConfigLoader.get_int(hull, "hull_hp_per_2_columns", 0) == 1)
	_check("船体硬上限 12", ConfigLoader.get_int(hull, "max_hull_hp_cap", 0) == 12)
	_check("修船成本 8", ConfigLoader.get_int(hull, "hull_repair_cost", 0) == 8)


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
	_check("开局 HUD 首帧显示船体 4/4", _hud.get_hull_text() == "船体 4/4")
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
	_rebuild_world()
	_set_scrap(9000)
	var head := Vector2i(4, 7)
	var foot := Vector2i(4, 6)
	var before := _economy.get_scrap()
	_check("无舱不能搭梯", _ops.check_build_ladder(foot) == M2DeckOps.ERR_NOT_INTERIOR and not _controller._try_build_ladder(foot))
	_check("拒绝搭梯不扣款", _economy.get_scrap() == before)
	_check("先扩建上层", _controller._try_build_upper_deck(foot))
	_check("未搭梯不可达", not CrewNavigator.is_reachable(_grid, _ops, Vector2i(4, 8), foot))
	_check("搭梯", _controller._try_build_ladder(head))
	_check("梯子与楼板独立", _grid.is_ladder(head) and _ops.has_floor_below(foot))
	_check("楼板与梯子扣费", _economy.get_scrap() == before - 20)
	_check("不可重复架梯", not _controller._try_build_ladder(head))
	_check("最顶层舱内可单独建梯", _controller._try_build_ladder(foot))
	_check("顶层梯子打通露天顶甲板", CrewNavigator.can_stand(_grid, _ops, Vector2i(4, 4))
		and CrewNavigator.is_reachable(_grid, _ops, Vector2i(4, 8), Vector2i(4, 4)))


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

	_check("在最外段扩上层", _controller._try_build_upper_deck(Vector2i(9, 6)))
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
	_rebuild_world()
	_set_scrap(9000)
	var head := Vector2i(4, 7)
	_ops.apply_build_upper_deck(1, 4)
	_check("架梯", _controller._try_build_ladder(head))
	var paid := _economy.get_scrap()
	_check("拆梯", _controller._try_remove_m2(head))
	_check("梯子退款", _economy.get_scrap() == paid + 6)
	_check("头格还原且舱体完好", not _grid.is_ladder(head) and _grid.has_h_edge(head + Vector2i.UP))
	_check("恢复梯子", _controller._try_build_ladder(head))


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
	_check("加盖 Deck1", _controller._try_build_upper_deck(Vector2i(4, 5)))
	_check("架梯子 (4,6)", _controller._try_build_ladder(Vector2i(4, 7)))
	_check("加盖 Deck2", _controller._try_build_upper_deck(Vector2i(4, 4)))
	_check("架梯子 (4,3)", _controller._try_build_ladder(Vector2i(4, 5)))
	var upper_leak_row: int = _ops.get_decks()[2].floor_row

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
				_check("漏水只出现在底层 y=8 或结构承重开放的高层", hazard.get_cell().y == 8 or hazard.get_cell().y == upper_leak_row)
			else:
				_check("撞窗威胁在外缘舷窗格", _ops.get_window_cells().has(hazard.get_cell()))
				if _grid.deck_index(hazard.get_cell().y) > 0:
					upper_window_seen += 1
			_hazards.repair_near(hazard.get_cell(), 10.0)
	_check("确实刷出过漏水", leak_seen > 0)
	_check("二、三层外缘舷窗能刷出撞窗危机", upper_window_seen > 0)


func _test_build_on_actor_allowed() -> void:
	print("[build on actor allowed + relocate]")
	_rebuild_world()
	_set_scrap(40)
	EventBus.player_cell_changed.emit(Vector2i(5, 8))
	_clear_cell(Vector2i(5, 8))
	var fixture := {"id": "actor_test_solid_1x1", "passable": false, "size": {"x": 1, "y": 1}, "cost": 1, "display_name": "测试实心块"}
	var def: BlockDefinition = BlockCatalog._parse(fixture)
	_catalog[def.id] = def
	_controller.register_block_meta({"id": "actor_test_solid_1x1", "cost": 1})
	var before: int = _economy.get_scrap()
	_controller.select_block(&"actor_test_solid_1x1")
	_check("白昼允许在角色所在格放置实体阻挡方块", _controller.place_at(Vector2i(5, 8)))
	_check("放置后角色自动移位至有效可站立格", _controller._actor_cell != Vector2i(5, 8) and CrewNavigator.can_stand(_grid, _ops, _controller._actor_cell))
	_check("放置成功后正常扣除废料", _economy.get_scrap() == before - 1)


func _test_leak_avoid_furniture() -> void:
	print("[leak co-locate passable furniture]")
	_rebuild_world()
	_set_scrap(200)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	EventBus.player_cell_changed.emit(Vector2i(1, 1))
	var columns: Array[int] = _floor_columns(8)
	var crate_definition: BlockDefinition = _catalog.get(&"crate_1x1") as BlockDefinition
	_check("正式防撞箱定义存在且可通行", crate_definition != null and crate_definition.passable)
	for x: int in columns:
		_clear_cell(Vector2i(x, 8))
		# 与正式 data/blocks_data.json 的 crate_1x1 一致：passable=true（旧测试误用 blocking=true 已纠正）。
		_grid.place_occupant(Vector2i(x, 8), Vector2i(1, 1), false, 1.0, &"crate_1x1", GridModel.SLOT_FLOOR_SOLID, ["solid_body", "window_buffer"])
	var occupied_before: int = 0
	for x: int in columns:
		if _grid.is_occupied(Vector2i(x, 8)):
			occupied_before += 1
	_check("底层被可通行防撞箱铺满", occupied_before == columns.size() and columns.size() >= 6)
	_check("满铺时破洞候选池仍覆盖全部地板格", _hazards.get_leak_candidate_cells().size() == columns.size())

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	var crushed_before: int = _crushed_count
	var leak_seen: int = 0
	var leak_on_crate: int = 0
	for i: int in range(12):
		_hazards.spawn_once()
		var snapshot: Array = _hazards.get_active_hazards().duplicate()
		for item: Variant in snapshot:
			var hazard: Interactable = item
			if hazard.get_kind() == &"leak":
				leak_seen += 1
				_check("满铺时漏水仍落在底层", hazard.get_cell().y == 8)
				if _grid.is_occupied(hazard.get_cell()):
					leak_on_crate += 1
			_hazards.repair_near(hazard.get_cell(), 10.0)
	_check("满铺时仍刷出普通破洞漏水", leak_seen > 0)
	_check("可通行家具脚下同权进入候选并刷出共格破洞", leak_on_crate > 0)
	_check("满铺时绝不挤毁/移除家具", _crushed_count == crushed_before)
	var occupied_after: int = 0
	for x: int in columns:
		if _grid.is_occupied(Vector2i(x, 8)):
			occupied_after += 1
	_check("选点后家具占格数量保持不变", occupied_after == occupied_before)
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

	for i in [1, 2]:
		var upper := _ops.get_decks()[i]
		for x in range(1, 15):
			_check("扩建第 %d 层 x=%d" % [i+1,x], _controller._try_build_upper_deck(Vector2i(x, upper.floor_row)))
		for x in [1, 4, 9, 14]:
			_check("架梯 x=%d" % x, _controller._try_build_ladder(Vector2i(x, upper.floor_row + 1)))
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
	_rebuild_world()
	_set_scrap(9000)
	for x in [4, 7, 5, 6]:
		_check("加盖 %d" % x, _ops.apply_build_upper_deck(1, x))
	_check("合拢不生墙", _grid.bulkheads.is_empty() and _ops.get_built_columns(1).size() == 4)
	var p := Vector2i(6, 6)
	_check("手动加墙", _controller._try_build_partition(p))
	_check("两侧保持可走", CrewNavigator.is_reachable(_grid, _ops, p, p + Vector2i.LEFT))
	_check("拆墙不拆格", _controller.remove_partition(p) and _grid.has_v_edge(p))


func _test_ground_furniture_rules() -> void:
	print("[step1.6 地面家具约束]")
	_rebuild_world()
	_set_scrap(800)
	for x: int in [3, 2, 8, 9]:
		_controller._try_expand_deck(Vector2i(x, 8))
	# 先造一段 Deck1 隔墙，用来验证隔墙格不可放置。
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_ladder(Vector2i(4, 7))
	_controller._try_build_upper_deck(Vector2i(7, 5))
	_controller._try_build_ladder(Vector2i(7, 7))
	_controller._try_build_upper_deck(Vector2i(5, 5))
	_controller._try_build_upper_deck(Vector2i(6, 5))
	_check("手动隔墙", _controller._try_build_partition(Vector2i(6, 6)))

	_controller.select_block(&"crate_1x1")
	var before: int = _economy.get_scrap()
	_check("上半格 y=7 禁止放地面实体", not _controller.place_at(Vector2i(8, 7)))
	_check("被拒不扣废料", _economy.get_scrap() == before)
	_check("悬停判定同样拒绝上半格", _controller._check_current_mode(Vector2i(8, 7)) == M2DeckOps.ERR_WRONG_ROW)
	_check("底行 y=8 可以放", _controller.place_at(Vector2i(8, 8)))
	_check("舷窗格禁止放", not _controller.place_at(Vector2i(1, 7)))
	_check("隔墙上半格禁止放", not _controller.place_at(Vector2i(6, 4)))
	_check("隔墙旁底格可放", _controller.place_at(Vector2i(6, 6)))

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
	_check("薄墙不占墙挂槽", _controller.place_at(Vector2i(6, 6)))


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
	_check("基础船体 4", _ops.get_base_hull_hp() == 4)
	_check("船体硬上限 12", _ops.get_max_hull_hp_cap() == 12)
	_check("初始 4 列 → 上限 4", _ops.get_total_deck_columns() == 4 and _ops.compute_max_hull_hp() == 4)
	_check("开局船体 4/4", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 4)

	_set_scrap(800)
	_check("扩建到 5 列", _controller._try_expand_deck(Vector2i(8, 8)))
	_check("5 列仍为上限 4", _ops.compute_max_hull_hp() == 4)
	_check("扩建到 6 列", _controller._try_expand_deck(Vector2i(3, 8)))
	_check("6 列仍为上限 4（每 4 列 +1 上限）", _ops.get_total_deck_columns() == 6 and _ops.compute_max_hull_hp() == 4)
	_check("扩列不白加当前血量", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 4)
	_check("扩建到 7 列", _controller._try_expand_deck(Vector2i(9, 8)))
	_check("7 列仍为上限 4", _ops.compute_max_hull_hp() == 4)
	_check("扩建到 8 列", _controller._try_expand_deck(Vector2i(2, 8)))
	_check("8 列 → 上限 5", _ops.compute_max_hull_hp() == 5)
	_check("上限提升不白加当前血量", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 5)

	_check("拆除 x=2", _controller._try_remove_m2(Vector2i(2, 8)))
	_check("拆除 x=9", _controller._try_remove_m2(Vector2i(9, 8)))
	_check("6 列 → 上限回落到 4", _ops.compute_max_hull_hp() == 4)
	_check("回落时当前血量保持 4 不损失", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 4)

	_check("重新扩建 x=2", _controller._try_expand_deck(Vector2i(2, 8)))
	_check("重新扩建 x=9", _controller._try_expand_deck(Vector2i(9, 8)))
	_check("重新扩建只回到上限 5 且不白加当前血量", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 5)
	_check("再次拆除 x=2", _controller._try_remove_m2(Vector2i(2, 8)))
	_check("再次拆除 x=9", _controller._try_remove_m2(Vector2i(9, 8)))
	_check("反复建拆刷不出额外血量", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 4)

	# 继续扩列至 12 列验证每 4 列 +1 上限公式（12 列 → 4 + floor((12-4)/4) = 6）。
	for col: int in [2, 1, 9, 10, 11, 12]:
		_controller._try_expand_deck(Vector2i(col, 8))
	_check("12 列 → 上限 6（每 4 列 +1）", _ops.get_total_deck_columns() == 12 and _ops.compute_max_hull_hp() == 6)
	_check("12 列扩列后当前血量仍不白加", _hazards.get_hull() == 4 and _hazards.get_hull_max() == 6)


func _test_hull_repair_and_overnight() -> void:
	print("[step1.6 双轨修船]")
	_rebuild_world()
	_check("修船成本 8", _hazards.get_hull_repair_cost() == 8)
	_set_scrap(100)
	_check("满血时不能修船", not _hazards.can_repair_hull(_economy))
	_check("满血时修船被拒", not _hazards.repair_hull(_economy))
	_check("满血不扣废料", _economy.get_scrap() == 100)

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("刷两处漏水", _hazards.spawn_at(&"leak", Vector2i(6, 8)) and _hazards.spawn_at(&"leak", Vector2i(7, 8)))
	_hazards.advance(_hazards.get_breach_seconds() + 1.0)
	_check("两处爆发扣到 2", _hazards.get_hull() == 2)
	_check("黑夜不能修船", not _hazards.can_repair_hull(_economy))

	_hazards.set_phase(GameCycle.Phase.SUMMARY)
	_check("过夜自动 +1（2 → 3）", _hazards.get_hull() == 3)

	_hazards.set_phase(GameCycle.Phase.DAY)
	var before: int = _economy.get_scrap()
	_check("白昼可以修船", _hazards.can_repair_hull(_economy))
	_check("白昼花废料修船成功", _hazards.repair_hull(_economy))
	_check("修船 +1 船体", _hazards.get_hull() == 4)
	_check("修船扣 8 废料", _economy.get_scrap() == before - 8)
	_check("满血后不能再修", not _hazards.can_repair_hull(_economy))

	_hazards.set_phase(GameCycle.Phase.NIGHT)
	_check("再刷两处漏水", _hazards.spawn_at(&"leak", Vector2i(6, 8)) and _hazards.spawn_at(&"leak", Vector2i(7, 8)))
	_hazards.advance(_hazards.get_breach_seconds() + 1.0)
	_check("再次扣到 2", _hazards.get_hull() == 2)
	_hazards.set_phase(GameCycle.Phase.SUMMARY)
	_check("过夜回血到 3", _hazards.get_hull() == 3)
	_hazards.set_phase(GameCycle.Phase.DAY)
	_set_scrap(5)
	_check("废料不足时不能修船", not _hazards.can_repair_hull(_economy))
	_check("废料不足时修船被拒", not _hazards.repair_hull(_economy))
	_check("被拒不扣废料", _economy.get_scrap() == 5)
	_check("被拒船体不变", _hazards.get_hull() == 3)

	_hud.refresh_now(4, 4, 100)
	_check("满血时修船按钮禁用", not _hud.is_repair_enabled())
	_hud.refresh_now(3, 4, 5)
	_check("废料不足时修船按钮禁用", not _hud.is_repair_enabled())
	_hud.refresh_now(3, 4, 100)
	_check("可修时修船按钮启用", _hud.is_repair_enabled())


func _test_serialize_roundtrip() -> void:
	print("[step1.6 序列化]")
	_rebuild_world()
	_set_scrap(300)
	_controller._try_expand_deck(Vector2i(8, 8))
	_controller._try_build_upper_deck(Vector2i(4, 5))
	_controller._try_build_ladder(Vector2i(4, 7))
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

	_check("开局首帧 HUD 显示船体 4/4", hud.get_hull_text() == "船体 4/4")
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

func _test_cabin_edges() -> void:
	_rebuild_world()
	_set_scrap(9000)
	for i in range(1, 5):
		var deck := _ops.get_decks()[i]
		_check("层高 %d" % i, _grid.logical_row(deck.floor_row) == 2*i and _grid.logical_row(deck.window_row) == 2*i+1)
		for x in range(4, 15):
			_check("连续侧向扩建 %d,%d" % [x,i], _ops.apply_build_upper_deck(i, x))
		_check("搭梯 %d" % i, _ops.apply_build_ladder(Vector2i(5, deck.floor_row + 1)))
		_check("上层可达 %d" % i, CrewNavigator.is_reachable(_grid, _ops, Vector2i(5, 8), Vector2i(14, deck.floor_row)))
	_check("顶舱梯子连通露天顶甲板", _ops.apply_build_ladder(Vector2i(5, 0))
		and CrewNavigator.is_reachable(_grid, _ops, Vector2i(5, 8), Vector2i(5, -2)))
	_check("最高舱无外部平台", not _ops.apply_build_platform(Vector2i(3, -1)))
	_check("无悬空孤岛", _ops.find_airborne_cells().is_empty())
	_check("拒绝第六层", not _ops.apply_build_upper_deck(5, 5))
	_rebuild_world()
	_set_scrap(1000)
	var foot := Vector2i(4, 6)
	_check("拒绝孤岛", not _ops.apply_build_upper_deck(1, 12))
	_check("纵向扩建", _controller._try_build_upper_deck(foot) and _ops.apply_build_upper_deck(2, 4))
	_check("防断开", _ops.get_removal_info(foot).reason == M2DeckOps.ERR_DISCONNECT)
	_controller.select_block(&"crate_1x1")
	_check("实体家具", _controller.place_at(foot))
	_check("拆板保护", _ops.check_floor_toggle(foot) == &"move_furniture" and not _controller._try_toggle_floor(foot))
	_check("拆家具再拆板", _controller.remove_at(foot) and _controller._try_toggle_floor(foot))
	_check("缺板禁止站立", not CrewNavigator.can_stand(_grid, _ops, foot))
	_check("缺板禁止地面家具", not _controller.place_at(foot))
	_check("拆板位平台成为透水栈桥", _controller._try_build_platform(foot)
		and _grid.is_platform(foot) and CrewNavigator.can_stand(_grid, _ops, foot)
		and not _ops.has_floor_below(foot))
	_check("拆板位平台只承轻型1×1", _controller.place_at(foot) and _grid.is_occupied(foot))
	_check("清空设施后可拆平台", _controller.remove_at(foot)
		and _controller._try_build_platform(foot) and not _grid.is_platform(foot))
	_check("拆平台补板恢复承重", _controller._try_toggle_floor(foot) and _ops.has_floor_below(foot))
	_check("窗行和脚行同层", _ops.normalize_cell(foot + Vector2i.UP) == foot)
	var seam := Vector2i(5, 8)
	_check("外边界禁止薄墙", not _controller._try_build_partition(seam + Vector2i.LEFT))
	_check("整层原子操作", _controller._try_build_partition(seam + Vector2i.UP) and _ops.check_build_partition(seam) == M2DeckOps.ERR_OCCUPIED)
	_check("墙不占格", not _grid.is_occupied(seam) and _grid.bulkheads.size() == 1)
	_controller.select_block(&"mat_2x1")
	_check("家具不能穿墙", not _controller.place_at(seam + Vector2i.LEFT))
	_check("拆除后贯通", _controller.remove_partition(seam) and _grid.bulkheads.is_empty())
	_check("上下层不会串墙", not _controller._try_build_partition(Vector2i(5, 6)))
	_check("工具按钮", _hud._tool_buttons.has(BuildController.BuildMode.BUILD_PARTITION))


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
	_check("工具栏保留高架平台并提供楼板工具", _hud._tool_buttons.has(BuildController.BuildMode.BUILD_PLATFORM)
		and _hud._tool_buttons.has(BuildController.BuildMode.TOGGLE_FLOOR))
	_check("修船按钮文案完整", _hud.get_repair_button_text() == "修补船体 (8)")
	_check("工具栏最小宽度不超过视口", _hud.get_toolbar_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)
	_check("顶部状态栏最小宽度不超过视口", _hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)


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


func _test_hud_768_layout() -> void:
	print("[step1.7b 768px 窗口]")
	var previous := get_window().size
	get_window().size = Vector2i(768, 640)
	_rebuild_world()
	_check("工具栏保留高架平台并提供楼板工具", _hud._tool_buttons.has(BuildController.BuildMode.BUILD_PLATFORM)
		and _hud._tool_buttons.has(BuildController.BuildMode.TOGGLE_FLOOR))
	_check("修船按钮文案完整", _hud.get_repair_button_text() == "修补船体 (8)")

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
func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		printerr("  FAIL  " + label)
