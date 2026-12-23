class_name HudCrewStrip
extends PanelContainer
## 动态同伴头像条（独立外挂 HUD 子控件，零角色 ID 硬编码）。
##
## 职责边界：
## - 只读 CrewSystem 当前已登船同伴卡与运行态，动态生成横向紧凑卡片按钮；
## - 挂载在 HUD 左下角安全区，避开右下角镜头模式角标与顶部状态栏；在船同伴数为 0 时自动隐藏；
## - 左键点击任意同伴卡片直接调用 CrewSystem.cycle_member_override_stance(card_id)，
##   严格遵循 `HUD 按钮 > 镜头 > 世界交互` 优先级并吞掉输入事件防止穿透。

const CARD_WIDTH: float = 58.0
const CARD_HEIGHT: float = 64.0
const CARD_SEPARATION: int = 6
const STRIP_MARGIN_LEFT: float = 8.0
const STRIP_MARGIN_BOTTOM: float = -50.0
const HUD_PAPER_KEY: String = "hud_panel_paper"
const PAPER_MARGIN_PX: float = 12.0
const TOOLTIP_FONT_SIZE: int = 13
const UkiyoTooltipButton = preload("res://scenes/ukiyo_tooltip_button.gd")
const CrewInfoText = preload("res://core/crew_info_text.gd")

const COLOR_DOT_WORKING: Color = Color(0.32, 0.94, 0.46, 1.0)
const COLOR_DOT_IDLE: Color = Color(0.60, 0.65, 0.72, 0.96)
const COLOR_DOT_BLOCKED: Color = Color(1.0, 0.56, 0.16, 1.0)

const COLOR_LABEL_GLOBAL: Color = Color(0.92, 0.95, 1.0, 1.0)
const COLOR_LABEL_LOCKED: Color = Color(1.0, 0.88, 0.40, 1.0)
## 第 20 棒：白昼已派遣「勤」角标与头像灰化参数。
const COLOR_DISPATCH_BADGE_BG: Color = Color(0.80, 0.24, 0.16, 0.97)
const COLOR_DISPATCH_BADGE_BORDER: Color = Color(0.98, 0.86, 0.55, 0.96)
const COLOR_DISPATCH_GRAY: Color = Color(0.68, 0.69, 0.73, 0.94)

var badges := SynergyBadges.new()
var _slots: Label = Label.new()
var _slots_tip: Control = null
var _slots_tooltip_text: String = ""
var _crew_system: CrewSystem = null
var _dispatch: CrewDispatchSystem = null
var _dispatch_suppressed: bool = false
var _phase: int = GameCycle.Phase.DAY
var _art_library: CrewArtLibrary = null
var _whitebox_mode: bool = false
var _tooltip_suppressed: bool = false
var _bound_view: Node = null

var _row: HBoxContainer = null
## card_id (StringName) -> Dictionary {button, portrait, whitebox_badge, status_dot, stance_label, lock_frame}
var _cards: Dictionary = {}
var _roster_signature: String = ""
var _uses_paper_style: bool = false


func _ready() -> void:
	name = "HudCrewStrip"
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_horizontal = Control.GROW_DIRECTION_END
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = STRIP_MARGIN_LEFT
	offset_bottom = STRIP_MARGIN_BOTTOM
	offset_top = STRIP_MARGIN_BOTTOM - CARD_HEIGHT - 8.0
	offset_right = STRIP_MARGIN_LEFT + CARD_WIDTH + 8.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_ensure_art_library()
	_apply_strip_style()
	_apply_compact_tooltip_theme()

	if _row == null:
		_row = HBoxContainer.new()
		_row.name = "CrewStripRow"
		_row.mouse_filter = Control.MOUSE_FILTER_PASS
		_row.add_theme_constant_override("separation", CARD_SEPARATION)
		add_child(_row)

	# 头像条空编隐藏时，编制提示仍独立可见。
	_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slots.add_theme_font_size_override("font_size", 14)
	_slots.add_theme_constant_override("outline_size", 1)
	var capsule := StyleBoxFlat.new()
	capsule.bg_color = Color(0.03, 0.08, 0.14, 0.82)
	capsule.set_corner_radius_all(13)
	capsule.content_margin_left = 10
	capsule.content_margin_right = 10
	capsule.content_margin_top = 3
	capsule.content_margin_bottom = 3
	_slots.add_theme_stylebox_override("normal", capsule)
	get_parent().add_child(_slots)
	get_parent().add_child(badges)
	# 席位胶囊保持纯标签+MOUSE_FILTER_IGNORE（不拦截世界交互）；用同矩形的透明悬停承接层提供说明。
	_slots_tip = Control.new()
	_slots_tip.name = "CrewSlotsTooltipCatcher"
	_slots_tip.mouse_filter = Control.MOUSE_FILTER_PASS
	_slots_tip.focus_mode = Control.FOCUS_NONE
	get_parent().add_child(_slots_tip)
	_slots.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_slots.offset_left = STRIP_MARGIN_LEFT
	EventBus.grid_changed.connect(_refresh_slots)
	EventBus.hull_expanded.connect(_refresh_slots.unbind(2))
	_refresh_slots()
	gui_input.connect(_on_strip_gui_input)
	_connect_bus()
	refresh()


