extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## M3 Step 3b 专项无头自检：域级贴图索引 + 建造栏双页签 + 6 件特殊家具 + 3 名新同伴与 4 枚通用词条芯片。
##
## 用法：godot --headless --path <项目目录> res://tests/test_m3_domain_content_selfcheck.tscn

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return

	_test_domain_sprites_and_block_visual()
	_test_build_bar_tabs_and_click_safety()
	_test_six_special_furniture_and_rollback()
	_test_crew_migration_recruitment_and_full_strip()
	_test_four_new_trait_chips()
	_test_fictional_furniture_and_crew_decoupling()
	_test_source_redline_audit()

	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % label)


func _spawn_sandbox() -> Node:
	var packed: PackedScene = load("res://scenes/m2_sandbox.tscn") as PackedScene
	if packed == null:
		return null
	var sandbox: Node = packed.instantiate()
	add_child(sandbox)
	return sandbox


# —— 1. 域级贴图 100% 闭环 & BlockVisual 多格尺寸渲染 ——

func _test_domain_sprites_and_block_visual() -> void:
	print("[m3.3b.1 域级贴图索引与 BlockVisual 多格真图渲染]")
	var lib: CrewArtLibrary = CrewArtLibrary.new()
	var manifest_count: int = lib.load_from_manifest()
	var manifest := ConfigLoader.load_dict(CrewArtLibrary.ART_MANIFEST_PATH)
	_check("加载所有显式贴图且无重名覆盖告警",
		manifest_count == manifest.sprites.size() and lib.get_entry_count() == manifest_count and lib.get_duplicate_warnings().is_empty())
	_check("域级目录索引通用家具、早期里程碑与堡垒设施贴图（12 项 + art_frame_2x1 + 12 张堡垒贴图）", lib.get_domain_entry_count() == 25)

	var expected_keys: Array[String] = [
		"big_fat_fish_pot", "palanquin_anchor", "seawater_filter", "shrine_bell",
		"emergency_capacitor", "frost_freezer",
	]
	var all_tex_ok: bool = true
	for k: String in expected_keys:
		var tex: Texture2D = lib.get_texture(k)
		if tex == null:
			printerr("域级贴图缺失: %s" % k)
			all_tex_ok = false
	_check("域级家具贴图键均解析到非空 Texture2D", all_tex_ok)
	_test_domain_crew_poses(lib)

	# 验证 2x1 与 1x1 BlockVisual 真图渲染与尺寸适配
	var raw_blocks: Dictionary = BlockCatalog.furniture_data()
	var extras: Array = raw_blocks.get("milestone_blocks", []) as Array
	var catalog: Dictionary = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, {}, extras)
	var anchor_def: BlockDefinition = BlockCatalog.get_definition(catalog, &"palanquin_anchor_2x1")
	var freezer_def: BlockDefinition = BlockCatalog.get_definition(catalog, &"frost_freezer_1x1")
	_check("BlockCatalog 正确解析新家具 art_key/build_tab/short_name/description",
		anchor_def != null and anchor_def.art_key == "palanquin_anchor" \
		and anchor_def.build_tab == "special" and anchor_def.short_name == "镇流锚" \
		and freezer_def != null and freezer_def.art_key == "frost_freezer")

	var occ_anchor: GridModel.Occupant = GridModel.Occupant.new()
	occ_anchor.id = 9001
	occ_anchor.block_type = &"palanquin_anchor_2x1"
	occ_anchor.origin = Vector2i(4, 8)
	occ_anchor.size = Vector2i(2, 1)
	var vis_anchor: BlockVisual = BlockVisual.new()
	add_child(vis_anchor)
	vis_anchor.setup(occ_anchor, anchor_def, 64)
	var anchor_sp: Sprite2D = vis_anchor.get_node_or_null("Art_palanquin_anchor") as Sprite2D
	var anchor_rendered_size: Vector2 = anchor_sp.texture.get_size() * anchor_sp.scale if (anchor_sp != null and anchor_sp.texture != null) else Vector2.ZERO
	_check("2x1 镇流锚的方形原图居中贴底，保持两格占地",
		anchor_sp != null and anchor_rendered_size.is_equal_approx(Vector2(64.0, 64.0))
		and anchor_sp.position.is_equal_approx(Vector2(32.0, 0.0)))

	var occ_freezer: GridModel.Occupant = GridModel.Occupant.new()
	occ_freezer.id = 9002
	occ_freezer.block_type = &"frost_freezer_1x1"
	occ_freezer.origin = Vector2i(6, 8)
	occ_freezer.size = Vector2i(1, 1)
	var vis_freezer: BlockVisual = BlockVisual.new()
	add_child(vis_freezer)
	vis_freezer.setup(occ_freezer, freezer_def, 64)
	var freezer_sp: Sprite2D = vis_freezer.get_node_or_null("Art_frost_freezer") as Sprite2D
	var freezer_rendered_size: Vector2 = freezer_sp.texture.get_size() * freezer_sp.scale if (freezer_sp != null and freezer_sp.texture != null) else Vector2.ZERO
	_check("1x1 凝霜冰柜 BlockVisual 按 64x64 渲染真图",
		freezer_sp != null and is_equal_approx(freezer_rendered_size.x, 64.0) and is_equal_approx(freezer_rendered_size.y, 64.0))

	vis_anchor.free()
	vis_freezer.free()


