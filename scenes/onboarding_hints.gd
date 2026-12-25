extends Control
## 新档三层轻教学（非阻塞实机引导）：
## 1) 开局三句话总览卡（新档第 1 天首次进入显示一次，知道了 / 跳过教学关闭）；
## 2) 第 1 天 3 步整备清单（小巧角落条，满足条件自动打勾变灰，全部完成或进入黑夜自动收起）；
## 3) 第 1 夜按事件首次触发的即时提示（破洞 / 破窗 / 跳闸-同格冲突各一条，绝不一股脑全弹）。
## 红线：所有面板本体 MOUSE_FILTER_IGNORE，仅按钮可点；仅新档生效（读档完全禁用）。

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
const OVERVIEW_STEP: String = "overview"
const STEP_POWER: String = "day1_power"
const STEP_DRAIN: String = "day1_drain"
const STEP_HULL: String = "day1_hull"
const NIGHT_LEAK_STEP: String = "first_leak"
const NIGHT_WINDOW_STEP: String = "first_window"
const NIGHT_POWER_STEP: String = "first_power"

const OVERVIEW_TITLE: String = "航行总览 · 三句话看懂核心循环"
const OVERVIEW_LINES: Array[String] = [
	"1. 白昼：安全建造与布局（不限时），备齐电源、水泵与船舱结构，准备好后点右上角【进入黑夜】；",
	"2. 黑夜：风浪会制造破洞、破窗与跳闸，考验你的船舱与电力布局；",
	"3. 胜负：船体归零或全船沉没即航行失败，撑过航程即可凯旋。",
]

const CHECK_POWER_EXISTING: String = "打开左侧【能源与家具】或悬停配电箱查看青色供电范围"
const CHECK_POWER_BUILD: String = "打开左侧【能源与家具】建造 1 座配电箱"
const CHECK_DRAIN: String = "在青色供电范围内建造 1 台抽水泵"
const CHECK_HULL: String = "试试底部【扩建】或白昼空手右键拆除（100% 返还），准备好后点【进入黑夜】"

const HINT_LEAK: String = "靠近破洞危机按住 [E] 堵漏，超时会扣船体并持续进水"
const HINT_WINDOW: String = "破窗危机！按住 [E] 抢修，超时将直接扣除 1 点船体并瞬间大灌水（船体归零即沉船）"
const HINT_POWER: String = "电箱跳闸或水泵短路！靠近故障设备按住 [E] 合闸复位；同格有多个目标时按 [Tab] 切换"

const CHECKLIST_STEPS: Array[String] = [STEP_POWER, STEP_DRAIN, STEP_HULL]
const NIGHT_STEPS: Array[String] = [NIGHT_LEAK_STEP, NIGHT_WINDOW_STEP, NIGHT_POWER_STEP]

var _cycle: GameCycle = null
var _controller: BuildController = null
var _flood: FloodSystem = null
var _hazards: HazardManager = null
var _hud: Node = null
var _blocked_provider: Callable = Callable()

var _enabled_new_save: bool = true
var _loaded_save: bool = false
var _skipped_all: bool = false
var _overview_dismissed: bool = false
var _checklist_finished: bool = false
var _hull_action_done: bool = false

var _step_done: Dictionary = {STEP_POWER: false, STEP_DRAIN: false, STEP_HULL: false}
var _step_texts: Dictionary = {STEP_POWER: CHECK_POWER_EXISTING, STEP_DRAIN: CHECK_DRAIN, STEP_HULL: CHECK_HULL}
var _checklist_step_labels: Dictionary = {}

var _active_card: String = ""
var _current_step: String = ""
var _hint_hazard_kind: StringName = &""
var _repairs_at_show: int = 0
var _pending_night: Array[String] = []
var _leak_shown: bool = false
var _window_shown: bool = false
var _power_shown: bool = false
var _show_checklist: bool = false

## 通用夜间即时提示条（旧接口 _panel / _label / _close_btn 保持兼容）。
var _panel: PanelContainer = null
var _label: Label = null
var _close_btn: Button = null
var _night_skip_btn: Button = null

