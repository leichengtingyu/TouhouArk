class_name SynergyBadges
extends GridContainer
## HUD 常驻羁绊徽章栏。
## - 仅展示人数达标（active == true）的羁绊；未达标的 1/2 预览仍保留在 SynergySystem.badges 内部供弹窗/选人使用。
## - 激活总数 <= MAX_VISIBLE 时全部展示；超过时展示前 MAX_VISIBLE 枚 + 1 枚 "+N" 折叠胶囊。
## - columns 固定为 MAX_VISIBLE + 1，保证「5 枚徽章 + 1 枚 +N」单行整齐排布不换行。

const MAX_VISIBLE: int = 5
const COLUMNS: int = MAX_VISIBLE + 1
const UkiyoTooltipLabel = preload("res://scenes/ukiyo_tooltip_label.gd")
const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
const CrewInfoText = preload("res://core/crew_info_text.gd")

var _last: Array = []
var _tooltip_suppressed: bool = false
var _instant_panel: PanelContainer = null
var _hover_label: Label = null
var _hover_full_tip: String = ""


func set_tooltip_suppressed(suppressed: bool) -> void:
	if suppressed:
		clear_instant_tooltip()
	if _tooltip_suppressed == suppressed:
		return
	_tooltip_suppressed = suppressed
	for child: Node in get_children():
		var label := child as Label
		if label == null:
			continue
		if suppressed:
			label.set_meta("full_tooltip", label.tooltip_text)
			label.tooltip_text = ""
		elif label.has_meta("full_tooltip"):
			label.tooltip_text = str(label.get_meta("full_tooltip"))


func is_instant_tooltip_visible() -> bool:
	return _instant_panel != null and is_instance_valid(_instant_panel) and _instant_panel.visible


func get_instant_tooltip_panel() -> PanelContainer:
	return _instant_panel


func clear_instant_tooltip() -> void:
	if _hover_label != null and is_instance_valid(_hover_label):
		var restore: String = str(_hover_label.get_meta("instant_tip_text", _hover_full_tip))
		_hover_label.remove_meta("instant_tip_text")
		if _tooltip_suppressed:
			_hover_label.set_meta("full_tooltip", restore)
			_hover_label.tooltip_text = ""
		else:
			_hover_label.tooltip_text = restore
	_hover_label = null
	_hover_full_tip = ""
	if _instant_panel != null and is_instance_valid(_instant_panel):
		if _instant_panel.get_parent() != null:
			_instant_panel.get_parent().remove_child(_instant_panel)
		_instant_panel.free()
	_instant_panel = null


func _exit_tree() -> void:
	clear_instant_tooltip()


func _process(_delta: float) -> void:
	if _instant_panel == null:
		return
	if _hover_label == null or not is_instance_valid(_hover_label) or not _hover_label.is_visible_in_tree():
		clear_instant_tooltip()
		return
	if _tooltip_suppressed or _is_host_overlay_blocking_instant():
		clear_instant_tooltip()
		return
	if get_viewport() != null:
		var hovered: Control = get_viewport().gui_get_hovered_control()
		if hovered != null and hovered != _hover_label:
			clear_instant_tooltip()


func _is_host_overlay_blocking_instant() -> bool:
	var p: Node = get_parent()
	while p != null:
		if p is CanvasLayer:
			var hud: Node = p
			if hud.has_method("is_crew_dispatch_open") and bool(hud.call("is_crew_dispatch_open")):
				return true
			if hud.has_method("is_gameplay_guide_open") and bool(hud.call("is_gameplay_guide_open")):
				return true
			var drawer: Variant = hud.get("drawer")
			if drawer is Control and (drawer as Control).visible and bool(drawer.get("expanded")):
				return true
			var ev_modal: Variant = hud.get("_event_modal")
			if ev_modal is CanvasItem and (ev_modal as CanvasItem).visible:
				return true
			if hud.get_parent() != null and hud.get_parent().has_method("is_aux_hover_blocked") \
					and bool(hud.get_parent().call("is_aux_hover_blocked")):
				return true
			return false
		p = p.get_parent()
	return false


