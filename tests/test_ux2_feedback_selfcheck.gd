extends Node

var passed := 0
var failed := 0
var game: Node
var build: BuildController
var camera: CameraRig
var cycle: GameCycle
var crew: CrewSystem
var flood: FloodSystem


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	game = preload("res://scenes/m2_sandbox.tscn").instantiate()
	game.launch_seed = 821
	game.show_navigation = true
	add_child(game)
	build = game._controller
	camera = game._camera
	cycle = game._cycle
	crew = game._crew
	flood = game._flood
	check(not build.definition_for(build.get_selected_id()).hide_from_build_bar, "visible default")
	var card: Dictionary = game._event_system.get_registry().get_card(&"salvage_satori_silent_warning")
	check(card.speaker_card_id == "satori", "visitor")
	check(card.illustration_key == "evt_bg_salvage_fog_lantern" and ResourceLoader.exists(game._hud.get_event_modal().get_illustration_path(card.illustration_key)), "lantern")
	_build()
	_ranges()
	_sounds()
	await _clock()
	_baton21b_feedback_ext()
	game.free()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed > 0))


func _key(code: Key) -> void:
	var input := InputEventKey.new()
	input.pressed = true
	input.keycode = code
	game._unhandled_input(input)


func _mouse(cell: Vector2i, pressed: bool, right := false, motion := false) -> void:
	var point := camera.world_to_screen(game._view.to_global(game._grid.cell_to_world_center(cell)))
	var receiver: Node = camera if right else build
	if motion:
		var move := InputEventMouseMotion.new()
		move.position = point
		move.button_mask = MOUSE_BUTTON_MASK_RIGHT if right else MOUSE_BUTTON_MASK_LEFT
		receiver._unhandled_input(move)
	else:
		var click := InputEventMouseButton.new()
		click.position = point
		click.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
		click.pressed = pressed
		receiver._unhandled_input(click)


func _build() -> void:
	var wallet: ScrapEconomy = game._economy
	var ops: M2DeckOps = game._ops
	var first: Vector2i = ops.get_expandable_cells().back()
	var last := first + Vector2i(2, 0)
	_mouse(first, true, true)
	_mouse(first, false, true)
	check(build.get_selected_id() == &"", "right cancel")
	build.set_mode(BuildController.BuildMode.REMOVE)
	_mouse(first, true, true)
	_mouse(first, false, true)
	check(build.get_mode() == BuildController.BuildMode.NONE, "exit demolition")
	build.set_mode(BuildController.BuildMode.EXPAND_DECK)
	var pan := camera.get_pan_offset()
	_mouse(first, true, true)
	_mouse(last, true, true, true)
	_mouse(last, false, true)
	check(camera.get_pan_offset() != pan and build.get_mode() == BuildController.BuildMode.EXPAND_DECK, "pan")
	_mouse(Vector2i(-8, -8), true)
	check(game.feedback.error.visible and not game.feedback.error.text.is_empty(), "illegal click")
	_mouse(first, false)
	wallet.add_scrap(200, &"test")
	var start := wallet.get_scrap()
	wallet.spend_scrap(start, &"test")
	_mouse(first, true)
	_mouse(last, true, false, true)
	_mouse(last, false)
	check(not ops.has_built_column(0, first.x) and game._undo_stack.is_empty() and wallet.get_scrap() == 0, "empty wallet")
	wallet.add_scrap(start, &"test")
	_mouse(first, true)
	check(not game.feedback.error.visible, "clear error")
	_mouse(last, true, false, true)
	check(ops.has_built_column(0, last.x) and game._undo_stack.get_count() == 3, "interpolated stroke")
	var paid := wallet.get_scrap()
	_mouse(first, true, false, true)
	_mouse(first, false)
	check(paid < start and wallet.get_scrap() == paid and game._undo_stack.get_count() == 3, "no double charge")
	for i in 3:
		check(build.request_undo(), "undo %d" % i)
	check(wallet.get_scrap() == start and not ops.has_built_column(0, first.x), "undo refund")