## 开局三句话总览卡。
var _overview_holder: CenterContainer = null
var _overview_panel: PanelContainer = null
var _overview_label: Label = null
var _overview_ok_btn: Button = null
var _overview_skip_btn: Button = null

## 第 1 天 3 步清单条。
var _checklist_panel: PanelContainer = null
var _checklist_title: Label = null
var _checklist_skip_btn: Button = null


func setup(cycle: GameCycle, controller: BuildController, flood: FloodSystem, hazards: HazardManager, hud: Node) -> void:
	_cycle = cycle
	_controller = controller
	_flood = flood
	_hazards = hazards
	_hud = hud
	name = "OnboardingHints"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 58
	_build_ui()
	_repairs_at_show = _hazards.get_repairs() if _hazards != null else 0
	if not EventBus.hazard_spawned.is_connected(_on_hazard_spawned):
		EventBus.hazard_spawned.connect(_on_hazard_spawned)
	if not EventBus.breaker_tripped.is_connected(_on_breaker_tripped):
		EventBus.breaker_tripped.connect(_on_breaker_tripped)
	if not EventBus.structure_built.is_connected(_on_structure_built):
		EventBus.structure_built.connect(_on_structure_built)
	if not EventBus.hull_expanded.is_connected(_on_hull_expanded):
		EventBus.hull_expanded.connect(_on_hull_expanded)
	if not EventBus.block_removed.is_connected(_on_block_removed):
		EventBus.block_removed.connect(_on_block_removed)
	set_process(true)
	_update_visibility()


func set_blocked_provider(provider: Callable) -> void:
	_blocked_provider = provider


func _exit_tree() -> void:
	if EventBus.hazard_spawned.is_connected(_on_hazard_spawned):
		EventBus.hazard_spawned.disconnect(_on_hazard_spawned)
	if EventBus.breaker_tripped.is_connected(_on_breaker_tripped):
		EventBus.breaker_tripped.disconnect(_on_breaker_tripped)
	if EventBus.structure_built.is_connected(_on_structure_built):
		EventBus.structure_built.disconnect(_on_structure_built)
	if EventBus.hull_expanded.is_connected(_on_hull_expanded):
		EventBus.hull_expanded.disconnect(_on_hull_expanded)
	if EventBus.block_removed.is_connected(_on_block_removed):
		EventBus.block_removed.disconnect(_on_block_removed)


func _build_ui() -> void:
	_build_overview()
	_build_checklist()
	_build_night_panel()


func _make_panel_style(alpha: float, border_col: Color, radius: int = 5, margin_x: float = 12.0, margin_y: float = 8.0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.045, 0.068, 0.098, alpha)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin_x
	sb.content_margin_right = margin_x
	sb.content_margin_top = margin_y
	sb.content_margin_bottom = margin_y
	return sb


