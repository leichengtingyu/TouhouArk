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
	_test_ornament_seam_alignment()
	_test_water_fx()
	_test_pour_sources_follow_opened_h_edges()
	_test_open_h_edge_gravity_refill()
	_test_multideck_gravity_cascade()
	_test_permeable_platform_gravity()
	_test_local_drain_basin_isolation()
	_test_continuous_gravity_pour_fx()
	_test_water_fx_retarget_and_cleanup()
	_test_basin_inverted_u_and_overflow()
	_test_basin_ui_label_and_support_badge_layout()
	_test_support_badge_fixed_to_real_floor()
	_test_dual_basin_primary_gravity_drop()
	_test_multideck_dry_group_unique_zero_badge()
	_test_unique_cabin_badge_bus()
	await _test_badge_topology_cache_cleanup()
	_test_badge_camera_anchor()
	_test_badge_fixed_order_and_gap()
	_test_remove_partition_hover_consistency()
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

	# 底龙骨：2× 高清横向无缝平铺段整张绘制（不再裁切放大 batch1 旧图），并与暗暖色调融合。
	var edges: CabinEdgesView = g._view.edges
	_check_keel_hd(g, "single-layer")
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

	# 底龙骨：2× 高清横向无缝平铺段整张绘制、20~24px，并与船首/船尾底缘衔接。
	var edges: CabinEdgesView = view.edges
	_check(edges != null and edges.keel != null, "hull_keel texture loaded")
	if edges != null and edges.keel != null:
		_check(CabinEdgesView.KEEL_HEIGHT >= 20.0 and CabinEdgesView.KEEL_HEIGHT <= 24.0, "keel thickness within 20~24px")
		_check(edges.keel_rect(5).size.y >= 20.0 and edges.keel_rect(5).size.y <= 24.0, "keel render height within 20~24px")
		_check_keel_hd(g, "visual")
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

	# 外挂绘制矩形：高度恒为 140 + KEEL_HEIGHT，宽度按贴图自然宽高比等比换算，接缝侧边缘固定（不再硬编码 152×160）。
	var rect_ok: bool = true
	for is_bow: bool in [true, false]:
		var local_rect: Rect2 = g.hull.call("_ornament_local_rect", is_bow)
		var side_texture: Texture2D = g.hull.bow_texture if is_bow else g.hull.stern_texture
		var tex_size := Vector2(side_texture.get_width(), side_texture.get_height())
		var seam_x: float = local_rect.end.x if not is_bow else local_rect.position.x
		var seam_expect: float = float(g.hull.UNIT) if not is_bow else -float(g.hull.UNIT)
		var side_ok: bool = (is_equal_approx(local_rect.size.x / local_rect.size.y, tex_size.x / tex_size.y)
			and is_equal_approx(local_rect.size.y, 140.0 + CabinEdgesView.KEEL_HEIGHT)
			and is_equal_approx(local_rect.position.y, -140.0)
			and is_equal_approx(seam_x, seam_expect))
		rect_ok = rect_ok and side_ok
	_check(rect_ok, "ornament draw rect keeps the texture aspect ratio at height 140 + KEEL_HEIGHT with a fixed seam edge")

	# 外挂吃水刻度 UV 归一化：同一逻辑坐标在 1×（逻辑尺寸）与 2×（实际贴图）下映射到同一 UV，且无越界采样。
	var uv_map_ok: bool = true
	var uv_bounds_ok: bool = true
	for is_bow: bool in [true, false]:
		var uv_texture: Texture2D = g.hull.bow_texture if is_bow else g.hull.stern_texture
		var uv_tex_size := Vector2(uv_texture.get_width(), uv_texture.get_height())
		for probe: Vector2 in [Vector2(17, -2), Vector2(17, -62), Vector2(-36, -2), Vector2(-36, -62), Vector2(0, -40)]:
			var uv: Vector2 = g.hull.get_draft_mark_uv(is_bow, probe)
			var px1: Vector2 = g.hull.get_draft_mark_source_pixel(is_bow, probe, uv_tex_size * 0.5)
			var px2: Vector2 = g.hull.get_draft_mark_source_pixel(is_bow, probe, uv_tex_size)
			if not uv.is_equal_approx(px1 / (uv_tex_size * 0.5)) or not uv.is_equal_approx(px2 / uv_tex_size):
				uv_map_ok = false
			if not px2.is_equal_approx(px1 * 2.0):
				uv_map_ok = false
			if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
				uv_bounds_ok = false
	_check(uv_map_ok, "draft mark UV mapping is resolution independent for 1x and 2x textures")
	_check(uv_bounds_ok, "draft mark UV probes stay in normalized bounds")
	# 船尾取样含 STERN_INNER_TUCK_PX 原点偏移：期望 UV 按贴图自然宽度独立推算。
	var stern_texture: Texture2D = g.hull.stern_texture
	var stern_tex_size := Vector2(stern_texture.get_width(), stern_texture.get_height())
	var stern_width: float = (140.0 + CabinEdgesView.KEEL_HEIGHT) * stern_tex_size.x / stern_tex_size.y
	var tuck: float = float(g.hull.STERN_INNER_TUCK_PX)
	var expected_stern_uv := Vector2(
		(-36.0 - tuck - (float(g.hull.UNIT) - stern_width)) / stern_width,
		(-2.0 + 140.0) / (140.0 + CabinEdgesView.KEEL_HEIGHT))
	_check(g.hull.get_draft_mark_uv(false, Vector2(-36, -2)).is_equal_approx(expected_stern_uv),
		"stern draft mark sampling includes STERN_INNER_TUCK_PX origin offset")
	# 1× 与 2× 船壳贴图（同一不透明占位形状）下，吃水刻度 alpha 采样结论一致，且越界像素被拒绝。
	var original_alpha_images: Dictionary = g.hull._hull_alpha_images.duplicate()
	var sample_probes: Array = [Vector2(0, -40), Vector2(17, -2), Vector2(60, -50), Vector2(-36, -2), Vector2(-70, -130), Vector2(1000, -50)]
	var samples: Array = []
	for pass_index: int in 2:
		var pass_samples: Array[bool] = []
		for is_bow: bool in [true, false]:
			var side_texture: Texture2D = g.hull.bow_texture if is_bow else g.hull.stern_texture
			var full_size := Vector2i(side_texture.get_width(), side_texture.get_height())
			g.hull.call("_cache_hull_alpha", is_bow, _make_draft_probe_texture(full_size / 2 if pass_index == 0 else full_size))
		for is_bow: bool in [true, false]:
			for probe: Vector2 in sample_probes:
				pass_samples.append(g.hull.is_draft_mark_inside_hull(is_bow, probe))
		samples.append(pass_samples)
	g.hull._hull_alpha_images = original_alpha_images
	_check(samples[0] == samples[1], "draft mark alpha sampling matches between 1x and 2x hull textures")
	_check(samples[1][0] and not samples[1][5],
		"draft mark sampling resolves in-bounds opaque interior and rejects out-of-bounds pixels at 2x")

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
	var dry_center: Vector2 = dry_origin + (Vector2(low_window) + Vector2(0.5, 0.5 + float(grid.top_extent))) * float(cell_size)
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
	var full_center: Vector2 = full_origin + (Vector2(low_window) + Vector2(0.5, 0.5 + float(grid.top_extent))) * float(cell_size)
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
	# 24.7 授权同步：欠支门槛上调至 4F+（deck_index >= 3），3F 免欠支；徽章/水位标签布局改以 4F 欠支层验证。
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var view: GridView = g._view
	var overlay: Node = g._support_overlay
	var cell_size: int = int(g._grid.cell_size)
	for x: int in [4, 5]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "UI fixture builds 2F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "UI fixture builds 3F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 1)), "UI fixture builds 4F column %d" % x)
	flood.rebuild_topology()
	var four_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 2))
	_check(four_room != null and four_room != flood.get_compartment_at(Vector2i(4, 4))
		and four_room != flood.get_compartment_at(Vector2i(4, 6)),
		"4F starts as an independent undersupported compartment; 3F stays exempt")
	_check(overlay.get_floor_badge_rect(2).size.x <= 0.0, "exempt 3F floor never exposes a shortfall badge")
	var badge_rect_before: Rect2 = overlay.get_floor_badge_rect(3)
	_check(badge_rect_before.size.x > 0.0 and badge_rect_before.size.y > 0.0,
		"undersupported 4F floor exposes a badge draw rect")
	# 4F 最左格同时存在 18% 水位标签与外侧 结构欠支 徽章：外框严格不相交，徽章固定在船体主外墙右外沿 +8px。
	if four_room != null:
		# 4F 层高于默认取景上沿：将镜头抬到 4.5 层高度，保证 4F/2F 水位标签均在可见安全区内。
		g._camera.position = Vector2(6.0 * float(cell_size), 4.5 * float(cell_size))
		g._camera.zoom = Vector2.ONE
		flood.set_level_at(Vector2i(4, 2), 18.0)
		view.refresh_water()
		var label_pos: Vector2 = view.get_water_label_position(four_room.id)
		var label_rect: Rect2 = view.get_water_label_rect(four_room.id)
		var badge_rect: Rect2 = overlay.get_floor_badge_rect(3)
		var hull_right_4f: float = _hull_outer_right_edge_px(g, 3)
		_check(view.get_water_label_text(four_room.id) == "18%", "4F water label shows 18%% before badge avoidance check")
		_check(label_rect.size.x > 0.0 and badge_rect.size.x > 0.0, "4F water label and support badge both have draw rects")
		_check(not label_rect.intersects(badge_rect) and not badge_rect.grow(6.0).intersects(label_rect),
			"4F water label and structural shortfall badge rects do not overlap")
		_check(absf(badge_rect.position.x - (hull_right_4f + 8.0)) <= 0.01 and badge_rect.position.x > label_rect.end.x + 6.0,
			"structural shortfall badge anchors at 4F hull outer wall right edge + 8px outside the ship")
		_check(badge_rect.position.x >= hull_right_4f + 8.0 - 0.01,
			"4F structural shortfall badge stays completely outside the hull")
		var band_center_y_4f: float = (float(1 * cell_size) + float(3 * cell_size)) * 0.5
		_check(absf((badge_rect.position.y + badge_rect.size.y * 0.5) - band_center_y_4f) <= 0.75,
			"4F structural shortfall badge is vertically centered on the real 4F band")
		_check(label_pos.y >= float(1 * cell_size) and label_pos.y < float(3 * cell_size),
			"4F wet label remains anchored inside 4F cells")
	# 上下打通的 2F 湿盆 + 3F/4F 干燥扩展层只有一个低盆归属：全组仅保留唯一百分比标签并锚定真实有水格。
	if four_room != null:
		flood.set_level_at(Vector2i(4, 2), 0.0)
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
		var infos: Array[Dictionary] = view.get_water_basin_label_info(merged.id)
		_check(infos.size() == 1, "merged 2F wet + dry 3F/4F shows exactly one unique percentage label (got %d)" % infos.size())
		var has_wet_anchor := false
		var has_required_fields := true
		for info: Dictionary in infos:
			if not (info.has("display_group_key") and info.has("anchor_cell") and info.has("wet")
					and info.has("floor_indices") and info.has("generation")):
				has_required_fields = false
			var anchor_cell: Vector2i = info.get("anchor_cell", Vector2i(-1, -1)) as Vector2i
			if bool(info.get("wet", false)) and anchor_cell.y >= 5 and anchor_cell.y < 7:
				has_wet_anchor = true
		_check(has_required_fields, "display group label info exposes display_group_key/anchor_cell/wet/floor_indices/generation")
		_check(has_wet_anchor, "unique merged label anchors at a real wet cell on 2F")
		var merged_label_rect: Rect2 = view.get_water_label_rect(merged.id)
		var badge_after: Rect2 = overlay.get_floor_badge_rect(3)
		var hull_right_after: float = _hull_outer_right_edge_px(g, 3)
		_check(badge_after.size.x > 0.0 and not merged_label_rect.intersects(badge_after)
			and absf(badge_after.position.x - (hull_right_after + 8.0)) <= 0.01
			and overlay.get_floor_badge_rect(2).size.x <= 0.0,
			"merged unique label and 4F structural badge never overlap; badge stays fixed outside 4F hull edge")