func _ranges() -> void:
	var overlay: Node = game._view.get_node("PowerOverlay/InfluenceOverlay")
	build.set_mode(BuildController.BuildMode.FURNITURE)
	for id: StringName in [&"pump_1x1", &"donation_box_1x1"]:
		build.select_block(id)
		var card: BlockDefinition = build.preview_card()
		var cell := Vector2i(-1, -1)
		for pos in flood.get_compartments()[0].cells:
			if build.get_preview_state(pos).state == BuildController.PreviewState.OK:
				cell = pos
				break
		check(cell.x >= 0, "valid " + id)
		if cell.x < 0:
			continue
		var expected: Array = []
		if card.is_power_source:
			var bounds := flood.power_bounds(cell, card)
			for x in range(bounds.position.x, bounds.end.x):
				for y in range(bounds.position.y, bounds.end.y):
					expected.append(Vector2i(x, y))
		else:
			expected = flood.get_compartment_at(cell).cells.duplicate()
		var cells: Dictionary = overlay.influence_cells(cell)
		check(not cells.is_empty() and cells.size() == expected.size() and cells.has_all(expected), "preview " + id)
		check(build.place_at(cell), "place " + id)
		build.cancel_tool()
		check(overlay.influence_cells(cell) == cells, "hover " + id)
		check(build.request_undo(), "restore")
		build.set_mode(BuildController.BuildMode.FURNITURE)


func _sounds() -> void:
	var barks: Node = game.feedback.barks
	check(barks.data.generic.repair.has(barks.choose(&"fictional", "repair")), "generic")
	barks.data.crew["fictional"] = {"repair": ["搞定"]}
	check(barks.choose(&"fictional", "repair") == "搞定", "injected")
	check(barks.say(&"fictional", "repair", game._player), "first")
	check(not barks.say(&"other", "bail", game._player), "global throttle")
	barks._process(3)
	check(not barks.line.visible and not barks.say(&"fictional", "repair", game._player), "actor throttle")
	check(barks.say(&"other", "bail", game._player), "other allowed")
	barks.reset()
	check(AudioManager.players.is_empty() and AudioManager.sounds.size() == 9, "silent")
	AudioManager.last_play.clear()
	for id in ["build_place", "build_demolish", "hazard_leak", "power_trip", "power_reset", "capsize_alarm", "event_open", "dawn_bell"]:
		var path: String = AudioManager.sounds[id].path
		check(FileAccess.file_exists(path) and load(path) is AudioStreamWAV, id)
		check(AudioManager.play(id) and not AudioManager.play(id), "throttle " + id)


