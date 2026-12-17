extends Node

const GAME := preload("res://scenes/m2_sandbox.tscn")
var passed := 0
var failed := 0
var game: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	_test_single_layer_draft_visual()
	_test_visual_polish()
	_test_water_fx()
	_test_pour_sources_follow_opened_h_edges()
	_test_basin_inverted_u_and_overflow()
	_test_basin_ui_label_and_support_badge_layout()
	_test_structural_support()
	_test_no_hardcoded_ids()
	if game != null and is_instance_valid(game):
		game.free()
		game = null
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", message)


func _spawn_game() -> Node:
	if game != null and is_instance_valid(game):
		game.free()
		game = null
	game = GAME.instantiate()
	add_child(game)
	game._economy.add_scrap(20000, ScrapEconomy.REASON_EVENT)
	game._economy.add_spirit_jade(80, &"test")
	return game


func _test_single_layer_draft_visual() -> void:
	var g: Node = _spawn_game()
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var physics: ShipPhysics = ops.physics
	var flood: FloodSystem = g._flood
	var sea: Node = g.sea
	var cell_size: int = grid.cell_size
	var rules: Dictionary = sea.rules
	var raw_sink_rules: Variant = physics.config.get("draft_sink", {})
	var sink_rules: Dictionary = raw_sink_rules if raw_sink_rules is Dictionary else {}
	var single_sink: float = physics.get_max_sink_px()
	_check(single_sink >= 42.0 and single_sink <= 56.0, "single-layer max sink is dynamically capped to 42~56px")
	_check(is_equal_approx(single_sink, clampf(physics.get_hull_height_px() * float(sink_rules.get("height_fraction", 0.4)),
		float(sink_rules.get("min_px", 42.0)), float(sink_rules.get("max_px", 136.0)))),
		"dynamic sink follows hull height and config caps")
	_check(not rules.has("draft_sink_px"), "sea config no longer owns the fixed draft sink")

	# 反向遮罩只保留 Row >= 0 船舱内腔与舷窗，不再保护底龙骨。
	var mask_image: Image = sea._mask.texture.get_image()
	_check(mask_image.get_height() == grid.height + grid.top_extent, "sea mask has no extra keel row")
	var any_blue: bool = false
	for y in mask_image.get_height():
		for x in mask_image.get_width():
			if mask_image.get_pixel(x, y).b > 0.01:
				any_blue = true
	_check(not any_blue, "sea mask contains no keel protection (blue) channel")
	var deck0: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var cabin_cell := Vector2i(ops.get_built_columns(0)[0], deck0.floor_row)
	_check(mask_image.get_pixel(cabin_cell.x, cabin_cell.y + grid.top_extent).r > 0.5,
		"cabin interior remains protected by the reverse sea mask")
	var window_cell := Vector2i(-1, -1)
	for cell: Vector2i in ops.get_window_cells():
		if cell.y == deck0.window_row and (window_cell.x < 0 or cell.x < window_cell.x):
			window_cell = cell
	_check(window_cell.x >= 0 and mask_image.get_pixel(window_cell.x, window_cell.y + grid.top_extent).g > 0.5,
		"porthole glass remains marked in the sea mask")

	# 底龙骨中央裁切与暗暖色融合，彻底避开两端三角/梯形护角。
	var edges: CabinEdgesView = g._view.edges
	var crop: Rect2 = edges.keel_crop_rect()
	var source_size: Vector2 = edges.keel.get_size()
	_check(crop.position.x >= 30.0 and crop.end.x <= source_size.x - 30.0,
		"keel crop is taken from the central strap only, excluding both end guards")
	_check(crop.size.x <= source_size.x * 0.35, "keel crop width stays within the central third")
	_check(edges.get_keel_tint().r < 0.95 and edges.get_keel_tint().r > edges.get_keel_tint().b,
		"keel tint is slightly darkened and warmed")
	var marks_metrics: Dictionary = g.hull.get_draft_mark_metrics()
	_check(float(marks_metrics["long"]) <= 11.0 * 0.70 and float(marks_metrics["short"]) <= 7.0 * 0.70,
		"draft marks narrowed by about 30%~35%")
	_check(float(marks_metrics["outline_width"]) <= 5.0 * 0.75 and float(marks_metrics["color_width"]) <= 3.0 * 0.75,
		"draft mark strokes are slimmer")
	var white_bar: Color = marks_metrics["white"]
	_check(white_bar.get_luminance() < Color("f8e6bd").get_luminance(), "draft mark white bar is slightly dimmed")

	# 稳定天气，验证干船海平线、前浪水线与远浪中线。
	g._weather.override_forecast(&"calm_swell")
	sea.sync_state()
	var front_dry: Vector4 = sea.front.material.get_shader_parameter("front_wave")
	var far_dry: Vector4 = sea.back.material.get_shader_parameter("far_wave")
	var mid_dry: Vector4 = sea.back.material.get_shader_parameter("mid_wave")
	_check(sea.glass.material.get_shader_parameter("porthole_wave") == front_dry,
		"porthole back-sea is bound to the 4th front wave")
	_check(sea.glass.material.get_shader_parameter("front_wave") == front_dry,
		"porthole still receives the front wave parameter")
	var sea_top_world: float = sea.position.y
	var dry_front_crest: float = front_dry.y - (front_dry.w * 1.25 + 2.4)
	_check(absf(dry_front_crest - sea.scenery.keel) <= 4.0, "dry front foam laps the hull_keel upper edge")
	var cabin_midline_world: float = (
		float(deck0.window_row) * float(cell_size) + float(deck0.floor_row + 1) * float(cell_size)) * 0.5
	var far_peak_world: float = sea_top_world + far_dry.y - (far_dry.w * 1.25 + 2.4)
	var mid_peak_world: float = sea_top_world + mid_dry.y - (mid_dry.w * 1.25 + 2.4)
	_check(far_peak_world > cabin_midline_world, "dry far-wave peak stays below the 1F cabin midline")
	_check(mid_peak_world > cabin_midline_world, "dry mid-wave peak stays below the 1F cabin midline")
	var dry_origin: Vector2 = sea.glass.material.get_shader_parameter("cabin_origin")
	var porthole_center: Vector2 = dry_origin + (Vector2(window_cell) + Vector2(0.5, 0.5)) * float(cell_size)
	_check(front_dry.y > porthole_center.y + float(cell_size) * 0.31 * 0.8,
		"dry low porthole shows sky; front waterline stays below the glass")
	var far_world_baseline_dry: float = sea_top_world + far_dry.y

	# 100% 满水：动态下沉封顶，远景海平线世界坐标锁定，海浪/漂浮物全部低于顶层屋顶。
	for room: FloodSystem.Compartment in flood.get_compartments():
		flood.set_level_at(room.cells[0], 100.0)
	sea.sync_state()
	_check(is_equal_approx(sea.lift, single_sink), "single-layer full flooding reaches its capped dynamic sink")
	var far_full: Vector4 = sea.back.material.get_shader_parameter("far_wave")
	_check(is_equal_approx(sea.position.y + far_full.y, far_world_baseline_dry),
		"distant horizon stays locked in world space while the single-layer hull sinks")
	_check_sea_ceiling(g, "single-layer")
	# 即便风暴倍率拉高波幅，远浪与漂浮物也不得越过船顶。
	sea.amplitude = 1.95
	sea._update_canvas()
	_check_sea_ceiling(g, "single-layer storm")
	sea.amplitude = 1.0
	sea._update_canvas()
	var full_origin: Vector2 = sea.glass.material.get_shader_parameter("cabin_origin")
	var full_wave: Vector4 = sea.glass.material.get_shader_parameter("porthole_wave")
	var porthole_bottom_local: float = full_origin.y + float(window_cell.y + 1) * float(cell_size)
	var full_front_crest: float = full_wave.y - (full_wave.w * 1.25 + 2.4)
	_check(full_front_crest > porthole_bottom_local,
		"single-layer max sink front waterline still stays below the low porthole (no whole-window sea)")