func _exit_tree() -> void:
	EventBus.grid_changed.disconnect(_refresh_slots)
	EventBus.hull_expanded.disconnect(_refresh_slots.unbind(2))
	if is_instance_valid(badges):
		badges.queue_free()
	if is_instance_valid(_slots):
		_slots.queue_free()
	if _slots_tip != null and is_instance_valid(_slots_tip):
		_slots_tip.queue_free()
		_slots_tip = null
	if EventBus.crew_member_override_changed.is_connected(_on_member_override_changed):
		EventBus.crew_member_override_changed.disconnect(_on_member_override_changed)
	if EventBus.crew_stance_changed.is_connected(_on_global_stance_changed):
		EventBus.crew_stance_changed.disconnect(_on_global_stance_changed)
	if EventBus.companion_recruited.is_connected(_on_companion_recruited):
		EventBus.companion_recruited.disconnect(_on_companion_recruited)
	if EventBus.phase_changed.is_connected(_on_phase_changed_badges):
		EventBus.phase_changed.disconnect(_on_phase_changed_badges)


func setup(art_library: CrewArtLibrary = null) -> void:
	if art_library != null:
		_art_library = art_library
	else:
		_ensure_art_library()
	_apply_strip_style()
	refresh()


func bind_crew_system(crew: CrewSystem) -> void:
	_crew_system = crew
	_refresh_slots()
	_roster_signature = ""
	refresh()


## 第 20 棒：绑定白昼船员派遣系统（仅白昼有派遣记录时在头像左上角显示「勤」角标）。
func bind_dispatch_system(dispatch: CrewDispatchSystem) -> void:
	_dispatch = dispatch
	if is_inside_tree():
		refresh()


func is_dispatch_badge_visible(card_id: StringName) -> bool:
	if not _cards.has(card_id):
		return false
	var badge: Panel = (_cards[card_id] as Dictionary).get("dispatch_badge", null) as Panel
	return badge != null and badge.visible


func is_card_dispatch_grayed(card_id: StringName) -> bool:
	if not _cards.has(card_id):
		return false
	var portrait: TextureRect = (_cards[card_id] as Dictionary).get("portrait", null) as TextureRect
	if portrait == null:
		return false
	return portrait.modulate.is_equal_approx(COLOR_DISPATCH_GRAY)


## 第 20 棒：派遣条展开期间临时成组隐藏同伴条（含席位胶囊与羁绊徽章），关闭后原样恢复。
func set_dispatch_suppressed(suppressed: bool) -> void:
	if _dispatch_suppressed == suppressed:
		return
	_dispatch_suppressed = suppressed
	if suppressed:
		visible = false
		if is_instance_valid(badges):
			badges.visible = false
		if is_instance_valid(_slots):
			_slots.visible = false
		if _slots_tip != null and is_instance_valid(_slots_tip):
			_slots_tip.visible = false
	else:
		refresh()
		_refresh_slots()


## 只读绑定 GridView 以同步 F3 白盒切换（不修改 GridView）。
func bind_grid_view(view: Node) -> void:
	if view == null or view == _bound_view:
		return
	_bound_view = view
	if view.has_method("is_art_whitebox_mode"):
		set_whitebox_mode(bool(view.call("is_art_whitebox_mode")))
	var frame_layer: Variant = view.get("_frame_layer")
	if frame_layer is CanvasItem:
		var item: CanvasItem = frame_layer as CanvasItem
		if not item.visibility_changed.is_connected(_on_view_whitebox_changed):
			item.visibility_changed.connect(_on_view_whitebox_changed)


