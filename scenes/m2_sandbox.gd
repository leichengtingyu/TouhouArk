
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
var _camera: CameraRig = null
var _undo_stack: BuildUndoStack = null
## M2 Step 2 水电核心（纯逻辑，不进场景树）。
var _flood: FloodSystem = null
## M2 Step 3b 数据驱动船员协同核心与渲染层（CrewLayer 位于 Player 之前，重叠时自机居前）。
var _crew: CrewSystem = null
var _crew_layer: Node2D = null
var _companion_actors: Dictionary = {}
## 同伴立绘解析器（纯表现层；清单缺条目时 CompanionActor 自动回退白盒）。
var _crew_art: CrewArtLibrary = null
## M3 Step 1 夜间灾害天气卡带主板（纯逻辑，不进场景树）。
var _weather: WeatherSystem = null
## M3 Step 2a 通用声明式事件引擎主板（纯逻辑，不进场景树）。
var _event_system: EventSystem = null
var _auto_day_events_enabled: bool = false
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

	_crew_layer = Node2D.new()
	_crew_layer.name = "CrewLayer"
	add_child(_crew_layer)

	_crew_art = CrewArtLibrary.new()
	_crew_art.load_from_manifest()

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
	_view.bind_crew_layer(_crew_layer)

	_crew = CrewSystem.new()
	_crew.setup(_grid, _ops, _flood, _hazards, _player)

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
	_hud.bind_crew_system(_crew)
	_hud.bind_crew_strip_view(_view)
	_hud.bind_hazard_manager(_hazards)

	_weather = WeatherSystem.new()
	var weather_seed: int = int(config.get("weather_seed", WeatherSystem.DEFAULT_RUN_SEED))
	_weather.setup(_flood, _hazards, null, weather_seed)

	_event_system = EventSystem.new()
	var event_seed: int = int(config.get("event_seed", weather_seed))
	_event_system.setup(_economy, _flood, _hazards, _crew, _weather, _ops, null, event_seed)
	_hud.bind_event_system(_event_system)

	_camera = get_node_or_null("CameraRig") as CameraRig
	if _camera == null:
		_camera = CameraRig.new()
		_camera.name = "CameraRig"
		add_child(_camera)
	# 确保 CameraRig 在子节点末位，优先于 BuildController 处理右键拖拽与缩放阈值。
	move_child(_camera, get_child_count() - 1)
	_camera.setup(_grid, _player)

	_undo_stack = BuildUndoStack.new()
	_undo_stack.setup(_grid, _ops, _economy, _flood, _view, catalog, _controller, _camera, _cycle.phase)
	_controller.bind_undo_stack(_undo_stack)
	_hud.bind_undo_stack(_undo_stack)

	_player.repair_held.connect(_on_player_repair_held)
	_hud.repair_requested.connect(_on_repair_requested)
	_hud.undo_requested.connect(_on_undo_requested)
	_flood.dawn_damage_requested.connect(_on_flood_dawn_damage)
	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.build_mode_changed.connect(_on_build_mode_changed)
	EventBus.grid_changed.connect(_on_grid_changed)
	EventBus.companion_recruited.connect(_on_companion_recruited)
	EventBus.event_modal_opened.connect(_on_event_modal_opened)
	EventBus.event_modal_closed.connect(_on_event_modal_closed)

	_refresh_highlight()
	_fit_view()
	_camera.snap_to_target()
	_view.refresh_backdrop_fit()
	_sync_night_pressure_context()
	_cycle.start()
	# 初始化完成后主动刷新一次 HUD：开局首帧就是真实的“船体 3/3 · 废料 20 · 奉纳玉 0”，
	# 不再停在 “--” 空值占位上。
	_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap(), _economy.get_spirit_jade())


## m1_config 作底，m2_config 覆盖。
func _load_config() -> Dictionary:
	var config: Dictionary = ConfigLoader.load_dict(M1_CONFIG_PATH)
	var m2_config: Dictionary = ConfigLoader.load_dict(M2_CONFIG_PATH)
	config.merge(m2_config, true)
	return config