func _check_sea_ceiling(g: Node, label: String) -> void:
	var sea: Node = g.sea
	var hull: Rect2 = g._camera.compute_hull_world_bounds()
	var roof_world: float = hull.position.y + g.position.y
	var roof_local: float = roof_world - sea.position.y
	var wave_sources: Array = [
		sea.back.material, sea.back.material, sea.back.material, sea.front.material,
	]
	var wave_names: Array = ["far_wave", "mid_wave", "near_wave", "front_wave"]
	for i in 4:
		var wave: Vector4 = wave_sources[i].get_shader_parameter(wave_names[i])
		var peak_local: float = wave.y - (wave.w * 1.25 + 2.4)
		_check(peak_local >= roof_local, "%s wave band %d peak stays below the top roof" % [label, i])
	var total_props: int = 0
	for band in 4:
		for item: Dictionary in sea.props.visible_props(band):
			total_props += 1
			_check(sea.props.prop_top_y(item) >= roof_local - 0.01,
				"%s prop top stays below the top roof (band %d)" % [label, band])
	_check(total_props > 0, "%s still renders at least one sea prop below the roof" % label)


func _test_visual_polish() -> void:
	var g: Node = _spawn_game()
	var grid: GridModel = g._grid
	var view: GridView = g._view
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var ops: M2DeckOps = g._ops
	var cell_size: int = grid.cell_size
	var single_sink_before: float = ops.physics.get_max_sink_px()

	# 底龙骨：精准裁切重木/铁箍段、20~24px、无两端护角，并与船首/船尾底缘衔接。
	var edges: CabinEdgesView = view.edges
	_check(edges != null and edges.keel != null, "hull_keel texture loaded")
	if edges != null and edges.keel != null:
		var crop: Rect2 = edges.keel_crop_rect()
		var source_size: Vector2 = edges.keel.get_size()
		_check(CabinEdgesView.KEEL_HEIGHT >= 20.0 and CabinEdgesView.KEEL_HEIGHT <= 24.0, "keel thickness within 20~24px")
		_check(edges.keel_rect(5).size.y >= 20.0 and edges.keel_rect(5).size.y <= 24.0, "keel render height within 20~24px")
		_check(crop.position.x >= 30.0 and crop.end.x <= source_size.x - 30.0, "keel crop removes both trapezoid ears")
		_check(crop.position.y >= 44.0 and crop.end.y <= source_size.y, "keel crop selects heavy timber/iron band, not light top planks")
		var image: Image = edges.keel.get_image()
		var old_top_luma: float = _average_luma(image, Rect2i(0, 0, int(source_size.x), 48))
		var crop_luma: float = _average_luma(image, Rect2i(int(crop.position.x), int(crop.position.y), int(crop.size.x), int(crop.size.y)))
		_check(image != null and crop_luma < old_top_luma, "crop segment is darker/heavier than old top plank strip")
		var first_col: int = 0
		var last_col: int = -1
		for x in grid.width:
			if grid.has_cabin(Vector2i(x, grid.cell_y(0))):
				if last_col < 0:
					first_col = x
				last_col = x
		_check(last_col >= 0 and edges.keel_rect(first_col).position.x == g.hull.stern.x + cell_size, "keel joins stern lower arc")
		_check(last_col >= 0 and edges.keel_rect(last_col).end.x == g.hull.bow.x - cell_size, "keel joins bow lower arc")
		_check(edges.keel_rect(first_col).position.y == (grid.cell_y(0) + 1) * cell_size, "keel sits immediately below Row 0 foot baseline")

	# 红白吃水刻度：全部线段落于船壳轮廓内，且整体较旧版上移/内收。
	var segments: Array[Dictionary] = g.hull.get_draft_mark_segments()
	var all_inside: bool = segments.size() == 18
	for segment: Dictionary in segments:
		if not bool(segment["inside"]):
			all_inside = false
	_check(all_inside, "all red/white draft marks are fully inside the hull silhouette")
	_check(float(g.hull.DRAFT_MARK_TOP_Y) <= 0.0 and float(g.hull.DRAFT_MARK_BOW_X) < 22.0 and float(g.hull.DRAFT_MARK_STERN_X) > -41.0,
		"draft marks moved up and inward toward the hull belly")
	var ornament_source: String = FileAccess.get_file_as_string("res://scenes/ship_hull_ornament.gd")
	_check(not ornament_source.contains("draw_colored_polygon(join") and not ornament_source.contains("Vector2(-42, 1)"),
		"programmatic trapezoid corner guards at both keel ends are fully removed")

	# 搭出高塔让船体高度逼近视口安全框，再检验深吃水镜头跟随与底边安全。
	var two_deck_sink: float = 0.0
	for deck_index in range(1, 4):
		_check(ops.apply_build_upper_deck(deck_index, 4), "build tall tower deck %d" % deck_index)
		if deck_index == 1:
			two_deck_sink = ops.physics.get_max_sink_px()
	EventBus.grid_changed.emit()
	var tower_sink: float = ops.physics.get_max_sink_px()
	var raw_sink_cap: Variant = ops.physics.config.get("draft_sink", {})
	var sink_cap_cfg: Dictionary = raw_sink_cap if raw_sink_cap is Dictionary else {}
	var sink_cap: float = float(sink_cap_cfg.get("max_px", 136.0))
	_check(two_deck_sink > single_sink_before and tower_sink > two_deck_sink,
		"dynamic sink scales up with actual hull height")
	_check(tower_sink <= sink_cap, "dynamic sink remains capped by config max_px")
	g._camera.snap_to_target()
	g.sea.sync_state()

	# 圆舷窗背海：严格绑定第 4 前浪，干船与满吃水状态明显不同。
	var sea: Node = g.sea
	_check(sea.glass.material.get_shader_parameter("porthole_wave") == sea.front.material.get_shader_parameter("front_wave"),
		"porthole water pass shares the 4th front-wave world height")
	var low_window: Vector2i = Vector2i(3, 7)
	var dry_origin: Vector2 = sea.glass.material.get_shader_parameter("cabin_origin")
	var dry_wave: Vector4 = sea.glass.material.get_shader_parameter("porthole_wave")
	var dry_center: Vector2 = dry_origin + (Vector2(low_window) + Vector2(0.5, 0.5)) * float(cell_size)
	var porthole_radius: float = float(cell_size) * 0.31
	_check(float(dry_wave.y) > dry_center.y + porthole_radius * 0.8, "dry low porthole shows sky (sea surface below window)")
	var dry_camera_y: float = g._camera.position.y
	var dry_floor_screen: float = g._camera.world_to_screen(Vector2(5.5 * float(cell_size), float((grid.base_y + 1) * cell_size))).y
	for room: FloodSystem.Compartment in flood.get_compartments():
		flood.set_level_at(room.cells[0], 100.0)
	sea.sync_state()
	_check_sea_ceiling(g, "multi-layer")
	var full_origin: Vector2 = sea.glass.material.get_shader_parameter("cabin_origin")
	var full_wave: Vector4 = sea.glass.material.get_shader_parameter("porthole_wave")
	var full_center: Vector2 = full_origin + (Vector2(low_window) + Vector2(0.5, 0.5)) * float(cell_size)
	_check(is_equal_approx(sea.lift, tower_sink) and tower_sink >= 128.0, "full flooding reaches capped multi-layer draft sink")
	_check(float(full_wave.y) < full_center.y - porthole_radius * 0.25, "flooded low porthole shows mostly/full dark sea")
	_check(float(full_wave.y) < float(dry_wave.y) + 0.01, "porthole water baseline stays bound to real descent")

	# 深吃水视口底边安全：镜头跟随下降，1 楼地板、船员底边仍在底部工具栏之上。
	g._camera.snap_to_target()
	var safe_end: Vector2 = g._camera.compute_safe_viewport_rect().end
	var floor_world: Vector2 = Vector2(5.5 * float(cell_size), float((grid.base_y + 1) * cell_size) + g.position.y)
	var floor_screen: Vector2 = g._camera.world_to_screen(floor_world)
	_check(floor_screen.y <= safe_end.y + 1.0, "1F floor stays above viewport safe bottom at max draft")
	var player: Player = g._player
	var player_bottom_world: Vector2 = player.global_position + Vector2(0.0, player._body_size.y)
	_check(g._camera.world_to_screen(player_bottom_world).y <= safe_end.y + 1.0, "bottom-deck crew feet stay above viewport safe bottom")
	_check(g._camera.position.y > dry_camera_y + 100.0, "camera follows the sunk hull downward")
	_check(dry_floor_screen <= safe_end.y + 1.0, "dry frame composition remains unchanged")

	# 海面漂浮物密度 40%~50% 下调、间距拉大、全局并发上限生效。
	var rules: Dictionary = sea.rules
	var old_spacing: Array = [119.0, 132.0, 151.0, 179.0]
	for i in 4:
		var reduction: float = 1.0 - float(old_spacing[i]) / float(rules.ecology.debris[i].spacing)
		_check(reduction >= 0.40 and reduction <= 0.50, "sea prop density reduced 40%%~50%% on wave band %d" % i)
	_check(sea.props._min_gap >= 30.0 and sea.props._max_concurrent > 0, "sea props min gap and global concurrent cap configured")
	var total_props: int = 0
	for band in 4:
		var items: Array[Dictionary] = sea.props.visible_props(band)
		total_props += items.size()
		var prior_end: float = -INF
		for item: Dictionary in items:
			var x: float = item.position.x
			_check(x - item.half_width >= prior_end + sea.props._min_gap - 0.01, "same-band prop min gap respected")
			prior_end = x + item.half_width
	_check(total_props <= sea.props._max_concurrent, "global sea prop concurrency cap enforced")

	# 船员待命气泡隐藏 / 悬停/选中/忙碌显示 / 重叠气泡垂直错位。
	var expanded_all: bool = true
	for x in range(8, 13):
		expanded_all = ctl._try_expand_deck(Vector2i(x, 8)) and expanded_all
	_check(expanded_all, "expand deck to unlock a second companion slot")
	var recruited: bool = g._crew.recruit_companion(&"nitori") and g._crew.recruit_companion(&"marisa")
	g._sync_companion_actors()
	var actor_a: CompanionActor = g.get_companion_actor(&"nitori")
	var actor_b: CompanionActor = g.get_companion_actor(&"marisa")
	var state_a: CrewSystem.CompanionState = g._crew.get_companion(&"nitori")
	var state_b: CrewSystem.CompanionState = g._crew.get_companion(&"marisa")
	_check(recruited and actor_a != null and actor_b != null, "two companions available for bubble checks")
	if actor_a != null and actor_b != null and state_a != null and state_b != null:
		state_a.action = CrewSystem.ACTION_IDLE
		state_b.action = CrewSystem.ACTION_IDLE
		actor_a.set_hovered(false)
		actor_a.set_selected(false)
		actor_a.sync_from_state()
		_check(not actor_a.is_bubble_visible(), "idle companion hides the default standby bubble")
		actor_a.set_hovered(true)
		_check(actor_a.is_bubble_visible() and actor_a.get_bubble_text() == "待命", "hover reveals idle standby bubble")
		actor_a.set_hovered(false)
		actor_a.set_selected(true)
		_check(actor_a.is_bubble_visible(), "selected idle companion shows standby bubble")
		actor_a.set_selected(false)
		state_a.action = CrewSystem.ACTION_MOVING
		actor_a.sync_from_state()
		_check(actor_a.is_bubble_visible() and actor_a.get_bubble_text() == "赶路", "busy/moving companion keeps bubble visible")
		state_a.action = CrewSystem.ACTION_IDLE
		actor_a.sync_from_state()
		EventBus.crew_member_selected.emit(&"nitori")
		_check(actor_a.is_bubble_visible(), "HUD crew selection reveals standby bubble")
		EventBus.crew_member_selected.emit(&"marisa")
		_check(not actor_a.is_bubble_visible(), "selecting another companion hides the previous idle bubble")
		state_a.action = CrewSystem.ACTION_BAIL
		state_b.action = CrewSystem.ACTION_REPAIR
		var same_pos := Vector2(5.5, 8.5) * float(cell_size)
		state_a.world_pos = same_pos
		state_b.world_pos = same_pos
		g._sync_companion_actors()
		_check(actor_a.get_bubble_stack_level() != actor_b.get_bubble_stack_level(), "overlapping working bubbles receive staggered levels")
		_check(absf(absf(actor_a.get_bubble_offset_y() - actor_b.get_bubble_offset_y()) - CompanionActor.BUBBLE_STACK_STEP) < 0.01,
			"staggered bubbles offset vertically by one slot")
		state_a.action = CrewSystem.ACTION_IDLE
		state_b.action = CrewSystem.ACTION_IDLE
		state_a.world_pos = Vector2(4.5, 8.5) * float(cell_size)
		state_b.world_pos = Vector2(6.5, 8.5) * float(cell_size)

	# 储物箱恢复可通行，2×2 水密壁继续作为寻路阻断样本。
	var crate: BlockDefinition = ctl.definition_for(&"crate_1x1")
	var wall: BlockDefinition = ctl.definition_for(&"bulkhead_2x2")
	_check(crate != null and crate.passable and not crate.blocking and is_equal_approx(crate.speed_multiplier, 1.0),
		"crate_1x1 restored to passable=true with normal speed")
	_check(wall != null and not wall.passable and wall.blocking, "bulkhead_2x2 remains the explicit blocking sample")