func set_whitebox_mode(whitebox: bool) -> void:
	if _whitebox_mode == whitebox:
		return
	_whitebox_mode = whitebox
	_refresh_card_visuals()


func is_whitebox_mode() -> bool:
	return _whitebox_mode


## 模态弹窗/建造抽屉开启时暂停角色栏与羁绊徽章悬停卡，避免在底层穿透残留。
func set_tooltip_suppressed(suppressed: bool) -> void:
	if _tooltip_suppressed == suppressed:
		return
	_tooltip_suppressed = suppressed
	_refresh_card_visuals()
	refresh_slots_tooltip_text()
	if badges != null:
		badges.set_tooltip_suppressed(suppressed)


func has_paper_style() -> bool:
	return _uses_paper_style


func get_card_count() -> int:
	return _cards.size()


func has_card_button(card_id: StringName) -> bool:
	return _cards.has(card_id) and is_instance_valid((_cards[card_id] as Dictionary).get("button", null))


func get_card_button(card_id: StringName) -> Button:
	if not _cards.has(card_id):
		return null
	return (_cards[card_id] as Dictionary).get("button", null) as Button


func get_card_stance_text(card_id: StringName) -> String:
	if not _cards.has(card_id):
		return ""
	var lbl: Label = (_cards[card_id] as Dictionary).get("stance_label", null) as Label
	return lbl.text if lbl != null else ""


func get_card_tooltip_text(card_id: StringName) -> String:
	var btn: Button = get_card_button(card_id)
	return btn.tooltip_text if btn != null else ""


func get_tooltip_font_size() -> int:
	if theme == null:
		return 0
	return theme.get_font_size("font_size", "TooltipLabel")


func is_card_locked_highlighted(card_id: StringName) -> bool:
	if not _cards.has(card_id):
		return false
	var frame: ReferenceRect = (_cards[card_id] as Dictionary).get("lock_frame", null) as ReferenceRect
	return frame != null and frame.visible


func get_member_status_key(card_id: StringName) -> String:
	if _crew_system == null:
		return "idle"
	var comp: CrewSystem.CompanionState = _crew_system.get_companion(card_id)
	return _resolve_status_key(comp)


func is_card_whitebox_shown(card_id: StringName) -> bool:
	if not _cards.has(card_id):
		return false
	var badge: Control = (_cards[card_id] as Dictionary).get("whitebox_badge", null) as Control
	return badge != null and badge.visible


func is_card_art_shown(card_id: StringName) -> bool:
	if not _cards.has(card_id):
		return false
	var portrait: TextureRect = (_cards[card_id] as Dictionary).get("portrait", null) as TextureRect
	return portrait != null and portrait.visible and portrait.texture != null


func _refresh_slots() -> void:
	if _dispatch_suppressed:
		if is_instance_valid(badges):
			badges.visible = false
		if is_instance_valid(_slots):
			_slots.visible = false
		if _slots_tip != null and is_instance_valid(_slots_tip):
			_slots_tip.visible = false
		return
	badges.visible = _crew_system != null
	_slots.visible = _crew_system != null
	if _crew_system == null:
		return
	var columns := _crew_system.deck_columns()
	var unlocked: int = _crew_system.get_unlocked_crew_slots(columns)
	var next_cols: int = _crew_system.get_next_slot_threshold_columns(unlocked)
	_slots.text = "编制 %d/%d" % [_crew_system.get_companion_count(), unlocked]
	if next_cols > 0:
		_slots.text += " · 甲板 %d/%d 列解锁下一槽" % [columns, next_cols]
	_slots.reset_size()
	_slots.offset_bottom = offset_top - 8.0 if _crew_system.get_companion_count() > 0 else STRIP_MARGIN_BOTTOM
	_slots.offset_top = _slots.offset_bottom - _slots.get_combined_minimum_size().y
	var free_slots: int = maxi(unlocked - _crew_system.get_companion_count(), 0)
	_slots_tooltip_text = "当前空余船员席位：%d；使用底部【扩建】增加甲板列数即可解锁更多空余席位" % free_slots
	_slots.tooltip_text = _slots_tooltip_text
	refresh_slots_tooltip_text()
	if _slots_tip != null and is_instance_valid(_slots_tip):
		_slots_tip.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_slots_tip.offset_left = _slots.offset_left
		_slots_tip.offset_top = _slots.offset_top
		_slots_tip.offset_right = _slots.offset_right
		_slots_tip.offset_bottom = _slots.offset_bottom
		_slots_tip.visible = _slots.visible
	badges.refresh(_crew_system.synergies.badges, _slots.offset_top - 4)