func _test_support_badge_fixed_to_real_floor() -> void:
	# 24.7 授权同步：3F 免欠支、4F（deck_index=3）为唯一可欠支层；原 3F/4F 双徽章夹具同步为 4F 单徽章全量校验。
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var view: GridView = g._view
	var overlay: Node = g._support_overlay
	var fx: Node = g._water_fx
	var ops: M2DeckOps = g._ops
	var cs: float = float(g._grid.cell_size)
	for x: int in [4, 5]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "support floor fixture builds 2F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "support floor fixture builds 3F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 1)), "support floor fixture builds 4F column %d" % x)
	var shortfall_floors: Array[int] = ops.physics.get_structural_shortfall_floors()
	_check(shortfall_floors == [3] and not ops.physics.is_floor_undersupported(2),
		"support floor fixture has real shortfall only on 4F(3) while 3F(2) is exempt")
	_check(overlay.get_floor_badge_count() == 1, "the single real shortfall floor exposes one outside badge")
	var entries: Array[Dictionary] = overlay.get_floor_badge_entries()
	_check(entries.size() == 1, "shortfall badge entries contain one badge per shortfall floor (got %d)" % entries.size())
	var floor_entry_count: Dictionary = {}
	for entry: Dictionary in entries:
		var fi: int = int(entry.get("floor_index", -1))
		floor_entry_count[fi] = int(floor_entry_count.get(fi, 0)) + 1
	_check(int(floor_entry_count.get(3, 0)) == 1 and int(floor_entry_count.get(2, 0)) == 0,
		"only 4F draws one structural shortfall badge; exempt 3F draws none")
	var rect_3f: Rect2 = overlay.get_floor_badge_rect(2)
	var rect_4f: Rect2 = overlay.get_floor_badge_rect(3)
	var hull_right_4f: float = _hull_outer_right_edge_px(g, 3)
	_check(rect_3f.size.x <= 0.0, "3F exempt floor receives no structural shortfall badge")
	_check(rect_4f.size.x > 0.0 and absf(rect_4f.position.x - (hull_right_4f + 8.0)) <= 0.01,
		"4F shortfall badge anchors at 4F hull outer right edge + 8px")
	_check(absf((rect_4f.position.y + rect_4f.size.y * 0.5) - (2.0 * cs)) <= 0.75,
		"4F shortfall badge vertically centers on real 4F floor band")
	_check(overlay.get_floor_badge_rect(0).size.x <= 0.0 and overlay.get_floor_badge_rect(1).size.x <= 0.0,
		"exempt lower floors 1F/2F never receive a structural shortfall badge")

	# 2F/3F/4F 打通并把水全部排空到 1F：4F 欠支徽章仍留在 4F 外侧，不随水盆跑去 1F。
	_check(ctl._try_toggle_floor(Vector2i(4, 2)), "support floor fixture opens 4F->3F ceiling hole")
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "support floor fixture opens 3F->2F ceiling hole")
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "support floor fixture opens 2F->1F ceiling hole")
	_check(g._grid.open_floors.has(Vector2i(4, 4)) and g._grid.open_floors.has(Vector2i(4, 2)),
		"3F/4F floors stay opened through the drain")
	fx.sync_now()
	flood.add_cell_volume(Vector2i(4, 1), 3.0)
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	_check(merged != null and merged == flood.get_compartment_at(Vector2i(4, 1)),
		"3F/4F and 1F form one air-connected compartment for the drain")
	view.refresh_water()
	var upper_sum: float = 0.0
	if merged != null:
		for x in [4, 5]:
			for y in [1, 2, 3, 4]:
				upper_sum += merged.get_cell_fill(Vector2i(x, y))
	_check(upper_sum <= 0.0005, "3F/4F drain completely dry into 1F (upper sum %.5f)" % upper_sum)
	_check(absf(_cell_fills_sum(merged, [Vector2i(4, 8), Vector2i(5, 8), Vector2i(6, 8), Vector2i(7, 8)]) - 3.0) <= 0.0005,
		"drained water volume settles in 1F")
	var rect_3f_after: Rect2 = overlay.get_floor_badge_rect(2)
	var rect_4f_after: Rect2 = overlay.get_floor_badge_rect(3)
	_check(rect_4f_after == rect_4f and rect_4f_after.size.x > 0.0 and rect_4f_after.position.x >= hull_right_4f + 8.0 - 0.01,
		"4F shortfall badge stays fixed outside 4F after draining water to 1F")
	_check(rect_3f_after.size.x <= 0.0, "exempt 3F floor never gains a badge after draining water to 1F")
	_check(overlay.get_floor_badge_rect(0).size.x <= 0.0,
		"structural shortfall badge never migrates down to 1F with the basin")
	var indoor_labels: Array[Rect2] = view.get_water_label_rects()
	_check(not indoor_labels.is_empty(), "drained 1F still shows its visible percentage label")
	var overlap_found := false
	for indoor_rect: Rect2 in indoor_labels:
		if indoor_rect.intersects(rect_4f_after):
			overlap_found = true
	for row: Dictionary in view.get_cabin_badge_rows():
		var main_rect: Rect2 = row.get("main_rect", Rect2()) as Rect2
		var buffer_rect: Rect2 = row.get("buffer_rect", Rect2()) as Rect2
		if main_rect.size.x > 0.0 and main_rect.intersects(rect_4f_after):
			overlap_found = true
		if buffer_rect.size.x > 0.0 and buffer_rect.intersects(rect_4f_after):
			overlap_found = true
	_check(not overlap_found, "all indoor water/overload badge rects strictly disjoint from outside 4F support badge")


func _test_dual_basin_primary_gravity_drop() -> void:
	# 4F 左侧开洞放水 → 经干燥 3F 中转层正下方直落 2F 左盆；2F 中间完好 V-Edge 隔开右盆。
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var fx: Node = g._water_fx
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "dual-basin fixture builds 2F column %d" % x)
	_check(ctl._try_build_partition(Vector2i(6, 6)), "dual-basin fixture builds 2F waterproof V-Edge at seam 6")
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "dual-basin fixture builds 3F column %d" % x)
	for x: int in [4, 5]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 1)), "dual-basin fixture builds 4F left column %d" % x)
	_check(ctl._try_toggle_floor(Vector2i(4, 2)), "dual-basin fixture opens 4F left hole")
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "dual-basin fixture opens 3F->2F left hole")
	_check(ctl._try_toggle_floor(Vector2i(6, 4)), "dual-basin fixture opens 3F->2F right hole")
	_check(g._grid.bulkheads.has(Vector2i(6, 6)), "dual-basin fixture keeps 2F V-Edge intact")
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	_check(merged != null and merged == flood.get_compartment_at(Vector2i(6, 6))
		and merged == flood.get_compartment_at(Vector2i(4, 1)),
		"2F left/right + dry 3F + 4F share one air-connected compartment")
	if merged == null:
		return
	var left_cells: Array = [Vector2i(4, 5), Vector2i(4, 6), Vector2i(5, 5), Vector2i(5, 6)]
	var right_cells: Array = [Vector2i(6, 5), Vector2i(6, 6), Vector2i(7, 5), Vector2i(7, 6)]
	var bridge_cells: Array = [
		Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3),
		Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4), Vector2i(7, 4),
	]
	fx.sync_now()

	# 1) 少量水（2.5 < 2F 左盆容量 4.0）：必须全部落入 2F 左盆，右盆严格 0.0，3F 中转层保持干燥。
	flood.add_cell_volume(Vector2i(4, 1), 2.5)
	var total_small: float = _ship_water_total(flood)
	var left_small: float = _cell_fills_sum(merged, left_cells)
	var right_small: float = _cell_fills_sum(merged, right_cells)
	var bridge_small: float = _cell_fills_sum(merged, bridge_cells)
	_check(absf(left_small - 2.5) <= 0.0005, "small 4F drop lands entirely in 2F left basin (got %.4f)" % left_small)
	_check(right_small == 0.0, "2F right basin remains strictly 0.0 for small drop (got %.4f)" % right_small)
	_check(bridge_small <= 0.0005, "dry 3F transfer layer stays dry under small drop (got %.4f)" % bridge_small)
	_check(absf(total_small - 2.5) <= 0.0005, "small dual-basin drop conserves total water (got %.5f)" % total_small)
	fx.advance(0.05)
	var small_pours: Array[Vector2i] = fx.get_active_pour_cells()
	_check(small_pours.has(Vector2i(4, 5)) and not small_pours.has(Vector2i(6, 5)),
		"small drop only pours at left opening, never at right opening")

	# 2) 加大水量（再注 5.5，总量 8.0 = 左盆 4.0 + 右盆 4.0）：超过左盆容量的多余水量才经 3F 溢流进入右盆。
	fx.sync_now()
	flood.add_cell_volume(Vector2i(4, 1), 5.5)
	var total_big: float = _ship_water_total(flood)
	var left_big: float = _cell_fills_sum(merged, left_cells)
	var right_big: float = _cell_fills_sum(merged, right_cells)
	_check(absf(left_big - 4.0) <= 0.0005, "2F left basin fills to 100%% before any overflow (got %.4f)" % left_big)
	_check(right_big > 0.0 and absf(right_big - 4.0) <= 0.0005,
		"excess beyond 2F left capacity overflows into 2F right basin (got %.4f)" % right_big)
	_check(absf(total_big - 8.0) <= 0.0005 and absf(total_big - (total_small + 5.5)) <= 0.0005,
		"whole-ship total water strictly conserved through overflow (%.5f -> %.5f)" % [total_small, total_big])
	var pending: Dictionary = flood._pending_water_transfers as Dictionary
	var right_event: Dictionary = pending.get(Vector2i(6, 4), {}) as Dictionary
	_check(not right_event.is_empty() and StringName(right_event.get("kind", &"")) == &"overflow"
		and float(right_event.get("volume", 0.0)) > 0.0,
		"right opening (6,4) records a real overflow water transfer event")
	fx.advance(0.05)
	var big_pours: Array[Vector2i] = fx.get_active_pour_cells()
	_check(big_pours.has(Vector2i(6, 5)),
		"overflow plays the pour stream at the right ceiling opening (6,5)")