func _average_luma(image: Image, region: Rect2i) -> float:
	if image == null:
		return 0.0
	var luminance: float = 0.0
	var total: int = 0
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			var c: Color = image.get_pixel(x, y)
			total += 1
			luminance += (c.r + c.g + c.b) / 3.0
	return luminance / float(maxi(total, 1))


func _test_water_fx() -> void:
	# 1) L 形分舱：逐格渲染填充严格裁切，非本舱格 0 溢出，暴露顶边标记正确。
	var g: Node = _spawn_game()
	var grid: GridModel = g._grid
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var fx: Node = g._water_fx
	var cell_size: int = grid.cell_size
	_check(fx != null, "cabin water FX layer attached")
	if fx == null:
		return
	_check(ctl._try_build_ladder(Vector2i(4, 7)), "L-shape fixture ladder")
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "L-shape fixture upper deck")
	_check(ctl._try_build_partition(Vector2i(6, 8)), "L-shape fixture partition")
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "L-shape fixture open floor")
	flood.add_cell_volume(Vector2i(5, 8), 4.5)
	fx.sync_now()
	var room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	_check(room != null and room.cells.size() == 6 and not room.cells.has(Vector2i(5, 6)), "L compartment exact six cells")
	var partial_pixel: Color = fx.get_fill_pixel(Vector2i(4, 6))
	_check(absf(float(partial_pixel.r) - 0.5) <= 0.01 and partial_pixel.b > 0.5, "raised surface cell has rendered fill and exposed flag")
	var far_pixel: Color = fx.get_fill_pixel(Vector2i(5, 6))
	_check(far_pixel.r == 0.0 and far_pixel.b == 0.0, "cell outside L compartment has zero water (no overflow)")
	var deep_pixel: Color = fx.get_fill_pixel(Vector2i(4, 7))
	_check(deep_pixel.r > 0.99 and deep_pixel.b < 0.5, "submerged cell is full and not flagged as exposed surface")
	_check(fx.is_base_water_hidden() and g._view.get_water_rect_count() > 0, "static water rects hidden while FX renders per-cell")
	_check(fx._material != null and fx._material.shader != null, "cabin water shader active")
	_check(fx.get_environment_energy() >= 0.0 and fx.get_environment_energy() <= 1.0, "water wave energy bounded")

	# 2) 拆楼板合并不同水位分舱：逻辑水量瞬时守恒，渲染水位 0.5s 缓动，倾泻特效触发。
	g = _spawn_game()
	grid = g._grid
	ctl = g._controller
	flood = g._flood
	fx = g._water_fx
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "merge fixture upper deck")
	_check(flood.get_compartment_count() >= 2, "upper and lower compartments separated")
	var upper_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	for room_item: FloodSystem.Compartment in flood.get_compartments():
		if room_item != upper_room:
			flood.set_level_at(room_item.cells[0], 0.0)
	flood.set_level_at(upper_room.cells[0], 100.0)
	fx.sync_now()
	var before_volume: float = 0.0
	for room_item: FloodSystem.Compartment in flood.get_compartments():
		before_volume += room_item.volume()
	_check(fx.get_rendered_fill(Vector2i(5, 8)) == 0.0, "lower cell dry before floor removal")
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "remove flooded floor to merge compartments")
	var after_volume: float = 0.0
	for room_item: FloodSystem.Compartment in flood.get_compartments():
		after_volume += room_item.volume()
	_check(is_equal_approx(before_volume, after_volume) and after_volume > 0.5, "logical water volume conserved instantly on merge")
	_check(fx.get_interpolate_seconds() >= 0.4 and fx.get_interpolate_seconds() <= 0.6, "visual water interpolation window 0.4~0.6s")
	var merged_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	var target_fill: float = float(merged_room.fills().get(Vector2i(5, 8), 0.0))
	fx.advance(0.15)
	_check_no_tear_in_render_groups(fx, "floor merge t=0.15 has no suspended water band")
	fx.advance(0.10)
	_check_no_tear_in_render_groups(fx, "floor merge t=0.25 has no suspended water band")
	var mid_fill: float = fx.get_rendered_fill(Vector2i(5, 8))
	_check(mid_fill > 0.001 and mid_fill < target_fill - 0.001, "water level renders mid-way after 0.25s (no single-frame jump)")
	_check(fx.get_total_pour_count() > 0 and fx.get_active_pour_count() > 0, "merge triggers temporary pouring stream effect")
	_check(fx.get_rendered_fill(Vector2i(4, 5)) < 0.01 and fx.get_rendered_fill(Vector2i(4, 6)) > 0.99,
		"upper floor at merge t=0.25 drains from the top row downward")
	_check(fx.get_rendered_fill(Vector2i(5, 7)) < 0.01 and fx.get_rendered_fill(Vector2i(5, 8)) > 0.001,
		"lower floor at merge t=0.25 rises from the bottom row upward")
	fx.advance(0.10)
	_check_no_tear_in_render_groups(fx, "floor merge t=0.35 has no suspended water band")
	fx.advance(0.25)
	_check(is_equal_approx(fx.get_rendered_fill(Vector2i(5, 8)), target_fill), "water level settles to target within 0.6s")
	fx.advance(0.10)
	_check(fx.get_active_pour_count() == 0 and fx.get_total_pour_count() > 0, "pour effect is temporary (~0.7s)")

	# 3) 拆薄水密隔墙（V-Edge）同样触发瞬时守恒、平滑水位与倾泻。
	g = _spawn_game()
	grid = g._grid
	ctl = g._controller
	flood = g._flood
	fx = g._water_fx
	_check(ctl._try_build_partition(Vector2i(6, 8)), "merge fixture vertical partition")
	_check(flood.get_compartment_count() == 2, "vertical bulkhead separates two compartments")
	var left_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(5, 8))
	var right_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(7, 8))
	flood.set_level_at(left_room.cells[0], 100.0)
	flood.set_level_at(right_room.cells[0], 0.0)
	fx.sync_now()
	var wall_before_volume: float = 0.0
	for room_item: FloodSystem.Compartment in flood.get_compartments():
		wall_before_volume += room_item.volume()
	_check(fx.get_rendered_fill(Vector2i(6, 8)) == 0.0, "right side dry before partition removal")
	_check(ctl.remove_partition(Vector2i(6, 8)), "remove thin bulkhead to merge compartments")
	var wall_after_volume: float = 0.0
	for room_item: FloodSystem.Compartment in flood.get_compartments():
		wall_after_volume += room_item.volume()
	_check(is_equal_approx(wall_before_volume, wall_after_volume) and wall_after_volume > 1.0, "vertical merge conserves logical water instantly")
	var wall_target: float = float(flood.get_compartment_at(Vector2i(6, 8)).fills().get(Vector2i(6, 8), 0.0))
	fx.advance(0.15)
	_check_no_tear_in_render_groups(fx, "wall merge t=0.15 has no suspended water band")
	fx.advance(0.10)
	_check_no_tear_in_render_groups(fx, "wall merge t=0.25 has no suspended water band")
	var wall_mid: float = fx.get_rendered_fill(Vector2i(6, 8))
	_check(wall_mid > 0.01 and wall_mid < wall_target - 0.01, "vertical merge water rises smoothly mid-transition")
	_check(fx.get_total_pour_count() > 0 and fx.get_active_pour_count() > 0, "vertical merge triggers pour stream")
	var wall_sources: Array[Vector2i] = fx.get_active_pour_cells()
	var wall_seam_only: bool = not wall_sources.is_empty()
	for source: Vector2i in wall_sources:
		if source.x != 6 or source.y != 8:
			wall_seam_only = false
	_check(wall_seam_only, "V-Edge removal gushes only at the removed seam (columns 5|6, row 8)")
	fx.advance(0.10)
	_check_no_tear_in_render_groups(fx, "wall merge t=0.35 has no suspended water band")
	fx.advance(0.25)
	_check(is_equal_approx(fx.get_rendered_fill(Vector2i(6, 8)), wall_target), "vertical merge water settles within 0.6s")

	# 4) 70% → 0% 全舱抽干：连续液面先退上格，再穿过格线退下格，中间帧无空气缝/悬空水带。
	g = _spawn_game()
	grid = g._grid
	flood = g._flood
	fx = g._water_fx
	var drain_cell := Vector2i(4, 8)
	flood.set_level_at(drain_cell, 70.0)
	fx.sync_now()
	var drain_room: FloodSystem.Compartment = flood.get_compartment_at(drain_cell)
	_check_no_tear_in_render_groups(fx, "70% initial ordered water columns")
	flood.set_level_at(drain_room.cells[0], 0.0)
	fx.advance(0.15)
	_check_no_tear_in_render_groups(fx, "70%->0% drain t=0.15 has no suspended water band")
	fx.advance(0.10)
	_check_no_tear_in_render_groups(fx, "70%->0% drain t=0.25 has no suspended water band")
	fx.advance(0.10)
	_check_no_tear_in_render_groups(fx, "70%->0% drain t=0.35 has no suspended water band")
	fx.advance(0.20)
	_check(is_equal_approx(fx.get_rendered_fill(drain_cell), 0.0), "70%->0% drain completes within 0.6s")

	# 5) 0% → 70% 涨水：下格填满后水面才进入上格，中间帧同样不得撕裂。
	g = _spawn_game()
	grid = g._grid
	flood = g._flood
	fx = g._water_fx
	flood.set_level_at(drain_cell, 0.0)
	fx.sync_now()
	flood.set_level_at(drain_cell, 70.0)
	fx.advance(0.15)
	_check_no_tear_in_render_groups(fx, "0%->70% fill t=0.15 has no suspended water band")
	fx.advance(0.10)
	_check_no_tear_in_render_groups(fx, "0%->70% fill t=0.25 has no suspended water band")
	fx.advance(0.10)
	_check_no_tear_in_render_groups(fx, "0%->70% fill t=0.35 has no suspended water band")


