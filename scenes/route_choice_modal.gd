class_name RouteChoiceModal
extends Control
## 第 24a 棒：白昼航线二选一和纸面板（稳妥航道 / 险道捷径）。
## 仅表现与选择信号，不改写天气或存档；Esc / 取消关闭不改海况。

signal safe_selected
signal risky_selected
signal closed

const PAPER_BG: Color = Color(0.94, 0.90, 0.81, 0.98)
const PAPER_BORDER: Color = Color(0.46, 0.35, 0.22, 0.95)
const CARD_BG: Color = Color(0.97, 0.94, 0.87, 1.0)
const CARD_RISK_BG: Color = Color(0.95, 0.87, 0.76, 1.0)
const INK: Color = Color(0.18, 0.13, 0.09, 1.0)
const INK_SOFT: Color = Color(0.35, 0.28, 0.20, 1.0)
const ACCENT: Color = Color(0.55, 0.18, 0.12, 1.0)

var _backdrop: ColorRect = null
var _panel: PanelContainer = null
var _hint_label: Label = null
var _safe_desc: Label = null
var _safe_button: Button = null
var _risky_title: Label = null
var _risky_desc: Label = null
var _risky_reward: Label = null
var _risky_note: Label = null
var _risky_button: Button = null
var _cancel_button: Button = null
var _locked: bool = false


func _init() -> void:
	name = "RouteChoiceModal"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 110
	visible = false
	_build_ui()


func _make_paper_style(bg: Color, border: Color, margin: int = 18) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb


func _make_label(text: String, size: int, color: Color, wrap: bool = true) -> Label:
	var lb: Label = Label.new()
	lb.text = text
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	if wrap:
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.custom_minimum_size = Vector2(252.0, 0.0)
	return lb


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "RouteBackdrop"
	_backdrop.color = Color(0.04, 0.05, 0.07, 0.62)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.name = "RouteCenter"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "RoutePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _make_paper_style(PAPER_BG, PAPER_BORDER, 18))
	center.add_child(_panel)

	var root_box: VBoxContainer = VBoxContainer.new()
	root_box.name = "RouteRootBox"
	root_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.add_theme_constant_override("separation", 10)
	_panel.add_child(root_box)

	var title: Label = _make_label("今日航线抉择", 26, INK, false)
	title.name = "RouteModalTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.custom_minimum_size = Vector2(576.0, 0.0)
	root_box.add_child(title)

	_hint_label = _make_label("保持稳妥航道不改变今夜海况；选择险道捷径将立刻改写今晚海况，确认后今日不可更改。", 15, INK_SOFT, true)
	_hint_label.name = "RouteModalHint"
	_hint_label.custom_minimum_size = Vector2(576.0, 0.0)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root_box.add_child(_hint_label)

	var cards_row: HBoxContainer = HBoxContainer.new()
	cards_row.name = "RouteCardsRow"
	cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards_row.add_theme_constant_override("separation", 14)
	root_box.add_child(cards_row)

	# 左卡：稳妥航道
	var safe_card: PanelContainer = PanelContainer.new()
	safe_card.name = "SafeRouteCard"
	safe_card.mouse_filter = Control.MOUSE_FILTER_STOP
	safe_card.custom_minimum_size = Vector2(280.0, 0.0)
	safe_card.add_theme_stylebox_override("panel", _make_paper_style(CARD_BG, PAPER_BORDER, 14))
	cards_row.add_child(safe_card)
	var safe_box: VBoxContainer = VBoxContainer.new()
	safe_box.name = "SafeRouteBox"
	safe_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_box.add_theme_constant_override("separation", 8)
	safe_card.add_child(safe_box)
	var safe_title: Label = _make_label("稳妥航道（当前自然海况）", 20, INK, false)
	safe_title.name = "SafeRouteTitle"
	safe_title.custom_minimum_size = Vector2(252.0, 0.0)
	safe_box.add_child(safe_title)
	_safe_desc = _make_label("", 15, INK_SOFT, true)
	_safe_desc.name = "SafeRouteDescription"
	_safe_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	safe_box.add_child(_safe_desc)
	var safe_reward: Label = _make_label("无额外赏格", 15, INK, false)
	safe_reward.name = "SafeRouteReward"
	safe_box.add_child(safe_reward)
	_safe_button = _make_button("保持稳妥航道", "RouteSafeConfirmButton", Color(0.22, 0.34, 0.42, 1.0))
	_safe_button.pressed.connect(_on_safe_pressed)
	safe_box.add_child(_safe_button)

	# 右卡：险道捷径
	var risky_card: PanelContainer = PanelContainer.new()
	risky_card.name = "RiskyRouteCard"
	risky_card.mouse_filter = Control.MOUSE_FILTER_STOP
	risky_card.custom_minimum_size = Vector2(280.0, 0.0)
	risky_card.add_theme_stylebox_override("panel", _make_paper_style(CARD_RISK_BG, Color(0.60, 0.26, 0.16, 0.95), 14))
	cards_row.add_child(risky_card)
	var risky_box: VBoxContainer = VBoxContainer.new()
	risky_box.name = "RiskyRouteBox"
	risky_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	risky_box.add_theme_constant_override("separation", 8)
	risky_card.add_child(risky_box)
	_risky_title = _make_label("险道捷径", 20, ACCENT, false)
	_risky_title.name = "RiskyRouteTitle"
	_risky_title.custom_minimum_size = Vector2(252.0, 0.0)
	risky_box.add_child(_risky_title)
	_risky_desc = _make_label("", 15, INK_SOFT, true)
	_risky_desc.name = "RiskyRouteDescription"
	_risky_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	risky_box.add_child(_risky_desc)
	var reward_head: Label = _make_label("明牌黎明赏格", 14, INK_SOFT, false)
	risky_box.add_child(reward_head)
	_risky_reward = _make_label("", 15, INK, true)
	_risky_reward.name = "RiskyRouteReward"
	risky_box.add_child(_risky_reward)
	_risky_note = _make_label("确认后今日不可更改", 13, ACCENT, true)
	_risky_note.name = "RiskyRouteNote"
	risky_box.add_child(_risky_note)
	_risky_button = _make_button("确认选择险道", "RouteRiskyConfirmButton", Color(0.56, 0.18, 0.12, 1.0))
	_risky_button.pressed.connect(_on_risky_pressed)
	risky_box.add_child(_risky_button)

	_cancel_button = _make_button("取消 (Esc)", "RouteCancelButton", Color(0.30, 0.26, 0.22, 1.0))
	_cancel_button.pressed.connect(_on_cancel_pressed)
	root_box.add_child(_cancel_button)


