class_name SpecialBuildDrawer
extends VBoxContainer
## 左侧建造菜单（方案 A：单主入口「设施建造」+ 抽屉内置 3 页签「通用 / 堡垒 / 船员」）。
## - 收起态仅展示 1 枚紧凑浮世绘主木牌按钮，彻底解放上方天空与 3F/4F 视野；
## - 展开态在杉木九宫格抽屉顶部内置 3 枚与抽屉宽度 100% 对齐的页签按钮，各自保留滚动位置并记忆上次页签；
## - 面板容器本身 MOUSE_FILTER_STOP：点击/右键落在面板区域内不会穿透到世界场景。

signal expanded_changed(open: bool)
signal entry_pressed(tab: String)

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
const DRAWER_LEFT: float = 8.0
const DRAWER_TOP: float = 122.0
const TOGGLE_WIDTH: float = 124.0
const DRAWER_WIDTH: float = 432.0
const HEADER_HEIGHT: float = 34.0
const TAB_BAR_HEIGHT: float = 32.0
const BODY_HEIGHT: float = 344.0
const ICON_SLOT_SIZE: float = 48.0

var cards: VBoxContainer = null
var fortress_cards: VBoxContainer
var energy_cards: VBoxContainer = null
var crew_cards: VBoxContainer = null
var expanded := false
var active_tab: String = "normal"
var last_opened_tab: String = "energy"

var _drawer_top: float = DRAWER_TOP
var _header: HBoxContainer = null
var _toggle_button: Button = null
var _tab_bar: HBoxContainer = null
var _body_panel: PanelContainer = null
var _fortress_scroll: ScrollContainer
var _fortress_entry: Button
var _tier_labels: Array[Label] = []
var _energy_scroll: ScrollContainer = null
var _crew_scroll: ScrollContainer = null
var _energy_entry: Button = null
var _special_entry: Button = null


func _ready() -> void:
	name = "SpecialBuildDrawer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = DRAWER_LEFT
	offset_top = _drawer_top
	offset_right = DRAWER_LEFT + TOGGLE_WIDTH
	offset_bottom = _drawer_top + HEADER_HEIGHT
	add_theme_constant_override("separation", 4)

	_header = HBoxContainer.new()
	_header.name = "BuildMenuHeader"
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_header.add_theme_constant_override("separation", 0)
	add_child(_header)

	_body_panel = PanelContainer.new()
	_body_panel.name = "BuildMenuBody"
	_body_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UkiyoThemePack.apply_cedar_panel(_body_panel, Vector4(10.0, 10.0, 10.0, 10.0), 32.0)
	_body_panel.clip_contents = true
	add_child(_body_panel)

	var body_vbox := VBoxContainer.new()
	body_vbox.name = "BuildMenuBodyVBox"
	body_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.custom_minimum_size = Vector2(DRAWER_WIDTH - 20.0, BODY_HEIGHT - 20.0)
	body_vbox.add_theme_constant_override("separation", 6)
	_body_panel.add_child(body_vbox)

	_tab_bar = HBoxContainer.new()
	_tab_bar.name = "BuildMenuTabs"
	_tab_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_bar.custom_minimum_size = Vector2(0.0, TAB_BAR_HEIGHT)
	_tab_bar.add_theme_constant_override("separation", 6)
	body_vbox.add_child(_tab_bar)

	var body_box := Control.new()
	body_box.name = "BuildMenuBodyBox"
	body_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_box.custom_minimum_size = Vector2(DRAWER_WIDTH - 20.0, BODY_HEIGHT - 20.0 - TAB_BAR_HEIGHT - 6.0)
	body_vbox.add_child(body_box)

	_energy_scroll = _make_scroll("EnergyPanelScroll")
	_fortress_scroll = _make_scroll("FortressPanelScroll")
	_crew_scroll = _make_scroll("CrewPanelScroll")
	for scroll: ScrollContainer in [_energy_scroll, _fortress_scroll, _crew_scroll]:
		body_box.add_child(scroll)
	energy_cards = _make_cards(_energy_scroll, "EnergyCards")
	fortress_cards = _make_cards(_fortress_scroll, "FortressCards")
	crew_cards = _make_cards(_crew_scroll, "CrewCards")
	cards = crew_cards

	_apply_tab_state(false)


func _make_cards(scroll: ScrollContainer, title: String) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.name = title
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	return list


func _make_scroll(scroll_name: String) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = scroll_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.mouse_force_pass_scroll_events = false
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 0
	scroll.offset_top = 0
	scroll.offset_right = 0
	scroll.offset_bottom = 0
	return scroll