func _check_no_tear_in_render_groups(fx: Node, label: String) -> void:
	var ok: bool = true
	for group: Dictionary in fx.get_render_groups():
		var members := {}
		for value: Variant in group["cells"]:
			members[value as Vector2i] = true
		for value: Variant in group["cells"]:
			var upper := value as Vector2i
			var lower := upper + Vector2i.DOWN
			if not members.has(lower):
				continue
			var upper_fill: float = fx.get_rendered_fill(upper)
			var lower_fill: float = fx.get_rendered_fill(lower)
			if lower_fill < 0.99 and upper_fill > 0.01:
				ok = false
	_check(ok, label)


func _test_pour_sources_follow_opened_h_edges() -> void:
	# 实机同款布局：1F 是一整条宽连通舱（35%），2F 被薄水密隔墙（V-Edge）分成左右两舱（均 70%）。
	var g: Node = _spawn_game()
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var fx: Node = g._water_fx
	var deck1: M2DeckOps.DeckInfo = ops.get_decks()[1]
	for x in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, deck1.floor_row)), "pour fixture build 2F column %d" % x)
	_check(ctl._try_build_partition(Vector2i(6, deck1.floor_row)), "pour fixture build 2F V-Edge at column 6")
	var lower_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, deck1.floor_row + 1))
	var upper_left: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, deck1.floor_row))
	var upper_right: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(6, deck1.floor_row))
	_check(lower_room != null and lower_room.cells.size() == 8, "1F is one wide connected compartment (8 cells)")
	_check(upper_left != null and upper_right != null and upper_left != upper_right,
		"2F V-Edge splits the deck into two independent compartments")
	_check(lower_room != null and upper_left != null and lower_room != upper_left and lower_room != upper_right,
		"1F stays separate from both 2F compartments")
	if lower_room == null or upper_left == null or upper_right == null:
		return
	flood.set_level_at(lower_room.cells[0], 35.0)
	flood.set_level_at(upper_left.cells[0], 70.0)
	flood.set_level_at(upper_right.cells[0], 70.0)
	fx.sync_now()
	var right_level_before: float = upper_right.level
	var opened_col: int = 4
	var opened_foot := Vector2i(opened_col, deck1.floor_row)
	_check(grid.has_h_edge(opened_foot) and not grid.open_floors.has(opened_foot),
		"fixture 2F floor is solid before removal")
	_check(ctl._try_toggle_floor(opened_foot), "remove exactly one left 2F floor cell (H-Edge)")
	_check(grid.open_floors.has(opened_foot), "removed 2F floor cell is genuinely open")
	# 右侧 2F 是独立未漏水邻舱：楼板拆除后仍与左侧隔离且水位不变。
	var right_after: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(6, deck1.floor_row))
	_check(right_after != null and right_after != flood.get_compartment_at(Vector2i(4, deck1.floor_row))
		and is_equal_approx(right_after.level, right_level_before),
		"right 2F compartment stays sealed and un-drained after the single left floor removal")
	fx.advance(0.05)
	var first_sources: Array[Vector2i] = fx.get_active_pour_cells()
	_check(first_sources.size() == 1,
		"single opened H-Edge emits exactly one pouring source (got %d)" % first_sources.size())
	_check(first_sources.size() == 1 and first_sources[0] == Vector2i(opened_col, deck1.floor_row + 1),
		"pour source is strictly at the opened H-Edge column %d and its lower cell (got %s)" % [opened_col, str(first_sources)])
	# 连续观察整段水柱寿命：发射源只允许出现在被拆开的这一格列，完好楼板与右侧邻舱下方必须为 0。
	var observed_cols: Dictionary = {}
	var intact_floor_hits: int = 0
	var sealed_neighbor_hits: int = 0
	for step in 8:
		if step > 0:
			fx.advance(0.1)
		for cell: Vector2i in fx.get_active_pour_cells():
			observed_cols[cell.x] = true
			if cell.x == 5:
				intact_floor_hits += 1
			elif cell.x == 6 or cell.x == 7:
				sealed_neighbor_hits += 1
	_check(observed_cols.size() == 1 and observed_cols.has(opened_col),
		"all pouring sources stay in the single opened H-Edge column %d (observed %s)" % [opened_col, str(observed_cols.keys())])
	_check(intact_floor_hits == 0, "no pouring source under the remaining intact solid floor (column 5)")
	_check(sealed_neighbor_hits == 0, "no pouring source under the sealed right 2F compartment (columns 6~7)")


