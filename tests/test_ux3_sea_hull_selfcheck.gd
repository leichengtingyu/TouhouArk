extends Node

const GAME := preload("res://scenes/m2_sandbox.tscn")
var passed := 0
var failed := 0
var game: Node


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
	game = GAME.instantiate()
	game.launch_seed = 1234
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	_geometry()
	_draft()
	_weather()
	await _report()
	get_window().size = Vector2i(1680, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	var bounds := get_viewport().get_visible_rect()
	check(bounds.size.x > 1280, "expand wide")
	for rect: ColorRect in [game.sea.back, game.sea.front]:
		var covered := rect.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, rect.size)
		check(covered.grow(0.1).encloses(bounds), "full canvas")
	game.free()
	_injected()
	game.free()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


func _anchors(first: int, last: int, label: String) -> void:
	var grid: GridModel = game._grid
	var floor_row: int = game._ops.get_decks()[0].floor_row
	var left := Vector2i(first-1, floor_row-1)
	var right := Vector2i(last+1, floor_row-1)
	check(grid.get_cell_type(left) == GridModel.CellType.WINDOW and grid.get_cell_type(right) == GridModel.CellType.WINDOW, label + " windows")
	check(game.hull.stern == Vector2(left.x, floor_row+1) * grid.cell_size, label + " stern")
	check(game.hull.bow == Vector2(right.x+1, floor_row+1) * grid.cell_size, label + " bow")


func _geometry() -> void:
	_anchors(4, 7, "initial")
	var view: GridView = game._view
	check(game.hull.bow_texture != null and game.hull.stern_texture != null and game.hull.visible, "registered bow and stern textures")
	check(game.sea.back.z_index < game.hull.z_index and game.hull.z_index == Z_LAYER.HULL_BACK and game.sea.front.z_index > 0, "depth order")
	check(view._art_backdrop.self_modulate.a == 0 and game.sea.visible, "static art suppressed")
	view.set_art_whitebox_mode(true)
	check(not game.sea.visible and not game.hull.visible, "F3 off")
	view.set_art_whitebox_mode(false)
	check(game.sea.visible and game.hull.visible, "F3 on")
	var saved: Dictionary = game.export_state()
	var build: BuildController = game._controller
	game._economy.add_scrap(5000, ScrapEconomy.REASON_EVENT)
	build.set_mode(BuildController.BuildMode.EXPAND_DECK)
	var expanded := true
	for x in range(3, 0, -1):
		expanded = build._try_expand_deck(Vector2i(x, 8)) and expanded
	for x in range(8, 31):
		expanded = build._try_expand_deck(Vector2i(x, 8)) and expanded
		if x == 18:
			_anchors(1, x, "extended")
	check(expanded and game._ops.physics.width == 30, "max span")
	_anchors(1, 30, "full")
	var camera: CameraRig = game._camera
	camera.snap_to_target()
	var safe := camera.compute_safe_viewport_rect()
	check(camera.world_to_screen(game.hull.stern - Vector2(game.hull.REACH,0)).x >= safe.position.x - 0.1, "stern in frame")
	check(camera.world_to_screen(game.hull.bow + Vector2(game.hull.REACH,0)).x <= safe.end.x + 0.1, "bow in frame")
	check(build._try_remove_m2(Vector2i(30, 8)), "remove tip")
	_anchors(1, 29, "removed")
	check(build.request_undo(), "undo")
	_anchors(1, 30, "undo")
	check(game.import_state(saved), "load short ship")
	_anchors(4, 7, "loaded")
	var ops: M2DeckOps = game._ops
	var built := true
	for x in range(6, 12):
		built = ops.apply_build_upper_deck(1, x) and built
	built = ops.apply_build_ladder(Vector2i(6,7)) and built
	EventBus.grid_changed.emit()
	check(built and game.hull.bow == Vector2(12,9) * game._grid.cell_size, "overhanging upper deck")
	check(game.hull.keel_span == Vector2(4,8) * game._grid.cell_size, "joins narrower keel")
	check(game.import_state(saved), "restore after overhang")


func _front() -> Vector4:
	return game.sea.front.material.get_shader_parameter("front_wave")


func _draft() -> void:
	var sea: Node = game.sea
	var rules: Dictionary = sea.rules
	check(rules.version == 1 and rules.layers.size() == 4, "config")
	var invalid := rules.duplicate(true)
	invalid.layers[0].wavelength = 0
	check(not sea.valid_rules(invalid), "reject zero wavelength")
	invalid = rules.duplicate(true)
	invalid.palettes.day.foam = "bad-color"
	check(not sea.valid_rules(invalid), "reject malformed palette")
	var base := _front().y
	var far: Vector4 = sea.back.material.get_shader_parameter("far_wave")
	check(game._ops.physics.tier.id == "normal" and sea.lift == 0.0, "dry hull")
	check(base - sea.scenery.keel >= 0.0 and base - sea.scenery.keel <= CabinEdgesView.KEEL_HEIGHT,
		"dry front waterline laps keel top")
	var last := 0.0
	for level in [20.0, 40.0, 70.0, 96.0]:
		game._flood.set_level_at(Vector2i(4,8), level)
		var target: float = float(game._ops.physics.get_max_sink_px()) * level / 100.0
		sea._process(0.1)
		check(sea.lift > last and sea.lift < target, "interpolated hull descent %s" % level)
		sea._process(20)
		check(is_equal_approx(game._view.global_position.y, target) and is_equal_approx(game._player.get_parent().position.y, target), "ship and crew descend together")
		check(is_equal_approx(_front().y, base), "sea stays fixed in world space")
		check(sea.back.material.get_shader_parameter("far_wave").y == far.y, "back stays fixed")
		check(sea.glass.material.get_shader_parameter("front_wave") == _front(), "glass sees the same exterior surface")
		last = target
	game._flood.drain_all()
	sea._process(20)
	check(sea.lift < 0.001 and is_equal_approx(_front().y, base), "drained")


