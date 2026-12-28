extends Node
const Baseline = preload("res://tests/baseline_helper.gd")

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const SaveManager = preload("res://core/save_manager.gd")
const SEED: int = -9223372036854775807

var _passed := 0
var _failed := 0
var _path := OS.get_temp_dir().path_join("touhouark-m3-4b-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
var _debug_path := _path + ".debug"
var _artwork_gallery: String = ""


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var showcase_mode: String = AudioManager.artwork_showcase_mode
	AudioManager.set_artwork_showcase_mode("new_only", false)
	var g := _boot_title()
	var nav: CanvasLayer = g.session._navigation
	_check("title freezes before starting", nav.is_title() and not g.can_process())
	_check("missing file, continue disabled", g.session.formal_slot().error == ERR_FILE_NOT_FOUND and _button(nav, "ContinueVoyage").disabled)
	_check("title has not written a slot", not FileAccess.file_exists(_path) and not g.session.save_formal())
	_button(nav, "NewVoyage").pressed.emit()
	_button(nav, "NewStandard").pressed.emit()
	await get_tree().scene_changed
	g = get_tree().current_scene
	var first_seed: int = g.run_seed
	_check("standard launch and day one autosave", g.voyage.voyage_mode == "standard" and g.session.formal_slot().meta.day == 1)
	_check("launch goes straight to gameplay", g.can_process() and not g.session._navigation.is_title())
	g.session.return_to_title()
	nav = g.session._navigation
	var original := FileAccess.get_file_as_string(_path)
	_button(nav, "NewVoyage").pressed.emit()
	_button(nav, "NewEndless").pressed.emit()
	_check("new launch requires confirmation", _button(nav, "ConfirmNew") != null and FileAccess.get_file_as_string(_path) == original)
	_press_escape()
	_check("cancel returns to title without replacing slot", nav.is_title() and FileAccess.get_file_as_string(_path) == original)
	_button(nav, "NewEndless").pressed.emit()
	_button(nav, "ConfirmNew").pressed.emit()
	await get_tree().scene_changed
	g = get_tree().current_scene
	_check("second launch generates a different seed", g.run_seed != first_seed)
	_check("endless has its own starting entry", g.voyage.voyage_mode == "endless" and g.session.formal_slot().meta.voyage_mode == "endless")
	g.debug_mode_switch()
	g.debug_panel.show()
	g.debug_panel.refresh_catalogs()
	await get_tree().process_frame
	await get_tree().process_frame
	var scroll: ScrollContainer = g.debug_panel.find_children("*", "ScrollContainer", true, false)[0]
	_check("F1 rows fit without horizontal scrolling", not scroll.get_h_scroll_bar().visible and g.debug_panel._voyage_info.text.contains(str(g.run_seed)))
	g.debug_panel._seed_input.text = str(SEED)
	g.debug_panel._seed_input.text_submitted.emit(str(SEED))
	_button(g.session._navigation, "ConfirmNew").pressed.emit()
	await get_tree().scene_changed
	g = get_tree().current_scene
	var opening := _opening(g)
	_check("specified seed is exact across both domains", g.run_seed == SEED and g._weather.get_run_seed() == SEED and g._event_system.get_run_seed() == SEED)
	_check("salvage sample drew a card", opening[2] != &"")
	g.session.restart_with_seed(SEED)
	_button(g.session._navigation, "ConfirmNew").pressed.emit()
	await get_tree().scene_changed
	g = get_tree().current_scene
	_check("same seed reproduces ship, forecast and salvage", _opening(g) == opening)
	_check("64-bit seed retained on disk", g.session.formal_slot().meta.run_seed == str(SEED))
	_probe_menu_and_dawn(g)
	_probe_round_trip(g)
	g.free()
	g = _boot_title()
	_check("cold title loads day ten into a different scene instance", _resume_via_title(g) and g.run_seed == SEED and g._crew.is_onboard(&"sanae"))
	_probe_invalid_slots(g)
	g.free()
	_probe_baton21b_compound_save()
	for path: String in [_path, _debug_path, _artwork_gallery, _artwork_gallery + ".bak", _artwork_gallery + ".tmp"]:
		if path != "" and FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	AudioManager.set_artwork_showcase_mode(showcase_mode, false)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))


func _boot_title() -> Node:
	var sandbox := SANDBOX.instantiate()
	sandbox.formal_save_path = _path
	if _artwork_gallery == "":
		_artwork_gallery = _isolated_artwork_gallery_path()
	sandbox.artwork_gallery_path = _artwork_gallery
	sandbox.show_navigation = true
	get_tree().root.add_child(sandbox)
	get_tree().current_scene = sandbox
	return sandbox


