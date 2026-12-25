class_name ArtworkModal
extends Control

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
## 5.1B 局内统一名作弹窗宿主：奇观演出（WONDER）/ 装饰框挂画面板（FRAME）/
## 全屏鉴赏（PREVIEW）/ 永久图鉴（GALLERY）。
## 全屏铺满、弹窗开启时 _input 吞掉全部按键（仅 Esc 弹出一层返回栈），鼠标点击由全屏 STOP 控件在 GUI 阶段消化。

signal changed

signal closed

signal receive_visitor_requested

enum Mode { CLOSED, WONDER, FRAME, PREVIEW, GALLERY }

const WONDER_HEADING_TEXT: String = "名作重现"
const COMPLETION_HEADING_TEXT: String = "全收集典藏 · 纪念致敬"
const WONDER_HINT_TEXT: String = "点击继续 · Esc"
const FRAME_HEADING_TEXT: String = "舱内装饰框"
const FRAME_EMPTY_TEXT: String = "此装饰框尚未挂画"
const FRAME_INFO_EMPTY_TEXT: String = "空框 · 打捞到名作后可在白昼挂入此处"
const FRAME_NIGHT_LOCK_TEXT: String = "夜间航行中，装饰框暂时锁定。可鉴赏名作，白昼后可免费更换。"
const FRAME_INVENTORY_FORMAT: String = "本局已打捞名作（已拥有 %d / 总启用数 %d）"

## 挂载 / 卸载失败的清晰中文提示（与 ArtworkSystem._result 的 reason 键一一对应）。
const RESULT_MESSAGES: Dictionary = {
	&"phase_locked": "夜间航行中，装饰框暂时锁定。可鉴赏名作，白昼后可免费更换。",
	&"invalid_frame": "这不是可用的装饰框。",
	&"unknown_artwork": "未知的名作。",
	&"disabled_artwork": "该名作当前未启用。",
	&"not_owned": "尚未打捞到这幅名作。",
	&"already_mounted": "这幅名作已挂在其他装饰框上。",
}

const BACKDROP_WONDER: Color = Color(0.024, 0.043, 0.086, 0.90)
const BACKDROP_FRAME: Color = Color(0.020, 0.035, 0.070, 0.86)
const BACKDROP_PREVIEW: Color = Color(0.012, 0.020, 0.040, 0.96)
const BACKDROP_GALLERY: Color = Color(0.08, 0.055, 0.04, 0.94)
## 低饱和金细边框。
const GOLD_BORDER_COLOR: Color = Color("8f7b54")

const WONDER_TIMELINE := {
	"backdrop_fade": 0.3,
	"sfx_delay": 0.1,
	"image_fade_delay": 0.1,
	"image_fade": 0.6,
	"image_scale_delay": 0.1,
	"image_scale": 3.1,
	"image_scale_from": 0.94,
	"title_delay": 0.7,
	"category_delay": 0.85,
	"epigraph_delay": 1.0,
	"modifiers_delay": 1.15,
	"origin_delay": 1.3,
	"text_fade": 0.35,
}

var _registry: ArtworkCardRegistry = null
var _store: ArtGalleryStore = null
var _artworks: ArtworkSystem = null
var _cycle: GameCycle = null

var _mode: Mode = Mode.CLOSED
var _frame_id: int = GridModel.NO_OCCUPANT
var _frame_message: String = ""
var _frame_rows: Dictionary = {}
var _candidate_id: StringName = &""
var _preview_artwork_id: StringName = &""
var _preview_from_frame: bool = false
var _wonder_artwork_id: StringName = &""
var _wonder_tween: Tween = null
var _wonder_serial: int = 0
var _wonder_sfx_played: bool = false
var _wonder_sfx_play_result: bool = false
var _thumb_cache: Dictionary = {}

# —— 根层 ——
var _backdrop: ColorRect

# —— WONDER ——
var _wonder_layer: Control
var _wonder_card: PanelContainer
var _wonder_title: Label
var _wonder_detail: ArtworkDetailView
var _wonder_hint: Label

# —— FRAME ——
var _frame_layer: Control
var _frame_panel: PanelContainer
var _frame_heading: Label
var _frame_close_button: Button
var _frame_thumb: TextureRect
var _frame_empty_label: Label
var _frame_preview_button: Button
var _frame_detail: ArtworkDetailView
var _frame_info_empty: Label
var _frame_lock_label: Label
var _frame_message_label: Label
var _frame_visitor_bar: HBoxContainer
var _frame_visitor_label: Label
var _frame_receive_button: Button
var _visitor_status_provider: Callable = Callable()
var _visitor_receive_handler: Callable = Callable()
var _frame_inventory_title: Label
var _frame_scroll: ScrollContainer
var _frame_list: VBoxContainer

# —— PREVIEW（装饰框 → 全屏鉴赏）——
var _preview_layer: Control
var _preview_detail: ArtworkDetailView
var _preview_back_button: Button
var _preview_hint: Label

# —— GALLERY ——
var _gallery_layer: Control
var _gallery_view: ArtworkGalleryView


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_as_relative = true
	z_index = 120
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _exit_tree() -> void:
	_kill_wonder_tween()
	_disconnect_signals()


# ———————————————————————— UI 构建 ————————————————————————

func _make_flat_style(bg: Color, border: Color, border_width: int = 2, margin: int = 20) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(float(margin))
	return style


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "ModalBackdrop"
	_backdrop.color = BACKDROP_WONDER
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)

	_build_wonder_layer()
	_build_frame_layer()
	_build_preview_layer()
	_build_gallery_layer()
	_hide_all_layers()