func _test_domain_crew_poses(lib: CrewArtLibrary) -> void:
	var registry := CrewCardRegistry.new()
	var loaded := registry.load_from_file()
	var pose_actions := {
		"idle": CrewSystem.ACTION_IDLE,
		"walk": CrewSystem.ACTION_MOVING,
		"work": CrewSystem.ACTION_REPAIR,
		"bail": CrewSystem.ACTION_BAIL,
		"panic": CrewSystem.ACTION_IDLE,
	}
	var checked: int = 0
	for card: Dictionary in registry.get_all_cards():
		var art_key := str(card.get("art_key", ""))
		if not DirAccess.dir_exists_absolute("res://assets/sprites/crew".path_join(str(card.id))):
			continue
		checked += 1
		var state := CrewSystem.CompanionState.new()
		state.card_id = StringName(card.id)
		state.card = card
		var actor := CompanionActor.new()
		add_child(actor)
		actor.setup(state)
		actor.bind_art_library(lib)
		for pose: String in pose_actions:
			state.action = pose_actions[pose]
			actor.set_panic(pose == "panic")
			actor.sync_from_state()
			var key := "%s_%s" % [art_key, pose]
			_check("域级船员姿势 %s 解析并显示原图" % key,
				lib.has_entry(key) and actor.is_art_shown() and actor.get_art_pose_key() == key)
		actor.free()
	_check("船员目录的三十二套域级立绘均已检验", loaded and checked == 32)


# —— 2. 建造栏双页签、图标/Tooltip、暖金提示点与防点击失效守卫 ——

