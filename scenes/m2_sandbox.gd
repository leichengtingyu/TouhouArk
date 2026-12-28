
extends Node2D
## 船舱、角色、灾害与白昼建造的场景入口。尺寸由基础配置与航程规则决定。

const M2_CONFIG_PATH: String = "res://data/m2_config.json"
const M1_CONFIG_PATH: String = ConfigLoader.M1_CONFIG_PATH
const RouteSystemScript = preload("res://core/route_system.gd")
const RouteChoiceModalScript = preload("res://scenes/route_choice_modal.gd")

var _grid: GridModel = null
var _ops: M2DeckOps = null
var _economy: ScrapEconomy = null
var _cycle: GameCycle = null
var _view: GridView = null
var _water_fx: Node2D = null
var _support_overlay: Node2D = null
var _exterior_slots: Node2D = null
var _controller: BuildController = null
var _player: Player = null
var _hazards: HazardManager = null
var _hud: SandboxHud = null
var _camera: CameraRig = null
var _undo_stack: BuildUndoStack = null
var _portals := PortalNetwork.new()
var _portal_overlay := preload("res://scenes/portal_overlay.gd").new()
var _weather_atmosphere_overlay := preload("res://scenes/weather_atmosphere_overlay.gd").new()
var weather_vfx_layer := preload("res://scenes/weather_vfx_layer.gd").new()
## M2 Step 2 水电核心（纯逻辑，不进场景树）。
var _flood: FloodSystem = null
## M2 Step 3b 数据驱动船员协同核心与渲染层（CrewLayer 位于 Player 之前，重叠时自机居前）。
var _crew: CrewSystem = null
var _crew_layer: Node2D = null
var _companion_actors: Dictionary = {}
## 同伴立绘解析器（纯表现层；清单缺条目时 CompanionActor 自动回退白盒）。
var _crew_art: CrewArtLibrary = null
var _form_view: Node = null
## M3 Step 1 夜间灾害天气卡带主板（纯逻辑，不进场景树）。
var _weather: WeatherSystem = null
## 第 24a 棒：白昼航线抉择核心与和纸面板。
var _route = null
var _route_modal = null
## M3 Step 2a 通用声明式事件引擎主板（纯逻辑，不进场景树）。
var _event_system: EventSystem = null
var oddity_adapter: OddityContraptionAdapter = null
var sea_monster_adapter := SeaMonsterAdapter.new()
var additional_block_cards: Array[Dictionary] = []
## 实机默认开启「结算 -> 白昼」自动事件弹窗（2a-hotfix：此前默认 false 导致实机 Day 2/3 弹窗完全不触发）。
## 作为主场景挂在 SceneTree 根部时默认启用；被旧版自检脚本作为子节点挂载时默认关闭，避免阻塞未适配弹窗的旧测试。
var _auto_day_events_enabled: bool = true
var _auto_day_events_override_set: bool = false
var _dawn_flood_damaged: bool = false
var _dawn_flood_damage_amount: int = 0
## 第 6B 棒：本次黎明泡水经统一受击管线结算后的实际伤害（0 = 闪避/免损/减免）。
var _dawn_flood_damage_actual: int = 0
## 第 26b-3 棒：挑台夜间通电打捞黎明废料结算缓存（在 FloodSystem 黎明自动复电前快照捕获）。
var _pending_night_salvage_scrap: int = 0
var _last_dawn_salvage_scrap: int = 0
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
## 已建造设施悬停信息卡（纯表现层，不拦截鼠标）。
var _world_hover_card: Control = null
var _ledger: Control = null
## 新档第 1 天/第 1 夜极简轻引导条。
var _onboarding_hints: Control = null
## 收藏画作子系统（注册表 / 永久图鉴 / 词条桥 / 局内挂载系统）。
var _art_registry: ArtworkCardRegistry = null
var _art_gallery: ArtGalleryStore = null
var _art_bridge: ArtworkModifierBridge = null
var _artworks: ArtworkSystem = null
var _salvage_context_event_id: StringName = &""
## 5.1B 名作展示层：Z=11 挂画渲染层、舱内点击交互、统一模态宿主与奇观演出队列。
var _artwork_overlay: ArtworkFrameOverlay = null
var _artwork_interaction: ArtworkInteraction = null
var _artwork_modal: ArtworkModal = null
var _artwork_presentations: Array[Dictionary] = []
const GuestChronicleScript = preload("res://core/guest_chronicle_store.gd")

var _presentation_transition := false
var _presentation_scheduled := false
var _guest_chronicle: RefCounted = null
var _guest_handoff_lock: bool = false
var _guest_handoff_serial: int = 0
var _artwork_pause_snapshot: Dictionary = {}
## 第 20 棒：白昼船员派遣领域模块（槽位阶梯 / 三工位 / 契合 / 确定性 RNG / 经济硬顶）。
var _dispatch: CrewDispatchSystem = null
var _command_arm_kind: String = ""
var _command_draft_summary: String = ""
var _command_interaction: Node = null
var _sea_command_overlay: Node2D = null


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
var launch_difficulty_id: String = ""
var crew_registry_override: CrewCardRegistry
var formal_save_path := ""
## 无头测试可在进入场景树前注入隔离图鉴路径，避免读写玩家正式文件。
var artwork_gallery_path := "user://art_gallery.json"
var guest_chronicle_path := "user://guest_chronicle.json"
var show_navigation := false
var blueprints := BlueprintUnlockModal.new()
var hull_upgrade_modal := preload("res://scenes/hull_upgrade_modal.gd").new()
var emergency_items := preload("res://core/emergency_item_system.gd").new()
var workshop_modal := preload("res://scenes/workshop_craft_modal.gd").new()
var emergency_bar := preload("res://scenes/hud_emergency_bar.gd").new()
var session := preload("res://scenes/voyage_session.gd").new()
var _navigation_blocked := false


