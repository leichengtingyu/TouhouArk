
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
var _portals := PortalNetwork.new()
var _portal_overlay := preload("res://scenes/portal_overlay.gd").new()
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
## 实机默认开启「结算 -> 白昼」自动事件弹窗（2a-hotfix：此前默认 false 导致实机 Day 2/3 弹窗完全不触发）。
## 作为主场景挂在 SceneTree 根部时默认启用；被旧版自检脚本作为子节点挂载时默认关闭，避免阻塞未适配弹窗的旧测试。
var _auto_day_events_enabled: bool = true
var _auto_day_events_override_set: bool = false
var _dawn_flood_damaged: bool = false
var _dawn_flood_damage_amount: int = 0
var _pre_dawn_hull: int = -1
## M3 Step 2b 白昼硬封顶行动点（AP）、零弹窗祈愿与高危夜奉纳玉保底。
var _day_action_base_ap: int = 1
var _day_action_bonus_threshold: int = 24
var _day_action_max_cap: int = 2
var _prayer_buffs: Array = []
var _prayer_spirit_jade: int = 0
var _hazard_jade_reward_cfg: Dictionary = {}
var _day_ap_remaining: int = 1
var _day_ap_max: int = 1
var _prayed_today: bool = false
var _prayer_modifier_sources: Array[StringName] = []
var _night_start_hull: int = -1


var debug_panel: PanelContainer
var night_paused := false
var night_speed_mult := 1.0
var feedback := preload("res://scenes/night_feedback.gd").new()
var hull := preload("res://scenes/ship_hull_ornament.gd").new()
var sea := preload("res://scenes/ukiyoe_sea_backdrop.gd").new()
var next_weather: StringName = &""


var voyage := preload("res://core/voyage.gd").new()
var voyage_ui := preload("res://scenes/voyage_overlay.gd").new()
var restoring := false
var run_seed: int
## Before entering the tree, a caller can provide a seed, path and starting mode.
var launch_seed: Variant = null
var launch_captain_id: StringName = &""
var crew_registry_override: CrewCardRegistry
var formal_save_path := ""
var show_navigation := false
var blueprints := BlueprintUnlockModal.new()
var session := preload("res://scenes/voyage_session.gd").new()
var _navigation_blocked := false