## 同步席位胶囊悬停承接层文案（弹窗/面板开启时清空以抑制穿透悬停）。
func refresh_slots_tooltip_text() -> void:
	if _slots_tip != null and is_instance_valid(_slots_tip):
		_slots_tip.tooltip_text = "" if _tooltip_suppressed else _slots_tooltip_text
	if _slots != null and is_instance_valid(_slots):
		_slots.tooltip_text = _slots_tooltip_text


## 席位胶囊悬停说明（自检用）。
func get_slots_tooltip_text() -> String:
	return _slots_tooltip_text


func get_slots_tip_catcher() -> Control:
	return _slots_tip


func refresh() -> void:
	if _row == null or _dispatch_suppressed:
		return
	if _bound_view != null and is_instance_valid(_bound_view) and _bound_view.has_method("is_art_whitebox_mode"):
		_whitebox_mode = bool(_bound_view.call("is_art_whitebox_mode"))

	var companions: Array[CrewSystem.CompanionState] = []
	if _crew_system != null:
		companions = _crew_system.get_companions()
	if companions.is_empty():
		visible = false
		_clear_cards()
		_roster_signature = ""
		_refresh_slots()
		return

	visible = true
	var sig_parts: PackedStringArray = PackedStringArray()
	for comp: CrewSystem.CompanionState in companions:
		sig_parts.append(String(comp.card_id))
	var sig: String = "|".join(sig_parts)
	if sig != _roster_signature:
		_rebuild_cards(companions)
		_roster_signature = sig
	_refresh_card_visuals()
	_sync_layout_bounds()


func _sync_layout_bounds() -> void:
	if not visible:
		return
	var min_sz: Vector2 = get_combined_minimum_size()
	var target_w: float = maxf(min_sz.x, CARD_WIDTH + 8.0)
	var target_h: float = maxf(min_sz.y, CARD_HEIGHT + 8.0)
	offset_left = STRIP_MARGIN_LEFT
	offset_bottom = STRIP_MARGIN_BOTTOM
	offset_top = STRIP_MARGIN_BOTTOM - target_h
	offset_right = STRIP_MARGIN_LEFT + target_w
	size = Vector2(target_w, target_h)
	_refresh_slots()
	if is_inside_tree():
		var vp_size: Vector2 = get_viewport_rect().size
		if vp_size.y > 0.0:
			position = Vector2(STRIP_MARGIN_LEFT, vp_size.y + STRIP_MARGIN_BOTTOM - target_h)


func refresh_status_dots() -> void:
	if not visible or _crew_system == null:
		return
	if _bound_view != null and is_instance_valid(_bound_view) and _bound_view.has_method("is_art_whitebox_mode"):
		var view_wb: bool = bool(_bound_view.call("is_art_whitebox_mode"))
		if view_wb != _whitebox_mode:
			_whitebox_mode = view_wb
			_refresh_card_visuals()
			return
	for comp: CrewSystem.CompanionState in _crew_system.get_companions():
		if not _cards.has(comp.card_id):
			continue
		var entry: Dictionary = _cards[comp.card_id] as Dictionary
		var dot: Panel = entry.get("status_dot", null) as Panel
		if dot != null and is_instance_valid(dot):
			_apply_status_dot_style(dot, _resolve_status_key(comp))


func _connect_bus() -> void:
	if not EventBus.crew_member_override_changed.is_connected(_on_member_override_changed):
		EventBus.crew_member_override_changed.connect(_on_member_override_changed)
	if not EventBus.crew_stance_changed.is_connected(_on_global_stance_changed):
		EventBus.crew_stance_changed.connect(_on_global_stance_changed)
	if not EventBus.companion_recruited.is_connected(_on_companion_recruited):
		EventBus.companion_recruited.connect(_on_companion_recruited)
	if not EventBus.phase_changed.is_connected(_on_phase_changed_badges):
		EventBus.phase_changed.connect(_on_phase_changed_badges)


