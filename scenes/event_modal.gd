class_name EventModal
extends Control

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
## P 社风格独立事件弹窗 UI（独立 Control 子节点，不堆进 hud.gd）。
##
## 职责边界：
## - 订阅 EventBus.event_modal_opened / event_modal_closed 自动显隐并渲染事件卡带；
## - 全屏半透明遮罩（MOUSE_FILTER_STOP）吞掉底层鼠标点击与滚轮，并在 _input 截断除 F3 外按键；
## - 顶部 16:9 插图容器支持缺失贴图自动回退复古和纸占位框，左下角可选叠加角色头像角标；
## - 兼容 F3 白盒视图切换，零具体事件 ID 或角色 ID 硬编码。

const HUD_PAPER_KEY: String = "hud_panel_paper"
const PAPER_MARGIN_PX: float = 22.0
const MODAL_WIDTH: float = 560.0
const ILLUSTRATION_SIZE: Vector2 = Vector2(368.0, 207.0)
const SPEAKER_BADGE_SIZE: Vector2 = Vector2(54.0, 54.0)
const EVENT_SPRITE_DIR: String = "res://assets/sprites/events"
const ALLOWED_IMAGE_EXTS: Array[String] = ["png", "webp", "jpg", "jpeg"]

var _event_system: EventSystem = null
var _art_library: CrewArtLibrary = null
var synergies: SynergySystem
var _crew_registry: CrewCardRegistry = null
var _bound_view: Node = null
var _whitebox_mode: bool = false

var _backdrop: ColorRect = null
var _center: CenterContainer = null
var _dialog_panel: PanelContainer = null
var _illustration_frame: PanelContainer = null
var _illustration_rect: TextureRect = null
var _illustration_placeholder: PanelContainer = null
var _placeholder_label: Label = null
var _speaker_badge: PanelContainer = null
var _speaker_portrait: TextureRect = null
var _speaker_fallback: Label = null
var _guest_name_plate: PanelContainer = null
var guest_name_label: Label = null
## 第 20 棒：轻量来源角标（仅 dispatch 快照显示「派遣异闻」），不改正文与选项结构。
var _source_badge: Label = null
var _dispatch_reward_label: Label = null
var _stage_label: Label = null
var _title_label: Label = null
var _body_label: Label = null
var _options_box: VBoxContainer = null

var _current_card_data: Dictionary = {}
var _option_buttons: Dictionary = {}
var _uses_paper_style: bool = false
var _illustration_index_root: String = ""
var _illustration_index_built: bool = false
var _illustration_index: Dictionary = {}
var _illustration_duplicates: Array[String] = []


func _ready() -> void:
	name = "EventModal"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = Z_LAYER.MODAL
	visible = false

	rebuild_illustration_index()
	_build_ui()
	_sync_fullscreen_layout()
	_connect_bus()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_sync_fullscreen_layout):
		get_viewport().size_changed.connect(_sync_fullscreen_layout)


func _exit_tree() -> void:
	if get_viewport() != null and get_viewport().size_changed.is_connected(_sync_fullscreen_layout):
		get_viewport().size_changed.disconnect(_sync_fullscreen_layout)
	if EventBus.event_modal_opened.is_connected(_on_event_modal_opened):
		EventBus.event_modal_opened.disconnect(_on_event_modal_opened)
	if EventBus.event_modal_closed.is_connected(_on_event_modal_closed):
		EventBus.event_modal_closed.disconnect(_on_event_modal_closed)


func setup(art_library: CrewArtLibrary = null) -> void:
	if art_library != null:
		_art_library = art_library
	else:
		_ensure_art_library()
	_apply_panel_style()
	if not _current_card_data.is_empty():
		_render_card(_current_card_data)


func bind_event_system(event_system: EventSystem) -> void:
	_event_system = event_system
	if _event_system != null and _event_system.is_modal_open():
		var active_card: Dictionary = _event_system.get_active_card()
		if not active_card.is_empty():
			show_card(active_card)


func bind_crew_registry(registry: CrewCardRegistry) -> void:
	_crew_registry = registry
	if not _current_card_data.is_empty():
		_refresh_speaker_badge()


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
	_apply_panel_style()
	if not _current_card_data.is_empty():
		_render_card(_current_card_data)


func is_whitebox_mode() -> bool:
	return _whitebox_mode


func has_paper_panel_style() -> bool:
	return _uses_paper_style


func is_modal_visible() -> bool:
	return visible


func get_title_text() -> String:
	return _title_label.text if _title_label != null else ""