func _ready() -> void:
	var interactive := DisplayServer.get_name() != "headless" and get_parent() == get_tree().root
	if not _auto_day_events_override_set and is_inside_tree():
		_auto_day_events_enabled = (get_parent() == get_tree().root)
	var config: Dictionary = _load_config()
	var block_overrides: Dictionary = config.get("blocks", {}) as Dictionary
	var block_extras: Array = (config.get("blocks_extra", []) as Array).duplicate(true)
	var raw_blocks_data: Dictionary = BlockCatalog.furniture_data()
	var milestone_blocks: Variant = raw_blocks_data.get("milestone_blocks", [])
	if milestone_blocks is Array:
		for entry_var: Variant in milestone_blocks as Array:
			if entry_var is Dictionary:
				block_extras.append(entry_var)
	var catalog: Dictionary = BlockCatalog.load_all(
		ConfigLoader.BLOCKS_DATA_PATH, block_overrides, block_extras
	)

	_grid = GridModel.from_config(config)
	# M2 的舷窗开在画布内部（甲板外缘），不是 M1 那种最外圈边界。
	_grid.allow_interior_windows = true

	_ops = M2DeckOps.new()
	_ops.setup(_grid, config)
	_ops.build_initial_world(config)
	_portals.setup(_grid, _ops, catalog)

	_view = GridView.new()
	_view.name = "GridView"
	add_child(_view)
	_view.setup(_grid)

	# 基础配电箱：可拆迁家具，落在初始 Deck 0 平台上。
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
	_economy.setup(config, true, _cycle)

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
	_player.portals = _portals
	_view.bind_deck_ops(_ops)
	_view.bind_player(_player)
	_view.bind_hazard_manager(_hazards)
	_view.bind_crew_layer(_crew_layer)

	_crew = CrewSystem.new()
	_crew.portals = _portals
	_crew.setup(_grid, _ops, _flood, _hazards, _player, crew_registry_override,
		launch_captain_id, voyage.config.get("default_captain_id", ""), voyage.config.get("crew_slots", {}))
	var bonus: Dictionary = _crew.get_captain_card().get("captain_start_bonus", {})
	_economy.add_scrap(bonus.get("scrap", 0), &"captain_start")
	_economy.add_spirit_jade(bonus.get("spirit_jade", 0), &"captain_start")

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
	_flood.capsize_crisis = is_capsize_crisis
	_hud.bind_crew_system(_crew)
	_hud.bind_crew_strip_view(_view)
	_hud.bind_hazard_manager(_hazards)
	_hud.bind_grid(_grid)
	_hud.add_child(ShipReadout.new(_ops.physics, _controller))

	_weather = WeatherSystem.new()
	run_seed = int(config.get("weather_seed", WeatherSystem.DEFAULT_RUN_SEED)) if launch_seed == null else int(launch_seed)
	_weather.setup(_flood, _hazards, null, run_seed)

	_event_system = EventSystem.new()
	_event_system.block_catalog = catalog
	_event_system.setup(_economy, _flood, _hazards, _crew, _weather, _ops, null, run_seed)
	_controller.crew = _crew
	_crew.forms.events = _event_system
	var form_view := preload("res://scenes/captain_form_view.gd").new()
	form_view.setup(_view, _crew, _crew_art, _player)
	add_child(form_view)
	_crew.refresh_forms()
	_controller.bind_flood_system(_flood)
	var overlay := preload("res://scenes/power_overlay_view.gd").new()
	_view.add_child(overlay)
	overlay.setup(_grid, _ops, _flood, _controller, _view)
	overlay.add_child(_portal_overlay)
	_portal_overlay.setup(_grid, _view, _controller, _portals)
	_controller.bind_event_system(_event_system)
	_hud.bind_event_system(_event_system)
	_load_day_actions_config(config)
	add_child(voyage_ui)
	voyage_ui.setup(self)
	EventBus.hull_changed.connect(_track_hull)
	_sync_voyage()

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
	EventBus.block_placed.connect(_on_block_placed)
	EventBus.companion_recruited.connect(_on_companion_recruited)
	EventBus.event_modal_opened.connect(_on_event_modal_opened)
	EventBus.event_modal_closed.connect(_on_event_modal_closed)
	EventBus.compartment_topology_changed.connect(_on_compartment_topology_changed)
	if _hud.get_day_actions() != null:
		_hud.get_day_actions().salvage_requested.connect(perform_day_salvage)
		_hud.get_day_actions().prayer_requested.connect(perform_day_prayer)

	_refresh_highlight()
	_fit_view()
	_camera.snap_to_target()
	_view.refresh_backdrop_fit()
	_sync_night_pressure_context()
	if OS.has_feature("editor") or OS.is_debug_build():
		debug_panel = preload("res://scenes/debug_panel.gd").new()
		_hud.add_child(debug_panel)
		_hud.move_child(debug_panel, _hud.get_event_modal().get_index())
		debug_panel.picking_changed.connect(_player.set_interaction_blocked)
		debug_panel.setup(self, _cycle, _economy, _crew, _weather, _event_system, _flood, _hazards, _view, _grid)
	for participant in [_cycle, _hazards, _player]:
		participant.simulation_clock = get_effective_sim_dt
	add_child(feedback)
	feedback.setup(self)
	_cycle.start()
	_view.add_child(hull)
	add_child(sea)
	sea.setup(self)
	_reset_day_actions_for_new_day()
	# 初始化完成后主动刷新一次 HUD：开局首帧就是真实的“船体 3/3 · 废料 20 · 奉纳玉 0”，
	# 不再停在 “--” 空值占位上。
	_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap(), _economy.get_spirit_jade())
	blueprints.setup(_hud, interactive)
	blueprints.changed.connect(_sync_modal_pause_state)
	add_child(session)
	session.setup(self, interactive)