func _test_multideck_dry_group_unique_zero_badge() -> void:
	# 局部多层纯干燥连通组（2F+3F+4F 打通、全干）与独立干燥 1F：各自仅显示唯一 0% 标签。
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var view: GridView = g._view
	var cs: float = float(g._grid.cell_size)
	for x: int in [4, 5]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "dry group fixture builds 2F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "dry group fixture builds 3F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 1)), "dry group fixture builds 4F column %d" % x)
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "dry group fixture opens 3F->2F floor")
	_check(ctl._try_toggle_floor(Vector2i(4, 2)), "dry group fixture opens 4F->3F floor")
	_frame_whole_ship(g)
	view.refresh_water()
	var tower: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 3))
	_check(tower != null and tower == flood.get_compartment_at(Vector2i(4, 6))
		and tower == flood.get_compartment_at(Vector2i(4, 1)),
		"2F+3F+4F dry floors merge into one air-connected multi-deck compartment")
	_check(tower != flood.get_compartment_at(Vector2i(4, 8)),
		"1F dry room remains an independent dry compartment")
	if tower != null:
		_check(tower.display_groups.size() == 1, "multi-deck dry connected group produces exactly one display group (got %d)" % tower.display_groups.size())
		if tower.display_groups.size() == 1:
			var grp: FloodSystem.WaterDisplayGroup = tower.display_groups[0]
			_check(grp.wet_cells.is_empty() and grp.level == 0.0,
				"multi-deck dry display group is completely dry (0%%)")
			_check(grp.floor_indices.size() == 3 and grp.floor_indices.has(1)
				and grp.floor_indices.has(2) and grp.floor_indices.has(3),
				"multi-deck dry display group spans 2F/3F/4F floor indices")
	var tower_label_pos := Vector2(float(4 * int(cs)) + 6.0, float(1 * int(cs)) + 6.0)
	var labels: Array[Label] = _visible_percent_labels(view)
	_check(labels.size() == 2, "dry 1F and dry 2F~4F groups show exactly two 0%% labels total (got %d)" % labels.size())
	var zero_total := 0
	var tower_zero_at_anchor := 0
	for label: Label in labels:
		if label.text == "0%":
			zero_total += 1
			if label.position.distance_to(tower_label_pos) <= 0.5:
				tower_zero_at_anchor += 1
	_check(zero_total == 2 and tower_zero_at_anchor == 1,
		"multi-deck dry group shows exactly one 0%% anchored at its visible top-left cell (4,1)")
	_check(_direct_label_children(view).size() == labels.size(),
		"no stale or hidden label remains in the badge layer for dry groups")
	var child_count_before: int = _direct_label_children(view).size()
	var stable := true
	for _i in 4:
		view.refresh_water()
		var refreshed: Array[Label] = _visible_percent_labels(view)
		var anchor_found := false
		for label: Label in refreshed:
			if label.text == "0%" and label.position.distance_to(tower_label_pos) <= 0.5:
				anchor_found = true
		if refreshed.size() != 2 or not anchor_found or _direct_label_children(view).size() != child_count_before:
			stable = false
	_check(stable, "multi-deck dry group unique 0%% badge stays stable and anchored across repeated refreshes")
	# 视野只覆盖 3F 时：同类 0% 仍稳定锚定在视野内最左上角有效格 (4,3)，不丢失、不重复。
	g._camera.position = Vector2(6.0 * cs, 4.5 * cs)
	g._camera.zoom = Vector2(4.0, 4.0)
	view.refresh_water()
	var zoomed_labels: Array[Label] = _visible_percent_labels(view)
	var zoomed_anchor := Vector2(float(4 * int(cs)) + 6.0, float(3 * int(cs)) + 6.0)
	var zoomed_anchor_found := false
	var zoomed_zero_count := 0
	for label: Label in zoomed_labels:
		if label.text == "0%":
			zoomed_zero_count += 1
			if label.position.distance_to(zoomed_anchor) <= 0.5:
				zoomed_anchor_found = true
	_check(zoomed_zero_count == 1 and zoomed_anchor_found,
		"multi-deck dry group 0%% re-anchors to visible top-left cell (4,3) without duplication")
	_frame_whole_ship(g)
	view.refresh_water()
	# 打通 2F->1F 后全船成为一个纯干连通组：只保留唯一 0%，绝无旧标签残影或重复。
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "dry group fixture opens 2F->1F floor")
	view.refresh_water()
	var whole_texts: Array[String] = _visible_percent_texts(view)
	_check(whole_texts.size() == 1 and whole_texts[0] == "0%",
		"whole-ship dry connected group shows exactly one 0%% badge (got %s)" % str(whole_texts))
	_check(_direct_label_children(view).size() == _visible_percent_labels(view).size(),
		"whole-ship dry merge leaves no stale label child behind")


func _test_structural_support() -> void:
	# 24.7 授权同步：欠支门槛上调至 4F+（deck_index >= 3），3F 免欠支；4F 欠支/权重/补柱/拆柱/虚构卡覆盖保持。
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

	# 1~3 层天然免检。
	for x in [4, 5, 6, 7]:
		_check(ops.apply_build_upper_deck(1, x), "build second-floor column %d" % x)
	_check(not physics.has_structural_shortfall(), "floors 0~1 are exempt from support checks")
	var deck1: M2DeckOps.DeckInfo = ops.get_decks()[1]
	var deck2: M2DeckOps.DeckInfo = ops.get_decks()[2]
	var deck3: M2DeckOps.DeckInfo = ops.get_decks()[3]
	for x in [4, 5, 6, 7]:
		_check(ops.apply_build_upper_deck(2, x), "build third-floor column %d" % x)
	_check(not physics.has_structural_shortfall() and not physics.is_floor_undersupported(2)
		and is_zero_approx(physics.get_required_support(2)), "3F with 4 columns and no supports stays exempt (no shortfall)")
	for x in [4, 5, 6, 7]:
		_check(ops.apply_build_upper_deck(3, x), "build fourth-floor column %d" % x)
	_check(physics.is_floor_undersupported(3) and physics.get_required_support(3) == 4.0 * per_column
		and physics.get_provided_support(3) == 0.0, "4F with 4 columns and no supports enters shortfall state")
	var fourth_floor_cell := Vector2i(4, deck3.floor_row)
	_check(is_equal_approx(hazards.get_cell_bias_weight(fourth_floor_cell, &"leak"), under_weight),
		"undersupported 4F leak draw weight boosted by config multiplier")
	_check(is_equal_approx(hazards.get_cell_bias_weight(Vector2i(4, deck2.floor_row), &"leak"), 1.0),
		"3F leak weight remains unpenalized (exempt)")
	_check(is_equal_approx(hazards.get_cell_bias_weight(Vector2i(4, deck1.floor_row), &"leak"), 1.0),
		"2F leak weight remains unpenalized (exempt)")
	_check(hazards._candidate_leak_rows().has(deck3.floor_row) and hazards._candidate_leak_rows().has(deck2.floor_row),
		"4F and 3F floor cells join leak candidate rows")
	var readout: Label = g._hud.get_node("ShipReadout")
	_check(readout.text.contains(physics.get_support_badge()), "top bar shows structural shortfall badge")
	_check(g._support_overlay != null and g._support_overlay.get_floor_badge_count() == 1, "floor corner badge shows the shortfall floor")
	ctl.set_mode(BuildController.BuildMode.BUILD_UPPER)
	var preview: Dictionary = ctl.get_preview_state(Vector2i(8, deck3.floor_row))
	_check(String(preview.get("support_warning", "")) == physics.get_preview_shortfall_text(), "expansion preview warns about support shortfall without blocking")
	_check(ctl.get_preview_state(Vector2i(8, deck3.floor_row)).state != BuildController.PreviewState.BAD,
		"soft constraint does not block expansion")

	# 在 3F 内侧无舷窗列（5、6 列）补 1 根龙骨柱（支撑 3 < 4F 需求 4）仍欠支；再补第 2 根（累计 6 >= 4）欠支解除并切到 0.85x 稳固抗性。
	var support_cell := Vector2i(5, deck2.floor_row)
	var support_cell_2 := Vector2i(6, deck2.floor_row)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	_check(ctl.select_block(&"keel_pillar_1x2"), "select support pillar card")
	_check(ctl.place_at(support_cell), "place first support pillar on 3F below the fourth floor")
	_check(is_equal_approx(physics.get_floor_support_total(2), 3.0) and is_equal_approx(physics.get_provided_support(3), 3.0)
		and physics.is_floor_undersupported(3), "first pillar provides 3 < 4 so 4F remains undersupported")
	_check(ctl.place_at(support_cell_2), "place second support pillar on 3F below the fourth floor")
	_check(is_equal_approx(physics.get_floor_support_total(2), 6.0) and physics.get_provided_support(3) >= 4.0 * per_column,
		"support value aggregates from card field")
	_check(not physics.has_structural_shortfall(), "shortfall clears once support reaches requirement")
	_check(is_equal_approx(hazards.get_cell_bias_weight(fourth_floor_cell, &"leak"), support_weight),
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
	_check(physics.has_structural_shortfall() and physics.is_floor_undersupported(3), "shortfall returns after support removal")
	_check(toast_messages.has(physics.get_removed_support_warning()), "removing support emits a light non-blocking warning")
	_check(is_equal_approx(hazards.get_cell_bias_weight(fourth_floor_cell, &"leak"), under_weight),
		"leak weight returns to boosted value after removal")
	# 清掉第二根柱回到 0 支撑，再用虚构承重卡验证零 ID 硬编码。
	_check(ctl.remove_at(support_cell_2), "remove remaining support pillar (0 support)")
	_check(physics.has_structural_shortfall() and is_equal_approx(physics.get_floor_support_total(2), 0.0),
		"shortfall persists with zero support")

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
			Vector2i(4, deck2.floor_row), Vector2i.ONE, false, 1.0, fixture.id,
			GridModel.SLOT_FLOOR_SOLID, fixture.traits)
		EventBus.grid_changed.emit()
		_check(fixture_id > 0 and is_equal_approx(physics.get_floor_support_total(2), 4.0), "fictional card contributes its own support value")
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