func _make_small_button(text: String, node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.custom_minimum_size = Vector2(0.0, 28.0)
	button.add_theme_font_size_override("font_size", 13)
	UkiyoThemePack.apply_wood_button(button, 14.0, 3.0)
	return button


func _build_overview() -> void:
	_overview_holder = CenterContainer.new()
	_overview_holder.name = "TutorialOverviewHolder"
	_overview_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overview_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overview_holder.offset_left = 0.0
	_overview_holder.offset_right = 0.0
	_overview_holder.offset_top = 84.0
	_overview_holder.offset_bottom = -150.0
	add_child(_overview_holder)
	_overview_panel = PanelContainer.new()
	_overview_panel.name = "TutorialOverviewPanel"
	_overview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overview_panel.custom_minimum_size = Vector2(840.0, 0.0)
	UkiyoThemePack.apply_washi_panel(_overview_panel, Vector4(24.0, 18.0, 24.0, 18.0), UkiyoThemePack.WASHI_SAFE_MARGIN)
	_overview_holder.add_child(_overview_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	_overview_panel.add_child(box)
	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 8)
	box.add_child(title_row)
	var title := Label.new()
	title.name = "TutorialOverviewTitle"
	title.text = OVERVIEW_TITLE
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	UkiyoThemePack.apply_washi_label(title, UkiyoThemePack.INK_DARK, true)
	title_row.add_child(title)
	_overview_skip_btn = _make_small_button("跳过教学", "TutorialSkipAllOverview")
	_overview_skip_btn.tooltip_text = "跳过全部新手引导与第 1 夜即时提示"
	_overview_skip_btn.pressed.connect(skip_all)
	title_row.add_child(_overview_skip_btn)
	_overview_label = Label.new()
	_overview_label.name = "TutorialOverviewLabel"
	_overview_label.text = "\n".join(OVERVIEW_LINES)
	_overview_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overview_label.custom_minimum_size = Vector2(800.0, 0.0)
	_overview_label.add_theme_font_size_override("font_size", 15)
	UkiyoThemePack.apply_washi_label(_overview_label, UkiyoThemePack.INK_MID, false)
	box.add_child(_overview_label)
	var buttons := HBoxContainer.new()
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	_overview_ok_btn = _make_small_button("知道了", "TutorialOverviewOk")
	UkiyoThemePack.apply_cinnabar_button(_overview_ok_btn, 18.0, 4.0)
	_overview_ok_btn.tooltip_text = "关闭总览卡，继续第 1 天整备清单"
	_overview_ok_btn.pressed.connect(dismiss_overview)
	buttons.add_child(_overview_ok_btn)
	_overview_holder.visible = false


func _build_checklist() -> void:
	_checklist_panel = PanelContainer.new()
	_checklist_panel.name = "TutorialChecklistPanel"
	_checklist_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_checklist_panel.custom_minimum_size = Vector2(468.0, 0.0)
	UkiyoThemePack.apply_cedar_bar(_checklist_panel, Vector4(14.0, 10.0, 14.0, 10.0))
	add_child(_checklist_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	_checklist_panel.add_child(box)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 6)
	box.add_child(header)
	_checklist_title = Label.new()
	_checklist_title.name = "TutorialChecklistTitle"
	_checklist_title.text = "新航指引 · 第 1 天整备清单"
	_checklist_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_checklist_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_checklist_title.add_theme_font_size_override("font_size", 14)
	UkiyoThemePack.apply_dark_label(_checklist_title, UkiyoThemePack.GOLD_TEXT, true)
	header.add_child(_checklist_title)
	_checklist_skip_btn = _make_small_button("跳过教学", "TutorialSkipAllChecklist")
	_checklist_skip_btn.tooltip_text = "跳过全部新手引导与第 1 夜即时提示"
	_checklist_skip_btn.pressed.connect(skip_all)
	header.add_child(_checklist_skip_btn)
	for step: String in CHECKLIST_STEPS:
		var label := Label.new()
		label.name = "TutorialStep_" + step
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(446.0, 0.0)
		label.add_theme_font_size_override("font_size", 13)
		UkiyoThemePack.apply_dark_label(label, UkiyoThemePack.PAPER_TEXT, false)
		label.text = "[未] " + str(_step_texts[step])
		box.add_child(label)
		_checklist_step_labels[step] = label
	_checklist_panel.visible = false


func _build_night_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "OnboardingPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(580.0, 0.0)
	UkiyoThemePack.apply_cedar_bar(_panel, Vector4(12.0, 8.0, 12.0, 8.0))
	add_child(_panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	_panel.add_child(row)
	_label = Label.new()
	_label.name = "OnboardingLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(470.0, 0.0)
	_label.add_theme_font_size_override("font_size", 13)
	UkiyoThemePack.apply_dark_label(_label, UkiyoThemePack.GOLD_TEXT, false)
	row.add_child(_label)
	_night_skip_btn = _make_small_button("跳过教学", "OnboardingSkipAll")
	_night_skip_btn.tooltip_text = "跳过全部剩余新手提示"
	_night_skip_btn.pressed.connect(skip_all)
	row.add_child(_night_skip_btn)
	_close_btn = Button.new()
	_close_btn.name = "OnboardingClose"
	_close_btn.text = "×"
	_close_btn.flat = true
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_close_btn.custom_minimum_size = Vector2(24.0, 24.0)
	_close_btn.add_theme_color_override("font_color", Color("d9c9a6"))
	_close_btn.add_theme_color_override("font_hover_color", Color("ffffff"))
	_close_btn.tooltip_text = "关闭提示"
	_close_btn.pressed.connect(dismiss_current)
	row.add_child(_close_btn)
	_panel.visible = false


func _process(_delta: float) -> void:
	_update_visibility()


func _on_hazard_spawned(hazard_kind: StringName, _cell: Vector2i) -> void:
	if not _is_tutorial_active() or _cycle == null or _cycle.phase != GameCycle.Phase.NIGHT:
		return
	var kind_text: String = str(hazard_kind)
	if _is_leak_kind(hazard_kind):
		if not _leak_shown:
			_leak_shown = true
			_enqueue_night_hint(NIGHT_LEAK_STEP, hazard_kind)
	elif kind_text.contains("window"):
		if not _window_shown:
			_window_shown = true
			_enqueue_night_hint(NIGHT_WINDOW_STEP, hazard_kind)
	_update_visibility()


func _is_leak_kind(hazard_kind: StringName) -> bool:
	return hazard_kind == FloodSystem.LEAK_KIND or str(hazard_kind) == "leak" or str(hazard_kind) == "hull_leak"


func _on_breaker_tripped() -> void:
	if not _is_tutorial_active() or _cycle == null or _cycle.phase != GameCycle.Phase.NIGHT:
		return
	_trigger_power_hint()
	_update_visibility()


func _on_structure_built() -> void:
	if _is_tutorial_active():
		_hull_action_done = true


func _on_hull_expanded(_cells: Array[Vector2i], _kind: StringName) -> void:
	if _is_tutorial_active():
		_hull_action_done = true


func _on_block_removed(_block_id: StringName, _origin: Vector2i, _occupant_id: int) -> void:
	if _is_tutorial_active():
		_hull_action_done = true


func _is_tutorial_active() -> bool:
	return _enabled_new_save and not _loaded_save and not _skipped_all


func _is_blocked() -> bool:
	if not _blocked_provider.is_valid():
		return false
	var raw: Variant = _blocked_provider.call()
	return raw is bool and bool(raw)


func _trigger_power_hint() -> void:
	if _power_shown:
		return
	_power_shown = true
	_enqueue_night_hint(NIGHT_POWER_STEP, &"")


func _enqueue_night_hint(step: String, hazard_kind: StringName) -> void:
	if _active_card == step or _pending_night.has(step):
		return
	if _active_card == "" and not (_overview_holder != null and _overview_holder.visible):
		_activate_night_hint(step, hazard_kind)
	else:
		_pending_night.append(step)


func _activate_night_hint(step: String, hazard_kind: StringName) -> void:
	_active_card = step
	_current_step = step
	_hint_hazard_kind = hazard_kind
	_repairs_at_show = _hazards.get_repairs() if _hazards != null else 0
	if _label != null:
		_label.text = _hint_text_for(step)


func _hint_text_for(step: String) -> String:
	match step:
		NIGHT_LEAK_STEP:
			return HINT_LEAK
		NIGHT_WINDOW_STEP:
			return HINT_WINDOW
		NIGHT_POWER_STEP:
			return HINT_POWER
		OVERVIEW_STEP:
			return "\n".join(OVERVIEW_LINES)
	return ""


func _has_any_power_source() -> bool:
	if _flood == null:
		return false
	_flood.refresh_power_distribution_if_dirty()
	return not _flood.get_sources().is_empty()


func _has_running_power_source() -> bool:
	if _flood == null:
		return false
	_flood.refresh_power_distribution_if_dirty()
	return _flood.has_running_source()


func _has_powered_pump() -> bool:
	if _flood == null or _controller == null:
		return false
	_flood.refresh_power_distribution_if_dirty()
	if not _flood.has_running_source():
		return false
	var grid: GridModel = _controller.get("_grid") as GridModel
	if grid == null:
		return false
	for occ: GridModel.Occupant in grid.get_all_occupants():
		if not occ.has_trait(FloodSystem.PUMP_TRAIT):
			continue
		if not _flood.is_pump_cell_effective(occ.origin):
			continue
		var comp: FloodSystem.Compartment = _flood.get_compartment_at(occ.origin)
		if comp != null and _flood.is_compartment_powered(comp.id):
			return true
	return false


func _refresh_checklist_state() -> void:
	_step_done[STEP_POWER] = _has_running_power_source()
	_step_done[STEP_DRAIN] = _has_powered_pump()
	if _hull_action_done or _cycle == null or _cycle.phase != GameCycle.Phase.DAY:
		_step_done[STEP_HULL] = true
	_step_texts[STEP_POWER] = CHECK_POWER_EXISTING if _has_any_power_source() else CHECK_POWER_BUILD
	_step_texts[STEP_DRAIN] = CHECK_DRAIN
	_step_texts[STEP_HULL] = CHECK_HULL
	for step: String in CHECKLIST_STEPS:
		var label: Label = _checklist_step_labels.get(step, null) as Label
		if label == null:
			continue
		var done: bool = bool(_step_done.get(step, false))
		label.text = ("[已] " if done else "[未] ") + str(_step_texts[step])
		label.add_theme_color_override("font_color", UkiyoThemePack.GOOD_SAGE if done else UkiyoThemePack.PAPER_TEXT)


func _all_steps_done() -> bool:
	for step: String in CHECKLIST_STEPS:
		if not bool(_step_done.get(step, false)):
			return false
	return true


func _poll_night_triggers() -> void:
	if _cycle == null or _cycle.phase != GameCycle.Phase.NIGHT:
		return
	if not _power_shown and _flood != null:
		_flood.refresh_power_distribution_if_dirty()
		if _flood.is_power_tripped() or not _flood.get_fault_cells().is_empty():
			_trigger_power_hint()
	if _hazards != null:
		for hazard: Interactable in _hazards.get_active_hazards():
			var kind: StringName = hazard.get_kind()
			if _is_leak_kind(kind) and not _leak_shown:
				_leak_shown = true
				_enqueue_night_hint(NIGHT_LEAK_STEP, kind)
			elif str(kind).contains("window") and not _window_shown:
				_window_shown = true
				_enqueue_night_hint(NIGHT_WINDOW_STEP, kind)


func _should_auto_dismiss(step: String) -> bool:
	match step:
		NIGHT_LEAK_STEP, NIGHT_WINDOW_STEP:
			if _hazards == null:
				return true
			return _hazards.get_active_count() == 0 or _hazards.get_repairs() > _repairs_at_show
		NIGHT_POWER_STEP:
			if _flood == null:
				return true
			_flood.refresh_power_distribution_if_dirty()
			return not _flood.is_power_tripped() and _flood.get_fault_cells().is_empty()
	return false


func _update_visibility() -> void:
	if not _enabled_new_save or _loaded_save or _cycle == null or _skipped_all:
		_hide_all()
		_sync_energy_hint(false)
		return
	if _is_blocked():
		_hide_visual_only()
		_sync_energy_hint(false)
		return
	var is_day1_day: bool = _cycle.day_index == 1 and _cycle.phase == GameCycle.Phase.DAY
	# —— 总览卡（新档第 1 天首次进入显示一次）——
	if is_day1_day and not _overview_dismissed and _active_card == "":
		_active_card = OVERVIEW_STEP
		_current_step = OVERVIEW_STEP
	elif _active_card == OVERVIEW_STEP and not is_day1_day:
		_active_card = ""
		_current_step = ""
	# —— 第 1 天 3 步整备清单（时序解耦：先让玩家读完居中总览卡，点【知道了】后再显示右上角清单）——
	if is_day1_day and not _checklist_finished:
		_refresh_checklist_state()
		_show_checklist = _overview_dismissed and _active_card != OVERVIEW_STEP
		if _show_checklist and _all_steps_done():
			_checklist_finished = true
			_show_checklist = false
	elif _cycle.phase != GameCycle.Phase.DAY and not _checklist_finished:
		# 进入黑夜自动收起清单（并视作整备完成）。
		_hull_action_done = true
		_checklist_finished = true
		_show_checklist = false
	else:
		_show_checklist = is_day1_day and not _checklist_finished and _overview_dismissed and _active_card != OVERVIEW_STEP
	# —— 第 1 夜按事件首次触发 ——
	if _cycle.phase == GameCycle.Phase.NIGHT:
		_poll_night_triggers()
		if _is_night_card_str(_active_card) and _should_auto_dismiss(_active_card):
			_active_card = ""
			_current_step = ""
			_hint_hazard_kind = &""
		if _active_card == "" and not _pending_night.is_empty():
			var next_step: String = str(_pending_night.pop_front())
			_activate_night_hint(next_step, &"")
	# 黑夜结束清理残留夜间提示
	if _cycle.phase != GameCycle.Phase.NIGHT and _is_night_card_str(_active_card):
		_active_card = ""
		_current_step = ""
		_pending_night.clear()
	# —— 应用显隐与布局 ——
	if _overview_holder != null:
		_overview_holder.visible = (_active_card == OVERVIEW_STEP)
	if _panel != null:
		_panel.visible = _is_night_card_str(_active_card)
		if _panel.visible:
			_label.text = _hint_text_for(_active_card)
	if _checklist_panel != null:
		_checklist_panel.visible = _show_checklist
	_layout_cards()
	_sync_energy_hint(_show_checklist and not bool(_step_done.get(STEP_DRAIN, false)))


func _active_card_starts_with_night() -> bool:
	return _is_night_card_str(_active_card)


func _is_night_card_str(card_id: String) -> bool:
	return NIGHT_STEPS.has(card_id)


func _layout_cards() -> void:
	var vp_size: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1280.0, 720.0)
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	if _checklist_panel != null and _checklist_panel.visible:
		_checklist_panel.reset_size()
		var cw: float = maxf(_checklist_panel.size.x, _checklist_panel.custom_minimum_size.x)
		_checklist_panel.size = Vector2(cw, _checklist_panel.get_combined_minimum_size().y)
		_checklist_panel.position = Vector2(vp_size.x - cw - 12.0, 108.0)
	if _panel != null and _panel.visible:
		_panel.reset_size()
		var pw: float = maxf(_panel.get_combined_minimum_size().x, _panel.custom_minimum_size.x)
		_panel.size = Vector2(pw, _panel.get_combined_minimum_size().y)
		_panel.position = Vector2(vp_size.x - pw - 12.0, 108.0)


func _hide_visual_only() -> void:
	if _overview_holder != null:
		_overview_holder.visible = false
	if _panel != null:
		_panel.visible = false
	if _checklist_panel != null:
		_checklist_panel.visible = false


func _hide_all() -> void:
	_hide_visual_only()


func _sync_energy_hint(enabled: bool) -> void:
	if _hud == null or not is_instance_valid(_hud) or not _hud.has_method("set_build_menu_energy_hint"):
		return
	var want: bool = enabled
	if want and _hud.has_method("get_build_tab") and str(_hud.call("get_build_tab")) == "energy":
		want = false
	_hud.call("set_build_menu_energy_hint", want)


## 总览卡「知道了」：仅关闭总览，保留整备清单。
func dismiss_overview() -> void:
	_overview_dismissed = true
	if _active_card == OVERVIEW_STEP:
		_active_card = ""
		_current_step = ""
	_update_visibility()


## 手动关闭当前提示（夜间提示条 ×）：标记已读，不再重复弹出。
func dismiss_current() -> void:
	if _is_night_card_str(_active_card):
		_active_card = ""
		_current_step = ""
		_hint_hazard_kind = &""
	elif _active_card == OVERVIEW_STEP:
		_overview_dismissed = true
		_active_card = ""
		_current_step = ""
	if _panel != null:
		_panel.visible = false
	_update_visibility()


## 跳过全部教学（所有引导卡上的「跳过教学」按钮共用）：立即关闭并永不弹出。
func skip_all() -> void:
	_skipped_all = true
	_overview_dismissed = true
	_checklist_finished = true
	_active_card = ""
	_current_step = ""
	_pending_night.clear()
	_hide_all()
	_sync_energy_hint(false)


## 读档后彻底禁用新手提示（仅新档展示）。
func disable_for_loaded_save() -> void:
	_loaded_save = true
	_active_card = ""
	_current_step = ""
	_pending_night.clear()
	_hide_all()
	_sync_energy_hint(false)


## 重新开启新档提示（确认开新局时调用）。
func reset_for_new_save() -> void:
	_loaded_save = false
	_enabled_new_save = true
	_skipped_all = false
	_overview_dismissed = false
	_checklist_finished = false
	_hull_action_done = false
	_active_card = ""
	_current_step = ""
	_hint_hazard_kind = &""
	_pending_night.clear()
	_leak_shown = false
	_window_shown = false
	_power_shown = false
	_show_checklist = false
	for step: String in CHECKLIST_STEPS:
		_step_done[step] = false
	_step_texts[STEP_POWER] = CHECK_POWER_EXISTING
	_repairs_at_show = _hazards.get_repairs() if _hazards != null else 0
	_hide_all()
	_sync_energy_hint(false)
	_update_visibility()


func get_current_step() -> String:
	return _current_step


func get_current_hint_text() -> String:
	if _active_card == OVERVIEW_STEP and _overview_label != null and _overview_holder != null and _overview_holder.visible:
		return _overview_label.text
	if _panel != null and _panel.visible and _label != null:
		return _label.text
	return ""


func is_hint_visible() -> bool:
	return (_panel != null and _panel.visible) or (_overview_holder != null and _overview_holder.visible)


func is_overview_visible() -> bool:
	return _overview_holder != null and _overview_holder.visible


func get_overview_text() -> String:
	return "\n".join(OVERVIEW_LINES)


func get_overview_label() -> Label:
	return _overview_label


func get_overview_panel() -> PanelContainer:
	return _overview_panel


func get_overview_ok_button() -> Button:
	return _overview_ok_btn


func get_overview_skip_button() -> Button:
	return _overview_skip_btn


func is_checklist_visible() -> bool:
	return _checklist_panel != null and _checklist_panel.visible


func get_checklist_panel() -> PanelContainer:
	return _checklist_panel


func get_checklist_skip_button() -> Button:
	return _checklist_skip_btn


func get_night_hint_panel() -> PanelContainer:
	return _panel


func get_night_hint_skip_button() -> Button:
	return _night_skip_btn


func is_night_hint_visible() -> bool:
	return _panel != null and _panel.visible


func is_step_done(step: String) -> bool:
	return bool(_step_done.get(step, false))


func get_step_text(step: String) -> String:
	return str(_step_texts.get(step, ""))


func get_checklist_items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for step: String in CHECKLIST_STEPS:
		items.append({"step": step, "text": str(_step_texts.get(step, "")), "done": bool(_step_done.get(step, false))})
	return items


func is_skipped_all() -> bool:
	return _skipped_all


func is_checklist_finished() -> bool:
	return _checklist_finished


## 测试注入：强制显示某步（不改变完成标记以外的逻辑）。
func force_show_step(step: String) -> void:
	var target: String = step
	if target == "first_night" or target == "night":
		target = NIGHT_LEAK_STEP
	if target == OVERVIEW_STEP:
		_loaded_save = false
		_skipped_all = false
		_overview_dismissed = false
		_active_card = OVERVIEW_STEP
		_current_step = OVERVIEW_STEP
	elif NIGHT_STEPS.has(target):
		_active_card = target
		_current_step = target
		_label.text = _hint_text_for(target)
		_repairs_at_show = _hazards.get_repairs() if _hazards != null else 0
	_hide_visual_only()
	if _active_card == OVERVIEW_STEP:
		_overview_holder.visible = true
	elif _is_night_card_str(_active_card):
		_panel.visible = true
		_layout_cards()
