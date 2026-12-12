extends CanvasLayer
## Functional title, system menu and new-run confirmation.

enum Page { CLOSED, TITLE, MENU, CONFIRM }

var _host: Node
var _page := Page.CLOSED
var _previous := Page.CLOSED
var _curtain := ColorRect.new()
var _box := VBoxContainer.new()
var _heading := Label.new()
var _details := Label.new()
var _status := Label.new()
var _actions := VBoxContainer.new()
var _mode := ""
var _seed: Variant
var _launching := false


func setup(host: Node) -> void:
	_host = host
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
	_box.add_child(_actions)
	_box.move_child(_status, -1)
	_actions.add_theme_constant_override("separation", 8)


func is_title() -> bool:
	return _page == Page.TITLE


func show_title() -> void:
	_open(Page.TITLE, ProjectSettings.get_setting("application/config/name"))
	var slot: Dictionary = _host.session.formal_slot()
	_details.text = "M3-4b · m3-step4a-clean"
	if slot.error == OK:
		var meta: Dictionary = slot.meta
		_details.text += "\n第 %d 天 · %s · 在船 %d 人" % [meta.day, _mode_name(meta.voyage_mode), meta.crew_count]
	else:
		_status.text = _slot_notice(slot.error)
	_button("继续航行", _continue, slot.error != OK).name = "ContinueVoyage"
	var standard := _button("开始 9 日标准航行", request_new.bind("standard"))
	standard.name = "NewStandard"
	_button("开始无尽漂流", request_new.bind("endless")).name = "NewEndless"
	(_actions.get_child(0) if slot.error == OK else standard).grab_focus()


func show_menu() -> void:
	_open(Page.MENU, "航行菜单")
	var daytime: bool = _host.session.can_manage_formal_save()
	var slot: Dictionary = _host.session.formal_slot() if daytime else {"error": ERR_UNAVAILABLE}
	var suffix := "" if daytime else "（仅白昼可用）"
	if daytime and slot.error != OK:
		_status.text = _slot_notice(slot.error)
	_button("保存航行" + suffix, _save, not daytime).name = "SaveVoyage"
	_button("读取存档" + suffix, _load, not daytime or slot.error != OK).name = "LoadVoyage"
	_button("重新开始新航行", request_new.bind(_host.voyage.voyage_mode))
	_button("返回开局界面", show_title)
	_button("关闭菜单", close_overlay).grab_focus()


func request_new(mode: String, seed: Variant = null) -> void:
	if _launching:
		return
	var slot: Dictionary = _host.session.formal_slot()
	if _page != Page.MENU and slot.error != OK:
		_launch(mode, seed)
		return
	_previous = _page
	_mode = mode
	_seed = seed
	_open(Page.CONFIRM, "开始新航行？")
	_details.text = _mode_name(mode)
	if slot.error == OK:
		_details.text += "\n第 1 天的自动存档将覆盖现有存档。"
	_button("确认开始", _confirm_new).name = "ConfirmNew"
	_button("取消", _cancel_confirm).grab_focus()


func _confirm_new() -> void:
	_launch(_mode, _seed)


func _launch(mode: String, seed: Variant) -> void:
	_launching = true
	_host.session.start_new_voyage(mode, seed)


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
	_page = page
	for button in _actions.get_children():
		_actions.remove_child(button)
		button.queue_free()
	_heading.text = heading
	_details.text = ""
	_status.text = ""
	_curtain.show()
	_host.set_navigation_blocked(true)


func close_overlay() -> void:
	_page = Page.CLOSED
	_curtain.hide()
	_host.set_navigation_blocked(false)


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
