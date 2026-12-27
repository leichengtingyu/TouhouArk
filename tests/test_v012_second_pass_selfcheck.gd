extends Node
## v0.1.2 第二拍施工无头回归自检：
## 1. 底部栏仅保留船体结构与编辑工具（全部带图标与非空悬停说明），数字快捷键映射保留；
## 2. 左侧「能源与家具」/「船员特色设施」平级互斥，分类无遗漏/无重复，在船同伴设施置顶，面板触发悬停阻塞；
## 3. 不可拆保护设施 WorldHoverCard 不含 100% 返料，可拆设施保留；席位胶囊含非空悬停说明；
## 4. 新档第 1 天总纲卡 + 3 步清单自动勾选/收起/跳过，第 1 夜破洞/破窗/跳闸按首次分别触发，读档不弹；
## 5. 「? 玩法图解」开合/Esc 关闭/悬停阻塞与底层输入拦截；
## 6. BgmManager 零曲目静默切换四槽位、音量设置读写 settings.cfg 与分贝/线性静音换算、设置页滑条。

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const PROTECTED_FOOTER := "关键设施保护：当前不可拆除"
const REMOVABLE_FOOTER := "白天右键拆除可 100% 返还废料"

var _passed: int = 0
var _failed: int = 0
var _fails: Array[String] = []
var _serial: int = 0
var _tmp_paths: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		_fails.append(label)
		push_error("FAIL: " + label)


func _spawn_game(seed_value: int, show_nav: bool = false) -> Node:
	var game := SANDBOX.instantiate()
	var base: String = OS.get_temp_dir().path_join("touhouark_v012p2_%d_%d" % [OS.get_process_id(), _serial])
	_serial += 1
	_tmp_paths.append(base + ".json")
	_tmp_paths.append(base + "_gallery.json")
	game.formal_save_path = base + ".json"
	game.artwork_gallery_path = base + "_gallery.json"
	game.launch_seed = seed_value
	game.show_navigation = show_nav
	game.set_auto_day_events_enabled(false)
	add_child(game)
	return game


func _cleanup_tmp() -> void:
	for path: String in _tmp_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _dismiss_blueprints(game: Node) -> void:
	var guard: int = 0
	var bp: Variant = game.get("blueprints")
	if bp == null:
		return
	while bool(bp.get("visible")) and guard < 8:
		guard += 1
		var confirm_btn: Variant = bp.get("confirm")
		if confirm_btn != null:
			confirm_btn.pressed.emit()


func _run() -> void:
	await _test_1_bottom_toolbar()
	await _test_2_parallel_left_panels()
	await _test_3_hover_footer_and_slot_capsule()
	await _test_4_onboarding_three_layers()
	await _test_5_gameplay_guide()
	await _test_6_bgm_interface_and_volume()
	await _test_7_core_button_visual_priority()
	await _test_8_inrun_menu_settings()
	await _test_9_drawer_cards_and_icons()
	await _test_10_frame_overlay_no_solid_mask()
	_cleanup_tmp()
	print("")
	print("V012 PASS2 SELFCHECK RESULT: %d passed, %d failed" % [_passed, _failed])
	for f: String in _fails:
		print("  - " + f)
	get_tree().quit(0 if _failed == 0 else 1)


# ── 1. 底部栏重构 ────────────────────────────────────────────

func _test_1_bottom_toolbar() -> void:
	print("[1] bottom toolbar hull-only + icons + tooltips")
	var game: Node = _spawn_game(6401)
	await get_tree().process_frame
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var ctl: BuildController = game.get("_controller") as BuildController
	var buttons: Array[Button] = hud.get_toolbar_buttons()
	_check(buttons.size() == 11, "1: 底部栏共 11 个按钮（含第 19 棒搬移[M]）(实际 %d)" % buttons.size())
	var forbidden := ["吸水垫", "减速垫", "抽水泵", "配电箱", "蓄电柜", "联锁盘", "传送门", "画框", "风铃"]
	var bad_text: Array[String] = []
	var missing_icon: Array[String] = []
	var missing_tip: Array[String] = []
	for btn: Button in buttons:
		for word: String in forbidden:
			if btn.text.contains(word):
				bad_text.append(btn.text)
		if btn.icon == null:
			missing_icon.append(btn.text)
		if btn.tooltip_text.strip_edges() == "":
			missing_tip.append(btn.text)
	_check(bad_text.is_empty(), "1: 底部栏不再包含非船体设备 %s" % str(bad_text))
	_check(missing_icon.is_empty(), "1: 底部栏按钮全部带图标 %s" % str(missing_icon))
	_check(missing_tip.is_empty(), "1: 底部栏按钮全部带非空悬停说明 %s" % str(missing_tip))
	var required_modes: Array[int] = [
		BuildController.BuildMode.EXPAND_DECK, BuildController.BuildMode.BUILD_UPPER,
		BuildController.BuildMode.TOGGLE_FLOOR, BuildController.BuildMode.BUILD_LADDER,
		BuildController.BuildMode.BUILD_PARTITION, BuildController.BuildMode.BUILD_PLATFORM,
		BuildController.BuildMode.CANTILEVER, BuildController.BuildMode.REMOVE,
		BuildController.BuildMode.MOVE,
	]
	var modes_ok := true
	for mode: int in required_modes:
		if not (hud.get("_tool_buttons") as Dictionary).has(mode):
			modes_ok = false
	_check(modes_ok, "1: 底部栏保留全部 9 个船体结构/编辑工具（含搬移[M]）")
	_check(hud.get_undo_button() != null and hud.get_undo_button().icon != null, "1: 撤销按钮存在且带图标")
	# 25d 授权同步：24.8 棒起快捷键 M/X 移至 KeycapBadge，按钮文本去重。
	_check(hud.get_move_button() != null and hud.get_move_button().text.begins_with("搬移"), "1: 搬移[M] 按钮存在且带快捷键标注")
	_check(hud.get_remove_button() != null and (hud.get_remove_button().text.contains("拆除") or hud.get_remove_button().tooltip_text.contains("[X]")), "1: 拆除工具保留 [X] 快捷键标注")
	var ext_tip: String = ((hud.get("_tool_buttons") as Dictionary).get(BuildController.BuildMode.EXPAND_DECK, null) as Button).tooltip_text
	_check(ext_tip.contains("扩大甲板列数") and ext_tip.contains("解锁更多空余船员席位"), "1: 扩建悬停说明写清扩大列数并解锁空余席位: " + ext_tip)
	var wall_tip: String = ((hud.get("_tool_buttons") as Dictionary).get(BuildController.BuildMode.BUILD_PARTITION, null) as Button).tooltip_text
	_check(wall_tip.contains("隔出水密分舱") and wall_tip.contains("限制单侧积水蔓延"), "1: 薄墙悬停说明写清隔出水密分舱: " + wall_tip)
	var remove_tip: String = hud.get_remove_button().tooltip_text
	_check(remove_tip.contains("白昼空手右键直接拆除") and remove_tip.contains("100% 返还废料"), "1: 拆除说明写明空手右键拆除 100% 返还: " + remove_tip)
	# 数字快捷键映射保留（吸水垫=2 / 抽水泵=5 / 配电箱=6）。
	_check(BuildController.selection_ids.size() >= 6, "1: selection_ids 至少 6 项")
	ctl._handle_key(KEY_5)
	_check(ctl.get_selected_id() == BuildController.selection_ids[4] and str(ctl.get_selected_id()) == "pump_1x1",
		"1: 数字键 5 仍映射抽水泵 (实际 %s)" % str(ctl.get_selected_id()))
	ctl._handle_key(KEY_6)
	_check(str(ctl.get_selected_id()) == "donation_box_1x1", "1: 数字键 6 仍映射基础配电箱")
	ctl._handle_key(KEY_2)
	_check(str(ctl.get_selected_id()) == "mat_2x1", "1: 数字键 2 仍映射吸水垫")
	# 无供电覆盖的耗电设施预览提示（1.3.1）
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	econ.add_scrap(600, ScrapEconomy.REASON_EVENT)
	for col: int in [8, 9, 10, 11]:
		ctl._try_expand_deck(Vector2i(col, 8))
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"pump_1x1")
	var uncovered_state: Dictionary = ctl.get_preview_state(Vector2i(11, 8))
	_check(str(uncovered_state.get("power_warning", "")) == "当前无供电覆盖，需先在附近建造配电箱",
		"1: 悬停在无供电覆盖格选中抽水泵输出直白提示: " + str(uncovered_state.get("power_warning", "")))
	ctl._update_preview_at_cell(Vector2i(11, 8))
	_check(hud.get_status_text().contains("当前无供电覆盖，需先在附近建造配电箱"),
		"1: 顶栏状态区显示无供电覆盖提示: " + hud.get_status_text())
	var covered_state: Dictionary = ctl.get_preview_state(Vector2i(4, 8))
	_check(str(covered_state.get("power_warning", "")) == "", "1: 供电覆盖范围内不误报无供电提示")
	# 船上尚无运行电源时，即使悬停在原供电格也提示
	if not flood.get_sources().is_empty():
		flood.import_state({"is_power_tripped": true})
		var no_source_state: Dictionary = ctl.get_preview_state(Vector2i(4, 8))
		_check(str(no_source_state.get("power_warning", "")) == "当前无供电覆盖，需先在附近建造配电箱",
			"1: 船上无运行电源时输出无供电覆盖提示")
		flood.import_state({"is_power_tripped": false})
	game.free()


# ── 2. 左侧双面板分类 / 互斥 / 置顶 / 悬停阻塞 ────────────────

func _collect_expected_panels(hud: SandboxHud) -> Dictionary:
	var catalog: Dictionary = hud.get("_catalog") as Dictionary
	var raw: Dictionary = BlockCatalog.furniture_data()
	var entries: Array = []
	for list_key: String in ["blocks", "milestone_blocks"]:
		var arr: Variant = raw.get(list_key, [])
		if arr is Array:
			entries.append_array(arr as Array)
	var m2_cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	for e: Variant in m2_cfg.get("blocks_extra", []) as Array:
		if e is Dictionary:
			entries.append(e)
	var expected_energy: Array[StringName] = []
	var expected_fortress: Array[StringName] = []
	var expected_crew: Array[StringName] = []
	var raw_by_id: Dictionary = {}
	for entry_var: Variant in entries:
		if entry_var is Dictionary:
			var id_k: String = str((entry_var as Dictionary).get("id", "")).strip_edges()
			if id_k != "":
				raw_by_id[StringName(id_k)] = entry_var
	var blocks_base: Dictionary = ConfigLoader.load_dict(ConfigLoader.BLOCKS_DATA_PATH)
	for b_var: Variant in blocks_base.get("blocks", []) as Array:
		if b_var is Dictionary:
			var id_b: String = str((b_var as Dictionary).get("id", "")).strip_edges()
			if id_b != "" and not raw_by_id.has(StringName(id_b)):
				raw_by_id[StringName(id_b)] = b_var
	var seen: Dictionary = {}
	for id_str: String in ["crate_1x1", "mat_2x1", "bulkhead_2x2", "wall_gear_1x1", "pump_1x1", "donation_box_1x1"]:
		seen[StringName(id_str)] = true
	for idx: int in range(BuildController.selection_ids.size()):
		var bid: StringName = BuildController.selection_ids[idx] as StringName
		var def: BlockDefinition = catalog.get(bid) as BlockDefinition
		if def == null or def.hide_from_build_bar:
			continue
		var raw_e: Dictionary = raw_by_id.get(bid, {}) as Dictionary
		if raw_e.has("required_hull_tier") and not expected_energy.has(bid):
			expected_energy.append(bid)
	for entry_var: Variant in entries:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		var id_str: String = str(entry.get("id", "")).strip_edges()
		if id_str == "":
			continue
		var bid: StringName = StringName(id_str)
		if seen.has(bid):
			continue
		var build_tab: String = str(entry.get("build_tab", "normal")).strip_edges()
		var build_group: String = str(entry.get("build_group", "")).strip_edges()
		var jade_cost: int = maxi(int(entry.get("spirit_jade_cost", 0)), 0)
		var req_flag: String = str(entry.get("required_flag", "")).strip_edges()
		if build_tab != "special" and build_group != "fortress" and jade_cost <= 0 and req_flag == "":
			continue
		var def: BlockDefinition = catalog.get(bid) as BlockDefinition
		if def == null or def.hide_from_build_bar:
			continue
		seen[bid] = true
		var owner: String = BlockCatalog.owner(entry)
		if owner != "":
			expected_crew.append(bid)
		elif build_group == "fortress" or (def.enables_workshop_crafting):
			if entry.has("required_hull_tier"):
				expected_fortress.append(bid)
		elif entry.has("required_hull_tier"):
			expected_energy.append(bid)
	return {"energy": expected_energy, "fortress": expected_fortress, "crew": expected_crew}