func _ready() -> void:
	var interactive := DisplayServer.get_name() != "headless" and get_parent() == get_tree().root
	if not _auto_day_events_override_set and is_inside_tree():
		_auto_day_events_enabled = (get_parent() == get_tree().root)
	var resolved_difficulty: String = Difficulty.normalize_id(
		launch_difficulty_id if launch_difficulty_id.strip_edges() != "" else Difficulty.default_id())
	voyage.set_difficulty(resolved_difficulty)
	var starting_resource_mult: float = Difficulty.mult(resolved_difficulty, "starting_resource_mult")
	var config: Dictionary = _load_config()
	var block_overrides: Dictionary = config.get("blocks", {}) as Dictionary
	var block_extras: Array = (config.get("blocks_extra", []) as Array).duplicate(true)
	block_extras.append_array(additional_block_cards)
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
	# 分舱 BFS 在 FloodSystem.setup 时就要读到卡带的水密字段。
	_grid.block_rules = catalog

	_ops = M2DeckOps.new()
	_ops.setup(_grid, config, true)
	if _ops.physics != null:
		_ops.physics.set_sink_pressure_mult(Difficulty.mult(resolved_difficulty, "sink_pressure_mult"))
	_ops.build_initial_world(config)
	_portals.setup(_grid, _ops, catalog)

	_view = GridView.new()
	_view.name = "GridView"
	add_child(_view)
	_view.setup(_grid)
	_grid.hull_tier_system = _view.hull_tiers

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
	_cycle.setup(config, Difficulty.mult(resolved_difficulty, "night_duration_mult"))
	# M2 默认手动白昼：自由规划建筑，按“进入黑夜”再开夜。
	_cycle.set_day_timer_enabled(bool(config.get("day_timer_enabled", false)))

	_economy = ScrapEconomy.new()
	_economy.name = "ScrapEconomy"
	add_child(_economy)
	_economy.setup(config, true, _cycle, starting_resource_mult)
	_ops.cantilever_refunded.connect(_economy.add_scrap.bind(ScrapEconomy.REASON_REFUND))

	_hazards = HazardManager.new()
	_hazards.name = "HazardManager"
	_hazards.z_index = Z_LAYER.HAZARD
	add_child(_hazards)
	_hazards.setup(config, _grid, true, _ops.get_window_cells(), _ops.get_leak_rows())
	# 船体上限随甲板列数动态增长（为后期巨舰扩容留足上限）。
	_hazards.bind_hull_ops(_ops)
	# 第 6B 棒：共享修饰器栈（羁绊/家具通用）注入 HazardManager 与 ScrapEconomy；
	# HazardManager 原危机专用 _stat_modifiers 保留，职责分离。
	var shared_modifier_stack: ModifierStack = _flood.get_stat_modifier_stack()
	_hazards.bind_shared_modifier_stack(shared_modifier_stack)
	_hazards.bind_economy(_economy)
	_economy.bind_shared_modifier_stack(shared_modifier_stack)
	_apply_difficulty_runtime()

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
	if _hazards != null:
		_hazards.set_access_anchor_provider(_hazard_access_anchor)
	_view.bind_deck_ops(_ops)
	var exterior_decks := preload("res://scenes/exterior_deck_view.gd").new()
	exterior_decks.name = "ExteriorDeckView"
	_view.add_child(exterior_decks)
	exterior_decks.setup(_grid, _ops)
	_view.bind_night_mix_structure_extra(exterior_decks)
	_view.bind_hull_tier_listener(exterior_decks)
	_view.hull_tier_changed.connect(_on_hull_tier_changed)
	_exterior_slots = preload("res://scenes/exterior_slot_highlight.gd").new()
	_exterior_slots.name = "ExteriorSlotHighlight"
	_view.add_child(_exterior_slots)
	_exterior_slots.setup(_grid)
	_view.bind_player(_player)
	_view.bind_hazard_manager(_hazards)
	_view.bind_crew_layer(_crew_layer)
	_water_fx = preload("res://scenes/cabin_water_fx.gd").new()
	_water_fx.name = "CabinWaterFX"
	_view.add_child(_water_fx)
	_water_fx.setup(_grid, _view, _flood, _player, _crew_layer)
	_water_fx.set_environment_source(_water_fx_environment)
	_water_fx.set_wading_source(_water_fx_wading_cells)

	_crew = CrewSystem.new()
	_crew.portals = _portals
	_crew.setup(_grid, _ops, _flood, _hazards, _player, crew_registry_override,
		launch_captain_id, voyage.config.get("default_captain_id", ""), voyage.config.get("crew_slots", {}))
	var bonus: Dictionary = _crew.get_captain_card().get("captain_start_bonus", {})
	var start_mult: float = Difficulty.mult(voyage.difficulty_id, "starting_resource_mult")
	_economy.add_scrap(
		roundi(float(bonus.get("scrap", 0)) * start_mult) if not is_equal_approx(start_mult, 1.0) else int(bonus.get("scrap", 0)),
		&"captain_start")
	_economy.add_spirit_jade(
		roundi(float(bonus.get("spirit_jade", 0)) * start_mult) if not is_equal_approx(start_mult, 1.0) else int(bonus.get("spirit_jade", 0)),
		&"captain_start")

	_controller = BuildController.new()
	_controller.name = "BuildController"
	add_child(_controller)
	_controller.setup(_grid, _view, catalog)
	_controller.setup_m2(_ops, _economy)
	for entry: Dictionary in additional_block_cards:
		_controller.register_block_meta(entry)
	_controller.set_phase(_cycle.phase)
	# 白昼默认无工具态：左键用于角色点击寻路；选中/切换建造工具后才优先建造。
	var default_tool_id: StringName = _controller.get_selected_id()
	_controller.set_mode(BuildController.BuildMode.NONE)
	if default_tool_id != &"":
		_controller.select_block(default_tool_id)

	_hud = SandboxHud.new()
	_hud.name = "Hud"
	add_child(_hud)
	_hud.setup(catalog, _cycle, additional_block_cards)
	_hud.bind_economy(_economy)
	_hud.enable_m2(config)
	_hud.set_selected_block(_controller.get_selected_id())
	_hud.sync_build_mode(_controller.get_mode())
	_flood.capsize_crisis = is_capsize_crisis
	_hud.bind_crew_system(_crew)
	_hud.bind_crew_strip_view(_view)
	_hud.bind_hazard_manager(_hazards)
	_hud.bind_flood_system(_flood)
	_hud.bind_grid(_grid)
	_world_hover_card = preload("res://scenes/world_hover_card.gd").new()
	_hud.add_child(_world_hover_card)
	_world_hover_card.setup(_grid, _view, catalog)
	_world_hover_card.set_blocked_provider(Callable(self, "is_world_hover_blocked"))
	_world_hover_card.set_removal_info_provider(Callable(_controller, "get_removal_info_at"))
	_onboarding_hints = preload("res://scenes/onboarding_hints.gd").new()
	_hud.add_child(_onboarding_hints)
	_onboarding_hints.setup(_cycle, _controller, _flood, _hazards, _hud)
	_onboarding_hints.set_blocked_provider(Callable(self, "is_world_hover_blocked"))
	_hud.add_child(ShipReadout.new(_ops.physics, _controller))
	_ledger = preload("res://scenes/hud_ledger.gd").new()
	_ledger.name = "HudLedger"
	_hud.add_child(_ledger)
	_ledger.setup(self)
	_hud.bind_ledger(_ledger)
	if _hud.drawer != null:
		_hud.drawer.expanded_changed.connect(_on_hover_overlay_changed)
	_ledger.expanded_changed.connect(_on_hover_overlay_changed)
	_hud.gameplay_guide_toggled.connect(_on_gameplay_guide_toggled)
	_support_overlay = preload("res://scenes/structural_support_overlay.gd").new()
	_support_overlay.name = "StructuralSupportOverlay"
	_view.add_child(_support_overlay)
	_support_overlay.setup(_grid, _ops, _view, _controller)

	_weather = WeatherSystem.new()
	run_seed = int(config.get("weather_seed", WeatherSystem.DEFAULT_RUN_SEED)) if launch_seed == null else int(launch_seed)
	_weather.setup(_flood, _hazards, null, run_seed)
	_weather.set_voyage_context(voyage.voyage_mode, voyage.target(), voyage.interval(), voyage.difficulty_id, true)
	_crew.bind_weather_system(_weather)
	if _player != null:
		_player.bind_weather_system(_weather)
	_hud.bind_weather_system(_weather)
	_hud.bind_command_host(self)
	_sea_command_overlay = _view.ensure_sea_command_overlay()
	_sea_command_overlay.setup(_view, _grid, self)
	_route = RouteSystemScript.new()
	_route.load_from_file()
	_route.begin_day(run_seed, _cycle.day_index if _cycle != null else 1, _weather, voyage.voyage_mode, voyage.target())
	_route_modal = RouteChoiceModalScript.new()
	_hud.add_child(_route_modal)
	_route_modal.safe_selected.connect(_on_route_safe_selected)
	_route_modal.risky_selected.connect(_on_route_risky_selected)
	_route_modal.closed.connect(_on_route_modal_closed)

	_event_system = EventSystem.new()
	_event_system.block_catalog = catalog
	_event_system.setup(_economy, _flood, _hazards, _crew, _weather, _ops, null, run_seed)
	sea_monster_adapter.setup(self)
	sea_monster_adapter.set_enabled(true)
	_controller.crew = _crew
	_controller.player = _player
	_crew.forms.events = _event_system
	_form_view = preload("res://scenes/captain_form_view.gd").new()
	_form_view.setup(_view, _crew, _crew_art, _player)
	add_child(_form_view)
	_crew.refresh_forms()
	_form_view.refresh_now()
	_controller.bind_flood_system(_flood)
	var overlay := preload("res://scenes/power_overlay_view.gd").new()
	_view.add_child(overlay)
	overlay.setup(_grid, _ops, _flood, _controller, _view)
	overlay.add_child(_portal_overlay)
	_portal_overlay.setup(_grid, _view, _controller, _portals)
	add_child(_weather_atmosphere_overlay)
	_weather_atmosphere_overlay.setup(_grid, _ops, _player)
	weather_vfx_layer.name = "WeatherVfxLayer"
	add_child(weather_vfx_layer)
	# 置于 GridView 之前，确保同为 z=2 的 sky_back / sea_mid 严格绘制在船头/船尾 HULL_BACK(2) 与船舱(4) 之后。
	move_child(weather_vfx_layer, _view.get_index())
	weather_vfx_layer.setup(_grid, _ops, _weather, _cycle)
	_controller.bind_event_system(_event_system)
	_hud.bind_event_system(_event_system)
	if OddityContraptionAdapter.has_cards(catalog):
		oddity_adapter = OddityContraptionAdapter.new()
		oddity_adapter.setup(self)
		_event_system.oddity_adapter = oddity_adapter
	# 第 20 棒：白昼船员派遣系统（配置驱动；不消耗 AP，独立于行动点逻辑）。
	_dispatch = CrewDispatchSystem.new()
	_dispatch.can_act_provider = Callable(self, "_can_crew_dispatch_now")
	_dispatch.context_provider = Callable(self, "build_event_context")
	if not _dispatch.setup(_crew, _economy, _event_system, run_seed):
		push_warning("CrewDispatchSystem 配置加载失败，白昼船员派遣不可用")
	_hud.bind_dispatch_system(_dispatch)
	_hud.crew_dispatch_toggled.connect(_on_crew_dispatch_toggled)
	_hud.crew_dispatch_requested.connect(_on_crew_dispatch_requested)
	_load_day_actions_config(config)
	add_child(voyage_ui)
	voyage_ui.setup(self)
	if voyage_ui.curtain != null:
		voyage_ui.curtain.visibility_changed.connect(_on_hover_overlay_changed)
	EventBus.hull_changed.connect(_track_hull)
	_sync_voyage()

	_camera = get_node_or_null("CameraRig") as CameraRig
	if _camera == null:
		_camera = CameraRig.new()
		_camera.name = "CameraRig"
		add_child(_camera)
	# 确保 CameraRig 在子节点末位，优先于 BuildController 处理右键拖拽与缩放阈值。
	move_child(_camera, get_child_count() - 1)
	_camera.top_level = true
	_camera.setup(_grid, _player)

	_undo_stack = BuildUndoStack.new()
	_undo_stack.setup(_grid, _ops, _economy, _flood, _view, catalog, _controller, _camera, _cycle.phase)
	_controller.bind_undo_stack(_undo_stack)
	_hud.bind_undo_stack(_undo_stack)

	_art_gallery = ArtGalleryStore.new(artwork_gallery_path)
	_art_gallery.load_store()
	_art_registry = ArtworkCardRegistry.new()
	_art_registry.load_from_file()
	_art_bridge = ArtworkModifierBridge.new()
	_art_bridge.setup(_flood, _hazards, _crew)
	_artworks = ArtworkSystem.new()
	_artworks.setup(_art_registry, _art_gallery, _grid, _cycle, _art_bridge, run_seed)
	if _dispatch != null and _dispatch.has_method("bind_artwork_system"):
		_dispatch.bind_artwork_system(_artworks)
	_controller.bind_artwork_system(_artworks)
	# Z=11 挂画渲染层：挂为 GridView 子节点（不改冻结的 core/grid_view.gd），严格低于船员 15 / 漏水 17 / 进水 18。
	_artwork_overlay = ArtworkFrameOverlay.new()
	_artwork_overlay.name = "ArtworkFrameOverlay"
	_view.add_child(_artwork_overlay)
	_artwork_overlay.setup(_grid, _artworks, _art_registry)
	# 收藏画浅色画面接入夜间分层融色（0.20），由 GridView._refresh_atmosphere 联动驱动。
	_view.bind_artwork_overlay(_artwork_overlay)
	# 舱内点击交互：M2Sandbox 子节点，先于父节点收到 _unhandled_input，未命中装饰框则放行寻路。
	_artwork_interaction = ArtworkInteraction.new()
	_artwork_interaction.name = "ArtworkInteraction"
	add_child(_artwork_interaction)
	_artwork_interaction.setup(_is_artwork_interaction_blocked, _controller, _grid, _cycle, _artworks)
	_artwork_interaction.frame_clicked.connect(_on_artwork_frame_clicked)
	# 统一名作模态宿主（奇观演出 / 装饰框面板 / 全屏预览 / 永久图鉴）。
	_artwork_modal = ArtworkModal.new()
	_artwork_modal.name = "ArtworkModal"
	_hud.add_child(_artwork_modal)
	_artwork_modal.setup(_art_registry, _art_gallery, _artworks, _cycle)
	_setup_guest_chronicle_and_visitors()
	_artwork_modal.changed.connect(_sync_modal_pause_state)
	_artwork_modal.closed.connect(_on_artwork_modal_closed)
	_artworks.acquired.connect(_on_artwork_acquired)
	_artworks.gallery_alert.connect(_hud.show_gallery_alert)
	_hud.artwork_gallery_requested.connect(_on_artwork_gallery_requested)
	_undo_stack.undo_completed.connect(_on_undo_completed)
	EventBus.event_option_resolved.connect(_on_event_option_resolved)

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
	EventBus.crew_member_selected.connect(_on_crew_member_selected)
	EventBus.block_selection_changed.connect(_on_block_selection_changed)
	if _hud.get_day_actions() != null:
		_hud.get_day_actions().salvage_requested.connect(perform_day_salvage)
		_hud.get_day_actions().prayer_requested.connect(perform_day_prayer)
		_hud.get_day_actions().route_choice_requested.connect(_on_route_choice_requested)
		_hud.get_day_actions().workshop_requested.connect(_on_workshop_requested)
	emergency_items.bind(_grid, catalog, _economy, _flood, _hazards, _cycle)
	if _event_system != null:
		_event_system.set_emergency_item_system(emergency_items)
		if _view != null and _view.has_method("get_hull_tier_system"):
			_event_system.set_hull_tier_system(_view.get_hull_tier_system())
		if _artworks != null:
			_event_system.set_artwork_system(_artworks)
	if _dispatch != null and _dispatch.has_method("bind_emergency_item_system"):
		_dispatch.bind_emergency_item_system(emergency_items)
	workshop_modal.setup(_hud, emergency_items)
	workshop_modal.craft_requested.connect(func(item_id: String) -> void:
		emergency_items.craft_item(item_id)
		_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap(), _economy.get_spirit_jade())
	)
	workshop_modal.changed.connect(_sync_workshop_modal_pause)
	_hud.add_child(emergency_bar)
	emergency_bar.setup(emergency_items)
	emergency_bar.set_phase(_cycle.phase)
	emergency_bar.use_item_requested.connect(func(item_id: String) -> void:
		emergency_items.use_item(item_id)
		_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap(), _economy.get_spirit_jade())
	)
	EventBus.block_placed.connect(func(_id: StringName, _c: Vector2i, _occ: int) -> void: _refresh_workshop_entry())
	EventBus.block_removed.connect(func(_id: StringName, _c: Vector2i, _occ: int) -> void: _refresh_workshop_entry())
	EventBus.phase_changed.connect(func(new_phase: int, _old_phase: int) -> void:
		emergency_bar.set_phase(new_phase)
		_refresh_workshop_entry()
		if new_phase != GameCycle.Phase.DAY and workshop_modal.is_open():
			workshop_modal.close_modal()
	)
	_refresh_workshop_entry()
	if _hud.has_signal("visitor_reception_requested") and not _hud.is_connected("visitor_reception_requested", request_gallery_visit_reception):
		_hud.connect("visitor_reception_requested", request_gallery_visit_reception)
	if _hud.has_signal("dockside_recruit_requested") and not _hud.is_connected("dockside_recruit_requested", request_dockside_recruitment):
		_hud.connect("dockside_recruit_requested", request_dockside_recruitment)
	_hud.set_difficulty(resolved_difficulty)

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
	if feedback.banner != null:
		feedback.banner.visibility_changed.connect(_on_hover_overlay_changed)
	_cycle.start()
	_view.add_child(hull)
	_view.bind_night_mix_structure_extra(hull)
	sea.top_level = true
	sea.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(sea)
	sea.setup(self)
	# sea.setup(self) 内完成 hull.setup(...) 后再绑定并立即同步首帧世代，确保开局首帧船头/船尾/护栏与舱内一致。
	_view.bind_hull_tier_listener(hull)
	var init_tier_id: String = _view.get_hull_tier_id()
	var init_tier_sys: HullTierSystem = _view.get_hull_tier_system()
	if hull.has_method("apply_hull_tier"):
		hull.apply_hull_tier(init_tier_id, init_tier_sys)
	var deck_view: Node = _view.get_node_or_null("ExteriorDeckView")
	if deck_view != null and deck_view.has_method("apply_hull_tier"):
		deck_view.call("apply_hull_tier", init_tier_id, init_tier_sys)
	_reset_day_actions_for_new_day()
	# 初始化完成后主动刷新一次 HUD：开局首帧就是真实的“船体 3/3 · 废料 20 · 奉纳玉 0”，
	# 不再停在 “--” 空值占位上。
	_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap(), _economy.get_spirit_jade())
	blueprints.setup(_hud, interactive)
	blueprints.changed.connect(_on_blueprints_changed)
	blueprints.visibility_changed.connect(_on_hover_overlay_changed)
	hull_upgrade_modal.setup(_hud, interactive)
	hull_upgrade_modal.changed.connect(_on_hull_upgrade_modal_changed)
	hull_upgrade_modal.visibility_changed.connect(_on_hover_overlay_changed)
	hull_upgrade_modal.choice_made.connect(_on_hull_upgrade_choice_made)
	add_child(session)
	session.setup(self, interactive)
	_command_interaction = preload("res://scenes/command_interaction.gd").new()
	_command_interaction.name = "CommandInteraction"
	add_child(_command_interaction)
	_command_interaction.setup(self)
	_sync_bgm_slot()


## m1_config 作底，m2_config 覆盖。
func apply_draft_offset(offset: float) -> void:
	position.y += offset - _camera.draft_offset
	_camera.set_draft_offset(offset)


## 舱内水面的环境能量：风暴天气、船体摇晃与吃水越深，波纹越活跃。
func _water_fx_environment() -> float:
	var energy: float = 0.0
	if _weather != null and _weather.is_active():
		energy += 0.45
	if _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT:
		energy += 0.20
	if _ops != null and _ops.physics != null:
		var physics: ShipPhysics = _ops.physics
		energy += clampf((physics.wave - 1.0) / 0.6, 0.0, 1.0) * 0.45
		energy += clampf(physics.flood_fraction, 0.0, 1.0) * 0.35
	return clampf(energy, 0.0, 1.0)


## 蹚水格：主角与同伴所在的格子会局部增强波纹。
func _water_fx_wading_cells() -> Array:
	var cells: Array = []
	if _grid == null:
		return cells
	if _player != null and is_instance_valid(_player):
		cells.append(_grid.world_to_cell(_player.get_body_center()))
	if _crew_layer != null and is_instance_valid(_crew_layer):
		for actor in _crew_layer.get_children():
			if actor is CompanionActor:
				cells.append(_grid.world_to_cell(actor.position))
	return cells


func _on_crew_member_selected(card_id: StringName) -> void:
	for id: Variant in _companion_actors.keys():
		var actor: CompanionActor = _companion_actors[id] as CompanionActor
		if actor != null and is_instance_valid(actor):
			actor.set_selected(id as StringName == card_id)


func _load_config() -> Dictionary:
	var config: Dictionary = ConfigLoader.load_dict(M1_CONFIG_PATH)
	var m2_config: Dictionary = ConfigLoader.load_dict(M2_CONFIG_PATH)
	config.merge(m2_config, true)
	ShipPhysics.configure(config)
	return config


func get_difficulty_id() -> String:
	return voyage.difficulty_id


## 局内/读档切换难度：只刷新相对倍率与物理压力，不重发初始资源、不改已存档的夜晚时长。
func apply_difficulty(id: String) -> void:
	voyage.set_difficulty(id)
	_apply_difficulty_runtime()


func _apply_difficulty_runtime() -> void:
	if voyage == null:
		return
	var id: String = voyage.difficulty_id
	if _flood != null:
		_flood.remove_stat_modifiers_by_source(&"difficulty")
		var leak_mult: float = Difficulty.mult(id, "leak_rate_mult")
		if not is_equal_approx(leak_mult, 1.0):
			_flood.set_stat_modifier(&"difficulty", FloodSystem.STAT_LEAK_INFLOW_RATE,
				ModifierStack.Op.MULT, leak_mult - 1.0)
	if _hazards != null:
		_hazards.remove_stat_modifiers_by_source(&"difficulty")
		_hazards.set_dawn_auto_heal_hull(Difficulty.orbs(id, "dawn_auto_heal_hull", 1))
		_sync_difficulty_spawn_modifier()
	if _ops != null and _ops.physics != null:
		_ops.physics.set_sink_pressure_mult(Difficulty.mult(id, "sink_pressure_mult"))
		if _flood != null:
			_ops.physics.update_water(_flood.get_compartments(), _flood.get_stat_modifier_stack())
	if _hud != null:
		_hud.set_difficulty(id)
	_sync_pump_group_context()


