class_name ArtworkGalleryView
extends Control

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
## 5.1B 永久图鉴界面（局内模态与导航覆盖层共用）。
## 首轮为纯前端展示：数据仅依赖 ArtworkCardRegistry 与 ArtGalleryStore。
## 列表：三分类页签 + 进度「已解锁 X / 总启用数」；未解锁仅显示统一暗色问号占位，
## 绝不暴露标题、题词、原图路径、原图文件名或缩略图；已解锁可进入详情与全屏缩放预览。

signal changed

signal close_requested

signal stage_changed(stage: int)

signal detail_opened(artwork_id: StringName)

signal preview_opened(artwork_id: StringName)

signal receive_visitor_requested

enum Stage { LIST, DETAIL, PREVIEW }

const BG_COLOR: Color = Color(0.094, 0.071, 0.055, 0.97) # #18120E 温润深焦漆木
const MUSEUM_GOLD_BORDER: Color = Color("B9914A")
const MUSEUM_CARD_BG: Color = Color(0.149, 0.106, 0.078, 0.96) # 暖深胡桃木
const MUSEUM_CARD_HOVER_BG: Color = Color(0.200, 0.145, 0.106, 0.98)
const MUSEUM_CARD_PRESSED_BG: Color = Color(0.118, 0.082, 0.059, 0.98)
const MUSEUM_LOCKED_BG: Color = Color(0.114, 0.086, 0.071, 0.92) # 暖暗炭木
const MUSEUM_LOCKED_BORDER: Color = Color(0.45, 0.36, 0.24, 0.65)
const MUSEUM_LOCKED_TEXT: Color = Color("7A6A58")
const LOCKED_PLACEHOLDER_TEXT: String = "未发现"
const LOCKED_DETAIL_TEXT: String = "尚未打捞"
const UNLOCKED_SUBTITLE: String = "已解锁 · 点击进入鉴赏"
const LOCKED_GLYPH: String = "？"
## 方案 A：隐藏彩蛋差分角标（金色，仅已解锁差分卡渲染）。
const VARIANT_BADGE_TEXT: String = "彩蛋差分"
const VARIANT_BADGE_COLOR: Color = Color("ffd76a")
## 汇总页签标识（「全部」）。
const CATEGORY_ALL: String = "all"
const CATEGORY_ALL_LABEL: String = "全部"

var _registry: ArtworkCardRegistry = null
var _store: ArtGalleryStore = null
var _stage: Stage = Stage.LIST
var _category: String = ""
var _categories: Array[String] = []
var _detail_artwork_id: StringName = &""
var _is_open: bool = false
var _unlocked_count: int = 0
var _total_count: int = 0
var _hidden_unlocked_count: int = 0
var _thumb_cache: Dictionary = {}
var _curation_source: Variant = null
var _visitor_status_provider: Callable = Callable()
var _visitor_panel: PanelContainer = null
var _visitor_bar: HBoxContainer = null
var _visitor_status_label: Label = null
var _receive_visitor_button: Button = null
var _completion_banner: PanelContainer = null
var _completion_banner_box: VBoxContainer = null

var _bg: ColorRect
var _content: MarginContainer
var _list_layer: VBoxContainer
var _detail_layer: VBoxContainer
var _preview_layer: Control

var _title_label: Label
var _progress_label: Label
var _close_button: Button
var _tab_row: HBoxContainer
var _category_buttons: Dictionary = {}
var _grid_scroll: ScrollContainer
var _grid: GridContainer
var _grid_items: Dictionary = {}

var _back_button: Button
var _preview_button: Button
var _detail_view: ArtworkDetailView

