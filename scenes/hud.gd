class_name SandboxHud
extends CanvasLayer
## 顶部 HUD：天数 / 阶段 / 倒计时 / 当前选中方块 / 船体 / 状态栏 / 废料 / M2 建造工具栏。
##
## 只读展示 + 工具栏按钮，不直接改网格数据；阶段切换走 GameCycle.force_next_phase()。
## 状态栏优先级：结算阶段的夜间战报 > 建造提示。
## 战报一旦送达就锁存到当天结束（进入 DAY 才清除），
## 因此阶段切换、其它提示都不会把它清空或遮挡。
##
## 排版约束（M2 Step 1.7）：视口只有 768px 宽，顶部状态栏与建造工具栏都做了
## 字号与间距收紧，保证最右侧的「修补船体 (10)」按钮 100% 完整露出。

const HUD_HEIGHT: float = 30.0
const TOOLBAR_HEIGHT: float = 26.0
const STATUS_FONT_SIZE: int = 11
const TOOLBAR_FONT_SIZE: int = 10
const ROW_SEPARATION: int = 6
const TOOLBAR_SEPARATION: int = 2
## 顶栏左右两侧的内边距（视口只有 768px，能省则省）。
const ROW_SIDE_MARGIN: float = 4.0
## 按钮样式盒的内容内边距：默认主题的左右边距太宽，会把最右侧按钮挤出视口。
const BUTTON_MARGIN_X: float = 4.0
const BUTTON_MARGIN_Y: float = 1.0
const COLOR_NORMAL: Color = Color(0.92, 0.94, 0.98)
const COLOR_ALIVE: Color = Color(0.45, 0.95, 0.55)
const COLOR_SUNK: Color = Color(0.98, 0.45, 0.45)
## 顶部右侧状态主按钮的最小宽度：保证结算阶段“下一天”不会被裁成“跳过”。
const MAIN_BUTTON_MIN_WIDTH: float = 88.0
## M2 Step 2 水电警示横幅（跳闸 / 过载保护缓冲）。
const ALERT_HEIGHT: float = 20.0
const ALERT_FONT_SIZE: int = 12
const COLOR_ALERT_BG: Color = Color(0.62, 0.12, 0.10, 0.94)
const COLOR_ALERT_BUFFER_BG: Color = Color(0.10, 0.32, 0.52, 0.94)
const COLOR_ALERT_BUFFER_URGENT_BG: Color = Color(0.56, 0.28, 0.06, 0.94)
const COLOR_ALERT_DAWN_SAFE_BG: Color = Color(0.10, 0.34, 0.38, 0.94)
const COLOR_ALERT_DAWN_DAMAGE_BG: Color = Color(0.58, 0.16, 0.10, 0.94)
const ALERT_TRIPPED_TEXT: String = "总电闸跳闸！返回初始平台塞钱箱按住 E 合闸"
const ALERT_BUFFER_TEXT: String = "过载保护缓冲 %.1fs（归零前需将水位压回 65%% 以下，否则将再次跳闸）"

## HUD 请求修船（由场景接到 HazardManager.repair_hull）。
signal repair_requested

var _catalog: Dictionary = {}
var _cycle: GameCycle = null

var _day_label: Label = null
var _phase_label: Label = null
var _timer_label: Label = null
var _selection_label: Label = null
var _hull_label: Label = null
var _status_label: Label = null
var _scrap_label: Label = null

var _panel: Panel = null
var _row: HBoxContainer = null
var _toolbar_row: HBoxContainer = null
var _main_button: Button = null
var _timer_toggle_button: Button = null
var _repair_button: Button = null

## HUD 自己缓存一份状态，用于修船按钮的可用性判定与首帧主动刷新。
var _hull: int = 0
var _hull_max: int = 0
var _scrap: int = 0
var _phase: int = GameCycle.Phase.DAY
var _repair_cost: int = 0