## m1_config 作底，m2_config 覆盖。
func _load_config() -> Dictionary:
	var config: Dictionary = ConfigLoader.load_dict(M1_CONFIG_PATH)
	var m2_config: Dictionary = ConfigLoader.load_dict(M2_CONFIG_PATH)
	config.merge(m2_config, true)
	ShipPhysics.configure(config)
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
		_sync_voyage()
		voyage.night_damaged = false
		voyage.last_hull = _hazards.get_hull()
		_night_start_hull = _hazards.get_hull() if _hazards != null else -1
		if _weather != null:
			_weather.activate_night(_cycle.day_index if _cycle != null else 1)
		_sync_night_pressure_context()
	else:
		_sync_voyage()
		if _weather != null and _weather.is_active():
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
	if _player == null or voyage.run_state != "running":
		return
	if new_phase != GameCycle.Phase.NIGHT:
		night_speed_mult = 1.0
		set_night_paused(false)
		_portal_overlay.clear_flashes()
	if new_phase == GameCycle.Phase.NIGHT:
		next_weather = &""
	_player.set_active(new_phase == GameCycle.Phase.NIGHT)
	if new_phase == GameCycle.Phase.NIGHT:
		_controller.warn_if_no_power()
		# 白天点选生成的破口在 FloodSystem 入夜清表后重新登记。
		for hazard: Interactable in _hazards.get_active_hazards():
			if hazard.get_kind() == FloodSystem.LEAK_KIND:
				_flood.add_leak(hazard.get_cell())
		_dawn_flood_damaged = false
		_dawn_flood_damage_amount = 0
		_pre_dawn_hull = -1
	# 结算与白昼立即清场：严禁黑夜漏水点 / 撞窗危机残留到结算与白昼甲板上。
	if _hazards != null and new_phase != GameCycle.Phase.NIGHT:
		_hazards.clear_all_hazards()
	if new_phase == GameCycle.Phase.SUMMARY:
		if previous_phase == GameCycle.Phase.NIGHT and _hazards != null and _dawn_flood_damaged and _pre_dawn_hull > 0:
			var target_hull: int = maxi(_pre_dawn_hull - _dawn_flood_damage_amount, 0)
			var excess: int = _hazards.get_hull() - target_hull
			if excess > 0:
				_hazards.apply_flood_damage(excess)
				if voyage.run_state != "running":
					return
		if _hud != null and _flood != null:
			var crew_report: String = _crew.build_dawn_contribution_summary() if _crew != null else ""
			_hud.set_dawn_flood_summary(
				_dawn_flood_damaged,
				_flood.get_max_level(),
				_flood.is_power_tripped(),
				_flood.was_power_restored_at_dawn(),
				crew_report,
				_economy.get_night_repair_scrap(),
				_economy.get_night_repair_cap(),
				_flood.dawn_drain_ratio()
			)
		if previous_phase == GameCycle.Phase.NIGHT:
			_evaluate_hazard_night_jade_reward()
			feedback.report()
		_refresh_day_actions_ui()
	else:
		_refresh_day_actions_ui()
	# 主角只在首次开局出生；日常从黑夜 / 结算切入白昼时保持原地不动，
	# 只有极端异常掉进虚空格时才兜底复位。
	if new_phase == GameCycle.Phase.DAY:
		_player.settle_for_new_day()
		var cur_day: int = _cycle.day_index if _cycle != null else 1
		if _weather != null:
			_hud.peak_night = voyage.climax(cur_day)
			_weather.draw_forecast(cur_day)
			if next_weather != &"":
				_weather.override_forecast(next_weather)
		if _event_system != null:
			_event_system.on_day_started(cur_day)
			if _auto_day_events_enabled and previous_phase == GameCycle.Phase.SUMMARY:
				_event_system.try_trigger_day_start(build_event_context())
				_sync_modal_pause_state()
		_reset_day_actions_for_new_day()
	_refresh_highlight()


## 黎明泡水损伤：交给危机系统扣减船体耐久。
func _on_flood_dawn_damage(amount: int) -> void:
	if amount > 0:
		voyage.night_damaged = true
		_dawn_flood_damaged = true
		_dawn_flood_damage_amount += amount
	if _hazards != null:
		_hazards.apply_flood_damage(amount)


func is_event_modal_open() -> bool:
	return blueprints.visible or (_event_system != null and _event_system.is_modal_open())


func get_effective_sim_dt(delta: float) -> float:
	if voyage.run_state != "running" or is_event_modal_open() or night_paused or _navigation_blocked:
		return 0.0
	return maxf(delta, 0.0) * (night_speed_mult if _cycle.phase == GameCycle.Phase.NIGHT else 1.0)


func _on_event_modal_opened(_event_id: StringName, _card_data: Dictionary) -> void:
	_sync_modal_pause_state()


func _on_event_modal_closed(_event_id: StringName, _option_id: StringName) -> void:
	if voyage.run_state != "running":
		return
	_crew.refresh_forms()
	blueprints.flush()
	_sync_modal_pause_state()