var _preview_detail: ArtworkDetailView
var _preview_back_button: Button
var _preview_hint: Label


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	_bg = ColorRect.new()
	_bg.name = "GalleryBackdrop"
	_bg.color = BG_COLOR
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)

	var inner_frame := Panel.new()
	inner_frame.name = "GalleryInnerFrame"
	inner_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner_frame.offset_left = 10.0
	inner_frame.offset_top = 10.0
	inner_frame.offset_right = -10.0
	inner_frame.offset_bottom = -10.0
	var inner_sb := StyleBoxFlat.new()
	inner_sb.draw_center = false
	inner_sb.border_color = Color(MUSEUM_GOLD_BORDER.r, MUSEUM_GOLD_BORDER.g, MUSEUM_GOLD_BORDER.b, 0.45)
	inner_sb.set_border_width_all(2)
	inner_sb.set_corner_radius_all(4)
	inner_frame.add_theme_stylebox_override("panel", inner_sb)
	add_child(inner_frame)

	_content = MarginContainer.new()
	_content.name = "GalleryContent"
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		_content.add_theme_constant_override("margin_" + side, 28)
	add_child(_content)

	# —— 列表页 ——
	_list_layer = VBoxContainer.new()
	_list_layer.name = "GalleryListLayer"
	_list_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_layer.add_theme_constant_override("separation", 12)
	_content.add_child(_list_layer)

	var top_banner := PanelContainer.new()
	top_banner.name = "GalleryTopBanner"
	top_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UkiyoThemePack.apply_cedar_bar(top_banner, Vector4(18.0, 10.0, 18.0, 10.0), Color(0.90, 0.85, 0.78, 0.96))
	_list_layer.add_child(top_banner)

	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 14)
	top_banner.add_child(top_bar)
	_title_label = Label.new()
	_title_label.text = "名作图鉴"
	_title_label.theme_type_variation = &"HeadingLabel"
	_title_label.add_theme_font_size_override("font_size", 24)
	UkiyoThemePack.apply_dark_label(_title_label, UkiyoThemePack.GOLD_TEXT, true)
	top_bar.add_child(_title_label)
	var top_spacer: Control = Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(top_spacer)
	_progress_label = Label.new()
	_progress_label.name = "GalleryProgressLabel"
	_progress_label.theme_type_variation = &"SubheadingLabel"
	_progress_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UkiyoThemePack.apply_dark_label(_progress_label, UkiyoThemePack.PAPER_TEXT, false)
	top_bar.add_child(_progress_label)
	_close_button = Button.new()
	_close_button.name = "GalleryCloseButton"
	_close_button.text = "返回"
	_close_button.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_wood_button(_close_button, 14.0, 3.0)
	UkiyoThemePack.attach_keycap(_close_button, "Esc", "right", 6.0)
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(_close_button)

	_tab_row = HBoxContainer.new()
	_tab_row.name = "GalleryTabs"
	_tab_row.add_theme_constant_override("separation", 8)
	_list_layer.add_child(_tab_row)

	_visitor_panel = PanelContainer.new()
	_visitor_panel.name = "VisitorStatusPanel"
	_visitor_panel.visible = false
	_visitor_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UkiyoThemePack.apply_cedar_bar(_visitor_panel, Vector4(14.0, 8.0, 14.0, 8.0), Color(0.76, 0.70, 0.62, 0.92))
	_list_layer.add_child(_visitor_panel)

	_visitor_bar = HBoxContainer.new()
	_visitor_bar.name = "VisitorStatusBar"
	_visitor_bar.add_theme_constant_override("separation", 12)
	_visitor_bar.visible = false
	_visitor_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visitor_panel.add_child(_visitor_bar)
	_visitor_status_label = Label.new()
	_visitor_status_label.name = "VisitorStatusLabel"
	_visitor_status_label.theme_type_variation = &"CaptionLabel"
	_visitor_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_visitor_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UkiyoThemePack.apply_dark_label(_visitor_status_label, UkiyoThemePack.PAPER_TEXT, false)
	_visitor_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visitor_bar.add_child(_visitor_status_label)
	_receive_visitor_button = Button.new()
	_receive_visitor_button.name = "ReceiveVisitorButton"
	_receive_visitor_button.text = "接待访客"
	_receive_visitor_button.focus_mode = Control.FOCUS_NONE
	_receive_visitor_button.custom_minimum_size = Vector2(108, 34)
	_receive_visitor_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ArtworkGalleryView.apply_receive_highlight(_receive_visitor_button, false)
	_receive_visitor_button.pressed.connect(_on_receive_visitor_pressed)
	_visitor_bar.add_child(_receive_visitor_button)

	var hint_label: Label = Label.new()
	hint_label.text = "已解锁作品可点击进入鉴赏；未解锁作品显示为暗色剪影。"
	hint_label.theme_type_variation = &"CaptionLabel"
	UkiyoThemePack.apply_dark_label(hint_label, UkiyoThemePack.MUTED_SAND, false)
	_list_layer.add_child(hint_label)

	_completion_banner = PanelContainer.new()
	_completion_banner.name = "CompletionRewardBanner"
	_completion_banner.visible = false
	var cb_sb := StyleBoxFlat.new()
	cb_sb.bg_color = Color(0.20, 0.14, 0.08, 0.96)
	cb_sb.border_color = Color("F0C86B")
	cb_sb.set_border_width_all(2)
	cb_sb.set_corner_radius_all(8)
	cb_sb.content_margin_left = 14.0
	cb_sb.content_margin_right = 14.0
	cb_sb.content_margin_top = 10.0
	cb_sb.content_margin_bottom = 10.0
	_completion_banner.add_theme_stylebox_override("panel", cb_sb)
	_completion_banner_box = VBoxContainer.new()
	_completion_banner_box.add_theme_constant_override("separation", 8)
	_completion_banner.add_child(_completion_banner_box)
	_list_layer.add_child(_completion_banner)

	_grid_scroll = ScrollContainer.new()
	_grid_scroll.name = "GalleryScroll"
	_grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_layer.add_child(_grid_scroll)

	_grid = GridContainer.new()
	_grid.name = "GalleryGrid"
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 16)
	_grid_scroll.add_child(_grid)

	# —— 详情页 ——
	_detail_layer = VBoxContainer.new()
	_detail_layer.name = "GalleryDetailLayer"
	_detail_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_layer.add_theme_constant_override("separation", 10)
	_detail_layer.visible = false
	_content.add_child(_detail_layer)

	var detail_bar: HBoxContainer = HBoxContainer.new()
	detail_bar.add_theme_constant_override("separation", 12)
	_detail_layer.add_child(detail_bar)
	_back_button = Button.new()
	_back_button.name = "GalleryBackButton"
	_back_button.text = "← 返回图鉴 [Esc]"
	_back_button.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_wood_button(_back_button, 8.0, 3.0)
	_back_button.pressed.connect(_on_back_pressed)
	detail_bar.add_child(_back_button)
	var detail_spacer: Control = Control.new()
	detail_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_bar.add_child(detail_spacer)
	_preview_button = Button.new()
	_preview_button.name = "GalleryPreviewButton"
	_preview_button.text = "全屏鉴赏"
	_preview_button.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_cinnabar_button(_preview_button, 8.0, 3.0)
	_preview_button.pressed.connect(_on_preview_pressed)
	detail_bar.add_child(_preview_button)

	_detail_view = ArtworkDetailView.new()
	_detail_view.name = "GalleryDetailView"
	_detail_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_view.custom_minimum_size = Vector2(0, 420)
	_detail_layer.add_child(_detail_view)

	# —— 全屏高清预览页 ——
	_preview_layer = Control.new()
	_preview_layer.name = "GalleryPreviewLayer"
	_preview_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_layer.visible = false
	_content.add_child(_preview_layer)

	_preview_detail = ArtworkDetailView.new()
	_preview_detail.name = "GalleryPreviewDetail"
	_preview_detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_detail.offset_left = 4
	_preview_detail.offset_top = 4
	_preview_detail.offset_right = -4
	_preview_detail.offset_bottom = -44
	_preview_layer.add_child(_preview_detail)

	_preview_hint = Label.new()
	_preview_hint.text = ArtworkDetailView.PREVIEW_HINT_TEXT
	_preview_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_hint.theme_type_variation = &"CaptionLabel"
	UkiyoThemePack.apply_dark_label(_preview_hint, UkiyoThemePack.MUTED_SAND, false)
	_preview_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_preview_hint.offset_top = -36
	_preview_hint.offset_bottom = -8
	_preview_layer.add_child(_preview_hint)

	_preview_back_button = Button.new()
	_preview_back_button.name = "GalleryPreviewBackButton"
	_preview_back_button.text = "返回 [Esc]"
	_preview_back_button.focus_mode = Control.FOCUS_NONE
	UkiyoThemePack.apply_wood_button(_preview_back_button, 12.0, 3.0)
	_preview_back_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_preview_back_button.offset_left = -128
	_preview_back_button.offset_right = -12
	_preview_back_button.offset_top = 8
	_preview_back_button.offset_bottom = 42
	_preview_back_button.pressed.connect(_on_back_pressed)
	_preview_layer.add_child(_preview_back_button)

	_sync_layers()