func _build_wonder_layer() -> void:
	_wonder_layer = Control.new()
	_wonder_layer.name = "WonderLayer"
	_wonder_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_wonder_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wonder_layer.gui_input.connect(_on_wonder_layer_gui_input)
	add_child(_wonder_layer)

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wonder_layer.add_child(center)

	_wonder_card = PanelContainer.new()
	_wonder_card.name = "WonderCard"
	_wonder_card.custom_minimum_size = Vector2(960, 644)
	_wonder_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wonder_card.add_theme_stylebox_override("panel",
		_make_flat_style(Color(0.035, 0.06, 0.105, 0.62), GOLD_BORDER_COLOR, 2, 22))
	center.add_child(_wonder_card)

	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	_wonder_card.add_child(box)

	_wonder_title = Label.new()
	_wonder_title.name = "WonderHeading"
	_wonder_title.text = WONDER_HEADING_TEXT
	_wonder_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wonder_title.theme_type_variation = &"HeadingLabel"
	_wonder_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_wonder_title)

	_wonder_detail = ArtworkDetailView.new()
	_wonder_detail.name = "WonderDetail"
	_wonder_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wonder_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wonder_detail.custom_minimum_size = Vector2(0, 480)
	box.add_child(_wonder_detail)

	_wonder_hint = Label.new()
	_wonder_hint.name = "WonderHint"
	_wonder_hint.text = WONDER_HINT_TEXT
	_wonder_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wonder_hint.theme_type_variation = &"CaptionLabel"
	_wonder_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_wonder_hint)


func _build_frame_layer() -> void:
	_frame_layer = Control.new()
	_frame_layer.name = "FrameLayer"
	_frame_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_frame_layer)

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame_layer.add_child(center)

	_frame_panel = PanelContainer.new()
	_frame_panel.name = "FramePanel"
	_frame_panel.custom_minimum_size = Vector2(1060, 0)
	_frame_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	UkiyoThemePack.apply_cedar_panel(_frame_panel, Vector4(18.0, 18.0, 18.0, 18.0), 36.0)
	center.add_child(_frame_panel)

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_frame_panel.add_child(box)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	box.add_child(header)
	_frame_heading = Label.new()
	_frame_heading.text = FRAME_HEADING_TEXT
	_frame_heading.theme_type_variation = &"HeadingLabel"
	header.add_child(_frame_heading)
	var header_spacer: Control = Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(header_spacer)
	_frame_close_button = Button.new()
	_frame_close_button.name = "FrameCloseButton"
	_frame_close_button.text = "关闭"
	_frame_close_button.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_wood_button(_frame_close_button, 14.0, 3.0)
	UkiyoThemePack.attach_keycap(_frame_close_button, "Esc", "right", 6.0)
	_frame_close_button.pressed.connect(close_all)
	header.add_child(_frame_close_button)

	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	box.add_child(body)

	var left: VBoxContainer = VBoxContainer.new()
	left.custom_minimum_size = Vector2(320, 0)
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)
	_frame_thumb = TextureRect.new()
	_frame_thumb.name = "FrameThumbnail"
	_frame_thumb.custom_minimum_size = Vector2(300, 169)
	_frame_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_frame_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_frame_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(_frame_thumb)
	_frame_empty_label = Label.new()
	_frame_empty_label.text = FRAME_EMPTY_TEXT
	_frame_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_frame_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_frame_empty_label.add_theme_color_override("font_color", Color(0.62, 0.66, 0.74))
	left.add_child(_frame_empty_label)
	_frame_preview_button = Button.new()
	_frame_preview_button.name = "FramePreviewButton"
	_frame_preview_button.text = "全屏鉴赏"
	_frame_preview_button.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_wood_button(_frame_preview_button, 8.0, 3.0)
	_frame_preview_button.pressed.connect(_on_preview_from_frame_pressed)
	left.add_child(_frame_preview_button)

	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)
	_frame_detail = ArtworkDetailView.new()
	_frame_detail.name = "FrameDetail"
	_frame_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame_detail.custom_minimum_size = Vector2(0, 214)
	_frame_detail.set_image_visible(false)
	right.add_child(_frame_detail)
	_frame_info_empty = Label.new()
	_frame_info_empty.text = FRAME_INFO_EMPTY_TEXT
	_frame_info_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_frame_info_empty.add_theme_color_override("font_color", Color(0.62, 0.66, 0.74))
	_frame_info_empty.visible = false
	right.add_child(_frame_info_empty)

	_frame_lock_label = Label.new()
	_frame_lock_label.name = "FrameLockLabel"
	_frame_lock_label.text = FRAME_NIGHT_LOCK_TEXT
	_frame_lock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_frame_lock_label.theme_type_variation = &"BodyLabel"
	_frame_lock_label.add_theme_color_override("font_color", Color("ffcf7a"))
	_frame_lock_label.visible = false
	box.add_child(_frame_lock_label)

	_frame_message_label = Label.new()
	_frame_message_label.name = "FrameMessageLabel"
	_frame_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_frame_message_label.theme_type_variation = &"BodyLabel"
	_frame_message_label.add_theme_color_override("font_color", Color("9ad6a8"))
	_frame_message_label.visible = false
	box.add_child(_frame_message_label)

	_frame_visitor_bar = HBoxContainer.new()
	_frame_visitor_bar.name = "FrameVisitorBar"
	_frame_visitor_bar.add_theme_constant_override("separation", 10)
	box.add_child(_frame_visitor_bar)
	_frame_visitor_label = Label.new()
	_frame_visitor_label.name = "FrameVisitorLabel"
	_frame_visitor_label.theme_type_variation = &"CaptionLabel"
	_frame_visitor_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame_visitor_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_frame_visitor_label.add_theme_color_override("font_color", Color("e8d49b"))
	_frame_visitor_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_visitor_bar.add_child(_frame_visitor_label)
	_frame_receive_button = Button.new()
	_frame_receive_button.name = "FrameReceiveVisitorButton"
	_frame_receive_button.text = "接待访客"
	_frame_receive_button.focus_mode = Control.FOCUS_NONE
	_frame_receive_button.custom_minimum_size = Vector2(96, 30)
	UkiyoThemePack.apply_wood_button(_frame_receive_button, 8.0, 3.0)
	_frame_receive_button.pressed.connect(_request_receive_visitor)
	_frame_visitor_bar.add_child(_frame_receive_button)

	_frame_inventory_title = Label.new()
	_frame_inventory_title.name = "FrameInventoryTitle"
	_frame_inventory_title.theme_type_variation = &"SubheadingLabel"
	box.add_child(_frame_inventory_title)

	_frame_scroll = ScrollContainer.new()
	_frame_scroll.custom_minimum_size = Vector2(0, 172)
	_frame_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_frame_scroll)
	_frame_list = VBoxContainer.new()
	_frame_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame_list.add_theme_constant_override("separation", 6)
	_frame_scroll.add_child(_frame_list)


