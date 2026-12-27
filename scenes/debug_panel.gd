extends PanelContainer
## 调试入口只接收注入的系统引用，面板自身只保留工具与 UI 状态。
signal picking_changed(active: bool)

const WeatherVfxLayer = preload("res://scenes/weather_vfx_layer.gd")

enum Tool { NONE, WATER, LEAK }

var _host: Node
var _cycle: GameCycle
var _crew: CrewSystem
var _weather: WeatherSystem
var _events: EventSystem
var _flood: FloodSystem
var _hazards: HazardManager
var _view: GridView
var _grid: GridModel
var _body := VBoxContainer.new()
var _status := Label.new()
var _mode := Label.new()
var _weather_list := OptionButton.new()
var _crew_list := OptionButton.new()
var _event_list := OptionButton.new()
var _hull_tier_list := OptionButton.new()
var _vfx_list := OptionButton.new()
var _vfx_night_check := CheckBox.new()
var _pause: Button
var _seed_input := LineEdit.new()
var tool := Tool.NONE


func setup(host: Node, cycle: GameCycle, economy: ScrapEconomy, crew: CrewSystem, weather: WeatherSystem,
		events: EventSystem, flood: FloodSystem, hazards: HazardManager, view: GridView, grid: GridModel) -> void:
	hide()
	name = "DebugPanel"
	_host = host
	_cycle = cycle
	_crew = crew
	_weather = weather
	_events = events
	_flood = flood
	_hazards = hazards
	_view = view
	_grid = grid
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -356
	offset_right = -12
	offset_top = 80
	offset_bottom = -190
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("101d2aed")
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(10)
	add_theme_stylebox_override("panel", bg)
	var box := VBoxContainer.new()
	add_child(box)
	box.add_child(_mode)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	scroll.add_child(_body)
	_body.add_theme_constant_override("separation", 3)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voyage_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_status.clip_text = true
	_status.text = "就绪"
	_status.modulate = Color("96e3da")
	_body.add_child(_voyage_info)
	_dropdown(_hull_tier_list, "船体世代")
	_fill_hull_tiers()
	_hull_tier_list.item_selected.connect(_select_hull_tier)
	_button(_body, "切换模式（标准 / 无尽）", host.debug_mode_switch)
	_button(_body, "跳至终局日 · 第 %d 天白昼" % host.voyage.target(), host.debug_final_day)
	var row := _row()
	_seed_input.placeholder_text = "输入 64 位整数种子"
	_seed_input.max_length = 20
	_seed_input.custom_minimum_size.x = 146
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_seed_input)
	_seed_input.text_submitted.connect(func(_value: String) -> void: _restart_with_seed())
	_button(row, "以此种子重开", _restart_with_seed)
	row = _row()
	_button(row, "+100 废料", economy.add_scrap.bind(100, ScrapEconomy.REASON_EVENT))
	_button(row, "+10 奉纳玉", economy.add_spirit_jade.bind(10))
	row = _row()
	_button(row, "+1 全套应急道具", func() -> void:
		if host != null and host.get("emergency_items") != null:
			host.emergency_items.grant_debug_pack(1)
			_status.text = "已发放全套应急道具 ×1"
	)
	_button(row, "工坊试用废料 +150", economy.add_scrap.bind(150, ScrapEconomy.REASON_EVENT))
	row = _row()
	_button(row, "补满 AP", host.refill_ap)
	_button(row, "解锁满额编制槽", _unlock)
	row = _row()
	_button(row, "一键入夜", advance_phase.bind(GameCycle.Phase.DAY))
	_button(row, "跳过黑夜", advance_phase.bind(GameCycle.Phase.NIGHT)).name = "SkipNight"
	_pause = _button(_body, "暂停黑夜", _toggle_pause)
	_dropdown(_weather_list, "下一夜天气")
	_weather_list.item_selected.connect(_select_weather)
	_dropdown(_vfx_list, "灾难 VFX")
	_fill_vfx_profiles()
	_vfx_list.item_selected.connect(_select_vfx_profile)
	_vfx_night_check.text = "按黑夜强度预览"
	_vfx_night_check.button_pressed = true
	_vfx_night_check.focus_mode = Control.FOCUS_NONE
	_vfx_night_check.add_theme_font_size_override("font_size", 12)
	_vfx_night_check.toggled.connect(func(_on: bool) -> void: _select_vfx_profile(_vfx_list.selected))
	_body.add_child(_vfx_night_check)
	row = _row()
	_button(row, "分舱注水 +35%", toggle_tool.bind(Tool.WATER))
	_button(row, "点击格触发破口", toggle_tool.bind(Tool.LEAK))
	row = _row()
	_button(row, "全船抽干", flood.drain_all)
	_button(row, "触发雷暴 EMP", _emp)
	_dropdown(_crew_list, "同伴管理")
	row = _row()
	_button(row, "招入", _manage.bind(true))
	_button(row, "移出", _manage.bind(false))
	row = _row()
	_button(row, "切换所选形态", _toggle_form.bind(false))
	_button(row, "切换船长形态", _toggle_form.bind(true))
	_dropdown(_event_list, "定向事件")
	_button(_body, "弹出事件", _open_event)
	for slot: int in [1, 2]:
		row = _row()
		var label := Label.new()
		label.text = "槽位 %d" % slot
		row.add_child(label)
		var path := "user://debug_snapshot_%d.json" % slot
		_button(row, "保存现场", save_snapshot.bind(path))
		_button(row, "读取现场", load_snapshot.bind(path))
	EventBus.phase_changed.connect(_phase_changed)
	_sync_mode()


