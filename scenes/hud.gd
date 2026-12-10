
class_name SandboxHud
extends CanvasLayer
## 极简顶部 HUD：天数 / 阶段 / 倒计时 / 当前选中方块 / 船体 / 夜间战报 / 阶段切换按钮。
##
## 只读展示 + 一个调试按钮，不直接改网格数据；阶段切换走 GameCycle.force_next_phase()。

const HUD_HEIGHT: float = 30.0
const FONT_SIZE: int = 12

var _catalog: Dictionary = {}
var _cycle: GameCycle = null

var _day_label: Label = null
var _phase_label: Label = null
var _timer_label: Label = null
var _selection_label: Label = null
var _hull_label: Label = null
var _hint_label: Label = null


func setup(catalog: Dictionary, cycle: GameCycle) -> void:
	_catalog = catalog
	_cycle = cycle

	var panel: Panel = Panel.new()
	panel.name = "HudPanel"
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.offset_bottom = HUD_HEIGHT
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_color_override("panel_color", Color(0.07, 0.08, 0.11, 0.92))
	add_child(panel)

	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8.0
	row.offset_right = -8.0
	row.offset_top = 3.0
	row.offset_bottom = -3.0
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)

	_day_label = _make_label("第 1 天")
	_phase_label = _make_label("白昼")
	_timer_label = _make_label("倒计时 -- s")
	_selection_label = _make_label("选中：无")
	_hull_label = _make_label("船体 --")
	_hint_label = _make_label("")
	row.add_child(_day_label)
	row.add_child(_phase_label)
	row.add_child(_timer_label)
	row.add_child(_selection_label)
	row.add_child(_hull_label)
	row.add_child(_hint_label)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)

	var button: Button = Button.new()
	button.text = "跳过阶段"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_force_phase)
	row.add_child(button)

	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.day_started.connect(_on_day_started)
	EventBus.night_started.connect(_on_day_started)
	EventBus.summary_started.connect(_on_day_started)
	EventBus.block_selection_changed.connect(_on_selection_changed)
	EventBus.placement_rejected.connect(_on_placement_rejected)
	EventBus.hull_changed.connect(_on_hull_changed)
	EventBus.night_report.connect(_on_night_report)

	if _cycle != null:
		_day_label.text = "第 %d 天" % _cycle.day_index
		_phase_label.text = _phase_text(_cycle.phase)


func _process(_delta: float) -> void:
	if _cycle == null or _timer_label == null:
		return
	_timer_label.text = "倒计时 %d s" % ceili(_cycle.time_left)


func _make_label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	return label


func _on_day_started(day_index: int) -> void:
	_day_label.text = "第 %d 天" % day_index


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	_phase_label.text = _phase_text(new_phase)
	_hint_label.text = ""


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
	_hull_label.text = "船体 %d/%d" % [hull, hull_max]


func _on_night_report(repairs: int, survived: bool) -> void:
	var life_text: String = "存活" if survived else "沉没"
	_hint_label.text = "本夜修复 %d 处 · %s" % [repairs, life_text]


func _on_placement_rejected(reason: StringName, _origin: Vector2i, _size: Vector2i) -> void:
	_hint_label.text = "无法放置：%s" % _reason_text(reason)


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


func _reason_text(reason: StringName) -> String:
	match reason:
		GridModel.REASON_OUT_OF_BOUNDS:
			return "越界"
		GridModel.REASON_OCCUPIED:
			return "已被占用"
		GridModel.REASON_BLOCKED_CELL:
			return "该格不可放置（虚空 / 舷窗）"
		GridModel.REASON_INVALID_SIZE:
			return "尺寸非法"
		_:
			return str(reason)