func _build_preview_layer() -> void:
	_preview_layer = Control.new()
	_preview_layer.name = "PreviewLayer"
	_preview_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_preview_layer)

	_preview_detail = ArtworkDetailView.new()
	_preview_detail.name = "PreviewDetail"
	_preview_detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_detail.offset_left = 20
	_preview_detail.offset_top = 20
	_preview_detail.offset_right = -20
	_preview_detail.offset_bottom = -44
	_preview_layer.add_child(_preview_detail)

	_preview_back_button = Button.new()
	_preview_back_button.name = "PreviewBackButton"
	_preview_back_button.text = "返回 [Esc]"
	_preview_back_button.focus_mode = Control.FOCUS_NONE
	_preview_back_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_preview_back_button.offset_left = -136
	_preview_back_button.offset_right = -20
	_preview_back_button.offset_top = 12
	_preview_back_button.offset_bottom = 46
	UkiyoThemePack.apply_wood_button(_preview_back_button, 8.0, 3.0)
	_preview_back_button.pressed.connect(close_top)
	_preview_layer.add_child(_preview_back_button)

	_preview_hint = Label.new()
	_preview_hint.text = ArtworkDetailView.PREVIEW_HINT_TEXT
	_preview_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_hint.theme_type_variation = &"CaptionLabel"
	_preview_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_preview_hint.offset_top = -36
	_preview_hint.offset_bottom = -8
	_preview_layer.add_child(_preview_hint)


func _build_gallery_layer() -> void:
	_gallery_layer = Control.new()
	_gallery_layer.name = "GalleryLayer"
	_gallery_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gallery_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_gallery_layer)

	_gallery_view = ArtworkGalleryView.new()
	_gallery_view.name = "GalleryView"
	_gallery_layer.add_child(_gallery_view)
	_gallery_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gallery_view.close_requested.connect(_on_gallery_close_requested)
	_gallery_view.changed.connect(_on_gallery_changed)
	_gallery_view.receive_visitor_requested.connect(_request_receive_visitor)


func _show_layer(active: Control) -> void:
	for layer: Control in [_wonder_layer, _frame_layer, _preview_layer, _gallery_layer]:
		layer.visible = layer == active


func _hide_all_layers() -> void:
	for layer: Control in [_wonder_layer, _frame_layer, _preview_layer, _gallery_layer]:
		layer.visible = false


# ———————————————————————— 绑定与信号 ————————————————————————

func setup(registry: ArtworkCardRegistry, store: ArtGalleryStore, artworks: ArtworkSystem,
		cycle: GameCycle) -> void:
	_disconnect_signals()
	_registry = registry
	_store = store
	_artworks = artworks
	_cycle = cycle
	if _gallery_view != null:
		_gallery_view.setup(registry, store)
		_gallery_view.bind_curation_context(_artworks, _visitor_status_provider)
	_refresh_frame_visitor_bar()
	if _artworks != null and not _artworks.mounts_changed.is_connected(_on_mounts_changed):
		_artworks.mounts_changed.connect(_on_mounts_changed)
	if _artworks != null and not _artworks.spatial_state_changed.is_connected(_on_spatial_state_changed):
		_artworks.spatial_state_changed.connect(_on_spatial_state_changed)
	if not EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.connect(_on_grid_changed)


func _disconnect_signals() -> void:
	if _artworks != null and is_instance_valid(_artworks) and _artworks.mounts_changed.is_connected(_on_mounts_changed):
		_artworks.mounts_changed.disconnect(_on_mounts_changed)
	if _artworks != null and is_instance_valid(_artworks) and _artworks.spatial_state_changed.is_connected(_on_spatial_state_changed):
		_artworks.spatial_state_changed.disconnect(_on_spatial_state_changed)
	if EventBus.grid_changed.is_connected(_on_grid_changed):
		EventBus.grid_changed.disconnect(_on_grid_changed)


func _on_mounts_changed() -> void:
	if _mode == Mode.FRAME:
		_refresh_frame_panel()


