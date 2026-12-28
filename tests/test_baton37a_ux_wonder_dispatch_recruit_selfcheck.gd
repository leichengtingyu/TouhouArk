extends Node

const PRICING = preload("res://core/recruitment_pricing.gd")
const SCENE = preload("res://scenes/m2_sandbox.tscn")
var failures: int = 0
var game: Node


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void: get_tree().quit(2))
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)


func _run() -> void:
	game = SCENE.instantiate()
	game.set_auto_day_events_enabled(false)
	game.artwork_gallery_path = "user://_test_isolated/b37a_gallery.json"
	game.guest_chronicle_path = "user://_test_isolated/b37a_guests.json"
	add_child(game)
	await get_tree().process_frame
	_test_visuals()
	_test_artwork()
	_test_dispatch()
	_test_recruit()
	game.queue_free()
	await get_tree().process_frame
	print("=== BATON 37A SUMMARY: failed=%d ===" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _test_visuals() -> void:
	var overlay: WeatherAtmosphereOverlay = game._weather_atmosphere_overlay
	var camera: CameraRig = game._camera
	var original_zoom: Vector2 = camera.zoom
	var original_position: Vector2 = camera.position
	var original_grid: GridModel = overlay._grid
	var fog_node: ColorRect = overlay.get_node("FogCurtain")
	var full: bool = true
	for columns: int in [6, 42]:
		overlay._grid = GridModel.new(columns, original_grid.height, original_grid.cell_size)
		for zoom: float in [0.65, 1.0, 1.5]:
			for x: float in [-640.0, float(columns * 64) + 640.0]:
				camera.zoom = Vector2.ONE * zoom
				camera.position = Vector2(x, 240.0)
				camera.force_update_scroll()
				overlay.set_weather_state(true, 0.8, 0.7)
				var rect: Rect2 = overlay.get_global_transform_with_canvas() * Rect2(fog_node.position, fog_node.size)
				full = full and rect.encloses(overlay.get_viewport_rect()) and overlay.is_fog_visible()
	check("fog covers viewport at all tested zooms and offsets", full and is_equal_approx(overlay.get_tide_intensity(), 0.7))
	overlay._grid = original_grid
	camera.zoom = original_zoom
	camera.position = original_position
	camera.force_update_scroll()
	overlay.clear_all()
	var layers: Array[int] = []
	for id: StringName in [&"remote_power_interlock_1x1", &"fortress_salvage_crane_1x2", &"gap_portal_1x1"]:
		var definition: BlockDefinition = game._controller.definition_for(id)
		var occ := GridModel.Occupant.new()
		occ.block_type = id
		occ.size = definition.size
		var visual := BlockVisual.new()
		add_child(visual)
		visual.setup(occ, definition, 64)
		layers.append(visual._rect.z_index)
		if visual.ornament != null:
			check("ornament agrees with whitebox " + String(id), visual.ornament.z_index == layers[-1])
		visual.queue_free()
	var breaker: BlockDefinition = game._controller.definition_for(&"donation_box_1x1")
	var wall_gear: BlockDefinition = game._controller.definition_for(&"wall_gear_1x1")
	check("base breaker and legacy wall gear use the inner layer", Z_LAYER.facility(breaker) == layers[0] and Z_LAYER.facility(wall_gear) == layers[0])
	check("wall facility < salvage crane < portal < leak < crew", Z_LAYER.BULKHEAD_V < layers[0] and layers[0] < layers[1] and layers[1] < layers[2] and layers[2] < Z_LAYER.LEAK_DECAL and Z_LAYER.LEAK_DECAL < Z_LAYER.CREW)


func _test_artwork() -> void:
	var art: ArtworkSystem = game.get_artwork_system()
	var modal: ArtworkModal = game.get_artwork_modal()
	var previous: String = AudioManager.artwork_showcase_mode
	check("default is all", previous == "all")
	DirAccess.make_dir_recursive_absolute("user://_test_isolated")
	var path: String = "user://_test_isolated/b37a_settings.cfg"
	for mode: String in ["all", "new_only", "off"]:
		AudioManager.set_artwork_showcase_mode(mode, false)
		check("settings save " + mode, AudioManager.save_settings(path) == OK)
		AudioManager.set_artwork_showcase_mode("all" if mode != "all" else "off", false)
		check("settings load " + mode, AudioManager.load_settings(path, false) == OK and AudioManager.artwork_showcase_mode == mode)
		for first: bool in [true, false]:
			var seed_value: int = 1234 if mode == "all" else (2345 if mode == "new_only" else 3456)
			art.import_state({}, seed_value)
			art.add_salvage_pity(100)
			var hit: Dictionary = art.resolve_salvage(1)
			var show: bool = mode == "all" or (mode == "new_only" and bool(hit.get("first_global", false)))
			game._deferred_present_wonder()
			check("salvage presentation %s / %s" % [mode, first], not hit.is_empty() and modal.is_open() == show and first == bool(hit.get("first_global", false)))
			modal.close_all()
	AudioManager.set_artwork_showcase_mode("all", false)
	var event: EventSystem = game.get_event_system()
	var ids: Array[StringName] = game.get_artwork_registry().get_enabled_ids()
	event.trigger_card(&"milestone_recruit_chen", game.build_event_context())
	art.acquired.emit(ids[0], false)
	art.acquired.emit(ids[1], true)
	check("two queued artworks respect current event", event.is_modal_open() and not modal.is_open() and game._artwork_presentations.size() == 2)
	event.close_modal_without_option()
	game._deferred_present_wonder()
	check("first queued artwork opens first", modal.get_wonder_artwork_id() == ids[0])
	modal.close_all()
	game._deferred_present_wonder()
	check("second queued artwork waits for acknowledgement", modal.get_wonder_artwork_id() == ids[1])
	modal.close_all()
	AudioManager.set_artwork_showcase_mode(previous, false)


func _test_dispatch() -> void:
	var crew: CrewSystem = game._crew
	var event: EventSystem = game.get_event_system()
	crew.unlock_all_slots()
	check("recruit Reisen for investigation", crew.is_onboard(&"reisen") or crew.recruit_companion(&"reisen"))
	var seen: Dictionary = {}
	var all_valid: bool = true
	for day: int in range(1, 9):
		game._cycle.day_index = day
		event.on_day_started(day)
		game._dispatch.begin_day(day)
		var result: Dictionary = game._dispatch.try_dispatch(&"reisen", CrewDispatchSystem.STATION_INVESTIGATION)
		var card: Dictionary = event.get_active_card()
		if bool(result.get("opened_event", false)):
			var id: String = str(result.get("event_id", ""))
			all_valid = all_valid and not seen.has(id)
			seen[id] = true
			if bool(card.get("is_duo_dispatch", false)):
				for member: Variant in card.get("dispatch_crew_ids", []):
					all_valid = all_valid and crew.is_onboard(StringName(str(member)))
			var options: Array = card.get("options", [])
			if not options.is_empty():
				all_valid = event.resolve_option(StringName(str(options[0].get("id", "")))) and all_valid
		else:
			all_valid = false
	check("eight dispatches use distinct eligible stories", all_valid and seen.size() == 8)
	var saved: Dictionary = event.export_state()
	event.import_state(saved)
	check("dispatch history round trip", event.export_state().get("dispatch_seen", {}) == saved.get("dispatch_seen", {}) and event.export_state().get("dispatch_recent", []) == saved.get("dispatch_recent", []))


func _test_recruit() -> void:
	var event: EventSystem = game.get_event_system()
	var card: Dictionary = event.get_registry().get_card(&"milestone_recruit_chen")
	var base: Dictionary = card.get("options", [])[0]
	var original: Vector2i = PRICING.cost(base)
	for person: int in range(2, 9):
		var option: Dictionary = base.duplicate(true)
		PRICING.apply(option, person - 1)
		var price: Vector2i = PRICING.cost(option)
		check("recruit quote for person %d" % person, price == original + PRICING.surcharge(person - 1) and (price == original if person <= 3 else price.x > original.x and price.y > original.y))
		if person >= 4:
			var context: Dictionary = game.build_event_context()
			var economy: ScrapEconomy = game._economy
			if economy.get_scrap() > 0:
				economy.spend_scrap(economy.get_scrap(), ScrapEconomy.REASON_EVENT)
			check("insufficient resources rejected %d" % person, not event.evaluate_conditions(option.get("conditions", []), context))

	var crew: CrewSystem = game._crew
	if crew.get_onboard_crew_count() < 3:
		crew.recruit_companion(&"cirno")
	var economy: ScrapEconomy = game._economy
	var context: Dictionary = game.build_event_context()
	game._cycle.day_index = 9
	context["day"] = 9
	context["deck_cells"] = 100
	event.on_day_started(9)
	var status: Dictionary = event.get_dockside_status(context)
	var ids: Array = status.get("candidate_ids", [])
	check("dockside has real candidate and price", not ids.is_empty() and not str(status.get("recruitment_quotes", "")).is_empty())
	if ids.is_empty():
		return
	var candidate_id := StringName(str(ids[0]))
	var candidate: Dictionary = event.get_registry().get_card(candidate_id)
	var recruitment: Dictionary = {}
	for option: Dictionary in candidate.get("options", []):
		if PRICING.is_recruitment(option):
			recruitment = option.duplicate(true)
			break
	PRICING.apply(recruitment, crew.get_onboard_crew_count())
	var price: Vector2i = PRICING.cost(recruitment)
	var option_id := StringName(str(recruitment.get("id", "")))
	if economy.get_spirit_jade() < price.y:
		economy.add_spirit_jade(price.y - economy.get_spirit_jade())
	economy.add_scrap(price.x - 1, ScrapEconomy.REASON_EVENT)
	context = game.build_event_context()
	context["day"] = 9
	var opened: Dictionary = event.open_dockside_candidate(candidate_id, context)
	var scrap_before: int = economy.get_scrap()
	check("dockside blocks one scrap short without deduction", not opened.is_empty() and not event.resolve_option(option_id, context) and economy.get_scrap() == scrap_before)
	event.close_modal_without_option()
	economy.add_scrap(1, ScrapEconomy.REASON_EVENT)
	economy.spend_spirit_jade(economy.get_spirit_jade() - price.y + 1)
	context = game.build_event_context()
	context["day"] = 9
	opened = event.open_dockside_candidate(candidate_id, context)
	var jade_before: int = economy.get_spirit_jade()
	check("dockside blocks one jade short without deduction", not opened.is_empty() and not event.resolve_option(option_id, context) and economy.get_spirit_jade() == jade_before and economy.get_scrap() == price.x)
	event.close_modal_without_option()
	economy.add_spirit_jade(1)
	context = game.build_event_context()
	context["day"] = 9
	opened = event.open_dockside_candidate(candidate_id, context)
	var shown: Dictionary = {}
	for option: Dictionary in opened.get("options", []):
		if StringName(str(option.get("id", ""))) == option_id:
			shown = option
	var before: Vector2i = Vector2i(economy.get_scrap(), economy.get_spirit_jade())
	var onboard_before: int = crew.get_onboard_crew_count()
	var settled: bool = event.resolve_option(option_id, context)
	print("RECRUIT_PROBE quote=", price, " shown=", PRICING.cost(shown), " paid=", before - Vector2i(economy.get_scrap(), economy.get_spirit_jade()), " settled=", settled, " onboard=", crew.get_onboard_crew_count(), " prior=", onboard_before)
	check("dockside quoted price equals exact deduction and one recruit", PRICING.cost(shown) == price and settled and before - Vector2i(economy.get_scrap(), economy.get_spirit_jade()) == price and crew.get_onboard_crew_count() == onboard_before + 1)