func _sync_pump_group_context() -> void:
	if _flood == null or voyage == null:
		return
	var day: int = _cycle.day_index if _cycle != null else 1
	_flood.configure_pump_group_context(voyage.difficulty_id, voyage.climax(day), voyage.voyage_mode == "endless")
	if _weather != null:
		_weather.set_voyage_context(voyage.voyage_mode, voyage.target(), voyage.interval(), voyage.difficulty_id, true)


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
	if _artworks != null:
		_artworks.on_pre_phase_changed(new_phase, previous_phase)
	if new_phase != GameCycle.Phase.DAY:
		_clear_salvage_context()
	if new_phase == GameCycle.Phase.NIGHT:
		_sync_voyage()
		voyage.night_damaged = false
		voyage.last_hull = _hazards.get_hull()
		_night_start_hull = _hazards.get_hull() if _hazards != null else -1
		_pending_night_salvage_scrap = 0
		_last_dawn_salvage_scrap = 0
		if _weather != null:
			_weather.activate_night(_cycle.day_index if _cycle != null else 1)
		_sync_night_pressure_context()
	else:
		if new_phase == GameCycle.Phase.SUMMARY and previous_phase == GameCycle.Phase.NIGHT:
			_pending_night_salvage_scrap = compute_night_salvage_scrap()
		_sync_voyage()
		if _weather != null and _weather.is_active():
			_weather.deactivate_night()
		_sync_night_pressure_context()


## 纯数据驱动：统计全船具备 night_salvage_scrap > 0 设施在当前供电状态下的夜间打捞总废料。
func compute_night_salvage_scrap() -> int:
	if _grid == null:
		return 0
	if _flood != null:
		_flood.refresh_power_distribution_if_dirty()
	var total: int = 0
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		var card: BlockDefinition = _grid.block_rules.get(occ.block_type) as BlockDefinition
		if card == null or card.night_salvage_scrap <= 0:
			continue
		if card.night_salvage_requires_power:
			if _flood == null or _flood.is_power_tripped() or not _flood.has_running_source():
				continue
			if not _flood.is_cell_power_covered(occ.origin):
				continue
			if _flood.power_status(occ.origin) != "":
				continue
		total += card.night_salvage_scrap
	return total


## 黎明发放挑台夜间打捞废料（跳过黑夜或非运行态安全返回 0）。
func _apply_night_salvage_dawn_reward() -> int:
	var earned: int = _pending_night_salvage_scrap
	_pending_night_salvage_scrap = 0
	if voyage.run_state != "running" or (_cycle != null and _cycle.was_night_skipped):
		earned = 0
	_last_dawn_salvage_scrap = earned
	if earned > 0 and _economy != null:
		_economy.add_scrap(earned, &"cantilever_salvage")
	if _hud != null and _hud.has_method("set_dawn_salvage_scrap"):
		_hud.call("set_dawn_salvage_scrap", earned)
	if earned > 0 and _hud != null and _hazards != null and _economy != null:
		_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap(), _economy.get_spirit_jade())
	return earned


func get_last_dawn_salvage_scrap() -> int:
	return _last_dawn_salvage_scrap


static func compute_solo_opening_spawn_mult(
	diff_spawn_mult: float,
	day: int,
	companion_count: int,
	m2_config: Dictionary
) -> float:
	if companion_count != 0 or diff_spawn_mult <= 1.0:
		return diff_spawn_mult
	var ramp_var: Variant = m2_config.get("solo_opening_ramp", {})
	if not (ramp_var is Dictionary):
		return diff_spawn_mult
	var scales_var: Variant = (ramp_var as Dictionary).get("solo_opening_spawn_excess_scales", {})
	if not (scales_var is Dictionary):
		return diff_spawn_mult
	var scales: Dictionary = scales_var as Dictionary
	var key: String = str(day)
	if not scales.has(key):
		return diff_spawn_mult
	var scale: float = float(scales[key])
	return 1.0 + (diff_spawn_mult - 1.0) * scale


func get_effective_diff_spawn_mult(diff_spawn_mult: float) -> float:
	var day: int = _cycle.day_index if _cycle != null else 1
	var companion_count: int = _crew.get_companion_count() if _crew != null else 0
	return compute_solo_opening_spawn_mult(diff_spawn_mult, day, companion_count, _load_config())


func is_solo_opening_ramp_active() -> bool:
	var raw_mult: float = Difficulty.mult(voyage.difficulty_id, "hazard_rate_mult") if voyage != null else 1.0
	return not is_equal_approx(get_effective_diff_spawn_mult(raw_mult), raw_mult)


func _sync_difficulty_spawn_modifier() -> void:
	if _hazards == null or voyage == null:
		return
	_hazards.remove_stat_modifiers_by_source(&"difficulty")
	var hazard_mult: float = get_effective_diff_spawn_mult(Difficulty.mult(voyage.difficulty_id, "hazard_rate_mult"))
	if not is_equal_approx(hazard_mult, 1.0):
		_hazards.set_stat_modifier(&"difficulty", &"spawn_rate_mult",
			ModifierStack.Op.MULT, hazard_mult - 1.0)


func _get_deck_cell_count() -> int:
	if _ops == null:
		return 0
	return _ops.get_total_deck_columns() * 2


func _sync_night_pressure_context() -> void:
	if _hazards == null:
		return
	_sync_difficulty_spawn_modifier()
	var day: int = _cycle.day_index if _cycle != null else 1
	var deck_cells: float = get_pressure_deck_cell_count()
	var companion_count: int = _crew.get_companion_count() if _crew != null else 0
	_hazards.configure_night_context(day, deck_cells, companion_count)


## 动态难度压力公式使用的甲板格计权数：1F/2F 每格 1.0×，3F 及以上每格 0.60×（由 M2DeckOps 读配置折算）。
func get_pressure_deck_cell_count() -> float:
	if _ops == null:
		return 0.0
	return _ops.get_weighted_deck_cell_count()


func _sync_sea_fog_visual() -> void:
	var is_night_running: bool = _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT and voyage.run_state == "running"
	var fog_val: float = 0.0
	if is_night_running and _weather != null and _weather.has_method("get_fog_visual_intensity"):
		fog_val = clampf(float(_weather.call("get_fog_visual_intensity")), 0.0, 1.0)
	if sea != null:
		if sea.scenery != null:
			sea.scenery.set_fog_intensity(fog_val)
		if sea.depths != null:
			sea.depths.set_fog_intensity(0.0)
	if _weather_atmosphere_overlay != null:
		if is_night_running and _weather != null and _weather.has_method("get_atmosphere_intensities"):
			var atmo: Dictionary = _weather.call("get_atmosphere_intensities") as Dictionary
			var lookout_bonus: int = 0
			if _crew != null and _crew.has_method("get_effective_fog_vision_state"):
				var vis_state: Dictionary = _crew.call("get_effective_fog_vision_state") as Dictionary
				lookout_bonus = int(vis_state.get("lookout_bonus", 0))
			_weather_atmosphere_overlay.set_weather_state(
				true,
				float(atmo.get("fog", fog_val)),
				float(atmo.get("tide", 0.0)),
				float(atmo.get("cold", 0.0)),
				float(atmo.get("algae", 0.0)),
				lookout_bonus
			)
		else:
			_weather_atmosphere_overlay.clear_all()
	_sync_fog_visibility(is_night_running)


func _sync_fog_visibility(is_night_running: bool) -> void:
	var fog_hide_active: bool = false
	var captain_cell: Vector2i = _player.get_grid_cell() if (_player != null and is_instance_valid(_player)) else Vector2i(-1, -1)
	if is_night_running and _crew != null and _crew.has_method("get_effective_fog_vision_state"):
		var vis_state: Dictionary = _crew.call("get_effective_fog_vision_state") as Dictionary
		fog_hide_active = bool(vis_state.get("active", false)) and bool(vis_state.get("hide_distant_indicators", false))
	if _hazards != null and _hazards.has_method("apply_fog_visibility"):
		if fog_hide_active and _crew != null and _crew.has_method("get_player_revealed_cells"):
			var cells: Array = _hazards.get_active_cells() if _hazards.has_method("get_active_cells") else []
			var revealed_cells: Dictionary = _crew.call("get_player_revealed_cells", cells, captain_cell) as Dictionary
			_hazards.call("apply_fog_visibility", revealed_cells, true)
		else:
			_hazards.call("apply_fog_visibility", {}, false)
	if _view != null and _view.has_method("set_fog_revealed_compartments"):
		if fog_hide_active and _crew != null and _crew.has_method("get_player_revealed_compartments"):
			var revealed_comps: Dictionary = _crew.call("get_player_revealed_compartments", captain_cell) as Dictionary
			_view.call("set_fog_revealed_compartments", revealed_comps, true)
		else:
			_view.call("set_fog_revealed_compartments", {}, false)


func _on_phase_changed(new_phase: int, previous_phase: int) -> void:
	if _player == null or voyage.run_state != "running":
		return
	# 第 20 棒：离开白昼/入夜前先收起派遣条，避免跨阶段残留模态。
	if new_phase != GameCycle.Phase.DAY and _is_crew_dispatch_open():
		_hud.close_crew_dispatch()
	if new_phase != GameCycle.Phase.DAY and _is_route_modal_open():
		_route_modal.close_modal()
	if new_phase != GameCycle.Phase.NIGHT:
		night_speed_mult = 1.0
		_artwork_pause_snapshot = {}
		_command_arm_kind = ""
		_command_draft_summary = ""
		set_night_paused(false)
		_portal_overlay.clear_flashes()
		if _weather_atmosphere_overlay != null:
			_weather_atmosphere_overlay.clear_all()
	if new_phase == GameCycle.Phase.NIGHT:
		next_weather = &""
	if new_phase == GameCycle.Phase.DAY:
		_player.set_active(false)
		_player.set_day_controllable(true)
	elif new_phase == GameCycle.Phase.NIGHT:
		_player.set_day_controllable(false)
		_player.set_active(true)
	else:
		_player.set_active(false)
		_player.set_day_controllable(false)
	if new_phase == GameCycle.Phase.NIGHT:
		_controller.warn_if_no_power()
		# 白天点选生成的破口在 FloodSystem 入夜清表后重新登记。
		for hazard: Interactable in _hazards.get_active_hazards():
			if hazard.get_kind() == FloodSystem.LEAK_KIND:
				_flood.add_leak(hazard.get_cell())
		_dawn_flood_damaged = false
		_dawn_flood_damage_amount = 0
		_dawn_flood_damage_actual = 0
	# 结算与白昼立即清场：严禁黑夜漏水点 / 撞窗危机残留到结算与白昼甲板上。
	if _hazards != null and new_phase != GameCycle.Phase.NIGHT:
		_hazards.clear_all_hazards()
	if new_phase == GameCycle.Phase.SUMMARY:
		if previous_phase == GameCycle.Phase.NIGHT:
			_apply_night_salvage_dawn_reward()
		# 第 6B 棒：黎明泡水伤害唯一事务由 _on_flood_dawn_damage 提交，
		# 已移除依赖 _pre_dawn_hull 的 SUMMARY 二次补扣；HUD 按实际伤害区分三态文案。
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
				_flood.dawn_drain_ratio(),
				_dawn_flood_damage_actual,
				_flood.get_last_dawn_drained_vol()
			)
		if previous_phase == GameCycle.Phase.NIGHT:
			_apply_route_dawn_reward()
			sea_monster_adapter.claim_dawn()
			_evaluate_hazard_night_jade_reward()
			feedback.report()
		_refresh_day_actions_ui()
	else:
		_refresh_day_actions_ui()
	# 主角只在首次开局出生；日常从黑夜 / 结算切入白昼时保持原地不动，
	# 只有极端异常掉进虚空格时才兜底复位。
	if new_phase == GameCycle.Phase.DAY:
		_last_dawn_salvage_scrap = 0
		_pending_night_salvage_scrap = 0
		if _hud != null and _hud.has_method("set_dawn_salvage_scrap"):
			_hud.call("set_dawn_salvage_scrap", 0)
		_player.settle_for_new_day()
		var cur_day: int = _cycle.day_index if _cycle != null else 1
		# 跨日顺序（SUMMARY → DAY，早于 day_started 自动存档）：先清空旧日 opened 与派遣记录 →
		# 再抽天气并尝试打开黎明自动事件（新打开的黎明卡写入 opened_today 并随存档保存）→ 幂等初始化。
		if _dispatch != null:
			_dispatch.begin_day(cur_day)
		if _event_system != null:
			_event_system.on_day_started(cur_day)
		if _weather != null:
			_hud.peak_night = voyage.climax(cur_day)
			_weather.draw_forecast(cur_day)
			if next_weather != &"":
				_weather.override_forecast(next_weather)
		if _route != null:
			_route.begin_day(run_seed, cur_day, _weather, voyage.voyage_mode, voyage.target())
		if _event_system != null and _auto_day_events_enabled and previous_phase == GameCycle.Phase.SUMMARY:
			_event_system.try_trigger_day_start(build_event_context())
			_sync_modal_pause_state()
		_reset_day_actions_for_new_day()
		if _hud != null:
			_hud.refresh_crew_strip()
	_sync_sea_fog_visual()
	_refresh_highlight()
	if new_phase == GameCycle.Phase.NIGHT:
		sea_monster_adapter.on_night_start()
	if oddity_adapter != null:
		match new_phase:
			GameCycle.Phase.DAY: oddity_adapter.on_day_start(_cycle.day_index)
			GameCycle.Phase.NIGHT: oddity_adapter.on_night_start()
			GameCycle.Phase.SUMMARY: oddity_adapter.on_night_end()
	if new_phase != GameCycle.Phase.NIGHT:
		sea_monster_adapter.on_night_end()


## 黎明泡水损伤：唯一提交一次黎明泡水伤害事务（走统一受击管线 modify_hull）。
func _on_flood_dawn_damage(amount: int) -> void:
	if amount <= 0:
		return
	_dawn_flood_damaged = true
	_dawn_flood_damage_amount += amount
	if _hazards == null:
		return
	var result: Dictionary = _hazards.modify_hull(-amount, &"flood", {"dawn": true})
	var actual_damage: int = int(result.get("actual_damage", 0))
	_dawn_flood_damage_actual = actual_damage
	# 黎明回调执行时阶段已切至 SUMMARY，不能只靠 NIGHT 监听，按实伤显式更新夜损标记。
	if actual_damage > 0:
		voyage.night_damaged = true


## 本次黎明泡水是否造成有效实伤（自检只读）。
func get_dawn_flood_actual_damage() -> int:
	return _dawn_flood_damage_actual


func _is_route_modal_open() -> bool:
	return _route_modal != null and is_instance_valid(_route_modal) and _route_modal.is_open()


func is_route_choice_modal_open() -> bool:
	return _is_route_modal_open()


func is_event_modal_open() -> bool:
	return blueprints.visible or (hull_upgrade_modal != null and hull_upgrade_modal.is_open()) or (workshop_modal != null and workshop_modal.is_open()) \
		or (_event_system != null and _event_system.is_modal_open()) \
		or (_artwork_modal != null and _artwork_modal.is_open()) or _presentation_transition or _guest_handoff_lock \
		or _is_route_modal_open()


