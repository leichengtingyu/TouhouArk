class_name SynergyBadges
extends GridContainer
## HUD 常驻羁绊徽章栏。
## - 仅展示人数达标（active == true）的羁绊；未达标的 1/2 预览仍保留在 SynergySystem.badges 内部供弹窗/选人使用。
## - 激活总数 <= MAX_VISIBLE 时全部展示；超过时展示前 MAX_VISIBLE 枚 + 1 枚 "+N" 折叠胶囊。
## - columns 固定为 MAX_VISIBLE + 1，保证「5 枚徽章 + 1 枚 +N」单行整齐排布不换行。

const MAX_VISIBLE: int = 5
const COLUMNS: int = MAX_VISIBLE + 1

var _last: Array = []


func _ready() -> void:
	name = "SynergyBadges"
	columns = COLUMNS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = HudCrewStrip.STRIP_MARGIN_LEFT
	add_theme_constant_override("v_separation", 2)


func refresh(items: Array, bottom: float) -> void:
	var active_items: Array = []
	for item: Dictionary in items:
		if bool(item.get("active", false)):
			active_items.append(item)
	var shown: Array = []
	for i in mini(active_items.size(), MAX_VISIBLE):
		shown.append({"kind": "badge", "item": active_items[i]})
	if active_items.size() > MAX_VISIBLE:
		shown.append({"kind": "overflow", "folded": active_items.slice(MAX_VISIBLE)})
	if shown != _last:
		_last = shown.duplicate(true)
		for old in get_children():
			remove_child(old)
			old.queue_free()
		for entry: Dictionary in shown:
			if str(entry.kind) == "overflow":
				add_child(_overflow_capsule(entry.folded))
			else:
				add_child(_badge(entry.item))
	visible = not shown.is_empty()
	var bounds := get_combined_minimum_size()
	offset_top = bottom - bounds.y
	offset_bottom = bottom
	offset_right = offset_left + bounds.x


func _badge(item: Dictionary) -> Label:
	var label := Label.new()
	label.name = "SynergyBadge_%s" % str(item.get("id", ""))
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.theme_type_variation = &"CaptionLabel"
	var active: bool = bool(item.get("active", false))
	var effective: bool = bool(item.get("effective", active))
	var tier: Dictionary = item.current if active else item.next
	var top_count: int = int(item.get("top", tier.count))
	label.text = "%s %d/%d" % [item.name, item.members.size(), top_count]
	var current: String = tier.summary if active else "尚未激活"
	if active and not effective:
		current = "%s（白昼休眠）" % tier.summary
	var tier_count: int = maxi(int(item.get("tier_count", 1)), 1)
	var tier_index: int = int(item.get("tier_index", 0 if active else -1))
	var tier_line := "档位　第 %d / %d 档" % [tier_index + 1 if active and tier_index >= 0 else 0, tier_count]
	var upcoming := "已达最高档" if item.next.is_empty() else "%d 人 · %s" % [item.next.count, item.next.summary]
	label.tooltip_text = "%s\n%s\n当前　%s\n下一档　%s\n在船　%s" % [item.name, tier_line, current, upcoming, "、".join(item.members)]
	var font_color: Color = Color("ffdf96")
	var bg_color: Color = Color("38281bf2")
	var border_color: Color = Color("d5a451")
	if not active:
		font_color = Color("b0bdc7")
		bg_color = Color("152332da")
		border_color = Color("536474")
	elif not effective:
		# 人数达标但当前阶段休眠（night_only 白昼）：柔和态区分。
		font_color = Color("c4d0dc")
		bg_color = Color("1d2c3bd9")
		border_color = Color("7d93a8")
	elif tier_count > 1 and tier_index < tier_count - 1:
		if tier_index <= 0:
			# 铜（多档第 1 档）
			font_color = Color("ffd9a8")
			border_color = Color("b4714d")
		else:
			# 银（多档中间档）
			font_color = Color("eef3f7")
			border_color = Color("b9c4cf")
	label.add_theme_color_override("font_color", font_color)
	var box := StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 1
	box.content_margin_bottom = 1
	label.add_theme_stylebox_override("normal", box)
	return label


func _overflow_capsule(folded: Array) -> Label:
	var label := Label.new()
	label.name = "SynergyOverflow"
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.theme_type_variation = &"CaptionLabel"
	label.text = "+%d" % folded.size()
	var lines := PackedStringArray(["+%d 折叠羁绊" % folded.size()])
	for item: Dictionary in folded:
		var tier: Dictionary = item.current
		var top_count: int = int(item.get("top", tier.count))
		var suffix: String = "" if bool(item.get("effective", true)) else "（白昼休眠）"
		lines.append("%s %d/%d：%s%s" % [item.name, item.members.size(), top_count, tier.summary, suffix])
	label.tooltip_text = "\n".join(lines)
	label.add_theme_color_override("font_color", Color("ffe6a8"))
	var box := StyleBoxFlat.new()
	box.bg_color = Color("2a3340f2")
	box.border_color = Color("8fa3b8")
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 1
	box.content_margin_bottom = 1
	label.add_theme_stylebox_override("normal", box)
	return label