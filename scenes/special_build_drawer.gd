class_name SpecialBuildDrawer
extends VBoxContainer

signal expanded_changed(open: bool)

var cards := VBoxContainer.new()
var expanded := false
var _scroll := ScrollContainer.new()


func _ready() -> void:
	name = "SpecialBuildDrawer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_LEFT_WIDE)
	offset_left = 8
	offset_top = 150
	offset_bottom = -222 # 编制、头像与两行羁绊徽章
	offset_right = 344
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.mouse_force_pass_scroll_events = false
	add_child(_scroll)
	_scroll.add_child(cards)
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 6)
	set_expanded(false)


func set_expanded(open: bool) -> void:
	expanded = open
	_scroll.visible = open
	expanded_changed.emit(open)


func add_card(button: Button) -> void:
	button.custom_minimum_size.y = 88
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_constant_override("h_separation", 8)
	button.add_theme_color_override("font_disabled_color", Color("a2b5bf"))
	cards.add_child(button)


func describe(button: Button, id: StringName, meta: Dictionary, crew: CrewSystem, placed: int, full: bool, locked := false) -> void:
	var tag := ""
	var details: String = meta.details
	if meta.owner != &"" and crew != null:
		var owner: String = crew.get_registry().get_card(meta.owner).get("name", "")
		details += "\n需 %s 在船" % owner
		var form: Dictionary = crew.forms.cards.get(meta.owner, {})
		if CrewForms.required_blocks(form).has(str(id)):
			tag = "进化 · " + str(form.get("evolution_name", ""))
			var requirements := PackedStringArray(["建成" + str(meta.title)])
			for stat: String in form.get("min_stats", {}):
				requirements.append("%s ≥ %s" % [stat, form.min_stats[stat]])
			if form.get("required_flag", "") != "":
				requirements.append("完成关联事件")
			details += "\n%s → %s\n%s" % ["、".join(requirements), tag, form.get("evolution_summary", "")]
	if meta.quote != "":
		details += "\n「%s」" % meta.quote
	button.tooltip_text = details
	var state := ("已建 %d · 已达上限" % placed) if full else ("已建 %d · 可建" % placed if placed else "可建")
	if locked:
		state = FurnitureSpace.MESSAGES[&"permanent_exclusive_lock"]
		button.tooltip_text += "\n" + state
	var effect := str(meta.effect).get_slice("（", 0).get_slice("。", 0)
	var power_line: String = str(meta.get("power_line", "")).strip_edges()
	if power_line != "":
		effect = power_line if effect.is_empty() else "%s · %s" % [power_line, effect]
	button.text = "%s\n%s\n%s  %s" % [meta.base_label, effect, state, tag]