# ============================================================
# 4.5A 水体 / FX / 唯一角标总线 / 拆除悬停 回归
# ============================================================

func _visible_percent_labels(view: GridView) -> Array[Label]:
	var result: Array[Label] = []
	if view == null or view._water_label_layer == null:
		return result
	for child: Node in view._water_label_layer.get_children():
		if child is Label:
			var label := child as Label
			if is_instance_valid(label) and label.visible and label.text.ends_with("%"):
				result.append(label)
	return result


func _visible_percent_texts(view: GridView) -> Array[String]:
	var result: Array[String] = []
	for label: Label in _visible_percent_labels(view):
		result.append(label.text)
	return result


func _direct_label_children(view: GridView) -> Array[Label]:
	var result: Array[Label] = []
	if view == null or view._water_label_layer == null:
		return result
	for child: Node in view._water_label_layer.get_children():
		if child is Label:
			result.append(child as Label)
	return result


func _local_to_viewport_point(g: Node, local_point: Vector2) -> Vector2:
	var vp_size: Vector2 = g._view.get_viewport_rect().size
	return g._camera.world_to_screen(local_point, vp_size)


func _frame_whole_ship(g: Node) -> void:
	var cs: float = float(g._grid.cell_size)
	g._camera.position = Vector2(6.0 * cs, 5.0 * cs)
	g._camera.zoom = Vector2(0.8, 0.8)


## 某层甲板船体主外墙最右侧外沿（视图局部 x 像素，含外缘舷窗格）：最右船体格右边缘。
func _hull_outer_right_edge_px(g: Node, floor_index: int) -> float:
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var deck: M2DeckOps.DeckInfo = null
	for candidate: M2DeckOps.DeckInfo in ops.get_decks():
		if candidate.index == floor_index:
			deck = candidate
			break
	if deck == null:
		return -1.0
	var rightmost_x: int = -1
	for y: int in [deck.window_row, deck.floor_row]:
		for x: int in range(grid.width - 1, -1, -1):
			var t: int = grid.get_cell_type(Vector2i(x, y))
			if t == GridModel.CellType.FLOOR or t == GridModel.CellType.LADDER or t == GridModel.CellType.WINDOW:
				rightmost_x = maxi(rightmost_x, x)
				break
	if rightmost_x < 0:
		return -1.0
	return float(rightmost_x + 1) * float(grid.cell_size)


func _check_no_vertical_float_anywhere(fx: Node, label: String) -> void:
	var ok: bool = true
	for cell_var: Variant in fx._states.keys():
		var upper: Vector2i = cell_var as Vector2i
		var upper_fill: float = float((fx._states[upper] as Dictionary).get("value", 0.0))
		if upper_fill <= 0.01:
			continue
		var lower: Vector2i = upper + Vector2i.DOWN
		if not fx._states.has(lower):
			continue
		if not fx._vertically_open_between(upper, lower):
			continue
		var lower_fill: float = float((fx._states[lower] as Dictionary).get("value", 0.0))
		if lower_fill < 0.99:
			ok = false
	_check(ok, label)


func _test_open_h_edge_gravity_refill() -> void:
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var fx: Node = g._water_fx
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "gravity fixture builds 2F column 4")
	var upper_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	_check(upper_room != null and upper_room.cells.size() == 2, "2F fixture is an isolated two-cell compartment")
	if upper_room == null:
		return
	flood.set_level_at(Vector2i(4, 6), 100.0)
	var total_before: float = _ship_water_total(flood)
	_check(is_equal_approx(total_before, 2.0), "upper 2F starts full at 2.0 cell-volume")
	fx.sync_now()
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "open single H-Edge below upper 2F")
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	_check(merged != null and merged == flood.get_compartment_at(Vector2i(4, 8)),
		"opening H-Edge merges upper and lower into one compartment")
	if merged == null:
		return
	var upper_cells: Array = [Vector2i(4, 5), Vector2i(4, 6)]
	_check(_cell_fills_sum(merged, upper_cells) <= 0.0005, "upper 2F drains to 0% through open H-Edge")
	_check(_cell_fills_sum(merged, [Vector2i(4, 8), Vector2i(4, 7)]) > 0.0, "lower 1F receives gravity water")
	_check(absf(_ship_water_total(flood) - total_before) <= 0.0005, "gravity refill conserves whole-ship water volume")
	var transfers: Dictionary = flood.consume_water_transfers()
	_check(transfers.has(Vector2i(4, 6)), "gravity transfer records the real opened H-Edge foot (4,6)")
	if transfers.has(Vector2i(4, 6)):
		var ev: Dictionary = transfers[Vector2i(4, 6)] as Dictionary
		_check(StringName(ev.get("kind", &"")) == &"gravity" and float(ev.get("volume", 0.0)) > 0.0,
			"gravity transfer event carries kind=gravity and positive volume")
	var fills_before: Dictionary = merged.cell_fills.duplicate()
	flood.rebuild_topology()
	var settled_again: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	_check(settled_again != null and settled_again.cell_fills.size() == fills_before.size(),
		"re-settling a stable state keeps cell fill distribution")
	_check(flood.consume_water_transfers().is_empty(), "re-settling a stable state emits no fake flow events")

	# 下层满水 + 上层有水：手动舀水后经真实洞口回填，水泵/舀水只扣实际排出量。
	g = _spawn_game()
	ctl = g._controller
	flood = g._flood
	fx = g._water_fx
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "refill fixture builds 2F column 4")
	flood.set_level_at(Vector2i(4, 6), 100.0)
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "refill fixture opens H-Edge (4,6)")
	var full_comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	flood.add_cell_volume(Vector2i(4, 8), 7.5)
	var lower_cells: Array = [Vector2i(4, 8), Vector2i(5, 8), Vector2i(6, 8), Vector2i(7, 8),
		Vector2i(4, 7), Vector2i(5, 7), Vector2i(6, 7), Vector2i(7, 7)]
	var upper_refill_cells: Array = [Vector2i(4, 5), Vector2i(4, 6)]
	_check(_cell_fills_sum(full_comp, lower_cells) > 7.999, "refill fixture lower deck starts full")
	var upper_before: float = _cell_fills_sum(full_comp, upper_refill_cells)
	_check(upper_before > 1.0, "refill fixture upper deck holds real water above full lower deck")
	var total_before_bail: float = _ship_water_total(flood)
	flood.consume_water_transfers()
	_check(flood.manual_bail(Vector2i(4, 8), 0.05), "manual bail on lower deck succeeds")
	var upper_after: float = _cell_fills_sum(full_comp, upper_refill_cells)
	var total_after_bail: float = _ship_water_total(flood)
	var actual_drained: float = total_before_bail - total_after_bail
	_check(upper_after < upper_before - 0.001, "manual bail on lower deck pulls upper water down through open H-Edge")
	_check(_cell_fills_sum(full_comp, lower_cells) > 7.999, "lower deck refills to full after bail")
	_check(actual_drained > 0.0 and actual_drained <= 0.02, "bail only removes the actual drained volume")
	var refill_transfers: Dictionary = flood.consume_water_transfers()
	_check(refill_transfers.has(Vector2i(4, 6)), "bail-driven refill emits continuous gravity event at H-Edge (4,6)")
	_check(absf(_ship_water_total(flood) - (total_before_bail - actual_drained)) <= 0.0005,
		"bail + refill strictly conserves water outside actual drain")
	_check(full_comp != null and full_comp.cells.size() == 10, "merged fixture remains one ten-cell compartment")


func _test_multideck_gravity_cascade() -> void:
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var ops: M2DeckOps = g._ops
	var flood: FloodSystem = g._flood
	_check(ctl._try_build_upper_deck(Vector2i(4, 5)), "cascade fixture builds 2F column 4")
	_check(ctl._try_build_upper_deck(Vector2i(5, 5)), "cascade fixture builds 2F column 5")
	_check(ctl._try_build_upper_deck(Vector2i(4, 3)), "cascade fixture builds 3F column 4")
	flood.set_level_at(Vector2i(4, 3), 100.0)
	var top_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 3))
	_check(top_room != null and top_room.cells.size() == 2, "3F fixture has two cells")
	_check(is_equal_approx(_compartment_fills_sum(top_room), 2.0), "3F starts full at 2.0 volume")
	_check(is_equal_approx(_cell_fills_sum(flood.get_compartment_at(Vector2i(4, 8)), [Vector2i(4, 8), Vector2i(5, 8)]), 0.0),
		"closed floor plates block gravity drop from 3F to 1F")
	flood.consume_water_transfers()
	# 同时打开 3F->2F (4,4) 与 2F->1F 不同列 (5,6)：存在水平路径仍可连续下泄。
	_check(ops.toggle_floor(Vector2i(4, 4), false), "cascade opens 3F->2F H-Edge at foot (4,4)")
	_check(ops.toggle_floor(Vector2i(5, 6), false), "cascade opens 2F->1F H-Edge at different column foot (5,6)")
	EventBus.grid_changed.emit()
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	_check(merged != null and merged == flood.get_compartment_at(Vector2i(4, 3)),
		"3F + 2F + 1F form one compartment after opening two H-Edges")
	if merged == null:
		return
	var upper_all: Array = [Vector2i(4, 3), Vector2i(4, 4), Vector2i(4, 5), Vector2i(4, 6), Vector2i(5, 5), Vector2i(5, 6)]
	_check(_cell_fills_sum(merged, upper_all) <= 0.0005, "3F and 2F fully drain into lowest reachable 1F area")
	var bottom_row: Array = [Vector2i(4, 8), Vector2i(5, 8), Vector2i(6, 8), Vector2i(7, 8)]
	_check(absf(_cell_fills_sum(merged, bottom_row) - 2.0) <= 0.0005, "lowest reachable 1F bottom row receives all 2.0 water")
	_check(absf(_compartment_fills_sum(merged) - 2.0) <= 0.0005, "multi-deck cascade conserves total water")
	var ev: Dictionary = flood.consume_water_transfers()
	_check(ev.has(Vector2i(4, 4)) and ev.has(Vector2i(5, 6)),
		"multi-deck cascade records transfer events at both real path feet (4,4) and (5,6)")
	_check(not ev.has(Vector2i(4, 6)), "no transfer event is recorded at the still-solid floor foot (4,6)")