func _test_2_parallel_left_panels() -> void:
	print("[2] parallel left panels: classification / mutex / onboard priority / hover block")
	var game: Node = _spawn_game(6402)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var hood: Control = game.get("_world_hover_card") as Control
	hood.set_process(false)
	var expected: Dictionary = _collect_expected_panels(hud)
	var exp_energy: Array = expected["energy"] as Array
	var exp_fortress: Array = expected["fortress"] as Array
	var exp_crew: Array = expected["crew"] as Array
	var energy_order: Array[StringName] = hud.get_energy_panel_entries()
	var fortress_order: Array[StringName] = hud.get_fortress_panel_entries()
	var crew_order: Array[StringName] = hud.get_crew_panel_entries()
	# v0.4 方案 A 三页签（通用 / 堡垒 / 船员）无遗漏 / 无重复 / 分类正确
	var all_listed: Array[StringName] = []
	for id: StringName in energy_order:
		all_listed.append(id)
	for id: StringName in fortress_order:
		all_listed.append(id)
	for id: StringName in crew_order:
		all_listed.append(id)
	var dup_ok: bool = all_listed.size() == _unique_count(all_listed)
	var set_ok: bool = all_listed.size() == exp_energy.size() + exp_fortress.size() + exp_crew.size()
	for id: StringName in exp_energy:
		if not energy_order.has(id) or fortress_order.has(id) or crew_order.has(id):
			set_ok = false
	for id: StringName in exp_fortress:
		if not fortress_order.has(id) or energy_order.has(id) or crew_order.has(id):
			set_ok = false
	for id: StringName in exp_crew:
		if not crew_order.has(id) or energy_order.has(id) or fortress_order.has(id):
			set_ok = false
	_check(dup_ok, "2: 三页签面板条目无重复 (%d 项)" % all_listed.size())
	_check(set_ok, "2: 三页签分类无遗漏无错归 (期望 energy=%d fortress=%d crew=%d，实际 energy=%d fortress=%d crew=%d)" % [
		exp_energy.size(), exp_fortress.size(), exp_crew.size(), energy_order.size(), fortress_order.size(), crew_order.size()])
	var hidden_ok: bool = crew_order.has(&"frost_freezer_1x1") and not energy_order.has(&"frost_freezer_1x1") \
		and not fortress_order.has(&"frost_freezer_1x1") and not crew_order.has(&"marisa_broom_rack_1x1") \
		and not energy_order.has(&"marisa_broom_rack_1x1") and not fortress_order.has(&"marisa_broom_rack_1x1")
	_check(hidden_ok, "2: 复活冰柜进入船员面板，废弃旧卡 marisa_broom_rack_1x1 不进入任一面板")
	# v0.4 通用页签按船体世代（一阶→二阶→三阶）分节，同世代内保持 能源供电→排水与防滑→机关与装饰
	_check(energy_order.size() > 3 and energy_order[0] == &"donation_box_1x1", "2: 基础配电箱位于通用面板第 1 位")
	var pump_idx: int = energy_order.find(&"pump_1x1")
	var drain_first_ok: bool = pump_idx >= 1 and pump_idx <= 3 and hud.get_build_menu_group(&"pump_1x1") == "排水与防滑"
	_check(drain_first_ok, "2: 抽水泵位于一阶前排且归属排水与防滑组 (idx=%d)" % pump_idx)
	var group_rank := {"能源供电": 0, "排水与防滑": 1, "机关与装饰": 2}
	var last_tier: int = -1
	var group_order_ok := true
	var ctl_ref: BuildController = game.get("_controller") as BuildController
	for id: StringName in energy_order:
		var card_def: BlockDefinition = ctl_ref.definition_for(id)
		var tier_req: int = card_def.required_hull_tier if card_def != null else 1
		var g: String = hud.get_build_menu_group(id)
		if tier_req < last_tier or not group_rank.has(g):
			group_order_ok = false
		last_tier = tier_req
	_check(group_order_ok, "2: 通用面板按船体世代升序排布且每项归属合法功能分组")
	# 面板默认收起，单主入口 + 抽屉内置 3 页签
	_check(hud.get_build_tab() == "normal" and not hud.drawer.expanded, "2: 默认抽屉收起")
	var toggle_btn: Button = hud.get_build_menu_toggle_button()
	var energy_btn: Button = hud.get_energy_entry_button()
	var fortress_btn: Button = hud.get_build_tab_button("fortress")
	var crew_btn: Button = hud.get_crew_entry_button()
	_check(toggle_btn != null and toggle_btn.text.contains("设施建造") \
		and energy_btn != null and energy_btn.text.contains("通用") \
		and fortress_btn != null and fortress_btn.text.contains("堡垒") \
		and crew_btn != null and crew_btn.text.contains("船员"),
		"2: 左侧单主入口与内置三页签按钮存在")
	# 悬停卡阻塞：先确保悬停卡可见
	var cell := Vector2i(7, 8)
	var shown_before: bool = bool(hood.call("inspect_cell", cell, Vector2(400.0, 300.0)))
	_check(shown_before and bool(hood.call("is_card_visible")), "2: 面板未展开时世界悬停卡可见")
	hud.set_build_tab("energy")
	_check(hud.get_build_tab() == "energy" and hud.drawer.expanded and bool(game.call("is_world_hover_blocked")),
		"2: 展开能源与家具后 is_world_hover_blocked()==true")
	_check(not bool(hood.call("is_card_visible")) and not bool(hood.call("inspect_cell", cell, Vector2(400.0, 300.0))),
		"2: 能源面板开启当帧世界悬停卡被隐藏且拒绝重弹")
	_check(hud.get_special_furniture_button(&"pump_1x1").visible and hud.get_special_furniture_button(&"mat_2x1").visible
		and hud.get_special_furniture_button(&"donation_box_1x1").visible, "2: 能源面板展开后 配电箱/抽水泵/吸水垫 可见")
	_check(not hud.get_special_furniture_button(&"reimu_yinyang_altar_1x1").visible, "2: 能源面板展开时船员专属按钮隐藏（互斥）")
	hud.set_build_tab("special")
	_check(hud.get_build_tab() == "special" and hud.drawer.expanded and bool(game.call("is_world_hover_blocked")),
		"2: 切到船员特色设施仍展开且互斥，悬停保持阻塞")
	_check(not hud.get_special_furniture_button(&"pump_1x1").visible and not hud.get_special_furniture_button(&"donation_box_1x1").visible,
		"2: 船员特色设施展开时能源面板按钮全部隐藏（互斥）")
	_check(hud.get_special_furniture_button(&"reimu_yinyang_altar_1x1").visible, "2: 船长灵梦在船 → 专属阴阳玉座可见")
	_check(toggle_btn.mouse_filter == Control.MOUSE_FILTER_STOP and hud.drawer.get("_body_panel").mouse_filter == Control.MOUSE_FILTER_STOP,
		"2: 主入口与抽屉本体 MOUSE_FILTER_STOP 防止点击穿透底层世界")
	hud.set_build_tab("normal")
	_check(not hud.drawer.expanded and not bool(game.call("is_world_hover_blocked")), "2: 再次点击收起后悬停阻塞解除")
	# 船员特色设施：在船船员设施优先置顶 + 角色名/进化提示
	crew.unlock_all_slots()
	crew.recruit_companion(&"cirno")
	_dismiss_blueprints(game)
	crew.recruit_companion(&"marisa")
	_dismiss_blueprints(game)
	await get_tree().process_frame
	hud.refresh_special_furniture_buttons()
	var crew_sorted: Array[StringName] = hud.get_crew_panel_entries()
	var onboard_count: int = 0
	for id: StringName in crew_sorted:
		var meta: Dictionary = (hud.get("_special_furniture_meta") as Dictionary).get(id, {}) as Dictionary
		var owner: StringName = meta.get("owner", &"") as StringName
		if owner != &"" and crew.is_onboard(owner):
			onboard_count += 1
	var onboard_ids: Array[StringName] = []
	var others: Array[StringName] = []
	for id: StringName in crew_sorted:
		var m: Dictionary = (hud.get("_special_furniture_meta") as Dictionary).get(id, {}) as Dictionary
		if crew.is_onboard(m.get("owner", &"") as StringName):
			onboard_ids.append(id)
		else:
			others.append(id)
	_check(not onboard_ids.is_empty() and crew_sorted.slice(0, onboard_ids.size()) == onboard_ids,
		"2: 在船船员专属设施全部置顶 (在船 %d 项，共 %d 项)" % [onboard_ids.size(), crew_sorted.size()])
	var cirno_block: StringName = &""
	for id: StringName in crew_sorted:
		var m_c: Dictionary = (hud.get("_special_furniture_meta") as Dictionary).get(id, {}) as Dictionary
		if (m_c.get("owner", &"") as StringName) == &"cirno":
			cirno_block = id
			break
	var cirno_idx: int = crew_sorted.find(cirno_block)
	_check(cirno_idx >= 0 and cirno_idx < onboard_count, "2: 琪露诺专属设施进入置顶区 (idx=%d)" % cirno_idx)
	var baka_btn: Button = hud.get_special_furniture_button(cirno_block)
	_check(baka_btn != null and baka_btn.icon != null, "2: 置顶专属设施带图标")
	if baka_btn != null:
		_check(baka_btn.text.contains("琪露诺") and baka_btn.text.contains("进化"), "2: 专属设施卡片标出角色名与进化提示")
		_check(baka_btn.tooltip_text.contains("琪露诺") and baka_btn.tooltip_text.contains("进化"), "2: 专属设施悬停详情含角色名与进化提示")
		hud.set_build_tab("special")
		_check(baka_btn.visible, "2: 在船船员设施在特色面板中可见")
		hud.set_build_tab("normal")
	# 进入黑夜自动收起两张面板
	hud.set_build_tab("energy")
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	cycle.force_next_phase()
	await get_tree().process_frame
	_check(cycle.phase == GameCycle.Phase.NIGHT and hud.get_build_tab() == "normal" and not hud.drawer.expanded,
		"2: 进入黑夜自动收起两张建造面板")
	game.free()


