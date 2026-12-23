extends Control
## 顶栏「? 图解」一页式玩法速查弹窗（复用游戏内现有贴图/图标，不新增外部美术）。
## 全屏拦截底层点击；Esc 或关闭按钮关闭；开合状态由 HUD 广播给 is_world_hover_blocked() 单一真源。

signal guide_toggled(open: bool)

const PANEL_WIDTH: float = 1040.0
const PANEL_HEIGHT: float = 604.0

var _backdrop: ColorRect = null
var _panel: PanelContainer = null
var _close_button: Button = null
var _icons: Dictionary = {}
var _built: bool = false


func _ready() -> void:
	name = "GameplayGuideOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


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
	visible = true
	guide_toggled.emit(true)


func _fit_panel_to_viewport() -> void:
	if _panel == null:
		return
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	_panel.custom_minimum_size = Vector2(
		minf(PANEL_WIDTH, maxf(vp_size.x - 24.0, 320.0)),
		minf(PANEL_HEIGHT, maxf(vp_size.y - 24.0, 240.0)))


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


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "GuideBackdrop"
	_backdrop.color = Color(0.02, 0.03, 0.05, 0.78)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.name = "GuideCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "GameplayGuidePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.075, 0.105, 0.985)
	sb.border_color = Color(0.80, 0.68, 0.44, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)

	var root := VBoxContainer.new()
	root.name = "GuideRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 10)
	_panel.add_child(root)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)
	var title := Label.new()
	title.name = "GuideTitle"
	title.text = "玩法图解 · 一页速查"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("e6cf96"))
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)
	_close_button = Button.new()
	_close_button.name = "GameplayGuideClose"
	_close_button.text = "关闭 [Esc]"
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.custom_minimum_size = Vector2(108.0, 30.0)
	_close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_close_button.pressed.connect(close_guide)
	header.add_child(_close_button)

	var scroll := ScrollContainer.new()
	scroll.name = "GuideScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(scroll)

	var grid := GridContainer.new()
	grid.name = "GuideGrid"
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)

	grid.add_child(_make_section("hull", "区块 1 · 昼夜与胜负", [
		"白昼（不限时）：安全建造与布局，备齐电源、水泵与船舱结构；准备好后点右上角【进入黑夜】。",
		"黑夜：风浪会制造破洞、破窗与跳闸，靠近危机按住 [E] 抢修/合闸，考验你的船舱与电力布局。",
		"船体值：船体归零即沉船，航行失败。",
		"破洞与破窗超时（基础 25 秒）：超时统一扣 1 点船体（受修饰/闪避影响）并结束该危机。破洞存续期持续注水、生成时有一次小涌浪，超时后漏水点移除；撞窗超时瞬间大灌水，定向破窗生成时已瞬时灌水。",
		"吃水与水位：全船加权水位（真实总水量/总储水格数）达到 75% 并持续 10 秒即倾覆沉没；回落至 75% 以下时倒计时按每秒 1 秒衰减恢复。",
		"胜利：撑过 9 日标准航程即可凯旋；无尽漂流以坚持更久为目标。",
		"同伴登船后，可在白昼派遣打捞、奉纳或探查异闻，不消耗船长 AP；每人每日一次，每日最多派遣三人。",
	]))
	grid.add_child(_make_section("floor", "区块 2 · 船体结构速查", [
		["expand", "扩建：扩大甲板列数，同时解锁更多空余船员席位"],
		["upper", "上层：在现有甲板之上加盖新一层舱室"],
		["floor", "楼板：拆开或补回上下舱之间的楼板，控制垂直通行"],
		["ladder", "梯子：连接上下楼层的垂直通道，供角色攀爬"],
		["partition", "薄墙：隔出水密分舱，限制单侧积水蔓延"],
		["platform", "平台：在舱内架设高架平台供角色站立通行；轻型 1×1 设施可放在平台上"],
		["cantilever", "挑台：船体外缘外挑的悬空甲板，不占室内分舱"],
	]))
	grid.add_child(_make_section("power", "区块 3 · 供电与排水", [
		"基础配电箱：左右 3 格 · 上下 1 层供电，带 2 台设备（开局自带 1 座）。",
		"应急蓄电柜：左右 2 格 · 上下 1 层供电，带 3 台设备，本机跳闸阈值 +12%（每船限 2 座）。",
		"抽水泵必须在青色供电覆盖范围内才能工作；同一分舱已装抽水泵时不可重复安装。",
		"悬停配电箱查看青色供电范围，抽水泵在范围内即可，不必相邻",
		"超载与跳闸：负载超过供电容量会超载/短路；靠近故障设备或配电箱按住 [E] 合闸复位。",
		"远程配电联锁盘：墙挂；在盘前或故障电源处合闸，可让全船同步复电。",
		"选中耗电设施预览时，若目标格无供电覆盖，顶栏会提示：当前无供电覆盖，需先在附近建造配电箱。",
	]))
	grid.add_child(_make_section("pump", "区块 4 · 常用按键", [
		"右上角常驻主按钮【进入黑夜】进入夜间；派遣条展开时首次点击先收起派遣条，不穿透",
		"船员派遣：右下【同伴派遣】开底部派遣条；最多 3 名、三工位各限 1 次、不耗行动点",
		"三工位：打捞 废料+2（契合+3） · 奉纳 20% 得 1 玉（未得废料+1） · 探查 见闻·废料+1",
		"WASD / 方向键：移动；白昼空手左键点击甲板可寻路",
		"滚轮：缩放视角；右键/中键拖拽平移；Home 复位视角",
		"[E]：抢修破洞 / 破窗、合闸复位或舀水；[G]：穿过隙间传送门（同伴自动择路不变）",
		"[Tab]：切换同格抢修/合闸目标（夜间未操纵船只时切换视角）",
		"白昼空手右键：拆除设施（100% 返还废料）；左键点船员头像：切换职责",
		"数字键 1–6：快速选择设施（2=吸水垫、5=抽水泵、6=配电箱）；Ctrl+Z：撤销（派遣条展开时不穿透）",
		"Esc：优先关闭派遣条，再关图解 / 弹窗或取消当前工具，最后打开菜单；F11 或 Alt+Enter：全屏切换",
	]))


func _make_section(icon_key: String, title_text: String, rows: Array) -> PanelContainer:
	var section := PanelContainer.new()
	section.name = "GuideSection_" + icon_key
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.custom_minimum_size = Vector2(280.0, 0.0)
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.11, 0.15, 0.92)
	sb.border_color = Color(0.42, 0.38, 0.30, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	section.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	section.add_child(box)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	var head_icon: Texture2D = _icons.get(icon_key, null) as Texture2D
	if head_icon != null:
		head.add_child(_make_icon_rect(head_icon, 22))
	var title := Label.new()
	title.text = title_text
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("e6cf96"))
	head.add_child(title)
	for row_var: Variant in rows:
		var row_text: String = ""
		var row_icon: Texture2D = null
		if row_var is Array:
			var pair: Array = row_var as Array
			row_icon = _icons.get(str(pair[0]), null) as Texture2D
			row_text = str(pair[1])
		else:
			row_text = str(row_var)
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", 6)
		box.add_child(line)
		if row_icon != null:
			line.add_child(_make_icon_rect(row_icon, 20))
		var label := Label.new()
		label.text = row_text
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color("e8dcc0"))
		line.add_child(label)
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