func _test_permeable_platform_gravity() -> void:
	var g: Node = _spawn_game()
	var grid: GridModel = g._grid
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "platform fixture builds 2F column 4")
	flood.set_level_at(Vector2i(4, 6), 100.0)
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "platform fixture opens H-Edge (4,6)")
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	_check(ctl._try_build_platform(Vector2i(4, 6)), "platform fixture places permeable platform on open H-Edge")
	_check(grid.is_platform(Vector2i(4, 6)), "platform card occupies open H-Edge head cell")
	_check(flood._is_open_water_drop(Vector2i(4, 6)), "permeable platform does not close legal open H-Edge water drop")
	flood.set_level_at(Vector2i(4, 8), 0.0)
	flood.add_cell_volume(Vector2i(4, 5), 2.0)
	var upper_cells: Array = [Vector2i(4, 5), Vector2i(4, 6)]
	_check(_cell_fills_sum(merged, upper_cells) <= 0.0005, "water drains through permeable platform down to 1F")
	_check(absf(_cell_fills_sum(merged, [Vector2i(4, 8), Vector2i(5, 8), Vector2i(6, 8), Vector2i(7, 8)]) - 2.0) <= 0.0005,
		"permeable platform gravity drop conserves 2.0 volume")
	_check(absf(_ship_water_total(flood) - 2.0) <= 0.0005, "permeable platform test conserves whole-ship volume")


func _test_local_drain_basin_isolation() -> void:
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "drain isolation builds 2F column %d" % x)
	_check(ctl._try_build_partition(Vector2i(6, 6)), "drain isolation builds 2F waterproof partition")
	var left_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	var right_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(6, 6))
	_check(left_room != null and right_room != null and left_room != right_room, "2F partition splits left/right compartments")
	flood.set_level_at(Vector2i(4, 6), 50.0)
	flood.set_level_at(Vector2i(6, 6), 50.0)
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "drain isolation builds 3F column %d" % x)
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "drain isolation opens left 2F ceiling")
	_check(ctl._try_toggle_floor(Vector2i(6, 4)), "drain isolation opens right 2F ceiling")
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 6))
	_check(merged != null and merged == flood.get_compartment_at(Vector2i(6, 6)),
		"dry 3F bridge air-connects left and right 2F into one compartment")
	if merged == null:
		return
	var left_cells: Array = [Vector2i(4, 5), Vector2i(4, 6), Vector2i(5, 5), Vector2i(5, 6)]
	var right_cells: Array = [Vector2i(6, 5), Vector2i(6, 6), Vector2i(7, 5), Vector2i(7, 6)]
	var right_before: float = _cell_fills_sum(merged, right_cells)
	_check(absf(right_before - 2.0) <= 0.0005, "right basin holds 2.0 volume before local drain")
	# 局部排水：只扣左侧锚点所在楼层连通区域，右侧隔墙另一侧不得被抽走。
	var guard := 0
	while _cell_fills_sum(merged, left_cells) > 0.0005 and guard < 120:
		guard += 1
		flood.manual_bail(Vector2i(4, 6), 0.5)
	_check(_cell_fills_sum(merged, left_cells) <= 0.0005, "local bail drains the anchor side to 0%%")
	_check(absf(_cell_fills_sum(merged, right_cells) - right_before) <= 0.0005,
		"local bail never siphons water across the intact partition into the other basin")
	for _i in 4:
		flood.manual_bail(Vector2i(4, 6), 0.5)
	_check(absf(_cell_fills_sum(merged, right_cells) - right_before) <= 0.0005,
		"dry anchor side stops draining without touching other independent basin")


func _test_continuous_gravity_pour_fx() -> void:
	var g: Node = _spawn_game()
	var grid: GridModel = g._grid
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var fx: Node = g._water_fx
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "continuous pour fixture builds 2F column 4")
	flood.set_level_at(Vector2i(4, 6), 100.0)
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "continuous pour fixture opens H-Edge (4,6)")
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	flood.add_cell_volume(Vector2i(4, 8), 7.5)
	fx.sync_now()
	var upper_cells: Array = [Vector2i(4, 5), Vector2i(4, 6)]
	_check(_cell_fills_sum(merged, upper_cells) > 1.0, "continuous pour fixture keeps upper water above full lower deck")
	var prolonged_ok := true
	var one_column_ok := true
	for step in 10:
		flood.manual_bail(Vector2i(4, 8), 0.05)
		fx.advance(0.1)
		var cells: Array[Vector2i] = fx.get_active_pour_cells()
		var hits := 0
		for c: Vector2i in cells:
			if c == Vector2i(4, 7):
				hits += 1
		if hits != 1:
			prolonged_ok = false
		if cells.size() != 1:
			one_column_ok = false
	_check(prolonged_ok, "continuous gravity refill keeps exactly one active vertical pour at (4,7) past 0.65s")
	_check(one_column_ok, "single open H-Edge never spawns duplicate pours across columns")
	_check(_cell_fills_sum(merged, upper_cells) > 0.5, "continuous bail loop keeps upper supply available")
	fx.advance(0.1)
	_check(fx.get_active_pour_count() > 0, "pour remains alive while feed continues")
	fx.advance(1.2)
	_check(fx.get_active_pour_count() == 0, "pour fades out and is removed after water supply stops")

	# 水柱不得穿过实体楼板；满水承接面不再强制画 10px 穿透段。
	g = _spawn_game()
	grid = g._grid
	ctl = g._controller
	flood = g._flood
	fx = g._water_fx
	var cs: float = float(grid.cell_size)
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "solid-floor fixture builds 2F column 4")
	_check(ctl._try_build_upper_deck(Vector2i(4, 4)), "solid-floor fixture builds 3F column 4")
	flood.set_level_at(Vector2i(4, 8), 25.0)
	fx.sync_now()
	_check(not fx._vertically_open_between(Vector2i(4, 6), Vector2i(4, 7)),
		"closed 2F floor is not vertically open to 1F")
	var blocked_end: float = fx._downward_surface_y({"cell": Vector2i(4, 5), "comp": -1}, float(5 * cs))
	_check(absf(blocked_end - float(7 * cs)) <= 0.01,
		"downward pour stops at the top of closed solid floor instead of piercing into 1F")
	var solid_floor_end: float = float(6 * cs)
	_check(blocked_end > solid_floor_end, "blocked pour still covers the open 2F column leg above solid floor")
	# 满水承接面：洞口下方格的渲染填充为 1.0 时终点等于起点，无强制 10px 段。
	g = _spawn_game()
	grid = g._grid
	flood = g._flood
	fx = g._water_fx
	cs = float(grid.cell_size)
	flood.set_level_at(Vector2i(4, 8), 100.0)
	fx.sync_now()
	var full_top: float = float(7 * cs)
	var full_end: float = fx._downward_surface_y({"cell": Vector2i(4, 7), "comp": -1}, full_top)
	_check(absf(full_end - full_top) <= 0.01,
		"full receiving surface produces zero-length pour without forced 10px penetration segment")


func _test_water_fx_retarget_and_cleanup() -> void:
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var fx: Node = g._water_fx
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "fx cleanup fixture builds 2F column 4")
	flood.set_level_at(Vector2i(4, 6), 100.0)
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "fx cleanup fixture opens H-Edge (4,6)")
	var merged: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	flood.add_cell_volume(Vector2i(4, 8), 7.5)
	fx.sync_now()
	_check(fx.get_active_pour_count() == 0, "sync_now clears all residual pours")
	_check(flood.consume_water_transfers().is_empty(), "sync_now clears pending water transfer events")
	flood.manual_bail(Vector2i(4, 8), 0.05)
	_check(not flood.consume_water_transfers().is_empty(), "bail refill produces pending transfer before advance")
	# 重新触发并生成水柱后，sync_now 必须清掉事件和残余水柱。
	flood.manual_bail(Vector2i(4, 8), 0.05)
	fx.advance(0.05)
	_check(fx.get_active_pour_count() > 0, "active refill pour appears before cleanup")
	fx.sync_now()
	_check(fx.get_active_pour_count() == 0, "sync_now removes residual active pours")
	_check(flood.consume_water_transfers().is_empty(), "sync_now leaves no stale pending transfer")
	# 收敛后渲染填充精确对齐逻辑目标。
	flood.set_level_at(Vector2i(4, 8), 0.0)
	fx.advance(0.6)
	var aligned := true
	for cell: Vector2i in merged.cells:
		if absf(fx.get_rendered_fill(cell) - fx.get_target_fill(cell)) > 0.001:
			aligned = false
	_check(aligned, "after 0.6s interpolation all rendered fills converge to logical target fills")
	# 排空过程单调下降，不因持续变化目标而回弹。
	flood.set_level_at(Vector2i(4, 8), 70.0)
	fx.sync_now()
	var prev_total := 0.0
	for cell: Vector2i in merged.cells:
		prev_total += fx.get_rendered_fill(cell)
	flood.set_level_at(Vector2i(4, 8), 0.0)
	var monotonic := true
	for _step in 6:
		fx.advance(0.1)
		var cur_total := 0.0
		for cell: Vector2i in merged.cells:
			cur_total += fx.get_rendered_fill(cell)
		if cur_total > prev_total + 0.0001:
			monotonic = false
		prev_total = cur_total
		_check_no_vertical_float_anywhere(fx, "continuous drain intermediate frame has no floating water across groups/floors")
	_check(monotonic, "continuous drain rendered volume decreases monotonically")
	_check(is_equal_approx(fx.get_rendered_fill(Vector2i(4, 8)), 0.0), "drained surface exactly converges to 0%")