func _sync_modal_pause_state() -> void:
	var modal_open: bool = is_event_modal_open()
	if modal_open or _navigation_blocked or voyage.run_state != "running":
		night_paused = false
		night_speed_mult = 1.0
		_controller.stroke.clear()
	feedback.refresh_controls()
	if _cycle != null:
		_cycle.set_process(not modal_open and not night_paused and _cycle.is_running)
	if _hazards != null:
		_hazards.set_process(not modal_open and not night_paused)
	if _player != null:
		_player.set_process(not modal_open and not night_paused)
		_player.set_process_unhandled_input(not modal_open and not night_paused)
	if _controller != null:
		_controller.set_process_unhandled_input(not modal_open)
	if _camera != null:
		_camera.set_process(not modal_open)
		_camera.set_process_unhandled_input(not modal_open)
	_refresh_day_actions_ui()


func _process(delta: float) -> void:
	if voyage.run_state != "running":
		return
	var sim_dt: float = get_effective_sim_dt(delta)
	if sim_dt <= 0.0:
		_sync_modal_pause_state()
		return
	if _cycle.phase == GameCycle.Phase.NIGHT:
		_portal_overlay.advance(sim_dt)
	if _crew != null:
		_crew.advance(sim_dt)
	if _flood != null:
		_flood.advance(sim_dt)
		if _cycle.phase != GameCycle.Phase.SUMMARY and voyage.tick(water_ratio(), sim_dt):
			_finish("game_over", "capsized")
			return
		_update_warning()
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
	if _cycle.phase == GameCycle.Phase.NIGHT and key_event.keycode in [KEY_SPACE, KEY_F]:
		feedback.toggle(key_event.keycode)
		get_viewport().set_input_as_handled()
		return
	if key_event.keycode == CrewSystem.STANCE_CYCLE_KEY:
		_crew.cycle_stance()
		if is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()


func _on_companion_recruited(card_id: StringName, _display_name: String) -> void:
	_hud.refresh_special_furniture_buttons()
	if _crew == null or _crew_layer == null or _grid == null:
		return
	if _companion_actors.has(card_id):
		return
	var state: CrewSystem.CompanionState = _crew.get_companion(card_id)
	if state == null:
		return
	blueprints.recruited(card_id, _event_system.is_modal_open())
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
	_auto_day_events_override_set = true
	_auto_day_events_enabled = enabled


func is_auto_day_events_enabled() -> bool:
	return _auto_day_events_enabled


## 事件求值上下文：始终携带最新 day / deck_cells / 天气卡带主板 / 船员系统。
func build_event_context() -> Dictionary:
	return {
		"day": _cycle.day_index if _cycle != null else 1,
		"deck_cells": _get_deck_cell_count(),
		"weather": _weather,
		"crew": _crew,
	}


func trigger_day_start_event() -> Dictionary:
	if voyage.run_state != "running" or _event_system == null:
		return {}
	var card: Dictionary = _event_system.try_trigger_day_start(build_event_context())
	_sync_modal_pause_state()
	return card


func trigger_salvage_event() -> Dictionary:
	if voyage.run_state != "running" or _event_system == null:
		return {}
	var card: Dictionary = _event_system.trigger_pool(EventCardRegistry.POOL_SALVAGE, build_event_context())
	_sync_modal_pause_state()
	return card


# —— M3 Step 2b 白昼硬封顶 AP / 零弹窗祈愿 / 灾害夜奉纳玉保底 / 快照 ——

func _load_day_actions_config(config: Dictionary) -> void:
	var da: Dictionary = ConfigLoader.get_dict(config, "day_actions")
	_day_action_base_ap = maxi(int(da.get("base_ap", 1)), 1)
	_day_action_bonus_threshold = maxi(int(da.get("bonus_ap_deck_threshold", 24)), 1)
	_day_action_max_cap = maxi(int(da.get("max_ap_cap", 2)), 1)
	_prayer_spirit_jade = maxi(int(da.get("prayer_spirit_jade", 0)), 0)
	_hud.get_day_actions().prayer_spirit_jade = _prayer_spirit_jade
	var raw_buffs: Variant = da.get("prayer_buffs", [])
	_prayer_buffs = (raw_buffs as Array).duplicate(true) if (raw_buffs is Array) else []
	_hazard_jade_reward_cfg = (da.get("hazard_night_jade_reward", {}) as Dictionary).duplicate(true)