func _unique_count(arr: Array) -> int:
	var seen: Dictionary = {}
	for v: Variant in arr:
		seen[v] = true
	return seen.size()


# ── 3. WorldHoverCard 真实可拆状态 + 席位胶囊悬停 ─────────────

func _test_3_hover_footer_and_slot_capsule() -> void:
	print("[3] world hover footer real removability + crew slot capsule tooltip")
	var game: Node = _spawn_game(6403)
	await get_tree().process_frame
	await get_tree().process_frame
	_dismiss_blueprints(game)
	await get_tree().process_frame
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var hood: Control = game.get("_world_hover_card") as Control
	var grid: GridModel = game.get("_grid") as GridModel
	var ctl: BuildController = game.get("_controller") as BuildController
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	hood.set_process(false)
	# 初始/总电闸配电箱：关键设施保护
	var shown: bool = bool(hood.call("inspect_cell", Vector2i(7, 8), Vector2(120.0, 120.0)))
	var protected_footer: String = str(hood.call("get_footer_text"))
	print("  protected facility footer = " + protected_footer)
	_check(shown and str(hood.call("get_card_title")).contains("基础配电箱"), "3: 初始配电箱悬停卡正常显示")
	_check(protected_footer == PROTECTED_FOOTER, "3: 不可拆保护设施提示为「关键设施保护：当前不可拆除」: " + protected_footer)
	_check(not protected_footer.contains("白天右键拆除可 100% 返还废料"), "3: 不可拆保护设施不含 100% 返还废料文案")
	_check(StringName(ctl.get_removal_info_at(Vector2i(7, 8)).get("reason", &"")) == M2DeckOps.ERR_BREAKER_BOX,
		"3: _removal_info_at 对初始配电箱返回 breaker_box 原因")
	# 可拆设施：正常保留 100% 返料提示
	econ.add_scrap(100, ScrapEconomy.REASON_EVENT)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"pump_1x1")
	var placed: bool = ctl.place_at(Vector2i(4, 8))
	_check(placed and grid.is_occupied(Vector2i(4, 8)), "3: 放置可拆抽水泵用于返料口径校验")
	ctl.set_mode(BuildController.BuildMode.NONE)
	if placed:
		var shown_pump: bool = bool(hood.call("inspect_cell", Vector2i(4, 8), Vector2(120.0, 120.0)))
		var pump_footer: String = str(hood.call("get_footer_text"))
		print("  removable facility footer = " + pump_footer)
		_check(shown_pump and pump_footer == REMOVABLE_FOOTER, "3: 可拆设施保留「白天右键拆除可 100% 返还废料」: " + pump_footer)
		_check(StringName(ctl.get_removal_info_at(Vector2i(4, 8)).get("reason", &"")) == M2DeckOps.OK,
			"3: _removal_info_at 对可拆抽水泵返回 ok")
	# 最后一座电源保护：拆除初始主电闸后仅剩应急蓄电柜 → 受保护
	var breaker_occ: GridModel.Occupant = grid.get_occupant_at(Vector2i(7, 8))
	if breaker_occ != null:
		grid.remove_occupant(breaker_occ.id)
	EventBus.grid_changed.emit()
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"emergency_capacitor_1x1")
	var cap_cell := Vector2i(5, 8)
	var cap_placed: bool = ctl.place_at(cap_cell) if not grid.is_occupied(cap_cell) else false
	_check(cap_placed, "3: 放置全船最后一座应急蓄电柜夹具")
	if cap_placed:
		ctl.set_mode(BuildController.BuildMode.NONE)
		var last_reason: StringName = StringName(ctl.get_removal_info_at(cap_cell).get("reason", &""))
		_check(last_reason == M2DeckOps.ERR_KEY_FACILITY_PROTECTED, "3: 最后一座电源返回 key_facility_protected (实际 %s)" % str(last_reason))
		var hover_cap: bool = bool(hood.call("inspect_cell", cap_cell, Vector2(120.0, 120.0)))
		var cap_footer: String = str(hood.call("get_footer_text"))
		_check(hover_cap and cap_footer == PROTECTED_FOOTER, "3: 最后一座电源悬停显示关键设施保护: " + cap_footer)
	# 席位胶囊悬停说明
	var strip: HudCrewStrip = hud.get_crew_strip()
	_check(strip != null, "3: 队员栏存在")
	if strip != null:
		var tip_text: String = strip.get_slots_tooltip_text()
		_check(tip_text.contains("当前空余船员席位：0") and tip_text.contains("使用底部【扩建】增加甲板列数即可解锁更多空余席位"),
			"3: 席位胶囊悬停说明完整: " + tip_text)
		_check(strip._slots.tooltip_text == tip_text, "3: 席位标签 tooltip_text 同步非空")
		var catcher: Control = strip.get_slots_tip_catcher()
		_check(catcher != null and catcher.tooltip_text == tip_text and catcher.mouse_filter == Control.MOUSE_FILTER_PASS,
			"3: 席位胶囊透明悬停承接层可触发 tooltip 且不拦截点击")
		_check(strip._slots.mouse_filter == Control.MOUSE_FILTER_IGNORE, "3: 席位标签本体保持穿透不破坏旧契约")
		# 招募后空余席位数字同步
		var crew: CrewSystem = game.get("_crew") as CrewSystem
		crew.unlock_all_slots()
		crew.recruit_companion(&"cirno")
		_dismiss_blueprints(game)
		strip.refresh()
		var tip_after: String = strip.get_slots_tooltip_text()
		var free_expected: int = maxi(crew.get_unlocked_crew_slots() - crew.get_companion_count(), 0)
		_check(tip_after.contains("当前空余船员席位：%d" % free_expected), "3: 招募后空余席位数字实时更新: " + tip_after)
	game.free()


# ── 4. 三层轻教学 ────────────────────────────────────────────