var _voyage_info := Label.new()


func _process(_delta: float) -> void:
	if visible:
		var v = _host.voyage
		_voyage_info.text = "%s · 加权水位 %.1f%% · 剩余 %.1fs\n夜间灾害倍率 ×%.2f\n当前种子 %d\n船长 ID  %s" % [
			"标准" if v.voyage_mode == "standard" else "无尽", _host.water_ratio() * 100.0,
			v.remaining(), v.pressure(_cycle.day_index), _host.run_seed, _crew.get_captain_id()]
		var p: ShipPhysics = _host._ops.physics
		if p != null:
			_voyage_info.text += "\n船体 %d×%d · 超跨 %d · %s\n总重 %.2f / 浮力 %.2f · 比 %.3f\n外缘进水 ×%.3f · 底舱进水 ×%.2f\n底舱抢修耗时 ×%.2f · 移速 ×%.2f" % [
				p.width, p.height, p.excess, p.tier.label, p.total_weight, p.total_buoyancy,
				p.load_ratio, p.wave, p.tier.inflow, p.tier.repair_seconds, p.tier.move_speed]


func _restart_with_seed() -> void:
	var text := _seed_input.text.strip_edges()
	if not text.is_valid_int() or str(int(text)) != text:
		_status.text = "请输入有效的有符号 64 位整数种子"
		return
	_host.session.restart_with_seed(int(text))


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	_body.add_child(row)
	return row


func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.add_theme_font_size_override("font_size", 14)
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		_status.text = button.text + " · 完成"
		action.call())
	parent.add_child(button)
	return button


func _dropdown(menu: OptionButton, caption: String) -> void:
	var label := Label.new()
	label.text = caption
	label.modulate = Color("96b8d4")
	_body.add_child(label)
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.add_theme_font_size_override("font_size", 12)
	menu.focus_mode = Control.FOCUS_NONE
	_body.add_child(menu)


func _fill(menu: OptionButton, cards: Array[Dictionary]) -> void:
	menu.clear()
	if menu == _weather_list:
		menu.add_item("随机（默认）")
		menu.set_item_metadata(0, &"")
	for card: Dictionary in cards:
		var id := StringName(card.id)
		if menu == _crew_list and (id == _crew.get_captain_id() or not card.role_tags.has(CrewCardRegistry.ROLE_COMPANION)):
			continue
		var caption := str(card.title) if menu == _event_list else str(card.name)
		if menu == _event_list and caption.length() > 19:
			caption = caption.left(18) + "…"
		menu.add_item(caption)
		menu.set_item_metadata(menu.item_count - 1, id)
		if menu == _weather_list and id == _host.next_weather:
			menu.select(menu.item_count - 1)


