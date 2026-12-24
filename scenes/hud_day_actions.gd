class_name HudDayActions
extends PanelContainer
## 白昼硬封顶行动点（AP）外挂面板（M3 Step 2b）。
##
## 职责边界：
## - 仅在 GameCycle.Phase.DAY 显示，NIGHT / SUMMARY 自动隐藏；
## - 定位在右下角镜头胶囊正上方安全区，严格避开顶栏、工具栏、左下同伴头像条与右下镜头胶囊；
## - 原地刷新按钮文案与 disabled 状态，绝不销毁重建按钮节点；按钮内部无遮挡子节点。

signal salvage_requested
signal prayer_requested
signal reception_requested
## 第 20 棒：白昼船员派遣入口按钮（标题区紧凑入口；0 同伴完全隐藏；不消耗 AP）。
signal dispatch_requested
## 第 24a 棒：白昼航线抉择入口按钮。
signal route_choice_requested

const COLOR_NORMAL: Color = Color(0.95, 0.92, 0.85, 1.0)
const COLOR_MUTED: Color = Color(0.75, 0.72, 0.66, 0.92)

var _ap_label: Label = null
var _salvage_button: Button = null
var _prayer_button: Button = null
var _dispatch_button: Button = null
var _reception_button: Button = null
var _route_button: Button = null
var _visitor_reception_available: bool = false
var _route_available: bool = false
var _route_locked: bool = false
var _route_tooltip: String = ""

var _ap_remaining: int = 1
var _ap_max: int = 1
var _prayed_today: bool = false
var _phase: int = GameCycle.Phase.DAY
var _modal_open: bool = false
var _dispatch_has_companions: bool = false
var _dispatch_remaining: int = 0
var _dispatch_limit: int = 1
var _narrow: bool = false
var prayer_spirit_jade: int = 0


func _ready() -> void:
	name = "HudDayActions"
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -8.0
	offset_bottom = -78.0
	mouse_filter = Control.MOUSE_FILTER_STOP

	var panel_sb: StyleBoxFlat = StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.11, 0.10, 0.09, 0.90)
	panel_sb.border_color = Color(0.56, 0.47, 0.34, 0.85)
	panel_sb.set_border_width_all(1)
	panel_sb.set_corner_radius_all(6)
	panel_sb.content_margin_left = 8.0
	panel_sb.content_margin_right = 8.0
	panel_sb.content_margin_top = 6.0
	panel_sb.content_margin_bottom = 6.0
	add_theme_stylebox_override("panel", panel_sb)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "DayActionsBox"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.name = "DayActionsHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 6)
	vbox.add_child(header)

	_ap_label = Label.new()
	_ap_label.name = "DayApLabel"
	_ap_label.text = "白昼行动：1/1"
	_ap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ap_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ap_label.theme_type_variation = &"BodyLabel"
	header.add_child(_ap_label)

	_dispatch_button = _make_action_button("同伴派遣 0/1", "CrewDispatchButton", Color(0.17, 0.30, 0.34, 1.0))
	_dispatch_button.pressed.connect(func() -> void: dispatch_requested.emit())
	header.add_child(_dispatch_button)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.name = "ActionButtonsRow"
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_row.add_theme_constant_override("separation", 6)
	vbox.add_child(btn_row)

	_salvage_button = _make_action_button("海上打捞 (1 AP)", "SalvageButton", Color(0.16, 0.34, 0.44, 1.0))
	_salvage_button.tooltip_text = "消耗 1 点白昼行动点打捞海上漂流物（仅弹窗成功开启时扣除 AP）"
	_salvage_button.pressed.connect(func() -> void: salvage_requested.emit())
	btn_row.add_child(_salvage_button)

	_prayer_button = _make_action_button("神社祈愿 (1 AP)", "PrayerButton", Color(0.42, 0.24, 0.18, 1.0))
	_prayer_button.pressed.connect(func() -> void: prayer_requested.emit())
	btn_row.add_child(_prayer_button)

	_route_button = _make_action_button("航线抉择", "RouteChoiceButton", Color(0.20, 0.28, 0.42, 1.0))
	_route_button.custom_minimum_size = Vector2(84.0, 24.0)
	_route_button.tooltip_text = "查看今日航线抉择"
	_route_button.visible = false
	_route_button.pressed.connect(func() -> void:
		if not _route_button.disabled and _route_button.visible:
			route_choice_requested.emit()
	)
	btn_row.add_child(_route_button)

	_reception_button = _make_action_button("有客来访 · 接待访客", "VisitorReceptionButton", Color(0.46, 0.14, 0.10, 1.0))
	_reception_button.tooltip_text = "接待来访贵宾（不消耗 AP）\n同主题两幅成展，三幅成盛展"
	_reception_button.custom_minimum_size = Vector2(168.0, 28.0)
	for state_name: String in ["normal", "hover", "pressed"]:
		var r_sb: StyleBoxFlat = StyleBoxFlat.new()
		r_sb.bg_color = Color(0.46, 0.14, 0.10, 1.0) if state_name == "normal" else (Color(0.60, 0.20, 0.13, 1.0) if state_name == "hover" else Color(0.34, 0.10, 0.07, 1.0))
		r_sb.border_color = Color("ffd76a")
		r_sb.set_border_width_all(2)
		r_sb.set_corner_radius_all(5)
		r_sb.content_margin_left = 10.0
		r_sb.content_margin_right = 10.0
		r_sb.content_margin_top = 3.0
		r_sb.content_margin_bottom = 3.0
		_reception_button.add_theme_stylebox_override(state_name, r_sb)
	_reception_button.add_theme_color_override("font_color", Color("ffe9a8"))
	_reception_button.add_theme_color_override("font_hover_color", Color("ffffff"))
	_reception_button.add_theme_color_override("font_pressed_color", Color("ffe9a8"))
	_reception_button.pressed.connect(func() -> void:
		if not _reception_button.disabled and _reception_button.visible:
			reception_requested.emit()
	)
	vbox.add_child(_reception_button)
	vbox.move_child(_reception_button, 0)
	_reception_button.visible = false

	_apply_state()