func _clock() -> void:
	_key(KEY_F)
	check(game.night_speed_mult == 1 and not game.feedback.speed_button.visible, "day")
	# 第 16 棒：初始 4 列 0 同伴槽，扩建至 6 列开启首槽后再招募。
	game._ops.apply_expand_deck(0, 3)
	game._ops.apply_expand_deck(0, 8)
	check(crew.recruit_companion(&"marisa"), "recruit")
	cycle.force_next_phase()
	game.set_night_paused(true)
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.feedback.pause_button.visible and game.feedback.speed_button.visible and not game._hud.is_status_row_overflowing(), "night HUD")
	game.feedback.speed_button.pressed.emit()
	check(game.night_speed_mult == 2, "button speed")
	var menu: Node = game.session._navigation
	menu.show_menu()
	check(not game.night_paused and game.night_speed_mult == 1 and game.get_effective_sim_dt(1) == 0, "menu reset")
	var sound: Button = menu._actions.get_child(2)
	sound.pressed.emit()
	check(AudioManager.level == 4 and sound.text.contains("100%"), "menu volume")
	sound.pressed.emit()
	check(AudioManager.level == 0 and not AudioManager.play("event_open"), "mute")
	AudioManager.set_level(3)
	menu.close_overlay()
	var member := crew.get_companions()[0]
	var member_id := member.card_id
	var cell := member.cell
	check(game._hazards.spawn_at(FloodSystem.LEAK_KIND, cell), "leak")
	var hazard: Interactable = game._hazards.get_active_hazards()[0]
	var time := cycle.time_left
	var stance := crew.get_stance()
	_key(KEY_SPACE)
	_key(KEY_C)
	check(crew.get_stance() != stance and camera.is_processing() and not game._player.is_processing(), "tactical input")
	var water := flood.get_level_at(cell)
	var pos := member.world_pos
	game._process(0.3)
	cycle._process(0.3)
	game._hazards._process(0.3)
	check(game.night_paused and time == cycle.time_left and water == flood.get_level_at(cell), "freeze")
	check(pos == member.world_pos and hazard.get_progress() == 0, "crew freeze")
	_key(KEY_SPACE)
	cycle._process(0.25)
	game._process(0.25)
	check(flood.get_level_at(cell) > water and hazard.get_progress() > 0, "resume leak and repair")
	var normal := time - cycle.time_left
	time = cycle.time_left
	_key(KEY_F)
	cycle._process(0.25)
	check(is_equal_approx(normal, 0.25) and is_equal_approx(time - cycle.time_left, 2 * normal), "double")
	for i in 20:
		if game.feedback.repairs > 0:
			break
		game._process(0.2)
	check(game.feedback.repairs == 1 and crew.get_night_contribution(member.card_id).repairs_completed == 1, "crew repaired")
	var source: Vector2i = flood.get_sources().keys()[0]
	flood.trip_source(source)
	flood.hold_breaker_reset(source, 10)
	check(game.feedback.resets == 1, "power restored")
	var snapshot: Dictionary = game.export_state()
	game.feedback.repairs = 0
	game.night_speed_mult = 1
	check(game.import_state(snapshot) and game.feedback.repairs == 1 and game.feedback.resets == 1 and game.night_speed_mult == 2, "night snapshot")
	game.set_auto_day_events_enabled(true)
	_key(KEY_SPACE)
	cycle.advance(cycle.time_left)
	check(not game.night_paused and game.night_speed_mult == 1, "reset")
	check(game.feedback.banner.visible and game.feedback.mvp == member_id and game.feedback.banner.text.contains("修补清障 1"), "MVP")
	cycle.force_next_phase()
	check(game.is_event_modal_open() and game.feedback.banner.visible, "dawn event")
	check(not game.feedback.pause_button.visible and game.night_speed_mult == 1, "day restored")
	game.feedback._process(7)
	check(not game.feedback.banner.visible, "fade")
	game.free()
	game = preload("res://scenes/m2_sandbox.tscn").instantiate()
	game.launch_seed = 822
	add_child(game)
	game._cycle.day_index = 3
	game._cycle.force_next_phase()
	game._cycle.advance(game._cycle.time_left)
	var bonus := int(game.voyage.config.climax_rewards.no_damage_bonus_spirit_jade)
	check(game.feedback.bonus == bonus and game.feedback.banner.text.contains("无伤 · 奉纳玉 +%d" % bonus), "clean night jade")
	game.feedback.banner.pressed.emit()
	check(not game.feedback.banner.visible, "dismiss")

func _baton21b_feedback_ext() -> void:
	var gx: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	gx.launch_seed = 82121
	gx.artwork_gallery_path = OS.get_temp_dir().path_join("b21b_ux2_gal_%d.json" % OS.get_process_id())
	gx.set_auto_day_events_enabled(false)
	add_child(gx)
	gx._hud.refresh_command_bar()
	check(gx._hud.get("_command_bar") != null and not (gx._hud.get("_command_bar") as Control).visible, "command bar hidden in day")
	gx._cycle.force_next_phase()
	gx.feedback.refresh_controls()
	gx._hud.refresh_command_bar()
	var bar: Control = gx._hud.get("_command_bar") as Control
	var fbtn: Button = gx._hud.get("_command_focus_btn") as Button
	var pbtn: Button = gx._hud.get("_command_power_btn") as Button
	check(bar != null and bar.visible and fbtn != null and pbtn != null, "command bar visible in night with 2 buttons")
	check(fbtn.text.contains("重点抢险") and pbtn.text.contains("应急保电"), "command button labels")
	check(gx.feedback.pause_button.visible and gx.feedback.speed_button.visible, "pause speed remain visible")
	var wlabel: Label = gx._hud.get("_weather_warning_label") as Label
	check(wlabel.mouse_filter == Control.MOUSE_FILTER_IGNORE, "legacy warning banner ignores mouse")
	EventBus.weather_warning.emit("测试旧提示", &"test_card", 3.0)
	gx._hud._tick_weather_warning(1.5)
	var still_vis: bool = gx._hud.is_weather_warning_visible()
	gx._hud._tick_weather_warning(1.6)
	check(still_vis and not gx._hud.is_weather_warning_visible(), "legacy warning timer interface intact")
	gx.set_night_paused(true)
	check(gx.get_effective_sim_dt(1.0) == 0.0 and gx._hud.get_space_warning_panel().mouse_filter == Control.MOUSE_FILTER_IGNORE, "pause freezes sim_dt and space banner passes mouse")
	gx.set_night_paused(false)
	gx.free()