func refresh_catalogs() -> void:
	_fill(_weather_list, _weather.get_registry().get_all_cards())
	_fill(_crew_list, _crew.get_registry().get_all_cards())
	_fill(_event_list, _events.get_registry().get_all_cards())


func _select_weather(index: int) -> void:
	_host.select_next_weather(_weather_list.get_item_metadata(index))
	_status.text = "下一夜 · " + _weather_list.get_item_text(index)


func _fill_hull_tiers() -> void:
	_hull_tier_list.clear()
	_hull_tier_list.add_item("自动")
	_hull_tier_list.set_item_metadata(0, "")
	if _view == null or _view.hull_tiers == null:
		return
	for tier: Dictionary in _view.hull_tiers.get_all_tiers():
		var tier_id: String = str(tier.get("id", ""))
		var tier_idx: int = int(tier.get("tier_index", 0))
		var tier_name: String = str(tier.get("name", tier_id))
		_hull_tier_list.add_item("%d阶 %s" % [tier_idx, tier_name])
		_hull_tier_list.set_item_metadata(_hull_tier_list.item_count - 1, tier_id)


func _select_hull_tier(index: int) -> void:
	if _view == null:
		return
	var tier_id: String = str(_hull_tier_list.get_item_metadata(index))
	var tiers := _view.hull_tiers
	if not tier_id.is_empty():
		tiers.unlocked_tier_index = maxi(tiers.unlocked_tier_index, int(tiers.get_tier(tier_id).tier_index))
	_view.set_hull_tier_override(tier_id)
	_host._hud.refresh_special_furniture_buttons()
	_status.text = "船体世代 · " + _hull_tier_list.get_item_text(index)


func _fill_vfx_profiles() -> void:
	_vfx_list.clear()
	_vfx_list.add_item("自动（随海况）")
	_vfx_list.set_item_metadata(0, "")
	if _host == null or _host.get("weather_vfx_layer") == null:
		return
	var layer: WeatherVfxLayer = _host.weather_vfx_layer
	for p: Dictionary in layer.get_profiles():
		var pid: String = str(p.get("id", ""))
		var pname: String = str(p.get("name", pid))
		_vfx_list.add_item(pname)
		_vfx_list.set_item_metadata(_vfx_list.item_count - 1, pid)


func _select_vfx_profile(index: int) -> void:
	if _host == null or _host.get("weather_vfx_layer") == null or index < 0:
		return
	var layer: WeatherVfxLayer = _host.weather_vfx_layer
	var pid: String = str(_vfx_list.get_item_metadata(index))
	layer.set_preview_profile(pid, _vfx_night_check.button_pressed)
	_status.text = "灾难 VFX · " + _vfx_list.get_item_text(index)


func _unlock() -> void:
	_crew.unlock_all_slots()
	_host.refresh_roster()


func _manage(recruit: bool) -> void:
	if _crew_list.selected < 0:
		_status.text = "无同伴卡"
		return
	var id: StringName = _crew_list.get_selected_metadata()
	if recruit:
		if not _crew.has_free_crew_slot():
			_status.text = "编制已满"
		elif not _crew.recruit_companion(id):
			_status.text = "已在船或无可用出生格"
	elif not _crew.dismiss_companion(id):
		_status.text = "该同伴不在船上"
	_host.refresh_roster()


func _toggle_form(captain: bool) -> void:
	if not captain and _crew_list.selected < 0:
		return
	var id: StringName = _crew.get_captain_id() if captain else _crew_list.get_selected_metadata()
	if not _crew.is_onboard(id):
		_status.text = "该成员不在船上"
		return
	var card := _crew.get_captain_card() if captain else _crew.get_companion(id).card
	var evolve: bool = card.get("form_id", "") == ""
	if not _crew.set_evolved(id, evolve):
		_status.text = "未满足进化条件"
		return
	_status.text = _crew.forms.cards[id].get("evolution_name", "进化") if evolve else "基础形态"
	_host.refresh_roster()