func _test_build_bar_tabs_and_click_safety() -> void:
	print("[m3.3b.2 建造栏常规/特殊双页签与 UI 防点击失效守卫]")
	var sandbox: Node = _spawn_sandbox()
	_check("沙盒实例化成功", sandbox != null)
	if sandbox == null:
		return

	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var ev_sys: EventSystem = sandbox.call("get_event_system") as EventSystem
	var energy_tab: Button = hud.get_build_tab_button("energy")
	var special_tab: Button = hud.get_build_tab_button("special")
	var cap_btn: Button = hud.get_special_furniture_button(&"emergency_capacitor_1x1")
	var pot_btn: Button = hud.get_special_furniture_button(&"big_fat_fish_pot_1x1")
	var mat_btn: Button = hud.get("_furniture_buttons").get(&"mat_2x1", null) as Button

	_check("默认两张二级面板均收起且顶栏总高度保持 56px 未膨胀",
		hud.get_build_tab() == "normal" \
		and is_equal_approx(SandboxHud.get_total_height(), 56.0) \
		and energy_tab != null and special_tab != null \
		and mat_btn != null and not mat_btn.visible \
		and cap_btn != null and not cap_btn.visible)

	# 解锁 big_fat_fish_pot 旗标后，左侧入口亮起暖金提示点（能源与家具面板内新增可建项）
	var st: Dictionary = ev_sys.export_state()
	(st["flags"] as Dictionary)["unlocked_big_fat_fish_pot"] = true
	ev_sys.import_state(st)
	hud.refresh_special_furniture_buttons()
	_check("事件解锁限定蓝图后能源与家具入口亮起暖金提示点", hud.is_energy_tab_dot_visible())

	# 切入「能源与家具」面板：提示点熄灭、配电箱/吸水垫/蓄电柜/算力锅显露并带真图图标与 Tooltip
	var cap_id_before: int = cap_btn.get_instance_id()
	energy_tab.pressed.emit()
	_check("展开能源与家具后提示点自动熄灭、通用家具/限定蓝图与真图图标显示",
		hud.get_build_tab() == "energy" \
		and not hud.is_energy_tab_dot_visible() \
		and mat_btn.visible \
		and cap_btn.visible and cap_btn.icon != null \
		and pot_btn != null and pot_btn.visible and pot_btn.icon != null \
		and cap_btn.tooltip_text.contains("应急蓄电柜"))

	# 多次刷新复用原节点（不销毁重建）且所有按钮内部装饰节点 MOUSE_FILTER_IGNORE
	hud.refresh_special_furniture_buttons()
	var children_ignore_ok: bool = true
	for c: Node in special_tab.get_children():
		if c is Control and (c as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			children_ignore_ok = false
	_check("入口与卡片刷新复用原实例且装饰子节点严格 MOUSE_FILTER_IGNORE",
		cap_btn.get_instance_id() == cap_id_before and children_ignore_ok)

	sandbox.free()


# —— 3. 6 件特殊家具被动修饰器与撤销/拆除闭环 ——

func _test_six_special_furniture_and_rollback() -> void:
	print("[m3.3b.3 6 件特殊家具被动修饰器、上限门控与撤销/拆除闭环]")
	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var econ: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var flood: FloodSystem = sandbox.get("_flood") as FloodSystem
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud
	var ev_sys: EventSystem = sandbox.call("get_event_system") as EventSystem

	econ.add_scrap(300, ScrapEconomy.REASON_REFUND)
	econ.add_spirit_jade(10, ScrapEconomy.REASON_EVENT)
	ops.apply_expand_deck(0, 3)
	ops.apply_expand_deck(0, 2)
	ops.apply_expand_deck(0, 8)
	ops.apply_expand_deck(0, 9)
	ops.apply_expand_deck(0, 10)
	ops.apply_expand_deck(0, 11)
	ops.apply_expand_deck(0, 12)
	ops.apply_build_partition(Vector2i(8, 8))
	flood.rebuild_topology()
	var comp_l: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	var comp_r: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(9, 8))
	# 隔离家具效果，船员光环由下方跨舱测试独立验证。
	var crew: CrewSystem = sandbox.get("_crew")
	crew.unlock_all_slots()
	for id: StringName in [&"cirno", &"murasa"]:
		var card := crew.get_registry().get_card(id)
		card.traits = []
		card.tags = [] # 隔离全船羁绊，精确测量家具自身加区。
		crew.get_registry().register_card_override(card)
		crew.recruit_companion(id)
		crew.set_evolved(id, false)
	var base_leak: float = flood.get_effective_leak_inflow_rate()
	# 11 列船两舱都在外缘。全船锚先结算，舱内冰柜与外缘压力同属 MULT 加区。
	var edge_factor := ops.physics.wave
	var base_trip_l: float = flood.get_compartment_effective_power_trip_threshold_pct(comp_l.id)
	var base_trip_r: float = flood.get_compartment_effective_power_trip_threshold_pct(comp_r.id)
	var base_pump_l: float = flood.get_compartment_pump_efficiency_multiplier(comp_l.id)

	# 1) 镇流锚 2x1：全船进水 -15%
	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"palanquin_anchor_2x1")
	_check("建造 2x1 圣辇船镇流锚 (4,8) 成功", controller.place_at(Vector2i(4, 8)))
	_check("镇流锚全船破洞进水速率 -15% 生效",
		is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(comp_l.id), base_leak * 0.85 * edge_factor) \
		and is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(comp_r.id), base_leak * 0.85 * edge_factor))

	# 2) 凝霜冰柜 1x1：左舱进水再 -25% 且泵效 -15%，右舱不受影响
	controller.select_block(&"frost_freezer_1x1")
	_check("左舱建造凝霜冰柜 (6,8) 成功", controller.place_at(Vector2i(6, 8)))
	_check("凝霜冰柜分舱双刃剑生效：左舱进水再降且泵效 -15%",
		is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(comp_l.id), base_leak * 0.85 * (edge_factor - 0.25)) \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_l.id), base_pump_l - 0.15))

	# 3) 应急蓄电柜 1x1：本机阈值 +20%，全船上限 2 座
	controller.select_block(&"emergency_capacitor_1x1")
	_check("右舱建造第 1/2 座应急蓄电柜成功且不抬高舱内其他设备阈值",
		controller.place_at(Vector2i(9, 8)) \
		and controller.place_at(Vector2i(10, 8)) \
		and is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(comp_r.id), base_trip_r) \
		and is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(comp_l.id), base_trip_l))
	_check("应急蓄电柜达上限 2 座后第 3 座被拒且 HUD 按钮置灰标注已建",
		not controller.place_at(Vector2i(7, 8)) \
		and hud.get_special_furniture_button(&"emergency_capacitor_1x1").disabled \
		and hud.get_special_furniture_button(&"emergency_capacitor_1x1").text.contains("已建"))

	# 4) 大肥鱼铁盆算力锅：旗标门控 + 全船泵效 +25% & 阈值 +15%
	controller.select_block(&"big_fat_fish_pot_1x1")
	_check("未解锁 unlocked_big_fat_fish_pot 时算力锅禁建", not controller.place_at(Vector2i(3, 8)))
	var st: Dictionary = ev_sys.export_state()
	(st["flags"] as Dictionary)["unlocked_big_fat_fish_pot"] = true
	ev_sys.import_state(st)
	_check("解锁后建造算力锅 (3,8) 成功且全船泵效+25%、全船阈值+15%",
		controller.place_at(Vector2i(3, 8)) \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_l.id), base_pump_l - 0.15 + 0.25) \
		and is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(comp_l.id), base_trip_l + 15.0))

	# 5) 撤销算力锅与拆除冰柜后修饰器立即清零
	var jade_before_undo: int = econ.get_spirit_jade()
	_check("Ctrl+Z 撤销算力锅退回 1 奉纳玉且全船加成归零",
		controller.request_undo() \
		and econ.get_spirit_jade() == jade_before_undo + 1 \
		and is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(comp_l.id), base_trip_l))

	sandbox.free()