## 动态贴合账本按钮正下方，消除任何与天气栏/账本的重叠。
func set_drawer_top(top_y: float) -> void:
	var clean_top: float = maxf(top_y, 60.0)
	if is_equal_approx(_drawer_top, clean_top):
		return
	_drawer_top = clean_top
	_sync_outer_rect()


## 注入单枚主入口按钮（收起态唯一可见的建造按钮）。
func set_toggle_button(toggle_button: Button) -> void:
	_toggle_button = toggle_button
	if _header == null or _toggle_button == null:
		return
	_toggle_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_toggle_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_toggle_button.custom_minimum_size = Vector2(TOGGLE_WIDTH, HEADER_HEIGHT)
	_toggle_button.add_theme_font_size_override("font_size", 13)
	if _toggle_button.get_parent() == null:
		_header.add_child(_toggle_button)
	_sync_outer_rect()


## HUD 注入抽屉顶部内置 3 枚页签按钮（与抽屉内宽 100% 严丝合缝对齐）。
func set_entry_buttons(energy_button: Button, special_button: Button, fortress_button: Button = null) -> void:
	_fortress_entry = fortress_button
	_energy_entry = energy_button
	_special_entry = special_button
	if _tab_bar == null:
		return
	for btn: Button in [_energy_entry, _fortress_entry, _special_entry]:
		if btn == null:
			continue
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, TAB_BAR_HEIGHT)
		btn.add_theme_font_size_override("font_size", 13)
		if btn.get_parent() == null:
			_tab_bar.add_child(btn)


func get_toggle_button() -> Button:
	return _toggle_button


func get_tab_bar() -> HBoxContainer:
	return _tab_bar


func get_body_panel() -> PanelContainer:
	return _body_panel


func get_energy_entry_button() -> Button:
	return _energy_entry


func get_special_entry_button() -> Button:
	return _special_entry


func get_fortress_entry_button() -> Button:
	return _fortress_entry


## 切换当前展开的二级面板（"energy" / "fortress" / "special"；"normal" 表示收起）。
func set_active_tab(tab: String) -> void:
	var clean: String = tab if tab in ["energy", "fortress", "special"] else "normal"
	if clean in ["energy", "fortress", "special"]:
		last_opened_tab = clean
	if clean == active_tab:
		_apply_tab_state(false)
		return
	active_tab = clean
	_apply_tab_state(true)


func _sync_outer_rect() -> void:
	var toggle_w: float = TOGGLE_WIDTH
	if _toggle_button != null:
		toggle_w = maxf(TOGGLE_WIDTH, _toggle_button.get_combined_minimum_size().x)
	var total_width: float = DRAWER_WIDTH if expanded else toggle_w
	var total_height: float = HEADER_HEIGHT + (BODY_HEIGHT + 4.0 if expanded else 0.0)
	offset_left = DRAWER_LEFT
	offset_top = _drawer_top
	offset_right = DRAWER_LEFT + total_width
	offset_bottom = _drawer_top + total_height


func _apply_tab_state(notify: bool) -> void:
	expanded = active_tab in ["energy", "fortress", "special"]
	if _body_panel != null:
		_body_panel.visible = expanded
	if _tab_bar != null:
		_tab_bar.visible = expanded
	if _energy_scroll != null:
		_energy_scroll.visible = active_tab == "energy"
	if _fortress_scroll != null:
		_fortress_scroll.visible = active_tab == "fortress"
	if _crew_scroll != null:
		_crew_scroll.visible = active_tab == "special"
	if _header != null:
		_header.visible = true
	if _toggle_button != null:
		_toggle_button.visible = true
	for btn: Button in [_energy_entry, _fortress_entry, _special_entry]:
		if btn != null:
			btn.visible = expanded
	_sync_outer_rect()
	if notify:
		expanded_changed.emit(expanded)


func get_energy_cards_container() -> VBoxContainer:
	return energy_cards


func get_crew_cards_container() -> VBoxContainer:
	return crew_cards


func add_tier_header(container: VBoxContainer, tier: Dictionary) -> void:
	var index := int(tier.tier_index)
	var row := HBoxContainer.new()
	row.name = "Tier%d" % index
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var band := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("50371fe8")
	style.border_color = UkiyoThemePack.GOLD_TEXT
	style.border_width_left = 3
	style.set_content_margin_all(6.0)
	band.add_theme_stylebox_override("panel", style)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.add_child(band)
	band.add_child(row)
	var label := Label.new()
	label.text = "%s阶 · %s" % [["一", "二", "三"][index - 1] if index <= 3 else str(index), tier.name]
	label.add_theme_font_size_override("font_size", 14)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UkiyoThemePack.apply_dark_label(label, UkiyoThemePack.GOLD_TEXT, true)
	row.add_child(label)
	var state := Label.new()
	state.set_meta("tier", index)
	state.set_meta("requirement", tier_requirement(tier))
	state.add_theme_font_size_override("font_size", 12)
	row.add_child(state)
	_tier_labels.append(state)