## 第 20 棒：白昼船员派遣条是否展开（独立模态，不计入事件模态，避免自我阻塞派遣提交）。
func _is_crew_dispatch_open() -> bool:
	return _hud != null and _hud.has_method("is_crew_dispatch_open") and bool(_hud.call("is_crew_dispatch_open"))


func is_crew_dispatch_open() -> bool:
	return _is_crew_dispatch_open()


func is_dispatch_open() -> bool:
	return _is_crew_dispatch_open()


## 公开关闭钩子（导航菜单 / 读档前调用）：派遣条开启时收起并返回 true。
func close_crew_dispatch_if_open() -> bool:
	if not _is_crew_dispatch_open():
		return false
	_hud.close_crew_dispatch()
	return true


## 世界悬停卡唯一阻塞真源：账本/事件/名作图鉴/航行菜单/招募进化/夜结战报/结算页/
## 建造抽屉或其他模态 overlay 任一开启即阻塞世界悬停，关闭后自动恢复。
func is_world_hover_blocked() -> bool:
	if voyage.run_state != "running":
		return true
	if _navigation_blocked:
		return true
	if session != null and session.has_method("is_navigation_open") and bool(session.call("is_navigation_open")):
		return true
	if is_event_modal_open():
		return true
	if blueprints != null and blueprints.visible:
		return true
	if _cycle != null and _cycle.phase == GameCycle.Phase.SUMMARY:
		return true
	if feedback != null and feedback.banner != null and feedback.banner.visible:
		return true
	if voyage_ui != null and voyage_ui.curtain != null and voyage_ui.curtain.visible:
		return true
	if _hud != null and _hud.has_method("is_hover_blocking_overlay_open") and bool(_hud.call("is_hover_blocking_overlay_open")):
		return true
	if _is_crew_dispatch_open():
		return true
	return false


## 角色栏/羁绊徽章等辅助悬停卡仅在全屏模态弹窗、结算/图鉴/账本等覆盖层开启时抑制；
## 左侧建造抽屉与底部角色栏布局互不重叠，不清理其 tooltip 文本契约。
func is_aux_hover_blocked() -> bool:
	if voyage.run_state != "running":
		return true
	if _is_guide_open():
		return true
	if _is_crew_dispatch_open():
		return true
	if _navigation_blocked:
		return true
	if session != null and session.has_method("is_navigation_open") and bool(session.call("is_navigation_open")):
		return true
	if is_event_modal_open():
		return true
	if blueprints != null and blueprints.visible:
		return true
	if _cycle != null and _cycle.phase == GameCycle.Phase.SUMMARY:
		return true
	if feedback != null and feedback.banner != null and feedback.banner.visible:
		return true
	if voyage_ui != null and voyage_ui.curtain != null and voyage_ui.curtain.visible:
		return true
	if _ledger != null and _ledger.has_method("is_expanded") and bool(_ledger.call("is_expanded")):
		return true
	return false


func _on_hull_tier_changed(_new_tier_id: String, new_tier_name: String, _old_tier_id: String, is_upgrade: bool) -> void:
	if _ledger != null and _ledger.has_method("sync_hull_tier_button"):
		_ledger.call("sync_hull_tier_button")
	if _hud != null and is_instance_valid(_hud) and _hud.has_method("refresh_tier_block_icons"):
		_hud.call("refresh_tier_block_icons")
	if not is_upgrade:
		return
	if _cycle != null and _cycle.phase != GameCycle.Phase.DAY:
		return
	if _hud != null and is_instance_valid(_hud) and _hud.has_method("show_artwork_toast"):
		_hud.show_artwork_toast("船体外观：%s" % new_tier_name, 4.0)


func _is_hull_modal_blocked() -> bool:
	if restoring or voyage.run_state != "running" or _navigation_blocked:
		return true
	if _cycle != null and _cycle.phase != GameCycle.Phase.DAY:
		return true
	if blueprints != null and blueprints.visible:
		return true
	if _event_system != null and _event_system.is_modal_open():
		return true
	if _artwork_modal != null and _artwork_modal.is_open():
		return true
	if _presentation_transition or _guest_handoff_lock or _is_route_modal_open():
		return true
	if _is_guide_open() or _is_crew_dispatch_open():
		return true
	return false


func _flush_hull_upgrade_modal_if_idle() -> void:
	if hull_upgrade_modal == null or not hull_upgrade_modal.has_pending():
		return
	if hull_upgrade_modal.is_open() or _is_hull_modal_blocked():
		return
	hull_upgrade_modal.flush()


func _on_hull_upgrade_modal_changed() -> void:
	_sync_modal_pause_state()
	_refresh_world_hover_block_state()
	if not hull_upgrade_modal.is_open():
		_schedule_artwork_presentation()


func _on_workshop_requested() -> void:
	if _cycle.phase != GameCycle.Phase.DAY or not emergency_items.has_active_workshop():
		return
	if workshop_modal != null:
		workshop_modal.open_modal()


func _refresh_workshop_entry() -> void:
	if _hud != null and _hud.get_day_actions() != null and emergency_items != null:
		_hud.get_day_actions().set_workshop_available(emergency_items.has_active_workshop())


func _sync_workshop_modal_pause() -> void:
	_sync_modal_pause_state()
	_refresh_world_hover_block_state()
	_refresh_workshop_entry()


func _on_hull_upgrade_choice_made(tier_id: String, equip_new: bool) -> void:
	if equip_new:
		set_hull_visual_tier(tier_id)
	else:
		if _hud != null and is_instance_valid(_hud):
			_hud.show_day_action_feedback("已保留当前外观，可在账本顶栏随时切换", true)
		if _ledger != null and _ledger.has_method("sync_hull_tier_button"):
			_ledger.call("sync_hull_tier_button")


func set_hull_visual_tier(tier_id: String) -> bool:
	if _view == null or _view.hull_tiers == null:
		return false
	if not _view.hull_tiers.set_visual_tier(tier_id):
		return false
	_view.hull_tiers.set_debug_override("")
	_view.refresh_hull_tier(false, true)
	if _ledger != null and _ledger.has_method("sync_hull_tier_button"):
		_ledger.call("sync_hull_tier_button")
	return true


func cycle_hull_visual_tier() -> String:
	if _view == null or _view.hull_tiers == null:
		return ""
	var next_id: String = _view.hull_tiers.cycle_visual_tier()
	_view.hull_tiers.set_debug_override("")
	_view.refresh_hull_tier(false, true)
	if _ledger != null and _ledger.has_method("sync_hull_tier_button"):
		_ledger.call("sync_hull_tier_button")
	return next_id


func evaluate_hull_tier_progression(allow_modal: bool = true) -> Dictionary:
	if _view == null or _view.hull_tiers == null or _grid == null:
		return {}
	var crew_count: int = (_crew.get_companion_count() + 1) if _crew != null else 1
	var res: Dictionary = _view.hull_tiers.evaluate_unlock(_grid, crew_count)
	var newly_unlocked: Array = res.get("newly_unlocked_tiers", []) as Array
	if not newly_unlocked.is_empty() and _hud != null:
		_hud.refresh_special_furniture_buttons()
	for item_var: Variant in newly_unlocked:
		if not (item_var is Dictionary):
			continue
		var tier: Dictionary = item_var as Dictionary
		var tid: String = str(tier.get("id", ""))
		if tid.is_empty() or _view.hull_tiers.is_milestone_claimed(tid):
			continue
		# 先发放一次性里程碑奖励，与外观选择解耦。
		var reward_text: String = _grant_hull_milestone_reward(tier)
		_view.hull_tiers.mark_milestone_claimed(tid)
		if allow_modal and not restoring and hull_upgrade_modal != null:
			var rule: Dictionary = tier.get("unlock_rule", {}) as Dictionary
			var cond_text: String = "甲板 ≥ %d 列、建筑 ≥ %d 层、船员 ≥ %d 人" % [
				int(rule.get("min_cols", 0)),
				int(rule.get("min_floors", 0)),
				int(rule.get("min_crew", 0)),
			]
			hull_upgrade_modal.enqueue({
				"tier_id": tid,
				"facilities": BlockCatalog.tier_facilities(_grid.block_rules, int(tier.tier_index)),
				"tier_name": str(tier.get("name", tid)),
				"condition_text": cond_text,
				"reward_text": reward_text,
			}, _is_hull_modal_blocked())
	if _ledger != null and _ledger.has_method("sync_hull_tier_button"):
		_ledger.call("sync_hull_tier_button")
	return res


func _grant_hull_milestone_reward(tier: Dictionary) -> String:
	var reward: Dictionary = tier.get("milestone_reward", {}) as Dictionary
	var parts := PackedStringArray()
	var base_scrap: int = int(reward.get("scrap", 0))
	if base_scrap > 0 and _economy != null:
		_economy.add_scrap(base_scrap, &"hull_milestone")
		parts.append("废料 +%d" % base_scrap)
	var hull_heal: int = int(reward.get("hull_heal", 0))
	if hull_heal > 0 and _hazards != null:
		if _hazards.get_hull() < _hazards.get_hull_max():
			_hazards.modify_hull(hull_heal, &"hull_milestone")
			parts.append("船体耐久 +%d" % hull_heal)
		else:
			var full_bonus: int = int(reward.get("hull_full_bonus_scrap", 0))
			if full_bonus > 0 and _economy != null:
				_economy.add_scrap(full_bonus, &"hull_milestone")
				parts.append("船体已满转废料 +%d" % full_bonus)
	var jade: int = int(reward.get("spirit_jade", 0))
	if jade > 0 and _economy != null:
		_economy.add_spirit_jade(jade, &"hull_milestone")
		parts.append("奉纳玉 +%d" % jade)
	if _hud != null and _hazards != null and _economy != null:
		_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap(), _economy.get_spirit_jade())
	if _ledger != null and _ledger.has_method("mark_dirty"):
		_ledger.call("mark_dirty")
	return "、".join(parts)


func _on_hover_overlay_changed(_arg0: Variant = null, _arg1: Variant = null) -> void:
	_refresh_world_hover_block_state()


## 阻塞开启当帧立即主动隐藏世界悬停卡；全屏模态弹窗同时抑制角色栏/羁绊徽章悬停卡。
func _refresh_world_hover_block_state() -> void:
	var blocked: bool = is_world_hover_blocked()
	if blocked and _world_hover_card != null and _world_hover_card.has_method("hide_card"):
		_world_hover_card.call("hide_card")
	if _hud != null and _hud.has_method("set_hover_cards_suppressed"):
		_hud.call("set_hover_cards_suppressed", is_aux_hover_blocked())
	_sync_ledger_modal_exclusion()


func is_ledger_modal_blocked() -> bool:
	if voyage.run_state != "running" or restoring or _navigation_blocked:
		return true
	if session != null and session.has_method("is_navigation_open") and bool(session.call("is_navigation_open")):
		return true
	if is_event_modal_open() or (blueprints != null and blueprints.visible):
		return true
	if _is_guide_open() or _is_crew_dispatch_open():
		return true
	return false


func _sync_ledger_modal_exclusion() -> void:
	if _ledger != null and _ledger.has_method("set_host_suppressed"):
		_ledger.call("set_host_suppressed", is_ledger_modal_blocked())


## 顶栏「? 玩法图解」是否打开（打开时冻结模拟并拦截底层点击/右键拆除）。
func _is_guide_open() -> bool:
	return _hud != null and _hud.has_method("is_gameplay_guide_open") and bool(_hud.call("is_gameplay_guide_open"))


func _on_gameplay_guide_toggled(_open: bool) -> void:
	_sync_modal_pause_state()
	_refresh_world_hover_block_state()


func get_effective_sim_dt(delta: float) -> float:
	if voyage.run_state != "running" or is_event_modal_open() or _is_guide_open() or _is_crew_dispatch_open() or night_paused or _navigation_blocked:
		return 0.0
	return maxf(delta, 0.0) * (night_speed_mult if _cycle.phase == GameCycle.Phase.NIGHT else 1.0)


func _on_event_modal_opened(_event_id: StringName, _card_data: Dictionary) -> void:
	# 探查成功打开的见闻弹窗置顶：自动收起派遣条（若仍展开）。
	if _is_crew_dispatch_open():
		_hud.close_crew_dispatch()
	if _salvage_context_event_id != &"" and _event_id != _salvage_context_event_id:
		_clear_salvage_context()
	_sync_modal_pause_state()
	if oddity_adapter != null:
		oddity_adapter.refresh_ui()


# —— 第 20 棒：白昼船员派遣 ——


func _can_crew_dispatch_now() -> bool:
	if voyage.run_state != "running" or restoring:
		return false
	if _cycle == null or _cycle.phase != GameCycle.Phase.DAY:
		return false
	if _navigation_blocked:
		return false
	return not is_event_modal_open()


func _on_crew_dispatch_toggled(open: bool) -> void:
	if open:
		# 打开派遣条前：完整退出建造/搬移工具（含 MOVE_PICK）、清空 stroke、收起冲突抽屉/账本。
		if _controller != null:
			_controller.cancel_tool()
			if _controller.stroke != null:
				_controller.stroke.clear()
		if _hud != null and _hud.has_method("set_build_tab"):
			_hud.set_build_tab("normal")
		if _ledger != null and _ledger.has_method("is_expanded") and bool(_ledger.call("is_expanded")):
			if _ledger.has_method("set_expanded"):
				_ledger.call("set_expanded", false)
	_refresh_day_actions_ui()
	_sync_modal_pause_state()
	_refresh_world_hover_block_state()


func _on_crew_dispatch_requested(crew_id: StringName, station_id: StringName) -> void:
	if _dispatch == null or _hud == null:
		return
	if not _can_crew_dispatch_now():
		_hud.show_crew_dispatch_feedback("当前无法派遣（仅白昼且无其他弹窗时可用）", false)
		return
	var result: Dictionary = _dispatch.try_dispatch(crew_id, station_id)
	var ok: bool = bool(result.get("ok", false))
	var message: String = str(result.get("message", ""))
	if not ok:
		_hud.show_crew_dispatch_feedback(message, false)
		_hud.refresh_crew_dispatch(false)
		return
	# 探查成功打开故事：事件模态置顶，派遣条自动关闭（在 _on_event_modal_opened 中已收起）。
	if bool(result.get("opened_event", false)):
		close_crew_dispatch_if_open()
	else:
		_hud.show_crew_dispatch_feedback(message, true)
		_hud.refresh_crew_dispatch(true)
	_refresh_day_actions_ui()
	_refresh_world_hover_block_state()
	_sync_modal_pause_state()