func _cell_fills_sum(room: FloodSystem.Compartment, cells: Array) -> float:
	var total: float = 0.0
	for value: Variant in cells:
		total += room.get_cell_fill(value as Vector2i)
	return total


func _compartment_fills_sum(room: FloodSystem.Compartment) -> float:
	var total: float = 0.0
	for cell: Vector2i in room.cells:
		total += room.get_cell_fill(cell)
	return total


func _ship_water_total(flood: FloodSystem) -> float:
	var total: float = 0.0
	for room: FloodSystem.Compartment in flood.get_compartments():
		total += _compartment_fills_sum(room)
	return total


func _test_basin_inverted_u_and_overflow() -> void:
	# 1) 倒 U 型空气连通防翻水：2F 左舱 50% 水 + 3F 干舱 + 2F 右舱 0% 干，
	#    中间完好 V-Edge 分隔；拆开 2F 右舱顶板后右舱仍严格 0.0，左舱水量不变。
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var view: GridView = g._view
	var fx: Node = g._water_fx
	var cell_size: int = int(g._grid.cell_size)
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "inverted-U fixture builds 2F column %d" % x)
	_check(ctl._try_build_partition(Vector2i(6, 6)), "inverted-U fixture builds 2F waterproof V-Edge at seam 6")
	var left_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	var right_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(6, 6))
	_check(left_room != null and right_room != null and left_room != right_room, "2F V-Edge splits left/right into independent compartments")
	flood.set_level_at(Vector2i(4, 6), 50.0)
	var left_water_before: float = _compartment_fills_sum(left_room)
	_check(is_equal_approx(left_water_before, 2.0), "2F left cabin starts at 50%% water (2.0 cell-volume)")
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "inverted-U fixture builds dry 3F column %d" % x)
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "inverted-U fixture opens 2F left ceiling to dry 3F")
	_check(ctl._try_toggle_floor(Vector2i(6, 4)), "inverted-U fixture opens 2F right ceiling to dry 3F")
	_check(g._grid.bulkheads.has(Vector2i(6, 6)), "2F V-Edge remains intact after opening both ceilings")
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	_check(merged != null and merged == flood.get_compartment_at(Vector2i(6, 6)),
		"2F left + 3F + 2F right share one air-connected compartment")
	if merged == null:
		return
	var left_cells: Array = [Vector2i(4, 5), Vector2i(4, 6), Vector2i(5, 5), Vector2i(5, 6)]
	var right_cells: Array = [Vector2i(6, 5), Vector2i(6, 6), Vector2i(7, 5), Vector2i(7, 6)]
	var bridge_cells: Array = [
		Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3),
		Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4), Vector2i(7, 4),
	]
	_check(is_equal_approx(_cell_fills_sum(merged, left_cells), left_water_before),
		"left 2F water volume unchanged after inverted-U air connection")
	_check(_cell_fills_sum(merged, right_cells) == 0.0
		and not flood.is_cell_wet(Vector2i(6, 6)) and not flood.is_cell_wet(Vector2i(7, 6)),
		"right 2F cabin stays strictly dry (0.0) under intact V-Edge + dry-3F air bridge")
	_check(_cell_fills_sum(merged, bridge_cells) == 0.0, "dry 3F bridge stays dry when left basin is only 50%% full")
	var wet_label_pos: Vector2 = view.get_water_label_position(merged.id)
	_check(wet_label_pos.y >= float(5 * cell_size) and wet_label_pos.y < float(7 * cell_size)
		and wet_label_pos.x >= float(4 * cell_size) and wet_label_pos.x < float(6 * cell_size),
		"wet 2F basin percentage label stays inside 2F effective coordinates")

	# 2) 高位溢流与守恒：继续向左舱注入超过 2F 容量的水，多余水量漫上 3F 并倾泻进 2F 右舱。
	fx.sync_now()
	var ship_total_before: float = _ship_water_total(flood)
	flood.add_cell_volume(Vector2i(4, 6), 8.0)
	var ship_total_after: float = _ship_water_total(flood)
	var right_overflow: float = _cell_fills_sum(merged, right_cells)
	var bridge_overflow: float = _cell_fills_sum(merged, bridge_cells)
	_check(right_overflow > 1.0, "excess water over the 3F overflow sill pours down into right 2F cabin")
	_check(bridge_overflow > 0.01, "overflow water wets the 3F bridge floor after left 2F fills")
	_check(absf(ship_total_after - (ship_total_before + 8.0)) <= 0.0005,
		"whole-ship total water conserved strictly during overflow (%.5f -> %.5f)" % [ship_total_before, ship_total_after])
	var left_top_after: float = merged.get_cell_fill(Vector2i(4, 5))
	_check(left_top_after > 0.99 and merged.get_cell_fill(Vector2i(4, 4)) > 0.0,
		"left basin filled to 2F top row before overflowing through 3F bridge")
	fx.advance(0.05)
	var active_pours: Array[Vector2i] = fx.get_active_pour_cells()
	_check(fx.get_active_pour_count() > 0 and active_pours.has(Vector2i(6, 5)),
		"overflow triggers the existing single-cell pouring stream at right ceiling opening (6,5)")

	# 3) 拆 V-Edge 横向平衡：新场景拆掉 2F 中间薄水密隔墙后左右水盆同高度持平。
	g = _spawn_game()
	ctl = g._controller
	flood = g._flood
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "V-Edge balance fixture builds 2F column %d" % x)
	_check(ctl._try_build_partition(Vector2i(6, 6)), "V-Edge balance fixture builds 2F partition")
	flood.set_level_at(Vector2i(4, 6), 50.0)
	var total_before_wall: float = _ship_water_total(flood)
	_check(ctl.remove_partition(Vector2i(6, 6)), "remove 2F V-Edge bulkhead")
	var balanced: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(6, 6))
	_check(balanced != null and balanced == flood.get_compartment_at(Vector2i(4, 6)),
		"removing V-Edge merges 2F left/right into one basin")
	if balanced != null:
		var left_bottom: float = balanced.get_cell_fill(Vector2i(4, 6))
		var right_bottom: float = balanced.get_cell_fill(Vector2i(6, 6))
		_check(left_bottom > 0.4 and is_equal_approx(left_bottom, right_bottom),
			"after removing V-Edge left/right water levels equalize horizontally (%.3f vs %.3f)" % [left_bottom, right_bottom])
		_check(is_equal_approx(balanced.get_cell_fill(Vector2i(4, 5)), balanced.get_cell_fill(Vector2i(6, 5))),
			"upper rows of left/right stay equal after V-Edge removal")
	_check(absf(_ship_water_total(flood) - total_before_wall) <= 0.0005, "V-Edge removal conserves total water")