func _on_spatial_state_changed() -> void:
	if _mode == Mode.FRAME:
		_update_frame_gallery_status()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _frame_panel != null:
		_fit_frame_panel_to_viewport()


func _on_grid_changed() -> void:
	if _mode == Mode.FRAME or (_mode == Mode.PREVIEW and _preview_from_frame):
		if _artworks == null or not _artworks.is_art_frame(_frame_id):
			_finish_close()


func _on_gallery_close_requested() -> void:
	if _mode == Mode.GALLERY:
		_finish_close()


func _on_gallery_changed() -> void:
	if _mode == Mode.GALLERY:
		changed.emit()


# ———————————————————————— 输入锁与分层返回栈 ————————————————————————

func _input(event: InputEvent) -> void:
	if _mode == Mode.CLOSED or not visible:
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.keycode == KEY_F3:
			return
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			close_top()


func _gui_input(event: InputEvent) -> void:
	if _mode == Mode.CLOSED or not visible:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if _mode == Mode.WONDER and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			accept_event()
			close_top()
			return
		accept_event()


func _on_wonder_layer_gui_input(event: InputEvent) -> void:
	if _mode != Mode.WONDER:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_wonder_layer.accept_event()
			close_top()


func is_open() -> bool:
	return _mode != Mode.CLOSED and visible


func get_mode() -> int:
	return _mode


func get_wonder_artwork_id() -> StringName:
	return _wonder_artwork_id


func get_frame_id() -> int:
	return _frame_id


func get_preview_artwork_id() -> StringName:
	return _preview_artwork_id


func is_preview_from_frame() -> bool:
	return _preview_from_frame


## 分层返回栈快照（用于验证 FRAME→PREVIEW→FRAME→CLOSED 与 GALLERY→DETAIL→PREVIEW→…）。
func get_screen_stack() -> Array[String]:
	match _mode:
		Mode.WONDER:
			return ["wonder"]
		Mode.FRAME:
			return ["frame"]
		Mode.PREVIEW:
			return ["frame", "preview"]
		Mode.GALLERY:
			if _gallery_view != null:
				return _gallery_view.get_screen_stack()
			return ["gallery"]
		_:
			return []


func get_stack_depth() -> int:
	return get_screen_stack().size()


## 仅弹出返回栈栈顶一层（Esc / 点击继续 / 返回按钮共用）。
func close_top() -> void:
	if _mode == Mode.CLOSED:
		return
	match _mode:
		Mode.WONDER, Mode.FRAME:
			_finish_close()
		Mode.PREVIEW:
			if _preview_from_frame:
				_preview_from_frame = false
				_preview_artwork_id = &""
				_preview_detail.reset_zoom()
				if _preview_detail.is_preview_mode():
					_preview_detail.set_preview_mode(false)
				_mode = Mode.FRAME
				_show_layer(_frame_layer)
				_backdrop.color = BACKDROP_FRAME
				_refresh_frame_panel()
				changed.emit()
			else:
				_finish_close()
		Mode.GALLERY:
			if not _gallery_view.handle_escape():
				_finish_close()


func close_all() -> void:
	if _mode == Mode.CLOSED and not visible:
		return
	_finish_close()


func _finish_close() -> void:
	_wonder_serial += 1
	_kill_wonder_tween()
	_reset_wonder_visuals()
	_wonder_detail.reset_origin_collapsed()
	_wonder_detail.set_passive(false)
	if _preview_detail.is_preview_mode():
		_preview_detail.set_preview_mode(false)
	_preview_detail.reset_zoom()
	_preview_detail.reset_origin_collapsed()
	if _gallery_view != null:
		_gallery_view.reset_to_list()
		if _gallery_view.is_open():
			_gallery_view.close()
	_mode = Mode.CLOSED
	_frame_id = GridModel.NO_OCCUPANT
	_frame_message = ""
	_frame_rows.clear()
	_candidate_id = &""
	_preview_artwork_id = &""
	_preview_from_frame = false
	_wonder_artwork_id = &""
	_hide_all_layers()
	_backdrop.modulate.a = 1.0
	hide()
	changed.emit()
	closed.emit()


func _reset_views_before_open() -> void:
	_kill_wonder_tween()
	_wonder_serial += 1
	_reset_wonder_visuals()
	_wonder_detail.reset_origin_collapsed()
	_wonder_detail.set_passive(false)
	if _preview_detail.is_preview_mode():
		_preview_detail.set_preview_mode(false)
	_preview_detail.reset_zoom()
	_frame_message = ""


# ———————————————————————— 打开入口 ————————————————————————

func open_wonder(artwork_id: StringName) -> bool:
	if _registry == null:
		return false
	var card: Dictionary = _registry.get_card(artwork_id)
	if card.is_empty():
		return false
	_reset_views_before_open()
	_mode = Mode.WONDER
	_wonder_artwork_id = artwork_id
	if _wonder_title != null:
		_wonder_title.text = COMPLETION_HEADING_TEXT if _registry.is_hidden_completion_reward(artwork_id) else WONDER_HEADING_TEXT
	_wonder_serial += 1
	_wonder_sfx_played = false
	_wonder_sfx_play_result = false
	show()
	_show_layer(_wonder_layer)
	_backdrop.color = BACKDROP_WONDER
	_backdrop.modulate.a = 0.0
	_wonder_detail.set_preview_mode(false)
	_wonder_detail.set_passive(true)
	_wonder_detail.show_card(card)
	_prepare_wonder_visuals()
	_start_wonder_timeline()
	changed.emit()
	return true


