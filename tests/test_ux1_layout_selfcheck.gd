extends Node

const Baseline = preload("res://tests/baseline_helper.gd")

var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	var game := preload("res://scenes/m2_sandbox.tscn").instantiate()
	game.blueprints.enabled = true
	add_child(game)
	var hud: SandboxHud = game._hud
	var modal: BlueprintUnlockModal = game.blueprints
	var crew: CrewSystem = game._crew
	var panel: Control = game.debug_panel
	var actions := hud.get_day_actions()
	var event := InputEventKey.new()
	event.keycode = KEY_F1
	event.pressed = true
	game.debug_panel._input(event)
	await get_tree().process_frame
	await get_tree().process_frame
	var bounds := get_viewport().get_visible_rect()
	check(bounds.size == Vector2(1280, 720), "logical viewport " + str(bounds))
	check(not modal.visible and game._cycle.day_index == 1 and hud.is_special_tab_dot_visible(), "quiet captain")
	var frame: Dictionary = game._camera.compute_safe_overview_frame(Rect2(0, -192, 32 * 64, 12 * 64))
	check(frame.hull_rect.size.x * frame.zoom <= frame.safe_rect.size.x + 0.1 and frame.hull_rect.size.y * frame.zoom <= frame.safe_rect.size.y + 0.1, "full hull")
	var readout: Label = hud.get_node("ShipReadout")
	check(bounds.encloses(readout.get_global_rect()) and readout.position.y < 56, "readout")
	for button: Button in [actions.get_salvage_button(), actions.get_prayer_button()]:
		check(not button.get_global_rect().intersects(readout.get_global_rect()), button.name)
		check(not button.get_global_rect().intersects(panel.get_global_rect()), "dock avoids " + button.name)
	check(panel.visible and panel.size.x >= 320 and panel.size.x <= 360 and panel.get_global_rect().end.x >= 1260, str(panel.get_global_rect()))
	check(game.debug_panel._body.size.x <= panel.size.x - 20, "dock scroll width")
	for child: Node in panel.find_children("*", "Button", true, false):
		var b := child as Button
		var width := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
		check(b.size.x >= width + 8 and b.get_global_rect().end.x <= panel.get_global_rect().end.x, b.text + str(b.size))
	var menu: OptionButton = game.debug_panel._event_list
	for i: int in menu.item_count:
		var caption := menu.get_item_text(i)
		var required := menu.get_theme_font("font").get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, menu.get_theme_font_size("font_size")).x
		check(required + 36 <= menu.size.x, caption)
	check(bounds.encloses(hud._toolbar_row.get_global_rect()) and hud._toolbar_row.position.y >= 670, "bottom bar")
	check(not actions.get_global_rect().intersects(hud._toolbar_row.get_global_rect()), "action clearance")
	var main_toggle := hud.get_build_menu_toggle_button()
	var tab_special := hud.get_build_tab_button("special")
	check(main_toggle != null and main_toggle.is_visible_in_tree() and not tab_special.is_visible_in_tree(), "single entry when collapsed")
	main_toggle.pressed.emit()
	tab_special.pressed.emit()
	await get_tree().process_frame
	var key := StringName(crew.forms.cards[crew.get_captain_id()].required_block_id)
	var card := hud.get_special_furniture_button(key)
	check(hud.drawer.expanded and card.visible and card.icon != null and card.position.x < 340, "drawer")
	check(card.tooltip_text.contains(hud._catalog[key].unlock_quote), "quote replay")
	main_toggle.pressed.emit()
	check(not hud.drawer.expanded and not card.visible, "collapse")
	main_toggle.pressed.emit()
	check(hud.drawer.expanded and hud.get_build_tab() == "special", "reopen remembers last tab")
	card.pressed.emit()
	check(game._controller.get_selected_id() == key and game._controller.get_mode() == BuildController.BuildMode.FURNITURE, "select")
	for id: StringName in [&"crate_1x1", &"bulkhead_2x2", &"wall_gear_1x1"]:
		check(hud._catalog.has(id) and hud._catalog[id].hide_from_build_bar and not hud._furniture_buttons.has(id), str(id))
	check(hud._furniture_buttons.has(&"mat_2x1"), "mat retained")
	_fake_card(hud, game._cycle)
	var events: EventSystem = game._event_system
	crew.unlock_all_slots()
	var guests := ["marisa", "satori"]
	var effects := []
	for guest: String in guests:
		effects.append({"type":"recruit_crew", "params":{"card_id":guest}})
	var locked := [{"type":"min_block_count", "params":{"block_id":String(key), "count":2}}, {"type":"crew_onboard", "params":{"card_id":guests[0]}}, {"type":"min_scrap", "params":{"amount":987}}]
	var fixture := {"id":"ux_fixture", "title":"试航", "pool":"salvage", "weight":1, "options":[
		{"id":"locked", "label":"检查", "conditions":locked, "effects":effects},
		{"id":"hidden", "label":"隐藏", "conditions":locked, "hide_if_locked":true},
		{"id":"internal", "label":"内部", "conditions":[{"type":"flag_is","params":{"flag":"secret"}}]},
		{"id":"invite", "label":"登船", "effects":effects}]}
	check(events.get_registry().register_card_for_test(fixture), "inject")
	events.trigger_card(&"ux_fixture", {})
	var dialog := hud.get_event_modal()
	await get_tree().process_frame
	await get_tree().process_frame
	check(bounds.encloses(dialog._dialog_panel.get_global_rect()), "event bounds")
	var btn := dialog.get_option_button(&"locked")
	check(btn != null and btn.disabled and btn.text.contains(crew.get_registry().get_card(&"marisa").name) and btn.text.contains("废料不足：需 987"), "lock reasons")
	check(btn.text.contains(hud._catalog[key].display_name), "block condition")
	check(dialog.get_option_button_count() == 2 and not events.resolve_option(&"hidden"), "hidden")
	check(not events.resolve_option(&"locked") and crew.get_companion_count() == 0, "reject")
	var observed := []
	EventBus.companion_recruited.connect(func(_id, _name): observed.append(dialog.visible and not modal.visible))
	check(events.resolve_option(&"invite"), "resolve")
	check(observed == [true, true], "no overlap")
	for guest: String in guests:
		await get_tree().process_frame
		var form: Dictionary = crew.forms.cards[StringName(guest)]
		var id := StringName(form.required_block_id)
		var block: BlockDefinition = hud._catalog[id]
		if block.hide_from_build_bar:
			id = StringName(form.alternate_block_ids.front())
			block = hud._catalog[id]
		check(modal.visible and not dialog.visible and game.get_effective_sim_dt(1) == 0, "paused")
		var details_plain: String = modal.details.get_parsed_text()
		check(modal.picture.texture != null and details_plain.contains(block.unlock_quote) and details_plain.contains(block.description), "details " + guest)
		check(details_plain.contains(form.evolution_name) and details_plain.contains("%d 废料 + %d 奉纳玉" % [game._controller._furniture_cost(id), game._controller.get_furniture_jade_cost(id)]), "cost " + guest)
		check(bounds.encloses(modal.confirm.get_global_rect()), "confirm")
		modal.confirm.pressed.emit()
	check(not modal.visible and game.get_effective_sim_dt(1) == 1, "resume")
	# 第 16 棒：seawater_filter_1x1 已移除 required_flag 硬锁，仅保留荷取在船条件；
	# 招募荷取后蓝图立即解锁并弹出蓝图确认弹窗。
	check(crew.recruit_companion(&"nitori"), "recruit nitori")
	check(modal.visible, "seawater filter blueprint unlocks once nitori is onboard")
	if modal.visible:
		modal.confirm.pressed.emit()
	check(not modal.visible, "blueprint modal dismissed")
	for form: Dictionary in crew.forms.cards.values():
		var def: BlockDefinition = hud._catalog[StringName(form.required_block_id)]
		check(not def.unlock_quote.is_empty(), def.display_name)
	# Freeze unrelated ship updates for the catalog sweep only. Keep EventModal's
	# real open/close signals, artwork and both layout frames for every card.
	var previous_mode := game.process_mode
	game.process_mode = Node.PROCESS_MODE_DISABLED
	EventBus.event_modal_opened.disconnect(game._on_event_modal_opened)
	EventBus.event_modal_closed.disconnect(game._on_event_modal_closed)
	EventBus.event_modal_closed.disconnect(hud._on_event_state_updated_closed)
	var measured := 0
	for entry: Dictionary in events.get_registry().get_all_cards():
		var is_visitor: bool = str(entry.get("pool", "")) == EventCardRegistry.POOL_GALLERY_VISIT
		if is_visitor:
			dialog.show_card(entry)
		else:
			events.trigger_card(entry.id, {})
		await get_tree().process_frame
		await get_tree().process_frame
		check(dialog.visible and bounds.encloses(dialog._dialog_panel.get_global_rect()), str(entry.id))
		if dialog._current_card_data.get("id") == entry.id and dialog._dialog_panel.get_global_rect().has_area():
			measured += 1
		if is_visitor:
			if str(entry.get("speaker_portrait_key", "")) != "":
				check(dialog.get_speaker_portrait_texture() != null and not dialog.is_illustration_placeholder_visible(), "visitor portrait loaded " + str(entry.id))
			dialog.hide_modal()
		else:
			events.close_modal_without_option()
	EventBus.event_modal_opened.connect(game._on_event_modal_opened)
	EventBus.event_modal_closed.connect(game._on_event_modal_closed)
	EventBus.event_modal_closed.connect(hud._on_event_state_updated_closed)
	game.process_mode = previous_mode
	check(measured == Baseline.count("events_cards") + 1, "measured every event and ux_fixture " + str(measured))
	game.voyage_ui.show_result(game)
	await get_tree().process_frame
	await get_tree().process_frame
	check(bounds.encloses(game.voyage_ui.report.get_global_rect()) and bounds.encloses(game.voyage_ui.restart.get_global_rect()), "voyage")
	game.voyage_ui.curtain.hide()
	get_window().size = Vector2i(768, 640)
	await get_tree().process_frame
	await get_tree().process_frame
	bounds = get_viewport().get_visible_rect()
	check(bounds.encloses(hud._toolbar_row.get_global_rect()) and bounds.encloses(panel.get_global_rect()), "compact bounds")
	check(not panel.get_global_rect().intersects(actions.get_global_rect()), "compact dock")
	check(bounds.encloses(readout.get_global_rect()) and not readout.get_global_rect().intersects(hud._selection_label.get_global_rect()), "compact status")
	game.free()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed > 0))


func _fake_card(hud: SandboxHud, cycle: GameCycle) -> void:
	var fixture: Dictionary = JSON.parse_string('{"id":"ux_hidden","size":[1,1],"hide_from_build_bar":true}')
	var catalog := hud._catalog.duplicate()
	var id := StringName(fixture.id)
	BuildController.selection_ids.append(id)
	for hidden: bool in [true, false]:
		fixture.hide_from_build_bar = hidden
		catalog[id] = BlockCatalog._parse(fixture)
		var probe := SandboxHud.new()
		add_child(probe)
		probe.setup(catalog, cycle)
		var config := ConfigLoader.load_dict("res://data/m2_config.json")
		config.build.furniture[fixture.id] = 4
		probe.enable_m2(config)
		check(probe._furniture_buttons.has(id) != hidden, "fixture " + str(hidden))
		probe.free()
	BuildController.selection_ids.pop_back()