## 阶段切换后刷新羁绊徽章（night_only 的 effective 白昼/夜间状态会变化）。
func _on_phase_changed_badges(new_phase: int, _previous_phase: int) -> void:
	_phase = new_phase
	_refresh_slots()
	if is_inside_tree():
		refresh()


func _on_member_override_changed(_card_id: StringName, _override_stance: String) -> void:
	_refresh_card_visuals()


func _on_global_stance_changed(_stance_name: StringName) -> void:
	_refresh_card_visuals()


func _on_companion_recruited(_card_id: StringName, _display_name: String) -> void:
	_refresh_slots()
	refresh()


func _on_view_whitebox_changed() -> void:
	if _bound_view != null and is_instance_valid(_bound_view) and _bound_view.has_method("is_art_whitebox_mode"):
		set_whitebox_mode(bool(_bound_view.call("is_art_whitebox_mode")))


func _ensure_art_library() -> void:
	if _art_library != null:
		return
	_art_library = CrewArtLibrary.new()
	_art_library.load_from_manifest()


func _apply_strip_style() -> void:
	var paper_tex: Texture2D = _art_library.get_texture(HUD_PAPER_KEY) if _art_library != null else null
	if paper_tex != null:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = paper_tex
		sb.texture_margin_left = PAPER_MARGIN_PX
		sb.texture_margin_top = PAPER_MARGIN_PX
		sb.texture_margin_right = PAPER_MARGIN_PX
		sb.texture_margin_bottom = PAPER_MARGIN_PX
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.modulate_color = Color(0.28, 0.24, 0.20, 0.94)
		sb.content_margin_left = 4.0
		sb.content_margin_top = 4.0
		sb.content_margin_right = 4.0
		sb.content_margin_bottom = 4.0
		add_theme_stylebox_override("panel", sb)
		_uses_paper_style = true
	else:
		var fallback: StyleBoxFlat = StyleBoxFlat.new()
		fallback.bg_color = Color(0.10, 0.12, 0.17, 0.92)
		fallback.border_color = Color(0.42, 0.50, 0.62, 0.78)
		fallback.set_border_width_all(1)
		fallback.set_corner_radius_all(5)
		fallback.content_margin_left = 4.0
		fallback.content_margin_top = 4.0
		fallback.content_margin_right = 4.0
		fallback.content_margin_bottom = 4.0
		add_theme_stylebox_override("panel", fallback)
		_uses_paper_style = false


func _clear_cards() -> void:
	for key: Variant in _cards.keys():
		var entry: Dictionary = _cards[key] as Dictionary
		var btn: Button = entry.get("button", null) as Button
		if btn != null and is_instance_valid(btn):
			if btn.get_parent() == _row:
				_row.remove_child(btn)
			btn.queue_free()
	_cards.clear()