func _test_basin_ui_label_and_support_badge_layout() -> void:
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var view: GridView = g._view
	var overlay: Node = g._support_overlay
	var cell_size: int = int(g._grid.cell_size)
	for x: int in [4, 5]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "UI fixture builds 2F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "UI fixture builds 3F column %d" % x)
	var three_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 4))
	_check(three_room != null and three_room != flood.get_compartment_at(Vector2i(4, 6)),
		"3F starts as an independent undersupported compartment")
	var badge_rect_before: Rect2 = overlay.get_floor_badge_rect(2)
	_check(badge_rect_before.size.x > 0.0 and badge_rect_before.size.y > 0.0,
		"undersupported 3F floor exposes a badge draw rect")
	# 3F 最左格同时存在 18% 水位标签与 结构欠支 角标：两外框严格不相交且净距 >= 4px。
	if three_room != null:
		flood.set_level_at(Vector2i(4, 4), 18.0)
		view.refresh_water()
		var label_pos: Vector2 = view.get_water_label_position(three_room.id)
		var label_rect: Rect2 = view.get_water_label_rect(three_room.id)
		var badge_rect: Rect2 = overlay.get_floor_badge_rect(2)
		_check(view.get_water_label_text(three_room.id) == "18%", "3F water label shows 18%% before badge avoidance check")
		_check(label_rect.size.x > 0.0 and badge_rect.size.x > 0.0, "3F water label and support badge both have draw rects")
		_check(not label_rect.intersects(badge_rect) and not badge_rect.grow(4.0).intersects(label_rect),
			"3F water label and structural shortfall badge rects do not overlap (gap >= 4px)")
		_check(label_pos.y >= float(3 * cell_size) and label_pos.y < float(5 * cell_size),
			"3F wet label remains anchored inside 3F cells")
	# 干舱连通 3F~4F 并合并 2F 有水盆地：2F 标签不得被拽上干燥高楼或飞出视野。
	if three_room != null:
		flood.set_level_at(Vector2i(4, 4), 0.0)
	for x: int in [4, 5]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 1)), "UI fixture builds 4F column %d" % x)
	flood.set_level_at(Vector2i(4, 6), 50.0)
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "UI fixture opens 2F ceiling to dry 3F")
	_check(ctl._try_toggle_floor(Vector2i(4, 2)), "UI fixture opens 3F ceiling to dry 4F")
	view.refresh_water()
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	_check(merged != null and merged == flood.get_compartment_at(Vector2i(4, 4))
		and merged == flood.get_compartment_at(Vector2i(4, 2)),
		"2F wet basin + dry 3F + dry 4F merge into one air-connected compartment")
	if merged != null:
		var wet_pos: Vector2 = view.get_water_label_position(merged.id)
		_check(wet_pos.y >= float(5 * cell_size) and wet_pos.y < float(7 * cell_size)
			and wet_pos.x >= float(4 * cell_size) and wet_pos.x < float(6 * cell_size),
			"2F wet basin percentage label stays in 2F effective coordinates after dry 3F~4F are connected")
		# 3F 干舱房间仍有自己的房间标注，且与 3F 结构欠支角标不重叠。
		var found_3f_label := false
		var badge_floor2: Rect2 = overlay.get_floor_badge_rect(2)
		var all_clear := badge_floor2.size.x > 0.0
		for info: Dictionary in view.get_water_basin_label_info(merged.id):
			var rect: Rect2 = info["rect"] as Rect2
			var pos: Vector2 = info["position"] as Vector2
			if (pos.y >= float(3 * cell_size) and pos.y < float(4 * cell_size)
					and pos.x >= float(4 * cell_size) and pos.x < float(6 * cell_size)):
				found_3f_label = true
				if rect.intersects(badge_floor2) or badge_floor2.grow(4.0).intersects(rect):
					all_clear = false
		_check(found_3f_label, "dry 3F room keeps its own water label at 3F leftmost cell")
		_check(all_clear, "3F dry room label and structural shortfall badge do not overlap after dry floors connect")


