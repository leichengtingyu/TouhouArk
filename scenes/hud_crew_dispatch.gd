class_name HudCrewDispatch
extends Control

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
## 第 20 棒：白昼船员派遣条（底部横向模态面板）。
##
## 职责边界：
## - 只读 CrewDispatchSystem / CrewSystem 展示数据，点击工位只发出 dispatch_requested 信号，
##   由 HUD 转发沙盒执行结算；本控件不直接改经济 / 船员 / 事件状态；
## - 展开期间由自身全屏模态底座拦截底层点击与右键，并配合沙盒暂停模拟；
## - 位于底栏（H-44）上方，不遮挡底栏 11 按钮与船舱中心；
## - 横向排列全部已登船同伴卡（仅同伴，绝不包含船长），每张卡显示契合标签或「已执勤」+ 收益记录，
##   底部直接放 3 个单点工位按钮（宽屏全名、窄屏「捞/奉/探」+ 完整 Tooltip），点工位即结并保持展开方便连派。

signal dispatch_requested(crew_id: StringName, station_id: StringName)
signal panel_opened
signal panel_closed

## 面板底边固定在底栏上方（底栏顶边 = H-44，留 6px 间距）。
const PANEL_BOTTOM_OFFSET: float = -50.0
const PANEL_SIDE_MARGIN: float = 8.0
const CARD_WIDTH_WIDE: float = 148.0
const CARD_WIDTH_NARROW: float = 104.0
const CARD_HEIGHT: float = 156.0
const CARD_SEP: int = 8
const DISPATCH_SAFE_LEFT: float = 48.0
const DISPATCH_SAFE_TOP: float = 56.0
const DISPATCH_SAFE_RIGHT: float = 48.0
const DISPATCH_SAFE_BOTTOM: float = 58.0
const NARROW_VIEWPORT_WIDTH: float = 1000.0
const HUD_PAPER_KEY: String = "hud_panel_paper"
const PAPER_MARGIN_PX: float = 12.0

const COLOR_PANEL_BG: Color = Color(0.075, 0.085, 0.105, 0.98)
const COLOR_PANEL_BORDER: Color = Color(0.62, 0.52, 0.34, 0.92)
const COLOR_TEXT_MAIN: Color = Color(0.96, 0.93, 0.85, 1.0)
const COLOR_TEXT_MUTED: Color = Color(0.74, 0.72, 0.66, 0.94)
const COLOR_TEXT_GOLD: Color = Color(1.0, 0.84, 0.42, 1.0)
const COLOR_TEXT_OK: Color = Color(0.62, 0.95, 0.68, 1.0)
const COLOR_TEXT_FAIL: Color = Color(0.98, 0.66, 0.45, 1.0)
const COLOR_TEXT_CYAN: Color = Color(0.62, 0.88, 0.92, 1.0)
const COLOR_FIT_HIGH: Color = Color(0.98, 0.78, 0.26, 1.0)
const COLOR_FIT_MID: Color = Color(0.46, 0.78, 0.92, 1.0)
const COLOR_CARD_BG: Color = Color(0.96, 0.93, 0.85, 0.97)
const COLOR_CARD_BG_DISPATCHED: Color = Color(0.89, 0.86, 0.79, 0.97)
const COLOR_DISPATCH_GRAY: Color = Color(0.56, 0.52, 0.46, 0.92)
const FIT_HIGHLIGHT_HIGH_BG: Color = Color(0.30, 0.23, 0.10, 0.98)
const FIT_HIGHLIGHT_HIGH_BORDER: Color = Color(1.0, 0.82, 0.36, 1.0)
const FIT_HIGHLIGHT_HIGH_TEXT: Color = Color(1.0, 0.91, 0.60, 1.0)
const FIT_HIGHLIGHT_MID_BG: Color = Color(0.10, 0.26, 0.25, 0.98)
const FIT_HIGHLIGHT_MID_BORDER: Color = Color(0.52, 0.90, 0.82, 1.0)
const FIT_HIGHLIGHT_MID_TEXT: Color = Color(0.80, 0.98, 0.93, 1.0)
const STATION_BASE_BG: Color = Color(0.17, 0.25, 0.31, 0.98)
const STATION_BASE_BORDER: Color = Color(0.52, 0.60, 0.64, 0.86)

## 宽屏工位按钮全名（窄屏使用配置里的 short_name：捞 / 奉 / 探）。
const STATION_WIDE_LABELS: Dictionary = {
	&"salvage": "打捞",
	&"offering": "奉纳",
	&"investigation": "探查",
}

var _dispatch: CrewDispatchSystem = null
var _crew_system: CrewSystem = null
var _art_library: CrewArtLibrary = null
var _whitebox_mode: bool = false
var _open: bool = false
var _narrow: bool = false
var _last_clicked: StringName = &""
var _roster_signature: String = ""
var _cards: Dictionary = {}
var _built: bool = false
var _feedback_text: String = ""
var _feedback_positive: bool = true

var _blocker: ColorRect = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _summary_label: Label = null
var _close_button: Button = null
var _cards_scroll: ScrollContainer = null
var _cards_row: HBoxContainer = null
var _feedback_label: Label = null
var _station_guide_label: Label = null
var _uses_paper_style: bool = false


