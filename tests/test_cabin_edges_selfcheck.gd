extends Node

var grid: GridModel
var ops := M2DeckOps.new()
var flood := FloodSystem.new()
var view := GridView.new()
var ctl := BuildController.new()
var passed := 0
var failed := 0
const SEAM := Vector2i(6, 8)
const LEFT := Vector2i(5, 8)
const UPPER := Vector2i(4, 6)


func _check(label: String, ok: bool) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	var config := ConfigLoader.load_dict("res://data/m2_config.json")
	var extras: Array = config.blocks_extra.duplicate(true)
	extras.append_array(BlockCatalog.furniture_data().milestone_blocks)
	extras.append({"id": "fixture_tall", "size": [2, 4]})
	var cards := BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, config.blocks, extras)
	grid = GridModel.from_config(config)
	grid.allow_interior_windows = true
	ops.setup(grid, config, true)
	ops.build_initial_world(config)
	add_child(view)
	view.setup(grid)
	view.bind_deck_ops(ops)
	flood.setup(grid, ops)
	view.bind_flood_system(flood)
	var economy := ScrapEconomy.new()
	add_child(economy)
	economy.setup(config)
	economy.add_scrap(2000, ScrapEconomy.REASON_EVENT)
	add_child(ctl)
	ctl.setup(grid, view, cards)
	ctl.setup_m2(ops, economy)
	ctl.bind_flood_system(flood)
	ctl.set_phase(GameCycle.Phase.DAY)
	view.position = Vector2(41, -72)
	view.scale = Vector2(0.75, 0.75)
	_check("直接改边立即分舱", ops.apply_build_partition(SEAM) and flood.get_compartment_count() == 2)
	flood.add_cell_volume(LEFT, 1.0)
	var snapshot := flood.export_snapshot()
	_check("直接拆墙立即合舱", ops.remove_partition(SEAM) and flood.get_compartment_count() == 1)
	flood.restore_snapshot(snapshot)
	_check("旧墙失效后合舱读档不丢水", is_equal_approx(flood.get_compartment_at(SEAM).volume(), 1.0))
	flood.drain_all()
	_test_seam()
	_test_water()
	_test_furniture(cards)
	_test_crossing_and_art()
	flood.dispose()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed > 0))


func _point(x: float, y: float, button := 0) -> void:
	var pos := view.get_global_transform_with_canvas() * (Vector2(x, y) * grid.cell_size)
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	ctl._unhandled_input(motion)
	if button != 0:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.position = pos
		click.pressed = true
		ctl._unhandled_input(click)
		click.pressed = false
		ctl._unhandled_input(click)


func _test_seam() -> void:
	ctl.set_mode(BuildController.BuildMode.BUILD_PARTITION)
	_point(4.1, 8.1, MOUSE_BUTTON_LEFT)
	_check("外壳边界红色禁建", view._preview.color == Color("ff424c") and grid.bulkheads.is_empty())
	_point(5.49, 7.3)
	_check("左半格吸附左缝", view._preview.get_rect() == Rect2(316, 448, 8, 128))
	_point(5.5, 8.7)
	_check("半格向右，青色满高", view._preview.get_rect() == Rect2(380, 448, 8, 128) and view._preview.color == Color("36ffda"))
	_point(6.2, 7.8, MOUSE_BUTTON_LEFT)
	_check("跨两行同一扇门", grid.bulkheads.has(SEAM) and flood.get_compartment_count() == 2)
	_check("船员可穿墙", CrewNavigator.find_path(grid, ops, LEFT, SEAM).has(SEAM))
	view.edges.advance(0.075, [Vector2(362, 544)])
	_check("半程滑开", is_equal_approx(view.edges.openings.get(SEAM, 0.0), 0.5))
	view.edges.advance(0.075, [Vector2(395, 544)])
	flood.add_cell_volume(LEFT, 1.0)
	_check("完全滑开仍水密", view.edges.openings.get(SEAM, 0.0) == 1.0 and flood.get_level_at(SEAM) == 0)
	view.edges.advance(0.15, [Vector2(416, 544)])
	_check("离开自动闭合", view.edges.openings.get(SEAM, 1.0) == 0.0)
	flood.drain_all()
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"crate_1x1")
	_check("左右贴墙摆放", ctl.place_at(LEFT) and ctl.place_at(SEAM))
	ctl.set_mode(BuildController.BuildMode.REMOVE)
	_point(6.26, 8.5)
	_check("超过四分之一格时选家具", view._preview.size.x > 8)
	_point(5.76, 7.5)
	_check("左侧四分之一格内选薄墙", view._preview.get_rect() == Rect2(380, 448, 8, 128) and view._preview.color == Color("ff424c"))
	_point(6.24, 8.5, MOUSE_BUTTON_LEFT)
	_check("拆墙保留家具", grid.bulkheads.is_empty() and grid.is_occupied(LEFT) and grid.is_occupied(SEAM))
	_point(6.24, 8.5, MOUSE_BUTTON_RIGHT)
	_check("右键取消", ctl.get_mode() == BuildController.BuildMode.NONE)
	ctl.remove_at(LEFT)
	ctl.remove_at(SEAM)