func _test_unique_cabin_badge_bus() -> void:
	# 1) 单间 47%：仅一个 47%，无额外 0%。
	var g: Node = _spawn_game()
	var flood: FloodSystem = g._flood
	var view: GridView = g._view
	flood.set_level_at(Vector2i(4, 8), 47.0)
	view.refresh_water()
	var texts: Array[String] = _visible_percent_texts(view)
	_check(texts.size() == 1 and texts[0] == "47%", "47%% room shows exactly one 47%% badge (got %s)" % str(texts))

	# 2) 全干大房间：仅一个 0%。
	g = _spawn_game()
	view = g._view
	view.refresh_water()
	texts = _visible_percent_texts(view)
	_check(texts.size() == 1 and texts[0] == "0%", "fully dry large room shows exactly one 0%% badge (got %s)" % str(texts))

	# 3) 大房间加入透水承重柱：仍仅一个 0%。
	g = _spawn_game()
	var ctl: BuildController = g._controller
	view = g._view
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	var pillar_card: BlockDefinition = ctl.definition_for(&"keel_pillar_1x2")
	var pillar_placed := false
	if pillar_card != null and not pillar_card.blocks_water:
		ctl.select_block(&"keel_pillar_1x2")
		for cand: Vector2i in [Vector2i(4, 8), Vector2i(6, 8), Vector2i(4, 7)]:
			if ctl.place_at(cand):
				pillar_placed = true
				break
	_check(pillar_placed, "permeable structural pillar fixture placed in dry cabin")
	view.refresh_water()
	texts = _visible_percent_texts(view)
	_check(pillar_card != null and not pillar_card.blocks_water, "pillar card is permeable (blocks_water=false)")
	_check(texts.size() == 1 and texts[0] == "0%", "permeable pillar never splits display room or adds second badge (got %s)" % str(texts))

	# 4) 增设完整薄墙：两个独立房间各一个标签；拆除后立即恢复唯一标签。
	g = _spawn_game()
	ctl = g._controller
	view = g._view
	_check(ctl._try_build_partition(Vector2i(6, 8)), "badge fixture builds full waterproof V-Edge")
	view.refresh_water()
	texts = _visible_percent_texts(view)
	_check(texts.size() == 2 and texts[0] == "0%" and texts[1] == "0%",
		"waterproof partition creates two independent dry rooms with one badge each (got %s)" % str(texts))
	_check(ctl.remove_partition(Vector2i(6, 8)), "badge fixture removes waterproof V-Edge")
	view.refresh_water()
	texts = _visible_percent_texts(view)
	_check(texts.size() == 1 and texts[0] == "0%", "removing partition immediately restores single unique badge (got %s)" % str(texts))

	# 5) 4F 原 70%，随后排空并合舱：旧 70% 不得残留。
	g = _spawn_game()
	ctl = g._controller
	flood = g._flood
	view = g._view
	for x: int in [4, 5, 6]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "4F cleanup builds 2F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "4F cleanup builds 3F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 1)), "4F cleanup builds 4F column %d" % x)
	var top_room: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 1))
	_check(top_room != null, "4F cleanup fixture has top compartment")
	_frame_whole_ship(g)
	flood.set_level_at(Vector2i(4, 1), 70.0)
	view.refresh_water()
	texts = _visible_percent_texts(view)
	_check(texts.has("70%"), "4F starts with visible 70%% badge (got %s)" % str(texts))
	flood.set_level_at(Vector2i(4, 1), 0.0)
	_check(ctl._try_toggle_floor(Vector2i(4, 2)), "4F cleanup opens 4F floor")
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "4F cleanup opens 3F floor")
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "4F cleanup opens 2F floor")
	view.refresh_water()
	texts = _visible_percent_texts(view)
	_check(not texts.has("70%") and texts.size() == 1 and texts[0] == "0%",
		"after draining and merging, no stale 70%% badge remains (got %s)" % str(texts))

	# 6) 上下两层液面连通：全盆唯一百分比。
	g = _spawn_game()
	ctl = g._controller
	flood = g._flood
	view = g._view
	_check(ctl._try_build_upper_deck(Vector2i(4, 6)), "vertical liquid fixture builds 2F column 4")
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "vertical liquid fixture opens H-Edge (4,6)")
	flood.set_level_at(Vector2i(4, 8), 100.0)
	view.refresh_water()
	texts = _visible_percent_texts(view)
	_check(texts.size() == 1 and texts[0] == "100%",
		"connected upper/lower liquid surface shows exactly one 100%% badge (got %s)" % str(texts))

	# 7) 倒 U 左湿右干：左右独立水盆保持各自标签。
	g = _spawn_game()
	ctl = g._controller
	flood = g._flood
	view = g._view
	var cs: int = int(g._grid.cell_size)
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "inverted-U badge fixture builds 2F column %d" % x)
	_check(ctl._try_build_partition(Vector2i(6, 6)), "inverted-U badge fixture builds 2F V-Edge")
	flood.set_level_at(Vector2i(4, 6), 50.0)
	for x: int in [4, 5, 6, 7]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "inverted-U badge fixture builds 3F column %d" % x)
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "inverted-U badge fixture opens left ceiling")
	_check(ctl._try_toggle_floor(Vector2i(6, 4)), "inverted-U badge fixture opens right ceiling")
	view.refresh_water()
	var visible_labels: Array[Label] = _visible_percent_labels(view)
	# 1F 独立干舱也拥有自己的 0% 标签；2F 左湿右干两盆必须各自保留标签，干燥 3F 干桥不单独生成第三类标签。
	_check(visible_labels.size() == 3, "inverted-U fixture renders 2F wet left, 2F dry right and separate 1F dry badge (got %d)" % visible_labels.size())
	var left_found := false
	var right_found := false
	var bridge_label_found := false
	for label: Label in visible_labels:
		var pos: Vector2 = label.position
		if label.text != "0%" and pos.x >= float(4 * cs) and pos.x < float(6 * cs) and pos.y >= float(5 * cs) and pos.y < float(7 * cs):
			left_found = true
		if label.text == "0%" and pos.x >= float(6 * cs) and pos.x < float(8 * cs) and pos.y >= float(5 * cs) and pos.y < float(7 * cs):
			right_found = true
		if pos.y >= float(3 * cs) and pos.y < float(5 * cs):
			bridge_label_found = true
	_check(left_found and right_found, "inverted-U wet left badge and dry right 0%% badge keep their own anchors")
	_check(not bridge_label_found, "shared dry 3F bridge does not generate its own extra badge")


func _test_badge_topology_cache_cleanup() -> void:
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var view: GridView = g._view
	for x: int in [4, 5]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "cleanup fixture builds 2F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "cleanup fixture builds 3F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 1)), "cleanup fixture builds 4F column %d" % x)
	_frame_whole_ship(g)
	flood.set_level_at(Vector2i(4, 1), 70.0)
	view.refresh_water()
	_check(_visible_percent_texts(view).has("70%"), "cleanup fixture shows initial 70%% badge")
	# 同一帧：拓扑变化立即失效旧角标并重建，旧 Label 必须已移出场景树。
	flood.set_level_at(Vector2i(4, 1), 0.0)
	_check(ctl._try_toggle_floor(Vector2i(4, 2)), "cleanup opens 4F floor")
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "cleanup opens 3F floor")
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "cleanup opens 2F floor")
	var same_frame_children: Array[Label] = _direct_label_children(view)
	var same_frame_visible: Array[Label] = _visible_percent_labels(view)
	_check(same_frame_children.size() == same_frame_visible.size(),
		"same frame after topology change: no hidden/stale label remains in _water_label_layer")
	var stale_text_same_frame := false
	for label: Label in same_frame_children:
		if label.text == "70%":
			stale_text_same_frame = true
	_check(not stale_text_same_frame, "same frame after topology change: old 70%% label is gone")
	# 下一帧延迟释放完成后仍无旧 Label 残留。
	await get_tree().process_frame
	var next_frame_children: Array[Label] = _direct_label_children(view)
	var next_frame_visible: Array[Label] = _visible_percent_labels(view)
	_check(next_frame_children.size() == next_frame_visible.size(),
		"next frame after queue_free: no stale Label remains as scene-tree child")
	var stale_text_next_frame := false
	for label: Label in next_frame_children:
		if label.text == "70%":
			stale_text_next_frame = true
	_check(not stale_text_next_frame, "next frame after topology change: old 70%% label stays removed")
	# 持续刷新相同拓扑：节点数量不增长，坐标不漂移。
	var count_before: int = _direct_label_children(view).size()
	var pos_before: Vector2 = view.get_water_label_position(flood.get_compartment_at(Vector2i(4, 8)).id)
	var text_before: String = view.get_water_label_text(flood.get_compartment_at(Vector2i(4, 8)).id)
	var stable := true
	for _i in 5:
		view.refresh_water()
		if _direct_label_children(view).size() != count_before:
			stable = false
		var comp_now: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
		if view.get_water_label_position(comp_now.id) != pos_before or view.get_water_label_text(comp_now.id) != text_before:
			stable = false
	_check(stable, "repeated refresh with same topology keeps node count and badge anchor/text stable")


func _test_badge_camera_anchor() -> void:
	var g: Node = _spawn_game()
	var flood: FloodSystem = g._flood
	var view: GridView = g._view
	var cs: float = float(g._grid.cell_size)
	flood.set_level_at(Vector2i(4, 8), 50.0)
	view.refresh_water()
	var comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	_check(comp != null, "camera anchor fixture compartment exists")
	if comp == null:
		return
	var home_pos: Vector2 = view.get_water_label_position(comp.id)
	_check(absf(home_pos.x - (float(4 * int(cs)) + 6.0)) <= 0.5 and absf(home_pos.y - (float(8 * int(cs)) + 6.0)) <= 0.5,
		"full view anchors badge at top-left wet cell (4,8)")
	# 相机移到右侧并放大：列 4 离开视野，锚点切到视野内最左上角有水格 (5,8)。
	g._camera.position = Vector2(7.0 * cs, 8.5 * cs)
	g._camera.zoom = Vector2(6.0, 6.0)
	view.refresh_water()
	var moved_pos: Vector2 = view.get_water_label_position(comp.id)
	_check(moved_pos.x >= float(5 * int(cs)) + 5.0 and moved_pos.x < float(6 * int(cs)),
		"camera moved right re-anchors badge to leftmost wet cell still inside view")
	_check(absf(moved_pos.y - (float(8 * int(cs)) + 6.0)) <= 0.5, "re-anchored badge stays on the wet row")
	view.refresh_water()
	_check(view.get_water_label_position(comp.id) == moved_pos, "unchanged candidate set keeps anchor stable across refresh")
	# 相机移出整组：隐藏角标。
	g._camera.position = Vector2(10000.0 * cs, 8.5 * cs)
	view.refresh_water()
	_check(_visible_percent_labels(view).is_empty(), "badge hides when entire group leaves camera view")
	# 相机回到原位：锚点恢复原 wet 格。
	g._camera.position = Vector2(6.0 * cs, 6.5 * cs)
	g._camera.zoom = Vector2(1.0, 1.0)
	view.refresh_water()
	var restored: Vector2 = view.get_water_label_position(comp.id)
	_check(absf(restored.x - (float(4 * int(cs)) + 6.0)) <= 0.5, "moving camera back restores original top-left wet anchor")