func _compute_day_ap_max() -> int:
	var ap: int = _day_action_base_ap
	if _get_deck_cell_count() >= _day_action_bonus_threshold:
		ap += 1
	return mini(ap, _day_action_max_cap)


func _reset_day_actions_for_new_day() -> void:
	_clear_prayer_buffs()
	_day_ap_max = _compute_day_ap_max()
	_day_ap_remaining = _day_ap_max
	_prayed_today = false
	_refresh_day_actions_ui()


func _refresh_day_actions_ui() -> void:
	if _hud != null:
		_hud.refresh_day_actions(_day_ap_remaining, _day_ap_max, _prayed_today, is_event_modal_open())


func get_day_ap_remaining() -> int:
	return _day_ap_remaining


func get_day_ap_max() -> int:
	return _day_ap_max


func is_prayed_today() -> bool:
	return _prayed_today


## 行动 1：海上打捞（仅当弹窗成功开启时扣除 1 AP；无可用打捞卡时不扣 AP 并提示）。
func perform_day_salvage() -> bool:
	if voyage.run_state != "running":
		return false
	if _cycle == null or _cycle.phase != GameCycle.Phase.DAY or is_event_modal_open() or _day_ap_remaining <= 0:
		return false
	var card: Dictionary = trigger_salvage_event()
	if card.is_empty():
		if _hud != null:
			_hud.show_day_action_feedback("今日海面暂无漂流物可打捞", false)
		_refresh_day_actions_ui()
		return false
	_day_ap_remaining = maxi(_day_ap_remaining - 1, 0)
	_refresh_day_actions_ui()
	return true


## 行动 2：神社祈愿（零弹窗即时生效，每日限 1 次，次日黎明自动清除）。
func perform_day_prayer() -> bool:
	if voyage.run_state != "running":
		return false
	if _cycle == null or _cycle.phase != GameCycle.Phase.DAY or is_event_modal_open() or _day_ap_remaining <= 0 or _prayed_today:
		return false
	_day_ap_remaining = maxi(_day_ap_remaining - 1, 0)
	_prayed_today = true
	_apply_prayer_buffs()
	_economy.add_spirit_jade(_prayer_spirit_jade, &"prayer")
	if _hud != null:
		_hud.show_day_action_feedback("神社祈愿完成 · 消耗 1 AP · +%d 奉纳玉 · 当夜防洪祈福" % _prayer_spirit_jade, true)
	_refresh_day_actions_ui()
	return true


func _clear_prayer_buffs() -> void:
	for src_id: StringName in _prayer_modifier_sources:
		if _flood != null:
			_flood.remove_stat_modifiers_by_source(src_id)
			_flood.remove_pump_modifiers_by_source(src_id)
		if _hazards != null:
			_hazards.remove_stat_modifiers_by_source(src_id)
	_prayer_modifier_sources.clear()


func _apply_prayer_buffs() -> void:
	_clear_prayer_buffs()
	if not _prayed_today:
		return
	var cur_day: int = _cycle.day_index if _cycle != null else 1
	for idx: int in range(_prayer_buffs.size()):
		var buff_var: Variant = _prayer_buffs[idx]
		if not (buff_var is Dictionary):
			continue
		var buff: Dictionary = buff_var as Dictionary
		var target: String = str(buff.get("target", "flood")).to_lower()
		var stat_key_str: String = str(buff.get("stat_key", "")).strip_edges()
		if stat_key_str == "":
			continue
		var op_str: String = str(buff.get("op", "ADD")).to_upper()
		var value: float = float(buff.get("value", 0.0))
		var src_id: StringName = StringName("prayer:%d:%s:%d" % [cur_day, stat_key_str, idx])
		if not _prayer_modifier_sources.has(src_id):
			_prayer_modifier_sources.append(src_id)
		if target == "flood" and _flood != null:
			if stat_key_str == "pump_efficiency":
				for comp: FloodSystem.Compartment in _flood.get_compartments():
					_flood.set_compartment_pump_modifier(comp.id, src_id, value, -1.0)
			else:
				var op: int = ModifierStack.Op.MULT if op_str == "MULT" else (ModifierStack.Op.OVERRIDE if op_str == "OVERRIDE" else ModifierStack.Op.ADD)
				_flood.set_stat_modifier(src_id, StringName(stat_key_str), op, value, -1.0)
		elif target == "hazard" and _hazards != null:
			var h_op: int = ModifierStack.Op.MULT if op_str == "MULT" else (ModifierStack.Op.OVERRIDE if op_str == "OVERRIDE" else ModifierStack.Op.ADD)
			_hazards.set_stat_modifier(src_id, StringName(stat_key_str), h_op, value, -1.0)