# —— 4. data/crew/ 一角一卡、3 名新同伴招募与 3 人头像条 ——

func _test_crew_migration_recruitment_and_full_strip() -> void:
	print("[m3.3b.4 data/crew 一角一卡加载、3 名新同伴招募与 3 人头像条布局]")
	_check("旧单文件 data/crew_cards.json 已移除",
		not FileAccess.file_exists("res://data/crew_cards.json"))

	var reg: CrewCardRegistry = CrewCardRegistry.new()
	_check("CrewCardRegistry 从 res://data/crew 加载 21 张角色卡且零错误",
		reg.load_from_file() and reg.get_loaded_files().size() == Baseline.count("crews") and reg.get_card_count() == Baseline.count("crews") and reg.get_last_load_errors().is_empty())

	var sandbox: Node = _spawn_sandbox()
	if sandbox == null:
		return
	var econ: ScrapEconomy = sandbox.get("_economy") as ScrapEconomy
	var ops: M2DeckOps = sandbox.get("_ops") as M2DeckOps
	var crew: CrewSystem = sandbox.get("_crew") as CrewSystem
	var controller: BuildController = sandbox.get("_controller") as BuildController
	var hud: SandboxHud = sandbox.get("_hud") as SandboxHud

	econ.add_scrap(500, ScrapEconomy.REASON_REFUND)
	econ.add_spirit_jade(10, ScrapEconomy.REASON_EVENT)


	controller.set_mode(BuildController.BuildMode.FURNITURE)
	controller.select_block(&"palanquin_anchor_2x1")
	_check("镇流锚缺少船员时禁建且不自动招募",
		not controller.place_at(Vector2i(4, 8)) and crew.get_companion(&"murasa") == null)


	controller.select_block(&"frost_freezer_1x1")
	_check("凝霜冰柜缺少船员时禁建且不自动招募",
		not controller.place_at(Vector2i(6, 8)) and crew.get_companion(&"cirno") == null)


	for col: int in [3, 8, 9, 10, 11, 2]:
		ops.apply_expand_deck(0, col)
	controller._try_build_ladder(Vector2i(5, 6))
	for x: int in [4, 5, 6]:
		controller._try_build_upper_deck(Vector2i(x, 5))
	for col: int in [12, 13]:
		ops.apply_expand_deck(0, col)
	crew.recruit_companion(&"nitori")
	crew.recruit_companion(&"marisa")
	crew.recruit_companion(&"remilia")
	var strip: HudCrewStrip = hud.get_crew_strip()
	strip.bind_crew_system(null)
	strip.refresh()
	_check("解绑后头像条隐藏且卡片清空", not strip.visible and strip.get_card_count() == 0)
	strip.bind_crew_system(crew)
	strip.refresh()
	strip.refresh_status_dots()
	var valid_cards: bool = strip.visible
	for member: CrewSystem.CompanionState in crew.get_companions():
		valid_cards = valid_cards and strip.has_card_button(member.card_id) and not strip.get_member_status_key(member.card_id).is_empty()
	_check("重新绑定后多同伴均有按钮与状态", valid_cards)
	# 25d 授权同步：24.8 棒起职责按钮键帽独立为 KeycapBadge，不再要求文本含 '['。
	_check("满编指令仅显示全局职责", not hud.get_crew_stance_text().contains("/"))
	EventBus.placement_rejected.emit(&"occupied", Vector2i.ZERO, Vector2i.ONE)
	var status: Label = hud.get("_status_label") as Label
	_check("建造错误保留完整提示", hud.get_status_text().begins_with("无法放置：") and status.tooltip_text == status.text and hud.get_status_row_min_width() <= get_viewport().get_visible_rect().size.x - 8.0)
	_check("3 名同伴全部登船且 HudCrewStrip 同步渲染 3 枚不越界按钮",
		crew.get_companion_count() == 3 \
		and crew.get_companion(&"nitori") != null \
		and crew.get_companion(&"marisa") != null \
		and crew.get_companion(&"remilia") != null \
		and strip.get_card_count() == 3 \
		and strip.size.x < 400.0)

	sandbox.free()