func _default_categories() -> Array[String]:
	return [CATEGORY_ALL, ArtworkCardRegistry.CATEGORY_CLASSICAL, ArtworkCardRegistry.CATEGORY_FILM_TV,
		ArtworkCardRegistry.CATEGORY_VIDEO_GAME]


func setup(registry: ArtworkCardRegistry, store: ArtGalleryStore) -> void:
	_disconnect_signals()
	_registry = registry
	_store = store
	if _store != null and _registry != null:
		_store.evaluate_completion_reward(_registry)
	if _store != null and not _store.changed.is_connected(_on_store_changed):
		_store.changed.connect(_on_store_changed)
	_categories = _default_categories()
	if _category == "" or not _categories.has(_category):
		_category = _categories[0]
	_rebuild_tabs()
	refresh()


func _disconnect_signals() -> void:
	if _store != null and is_instance_valid(_store) and _store.changed.is_connected(_on_store_changed):
		_store.changed.disconnect(_on_store_changed)


func _exit_tree() -> void:
	_disconnect_signals()
	_disconnect_curation_signals()


func bind_curation_context(artworks: Variant, status_provider: Callable = Callable()) -> void:
	_disconnect_curation_signals()
	_curation_source = artworks
	_visitor_status_provider = status_provider
	if _curation_source != null:
		if _curation_source.has_signal("spatial_state_changed") and not _curation_source.spatial_state_changed.is_connected(_on_curation_changed):
			_curation_source.spatial_state_changed.connect(_on_curation_changed)
		if _curation_source.has_signal("mounts_changed") and not _curation_source.mounts_changed.is_connected(_on_curation_changed):
			_curation_source.mounts_changed.connect(_on_curation_changed)
	refresh_visitor_status()


func is_run_curation_bound() -> bool:
	return _curation_source != null