func _tone() -> Color:
	return game.sea.back.material.get_shader_parameter("zenith")


func _weather() -> void:
	var sea: Node = game.sea
	var weather: WeatherSystem = game._weather
	var cycle: GameCycle = game._cycle
	var cfg: Dictionary = sea.rules
	weather.override_forecast(&"calm_swell")
	sea._process(20)
	var calm := _front().w
	check(_tone().is_equal_approx(Color.html(cfg.palettes.day.zenith)), "day")
	weather.override_forecast(&"rogue_wave")
	sea._process(0.1)
	var partial := _front().w
	sea._process(20)
	check(calm < partial and partial < _front().w and sea.speed > cfg.default_motion.speed, "forecast builds")
	cycle.force_next_phase()
	weather.override_forecast(&"calm_swell")
	sea._process(0.1)
	var night := Color.html(cfg.palettes.night.zenith)
	check(_tone() != night and _tone() != Color.html(cfg.palettes.day.zenith), "dusk")
	sea._process(20)
	check(_tone().is_equal_approx(night) and _front().w > calm, "active beats forecast")
	var phase: Vector4 = sea.front.material.get_shader_parameter("phase")
	game.set_night_paused(true)
	sea._process(0.5)
	check(sea.front.material.get_shader_parameter("phase") == phase, "pause")
	game.set_night_paused(false)
	game.feedback.toggle(KEY_F)
	sea._process(0.125)
	var layer: Dictionary = cfg.layers.back()
	var expected := fposmod(phase.w + 0.25 * sea.speed * layer.speed / layer.wavelength, 1.0)
	check(is_equal_approx(sea.front.material.get_shader_parameter("phase").w, expected), "2x")
	game.feedback.toggle(KEY_F)
	weather.override_forecast(&"thunderstorm")
	weather.activate_night(cycle.day_index)
	sea._process(20)
	check(_tone().is_equal_approx(Color.html(cfg.palettes.tempest.zenith)) and _front().w > calm, "storm")
	cycle.day_index = game.voyage.target()
	sea._process(20)
	check(_tone().is_equal_approx(Color.html(cfg.palettes.finale.zenith)), "finale precedence")
	cycle.day_index = 1


func _report() -> void:
	var panel: Control = game.debug_panel
	var hud: SandboxHud = game._hud
	var report: Button = game.feedback.banner
	game._cycle.advance(game._cycle.time_left)
	panel.show()
	await get_tree().process_frame
	await get_tree().process_frame
	var vp := get_viewport().get_visible_rect()
	check(vp.size == Vector2(1280,720) and hud.is_alert_visible() and report.visible, "simultaneous dawn")
	var initial := report.position.y
	for i in 2:
		if i == 1:
			hud.set_dawn_flood_summary(false, 0, false, true, "船员贡献\n测试附加行")
			await get_tree().process_frame
			await get_tree().process_frame
			check(report.position.y > initial, "follows height")
		var alert := hud._alert_label.get_global_rect()
		var box := report.get_global_rect()
		var dock := panel.get_global_rect()
		check(not box.intersects(alert) and is_equal_approx(box.position.y-alert.end.y, 10.0), "gap")
		check(vp.encloses(box) and box.position.y >= SandboxHud.get_total_height(), "top bar")
		check(not box.intersects(dock) and box.end.x < dock.position.x, "F1 clear")
		check(absf(box.get_center().x-dock.position.x*0.5) < 1, "safe center")
	panel.hide()
	await get_tree().process_frame
	await get_tree().process_frame
	check(absf(report.get_global_rect().get_center().x-vp.get_center().x) < 1, "F1 closed")


func _injected() -> void:
	game = GAME.instantiate()
	var sea: Node = game.sea
	var cfg: Dictionary = sea.rules
	cfg.chip_motion = {"exposed_roof_inflow": {"amplitude": 3.25, "speed": 2.75, "night_palette": "dream"}}
	cfg.palettes.dream = cfg.palettes.day.duplicate()
	cfg.palettes.dream.zenith = "31bd93"
	cfg.layers[3].amplitude = 4.5
	add_child(game)
	var weather: WeatherSystem = game._weather
	check(weather.get_registry().register_card_for_test({"id":"ux3_fog", "name":"雾雨", "weight":1,
		"chips":[{"type":"exposed_roof_inflow","params":{"inflow_per_sec":1.0}}]}), "injected weather card")
	weather.override_forecast(&"ux3_fog")
	game._flood.set_level_at(Vector2i(4,8), 25.0)
	game._cycle.force_next_phase()
	sea._process(20)
	check(_tone().is_equal_approx(Color.html("31bd93")), "injected color")
	check(is_equal_approx(_front().w, 4.5*3.25) and is_equal_approx(sea.speed, 2.75), "injected motion")
	check(is_equal_approx(sea.lift, float(game._ops.physics.get_max_sink_px()) * 0.25), "injected lift scaled from hull height")