func open_frame(occupant_id: int) -> bool:
	if _artworks == null or _registry == null:
		return false
	if not _artworks.is_art_frame(occupant_id):
		return false
	_reset_views_before_open()
	_mode = Mode.FRAME
	_frame_id = occupant_id
	_frame_message = ""
	_candidate_id = &""
	if _artworks.can_edit() and _artworks.get_mounted_artwork(occupant_id) == &"":
		_candidate_id = _artworks.get_first_mountable_owned_id()
	show()
	_show_layer(_frame_layer)
	_backdrop.color = BACKDROP_FRAME
	_backdrop.modulate.a = 1.0
	_refresh_frame_panel()
	changed.emit()
	return true


func open_gallery() -> bool:
	if _registry == null or _store == null:
		return false
	_reset_views_before_open()
	_mode = Mode.GALLERY
	show()
	_show_layer(_gallery_layer)
	_backdrop.color = BACKDROP_GALLERY
	_backdrop.modulate.a = 1.0
	_gallery_view.open()
	changed.emit()
	return true


## 全屏高清鉴赏：仅允许当前已拥有（装饰框面板）或图鉴已解锁的作品进入。
func open_preview(artwork_id: StringName) -> bool:
	if _registry == null:
		return false
	if not _is_artwork_accessible(artwork_id):
		return false
	var card: Dictionary = _registry.get_card(artwork_id)
	if card.is_empty():
		return false
	_preview_from_frame = _mode == Mode.FRAME
	_preview_artwork_id = artwork_id
	_mode = Mode.PREVIEW
	_backdrop.color = BACKDROP_PREVIEW
	_backdrop.modulate.a = 1.0
	_show_layer(_preview_layer)
	_preview_detail.set_preview_mode(true)
	_preview_detail.show_card(card)
	_preview_detail.reset_zoom()
	changed.emit()
	return true


func _is_artwork_accessible(artwork_id: StringName) -> bool:
	if _artworks != null and _artworks.owns(artwork_id):
		return true
	if _store != null and _store.is_unlocked(String(artwork_id)):
		return true
	return false


func _on_preview_from_frame_pressed() -> void:
	if _artworks == null:
		return
	var mounted: StringName = _artworks.get_mounted_artwork(_frame_id)
	if mounted != &"":
		open_preview(mounted)


# ———————————————————————— 奇观演出时间线 ————————————————————————

func _prepare_wonder_visuals() -> void:
	_wonder_detail.image_frame.modulate.a = 0.0
	_wonder_detail.image_frame.scale = Vector2(WONDER_TIMELINE["image_scale_from"], WONDER_TIMELINE["image_scale_from"])
	_wonder_detail.image_frame.pivot_offset = _wonder_detail.image_frame.size * 0.5
	_wonder_detail.title_label.modulate.a = 0.0
	_wonder_detail.category_label.modulate.a = 0.0
	_wonder_detail.epigraph_label.modulate.a = 0.0
	_wonder_detail.modifier_box.modulate.a = 0.0
	_wonder_detail.origin_button.modulate.a = 0.0


func _start_wonder_timeline() -> void:
	_kill_wonder_tween()
	var serial: int = _wonder_serial
	var text_fade: float = float(WONDER_TIMELINE["text_fade"])
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(_backdrop, "modulate:a", 1.0, float(WONDER_TIMELINE["backdrop_fade"])).from(0.0)
	tween.tween_callback(_play_reveal_sfx.bind(serial)).set_delay(float(WONDER_TIMELINE["sfx_delay"]))
	tween.tween_property(_wonder_detail.image_frame, "modulate:a", 1.0, float(WONDER_TIMELINE["image_fade"])) \
		.from(0.0).set_delay(float(WONDER_TIMELINE["image_fade_delay"]))
	tween.tween_property(_wonder_detail.image_frame, "scale", Vector2.ONE, float(WONDER_TIMELINE["image_scale"])) \
		.from(Vector2(WONDER_TIMELINE["image_scale_from"], WONDER_TIMELINE["image_scale_from"])) \
		.set_delay(float(WONDER_TIMELINE["image_scale_delay"])) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_wonder_detail.title_label, "modulate:a", 1.0, text_fade) \
		.from(0.0).set_delay(float(WONDER_TIMELINE["title_delay"]))
	tween.tween_property(_wonder_detail.category_label, "modulate:a", 1.0, text_fade) \
		.from(0.0).set_delay(float(WONDER_TIMELINE["category_delay"]))
	tween.tween_property(_wonder_detail.epigraph_label, "modulate:a", 1.0, text_fade) \
		.from(0.0).set_delay(float(WONDER_TIMELINE["epigraph_delay"]))
	tween.tween_property(_wonder_detail.modifier_box, "modulate:a", 1.0, text_fade) \
		.from(0.0).set_delay(float(WONDER_TIMELINE["modifiers_delay"]))
	tween.tween_property(_wonder_detail.origin_button, "modulate:a", 1.0, text_fade) \
		.from(0.0).set_delay(float(WONDER_TIMELINE["origin_delay"]))
	_wonder_tween = tween
	tween.finished.connect(_on_wonder_tween_finished.bind(serial))


func _play_reveal_sfx(serial: int) -> void:
	if serial != _wonder_serial or _mode != Mode.WONDER:
		return
	_wonder_sfx_played = true
	_wonder_sfx_play_result = false
	if _registry == null:
		return
	var sfx_id: String = str(_registry.get_reveal_sfx_id())
	if sfx_id == "":
		return
	# 缺失或播放失败静默跳过（AudioManager.play 对未知 id 返回 false，不抛错）。
	_wonder_sfx_play_result = AudioManager.play(sfx_id)