func _on_compartment_topology_changed(_compartment_count: int) -> void:
	if _prayed_today:
		_apply_prayer_buffs()


func _evaluate_hazard_night_jade_reward() -> void:
	if _cycle.was_night_skipped or voyage.run_state != "running":
		return
	voyage.survived_days += 1
	if not voyage.climax(_cycle.day_index):
		return
	var rewards: Dictionary = voyage.config.climax_rewards
	var base := int(rewards.survive_spirit_jade)
	var bonus := 0 if voyage.night_damaged else int(rewards.no_damage_bonus_spirit_jade)
	_economy.add_spirit_jade(base + bonus, &"hazard_night_reward")
	voyage.jade_earned += base + bonus
	feedback.bonus = bonus
	_hud.set_dawn_jade_reward(base, bonus)
	if voyage.finale(_cycle.day_index):
		_finish("victory", "standard_completed")


## 导出沙盒级白昼行动点与祈愿状态快照（兼容旧存档）。
func export_day_actions_state() -> Dictionary:
	return {
		"version": 1,
		"day_ap_remaining": _day_ap_remaining,
		"day_ap_max": _day_ap_max,
		"prayed_today": _prayed_today,
	}


func import_day_actions_state(data: Dictionary) -> void:
	_clear_prayer_buffs()
	if data.is_empty():
		_day_ap_max = _compute_day_ap_max()
		_day_ap_remaining = _day_ap_max
		_prayed_today = false
		_refresh_day_actions_ui()
		return
	_day_ap_max = clampi(int(data.get("day_ap_max", _compute_day_ap_max())), 1, _day_action_max_cap)
	_day_ap_remaining = clampi(int(data.get("day_ap_remaining", _day_ap_max)), 0, _day_ap_max)
	_prayed_today = bool(data.get("prayed_today", false))
	if _prayed_today:
		_apply_prayer_buffs()
	_refresh_day_actions_ui()


func _exit_tree() -> void:
	_clear_prayer_buffs()
	if EventBus.compartment_topology_changed.is_connected(_on_compartment_topology_changed):
		EventBus.compartment_topology_changed.disconnect(_on_compartment_topology_changed)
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
	if EventBus.block_placed.is_connected(_on_block_placed):
		EventBus.block_placed.disconnect(_on_block_placed)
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
	var before := _hazards.get_repairs()
	_player.execute_prioritized_interact(delta, _hazards)
	if _hazards.get_repairs() > before:
		feedback.barks.say(_crew.get_captain_id(), "repair", _player)


func _on_build_mode_changed(_mode: int) -> void:
	_refresh_highlight()


func _on_grid_changed() -> void:
	_refresh_highlight()
	_fit_view()
	if _hazards != null and _ops != null:
		_hazards.set_window_cells(_ops.get_window_cells())
	if _hud != null:
		_hud.refresh_special_furniture_buttons()


func _on_block_placed(_block_id: StringName, _cell: Vector2i, _occupant_id: int) -> void:
	if _hud != null:
		_hud.refresh_special_furniture_buttons()


## 按当前建造模式高亮可建位置（仅白昼有效；夜间与结算强制清零预览与高亮槽）。
func _refresh_highlight() -> void:
	if _view == null or _ops == null or _controller == null:
		return
	if _cycle != null and _cycle.phase != GameCycle.Phase.DAY:
		_view.set_highlight_cells([])
		_view.hide_preview()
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
			for cell in _ops.get_buildable_upper_cells():
				# 窗下空气仍可悬停试建，不常驻黄色高亮。
				if _ops.has_floor_below(cell) and _grid.get_cell_type(cell + Vector2i.UP) != GridModel.CellType.WINDOW:
					cells.append(cell)
		BuildController.BuildMode.BUILD_PLATFORM:
			cells = _ops.get_buildable_platform_cells()
		BuildController.BuildMode.BUILD_PARTITION:
			cells = _ops.get_buildable_partition_cells()
		_:
			cells = []
	_view.set_highlight_cells(cells)


func refill_ap() -> void:
	_day_ap_remaining = _day_ap_max
	_refresh_day_actions_ui()


