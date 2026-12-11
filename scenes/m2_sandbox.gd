
extends Node2D
## M2 白盒场景：12×9 画布 + 4×2 核心破板 + 动态扩建 + 废料经济 + 建造工具栏。
##
## 运行：编辑器按 F5（project.godot 已把本场景设为 run/main_scene）。
## 配置：m1_config.json 作底（昼夜时长 / 危机参数），m2_config.json 覆盖（M2 画布 / 甲板 / 经济）。
##
## 本轮（M2 Step 1.7）范围：层间过渡行四态、承重舱壁、打通挑高大厅、
## 无跳跃高架平台、向上动态加盖至 5 层与视图自适应。
## M2 Step 2 之前不涉及多角色 AI 与水体表现。

const M2_CONFIG_PATH: String = "res://data/m2_config.json"
const M1_CONFIG_PATH: String = ConfigLoader.M1_CONFIG_PATH

var _grid: GridModel = null
var _ops: M2DeckOps = null
var _economy: ScrapEconomy = null
var _cycle: GameCycle = null
var _view: GridView = null
var _controller: BuildController = null
var _player: Player = null
var _hazards: HazardManager = null
var _hud: SandboxHud = null
## M2 Step 2 水电核心（纯逻辑，不进场景树）。
var _flood: FloodSystem = null
var _dawn_flood_damaged: bool = false
var _dawn_flood_damage_amount: int = 0
var _pre_dawn_hull: int = -1


func _ready() -> void:
	var config: Dictionary = _load_config()
	var block_overrides: Dictionary = config.get("blocks", {}) as Dictionary
	var block_extras: Array = config.get("blocks_extra", []) as Array
	var catalog: Dictionary = BlockCatalog.load_all(
		ConfigLoader.BLOCKS_DATA_PATH, block_overrides, block_extras
	)

	_grid = GridModel.from_config(config)
	# M2 的舷窗开在画布内部（甲板外缘），不是 M1 那种最外圈边界。
	_grid.allow_interior_windows = true

	_ops = M2DeckOps.new()
	_ops.setup(_grid, config)
	_ops.build_initial_world(config)

	_view = GridView.new()
	_view.name = "GridView"
	add_child(_view)
	_view.setup(_grid)

	# 塞钱箱（总电闸）：开局固定设施，落在初始 Deck 0 平台上。
	var box_id: int = _ops.place_initial_breaker_box(config)
	if box_id != GridModel.NO_OCCUPANT:
		var box_definition: BlockDefinition = BlockCatalog.get_definition(catalog, M2DeckOps.BREAKER_BOX_BLOCK_ID)
		var box_occupant: GridModel.Occupant = _grid.get_occupant(box_id)
		if box_definition != null and box_occupant != null:
			_view.add_block_visual(box_occupant, box_definition)

	# 先于 FloodSystem / HazardManager 捕获入夜结束前的真实船体耐久，防止过夜 +1 回血抵消黎明 >=80% 泡水扣血。
	EventBus.phase_changed.connect(_on_pre_phase_changed)

	_flood = FloodSystem.new()
	_flood.setup(_grid, _ops, config.get("flood", {}) as Dictionary)
	_view.bind_flood_system(_flood)

	_cycle = GameCycle.new()
	_cycle.name = "GameCycle"
	add_child(_cycle)
	_cycle.setup(config)
	# M2 默认手动白昼：自由规划建筑，按“进入黑夜”再开夜。
	_cycle.set_day_timer_enabled(bool(config.get("day_timer_enabled", false)))

	_economy = ScrapEconomy.new()
	_economy.name = "ScrapEconomy"
	add_child(_economy)
	_economy.setup(config, true)

	_hazards = HazardManager.new()
	_hazards.name = "HazardManager"
	_hazards.z_index = 31
	add_child(_hazards)
	_hazards.setup(config, _grid, true, _ops.get_window_cells(), _ops.get_leak_rows())
	# 船体上限随甲板列数动态增长（为后期巨舰扩容留足上限）。
	_hazards.bind_hull_ops(_ops)

	_player = Player.new()
	_player.name = "Player"
	add_child(_player)
	var ground_rows: Array[int] = _ops.get_ground_rows()
	# 出生点取自底层核心破板：x = 破板左边界 + 1，y = 破板承重底行。
	var initial: Dictionary = ConfigLoader.get_dict(config, "initial")
	var core: Dictionary = ConfigLoader.get_dict(initial, "core_platform")
	var spawn_cell: Vector2i = Vector2i(
		ConfigLoader.get_int(core, "x_from", 4) + 1,
		ConfigLoader.get_int(core, "y_to", 8)
	)
	_player.setup_with_layout(_grid, spawn_cell, ground_rows, _ops.get_ladder_rows())
	_player.bind_deck_ops(_ops)
	_player.bind_flood_system(_flood)
	_player.bind_hazard_manager(_hazards)
	_view.bind_deck_ops(_ops)
	_view.bind_player(_player)
	_view.bind_hazard_manager(_hazards)

	_controller = BuildController.new()
	_controller.name = "BuildController"
	add_child(_controller)
	_controller.setup(_grid, _view, catalog)
	_controller.setup_m2(_ops, _economy)
	_controller.set_phase(_cycle.phase)

	_hud = SandboxHud.new()
	_hud.name = "Hud"
	add_child(_hud)
	_hud.setup(catalog, _cycle)
	_hud.enable_m2(config)
	_hud.set_selected_block(_controller.get_selected_id())

	_player.repair_held.connect(_on_player_repair_held)
	_hud.repair_requested.connect(_on_repair_requested)
	_flood.dawn_damage_requested.connect(_on_flood_dawn_damage)
	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.build_mode_changed.connect(_on_build_mode_changed)
	EventBus.grid_changed.connect(_on_grid_changed)

	_refresh_highlight()
	_fit_view()
	_cycle.start()
	# 初始化完成后主动刷新一次 HUD：开局首帧就是真实的“船体 3/3 · 废料 20”，
	# 不再停在 “--” 空值占位上。
	_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap())