func _attach_badge_hover_signals(label: Label) -> void:
	label.mouse_entered.connect(func() -> void: _show_instant_tooltip(label))
	label.mouse_exited.connect(func() -> void:
		if _hover_label == label:
			clear_instant_tooltip()
	)


func _show_instant_tooltip(label: Label) -> void:
	clear_instant_tooltip()
	if _tooltip_suppressed or not is_inside_tree() or label == null:
		return
	var full_text: String = label.tooltip_text.strip_edges()
	if full_text == "" and label.has_meta("full_tooltip"):
		full_text = str(label.get_meta("full_tooltip")).strip_edges()
	if full_text == "":
		return
	_hover_label = label
	_hover_full_tip = label.tooltip_text
	label.set_meta("instant_tip_text", _hover_full_tip)
	label.tooltip_text = ""
	var panel_obj: Object = label.call("_make_custom_tooltip", full_text)
	if not (panel_obj is PanelContainer):
		clear_instant_tooltip()
		return
	_instant_panel = panel_obj as PanelContainer
	_instant_panel.name = "SynergyInstantTooltip"
	_instant_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_instant_panel.z_index = 96
	var host_layer: Node = get_parent()
	while host_layer != null and not (host_layer is CanvasLayer):
		host_layer = host_layer.get_parent()
	if host_layer != null:
		host_layer.add_child(_instant_panel)
	else:
		add_child(_instant_panel)
	_instant_panel.reset_size()
	var sz: Vector2 = _instant_panel.get_combined_minimum_size()
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0:
		vp = Vector2(1280, 720)
	var lr: Rect2 = label.get_global_rect()
	var x: float = clampf(lr.position.x + lr.size.x * 0.5 - sz.x * 0.5, 4.0, maxf(4.0, vp.x - sz.x - 4.0))
	var y: float = lr.position.y - sz.y - 6.0
	if y < 4.0:
		y = minf(lr.end.y + 6.0, maxf(4.0, vp.y - sz.y - 4.0))
	_instant_panel.position = Vector2(x, y)
	_instant_panel.size = sz
	_instant_panel.visible = true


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
	clear_instant_tooltip()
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
	var label: Label = UkiyoTooltipLabel.new()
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
	var tier_ladder_text: String = format_tier_ladder_tooltip(item, top_count, tier_index, tier_count, active)
	var upcoming := "已达最高档" if item.next.is_empty() else "%d 人 · %s" % [item.next.count, item.next.summary]
	label.tooltip_text = "%s\n%s\n当前 %s\n下一档 %s\n在船 %s" % [item.name, tier_ladder_text, current, upcoming, "、".join(item.members)]
	if active:
		var bonus_lines: PackedStringArray = CrewInfoText.synergy_active_bonus_lines(item)
		if not bonus_lines.is_empty():
			label.tooltip_text += "\n当前数值加成：\n" + "\n".join(bonus_lines)
		var capped_list: Variant = item.get("capped_stats", [])
		if capped_list is Array and not (capped_list as Array).is_empty():
			var cap_texts := PackedStringArray()
			for cap_v: Variant in (capped_list as Array):
				if cap_v is Dictionary:
					var cd: Dictionary = cap_v as Dictionary
					cap_texts.append(CrewInfoText.format_modifier({
						"stat_key": str(cd.get("stat_key", "")),
						"op": str(cd.get("op", "ADD")),
						"value": float(cd.get("cap", 0.0)),
					}))
			if not cap_texts.is_empty():
				label.tooltip_text += "\n" + "、".join(cap_texts) + "（羁绊加成已达上限）"
	label.tooltip_max_width = 420.0
	if _tooltip_suppressed:
		label.set_meta("full_tooltip", label.tooltip_text)
		label.tooltip_text = ""
	var member_count: int = item.members.size()
	var is_full_tier: bool = active and effective and member_count >= top_count
	var font_color: Color = UkiyoThemePack.PAPER_TEXT
	var bg_color: Color = Color("2E1F16F5") # 深沉胡桃木底
	var border_color: Color = Color("B38B4D") # 暖古铜金
	var border_w: int = 1
	var use_bold: bool = false
	if not active:
		font_color = Color("8C7B68")
		bg_color = Color("1D1510E8")
		border_color = Color("5C4934")
	elif not effective:
		# 人数达标但当前阶段休眠（night_only 白昼）：柔和暖灰区分。
		font_color = Color("CFC2AC")
		bg_color = Color("261D17E8")
		border_color = Color("7D694C")
	elif is_full_tier:
		# 满档激活：深朱砂赤漆木底 + 亮暖鎏金边框 + 粗体鎏金字
		font_color = UkiyoThemePack.GOLD_TEXT
		bg_color = Color("4C1F17FA")
		border_color = Color("E6BE6A")
		border_w = 2
		use_bold = true
	elif tier_count > 1 and tier_index < tier_count - 1:
		if tier_index <= 0:
			# 铜（多档第 1 档）
			font_color = Color("F0CE9B")
			border_color = Color("B4714D")
		else:
			# 银（多档中间档）
			font_color = Color("F3E6CC")
			border_color = Color("C8AE78")
	var badge_font: Font = UkiyoThemePack.get_font_bold() if use_bold else UkiyoThemePack.get_font_semibold()
	if badge_font != null:
		label.add_theme_font_override("font", badge_font)
	label.add_theme_color_override("font_color", font_color)
	label.add_theme_color_override("font_outline_color", UkiyoThemePack.OUTLINE_INK)
	label.add_theme_constant_override("outline_size", 1)
	var box := StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(4)
	box.content_margin_left = 9
	box.content_margin_right = 9
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	box.shadow_color = Color(0.05, 0.025, 0.015, 0.45)
	box.shadow_size = 2
	label.add_theme_stylebox_override("normal", box)
	_attach_badge_hover_signals(label)
	return label