## 第 8 棒：隔离图鉴路径并预填全部名作 ID，避免本测试打捞结算写入 user:// 图鉴或触发奇观交接锁。
func _isolated_artwork_gallery_path() -> String:
	var path: String = OS.get_temp_dir().path_join("touhouark-formal-save-gallery-%d.json" % OS.get_process_id())
	var ids: Array = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/artworks/artwork_cards.json"))
	if parsed is Dictionary:
		for card_var: Variant in (parsed as Dictionary).get("cards", []) as Array:
			if card_var is Dictionary:
				ids.append(str((card_var as Dictionary).get("id", "")))
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"version": 1, "unlocked_ids": ids}))
		file.close()
	return path


func _opening(g: Node) -> Array:
	var card: Dictionary = g.trigger_salvage_event()
	_resolve(g)
	return [g._grid.serialize(), g._weather.get_forecast_card_id(), card.get("id", &"")]


func _probe_menu_and_dawn(g: Node) -> void:
	var c: GameCycle = g._cycle
	var nav: CanvasLayer = g.session._navigation
	var ctl: BuildController = g._controller
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	g.debug_panel.show()
	g.debug_panel.toggle_tool(g.debug_panel.Tool.WATER)
	_press_escape()
	_check("Esc first exits F1 point selection", g.debug_panel.tool == g.debug_panel.Tool.NONE and ctl.get_mode() == BuildController.BuildMode.FURNITURE and g.can_process())
	_press_escape()
	_check("Esc then cancels build tools", ctl.get_mode() == BuildController.BuildMode.NONE and g.can_process())
	_press_escape()
	_check("Esc opens and pauses in system menu", not g.can_process() and not _button(nav, "SaveVoyage").disabled)
	_press_escape()
	_check("Esc closes and resumes the system menu", g.can_process())
	c.force_next_phase()
	_press_escape()
	var save := _button(nav, "SaveVoyage")
	var load_button := _button(nav, "LoadVoyage")
	_check("night menu labels both actions as day-only", save.disabled and load_button.disabled and save.text.contains("仅白昼可用") and load_button.text.contains("仅白昼可用"))
	_check("night APIs reject save and load", not g.session.save_formal() and not g.session.load_formal())
	_check("night rejection keeps day one on disk", g.session.formal_slot().meta.day == 1)
	_press_escape()
	c.advance(c.time_left)
	c.force_next_phase()
	var slot: Dictionary = g.session.formal_slot()
	_check("dawn writes day two with its pending event", slot.meta.day == 2 and slot.state.events.modal_open and g.is_event_modal_open())
	var event_id: StringName = g._event_system.get_active_card().id
	_resolve(g)
	_check("read restores the pending dawn decision", g.session.load_formal() and g._event_system.get_active_card().id == event_id)
	_resolve(g)
	_check("restored dawn choice can be resolved", not g.is_event_modal_open() and c.day_index == 2)