func set_night_paused(value: bool) -> void:
	night_paused = value and _cycle.phase == GameCycle.Phase.NIGHT
	_sync_modal_pause_state()


func select_next_weather(id: StringName) -> void:
	next_weather = id
	if _cycle.phase == GameCycle.Phase.DAY:
		_weather.override_forecast(id)


func refresh_roster() -> void:
	_hud.refresh_special_furniture_buttons()
	for id: StringName in _companion_actors.keys():
		if _crew.get_companion(id) == null:
			_companion_actors[id].queue_free()
			_companion_actors.erase(id)
	_sync_companion_actors()
	_sync_night_pressure_context()


func export_state() -> Dictionary:
	var weather := _weather.export_state()
	var events := _event_system.export_state()
	weather.run_seed = str(weather.run_seed)
	events.run_seed = str(events.run_seed)
	weather.rng_state = str(weather.rng_state)
	return {"version": 1, "run_seed": str(run_seed), "voyage": voyage.export_state(), "ship": _undo_stack.capture_snapshot("debug"), "cycle": _cycle.serialize(),
		"report": _hud.export_report(), "crew": _crew.export_state(), "weather": weather, "events": events,
		"actions": export_day_actions_state(), "hazards": _hazards.export_state(), "player": _player.export_state(),
		"start_hull": _night_start_hull, "surged": _flood.export_surged_windows(),
		"night_stats": feedback.export_stats(), "night_speed": night_speed_mult,
		"paused": night_paused, "next_weather": String(next_weather)}


func import_state(data: Dictionary) -> bool:
	if is_event_modal_open() or data.get("version") != 1:
		return false
	for key: String in ["ship", "cycle", "crew", "weather", "events", "actions", "hazards", "player"]:
		if not data.get(key) is Dictionary or data[key].is_empty():
			return false
	if not data.has_all(["report", "surged", "start_hull", "next_weather", "paused"]):
		return false
	if not data.ship.has_all(["grid", "deck_ops", "economy", "flood"]) or not data.cycle.has_all(["phase", "day_index"]):
		return false
	# 直接还原各子系统，避免广播阶段切换导致重抽、黎明扣血或重复发奖。
	_hazards.clear_all_hazards()
	_player.set_active(false)
	restoring = true
	if not _undo_stack.restore_snapshot(data.ship) or not _cycle.deserialize(data.cycle):
		restoring = false
		return false
	_portal_overlay.clear_flashes()
	voyage.import_state(data.get("voyage", {}))
	run_seed = int(data.get("run_seed", data.events.get("run_seed", run_seed)))
	if not data.has("voyage"):
		voyage.survived_days = _cycle.day_index - 1 + int(_cycle.phase == GameCycle.Phase.SUMMARY)
		voyage.night_damaged = int(data.start_hull) > int(data.hazards.hull)
	_set_frozen(false)
	_undo_stack.clear()
	_controller.set_phase(_cycle.phase)
	_view.set_phase(_cycle.phase)
	_flood.restore_phase(_cycle.phase, data.surged)
	for actor: CompanionActor in _companion_actors.values():
		actor.queue_free()
	_companion_actors.clear()
	_hazards.import_state(data.hazards)
	_crew.set_phase(_cycle.phase)
	_event_system.import_state(data.events)
	_crew.import_state(data.crew)
	_player.set_active(_cycle.phase == GameCycle.Phase.NIGHT)
	_player.import_state(data.player)
	_hud.refresh_crew_strip()
	refresh_roster()
	_sync_night_pressure_context()
	_sync_voyage()
	_hud.refresh_loaded_phase(data.report)
	_weather.import_state(data.weather)
	_night_start_hull = int(data.start_hull)
	next_weather = StringName(data.next_weather)
	import_day_actions_state(data.actions)
	feedback.restore_stats(data.get("night_stats", {}))
	night_speed_mult = 2.0 if _cycle.phase == GameCycle.Phase.NIGHT and data.get("night_speed") == 2.0 else 1.0
	set_night_paused(data.paused)
	_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap(), _economy.get_spirit_jade())
	_camera.snap_to_target()
	sea.sync_state()
	_refresh_highlight()
	restoring = false
	voyage.last_hull = _hazards.get_hull()
	if voyage.run_state != "running":
		_set_frozen(true)
	else:
		_track_hull(voyage.last_hull, _hazards.get_hull_max())
		_update_warning()
	return true


