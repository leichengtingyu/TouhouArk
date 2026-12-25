extends Control
## 顶栏「? 图解」一页式玩法速查弹窗（浮世绘深杉木安全内框 + 视口严格钳制 + 弹性滚动区 + 精准 1 对 1 图标）。
## 全屏拦截底层点击；Esc 或关闭按钮关闭；开合状态由 HUD 广播给 is_world_hover_blocked() 单一真源。

signal guide_toggled(open: bool)

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
const PANEL_MAX_WIDTH: float = 1140.0
const PANEL_MAX_HEIGHT: float = 656.0
const VIEWPORT_MARGIN_X: float = 28.0
const VIEWPORT_MARGIN_Y: float = 26.0
const GUIDE_MARGIN_LEFT: float = 48.0
const GUIDE_MARGIN_TOP: float = 46.0
const GUIDE_MARGIN_RIGHT: float = 48.0
const GUIDE_MARGIN_BOTTOM: float = 46.0

const BUILD_TOOL_ICON_PATHS: Dictionary = {
	"expand": "res://assets/UI_Pack/build_tools/ui_tool_expand_cabin.png",
	"upper": "res://assets/UI_Pack/build_tools/ui_tool_upper_deck.png",
	"floor": "res://assets/UI_Pack/build_tools/ui_tool_floor_toggle.png",
	"ladder": "res://assets/UI_Pack/build_tools/ui_tool_ladder.png",
	"partition": "res://assets/UI_Pack/build_tools/ui_tool_bulkhead.png",
	"move": "res://assets/UI_Pack/build_tools/ui_tool_move.png",
	"demolish": "res://assets/UI_Pack/build_tools/ui_tool_demolish.png",
}

const WEATHER_ICON_DIR: String = "res://assets/UI_Pack/weather_icons/"
const SAISEN_BOX_ICON_PATH: String = "res://assets/sprites/batch1/saisen_box.png"
const EMERGENCY_CAP_ICON_PATH: String = "res://assets/sprites/blocks/utility/emergency_capacitor.png"
const PUMP_ICON_PATH: String = "res://assets/sprites/batch2/water_pump_on.png"
const INTERLOCK_ICON_PATH: String = "res://assets/sprites/blocks/general/remote_power_interlock_1x1.png"
const PLATFORM_ICON_PATH: String = "res://assets/sprites/batch1/catwalk_platform.png"
const THUNDERSTORM_ICON_PATH: String = "res://assets/sprites/batch3/hud_icon_power.png"
const WINDOW_ALERT_ICON_PATH: String = "res://assets/sprites/batch3/hud_icon_window.png"
const CALM_ICON_PATH: String = "res://assets/sprites/batch3/hud_icon_water.png"
const CREW_ICON_PATH: String = "res://assets/sprites/batch3/hud_icon_crew_stance.png"

const WEATHER_ICON_PREFIX: String = "ui_weather_"


static func _resolve_weather_icon_path(card_id: String) -> String:
	var exact: String = WEATHER_ICON_DIR + WEATHER_ICON_PREFIX + card_id + ".png"
	if ResourceLoader.exists(exact):
		return exact
	var first_tok: String = card_id.get_slice("_", 0)
	var by_prefix: String = WEATHER_ICON_DIR + WEATHER_ICON_PREFIX + first_tok + ".png"
	if first_tok != "" and ResourceLoader.exists(by_prefix):
		return by_prefix
	var dir := DirAccess.open(WEATHER_ICON_DIR)
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.ends_with(".png") and fname.begins_with(WEATHER_ICON_PREFIX):
				if fname.contains(first_tok) or (first_tok == "vortex" and fname.contains("whirlpool")):
					dir.list_dir_end()
					return WEATHER_ICON_DIR + fname
			fname = dir.get_next()
		dir.list_dir_end()
	return WEATHER_ICON_DIR + WEATHER_ICON_PREFIX + "whirlpool.png"


static func _build_weather_guide_items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var w_reg := WeatherCardRegistry.new()
	if not w_reg.load_from_file():
		return items
	for card: Dictionary in w_reg.get_all_cards():
		var cid: String = str(card.get("id", ""))
		items.append({
			"icon": _resolve_weather_icon_path(cid),
			"name": str(card.get("name", cid)),
			"desc": str(card.get("short_tag", "")),
		})
	return items