func _make_action_button(text: String, node_name: String, bg: Color) -> Button:
	var btn: Button = Button.new()
	btn.name = node_name
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.custom_minimum_size = Vector2(96.0, 24.0)
	btn.theme_type_variation = &"HudToolbarButton"
	var states: Dictionary = {
		"normal": bg,
		"hover": bg.lightened(0.14),
		"pressed": bg.darkened(0.15),
		"disabled": Color(0.18, 0.18, 0.18, 0.72),
		"focus": bg,
	}
	for state_name: String in states:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = states[state_name]
		sb.border_color = Color(0.62, 0.54, 0.40, 0.80) if state_name != "disabled" else Color(0.35, 0.35, 0.35, 0.55)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 7.0
		sb.content_margin_right = 7.0
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 3.0
		btn.add_theme_stylebox_override(state_name, sb)
	return btn


func _gui_input(event: InputEvent) -> void:
	if visible and (event is InputEventMouseButton or event is InputEventMouseMotion):
		accept_event()


## 原地刷新 AP 文本、按钮禁用状态与阶段显隐（绝不重建按钮节点）。
func refresh_state(
	ap_remaining: int,
	ap_max: int,
	prayed_today: bool,
	phase: int,
	modal_open: bool = false,
	dispatch_has_companions: bool = false,
	dispatch_remaining: int = 0,
	dispatch_limit: int = 1,
	narrow: bool = false,
	route_available: bool = false,
	route_locked: bool = false,
	route_tooltip: String = ""
) -> void:
	_route_available = route_available
	_route_locked = route_locked
	_route_tooltip = route_tooltip
	_ap_remaining = maxi(ap_remaining, 0)
	_ap_max = maxi(ap_max, 0)
	_prayed_today = prayed_today
	_phase = phase
	_modal_open = modal_open
	_dispatch_has_companions = dispatch_has_companions
	_dispatch_remaining = maxi(dispatch_remaining, 0)
	_dispatch_limit = maxi(dispatch_limit, 1)
	_narrow = narrow
	_apply_state()


