class_name SpecialBuildDrawer
extends VBoxContainer
## 左侧平级双入口建造菜单：「能源与家具」与「船员特色设施」。
## - 两个一级入口按钮并排位于左侧；同一时刻至多展开一张二级面板（互斥）。
## - 面板容器本身 MOUSE_FILTER_STOP：点击/右键落在面板区域内不会穿透到世界场景。
## - 保留旧版 describe()/add_card()/expanded 等接口供既有自检与调用方复用。

signal expanded_changed(open: bool)
signal entry_pressed(tab: String)

const DRAWER_LEFT: float = 8.0
const DRAWER_TOP: float = 150.0
const DRAWER_WIDTH: float = 344.0
const HEADER_HEIGHT: float = 34.0
const BODY_HEIGHT: float = 306.0

var cards: VBoxContainer = null
var energy_cards: VBoxContainer = null
var crew_cards: VBoxContainer = null
var expanded := false
var active_tab: String = "normal"

var _header: HBoxContainer = null
var _body_panel: PanelContainer = null
var _energy_scroll: ScrollContainer = null
var _crew_scroll: ScrollContainer = null
var _energy_entry: Button = null
var _special_entry: Button = null


func _ready() -> void:
	name = "SpecialBuildDrawer"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = DRAWER_LEFT
	offset_top = DRAWER_TOP
	offset_right = DRAWER_LEFT + DRAWER_WIDTH
	offset_bottom = DRAWER_TOP + HEADER_HEIGHT
	add_theme_constant_override("separation", 4)

	_header = HBoxContainer.new()
	_header.name = "BuildMenuHeaders"
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_theme_constant_override("separation", 6)
	add_child(_header)

	_body_panel = PanelContainer.new()
	_body_panel.name = "BuildMenuBody"
	_body_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.045, 0.068, 0.098, 0.94)
	sb.border_color = Color(0.72, 0.61, 0.40, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	_body_panel.add_theme_stylebox_override("panel", sb)
	_body_panel.clip_contents = true
	add_child(_body_panel)

	var body_box := Control.new()
	body_box.name = "BuildMenuBodyBox"
	body_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_box.custom_minimum_size = Vector2(DRAWER_WIDTH - 12.0, BODY_HEIGHT - 12.0)
	_body_panel.add_child(body_box)

	_energy_scroll = _make_scroll("EnergyPanelScroll")
	body_box.add_child(_energy_scroll)
	energy_cards = VBoxContainer.new()
	energy_cards.name = "EnergyCards"
	energy_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	energy_cards.mouse_filter = Control.MOUSE_FILTER_PASS
	energy_cards.add_theme_constant_override("separation", 4)
	_energy_scroll.add_child(energy_cards)

	_crew_scroll = _make_scroll("CrewPanelScroll")
	body_box.add_child(_crew_scroll)
	crew_cards = VBoxContainer.new()
	crew_cards.name = "CrewCards"
	crew_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crew_cards.mouse_filter = Control.MOUSE_FILTER_PASS
	crew_cards.add_theme_constant_override("separation", 4)
	_crew_scroll.add_child(crew_cards)
	cards = crew_cards

	_apply_tab_state(false)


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


## HUD 注入两个平级一级入口按钮（由 HUD 负责样式与点击回调绑定）。
func set_entry_buttons(energy_button: Button, special_button: Button) -> void:
	_energy_entry = energy_button
	_special_entry = special_button
	if _header == null:
		return
	for btn: Button in [_energy_entry, _special_entry]:
		if btn == null:
			continue
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size.y = HEADER_HEIGHT
		if btn.get_parent() == null:
			_header.add_child(btn)


func get_energy_entry_button() -> Button:
	return _energy_entry


func get_special_entry_button() -> Button:
	return _special_entry


## 切换当前展开的二级面板（"energy" / "special" / "normal" 表示全部收起）。
func set_active_tab(tab: String) -> void:
	var clean: String = tab if tab in ["energy", "special"] else "normal"
	if clean == active_tab:
		_apply_tab_state(false)
		return
	active_tab = clean
	_apply_tab_state(true)


func _apply_tab_state(notify: bool) -> void:
	expanded = active_tab in ["energy", "special"]
	if _body_panel != null:
		_body_panel.visible = expanded
	if _energy_scroll != null:
		_energy_scroll.visible = active_tab == "energy"
	if _crew_scroll != null:
		_crew_scroll.visible = active_tab == "special"
	var total_height: float = HEADER_HEIGHT + (BODY_HEIGHT + 4.0 if expanded else 0.0)
	offset_right = offset_left + DRAWER_WIDTH
	offset_bottom = offset_top + total_height
	if _header != null:
		_header.visible = true
	for btn: Button in [_energy_entry, _special_entry]:
		if btn != null:
			btn.visible = true
	if notify:
		expanded_changed.emit(expanded)


func get_energy_cards_container() -> VBoxContainer:
	return energy_cards


func get_crew_cards_container() -> VBoxContainer:
	return crew_cards


## 轻量分组标题（能源供电 → 排水与防滑 → 机关与装饰）。
func add_section_header(container: VBoxContainer, title: String) -> Label:
	var label := Label.new()
	label.name = "GroupHeader_" + title
	label.text = "— %s —" % title
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("d6c49c"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	container.add_child(label)
	return label


## 卡片按钮通用排版（图标 + 自动换行 + 状态字禁用色）。
func add_card_to(container: VBoxContainer, button: Button, card_height: float = 64.0) -> void:
	button.custom_minimum_size.y = card_height
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_constant_override("h_separation", 8)
	button.add_theme_color_override("font_disabled_color", Color("a2b5bf"))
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