func _test_structural_support() -> void:
	var g: Node = _spawn_game()
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	var physics: ShipPhysics = ops.physics
	var hazards: HazardManager = g._hazards
	var rules: Dictionary = physics.get_support_config()
	var per_column: float = float(rules.get("required_per_column", 1.0))
	var under_weight: float = float(rules.get("undersupported_hole_weight", 1.45))
	var support_weight: float = float(rules.get("supported_hole_weight", 0.85))

	# 1~2 层天然免检。
	for x in [4, 5, 6]:
		_check(ops.apply_build_upper_deck(1, x), "build second-floor column %d" % x)
	_check(not physics.has_structural_shortfall(), "floors 0~1 are exempt from support checks")
	var deck1: M2DeckOps.DeckInfo = ops.get_decks()[1]
	var deck2: M2DeckOps.DeckInfo = ops.get_decks()[2]
	for x in [4, 5, 6]:
		_check(ops.apply_build_upper_deck(2, x), "build third-floor column %d" % x)
	_check(physics.is_floor_undersupported(2) and physics.get_required_support(2) == 3.0 * per_column
		and physics.get_provided_support(2) == 0.0, "3F with 3 columns and no supports enters shortfall state")
	var third_floor_cell := Vector2i(4, deck2.floor_row)
	_check(is_equal_approx(hazards.get_cell_bias_weight(third_floor_cell, &"leak"), under_weight),
		"undersupported 3F leak draw weight boosted by config multiplier")
	_check(is_equal_approx(hazards.get_cell_bias_weight(Vector2i(4, deck1.floor_row), &"leak"), 1.0),
		"2F leak weight remains unpenalized (exempt)")
	_check(hazards._candidate_leak_rows().has(deck2.floor_row), "3F floor cells join leak candidate rows")
	var readout: Label = g._hud.get_node("ShipReadout")
	_check(readout.text.contains(physics.get_support_badge()), "top bar shows structural shortfall badge")
	_check(g._support_overlay != null and g._support_overlay.get_floor_badge_count() == 1, "floor corner badge shows the shortfall floor")
	ctl.set_mode(BuildController.BuildMode.BUILD_UPPER)
	var preview: Dictionary = ctl.get_preview_state(Vector2i(7, deck2.floor_row))
	_check(String(preview.get("support_warning", "")) == physics.get_preview_shortfall_text(), "expansion preview warns about support shortfall without blocking")
	_check(ctl.get_preview_state(Vector2i(7, deck2.floor_row)).state != BuildController.PreviewState.BAD,
		"soft constraint does not block expansion")

	# 补足正下方支撑：欠支解除并切到 0.85x 稳固抗性。
	var support_cell := Vector2i(4, deck1.floor_row)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.select_block(&"keel_pillar_1x2"), "select support pillar card")
	_check(ctl.place_at(support_cell), "place support pillar below the third floor")
	_check(is_equal_approx(physics.get_floor_support_total(1), 3.0) and physics.get_provided_support(2) >= 3.0 * per_column,
		"support value aggregates from card field")
	_check(not physics.has_structural_shortfall(), "shortfall clears once support reaches requirement")
	_check(is_equal_approx(hazards.get_cell_bias_weight(third_floor_cell, &"leak"), support_weight),
		"stabilized high floor uses configured 0.85x leak resistance")
	_check(not readout.text.contains(physics.get_support_badge()), "top bar badge clears after stabilization")
	_check(g._support_overlay.get_floor_badge_count() == 0, "floor corner badge clears after stabilization")

	# 拆除支撑件：允许拆除并弹出轻量非阻塞提示，状态回退。
	var toast_messages: Array = []
	var toast_cb := func(message: String, _event_id: StringName) -> void:
		toast_messages.append(message)
	EventBus.event_toast.connect(toast_cb)
	_check(ctl.remove_at(support_cell), "support pillar can still be removed")
	EventBus.event_toast.disconnect(toast_cb)
	_check(physics.has_structural_shortfall() and physics.is_floor_undersupported(2), "shortfall returns after support removal")
	_check(toast_messages.has(physics.get_removed_support_warning()), "removing support emits a light non-blocking warning")
	_check(is_equal_approx(hazards.get_cell_bias_weight(third_floor_cell, &"leak"), under_weight),
		"leak weight returns to boosted value after removal")

	# 任意带 structural_support 字段的虚构卡带同样驱动承重（零 ID 硬编码）。
	var fixture: BlockDefinition = BlockCatalog._parse({
		"id": "fixture_baton3_beam", "display_name": "测试承重件", "size": [1, 1],
		"passable": true, "blocks_water": false, "structural_support": 4,
	})
	_check(fixture != null and is_equal_approx(fixture.structural_support, 4.0), "fictional support card parses structural_support")
	if fixture != null:
		g._flood._catalog[fixture.id] = fixture
		ctl._catalog[fixture.id] = fixture
		var fixture_id: int = grid.place_occupant(
			Vector2i(5, deck1.floor_row), Vector2i.ONE, false, 1.0, fixture.id,
			GridModel.SLOT_FLOOR_SOLID, fixture.traits)
		EventBus.grid_changed.emit()
		_check(fixture_id > 0 and is_equal_approx(physics.get_floor_support_total(1), 4.0), "fictional card contributes its own support value")
		_check(not physics.has_structural_shortfall(), "fictional support card resolves shortfall without code changes")
		grid.remove_occupant(fixture_id)
		EventBus.grid_changed.emit()
		_check(physics.has_structural_shortfall(), "removing fictional support card restores shortfall")