func _ready() -> void:
	name = "HudCrewDispatch"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	visible = false
	_ensure_art_library()
	_ensure_built()
	resized.connect(_layout_panel)


func _ensure_art_library() -> void:
	if _art_library != null:
		return
	_art_library = CrewArtLibrary.new()
	_art_library.load_from_manifest()


func setup(art_library: CrewArtLibrary = null) -> void:
	if art_library != null:
		_art_library = art_library
	else:
		_ensure_art_library()
	_ensure_built()
	_apply_panel_style()


func bind_systems(dispatch: CrewDispatchSystem, crew: CrewSystem) -> void:
	_dispatch = dispatch
	_crew_system = crew
	_roster_signature = ""
	if _built and _open:
		refresh()


func set_whitebox_mode(whitebox: bool) -> void:
	if _whitebox_mode == whitebox:
		return
	_whitebox_mode = whitebox
	if _built:
		_update_card_visuals()
		_layout_panel()


func is_whitebox_mode() -> bool:
	return _whitebox_mode


func is_open() -> bool:
	return _open


func is_narrow_layout() -> bool:
	return _narrow


# —— 构建 ——


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	_blocker = ColorRect.new()
	_blocker.name = "DispatchBlocker"
	_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blocker.color = Color(0.02, 0.03, 0.05, 0.24)
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_blocker.gui_input.connect(_on_blocker_gui_input)
	add_child(_blocker)

	_panel = PanelContainer.new()
	_panel.name = "DispatchPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.gui_input.connect(_on_panel_gui_input)
	add_child(_panel)
	_apply_panel_style()

	var root_box: VBoxContainer = VBoxContainer.new()
	root_box.name = "DispatchRootBox"
	root_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.add_theme_constant_override("separation", 4)
	_panel.add_child(root_box)

	var header: HBoxContainer = HBoxContainer.new()
	header.name = "DispatchHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 10)
	root_box.add_child(header)

	_title_label = Label.new()
	_title_label.name = "DispatchTitle"
	_title_label.text = "白昼船员派遣"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", 15)
	UkiyoThemePack.apply_washi_label(_title_label, UkiyoThemePack.CINNABAR_ACCENT, true)
	header.add_child(_title_label)

	_summary_label = Label.new()
	_summary_label.name = "DispatchSummary"
	_summary_label.text = "第 1 天 · 剩余名额 0/1"
	_summary_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_label.clip_text = true
	_summary_label.add_theme_font_size_override("font_size", 12)
	UkiyoThemePack.apply_washi_label(_summary_label, UkiyoThemePack.INK_MID, false)
	header.add_child(_summary_label)

	_close_button = _make_flat_button(Color(0.20, 0.20, 0.22, 0.96), Color(0.60, 0.54, 0.42, 0.90), COLOR_TEXT_MAIN, 12)
	UkiyoThemePack.apply_wood_button(_close_button, 14.0, 2.0)
	_close_button.text = "收起"
	_close_button.name = "DispatchCloseButton"
	_close_button.custom_minimum_size = Vector2(90.0, 24.0)
	UkiyoThemePack.attach_keycap(_close_button, "Esc", "right", 5.0)
	_close_button.pressed.connect(close_panel)
	header.add_child(_close_button)

	_cards_scroll = ScrollContainer.new()
	_cards_scroll.name = "CompanionScroll"
	_cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cards_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	root_box.add_child(_cards_scroll)

	_cards_row = HBoxContainer.new()
	_cards_row.name = "CompanionRow"
	_cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards_row.add_theme_constant_override("separation", CARD_SEP)
	_cards_scroll.add_child(_cards_row)

	_feedback_label = Label.new()
	_feedback_label.name = "DispatchFeedback"
	_feedback_label.text = ""
	_feedback_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_label.clip_text = true
	_feedback_label.add_theme_font_size_override("font_size", 11)
	_feedback_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	root_box.add_child(_feedback_label)

	_station_guide_label = Label.new()
	_station_guide_label.name = "StationGuideLabel"
	_station_guide_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_station_guide_label.clip_text = true
	_station_guide_label.text = "探查工位说明：探查可看同伴日常插图，确认见闻得波动废料与随机今夜增益"
	_station_guide_label.tooltip_text = "探查可看同伴日常插图，确认见闻得波动废料与随机今夜增益"
	_station_guide_label.add_theme_font_size_override("font_size", 11)
	_station_guide_label.add_theme_color_override("font_color", UkiyoThemePack.INK_MID)
	root_box.add_child(_station_guide_label)

	_set_feedback_raw("点选同伴卡底部工位即可派遣（不消耗 AP）；点后保持展开可连派，Esc 收起派遣条。", true)


