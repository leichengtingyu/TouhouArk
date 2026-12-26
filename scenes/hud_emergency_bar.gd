class_name HudEmergencyBar
extends PanelContainer
## 黑夜应急消耗道具快捷栏（仅在 NIGHT 阶段且库存 >= 1 时显示）。
## 定位在右下角安全区（与白昼独有的 HudDayActions 复用同一空位，互不冲突，双分辨率零重叠）。

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
const EmergencyItemSystem = preload("res://core/emergency_item_system.gd")

signal use_item_requested(item_id: String)

var _item_system: EmergencyItemSystem = null
var _phase: int = GameCycle.Phase.DAY
var _slots_row: HBoxContainer = null
var _feedback_label: Label = null
var _slot_buttons: Dictionary = {}
var _feedback_timer: float = 0.0


func _init() -> void:
	name = "HudEmergencyBar"
	hide()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -8.0
	offset_bottom = -82.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	UkiyoThemePack.apply_cedar_bar(self, Vector4(12.0, 8.0, 12.0, 8.0), Color(0.92, 0.88, 0.82, 0.97), 3)

	var vbox := VBoxContainer.new()
	vbox.name = "EmergencyBarBox"
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	var title := Label.new()
	title.name = "EmergencyBarTitle"
	title.text = "应急道具"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 12)
	UkiyoThemePack.apply_dark_label(title, UkiyoThemePack.GOLD_TEXT, true)
	vbox.add_child(title)

	_slots_row = HBoxContainer.new()
	_slots_row.name = "EmergencySlotsRow"
	_slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_slots_row.add_theme_constant_override("separation", 6)
	_slots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_slots_row)

	_feedback_label = Label.new()
	_feedback_label.name = "EmergencyFeedbackLabel"
	_feedback_label.text = ""
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override("font_size", 11)
	_feedback_label.hide()
	UkiyoThemePack.apply_dark_label(_feedback_label, UkiyoThemePack.PAPER_TEXT, false)
	vbox.add_child(_feedback_label)

	_build_slots()
	refresh()


func setup(item_system: EmergencyItemSystem) -> void:
	_item_system = item_system
	if _item_system != null:
		if not _item_system.inventory_changed.is_connected(refresh):
			_item_system.inventory_changed.connect(refresh)
		if not _item_system.item_feedback.is_connected(_show_feedback):
			_item_system.item_feedback.connect(_show_feedback)
	if _slots_row != null:
		_build_slots()
		refresh()


func set_phase(phase: int) -> void:
	_phase = phase
	refresh()


func _build_slots() -> void:
	if _slots_row == null or _item_system == null:
		return
	for child: Node in _slots_row.get_children():
		child.queue_free()
	_slot_buttons.clear()

	for def: Dictionary in _item_system.get_item_definitions():
		var item_id: String = str(def.get("id", ""))
		if item_id.is_empty():
			continue
		var btn := Button.new()
		btn.name = "EmergencySlot_" + item_id
		btn.custom_minimum_size = Vector2(52.0, 52.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		UkiyoThemePack.apply_wood_button(btn, 4.0, 4.0)
		var base_theme: Theme = ThemeDB.get_project_theme()
		var tt_theme: Theme = base_theme.duplicate() if base_theme != null else Theme.new()
		tt_theme.set_stylebox("panel", "TooltipPanel", UkiyoThemePack.make_tooltip_panel_style())
		tt_theme.set_font_size("font_size", "TooltipLabel", 13)
		btn.theme = tt_theme

		var icon_path: String = str(def.get("icon_path", ""))
		var icon_rect := TextureRect.new()
		icon_rect.name = "SlotIcon"
		icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon_rect.offset_left = 6.0
		icon_rect.offset_top = 4.0
		icon_rect.offset_right = -6.0
		icon_rect.offset_bottom = -10.0
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if icon_path != "" and ResourceLoader.exists(icon_path):
			icon_rect.texture = ResourceLoader.load(icon_path) as Texture2D
		btn.add_child(icon_rect)

		var badge := Label.new()
		badge.name = "CountBadge"
		badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		badge.offset_left = -22.0
		badge.offset_top = -18.0
		badge.offset_right = -2.0
		badge.offset_bottom = -1.0
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.add_theme_font_size_override("font_size", 12)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UkiyoThemePack.apply_dark_label(badge, UkiyoThemePack.GOLD_TEXT, true)
		btn.add_child(badge)

		btn.tooltip_text = "%s\n%s" % [str(def.get("name", item_id)), str(def.get("description", ""))]
		btn.pressed.connect(func() -> void:
			use_item_requested.emit(item_id)
		)
		_slots_row.add_child(btn)
		_slot_buttons[item_id] = {"button": btn, "badge": badge}


func refresh() -> void:
	if _item_system == null:
		hide()
		return
	var total: int = _item_system.get_total_count()
	var should_show: bool = (_phase == GameCycle.Phase.NIGHT) and (total > 0)
	for def: Dictionary in _item_system.get_item_definitions():
		var item_id: String = str(def.get("id", ""))
		if not _slot_buttons.has(item_id):
			continue
		var w: Dictionary = _slot_buttons[item_id] as Dictionary
		var btn: Button = w.get("button") as Button
		var badge: Label = w.get("badge") as Label
		var count: int = _item_system.get_count(item_id)
		if btn != null:
			btn.visible = count > 0
			btn.disabled = (count <= 0)
		if badge != null:
			badge.text = "×%d" % count
	visible = should_show
	if should_show:
		var min_sz: Vector2 = get_combined_minimum_size()
		offset_right = -8.0
		offset_bottom = -82.0
		offset_left = offset_right - min_sz.x
		offset_top = offset_bottom - min_sz.y
		size = min_sz


func _show_feedback(message: String, is_success: bool) -> void:
	if _feedback_label == null or _phase != GameCycle.Phase.NIGHT:
		return
	_feedback_label.text = message
	UkiyoThemePack.apply_dark_label(
		_feedback_label,
		UkiyoThemePack.GOLD_TEXT if is_success else Color(0.95, 0.56, 0.48, 1.0),
		false
	)
	_feedback_label.show()
	_feedback_timer = 3.0


func _process(delta: float) -> void:
	if _feedback_timer > 0.0:
		_feedback_timer -= delta
		if _feedback_timer <= 0.0 and _feedback_label != null:
			_feedback_label.hide()


func get_slot_button(item_id: String) -> Button:
	if _slot_buttons.has(item_id):
		return (_slot_buttons[item_id] as Dictionary).get("button") as Button
	return null
