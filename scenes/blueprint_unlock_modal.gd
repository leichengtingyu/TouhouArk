class_name BlueprintUnlockModal
extends ColorRect

const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")
const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")

signal changed

var enabled := false
var title := Label.new()
var picture := TextureRect.new()
var details: RichTextLabel = UkiyoRichLabel.new()
var confirm := Button.new()
var _panel: PanelContainer = null
var _pending: Array[StringName] = []
var _queue: Array[StringName] = []
var _active_facility_id: StringName = &""
var _hud: SandboxHud


func _init() -> void:
	hide()


func setup(hud: SandboxHud, interactive: bool) -> void:
	_hud = hud
	enabled = enabled or interactive
	hud.add_child(self)
	hide()
	z_as_relative = true
	z_index = 115
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.05, 0.035, 0.025, 0.78)
	mouse_force_pass_scroll_events = false
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.name = "BlueprintUnlockPanel"
	center.add_child(_panel)
	UkiyoThemePack.apply_cedar_panel(
		_panel,
		Vector4(46.0, 44.0, 46.0, 44.0),
		UkiyoThemePack.CEDAR_SAFE_MARGIN
	)
	var box := VBoxContainer.new()
	_panel.add_child(box)
	box.custom_minimum_size.x = 500
	box.add_theme_constant_override("separation", 14)
	box.add_child(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 22)
	UkiyoThemePack.apply_dark_label(title, UkiyoThemePack.GOLD_TEXT, true)

	var header_rule := ColorRect.new()
	header_rule.custom_minimum_size = Vector2(0.0, 2.0)
	header_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_rule.color = Color(0.725, 0.569, 0.290, 0.76)
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(header_rule)

	var sprite_frame := PanelContainer.new()
	sprite_frame.name = "BlueprintSpriteFrame"
	sprite_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sprite_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color(0.145, 0.102, 0.074, 0.96)
	frame_sb.border_color = Color("B9914A")
	frame_sb.set_border_width_all(2)
	frame_sb.set_corner_radius_all(6)
	frame_sb.content_margin_left = 20.0
	frame_sb.content_margin_right = 20.0
	frame_sb.content_margin_top = 12.0
	frame_sb.content_margin_bottom = 12.0
	sprite_frame.add_theme_stylebox_override("panel", frame_sb)
	box.add_child(sprite_frame)

	picture.custom_minimum_size = Vector2(180.0, 152.0)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.modulate = Color.WHITE
	picture.self_modulate = Color.WHITE
	sprite_frame.add_child(picture)

	box.add_child(details)
	details.set_text_variation(&"BodyLabel")
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_theme_constant_override("line_separation", 5)
	details.add_theme_color_override("default_color", UkiyoThemePack.PAPER_TEXT)

	box.add_child(confirm)
	confirm.text = "收下蓝图"
	confirm.custom_minimum_size = Vector2(160.0, 38.0)
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	confirm.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_cinnabar_button(confirm, 22.0, 6.0)
	confirm.pressed.connect(_advance)


func get_panel() -> PanelContainer:
	return _panel


func recruited(owner: StringName, waiting: bool) -> void:
	if not enabled:
		return
	_pending.append(owner)
	if not waiting:
		flush()


func enqueue_facility_ids(ids: Array) -> void:
	if not enabled:
		return
	for value: Variant in ids:
		var id := StringName(str(value))
		if id != &"" and id != _active_facility_id and not _queue.has(id) and _hud._catalog.has(id):
			_queue.append(id)


func flush() -> void:
	for owner: StringName in _pending:
		for id: StringName in _hud._special_furniture_meta:
			var meta: Dictionary = _hud._special_furniture_meta[id]
			if meta.owner == owner and meta.unlocked:
				_queue.append(id)
	_pending.clear()
	if not visible and not _queue.is_empty():
		_advance()


func _advance() -> void:
	if _queue.is_empty():
		_active_facility_id = &""
		hide()
	else:
		var id: StringName = _queue.pop_front()
		_active_facility_id = id
		var button := _hud.get_special_furniture_button(id)
		var definition: BlockDefinition = _hud._catalog.get(id)
		var meta: Dictionary = _hud._special_furniture_meta.get(id, {})
		title.text = "新蓝图解锁  ·  " + str(meta.get("title", definition.display_name if definition != null else id))
		picture.texture = button.icon if button != null else _hud._resolve_block_icon(definition, id, 48)
		details.set_semantic_text(button.tooltip_text if button != null else (definition.build_tooltip_text() if definition != null else ""), &"dark")
		show()
	changed.emit()


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_SPACE, KEY_ESCAPE]:
			_advance()