func _apply_panel_style() -> void:
	if _panel == null:
		return
	if UkiyoThemePack.get_texture("washi") != null:
		UkiyoThemePack.apply_washi_panel(
			_panel,
			Vector4(DISPATCH_SAFE_LEFT, DISPATCH_SAFE_TOP, DISPATCH_SAFE_RIGHT, DISPATCH_SAFE_BOTTOM),
			UkiyoThemePack.WASHI_SAFE_MARGIN
		)
		_panel.set_meta("ukiyoe_modal_kind", "dispatch")
		_uses_paper_style = true
	else:
		var fallback: StyleBoxFlat = StyleBoxFlat.new()
		fallback.bg_color = UkiyoThemePack.PAPER_BG_COLOR
		fallback.border_color = COLOR_PANEL_BORDER
		fallback.set_border_width_all(1)
		fallback.set_corner_radius_all(6)
		fallback.content_margin_left = 10.0
		fallback.content_margin_right = 10.0
		fallback.content_margin_top = 6.0
		fallback.content_margin_bottom = 6.0
		_panel.add_theme_stylebox_override("panel", fallback)
		_uses_paper_style = false


func has_paper_style() -> bool:
	return _uses_paper_style


static func _make_box_style(bg: Color, border: Color, radius: int, margin: float) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6
	sb.content_margin_bottom = margin * 0.6
	return sb


func _make_flat_button(bg: Color, border: Color, text_col: Color, font_size: int) -> Button:
	var btn: Button = Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	var states: Dictionary = {
		"normal": bg,
		"hover": bg.lightened(0.12),
		"pressed": bg.darkened(0.15),
		"disabled": Color(0.16, 0.16, 0.18, 0.72),
		"focus": bg,
	}
	for state_name: String in states:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = states[state_name] as Color
		sb.border_color = border if state_name != "disabled" else Color(0.32, 0.32, 0.34, 0.55)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 4.0
		sb.content_margin_right = 4.0
		sb.content_margin_top = 2.0
		sb.content_margin_bottom = 2.0
		btn.add_theme_stylebox_override(state_name, sb)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_focus_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color(0.62, 0.62, 0.64, 0.86))
	return btn


func _make_station_button(crew_id: StringName, station_id: StringName) -> Button:
	var btn: Button = _make_flat_button(Color(0.17, 0.25, 0.31, 0.98), Color(0.52, 0.60, 0.64, 0.86), COLOR_TEXT_MAIN, 11 if _narrow else 10)
	btn.name = "DispatchStation_%s_%s" % [String(crew_id), String(station_id)]
	btn.clip_text = true
	btn.pressed.connect(_on_station_pressed.bind(crew_id, station_id))
	return btn


# —— 开合 ——


func open_panel() -> bool:
	if _dispatch == null or _crew_system == null:
		return false
	if _crew_system.get_companion_count() <= 0:
		return false
	_ensure_built()
	if _open:
		refresh()
		return true
	_open = true
	visible = true
	_roster_signature = ""
	_set_feedback_raw("点选同伴卡底部工位即可派遣（不消耗 AP）；点后保持展开可连派，Esc 收起派遣条。", true)
	refresh()
	_layout_panel()
	panel_opened.emit()
	return true


func close_panel() -> void:
	if not _open and not visible:
		return
	_open = false
	visible = false
	panel_closed.emit()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
			close_panel()
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()


func _on_blocker_gui_input(event: InputEvent) -> void:
	if visible and (event is InputEventMouseButton or event is InputEventMouseMotion):
		_blocker.accept_event()


func _on_panel_gui_input(event: InputEvent) -> void:
	if visible and (event is InputEventMouseButton or event is InputEventMouseMotion):
		_panel.accept_event()


func _on_station_pressed(crew_id: StringName, station_id: StringName) -> void:
	if not _open or _dispatch == null:
		return
	if not _dispatch.can_dispatch(crew_id, station_id):
		return
	_last_clicked = crew_id
	dispatch_requested.emit(crew_id, station_id)


# —— 刷新 ——


func _compute_narrow() -> bool:
	if not is_inside_tree():
		return _narrow
	return get_viewport_rect().size.x < NARROW_VIEWPORT_WIDTH


func refresh(auto_advance: bool = false) -> void:
	if not _built or _dispatch == null or _crew_system == null:
		return
	var narrow_now: bool = _compute_narrow()
	if narrow_now != _narrow:
		_narrow = narrow_now
		_roster_signature = ""
	var companions: Array[CrewSystem.CompanionState] = _crew_system.get_companions()
	var sig_parts: PackedStringArray = PackedStringArray()
	for comp: CrewSystem.CompanionState in companions:
		sig_parts.append(String(comp.card_id))
	sig_parts.append("narrow" if _narrow else "wide")
	sig_parts.append("wb" if _whitebox_mode else "art")
	var sig: String = "|".join(sig_parts)
	if sig != _roster_signature:
		_rebuild_cards(companions)
		_roster_signature = sig
	_update_header()
	_update_card_visuals()
	refresh_probe_hint()
	_update_feedback_label()
	_layout_panel()
	# 卡片文本自动换行在首帧布局前按零宽度估算最小高度，等容器完成排序后再收紧/重算一次面板高度。
	if is_inside_tree():
		call_deferred("_layout_panel")
	if auto_advance:
		_scroll_to_first_available(companions)


func _clear_cards() -> void:
	for key: Variant in _cards.keys():
		var entry: Dictionary = _cards[key] as Dictionary
		var card: Control = entry.get("card", null) as Control
		if card != null and is_instance_valid(card):
			if card.get_parent() == _cards_row:
				_cards_row.remove_child(card)
			card.queue_free()
	_cards.clear()


