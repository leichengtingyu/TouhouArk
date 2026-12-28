extends CanvasLayer

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
## Two-act live ark cover, sortie prep, system menu, settings and new-run confirmation.

enum Page { CLOSED, COVER, TITLE, MENU, CONFIRM, GALLERY, SETTINGS }

const SOLID_CURTAIN_COLOR := Color(0.06, 0.045, 0.035, 0.94)
const TITLE_COVER_CG_PATH := "res://assets/cg/cg_title_menu_cover.png"
const COVER_GRADIENT_LEFT := Color(0.03, 0.07, 0.11, 0.85)
const COVER_GRADIENT_MID := Color(0.03, 0.07, 0.11, 0.58)
const COVER_GRADIENT_RIGHT := Color(0.03, 0.07, 0.11, 0.26)
const CAPTAIN_CARD_SIZE := Vector2(164, 108)
const CAPTAIN_CARD_GAP := 6
const CAPTAIN_MAX_COLUMNS := 7
const CAPTAIN_PORTRAIT_HEIGHT := 74.0
const PREVIEW_RESERVE_HEIGHT := 144.0
const ALPHA_TRIM_THRESHOLD := 0.08
const DEFAULT_BASE_SCRAP := 20
const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")
const UkiyoTooltipButton = preload("res://scenes/ukiyo_tooltip_button.gd")
const CrewInfoText = preload("res://core/crew_info_text.gd")
## 纯值类型静态缓存：resource_path (String) -> 可见像素包围盒 (Rect2i)，严禁缓存任何 Resource/Texture 对象。
static var _portrait_trim_cache: Dictionary = {}

var _host: Node
var _page := Page.CLOSED
var _previous := Page.CLOSED
## 设置页返回目标：封面进入返回封面；局内 Esc 航行菜单进入返回航行菜单。
var _settings_return_page: Page = Page.COVER
var _gallery_view: ArtworkGalleryView = null
var _gallery_return_page: Page = Page.MENU
var _curtain := ColorRect.new()
var _cover_bg := TextureRect.new()
var _cover_gradient := TextureRect.new()
var _cover_version := Label.new()
var _content_host := MarginContainer.new()
var _modal_frame := PanelContainer.new()
var _box := VBoxContainer.new()
var _heading := Label.new()
var _details := Label.new()
var _status := Label.new()
var _actions := HFlowContainer.new()
var _captain_picker := VBoxContainer.new()
var _captain_scroll := ScrollContainer.new()
var _captain_options := GridContainer.new()
var _difficulty_row := HBoxContainer.new()
var _difficulty_picker := OptionButton.new()
var _difficulty_card: PanelContainer = null
var _difficulty_chip_row: HBoxContainer = null
var _difficulty_chips: Array[Label] = []
var _prep_preview := PanelContainer.new()
var _preview_portrait: TextureRect = null
var _preview_label: RichTextLabel = UkiyoRichLabel.new()
var _heading_ornament_row: HBoxContainer = null
var _heading_left_rule: Control = null
var _heading_right_rule: Control = null
var _display_mode_button: Button = null
var _picked_captain: StringName
var _confirmed_captain: StringName
var _picked_difficulty: String = "normal"
var _confirmed_difficulty: String = "normal"
var _mode := ""
var _seed: Variant
var _launching := false


