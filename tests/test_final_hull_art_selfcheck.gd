extends Node

const GAME := preload("res://scenes/m2_sandbox.tscn")
const LEFT := Vector2i(4, 5)
const RIGHT := Vector2i(7, 5)
const BASE := Vector2i(4, 8)
const UPPER := Vector2i(4, 6)

var _game: Node
var _grid: GridModel
var _ops: M2DeckOps
var _view: GridView
var _passed := 0
var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = GAME.instantiate()
	_game.launch_seed = 1729
	add_child(_game)
	await get_tree().process_frame
	_grid = _game._grid
	_ops = _game._ops
	_view = _game._view
	_check(not _ops.apply_build_ladder(Vector2i(7, 5)), "no ladder in unbuilt cabin")
	for x in range(7, 3, -1):
		_check(_ops.apply_build_upper_deck(1, x), "upper structural column %d" % x)
	# 24.7b 回正：恢复在列 7（初始配电箱同列）建梯，验证配电箱与竖梯自由同列共存。
	_check(_ops.apply_build_ladder(Vector2i(7, 7)), "ladder after cabin")
	EventBus.grid_changed.emit()
	var controller: BuildController = _game._controller
	controller.set_mode(BuildController.BuildMode.NONE)
	controller.set_mode(BuildController.BuildMode.TOGGLE_FLOOR)
	_check(controller.get_mode() == BuildController.BuildMode.TOGGLE_FLOOR, "floor tool")
	_check(not _ops.apply_build_partition(BASE), "outer seam rejected")
	_test_structure()
	_test_restore()
	_test_furniture()
	_test_props()
	_game.free()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))


func _test_structure() -> void:
	for cell: Vector2i in [LEFT, RIGHT]:
		_check(_grid.get_cell_type(cell) == GridModel.CellType.FLOOR and _ops.get_window_cells().has(cell), "inset porthole retains hull cell")
		_check(_view.get_cell_art_key(cell) == GridView.ART_WINDOW_KEY and not _view.has_cabin_wall_art(cell), "glass has no backing board")
		_check(_view.has_wall_pillar_at(cell) and not _view.has_floor_beam_at(cell), "edge post without a false floor")
	_check(_grid.is_air_cell(LEFT + Vector2i.LEFT) and _grid.is_air_cell(RIGHT + Vector2i.RIGHT), "no upper outboard cells")
	var texture: Texture2D = _view.hull_tiers.get_texture("t2_wood", "window")
	var glass := texture.get_image()
	var has_translucency := false
	for y in range(28, 100):
		for x in range(28, 100):
			var alpha := glass.get_pixel(x, y).a
			if alpha > 0.0 and alpha < 0.4:
				has_translucency = true
				break
	_check(has_translucency, "imported glass contains translucent pixels")
	_check(_view.get_cell_art_key(BASE) == GridView.ART_DECK_FLOOR_KEY and _view.has_floor_beam_at(BASE), "keel stays at the base")
	_check(_view.get_cell_art_key(UPPER + Vector2i.RIGHT) == GridView.ART_DECK_FLOOR_KEY and _view.has_floor_beam_at(UPPER), "real upper floor has its own beam")
	_check(_view.get_cell_art_key(LEFT + Vector2i.RIGHT) == GridView.ART_DECK_FLOOR_KEY
		and not _view.has_floor_beam_at(LEFT + Vector2i.RIGHT), "upper headroom uses plain planks")


func _test_restore() -> void:
	var legacy: Dictionary = _game.export_state()
	legacy.ship.deck_ops.erase("flush_hull_version")
	legacy.ship.grid.erase("edges")
	for seg: Dictionary in legacy.ship.deck_ops.registry.segments:
		if int(seg.deck_index) == 1:
			for pair: Array in seg.cells:
				pair[1] -= 1
	var old_window := Vector2i(3, 4)
	var old_partition := Vector2i(5, 7)
	var old_wall := Vector2i(5, 6)
	var atrium := Vector2i(6, 6)
	var types: Array = legacy.ship.grid.cell_types
	var top: int = legacy.ship.grid.top_extent
	var width: int = legacy.ship.grid.width
	for x in range(4, 8):
		types[width * (4 + top) + x] = 1
		types[width * (6 + top) + x] = 2 if x == 7 else 5
	for cell: Vector2i in [old_window, old_partition, old_wall, atrium]:
		var kind: int = {
			old_window: GridModel.CellType.WINDOW,
			old_partition: 4,
			old_wall: 6,
			atrium: 7,
		}[cell]
		types[(cell.y + top) * width + cell.x] = kind
	legacy.hazards.active = [["window_threat", old_window.x, old_window.y, 0.25, 1.0]]
	_check(_game.import_state(legacy), "legacy ship restored through the game entry point")
	_check(_grid.is_air_cell(old_window) and _grid.get_cell_type(old_partition) == GridModel.CellType.FLOOR
		and _ops.has_floor_below(old_wall), "old ears and paper walls normalized")
	_check(_grid.open_floors.has(atrium)
		and _view.get_cell_art_key(atrium) == GridView.ART_DECK_FLOOR_KEY
		and not _view.has_floor_beam_at(atrium), "atrium keeps clear headroom")
	var active: Array = _game._hazards.export_state().active
	_check(active.size() == 1 and Vector2i(active[0][1], active[0][2]) == LEFT
		and is_equal_approx(active[0][3], 0.25), "active legacy window threat follows the glass")
	_check(_game.import_state(_game.export_state()) and _ops.has_inset_window(LEFT), "migrated snapshot is stable on reload")
	_ops.toggle_floor(atrium)
	EventBus.grid_changed.emit()