func _rebuild_cards(companions: Array[CrewSystem.CompanionState]) -> void:
	if _cards_row == null:
		return
	_clear_cards()
	var card_w: float = CARD_WIDTH_NARROW if _narrow else CARD_WIDTH_WIDE
	for comp: CrewSystem.CompanionState in companions:
		var entry: Dictionary = _build_card(comp, card_w)
		_cards[comp.card_id] = entry
		_cards_row.add_child(entry.card as Control)
	_cards_scroll.custom_minimum_size = Vector2(220.0, CARD_HEIGHT + 14.0)


func _build_card(comp: CrewSystem.CompanionState, card_w: float) -> Dictionary:
	var card: PanelContainer = PanelContainer.new()
	card.name = "DispatchCard_%s" % String(comp.card_id)
	card.custom_minimum_size = Vector2(card_w, CARD_HEIGHT)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", _make_box_style(COLOR_CARD_BG, Color(0.48, 0.37, 0.24, 0.88), 5, 4.0))

	var box: VBoxContainer = VBoxContainer.new()
	box.name = "CardBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)

	var top: HBoxContainer = HBoxContainer.new()
	top.name = "CardTop"
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	box.add_child(top)

	var portrait_size: float = 34.0 if _narrow else 38.0
	var portrait_holder: PanelContainer = PanelContainer.new()
	portrait_holder.name = "Portrait_%s" % String(comp.card_id)
	portrait_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_holder.custom_minimum_size = Vector2(portrait_size, portrait_size)
	portrait_holder.add_theme_stylebox_override("panel", _make_box_style(Color(0.91, 0.91, 0.88, 1.0), Color(0.55, 0.52, 0.44, 0.85), 4, 1.0))
	top.add_child(portrait_holder)

	var portrait: TextureRect = TextureRect.new()
	portrait.name = "PortraitTex_%s" % String(comp.card_id)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture = _resolve_portrait_texture(comp)
	portrait_holder.add_child(portrait)

	var portrait_letter: Label = Label.new()
	portrait_letter.name = "PortraitLetter_%s" % String(comp.card_id)
	portrait_letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_letter.text = comp.display_name.substr(0, 1) if comp.display_name != "" else String(comp.card_id).substr(0, 1)
	portrait_letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait_letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	portrait_letter.add_theme_font_size_override("font_size", 16)
	portrait_letter.add_theme_color_override("font_color", Color(0.10, 0.10, 0.12, 1.0))
	portrait_holder.add_child(portrait_letter)

	var info_box: VBoxContainer = VBoxContainer.new()
	info_box.name = "CardInfo"
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 1)
	top.add_child(info_box)

	var name_label: Label = Label.new()
	name_label.name = "CardName_%s" % String(comp.card_id)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.text = comp.display_name
	name_label.clip_text = true
	name_label.tooltip_text = comp.display_name
	var is_long_name: bool = comp.display_name.length() >= 7
	name_label.add_theme_font_size_override("font_size", 10 if (_narrow or is_long_name) else 12)
	name_label.add_theme_color_override("font_color", UkiyoThemePack.INK_DARK)
	info_box.add_child(name_label)

	var fit_badge: Label = Label.new()
	fit_badge.name = "FitBadge_%s" % String(comp.card_id)
	fit_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fit_badge.text = "普通"
	fit_badge.clip_text = true
	fit_badge.autowrap_mode = TextServer.AUTOWRAP_OFF
	fit_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fit_badge.add_theme_font_size_override("font_size", 10)
	fit_badge.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	# 独立整行放在头像/姓名行下方：窄屏卡片也能完整显示「契合·捞/探」而不裁切换行。
	box.add_child(fit_badge)

	var preview_label: Label = Label.new()
	preview_label.name = "Preview_%s" % String(comp.card_id)
	preview_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_label.add_theme_font_size_override("font_size", 9 if _narrow else 10)
	preview_label.add_theme_color_override("font_color", UkiyoThemePack.INK_MID)
	preview_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(preview_label)

	var record_label: Label = Label.new()
	record_label.name = "Record_%s" % String(comp.card_id)
	record_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	record_label.clip_text = true
	record_label.add_theme_font_size_override("font_size", 10)
	record_label.add_theme_color_override("font_color", UkiyoThemePack.CINNABAR_ACCENT)
	record_label.visible = false
	box.add_child(record_label)

	var st_row: HBoxContainer = HBoxContainer.new()
	st_row.name = "StationRow_%s" % String(comp.card_id)
	st_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st_row.add_theme_constant_override("separation", 2)
	box.add_child(st_row)

	var buttons: Dictionary = {}
	for st: Dictionary in _dispatch.get_stations():
		var sid: StringName = StringName(str(st.get("id", "")))
		var btn: Button = _make_station_button(comp.card_id, sid)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(24.0, 24.0)
		st_row.add_child(btn)
		buttons[sid] = btn

	return {
		"card": card,
		"portrait": portrait,
		"portrait_letter": portrait_letter,
		"portrait_holder": portrait_holder,
		"portrait_tex": portrait.texture,
		"name_label": name_label,
		"fit_badge": fit_badge,
		"preview_label": preview_label,
		"record_label": record_label,
		"buttons": buttons,
		"fit_highlight": {},
		"dispatched": false,
	}