func is_dispatch_source_badge_visible() -> bool:
	return _source_badge != null and _source_badge.visible


func get_source_badge_text() -> String:
	return _source_badge.text if _source_badge != null else ""


func get_dispatch_reward_text() -> String:
	return _dispatch_reward_label.text if _dispatch_reward_label != null and _dispatch_reward_label.visible else ""


func get_dispatch_reward_label() -> Label:
	return _dispatch_reward_label


func get_body_text() -> String:
	return _body_label.text if _body_label != null else ""


func get_illustration_key() -> String:
	return str(_current_card_data.get("illustration_key", ""))


func is_illustration_placeholder_visible() -> bool:
	return _illustration_placeholder != null and _illustration_placeholder.visible


func is_speaker_badge_visible() -> bool:
	return _speaker_badge != null and _speaker_badge.visible


func get_speaker_badge_text() -> String:
	return _speaker_fallback.text if _speaker_fallback != null else ""


func get_speaker_portrait_texture() -> Texture2D:
	if _speaker_portrait != null and _speaker_portrait.visible:
		return _speaker_portrait.texture
	return null


func get_guest_name_text() -> String:
	return guest_name_label.text if guest_name_label != null else ""


func is_guest_name_plate_visible() -> bool:
	return _guest_name_plate != null and _guest_name_plate.visible and is_speaker_badge_visible()


func get_guest_name_plate() -> PanelContainer:
	return _guest_name_plate


func get_speaker_badge_panel() -> PanelContainer:
	return _speaker_badge


func get_stage_label_text() -> String:
	return _stage_label.text if _stage_label != null else ""


func is_stage_label_visible() -> bool:
	return _stage_label != null and _stage_label.visible


func get_stage_label_node() -> Label:
	return _stage_label


func get_option_button(option_id: StringName) -> Button:
	return _option_buttons.get(option_id, null) as Button


func get_option_button_count() -> int:
	return _option_buttons.size()


## 直接展示指定事件卡快照（供事件总线或自检驱动）。
func show_card(card_data: Dictionary) -> void:
	if _dialog_panel == null:
		_build_ui()
	_sync_fullscreen_layout()
	_current_card_data = card_data.duplicate(true)
	_render_card(_current_card_data)
	visible = true


func _sync_fullscreen_layout() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _backdrop != null:
		_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _center != null:
		_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func hide_modal() -> void:
	visible = false
	_current_card_data.clear()
	_clear_options()
	if _source_badge != null:
		_source_badge.visible = false
		_source_badge.text = ""
	if _stage_label != null:
		_stage_label.visible = false
		_stage_label.text = ""
	if _dispatch_reward_label != null:
		_dispatch_reward_label.visible = false
		_dispatch_reward_label.text = ""
	if _guest_name_plate != null:
		_guest_name_plate.visible = false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.keycode == KEY_F3:
			return
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		accept_event()


func _connect_bus() -> void:
	if not EventBus.event_modal_opened.is_connected(_on_event_modal_opened):
		EventBus.event_modal_opened.connect(_on_event_modal_opened)
	if not EventBus.event_modal_closed.is_connected(_on_event_modal_closed):
		EventBus.event_modal_closed.connect(_on_event_modal_closed)


func _on_event_modal_opened(_event_id: StringName, card_data: Dictionary) -> void:
	show_card(card_data)


func _on_event_modal_closed(_event_id: StringName, _option_id: StringName) -> void:
	hide_modal()


func _on_view_whitebox_changed() -> void:
	if _bound_view != null and _bound_view.has_method("is_art_whitebox_mode"):
		set_whitebox_mode(bool(_bound_view.call("is_art_whitebox_mode")))


func _ensure_art_library() -> void:
	if _art_library != null:
		return
	_art_library = CrewArtLibrary.new()
	_art_library.load_from_manifest()