func _rebuild_cards(companions: Array[CrewSystem.CompanionState]) -> void:
	_clear_cards()
	_row.add_theme_constant_override("separation", 2 if companions.size() * (CARD_WIDTH + CARD_SEPARATION) > 260 else CARD_SEPARATION)
	for comp: CrewSystem.CompanionState in companions:
		var card_id: StringName = comp.card_id
		var btn: Button = UkiyoTooltipButton.new()
		btn.name = "CrewCard_%s" % str(card_id)
		btn.custom_minimum_size = Vector2(CARD_WIDTH, CARD_HEIGHT)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.pressed.connect(_on_card_pressed.bind(card_id))

		# 1a. 角色头像（通用卡带贴图键解析，零角色硬编码）
		var portrait: TextureRect = TextureRect.new()
		portrait.name = "Portrait"
		portrait.position = Vector2(7.0, 4.0)
		portrait.size = Vector2(CARD_WIDTH - 14.0, 38.0)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.texture = _resolve_portrait_texture(comp)
		btn.add_child(portrait)

		# 1b. F3 白盒回退色块 + 首字标识
		var palette: Dictionary = comp.card.get("palette", CrewCardRegistry.DEFAULT_PALETTE) as Dictionary
		var p_hex: String = str(palette.get("primary", CrewCardRegistry.DEFAULT_PALETTE["primary"]))
		var a_hex: String = str(palette.get("accent", CrewCardRegistry.DEFAULT_PALETTE["accent"]))
		var primary_col: Color = Color(p_hex) if Color.html_is_valid(p_hex) else Color("#64A8D8")
		var accent_col: Color = Color(a_hex) if Color.html_is_valid(a_hex) else Color("#E8F4FA")

		var wb_badge: Panel = Panel.new()
		wb_badge.name = "WhiteboxBadge"
		wb_badge.position = Vector2(11.0, 5.0)
		wb_badge.size = Vector2(CARD_WIDTH - 22.0, 36.0)
		wb_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var wb_style: StyleBoxFlat = StyleBoxFlat.new()
		wb_style.bg_color = primary_col
		wb_style.border_color = accent_col
		wb_style.set_border_width_all(2)
		wb_style.set_corner_radius_all(3)
		wb_badge.add_theme_stylebox_override("panel", wb_style)
		btn.add_child(wb_badge)

		var wb_tag: Label = Label.new()
		wb_tag.name = "ShortTag"
		wb_tag.text = comp.short_tag
		wb_tag.position = Vector2.ZERO
		wb_tag.size = wb_badge.size
		wb_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wb_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		wb_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wb_tag.add_theme_font_size_override("font_size", 15)
		wb_tag.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
		wb_tag.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.08, 0.94))
		wb_tag.add_theme_constant_override("outline_size", 3)
		wb_badge.add_child(wb_tag)

		# 2. 右上角轻量实时状态点（绿=工作中 / 灰=待命 / 橙=打滑或受阻）
		var status_dot: Panel = Panel.new()
		status_dot.name = "StatusDot"
		status_dot.position = Vector2(CARD_WIDTH - 13.0, 4.0)
		status_dot.size = Vector2(9.0, 9.0)
		status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(status_dot)

		# 3. 底部单行紧凑职责标签
		var stance_label: Label = Label.new()
		stance_label.name = "StanceLabel"
		stance_label.position = Vector2(2.0, 43.0)
		stance_label.size = Vector2(CARD_WIDTH - 4.0, 18.0)
		stance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		stance_label.clip_text = true
		stance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stance_label.add_theme_font_size_override("font_size", 10)
		stance_label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.05, 0.95))
		stance_label.add_theme_constant_override("outline_size", 2)
		btn.add_child(stance_label)

		# 独立锁定高对比暖色边框
		var lock_frame: ReferenceRect = ReferenceRect.new()
		lock_frame.name = "LockHighlightFrame"
		lock_frame.editor_only = false
		lock_frame.position = Vector2(1.0, 1.0)
		lock_frame.size = Vector2(CARD_WIDTH - 2.0, CARD_HEIGHT - 2.0)
		lock_frame.border_color = Color(1.0, 0.78, 0.28, 0.96)
		lock_frame.border_width = 2.0
		lock_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock_frame.visible = false
		btn.add_child(lock_frame)

		# 4. 第 20 棒：「勤」角标（白昼已派遣；z 最高，与右上状态点不重叠）
		var dispatch_badge: Panel = Panel.new()
		dispatch_badge.name = "DispatchBadge"
		dispatch_badge.position = Vector2(2.0, 3.0)
		dispatch_badge.size = Vector2(16.0, 16.0)
		dispatch_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dispatch_badge.z_index = 5
		dispatch_badge.visible = false
		var badge_sb: StyleBoxFlat = StyleBoxFlat.new()
		badge_sb.bg_color = COLOR_DISPATCH_BADGE_BG
		badge_sb.border_color = COLOR_DISPATCH_BADGE_BORDER
		badge_sb.set_border_width_all(1)
		badge_sb.set_corner_radius_all(3)
		dispatch_badge.add_theme_stylebox_override("panel", badge_sb)
		var dispatch_badge_label: Label = Label.new()
		dispatch_badge_label.name = "DispatchBadgeLabel"
		dispatch_badge_label.text = "勤"
		dispatch_badge_label.position = Vector2.ZERO
		dispatch_badge_label.size = dispatch_badge.size
		dispatch_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dispatch_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dispatch_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dispatch_badge_label.add_theme_font_size_override("font_size", 11)
		dispatch_badge_label.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92, 1.0))
		dispatch_badge_label.add_theme_color_override("font_outline_color", Color(0.22, 0.05, 0.03, 0.95))
		dispatch_badge_label.add_theme_constant_override("outline_size", 2)
		dispatch_badge.add_child(dispatch_badge_label)
		btn.add_child(dispatch_badge)

		_row.add_child(btn)
		_cards[card_id] = {
			"button": btn,
			"portrait": portrait,
			"whitebox_badge": wb_badge,
			"status_dot": status_dot,
			"stance_label": stance_label,
			"lock_frame": lock_frame,
			"dispatch_badge": dispatch_badge,
		}