func _update_header() -> void:
	if _dispatch == null:
		return
	var limit: int = _dispatch.get_slot_limit()
	var remaining: int = _dispatch.get_remaining_slots()
	if _summary_label != null:
		var suffix: String = "（名额已用完，可查看今日执勤记录）" if remaining <= 0 else ""
		if _narrow:
			_summary_label.text = "第 %d 天 · 名额 %d/%d%s" % [_dispatch.get_day(), remaining, limit, suffix]
		else:
			_summary_label.text = "第 %d 天 · 今日剩余名额 %d/%d · 不消耗行动点 · 每人每日 1 次 / 三工位各 1 次%s" % [
				_dispatch.get_day(), remaining, limit, suffix
			]
	if _title_label != null:
		_title_label.text = "白昼派遣" if _narrow else "白昼船员派遣"


func _update_card_visuals() -> void:
	if _dispatch == null or _crew_system == null:
		return
	for id_var: Variant in _cards.keys():
		var crew_id: StringName = id_var as StringName
		var entry: Dictionary = _cards[id_var] as Dictionary
		var comp: CrewSystem.CompanionState = _crew_system.get_companion(crew_id)
		var card: PanelContainer = entry.get("card", null) as PanelContainer
		if comp == null or card == null or not is_instance_valid(card):
			continue
		var dispatched: bool = _dispatch.is_dispatched(crew_id)
		entry["dispatched"] = dispatched
		var badge: Label = entry.get("fit_badge", null) as Label
		var name_label: Label = entry.get("name_label", null) as Label
		var portrait: TextureRect = entry.get("portrait", null) as TextureRect
		var letter: Label = entry.get("portrait_letter", null) as Label
		var preview_label: Label = entry.get("preview_label", null) as Label
		var record_label: Label = entry.get("record_label", null) as Label
		var tex: Texture2D = entry.get("portrait_tex", null) as Texture2D
		var use_art: bool = tex != null and not _whitebox_mode
		if portrait != null:
			portrait.texture = tex
			portrait.visible = use_art
			portrait.modulate = COLOR_DISPATCH_GRAY if dispatched else Color(1.0, 1.0, 1.0, 1.0)
		if letter != null:
			letter.visible = not use_art
			letter.modulate = COLOR_DISPATCH_GRAY if dispatched else Color(1.0, 1.0, 1.0, 1.0)
		if name_label != null:
			name_label.add_theme_color_override("font_color", UkiyoThemePack.INK_MID if dispatched else UkiyoThemePack.INK_DARK)
		var fit_badge_text: String = _format_fit_badge_for(crew_id)
		if badge != null:
			if dispatched:
				badge.text = "已执勤"
				badge.add_theme_color_override("font_color", UkiyoThemePack.INK_MID)
			else:
				badge.text = fit_badge_text
				if fit_badge_text == "普通":
					badge.add_theme_color_override("font_color", UkiyoThemePack.INK_MID)
				elif _all_fits_high(crew_id):
					badge.add_theme_color_override("font_color", Color("8A4F0E"))
				else:
					badge.add_theme_color_override("font_color", Color("245F59"))
		if preview_label != null:
			var lines: PackedStringArray = _dispatch.get_card_reward_lines(crew_id)
			preview_label.text = " · ".join(lines)
			preview_label.add_theme_color_override("font_color", Color(0.46, 0.40, 0.34, 1.0) if dispatched else UkiyoThemePack.INK_MID)
		if record_label != null:
			var assignment: Dictionary = _dispatch.get_assignment_for(crew_id)
			record_label.visible = dispatched and not assignment.is_empty()
			record_label.text = ("今日：" + _dispatch.describe_assignment_short(assignment)) if not assignment.is_empty() else ""
		card.add_theme_stylebox_override("panel", _make_box_style(
			COLOR_CARD_BG_DISPATCHED if dispatched else COLOR_CARD_BG,
			Color(0.42, 0.36, 0.28, 0.85) if dispatched else Color(0.50, 0.39, 0.25, 0.90), 5, 4.0))
		card.tooltip_text = "%s · 契合工位：%s" % [comp.display_name, _describe_fit_stations(crew_id)]
		var buttons: Dictionary = entry.get("buttons", {}) as Dictionary
		var highlight_map: Dictionary = {}
		for sid_var: Variant in buttons.keys():
			var sid: StringName = sid_var as StringName
			var btn: Button = buttons[sid_var] as Button
			if btn == null or not is_instance_valid(btn):
				continue
			var st_cfg: Dictionary = _dispatch.get_station_config(sid)
			var preview: Dictionary = _dispatch.get_station_preview(crew_id, sid)
			btn.text = str(st_cfg.get("short_name", str(sid))) if _narrow else str(STATION_WIDE_LABELS.get(sid, st_cfg.get("name", str(sid))))
			btn.disabled = not bool(preview.get("ok", false))
			var fit_tier: int = int(preview.get("fit_tier", 0))
			var highlighted: bool = fit_tier >= 2 and not btn.disabled
			highlight_map[sid] = highlighted
			_apply_station_button_style(btn, highlighted, fit_tier)
			var block_text: String = str(preview.get("block_text", ""))
			var footer: String = ("不可用：%s" % block_text) if block_text != "" else "点击即结算（不消耗 AP）"
			if highlighted:
				footer = "[重点] 契合工位 · 点击即结算（不消耗 AP）"
			btn.tooltip_text = "%s\n收益：%s\n契合：%s（%d 分）\n%s" % [
				str(preview.get("station_name", str(sid))),
				str(preview.get("reward_text", "")),
				str(preview.get("fit_label", "普通")),
				int(preview.get("fit_score", 0)),
				footer,
			]
			if sid == CrewDispatchSystem.STATION_INVESTIGATION:
				var probe_tip: String = "探查可看同伴日常插图，确认见闻得波动废料与随机今夜增益"
				if _has_probe_candidates(crew_id):
					probe_tip += "\n今日有可探查的见闻"
				if _is_duo_pity_ready_for(crew_id):
					probe_tip += "\n双人探查保底已就绪：本次必出双人异闻与战术二选一"
				btn.tooltip_text += "\n" + probe_tip
		entry["fit_highlight"] = highlight_map


