extends CanvasLayer
## Functional title, system menu and new-run confirmation.

enum Page { CLOSED, TITLE, MENU, CONFIRM, GALLERY }

var _host: Node
var _page := Page.CLOSED
var _previous := Page.CLOSED
var _gallery_view: ArtworkGalleryView = null
var _gallery_return_page: Page = Page.MENU
var _curtain := ColorRect.new()
var _box := VBoxContainer.new()
var _heading := Label.new()
var _details := Label.new()
var _status := Label.new()
var _actions := HFlowContainer.new()
var _captain_picker := VBoxContainer.new()
const CAPTAIN_CARD_SIZE := Vector2(164, 126)
const CAPTAIN_CARD_GAP := 8
const CAPTAIN_MAX_COLUMNS := 7

var _captain_scroll := ScrollContainer.new()
var _captain_options := GridContainer.new()
var _difficulty_row := HBoxContainer.new()
var _difficulty_picker := OptionButton.new()
var _picked_captain: StringName
var _confirmed_captain: StringName
var _picked_difficulty: String = "normal"
var _confirmed_difficulty: String = "normal"
var _mode := ""
var _seed: Variant
var _launching := false


func setup(host: Node) -> void:
	_host = host
	var menu: Button = host._hud._make_button("系统 [Esc]")
	host._hud._row.add_child(menu)
	menu.pressed.connect(show_menu)
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.color = Color("07121cf5")
	_curtain.hide()
	var center := CenterContainer.new()
	_curtain.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(_box)
	_box.custom_minimum_size.x = 340
	_box.add_theme_constant_override("separation", 14)
	for label: Label in [_heading, _details, _status]:
		_box.add_child(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.add_theme_font_size_override("font_size", 28)
	_status.modulate = Color("ffd39b")
	_box.add_child(_captain_picker)
	var picker_label := Label.new()
	picker_label.text = "选择船长"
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
	_box.add_child(_difficulty_row)
	var difficulty_label := Label.new()
	difficulty_label.text = "难度"
	_difficulty_row.add_child(difficulty_label)
	_difficulty_picker.name = "DifficultyPicker"
	_difficulty_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_difficulty_picker.custom_minimum_size.y = 30
	_difficulty_picker.item_selected.connect(_choose_difficulty_index)
	_difficulty_row.add_child(_difficulty_picker)
	_box.add_child(_actions)
	_box.move_child(_status, -1)
	_actions.alignment = FlowContainer.ALIGNMENT_CENTER
	_actions.add_theme_constant_override("h_separation", 8)
	_actions.add_theme_constant_override("v_separation", 8)


func is_title() -> bool:
	return _page == Page.TITLE


func is_confirm() -> bool:
	return _page == Page.CONFIRM


func show_title() -> void:
	_open(Page.TITLE, ProjectSettings.get_setting("application/config/name"))
	var slot: Dictionary = _host.session.formal_slot()
	_picked_difficulty = Difficulty.normalize_id(_host.voyage.difficulty_id)
	_build_captain_choices()
	_build_difficulty_choices()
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
	_button("继续航行", _continue, slot.error != OK).name = "ContinueVoyage"
	var no_captain := _picked_captain == &""
	var standard := _button("开始 9 日标准航行", request_new.bind("standard"), no_captain)
	standard.name = "NewStandard"
	_button("开始无尽漂流", request_new.bind("endless"), no_captain).name = "NewEndless"
	_button("名作图鉴", show_gallery).name = "TitleGallery"
	if no_captain:
		_status.text = "没有可选船长。"
	(_actions.get_child(0) if slot.error == OK else standard).grab_focus()


func _build_captain_choices() -> void:
	for child: Node in _captain_options.get_children():
		_captain_options.remove_child(child)
		child.queue_free()
	var registry: CrewCardRegistry = _host._crew.get_registry()
	if not registry.get_card(_picked_captain).get("playable_captain", false):
		_picked_captain = _host._crew.get_default_captain_card().get("id", &"")
	var group := ButtonGroup.new()
	for card: Dictionary in registry.get_playable_captain_cards():
		var choice := Button.new()
		choice.name = "Captain_" + String(card.id)
		choice.custom_minimum_size = CAPTAIN_CARD_SIZE
		choice.add_theme_font_size_override("font_size", 13)
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = card.id == _picked_captain
		var portrait: Texture2D = _host._crew_art.get_texture(str(card.art_key) + "_idle")
		choice.icon = portrait
		choice.expand_icon = true
		choice.add_theme_constant_override("icon_max_width", 56)
		choice.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		var display_name := str(card.name) if portrait != null else "%s  %s" % [card.short_tag, card.name]
		var tags: String = _host._crew.synergies.tag_text(card)
		choice.text = display_name if tags.is_empty() else display_name + "\n" + tags.replace(" · ", "\n")
		choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		choice.alignment = HORIZONTAL_ALIGNMENT_CENTER
		choice.tooltip_text = choice.text + "\n" + _trait_summary(card)
		choice.pressed.connect(_choose_captain.bind(card.id))
		_captain_options.add_child(choice)
	_layout_captain_choices()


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


func _choose_difficulty_index(index: int) -> void:
	if index < 0 or index >= _difficulty_picker.item_count:
		return
	var picked: String = str(_difficulty_picker.get_item_metadata(index))
	_picked_difficulty = Difficulty.normalize_id(picked)


func _choose_difficulty(id: String) -> void:
	_picked_difficulty = Difficulty.normalize_id(id)
	_build_difficulty_choices()


func _layout_captain_choices() -> void:
	var view_size := get_viewport().get_visible_rect().size
	var scrollbar_width := _captain_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var stride := CAPTAIN_CARD_SIZE.x + CAPTAIN_CARD_GAP
	var columns := clampi(floori((view_size.x - 32 - scrollbar_width + CAPTAIN_CARD_GAP) / stride), 1, CAPTAIN_MAX_COLUMNS)
	var count := _captain_options.get_child_count()
	columns = mini(columns, maxi(count, 1))
	_captain_options.columns = columns
	var rows := ceili(float(count) / columns)
	var height := rows * (CAPTAIN_CARD_SIZE.y + CAPTAIN_CARD_GAP) - CAPTAIN_CARD_GAP
	_captain_scroll.custom_minimum_size = Vector2(columns * stride - CAPTAIN_CARD_GAP + scrollbar_width,
		clampf(height, CAPTAIN_CARD_SIZE.y, maxf(CAPTAIN_CARD_SIZE.y, view_size.y - 320)))


func _choose_captain(id: StringName) -> void:
	_picked_captain = id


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
	return "均衡抢修" if labels.is_empty() else " · ".join(labels)


func _toggle_sound() -> void:
	AudioManager.set_level((AudioManager.level + 1) % 5)


func _refresh_sound(button: Button) -> void:
	button.text = "音效  %s  ·  点击切换" % ("关闭" if AudioManager.level == 0 else "%d%%" % (25 * AudioManager.level))


func show_menu() -> void:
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
	_button("重新开始新航行", request_new.bind(_host.voyage.voyage_mode))
	_button("返回开局界面", show_title)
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
		Page.TITLE:
			show_title()
		Page.MENU:
			show_menu()
		_:
			close_overlay()


func _open(page: Page, heading: String) -> void:
	_hide_gallery_view()
	_page = page
	_captain_picker.visible = page == Page.TITLE
	_difficulty_row.visible = page == Page.TITLE
	for button in _actions.get_children():
		_actions.remove_child(button)
		button.queue_free()
	_heading.text = heading
	_details.text = ""
	_status.text = ""
	_curtain.show()
	_host.set_navigation_blocked(true)


func close_overlay() -> void:
	_hide_gallery_view()
	_page = Page.CLOSED
	_curtain.hide()
	_host.set_navigation_blocked(false)


## 独立托管的永久图鉴覆盖层：仅通过宿主公开 getter 取数据，不触碰宿主私有状态。
func show_gallery() -> void:
	if _host == null:
		return
	_build_gallery_view()
	if _gallery_view == null:
		return
	_gallery_return_page = _page if _page in [Page.TITLE, Page.MENU, Page.CLOSED] else Page.MENU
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
	_gallery_view.hide()


func _hide_gallery_view() -> void:
	if _gallery_view != null and _gallery_view.is_open():
		_gallery_view.reset_to_list()
		_gallery_view.close()


## 按 Esc 或关闭按钮只退出图鉴返回来源页（主菜单 / 标题），绝不误关整个导航栏。
func _return_from_gallery() -> void:
	if _page != Page.GALLERY:
		return
	var target: Page = _gallery_return_page
	_hide_gallery_view()
	match target:
		Page.TITLE:
			show_title()
		Page.MENU:
			show_menu()
		_:
			close_overlay()


func is_gallery() -> bool:
	return _page == Page.GALLERY


func get_gallery_view() -> ArtworkGalleryView:
	return _gallery_view


func _button(caption: String, action: Callable, disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = caption
	button.disabled = disabled
	button.custom_minimum_size.y = 34
	button.pressed.connect(action)
	_actions.add_child(button)
	return button


func _continue() -> void:
	if not _host.session.continue_from_title():
		show_title()
		_status.text = "无法恢复此存档。"


func _save() -> void:
	var saved: bool = _host.session.save_formal()
	show_menu()
	_status.text = "航行已保存。" if saved else "存档写入失败。"


func _load() -> void:
	if not _host.session.load_formal():
		show_menu()
		_status.text = "无法恢复此存档。"


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.keycode != KEY_ESCAPE or not event.pressed or event.echo:
		return
	if _launching or _host.is_event_modal_open() and _page == Page.CLOSED:
		return
	match _page:
		Page.TITLE:
			return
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