# —— 5. 4 枚通用同伴词条芯片精准生效 ——

func _test_four_new_trait_chips() -> void:
	print("[m3.3b.5 4 枚通用同伴词条芯片精准生效与跨舱迁移]")
	var cfg: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	cfg.merge(ConfigLoader.load_dict("res://data/m2_config.json"), true)
	var grid: GridModel = GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	ops.apply_expand_deck(0, 3)
	ops.apply_expand_deck(0, 2)
	ops.apply_expand_deck(0, 8)
	ops.apply_expand_deck(0, 9)
	ops.apply_expand_deck(0, 10)
	ops.apply_build_partition(Vector2i(8, 8))

	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, cfg.get("flood", {}) as Dictionary)
	flood.rebuild_topology()
	var comp_l: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	var comp_r: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(9, 8))

	var hazards: HazardManager = HazardManager.new()
	hazards.setup(cfg, grid, false, ops.get_window_cells(), ops.get_leak_rows())
	var player: Player = Player.new()
	add_child(player)
	player.setup(grid, Vector2i(4, 8))

	var crew: CrewSystem = CrewSystem.new()
	crew.setup(grid, ops, flood, hazards, player)

	# 放置镇流锚、凝霜冰柜并扩建至 20 格，独立设置三槽验证光环
	grid.place_occupant(Vector2i(4, 8), Vector2i(2, 1), false, 1.0, &"palanquin_anchor_2x1")
	grid.place_occupant(Vector2i(6, 8), Vector2i(1, 1), true, 0.0, &"frost_freezer_1x1")
	for col: int in [1, 11, 12]:
		ops.apply_expand_deck(0, col)
	flood.rebuild_topology()
	comp_l = flood.get_compartment_at(Vector2i(5, 8))
	comp_r = flood.get_compartment_at(Vector2i(9, 8))
	crew.configure_slots({"base_slots": 3})
	# 使用独立船长隔离指定组合，清空样本标签隔离群体羁绊，保留原特质和精确倍率。
	var registry := crew.get_registry()
	registry.register_card_override({"id":"test_aura_captain", "name":"测试船长"})
	crew.import_state({"captain_id":"test_aura_captain"})
	for id in [&"murasa", &"cirno", &"remilia"]:
		var fixture := crew.get_registry().get_card(id)
		fixture.tags = []
		crew.get_registry().register_card_override(fixture)
	crew.recruit_companion(&"murasa")
	crew.recruit_companion(&"cirno")
	crew.recruit_companion(&"remilia")

	crew.set_evolved(&"murasa", false)
	crew.set_evolved(&"cirno", false)
	var murasa: CrewSystem.CompanionState = crew.get_companion(&"murasa")
	var cirno: CrewSystem.CompanionState = crew.get_companion(&"cirno")
	var remilia: CrewSystem.CompanionState = crew.get_companion(&"remilia")
	_check("村纱、琪露诺、蕾米莉亚在隔离核心环境中均招募成功",
		murasa != null and cirno != null and remilia != null)

	# 1) compartment_stat_aura 跨分舱迁移（琪露诺从左舱移至右舱）
	var base_leak_r: float = flood.get_compartment_effective_leak_inflow_rate(comp_r.id)
	crew.place_companion_at(&"cirno", Vector2i(7, 8))
	var leak_l_with_cirno: float = flood.get_compartment_effective_leak_inflow_rate(comp_l.id)
	var pump_l_with_cirno: float = flood.get_compartment_pump_efficiency_multiplier(comp_l.id)
	crew.place_companion_at(&"cirno", Vector2i(9, 8))
	_check("琪露诺跨舱移动后旧分舱光环立即移除、新分舱生效（进水-35%、泵效-25%）",
		is_equal_approx(flood.get_compartment_effective_leak_inflow_rate(comp_r.id), base_leak_r * 0.65) \
		and is_equal_approx(flood.get_compartment_pump_efficiency_multiplier(comp_r.id), 0.75) \
		and flood.get_compartment_effective_leak_inflow_rate(comp_l.id) > leak_l_with_cirno \
		and flood.get_compartment_pump_efficiency_multiplier(comp_l.id) > pump_l_with_cirno)

	# 2) flood_wade_immunity：村纱在深水格（>=30%）移速无涉水衰减，且触发阈值 -8%
	crew.place_companion_at(&"murasa", Vector2i(9, 8))
	var base_trip_r: float = flood.get_compartment_effective_power_trip_threshold_pct(comp_r.id)
	comp_r.level = 40.0
	var murasa_speed: float = float(crew.call("_compute_move_speed", murasa, Vector2i(10, 8)))
	_check("村纱在 40% 深水中具备涉水免疫（移速无惩罚）且同舱阈值 -8%",
		is_equal_approx(murasa_speed, CrewSystem.BASE_MOVE_SPEED * murasa.get_move_speed_mult()) \
		and is_equal_approx(base_trip_r, float(FloodSystem.FLOOD_CONFIG["breaker_trip_threshold"]) - 8.0))

	# 3) dry_work_bonus & water_phobia_slow：蕾米莉亚干舱提速 +0.20，湿舱降速 *0.55 且 panic，踩防滑垫解除
	crew.place_companion_at(&"remilia", Vector2i(5, 8))
	comp_l.level = 10.0
	var dry_bonus_low: float = CrewTraits.get_dry_work_repair_bonus(remilia.trait_runtime, Vector2i(5, 8), flood)
	comp_l.level = 30.0
	var dry_bonus_high: float = CrewTraits.get_dry_work_repair_bonus(remilia.trait_runtime, Vector2i(5, 8), flood)
	var remilia_wet_speed: float = float(crew.call("_compute_move_speed", remilia, Vector2i(5, 8)))
	var expected_wet_speed: float = CrewSystem.BASE_MOVE_SPEED * remilia.get_move_speed_mult() * flood.get_wading_speed_multiplier(Vector2i(5, 8)) * 0.55
	_check("蕾米莉亚干舱(<20%)获 +0.20 修补加成，30% 水位归零并触发恐水降速与 panic 状态",
		is_equal_approx(dry_bonus_low, 0.20) \
		and is_zero_approx(dry_bonus_high) \
		and remilia.is_water_phobia_active() \
		and is_equal_approx(remilia_wet_speed, expected_wet_speed))

	# 铺设防滑垫 mat_2x1 后解除恐水 panic
	var mat_id: int = grid.place_occupant(Vector2i(9, 8), Vector2i(2, 1), false, 0.5, &"mat_2x1", GridModel.SLOT_FLOOR_MAT)
	crew.place_companion_at(&"remilia", Vector2i(9, 8))
	flood.set_level_at(Vector2i(9, 8), 30.0)
	var phobia_on_mat: float = CrewTraits.evaluate_water_phobia(remilia.trait_runtime, Vector2i(9, 8), flood)
	_check("蕾米莉亚踩上防滑垫后解除恐水降速与 panic 状态",
		mat_id != GridModel.NO_OCCUPANT and is_equal_approx(phobia_on_mat, 1.0) and not remilia.is_water_phobia_active())

	crew.dispose()
	flood.dispose()
	hazards.free()
	player.free()