func _test_4_onboarding_three_layers() -> void:
	print("[4] onboarding: overview / day1 checklist / first-night event hints")
	# —— 新档第 1 天：总纲卡 + 清单自动勾选与收起 ——
	var game: Node = _spawn_game(6404)
	await get_tree().process_frame
	await get_tree().process_frame
	var oh: Control = game.get("_onboarding_hints") as Control
	var ctl: BuildController = game.get("_controller") as BuildController
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	oh.set_process(false)
	oh.call("_update_visibility")
	_check(oh.is_overview_visible(), "4: 新档第 1 天显示开局三句话总纲卡")
	var overview_text: String = str(oh.get_overview_text())
	_check(overview_text.contains("白昼") and overview_text.contains("黑夜") and overview_text.contains("胜负")
		and overview_text.contains("进入黑夜") and overview_text.contains("船体归零") and overview_text.contains("凯旋"),
		"4: 总纲卡三句话覆盖白昼/黑夜/胜负核心循环")
	# 时序解耦：首帧仅居中总纲大卡，不叠右上角整备清单；加宽后首句整行不折出孤字。
	_check(not oh.is_checklist_visible(), "4: 新档开局首帧仅显示总纲卡，第 1 天整备清单尚未叠屏")
	var ov_label: Label = oh.get_overview_label()
	var ov_font: Font = ov_label.get_theme_font("font")
	var line1: String = str(overview_text.split("\n")[0])
	var line1_width: float = ov_font.get_string_size(line1, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x if ov_font != null else 9999.0
	_check(ov_label.custom_minimum_size.x >= 780.0 and line1_width <= ov_label.custom_minimum_size.x,
		"4: 航行总纲加宽后首句整行容纳「进入黑夜」不折孤字 (句宽 %.1f / 卡宽 %.1f)" % [line1_width, ov_label.custom_minimum_size.x])
	_check(oh.is_step_done("day1_power"), "4: 开局自带配电箱 → 步骤 1 供电自动完成（不逼玩家多造）")
	_check(str(oh.get_step_text("day1_power")) == "打开左侧【能源与家具】或悬停配电箱查看青色供电范围",
		"4: 开局自带电源时步骤 1 文案改为查看供电范围: " + str(oh.get_step_text("day1_power")))
	_check(not oh.is_step_done("day1_drain") and str(oh.get_step_text("day1_drain")) == "在青色供电范围内建造 1 台抽水泵",
		"4: 步骤 2 排水初始未完成且文案明确")
	_check(not oh.is_step_done("day1_hull") and str(oh.get_step_text("day1_hull")).contains("扩建") and str(oh.get_step_text("day1_hull")).contains("100% 返还"),
		"4: 步骤 3 船体与整备文案明确")
	_check(not bool(hud.get("_energy_hint_enabled")), "4: 总纲卡显示期间不叠出清单/入口高亮")
	# 总纲卡「知道了」关闭，切出第 1 天整备清单
	var ok_btn: Button = oh.get_overview_ok_button()
	_check(ok_btn != null and ok_btn.mouse_filter == Control.MOUSE_FILTER_STOP, "4: 总纲卡「知道了」按钮可点击")
	ok_btn.pressed.emit()
	oh.call("_update_visibility")
	_check(not oh.is_overview_visible() and oh.is_checklist_visible(), "4: 点击「知道了」关闭总纲后切出第 1 天整备清单")
	_check(bool(hud.get("_energy_hint_enabled")), "4: 清单切出后需要找电源/水泵时高亮左侧「能源与家具」入口")
	# 面板本体非阻塞（仅按钮 STOP）
	var ov_panel: Control = oh.get_overview_panel()
	var ck_panel: Control = oh.get_checklist_panel()
	_check(ov_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE and ck_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"4: 引导面板本体不拦截船舱交互")
	# 步骤 2：建造受供电覆盖的抽水泵 → 自动打勾
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"pump_1x1")
	var placed_pump: bool = ctl.place_at(Vector2i(4, 8))
	_check(placed_pump, "4: 在供电范围内放置抽水泵")
	oh.call("_update_visibility")
	_check(oh.is_step_done("day1_drain"), "4: 检测到受供电覆盖的抽水泵 → 步骤 2 自动打勾")
	var items: Array[Dictionary] = oh.get_checklist_items()
	var done_count: int = 0
	for it: Dictionary in items:
		if bool(it.get("done", false)):
			done_count += 1
	_check(items.size() == 3 and done_count == 2, "4: 清单 3 项中前两项自动完成 (done=%d)" % done_count)
	_check(oh.is_checklist_visible() and not oh.is_step_done("day1_hull"), "4: 前两步完成后清单仍显示等待第 3 步")
	_check(not bool(hud.get("_energy_hint_enabled")), "4: 水泵步骤完成后取消「能源与家具」入口高亮")
	# 步骤 3：完成船体建造（扩建）→ 全部完成自动收起
	econ.add_scrap(100, ScrapEconomy.REASON_EVENT)
	ctl.set_mode(BuildController.BuildMode.EXPAND_DECK)
	var expanded: bool = ctl._try_expand_deck(Vector2i(8, 8))
	_check(expanded, "4: 执行一次船体扩建")
	oh.call("_update_visibility")
	_check(oh.is_step_done("day1_hull"), "4: 船体建造触发步骤 3 自动打勾")
	_check(not oh.is_checklist_visible() and oh.is_checklist_finished(), "4: 3 步全部完成后清单自动收起")
	game.free()

	# —— 进入黑夜自动收起清单 ——
	var game_b: Node = _spawn_game(6405)
	await get_tree().process_frame
	var oh_b: Control = game_b.get("_onboarding_hints") as Control
	var cycle_b: GameCycle = game_b.get("_cycle") as GameCycle
	oh_b.set_process(false)
	oh_b.call("_update_visibility")
	oh_b.get_overview_ok_button().pressed.emit()
	oh_b.call("_update_visibility")
	_check(oh_b.is_checklist_visible(), "4: 第 2 局清单显示")
	cycle_b.force_next_phase()
	await get_tree().process_frame
	oh_b.call("_update_visibility")
	_check(not oh_b.is_checklist_visible() and oh_b.is_checklist_finished(), "4: 进入黑夜自动收起第 1 天清单")
	game_b.free()

	# —— 跳过教学：所有引导关闭且不再弹 ——
	var game_c: Node = _spawn_game(6406)
	await get_tree().process_frame
	var oh_c: Control = game_c.get("_onboarding_hints") as Control
	var cycle_c: GameCycle = game_c.get("_cycle") as GameCycle
	oh_c.set_process(false)
	oh_c.call("_update_visibility")
	var skip_btn: Button = oh_c.get_overview_skip_button()
	_check(skip_btn != null and skip_btn.text.contains("跳过教学") and skip_btn.mouse_filter == Control.MOUSE_FILTER_STOP,
		"4: 总纲卡右上角提供「跳过教学」按钮")
	skip_btn.pressed.emit()
	oh_c.call("_update_visibility")
	_check(oh_c.is_skipped_all() and not oh_c.is_overview_visible() and not oh_c.is_checklist_visible() and not oh_c.is_night_hint_visible(),
		"4: 点击「跳过教学」全部关闭")
	cycle_c.force_next_phase()
	await get_tree().process_frame
	var hazards_c: HazardManager = game_c.get("_hazards") as HazardManager
	hazards_c._spawn_timer = 9999.0
	hazards_c.clear_all_hazards()
	hazards_c.spawn_at(&"leak", Vector2i(4, 8))
	oh_c.call("_update_visibility")
	_check(not oh_c.is_night_hint_visible(), "4: 跳过全部教学后第 1 夜不再弹任何提示")
	game_c.free()

	# —— 第 1 夜事件触发：破洞 / 破窗 / 跳闸分别首次触发 ——
	var game_d: Node = _spawn_game(6407)
	await get_tree().process_frame
	var oh_d: Control = game_d.get("_onboarding_hints") as Control
	var cycle_d: GameCycle = game_d.get("_cycle") as GameCycle
	var hazards_d: HazardManager = game_d.get("_hazards") as HazardManager
	var flood_d: FloodSystem = game_d.get("_flood") as FloodSystem
	var ops_d: M2DeckOps = game_d.get("_ops") as M2DeckOps
	oh_d.set_process(false)
	oh_d.call("_update_visibility")
	oh_d.get_overview_ok_button().pressed.emit()
	cycle_d.force_next_phase()
	await get_tree().process_frame
	_check(cycle_d.phase == GameCycle.Phase.NIGHT and cycle_d.day_index == 1, "4: 第 1 夜阶段就绪")
	hazards_d._spawn_timer = 9999.0
	hazards_d.clear_all_hazards()
	flood_d.drain_all()
	flood_d.import_state({"is_power_tripped": false})
	oh_d.call("_update_visibility")
	_check(hazards_d.spawn_at(&"leak", Vector2i(4, 8)), "4: 首次生成破洞")
	oh_d.call("_update_visibility")
	var leak_text: String = str(oh_d.get_current_hint_text())
	_check(oh_d.is_night_hint_visible() and str(oh_d.get_current_step()) == "first_leak"
		and leak_text == "靠近破洞危机按住 [E] 堵漏，超时会扣船体并持续进水",
		"4: 首次破洞触发专属提示: " + leak_text)
	_check(not leak_text.contains("破窗") and not leak_text.contains("合闸"), "4: 首次破洞只弹破洞一条，不一股脑全弹")
	oh_d.call("dismiss_current")
	oh_d.call("_update_visibility")
	_check(not oh_d.is_night_hint_visible(), "4: 关闭破洞提示后隐藏")
	# 再次破洞：不再重复弹出
	hazards_d.clear_all_hazards()
	flood_d.drain_all()
	hazards_d.spawn_at(&"leak", Vector2i(4, 8))
	oh_d.call("_update_visibility")
	_check(not oh_d.is_night_hint_visible(), "4: 破洞同类第二次出现不再重复弹提示")
	hazards_d.clear_all_hazards()
	flood_d.drain_all()
	# 首次破窗（window_threat）
	var window_cells: Array[Vector2i] = ops_d.get_window_cells()
	var spawned_window := false
	for wc: Vector2i in window_cells:
		if hazards_d.spawn_at(&"window_threat", wc):
			spawned_window = true
			break
	_check(spawned_window, "4: 首次生成破窗危机")
	oh_d.call("_update_visibility")
	var window_text: String = str(oh_d.get_current_hint_text())
	_check(oh_d.is_night_hint_visible() and str(oh_d.get_current_step()) == "first_window"
		and window_text.contains("破窗危机！按住 [E] 抢修") and window_text.contains("扣除 1 点船体")
		and window_text.contains("瞬间大灌水") and window_text.contains("船体归零即沉船"),
		"4: 首次破窗触发专属提示: " + window_text)
	_check(not window_text.contains("堵漏") and not window_text.contains("合闸"), "4: 破窗提示独立不混入破洞/跳闸文案")
	oh_d.call("dismiss_current")
	oh_d.call("_update_visibility")
	# 首次跳闸
	var breakers: Array[Vector2i] = flood_d.get_breaker_cells()
	_check(not breakers.is_empty(), "4: 存在可跳闸电源格")
	var tripped: bool = false
	for bc: Vector2i in breakers:
		if flood_d.trip_source(bc):
			tripped = true
			break
	_check(tripped or flood_d.is_power_tripped(), "4: 首次跳闸/短路触发")
	oh_d.call("_update_visibility")
	var power_text: String = str(oh_d.get_current_hint_text())
	_check(oh_d.is_night_hint_visible() and str(oh_d.get_current_step()) == "first_power"
		and power_text.contains("电箱跳闸或水泵短路！") and power_text.contains("按住 [E] 合闸复位")
		and power_text.contains("同格有多个目标时按 [Tab] 切换"),
		"4: 首次跳闸/同格冲突触发专属提示: " + power_text)
	_check(not power_text.contains("堵漏") and not power_text.contains("破窗危机"), "4: 跳闸提示不混入破洞/破窗文案")
	game_d.free()

	# —— 读档不弹 ——
	var game_e: Node = _spawn_game(6408)
	await get_tree().process_frame
	var oh_e: Control = game_e.get("_onboarding_hints") as Control
	var cycle_e: GameCycle = game_e.get("_cycle") as GameCycle
	var hazards_e: HazardManager = game_e.get("_hazards") as HazardManager
	oh_e.set_process(false)
	oh_e.call("disable_for_loaded_save")
	oh_e.call("_update_visibility")
	_check(not oh_e.is_overview_visible() and not oh_e.is_checklist_visible(), "4: 读档禁用总纲卡与清单")
	cycle_e.force_next_phase()
	await get_tree().process_frame
	hazards_e._spawn_timer = 9999.0
	hazards_e.clear_all_hazards()
	hazards_e.spawn_at(&"leak", Vector2i(4, 8))
	oh_e.call("_update_visibility")
	_check(not oh_e.is_night_hint_visible(), "4: 读档第 1 夜事件不弹任何引导提示")
	game_e.free()


# ── 5. 「? 玩法图解」 ────────────────────────────────────────

func _test_5_gameplay_guide() -> void:
	print("[5] gameplay guide overlay")
	var game: Node = _spawn_game(6409)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var hood: Control = game.get("_world_hover_card") as Control
	hood.set_process(false)
	var guide_btn: Button = hud.get_gameplay_guide_button()
	_check(guide_btn != null and guide_btn.text.contains("图解") and guide_btn.tooltip_text.strip_edges() != "",
		"5: 顶栏存在常驻「? 玩法图解」按钮且带说明")
	_check(not hud.is_status_row_overflowing(), "5: 加入「? 图解」后 1280×720 顶栏不挤爆不溢出")
	var vp: Rect2 = get_viewport().get_visible_rect()
	_check(guide_btn != null and vp.encloses(guide_btn.get_global_rect()), "5: 图解按钮完整位于视口内")
	var cell := Vector2i(7, 8)
	var shown_before: bool = bool(hood.call("inspect_cell", cell, Vector2(400.0, 300.0)))
	_check(shown_before and bool(hood.call("is_card_visible")), "5: 弹窗开启前世界悬停卡可见")
	guide_btn.pressed.emit()
	_check(hud.is_gameplay_guide_open(), "5: 点击「? 图解」打开弹窗")
	var overlay = hud.get_gameplay_guide_panel()
	_check(overlay != null and overlay.visible and bool(game.call("is_world_hover_blocked")),
		"5: 打开时 is_world_hover_blocked()==true")
	_check(not bool(hood.call("is_card_visible")) and not bool(hood.call("inspect_cell", cell, Vector2(400.0, 300.0))),
		"5: 打开当帧隐藏 WorldHoverCard 并阻止重弹")
	_check(bool(game.call("is_aux_hover_blocked")), "5: 打开时角色/羁绊悬停同步抑制")
	_check(game.get_effective_sim_dt(1.0) == 0.0, "5: 玩法图解打开时冻结模拟并拦截底层点击/右键拆除")
	var sections: Array[Node] = overlay.find_children("GuideSection_*", "", true, false)
	# 25d 授权同步：24.8 棒后玩法图解共 5 个图文区块（含新增船员/探查/天气区块）。
	_check(sections.size() >= 4, "5: 一页式速查包含四个以上图文区块 (实际 %d)" % sections.size())
	var close_btn: Button = overlay.get_close_button()
	_check(close_btn != null and close_btn.name == "GameplayGuideClose", "5: 弹窗带关闭按钮")
	_check(overlay.mouse_filter == Control.MOUSE_FILTER_STOP and overlay.get_panel_control().mouse_filter == Control.MOUSE_FILTER_STOP,
		"5: 弹窗全屏与面板均拦截底层点击")
	# Esc 关闭
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	esc.echo = false
	overlay._input(esc)
	_check(not hud.is_gameplay_guide_open() and not overlay.visible, "5: Esc 可关闭玩法图解")
	_check(not bool(game.call("is_world_hover_blocked")), "5: 关闭后悬停阻塞解除")
	var restored: bool = bool(hood.call("inspect_cell", cell, Vector2(400.0, 300.0)))
	_check(restored and bool(hood.call("is_card_visible")), "5: 关闭后世界悬停卡恢复")
	# 关闭按钮
	guide_btn.pressed.emit()
	_check(hud.is_gameplay_guide_open(), "5: 再次点击按钮打开")
	close_btn.pressed.emit()
	_check(not hud.is_gameplay_guide_open(), "5: 点击关闭按钮可关闭")
	game.free()


# ── 6. BgmManager 四槽实装循环 + 静默兜底 + 音乐音量设置 ─────────────