func _disconnect_curation_signals() -> void:
	if _curation_source != null and is_instance_valid(_curation_source):
		if _curation_source.has_signal("spatial_state_changed") and _curation_source.spatial_state_changed.is_connected(_on_curation_changed):
			_curation_source.spatial_state_changed.disconnect(_on_curation_changed)
		if _curation_source.has_signal("mounts_changed") and _curation_source.mounts_changed.is_connected(_on_curation_changed):
			_curation_source.mounts_changed.disconnect(_on_curation_changed)


func _on_curation_changed() -> void:
	refresh_visitor_status()


func _on_receive_visitor_pressed() -> void:
	if _receive_visitor_button != null and _receive_visitor_button.disabled:
		return
	receive_visitor_requested.emit()


static func format_visitor_status_lines(st: Dictionary) -> String:
	var completed: int = int(st.get("completed", st.get("completed_count", 0)))
	var limit: int = int(st.get("limit", st.get("max_quota", 2)))
	var line1: String
	if limit > 2:
		line1 = "本局访客 %d/%d（第 3 位已解锁）" % [completed, limit]
	else:
		line1 = "本局访客 %d/2（盛展 3/3 或三艺同展解锁第 3 位）" % completed
	var next_day: int = int(st.get("next_available_day", st.get("day", 1)))
	var line2: String = "下次可接待：第 %d 天" % next_day
	if bool(st.get("can_receive", false)):
		line2 += "（今日可接待）"
	elif str(st.get("reason_text", "")) != "":
		line2 += " · " + str(st.get("reason_text", ""))
	var names: PackedStringArray = PackedStringArray()
	var raw_names: Variant = st.get("visited_names", [])
	if raw_names is Array:
		for n: Variant in (raw_names as Array):
			if str(n) != "":
				names.append(str(n))
	var line3: String = "本局已接待：" + ("、".join(names) if names.size() > 0 else "暂无")
	return "%s\n%s\n%s" % [line1, line2, line3]


func refresh_visitor_status() -> void:
	if _visitor_bar == null:
		return
	var bound: bool = _curation_source != null and is_instance_valid(_curation_source)
	_visitor_bar.visible = bound
	if _visitor_panel != null:
		_visitor_panel.visible = bound
	if not bound:
		if _detail_view != null:
			_detail_view.set_theme_progress_text("")
		return
	var st: Dictionary = _compute_visitor_status()
	var can_receive: bool = bool(st.get("can_receive", false))
	_visitor_status_label.text = format_visitor_status_lines(st) + "\n同主题两幅成展，三幅成盛展"
	_receive_visitor_button.disabled = not can_receive
	_receive_visitor_button.tooltip_text = str(st.get("reason_text", "")) + "\n同主题两幅成展，三幅成盛展"
	ArtworkGalleryView.apply_receive_highlight(_receive_visitor_button, can_receive)
	_sync_detail_theme_text()


static func apply_receive_highlight(btn: Button, available: bool) -> void:
	if btn == null:
		return
	if available:
		UkiyoThemePack.apply_cinnabar_button(btn, 14.0, 4.0)
		btn.add_theme_color_override("font_color", UkiyoThemePack.GOLD_TEXT)
		btn.add_theme_color_override("font_hover_color", UkiyoThemePack.CREAM_HOVER)
		btn.add_theme_color_override("font_pressed_color", UkiyoThemePack.GOLD_TEXT)
		btn.add_theme_color_override("font_focus_color", UkiyoThemePack.CREAM_HOVER)
	else:
		UkiyoThemePack.apply_wood_button_variant(btn, "", 14.0, 4.0, false)
		btn.add_theme_color_override("font_disabled_color", Color("8C7B68"))


func _compute_visitor_status() -> Dictionary:
	if _visitor_status_provider.is_valid():
		var res: Variant = _visitor_status_provider.call()
		if res is Dictionary:
			return (res as Dictionary).duplicate(true)
	var snap: Dictionary = {}
	if _curation_source != null and _curation_source.has_method("get_curation_snapshot"):
		snap = _curation_source.call("get_curation_snapshot") as Dictionary
	return {
		"can_receive": false,
		"reason_text": "白昼时段方可接待访客",
		"day": 1,
		"next_available_day": 5,
		"completed": 0,
		"limit": 2,
		"visited_names": [],
		"snapshot": snap,
	}


func _theme_text_for_card(card_id: StringName) -> String:
	if _curation_source == null or not is_instance_valid(_curation_source) or card_id == &"":
		return ""
	if _curation_source.has_method("get_theme_progress_text_for_art"):
		return str(_curation_source.call("get_theme_progress_text_for_art", card_id))
	return ""


func _sync_detail_theme_text() -> void:
	if _detail_view == null:
		return
	if _stage == Stage.DETAIL and _curation_source != null:
		_detail_view.set_theme_progress_text(_theme_text_for_card(_detail_artwork_id))
	else:
		_detail_view.set_theme_progress_text("")


func get_visitor_status_bar() -> HBoxContainer:
	return _visitor_bar


func get_visitor_status_label() -> Label:
	return _visitor_status_label


func get_receive_visitor_button() -> Button:
	return _receive_visitor_button