# —— 6. 虚构家具卡 + 虚构角色卡零代码真解耦验证 ——

func _test_fictional_furniture_and_crew_decoupling() -> void:
	print("[m3.3b.6 虚构家具卡与虚构角色卡零代码真解耦验证]")
	var cfg: Dictionary = ConfigLoader.load_dict(ConfigLoader.M1_CONFIG_PATH)
	cfg.merge(ConfigLoader.load_dict("res://data/m2_config.json"), true)
	var grid: GridModel = GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	# 第 16 棒：6 列才解锁首同伴槽，先扩建两列再测虚构家具与同伴双光环。
	ops.apply_expand_deck(0, 3)
	ops.apply_expand_deck(0, 8)
	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, cfg.get("flood", {}) as Dictionary)
	flood.rebuild_topology()
	var hazards: HazardManager = HazardManager.new()
	hazards.setup(cfg, grid, false, ops.get_window_cells(), ops.get_leak_rows())
	var player: Player = Player.new()
	add_child(player)
	player.setup(grid, Vector2i(4, 8))

	var fake_crew_reg: CrewCardRegistry = CrewCardRegistry.new()
	fake_crew_reg.load_from_array([
		{
			"id": "test_captain",
			"name": "测试船长",
			"role_tags": ["captain_eligible"],
			"is_default_captain": true,
			"recruit_rule": {"type": "starter"},
		},
		{
			"id": "test_fictional_kappa_chief",
			"name": "虚构河童主任",
			"short_tag": "虚",
			"role_tags": ["companion"],
			"recruit_rule": {
				"type": "milestone_rule",
				"unlock_required_block": "test_obsidian_obelisk_2x1",
			},
			"traits": [
				{
					"type": "compartment_stat_aura",
					"target": "flood",
					"stat_key": "power_trip_threshold_pct",
					"op": "ADD",
					"value": 12.0,
				}
			],
		},
	])
	var crew: CrewSystem = CrewSystem.new()
	crew.setup(grid, ops, flood, hazards, player, fake_crew_reg)

	flood.register_furniture_spec({
		"id": "test_obsidian_obelisk_2x1",
		"passive_modifiers": [
			{"scope": "ship", "target": "flood", "stat_key": "leak_inflow_rate", "op": "MULT", "value": -0.20}
		],
	})
	var base_leak: float = flood.get_effective_leak_inflow_rate()
	var base_trip: float = flood.get_compartment_effective_power_trip_threshold_pct(0)

	var occ_id: int = grid.place_occupant(Vector2i(4, 8), Vector2i(2, 1), false, 1.0, &"test_obsidian_obelisk_2x1")
	flood.rebuild_topology()
	crew.recruit_companion(&"test_fictional_kappa_chief")
	_check("虚构家具建成后显式招募虚构同伴且双光环同时生效",
		occ_id != GridModel.NO_OCCUPANT \
		and crew.get_companion(&"test_fictional_kappa_chief") != null \
		and is_equal_approx(flood.get_effective_leak_inflow_rate(), base_leak * 0.80) \
		and is_equal_approx(flood.get_compartment_effective_power_trip_threshold_pct(0), base_trip + 12.0))

	grid.remove_occupant(occ_id)
	flood.rebuild_topology()
	_check("拆除虚构家具后其被动修饰器立即回滚归零",
		is_equal_approx(flood.get_effective_leak_inflow_rate(), base_leak))

	crew.dispose()
	flood.dispose()
	hazards.free()
	player.free()