func _test_furniture() -> void:
	var catalog := BlockCatalog.furniture_data()
	var cards := BlockCatalog.load_all(BlockCatalog.DEFAULT_PATH, {}, catalog.milestone_blocks)
	var fridge := BlockCatalog.get_definition(cards, &"cirno_fumo_icemaker_2x4")
	var rack := BlockCatalog.get_definition(cards, &"marisa_broom_rack_1x2")
	var cabinet := BlockCatalog.get_definition(cards, &"flandre_crystal_cabinet_2x2")
	var pillar := BlockCatalog.get_definition(cards, &"keel_pillar_1x2")
	_check(fridge.size == Vector2i(2, 4) and fridge.occupied_size() == Vector2i(2, 4), "2×4 cabinet has two supported deck rows")
	# v0.4 保护 2F+ 外缘内嵌舷窗：BASE(4,8) 顶部覆盖 (4,5) 舷窗被拒绝；内缩至无舷窗内侧列 (5,8) 正常放置。
	_check(FurnitureSpace.check(_grid, _ops, BASE, fridge) == &"porthole", "2×4 cabinet respects 2F inset porthole protection")
	var inner_base := BASE + Vector2i.RIGHT
	var inner_upper := UPPER + Vector2i.RIGHT
	_check(FurnitureSpace.check(_grid, _ops, inner_base, fridge) == GridModel.REASON_OK, "fridge fits on interior columns clear of inset windows")
	_check(FurnitureSpace.check(_grid, _ops, BASE + Vector2i.UP, pillar) == GridModel.REASON_OK, "pillar fits one deck")
	_check(FurnitureSpace.check(_grid, _ops, BASE + Vector2i.UP, rack) == GridModel.REASON_OK, "rack fits one cabin")
	_check(FurnitureSpace.check(_grid, _ops, BASE + Vector2i.UP, cabinet) == GridModel.REASON_OK, "crystal cabinet fits one two-column cabin")
	var id := _grid.place_occupant(inner_base, fridge.occupied_size(), true, 0.0, fridge.id, fridge.slot_layer, [], _ops.furniture_step(fridge))
	_check(id > 0, "fridge produces one grid occupant")
	if id <= 0:
		return
	var feet := [inner_base, inner_base + Vector2i.RIGHT, inner_upper, inner_upper + Vector2i.RIGHT]
	for cell: Vector2i in feet:
		_check(_grid.get_occupant_id_at(cell) == id, "fridge shares one ID across the four supported cells")
	var wall := BlockCatalog._parse({"id": "fixture_wall", "wall_mounted": true, "slot_layer": "wall_mount"})
	_check(FurnitureSpace.check(_grid, _ops, inner_base + Vector2i.UP, wall) == GridModel.REASON_OCCUPIED, "full cabinet rectangle blocks overlapping wall furniture")
	_view.add_block_visual(_grid.get_occupant(id), fridge)
	var visual: BlockVisual = _view._visuals[id]
	var ornament: Node2D = visual.ornament
	var rect := Rect2(visual.position + ornament.position, ornament.extent)
	_check(rect.size == Vector2(2, 4) * _grid.cell_size and rect.end.y == (inner_base.y + 1) * _grid.cell_size
		and ornament.z_index == Z_LAYER.FURNITURE, "fridge is anchored and drawn as an uninterrupted 2×4 sprite")


func _test_props() -> void:
	var props: Node2D = _game.sea.props
	_check(props._pool.size() == 18 and props.z_index == Z_LAYER.SEA_BACK and props._front.z_index == Z_LAYER.SEA_FRONT, "all PNGs auto-discovered across four wave lines")
	for band in 4:
		var prior_end := -INF
		for item: Dictionary in props.visible_props(band):
			var x: float = item.position.x
			_check(item.rect.position.y == -121 and is_equal_approx(item.position.y, _game.sea.scenery.surface(x, band)), "fixed waterline pivot on band %d" % band)
			_check(x - item.half_width >= prior_end, "scaled prop extents do not overlap")
			prior_end = x + item.half_width
			if band == 3:
				var world_x: float = x + props._world.position.x
				_check(world_x + item.half_width <= props._hull_span.x or world_x - item.half_width >= props._hull_span.y, "front prop stays outboard")
	_view.set_art_whitebox_mode(true)
	_check(not props.is_visible_in_tree() and not _view._art_cell_sprites[LEFT].visible, "F3 hides world art")
	_view.set_art_whitebox_mode(false)
	_check(props.is_visible_in_tree() and _view._art_cell_sprites[LEFT].visible, "F3 restores world art")


func _check(value: bool, label: String) -> void:
	if value:
		_passed += 1
	else:
		_failed += 1
		print("FAIL ", label)