func _on_event_modal_closed(_event_id: StringName, _option_id: StringName) -> void:
	if _salvage_context_event_id != &"" and _event_id == _salvage_context_event_id:
		_clear_salvage_context()
	if voyage.run_state != "running":
		return
	_crew.refresh_forms()
	blueprints.flush()
	if oddity_adapter != null:
		oddity_adapter.refresh_ui()
	_flush_hull_upgrade_modal_if_idle()
	_sync_modal_pause_state()
	_refresh_day_actions_ui()
	_schedule_artwork_presentation()
	# 第 28A 棒：主线节点关闭后不占当日晨间配额，安全延迟连播今日的 1 张 day_start 日常/偶遇卡。
	if _event_system != null and _event_system.consume_last_closed_story_milestone():
		call_deferred("_chain_day_start_after_story_milestone")


func _chain_day_start_after_story_milestone() -> void:
	if voyage.run_state != "running" or restoring or _event_system == null or _cycle == null:
		return
	if not _auto_day_events_enabled or _cycle.phase != GameCycle.Phase.DAY:
		return
	if _navigation_blocked or is_event_modal_open():
		return
	if _event_system.get_auto_popups_today() >= 1:
		return
	_event_system.try_trigger_day_start(build_event_context())
	_sync_modal_pause_state()
	_refresh_day_actions_ui()


func _clear_salvage_context() -> void:
	_salvage_context_event_id = &""


## 打捞事件选项真实结算后触发一次画作掉落；不改动原事件奖励，也不额外扣 AP。
func _on_event_option_resolved(event_id: StringName, option_id: StringName, resolved_card: Dictionary) -> void:
	if restoring or _artworks == null:
		return
	if voyage.run_state != "running":
		return
	if _cycle == null or _cycle.phase != GameCycle.Phase.DAY:
		return
	if event_id == &"" or option_id == &"":
		return
	if _salvage_context_event_id == &"" or event_id != _salvage_context_event_id:
		return
	_salvage_context_event_id = &""
	if str(resolved_card.get("pool", "")) != EventCardRegistry.POOL_SALVAGE:
		return
	_artworks.resolve_salvage(_cycle.day_index)


## 仅由名作模态（或奇观演出交接过渡）接管的暂停：首次接管时快照夜间二倍速 / 手动暂停，
## 关闭后若仍处同一有效夜间且无其他阻塞则精确还原，避免夜间打开挂画面板被重置为 1x。
func _artwork_pause_lock_active() -> bool:
	return (_artwork_modal != null and _artwork_modal.is_open()) or _presentation_transition


func _sync_modal_pause_state() -> void:
	var guide_open: bool = _is_guide_open()
	var dispatch_open: bool = _is_crew_dispatch_open()
	var modal_open: bool = is_event_modal_open() or guide_open or dispatch_open
	var other_modal_block: bool = blueprints.visible or guide_open or dispatch_open or (_event_system != null and _event_system.is_modal_open())
	var artwork_active: bool = _artwork_pause_lock_active() and not other_modal_block \
		and not _navigation_blocked and voyage.run_state == "running"
	if artwork_active:
		if not bool(_artwork_pause_snapshot.get("valid", false)):
			_artwork_pause_snapshot = {
				"valid": true,
				"phase": _cycle.phase if _cycle != null else -1,
				"day": _cycle.day_index if _cycle != null else -1,
				"night_paused": night_paused,
				"night_speed_mult": night_speed_mult,
			}
		_controller.stroke.clear()
	else:
		var snapshot: Dictionary = _artwork_pause_snapshot
		_artwork_pause_snapshot = {}
		var restored: bool = false
		if not snapshot.is_empty() and not modal_open and not _navigation_blocked and voyage.run_state == "running" \
				and _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT \
				and int(snapshot.get("phase", -1)) == GameCycle.Phase.NIGHT \
				and int(snapshot.get("day", -1)) == _cycle.day_index:
			night_paused = bool(snapshot.get("night_paused", false))
			night_speed_mult = 2.0 if is_equal_approx(float(snapshot.get("night_speed_mult", 1.0)), 2.0) else 1.0
			restored = true
		if not restored and (modal_open or _navigation_blocked or voyage.run_state != "running" or not snapshot.is_empty()):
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
	_refresh_world_hover_block_state()
	sea_monster_adapter.refresh_modal()
	if oddity_adapter != null:
		oddity_adapter.refresh_ui()


func _process(delta: float) -> void:
	if not _artwork_presentations.is_empty():
		_schedule_artwork_presentation()
	_refresh_world_hover_block_state()
	_sync_bgm_slot()
	if voyage.run_state != "running":
		return
	var sim_dt: float = get_effective_sim_dt(delta)
	if _hud != null:
		_hud.advance_structured_warnings(sim_dt)
		_hud.refresh_command_bar()
	if sim_dt <= 0.0:
		_sync_modal_pause_state()
		return
	if _cycle.phase == GameCycle.Phase.NIGHT:
		_portal_overlay.advance(sim_dt)
	if _crew != null:
		_crew.advance(sim_dt)
	if _flood != null:
		_flood.advance(sim_dt)
		if _water_fx != null and is_instance_valid(_water_fx):
			_water_fx.advance(sim_dt)
		if _cycle.phase != GameCycle.Phase.SUMMARY and voyage.tick(water_ratio(), sim_dt):
			_finish("game_over", "capsized")
			return
		_update_warning()
	if _weather != null and _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT:
		_weather.tick(sim_dt)
		if oddity_adapter != null:
			oddity_adapter.tick_night(sim_dt)
		sea_monster_adapter.tick_night(sim_dt)
	if _crew != null:
		_sync_companion_actors()


func _unhandled_input(event: InputEvent) -> void:
	if is_event_modal_open() or _is_crew_dispatch_open():
		if is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if (_cycle == null or _cycle.phase != GameCycle.Phase.DAY or _navigation_blocked
				or _controller == null or _player == null
				or _controller.get_mode() != BuildController.BuildMode.NONE):
			return
		if debug_panel != null and debug_panel.tool != debug_panel.Tool.NONE:
			return
		var target: Vector2i = _controller.pick_target(event.position)
		var path: Array[Vector2i] = CrewNavigator.find_path(
			_grid, _ops, _player.get_grid_cell(), target)
		if path.size() > 1 and _player.set_day_path(path):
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
	if _cycle.phase == GameCycle.Phase.NIGHT and key_event.keycode in [KEY_1, KEY_2]:
		if key_event.keycode == KEY_1:
			on_command_focus_button_pressed()
		else:
			on_command_power_button_pressed()
		if is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()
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
	_sync_night_pressure_context()
	_hud.refresh_special_furniture_buttons()
	# 第 20 棒：新同伴登船后立即刷新「船员派遣」入口可用态（不再受 0 同伴禁用限制）。
	_refresh_day_actions_ui()
	if _crew == null or _crew_layer == null or _grid == null:
		return
	if _companion_actors.has(card_id):
		return
	var state: CrewSystem.CompanionState = _crew.get_companion(card_id)
	if state == null:
		return
	if not restoring:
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
	if not restoring:
		evaluate_hull_tier_progression(true)
		if _cycle != null and _cycle.phase == GameCycle.Phase.DAY:
			_refresh_day_actions_ui()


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
	_layout_bubble_stacks()
	if _hud != null:
		_hud.refresh_crew_strip()


## 靠近重叠且正在显示气泡的同伴，按可见气泡做轻量垂直错位避让。
func _layout_bubble_stacks() -> void:
	var entries: Array[Dictionary] = []
	for card_id: Variant in _companion_actors.keys():
		var actor: CompanionActor = _companion_actors[card_id] as CompanionActor
		if actor == null or not is_instance_valid(actor):
			continue
		actor.set_bubble_stack_level(0)
		if actor.is_bubble_visible():
			entries.append({"actor": actor, "x": actor.position.x, "y": actor.position.y, "level": 0})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["y"]), float(b["y"])):
			return float(a["y"]) < float(b["y"])
		return float(a["x"]) < float(b["x"]))
	for i in entries.size():
		var current: Dictionary = entries[i]
		var level: int = 0
		for j in range(i):
			var other: Dictionary = entries[j]
			if absf(float(other["x"]) - float(current["x"])) < CompanionActor.BUBBLE_WIDTH \
					and absf(float(other["y"]) - float(current["y"])) < float(_grid.cell_size) * 0.8:
				level = maxi(level, int(other["level"]) + 1)
		current["level"] = level
		(current["actor"] as CompanionActor).set_bubble_stack_level(level)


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


## 事件求值上下文：始终携带最新 day / deck_cells / 天气卡带主板 / 船员系统 / 画廊只读快照 / 船体世代 / 航程模式 / 工坊与应急道具状态。
func build_event_context() -> Dictionary:
	var cur_day: int = _cycle.day_index if _cycle != null else 1
	var hull_tier_idx: int = 1
	if _view != null and _view.has_method("get_hull_tier_system"):
		var ht: HullTierSystem = _view.get_hull_tier_system()
		if ht != null:
			hull_tier_idx = maxi(int(ht.unlocked_tier_index), 1)
	var ctx: Dictionary = {
		"day": cur_day,
		"deck_cells": _get_deck_cell_count(),
		"weather": _weather,
		"crew": _crew,
		"phase": _cycle.phase if _cycle != null else GameCycle.Phase.DAY,
		"run_state": voyage.run_state,
		"dawn_handled": _event_system != null and int(_event_system.get("_last_auto_popup_day")) == cur_day,
		"hull_tier": hull_tier_idx,
		"voyage_mode": voyage.voyage_mode if voyage != null else "standard",
		"has_workshop": emergency_items.has_active_workshop() if emergency_items != null else false,
		"emergency_items": emergency_items,
	}
	if _artworks != null:
		ctx["gallery"] = _artworks.get_curation_snapshot()
	return ctx


## 频道 B：玩家点击白昼「舷边候船」入口按钮，打开当日候船名录（不消耗 AP，浏览零副作用）。
func request_dockside_recruitment() -> Dictionary:
	if voyage.run_state != "running" or _event_system == null or _cycle == null:
		return {}
	if _cycle.phase != GameCycle.Phase.DAY or _navigation_blocked:
		return {}
	if is_event_modal_open():
		return {}
	close_crew_dispatch_if_open()
	var card: Dictionary = _event_system.open_dockside_roster(build_event_context())
	_sync_modal_pause_state()
	_refresh_day_actions_ui()
	return card


func get_dockside_status() -> Dictionary:
	if _event_system == null:
		return {}
	return _event_system.get_dockside_status(build_event_context())


func trigger_day_start_event() -> Dictionary:
	if voyage.run_state != "running" or _event_system == null:
		return {}
	var card: Dictionary = _event_system.try_trigger_day_start(build_event_context())
	_sync_modal_pause_state()
	return card


func trigger_salvage_event() -> Dictionary:
	if voyage.run_state != "running" or _event_system == null:
		return {}
	if oddity_adapter != null and is_event_modal_open():
		return {}
	var card: Dictionary = _event_system.trigger_pool(EventCardRegistry.POOL_SALVAGE, build_event_context())
	if not card.is_empty():
		_salvage_context_event_id = StringName(str(card.get("id", "")))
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
	var route_bonus_ap: int = _route.consume_pending_next_day_ap() if _route != null else 0
	_day_ap_max = _compute_day_ap_max() + route_bonus_ap
	_day_ap_remaining = _day_ap_max
	_prayed_today = false
	_refresh_day_actions_ui()


func _refresh_day_actions_ui() -> void:
	if _hud != null:
		var dispatch_available: bool = _crew != null and _crew.get_companion_count() > 0
		var route_open: bool = _route != null and _route.is_offer_open()
		var route_locked: bool = _route != null and _route.is_locked()
		_hud.refresh_day_actions(_day_ap_remaining, _day_ap_max, _prayed_today, is_event_modal_open(), dispatch_available, route_open, route_locked, _build_route_button_tooltip())
		if _event_system != null and _cycle != null and _cycle.phase == GameCycle.Phase.DAY and voyage.run_state == "running":
			var ds: Dictionary = _event_system.get_dockside_status(build_event_context())
			_hud.set_dockside_state(
				int(ds.get("candidate_count", 0)),
				bool(ds.get("has_free_slot", true)),
				bool(ds.get("recruited_today", false)),
				int(ds.get("cols_to_next_slot", 0)),
				bool(ds.get("at_max_slots", false)),
				str(ds.get("recruitment_quotes", ""))
			)
		else:
			_hud.set_dockside_state(0)
	if emergency_bar != null:
		emergency_bar.refresh()
	_refresh_gallery_visit_indicators()


func _setup_guest_chronicle_and_visitors() -> void:
	var eff_path: String = guest_chronicle_path.strip_edges()
	var default_gc: String = GuestChronicleScript.DEFAULT_PATH
	if eff_path == "" or (eff_path == default_gc and (DisplayServer.get_name() == "headless" or get_parent() != get_tree().root)):
		eff_path = "user://_test_isolated/guest_chronicle_%d.json" % get_instance_id()
	guest_chronicle_path = eff_path
	_guest_chronicle = GuestChronicleScript.new(eff_path)
	_guest_chronicle.call("load_store")
	if _event_system != null:
		_event_system.set_guest_chronicle_store(_guest_chronicle)
		_event_system.set_gallery_source(_artworks)
	if _artwork_modal != null:
		_artwork_modal.bind_gallery_visit_host(Callable(self, "_get_gallery_visit_status_for_ui"), Callable(self, "request_gallery_visit_reception"))
	if _artworks != null:
		if not _artworks.spatial_state_changed.is_connected(_refresh_gallery_visit_indicators):
			_artworks.spatial_state_changed.connect(_refresh_gallery_visit_indicators)
		if not _artworks.mounts_changed.is_connected(_refresh_gallery_visit_indicators):
			_artworks.mounts_changed.connect(_refresh_gallery_visit_indicators)
	_refresh_gallery_visit_indicators()


func get_guest_chronicle() -> RefCounted:
	return _guest_chronicle


func get_guest_chronicle_store() -> RefCounted:
	return _guest_chronicle


func _get_gallery_visit_status_for_ui() -> Dictionary:
	return get_gallery_visit_status()


func get_gallery_visit_status() -> Dictionary:
	if _event_system == null:
		return {}
	var ctx: Dictionary = build_event_context()
	ctx["modal_conflict"] = blueprints.visible or (_event_system.is_modal_open()) or _presentation_transition \
		or _navigation_blocked or restoring or _is_guide_open() or voyage.run_state != "running"
	return _event_system.get_gallery_visit_status(ctx)