func _on_wonder_tween_finished(serial: int) -> void:
	if serial == _wonder_serial:
		_wonder_tween = null


func _kill_wonder_tween() -> void:
	if _wonder_tween != null and _wonder_tween.is_valid():
		_wonder_tween.kill()
	_wonder_tween = null


func _reset_wonder_visuals() -> void:
	if _backdrop != null:
		_backdrop.modulate.a = 1.0
	if _wonder_detail == null:
		return
	_wonder_detail.image_frame.modulate.a = 1.0
	_wonder_detail.image_frame.scale = Vector2.ONE
	_wonder_detail.title_label.modulate.a = 1.0
	_wonder_detail.category_label.modulate.a = 1.0
	_wonder_detail.epigraph_label.modulate.a = 1.0
	_wonder_detail.modifier_box.modulate.a = 1.0
	_wonder_detail.origin_button.modulate.a = 1.0


# ———————————————————————— 装饰框面板 ————————————————————————

func _thumb_for(image_path: String) -> Texture2D:
	if _thumb_cache.has(image_path):
		return _thumb_cache[image_path] as Texture2D
	var tex: Texture2D = null
	if image_path != "" and ResourceLoader.exists(image_path):
		var res: Resource = load(image_path)
		if res is Texture2D:
			tex = res as Texture2D
	_thumb_cache[image_path] = tex
	return tex


func _refresh_frame_panel() -> void:
	if _artworks == null or _registry == null:
		return
	var mounted_id: StringName = _artworks.get_mounted_artwork(_frame_id)
	var mounted_card: Dictionary = _registry.get_card(mounted_id) if mounted_id != &"" else {}
	var has_art: bool = not mounted_card.is_empty()
	if has_art:
		_frame_thumb.texture = _thumb_for(str(mounted_card.get("image", "")))
		_frame_thumb.visible = true
		_frame_empty_label.visible = false
		_frame_preview_button.disabled = false
		_frame_detail.visible = true
		_frame_info_empty.visible = false
		_frame_detail.set_image_visible(false)
		_frame_detail.show_card(mounted_card)
	else:
		_frame_thumb.texture = null
		_frame_thumb.visible = false
		_frame_empty_label.visible = true
		_frame_preview_button.disabled = true
		_frame_detail.visible = false
		_frame_info_empty.visible = true
		_frame_detail.clear_card()

	var can_edit: bool = _artworks.can_edit()
	_frame_lock_label.visible = not can_edit
	_frame_message_label.text = _frame_message
	_frame_message_label.visible = _frame_message != ""
	if not can_edit:
		_candidate_id = &""
	elif _candidate_id != &"" and (not _artworks.owns(_candidate_id) or _artworks.get_artwork_holder(_candidate_id) != GridModel.NO_OCCUPANT):
		_candidate_id = &""
	_update_frame_gallery_status()

	for child: Node in _frame_list.get_children():
		_frame_list.remove_child(child)
		child.queue_free()
	_frame_rows.clear()

	var owned: Array[StringName] = []
	for id: StringName in _artworks.get_owned_ids():
		if _registry.is_enabled(id):
			owned.append(id)
	_frame_inventory_title.text = FRAME_INVENTORY_FORMAT % [owned.size(), _registry.get_enabled_ids().size()]
	if owned.is_empty():
		var none_label: Label = Label.new()
		none_label.text = "本局尚未打捞到名作。"
		none_label.add_theme_color_override("font_color", Color(0.62, 0.66, 0.74))
		_frame_list.add_child(none_label)
		return
	for aid: StringName in owned:
		_build_frame_row(aid, can_edit)
	_fit_frame_panel_to_viewport()


func _build_frame_row(artwork_id: StringName, can_edit: bool) -> void:
	var card: Dictionary = _registry.get_card(artwork_id)
	var holder: int = _artworks.get_artwork_holder(artwork_id)
	var is_here: bool = holder != GridModel.NO_OCCUPANT and holder == _frame_id
	var is_elsewhere: bool = holder != GridModel.NO_OCCUPANT and holder != _frame_id
	var status_text: String = "[当前挂载]" if is_here else ("[已挂于其他装饰框]" if is_elsewhere else "[可挂载]")

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.tooltip_text = "点击选择备选名作，预览挂入后展厅效果"
	row.gui_input.connect(_on_frame_row_gui_input.bind(artwork_id))
	_frame_list.add_child(row)

	var thumb: TextureRect = TextureRect.new()
	thumb.custom_minimum_size = Vector2(64, 36)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.texture = _thumb_for(str(card.get("image", "")))
	row.add_child(thumb)

	var text_col: VBoxContainer = VBoxContainer.new()
	text_col.name = "RowTextColumn"
	text_col.custom_minimum_size = Vector2.ZERO
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 1)
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text_col)

	var title: Label = Label.new()
	title.text = str(card.get("title", ""))
	title.theme_type_variation = &"SubheadingLabel"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(title)

	var spatial_tags: String = _artworks.get_mount_short_tag_text(_frame_id, artwork_id) if not is_elsewhere else ""
	var tag_label: Label = null
	if spatial_tags != "":
		tag_label = Label.new()
		tag_label.name = "SpatialTagLabel"
		tag_label.text = spatial_tags
		tag_label.theme_type_variation = &"CaptionLabel"
		tag_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tag_label.custom_minimum_size = Vector2.ZERO
		tag_label.add_theme_color_override("font_color", Color("9ad6a8"))
		tag_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_col.add_child(tag_label)

	var theme_tags: String = _artworks.get_mount_theme_tag_text(_frame_id, artwork_id) if not is_elsewhere else ""
	var theme_label: Label = null
	if theme_tags != "":
		theme_label = Label.new()
		theme_label.name = "ThemeTagLabel"
		theme_label.text = theme_tags
		theme_label.theme_type_variation = &"CaptionLabel"
		theme_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		theme_label.custom_minimum_size = Vector2.ZERO
		theme_label.add_theme_color_override("font_color", Color("e8d49b"))
		theme_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		theme_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_col.add_child(theme_label)

	var status_label: Label = Label.new()
	status_label.text = status_text
	status_label.theme_type_variation = &"CaptionLabel"
	if is_here:
		status_label.add_theme_color_override("font_color", Color("9ad6a8"))
	elif is_elsewhere:
		status_label.add_theme_color_override("font_color", Color("8b93a3"))
	else:
		status_label.add_theme_color_override("font_color", Color("c9b184"))
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(status_label)

	var button: Button = Button.new()
	button.text = "卸下" if is_here else "挂入"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(76, 30)
	button.disabled = (not can_edit) or is_elsewhere
	button.pressed.connect(_on_frame_row_pressed.bind(artwork_id))
	row.add_child(button)

	_frame_rows[artwork_id] = {
		"status": status_text,
		"button": button,
		"status_label": status_label,
		"spatial_tags": spatial_tags,
		"spatial_label": tag_label,
		"theme_tags": theme_tags,
		"theme_label": theme_label,
		"holder": holder,
		"is_current": is_here,
		"is_elsewhere": is_elsewhere,
	}