func _test_badge_fixed_order_and_gap() -> void:
	var g: Node = _spawn_game()
	var ctl: BuildController = g._controller
	var flood: FloodSystem = g._flood
	var view: GridView = g._view
	var overlay: Node = g._support_overlay
	var ops: M2DeckOps = g._ops
	# 24.7 授权同步：欠支门槛上调至 4F+，徽章顺序夹具补建 4F 并以 floor_index=3 校验。
	for x: int in [4, 5, 6]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "badge order builds 2F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 3)), "badge order builds 3F column %d" % x)
		_check(ctl._try_build_upper_deck(Vector2i(x, 1)), "badge order builds 4F column %d" % x)
	_check(ctl._try_toggle_floor(Vector2i(4, 6)), "badge order opens 2F->1F H-Edge")
	_check(ctl._try_toggle_floor(Vector2i(4, 4)), "badge order opens 3F->2F H-Edge")
	_check(ops.physics.get_structural_shortfall_floors().has(3) and not ops.physics.get_structural_shortfall_floors().has(2), "badge order fixture has undersupported 4F floor while 3F is exempt")
	# 触发跳闸并合闸，激活 15s 过载保护缓冲。
	flood.set_level_at(Vector2i(4, 8), 72.0)
	flood.advance(0.1)
	_check(flood.is_power_tripped(), "badge order fixture trips breaker at 72%% water")
	var breakers: Array[Vector2i] = flood.get_breaker_cells()
	_check(not breakers.is_empty(), "tripped breaker exposes fault cell")
	if breakers.is_empty():
		return
	_check(flood.hold_breaker_reset(breakers[0], 1.3), "badge order resets breaker to start 15s overload buffer")
	_check(not flood.is_power_tripped(), "breaker reset restores power")
	flood.set_level_at(Vector2i(4, 8), 40.0)
	flood.advance(2.6)
	view.refresh_water()
	_check(view.is_breaker_buffer_visible() and view.get_breaker_buffer_text().contains("12.4s"),
		"overload buffer badge shows 12.4s in same display group")
	var comp: FloodSystem.Compartment = flood.get_compartment_at(Vector2i(4, 8))
	_check(comp != null, "badge order fixture compartment exists")
	if comp == null:
		return
	var main_rect: Rect2 = view.get_water_label_rect(comp.id)
	var support_rect: Rect2 = overlay.get_floor_badge_rect(3)
	var rows: Array[Dictionary] = view.get_cabin_badge_rows()
	var buffer_rect := Rect2()
	var buffer_label: Label = null
	for row: Dictionary in rows:
		var brect: Rect2 = row.get("buffer_rect", Rect2()) as Rect2
		if brect.size.x > 0.0 and brect.size.y > 0.0:
			buffer_rect = brect
			buffer_label = row.get("buffer_label", null) as Label
	_check(main_rect.size.x > 0.0 and support_rect.size.x > 0.0 and buffer_rect.size.x > 0.0,
		"main percentage, structural shortfall and overload buffer badges all have layout rects")
	if buffer_label != null:
		_check(Rect2(buffer_label.position, buffer_label.size).is_equal_approx(buffer_rect),
			"buffer row rect matches the actual rendered Label rect")
	var gap_main_buffer: float = buffer_rect.position.x - main_rect.end.x
	_check(gap_main_buffer >= 6.0 - 0.01, "indoor main percentage -> overload buffer gap >= 6px (got %.2f)" % gap_main_buffer)
	_check(main_rect.end.x <= buffer_rect.position.x + 0.01,
		"indoor fixed order is main percentage -> overload buffer")
	var main_cy: float = main_rect.position.y + main_rect.size.y * 0.5
	var buffer_cy: float = buffer_rect.position.y + buffer_rect.size.y * 0.5
	_check(absf(buffer_cy - main_cy) <= 0.75, "indoor badge row items are vertically centered")
	# 结构欠支徽章固定挂在 4F 船体主外墙最右侧外沿 +8px，与所有室内水位/过载角标严格零相交。
	var hull_right_4f: float = _hull_outer_right_edge_px(g, 3)
	_check(absf(support_rect.position.x - (hull_right_4f + 8.0)) <= 0.01,
		"structural shortfall badge anchors at real 4F hull outer wall right edge + 8px")
	_check(not support_rect.intersects(main_rect) and not support_rect.intersects(buffer_rect),
		"outside structural shortfall badge never intersects indoor percentage or overload buffer rects")
	for indoor_rect: Rect2 in view.get_water_label_rects():
		_check(not indoor_rect.intersects(support_rect),
			"outside structural shortfall badge never overlaps any indoor water label rect")
	for indoor_row: Dictionary in view.get_cabin_badge_rows():
		var indoor_buffer_rect: Rect2 = indoor_row.get("buffer_rect", Rect2()) as Rect2
		if indoor_buffer_rect.size.x > 0.0 and indoor_buffer_rect.size.y > 0.0:
			_check(not indoor_buffer_rect.intersects(support_rect),
				"outside structural shortfall badge never overlaps any indoor overload buffer rect")
	# 倒计时变化时徽章行不左右跳动（文字宽度预留稳定）。
	var support_pos_before: Vector2 = support_rect.position
	var buffer_pos_before: Vector2 = buffer_rect.position
	var buffer_size_before: Vector2 = buffer_rect.size
	flood.advance(2.0)
	view.refresh_water()
	_check(view.get_breaker_buffer_text().contains("10.4s"), "overload buffer countdown updates to 10.4s")
	var rows2: Array[Dictionary] = view.get_cabin_badge_rows()
	var buffer_rect2 := Rect2()
	for row2: Dictionary in rows2:
		var brect2: Rect2 = row2.get("buffer_rect", Rect2()) as Rect2
		if brect2.size.x > 0.0 and brect2.size.y > 0.0:
			buffer_rect2 = brect2
	_check(overlay.get_floor_badge_rect(3).position == support_pos_before,
		"structural shortfall badge does not shift while countdown changes")
	_check(buffer_rect2.position == buffer_pos_before and buffer_rect2.size.x >= buffer_size_before.x - 0.01,
		"overload buffer badge keeps stable width/position during countdown")
	_check(overlay.get_floor_badge_entries().size() == 1 and overlay.get_floor_badge_rect(3) == support_rect,
		"overlay independently computes one badge entry per real shortfall floor")


func _test_remove_partition_hover_consistency() -> void:
	var g: Node = _spawn_game()
	var grid: GridModel = g._grid
	var ctl: BuildController = g._controller
	var cs: float = float(grid.cell_size)
	# 2F 三列用于构造真正的内部甲板 ERR_NOT_OUTERMOST 样本；1F 建内部薄水密隔墙样本。
	for x: int in [4, 5, 6]:
		_check(ctl._try_build_upper_deck(Vector2i(x, 5)), "remove-fixture builds 2F column %d" % x)
	_check(ctl._try_build_partition(Vector2i(6, 8)), "remove-fixture builds 1F thin bulkhead seam (6,8)")
	_check(ctl._try_build_partition(Vector2i(5, 6)), "remove-fixture builds second 2F bulkhead seam (5,6)")
	var seam := Vector2i(6, 8)
	_check(grid.has_v_edge(seam) and grid.bulkheads.has(seam), "thin bulkhead seam registered in grid")
	var preview_log: Array[Dictionary] = []
	var preview_cb := func(state: int, cell: Vector2i, reason: StringName, detail: StringName) -> void:
		preview_log.append({"state": state, "cell": cell, "reason": reason, "detail": detail})
	EventBus.build_preview_changed.connect(preview_cb)
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	# 内部甲板仍返回 ERR_NOT_OUTERMOST。
	var internal_local := Vector2(5.5 * cs, 6.5 * cs)
	var internal_pick: Dictionary = ctl._pick_target_explicit(_local_to_viewport_point(g, internal_local))
	var internal_cell: Vector2i = internal_pick["cell"] as Vector2i
	_check(StringName(internal_pick["edge"]) == &"", "internal solid deck pick has no edge kind")
	ctl._update_preview_at_cell(internal_cell, &"")
	var internal_state: Dictionary = ctl.get_preview_state(internal_cell, &"")
	_check(StringName(internal_state["reason"]) == M2DeckOps.ERR_NOT_OUTERMOST,
		"true internal deck still reports ERR_NOT_OUTERMOST (got %s)" % str(internal_state["reason"]))
	_check(not preview_log.is_empty() and StringName((preview_log[preview_log.size() - 1] as Dictionary)["reason"]) == M2DeckOps.ERR_NOT_OUTERMOST,
		"hovering internal deck broadcasts outer-deck removal error")
	# 薄墙中心 / 上半格 / 下半格 / 左右容差全部命中 REMOVE_PARTITION。
	var tolerance_px: float = CabinEdgesView.THICKNESS * 0.5 + 3.0
	var hover_points: Array[Dictionary] = [
		{"name": "center", "local": Vector2(float(seam.x) * cs, float(seam.y) * cs - 0.5 * cs)},
		{"name": "upper", "local": Vector2(float(seam.x) * cs, float(seam.y) * cs - 0.75 * cs)},
		{"name": "lower", "local": Vector2(float(seam.x) * cs, float(seam.y) * cs + 0.25 * cs)},
		{"name": "left_tolerance", "local": Vector2(float(seam.x) * cs - tolerance_px, float(seam.y) * cs - 0.5 * cs)},
		{"name": "right_tolerance", "local": Vector2(float(seam.x) * cs + tolerance_px, float(seam.y) * cs - 0.5 * cs)},
	]
	for point_info: Dictionary in hover_points:
		var screen: Vector2 = _local_to_viewport_point(g, point_info["local"] as Vector2)
		var picked: Dictionary = ctl._pick_removal_target(screen)
		_check((picked["cell"] as Vector2i) == seam and StringName(picked["edge"]) == M2DeckOps.REMOVE_PARTITION,
			"thin wall %s pick returns seam and REMOVE_PARTITION" % str(point_info["name"]))
		ctl._update_preview_at_cell(picked["cell"] as Vector2i, StringName(picked["edge"]))
		var st: Dictionary = ctl.get_preview_state(picked["cell"] as Vector2i, StringName(picked["edge"]))
		_check(int(st["state"]) == BuildController.PreviewState.OK and StringName(st["reason"]) == ctl.OK,
			"thin wall %s hover sends PreviewState.OK and clears previous error" % str(point_info["name"]))
		var last: Dictionary = preview_log[preview_log.size() - 1] as Dictionary
		_check(int(last["state"]) == BuildController.PreviewState.OK and StringName(last["reason"]) == ctl.OK,
			"thin wall %s hover emits OK preview signal" % str(point_info["name"]))
	# 相机缩放平移后悬停判定仍正确。
	var saved_cam_pos: Vector2 = g._camera.position
	var saved_cam_zoom: Vector2 = g._camera.zoom
	g._camera.position = Vector2(7.0 * cs, 7.0 * cs)
	g._camera.zoom = Vector2(1.5, 1.5)
	var zoom_screen: Vector2 = _local_to_viewport_point(g, Vector2(float(seam.x) * cs, float(seam.y) * cs - 0.5 * cs))
	var zoom_pick: Dictionary = ctl._pick_removal_target(zoom_screen)
	_check((zoom_pick["cell"] as Vector2i) == seam and StringName(zoom_pick["edge"]) == M2DeckOps.REMOVE_PARTITION,
		"camera zoom/pan keeps thin bulkhead hover pick correct")
	g._camera.position = saved_cam_pos
	g._camera.zoom = saved_cam_zoom
	# 点击已选薄墙：仅删除对应 V-Edge，另一个隔墙保留，且不再降级为甲板拆除。
	_check(ctl._try_remove_m2(seam, M2DeckOps.REMOVE_PARTITION), "clicking picked thin wall removes it via REMOVE_PARTITION")
	_check(not grid.bulkheads.has(seam), "clicked thin wall V-Edge is removed")
	_check(grid.bulkheads.has(Vector2i(5, 6)), "other bulkhead V-Edge stays untouched")
	_check(grid.has_cabin(Vector2i(6, 8)) and grid.has_cabin(Vector2i(5, 8)), "thin wall removal does not delete deck cells")
	# 离开薄墙命中区域：恢复普通甲板/平台判定，不残留 REMOVE_PARTITION。
	var away_local := Vector2(4.5 * cs, 8.5 * cs)
	var away_pick: Dictionary = ctl._pick_target_explicit(_local_to_viewport_point(g, away_local))
	_check((away_pick["cell"] as Vector2i) == Vector2i(4, 8) and StringName(away_pick["edge"]) == &"",
		"leaving thin wall hit area restores normal cell pick without stale partition edge")
	EventBus.build_preview_changed.disconnect(preview_cb)