var _backdrop: ColorRect = null
var _panel: PanelContainer = null
var _close_button: Button = null
var _scroll: ScrollContainer = null
var _section_titles: Array[Label] = []
var _icons: Dictionary = {}
var _built: bool = false


func _ready() -> void:
	name = "GameplayGuideOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_as_relative = true
	z_index = 105
	visible = false
	resized.connect(_fit_panel_to_viewport)


func setup(icons: Dictionary) -> void:
	_icons = icons.duplicate()
	if _built:
		return
	_built = true
	_build_ui()


func open_guide() -> void:
	if not _built:
		setup(_icons)
	_fit_panel_to_viewport()
	if _scroll != null:
		_scroll.scroll_vertical = 0
	visible = true
	call_deferred("_fit_panel_to_viewport")
	guide_toggled.emit(true)


func _fit_panel_to_viewport() -> void:
	if _panel == null:
		return
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1280.0, 720.0)
	var target_w: float = minf(PANEL_MAX_WIDTH, maxf(vp_size.x - VIEWPORT_MARGIN_X * 2.0, 320.0))
	var target_h: float = minf(PANEL_MAX_HEIGHT, maxf(vp_size.y - VIEWPORT_MARGIN_Y * 2.0, 260.0))
	var left: float = floorf((vp_size.x - target_w) * 0.5)
	var top: float = floorf((vp_size.y - target_h) * 0.5)
	left = maxf(left, VIEWPORT_MARGIN_X)
	top = maxf(top, VIEWPORT_MARGIN_Y)
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_bottom = 0.0
	_panel.custom_minimum_size = Vector2(target_w, 0.0)
	_panel.position = Vector2(left, top)
	_panel.size = Vector2(target_w, target_h)
	_panel.offset_left = left
	_panel.offset_top = top
	_panel.offset_right = left + target_w
	_panel.offset_bottom = top + target_h
	if _scroll != null:
		var inner_h: float = maxf(80.0, target_h - (GUIDE_MARGIN_TOP + GUIDE_MARGIN_BOTTOM) - 56.0)
		_scroll.custom_minimum_size = Vector2(0.0, inner_h)


func close_guide() -> void:
	if not visible:
		return
	visible = false
	guide_toggled.emit(false)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			close_guide()
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		accept_event()


func get_panel_control() -> Control:
	return _panel


func get_close_button() -> Button:
	return _close_button


func get_section_titles() -> Array[Label]:
	return _section_titles


func _resolve_tex(key_or_path: String) -> Texture2D:
	if BUILD_TOOL_ICON_PATHS.has(key_or_path):
		var tool_tex: Texture2D = UkiyoThemePack.get_texture(str(BUILD_TOOL_ICON_PATHS[key_or_path]))
		if tool_tex != null:
			return tool_tex
	match key_or_path:
		"saisen_box":
			return UkiyoThemePack.get_texture(SAISEN_BOX_ICON_PATH)
		"emergency_capacitor":
			return UkiyoThemePack.get_texture(EMERGENCY_CAP_ICON_PATH)
		"water_pump":
			return UkiyoThemePack.get_texture(PUMP_ICON_PATH)
		"interlock":
			return UkiyoThemePack.get_texture(INTERLOCK_ICON_PATH)
		"platform":
			return UkiyoThemePack.get_texture(PLATFORM_ICON_PATH)
		"thunderstorm":
			return UkiyoThemePack.get_texture(THUNDERSTORM_ICON_PATH)
		"window_alert":
			return UkiyoThemePack.get_texture(WINDOW_ALERT_ICON_PATH)
		"calm":
			return UkiyoThemePack.get_texture(CALM_ICON_PATH)
		"crew":
			return UkiyoThemePack.get_texture(CREW_ICON_PATH)
	var pack_tex: Texture2D = UkiyoThemePack.get_texture(key_or_path)
	if pack_tex != null:
		return pack_tex
	return _icons.get(key_or_path, null) as Texture2D


func _make_section_card_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.137, 0.098, 0.071, 0.95)
	sb.border_color = Color(0.725, 0.569, 0.290, 0.72)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb


func _make_sprite_frame(tex: Texture2D, px: int) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.090, 0.064, 0.046, 0.92)
	sb.border_color = Color(0.62, 0.48, 0.26, 0.62)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(2.0)
	frame.add_theme_stylebox_override("panel", sb)
	frame.add_child(_make_icon_rect(tex, px))
	return frame


func _make_inline_keycap(key_text: String) -> PanelContainer:
	var badge: PanelContainer = UkiyoThemePack.make_keycap_badge(key_text)
	if badge.is_in_group("ukiyoe_keycap"):
		badge.remove_from_group("ukiyoe_keycap")
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return badge


func _make_gold_diamond(size_px: float = 8.0, box_w: float = 16.0) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(box_w, box_w)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rect := ColorRect.new()
	rect.color = UkiyoThemePack.GOLD_TEXT
	rect.size = Vector2(size_px, size_px)
	rect.pivot_offset = Vector2(size_px * 0.5, size_px * 0.5)
	rect.position = Vector2((box_w - size_px) * 0.5, (box_w - size_px) * 0.5)
	rect.rotation_degrees = 45.0
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(rect)
	return holder


func _build_ui() -> void:
	_section_titles.clear()
	_backdrop = ColorRect.new()
	_backdrop.name = "GuideBackdrop"
	_backdrop.color = Color(0.05, 0.035, 0.025, 0.84)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.name = "GameplayGuidePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.clip_contents = true
	UkiyoThemePack.apply_cedar_panel(
		_panel,
		Vector4(GUIDE_MARGIN_LEFT, GUIDE_MARGIN_TOP, GUIDE_MARGIN_RIGHT, GUIDE_MARGIN_BOTTOM),
		UkiyoThemePack.CEDAR_SAFE_MARGIN
	)
	add_child(_panel)

	var root := VBoxContainer.new()
	root.name = "GuideRoot"
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 10)
	_panel.add_child(root)

	var header := HBoxContainer.new()
	header.name = "GuideHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)
	var title := Label.new()
	title.name = "GuideTitle"
	title.text = "玩法图解 · 一页速查"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 22)
	UkiyoThemePack.apply_dark_label(title, UkiyoThemePack.GOLD_TEXT, true)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)
	_close_button = Button.new()
	_close_button.name = "GameplayGuideClose"
	_close_button.text = "关闭"
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.custom_minimum_size = Vector2(102.0, 32.0)
	_close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	UkiyoThemePack.apply_wood_button(_close_button, 14.0, 3.0)
	UkiyoThemePack.attach_keycap(_close_button, "Esc", "right", 6.0)
	_close_button.pressed.connect(close_guide)
	header.add_child(_close_button)

	var header_rule := ColorRect.new()
	header_rule.name = "GuideHeaderRule"
	header_rule.custom_minimum_size = Vector2(0.0, 2.0)
	header_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_rule.color = Color(0.725, 0.569, 0.290, 0.78)
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(header_rule)

	_scroll = ScrollContainer.new()
	_scroll.name = "GuideScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.clip_contents = true
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(_scroll)

	var scroll_body := VBoxContainer.new()
	scroll_body.name = "GuideScrollBody"
	scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll_body.add_theme_constant_override("separation", 12)
	_scroll.add_child(scroll_body)

	var grid := GridContainer.new()
	grid.name = "GuideGrid"
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_body.add_child(grid)

	# 区块 1：6 行全部使用透明底真实图标（零白底方形海况印章混入），外包统一暗木圆角框
	grid.add_child(_make_section("cycle", "区块 1 · 昼夜与胜负", [
		{"icon": "day_ap", "size": 22, "framed": true, "text": "白昼（不限时）：安全建造与布局，备齐电源、水泵与船舱结构；准备好后点右上角【进入黑夜】。"},
		{"icon": "window_alert", "size": 22, "framed": true, "text": "黑夜：风浪会制造破洞、破窗与跳闸，靠近危机按住 E 抢修/合闸，考验船舱与电力布局。"},
		{"icon": "hull_ap", "size": 22, "framed": true, "text": "船体与超时（基础 25 秒）：船体归零即沉船；破洞/破窗超时统一扣 1 点船体并结束该危机。"},
		{"icon": "calm", "size": 22, "framed": true, "text": "吃水与水位：全船加权水位达到 75% 并持续 10 秒即倾覆沉没；回落至 75% 以下时按每秒 1 秒衰减恢复。"},
		{"icon": "scrap", "size": 22, "framed": true, "text": "胜利与资源：撑过 9 日标准航程即可凯旋；无尽漂流以坚持更久为目标。"},
		{"icon": "crew", "size": 22, "framed": true, "text": "同伴派遣：白昼派遣打捞、奉纳或探查异闻，不耗船长 AP；每人每日一次，每日最多三人。"},
	]))

	# 区块 2：7 枚新工具图标一一对应 + 平台/挑台清晰暖金菱形点标
	grid.add_child(_make_section("structure", "区块 2 · 船体结构建造", [
		{"icon": "expand", "size": 24, "text": "扩建：扩大甲板列数，同时解锁更多空余船员席位"},
		{"icon": "upper", "size": 24, "text": "上层：在现有甲板之上加盖新一层舱室"},
		{"icon": "floor", "size": 24, "text": "楼板：拆开或补回上下舱之间的楼板，控制垂直通行"},
		{"icon": "ladder", "size": 24, "text": "梯子：连接上下楼层的垂直通道，供角色攀爬（按 L 快速切换）"},
		{"icon": "partition", "size": 24, "text": "薄墙：隔出水密分舱，限制单侧积水蔓延"},
		{"icon": "move", "size": 24, "text": "搬移：白昼免费挪动已建舱内设施，免去拆毁重做"},
		{"icon": "demolish", "size": 24, "text": "拆除：移除多余设施，100% 全额返还废料"},
		{"diamond": true, "text": "平台 / 挑台：架设舱内高台（可放 1×1 轻型设施）或船体外挑悬空甲板"},
	]))

	# 区块 3：零重复图标、28×28 圆角暗木衬底框精准 1 对 1 对应真实精灵
	grid.add_child(_make_section("power", "区块 3 · 供电与排水", [
		{"icon": "saisen_box", "size": 28, "framed": true, "text": "基础配电箱：左右 3 格 · 上下 1 层供电，带 2 台设备（开局自带 1 座）。"},
		{"icon": "emergency_capacitor", "size": 28, "framed": true, "text": "应急蓄电柜：左右 2 格 · 上下 1 层供电，带 3 台设备，跳闸阈值 +12%（每船限 2 座）。"},
		{"icon": "water_pump", "size": 28, "framed": true, "text": "抽水泵：须在青色供电覆盖范围内方可运行；同一分舱已装抽水泵时不可重复安装。悬停配电箱即可查看覆盖范围，不必紧贴相邻。"},
		{"icon": "thunderstorm", "size": 28, "framed": true, "text": "超载与跳闸：负载超容会过载短路；靠近故障设备或配电箱按住 E 合闸复位。"},
		{"icon": "interlock", "size": 28, "framed": true, "text": "远程配电联锁盘（墙挂）：在盘前或故障电源处合闸，可让全船同步复电。"},
	]))

	# 区块 4：键帽标示关键按键 + 同步现行派遣数值
	grid.add_child(_make_section("controls", "区块 4 · 常用按键与派遣", [
		{"keycap": "L", "text": "建梯工具；数字键 1–6 快选设施（2=吸水垫、5=抽水泵、6=配电箱）"},
		{"keycap": "E", "text": "抢修破洞 / 破窗、合闸复位或舀水；WASD / 方向键移动，白昼空手左键寻路"},
		{"keycap": "G", "text": "穿过隙间传送门（同伴自动择路不变）；滚轮缩放、右键/中键平移、Home 复位"},
		{"keycap": "Tab", "text": "切换同格抢修/合闸目标（夜间未操纵船只时切换视角）；左键点头像切职责"},
		{"keycap": "Ctrl+Z", "text": "撤销上一步白昼建造；白昼空手右键直接拆除设施（100% 返还废料）"},
		{"keycap": "Esc", "text": "依次关闭派遣条（不穿透）、图解/弹窗或取消工具，最后呼出菜单；F11 / Alt+Enter 全屏"},
		{"diamond": true, "text": "同伴派遣三工位：打捞 废料 5/8 起 · 奉纳 25%/35% 得玉 · 探查 波动废料 + 随机今夜增益（随天数增长）"},
	]))

	scroll_body.add_child(_make_weather_section())
	_fit_panel_to_viewport()