func is_capsize_crisis(ratio := -1.0) -> bool:
	if ratio < 0:
		ratio = water_ratio()
	return voyage.run_state == "running" and _cycle.phase != GameCycle.Phase.SUMMARY and ratio >= voyage.config.sinking.flood_capsize_threshold


func water_ratio() -> float:
	return voyage.weighted(_flood.get_compartments())


func _update_warning() -> void:
	var ratio := water_ratio()
	voyage_ui.warning.visible = is_capsize_crisis(ratio)
	feedback.warning(voyage_ui.warning.visible)
	if voyage_ui.warning.visible:
		voyage_ui.warning.text = "倾覆危机   水位 %.1f%%   剩余 %.1f 秒" % [ratio * 100.0, voyage.remaining()]


func _track_hull(hp: int, _maximum: int) -> void:
	if restoring or voyage.run_state != "running":
		return
	if _cycle.phase == GameCycle.Phase.NIGHT and hp < voyage.last_hull:
		voyage.night_damaged = true
	voyage.last_hull = hp
	if hp <= 0 and voyage.config.sinking.hull_zero_enabled:
		_finish("game_over", "hull_destroyed")


func _sync_voyage() -> void:
	var day := _cycle.day_index
	var night := _cycle.phase == GameCycle.Phase.NIGHT
	_hazards.lethal_flood = voyage.config.sinking.hull_zero_enabled
	_hazard_jade_reward_cfg.day_interval = voyage.interval()
	_weather.configure_jade_reward(_hazard_jade_reward_cfg)
	_hud.peak_night = voyage.climax(day)
	_hud.voyage_title = ""
	if voyage.finale(day):
		var cfg: Dictionary = voyage.config.endgame_night
		_hud.voyage_title = cfg.night_title if night else cfg.forecast_title
	_hazards.remove_stat_modifiers_by_source(&"voyage")
	# MULT 接收相对增量。普通夜不注册空修饰器。
	if night and voyage.pressure(day) != 1.0:
		_hazards.set_stat_modifier(&"voyage", &"spawn_rate_multiplier", ModifierStack.Op.MULT, voyage.pressure(day) - 1.0)


func _finish(state: String, reason: String) -> void:
	voyage.run_state = state
	voyage.end_reason = reason
	_set_frozen(true)


func _set_frozen(frozen: bool) -> void:
	_hazards.voyage_frozen = frozen
	_flood.voyage_frozen = frozen
	_event_system.voyage_frozen = frozen
	_hud.voyage_frozen = frozen
	_sync_navigation_process()
	if frozen:
		_sync_modal_pause_state()
		_cycle.stop()
		if debug_panel != null:
			debug_panel.hide()
		voyage_ui.show_result(self)
	else:
		voyage_ui.curtain.hide()


func continue_endless() -> void:
	if voyage.run_state != "victory":
		return
	voyage.has_won_standard = true
	voyage.voyage_mode = "endless"
	voyage.run_state = "running"
	voyage.end_reason = ""
	_set_frozen(false)
	_cycle.is_running = true
	_cycle.set_process(true)
	_cycle.force_next_phase()


func set_navigation_blocked(blocked: bool) -> void:
	_navigation_blocked = blocked
	_sync_modal_pause_state()
	_sync_navigation_process()
	if blocked:
		voyage_ui.curtain.hide()
	elif voyage.run_state != "running":
		voyage_ui.show_result(self)


func _sync_navigation_process() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED if _navigation_blocked or voyage.run_state != "running" else Node.PROCESS_MODE_INHERIT


func cancel_active_tool() -> bool:
	if debug_panel != null and debug_panel.tool != debug_panel.Tool.NONE:
		debug_panel.toggle_tool(debug_panel.Tool.NONE)
		return true
	if _controller.get_mode() == BuildController.BuildMode.NONE:
		return false
	_controller.cancel_tool()
	return true


func debug_mode_switch() -> void:
	voyage.voyage_mode = "endless" if voyage.voyage_mode == "standard" else "standard"
	_sync_voyage()
	_hud._refresh_weather_label()


func debug_final_day() -> void:
	if is_event_modal_open():
		return
	if _cycle.phase == GameCycle.Phase.NIGHT:
		_cycle.force_next_phase()
	session.debug_jumping = true
	_cycle.day_index = voyage.target()
	_cycle._enter_phase(GameCycle.Phase.DAY, 0.0)
	session.debug_jumping = false