## 锁存的夜间战报文本与是否有效。
var _report_text: String = ""
var _report_active: bool = false
## 水电警示横幅：跳闸文案优先于过载缓冲倒计时。
var _alert_label: Label = null
var _alert_tripped: bool = false
var _alert_buffer_seconds: float = 0.0
var _dawn_summary_active: bool = false
var _dawn_summary_text: String = ""
var _dawn_flood_damaged: bool = false
## 建造提示文本（只在白昼有意义）。
var _hint_text: String = ""


## HUD 占掉的总高度（状态栏 + 工具栏），给 GridView 留顶部留白用。
static func get_total_height() -> float:
	return HUD_HEIGHT + TOOLBAR_HEIGHT


func setup(catalog: Dictionary, cycle: GameCycle) -> void:
	_catalog = catalog
	_cycle = cycle

	_panel = Panel.new()
	_panel.name = "HudPanel"
	_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_panel.offset_bottom = HUD_HEIGHT
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_color_override("panel_color", Color(0.07, 0.08, 0.11, 0.92))
	add_child(_panel)

	_row = HBoxContainer.new()
	_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_row.offset_bottom = HUD_HEIGHT - 2.0
	_row.offset_left = ROW_SIDE_MARGIN
	_row.offset_right = -ROW_SIDE_MARGIN
	_row.offset_top = 2.0
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", ROW_SEPARATION)
	_panel.add_child(_row)

	_day_label = _make_label("第 1 天")
	_phase_label = _make_label("白昼")
	_timer_label = _make_label("倒计时 -- s")
	_selection_label = _make_label("选中：无")
	_hull_label = _make_label("船体 --")
	_scrap_label = _make_label("废料 --")
	_row.add_child(_day_label)
	_row.add_child(_phase_label)
	_row.add_child(_timer_label)
	_row.add_child(_selection_label)
	_row.add_child(_hull_label)

	# 状态栏吃掉剩余宽度并开启裁剪：再长的提示也不会把右侧按钮挤出屏幕。
	_status_label = _make_label("")
	_status_label.clip_text = true
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_status_label)
	_row.add_child(_scrap_label)

	_timer_toggle_button = _make_button(_day_timer_text())
	_timer_toggle_button.pressed.connect(_on_toggle_day_timer)
	_row.add_child(_timer_toggle_button)

	_main_button = _make_button("跳过阶段")
	_main_button.custom_minimum_size = Vector2(MAIN_BUTTON_MIN_WIDTH, 0.0)
	_main_button.pressed.connect(_on_force_phase)
	_row.add_child(_main_button)

	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.day_started.connect(_on_day_started)
	EventBus.night_started.connect(_on_day_started)
	EventBus.summary_started.connect(_on_day_started)
	EventBus.block_selection_changed.connect(_on_selection_changed)
	EventBus.placement_rejected.connect(_on_placement_rejected)
	EventBus.hull_changed.connect(_on_hull_changed)
	EventBus.night_report.connect(_on_night_report)
	EventBus.scrap_changed.connect(_on_scrap_changed)
	EventBus.build_preview_changed.connect(_on_build_preview_changed)
	EventBus.placement_rejected_detail.connect(_on_placement_rejected_detail)
	EventBus.breaker_tripped.connect(_on_breaker_tripped)
	EventBus.breaker_reset.connect(_on_breaker_reset)
	EventBus.overload_buffer_updated.connect(_on_overload_buffer_updated)

	_build_alert_banner()

	if _cycle != null:
		_phase = _cycle.phase
		_day_label.text = "第 %d 天" % _cycle.day_index
		_phase_label.text = _phase_text(_cycle.phase)
		_update_main_button_text()


## 启动完成后主动刷新一次 HUD：开局首帧就显示真实的船体与废料，
## 不再停在 “船体 -- / 废料 --” 的空值占位上。
func refresh_now(hull: int, hull_max: int, scrap: int) -> void:
	_hull = hull
	_hull_max = hull_max
	_scrap = scrap
	if _hull_label != null:
		_hull_label.text = "船体 %d/%d" % [hull, hull_max]
	if _scrap_label != null:
		_scrap_label.text = "废料 %d" % scrap
	if _cycle != null:
		_phase = _cycle.phase
		_day_label.text = "第 %d 天" % _cycle.day_index
		_phase_label.text = _phase_text(_cycle.phase)
		_update_main_button_text()
	_refresh_repair_button()


