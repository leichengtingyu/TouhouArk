class_name HudOddityPrep
extends PanelContainer
## The panel is instantiated only when an installed cartridge supports prep.

signal prepare_requested(instance_key: int)
const ThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")

var choice := OptionButton.new()
var cost_label := Label.new()
var prepare := Button.new()
var _entries: Array[Dictionary] = []
var _selected_id := -1
var _used := false


func _ready() -> void:
	name = "OddityPrep"
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -300.0
	offset_right = -12.0
	offset_top = 112.0
	z_index = 10
	mouse_filter = Control.MOUSE_FILTER_STOP
	ThemePack.apply_cedar_bar(self, Vector4(12.0, 10.0, 12.0, 10.0), Color(0.92, 0.88, 0.82, 0.97), 3)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	add_child(box)
	var title := Label.new()
	title.text = "白昼备料"
	ThemePack.apply_dark_label(title, ThemePack.GOLD_TEXT, true)
	box.add_child(title)
	choice.clip_text = true
	choice.custom_minimum_size.x = 250.0
	choice.item_selected.connect(_on_selected)
	box.add_child(choice)
	ThemePack.apply_dark_label(cost_label, ThemePack.PAPER_TEXT, false)
	cost_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(cost_label)
	var notice := Label.new()
	notice.text = "每日限 1 份 · 次日黎明失效"
	ThemePack.apply_dark_label(notice, ThemePack.MUTED_SAND, false)
	box.add_child(notice)
	prepare.text = "备料"
	prepare.focus_mode = Control.FOCUS_NONE
	ThemePack.apply_wood_button(prepare, 12.0, 4.0)
	prepare.pressed.connect(func() -> void: prepare_requested.emit(_selected_id))
	box.add_child(prepare)
	hide()


static func _sanitize_display_name(raw: String) -> String:
	var rx := RegEx.new()
	if rx.compile("\\s*\\(\\s*\\d+\\s*,\\s*\\d+\\s*\\)\\s*$") != OK:
		return raw
	return rx.sub(raw, "", false).strip_edges()


func refresh(entries: Array[Dictionary], used: bool) -> void:
	_used = used
	if _entries != entries:
		_entries = entries.duplicate(true)
		choice.clear()
		var selected := 0
		for i: int in entries.size():
			choice.add_item(_sanitize_display_name(str(entries[i].name)), entries[i].id)
			if entries[i].id == _selected_id:
				selected = i
		if not entries.is_empty():
			choice.select(selected)
			_selected_id = entries[selected].id
	visible = not entries.is_empty()
	_sync_selection()


func _on_selected(index: int) -> void:
	_selected_id = choice.get_item_id(index)
	_sync_selection()


func _sync_selection() -> void:
	prepare.disabled = true
	for item: Dictionary in _entries:
		if item.id != _selected_id:
			continue
		cost_label.text = "需 %d 废料 · %s\n%s" % [item.cost, "需电源" if item.requires_power else "白昼整备", item.trigger_text]
		prepare.text = "今日已备料" if _used else "备料"
		prepare.disabled = _used or not item.available
		break
