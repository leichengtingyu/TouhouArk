class_name BlueprintUnlockModal
extends ColorRect

const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")

signal changed

var enabled := false
var title := Label.new()
var picture := TextureRect.new()
var details: RichTextLabel = UkiyoRichLabel.new()
var confirm := Button.new()
var _pending: Array[StringName] = []
var _queue: Array[StringName] = []
var _hud: SandboxHud


func _init() -> void:
	hide()


func setup(hud: SandboxHud, interactive: bool) -> void:
	_hud = hud
	enabled = enabled or interactive
	hud.add_child(self)
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("080c16cc")
	mouse_force_pass_scroll_events = false
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("172736")
	paper.border_color = Color("d6b673")
	paper.set_border_width_all(2)
	paper.set_corner_radius_all(12)
	paper.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", paper)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.custom_minimum_size.x = 496
	box.add_theme_constant_override("separation", 14)
	box.add_child(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingLabel"
	box.add_child(picture)
	picture.custom_minimum_size.y = 164
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(details)
	details.set_text_variation(&"BodyLabel")
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_theme_constant_override("line_separation", 5)
	box.add_child(confirm)
	confirm.text = "收下蓝图"
	confirm.pressed.connect(_advance)


func recruited(owner: StringName, waiting: bool) -> void:
	if not enabled:
		return
	_pending.append(owner)
	if not waiting:
		flush()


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
		hide()
	else:
		var id: StringName = _queue.pop_front()
		var card := _hud.get_special_furniture_button(id)
		title.text = "新蓝图解锁  ·  " + str(_hud._special_furniture_meta[id].title)
		picture.texture = card.icon
		details.set_semantic_text(card.tooltip_text, &"dark")
		show()
	changed.emit()


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_SPACE, KEY_ESCAPE]:
			_advance()
