extends Control
## 新档第 1 天/第 1 夜 3 步非阻塞极简轻引导条（纯表现层，仅关闭按钮可点，其余穿透）。
## 可随完成自动消失，也可手动点 × 关闭；读档时完全禁用。

const STEP_NIGHT: String = "first_night"
const STEP_POWER: String = "first_power"
const STEP_DAY_BUILD: String = "day1_build"

const HINT_NIGHT: String = "靠近红色危机按住 [E] 堵漏/修窗，超时会扣船体并瞬间涌水"
const HINT_POWER: String = "水泵停转请按 [E] 合闸，超载请在白天加建配电箱/蓄电柜"
const HINT_DAY_BUILD: String = "白天右键拆除全额退料，鼠标悬停设备与头像可查看详情"

var _cycle: GameCycle = null
var _controller: BuildController = null
var _flood: FloodSystem = null
var _hazards: HazardManager = null
var _hud: Node = null
var _blocked_provider: Callable = Callable()

var _panel: PanelContainer = null
var _label: Label = null
var _close_btn: Button = null

var _enabled_new_save: bool = true
var _loaded_save: bool = false
var _current_step: String = ""

var _night_shown: bool = false
var _night_done: bool = false
var _power_shown: bool = false
var _power_done: bool = false
var _day_shown: bool = false
var _day_done: bool = false

var _repairs_baseline: int = 0
var _placed_baseline: int = 0
var _placed_count: int = 0


func setup(cycle: GameCycle, controller: BuildController, flood: FloodSystem, hazards: HazardManager, hud: Node) -> void:
	_cycle = cycle
	_controller = controller
	_flood = flood
	_hazards = hazards
	_hud = hud
	name = "OnboardingHints"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -572.0
	offset_right = -12.0
	offset_top = 108.0
	offset_bottom = 148.0
	z_index = 58
	_build_ui()
	_repairs_baseline = _hazards.get_repairs() if _hazards != null else 0
	_placed_count = 0
	_placed_baseline = 0
	if not EventBus.block_placed.is_connected(_on_block_placed):
		EventBus.block_placed.connect(_on_block_placed)
	if not EventBus.structure_built.is_connected(_on_structure_built):
		EventBus.structure_built.connect(_on_structure_built)
	set_process(true)
	_apply_visibility()


func set_blocked_provider(provider: Callable) -> void:
	_blocked_provider = provider


func _exit_tree() -> void:
	if EventBus.block_placed.is_connected(_on_block_placed):
		EventBus.block_placed.disconnect(_on_block_placed)
	if EventBus.structure_built.is_connected(_on_structure_built):
		EventBus.structure_built.disconnect(_on_structure_built)


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "OnboardingPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.085, 0.125, 0.88)
	sb.border_color = Color(0.78, 0.66, 0.42, 0.80)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	_panel.add_child(row)
	_label = Label.new()
	_label.name = "OnboardingLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color("ffe7b0"))
	row.add_child(_label)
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


func _on_block_placed(_block_id: StringName, _origin: Vector2i, _occupant_id: int) -> void:
	_placed_count += 1


func _on_structure_built() -> void:
	_placed_count += 1


func _is_blocked() -> bool:
	if not _blocked_provider.is_valid():
		return false
	var raw: Variant = _blocked_provider.call()
	return raw is bool and bool(raw)


func _update_visibility() -> void:
	if not _enabled_new_save or _loaded_save or _cycle == null:
		_hide_current()
		return
	if _is_blocked():
		if _panel != null:
			_panel.visible = false
		return
	# 1) 当前步骤完成检测。
	if _current_step != "":
		if _is_step_complete(_current_step):
			_mark_done(_current_step)
			_current_step = ""
			_hide_current()
	# 2) 触发下一步。
	if _current_step == "":
		if _cycle.phase == GameCycle.Phase.NIGHT and _cycle.day_index == 1 and not _night_shown and not _night_done:
			_show_step(STEP_NIGHT)
		elif _should_trigger_power() and (_night_done or not _night_shown or _cycle.phase == GameCycle.Phase.DAY):
			_show_step(STEP_POWER)
		elif _cycle.phase == GameCycle.Phase.DAY and _cycle.day_index == 1 and not _day_shown and not _day_done and _controller != null and _controller.get_mode() != BuildController.BuildMode.NONE:
			_show_step(STEP_DAY_BUILD)
	_apply_visibility()


func _should_trigger_power() -> bool:
	if _flood != null and _flood.is_power_tripped():
		return true
	if _hud != null and is_instance_valid(_hud) and _hud.has_method("has_overloaded_loads"):
		return bool(_hud.call("has_overloaded_loads"))
	return false


func _show_step(step: String) -> void:
	_current_step = step
	match step:
		STEP_NIGHT:
			_night_shown = true
			_label.text = HINT_NIGHT
		STEP_POWER:
			_power_shown = true
			_label.text = HINT_POWER
		STEP_DAY_BUILD:
			_day_shown = true
			_label.text = HINT_DAY_BUILD


func _is_step_complete(step: String) -> bool:
	match step:
		STEP_NIGHT:
			if _hazards == null:
				return true
			return _hazards.get_repairs() > _repairs_baseline or _cycle.phase != GameCycle.Phase.NIGHT
		STEP_POWER:
			return not _should_trigger_power()
		STEP_DAY_BUILD:
			return _placed_count > _placed_baseline or _cycle.phase != GameCycle.Phase.DAY or _cycle.day_index > 1
	return true


func _mark_done(step: String) -> void:
	match step:
		STEP_NIGHT:
			_night_done = true
		STEP_POWER:
			_power_done = true
		STEP_DAY_BUILD:
			_day_done = true


func _hide_current() -> void:
	if _panel != null:
		_panel.visible = false


func _apply_visibility() -> void:
	if _panel == null:
		return
	var show: bool = _current_step != "" and _enabled_new_save and not _loaded_save and not _is_blocked()
	_panel.visible = show


## 手动关闭当前提示（标记该步完成，不再重复弹出）。
func dismiss_current() -> void:
	if _current_step != "":
		_mark_done(_current_step)
	_current_step = ""
	_hide_current()


## 读档后彻底禁用新手提示（仅新档展示）。
func disable_for_loaded_save() -> void:
	_loaded_save = true
	_current_step = ""
	_hide_current()


## 重新开启新档提示（确认开新局时调用）。
func reset_for_new_save() -> void:
	_loaded_save = false
	_enabled_new_save = true
	_current_step = ""
	_night_shown = false
	_night_done = false
	_power_shown = false
	_power_done = false
	_day_shown = false
	_day_done = false
	_repairs_baseline = _hazards.get_repairs() if _hazards != null else 0
	_placed_count = 0
	_placed_baseline = 0
	_hide_current()


func get_current_step() -> String:
	return _current_step


func get_current_hint_text() -> String:
	if _panel != null and _panel.visible and _label != null:
		return _label.text
	return ""


func is_hint_visible() -> bool:
	return _panel != null and _panel.visible


## 测试注入：强制显示某一步（不改变完成标记以外的逻辑）。
func force_show_step(step: String) -> void:
	_show_step(step)
	_apply_visibility()
