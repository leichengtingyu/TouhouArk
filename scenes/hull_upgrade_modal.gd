class_name HullUpgradeModal
extends ColorRect

const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")
const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")

signal changed
signal choice_made(tier_id: String, equip_new: bool)

var enabled := false
var title := Label.new()
var details: RichTextLabel = UkiyoRichLabel.new()
var equip_button := Button.new()
var keep_button := Button.new()

var _panel: PanelContainer = null
var _queue: Array[Dictionary] = []
var _current: Dictionary = {}


func _init() -> void:
	name = "HullUpgradeModal"
	hide()


func setup(hud: CanvasLayer, interactive: bool = true) -> void:
	if hud == null:
		return
	enabled = enabled or interactive
	hud.add_child(self)
	hide()
	z_as_relative = true
	z_index = 115
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.05, 0.035, 0.025, 0.78)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel = PanelContainer.new()
	_panel.name = "HullUpgradePanel"
	center.add_child(_panel)
	UkiyoThemePack.apply_cedar_panel(
		_panel,
		Vector4(46.0, 44.0, 46.0, 44.0),
		UkiyoThemePack.CEDAR_SAFE_MARGIN
	)

	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 500.0
	box.add_theme_constant_override("separation", 14)
	_panel.add_child(box)

	title.name = "HullUpgradeTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 22)
	UkiyoThemePack.apply_dark_label(title, UkiyoThemePack.GOLD_TEXT, true)
	box.add_child(title)

	var header_rule := ColorRect.new()
	header_rule.custom_minimum_size = Vector2(0.0, 2.0)
	header_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_rule.color = Color(0.725, 0.569, 0.290, 0.76)
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(header_rule)

	details.name = "HullUpgradeDetails"
	details.set_text_variation(&"BodyLabel")
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_theme_constant_override("line_separation", 6)
	details.add_theme_color_override("default_color", UkiyoThemePack.PAPER_TEXT)
	box.add_child(details)

	var actions := HBoxContainer.new()
	actions.name = "HullUpgradeActions"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 16)
	box.add_child(actions)

	equip_button.name = "EquipNewHullButton"
	equip_button.text = "换装新船体"
	equip_button.custom_minimum_size = Vector2(168.0, 40.0)
	equip_button.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_cinnabar_button(equip_button, 20.0, 6.0)
	equip_button.pressed.connect(_choose.bind(true))
	actions.add_child(equip_button)

	keep_button.name = "KeepCurrentHullButton"
	keep_button.text = "暂保当前外观"
	keep_button.custom_minimum_size = Vector2(168.0, 40.0)
	keep_button.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_wood_button(keep_button, 20.0, 6.0)
	keep_button.pressed.connect(_choose.bind(false))
	actions.add_child(keep_button)


func get_panel() -> PanelContainer:
	return _panel


func is_open() -> bool:
	return visible


func has_pending() -> bool:
	return not _queue.is_empty()


func clear_queue() -> void:
	_queue.clear()
	_current.clear()
	if visible:
		hide()
		changed.emit()


func enqueue(entry: Dictionary, blocked: bool = false) -> void:
	if not enabled or entry.is_empty():
		return
	_queue.append(entry.duplicate(true))
	if not blocked and not visible:
		flush()


func flush() -> void:
	if visible or _queue.is_empty():
		return
	_advance()


func _advance() -> void:
	if _queue.is_empty():
		_current.clear()
		hide()
		changed.emit()
		return
	_current = _queue.pop_front() as Dictionary
	var tier_name: String = str(_current.get("tier_name", "新船体"))
	var cond_text: String = str(_current.get("condition_text", ""))
	var reward_text: String = str(_current.get("reward_text", ""))
	title.text = "船体进阶解锁  ·  %s" % tier_name
	var lines := PackedStringArray()
	if not cond_text.is_empty():
		lines.append("达成条件：%s" % cond_text)
	if not reward_text.is_empty():
		lines.append("已发放改建奖励：%s" % reward_text)
	var facilities: PackedStringArray = _current.get("facilities", PackedStringArray())
	if not facilities.is_empty():
		lines.append("本阶新解锁设施：" + "、".join(facilities))
	lines.append("可立即换装「%s」，或保留当前外观；后续可在账本顶栏随时切换已解锁外观。" % tier_name)
	details.set_semantic_text("\n".join(lines), &"dark")
	show()
	changed.emit()


func _choose(equip_new: bool) -> void:
	var tier_id: String = str(_current.get("tier_id", ""))
	if not tier_id.is_empty():
		choice_made.emit(tier_id, equip_new)
	_advance()


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				_choose(false)
			elif event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
				_choose(true)
