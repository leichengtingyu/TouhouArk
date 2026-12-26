class_name WorkshopCraftModal
extends ColorRect
## 蒸汽工坊白昼应急道具锻造弹窗（遵循 24.8 浮世绘 UkiyoTheme）。
## - 杉木外框 + >=44px 安全内边距 + z_index = 115 压过全部 HUD 键帽；
## - 暖象牙白/鎏金标题 + 朱砂锻造按钮；
## - 点击一键锻造并即时刷新库存/可锻造状态与提示文本。

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
const EmergencyItemSystem = preload("res://core/emergency_item_system.gd")

signal changed
signal craft_requested(item_id: String)

var _panel: PanelContainer = null
var _rows_box: VBoxContainer = null
var _status_label: Label = null
var _close_button: Button = null
var _item_system: EmergencyItemSystem = null
var _row_widgets: Dictionary = {}


func _init() -> void:
	name = "WorkshopCraftModal"
	hide()


func setup(hud: CanvasLayer, item_system: EmergencyItemSystem) -> void:
	_item_system = item_system
	if hud == null:
		return
	if get_parent() == null:
		hud.add_child(self)
	hide()
	z_as_relative = true
	z_index = 115
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.05, 0.035, 0.025, 0.78)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "WorkshopCraftPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)
	UkiyoThemePack.apply_cedar_panel(
		_panel,
		Vector4(46.0, 44.0, 46.0, 44.0),
		UkiyoThemePack.CEDAR_SAFE_MARGIN
	)

	var box := VBoxContainer.new()
	box.name = "WorkshopCraftBox"
	box.custom_minimum_size = Vector2(560.0, 0.0)
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)

	var title := Label.new()
	title.name = "WorkshopCraftTitle"
	title.text = "蒸汽工坊 · 应急道具锻造"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 22)
	UkiyoThemePack.apply_dark_label(title, UkiyoThemePack.GOLD_TEXT, true)
	box.add_child(title)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0.0, 2.0)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.color = Color(0.725, 0.569, 0.290, 0.76)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)

	_rows_box = VBoxContainer.new()
	_rows_box.name = "WorkshopItemRows"
	_rows_box.add_theme_constant_override("separation", 8)
	box.add_child(_rows_box)

	_status_label = Label.new()
	_status_label.name = "WorkshopStatusLabel"
	_status_label.text = "白昼消耗废料或奉纳玉锻造，黑夜于右下快捷栏使用。"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 13)
	UkiyoThemePack.apply_dark_label(_status_label, UkiyoThemePack.MUTED_SAND, false)
	box.add_child(_status_label)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(footer)

	_close_button = Button.new()
	_close_button.name = "WorkshopCloseButton"
	_close_button.text = "收起工坊"
	_close_button.custom_minimum_size = Vector2(148.0, 38.0)
	_close_button.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_wood_button(_close_button, 18.0, 6.0)
	_close_button.pressed.connect(close_modal)
	footer.add_child(_close_button)

	_build_rows()
	if _item_system != null:
		if not _item_system.inventory_changed.is_connected(refresh):
			_item_system.inventory_changed.connect(refresh)
		if not _item_system.item_feedback.is_connected(_on_feedback):
			_item_system.item_feedback.connect(_on_feedback)


func _build_rows() -> void:
	if _rows_box == null or _item_system == null:
		return
	for child: Node in _rows_box.get_children():
		child.queue_free()
	_row_widgets.clear()

	for def: Dictionary in _item_system.get_item_definitions():
		var item_id: String = str(def.get("id", ""))
		if item_id.is_empty():
			continue
		var row_panel := PanelContainer.new()
		row_panel.name = "WorkshopRow_" + item_id
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row_sb := UkiyoThemePack.make_tooltip_panel_style(12.0, 8.0)
		row_panel.add_theme_stylebox_override("panel", row_sb)
		_rows_box.add_child(row_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row_panel.add_child(row)

		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(48.0, 48.0)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon_path: String = str(def.get("icon_path", ""))
		if icon_path != "" and ResourceLoader.exists(icon_path):
			icon_rect.texture = ResourceLoader.load(icon_path) as Texture2D
		row.add_child(icon_rect)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var name_line := HBoxContainer.new()
		name_line.add_theme_constant_override("separation", 8)
		info.add_child(name_line)

		var name_lbl := Label.new()
		name_lbl.text = str(def.get("name", item_id))
		name_lbl.add_theme_font_size_override("font_size", 16)
		UkiyoThemePack.apply_dark_label(name_lbl, UkiyoThemePack.PAPER_TEXT, true)
		name_line.add_child(name_lbl)

		var stock_lbl := Label.new()
		stock_lbl.name = "StockLabel"
		stock_lbl.add_theme_font_size_override("font_size", 13)
		UkiyoThemePack.apply_dark_label(stock_lbl, UkiyoThemePack.GOLD_TEXT, false)
		name_line.add_child(stock_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(def.get("description", ""))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		UkiyoThemePack.apply_dark_label(desc_lbl, UkiyoThemePack.MUTED_SAND, false)
		info.add_child(desc_lbl)

		var craft_btn := Button.new()
		craft_btn.name = "CraftButton_" + item_id
		craft_btn.custom_minimum_size = Vector2(124.0, 40.0)
		craft_btn.focus_mode = Control.FOCUS_NONE
		var scrap_cost: int = maxi(int(def.get("craft_cost_scrap", 0)), 0)
		var jade_cost: int = maxi(int(def.get("craft_cost_jade", 0)), 0)
		var cost_text: String = "%d 废料" % scrap_cost
		if jade_cost > 0:
			cost_text += " · %d 玉" % jade_cost
		craft_btn.text = "锻造\n%s" % cost_text
		UkiyoThemePack.apply_cinnabar_button(craft_btn, 10.0, 4.0)
		craft_btn.pressed.connect(func() -> void:
			craft_requested.emit(item_id)
		)
		row.add_child(craft_btn)

		_row_widgets[item_id] = {
			"stock": stock_lbl,
			"button": craft_btn,
		}


func open_modal() -> void:
	if _row_widgets.is_empty():
		_build_rows()
	refresh()
	show()
	changed.emit()


func close_modal() -> void:
	if not visible:
		return
	hide()
	changed.emit()


func is_open() -> bool:
	return visible


func refresh() -> void:
	if _item_system == null:
		return
	for def: Dictionary in _item_system.get_item_definitions():
		var item_id: String = str(def.get("id", ""))
		if not _row_widgets.has(item_id):
			continue
		var w: Dictionary = _row_widgets[item_id] as Dictionary
		var stock_lbl: Label = w.get("stock") as Label
		var btn: Button = w.get("button") as Button
		var count: int = _item_system.get_count(item_id)
		var max_stack: int = maxi(int(def.get("max_stack", 3)), 1)
		if stock_lbl != null:
			stock_lbl.text = "库存 %d/%d" % [count, max_stack]
		if btn != null:
			var check: Dictionary = _item_system.can_craft(item_id)
			var ok: bool = bool(check.get("ok", false))
			btn.disabled = not ok
			btn.tooltip_text = "点击锻造 %s" % str(def.get("name", item_id)) if ok else str(check.get("reason", "无法锻造"))


func _on_feedback(message: String, is_success: bool) -> void:
	if _status_label == null:
		return
	_status_label.text = message
	UkiyoThemePack.apply_dark_label(
		_status_label,
		UkiyoThemePack.GOLD_TEXT if is_success else Color(0.95, 0.56, 0.48, 1.0),
		false
	)
	if visible:
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		close_modal()
		get_viewport().set_input_as_handled()
