class_name SynergyBadges
extends GridContainer

var _last: Array = []


func _ready() -> void:
	name = "SynergyBadges"
	columns = 5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = HudCrewStrip.STRIP_MARGIN_LEFT
	add_theme_constant_override("v_separation", 2)


func refresh(items: Array, bottom: float) -> void:
	if items != _last:
		_last = items.duplicate()
		for old in get_children():
			remove_child(old)
			old.queue_free()
		for item: Dictionary in items:
			add_child(_badge(item))
	visible = not items.is_empty()
	var bounds := get_combined_minimum_size()
	offset_top = bottom - bounds.y
	offset_bottom = bottom
	offset_right = offset_left + bounds.x


func _badge(item: Dictionary) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	var tier: Dictionary = item.current if item.active else item.next
	label.text = "%s %d/%d" % [item.name, item.members.size(), tier.count]
	var current: String = tier.summary if item.active else "尚未激活"
	var upcoming := "已达最高档" if item.next.is_empty() else "%d 人 · %s" % [item.next.count, item.next.summary]
	label.tooltip_text = "%s\n当前　%s\n下一档　%s\n在船　%s" % [item.name, current, upcoming, "、".join(item.members)]
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("ffdf96") if item.active else Color("b0bdc7"))
	var box := StyleBoxFlat.new()
	box.bg_color = Color("38281bf2") if item.active else Color("152332da")
	box.border_color = Color("d5a451") if item.active else Color("536474")
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 1
	box.content_margin_bottom = 1
	label.add_theme_stylebox_override("normal", box)
	return label