## 打开 M2 建造工具栏（白昼工具栏 + 废料显示）。
func enable_m2(config: Dictionary) -> void:
	if _toolbar_row != null:
		return
	var build: Dictionary = ConfigLoader.get_dict(config, "build")
	var cost_expand: int = ConfigLoader.get_int(build, "expand_deck_horizontal", 10)
	var cost_ladder: int = ConfigLoader.get_int(build, "build_ladder", 8)
	var cost_upper: int = ConfigLoader.get_int(build, "build_upper_deck", 12)
	var cost_hull_wall: int = ConfigLoader.get_int(build, "build_hull_wall", 5)
	var cost_platform: int = ConfigLoader.get_int(build, "build_platform", 3)

	_panel.offset_bottom = HUD_HEIGHT + TOOLBAR_HEIGHT

	_toolbar_row = HBoxContainer.new()
	_toolbar_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toolbar_row.offset_top = HUD_HEIGHT
	_toolbar_row.offset_bottom = HUD_HEIGHT + TOOLBAR_HEIGHT
	_toolbar_row.offset_left = ROW_SIDE_MARGIN
	_toolbar_row.offset_right = -ROW_SIDE_MARGIN
	_toolbar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toolbar_row.add_theme_constant_override("separation", TOOLBAR_SEPARATION)
	_panel.add_child(_toolbar_row)

	var furniture_costs: Dictionary = ConfigLoader.get_dict(build, "furniture")
	var hull_config: Dictionary = ConfigLoader.get_dict(config, "hull")
	_repair_cost = ConfigLoader.get_int(hull_config, "hull_repair_cost", 10)

	# 家具测试占位符：1 防撞箱 / 2 吸水垫 / 3 水密壁 / 4 墙挂件 / 5 抽水泵（数字即快捷键）。
	var furniture_ids: Array = [&"crate_1x1", &"mat_2x1", &"bulkhead_2x2", &"wall_gear_1x1", &"pump_1x1"]
	for index: int in range(furniture_ids.size()):
		var block_id: StringName = furniture_ids[index]
		var definition: BlockDefinition = BlockCatalog.get_definition(_catalog, block_id)
		var name_text: String = definition.display_name if definition != null else str(block_id)
		var furniture_cost: int = ConfigLoader.get_int(furniture_costs, str(block_id), 0)
		_add_furniture_button("%d %s %d" % [index + 1, name_text, furniture_cost], block_id)

	# 建造工具：按钮上的方括号就是快捷键提示。
	var key_labels: Array = BuildController.TOOL_KEY_LABELS
	_add_tool_button("扩建 %d[%s]" % [cost_expand, key_labels[0]], BuildController.BuildMode.EXPAND_DECK)
	_add_tool_button("梯子 %d[%s]" % [cost_ladder, key_labels[1]], BuildController.BuildMode.BUILD_LADDER)
	_add_tool_button("上层 %d[%s]" % [cost_upper, key_labels[2]], BuildController.BuildMode.BUILD_UPPER)
	_add_tool_button("承重舱壁 %d[%s]" % [cost_hull_wall, key_labels[3]], BuildController.BuildMode.BUILD_HULL_WALL)
	_add_tool_button("高架平台 %d[%s]" % [cost_platform, key_labels[4]], BuildController.BuildMode.BUILD_PLATFORM)
	_add_tool_button("拆除[%s]" % key_labels[5], BuildController.BuildMode.REMOVE)

	_repair_button = _make_button("修补船体 (%d)" % _repair_cost)
	_repair_button.pressed.connect(func() -> void: repair_requested.emit())
	_toolbar_row.add_child(_repair_button)
	_refresh_repair_button()


