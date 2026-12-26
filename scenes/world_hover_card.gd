extends Control
## 已建造设施/家具的轻量悬停信息卡（纯表现层，零输入拦截）。
## 悬停在船上设备上显示：名称、核心功能、供电/耗电数值与拆除返料说明；所有子节点 MOUSE_FILTER_IGNORE。

const CARD_WIDTH: float = 300.0
const SCREEN_MARGIN: float = 8.0
const FOOTER_TEXT: String = "白天右键拆除可 100% 返还废料"
const PROTECTED_FOOTER_TEXT: String = "关键设施保护：当前不可拆除"
const CANNOT_REMOVE_PREFIX: String = "当前不可拆除：%s"

var _grid: GridModel = null
var _view: GridView = null
var _catalog: Dictionary = {}
var _blocked_provider: Callable = Callable()
## 真实可拆状态提供者（由场景注入 BuildController.get_removal_info_at，与拆除管线同源）。
var _removal_info_provider: Callable = Callable()
var _panel: PanelContainer = null
var _title_label: Label = null
var _body_label: Label = null
var _footer_label: Label = null
var _body_source: String = ""
var _last_cell: Vector2i = Vector2i(-1, -1)
var _last_rect: Rect2 = Rect2()


func setup(grid: GridModel, view: GridView, catalog: Dictionary) -> void:
	if _panel != null:
		return
	_grid = grid
	_view = view
	_catalog = catalog
	name = "WorldHoverCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 60
	_panel = PanelContainer.new()
	_panel.name = "WorldHoverPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(CARD_WIDTH, 0.0)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.075, 0.105, 0.95)
	sb.border_color = Color(0.80, 0.68, 0.44, 0.95)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	_panel.add_child(box)
	_title_label = Label.new()
	_title_label.name = "HoverTitle"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", 15)
	_title_label.add_theme_color_override("font_color", Color("ffe0a0"))
	box.add_child(_title_label)
	_body_label = Label.new()
	_body_label.name = "HoverBody"
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.custom_minimum_size = Vector2(CARD_WIDTH - 20.0, 0.0)
	_body_label.add_theme_font_size_override("font_size", 13)
	_body_label.add_theme_color_override("font_color", Color("e8dcc0"))
	box.add_child(_body_label)
	_footer_label = Label.new()
	_footer_label.name = "HoverFooter"
	_footer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer_label.text = FOOTER_TEXT
	_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer_label.add_theme_font_size_override("font_size", 11)
	_footer_label.add_theme_color_override("font_color", Color("b7c1cf"))
	box.add_child(_footer_label)
	_panel.visible = false
	_force_ignore_mouse(_panel)
	set_process(true)


func _force_ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_force_ignore_mouse(child)


func set_blocked_provider(provider: Callable) -> void:
	_blocked_provider = provider


## 注入真实可拆状态查询：返回 _removal_info_at() 同构字典；未注入时保持旧版默认提示。
func set_removal_info_provider(provider: Callable) -> void:
	_removal_info_provider = provider


func _process(_delta: float) -> void:
	if _grid == null or _view == null or not is_inside_tree():
		return
	if _is_blocked():
		hide_card()
		return
	var cell: Vector2i = _view.screen_to_grid()
	var vp: Viewport = get_viewport()
	if vp == null:
		hide_card()
		return
	inspect_cell(cell, vp.get_mouse_position())


func _is_blocked() -> bool:
	if not _blocked_provider.is_valid():
		return false
	var raw: Variant = _blocked_provider.call()
	return raw is bool and bool(raw)


func hide_card() -> void:
	if _panel != null:
		_panel.visible = false
	_last_cell = Vector2i(-1, -1)
	_body_source = ""


## 指定格是否可显示已建造设施信息；返回是否更新了卡片。
func inspect_cell(cell: Vector2i, mouse_screen_pos: Vector2) -> bool:
	if _is_blocked():
		hide_card()
		return false
	if _grid == null or _panel == null or not _grid.is_in_bounds(cell):
		hide_card()
		return false
	var occupant: GridModel.Occupant = _find_hover_occupant(cell)
	if occupant == null:
		hide_card()
		return false
	var definition: BlockDefinition = _catalog.get(occupant.block_type) as BlockDefinition
	if definition == null:
		hide_card()
		return false
	_last_cell = cell
	_title_label.text = "%s（%d×%d）" % [definition.display_name, definition.size.x, definition.size.y]
	var body_raw: String = _build_body_text(definition)
	if body_raw != _body_source:
		_body_source = body_raw
		_body_label.text = body_raw
	_body_label.visible = body_raw != ""
	_footer_label.text = _build_footer_text(cell)
	_panel.visible = true
	_panel.reset_size()
	_layout_card(mouse_screen_pos)
	return true


## 底部拆除提示按 _removal_info_at() 的真实可拆状态生成：受保护设施不再显示 100% 返料。
func _build_footer_text(cell: Vector2i) -> String:
	if not _removal_info_provider.is_valid():
		return FOOTER_TEXT
	var raw: Variant = _removal_info_provider.call(cell)
	if not (raw is Dictionary):
		return FOOTER_TEXT
	var info: Dictionary = raw as Dictionary
	var reason: StringName = StringName(str(info.get("reason", "")))
	if reason == M2DeckOps.OK:
		return FOOTER_TEXT
	if reason == M2DeckOps.ERR_BREAKER_BOX or reason == M2DeckOps.ERR_KEY_FACILITY_PROTECTED:
		return PROTECTED_FOOTER_TEXT
	return CANNOT_REMOVE_PREFIX % _removal_reason_text(reason)