func can_open_gallery_visit() -> bool:
	return bool(get_gallery_visit_status().get("can_receive", false))


func request_gallery_visit_reception() -> bool:
	if _guest_handoff_lock or restoring or _event_system == null or voyage.run_state != "running":
		return false
	var st: Dictionary = get_gallery_visit_status()
	if not bool(st.get("can_receive", false)):
		if _hud != null and _hud.has_method("show_artwork_toast"):
			_hud.show_artwork_toast(str(st.get("reason_text", "当前不可接待访客")))
		return false
	_guest_handoff_lock = true
	_guest_handoff_serial += 1
	var token: int = _guest_handoff_serial
	if _artwork_modal != null:
		_artwork_modal.close_all()
	close_crew_dispatch_if_open()
	if _world_hover_card != null and _world_hover_card.has_method("hide_card"):
		_world_hover_card.call("hide_card")
	_refresh_world_hover_block_state()
	_sync_modal_pause_state()
	_run_gallery_visit_handoff(token)
	return true


func request_gallery_visit_from_navigation(nav: Node) -> bool:
	if nav != null and nav.has_method("close_overlay"):
		nav.call("close_overlay")
	return request_gallery_visit_reception()


func _run_gallery_visit_handoff(token: int) -> void:
	await get_tree().process_frame
	if token != _guest_handoff_serial or not _guest_handoff_lock:
		_guest_handoff_lock = false
		_sync_modal_pause_state()
		_refresh_gallery_visit_indicators()
		return
	if _event_system != null and _cycle != null and _cycle.phase == GameCycle.Phase.DAY and int(_event_system.get("_last_auto_popup_day")) != _cycle.day_index:
		_event_system.on_day_started(_cycle.day_index)
	var ext_blocked: bool = blueprints.visible or (_event_system == null or _event_system.is_modal_open()) \
		or _navigation_blocked or restoring or _presentation_transition or _is_guide_open() \
		or (_artwork_modal != null and _artwork_modal.is_open()) or voyage.run_state != "running" \
		or _cycle == null or _cycle.phase != GameCycle.Phase.DAY
	var overrides: Dictionary = build_event_context()
	overrides["modal_conflict"] = ext_blocked
	var opened: Dictionary = {}
	if not ext_blocked and _event_system != null and _event_system.can_open_gallery_visit(overrides):
		_clear_salvage_context()
		opened = _event_system.try_open_gallery_visit(overrides)
	_guest_handoff_lock = false
	if not opened.is_empty() and _world_hover_card != null and _world_hover_card.has_method("hide_card"):
		_world_hover_card.call("hide_card")
	_refresh_world_hover_block_state()
	_sync_modal_pause_state()
	_refresh_gallery_visit_indicators()


func _refresh_gallery_visit_indicators() -> void:
	if _event_system == null or _artworks == null:
		return
	var can_visit: bool = false
	var hint: String = ""
	if not _guest_handoff_lock and voyage.run_state == "running":
		var st: Dictionary = get_gallery_visit_status()
		can_visit = bool(st.get("can_receive", false))
		hint = "有客来访，可接待" if can_visit else ""
	if _hud != null and _hud.has_method("set_artwork_visitor_highlight"):
		_hud.call("set_artwork_visitor_highlight", can_visit, hint)
	if _hud != null and _hud.has_method("set_day_visitor_reception_available"):
		var day_entry_ok: bool = can_visit and not _is_crew_dispatch_open() \
			and (_artwork_modal == null or not _artwork_modal.is_open())
		_hud.call("set_day_visitor_reception_available", day_entry_ok)
	if _ledger != null and _ledger.has_method("mark_dirty"):
		_ledger.call("mark_dirty")
	if _artwork_modal != null and _artwork_modal.has_method("refresh_gallery_visit_status"):
		_artwork_modal.call("refresh_gallery_visit_status")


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
	var reward: Dictionary = voyage.climax_reward(_cycle.day_index, not voyage.night_damaged)
	var base := int(reward.get("base", 0))
	var bonus := int(reward.get("bonus", 0))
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
	_day_ap_max = clampi(int(data.get("day_ap_max", _compute_day_ap_max())), 1, _day_action_max_cap + 1)
	_day_ap_remaining = clampi(int(data.get("day_ap_remaining", _day_ap_max)), 0, _day_ap_max)
	_prayed_today = bool(data.get("prayed_today", false))
	if _prayed_today:
		_apply_prayer_buffs()
	_refresh_day_actions_ui()


## BGM 逻辑槽位映射：封面首页（含从封面进入的设置/图鉴）→ 结算（航行结束）→ 白昼/黑夜。
## 局内打开 Esc 航行菜单、设置页、名作图鉴或确认框时保持当前局内槽位，不中断 BGM。
func _bgm_slot_for_current_state() -> StringName:
	if session != null and session.has_method("is_navigation_open") and bool(session.call("is_navigation_open")):
		var nav: Variant = session.get("_navigation")
		if nav != null and nav.has_method("is_cover_context") and bool(nav.call("is_cover_context")):
			return &"title"
	if voyage.run_state != "running":
		return &"victory"
	if _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT:
		return &"night"
	return &"day"


func _sync_bgm_slot() -> void:
	if not is_instance_valid(BgmManager):
		return
	var slot: StringName = _bgm_slot_for_current_state()
	if BgmManager.get_current_slot() != slot:
		BgmManager.play_slot(slot)


func _exit_tree() -> void:
	sea_monster_adapter.dispose()
	if oddity_adapter != null:
		oddity_adapter.dispose()
	if is_instance_valid(BgmManager):
		BgmManager.stop_all()
	_clear_salvage_context()
	_clear_prayer_buffs()
	if EventBus.event_option_resolved.is_connected(_on_event_option_resolved):
		EventBus.event_option_resolved.disconnect(_on_event_option_resolved)
	if _undo_stack != null and _undo_stack.undo_completed.is_connected(_on_undo_completed):
		_undo_stack.undo_completed.disconnect(_on_undo_completed)
	if _artworks != null:
		_artworks.dispose()
		_artworks = null
	_art_bridge = null
	_art_registry = null
	_art_gallery = null
	if EventBus.compartment_topology_changed.is_connected(_on_compartment_topology_changed):
		EventBus.compartment_topology_changed.disconnect(_on_compartment_topology_changed)
	if EventBus.crew_member_selected.is_connected(_on_crew_member_selected):
		EventBus.crew_member_selected.disconnect(_on_crew_member_selected)
	if EventBus.block_selection_changed.is_connected(_on_block_selection_changed):
		EventBus.block_selection_changed.disconnect(_on_block_selection_changed)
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


## 危机候选池可达性锚点：优先取主角当前所在有效格；无效时由 HazardManager 回退默认底层锚点。
func _hazard_access_anchor() -> Vector2i:
	if _player == null:
		return Vector2i(-1, -1)
	return _player.get_grid_cell()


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
	if _player != null and _mode != BuildController.BuildMode.NONE:
		_player.clear_day_path()


func _on_block_selection_changed(_block_id: StringName) -> void:
	_refresh_highlight()


func _on_grid_changed() -> void:
	if _player != null and _cycle != null and _cycle.phase == GameCycle.Phase.DAY:
		_player.settle_for_new_day()
	_refresh_highlight()
	_fit_view()
	if _hazards != null and _ops != null:
		_hazards.set_window_cells(_ops.get_window_cells())
	if _hud != null:
		_hud.refresh_special_furniture_buttons()
	if not restoring and _artworks != null:
		var undo_restore: bool = _undo_stack != null and _undo_stack.is_undo_in_progress()
		_artworks.reconcile_frames(undo_restore)
	if not restoring:
		evaluate_hull_tier_progression(true)
		if _cycle != null and _cycle.phase == GameCycle.Phase.DAY:
			_refresh_day_actions_ui()
	if oddity_adapter != null:
		oddity_adapter.refresh_ui()


func _on_undo_completed(_label: String) -> void:
	if not restoring and _artworks != null:
		_artworks.reconcile_frames(true)
	if _artwork_overlay != null:
		_artwork_overlay.refresh()


func get_artwork_system() -> ArtworkSystem:
	return _artworks


func get_artwork_gallery() -> ArtGalleryStore:
	return _art_gallery


func get_art_gallery() -> ArtGalleryStore:
	return _art_gallery


func get_artwork_registry() -> ArtworkCardRegistry:
	return _art_registry


func get_artwork_overlay() -> ArtworkFrameOverlay:
	return _artwork_overlay


func get_artwork_interaction() -> ArtworkInteraction:
	return _artwork_interaction


func get_artwork_modal() -> ArtworkModal:
	return _artwork_modal


func _is_artwork_interaction_blocked() -> bool:
	return is_event_modal_open() or _navigation_blocked or voyage.run_state != "running" or _command_arm_kind != ""


func _on_artwork_frame_clicked(occupant_id: int) -> void:
	if _artwork_modal == null or is_event_modal_open():
		return
	_artwork_modal.open_frame(occupant_id)


func _on_artwork_gallery_requested() -> void:
	if _artwork_modal == null:
		return
	# 仅运行中且未被导航/模态阻塞时打开；模态开着时被遮住的按钮不响应。
	if voyage.run_state != "running" or _navigation_blocked or is_event_modal_open():
		return
	_artwork_modal.open_gallery()


func _on_artwork_acquired(artwork_id: StringName, first_global: bool) -> void:
	if restoring:
		return
	var show_wonder: bool = preload("res://scenes/artwork_wonder_modal.gd").should_show(AudioManager.artwork_showcase_mode, first_global)
	_artwork_presentations.append({"id": artwork_id, "kind": "wonder" if show_wonder else "toast", "first_global": first_global})
	for reward_id: StringName in _art_gallery.consume_pending_completion_rewards():
		var show_reward: bool = preload("res://scenes/artwork_wonder_modal.gd").should_show(AudioManager.artwork_showcase_mode, true)
		_artwork_presentations.append({"id": reward_id, "kind": "wonder" if show_reward else "toast", "first_global": true})
	_schedule_artwork_presentation()


func _on_artwork_modal_closed() -> void:
	_flush_hull_upgrade_modal_if_idle()
	_sync_modal_pause_state()
	_refresh_day_actions_ui()
	_schedule_artwork_presentation()


func _on_blueprints_changed() -> void:
	if oddity_adapter != null:
		oddity_adapter.refresh_ui()
	if blueprints != null and not blueprints.visible:
		_flush_hull_upgrade_modal_if_idle()
	_sync_modal_pause_state()
	_refresh_day_actions_ui()
	_schedule_artwork_presentation()


func _can_present_wonder() -> bool:
	if voyage.run_state != "running" or _navigation_blocked:
		return false
	if _artwork_modal == null or _artwork_modal.is_open():
		return false
	if blueprints.visible or (_event_system != null and _event_system.is_modal_open()) \
			or _is_guide_open() or _is_crew_dispatch_open() or _is_route_modal_open() or _guest_handoff_lock \
			or (hull_upgrade_modal != null and hull_upgrade_modal.is_open()) \
			or (workshop_modal != null and workshop_modal.is_open()):
		return false
	return true


## 奇观演出队列：Toast 立即弹出（非模态、不打断）；奇观仅在无其他阻塞时经 call_deferred 延后一帧打开，
## 避免事件结算同帧的 Esc 同时关掉事件卡与新开的奇观弹窗。
func _schedule_artwork_presentation() -> void:
	if restoring or _hud == null or _artwork_modal == null:
		return
	while not _artwork_presentations.is_empty() and str(_artwork_presentations[0].get("kind", "")) == "toast":
		var toast_entry: Dictionary = _artwork_presentations.pop_front()
		var card: Dictionary = _art_registry.get_card(StringName(str(toast_entry.get("id", ""))))
		var title: String = str(card.get("title", ""))
		if title == "":
			title = str(toast_entry.get("id", ""))
		if _art_registry.is_hidden_completion_reward(StringName(str(toast_entry.get("id", "")))):
			_hud.show_artwork_toast("名作《%s》已收入画廊" % title)
		else:
			_hud.show_artwork_toast("打捞到名作《%s》，可在白昼挂入舱内装饰框" % title)
	if _artwork_presentations.is_empty():
		if _presentation_transition:
			_presentation_transition = false
			_presentation_scheduled = false
			_sync_modal_pause_state()
		return
	if _presentation_scheduled or _presentation_transition:
		return
	if not _can_present_wonder():
		return
	_presentation_scheduled = true
	_presentation_transition = true
	_sync_modal_pause_state()
	call_deferred("_deferred_present_wonder")


func _deferred_present_wonder() -> void:
	_presentation_scheduled = false
	if _artwork_presentations.is_empty() or str(_artwork_presentations[0].get("kind", "")) != "wonder" \
			or not _can_present_wonder():
		if _presentation_transition:
			_presentation_transition = false
			_sync_modal_pause_state()
			_schedule_artwork_presentation()
		return
	var entry: Dictionary = _artwork_presentations.pop_front()
	var art_id: StringName = StringName(str(entry.get("id", "")))
	_presentation_transition = false
	if not _artwork_modal.open_wonder(art_id, bool(entry.get("first_global", true))):
		_sync_modal_pause_state()
		_schedule_artwork_presentation()
		return
	_sync_modal_pause_state()


func get_artwork_bridge() -> ArtworkModifierBridge:
	return _art_bridge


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
		_set_exterior_slot_highlight([])
		return
	var cells: Array[Vector2i] = []
	match _controller.get_mode():
		BuildController.BuildMode.EXPAND_DECK:
			cells = _ops.get_expandable_cells()
		BuildController.BuildMode.BUILD_LADDER:
			cells = _ops.get_buildable_ladder_cells()
		BuildController.BuildMode.BUILD_UPPER:
			cells = _ops.get_buildable_upper_cells()
		BuildController.BuildMode.BUILD_PLATFORM:
			cells = _ops.get_buildable_platform_cells()
		BuildController.BuildMode.CANTILEVER:
			cells = _ops.get_buildable_cantilever_cells()
		_:
			cells = []
	_view.set_highlight_cells(cells)
	# 选中含外部摆放域（external_mount / roof / cantilever）的卡带进入放置预览时，高亮全部合法空槽位。
	var slot_cells: Array[Vector2i] = []
	if _controller.get_mode() == BuildController.BuildMode.FURNITURE:
		var card: BlockDefinition = _controller.definition_for(_controller.get_selected_id())
		if card != null and BuildController.card_has_exterior_zone(card):
			slot_cells = _controller.get_legal_exterior_slot_cells(card)
	_set_exterior_slot_highlight(slot_cells)


func _set_exterior_slot_highlight(cells: Array[Vector2i]) -> void:
	if _exterior_slots != null and is_instance_valid(_exterior_slots) and _exterior_slots.has_method("set_cells"):
		_exterior_slots.call("set_cells", cells)