## m1_config 作底，m2_config 覆盖。
func _load_config() -> Dictionary:
	var config: Dictionary = ConfigLoader.load_dict(M1_CONFIG_PATH)
	var m2_config: Dictionary = ConfigLoader.load_dict(M2_CONFIG_PATH)
	config.merge(m2_config, true)
	return config


## 按当前活跃楼层包络框让视图自适应：向上加盖到 5 层也不会被裁出屏幕顶端。
## 同步对齐危机层坐标与缩放，防止破窗/破洞维修条随视口适配发生偏移或越界。
func _fit_view() -> void:
	if _view == null or not is_inside_tree():
		return
	_view.fit_to_viewport(SandboxHud.get_total_height(), get_viewport_rect().size)
	if _hazards != null:
		_hazards.position = _view.position
		_hazards.scale = _view.scale


func _on_pre_phase_changed(new_phase: int, previous_phase: int) -> void:
	if new_phase == GameCycle.Phase.SUMMARY and previous_phase == GameCycle.Phase.NIGHT and _hazards != null:
		_pre_dawn_hull = _hazards.get_hull()
		_dawn_flood_damage_amount = 0


func _on_phase_changed(new_phase: int, previous_phase: int) -> void:
	if _player == null:
		return
	_player.set_active(new_phase == GameCycle.Phase.NIGHT)
	if new_phase == GameCycle.Phase.NIGHT:
		_dawn_flood_damaged = false
		_dawn_flood_damage_amount = 0
		_pre_dawn_hull = -1
	# 结算与白昼立即清场：严禁黑夜漏水点 / 撞窗危机残留到结算与白昼甲板上。
	if _hazards != null and new_phase != GameCycle.Phase.NIGHT:
		_hazards.clear_all_hazards()
	if new_phase == GameCycle.Phase.SUMMARY:
		if previous_phase == GameCycle.Phase.NIGHT and _hazards != null and _dawn_flood_damaged and _pre_dawn_hull > 0:
			var target_hull: int = maxi(_pre_dawn_hull - _dawn_flood_damage_amount, 1)
			var excess: int = _hazards.get_hull() - target_hull
			if excess > 0:
				_hazards.apply_flood_damage(excess)
		if _hud != null and _flood != null:
			_hud.set_dawn_flood_summary(
				_dawn_flood_damaged,
				_flood.get_max_level(),
				_flood.is_power_tripped(),
				_flood.was_power_restored_at_dawn()
			)
	# 主角只在首次开局出生；日常从黑夜 / 结算切入白昼时保持原地不动，
	# 只有极端异常掉进虚空格时才兜底复位。
	if new_phase == GameCycle.Phase.DAY:
		_player.settle_for_new_day()


## 黎明泡水损伤：交给危机系统扣减船体耐久（保留最低存活钳制）。
func _on_flood_dawn_damage(amount: int) -> void:
	if amount > 0:
		_dawn_flood_damaged = true
		_dawn_flood_damage_amount += amount
	if _hazards != null:
		_hazards.apply_flood_damage(amount)


func _process(delta: float) -> void:
	if _flood != null:
		_flood.advance(delta)


func _exit_tree() -> void:
	if EventBus.phase_changed.is_connected(_on_pre_phase_changed):
		EventBus.phase_changed.disconnect(_on_pre_phase_changed)
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.build_mode_changed.is_connected(_on_build_mode_changed):
		EventBus.build_mode_changed.disconnect(_on_build_mode_changed)
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)
	if _flood != null:
		_flood.dispose()
		_flood = null


## HUD「修补船体」按钮：白昼花废料恢复 1 点船体血量。
func _on_repair_requested() -> void:
	if _hazards == null or _economy == null:
		return
	_hazards.repair_hull(_economy)


## 长按 E 的空间意图优先仲裁：距离/同格优先，等距停电优先合闸 > 修补危机 > 手动舀水。
func _on_player_repair_held(delta: float) -> void:
	if _hazards == null or _player == null:
		return
	_player.execute_prioritized_interact(delta, _hazards)


func _on_build_mode_changed(_mode: int) -> void:
	_refresh_highlight()


func _on_grid_changed() -> void:
	_refresh_highlight()
	_fit_view()
	if _hazards != null and _ops != null:
		_hazards.set_window_cells(_ops.get_window_cells())


## 按当前建造模式高亮可建位置。
func _refresh_highlight() -> void:
	if _view == null or _ops == null or _controller == null:
		return
	var cells: Array[Vector2i] = []
	match _controller.get_mode():
		BuildController.BuildMode.EXPAND_DECK:
			cells = _ops.get_expandable_cells()
		BuildController.BuildMode.BUILD_LADDER:
			cells = _ops.get_buildable_ladder_cells()
		BuildController.BuildMode.BUILD_HULL_WALL:
			cells = _ops.get_buildable_hull_wall_cells()
		BuildController.BuildMode.BUILD_UPPER:
			cells = _ops.get_buildable_upper_cells()
		BuildController.BuildMode.BUILD_PLATFORM:
			cells = _ops.get_buildable_platform_cells()
		_:
			cells = []
	_view.set_highlight_cells(cells)