func _refresh_card_visuals() -> void:
	if _crew_system == null:
		return
	for comp: CrewSystem.CompanionState in _crew_system.get_companions():
		if not _cards.has(comp.card_id):
			continue
		var entry: Dictionary = _cards[comp.card_id] as Dictionary
		var btn: Button = entry.get("button", null) as Button
		var portrait: TextureRect = entry.get("portrait", null) as TextureRect
		var wb_badge: Panel = entry.get("whitebox_badge", null) as Panel
		var status_dot: Panel = entry.get("status_dot", null) as Panel
		var stance_label: Label = entry.get("stance_label", null) as Label
		var lock_frame: ReferenceRect = entry.get("lock_frame", null) as ReferenceRect

		var has_art: bool = portrait != null and portrait.texture != null and not _whitebox_mode
		if portrait != null:
			portrait.visible = has_art
		if wb_badge != null:
			wb_badge.visible = not has_art

		var ov: String = _crew_system.get_member_override_stance(String(comp.card_id))
		var locked: bool = (ov != CrewSystem.OVERRIDE_FOLLOW_GLOBAL)
		var ov_text: String = CrewSystem.override_stance_label(ov)
		if stance_label != null:
			stance_label.text = ov_text
			stance_label.add_theme_color_override("font_color", COLOR_LABEL_LOCKED if locked else COLOR_LABEL_GLOBAL)
		if lock_frame != null:
			lock_frame.visible = locked
		if status_dot != null:
			_apply_status_dot_style(status_dot, _resolve_status_key(comp))
		var is_day: bool = _phase == GameCycle.Phase.DAY
		var dispatched: bool = is_day and _dispatch != null and _dispatch.is_dispatched(comp.card_id)
		var dispatch_badge: Panel = entry.get("dispatch_badge", null) as Panel
		if dispatch_badge != null:
			dispatch_badge.visible = dispatched
		var gray_mod: Color = COLOR_DISPATCH_GRAY if dispatched else Color(1.0, 1.0, 1.0, 1.0)
		if portrait != null:
			portrait.modulate = gray_mod
		if wb_badge != null:
			wb_badge.modulate = gray_mod
		if btn != null:
			_apply_card_button_style(btn, locked)
			var disp_name: String = comp.display_name if comp.display_name != "" else String(comp.card_id)
			var form_spec: Dictionary = _crew_system.forms.cards.get(comp.card_id, {}) as Dictionary
			var host: Node = get_parent()
			var lookup := func(block_id: String) -> String:
				if host != null and is_instance_valid(host) and host.has_method("get_block_display_name"):
					return str(host.call("get_block_display_name", block_id))
				return block_id
			var char_tip: String = CrewInfoText.build_character_tooltip(
				comp.card, form_spec, lookup, "当前职责：%s" % ov_text, _crew_system
			)
			if dispatched:
				var assignment: Dictionary = _dispatch.get_assignment_for(comp.card_id)
				char_tip += "\n今日执勤（已派）：%s（保留原职责切换）" % _dispatch.describe_assignment(assignment)
			btn.tooltip_text = "" if _tooltip_suppressed else (char_tip + "\n左键点击切换职责")
			btn.tooltip_max_width = 400.0


func _resolve_portrait_texture(comp: CrewSystem.CompanionState) -> Texture2D:
	if _art_library == null or comp == null:
		return null
	var art_key: String = str(comp.card.get("art_key", "")).strip_edges()
	if art_key == "":
		return null
	var prefix := str(comp.card.get("form_art_key", ""))
	if prefix != "" and _art_library.has_entry(prefix + "_idle"):
		return _art_library.get_texture(prefix + "_idle")
	var idle_key: String = "%s_idle" % art_key
	if _art_library.has_entry(idle_key):
		return _art_library.get_texture(idle_key)
	if _art_library.has_entry(art_key):
		return _art_library.get_texture(art_key)
	return null