func _add_tool_button(text: String, mode: int) -> void:
	var button: Button = _make_button(text)
	button.pressed.connect(func() -> void: EventBus.build_mode_changed.emit(mode))
	_toolbar_row.add_child(button)


## 家具选择按钮：只发请求信号，由建造交互层决定能不能选。
func _add_furniture_button(text: String, block_id: StringName) -> void:
	var button: Button = _make_button(text)
	button.pressed.connect(func() -> void: EventBus.block_selection_requested.emit(block_id))
	_toolbar_row.add_child(button)


func _make_button(text: String) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", TOOLBAR_FONT_SIZE)
	_apply_compact_style(button)
	return button


## 收紧按钮的内容内边距：五个状态全部覆盖，否则最小尺寸仍按默认样式算。
func _apply_compact_style(button: Button) -> void:
	var colors: Dictionary = {
		"normal": Color(0.16, 0.18, 0.24, 1.0),
		"hover": Color(0.22, 0.26, 0.34, 1.0),
		"pressed": Color(0.12, 0.14, 0.18, 1.0),
		"disabled": Color(0.10, 0.11, 0.14, 0.85),
		"focus": Color(0.16, 0.18, 0.24, 1.0),
	}
	for state: String in colors:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = colors[state]
		box.set_corner_radius_all(2)
		box.content_margin_left = BUTTON_MARGIN_X
		box.content_margin_right = BUTTON_MARGIN_X
		box.content_margin_top = BUTTON_MARGIN_Y
		box.content_margin_bottom = BUTTON_MARGIN_Y
		button.add_theme_stylebox_override(state, box)


## 顶部状态栏当前需要的最小宽度（自检用：必须小于视口宽度）。
func get_status_row_min_width() -> float:
	if _row == null:
		return 0.0
	return _row.get_combined_minimum_size().x


## 建造工具栏当前需要的最小宽度（自检用：必须小于视口宽度）。
func get_toolbar_min_width() -> float:
	if _toolbar_row == null:
		return 0.0
	return _toolbar_row.get_combined_minimum_size().x


## 修船按钮当前文本（自检用）。
func get_repair_button_text() -> String:
	if _repair_button == null:
		return ""
	return _repair_button.text


## 修船按钮右边缘的全局 x 坐标（自检用：必须落在视口宽度之内）。
func get_repair_button_right_edge() -> float:
	if _repair_button == null:
		return 0.0
	return _repair_button.get_global_rect().end.x


## 修船按钮的全局矩形（自检用：必须完整落在视口内）。
func get_repair_button_rect() -> Rect2:
	if _repair_button == null:
		return Rect2()
	return _repair_button.get_global_rect()


## 顶部状态栏最右侧主按钮右边缘的全局 x 坐标（自检用）。
func get_main_button_right_edge() -> float:
	if _main_button == null:
		return 0.0
	return _main_button.get_global_rect().end.x


## 工具栏是否已经挂上「承重舱壁」与「高架平台」按钮（自检用）。
func has_structure_buttons() -> bool:
	if _toolbar_row == null:
		return false
	var found_wall: bool = false
	var found_platform: bool = false
	for child: Node in _toolbar_row.get_children():
		var button: Button = child as Button
		if button == null:
			continue
		if button.text.contains("承重舱壁"):
			found_wall = true
		if button.text.contains("高架平台"):
			found_platform = true
	return found_wall and found_platform


## 修船按钮可用性：只有白昼、船体未满、废料够时才亮。
func _refresh_repair_button() -> void:
	if _repair_button == null:
		return
	var can_repair: bool = _phase == GameCycle.Phase.DAY and _hull < _hull_max and _scrap >= _repair_cost
	_repair_button.disabled = not can_repair
	if _hull >= _hull_max:
		_repair_button.tooltip_text = "船体已满，无需修补"
	elif _scrap < _repair_cost:
		_repair_button.tooltip_text = "废料不足（需要 %d）" % _repair_cost
	elif _phase != GameCycle.Phase.DAY:
		_repair_button.tooltip_text = "只有白昼可以修补船体"
	else:
		_repair_button.tooltip_text = "消耗 %d 废料恢复 1 点船体" % _repair_cost


