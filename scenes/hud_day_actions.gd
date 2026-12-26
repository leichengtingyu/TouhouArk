class_name HudDayActions
extends PanelContainer

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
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
## 第 26b 棒：白昼蒸汽工坊锻造入口按钮。
signal workshop_requested
## 第 27 棒：频道 B 舷边候船（3 选 1 招募）入口按钮（不消耗 AP）。
signal dockside_requested

const COLOR_NORMAL: Color = Color(0.95, 0.92, 0.85, 1.0)
const COLOR_MUTED: Color = Color(0.75, 0.72, 0.66, 0.92)

var _ap_label: Label = null
var _ap_icon_rect: TextureRect = null
var _salvage_button: Button = null
var _prayer_button: Button = null
var _dispatch_button: Button = null
var _reception_button: Button = null
var _route_button: Button = null
var _workshop_button: Button = null
var _dockside_button: Button = null
var _workshop_available: bool = false
var _dockside_candidate_count: int = 0
var _dockside_has_free_slot: bool = true
var _dockside_recruited_today: bool = false
var _dockside_cols_to_next: int = 0
var _dockside_at_max_slots: bool = false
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
	offset_bottom = -82.0
	mouse_filter = Control.MOUSE_FILTER_STOP

	UkiyoThemePack.apply_cedar_bar(self, Vector4(14.0, 10.0, 14.0, 10.0), Color(0.92, 0.88, 0.82, 0.97), 3)
	resized.connect(queue_redraw)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "DayActionsBox"
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 7)
	add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.name = "DayActionsHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	var ap_group: HBoxContainer = HBoxContainer.new()
	ap_group.name = "DayApGroup"
	ap_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ap_group.alignment = BoxContainer.ALIGNMENT_CENTER
	ap_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ap_group.add_theme_constant_override("separation", 6)
	header.add_child(ap_group)

	_ap_label = Label.new()
	_ap_label.name = "DayApLabel"
	_ap_label.text = "白昼行动：1/1"
	_ap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ap_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ap_label.theme_type_variation = &"BodyLabel"
	UkiyoThemePack.apply_dark_label(_ap_label, UkiyoThemePack.PAPER_TEXT, true)
	_ap_icon_rect = UkiyoThemePack.make_icon_rect("day_ap", 20)
	_ap_icon_rect.name = "DayApIcon"
	ap_group.add_child(_ap_icon_rect)
	ap_group.add_child(_ap_label)

	_dispatch_button = _make_action_button("同伴派遣 0/1", "CrewDispatchButton", Color(0.17, 0.30, 0.34, 1.0))
	_dispatch_button.pressed.connect(func() -> void: dispatch_requested.emit())
	header.add_child(_dispatch_button)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.name = "ActionButtonsRow"
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 8)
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

	_workshop_button = _make_action_button("蒸汽工坊", "WorkshopButton", Color(0.36, 0.24, 0.14, 1.0))
	_workshop_button.custom_minimum_size = Vector2(84.0, 24.0)
	_workshop_button.tooltip_text = "打开蒸汽工坊锻造夜间应急道具（不消耗 AP）"
	_workshop_button.visible = false
	_workshop_button.pressed.connect(func() -> void:
		if not _workshop_button.disabled and _workshop_button.visible:
			workshop_requested.emit()
	)
	btn_row.add_child(_workshop_button)

	_dockside_button = _make_action_button("舷边候船", "DocksideRecruitButton", Color(0.28, 0.22, 0.36, 1.0))
	_dockside_button.custom_minimum_size = Vector2(96.0, 24.0)
	_dockside_button.tooltip_text = "查看今日舷边候船名录（不消耗 AP，查看无消耗）"
	_dockside_button.visible = false
	_dockside_button.pressed.connect(func() -> void:
		if not _dockside_button.disabled and _dockside_button.visible:
			dockside_requested.emit()
	)
	btn_row.add_child(_dockside_button)

	_reception_button = _make_action_button("有客来访 · 接待访客", "VisitorReceptionButton", Color(0.46, 0.14, 0.10, 1.0))
	_reception_button.tooltip_text = "接待来访贵宾（不消耗 AP）\n同主题两幅成展，三幅成盛展"
	_reception_button.custom_minimum_size = Vector2(180.0, 32.0)
	UkiyoThemePack.apply_cinnabar_button(_reception_button, 16.0, 4.0)
	_reception_button.pressed.connect(func() -> void:
		if not _reception_button.disabled and _reception_button.visible:
			reception_requested.emit()
	)
	vbox.add_child(_reception_button)
	vbox.move_child(_reception_button, 0)
	_reception_button.visible = false

	_apply_state()


func _make_action_button(text: String, node_name: String, _bg: Color) -> Button:
	var btn: Button = Button.new()
	btn.name = node_name
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.custom_minimum_size = Vector2(104.0, 28.0)
	btn.theme_type_variation = &"HudToolbarButton"
	UkiyoThemePack.apply_wood_button(btn, 14.0, 4.0)
	return btn