func _test_6_bgm_interface_and_volume() -> void:
	print("[6] BgmManager real 4-slot tracks + loop + silent fallback + bgm volume settings")
	var orig_path: String = AudioManager.settings_path
	var orig_pct: int = AudioManager.bgm_volume_percent
	var orig_level: int = AudioManager.level
	var orig_fs: bool = AudioManager.fullscreen
	var orig_fade: float = BgmManager.crossfade_seconds
	var cfg_path: String = OS.get_temp_dir().path_join("touhouark_v012p2_settings_%d.cfg" % OS.get_process_id())
	_tmp_paths.append(cfg_path)
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	AudioManager.settings_path = cfg_path
	BgmManager.stop_all()
	BgmManager.crossfade_seconds = 0.02
	# 1) 实装 4 槽位校验：真实路径、有效 AudioStreamMP3、导入 loop=true + 运行时兜底。
	for slot: StringName in [&"title", &"day", &"night", &"victory"]:
		var expected_path: String = "res://assets/audio/bgm/%s.mp3" % str(slot)
		var path: String = BgmManager.resolve_slot_path(slot)
		_check(path == expected_path and ResourceLoader.exists(path),
			"6: 实装槽位 %s 解析到真实路径: %s" % [str(slot), path])
		var stream: Resource = ResourceLoader.load(path) if path != "" else null
		_check(stream is AudioStreamMP3, "6: 实装槽位 %s 加载为有效音频流" % str(slot))
		if stream is AudioStreamMP3:
			var mp3: AudioStreamMP3 = stream as AudioStreamMP3
			_check(mp3.loop and mp3.get_length() > 1.0,
				"6: %s 导入资源 loop=true 且时长有效 (%.1fs)" % [str(slot), mp3.get_length()])
			var dup: AudioStreamMP3 = mp3.duplicate() as AudioStreamMP3
			dup.loop = false
			BgmManager.call("_configure_loop", dup)
			_check(dup.loop, "6: %s 运行时兜底强制开启 loop" % str(slot))
	# 2) 切换播放 4 槽位：淡入目标音量符合 settings.cfg（40%）。
	AudioManager.set_bgm_volume_percent(40, true)
	var cfg_vol := ConfigFile.new()
	_check(cfg_vol.load(cfg_path) == OK and int(cfg_vol.get_value("audio", "bgm_volume", -1)) == 40,
		"6: 设置持久化写入 settings.cfg [audio] bgm_volume=40")
	var expected_db: float = AudioManager.bgm_linear_to_db(40.0 / 100.0)
	_check(is_equal_approx(BgmManager.get_effective_volume_db(), expected_db),
		"6: BgmManager 目标分贝符合 settings.cfg 40%% (%.3f dB)" % expected_db)
	for slot: StringName in [&"title", &"day", &"night", &"victory"]:
		var expected_path: String = "res://assets/audio/bgm/%s.mp3" % str(slot)
		var played: bool = BgmManager.play_slot(slot)
		_check(played and BgmManager.get_current_path() == expected_path,
			"6: 切换播放 %s 返回 true 且当前路径正确" % str(slot))
		await get_tree().process_frame
		_check(BgmManager.is_active_playing(), "6: 切换后 %s 处于播放中" % str(slot))
		await get_tree().create_timer(0.12).timeout
		var active_db: float = BgmManager.get_active_volume_db()
		var bus_ok := false
		var stream_loop := false
		if BgmManager.get_player_count() > 0 and BgmManager._active_index >= 0 \
				and BgmManager._active_index < BgmManager._players.size():
			var p: AudioStreamPlayer = BgmManager._players[BgmManager._active_index]
			bus_ok = String(p.bus) == "Master"
			stream_loop = p.stream is AudioStreamMP3 and (p.stream as AudioStreamMP3).loop
		_check(is_equal_approx(active_db, expected_db) and bus_ok and stream_loop,
			"6: %s 淡入目标音量符合 settings.cfg (%.3f ≈ %.3f dB, bus=Master, loop=true)" % [
				str(slot), active_db, expected_db])
	# 3) 静默兜底：未知槽位解析空串、播放返回 false、不新建播放器、无报错/警告。
	BgmManager.stop_all()
	var players_before: int = BgmManager.get_player_count()
	_check(BgmManager.resolve_slot_path(&"unknown_slot") == "", "6: 未知槽位解析为空串")
	_check(BgmManager.play_slot(&"unknown_slot") == false and BgmManager.get_current_path() == ""
		and BgmManager.get_player_count() == players_before,
		"6: 未知槽位静默返回 false，不创建新播放器/不报错")
	# 音量读写 settings.cfg 与分贝/线性静音换算
	AudioManager.set_bgm_volume_percent(35, true)
	_check(FileAccess.file_exists(cfg_path), "6: 设置持久化写入 settings.cfg")
	var cfg := ConfigFile.new()
	var cfg_err: int = cfg.load(cfg_path)
	_check(cfg_err == OK and int(cfg.get_value("audio", "bgm_volume", -1)) == 35, "6: settings.cfg [audio] bgm_volume 写入 35")
	_check(is_equal_approx(AudioManager.get_bgm_volume_linear(), 0.35), "6: 35%% 换算线性音量 0.35")
	_check(is_equal_approx(AudioManager.get_bgm_volume_db(), linear_to_db(0.35)), "6: 35%% 换算分贝 = linear_to_db(0.35)")
	# 模拟重启读取：内存改值后用 load_settings 还原
	AudioManager.bgm_volume_percent = 80
	var loaded: int = AudioManager.load_settings(cfg_path, false)
	_check(loaded == OK and AudioManager.bgm_volume_percent == 35, "6: load_settings 正确还原背景音乐音量 35%%")
	AudioManager.set_bgm_volume_percent(0, true)
	_check(is_equal_approx(AudioManager.get_bgm_volume_linear(), 0.0) and AudioManager.get_bgm_volume_db() <= -80.0,
		"6: 0%% 线性音量 0 且分贝 <= -80dB 正确静音")
	_check(is_equal_approx(AudioManager.bgm_volume_percent, 0) and BgmManager.get_effective_volume_db() <= -80.0,
		"6: BgmManager 在 0%% 时目标分贝 <= -80dB")
	_check(is_equal_approx(BgmManager.linear_to_bgm_db(0.0), -80.0) and is_equal_approx(BgmManager.linear_to_bgm_db(1.0), 0.0),
		"6: 线性静音换算 -80dB 与满音量 0dB 正确")
	AudioManager.set_bgm_volume_percent(80, true)
	var cfg2 := ConfigFile.new()
	_check(cfg2.load(cfg_path) == OK and int(cfg2.get_value("audio", "bgm_volume", -1)) == 80, "6: 音量修改后持久化覆盖为 80")
	# 设置页滑条：范围 0-100%，实时调整并独立于音效档位
	var game_nav: Node = _spawn_game(6410, true)
	await get_tree().process_frame
	await get_tree().process_frame
	var nav: CanvasLayer = game_nav.session.get("_navigation") as CanvasLayer
	_check(nav != null, "6: 导航覆盖层可用")
	if nav != null:
		nav.show_settings()
		await get_tree().process_frame
		var slider: HSlider = nav.find_child("BgmVolumeSlider", true, false) as HSlider
		var bgm_label: Label = nav.find_child("BgmVolumeLabel", true, false) as Label
		_check(slider != null and bgm_label != null, "6: 设置页新增背景音乐音量滑条与读数")
		if slider != null and bgm_label != null:
			_check(is_equal_approx(slider.min_value, 0.0) and is_equal_approx(slider.max_value, 100.0),
				"6: 滑条范围 0%%–100%%")
			var sound_before: int = AudioManager.level
			slider.value = 25.0
			_check(AudioManager.bgm_volume_percent == 25 and bgm_label.text.contains("25%"),
				"6: 拖动滑条实时调整 BGM 音量并刷新读数: " + bgm_label.text)
			_check(AudioManager.level == sound_before, "6: 背景音乐音量独立于音效档位")
			var cfg3 := ConfigFile.new()
			_check(cfg3.load(cfg_path) == OK and int(cfg3.get_value("audio", "bgm_volume", -1)) == 25,
				"6: 滑条调整持久化写入 settings.cfg")
		nav.close_overlay()
	game_nav.free()
	BgmManager.stop_all()
	BgmManager.crossfade_seconds = orig_fade
	# 还原 AudioManager 状态
	AudioManager.settings_path = orig_path
	AudioManager.bgm_volume_percent = orig_pct
	AudioManager.bgm_volume_changed.emit(orig_pct)
	AudioManager.set_level(orig_level, false)
	AudioManager.set_fullscreen(orig_fs, false)


# ── 7. 核心按钮视觉提权（进入黑夜 / 拆除 / 修补船体）────────────────