## 主沙盒运行态由 CameraRig 统一接管视口适配与缩放，GridView 与 HazardManager 保持 1:1 世界坐标。
func _fit_view() -> void:
	if _view == null or not is_inside_tree():
		return
	_view.position = Vector2.ZERO
	_view.scale = Vector2.ONE
	if _hazards != null:
		_hazards.position = Vector2.ZERO
		_hazards.scale = Vector2.ONE
	if _camera != null:
		_camera.on_hull_changed()


func _on_pre_phase_changed(new_phase: int, previous_phase: int) -> void:
	if new_phase == GameCycle.Phase.NIGHT:
		if _weather != null:
			_weather.activate_night(_cycle.day_index if _cycle != null else 1)
		_sync_night_pressure_context()
	elif _weather != null and _weather.is_active():
		_weather.deactivate_night()
	if new_phase == GameCycle.Phase.SUMMARY and previous_phase == GameCycle.Phase.NIGHT and _hazards != null:
		_pre_dawn_hull = _hazards.get_hull()
		_dawn_flood_damage_amount = 0


func _get_deck_cell_count() -> int:
	if _ops == null:
		return 0
	return _ops.get_total_deck_columns() * 2


func _sync_night_pressure_context() -> void:
	if _hazards == null:
		return
	var day: int = _cycle.day_index if _cycle != null else 1
	var deck_cells: int = _get_deck_cell_count()
	var companion_count: int = _crew.get_companion_count() if _crew != null else 0
	_hazards.configure_night_context(day, deck_cells, companion_count)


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
			var crew_report: String = _crew.build_dawn_contribution_summary() if _crew != null else ""
			_hud.set_dawn_flood_summary(
				_dawn_flood_damaged,
				_flood.get_max_level(),
				_flood.is_power_tripped(),
				_flood.was_power_restored_at_dawn(),
				crew_report
			)
	# 主角只在首次开局出生；日常从黑夜 / 结算切入白昼时保持原地不动，
	# 只有极端异常掉进虚空格时才兜底复位。
	if new_phase == GameCycle.Phase.DAY:
		_player.settle_for_new_day()
		var cur_day: int = _cycle.day_index if _cycle != null else 1
		if _weather != null:
			_weather.draw_forecast(cur_day)
		if _event_system != null:
			_event_system.on_day_started(cur_day)
			if _auto_day_events_enabled and previous_phase == GameCycle.Phase.SUMMARY:
				_event_system.try_trigger_day_start({"day": cur_day})


## 黎明泡水损伤：交给危机系统扣减船体耐久（保留最低存活钳制）。
func _on_flood_dawn_damage(amount: int) -> void:
	if amount > 0:
		_dawn_flood_damaged = true
		_dawn_flood_damage_amount += amount
	if _hazards != null:
		_hazards.apply_flood_damage(amount)


func is_event_modal_open() -> bool:
	return _event_system != null and _event_system.is_modal_open()


func get_effective_sim_dt(delta: float) -> float:
	if is_event_modal_open():
		return 0.0
	return maxf(delta, 0.0)


func _on_event_modal_opened(_event_id: StringName, _card_data: Dictionary) -> void:
	_sync_modal_pause_state()


func _on_event_modal_closed(_event_id: StringName, _option_id: StringName) -> void:
	_sync_modal_pause_state()


func _sync_modal_pause_state() -> void:
	var modal_open: bool = is_event_modal_open()
	if _cycle != null:
		_cycle.set_process(not modal_open and _cycle.is_running)
	if _hazards != null:
		_hazards.set_process(not modal_open)
	if _player != null:
		_player.set_process(not modal_open)
		_player.set_process_unhandled_input(not modal_open)
	if _controller != null:
		_controller.set_process_unhandled_input(not modal_open)
	if _camera != null:
		_camera.set_process(not modal_open)
		_camera.set_process_unhandled_input(not modal_open)


func _process(delta: float) -> void:
	var sim_dt: float = get_effective_sim_dt(delta)
	if sim_dt <= 0.0:
		_sync_modal_pause_state()
		return
	if _crew != null:
		_crew.advance(sim_dt)
	if _flood != null:
		_flood.advance(sim_dt)
	if _weather != null and _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT:
		_weather.tick(sim_dt)
	if _crew != null:
		_sync_companion_actors()


func _unhandled_input(event: InputEvent) -> void:
	if is_event_modal_open():
		if is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	if _crew == null or not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.ctrl_pressed or key_event.meta_pressed or key_event.alt_pressed:
		return
	if key_event.keycode == CrewSystem.STANCE_CYCLE_KEY:
		_crew.cycle_stance()
		if is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()