func _make_section_header(title_text: String) -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 6)
	wrap.add_child(head)
	head.add_child(_make_gold_diamond(9.0, 14.0))
	var title := Label.new()
	title.name = "SectionTitle"
	title.text = title_text
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 16)
	UkiyoThemePack.apply_dark_label(title, UkiyoThemePack.GOLD_TEXT, true)
	head.add_child(title)
	_section_titles.append(title)
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.color = Color(0.725, 0.569, 0.290, 0.50)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(rule)
	return wrap


func _make_section(section_key: String, title_text: String, rows: Array) -> PanelContainer:
	var section := PanelContainer.new()
	section.name = "GuideSection_" + section_key
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.custom_minimum_size = Vector2(280.0, 0.0)
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.add_theme_stylebox_override("panel", _make_section_card_style())
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	section.add_child(box)

	box.add_child(_make_section_header(title_text))

	for row_var: Variant in rows:
		var row_text: String = ""
		var row_icon: Texture2D = null
		var icon_px: int = 24
		var framed: bool = false
		var keycap_text: String = ""
		var use_diamond: bool = false
		if row_var is Dictionary:
			var d: Dictionary = row_var as Dictionary
			row_text = str(d.get("text", ""))
			icon_px = int(d.get("size", 24))
			framed = bool(d.get("framed", false))
			if d.has("icon"):
				row_icon = _resolve_tex(str(d["icon"]))
			if d.has("keycap"):
				keycap_text = str(d["keycap"])
			use_diamond = bool(d.get("diamond", false))
		else:
			row_text = str(row_var)

		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", 8)
		box.add_child(line)
		if keycap_text != "":
			line.add_child(_make_inline_keycap(keycap_text))
		elif use_diamond:
			line.add_child(_make_gold_diamond(7.0, 24.0))
		elif row_icon != null:
			if framed:
				line.add_child(_make_sprite_frame(row_icon, icon_px))
			else:
				line.add_child(_make_icon_rect(row_icon, icon_px))
		var label := Label.new()
		label.text = row_text
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		label.add_theme_font_size_override("font_size", 13)
		UkiyoThemePack.apply_dark_label(label, UkiyoThemePack.PAPER_TEXT, false)
		line.add_child(label)
	return section