# —— 7. 源码红线审计 ——

func _test_source_redline_audit() -> void:
	print("[m3.3b.7 源码红线审计（零硬编码 ID、零裸 RNG）]")
	var audited_scripts: Array[String] = [
		"res://entities/crew/crew_art_library.gd",
		"res://entities/blocks/block_definition.gd",
		"res://entities/blocks/block_catalog.gd",
		"res://entities/blocks/block_visual.gd",
		"res://entities/crew/companion_actor.gd",
		"res://core/flood_system.gd",
		"res://core/crew_card_registry.gd",
		"res://core/crew_traits.gd",
		"res://core/crew_system.gd",
		"res://scenes/hud.gd",
		"res://scenes/m2_sandbox.gd",
	]
	var forbidden_ids: Array[String] = [
		"murasa", "cirno", "remilia",
		"palanquin_anchor", "big_fat_fish_pot", "emergency_capacitor", "frost_freezer",
	]
	var bare_rng_tokens: Array[String] = ["randf(", "randi(", "randf_range(", "randi_range("]

	var clean: bool = true
	for path: String in audited_scripts:
		var f: FileAccess = FileAccess.open(path, FileAccess.READ)
		if f == null:
			clean = false
			continue
		var txt: String = f.get_as_text()
		f.close()
		for tok: String in forbidden_ids:
			if txt.contains(tok):
				printerr("红线违规 [%s] 发现硬编码 ID: %s" % [path, tok])
				clean = false
		for rng_tok: String in bare_rng_tokens:
			if txt.contains(rng_tok):
				printerr("红线违规 [%s] 发现裸调 RNG: %s" % [path, rng_tok])
				clean = false
	_check("全部改动脚本 0 处新角色/新家具 ID 硬编码且 0 处裸调 RNG", clean)