func _build_ui() -> void:
	if _backdrop != null:
		return
	_backdrop = ColorRect.new()
	_backdrop.name = "ModalBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.03, 0.04, 0.07, 0.72)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_gui_input)
	add_child(_backdrop)

	_center = CenterContainer.new()
	_center.name = "ModalCenter"
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)

	_dialog_panel = PanelContainer.new()
	_dialog_panel.name = "ModalDialogPanel"
	_dialog_panel.custom_minimum_size = Vector2(MODAL_WIDTH, 0.0)
	_dialog_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_center.add_child(_dialog_panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.name = "ModalContent"
	content.add_theme_constant_override("separation", 7)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog_panel.add_child(content)

	_illustration_frame = PanelContainer.new()
	_illustration_frame.name = "IllustrationFrame"
	_illustration_frame.custom_minimum_size = ILLUSTRATION_SIZE
	_illustration_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_illustration_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_sb: StyleBoxFlat = StyleBoxFlat.new()
	frame_sb.bg_color = Color(0.90, 0.85, 0.74, 1.0)
	frame_sb.border_color = Color(0.45, 0.34, 0.22, 0.90)
	frame_sb.set_border_width_all(2)
	frame_sb.set_corner_radius_all(3)
	_illustration_frame.add_theme_stylebox_override("panel", frame_sb)
	content.add_child(_illustration_frame)

	var illus_stack: Control = Control.new()
	illus_stack.name = "IllustrationStack"
	illus_stack.custom_minimum_size = ILLUSTRATION_SIZE
	illus_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_illustration_frame.add_child(illus_stack)

	_illustration_rect = TextureRect.new()
	_illustration_rect.name = "IllustrationTexture"
	_illustration_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_illustration_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_illustration_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_illustration_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_illustration_rect.visible = false
	illus_stack.add_child(_illustration_rect)

	_illustration_placeholder = PanelContainer.new()
	_illustration_placeholder.name = "IllustrationPlaceholder"
	_illustration_placeholder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_illustration_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ph_sb: StyleBoxFlat = StyleBoxFlat.new()
	ph_sb.bg_color = Color(0.92, 0.87, 0.76, 1.0)
	ph_sb.border_color = Color(0.55, 0.43, 0.30, 0.85)
	ph_sb.set_border_width_all(1)
	_illustration_placeholder.add_theme_stylebox_override("panel", ph_sb)
	illus_stack.add_child(_illustration_placeholder)

	_placeholder_label = Label.new()
	_placeholder_label.name = "PlaceholderLabel"
	_placeholder_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_placeholder_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_placeholder_label.theme_type_variation = &"CaptionLabel"
	_placeholder_label.add_theme_color_override("font_color", Color(0.32, 0.24, 0.16, 0.95))
	_placeholder_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_illustration_placeholder.add_child(_placeholder_label)

	_speaker_badge = PanelContainer.new()
	_speaker_badge.name = "SpeakerBadge"
	_speaker_badge.position = Vector2(8.0, ILLUSTRATION_SIZE.y - SPEAKER_BADGE_SIZE.y - 8.0)
	_speaker_badge.size = SPEAKER_BADGE_SIZE
	_speaker_badge.custom_minimum_size = SPEAKER_BADGE_SIZE
	_speaker_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_badge.visible = false
	illus_stack.add_child(_speaker_badge)

	_speaker_portrait = TextureRect.new()
	_speaker_portrait.name = "SpeakerPortrait"
	_speaker_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_speaker_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_speaker_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_portrait.visible = false
	_speaker_badge.add_child(_speaker_portrait)

	_speaker_fallback = Label.new()
	_speaker_fallback.name = "SpeakerFallback"
	_speaker_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speaker_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speaker_fallback.theme_type_variation = &"SubheadingLabel"
	_speaker_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_fallback.visible = false
	_speaker_badge.add_child(_speaker_fallback)

	_guest_name_plate = PanelContainer.new()
	_guest_name_plate.name = "GuestNamePlate"
	_guest_name_plate.position = Vector2(8.0 + SPEAKER_BADGE_SIZE.x + 6.0, ILLUSTRATION_SIZE.y - 38.0)
	_guest_name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guest_name_plate.visible = false
	var name_sb := StyleBoxFlat.new()
	name_sb.bg_color = Color(0.12, 0.09, 0.07, 0.92)
	name_sb.border_color = Color("e8c982")
	name_sb.set_border_width_all(1)
	name_sb.set_corner_radius_all(4)
	name_sb.set_content_margin_all(5.0)
	_guest_name_plate.add_theme_stylebox_override("panel", name_sb)
	illus_stack.add_child(_guest_name_plate)

	guest_name_label = Label.new()
	guest_name_label.name = "GuestNameLabel"
	guest_name_label.theme_type_variation = &"CaptionLabel"
	guest_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	guest_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guest_name_plate.add_child(guest_name_label)

	_source_badge = Label.new()
	_source_badge.name = "EventSourceBadge"
	_source_badge.text = "派遣异闻"
	_source_badge.theme_type_variation = &"CaptionLabel"
	_source_badge.add_theme_font_size_override("font_size", 12)
	_source_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_source_badge.visible = false
	content.add_child(_source_badge)

	_dispatch_reward_label = Label.new()
	_dispatch_reward_label.name = "DispatchRewardLabel"
	_dispatch_reward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dispatch_reward_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dispatch_reward_label.add_theme_font_size_override("font_size", 13)
	_dispatch_reward_label.add_theme_color_override("font_color", UkiyoThemePack.CINNABAR_ACCENT)
	_dispatch_reward_label.visible = false
	content.add_child(_dispatch_reward_label)

	var title_row := HBoxContainer.new()
	title_row.name = "EventTitleRow"
	title_row.add_theme_constant_override("separation", 10)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(title_row)

	_title_label = Label.new()
	_title_label.name = "EventTitleLabel"
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.theme_type_variation = &"SubheadingLabel"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(_title_label)

	_stage_label = Label.new()
	_stage_label.name = "EventStageLabel"
	_stage_label.theme_type_variation = &"CaptionLabel"
	_stage_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stage_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_label.visible = false
	var stage_sb := StyleBoxFlat.new()
	stage_sb.bg_color = Color(0.24, 0.16, 0.08, 0.95)
	stage_sb.border_color = Color("e8c982")
	stage_sb.set_border_width_all(1)
	stage_sb.set_corner_radius_all(4)
	stage_sb.set_content_margin_all(4.0)
	_stage_label.add_theme_stylebox_override("normal", stage_sb)
	title_row.add_child(_stage_label)

	_body_label = Label.new()
	_body_label.name = "EventBodyLabel"
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.theme_type_variation = &"BodyLabel"
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_body_label)

	_options_box = VBoxContainer.new()
	_options_box.name = "OptionsBox"
	_options_box.add_theme_constant_override("separation", 5)
	_options_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_options_box)

	_apply_panel_style()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if visible and (event is InputEventMouseButton or event is InputEventMouseMotion):
		_backdrop.accept_event()