func _overflow_capsule(folded: Array) -> Label:
	var label: Label = UkiyoTooltipLabel.new()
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
		for bonus_line: String in CrewInfoText.synergy_active_bonus_lines(item):
			lines.append("  " + bonus_line)
	label.tooltip_text = "\n".join(lines)
	label.tooltip_max_width = 420.0
	if _tooltip_suppressed:
		label.set_meta("full_tooltip", label.tooltip_text)
		label.tooltip_text = ""
	var ov_font: Font = UkiyoThemePack.get_font_semibold()
	if ov_font != null:
		label.add_theme_font_override("font", ov_font)
	label.add_theme_color_override("font_color", UkiyoThemePack.GOLD_TEXT)
	label.add_theme_color_override("font_outline_color", UkiyoThemePack.OUTLINE_INK)
	label.add_theme_constant_override("outline_size", 1)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("2E1F16F5")
	box.border_color = Color("B38B4D")
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	label.add_theme_stylebox_override("normal", box)
	_attach_badge_hover_signals(label)
	return label


## 动态生成完整档位阶梯与满档人数说明（例如“档位：2 / 3 / 4 人（满档 4 人）  当前第 1 / 3 档”）。
static func format_tier_ladder_tooltip(item: Dictionary, top_count: int, tier_index: int, tier_count: int, active: bool) -> String:
	var raw_counts: Variant = item.get("tier_counts", [])
	var counts: Array[int] = []
	if raw_counts is Array and not (raw_counts as Array).is_empty():
		for c: Variant in raw_counts as Array:
			counts.append(int(c))
	if counts.is_empty():
		if top_count > 0:
			counts.append(top_count)
	var parts := PackedStringArray()
	for c: int in counts:
		parts.append(str(c))
	var full_count: int = counts.back() if not counts.is_empty() else top_count
	var ladder := "%s 人（满档 %d 人）" % [" / ".join(parts), full_count]
	var progress := "第 %d / %d 档" % [tier_index + 1 if active and tier_index >= 0 else 0, maxi(tier_count, 1)]
	return "档位：%s · %s" % [ladder, progress]