func _open_event() -> void:
	if _event_list.selected < 0:
		return
	var sel_id: StringName = _event_list.get_selected_metadata()
	var sel_card: Dictionary = _events.get_registry().get_card(sel_id)
	if not sel_card.is_empty() and str(sel_card.get("pool", "")) == EventCardRegistry.POOL_GALLERY_VISIT:
		_status.text = "访客须从白昼画廊接待，调试面板不可直触"
		return
	if _events.trigger_card(sel_id, _host.build_event_context()).is_empty():
		_status.text = "事件不可用"


func advance_phase(required: int) -> void:
	if _cycle.phase != required:
		_status.text = "当前阶段不可用"
		return
	_cycle.force_next_phase()


func _phase_changed(phase: int, _old: int) -> void:
	if phase == GameCycle.Phase.NIGHT and _weather_list.item_count > 0:
		_weather_list.select(0)
	_sync_mode()


func _toggle_pause() -> void:
	if _cycle.phase != GameCycle.Phase.NIGHT:
		_status.text = "仅黑夜可暂停"
		return
	_host.set_night_paused(not _host.night_paused)
	_sync_mode()


func _emp() -> void:
	if not _weather.trigger_power_surge():
		_status.text = "无在运电源" if not _flood.has_running_source() else "电源受保护或处于结算"


func toggle_tool(value: Tool) -> void:
	tool = Tool.NONE if value == tool else value
	picking_changed.emit(tool != Tool.NONE)
	_sync_mode()


func _sync_mode() -> void:
	_pause.text = "恢复黑夜" if _host.night_paused else "暂停黑夜"
	_mode.text = ["F1   测试面板", "注水点选中   ·   Esc 退出", "破口点选中   ·   Esc 退出"][tool]


## 纯函数：仅在调试构建或启动参数包含 --dev 时允许呼出 F1 测试面板。
static func is_debug_panel_allowed(is_debug_build: bool, cmdline_args: PackedStringArray) -> bool:
	return is_debug_build or cmdline_args.has("--dev")


func _input(event: InputEvent) -> void:
	var args := PackedStringArray()
	args.append_array(OS.get_cmdline_args())
	args.append_array(OS.get_cmdline_user_args())
	if not is_debug_panel_allowed(OS.is_debug_build(), args) or _host.is_event_modal_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F1:
			visible = not visible
			toggle_tool(Tool.NONE)
			if visible:
				refresh_catalogs()
		elif event.keycode == KEY_ESCAPE and tool != Tool.NONE:
			toggle_tool(Tool.NONE)
		else:
			return
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or tool == Tool.NONE or _host.is_event_modal_open():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if event.pressed:
			pick(_view.viewport_point_to_grid(event.position))


func pick(cell: Vector2i) -> void:
	if not _grid.is_in_bounds(cell) or _flood.get_compartment_at(cell) == null:
		_status.text = "请选择有效分舱"
	elif tool == Tool.WATER:
		_flood.set_level_at(cell, _flood.get_level_at(cell) + 35.0)
		_status.text = "当前水位 %.0f%%" % _flood.get_level_at(cell)
	elif tool == Tool.LEAK:
		if _grid.get_cell_type(cell) != GridModel.CellType.FLOOR:
			_status.text = "请选择地板格"
		else:
			_status.text = "破口已生成" if _hazards.spawn_at(FloodSystem.LEAK_KIND, cell) else "已有破口或达到上限"


func save_snapshot(path: String) -> bool:
	var payload := JSON.stringify(_host.export_state(), "", true, true)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify({"payload": payload, "sha256": payload.sha256_text()})):
		_status.text = "现场写入失败"
		return false
	file.close()
	_status.text = "现场已保存"
	return true


func load_snapshot(path: String) -> bool:
	if not FileAccess.file_exists(path):
		_status.text = "空槽位"
		return false
	var envelope: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not envelope is Dictionary or not envelope.get("payload") is String or envelope.payload.sha256_text() != envelope.get("sha256"):
		_status.text = "现场校验失败"
		return false
	var data: Variant = JSON.parse_string(envelope.payload)
	if not data is Dictionary or not _host.import_state(data):
		_status.text = "现场损坏或版本不兼容"
		return false
	toggle_tool(Tool.NONE)
	refresh_catalogs()
	_status.text = "现场已恢复"
	return true