func _on_companion_recruited(card_id: StringName, _display_name: String) -> void:
	if _crew == null or _crew_layer == null or _grid == null:
		return
	if _companion_actors.has(card_id):
		return
	var state: CrewSystem.CompanionState = _crew.get_companion(card_id)
	if state == null:
		return
	var actor: CompanionActor = CompanionActor.new()
	actor.name = "Companion_%s" % str(card_id)
	_crew_layer.add_child(actor)
	actor.setup(state, _grid.cell_size)
	if _crew_art != null:
		actor.bind_art_library(_crew_art)
	if _view != null:
		actor.set_whitebox_mode(_view.is_art_whitebox_mode())
	_companion_actors[card_id] = actor
	_sync_companion_actors()


func _sync_companion_actors() -> void:
	if _crew != null:
		_crew.refresh_same_cell_slots()
	for card_id: Variant in _companion_actors.keys():
		var actor: CompanionActor = _companion_actors[card_id] as CompanionActor
		if actor != null and is_instance_valid(actor):
			var state: CrewSystem.CompanionState = _crew.get_companion(card_id as StringName) if _crew != null else null
			if state != null:
				actor.set_same_cell_slot(state.same_cell_slot_index, state.same_cell_slot_count)
			actor.set_panic(_flood != null and _flood.is_power_tripped())
			actor.sync_from_state()
	if _hud != null:
		_hud.refresh_crew_strip()


func get_companion_actor(card_id: StringName) -> CompanionActor:
	return _companion_actors.get(card_id, null) as CompanionActor


func get_weather_system() -> WeatherSystem:
	return _weather


func get_event_system() -> EventSystem:
	return _event_system


func set_auto_day_events_enabled(enabled: bool) -> void:
	_auto_day_events_enabled = enabled


func trigger_day_start_event() -> Dictionary:
	if _event_system == null:
		return {}
	var cur_day: int = _cycle.day_index if _cycle != null else 1
	return _event_system.try_trigger_day_start({"day": cur_day})


func trigger_salvage_event() -> Dictionary:
	if _event_system == null:
		return {}
	var cur_day: int = _cycle.day_index if _cycle != null else 1
	return _event_system.trigger_pool(EventCardRegistry.POOL_SALVAGE, {"day": cur_day})


func _exit_tree() -> void:
	if EventBus.event_modal_opened.is_connected(_on_event_modal_opened):
		EventBus.event_modal_opened.disconnect(_on_event_modal_opened)
	if EventBus.event_modal_closed.is_connected(_on_event_modal_closed):
		EventBus.event_modal_closed.disconnect(_on_event_modal_closed)
	if _event_system != null:
		_event_system.dispose()
		_event_system = null
	if EventBus.phase_changed.is_connected(_on_pre_phase_changed):
		EventBus.phase_changed.disconnect(_on_pre_phase_changed)
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.build_mode_changed.is_connected(_on_build_mode_changed):
		EventBus.build_mode_changed.disconnect(_on_build_mode_changed)
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)
	if EventBus.companion_recruited.is_connected(_on_companion_recruited):
		EventBus.companion_recruited.disconnect(_on_companion_recruited)
	if _hud != null and _hud.undo_requested.is_connected(_on_undo_requested):
		_hud.undo_requested.disconnect(_on_undo_requested)
	if _undo_stack != null:
		_undo_stack.dispose()
		_undo_stack = null
	if _weather != null:
		_weather.dispose()
		_weather = null
	if _crew != null:
		_crew.dispose()
		_crew = null
	if _flood != null:
		_flood.dispose()
		_flood = null


## HUD「修补船体」按钮：白昼花废料恢复 1 点船体血量。
func _on_repair_requested() -> void:
	if _hazards == null or _economy == null:
		return
	_hazards.repair_hull(_economy)


## HUD「撤销」按钮：与 Ctrl+Z 调用完全相同的撤销执行函数。
func _on_undo_requested() -> void:
	if _controller != null:
		_controller.request_undo()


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
		BuildController.BuildMode.BUILD_PARTITION:
			cells = _ops.get_buildable_partition_cells()
		_:
			cells = []
	_view.set_highlight_cells(cells)