## 修船按钮当前是否可用（自检与调试用）。
func is_repair_enabled() -> bool:
	return _repair_button != null and not _repair_button.disabled


func _process(_delta: float) -> void:
	if _cycle == null or _timer_label == null:
		return
	_timer_label.text = "倒计时 %d s" % ceili(_cycle.time_left)


## 状态栏当前显示的文本（自检与调试用）。
func get_status_text() -> String:
	if _status_label == null:
		return ""
	return _status_label.text


## 当前锁存的夜间战报文本（自检与调试用）。
func get_report_text() -> String:
	return _report_text


## 废料余额显示（自检与调试用）。
func get_scrap_text() -> String:
	if _scrap_label == null:
		return ""
	return _scrap_label.text


## 船体血量显示（自检与调试用）。
func get_hull_text() -> String:
	if _hull_label == null:
		return ""
	return _hull_label.text


## 主按钮当前文案（自检与调试用）。
func get_main_button_text() -> String:
	if _main_button == null:
		return ""
	return _main_button.text


func _make_label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", STATUS_FONT_SIZE)
	label.add_theme_color_override("font_color", COLOR_NORMAL)
	return label


func _on_day_started(day_index: int) -> void:
	_day_label.text = "第 %d 天" % day_index


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	_phase = new_phase
	_phase_label.text = _phase_text(new_phase)
	_update_main_button_text()
	if new_phase != GameCycle.Phase.SUMMARY:
		_dawn_summary_active = false
		_dawn_summary_text = ""
		_dawn_flood_damaged = false
	if new_phase == GameCycle.Phase.DAY:
		# 新的一天开始：清掉昨天的战报与提示。
		_report_text = ""
		_report_active = false
		_hint_text = ""
	_refresh_status()
	_refresh_repair_button()
	_refresh_alert()


func _on_selection_changed(block_id: StringName) -> void:
	set_selected_block(block_id)


## 直接设置当前选中方块的显示（用于 HUD 晚于建造交互创建时的初始化补偿）。
func set_selected_block(block_id: StringName) -> void:
	var definition: BlockDefinition = BlockCatalog.get_definition(_catalog, block_id)
	if definition == null:
		_selection_label.text = "选中：无"
		return
	_selection_label.text = "选中：%s" % definition.describe()


func _on_hull_changed(hull: int, hull_max: int) -> void:
	_hull = hull
	_hull_max = hull_max
	_hull_label.text = "船体 %d/%d" % [hull, hull_max]
	_refresh_repair_button()


func _on_scrap_changed(current_scrap: int, _delta: int, _reason: StringName) -> void:
	_scrap = current_scrap
	_scrap_label.text = "废料 %d" % current_scrap
	_refresh_repair_button()


func _on_night_report(repairs: int, survived: bool) -> void:
	var life_text: String = "存活" if survived else "沉没"
	_report_text = "本夜修复 %d 处 · %s" % [repairs, life_text]
	_report_active = true
	_status_label.add_theme_color_override("font_color", COLOR_ALIVE if survived else COLOR_SUNK)
	_refresh_status()


func _on_placement_rejected(reason: StringName, _origin: Vector2i, _size: Vector2i) -> void:
	_hint_text = "无法放置：%s" % _reason_text(reason)
	if not _report_active:
		_status_label.add_theme_color_override("font_color", COLOR_NORMAL)
	_refresh_status()


## 悬停预览三态提示：绿 = 可立即建造，琥珀黄 = 缺废料，红 = 具体拦截原因。
func _on_build_preview_changed(state: int, _cell: Vector2i, reason: StringName, detail: StringName) -> void:
	if _report_active:
		return
	match state:
		BuildController.PreviewState.OK:
			_hint_text = ""
		BuildController.PreviewState.NO_SCRAP:
			_hint_text = "缺废料"
		_:
			_hint_text = "无法放置：%s" % _reason_text(reason, detail)
	_status_label.add_theme_color_override("font_color", COLOR_NORMAL)
	_refresh_status()