func _test_water() -> void:
	_check("底舱未加盖也能架梯", ctl._try_build_ladder(Vector2i(4, 7)))
	_check("上层建成后原梯自动连通", ctl._try_build_upper_deck(UPPER) and CrewNavigator.is_reachable(grid, ops, Vector2i(4, 8), UPPER))
	_check("无顶层梯子时屋顶不可达", not CrewNavigator.is_reachable(grid, ops, Vector2i(4, 8), Vector2i(4, 4)))
	_check("架梯保留楼板水密", flood.get_compartment_count() == 2)
	_check("下层隔离", ctl._try_build_partition(SEAM))
	ctl.set_mode(BuildController.BuildMode.TOGGLE_FLOOR)
	_point(4.4, 7.05, MOUSE_BUTTON_LEFT)
	_check("从下方拆楼板", grid.open_floors.has(UPPER))
	flood.add_cell_volume(LEFT, 4.5)
	view.refresh_water()
	var room := flood.get_compartment_at(LEFT)
	var wet := room.fills()
	_check("L 舱精确六格", room.cells.size() == 6 and not room.cells.has(Vector2i(5, 6)))
	for i in room.cells.size():
		var p := room.cells[i]
		var fill := 1.0 if p.y >= 7 else (0.5 if p == UPPER else 0.0)
		_check("重力优先 %s" % p, is_equal_approx(wet.get(p, 0.0), fill))
		var rect: ColorRect = view._water_rects[room.id][i]
		var line: ColorRect = view._water_surface_lines[room.id][i]
		var expected := Rect2(p.x * 64, (p.y + 1 - fill) * 64, 64, fill * 64)
		_check("逐格裁切 %s" % p, rect.visible == (fill > 0) and (not rect.visible or rect.get_rect().is_equal_approx(expected)))
		_check("水面仅出现在露出行 %s" % p, line.visible == (p == UPPER))
	_check("邻舱无越界积水", not view.has_visible_water_rect(flood.get_compartment_at(SEAM).id))
	_point(4.4, 6.95, MOUSE_BUTTON_LEFT)
	_check("分隔时原格水量守恒", is_equal_approx(flood.get_compartment_at(UPPER).volume(), 0.5) and is_equal_approx(flood.get_compartment_at(LEFT).volume(), 4.0))
	flood.drain_all()
	ctl.remove_at(Vector2i(4, 7))