func _apply_panel_style() -> void:
	if _dialog_panel == null:
		return
	_ensure_art_library()
	var used_washi: bool = false
	if not _whitebox_mode and UkiyoThemePack.get_texture("washi") != null:
		UkiyoThemePack.apply_washi_panel(_dialog_panel, Vector4(18.0, 14.0, 18.0, 14.0), UkiyoThemePack.WASHI_SAFE_MARGIN)
		used_washi = true
	else:
		var fallback: StyleBoxFlat = StyleBoxFlat.new()
		fallback.bg_color = Color(0.14, 0.16, 0.21, 0.97) if _whitebox_mode else UkiyoThemePack.PAPER_BG_COLOR
		fallback.border_color = Color(0.55, 0.65, 0.80, 0.95) if _whitebox_mode else Color(0.42, 0.30, 0.18, 0.95)
		fallback.set_border_width_all(2)
		fallback.set_corner_radius_all(4)
		fallback.content_margin_left = 18.0
		fallback.content_margin_top = 14.0
		fallback.content_margin_right = 18.0
		fallback.content_margin_bottom = 14.0
		_dialog_panel.add_theme_stylebox_override("panel", fallback)
	_uses_paper_style = used_washi
	_refresh_text_theme_colors()


func _refresh_text_theme_colors() -> void:
	var ink: Color = Color(0.94, 0.96, 1.0, 1.0) if _whitebox_mode else UkiyoThemePack.INK_DARK
	var body_ink: Color = Color(0.84, 0.88, 0.94, 1.0) if _whitebox_mode else UkiyoThemePack.INK_DARK
	if _title_label != null:
		_title_label.add_theme_color_override("font_color", ink)
		_title_label.add_theme_constant_override("outline_size", 0)
	if _body_label != null:
		_body_label.add_theme_color_override("font_color", body_ink)
		_body_label.add_theme_constant_override("outline_size", 0)
	if _source_badge != null:
		_source_badge.add_theme_color_override(
			"font_color",
			Color(1.0, 0.78, 0.38, 1.0) if _whitebox_mode else UkiyoThemePack.CINNABAR_ACCENT
		)
		_source_badge.add_theme_constant_override("outline_size", 0)
	if _dispatch_reward_label != null:
		_dispatch_reward_label.add_theme_color_override("font_color", UkiyoThemePack.CINNABAR_ACCENT)
		_dispatch_reward_label.add_theme_constant_override("outline_size", 0)
	if _stage_label != null:
		_stage_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.86, 0.52, 1.0) if _whitebox_mode else Color(0.99, 0.92, 0.76, 1.0)
		)