## 底龙骨高清贴图契约：登记路径、2× 高度、偶数宽度的无缝平铺段、整张绘制、底缘满实、横向环绕无缝。
func _check_keel_hd(g: Node, label: String) -> void:
	var edges: CabinEdgesView = g._view.edges
	_check(edges != null and edges.keel != null, "%s hull_keel_hd texture loaded" % label)
	if edges == null or edges.keel == null:
		return
	var source_size: Vector2 = edges.keel.get_size()
	_check(edges.keel.resource_path == "res://assets/sprites/hull/hull_keel_hd.png",
		"%s keel uses the 2x HD texture instead of the batch1 sub-crop" % label)
	_check(is_equal_approx(source_size.y, 2.0 * CabinEdgesView.KEEL_HEIGHT)
		and is_equal_approx(float(int(source_size.x)), source_size.x) and int(source_size.x) % 2 == 0,
		"%s keel texture is exactly 2x KEEL_HEIGHT tall with an even tile width (%dx%d)" % [label, int(source_size.x), int(source_size.y)])
	_check(edges.keel_crop_rect() == Rect2(Vector2.ZERO, source_size),
		"%s keel draws the whole HD texture (no magnified sub-crop)" % label)
	var image: Image = edges.keel.get_image()
	if image == null or image.is_empty():
		_check(false, "%s keel image is readable" % label)
		return
	image.convert(Image.FORMAT_RGBA8)
	var bottom_solid: bool = true
	for x: int in range(0, image.get_width()):
		if image.get_pixel(x, image.get_height() - 1).a <= 0.98:
			bottom_solid = false
	_check(bottom_solid, "%s keel bottom row is fully opaque (no transparent margin)" % label)
	var wrap_diff: float = 0.0
	var inner_diff: float = 0.0
	var pairs: int = 0
	var width: int = image.get_width()
	for y: int in range(0, image.get_height()):
		wrap_diff += _rgba_distance(image.get_pixel(width - 1, y), image.get_pixel(0, y))
		for x: int in range(4, width - 4, 4):
			inner_diff += _rgba_distance(image.get_pixel(x, y), image.get_pixel(x + 1, y))
			pairs += 1
	var wrap_mean: float = wrap_diff / float(image.get_height())
	var inner_mean: float = inner_diff / float(maxi(pairs, 1))
	_check(wrap_mean <= 1.5 * inner_mean,
		"%s keel wraps horizontally without a visible seam (wrap %.4f vs neighbour %.4f)" % [label, wrap_mean, inner_mean])
	print("[9B keel] %s: %dx%d, bottom row solid=%s, wrap diff=%.4f vs neighbour diff=%.4f" % [label, int(source_size.x), int(source_size.y), bottom_solid, wrap_mean, inner_mean])


func _rgba_distance(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) + absf(a.a - b.a)


## 第 9B：船首/船尾外挂接缝列的实测不透明底缘映射回世界坐标后，与龙骨底缘（Row 0 脚下 + KEEL_HEIGHT，64px 格即 Y=600）纵向误差 ≤ 2px。
func _test_ornament_seam_alignment() -> void:
	var g: Node = _spawn_game()
	g._view.hull_tiers.unlocked_tier_index = 2
	g._view.hull_tiers.set_visual_tier("t2_wood")
	g._view.refresh_hull_tier(false, true)
	var hull: Node = g.hull
	var grid: GridModel = g._grid
	var cell: float = float(grid.cell_size)
	var unit_scale: float = cell / float(hull.UNIT)
	var keel_bottom: float = (grid.cell_y(0) + 1) * cell + CabinEdgesView.KEEL_HEIGHT * unit_scale
	var keel_bottom_view: float = g._view.edges.keel_rect(5).end.y
	_check(is_equal_approx(keel_bottom, keel_bottom_view)
		and is_equal_approx(hull.bow.y + CabinEdgesView.KEEL_HEIGHT * unit_scale, keel_bottom),
		"keel bottom (Row 0 foot + KEEL_HEIGHT) agrees between hull anchor and CabinEdgesView (%.1f)" % keel_bottom)
	_check(is_equal_approx(140.0 + CabinEdgesView.KEEL_HEIGHT, 164.0) and is_equal_approx(float(hull.ORNAMENT_HEIGHT), 164.0),
		"ornament draw height is 140 + KEEL_HEIGHT = 164")
	for is_bow: bool in [true, false]:
		var label: String = "bow" if is_bow else "stern"
		var texture: Texture2D = hull.bow_texture if is_bow else hull.stern_texture
		_check(texture != null, "%s ornament texture registered" % label)
		if texture == null:
			continue
		var image: Image = texture.get_image()
		image.convert(Image.FORMAT_RGBA8)
		var tex_w: int = image.get_width()
		var tex_h: int = image.get_height()
		var rect: Rect2 = hull.call("get_hull_ornament_draw_rect", is_bow)
		_check(tex_h == 328 and tex_w % 2 == 0 and tex_w >= 304,
			"%s ornament is 328px tall (2x of 164) with an even natural width (%dx%d)" % [label, tex_w, tex_h])
		_check(is_equal_approx(rect.size.x / rect.size.y, float(tex_w) / float(tex_h))
			and is_equal_approx(rect.size.y, float(hull.ORNAMENT_HEIGHT) * unit_scale),
			"%s ornament draw rect follows the texture aspect ratio at height 164 (no squash)" % label)
		_check(absf(rect.end.y - keel_bottom) <= 0.01, "%s ornament draw rect bottom lands on the keel bottom" % label)
		# 接缝列：船头取最左列 x=0；船尾取距右缘 8 贴图像素处（2× 下对应 STERN_INNER_TUCK_PX 的 4px 内缩）。
		var seam_x: int = 0 if is_bow else tex_w - int(round(float(hull.STERN_INNER_TUCK_PX) * 2.0))
		var y_bottom: int = -1
		for y: int in range(tex_h - 1, -1, -1):
			if image.get_pixel(seam_x, y).a > 0.10:
				y_bottom = y
				break
		_check(y_bottom >= 0, "%s seam column x=%d has opaque pixels" % [label, seam_x])
		if y_bottom < 0:
			continue
		var world_bottom: float = rect.position.y + float(y_bottom + 1) * rect.size.y / float(tex_h)
		print("[9B seam] %s: texture %dx%d, draw rect %s, seam column x=%d, y_bottom(alpha>0.10)=%d, world bottom Y=%.2f, keel bottom Y=%.2f, error=%.2fpx" % [label, tex_w, tex_h, rect, seam_x, y_bottom, world_bottom, keel_bottom, absf(world_bottom - keel_bottom)])
		_check(absf(world_bottom - keel_bottom) <= 2.0 * unit_scale,
			"%s seam column opaque bottom (texel row %d -> world Y %.2f) is within 2px of the keel bottom %.2f" % [label, y_bottom, world_bottom, keel_bottom])
		_check(y_bottom >= tex_h - 2 and image.get_pixel(seam_x, tex_h - 1).a > 0.5,
			"%s seam column is solid down to the last texture row (y_bottom=%d)" % [label, y_bottom])
	# 默认 1280×720 视口、初始船体下，船首/船尾外挂两端都在总览安全区内（取景留白保持封板时的 REACH）。
	var safe: Rect2 = g._camera.compute_safe_viewport_rect()
	var stern_rect: Rect2 = hull.call("get_hull_ornament_draw_rect", false)
	var bow_rect: Rect2 = hull.call("get_hull_ornament_draw_rect", true)
	var left_screen: float = g._camera.world_to_screen(stern_rect.position).x
	var right_screen: float = g._camera.world_to_screen(bow_rect.end).x
	_check(left_screen >= safe.position.x - 0.5 and right_screen <= safe.end.x + 0.5,
		"ornament tips stay inside the overview safe frame at 1280x720 with the starting hull (%.1f..%.1f in %.1f..%.1f)" % [left_screen, right_screen, safe.position.x, safe.end.x])
	print("[9B seam] overview padding x=%.1f (1x px, unchanged), stern rect %s, bow rect %s, safe frame x %.0f..%.0f" % [float(hull.REACH), stern_rect, bow_rect, safe.position.x, safe.end.x])


func _make_draft_probe_texture(texture_size: Vector2i) -> ImageTexture:
	var image := Image.create_empty(texture_size.x, texture_size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var x0: int = int(floor(float(texture_size.x) * 0.2))
	var y0: int = int(floor(float(texture_size.y) * 0.2))
	var x1: int = int(floor(float(texture_size.x) * 0.8))
	var y1: int = int(floor(float(texture_size.y) * 0.8))
	image.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), Color(1, 1, 1, 1))
	return ImageTexture.create_from_image(image)