static func tier_requirement(tier: Dictionary) -> String:
	var rule: Dictionary = tier.unlock_rule
	return "未解锁 · 需 %d列 %d层 %d人" % [rule.min_cols, rule.min_floors, rule.min_crew]


func refresh_tiers(system: HullTierSystem) -> void:
	for label: Label in _tier_labels:
		var unlocked := system == null or system.unlocked_tier_index >= int(label.get_meta("tier"))
		label.text = "已解锁" if unlocked else str(label.get_meta("requirement"))
		label.add_theme_color_override("font_color", Color("abd6ae") if unlocked else Color("ffbd78"))


## 轻量分组标题。
func add_section_header(container: VBoxContainer, title: String) -> Label:
	var label := Label.new()
	label.name = "GroupHeader_" + title
	label.text = "— %s —" % title
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 12)
	UkiyoThemePack.apply_dark_label(label, UkiyoThemePack.GOLD_TEXT, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	container.add_child(label)
	return label


## 卡片按钮通用排版：固定 48×48 等比居中图标框 + 充足木牌内边距 + 自动换行 + 柔暗陶红禁用色。
## 保留 button.icon 引用兼容既有测试（如 ux1 断言 card.icon != null），但设 icon_max_width=0 与透明着色，
## 统一由固定规格 CardIconSlot/CardIconRect 渲染，消除不同精灵比例导致的顶框/出界/细条问题。
func add_card_to(container: VBoxContainer, button: Button, card_height: float = 68.0) -> void:
	button.custom_minimum_size = Vector2(DRAWER_WIDTH - 40.0, maxf(card_height, 66.0))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.set_meta("ukiyoe_build_card", true)
	var icon_tex: Texture2D = button.icon
	# 注意：Godot 4 中 icon_max_width=0 表示“不限制”（2x1 大图会把卡片撑到 660px）；设 1 + 透明色保留 card.icon != null 契约并彻底消除隐形占位。
	button.add_theme_constant_override("icon_max_width", 1)
	button.add_theme_constant_override("h_separation", 0)
	button.add_theme_color_override("icon_normal_color", Color(0, 0, 0, 0))
	button.add_theme_color_override("icon_hover_color", Color(0, 0, 0, 0))
	button.add_theme_color_override("icon_pressed_color", Color(0, 0, 0, 0))
	button.add_theme_color_override("icon_hover_pressed_color", Color(0, 0, 0, 0))
	button.add_theme_color_override("icon_focus_color", Color(0, 0, 0, 0))
	button.add_theme_color_override("icon_disabled_color", Color(0, 0, 0, 0))

	var has_keycap: bool = UkiyoThemePack.find_keycap(button) != null
	var pad_left: float = 70.0 # 12px 左边框留白 + 48px 图标框 + 10px 间距
	var pad_right: float = 34.0 if has_keycap else 14.0
	UkiyoThemePack.apply_wood_button_variant(button, "card", 12.0, 6.0, false, pad_left, pad_right)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_disabled_color", UkiyoThemePack.WARN_CLAY)
	button.set_meta("ukiyoe_card_pad_left", pad_left)
	button.set_meta("ukiyoe_card_pad_right", pad_right)

	var slot: PanelContainer = button.get_node_or_null("CardIconSlot") as PanelContainer
	if slot == null:
		slot = PanelContainer.new()
		slot.name = "CardIconSlot"
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.custom_minimum_size = Vector2(ICON_SLOT_SIZE, ICON_SLOT_SIZE)
		slot.anchor_left = 0.0
		slot.anchor_right = 0.0
		slot.anchor_top = 0.5
		slot.anchor_bottom = 0.5
		slot.offset_left = 12.0
		slot.offset_right = 12.0 + ICON_SLOT_SIZE
		slot.offset_top = -ICON_SLOT_SIZE * 0.5
		slot.offset_bottom = ICON_SLOT_SIZE * 0.5
		var slot_sb := StyleBoxFlat.new()
		slot_sb.bg_color = Color(0.11, 0.08, 0.06, 0.55)
		slot_sb.border_color = Color(0.58, 0.45, 0.28, 0.65)
		slot_sb.set_border_width_all(1)
		slot_sb.set_corner_radius_all(4)
		slot_sb.content_margin_left = 3.0
		slot_sb.content_margin_right = 3.0
		slot_sb.content_margin_top = 3.0
		slot_sb.content_margin_bottom = 3.0
		slot.add_theme_stylebox_override("panel", slot_sb)
		var rect := TextureRect.new()
		rect.name = "CardIconRect"
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
		rect.texture = icon_tex
		slot.add_child(rect)
		button.add_child(slot)
	else:
		var existing_rect: TextureRect = slot.get_node_or_null("CardIconRect") as TextureRect
		if existing_rect != null:
			existing_rect.texture = icon_tex
	if has_keycap:
		var key_txt: String = str(button.get_meta("keycap_text", ""))
		UkiyoThemePack.attach_keycap(button, key_txt, "top_right", 8.0)
	container.add_child(button)


## 旧版接口：向船员面板追加卡片（保留给兼容调用）。
func add_card(button: Button) -> void:
	add_card_to(crew_cards if crew_cards != null else self, button)


func describe(button: Button, id: StringName, meta: Dictionary, crew: CrewSystem, placed: int, full: bool, locked := false, affordable := true) -> void:
	var tag := ""
	var owner_name := ""
	var details: String = meta.details
	if meta.owner != &"" and crew != null:
		owner_name = str(crew.get_registry().get_card(meta.owner).get("name", ""))
		details += "\n专属船员：%s（在船后解锁）" % owner_name
		var form: Dictionary = crew.forms.cards.get(meta.owner, {})
		if CrewForms.required_blocks(form).has(str(id)):
			tag = "进化 · " + str(form.get("evolution_name", ""))
			var requirements := PackedStringArray(["建成" + str(meta.title)])
			for stat: String in form.get("min_stats", {}):
				requirements.append("%s ≥ %s" % [stat, form.min_stats[stat]])
			if form.get("required_flag", "") != "":
				requirements.append("完成关联事件")
			details += "\n%s → %s\n%s" % ["、".join(requirements), tag, form.get("evolution_summary", "")]
		else:
			tag = "船员专属"
	if meta.quote != "":
		details += "\n「%s」" % meta.quote
	button.tooltip_text = details
	var state := ""
	if full:
		state = "已建 %d · 已达上限" % placed
	elif locked:
		state = FurnitureSpace.MESSAGES[&"permanent_exclusive_lock"]
		button.tooltip_text += "\n" + state
	elif bool(meta.get("locked_unlock", false)):
		state = "未解锁"
		button.tooltip_text += "\n未解锁"
	elif not affordable:
		state = ("已建 %d · 材料不足" % placed) if placed else "材料不足"
	else:
		state = ("已建 %d · 可建" % placed) if placed else "可建"
	var effect := str(meta.effect).get_slice("（", 0).get_slice("。", 0)
	var power_line: String = str(meta.get("power_line", "")).strip_edges()
	effect = strip_redundant_power_text(effect, power_line)
	if power_line != "":
		effect = power_line if effect.is_empty() else "%s · %s" % [power_line, effect]
	var owner_prefix: String = "" if owner_name == "" else "【%s】" % owner_name
	var tag_text: String = ""
	if owner_prefix != "" or tag != "":
		tag_text = owner_prefix + tag
	button.text = "%s\n%s\n%s  %s" % [meta.base_label, effect, state, tag_text]


## 清理描述里与独立电力字段重复的「用电 N / 耗电 N」片段（如双联泵「用电 2」）。
## 仅在已注入耗电 power_line（消耗电力 -N）时清理，避免卡片出现两次用电数值并挤出孤字折行。
static func strip_redundant_power_text(text: String, power_line: String) -> String:
	var cleaned: String = text.strip_edges()
	if not power_line.begins_with("消耗电力"):
		return cleaned
	var regex := RegEx.new()
	if regex.compile("(?:^|[·，,、\\s])(?:用电|耗电)\\s*\\d+[，,、。·\\s]*") != OK:
		return cleaned
	cleaned = regex.sub(cleaned, "", true).strip_edges()
	while cleaned.begins_with("·") or cleaned.begins_with("，") or cleaned.begins_with(",") or cleaned.begins_with("、"):
		cleaned = cleaned.substr(1).strip_edges()
	while cleaned.ends_with("·") or cleaned.ends_with("，") or cleaned.ends_with(",") or cleaned.ends_with("、"):
		cleaned = cleaned.substr(0, cleaned.length() - 1).strip_edges()
	return cleaned