func _test_furniture(cards: Dictionary) -> void:
	var upper_right := Vector2i(5, 6)
	_check("扩建第二列", ctl._try_build_upper_deck(upper_right))
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"crate_1x1")
	_check("承载家具时禁止拆板", ctl.place_at(upper_right) and ops.check_floor_toggle(upper_right) == &"move_furniture")
	ctl.remove_at(upper_right)
	# 扩出 2F 两侧内嵌舷窗外沿（3 列、6 列），使 4..5 列为无舷窗内侧舱位，测试 2×4 跨层切板。
	ops.apply_expand_deck(0, 3)
	ops.apply_build_upper_deck(1, 3)
	ops.apply_build_upper_deck(1, 6)
	ctl.select_block(&"fixture_tall")
	_check("无特殊 ID 的跨层家具自动切两块板", ctl.place_at(Vector2i(4, 8)) and grid.open_floors.has(UPPER) and grid.open_floors.has(upper_right) and not view.has_floor_beam_at(UPPER) and not view.has_floor_beam_at(upper_right))
	_check("穿越中禁止补板", ops.check_floor_toggle(UPPER) == &"crossing_floor")
	_check("拆除保留开口", ctl.remove_at(UPPER) and grid.open_floors.size() == 2)
	_check("允许手动复原", ctl._try_toggle_floor(UPPER) and ctl._try_toggle_floor(upper_right))
	for card: BlockDefinition in cards.values():
		if card.size.y > 2:
			_check("跨层默认截断 %s" % card.id, card.clears_internal_h_edges)
	ctl.select_block(&"keel_pillar_1x2")
	if ctl.place_at(LEFT):
		var pillar: BlockVisual = view._visuals[grid.get_occupant_id_at(LEFT)]
		_check("龙骨柱 128px 对齐", pillar.ornament.z_index == Z_LAYER.STRUCTURE_BACK and is_equal_approx(pillar.ornament.extent.x, 64 * 0.86) and pillar.ornament.extent.y == 128 and pillar.position.y + pillar.ornament.position.y + pillar.ornament.extent.y == 576 - CabinEdgesView.FLOOR_SURFACE_INSET)
	else:
		_check("龙骨柱放置", false)
	_check("底龙骨置于脚下", view.edges.keel_rect(5) == Rect2(320, 576, 64, 24) and view.edges.keel != null)
	# 第 9B：底龙骨改用 2× 高清横向无缝平铺段，整张贴图按 KEEL_HEIGHT 绘制（不再裁切放大 batch1 旧图）。
	_check("底龙骨使用 2× 高清平铺段整张绘制", view.edges.keel != null
		and view.edges.keel.resource_path == "res://assets/sprites/hull/hull_keel_hd.png"
		and is_equal_approx(view.edges.keel.get_height(), 2.0 * CabinEdgesView.KEEL_HEIGHT)
		and view.edges.keel_crop_rect() == Rect2(Vector2.ZERO, view.edges.keel.get_size()))
	ctl.select_block(&"gap_portal_1x1")
	if ctl.place_at(SEAM):
		var portal: BlockVisual = view._visuals[grid.get_occupant_id_at(SEAM)]
		var art := portal.ornament
		art._process(0.5)
		_check("半秒到达呼吸峰值", is_equal_approx(sin(art.phase), 1.0))
		_check("隙间与所在格重合", art.z_index == Z_LAYER.PORTAL and Z_LAYER.PORTAL == 13 and art.position + portal.position == Vector2(384, 512) and art.extent == Vector2(64, 64))
		_check("紫色呼吸轮廓", not art.contours.is_empty() and art.is_processing() and art.glow.width == 2.5 and art.glow.color == "#C44BFF")
	else:
		_check("隙间放置", false)
	ctl.select_block(&"emergency_capacitor_1x1")
	var p := Vector2i(7, 8)
	if ctl.place_at(p):
		var cabinet: BlockVisual = view._visuals[grid.get_occupant_id_at(p)]
		_check("蓄电柜贴图在舱壁之上", cabinet.has_art_sprite() and cabinet._art_sprite.visible and cabinet._art_sprite.z_index == 10)
	else:
		_check("蓄电柜放置", false)


func _test_crossing_and_art() -> void:
	# 在真实视图中推进半步，接缝以角色的身体中心为触发点。
	var player := Player.new()
	add_child(player)
	player.setup_with_layout(grid, LEFT, ops.get_ground_rows(), ops.get_ladder_rows())
	player.bind_deck_ops(ops)
	player.set_active(true)
	view.bind_player(player)
	_check("实际角色开始穿墙", player.try_move(Vector2i.RIGHT))
	player.advance(0.15)
	view._process(0.15)
	_check("视图根据玩家位置开门", view.edges.openings.get(SEAM, 0.0) == 1.0)
	player.advance(0.25)
	view._process(0.15)
	_check("角色过门后闭合", player.get_grid_cell() == SEAM and view.edges.openings.get(SEAM, 1.0) == 0.0)
	var layer := Node2D.new()
	add_child(layer)
	var actor := CompanionActor.new()
	layer.add_child(actor)
	view.bind_crew_layer(layer)
	actor.position = Vector2(384, 544)
	view._process(0.15)
	_check("同伴独立触发", view.edges.openings.get(SEAM, 0.0) == 1.0)
	actor.position.y -= 128
	view._process(0.15)
	_check("上下楼层互不触发", view.edges.openings.get(SEAM, 1.0) == 0.0)
	# 借用已有 PNG 验证替换路径，项目目录始终保留缺图回退状态。
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	var slots: Dictionary = manifest.structure.duplicate()
	_check("预留独立水密门路径", slots.thin_bulkhead_v == "res://assets/sprites/hull/thin_bulkhead_v.png")
	var replacement := CabinEdgesView.new()
	add_child(replacement)
	slots.thin_bulkhead_v = view.edges.keel.resource_path
	replacement.setup(grid, slots, view._art_entries)
	_check("提供 PNG 时使用贴图", replacement.texture != null and replacement.texture == view.edges.keel)