## 拆除被拒时的补充提示（例如“需先拆除相连的高架平台”）。
func _on_placement_rejected_detail(_reason: StringName, _origin: Vector2i, detail: StringName) -> void:
	var detail_text: String = _detail_text(detail)
	if detail_text == "":
		return
	_hint_text = detail_text
	if not _report_active:
		_status_label.add_theme_color_override("font_color", COLOR_NORMAL)
	_refresh_status()


## 状态栏按优先级渲染：战报优先于建造提示。
func _refresh_status() -> void:
	if _status_label == null:
		return
	if _report_active:
		_status_label.text = _report_text
		return
	_status_label.text = _hint_text


## 切换白昼计时：手动模式（不自动进黑夜）/ 限时模式（45s 倒计时）。
func _on_toggle_day_timer() -> void:
	if _cycle == null:
		return
	_cycle.set_day_timer_enabled(not _cycle.is_day_timer_enabled())
	if _timer_toggle_button != null:
		_timer_toggle_button.text = _day_timer_text()
	_update_main_button_text()


func _day_timer_text() -> String:
	if _cycle == null:
		return "白昼: --"
	if _cycle.is_day_timer_enabled():
		return "白昼: %ds" % int(_cycle.day_duration)
	return "白昼: 手动"


## 主按钮文案按阶段给全称：白昼“进入黑夜”、黑夜“跳过黑夜”、结算“下一天”。
## 按钮已加宽到 MAIN_BUTTON_MIN_WIDTH，文字不会被裁成“跳过”。
func _update_main_button_text() -> void:
	if _main_button == null or _cycle == null:
		return
	match _cycle.phase:
		GameCycle.Phase.DAY:
			_main_button.text = "进入黑夜"
		GameCycle.Phase.NIGHT:
			_main_button.text = "跳过黑夜"
		_:
			_main_button.text = "下一天"


func _on_force_phase() -> void:
	if _cycle == null:
		return
	_cycle.force_next_phase()


func _phase_text(phase: int) -> String:
	match phase:
		GameCycle.Phase.NIGHT:
			return "黑夜"
		GameCycle.Phase.SUMMARY:
			return "结算"
		_:
			return "白昼"


## 补充提示码对应的文案（没有补充信息时返回空串）。
func _detail_text(detail: StringName) -> String:
	match detail:
		M2DeckOps.DETAIL_PLATFORM_CHAIN:
			return "需先拆除相连的高架平台"
		M2DeckOps.DETAIL_PARTITION_ABOVE:
			return "需先拆除上方的舱内隔墙"
	return ""


func _reason_text(reason: StringName, detail: StringName = &"") -> String:
	var detail_text: String = _detail_text(detail)
	if detail_text != "":
		return detail_text
	match reason:
		GridModel.REASON_OUT_OF_BOUNDS:
			return "越界"
		GridModel.REASON_OCCUPIED:
			return "已被占用"
		GridModel.REASON_BLOCKED_CELL:
			return "该格不可放置（虚空 / 舷窗 / 隔墙 / 平台）"
		GridModel.REASON_INVALID_SIZE:
			return "尺寸非法"
		M2DeckOps.ERR_NO_SUPPORT:
			return "缺少支撑"
		M2DeckOps.ERR_NOT_ADJACENT:
			return "不与已有甲板相邻"
		M2DeckOps.ERR_WRONG_ROW:
			return "这里不能这样建"
		M2DeckOps.ERR_CORE_PLATFORM:
			return "核心破板不可拆"
		M2DeckOps.ERR_NOT_OUTERMOST:
			return "只能拆最外侧甲板"
		M2DeckOps.ERR_LOAD_BEARING:
			return "这一段正在承重"
		M2DeckOps.ERR_DISCONNECT:
			return "需先拆除上方悬挑部分"
		M2DeckOps.ERR_NO_TARGET:
			return "无可拆除目标"
		M2DeckOps.ERR_BREAKER_BOX:
			return "塞钱箱（总电闸）不可拆"
		BuildController.REASON_NO_SCRAP:
			return "废料不足"
		_:
			return str(reason)