func _make_button(text: String, node_name: String, bg: Color) -> Button:
	var btn: Button = Button.new()
	btn.name = node_name
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.custom_minimum_size = Vector2(120.0, 30.0)
	var states: Dictionary = {
		"normal": bg,
		"hover": bg.lightened(0.12),
		"pressed": bg.darkened(0.15),
		"disabled": Color(0.45, 0.42, 0.38, 0.75),
		"focus": bg,
	}
	for state_name: String in states:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = states[state_name]
		sb.border_color = Color(0.86, 0.74, 0.50, 0.85) if state_name != "disabled" else Color(0.30, 0.28, 0.25, 0.6)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		btn.add_theme_stylebox_override(state_name, sb)
	return btn


func open_modal(view: Dictionary, locked: bool) -> void:
	_locked = locked
	var safe_name: String = str(view.get("current_weather_name", ""))
	var safe_desc_txt: String = str(view.get("current_weather_description", ""))
	_safe_desc.text = "今晚海况：%s\n%s" % [safe_name, safe_desc_txt] if safe_desc_txt != "" else "今晚海况：%s" % safe_name
	var route_name: String = str(view.get("route_name", ""))
	var w_name: String = str(view.get("weather_name", ""))
	var w_tag: String = str(view.get("weather_short_tag", ""))
	var w_desc: String = str(view.get("weather_description", ""))
	var w_role: String = str(view.get("route_subtitle", ""))
	_risky_title.text = "险道捷径 · %s" % route_name if route_name != "" else "险道捷径"
	var desc_lines: PackedStringArray = PackedStringArray()
	desc_lines.append("目标灾害：%s%s" % [w_name, (" · " + w_tag) if w_tag != "" else ""])
	if w_desc != "":
		desc_lines.append(w_desc)
	if w_role != "":
		desc_lines.append(w_role)
	_risky_desc.text = "\n".join(desc_lines)
	_risky_reward.text = str(view.get("reward_text", ""))
	if locked:
		_risky_button.disabled = true
		_risky_button.text = "今日航线已锁定"
		_risky_note.text = "今日已选择险道捷径，不可撤回或重随"
	else:
		_risky_button.disabled = false
		_risky_button.text = "确认选择险道"
		_risky_note.text = "确认后今日不可更改"
	visible = true
	_backdrop.visible = true


func close_modal() -> void:
	if not visible:
		return
	visible = false


func is_open() -> bool:
	return visible


func is_locked_view() -> bool:
	return _locked


func get_safe_button() -> Button:
	return _safe_button


func get_risky_button() -> Button:
	return _risky_button


func get_cancel_button() -> Button:
	return _cancel_button


func _on_safe_pressed() -> void:
	if _locked:
		close_modal()
		closed.emit()
		return
	close_modal()
	safe_selected.emit()


func _on_risky_pressed() -> void:
	if _locked:
		return
	risky_selected.emit()


func _on_cancel_pressed() -> void:
	close_modal()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_on_cancel_pressed()