func get_visitor_status_text() -> String:
	return _visitor_status_label.text if _visitor_status_label != null else ""


func _on_store_changed() -> void:
	refresh()


## 打开图鉴：回到列表页并刷新（主循环不会被此处暂停）。
## 每次打开回到「全部」页签，保证顶部进度以 46 幅基础名作为分母展示。
func open() -> void:
	_is_open = true
	_stage = Stage.LIST
	_detail_artwork_id = &""
	_preview_detail.set_preview_mode(false)
	if not _categories.is_empty():
		_category = _categories[0]
		_update_tab_states()
	show()
	refresh()
	_sync_layers()
	changed.emit()


func close() -> void:
	_is_open = false
	hide()


func reset_to_list() -> void:
	_stage = Stage.LIST
	_detail_artwork_id = &""
	if _preview_detail.is_preview_mode():
		_preview_detail.set_preview_mode(false)
	_preview_detail.reset_zoom()
	_detail_view.reset_origin_collapsed()
	_sync_layers()


func is_open() -> bool:
	return _is_open


func refresh() -> void:
	if _registry != null and _store != null and _stage != Stage.LIST:
		if not _is_unlocked_viewable(_detail_artwork_id):
			_stage = Stage.LIST
			_detail_artwork_id = &""
	_update_progress()
	_rebuild_completion_banner()
	_rebuild_grid()
	_sync_layers()
	refresh_visitor_status()


# ———————————————————————— 进度与分类页签 ————————————————————————

func _update_progress() -> void:
	_unlocked_count = 0
	_total_count = 0
	_hidden_unlocked_count = 0
	if _registry != null:
		# 分母只计基础名作；未解锁差分不计入分母也不渲染灰影（方案 A：零剧透、不卡全收集）。
		for id: StringName in _base_ids_for_category(_category):
			_total_count += 1
			if _store != null and _store.is_unlocked(String(id)):
				_unlocked_count += 1
		for vid: StringName in _variant_ids_for_category(_category):
			if _store != null and _store.is_unlocked(String(vid)):
				_hidden_unlocked_count += 1
	if _progress_label != null:
		if _hidden_unlocked_count > 0:
			_progress_label.text = "已解锁 %d / %d（含隐藏彩蛋 +%d）" % [_unlocked_count, _total_count, _hidden_unlocked_count]
		else:
			_progress_label.text = "已解锁 %d / %d" % [_unlocked_count, _total_count]


func get_progress_text() -> String:
	return _progress_label.text if _progress_label != null else ""


func get_unlocked_count() -> int:
	return _unlocked_count


func get_total_count() -> int:
	return _total_count


func get_hidden_unlocked_count() -> int:
	return _hidden_unlocked_count


## 当前分类下全部基础名作 ID（含「全部」汇总页签）；已禁用卡排除。
func _base_ids_for_category(category: String) -> Array[StringName]:
	var result: Array[StringName] = []
	if _registry == null:
		return result
	for id_var: Variant in _registry.get_base_cards():
		var cid: StringName = id_var as StringName
		if not _registry.is_enabled(cid):
			continue
		if category != CATEGORY_ALL and str(_registry.get_card(cid).get("category", "")) != category:
			continue
		result.append(cid)
	return result


## 当前分类下全部隐藏差分卡 ID（含「全部」）；是否渲染由解锁状态决定。
func _variant_ids_for_category(category: String) -> Array[StringName]:
	var result: Array[StringName] = []
	if _registry == null:
		return result
	for id_var: Variant in _registry.get_all_ids():
		var cid: StringName = id_var as StringName
		if not _registry.is_variant(cid) or not _registry.is_enabled(cid):
			continue
		if category != CATEGORY_ALL and str(_registry.get_card(cid).get("category", "")) != category:
			continue
		result.append(cid)
	return result


func _rebuild_tabs() -> void:
	for child: Node in _tab_row.get_children():
		_tab_row.remove_child(child)
		child.queue_free()
	_category_buttons.clear()
	for category: String in _categories:
		var button: Button = Button.new()
		button.name = "GalleryTab_" + category
		button.text = CATEGORY_ALL_LABEL if category == CATEGORY_ALL else ArtworkDetailView.category_display_name(category)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0, 34)
		button.pressed.connect(select_category.bind(category))
		_tab_row.add_child(button)
		_category_buttons[category] = button
	_update_tab_states()


func _update_tab_states() -> void:
	for category: String in _category_buttons.keys():
		var button: Button = _category_buttons[category] as Button
		if button != null and is_instance_valid(button):
			var selected: bool = category == _category
			button.button_pressed = selected
			if selected:
				UkiyoThemePack.apply_wood_button_variant(button, "active", 16.0, 4.0, true)
				button.add_theme_color_override("font_color", UkiyoThemePack.GOLD_TEXT)
				button.add_theme_color_override("font_pressed_color", UkiyoThemePack.GOLD_TEXT)
				button.add_theme_color_override("font_hover_pressed_color", UkiyoThemePack.CREAM_HOVER)
			else:
				UkiyoThemePack.apply_wood_button(button, 16.0, 4.0, false)
				button.add_theme_color_override("font_color", UkiyoThemePack.MUTED_SAND)