func _apply_state(update_root_visibility: bool = true) -> void:
	if update_root_visibility:
		visible = (_phase == GameCycle.Phase.DAY)
	if _ap_label != null:
		_ap_label.text = "白昼行动：%d/%d" % [_ap_remaining, _ap_max]
	var can_act: bool = (_phase == GameCycle.Phase.DAY) and (not _modal_open) and (_ap_remaining > 0)
	if _salvage_button != null:
		_salvage_button.text = "海上打捞 (1 AP)"
		_salvage_button.disabled = not can_act
		_ensure_children_ignore_mouse(_salvage_button)
	if _prayer_button != null:
		_prayer_button.text = "已祈愿" if _prayed_today else "神社祈愿 (1 AP · +%d 玉)" % prayer_spirit_jade
		_prayer_button.tooltip_text = "消耗 1 AP，获得 %d 奉纳玉和当夜防洪祈福。每日限 1 次。" % prayer_spirit_jade
		_prayer_button.disabled = (not can_act) or _prayed_today
		_ensure_children_ignore_mouse(_prayer_button)
	if _dispatch_button != null:
		# 0 同伴时完全隐藏且不留空白占位；次数耗尽时仍可点击查看今日执勤记录。
		_dispatch_button.visible = _dispatch_has_companions
		var entry_enabled: bool = (_phase == GameCycle.Phase.DAY) and (not _modal_open)
		if _narrow:
			_dispatch_button.text = "派遣 %d/%d" % [_dispatch_remaining, _dispatch_limit]
		else:
			_dispatch_button.text = "同伴派遣 %d/%d" % [_dispatch_remaining, _dispatch_limit]
		_dispatch_button.disabled = not entry_enabled
		if _dispatch_remaining > 0:
			_dispatch_button.tooltip_text = "打开白昼船员派遣条（不消耗 AP）：今日剩余 %d/%d 名额；每人每日 1 次、三工位各 1 次" % [
				_dispatch_remaining, _dispatch_limit
			]
		else:
			_dispatch_button.tooltip_text = "今日派遣名额已用完：点击查看今日执勤记录（不消耗 AP）"
		_ensure_children_ignore_mouse(_dispatch_button)
	if _reception_button != null:
		_reception_button.visible = _visitor_reception_available and _phase == GameCycle.Phase.DAY and not _modal_open
		_reception_button.disabled = false
		_ensure_children_ignore_mouse(_reception_button)
	if _route_button != null:
		_route_button.visible = _route_available and _phase == GameCycle.Phase.DAY and not _modal_open
		_route_button.text = "已选险道" if _route_locked else "航线抉择"
		_route_button.tooltip_text = _route_tooltip if _route_tooltip != "" else ("今日已锁定险道捷径" if _route_locked else "查看今日航线抉择")
		_route_button.disabled = false
		_ensure_children_ignore_mouse(_route_button)
	var min_sz: Vector2 = get_combined_minimum_size()
	offset_right = -8.0
	offset_bottom = -78.0
	offset_left = offset_right - min_sz.x
	offset_top = offset_bottom - min_sz.y
	size = min_sz


static func _ensure_children_ignore_mouse(btn: Button) -> void:
	for child: Node in btn.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_visitor_reception_available(available: bool) -> void:
	_visitor_reception_available = available
	_apply_state(false)


func is_visitor_reception_available() -> bool:
	return _visitor_reception_available


func get_reception_button() -> Button:
	return _reception_button


func get_route_button() -> Button:
	return _route_button


func is_route_entry_visible() -> bool:
	return _route_button != null and _route_button.visible


func set_route_state(available: bool, locked: bool, tooltip: String = "") -> void:
	_route_available = available
	_route_locked = locked
	_route_tooltip = tooltip
	_apply_state(false)


func is_reception_entry_visible() -> bool:
	return _reception_button != null and _reception_button.visible


func get_salvage_button() -> Button:
	return _salvage_button


func get_prayer_button() -> Button:
	return _prayer_button


func get_dispatch_button() -> Button:
	return _dispatch_button


func is_dispatch_entry_visible() -> bool:
	return _dispatch_button != null and _dispatch_button.visible


func get_dispatch_entry_text() -> String:
	return _dispatch_button.text if _dispatch_button != null else ""


func get_dispatch_entry_tooltip() -> String:
	return _dispatch_button.tooltip_text if _dispatch_button != null else ""


func get_ap_text() -> String:
	return _ap_label.text if _ap_label != null else ""


func is_panel_visible() -> bool:
	return visible