func _resolve_status_key(comp: CrewSystem.CompanionState) -> String:
	if comp == null:
		return "idle"
	if comp.is_slip_stunned():
		return "blocked"
	if comp.task_kind != CrewSystem.ACTION_IDLE and comp.action == CrewSystem.ACTION_IDLE and comp.path.is_empty():
		return "blocked"
	if comp.action != CrewSystem.ACTION_IDLE or comp.task_kind != CrewSystem.ACTION_IDLE:
		return "working"
	return "idle"


func _apply_status_dot_style(dot: Panel, status_key: String) -> void:
	if str(dot.get_meta("status_key", "")) == status_key:
		return
	dot.set_meta("status_key", status_key)
	var fill: Color = COLOR_DOT_IDLE
	match status_key:
		"working":
			fill = COLOR_DOT_WORKING
		"blocked":
			fill = COLOR_DOT_BLOCKED
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color(0.06, 0.06, 0.08, 0.96)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	dot.add_theme_stylebox_override("panel", style)


func _apply_compact_tooltip_theme() -> void:
	var base_theme: Theme = ThemeDB.get_project_theme()
	var tip_theme: Theme = base_theme.duplicate() if base_theme != null else Theme.new()
	tip_theme.set_font_size("font_size", "TooltipLabel", TOOLTIP_FONT_SIZE)
	var base_tip: StyleBox = tip_theme.get_stylebox("panel", "TooltipPanel")
	var tip_box: StyleBoxFlat = base_tip.duplicate() as StyleBoxFlat if base_tip is StyleBoxFlat else StyleBoxFlat.new()
	if not (base_tip is StyleBoxFlat):
		tip_box.bg_color = Color(0.08, 0.10, 0.14, 0.94)
		tip_box.border_color = Color(0.46, 0.56, 0.70, 0.85)
		tip_box.set_border_width_all(1)
		tip_box.set_corner_radius_all(4)
	tip_box.content_margin_left = 6.0
	tip_box.content_margin_right = 6.0
	tip_box.content_margin_top = 3.0
	tip_box.content_margin_bottom = 3.0
	tip_theme.set_stylebox("panel", "TooltipPanel", tip_box)
	theme = tip_theme


func _apply_card_button_style(button: Button, locked: bool) -> void:
	var paper_tex: Texture2D = _art_library.get_texture(HUD_PAPER_KEY) if _art_library != null else null
	var normal_col: Color = Color(0.54, 0.36, 0.16, 0.98) if locked else Color(0.32, 0.28, 0.24, 0.94)
	var hover_col: Color = normal_col.lightened(0.14)
	var pressed_col: Color = normal_col.darkened(0.16)
	var state_cols: Dictionary = {
		"normal": normal_col,
		"hover": hover_col,
		"pressed": pressed_col,
		"disabled": Color(0.18, 0.18, 0.20, 0.70),
		"focus": normal_col,
	}
	for state: String in state_cols:
		if paper_tex != null:
			var sb: StyleBoxTexture = StyleBoxTexture.new()
			sb.texture = paper_tex
			sb.texture_margin_left = PAPER_MARGIN_PX
			sb.texture_margin_top = PAPER_MARGIN_PX
			sb.texture_margin_right = PAPER_MARGIN_PX
			sb.texture_margin_bottom = PAPER_MARGIN_PX
			sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
			sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
			sb.modulate_color = state_cols[state]
			button.add_theme_stylebox_override(state, sb)
		else:
			var flat: StyleBoxFlat = StyleBoxFlat.new()
			flat.bg_color = state_cols[state]
			flat.border_color = Color(1.0, 0.78, 0.28, 0.96) if locked else Color(0.45, 0.50, 0.58, 0.78)
			flat.set_border_width_all(1)
			flat.set_corner_radius_all(4)
			button.add_theme_stylebox_override(state, flat)


func _on_card_pressed(card_id: StringName) -> void:
	if _crew_system == null:
		return
	_crew_system.cycle_member_override_stance(String(card_id))
	EventBus.crew_member_selected.emit(card_id)
	refresh()


func _on_strip_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
		if is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()