func _probe_round_trip(g: Node) -> void:
	var c: GameCycle = g._cycle
	var crew: CrewSystem = g._crew
	var econ: ScrapEconomy = g._economy
	var ctl: BuildController = g._controller
	var rules: Dictionary = g.voyage.config.sinking
	_check("default capsize parameters loaded", rules.flood_capsize_threshold == 0.75 and rules.flood_capsize_decay_rate == 1.0 and rules.flood_capsize_duration_sec == 10.0)
	_check("75 percent exactly advances the timer", not g.voyage.tick(0.75, 2.0) and g.voyage.capsize_timer == 2.0)
	_check("under threshold decays at one second per second", not g.voyage.tick(0.749, 1.0) and g.voyage.capsize_timer == 1.0)
	g.voyage.capsize_timer = 0.0
	var config: Dictionary = g._load_config()
	_check("default prayer reward is configured", config.day_actions.prayer_spirit_jade == 1)
	config.day_actions.prayer_spirit_jade = 3
	g._load_day_actions_config(config)
	g.refill_ap()
	var jade: int = econ.get_spirit_jade()
	var prayer_button: Button = g._hud.get_day_actions().get_prayer_button()
	_check("alternate prayer reward shows in button and tooltip", prayer_button.text.contains("+3 玉") and prayer_button.tooltip_text.contains("3 奉纳玉"))
	_check("alternate prayer reward applied exactly once", g.perform_day_prayer() and not g.perform_day_prayer() and econ.get_spirit_jade() == jade + 3)
	g._load_day_actions_config(g._load_config())
	g.set_auto_day_events_enabled(false)
	g.debug_final_day()
	_check("debug jump keeps the previous dawn slot", g.session.formal_slot().meta.day == 2)
	econ.add_scrap(300, ScrapEconomy.REASON_EVENT)
	econ.add_spirit_jade(15)
	var cell := Vector2i(4, 8)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"reimu_yinyang_altar_1x1")
	_check("place signature and evolve captain", ctl.place_at(cell) and crew.get_captain_card().get("form_id", "") != "")
	crew.unlock_all_slots()
	_check("thirty-five available cards and three recruited companions", crew.get_registry().get_all_cards().size() == Baseline.count("crews")
		and crew.recruit_companion(&"marisa") and crew.recruit_companion(&"sanae") and crew.recruit_companion(&"nitori"))
	c.force_next_phase()
	c.advance(c.time_left)
	_check("final night victory preserves the previous slot", g.voyage.run_state == "victory" and g.session.formal_slot().meta.day == 2)
	g.voyage_ui.resume.pressed.emit()
	var slot: Dictionary = g.session.formal_slot()
	_check("victory continuation autosaves day ten", slot.error == OK and slot.meta.day == 10 and slot.meta.voyage_mode == "endless")
	_check("dawn meta includes all onboard and timestamp", slot.meta.crew_count == 4 and slot.meta.saved_at_unix > 0 and slot.meta.run_seed == str(SEED))
	_check("F1 save writes only its injected path", g.debug_panel.save_snapshot(_debug_path) and g.session.formal_slot().meta.day == 10)
	var debug_bytes := FileAccess.get_file_as_string(_debug_path)
	econ.add_spirit_jade(4)
	var manual_jade: int = econ.get_spirit_jade()
	_press_escape()
	_button(g.session._navigation, "SaveVoyage").pressed.emit()
	_press_escape()
	_check("manual menu save captures newest balance and leaves F1 unchanged",
		g.session.formal_slot().state.ship.economy == _normalized(g._economy.export_snapshot())
		and FileAccess.get_file_as_string(_debug_path) == debug_bytes)
	_check("F1 restore leaves the formal save untouched", g.debug_panel.load_snapshot(_debug_path) and econ.get_spirit_jade() == manual_jade - 4)
	var expected: Dictionary = g.session.formal_slot().state
	_check("load restores the manual balance", g.session.load_formal() and econ.get_spirit_jade() == manual_jade)
	_check("formal restore retains ship, evolved captain and roster",
		_normalized(g.export_state().ship.grid) == expected.ship.grid and crew.get_captain_card().get("form_id", "") != ""
		and crew.is_onboard(&"marisa") and crew.is_onboard(&"sanae") and crew.is_onboard(&"nitori"))
	_check("formal restore retains seed and RNG streams", g.run_seed == SEED and _normalized(g.export_state().weather) == expected.weather
		and g.export_state().hazards.rng == expected.hazards.rng and _normalized(g.export_state().events) == expected.events)
	_check("formal restore retains victory and endless day ten", c.day_index == 10 and g.voyage.has_won_standard and g.voyage.voyage_mode == "endless")
	_check("title can resume the last voyage", _resume_via_title(g))
	c.force_next_phase()
	g.set_night_paused(true)
	var disk_before_sink := FileAccess.get_file_as_string(_path)
	g._hazards.apply_flood_damage(g._hazards.get_hull())
	_check("sinking unconditionally preserves formal bytes", g.voyage.run_state == "game_over" and FileAccess.get_file_as_string(_path) == disk_before_sink)
	_check("retry action is available for the saved day", g.voyage_ui.retry.visible and not g.can_process())
	g.voyage_ui.retry.pressed.emit()
	_check("retry restores white day and simulation", g.voyage.run_state == "running" and c.phase == GameCycle.Phase.DAY and c.is_running
		and not g.night_paused and g.can_process() and not g._flood.voyage_frozen and not g._hazards.voyage_frozen
		and not g._event_system.voyage_frozen and not g.voyage_ui.curtain.visible and econ.get_spirit_jade() == manual_jade)