func _test_no_hardcoded_ids() -> void:
	var ids: Array[String] = []
	for path: String in ["res://data/blocks_data.json", "res://data/m2_config.json"]:
		_collect_ids(ConfigLoader.load_dict(path), ids)
	var catalog: Dictionary = BlockCatalog.load_all(
		ConfigLoader.BLOCKS_DATA_PATH,
		ConfigLoader.load_dict("res://data/m2_config.json").get("blocks", {}),
		_all_extras())
	for id: StringName in catalog:
		ids.append(String(id))
	var crew_registry: CrewCardRegistry = CrewCardRegistry.new()
	crew_registry.load_from_file()
	for card: Dictionary in crew_registry.get_all_cards():
		ids.append(str(card.get("id", "")))
	var hits: Array[String] = []
	for directory: String in ["res://core", "res://entities"]:
		for path: String in _gd_files(directory):
			var source: String = FileAccess.get_file_as_string(path)
			for id: String in ids:
				if id == "":
					continue
				var quoted_a: String = "\"" + id + "\""
				var quoted_b: String = "&\"" + id + "\""
				if source.contains(quoted_a) or source.contains(quoted_b):
					hits.append("%s:%s" % [path, id])
	_check(ids.size() > 10, "audit collected real block/crew ids")
	_check(hits.is_empty(), "no hardcoded concrete block/crew IDs in core/entities (%s)" % str(hits.slice(0, 4)))
	var staging_hits: Array[String] = []
	for directory: String in ["res://core", "res://entities", "res://scenes"]:
		for path: String in _gd_files(directory):
			if FileAccess.get_file_as_string(path).contains("TouhouArk_ArtStaging"):
				staging_hits.append(path)
	_check(staging_hits.is_empty(), "runtime code never references the forbidden art staging directory")
	# 早期四名船员的卡片身高缩放保持基线，未在本轮改动。
	var early_scales: Dictionary = {"reimu": 1.0, "marisa": 1.0, "nitori": 0.90, "murasa": 1.0}
	for card_id: String in early_scales:
		var card: Dictionary = crew_registry.get_card(StringName(card_id))
		_check(not card.is_empty() and is_equal_approx(float(card.get("visual_scale", 0.0)), float(early_scales[card_id])),
			"early crew %s visual_scale unchanged" % card_id)
	var wave3_files: Array[String] = []
	for directory: String in ["res://data/events", "res://assets/sprites/events"]:
		for path: String in _all_files(directory):
			var lower: String = path.to_lower()
			if lower.contains("wave3") or lower.contains("wave_3"):
				wave3_files.append(path)
	_check(wave3_files.is_empty(), "no Wave 3A/3B event cards or illustrations were added")


func _collect_ids(data: Variant, out: Array[String]) -> void:
	if data is Dictionary:
		var dictionary: Dictionary = data
		if dictionary.get("id", null) is String:
			out.append(str(dictionary.id))
		for key: Variant in dictionary.keys():
			_collect_ids(dictionary[key], out)
	elif data is Array:
		for value: Variant in data:
			_collect_ids(value, out)


func _all_extras() -> Array:
	var data: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var extras: Array = (data.get("blocks_extra", []) as Array).duplicate(true)
	var milestone: Variant = BlockCatalog.furniture_data().get("milestone_blocks", [])
	if milestone is Array:
		extras.append_array(milestone)
	return extras


func _gd_files(directory: String) -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(directory)
	if dir == null:
		return result
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var path: String = directory.path_join(name)
		if dir.current_is_dir():
			result.append_array(_gd_files(path))
		elif name.get_extension() == "gd":
			result.append(path)
		name = dir.get_next()
	dir.list_dir_end()
	return result


func _all_files(directory: String) -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(directory)
	if dir == null:
		return result
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var path: String = directory.path_join(name)
		if dir.current_is_dir():
			result.append_array(_all_files(path))
		else:
			result.append(path)
		name = dir.get_next()
	dir.list_dir_end()
	return result