## 当前室外合法空槽位高亮（自检用）。
func get_exterior_slot_highlight_cells() -> Array[Vector2i]:
	if _exterior_slots != null and is_instance_valid(_exterior_slots) and _exterior_slots.has_method("get_cells"):
		var raw: Variant = _exterior_slots.call("get_cells")
		if raw is Array:
			var typed: Array[Vector2i] = []
			for cell: Variant in raw as Array:
				typed.append(cell as Vector2i)
			return typed
	return []


func refill_ap() -> void:
	_day_ap_remaining = _day_ap_max
	_refresh_day_actions_ui()


func set_night_paused(value: bool) -> void:
	var was_paused := night_paused
	var target_paused := value and _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT and voyage.run_state == "running"
	if was_paused and not target_paused and _crew != null and _cycle != null and _cycle.phase == GameCycle.Phase.NIGHT:
		var st: Dictionary = _crew.get_emergency_command_status()
		var draft_dict: Dictionary = st.get("draft", {}) as Dictionary
		if not draft_dict.is_empty():
			var res := _crew.commit_emergency_command_draft()
			_command_draft_summary = ""
			if bool(res.get("ok", false)):
				_command_arm_kind = ""
				_hud.show_command_feedback(str(res.get("message", "应急指挥已生效")), true)
			else:
				_crew.cancel_emergency_command_draft()
				_hud.show_command_feedback(str(res.get("message", "暂存指挥未能提交")), false)
	night_paused = target_paused
	_sync_modal_pause_state()
	if _hud != null:
		_hud.refresh_command_bar()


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


# —— 第 24a 棒：白昼航线抉择 ——

func get_route_system():
	return _route


func get_route_modal():
	return _route_modal


func _build_route_button_tooltip() -> String:
	if _route == null:
		return ""
	if _route.is_locked():
		var rcard_l: Dictionary = _route.get_offer_route_card()
		var wcard_l: Dictionary = _route.get_offer_weather_card(_weather)
		var reward_txt_l: String = _route.get_offer_reward_text()
		if reward_txt_l == "":
			reward_txt_l = str(rcard_l.get("reward_text", ""))
		return "锁定航线：%s → %s\n黎明赏格：%s" % [str(rcard_l.get("name", "")), str(wcard_l.get("name", "")), reward_txt_l]
	if _route.is_offer_open():
		return "查看今日航线抉择：可保持稳妥航道，或改走险道捷径换取黎明赏格。"
	return "今日没有可选的航线"


func build_route_modal_view() -> Dictionary:
	var view: Dictionary = {}
	if _weather != null:
		var cur_cards: Array[Dictionary] = _weather.get_forecast_effective_cards()
		if not cur_cards.is_empty():
			view["current_weather_name"] = str(cur_cards[0].get("name", ""))
			view["current_weather_description"] = str(cur_cards[0].get("description", ""))
	if _route != null:
		var rcard: Dictionary = _route.get_offer_route_card()
		var wcard: Dictionary = _route.get_offer_weather_card(_weather)
		view["route_name"] = str(rcard.get("name", ""))
		view["route_subtitle"] = str(rcard.get("subtitle", ""))
		var scaled_reward_text: String = _route.get_offer_reward_text()
		if scaled_reward_text == "":
			scaled_reward_text = str(rcard.get("reward_text", ""))
		view["reward_text"] = scaled_reward_text
		view["weather_name"] = str(wcard.get("name", ""))
		view["weather_short_tag"] = str(wcard.get("short_tag", ""))
		view["weather_description"] = str(wcard.get("description", ""))
		if sea_monster_adapter.can_preview_risky():
			view["route_subtitle"] += " · 海怪预警"
	return view


func _on_route_choice_requested() -> void:
	if voyage.run_state != "running" or _cycle == null or _cycle.phase != GameCycle.Phase.DAY:
		return
	if _route == null or _route_modal == null:
		return
	if is_event_modal_open() and not _is_route_modal_open():
		return
	if _is_crew_dispatch_open():
		_hud.close_crew_dispatch()
	if not _route.is_offer_open():
		if _hud != null:
			_hud.show_day_action_feedback("今日没有可选的航线", false)
		return
	_route_modal.open_modal(build_route_modal_view(), _route.is_locked())
	_sync_modal_pause_state()
	_refresh_world_hover_block_state()
	_refresh_day_actions_ui()


func _on_route_safe_selected() -> void:
	if _route != null:
		_route.choose_safe()
	_sync_modal_pause_state()
	_refresh_world_hover_block_state()
	_refresh_day_actions_ui()


func _on_route_risky_selected() -> void:
	confirm_route_risky()


func _on_route_modal_closed() -> void:
	_flush_hull_upgrade_modal_if_idle()
	_sync_modal_pause_state()
	_refresh_world_hover_block_state()
	_refresh_day_actions_ui()


## 玩家确认险道捷径：立刻改写今晚海况并锁定当日航线，不可撤回或重随。
func confirm_route_risky() -> bool:
	if voyage.run_state != "running" or _cycle == null or _cycle.phase != GameCycle.Phase.DAY:
		return false
	if _route == null or _weather == null or not _route.can_lock_risky():
		return false
	var offer: Dictionary = _route.get_offer()
	var target_id: StringName = StringName(str(offer.get("target_weather_id", "")))
	var registry: WeatherCardRegistry = _weather.get_registry()
	if registry == null or not registry.has_card(target_id):
		return false
	_weather.override_forecast(target_id)
	if _weather.get_forecast_card_id() != target_id:
		return false
	if not _route.lock_risky():
		return false
	var rcard: Dictionary = _route.get_offer_route_card()
	var wcard: Dictionary = _route.get_offer_weather_card(_weather)
	if _route_modal != null:
		_route_modal.close_modal()
	if _hud != null:
		_hud.show_day_action_feedback("已选择险道捷径：%s · 今晚海况改写为「%s」" % [str(rcard.get("name", "")), str(wcard.get("name", ""))], true)
	if _ledger != null and _ledger.has_method("mark_dirty"):
		_ledger.call("mark_dirty")
	_sync_modal_pause_state()
	_refresh_world_hover_block_state()
	_refresh_day_actions_ui()
	return true


## 黎明存活兑现：仅在 NIGHT -> SUMMARY 且航程仍处于存活运行态（未沉船、未放弃、非跳夜）时发放一次。
func _apply_route_dawn_reward() -> void:
	if _route == null or _cycle == null or voyage == null:
		return
	var alive: bool = voyage.run_state == "running" and not _cycle.was_night_skipped
	var reward: Dictionary = _route.claim_dawn_reward(alive, _cycle.was_night_skipped)
	if reward.is_empty():
		return
	var reward_type: String = str(reward.get("type", ""))
	var amount: int = maxi(int(reward.get("amount", 0)), 0)
	if amount <= 0:
		return
	var toast: String = ""
	var applied: bool = false
	match reward_type:
		"add_scrap":
			if _economy != null:
				_economy.add_scrap(amount, &"route")
				applied = true
				toast = "险道赏格发放：固定 +%d 废料" % amount
		"artwork_pity_boost":
			if _artworks != null and _artworks.has_method("add_salvage_pity"):
				_artworks.add_salvage_pity(amount)
				applied = true
				toast = "险道赏格发放：明日名作保底进度 +%d" % amount
		"repair_hull":
			if _hazards != null:
				_hazards.modify_hull(amount, &"route")
				applied = true
				toast = "险道赏格发放：船体耐久 +%d" % amount
		"next_day_bonus_ap":
			_route.add_pending_next_day_ap(amount)
			applied = true
			toast = "险道赏格发放：次日白昼行动点 +%d" % amount
	if applied and _hud != null and toast != "":
		_hud.show_day_action_feedback(toast, true)
	if _ledger != null and _ledger.has_method("mark_dirty"):
		_ledger.call("mark_dirty")


func export_state() -> Dictionary:
	var weather := _weather.export_state()
	var events := _event_system.export_state()
	weather.run_seed = str(weather.run_seed)
	events.run_seed = str(events.run_seed)
	weather.rng_state = str(weather.rng_state)
	var state := {"version": 1, "run_seed": str(run_seed), "difficulty_id": voyage.difficulty_id,
		"voyage": voyage.export_state(), "ship": _undo_stack.capture_snapshot("debug"), "cycle": _cycle.serialize(),
		"permanent_run_exclusive_locks": _grid.permanent_run_exclusive_locks.duplicate(),
		"report": _hud.export_report(), "crew": _crew.export_state(), "weather": weather, "events": events,
		"actions": export_day_actions_state(), "hazards": _hazards.export_state(), "player": _player.export_state(),
		"start_hull": _night_start_hull, "surged": _flood.export_surged_windows(),
		"night_stats": feedback.export_stats(), "night_speed": night_speed_mult,
		"paused": night_paused, "next_weather": String(next_weather),
		"day_dispatch": _dispatch.export_state() if _dispatch != null else {},
		"emergency_command": _crew.export_emergency_command_state() if _crew != null else {},
		"route": _route.export_state() if _route != null else {},
		"artworks": _artworks.export_state() if _artworks != null else {},
		"hull_tier_state": _view.hull_tiers.export_state() if _view != null and _view.hull_tiers != null else {},
		"emergency_items_state": emergency_items.export_state() if emergency_items != null else {}}
	if oddity_adapter != null:
		state[OddityContraptionAdapter.SAVE_KEY] = oddity_adapter.export_state()
	if sea_monster_adapter.should_export():
		state[SeaMonsterAdapter.SAVE_KEY] = sea_monster_adapter.export_state()
	return state