func _on_frame_row_gui_input(event: InputEvent, artwork_id: StringName) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			select_frame_candidate(artwork_id)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()


## 选中待挂备选名作（尚未点挂入）实时预览夜间展厅适配与同层联展；再次点选或清选不触发挂载。
func select_frame_candidate(artwork_id: StringName) -> bool:
	if _mode != Mode.FRAME or _artworks == null or _registry == null:
		return false
	if not _artworks.can_edit() or not _artworks.owns(artwork_id) or not _registry.has_card(artwork_id):
		return false
	_candidate_id = StringName(str(artwork_id))
	_update_frame_gallery_status()
	changed.emit()
	return true


func clear_frame_candidate() -> void:
	_candidate_id = &""
	if _mode == Mode.FRAME:
		_refresh_frame_panel()
	else:
		_update_frame_gallery_status()


func get_selected_candidate_id() -> StringName:
	return _candidate_id


func get_frame_gallery_status_text() -> String:
	return _frame_detail.get_spatial_status_text() if _frame_detail != null else ""


func get_frame_gallery_label() -> Label:
	return _frame_detail.spatial_status_label if _frame_detail != null else null


func get_frame_panel() -> PanelContainer:
	return _frame_panel


func _update_frame_gallery_status() -> void:
	if _frame_detail == null or _artworks == null:
		return
	_refresh_frame_visitor_bar()
	if _candidate_id != &"" and _artworks.can_edit() and _artworks.owns(_candidate_id):
		var prev: Dictionary = _artworks.get_mount_preview(_frame_id, _candidate_id)
		if bool(prev.get("ok", false)):
			var cand_card: Dictionary = _registry.get_card(_candidate_id)
			if str(_frame_detail.get_card().get("id", "")) != String(_candidate_id) or not _frame_detail.visible:
				_frame_detail.set_image_visible(false)
				_frame_detail.show_card(cand_card)
			_frame_detail.visible = true
			_frame_info_empty.visible = false
			var lines: PackedStringArray = PackedStringArray(prev.get("lines", []))
			var title: String = str(cand_card.get("title", ""))
			lines.insert(0, "备选《%s》（未挂入预览）" % title)
			_frame_detail.set_spatial_status("\n".join(lines))
			var theme_text: String = _artworks.get_theme_progress_text_for_art(_candidate_id)
			var cur_prev: Dictionary = _artworks.preview_mount_curation(_frame_id, _candidate_id)
			if bool(cur_prev.get("ok", false)) and not (cur_prev.get("lines", PackedStringArray()) as PackedStringArray).is_empty():
				var compact_delta: PackedStringArray = PackedStringArray()
				for dline: Variant in (cur_prev.get("lines", []) as Array):
					compact_delta.append(str(dline))
				theme_text = " · ".join(compact_delta)
			_frame_detail.set_theme_progress_text(theme_text)
			_fit_frame_panel_to_viewport()
			return
	if _artworks.get_mounted_artwork(_frame_id) != &"":
		_frame_detail.set_spatial_status(_artworks.get_frame_status_text(_frame_id))
		_frame_detail.set_theme_progress_text(_artworks.get_theme_progress_text_for_art(_artworks.get_mounted_artwork(_frame_id)))
	else:
		_frame_detail.set_spatial_status("")
		_frame_detail.set_theme_progress_text("")


func _fit_frame_panel_to_viewport() -> void:
	if _frame_panel == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280.0, 720.0)
	_frame_panel.custom_minimum_size.x = minf(1060.0, maxf(360.0, vp.x - 20.0))
	_frame_panel.custom_minimum_size.y = 0.0
	if _frame_detail != null:
		_frame_detail.custom_minimum_size.y = clampf(vp.y - 480.0, 140.0, 214.0)
	if _frame_scroll != null:
		_frame_scroll.custom_minimum_size.y = clampf(vp.y - 560.0, 80.0, 160.0)