func _render_card(card_data: Dictionary) -> void:
	var src_tag: String = str(card_data.get("source", ""))
	if _source_badge != null:
		if src_tag == "dispatch":
			_source_badge.visible = true
			_source_badge.text = "双人探查" if bool(card_data.get("is_duo_dispatch", false)) else "派遣异闻"
		elif src_tag == "dockside_roster" or src_tag == "dockside_candidate":
			_source_badge.visible = true
			_source_badge.text = "舷边候船"
		else:
			_source_badge.visible = false
			_source_badge.text = ""
	if _illustration_frame != null:
		_illustration_frame.visible = (src_tag != "dockside_roster")
	if _stage_label != null:
		var stage_text: String = str(card_data.get("stage_label", "")).strip_edges()
		_stage_label.text = stage_text
		_stage_label.visible = stage_text != ""
	if _dispatch_reward_label != null:
		var reward_txt: String = str(card_data.get("dispatch_reward_text", "")).strip_edges()
		_dispatch_reward_label.text = reward_txt
		_dispatch_reward_label.visible = reward_txt != ""
	if _title_label != null:
		_title_label.text = str(card_data.get("title", ""))
	if _body_label != null:
		_body_label.text = str(card_data.get("body", ""))
		if synergies != null and _crew_registry != null:
			var guests := {}
			for option: Dictionary in card_data.get("options", []):
				if not option.get("visible", true):
					continue
				for effect: Dictionary in option.get("effects", []):
					if effect.type == "recruit_crew":
						var guest := _crew_registry.get_card(effect.params.card_id)
						var tags := synergies.tag_text(guest)
						if not tags.is_empty():
							guests[guest.name] = tags
			for guest_name in guests:
				_body_label.text += "\n%s  ·  %s" % [guest_name, guests[guest_name]]
	_refresh_text_theme_colors()
	_refresh_illustration(
		str(card_data.get("illustration_key", "")),
		str(card_data.get("illustration_path", card_data.get("dispatch_illustration_path", "")))
	)
	_refresh_speaker_badge()
	_rebuild_options(card_data.get("options", []) as Array)


func _refresh_illustration(illustration_key: String, direct_path: String = "") -> void:
	if _illustration_rect == null or _illustration_placeholder == null:
		return
	var tex: Texture2D = null
	if not _whitebox_mode and direct_path.strip_edges() != "":
		if ResourceLoader.exists(direct_path, "Texture2D"):
			tex = ResourceLoader.load(direct_path) as Texture2D
	if tex == null and not _whitebox_mode and illustration_key != "":
		var path: String = get_illustration_path(illustration_key)
		if path != "" and ResourceLoader.exists(path):
			tex = ResourceLoader.load(path) as Texture2D
	if tex != null:
		_illustration_rect.texture = tex
		_illustration_rect.visible = true
		_illustration_placeholder.visible = false
	else:
		_illustration_rect.texture = null
		_illustration_rect.visible = false
		_illustration_placeholder.visible = true
		if _placeholder_label != null:
			var tag: String = "白盒示意插图" if _whitebox_mode else "和纸示意插图"
			_placeholder_label.text = "%s\n%s" % [tag, illustration_key if illustration_key != "" else "(无插图键)"]


## 递归扫描事件插图目录（支持 generic/、special/、weather/ 等分层子目录）建立 key -> res://... 索引。
## .pck 导出兼容：先加载 manifest 中由 ResourceLoader.exists 校验的条目（不因目录枚举失败而跳过），
## 再优先使用 Godot 4 的 ResourceLoader.list_directory() 枚举并回退 DirAccess（剥离 .import/.remap 并去重）。
func rebuild_illustration_index(root_dir: String = EVENT_SPRITE_DIR) -> Dictionary:
	var clean_root: String = root_dir.strip_edges().trim_suffix("/")
	_illustration_index_root = clean_root
	_illustration_index_built = true
	_illustration_index.clear()
	_illustration_duplicates.clear()
	if clean_root == "":
		return {}

	var declared: Dictionary = {}
	if clean_root == EVENT_SPRITE_DIR.trim_suffix("/"):
		var manifest := ConfigLoader.load_dict(CrewArtLibrary.ART_MANIFEST_PATH)
		for key: String in ConfigLoader.get_dict(manifest, "event_illustrations"):
			var path: String = manifest.event_illustrations[key]
			if ResourceLoader.exists(path, "Texture2D"):
				declared[key] = path
	_illustration_index.merge(declared)
	var rel_files: Array[String] = []
	_collect_image_files_recursive(clean_root, "", rel_files)
	rel_files.sort_custom(func(a: String, b: String) -> bool:
		var la: String = a.to_lower()
		var lb: String = b.to_lower()
		return (a < b) if la == lb else (la < lb)
	)
	for rel: String in rel_files:
		var full_path: String = "%s/%s" % [clean_root, rel]
		var key: String = rel.get_file().get_basename().strip_edges()
		if key == "" or declared.has(key):
			continue
		if _illustration_index.has(key):
			var dup_msg: String = "EventModal: 检测到重名事件插图 key '%s'（保留 %s，忽略 %s）" % [
				key, str(_illustration_index[key]), full_path
			]
			_illustration_duplicates.append(dup_msg)
			push_warning(dup_msg)
			continue
		_illustration_index[key] = full_path
	return _illustration_index.duplicate()