## 浮海漆木牌匾描边：外圈焦墨 2px + 内嵌暖古金 #C69C53 细线 1px + 四角精致金角饰与铜钉（纯矢量绘制，不占布局、不拦鼠标）。
func _draw() -> void:
	if size.x < 16.0 or size.y < 16.0:
		return
	var outer_ink: Color = UkiyoThemePack.OUTLINE_INK
	var gold_line: Color = Color("C69C53")
	var gold_pin: Color = Color("E6C57A")
	var outer_rect: Rect2 = Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0))
	draw_rect(outer_rect, outer_ink, false, 2.0)
	var inner_rect: Rect2 = Rect2(Vector2(4.0, 4.0), size - Vector2(8.0, 8.0))
	draw_rect(inner_rect, gold_line, false, 1.0)
	var arm: float = 10.0
	var corners: Array[Array] = [
		[Vector2(4.0, 4.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0)],
		[Vector2(size.x - 4.0, 4.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0)],
		[Vector2(4.0, size.y - 4.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0)],
		[Vector2(size.x - 4.0, size.y - 4.0), Vector2(-1.0, 0.0), Vector2(0.0, -1.0)],
	]
	for c: Array in corners:
		var pt: Vector2 = c[0] as Vector2
		var dx: Vector2 = c[1] as Vector2
		var dy: Vector2 = c[2] as Vector2
		draw_line(pt, pt + dx * arm, gold_pin, 2.0)
		draw_line(pt, pt + dy * arm, gold_pin, 2.0)
		var pin_pos: Vector2 = pt + (dx + dy) * 3.5
		draw_circle(pin_pos, 1.8, gold_pin)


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
	if _workshop_button != null:
		_workshop_button.visible = _workshop_available and _phase == GameCycle.Phase.DAY and not _modal_open
		_workshop_button.disabled = false
		_ensure_children_ignore_mouse(_workshop_button)
	if _dockside_button != null:
		_dockside_button.visible = _dockside_candidate_count > 0 and _phase == GameCycle.Phase.DAY and not _modal_open
		# 满编时依然保持可点，绝不禁用按钮。
		_dockside_button.disabled = false
		if _dockside_recruited_today:
			_dockside_button.text = "舷边候船 · 已迎客"
			_dockside_button.tooltip_text = "今日已迎入一位同伴，点击可继续查看其余候船同伴（不消耗 AP）"
			UkiyoThemePack.apply_wood_button(_dockside_button, 12.0, 4.0)
		elif not _dockside_has_free_slot:
			_dockside_button.text = "舷边候船 · 满编"
			if _dockside_at_max_slots:
				_dockside_button.tooltip_text = "当前编制已达上限，仍可点击查看今日候船名录（不消耗 AP）"
			else:
				_dockside_button.tooltip_text = "当前编制已满（再扩建 %d 列甲板即可解锁下一席），仍可点击查看今日候船名录（不消耗 AP）" % maxi(_dockside_cols_to_next, 1)
			UkiyoThemePack.apply_wood_button(_dockside_button, 12.0, 4.0)
		else:
			_dockside_button.text = "舷边候船 (%d)" % _dockside_candidate_count
			_dockside_button.tooltip_text = "今日有 %d 位同伴在舷边候船，点击查看名录并择一招募（不消耗 AP）" % _dockside_candidate_count
			UkiyoThemePack.apply_cinnabar_button(_dockside_button, 12.0, 4.0)
		_ensure_children_ignore_mouse(_dockside_button)
	var min_sz: Vector2 = get_combined_minimum_size()
	offset_right = -8.0
	offset_bottom = -82.0
	offset_left = offset_right - min_sz.x
	offset_top = offset_bottom - min_sz.y
	size = min_sz
	queue_redraw()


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


func get_workshop_button() -> Button:
	return _workshop_button


func get_dockside_button() -> Button:
	return _dockside_button


func set_dockside_state(
	candidate_count: int,
	has_free_slot: bool = true,
	recruited_today: bool = false,
	cols_to_next_slot: int = 0,
	at_max_slots: bool = false
) -> void:
	_dockside_candidate_count = maxi(candidate_count, 0)
	_dockside_has_free_slot = has_free_slot
	_dockside_recruited_today = recruited_today
	_dockside_cols_to_next = maxi(cols_to_next_slot, 0)
	_dockside_at_max_slots = at_max_slots
	_apply_state(false)


func is_dockside_entry_visible() -> bool:
	return _dockside_button != null and _dockside_button.visible


func set_workshop_available(available: bool) -> void:
	_workshop_available = available
	_apply_state(false)


func is_workshop_entry_visible() -> bool:
	return _workshop_button != null and _workshop_button.visible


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


func get_ap_icon_rect() -> TextureRect:
	return _ap_icon_rect


func get_ap_text() -> String:
	return _ap_label.text if _ap_label != null else ""


func is_panel_visible() -> bool:
	return visible