func select_category(category: String) -> void:
	if not _categories.has(category):
		return
	_category = category
	_update_tab_states()
	_update_progress()
	_rebuild_completion_banner()
	_rebuild_grid()
	changed.emit()


func get_selected_category() -> String:
	return _category


func get_category_button(category: String) -> Button:
	return _category_buttons.get(category, null) as Button


# ———————————————————————— 列表网格 ————————————————————————

func _is_unlocked_viewable(artwork_id: StringName) -> bool:
	if _registry == null or _store == null:
		return false
	if not _registry.has_card(artwork_id) or not _registry.is_enabled(artwork_id):
		return false
	return _store.is_unlocked(String(artwork_id))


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


func is_completion_banner_visible() -> bool:
	return _completion_banner != null and _completion_banner.visible


func get_completion_banner_node() -> PanelContainer:
	return _completion_banner


func _rebuild_completion_banner() -> void:
	if _completion_banner == null or _completion_banner_box == null:
		return
	for child: Node in _completion_banner_box.get_children():
		_completion_banner_box.remove_child(child)
		child.queue_free()
	if _registry == null or _store == null or _category != CATEGORY_ALL:
		_completion_banner.visible = false
		return
	var unlocked_rewards: Array[StringName] = []
	for rid: StringName in _registry.get_hidden_completion_reward_ids():
		if _is_unlocked_viewable(rid):
			unlocked_rewards.append(rid)
	if unlocked_rewards.is_empty():
		_completion_banner.visible = false
		return
	_completion_banner.visible = true
	for rid: StringName in unlocked_rewards:
		var card: Dictionary = _registry.get_card(rid)
		var btn := Button.new()
		btn.name = "CompletionRewardButton_" + String(rid)
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0, 86)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b_sb := StyleBoxFlat.new()
		b_sb.bg_color = Color(0.16, 0.11, 0.06, 0.92)
		b_sb.border_color = Color("D8A94E")
		b_sb.set_border_width_all(1)
		b_sb.set_corner_radius_all(6)
		btn.add_theme_stylebox_override("normal", b_sb)
		var bh_sb := b_sb.duplicate() as StyleBoxFlat
		bh_sb.bg_color = Color(0.24, 0.17, 0.09, 0.98)
		bh_sb.border_color = UkiyoThemePack.GOLD_TEXT
		btn.add_theme_stylebox_override("hover", bh_sb)
		btn.add_theme_stylebox_override("pressed", b_sb)
		btn.pressed.connect(show_detail.bind(rid))
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.add_theme_constant_override("separation", 14)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side: String in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 8)
		margin.add_child(row)
		btn.add_child(margin)
		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(124, 70)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.texture = _thumb_for(str(card.get("image", "")))
		row.add_child(thumb)
		var info := VBoxContainer.new()
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var head_lbl := Label.new()
		head_lbl.text = "全收集典藏 · " + str(card.get("title", ""))
		head_lbl.theme_type_variation = &"SubheadingLabel"
		UkiyoThemePack.apply_dark_label(head_lbl, UkiyoThemePack.GOLD_TEXT, true)
		head_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(head_lbl)
		var sub_lbl := Label.new()
		sub_lbl.text = str(card.get("origin_creator", "")) + "  ·  点击全屏鉴赏"
		sub_lbl.theme_type_variation = &"CaptionLabel"
		sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UkiyoThemePack.apply_dark_label(sub_lbl, UkiyoThemePack.PAPER_TEXT, false)
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(sub_lbl)
		row.add_child(info)
		_completion_banner_box.add_child(btn)


func _rebuild_grid() -> void:
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_grid_items.clear()
	if _registry == null:
		return
	var index: int = 0
	# 基础名作：全部渲染（未解锁为统一占位）。
	for id: StringName in _base_ids_for_category(_category):
		_build_grid_item(id, index)
		index += 1
	# 隐藏彩蛋差分（方案 A）：未解锁不渲染灰影，仅已解锁时额外追加一格。
	for vid: StringName in _variant_ids_for_category(_category):
		if not _is_unlocked_viewable(vid):
			continue
		_build_grid_item(vid, index)
		index += 1