func import_state(data: Dictionary) -> bool:
	if _is_crew_dispatch_open():
		_hud.close_crew_dispatch()
	if _is_route_modal_open():
		_route_modal.close_modal()
	if is_event_modal_open() or data.get("version") != 1:
		return false
	for key: String in ["ship", "cycle", "crew", "weather", "events", "actions", "hazards", "player"]:
		if not data.get(key) is Dictionary or data[key].is_empty():
			return false
	if not data.has_all(["report", "surged", "start_hull", "next_weather", "paused"]):
		return false
	if not data.ship.has_all(["grid", "deck_ops", "economy", "flood"]) or not data.cycle.has_all(["phase", "day_index"]):
		return false
	if not preload("res://core/save_manager.gd").valid_exclusive_locks(data.get("permanent_run_exclusive_locks", {})):
		return false
	var voyage_data: Variant = data.get("voyage", {})
	var fallback_difficulty: String = "normal"
	if voyage_data is Dictionary:
		fallback_difficulty = str((voyage_data as Dictionary).get("difficulty_id", "normal"))
	var loaded_difficulty: String = Difficulty.normalize_id(
		str(data.get("difficulty_id", fallback_difficulty)))
	voyage.set_difficulty(loaded_difficulty)
	if _ops != null and _ops.physics != null:
		_ops.physics.set_sink_pressure_mult(Difficulty.mult(loaded_difficulty, "sink_pressure_mult"))
	# 直接还原各子系统，避免广播阶段切换导致重抽、黎明扣血或重复发奖。
	if _onboarding_hints != null and _onboarding_hints.has_method("disable_for_loaded_save"):
		_onboarding_hints.call("disable_for_loaded_save")
	_hazards.clear_all_hazards()
	_player.set_active(false)
	restoring = true
	if not _undo_stack.restore_snapshot(data.ship) or not _cycle.deserialize(data.cycle):
		restoring = false
		return false
	# 旧档外挂件可能仍挂在旧版船舷格：读取后自动对齐到新的舷侧挂槽。
	if _ops.reconcile_external_mounts() > 0:
		_view.sync_block_visual_positions()
		_view.refresh_cells()
	_grid.permanent_run_exclusive_locks = data.get("permanent_run_exclusive_locks", {}).duplicate()
	if not data.ship.grid.has("edges"):
		data = data.duplicate(true)
		preload("res://core/legacy_cabin_layout.gd").migrate_actors(data, _grid, _ops, _player)
	_portal_overlay.clear_flashes()
	voyage.import_state(data.get("voyage", {}))
	voyage.set_difficulty(loaded_difficulty)
	run_seed = int(data.get("run_seed", data.events.get("run_seed", run_seed)))
	if not data.has("voyage"):
		voyage.survived_days = _cycle.day_index - 1 + int(_cycle.phase == GameCycle.Phase.SUMMARY)
		voyage.night_damaged = int(data.start_hull) > int(data.hazards.hull)
	_set_frozen(false)
	_undo_stack.clear()
	_controller.set_phase(_cycle.phase)
	_view.set_phase(_cycle.phase)
	_hud.sync_build_mode(_controller.get_mode())
	_flood.restore_phase(_cycle.phase, data.surged)
	for actor: CompanionActor in _companion_actors.values():
		actor.queue_free()
	_companion_actors.clear()
	# 读档恢复活动危机：破洞只重新登记漏点，绝不重放"生成瞬时涌水"（防止读档凭空加水）。
	_flood.set_leak_spawn_surge_suppressed(true)
	_hazards.import_state(data.hazards, int(data.ship.deck_ops.get("flush_hull_version", 0)) < FlushHullLayout.VERSION)
	_flood.set_leak_spawn_surge_suppressed(false)
	_crew.set_phase(_cycle.phase)
	_event_system.import_state(data.events)
	var crew_import_data: Dictionary = (data.crew as Dictionary).duplicate(true)
	if data.has("emergency_command") and data.get("emergency_command") is Dictionary and not (data.get("emergency_command") as Dictionary).is_empty():
		crew_import_data["emergency_command"] = data.get("emergency_command")
	_crew.import_state(crew_import_data)
	_command_arm_kind = ""
	var cmd_st_after: Dictionary = _crew.get_emergency_command_status()
	var imported_draft: Dictionary = cmd_st_after.get("draft", {}) as Dictionary
	_command_draft_summary = ("预计调动 %d 人" % int(imported_draft.get("estimated_count", 0))) if not imported_draft.is_empty() else ""
	# 第 20 棒：读档恢复当日派遣审计记录（不重发收益；旧档缺失 day_dispatch 时无效果）。
	if _dispatch != null:
		_dispatch.set_run_seed(run_seed)
		_dispatch.begin_day(_cycle.day_index)
		var dd_var: Variant = data.get("day_dispatch", {})
		_dispatch.import_state(dd_var as Dictionary if dd_var is Dictionary else {})
	if _cycle.phase == GameCycle.Phase.DAY:
		_player.set_active(false)
		_player.set_day_controllable(true)
	elif _cycle.phase == GameCycle.Phase.NIGHT:
		_player.set_day_controllable(false)
		_player.set_active(true)
	else:
		_player.set_active(false)
		_player.set_day_controllable(false)
	_player.import_state(data.player)
	if not data.ship.grid.has("platform_edges") and not _player.is_moving():
		_player.settle_for_new_day()
	_hud.refresh_crew_strip()
	if _hud.has_method("mark_dispatch_hint_done"):
		_hud.call("mark_dispatch_hint_done", _crew.get_companion_count() > 0)
	refresh_roster()
	_sync_night_pressure_context()
	_sync_voyage()
	_hud.refresh_loaded_phase(data.report)
	_weather.set_voyage_context(voyage.voyage_mode, voyage.target(), voyage.interval(), voyage.difficulty_id, true)
	_weather.import_state(data.weather)
	if _route == null:
		_route = RouteSystemScript.new()
		_route.load_from_file()
	var route_saved: Variant = data.get("route", null)
	if route_saved is Dictionary and not (route_saved as Dictionary).is_empty():
		_route.import_state(route_saved as Dictionary, run_seed)
	else:
		_route.reset_state()
		if _cycle.phase == GameCycle.Phase.DAY:
			_route.begin_day(run_seed, _cycle.day_index, _weather, voyage.voyage_mode, voyage.target())
	_night_start_hull = int(data.start_hull)
	next_weather = StringName(data.next_weather)
	import_day_actions_state(data.actions)
	_apply_difficulty_runtime()
	_clear_salvage_context()
	if _artworks != null:
		var art_data: Variant = data.get("artworks", {})
		_artworks.import_state(art_data as Dictionary if art_data is Dictionary else {}, run_seed)
	if hull_upgrade_modal != null:
		hull_upgrade_modal.clear_queue()
	if _view != null and _view.hull_tiers != null:
		var crew_count_loaded: int = (_crew.get_companion_count() + 1) if _crew != null else 1
		_view.hull_tiers.import_state(data.get("hull_tier_state", null), _grid, crew_count_loaded)
		_hud.refresh_special_furniture_buttons()
		_view.refresh_hull_tier(false, true)
	if emergency_items != null:
		emergency_items.import_state(data.get("emergency_items_state", null))
	_refresh_workshop_entry()
	if emergency_bar != null:
		emergency_bar.set_phase(_cycle.phase)
	if _ledger != null and _ledger.has_method("sync_hull_tier_button"):
		_ledger.call("sync_hull_tier_button")
	feedback.restore_stats(data.get("night_stats", {}))
	night_speed_mult = 2.0 if _cycle.phase == GameCycle.Phase.NIGHT and data.get("night_speed") == 2.0 else 1.0
	set_night_paused(data.paused)
	_hud.refresh_now(_hazards.get_hull(), _hazards.get_hull_max(), _economy.get_scrap(), _economy.get_spirit_jade())
	_camera.snap_to_target()
	sea.sync_state()
	if _water_fx != null and is_instance_valid(_water_fx):
		_water_fx.sync_now()
	_refresh_highlight()
	restoring = false
	if oddity_adapter != null:
		oddity_adapter.import_state(data.get(OddityContraptionAdapter.SAVE_KEY, {}))
	sea_monster_adapter.import_state(data.get(SeaMonsterAdapter.SAVE_KEY, {}))
	_refresh_gallery_visit_indicators()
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
	_hazards.set_finale_or_endless_cap_active(voyage.finale(day) or (voyage.voyage_mode == "endless" and day > voyage.target()))
	_hazard_jade_reward_cfg.day_interval = voyage.interval()
	_weather.configure_jade_reward(_hazard_jade_reward_cfg)
	_weather.set_voyage_context(voyage.voyage_mode, voyage.target(), voyage.interval(), voyage.difficulty_id, true)
	_hud.peak_night = voyage.climax(day)
	_hud.voyage_title = ""
	if voyage.finale(day):
		var cfg: Dictionary = voyage.config.endgame_night
		_hud.voyage_title = cfg.night_title if night else cfg.forecast_title
	_hazards.remove_stat_modifiers_by_source(&"voyage")
	_hazards.remove_stat_modifiers_by_source(&"voyage_endgame")
	# 终局大异变夜（标准 D9）与无尽复合高峰夜额外一档压迫：常规刷洞 ×1.20 且并发上限临时 +1，离夜随本函数自动清零。
	if night:
		var base_rate: float = voyage.pressure(day)
		# MULT 接收相对增量。普通夜不注册空修饰器。
		if not is_equal_approx(base_rate, 1.0):
			_hazards.set_stat_modifier(&"voyage", &"spawn_rate_multiplier", ModifierStack.Op.MULT, base_rate - 1.0)
		if voyage.is_endgame_pressure_night(day):
			# 独立来源：保持 voyage 源相对倍率语义不变，叠加相对 base_rate 的 ×1.20 增量（1.4→1.68）。
			var extra_bonus: float = base_rate * maxf(voyage.endgame_spawn_mult() - 1.0, 0.0)
			if extra_bonus > 0.0:
				_hazards.set_stat_modifier(&"voyage_endgame", &"spawn_rate_multiplier", ModifierStack.Op.MULT, extra_bonus)
			var extra_cap: int = voyage.endgame_extra_concurrent()
			if extra_cap > 0:
				_hazards.set_stat_modifier(&"voyage_endgame", &"max_concurrent_hazards", ModifierStack.Op.ADD, float(extra_cap))
	_sync_pump_group_context()


func _finish(state: String, reason: String) -> void:
	_command_arm_kind = ""
	_command_draft_summary = ""
	if _crew != null:
		_crew.clear_emergency_commands()
	voyage.run_state = state
	voyage.end_reason = reason
	_sync_sea_fog_visual()
	_set_frozen(true)


func _set_frozen(frozen: bool) -> void:
	if frozen:
		sea_monster_adapter.on_night_end()
	if frozen and oddity_adapter != null:
		oddity_adapter.clear_sources()
	_hazards.voyage_frozen = frozen
	_flood.voyage_frozen = frozen
	_event_system.voyage_frozen = frozen
	_hud.voyage_frozen = frozen
	_sync_navigation_process()
	# 第 19 棒：冻结会停用本节点 _process()，必须同步主动切换 BGM 槽位，否则终局永远停在 night 槽。
	_sync_bgm_slot()
	if frozen:
		_sync_modal_pause_state()
		_cycle.stop()
		if debug_panel != null:
			debug_panel.hide()
		voyage_ui.show_result(self)
	else:
		voyage_ui.curtain.hide()
	_refresh_world_hover_block_state()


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
	_sync_bgm_slot()
	if blocked:
		voyage_ui.curtain.hide()
	elif voyage.run_state != "running":
		voyage_ui.show_result(self)


func _sync_navigation_process() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED if _navigation_blocked or voyage.run_state != "running" else Node.PROCESS_MODE_INHERIT


func cancel_active_tool() -> bool:
	if cancel_command_selection():
		return true
	# 第 20 棒：Esc 优先收起白昼派遣条，不穿透打开导航菜单。
	if close_crew_dispatch_if_open():
		return true
	if debug_panel != null and debug_panel.tool != debug_panel.Tool.NONE:
		debug_panel.toggle_tool(debug_panel.Tool.NONE)
		return true
	if _controller.get_mode() == BuildController.BuildMode.NONE:
		return false
	# 第 19 棒：[M] 搬移态按 Esc 优先取消拿起（退回 MOVE_PICK），再按一次才退出搬移工具。
	if _controller.get_mode() == BuildController.BuildMode.MOVE:
		if _controller.is_move_placing():
			_controller.cancel_move_preview()
			return true
		if _controller.get_move_state() == BuildController.MoveState.MOVE_PICK:
			_controller.cancel_tool()
			return true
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


# —————————————————————— 第 21b 棒：可暂停应急指挥公开接口 ——————————————————————

func get_emergency_command_status() -> Dictionary:
	return _crew.get_emergency_command_status() if _crew != null else {}


func get_emergency_command_members() -> Array[String]:
	return _crew.get_emergency_command_members() if _crew != null else []


func preview_emergency_command(kind: String, target: Variant = null) -> Dictionary:
	return _crew.preview_emergency_command(kind, target) if _crew != null else {"ok": false, "estimated_count": 0}


func export_emergency_command_state() -> Dictionary:
	return _crew.export_emergency_command_state() if _crew != null else {}


func import_emergency_command_state(data: Dictionary) -> void:
	if _crew != null:
		_crew.import_emergency_command_state(data)


func request_emergency_command(kind: String, target: Variant = null) -> Dictionary:
	if _cycle == null or _cycle.phase != GameCycle.Phase.NIGHT or voyage.run_state != "running":
		var rej := {"ok": false, "committed": false, "staged": false, "message": "应急指挥只能在夜间航程进行中下达"}
		if _hud != null:
			_hud.show_command_feedback(str(rej["message"]), false)
		return rej
	if is_event_modal_open() or _navigation_blocked:
		var rej_modal := {"ok": false, "committed": false, "staged": false, "message": "请先关闭当前弹窗或菜单再下达应急指挥"}
		_hud.show_command_feedback(str(rej_modal["message"]), false)
		return rej_modal
	var is_paused_cmd := night_paused
	var res := _crew.submit_emergency_command(kind, target, is_paused_cmd)
	if bool(res.get("ok", false)):
		if is_paused_cmd:
			_command_draft_summary = "预计调动 %d 人" % int(res.get("estimated_count", 0))
		else:
			_command_arm_kind = ""
			_command_draft_summary = ""
	_hud.show_command_feedback(str(res.get("message", "")), bool(res.get("ok", false)))
	_hud.refresh_command_bar()
	return res


func issue_emergency_command(kind: String, target: Variant = null) -> Dictionary:
	return request_emergency_command(kind, target)


func arm_emergency_command(kind: String = "focus") -> bool:
	var k := kind.strip_edges().to_lower()
	if k in ["focus_rescue", "rescue"]:
		k = "focus"
	if k != "focus":
		var direct := request_emergency_command(kind)
		return bool(direct.get("ok", false))
	if _cycle == null or _cycle.phase != GameCycle.Phase.NIGHT or voyage.run_state != "running":
		_hud.show_command_feedback("重点抢险只能在夜间选舱下达", false)
		return false
	if _command_arm_kind == "focus":
		cancel_command_selection()
		return false
	_command_arm_kind = "focus"
	_crew.cancel_emergency_command_draft()
	_command_draft_summary = ""
	_controller.cancel_tool()
	_hud.show_command_feedback("点击舱室格或舷窗选择抢险目标；右键或 Esc 取消选舱", true)
	_hud.refresh_command_bar()
	return true


func cancel_command_selection() -> bool:
	var has_draft := false
	if _crew != null:
		has_draft = not ((_crew.get_emergency_command_status().get("draft", {}) as Dictionary).is_empty())
	if _command_arm_kind == "" and not has_draft:
		return false
	_command_arm_kind = ""
	_command_draft_summary = ""
	if _crew != null:
		_crew.cancel_emergency_command_draft()
	_hud.show_command_feedback("已取消应急选舱/草案", true, 2.5)
	_hud.refresh_command_bar()
	return true


func on_command_focus_button_pressed() -> void:
	arm_emergency_command("focus")


func on_command_power_button_pressed() -> void:
	request_emergency_command("power", null)


func confirm_command_target(target: Variant) -> Dictionary:
	if target is Dictionary:
		return request_emergency_command("focus", target)
	var cell := Vector2i(int(target.x), int(target.y)) if target is Vector2i else Vector2i(-1, -1)
	if target is Array and (target as Array).size() >= 2:
		cell = Vector2i(int(target[0]), int(target[1]))
	if _flood == null or cell.x < 0 or _grid == null or not _grid.is_in_bounds(cell):
		var bad := {"ok": false, "message": "该位置不在船体分舱内，未消耗次数"}
		_hud.show_command_feedback(str(bad["message"]), false)
		return bad
	var comp := _flood.resolve_compartment_for_cell(cell)
	if comp == null:
		var bad_comp := {"ok": false, "message": "该位置没有关联水密分舱，未消耗次数"}
		_hud.show_command_feedback(str(bad_comp["message"]), false)
		return bad_comp
	return request_emergency_command("focus", {"compartment_id": comp.id, "cell": cell})


func select_command_target_at_screen(screen_point: Vector2) -> Dictionary:
	if _controller == null:
		return {"ok": false, "message": "建造拾取器未就绪"}
	var cell: Vector2i = _controller.pick_target(screen_point)
	return confirm_command_target(cell)


func get_command_highlight_info() -> Dictionary:
	return _crew.get_command_highlight_info() if _crew != null else {}


func get_sea_command_overlay() -> Node2D:
	return _sea_command_overlay


func is_command_selection_armed() -> bool:
	return _command_arm_kind != ""


## 鼠标位置是否落在可见 HUD/模态 GUI 控件（MOUSE_FILTER_STOP）上；武装选舱不得吞掉按钮点击。
func is_screen_point_over_gui(screen_point: Vector2) -> bool:
	if _hud != null and is_instance_valid(_hud) and _contains_gui_stop_at(_hud, screen_point):
		return true
	var hovered := get_viewport().gui_get_hovered_control() if is_inside_tree() and get_viewport() != null else null
	if hovered != null and is_instance_valid(hovered) and hovered.is_visible_in_tree() and hovered.mouse_filter == Control.MOUSE_FILTER_STOP:
		if hovered.get_global_rect().has_point(screen_point):
			return true
	return false


func _contains_gui_stop_at(node: Node, screen_point: Vector2) -> bool:
	if node is Control:
		var c := node as Control
		if not c.is_visible_in_tree():
			return false
		if c.mouse_filter == Control.MOUSE_FILTER_STOP and c.get_global_rect().has_point(screen_point):
			return true
	for child: Node in node.get_children():
		if _contains_gui_stop_at(child, screen_point):
			return true
	return false


func _handle_command_input(event: InputEvent) -> bool:
	if _cycle == null or _cycle.phase != GameCycle.Phase.NIGHT or voyage.run_state != "running":
		return false
	if is_event_modal_open() or _navigation_blocked:
		return false
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo or ke.ctrl_pressed or ke.meta_pressed or ke.alt_pressed:
			return false
		if ke.keycode == KEY_1:
			on_command_focus_button_pressed()
			return true
		if ke.keycode == KEY_2:
			on_command_power_button_pressed()
			return true
		if ke.keycode == KEY_ESCAPE and (_command_arm_kind != "" or not (get_emergency_command_status().get("draft", {}) as Dictionary).is_empty()):
			cancel_active_tool()
			return true
		return false
	if _command_arm_kind == "" or not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return false
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		cancel_active_tool()
		return true
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if is_screen_point_over_gui(mb.position):
			return false
		select_command_target_at_screen(mb.position)
		return true
	return false