func has_probe_candidates_for(crew_id: StringName) -> bool:
	return _has_probe_candidates(crew_id)


func _has_probe_candidates(crew_id: StringName) -> bool:
	if _dispatch == null or _crew_system == null or crew_id == &"":
		return false
	var es: EventSystem = _dispatch.get("_event_system") as EventSystem
	if es == null:
		return false
	var ctx: Dictionary = {}
	if _dispatch.context_provider.is_valid():
		var provided: Variant = _dispatch.context_provider.call()
		if provided is Dictionary:
			ctx = (provided as Dictionary).duplicate(true)
	ctx["day"] = _dispatch.get_day()
	ctx["crew_id"] = String(crew_id)
	ctx["fit_tier"] = _dispatch.get_fit_tier(crew_id, CrewDispatchSystem.STATION_INVESTIGATION)
	ctx["fit_score"] = _dispatch.get_fit_score(crew_id, CrewDispatchSystem.STATION_INVESTIGATION)
	return not es.get_dispatch_candidates(crew_id, ctx).is_empty()


func has_any_probe_candidates() -> bool:
	if _crew_system == null:
		return false
	for comp: CrewSystem.CompanionState in _crew_system.get_companions():
		if _has_probe_candidates(comp.card_id):
			return true
	return false


func _is_duo_pity_ready_for(crew_id: StringName) -> bool:
	if _dispatch == null or _crew_system == null or crew_id == &"":
		return false
	if not _dispatch.is_duo_pity_ready():
		return false
	var es: EventSystem = _dispatch.get("_event_system") as EventSystem
	if es == null or not es.has_method("has_duo_dispatch_candidates"):
		return false
	var ctx: Dictionary = {}
	if _dispatch.context_provider.is_valid():
		var provided: Variant = _dispatch.context_provider.call()
		if provided is Dictionary:
			ctx = (provided as Dictionary).duplicate(true)
	ctx["day"] = _dispatch.get_day()
	ctx["crew_id"] = String(crew_id)
	return es.has_duo_dispatch_candidates(crew_id, ctx)


func has_any_duo_pity_ready() -> bool:
	if _dispatch == null or _crew_system == null or not _dispatch.is_duo_pity_ready():
		return false
	for comp: CrewSystem.CompanionState in _crew_system.get_companions():
		if _is_duo_pity_ready_for(comp.card_id):
			return true
	return false


func refresh_probe_hint() -> void:
	if _station_guide_label == null:
		return
	_station_guide_label.text = "探查工位说明：探查可看同伴日常插图，确认见闻得波动废料与随机今夜增益"
	if has_any_duo_pity_ready():
		_station_guide_label.text += " · 双人探查保底已就绪"
	elif has_any_probe_candidates():
		_station_guide_label.text += " · 今日有可探查的见闻"


func get_station_guide_text() -> String:
	return _station_guide_label.text if _station_guide_label != null else ""


## 纯格式化：pairs 为按工位顺序排列的 [short_name, full_name, fit_tier]；空数组返回「普通」。
## 单一契合 → 契合·打捞 / 契合·奉纳 / 契合·探查；全为高度契合 → 高契·打捞 等；
## 多工位契合 → 契合·捞/探、契合·捞/奉 / 高契·捞/探 等紧凑写法。
static func format_fit_badge(pairs: Array) -> String:
	if pairs.is_empty():
		return "普通"
	var all_high: bool = true
	for pair_var: Variant in pairs:
		var pair: Array = pair_var as Array
		if int(pair[2]) < 3:
			all_high = false
			break
	var prefix: String = "高契" if all_high else "契合"
	if pairs.size() == 1:
		var only: Array = pairs[0] as Array
		return "%s·%s" % [prefix, str(only[1])]
	var shorts: PackedStringArray = PackedStringArray()
	for pair_var: Variant in pairs:
		var pair: Array = pair_var as Array
		shorts.append(str(pair[0]))
	return "%s·%s" % [prefix, "/".join(shorts)]