func _apply_museum_card_style(button: Button, unlocked: bool) -> void:
	if unlocked:
		for st_name: String in ["normal", "hover", "focus", "pressed", "hover_pressed"]:
			var sb := StyleBoxFlat.new()
			if st_name == "hover" or st_name == "focus" or st_name == "hover_pressed":
				sb.bg_color = MUSEUM_CARD_HOVER_BG
				sb.border_color = UkiyoThemePack.GOLD_TEXT
			elif st_name == "pressed":
				sb.bg_color = MUSEUM_CARD_PRESSED_BG
				sb.border_color = MUSEUM_GOLD_BORDER
			else:
				sb.bg_color = MUSEUM_CARD_BG
				sb.border_color = MUSEUM_GOLD_BORDER
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(6)
			sb.set_content_margin_all(0.0)
			button.add_theme_stylebox_override(st_name, sb)
	else:
		var locked_sb := StyleBoxFlat.new()
		locked_sb.bg_color = MUSEUM_LOCKED_BG
		locked_sb.border_color = MUSEUM_LOCKED_BORDER
		locked_sb.set_border_width_all(1)
		locked_sb.set_corner_radius_all(6)
		locked_sb.set_content_margin_all(0.0)
		for st_name: String in ["normal", "hover", "focus", "pressed", "disabled"]:
			button.add_theme_stylebox_override(st_name, locked_sb)


func _build_grid_item(artwork_id: StringName, index: int) -> void:
	var unlocked: bool = _is_unlocked_viewable(artwork_id)
	var is_variant: bool = _registry != null and _registry.is_variant(artwork_id)
	var card: Dictionary = _registry.get_card(artwork_id) if unlocked else {}
	var button: Button = Button.new()
	button.name = "GalleryItem%d" % index
	button.custom_minimum_size = Vector2(430, 148)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_contents = true
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not unlocked
	button.modulate = Color.WHITE
	if not unlocked:
		button.tooltip_text = ""
	_apply_museum_card_style(button, unlocked)
	_grid.add_child(button)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	button.add_child(margin)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)

	var text_col: VBoxContainer = VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.add_theme_constant_override("separation", 6)
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var name_label: Label = Label.new()
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.max_lines_visible = 3
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.theme_type_variation = &"SubheadingLabel"
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub_label: Label = Label.new()
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label.theme_type_variation = &"CaptionLabel"
	sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var entry: Dictionary = {
		"button": button,
		"status": "unlocked" if unlocked else "locked",
		"name_label": name_label,
		"sub_label": sub_label,
		"thumb": null,
		"is_variant": is_variant,
		"variant_badge": null,
	}

	if unlocked:
		var thumb_frame := PanelContainer.new()
		thumb_frame.name = "ThumbFrame"
		thumb_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		thumb_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var frame_sb := StyleBoxFlat.new()
		frame_sb.bg_color = Color("EFE3C8")
		frame_sb.border_color = MUSEUM_GOLD_BORDER
		frame_sb.set_border_width_all(1)
		frame_sb.set_corner_radius_all(3)
		frame_sb.set_content_margin_all(3.0)
		thumb_frame.add_theme_stylebox_override("panel", frame_sb)
		var thumb: TextureRect = TextureRect.new()
		thumb.custom_minimum_size = Vector2(218, 120)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.modulate = Color.WHITE
		thumb.self_modulate = Color.WHITE
		thumb.texture = _thumb_for(str(card.get("image", "")))
		thumb_frame.add_child(thumb)
		row.add_child(thumb_frame)
		entry["thumb"] = thumb
		name_label.text = str(card.get("title", ""))
		UkiyoThemePack.apply_dark_label(name_label, UkiyoThemePack.GOLD_TEXT, true)
		sub_label.text = UNLOCKED_SUBTITLE
		UkiyoThemePack.apply_dark_label(sub_label, UkiyoThemePack.GOOD_SAGE, false)
		if is_variant:
			# 金色「彩蛋差分」角标（卡片右上角）。
			var badge: Label = Label.new()
			badge.name = "VariantBadge"
			badge.text = VARIANT_BADGE_TEXT
			badge.theme_type_variation = &"CaptionLabel"
			badge.add_theme_color_override("font_color", VARIANT_BADGE_COLOR)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			badge.offset_left = -100.0
			badge.offset_right = -12.0
			badge.offset_top = 8.0
			badge.offset_bottom = 28.0
			button.add_child(badge)
			entry["variant_badge"] = badge
		button.pressed.connect(_on_grid_item_pressed.bind(artwork_id))
	else:
		# 未解锁：统一暖暗炭木剪影 + 未知问号占位；不创建缩略图、不写入任何标题/路径/文件名。
		var glyph_box := PanelContainer.new()
		glyph_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		glyph_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gsb := StyleBoxFlat.new()
		gsb.bg_color = Color(0.085, 0.065, 0.052, 0.85)
		gsb.border_color = Color(0.38, 0.31, 0.22, 0.50)
		gsb.set_border_width_all(1)
		gsb.set_corner_radius_all(3)
		gsb.set_content_margin_all(0.0)
		glyph_box.add_theme_stylebox_override("panel", gsb)
		var glyph: Label = Label.new()
		glyph.text = LOCKED_GLYPH
		glyph.custom_minimum_size = Vector2(218, 120)
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.add_theme_font_size_override("font_size", 40)
		glyph.add_theme_color_override("font_color", MUSEUM_LOCKED_TEXT)
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glyph_box.add_child(glyph)
		row.add_child(glyph_box)
		name_label.text = LOCKED_PLACEHOLDER_TEXT
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_color_override("font_color", MUSEUM_LOCKED_TEXT)
		sub_label.text = LOCKED_DETAIL_TEXT
		sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_label.add_theme_color_override("font_color", Color(0.42, 0.36, 0.30, 0.90))

	text_col.add_child(name_label)
	text_col.add_child(sub_label)
	row.add_child(text_col)

	_grid_items[artwork_id] = entry