## 查询指定插图键映射到的贴图资源路径；缺失返回空串。
func get_illustration_path(illustration_key: String, root_dir: String = EVENT_SPRITE_DIR) -> String:
	var clean_root: String = root_dir.strip_edges().trim_suffix("/")
	if not _illustration_index_built or _illustration_index_root != clean_root:
		rebuild_illustration_index(clean_root)
	var clean_key: String = illustration_key.strip_edges()
	if clean_key == "":
		return ""
	return str(_illustration_index.get(clean_key, ""))


## 只读查询：最近一次插图扫描捕获到的重名键告警列表。
func get_illustration_duplicates() -> Array[String]:
	return _illustration_duplicates.duplicate()


static func _normalize_pck_entry_name(entry_name: String) -> String:
	var normalized: String = entry_name
	if normalized.ends_with(".import"):
		normalized = normalized.trim_suffix(".import")
	elif normalized.ends_with(".remap"):
		normalized = normalized.trim_suffix(".remap")
	return normalized


static func _collect_image_files_recursive(base_dir: String, rel_prefix: String, out_rel_paths: Array[String]) -> void:
	var full_dir: String = base_dir if rel_prefix == "" else "%s/%s" % [base_dir, rel_prefix]
	var seen: Dictionary = {}
	var used_resource_list := false
	if full_dir.begins_with("res://"):
		var entries: PackedStringArray = ResourceLoader.list_directory(full_dir)
		if not entries.is_empty():
			used_resource_list = true
			for raw_entry: String in entries:
				if raw_entry == "" or raw_entry.begins_with("."):
					continue
				if raw_entry.ends_with("/"):
					var sub_name: String = raw_entry.trim_suffix("/")
					var next_dir_rel: String = sub_name if rel_prefix == "" else "%s/%s" % [rel_prefix, sub_name]
					_collect_image_files_recursive(base_dir, next_dir_rel, out_rel_paths)
				else:
					var normalized: String = _normalize_pck_entry_name(raw_entry)
					if ALLOWED_IMAGE_EXTS.has(normalized.get_extension().to_lower()) and not seen.has(normalized):
						seen[normalized] = true
						var next_rel: String = normalized if rel_prefix == "" else "%s/%s" % [rel_prefix, normalized]
						out_rel_paths.append(next_rel)
	if used_resource_list:
		return
	var dir: DirAccess = DirAccess.open(full_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry_name: String = dir.get_next()
	while entry_name != "":
		if not entry_name.begins_with("."):
			if dir.current_is_dir():
				var next_dir_rel: String = entry_name if rel_prefix == "" else "%s/%s" % [rel_prefix, entry_name]
				_collect_image_files_recursive(base_dir, next_dir_rel, out_rel_paths)
			else:
				var normalized: String = _normalize_pck_entry_name(entry_name)
				if ALLOWED_IMAGE_EXTS.has(normalized.get_extension().to_lower()) and not seen.has(normalized):
					seen[normalized] = true
					var next_rel: String = normalized if rel_prefix == "" else "%s/%s" % [rel_prefix, normalized]
					out_rel_paths.append(next_rel)
		entry_name = dir.get_next()
	dir.list_dir_end()


func _resolve_guest_portrait_texture(portrait_key: String) -> Texture2D:
	if portrait_key.strip_edges() == "":
		return null
	var manifest: Dictionary = ConfigLoader.load_dict(CrewArtLibrary.ART_MANIFEST_PATH)
	var gp: Dictionary = manifest.get("guest_portraits", {}) as Dictionary if manifest.get("guest_portraits", null) is Dictionary else {}
	var path: String = str(gp.get(portrait_key.strip_edges(), "")).strip_edges()
	if path == "" and portrait_key.strip_edges().begins_with("res://"):
		path = portrait_key.strip_edges()
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _refresh_speaker_badge() -> void:
	if _speaker_badge == null:
		return
	_speaker_fallback.autowrap_mode = TextServer.AUTOWRAP_OFF
	_speaker_fallback.remove_theme_font_size_override("font_size")
	_speaker_badge.tooltip_text = ""
	if _guest_name_plate != null:
		_guest_name_plate.visible = false
	_speaker_badge.custom_minimum_size = SPEAKER_BADGE_SIZE

	var guest_name: String = str(_current_card_data.get("speaker_name", "")).strip_edges()
	var guest_portrait_key: String = str(_current_card_data.get("speaker_portrait_key", "")).strip_edges()
	if guest_portrait_key != "" or guest_name != "":
		var guest_tex: Texture2D = _resolve_guest_portrait_texture(guest_portrait_key) if not _whitebox_mode else null
		if guest_tex != null:
			_speaker_portrait.texture = guest_tex
			_speaker_portrait.visible = true
			_speaker_fallback.visible = false
			var p_sb := StyleBoxFlat.new()
			p_sb.bg_color = Color(0.16, 0.13, 0.10, 0.94)
			p_sb.border_color = Color("e8c982")
			p_sb.set_border_width_all(2)
			p_sb.set_corner_radius_all(4)
			p_sb.set_content_margin_all(2.0)
			_speaker_badge.add_theme_stylebox_override("panel", p_sb)
			if guest_name != "" and _guest_name_plate != null and guest_name_label != null:
				guest_name_label.text = guest_name
				guest_name_label.add_theme_font_size_override("font_size", 13)
				guest_name_label.add_theme_color_override("font_color", Color("f7ead0"))
				_guest_name_plate.tooltip_text = guest_name
				_guest_name_plate.visible = true
			_speaker_badge.tooltip_text = guest_name
			_speaker_badge.visible = true
			return
		if guest_name != "":
			_speaker_portrait.texture = null
			_speaker_portrait.visible = false
			_speaker_fallback.text = guest_name
			_speaker_fallback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_speaker_fallback.add_theme_font_size_override("font_size", 10)
			_speaker_fallback.add_theme_color_override("font_color", Color("f4efe2"))
			_speaker_fallback.visible = true
			var text_sb := StyleBoxFlat.new()
			text_sb.bg_color = Color(0.16, 0.13, 0.10, 0.94)
			text_sb.border_color = Color("e8c982")
			text_sb.set_border_width_all(2)
			text_sb.set_corner_radius_all(4)
			text_sb.set_content_margin_all(3.0)
			_speaker_badge.add_theme_stylebox_override("panel", text_sb)
			_speaker_badge.tooltip_text = guest_name
			_speaker_badge.visible = true
			return

	var speaker_id: String = str(_current_card_data.get("speaker_card_id", "")).strip_edges()
	if speaker_id.is_empty() or speaker_id == "captain":
		speaker_id = String(_event_system.get_captain_speaker_id()) if _event_system != null else ""
	if speaker_id.is_empty():
		_speaker_portrait.texture = null
		_speaker_badge.visible = false
		return

	var card: Dictionary = {}
	if _crew_registry != null:
		card = _crew_registry.get_card(StringName(speaker_id))
	var art_key: String = str(card.get("art_key", "")).strip_edges()
	var short_tag: String = str(card.get("short_tag", speaker_id.substr(0, 1)))
	var palette: Dictionary = card.get("palette", {}) as Dictionary
	var primary_str: String = str(palette.get("primary", "#5C7EA8"))
	var accent_str: String = str(palette.get("accent", "#F4EFE2"))
	var primary_col: Color = Color.html(primary_str) if Color.html_is_valid(primary_str) else Color(0.36, 0.49, 0.66)
	var accent_col: Color = Color.html(accent_str) if Color.html_is_valid(accent_str) else Color(0.96, 0.94, 0.89)

	var badge_sb: StyleBoxFlat = StyleBoxFlat.new()
	badge_sb.bg_color = primary_col if _whitebox_mode else Color(0.16, 0.13, 0.10, 0.92)
	badge_sb.border_color = accent_col
	badge_sb.set_border_width_all(2)
	badge_sb.set_corner_radius_all(4)
	_speaker_badge.add_theme_stylebox_override("panel", badge_sb)

	_ensure_art_library()
	var tex: Texture2D = null
	if not _whitebox_mode and _art_library != null:
		if art_key != "":
			tex = _art_library.get_texture("%s_idle" % art_key)
			if tex == null and art_key.begins_with("crew_"):
				tex = _art_library.get_texture("%s_idle" % art_key.trim_prefix("crew_"))
		if tex == null:
			tex = _art_library.get_texture("%s_idle" % speaker_id)

	if tex != null:
		_speaker_portrait.texture = tex
		_speaker_portrait.visible = true
		_speaker_fallback.visible = false
	else:
		_speaker_portrait.texture = null
		_speaker_portrait.visible = false
		_speaker_fallback.text = short_tag
		_speaker_fallback.add_theme_color_override("font_color", accent_col)
		_speaker_fallback.visible = true
	_speaker_badge.visible = true


func _clear_options() -> void:
	_option_buttons.clear()
	if _options_box == null:
		return
	for child: Node in _options_box.get_children():
		_options_box.remove_child(child)
		child.queue_free()


func _rebuild_options(options: Array) -> void:
	_clear_options()
	if _options_box == null:
		return
	for opt_var: Variant in options:
		if not (opt_var is Dictionary):
			continue
		var opt: Dictionary = opt_var as Dictionary
		var unlocked: bool = bool(opt.get("unlocked", true))
		var hide_if_locked: bool = bool(opt.get("hide_if_locked", false))
		if not opt.get("visible", true) or (not unlocked and hide_if_locked):
			continue

		var opt_id: StringName = opt.get("id", &"") as StringName
		var label_text: String = str(opt.get("label", ""))
		var hint_text: String = str(opt.get("effect_hint", "")).strip_edges()

		var btn: Button = Button.new()
		btn.name = "Option_%s" % String(opt_id)
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.disabled = not unlocked
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.theme_type_variation = &"HudToolbarButton"
		if hint_text != "":
			btn.text = "%s  —  %s" % [label_text, hint_text]
		else:
			btn.text = label_text
		if not unlocked:
			btn.text = str(opt.get("lock_reason", "")) + " " + btn.text
		var lethal_warning: String = str(opt.get("lethal_hull_warning", "")).strip_edges()
		if lethal_warning != "":
			btn.text = btn.text + "  " + lethal_warning
		var payload_var: Variant = opt.get("dispatch_payload", null)
		var tactical_route: String = str((payload_var as Dictionary).get("route", "")) if payload_var is Dictionary else ""
		if tactical_route == "emergency":
			if not btn.text.begins_with("【"):
				btn.text = "【应急整备】" + btn.text
			_apply_tactical_button_style(btn, Color("342416"), Color("D2974E"), Color("FFF2D8"))
		elif tactical_route == "treasure":
			if not btn.text.begins_with("【"):
				btn.text = "【稀缺珍宝】" + btn.text
			_apply_tactical_button_style(btn, Color("1A2F26"), Color("6AB58A"), Color("E8FAF0"))
		else:
			_apply_option_button_style(btn, unlocked)
			if String(opt_id) == "dispatch_confirm" or bool(opt.get("primary", false)):
				UkiyoThemePack.apply_cinnabar_button(btn, 8.0, 4.0)
		if lethal_warning != "":
			# 醒目红字：船体仅剩 1 时扣船体选项整行转朱红并保留警示后缀，仍可点击。
			btn.add_theme_color_override("font_color", Color(1.0, 0.42, 0.34, 1.0))
			btn.add_theme_color_override("font_hover_color", Color(1.0, 0.56, 0.46, 1.0))
			btn.tooltip_text = lethal_warning
		btn.pressed.connect(_on_option_pressed.bind(opt_id))
		_options_box.add_child(btn)
		_option_buttons[opt_id] = btn


func _apply_tactical_button_style(btn: Button, bg: Color, border: Color, text_col: Color) -> void:
	for state_name: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg.lightened(0.10) if state_name == "hover" else (bg.darkened(0.12) if state_name == "pressed" else bg)
		sb.border_color = border.lightened(0.12) if state_name == "hover" else border
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		btn.add_theme_stylebox_override(state_name, sb)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_focus_color", text_col)


func _apply_option_button_style(btn: Button, unlocked: bool) -> void:
	UkiyoThemePack.apply_wood_button(btn, 8.0, 4.0)
	if not unlocked:
		btn.add_theme_color_override("font_disabled_color", Color(0.86, 0.80, 0.70, 0.92))


func _on_option_pressed(option_id: StringName) -> void:
	if _event_system != null:
		_event_system.resolve_option(option_id)
