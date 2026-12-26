extends Node

const GAME := preload("res://scenes/m2_sandbox.tscn")
const SAVE := preload("res://core/save_manager.gd")
const FREEZER := &"frost_freezer_1x1"
const ICEMAKER := &"cirno_fumo_icemaker_2x4"
const POST := &"keel_pillar_1x2"
const FOOT := Vector2i(4, 8)
const SHELF := Vector2i(4, 7)
const UPPER := Vector2i(4, 6)
var game: Node
var grid: GridModel
var ops: M2DeckOps
var ctl: BuildController
var flood: FloodSystem
var passed := 0
var failed := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	game = GAME.instantiate()
	add_child(game)
	grid = game._grid
	ops = game._ops
	ctl = game._controller
	flood = game._flood
	game._economy.add_scrap(3000, &"test")
	game._economy.add_spirit_jade(20, &"test")
	_platform_and_tools()
	_orthogonal_fields()
	_draft_and_trim()
	_exclusive()
	game.free()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", message)


func _key(keycode: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.pressed = true
	ctl._unhandled_input(key)


func _mouse(x: float, y: float, click := true) -> void:
	var point: Vector2 = game._view.get_global_transform_with_canvas() * (Vector2(x, y) * grid.cell_size)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	ctl._unhandled_input(motion)
	if click:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = point
		button.pressed = true
		ctl._unhandled_input(button)


func _select(id: StringName) -> void:
	EventBus.block_selection_requested.emit(id)


func _platform_and_tools() -> void:
	# 24.7 授权同步：梯子建造快捷键由 W 改绑 L（W 归还移动/攀爬）。
	_key(KEY_L)
	_mouse(5.5, 7.5)
	var head := Vector2i(5, 7)
	_check(grid.ladders.has(head) and game._view.has_projected_ladder_art(head), "top cabin accepts a full ladder")
	_check(CrewNavigator.is_reachable(grid, ops, head + Vector2i.DOWN, head)
		and CrewNavigator.is_reachable(grid, ops, head, head + Vector2i.UP)
		and not CrewNavigator.is_reachable(grid, ops, head, head + 2 * Vector2i.UP),
		"top ladder opens the roof deck, but cannot climb past it")
	_key(KEY_T)
	_mouse(4.5, 8.02)
	_check(grid.is_platform(SHELF) and not grid.is_occupied(SHELF) and not grid.is_occupied(FOOT), "midline edge has zero occupancy")
	_check(CrewNavigator.can_stand(grid, ops, SHELF)
		and CrewNavigator.get_interaction_stand_cells(grid, ops, SHELF).has(FOOT),
		"midline platform is a walkable surface reachable from the floor")
	_select(&"pump_1x1")
	_check(ctl.get_preview_state(SHELF).reason == &"platform_capacity" and not ctl.place_at(SHELF), "heavy equipment is rejected")
	_select(POST)
	_check(ctl.get_preview_state(FOOT).reason == &"crossing_platform", "column cannot pass through shelf")
	_select(&"shrine_bell_1x1")
	_check(ctl.place_at(SHELF), "light one-cell fixture can sit on shelf")
	_select(&"crate_1x1")
	_check(ctl.place_at(FOOT), "bottom furniture retains independent slot")
	flood.set_level_at(FOOT, 49.0)
	_check(not flood.is_cell_wet(SHELF) and flood.get_compartment_at(FOOT) == flood.get_compartment_at(SHELF), "dry shelf and unobstructed water")
	flood.set_level_at(FOOT, 51.0)
	_check(flood.is_cell_wet(SHELF), "water can rise past shelf")
	flood.drain_all()
	_key(KEY_X)
	_mouse(4.5, 8.08)
	_check(grid.is_platform(SHELF) and game._view._preview.color == Color("ff424c"), "X prioritizes the loaded horizontal edge and rejects removal")
	_mouse(4.5, 8.51)
	_mouse(4.5, 7.5)
	_check(not grid.is_occupied(SHELF) and not grid.is_occupied(FOOT), "X removes either fixture away from an edge")
	_check(ctl._try_build_upper_deck(UPPER), "add ceiling above shelf")
	_select(&"crate_1x1")
	_check(ctl.place_at(UPPER), "load interdeck floor")
	_key(KEY_X)
	_mouse(4.5, 7.12)
	_check(not grid.open_floors.has(UPPER), "X protects a loaded interdeck floor")
	_mouse(4.5, 6.5)
	_mouse(4.5, 6.92)
	_check(grid.open_floors.has(UPPER) and CrewNavigator.is_reachable(grid, ops, head, SHELF),
		"X opens the ceiling and adjacent ladder connects the catwalk")
	_check(not CrewNavigator.get_neighbors(grid, ops, Vector2i(5, 8)).has(SHELF)
		and CrewNavigator.get_neighbors(grid, ops, head).has(SHELF)
		and CrewNavigator.is_reachable(grid, ops, Vector2i(5, 8), SHELF),
		"ladder allows stepping sideways onto the catwalk; no ladderless diagonal climb")
	_mouse(4.5, 7.93)
	_check(not grid.is_platform(SHELF), "X removes the unloaded midline edge")
	_mouse(5.5, 8.55)
	_check(not grid.ladders.has(head), "X removes the ladder from its lower half")
	_check(ctl._try_toggle_floor(UPPER), "R restores the floor")


func _orthogonal_fields() -> void:
	var dry_wall := BlockCatalog._parse({"id": "fixture_water_edge", "passable": true, "blocks_water": true})
	var solid := BlockCatalog._parse({"id": "fixture_solid_edge", "passable": false, "blocks_water": false})
	var default_card := BlockCatalog._parse({"id": "fixture_default"})
	_check(default_card.passable and not default_card.blocks_water and default_card.weight_class == "heavy", "orthogonal cartridge defaults")
	var wall_card: BlockDefinition = ctl.definition_for(&"bulkhead_2x2")
	_check(wall_card != null and not wall_card.passable and wall_card.blocks_water, "solid watertight wall uses both fields independently")
	_key(KEY_Y)
	_mouse(6.05, 8.5)
	var a := Vector2i(5, 8)
	var b := Vector2i(6, 8)
	_check(CrewNavigator.get_neighbors(grid, ops, a).has(b) and flood.get_compartment_at(a) != flood.get_compartment_at(b), "waterproof stock bulkhead is walkable")
	var original: BlockDefinition = ops._edge_cards.vertical_bulkhead
	ops._edge_cards.vertical_bulkhead = solid
	EventBus.grid_changed.emit()
	_check(not CrewNavigator.get_neighbors(grid, ops, a).has(b) and flood.get_compartment_at(a) == flood.get_compartment_at(b), "injected solid edge blocks crew alone")
	ops._edge_cards.vertical_bulkhead = dry_wall
	EventBus.grid_changed.emit()
	_check(CrewNavigator.get_neighbors(grid, ops, a).has(b) and flood.get_compartment_at(a) != flood.get_compartment_at(b), "injected waterproof edge blocks water alone")
	ops._edge_cards.vertical_bulkhead = original
	_key(KEY_X)
	_mouse(6.21, 8.5)
	_check(grid.bulkheads.is_empty(), "X removes thin bulkhead with one click")


func _draft_and_trim() -> void:
	for i in range(1, 4):
		var deck := ops.get_decks()[i]
		if not ops.has_built_column(i, 4):
			_check(ctl._try_build_upper_deck(Vector2i(4, deck.floor_row)), "build narrow tower deck %d" % i)
	var top := Vector2i(4, ops.get_decks()[3].window_row)
	_check(game._view._art_wall_pillar_cells.get(top, []).has("exterior_right"), "highest right frame reaches roof")
	var physics := ops.physics
	_check(physics.load_ratio < 1.0 and physics.depth == 1, "dry narrow tower stays at first depth")
	var dry := physics.load_ratio
	_select(POST)
	ctl._update_preview_at_cell(top)
	_check(game._view._preview.get_rect().end.y == (top.y + 2) * grid.cell_size - CabinEdgesView.FLOOR_SURFACE_INSET,
		"1×2 preview ends at floor beam surface")
	# v0.4 保护 2F+ 外缘内嵌舷窗：4F 单列舷窗格拒绝龙骨柱；1F 舱位正常建造并校验尺寸/层级。
	_check(not ctl.place_at(top) and FurnitureSpace.check(grid, ops, top, ctl.definition_for(POST)) == &"porthole",
		"4F outer inset porthole blocks column overlap")
	_check(ctl.place_at(FOOT), "column builds on clear 1F cell")
	var post: BlockVisual = game._view._visuals[grid.get_occupant_id_at(FOOT)]
	_check(is_equal_approx(post.ornament.extent.x / grid.cell_size, 0.86) and post.ornament.extent.y == 128.0
		and post.ornament.z_index == Z_LAYER.STRUCTURE_BACK, "column width, height and layer")
	_check(ctl.remove_at(FOOT), "remove column")
	_check(ops.apply_build_ladder(top) and ops.get_window_cells().has(top), "ladder leaves glass visible")
	EventBus.grid_changed.emit()
	for room in flood.get_compartments():
		if not room.cells.has(FOOT):
			flood.set_level_at(room.cells[0], 100.0)
	game.sea.sync_state()
	var mask: Image = game.sea._mask.texture.get_image()
	_check(flood.get_level_at(FOOT) == 0.0 and mask.get_pixel(FOOT.x, FOOT.y + grid.top_extent).r == 1.0
		and game.sea.lift > 0.0, "dry bottom masked while upper water sinks hull")
	_check(mask.get_pixel(top.x, top.y + grid.top_extent).g == 1.0, "porthole has its own rear water pass")
	flood.set_level_at(FOOT, 100.0)
	game.sea.sync_state()
	_check(physics.depth == 4 and physics.load_ratio > 1.0 and game.sea.lift >= 128.0, "full flooding reaches depth four after real descent")
	print("Draft tower dry=%.1f%% full=%.1f%% descent=%.1fpx" % [dry * 100.0, physics.load_ratio * 100.0, game.sea.lift])
	flood.drain_all()
	game.sea.sync_state()


func _exclusive() -> void:
	var a := ctl.definition_for(FREEZER)
	var b := ctl.definition_for(ICEMAKER)
	_check(a != null and b != null and a.exclusive_group == b.exclusive_group, "both ice cards registered independently")
	_check(a.hide_from_build_bar and not b.hide_from_build_bar, "legacy freezer hidden from build bar; BAKA icemaker is active")
	var crew: CrewSystem = game._crew
	_check(crew.recruit_companion(a.owner_crew_id), "specialty crew joins")
	game._hud.set_build_tab("special")
	var fresh: Dictionary = game.export_state()
	_check(game._hud.get_special_furniture_button(FREEZER) == null and game._hud.get_special_furniture_button(ICEMAKER) != null, "build bar exposes only the active evolution card")
	_select(FREEZER)
	_check(ctl.place_at(FOOT), "legacy specialty still builds through compatibility path")
	_check(not grid.is_exclusive_locked(b), "legacy block does not lock the active evolution weapon")
	_check(not crew.forms.available(crew, &"cirno"), "legacy block does not trigger cirno evolution")
	_check(ctl.request_undo(), "first build can be undone structurally")
	_select(ICEMAKER)
	_check(ctl.get_preview_state(FOOT).reason != &"permanent_exclusive_lock", "legacy run lock does not block the active card")
	_select(FREEZER)
	_check(ctl.place_at(FOOT) and ctl.remove_at(FOOT), "same card can be rebuilt and removed")
	var path := OS.get_temp_dir().path_join("baton2-%d.json" % OS.get_process_id())
	var slot := SAVE.new(path)
	_check(slot.write(game.export_state()) == OK, "write lock after removal")
	fresh.erase("permanent_run_exclusive_locks")
	_check(game.import_state(fresh) and grid.permanent_run_exclusive_locks.is_empty(), "old save defaults to empty ledger")
	var file := slot.read()
	_check(file.error == OK and game.import_state(file.state) and grid.permanent_run_exclusive_locks.get(a.exclusive_group, "") == String(a.id) and not grid.is_exclusive_locked(b), "legacy lock loads without blocking active card")
	DirAccess.remove_absolute(path)
	_check(game.import_state(fresh) and ops.apply_expand_deck(0, 3) and ctl._try_build_upper_deck(UPPER + Vector2i.LEFT)
		and ctl._try_build_upper_deck(UPPER + Vector2i.RIGHT) and ctl._try_build_upper_deck(UPPER + Vector2i(2, 0)),
		"independent run can build the other choice")
	_select(ICEMAKER)
	EventBus.player_cell_changed.emit(Vector2i(6, 8))
	_check(ctl.place_at(FOOT) and grid.is_exclusive_locked(a), "building the 2×4 choice locks the 1×1 choice")
	_check(crew.forms.available(crew, &"cirno"), "active 2×4 block triggers cirno evolution")
	var id := grid.get_occupant_id_at(FOOT)
	_check(grid.remove_occupant(id), "simulate destruction of the 2×4 choice")
	EventBus.furniture_crushed.emit(id, FOOT)
	_check(grid.is_exclusive_locked(a), "destruction preserves the run choice")
	var fixture := {"id": "fixture_variant", "exclusive_group": "fixture_series", "exclusive_lock_mode": "permanent_run"}
	var variant := BlockCatalog._parse(fixture)
	var alternative := BlockCatalog._parse({"id": "fixture_alternative", "exclusive_group": "fixture_series"})
	ctl._catalog[variant.id] = variant
	ctl._catalog[alternative.id] = alternative
	_select(variant.id)
	_check(not ctl.place_at(Vector2i(0, 0)) and not grid.is_exclusive_locked(alternative), "rejected build leaves group unlocked")
	_check(ctl.place_at(FOOT) and grid.is_exclusive_locked(alternative), "fictional card locks its group through the same build path")