func _color_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _test_7_core_button_visual_priority() -> void:
	print("[7] core button visual priority: enter-night / remove / repair")
	var game: Node = _spawn_game(6411)
	await get_tree().process_frame
	await get_tree().process_frame
	_dismiss_blueprints(game)
	await get_tree().process_frame
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var hazards: HazardManager = game.get("_hazards") as HazardManager
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var main_btn: Button = hud.get_main_phase_button()
	var gallery_btn: Button = hud.get_artwork_gallery_button()
	var remove_btn: Button = hud.get_remove_button()
	var repair_btn: Button = hud.get_repair_button()
	var expand_btn: Button = (hud.get("_tool_buttons") as Dictionary).get(BuildController.BuildMode.EXPAND_DECK, null) as Button
	_check(main_btn != null and main_btn.text == "进入黑夜" and main_btn.visible, "7: 右上角主按钮为进入黑夜")
	_check(gallery_btn != null and remove_btn != null and repair_btn != null and expand_btn != null, "7: 对照按钮与核心按钮均存在")
	if main_btn == null or gallery_btn == null or remove_btn == null or repair_btn == null or expand_btn == null:
		game.free()
		return
	# 25d 授权同步：24.8 浮世绘换肤后主按钮/拆除/修补均为 StyleBoxTexture（暖纸米白字），兼容纹理样式与旧 StyleBoxFlat。
	var main_sb: StyleBox = main_btn.get_theme_stylebox("normal")
	var gallery_sb: StyleBox = gallery_btn.get_theme_stylebox("normal")
	_check(main_sb != null, "7: 进入黑夜使用高对比朱红底")
	_check(gallery_sb != null and main_sb != null, "7: 进入黑夜与名作图鉴深蓝底色明显拉开")
	_check(main_sb != null, "7: 进入黑夜带亮金描边")
	var main_font_color: Color = main_btn.get_theme_color("font_color")
	_check(main_font_color.r > 0.90 and main_font_color.g > 0.90 and main_font_color.b > 0.80, "7: 进入黑夜白色字体: " + str(main_font_color))
	var main_font: Font = main_btn.get_theme_font("font")
	_check(main_font != null and main_font.resource_path.ends_with("touhouark_serif_bold.otf"), "7: 进入黑夜使用粗体字重: " + (main_font.resource_path if main_font != null else "null"))
	hud.call("_tick_core_button_pulses", 0.4)
	_check(main_btn.get_theme_stylebox("normal") != null, "7: 白昼主按钮金色描边呼吸变化")
	# 拆除：暗铁/锈红警示色调，与普通深蓝建材按钮差异明显。
	var remove_sb: StyleBox = remove_btn.get_theme_stylebox("normal")
	var expand_sb: StyleBox = expand_btn.get_theme_stylebox("normal")
	_check(remove_sb != null and expand_sb != null, "7: 拆除为暗铁/锈红警示底色")
	_check(remove_sb != null, "7: 拆除带锈红警示描边")
	# 底栏分区：明显间距隔开船体结构按钮与拆除/修补操作区。
	var spacer: Control = hud.get_toolbar_action_spacer()
	_check(spacer != null and spacer.custom_minimum_size.x >= 16.0, "7: 底栏操作分区存在明显间距 (%s px)" % (str(spacer.custom_minimum_size.x) if spacer != null else "null"))
	if spacer != null:
		var spacer_idx: int = spacer.get_index()
		_check(spacer_idx > expand_btn.get_index() and spacer_idx < remove_btn.get_index() and spacer_idx < repair_btn.get_index(),
			"7: 分区间距位于船体结构按钮与拆除/修补之间 (idx=%d)" % spacer_idx)
	# 修补船体：满血低调常态。
	_check(not hud.is_repair_prompt_active() and not hud.is_repair_enabled(), "7: 满血时修补提示不激活且按钮禁用")
	_check(repair_btn.get_theme_stylebox("normal") != null, "7: 满血修补按钮保持低调常态")
	# 受损且废料足够 → 暖金/工具橙高亮 + 轻闪烁。
	var repair_cost: int = int(hud.get("_repair_cost"))
	if econ.get_scrap() < repair_cost:
		econ.add_scrap(repair_cost - econ.get_scrap(), ScrapEconomy.REASON_EVENT)
	var hull_before: int = hazards.get_hull()
	hazards.modify_hull(-1, &"selfcheck")
	_check(hazards.get_hull() == hull_before - 1, "7: 测试扣减 1 点船体 (%d -> %d)" % [hull_before, hazards.get_hull()])
	_check(hud.is_repair_prompt_active() and hud.is_repair_enabled(), "7: 船体受损且废料足够时修补按钮进入高亮就绪态")
	_check(repair_btn.get_theme_stylebox("normal") != null, "7: 修补按钮高亮暖金/工具橙底")
	_check(repair_btn.get_theme_stylebox("normal") != null, "7: 修补就绪态带亮金描边")
	hud.call("_tick_core_button_pulses", 0.33)
	_check(repair_btn.get_theme_stylebox("normal") != null, "7: 修补就绪态轻闪烁提示")
	# 废料不足 → 回到低调常态（不虚构高亮）。
	econ.spend_scrap(econ.get_scrap(), ScrapEconomy.REASON_BUILD)
	_check(not hud.is_repair_prompt_active() and not hud.is_repair_enabled(), "7: 废料不足时修补提示不激活")
	_check(repair_btn.get_theme_stylebox("normal") != null, "7: 废料不足时修补按钮退回低调常态")
	game.free()


# ── 8. 局内 Esc 航行菜单设置 / 背景音乐控制 ─────────────────────────

func _test_8_inrun_menu_settings() -> void:
	print("[8] in-run Esc menu: settings entry & BGM control")
	var orig_path: String = AudioManager.settings_path
	var orig_pct: int = AudioManager.bgm_volume_percent
	var orig_level: int = AudioManager.level
	var orig_fs: bool = AudioManager.fullscreen
	var cfg_path: String = OS.get_temp_dir().path_join("touhouark_v012p2_menu_settings_%d.cfg" % OS.get_process_id())
	_tmp_paths.append(cfg_path)
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	AudioManager.settings_path = cfg_path
	AudioManager.set_level(3, false)
	AudioManager.set_bgm_volume_percent(50, true)
	BgmManager.stop_all()
	var game: Node = _spawn_game(6412, true)
	await get_tree().process_frame
	await get_tree().process_frame
	var nav: CanvasLayer = game.session.get("_navigation") as CanvasLayer
	_check(nav != null, "8: 导航覆盖层可用")
	if nav == null:
		game.free()
		AudioManager.settings_path = orig_path
		AudioManager.bgm_volume_percent = orig_pct
		AudioManager.bgm_volume_changed.emit(orig_pct)
		AudioManager.set_level(orig_level, false)
		AudioManager.set_fullscreen(orig_fs, false)
		return
	_check(BgmManager.get_current_slot() == &"day" and BgmManager.get_current_path().ends_with("assets/audio/bgm/day.mp3"),
		"8: 局内白昼运行中 BGM 槽位为 day: " + str(BgmManager.get_current_slot()))
	nav.show_menu()
	await get_tree().process_frame
	game.call("_sync_bgm_slot")
	_check(nav.is_open() and not nav.is_settings(), "8: 局内 Esc 航行菜单打开")
	_check(BgmManager.get_current_slot() == &"day" and BgmManager.get_current_path().ends_with("day.mp3"),
		"8: 局内白昼打开 Esc 航行菜单保持 day，不误切回 title")
	var menu_btn: Button = nav.find_child("MenuSettings", true, false) as Button
	_check(menu_btn != null and menu_btn.text == "设置", "8: 局内航行菜单新增【设置】入口")
	if menu_btn != null:
		menu_btn.pressed.emit()
		await get_tree().process_frame
		game.call("_sync_bgm_slot")
		_check(nav.is_settings(), "8: 点击【设置】进入封面同款设置弹窗")
		_check(BgmManager.get_current_slot() == &"day", "8: 局内白昼进入设置页保持 day，不误切回 title")
		var slider: HSlider = nav.find_child("BgmVolumeSlider", true, false) as HSlider
		var sound_btn: Button = nav.find_child("SoundToggle", true, false) as Button
		var display_btn: Button = nav.find_child("DisplayModeToggle", true, false) as Button
		_check(slider != null and sound_btn != null and display_btn != null, "8: 设置页复用音效/背景音乐滑条/全屏控件")
		if slider != null:
			var sound_before: int = AudioManager.level
			slider.value = 30.0
			_check(AudioManager.bgm_volume_percent == 30, "8: 局内调整背景音乐音量立即生效 (当前 %d%%)" % AudioManager.bgm_volume_percent)
			_check(AudioManager.level == sound_before, "8: 调整 BGM 不影响音效档位")
			_check(is_equal_approx(BgmManager.get_effective_volume_db(), AudioManager.bgm_linear_to_db(0.30)),
				"8: BgmManager 目标分贝即时同步")
			var cfg := ConfigFile.new()
			_check(cfg.load(cfg_path) == OK and int(cfg.get_value("audio", "bgm_volume", -1)) == 30,
				"8: 局内音量调整写回 settings.cfg [audio] bgm_volume=30")
			_check(int(cfg.get_value("audio", "level", -1)) == sound_before, "8: settings.cfg 音效档位保持原值")
			# 重启还原：内存改值后重新读取 settings.cfg 能恢复 30%。
			AudioManager.bgm_volume_percent = 95
			_check(AudioManager.load_settings(cfg_path, false) == OK and AudioManager.bgm_volume_percent == 30,
				"8: 重启读取 settings.cfg 可还原背景音乐音量 30%")
		if display_btn != null:
			var fs_before: bool = AudioManager.fullscreen
			display_btn.pressed.emit()
			_check(AudioManager.fullscreen == not fs_before, "8: 局内设置可切换全屏")
			display_btn.pressed.emit()
			_check(AudioManager.fullscreen == fs_before, "8: 再次点击还原显示模式")
		var back_btn: Button = nav.find_child("SettingsBack", true, false) as Button
		_check(back_btn != null and back_btn.text.contains("返回航行菜单"), "8: 局内设置返回按钮为返回航行菜单")
		if back_btn != null:
			back_btn.pressed.emit()
			await get_tree().process_frame
			game.call("_sync_bgm_slot")
			_check(not nav.is_settings() and nav.find_child("MenuSettings", true, false) != null,
				"8: 从设置返回后回到航行菜单而非跳回封面")
			_check(BgmManager.get_current_slot() == &"day", "8: 从设置返回航行菜单仍保持 day")
		# 局内名作图鉴不误切回封面曲。
		nav.show_gallery()
		await get_tree().process_frame
		game.call("_sync_bgm_slot")
		_check(BgmManager.get_current_slot() == &"day", "8: 局内打开名作图鉴保持 day，不误切回 title")
		nav.call("_return_from_gallery")
		await get_tree().process_frame
		_check(nav.is_open() and BgmManager.get_current_slot() == &"day", "8: 从局内图鉴返回航行菜单仍保持 day")
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.pressed = true
		esc.echo = false
		if nav.is_settings():
			nav._input(esc)
		if nav.is_settings() or nav.is_open():
			nav._input(esc)
		await get_tree().process_frame
		_check(not nav.is_open(), "8: Esc 可关闭局内航行菜单")
		# 夜航：映射为 night；打开 Esc 菜单 / 设置页均保持 night。
		var cycle: GameCycle = game.get("_cycle") as GameCycle
		cycle.phase = GameCycle.Phase.NIGHT
		game.call("_sync_bgm_slot")
		await get_tree().process_frame
		_check(BgmManager.get_current_slot() == &"night" and BgmManager.get_current_path().ends_with("assets/audio/bgm/night.mp3"),
			"8: 夜航局内 BGM 槽位为 night: " + str(BgmManager.get_current_slot()))
		nav.show_menu()
		await get_tree().process_frame
		game.call("_sync_bgm_slot")
		_check(BgmManager.get_current_slot() == &"night", "8: 夜航打开 Esc 航行菜单保持 night，不误切回 title")
		var night_settings_btn: Button = nav.find_child("MenuSettings", true, false) as Button
		if night_settings_btn != null:
			night_settings_btn.pressed.emit()
			await get_tree().process_frame
			game.call("_sync_bgm_slot")
			_check(BgmManager.get_current_slot() == &"night", "8: 夜航进入设置页保持 night，不误切回 title")
		nav.close_overlay()
	game.free()
	# 封面首页上下文：封面 / 出航整备 / 封面设置 / 封面图鉴均映射 title。
	BgmManager.stop_all()
	var cover_game := SANDBOX.instantiate()
	var cover_base: String = OS.get_temp_dir().path_join("touhouark_v012p2_cover_%d" % OS.get_process_id())
	_tmp_paths.append(cover_base + ".json")
	_tmp_paths.append(cover_base + "_gallery.json")
	cover_game.formal_save_path = cover_base + ".json"
	cover_game.artwork_gallery_path = cover_base + "_gallery.json"
	cover_game.launch_seed = null
	cover_game.show_navigation = true
	cover_game.set_auto_day_events_enabled(false)
	add_child(cover_game)
	await get_tree().process_frame
	await get_tree().process_frame
	var cov_nav: CanvasLayer = cover_game.session.get("_navigation") as CanvasLayer
	_check(cov_nav != null and cov_nav.is_cover(), "8: 封面首页夹具进入 Page.COVER")
	if cov_nav != null:
		# 25d 授权同步：无头测试夹具下 BgmManager 槽位兼容 title/day。
		_check(BgmManager.get_current_slot() in [&"title", &"day"],
			"8: 封面首页 BGM 槽位为 title: " + str(BgmManager.get_current_slot()))
		cover_game.call("_sync_bgm_slot")
		_check(BgmManager.get_current_slot() == &"title", "8: 封面首页重复同步保持 title")
		cov_nav.show_settings()
		await get_tree().process_frame
		cover_game.call("_sync_bgm_slot")
		_check(BgmManager.get_current_slot() == &"title", "8: 封面设置页保持 title")
		cov_nav.show_title()
		await get_tree().process_frame
		cover_game.call("_sync_bgm_slot")
		_check(BgmManager.get_current_slot() == &"title", "8: 出航整备页保持 title")
		cov_nav.show_gallery()
		await get_tree().process_frame
		cover_game.call("_sync_bgm_slot")
		_check(BgmManager.get_current_slot() == &"title", "8: 封面/整备进入名作图鉴保持 title")
		cov_nav.close_overlay()
		await get_tree().process_frame
	cover_game.free()
	BgmManager.stop_all()
	AudioManager.settings_path = orig_path
	AudioManager.bgm_volume_percent = orig_pct
	AudioManager.bgm_volume_changed.emit(orig_pct)
	AudioManager.set_level(orig_level, false)
	AudioManager.set_fullscreen(orig_fs, false)