func _fit_pairs_for(crew_id: StringName) -> Array:
	var pairs: Array = []
	if _dispatch == null:
		return pairs
	for sid: StringName in _dispatch.get_station_ids():
		var tier: int = _dispatch.get_fit_tier(crew_id, sid)
		if tier < 2:
			continue
		var st_cfg: Dictionary = _dispatch.get_station_config(sid)
		var full_name: String = str(STATION_WIDE_LABELS.get(sid, st_cfg.get("name", str(sid))))
		var short_name: String = str(st_cfg.get("short_name", full_name.substr(0, 1)))
		pairs.append([short_name, full_name, tier])
	return pairs


func _format_fit_badge_for(crew_id: StringName) -> String:
	return format_fit_badge(_fit_pairs_for(crew_id))


func _all_fits_high(crew_id: StringName) -> bool:
	var pairs: Array = _fit_pairs_for(crew_id)
	if pairs.is_empty():
		return false
	for pair_var: Variant in pairs:
		if int((pair_var as Array)[2]) < 3:
			return false
	return true


func _describe_fit_stations(crew_id: StringName) -> String:
	if _dispatch == null:
		return "无"
	var parts: PackedStringArray = PackedStringArray()
	for sid: StringName in _dispatch.get_station_ids():
		var tier: int = _dispatch.get_fit_tier(crew_id, sid)
		if tier < 2:
			continue
		var st_cfg: Dictionary = _dispatch.get_station_config(sid)
		var full_name: String = str(STATION_WIDE_LABELS.get(sid, st_cfg.get("name", str(sid))))
		parts.append("%s（%s）" % [full_name, _dispatch.fit_tier_label(tier)])
	return "无明显契合工位" if parts.is_empty() else "、".join(parts)


func _apply_station_button_style(btn: Button, highlighted: bool, tier: int) -> void:
	var bg: Color = STATION_BASE_BG
	var border: Color = STATION_BASE_BORDER
	var text_col: Color = COLOR_TEXT_MAIN
	var border_w: int = 1
	if highlighted:
		border_w = 2
		if tier >= 3:
			bg = FIT_HIGHLIGHT_HIGH_BG
			border = FIT_HIGHLIGHT_HIGH_BORDER
			text_col = FIT_HIGHLIGHT_HIGH_TEXT
		else:
			bg = FIT_HIGHLIGHT_MID_BG
			border = FIT_HIGHLIGHT_MID_BORDER
			text_col = FIT_HIGHLIGHT_MID_TEXT
	var states: Dictionary = {
		"normal": bg,
		"hover": bg.lightened(0.12),
		"pressed": bg.darkened(0.15),
		"focus": bg,
	}
	for state_name: String in states:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = states[state_name] as Color
		sb.border_color = border
		sb.set_border_width_all(border_w)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 4.0
		sb.content_margin_right = 4.0
		sb.content_margin_top = 2.0
		sb.content_margin_bottom = 2.0
		btn.add_theme_stylebox_override(state_name, sb)
	var disabled_sb: StyleBoxFlat = StyleBoxFlat.new()
	disabled_sb.bg_color = Color(0.16, 0.16, 0.18, 0.72)
	disabled_sb.border_color = Color(0.32, 0.32, 0.34, 0.55)
	disabled_sb.set_border_width_all(1)
	disabled_sb.set_corner_radius_all(4)
	disabled_sb.content_margin_left = 4.0
	disabled_sb.content_margin_right = 4.0
	disabled_sb.content_margin_top = 2.0
	disabled_sb.content_margin_bottom = 2.0
	btn.add_theme_stylebox_override("disabled", disabled_sb)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_focus_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color(0.62, 0.62, 0.64, 0.86))


func _best_station_for(crew_id: StringName) -> StringName:
	var best_sid: StringName = &""
	var best_score: int = -1
	for sid: StringName in _dispatch.get_station_ids():
		var score: int = _dispatch.get_fit_score(crew_id, sid)
		if score > best_score:
			best_score = score
			best_sid = sid
	return best_sid


func _layout_panel() -> void:
	if _panel == null or not is_inside_tree():
		return
	var min_sz: Vector2 = _panel.get_combined_minimum_size()
	var vp: Vector2 = get_viewport_rect().size
	var max_h: float = maxf(vp.y - 44.0 - 90.0, 140.0)
	var target_h: float = minf(min_sz.y, max_h)
	_panel.offset_left = PANEL_SIDE_MARGIN
	_panel.offset_right = -PANEL_SIDE_MARGIN
	_panel.offset_bottom = PANEL_BOTTOM_OFFSET
	_panel.offset_top = PANEL_BOTTOM_OFFSET - target_h


func _scroll_to_first_available(companions: Array[CrewSystem.CompanionState]) -> void:
	if _dispatch == null or _cards_scroll == null:
		return
	for comp: CrewSystem.CompanionState in companions:
		if _dispatch.is_dispatched(comp.card_id):
			continue
		var entry: Dictionary = _cards.get(comp.card_id, {}) as Dictionary
		var card: Control = entry.get("card", null) as Control
		if card != null and is_instance_valid(card):
			_cards_scroll.ensure_control_visible(card)
		return


func _update_feedback_label() -> void:
	if _feedback_label == null:
		return
	_feedback_label.text = _feedback_text
	_feedback_label.add_theme_color_override("font_color", Color("256B38") if _feedback_positive else UkiyoThemePack.CINNABAR_ACCENT)