# —— M2 Step 2 水电警示横幅 ——

## 顶栏下方的醒目警示条：只在跳闸或过载保护缓冲期间显示。
func _build_alert_banner() -> void:
	_alert_label = Label.new()
	_alert_label.name = "AlertBanner"
	_alert_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_alert_label.offset_top = get_total_height()
	_alert_label.offset_bottom = get_total_height() + ALERT_HEIGHT
	_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_alert_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert_label.add_theme_font_size_override("font_size", ALERT_FONT_SIZE)
	_alert_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_alert_label.visible = false
	add_child(_alert_label)


## 黎明水电结算展示（N2）：明确提示是否触发 >=80% 扣耐久与排去 60% 后的残余水位及供电态。
func set_dawn_flood_summary(
	flood_damaged: bool,
	residual_max_level: float,
	power_tripped: bool,
	power_restored: bool = false
) -> void:
	_dawn_flood_damaged = flood_damaged
	var pct: int = roundi(residual_max_level)
	var power_text: String = "仍处跳闸停电"
	if not power_tripped:
		power_text = "供电已随黎明恢复" if power_restored else "供电正常"
	if flood_damaged:
		_dawn_summary_text = "黎明水电结算：高水位 >=80%% 触发泡水扣 1 船体耐久！已排去 60%% 积水，残余最高 %d%%（%s）" % [pct, power_text]
	else:
		_dawn_summary_text = "黎明水电结算：未达 80%% 泡水红线（安全）· 已自动排去 60%% 积水，残余最高 %d%%（%s）" % [pct, power_text]
	_dawn_summary_active = true
	if _report_active and _report_text != "":
		var short_flood: String = "泡水-1耐久" if flood_damaged else ("余水%d%%" % pct)
		if not _report_text.contains("泡水") and not _report_text.contains("余水"):
			_report_text = "%s · %s" % [_report_text, short_flood]
		_refresh_status()
	_refresh_alert()


func get_dawn_summary_text() -> String:
	return _dawn_summary_text


func _refresh_alert() -> void:
	if _alert_label == null:
		return
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.set_corner_radius_all(0)
	if _dawn_summary_active and _phase == GameCycle.Phase.SUMMARY:
		_alert_label.text = _dawn_summary_text
		box.bg_color = COLOR_ALERT_DAWN_DAMAGE_BG if _dawn_flood_damaged else COLOR_ALERT_DAWN_SAFE_BG
	elif _alert_tripped:
		_alert_label.text = ALERT_TRIPPED_TEXT
		box.bg_color = COLOR_ALERT_BG
	elif _alert_buffer_seconds > 0.0:
		_alert_label.text = ALERT_BUFFER_TEXT % _alert_buffer_seconds
		box.bg_color = COLOR_ALERT_BUFFER_URGENT_BG if _alert_buffer_seconds <= 5.0 else COLOR_ALERT_BUFFER_BG
	else:
		_alert_label.text = ""
		_alert_label.visible = false
		return
	_alert_label.add_theme_stylebox_override("normal", box)
	_alert_label.visible = true


func _on_breaker_tripped() -> void:
	_alert_tripped = true
	_refresh_alert()


func _on_breaker_reset() -> void:
	_alert_tripped = false
	_refresh_alert()


func _on_overload_buffer_updated(seconds_left: float) -> void:
	_alert_buffer_seconds = seconds_left
	_refresh_alert()


## 当前警示横幅文本（自检与调试用）。
func get_alert_text() -> String:
	if _alert_label == null:
		return ""
	return _alert_label.text


## 警示横幅当前是否显示（自检与调试用）。
func is_alert_visible() -> bool:
	return _alert_label != null and _alert_label.visible