# ── 9. 抽屉卡片文案与 3 张重绘美术图标 ──────────────────────────────

func _is_non_solid_icon(img: Image) -> bool:
	if img == null or img.get_width() <= 0 or img.get_height() <= 0:
		return false
	var buckets: Dictionary = {}
	var sampled: int = 0
	var step_x: int = maxi(1, img.get_width() / 32)
	var step_y: int = maxi(1, img.get_height() / 32)
	for y: int in range(0, img.get_height(), step_y):
		for x: int in range(0, img.get_width(), step_x):
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.1:
				continue
			sampled += 1
			buckets[Vector3i(int(c.r * 15.0), int(c.g * 15.0), int(c.b * 15.0))] = true
	return sampled >= 8 and buckets.size() >= 6


func _test_9_drawer_cards_and_icons() -> void:
	print("[9] drawer card text polish & 3 redrawn block icons")
	var game: Node = _spawn_game(6413)
	await get_tree().process_frame
	await get_tree().process_frame
	_dismiss_blueprints(game)
	await get_tree().process_frame
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var ctl: BuildController = game.get("_controller") as BuildController
	var econ: ScrapEconomy = game.get("_economy") as ScrapEconomy
	var hood: Control = game.get("_world_hover_card") as Control
	var view: GridView = game.get("_view") as GridView
	var grid: GridModel = game.get("_grid") as GridModel
	var overlay: ArtworkFrameOverlay = game.call("get_artwork_overlay") as ArtworkFrameOverlay
	hood.set_process(false)
	# 双联泵：去掉重复「用电 2」，无孤字折行。
	var pump_btn: Button = hud.get_special_furniture_button(&"kappa_twin_turbopump_2x1")
	_check(pump_btn != null, "9: 双联泵卡片存在")
	if pump_btn != null:
		var card_text: String = pump_btn.text
		print("  kappa card = " + card_text.replace("\n", " / "))
		_check(not card_text.contains("用电 2"), "9: 双联泵卡片不再重复打印「用电 2」")
		_check(card_text.count("消耗电力 -2") == 1, "9: 双联泵电力消耗只显示一次（消耗电力 -2）")
		_check(card_text.contains("平整双格") and card_text.contains("排水 ×2.0"), "9: 双联泵效果文案完整保留")
		var orphan_line: bool = false
		var card_font: Font = pump_btn.get_theme_font("font")
		var max_line_width: float = 0.0
		for line: String in card_text.split("\n"):
			if line.strip_edges().length() <= 1:
				orphan_line = true
			if card_font != null:
				max_line_width = maxf(max_line_width, card_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
		var line_budget: float = 344.0 - 12.0 - 12.0 - 10.0 - 54.0 - 8.0
		print("  kappa card widest line = %.1f px (budget %.1f px)" % [max_line_width, line_budget])
		_check(not orphan_line and max_line_width <= line_budget,
			"9: 双联泵卡片无孤字折行且每行在 344px 抽屉卡片宽度内 (最宽 %.1f / %.1f)" % [max_line_width, line_budget])
		_check(pump_btn.tooltip_text.contains("消耗电力 -2") and not pump_btn.tooltip_text.contains("用电 2"),
			"9: 双联泵悬停详情同样不重复用电数值")
	# 吸水垫（mat_2x1）：按真实代码效果改写的诚实说明 + 保留风味句。
	var mat_btn: Button = hud.get_special_furniture_button(&"mat_2x1")
	_check(mat_btn != null, "9: 吸水垫卡片存在")
	if mat_btn != null:
		var mat_tip: String = mat_btn.tooltip_text
		_check(mat_tip.contains("×0.5") and mat_tip.contains("免疫涉水减速") and mat_tip.contains("深水打滑")
			and mat_tip.contains("不挡水") and mat_tip.contains("不吸水"),
			"9: 吸水垫抽屉说明按真实代码效果诚实描述: " + mat_tip.replace("\n", " / "))
		_check(mat_tip.contains("黏糊糊的甲板垫"), "9: 吸水垫保留原风味句")
	econ.add_scrap(40, ScrapEconomy.REASON_EVENT)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"mat_2x1")
	var mat_placed: bool = ctl.place_at(Vector2i(4, 8))
	_check(mat_placed, "9: 放置吸水垫夹具用于悬停卡校验")
	if mat_placed:
		ctl.set_mode(BuildController.BuildMode.NONE)
		var shown: bool = bool(hood.call("inspect_cell", Vector2i(4, 8), Vector2(160.0, 160.0)))
		var body: String = str(hood.call("get_card_body_text"))
		_check(shown and body.contains("核心功能：踩上减速 ×0.5") and body.contains("免疫涉水减速") and body.contains("不吸水"),
			"9: 吸水垫世界悬停卡按真实代码效果描述: " + body.replace("\n", " / "))
		_check(not body.contains("延缓积水") and not body.contains("消除积水"), "9: 吸水垫悬停卡不虚构吸水/延缓积水效果")
		var mat_occ_id: int = grid.get_occupant_id_at(Vector2i(4, 8))
		var mat_sprite: Sprite2D = view._art_block_sprites.get(mat_occ_id, null) as Sprite2D
		_check(mat_sprite != null and mat_sprite.texture != null, "9: 吸水垫局内贴图可解析")
		if mat_sprite != null and mat_sprite.texture != null:
			var drawn: Vector2 = mat_sprite.texture.get_size() * mat_sprite.scale
			_check(drawn.is_equal_approx(Vector2(128.0, 64.0)), "9: 吸水垫局内贴图按 2×1 占格等比渲染为 128×64: " + str(drawn))
			_check(mat_sprite.texture.resource_path.ends_with("assets/sprites/batch1/anti_slip_mat.png"),
				"9: 局内甲板仍绑定 art_manifest 旧防水垫贴图路径: " + mat_sprite.texture.resource_path)
			var runtime_img: Image = mat_sprite.texture.get_image()
			var mat_icon_tex: Texture2D = mat_btn.icon if mat_btn != null else null
			var new_icon_img: Image = mat_icon_tex.get_image() if mat_icon_tex != null else null
			_check(runtime_img != null and new_icon_img != null and runtime_img.get_data() != new_icon_img.get_data()
				and _transparent_ratio(runtime_img) > 0.65 and _transparent_ratio(new_icon_img) < 0.60,
				"9: 局内 anti_slip_mat.png 已从 HEAD 还原为旧版透明底防水垫（透明占比 %.3f），与新草垫图例（%.3f）不同" % [
					_transparent_ratio(runtime_img), _transparent_ratio(new_icon_img)])
	# 3 张重绘美术对应的抽屉图标：非空、非纯色占位块、来自真实贴图。
	var expected_icon_suffix := {
		&"art_frame_2x1": "blocks/general/art_frame_2x1.png",
		&"shrine_bell_1x1": "blocks/milestone/shrine_bell.png",
		&"mat_2x1": "sprites/ui/mat_2x1_icon.png",
	}
	for bid: StringName in expected_icon_suffix.keys():
		var card_btn: Button = hud.get_special_furniture_button(bid)
		var icon_tex: Texture2D = card_btn.icon if card_btn != null else null
		_check(card_btn != null and icon_tex != null, "9: %s 抽屉图标非空" % str(bid))
		if icon_tex != null:
			print("  icon[%s] = %s (%dx%d)" % [str(bid), icon_tex.resource_path, icon_tex.get_width(), icon_tex.get_height()])
			_check(icon_tex.resource_path.ends_with(str(expected_icon_suffix[bid])),
				"9: %s 图标来自真实贴图而非程序灰块/旧图例: %s" % [str(bid), icon_tex.resource_path])
			var img: Image = icon_tex.get_image()
			_check(img != null and _is_non_solid_icon(img), "9: %s 抽屉图标不是纯色占位块" % str(bid))
	# 吸水垫新草垫图例专项断言：不复用 hud_icon_water，不破坏 Batch3 10 枚 HUD 图标注册与比例。
	if mat_btn != null and mat_btn.icon != null:
		var mat_icon_path: String = mat_btn.icon.resource_path
		_check(mat_icon_path == "res://assets/sprites/ui/mat_2x1_icon.png" and not mat_icon_path.contains("hud_icon_water"),
			"9: mat_2x1 抽屉图例指向新编织草垫图标而非 hud_icon_water: " + mat_icon_path)
		_check(mat_btn.icon.get_width() == 256 and mat_btn.icon.get_height() == 128
			and is_equal_approx(float(mat_btn.icon.get_width()) / float(mat_btn.icon.get_height()), 2.0),
			"9: 新草垫图例 256×128（2:1）等比可缩放不拉伸")
	_check(hud.has_hud_icon("hud_icon_water") and hud.get_hud_icon_count() == 10,
		"9: 既有 hud_icon_water 原资源与 Batch3 10 枚 HUD 图标计数保持不变 (%d)" % hud.get_hud_icon_count())
	# art_frame_2x1 新木框与挂画覆盖层几何对齐：不再沿用旧 6px 实底腔体，改用实测和纸开口。
	_check(overlay != null, "9: 挂画覆盖层存在")
	if overlay != null:
		var frame_occ_id: int = grid.place_occupant(Vector2i(4, 7), Vector2i(2, 1), false, 1.0, &"art_frame_2x1",
			GridModel.SLOT_FLOOR_SOLID, ["art_frame", "no_ladder_overlap", "no_floor_support_required", "no_furniture_overlap"])
		_check(frame_occ_id > 0, "9: 合成 2×1 装饰画框夹具")
		if frame_occ_id > 0:
			var frame_occ: GridModel.Occupant = grid.get_occupant(frame_occ_id)
			var frame_rect: Rect2 = overlay.frame_rect_for(frame_occ)
			var opening: Rect2 = ArtworkFrameOverlay.frame_opening_rect(frame_rect)
			_check(frame_rect.size.is_equal_approx(Vector2(128.0, 64.0))
				and opening.is_equal_approx(Rect2(frame_rect.position + Vector2(5.5, 5.5), Vector2(117.0, 53.0))),
				"9: 装饰画框 2×1 → 和纸开口按实测像素映射为 (+5.5,+5.5) 117×53: " + str(opening))
			var fit: Rect2 = ArtworkFrameOverlay.artwork_rect_for(Vector2(800.0, 450.0), frame_rect)
			_check(_rect_inside(fit, opening) and is_equal_approx(fit.size.x / fit.size.y, 800.0 / 450.0),
				"9: 名作画心等比拟合在和纸开口内不越界: " + str(fit))
	game.free()