func _on_frame_row_pressed(artwork_id: StringName) -> void:
	if _artworks == null or _registry == null:
		return
	var mounted: StringName = _artworks.get_mounted_artwork(_frame_id)
	var title: String = str(_registry.get_card(artwork_id).get("title", ""))
	var result: Dictionary
	if mounted == artwork_id:
		result = _artworks.try_unmount(_frame_id)
		if bool(result.get("ok", false)):
			_frame_message = "已卸下《%s》" % title
		else:
			_frame_message = _result_message(result)
	else:
		result = _artworks.try_mount(_frame_id, artwork_id)
		if bool(result.get("ok", false)):
			_frame_message = "已将《%s》挂入此框" % title
		else:
			_frame_message = _result_message(result)
	if bool(result.get("ok", false)):
		_candidate_id = &""
	_refresh_frame_panel()


func _result_message(result: Dictionary) -> String:
	var reason: String = str(result.get("reason", ""))
	return str(RESULT_MESSAGES.get(StringName(reason), "操作失败"))


# ———————————————————————— 查询接口（测试 / 沙盒） ————————————————————————

func get_wonder_detail() -> ArtworkDetailView:
	return _wonder_detail


func get_frame_detail() -> ArtworkDetailView:
	return _frame_detail


func get_preview_detail() -> ArtworkDetailView:
	return _preview_detail


func get_gallery_view() -> ArtworkGalleryView:
	return _gallery_view


func get_frame_rows() -> Dictionary:
	return _frame_rows


func get_frame_row(artwork_id: StringName) -> Dictionary:
	return _frame_rows.get(artwork_id, {}) as Dictionary


func get_frame_row_status(artwork_id: StringName) -> String:
	return str(get_frame_row(artwork_id).get("status", ""))


func get_frame_row_spatial_tags(artwork_id: StringName) -> String:
	return str(get_frame_row(artwork_id).get("spatial_tags", ""))


func get_frame_row_spatial_label(artwork_id: StringName) -> Label:
	return get_frame_row(artwork_id).get("spatial_label", null) as Label


func get_frame_row_theme_tags(artwork_id: StringName) -> String:
	return str(get_frame_row(artwork_id).get("theme_tags", ""))


func get_frame_row_theme_label(artwork_id: StringName) -> Label:
	return get_frame_row(artwork_id).get("theme_label", null) as Label


func get_frame_row_button(artwork_id: StringName) -> Button:
	return get_frame_row(artwork_id).get("button", null) as Button


func get_frame_message() -> String:
	return _frame_message


func get_frame_preview_button() -> Button:
	return _frame_preview_button


func get_frame_lock_label() -> Label:
	return _frame_lock_label


func bind_gallery_visit_host(status_provider: Callable, receive_handler: Callable) -> void:
	_visitor_status_provider = status_provider
	_visitor_receive_handler = receive_handler
	if _gallery_view != null:
		_gallery_view.bind_curation_context(_artworks, _visitor_status_provider)
	_refresh_frame_visitor_bar()


func _compute_frame_visitor_status() -> Dictionary:
	if _visitor_status_provider.is_valid():
		var res: Variant = _visitor_status_provider.call()
		if res is Dictionary:
			return (res as Dictionary).duplicate(true)
	var day_num: int = _cycle.day_index if _cycle != null else 1
	return {
		"can_receive": false,
		"reason_text": "白昼时段方可接待访客",
		"day": day_num,
		"next_available_day": maxi(5, day_num),
		"completed": 0,
		"limit": 2,
		"visited_names": [],
	}


func _refresh_frame_visitor_bar() -> void:
	if _frame_visitor_label == null or _frame_receive_button == null:
		return
	var st: Dictionary = _compute_frame_visitor_status()
	var can_receive: bool = bool(st.get("can_receive", false))
	_frame_visitor_label.text = ArtworkGalleryView.format_visitor_status_lines(st) + "\n同主题两幅成展，三幅成盛展"
	_frame_receive_button.disabled = not can_receive
	_frame_receive_button.tooltip_text = str(st.get("reason_text", "")) + "\n同主题两幅成展，三幅成盛展"
	ArtworkGalleryView.apply_receive_highlight(_frame_receive_button, can_receive)


func refresh_gallery_visit_status() -> void:
	_refresh_frame_visitor_bar()
	if _gallery_view != null:
		_gallery_view.refresh_visitor_status()


func _request_receive_visitor() -> void:
	receive_visitor_requested.emit()
	if _visitor_receive_handler.is_valid():
		_visitor_receive_handler.call()


func get_frame_visitor_bar() -> HBoxContainer:
	return _frame_visitor_bar


func get_frame_visitor_label() -> Label:
	return _frame_visitor_label


func get_frame_receive_button() -> Button:
	return _frame_receive_button


func get_frame_visitor_status_text() -> String:
	return _frame_visitor_label.text if _frame_visitor_label != null else ""


func get_wonder_tween() -> Tween:
	return _wonder_tween


func is_wonder_tween_active() -> bool:
	return _wonder_tween != null and _wonder_tween.is_valid() and _wonder_tween.is_running()


func has_wonder_sfx_played() -> bool:
	return _wonder_sfx_played


func get_wonder_sfx_play_result() -> bool:
	return _wonder_sfx_play_result


func get_backdrop() -> ColorRect:
	return _backdrop


func get_wonder_layer() -> Control:
	return _wonder_layer


func get_frame_layer() -> Control:
	return _frame_layer


func get_preview_layer() -> Control:
	return _preview_layer


func get_gallery_layer() -> Control:
	return _gallery_layer