func _make_weather_section() -> PanelContainer:
	var section := PanelContainer.new()
	section.name = "GuideSection_weather"
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.add_theme_stylebox_override("panel", _make_section_card_style())
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	section.add_child(box)

	box.add_child(_make_section_header("区块 5 · 九大夜间海况印章速览"))

	var wgrid := GridContainer.new()
	wgrid.name = "GuideWeatherGrid"
	wgrid.columns = 3
	wgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wgrid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wgrid.add_theme_constant_override("h_separation", 10)
	wgrid.add_theme_constant_override("v_separation", 8)
	box.add_child(wgrid)

	for item: Dictionary in _build_weather_guide_items():
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.095, 0.068, 0.050, 0.78)
		csb.border_color = Color(0.56, 0.44, 0.24, 0.48)
		csb.set_border_width_all(1)
		csb.set_corner_radius_all(4)
		csb.content_margin_left = 8.0
		csb.content_margin_right = 8.0
		csb.content_margin_top = 6.0
		csb.content_margin_bottom = 6.0
		cell.add_theme_stylebox_override("panel", csb)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		cell.add_child(row)

		var tex: Texture2D = UkiyoThemePack.get_texture(str(item["icon"]))
		if tex != null:
			row.add_child(_make_icon_rect(tex, 28))

		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 2)
		row.add_child(col)

		var name_lbl := Label.new()
		name_lbl.text = str(item["name"])
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override("font_size", 13)
		UkiyoThemePack.apply_dark_label(name_lbl, UkiyoThemePack.GOLD_TEXT, true)
		col.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(item["desc"])
		desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		UkiyoThemePack.apply_dark_label(desc_lbl, UkiyoThemePack.MUTED_SAND, false)
		col.add_child(desc_lbl)

		wgrid.add_child(cell)
	return section


func _make_icon_rect(texture: Texture2D, px: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(float(px), float(px))
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rect