func _on_grid_item_pressed(artwork_id: StringName) -> void:
	if not _is_unlocked_viewable(artwork_id):
		return
	if show_detail(artwork_id):
		detail_opened.emit(artwork_id)
		changed.emit()


# ———————————————————————— 详情 / 预览 / 返回栈 ————————————————————————

func show_detail(artwork_id: StringName) -> bool:
	if not _is_unlocked_viewable(artwork_id):
		return false
	var card: Dictionary = _registry.get_card(artwork_id)
	if card.is_empty():
		return false
	_detail_artwork_id = artwork_id
	_detail_view.set_preview_mode(false)
	_detail_view.show_card(card)
	_detail_view.set_theme_progress_text(_theme_text_for_card(artwork_id))
	_stage = Stage.DETAIL
	_sync_layers()
	stage_changed.emit(_stage)
	return true


func show_preview() -> bool:
	if _stage != Stage.DETAIL or not _is_unlocked_viewable(_detail_artwork_id):
		return false
	var card: Dictionary = _registry.get_card(_detail_artwork_id)
	if card.is_empty():
		return false
	_preview_detail.set_preview_mode(true)
	_preview_detail.show_card(card)
	_preview_detail.reset_zoom()
	_stage = Stage.PREVIEW
	_sync_layers()
	stage_changed.emit(_stage)
	preview_opened.emit(_detail_artwork_id)
	return true


## 弹出一层：PREVIEW → DETAIL → LIST；已在 LIST 返回 false 交给宿主关闭。
func handle_escape() -> bool:
	match _stage:
		Stage.PREVIEW:
			_preview_detail.reset_zoom()
			_preview_detail.set_preview_mode(false)
			if _registry != null and _is_unlocked_viewable(_detail_artwork_id):
				_detail_view.show_card(_registry.get_card(_detail_artwork_id))
				_detail_view.set_theme_progress_text(_theme_text_for_card(_detail_artwork_id))
			_stage = Stage.DETAIL
			_sync_layers()
			stage_changed.emit(_stage)
			changed.emit()
			return true
		Stage.DETAIL:
			_stage = Stage.LIST
			_detail_artwork_id = &""
			_detail_view.reset_origin_collapsed()
			_sync_layers()
			stage_changed.emit(_stage)
			changed.emit()
			return true
		_:
			return false


func go_back() -> bool:
	return handle_escape()


func _on_back_pressed() -> void:
	handle_escape()


func _on_preview_pressed() -> void:
	show_preview()


func _sync_layers() -> void:
	_list_layer.visible = _stage == Stage.LIST
	_detail_layer.visible = _stage == Stage.DETAIL
	_preview_layer.visible = _stage == Stage.PREVIEW
	if _stage == Stage.PREVIEW:
		if not _preview_detail.is_preview_mode():
			_preview_detail.set_preview_mode(true)
	elif _preview_detail.is_preview_mode():
		_preview_detail.set_preview_mode(false)


# ———————————————————————— 查询接口 ————————————————————————

func get_stage() -> int:
	return _stage


func get_stage_name() -> String:
	match _stage:
		Stage.DETAIL:
			return "detail"
		Stage.PREVIEW:
			return "preview"
		_:
			return "list"


## 供 ArtworkModal 拼装分层返回栈名称：["gallery"] / ["gallery", "gallery_detail"] / ["gallery", "gallery_detail", "preview"]。
func get_screen_stack() -> Array[String]:
	match _stage:
		Stage.DETAIL:
			return ["gallery", "gallery_detail"]
		Stage.PREVIEW:
			return ["gallery", "gallery_detail", "preview"]
		_:
			return ["gallery"]


func get_detail_artwork_id() -> StringName:
	return _detail_artwork_id


func get_grid_item_count() -> int:
	return _grid_items.size()


func get_grid_item(artwork_id: StringName) -> Dictionary:
	return _grid_items.get(artwork_id, {}) as Dictionary


func get_grid_item_by_index(index: int) -> Dictionary:
	var keys: Array = _grid_items.keys()
	if index < 0 or index >= keys.size():
		return {}
	return _grid_items[keys[index]] as Dictionary


func get_detail_view() -> ArtworkDetailView:
	return _detail_view


func get_preview_detail() -> ArtworkDetailView:
	return _preview_detail


func get_back_button() -> Button:
	return _back_button


func get_preview_button() -> Button:
	return _preview_button


func get_close_button() -> Button:
	return _close_button


func is_list_visible() -> bool:
	return _list_layer.visible


func is_detail_visible() -> bool:
	return _detail_layer.visible


func is_preview_visible() -> bool:
	return _preview_layer.visible