func _probe_invalid_slots(g: Node) -> void:
	var original := FileAccess.get_file_as_string(_path)
	var temp := "%s.tmp.%d" % [_path, OS.get_process_id()]
	_check("simulate replacement failure", DirAccess.make_dir_absolute(temp) == OK)
	_check("failed save keeps previous bytes", not g.session.save_formal() and FileAccess.get_file_as_string(_path) == original)
	DirAccess.remove_absolute(temp)
	for bad: String in ["", "{garbage", "{}", "[]", "{\"schema_version\":1,\"meta\":{}}"]:
		FileAccess.open(_path, FileAccess.WRITE).store_string(bad)
		_check("reject invalid JSON " + bad, g.session.formal_slot().error == ERR_FILE_CORRUPT and not g.session.load_formal())
	FileAccess.open(_path, FileAccess.WRITE).store_buffer(PackedByteArray([255, 254, 0, 127]))
	_check("reject invalid UTF-8 bytes quietly", g.session.formal_slot().error == ERR_FILE_CORRUPT)
	var envelope: Dictionary = JSON.parse_string(original)
	var payload: Dictionary = JSON.parse_string(envelope.payload)
	payload.erase("player")
	envelope.payload = SaveManager._ascii_json(JSON.stringify(payload))
	envelope.sha256 = envelope.payload.sha256_text()
	FileAccess.open(_path, FileAccess.WRITE).store_string(JSON.stringify(envelope))
	_check("reject incomplete payload even with valid checksum", g.session.formal_slot().error == ERR_FILE_CORRUPT)
	g.session.return_to_title()
	_check("title disables damaged slot and explains why", _button(g.session._navigation, "ContinueVoyage").disabled and g.session._navigation._status.text.contains("损坏"))
	g.session._navigation.close_overlay()
	DirAccess.remove_absolute(_path)
	g._hazards.apply_flood_damage(g._hazards.get_hull())
	_check("no retry button without a slot", not g.voyage_ui.retry.visible and not g.session.retry_day())
	g.voyage_ui.title_button.pressed.emit()
	_check("result can return to title", g.session._navigation.is_title())


func _resume_via_title(g: Node) -> bool:
	g.session.return_to_title()
	var nav: CanvasLayer = g.session._navigation
	var resume := _button(nav, "ContinueVoyage")
	if resume.disabled or not nav._details.text.contains("第 10 天 · 无尽漂流 · 在船 4 人"):
		return false
	resume.pressed.emit()
	return g.can_process() and g._cycle.day_index == 10


func _resolve(g: Node) -> void:
	for option: Dictionary in g._event_system.get_active_card().get("options", []):
		if option.unlocked:
			g._event_system.resolve_option(option.id)
			return


func _press_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	get_viewport().push_input(event)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event)


func _button(nav: CanvasLayer, name_pattern: String) -> Button:
	return nav.find_child(name_pattern, true, false) as Button


func _normalized(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _probe_baton21b_compound_save() -> void:
	var p1 := OS.get_temp_dir().path_join("b21b_fs1_%d.json" % OS.get_process_id())
	var p2 := OS.get_temp_dir().path_join("b21b_fs2_%d.json" % OS.get_process_id())
	var g1: Node = SANDBOX.instantiate()
	g1.launch_seed = 77011
	g1.formal_save_path = p1
	g1.artwork_gallery_path = p1 + ".gal"
	g1.set_auto_day_events_enabled(false)
	add_child(g1)
	g1._cycle.day_index = 12
	g1.voyage.voyage_mode = "endless"
	g1.voyage.has_won_standard = true
	g1._sync_voyage()
	g1._weather.draw_forecast(12)
	g1._weather.override_forecast_pair(&"thunderstorm", &"rogue_wave")
	var save_ok: bool = g1.session.save_formal()
	var slot: Dictionary = g1.session.formal_slot()
	_check("21b formal day save writes compound forecast", save_ok and slot.get("error", FAILED) == OK)
	var g2: Node = SANDBOX.instantiate()
	g2.launch_seed = 77012
	g2.formal_save_path = p2
	g2.artwork_gallery_path = p2 + ".gal"
	g2.set_auto_day_events_enabled(false)
	add_child(g2)
	var state_in: Dictionary = slot.get("state", {})
	_check("21b compound formal slot imports into second scene", g2.import_state(state_in))
	_check("21b formal day save roundtrip keeps main and secondary weather IDs", g2._weather.get_forecast_card_id() == &"thunderstorm" and g2._weather.get_forecast_secondary_id() == &"rogue_wave" and g2._weather.get_forecast_card_ids().size() == 2)
	g1._cycle.force_next_phase()
	var hz_before: int = g1._hazards.get_active_count()
	var live_snap: Dictionary = JSON.parse_string(JSON.stringify(g1.export_state()))
	_check("21b formal night save remains forbidden", not g1.session.can_manage_formal_save() and not g1.session.save_formal())
	_check("21b night in-memory snapshot import allowed", g2.import_state(live_snap) and g2._hazards.get_active_count() == hz_before)
	for pth: String in [p1, p2, p1 + ".gal", p2 + ".gal", p1 + ".bak", p2 + ".bak"]:
		for suffix: String in ["", ".tmp"]:
			if FileAccess.file_exists(pth + suffix):
				DirAccess.remove_absolute(pth + suffix)
	g1.free()
	g2.free()