func _removal_reason_text(reason: StringName) -> String:
	match reason:
		M2DeckOps.ERR_NO_TARGET:
			return "无可拆除目标"
		M2DeckOps.ERR_LOAD_BEARING:
			return "正在承重"
		M2DeckOps.ERR_DISCONNECT:
			return "需先拆除上方悬挑部分"
		M2DeckOps.ERR_CORE_PLATFORM:
			return "核心破板不可拆"
		M2DeckOps.ERR_CANTILEVER_CHAIN:
			return "请从外侧向内侧拆除挑台"
		M2DeckOps.ERR_CANTILEVER_DEPENDENCY:
			return "请先拆除受此舱室支撑的外挑台"
		M2DeckOps.ERR_NOT_OUTERMOST:
			return "只能拆最外侧甲板"
		_:
			return str(FurnitureSpace.MESSAGES.get(reason, "受保护"))


func _find_hover_occupant(cell: Vector2i) -> GridModel.Occupant:
	var occupants: Array[GridModel.Occupant] = _grid.get_occupants_at(cell)
	if occupants.is_empty():
		return null
	# 优先地面实体，其次地面铺设，最后墙面挂件；只展示有定义且非空名称的设施。
	for slot in [GridModel.SLOT_FLOOR_SOLID, GridModel.SLOT_FLOOR_MAT, GridModel.SLOT_WALL_MOUNT]:
		for occ: GridModel.Occupant in occupants:
			if occ.slot_layer == slot and _catalog.has(occ.block_type):
				return occ
	for occ: GridModel.Occupant in occupants:
		if _catalog.has(occ.block_type):
			return occ
	return null


func _regex_replace(text: String, pattern: String, replacement: String = "") -> String:
	var regex := RegEx.new()
	if regex.compile(pattern) != OK:
		return text
	return regex.sub(text, replacement, true)


## 清除核心功能里与独立电力字段重复的供电量/供电范围/“用电 N”片段，确保电力信息只展示一次。
func _strip_redundant_power_text(text: String, definition: BlockDefinition) -> String:
	var cleaned: String = text.strip_edges()
	if definition.is_power_source:
		cleaned = _regex_replace(cleaned, "左右\\s*\\d+\\s*格[，,、·\\s]*上下\\s*\\d+\\s*层[，,、。·\\s]*")
		cleaned = _regex_replace(cleaned, "带\\s*\\d+\\s*台(?:设备)?[，,、。·\\s]*")
		cleaned = _regex_replace(cleaned, "供电范围[：:][^。；;\\n]*[。；;]?")
	if definition.consumes_power:
		cleaned = _regex_replace(cleaned, "(?:^|[·，,、\\s])用电\\s*\\d+[，,、。·\\s]*")
		cleaned = _regex_replace(cleaned, "(?:^|[·，,、\\s])耗电\\s*\\d+[，,、。·\\s]*")
	cleaned = cleaned.strip_edges()
	while cleaned.begins_with("·") or cleaned.begins_with("，") or cleaned.begins_with(",") or cleaned.begins_with("、"):
		cleaned = cleaned.substr(1).strip_edges()
	while cleaned.ends_with("·") or cleaned.ends_with("，") or cleaned.ends_with(",") or cleaned.ends_with("、"):
		cleaned = cleaned.substr(0, cleaned.length() - 1).strip_edges()
	return cleaned


func _build_body_text(definition: BlockDefinition) -> String:
	var lines := PackedStringArray()
	var core_text: String = definition.description.strip_edges()
	if core_text == "":
		core_text = definition.note.strip_edges()
	if definition.is_power_source or definition.consumes_power:
		core_text = _strip_redundant_power_text(core_text, definition)
		if core_text == "":
			core_text = _strip_redundant_power_text(definition.note.strip_edges(), definition)
	if core_text == "":
		core_text = "无特殊功能"
	lines.append("核心功能：" + core_text)
	var power_text: String = definition.power_wording()
	if power_text != "":
		lines.append(power_text)
		if definition.is_power_source and (definition.power_range_x > 0 or definition.power_range_y > 0):
			lines.append("供电范围：左右 %d 格 · 上下 %d 层" % [definition.power_range_x, definition.power_range_y])
	return "\n".join(lines)


func _layout_card(mouse_screen_pos: Vector2) -> void:
	var card_size: Vector2 = _panel.get_combined_minimum_size()
	card_size.x = maxf(card_size.x, CARD_WIDTH)
	card_size.y = maxf(card_size.y, 1.0)
	_panel.size = card_size
	var vp_size: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1280.0, 720.0)
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var pos: Vector2 = mouse_screen_pos + Vector2(18.0, 18.0)
	if pos.x + card_size.x > vp_size.x - SCREEN_MARGIN:
		pos.x = mouse_screen_pos.x - card_size.x - 18.0
	if pos.y + card_size.y > vp_size.y - SCREEN_MARGIN:
		pos.y = mouse_screen_pos.y - card_size.y - 18.0
	var max_x: float = maxf(SCREEN_MARGIN, vp_size.x - card_size.x - SCREEN_MARGIN)
	var max_y: float = maxf(SCREEN_MARGIN, vp_size.y - card_size.y - SCREEN_MARGIN)
	pos.x = clampf(pos.x, SCREEN_MARGIN, max_x)
	pos.y = clampf(pos.y, SCREEN_MARGIN, max_y)
	_panel.position = pos
	_last_rect = Rect2(pos, card_size)


func get_card_title() -> String:
	return _title_label.text if _title_label != null else ""


func get_card_body_text() -> String:
	return _body_label.text if _body_label != null else ""


func get_footer_text() -> String:
	return _footer_label.text if _footer_label != null else ""


func is_card_visible() -> bool:
	return _panel != null and _panel.visible


func get_card_rect() -> Rect2:
	return _last_rect


func get_last_cell() -> Vector2i:
	return _last_cell