func setup(host: Node) -> void:
	_host = host
	var menu: Button = host._hud._make_button("系统")
	UkiyoThemePack.apply_wood_button(menu, 12.0, 2.0)
	UkiyoThemePack.attach_keycap(menu, "Esc", "right", 6.0)
	host._hud._row.add_child(menu)
	menu.pressed.connect(show_menu)
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.color = SOLID_CURTAIN_COLOR
	_curtain.hide()
	_cover_bg.name = "CoverCGBackdrop"
	_cover_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(TITLE_COVER_CG_PATH):
		_cover_bg.texture = load(TITLE_COVER_CG_PATH) as Texture2D
	_cover_bg.hide()
	_curtain.add_child(_cover_bg)
	_cover_gradient.name = "CoverGradient"
	_cover_gradient.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover_gradient.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover_gradient.texture = _make_cover_gradient()
	_cover_gradient.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover_gradient.stretch_mode = TextureRect.STRETCH_SCALE
	_cover_gradient.hide()
	_curtain.add_child(_cover_gradient)
	_cover_version.name = "CoverVersionLabel"
	_cover_version.text = "v" + str(ProjectSettings.get_setting("application/config/version"))
	_cover_version.theme_type_variation = &"CaptionLabel"
	_cover_version.modulate = Color(0.91, 0.86, 0.75, 0.58)
	_cover_version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover_version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_cover_version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_cover_version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cover_version.offset_left = -80
	_cover_version.offset_right = -24
	_cover_version.offset_top = -32
	_cover_version.offset_bottom = -16
	_cover_version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cover_version.hide()
	_curtain.add_child(_cover_version)
	_content_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.add_child(_content_host)
	_modal_frame.name = "NavModalFrame"
	_modal_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_host.add_child(_modal_frame)
	_modal_frame.add_child(_box)
	_box.custom_minimum_size.x = 340
	_box.add_theme_constant_override("separation", 12)
	_heading_ornament_row = HBoxContainer.new()
	_heading_ornament_row.name = "HeadingOrnamentRow"
	_heading_ornament_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_heading_ornament_row.add_theme_constant_override("separation", 12)
	_heading_ornament_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heading_left_rule = _make_ornament_wing(true)
	_heading_ornament_row.add_child(_heading_left_rule)
	_heading_ornament_row.add_child(_heading)
	_heading_right_rule = _make_ornament_wing(false)
	_heading_ornament_row.add_child(_heading_right_rule)
	_box.add_child(_heading_ornament_row)
	for label: Label in [_details, _status]:
		_box.add_child(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.theme_type_variation = &"HeadingLabel"
	UkiyoThemePack.apply_dark_label(_heading, UkiyoThemePack.GOLD_TEXT, true)
	UkiyoThemePack.apply_dark_label(_details, UkiyoThemePack.PAPER_TEXT, false)
	UkiyoThemePack.apply_dark_label(_status, UkiyoThemePack.GOLD_TEXT, false)
	_box.add_child(_captain_picker)
	var picker_label := Label.new()
	picker_label.text = "选择船长"
	UkiyoThemePack.apply_dark_label(picker_label, UkiyoThemePack.GOLD_TEXT, true)
	_captain_picker.add_child(picker_label)
	_captain_scroll.name = "CaptainScroll"
	_captain_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_captain_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_captain_scroll.follow_focus = true
	_captain_picker.add_child(_captain_scroll)
	_captain_options.add_theme_constant_override("h_separation", CAPTAIN_CARD_GAP)
	_captain_options.add_theme_constant_override("v_separation", CAPTAIN_CARD_GAP)
	_captain_scroll.add_child(_captain_options)
	get_viewport().size_changed.connect(_layout_captain_choices)
	_difficulty_card = PanelContainer.new()
	_difficulty_card.name = "DifficultyCard"
	UkiyoThemePack.apply_cedar_bar(_difficulty_card, Vector4(12.0, 7.0, 12.0, 7.0))
	_box.add_child(_difficulty_card)
	var dcard_vb := VBoxContainer.new()
	dcard_vb.add_theme_constant_override("separation", 4)
	dcard_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_difficulty_card.add_child(dcard_vb)
	var dtitle_row := HBoxContainer.new()
	dtitle_row.add_theme_constant_override("separation", 8)
	dtitle_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dcard_vb.add_child(dtitle_row)
	var dtitle_label := Label.new()
	dtitle_label.name = "DifficultyCardTitle"
	dtitle_label.text = "选择航程难度"
	dtitle_label.theme_type_variation = &"SubheadingLabel"
	dtitle_label.add_theme_color_override("font_color", Color("ffd98a"))
	dtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dtitle_row.add_child(dtitle_label)
	var dspacer := Control.new()
	dspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dspacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dtitle_row.add_child(dspacer)
	_difficulty_chip_row = HBoxContainer.new()
	_difficulty_chip_row.name = "DifficultyColorChips"
	_difficulty_chip_row.add_theme_constant_override("separation", 5)
	_difficulty_chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dtitle_row.add_child(_difficulty_chip_row)

	dcard_vb.add_child(_difficulty_row)
	_difficulty_row.add_theme_constant_override("separation", 8)
	var difficulty_label := Label.new()
	difficulty_label.text = "难度档位"
	_difficulty_row.add_child(difficulty_label)
	_difficulty_picker.name = "DifficultyPicker"
	_difficulty_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_difficulty_picker.custom_minimum_size.y = 30
	_style_difficulty_picker(_difficulty_picker)
	_difficulty_picker.item_selected.connect(_choose_difficulty_index)
	_difficulty_row.add_child(_difficulty_picker)
	_setup_prep_preview()
	_box.add_child(_actions)
	_box.move_child(_status, -1)
	_actions.alignment = FlowContainer.ALIGNMENT_CENTER
	_actions.add_theme_constant_override("h_separation", 8)
	_actions.add_theme_constant_override("v_separation", 8)
	# Pre-build Act 2 controls so startup-state probes and tests see valid choices immediately.
	_picked_difficulty = Difficulty.normalize_id(_host.voyage.difficulty_id)
	_build_captain_choices()
	_build_difficulty_choices()
	_refresh_prep_preview()
	if not AudioManager.display_mode_changed.is_connected(_on_display_mode_changed):
		AudioManager.display_mode_changed.connect(_on_display_mode_changed)


func _exit_tree() -> void:
	if AudioManager.display_mode_changed.is_connected(_on_display_mode_changed):
		AudioManager.display_mode_changed.disconnect(_on_display_mode_changed)


func _make_cover_gradient() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.36, 0.72, 1.0])
	grad.colors = PackedColorArray([
		COVER_GRADIENT_LEFT,
		COVER_GRADIENT_MID,
		Color(0.03, 0.07, 0.11, 0.30),
		COVER_GRADIENT_RIGHT,
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.0, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 16
	return tex


func _make_ornament_wing(is_left: bool) -> HBoxContainer:
	var wing := HBoxContainer.new()
	wing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wing.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wing.add_theme_constant_override("separation", 6)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(56.0, 2.0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.color = Color(0.76, 0.59, 0.30, 0.78)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var diamond := Control.new()
	diamond.custom_minimum_size = Vector2(12.0, 12.0)
	diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	diamond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sq := ColorRect.new()
	sq.color = UkiyoThemePack.GOLD_TEXT
	sq.size = Vector2(7.0, 7.0)
	sq.pivot_offset = Vector2(3.5, 3.5)
	sq.position = Vector2(2.5, 2.5)
	sq.rotation_degrees = 45.0
	sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diamond.add_child(sq)
	if is_left:
		wing.add_child(line)
		wing.add_child(diamond)
	else:
		wing.add_child(diamond)
		wing.add_child(line)
	return wing


func _style_difficulty_picker(picker: OptionButton) -> void:
	if picker == null:
		return
	var states: Dictionary = {
		"normal": [Color("2A1D14FA"), Color("B9914A"), 1],
		"hover": [Color("3B291CFF"), Color("E6BE6A"), 1],
		"pressed": [Color("21160FFF"), Color("F5C96B"), 2],
		"focus": [Color("3B291CFF"), Color("F5C96B"), 2],
		"disabled": [Color("1E1713CC"), Color("5A4A38"), 1],
	}
	for st_name: String in states:
		var cfg: Array = states[st_name] as Array
		var sb := StyleBoxFlat.new()
		sb.bg_color = cfg[0] as Color
		sb.border_color = cfg[1] as Color
		sb.set_border_width_all(int(cfg[2]))
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 12.0
		sb.content_margin_right = 28.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		picker.add_theme_stylebox_override(st_name, sb)
	var semi: Font = UkiyoThemePack.get_font_semibold()
	if semi != null:
		picker.add_theme_font_override("font", semi)
	picker.add_theme_color_override("font_color", UkiyoThemePack.PAPER_TEXT)
	picker.add_theme_color_override("font_hover_color", UkiyoThemePack.GOLD_TEXT)
	picker.add_theme_color_override("font_pressed_color", UkiyoThemePack.GOLD_TEXT)
	picker.add_theme_color_override("font_focus_color", UkiyoThemePack.GOLD_TEXT)
	var popup: PopupMenu = picker.get_popup()
	if popup != null:
		var pop_sb := StyleBoxFlat.new()
		pop_sb.bg_color = Color("1E150FFA")
		pop_sb.border_color = Color("C69C53")
		pop_sb.set_border_width_all(1)
		pop_sb.set_corner_radius_all(4)
		pop_sb.shadow_color = Color(0.04, 0.02, 0.01, 0.65)
		pop_sb.shadow_size = 6
		pop_sb.set_content_margin_all(6.0)
		popup.add_theme_stylebox_override("panel", pop_sb)
		var hover_sb := StyleBoxFlat.new()
		hover_sb.bg_color = Color("4A311FF5")
		hover_sb.border_color = Color("E6BE6A")
		hover_sb.set_border_width_all(1)
		hover_sb.set_corner_radius_all(3)
		hover_sb.set_content_margin_all(4.0)
		popup.add_theme_stylebox_override("hover", hover_sb)
		if semi != null:
			popup.add_theme_font_override("font", semi)
		popup.add_theme_color_override("font_color", UkiyoThemePack.PAPER_TEXT)
		popup.add_theme_color_override("font_hover_color", UkiyoThemePack.GOLD_TEXT)
		popup.add_theme_color_override("font_accelerator_color", UkiyoThemePack.MUTED_SAND)
		popup.add_theme_color_override("font_separator_color", Color("7A6240"))
	picker.set_meta("ukiyoe_picker_styled", true)


func _setup_prep_preview() -> void:
	_prep_preview.name = "PrepPreview"
	UkiyoThemePack.apply_cedar_bar(_prep_preview, Vector4(14.0, 9.0, 14.0, 9.0), Color(0.86, 0.80, 0.72, 0.96))
	var row := HBoxContainer.new()
	row.name = "PrepPreviewRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	_prep_preview.add_child(row)
	var badge := PanelContainer.new()
	badge.name = "PrepPreviewPortraitFrame"
	badge.custom_minimum_size = Vector2(88.0, 88.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Color("EDE0C22B")
	badge_sb.border_color = Color("C69C53")
	badge_sb.set_border_width_all(2)
	badge_sb.set_corner_radius_all(8)
	badge_sb.set_content_margin_all(5.0)
	badge.add_theme_stylebox_override("panel", badge_sb)
	row.add_child(badge)
	_preview_portrait = TextureRect.new()
	_preview_portrait.name = "PrepPreviewPortrait"
	_preview_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	badge.add_child(_preview_portrait)
	_preview_label.name = "PrepPreviewLabel"
	_preview_label.set_text_variation(&"BodyLabel")
	_preview_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.add_theme_color_override("default_color", UkiyoThemePack.PAPER_TEXT)
	row.add_child(_preview_label)
	_box.add_child(_prep_preview)
	_prep_preview.hide()


func is_title() -> bool:
	return _page in [Page.COVER, Page.TITLE]


func is_cover() -> bool:
	return _page == Page.COVER


func is_settings() -> bool:
	return _page == Page.SETTINGS


func is_confirm() -> bool:
	return _page == Page.CONFIRM


func show_cover() -> void:
	_open(Page.COVER, str(ProjectSettings.get_setting("application/config/name")))
	var slot: Dictionary = _host.session.formal_slot()
	_fill_slot_summary(slot)
	_refresh_cover_captain(slot)
	var start_btn := _button("开始新航程", show_title)
	start_btn.name = "NewVoyage"
	start_btn.custom_minimum_size.x = 240
	var continue_btn := _button("继续航行", _continue, slot.error != OK)
	continue_btn.name = "ContinueVoyage"
	continue_btn.custom_minimum_size.x = 240
	var gallery_btn := _button("名作图鉴", show_gallery)
	gallery_btn.name = "TitleGallery"
	gallery_btn.custom_minimum_size.x = 240
	var settings_btn := _button("设置", show_settings)
	settings_btn.name = "Settings"
	settings_btn.custom_minimum_size.x = 240
	if _is_interactive():
		var quit_btn := _button("退出游戏", _quit_game)
		quit_btn.name = "QuitGame"
		quit_btn.custom_minimum_size.x = 240
	(continue_btn if slot.error == OK else start_btn).grab_focus()


func _refresh_cover_captain(slot: Dictionary) -> void:
	if _host == null or _host._form_view == null:
		return
	var display_card: Dictionary = {}
	if slot.error == OK:
		var saved_id := StringName(slot.meta.get("captain_id", ""))
		display_card = _host._crew.get_registry().get_card(saved_id)
		if display_card.is_empty():
			display_card = _host._crew.get_default_captain_card()
	else:
		display_card = _host._crew.get_captain_card()
		if display_card.is_empty():
			display_card = _host._crew.get_default_captain_card()
	_host._form_view.refresh_now(display_card)


func show_title() -> void:
	_open(Page.TITLE, "出航整备")
	var slot: Dictionary = _host.session.formal_slot()
	_picked_difficulty = Difficulty.normalize_id(_host.voyage.difficulty_id)
	_build_captain_choices()
	_build_difficulty_choices()
	_fill_slot_summary(slot)
	_refresh_prep_preview()
	var no_captain := _picked_captain == &""
	var standard := _button("开始 9 日标准航行", request_new.bind("standard"), no_captain)
	standard.name = "NewStandard"
	standard.custom_minimum_size = Vector2(190.0, 38.0)
	UkiyoThemePack.apply_cinnabar_button(standard, 20.0, 5.0)
	var endless := _button("开始无尽漂流", request_new.bind("endless"), no_captain)
	endless.name = "NewEndless"
	endless.custom_minimum_size = Vector2(190.0, 38.0)
	UkiyoThemePack.apply_cinnabar_button(endless, 20.0, 5.0)
	var back_btn := _button("返回封面", show_cover)
	back_btn.name = "BackToCover"
	back_btn.custom_minimum_size = Vector2(124.0, 38.0)
	UkiyoThemePack.apply_wood_button(back_btn, 16.0, 5.0)
	UkiyoThemePack.attach_keycap(back_btn, "Esc", "right", 6.0)
	if no_captain:
		_status.text = "没有可选船长。"
	standard.grab_focus()


func show_settings(return_page: Page = Page.COVER) -> void:
	_settings_return_page = Page.MENU if return_page == Page.MENU else Page.COVER
	_open(Page.SETTINGS, "设置")
	var in_run_menu: bool = _settings_return_page == Page.MENU
	if in_run_menu:
		_details.text = "调整航行音效档位、背景音乐音量与显示模式（立即生效并保存）；Esc 或下方按钮返回航行菜单。"
	else:
		_details.text = "调整航行音效档位、背景音乐音量与显示模式；游戏内 Esc 菜单或按 F11 / Alt+Enter 可随时切换。"
	var sound := _button("", _toggle_sound)
	sound.name = "SoundToggle"
	sound.pressed.connect(_refresh_sound.bind(sound))
	_refresh_sound(sound)
	var bgm_row := HBoxContainer.new()
	bgm_row.name = "BgmVolumeRow"
	bgm_row.add_theme_constant_override("separation", 8)
	var bgm_label := Label.new()
	bgm_label.name = "BgmVolumeLabel"
	bgm_label.text = "背景音乐音量  %d%%" % AudioManager.bgm_volume_percent
	bgm_row.add_child(bgm_label)
	var bgm_slider := HSlider.new()
	bgm_slider.name = "BgmVolumeSlider"
	bgm_slider.min_value = 0.0
	bgm_slider.max_value = 100.0
	bgm_slider.step = 1.0
	bgm_slider.value = float(AudioManager.bgm_volume_percent)
	bgm_slider.custom_minimum_size = Vector2(170.0, 24.0)
	bgm_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bgm_slider.tooltip_text = "背景音乐音量（0%–100%，独立于音效音量）"
	bgm_slider.value_changed.connect(func(v: float) -> void:
		AudioManager.set_bgm_volume_percent(int(round(v)), true)
		bgm_label.text = "背景音乐音量  %d%%" % AudioManager.bgm_volume_percent)
	bgm_row.add_child(bgm_slider)
	_actions.add_child(bgm_row)
	var display_btn := _button("", _toggle_display_mode)
	display_btn.name = "DisplayModeToggle"
	_display_mode_button = display_btn
	_refresh_display_mode(display_btn)
	var showcase := OptionButton.new()
	showcase.name = "ArtworkShowcaseMode"
	showcase.custom_minimum_size.y = 34
	UkiyoThemePack.apply_wood_button(showcase, 12.0, 4.0)
	for label: String in ["名作 · 全部展示", "名作 · 仅新收集", "名作 · 不展示"]:
		showcase.add_item(label)
	showcase.selected = AudioManager.ARTWORK_SHOWCASE_MODES.find(AudioManager.artwork_showcase_mode)
	showcase.item_selected.connect(func(index: int) -> void:
		AudioManager.set_artwork_showcase_mode(AudioManager.ARTWORK_SHOWCASE_MODES[index]))
	_actions.add_child(showcase)
	var back := _button("返回航行菜单" if in_run_menu else "返回封面", _leave_settings)
	back.name = "SettingsBack"
	sound.grab_focus()


## 设置页返回：按进入来源回到航行菜单或封面，避免局内误跳封面。
func _leave_settings() -> void:
	if _settings_return_page == Page.MENU:
		show_menu()
	else:
		show_cover()


func _fill_slot_summary(slot: Dictionary) -> void:
	if slot.error == OK:
		var meta: Dictionary = slot.meta
		var captain: Dictionary = _host._crew.get_registry().get_card(StringName(meta.get("captain_id", "")))
		if captain.is_empty():
			captain = _host._crew.get_default_captain_card()
		_details.text = "第 %d 天 · %s · 在船 %d 人" % [meta.day, _mode_name(meta.voyage_mode), meta.crew_count]
		if not captain.is_empty():
			_details.text += "\n船长  " + str(captain.name)
		_details.text += "\n难度  " + Difficulty.display_name(
			str(slot.meta.get("difficulty_id", slot.state.get("difficulty_id", "normal"))))
	else:
		_status.text = _slot_notice(slot.error)


func _build_captain_choices() -> void:
	for child: Node in _captain_options.get_children():
		_captain_options.remove_child(child)
		child.queue_free()
	var registry: CrewCardRegistry = _host._crew.get_registry()
	if not registry.get_card(_picked_captain).get("playable_captain", false):
		_picked_captain = _host._crew.get_default_captain_card().get("id", &"")
	var group := ButtonGroup.new()
	var normal_style := _make_card_style(Color("281C13F2"), Color("9E7D4A"), 1)
	var hover_style := _make_card_style(Color("3A281AFA"), Color("D8B46C"), 2)
	var pressed_style := _make_card_style(Color("4C2C1AFF"), Color("F5C96B"), 2)
	pressed_style.shadow_color = Color(0.96, 0.78, 0.38, 0.32)
	pressed_style.shadow_size = 5
	for card: Dictionary in registry.get_playable_captain_cards():
		var choice: Button = UkiyoTooltipButton.new()
		choice.name = "Captain_" + String(card.id)
		choice.custom_minimum_size = CAPTAIN_CARD_SIZE
		choice.theme_type_variation = &"CaptionButton"
		choice.toggle_mode = true
		choice.button_group = group
		var is_sel: bool = card.id == _picked_captain
		choice.button_pressed = is_sel
		choice.add_theme_stylebox_override("normal", normal_style)
		choice.add_theme_stylebox_override("hover", hover_style)
		choice.add_theme_stylebox_override("pressed", pressed_style)
		choice.add_theme_stylebox_override("hover_pressed", pressed_style)
		choice.add_theme_color_override("font_color", Color("e8dcc0"))
		choice.add_theme_color_override("font_hover_color", Color("fff2d0"))
		choice.add_theme_color_override("font_pressed_color", Color("ffe6a0"))
		choice.add_theme_color_override("font_focus_color", Color("fff2d0"))
		var portrait: Texture2D = _host._crew_art.get_texture(str(card.art_key) + "_idle")
		# 保留 Button.icon 引用兼容既有 test_captain_selfcheck.gd，但设为透明零宽避免与子 TextureRect 重影。
		choice.icon = portrait
		choice.expand_icon = true
		choice.add_theme_constant_override("icon_max_width", 0)
		choice.add_theme_color_override("icon_normal_color", Color(0, 0, 0, 0))
		choice.add_theme_color_override("icon_hover_color", Color(0, 0, 0, 0))
		choice.add_theme_color_override("icon_pressed_color", Color(0, 0, 0, 0))
		choice.add_theme_color_override("icon_hover_pressed_color", Color(0, 0, 0, 0))
		choice.add_theme_color_override("icon_focus_color", Color(0, 0, 0, 0))
		choice.text = ""
		var display_name := str(card.name) if portrait != null else "%s  %s" % [card.short_tag, card.name]
		var form_spec: Dictionary = _host._crew.forms.cards.get(card.id, {}) as Dictionary
		var lookup := func(block_id: String) -> String:
			return _block_display_name(block_id)
		var char_tip: String = CrewInfoText.build_character_tooltip(
			card, form_spec, lookup, "", _host._crew, 99
		)
		choice.tooltip_text = char_tip
		if choice.get("tooltip_max_width") != null:
			choice.set("tooltip_max_width", 410.0)
		choice.mouse_entered.connect(_refresh_prep_preview.bind(card.id))
		choice.mouse_exited.connect(_refresh_prep_preview.bind(&""))
		choice.focus_entered.connect(_refresh_prep_preview.bind(card.id))

		var margin := MarginContainer.new()
		margin.name = "CardMargin"
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 4)
		margin.add_theme_constant_override("margin_right", 4)
		margin.add_theme_constant_override("margin_top", 5)
		margin.add_theme_constant_override("margin_bottom", 4)
		choice.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.name = "CardVBox"
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 3)
		margin.add_child(vbox)

		var portrait_halo := PanelContainer.new()
		portrait_halo.name = "PortraitHalo"
		portrait_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait_halo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		portrait_halo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var halo_sb := StyleBoxFlat.new()
		halo_sb.bg_color = Color(0.95, 0.88, 0.72, 0.13)
		halo_sb.border_color = Color(0.84, 0.70, 0.44, 0.22)
		halo_sb.set_border_width_all(1)
		halo_sb.set_corner_radius_all(6)
		halo_sb.content_margin_left = 4.0
		halo_sb.content_margin_right = 4.0
		halo_sb.content_margin_top = 2.0
		halo_sb.content_margin_bottom = 2.0
		portrait_halo.add_theme_stylebox_override("panel", halo_sb)
		vbox.add_child(portrait_halo)

		var portrait_rect := TextureRect.new()
		portrait_rect.name = "Portrait"
		portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait_rect.custom_minimum_size = Vector2(0.0, CAPTAIN_PORTRAIT_HEIGHT - 4.0)
		portrait_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		portrait_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait_rect.texture = _make_trimmed_atlas(portrait)
		portrait_halo.add_child(portrait_rect)

		var name_label := Label.new()
		name_label.name = "NameLabel"
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.theme_type_variation = &"CaptionLabel"
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.text = display_name
		# 关闭强裁切/省略号：21 名角色全名（含最长的 8 字名）均完整显示。
		name_label.clip_text = false
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		var semi_font: Font = UkiyoThemePack.get_font_semibold()
		if semi_font != null:
			name_label.add_theme_font_override("font", semi_font)
		name_label.add_theme_color_override("font_color", UkiyoThemePack.GOLD_TEXT if is_sel else Color("EFE1C2"))
		vbox.add_child(name_label)

		var sel_marker := Control.new()
		sel_marker.name = "SelectedMarker"
		sel_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sel_marker.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		sel_marker.offset_left = -16.0
		sel_marker.offset_right = -4.0
		sel_marker.offset_top = 4.0
		sel_marker.offset_bottom = 16.0
		var mk_sq := ColorRect.new()
		mk_sq.color = UkiyoThemePack.GOLD_TEXT
		mk_sq.size = Vector2(7.0, 7.0)
		mk_sq.pivot_offset = Vector2(3.5, 3.5)
		mk_sq.position = Vector2(2.5, 2.5)
		mk_sq.rotation_degrees = 45.0
		mk_sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sel_marker.add_child(mk_sq)
		sel_marker.visible = is_sel
		choice.add_child(sel_marker)

		choice.pressed.connect(_choose_captain.bind(card.id))
		_captain_options.add_child(choice)
	_layout_captain_choices()


static func get_trimmed_portrait_region(tex: Texture2D) -> Rect2i:
	if tex == null:
		return Rect2i()
	var key: String = tex.resource_path
	if not key.is_empty() and _portrait_trim_cache.has(key):
		return _portrait_trim_cache[key] as Rect2i
	var w: int = int(tex.get_width())
	var h: int = int(tex.get_height())
	var full_rect := Rect2i(0, 0, w, h)
	var img: Image = tex.get_image()
	if img == null or img.is_empty() or w <= 0 or h <= 0:
		if not key.is_empty():
			_portrait_trim_cache[key] = full_rect
		return full_rect
	var iw: int = img.get_width()
	var ih: int = img.get_height()
	var top: int = -1
	for y: int in range(ih):
		for x: int in range(iw):
			if img.get_pixel(x, y).a >= ALPHA_TRIM_THRESHOLD:
				top = y
				break
		if top >= 0:
			break
	if top < 0:
		if not key.is_empty():
			_portrait_trim_cache[key] = full_rect
		return full_rect
	var bottom: int = top
	for y: int in range(ih - 1, top - 1, -1):
		var found: bool = false
		for x: int in range(iw):
			if img.get_pixel(x, y).a >= ALPHA_TRIM_THRESHOLD:
				bottom = y
				found = true
				break
		if found:
			break
	var left: int = iw - 1
	for x: int in range(iw):
		var found_l: bool = false
		for y: int in range(top, bottom + 1):
			if img.get_pixel(x, y).a >= ALPHA_TRIM_THRESHOLD:
				left = x
				found_l = true
				break
		if found_l:
			break
	var right: int = left
	for x: int in range(iw - 1, left - 1, -1):
		var found_r: bool = false
		for y: int in range(top, bottom + 1):
			if img.get_pixel(x, y).a >= ALPHA_TRIM_THRESHOLD:
				right = x
				found_r = true
				break
		if found_r:
			break
	var trimmed := Rect2i(left, top, right - left + 1, bottom - top + 1)
	var final_rect := trimmed if trimmed.size.x > 0 and trimmed.size.y > 0 else full_rect
	if not key.is_empty():
		_portrait_trim_cache[key] = final_rect
	return final_rect


static func _make_trimmed_atlas(tex: Texture2D) -> AtlasTexture:
	if tex == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2(get_trimmed_portrait_region(tex))
	atlas.filter_clip = true
	return atlas


static func _make_card_style(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(4)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


func _build_difficulty_choices() -> void:
	_difficulty_picker.clear()
	var ids: Array[String] = Difficulty.order()
	if not ids.has(_picked_difficulty):
		_picked_difficulty = Difficulty.default_id()
	for id: String in ids:
		_difficulty_picker.add_item("%s · %s" % [Difficulty.display_name(id), Difficulty.summary(id)])
		_difficulty_picker.set_item_metadata(_difficulty_picker.item_count - 1, id)
	_difficulty_picker.select(maxi(ids.find(_picked_difficulty), 0))
	_difficulty_picker.tooltip_text = "难度只改变相对倍率；常世航程为 1.00× 工程基线。"
	if _difficulty_chip_row != null:
		for child: Node in _difficulty_chip_row.get_children():
			_difficulty_chip_row.remove_child(child)
			child.free()
		_difficulty_chips.clear()
		for i: int in range(ids.size()):
			var chip := Label.new()
			chip.name = "DifficultyChip_%d" % i
			chip.set_meta("tier_id", ids[i])
			chip.theme_type_variation = &"CaptionLabel"
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_difficulty_chip_row.add_child(chip)
			_difficulty_chips.append(chip)
	_refresh_difficulty_card_state()


func _refresh_difficulty_card_state() -> void:
	var palette: Array[Color] = [Color("5FA683"), Color("D8B25E"), Color("CC7E42"), Color("B8453A")]
	var bold_font: Font = UkiyoThemePack.get_font_bold()
	var semi_font: Font = UkiyoThemePack.get_font_semibold()
	for i: int in range(_difficulty_chips.size()):
		var chip: Label = _difficulty_chips[i]
		var tid: String = str(chip.get_meta("tier_id", ""))
		var selected: bool = tid == _picked_difficulty
		chip.text = Difficulty.short_name(tid)
		var base_col: Color = palette[i % palette.size()]
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(base_col.r * 0.65, base_col.g * 0.65, base_col.b * 0.65, 0.90) if selected else Color(0.16, 0.11, 0.08, 0.72)
		sb.border_color = UkiyoThemePack.GOLD_TEXT if selected else Color(base_col.r, base_col.g, base_col.b, 0.52)
		sb.set_border_width_all(2 if selected else 1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 8.0
		sb.content_margin_right = 8.0
		sb.content_margin_top = 2.0
		sb.content_margin_bottom = 2.0
		chip.add_theme_stylebox_override("normal", sb)
		var f: Font = bold_font if selected else semi_font
		if f != null:
			chip.add_theme_font_override("font", f)
		chip.add_theme_color_override("font_color", Color("FFF5D6") if selected else base_col.lightened(0.22))
		chip.add_theme_color_override("font_outline_color", UkiyoThemePack.OUTLINE_INK)
		chip.add_theme_constant_override("outline_size", 1)


func _choose_difficulty_index(index: int) -> void:
	if index < 0 or index >= _difficulty_picker.item_count:
		return
	var picked: String = str(_difficulty_picker.get_item_metadata(index))
	_picked_difficulty = Difficulty.normalize_id(picked)
	_refresh_difficulty_card_state()
	_refresh_prep_preview()


func _choose_difficulty(id: String) -> void:
	_picked_difficulty = Difficulty.normalize_id(id)
	_build_difficulty_choices()
	_refresh_prep_preview()


func _layout_captain_choices() -> void:
	var view_size := get_viewport().get_visible_rect().size
	var scrollbar_width := _captain_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var stride := CAPTAIN_CARD_SIZE.x + CAPTAIN_CARD_GAP
	var max_cols := mini(CAPTAIN_MAX_COLUMNS, maxi(_captain_options.get_child_count(), 1))
	var columns := clampi(floori((view_size.x - 32 - scrollbar_width + CAPTAIN_CARD_GAP) / stride), 1, max_cols)
	var count := _captain_options.get_child_count()
	columns = mini(columns, maxi(count, 1))
	_captain_options.columns = columns
	var rows := ceili(float(count) / columns)
	var est_height := rows * (CAPTAIN_CARD_SIZE.y + CAPTAIN_CARD_GAP) - CAPTAIN_CARD_GAP
	var real_height := _captain_options.get_combined_minimum_size().y
	var target_height := maxf(est_height, real_height) + 4.0
	# 动态扣除标题 / 个人特性预览 / 难度 / 按钮等固定行高度：新增详情文案后仍不溢出视口。
	var fixed_height: float = 0.0
	var visible_box_rows: int = 0
	for child: Node in _box.get_children():
		if not (child is Control):
			continue
		var box_child := child as Control
		if not box_child.visible or box_child == _captain_picker:
			continue
		visible_box_rows += 1
		if box_child == _prep_preview:
			fixed_height += maxf(PREVIEW_RESERVE_HEIGHT, box_child.get_combined_minimum_size().y)
		else:
			fixed_height += box_child.get_combined_minimum_size().y
	var picker_fixed: float = 0.0
	var picker_visible_rows: int = 0
	for child: Node in _captain_picker.get_children():
		if not (child is Control):
			continue
		var picker_child := child as Control
		if not picker_child.visible or picker_child == _captain_scroll:
			continue
		picker_visible_rows += 1
		picker_fixed += picker_child.get_combined_minimum_size().y
	var picker_sep: float = float(_captain_picker.get_theme_constant("separation"))
	var box_sep: float = float(_box.get_theme_constant("separation"))
	var margins: float = float(_content_host.get_theme_constant("margin_top") + _content_host.get_theme_constant("margin_bottom"))
	var frame_sb: StyleBox = _modal_frame.get_theme_stylebox("panel")
	if frame_sb != null:
		margins += frame_sb.get_margin(SIDE_TOP) + frame_sb.get_margin(SIDE_BOTTOM)
	var separators: int = visible_box_rows + maxi(picker_visible_rows, 0)
	var other_height: float = fixed_height + picker_fixed + float(picker_visible_rows) * picker_sep + float(separators) * box_sep
	var max_height := maxf(CAPTAIN_CARD_SIZE.y, view_size.y - margins - other_height - 4.0)
	_captain_scroll.custom_minimum_size = Vector2(
		columns * stride - CAPTAIN_CARD_GAP + scrollbar_width,
		clampf(target_height, CAPTAIN_CARD_SIZE.y, max_height))


func _choose_captain(id: StringName) -> void:
	_picked_captain = id
	var target_name: String = "Captain_" + String(id)
	var bold_font: Font = UkiyoThemePack.get_font_bold()
	var semi_font: Font = UkiyoThemePack.get_font_semibold()
	for child: Node in _captain_options.get_children():
		var is_sel: bool = String(child.name) == target_name
		var marker: Control = child.get_node_or_null("SelectedMarker") as Control
		if marker != null:
			marker.visible = is_sel
		var n_lbl: Label = child.get_node_or_null("CardMargin/CardVBox/NameLabel") as Label
		if n_lbl != null:
			n_lbl.add_theme_color_override("font_color", UkiyoThemePack.GOLD_TEXT if is_sel else Color("EFE1C2"))
			var f: Font = bold_font if is_sel else semi_font
			if f != null:
				n_lbl.add_theme_font_override("font", f)
	_refresh_prep_preview()


func _refresh_prep_preview(preview_id: StringName = &"") -> void:
	if _host == null:
		return
	var target_id: StringName = preview_id if preview_id != &"" else _picked_captain
	var card: Dictionary = _host._crew.get_registry().get_card(target_id)
	if _preview_portrait != null:
		var p_tex: Texture2D = _host._crew_art.get_texture(str(card.get("art_key", "")) + "_idle") if not card.is_empty() else null
		_preview_portrait.texture = _make_trimmed_atlas(p_tex)
	if card.is_empty():
		_preview_label.set_semantic_text("请选择一位船长查看出航船况。", &"dark")
		return
	var title_text := str(card.get("title", "")).strip_edges()
	var header := str(card.name) if title_text.is_empty() else "%s（%s）" % [card.name, title_text]
	var traits_text := _trait_summary(card)
	var personal_text := _personal_effect_text(card)
	var tags_text: String = _host._crew.synergies.all_synergy_text(card)
	if tags_text.is_empty():
		tags_text = "无"
	var form: Dictionary = _host._crew.forms.cards.get(card.id, {})
	var weapon_id := str(form.get("required_block_id", ""))
	var weapon_name := ""
	if not weapon_id.is_empty() and _host._controller.definition_for(StringName(weapon_id)) != null \
			and _host._controller.definition_for(StringName(weapon_id)).hide_from_build_bar \
			and not (form.get("alternate_block_ids", []) as Array).is_empty():
		weapon_name = _block_display_name(str((form.get("alternate_block_ids", []) as Array).front()))
	if weapon_name.is_empty():
		weapon_name = _block_display_name(weapon_id)
	var evo_name := str(form.get("evolution_name", ""))
	var sig_text := "无"
	if not weapon_name.is_empty() and not evo_name.is_empty():
		sig_text = "%s → 「%s」" % [weapon_name, evo_name]
	elif not weapon_name.is_empty():
		sig_text = weapon_name
	elif not evo_name.is_empty():
		sig_text = evo_name
	var diff_id := Difficulty.normalize_id(_picked_difficulty)
	var res_mult := Difficulty.mult(diff_id, "starting_resource_mult")
	var haz_mult := Difficulty.mult(diff_id, "hazard_rate_mult")
	var leak_mult := Difficulty.mult(diff_id, "leak_rate_mult")
	var sink_mult := Difficulty.mult(diff_id, "sink_pressure_mult")
	var start_scrap := maxi(roundi(float(DEFAULT_BASE_SCRAP) * res_mult), 0)
	var evo_lookup := func(bid: String) -> String: return _block_display_name(bid)
	var evo_cond_line: String = CrewInfoText.evolution_condition_text(form, evo_lookup, _host._crew)
	if evo_cond_line == "":
		evo_cond_line = "进化条件：建成对应专属设施即自动觉醒进化"
	var summary_text := "%s · %s | 羁绊：%s | 专武：%s\n%s\n个人特性：%s\n难度：%s（资源 %.2f× · 灾害 %.2f× · 进水 %.2f× · 沉没 %.2f×） | 初始废料：%d" % [
		header, traits_text, tags_text, sig_text, evo_cond_line, personal_text,
		Difficulty.display_name(diff_id), res_mult, haz_mult, leak_mult, sink_mult, start_scrap,
	]
	_preview_label.set_semantic_text(summary_text, &"dark")
	if _page == Page.TITLE:
		_layout_captain_choices()


func _block_display_name(block_id: String) -> String:
	if block_id.is_empty() or _host == null:
		return ""
	var block_key := StringName(block_id)
	var catalog: Variant = _host._event_system.block_catalog if _host._event_system != null else null
	if catalog is Dictionary:
		var entry: Variant = (catalog as Dictionary).get(block_key, (catalog as Dictionary).get(block_id, null))
		if entry is BlockDefinition:
			var disp := str((entry as BlockDefinition).display_name).strip_edges()
			if not disp.is_empty():
				return disp
		elif entry is Dictionary:
			var disp_dict := str((entry as Dictionary).get("display_name", (entry as Dictionary).get("name", ""))).strip_edges()
			if not disp_dict.is_empty():
				return disp_dict
	return block_id


static func _personal_effect_text(card: Dictionary) -> String:
	var parts := PackedStringArray()
	var raw_traits: Variant = card.get("traits", [])
	if raw_traits is Array:
		for trait_var: Variant in raw_traits as Array:
			if trait_var is Dictionary:
				var line: String = _trait_effect_line(trait_var as Dictionary)
				if not line.is_empty():
					parts.append(line)
	if parts.is_empty():
		parts.append(CrewInfoText.no_trait_description())
	return "；".join(parts)


static func _trait_effect_line(trait_data: Dictionary) -> String:
	var trait_type: String = str(trait_data.get("type", ""))
	match trait_type:
		CrewTraits.TRAIT_COMPARTMENT_PUMP_AURA:
			var bonus: float = float(trait_data.get("pump_efficiency_bonus", CrewTraits.DEFAULT_PUMP_EFFICIENCY_BONUS))
			return "同舱泵效 %+d%%" % int(roundi(bonus * 100.0))
		CrewTraits.TRAIT_COMPARTMENT_STAT_AURA:
			var stat_key: String = str(trait_data.get("stat_key", ""))
			var op_str: String = str(trait_data.get("op", "ADD")).to_upper()
			var raw_value: float = float(trait_data.get("value", 0.0))
			var shown_value: float = raw_value * 100.0 if op_str == "MULT" else raw_value
			var value_text: String = "%+d%%" % int(roundi(shown_value))
			match stat_key:
				"leak_inflow_rate":
					return "所在分舱进水 %s" % value_text
				"pump_efficiency":
					return "所在分舱泵效 %s" % value_text
				"power_trip_threshold_pct":
					return "所在分舱跳闸阈值 %s" % value_text
			return "所在分舱增益 %s" % value_text
		CrewTraits.TRAIT_WADING_SLIP_TIMER:
			return "深水易滑：水位 ≥%d%% 连续移动 %.1f 秒打滑 %.1f 秒" % [
				int(roundi(float(trait_data.get("min_water_pct", CrewTraits.DEFAULT_SLIP_MIN_WATER_PCT)))),
				float(trait_data.get("trigger_sec", CrewTraits.DEFAULT_SLIP_TRIGGER_SEC)),
				float(trait_data.get("stun_sec", CrewTraits.DEFAULT_SLIP_STUN_SEC))]
		CrewTraits.TRAIT_FLOOD_WADE_IMMUNITY:
			return "免涉水减速"
		CrewTraits.TRAIT_DRY_WORK_BONUS:
			return "干舱快修：水位 ≤%d%% 修补 +%d%%" % [
				int(roundi(float(trait_data.get("max_water_pct", 20.0)))),
				int(roundi(float(trait_data.get("repair_speed_bonus", 0.20)) * 100.0))]
		CrewTraits.STREAK:
			return "连修加速：每层修补 +%d%%（上限 %d 层）" % [
				int(roundi(float(trait_data.get("bonus_per_stack", 0.05)) * 100.0)),
				int(trait_data.get("max_stacks", 3))]
		CrewTraits.SURGE:
			return "危急爆发：水位 ≥%d%% 或倾覆危机时修补 +%d%%、舀水 +%d%%" % [
				int(roundi(float(trait_data.get("flood_ratio_threshold", 0.55)) * 100.0)),
				int(roundi((float(trait_data.get("repair_speed_mult", 1.0)) - 1.0) * 100.0)),
				int(roundi((float(trait_data.get("bail_speed_mult", 1.0)) - 1.0) * 100.0))]
		CrewTraits.GUARDIAN:
			return "护电专精：本舱跳闸阈值 +%d%%，合闸速度 +%d%%" % [
				int(roundi(float(trait_data.get("local_trip_threshold_bonus", 8.0)))),
				int(roundi((float(trait_data.get("reset_speed_mult", 1.0)) - 1.0) * 100.0))]
		CrewTraits.TRAIT_WATER_PHOBIA_SLOW:
			return "遇水减速：水位 ≥%d%% 时移速 ×%.2f" % [
				int(roundi(float(trait_data.get("min_water_pct", 25.0)))),
				float(trait_data.get("speed_mult", 0.55))]
	return ""


static func _trait_summary(card: Dictionary) -> String:
	if not str(card.role_summary).is_empty():
		return card.role_summary
	var names := {
		CrewTraits.TRAIT_COMPARTMENT_PUMP_AURA: "抽水增效",
		CrewTraits.TRAIT_COMPARTMENT_STAT_AURA: "分舱增益",
		CrewTraits.TRAIT_WADING_SLIP_TIMER: "深水易滑",
		CrewTraits.TRAIT_FLOOD_WADE_IMMUNITY: "免涉水减速",
		CrewTraits.TRAIT_DRY_WORK_BONUS: "干舱快修",
		CrewTraits.STREAK: "连修加速", CrewTraits.SURGE: "危急爆发", CrewTraits.GUARDIAN: "护电专精",
		CrewTraits.TRAIT_WATER_PHOBIA_SLOW: "遇水减速",
	}
	var labels := PackedStringArray()
	for trait_data: Dictionary in card.traits:
		var tag: String = names.get(trait_data.type, "")
		if not tag.is_empty() and not labels.has(tag):
			labels.append(tag)
	return CrewInfoText.no_trait_description() if labels.is_empty() else " · ".join(labels)


func _toggle_sound() -> void:
	AudioManager.set_level((AudioManager.level + 1) % 5)


func _refresh_sound(button: Button) -> void:
	button.text = "音效  %s  ·  点击切换" % ("关闭" if AudioManager.level == 0 else "%d%%" % (25 * AudioManager.level))


func _toggle_display_mode() -> void:
	AudioManager.toggle_fullscreen(true)


func _refresh_display_mode(button: Button) -> void:
	if button == null or not is_instance_valid(button):
		return
	button.text = "显示模式  %s  ·  点击切换 [F11]" % ("全屏" if AudioManager.fullscreen else "窗口")


func _on_display_mode_changed(_is_fullscreen: bool) -> void:
	_refresh_display_mode(_display_mode_button)


func show_menu() -> void:
	# 第 20 棒：打开导航菜单前自动收起白昼船员派遣条（若仍展开）。
	if _host != null and _host.has_method("close_crew_dispatch_if_open"):
		_host.call("close_crew_dispatch_if_open")
	_open(Page.MENU, "航行菜单")
	var daytime: bool = _host.session.can_manage_formal_save()
	var slot: Dictionary = _host.session.formal_slot() if daytime else {"error": ERR_UNAVAILABLE}
	var suffix := "" if daytime else "（仅白昼可用）"
	if daytime and slot.error != OK:
		_status.text = _slot_notice(slot.error)
	_button("保存航行" + suffix, _save, not daytime).name = "SaveVoyage"
	_button("读取存档" + suffix, _load, not daytime or slot.error != OK).name = "LoadVoyage"
	var sound := _button("", _toggle_sound)
	sound.pressed.connect(_refresh_sound.bind(sound))
	_refresh_sound(sound)
	var settings_btn := _button("设置", show_settings.bind(Page.MENU))
	settings_btn.name = "MenuSettings"
	settings_btn.tooltip_text = "设置：调整音效档位、背景音乐音量与全屏显示模式（立即生效并保存）"
	_button("重新开始新航行", request_new.bind(_host.voyage.voyage_mode))
	_button("返回封面", show_cover)
	_button("名作图鉴", show_gallery).name = "MenuGallery"
	_button("关闭菜单", close_overlay).grab_focus()


func request_new(mode: String, seed: Variant = null, captain_id: StringName = &"",
		difficulty_id: String = "") -> void:
	if _launching:
		return
	var chosen: StringName = captain_id
	if chosen == &"":
		chosen = _picked_captain if _page == Page.TITLE else _host._crew.get_captain_id()
	if chosen == &"":
		return
	var chosen_difficulty: String = difficulty_id
	if chosen_difficulty.strip_edges() == "":
		chosen_difficulty = _picked_difficulty if _page == Page.TITLE else _host.voyage.difficulty_id
	chosen_difficulty = Difficulty.normalize_id(chosen_difficulty)
	var slot: Dictionary = _host.session.formal_slot()
	if _page != Page.MENU and slot.error != OK:
		_launch(mode, seed, chosen, chosen_difficulty)
		return
	_previous = _page
	_mode = mode
	_seed = seed
	_confirmed_captain = chosen
	_confirmed_difficulty = chosen_difficulty
	_open(Page.CONFIRM, "开始新航行？")
	var captain: Dictionary = _host._crew.get_registry().get_card(chosen)
	_details.text = "%s · 船长 %s\n难度  %s · %s" % [
		_mode_name(mode), captain.get("name", chosen),
		Difficulty.display_name(chosen_difficulty), Difficulty.summary(chosen_difficulty)]
	if slot.error == OK:
		_details.text += "\n第 1 天的自动存档将覆盖现有存档。"
	_button("确认开始", _confirm_new).name = "ConfirmNew"
	_button("取消", _cancel_confirm).grab_focus()


func _confirm_new() -> void:
	_launch(_mode, _seed, _confirmed_captain, _confirmed_difficulty)


func _launch(mode: String, seed: Variant, captain_id: StringName, difficulty_id: String = "") -> void:
	_launching = true
	_host.session.start_new_voyage(mode, seed, captain_id, difficulty_id)


func show_launch_error() -> void:
	_launching = false
	_status.text = "暂时无法开始新航行。"


func _cancel_confirm() -> void:
	match _previous:
		Page.COVER:
			show_cover()
		Page.TITLE:
			show_title()
		Page.MENU:
			show_menu()
		_:
			close_overlay()


func _open(page: Page, heading: String) -> void:
	_hide_gallery_view()
	_page = page
	var is_cover_page := page == Page.COVER
	var is_prep_page := page == Page.TITLE
	_captain_picker.visible = is_prep_page
	_difficulty_row.visible = is_prep_page
	if _difficulty_card != null:
		_difficulty_card.visible = is_prep_page
	_prep_preview.visible = is_prep_page
	_cover_gradient.visible = is_cover_page
	_cover_version.visible = is_cover_page
	var show_cover_cg: bool = page in [Page.COVER, Page.TITLE, Page.SETTINGS, Page.CONFIRM]
	_cover_bg.visible = show_cover_cg and _cover_bg.texture != null
	if is_cover_page:
		_cover_bg.modulate = Color(1.0, 1.0, 1.0, 1.0)
	elif show_cover_cg:
		_cover_bg.modulate = Color(0.86, 0.80, 0.72, 0.22)
	_curtain.color = Color(0, 0, 0, 0) if is_cover_page else SOLID_CURTAIN_COLOR
	_apply_layout_for_page(page)
	_set_hud_visible(page not in [Page.COVER, Page.TITLE, Page.SETTINGS])
	_display_mode_button = null
	for button in _actions.get_children():
		_actions.remove_child(button)
		button.queue_free()
	_heading.text = heading
	_details.text = ""
	_status.text = ""
	_curtain.show()
	_host.set_navigation_blocked(true)


func _apply_layout_for_page(page: Page) -> void:
	if page == Page.COVER:
		_content_host.add_theme_constant_override("margin_left", 64)
		_content_host.add_theme_constant_override("margin_right", 64)
		_content_host.add_theme_constant_override("margin_top", 48)
		_content_host.add_theme_constant_override("margin_bottom", 56)
		_box.add_theme_constant_override("separation", 12)
		_modal_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_modal_frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_modal_frame.size_flags_vertical = Control.SIZE_SHRINK_END
		_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_box.size_flags_vertical = Control.SIZE_SHRINK_END
		_box.custom_minimum_size.x = 280
		_actions.custom_minimum_size.x = 260
		_actions.alignment = FlowContainer.ALIGNMENT_BEGIN
		_details.visible = true
		_status.visible = true
		_heading_left_rule.visible = false
		_heading_right_rule.visible = false
		_heading_ornament_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		for label: Label in [_heading, _details, _status]:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	elif page == Page.TITLE:
		_heading_left_rule.visible = true
		_heading_right_rule.visible = true
		_heading_ornament_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_content_host.add_theme_constant_override("margin_left", 16)
		_content_host.add_theme_constant_override("margin_right", 16)
		_content_host.add_theme_constant_override("margin_top", 6)
		_content_host.add_theme_constant_override("margin_bottom", 6)
		_box.add_theme_constant_override("separation", 6)
		_modal_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_modal_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_modal_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_box.custom_minimum_size.x = 340
		_actions.custom_minimum_size.x = 0
		_actions.alignment = FlowContainer.ALIGNMENT_CENTER
		# Second act focuses on captain cards, difficulty & compact 2-line preview;
		# save details already live on Act 1 cover, saving ~44px vertically so 7x3 never clips at 1280x720.
		_details.visible = false
		_status.visible = not _status.text.is_empty()
		for label: Label in [_heading, _details, _status]:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		_heading_left_rule.visible = false
		_heading_right_rule.visible = false
		_heading_ornament_row.alignment = BoxContainer.ALIGNMENT_CENTER
		UkiyoThemePack.apply_cedar_panel(_modal_frame, Vector4(28.0, 24.0, 28.0, 24.0), 36.0)
		_modal_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_modal_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_content_host.add_theme_constant_override("margin_left", 16)
		_content_host.add_theme_constant_override("margin_right", 16)
		_content_host.add_theme_constant_override("margin_top", 16)
		_content_host.add_theme_constant_override("margin_bottom", 16)
		_box.add_theme_constant_override("separation", 12)
		_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_box.custom_minimum_size.x = 340
		_actions.custom_minimum_size.x = 0
		_actions.alignment = FlowContainer.ALIGNMENT_CENTER
		_details.visible = true
		_status.visible = true
		for label: Label in [_heading, _details, _status]:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _set_hud_visible(show_hud: bool) -> void:
	if _host != null and _host._hud != null:
		_host._hud.visible = show_hud


func close_overlay() -> void:
	_hide_gallery_view()
	_page = Page.CLOSED
	_curtain.hide()
	_set_hud_visible(true)
	if _host != null and _host._form_view != null:
		_host._form_view.refresh_now()
	_host.set_navigation_blocked(false)


## 独立托管的永久图鉴覆盖层：仅通过宿主公开 getter 取数据，不触碰宿主私有状态。
func show_gallery() -> void:
	if _host == null:
		return
	_build_gallery_view()
	if _gallery_view == null:
		return
	# 第 19 棒：从胜利结算卷轴进入图鉴时隐藏底层卷轴，关闭后由宿主 set_navigation_blocked(false) 恢复。
	if _page == Page.CLOSED and _host.voyage != null and _host.voyage.run_state != "running" \
			and _host.get("voyage_ui") != null and _host.voyage_ui.has_method("hide_scroll_for_overlay"):
		_host.voyage_ui.hide_scroll_for_overlay()
	_gallery_return_page = _page if _page in [Page.COVER, Page.TITLE, Page.MENU, Page.SETTINGS, Page.CLOSED] else Page.MENU
	if _gallery_view != null:
		var run_menu_gallery: bool = _gallery_return_page == Page.MENU and _host != null and _host.get("voyage") != null \
			and _host.voyage.run_state == "running" and _host.get("_artworks") != null and _host.has_method("_get_gallery_visit_status_for_ui")
		if run_menu_gallery:
			_gallery_view.bind_curation_context(_host.get("_artworks"), Callable(_host, "_get_gallery_visit_status_for_ui"))
		else:
			_gallery_view.bind_curation_context(null)
	_page = Page.GALLERY
	_curtain.hide()
	_gallery_view.open()


func _build_gallery_view() -> void:
	if _gallery_view != null:
		return
	var registry: ArtworkCardRegistry = _host.get_artwork_registry()
	var store: ArtGalleryStore = _host.get_art_gallery()
	if registry == null or store == null:
		return
	_gallery_view = ArtworkGalleryView.new()
	_gallery_view.name = "GalleryOverlay"
	add_child(_gallery_view)
	_gallery_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gallery_view.setup(registry, store)
	_gallery_view.close_requested.connect(_return_from_gallery)
	_gallery_view.receive_visitor_requested.connect(_on_gallery_receive_visitor)
	_gallery_view.hide()


func _on_gallery_receive_visitor() -> void:
	if _gallery_return_page != Page.MENU or _host == null or not _host.has_method("request_gallery_visit_from_navigation"):
		return
	_host.call("request_gallery_visit_from_navigation", self)


func _hide_gallery_view() -> void:
	if _gallery_view != null and _gallery_view.is_open():
		_gallery_view.reset_to_list()
		_gallery_view.close()


## 按 Esc 或关闭按钮只退出图鉴返回来源页（封面 / 出航整备 / 主菜单 / 设置），绝不误关整个导航栏。
func _return_from_gallery() -> void:
	if _page != Page.GALLERY:
		return
	var target: Page = _gallery_return_page
	_hide_gallery_view()
	match target:
		Page.COVER:
			show_cover()
		Page.TITLE:
			show_title()
		Page.SETTINGS:
			show_settings(_settings_return_page)
		Page.MENU:
			show_menu()
		_:
			close_overlay()


func is_open() -> bool:
	return _page != Page.CLOSED or (_gallery_view != null and _gallery_view.is_open())


## 当前是否处于封面首页上下文（封面 / 出航整备，或从封面进入的设置 / 图鉴）。
## 局内 Esc 航行菜单、设置、确认框与局内图鉴均返回 false，避免 BGM 误切回封面曲。
func is_cover_context() -> bool:
	match _page:
		Page.COVER, Page.TITLE:
			return true
		Page.SETTINGS:
			return _settings_return_page == Page.COVER
		Page.GALLERY:
			if _gallery_return_page in [Page.COVER, Page.TITLE]:
				return true
			return _gallery_return_page == Page.SETTINGS and _settings_return_page == Page.COVER
		_:
			return false


func is_gallery() -> bool:
	return _page == Page.GALLERY


func get_gallery_view() -> ArtworkGalleryView:
	return _gallery_view


func _button(caption: String, action: Callable, disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = caption
	button.disabled = disabled
	button.custom_minimum_size.y = 34
	UkiyoThemePack.apply_wood_button(button, 16.0, 4.0)
	button.pressed.connect(action)
	_actions.add_child(button)
	return button


func _continue() -> void:
	if not _host.session.continue_from_title():
		show_cover()
		_status.text = "无法恢复此存档。"


func _save() -> void:
	var saved: bool = _host.session.save_formal()
	show_menu()
	_status.text = "航行已保存。" if saved else "存档写入失败。"


func _load() -> void:
	if not _host.session.load_formal():
		show_menu()
		_status.text = "无法恢复此存档。"


func _is_interactive() -> bool:
	return DisplayServer.get_name() != "headless"


func _quit_game() -> void:
	get_tree().quit()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.keycode != KEY_ESCAPE or not event.pressed or event.echo:
		return
	if _launching or _host.is_event_modal_open() and _page == Page.CLOSED:
		return
	match _page:
		Page.COVER:
			return
		Page.TITLE:
			show_cover()
		Page.SETTINGS:
			_leave_settings()
		Page.CONFIRM:
			_cancel_confirm()
		Page.MENU:
			close_overlay()
		Page.GALLERY:
			if _gallery_view != null and _gallery_view.handle_escape():
				pass
			else:
				_return_from_gallery()
		Page.CLOSED:
			if _host.voyage.run_state != "running":
				return
			if not _host.cancel_active_tool():
				show_menu()
	get_viewport().set_input_as_handled()


static func _mode_name(mode: String) -> String:
	return "9 日标准" if mode == "standard" else "无尽漂流"


static func _slot_notice(error: int) -> String:
	return "暂无正式存档。" if error == ERR_FILE_NOT_FOUND else "正式存档损坏或不可读取。"
