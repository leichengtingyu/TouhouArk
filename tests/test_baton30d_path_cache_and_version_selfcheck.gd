extends Node

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const IDS := [&"sakuya", &"youmu", &"meiling", &"nitori", &"seija", &"marisa"]
var passed := 0
var failed := 0
var fixture_serial := 0


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _fixture() -> Node:
	seed(3030)
	var g := SANDBOX.instantiate()
	g.launch_seed = 3030
	g.launch_difficulty_id = "normal"
	g.set_auto_day_events_enabled(false)
	fixture_serial += 1
	g.artwork_gallery_path = "user://baton30d_gallery_%d.json" % fixture_serial
	g.guest_chronicle_path = "user://baton30d_guest_%d.json" % fixture_serial
	g.formal_save_path = "user://baton30d_save_%d.json" % fixture_serial
	add_child(g)
	g._economy.add_scrap(10000, ScrapEconomy.REASON_EVENT)
	var ops: M2DeckOps = g._ops
	for x in range(8, 17):
		check(ops.apply_expand_deck(0, x, false), "base %d" % x)
	for deck in [1, 2]:
		for x in range(4, 15 if deck == 1 else 12):
			check(ops.apply_build_upper_deck(deck, x, false), "upper %d/%d" % [deck, x])
		check(ops.apply_build_ladder(Vector2i(6, ops.get_decks()[deck - 1].window_row)), "ladder %d" % deck)
	check(ops.apply_build_platform(Vector2i(9, ops.get_decks()[1].floor_row)), "platform")
	check(ops.apply_build_partition(Vector2i(12, ops.get_decks()[0].floor_row)), "bulkhead")
	EventBus.grid_changed.emit()
	check(g._crew.deck_columns() == 32 and g._flood.get_compartment_count() >= 3, "32 deck columns / multi-room")
	for cell in [Vector2i(5, ops.get_decks()[0].floor_row), Vector2i(10, ops.get_decks()[2].floor_row)]:
		EventBus.block_selection_requested.emit(&"gap_portal_1x1")
		check(g._controller.place_at(cell), "portal endpoint %s" % cell)
	check(g._portals.navigation_edges().size() == 2, "real paired portals")
	return g


func _path_checks(g: Node) -> void:
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var cells: Array[Vector2i] = []
	var full := grid.get_full_bounds()
	for y in range(full.position.y, full.end.y):
		for x in range(full.position.x, full.end.x):
			var cell := Vector2i(x, y)
			if CrewNavigator.can_stand(grid, ops, cell):
				cells.append(cell)
	check(cells.size() >= 32, "complex standable graph")
	if cells.size() < 6:
		return
	var edges: Dictionary = g._portals.navigation_edges()
	var expensive := edges.duplicate(true)
	for key in expensive:
		expensive[key].cost = 5.5
	var cheap := edges.duplicate(true)
	for key in cheap:
		cheap[key].cost = 0.5
	for portal_edges: Dictionary in [{}, edges, expensive, cheap]:
		for idx in range(0, cells.size(), maxi(1, cells.size() / 6)):
			var origin := cells[idx]
			var blocked := {cells[(idx + 3) % cells.size()]: true}
			for options: Dictionary in [{}, blocked]:
				var map := CrewNavigator.build_distance_map(grid, ops, origin, portal_edges, options)
				var lazy := CrewNavigator.build_distance_map(grid, ops, origin, portal_edges, options, GridModel.NO_OCCUPANT, false)
				for i in range(0, cells.size(), 3):
					var dest := cells[(i + idx) % cells.size()]
					var old := CrewNavigator.find_path(grid, ops, origin, dest, portal_edges, options)
					var path := map.reconstruct_path(dest)
					check(path == old and lazy.path_to_any([dest]) == old, "single %s -> %s" % [origin, dest])
					check(CrewNavigator.path_cost(grid, ops, path, portal_edges) == CrewNavigator.path_cost(grid, ops, old, portal_edges), "equal path cost")
					var targets: Array[Vector2i] = [cells[(i + 5) % cells.size()], dest, Vector2i(-99, -99)]
					var old_any := CrewNavigator.find_path_to_any(grid, ops, origin, targets, portal_edges, options)
					check(map.path_to_any(targets) == old_any and lazy.path_to_any(targets) == old_any, "multi-target %s" % targets)
					targets.reverse()
					check(map.path_to_any(targets) == old_any and lazy.path_to_any(targets) == old_any, "target ordering independent")
				lazy.finish()
				check(lazy.costs == map.costs and lazy.parent == map.parent and lazy.rank == map.rank, "resumed map equals full map")
	var cache := {}
	var a := CrewNavigator.cached_distance_map(cache, grid, ops, cells[0], edges)
	check(a == CrewNavigator.cached_distance_map(cache, grid, ops, cells[0], edges) and cache.size() == 1, "same-source reuse")
	check(a != CrewNavigator.cached_distance_map(cache, grid, ops, cells[0], expensive), "portal options isolate maps")
	check(CrewNavigator.build_distance_map(grid, ops, Vector2i(-99, -99)).path_to_any(cells).is_empty(), "invalid origin")


func _night(g: Node) -> Dictionary:
	var crew: CrewSystem = g._crew
	var hazards: HazardManager = g._hazards
	var flood: FloodSystem = g._flood
	crew.unlock_all_slots()
	for id in IDS:
		check(crew.recruit_companion(id), "recruit %s" % id)
	check(crew.get_companion_count() == 6, "six companions")
	g._cycle.force_next_phase()
	hazards.clear_all_hazards()
	flood.clear_leaks()
	for deck in g._ops.get_decks().slice(0, 3):
		for x in [7, 9]:
			var cell := Vector2i(x, deck.floor_row)
			check(hazards._spawn_at_with_cap(&"leak", cell, 30), "spawn %s" % cell)
	var trace := HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	var steps := 0
	while g._cycle.phase == GameCycle.Phase.NIGHT and g.voyage.run_state == "running" and steps < 4000:
		crew.advance(0.1)
		flood.advance(0.1)
		if g.voyage.tick(g.water_ratio(), 0.1):
			g._finish("game_over", "capsized")
			break
		g._weather.tick(0.1)
		g._cycle.advance(0.1)
		hazards.advance(0.1)
		trace.update(JSON.stringify(crew.export_state(), "", true, true).to_utf8_buffer())
		steps += 1
	check(steps < 4000 and steps > 0 and g._cycle.phase != GameCycle.Phase.NIGHT, "night completes")
	check(hazards.get_repairs() > 0, "crew actually repairs")
	check(crew._assignment_maps.is_empty() and not crew._assignment_active, "no cache survives assignment")
	return {"trace":trace.finish().hex_encode(), "steps":steps, "repairs":hazards.get_repairs(),
		"hull":hazards.get_hull(), "water":g.water_ratio(), "crew":crew.export_state(),
		"outcome":g.voyage.run_state}


func _run() -> void:
	check(ProjectSettings.get_setting("application/config/version") == "0.5.0", "version")
	var g := _fixture()
	_path_checks(g)
	var first := _night(g)
	g.free()
	var repeat := _fixture()
	var second := _night(repeat)
	repeat.free()
	check(first == second, "fixed-seed per-step crew trace and night outcome")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))