func _set_feedback_raw(text: String, positive: bool) -> void:
	_feedback_text = text
	_feedback_positive = positive
	_update_feedback_label()


func set_feedback(text: String, positive: bool = true) -> void:
	_set_feedback_raw(text, positive)


func _resolve_portrait_texture(comp: CrewSystem.CompanionState) -> Texture2D:
	if _art_library == null or comp == null:
		return null
	var art_key: String = str(comp.card.get("art_key", "")).strip_edges()
	if art_key == "":
		return null
	var prefix: String = str(comp.card.get("form_art_key", ""))
	if prefix != "" and _art_library.has_entry(prefix + "_idle"):
		return _art_library.get_texture(prefix + "_idle")
	var idle_key: String = "%s_idle" % art_key
	if _art_library.has_entry(idle_key):
		return _art_library.get_texture(idle_key)
	if _art_library.has_entry(art_key):
		return _art_library.get_texture(art_key)
	return null


# —— 只读查询（自检 / HUD 用） ——


func get_card_count() -> int:
	return _cards.size()


func has_card(card_id: StringName) -> bool:
	return _cards.has(card_id)


func get_card_node(card_id: StringName) -> Control:
	if not _cards.has(card_id):
		return null
	return (_cards[card_id] as Dictionary).get("card", null) as Control


func is_card_visual_dispatched(card_id: StringName) -> bool:
	if not _cards.has(card_id):
		return false
	return bool((_cards[card_id] as Dictionary).get("dispatched", false))


func get_card_fit_badge_text(card_id: StringName) -> String:
	if not _cards.has(card_id):
		return ""
	var badge: Label = (_cards[card_id] as Dictionary).get("fit_badge", null) as Label
	return badge.text if badge != null else ""


func get_card_fit_badge_node(card_id: StringName) -> Label:
	if not _cards.has(card_id):
		return null
	return (_cards[card_id] as Dictionary).get("fit_badge", null) as Label


func get_card_record_text(card_id: StringName) -> String:
	if not _cards.has(card_id):
		return ""
	var entry: Dictionary = _cards[card_id] as Dictionary
	var record_label: Label = entry.get("record_label", null) as Label
	if record_label == null or not record_label.visible:
		return ""
	return record_label.text


func get_card_preview_text(card_id: StringName) -> String:
	if not _cards.has(card_id):
		return ""
	var preview_label: Label = (_cards[card_id] as Dictionary).get("preview_label", null) as Label
	return preview_label.text if preview_label != null else ""


func is_card_portrait_whitebox(card_id: StringName) -> bool:
	if not _cards.has(card_id):
		return false
	var entry: Dictionary = _cards[card_id] as Dictionary
	var portrait: TextureRect = entry.get("portrait", null) as TextureRect
	var letter: Label = entry.get("portrait_letter", null) as Label
	return portrait != null and letter != null and (not portrait.visible) and letter.visible


func get_card_text(card_id: StringName) -> String:
	if not _cards.has(card_id):
		return ""
	var entry: Dictionary = _cards[card_id] as Dictionary
	var parts: PackedStringArray = PackedStringArray()
	var name_label: Label = entry.get("name_label", null) as Label
	if name_label != null:
		parts.append(name_label.text)
	parts.append(get_card_fit_badge_text(card_id))
	parts.append(get_card_preview_text(card_id))
	var rec: String = get_card_record_text(card_id)
	if rec != "":
		parts.append(rec)
	return " ".join(parts)


func get_station_button(crew_id: StringName, station_id: StringName) -> Button:
	if not _cards.has(crew_id):
		return null
	var buttons: Dictionary = (_cards[crew_id] as Dictionary).get("buttons", {}) as Dictionary
	return buttons.get(station_id, null) as Button


func get_station_button_text(crew_id: StringName, station_id: StringName) -> String:
	var btn: Button = get_station_button(crew_id, station_id)
	return btn.text if btn != null else ""


func get_station_button_tooltip(crew_id: StringName, station_id: StringName) -> String:
	var btn: Button = get_station_button(crew_id, station_id)
	return btn.tooltip_text if btn != null else ""


func is_station_button_disabled(crew_id: StringName, station_id: StringName) -> bool:
	var btn: Button = get_station_button(crew_id, station_id)
	return btn.disabled if btn != null else true


func is_station_button_fit_highlighted(crew_id: StringName, station_id: StringName) -> bool:
	if not _cards.has(crew_id):
		return false
	var hl: Dictionary = (_cards[crew_id] as Dictionary).get("fit_highlight", {}) as Dictionary
	return bool(hl.get(station_id, false))


func get_selected_crew_id() -> StringName:
	return _last_clicked


func get_summary_text() -> String:
	return _summary_label.text if _summary_label != null else ""


func get_feedback_text() -> String:
	return _feedback_text


func is_feedback_positive() -> bool:
	return _feedback_positive


func get_panel_rect() -> Rect2:
	if _panel == null:
		return Rect2()
	return _panel.get_global_rect()


func get_blocker() -> ColorRect:
	return _blocker


func get_panel_node() -> PanelContainer:
	return _panel