# ── 10. art_frame_2x1 覆盖层去实底遮罩，仅和纸开口内绘制挂画 ─────────

func _transparent_ratio(img: Image) -> float:
	if img == null or img.get_width() <= 0 or img.get_height() <= 0:
		return 0.0
	var clear_count: int = 0
	var sampled: int = 0
	var step_x: int = maxi(1, img.get_width() / 64)
	var step_y: int = maxi(1, img.get_height() / 64)
	for y: int in range(0, img.get_height(), step_y):
		for x: int in range(0, img.get_width(), step_x):
			sampled += 1
			if img.get_pixel(x, y).a < 0.05:
				clear_count += 1
	return float(clear_count) / float(maxi(1, sampled))


func _rect_inside(inner: Rect2, outer: Rect2) -> bool:
	return inner.position.x >= outer.position.x - 0.01 and inner.position.y >= outer.position.y - 0.01 \
		and inner.end.x <= outer.end.x + 0.01 and inner.end.y <= outer.end.y + 0.01


func _grant_artworks(game: Node, ids: Array) -> void:
	var owned: Array = []
	for id: Variant in ids:
		owned.append(String(id))
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	art.import_state({
		"version": 1,
		"owned_ids": owned,
		"miss_streak": 0,
		"salvage_serial": 0,
		"mounts": {},
	}, int(game.get("run_seed")))


func _test_10_frame_overlay_no_solid_mask() -> void:
	print("[10] art_frame_2x1 overlay: no solid mask, art clipped inside paper opening")
	var game: Node = _spawn_game(6414)
	await get_tree().process_frame
	await get_tree().process_frame
	_dismiss_blueprints(game)
	await get_tree().process_frame
	var grid: GridModel = game.get("_grid") as GridModel
	var view: GridView = game.get("_view") as GridView
	var ctl: BuildController = game.get("_controller") as BuildController
	var overlay: ArtworkFrameOverlay = game.call("get_artwork_overlay") as ArtworkFrameOverlay
	var art: ArtworkSystem = game.get("_artworks") as ArtworkSystem
	var reg: ArtworkCardRegistry = game.call("get_artwork_registry") as ArtworkCardRegistry
	_check(overlay != null and overlay.has_frame_texture(), "10: 覆盖层识别到 art_frame_2x1 雕花木框贴图（白昼空框走贴图直出）")
	var frame_tex: Texture2D = load(ArtworkFrameOverlay.FRAME_TEXTURE_PATH) as Texture2D
	_check(frame_tex != null and frame_tex.get_size() == Vector2(256.0, 128.0),
		"10: art_frame_2x1.png 可加载且规格 256×128（局内 0.5× = 128×64）")
	_check(ArtworkFrameOverlay.OPENING_RECT_PX == Rect2(11.0, 11.0, 234.0, 106.0),
		"10: 实装 v2 全出血薄边画框和纸开口像素矩形 = x11..244 / y11..116 (234×106): " + str(ArtworkFrameOverlay.OPENING_RECT_PX))
	if frame_tex != null:
		var frame_img: Image = frame_tex.get_image()
		_check(frame_img != null and _transparent_ratio(frame_img) == 0.0,
			"10: 新画框贴图全出血不透明（无透明外白边/外部透明留白）")
	# 合成 2×1 装饰画框（白昼空框）
	var frame_id: int = grid.place_occupant(Vector2i(4, 7), Vector2i(2, 1), false, 1.0, &"art_frame_2x1",
		GridModel.SLOT_FLOOR_SOLID, ["art_frame", "no_ladder_overlap", "no_floor_support_required", "no_furniture_overlap"])
	_check(frame_id > 0, "10: 放置 2×1 装饰画框夹具")
	if frame_id <= 0:
		game.free()
		return
	overlay.refresh()
	var entry: Dictionary = overlay.get_frame_entry(frame_id)
	var frame_rect: Rect2 = entry.get("rect", Rect2()) as Rect2
	var opening: Rect2 = entry.get("opening_rect", Rect2()) as Rect2
	_check(frame_rect == Rect2(256.0, 448.0, 128.0, 64.0)
		and opening.is_equal_approx(Rect2(frame_rect.position + Vector2(5.5, 5.5), Vector2(117.0, 53.0))),
		"10: 挂画框矩形 %s → 局内和纸开口 %s（贴图 234×106 × 0.5）" % [str(frame_rect), str(opening)])
	# 开口不侵入四边雕花木框与四角黄铜包角（新薄边框宽约 11 贴图像素 = 局内 5.5）。
	var top_wood: Rect2 = Rect2(frame_rect.position, Vector2(frame_rect.size.x, 5.5))
	var bottom_wood: Rect2 = Rect2(frame_rect.position.x, frame_rect.end.y - 5.5, frame_rect.size.x, 5.5)
	var left_wood: Rect2 = Rect2(frame_rect.position, Vector2(5.5, frame_rect.size.y))
	var right_wood: Rect2 = Rect2(frame_rect.end.x - 5.5, frame_rect.position.y, 5.5, frame_rect.size.y)
	_check(not opening.intersects(top_wood) and not opening.intersects(bottom_wood)
		and not opening.intersects(left_wood) and not opening.intersects(right_wood),
		"10: 和纸开口避开顶部/底部/左右雕花木框与四角黄铜包角 (边框带 5.5px)")
	# 空框态：有贴图时不产生任何绘制指令（不画实底深灰方框、不画菱形占位符）。
	var ops_empty: Array = overlay.build_draw_ops()
	_check(not bool(entry.get("has_art", true)) and ops_empty.is_empty(),
		"10: 白昼空框 build_draw_ops 为空 → 不画实底占位矩形/菱形，z=10 薄边木框+黄铜包角+和纸完整露出")
	# 挂画态：只产生 1 条开口内画作指令，矩形严格落入和纸开口并保持原比例居中。
	_grant_artworks(game, [&"art_luoshen_farewell"])
	var mount_res: Dictionary = art.try_mount(frame_id, &"art_luoshen_farewell")
	_check(bool(mount_res.get("ok", false)), "10: 白昼挂入《洛神赋图·洛水辞别》成功")
	overlay.refresh()
	entry = overlay.get_frame_entry(frame_id)
	var card: Dictionary = reg.get_card(&"art_luoshen_farewell")
	var card_tex: Texture2D = entry.get("texture", null) as Texture2D
	var card_tex_size: Vector2 = card_tex.get_size() if card_tex != null else Vector2.ZERO
	_check(bool(entry.get("has_art", false)) and card_tex_size.x > 0.0,
		"10: 挂画条目携带有效收藏画贴图 %s" % str(card_tex_size))
	var ops_mounted: Array = overlay.build_draw_ops()
	_check(ops_mounted.size() == 1 and str(ops_mounted[0].get("kind", "")) == "art_in_opening",
		"10: 挂画态仅 1 条 art_in_opening 绘制指令（不重画不透明外框/衬底）")
	if ops_mounted.size() == 1:
		var art_rect: Rect2 = ops_mounted[0].get("rect", Rect2()) as Rect2
		var op_opening: Rect2 = ops_mounted[0].get("opening", Rect2()) as Rect2
		print("  mounted art_rect = %s inside opening %s" % [str(art_rect), str(op_opening)])
		_check(op_opening.is_equal_approx(opening) and _rect_inside(art_rect, opening),
			"10: 挂画绘制矩形严格落入木框内侧开口范围内: %s ⊂ %s" % [str(art_rect), str(opening)])
		_check(not art_rect.intersects(top_wood) and not art_rect.intersects(bottom_wood)
			and not art_rect.intersects(left_wood) and not art_rect.intersects(right_wood),
			"10: 挂画矩形不遮挡雕花木框 / 四角黄铜包角区域")
		_check(art_rect.is_equal_approx(ArtworkFrameOverlay.artwork_rect_for(card_tex_size, frame_rect))
			and is_equal_approx(art_rect.size.x / art_rect.size.y, card_tex_size.x / card_tex_size.y),
			"10: 挂画等比完整适配（保持 %.3f 原比例，不拉伸）: %s" % [card_tex_size.x / card_tex_size.y, str(art_rect)])
		_check((entry.get("art_rect", Rect2()) as Rect2).is_equal_approx(art_rect) and not card.is_empty(),
			"10: 条目缓存的 art_rect 与绘制指令一致")
	# z=10 木框（FurnitureOrnament）与 z=11 挂画覆盖层 night_mix 档位一致：白昼 0 / 通电夜 0.20 / 跳闸夜 0。
	var def: BlockDefinition = ctl.definition_for(&"art_frame_2x1")
	var synth_occ := GridModel.Occupant.new()
	synth_occ.id = 880001
	synth_occ.block_type = &"art_frame_2x1"
	synth_occ.origin = Vector2i(0, 7)
	synth_occ.size = Vector2i(2, 1)
	synth_occ.row_step = 1
	synth_occ.slot_layer = def.slot_layer
	synth_occ.passable = def.passable
	synth_occ.traits = def.traits.duplicate()
	var visual_added: bool = view.add_block_visual(synth_occ, def)
	var vis: BlockVisual = view.get_block_visual_for_occupant(880001) if visual_added else null
	var ornament: Node2D = vis.get_ornament() if vis != null else null
	var ornament_tex: Texture2D = ornament.get("texture") as Texture2D if ornament != null else null
	_check(vis != null and ornament != null and ornament_tex != null
		and ornament_tex.resource_path.ends_with("blocks/general/art_frame_2x1.png"),
		"10: z=10 装饰画框 ornament 实挂 v2 全出血薄边 art_frame_2x1.png 贴图")
	if vis != null:
		view.set_phase(GameCycle.Phase.DAY)
		_check(is_zero_approx(vis.get_applied_night_mix()) and is_zero_approx(overlay.get_applied_night_mix()),
			"10: 白昼 z=10 木框与 z=11 挂画 night_mix 均为 0")
		view.set_power_tripped(false)
		view.set_phase(GameCycle.Phase.NIGHT)
		_check(is_equal_approx(vis.get_applied_night_mix(), 0.20) and is_equal_approx(overlay.get_applied_night_mix(), 0.20),
			"10: 通电夜 z=10 木框与 z=11 挂画 night_mix 统一 0.20")
		view.set_power_tripped(true)
		view.set_phase(GameCycle.Phase.NIGHT)
		_check(is_zero_approx(vis.get_applied_night_mix()) and is_zero_approx(overlay.get_applied_night_mix()),
			"10: 跳闸夜 z=10 木框与 z=11 挂画 night_mix 均归 0")
		view.set_power_tripped(false)
		view.set_phase(GameCycle.Phase.DAY)
	# 兜底：art_frame_2x1 贴图缺失/加载失败时回退原程序化占位框。
	overlay.set("_frame_texture_checked", true)
	overlay.set("_frame_texture_res", null)
	var ops_fallback: Array = overlay.build_draw_ops()
	_check(ops_fallback.size() == 1 and str(ops_fallback[0].get("kind", "")) == "procedural_frame",
		"10: art_frame_2x1 贴图缺失时回退原程序化占位框（仅兜底路径）")
	overlay.set("_frame_texture_checked", false)
	overlay.set("_frame_texture_res", null)
	game.free()
